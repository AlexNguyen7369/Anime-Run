--!nonstrict
-- The plaza portal motion (design doc 4.48 "Plaza portal motion", owner 2026-11-29; docs/PORTAL_MOTION_SPEC.md): the
-- closed-form formulas of tools/blender/portals/motion.py, ported. Display only and pure: no Instance, no service and no
-- `game` (it loads offline, tools/lune/portal_motion_test.luau). Every pose is a formula of the clock t (seconds), of the
-- eased states (`near`, `dormant`) and, for the Boss Gate, of the seconds since it opened; there is no stored state.
-- Sheets: Client/PortalMotionSheets (generated from the JSON). Sheet frame: portal-local studs, x right, y back (the front,
-- where the player stands, is -y), z up; Roblox = (x, z, -y). A mesh's long axis is its local +z (the CFrame's UpVector).
local PortalMotion = {}

-- Which sheet each landmark plays (owner 2026-11-29: "portals: tidal3, gyro, gyre3 / closed gyre2"). The Boss Gate skips
-- gyre3's closed look, which is not used (spec "Budget"): its moving seal and chains and its two horn wisps.
PortalMotion.LANDMARKS = {
	WorldPortal = { Sheet = "world_portal_tidal3" },
	RaceStart = { Sheet = "race_start_gyro" },
	BossGate = {
		Sheet = "boss_gate_gyre3",
		Closed = "boss_gate_gyre2",
		Skip = { "SealChains", "HornWispL", "HornWispR" },
	},
}

local TAU = 2 * math.pi
local NOT_BEGUN = -1e9

local function frac(x)
	return x - math.floor(x)
end

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
PortalMotion.Smooth = smooth

local function nonzero(x)
	return x ~= nil and x ~= 0 and x ~= false
end

-- A periodic scalar (motion.py field())
local function field(f, t)
	local u = frac(t / f.period + (f.phase or 0))
	local s = f.shape
	if s == "sine" then
		return 0.5 - 0.5 * math.cos(TAU * u)
	elseif s == "wave" then
		return math.sin(TAU * u)
	elseif s == "inhale" then
		local a, b, c = f.rise, f.full, f.release
		if u < a then
			return 0
		elseif u < b then
			return smooth((u - a) / (b - a))
		elseif u < c then
			return 1
		end
		local v = (u - c) / (1 - c)
		return math.exp(-f.damp * v) * math.cos(TAU * f.freq * v) * (1 - v) ^ 2
	elseif s == "beat" then
		local w, out = f.width, 0
		for _, hit in f.hits do
			local d = frac(u - hit[1])
			out += hit[2] * (d / w) * math.exp(1 - d / w)
		end
		return out
	elseif s == "step" then
		local h = f.hold
		return u < h and 0 or smooth((u - h) / (1 - h))
	elseif s == "window" then
		return smooth((u - f.a) / f.e) * smooth((f.b - u) / f.e)
	elseif s == "saw" then
		return u
	elseif s == "hump" then
		return math.sin(math.pi * u)
	elseif s == "ramp" then
		return smooth((u - f.a) / (f.b - f.a))
	end
	error("PortalMotion: unknown field shape " .. tostring(s))
end

-- An event curve of tau = seconds since the event began (motion.py curve())
local function curve(c, tau)
	local s = c.shape
	if s == "ramp" then
		return smooth((tau - c.t0) / (c.t1 - c.t0))
	elseif s == "bump" then
		if tau < c.t1 then
			return smooth((tau - c.t0) / (c.t1 - c.t0))
		end
		return 1 - smooth((tau - c.t1) / (c.t2 - c.t1))
	elseif s == "spring" then
		local d = tau - c.t0
		return d < 0 and 0 or math.exp(-c.damp * d) * math.sin(TAU * c.freq * d)
	elseif s == "shake" then
		if tau < c.t0 or tau > c.t1 then
			return 0
		end
		return math.sin(TAU * c.freq * tau) * smooth((tau - c.t0) / (c.t1 - c.t0))
	end
	error("PortalMotion: unknown curve shape " .. tostring(s))
end

