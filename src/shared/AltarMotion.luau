--!nonstrict
-- The Summon altar's motion and the hub's small stall motions (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" item 9:
-- M1 "Summon Surge", M3 budget, M4 Reduced Motion, M5 REDUCED EFFECTS, M6 / SM1 the 2 s summon moment; S4 the Market's aura
-- ring and the Shop's gem; WORLD_REDESIGN_SPEC 4.5 "Altar motion and floor", "Build answers", "Stalls"). Same method as the
-- plaza portal motion (design doc 4.48, docs/PORTAL_MOTION_SPEC.md): closed-form, every pose a formula of the clock; the
-- client replays the sheets (Client/AltarMotionView, Client/HubPieceMotion); the server decides nothing about it.
-- Pure: no Instance, no service and no `game` (it loads offline, tools/lune/altar_motion_test.luau). The formulas are
-- Client/PortalMotion's (tools/blender/portals/motion.py ported), passed in as `engine`, never copied.
-- Sheets: Shared/AltarMotionSheets (generated). Every number below not taken from a sheet is **proposed**.
local AltarMotion = {}

-- Which sheets each world plays (owner 2026-11-30, M1: Summon Surge in both worlds). The moment sheet is the loop sheet
-- plus the summon event (SummonRing, SummonBurst): with no summon it poses exactly as the loop, so the client always plays it.
AltarMotion.WORLDS = {
	[1] = { Key = "w1", Loop = "altar_w1_surge", Moment = "altar_w1_summon" },
	[2] = { Key = "w2", Loop = "altar_w2_surge", Moment = "altar_w2_summon" },
}
AltarMotion.EVENT = "summon" -- the moment sheet's event: seconds since this player's summon result arrived
AltarMotion.MOMENT_SECONDS = 2 -- the sheet's oneshot (owner 2026-11-30, SM1 "Approve as shown")

-- Per court (owner 2026-11-30, M3; fixed)
AltarMotion.BUDGET = { NewPieces = 30, CutPieces = 16, Emitters = 6, Particles = 150 }
AltarMotion.REDUCED_TOP_SPEED = 2 -- studs/s (M4: the portals' "about 2 studs/s", design doc 4.48)

AltarMotion.STEP = 1 / 30 -- s between poses (proposed, as the portals)
AltarMotion.CULL_DISTANCE = 300 -- studs from the camera (proposed, as the portals: BiomeAmbience's distance)
AltarMotion.TOP = 1 -- SpawnArea.TOP_Y: the plaza's top, the sheets' z = 0
AltarMotion.SPLIT_ATTRIBUTE = "AltarSplit" -- ReplicatedStorage: the altar body stands in place of the whole altar mesh
AltarMotion.FOLDER = "AltarPieces" -- ReplicatedStorage: the loaded meshes (Server/AltarPieceLoader), one Folder per key

function AltarMotion.Row(worldId)
	return AltarMotion.WORLDS[worldId] or AltarMotion.WORLDS[1]
end

-- The court's frame: origin the court centre at plaza level (y TOP), local +Z the court's front (the sheets' -y, the spawn
-- side), so a sheet point (x, y, z) is frame * (x, z, -y). `front` is any vector toward the spawn; flattened here.
function AltarMotion.CourtFrame(centre, front)
	local here = Vector3.new(centre.X, AltarMotion.TOP, centre.Z)
	local face = Vector3.new(front.X, 0, front.Z)
	face = face.Magnitude > 1e-3 and face.Unit or Vector3.zAxis
	return CFrame.lookAt(here, here - face)
end

-- The Reduced Motion sheet (M4): the engine's slow drift (engine.Reduced), with the event curves the sheet's reduced.curves
-- replaces (the summon moment's "ease" rises over 1.2 s there, lead 2026-11-30, so no rim passes about 2 studs/s). Cached.
local reducedCache = setmetatable({}, { __mode = "k" })
function AltarMotion.Reduced(engine, sheet)
	local cached = reducedCache[sheet]
	if cached then
		return cached
	end
	local out = engine.Reduced(sheet)
	local over = sheet.reduced and sheet.reduced.curves
	if over and out.events then
		out = table.clone(out)
		out.events = table.clone(out.events)
		for name, ev in out.events do
			local e = table.clone(ev)
			e.curves = table.clone(ev.curves)
			for c, v in over do
				if e.curves[c] ~= nil then
					e.curves[c] = v
				end
			end
			out.events[name] = e
		end
	end
	reducedCache[sheet] = out
	return out
end

-- Seconds until every curve of a sheet's summon event is back at rest: 2 for the full moment (SM1), 2.4 for the Reduced
-- one (its slower ease, lead 2026-11-30). A spring counts as ending with the oneshot; a zeroed curve never starts.
function AltarMotion.MomentEnd(sheet)
	local last = 0
	local ev = sheet.events and sheet.events[AltarMotion.EVENT]
	for _, c in ev and ev.curves or {} do
		if (c.t0 or 0) < 1e8 then
			last = math.max(last, c.t2 or c.t1 or sheet.oneshot or AltarMotion.MOMENT_SECONDS)
		end
	end
	return math.max(last, sheet.oneshot or 0)
end

-- What the court plays now: the moment sheet (its Reduced Motion sheet when `reducedMotion`) and the Env options.
-- opts: { reducedMotion, summonAt (clock of this player's last summon, or nil) }. REDUCED EFFECTS never changes the sheet:
-- the pieces keep moving (M5).
function AltarMotion.Play(engine, sheets, worldId, opts)
	local sheet = sheets[AltarMotion.Row(worldId).Moment]
	if opts and opts.reducedMotion then
		sheet = AltarMotion.Reduced(engine, sheet)
	end
	local at = opts and opts.summonAt
	return sheet, { eventAt = at and { [AltarMotion.EVENT] = at } or nil }
end

-- An emitter's rate multiplier, 0..1: off under REDUCED EFFECTS (M5) and under Reduced Motion (M4; its sheet has no emitter
-- anyway); otherwise the sheet's gate (SurgeBurst on the flare, SummonBurst on the moment's flash).
function AltarMotion.EmitterRate(engine, sheet, i, t, opts)
	if opts and (opts.reduceEffects or opts.reducedMotion) then
		return 0
	end
	return engine.Emission(sheet, i, t, opts)
end

-- The budget counts of a sheet (as altar_motion.py counts them): new moving pieces, pieces cut from the altar mesh,
-- emitters, particles (sum of max(1, round(rate * lifetime))).
function AltarMotion.Counts(sheet)
	local c = { NewPieces = 0, CutPieces = 0, Emitters = 0, Particles = 0 }
	for _, p in sheet.pieces or {} do
		if p.from_mesh then
			c.CutPieces += 1
		else
			c.NewPieces += 1
		end
	end
	for _, e in sheet.emitters or {} do
		c.Emitters += 1
		c.Particles += math.max(1, math.floor(e.rate * e.lifetime + 0.5))
	end
	return c
end

-- Whether the client builds a sheet piece: a new piece always (its mesh, or a stand-in until it loads); a piece cut from the
-- altar mesh (World 1's petals, World 2's fan pleats) only as its mesh and only once the server stood the altar body in place
-- of the whole altar (splitPlaced), so a petal never draws twice over the approved altar (as the Boss Gate's leaves).
function AltarMotion.BuildsPiece(piece, hasMesh, splitPlaced)
	if not piece.from_mesh then
		return true
	end
	return hasMesh == true and splitPlaced == true
end

-- The registry row of a mesh key in this world: World 2's own copy (key .. "_W2") first, as the hub boards upload theirs.
function AltarMotion.AssetRow(assets, key, worldId)
	if not assets then
		return nil
	end
	return worldId == 2 and assets[key .. "_W2"] or assets[key]
end

-- The hub's small motions (owner 2026-11-30 S4 and the boards' "the client spins it slowly"; periods and sizes proposed).
-- Each moving piece is found by its export key (assets/hub_pieces/{stalls,boards}/export_manifest_w*.json "Moving") under
-- SpawnArea and moved about its rest place. `Spin` turns about the piece's own thinnest axis (a ring's or hoop's normal);
-- `Bob` lifts along world up; `Turn` turns about world up. `Reduced`: "off" stops at rest under Reduced Motion, else the
-- slow drift's factor; `Effects`: "off" stops at rest under REDUCED EFFECTS, "keep" keeps moving.
AltarMotion.STALL_MOTION = {
	-- S4: the Market's aura ring turns, off under Reduced Motion and REDUCED EFFECTS
	MarketStall_Move_AuraRing = { Spin = 12, Reduced = "off", Effects = "off" },
	-- S4: the Shop's gem floats (bobs and turns over its stand), off under both
	ShopStall_Move_FloatGem = { Bob = { Amp = 0.3, Period = 3 }, Turn = 6, Reduced = "off", Effects = "off" },
	-- the three gamepass pedestals' aura hoops spin slowly; no rule names them, so the general one: Reduced Motion a slow
	-- drift (period x4, M4's reading), REDUCED EFFECTS keeps the pieces moving (M5's reading)
	Move_Aura1 = { Spin = 10, Reduced = 4, Effects = "keep" },
	Move_Aura2 = { Spin = 10, Reduced = 4, Effects = "keep", Phase = 1 / 3 },
	Move_Aura3 = { Spin = 10, Reduced = 4, Effects = "keep", Phase = 2 / 3 },
}

local TAU = 2 * math.pi

-- The offset of a stall piece from its rest CFrame at clock t: { Spin = angle about the thinnest local axis, Turn = angle about
-- world up, Lift = studs along world up }, or nil when it rests (off under the setting). opts { reducedMotion, reduceEffects }.
function AltarMotion.StallOffset(key, t, opts)
	local m = AltarMotion.STALL_MOTION[key]
	if not m then
		return nil
	end
	local slow = 1
	if opts and opts.reducedMotion then
		if m.Reduced == "off" then
			return nil
		end
		slow = m.Reduced
	end
	if opts and opts.reduceEffects and m.Effects == "off" then
		return nil
	end
	local phase = m.Phase or 0
	local out = { Spin = 0, Turn = 0, Lift = 0 }
	if m.Spin then
		out.Spin = TAU * (t / (m.Spin * slow) + phase)
	end
	if m.Turn then
		out.Turn = TAU * (t / (m.Turn * slow) + phase)
	end
	if m.Bob and not (opts and opts.reducedMotion) then
		out.Lift = m.Bob.Amp * math.sin(TAU * (t / (m.Bob.Period * slow) + phase))
	end
	return out
end

-- The piece's CFrame at an offset: rest * a turn about its thinnest local axis (size: the piece's size, for that axis), then
-- a turn about world up and a lift along it about the rest place.
function AltarMotion.StallCFrame(rest, size, offset)
	if not offset then
		return rest
	end
	local axis = Vector3.zAxis
	if size.X <= size.Y and size.X <= size.Z then
		axis = Vector3.xAxis
	elseif size.Y <= size.X and size.Y <= size.Z then
		axis = Vector3.yAxis
	end
	local spun = rest * CFrame.fromAxisAngle(axis, offset.Spin)
	local turn = CFrame.Angles(0, offset.Turn, 0)
	local at = rest.Position + Vector3.new(0, offset.Lift, 0)
	return CFrame.new(at) * turn * (spun - spun.Position)
end

return AltarMotion
