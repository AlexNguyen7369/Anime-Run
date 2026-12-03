--!nonstrict
-- The Summon altar's motion in game (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" item 9: M1 "Summon Surge", M3 the
-- altar budget, M4 Reduced Motion, M5 REDUCED EFFECTS, M6 / SM1 the 2 s summon moment; WORLD_REDESIGN_SPEC 4.5 "Altar
-- motion and floor", "Build answers", "Stalls" S4), written before the build. Method of design doc 4.48
-- (docs/PORTAL_MOTION_SPEC.md): closed-form motion replayed by the client (Client/AltarMotionView, Client/HubPieceMotion,
-- Server/AltarBroadcast firing Remotes.AltarSummoned on each summon to players near the court; meshes through
-- Server/AltarPieceLoader).
-- Checks, both worlds (World 1 the lotus, World 2 the twin roof):
--   altar_sheets_*            the loop and moment sheets of Shared/AltarMotionSheets exist, generated from the JSON
--   altar_budget_*            per court: <= 30 new moving pieces, <= 16 cut pieces, <= 6 emitters, <= 150 particles (M3)
--   altar_seam_*              each loop closes (pose at 0 = pose at the loop, a ring may come back a whole knob step)
--   altar_handback_*          the moment starts and hands back seamlessly at 20 phases of the loop (and under Reduced Motion)
--   altar_reduced_*           Reduced Motion: period x4, no breath / beat / surge / burst, spirits and the summon ring
--                             hidden, no emitter, the moment a slow 1-stud lift and glow, top speed <= 2 studs/s (rims too)
--   altar_effects_*           REDUCED EFFECTS: every emitter off, the pieces keep moving
--   altar_broadcast_*         someone's summon: one broadcast per summon, only to players within 300 studs of the court,
--                             spammed summons while a moment plays start nothing (Server/AltarBroadcast)
--   hub_stall_*               the Market ring and the Shop gem stop under Reduced Motion and REDUCED EFFECTS (S4); the
--                             pedestal hoops drift slowly under Reduced Motion and keep turning under REDUCED EFFECTS
-- Pure part `Tests.Run(deps, check)`: no Instance and no service, so tools/lune/altar_motion_test.luau runs it offline with
-- Client/PortalMotion (the server mock mounts no src/client). In Studio `Tests.altar_motion()` finds the same modules.
local Tests = {}

Tests.SEAM_TOL = 1e-3 -- studs + scale + radians + glow + alpha
Tests.HANDBACK_TOL = 0.01 -- the drafts measured 0.0000 before and 0.0007 after 2 s (assets/hub_pieces/altar/README.md)
Tests.PHASES = 20
Tests.DT = 0.05 -- s, the speed sample step

local TAU = 2 * math.pi

-- Sheet-frame vector in Roblox's frame
local function rv(t)
	return Vector3.new(t[1], t[3], -t[2])
end

local function angleBetween(a, b)
	local _, angle = (a:Inverse() * b):ToAxisAngle()
	angle = math.abs(angle) % TAU
	return math.min(angle, TAU - angle)
end

local function poses(engine, sheet, t, opts)
	local e = engine.Env(sheet, t, opts)
	local out = {}
	for _, p in sheet.pieces do
		local cf, scale, glow, alpha = engine.PoseWith(p, t, e)
		out[p.name] = { CF = cf, Scale = scale, Glow = glow, Alpha = alpha, Piece = p }
	end
	return out
end

-- How far two poses of one piece are apart; a spinning piece with `sym` may differ by whole knob steps about its spin axis
local function poseGap(a, b, piece)
	local best = angleBetween(a.CF, b.CF)
	local sym = piece.sym or 1
	if piece.spin and sym > 1 then
		local axis = rv(piece.spin.axis).Unit
		for k = 1, sym - 1 do
			best = math.min(best, angleBetween(a.CF, b.CF * CFrame.fromAxisAngle(axis, -TAU * k / sym)))
		end
	end
	return (a.CF.Position - b.CF.Position).Magnitude
		+ math.abs(a.Scale.X - b.Scale.X)
		+ best
		+ math.abs(a.Glow - b.Glow)
		+ math.abs(a.Alpha - b.Alpha)
end