-- Every named scalar at time t (motion.py env()). opts: { states = { name = 0..1 }, eventAt = { event = start time } }.
function PortalMotion.Env(sheet, t, opts)
	local states, eventAt = opts and opts.states, opts and opts.eventAt
	local e = {}
	for k, f in sheet.fields or {} do
		e[k] = field(f, t)
	end
	for k in sheet.states or {} do
		e[k] = 0
	end
	for name, ev in sheet.events or {} do
		local at = eventAt and eventAt[name]
		local tau = at ~= nil and t - at or NOT_BEGUN
		for k, c in ev.curves do
			e[k] = curve(c, tau)
		end
	end
	for k, v in states or {} do
		e[k] = v
	end
	return e
end

-- Small vector and quaternion helpers: vectors { x, y, z }, quaternions { w, x, y, z }
local function add(a, b)
	return { a[1] + b[1], a[2] + b[2], a[3] + b[3] }
end
local function sub(a, b)
	return { a[1] - b[1], a[2] - b[2], a[3] - b[3] }
end
local function mul(a, k)
	return { a[1] * k, a[2] * k, a[3] * k }
end
local function dot(a, b)
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end
local function cross(a, b)
	return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end
local function norm(a)
	local n = math.sqrt(dot(a, a))
	return n > 1e-9 and mul(a, 1 / n) or { 0, 0, 1 }
end
local function lerp(a, b, k)
	local out = {}
	for i = 1, #a do
		out[i] = a[i] + (b[i] - a[i]) * k
	end
	return out
end
local function qmul(a, b)
	local aw, ax, ay, az = a[1], a[2], a[3], a[4]
	local bw, bx, by, bz = b[1], b[2], b[3], b[4]
	return {
		aw * bw - ax * bx - ay * by - az * bz,
		aw * bx + ax * bw + ay * bz - az * by,
		aw * by - ax * bz + ay * bw + az * bx,
		aw * bz + ax * by - ay * bx + az * bw,
	}
end
local function qaxis(axis, angle)
	local a = norm(axis)
	local s = math.sin(angle / 2)
	return { math.cos(angle / 2), a[1] * s, a[2] * s, a[3] * s }
end
-- Quaternion of the rotation whose columns are x, y, z (orthonormal, right-handed)
local function qbasis(x, y, z)
	local m00, m01, m02 = x[1], y[1], z[1]
	local m10, m11, m12 = x[2], y[2], z[2]
	local m20, m21, m22 = x[3], y[3], z[3]
	local tr = m00 + m11 + m22
	if tr > 0 then
		local s = math.sqrt(tr + 1) * 2
		return { 0.25 * s, (m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s }
	elseif m00 > m11 and m00 > m22 then
		local s = math.sqrt(1 + m00 - m11 - m22) * 2
		return { (m21 - m12) / s, 0.25 * s, (m01 + m10) / s, (m02 + m20) / s }
	elseif m11 > m22 then
		local s = math.sqrt(1 + m11 - m00 - m22) * 2
		return { (m02 - m20) / s, (m01 + m10) / s, 0.25 * s, (m12 + m21) / s }
	end
	local s = math.sqrt(1 + m22 - m00 - m11) * 2
	return { (m10 - m01) / s, (m02 + m20) / s, (m12 + m21) / s, 0.25 * s }
end
local function qrot(q, v)
	local r = qmul(qmul(q, { 0, v[1], v[2], v[3] }), { q[1], -q[2], -q[3], -q[4] })
	return { r[2], r[3], r[4] }
end
local function qnlerp(a, b, k)
	if a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4] < 0 then
		b = { -b[1], -b[2], -b[3], -b[4] }
	end
	local q = lerp(a, b, k)
	local n = math.sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
	if n == 0 then
		n = 1
	end
	return { q[1] / n, q[2] / n, q[3] / n, q[4] / n }
end

-- { amp, period, phase } -> amp * sin(2 pi (t / period + phase)); nil -> 0
local function osc(o, t)
	return o and o.amp * math.sin(TAU * (t / o.period + (o.phase or 0))) or 0
end

