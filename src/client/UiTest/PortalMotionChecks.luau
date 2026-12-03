--!nonstrict
-- Pure checks of the plaza portal motion (design doc 4.48 "Plaza portal motion", docs/PORTAL_MOTION_SPEC.md), shared by the
-- offline run (tools/lune/portal_motion_test.luau, with the motion.py fixture and the JSON sheets) and the in-game scenario
-- ui_portal_motion (UiPortalMotion, without them). No Instance and no service: CFrame and Vector3 only.
--
-- The modules under test (Client/PortalMotion and Client/PortalMotionSheets; both load without `game`):
--   PortalMotionSheets[name]   the motion sheet tools/blender/portals/motion/<name>.json, decoded as is (same keys, arrays
--                              as arrays), at least the four picks below.
--   PortalMotion.LANDMARKS     which sheet each landmark plays: { WorldPortal = { Sheet = "world_portal_tidal3" },
--                              RaceStart = { Sheet = "race_start_gyro" }, BossGate = { Sheet = "boss_gate_gyre3",
--                              Closed = "boss_gate_gyre2", Skip = { names of gyre3's pieces and emitters not used } } }
--   PortalMotion.Pose(sheet, pieceIndex, t, opts) -> CFrame, Vector3 scale, glow, alpha
--                              motion.py pose() of sheet.pieces[pieceIndex] at clock t (seconds) in the portal's local
--                              frame turned into Roblox's: position (x, z, -y), turn conjugated the same way (a mesh's long
--                              axis, sheet-local +z, is the CFrame's UpVector), scale on the CFrame's local X, Y (long
--                              axis), Z. opts (optional): { states = { near = 0..1 }, eventAt = { open = clock time the
--                              Boss Gate's open began } }; no eventAt.open = the event has not begun (closed).
--   PortalMotion.Reduced(sheet) -> sheet
--                              motion.py reduced(): the Reduced Motion sheet (slow drift, no field, hidden pieces gone, no
--                              emitters and no beams).
--   PortalMotion.Emission(sheet, emitterIndex, t, opts) -> 0..1
--                              the emitter's rate multiplier: its "gate" as in tools/blender/portals/stage.py (1 without a
--                              gate); 0 whenever opts.reduceEffects (the Effects setting, REDUCED EFFECTS).
--                              Also 0 whenever opts.gateClosed (World 1's gate closed for this player, owner 2026-11-30).
--   PortalMotion.Palette(sheet, world) -> { ["#RRGGBB"] = "#RRGGBB" } or nil
--                              the colours a world gate shows in place of its sheet's (owner 2026-11-30): nil in World 1;
--                              in World 2 (the gate back to World 1) each material's colour -> its return-gate blue, from
--                              the sheet's palettes.return_gate. Hex upper case with "#".
--   PortalMotion.BuildsPiece(piece, hasMesh, splitPlaced) -> boolean
--                              whether the client builds a sheet piece: a piece of its own always (its uploaded mesh, or
--                              a stand-in when that has not loaded); a piece cut from a gate mesh (`from_mesh`: the Boss
--                              Gate's leaves and fire) only as its uploaded mesh and only once the server stood the body in
--                              place of BossGateOpen (splitPlaced), so a leaf or the fire never draws twice, as a box or a
--                              mesh, over the whole open mesh (design doc 4.48, PORTAL_MOTION_SPEC "Uploads").
--   PortalMotion.EmitterTexture(keys, sheetName, emitterName) -> "rbxassetid://<id>" or nil
--                              the uploaded texture of a sheet's emitter (docs/PORTAL_EXPORT.md "Emitter textures": the sheet
--                              names it, the exporter maps it to PortalFx_Glint, _Ember or _Shard), from Client/PortalPieceKeys
--                              (Emitters: sheet -> emitter -> texture key; Textures: texture key -> uploaded image id, 0 until
--                              reviewed). nil when the texture has no id.
--
-- Run(api, check): api = { PortalMotion, Sheets, Keys (Client/PortalPieceKeys), Fixture (optional:
-- tools/lune/portal_motion_fixture.json decoded), Json (optional: { [name] = the JSON sheet decoded) }, TextureLedger
-- (optional: tools/blender/portals/portal_textures.json decoded), Gate (the World Portal's spot: { At = Vector2 world (x, z)
-- of the gate, Toward = Vector2 world (x, z) of the spawn it faces, Floor = { MinX, MaxX, MinZ, MaxZ } world edges };
-- offline from Shared/SpawnArea, in game from the built WorldGate) }; check(name, value, limit, pass).
local Checks = {}

Checks.PICKS = {
	WorldPortal = "world_portal_tidal3",
	RaceStart = "race_start_gyro",
	BossGate = "boss_gate_gyre3",
	BossGateClosed = "boss_gate_gyre2",
}
Checks.SHEETS = { "world_portal_tidal3", "race_start_gyro", "boss_gate_gyre3", "boss_gate_gyre2" }
-- gyre3's closed look, which is not used (spec "Budget": its horn wisps and its moving seal and chains)
Checks.MAY_SKIP = { SealChains = true, HornWispL = true, HornWispR = true }
Checks.MAX_PIECES = 81 -- fixed (design doc 4.48 "Plaza effect budget")
Checks.MAX_EMITTERS = 16 -- fixed
Checks.REDUCED_TOP_SPEED = 2.1 -- studs/s: "no piece faster than about 2 studs/s" (fixed); motion.py's own top is 2.05
Checks.POS_TOL = 0.01 -- studs, against motion.py
Checks.ANGLE_TOL = 0.5 -- degrees, against motion.py
Checks.LOOK_TOL = 0.01 -- scale (relative past 1), glow, alpha
-- World gates (owner 2026-11-30, design doc 4.48 "World gates' particles and shards")
Checks.WORLD_GATE_SHARD_SCALE = 0.25 -- fixed: "75% downsize"
Checks.WORLD_GATE_SHARDS = { "^Leaf%d+$", "^Slab%d+$", "^Crystal%d+$" }
Checks.WORLD_GATE_SHARD_COUNT = 21 -- 7 leaves, 6 slabs, 8 crystals: the count stays
Checks.WORLD_GATE_SHARD_MAX = 2.5 -- studs: the largest part (a slab's lit heart, 9.4 long) at 0.25 is 2.35
Checks.WORLD_GATE_BOB_MAX = 0.25 -- studs: the bob cut with the size (proposed: 0.7 -> 0.175, 0.9 -> 0.225)
Checks.WORLD_GATE_EMITTER_SIZE = { RiftMotes = 0.21, CrownGlint = 0.18 } -- about 0.5 of 0.42 / 0.36 (proposed)
-- WORLD_REDESIGN_SPEC 4.4 "Shards inside the floor" (proposed, 2026-11-30): every shard's rotated box, posed from the sheet
-- with no player near and with a player near, at least this far inside every floor edge
Checks.WORLD_GATE_FLOOR_MARGIN = 1
Checks.WORLD_GATE_SLAB_RADIUS = 20.3 -- PORTAL_MOTION_SPEC "tidal3": the slab ring (proposed; 22.5 until 2026-11-30, then 20.5 left 0.91 inside)
Checks.WORLD_GATE_SWEEP = { Until = 30, Step = 0.05 } -- seconds: one slab turn (30 s) covers every phase of the rings
-- Each portal emitter's texture (docs/PORTAL_EXPORT.md "Emitter textures"): name pattern -> uploaded texture key
Checks.EMITTER_TEXTURES = {
	{ "^RiftMotes$", "PortalFx_Glint" },
	{ "^CrownGlint%d+$", "PortalFx_Glint" },
	{ "^PadSparks$", "PortalFx_Glint" },
	{ "^Embers$", "PortalFx_Ember" },
	{ "^Brazier[LR]$", "PortalFx_Ember" },
	{ "^ThornEmbers%d+$", "PortalFx_Ember" },
	{ "^SealBurst$", "PortalFx_Shard" },
}
function Checks.TextureKeyOf(emitterName)
	for _, row in Checks.EMITTER_TEXTURES do
		if string.match(emitterName, row[1]) then
			return row[2]
		end
	end
	return nil
end
Checks.BLUE_HUE = { 180, 215 } -- degrees: the return gate's blue (the World 1 swirl #46D2FF is 195)
Checks.VIOLET_HUE = { 240, 320 } -- degrees: the purple a return gate must not show
-- Not resized (owner 2026-11-30 named the world gates only): Race Start's and the Boss Gate's emitter sizes as built
Checks.OTHER_EMITTER_SIZE = {
	PadSparks = 0.3,
	Embers = 0.38,
	BrazierL = 0.3,
	BrazierR = 0.3,
	SealBurst = 0.5,
	ThornEmbers1 = 0.34,
	ThornEmbers4 = 0.34,
	ThornEmbers7 = 0.34,
	ThornEmbers10 = 0.34,
	HornWispL = 0.55,
	HornWispR = 0.55,
}
local SEAM_TIMES = { 0, 1.37, 2.91 }
local LONG_OPEN = -100 -- the open event began long ago: the open loop
local VISIBLE = 1e-3 -- a piece scaled under this is not there

local function angleDeg(a, b)
	local rel = a:Inverse() * b -- atan2 of the skew part and the trace: well conditioned near 0 (acos is not, in float32)
	local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = rel:GetComponents()
	local s = math.sqrt((r21 - r12) ^ 2 + (r02 - r20) ^ 2 + (r10 - r01) ^ 2)
	return math.deg(math.atan2(s, r00 + r11 + r22 - 1))
end
Checks.AngleDeg = angleDeg

-- Hue (degrees) and saturation of "#RRGGBB"
local function hueOf(hex)
	local r = tonumber(string.sub(hex, 2, 3), 16) / 255
	local g = tonumber(string.sub(hex, 4, 5), 16) / 255
	local b = tonumber(string.sub(hex, 6, 7), 16) / 255
	local hi, lo = math.max(r, g, b), math.min(r, g, b)
	local d = hi - lo
	if d < 1e-6 then
		return 0, 0
	end
	local h
	if hi == r then
		h = ((g - b) / d) % 6
	elseif hi == g then
		h = (b - r) / d + 2
	else
		h = (r - g) / d + 4
	end
	return h * 60, d / hi
end
Checks.HueOf = hueOf

local function isShard(name)
	for _, pat in Checks.WORLD_GATE_SHARDS do
		if string.match(name, pat) then
			return true
		end
	end
	return false
end
Checks.IsWorldGateShard = isShard

local function key(v) -- a stable text of a JSON value (sorted keys): two pieces with the same mesh are twins
	if type(v) ~= "table" then
		return tostring(v)
	end
	local ks = {}
	for k in v do
		table.insert(ks, tostring(k))
	end
	table.sort(ks)
	local out = {}
	for _, k in ks do
		local val = v[k]
		if val == nil then
			val = v[tonumber(k)]
		end
		table.insert(out, k .. "=" .. key(val))
	end
	return "{" .. table.concat(out, ",") .. "}"
end

local function list(offenders)
	local shown = {}
	for i = 1, math.min(#offenders, 6) do
		shown[i] = offenders[i]
	end
	local s = #offenders == 0 and "none" or table.concat(shown, "; ")
	if #offenders > 6 then
		s ..= ("; ... +%d more"):format(#offenders - 6)
	end
	return s
end

local function indexOf(sheet, name)
	for i, p in sheet.pieces do
		if p.name == name then
			return i
		end
	end
	return nil
end

local function emitterIndex(sheet, name)
	for i, e in sheet.emitters or {} do
		if e.name == name then
			return i
		end
	end
	return nil
end

-- Every check below needs the module; with none, one failing check says so.
function Checks.Run(api, check)
	local PM, Sheets = api.PortalMotion, api.Sheets
	check("portal_motion_module", PM ~= nil and "present" or "missing", "present", PM ~= nil)
	check("portal_motion_sheets_module", Sheets ~= nil and "present" or "missing", "present", Sheets ~= nil)
	if not (PM and Sheets) then
		return
	end
	local api_ok = type(PM.Pose) == "function"
		and type(PM.Reduced) == "function"
		and type(PM.Emission) == "function"
		and type(PM.LANDMARKS) == "table"
	check("portal_motion_api", api_ok and "Pose, Reduced, Emission, LANDMARKS" or "incomplete", "complete", api_ok)
	local missing = {}
	for _, name in Checks.SHEETS do
		if type(Sheets[name]) ~= "table" then
			table.insert(missing, name)
		end
	end
	check("sheets_present", list(missing), "none", #missing == 0)
	if not api_ok or #missing > 0 then
		return
	end

	local function pose(sheet, i, t, opts)
		return PM.Pose(sheet, i, t, opts)
	end
	local function visible(sheet, i, t, opts)
		local _, sc, _, alpha = pose(sheet, i, t, opts)
		return sc.X > VISIBLE and alpha > 0.01, sc
	end

	-- 1. The sheets are the JSON (generated from it, nothing hand-edited)
	if api.Json then
		local bad = {}
		local function same(a, b, path)
			if type(a) == "number" and type(b) == "number" then
				if math.abs(a - b) > 1e-9 then
					table.insert(bad, path)
				end
				return
			end
			if type(a) ~= type(b) then
				table.insert(bad, path .. " type")
				return
			end
			if type(a) ~= "table" then
				if a ~= b then
					table.insert(bad, path)
				end
				return
			end
			for k, v in b do
				same(a[k], v, path .. "." .. tostring(k))
			end
			for k in a do
				if b[k] == nil then
					table.insert(bad, path .. "." .. tostring(k) .. " extra")
				end
			end
		end
		for _, name in Checks.SHEETS do
			same(Sheets[name], api.Json[name], name)
		end
		check("sheets_match_json", list(bad), "none", #bad == 0)
	end

	-- 2. Pose against motion.py (tools/blender/portals/portal_motion_fixture.py)
	if api.Fixture then
		local reduced = {}
		local function sheetFor(name, mode)
			if mode == "reduced" then
				reduced[name] = reduced[name] or PM.Reduced(Sheets[name])
				return reduced[name]
			end
			return Sheets[name]
		end
		local bad, worstPos, worstAng, worstLook = {}, 0, 0, 0
		for _, r in api.Fixture.poses do
			local name, mode, piece, t, near, openAt = r[1], r[2], r[3], r[4], r[5], r[6]
			local sheet = sheetFor(name, mode)
			local i = indexOf(sheet, piece)
			local opts = {}
			if near ~= -1 then
				opts.states = { near = near }
			end
			if openAt ~= false then
				opts.eventAt = { open = openAt }
			end
			local label = ("%s %s %s t=%s"):format(name, mode, piece, tostring(t))
			if not i then
				table.insert(bad, label .. " missing")
				continue
			end
			local ok, cf, sc, glow, alpha = pcall(PM.Pose, sheet, i, t, opts)
			if not ok or typeof(cf) ~= "CFrame" or typeof(sc) ~= "Vector3" then
				table.insert(bad, label .. " " .. (ok and "bad returns" or tostring(cf)))
				continue
			end
			local want = CFrame.new(r[7], r[8], r[9], r[11], r[12], r[13], r[10])
			local wantScale = Vector3.new(r[14], r[15], r[16])
			local dPos = (cf.Position - want.Position).Magnitude
			local dAng = wantScale.X > 0.01 and angleDeg(cf, want) or 0
			local dScale = 0
			for _, ax in { "X", "Y", "Z" } do
				dScale = math.max(dScale, math.abs(sc[ax] - wantScale[ax]) / math.max(1, math.abs(wantScale[ax])))
			end
			local dLook = math.max(dScale, math.abs((glow or -1e9) - r[17]), math.abs((alpha or -1e9) - r[18]))
			worstPos, worstAng, worstLook =
				math.max(worstPos, dPos), math.max(worstAng, dAng), math.max(worstLook, dLook)
			if dPos > Checks.POS_TOL or dAng > Checks.ANGLE_TOL or dLook > Checks.LOOK_TOL then
				table.insert(bad, ("%s pos %.3f ang %.2f look %.3f"):format(label, dPos, dAng, dLook))
			end
		end
		check("pose_matches_motion_py", list(bad), "none", #bad == 0)
		check("pose_worst_position_studs", worstPos, Checks.POS_TOL, worstPos <= Checks.POS_TOL)
		check("pose_worst_turn_degrees", worstAng, Checks.ANGLE_TOL, worstAng <= Checks.ANGLE_TOL)
		check("pose_worst_look", worstLook, Checks.LOOK_TOL, worstLook <= Checks.LOOK_TOL)
		local badEm = {}
		for _, r in api.Fixture.emission do
			local opts = r[5] ~= false and { eventAt = { open = r[5] } } or nil
			local ok, got = pcall(PM.Emission, Sheets[r[1]], r[2], r[4], opts)
			if not ok or type(got) ~= "number" or math.abs(got - r[6]) > Checks.LOOK_TOL then
				table.insert(
					badEm,
					("%s %s t=%s got %s want %s"):format(r[1], r[3], tostring(r[4]), tostring(got), r[6])
				)
			end
		end
		check("emission_matches_stage_py", list(badEm), "none", #badEm == 0)
	end

	-- 3. Seamless loops: the picture at t + loop is the picture at t (a ring of twins may have moved one place on), in
	-- every play mode and in the Reduced sheets
	local function seam(label, sheet, opts)
		local L, bad = sheet.loop, {}
		for _, t in SEAM_TIMES do
			local at = {}
			for i, p in sheet.pieces do
				local cf, sc, glow, alpha = pose(sheet, i, t, opts)
				at[i] = { key = key(p.mesh), cf = cf, sc = sc, glow = glow, alpha = alpha }
			end
			for i, p in sheet.pieces do
				local cf, sc, glow, alpha = pose(sheet, i, t + L, opts)
				local k, best = key(p.mesh), nil
				for _, a in at do
					if a.key == k then
						local d = (a.cf.Position - cf.Position).Magnitude + (a.sc - sc).Magnitude
						if not best or d < best.d then
							best = { d = d, a = a }
						end
					end
				end
				local a = best and best.a
				local ok = a ~= nil
					and best.d <= Checks.POS_TOL
					and (sc.X <= 0.01 or angleDeg(a.cf, cf) <= Checks.ANGLE_TOL)
					and math.abs(a.glow - glow) <= Checks.LOOK_TOL
					and math.abs(a.alpha - alpha) <= Checks.LOOK_TOL
				if not ok then
					table.insert(bad, ("%s t=%s"):format(p.name, tostring(t)))
				end
			end
		end
		check("seam_" .. label, list(bad), "none", #bad == 0)
	end
	local open = { eventAt = { open = LONG_OPEN } }
	seam("world_portal", Sheets.world_portal_tidal3)
	seam("world_portal_near", Sheets.world_portal_tidal3, { states = { near = 1 } })
	seam("race_start", Sheets.race_start_gyro)
	seam("boss_gate_closed", Sheets.boss_gate_gyre2)
	seam("boss_gate_open", Sheets.boss_gate_gyre3, open)
	for _, name in Checks.SHEETS do
		local slow = PM.Reduced(Sheets[name])
		seam("reduced_" .. name, slow)
		if slow.events then
			seam("reduced_open_" .. name, slow, open)
		end
	end

	-- 4. The picks and the plaza budget (fixed: 81 moving pieces, 16 emitters; pieces cut from the gate meshes count apart)
	local L = PM.LANDMARKS
	local picks = L.WorldPortal
		and L.WorldPortal.Sheet == Checks.PICKS.WorldPortal
		and L.RaceStart
		and L.RaceStart.Sheet == Checks.PICKS.RaceStart
		and L.BossGate
		and L.BossGate.Sheet == Checks.PICKS.BossGate
		and L.BossGate.Closed == Checks.PICKS.BossGateClosed
	check("landmarks_play_the_picks", picks == true, true, picks == true)
	local badSkip = {}
	for _, name in (L.BossGate and L.BossGate.Skip) or {} do
		if not Checks.MAY_SKIP[name] then
			table.insert(badSkip, name)
		end
	end
	check("boss_gate_skips_only_the_closed_look", list(badSkip), "none", #badSkip == 0)
	local pieces, emitters = 0, 0
	for _, land in { "WorldPortal", "RaceStart", "BossGate" } do
		local row = L[land]
		if not row then
			continue
		end
		local skip, seenP, seenE = {}, {}, {}
		for _, n in row.Skip or {} do
			skip[n] = true
		end
		for _, sheetName in { row.Sheet, row.Closed } do
			local sheet = sheetName and Sheets[sheetName]
			for _, p in sheet and sheet.pieces or {} do
				if not p.from_mesh and not skip[p.name] and not seenP[p.name] then
					seenP[p.name], pieces = true, pieces + 1
				end
			end
			for _, e in sheet and sheet.emitters or {} do
				if not skip[e.name] and not seenE[e.name] then
					seenE[e.name], emitters = true, emitters + 1
				end
			end
		end
	end
	check("plaza_moving_pieces", pieces, Checks.MAX_PIECES, pieces > 0 and pieces <= Checks.MAX_PIECES)
	check("plaza_emitters", emitters, Checks.MAX_EMITTERS, emitters <= Checks.MAX_EMITTERS)

	-- 5. Reduced Motion (fixed part): slow drift, no piece faster than about 2 studs/s, no pulse, flash, ripple or tide (glow,
	-- alpha and size hold still), no emitter and no beam, the near state ignored; the Boss Gate's change has no charge-in
	-- and no ring of light
	local tooFast, flicker, noEmit, nearMoves = {}, {}, {}, {}
	for _, name in Checks.SHEETS do
		local slow = PM.Reduced(Sheets[name])
		if #(slow.emitters or {}) > 0 or #(slow.beams or {}) > 0 then
			table.insert(noEmit, name)
		end
		local modes = { { label = "", opts = nil } }
		if slow.events then
			table.insert(modes, { label = " open", opts = open })
		end
		for _, m in modes do
			local top, n = 0, math.floor(slow.loop / 0.4)
			for i, p in slow.pieces do
				local _, sc0, glow0, alpha0 = pose(slow, i, 0, m.opts)
				for s = 0, n do
					local t = s * 0.4
					local a, sa, glow, alpha = pose(slow, i, t, m.opts)
					local b, sb = pose(slow, i, t + 0.004, m.opts)
					-- pieces under a third of their rest size are left out (a small shard's rest is its own scale)
					local rest = (p.scale and p.scale >= 0.1) and p.scale or 1
					if sa.X > 0.33 * rest and sb.X > 0.33 * rest then
						top = math.max(top, (b.Position - a.Position).Magnitude / 0.004)
					end
					if
						math.abs(glow - glow0) > Checks.LOOK_TOL
						or math.abs(alpha - alpha0) > Checks.LOOK_TOL
						or (sa - sc0).Magnitude > Checks.LOOK_TOL
					then
						table.insert(flicker, ("%s%s %s t=%.1f"):format(name, m.label, p.name, t))
						break
					end
				end
				if name == Checks.PICKS.WorldPortal then
					local a = pose(slow, i, 3.3, m.opts)
					local b = pose(slow, i, 3.3, { states = { near = 1 } })
					if (a.Position - b.Position).Magnitude > Checks.POS_TOL or angleDeg(a, b) > Checks.ANGLE_TOL then
						table.insert(nearMoves, p.name)
					end
				end
			end
			if top > Checks.REDUCED_TOP_SPEED then
				table.insert(tooFast, ("%s%s %.2f"):format(name, m.label, top))
			end
		end
	end
	check("reduced_top_speed", list(tooFast), "none", #tooFast == 0)
	check("reduced_no_pulse_or_flash", list(flicker), "none", #flicker == 0)
	check("reduced_no_emitters_or_beams", list(noEmit), "none", #noEmit == 0)
	check("reduced_ignores_near", list(nearMoves), "none", #nearMoves == 0)
	local gyre3 = Sheets[Checks.PICKS.BossGate]
	local curves = gyre3.events.open.curves
	local breakAt = curves.swap.t0 -- the seal breaks
	do
		local slow, bad = PM.Reduced(gyre3), {}
		local change = { eventAt = { open = 0 } }
		for i, p in slow.pieces do
			if p.name == "ShockRing" then
				table.insert(bad, "ShockRing present")
			end
			if string.match(p.name, "^Thorn") or string.match(p.name, "^Shrapnel") then
				for _, tau in { 0.25 * breakAt, 0.5 * breakAt, 0.9 * breakAt } do
					if visible(slow, i, tau, change) then
						table.insert(bad, ("%s charges in at %.2f"):format(p.name, tau))
						break
					end
				end
			end
		end
		check("reduced_change_plain", list(bad), "none", #bad == 0)
	end

	-- 6. REDUCED EFFECTS: every portal emitter off, whatever the gate is doing
	do
		local bad = {}
		for _, name in Checks.SHEETS do
			local sheet = Sheets[name]
			for e, em in sheet.emitters or {} do
				for _, opts in
					{
						{ reduceEffects = true },
						{ reduceEffects = true, eventAt = { open = LONG_OPEN } },
						{ reduceEffects = true, eventAt = { open = 0 } },
					}
				do
					for _, t in { 0.37, breakAt + 0.1, 2.113 } do
						local rate = PM.Emission(sheet, e, t, opts)
						if rate ~= 0 then
							table.insert(bad, ("%s %s t=%.2f %s"):format(name, em.name, t, tostring(rate)))
						end
					end
				end
			end
		end
		check("reduce_effects_emitters_off", list(bad), "none", #bad == 0)
	end

	-- 7. Boss Gate closed (owner 2026-11-29, "closed gyre2"): bare; nothing but the seam glow, which beats; no emitter
	do
		local closed, shown, emitting = Sheets[Checks.PICKS.BossGateClosed], {}, {}
		local seamI = indexOf(closed, "SeamGlow")
		local lo, hi = math.huge, -math.huge
		for s = 0, math.floor(closed.loop / 0.1) do
			local t = s * 0.1
			for i, p in closed.pieces do
				if p.name ~= "SeamGlow" and not shown[p.name] and visible(closed, i, t) then
					shown[p.name] = true
					table.insert(shown, p.name)
				end
			end
			for e, em in closed.emitters or {} do
				if PM.Emission(closed, e, t) > 0 and not emitting[em.name] then
					emitting[em.name] = true
					table.insert(emitting, em.name)
				end
			end
			if seamI then
				local _, _, glow = pose(closed, seamI, t)
				lo, hi = math.min(lo, glow), math.max(hi, glow)
			end
		end
		check("closed_gate_bare", list(shown), "none", #shown == 0)
		check("closed_gate_no_emitter", list(emitting), "none", #emitting == 0)
		check("closed_seam_glow_beats", seamI and (hi - lo) or "no SeamGlow", ">= 0.5", seamI ~= nil and hi - lo >= 0.5)
	end

	-- 8. The change (owner 2026-11-29, gyre3 and "Swinging doors"), timed by the sheet's own curves: the thorns and small
	-- stones push out of the doors' seam, growing; the seal breaks with one ring of light that is gone again and a burst of
	-- sparks; the two door leaves appear and swing back; then the open ring
	do
		local change = { eventAt = { open = 0 } }
		local seamCentre = gyre3.pieces[indexOf(gyre3, "SeamGlow")].centre
		local seamAt = Vector3.new(seamCentre[1], seamCentre[3], -seamCentre[2])
		local emergeEnd = (curves.emerge or curves.charge).t1
		local early, late = 0.45 * emergeEnd, 0.95 * emergeEnd
		local bad = {}
		for i, p in gyre3.pieces do
			if string.match(p.name, "^Thorn") or string.match(p.name, "^Shrapnel") then
				local cfA, scA = pose(gyre3, i, early, change)
				local _, scB = pose(gyre3, i, late, change)
				local cfOpen = pose(gyre3, i, 3.71, open)
				if visible(gyre3, i, 0.01, change) then
					table.insert(bad, p.name .. " there before the charge")
				elseif not (scA.X > 0.02 and scB.X > scA.X) then
					table.insert(bad, ("%s does not grow (%.3f, %.3f)"):format(p.name, scA.X, scB.X))
				elseif (cfA.Position - seamAt).Magnitude > (cfOpen.Position - seamAt).Magnitude * 0.5 then
					table.insert(bad, p.name .. " not out of the seam")
				end
			end
		end
		check("change_charge_in", list(bad), "none", #bad == 0)
		local ring = indexOf(gyre3, "ShockRing")
		local shockEnd = curves.shockw.t2
		local _, scMid, _, aMid = pose(gyre3, ring, breakAt + 0.2, change)
		local _, scLate = pose(gyre3, ring, breakAt + 0.4, change)
		local shownBefore = visible(gyre3, ring, 0.9 * breakAt, change)
		local shownAfter = visible(gyre3, ring, shockEnd + 0.1, change) or visible(gyre3, ring, 3.71, open)
		local ringOk = aMid > 0.3 and scLate.X > scMid.X and not shownBefore and not shownAfter
		check(
			"change_one_ring_of_light",
			("alpha %.2f, grows %s, before %s, after %s"):format(
				aMid,
				tostring(scLate.X > scMid.X),
				tostring(shownBefore),
				tostring(shownAfter)
			),
			"seen at the break only",
			ringOk
		)
		local burst = emitterIndex(gyre3, "SealBurst")
		local burstOk = burst ~= nil
			and PM.Emission(gyre3, burst, breakAt + 0.1, change) > 0.5
			and PM.Emission(gyre3, burst, 0.5 * breakAt, change) == 0
			and PM.Emission(gyre3, burst, shockEnd + 0.5, change) == 0
		check("change_seal_burst", burstOk == true, true, burstOk == true)
		local doors = {}
		for _, leaf in { "LeafL", "LeafR" } do
			local i = indexOf(gyre3, leaf)
			if not i or gyre3.pieces[i].from_mesh ~= "BossGateOpen" then
				table.insert(doors, leaf .. " not a separate part of the open mesh")
				continue
			end
			if visible(gyre3, i, 0.9 * breakAt, change) then
				table.insert(doors, leaf .. " there before the break")
			end
			local a = pose(gyre3, i, breakAt + 0.05, change)
			local b = pose(gyre3, i, curves.doors.t1 + 0.6, change)
			local swing = angleDeg(a, b)
			if swing < 60 then
				table.insert(doors, ("%s swings %.1f degrees"):format(leaf, swing))
			end
		end
		check("change_doors_swing", list(doors), "none", #doors == 0)
	end

	-- 9. World gates (owner 2026-11-30): small shards in both worlds (0.25, "75% downsize"), each about its own place;
	-- smaller particles; World 1's gate closed for the player: no particle, the shards still move; World 2's gate blue
	do
		local wp = Sheets[Checks.PICKS.WorldPortal]
		local bad, n = {}, 0
		for i, p in wp.pieces do
			if not isShard(p.name) then
				continue
			end
			n += 1
			local drawn = table.clone(p)
			drawn.scale = nil
			local probe = { pieces = { drawn } }
			setmetatable(probe, { __index = wp })
			for _, t in { 0.37, 2.113 } do
				local cf, sc = pose(wp, i, t)
				local cf1, sc1 = pose(probe, 1, t)
				if p.scale ~= Checks.WORLD_GATE_SHARD_SCALE then
					table.insert(bad, ("%s scale %s"):format(p.name, tostring(p.scale)))
					break
				elseif math.abs(sc.X - sc1.X * Checks.WORLD_GATE_SHARD_SCALE) > 1e-6 then
					table.insert(bad, ("%s size %.3f of drawn %.3f"):format(p.name, sc.X, sc1.X))
					break
				elseif (cf.Position - cf1.Position).Magnitude > Checks.POS_TOL then
					table.insert(bad, p.name .. " left its orbit")
					break
				end
			end
		end
		check("world_gate_shard_scale", list(bad), "none", #bad == 0)
		check("world_gate_shard_count", n, Checks.WORLD_GATE_SHARD_COUNT, n == Checks.WORLD_GATE_SHARD_COUNT)
		local bobs = {}
		for _, p in wp.pieces do
			if isShard(p.name) and p.bob and p.bob.amp > Checks.WORLD_GATE_BOB_MAX then
				table.insert(bobs, ("%s %.3f"):format(p.name, p.bob.amp))
			end
		end
		check("world_gate_shard_bob_small", list(bobs), "none", #bobs == 0)
		local sizes = {}
		for _, em in wp.emitters or {} do
			local want = Checks.WORLD_GATE_EMITTER_SIZE[(string.gsub(em.name, "%d+$", ""))]
			if not want or math.abs(em.size - want) > 1e-9 then
				table.insert(sizes, ("%s %s"):format(em.name, tostring(em.size)))
			end
		end
		check("world_gate_emitter_size", list(sizes), "none", #sizes == 0)
		local others = {}
		for _, name in { Checks.PICKS.RaceStart, Checks.PICKS.BossGate, Checks.PICKS.BossGateClosed } do
			for _, p in Sheets[name].pieces do
				if p.scale ~= nil and p.scale ~= 0.0001 then
					table.insert(others, ("%s %s scale %s"):format(name, p.name, tostring(p.scale)))
				end
			end
			for _, em in Sheets[name].emitters or {} do
				if Checks.OTHER_EMITTER_SIZE[em.name] ~= em.size then
					table.insert(others, ("%s %s size %s"):format(name, em.name, tostring(em.size)))
				end
			end
		end
		check("other_landmarks_not_resized", list(others), "none", #others == 0)

		-- Closed for this player: every emitter off, the motion unchanged
		local closed = { gateClosed = true }
		local on, offOpen = {}, 0
		for e, em in wp.emitters or {} do
			for _, t in { 0.37, 2.113 } do
				if PM.Emission(wp, e, t, closed) ~= 0 then
					table.insert(on, ("%s t=%.2f"):format(em.name, t))
				end
				offOpen += PM.Emission(wp, e, t) > 0 and 0 or 1
			end
		end
		check("closed_world_gate_emitters_off", list(on), "none", #on == 0)
		check("open_world_gate_emitters_on", offOpen, 0, offOpen == 0)
		local still, moving = {}, 0
		for i, p in wp.pieces do
			local a = pose(wp, i, 0.37, closed)
			local b = pose(wp, i, 0.37)
			local c = pose(wp, i, 2.113, closed)
			if (a.Position - b.Position).Magnitude > Checks.POS_TOL or angleDeg(a, b) > Checks.ANGLE_TOL then
				table.insert(still, p.name)
			end
			if (a.Position - c.Position).Magnitude > 0.05 or angleDeg(a, c) > 1 then
				moving += 1
			end
		end
		check("closed_world_gate_same_motion", list(still), "none", #still == 0)
		check("closed_world_gate_shards_move", moving, ">= half of " .. #wp.pieces, moving * 2 >= #wp.pieces)

		-- World 2's gate back to World 1: blue, not purple; World 1's keeps its own colours
		local okApi = type(PM.Palette) == "function"
		check("palette_api", okApi and "present" or "missing", "present", okApi)
		if okApi then
			check("world1_gate_own_colours", PM.Palette(wp, 1) == nil, true, PM.Palette(wp, 1) == nil)
			local map, notBlue = PM.Palette(wp, 2), {}
			for name, mat in wp.materials or {} do
				local to = map and map[string.upper(mat.colour)]
				local h, sat = 0, 0
				if to then
					h, sat = hueOf(to)
				end
				if not to or sat < 0.05 or h < Checks.BLUE_HUE[1] or h > Checks.BLUE_HUE[2] then
					table.insert(notBlue, ("%s %s -> %s"):format(name, mat.colour, tostring(to)))
				end
			end
			check("return_gate_blue", list(notBlue), "none", #notBlue == 0)
		end
	end

	-- 9b. The World Portal's shards over the floor (WORLD_REDESIGN_SPEC 4.4 "Shards inside the floor", PORTAL_MOTION_SPEC
	-- "tidal3", 2026-11-30): each Leaf, Slab and Crystal posed from the sheet over one slab turn, no player near and a player
	-- near, its box (mesh.size, per axis the larger of it and its `add` meshes, times the pose scale) turned by the pose and
	-- placed in the gate's frame as Client/PortalMotionView flatFrame (CFrame.lookAt(here, here - face), face toward the
	-- spawn); the box's world x, z reach at least WORLD_GATE_FLOOR_MARGIN inside every floor edge
	do
		local wp = Sheets[Checks.PICKS.WorldPortal]
		local radii = {}
		for _, p in wp.pieces do
			if string.match(p.name, "^Slab%d+$") and p.radius ~= Checks.WORLD_GATE_SLAB_RADIUS then
				table.insert(radii, ("%s %s"):format(p.name, tostring(p.radius)))
			end
		end
		check("world_portal_slab_radius", list(radii), Checks.WORLD_GATE_SLAB_RADIUS, #radii == 0)

		local gate = api.Gate
		-- gate = { At, Face (the gate's front, x z) or Toward (a point it faces), RimGap(x, z) (studs inside the plateau's rim,
		-- the Sakura Dojo Hub) or Floor (a box, before it), MinX (optional: no shard west of it, margin 0) }. Option A (owner 2026-12-01, design doc 4.43 item 9, WRS 4.5 "World
		-- Portal spot, option A"): the gate turned 10 degrees left of the spawn, the shards at least 1 inside the rim.
		if not (gate and gate.At and (gate.Face or gate.Toward) and (gate.RimGap or gate.Floor)) then
			check("world_portal_shards_inside_floor", "no gate spot or floor given", "inside by 1", false)
		else
			local here = Vector3.new(gate.At.X, 0, gate.At.Y)
			local face = gate.Face and Vector3.new(gate.Face.X, 0, gate.Face.Y)
				or Vector3.new(gate.Toward.X - gate.At.X, 0, gate.Toward.Y - gate.At.Y)
			face = face.Magnitude > 1e-3 and face.Unit or Vector3.new(0, 0, 1)
			-- CFrame.lookAt(here, here - face) built by hand: lune 0.10's CFrame.lookAt turns the wrong way off the axes
			local frame = CFrame.fromMatrix(here, (-face):Cross(Vector3.new(0, 1, 0)), Vector3.new(0, 1, 0))
			local fl, margin = gate.Floor, Checks.WORLD_GATE_FLOOR_MARGIN
			local reach = { MinX = math.huge, MaxX = -math.huge, MinZ = math.huge, MaxZ = -math.huge }
			local worst = {}
			for i, p in wp.pieces do
				if not isShard(p.name) then
					continue
				end
				local m = p.mesh or {}
				local sz = table.clone(m.size or { 0, 0, 0 })
				for _, a in m.add or {} do
					for k = 1, 3 do
						sz[k] = math.max(sz[k], a.size[k])
					end
				end
				-- sheet (x, y, z) -> Roblox local (x, z, y): the long axis (sheet z) is the CFrame's UpVector
				local half = Vector3.new(sz[1], sz[3], sz[2]) / 2
				for _, near in { 0, 1 } do
					local opts = { states = { near = near } }
					local steps = math.floor(Checks.WORLD_GATE_SWEEP.Until / Checks.WORLD_GATE_SWEEP.Step + 0.5)
					for n = 0, steps do
						local t = n * Checks.WORLD_GATE_SWEEP.Step
						local cf, sc = pose(wp, i, t, opts)
						local w = frame * cf
						local h = half * sc
						local ex = math.abs(w.RightVector.X) * h.X
							+ math.abs(w.UpVector.X) * h.Y
							+ math.abs(w.LookVector.X) * h.Z
						local ez = math.abs(w.RightVector.Z) * h.X
							+ math.abs(w.UpVector.Z) * h.Y
							+ math.abs(w.LookVector.Z) * h.Z
						local x, z = w.Position.X, w.Position.Z
						if gate.MinX then -- WRS 4.5 table: the World Portal "kept inside x >= -92" (margin 0)
							local wx = x - ex - gate.MinX
							if not worst.West or wx < worst.West.gap then
								worst.West = { gap = wx, what = ("%s near %d t %.2f"):format(p.name, near, t) }
							end
						end
						if gate.RimGap then
							local g = math.min(
								gate.RimGap(x - ex, z - ez),
								gate.RimGap(x - ex, z + ez),
								gate.RimGap(x + ex, z - ez),
								gate.RimGap(x + ex, z + ez)
							)
							if not worst.Rim or g < worst.Rim.gap then
								worst.Rim = { gap = g, what = ("%s near %d t %.2f"):format(p.name, near, t) }
							end
							continue
						end
						for edge, gap in
							{
								MinX = x - ex - fl.MinX,
								MaxX = fl.MaxX - (x + ex),
								MinZ = z - ez - fl.MinZ,
								MaxZ = fl.MaxZ - (z + ez),
							}
						do
							if not worst[edge] or gap < worst[edge].gap then
								worst[edge] = { gap = gap, what = ("%s near %d t %.2f"):format(p.name, near, t) }
							end
						end
						reach.MinX, reach.MaxX = math.min(reach.MinX, x - ex), math.max(reach.MaxX, x + ex)
						reach.MinZ, reach.MaxZ = math.min(reach.MinZ, z - ez), math.max(reach.MaxZ, z + ez)
					end
				end
			end
			local bad, least = {}, math.huge
			if worst.Rim then
				least = worst.Rim.gap
				if least < margin then
					table.insert(bad, ("rim: %s %.2f inside"):format(worst.Rim.what, least))
				end
			end
			for _, edge in { "MinX", "MaxX", "MinZ", "MaxZ" } do
				local wv = worst[edge]
				if wv then
					least = math.min(least, wv.gap)
					if wv.gap < margin then
						table.insert(
							bad,
							("%s edge %.2f: %s reaches %.2f, %.2f inside"):format(
								edge,
								fl[edge],
								wv.what,
								reach[edge],
								wv.gap
							)
						)
					end
				end
			end
			check(
				"world_portal_shards_inside_floor",
				#bad == 0 and ("least %.2f inside"):format(least) or list(bad),
				"inside by " .. margin,
				least ~= math.huge and #bad == 0
			)
			if gate.MinX then
				local wv = worst.West
				check(
					"world_portal_shards_east_of_min_x",
					wv and ("%.2f east of x %.0f (%s)"):format(wv.gap, gate.MinX, wv.what) or "no shards",
					"0",
					wv ~= nil and wv.gap >= 0
				)
			end
		end
	end

	-- 10. The Boss Gate's open mesh in parts (owner 2026-11-29, "Swinging doors"; design doc 4.48): the leaves and the fire are
	-- built only from their uploaded meshes once the body has replaced BossGateOpen; a piece of its own keeps its stand-in
	do
		local builds = PM.BuildsPiece
		local fails = {}
		if type(builds) ~= "function" then
			table.insert(fails, "PortalMotion.BuildsPiece missing")
		else
			local cut, own = { name = "LeafL", from_mesh = "BossGateOpen" }, { name = "Thorn01" }
			for _, case in
				{
					{ own, false, false, true, "own piece, no mesh: stand-in" },
					{ own, true, false, true, "own piece, mesh" },
					{ cut, false, false, false, "gate part, no mesh, whole open mesh" },
					{ cut, false, true, false, "gate part, no mesh: never a stand-in" },
					{ cut, true, false, false, "gate part, mesh, whole open mesh still standing" },
					{ cut, true, true, true, "gate part, mesh, body in place" },
				}
			do
				if builds(case[1], case[2], case[3]) ~= case[4] then
					table.insert(fails, case[5])
				end
			end
		end
		check("gate_parts_replace_open_mesh", list(fails), "none", #fails == 0)
	end

	-- 11. Emitter textures (docs/PORTAL_EXPORT.md "Emitter textures", uploaded 2026-11-30): every emitter a landmark uses has
	-- its uploaded texture: the one its sheet names, by id (offline: the id in the ledger)
	do
		local keys, ledger, wrong = api.Keys, api.TextureLedger, {}
		if type(PM.EmitterTexture) ~= "function" or type(keys) ~= "table" then
			table.insert(wrong, "PortalMotion.EmitterTexture or Client/PortalPieceKeys missing")
		else
			for land, row in PM.LANDMARKS do
				local skip = {}
				for _, n in row.Skip or {} do
					skip[n] = true
				end
				for _, sheetName in { row.Sheet, row.Closed } do
					for _, em in Sheets[sheetName] and Sheets[sheetName].emitters or {} do
						if skip[em.name] then
							continue
						end
						local texKey = Checks.TextureKeyOf(em.name)
						local got = PM.EmitterTexture(keys, sheetName, em.name)
						local id = got and tonumber(string.match(got, "^rbxassetid://(%d+)$"))
						local mapped = keys.Emitters and keys.Emitters[sheetName] and keys.Emitters[sheetName][em.name]
						local want = ledger and texKey and ledger[texKey] and tonumber(ledger[texKey].Image)
						if not texKey or mapped ~= texKey then
							table.insert(
								wrong,
								("%s/%s maps to %s, not %s"):format(land, em.name, tostring(mapped), tostring(texKey))
							)
						elseif not id or id == 0 then
							table.insert(wrong, ("%s/%s no texture id (%s)"):format(land, em.name, tostring(got)))
						elseif ledger and id ~= want then
							table.insert(wrong, ("%s/%s id %d, ledger %s"):format(land, em.name, id, tostring(want)))
						end
					end
				end
			end
		end
		check("emitter_textures_uploaded", list(wrong), "none", #wrong == 0)
	end
end

return Checks