local function seam(engine, sheet, opts)
	local a, b = poses(engine, sheet, 0, opts), poses(engine, sheet, sheet.loop, opts)
	local worst, who = 0, "-"
	for name, pa in a do
		local d = poseGap(pa, b[name], pa.Piece)
		if d > worst then
			worst, who = d, name
		end
	end
	return worst, who
end

-- Points whose speed is measured: the piece's centre, and for a spinning ring or rune 8 points on its rim
local function rimPoints(piece)
	local pts = { Vector3.zero }
	local mesh = piece.mesh
	if piece.spin and mesh and (mesh.kind == "court_ring" or mesh.kind == "court_rune") then
		local r = mesh.args and mesh.args.r or 1
		if mesh.args and mesh.args.halo then
			r = 22.7 -- the halo's outer stroke (altar_motion.py rim_speed)
		end
		local axis = rv(piece.spin.axis).Unit
		local u = math.abs(axis.Y) < 0.9 and axis:Cross(Vector3.yAxis).Unit or axis:Cross(Vector3.xAxis).Unit
		local w = axis:Cross(u)
		for k = 0, 7 do
			local a = TAU * k / 8
			table.insert(pts, (u * math.cos(a) + w * math.sin(a)) * r)
		end
	end
	return pts
end

-- The fastest point of any visible piece over [t0, t1], studs/s: its centre, or with `rims` also 8 points on a spinning
-- ring's or rune's rim (every motion of the piece at once)
local function topSpeed(engine, sheet, t0, t1, opts, rims)
	local fast, who = 0, "-"
	local prev = nil
	local t = t0
	while t <= t1 + 1e-9 do
		local now = poses(engine, sheet, t, opts)
		if prev then
			for name, p in now do
				local q = prev[name]
				if p.Scale.X > 1e-3 and p.Alpha > 0.01 then
					for _, pt in rims and rimPoints(p.Piece) or { Vector3.zero } do
						local v = ((p.CF * (pt * p.Scale.X)) - (q.CF * (pt * q.Scale.X))).Magnitude / Tests.DT
						if v > fast then
							fast, who = v, name
						end
					end
				end
			end
		end
		prev = now
		t += Tests.DT
	end
	return fast, who
end

local function deepEqual(a, b, path)
	if type(a) ~= type(b) then
		return false, path
	end
	if type(a) == "number" then -- lune's JSON decoder may land 1 ulp off the exact double (offline only)
		return a == b or math.abs(a - b) <= 1e-12 * math.max(math.abs(a), math.abs(b)), path
	end
	if type(a) ~= "table" then
		return a == b, path
	end
	for k, v in a do
		local ok, where = deepEqual(v, b[k], path .. "." .. tostring(k))
		if not ok then
			return false, where
		end
	end
	for k in b do
		if a[k] == nil then
			return false, path .. "." .. tostring(k)
		end
	end
	return true, path
end

local function round(x)
	return math.floor(x * 10000 + 0.5) / 10000
end