local function rawPose(p, t, e)
	local gains = p.gains or {}
	local function g(ch)
		local s = 0
		for k, v in gains do
			s += (e[k] or 0) * (v[ch] or 0)
		end
		return s
	end

	local axis = norm(p.axis or { 0, 0, 1 })
	local fade = 1
	local pos, tangent, look
	if p.path == "orbit" then
		-- an ellipse about centre in the plane of ref and axis x ref; phase and swing in turns
		local ref = norm(p.ref)
		local side = cross(axis, ref)
		local turn = (p.phase or 0) + (nonzero(p.period) and t / p.period or 0) + osc(p.swing, t) + g("angle")
		local ang = TAU * turn
		local r = p.radius * (1 + osc(p.breathe, t) + g("radius"))
		local ra, rb = r, r * (1 - (p.ecc or 0))
		local lift = osc(p.bob, t) + g("axial")
		local centre = add(p.centre, mul(p.drift or { 0, 0, 0 }, g("drift")))
		pos = add(add(centre, add(mul(ref, ra * math.cos(ang)), mul(side, rb * math.sin(ang)))), mul(axis, lift))
		local sign = (p.period or 0) < 0 and -1 or 1
		tangent = norm(mul(add(mul(ref, -ra * math.sin(ang)), mul(side, rb * math.cos(ang))), sign))
		look = add(centre, mul(axis, lift * (p.look_lift or 1)))
	elseif p.path == "stream" then
		-- from -> to once per period on a helix about the line, scaled to nothing at both ends
		local a, b = p.from, p.to
		local u = frac(t / p.period + (p.phase or 0) + g("angle"))
		local s = u ^ (p.ease or 1)
		if nonzero(p.back) then
			s = 1 - math.abs(2 * u - 1) ^ p.back
		end
		local d = norm(sub(b, a))
		local e1 = norm(cross(d, math.abs(d[3]) < 0.9 and { 0, 0, 1 } or { 1, 0, 0 }))
		local e2 = cross(d, e1)
		local h = p.helix or { r0 = 0, r1 = 0, turns = 0 }
		local rad = (h.r0 + (h.r1 - h.r0) * s) * (1 + g("radius"))
		local ha = TAU
			* ((h.phase or 0) + h.turns * (nonzero(p.back) and u or s) + (nonzero(h.period) and t / h.period or 0))
		pos = add(lerp(a, b, s + g("axial")), add(mul(e1, rad * math.cos(ha)), mul(e2, rad * math.sin(ha))))
		tangent = (not nonzero(p.back) or u < 0.5) and d or mul(d, -1)
		local fi, fo = 0.15, 0.15
		if p.fade then
			fi, fo = p.fade[1], p.fade[2]
		end
		fade = smooth(u / fi) * smooth((1 - u) / fo)
		axis = d
		look = lerp(a, b, s)
	else -- fixed
		pos = add(p.centre, mul(axis, osc(p.bob, t) + g("axial")))
		tangent = norm(p.ref or { 1, 0, 0 })
		look = add(pos, axis)
	end
	local face = p.face or "fixed"
	local z
	if face == "centre" then
		z = norm(sub(look, pos))
	elseif face == "out" then
		z = norm(sub(pos, look))
	elseif face == "path" then
		z = tangent
	elseif face == "axis" then
		z = axis
	end
	local q
	if z == nil then
		q = { 1, 0, 0, 0 }
	else
		local up = math.abs(dot(axis, z)) < 0.98 and axis or tangent
		if math.abs(dot(up, z)) > 0.98 then
			up = { 1, 0, 0 }
		end
		local x = norm(cross(up, z))
		q = qbasis(x, cross(z, x), z)
	end
	local gim = p.gimbal
	if gim then -- the whole orbit turned about a line through its centre (a ring tumbling on a diameter); turns
		local qa =
			qaxis(gim.axis, TAU * ((nonzero(gim.period) and t / gim.period or 0) + (gim.phase or 0) + g("gimbal")))
		pos = add(p.centre, qrot(qa, sub(pos, p.centre)))
		q = qmul(qa, q)
	end
	local tilt = p.tilt or { 0, 0, 0 }
	for i, ax in { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } } do
		local deg = tilt[i]
		if nonzero(deg) then
			q = qmul(q, qaxis(ax, math.rad(deg)))
		end
	end
	for _, tg in p.tilt_gains or {} do -- an extra lean, degrees per unit of a named scalar, about a local axis
		q = qmul(q, qaxis(tg.axis, math.rad(tg.deg * (e[tg.by] or 0))))
	end
	local wob = p.wobble
	if wob then
		q = qmul(q, qaxis(wob.axis, math.rad(osc(wob, t))))
	end
	local sp = p.spin
	if sp then
		q = qmul(q, qaxis(sp.axis, TAU * ((nonzero(sp.period) and t / sp.period or 0) + (sp.phase or 0) + g("spin"))))
	end
	local k = math.max((p.scale or 1) * (1 + g("scale")) * fade, 0)
	local scale = { k, k, k * math.max(1 + g("stretch"), 0) }
	local glow = math.max((p.glow or 1) + g("glow"), 0)
	local alpha = math.clamp((p.alpha or 1) + g("alpha"), 0, 1)
	return pos, q, scale, glow, alpha