-- The server side of the summon moment (Server/AltarBroadcast): one broadcast per summon, only to players within range of
-- the court, never while a moment still plays. Seams replaced for the run and put back.
function Tests.RunBroadcast(B, check)
	check("altar_broadcast_module_present", B and "present" or "missing", "present", B ~= nil)
	if not B then
		return
	end
	local centre = Vector3.new(100, 1, -50)
	local function at(d)
		return centre + Vector3.new(d, 0, 0)
	end
	local rows = {
		{ Key = "near", Position = at(10) },
		{ Key = "edge", Position = at(B.RANGE - 1) },
		{ Key = "far", Position = at(B.RANGE + 1) },
		{ Key = "nobody", Position = nil },
	}
	local st = { LastAt = -math.huge }
	local got = B.Decide(st, 1000, centre, rows)
	local names = got and table.concat(got, ",") or "nil"
	check("altar_broadcast_range_filter", names, "near,edge", names == "near,edge")
	check("altar_broadcast_range_studs", B.RANGE, 300, B.RANGE >= 250 and B.RANGE <= 350)
	local again = B.Decide(st, 1000 + B.BUSY - 0.01, centre, rows)
	check("altar_broadcast_busy_ignored", again and "fired" or "ignored", "ignored", again == nil)
	local later = B.Decide(st, 1000 + B.BUSY + 0.01, centre, rows)
	check("altar_broadcast_after_moment_fires", later and #later or 0, 2, later ~= nil and #later == 2)
	local noCourt = B.Decide({ LastAt = -math.huge }, 1000, nil, rows)
	check("altar_broadcast_no_court_no_fire", noCourt and "fired" or "none", "none", noCourt == nil)
	check("altar_broadcast_moment_length", B.BUSY, 2, B.BUSY == 2)

	-- Summoned through its seams: once per summon, spam inside a moment ignored, the start time sent
	local saved = { B.Clock, B.Centre, B.Positions, B.Send, B.State.LastAt }
	local clock, sends = 5000, {}
	local ok, err = pcall(function()
		B.State.LastAt = -math.huge
		B.Clock = function()
			return clock
		end
		B.Centre = function()
			return centre
		end
		B.Positions = function()
			return rows
		end
		B.Send = function(players, startedAt)
			table.insert(sends, { Players = players, At = startedAt })
		end
		B.Summoned("summoner")
		check("altar_broadcast_fires_once", #sends, 1, #sends == 1)
		check(
			"altar_broadcast_sends_start_time",
			sends[1] and sends[1].At or -1,
			clock,
			sends[1] ~= nil and sends[1].At == clock
		)
		for _ = 1, 5 do -- spammed summons inside the moment
			clock += 0.3
			B.Summoned("summoner")
		end
		check("altar_broadcast_spam_does_not_stack", #sends, 1, #sends == 1)
		clock += B.BUSY
		B.Summoned("summoner")
		check("altar_broadcast_next_moment_fires", #sends, 2, #sends == 2)
		clock += B.BUSY + 0.1
		B.Positions = function()
			return { { Key = "far", Position = at(B.RANGE + 50) } }
		end
		B.Summoned("summoner")
		check("altar_broadcast_none_in_range_sends_nothing", #sends, 2, #sends == 2)
	end)
	B.Clock, B.Centre, B.Positions, B.Send, B.State.LastAt = saved[1], saved[2], saved[3], saved[4], saved[5]
	check("altar_broadcast_run_completed", ok and "ok" or tostring(err), "ok", ok)
end

-- deps: { Engine = Client/PortalMotion, Motion = Shared/AltarMotion, Sheets = Shared/AltarMotionSheets, Broadcast =
-- Server/AltarBroadcast, Json (optional:
-- { [sheet name] = the JSON decoded }), Sources (optional: { [file] = text }) }; check(name, value, limit, ok)
function Tests.Run(deps, check)
	Tests.RunBroadcast(deps.Broadcast, check)
	local engine, M, data = deps.Engine, deps.Motion, deps.Sheets
	check("altar_engine_present", engine and "present" or "missing", "present", engine ~= nil)
	check("altar_motion_module_present", M and "present" or "missing", "present", M ~= nil)
	check("altar_sheets_module_present", data and "present" or "missing", "present", data ~= nil)
	if not (engine and M and data) then
		return
	end
	local sheets = data.Sheets or {}
	for worldId, row in M.WORLDS do
		local w = "w" .. worldId
		local loop, moment = sheets[row.Loop], sheets[row.Moment]
		check("altar_sheets_" .. w, (loop and 1 or 0) + (moment and 1 or 0), 2, loop ~= nil and moment ~= nil)
		if not (loop and moment) then
			continue
		end
		if deps.Json then
			for _, name in { row.Loop, row.Moment } do
				local json = deps.Json[name]
				local same, where = false, "no JSON"
				if json then
					same, where = deepEqual(sheets[name], json, name)
				end
				check("altar_sheets_generated_" .. name, same and "same" or ("differs at " .. where), "same", same)
			end
		end
		check(
			"altar_sheets_title_" .. w,
			loop.title .. " / " .. moment.title,
			"Summon Surge / Summon moment",
			loop.title == "Summon Surge" and moment.title == "Summon moment"
		)
		check("altar_moment_seconds_" .. w, moment.oneshot, M.MOMENT_SECONDS, moment.oneshot == M.MOMENT_SECONDS)
		local pieceRows = data.Pieces and data.Pieces[row.Key]
		local unmapped = {}
		for _, p in moment.pieces do
			if not (pieceRows and pieceRows.Sheet and pieceRows.Sheet[p.name]) then
				table.insert(unmapped, p.name)
			end
		end
		check(
			"altar_pieces_have_mesh_rows_" .. w,
			#unmapped == 0 and "all" or table.concat(unmapped, ","),
			"all",
			#unmapped == 0
		)

		-- Budget per court (M3): the moment sheet is what the court plays (the loop's pieces plus the summon's)
		local c = M.Counts(moment)
		local b = M.BUDGET
		check("altar_budget_new_pieces_" .. w, c.NewPieces, b.NewPieces, c.NewPieces <= b.NewPieces)
		check("altar_budget_cut_pieces_" .. w, c.CutPieces, b.CutPieces, c.CutPieces <= b.CutPieces)
		check("altar_budget_emitters_" .. w, c.Emitters, b.Emitters, c.Emitters <= b.Emitters)
		check("altar_budget_particles_" .. w, c.Particles, b.Particles, c.Particles <= b.Particles)
		local own = moment.counts or {}
		local agrees = own.pieces == c.NewPieces
			and own.pieces_from_existing_meshes == c.CutPieces
			and own.emitters == c.Emitters
			and own.particles == c.Particles
		check(
			"altar_budget_matches_sheet_counts_" .. w,
			("%d/%d/%d/%d"):format(c.NewPieces, c.CutPieces, c.Emitters, c.Particles),
			("%s/%s/%s/%s"):format(
				tostring(own.pieces),
				tostring(own.pieces_from_existing_meshes),
				tostring(own.emitters),
				tostring(own.particles)
			),
			agrees
		)
		local cl = M.Counts(loop)
		local subset = cl.NewPieces <= c.NewPieces and cl.CutPieces <= c.CutPieces and cl.Emitters <= c.Emitters
		check("altar_moment_holds_the_loop_" .. w, ("%d/%d"):format(cl.NewPieces, c.NewPieces), "<=", subset)

		-- Loops close (seam 0): the loop, the moment sheet with no summon, and both Reduced Motion sheets
		for label, s in
			{
				loop = loop,
				moment_idle = moment,
				reduced_loop = M.Reduced(engine, loop),
				reduced_moment_idle = M.Reduced(engine, moment),
			}
		do
			local gap, who = seam(engine, s, nil)
			check(
				("altar_seam_%s_%s"):format(label, w),
				round(gap) .. " (" .. who .. ")",
				Tests.SEAM_TOL,
				gap <= Tests.SEAM_TOL
			)
		end

		-- The moment idle poses exactly as the loop (the client always plays the moment sheet)
		do
			local worst = 0
			for k = 0, 9 do
				local t = k * loop.loop / 10 + 0.31
				local a, bb = poses(engine, moment, t, nil), poses(engine, loop, t, nil)
				for name, pa in bb do
					worst = math.max(worst, poseGap(a[name], pa, pa.Piece))
				end
				local ring = a.SummonRing
				if ring then
					worst = math.max(worst, ring.Alpha)
				end
			end
			check("altar_moment_idle_is_loop_" .. w, round(worst), Tests.SEAM_TOL, worst <= Tests.SEAM_TOL)
		end

		-- The moment hands back seamlessly from any phase (just before and 2 s after the summon), full and reduced
		for label, pair in
			{
				full = { moment, loop },
				reduced = { M.Reduced(engine, moment), M.Reduced(engine, loop) },
			}
		do
			local sm, sg = pair[1], pair[2]
			local before, after, during = 0, 0, 0
			local finish = M.MomentEnd(sm) -- 2 s full; the Reduced moment's slower lift settles by 2.4 s
			for i = 0, Tests.PHASES - 1 do
				local t0 = i * sg.loop / Tests.PHASES + 0.137
				local ev = { eventAt = { [M.EVENT] = t0 } }
				for _, slot in { { -0.001, "before" }, { finish, "after" }, { 0.6, "during" } } do
					local t = t0 + slot[1]
					local a, bb = poses(engine, sm, t, ev), poses(engine, sg, t, nil)
					local worst = 0
					for name, pa in a do
						local d
						if bb[name] then
							d = poseGap(pa, bb[name], pa.Piece)
						else
							d = pa.Alpha * math.min(pa.Scale.X, 1) -- the summon ring: gone when it is not on
						end
						worst = math.max(worst, d)
					end
					if slot[2] == "before" then
						before = math.max(before, worst)
					elseif slot[2] == "after" then
						after = math.max(after, worst)
					else
						during = math.max(during, worst)
					end
				end
			end
			check(
				("altar_handback_%s_before_%s"):format(label, w),
				round(before),
				Tests.HANDBACK_TOL,
				before <= Tests.HANDBACK_TOL
			)
			check(
				("altar_handback_%s_after_%s"):format(label, w),
				round(after),
				Tests.HANDBACK_TOL,
				after <= Tests.HANDBACK_TOL
			)
			-- and it does play: at 0.6 s the court has moved off the loop (more than a stud or a glow step)
			check(("altar_moment_plays_%s_%s"):format(label, w), round(during), "> 0.5", during > 0.5)
		end

		-- Reduced Motion (M4): the portals' slow drift
		local rl, rm = M.Reduced(engine, loop), M.Reduced(engine, moment)
		check("altar_reduced_period_x4_" .. w, rl.loop, loop.loop * 4, math.abs(rl.loop - loop.loop * 4) < 1e-9)
		local shown = {}
		for _, p in rm.pieces do
			shown[p.name] = true
		end
		local leaks = {}
		for _, p in moment.pieces do
			if (string.match(p.name, "^Spirit") or p.name == "SummonRing") and shown[p.name] then
				table.insert(leaks, p.name)
			end
		end
		check(
			"altar_reduced_hides_spirits_and_ring_" .. w,
			#leaks == 0 and "hidden" or table.concat(leaks, ","),
			"hidden",
			#leaks == 0
		)
		check("altar_reduced_no_emitters_" .. w, #rm.emitters + #rl.emitters, 0, #rm.emitters + #rl.emitters == 0)
		do
			local e = engine.Env(rm, 10.6, { eventAt = { [M.EVENT] = 10 } })
			local live = {}
			for _, name in { "surge", "flare", "draw", "spinA", "flash", "kick", "shock", "shockA" } do
				if math.abs(e[name] or 0) > 1e-9 then
					table.insert(live, name)
				end
			end
			check(
				"altar_reduced_no_breath_beat_surge_burst_" .. w,
				#live == 0 and "none" or table.concat(live, ","),
				"none",
				#live == 0
			)
			-- the moment shrinks to a slow 1-stud lift and glow: Ring A rises about 1 stud and glows more at its peak (1.2 s)
			local a0, a1 =
				poses(engine, rm, 9.99, { eventAt = { [M.EVENT] = 10 } }), poses(engine, rm, 11.2, {
					eventAt = { [M.EVENT] = 10 },
				})
			local lift = a0.RingA and a1.RingA and (a1.RingA.CF.Position.Y - a0.RingA.CF.Position.Y) or 0
			local glow = a0.RingA and a1.RingA and (a1.RingA.Glow - a0.RingA.Glow) or 0
			check("altar_reduced_moment_lift_" .. w, round(lift), "0.8..1.2", lift >= 0.8 and lift <= 1.2)
			check("altar_reduced_moment_glow_" .. w, round(glow), "> 0", glow > 0.1)
		end
		do
			-- No piece faster than about 2 studs/s (design doc 4.48, lead 2026-11-30): every point measured, the centre and 8
			-- points on a spinning ring's or rune's rim, with every motion at once (the moment's lift and the spin)
			local fast, who = topSpeed(engine, rl, 0, rl.loop, nil, true)
			check(
				"altar_reduced_top_speed_loop_" .. w,
				round(fast) .. " (" .. who .. ")",
				M.REDUCED_TOP_SPEED,
				fast <= M.REDUCED_TOP_SPEED
			)
			local worst, worstWho = 0, "-"
			for i = 0, 7 do
				local t0 = 3 + i * rl.loop / 8
				local window = { eventAt = { [M.EVENT] = t0 } }
				local f, wh = topSpeed(engine, rm, t0 - 0.1, t0 + M.MomentEnd(rm) + 0.2, window, true)
				if f > worst then
					worst, worstWho = f, wh
				end
			end
			check(
				"altar_reduced_top_speed_moment_" .. w,
				round(worst) .. " (" .. worstWho .. ")",
				M.REDUCED_TOP_SPEED,
				worst <= M.REDUCED_TOP_SPEED
			)
			local unchanged = moment.events[M.EVENT].curves.ease.t1 == 0.8 and rm.events[M.EVENT].curves.ease.t1 == 1.2
			check(
				"altar_reduced_ease_only_reduced_" .. w,
				unchanged and "0.8 full, 1.2 reduced" or "other",
				"0.8 full, 1.2 reduced",
				unchanged
			)
		end
		do
			local sheet, opts = M.Play(engine, sheets, worldId, { reducedMotion = true, summonAt = 5 })
			check("altar_play_reduced_is_reduced_" .. w, sheet == rm and "reduced" or "other", "reduced", sheet == rm)
			check(
				"altar_play_passes_summon_" .. w,
				opts.eventAt and opts.eventAt[M.EVENT] or -1,
				5,
				opts.eventAt ~= nil
			)
		end

		-- REDUCED EFFECTS (M5): every emitter off, at every moment, the summon's burst too; the pieces keep moving
		do
			local sheet, opts = M.Play(engine, sheets, worldId, { reduceEffects = true, summonAt = 10 })
			check(
				"altar_effects_keeps_full_sheet_" .. w,
				sheet == moment and "full" or "other",
				"full",
				sheet == moment
			)
			local on, offAll = 0, true
			local summonOn, summonIdle = 0, 0
			local burst = nil
			for i, em in moment.emitters do
				if em.name == "SummonBurst" then
					burst = i
				end
			end
			for k = 0, 120 do
				local t = 8 + k * 0.05
				for i in moment.emitters do
					local quiet = M.EmitterRate(engine, sheet, i, t, { reduceEffects = true, eventAt = opts.eventAt })
					offAll = offAll and quiet == 0
					on = math.max(on, M.EmitterRate(engine, sheet, i, t, { eventAt = opts.eventAt }))
				end
				if burst then
					summonOn = math.max(summonOn, M.EmitterRate(engine, sheet, burst, t, { eventAt = opts.eventAt }))
					summonIdle = math.max(summonIdle, M.EmitterRate(engine, sheet, burst, t, {}))
				end
			end
			check("altar_effects_emitters_off_" .. w, offAll and 0 or 1, 0, offAll)
			check("altar_effects_emitters_on_without_" .. w, round(on), "> 0", on > 0.5)
			check("altar_summon_burst_on_moment_" .. w, round(summonOn), "> 0.5", burst ~= nil and summonOn > 0.5)
			check("altar_summon_burst_idle_off_" .. w, round(summonIdle), 0, summonIdle < 1e-6)
			local a, bb = poses(engine, sheet, 3.1, opts), poses(engine, sheet, 3.6, opts)
			local moved = 0
			for name, pa in a do
				moved = math.max(moved, (pa.CF.Position - bb[name].CF.Position).Magnitude)
			end
			check("altar_effects_pieces_move_" .. w, round(moved), "> 0", moved > 0.05)
			local reducedOff = true
			for i in moment.emitters do
				reducedOff = reducedOff
					and M.EmitterRate(engine, moment, i, 10.6, { reducedMotion = true, eventAt = opts.eventAt })
						== 0
			end
			check("altar_reduced_motion_emitters_off_" .. w, reducedOff and 0 or 1, 0, reducedOff)
		end

		-- Cut pieces (M2): built only as their meshes once the body stands in place of the whole altar
		do
			local cut = nil
			for _, p in moment.pieces do
				if p.from_mesh then
					cut = p
					break
				end
			end
			local ok = cut ~= nil
				and not M.BuildsPiece(cut, false, true)
				and not M.BuildsPiece(cut, true, false)
				and M.BuildsPiece(cut, true, true)
				and M.BuildsPiece(moment.pieces[1].from_mesh and {} or moment.pieces[1], false, false)
			check("altar_cut_pieces_need_split_" .. w, ok and "yes" or "no", "yes", ok)
		end
	end

	-- The hub's small motions (S4; the pedestals' hoops by the general rule)
	do
		local SM = M.STALL_MOTION or {}
		for _, key in { "MarketStall_Move_AuraRing", "ShopStall_Move_FloatGem" } do
			local present = SM[key] ~= nil
			local idle = present and M.StallOffset(key, 1.3, {}) ~= nil
			local rm = present and M.StallOffset(key, 1.3, { reducedMotion = true }) == nil
			local re = present and M.StallOffset(key, 1.3, { reduceEffects = true }) == nil
			check("hub_stall_moves_" .. key, idle and "moves" or "still", "moves", idle == true)
			check("hub_stall_off_reduced_motion_" .. key, rm and "off" or "on", "off", rm == true)
			check("hub_stall_off_reduced_effects_" .. key, re and "off" or "on", "off", re == true)
		end
		for i = 1, 3 do
			local key = "Move_Aura" .. i
			local present = SM[key] ~= nil
			local keep = present and M.StallOffset(key, 1.3, { reduceEffects = true }) ~= nil
			local a = present and M.StallOffset(key, 4, {})
			local r = present and M.StallOffset(key, 4, { reducedMotion = true })
			local slow = a
				and r
				and math.abs(r.Spin - (a.Spin - TAU * (SM[key].Phase or 0)) / 4 - TAU * (SM[key].Phase or 0)) < 1e-9
			check(
				"hub_pedestal_aura_keeps_moving_reduced_effects_" .. i,
				keep and "moves" or "still",
				"moves",
				keep == true
			)
			check("hub_pedestal_aura_slow_drift_" .. i, slow and "x4" or "other", "x4", slow == true)
		end
		-- top speed of a stall piece under Reduced Motion (the hoop's rim, 2.83 studs, the largest that still moves)
		local fast = 0
		for _, m in SM do
			if m.Spin and m.Reduced ~= "off" then
				fast = math.max(fast, TAU * 3.4 / (m.Spin * m.Reduced))
			end
		end
		check("hub_stall_reduced_top_speed", round(fast), M.REDUCED_TOP_SPEED, fast <= M.REDUCED_TOP_SPEED)
		local rest = CFrame.new(1, 2, 3)
		local same = M.StallCFrame(rest, Vector3.new(6.65, 6.65, 0.45), nil) == rest
		local o = M.StallOffset("MarketStall_Move_AuraRing", 3, {})
		local moved = o and M.StallCFrame(rest, Vector3.new(6.65, 6.65, 0.45), o)
		local keepsPlace = moved and (moved.Position - rest.Position).Magnitude < 1e-6
		check(
			"hub_stall_cframe_rest_and_turn",
			(same and keepsPlace) and "ok" or "bad",
			"ok",
			same and keepsPlace == true
		)
	end

	-- Wiring (offline, from the sources): the views exist and the summon fires the moment
	if deps.Sources then
		local S = deps.Sources
		local view = S["src/client/AltarMotionView.client.luau"] or ""
		local stalls = S["src/client/HubPieceMotion.client.luau"] or ""
		local service = S["src/server/SidekickService.luau"] or ""
		check("altar_view_present", #view > 0 and "present" or "missing", "present", #view > 0)
		check("hub_piece_motion_present", #stalls > 0 and "present" or "missing", "present", #stalls > 0)
		local fires = string.find(service, "AltarBroadcast).Summoned", 1, true) ~= nil
			and string.find(service, "AltarBroadcast).Start", 1, true) ~= nil
		check("altar_broadcast_on_summon", fires and "wired" or "missing", "wired", fires)
		local listens = string.find(view, "AltarSummoned", 1, true) ~= nil
			and string.find(view, "OnClientEvent", 1, true) ~= nil
		check("altar_view_listens_broadcast", listens and "wired" or "missing", "wired", listens)
		local loader = S["src/server/AltarPieceLoader.luau"] or ""
		local mainStarts = string.find(S["src/server/Main.server.luau"] or "", "AltarPieceLoader", 1, true) ~= nil
		check("altar_piece_loader_present", #loader > 0 and "present" or "missing", "present", #loader > 0)
		check("altar_piece_loader_started", mainStarts and "started" or "not started", "started", mainStarts)
	end
end

-- In Studio: Client/PortalMotion from StarterPlayerScripts (the server can require it), the shared modules
function Tests.altar_motion()
	local H = require(script.Parent.AcceptanceSupport)
	local r, flag = H.report("altar_motion")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local starter = game:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
	local client = starter and starter:FindFirstChild("Client")
	local function try(module)
		if not module then
			return nil
		end
		local ok, m = pcall(require, module)
		return ok and m or nil
	end
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	Tests.Run({
		Engine = try(client and client:FindFirstChild("PortalMotion")),
		Motion = try(shared and shared:FindFirstChild("AltarMotion")),
		Sheets = try(shared and shared:FindFirstChild("AltarMotionSheets")),
		Broadcast = try(script.Parent.Parent:FindFirstChild("AltarBroadcast")),
	}, function(name, value, limit, ok)
		flag(name, ok == true, value, limit)
	end)
	return r
end

return Tests