end

local function sheetPose(p, t, e)
	local b = p.blend
	if not b then
		return rawPose(p, t, e)
	end
	local function merged(over)
		local m = {}
		for k, v in p do
			if k ~= "blend" then
				m[k] = v
			end
		end
		for k, v in over do
			m[k] = v
		end
		return m
	end
	local pa, qa, sa, ga, aa = rawPose(merged(b.from), t, e)
	local pb, qb, sb, gb, ab = rawPose(merged(b.to), t, e)
	local k = math.clamp(e[b.by] or 0, 0, 1)
	return lerp(pa, pb, k), qnlerp(qa, qb, k), lerp(sa, sb, k), ga + (gb - ga) * k, aa + (ab - aa) * k
end

-- A piece's pose with the scalars e (from Env) in Roblox's frame: CFrame (position (x, z, -y), the turn conjugated the same
-- way, so the mesh's long axis is the UpVector), scale on the CFrame's local X, Y (long axis), Z, glow, alpha.
function PortalMotion.PoseWith(p, t, e)
	local pos, q, sc, glow, alpha = sheetPose(p, t, e)
	local cf = CFrame.new(pos[1], pos[3], -pos[2], q[2], q[4], -q[3], q[1])
	return cf, Vector3.new(sc[1], sc[3], sc[2]), glow, alpha
end

-- motion.py pose() of sheet.pieces[i] at clock t; opts { states, eventAt } (no eventAt.open: the gate has not opened).
function PortalMotion.Pose(sheet, i, t, opts)
	-- Whether the client builds a sheet piece (design doc 4.48, PORTAL_MOTION_SPEC "Uploads"): a piece of its own always, as its
	-- uploaded mesh or a stand-in until that loads; a piece cut from a gate mesh (`from_mesh`: the Boss Gate's leaves and fire) only
	-- as its uploaded mesh and only once the server stood the body in place of the whole open mesh (splitPlaced), so a leaf or the
	-- fire never draws twice over BossGateOpen.
	function PortalMotion.BuildsPiece(piece, hasMesh, splitPlaced)
		if not piece.from_mesh then
			return true
		end
		return hasMesh == true and splitPlaced == true
	end

	return PortalMotion.PoseWith(sheet.pieces[i], t, PortalMotion.Env(sheet, t, opts))
end

-- The emitter's rate multiplier, 0..1: its gate as in tools/blender/portals/stage.py (1 without a gate); 0 whenever
-- opts.reduceEffects (the Effects setting, REDUCED EFFECTS, owner 2026-11-29 "follow the toggle") or opts.gateClosed
-- (World 1's gate closed for this player: its particles off, its motion unchanged; owner 2026-11-30).
function PortalMotion.Emission(sheet, i, t, opts)
	if opts and (opts.reduceEffects or opts.gateClosed) then
		return 0
	end
	local em = sheet.emitters and sheet.emitters[i]
	if not em then
		return 0
	end
	local gate = em.gate
	if not gate then
		return 1
	end
	local v = PortalMotion.Env(sheet, t, opts)[gate.by] or 0
	local soft = gate.soft or 0.1
	if gate.min ~= nil then
		return smooth((v - gate.min) / soft)
	end
	return smooth((gate.max - v) / soft)
end

local function copy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = copy(x)
	end
	return out
end

-- The Reduced Motion sheet (motion.py reduced(); owner 2026-11-29 "Slow drift"): every period times the sheet's "slow"; no
-- field and no reaction state moves anything (a state of kind "mode", such as a locked gate, still applies); swing,
-- breathing and wobble dropped; the event curves named in "zero" stay 0, the others still run, so a gate still changes
-- state; the pieces named in "hide" are absent; no emitters and no beams. Cached per sheet.
local reducedCache = setmetatable({}, { __mode = "k" })
function PortalMotion.Reduced(sheet)
	if reducedCache[sheet] then
		return reducedCache[sheet]
	end
	local r = sheet.reduced or {}
	local k = r.slow or 4
	local live = {}
	for _, ev in sheet.events or {} do
		for c in ev.curves do
			live[c] = true
		end
	end
	for n, st in sheet.states or {} do
		if st.kind == "mode" then
			live[n] = true
		end
	end
	local function slow(p)
		local q = {}
		for key, v in p do
			if key == "swing" or key == "breathe" or key == "wobble" then
				continue
			elseif key == "gains" then
				local kept = {}
				for name, gv in v do
					if live[name] then
						kept[name] = copy(gv)
					end
				end
				q[key] = kept
			elseif key == "tilt_gains" then
				local kept = {}
				for _, tg in v do
					if live[tg.by] then
						table.insert(kept, copy(tg))
					end
				end
				q[key] = kept
			elseif key == "blend" then
				q[key] = { by = v.by, from = slow(v.from), to = slow(v.to) }
			elseif type(v) == "table" and v.period ~= nil then
				local c = copy(v)
				c.period = v.period * k
				q[key] = c
			elseif key == "period" then
				q[key] = v * k
			else
				q[key] = copy(v)
			end
		end
		return q
	end
	local hide, zero = {}, {}
	for _, n in r.hide or {} do
		hide[n] = true
	end
	for _, n in r.zero or {} do
		zero[n] = true
	end
	local out = {}
	for key, v in sheet do
		if
			key ~= "pieces"
			and key ~= "emitters"
			and key ~= "beams"
			and key ~= "fields"
			and key ~= "counts"
			and key ~= "events"
		then
			out[key] = v
		end
	end
	out.loop = sheet.loop * k
	out.fields = {}
	local flat = { shape = "ramp", t0 = 1e9, t1 = 2e9 }
	if sheet.events then
		out.events = {}
		for n, ev in sheet.events do
			local curves = {}
			for c, v in ev.curves do
				curves[c] = zero[c] and flat or v
			end
			local e = table.clone(ev)
			e.curves = curves
			out.events[n] = e
		end
	end
	out.pieces = {}
	for _, p in sheet.pieces do
		if not hide[p.name] then
			table.insert(out.pieces, slow(p))
		end
	end
	out.emitters, out.beams = {}, {}
	reducedCache[sheet] = out
	return out
end

-- The colours a world gate shows in place of its sheet's (owner 2026-11-30: "in world 2, gate back to world 1, particles
-- are supposed to be blue instead of purple"): nil in World 1 (the sheet's own violet); in World 2 a map from each
-- material's colour to the sheet's palettes.return_gate colour of that material (the World 1 return gate's palette,
-- proposed). Hex is upper case with "#".
function PortalMotion.Palette(sheet, world)
	local blue = world == 2 and sheet.palettes and sheet.palettes.return_gate
	if not blue then
		return nil
	end
	local map = {}
	for name, mat in sheet.materials or {} do
		if blue[name] then
			map[string.upper(mat.colour)] = string.upper(blue[name])
		end
	end
	return map
end

-- Whether the client builds a sheet piece (design doc 4.48, PORTAL_MOTION_SPEC "Uploads"): a piece of its own always, as its
-- uploaded mesh or a stand-in until that loads; a piece cut from a gate mesh (`from_mesh`: the Boss Gate's leaves and fire) only
-- as its uploaded mesh and only once the server stood the body in place of the whole open mesh (splitPlaced), so a leaf or the
-- fire never draws twice over BossGateOpen.
function PortalMotion.BuildsPiece(piece, hasMesh, splitPlaced)
	if not piece.from_mesh then
		return true
	end
	return hasMesh == true and splitPlaced == true
end

return PortalMotion
