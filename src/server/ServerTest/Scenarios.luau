--!nonstrict
-- Physics scenarios. Each one builds an isolated rig far from the play area, runs it with scripted
-- input on the server (network owner nil), measures, and returns { name, pass, checks, metrics }.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
-- The runner body (docs/WORLD_REDESIGN_SPEC.md section 2): the anchored rig RaceService runs, as CarFactory.build
-- was. Required lazily so a missing RunnerFactory fails only the scenarios that race, not the whole file.
local Runner = {
	LIFT = 3, -- studs above a Start part: the start pose only; RaceService puts the rig on the path
	TELEPORT_STEP = 60, -- studs: a single-frame step longer than this is a restart / loop, not running
	WINDOW = 0.2, -- s: the anchored rig has no velocity, so speed is distance moved over at least this long
}
function Runner.new()
	return require(Shared.RunnerFactory).build(require(Shared.CharacterCatalog).All()[1].Id)
end
-- Speed meter for an anchored rig: feed it the rig position every frame; returns the speed over the last WINDOW s
-- (a single-frame dt jitter can not fail a cap). Steps > TELEPORT_STEP are skipped when skipTeleports is set.
function Runner.meter(pos0, skipTeleports)
	local prev, hist = pos0, {}
	return function(pos, dt)
		local step = prev and (pos - prev).Magnitude or 0
		prev = pos
		if skipTeleports and step > Runner.TELEPORT_STEP then
			step = 0
		end
		table.insert(hist, { step, dt })
		local d, t = 0, 0
		for i = #hist, 1, -1 do
			d += hist[i][1]
			t += hist[i][2]
			if t >= Runner.WINDOW then
				for _ = 1, i - 1 do
					table.remove(hist, 1)
				end
				break
			end
		end
		return t > 0 and d / t or 0, step
	end
end
-- The rig is anchored and authoritative (spec section 2): its PrimaryPart is Anchored and every other BasePart is
-- Anchored or rides in the PrimaryPart's assembly. 02c7e4e (P1): a server player rig welds its limbs to the anchored
-- Torso (one assembly, one replicated CFrame per move); a factory or NPC rig is still anchored part by part.
function Runner.anchored(model)
	local root = model and model.PrimaryPart
	if not (root and root.Anchored) then
		return false
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= root and not d.Anchored and d.AssemblyRootPart ~= root then
			return false
		end
	end
	return true
end
-- 02c7e4e (P1): a RunnerService player rig is one assembly: the PrimaryPart (Torso) anchored, every other BasePart
-- unanchored, held by a WeldConstraint "RigWeld" to it, so AssemblyRootPart is the PrimaryPart. Returns the count of
-- parts that break it (-1 without a rig).
function Runner.oneAssemblyBad(model)
	local root = model and model.PrimaryPart
	if not (root and root.Anchored) then
		return -1
	end
	local bad = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= root then
			local weld = d:FindFirstChild("RigWeld")
			local welded = weld ~= nil and weld:IsA("WeldConstraint") and weld.Part0 == root and weld.Part1 == d
			if d.Anchored or not welded or d.AssemblyRootPart ~= root then
				bad += 1
			end
		end
	end
	return bad
end
-- A player's runner in the world: a Model with the Owner attribute RunnerService sets and a Torso.
function Runner.isRunner(m)
	return m:IsA("Model") and m:GetAttribute("Owner") ~= nil and m:FindFirstChild("Torso", true) ~= nil
end
-- The hidden avatar keeps its Humanoid for camera and respawn (spec section 2) and, given `runner`, is carried with it:
-- HumanoidRootPart within CARRIED studs of the runner's PrimaryPart (docs/WORLD_REDESIGN_SPEC.md section 2, owner
-- 2026-10-29: the hidden avatar is welded inside the runner's Torso; the Humanoid stays).
Runner.CARRIED = 10
function Runner.humanoidKept(character, humanoid, runner)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local carried = runner == nil
		or (
			root ~= nil
			and runner.PrimaryPart ~= nil
			and (root.Position - runner.PrimaryPart.Position).Magnitude <= Runner.CARRIED
		)
	return character ~= nil
		and character.Parent ~= nil
		and humanoid ~= nil
		and humanoid.Parent == character
		and humanoid.Health > 0
		and carried
end
local PhysicsTargets = require(Shared.PhysicsTargets)
local TrackBuilder = require(Shared.TrackBuilder)
local TrackRegistry = require(Shared.TrackRegistry)
local TrackValidator = require(Shared.TrackValidator)

local Scenarios = {}

local LAP_ORIGIN = Vector3.new(20000, 0, -20000)

-- Payout and price curves (owner 2026-10-27, design doc "payout and price curves", Shared/PayoutCurve). Literal
-- numbers from the doc, never computed from the implementation. One local: the chunk has a 200-local limit.
local PAYOUT = {
	-- Ratio(n) and Cash(n) for tracks 1..10: $100, then x10 / x7.5 alternating from Track 2
	RATIO = { 1, 10, 75, 750, 5625, 56250, 421875, 4218750, 31640625, 316406250 },
	CASH = { 100, 1000, 7500, 75000, 562500, 5625000, 42187500, 421875000, 3164062500, 31640625000 },
	-- retired WorkshopConfig.Levels[2..10].Price = Cost(500, L - 1); PlayerData VERSION 19 refunds them (design doc 4.43)
	WORKSHOP = { 500, 16000, 320000, 10000000, 210000000, 6700000000, 140000000000, 4300000000000, 89000000000000 },
	MONEY_CAP = 1e30, -- PlayerData MAX_MONEY, MoneyService MAX_MONEY / MAX_AWARD (owner 2026-10-27; was 1e15)
	-- audit 2026-11-29 T-03: World 2 pad Cash for Tracks 1..10, the table in docs/WORLD2_SPEC.md:230-234 (Track N =
	-- 31,640,625,000 x 2^N, :223). WORLD2_STEP = 2 is a placeholder (:224): a retune changes this table and the doc.
	W2_CASH = {
		63281250000,
		126562500000,
		253125000000,
		506250000000,
		1012500000000,
		2025000000000,
		4050000000000,
		8100000000000,
		16200000000000,
		32400000000000,
	},
	-- audit 2026-11-29 T-03: checkpoint bonus min(x3, 1 + 10% x k) for k = 0..22 tracks past the checkpoint,
	-- docs/GAME_DESIGN_REQUIREMENTS.md:238-240 (+10% per track and cap x3 are placeholders, owner 2026-11-20)
	BONUS = {
		[0] = 1,
		1.1,
		1.2,
		1.3,
		1.4,
		1.5,
		1.6,
		1.7,
		1.8,
		1.9,
		2,
		2.1,
		2.2,
		2.3,
		2.4,
		2.5,
		2.6,
		2.7,
		2.8,
		2.9,
		3,
		3,
		3,
	},
}
function PAYOUT.module()
	local ok, m = pcall(require, Shared:FindFirstChild("PayoutCurve"))
	return ok and type(m) == "table" and m or nil
end
-- Cash(n) beyond the 10 listed tracks: keep multiplying by the repeating growth (10, 7.5)
function PAYOUT.cash(n)
	if PAYOUT.CASH[n] then
		return PAYOUT.CASH[n]
	end
	local r = 1
	for k = 2, n do
		r *= (k % 2 == 0) and 10 or 7.5
	end
	return math.round(100 * r)
end

local function round(x)
	return math.round(x * 1000) / 1000
end

local function check(list, name, value, limit, ok)
	table.insert(list, { name = name, value = round(value), limit = limit, pass = ok })
end

local function frames(seconds, each)
	local t = 0
	while t < seconds do
		local dt = RunService.Heartbeat:Wait()
		t += dt
		if each and each(t, dt) == "stop" then
			break
		end
	end
	return t
end

local function result(name, checks, metrics)
	-- audit 2026-11-29 T-09: zero checks is a fail (Harness adds the has_checks row), never a pass
	local pass = #checks > 0
	for _, c in checks do
		pass = pass and c.pass
	end
	return { scenario = name, pass = pass, checks = checks, metrics = metrics }
end

local function flatV(v)
	return Vector3.new(v.X, 0, v.Z)
end

local FAIL_RACE_PATH_CHECKS = {
	"race_path_ends_at_finish",
	"race_path_starts_at_start",
	"race_path_arrives_straight",
	"race_path_is_right_lane",
	"race_path_right_of_centre",
	"race_path_curvature_shifted",
	"race_path_inside_road",
	"pad_off_racing_line",
	"race_path_abeam_of_pad",
	"race_path_pad_index",
	"race_path_spacing",
	"race_path_smooth",
	"race_path_curvature_matches",
}

-- Wide checkpoint, left pad and race path (CLAUDE.md track rules 4-5). Every constant/API is guarded:
-- a missing one fails a check, it never errors.
local function checkWideCheckpoint(checks, layout, model, origin, area, pad, line, requireSpec)
	local APRON = TrackBuilder.CHECKPOINT_APRON
	local LEN = TrackBuilder.CHECKPOINT_LENGTH
	local OFFSET = TrackBuilder.PAD_LEFT_OFFSET
	local haveConsts = type(APRON) == "number" and type(LEN) == "number" and type(OFFSET) == "number"
	check(checks, "checkpoint_constants", haveConsts and 1 or 0, 1, haveConsts)
	-- Brief change (user): the runner no longer swings over the pad, so the zone shrinks from [150,220] to [40,100].
	check(
		checks,
		"checkpoint_length_reasonable",
		type(LEN) == "number" and LEN or -1,
		40,
		type(LEN) == "number" and LEN >= 40 and LEN <= 100
	)
	local lastSeg = requireSpec and requireSpec.Segments and requireSpec.Segments[#requireSpec.Segments]
	local needLen = (type(LEN) == "number" and LEN or 0) + 4
	check(
		checks,
		"last_straight_covers_checkpoint",
		lastSeg and lastSeg.Length or 0,
		needLen,
		type(LEN) == "number" and lastSeg ~= nil and lastSeg.Type == "Straight" and (lastSeg.Length or 0) >= needLen
	)
	APRON, LEN, OFFSET = APRON or math.huge, LEN or 0, OFFSET or 0
	local W = layout.Width
	local endCF = origin * CFrame.new(layout.EndPosition) * CFrame.Angles(0, layout.EndHeading, 0)

	if area and area:IsA("BasePart") then
		check(checks, "checkpoint_wide", area.Size.X, W + 2 * APRON, haveConsts and area.Size.X >= W + 2 * APRON - 0.01)
		check(checks, "checkpoint_area_length", area.Size.Z, LEN, haveConsts and math.abs(area.Size.Z - LEN) <= 1)
		local rel = endCF:PointToObjectSpace(area.Position)
		-- behind the finish (local +Z is back along the road), centred on the road
		check(
			checks,
			"checkpoint_area_ends_at_finish",
			rel.Z,
			LEN / 2,
			haveConsts and rel.Z > 0 and math.abs(rel.Z - LEN / 2) <= 1 and math.abs(rel.X) <= 1
		)
		local top = area.CFrame:PointToWorldSpace(Vector3.new(0, area.Size.Y / 2, 0)).Y
		local roadTop = origin:PointToWorldSpace(layout.EndPosition).Y
		check(checks, "area_top_flush", top - roadTop, 0.1, math.abs(top - roadTop) <= 0.1)
		check(checks, "area_collides", area.CanCollide and 1 or 0, 1, area.CanCollide == true)

		-- Any wall whose bounding box (8 corners in the finish-pose local frame) overlaps the footprint
		-- rectangle X in +-area.Size.X/2, Z in [0, LEN] (local +Z is back along the road) is a failure.
		local inside, wallCount = 0, 0
		local walls = model:FindFirstChild("Walls")
		if walls then
			local halfX = area.Size.X / 2
			for _, w in walls:GetChildren() do
				if w:IsA("BasePart") then
					wallCount += 1
					local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
					for sx = -1, 1, 2 do
						for sz = -1, 1, 2 do
							local p = endCF:PointToObjectSpace(
								w.CFrame:PointToWorldSpace(Vector3.new(sx * w.Size.X / 2, 0, sz * w.Size.Z / 2))
							)
							minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
							minZ, maxZ = math.min(minZ, p.Z), math.max(maxZ, p.Z)
						end
					end
					if maxX > -halfX and minX < halfX and maxZ > 0 and minZ < LEN then
						inside += 1
					end
				end
			end
		end
		check(checks, "walls_open_at_checkpoint", inside, 0, inside == 0)
		check(checks, "walls_still_exist", wallCount, 1, wallCount >= 1)

		if pad and pad:IsA("BasePart") then
			local r = area.CFrame:PointToObjectSpace(pad.Position)
			check(
				checks,
				"pad_on_area",
				math.abs(r.X),
				area.Size.X / 2,
				math.abs(r.X) <= area.Size.X / 2 and math.abs(r.Z) <= area.Size.Z / 2
			)
		end
	else
		for _, name in
			{
				"checkpoint_wide",
				"checkpoint_area_length",
				"checkpoint_area_ends_at_finish",
				"area_top_flush",
				"area_collides",
				"walls_open_at_checkpoint",
				"walls_still_exist",
				"pad_on_area",
			}
		do
			check(checks, name, 0, 1, false)
		end
	end

	if line and line:IsA("BasePart") then
		check(checks, "finish_line_spans_road", line.Size.X, W, line.Size.X >= W - 0.01)
	else
		check(checks, "finish_line_spans_road", 0, W, false)
	end

	if pad and pad:IsA("BasePart") then
		local lateral = (pad.Position - origin:PointToWorldSpace(layout.EndPosition)):Dot(-endCF.RightVector)
		check(checks, "pad_on_left", lateral, W / 2, haveConsts and lateral >= W / 2 and lateral <= W / 2 + APRON)
		check(checks, "pad_not_centred", math.abs(lateral), W / 2, math.abs(lateral) >= W / 2)
		check(checks, "pad_offset_matches", lateral, OFFSET, haveConsts and math.abs(lateral - OFFSET) <= 0.5)
	else
		for _, name in { "pad_on_left", "pad_not_centred", "pad_offset_matches" } do
			check(checks, name, 0, 1, false)
		end
	end

	-- Race path (local space of the track)
	local okRP, rp = false, nil
	if type(TrackBuilder.RacePath) == "function" then
		okRP, rp = pcall(TrackBuilder.RacePath, layout)
	end
	local wps = okRP and type(rp) == "table" and type(rp.Waypoints) == "table" and rp.Waypoints or nil
	local valid = wps ~= nil and #wps >= 2 and typeof(wps[1]) == "Vector3"
	check(checks, "race_path_exists", valid and 1 or 0, 1, valid)
	if not valid then
		for _, name in FAIL_RACE_PATH_CHECKS do
			check(checks, name, 0, 1, false)
		end
		return
	end
	local n = #wps
	local endLocal = CFrame.new(layout.EndPosition) * CFrame.Angles(0, layout.EndHeading, 0)

	-- User change: the runner runs in a right-hand lane, LANE_OFFSET studs to the right of the road centre line.
	local LANE = TrackBuilder.LANE_OFFSET
	local laneOk = type(LANE) == "number" and LANE > 0
	check(checks, "lane_offset_constant", laneOk and LANE or -1, 10, laneOk and LANE == 10)
	LANE = laneOk and LANE or 0
	local endRight = endLocal.RightVector
	local gapEnd = (wps[n] - (layout.EndPosition + endRight * LANE)).Magnitude
	check(checks, "race_path_ends_at_finish", gapEnd, 1, laneOk and gapEnd <= 1)
	local gapStart = (wps[1] - (layout.Waypoints[1] + Vector3.xAxis * LANE)).Magnitude
	check(checks, "race_path_starts_at_start", gapStart, 1, laneOk and gapStart <= 1)
	local step = flatV(wps[n] - wps[n - 1])
	local fwd = flatV(endLocal.LookVector)
	local dot = (step.Magnitude > 0 and fwd.Magnitude > 0) and step.Unit:Dot(fwd.Unit) or -1
	check(checks, "race_path_arrives_straight", dot, 0.99, dot >= 0.99)

	local padLocal = origin:PointToObjectSpace(pad and pad.Position or Vector3.zero)
	-- The race path is the centre line shifted LANE studs to the RIGHT of the local travel direction.
	local lw = layout.Waypoints
	local same = type(lw) == "table" and #lw == n
	local function rightAt(i)
		local a, b = lw[math.max(i - 1, 1)], lw[math.min(i + 1, #lw)]
		local t = flatV(b - a)
		if t.Magnitude < 1e-6 then
			return nil
		end
		return t.Unit:Cross(Vector3.yAxis) -- heading 0 (-Z): right = +X
	end
	local worstDiff, worstSide, leftOrZero = same and 0 or math.huge, 0, 0
	local worstCurv = same and 0 or math.huge
	if same and laneOk then
		for i = 1, n do
			local r = rightAt(i)
			if r then
				worstDiff = math.max(worstDiff, (wps[i] - (lw[i] + r * LANE)).Magnitude)
				local side = flatV(wps[i] - lw[i]):Dot(r)
				worstSide = math.max(worstSide, math.abs(side - LANE))
				if side <= 0.01 then
					leftOrZero += 1
				end
			else
				worstDiff = math.huge
			end
		end
		-- curvature of a path shifted to the right: a left turn (R) becomes R + LANE, a right turn R - LANE
		local curv = rp.Curvature
		if type(curv) == "table" and #curv == n and type(layout.Curvature) == "table" and #layout.Curvature == n then
			for i = 1, n do
				local c0, c1 = layout.Curvature[i], curv[i]
				if type(c1) ~= "number" or c1 ~= c1 then
					worstCurv = math.huge
				elseif c0 == 0 then
					worstCurv = math.max(worstCurv, c1 == 0 and 0 or math.huge)
				else
					local prev, nxt = lw[math.max(i - 1, 1)], lw[math.min(i + 1, n)]
					local a, b = flatV(lw[i] - prev), flatV(nxt - lw[i])
					local turn = a:Cross(b).Y -- > 0: left turn
					if turn == 0 or a.Magnitude == 0 or b.Magnitude == 0 then
						worstCurv = math.huge
					else
						local radius = 1 / c0
						local shifted = turn > 0 and radius + LANE or radius - LANE
						if shifted <= 0 then
							worstCurv = math.huge
						else
							worstCurv = math.max(worstCurv, math.abs(c1 * shifted - 1))
						end
					end
				end
			end
		else
			worstCurv = math.huge
		end
	elseif same then
		worstDiff, worstSide, worstCurv = math.huge, math.huge, math.huge
	else
		worstSide = math.huge
	end
	check(
		checks,
		"race_path_is_right_lane",
		worstDiff == math.huge and -1 or worstDiff,
		0.5,
		same and laneOk and worstDiff <= 0.5
	)
	check(
		checks,
		"race_path_right_of_centre",
		worstSide == math.huge and -1 or worstSide,
		0.5,
		same and laneOk and worstSide <= 0.5 and leftOrZero == 0
	)
	check(
		checks,
		"race_path_curvature_shifted",
		worstCurv == math.huge and -1 or worstCurv,
		0.03,
		same and laneOk and worstCurv <= 0.03
	)
	-- a runner that strays MaxPathDeviation from its lane must still be on the road
	local R = PhysicsTargets.race
	local maxDev = R and R.MaxPathDeviation
	check(
		checks,
		"race_path_inside_road",
		laneOk and type(maxDev) == "number" and LANE + maxDev or -1,
		W / 2,
		laneOk and type(maxDev) == "number" and LANE + maxDev < W / 2
	)

	-- The pad sits beside the racing line, never on it.
	local nearest = math.huge
	for _, p in wps do
		nearest = math.min(nearest, flatV(p - padLocal).Magnitude)
	end
	check(
		checks,
		"pad_off_racing_line",
		nearest == math.huge and -1 or nearest,
		W / 2 - 0.5,
		pad ~= nil and nearest >= W / 2 - 0.5
	)

	local pi = rp.PadIndex
	local piOk = type(pi) == "number" and pi >= 1 and pi <= n and pi == math.floor(pi)
	check(checks, "race_path_pad_index", piOk and pi or -1, n, piOk)
	local longi, lat = math.huge, -math.huge
	if piOk and pad then
		local a1, a2 = wps[math.max(pi - 1, 1)], wps[math.min(pi + 1, n)]
		local tangent = flatV(a2 - a1)
		if tangent.Magnitude > 0 then
			local f = tangent.Unit
			local right = f:Cross(Vector3.yAxis)
			local d = flatV(padLocal - wps[pi])
			longi = math.abs(d:Dot(f))
			lat = -d:Dot(right) -- positive = pad is LEFT of the path
		end
	end
	check(
		checks,
		"race_path_abeam_of_pad",
		longi == math.huge and -1 or longi,
		6,
		pad ~= nil and piOk and laneOk and longi <= 6 and math.abs(lat - (OFFSET + LANE)) <= 0.5
	)

	-- arc distance back from the finish
	local arc = table.create(n, 0)
	local worstGap = 0
	for i = n - 1, 1, -1 do
		local seg = (wps[i + 1] - wps[i]).Magnitude
		arc[i] = arc[i + 1] + seg
		worstGap = math.max(worstGap, seg)
	end
	check(checks, "race_path_spacing", worstGap, 15, worstGap <= 15)

	local worstStep = 0
	for i = 1, n - 1 do
		if arc[i] <= LEN + 15 then
			local a = endLocal:PointToObjectSpace(wps[i]).X
			local b = endLocal:PointToObjectSpace(wps[i + 1]).X
			worstStep = math.max(worstStep, math.abs(a - b))
		end
	end
	check(checks, "race_path_smooth", worstStep, 8, worstStep <= 8)

	local curvOk = type(rp.Curvature) == "table" and #rp.Curvature == n
	if curvOk then
		for _, c in rp.Curvature do
			if type(c) ~= "number" or c ~= c or c < 0 then
				curvOk = false
			end
		end
	end
	check(checks, "race_path_curvature_matches", curvOk and 1 or 0, 1, curvOk)
end

-- Checkpoint rules (CLAUDE.md track rules 4-6): builds the track far away and inspects the Checkpoint model.
local function checkCheckpoint(checks, spec, layout, expect)
	local origin = CFrame.new(LAP_ORIGIN + Vector3.new(0, 0, -6000))
	local model = TrackBuilder.Build(spec, origin)
	model.Parent = Workspace
	local function find(name)
		return model:FindFirstChild(name, true)
	end
	local checkpoint = find("Checkpoint")
	check(checks, "checkpoint_exists", checkpoint and 1 or 0, 1, checkpoint ~= nil)
	local line, area, pad = find("FinishLine"), find("CheckpointArea"), find("WinPad")
	check(checks, "finish_line_exists", line and 1 or 0, 1, line ~= nil and line:IsA("BasePart"))
	check(checks, "checkpoint_area_exists", area and 1 or 0, 1, area ~= nil and area:IsA("BasePart"))
	check(checks, "win_pad_exists", pad and 1 or 0, 1, pad ~= nil and pad:IsA("BasePart"))
	if checkpoint then
		local inside = (line and line:IsDescendantOf(checkpoint))
			and (area and area:IsDescendantOf(checkpoint))
			and (pad and pad:IsDescendantOf(checkpoint))
		check(checks, "checkpoint_contains_parts", inside and 1 or 0, 1, inside == true)
	end
	local cash = type(TrackBuilder.CashFor) == "function" and TrackBuilder.CashFor(spec.Number) or nil
	local perTrack = type(TrackBuilder.CashFor) == "function" and TrackBuilder.CashFor(1) or 0
	local second = type(TrackBuilder.CashFor) == "function" and TrackBuilder.CashFor(2) or 0
	local third = type(TrackBuilder.CashFor) == "function" and TrackBuilder.CashFor(3) or 0
	-- owner 2026-10-27 (track rule 6): Cash = PayoutCurve.Cash(Number), $100 on Track 1, x10 then x7.5 alternating.
	-- World 2 (design doc 4.47, owner 2026-11-24; WORLD2_SPEC "Rewards"): Track N pays World 1 Track 10's Cash x
	-- WORLD2_STEP^N, so Track 1 is that x WORLD2_STEP and each track x WORLD2_STEP more. The step is a placeholder, so it
	-- is read from the config (as track2_pays_ten_times_track1 does); World 1's numbers stay the doc's literals.
	local PayoutCurve = PAYOUT.module()
	local world2 = require(Shared:WaitForChild("WorldConfig")).Id == 2
	local step = world2 and PayoutCurve and PayoutCurve.WORLD2_STEP or nil
	local base = world2 and step and PAYOUT.CASH[10] * step or PAYOUT.CASH[1]
	check(checks, "cash_track1_is_base", perTrack, base, perTrack == base)
	local wantCash = -1
	if type(spec.Number) == "number" and spec.Number >= 1 then
		wantCash = world2 and step and PAYOUT.CASH[10] * step ^ spec.Number or PAYOUT.cash(spec.Number)
	end
	check(checks, "cash_equal_payout_curve", cash or -1, wantCash, cash ~= nil and wantCash >= 1 and cash == wantCash)
	-- audit 2026-11-29 T-03: the doc's literal, not a value read from PayoutCurve (World 2: WORLD2_SPEC.md:230-234)
	local literalCash = type(spec.Number) == "number"
		and (world2 and PAYOUT.W2_CASH[spec.Number] or PAYOUT.CASH[spec.Number])
	check(checks, "cash_literal_from_doc", cash or -1, literalCash or -1, literalCash ~= nil and cash == literalCash)
	local curveCash = nil
	if world2 then
		curveCash = PayoutCurve and type(PayoutCurve.TrackCash) == "function" and PayoutCurve.TrackCash(spec.Number, 2)
			or nil
	else
		curveCash = PayoutCurve and type(PayoutCurve.Cash) == "function" and PayoutCurve.Cash(spec.Number) or nil
	end
	check(checks, "cash_uses_payout_curve", curveCash or -1, cash or -1, cash ~= nil and curveCash == cash)
	local up2, up3 = 10, 7.5 -- World 1: x10 then x7.5
	if world2 then
		up2, up3 = step or -1, step or -1 -- World 2: x WORLD2_STEP per track
	end
	check(
		checks,
		"cash_scale_exponential",
		third,
		up3 * second,
		perTrack >= 1 and second == up2 * perTrack and third == up3 * second
	)
	check(
		checks,
		"cash_per_track_constant_removed",
		TrackBuilder.CASH_PER_TRACK == nil and 1 or 0,
		1,
		TrackBuilder.CASH_PER_TRACK == nil
	)
	if pad and pad:IsA("BasePart") then
		check(checks, "pad_neon", pad.Material == Enum.Material.Neon and 1 or 0, 1, pad.Material == Enum.Material.Neon)
		-- retired: pad_yellow. Owner 2026-11-03 (BIOME_ENVIRONMENT_SPEC, above section 3): a track's finish pad may take
		-- its biome's palette colour; it need not be yellow.
		check(checks, "pad_no_collide", pad.CanCollide and 1 or 0, 0, pad.CanCollide == false)
		local biggest = math.max(pad.Size.X, pad.Size.Y, pad.Size.Z)
		check(checks, "pad_small", biggest, 16, biggest <= 16)
		local tagged = CollectionService:HasTag(pad, "WinPad")
		check(checks, "pad_tagged", tagged and 1 or 0, 1, tagged)
		local attr = pad:GetAttribute("Cash")
		check(checks, "pad_cash_attr", type(attr) == "number" and attr or -1, cash or -1, cash ~= nil and attr == cash)
		local gui = pad:FindFirstChildWhichIsA("BillboardGui", true)
		check(checks, "pad_billboard", gui and 1 or 0, 1, gui ~= nil)
		if gui then
			local label = gui:FindFirstChildWhichIsA("TextLabel", true)
			-- owner 2026-10-28 (track rule 6): billboard shows HUD short money; Cash attribute stays full
			local hudMod = Shared:FindFirstChild("HudFormat")
			local HudFormat = hudMod and require(hudMod)
			local want = (cash and HudFormat) and HudFormat.MoneyText(pad:GetAttribute("Cash")) or "?"
			-- the doc's literals: World 1 $100 to $31.6b; World 2 "$63.3b" to "$32.4t" (WORLD2_SPEC "Rewards")
			local literals = require(Shared:WaitForChild("WorldConfig")).Id == 2 and { [1] = "$63.3b", [10] = "$32.4t" }
				or { [1] = "$100", [10] = "$31.6b" }
			local literal = literals[spec.Number]
			if literal then
				check(checks, "pad_text_literal", label and 1 or 0, 1, label ~= nil and label.Text == literal)
			end
			check(checks, "pad_text", label and 1 or 0, 1, label ~= nil and label.Text == want)
			local d = gui.MaxDistance
			-- user asked for +20 studs: 40 -> 60
			check(checks, "pad_text_distance", d, 60, d == 60)
			local wd = TrackBuilder.WIN_TEXT_DISTANCE
			check(checks, "pad_text_distance_const", wd or -1, 60, wd == 60 and d == wd)
		end
		local endWorld = origin:PointToWorldSpace(layout.EndPosition)
		local gap = (pad.Position - endWorld).Magnitude
		-- Brief-driven: the checkpoint zone is long (CHECKPOINT_LENGTH) so the runner can swing over the pad and
		-- back within its cornering limit; the pad may sit anywhere in that zone (pad_on_area bounds it).
		local zone = TrackBuilder.CHECKPOINT_LENGTH
		check(checks, "pad_near_finish", gap, zone or -1, type(zone) == "number" and gap <= zone)
	end
	if expect and expect.WidePad then
		checkWideCheckpoint(checks, layout, model, origin, area, pad, line, spec)
	end
	model:Destroy()
end

-- Track acceptance test: the spec written first by test-writer in ServerTest/TrackTests/<Name>.luau.
-- Red until the track exists and meets every expectation; then also runs a lap.
-- Decor never blocks a runner (StartLine, FinishLine, Start marker, WinPad are CanCollide == false); the drivable
-- road and the CheckpointArea stay solid. Built on its own, away from everything else.
local DECOR_NO_COLLIDE = {
	{ "StartLine", "start_line_no_collide" },
	{ "FinishLine", "finish_line_no_collide" },
	{ "Start", "start_marker_no_collide" },
	{ "WinPad", "win_pad_decor_no_collide" },
}
local function checkTrackCollision(checks, spec)
	local okBuild, model = pcall(TrackBuilder.Build, spec, CFrame.new(LAP_ORIGIN + Vector3.new(-9000, 0, 0)))
	if not okBuild or typeof(model) ~= "Instance" then
		check(checks, "decor_track_builds", 0, 1, false)
		return
	end
	model.Name = "ServerTestDecorTrack"
	model.Parent = Workspace
	for _, pair in DECOR_NO_COLLIDE do
		local found, colliding = 0, 0
		for _, d in model:GetDescendants() do
			if d.Name == pair[1] and d:IsA("BasePart") then
				found += 1
				if d.CanCollide then
					colliding += 1
				end
			end
		end
		check(checks, pair[2], found == 0 and -1 or colliding, 0, found >= 1 and colliding == 0)
	end
	local road = model:FindFirstChild("Road")
	local roadParts, roadSolid = 0, 0
	if road then
		for _, d in road:GetDescendants() do
			if d:IsA("BasePart") then
				roadParts += 1
				if d.CanCollide then
					roadSolid += 1
				end
			end
		end
	end
	check(checks, "road_collides", roadSolid, roadParts, roadParts >= 1 and roadSolid == roadParts)
	local area = model:FindFirstChild("CheckpointArea", true)
	local areaOk = area ~= nil and area:IsA("BasePart") and area.CanCollide == true
	check(checks, "checkpoint_area_still_collides", areaOk and 1 or 0, 1, areaOk)
	model:Destroy()
end

function Scenarios.track(trackName)
	local label = "track:" .. trackName
	-- World 2's briefs live in TrackTests/World2 (WORLD2_SPEC "World 2 track layout"); World 1's at the top
	local briefs = script.Parent.TrackTests
	if require(Shared:WaitForChild("WorldConfig")).Id == 2 then
		briefs = briefs:FindFirstChild("World2") or briefs
	end
	local testModule = briefs:FindFirstChild(trackName)
	if not testModule then
		return result(label, { { name = "test_file_exists", value = 0, limit = 1, pass = false } }, {})
	end
	local expect = require(testModule)
	local spec = TrackRegistry.Get(trackName)
	if not spec then
		return result(label, { { name = "track_exists", value = 0, limit = 1, pass = false } }, {})
	end

	local layout = TrackBuilder.Layout(spec)
	local checks = {}
	-- audit 2026-11-29 T-14: a check below is skipped when its brief field is missing, so the fields every brief must
	-- state are required here (a deleted limit is a fail, not a lost check), and a stated Biome is compared
	do
		local missing = {}
		for _, field in
			{
				"Number",
				"Closed",
				"MinWidth",
				"MinRadius",
				"TargetLength",
				"StraightEndsMin",
				"Checkpoint",
				"NoOverlap",
				"RunnerRuns",
			}
		do
			if expect[field] == nil then
				table.insert(missing, field)
			end
		end
		check(checks, "brief_fields_present", #missing, 0, #missing == 0)
		if expect.Biome ~= nil then
			check(checks, "biome", spec.Biome == expect.Biome and 1 or 0, 1, spec.Biome == expect.Biome)
		end
	end
	if expect.Closed ~= nil then
		check(checks, "closed", layout.Closed and 1 or 0, expect.Closed and 1 or 0, layout.Closed == expect.Closed)
	end
	-- MinLength / MaxLength: kept for any test file that still states a band; Tracks 1-10 use TargetLength
	-- (docs/TRACKS_AND_BIOMES_SPEC.md "Lengths", owner 2026-10-30), checked in TrackChainTests below
	if expect.MinLength then
		check(checks, "min_length", layout.Length, expect.MinLength, layout.Length >= expect.MinLength)
	end
	if expect.MaxLength then
		check(checks, "max_length", layout.Length, expect.MaxLength, layout.Length <= expect.MaxLength)
	end
	if expect.MinWidth then
		check(checks, "min_width", layout.Width, expect.MinWidth, layout.Width >= expect.MinWidth)
	end
	if expect.MinRadius then
		local smallest = math.huge
		for _, seg in spec.Segments do
			if seg.Type == "Turn" then
				smallest = math.min(smallest, seg.Radius)
			end
		end
		check(checks, "min_radius", smallest, expect.MinRadius, smallest >= expect.MinRadius)
	end
	if expect.MinPeakHeight then
		check(checks, "min_peak_height", layout.Peak, expect.MinPeakHeight, layout.Peak >= expect.MinPeakHeight)
	end
	if expect.MaxGradeDeg then
		check(checks, "max_grade_deg", layout.MaxGradeDeg, expect.MaxGradeDeg, layout.MaxGradeDeg <= expect.MaxGradeDeg)
	end
	if expect.MinLoops then
		check(checks, "min_loops", layout.LoopCount, expect.MinLoops, layout.LoopCount >= expect.MinLoops)
	end
	if expect.MinTurns then
		local turns = 0
		for _, seg in spec.Segments do
			if seg.Type == "Turn" then
				turns += 1
			end
		end
		check(checks, "min_turns", turns, expect.MinTurns, turns >= expect.MinTurns)
	end
	if expect.Number then
		check(checks, "number", spec.Number or -1, expect.Number, spec.Number == expect.Number)
	end
	if expect.MinStartFinishGap then
		local gap = layout.EndPosition.Magnitude
		local need = expect.MinStartFinishGap * layout.Width
		check(checks, "start_finish_gap", gap, need, gap >= need)
	end
	if expect.StraightEndsMin then
		local segs = spec.Segments
		local first, last = segs[1], segs[#segs]
		local okFirst = first ~= nil and first.Type == "Straight" and (first.Length or 0) >= expect.StraightEndsMin
		local okLast = last ~= nil and last.Type == "Straight" and (last.Length or 0) >= expect.StraightEndsMin
		check(checks, "first_segment_straight", first and first.Length or 0, expect.StraightEndsMin, okFirst)
		check(checks, "last_segment_straight", last and last.Length or 0, expect.StraightEndsMin, okLast)
	end
	if expect.Checkpoint then
		checkCheckpoint(checks, spec, layout, expect)
	end
	checkTrackCollision(checks, spec)

	-- track geometry rules (min radius, max grade, closure, end straights); TrackBuilder.Build returns this same layout
	local validation = TrackValidator.Validate(spec, layout)
	check(checks, "track_valid", #validation.Issues, 0, validation.Ok)

	-- target length, chain / plaza no-overlap, runner at normal and max stat speed (TrackChainTests.luau)
	local metrics = validation.Ok and {} or { issues = validation.Issues }
	local trackChain = Scenarios._trackChain
	if trackChain then
		trackChain.track(function(name, value, limit, ok)
			check(checks, name, value, limit, ok)
		end, spec, layout, expect, metrics)
	else
		check(checks, "track_chain_tests_loaded", 0, 1, false)
	end

	-- car lap bots retired with the car (docs/WORLD_REDESIGN_SPEC.md section 2): no bot lap here any more
	-- audit 2026-11-29 T-14: an emptied brief or a skipped chain block shows as too few checks
	check(checks, "min_check_count", #checks, 12, #checks >= 12)
	return result(label, checks, metrics)
end

-- Chain: tracks joined finish-to-start in Number order must connect and never overlap. Layout-only.
function Scenarios.chain()
	local checks = {}
	local specs = type(TrackRegistry.Chain) == "function" and TrackRegistry.Chain() or {}
	check(checks, "chain_length", #specs, 2, #specs >= 2)
	check(checks, "track_lift", TrackBuilder.TRACK_LIFT or -1, 1, TrackBuilder.TRACK_LIFT == 1)
	if #specs < 2 or type(TrackBuilder.EndCFrame) ~= "function" then
		check(checks, "end_cframe_api", 0, 1, false)
		return result("chain", checks, {})
	end

	local seen, unique = {}, true
	for _, spec in specs do
		if seen[spec.Number] then
			unique = false
		end
		seen[spec.Number] = true
	end
	check(checks, "unique_numbers", unique and 1 or 0, 1, unique)

	-- laid out from TrackBuilder.CHAIN_ORIGIN as Main.server builds it (owner 2026-10-30; was the world origin)
	local TrackChain = require(script.Parent.TrackChainTests)
	check(
		checks,
		"chain_origin_defined",
		typeof(TrackBuilder.CHAIN_ORIGIN) == "CFrame" and 1 or 0,
		1,
		typeof(TrackBuilder.CHAIN_ORIGIN) == "CFrame"
	)
	local tracks, racePathsOk = TrackChain.world(TrackBuilder, specs)
	check(checks, "chain_race_paths", racePathsOk and 1 or 0, 1, racePathsOk)

	local worstJoint = 0
	for i = 1, #tracks - 1 do
		local a, b = tracks[i].Points, tracks[i + 1].Points
		worstJoint = math.max(worstJoint, (b[1] - a[#a]).Magnitude)
	end
	check(checks, "tracks_connect", worstJoint, 1, worstJoint <= 1)

	-- The race path must join too: track N's path ends where track N+1's path starts, heading straight on.
	if racePathsOk then
		local worstRaceJoint, worstRaceTurn = 0, 1
		for i = 1, #tracks - 1 do
			local a, b = tracks[i].Race, tracks[i + 1].Race
			worstRaceJoint = math.max(worstRaceJoint, (b[1] - a[#a]).Magnitude)
			local into = flatV(a[#a] - a[#a - 1])
			local out = flatV(b[2] - b[1])
			if into.Magnitude > 0 and out.Magnitude > 0 then
				worstRaceTurn = math.min(worstRaceTurn, into.Unit:Dot(out.Unit))
			else
				worstRaceTurn = -1
			end
		end
		check(checks, "race_paths_connect", worstRaceJoint, 1, worstRaceJoint <= 1)
		check(checks, "race_paths_heading_continuous", worstRaceTurn, 0.99, worstRaceTurn >= 0.99)
	else
		check(checks, "race_paths_connect", -1, 1, false)
		check(checks, "race_paths_heading_continuous", -1, 0.99, false)
	end

	-- Heading continuity: the next track must leave in the direction the previous one arrived
	-- (a joint that only matches by position could still turn the road 90 degrees).
	local worstTurn = 1
	for i = 1, #tracks - 1 do
		local a, b = tracks[i].Points, tracks[i + 1].Points
		if #a >= 2 and #b >= 2 then
			local into = (a[#a] - a[#a - 1]) * Vector3.new(1, 0, 1)
			local out = (b[2] - b[1]) * Vector3.new(1, 0, 1)
			if into.Magnitude > 0 and out.Magnitude > 0 then
				worstTurn = math.min(worstTurn, into.Unit:Dot(out.Unit))
			else
				worstTurn = -1
			end
		end
	end
	check(checks, "joint_heading_continuous", worstTurn, 0.99, worstTurn >= 0.99)

	-- Overlap: centre waypoints AND race-path waypoints of different tracks stay a road width + 8 apart
	-- (except near the joint they share). Same rule as before, grid-bucketed and yielding (long tracks).
	-- value: nearest pair found within one grid cell (-1: none that close)
	local clearOk, minClear, worstPair = TrackChain.overlap(tracks)
	check(checks, "chain_no_overlap", minClear or -1, 44, clearOk)

	-- Ten numbered tracks spiralling outward from the plaza (WORLD_REDESIGN_SPEC section 3, TRACKS_AND_BIOMES_SPEC)
	local radii = TrackChain.chain(function(name, value, limit, ok)
		check(checks, name, value, limit, ok)
	end, tracks)

	-- Apron clear: nothing else runs through a track's wide checkpoint area. Waypoints more than 100
	-- studs of path from a finish point F (own track: before F; next track: after its start) must stay
	-- outside the apron (Width/2 + APRON) plus a road half-width and a 4 stud margin.
	local APRON = TrackBuilder.CHECKPOINT_APRON
	local apronOk = type(APRON) == "number"
	local worstApron = math.huge
	if apronOk then
		local arcs = {}
		for i, t in tracks do
			local a = table.create(#t.Points, 0)
			for k = 2, #t.Points do
				a[k] = a[k - 1] + (t.Points[k] - t.Points[k - 1]).Magnitude
			end
			arcs[i] = a
		end
		for i = 1, #tracks do
			local F = tracks[i].End
			for j = 1, #tracks do
				local need = tracks[i].Layout.Width / 2 + APRON + tracks[j].Layout.Width / 2 + 4
				for k, p in tracks[j].Points do
					local skip = false
					if j == i then
						skip = arcs[j][#arcs[j]] - arcs[j][k] <= 100
					elseif j == i + 1 then
						skip = arcs[j][k] <= 100
					end
					if not skip then
						local d = (p - F).Magnitude
						worstApron = math.min(worstApron, d - need)
					end
				end
			end
		end
	end
	check(checks, "apron_clear", worstApron == math.huge and -1 or worstApron, 0, apronOk and worstApron >= 0)
	return result("chain", checks, { tracks = #tracks, mean_radii = radii, nearest_pair = worstPair })
end

-- Money: MoneyService contract (cooldown, award validation, server-side pad payout).
function Scenarios.money()
	local checks = {}
	local serverFolder = script.Parent.Parent
	local moduleScript = serverFolder:FindFirstChild("MoneyService")
	local ok, Money = false, nil
	if moduleScript then
		ok, Money = pcall(require, moduleScript)
	end
	check(checks, "money_service_exists", ok and type(Money) == "table" and 1 or 0, 1, ok and type(Money) == "table")
	if not (ok and type(Money) == "table") then
		return result("money", checks, {})
	end

	local cleanup = {}
	local function track(inst)
		table.insert(cleanup, inst)
		return inst
	end
	local function balanceOf(player)
		local stats = player:FindFirstChild("leaderstats")
		local m = stats and stats:FindFirstChild("Money")
		return m and m.Value or -1
	end
	local function buildPad(name, x)
		local spec = TrackRegistry.Get(name)
		if not spec then
			return nil, nil
		end
		local model = track(TrackBuilder.Build(spec, CFrame.new(LAP_ORIGIN + Vector3.new(x, 0, -9000))))
		model.Parent = Workspace
		return model:FindFirstChild("WinPad", true), spec
	end

	local cooldown = Money.COOLDOWN
	check(
		checks,
		"money_cooldown_positive",
		type(cooldown) == "number" and cooldown or -1,
		0,
		type(cooldown) == "number" and cooldown > 0 and cooldown < math.huge
	)
	cooldown = type(cooldown) == "number" and cooldown > 0 and cooldown or 1

	local player = track(Instance.new("Folder"))
	player.Name = "ServerTestFakePlayer"
	player.Parent = Workspace
	Money.Setup(player)
	Money.Setup(player) -- idempotent
	local stats = player:FindFirstChild("leaderstats")
	local money = stats and stats:FindFirstChild("Money")
	check(
		checks,
		"leaderstats_folder",
		stats and stats:IsA("Folder") and 1 or 0,
		1,
		stats ~= nil and stats:IsA("Folder")
	)
	check(
		checks,
		"money_is_numbervalue", -- owner 2026-10-27: NumberValue (IntValue is int64, caps at 9e18)
		money and money:IsA("NumberValue") and 1 or 0,
		1,
		money ~= nil and money:IsA("NumberValue")
	)
	check(checks, "money_starts_zero", balanceOf(player), 0, balanceOf(player) == 0)
	local count = 0
	for _, child in player:GetChildren() do
		if child.Name == "leaderstats" then
			count += 1
		end
	end
	check(checks, "setup_idempotent", count, 1, count == 1)

	-- Award validation
	local before = balanceOf(player)
	local bad = { -5, 0, 0 / 0, math.huge, 2e30, "100", true }
	local allRejected = true
	for _, v in bad do
		local r = Money.Award(player, v)
		if r ~= nil or balanceOf(player) ~= before then
			allRejected = false
		end
	end
	check(checks, "award_rejects_invalid", allRejected and 1 or 0, 1, allRejected)
	local paid = Money.Award(player, 25)
	check(
		checks,
		"award_valid_returns_balance",
		paid or -1,
		before + 25,
		paid == before + 25 and balanceOf(player) == before + 25
	)
	-- owner 2026-10-27: Track 10's payout (3.16e10) was silently refused at the old 1e9 MAX_AWARD
	do
		local b10 = balanceOf(player)
		local cash10 = PAYOUT.CASH[10]
		local r10 = Money.Award(player, cash10)
		check(
			checks,
			"award_track10_payout_accepted",
			r10 or -1,
			b10 + cash10,
			r10 == b10 + cash10 and balanceOf(player) == b10 + cash10
		)
		local moneyV = player.leaderstats.Money
		moneyV.Value = PAYOUT.MONEY_CAP - 1e28
		local rc = Money.Award(player, 1e29)
		local after = balanceOf(player)
		check(
			checks,
			"award_above_cap_clamped",
			after,
			PAYOUT.MONEY_CAP,
			after <= PAYOUT.MONEY_CAP and after == PAYOUT.MONEY_CAP and (rc == nil or rc <= PAYOUT.MONEY_CAP)
		)
		moneyV.Value = b10
	end

	-- Pad payout
	-- this world's first two tracks (World 1: Oval and Hill)
	local chainName = {}
	for _, name in TrackRegistry.Names() do
		local numbered = TrackRegistry.Get(name)
		if numbered and numbered.Number then
			chainName[numbered.Number] = name
		end
	end
	local pad1, spec1 = buildPad(chainName[1], 0)
	local pad2, spec2 = buildPad(chainName[2], 400)
	check(checks, "money_pads_exist", (pad1 and pad2) and 1 or 0, 1, pad1 ~= nil and pad2 ~= nil)
	if pad1 and pad2 and type(TrackBuilder.CashFor) == "function" then
		local want1 = TrackBuilder.CashFor(spec1.Number)
		local want2 = TrackBuilder.CashFor(spec2.Number)
		local t0 = 1000
		local p1 = Money.Collect(player, pad1, t0)
		check(checks, "collect_pays_pad_cash", p1 or -1, want1, want1 >= 1 and p1 == want1)
		-- audit 2026-11-29 T-03: Track 1 and 2 pad Cash as the doc's literals (World 1 PAYOUT.CASH, World 2 W2_CASH)
		local literal = require(ReplicatedStorage.Shared.WorldConfig).Id == 2 and PAYOUT.W2_CASH or PAYOUT.CASH
		check(checks, "collect_track1_literal", p1 or -1, literal[spec1.Number] or -1, p1 == literal[spec1.Number])
		check(checks, "collect_adds_to_balance", balanceOf(player), 25 + want1, balanceOf(player) == 25 + want1)
		local p1b = Money.Collect(player, pad1, t0 + cooldown * 0.5)
		check(checks, "collect_cooldown_blocks", p1b or -1, 0, p1b == 0)
		check(checks, "cooldown_no_balance_change", balanceOf(player), 25 + want1, balanceOf(player) == 25 + want1)
		local p1c = Money.Collect(player, pad1, t0 + cooldown + 0.01)
		check(checks, "collect_after_cooldown_pays", p1c or -1, want1, p1c == want1)

		-- cooldown is per pad: another pad pays immediately
		local p2 = Money.Collect(player, pad2, t0 + cooldown + 0.02)
		check(checks, "collect_track2_literal", p2 or -1, literal[spec2.Number] or -1, p2 == literal[spec2.Number])
		-- owner 2026-10-27: Track 2 pays x10 Track 1 (PayoutCurve.GROWTH[1]). World 2 (design doc 4.47, WORLD2_SPEC
		-- "Rewards"): Track N pays World 1's Track 10 x WORLD2_STEP^N, so Track 2 pays WORLD2_STEP times Track 1.
		-- The World 2 step is a placeholder (docs/OWNER_QUESTIONS.md "world2-awakening-rewards" item 1), so it is read
		-- from the config; World 1's numbers stay the doc's literals.
		local world2 = require(ReplicatedStorage.Shared.WorldConfig).Id == 2
		local step = world2 and PAYOUT.module().WORLD2_STEP or 10
		local first = world2 and PAYOUT.CASH[10] * step or PAYOUT.CASH[1]
		check(
			checks,
			"track2_pays_ten_times_track1",
			p2 or -1,
			step * want1,
			spec1.Number == 1 and spec2.Number == 2 and want1 == first and want2 == step * want1 and p2 == want2
		)

		-- cooldown is per player
		local other = track(Instance.new("Folder"))
		other.Name = "ServerTestFakePlayer2"
		other.Parent = Workspace
		Money.Setup(other)
		local po = Money.Collect(other, pad1, t0 + cooldown + 0.03)
		check(checks, "cooldown_is_per_player", po or -1, want1, po == want1 and balanceOf(other) == want1)

		-- Untagged / cashless pads pay nothing
		local before2 = balanceOf(player)
		local fake = track(Instance.new("Part"))
		fake.Anchored = true
		fake:SetAttribute("Cash", 500)
		fake.Parent = Workspace
		local pf = Money.Collect(player, fake, t0 + 10 * cooldown)
		check(checks, "collect_untagged_pays_zero", pf or -1, 0, pf == 0 and balanceOf(player) == before2)
		fake:AddTag("WinPad")
		fake:SetAttribute("Cash", nil)
		local pn = Money.Collect(player, fake, t0 + 20 * cooldown)
		check(checks, "collect_no_cash_pays_zero", pn or -1, 0, pn == 0 and balanceOf(player) == before2)
		fake:SetAttribute("Cash", -50)
		local pneg = Money.Collect(player, fake, t0 + 30 * cooldown)
		check(checks, "collect_negative_cash_pays_zero", pneg or -1, 0, pneg == 0 and balanceOf(player) == before2)

		-- Huge or non-numeric Cash on a pad (tampered attribute) pays nothing
		for i, bogus in { 2e30, 1e31, math.huge, 0 / 0, "500", true } do
			fake:SetAttribute("Cash", bogus)
			local pb = Money.Collect(player, fake, t0 + (40 + i) * cooldown)
			local name = "collect_bogus_cash_pays_zero_" .. i
			check(checks, name, pb or -1, 0, pb == 0 and balanceOf(player) == before2)
		end
		-- a huge tamper on a real track pad is also ignored, for a fresh player
		local victim = track(Instance.new("Folder"))
		victim.Name = "ServerTestFakePlayer3"
		victim.Parent = Workspace
		Money.Setup(victim)
		pad1:SetAttribute("Cash", 2e30)
		local ph = Money.Collect(victim, pad1, t0 + 100 * cooldown)
		check(checks, "collect_huge_cash_ignored", ph or -1, 0, ph == 0 and balanceOf(victim) == 0)
		-- a rejected collect must not start the cooldown
		pad1:SetAttribute("Cash", want1)
		local pr = Money.Collect(victim, pad1, t0 + 100 * cooldown + 0.001)
		check(checks, "rejected_collect_no_cooldown", pr or -1, want1, pr == want1 and balanceOf(victim) == want1)

		-- Fractional amounts: balance stays whole, reported == actually paid
		local fb = balanceOf(player)
		local fr = Money.Award(player, 2.7)
		check(checks, "award_fraction_floors", fr or -1, fb + 2, fr == fb + 2 and balanceOf(player) == fb + 2)
		fb = balanceOf(player)
		local tiny = Money.Award(player, 0.5)
		check(checks, "award_subunit_rejected", tiny == nil and 1 or 0, 1, tiny == nil and balanceOf(player) == fb)
		fake:SetAttribute("Cash", 7.9)
		local pfr = Money.Collect(player, fake, t0 + 200 * cooldown)
		check(checks, "collect_fraction_reported_equals_paid", pfr or -1, 7, pfr == 7 and balanceOf(player) == fb + 7)
		fb = balanceOf(player)
		fake:SetAttribute("Cash", 0.5)
		local psub = Money.Collect(player, fake, t0 + 300 * cooldown)
		check(checks, "collect_subunit_cash_pays_zero", psub or -1, 0, psub == 0 and balanceOf(player) == fb)
	else
		check(checks, "cash_api", 0, 1, false)
	end

	-- PlayerFromPart: unrelated parts resolve to nil
	local stray = track(Instance.new("Part"))
	stray.Parent = Workspace
	check(
		checks,
		"player_from_stray_part_nil",
		Money.PlayerFromPart(stray) == nil and 1 or 0,
		1,
		Money.PlayerFromPart(stray) == nil
	)
	local runner = track(Instance.new("Model"))
	runner:SetAttribute("Owner", -987654321) -- no such player connected
	local runnerPart = Instance.new("Part")
	runnerPart.Parent = runner
	runner.Parent = Workspace
	check(
		checks,
		"player_from_unowned_runner_nil",
		Money.PlayerFromPart(runnerPart) == nil and 1 or 0,
		1,
		Money.PlayerFromPart(runnerPart) == nil
	)

	-- Shared/PayoutCurve (owner 2026-10-27, design doc "payout and price curves"): pure maths, every call pcall-guarded
	local PayoutCurve = PAYOUT.module()
	local curveApi = PayoutCurve ~= nil
		and type(PayoutCurve.Ratio) == "function"
		and type(PayoutCurve.Cash) == "function"
		and type(PayoutCurve.NiceRound) == "function"
		and type(PayoutCurve.Cost) == "function"
	check(checks, "payout_curve_api_exists", curveApi and 1 or 0, 1, curveApi)
	if curveApi then
		local function pc(fname, ...)
			local okc, v = pcall(PayoutCurve[fname], ...)
			return okc and v or nil
		end
		local g = PayoutCurve.GROWTH
		local constOk = PayoutCurve.BASE_CASH == 100
			and type(g) == "table"
			and #g == 2
			and g[1] == 10
			and g[2] == 7.5
			and PayoutCurve.COST_POWER == 1.5
		check(checks, "payout_curve_constants", constOk and 1 or 0, 1, constOk)
		local ratioBad, cashBad = 0, 0
		for n = 1, 10 do
			if pc("Ratio", n) ~= PAYOUT.RATIO[n] then
				ratioBad += 1
			end
			if pc("Cash", n) ~= PAYOUT.CASH[n] or TrackBuilder.CashFor(n, 1) ~= PAYOUT.CASH[n] then -- World 1 curve
				cashBad += 1
			end
		end
		check(checks, "payout_curve_ratio_tracks_1_to_10", ratioBad, 0, ratioBad == 0)
		check(checks, "payout_curve_cash_tracks_1_to_10", cashBad, 0, cashBad == 0)
		check(checks, "payout_track10_cash", pc("Cash", 10) or -1, 31640625000, pc("Cash", 10) == 31640625000)
		-- bad / non-number n reads as Track 1; n is floored
		local badN = 0
		local badInputs = table.pack(nil, "3", 0 / 0, {}, true)
		for i = 1, badInputs.n do
			local n = badInputs[i]
			if pc("Ratio", n) ~= 1 or pc("Cash", n) ~= 100 then
				badN += 1
			end
		end
		if pc("Ratio", 2.9) ~= 10 or pc("Cash", 3.5) ~= 7500 or pc("Cash", 0) ~= 100 or pc("Cash", -4) ~= 100 then
			badN += 1
		end
		check(checks, "payout_curve_bad_input_is_track1", badN, 0, badN == 0)
		-- NiceRound: 2 significant figures, halves up, 0 for bad input
		local niceBad = 0
		for _, c in
			{
				{ 4743.4, 4700 },
				{ 225, 230 },
				{ 165, 170 },
				{ 995, 1000 },
				{ 97427.9, 97000 },
				{ 150, 150 },
				{ 75, 75 },
				{ 31640625000, 32000000000 },
			}
		do
			if pc("NiceRound", c[1]) ~= c[2] then
				niceBad += 1
			end
		end
		local badNice = table.pack(nil, "1500", 0 / 0, {})
		for i = 1, badNice.n do
			if pc("NiceRound", badNice[i]) ~= 0 then
				niceBad += 1
			end
		end
		check(checks, "payout_curve_nice_round", niceBad, 0, niceBad == 0)
		-- Cost(base, step) = NiceRound(base * Ratio(step) ^ 1.5)
		local costBad = 0
		for _, c in
			{
				{ 500, 1, 500 },
				{ 500, 2, 16000 },
				{ 500, 3, 320000 },
				{ 500, 9, 89000000000000 },
				{ 150, 2, 4700 },
				{ 150, 5, 63000000 },
				{ 150, 7, 41000000000 },
				{ 2500, 2, 79000 },
				{ 2500, 3, 1600000 },
				{ 500, nil, 500 },
				{ 500, "4", 500 },
				{ 500, 2.7, 16000 },
			}
		do
			if pc("Cost", c[1], c[2]) ~= c[3] then
				costBad += 1
			end
		end
		check(checks, "payout_curve_cost", costBad, 0, costBad == 0)
	end

	for _, inst in cleanup do
		inst:Destroy()
	end
	return result("money", checks, {})
end

local RACE_ORIGIN = Vector3.new(-20000, 0, 20000)
local RACE_LOOKAHEAD_FLAT = 30 -- studs of path that must be level for a "flat straight" sample
local RACE_LOOKAHEAD_STRAIGHT = 80 -- studs of path that must be curvature-free for a sample
-- centre-line window lost the runner (it runs LANE_OFFSET right of centre): do a full-polyline search
local RACE_CENTRE_RESYNC = 3 * TrackBuilder.LANE_OFFSET
local RACE_MIN_SAMPLES = 30
-- deg of heading per stud travelled: the tightest lane radius (~43 studs) is 1.33; a heading snapped to the waypoint polyline is >= 2.4
local RAIL_MAX_YAW_PER_STUD = 2.0

local function tryRequire(parent, name)
	local module = parent:FindFirstChild(name)
	if not module then
		return nil
	end
	local ok, res = pcall(require, module)
	if ok and type(res) == "table" then
		return res
	end
	return nil
end

local function serverModule(name)
	return tryRequire(script.Parent.Parent, name)
end

local function sharedModule(name)
	return tryRequire(Shared, name)
end

-- Cruise (studs/s) of character `id` (nil = the starter) for a test player with no multis (design doc 4.13): what a
-- fresh player runs at, replacing the old RaceConfig.BASE_SPEED.
local function cruiseOfChar(id)
	local RaceConfig, Catalog = sharedModule("RaceConfig"), sharedModule("CharacterCatalog")
	return RaceConfig.Cruise(Catalog.Get(id or Catalog.STARTER_ID))
end

-- Distance from point p to the polyline through pts, looking only at segments lo..hi (3D). Returns distance,
-- the segment index, the closest point and the segment direction.
local function nearestOnPolyline(pts, p, lo, hi)
	local bestD, bestI, bestQ, bestDir = math.huge, lo, pts[lo], Vector3.zero
	for i = math.max(lo, 1), math.min(hi, #pts - 1) do
		local a, b = pts[i], pts[i + 1]
		local ab = b - a
		local len2 = ab:Dot(ab)
		if len2 > 1e-6 then
			local t = math.clamp((p - a):Dot(ab) / len2, 0, 1)
			local q = a + ab * t
			local d = (p - q).Magnitude
			if d < bestD then
				bestD, bestI, bestQ, bestDir = d, i, q, ab
			end
		end
	end
	return bestD, bestI, bestQ, bestDir
end

-- Stability, route and lane checks for one race run `st` (see Scenarios.race runRoute()). `prefix` names them.
local function checkStability(checks, prefix, st)
	local R = PhysicsTargets.race or {}
	local minUp = R.MinUpY or 1
	local maxDev = R.MaxPathDeviation or 0
	local spacing = 12 -- TrackBuilder WAYPOINT_SPACING: the driver's nearest-waypoint distance is up to half of it
	local pre = prefix == "race" and "race_" or (prefix .. "_")
	local rm = type(st.runMinUpY) == "number" and st.runMinUpY or -1
	check(checks, pre .. "never_tilted", rm, minUp, R.MinUpY ~= nil and rm >= minUp)
	check(checks, pre .. "body_never_tilted", st.minUpOwn, minUp, R.MinUpY ~= nil and st.minUpOwn >= minUp)
	-- flip recovery retired with the car (docs/WORLD_REDESIGN_SPEC.md section 2: a rail runner cannot flip).
	-- rail_never_snaps (IVS 2026-10-15) is replaced by the interpolation contract checks runner_<normal|max>_publishes_*
	-- in RunnerTests.luau and the client check ui_runner_smooth (docs/WORLD_REDESIGN_SPEC.md section 2, owner 2026-10-28).
	check(checks, pre .. "flips_limit", st.flips, R.MaxFlips or 0, R.MaxFlips ~= nil and st.flips <= R.MaxFlips)
	-- every route check needs RACE_MIN_SAMPLES measured frames, so an unmeasured run can never pass
	local function devOk(dev, nSamples)
		return R.MaxPathDeviation ~= nil and dev <= maxDev and (nSamples or 0) >= RACE_MIN_SAMPLES
	end
	check(checks, pre .. "sticks_to_path", st.dev, maxDev, devOk(st.dev, st.devN))
	check(checks, pre .. "sticks_to_path_track1", st.dev1, maxDev, devOk(st.dev1, st.dev1N))
	check(checks, pre .. "sticks_to_path_track2", st.dev2, maxDev, devOk(st.dev2, st.dev2N))
	check(
		checks,
		pre .. "always_faces_forward",
		st.minForwardAlignment,
		0.95,
		type(st.minForwardAlignment) == "number"
			and st.minForwardAlignment >= 0.95
			and (st.devN or 0) >= RACE_MIN_SAMPLES
	)
	-- heading must turn continuously along the rail, never snap from one waypoint segment to the next
	local yps = type(st.maxYawPerStud) == "number" and st.maxYawPerStud or -1
	check(
		checks,
		pre .. "rail_heading_smooth",
		yps,
		RAIL_MAX_YAW_PER_STUD,
		yps >= 0 and yps <= RAIL_MAX_YAW_PER_STUD and (st.yawN or 0) >= RACE_MIN_SAMPLES
	)
	-- run.MaxPathDeviation (driver.DistanceToCenter, nearest waypoint) must be reported and consistent with ours
	local rd = type(st.runMaxDev) == "number" and st.runMaxDev or -1
	check(
		checks,
		pre .. "run_reports_path_deviation",
		rd,
		maxDev + spacing / 2,
		rd >= 0 and rd >= st.dev - 0.5 and rd <= maxDev + spacing / 2
	)
	-- lane: right of the road centre line on straights, never on or across the centre line
	local mean = st.laneN > 0 and st.laneSum / st.laneN or -99
	check(checks, pre .. "drives_right_of_centre", mean, 10, st.laneN >= RACE_MIN_SAMPLES and mean >= 7 and mean <= 13)
	local minS = st.minSigned == math.huge and -99 or st.minSigned
	check(checks, pre .. "never_left_of_centre", minS, 0, st.minSigned ~= math.huge and minS > 0)
end

-- Auto race: the real chain (Oval then Hill) run by RaceService at the equipped character's fixed cruise
-- (GachaService.Cruise = RaceConfig.Cruise(spec) for a test player with no multis; design doc 4.13, no Speed stat).
-- Entries given to RaceService.BuildRoute / PathDriver.Chain are { Layout, Origin, Model, Number }.
function Scenarios.race()
	local T = PhysicsTargets.lap
	local checks = {}
	local RaceService = serverModule("RaceService")
	local RaceConfig = sharedModule("RaceConfig")
	local PathDriver = sharedModule("PathDriver")
	local Money = serverModule("MoneyService")
	local PlayerData = serverModule("PlayerData")
	local Gacha = serverModule("GachaService")
	local Catalog = sharedModule("CharacterCatalog")
	local apiOk = RaceService ~= nil
		and RaceConfig ~= nil
		and PathDriver ~= nil
		and Money ~= nil
		and PlayerData ~= nil
		and Catalog ~= nil
		and type(RaceService.BuildRoute) == "function"
		and type(RaceService.NewRun) == "function"
		and type(RaceConfig.Cruise) == "function"
		and Gacha ~= nil
		and type(Gacha.Cruise) == "function"
		and type(PlayerData.Setup) == "function"
		and type(PathDriver.Chain) == "function"
		and type(TrackBuilder.CashFor) == "function"
	check(checks, "race_api_exists", apiOk and 1 or 0, 1, apiOk)
	local specs = type(TrackRegistry.Chain) == "function" and TrackRegistry.Chain() or {}
	check(checks, "race_chain_has_two_tracks", #specs, 2, #specs >= 2)
	if not apiOk or #specs < 2 then
		return result("race", checks, {})
	end

	-- Runners: an Epic Balanced (~ the old HALF_STAT cruise), a Secret near MAX_CRUISE, and the Common starter
	local worldChar = require(script.Parent.AcceptanceSupport).worldChar -- World 2: a stand-in at the same cruise
	local FAST_ID, MAX_ID, SLOW_ID = worldChar("ds_sister"), worldChar("db_hero"), Catalog.STARTER_ID
	local function cruiseOf(id)
		return RaceConfig.Cruise(Catalog.Get(id))
	end
	local targetHalf = cruiseOf(FAST_ID)
	if type(targetHalf) ~= "number" then
		check(checks, "race_cruise_number", 0, 1, false)
		return result("race", checks, {})
	end

	local models = {}
	local entries = {}
	local origin = CFrame.new(RACE_ORIGIN + Vector3.new(0, TrackBuilder.TRACK_LIFT or 0, 0))
	for i = 1, 2 do
		local model, layout = TrackBuilder.Build(specs[i], origin)
		model.Name = "ServerTestRaceTrack" .. i
		model.Parent = Workspace
		table.insert(models, model)
		entries[i] = { Layout = layout, Origin = origin, Model = model, Number = specs[i].Number }
		origin = TrackBuilder.EndCFrame(layout, origin)
	end
	local function cleanup()
		for _, m in models do
			m:Destroy()
		end
	end

	local okRoute, route = pcall(RaceService.BuildRoute, entries)
	local routeOk = okRoute
		and type(route) == "table"
		and type(route.Path) == "table"
		and type(route.Path.WorldWaypoints) == "table"
		and type(route.Path.Curvature) == "table"
		and type(route.Pads) == "table"
	check(checks, "route_built", routeOk and 1 or 0, 1, routeOk)
	if not routeOk then
		cleanup()
		return result("race", checks, {})
	end
	check(checks, "route_has_two_pads", #route.Pads, 2, #route.Pads == 2)

	local wps, curv = route.Path.WorldWaypoints, route.Path.Curvature
	local n = #wps
	local totalLen = 0
	for i = 2, n do
		totalLen += (wps[i] - wps[i - 1]).Magnitude
	end
	-- per waypoint: is the road ahead a flat straight (curvature 0 and level), so speed must equal target
	local flatAhead = table.create(n, false)
	for i = 1, n do
		local acc, k, level, straight = 0, i, true, curv[i] == 0
		while k < n and acc < RACE_LOOKAHEAD_STRAIGHT do
			acc += (wps[k + 1] - wps[k]).Magnitude
			k += 1
			if curv[k] ~= 0 then
				straight = false
			end
			if acc <= RACE_LOOKAHEAD_FLAT and math.abs(wps[k].Y - wps[i].Y) >= 1 then
				level = false
			end
		end
		flatAhead[i] = straight and level and acc >= RACE_LOOKAHEAD_STRAIGHT - 0.01
	end
	local joint = TrackBuilder.EndCFrame(entries[1].Layout, entries[1].Origin).Position
	local startCF = entries[1].Model.Start.CFrame + Vector3.new(0, Runner.LIFT, 0)
	local padPositions = {}
	for _, m in models do
		local pad = m:FindFirstChild("WinPad", true)
		if pad and pad:IsA("BasePart") then
			table.insert(padPositions, pad.Position)
		end
	end

	-- One run along the route as character `charId`. Always cleans up its runner and player.
	-- The road centre line of the whole chain (world space) and its curvature, to measure the lane position.
	local centre, centreCurv = {}, {}
	for i, entry in entries do
		local lw = entry.Layout.Waypoints
		for k = (i == 1 and 1 or 2), #lw do
			table.insert(centre, entry.Origin:PointToWorldSpace(lw[k]))
			table.insert(centreCurv, entry.Layout.Curvature[k])
		end
	end
	-- path length from the first waypoint to each waypoint (bounds the race resync window)
	local wpArc = { 0 }
	for i = 2, n do
		wpArc[i] = wpArc[i - 1] + (wps[i] - wps[i - 1]).Magnitude
	end
	-- first route waypoint at or after the joint between the two tracks (splits the deviation per track)
	local splitIdx = 1
	do
		local best = math.huge
		for i = 1, n do
			local d = (wps[i] - joint).Magnitude
			if d < best then
				best, splitIdx = d, i
			end
		end
	end

	local function runRoute(charId, seconds, untilFinished)
		local runner = Runner.new()
		runner.Name = "ServerTestRaceRunner"
		runner:PivotTo(startCF)
		runner.Parent = Workspace
		local player = Instance.new("Folder")
		player.Name = "ServerTestRacePlayer"
		player.Parent = Workspace
		local st = {
			ok = false,
			flips = 0,
			maxStuck = 0,
			maxSpeed = 0,
			maxTarget = 0,
			minForwardAlignment = 1,
			maxYawPerStud = 0,
			maxYawStep = 0,
			yawN = 0,
			targetSum = 0,
			targetN = 0,
			flatSum = 0,
			flatTargetSum = 0,
			flatN = 0,
			jointMin = math.huge,
			speedAt8 = nil,
			dist = 0,
			minPadDist = math.huge,
			minUpOwn = 1,
			dev = 0,
			dev1 = 0,
			dev2 = 0,
			devN = 0,
			dev1N = 0,
			dev2N = 0,
			laneSum = 0,
			laneN = 0,
			minSigned = math.huge,
			maxSigned = -math.huge,
		}
		local okSetup, equipped = pcall(function()
			Money.Setup(player)
			PlayerData.Setup(player)
			Gacha.Setup(player)
			if charId ~= Catalog.STARTER_ID then
				Gacha.Grant(player, charId)
			end
			return Gacha.Equip(player, charId)
		end)
		if not okSetup or equipped ~= true then
			st.err = "could not equip " .. tostring(charId)
			runner:Destroy()
			player:Destroy()
			return st
		end
		local okRun, run = pcall(RaceService.NewRun, runner, route, player, nil)
		if not okRun or type(run) ~= "table" then
			st.err = tostring(run)
			runner:Destroy()
			player:Destroy()
			return st
		end
		st.ok = true
		st.initialTarget = run.TargetSpeed
		local root = runner.PrimaryPart
		st.autoRace = runner:GetAttribute("AutoRace") == true
		-- the anchored rig is the server's authoritative pose (spec section 2): anchored from the start of the run
		st.serverOwned = Runner.anchored(runner)
		local idx, stuck, flippedFor, wasFlipped = 1, 0, 0, false
		local cIdx = 1
		-- the rig's feet (bounding-box bottom) run on the road, as the car chassis did at ride height
		local function feetOf()
			local cf, size = runner:GetBoundingBox()
			return cf.Position - cf.UpVector * (size.Y / 2)
		end
		local lastPos = feetOf() -- after NewRun placed the rig: the start placement is not a speed spike
		local meter = Runner.meter(lastPos, false)
		local prevPos, prevLook = nil, nil
		st.elapsed = frames(seconds, function(t, dt)
			local pos = feetOf()
			-- the rig is anchored: its speed is the distance it moved (no AssemblyLinearVelocity)
			local speed, step = meter(pos, dt)
			local bestD = math.huge
			for i = idx, math.min(idx + 25, n) do
				local d = (wps[i] - pos).Magnitude
				if d < bestD then
					bestD, idx = d, i
				end
			end
			-- The 25-waypoint window (~300 studs) loses the runner when one frame covers more (a cruise near
			-- MAX_CRUISE with a 0.5 s frame hitch moves ~400 studs): resync forward, so route checks measure the runner
			-- and not a stale index (owner 2026-10-27 cap, physics-tester diagnosis). The window is bounded by how far
			-- the runner can have run this frame (2 x the larger of its moved distance, speed and target speed x dt,
			-- plus RACE_CENTRE_RESYNC), so an off-route runner is never matched to a far-away later part of the route.
			if bestD > RACE_CENTRE_RESYNC then
				local moved = lastPos and (pos - lastPos).Magnitude or 0
				local tgt = type(run.TargetSpeed) == "number" and run.TargetSpeed or 0
				local reach = wpArc[idx] + 2 * math.max(moved, speed * dt, tgt * dt) + RACE_CENTRE_RESYNC
				for i = idx, n do
					if wpArc[i] > reach then
						break
					end
					local d = (wps[i] - pos).Magnitude
					if d < bestD then
						bestD, idx = d, i
					end
				end
			end
			lastPos = pos
			local target = type(run.TargetSpeed) == "number" and run.TargetSpeed or 0
			st.maxSpeed = math.max(st.maxSpeed, speed)
			st.maxTarget = math.max(st.maxTarget, target)
			st.targetSum += target
			st.targetN += 1
			st.dist += step
			if t >= 8 and st.speedAt8 == nil then
				st.speedAt8 = speed
				st.distAt8 = st.dist
			end
			for _, pp in padPositions do
				local d = Vector3.new(pos.X - pp.X, 0, pos.Z - pp.Z).Magnitude
				st.minPadDist = math.min(st.minPadDist, d)
			end
			if t > 3 then
				if flatAhead[idx] then
					st.flatSum += speed
					st.flatTargetSum += target
					st.flatN += 1
				end
				if (pos - joint).Magnitude <= 40 then
					st.jointMin = math.min(st.jointMin, speed)
				end
				if speed < 1 and idx > 1 then
					stuck += dt
					st.maxStuck = math.max(st.maxStuck, stuck)
				else
					stuck = 0
				end
			end
			local upY = root.CFrame.UpVector.Y
			st.minUpOwn = math.min(st.minUpOwn, upY) -- spec section 2: upright everywhere, loops included
			-- signed lateral position against the ROAD centre line: positive = right of centre. Tracked every
			-- frame from t = 0 like idx, so the window keeps up at any speed (near MAX_CRUISE the runner is past Track 1
			-- by t = 3); if the window still loses the runner (a frame hitch), resync with a full search.
			local cD, ci, q, dir =
				nearestOnPolyline(centre, pos, math.max(cIdx - 3, 1), math.min(cIdx + 25, #centre - 1))
			if cD > RACE_CENTRE_RESYNC then
				cD, ci, q, dir = nearestOnPolyline(centre, pos, 1, #centre - 1)
			end
			cIdx = ci
			-- Route samples start after 3 s OR 30 studs of travel (about 1 s for the starter): the run is at cruise at
			-- once, and near MAX_CRUISE the whole chain takes under 3 s, so a time-only gate would measure nothing.
			-- Like RaceService, stop sampling once the run is finished: past the last finish there is no route.
			if (t > 3 or st.dist >= 30) and not run.Finished then
				-- how far the runner is from the route (to the nearest SEGMENT, not just the nearest waypoint)
				local dist, seg = nearestOnPolyline(wps, pos, math.max(idx - 3, 1), math.min(idx + 3, n - 1))
				st.dev = math.max(st.dev, dist)
				st.devN += 1
				if seg < splitIdx then
					st.dev1 = math.max(st.dev1, dist)
					st.dev1N += 1
				else
					st.dev2 = math.max(st.dev2, dist)
					st.dev2N += 1
				end
				local look = flatV(root.CFrame.LookVector)
				local tangent = flatV(dir)
				if look.Magnitude > 1e-6 and tangent.Magnitude > 1e-6 then
					st.minForwardAlignment = math.min(st.minForwardAlignment, look.Unit:Dot(tangent.Unit))
				end
				-- heading change per stud travelled since the previous frame (a teleport starts a new sample)
				if look.Magnitude > 1e-6 then
					local ds = prevPos and (pos - prevPos).Magnitude or math.huge
					if ds <= 30 then
						local yawStep =
							math.abs(math.deg(math.atan2(prevLook:Cross(look.Unit).Y, prevLook:Dot(look.Unit))))
						st.maxYawStep = math.max(st.maxYawStep, yawStep)
						if ds > 0.25 then
							st.maxYawPerStud = math.max(st.maxYawPerStud, yawStep / ds)
							st.yawN += 1
						end
					end
					prevPos, prevLook = pos, look.Unit
				end
				local f = flatV(dir)
				if f.Magnitude > 1e-6 then
					local signed = flatV(pos - q):Dot(f.Unit:Cross(Vector3.yAxis))
					st.minSigned = math.min(st.minSigned, signed)
					st.maxSigned = math.max(st.maxSigned, signed)
					local straight = true
					for k = math.max(ci - 2, 1), math.min(ci + 4, #centre) do
						if centreCurv[k] ~= 0 then
							straight = false
						end
					end
					if straight then
						st.laneSum += signed
						st.laneN += 1
					end
				end
			end
			if upY < T.MinUpY then
				flippedFor += dt
				if not wasFlipped and flippedFor > 1 then
					st.flips += 1
					wasFlipped = true
				end
			else
				flippedFor, wasFlipped = 0, false
			end
			if untilFinished and run.Finished == true then
				return "stop"
			end
		end)
		if untilFinished then
			frames(1) -- linger by the last pad: the cooldown must stop a second payout
		end
		st.finished = run.Finished == true
		st.runMinUpY = run.MinUpY
		st.runMaxDev = run.MaxPathDeviation
		st.serverOwned = st.serverOwned and Runner.anchored(runner)
		st.rigWhole = runner:FindFirstChild("Head", true) ~= nil and runner:FindFirstChild("Torso", true) ~= nil
		st.payouts = run.Payouts
		st.paidTotal = run.PaidTotal
		st.offTrack = run.OffTrackSeconds
		st.targetSpeed = run.TargetSpeed
		local money = player:FindFirstChild("leaderstats") and player.leaderstats:FindFirstChild("Money")
		st.balance = money and money.Value or -1
		st.unbanked = run.Unbanked
		st.unbankedAttr = player:GetAttribute("Unbanked")
		pcall(function()
			run:Destroy()
		end)
		st.balanceAfterDestroy = money and money.Value or -1
		runner:Destroy()
		player:Destroy()
		return st
	end

	local timeout = totalLen / (0.5 * targetHalf) + 40
	local fast = runRoute(FAST_ID, timeout, true)
	check(checks, "run_started", fast.ok and 1 or 0, 1, fast.ok)
	if fast.ok then
		local want1, want2 = TrackBuilder.CashFor(1), TrackBuilder.CashFor(2)
		local meanTarget = fast.targetN > 0 and fast.targetSum / fast.targetN or targetHalf
		check(checks, "finished", fast.finished and 1 or 0, 1, fast.finished)
		check(checks, "flips", fast.flips, T.MaxFlips, fast.flips <= T.MaxFlips)
		checkStability(checks, "race", fast)
		local off = type(fast.offTrack) == "number" and fast.offTrack or math.huge
		check(checks, "off_track_seconds", off, T.MaxOffTrackSeconds, off <= T.MaxOffTrackSeconds)
		check(checks, "stuck_seconds", fast.maxStuck, 4, fast.maxStuck <= 4)
		check(
			checks,
			"run_initial_target",
			fast.initialTarget or -1,
			targetHalf,
			type(fast.initialTarget) == "number" and math.abs(fast.initialTarget - targetHalf) <= 0.01
		)
		local mean = fast.flatN > 0 and fast.flatSum / fast.flatN or 0
		local meanFlatTarget = fast.flatN > 0 and fast.flatTargetSum / fast.flatN or targetHalf
		check(
			checks,
			"speed_held",
			mean,
			meanFlatTarget,
			fast.flatN >= RACE_MIN_SAMPLES and math.abs(mean - meanFlatTarget) <= 0.1 * meanFlatTarget
		)
		check(checks, "speed_held_samples", fast.flatN, RACE_MIN_SAMPLES, fast.flatN >= RACE_MIN_SAMPLES)
		check(checks, "max_speed_cap", fast.maxSpeed, fast.maxTarget * 1.15, fast.maxSpeed <= fast.maxTarget * 1.15)
		check(
			checks,
			"paid_once_per_pad",
			fast.payouts or -1,
			2,
			fast.payouts == 2 and fast.balance == want1 + want2 and fast.paidTotal == want1 + want2
		)
		-- SPAWN_AND_ROLLS_SPEC section 3: banking is NPC mode only; a run without NPC pays pads directly, so it
		-- never banks and its Destroy has nothing left to pay
		local noBank = fast.unbanked == nil and fast.unbankedAttr == nil -- no run bank (owner 2026-11-10)
		check(checks, "race_no_bank_without_npc", type(fast.unbanked) == "number" and fast.unbanked or 0, 0, noBank)
		check(
			checks,
			"race_destroy_pays_nothing_more",
			fast.balanceAfterDestroy - fast.balance,
			0,
			fast.balanceAfterDestroy == fast.balance
		)
		local jm = fast.jointMin == math.huge and -1 or fast.jointMin
		check(
			checks,
			"joint_ok",
			jm,
			0.5 * meanTarget,
			fast.jointMin ~= math.huge and fast.jointMin >= 0.5 * meanTarget
		)
		check(checks, "autorace_attr", fast.autoRace and 1 or 0, 1, fast.autoRace)
		-- The runner rig stays whole through the run (VehicleSeat retired, docs/WORLD_REDESIGN_SPEC.md section 1),
		-- and the server owns its pose: every part of the rig stays Anchored (spec section 2)
		check(checks, "runner_rig_whole", fast.rigWhole and 1 or 0, 1, fast.rigWhole == true)
		check(checks, "server_owned_anchored", fast.serverOwned and 1 or 0, 1, fast.serverOwned == true)

		-- The pad is beside the racing line: the money comes from passing it, the runner never runs over it.
		local mp = fast.minPadDist == math.huge and -1 or fast.minPadDist
		check(checks, "runner_never_on_pad", mp, 12, #padPositions == 2 and fast.minPadDist > 12)

		-- retired: Speed stat gain / commit / target-follows-stat checks (no Speed stat, design doc 4.13, owner 2026-11-01)
		check(
			checks,
			"cruise_fixed_through_run",
			fast.targetSpeed or -1,
			targetHalf,
			type(fast.targetSpeed) == "number" and math.abs(fast.targetSpeed - targetHalf) <= 0.01
		)
	end

	-- User: the runner also stays on the road, upright and in its lane at a top-rarity cruise (near MAX_CRUISE).
	if fast.ok then
		local targetMax = cruiseOf(MAX_ID)
		local maxRun = runRoute(MAX_ID, totalLen / (0.5 * targetMax) + 40, true)
		check(checks, "max_speed_run_started", maxRun.ok and 1 or 0, 1, maxRun.ok)
		if maxRun.ok then
			check(
				checks,
				"max_speed_target",
				maxRun.initialTarget or -1,
				targetMax,
				type(maxRun.initialTarget) == "number" and maxRun.initialTarget >= 0.98 * targetMax
			)
			check(checks, "max_speed_finished", maxRun.finished and 1 or 0, 1, maxRun.finished)
			check(checks, "max_speed_flips", maxRun.flips, T.MaxFlips, maxRun.flips <= T.MaxFlips)
			local off = type(maxRun.offTrack) == "number" and maxRun.offTrack or math.huge
			check(checks, "max_speed_off_track_seconds", off, T.MaxOffTrackSeconds, off <= T.MaxOffTrackSeconds)
			checkStability(checks, "max_speed", maxRun)
		end
	end

	-- Fresh player (the Common starter) for 8 s: slower than the Epic run at 8 s (cruise by rarity, design doc 4.13).
	local slow = runRoute(SLOW_ID, 8, false)
	check(checks, "slow_run_started", slow.ok and 1 or 0, 1, slow.ok)
	if slow.ok then
		local wantSlow = cruiseOf(SLOW_ID)
		check(
			checks,
			"slow_run_initial_target",
			slow.initialTarget or -1,
			wantSlow,
			type(slow.initialTarget) == "number" and slow.initialTarget == wantSlow
		)
		local s0, sH = slow.speedAt8 or math.huge, fast.speedAt8 or -1
		check(
			checks,
			"rarity_scales_speed_at_8s",
			s0,
			sH,
			fast.ok and slow.speedAt8 ~= nil and fast.speedAt8 ~= nil and s0 < sH
		)
		-- retired: fresh-player gain, flat gain rate and huge-multi commit checks (no Speed gain, design doc 4.13)
	end

	cleanup()
	return result("race", checks, {
		target = round(targetHalf),
		routeLength = round(totalLen),
		elapsed = fast.elapsed and round(fast.elapsed) or -1,
		maxYawStepDeg = fast.maxYawStep and round(fast.maxYawStep) or -1,
		maxYawPerStud = fast.maxYawPerStud and round(fast.maxYawPerStud) or -1,
		meanFlatSpeed = fast.flatN and fast.flatN > 0 and round(fast.flatSum / fast.flatN) or -1,
	})
end

-- Auto race toggle (the "Stop Auto" / "Auto Race" button). BRIEF (user): "Implement a button that says 'Stop Auto'
-- on the top center of the screen. This should stop the car auto pilot and return the user back in its avatar state
-- outside of the track, able to walk around. The button while in avatar state is replaced with 'Auto Race' button
-- that resumes auto race. User should keep speed stat that was gained during auto racing. Confirm UI is flush with
-- game logic and car doesn't bug when swapping in and out of auto racing. Money stat is displayed under speed stat
-- on the left."
-- A fake player (Folder) with a fake R6 character is attached by RunnerService to a real runner on the LIVE chain
-- (Workspace.Track, RaceService's route), stopped, resumed, toggled rapidly and fed bad input.
local AUTO_BESIDE_START = 150 -- studs (horizontal) from Track 1's Start: "beside the start of Track 1"
local AUTO_SPAWN_MAX_HEIGHT = 8 -- studs the walk spawn may be above the ground under it ("a few studs")
local AUTO_SPAWN_MATCH = 4 -- studs (horizontal) the avatar may be from WalkSpawnCFrame after the stop
-- design doc 4.43 (941c65f): the walk spawn stands on the terrace top step, SpawnArea.SPAWN_TOP (3.4), not the floor
local AUTO_FLOOR_TOP = (sharedModule("SpawnArea") or {}).SPAWN_TOP or 3.4
local AUTO_START_RADIUS = 25 -- studs: a resumed runner spawns at the Track 1 start
local AUTO_WALK_SPEED = 16 -- StarterPlayer defaults
-- SPAWN_AND_ROLLS_SPEC section 2, "Start is an event" (owner, 2026-10-01: a fast Stop then Auto Race made the car
-- path from the spawn area instead of starting at the start line)
local AUTO_SEAT_TIMEOUT = 3 -- s a start may take (was the IVS seat timeout; the runner has no seat)
local AUTO_SPAWN_KEEP_OUT = 60 -- studs (horizontal): a fresh run's runner never comes this close to the walk spawn
local AUTO_EVENT_WATCH = 1 -- seconds of a fresh run watched for drifting towards the spawn area
local AUTO_RAPID_CYCLES = 4 -- Stop -> Auto Race cycles with no wait between them
-- The whole spawn floor, local (x, z) of Track 1's flattened Start. Owner brief 2026-10-06 grew it from
-- (24, -100)..(184, 44) for the plots (removed since, design doc 4.43): a fresh run's runner must never be over ANY of
-- it, so the check uses the full floor.
local AUTO_AREA_MIN = Vector2.new(24, -188)
local AUTO_AREA_MAX = Vector2.new(252, 44)
local AUTO_JUMP_HEIGHT = 7.2

local function hdist(a, b)
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- Horizontal distance from p to the polyline pts.
local function hPolyDist(pts, p)
	if #pts == 1 then
		return hdist(pts[1], p)
	end
	local q = Vector2.new(p.X, p.Z)
	local best = math.huge
	for i = 1, #pts - 1 do
		local a = Vector2.new(pts[i].X, pts[i].Z)
		local ab = Vector2.new(pts[i + 1].X, pts[i + 1].Z) - a
		local len2 = ab:Dot(ab)
		local t = len2 > 1e-9 and math.clamp((q - a):Dot(ab) / len2, 0, 1) or 0
		best = math.min(best, (q - (a + ab * t)).Magnitude)
	end
	return best
end

-- Hidden-avatar collision: a part of an auto-racing (hidden) character must never collide with other players'
-- runners nor with the world: it is CanCollide == false, or in a collision group that collides with neither "Runners"
-- nor "Default" (a seated Humanoid keeps re-enabling torso CanCollide, so the group is what has to hold).
local AVATAR_REENABLE_PARTS = { "Torso", "UpperTorso", "LowerTorso", "Head", "HumanoidRootPart" }
local function groupCollidesWithRunnersOrWorld(group)
	local PhysicsService = game:GetService("PhysicsService")
	for _, other in { "Runners", "Default" } do
		local ok, collides = pcall(function()
			return PhysicsService:CollisionGroupsAreCollidable(group, other)
		end)
		if not ok or collides ~= false then
			return true
		end
	end
	return false
end
local function avatarRunnerCollidingParts(character)
	local n, names = 0, {}
	if character then
		for _, d in character:GetDescendants() do
			if d:IsA("BasePart") and d.CanCollide and groupCollidesWithRunnersOrWorld(d.CollisionGroup) then
				n += 1
				table.insert(names, d.Name)
			end
		end
	end
	return n, table.concat(names, ",")
end
-- What a seated Humanoid does over time: switches the torso parts' collision back on.
local function reenableAvatarCollision(character)
	for _, name in AVATAR_REENABLE_PARTS do
		local part = character and character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.CanCollide = true
		end
	end
end
-- Every real player who is auto-racing right now: parts of their characters that would hit other runners.
local function realRacersCollidingParts()
	local n = 0
	for _, plr in game:GetService("Players"):GetPlayers() do
		if plr:GetAttribute("AutoRacing") == true and plr.Character then
			n += avatarRunnerCollidingParts(plr.Character)
		end
	end
	return n
end

-- A minimal R6 avatar: HumanoidRootPart (invisible), Torso, Head with a face decal, two legs, Motor6D joints,
-- plus R15-style UpperTorso/LowerTorso so the hidden-avatar collision checks cover R15 parts too.
local function newFakeCharacter(cf)
	local model = Instance.new("Model")
	model.Name = "ServerTestAutoCharacter"
	local function part(name, size, offset, transparency, collide)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf * CFrame.new(offset)
		p.Transparency = transparency
		p.CanCollide = collide
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local root = part("HumanoidRootPart", Vector3.new(2, 2, 1), Vector3.zero, 1, false)
	local torso = part("Torso", Vector3.new(2, 2, 1), Vector3.zero, 0, true)
	local head = part("Head", Vector3.new(2, 1, 1), Vector3.new(0, 1.5, 0), 0, true)
	local leftLeg = part("Left Leg", Vector3.new(1, 2, 1), Vector3.new(-0.5, -2, 0), 0, false)
	local rightLeg = part("Right Leg", Vector3.new(1, 2, 1), Vector3.new(0.5, -2, 0), 0, false)
	local upperTorso = part("UpperTorso", Vector3.new(2, 1, 1), Vector3.new(0, 0.5, 0), 0, true)
	local lowerTorso = part("LowerTorso", Vector3.new(2, 0.4, 1), Vector3.new(0, -0.8, 0), 0, true)
	local face = Instance.new("Decal")
	face.Name = "face"
	face.Face = Enum.NormalId.Front
	face.Texture = "rbxasset://textures/face.png"
	face.Parent = head
	local function motor(name, p0, p1, c0, c1)
		local m = Instance.new("Motor6D")
		m.Name = name
		m.Part0 = p0
		m.Part1 = p1
		m.C0 = c0
		m.C1 = c1
		m.Parent = p0
	end
	motor("RootJoint", root, torso, CFrame.new(), CFrame.new())
	motor("Neck", torso, head, CFrame.new(0, 1, 0), CFrame.new(0, -0.5, 0))
	motor("Left Hip", torso, leftLeg, CFrame.new(-1, -1, 0), CFrame.new(-0.5, 1, 0))
	motor("Right Hip", torso, rightLeg, CFrame.new(1, -1, 0), CFrame.new(0.5, 1, 0))
	motor("Waist", torso, upperTorso, CFrame.new(0, 0.5, 0), CFrame.new())
	motor("Root", torso, lowerTorso, CFrame.new(0, -0.8, 0), CFrame.new())
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R6
	humanoid.Parent = model
	model.PrimaryPart = root
	model.Parent = Workspace
	return model, humanoid, root, head, face
end

-- Test isolation: keeps every REAL player's character (Players:GetPlayers(); the fake players are Folders) out of
-- the way while a scenario puts its fake avatars at the walk spawn. Any real, not racing character within `radius`
-- studs (horizontal) of `center` is anchored and parked SPAWN_CLEAR_LIFT studs above it, now and on every frame
-- until released (a respawn lands on the SpawnLocation right there). The returned release() restores each
-- character's exact pivot and HumanoidRootPart.Anchored; it is idempotent, so call it from the cleanup path too.
local SPAWN_CLEAR_RADIUS = 20 -- studs (horizontal) around the walk spawn kept free of real characters
local SPAWN_CLEAR_LIFT = 80 -- studs above the walk spawn where real characters wait (anchored)
local function clearSpawnOfRealPlayers(center, radius)
	radius = radius or SPAWN_CLEAR_RADIUS
	local moved = {} -- [character] = { Pivot, Root, Anchored }
	local function sweep()
		for _, plr in game:GetService("Players"):GetPlayers() do
			local char = plr.Character
			if char and char.Parent and not moved[char] then
				-- a racing player's hidden avatar goes with the runner (no seat since the car body was scrapped)
				local seated = plr:GetAttribute("AutoRacing") == true
				local okPivot, pivot = pcall(char.GetPivot, char)
				if not seated and okPivot and hdist(pivot.Position, center) <= radius then
					local rootPart = char:FindFirstChild("HumanoidRootPart")
					moved[char] = {
						Pivot = pivot,
						Root = rootPart,
						Anchored = rootPart and rootPart:IsA("BasePart") and rootPart.Anchored or false,
					}
					pcall(function()
						if rootPart and rootPart:IsA("BasePart") then
							rootPart.Anchored = true
						end
						char:PivotTo(CFrame.new(center + Vector3.new(0, SPAWN_CLEAR_LIFT, 0)))
					end)
				end
			end
		end
	end
	sweep()
	local conn = RunService.Heartbeat:Connect(sweep)
	local released = false
	return function()
		if released then
			return
		end
		released = true
		conn:Disconnect()
		for char, saved in moved do
			if char.Parent then
				pcall(function()
					char:PivotTo(saved.Pivot)
					if saved.Root and saved.Root.Parent then
						saved.Root.Anchored = saved.Anchored
					end
				end)
			end
		end
	end
end

function Scenarios.auto_toggle()
	local checks = {}
	local metrics = {}
	local RunnerService = serverModule("RunnerService")
	local RaceService = serverModule("RaceService")
	local PlayerData = serverModule("PlayerData")
	local Money = serverModule("MoneyService")
	local RaceConfig = sharedModule("RaceConfig")
	local AutoCatalog = sharedModule("CharacterCatalog")
	local R = PhysicsTargets.race
	local L = PhysicsTargets.lap
	local apiOk = RunnerService ~= nil
		and RaceService ~= nil
		and PlayerData ~= nil
		and Money ~= nil
		and RaceConfig ~= nil
		and R ~= nil
		and L ~= nil
		and type(L.MinUpYStrict) == "number"
		and type(R.MaxPathDeviation) == "number"
		and type(RunnerService.Attach) == "function"
		and type(RunnerService.SetAutoRace) == "function"
		and type(RunnerService.IsAutoRacing) == "function"
		and type(RunnerService.GetRunner) == "function"
		and type(RunnerService.GetRun) == "function"
		and type(RunnerService.WalkSpawnCFrame) == "function"
		and type(RaceService.NewRun) == "function"
		and type(PlayerData.Setup) == "function"
		and type(RaceConfig.Cruise) == "function"
		and AutoCatalog ~= nil
	check(checks, "auto_api_exists", apiOk and 1 or 0, 1, apiOk)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local remote = remotes and remotes:FindFirstChild("SetAutoRace")
	local remoteOk = remote ~= nil and remote:IsA("RemoteEvent")
	check(checks, "auto_remote_is_remote_event", remoteOk and 1 or 0, 1, remoteOk)
	local cooldown = RunnerService and RunnerService.TOGGLE_COOLDOWN
	local cooldownOk = type(cooldown) == "number" and cooldown > 0 and cooldown <= 1
	check(checks, "auto_toggle_cooldown_range", cooldownOk and cooldown or -1, 1, cooldownOk)
	local sps = game:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
	local clientFolder = sps and sps:FindFirstChild("Client")
	local buttonScript = clientFolder and clientFolder:FindFirstChild("AutoRaceButton")
	local buttonOk = buttonScript ~= nil and buttonScript:IsA("LocalScript")
	check(checks, "auto_button_script_exists", buttonOk and 1 or 0, 1, buttonOk)

	-- The live chain's road centre lines, rebuilt the way Main builds it (TRACK_LIFT above the baseplate,
	-- each track at the previous one's EndCFrame). Checked against Track 1's Start part in Workspace.Track.
	local trackFolder = Workspace:FindFirstChild("Track")
	local specs = type(TrackRegistry.Chain) == "function" and TrackRegistry.Chain() or {}
	local roads = {}
	local chainOrigin = CFrame.new(-118, TrackBuilder.TRACK_LIFT or 0, 80) -- Track 1 start (owner 2026-10-30)
	for _, spec in specs do
		local okLayout, layout = pcall(TrackBuilder.Layout, spec)
		if okLayout then
			local pts = {}
			for i, p in layout.Waypoints do
				pts[i] = chainOrigin:PointToWorldSpace(p)
			end
			table.insert(roads, { Points = pts, Width = layout.Width })
			chainOrigin = TrackBuilder.EndCFrame(layout, chainOrigin)
		end
	end
	local track1 = trackFolder and specs[1] and trackFolder:FindFirstChild(specs[1].Name)
	local startPart = track1 and track1:FindFirstChild("Start", true)
	local chainOk = startPart ~= nil
		and #roads >= 1
		and #roads == #specs
		and hdist(startPart.Position, roads[1].Points[1]) <= 5
	check(checks, "auto_live_chain_present", chainOk and 1 or 0, 1, chainOk)
	if not (apiOk and chainOk) then
		return result("auto_toggle", checks, metrics)
	end
	local startPos = startPart.Position
	local strict = L.MinUpYStrict
	local maxDev = R.MaxPathDeviation

	local function call(fn, ...)
		local ok, r = pcall(fn, ...)
		if ok then
			return r
		end
		return nil
	end

	-- Every runner model (Runner.isRunner: a Model with an Owner attribute and a Torso). Runners present before the
	-- scenario (the real player's) are ignored; any runner that appears during it belongs to the fake player.
	local function runnerModels()
		local list = {}
		for _, d in Workspace:GetDescendants() do
			if Runner.isRunner(d) then
				table.insert(list, d)
			end
		end
		return list
	end
	local baseline = {}
	for _, m in runnerModels() do
		baseline[m] = true
	end
	local function ourRunners()
		local list = {}
		for _, m in runnerModels() do
			if not baseline[m] then
				table.insert(list, m)
			end
		end
		return list
	end

	local player = Instance.new("Folder")
	player.Name = "ServerTestAutoPlayer"
	player.Parent = Workspace
	local okSetup = pcall(function()
		Money.Setup(player)
		PlayerData.Setup(player)
	end)
	-- retired: every "stat kept / grew / frozen" check (no Speed stat, design doc 4.13, owner 2026-11-01)

	-- Every run RaceService starts for this player (restored in cleanup)
	local runs = {}
	local seatlessPlayer = nil -- the second fake player (join / respawn on foot)
	local seatlessRuns = {}
	local origNewRun = RaceService.NewRun
	RaceService.NewRun = function(runner, route, p, options)
		local run = origNewRun(runner, route, p, options)
		if p == player and type(run) == "table" then
			table.insert(runs, run)
		elseif p ~= nil and p == seatlessPlayer and type(run) == "table" then
			table.insert(seatlessRuns, run)
		end
		return run
	end
	local function activeRuns()
		local seen, n = {}, 0
		local current = call(RunnerService.GetRun, player)
		local all = table.clone(runs)
		if type(current) == "table" then
			table.insert(all, current)
		end
		for _, r in all do
			if not seen[r] then
				seen[r] = true
				if r.Connection ~= nil then
					n += 1
				end
			end
		end
		return n
	end

	local okWalk, walkCF = pcall(RunnerService.WalkSpawnCFrame)
	local walkOk = okWalk and typeof(walkCF) == "CFrame"
	check(checks, "walk_spawn_is_cframe", walkOk and 1 or 0, 1, walkOk)
	if not walkOk then
		walkCF = CFrame.new(startPos + Vector3.new(0, 3, 0))
	end
	-- Isolation: the fake avatar is sent to the walk spawn by every Stop below (and the seatless avatars stand
	-- there), so the real Studio player is kept off it for the whole scenario (released in the cleanup path)
	local releaseSpawn = clearSpawnOfRealPlayers(walkCF.Position)
	local character, humanoid, root, head, face = newFakeCharacter(CFrame.new(walkCF.Position + Vector3.new(0, 3, 0)))
	local before = {}
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			before[d] = {
				Transparency = d.Transparency,
				CanCollide = d.CanCollide,
				Massless = d.Massless,
				CollisionGroup = d.CollisionGroup,
			}
		end
	end

	local function isRacing()
		return call(RunnerService.IsAutoRacing, player) == true
	end
	local function attr()
		return player:GetAttribute("AutoRacing")
	end
	-- No seat since the car body was scrapped (docs/WORLD_REDESIGN_SPEC.md section 2): racing keeps the hidden
	-- avatar's Humanoid alive for camera and respawn while its runner is in the world
	local function seatedIn(runner)
		return runner ~= nil and runner.Parent ~= nil and Runner.humanoidKept(character, humanoid, runner)
	end
	-- One runner for this player, GetRunner returns it, it is AutoRace, the Humanoid is kept, one active run on it
	local function checkRacingState(pre, oldRunner, oldRun)
		local runners = ourRunners()
		local runner = call(RunnerService.GetRunner, player)
		local run = call(RunnerService.GetRun, player)
		local stateOk = isRacing() and attr() == true
		check(checks, pre .. "_is_auto_racing", stateOk and 1 or 0, 1, stateOk)
		check(checks, pre .. "_one_runner", #runners, 1, #runners == 1)
		local runnerOk = runner ~= nil and runner == runners[1] and runner.Parent ~= nil and runner ~= oldRunner
		check(checks, pre .. "_get_runner_matches", runnerOk and 1 or 0, 1, runnerOk)
		local autoOk = runner ~= nil and runner:GetAttribute("AutoRace") == true
		check(checks, pre .. "_runner_auto_race", autoOk and 1 or 0, 1, autoOk)
		check(checks, pre .. "_humanoid_kept", seatedIn(runner) and 1 or 0, 1, seatedIn(runner))
		local hiddenOk = head.Transparency == 1 and face.Transparency == 1
		check(checks, pre .. "_avatar_hidden", hiddenOk and 1 or 0, 1, hiddenOk)
		local bad, badNames = avatarRunnerCollidingParts(character)
		check(checks, pre .. "_avatar_no_collide_with_runners", bad, 0, bad == 0)
		if bad > 0 then
			metrics[pre .. "_avatar_colliding_parts"] = badNames
		end
		local runOk = type(run) == "table" and run.Connection ~= nil and run.Runner == runner and run ~= oldRun
		check(checks, pre .. "_run_active", runOk and 1 or 0, 1, runOk)
		local ev = player:GetAttribute("RaceEvent")
		check(checks, pre .. "_race_event_racing", ev == "Racing" and 1 or 0, 1, ev == "Racing")
		-- the runner is anchored and moved by RaceService (spec section 2)
		local anchored = Runner.anchored(runner)
		check(checks, pre .. "_rig_anchored", anchored and 1 or 0, 1, anchored)
		local looseParts = Runner.oneAssemblyBad(runner)
		check(checks, pre .. "_rig_one_assembly", looseParts, 0, looseParts == 0)
		-- NPC spec: a real player's run races Track 1's NPC from the start (RaceService.Attach passes Npc = true)
		local raceTrack = type(run) == "table" and run.RaceTrack or nil
		local npcOn = raceTrack == 1 and type(run.Results) == "table"
		check(checks, pre .. "_npc_race_on", type(raceTrack) == "number" and raceTrack or -1, 1, npcOn)
		local n = activeRuns()
		check(checks, pre .. "_one_active_run", n, 1, n == 1)
		return runner, run
	end
	-- Drives `seconds` and checks the runner stayed upright, on the path and kept running
	local function checkDrive(pre, runner, run, seconds)
		local runnerRoot = runner and runner.PrimaryPart
		if not runnerRoot or type(run) ~= "table" then
			check(checks, pre .. "_drive_possible", 0, 1, false)
			return
		end
		local minUp, peak = 1, 0
		local idx0 = run.Driver and run.Driver.Index or 0
		reenableAvatarCollision(character)
		local meter = Runner.meter(runnerRoot.Position, true) -- anchored rig: speed from distance moved
		frames(seconds, function(_, dt)
			if runnerRoot.Parent then
				minUp = math.min(minUp, runnerRoot.CFrame.UpVector.Y)
				peak = math.max(peak, (meter(runnerRoot.Position, dt)))
			end
		end)
		check(checks, pre .. "_never_tilted", minUp, strict, minUp >= strict)
		local runUp = type(run.MinUpY) == "number" and run.MinUpY or -1
		check(checks, pre .. "_run_never_tilted", runUp, strict, runUp >= strict)
		local dev = type(run.MaxPathDeviation) == "number" and run.MaxPathDeviation or math.huge
		check(checks, pre .. "_sticks_to_path", dev == math.huge and -1 or dev, maxDev, dev <= maxDev)
		local target = RaceConfig.Cruise(AutoCatalog.Get(AutoCatalog.STARTER_ID)) -- the fake player runs the starter
		check(checks, pre .. "_keeps_driving", peak, 0.5 * target, peak >= 0.5 * target)
		local progressed = (run.Driver and run.Driver.Index or 0) - idx0
		check(checks, pre .. "_progresses", progressed, 5, progressed >= 5)
		check(checks, pre .. "_humanoid_kept_after_drive", seatedIn(runner) and 1 or 0, 1, seatedIn(runner))
		local bad, badNames = avatarRunnerCollidingParts(character)
		check(checks, pre .. "_avatar_no_collide_after_drive", bad, 0, bad == 0)
		if bad > 0 then
			metrics[pre .. "_avatar_colliding_after_drive"] = badNames
		end
		local realBad = realRacersCollidingParts()
		check(checks, pre .. "_real_racers_no_collide_with_runners", realBad, 0, realBad == 0)
	end

	local function body()
		check(checks, "auto_fake_player_setup", okSetup and 1 or 0, 1, okSetup)
		check(checks, "initial_not_racing", isRacing() and 0 or 1, 1, not isRacing())

		-- 1. Attach: a runner, the character hidden with its Humanoid kept, a run driving it
		local okAttach = pcall(RunnerService.Attach, player, character)
		check(checks, "attach_no_error", okAttach and 1 or 0, 1, okAttach)
		RunService.Heartbeat:Wait()
		local runner, run = checkRacingState("attach", nil, nil)

		-- 2. Driving
		reenableAvatarCollision(character)
		frames(3)
		local driveBad, driveBadNames = avatarRunnerCollidingParts(character)
		check(checks, "drive_avatar_no_collide_with_runners", driveBad, 0, driveBad == 0)
		if driveBad > 0 then
			metrics.drive_avatar_colliding_parts = driveBadNames
		end
		local realBad = realRacersCollidingParts()
		check(checks, "drive_real_racers_no_collide_with_runners", realBad, 0, realBad == 0)

		-- 3. Stop: back on foot beside Track 1, off every road, no runner, no run
		local okStop, stopRet = pcall(RunnerService.SetAutoRace, player, false)
		check(checks, "stop_returns_false", okStop and stopRet == false and 1 or 0, 1, okStop and stopRet == false)
		RunService.Heartbeat:Wait()
		local notRacing = not isRacing() and attr() == false
		check(checks, "stop_not_racing", notRacing and 1 or 0, 1, notRacing)
		local oldRunnerGone = runner ~= nil and runner.Parent == nil
		check(checks, "stop_runner_destroyed", oldRunnerGone and 1 or 0, 1, oldRunnerGone)
		local noRunner = call(RunnerService.GetRunner, player) == nil and #ourRunners() == 0
		check(checks, "stop_no_runner", #ourRunners(), 0, noRunner)
		local runStopped = type(run) == "table" and run.Connection == nil
		check(checks, "stop_run_stopped", runStopped and 1 or 0, 1, runStopped)
		check(checks, "stop_no_active_run", activeRuns(), 0, activeRuns() == 0)
		local evStop = player:GetAttribute("RaceEvent")
		check(checks, "stop_race_event_off", evStop == "Off" and 1 or 0, 1, evStop == "Off")

		local visOk, collideOk, massOk, groupOk = true, true, true, true
		for part, b in before do
			if part.CollisionGroup ~= b.CollisionGroup then
				groupOk = false
			end
			if part.Transparency ~= b.Transparency then
				visOk = false
			end
			if part.CanCollide ~= b.CanCollide then
				collideOk = false
			end
			if part.Massless ~= b.Massless then
				massOk = false
			end
		end
		check(checks, "stop_avatar_visible", visOk and 1 or 0, 1, visOk and head.Transparency == 0)
		check(checks, "stop_root_stays_hidden", root.Transparency, 1, root.Transparency == 1)
		check(checks, "stop_face_visible", face.Transparency, 0, face.Transparency == 0)
		check(checks, "stop_parts_collide_restored", collideOk and 1 or 0, 1, collideOk)
		check(checks, "stop_parts_massless_restored", massOk and 1 or 0, 1, massOk)
		check(checks, "stop_parts_group_restored", groupOk and 1 or 0, 1, groupOk)
		local unseated = humanoid.Sit == false and humanoid.SeatPart == nil
		check(checks, "stop_unseated", unseated and 1 or 0, 1, unseated)
		check(checks, "stop_walk_speed", humanoid.WalkSpeed, AUTO_WALK_SPEED, humanoid.WalkSpeed == AUTO_WALK_SPEED)
		local jh = humanoid.JumpHeight
		check(checks, "stop_jump_height", jh, AUTO_JUMP_HEIGHT, math.abs(jh - AUTO_JUMP_HEIGHT) <= 1e-3)
		local viewer = humanoid.DisplayDistanceType == Enum.HumanoidDisplayDistanceType.Viewer
		check(checks, "stop_name_display_viewer", viewer and 1 or 0, 1, viewer)
		local atSpawn = hdist(root.Position, walkCF.Position)
		check(checks, "stop_at_walk_spawn", atSpawn, AUTO_SPAWN_MATCH, atSpawn <= AUTO_SPAWN_MATCH)
		local ub = player:GetAttribute("Unbanked")
		check(checks, "stop_unbanked_zero", type(ub) == "number" and ub or 0, 0, ub == nil) -- no run bank (owner 2026-11-10)

		-- The walk spawn: off every road of the live chain (and its checkpoint aprons), beside Track 1's start,
		-- on the baseplate, a few studs above it
		local worst, worstNeed = math.huge, 0
		for _, road in roads do
			local need = road.Width / 2 + TrackBuilder.CHECKPOINT_APRON
			local d = hPolyDist(road.Points, walkCF.Position)
			if d - need < worst - worstNeed then
				worst, worstNeed = d, need
			end
		end
		check(checks, "walk_spawn_off_road", worst, worstNeed, worst > worstNeed)
		local beside = hdist(walkCF.Position, startPos)
		check(checks, "walk_spawn_beside_track1_start", beside, AUTO_BESIDE_START, beside <= AUTO_BESIDE_START)
		local exclude = { character }
		for _, m in runnerModels() do
			table.insert(exclude, m)
		end
		for _, p in game:GetService("Players"):GetPlayers() do
			if p.Character then
				table.insert(exclude, p.Character)
			end
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = exclude
		local hit = Workspace:Raycast(walkCF.Position + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), params)
		-- SPAWN_AND_ROLLS_SPEC section 1: the walk spawn is in the purple spawn area now, not on the baseplate
		local spawnArea = Workspace:FindFirstChild("SpawnArea")
		local onFloor = hit ~= nil
			and spawnArea ~= nil
			and hit.Instance:IsDescendantOf(spawnArea)
			and math.abs(hit.Position.Y - AUTO_FLOOR_TOP) <= 0.25
		check(checks, "walk_spawn_on_spawn_area_floor", hit and hit.Position.Y or -999, AUTO_FLOOR_TOP, onFloor)
		local height = hit and walkCF.Position.Y - hit.Position.Y or -1
		check(
			checks,
			"walk_spawn_height",
			height,
			AUTO_SPAWN_MAX_HEIGHT,
			hit ~= nil and height >= 0 and height <= AUTO_SPAWN_MAX_HEIGHT
		)

		-- 4. Walking for 2 s: no runner comes back, the avatar stands at the spawn
		frames(2)
		local stillNoRunner = #ourRunners() == 0 and call(RunnerService.GetRunner, player) == nil and activeRuns() == 0
		check(checks, "walk_still_no_runner", #ourRunners(), 0, stillNoRunner)
		local stillWalking = not isRacing() and attr() == false and humanoid.SeatPart == nil
		check(checks, "walk_still_not_racing", stillWalking and 1 or 0, 1, stillWalking)
		local ground = hit and hit.Position.Y or AUTO_FLOOR_TOP
		local standH = root.Position.Y - ground
		check(checks, "walk_standing_height", standH, 3, standH >= 1.5 and standH <= 5)
		local rootSpeed = root.AssemblyLinearVelocity.Magnitude
		check(checks, "walk_at_rest", rootSpeed, 2, rootSpeed < 2)
		check(checks, "walk_humanoid_alive", humanoid.Health, 0, humanoid.Health > 0)
		local stay = hdist(root.Position, walkCF.Position)
		check(checks, "walk_stays_at_spawn", stay, AUTO_SPAWN_MATCH, stay <= AUTO_SPAWN_MATCH)

		-- 5. Bad input while walking changes nothing
		local badWalkOk = true
		for _, v in { "yes", 1, 0, "true", {} } do
			local ok, ret = pcall(RunnerService.SetAutoRace, player, v)
			if not ok or ret ~= false then
				badWalkOk = false
			end
		end
		local okNil, retNil = pcall(RunnerService.SetAutoRace, player, nil)
		badWalkOk = badWalkOk and okNil and retNil == false
		RunService.Heartbeat:Wait()
		badWalkOk = badWalkOk and not isRacing() and attr() == false and #ourRunners() == 0 and humanoid.SeatPart == nil
		check(checks, "bad_input_ignored_walking", badWalkOk and 1 or 0, 1, badWalkOk)

		-- 6. Resume: a fresh runner at Track 1's start, then 5 s of clean driving
		local okRes, resRet = pcall(RunnerService.SetAutoRace, player, true)
		check(checks, "resume_returns_true", okRes and resRet == true and 1 or 0, 1, okRes and resRet == true)
		RunService.Heartbeat:Wait()
		local runner2, run2 = checkRacingState("resume", runner, run)
		local root2 = runner2 and runner2.PrimaryPart
		local fromStart = root2 and hdist(root2.Position, startPos) or math.huge
		check(
			checks,
			"resume_runner_at_track1_start",
			fromStart == math.huge and -1 or fromStart,
			AUTO_START_RADIUS,
			fromStart <= AUTO_START_RADIUS
		)
		checkDrive("resume", runner2, run2, 5)

		-- 7. Rapid toggling from concurrent requests: the last one wins, one runner, one run, seated, runs cleanly
		for _, v in { false, true, false, true, true, false, true } do
			task.spawn(function()
				pcall(RunnerService.SetAutoRace, player, v)
			end)
			RunService.Heartbeat:Wait()
		end
		frames(2)
		local runner3, run3 = checkRacingState("rapid", nil, nil)
		-- 8 s: the starter's cruise covers well over 80 studs, >= 6 waypoints 12 studs apart
		checkDrive("rapid", runner3, run3, 8)

		-- 8. Bad input while racing changes nothing (same runner, same run)
		local badRaceOk = true
		for _, v in { "yes", 1, 0, "false", {} } do
			local ok, ret = pcall(RunnerService.SetAutoRace, player, v)
			if not ok or ret ~= true then
				badRaceOk = false
			end
		end
		local okNil2, retNil2 = pcall(RunnerService.SetAutoRace, player, nil)
		badRaceOk = badRaceOk and okNil2 and retNil2 == true
		RunService.Heartbeat:Wait()
		badRaceOk = badRaceOk
			and isRacing()
			and attr() == true
			and call(RunnerService.GetRunner, player) == runner3
			and runner3 ~= nil
			and runner3.Parent ~= nil
			and call(RunnerService.GetRun, player) == run3
			and run3 ~= nil
			and run3.Connection ~= nil
			and #ourRunners() == 1
		check(checks, "bad_input_ignored_racing", badRaceOk and 1 or 0, 1, badRaceOk)

		-- 9. Idempotent: stop twice leaves no runner, start twice leaves exactly one
		local okA, rA = pcall(RunnerService.SetAutoRace, player, false)
		local okB, rB = pcall(RunnerService.SetAutoRace, player, false)
		RunService.Heartbeat:Wait()
		local stopTwice = okA and okB and rA == false and rB == false
		check(checks, "double_stop_returns_false", stopTwice and 1 or 0, 1, stopTwice)
		local zero = #ourRunners() == 0 and activeRuns() == 0 and not isRacing() and attr() == false
		check(checks, "double_stop_no_runner", #ourRunners(), 0, zero)
		local unseated2 = humanoid.SeatPart == nil and humanoid.Sit == false
		check(checks, "double_stop_unseated", unseated2 and 1 or 0, 1, unseated2)
		local evStop2 = player:GetAttribute("RaceEvent")
		check(checks, "double_stop_race_event_off", evStop2 == "Off" and 1 or 0, 1, evStop2 == "Off")
		local okC, rC = pcall(RunnerService.SetAutoRace, player, true)
		local okD, rD = pcall(RunnerService.SetAutoRace, player, true)
		RunService.Heartbeat:Wait()
		local startTwice = okC and okD and rC == true and rD == true
		check(checks, "double_start_returns_true", startTwice and 1 or 0, 1, startTwice)
		checkRacingState("double_start", nil, nil)

		-- 10. Accessories that load while the avatar is hidden are hidden too, and come back when it stops;
		-- one added while on foot stays visible (regression: swap in/out must track late descendants)
		local function newAccessory(name)
			local acc = Instance.new("Accessory")
			acc.Name = name
			local handle = Instance.new("Part")
			handle.Name = "Handle"
			handle.Size = Vector3.new(1, 0.4, 1)
			handle.Transparency = 0
			handle.CanCollide = false
			handle.Massless = false
			handle.CFrame = head.CFrame * CFrame.new(0, 0.7, 0)
			handle.Parent = acc
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = head
			weld.Parent = handle
			local decal = Instance.new("Decal")
			decal.Name = "Logo"
			decal.Transparency = 0
			decal.Parent = handle
			acc.Parent = character
			return handle, decal
		end
		local hatHandle, hatDecal = newAccessory("ServerTestLateHat")
		RunService.Heartbeat:Wait()
		RunService.Heartbeat:Wait()
		local lateHidden = hatHandle.Transparency == 1 and hatDecal.Transparency == 1 and hatHandle.Massless == true
		check(checks, "late_accessory_hidden_while_racing", lateHidden and 1 or 0, 1, lateHidden)
		local okS, rS = pcall(RunnerService.SetAutoRace, player, false)
		RunService.Heartbeat:Wait()
		local lateShown = okS
			and rS == false
			and hatHandle.Transparency == 0
			and hatDecal.Transparency == 0
			and hatHandle.Massless == false
			and hatHandle.CanCollide == false
		check(checks, "late_accessory_restored_on_stop", lateShown and 1 or 0, 1, lateShown)
		local footHandle, footDecal = newAccessory("ServerTestFootHat")
		RunService.Heartbeat:Wait()
		RunService.Heartbeat:Wait()
		local footVisible = footHandle.Transparency == 0 and footDecal.Transparency == 0 and head.Transparency == 0
		check(checks, "foot_accessory_stays_visible", footVisible and 1 or 0, 1, footVisible)

		-- 11. A player with no avatar attached can not start a runner
		local ghost = Instance.new("Folder")
		ghost.Name = "ServerTestAutoGhost"
		ghost.Parent = Workspace
		local okG, rG = pcall(RunnerService.SetAutoRace, ghost, true)
		RunService.Heartbeat:Wait()
		local ghostRunner = call(RunnerService.GetRunner, ghost)
		local ghostOk = okG
			and rG == false
			and ghostRunner == nil
			and call(RunnerService.GetRun, ghost) == nil
			and call(RunnerService.IsAutoRacing, ghost) ~= true
		check(checks, "unattached_enable_refused", ghostOk and 1 or 0, 1, ghostOk)
		if ghostRunner then
			pcall(function()
				ghostRunner:Destroy()
			end)
		end
		ghost:Destroy()

		-- 11b. Start is an event (SPAWN_AND_ROLLS_SPEC section 2; owner's bug 2026-10-01: Stop then Auto Race
		-- quickly made the car path from the spawn area instead of first being put at the start line).
		-- The car waits at the start line with its chassis anchored, the avatar is teleported in until the server
		-- sees it seated, only then the chassis is released and the run starts. RaceEvent: Teleporting/Racing/Off.
		-- Anime Run (docs/WORLD_REDESIGN_SPEC.md section 2, owner 2026-10-29): instant start. With no seat to wait for,
		-- a run starts at once: RaceEvent is never "Teleporting", SetAutoRace(true) has returned with a run within one
		-- Heartbeat, and the runner is at the start line on the first frame.
		local function raceEvent()
			return player:GetAttribute("RaceEvent")
		end
		local look = startPart.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		flat = flat.Magnitude > 1e-3 and flat.Unit or Vector3.new(0, 0, -1)
		local flatStart = Vector3.new(startPos.X, 0, startPos.Z)
		local areaBase = CFrame.lookAt(flatStart, flatStart + flat)
		local function overSpawnFloor(pos)
			local l = areaBase:PointToObjectSpace(Vector3.new(pos.X, 0, pos.Z))
			return l.X >= AUTO_AREA_MIN.X
				and l.X <= AUTO_AREA_MAX.X
				and l.Z >= AUTO_AREA_MIN.Y
				and l.Z <= AUTO_AREA_MAX.Y
		end
		local function atWalkSpawnNow()
			character:PivotTo(walkCF)
			for _, d in character:GetDescendants() do
				if d:IsA("BasePart") then
					d.AssemblyLinearVelocity = Vector3.zero
				end
			end
		end
		-- Watches a fresh run's runner for AUTO_EVENT_WATCH seconds: closest horizontal distance to the walk spawn and
		-- frames spent over the spawn floor
		local function watchFreshRun(freshRunner)
			local runnerRoot = freshRunner and freshRunner.PrimaryPart
			local closest, over = math.huge, 0
			local function sample()
				if runnerRoot and runnerRoot.Parent then
					closest = math.min(closest, hdist(runnerRoot.Position, walkCF.Position))
					if overSpawnFloor(runnerRoot.Position) then
						over += 1
					end
				end
			end
			sample()
			frames(AUTO_EVENT_WATCH, sample)
			return closest, over
		end

		-- On foot (after the stop in step 10): RaceEvent "Off"
		local evFoot = raceEvent()
		check(checks, "event_on_foot_race_event_off", evFoot == "Off" and 1 or 0, 1, evFoot == "Off")

		-- Every frame from a parallel connection: never "Teleporting"; while "Racing" there is always a run
		atWalkSpawnNow()
		local tele = { Frames = 0, Racing = 0, Bad = 0 }
		local observer = RunService.Heartbeat:Connect(function()
			local ev = raceEvent()
			if ev == "Teleporting" then
				tele.Frames += 1
			elseif ev == "Racing" then
				tele.Racing += 1
				if type(call(RunnerService.GetRun, player)) ~= "table" then
					tele.Bad += 1
				end
			end
		end)
		local evDone, evRet = false, nil
		local startEvent = nil
		task.spawn(function()
			local okE, rE = pcall(RunnerService.SetAutoRace, player, true)
			evRet = okE and rE
			startEvent = raceEvent()
			evDone = true
		end)
		-- one step: the start has returned now, or after at most one Heartbeat
		local evSteps = 0
		if not evDone then
			RunService.Heartbeat:Wait()
			evSteps = 1
		end
		local instantDone = evDone
		check(checks, "event_start_instant", instantDone and evSteps or -1, 1, instantDone)
		local firstRun = call(RunnerService.GetRun, player)
		local firstRunner = call(RunnerService.GetRunner, player)
		local firstRoot = firstRunner and firstRunner.PrimaryPart
		check(
			checks,
			"event_start_run_within_one_step",
			type(firstRun) == "table" and 1 or 0,
			1,
			instantDone and type(firstRun) == "table"
		)
		local firstFrom = firstRoot and hdist(firstRoot.Position, startPos) or math.huge
		check(
			checks,
			"event_start_runner_at_start_first_frame",
			firstFrom == math.huge and -1 or firstFrom,
			AUTO_START_RADIUS,
			instantDone and firstFrom <= AUTO_START_RADIUS
		)
		check(
			checks,
			"event_start_returned_racing",
			startEvent == "Racing" and 1 or 0,
			1,
			instantDone and startEvent == "Racing"
		)
		local deadline = os.clock() + AUTO_SEAT_TIMEOUT + 1 -- diagnostics only: let a slow start finish before checking
		while not evDone and os.clock() < deadline do
			RunService.Heartbeat:Wait()
		end
		-- After SetAutoRace(true) returned: racing, Humanoid kept, a run, the rig anchored, the runner at the start line
		local evRunner = call(RunnerService.GetRunner, player)
		local evRoot = evRunner and evRunner.PrimaryPart
		local evRun = call(RunnerService.GetRun, player)
		check(checks, "event_start_returned", evDone and 1 or 0, 1, evDone)
		check(checks, "event_start_returns_true", evRet == true and 1 or 0, 1, evRet == true)
		local evNow = raceEvent()
		check(checks, "event_start_race_event_racing", evNow == "Racing" and 1 or 0, 1, evNow == "Racing")
		check(checks, "event_start_humanoid_kept", seatedIn(evRunner) and 1 or 0, 1, seatedIn(evRunner))
		local evRunOk = type(evRun) == "table" and evRun.Connection ~= nil and evRun.Runner == evRunner
		check(checks, "event_start_run_exists", evRunOk and 1 or 0, 1, evRunOk)
		local evAnchored = Runner.anchored(evRunner) -- the runner is anchored and moved by RaceService (spec section 2)
		check(checks, "event_start_rig_anchored", evAnchored and 1 or 0, 1, evAnchored)
		local evFrom = evRoot and hdist(evRoot.Position, startPos) or math.huge
		check(
			checks,
			"event_start_runner_at_track1_start",
			evFrom == math.huge and -1 or evFrom,
			AUTO_START_RADIUS,
			evFrom <= AUTO_START_RADIUS
		)
		local evClosest, evOver = watchFreshRun(evRunner)
		observer:Disconnect()
		check(checks, "event_start_never_teleporting", tele.Frames, 0, tele.Frames == 0)
		check(checks, "event_racing_always_has_run", tele.Bad, 0, tele.Racing > 0 and tele.Bad == 0)
		check(
			checks,
			"event_start_keeps_away_from_walk_spawn",
			evClosest == math.huge and -1 or evClosest,
			AUTO_SPAWN_KEEP_OUT,
			evClosest > AUTO_SPAWN_KEEP_OUT and evClosest ~= math.huge
		)
		check(checks, "event_start_never_over_spawn_floor", evOver, 0, evOver == 0)

		-- Rapid Stop -> Auto Race, with the avatar standing at the walk spawn right before each start: every run
		-- starts at the start line and never heads for the spawn area
		local rapidFar, rapidClosest, rapidOver, rapidBad = 0, math.huge, 0, 0
		for cycle = 1, AUTO_RAPID_CYCLES do
			local okCycleStop = pcall(RunnerService.SetAutoRace, player, false)
			local evOff = raceEvent()
			if not okCycleStop or evOff ~= "Off" then
				rapidBad += 1
			end
			if cycle % 2 == 0 then
				atWalkSpawnNow() -- standing at the walk spawn (Stop already put it there; again, explicitly)
			end
			if cycle == 3 then
				RunService.Heartbeat:Wait() -- one frame between Stop and Auto Race
			end
			local okGo, rGo = pcall(RunnerService.SetAutoRace, player, true)
			if raceEvent() == "Teleporting" then
				rapidBad += 1 -- instant start: never a Teleporting phase
			end
			local c = call(RunnerService.GetRunner, player)
			local ch = c and c.PrimaryPart
			local r = call(RunnerService.GetRun, player)
			local fresh = okGo
				and rGo == true
				and raceEvent() == "Racing"
				and ch ~= nil
				and Runner.anchored(c)
				and type(r) == "table"
				and r.Runner == c
				and seatedIn(c)
			if not fresh then
				rapidBad += 1
			end
			local from = ch and hdist(ch.Position, startPos) or math.huge
			rapidFar = math.max(rapidFar, from)
			local closest, over = watchFreshRun(c)
			rapidClosest = math.min(rapidClosest, closest)
			rapidOver += over
		end
		check(checks, "event_rapid_each_start_racing", rapidBad, 0, rapidBad == 0)
		check(
			checks,
			"event_rapid_runner_at_track1_start",
			rapidFar == math.huge and -1 or rapidFar,
			AUTO_START_RADIUS,
			rapidFar <= AUTO_START_RADIUS
		)
		check(
			checks,
			"event_rapid_keeps_away_from_walk_spawn",
			rapidClosest == math.huge and -1 or rapidClosest,
			AUTO_SPAWN_KEEP_OUT,
			rapidClosest > AUTO_SPAWN_KEEP_OUT and rapidClosest ~= math.huge
		)
		check(checks, "event_rapid_never_over_spawn_floor", rapidOver, 0, rapidOver == 0)
		check(checks, "event_rapid_one_runner", #ourRunners(), 1, #ourRunners() == 1)
		check(checks, "event_rapid_one_active_run", activeRuns(), 1, activeRuns() == 1)

		-- Stop right after an instant start (owner 2026-10-29: no Teleporting phase to cancel): the start already
		-- returned true with exactly one run, and the Stop ends it: on foot, no runner, no run, and none created later
		pcall(RunnerService.SetAutoRace, player, false)
		local runsBeforeCancel = #runs
		local cancelDone, cancelRet = false, nil
		task.spawn(function()
			local okC2, rC2 = pcall(RunnerService.SetAutoRace, player, true)
			cancelRet = okC2 and rC2
			cancelDone = true
		end)
		local cancelEvent = raceEvent()
		check(checks, "event_cancel_never_teleporting", cancelEvent == "Racing" and 1 or 0, 1, cancelEvent == "Racing")
		local runsAtStop = #runs - runsBeforeCancel
		check(checks, "event_cancel_start_already_racing", runsAtStop, 1, cancelDone and runsAtStop == 1)
		local okCancel, rCancel = pcall(RunnerService.SetAutoRace, player, false)
		check(
			checks,
			"event_cancel_stop_returns_false",
			okCancel and rCancel == false and 1 or 0,
			1,
			okCancel and rCancel == false
		)
		RunService.Heartbeat:Wait()
		-- DIAGNOSTIC ONLY (no pass condition): records each part of the on-foot conjunction into metrics
		local function recordOnFootParts(prefix, who, hum, hd, rootPart, runCount, activeCount)
			local seatPart = hum.SeatPart
			metrics[prefix .. "_seatpart"] = seatPart and seatPart.Name or "nil"
			metrics[prefix .. "_seatpart_parent"] = seatPart
					and (seatPart.Parent and seatPart.Parent:GetFullName() or "nil")
				or "no_seatpart"
			metrics[prefix .. "_head_transparency"] = hd.Transparency
			metrics[prefix .. "_runner_count"] = #ourRunners()
			metrics[prefix .. "_run_count"] = runCount
			metrics[prefix .. "_active_run_count"] = activeCount
			local rootDist = rootPart and rootPart.Parent and (rootPart.Position - walkCF.Position).Magnitude or -1
			metrics[prefix .. "_root_pos_to_walk_spawn"] = rootDist
			metrics[prefix .. "_humanoid_state"] = hum:GetState().Name
			metrics[prefix .. "_humanoid_sit"] = hum.Sit
			metrics[prefix .. "_is_racing"] = call(RunnerService.IsAutoRacing, who) == true
			metrics[prefix .. "_auto_racing_attr"] = tostring(who:GetAttribute("AutoRacing"))
			metrics[prefix .. "_race_event"] = tostring(who:GetAttribute("RaceEvent"))
			metrics[prefix .. "_getrunner_nil"] = call(RunnerService.GetRunner, who) == nil
			metrics[prefix .. "_getrun_nil"] = call(RunnerService.GetRun, who) == nil
		end
		local function cancelledOnFoot()
			return not isRacing()
				and attr() == false
				and raceEvent() == "Off"
				and call(RunnerService.GetRunner, player) == nil
				and call(RunnerService.GetRun, player) == nil
				and #ourRunners() == 0
				and activeRuns() == 0
				and humanoid.SeatPart == nil
				and head.Transparency == 0
		end
		recordOnFootParts("event_cancel", player, humanoid, head, root, #runs, activeRuns())
		check(checks, "event_cancel_on_foot", cancelledOnFoot() and 1 or 0, 1, cancelledOnFoot())
		local evCancel = raceEvent()
		check(checks, "event_cancel_race_event_off", evCancel == "Off" and 1 or 0, 1, evCancel == "Off")
		frames(1)
		recordOnFootParts("event_cancel_after_1s", player, humanoid, head, root, #runs, activeRuns())
		check(checks, "event_cancel_still_on_foot_after_1s", cancelledOnFoot() and 1 or 0, 1, cancelledOnFoot())
		local newRuns = #runs - runsBeforeCancel
		check(checks, "event_cancel_no_run_after_stop", newRuns, 1, newRuns == 1)
		check(
			checks,
			"event_cancel_start_returned_true",
			cancelRet == true and 1 or 0,
			1,
			cancelDone and cancelRet == true
		)

		-- A second fake player: joins and respawns on foot. (The seat-failure checks here were retired with the
		-- VehicleSeat, docs/WORLD_REDESIGN_SPEC.md section 1: the runner has no seat to fail.)
		local p2 = Instance.new("Folder")
		p2.Name = "ServerTestAutoSeatless"
		p2.Parent = Workspace
		seatlessPlayer = p2
		local okSetup2 = pcall(function()
			Money.Setup(p2)
			PlayerData.Setup(p2)
		end)
		check(checks, "event_seatless_setup", okSetup2 and 1 or 0, 1, okSetup2)
		local char2 = newFakeCharacter(CFrame.new(walkCF.Position + Vector3.new(6, 3, 0)))
		local char2b = nil
		local okJoin2 = pcall(RunnerService.OnCharacter, p2, char2)
		RunService.Heartbeat:Wait()
		local evJoin = p2:GetAttribute("RaceEvent")
		check(checks, "event_join_race_event_off", evJoin == "Off" and 1 or 0, 1, okJoin2 and evJoin == "Off")
		-- Respawn: the new avatar is on foot, RaceEvent "Off"
		char2b = newFakeCharacter(CFrame.new(walkCF.Position + Vector3.new(-6, 3, 0)))
		local okResp = pcall(RunnerService.OnCharacter, p2, char2b)
		RunService.Heartbeat:Wait()
		local evResp = p2:GetAttribute("RaceEvent")
		check(checks, "event_respawn_race_event_off", evResp == "Off" and 1 or 0, 1, okResp and evResp == "Off")
		pcall(RunnerService.SetAutoRace, p2, false)
		for _, r in seatlessRuns do
			pcall(function()
				r:Destroy()
			end)
		end
		char2:Destroy()
		char2b:Destroy()
		p2:Destroy()

		-- 12. Death: the runner and its run go away with the avatar, the stat stops, and a dead avatar can not be
		-- given a new runner by toggling off and on (RunnerService's own contract: "no avatar to seat (dead ...)")
		local okR, rR = pcall(RunnerService.SetAutoRace, player, true)
		RunService.Heartbeat:Wait()
		local preDeathRunner = call(RunnerService.GetRunner, player)
		local raceAgain = okR and rR == true and preDeathRunner ~= nil and seatedIn(preDeathRunner)
		check(checks, "pre_death_racing", raceAgain and 1 or 0, 1, raceAgain)
		humanoid.Health = 0
		frames(0.5)
		local deadGone = call(RunnerService.GetRunner, player) == nil
			and call(RunnerService.GetRun, player) == nil
			and #ourRunners() == 0
			and activeRuns() == 0
			and (preDeathRunner == nil or preDeathRunner.Parent == nil)
		check(checks, "died_runner_removed", deadGone and 1 or 0, 1, deadGone)
		frames(1)
		pcall(RunnerService.SetAutoRace, player, false)
		RunService.Heartbeat:Wait()
		local okDR, rDR = pcall(RunnerService.SetAutoRace, player, true)
		frames(0.5)
		local deadRefused = okDR
			and rDR == false
			and not isRacing()
			and call(RunnerService.GetRunner, player) == nil
			and #ourRunners() == 0
			and activeRuns() == 0
		check(checks, "dead_resume_refused", deadRefused and 1 or 0, 1, deadRefused)
	end

	local ok, err = pcall(body)
	check(checks, "auto_toggle_no_error", ok and 1 or 0, 1, ok)
	if not ok then
		metrics.error = tostring(err)
	end

	RaceService.NewRun = origNewRun
	pcall(RunnerService.SetAutoRace, player, false)
	for _, r in runs do
		pcall(function()
			r:Destroy()
		end)
	end
	for _, m in ourRunners() do
		m:Destroy()
	end
	character:Destroy()
	player:Destroy()
	releaseSpawn()
	return result("auto_toggle", checks, metrics)
end

-- Economy: RaceConfig contract (pure functions). Fixed cruise per rarity x category (design doc 4.13, owner
-- 2026-11-01). retired: the Speed stat curve (SpeedFor / StatFor / GainPerSecond / CruiseStatMulti / CruiseMulti,
-- BASE_SPEED / MAX_SPEED / HALF_STAT / MAX_STAT / GAIN_PER_SECOND, the x4 car and total multi caps) with the stat.
function Scenarios.economy()
	local checks = {}
	local RaceConfig = sharedModule("RaceConfig")
	local Catalog = sharedModule("CharacterCatalog")
	local apiOk = RaceConfig ~= nil
		and Catalog ~= nil
		and type(RaceConfig.Cruise) == "function"
		and type(RaceConfig.ItemCruiseMulti) == "function"
	check(checks, "economy_api_exists", apiOk and 1 or 0, 1, apiOk)
	if not apiOk then
		return result("economy", checks, {})
	end
	local function num(x)
		return type(x) == "number" and x == x
	end
	local consts = {
		ITEM_CRUISE_DAMP = 0.5, -- owner 2026-10-28: aura / trail cruise multi = 1 + 0.5 x log10(multi)
	}
	for name, want in consts do
		check(checks, "const_" .. string.lower(name), RaceConfig[name] or -1, want, RaceConfig[name] == want)
	end
	-- Owner, 2026-10-13: nothing divides the gain by the stat, so the soft constant is gone.
	local softGone = RaceConfig.GAIN_SOFT == nil
	check(checks, "const_gain_soft_removed", softGone and 1 or 0, 1, softGone)
	local removed = RaceConfig.MAX_LEVEL == nil and RaceConfig.SPEED_PER_LEVEL == nil
	check(checks, "level_model_removed", removed and 1 or 0, 1, removed)
	-- design doc 4.13 (owner 2026-11-01): there is no Speed stat, so its curve and constants are gone
	local statGone = true
	for _, name in
		{
			"SpeedFor",
			"GainPerSecond",
			"StatFor",
			"CruiseStatMulti",
			"CruiseMulti",
			"HALF_STAT",
			"MAX_STAT",
			"STAT_SCALE",
			"GAIN_PER_SECOND",
			"BASE_SPEED",
			"MAX_SPEED",
		}
	do
		if RaceConfig[name] ~= nil then
			statGone = false
		end
	end
	check(checks, "speed_stat_model_removed", statGone and 1 or 0, 1, statGone)

	local function near(a, b, tol)
		return num(a) and math.abs(a - b) <= tol
	end
	-- aura / trail item multi: 1 + 0.5 x log10(multi), min 1 (owner 2026-10-28; worked out by hand)
	local okI, i05 = pcall(RaceConfig.ItemCruiseMulti, 0.5)
	check(checks, "item_cruise_multi_below_one_is_1", okI and i05 or -1, 1, okI and i05 == 1)
	local ok3, i3 = pcall(RaceConfig.ItemCruiseMulti, 3)
	check(checks, "item_cruise_multi_3", ok3 and i3 or -1, 1.23856, ok3 and near(i3, 1.23856, 5e-6))
	local ok5, i5 = pcall(RaceConfig.ItemCruiseMulti, 5)
	check(checks, "item_cruise_multi_5", ok5 and i5 or -1, 1.34949, ok5 and near(i5, 1.34949, 5e-6))

	-- Hard cruise cap (docs/WORLDS_SPEC.md section 1, owner 2026-10-27): MAX_CRUISE = 800 and no character or multi
	-- ever runs faster; every NPC stays below it.
	local CRUISE_CAP = 800
	check(checks, "cruise_cap_is_800", RaceConfig.MAX_CRUISE or -1, CRUISE_CAP, RaceConfig.MAX_CRUISE == CRUISE_CAP)
	local function cr(spec, m)
		local ok, v = pcall(RaceConfig.Cruise, spec, m)
		return ok and v or nil
	end
	local starter = Catalog.Get(Catalog.STARTER_ID)
	-- Secret (World 2: its stand-in, since a World 1 character runs at a tenth there and never reaches the cap)
	local top = Catalog.Get(require(script.Parent.AcceptanceSupport).worldChar("db_hero"))
	local capWorst, cruiseCapOk = 0, starter ~= nil and top ~= nil
	for _, spec in { starter, top } do
		for _, m in { 1, 1.5, 10 ^ 0.5, 2800, 1e6, 1e100, 1e300 } do
			local v = cr(spec, m)
			if not (num(v) and v <= CRUISE_CAP) then
				cruiseCapOk = false
			end
			capWorst = math.max(capWorst, num(v) and v or math.huge)
		end
	end
	-- the cap is reached, not just respected
	cruiseCapOk = cruiseCapOk and cr(top, 2800) == CRUISE_CAP and cr(starter, 1e6) == CRUISE_CAP
	check(checks, "cruise_never_above_cap", capWorst, CRUISE_CAP, cruiseCapOk)
	-- bad, <= 0 or infinite multis count as 1
	local badMultiOk = starter ~= nil and num(cr(starter, 1))
	for _, m in { "nan", 0, -2, "2", true, {}, math.huge, -math.huge } do
		if cr(starter, m == "nan" and 0 / 0 or m) ~= cr(starter, 1) then
			badMultiOk = false
		end
	end
	badMultiOk = badMultiOk and cr(starter, nil) == cr(starter, 1)
	check(checks, "cruise_bad_multi_is_one", badMultiOk and 1 or 0, 1, badMultiOk)
	local NpcConfig = sharedModule("NpcConfig")
	local trackCount = type(TrackRegistry.Chain) == "function" and #TrackRegistry.Chain() or 0
	local npcWorst, npcOk = -1, NpcConfig ~= nil and type(NpcConfig.For) == "function" and trackCount >= 1
	if npcOk then
		for n = 1, trackCount do
			local ok, info = pcall(NpcConfig.For, n)
			local sp = ok and type(info) == "table" and info.Speed or nil
			if not (num(sp) and sp < CRUISE_CAP) then
				npcOk = false
			end
			npcWorst = math.max(npcWorst, num(sp) and sp or math.huge)
		end
	end
	check(checks, "npc_all_below_cap", npcWorst, CRUISE_CAP, npcOk)
	return result("economy", checks, {})
end
-- Performance audit 2026-11-29 (PerfAuditTests; docs/audit/2026-11-29/performance.md PERF-02, 03, 10, 11, 14)
do
	local perf = require(script.Parent.PerfAuditTests)
	Scenarios.perf_route_payload = perf.perf_route_payload
	Scenarios.perf_runner_particles = perf.perf_runner_particles
	Scenarios.perf_duel_idle_alloc = perf.perf_duel_idle_alloc
	Scenarios.perf_build_stall = perf.perf_build_stall
	Scenarios.perf_terrain_budget = perf.perf_terrain_budget
end
-- lead 2026-11-30: the mute's implementation limit; every Sound our content makes carries a SoundGroup
-- (BIOME_ENVIRONMENT_SPEC 6). SoundGroupTests walks the live Workspace after join and after a race.
do
	local soundGroups = require(script.Parent.SoundGroupTests)
	Scenarios.sound_groups_live = soundGroups.sound_groups_live
end

-- Discovering a character = owning it (no duplicate counts): an owned character is a StringValue <id> (Value = id) in GachaData.
local function owns(player, id)
	local data = player:FindFirstChild("GachaData")
	local v = data and type(id) == "string" and data:FindFirstChild(id)
	return v ~= nil and v:IsA("StringValue") and v.Value == id
end

local function entriesNamed(player, id)
	local data = player:FindFirstChild("GachaData")
	local n = 0
	if data then
		for _, v in data:GetChildren() do
			if v.Name == id then
				n += 1
			end
		end
	end
	return n
end

local function ownedUnique(player)
	local data = player:FindFirstChild("GachaData")
	return data and #data:GetChildren() or 0
end

local function anyCountAttribute(player)
	local data = player:FindFirstChild("GachaData")
	if data then
		for _, v in data:GetChildren() do
			if v:GetAttribute("Count") ~= nil then
				return true
			end
		end
	end
	return false
end

-- Data: PlayerData saves/loads Money and the float Speed stat through an injected store (no real DataStore is touched).
-- The current save version is 11 (docs/SAVE_SPEC.md: RaceBestTimes; 10 was GiftMailbox/GiftReceipts; 9 was Receipts/Codes; 8 was session lock,
-- MoneyEarned, DuelWins; 7 was market, rebirth/boosts/daily login, and level/XP); older versions still load.
function Scenarios.data()
	-- Records in the stores as this place reads and writes them: World 2 keeps its progress keys in Worlds.W2 (design doc 4.47)
	local WorldSave, WORLD = sharedModule("WorldSave"), sharedModule("WorldConfig").Id
	local function seeded(record)
		return WorldSave.Fold(record, nil, WORLD)
	end
	local function viewed(record)
		return WorldSave.View(record, WORLD)
	end
	local DATA_VERSION = 22 -- 22: AudioSettings (design doc 4.58); 21: AscensionPerks (design doc 4.52 perk list); docs/SAVE_SPEC.md: VERSION 20 adds Ascension, AscensionPoints, RebirthBest (design doc 4.52); 19 refunds and drops WorkshopLevel, WorkshopStat, Showcase (design doc 4.43); 18 adds BossCredit; 17 adds SidekickPity, SidekickLegendaryPity; 16 adds Relics, RelicGear; 15 adds Sidekicks, CharacterGear, SidekickAutoSell, SidekickFreeUsed; 14 Gems; 13 Team; 12 Copies and Showcase; 11 RaceBestTimes
	local checks = {}
	local PlayerData = serverModule("PlayerData")
	local Money = serverModule("MoneyService")
	local apiOk = PlayerData ~= nil
		and Money ~= nil
		and type(PlayerData.SetStore) == "function"
		and type(PlayerData.Setup) == "function"
		and type(PlayerData.Load) == "function"
		and type(PlayerData.Save) == "function"
	check(checks, "data_api_exists", apiOk and 1 or 0, 1, apiOk)
	if not apiOk then
		return result("data", checks, {})
	end
	local removedOk = PlayerData.SpeedLevel == nil
	check(checks, "speed_level_removed", removedOk and 1 or 0, 1, removedOk)
	-- design doc 4.13 (owner 2026-11-01): no Speed stat, so its API is gone
	local speedApiGone = PlayerData.SpeedStat == nil and PlayerData.AddSpeed == nil and PlayerData.MAX_ADD == nil
	check(checks, "speed_stat_api_removed", speedApiGone and 1 or 0, 1, speedApiGone)

	local cleanup = {}
	local function newPlayer(name)
		local p = Instance.new("Folder")
		p.Name = name
		p.Parent = Workspace
		table.insert(cleanup, p)
		return p
	end
	-- design doc 4.13: there is no Speed stat (no BaseSpeed, no leaderstats.Speed); a saved Speed is kept, never read
	local function stat(p, name)
		local stats = p:FindFirstChild("leaderstats")
		local v = stats and stats:FindFirstChild(name)
		return v
	end
	local function val(p, name)
		local v = stat(p, name)
		return v and v.Value or nil
	end
	local function deepCopy(v)
		if type(v) ~= "table" then
			return v
		end
		local copy = {}
		for k, x in v do
			copy[k] = deepCopy(x)
		end
		return copy
	end
	local function deepEqual(a, b)
		if type(a) ~= "table" or type(b) ~= "table" then
			return a == b
		end
		for k, v in a do
			if not deepEqual(v, b[k]) then
				return false
			end
		end
		for k in b do
			if a[k] == nil then
				return false
			end
		end
		return true
	end
	-- `sets` counts every write (SetAsync or an UpdateAsync whose transform returned a value), `plainSets` only
	-- SetAsync, `updates` every UpdateAsync call (written or not).
	-- A real Studio player's key (its 60 s autosave can hit the fake store while it is installed) goes to a separate
	-- `foreign` table: it never touches `data`, the counters or `onUpdate`, so the checks see only the test's keys.
	local function isRealPlayerKey(key)
		for _, plr in game:GetService("Players"):GetPlayers() do
			if key == PlayerData.KeyFor(plr.UserId) then
				return true
			end
		end
		return false
	end
	local function makeStore(initial)
		local store = { data = initial or {}, sets = 0, gets = 0, updates = 0, plainSets = 0, foreign = {} }
		function store:GetAsync(key)
			if isRealPlayerKey(key) then
				return self.foreign[key]
			end
			self.gets += 1
			return self.data[key]
		end
		function store:SetAsync(key, value)
			if isRealPlayerKey(key) then
				self.foreign[key] = value
				return
			end
			self.sets += 1
			self.plainSets += 1
			self.data[key] = value
		end
		-- docs/SAVE_SPEC.md section 1: returns the new value; a transform that returns nil writes nothing (and, like
		-- the real DataStore, the call then returns nil). The transform gets a copy, as a real store would hand out.
		function store:UpdateAsync(key, transform)
			if isRealPlayerKey(key) then
				local v = transform(deepCopy(self.foreign[key]))
				if v ~= nil then
					self.foreign[key] = v
				end
				return v
			end
			self.updates += 1
			if self.onUpdate then
				self.onUpdate(self.updates, key)
			end
			local value = transform(deepCopy(self.data[key]))
			if value == nil then
				return nil
			end
			self.sets += 1
			self.data[key] = value
			return value
		end
		return store
	end

	-- Setup: idempotent leaderstats with Money (NumberValue 0) and Rebirth (IntValue)
	local ps = newPlayer("ServerTestDataSetup")
	local okSetup = pcall(PlayerData.Setup, ps)
	pcall(PlayerData.Setup, ps)
	local count = 0
	for _, c in ps:GetChildren() do
		if c.Name == "leaderstats" then
			count += 1
		end
	end
	check(checks, "setup_single_leaderstats", count, 1, okSetup and count == 1)
	local money = stat(ps, "Money")
	local statChildren = ps:FindFirstChild("leaderstats") and #ps.leaderstats:GetChildren() or -1
	check(checks, "setup_no_duplicate_stats", statChildren, 2, statChildren == 2)
	-- Rebirth leaderstat (owner 2026-10-27, REBIRTH_SPEC "Player list"): IntValue mirroring RebirthLevel
	local rebirthStat = stat(ps, "Rebirth")
	check(checks, "setup_rebirth_stat_exists", rebirthStat and 1 or 0, 1, rebirthStat ~= nil)
	check(
		checks,
		"setup_rebirth_intvalue",
		(rebirthStat ~= nil and rebirthStat.ClassName == "IntValue") and 1 or 0, -- check() rounds: numbers only
		1,
		rebirthStat ~= nil and rebirthStat.ClassName == "IntValue"
	)
	local levelNow = ps:GetAttribute("RebirthLevel") or 0
	check(
		checks,
		"setup_rebirth_matches_level",
		rebirthStat and rebirthStat.Value or -1,
		levelNow,
		rebirthStat ~= nil and rebirthStat.Value == levelNow
	)
	ps:SetAttribute("RebirthLevel", 4)
	task.wait()
	check(
		checks,
		"setup_rebirth_follows_attribute",
		rebirthStat and rebirthStat.Value or -1,
		4,
		rebirthStat ~= nil and rebirthStat.Value == 4
	)
	check(
		checks,
		"setup_money_numbervalue",
		money and money.ClassName == "NumberValue" and 1 or 0,
		1,
		money ~= nil and money.ClassName == "NumberValue" and money.Value == 0
	)
	local noSpeed = ps:FindFirstChild("BaseSpeed") == nil and stat(ps, "Speed") == nil
	check(checks, "setup_no_speed_stat", noSpeed and 1 or 0, 1, noSpeed)

	-- defaults
	local store = makeStore()
	PlayerData.SetStore(store)
	local p1 = newPlayer("ServerTestDataP1")
	local okLoad = PlayerData.Load(p1, 9001)
	check(checks, "load_ok", okLoad == true and 1 or 0, 1, okLoad == true)
	check(checks, "default_money", val(p1, "Money") or -1, 0, val(p1, "Money") == 0)
	check(checks, "no_data_failed_flag", p1:GetAttribute("DataFailed") and 1 or 0, 0, not p1:GetAttribute("DataFailed"))

	-- save / load roundtrip with the same userId in a fresh player
	stat(p1, "Money").Value = 1234
	local saved = PlayerData.Save(p1, 9001)
	check(checks, "save_ok", saved == true and 1 or 0, 1, saved == true)
	local rec = store.data["Player_9001"]
	check(checks, "store_key_player_userid", rec and 1 or 0, 1, type(rec) == "table")
	local keys = 0
	for _ in store.data do
		keys += 1
	end
	check(checks, "store_only_that_key", keys, 1, keys == 1)
	if type(rec) == "table" then
		check(checks, "saved_money", rec.Money or -1, 1234, rec.Money == 1234)
		check(checks, "saved_no_speed", rec.Speed == nil and 1 or 0, 1, rec.Speed == nil) -- design doc 4.13
		check(checks, "saved_version", rec.Version or -1, DATA_VERSION, rec.Version == DATA_VERSION)
	else
		for _, name in { "saved_money", "saved_no_speed", "saved_version" } do
			check(checks, name, 0, 1, false)
		end
	end
	local p2 = newPlayer("ServerTestDataP2")
	PlayerData.Load(p2, 9001)
	check(checks, "roundtrip_money", val(p2, "Money") or -1, 1234, val(p2, "Money") == 1234)
	local p3 = newPlayer("ServerTestDataP3")
	PlayerData.Load(p3, 9002) -- a different user does not see it
	check(checks, "other_user_isolated", val(p3, "Money") or -1, 0, val(p3, "Money") == 0)

	-- docs/BOSS_EVENT_SPEC.md "Paid spawn": BossCredit round trip (VERSION 18), cleaned to a whole number, absent on old saves
	local pCredit = newPlayer("ServerTestDataCredit")
	PlayerData.Load(pCredit, 9031)
	pCredit:SetAttribute("BossCredit", 2)
	PlayerData.Save(pCredit, 9031)
	local pCreditBack = newPlayer("ServerTestDataCreditBack")
	PlayerData.Load(pCreditBack, 9031)
	local creditBack = pCreditBack:GetAttribute("BossCredit")
	check(checks, "boss_credit_roundtrip", creditBack or -1, 2, creditBack == 2)
	local pCreditFresh = newPlayer("ServerTestDataCreditFresh")
	PlayerData.Load(pCreditFresh, 9032)
	local creditFresh = pCreditFresh:GetAttribute("BossCredit")
	check(checks, "boss_credit_default_zero", creditFresh or -1, 0, creditFresh == 0)

	-- /newplayer: the next load is a brand new save; gifts stay; the old session can not write the old stats back
	local pOld = newPlayer("ServerTestDataResetOld")
	PlayerData.Load(pOld, 9003)
	stat(pOld, "Money").Value = 500
	serverModule("GachaService").Grant(pOld, "leaf_hero")
	pOld:SetAttribute("Rolls", 3)
	PlayerData.Save(pOld, 9003)
	store.data[PlayerData.KeyFor(9003)].GiftReceipts = { gift1 = true }
	local didReset = PlayerData.ResetToNew(pOld, 9003)
	local savedAfter = PlayerData.Save(pOld, 9003, true)
	check(checks, "reset_ok", didReset and 1 or 0, 1, didReset == true)
	check(checks, "reset_blocks_later_save", savedAfter and 1 or 0, 0, savedAfter == false)
	local resetRec = store.data[PlayerData.KeyFor(9003)]
	check(checks, "reset_no_lock", resetRec.Lock and 1 or 0, 0, resetRec.Lock == nil)
	check(checks, "reset_keeps_gift_receipts", resetRec.GiftReceipts and 1 or 0, 1, resetRec.GiftReceipts ~= nil)
	local pNew = newPlayer("ServerTestDataResetNew")
	PlayerData.Load(pNew, 9003)
	check(checks, "reset_money_zero", val(pNew, "Money") or -1, 0, val(pNew, "Money") == 0)
	-- World 1: a new save picks a starter and starts with auto-roll off (design doc 4.21). World 2 never asks for a
	-- starter or the roll tutorial (design doc 4.47, owner 2026-11-24).
	local asksStarter = require(game:GetService("ReplicatedStorage").Shared.WorldConfig).Id == 1
	local startsNew = (pNew:GetAttribute("NeedsStarter") == true) == asksStarter and pNew:GetAttribute("Rolls") == 0
	check(checks, "reset_needs_starter", startsNew and 1 or 0, 1, startsNew)
	local autoOff = (pNew:GetAttribute("AutoRoll") == false) == asksStarter
	check(checks, "new_save_auto_roll_off", autoOff and 1 or 0, 1, autoOff)
	-- a save that has rolled keeps auto-roll on (Setup's default) and gets no popup
	store.data[PlayerData.KeyFor(9004)] = { Rolls = 2, Version = DATA_VERSION }
	local pRolled = newPlayer("ServerTestDataRolled")
	serverModule("GachaService").Setup(pRolled)
	PlayerData.Load(pRolled, 9004)
	local keptOn = pRolled:GetAttribute("AutoRoll") == true and pRolled:GetAttribute("NeedsStarter") ~= true
	check(checks, "rolled_save_auto_roll_on", keptOn and 1 or 0, 1, keptOn)

	-- retired: leaderstats.Speed / base Speed display and save checks (no Speed stat, design doc 4.13, owner 2026-11-01)

	-- sanitised save (retired: the Speed cases, no Speed stat, design doc 4.13)
	local cases = {
		{ money = -50, wantMoney = 0, name = "negative" },
		-- owner 2026-10-27: the Money cap is 1e30 (was 1e15, before that 1e12); Money between the old and new cap is kept
		{ money = 2e30, wantMoney = PAYOUT.MONEY_CAP, name = "huge" },
		{ money = 2e12, wantMoney = 2e12, name = "money_above_old_cap_kept" },
	}
	for i, c in cases do
		local p = newPlayer("ServerTestDataSan" .. i)
		PlayerData.Load(p, 9100 + i)
		stat(p, "Money").Value = c.money
		local ok = PlayerData.Save(p, 9100 + i)
		local r = store.data["Player_" .. (9100 + i)]
		local good = ok == true
			and type(r) == "table"
			and r.Money == c.wantMoney
			and r.Money == math.floor(r.Money)
			and r.Version == DATA_VERSION
		check(checks, "save_sanitised_" .. c.name, type(r) == "table" and r.Money or -1, c.wantMoney, good)
	end

	-- corrupt stored data
	local corrupt = {
		{ name = "strings", value = { Money = "lots", Speed = "fast", Version = 2 } },
		{ name = "nan", value = { Money = 0 / 0, Speed = 0 / 0, Version = 2 } },
		{ name = "negative", value = { Money = -500, Speed = -4, Version = 2 } },
		{ name = "missing_fields", value = { Version = 2 } },
		{ name = "empty_table", value = {} },
		{ name = "not_a_table_string", value = "garbage" },
		{ name = "not_a_table_number", value = 12345 },
		{ name = "huge", value = { Money = 2e30, Speed = 1e30, Version = 2 } },
		{ name = "infinite", value = { Money = math.huge, Speed = math.huge, Version = 2 } },
	}
	for i, c in corrupt do
		local id = 9200 + i
		PlayerData.SetStore(makeStore({ ["Player_" .. id] = c.value }))
		local p = newPlayer("ServerTestDataCorrupt" .. i)
		local okc, loaded = pcall(PlayerData.Load, p, id)
		local m = val(p, "Money")
		local good = okc and m ~= nil and m >= 0 and m <= PAYOUT.MONEY_CAP and p:FindFirstChild("BaseSpeed") == nil
		if c.name ~= "huge" and c.name ~= "infinite" then
			good = good and m == 0
		end
		if c.name == "huge" then
			good = good and m == PAYOUT.MONEY_CAP -- 2e30 clamps to the 1e30 cap
		end
		check(checks, "corrupt_" .. c.name, m or -1, "valid money", good and loaded == true)
	end

	-- records written by older versions (Version 1 or no Version at all) still load: money kept, and the next save
	-- upgrades the record to the current version (DATA_VERSION); a saved Speed is kept, never read (design doc 4.13)
	local legacy = {
		{ name = "v1", value = { Money = 250, Speed = 3, Version = 1 }, wantMoney = 250 },
		{ name = "no_version", value = { Money = 250 }, wantMoney = 250 },
	}
	for i, c in legacy do
		local id = 9400 + i
		local legacyStore = makeStore({ ["Player_" .. id] = c.value })
		PlayerData.SetStore(legacyStore)
		local p = newPlayer("ServerTestDataLegacy" .. i)
		local okl, loadedl = pcall(PlayerData.Load, p, id)
		local m = val(p, "Money")
		local goodLoad = okl and loadedl == true and m == c.wantMoney and p:FindFirstChild("BaseSpeed") == nil
		check(checks, "legacy_" .. c.name .. "_loads", m or -1, c.wantMoney, goodLoad)
		local oksv = pcall(PlayerData.Save, p, id)
		local legacyRec = legacyStore.data["Player_" .. id]
		check(
			checks,
			"legacy_" .. c.name .. "_upgraded_on_save",
			type(legacyRec) == "table" and legacyRec.Version or -1,
			DATA_VERSION,
			oksv
				and type(legacyRec) == "table"
				and legacyRec.Version == DATA_VERSION
				and legacyRec.Money == c.wantMoney
				and legacyRec.Speed == c.value.Speed
		)
	end

	-- docs/SAVE_SPEC.md 2b (VERSION 11): RaceBestTimes, keyed by string track number, each a positive finite time in
	-- seconds; invalid entries are discarded and older saves load (and save) an empty table
	local bestStore = makeStore({
		Player_9450 = seeded({
			Version = 11,
			Money = 5,
			Speed = 1,
			RaceBestTimes = {
				["1"] = 42.5,
				["2"] = -3,
				["3"] = "x",
				["4"] = 0,
				["5"] = math.huge,
				abc = 5,
				["6"] = 7.25,
			},
		}),
		Player_9451 = { Version = 10, Money = 5, Speed = 1 },
	})
	PlayerData.SetStore(bestStore)
	for _, case in { { 9450, { ["1"] = 42.5, ["6"] = 7.25 }, "kept_valid" }, { 9451, {}, "older_save_empty" } } do
		local pb = newPlayer("ServerTestDataBest" .. case[1])
		PlayerData.Load(pb, case[1])
		local okb = PlayerData.Save(pb, case[1])
		local times = type(bestStore.data["Player_" .. case[1]]) == "table"
			and viewed(bestStore.data["Player_" .. case[1]]).RaceBestTimes
		local same = okb == true and type(times) == "table"
		if same then
			for k, v in times do
				if case[2][k] ~= v then
					same = false
				end
			end
			for k, v in case[2] do
				if times[k] ~= v then
					same = false
				end
			end
		end
		check(checks, "race_best_times_" .. case[3], same and 1 or 0, 1, same)
	end

	-- The stored shape written out, so the checks above are not only WorldSave against itself (docs/WORLD2_SPEC.md "Save"):
	-- World 1 at the top level, World 2 in Worlds.W2; each place loads and rewrites its own half only.
	local function shape(extra)
		local record = {
			Version = DATA_VERSION,
			Money = 5,
			Cars = { "leaf_medic", "punch_rider" },
			Equipped = "leaf_medic",
			Team = { "leaf_medic" },
			BestTrack = 3,
			RaceBestTimes = { ["1"] = 42.5 },
			Worlds = {
				W2 = {
					Equipped = "punch_rider",
					Team = { "punch_rider" },
					BestTrack = 2,
					RaceBestTimes = { ["2"] = 9.5 },
				},
			},
		}
		for key, value in extra or {} do
			record[key] = value
		end
		return record
	end
	local shapeStore = makeStore({ Player_9452 = shape() })
	PlayerData.SetStore(shapeStore)
	local pw = newPlayer("ServerTestDataWorlds")
	PlayerData.Load(pw, 9452)
	local ownTeam, ownTrack = WORLD == 2 and "punch_rider" or "leaf_medic", WORLD == 2 and 2 or 3
	local teamOk = pw:GetAttribute("Team") == ownTeam
	check(checks, "worlds_shape_team", teamOk and 1 or 0, 1, teamOk)
	check(
		checks,
		"worlds_shape_best_track",
		pw:GetAttribute("BestTrack"),
		ownTrack,
		pw:GetAttribute("BestTrack") == ownTrack
	)
	serverModule("GachaService").SetTeam(pw, { "leaf_medic", "punch_rider" })
	pw:SetAttribute("BestTrack", 7)
	local okw = PlayerData.Save(pw, 9452)
	local saved = shapeStore.data.Player_9452
	local want = WORLD == 2
			and {
				Equipped = "leaf_medic",
				Team = { "leaf_medic" },
				BestTrack = 3,
				RaceBestTimes = { ["1"] = 42.5 },
				Worlds = {
					W2 = {
						Equipped = "leaf_medic",
						Team = { "leaf_medic", "punch_rider" },
						BestTrack = 7,
						RaceBestTimes = { ["2"] = 9.5 },
					},
				},
			}
		or {
			Equipped = "leaf_medic",
			Team = { "leaf_medic", "punch_rider" },
			BestTrack = 7,
			RaceBestTimes = { ["1"] = 42.5 },
			Worlds = shape().Worlds,
		}
	for key, value in want do
		local got = saved[key]
		if key == "Worlds" then -- Checkpoint has no value here that this check names
			got = deepCopy(got)
			got.W2.Checkpoint = nil
		end
		local same = okw == true and require(script.Parent.AcceptanceSupport).same(got, value)
		check(checks, "worlds_shape_saved_" .. key, same and 1 or 0, 1, same)
	end
	PlayerData.SetStore(store)

	-- failing store: get throws
	local failStore = { sets = 0, updates = 0 }
	function failStore:GetAsync()
		error("DataStore unavailable")
	end
	function failStore:SetAsync()
		self.sets += 1
	end
	-- VERSION 8: Load is one UpdateAsync (docs/SAVE_SPEC.md section 1). Only the fake player's key counts: the real
	-- Studio player's 60 s autosave can land on this store while it is swapped in.
	function failStore:UpdateAsync(key)
		if key == PlayerData.KeyFor(9301) then
			self.updates += 1
		end
		error("DataStore unavailable")
	end
	PlayerData.SetStore(failStore)
	local pf = newPlayer("ServerTestDataFail")
	local failStarted = os.clock()
	local okf, loadedf = pcall(PlayerData.Load, pf, 9301)
	local failWaited = os.clock() - failStarted
	check(checks, "failing_load_no_throw", okf and 1 or 0, 1, okf)
	-- bb96973 (D2): a store error is asked again, LOAD_RETRIES attempts in all, waiting attempt x LOAD_RETRY_WAIT
	-- (2 s, then 4 s) between them
	check(checks, "failing_load_attempts", failStore.updates, 3, failStore.updates == 3)
	check(checks, "failing_load_backoff_waits", failWaited, 6, failWaited >= 6 - 0.05)
	check(checks, "failing_load_returns_false", loadedf == false and 1 or 0, 1, okf and loadedf == false)
	check(
		checks,
		"failing_load_flags_player",
		pf:GetAttribute("DataFailed") == true and 1 or 0,
		1,
		pf:GetAttribute("DataFailed") == true
	)
	local stats = pf:FindFirstChild("leaderstats")
	if stats and stats:FindFirstChild("Money") then
		stats.Money.Value = 777
	end
	local oks, savedf = pcall(PlayerData.Save, pf, 9301)
	check(checks, "failed_player_save_no_throw", oks and 1 or 0, 1, oks)
	check(checks, "failed_player_save_returns_false", savedf == false and 1 or 0, 1, oks and savedf == false)
	check(checks, "failed_player_save_writes_nothing", failStore.sets, 0, failStore.sets == 0)

	-- Save before the load finished (player leaves during a slow load, or Load was never run) must not
	-- overwrite the saved record with defaults.
	local guardStore = makeStore({ ["Player_9303"] = { Money = 4321, Speed = 6.5, Version = 2 } })
	PlayerData.SetStore(guardStore)
	local pEarly = newPlayer("ServerTestDataEarlySave")
	local okEarly, savedEarly = pcall(PlayerData.Save, pEarly, 9303)
	local recEarly = guardStore.data["Player_9303"]
	check(checks, "save_before_load_no_throw", okEarly and 1 or 0, 1, okEarly)
	check(checks, "save_before_load_returns_false", savedEarly == false and 1 or 0, 1, okEarly and savedEarly == false)
	check(
		checks,
		"save_before_load_keeps_record",
		type(recEarly) == "table" and recEarly.Money or -1,
		4321,
		type(recEarly) == "table" and recEarly.Money == 4321 and recEarly.Speed == 6.5
	)

	-- failing store: set throws
	-- (VERSION 8: Save is one UpdateAsync, so that call throws too once the load is done)
	local setFail = makeStore()
	local writesFail = false
	local workingUpdate = setFail.UpdateAsync
	function setFail:SetAsync()
		error("write throttled")
	end
	function setFail:UpdateAsync(key, transform)
		if writesFail then
			error("write throttled")
		end
		return workingUpdate(self, key, transform)
	end
	PlayerData.SetStore(setFail)
	local pss = newPlayer("ServerTestDataSetFail")
	PlayerData.Load(pss, 9302)
	writesFail = true
	local oks2, saved2 = pcall(PlayerData.Save, pss, 9302)
	check(checks, "set_error_save_no_throw", oks2 and 1 or 0, 1, oks2)
	check(checks, "set_error_save_returns_false", saved2 == false and 1 or 0, 1, oks2 and saved2 == false)

	-- retired: SpeedStat / AddSpeed rules (no Speed stat, design doc 4.13, owner 2026-11-01)

	-- Version 3: the character gacha state (Cars, Equipped, Rolls, StatAlloc) is saved and loaded through GachaService.
	local GachaService = serverModule("GachaService")
	local gachaApiOk = GachaService ~= nil
		and type(GachaService.Setup) == "function"
		and type(GachaService.Grant) == "function"
		and type(GachaService.Equip) == "function"
		and type(GachaService.Allocate) == "function"
		and type(GachaService.Roll) == "function"
		and type(GachaService.Snapshot) == "function"
		and type(GachaService.Apply) == "function"
		and type(GachaService.UniqueCount) == "function"
		and type(GachaService.FreePoints) == "function"
	check(checks, "data_gacha_api_exists", gachaApiOk and 1 or 0, 1, gachaApiOk)
	if gachaApiOk then
		local okG, errG = pcall(function()
			local function sameMap(a, b)
				if type(a) ~= "table" or type(b) ~= "table" then
					return false
				end
				for k, v in a do
					if b[k] ~= v then
						return false
					end
				end
				for k, v in b do
					if a[k] ~= v then
						return false
					end
				end
				return true
			end
			local zeroAlloc = { Speed = 0, Money = 0, Luck = 0, Stamina = 0 } -- Workshop point retired (design doc 4.19)
			-- Snapshot().Cars / saved Cars: an array of owned ids, sorted ascending, no duplicates
			local function isIdArray(t)
				if type(t) ~= "table" then
					return false
				end
				local n = 0
				for _ in t do
					n += 1
				end
				if n ~= #t then
					return false
				end
				for i, id in t do
					if type(id) ~= "string" or (i > 1 and not (t[i - 1] < id)) then
						return false
					end
				end
				return true
			end
			local function hasId(t, id)
				return type(t) == "table" and table.find(t, id) ~= nil
			end

			-- round trip
			local gStore = makeStore()
			PlayerData.SetStore(gStore)
			local g1 = newPlayer("ServerTestDataGacha1")
			PlayerData.Load(g1, 9501)
			GachaService.Grant(g1, "leaf_medic")
			GachaService.Grant(g1, "leaf_copycat")
			GachaService.Grant(g1, "leaf_copycat")
			GachaService.Grant(g1, "db_tyrant")
			GachaService.Roll(g1, Random.new(5))
			GachaService.Roll(g1, Random.new(6))
			GachaService.Equip(g1, "leaf_copycat")
			GachaService.Allocate(g1, "Speed")
			local snap1 = GachaService.Snapshot(g1)
			local snapOk = type(snap1) == "table"
				and type(snap1.Cars) == "table"
				and snap1.Equipped == "leaf_copycat"
				and snap1.Rolls == 2
				and type(snap1.StatAlloc) == "table"
				and sameMap(snap1.StatAlloc, { Speed = 1, Money = 0, Luck = 0, Stamina = 0 })
				and isIdArray(snap1.Cars)
				and hasId(snap1.Cars, "leaf_copycat")
				and hasId(snap1.Cars, "leaf_medic")
				and hasId(snap1.Cars, "db_tyrant")
				and not hasId(snap1.Cars, "starter")
			check(checks, "gacha_snapshot_shape", snapOk and 1 or 0, 1, snapOk)
			local savedG = PlayerData.Save(g1, 9501)
			local recG = viewed(gStore.data["Player_9501"])
			local recOk = savedG == true
				and type(recG) == "table"
				and recG.Version == DATA_VERSION
				and type(snap1) == "table"
				and isIdArray(recG.Cars)
				and sameMap(recG.Cars, snap1.Cars)
				and recG.Equipped == "leaf_copycat"
				and recG.Rolls == 2
				and sameMap(recG.StatAlloc, snap1.StatAlloc)
			check(checks, "v3_save_has_gacha_fields", type(recG) == "table" and recG.Version or -1, DATA_VERSION, recOk)
			local g2 = newPlayer("ServerTestDataGacha2")
			PlayerData.Load(g2, 9501)
			local snap2 = GachaService.Snapshot(g2)
			local rtOk = type(snap1) == "table"
				and type(snap2) == "table"
				and sameMap(snap2.Cars, snap1.Cars)
				and snap2.Equipped == "leaf_copycat"
				and snap2.Rolls == 2
				and sameMap(snap2.StatAlloc, snap1.StatAlloc)
			check(checks, "v3_roundtrip_snapshot", rtOk and 1 or 0, 1, rtOk)
			local attrOk = g2:GetAttribute("EquippedCharacter") == "leaf_copycat"
				and g2:GetAttribute("Rolls") == 2
				and g2:GetAttribute("Alloc_Speed") == 1
				and g2:GetAttribute("StatPoints") == GachaService.FreePoints(g2)
				and g2:FindFirstChild("GachaData") ~= nil
				and g2.GachaData:FindFirstChild("leaf_copycat") ~= nil
				and g2.GachaData.leaf_copycat:IsA("StringValue")
				and g2.GachaData.leaf_copycat.Value == "leaf_copycat"
				and g2.GachaData.leaf_copycat:GetAttribute("Count") == nil
				and #g2.GachaData:GetChildren() == #snap1.Cars
			check(checks, "v3_roundtrip_attributes", attrOk and 1 or 0, 1, attrOk)

			-- a v2 save (no gacha fields) loads with the starter character, no characters, zero allocation; money kept
			PlayerData.SetStore(makeStore({ ["Player_9502"] = { Money = 50, Speed = 3, Version = 2 } }))
			local g3 = newPlayer("ServerTestDataGachaV2")
			local okV2 = PlayerData.Load(g3, 9502)
			local s3 = GachaService.Snapshot(g3)
			local v2Ok = okV2 == true
				and val(g3, "Money") == 50
				and type(s3) == "table"
				and s3.Equipped == "starter"
				and sameMap(s3.Cars, {})
				and s3.Rolls == 0
				and sameMap(s3.StatAlloc, zeroAlloc)
				and g3:GetAttribute("EquippedCharacter") == "starter"
				and g3:GetAttribute("StatPoints") == 0
			check(checks, "v2_save_loads_gacha_defaults", v2Ok and 1 or 0, 1, v2Ok)

			-- cleaning on load (via PlayerData) and via Apply directly
			local function loadV3(id, name, record)
				record.Version = 3
				PlayerData.SetStore(makeStore({ ["Player_" .. id] = seeded(record) }))
				local pv3 = newPlayer(name)
				local okl = PlayerData.Load(pv3, id)
				return pv3, okl, GachaService.Snapshot(pv3)
			end
			-- 3 unique = 1 earned point, 4 allocated: the retired Workshop point is dropped (design doc 4.19), then
			-- Money, Luck are trimmed -> Speed 1 left
			local pa, okA, sa = loadV3(9503, "ServerTestDataGachaOver1", {
				Cars = { "leaf_copycat", "sea_navigator", "leaf_medic" },
				Equipped = "leaf_medic",
				Rolls = 4,
				StatAlloc = { Speed = 1, Money = 1, Luck = 1, Workshop = 1 },
			})
			local overOk = okA == true
				and type(sa) == "table"
				and sameMap(sa.StatAlloc, { Speed = 1, Money = 0, Luck = 0, Stamina = 0 })
				and GachaService.FreePoints(pa) == 0
				and pa:GetAttribute("StatPoints") == 0
				and pa:GetAttribute("Alloc_Workshop") == nil
			check(checks, "over_allocation_trimmed", overOk and 1 or 0, 1, overOk)
			-- 6 unique = 2 earned, 3 allocated: only the retired Workshop point goes (refunded, design doc 4.19)
			local pb, okB, sb = loadV3(9504, "ServerTestDataGachaOver2", {
				Cars = { "leaf_copycat", "leaf_crow", "leaf_hero", "sea_navigator", "db_tyrant", "leaf_medic" },
				Equipped = "starter",
				Rolls = 6,
				StatAlloc = { Speed = 0, Money = 1, Luck = 1, Workshop = 1 },
			})
			local over2Ok = okB == true
				and type(sb) == "table"
				and sameMap(sb.StatAlloc, { Speed = 0, Money = 1, Luck = 1, Stamina = 0 })
				and GachaService.FreePoints(pb) == 0
			check(checks, "over_allocation_trim_order", over2Ok and 1 or 0, 1, over2Ok)
			-- Equipped not owned -> starter; owned kept
			local _, _, sc = loadV3(9505, "ServerTestDataGachaEq1", {
				Cars = { "leaf_medic" },
				Equipped = "leaf_hero",
				Rolls = 1,
				StatAlloc = zeroAlloc,
			})
			local _, _, sd = loadV3(9506, "ServerTestDataGachaEq2", {
				Cars = { "leaf_medic" },
				Equipped = "not_a_real_car",
				Rolls = 1,
				StatAlloc = zeroAlloc,
			})
			local pe, _, se = loadV3(9507, "ServerTestDataGachaEq3", {
				Cars = { "leaf_medic" },
				Equipped = "leaf_medic",
				Rolls = 1,
				StatAlloc = zeroAlloc,
			})
			local eqOk = type(sc) == "table"
				and sc.Equipped == "starter"
				and type(sd) == "table"
				and sd.Equipped == "starter"
			check(checks, "unowned_equipped_reset_to_starter", eqOk and 1 or 0, 1, eqOk)
			check(
				checks,
				"owned_equipped_kept",
				type(se) == "table" and se.Equipped == "leaf_medic" and 1 or 0,
				1,
				type(se) == "table"
					and se.Equipped == "leaf_medic"
					and pe:GetAttribute("EquippedCharacter") == "leaf_medic"
			)
			-- unknown ids are kept (a removed character is not wiped) but do not count
			local pu, _, su = loadV3(9508, "ServerTestDataGachaUnknown", {
				Cars = { "retired_car", "leaf_medic" },
				Equipped = "starter",
				Rolls = 5,
				StatAlloc = zeroAlloc,
			})
			local unkOk = type(su) == "table"
				and type(su.Cars) == "table"
				and sameMap(su.Cars, { "leaf_medic", "retired_car" })
				and GachaService.UniqueCount(pu) == 1
			check(checks, "unknown_ids_preserved", unkOk and 1 or 0, 1, unkOk)
			local okUs = PlayerData.Save(pu, 9508)
			local sus = GachaService.Snapshot(pu)
			check(
				checks,
				"unknown_ids_survive_save",
				okUs == true and type(sus) == "table" and hasId(sus.Cars, "retired_car") and 1 or 0,
				1,
				okUs == true and type(sus) == "table" and hasId(sus.Cars, "retired_car")
			)
			-- legacy map form from earlier v3 saves: number > 0 or true = owned; 0, negative or false = not owned
			local pl3, okL, sl = loadV3(9509, "ServerTestDataGachaLegacyMap", {
				Cars = { leaf_copycat = 3, leaf_medic = 0, leaf_hero = true, leaf_crow = -1, db_tyrant = false },
				Equipped = "starter",
				Rolls = 3,
				StatAlloc = zeroAlloc,
			})
			local legacyOk = okL == true
				and type(sl) == "table"
				and isIdArray(sl.Cars)
				and sameMap(sl.Cars, { "leaf_copycat", "leaf_hero" })
				and GachaService.UniqueCount(pl3) == 2
				and owns(pl3, "leaf_copycat")
				and owns(pl3, "leaf_hero")
				and not owns(pl3, "leaf_medic")
				and not owns(pl3, "leaf_crow")
				and not anyCountAttribute(pl3)
			check(checks, "legacy_map_characters_load", legacyOk and 1 or 0, 1, legacyOk)
			-- array form is cleaned: duplicates, non-strings, ids over 64 chars and "starter" dropped
			local pc, okC, sk = loadV3(9511, "ServerTestDataGachaArray", {
				Cars = {
					"leaf_medic",
					"leaf_copycat",
					"leaf_medic",
					5,
					true,
					"starter",
					string.rep("x", 65),
					"leaf_copycat",
				},
				Equipped = "starter",
				Rolls = 3,
				StatAlloc = zeroAlloc,
			})
			local arrayOk = okC == true
				and type(sk) == "table"
				and isIdArray(sk.Cars)
				and sameMap(sk.Cars, { "leaf_copycat", "leaf_medic" })
				and GachaService.UniqueCount(pc) == 2
				and entriesNamed(pc, "leaf_medic") == 1
				and entriesNamed(pc, "starter") == 0
				and ownedUnique(pc) == 2
			check(checks, "array_characters_cleaned", arrayOk and 1 or 0, 1, arrayOk)
			-- Apply directly: junk input gives defaults, never an error
			local applyOk = true
			for i, junk in { "garbage", 12345, true } do
				local pj = newPlayer("ServerTestDataGachaJunk" .. i)
				GachaService.Setup(pj)
				local okj = pcall(GachaService.Apply, pj, junk)
				local sj = GachaService.Snapshot(pj)
				if
					not okj
					or type(sj) ~= "table"
					or sj.Equipped ~= "starter"
					or not sameMap(sj.Cars, {})
					or sj.Rolls ~= 0
					or not sameMap(sj.StatAlloc, zeroAlloc)
				then
					applyOk = false
				end
			end
			local pn = newPlayer("ServerTestDataGachaNil")
			GachaService.Setup(pn)
			local okn = pcall(GachaService.Apply, pn, nil)
			local sn = GachaService.Snapshot(pn)
			applyOk = applyOk and okn and type(sn) == "table" and sn.Equipped == "starter"
			check(checks, "apply_junk_is_defaults", applyOk and 1 or 0, 1, applyOk)
			-- Apply -> Snapshot keeps unknown ids
			local pk = newPlayer("ServerTestDataGachaApply")
			GachaService.Setup(pk)
			GachaService.Apply(pk, {
				Cars = { "old_car_v1", "leaf_copycat" },
				Equipped = "leaf_copycat",
				Rolls = 9,
				StatAlloc = zeroAlloc,
			})
			local sp = GachaService.Snapshot(pk)
			local applyKeepOk = type(sp) == "table"
				and isIdArray(sp.Cars)
				and sameMap(sp.Cars, { "leaf_copycat", "old_car_v1" })
				and sp.Equipped == "leaf_copycat"
				and sp.Rolls == 9
			check(checks, "apply_snapshot_keeps_unknown_ids", applyKeepOk and 1 or 0, 1, applyKeepOk)

			-- still never writes before the load finished: a v3 record is left alone
			local v3Rec = {
				Money = 10,
				Speed = 1,
				Version = 3,
				Cars = { "leaf_crow" },
				Equipped = "leaf_crow",
				Rolls = 99,
				StatAlloc = zeroAlloc,
			}
			local guard3 = makeStore({ ["Player_9510"] = v3Rec })
			PlayerData.SetStore(guard3)
			local pEarly3 = newPlayer("ServerTestDataGachaEarly")
			GachaService.Setup(pEarly3)
			local okE3, savedE3 = pcall(PlayerData.Save, pEarly3, 9510)
			local r3 = guard3.data["Player_9510"]
			local keptOk = okE3
				and savedE3 == false
				and guard3.sets == 0
				and type(r3) == "table"
				and r3.Rolls == 99
				and r3.Equipped == "leaf_crow"
				and type(r3.Cars) == "table"
				and r3.Cars[1] == "leaf_crow"
			check(checks, "v3_save_before_load_keeps_record", keptOk and 1 or 0, 1, keptOk)
		end)
		if not okG then
			check(checks, "data_gacha_no_error", 0, tostring(errG), false)
		end
	end

	-- Version 4 (2026-10-06): the upgrade tree (Upgrades = sorted owned tile ids, BestTrack, TurboCount; through
	-- Server/UpgradeService Snapshot/Apply) is saved. docs/UPGRADE_TREE_DESIGN.md "Data and save" + "Phase 2 plan" step 7.
	-- A version-3 save loads with TurboCount = Rolls % 10, BestTrack 0, no tiles. The workshop level is retired
	-- (Dojos removed, design doc 4.43): VERSION 19 refunds it once (data_workshop_refund_* below).
	local UpgradeService = serverModule("UpgradeService")
	local v4ApiOk = gachaApiOk
		and UpgradeService ~= nil
		and type(UpgradeService.Setup) == "function"
		and type(UpgradeService.Owned) == "function"
		and type(UpgradeService.Snapshot) == "function"
		and type(UpgradeService.Apply) == "function"
	check(checks, "data_v4_api_exists", v4ApiOk and 1 or 0, 1, v4ApiOk)
	if v4ApiOk then
		local okV4, errV4 = pcall(function()
			local function sameArray(a, b)
				if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then
					return false
				end
				local n = 0
				for _ in a do
					n += 1
				end
				if n ~= #a then
					return false
				end
				for i, v in b do
					if a[i] ~= v then
						return false
					end
				end
				return true
			end
			local function upg(p)
				local ok, snap = pcall(UpgradeService.Snapshot, p)
				return ok and type(snap) == "table" and snap or nil
			end
			local function tileNames(p)
				local f = p:FindFirstChild("Upgrades")
				local names = {}
				if f then
					for _, v in f:GetChildren() do
						if v:IsA("StringValue") and v.Value == v.Name then
							table.insert(names, v.Name)
						else
							table.insert(names, "<bad:" .. v.Name .. ">")
						end
					end
				end
				table.sort(names)
				return f ~= nil, names
			end
			-- round trip through the store
			local wantTiles = { "luck_1", "luck_2", "money_1", "retired_tile" } -- sorted; retired_tile = unknown id, kept
			local st = makeStore()
			PlayerData.SetStore(st)
			local u1 = newPlayer("ServerTestDataV4A")
			PlayerData.Load(u1, 9601)
			UpgradeService.Apply(u1, {
				Upgrades = { "money_1", "luck_2", "retired_tile", "luck_1" },
				BestTrack = 2,
				TurboCount = 7,
			})
			local saved4 = PlayerData.Save(u1, 9601)
			local rec4 = viewed(st.data["Player_9601"])
			local recOk = saved4 == true
				and type(rec4) == "table"
				and rec4.Version == DATA_VERSION
				and sameArray(rec4.Upgrades, wantTiles)
				and rec4.BestTrack == 2
				and rec4.TurboCount == 7
				and rec4.WorkshopLevel == nil
			check(checks, "v4_save_has_upgrade_fields", type(rec4) == "table" and 1 or 0, 1, recOk)
			local u2 = newPlayer("ServerTestDataV4B")
			PlayerData.Load(u2, 9601)
			local s2 = upg(u2)
			local hasFolder, names2 = tileNames(u2)
			local okOwned, owned2 = pcall(UpgradeService.Owned, u2)
			local rtOk = s2 ~= nil
				and sameArray(s2.Upgrades, wantTiles)
				and s2.BestTrack == 2
				and s2.TurboCount == 7
				and u2:GetAttribute("BestTrack") == 2
				and u2:GetAttribute("TurboCount") == 7
				and hasFolder
				and sameArray(names2, wantTiles)
				and okOwned
				and type(owned2) == "table"
				and owned2.start == true
				and owned2.luck_2 == true
				and owned2.money_1 == true
			check(checks, "v4_roundtrip_upgrades", rtOk and 1 or 0, 1, rtOk)

			-- a version-3 save loads: TurboCount = Rolls % 10, BestTrack 0, no tiles; the next save is the current version
			local v3Bad = 0
			for i, c in { { rolls = 23, turbo = 3 }, { rolls = 30, turbo = 0 }, { rolls = 9, turbo = 9 } } do
				local id = 9610 + i
				local st3 = makeStore({
					["Player_" .. id] = {
						Money = 40,
						Speed = 2,
						Version = 3,
						Cars = { "leaf_medic" },
						Equipped = "starter",
						Rolls = c.rolls,
						StatAlloc = { Speed = 0, Money = 0, Luck = 0, Stamina = 0 },
					},
				})
				PlayerData.SetStore(st3)
				local u3 = newPlayer("ServerTestDataV4FromV3_" .. i)
				local ok3 = PlayerData.Load(u3, id)
				local s3 = upg(u3)
				local _, names3 = tileNames(u3)
				local loadOk = ok3 == true
					and val(u3, "Money") == 40
					and u3:GetAttribute("Rolls") == c.rolls
					and u3:GetAttribute("TurboCount") == c.turbo
					and u3:GetAttribute("BestTrack") == 0
					and #names3 == 0
					and u3:GetAttribute("WorkshopLevel") == nil
					and s3 ~= nil
					and sameArray(s3.Upgrades, {})
					and s3.BestTrack == 0
					and s3.TurboCount == c.turbo
				local saved3 = PlayerData.Save(u3, id)
				local r3 = viewed(st3.data["Player_" .. id])
				local upOk = saved3 == true
					and type(r3) == "table"
					and r3.Version == DATA_VERSION
					and r3.TurboCount == c.turbo
					and r3.BestTrack == 0
					and sameArray(r3.Upgrades, {})
					and r3.WorkshopLevel == nil
					and r3.Rolls == c.rolls
				if not (loadOk and upOk) then
					v3Bad += 1
				end
			end
			check(checks, "v3_save_loads_v4_defaults", v3Bad, 0, v3Bad == 0)
			-- a v4 record's own TurboCount wins over Rolls % 10
			PlayerData.SetStore(makeStore({
				["Player_9620"] = { Money = 0, Speed = 0, Version = DATA_VERSION, Rolls = 23, TurboCount = 5 },
			}))
			local u4 = newPlayer("ServerTestDataV4Turbo")
			PlayerData.Load(u4, 9620)
			check(
				checks,
				"v4_turbo_count_not_derived",
				tonumber(u4:GetAttribute("TurboCount")) or -1,
				5,
				u4:GetAttribute("TurboCount") == 5
			)

			-- junk upgrade fields load as a fresh tree, never an error
			PlayerData.SetStore(makeStore({
				["Player_9650"] = {
					Money = 0,
					Speed = 0,
					Version = DATA_VERSION,
					Upgrades = "garbage",
					BestTrack = -5,
					TurboCount = 0 / 0,
				},
			}))
			local uJ = newPlayer("ServerTestDataV4Junk")
			local okJ, loadedJ = pcall(PlayerData.Load, uJ, 9650)
			local sJ = upg(uJ)
			local junkOk = okJ
				and loadedJ == true
				and sJ ~= nil
				and sameArray(sJ.Upgrades, {})
				and sJ.BestTrack == 0
				and sJ.TurboCount == 0
				and uJ:GetAttribute("BestTrack") == 0
				and uJ:GetAttribute("TurboCount") == 0
			check(checks, "v4_junk_upgrade_fields_are_defaults", junkOk and 1 or 0, 1, junkOk)

			-- never writes before the load finished: a v4 record is left alone
			local v4Rec = {
				Money = 10,
				Speed = 1,
				Version = DATA_VERSION,
				Upgrades = { "money_1" },
				BestTrack = 2,
				TurboCount = 4,
			}
			local guard4 = makeStore({ ["Player_9660"] = v4Rec })
			PlayerData.SetStore(guard4)
			local uE = newPlayer("ServerTestDataV4Early")
			pcall(UpgradeService.Setup, uE)
			local okE4, savedE4 = pcall(PlayerData.Save, uE, 9660)
			local rE = guard4.data["Player_9660"]
			local keep4 = okE4
				and savedE4 == false
				and guard4.sets == 0
				and type(rE) == "table"
				and rE.BestTrack == 2
				and type(rE.Upgrades) == "table"
				and rE.Upgrades[1] == "money_1"
			check(checks, "v4_save_before_load_keeps_record", keep4 and 1 or 0, 1, keep4)
		end)
		if not okV4 then
			check(checks, "data_v4_no_error", 0, tostring(errV4), false)
		end
	end

	-- Version 8 (owner 2026-10-12, docs/SAVE_SPEC.md sections 1 and 2): session-locked saves (Load and Save are one
	-- UpdateAsync each, the record carries Lock = { Id, At }), MoneyEarned and DuelWins. Every number below is from
	-- that spec. The two refused-load cases wait in real time (LOAD_RETRY_WAIT): about 6 s for this section.
	local LOCK_TIMEOUT, LOAD_RETRIES, LOAD_RETRY_WAIT = 120, 3, 2
	check(
		checks,
		"lock_timeout_120",
		tonumber(PlayerData.LOCK_TIMEOUT) or -1,
		LOCK_TIMEOUT,
		PlayerData.LOCK_TIMEOUT == LOCK_TIMEOUT
	)
	check(
		checks,
		"load_retries_3",
		tonumber(PlayerData.LOAD_RETRIES) or -1,
		LOAD_RETRIES,
		PlayerData.LOAD_RETRIES == LOAD_RETRIES
	)
	check(
		checks,
		"load_retry_wait_2",
		tonumber(PlayerData.LOAD_RETRY_WAIT) or -1,
		LOAD_RETRY_WAIT,
		PlayerData.LOAD_RETRY_WAIT == LOAD_RETRY_WAIT
	)
	-- bb96973 (D2): a held lock is waited out up to LOCK_WAIT, by default LOCK_TIMEOUT
	check(
		checks,
		"lock_wait_default_is_lock_timeout",
		tonumber(PlayerData.LOCK_WAIT) or -1,
		LOCK_TIMEOUT,
		PlayerData.LOCK_WAIT == LOCK_TIMEOUT
	)
	local v8ApiOk = type(PlayerData.SessionId) == "function"
		and type(PlayerData.SetSessionId) == "function"
		and type(PlayerData.SetClock) == "function"
		and type(Money.Award) == "function"
	check(checks, "data_v8_api_exists", v8ApiOk and 1 or 0, 1, v8ApiOk)
	if v8ApiOk then
		local okV8, errV8 = pcall(function()
			local function flag(name, ok)
				check(checks, name, ok == true and 1 or 0, 1, ok == true)
			end
			local SESSION_A, SESSION_B = "ServerTestSessionA", "ServerTestSessionB"
			local T = 1790000000
			local now = T
			PlayerData.SetClock(function()
				return now
			end)
			local function lockIs(record, id, at)
				return type(record) == "table"
					and type(record.Lock) == "table"
					and record.Lock.Id == id
					and record.Lock.At == at
			end
			local function withoutLock(record)
				local copy = deepCopy(record)
				if type(copy) == "table" then
					copy.Lock = nil
				end
				return copy
			end

			-- SessionId: a stable non-empty string by default (game.JobId, or one GUID per server in Studio)
			PlayerData.SetSessionId(nil)
			local okD, d1 = pcall(PlayerData.SessionId)
			local _, d2 = pcall(PlayerData.SessionId)
			flag("session_id_default_stable_string", okD and type(d1) == "string" and #d1 > 0 and d1 == d2)
			PlayerData.SetSessionId(SESSION_A)
			flag("set_session_id_overrides", PlayerData.SessionId() == SESSION_A)
			PlayerData.SetSessionId(nil)
			flag("set_session_id_nil_restores_default", PlayerData.SessionId() == d1)
			PlayerData.SetSessionId(SESSION_A)

			-- Load: one UpdateAsync that writes the lock; a missing record becomes { Lock = ... }
			local sNew = makeStore()
			PlayerData.SetStore(sNew)
			local pNew = newPlayer("ServerTestDataV8New")
			local loadedNew = PlayerData.Load(pNew, 9801)
			local recNew = sNew.data["Player_9801"]
			flag("load_writes_lock_on_new_record", loadedNew == true and lockIs(recNew, SESSION_A, T))
			flag("load_new_record_is_lock_only", type(recNew) == "table" and deepEqual(withoutLock(recNew), {}))
			check(
				checks,
				"load_is_one_update_async",
				sNew.updates,
				1,
				sNew.updates == 1 and sNew.plainSets == 0 and sNew.sets == 1
			)

			-- an existing (older-version) record is written back unchanged plus the lock
			local original = { Money = 640, Speed = 12.5, Version = 7, Mystery = { Keep = "yes" } }
			local sOld = makeStore({ ["Player_9802"] = deepCopy(original) })
			PlayerData.SetStore(sOld)
			local pOld = newPlayer("ServerTestDataV8Old")
			local loadedOld = PlayerData.Load(pOld, 9802)
			local recOld = sOld.data["Player_9802"]
			flag(
				"load_writes_lock_on_existing_record",
				loadedOld == true and lockIs(recOld, SESSION_A, T) and val(pOld, "Money") == 640
			)
			flag("load_keeps_every_other_field", type(recOld) == "table" and deepEqual(withoutLock(recOld), original))

			-- Save: one UpdateAsync that refreshes Lock.At (and upgrades the record to the current version)
			now = T + 30
			local updatesBefore = sOld.updates
			local savedOld = PlayerData.Save(pOld, 9802)
			recOld = sOld.data["Player_9802"]
			flag(
				"save_refreshes_lock_at",
				savedOld == true
					and lockIs(recOld, SESSION_A, T + 30)
					and recOld.Version == DATA_VERSION
					and recOld.Money == 640
			)
			check(
				checks,
				"save_is_one_update_async",
				sOld.updates - updatesBefore,
				1,
				sOld.updates == updatesBefore + 1 and sOld.plainSets == 0
			)

			-- Save after another server took the lock: returns false and writes nothing
			sOld.data["Player_9802"].Lock = { Id = SESSION_B, At = now }
			local takenSnapshot = deepCopy(sOld.data["Player_9802"])
			local setsBefore = sOld.sets
			stat(pOld, "Money").Value = 999
			local okLost, savedLost = pcall(PlayerData.Save, pOld, 9802)
			flag("save_refused_when_lock_lost", okLost and savedLost == false)
			flag(
				"save_refused_writes_nothing",
				sOld.sets == setsBefore and deepEqual(sOld.data["Player_9802"], takenSnapshot)
			)
			-- ... but a lock of another server that timed out (clock - At = LOCK_TIMEOUT, no longer < it) is dead
			sOld.data["Player_9802"].Lock = { Id = SESSION_B, At = now - LOCK_TIMEOUT }
			local savedDead = PlayerData.Save(pOld, 9802)
			recOld = sOld.data["Player_9802"]
			flag(
				"save_takes_timed_out_lock",
				savedDead == true and lockIs(recOld, SESSION_A, now) and recOld.Money == 999
			)

			-- Release: Save(player, userId, true) writes the payload with Lock = nil; another server loads at once
			local savedRelease = PlayerData.Save(pOld, 9802, true)
			recOld = sOld.data["Player_9802"]
			flag(
				"release_save_writes_payload_without_lock",
				savedRelease == true
					and type(recOld) == "table"
					and recOld.Lock == nil
					and recOld.Money == 999
					and recOld.Version == DATA_VERSION
			)
			PlayerData.SetSessionId(SESSION_B)
			updatesBefore = sOld.updates
			local pHop = newPlayer("ServerTestDataV8Hop")
			local loadedHop = PlayerData.Load(pHop, 9802)
			flag(
				"released_record_loads_on_other_server",
				loadedHop == true
					and val(pHop, "Money") == 999
					and lockIs(sOld.data["Player_9802"], SESSION_B, now)
					and sOld.updates == updatesBefore + 1
			)
			PlayerData.SetSessionId(SESSION_A)

			-- a lock held by the SAME session id loads fine and is refreshed
			local sSame = makeStore({
				["Player_9803"] = { Money = 5, Speed = 1, Version = 8, Lock = { Id = SESSION_A, At = now - 5 } },
			})
			PlayerData.SetStore(sSame)
			local pSame = newPlayer("ServerTestDataV8Same")
			local loadedSame = PlayerData.Load(pSame, 9803)
			flag(
				"same_session_lock_loads",
				loadedSame == true
					and val(pSame, "Money") == 5
					and lockIs(sSame.data["Player_9803"], SESSION_A, now)
					and sSame.updates == 1
			)

			-- MoneyEarned (lifetime Money earned) and DuelWins: missing = 0
			local sStat = makeStore()
			PlayerData.SetStore(sStat)
			local m1 = newPlayer("ServerTestDataV8Earned")
			PlayerData.Load(m1, 9810)
			check(
				checks,
				"money_earned_missing_is_0",
				tonumber(m1:GetAttribute("MoneyEarned")) or -1,
				0,
				m1:GetAttribute("MoneyEarned") == 0
			)
			check(
				checks,
				"duel_wins_missing_is_0",
				tonumber(m1:GetAttribute("DuelWins")) or -1,
				0,
				m1:GetAttribute("DuelWins") == 0
			)
			-- Award adds what it actually paid (7.9 pays $7)
			Money.Award(m1, 250)
			Money.Award(m1, 7.9)
			local earned = m1:GetAttribute("MoneyEarned")
			check(
				checks,
				"award_raises_money_earned_by_paid_amount",
				tonumber(earned) or -1,
				257,
				earned == 257 and val(m1, "Money") == 257
			)
			for _, bad in { 0, -5, 0 / 0, 0.4, "9" } do
				pcall(Money.Award, m1, bad)
			end
			flag("rejected_award_keeps_money_earned", m1:GetAttribute("MoneyEarned") == 257 and val(m1, "Money") == 257)
			stat(m1, "Money").Value -= 200 -- spending
			check(
				checks,
				"spending_keeps_money_earned",
				tonumber(m1:GetAttribute("MoneyEarned")) or -1,
				257,
				m1:GetAttribute("MoneyEarned") == 257 and val(m1, "Money") == 57
			)
			local pBare = newPlayer("ServerTestDataV8BareAward")
			pcall(Money.Award, pBare, 30)
			check(
				checks,
				"award_without_attribute_starts_at_0",
				tonumber(pBare:GetAttribute("MoneyEarned")) or -1,
				30,
				pBare:GetAttribute("MoneyEarned") == 30
			)
			-- MoneyEarned capped at 1e30 (owner 2026-10-27, same cap as Money; was 1e15)
			pBare:SetAttribute("MoneyEarned", 2e12)
			pcall(Money.Award, pBare, 5)
			local aboveOld = pBare:GetAttribute("MoneyEarned")
			pBare:SetAttribute("MoneyEarned", PAYOUT.MONEY_CAP - 3)
			pcall(Money.Award, pBare, 10)
			local atCap = pBare:GetAttribute("MoneyEarned")
			check(
				checks,
				"money_earned_cap_is_1e30",
				tonumber(atCap) or -1,
				PAYOUT.MONEY_CAP,
				aboveOld == 2e12 + 5 and atCap == PAYOUT.MONEY_CAP
			)
			-- saved and loaded
			m1:SetAttribute("DuelWins", 4)
			local savedStat = PlayerData.Save(m1, 9810)
			local recStat = sStat.data["Player_9810"]
			flag(
				"v8_save_has_money_earned_and_duel_wins",
				savedStat == true
					and type(recStat) == "table"
					and recStat.Version == DATA_VERSION
					and recStat.Money == 57
					and recStat.MoneyEarned == 257
					and recStat.DuelWins == 4
			)
			local m2 = newPlayer("ServerTestDataV8EarnedB")
			PlayerData.Load(m2, 9810)
			flag(
				"v8_roundtrip_money_earned_and_duel_wins",
				m2:GetAttribute("MoneyEarned") == 257 and m2:GetAttribute("DuelWins") == 4 and val(m2, "Money") == 57
			)
			-- integers >= 0, MoneyEarned capped like Money (1e30, owner 2026-10-27; was 1e15): on save ...
			local saveBad = 0
			for _, c in
				{
					{ 2e30, 5, PAYOUT.MONEY_CAP, PAYOUT.MONEY_CAP, 5, 5 },
					{ 2e12, 5, 2e12, 2e12, 5, 5 },
					{ -5, -3, 0, 0, 0, 0 },
					{ 12.7, 2.6, 12, 13, 2, 3 },
					{ 0 / 0, 0 / 0, 0, 0, 0, 0 },
				}
			do
				m1:SetAttribute("MoneyEarned", c[1])
				m1:SetAttribute("DuelWins", c[2])
				local okS = PlayerData.Save(m1, 9810)
				local r = sStat.data["Player_9810"]
				local me, dw = type(r) == "table" and r.MoneyEarned, type(r) == "table" and r.DuelWins
				if
					okS ~= true
					or type(me) ~= "number"
					or type(dw) ~= "number"
					or me ~= math.floor(me)
					or dw ~= math.floor(dw)
					or me < c[3]
					or me > c[4]
					or dw < c[5]
					or dw > c[6]
				then
					saveBad += 1
				end
			end
			check(checks, "v8_fields_sanitised_on_save", saveBad, 0, saveBad == 0)
			-- ... and on load
			local loadBad = 0
			for i, c in
				{
					{ { MoneyEarned = "lots", DuelWins = "many" }, 0, 0 },
					{ { MoneyEarned = -5, DuelWins = -3 }, 0, 0 },
					{ { MoneyEarned = 0 / 0, DuelWins = 0 / 0 }, 0, 0 },
					{ { MoneyEarned = 2e30, DuelWins = 6 }, PAYOUT.MONEY_CAP, 6 },
					{ { MoneyEarned = 2e12, DuelWins = 6 }, 2e12, 6 },
					{ { Money = 9, Version = 7 }, 0, 0 },
				}
			do
				local id = 9820 + i
				PlayerData.SetStore(makeStore({ ["Player_" .. id] = c[1] }))
				local pc = newPlayer("ServerTestDataV8Clean" .. i)
				local okC, loadedC = pcall(PlayerData.Load, pc, id)
				if
					not okC
					or loadedC ~= true
					or pc:GetAttribute("MoneyEarned") ~= c[2]
					or pc:GetAttribute("DuelWins") ~= c[3]
				then
					loadBad += 1
				end
			end
			check(checks, "v8_fields_sanitised_on_load", loadBad, 0, loadBad == 0)

			-- A record locked by ANOTHER session with a fresh lock (clock - At = LOCK_TIMEOUT - 1 < LOCK_TIMEOUT):
			-- LOAD_RETRIES attempts LOAD_RETRY_WAIT apart, then DataFailed. Nothing is written and the player is never
			-- saved.
			local lockedRec = {
				Money = 777,
				Speed = 100,
				Version = 7,
				OfflineAt = now - 3600,
				Lock = { Id = SESSION_B, At = now - (LOCK_TIMEOUT - 1) },
			}
			-- bb96973 (D2): a held lock is retried until LOCK_WAIT (default LOCK_TIMEOUT, 120 s) has passed. The test sets
			-- LOCK_WAIT = 5 so the same 3 attempts happen in about 4 s: an attempt is made while elapsed + LOAD_RETRY_WAIT
			-- <= LOCK_WAIT (0, 2, 4 s; 4 + 2 > 5 stops). 5, not 4: task.wait(2) returns a little after 2 s, so with 4 the
			-- check at the second attempt (2.0x + 2 > 4) would already stop.
			local lockWaitBefore = PlayerData.LOCK_WAIT
			PlayerData.LOCK_WAIT = 5
			local sLocked = makeStore({ ["Player_9805"] = deepCopy(lockedRec) })
			PlayerData.SetStore(sLocked)
			local pLocked = newPlayer("ServerTestDataV8Locked")
			local startedAt = os.clock()
			local okLocked, loadedLocked = pcall(PlayerData.Load, pLocked, 9805)
			local waited = os.clock() - startedAt
			PlayerData.LOCK_WAIT = lockWaitBefore
			flag("locked_load_returns_false", okLocked and loadedLocked == false)
			flag(
				"locked_load_flags_data_failed",
				pLocked:GetAttribute("DataFailed") == true and pLocked:GetAttribute("DataLoaded") ~= true
			)
			flag(
				"locked_load_leaves_record_unchanged",
				sLocked.sets == 0 and deepEqual(sLocked.data["Player_9805"], lockedRec)
			)
			check(checks, "locked_load_attempts", sLocked.updates, LOAD_RETRIES, sLocked.updates == LOAD_RETRIES)
			local minWait = (LOAD_RETRIES - 1) * LOAD_RETRY_WAIT
			check(checks, "locked_load_waits_between_attempts", waited, minWait, waited >= minWait - 0.05)
			local lockedMoney = stat(pLocked, "Money")
			if lockedMoney then
				lockedMoney.Value = 5
			end
			local okLs, savedLs = pcall(PlayerData.Save, pLocked, 9805)
			flag(
				"locked_player_save_writes_nothing",
				okLs and savedLs == false and sLocked.sets == 0 and deepEqual(sLocked.data["Player_9805"], lockedRec)
			)
			-- A longer LOCK_WAIT keeps waiting: 7 s gives a 4th attempt (0, 2, 4, 6 s; 6 + 2 > 7 stops)
			PlayerData.LOCK_WAIT = 7
			local sLocked7 = makeStore({ ["Player_9808"] = deepCopy(lockedRec) })
			PlayerData.SetStore(sLocked7)
			local pLocked7 = newPlayer("ServerTestDataV8Locked7")
			local started7 = os.clock()
			local okLocked7, loaded7 = pcall(PlayerData.Load, pLocked7, 9808)
			local waited7 = os.clock() - started7
			PlayerData.LOCK_WAIT = lockWaitBefore
			flag("locked_load_wait7_returns_false", okLocked7 and loaded7 == false)
			check(checks, "locked_load_wait7_attempts", sLocked7.updates, 4, sLocked7.updates == 4)
			check(checks, "locked_load_wait7_waits", waited7, 6, waited7 >= 6 - 0.05)
			flag(
				"locked_load_wait7_leaves_record_unchanged",
				sLocked7.sets == 0 and deepEqual(sLocked7.data["Player_9808"], lockedRec)
			)

			-- The same record once the other server's lock is LOCK_TIMEOUT old: taken over at the first attempt.
			-- retired: the offline claim in the load transform (no offline credit, design doc 4.19, owner 2026-11-03)
			local deadRec = deepCopy(lockedRec)
			deadRec.Lock.At = now - LOCK_TIMEOUT
			local sDead = makeStore({ ["Player_9806"] = deadRec })
			PlayerData.SetStore(sDead)
			local pDead = newPlayer("ServerTestDataV8Takeover")
			local loadedDead = PlayerData.Load(pDead, 9806)
			local recDead = sDead.data["Player_9806"]
			flag(
				"timed_out_lock_is_taken_over",
				loadedDead == true
					and lockIs(recDead, SESSION_A, now)
					and val(pDead, "Money") == 777
					and pDead:GetAttribute("DataFailed") ~= true
			)
			check(checks, "takeover_is_one_update_async", sDead.updates, 1, sDead.updates == 1)
			flag("takeover_keeps_money", type(recDead) == "table" and recDead.Money == 777)
			local pDead2 = newPlayer("ServerTestDataV8TakeoverB")
			PlayerData.Load(pDead2, 9806)
			check(
				checks,
				"takeover_second_load_keeps_money",
				tonumber(val(pDead2, "Money")) or -1,
				777,
				val(pDead2, "Money") == 777
			)

			-- The other server releases the lock while this one waits: the second attempt loads
			local sHop = makeStore({
				["Player_9807"] = { Money = 31, Speed = 2, Version = 8, Lock = { Id = SESSION_B, At = now } },
			})
			sHop.onUpdate = function(attempt, key)
				if attempt == 2 then
					sHop.data[key].Lock = nil
				end
			end
			PlayerData.SetStore(sHop)
			local pWait = newPlayer("ServerTestDataV8Retry")
			local okWait, loadedWait = pcall(PlayerData.Load, pWait, 9807)
			flag(
				"lock_released_during_retry_loads",
				okWait
					and loadedWait == true
					and val(pWait, "Money") == 31
					and pWait:GetAttribute("DataFailed") ~= true
					and lockIs(sHop.data["Player_9807"], SESSION_A, now)
			)
			check(checks, "lock_released_during_retry_attempts", sHop.updates, 2, sHop.updates == 2)

			-- bb96973 (D1): a record written by a newer VERSION loads read-only (DataReadOnly); Save returns false,
			-- keeps every field and moves only the lock
			local newerRec = { Money = 4242, Version = DATA_VERSION + 1, FutureField = { A = 1 } }
			local sNewer = makeStore({ ["Player_9830"] = deepCopy(newerRec) })
			PlayerData.SetStore(sNewer)
			local pNewer = newPlayer("ServerTestDataNewer")
			local loadedNewer = PlayerData.Load(pNewer, 9830)
			flag("newer_version_loads", loadedNewer == true and val(pNewer, "Money") == 4242)
			flag("newer_version_flags_read_only", pNewer:GetAttribute("DataReadOnly") == true)
			now += 10
			stat(pNewer, "Money").Value = 1
			local savedNewer = PlayerData.Save(pNewer, 9830)
			local recNewer = sNewer.data["Player_9830"]
			flag("newer_version_save_returns_false", savedNewer == false)
			flag("newer_version_save_keeps_fields", deepEqual(withoutLock(recNewer), newerRec))
			flag("newer_version_save_moves_lock", lockIs(recNewer, SESSION_A, now))
			flag("newer_version_stays_read_only", pNewer:GetAttribute("DataReadOnly") == true)

			-- bb96973 (D1): a save starts from the stored record, so a key this version does not know is kept
			local sKeep = makeStore({ ["Player_9831"] = { Money = 3, Version = 18, Mystery = { Keep = "yes" } } })
			PlayerData.SetStore(sKeep)
			local pKeep = newPlayer("ServerTestDataKeepUnknown")
			PlayerData.Load(pKeep, 9831)
			local savedKeep = PlayerData.Save(pKeep, 9831)
			local recKeep = sKeep.data["Player_9831"]
			flag(
				"save_keeps_unknown_key",
				savedKeep == true
					and type(recKeep) == "table"
					and recKeep.Version == DATA_VERSION
					and deepEqual(recKeep.Mystery, { Keep = "yes" })
			)
			flag("current_version_not_read_only", pKeep:GetAttribute("DataReadOnly") ~= true)

			-- bb96973 (D3): a player who leaves while the load is in flight hands the lock back; nothing is applied
			local leaveRec = { Money = 999, Version = 18 }
			local sLeave = makeStore({ ["Player_9832"] = deepCopy(leaveRec) })
			local pLeave = newPlayer("ServerTestDataLeaveMidLoad")
			sLeave.onUpdate = function(attempt)
				if attempt == 1 then
					pLeave.Parent = nil
				end
			end
			PlayerData.SetStore(sLeave)
			local okLeave, loadedLeave = pcall(PlayerData.Load, pLeave, 9832)
			local recLeave = sLeave.data["Player_9832"]
			flag("leave_mid_load_returns_false", okLeave and loadedLeave == false)
			flag("leave_mid_load_lock_handed_back", type(recLeave) == "table" and recLeave.Lock == nil)
			flag("leave_mid_load_record_unchanged", deepEqual(recLeave, leaveRec))
			flag(
				"leave_mid_load_money_not_applied",
				val(pLeave, "Money") ~= 999 and pLeave:GetAttribute("DataLoaded") ~= true
			)
		end)
		pcall(PlayerData.SetSessionId, nil)
		pcall(PlayerData.SetClock, nil)
		PlayerData.LOCK_WAIT = PlayerData.LOCK_TIMEOUT -- its default, also when an error skipped the restore above
		if not okV8 then
			check(checks, "data_v8_no_error", 0, tostring(errV8), false)
		end
	end

	-- Full-audit rulings 2026-11-30 (docs/audit/2026-11-29/rulings-2026-11-30.md): D-09, D-10, CORE-11.
	local okAudit, errAudit = pcall(function()
		local function flag(name, ok, value, limit)
			check(
				checks,
				name,
				tonumber(value) or (ok == true and 1 or 0), -- check rounds the value: numbers only
				limit == nil and 1 or limit,
				ok == true
			)
		end
		-- D-09 (docs/GAME_DESIGN_REQUIREMENTS.md 7 "Read-only session", owner 2026-11-30, approved as recommended): "when
		-- the save was written by a newer VERSION than this server's, the player plays read-only as before and sees a
		-- notice at once that stays until they leave" (wording **proposed**). The player-facing signal is DataReadOnly,
		-- set by the load itself (before DataLoaded), so the client's notice (ui_data_read_only_notice_shown) shows at once.
		local sRo = makeStore({ ["Player_9840"] = { Money = 5, Version = DATA_VERSION + 1 } })
		PlayerData.SetStore(sRo)
		local pRo = newPlayer("ServerTestDataReadOnlyNotice")
		local seenWithLoaded = nil
		pRo:GetAttributeChangedSignal("DataLoaded"):Connect(function()
			if seenWithLoaded == nil then
				seenWithLoaded = pRo:GetAttribute("DataReadOnly") == true
			end
		end)
		local loadedRo = PlayerData.Load(pRo, 9840)
		flag(
			"read_only_load_tells_the_player",
			loadedRo == true and pRo:GetAttribute("DataReadOnly") == true and val(pRo, "Money") == 5
		)
		flag("read_only_flag_set_before_loaded", seenWithLoaded ~= false)
		PlayerData.Save(pRo, 9840)
		flag("read_only_notice_stays_after_save", pRo:GetAttribute("DataReadOnly") == true)

		-- D-10 (docs/GAME_DESIGN_REQUIREMENTS.md 7 "No save store", owner 2026-11-30, approved as recommended): "when the
		-- save store cannot be opened at all, the player is kicked with the same message as a failed load
		-- (`PlayerData.FAIL_KICK`); nobody plays a session that cannot be saved."
		-- Test seams this asks of PlayerData: SetStore(false) = no store can be opened (getStore() answers nil, as when
		-- GetDataStore throws); SetKick(fn) = fn(player, message) replaces the kick of every load failure, Studio
		-- included (nil puts the real kick back, which still skips Studio and non-Player instances).
		local seams = type(PlayerData.SetKick) == "function"
		flag("no_store_kick_seam_exists", seams)
		if seams then
			local kicks = {}
			PlayerData.SetKick(function(player, message)
				table.insert(kicks, { player, message })
			end)
			local okNo, errNo = pcall(function()
				PlayerData.SetStore(false)
				local pNo = newPlayer("ServerTestDataNoStore")
				local loadedNo = PlayerData.Load(pNo, 9841)
				flag("no_store_load_fails", loadedNo == false and pNo:GetAttribute("DataFailed") == true)
				flag("no_store_not_loaded", pNo:GetAttribute("DataLoaded") ~= true)
				local kickedNo = #kicks == 1 and kicks[1][1] == pNo and kicks[1][2] == PlayerData.FAIL_KICK
				flag("no_store_kicks_like_a_failed_load", kickedNo, #kicks, 1)
				-- the failed load (a store that errors every attempt) gives that same kick
				local errStore = makeStore({})
				function errStore:UpdateAsync()
					error("DataStore unavailable")
				end
				PlayerData.SetStore(errStore)
				local wait = PlayerData.LOAD_RETRY_WAIT
				PlayerData.LOAD_RETRY_WAIT = 0
				local pErr = newPlayer("ServerTestDataFailKick")
				local okErr = pcall(PlayerData.Load, pErr, 9842)
				PlayerData.LOAD_RETRY_WAIT = wait
				local second = kicks[2]
				flag(
					"failed_load_kicks_with_fail_kick",
					okErr and #kicks == 2 and second[1] == pErr and second[2] == PlayerData.FAIL_KICK,
					#kicks,
					2
				)
			end)
			PlayerData.SetKick(nil)
			if not okNo then
				check(checks, "no_store_no_error", 0, tostring(errNo), false)
			end
		else
			check(checks, "no_store_kicks_like_a_failed_load", 0, "no PlayerData.SetKick seam", false)
		end

		-- CORE-11 (docs/GAME_DESIGN_REQUIREMENTS.md 7 "Save", owner 2026-11-30, approved as recommended): "Save
		-- (`PlayerData` VERSION 19; the shipped list is the rule) ... `Cars` (sorted owned character ids; the IVS key name
		-- stays) ... `Speed` is no longer written". Flipped from the audit's save_matches_design_doc_7 (Characters,
		-- VERSION 1).
		local sDoc = makeStore({})
		PlayerData.SetStore(sDoc)
		local pDoc = newPlayer("ServerTestDataSaveFields")
		PlayerData.Load(pDoc, 9843)
		PlayerData.Save(pDoc, 9843)
		local snapshot = sDoc.data["Player_9843"] or {}
		flag("save_is_version_22", snapshot.Version == 22, snapshot.Version, 22) -- design doc 4.58: 22 with AudioSettings; 4.52: 21 with AscensionPerks (owner 2026-12-16)
		flag("save_has_cars_key", type(snapshot.Cars) == "table" and snapshot.Characters == nil)
		local sorted = type(snapshot.Cars) == "table"
		for i = 2, sorted and #snapshot.Cars or 0 do
			sorted = sorted and tostring(snapshot.Cars[i - 1]) < tostring(snapshot.Cars[i])
		end
		flag("save_cars_sorted", sorted)
		flag("save_writes_no_speed", snapshot.Speed == nil)
	end)
	if not okAudit then
		check(checks, "data_audit_rulings_no_error", 0, tostring(errAudit), false)
	end

	-- VERSION 19 (Dojos removed, design doc 4.43, owner 2026-11-11): a record below 19 with a numeric WorkshopLevel
	-- gets the prices of levels 2 .. that level back once (PAYOUT.WORKSHOP, literal Cost(500, L - 1)); the next save
	-- is VERSION 19 and drops WorkshopLevel, WorkshopStat and Showcase.
	local okRefund, errRefund = pcall(function()
		local refund5 = PAYOUT.WORKSHOP[1] + PAYOUT.WORKSHOP[2] + PAYOUT.WORKSHOP[3] + PAYOUT.WORKSHOP[4] -- 10,336,500
		local sR = makeStore({
			["Player_9901"] = {
				Money = 100,
				Version = 18,
				WorkshopLevel = 5,
				WorkshopStat = "Money",
				Showcase = { "leaf_crow" },
			},
		})
		PlayerData.SetStore(sR)
		local pR = newPlayer("ServerTestDataRefundA")
		local loadedR = PlayerData.Load(pR, 9901)
		local moneyR = val(pR, "Money")
		check(
			checks,
			"data_workshop_refund_once",
			moneyR or -1,
			100 + refund5,
			loadedR == true and moneyR == 100 + refund5
		)
		local savedR = PlayerData.Save(pR, 9901)
		local recR = sR.data["Player_9901"]
		local droppedOk = savedR == true
			and type(recR) == "table"
			and recR.Version == DATA_VERSION
			and recR.Money == 100 + refund5
			and recR.WorkshopLevel == nil
			and recR.WorkshopStat == nil
			and recR.Showcase == nil
		check(checks, "data_workshop_refund_keys_dropped", droppedOk and 1 or 0, 1, droppedOk)
		-- the saved VERSION 19 record loads again with no second refund
		local pR2 = newPlayer("ServerTestDataRefundB")
		local loadedR2 = PlayerData.Load(pR2, 9901)
		local moneyR2 = val(pR2, "Money")
		check(
			checks,
			"data_workshop_refund_not_repeated",
			moneyR2 or -1,
			100 + refund5,
			loadedR2 == true and moneyR2 == 100 + refund5
		)
		-- an older record with no WorkshopLevel gets nothing
		local sN = makeStore({ ["Player_9902"] = { Money = 100, Version = 18 } })
		PlayerData.SetStore(sN)
		local pN = newPlayer("ServerTestDataRefundNone")
		local loadedN = PlayerData.Load(pN, 9902)
		local moneyN = val(pN, "Money")
		check(checks, "data_workshop_no_level_no_refund", moneyN or -1, 100, loadedN == true and moneyN == 100)
	end)
	if not okRefund then
		check(checks, "data_workshop_refund_no_error", 0, tostring(errRefund), false)
	end

	for _, inst in cleanup do
		inst:Destroy()
	end
	return result("data", checks, {})
end

-- HUD: pure formatting and smoothing (Shared/HudFormat).
-- Judges the real key rule (`Player_<id>`) on its own fake store, so a TestSaveKey session must not rename the keys.
local dataOnRealKeys = Scenarios.data
function Scenarios.data()
	local PlayerData = serverModule("PlayerData")
	local testSave = PlayerData and PlayerData.TestSave
	if PlayerData then
		PlayerData.TestSave = nil
	end
	local ok, res = pcall(dataOnRealKeys)
	if PlayerData then
		PlayerData.TestSave = testSave
		-- audit 2026-11-29 T-08: dataOnRealKeys leaves the store on its last fake; put the session back on its isolated
		-- copy (SetStore(nil) returns to the copy, never the DataStore). Only when isolated: without isolation nil would
		-- mean the live DataStore, so the store is then left as the test set it.
		if PlayerData.Isolated == true and type(PlayerData.SetStore) == "function" then
			PlayerData.SetStore(nil)
		end
	end
	if not ok then
		error(res, 0)
	end
	return res
end

function Scenarios.hud()
	local checks = {}
	local hudMod = Shared:FindFirstChild("HudFormat")
	local HudFormat = hudMod and require(hudMod)
	local apiOk = HudFormat ~= nil
		and type(HudFormat.SpeedText) == "function"
		and type(HudFormat.RateText) == "function"
		and type(HudFormat.Approach) == "function"
	check(checks, "hud_api_exists", apiOk and 1 or 0, 1, apiOk)
	if not apiOk then
		return result("hud", checks, {})
	end
	local function call(fn, ...)
		local ok, r = pcall(fn, ...)
		return ok and r or nil
	end

	local textCases = {
		{ 1234.9, "1,234" },
		{ 0.4, "0" },
		{ 0, "0" },
		{ 999, "999" },
		{ 999.9, "999" },
		{ 1000, "1,000" },
		{ 12.345, "12" },
		{ 123456.789, "123,456" },
		{ 999999, "999,999" },
		{ 999999.9, "999,999" },
		{ 1e6, "1m" },
		{ 123456789, "123m" },
		{ 1e9, "1b" },
	}
	local textOk = true
	for _, c in textCases do
		if call(HudFormat.SpeedText, c[1]) ~= c[2] then
			textOk = false
		end
	end
	check(checks, "speed_text_format", textOk and 1 or 0, 1, textOk)
	local badOk = call(HudFormat.SpeedText, nil) == "0"
	for _, b in { 0 / 0, -5, "12", true, {}, -math.huge } do
		if call(HudFormat.SpeedText, b) ~= "0" then
			badOk = false
		end
	end
	check(checks, "speed_text_bad_input_is_zero", badOk and 1 or 0, 1, badOk)
	-- owner 2026-10-27 (HUD_LAYOUT_SPEC section 10): GainText shows one decimal below 10 (".0" dropped), else SpeedText
	local gainApi = type(HudFormat.GainText) == "function"
	local gainOk = gainApi
	for _, c in
		{
			{ 0.5, "0.5" },
			{ 2, "2" },
			{ 2.04, "2" },
			{ 9.9, "9.9" },
			{ 9.96, "10" },
			{ 0.04, "0" },
			{ 10, "10" },
			{ 12345, "12,345" },
			{ 2e6, "2m" },
		}
	do
		if not gainApi or call(HudFormat.GainText, c[1]) ~= c[2] then
			gainOk = false
		end
	end
	check(checks, "gain_text_format", gainOk and 1 or 0, 1, gainOk)
	local gainBadOk = gainApi and call(HudFormat.GainText, nil) == "0"
	for _, b in { 0 / 0, -5, -0.5, 0, math.huge, -math.huge } do
		if not gainApi or call(HudFormat.GainText, b) ~= "0" then
			gainBadOk = false
		end
	end
	check(checks, "gain_text_bad_input_is_zero", gainBadOk and 1 or 0, 1, gainBadOk)
	-- owner 2026-10-20: the Speed stat has no cap; infinity is not a stat and shows 0. Owner 2026-10-21 (design doc
	-- Core stat model; owner 2026-10-27 "Large Speed numbers", later entry, HUD_LAYOUT_SPEC section 8): below
	-- HudFormat.SPEED_SUFFIX_FROM (placeholder, 1e6 = 1m) Speed shows in full digits with commas, from it on with
	-- lowercase suffixes (HudFormat.Short, 3 significant digits). Money keeps HudFormat.SUFFIX_FROM (1e3 = 1k).
	local from = HudFormat.SPEED_SUFFIX_FROM
	local fromOk = type(from) == "number" and from == 1e6
	check(checks, "speed_text_suffix_from_set", fromOk and from or -1, 1e6, fromOk)
	local moneyFrom = HudFormat.SUFFIX_FROM
	check(checks, "money_text_suffix_from_set", moneyFrom or -1, 1e3, moneyFrom == 1e3)
	local hugeOk = call(HudFormat.SpeedText, 5e9) == "5b"
		and call(HudFormat.SpeedText, 1e12) == "1t"
		and call(HudFormat.SpeedText, 999999999999999) == "1qd"
		and call(HudFormat.SpeedText, math.huge) == "0"
	check(checks, "speed_text_huge_not_clamped", hugeOk and 1 or 0, 1, hugeOk)
	local sciOk = true
	for _, v in { 1e6, 1e9, 1e12, 999999999999999, 123456.789 } do
		local s = call(HudFormat.SpeedText, v)
		if type(s) ~= "string" or string.find(s, "[eE%.]") or string.find(s, "inf") then
			sciOk = false
		end
	end
	check(checks, "speed_text_no_scientific", sciOk and 1 or 0, 1, sciOk)
	local shortApi = type(HudFormat.Short) == "function"
	check(checks, "short_api_exists", shortApi and 1 or 0, 1, shortApi)
	if shortApi then
		local shortCases = {
			{ 0, "0" },
			{ 999, "999" },
			{ 12.7, "12" },
			{ 1000, "1k" },
			{ 1500, "1.5k" },
			{ 1234, "1.23k" }, -- 3 significant digits
			{ 123456, "123k" },
			{ 999960, "1m" }, -- 999.96k rounds up to the next suffix, never "1000k"
			{ 10.2e6, "10.2m" },
			{ 1e9, "1b" },
			{ 1e12, "1t" },
			{ 1e15, "1qd" },
			{ 4.5e15, "4.5qd" },
			{ 2.5e18, "2.5qt" },
			{ 1e21, "1sx" },
			{ 1e24, "1sp" },
			{ 1e27, "1oc" },
			{ 1e30, "1no" },
			{ 1.5e33, "1.5dc" },
			{ 1.2e45, "1.2e45" }, -- past dc: scientific
			{ math.huge, "inf" },
		}
		local shortOk, firstBad = true, nil
		for _, c in shortCases do
			if call(HudFormat.Short, c[1]) ~= c[2] then
				shortOk = false
				firstBad = firstBad or c[2]
			end
		end
		check(checks, "short_suffix_format", shortOk and 1 or 0, 1, shortOk)
		local shortBad = true
		for _, b in { 0 / 0, -1, -math.huge, "5", true, {} } do
			if call(HudFormat.Short, b) ~= "0" then
				shortBad = false
			end
		end
		shortBad = shortBad and call(HudFormat.Short, nil) == "0"
		check(checks, "short_bad_input_is_zero", shortBad and 1 or 0, 1, shortBad)
		-- SpeedText switches to Short at SPEED_SUFFIX_FROM: full digits just below it, Short at and above it
		local switchOk = fromOk
		if fromOk then
			for _, v in { from, from * 1.5, 1e18, 1e30, 1.2e45 } do
				if v >= from and call(HudFormat.SpeedText, v) ~= call(HudFormat.Short, v) then
					switchOk = false
				end
			end
			local below = call(HudFormat.SpeedText, from - 1)
			switchOk = switchOk and type(below) == "string" and string.match(below, "^[%d,]+$") ~= nil
		end
		switchOk = switchOk
			and call(HudFormat.SpeedText, 1e15) == "1qd"
			and call(HudFormat.SpeedText, 2.5e18) == "2.5qt"
		check(checks, "speed_text_suffix_from_switch", switchOk and 1 or 0, 1, switchOk)
	end

	-- RateText shows a cruise (studs/s) rounded (design doc 4.13: the cruise, not a Speed stat)
	local rateOk = true
	for _, c in { 0, 24, 90.4, 112.5, 250, 700, 800 } do
		local want = string.format("%d studs/s", math.round(c))
		if call(HudFormat.RateText, c) ~= want then
			rateOk = false
		end
	end
	check(checks, "rate_text_shows_cruise", rateOk and 1 or 0, 1, rateOk)

	local A = HudFormat.Approach
	local function near(a, b)
		return type(a) == "number" and math.abs(a - b) <= 1e-9
	end
	local dtOk = near(call(A, 5, 10, 0), 5) and near(call(A, 5, 10, -1), 5) and near(call(A, 5, 10, 0 / 0), 5)
	dtOk = dtOk and near(call(A, 5, 10, nil), 5) and near(call(A, 5, 10, "x"), 5)
	check(checks, "approach_bad_dt_returns_shown", dtOk and 1 or 0, 1, dtOk)
	local nonNumOk = near(call(A, 5, nil, 0.1), 5) and near(call(A, 5, "x", 0.1), 5) and near(call(A, 5, 0 / 0, 0.1), 5)
	nonNumOk = nonNumOk and near(call(A, nil, 50, 0.1), 50) and near(call(A, "x", 50, 0.1), 50)
	check(checks, "approach_bad_value_safe", nonNumOk and 1 or 0, 1, nonNumOk)
	local snapDown = near(call(A, 100, 50, 0.016), 50) and near(call(A, 100, 0, 0.016), 0)
	check(checks, "approach_snaps_down", snapDown and 1 or 0, 1, snapDown)
	check(checks, "approach_equal_stays", near(call(A, 5, 5, 0.1), 5) and 1 or 0, 1, near(call(A, 5, 5, 0.1), 5))
	local dt = 1 / 60
	local step = call(A, 0, 100, dt)
	local expect = 100 * (1 - math.exp(-8 * dt))
	check(
		checks,
		"approach_exponential_step",
		step or -1,
		expect,
		type(step) == "number" and step >= 0.9 * expect and step <= 1.1 * expect
	)
	local big = call(A, 0, 100, 10)
	check(checks, "approach_no_overshoot", big or -1, 100, type(big) == "number" and big <= 100 and big >= 99.99)
	check(
		checks,
		"approach_snaps_when_close",
		near(call(A, 99.997, 100, 0.0001), 100) and 1 or 0,
		1,
		near(call(A, 99.997, 100, 0.0001), 100)
	)
	local shown, monotone, over = 0, true, false
	local target = 1234
	for _ = 1, 600 do
		local nxt = call(A, shown, target, dt)
		if type(nxt) ~= "number" then
			monotone = false
			break
		end
		if nxt < shown then
			monotone = false
		end
		if nxt > target then
			over = true
		end
		shown = nxt
	end
	check(checks, "approach_monotone_no_overshoot", monotone and not over and 1 or 0, 1, monotone and not over)
	check(checks, "approach_converges", shown, target, near(shown, target))

	-- Auto race toggle button text and the MONEY row (brief: "Stop Auto" / "Auto Race" button; "Money stat is
	-- displayed under speed stat on the left").
	local toggleApiOk = type(HudFormat.AutoButtonText) == "function" and type(HudFormat.MoneyText) == "function"
	check(checks, "hud_toggle_api_exists", toggleApiOk and 1 or 0, 1, toggleApiOk)
	if not toggleApiOk then
		return result("hud", checks, {})
	end
	local B = HudFormat.AutoButtonText
	check(checks, "auto_button_text_racing", call(B, true) == "Stop Auto" and 1 or 0, 1, call(B, true) == "Stop Auto")
	local walkingOk = call(B, false) == "Auto Race" and call(B, nil) == "Auto Race"
	check(checks, "auto_button_text_walking", walkingOk and 1 or 0, 1, walkingOk)
	local moneyCases = {
		{ 0, "$0" },
		{ 5, "$5" },
		{ 999, "$999" },
		{ 999.99, "$999" },
		{ 1000, "$1k" }, -- owner 2026-10-27: Money shortens with the same lowercase suffixes as Speed
		{ 1234, "$1.23k" },
		{ 99.9, "$99" },
		{ 1234.99, "$1.23k" },
		{ 1e6, "$1m" },
		{ 1.2e6, "$1.2m" },
		{ 123456789, "$123m" },
		{ 1e12, "$1t" },
		{ 4.5e15, "$4.5qd" },
	}
	local moneyOk = true
	for _, c in moneyCases do
		if call(HudFormat.MoneyText, c[1]) ~= c[2] then
			moneyOk = false
		end
	end
	check(checks, "money_text_format", moneyOk and 1 or 0, 1, moneyOk)
	local moneyBadOk = call(HudFormat.MoneyText, nil) == "$0"
	for _, b in { -1, -5000, 0 / 0, "12", true, {}, -math.huge } do
		if call(HudFormat.MoneyText, b) ~= "$0" then
			moneyBadOk = false
		end
	end
	check(checks, "money_text_bad_input_is_zero", moneyBadOk and 1 or 0, 1, moneyBadOk)

	-- Multiplier text (owner 2026-10-27, HUD_LAYOUT_SPEC section 8): "x1.5", "x2", "x1.25", "x1k" / "x100b" from
	-- 1000 on; not a real number -> "x1"
	local multiApi = type(HudFormat.Multi) == "function"
	check(checks, "multi_api_exists", multiApi and 1 or 0, 1, multiApi)
	if multiApi then
		local multiOk = true
		for _, c in
			{
				{ 1.5, "x1.5" },
				{ 2, "x2" },
				{ 1.25, "x1.25" },
				{ 1, "x1" },
				{ 10, "x10" },
				{ 100, "x100" },
				{ 999, "x999" },
				-- owner 2026-10-27: from 1000 on, "x" .. HudFormat.Short (rebirth totals up to x100b)
				{ 1000, "x1k" },
				{ 1e4, "x10k" },
				{ 1e11, "x100b" },
				{ 0 / 0, "x1" },
				{ math.huge, "x1" },
				{ -math.huge, "x1" },
				{ "2", "x1" },
			}
		do
			if call(HudFormat.Multi, c[1]) ~= c[2] then
				multiOk = false
			end
		end
		multiOk = multiOk and call(HudFormat.Multi, nil) == "x1"
		for _, n in { 1500, 2.5e6, 1e9 } do
			multiOk = multiOk and call(HudFormat.Multi, n) == "x" .. call(HudFormat.Short, n)
		end
		check(checks, "multi_text_format", multiOk and 1 or 0, 1, multiOk)
	end

	-- Gacha odds text for the index ("1 in N"; owner 2026-10-27 odds rev.: HudFormat.Short from SUFFIX_FROM = 1e3,
	-- "1 in 999", "1 in 1k", "1 in 2.5m", "1 in 32qd")
	local oddsApiOk = type(HudFormat.Odds) == "function"
	check(checks, "hud_odds_api_exists", oddsApiOk and 1 or 0, 1, oddsApiOk)
	if oddsApiOk then
		local oddsCases = {
			{ 10, "1 in 10" },
			{ 50, "1 in 50" },
			{ 250, "1 in 250" },
			{ 999, "1 in 999" },
			{ 1000, "1 in 1k" },
			{ 10000, "1 in 10k" },
			{ 100000, "1 in 100k" },
			{ 2.5e6, "1 in 2.5m" },
			{ 3.2e16, "1 in 32qd" },
			{ 5e18, "1 in 5qt" },
		}
		local oddsOk = HudFormat.SUFFIX_FROM == 1e3
		for _, c in oddsCases do
			if call(HudFormat.Odds, c[1]) ~= c[2] then
				oddsOk = false
			end
		end
		for _, n in { 1234, 4.3e7, 6.2e8, 1e15 } do
			oddsOk = oddsOk and call(HudFormat.Odds, n) == "1 in " .. call(HudFormat.Short, n)
		end
		check(checks, "odds_text_format", oddsOk and 1 or 0, 1, oddsOk)
		-- BRIEF (owner, 2026-10-13; design doc "Weather events", ROLL_ANIMATION_SPEC `RollResult` bullet):
		-- Odds(chance, luck) = "1 in " .. N with N = max(1, round(chance / luck)) (Short from 1e3, odds rev.
		-- 2026-10-27); a missing or invalid luck counts as 1.
		-- No case sits on a .5 boundary, so the rounding direction of a tie is not assumed.
		do
			local luckCases = {
				{ 500, 2, "1 in 250" },
				{ 2500, 2, "1 in 1.25k" },
				{ 5, 10, "1 in 1" },
				{ 500, 1, "1 in 500" },
				{ 500, 3, "1 in 167" },
				{ 1000, 3, "1 in 333" },
				{ 100000, 1.5, "1 in 66.7k" },
				{ 5e18, 1e11, "1 in 50m" },
				{ 10, 1000, "1 in 1" },
			}
			local luckBad = 0
			for _, c in luckCases do
				if call(HudFormat.Odds, c[1], c[2]) ~= c[3] then
					luckBad += 1
				end
			end
			check(checks, "odds_text_luck_divides_chance", luckBad, 0, luckBad == 0)
			local invalidLuckBad = call(HudFormat.Odds, 500, nil) == "1 in 500" and 0 or 1
			for _, bad in { 0 / 0, 0, 0.5, -2, math.huge, -math.huge, "2", true, {} } do
				if call(HudFormat.Odds, 500, bad) ~= "1 in 500" then
					invalidLuckBad += 1
				end
			end
			check(checks, "odds_text_invalid_luck_counts_as_one", invalidLuckBad, 0, invalidLuckBad == 0)
			local badChanceBad = call(HudFormat.Odds, nil, 2) == "1 in ?" and 0 or 1
			for _, bad in { 0 / 0, 0, 0.5, -5, math.huge, "500", true, {} } do
				for _, luck in { 2, 10, 0 / 0 } do
					if call(HudFormat.Odds, bad, luck) ~= "1 in ?" then
						badChanceBad += 1
					end
				end
			end
			check(checks, "odds_text_bad_chance_ignores_luck", badChanceBad, 0, badChanceBad == 0)
		end
	end
	return result("hud", checks, {})
end

-- Character gacha + index + stat allocation. The expected catalog is docs/CHARACTER_GACHA_SPEC.md's launch cast
-- (CatalogTests.CAST). GACHA_SEED is one character per rarity, the fixed discovery fixtures (spec Chance table).
local GACHA_SEED = {
	{ Id = "sea_navigator", Rarity = "Common", Chance = 1, SpeedMulti = 1.1 },
	{ Id = "leaf_medic", Rarity = "Uncommon", Chance = 10, SpeedMulti = 1.25 },
	{ Id = "leaf_copycat", Rarity = "Rare", Chance = 500, SpeedMulti = 2 },
	{ Id = "db_tyrant", Rarity = "Epic", Chance = 50000, SpeedMulti = 6 },
	{ Id = "leaf_hero", Rarity = "Legendary", Chance = 1e7, SpeedMulti = 25 },
	{ Id = "leaf_crow", Rarity = "Mythic", Chance = 5e9, SpeedMulti = 150 },
	{ Id = "db_hero", Rarity = "Secret", Chance = 1.6e16, SpeedMulti = 1000 },
}
-- docs/CHARACTER_GACHA_SPEC.md "Event-only characters" (owner 2026-10-28): rollable only during their weather event.
local GACHA_EVENT_SEED = {
	{ Id = "ds_water", Event = "rain", Rarity = "Epic", Chance = 160000, SpeedMulti = 6 },
	{ Id = "jk_night", Event = "night", Rarity = "Legendary", Chance = 4.3e7, SpeedMulti = 8 },
	{ Id = "sea_gold", Event = "gold", Rarity = "Legendary", Chance = 6.2e8, SpeedMulti = 10 },
}
-- Chance band per rarity (docs/CHARACTER_GACHA_SPEC.md "Rolls"); values are 2 significant figures.
local GACHA_ODDS_BANDS = {
	Uncommon = { 10, 200 },
	Rare = { 500, 13000 },
	Epic = { 5e4, 2.5e6 },
	Legendary = { 1e7, 7.8e8 },
	Mythic = { 5e9, 1e15 },
	Secret = { 1.6e16, 5e18 }, -- under int64 (RarestCharacter leaderboard)
}
local function gachaSig2(x)
	local e = math.floor(math.log10(x)) - 1
	return math.round(x / 10 ^ e) * 10 ^ e
end
local GACHA_CATALOG = {}
for _, row in require(script.Parent.CatalogTests).CAST do
	table.insert(GACHA_CATALOG, table.clone(row))
end
local GACHA_RARITY_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret", "Eternal" } -- Eternal: design doc 4.47
-- The expected cast of a world as GACHA_CATALOG rows: World 1's is GACHA_CATALOG itself, World 2's is
-- World2CastTests' tables (docs/WORLD2_SPEC.md "Cast in game"), ordered by rarity then list order so seeded loops over
-- it draw the same in every run.
local function gachaWorldCast(world)
	if world ~= 2 then
		return GACHA_CATALOG
	end
	local World2Cast = require(script.Parent.World2CastTests)
	local cast = {}
	for _, rarity in GACHA_RARITY_ORDER do
		for _, id in World2Cast.CAST_BY_RARITY[rarity] or {} do
			local spec = World2Cast.SPEC[id]
			table.insert(cast, { Id = id, Rarity = rarity, Chance = spec[3], SpeedMulti = spec[4] })
		end
	end
	return cast
end
-- One fixture per rarity of a cast, in rarity order: its least rare character that is always rollable. For World 1 these
-- are GACHA_SEED's seven ids.
local function gachaSeedsOf(cast)
	local byRarity = {}
	for _, c in cast do
		if not c.Event and c.Chance and (not byRarity[c.Rarity] or c.Chance < byRarity[c.Rarity].Chance) then
			byRarity[c.Rarity] = c
		end
	end
	local seeds = {}
	for _, rarity in GACHA_RARITY_ORDER do
		if byRarity[rarity] then
			table.insert(seeds, byRarity[rarity])
		end
	end
	return seeds
end
local GACHA_STATS = { "Speed", "Money", "Luck", "Stamina" } -- design doc 4.19: the Workshop point is retired
local GACHA_PER_POINT = { Speed = 0.02, Money = 0.1, Luck = 0.05, Stamina = 0.05 } -- design doc 4.13 / 4.6 (placeholders)
local GACHA_ROLLS = 100000
local GACHA_SEED_LUCK1 = 20261001
local GACHA_SEED_LUCK10 = 777
local GACHA_SIGMAS = 4 -- per-character frequency tolerance: 4 binomial sigma + a small floor (deterministic seeds)
local GACHA_FLOOR = 3
local AUTO_ROLL_WAIT = 10 -- seconds of auto-rolling; at ROLL_INTERVAL = 3 that is 3 (or 4) rolls, +-1 allowed
local INDEX_ORIGIN = Vector3.new(-20000, 0, -20000)
local INDEX_RACE_SECONDS = 6
local INDEX_SETTLE_MIN = 1 -- seconds to wait after building the index tracks before the gain runs start...
local INDEX_SETTLE_FRAMES = 60 -- ...and this many frames in a row shorter than INDEX_SETTLE_MAX_DT
local INDEX_SETTLE_MAX_DT = 0.03
local INDEX_SETTLE_CAP = 10

-- Expected "1 in N" result per character at a given luck: rarest first, a character hits with min(1, luck/N), the first hit
-- wins and the catch-all gets whatever is left.
local function gachaExpected(luck, cast)
	local rollable = {}
	local catchAll
	local expected = {}
	for _, c in cast or GACHA_CATALOG do
		expected[c.Id] = 0
		if c.Event then -- owner 2026-11-03: never rolled, whatever the weather
			continue
		elseif c.Chance ~= 1 then
			table.insert(rollable, c)
		else
			catchAll = c
		end
	end
	table.sort(rollable, function(a, b)
		return a.Chance > b.Chance
	end)
	local remaining = 1
	for _, c in rollable do
		local p = math.min(1, luck / c.Chance)
		expected[c.Id] = remaining * p
		remaining *= 1 - p
	end
	expected[catchAll.Id] = remaining
	return expected
end

local function gachaModules()
	local CharacterCatalog = sharedModule("CharacterCatalog")
	local GachaConfig = sharedModule("GachaConfig")
	local GachaService = serverModule("GachaService")
	return CharacterCatalog, GachaConfig, GachaService
end

local function newTestPlayer(cleanup, name)
	local p = Instance.new("Folder")
	p.Name = name
	p.Parent = Workspace
	table.insert(cleanup, p)
	return p
end

local function nearly(a, b)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= 1e-9 * math.max(1, math.abs(b))
end

-- Gacha: catalog, config, seeded roll odds, grant/duplicates, the auto-roll timer.
function Scenarios.gacha()
	local checks = {}
	local CharacterCatalog, GachaConfig, GachaService = gachaModules()
	local catalogOk = CharacterCatalog ~= nil
		and type(CharacterCatalog.Get) == "function"
		and type(CharacterCatalog.All) == "function"
		and type(CharacterCatalog.Rollable) == "function"
	local configOk = GachaConfig ~= nil
		and type(GachaConfig.Roll) == "function"
		and type(GachaConfig.EarnedPoints) == "function"
		and type(GachaConfig.Multis) == "function"
	local serviceOk = GachaService ~= nil
		and type(GachaService.Setup) == "function"
		and type(GachaService.Grant) == "function"
		and type(GachaService.Roll) == "function"
		and type(GachaService.Equip) == "function"
		and type(GachaService.Allocate) == "function"
		and type(GachaService.UniqueCount) == "function"
		and type(GachaService.StartAutoRoll) == "function"
		and type(GachaService.Snapshot) == "function"
		and type(GachaService.Apply) == "function"
		and type(GachaService.Start) == "function"
	check(checks, "character_catalog_api_exists", catalogOk and 1 or 0, 1, catalogOk)
	check(checks, "gacha_config_api_exists", configOk and 1 or 0, 1, configOk)
	check(checks, "gacha_service_api_exists", serviceOk and 1 or 0, 1, serviceOk)
	if not (catalogOk and configOk and serviceOk) then
		return result("gacha", checks, {})
	end
	local metrics = {}

	-- Config constants
	check(checks, "roll_interval", GachaConfig.ROLL_INTERVAL or -1, 3, GachaConfig.ROLL_INTERVAL == 3)
	check(
		checks,
		"discoveries_per_point",
		GachaConfig.DISCOVERIES_PER_POINT or -1,
		3,
		GachaConfig.DISCOVERIES_PER_POINT == 3
	)
	local statsOk = type(GachaConfig.STATS) == "table" and #GachaConfig.STATS == #GACHA_STATS
	if statsOk then
		for i, s in GACHA_STATS do
			if GachaConfig.STATS[i] ~= s then
				statsOk = false
			end
		end
	end
	check(checks, "stats_list", statsOk and 1 or 0, 1, statsOk)
	local perOk = type(GachaConfig.PER_POINT) == "table"
	if perOk then
		for s, v in GACHA_PER_POINT do
			if not nearly(GachaConfig.PER_POINT[s], v) then
				perOk = false
			end
		end
	end
	check(checks, "per_point_values", perOk and 1 or 0, 1, perOk)
	local rarityOk = type(GachaConfig.RARITY_ORDER) == "table" and #GachaConfig.RARITY_ORDER == #GACHA_RARITY_ORDER
	local colorsOk = type(GachaConfig.RARITY_COLORS) == "table"
	if rarityOk then
		for i, r in GACHA_RARITY_ORDER do
			if GachaConfig.RARITY_ORDER[i] ~= r then
				rarityOk = false
			end
		end
	end
	for _, r in GACHA_RARITY_ORDER do
		if not (colorsOk and typeof(GachaConfig.RARITY_COLORS[r]) == "Color3") then
			colorsOk = false
		end
	end
	check(checks, "rarity_order", rarityOk and 1 or 0, 1, rarityOk)
	check(checks, "rarity_colors", colorsOk and 1 or 0, 1, colorsOk)

	-- Catalog
	check(
		checks,
		"starter_id",
		CharacterCatalog.STARTER_ID == "starter" and 1 or 0,
		1,
		CharacterCatalog.STARTER_ID == "starter"
	)
	local starter = CharacterCatalog.Get("starter")
	local starterOk = type(starter) == "table"
		and starter.SpeedMulti == 1
		and starter.Chance == nil
		and starter.Rollable == false
	check(checks, "starter_spec", starterOk and 1 or 0, 1, starterOk)
	check(
		checks,
		"get_unknown_nil",
		CharacterCatalog.Get("no_such_car") == nil and 1 or 0,
		1,
		CharacterCatalog.Get("no_such_car") == nil
	)
	local okAll, all = pcall(CharacterCatalog.All, 1)
	local okRoll, rollable = pcall(CharacterCatalog.Rollable, 1)
	all = okAll and type(all) == "table" and all or {}
	rollable = okRoll and type(rollable) == "table" and rollable or {}
	local baseCount, eventCount, baseRollCount, eventRollCount = 0, 0, 0, 0
	for _, spec in all do
		if spec.Event == nil then
			baseCount += 1
		else
			eventCount += 1
		end
	end
	for _, spec in rollable do
		if spec.Event == nil then
			baseRollCount += 1
		else
			eventRollCount += 1
		end
	end
	local expectedBase = #GACHA_CATALOG - #GACHA_EVENT_SEED
	check(checks, "catalog_launch_cast", baseCount, expectedBase, baseCount == expectedBase)
	check(checks, "rollable_launch_cast", baseRollCount, expectedBase, baseRollCount == expectedBase)
	check(checks, "catalog_event_characters", eventCount, #GACHA_EVENT_SEED, eventCount == #GACHA_EVENT_SEED)
	check(checks, "event_characters_not_rollable", eventRollCount, 0, eventRollCount == 0) -- owner 2026-11-03
	check(checks, "catalog_base_and_event_characters", #all, #GACHA_CATALOG, #all == #GACHA_CATALOG)
	check(checks, "rollable_is_base_cast", #rollable, expectedBase, #rollable == expectedBase)
	local seen, idsOk, snakeOk, catchAlls, starterInAll = {}, true, true, 0, false
	local rarityValid, multiOk, chanceOk = true, true, true
	local validRarity = {}
	for _, r in GACHA_RARITY_ORDER do
		validRarity[r] = true
	end
	for _, c in all do
		local id = type(c) == "table" and c.Id or nil
		if type(id) ~= "string" or seen[id] then
			idsOk = false
		else
			seen[id] = true
			-- lowercase letter first, then [a-z0-9_], no "__", no trailing "_" (Lua patterns cannot repeat a group)
			if
				not string.match(id, "^[a-z][a-z0-9_]*$")
				or string.find(id, "__", 1, true)
				or string.match(id, "_$")
			then
				snakeOk = false
			end
		end
		if id == "starter" then
			starterInAll = true
		end
		if type(c) == "table" then
			if c.Chance == 1 then
				catchAlls += 1
			elseif type(c.Chance) ~= "number" or c.Chance ~= math.floor(c.Chance) or c.Chance < 2 then
				chanceOk = false
			end
			if not validRarity[c.Rarity] then
				rarityValid = false
			end
			if type(c.SpeedMulti) ~= "number" or c.SpeedMulti < 1 then
				multiOk = false
			end
		end
	end
	check(checks, "catalog_ids_unique", idsOk and 1 or 0, 1, idsOk and #all > 0)
	check(checks, "catalog_ids_snake_case", snakeOk and 1 or 0, 1, snakeOk and #all > 0)
	check(checks, "catalog_starter_excluded", starterInAll and 1 or 0, 0, not starterInAll)
	check(checks, "catalog_one_catch_all", catchAlls, 1, catchAlls == 1)
	check(checks, "catalog_chance_integers", chanceOk and 1 or 0, 1, chanceOk)
	check(checks, "catalog_rarity_valid", rarityValid and 1 or 0, 1, rarityValid and #all > 0)
	check(checks, "catalog_speed_multi_at_least_1", multiOk and 1 or 0, 1, multiOk and #all > 0)
	local seedOk = true
	for _, want in GACHA_SEED do
		local got = CharacterCatalog.Get(want.Id)
		if
			type(got) ~= "table"
			or got.Id ~= want.Id
			or got.Rarity ~= want.Rarity
			or got.Chance ~= want.Chance
			or not nearly(got.SpeedMulti, want.SpeedMulti)
			or type(got.Name) ~= "string"
			or got.Event ~= nil
		then
			seedOk = false
		elseif got.Model ~= nil then
			-- Model is optional (nil = "?" placeholder). When set it must be a non-empty string that
			-- resolves to ReplicatedStorage.CharacterModels[Model] (a Model) now. RollShowcase/Index look up
			-- Original characters retain Model == Id (event variants too, since 2026-10-20).
			local folder = ReplicatedStorage:FindFirstChild("CharacterModels")
			local template = type(got.Model) == "string" and folder and folder:FindFirstChild(got.Model)
			if
				type(got.Model) ~= "string"
				or got.Model == ""
				or got.Model ~= got.Id
				or not (template and template:IsA("Model"))
			then
				seedOk = false
			end
		end
	end
	check(checks, "catalog_matches_design_doc", seedOk and 1 or 0, 1, seedOk)
	local eventOk, modelsOk = true, true
	for _, want in GACHA_EVENT_SEED do
		local got = CharacterCatalog.Get(want.Id)
		if
			type(got) ~= "table"
			or got.Event ~= want.Event
			or got.Model ~= want.Model
			or got.Chance ~= want.Chance
			or got.Rarity ~= want.Rarity
			or not nearly(got.SpeedMulti, want.SpeedMulti)
			or type(got.Name) ~= "string"
			or got.Name == ""
		then
			eventOk = false
		end
	end
	for _, got in all do
		if got.Model ~= nil then
			local folder = ReplicatedStorage:FindFirstChild("CharacterModels")
			local template = type(got.Model) == "string" and folder and folder:FindFirstChild(got.Model)
			-- Every character uses its own model, or the one the spec names (CatalogTests.SHARED_MODEL, design doc 4.30).
			local sharedModel = require(script.Parent.CatalogTests).SHARED_MODEL[got.Id]
			local identityOk = got.Model == (sharedModel or got.Id)
				and (got.Event == nil or got.Event == "rain" or got.Event == "night" or got.Event == "gold")
			-- CharacterModelService loads a Folder per asset row in the background, so the folder is only due once Ready.
			local loaded = not (folder and folder:GetAttribute("Ready")) or (template and template:IsA("Folder"))
			if
				got.Model == ""
				or not identityOk
				or not require(Shared.CharacterModelAssets)[got.Model]
				or not loaded
			then
				modelsOk = false
			end
		end
	end
	check(checks, "catalog_event_variants_match_contract", eventOk and 1 or 0, 1, eventOk)
	-- Odds rev. (owner 2026-10-27): every rollable character has exactly its band-rule Chance (GACHA_CATALOG), inside its
	-- rarity's band, and every character of a rarity is rarer than every character of the rarity below it.
	local oddsBad, rarityMax, rarityMin = {}, {}, {}
	for _, want in GACHA_CATALOG do
		local got = CharacterCatalog.Get(want.Id)
		local band = GACHA_ODDS_BANDS[want.Rarity]
		if want.Chance ~= 1 then
			local chance = type(got) == "table" and got.Chance or nil
			if
				not band
				or chance ~= want.Chance
				or chance < band[1]
				or chance > band[2]
				or chance ~= gachaSig2(chance)
			then
				table.insert(oddsBad, want.Id .. "=" .. tostring(chance) .. " want " .. tostring(want.Chance))
			else
				rarityMax[want.Rarity] = math.max(rarityMax[want.Rarity] or 0, chance)
				rarityMin[want.Rarity] = math.min(rarityMin[want.Rarity] or math.huge, chance)
			end
		end
	end
	check(checks, "catalog_spec_chances", #oddsBad, table.concat(oddsBad, ", "), #oddsBad == 0)
	local tierOk = true
	for i = 3, table.find(GACHA_RARITY_ORDER, "Secret") do -- Uncommon < Rare < ... < Secret (Common is the catch-all); Eternal is World 2 only: World2CastTests
		local lower, higher = GACHA_RARITY_ORDER[i - 1], GACHA_RARITY_ORDER[i]
		tierOk = tierOk
			and rarityMax[lower] ~= nil
			and rarityMin[higher] ~= nil
			and rarityMax[lower] < rarityMin[higher]
	end
	check(checks, "catalog_odds_rarity_strictly_ordered", tierOk and 1 or 0, 1, tierOk)
	local maxChance = rarityMax.Secret or math.huge
	check(checks, "catalog_odds_secret_fits_int64", maxChance, 9.2e18, maxChance <= 9.2e18)
	check(checks, "catalog_all_models_resolve_to_spec_model", modelsOk and 1 or 0, 1, modelsOk)
	local orderOk, orders = #all > 0, {}
	for i, c in all do
		local o = type(c) == "table" and c.Order or nil
		if type(o) ~= "number" or orders[o] or (i > 1 and o <= all[i - 1].Order) then
			orderOk = false
			break
		end
		orders[o] = true
	end
	check(checks, "all_sorted_by_order", orderOk and 1 or 0, 1, orderOk)
	local rarestOk = #rollable > 0
	for i, c in rollable do
		local last = i == #rollable
		if type(c) ~= "table" then
			rarestOk = false
			break
		end
		if last then
			if c.Chance ~= 1 then
				rarestOk = false
			end
		elseif c.Chance == 1 or (i > 1 and c.Chance >= rollable[i - 1].Chance) then
			rarestOk = false
		end
	end
	check(checks, "rollable_rarest_first", rarestOk and 1 or 0, 1, rarestOk)
	local rollSeen, membershipOk = {}, true
	for _, c in rollable do
		if rollSeen[c.Id] or not seen[c.Id] or c.Rollable ~= true then
			membershipOk = false
		end
		rollSeen[c.Id] = true
	end
	for id in seen do
		if not rollSeen[id] and not CharacterCatalog.Get(id).Event then
			membershipOk = false
		end
	end
	check(checks, "rollable_matches_base_cast_once", membershipOk and 1 or 0, 1, membershipOk)

	-- Seeded roll odds at luck 1 and luck 10, on each world's own spec table; a weather event rolls the place's pool
	local placeWorld = sharedModule("WorldConfig").Id
	local casts = { GACHA_CATALOG, {} }
	for id, spec in require(script.Parent.World2CastTests).SPEC do
		table.insert(casts[2], { Id = id, Chance = spec[3] })
	end
	local placeCast = casts[placeWorld]
	local validIds = {} -- the place's, for the service rolls below
	for _, c in placeCast do
		validIds[c.Id] = true
	end
	local function rollMany(seed, luck, pool, cast)
		local castIds = {}
		for _, c in cast do
			castIds[c.Id] = true
		end
		local counts, invalid = {}, 0
		local ok = pcall(function()
			local rng = Random.new(seed)
			for _ = 1, GACHA_ROLLS do
				local id = GachaConfig.Roll(rng, luck, pool)
				if castIds[id] then
					counts[id] = (counts[id] or 0) + 1
				else
					invalid += 1
				end
			end
		end)
		return ok, counts, invalid
	end
	for _, case in
		{
			{ luck = 1, seed = GACHA_SEED_LUCK1, world = 1, tag = "luck1" },
			{ luck = 10, seed = GACHA_SEED_LUCK10, world = 1, tag = "luck10" },
			{ luck = 1, seed = GACHA_SEED_LUCK1, world = 2, tag = "w2_luck1" },
			{ luck = 10, seed = GACHA_SEED_LUCK10, world = 2, tag = "w2_luck10" },
			{ luck = 1, seed = GACHA_SEED_LUCK1, event = "rain", tag = "rain_luck1" },
			{ luck = 1, seed = GACHA_SEED_LUCK1, event = "night", tag = "night_luck1" },
			{ luck = 1, seed = GACHA_SEED_LUCK1, event = "gold", tag = "gold_luck1" },
		}
	do
		local ok, counts, invalid =
			rollMany(case.seed, case.luck, case.world or case.event, casts[case.world or placeWorld])
		check(checks, "roll_no_error_" .. case.tag, ok and 1 or 0, 1, ok)
		check(checks, "roll_always_valid_id_" .. case.tag, invalid, 0, ok and invalid == 0)
		local cast = casts[case.world or placeWorld]
		local expected = gachaExpected(case.luck, cast)
		for _, c in cast do
			local mean = GACHA_ROLLS * expected[c.Id]
			local sigma = math.sqrt(GACHA_ROLLS * expected[c.Id] * (1 - expected[c.Id]))
			local tol = GACHA_SIGMAS * sigma + GACHA_FLOOR
			local got = counts[c.Id] or 0
			metrics[case.tag .. "_" .. c.Id] = got
			check(
				checks,
				"roll_odds_" .. case.tag .. "_" .. c.Id,
				got,
				string.format("%.1f +- %.1f", mean, tol),
				ok and (expected[c.Id] == 0 and got == 0 or expected[c.Id] > 0 and math.abs(got - mean) <= tol)
			)
		end
		if case.tag == "luck10" then
			-- 10/10: the Uncommon always hits, so the catch-all is never reached
			local common = counts.sea_navigator or 0
			check(checks, "luck10_catch_all_never", common, 0, ok and common == 0 and (counts.leaf_medic or 0) > 0)
		end
	end
	-- audit 2026-11-29 T-05: the sampled odds above can not fail for the rarest characters (mean 2, tolerance ~8.7). Here
	-- the picker is driven by a scripted rng, with no sampling: GachaConfig.Roll checks rarest first, each with
	-- min(1, luck / Chance) (docs/CHARACTER_GACHA_SPEC.md:34), Chance being the literal 1-in-N of the spec's tables
	-- (CatalogTests.CAST / World2CastTests.SPEC, themselves the doc's numbers). A draw just under 1/N must give that
	-- character, a draw just over must not; every earlier (rarer) check is fed a sure miss.
	-- Rules audit CORE-07 (GachaConfig.Hits): a chance finer than GachaConfig.DRAW_STEP (2^-20) is drawn in stages, each
	-- stage a draw that must land under the step, then the rest of the chance (1/N divided by step per stage, exact: the
	-- step is a power of 2) as the last draw, so the product is exactly 1/N. Such a character's stages are fed draws just
	-- under the step and its last draw is the one put just under or just over the rest of the literal 1/N. A stage draw
	-- just over the step must miss too. A sure miss is still one draw per rarer check (it fails the first stage).
	local drawStep = GachaConfig.DRAW_STEP
	local stepOk = type(drawStep) == "number" and drawStep > 0 and drawStep < 1 and (math.frexp(drawStep)) == 0.5
	check(checks, "roll_draw_step_power_of_2", stepOk and 1 or 0, tostring(drawStep), stepOk)
	for _, world in (stepOk and { 1, 2 } or {}) do
		local ordered = {}
		for _, c in casts[world] do
			if not c.Event and c.Chance ~= 1 then
				table.insert(ordered, c)
			end
		end
		table.sort(ordered, function(a, b)
			return a.Chance > b.Chance
		end)
		local wrong = {}
		local step = drawStep
		for k, c in ordered do
			-- the stages GachaConfig.Hits takes for the literal 1/N, and the rest of the chance its last draw is checked on
			local stages, rest = 0, 1 / c.Chance
			while rest < step and rest > 0 do
				stages += 1
				rest /= step
			end
			local cases = { { "under", 1 - 1e-6, 1 - 1e-6, true }, { "over", 1 - 1e-6, 1 + 1e-6, false } }
			if stages > 0 then
				table.insert(cases, { "stage_over", 1 + 1e-6, 1 - 1e-6, false })
			end
			for _, case in cases do
				local draws = 0
				local rng = {}
				function rng.NextNumber()
					draws += 1
					local own = draws - k -- 0 .. stages - 1: this character's stage draws; stages: its last draw
					if own < 0 or own > stages or (case[2] > 1 and own > 0) then
						return 1 - 1e-12 -- a sure miss: every rarer check, and anything after this character's miss
					elseif own < stages then
						return case[2] * step
					end
					return case[3] * rest
				end
				local rolled, id = pcall(GachaConfig.Roll, rng, 1, world)
				if not rolled or (id == c.Id) ~= case[4] or (case[4] and draws ~= k + stages) then
					table.insert(
						wrong,
						("%s %s: got %s after %d draws (%d stages)"):format(c.Id, case[1], tostring(id), draws, stages)
					)
				end
			end
		end
		check(
			checks,
			"roll_threshold_literal_w" .. world,
			#wrong,
			#wrong == 0 and 0 or table.concat(wrong, "; ", 1, math.min(#wrong, 6)),
			#ordered > 0 and #wrong == 0
		)
		-- and nothing else: a roll of only sure misses is the catch-all
		local rngMiss = {
			NextNumber = function()
				return 1 - 1e-12
			end,
		}
		local okMiss, catchAll = pcall(GachaConfig.Roll, rngMiss, 1, world)
		local wantCatchAll
		for _, c in casts[world] do
			if c.Chance == 1 then
				wantCatchAll = c.Id
			end
		end
		local missOk = okMiss and wantCatchAll ~= nil and catchAll == wantCatchAll
		check(checks, "roll_all_miss_is_catch_all_w" .. world, missOk and 1 or 0, tostring(wantCatchAll), missOk)
	end
	-- Bad luck (nil, NaN, below 1) is treated as luck 1: the same seed gives the same sequence
	local badLuckOk = true
	local badLucks = { "nil", 0 / 0, 0, 0.5, -5, "10", true }
	for _, badKey in badLucks do
		local bad = badKey
		if badKey == "nil" then
			bad = nil
		end
		local okb = pcall(function()
			local a, b = Random.new(4242), Random.new(4242)
			for _ = 1, 3000 do
				if GachaConfig.Roll(a, bad) ~= GachaConfig.Roll(b, 1) then
					badLuckOk = false
					break
				end
			end
		end)
		if not okb then
			badLuckOk = false
		end
	end
	check(checks, "roll_bad_luck_is_luck_1", badLuckOk and 1 or 0, 1, badLuckOk)

	-- GachaService on fake players
	local cleanup = {}
	local autoHandle
	local okBody, err = pcall(function()
		-- start the auto-roll first so its wall-clock wait overlaps the rest of the scenario
		local pa = newTestPlayer(cleanup, "ServerTestGachaAuto")
		GachaService.Setup(pa)
		local autoStart = os.clock()
		autoHandle = GachaService.StartAutoRoll(pa)
		check(
			checks,
			"auto_roll_handle",
			type(autoHandle) == "table" and type(autoHandle.Stop) == "function" and 1 or 0,
			1,
			type(autoHandle) == "table" and type(autoHandle.Stop) == "function"
		)

		local p = newTestPlayer(cleanup, "ServerTestGachaP1")
		GachaService.Setup(p)
		GachaService.Setup(p) -- idempotent
		local folders = 0
		for _, c in p:GetChildren() do
			if c.Name == "GachaData" then
				folders += 1
			end
		end
		check(checks, "setup_single_gacha_data", folders, 1, folders == 1 and p.GachaData:IsA("Folder"))
		local defaultsOk = p:GetAttribute("EquippedCharacter") == "starter"
			and p:GetAttribute("Rolls") == 0
			and p:GetAttribute("StatPoints") == 0
		for _, s in GACHA_STATS do
			if p:GetAttribute("Alloc_" .. s) ~= 0 then
				defaultsOk = false
			end
		end
		check(checks, "setup_default_attributes", defaultsOk and 1 or 0, 1, defaultsOk)
		check(checks, "setup_no_characters_owned", #p.GachaData:GetChildren(), 0, #p.GachaData:GetChildren() == 0)

		-- Grant: new, duplicate, unknown
		local g1 = GachaService.Grant(p, "leaf_medic")
		local v = p.GachaData:FindFirstChild("leaf_medic")
		check(checks, "grant_new_returns_true", g1 == true and 1 or 0, 1, g1 == true)
		check(
			checks,
			"grant_new_adds_stringvalue",
			owns(p, "leaf_medic") and 1 or 0,
			1,
			v ~= nil and owns(p, "leaf_medic") and v:GetAttribute("Count") == nil
		)
		local g2 = GachaService.Grant(p, "leaf_medic")
		check(checks, "grant_duplicate_returns_false", g2 == false and 1 or 0, 1, g2 == false)
		local dupSame = owns(p, "leaf_medic") and entriesNamed(p, "leaf_medic") == 1 and not anyCountAttribute(p)
		check(checks, "grant_duplicate_no_change", entriesNamed(p, "leaf_medic"), 1, dupSame)
		local dupNoExtra = #p.GachaData:GetChildren() == 1
		check(checks, "grant_duplicate_no_new_entry", #p.GachaData:GetChildren(), 1, dupNoExtra)
		local rejectOk = true
		for _, bad in { "no_such_car", "starter", "", 5, true, {} } do
			local okg, r = pcall(GachaService.Grant, p, bad)
			if not okg or r ~= nil then
				rejectOk = false
			end
		end
		local okNil, rNil = pcall(GachaService.Grant, p, nil)
		rejectOk = rejectOk and okNil and rNil == nil
		check(checks, "grant_unknown_returns_nil", rejectOk and 1 or 0, 1, rejectOk)
		check(
			checks,
			"grant_unknown_no_change",
			#p.GachaData:GetChildren(),
			1,
			#p.GachaData:GetChildren() == 1 and owns(p, "leaf_medic")
		)

		-- Roll through the service: counts Rolls, grants the rolled character
		local q = newTestPlayer(cleanup, "ServerTestGachaP2")
		GachaService.Setup(q)
		local id1, new1 = GachaService.Roll(q, Random.new(99))
		check(checks, "service_roll_valid_id", validIds[id1] and 1 or 0, 1, validIds[id1] == true)
		check(checks, "service_roll_first_is_new", new1 == true and 1 or 0, 1, new1 == true)
		check(checks, "service_roll_grants_character", owns(q, id1) and 1 or 0, 1, owns(q, id1))
		check(checks, "service_roll_increments_rolls", q:GetAttribute("Rolls") or -1, 1, q:GetAttribute("Rolls") == 1)
		local rng = Random.new(100)
		local rolledOwned, newMatches, newJudged = owns(q, id1), true, 0
		for _ = 1, 20 do
			local ownedBefore = {}
			for _, c in placeCast do
				ownedBefore[c.Id] = owns(q, c.Id)
			end
			local id, isNew = GachaService.Roll(q, rng)
			if not owns(q, id) then
				rolledOwned = false
			end
			-- a duplicate roll returns (id, false); a first discovery (id, true)
			if validIds[id] then
				newJudged += 1
				newMatches = newMatches and isNew == not ownedBefore[id]
			end
		end
		check(checks, "service_rolls_counted", q:GetAttribute("Rolls") or -1, 21, q:GetAttribute("Rolls") == 21)
		local uq = ownedUnique(q)
		check(
			checks,
			"service_rolls_all_granted",
			uq,
			"1..min(Rolls, base catalog)",
			rolledOwned and uq >= 1 and uq <= math.min(21, expectedBase) and GachaService.UniqueCount(q) == uq
		)
		check(
			checks,
			"service_roll_is_new_matches_ownership",
			newMatches and newJudged or 0,
			20,
			newMatches and newJudged == 20
		)
		check(checks, "service_roll_no_count_attribute", anyCountAttribute(q) and 1 or 0, 0, not anyCountAttribute(q))
		local okDefault, idD = pcall(GachaService.Roll, q)
		check(
			checks,
			"service_roll_default_rng",
			okDefault and validIds[idD] and 1 or 0,
			1,
			okDefault and validIds[idD] == true
		)

		-- Turbo luck (docs/SPAWN_AND_ROLLS_SPEC.md section 4). BRIEF (owner, 2026-10-01): "A turbo luck bar: every X
		-- auto rolls one roll gets multiplied luck." Every TURBO_EVERY-th roll (Rolls = 10, 20, ...) rolls at
		-- Luck * TURBO_LUCK; Roll returns (id, isNew, turboMulti).
		-- Owner, 2026-10-12 (docs/UPGRADE_TREE_SPEC.md section 4, design doc "Jett Fuel"): without a Turbo tier the
		-- 10th roll is x10 (was x5). Audit 2026-11-20 (commit c80e4de, design doc 4.21): x30 (was x10).
		check(checks, "turbo_every", GachaConfig.TURBO_EVERY or -1, 10, GachaConfig.TURBO_EVERY == 10)
		check(checks, "turbo_luck", GachaConfig.TURBO_LUCK or -1, 30, GachaConfig.TURBO_LUCK == 30)
		local turboApi = type(GachaConfig.IsTurbo) == "function" and type(GachaConfig.TurboProgress) == "function"
		check(checks, "turbo_api_exists", turboApi and 1 or 0, 1, turboApi)
		if turboApi then
			local isTurboBad = 0
			for n, want in
				{
					[0] = false,
					[1] = false,
					[5] = false,
					[9] = false,
					[10] = true,
					[11] = false,
					[19] = false,
					[20] = true,
					[30] = true,
					[100] = true,
					[-10] = false,
				}
			do
				local okT, got = pcall(GachaConfig.IsTurbo, n)
				if not okT or got ~= want then
					isTurboBad += 1
				end
			end
			check(checks, "turbo_is_turbo_values", isTurboBad, 0, isTurboBad == 0)
			local progressBad = 0
			for n, want in { [0] = 0, [1] = 1, [9] = 9, [10] = 0, [13] = 3, [20] = 0, [25] = 5, [99] = 9 } do
				local okT, got = pcall(GachaConfig.TurboProgress, n)
				if not okT or got ~= want then
					progressBad += 1
				end
			end
			check(checks, "turbo_progress_values", progressBad, 0, progressBad == 0)
		end
		-- 25 service rolls from 0: turboMulti is TURBO_LUCK on rolls 10 and 20 only, 1 on every other
		local tp = newTestPlayer(cleanup, "ServerTestGachaTurbo")
		GachaService.Setup(tp)
		local multiBad, turboRolls = 0, 0
		for k = 1, 25 do
			local okT, _, _, multi = pcall(GachaService.Roll, tp, Random.new(7000 + k))
			local want = k % 10 == 0 and 30 or 1
			if not okT or multi ~= want then
				multiBad += 1
			end
			if okT and multi == 30 then
				turboRolls += 1
			end
		end
		check(checks, "turbo_multi_every_10th_roll", multiBad, 0, multiBad == 0 and turboRolls == 2)
		check(checks, "turbo_rolls_counted", tp:GetAttribute("Rolls") or -1, 25, tp:GetAttribute("Rolls") == 25)
		-- The turbo roll really uses Luck * 30 (x10 before c80e4de): with a seed where luck and luck * 30 pick different characters, the service's
		-- 10th roll matches GachaConfig.Roll at luck * 30 and its 11th roll matches it at plain luck.
		-- Upgrade tree phase 2 (docs/UPGRADE_TREE_DESIGN.md "Turbo"): the turbo rhythm comes from the saved
		-- TurboCount (rolls since the last turbo roll, player attribute), no longer from Rolls, so the jump to "9
		-- rolls done" sets both (a design change, not a loosening: the 10th roll is still the turbo roll).
		local tq = newTestPlayer(cleanup, "ServerTestGachaTurboLuck")
		GachaService.Setup(tq)
		local luck = GachaService.Luck(tq)
		local seed, idTurbo, idPlain = nil, nil, nil
		for sd = 1, 5000 do
			local a = GachaConfig.Roll(Random.new(sd), luck * 30)
			local b = GachaConfig.Roll(Random.new(sd), luck)
			if a ~= b then
				seed, idTurbo, idPlain = sd, a, b
				break
			end
		end
		check(checks, "turbo_seed_found", seed or -1, 1, seed ~= nil)
		if seed then
			metrics.turboSeed = seed
			tq:SetAttribute("Rolls", 9)
			tq:SetAttribute("TurboCount", 9)
			local okA, idA, _, mA = pcall(GachaService.Roll, tq, Random.new(seed))
			local turboOk = okA and idA == idTurbo and mA == 30 and tq:GetAttribute("Rolls") == 10
			check(checks, "turbo_roll_uses_luck_x10", turboOk and 1 or 0, 1, turboOk)
			local okB, idB, _, mB = pcall(GachaService.Roll, tq, Random.new(seed))
			local plainOk = okB and idB == idPlain and mB == 1 and tq:GetAttribute("Rolls") == 11
			check(checks, "turbo_next_roll_plain_luck", plainOk and 1 or 0, 1, plainOk)
			tq:SetAttribute("Rolls", 19)
			tq:SetAttribute("TurboCount", 9)
			local okC, idC, _, mC = pcall(GachaService.Roll, tq, Random.new(seed))
			local turbo20 = okC and idC == idTurbo and mC == 30 and tq:GetAttribute("Rolls") == 20
			check(checks, "turbo_roll_20th_uses_luck_x10", turbo20 and 1 or 0, 1, turbo20)
		end
		-- BRIEF (owner, 2026-10-13; ROLL_ANIMATION_SPEC `RollResult` bullet): Roll returns the roll's luck as its
		-- 6th value: GachaService.Luck(player) at that moment, without the turbo multi (the TURBO badge shows that).
		do
			local tl = newTestPlayer(cleanup, "ServerTestGachaRollLuck")
			GachaService.Setup(tl)
			local wantLuck = GachaService.Luck(tl)
			local okL, _, _, mL, _, _, luckL = pcall(GachaService.Roll, tl, Random.new(8001))
			local plainLuckOk = okL and mL == 1 and type(luckL) == "number" and luckL == wantLuck
			check(checks, "service_roll_returns_luck", type(luckL) == "number" and luckL or -1, wantLuck, plainLuckOk)
			tl:SetAttribute("TurboCount", 9)
			local okM, _, _, mM, _, _, luckM = pcall(GachaService.Roll, tl, Random.new(8002))
			-- turbo x30 since c80e4de (UpgradeConfig.BASE_TURBO.Multi, no Turbo tier owned)
			local turboLuckOk = okM
				and mM == sharedModule("UpgradeConfig").BASE_TURBO.Multi
				and type(luckM) == "number"
				and luckM == wantLuck
				and luckM == GachaService.Luck(tl)
			check(
				checks,
				"service_roll_luck_excludes_turbo",
				type(luckM) == "number" and luckM or -1,
				wantLuck,
				turboLuckOk
			)
		end

		-- Remotes exist (GachaService.Start is called by Main at boot)
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local equipR = remotes and remotes:FindFirstChild("EquipCharacter")
		local allocR = remotes and remotes:FindFirstChild("AllocateStat")
		local remotesOk = equipR ~= nil and equipR:IsA("RemoteEvent") and allocR ~= nil and allocR:IsA("RemoteEvent")
		check(checks, "remotes_exist", remotesOk and 1 or 0, 1, remotesOk)

		-- Auto-roll: about one roll every ROLL_INTERVAL seconds, then Stop stops it
		while os.clock() - autoStart < AUTO_ROLL_WAIT do
			task.wait(0.1)
		end
		local autoRolls = pa:GetAttribute("Rolls") or -1
		metrics.autoRolls = autoRolls
		check(checks, "auto_roll_rate", autoRolls, "3..4 (+-1)", autoRolls >= 2 and autoRolls <= 5)
		-- audit 2026-11-29 T-05: 10 s at one roll every 3 s (design doc section 3, CHARACTER_GACHA_SPEC.md:34) is 3 or 4
		-- rolls, whatever the phase of the first; 2 or 5 is a wrong interval, not jitter.
		check(checks, "auto_roll_rate_exact", autoRolls, "3..4", autoRolls >= 3 and autoRolls <= 4)
		local ua = ownedUnique(pa)
		check(
			checks,
			"auto_roll_grants_characters",
			ua,
			"1..min(Rolls, base catalog)",
			ua >= 1 and ua <= math.min(autoRolls, expectedBase)
		)
		local okStop = type(autoHandle) == "table" and pcall(autoHandle.Stop, autoHandle)
		autoHandle = nil
		local atStop = pa:GetAttribute("Rolls")
		task.wait((GachaConfig.ROLL_INTERVAL or 3) + 1.5)
		local after = pa:GetAttribute("Rolls")
		check(checks, "auto_roll_stop", (after or 0) - (atStop or 0), 0, okStop and after == atStop)
	end)
	if autoHandle then
		pcall(autoHandle.Stop, autoHandle)
	end
	if not okBody then
		check(checks, "gacha_service_no_error", 0, tostring(err), false)
	end
	for _, inst in cleanup do
		inst:Destroy()
	end
	return result("gacha", checks, metrics)
end

-- Index: discoveries -> stat points, allocation, equip, multipliers, and their effect on race gain and pad pay.
function Scenarios.index()
	local checks = {}
	local CharacterCatalog, GachaConfig, GachaService = gachaModules()
	local RaceService = serverModule("RaceService")
	local RaceConfig = sharedModule("RaceConfig")
	local Money = serverModule("MoneyService")
	local PlayerData = serverModule("PlayerData")
	local apiOk = CharacterCatalog ~= nil
		and GachaConfig ~= nil
		and GachaService ~= nil
		and RaceService ~= nil
		and RaceConfig ~= nil
		and Money ~= nil
		and PlayerData ~= nil
		and type(GachaConfig.EarnedPoints) == "function"
		and type(GachaConfig.Multis) == "function"
		and type(GachaService.Setup) == "function"
		and type(GachaService.Grant) == "function"
		and type(GachaService.Equip) == "function"
		and type(GachaService.Allocate) == "function"
		and type(GachaService.UniqueCount) == "function"
		and type(GachaService.EarnedPoints) == "function"
		and type(GachaService.FreePoints) == "function"
		and type(GachaService.Cruise) == "function"
		and type(RaceConfig.Cruise) == "function"
		and type(GachaService.MoneyMulti) == "function"
		and type(GachaService.Luck) == "function"
		and type(RaceService.BuildRoute) == "function"
		and type(RaceService.NewRun) == "function"
	check(checks, "index_api_exists", apiOk and 1 or 0, 1, apiOk)
	if not apiOk then
		return result("index", checks, {})
	end
	local metrics = {}
	local function call(fn, ...)
		local ok, r = pcall(fn, ...)
		if ok then
			return r
		end
		return nil
	end

	-- Pure rules
	local earnedOk = true
	for _, pair in { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 3, 1 }, { 5, 1 }, { 6, 2 }, { 7, 2 }, { 9, 3 }, { 30, 10 } } do
		if call(GachaConfig.EarnedPoints, pair[1]) ~= pair[2] then
			earnedOk = false
		end
	end
	check(checks, "earned_points_every_3_unique", earnedOk and 1 or 0, 1, earnedOk)
	local earnedBadOk = call(GachaConfig.EarnedPoints, nil) == 0
	for _, bad in { 0 / 0, -3, "9", true, {}, -math.huge } do
		if call(GachaConfig.EarnedPoints, bad) ~= 0 then
			earnedBadOk = false
		end
	end
	check(checks, "earned_points_bad_input_zero", earnedBadOk and 1 or 0, 1, earnedBadOk)
	-- design doc 4.19: the Workshop point is retired; Stamina is the fourth stat (c2)
	local function multisMatch(m, speed, money, luck, stamina)
		return type(m) == "table"
			and nearly(m.Speed, speed)
			and nearly(m.Money, money)
			and nearly(m.Luck, luck)
			and nearly(m.Stamina, stamina)
			and m.Workshop == nil
	end
	local mm = call(GachaConfig.Multis, { Speed = 2, Money = 3, Luck = 4, Stamina = 5 })
	check(
		checks,
		"multis_formula",
		mm and mm.Speed or -1,
		1.04,
		multisMatch(mm, 1 + 0.02 * 2, 1 + 0.1 * 3, 1 + 0.05 * 4, 1 + 0.05 * 5)
	)
	check(checks, "multis_empty_all_one", 1, 1, multisMatch(call(GachaConfig.Multis, {}), 1, 1, 1, 1))
	local mb = call(GachaConfig.Multis, { Speed = "x", Money = 0 / 0, Luck = true, Stamina = nil })
	check(checks, "multis_bad_entries_zero", 1, 1, multisMatch(mb, 1, 1, 1, 1))

	local cleanup = {}
	local models = {}
	local runs = {}
	local connections = {}
	local okBody, err = pcall(function()
		-- Points from discoveries
		local p = newTestPlayer(cleanup, "ServerTestIndexP1")
		GachaService.Setup(p)
		local function pts(pl)
			return GachaService.UniqueCount(pl), GachaService.EarnedPoints(pl), GachaService.FreePoints(pl)
		end
		local u, e, f = pts(p)
		check(checks, "fresh_zero_points", e, 0, u == 0 and e == 0 and f == 0 and p:GetAttribute("StatPoints") == 0)
		check(checks, "allocate_fails_at_zero_free", 0, 0, GachaService.Allocate(p, "Speed") == false)
		check(
			checks,
			"allocate_zero_free_no_change",
			p:GetAttribute("Alloc_Speed") or -1,
			0,
			p:GetAttribute("Alloc_Speed") == 0
		)
		GachaService.Grant(p, "sea_navigator")
		GachaService.Grant(p, "leaf_medic")
		u, e = pts(p)
		check(checks, "two_unique_zero_points", e, 0, u == 2 and e == 0)
		for _ = 1, 5 do
			GachaService.Grant(p, "leaf_medic")
			GachaService.Grant(p, "sea_navigator")
		end
		u, e = pts(p)
		check(checks, "duplicates_never_count", u, 2, u == 2 and e == 0 and p:GetAttribute("StatPoints") == 0)
		GachaService.Grant(p, "leaf_copycat")
		u, e, f = pts(p)
		check(checks, "three_unique_one_point", e, 1, u == 3 and e == 1 and f == 1)
		check(
			checks,
			"stat_points_attribute_after_grant",
			p:GetAttribute("StatPoints") or -1,
			1,
			p:GetAttribute("StatPoints") == 1
		)

		-- Allocation validation
		local rejectOk = true
		for _, bad in { "Bogus", "speed", "SPEED", "", "Alloc_Speed", 5, true, {} } do
			local oka, r = pcall(GachaService.Allocate, p, bad)
			if not oka or r == true then
				rejectOk = false
			end
		end
		local okn, rn = pcall(GachaService.Allocate, p, nil)
		rejectOk = rejectOk and okn and rn ~= true
		check(checks, "allocate_rejects_bad_names", rejectOk and 1 or 0, 1, rejectOk)
		check(
			checks,
			"allocate_rejected_keeps_point",
			p:GetAttribute("StatPoints") or -1,
			1,
			p:GetAttribute("StatPoints") == 1
		)
		local a1 = GachaService.Allocate(p, "Speed")
		check(checks, "allocate_speed_succeeds", a1 == true and 1 or 0, 1, a1 == true)
		check(
			checks,
			"allocate_increments_alloc",
			p:GetAttribute("Alloc_Speed") or -1,
			1,
			p:GetAttribute("Alloc_Speed") == 1
		)
		check(
			checks,
			"allocate_decrements_stat_points",
			p:GetAttribute("StatPoints") or -1,
			0,
			p:GetAttribute("StatPoints") == 0 and GachaService.FreePoints(p) == 0
		)
		local a2 = GachaService.Allocate(p, "Speed")
		check(
			checks,
			"allocate_beyond_earned_fails",
			a2 == false and 1 or 0,
			1,
			a2 == false and p:GetAttribute("Alloc_Speed") == 1
		)
		-- design doc 4.13: each Speed point adds SPEED_PER_POINT to the cruise multi
		local starterSpec = CharacterCatalog.Get("starter")
		local function cruiseOf(id, multi)
			return RaceConfig.Cruise(CharacterCatalog.Get(id), multi)
		end
		local onePoint = 1 + GACHA_PER_POINT.Speed
		check(
			checks,
			"cruise_with_1_speed_point",
			GachaService.Cruise(p),
			cruiseOf("starter", onePoint),
			nearly(GachaService.Cruise(p), cruiseOf("starter", onePoint))
		)
		check(checks, "money_multi_unchanged", GachaService.MoneyMulti(p), 1, nearly(GachaService.MoneyMulti(p), 1))
		check(checks, "luck_unchanged", GachaService.Luck(p), 1, nearly(GachaService.Luck(p), 1))
		for _, c in GACHA_SEED do
			GachaService.Grant(p, c.Id)
		end
		u, e, f = pts(p)
		check(
			checks,
			"seven_unique_two_points",
			e,
			2,
			u == 7 and e == 2 and f == 1 and p:GetAttribute("StatPoints") == 1
		)
		local aL = GachaService.Allocate(p, "Luck")
		check(
			checks,
			"allocate_luck",
			GachaService.Luck(p),
			1.05,
			aL == true and nearly(GachaService.Luck(p), 1 + 0.05)
		)
		check(checks, "allocate_luck_no_more_points", 0, 0, GachaService.Allocate(p, "Money") == false)

		-- Fresh player: every multiplier exactly 1 (also with no GachaService.Setup at all)
		local fresh = newTestPlayer(cleanup, "ServerTestIndexFresh")
		GachaService.Setup(fresh)
		local freshOk = GachaService.Cruise(fresh) == RaceConfig.Cruise(starterSpec)
			and GachaService.MoneyMulti(fresh) == 1
			and GachaService.Luck(fresh) == 1
		check(checks, "fresh_multis_one", freshOk and 1 or 0, 1, freshOk)
		local bare = newTestPlayer(cleanup, "ServerTestIndexBare")
		local bareOk = call(GachaService.Cruise, bare) == RaceConfig.Cruise(starterSpec)
			and call(GachaService.MoneyMulti, bare) == 1
			and call(GachaService.Luck, bare) == 1
		check(checks, "no_setup_multis_one", bareOk and 1 or 0, 1, bareOk)

		-- Equip
		local eq = newTestPlayer(cleanup, "ServerTestIndexEquip")
		GachaService.Setup(eq)
		local eqBadOk = GachaService.Equip(eq, "leaf_copycat") == false
			and GachaService.Equip(eq, "no_such_car") == false
			and call(GachaService.Equip, eq, 5) ~= true
			and call(GachaService.Equip, eq, nil) ~= true
		check(
			checks,
			"equip_not_owned_rejected",
			eqBadOk and 1 or 0,
			1,
			eqBadOk and eq:GetAttribute("EquippedCharacter") == "starter"
		)
		GachaService.Grant(eq, "leaf_copycat")
		local eqOk = GachaService.Equip(eq, "leaf_copycat")
		check(
			checks,
			"equip_owned_accepted",
			eqOk == true and 1 or 0,
			1,
			eqOk == true and eq:GetAttribute("EquippedCharacter") == "leaf_copycat"
		)
		-- design doc 4.13: cruise is fixed by rarity x category; the catalog SpeedMulti never enters it
		-- (retired: ShownSpeedMulti / SpeedGainMulti, no Speed stat or gain, owner 2026-11-01)
		local kart = CharacterCatalog.Get("leaf_copycat")
		local kartCruise = kart and RaceConfig.Cruise(kart) or -1
		check(
			checks,
			"cruise_ignores_catalog_speed_multi",
			call(GachaService.Cruise, eq) or -1,
			kartCruise,
			kart ~= nil and kart.SpeedMulti > 1 and nearly(call(GachaService.Cruise, eq), kartCruise)
		)
		-- the slot's aura and trail each scale its cruise, damped (RaceConfig.ItemCruiseMulti, design doc 4.13)
		local MarketConfig = sharedModule("MarketConfig")
		local galaxy = MarketConfig and MarketConfig.Get("Aura", "galaxy_aura")
		local void = MarketConfig and MarketConfig.Get("Trail", "void_trail")
		eq:SetAttribute("Slot1Aura", "galaxy_aura")
		task.wait() -- attribute listeners may run deferred
		local wantAura = galaxy and kartCruise * RaceConfig.ItemCruiseMulti(galaxy.SpeedMulti) or -1
		check(
			checks,
			"cruise_times_damped_aura",
			call(GachaService.Cruise, eq) or -1,
			wantAura,
			galaxy ~= nil and galaxy.SpeedMulti > 1 and nearly(call(GachaService.Cruise, eq), wantAura)
		)
		eq:SetAttribute("Slot1Trail", "void_trail") -- the attribute must refresh on the trail alone
		task.wait()
		local wantBoth = void and wantAura * RaceConfig.ItemCruiseMulti(void.SpeedMulti) or -1
		check(
			checks,
			"cruise_times_damped_aura_and_trail",
			call(GachaService.Cruise, eq) or -1,
			wantBoth,
			void ~= nil and void.SpeedMulti > 1 and nearly(call(GachaService.Cruise, eq), wantBoth)
		)
		local cruiseAttr = eq:GetAttribute("Cruise")
		check(
			checks,
			"cruise_attr_refreshes_on_trail",
			type(cruiseAttr) == "number" and cruiseAttr or -1,
			wantBoth,
			nearly(cruiseAttr, wantBoth)
		)
		eq:SetAttribute("Slot1Trail", nil)
		eq:SetAttribute("Slot1Aura", nil)
		GachaService.Equip(eq, "starter")
		task.wait()
		local cruiseBack = eq:GetAttribute("Cruise")
		check(
			checks,
			"cruise_attr_follows_reequip",
			type(cruiseBack) == "number" and cruiseBack or -1,
			RaceConfig.Cruise(starterSpec),
			nearly(cruiseBack, RaceConfig.Cruise(starterSpec))
		)
		GachaService.Equip(eq, "leaf_copycat")
		-- The Speed point multi applies to whichever character is equipped.
		GachaService.Equip(p, "leaf_copycat")
		check(
			checks,
			"cruise_speed_point_on_equipped",
			GachaService.Cruise(p),
			cruiseOf("leaf_copycat", onePoint),
			nearly(GachaService.Cruise(p), cruiseOf("leaf_copycat", onePoint))
		)
		GachaService.Equip(p, "db_tyrant")
		check(
			checks,
			"cruise_after_reequip",
			GachaService.Cruise(p),
			cruiseOf("db_tyrant", onePoint),
			nearly(GachaService.Cruise(p), cruiseOf("db_tyrant", onePoint))
		)
		local backOk = GachaService.Equip(p, "starter")
		check(
			checks,
			"equip_starter_always_allowed",
			GachaService.Cruise(p),
			cruiseOf("starter", onePoint),
			backOk == true
				and p:GetAttribute("EquippedCharacter") == "starter"
				and nearly(GachaService.Cruise(p), cruiseOf("starter", onePoint))
		)

		-- Money: the pad pays floor(Cash * MoneyMulti)
		local spec = TrackRegistry.Chain()[1]
		local entries = {}
		for k = 1, 2 do
			local origin = CFrame.new(INDEX_ORIGIN + Vector3.new((k - 1) * 3000, TrackBuilder.TRACK_LIFT or 0, 0))
			local model, layout = TrackBuilder.Build(spec, origin)
			model.Name = "ServerTestIndexTrack" .. k
			model.Parent = Workspace
			table.insert(models, model)
			entries[k] = { Layout = layout, Origin = origin, Model = model, Number = spec.Number }
		end
		local pad = models[1]:FindFirstChild("WinPad", true)
		local cash = TrackBuilder.CashFor(spec.Number)
		local pm = newTestPlayer(cleanup, "ServerTestIndexMoney")
		Money.Setup(pm)
		GachaService.Setup(pm)
		for _, c in GACHA_SEED do
			GachaService.Grant(pm, c.Id)
		end
		GachaService.Allocate(pm, "Money")
		GachaService.Allocate(pm, "Money")
		local mMulti = GachaService.MoneyMulti(pm)
		check(checks, "money_multi_two_points", mMulti, 1.2, nearly(mMulti, 1 + 0.1 * 2))
		local paid = Money.Collect(pm, pad, 5000)
		local want = math.floor(cash * mMulti)
		check(
			checks,
			"collect_pays_cash_times_money_multi",
			paid or -1,
			want,
			pad ~= nil and paid == want and want > cash
		)
		check(checks, "collect_multi_balance", pm.leaderstats.Money.Value, want, pm.leaderstats.Money.Value == want)
		local pf = newTestPlayer(cleanup, "ServerTestIndexMoneyFresh")
		Money.Setup(pf)
		GachaService.Setup(pf)
		local paidF = Money.Collect(pf, pad, 5000)
		check(checks, "collect_fresh_player_pays_cash", paidF or -1, cash, paidF == cash)

		-- Run cruise follows the equipped character: two identical runs, the starter vs a Rare leaf_copycat
		-- (World 2: its stand-in, since leaf_copycat runs at a tenth there, slower than the starter).
		local INDEX_FAST_ID = require(script.Parent.AcceptanceSupport).worldChar("leaf_copycat")
		-- retired: race gain ratio checks (no Speed gain, design doc 4.13). Building the tracks causes long frames,
		-- so wait for the world to settle before the runs start.
		local settleStart, streak = os.clock(), 0
		while os.clock() - settleStart < INDEX_SETTLE_CAP do
			local sdt = RunService.Heartbeat:Wait()
			streak = sdt < INDEX_SETTLE_MAX_DT and streak + 1 or 0
			if os.clock() - settleStart >= INDEX_SETTLE_MIN and streak >= INDEX_SETTLE_FRAMES then
				break
			end
		end
		metrics.settleSeconds = round(os.clock() - settleStart)
		local results = {}
		for k = 1, 2 do
			local route = RaceService.BuildRoute({ entries[k] })
			local runner = Runner.new()
			runner.Name = "ServerTestIndexRunner" .. k
			runner:PivotTo(models[k].Start.CFrame + Vector3.new(0, Runner.LIFT, 0))
			runner.Parent = Workspace
			table.insert(models, runner)
			local player = newTestPlayer(cleanup, "ServerTestIndexRacer" .. k)
			Money.Setup(player)
			PlayerData.Setup(player)
			GachaService.Setup(player)
			if k == 2 then
				GachaService.Grant(player, INDEX_FAST_ID)
				GachaService.Equip(player, INDEX_FAST_ID)
			end
			local run = RaceService.NewRun(runner, route, player, nil)
			table.insert(runs, run)
			results[k] = {
				player = player,
				root = runner.PrimaryPart,
				target = run.TargetSpeed,
			}
		end
		local raceMaxDt = 0
		local integrate = RunService.PreSimulation:Connect(function(dt)
			raceMaxDt = math.max(raceMaxDt, dt)
		end)
		table.insert(connections, integrate)
		frames(INDEX_RACE_SECONDS)
		integrate:Disconnect()
		for _, run in runs do
			run:Destroy()
		end
		metrics.raceMaxDt = round(raceMaxDt)
		runs = {}
		-- design doc 4.13: the run cruises at the character's fixed cruise (rarity x category, SpeedMulti ignored)
		local want1, want2 = RaceConfig.Cruise(starterSpec), RaceConfig.Cruise(CharacterCatalog.Get(INDEX_FAST_ID))
		check(
			checks,
			"race_cruise_scales_with_character",
			results[2].target or -1,
			want2,
			type(results[1].target) == "number"
				and type(results[2].target) == "number"
				and want2 > want1
				and math.abs(results[1].target - want1) <= 0.01 * want1
				and math.abs(results[2].target - want2) <= 0.01 * want2
		)
	end)
	for _, conn in connections do
		conn:Disconnect()
	end
	for _, run in runs do
		pcall(run.Destroy, run)
	end
	if not okBody then
		check(checks, "index_no_error", 0, tostring(err), false)
	end
	for _, m in models do
		m:Destroy()
	end
	for _, inst in cleanup do
		inst:Destroy()
	end
	return result("index", checks, metrics)
end

-- NPC racer + multiplayer pass-through (contract: docs/NPC_RACER_SPEC.md).
-- BRIEF (user, 2026-10-01): "One NPC racer per track. For now it is the starter car in a different colour per
-- track: red on Track 1, a different colour on every other track. The model must be swappable per track later.
-- The NPC runs in the LEFT lane; the player keeps the right-hand lane. The NPC race starts automatically every
-- time the player starts a track. The NPC is per player: other players never see it (never in the server
-- Workspace). NPC speeds rise per track: very easy on Track 1, increasing on every later track. If the NPC reaches
-- the finish of the track before the player, the player LOSES. The race still plays out, then the player sees a
-- loser screen and is sent back to the start of Track 1 where the Track 1 race starts again. A track's checkpoint
-- money is paid only when the player WINS that track; money from checkpoints already won is kept. Floating text
-- above each NPC, proximity based, editable, default track01_NPC, track02_NPC, ... Players pass through each other."
-- OWNER CHANGE 2026-10-20 (docs/NPC_RACER_SPEC.md): every NPC is much harder, Track 1 included: Track 1's NPC is
-- faster than RaceConfig.BASE_SPEED (a stat-0 starter character loses; retired: design doc 4.13, a Common wins
-- Track 1; owner 2026-11-03 keeps Track 1 balance, so npc_track1_beats_beginner is retired). NPCs are skinned as catalog characters
-- (NpcConfig.Tracks[n].Model -> the rig's CharacterId).
-- OWNER CHANGE 2026-11-03 (design doc 4.26, docs/NPC_RIVAL_SPEC.md): every NPC is a named enemy (NpcConfig.Tracks[n].Label).
-- Its indicator (the name over an arrow) is drawn by the owning client (Client/NpcRacerView, checked by ui_billboards);
-- the built model has no label, and the brief's proximity label is retired.
local NPC_ORIGIN = Vector3.new(40000, 0, 0)
local MULTI_ORIGIN = Vector3.new(-40000, 0, 0)
local NPC_LOSE_SCREEN = 1 -- s: LoseScreenSeconds used by the test runs
local NPC_SLOW = 5 -- studs/s: an NPC every player beats (well under the starter's cruise)
local NPC_FAST = 60 -- studs/s: an NPC a fresh player (the starter's cruise) can not beat
local NPC_RESET_RADIUS = 15 -- studs (horizontal) from Track 1's race start after a reset
local NPC_FINISH_RADIUS = 25 -- studs (horizontal) from the track's finish pose when its Result arrives
local NPC_TIME_SLACK = 1 -- s between the run's own times and the test's clock
local NPC_POSE_TOLERANCE = 2 -- studs (horizontal) PoseAt may be from the lane waypoint
local NPC_SCAN_INTERVAL = 1 -- s between scans of the server Workspace for NPC models

local function colorClose(a, b)
	return typeof(a) == "Color3"
		and typeof(b) == "Color3"
		and math.abs(a.R - b.R) <= 1.5 / 255
		and math.abs(a.G - b.G) <= 1.5 / 255
		and math.abs(a.B - b.B) <= 1.5 / 255
end

local function isFiniteNumber(x)
	return type(x) == "number" and x == x and x > -math.huge and x < math.huge
end

local function num(x)
	return isFiniteNumber(x) and x or -1
end

local function npcModelInWorkspace()
	for _, d in Workspace:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("IsNpc") ~= nil then
			return true
		end
	end
	return false
end

-- Builds the first two chain tracks at `base` the way Main chains them. Returns entries and the models.
local function buildNpcChain(base, prefix, specs)
	local models, entries = {}, {}
	local origin = CFrame.new(base + Vector3.new(0, TrackBuilder.TRACK_LIFT or 0, 0))
	for i = 1, 2 do
		local model, layout = TrackBuilder.Build(specs[i], origin)
		model.Name = prefix .. i
		model.Parent = Workspace
		table.insert(models, model)
		entries[i] = { Layout = layout, Origin = origin, Model = model, Number = specs[i].Number }
		origin = TrackBuilder.EndCFrame(layout, origin)
	end
	return entries, models
end

-- Recorded events of racer r of a type (and track), optionally only those that arrived after time `after`.
local function npcFind(r, typ, track, after)
	for _, rec in r.Events do
		local ev = rec.Event
		if ev.Type == typ and (track == nil or ev.Track == track) and (after == nil or rec.T >= after) then
			return rec
		end
	end
	return nil
end

local function npcAll(r, typ)
	local out = {}
	for _, rec in r.Events do
		if rec.Event.Type == typ then
			table.insert(out, rec)
		end
	end
	return out
end

-- One player's NPC-mode run: a real runner, a fake player (Folder) running character `charId` (nil = the starter),
-- every race event recorded with the test's clock, the runner's position, up-vector and balance at arrival.
local function newNpcRacer(api, route, startCF, tag, charId, speeds, runnerGroup)
	local runner = Runner.new()
	runner.Name = "ServerTestNpcRunner_" .. tag
	runner:PivotTo(startCF)
	if runnerGroup then
		for _, part in runner:GetDescendants() do
			if part:IsA("BasePart") then
				part.CollisionGroup = runnerGroup -- what RaceService.Attach does for a real player's runner
			end
		end
	end
	runner.Parent = Workspace
	local player = Instance.new("Folder")
	player.Name = "ServerTestNpcPlayer_" .. tag
	player.Parent = Workspace
	local r = {
		Tag = tag,
		Runner = runner,
		Player = player,
		Root = runner.PrimaryPart,
		Events = {},
		ok = false,
		stopped = false,
		minUpOwn = 1,
		flips = 0,
		flippedFor = 0,
		wasFlipped = false,
		dev = 0,
		devActive = true,
		idx = 1,
		clock0 = os.clock(),
	}
	local okSetup = pcall(function()
		api.Money.Setup(player)
		api.PlayerData.Setup(player)
		if charId then
			local Gacha = serverModule("GachaService")
			Gacha.Grant(player, charId)
			assert(Gacha.Equip(player, charId), "could not equip " .. charId)
		end
	end)
	if not okSetup then
		r.err = "PlayerData.Setup failed"
		return r
	end
	r.Money = player.leaderstats:FindFirstChild("Money")
	local options = {
		Loop = true,
		Npc = true,
		NpcSpeeds = speeds,
		LoseScreenSeconds = NPC_LOSE_SCREEN,
		OnRaceEvent = function(ev)
			if type(ev) ~= "table" then
				return
			end
			local root = runner.PrimaryPart
			table.insert(r.Events, {
				Event = ev,
				T = os.clock() - r.clock0,
				Pos = root and root.Position or Vector3.zero,
				UpY = root and root.CFrame.UpVector.Y or -1,
				Money = r.Money and r.Money.Value or -1,
			})
		end,
	}
	local okRun, run = pcall(api.RaceService.NewRun, runner, route, player, options)
	if not okRun or type(run) ~= "table" then
		r.err = tostring(run)
		return r
	end
	r.Run = run
	r.ok = true
	return r
end

-- Per-frame measurements for racer r: tilt, flips, route deviation (after the 3 s grace, until the first Result),
-- and the runner's pose 0.2 s after the first Reset.
local function stepNpcRacer(r, dt, wps)
	if not r.ok then
		return
	end
	local root = r.Root
	local now = os.clock() - r.clock0
	local up = root.CFrame.UpVector.Y
	r.minUpOwn = math.min(r.minUpOwn, up) -- spec section 2: upright everywhere, loops included
	if up < PhysicsTargets.lap.MinUpY then
		r.flippedFor += dt
		if not r.wasFlipped and r.flippedFor > 1 then
			r.flips += 1
			r.wasFlipped = true
		end
	else
		r.flippedFor, r.wasFlipped = 0, false
	end
	if r.devActive and npcFind(r, "Result") then
		r.devActive = false
	end
	if r.devActive then
		-- the rig's feet (bounding-box bottom) run on the path, as the car chassis did at ride height
		local bcf, bsize = r.Runner:GetBoundingBox()
		local pos = bcf.Position - bcf.UpVector * (bsize.Y / 2)
		local n = #wps
		local bestD = math.huge
		for i = r.idx, math.min(r.idx + 25, n) do
			local d = (wps[i] - pos).Magnitude
			if d < bestD then
				bestD, r.idx = d, i
			end
		end
		if now > 3 then
			local dist = nearestOnPolyline(wps, pos, math.max(r.idx - 3, 1), math.min(r.idx + 3, n - 1))
			r.dev = math.max(r.dev, dist)
		end
	end
	local reset = npcFind(r, "Reset")
	if reset and not r.resetPose and now - reset.T >= 0.2 then
		r.resetPose = root.CFrame
	end
end

local function endNpcRacer(r)
	local run = r.Run
	if run then
		r.snap = {
			MinUpY = run.MinUpY,
			PaidTotal = run.PaidTotal,
			Payouts = run.Payouts,
			Wins = run.Wins,
			Losses = run.Losses,
			Resets = run.Resets,
			RaceTrack = run.RaceTrack,
			Results = type(run.Results) == "table" and #run.Results or -1,
			-- read before Destroy (NPC wins are already paid at each finish; the Unbanked attribute is gone)
			UnbankedAttr = r.Player:GetAttribute("Unbanked"),
			BalanceBeforeDestroy = r.Money and r.Money.Value or -1,
		}
		pcall(function()
			run:Destroy()
		end)
		r.snap.PaidTotalAfter = run.PaidTotal
		r.snap.PayoutsAfter = run.Payouts
		r.snap.UnbankedAttrAfter = r.Player:GetAttribute("Unbanked")
	else
		r.snap = {}
	end
	r.balance = r.Money and r.Money.Value or -1
	r.Runner:Destroy()
	r.Player:Destroy()
end

-- Tilt / flip checks for one NPC-mode run.
local function checkNpcStability(checks, pre, r)
	local strict = PhysicsTargets.lap.MinUpYStrict
	local rm = isFiniteNumber(r.snap.MinUpY) and r.snap.MinUpY or -1
	local worst = math.min(rm, r.minUpOwn)
	check(checks, pre .. "_never_tilted", worst, strict, type(strict) == "number" and worst >= strict)
	-- flip recovery retired with the car (docs/WORLD_REDESIGN_SPEC.md section 2): the up-vector flip count stays
	check(checks, pre .. "_no_flips", r.flips, 0, r.flips == 0)
end

-- Lost track `lost` (by racer r): nothing paid for it, an immediate Reset to Track 1 naming the lost checkpoint,
-- the runner back at Track 1's start upright and facing along the path, and a new Track 1 Start.
local function checkNpcLoseReset(checks, pre, r, lost, wps)
	local res = npcFind(r, "Result", lost)
	local reset = res and npcFind(r, "Reset", nil, res.T)
	check(
		checks,
		pre .. "_reset_event",
		reset and 1 or 0,
		1,
		reset ~= nil and reset.Event.Track == 1 and reset.Event.LostAt == lost
	)
	local delay = (reset and res) and reset.T - res.T or -1
	check(checks, pre .. "_reset_immediate", delay, 0, reset ~= nil and delay >= -0.1 and delay <= 0.25)
	local pose = r.resetPose
	local d = pose and hdist(pose.Position, wps[1]) or -1
	check(checks, pre .. "_reset_to_track1_start", d, NPC_RESET_RADIUS, pose ~= nil and d <= NPC_RESET_RADIUS)
	local up = pose and pose.UpVector.Y or -1
	check(checks, pre .. "_reset_upright", up, 0.9, up >= 0.9)
	local dir = flatV(wps[2] - wps[1])
	local facing = (pose and dir.Magnitude > 1e-6) and flatV(pose.LookVector):Dot(dir.Unit) or -1
	check(checks, pre .. "_reset_faces_path", facing, 0.9, facing >= 0.9)
	local restart = reset and npcFind(r, "Start", 1, reset.T - 0.05)
	check(checks, pre .. "_restarts_track1", restart and 1 or 0, 1, restart ~= nil)
	local rt = r.snap.RaceTrack
	check(checks, pre .. "_race_track_back_to_1", type(rt) == "number" and rt or -1, 1, rt == 1)
	local resets = r.snap.Resets
	check(checks, pre .. "_resets_counted", type(resets) == "number" and resets or -1, 1, resets == 1)
end

function Scenarios.npc()
	local checks = {}
	local metrics = {}
	local NpcConfig = sharedModule("NpcConfig")
	local NpcRacer = sharedModule("NpcRacer")
	local RaceConfig = sharedModule("RaceConfig")
	local PathDriver = sharedModule("PathDriver")
	local api = {
		RaceService = serverModule("RaceService"),
		Money = serverModule("MoneyService"),
		PlayerData = serverModule("PlayerData"),
	}
	local apiOk = NpcConfig ~= nil
		and NpcRacer ~= nil
		and RaceConfig ~= nil
		and PathDriver ~= nil
		and api.RaceService ~= nil
		and api.Money ~= nil
		and api.PlayerData ~= nil
		and type(NpcConfig.For) == "function"
		and type(NpcConfig.Tracks) == "table"
		and type(NpcRacer.LanePath) == "function"
		and type(NpcRacer.Profile) == "function"
		and type(NpcRacer.PoseAt) == "function"
		and type(NpcRacer.ChainEntries) == "function"
		and type(NpcRacer.BuildModel) == "function"
		and type(api.RaceService.BuildRoute) == "function"
		and type(api.RaceService.NewRun) == "function"
		and type(api.PlayerData.Setup) == "function"
		and type(PathDriver.Chain) == "function"
		and type(TrackBuilder.RacePath) == "function"
		and type(TrackBuilder.CashFor) == "function"
		and type(RaceConfig.Cruise) == "function"
	check(checks, "npc_api_exists", apiOk and 1 or 0, 1, apiOk)
	local specs = type(TrackRegistry.Chain) == "function" and TrackRegistry.Chain() or {}
	check(checks, "npc_chain_has_two_tracks", #specs, 2, #specs >= 2)
	if not apiOk or #specs < 2 then
		return result("npc", checks, metrics)
	end

	local models = {}
	local okBody, err = pcall(function()
		-- NpcConfig: red on Track 1, a different colour per track, speeds rising, labels, per-track overrides
		local infos, allInfo = {}, true
		for n = 1, 5 do
			local ok, info = pcall(NpcConfig.For, n)
			infos[n] = ok and type(info) == "table" and info or nil
			allInfo = allInfo and infos[n] ~= nil
		end
		check(checks, "npc_config_for_returns_info", allInfo and 1 or 0, 1, allInfo)
		if allInfo then
			local c1 = infos[1].Color
			local isColor = typeof(c1) == "Color3"
			local red = isColor and c1.R * 255 >= 200 and c1.G * 255 <= 80 and c1.B * 255 <= 80
			check(checks, "npc_track1_red", isColor and c1.R * 255 or -1, 200, red)
			local same, notColor = 0, 0
			for i = 1, 5 do
				if typeof(infos[i].Color) ~= "Color3" then
					notColor += 1
				end
				for j = i + 1, 5 do
					if colorClose(infos[i].Color, infos[j].Color) then
						same += 1
					end
				end
			end
			check(checks, "npc_colours_distinct_1_to_5", same + notColor, 0, same == 0 and notColor == 0)
			-- the player's body colour is now the default runner's Torso (series palette, WORLD_REDESIGN_SPEC section 2)
			local okRig, rig = pcall(Runner.new)
			local torso = okRig and typeof(rig) == "Instance" and rig:FindFirstChild("Torso", true) or nil
			local bodyColor = torso and torso:IsA("BasePart") and torso.Color or nil
			if okRig and typeof(rig) == "Instance" then
				rig:Destroy()
			end
			local asPlayer = bodyColor and 0 or 5
			for i = 1, 5 do
				if bodyColor and colorClose(infos[i].Color, bodyColor) then
					asPlayer += 1
				end
			end
			check(checks, "npc_colours_not_player_body", asPlayer, 0, asPlayer == 0)
			local increasing = true
			for i = 1, 5 do
				local s = infos[i].Speed
				if not isFiniteNumber(s) or s <= 0 or (i > 1 and not (s > infos[i - 1].Speed)) then
					increasing = false
				end
			end
			check(checks, "npc_speed_increasing_1_to_5", increasing and 1 or 0, 1, increasing)
			local s1 = isFiniteNumber(infos[1].Speed) and infos[1].Speed or math.huge
			-- retired: npc_track1_beats_beginner (Track 1 NPC faster than a fresh player, NPC_RACER_SPEC 2026-10-20).
			-- Design doc 4.13 (owner 2026-11-05): a Common does not outrun Track 1; a Rare is about level with it.
			local common, rare = RaceConfig.RARITY_BASE.Common, RaceConfig.RARITY_BASE.Rare
			check(checks, "npc_track1_above_common", s1, common, s1 > common)
			check(checks, "npc_track1_near_rare", s1, rare, math.abs(s1 - rare) <= rare * 0.1)
			-- Owner 2026-10-21 ("lower track requirements", replaces "substantially harder" >= 3x BASE_SPEED and the
			-- fixed x2.5 growth): Track 1 = NpcConfig.BASE_SPEED, x SPEED_GROWTH per track (placeholders, read live),
			-- and Track 1 must not need ~10M Speed: its recommended shown Speed is below 10,000.
			local cfgBase, cfgGrowth = NpcConfig.BASE_SPEED, NpcConfig.SPEED_GROWTH
			check(
				checks,
				"npc_track1_is_config_base",
				s1,
				isFiniteNumber(cfgBase) and cfgBase or -1,
				isFiniteNumber(cfgBase) and math.abs(s1 - cfgBase) <= 1e-6
			)
			-- Audit 2026-11-20 (commit c80e4de, design doc 4.13): Tracks 2-8 have their own Speed in NpcConfig.Tracks
			-- (Track 2 = 56, growth 1.1667 off Track 1), so the formula growth shows from Track 9 to Track 10.
			local growth = NpcConfig.For(10).Speed / NpcConfig.For(9).Speed
			local growthOk = isFiniteNumber(cfgGrowth) and cfgGrowth > 1 and math.abs(growth - cfgGrowth) <= 1e-6
			check(checks, "npc_speed_growth_is_config", growth, isFiniteNumber(cfgGrowth) and cfgGrowth or -1, growthOk)
			check(checks, "npc_speed_growth_is_1_363", cfgGrowth or -1, 1.363, cfgGrowth == 1.363)
			local track9Ok = math.abs(NpcConfig.For(9).Speed - cfgBase * cfgGrowth ^ 8) <= 1e-6
			check(checks, "npc_track9_is_formula", NpcConfig.For(9).Speed, cfgBase * cfgGrowth ^ 8, track9Ok)
			local wantSpeeds = { [2] = 56, [3] = 66, [4] = 88, [5] = 130, [6] = 190, [7] = 280, [8] = 410 }
			local speedOff = 0
			for n, want in wantSpeeds do
				if NpcConfig.Tracks[n].Speed ~= want or NpcConfig.For(n).Speed ~= want then
					speedOff += 1
				end
			end
			check(checks, "npc_tracks_2_to_8_speed_overrides", speedOff, 0, speedOff == 0)
			local served2 = infos[2].Speed
			check(checks, "npc_track2_served_56", served2, 56, served2 == 56)
			-- retired: npc_track1_rec_speed_below_10k (no Speed requirement, design doc 4.13, owner 2026-11-01)
			-- the enemy's own name (design doc 4.26), never the LABEL_FORMAT fallback
			local function enemyNamed(n)
				local entry = NpcConfig.Tracks[n]
				local name = entry and entry.Label
				return type(name) == "string"
					and name ~= ""
					and name ~= string.format(NpcConfig.LABEL_FORMAT, n)
					and NpcConfig.For(n).Label == name
			end
			check(checks, "npc_label_track1", enemyNamed(1) and 1 or 0, 1, enemyNamed(1))
			check(checks, "npc_label_track2", enemyNamed(2) and 1 or 0, 1, enemyNamed(2))
			local unnamed, seenNames = 0, {}
			for n = 1, 10 do
				if not enemyNamed(n) or seenNames[NpcConfig.For(n).Label] then
					unnamed += 1
				end
				seenNames[NpcConfig.For(n).Label] = true
			end
			check(checks, "npc_every_track_has_own_enemy", unnamed, 0, unnamed == 0)
			-- the fixed cast, in track order (docs/NPC_RIVAL_SPEC.md, owner 2026-11-03)
			local cast =
				{ "Paine", "Selle", "Arlon", "Akazo", "Jogoh", "Shigaraky", "Mahitoh", "Enelu", "Ulquiorro", "Freezo" }
			local offCast = 0
			-- World 1's cast; World 2's enemies are still proposed (docs/WORLD2_SPEC.md), so no list to hold them to
			if require(game:GetService("ReplicatedStorage").Shared.WorldConfig).Id == 1 then
				for n, name in cast do
					if NpcConfig.For(n).Label ~= name then
						offCast += 1
					end
				end
			end
			check(checks, "npc_enemy_cast_matches_spec", offCast, 0, offCast == 0)
			local numbersOk = true
			for i = 1, 5 do
				numbersOk = numbersOk and infos[i].Number == i
			end
			check(checks, "npc_info_number", numbersOk and 1 or 0, 1, numbersOk)
		end
		-- retired: npc_label_distance_finite (the indicator has no distance limit, design doc 4.26, owner 2026-11-03)

		-- model / label / speed / colour are changeable per track (NpcConfig.Tracks is read live by For)
		local saved = NpcConfig.Tracks[7]
		local okBefore, before = pcall(NpcConfig.For, 7)
		local overrideColor = Color3.fromRGB(10, 200, 30)
		NpcConfig.Tracks[7] = { Label = "X", Speed = 99, Model = "Y", Color = overrideColor }
		local okAfter, after = pcall(NpcConfig.For, 7)
		NpcConfig.Tracks[7] = saved
		local okRestored, restored = pcall(NpcConfig.For, 7)
		local overrideOk = okAfter
			and type(after) == "table"
			and after.Label == "X"
			and after.Speed == 99
			and after.Model == "Y"
			and colorClose(after.Color, overrideColor)
		check(checks, "npc_override_per_track", overrideOk and 1 or 0, 1, overrideOk)
		local defaultOk = okBefore
			and okRestored
			and type(before) == "table"
			and type(restored) == "table"
			and before.Label == (saved and saved.Label or string.format(NpcConfig.LABEL_FORMAT, 7))
			and restored.Label == before.Label
			and restored.Speed == before.Speed
		check(checks, "npc_override_restores_default", defaultOk and 1 or 0, 1, defaultOk)

		-- The test chain (Track 1 and 2) far from every other test origin
		local entries
		entries, models = buildNpcChain(NPC_ORIGIN, "ServerTestNpcTrack", specs)
		local layout = entries[1].Layout
		local cw, ccurv = layout.Waypoints, layout.Curvature

		-- TrackBuilder.RacePath(layout, -LANE_OFFSET) is the LEFT lane; the default stays the right lane
		local LANE = TrackBuilder.LANE_OFFSET
		local function laneMean(path)
			if type(path) ~= "table" or type(path.Waypoints) ~= "table" or #path.Waypoints ~= #cw then
				return nil, 0
			end
			local sum, cnt = 0, 0
			for i = 2, #cw - 1 do
				if ccurv[i - 1] == 0 and ccurv[i] == 0 and ccurv[i + 1] == 0 then
					local f = flatV(cw[i + 1] - cw[i - 1])
					if f.Magnitude > 1e-6 then
						sum += flatV(path.Waypoints[i] - cw[i]):Dot(f.Unit:Cross(Vector3.yAxis))
						cnt += 1
					end
				end
			end
			return cnt >= 10 and sum / cnt or nil, cnt
		end
		local okL, left = pcall(TrackBuilder.RacePath, layout, -LANE)
		local okR, right = pcall(TrackBuilder.RacePath, layout)
		local okR2, right2 = pcall(TrackBuilder.RacePath, layout, LANE)
		local lm = okL and laneMean(left) or nil
		local rm = okR and laneMean(right) or nil
		check(checks, "npc_race_path_left_lane", lm and -lm or -99, LANE, lm ~= nil and -lm >= 7 and -lm <= 13)
		check(checks, "player_race_path_still_right", rm or -99, LANE, rm ~= nil and rm >= 7 and rm <= 13)
		local sameDefault = okR and okR2 and type(right2) == "table" and type(right2.Waypoints) == "table"
		local maxDiff = -1
		if sameDefault then
			maxDiff = 0
			for i, p in right.Waypoints do
				maxDiff = math.max(maxDiff, (p - (right2.Waypoints[i] or Vector3.new(1e9, 0, 0))).Magnitude)
			end
		end
		check(checks, "race_path_default_offset_is_lane_offset", maxDiff, 0.001, sameDefault and maxDiff <= 0.001)

		-- NpcRacer.LanePath: world-space left lane of a chain entry
		local entry1 = { Layout = layout, Origin = entries[1].Origin, Number = entries[1].Number }
		local okLane, lane = pcall(NpcRacer.LanePath, entry1)
		local laneOk = okLane
			and type(lane) == "table"
			and type(lane.Waypoints) == "table"
			and type(lane.Curvature) == "table"
			and isFiniteNumber(lane.Length)
			and #lane.Waypoints == #cw
		check(checks, "npc_lane_path_built", laneOk and 1 or 0, 1, laneOk)
		if laneOk then
			local worst = -1
			if okL and type(left) == "table" and type(left.Waypoints) == "table" then
				worst = 0
				for i, p in lane.Waypoints do
					local want = entries[1].Origin:PointToWorldSpace(left.Waypoints[i])
					worst = math.max(worst, (p - want).Magnitude)
				end
			end
			check(checks, "npc_lane_path_is_world_left_lane", worst, 0.05, worst >= 0 and worst <= 0.05)
			local wl = lane.Waypoints
			local cum = { 0 }
			for i = 2, #wl do
				cum[i] = cum[i - 1] + (wl[i] - wl[i - 1]).Magnitude
			end
			local len = cum[#wl]
			check(checks, "npc_lane_length", lane.Length, len, math.abs(lane.Length - len) <= 0.01 * len)

			-- NpcRacer.Profile: holds the speed, slows only for grip, faster NPC = shorter time
			local trySpeeds = { NPC_SLOW, 20, 30, 45, NPC_FAST }
			local totals, profiles, profOk = {}, {}, true
			for k, s in trySpeeds do
				local okP, prof = pcall(NpcRacer.Profile, lane, s)
				if okP and type(prof) == "table" and isFiniteNumber(prof.TotalTime) and type(prof.Times) == "table" then
					totals[k], profiles[s] = prof.TotalTime, prof
				else
					profOk = false
				end
			end
			check(checks, "npc_profile_built", profOk and 1 or 0, 1, profOk)
			if profOk then
				local decreasing, neverFaster = true, true
				for k, s in trySpeeds do
					if k > 1 and not (totals[k] < totals[k - 1]) then
						decreasing = false
					end
					if totals[k] < len / s * 0.999 then
						neverFaster = false
					end
				end
				check(checks, "npc_profile_time_decreasing_in_speed", decreasing and 1 or 0, 1, decreasing)
				check(checks, "npc_profile_never_faster_than_speed", neverFaster and 1 or 0, 1, neverFaster)
				metrics.npcTimeSlow = round(totals[1])
				metrics.npcTimeFast = round(totals[#totals])

				-- on the first (flat) straight, 40..200 studs in, time per stud = 1 / speed
				local i0, i1 = nil, nil
				for i = 1, #wl do
					if not i0 and cum[i] >= 40 then
						i0 = i
					end
					if cum[i] <= 200 then
						i1 = i
					end
				end
				local flatStraight = i0 ~= nil and i1 ~= nil and i1 > i0
				if flatStraight then
					for i = i0, i1 do
						if lane.Curvature[i] ~= 0 or math.abs(wl[i].Y - wl[i0].Y) > 0.01 then
							flatStraight = false
						end
					end
				end
				for _, s in { 30, NPC_FAST } do
					local prof = profiles[s]
					local rate = -1
					if flatStraight and #prof.Times == #wl then
						rate = (prof.Times[i1] - prof.Times[i0]) / (cum[i1] - cum[i0])
					end
					check(
						checks,
						"npc_profile_flat_rate_" .. s,
						rate * s,
						1,
						rate > 0 and math.abs(rate * s - 1) <= 0.05
					)
				end

				-- NpcRacer.PoseAt: lane start at 0, lane end at TotalTime, RestHeight above the road, along the path
				local prof = profiles[30]
				local function pose(t)
					local okPose, cf = pcall(NpcRacer.PoseAt, lane, prof, t)
					return okPose and typeof(cf) == "CFrame" and cf or nil
				end
				local p0, pEnd = pose(0), pose(prof.TotalTime)
				local first, last = wl[1], wl[#wl]
				local d0 = p0 and hdist(p0.Position, first) or -1
				local dEnd = pEnd and hdist(pEnd.Position, last) or -1
				check(checks, "npc_pose_at_lane_start", d0, NPC_POSE_TOLERANCE, p0 ~= nil and d0 <= NPC_POSE_TOLERANCE)
				check(
					checks,
					"npc_pose_at_lane_end",
					dEnd,
					NPC_POSE_TOLERANCE,
					pEnd ~= nil and dEnd <= NPC_POSE_TOLERANCE
				)
				-- the NPC rig placed at PoseAt stands on the road: its feet (bounding-box bottom) within 1 stud of the
				-- lane (CarConfig.RestHeight is scrapped with the car body, docs/WORLD_REDESIGN_SPEC.md section 1)
				local function feetHeight(cf, road)
					local okM, rig = pcall(NpcRacer.BuildModel, NpcConfig.For(1))
					if not (cf and okM and typeof(rig) == "Instance" and rig:IsA("Model")) then
						return -99
					end
					rig:PivotTo(cf)
					local bcf, size = rig:GetBoundingBox()
					rig:Destroy()
					return bcf.Position.Y - size.Y / 2 - road.Y
				end
				local herr = math.max(math.abs(feetHeight(p0, first)), math.abs(feetHeight(pEnd, last)))
				check(checks, "npc_pose_rest_height", herr, 1, herr <= 1)
				local pBefore, pAfter = pose(-5), pose(prof.TotalTime + 100)
				local clamped = pBefore ~= nil
					and pAfter ~= nil
					and p0 ~= nil
					and pEnd ~= nil
					and (pBefore.Position - p0.Position).Magnitude <= 0.1
					and (pAfter.Position - pEnd.Position).Magnitude <= 0.1
				check(checks, "npc_pose_clamped", clamped and 1 or 0, 1, clamped)
				if flatStraight then
					local mid = math.floor((i0 + i1) / 2)
					local pm = #prof.Times == #wl and pose(prof.Times[mid]) or nil
					local dm = pm and hdist(pm.Position, wl[mid]) or -1
					check(
						checks,
						"npc_pose_on_lane_mid",
						dm,
						NPC_POSE_TOLERANCE,
						pm ~= nil and dm <= NPC_POSE_TOLERANCE
					)
					local dir = flatV(wl[mid + 1] - wl[mid - 1]).Unit
					local facing = pm and flatV(pm.LookVector):Dot(dir) or -1
					check(checks, "npc_pose_faces_path", facing, 0.99, facing >= 0.99)
				else
					check(checks, "npc_pose_on_lane_mid", -1, NPC_POSE_TOLERANCE, false)
				end
			end
		end

		-- NpcRacer.ChainEntries: the same origins Main builds (TRACK_LIFT, then EndCFrame of each track)
		local live = TrackRegistry.Chain()
		local okCE, ce = pcall(NpcRacer.ChainEntries)
		local ceOk = okCE and type(ce) == "table" and #ce == #live
		check(checks, "npc_chain_entries_count", okCE and type(ce) == "table" and #ce or -1, #live, ceOk)
		if ceOk then
			local origin = CFrame.new(-118, TrackBuilder.TRACK_LIFT, 80) -- Track 1 start (owner 2026-10-30)
			local worstPos, worstRot, numbersOk = 0, 0, true
			for i, spec in live do
				local e = ce[i]
				if type(e) ~= "table" or typeof(e.Origin) ~= "CFrame" or type(e.Layout) ~= "table" then
					worstPos = math.huge
				else
					worstPos = math.max(worstPos, (e.Origin.Position - origin.Position).Magnitude)
					worstRot = math.max(worstRot, (e.Origin.LookVector - origin.LookVector).Magnitude)
					numbersOk = numbersOk and e.Number == spec.Number
				end
				origin = TrackBuilder.EndCFrame(TrackBuilder.Layout(spec), origin)
			end
			check(
				checks,
				"npc_chain_entries_origins",
				worstPos == math.huge and -1 or worstPos,
				0.01,
				worstPos <= 0.01 and worstRot <= 0.001
			)
			check(checks, "npc_chain_entries_numbers", numbersOk and 1 or 0, 1, numbersOk)
			local y1 = type(ce[1]) == "table" and typeof(ce[1].Origin) == "CFrame" and ce[1].Origin.Position.Y or -99
			check(
				checks,
				"npc_chain_first_origin_lift",
				y1,
				TrackBuilder.TRACK_LIFT,
				math.abs(y1 - TrackBuilder.TRACK_LIFT) <= 0.01
			)
		end

		-- NpcRacer.BuildModel: ghost runner in the track's colour, no label on it (design doc 4.26), never parented
		if allInfo then
			local okM1, m1 = pcall(NpcRacer.BuildModel, infos[1])
			local okM2, m2 = pcall(NpcRacer.BuildModel, infos[2])
			local builtOk = okM1 and okM2 and typeof(m1) == "Instance" and m1:IsA("Model") and typeof(m2) == "Instance"
			check(checks, "npc_model_built", builtOk and 1 or 0, 1, builtOk)
			if builtOk then
				check(
					checks,
					"npc_model_is_npc",
					m1:GetAttribute("IsNpc") == true and 1 or 0,
					1,
					m1:GetAttribute("IsNpc") == true
				)
				local tn = m1:GetAttribute("TrackNumber")
				check(checks, "npc_model_track_number", type(tn) == "number" and tn or -1, 1, tn == 1)
				local wantName = "NPC_" .. infos[1].Label
				check(checks, "npc_model_name", m1.Name == wantName and 1 or 0, 1, m1.Name == wantName)
				check(checks, "npc_model_not_parented", m1.Parent == nil and 1 or 0, 1, m1.Parent == nil)
				local function body(m)
					return m.PrimaryPart or m:FindFirstChild("Chassis", true)
				end
				-- Every track has a textured Model, which does not take info.Color; the colour tints the placeholder rig
				-- used when a track's model is missing, so these build that fallback for tracks 1 and 2.
				local function placeholderRig(info)
					local rigInfo = table.clone(info)
					rigInfo.Model = nil
					local okRig, rig = pcall(NpcRacer.BuildModel, rigInfo)
					return okRig and typeof(rig) == "Instance" and rig or nil
				end
				local rig1, rig2 = placeholderRig(infos[1]), placeholderRig(infos[2])
				local b1, b2 = rig1 and body(rig1), rig2 and body(rig2)
				local c1ok = b1 ~= nil and b1:IsA("BasePart") and colorClose(b1.Color, infos[1].Color)
				check(checks, "npc_model_colour", c1ok and 1 or 0, 1, c1ok)
				local c2ok = b2 ~= nil
					and b2:IsA("BasePart")
					and colorClose(b2.Color, infos[2].Color)
					and not colorClose(b2.Color, b1 and b1.Color or Color3.new())
				check(checks, "npc_model_colour_per_track", c2ok and 1 or 0, 1, c2ok)
				if rig1 then
					rig1:Destroy()
				end
				if rig2 then
					rig2:Destroy()
				end
				local parts, bad = 0, 0
				for _, p in m1:GetDescendants() do
					if p:IsA("BasePart") then
						parts += 1
						if not p.Anchored or p.CanCollide or p.CanTouch or p.CanQuery then
							bad += 1
						end
					end
				end
				check(checks, "npc_model_parts_ghost", bad, 0, parts > 0 and bad == 0)
				-- retired here: npc_label_max_distance, npc_label_always_on_top, npc_label_follows_head, npc_label_text,
				-- npc_label_arrow, npc_label_only_name_and_arrow. The indicator is the client's NpcIndicator ScreenGui
				-- (design doc 4.26), which the server cannot see: ui_billboards checks it.
				local noLabel = not m1:FindFirstChild("NpcLabel", true) and not m1:FindFirstChild("NameLabel", true)
				check(checks, "npc_model_no_label", noLabel and 1 or 0, 1, noLabel)
			end
			if okM1 and typeof(m1) == "Instance" then
				m1:Destroy()
			end
			if okM2 and typeof(m2) == "Instance" then
				m2:Destroy()
			end

			-- catalog skins (owner 2026-10-20; the CarModels folder is scrapped, WORLD_REDESIGN_SPEC): Tracks[n].Model is
			-- a character id, and the rig carries CharacterId == Model unless ReplicatedStorage.NpcModels has that template.
			-- Every track's enemy, skinned or not, is named NPC_<Label> and has no label on the model (design doc 4.26).
			local npcModels = ReplicatedStorage:FindFirstChild("NpcModels")
			local skinned, skinBad, skinMissing, badModels = 0, 0, {}, {}
			for n = 1, 10 do
				local okI, info = pcall(NpcConfig.For, n)
				local id = okI and type(info) == "table" and info.Model or nil
				local okB, m = pcall(NpcRacer.BuildModel, okI and info or nil)
				local built = okB and typeof(m) == "Instance"
				if type(id) == "string" and id ~= "" then
					skinned += 1
					local template = npcModels and npcModels:FindFirstChild(id)
					if not (built and (template or m:GetAttribute("CharacterId") == id)) then
						skinBad += 1
						table.insert(skinMissing, n)
					end
				end
				local modelOk = built
					and m.Name == "NPC_" .. info.Label
					and not m:FindFirstChild("NpcLabel", true)
					and not m:FindFirstChild("NameLabel", true)
				if not modelOk then
					table.insert(badModels, n)
				end
				if built then
					m:Destroy()
				end
			end
			metrics.npcSkinned = skinned
			metrics.npcSkinBadTracks = table.concat(skinMissing, ",")
			metrics.npcBadModelTracks = table.concat(badModels, ",")
			check(checks, "npc_model_catalog_skin", skinBad, 0, skinned >= 1 and skinBad == 0)
			check(checks, "npc_model_name_no_label_every_track", #badModels, 0, #badModels == 0)
		end

		-- RaceService route with per-track NPC data, PathDriver.Chain start / finish indices
		local okRoute, route = pcall(api.RaceService.BuildRoute, entries)
		local routeOk = okRoute
			and type(route) == "table"
			and type(route.Path) == "table"
			and type(route.Path.WorldWaypoints) == "table"
			and type(route.Tracks) == "table"
			and #route.Tracks == 2
		check(checks, "npc_route_built", routeOk and 1 or 0, 1, routeOk)
		if not routeOk then
			return
		end
		local wps = route.Path.WorldWaypoints
		local tracksOk = true
		for i = 1, 2 do
			local t = route.Tracks[i]
			tracksOk = tracksOk
				and type(t) == "table"
				and t.Number == specs[i].Number
				and type(t.StartIndex) == "number"
				and type(t.FinishIndex) == "number"
				and type(t.PadIndex) == "number"
				and t.StartIndex < t.PadIndex
				and t.PadIndex <= t.FinishIndex
				and type(t.Npc) == "table"
				and type(t.Npc.Config) == "table"
				and type(t.Npc.Path) == "table"
				and type(t.Npc.Profile) == "table"
				and isFiniteNumber(t.Npc.Profile.TotalTime)
		end
		check(checks, "npc_route_tracks", tracksOk and 1 or 0, 1, tracksOk)
		if not tracksOk then
			return
		end
		local joint = TrackBuilder.EndCFrame(entries[1].Layout, entries[1].Origin).Position
		local f1 = route.Tracks[1].FinishIndex
		local dj = hdist(wps[f1], joint)
		check(checks, "npc_route_finish_index_at_joint", dj, LANE + 2, dj <= LANE + 2)
		check(
			checks,
			"npc_route_last_finish_is_end",
			route.Tracks[2].FinishIndex,
			#wps,
			route.Tracks[2].FinishIndex == #wps
		)
		local okChain, chain = pcall(PathDriver.Chain, entries)
		local chainOk = okChain
			and type(chain) == "table"
			and type(chain.StartIndices) == "table"
			and type(chain.FinishIndices) == "table"
			and chain.StartIndices[1] == 1
			and chain.FinishIndices[1] == f1
			and chain.FinishIndices[2] == #wps
			and type(chain.StartIndices[2]) == "number"
			and chain.StartIndices[2] >= f1
			and chain.StartIndices[2] <= f1 + 1
		check(checks, "pathdriver_chain_track_indices", chainOk and 1 or 0, 1, chainOk)

		-- Our own NPC times for the race checks (the run's NpcTime must equal the profile's TotalTime)
		local lane2 = select(2, pcall(NpcRacer.LanePath, { Layout = entries[2].Layout, Origin = entries[2].Origin }))
		local function npcTime(laneN, s)
			local okP, prof = pcall(NpcRacer.Profile, laneN, s)
			return okP and type(prof) == "table" and prof.TotalTime or nil
		end
		local tSlow1 = laneOk and npcTime(lane, NPC_SLOW) or nil
		local tFast1 = laneOk and npcTime(lane, NPC_FAST) or nil
		local tFast2 = npcTime(lane2, NPC_FAST)
		local C1, C2 = TrackBuilder.CashFor(1), TrackBuilder.CashFor(2)
		-- No run bank (owner 2026-11-10, design doc 3 steps 4-5): a win pays its pad payout x the checkpoint bonus
		-- (design doc 4.15: CheckpointConfig.Bonus(tracks past the run's start track)) into Money at its finish;
		-- Stop / death / leaving pay nothing more; a loss keeps earlier payouts.
		local Checkpoint = sharedModule("CheckpointConfig")
		local W1 = math.floor(C1 * Checkpoint.Bonus(0))
		local W2 = math.floor(C2 * Checkpoint.Bonus(1))
		-- audit 2026-11-29 T-03: Track 1 and 2 pay the doc's literals (PAYOUT.CASH / W2_CASH x PAYOUT.BONUS)
		do
			local lit = sharedModule("WorldConfig").Id == 2 and PAYOUT.W2_CASH or PAYOUT.CASH
			check(
				checks,
				"npc_paid_literal_1",
				W1,
				math.floor(lit[1] * PAYOUT.BONUS[0]),
				W1 == math.floor(lit[1] * PAYOUT.BONUS[0])
			)
			check(
				checks,
				"npc_paid_literal_2",
				W2,
				math.floor(lit[2] * PAYOUT.BONUS[1]),
				W2 == math.floor(lit[2] * PAYOUT.BONUS[1])
			)
		end
		local startCF = entries[1].Model.Start.CFrame + Vector3.new(0, Runner.LIFT, 0)
		local track1Len, totalLen = 0, 0
		for i = 2, #wps do
			local seg = (wps[i] - wps[i - 1]).Magnitude
			totalLen += seg
			if i <= f1 then
				track1Len += seg
			end
		end

		local function race(tag, charId, speeds, cap, stopWhen)
			local r = newNpcRacer(api, route, startCF, tag, charId, speeds, nil)
			local npcSeen, scanT = npcModelInWorkspace(), 0
			if r.ok then
				r.elapsed = frames(cap, function(_, dt)
					stepNpcRacer(r, dt, wps)
					scanT += dt
					if scanT >= NPC_SCAN_INTERVAL then
						scanT = 0
						npcSeen = npcSeen or npcModelInWorkspace()
					end
					if stopWhen(r, os.clock() - r.clock0) then
						r.stopped = true
						return "stop"
					end
				end)
				npcSeen = npcSeen or npcModelInWorkspace()
			end
			r.npcSeen = npcSeen
			endNpcRacer(r)
			return r
		end
		local function untilRestarted(r, now)
			local reset = npcFind(r, "Reset")
			return reset ~= nil
				and r.resetPose ~= nil
				and npcFind(r, "Start", 1, reset.T - 0.05) ~= nil
				and now - reset.T >= 0.5
		end
		local function timeMatches(res, start)
			return res ~= nil
				and start ~= nil
				and isFiniteNumber(res.Event.PlayerTime)
				and math.abs(res.Event.PlayerTime - (res.T - start.T)) <= NPC_TIME_SLACK
		end
		local function npcTimeMatches(res, want)
			return res ~= nil
				and want ~= nil
				and isFiniteNumber(res.Event.NpcTime)
				and math.abs(res.Event.NpcTime - want) <= 0.01 * want
		end

		-- (a) WIN: fast player (an Epic, ~ the old HALF_STAT cruise), slow NPC on both tracks
		local fastId = require(script.Parent.AcceptanceSupport).worldChar("ds_sister")
		local fastSpeed = cruiseOfChar(fastId)
		local a = race(
			"Win",
			fastId,
			{ [1] = NPC_SLOW, [2] = NPC_SLOW },
			totalLen / (0.5 * fastSpeed) + 30,
			function(r, now)
				local res2 = npcFind(r, "Result", 2)
				return res2 ~= nil and (npcFind(r, "Start", 1, res2.T) ~= nil or now - res2.T > 3)
			end
		)
		check(checks, "npc_win_run_started", a.ok and 1 or 0, 1, a.ok)
		if a.ok then
			check(checks, "npc_win_completed_in_time", a.elapsed or -1, 0, a.stopped)
			local starts = npcAll(a, "Start")
			local seqOk = #starts >= 2 and starts[1].Event.Track == 1 and starts[2].Event.Track == 2
			check(checks, "npc_win_start_events_1_then_2", #starts, 2, seqOk)
			local s1 = starts[1] and starts[1].Event or {}
			local fieldsOk = s1.Speed == NPC_SLOW
				and s1.Label == NpcConfig.For(1).Label
				and typeof(s1.Color) == "Color3"
				and isFiniteNumber(s1.ServerStart)
			check(checks, "npc_start_event_fields", fieldsOk and 1 or 0, 1, fieldsOk)
			local r1, r2 = npcFind(a, "Result", 1), npcFind(a, "Result", 2)
			local win1 = r1 ~= nil
				and r1.Event.Result == "Win"
				and isFiniteNumber(r1.Event.PlayerTime)
				and isFiniteNumber(r1.Event.NpcTime)
				and r1.Event.PlayerTime < r1.Event.NpcTime
			local win2 = r2 ~= nil
				and r2.Event.Result == "Win"
				and isFiniteNumber(r2.Event.PlayerTime)
				and isFiniteNumber(r2.Event.NpcTime)
				and r2.Event.PlayerTime < r2.Event.NpcTime
			check(checks, "npc_win_track1", win1 and 1 or 0, 1, win1)
			check(checks, "npc_win_track2", win2 and 1 or 0, 1, win2)
			check(
				checks,
				"npc_win_npc_time_is_profile",
				num(r1 and r1.Event.NpcTime),
				tSlow1 or -1,
				npcTimeMatches(r1, tSlow1)
			)
			check(
				checks,
				"npc_win_player_time_measured",
				num(r1 and r1.Event.PlayerTime),
				r1 and starts[1] and r1.T - starts[1].T or -1,
				timeMatches(r1, starts[1])
			)
			-- No run bank: each win pays its payout x the checkpoint bonus once (Track 2 is one track past the start)
			local bankedEach = r1 ~= nil
				and r2 ~= nil
				and r1.Event.Banked == W1
				and r2.Event.Banked == W2
				and r1.Event.Bonus == Checkpoint.Bonus(0)
				and r2.Event.Bonus == Checkpoint.Bonus(1)
			check(checks, "npc_win_banked_each_track_once", num(r2 and r2.Event.Banked), W2, bankedEach)
			-- each win is in Money by the time its Result is emitted
			local paidAtFinish = r1 ~= nil
				and r2 ~= nil
				and r1.Money == W1
				and r2.Money == W1 + W2
				and a.snap.BalanceBeforeDestroy == W1 + W2
				and a.snap.PaidTotal == W1 + W2
				and a.snap.Payouts == 2
			check(checks, "npc_win_paid_at_finish", num(r2 and r2.Money), W1 + W2, paidAtFinish)
			local noBankAttr = a.snap.UnbankedAttr == nil and a.snap.UnbankedAttrAfter == nil
			check(checks, "npc_win_banked_pot", num(a.snap.UnbankedAttr), 0, noBankAttr)
			-- Stop (run:Destroy) adds nothing
			local pt = a.snap.PaidTotalAfter
			local totalOk = pt == W1 + W2 and a.balance == W1 + W2 and a.snap.PayoutsAfter == 2
			check(checks, "npc_win_cash_out_total", type(pt) == "number" and pt or -1, W1 + W2, totalOk)
			local noLoss = a.snap.Losses == 0 and a.snap.Resets == 0 and #npcAll(a, "Reset") == 0
			check(checks, "npc_win_no_losses_no_resets", noLoss and 1 or 0, 1, noLoss)
			check(checks, "npc_win_wins_counted", num(a.snap.Wins), 2, a.snap.Wins == 2)
			check(checks, "npc_win_results_recorded", num(a.snap.Results), 2, a.snap.Results == 2)
			local looped = r2 ~= nil and npcFind(a, "Start", 1, r2.T) ~= nil
			check(checks, "npc_win_loops_to_track1", looped and 1 or 0, 1, looped)
			checkNpcStability(checks, "npc_win", a)
			check(checks, "npc_win_not_in_server_workspace", a.npcSeen and 1 or 0, 0, not a.npcSeen)
		end

		-- (b) LOSE: fresh player against a fast NPC on Track 1: race plays out, nothing paid, back to Track 1
		local b = race(
			"Lose",
			nil,
			{ [1] = NPC_FAST, [2] = NPC_FAST },
			track1Len / (0.5 * cruiseOfChar()) + 20,
			untilRestarted
		)
		check(checks, "npc_lose_run_started", b.ok and 1 or 0, 1, b.ok)
		if b.ok then
			check(checks, "npc_lose_completed_in_time", b.elapsed or -1, 0, b.stopped)
			local s1, r1 = npcFind(b, "Start", 1), npcFind(b, "Result", 1)
			local lose = r1 ~= nil and r1.Event.Result == "Lose"
			check(checks, "npc_lose_result_lose", lose and 1 or 0, 1, lose)
			local pT = r1 and r1.Event.PlayerTime
			local nT = r1 and r1.Event.NpcTime
			local slower = isFiniteNumber(pT) and isFiniteNumber(nT) and pT > nT
			check(
				checks,
				"npc_lose_player_slower",
				isFiniteNumber(pT) and pT or -1,
				isFiniteNumber(nT) and nT or -1,
				slower
			)
			check(
				checks,
				"npc_lose_npc_time_is_profile",
				isFiniteNumber(nT) and nT or -1,
				tFast1 or -1,
				npcTimeMatches(r1, tFast1)
			)
			check(
				checks,
				"npc_lose_speed_override_used",
				num(s1 and s1.Event.Speed),
				NPC_FAST,
				s1 ~= nil and s1.Event.Speed == NPC_FAST
			)
			-- the race plays out: the Result only arrives when the player's runner reaches Track 1's finish
			local arrival = (r1 and s1) and r1.T - s1.T or -1
			check(
				checks,
				"npc_lose_result_after_npc_finish",
				arrival,
				isFiniteNumber(nT) and nT or -1,
				r1 ~= nil and s1 ~= nil and isFiniteNumber(nT) and arrival >= nT - 0.25
			)
			local dFinish = r1 and hdist(r1.Pos, joint) or -1
			check(
				checks,
				"npc_lose_result_at_finish",
				dFinish,
				NPC_FINISH_RADIUS,
				r1 ~= nil and dFinish <= NPC_FINISH_RADIUS
			)
			check(checks, "npc_lose_player_time_measured", num(pT), arrival, timeMatches(r1, s1))
			local paidNothing = r1 ~= nil
				and r1.Event.Banked == 0
				and b.snap.PaidTotal == 0
				and b.snap.PaidTotalAfter == 0
				and b.balance == 0
				and b.snap.PayoutsAfter == 0
			check(checks, "npc_lose_paid_nothing", b.balance, 0, paidNothing)
			local counts = b.snap.Losses == 1 and b.snap.Wins == 0
			check(checks, "npc_lose_counted", type(b.snap.Losses) == "number" and b.snap.Losses or -1, 1, counts)
			local noTrack2 = npcFind(b, "Start", 2) == nil and npcFind(b, "Result", 2) == nil
			check(checks, "npc_lose_never_starts_track2", noTrack2 and 1 or 0, 1, noTrack2)
			checkNpcLoseReset(checks, "npc_lose", b, 1, wps)
			checkNpcStability(checks, "npc_lose", b)
			check(checks, "npc_lose_not_in_server_workspace", b.npcSeen and 1 or 0, 0, not b.npcSeen)
		end

		-- (c) WIN THEN LOSE: Track 1 is paid at its finish; losing Track 2 pays nothing and keeps that payout.
		local c = race(
			"WinLose",
			nil,
			{ [1] = NPC_SLOW, [2] = NPC_FAST },
			totalLen / (0.5 * cruiseOfChar()) + 20,
			untilRestarted
		)
		check(checks, "npc_win_lose_run_started", c.ok and 1 or 0, 1, c.ok)
		if c.ok then
			check(checks, "npc_win_lose_completed_in_time", c.elapsed or -1, 0, c.stopped)
			local r1, r2 = npcFind(c, "Result", 1), npcFind(c, "Result", 2)
			local order = r1 ~= nil and r2 ~= nil and r1.T <= r2.T
			local wl = order and r1.Event.Result == "Win" and r2.Event.Result == "Lose"
			check(checks, "npc_win_lose_results", wl and 1 or 0, 1, wl)
			local s2 = npcFind(c, "Start", 2)
			check(
				checks,
				"npc_win_lose_track2_npc_speed",
				num(s2 and s2.Event.Speed),
				NPC_FAST,
				s2 ~= nil and s2.Event.Speed == NPC_FAST
			)
			check(
				checks,
				"npc_win_lose_npc_time_is_profile",
				num(r2 and r2.Event.NpcTime),
				tFast2 or -1,
				npcTimeMatches(r2, tFast2)
			)
			local pT = r2 and r2.Event.PlayerTime
			local nT = r2 and r2.Event.NpcTime
			local slower = isFiniteNumber(pT) and isFiniteNumber(nT) and pT > nT
			check(
				checks,
				"npc_win_lose_player_slower_track2",
				isFiniteNumber(pT) and pT or -1,
				isFiniteNumber(nT) and nT or -1,
				slower
			)
			local bankedWin = r1 ~= nil and r1.Event.Banked == W1 and r1.Money == W1
			check(checks, "npc_win_lose_track1_banked", num(r1 and r1.Event.Banked), W1, bankedWin)
			local kept = r2 ~= nil
				and r2.Event.Banked == 0
				and r2.Money == W1
				and c.snap.BalanceBeforeDestroy == W1
				and c.snap.PaidTotal == W1
				and c.snap.Payouts == 1
				and c.snap.UnbankedAttr == nil
			check(checks, "npc_win_lose_loss_keeps_payout", num(c.snap.PaidTotal), W1, kept)
			-- the stop pays nothing more: the balance is still the Track 1 payout
			local nothing = c.balance == W1 and c.snap.PaidTotalAfter == W1 and c.snap.PayoutsAfter == 1
			check(checks, "npc_win_lose_nothing_paid", c.balance, W1, nothing)
			local counts = c.snap.Wins == 1 and c.snap.Losses == 1
			check(checks, "npc_win_lose_counted", type(c.snap.Wins) == "number" and c.snap.Wins or -1, 1, counts)
			checkNpcLoseReset(checks, "npc_win_lose", c, 2, wps)
			checkNpcStability(checks, "npc_win_lose", c)
			check(checks, "npc_win_lose_not_in_server_workspace", c.npcSeen and 1 or 0, 0, not c.npcSeen)
		end
	end)
	for _, m in models do
		m:Destroy()
	end
	check(checks, "npc_no_error", okBody and 1 or 0, 1, okBody)
	if not okBody then
		metrics.error = tostring(err)
	end
	return result("npc", checks, metrics)
end

-- Multiplayer: two players race at the same time from the SAME spot (runners overlapping). They pass through each
-- other (collision group "Runners" does not collide with itself), both stay on their path upright, and each player's
-- NPC race is their own (one wins Track 1, the other loses and is reset without touching the winner).
function Scenarios.multiplayer()
	local PhysicsService = game:GetService("PhysicsService")
	local checks = {}
	local metrics = {}
	local NpcConfig = sharedModule("NpcConfig")
	local NpcRacer = sharedModule("NpcRacer")
	local RaceConfig = sharedModule("RaceConfig")
	local api = {
		RaceService = serverModule("RaceService"),
		Money = serverModule("MoneyService"),
		PlayerData = serverModule("PlayerData"),
	}
	local apiOk = NpcConfig ~= nil
		and NpcRacer ~= nil
		and RaceConfig ~= nil
		and api.RaceService ~= nil
		and api.Money ~= nil
		and api.PlayerData ~= nil
		and type(NpcConfig.For) == "function"
		and type(api.RaceService.BuildRoute) == "function"
		and type(api.RaceService.NewRun) == "function"
		and type(api.PlayerData.Setup) == "function"
		and type(TrackBuilder.CashFor) == "function"
	check(checks, "mp_api_exists", apiOk and 1 or 0, 1, apiOk)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local remote = remotes and remotes:FindFirstChild("NpcRace")
	local remoteOk = remote ~= nil and remote:IsA("RemoteEvent")
	check(checks, "mp_npc_race_remote_exists", remoteOk and 1 or 0, 1, remoteOk)
	local okGroup, collidable = pcall(function()
		return PhysicsService:CollisionGroupsAreCollidable("Runners", "Runners")
	end)
	check(
		checks,
		"mp_runners_group_not_self_collidable",
		okGroup and (collidable and 1 or 0) or -1,
		0,
		okGroup and collidable == false
	)
	local specs = type(TrackRegistry.Chain) == "function" and TrackRegistry.Chain() or {}
	check(checks, "mp_chain_has_two_tracks", #specs, 2, #specs >= 2)
	if not apiOk or #specs < 2 then
		return result("multiplayer", checks, metrics)
	end

	local models = {}
	local okBody, err = pcall(function()
		local entries
		entries, models = buildNpcChain(MULTI_ORIGIN, "ServerTestMultiTrack", specs)
		local okRoute, route = pcall(api.RaceService.BuildRoute, entries)
		local routeOk = okRoute
			and type(route) == "table"
			and type(route.Path) == "table"
			and type(route.Path.WorldWaypoints) == "table"
			and type(route.Tracks) == "table"
			and #route.Tracks == 2
			and type(route.Tracks[1]) == "table"
			and type(route.Tracks[1].FinishIndex) == "number"
		check(checks, "mp_route_built", routeOk and 1 or 0, 1, routeOk)
		if not routeOk then
			return
		end
		local wps = route.Path.WorldWaypoints
		local track1Len = 0
		for i = 2, route.Tracks[1].FinishIndex do
			track1Len += (wps[i] - wps[i - 1]).Magnitude
		end
		local startCF = entries[1].Model.Start.CFrame + Vector3.new(0, Runner.LIFT, 0)
		local C1 = TrackBuilder.CashFor(1)

		-- Same start, same character: A races a slow NPC (wins Track 1), B a fast one (loses Track 1)
		local A = newNpcRacer(api, route, startCF, "A", nil, { [1] = NPC_SLOW, [2] = NPC_SLOW }, "Runners")
		local B = newNpcRacer(api, route, startCF, "B", nil, { [1] = NPC_FAST, [2] = NPC_FAST }, "Runners")
		check(checks, "mp_runs_started", (A.ok and 1 or 0) + (B.ok and 1 or 0), 2, A.ok and B.ok)
		local startGap = (A.Root.Position - B.Root.Position).Magnitude
		check(checks, "mp_runners_overlap_at_start", startGap, 1, startGap <= 1)
		local npcSeen, scanT = npcModelInWorkspace(), 0
		local notInGroup = -1
		local lastA, beforeA, afterA = nil, nil, nil
		local stopped, elapsed = false, 0
		if A.ok and B.ok then
			elapsed = frames(track1Len / (0.5 * cruiseOfChar()) + 25, function(t, dt)
				stepNpcRacer(A, dt, wps)
				stepNpcRacer(B, dt, wps)
				if notInGroup < 0 and t >= 1 then
					notInGroup = 0
					for _, runner in { A.Runner, B.Runner } do
						for _, p in runner:GetDescendants() do
							if p:IsA("BasePart") and p.CollisionGroup ~= "Runners" then
								notInGroup += 1
							end
						end
					end
				end
				scanT += dt
				if scanT >= NPC_SCAN_INTERVAL then
					scanT = 0
					npcSeen = npcSeen or npcModelInWorkspace()
				end
				-- the winner's state just before and 1 s after the loser's reset. The reset is immediate (NPC_RACER_SPEC:
				-- emitted in the frame of the loss), and both runners reach the finish in the same frame or one apart, so
				-- "just before" may still be Track 1 with no Result; the winner's own progress is checked instead.
				local resetB = npcFind(B, "Reset")
				local now = os.clock() - B.clock0
				if resetB and not beforeA then
					beforeA = lastA or {}
				end
				if resetB and beforeA and not afterA and now - resetB.T >= 1 then
					afterA = {
						RaceTrack = A.Run.RaceTrack,
						Results = type(A.Run.Results) == "table" and #A.Run.Results or -1,
						Index = A.Run.Driver and A.Run.Driver.Index or -1,
						Resets = A.Run.Resets,
					}
				end
				lastA = {
					RaceTrack = A.Run.RaceTrack,
					Results = type(A.Run.Results) == "table" and #A.Run.Results or -1,
					Index = A.Run.Driver and A.Run.Driver.Index or -1,
					Resets = A.Run.Resets,
				}
				if afterA and npcFind(A, "Result", 1) and B.resetPose and npcFind(B, "Start", 1, resetB.T - 0.05) then
					stopped = true
					return "stop"
				end
			end)
			npcSeen = npcSeen or npcModelInWorkspace()
		end
		if A.ok then
			endNpcRacer(A)
		else
			A.snap = {}
			A.Runner:Destroy()
			A.Player:Destroy()
		end
		if B.ok then
			endNpcRacer(B)
		else
			B.snap = {}
			B.Runner:Destroy()
			B.Player:Destroy()
		end
		if not (A.ok and B.ok) then
			return
		end
		metrics.elapsed = round(elapsed)
		check(checks, "mp_completed_in_time", elapsed, 0, stopped)
		check(checks, "mp_runners_in_runners_group", notInGroup, 0, notInGroup == 0)

		local maxDev = PhysicsTargets.race.MaxPathDeviation
		check(checks, "mp_a_sticks_to_path", A.dev, maxDev, A.dev <= maxDev)
		check(checks, "mp_b_sticks_to_path", B.dev, maxDev, B.dev <= maxDev)
		checkNpcStability(checks, "mp_a", A)
		checkNpcStability(checks, "mp_b", B)

		local rA, rB = npcFind(A, "Result", 1), npcFind(B, "Result", 1)
		check(checks, "mp_both_reach_track1_finish", (rA and 1 or 0) + (rB and 1 or 0), 2, rA ~= nil and rB ~= nil)
		check(
			checks,
			"mp_a_wins_track1",
			rA and rA.Event.Result == "Win" and 1 or 0,
			1,
			rA ~= nil and rA.Event.Result == "Win"
		)
		check(
			checks,
			"mp_b_loses_track1",
			rB and rB.Event.Result == "Lose" and 1 or 0,
			1,
			rB ~= nil and rB.Event.Result == "Lose"
		)

		-- each recorder only got its own run's events
		local aOwn = #npcAll(A, "Reset") == 0 and #npcAll(A, "Start") > 0
		for _, rec in A.Events do
			if rec.Event.Result == "Lose" or (rec.Event.Type == "Start" and rec.Event.Speed ~= NPC_SLOW) then
				aOwn = false
			end
		end
		local bOwn = #npcAll(B, "Reset") >= 1 and #npcAll(B, "Start") > 0
		for _, rec in B.Events do
			if rec.Event.Result == "Win" or (rec.Event.Type == "Start" and rec.Event.Speed ~= NPC_FAST) then
				bOwn = false
			end
		end
		check(checks, "mp_events_separate_per_player", (aOwn and 1 or 0) + (bOwn and 1 or 0), 2, aOwn and bOwn)

		-- the loser's reset does not touch the winner: 1 s later it is on Track 2 with its one Win, was never reset,
		-- and is further along the path than just before the reset (which was its own Track 1 or Track 2 state)
		local unaffected = beforeA ~= nil
			and afterA ~= nil
			and ((beforeA.RaceTrack == 2 and beforeA.Results == 1) or (beforeA.RaceTrack == 1 and beforeA.Results == 0))
			and afterA.RaceTrack == 2
			and afterA.Results == 1
			and beforeA.Resets == 0
			and afterA.Resets == 0
			and type(beforeA.Index) == "number"
			and beforeA.Index >= 1
			and afterA.Index > beforeA.Index
		check(checks, "mp_loser_reset_leaves_winner", num(afterA and afterA.RaceTrack), 2, unaffected)
		local resetPose = B.resetPose
		local dB = resetPose and hdist(resetPose.Position, wps[1]) or -1
		check(
			checks,
			"mp_loser_reset_to_track1_start",
			dB,
			NPC_RESET_RADIUS,
			resetPose ~= nil and dB <= NPC_RESET_RADIUS
		)
		-- Money per player (owner 2026-11-10, no run bank; design doc 4.15 bonus): A's Track 1 win is paid at its
		-- finish and its stop adds nothing; B's loss paid B nothing. No payout is shared.
		local W1 = math.floor(C1 * sharedModule("CheckpointConfig").Bonus(0))
		local money = A.balance == W1
			and A.snap.PaidTotal == W1
			and A.snap.PaidTotalAfter == W1
			and B.balance == 0
			and B.snap.PaidTotal == 0
			and B.snap.PaidTotalAfter == 0
		check(checks, "mp_money_per_player", A.balance, W1, money)
		check(checks, "mp_no_npc_in_server_workspace", npcSeen and 1 or 0, 0, not npcSeen)
	end)
	for _, m in models do
		m:Destroy()
	end
	check(checks, "mp_no_error", okBody and 1 or 0, 1, okBody)
	if not okBody then
		metrics.error = tostring(err)
	end
	return result("multiplayer", checks, metrics)
end

-- Spawn area (contract: docs/SPAWN_AND_ROLLS_SPEC.md, sections 1 and 2).
-- BRIEF (owner, 2026-10-01): "Create a spawn area, relatively large and purple for now, close to Track 1 and
-- connected to its start, so players can walk onto the start platform to start auto racing. It is the spawn point
-- (join and respawn) and where Stop always sends the player, out of the race." Owner's answer: join/respawn = on
-- foot in the spawn area.
-- The geometry is read from the LIVE Workspace (Main builds Workspace.SpawnArea after the chain), in the local
-- space of Track 1's Start part. The player flow uses a fake player (Folder) with fake R6 characters, run
-- through the two server entry points: RunnerService.OnCharacter(player, character) (what CharacterAdded runs on join
-- and on every respawn) and RunnerService.PadTouched(player, hitPart) (what StartPad.Touched runs once it has
-- resolved the player).
-- The IVS layout constants (floor (24, -188)..(252, 44), hub (24, -100)..(184, 44), race platform at (34.3, 28.5) in
-- Track 1's Start space) were retired 2026-10-30: docs/WORLD_REDESIGN_SPEC.md section 3 "Exact coordinates are chosen
-- by the world build". The plaza is read from the live Workspace.SpawnArea instead.
local SPAWN_TOP_Y = 1
local SPAWN_TERRACE_TOP = 3.4 -- TOP_Y + 3 steps of 0.8: the SpawnLocation and the walk spawn (design doc 4.43)
local SPAWN_PAD_TOP = 1.2 -- TOP_Y + 0.2
local SPAWN_START_COOLDOWN = 2
local SPAWN_WALK_ROOT_HEIGHT = 3
local SPAWN_WALK_CLEARANCE = 75 -- RunnerService WALK_CLEARANCE
local SPAWN_LOCATION_SIZE = Vector3.new(12, 1, 12)
-- Spawn scatter (WORLD_REDESIGN_SPEC 4, lead's choice under owner 2026-11-26, proposed): spacing, rings { radius, spots }, and the
-- spawn disc's radius less an avatar's half width (1.5) that every spot keeps inside
-- The wider floor (design doc 4.43, WORLD_REDESIGN_SPEC 4 "Plaza size", proposed): world edges, growth part count, tree pit (x, z size)
-- (SPAWN_FLOOR_REACH, SPAWN_FLOOR_PARTS and SPAWN_SAKURA_PIT retired 2026-11-30 with the square floor, its growth parts and the
-- Great Sakura's pit: Sakura Dojo Hub items 7 and 9, WRS 4.5 Ground; the plateau is HubTests.hub_layout's)
local SPAWN_HUB_DRAFT = require(script.Parent.HubDraft) -- Sakura Dojo Hub draft 2 (owner 2026-11-30, WRS 4.5)
local SPAWN_SCATTER = { Spacing = 3.5, Rings = { { 4, 6 }, { 8, 12 } }, Disc = 9.5 - 1.5 }
local SPAWN_GEOM_TOL = 0.5 -- studs: footprints match the spec within this
local SPAWN_TOP_TOL = 0.1 -- studs: tops match the spec within this
local SPAWN_TOUCH_GAP = 1 -- studs: "touches" = horizontal gap at most this
local SPAWN_OVERLAP_TOL = 0.05 -- studs of footprint overlap ignored (edges that only touch)
local SPAWN_MIDDLE = 8 -- studs (horizontal) the SpawnLocation may be from the area centre
local SPAWN_AT_SPAWN = 4 -- studs (horizontal) the avatar may be from WalkSpawnCFrame
local SPAWN_FACING = 0.9 -- walk spawn look . direction to the pad centre (flat)
local SPAWN_L5_TRACK_GAP = 2 -- studs: the hub's pieces from any track part (WORLD_REDESIGN_SPEC 4.5: "Nothing of the hub ... within 2 studs of any road")
local SPAWN_STAND_MIN, SPAWN_STAND_MAX = 1.5, 5 -- root height above the floor top while standing
-- Anime town plaza (docs/WORLD_REDESIGN_SPEC.md section 4, owner 2026-10-28). Names are the test contract:
--   SpawnArea.StartGate (Model, the torii) over SpawnArea.StartPad; stalls SpawnArea.ShopStall / Marketplace
--   (no PotionsStall since hub layout H1, owner 2026-11-30), SpawnArea.IndexBoard, the sensei
--   SpawnArea.CheckpointNpc, the summon altar SpawnArea.SidekickAltar (no SpawnArea.SidekickStall since 2026-11-10).
--   Each opens its panel through the ProximityPrompt named in `Prompt` (nil = none needed).
--   No SpawnArea.RebirthShrine since 2026-11-04 (design doc 4.24 "Clear plaza"): Rebirth opens from its HUD tile.
local SPAWN_PLAZA = {
	STONE = {
		[Enum.Material.Cobblestone] = true,
		[Enum.Material.Slate] = true,
		[Enum.Material.Pavement] = true,
		[Enum.Material.Granite] = true,
		[Enum.Material.Basalt] = true,
		[Enum.Material.Limestone] = true,
		[Enum.Material.Sandstone] = true,
		[Enum.Material.Marble] = true,
		[Enum.Material.Rock] = true,
		[Enum.Material.Brick] = true,
	},
	GATE_MIN_HEIGHT = 16, -- studs: "a large torii-style gate" (test reading: about three avatars tall)
	-- ROW_X_SPREAD (the x = -72 service row) retired 2026-11-10: design doc 4.24 "Two wings" replaced the row.
	FEATURES = {
		{ Name = "ShopStall", Prompt = "OpenShop" },
		{ Name = "Marketplace", Prompt = "OpenMarket" }, -- the Market stall keeps MarketService's prompt
		{ Name = "IndexBoard", Prompt = "OpenIndex" },
		{ Name = "CheckpointNpc", Prompt = "OpenCheckpoints" }, -- the sensei (same CheckpointService rules)
		-- the summon altar replaces SidekickStall and keeps its prompt (design doc 4.36, SIDEKICK_SPEC "Summon altar")
		-- design doc 4.45 (owner 2026-11-17): its prompt reads "Summon"; the Team altar opens Team Setup
		{ Name = "SidekickAltar", Prompt = "OpenSidekicks", Action = "Summon" },
		{ Name = "TeamAltar", Prompt = "OpenTeam", Action = "Team" }, -- the Team merchant stall since 2026-11-30 (item 6)
		-- Sakura Dojo Hub item 6 (owner 2026-11-30): the Items stall (opens the Market's Potions tab) and the Quests board
		{ Name = "ItemsStall", Prompt = "OpenItems", Action = "Items" },
		{ Name = "QuestsBoard", Prompt = "OpenQuests", Action = "Quests" },
	},
	-- Spawn showpiece (design doc 4.43, owner 2026-11-11, draft C "Terrace, wide court"; WORLD_REDESIGN_SPEC section 4).
	-- World (x, z) at the floor: judged within POS_TOL studs (footprint centre) and FACE_TOL degrees.
	POS_TOL = 2.5, -- about 2, plus room for a footprint centre that is not the build origin (a stall roof's overhang)
	FACE_TOL = 10,
	SPAWN_XZ = Vector2.new(0, 0),
	PAD_XZ = Vector2.new(-84, 78),
	-- the ring of radius 84 round the spawn, one slot every 45 degrees from the gate's angle (build_plaza.py ring_spot);
	-- the Index, the Team altar and the boss gate stand as the fuller layout (owner 2026-11-25, WORLD_REDESIGN_SPEC 4.2);
	-- every front faces the spawn (Front = false: the Best Roll pedestal is round)
	-- Sakura Dojo Hub draft 2 (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" items 1, 5, 6, 8; WORLD_REDESIGN_SPEC 4.5,
	-- assets/hub_draft/report.md "Positions (draft 2)"). Replaces the ring of 84, hub layout H1's spots (Shop (-27.2, -79.5),
	-- Market (3.1, -83.9), Index (35.7, -76.1), Best Roll (83.9, 3.1), altar (57.2, 61.6), Team (-35.0, 76.4), boss gate S4
	-- (2.5, 94.8), World Portal (-70.51, 2.70)) and L5's slot 1. Tol: the gates stand on their terraces (not redrafted: within
	-- the terrace's half depth of its centre).
	RING = {
		{ Name = "ShopStall", At = SPAWN_HUB_DRAFT.Pieces.Shop.At, Front = true },
		{ Name = "Marketplace", At = SPAWN_HUB_DRAFT.Pieces.Market.At, Front = true },
		{ Name = "IndexBoard", At = SPAWN_HUB_DRAFT.Pieces.Index.At, Front = true },
		{ Name = "BestRoll", At = SPAWN_HUB_DRAFT.Pieces.BestRoll.At, Front = false },
		{ Name = "SidekickAltar", At = SPAWN_HUB_DRAFT.Pieces.AltarCourt.At, Front = true },
		{ Name = "TeamAltar", At = SPAWN_HUB_DRAFT.Pieces.Team.At, Front = true },
		{ Name = "ItemsStall", At = SPAWN_HUB_DRAFT.Pieces.Items.At, Front = true },
		{ Name = "QuestsBoard", At = SPAWN_HUB_DRAFT.Pieces.Quests.At, Front = true },
		-- remodel draft 4 (owner 2026-12-02, design doc 4.43 item 13, WRS 4.5 "Remodel draft 4"): the Boss Gate at B1, its box
		-- within the terrace's reach (Tol) and its pivot within the draft's 1 stud (Exact)
		{
			Name = "BossGate",
			At = SPAWN_HUB_DRAFT.Pieces.BossTerrace.At,
			Front = true,
			Tol = 15 + 2.5,
			Exact = SPAWN_HUB_DRAFT.Pieces.BossTerrace.DistTol,
		},
		-- remodel draft 4: the World Portal on its terrace's centre on the Boss terrace's old spot, facing the spawn (Turn 0;
		-- was draft 3's candidate A, turned 30 degrees left); its pivot within the draft's 1 stud (Exact)
		{
			Name = "WorldGate",
			At = SPAWN_HUB_DRAFT.Pieces.WorldPortal.At,
			Front = true,
			Turn = SPAWN_HUB_DRAFT.Pieces.WorldPortal.Turn,
			Exact = SPAWN_HUB_DRAFT.Pieces.WorldPortal.DistTol,
		},
	},
	-- the Saitamo spot: gamepass pedestal 1, the left one seen from the spawn (item 3, B2), 11 from the row's centre, facing the
	-- spawn ("Face the spawn", owner 2026-11-30); was L5 slot 1 (-23.7, 0.9) facing the path
	EXCLUSIVE_XZ = (function()
		local row = SPAWN_HUB_DRAFT.Pieces.Pedestals.At
		local view = row.Unit
		return row - Vector2.new(-view.Y, view.X) * (SPAWN_HUB_DRAFT.Pedestal.Across + SPAWN_HUB_DRAFT.Pedestal.Gap)
	end)(),
	-- the feet on the pedestal's top: the floor (y 1) plus the plinth, 2.5 tall (assets/hub_pieces/boards/README.md, proposed);
	-- was the L5 slot floor 3.4 plus 2.6
	EXCLUSIVE_Y = SPAWN_HUB_DRAFT.FloorTop + 2.5,
	TERRACE = { 26, 20, 14 }, -- step radii bottom up
	TERRACE_STEP = 0.8, -- studs tall
	SENSEI_XZ = SPAWN_HUB_DRAFT.Pieces.Sensei.At, -- flanking the gate's right end (draft 2); was (-80.0, 57.9)
	SENSEI_FACE_MIN = 0.5, -- "facing the path": front within 60 degrees of the direction to the path axis
}

-- Horizontal footprint of a part as a convex polygon: its 8 corners projected on XZ and the projected axes.
local function spawnPartPoly(part)
	local cf, s = part.CFrame, part.Size / 2
	local pts = {}
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				local w = cf:PointToWorldSpace(Vector3.new(x * s.X, y * s.Y, z * s.Z))
				table.insert(pts, Vector2.new(w.X, w.Z))
			end
		end
	end
	local dirs = {}
	for _, v in { cf.RightVector, cf.UpVector, cf.LookVector } do
		local d = Vector2.new(v.X, v.Z)
		if d.Magnitude > 1e-3 then
			table.insert(dirs, d.Unit)
		end
	end
	return { Points = pts, Dirs = dirs }
end

-- Separating-axis test of two convex footprints: > 0 is the gap between them, <= 0 means they overlap by -value.
local function spawnPolySeparation(a, b)
	local best = -math.huge
	for _, poly in { a, b } do
		for _, d in poly.Dirs do
			for _, ax in { d, Vector2.new(-d.Y, d.X) } do
				local aMin, aMax, bMin, bMax = math.huge, -math.huge, math.huge, -math.huge
				for _, p in a.Points do
					local v = p:Dot(ax)
					aMin, aMax = math.min(aMin, v), math.max(aMax, v)
				end
				for _, p in b.Points do
					local v = p:Dot(ax)
					bMin, bMax = math.min(bMin, v), math.max(bMax, v)
				end
				best = math.max(best, math.max(bMin - aMax, aMin - bMax))
			end
		end
	end
	return best
end

-- Local (x, z) bounds of a part in the space of `base`, and its world top Y.
local function spawnLocalBounds(base, part)
	local cf, s = part.CFrame, part.Size / 2
	local minX, maxX, minZ, maxZ, top = math.huge, -math.huge, math.huge, -math.huge, -math.huge
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				local w = cf:PointToWorldSpace(Vector3.new(x * s.X, y * s.Y, z * s.Z))
				local l = base:PointToObjectSpace(w)
				minX, maxX = math.min(minX, l.X), math.max(maxX, l.X)
				minZ, maxZ = math.min(minZ, l.Z), math.max(maxZ, l.Z)
				top = math.max(top, w.Y)
			end
		end
	end
	return Vector2.new(minX, minZ), Vector2.new(maxX, maxZ), top
end

function Scenarios.spawn_area()
	local checks = {}
	local metrics = {}
	local StarterPlayer = game:GetService("StarterPlayer")
	local SpawnArea = sharedModule("SpawnArea")
	local RunnerService = serverModule("RunnerService")
	local RaceService = serverModule("RaceService")
	local PlayerData = serverModule("PlayerData")
	local Money = serverModule("MoneyService")

	-- Constants and API (section 1)
	local moduleOk = SpawnArea ~= nil
	check(checks, "spawn_module_exists", moduleOk and 1 or 0, 1, moduleOk)
	local A = SpawnArea or {}
	-- Retired 2026-10-30 (docs/WORLD_REDESIGN_SPEC.md section 3: "Exact coordinates are chosen by the world build";
	-- section 4: "Look: lanterns, cherry trees, stone paving"): spawn_color, spawn_area_bounds_constants,
	-- spawn_hub_bounds_constants, spawn_pad_bounds_constants, spawn_pad_placement_constants. The plaza is read from
	-- the live world below instead.
	check(checks, "spawn_top_y", num(A.TOP_Y), SPAWN_TOP_Y, A.TOP_Y == SPAWN_TOP_Y)
	check(
		checks,
		"spawn_start_cooldown",
		num(A.START_COOLDOWN),
		SPAWN_START_COOLDOWN,
		A.START_COOLDOWN == SPAWN_START_COOLDOWN
	)
	check(
		checks,
		"spawn_walk_root_height",
		num(A.WALK_ROOT_HEIGHT),
		SPAWN_WALK_ROOT_HEIGHT,
		A.WALK_ROOT_HEIGHT == SPAWN_WALK_ROOT_HEIGHT
	)
	local apiOk = moduleOk
		and type(A.Build) == "function"
		and type(A.WalkCFrame) == "function"
		and type(A.Bounds) == "function"
	check(checks, "spawn_api_exists", apiOk and 1 or 0, 1, apiOk)
	-- Spawn scatter (owner 2026-11-26 "expand spawn location radius to your descretion"; WORLD_REDESIGN_SPEC 4, lead's choice,
	-- proposed): a real player stands at the walk spawn when no other avatar is within SPACING of it, else at the first free
	-- spot of two rings (6 at 4 studs, 12 at 8), on the spawn disc (radius 9.5), facing as the walk spawn does.
	local scatterOk = moduleOk and type(A.ScatterCFrame) == "function" and type(A.SCATTER) == "table"
	check(checks, "spawn_scatter_api", scatterOk and 1 or 0, 1, scatterOk)
	if scatterOk then
		local sc = A.SCATTER
		local rings = sc.Rings or {}
		local shape = sc.Spacing == SPAWN_SCATTER.Spacing
			and #rings == #SPAWN_SCATTER.Rings
			and rings[1].Radius == SPAWN_SCATTER.Rings[1][1]
			and rings[1].Spots == SPAWN_SCATTER.Rings[1][2]
			and rings[2].Radius == SPAWN_SCATTER.Rings[2][1]
			and rings[2].Spots == SPAWN_SCATTER.Rings[2][2]
		check(checks, "spawn_scatter_numbers", shape and 1 or 0, 1, shape)
		local centre = CFrame.lookAt(Vector3.new(10, 6.4, -20), Vector3.new(-30, 6.4, 20))
		local first = A.ScatterCFrame(centre, {}, 0.37)
		local dFirst = (first.Position - centre.Position).Magnitude
		check(checks, "spawn_scatter_alone_at_centre", dFirst, 0.01, dFirst <= 0.01)
		local placed, worstGap, farthest, sameFrame = {}, math.huge, 0, true
		local spots = 1 + SPAWN_SCATTER.Rings[1][2] + SPAWN_SCATTER.Rings[2][2]
		for i = 1, spots + 1 do -- one more than the spots: the last finds none free and takes the farthest
			local cf = A.ScatterCFrame(centre, placed, (i * 0.618) % 1)
			local off = cf.Position - centre.Position
			farthest = math.max(farthest, Vector2.new(off.X, off.Z).Magnitude)
			sameFrame = sameFrame and math.abs(off.Y) <= 0.01 and cf.LookVector:Dot(centre.LookVector) >= 0.999
			if i <= spots then
				for _, p in placed do
					worstGap = math.min(worstGap, Vector2.new(p.X - cf.X, p.Z - cf.Z).Magnitude)
				end
			end
			table.insert(placed, cf.Position)
		end
		check(checks, "spawn_scatter_spaced", worstGap, SPAWN_SCATTER.Spacing, worstGap >= SPAWN_SCATTER.Spacing)
		check(checks, "spawn_scatter_on_disc", farthest, SPAWN_SCATTER.Disc, farthest <= SPAWN_SCATTER.Disc + 0.01)
		check(checks, "spawn_scatter_faces_as_walk_spawn", sameFrame and 1 or 0, 1, sameFrame)
	end
	-- spawn_floor_reach, spawn_floor_growth_parts, spawn_floor_covers_reach, spawn_floor_parts_apart and spawn_floor_sakura_pit
	-- retired 2026-11-30: the square floor, its growth parts and the Great Sakura's pit are replaced by one paved plateau (Sakura
	-- Dojo Hub items 7 and 9, WRS 4.5 Ground); the plateau's checks are HubTests.hub_layout's (hub_plateau_walkable,
	-- hub_floor_inside_rim, hub_no_floor_rects, hub_no_sakura_pit).
	-- The boss gate: built in both worlds on the ahead-left terrace (Sakura Dojo Hub item 8, owner 2026-11-30; was on in World 2
	-- only at spot S4, owner 2026-11-26)
	local GateSwitch = sharedModule("BossGateConfig")
	local gateShipped = GateSwitch ~= nil and GateSwitch.LIVE == true
	check(checks, "spawn_boss_gate_on_in_both_worlds", gateShipped and 1 or 0, 1, gateShipped)
	local serviceOk = RunnerService ~= nil
		and RaceService ~= nil
		and PlayerData ~= nil
		and Money ~= nil
		and type(RunnerService.OnCharacter) == "function"
		and type(RunnerService.PadTouched) == "function"
		and type(RunnerService.SetAutoRace) == "function"
		and type(RunnerService.IsAutoRacing) == "function"
		and type(RunnerService.GetRunner) == "function"
		and type(RunnerService.GetRun) == "function"
		and type(RunnerService.WalkSpawnCFrame) == "function"
		and type(RaceService.NewRun) == "function"
		and type(RaceService.GetRoute) == "function"
	check(checks, "spawn_runner_service_hooks_exist", serviceOk and 1 or 0, 1, serviceOk)

	-- The live chain and Track 1's Start part
	local trackFolder = Workspace:FindFirstChild("Track")
	local specs = type(TrackRegistry.Chain) == "function" and TrackRegistry.Chain() or {}
	local track1 = trackFolder and specs[1] and trackFolder:FindFirstChild(specs[1].Name)
	local startPart = track1 and track1:FindFirstChild("Start")
	local chainOk = startPart ~= nil and startPart:IsA("BasePart")
	check(checks, "spawn_live_chain_present", chainOk and 1 or 0, 1, chainOk)

	-- Workspace.SpawnArea and its parts
	local area = Workspace:FindFirstChild("SpawnArea")
	local areaOk = area ~= nil and area:IsA("Model")
	check(checks, "spawn_area_model_exists", areaOk and 1 or 0, 1, areaOk)
	if not (chainOk and areaOk) then
		return result("spawn_area", checks, metrics)
	end
	local base = startPart.CFrame
	-- The plaza floor is the Floor* parts together (Sakura Dojo Hub, WRS 4.5 Ground: one paved plateau plus collision stand-ins,
	-- contract "Floor*"); was one part named Floor. Every floor check below reads the union.
	local floors = {}
	for _, d in area:GetChildren() do
		if d:IsA("BasePart") and string.sub(d.Name, 1, 5) == "Floor" then
			table.insert(floors, d)
		end
	end
	local spawn = area:FindFirstChild("Spawn")
	local pad = area:FindFirstChild("StartPad")
	local floorOk = #floors > 0
	local spawnOk = spawn ~= nil and spawn:IsA("SpawnLocation")
	local padOk = pad ~= nil and pad:IsA("BasePart")
	check(checks, "spawn_floor_exists", floorOk and 1 or 0, 1, floorOk)
	check(checks, "spawn_location_exists", spawnOk and 1 or 0, 1, spawnOk)
	check(checks, "spawn_start_pad_exists", padOk and 1 or 0, 1, padOk)

	-- Floor: the plaza, anchored, walkable, stone paving (spec section 4), top at TOP_Y. Its centre is the plaza centre.
	-- Retired 2026-10-30 with the IVS purple floor (WORLD_REDESIGN_SPEC sections 3 and 4: coordinates chosen by the
	-- world build, stone paving): spawn_floor_covers_area,
	-- spawn_floor_228_by_232, spawn_floor_purple, spawn_floor_smooth_plastic, and the floor edge walls
	-- (spawn_edges_exist, spawn_edges_low_and_anchored, spawn_edges_cover_three_outer_sides,
	-- spawn_near_curb_open_at_pad, spawn_no_edge_on_pad_side, spawn_no_edge_inside_floor), which walled the IVS floor
	-- on its open sides (the Dojo plots that stood there are removed, design doc 4.43).
	-- the plaza centre: SpawnArea.CENTRE in the hub frame (the spawn; the plateau itself is off-centre round it, L2)
	local centreLocal = A.CENTRE or Vector2.new(118, -80)
	local centreWorld = A.Base and A.Base(base):PointToWorldSpace(Vector3.new(centreLocal.X, 0, centreLocal.Y))
		or (base * CFrame.new(centreLocal.X, 0, centreLocal.Y)).Position
	local plazaCentre = Vector3.new(centreWorld.X, 0, centreWorld.Z)
	-- The walkable area (remodel draft 3, owner 2026-12-02, design doc 4.43 items 7, 9 and 12: the bricks pave the paths and
	-- plazas, grass lies between, the court and the pond are cut out): the grass Floor* strips, the spawn's Terrace* steps and
	-- Spawn, the HubPaths paving (Path*, Plaza*, Poly*, Ring*), the HubTerraces' parts and the court's CourtFloor.
	local walkables = table.clone(floors)
	for _, d in area:GetChildren() do
		if d:IsA("BasePart") and (string.sub(d.Name, 1, 7) == "Terrace" or d.Name == "Spawn") then
			table.insert(walkables, d)
		end
	end
	local hubPaths = area:FindFirstChild("HubPaths")
	local isPaving = {}
	for _, d in hubPaths and hubPaths:GetDescendants() or {} do
		if d:IsA("BasePart") then
			for _, prefix in { "Path", "Plaza", "Poly", "Ring" } do
				if string.sub(d.Name, 1, #prefix) == prefix then
					table.insert(walkables, d)
					isPaving[d] = true
					break
				end
			end
		end
	end
	local hubTerraces = area:FindFirstChild("HubTerraces")
	for _, d in hubTerraces and hubTerraces:GetDescendants() or {} do
		if d:IsA("BasePart") then
			table.insert(walkables, d)
		end
	end
	local court = area:FindFirstChild("AltarCourt")
	for _, d in court and court:GetDescendants() or {} do
		if d:IsA("BasePart") and d.Name == "CourtFloor" then
			table.insert(walkables, d)
		end
	end
	-- true if a world position lies over a part in plan: a vertical cylinder by its radius, any other part by its box across
	-- the two local axes nearest the horizontal
	local function overPart(f, pos)
		local l = f.CFrame:PointToObjectSpace(pos)
		local axes = {
			{ math.abs(f.CFrame.RightVector.Y), l.X, f.Size.X },
			{ math.abs(f.CFrame.UpVector.Y), l.Y, f.Size.Y },
			{ math.abs(f.CFrame.LookVector.Y), l.Z, f.Size.Z },
		}
		table.sort(axes, function(a, b)
			return a[1] > b[1]
		end) -- axes[1] is the vertical one
		if f:IsA("Part") and f.Shape == Enum.PartType.Cylinder and math.abs(f.CFrame.RightVector.Y) > 0.99 then
			return Vector2.new(l.Y, l.Z).Magnitude <= math.min(f.Size.Y, f.Size.Z) / 2
		end
		return math.abs(axes[2][2]) <= axes[2][3] / 2 and math.abs(axes[3][2]) <= axes[3][3] / 2
	end
	local function onPlaza(pos)
		for _, f in walkables do
			if overPart(f, pos) then
				return true
			end
		end
		return false
	end
	if floorOk then
		-- every Floor* part: top at TOP_Y, anchored, walkable (the plateau's top; its terraces and the court are their own parts).
		-- The Floor* parts are the grass between the paths since remodel draft 3 (design doc 4.43 item 12, 2026-12-02: "the
		-- bricks now pave the paths, plazas, court approach and court walk; grass ... between"), so spawn_floor_stone_paving
		-- moved to the spawn plaza's paving below.
		local worstTop, anchored, collide = 0, true, true
		for _, f in floors do
			local _, _, fTop = spawnLocalBounds(base, f)
			worstTop = math.max(worstTop, math.abs(fTop - SPAWN_TOP_Y))
			anchored = anchored and f.Anchored
			collide = collide and f.CanCollide
		end
		check(checks, "spawn_floor_top", worstTop, SPAWN_TOP_TOL, worstTop <= SPAWN_TOP_TOL)
		check(checks, "spawn_floor_anchored", anchored and 1 or 0, 1, anchored)
		check(checks, "spawn_floor_walkable", collide and 1 or 0, 1, collide)
	end
	-- the spawn plaza (WRS 4.5 "Remodel draft 3", "Paths and plazas": "round the spawn terrace (radius 37)"): HubPaths
	-- Plaza_spawn parts exist, each textured or of stone, and the paving covers a ring at r 31 round the spawn (outside the
	-- terrace's r 26) at every 15 degrees
	do
		-- stone: a stone material, or the paving image (HubPaths lays SmoothPlastic under a stone Texture)
		local plaza, stone, paving = {}, true, {}
		for _, d in hubPaths and hubPaths:GetDescendants() or {} do
			if isPaving[d] then
				table.insert(paving, d) -- the carpet avenue's Poly meets the plaza ahead: any paving covers the ring
			end
			if d:IsA("BasePart") and string.sub(d.Name, 1, 11) == "Plaza_spawn" then
				table.insert(plaza, d)
				local textured = d:FindFirstChildOfClass("Texture") ~= nil or d:FindFirstChildOfClass("Decal") ~= nil
				stone = stone and (textured or SPAWN_PLAZA.STONE[d.Material] == true)
			end
		end
		local covered = 0
		for a = 0, 345, 15 do
			local r = math.rad(a)
			local q = plazaCentre + Vector3.new(math.cos(r) * 31, SPAWN_TOP_Y, math.sin(r) * 31)
			for _, d in paving do
				if overPart(d, q) then
					covered += 1
					break
				end
			end
		end
		local paved = #plaza > 0 and stone and covered == 24
		-- value: bearings covered (of 24); -1 with no Plaza_spawn part or one neither textured nor of stone
		check(checks, "spawn_floor_stone_paving", (#plaza > 0 and stone) and covered or -1, 24, paved)
	end

	-- SpawnLocation: the game's only one, Neutral, Duration 0, 12 x 1 x 12, purple, in the middle of the HUB, top at TOP_Y
	local spawnCount = 0
	for _, d in Workspace:GetDescendants() do
		if d:IsA("SpawnLocation") then
			spawnCount += 1
		end
	end
	check(checks, "spawn_only_spawn_location", spawnCount, 1, spawnCount == 1 and spawnOk)
	if spawnOk then
		check(checks, "spawn_location_neutral", spawn.Neutral and 1 or 0, 1, spawn.Neutral == true)
		check(checks, "spawn_location_duration", spawn.Duration, 0, spawn.Duration == 0)
		local sizeErr = (spawn.Size - SPAWN_LOCATION_SIZE).Magnitude
		check(checks, "spawn_location_size", sizeErr, 0.01, sizeErr <= 0.01)
		-- spawn_location_purple retired 2026-10-30 (spec section 4 look)
		local _, _, sTop = spawnLocalBounds(base, spawn)
		check(
			checks,
			"spawn_location_top",
			sTop,
			SPAWN_TERRACE_TOP,
			math.abs(sTop - SPAWN_TERRACE_TOP) <= SPAWN_TOP_TOL
		)
		-- spec section 4: "One SpawnLocation at the plaza centre"
		local dMid = hdist(spawn.Position, plazaCentre)
		check(checks, "spawn_location_in_middle", dMid, SPAWN_MIDDLE, floorOk and dMid <= SPAWN_MIDDLE)
	end

	-- StartPad: anchored, tagged StartPad, touchable, top TOP_Y + 0.2, touching the plaza, under the torii StartGate
	-- (spec section 4: "walking through it starts the run (the IVS StartPad rules and cooldown, tag StartPad)").
	-- Retired 2026-10-30 with the Race Start pavilion ("a large torii-style gate replaces the Race Start pavilion"):
	-- spawn_pad_covers_bounds, spawn_pad_neon, spawn_pad_bright_green, spawn_pad_race_sign, spawn_pad_front_faces_hub,
	-- spawn_pad_hub_entrance_open; and spawn_pad_clear_of_track1_start, contradicted by section 3 ("The track chain
	-- starts at the hub's start gate"; world_layout checks world_track1_start_at_start_gate).
	if padOk then
		local _, _, pTop = spawnLocalBounds(base, pad)
		check(checks, "spawn_pad_top", pTop, SPAWN_PAD_TOP, math.abs(pTop - SPAWN_PAD_TOP) <= SPAWN_TOP_TOL)
		check(checks, "spawn_pad_anchored", pad.Anchored and 1 or 0, 1, pad.Anchored)
		local tagged = CollectionService:HasTag(pad, "StartPad")
		check(checks, "spawn_pad_tagged", tagged and 1 or 0, 1, tagged)
		check(checks, "spawn_pad_can_touch", pad.CanTouch and 1 or 0, 1, pad.CanTouch)
		local padPoly = spawnPartPoly(pad)
		if floorOk then
			local gapArea = math.huge
			for _, f in floors do
				gapArea = math.min(gapArea, spawnPolySeparation(padPoly, spawnPartPoly(f)))
			end
			check(checks, "spawn_pad_touches_area", gapArea, SPAWN_TOUCH_GAP, gapArea <= SPAWN_TOUCH_GAP)
		end
	end
	local gate = area:FindFirstChild("StartGate")
	local gateOk = gate ~= nil and gate:IsA("Model") and #gate:GetDescendants() > 0
	check(checks, "spawn_start_gate_exists", gateOk and 1 or 0, 1, gateOk)
	if gateOk then
		local gateCF, gateSize = gate:GetBoundingBox()
		check(
			checks,
			"spawn_start_gate_large",
			gateSize.Y,
			SPAWN_PLAZA.GATE_MIN_HEIGHT,
			gateSize.Y >= SPAWN_PLAZA.GATE_MIN_HEIGHT
		)
		local anchoredGate = true
		for _, d in gate:GetDescendants() do
			if d:IsA("BasePart") and not d.Anchored then
				anchoredGate = false
			end
		end
		check(checks, "spawn_start_gate_anchored", anchoredGate and 1 or 0, 1, anchoredGate)
		if padOk then
			-- walking through the gate is walking onto the pad: the Race Start gate stands "just before the pad" (WRS 4.5 table)
			-- with the pad "right behind the opening" and "the gate and pad touch by design" (approved draft 2,
			-- assets/hub_draft/report.md; the gate moved 15 toward the spawn, owner 2026-11-30). Was the pad's centre inside the
			-- gate's footprint (the torii over the pad). So: the pad's centre within the gate's width across, beyond the gate's
			-- centre seen from the spawn, and the pad's footprint within SPAWN_TOUCH_GAP of the gate's box.
			local gateAt = Vector2.new(gateCF.Position.X, gateCF.Position.Z)
			local path = (gateAt - Vector2.new(plazaCentre.X, plazaCentre.Z)).Unit -- from the spawn through the gate
			local toPad = Vector2.new(pad.Position.X, pad.Position.Z) - gateAt
			local rx = Vector2.new(gateCF.RightVector.X, gateCF.RightVector.Z)
			local lz = Vector2.new(gateCF.LookVector.X, gateCF.LookVector.Z)
			-- the gate's width: its box's horizontal side most across the path
			local width = math.abs(rx.Unit:Dot(path)) < math.abs(lz.Unit:Dot(path)) and gateSize.X or gateSize.Z
			local beyond = toPad:Dot(path) > 0
			local acrossOk = math.abs(toPad:Dot(Vector2.new(-path.Y, path.X))) <= width / 2
			local touchGap =
				spawnPolySeparation(spawnPartPoly(pad), spawnPartPoly({ CFrame = gateCF, Size = gateSize }))
			local touches = beyond and acrossOk and touchGap <= SPAWN_TOUCH_GAP
			check(checks, "spawn_pad_under_start_gate", touchGap, SPAWN_TOUCH_GAP, touches)
			-- and the opening is free: no colliding gate part in the avatar-sized box standing on the pad centre
			local params = OverlapParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = { gate }
			local blocked = 0
			local box = CFrame.new(pad.Position + Vector3.new(0, pad.Size.Y / 2 + 3, 0))
			for _, hit in Workspace:GetPartBoundsInBox(box, Vector3.new(4, 5, 4), params) do
				if hit.CanCollide then
					blocked += 1
				end
			end
			check(checks, "spawn_start_gate_opening_walkable", blocked, 0, blocked == 0)
		end
	end

	-- Plaza features (spec section 4): each a Model on the plaza, anchored, with its panel's ProximityPrompt
	local spawnBlockers = {}
	for _, p in { spawn, pad } do
		if p and p:IsA("BasePart") then
			table.insert(spawnBlockers, spawnPartPoly(p))
		end
	end
	for _, f in SPAWN_PLAZA.FEATURES do
		local model = area:FindFirstChild(f.Name)
		local exists = model ~= nil and model:IsA("Model")
		check(checks, "plaza_" .. f.Name .. "_exists", exists and 1 or 0, 1, exists)
		if exists then
			local promptOk, action = f.Prompt == nil, nil
			for _, d in model:GetDescendants() do
				if d:IsA("ProximityPrompt") and d.Name == f.Prompt then
					promptOk, action = true, d.ActionText
				end
			end
			check(checks, "plaza_" .. f.Name .. "_prompt", promptOk and 1 or 0, 1, promptOk)
			if f.Action then
				check(
					checks,
					"plaza_" .. f.Name .. "_prompt_text",
					action == f.Action and 1 or 0,
					1,
					action == f.Action
				)
			end
			local onFloor, clear, count = true, true, 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					count += 1
					onFloor = onFloor and onPlaza(d.Position) and d.Anchored
					for _, poly in spawnBlockers do
						clear = clear and spawnPolySeparation(spawnPartPoly(d), poly) >= -SPAWN_OVERLAP_TOL
					end
				end
			end
			check(checks, "plaza_" .. f.Name .. "_on_plaza_anchored", count, 1, count > 0 and onFloor)
			check(checks, "plaza_" .. f.Name .. "_clear_of_spawn_and_pad", clear and 1 or 0, 1, clear)
		end
	end
	-- the sensei: the checkpoint NPC's own label says so (the look is free; the role must be readable)
	local npc = area:FindFirstChild("CheckpointNpc")
	local sensei = false
	for _, d in npc and npc:GetDescendants() or {} do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and string.find(string.upper(d.Text), "SENSEI", 1, true) then
			sensei = true
		end
	end
	check(checks, "plaza_checkpoint_npc_is_sensei", sensei and 1 or 0, 1, sensei)

	-- Clear plaza (design doc 4.24, owner 2026-11-04): no shrine
	local noShrine = area:FindFirstChild("RebirthShrine") == nil
	check(checks, "plaza_no_rebirth_shrine", noShrine and 1 or 0, 1, noShrine)
	-- Hub layout H1 (owner 2026-11-30, design doc 4.43 "Hub layout H1" 4): no potion merchant, its stall or its prompt
	local potions = area:FindFirstChild("PotionsStall") ~= nil
	for _, d in area:GetDescendants() do
		potions = potions or (d:IsA("ProximityPrompt") and d.Name == "OpenPotions")
	end
	check(checks, "plaza_no_potions_stall", potions and 1 or 0, 0, not potions)
	-- plaza_service_row_straight (one row south to north at x = -72, the sensei at its end) retired 2026-11-10: design
	-- doc 4.24 "Two wings" replaced Clear plaza's service row and put the sensei beside the gate.

	-- Spawn showpiece (design doc 4.43, owner 2026-11-11, draft C; WORLD_REDESIGN_SPEC section 4): the six service
	-- buildings on a ring of radius 84 round the spawn, every front facing it; the Saitamo pedestal on the terrace.
	local W = SPAWN_PLAZA
	local axis = (W.PAD_XZ - W.SPAWN_XZ).Unit
	local right = Vector2.new(-axis.Y, axis.X) -- Roblox: looking along (x, z), right is (-z, x)
	local function side(p) -- > 0: right of the path, facing the gate from the spawn
		return (p - W.SPAWN_XZ):Dot(right)
	end
	-- the footprint centre (bounding box), so the reading does not depend on where the pivot sits
	local function centreOf(model)
		if not (model and model:IsA("Model")) then
			return nil
		end
		local ok, cf = pcall(model.GetBoundingBox, model)
		return ok and Vector2.new(cf.Position.X, cf.Position.Z) or nil
	end
	-- the front: the pivot's LookVector (stall counters, the Market counter, the Index scroll, the sensei's prompt)
	local function frontOf(model)
		local look = model and model:IsA("Model") and model:GetPivot().LookVector
		local f = look and Vector2.new(look.X, look.Z)
		return f and f.Magnitude > 1e-3 and f.Unit or nil
	end
	local function degBetween(a, b)
		return math.deg(math.acos(math.clamp(a:Dot(b.Unit), -1, 1)))
	end
	local function placed(name, at, want, tol)
		local err = at and (at - want).Magnitude or -1
		tol = tol or W.POS_TOL
		check(checks, "plaza_" .. name .. "_at_showpiece_spot", err, tol, at ~= nil and err <= tol)
	end
	local function faces(name, front, want)
		local deg = front and want and degBetween(front, want) or -1
		check(checks, "plaza_" .. name .. "_faces_spawn", deg, W.FACE_TOL, front ~= nil and deg <= W.FACE_TOL)
	end

	-- The ring: each building at its slot, its front toward the spawn
	local BossGateConfig = sharedModule("BossGateConfig")
	local gateLive = BossGateConfig ~= nil and BossGateConfig.LIVE == true
	for _, e in W.RING do
		local model = area:FindFirstChild(e.Name)
		if e.Name == "BossGate" and not gateLive then -- switched off (BossGateConfig.LIVE): nothing of it is built
			check(checks, "plaza_boss_gate_off_absent", model and 1 or 0, 0, model == nil)
			continue
		end
		placed(e.Name, centreOf(model), e.At, e.Tol)
		if e.Exact then
			-- the pivot (the model's root on its spot) within the draft's DistTol (remodel draft 4)
			local pivot = model and model:IsA("Model") and model:GetPivot().Position
			local err = pivot and (Vector2.new(pivot.X, pivot.Z) - e.At).Magnitude or -1
			check(checks, "plaza_" .. e.Name .. "_at_draft_spot", err, e.Exact, pivot ~= nil and err <= e.Exact)
		end
		if e.Front then
			faces(e.Name, frontOf(model), SPAWN_HUB_DRAFT.Turned((W.SPAWN_XZ - e.At).Unit, e.Turn))
		end
	end
	local noStall = area:FindFirstChild("SidekickStall") == nil
	check(checks, "plaza_no_sidekick_stall", noStall and 1 or 0, 1, noStall)

	-- The terrace: one stone cylinder per step, centred on the spawn, radius and top as the spec, walkable
	for i, radius in W.TERRACE do
		local step = area:FindFirstChild("Terrace" .. i)
		local okStep = step ~= nil and step:IsA("BasePart") and step.Shape == Enum.PartType.Cylinder and step.CanCollide
		local r = okStep and step.Size.Y / 2 or -1
		check(checks, "spawn_terrace_" .. i .. "_radius", r, radius, okStep and math.abs(r - radius) <= SPAWN_GEOM_TOL)
		local stepTop = okStep and step.Position.Y + step.Size.X / 2 or -1
		local wantTop = SPAWN_TOP_Y + i * W.TERRACE_STEP
		check(
			checks,
			"spawn_terrace_" .. i .. "_top",
			stepTop,
			wantTop,
			okStep and math.abs(stepTop - wantTop) <= SPAWN_TOP_TOL
		)
		local dStep = okStep and hdist(step.Position, plazaCentre) or -1
		check(checks, "spawn_terrace_" .. i .. "_centred", dStep, SPAWN_GEOM_TOL, okStep and dStep <= SPAWN_GEOM_TOL)
	end

	-- The exclusive pedestal is client display (Client/PlazaSkyLoop) placed from Shared/PlazaAssets Exclusive, on L5 slot 1
	-- (WORLD_REDESIGN_SPEC 4.3, owner 2026-11-29; was the terrace's middle step), facing the path (owner 2026-11-30 "Face the
	-- path"; was facing the spawn); no Legends remain (design doc 4.43; 4.24, owner 2026-11-10)
	local PlazaAssets = sharedModule("PlazaAssets")
	local CharacterCatalog = sharedModule("CharacterCatalog")
	local legends = PlazaAssets and PlazaAssets.Legends or {}
	check(checks, "plaza_no_legends", #legends, 0, #legends == 0)
	local exclusive = PlazaAssets and PlazaAssets.Exclusive or {}
	local isExclusive = CharacterCatalog ~= nil and exclusive.Id == CharacterCatalog.EXCLUSIVE_ID
	check(checks, "plaza_exclusive_is_saitamo", isExclusive and 1 or 0, 1, isExclusive)
	local exclusiveAt = typeof(exclusive.Pos) == "Vector3" and Vector2.new(exclusive.Pos.X, exclusive.Pos.Z) or nil
	placed("exclusive", exclusiveAt, W.EXCLUSIVE_XZ)
	local front = typeof(exclusive.Face) == "Vector3" and Vector2.new(exclusive.Face.X, exclusive.Face.Z)
	-- Facing: "Face the spawn" (owner 2026-11-30, Sakura Dojo Hub item 3; replaces L5's "Face the path"). FACE_TOL kept.
	local toSpawn = exclusiveAt and exclusiveAt.Magnitude > 1e-3 and (W.SPAWN_XZ - exclusiveAt).Unit
	local exDeg = front and toSpawn and front.Magnitude > 1e-3 and degBetween(front.Unit, toSpawn) or -1
	check(checks, "plaza_exclusive_faces_spawn", exDeg, W.FACE_TOL, exDeg >= 0 and exDeg <= W.FACE_TOL)
	local exclusiveY = typeof(exclusive.Pos) == "Vector3" and exclusive.Pos.Y or -1
	local wantExclusiveY = W.EXCLUSIVE_Y
	check(
		checks,
		"plaza_exclusive_on_terrace",
		exclusiveY,
		wantExclusiveY,
		math.abs(exclusiveY - wantExclusiveY) <= SPAWN_TOP_TOL
	)
	-- its pedestal mesh moves with it (WORLD_REDESIGN_SPEC 7: the rig stands on its pedestal)
	local onPedestal = false
	for _, p in PlazaAssets and PlazaAssets.Placed or {} do
		if
			exclusiveAt
			and type(p.Key) == "string"
			-- pedestal 1's plain plinth (item 3), or the Saitamo pedestal's own mesh where it was
			and (string.sub(p.Key, 1, 14) == "LegendPedestal" or string.sub(p.Key, 1, 16) == "GamepassPedestal")
			and (Vector2.new(p.Pos.X, p.Pos.Z) - exclusiveAt).Magnitude <= W.POS_TOL
		then
			onPedestal = true
		end
	end
	check(checks, "plaza_exclusive_on_pedestal", onPedestal and 1 or 0, 1, onPedestal)

	-- The sensei beside the gate, facing the path (CheckpointConfig.NPC_POS). Since the Sakura Dojo Hub the path is the red
	-- carpet from the spawn to Race Start, on the same spawn-pad axis (lead's choice, WRS 4.5 (proposed))
	local npcModel = area:FindFirstChild("CheckpointNpc")
	local senseiAt = centreOf(npcModel)
	placed("CheckpointNpc", senseiAt, W.SENSEI_XZ)
	local senseiFront = frontOf(npcModel)
	local toPath = senseiAt and (side(senseiAt) > 0 and -right or right)
	local senseiDot = senseiFront and toPath and senseiFront:Dot(toPath) or -1
	check(checks, "plaza_sensei_faces_path", senseiDot, W.SENSEI_FACE_MIN, senseiDot >= W.SENSEI_FACE_MIN)

	-- SpawnArea.Bounds(start): world boxes of the plaza floor (Area) and the pad (Pad), Y = TOP_Y. Was compared with the
	-- IVS constant rects; since 2026-10-30 (spec section 3, coordinates chosen by the world build) with the live parts.
	if apiOk and floorOk and padOk then
		local okB, bounds = pcall(A.Bounds, base)
		-- the world box of a part, or of a list of parts (the Floor* union)
		local function worldBox(part)
			local lo, hi = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
			for _, p in typeof(part) == "Instance" and { part } or part do
				local cf, h = p.CFrame, p.Size / 2
				for _, x in { -h.X, h.X } do
					for _, z in { -h.Z, h.Z } do
						local w = cf:PointToWorldSpace(Vector3.new(x, 0, z))
						lo = Vector3.new(math.min(lo.X, w.X), 0, math.min(lo.Z, w.Z))
						hi = Vector3.new(math.max(hi.X, w.X), 0, math.max(hi.Z, w.Z))
					end
				end
			end
			return lo, hi
		end
		local function boxErr(b, part)
			if type(b) ~= "table" or typeof(b.Min) ~= "Vector3" or typeof(b.Max) ~= "Vector3" then
				return math.huge
			end
			local lo, hi = worldBox(part)
			local bLo = Vector3.new(math.min(b.Min.X, b.Max.X), 0, math.min(b.Min.Z, b.Max.Z))
			local bHi = Vector3.new(math.max(b.Min.X, b.Max.X), 0, math.max(b.Min.Z, b.Max.Z))
			local e =
				math.max(math.abs(bLo.X - lo.X), math.abs(bLo.Z - lo.Z), math.abs(bHi.X - hi.X), math.abs(bHi.Z - hi.Z))
			return math.max(e, math.abs(b.Min.Y - SPAWN_TOP_Y), math.abs(b.Max.Y - SPAWN_TOP_Y))
		end
		-- the area's box is the plateau's round its rim (Shared/HubLayout.RimAt, x at least Plateau.MinX), sampled every 0.25
		-- degrees (SpawnArea samples every 3: up to 0.03 inside, hence BOUNDS_RIM_TOL); since remodel draft 3 the grass Floor*
		-- strips no longer reach the rim everywhere, so they are not the area's box
		local Layout = sharedModule("HubLayout")
		local rimParts = nil
		if Layout and type(Layout.RimAt) == "function" then
			local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
			for a = -180, 179.75, 0.25 do
				local q = Layout.At(a, Layout.RimAt(a))
				q = Vector2.new(math.max(q.X, Layout.Plateau.MinX), q.Y)
				lo, hi = lo:Min(q), hi:Max(q)
			end
			local mid = (lo + hi) / 2 + centreLocal
			local frame = (A.Base and A.Base(base) or base) * CFrame.new(mid.X, SPAWN_TOP_Y, mid.Y)
			rimParts = { { CFrame = frame, Size = Vector3.new(hi.X - lo.X, 0, hi.Y - lo.Y) } }
		end
		local BOUNDS_RIM_TOL = 0.05
		local eA = okB and type(bounds) == "table" and rimParts and boxErr(bounds.Area, rimParts) or math.huge
		local eP = okB and type(bounds) == "table" and boxErr(bounds.Pad, pad) or math.huge
		check(checks, "spawn_bounds_area", eA == math.huge and -1 or eA, BOUNDS_RIM_TOL, eA <= BOUNDS_RIM_TOL)
		check(checks, "spawn_bounds_pad", eP == math.huge and -1 or eP, 0.01, eP <= 0.01)
	end

	-- Walk spawn: SpawnArea.WalkCFrame(start) == RunnerService.WalkSpawnCFrame(), at the plaza centre (the Floor's centre
	-- since 2026-10-30; was the IVS hub rect's centre), root WALK_ROOT_HEIGHT above TOP_Y, facing the pad, on the
	-- plaza, >= WALK_CLEARANCE from every race waypoint
	local okW, walkCF = false, nil
	if serviceOk then
		okW, walkCF = pcall(RunnerService.WalkSpawnCFrame)
	end
	local walkOk = okW and typeof(walkCF) == "CFrame"
	check(checks, "spawn_walk_spawn_is_cframe", walkOk and 1 or 0, 1, walkOk)
	if not walkOk then
		walkCF = base * CFrame.new(104, 3, -28)
	end
	if apiOk and walkOk then
		local okA, areaCF = pcall(A.WalkCFrame, base)
		local same = okA
			and typeof(areaCF) == "CFrame"
			and (areaCF.Position - walkCF.Position).Magnitude <= 0.01
			and areaCF.LookVector:Dot(walkCF.LookVector) >= 0.999
		check(checks, "spawn_walk_spawn_is_area_walk_cframe", same and 1 or 0, 1, same)
	end
	local dCentre = hdist(walkCF.Position, plazaCentre)
	check(checks, "spawn_walk_at_area_centre", dCentre, SPAWN_GEOM_TOL, floorOk and dCentre <= SPAWN_GEOM_TOL)
	local wantY = SPAWN_TERRACE_TOP + SPAWN_WALK_ROOT_HEIGHT
	check(checks, "spawn_walk_root_height", walkCF.Position.Y, wantY, math.abs(walkCF.Position.Y - wantY) <= 0.05)
	local insideHub = onPlaza(walkCF.Position)
	check(checks, "spawn_walk_inside_area", insideHub and 1 or 0, 1, insideHub)
	local padCentre = padOk and pad.Position or walkCF.Position
	local toPad = flatV(padCentre - walkCF.Position)
	local look = flatV(walkCF.LookVector)
	local facing = (toPad.Magnitude > 1e-6 and look.Magnitude > 1e-6) and look.Unit:Dot(toPad.Unit) or -1
	check(checks, "spawn_walk_faces_pad", facing, SPAWN_FACING, facing >= SPAWN_FACING)
	local route = serviceOk and RaceService.GetRoute() or nil
	local wps = route and route.Path and route.Path.WorldWaypoints or {}
	local nearest = math.huge
	for _, w in wps do
		nearest = math.min(nearest, hdist(w, walkCF.Position))
	end
	check(checks, "spawn_route_present", #wps, 2, #wps >= 2)
	check(
		checks,
		"spawn_walk_clear_of_race_path",
		nearest == math.huge and -1 or nearest,
		SPAWN_WALK_CLEARANCE,
		#wps >= 2 and nearest >= SPAWN_WALK_CLEARANCE
	)

	-- No part of the area (floor, edges, spawn, pad) overlaps any road / wall / checkpoint part of ANY chained
	-- track horizontally (each track's Ground and its invisible Start marker are not road)
	-- Broad-phased and yielding (TrackChainTests.footprintOverlaps): the overlap count is exact; the closest gap is
	-- exact whenever some pair lies within BROAD_MARGIN studs (-1 when none does)
	local trackParts, areaParts = {}, {}
	for _, d in trackFolder:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Ground" and d.Name ~= "Start" then
			table.insert(trackParts, d)
		end
	end
	for _, d in area:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(areaParts, d)
		end
	end
	metrics.track_parts_checked = #trackParts
	local overlaps, worst, worstA, worstB = require(script.Parent.TrackChainTests).footprintOverlaps(
		areaParts,
		trackParts,
		spawnPartPoly,
		spawnPolySeparation,
		SPAWN_OVERLAP_TOL
	)
	local worstName = worstA and (worstA.Name .. "/" .. worstB:GetFullName()) or ""
	if overlaps > 0 then
		metrics.worst_overlap = worstName
	end
	metrics.closest_track_gap = worst == math.huge and -1 or round(worst)
	check(checks, "spawn_area_no_track_overlap", overlaps, 0, #trackParts > 0 and overlaps == 0)
	-- Spawn layout L5 (owner 2026-11-29, WORLD_REDESIGN_SPEC 4.3): the moved pieces, the World Portal and the terrace deck
	-- (SpawnArea.Deck, proposed), keep at least 2 studs from every track part, as the floor's edges do (section 4 "Plaza size":
	-- every gap at least 2.00; 4.3 keeps "the floor edges and every piece at least 2 studs inside them"). Hub layout H1 (owner
	-- 2026-11-30, WORLD_REDESIGN_SPEC 4.4) adds the outline track along the floor's edges.
	local movedParts = {}
	-- Sakura Dojo Hub (owner 2026-11-30, WRS 4.5): the L5 deck is gone (item 4); every new piece of the hub keeps the 2 studs too
	-- (HubTests.hub_road_clearance judges the whole hub against the chain's layout, offline as well)
	for _, name in
		{
			"WorldGate",
			"OutlineTrack",
			"PortalTerrace",
			"BossTerrace",
			"AltarCourt",
			"GamepassPedestals",
			"Leaderboards",
			"ItemsStall",
			"QuestsBoard",
			"TeamAltar",
		}
	do
		local root = area:FindFirstChild(name)
		check(checks, "spawn_l5_" .. name .. "_present", root and 1 or 0, 1, root ~= nil)
		for _, d in root and root:GetDescendants() or {} do
			if d:IsA("BasePart") then
				table.insert(movedParts, d)
			end
		end
	end
	local _, movedGap = require(script.Parent.TrackChainTests).footprintOverlaps(
		movedParts,
		trackParts,
		spawnPartPoly,
		spawnPolySeparation,
		SPAWN_OVERLAP_TOL
	)
	check(
		checks,
		"spawn_l5_moved_pieces_track_gap",
		movedGap == math.huge and -1 or round(movedGap),
		SPAWN_L5_TRACK_GAP,
		#movedParts > 0 and #trackParts > 0 and movedGap >= SPAWN_L5_TRACK_GAP
	)
	-- spawn_bounds_no_track_overlap retired 2026-10-30: it tested the IVS constant rects (spec section 3, coordinates
	-- chosen by the world build); spawn_area_no_track_overlap above tests the live plaza parts.

	if not serviceOk then
		return result("spawn_area", checks, metrics)
	end

	-- Player flow (section 2) with a fake player
	local function call(fn, ...)
		local ok, r = pcall(fn, ...)
		if ok then
			return r
		end
		return nil
	end
	-- every runner model (Runner.isRunner: Owner attribute and a Torso; no DriverSeat since the car was scrapped)
	local function runnerModels()
		local list = {}
		for _, d in Workspace:GetDescendants() do
			if Runner.isRunner(d) then
				table.insert(list, d)
			end
		end
		return list
	end
	local baseline = {}
	for _, m in runnerModels() do
		baseline[m] = true
	end
	local function ourRunners()
		local list = {}
		for _, m in runnerModels() do
			if not baseline[m] then
				table.insert(list, m)
			end
		end
		return list
	end

	local player = Instance.new("Folder")
	player.Name = "ServerTestSpawnPlayer"
	player.Parent = Workspace
	local okSetup = pcall(function()
		Money.Setup(player)
		PlayerData.Setup(player)
		player:SetAttribute("DataLoaded", true) -- as a loaded real player: the StartPad refuses a save still loading (C-03)
	end)
	check(checks, "spawn_fake_player_setup", okSetup and 1 or 0, 1, okSetup)

	local runs = {}
	local origNewRun = RaceService.NewRun
	RaceService.NewRun = function(runner, raceRoute, p, options)
		local run = origNewRun(runner, raceRoute, p, options)
		if p == player and type(run) == "table" then
			table.insert(runs, run)
		end
		return run
	end
	local function activeRuns()
		local n = 0
		for _, r in runs do
			if r.Connection ~= nil then
				n += 1
			end
		end
		return n
	end

	local chars = {}
	local function newChar(offset)
		local model, humanoid, root, head, face = newFakeCharacter(CFrame.new(walkCF.Position + offset))
		model.Name = "ServerTestSpawnCharacter"
		table.insert(chars, model)
		return { Model = model, Humanoid = humanoid, Root = root, Head = head, Face = face }
	end
	local function racing()
		return call(RunnerService.IsAutoRacing, player) == true
	end
	local walkSpeed = StarterPlayer.CharacterWalkSpeed
	local jumpHeight = StarterPlayer.CharacterJumpHeight

	-- Waits until the avatar is really at rest before its height is sampled: Humanoid.FloorMaterial is not Air,
	-- the root's |vertical speed| < SPAWN_SETTLE_MAX_VY AND the root's Y has stayed within SPAWN_SETTLE_MAX_DY of
	-- the previous frame for SPAWN_SETTLE_FRAMES frames in a row spanning at least SPAWN_SETTLE_MIN_S seconds (any
	-- violation resets the streak), at most `timeout` seconds. A short grounded moment (top of the hip-height
	-- correction, a small bounce after respawn) is therefore not "landed". On timeout it returns anyway so a
	-- character that never settles still FAILS the height check. A frame also only counts as still when a ray
	-- straight down from the root (ignoring this character only) hits the SpawnArea itself (floor / SpawnLocation),
	-- so standing on a dead body or any other object is never "landed".
	-- Records <pre>_settle_s (seconds waited), <pre>_settle_landed (1 landed, 0 timed out) and
	-- <pre>_settle_on_floor (1 if the last sampled ray hit the SpawnArea) in the metrics.
	local SPAWN_SETTLE_MAX_VY = 1 -- studs/s
	local SPAWN_SETTLE_MAX_DY = 0.05 -- studs of root Y change allowed between consecutive frames
	local SPAWN_SETTLE_FRAMES = 10
	local SPAWN_SETTLE_MIN_S = 0.2 -- the stable streak must also last this long
	local SPAWN_SETTLE_TIMEOUT = 5 -- seconds
	local SPAWN_SETTLE_RAY = 12 -- studs: downward ray length from the root when checking what it stands on
	local function standsOnSpawnArea(c)
		if area == nil or c.Root.Parent == nil then
			return false
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { c.Model }
		local hit = Workspace:Raycast(c.Root.Position, Vector3.new(0, -SPAWN_SETTLE_RAY, 0), params)
		return hit ~= nil and hit.Instance:IsDescendantOf(area)
	end
	local function settleOnFloor(pre, c, timeout)
		local t0 = os.clock()
		local streak, streakT0, lastY = 0, nil, nil
		local landed = false
		local onFloor = false
		while os.clock() - t0 < timeout do
			local hum, root = c.Humanoid, c.Root
			local alive = hum.Parent ~= nil and root.Parent ~= nil
			local y = alive and root.Position.Y or nil
			onFloor = alive and standsOnSpawnArea(c)
			local still = alive
				and onFloor
				and hum.FloorMaterial ~= Enum.Material.Air
				and math.abs(root.AssemblyLinearVelocity.Y) < SPAWN_SETTLE_MAX_VY
				and lastY ~= nil
				and math.abs(y - lastY) < SPAWN_SETTLE_MAX_DY
			lastY = y
			if still then
				streak += 1
				streakT0 = streakT0 or os.clock()
			else
				streak, streakT0 = 0, nil
			end
			if streak >= SPAWN_SETTLE_FRAMES and os.clock() - streakT0 >= SPAWN_SETTLE_MIN_S then
				landed = true
				break
			end
			RunService.Heartbeat:Wait()
		end
		metrics[pre .. "_settle_s"] = math.floor((os.clock() - t0) * 1000 + 0.5) / 1000
		metrics[pre .. "_settle_landed"] = landed and 1 or 0
		metrics[pre .. "_settle_on_floor"] = onFloor and 1 or 0
	end
	-- A real Roblox respawn removes the old character before the new one is placed. The fake avatars are not
	-- managed by Players, so the scenario does it: a dead avatar left lying on the walk spawn would be under the
	-- next one, which lands on the body and bounces (respawn_*_standing_height sampled mid-bounce).
	local function removeDeadChar(c)
		if c and c.Model then
			c.Model:Destroy()
		end
	end

	-- On foot at the walk spawn, visible, able to walk and jump, not racing, no runner, no run.
	-- `settleTimeout` bounds the landing wait before sampling (default SPAWN_SETTLE_TIMEOUT).
	local function checkOnFoot(pre, c, settleTimeout)
		settleOnFloor(pre, c, settleTimeout or SPAWN_SETTLE_TIMEOUT)
		local notRacing = not racing() and player:GetAttribute("AutoRacing") == false
		check(checks, pre .. "_not_racing", notRacing and 1 or 0, 1, notRacing)
		local noRunner = call(RunnerService.GetRunner, player) == nil
			and call(RunnerService.GetRun, player) == nil
			and #ourRunners() == 0
			and activeRuns() == 0
		check(checks, pre .. "_no_runner", #ourRunners(), 0, noRunner)
		local d = hdist(c.Root.Position, walkCF.Position)
		check(checks, pre .. "_at_walk_spawn", d, SPAWN_AT_SPAWN, d <= SPAWN_AT_SPAWN)
		-- the walk spawn is on the plaza, so an avatar sent there stands on the plaza
		local inArea = onPlaza(c.Root.Position)
		check(checks, pre .. "_inside_area", inArea and 1 or 0, 1, inArea)
		local h = c.Root.Position.Y - SPAWN_TERRACE_TOP
		check(
			checks,
			pre .. "_standing_height",
			h,
			SPAWN_WALK_ROOT_HEIGHT,
			h >= SPAWN_STAND_MIN and h <= SPAWN_STAND_MAX
		)
		local visible = c.Head.Transparency == 0 and c.Face.Transparency == 0
		check(checks, pre .. "_visible", visible and 1 or 0, 1, visible)
		local unseated = c.Humanoid.SeatPart == nil and c.Humanoid.Sit == false
		check(checks, pre .. "_unseated", unseated and 1 or 0, 1, unseated)
		local walks = c.Humanoid.WalkSpeed == walkSpeed
			and walkSpeed > 0
			and math.abs(c.Humanoid.JumpHeight - jumpHeight) <= 1e-3
		check(checks, pre .. "_walks_and_jumps", c.Humanoid.WalkSpeed, walkSpeed, walks)
		local ub = player:GetAttribute("Unbanked")
		check(checks, pre .. "_unbanked_zero", type(ub) == "number" and ub or 0, 0, ub == nil) -- no run bank
		-- SPAWN_AND_ROLLS_SPEC section 2: "Start is an event": on foot the event is "Off"
		local ev = player:GetAttribute("RaceEvent")
		check(checks, pre .. "_race_event_off", ev == "Off" and 1 or 0, 1, ev == "Off")
	end
	-- Racing on a fresh runner (not `oldRunner`), Humanoid kept, one runner, one active run
	local function checkRacing(pre, c, oldRunner)
		local stateOk = racing() and player:GetAttribute("AutoRacing") == true
		check(checks, pre .. "_racing", stateOk and 1 or 0, 1, stateOk)
		local runner = call(RunnerService.GetRunner, player)
		local runners = ourRunners()
		local runnerOk = runner ~= nil
			and runner.Parent ~= nil
			and runner ~= oldRunner
			and #runners == 1
			and runners[1] == runner
		check(checks, pre .. "_one_runner", #runners, 1, runnerOk)
		local auto = runner ~= nil and runner:GetAttribute("AutoRace") == true
		check(checks, pre .. "_runner_auto_race", auto and 1 or 0, 1, auto)
		-- no seat any more: the hidden avatar keeps its Humanoid for camera and respawn (spec section 2)
		local seated = runner ~= nil and Runner.humanoidKept(c.Model, c.Humanoid, runner)
		check(checks, pre .. "_humanoid_kept", seated and 1 or 0, 1, seated)
		local run = call(RunnerService.GetRun, player)
		local runOk = type(run) == "table" and run.Connection ~= nil and run.Runner == runner and activeRuns() == 1
		check(checks, pre .. "_one_active_run", activeRuns(), 1, runOk)
		-- "Start is an event": racing means the Humanoid kept, the rig anchored on the rail and RaceEvent "Racing"
		local ev = player:GetAttribute("RaceEvent")
		check(checks, pre .. "_race_event_racing", ev == "Racing" and 1 or 0, 1, ev == "Racing")
		-- the runner is anchored and moved by RaceService (spec section 2)
		local anchored = Runner.anchored(runner)
		check(checks, pre .. "_rig_anchored", anchored and 1 or 0, 1, anchored)
		local looseParts = Runner.oneAssemblyBad(runner)
		check(checks, pre .. "_rig_one_assembly", looseParts, 0, looseParts == 0)
		return runner, run
	end
	local function touch(part)
		local ok = pcall(RunnerService.PadTouched, player, part)
		frames(0.6) -- spawnRunner seats the avatar within ~0.5 s
		return ok
	end
	local function unchangedRacing(runner, run)
		return racing()
			and call(RunnerService.GetRunner, player) == runner
			and runner ~= nil
			and runner.Parent ~= nil
			and call(RunnerService.GetRun, player) == run
			and #ourRunners() == 1
			and activeRuns() == 1
	end
	local function stillOnFoot()
		return not racing()
			and player:GetAttribute("AutoRacing") == false
			and call(RunnerService.GetRunner, player) == nil
			and #ourRunners() == 0
			and activeRuns() == 0
	end

	local function body()
		-- 1. Join: on foot at the walk spawn, no runner (the character spawned somewhere else first)
		local c1 = newChar(Vector3.new(20, 2, 20))
		local okJoin = pcall(RunnerService.OnCharacter, player, c1.Model)
		check(checks, "join_no_error", okJoin and 1 or 0, 1, okJoin)
		frames(0.5)
		checkOnFoot("join", c1)
		frames(1)
		check(checks, "join_stays_on_foot", stillOnFoot() and 1 or 0, 1, stillOnFoot())

		-- 2. A pad touch by the living, visible, non-racing avatar starts auto racing
		local okT = touch(c1.Model:FindFirstChild("Left Leg"))
		check(checks, "pad_touch_no_error", okT and 1 or 0, 1, okT)
		local runner1, run1 = checkRacing("pad_start", c1, nil)

		-- 3. Touching again while racing (avatar part or the runner itself) changes nothing
		touch(c1.Model:FindFirstChild("Right Leg"))
		touch(runner1 and runner1.PrimaryPart or nil)
		local same = unchangedRacing(runner1, run1)
		check(checks, "pad_touch_while_racing_ignored", same and 1 or 0, 1, same)

		-- 4. Stop: avatar at the walk spawn in the area, visible and walking; no Unbanked attribute (no run bank)
		local tStop0 = os.clock()
		local okS, rS = pcall(RunnerService.SetAutoRace, player, false)
		local tStop1 = os.clock()
		check(checks, "stop_returns_false", okS and rS == false and 1 or 0, 1, okS and rS == false)
		RunService.Heartbeat:Wait()
		-- Short landing wait here: section 5 times START_COOLDOWN from tStop0, so the wait must stay well inside it
		-- (refuses_at_once samples at wait + 0.6 s, which must stay under the 2 s cooldown)
		checkOnFoot("stop", c1, 0.8)
		local ubStop = player:GetAttribute("Unbanked")
		check(checks, "stop_unbanked_attribute_zero", num(ubStop), 0, ubStop == nil)

		-- 5. START_COOLDOWN after a stop: a touch right away and one just before the end do nothing...
		touch(c1.Model:FindFirstChild("Left Leg"))
		check(checks, "pad_cooldown_refuses_at_once", stillOnFoot() and 1 or 0, 1, stillOnFoot())
		local lateAt = tStop0 + SPAWN_START_COOLDOWN - 0.5
		while os.clock() < lateAt do
			RunService.Heartbeat:Wait()
		end
		local okLate = pcall(RunnerService.PadTouched, player, c1.Model:FindFirstChild("Left Leg"))
		RunService.Heartbeat:Wait()
		local refusedLate = okLate and stillOnFoot()
		check(checks, "pad_cooldown_refuses_before_end", refusedLate and 1 or 0, 1, refusedLate)
		frames(0.6)
		check(checks, "pad_cooldown_still_on_foot", stillOnFoot() and 1 or 0, 1, stillOnFoot())
		-- ...and once it is over a touch starts again
		while os.clock() < tStop1 + SPAWN_START_COOLDOWN + 0.25 do
			RunService.Heartbeat:Wait()
		end
		touch(c1.Model:FindFirstChild("Left Leg"))
		local runner2 = checkRacing("pad_after_cooldown", c1, runner1)

		-- 6. Not the avatar: a loose part, a runner part and nil do nothing (after a stop and a full cooldown)
		pcall(RunnerService.SetAutoRace, player, false)
		local tStop2 = os.clock()
		while os.clock() < tStop2 + SPAWN_START_COOLDOWN + 0.25 do
			RunService.Heartbeat:Wait()
		end
		local loose = Instance.new("Part")
		loose.Name = "ServerTestSpawnLoosePart"
		loose.Anchored = true
		loose.CFrame = pad and pad.CFrame + Vector3.new(0, 2, 0) or walkCF
		loose.Parent = Workspace
		local strayRunner = Runner.new()
		strayRunner.Name = "ServerTestSpawnStrayRunner"
		strayRunner:PivotTo(CFrame.new(walkCF.Position + Vector3.new(0, 50, 0)))
		for _, d in strayRunner:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		strayRunner.Parent = Workspace
		baseline[strayRunner] = true
		local okL = pcall(RunnerService.PadTouched, player, loose)
		local okC = pcall(RunnerService.PadTouched, player, strayRunner.PrimaryPart)
		local okN = pcall(RunnerService.PadTouched, player, nil)
		frames(0.6)
		loose:Destroy()
		strayRunner:Destroy()
		check(checks, "pad_foreign_parts_ignored", stillOnFoot() and 1 or 0, 1, okL and okC and okN and stillOnFoot())
		check(
			checks,
			"pad_old_runner_gone",
			runner2 ~= nil and runner2.Parent == nil and 1 or 0,
			1,
			runner2 ~= nil and runner2.Parent == nil
		)

		-- 7. A dead avatar's touch does nothing; the respawn is on foot at the walk spawn
		c1.Humanoid.Health = 0
		frames(0.3)
		touch(c1.Model:FindFirstChild("Left Leg"))
		check(checks, "pad_dead_avatar_ignored", stillOnFoot() and 1 or 0, 1, stillOnFoot())
		removeDeadChar(c1)
		local c2 = newChar(Vector3.new(-15, 2, 25))
		local okR = pcall(RunnerService.OnCharacter, player, c2.Model)
		check(checks, "respawn_on_foot_no_error", okR and 1 or 0, 1, okR)
		frames(0.5)
		checkOnFoot("respawn_on_foot", c2)

		-- 8. Death while racing: the runner goes with the avatar, and the respawn is on foot, not racing
		touch(c2.Model:FindFirstChild("Left Leg"))
		local runner3 = checkRacing("pre_death", c2, runner2)
		c2.Humanoid.Health = 0
		frames(0.5)
		local gone = call(RunnerService.GetRunner, player) == nil
			and #ourRunners() == 0
			and activeRuns() == 0
			and (runner3 == nil or runner3.Parent == nil)
		check(checks, "death_runner_removed", gone and 1 or 0, 1, gone)
		removeDeadChar(c2)
		local c3 = newChar(Vector3.new(25, 2, -15))
		local okR2 = pcall(RunnerService.OnCharacter, player, c3.Model)
		check(checks, "respawn_after_race_no_error", okR2 and 1 or 0, 1, okR2)
		frames(0.5)
		checkOnFoot("respawn_after_race", c3)
		frames(1)
		check(checks, "respawn_after_race_stays_on_foot", stillOnFoot() and 1 or 0, 1, stillOnFoot())
	end

	-- Isolation: every fake avatar here is created up to ~30 studs from the walk spawn and then sent to it, so the
	-- real Studio player is kept off that whole patch (radius 40)
	-- The real avatar at join (Studio 2026-11-30, World 1 first join on c14bf83a: inside Terrace1 at y ~1, stuck in GettingUp;
	-- the fake characters above never meet the engine's own spawn). Section 4: a player joins on foot at the walk spawn on the
	-- terrace's top step. Each real player on foot within SPAWN_JOIN_NEAR of the spawn ends standing within SPAWN_JOIN_SETTLE
	-- seconds: feet on the terrace top (root at SPAWN_TERRACE_TOP + WALK_ROOT_HEIGHT within the standing band), no colliding
	-- plaza part in the box round its root, and its Humanoid not GettingUp, FallingDown, Ragdoll or Physics. Studio only (a
	-- server with a player); no player, no check.
	local SPAWN_JOIN_NEAR, SPAWN_JOIN_SETTLE = 30, 5
	local BAD_STATES = {
		[Enum.HumanoidStateType.GettingUp] = true,
		[Enum.HumanoidStateType.FallingDown] = true,
		[Enum.HumanoidStateType.Ragdoll] = true,
		[Enum.HumanoidStateType.Physics] = true,
	}
	for _, p in game:GetService("Players"):GetPlayers() do
		local character = p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if
			not (root and hum)
			or p:GetAttribute("AutoRacing") == true
			or hdist(root.Position, walkCF.Position) > SPAWN_JOIN_NEAR
		then
			continue
		end
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { area }
		local t0, why = os.clock(), "never sampled"
		local standing = false
		while os.clock() - t0 <= SPAWN_JOIN_SETTLE do
			local h = root.Position.Y - SPAWN_TERRACE_TOP
			local inside = {}
			for _, hit in Workspace:GetPartBoundsInBox(root.CFrame, Vector3.new(2, 2, 1), params) do
				if hit.CanCollide then
					table.insert(inside, hit.Name)
				end
			end
			local state = hum:GetState()
			standing = h >= SPAWN_STAND_MIN and h <= SPAWN_STAND_MAX and #inside == 0 and not BAD_STATES[state]
			if standing then
				break
			end
			why = ("root %.2f over the terrace top, %s, inside %s"):format(h, state.Name, table.concat(inside, " "))
			RunService.Heartbeat:Wait()
		end
		check(checks, "join_real_avatar_standing_" .. p.Name, standing and 1 or 0, 1, standing)
		if not standing then
			metrics["join_real_avatar_" .. p.Name] = why
		end
	end
	local releaseSpawn = clearSpawnOfRealPlayers(walkCF.Position, 40)
	local ok, err = pcall(body)
	check(checks, "spawn_area_no_error", ok and 1 or 0, 1, ok)
	if not ok then
		metrics.error = tostring(err)
	end
	RaceService.NewRun = origNewRun
	pcall(RunnerService.SetAutoRace, player, false)
	for _, r in runs do
		pcall(function()
			r:Destroy()
		end)
	end
	for _, m in ourRunners() do
		m:Destroy()
	end
	for _, m in chars do
		m:Destroy()
	end
	player:Destroy()
	releaseSpawn()
	return result("spawn_area", checks, metrics)
end

-- Current/last-track payout (contract: docs/SPAWN_AND_ROLLS_SPEC.md, section 3).
-- NPC mode pays floor(MoneyService.Quote(player, pad) x CheckpointConfig.Bonus) into Money at each won finish (owner
-- 2026-11-10). There is no bank: no run:CashOut, no Unbanked attribute, and Destroy pays nothing more. Non-NPC runs
-- still pay pads directly in `race`.
local BANK_ORIGIN = Vector3.new(0, 0, 40000)
local BANK_ATTR_WAIT = 0.2 -- s after a Result before the mirrored attribute is read

local function call0(fn, ...)
	local ok, v = pcall(fn, ...)
	if ok then
		return v
	end
	return nil
end

function Scenarios.bank()
	local checks = {}
	local metrics = {}
	local RaceConfig = sharedModule("RaceConfig")
	local GachaService = serverModule("GachaService")
	local api = {
		RaceService = serverModule("RaceService"),
		Money = serverModule("MoneyService"),
		PlayerData = serverModule("PlayerData"),
	}
	local apiOk = RaceConfig ~= nil
		and GachaService ~= nil
		and api.RaceService ~= nil
		and api.Money ~= nil
		and api.PlayerData ~= nil
		and type(api.Money.Quote) == "function"
		and type(api.Money.Award) == "function"
		and type(api.Money.Setup) == "function"
		and type(api.RaceService.BuildRoute) == "function"
		and type(api.RaceService.NewRun) == "function"
		and type(GachaService.MoneyMulti) == "function"
		and type(TrackBuilder.CashFor) == "function"
	check(checks, "bank_api_exists", apiOk and 1 or 0, 1, apiOk)
	local specs = type(TrackRegistry.Chain) == "function" and TrackRegistry.Chain() or {}
	check(checks, "bank_chain_has_two_tracks", #specs, 2, #specs >= 2)
	if not apiOk or #specs < 2 then
		return result("bank", checks, metrics)
	end

	local models, cleanup = {}, {}
	local racer = nil
	local okBody, err = pcall(function()
		local entries
		entries, models = buildNpcChain(BANK_ORIGIN, "ServerTestBankTrack", specs)
		local pad1 = entries[1].Model:FindFirstChild("WinPad", true)
		local n1, n2 = specs[1].Number, specs[2].Number
		local C1, C2 = TrackBuilder.CashFor(n1), TrackBuilder.CashFor(n2)
		-- audit 2026-11-29 T-03: the pads' Cash as the doc's literals (PAYOUT.CASH / PAYOUT.W2_CASH), not CashFor
		local literalCash = sharedModule("WorldConfig").Id == 2 and PAYOUT.W2_CASH or PAYOUT.CASH
		check(checks, "bank_cash_literal_1", C1, literalCash[n1] or -1, C1 == literalCash[n1])
		check(checks, "bank_cash_literal_2", C2, literalCash[n2] or -1, C2 == literalCash[n2])

		-- MoneyService.Quote: floor(Cash * MoneyMulti), no cooldown, pays nothing
		local pq = newTestPlayer(cleanup, "ServerTestBankQuote")
		api.Money.Setup(pq)
		GachaService.Setup(pq)
		local q1 = call0(api.Money.Quote, pq, pad1)
		local q2 = call0(api.Money.Quote, pq, pad1)
		check(checks, "quote_is_pad_cash", num(q1), C1, q1 == C1)
		local noCooldown = q2 == q1 and pq.leaderstats.Money.Value == 0
		check(checks, "quote_no_cooldown_pays_nothing", pq.leaderstats.Money.Value, 0, noCooldown)
		local plain = Instance.new("Part")
		plain.Name = "ServerTestBankNotAPad"
		plain:SetAttribute("Cash", 500)
		table.insert(cleanup, plain)
		local qBad = call0(api.Money.Quote, pq, plain)
		check(checks, "quote_untagged_part_zero", num(qBad), 0, qBad == 0)
		local pm = newTestPlayer(cleanup, "ServerTestBankQuoteMulti")
		api.Money.Setup(pm)
		GachaService.Setup(pm)
		for _, c in GACHA_SEED do
			GachaService.Grant(pm, c.Id)
		end
		GachaService.Allocate(pm, "Money")
		GachaService.Allocate(pm, "Money")
		local multi = GachaService.MoneyMulti(pm)
		local qm = call0(api.Money.Quote, pm, pad1)
		local wantM = math.floor(C1 * multi)
		check(checks, "quote_uses_money_multi", num(qm), wantM, multi > 1 and qm == wantM)
		-- audit 2026-11-29 T-03: two Index points in Money give x1.2. NOT in the design doc or a spec: GachaConfig.PER_POINT.Money
		-- = 0.1 is pinned here as a literal (gap for the owner: the Money stat point's size is undocumented).
		check(checks, "money_multi_two_points_literal", multi, 1.2, math.abs(multi - 1.2) < 1e-9)
		local wantLiteral = literalCash[n1] and math.floor(literalCash[n1] * 1.2) or -1
		check(checks, "quote_money_multi_literal", num(qm), wantLiteral, qm == wantLiteral)

		-- A winning NPC-mode run (fast player, slow NPCs) on both tracks
		local route = api.RaceService.BuildRoute(entries)
		local wps = route.Path.WorldWaypoints
		local totalLen = 0
		for i = 2, #wps do
			totalLen += (wps[i] - wps[i - 1]).Magnitude
		end
		local startCF = entries[1].Model.Start.CFrame + Vector3.new(0, Runner.LIFT, 0)
		local bankId = require(script.Parent.AcceptanceSupport).worldChar("ds_sister")
		local r = newNpcRacer(api, route, startCF, "Bank", bankId, { [n1] = NPC_SLOW, [n2] = NPC_SLOW }, nil)
		racer = r
		check(checks, "bank_run_started", r.ok and 1 or 0, 1, r.ok)
		if not r.ok then
			metrics.error = r.err
			return
		end
		local run, player, money = r.Run, r.Player, r.Money
		local function attr()
			return player:GetAttribute("Unbanked")
		end
		-- No run bank (owner 2026-11-10, design doc 3 steps 4-5): no pot, no attribute, no CashOut method
		check(checks, "bank_starts_empty", num(run.Unbanked), 0, run.Unbanked == nil)
		check(checks, "bank_attribute_starts_zero", num(attr()), 0, attr() == nil)
		local noCashOut = run.CashOut == nil
		check(checks, "bank_run_has_cash_out", noCashOut and 0 or 1, 0, noCashOut)
		local cap = totalLen / (0.5 * cruiseOfChar(bankId)) + 30
		local function driveUntil(track, seconds)
			return frames(seconds, function()
				if npcFind(r, "Result", track) then
					return "stop"
				end
			end)
		end

		-- Win Track 1: paid at its finish
		driveUntil(n1, cap)
		local res1 = npcFind(r, "Result", n1)
		local win1 = res1 ~= nil and res1.Event.Result == "Win"
		check(checks, "bank_win_track1", win1 and 1 or 0, 1, win1)
		if not win1 then
			return
		end
		-- a win pays floor(Quote(pad) x the checkpoint bonus) (design doc 4.15, CheckpointConfig.Bonus of the tracks
		-- past the run's start track) into Money at its finish; Result.Banked is what this finish paid
		local Checkpoint = sharedModule("CheckpointConfig")
		local W1 = math.floor(C1 * Checkpoint.Bonus(0))
		local W2 = math.floor(C2 * Checkpoint.Bonus(1))
		-- audit 2026-11-29 T-03: CheckpointConfig.Bonus against the doc's literal (design doc 4.15, PAYOUT.BONUS)
		for k = 0, 22 do
			local got = Checkpoint.Bonus(k)
			check(checks, "bank_bonus_literal_" .. k, got, PAYOUT.BONUS[k], math.abs(got - PAYOUT.BONUS[k]) < 1e-9)
		end
		local literalPaid1 = literalCash[n1] and math.floor(literalCash[n1] * PAYOUT.BONUS[0]) or -1
		local literalPaid2 = literalCash[n2] and math.floor(literalCash[n2] * PAYOUT.BONUS[1]) or -1
		check(checks, "bank_paid_literal_1", W1, literalPaid1, W1 == literalPaid1)
		check(checks, "bank_paid_literal_2", W2, literalPaid2, W2 == literalPaid2)
		local e1 = res1.Event
		check(checks, "bank_result_banked_field", num(e1.Banked), W1, e1.Banked == W1)
		check(checks, "bank_result_unbanked_field", num(e1.Unbanked), 0, e1.Unbanked == nil)
		check(checks, "bank_result_bonus_field", num(e1.Bonus), Checkpoint.Bonus(0), e1.Bonus == Checkpoint.Bonus(0))
		check(checks, "bank_win_paid_at_finish", res1.Money, W1, res1.Money == W1)
		frames(BANK_ATTR_WAIT)
		check(checks, "bank_run_unbanked_after_win", num(run.Unbanked), 0, run.Unbanked == nil)
		check(checks, "bank_attribute_after_win", num(attr()), 0, attr() == nil)
		check(checks, "bank_money_paid_after_win", money.Value, W1, money.Value == W1)
		check(checks, "bank_banked_total_after_win", num(run.BankedTotal), 0, run.BankedTotal == nil)
		local paidOnce = run.Payouts == 1 and run.PaidTotal == W1
		check(checks, "bank_one_payout_at_finish", num(run.PaidTotal), W1, paidOnce)

		-- Win Track 2 (one track past the start: the bonus applies): paid at its finish on top of Track 1
		driveUntil(n2, cap)
		local res2 = npcFind(r, "Result", n2)
		local win2 = res2 ~= nil and res2.Event.Result == "Win"
		check(checks, "bank_win_track2", win2 and 1 or 0, 1, win2)
		if not win2 then
			return
		end
		local e2 = res2.Event
		check(checks, "bank_track2_banked", num(e2.Banked), W2, e2.Banked == W2)
		check(checks, "bank_track2_bonus", num(e2.Bonus), Checkpoint.Bonus(1), e2.Bonus == Checkpoint.Bonus(1))
		check(checks, "bank_track2_paid_at_finish", res2.Money, W1 + W2, res2.Money == W1 + W2)
		frames(BANK_ATTR_WAIT)
		check(checks, "bank_attribute_after_track2", num(attr()), 0, attr() == nil)
		local paid2 = run.Payouts == 2 and run.PaidTotal == W1 + W2
		check(checks, "bank_paid_total", num(run.PaidTotal), W1 + W2, paid2)

		-- Destroy (Stop, death and leaving all go through it) pays nothing more, once or twice
		local before = money.Value
		local payoutsBefore = run.Payouts
		local okD = pcall(function()
			run:Destroy()
		end)
		check(checks, "destroy_no_error", okD and 1 or 0, 1, okD)
		check(checks, "destroy_pays_nothing", money.Value - before, 0, money.Value == before)
		check(checks, "destroy_no_bank", num(run.Unbanked), 0, run.Unbanked == nil and attr() == nil)
		local counted = run.Payouts == payoutsBefore and run.PaidTotal == W1 + W2
		check(checks, "destroy_no_payout_counted", num(run.Payouts), payoutsBefore, counted)
		pcall(function()
			run:Destroy()
		end)
		check(checks, "destroy_twice_pays_nothing", money.Value, before, money.Value == before)
		check(checks, "bank_total_paid", money.Value, W1 + W2, money.Value == W1 + W2)
	end)
	if racer then
		if racer.Run then
			pcall(function()
				racer.Run:Destroy()
			end)
		end
		racer.Runner:Destroy()
		racer.Player:Destroy()
	end
	for _, m in models do
		m:Destroy()
	end
	for _, inst in cleanup do
		inst:Destroy()
	end
	check(checks, "bank_no_error", okBody and 1 or 0, 1, okBody)
	if not okBody then
		metrics.error = tostring(err)
	end
	return result("bank", checks, metrics)
end

-- Chat admin commands (contract: docs/ADMIN_COMMANDS_SPEC.md).
-- BRIEF (user, 2026-10-01): "chat admin commands so the owner can set stats while testing instead of using the
-- Studio command bar. Server-only; non-admins can never change anything."
-- Every stand-in is a Folder with a UserId attribute. AllowStudio is forced to false for the admin / non-admin
-- checks (admins are made by listing their UserId in AdminConfig.UserIds) and always restored, as are UserIds and
-- AdminService.RunOf. The "all" target is never used here: it would touch the real players of the play session.
local ADMIN_ORIGIN = Vector3.new(0, 0, -40000)
local ADMIN_UID = 914200001 -- listed in AdminConfig.UserIds for the duration of the test
local ADMIN_STRANGER_UID = 914200002 -- never listed: not an admin
-- /speed and /addspeed are gone with the Speed stat (design doc 4.13, owner 2026-11-01)
local ADMIN_COMMANDS = { "help", "money", "addmoney", "give", "narito", "equip", "roll", "wipe", "newplayer", "tp" }
local ADMIN_MAX_MONEY = 1e30 -- AdminService MAX_MONEY (owner 2026-10-27; was 1e15)
local ADMIN_TP_SETTLE = 1 -- s run on Track 1 before the jump (a race is in progress in NPC mode)
local ADMIN_TP_DRIVE = 4 -- s run after the jump
local ADMIN_TP_SLACK = 3 -- studs beyond RaceService.START_AHEAD the runner may be from the track's start waypoint
local ADMIN_LANE_TOLERANCE = 2 -- studs sideways from the lane path at the jump
local ADMIN_EVENT_WAIT = 1 -- s for the NPC Start event after the jump

local function adminSnap(p)
	local s = {}
	local ls = p:FindFirstChild("leaderstats")
	local money = ls and ls:FindFirstChild("Money")
	s.Money = money and money.Value or "none"
	local names = {}
	local data = p:FindFirstChild("GachaData")
	if data then
		for _, c in data:GetChildren() do
			table.insert(names, c.Name)
		end
	end
	table.sort(names)
	s.Characters = (data and "" or "nofolder:") .. table.concat(names, ",")
	for _, a in { "EquippedCharacter", "Rolls", "StatPoints" } do
		s[a] = tostring(p:GetAttribute(a))
	end
	for name, v in p:GetAttributes() do
		if string.sub(name, 1, 6) == "Alloc_" then
			s[name] = tostring(v)
		end
	end
	return s
end

-- true if both snapshots are identical, else false and the first differing key
local function adminSame(a, b)
	for k, v in a do
		if b[k] ~= v then
			return false, k
		end
	end
	for k, v in b do
		if a[k] ~= v then
			return false, k
		end
	end
	return true, nil
end

function Scenarios.admin()
	local checks = {}
	local metrics = {}
	local AdminService = serverModule("AdminService")
	local AdminConfig = serverModule("AdminConfig")
	local RaceService = serverModule("RaceService")
	local Money = serverModule("MoneyService")
	local PlayerData = serverModule("PlayerData")
	local CharacterCatalog, GachaConfig, GachaService = gachaModules()
	local apiOk = AdminService ~= nil
		and AdminConfig ~= nil
		and type(AdminService.IsAdmin) == "function"
		and type(AdminService.Run) == "function"
		and type(AdminService.Parse) == "function"
		and type(AdminService.ParseNumber) == "function"
		and type(AdminService.Commands) == "table"
		and type(AdminService.Start) == "function"
		and type(AdminService.AllowStudio) == "boolean"
		and type(AdminService.RunOf) == "function"
		and type(AdminConfig.UserIds) == "table"
		and type(AdminConfig.MAX_ROLLS) == "number"
	check(checks, "admin_api_exists", apiOk and 1 or 0, 1, apiOk)
	local depsOk = RaceService ~= nil
		and Money ~= nil
		and PlayerData ~= nil
		and CharacterCatalog ~= nil
		and GachaConfig ~= nil
		and GachaService ~= nil
		and type(RaceService.BuildRoute) == "function"
		and type(RaceService.NewRun) == "function"
		and type(GachaService.Setup) == "function"
		and type(GachaService.Allocate) == "function"
		and type(GachaConfig.EarnedPoints) == "function"
		and type(CharacterCatalog.Rollable) == "function"
	check(checks, "admin_dependencies_exist", depsOk and 1 or 0, 1, depsOk)
	if not (apiOk and depsOk) then
		return result("admin", checks, metrics)
	end

	-- AdminConfig values from the spec
	check(checks, "admin_max_rolls", AdminConfig.MAX_ROLLS, 100, AdminConfig.MAX_ROLLS == 100)
	local gmr = AdminConfig.GROUP_MIN_RANK
	check(checks, "admin_group_min_rank", type(gmr) == "number" and gmr or -1, 255, gmr == 255)
	local ais = AdminConfig.ALLOW_IN_STUDIO
	check(
		checks,
		"admin_allow_studio_default",
		AdminService.AllowStudio == ais and 1 or 0,
		1,
		type(ais) == "boolean" and AdminService.AllowStudio == ais
	)
	local cmdsOk, missingCmd = true, nil
	for _, name in ADMIN_COMMANDS do
		local c = AdminService.Commands[name]
		if type(c) ~= "table" or type(c.Usage) ~= "string" or c.Usage == "" or type(c.Help) ~= "string" then
			cmdsOk, missingCmd = false, name
		end
	end
	check(checks, "admin_commands_table", cmdsOk and 1 or 0, 1, cmdsOk)
	local speedCmdsGone = AdminService.Commands.speed == nil and AdminService.Commands.addspeed == nil
	check(checks, "admin_speed_commands_removed", speedCmdsGone and 1 or 0, 1, speedCmdsGone) -- design doc 4.13
	if missingCmd then
		metrics.missingCommand = missingCmd
	end

	-- Start() wiring (Main calls it in the play session the harness runs in)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local msgRemote = remotes and remotes:WaitForChild("AdminMessage", 5)
	local remoteOk = msgRemote ~= nil and msgRemote:IsA("RemoteEvent")
	check(checks, "admin_message_remote", remoteOk and 1 or 0, 1, remoteOk)
	local TextChatService = game:GetService("TextChatService")
	if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
		local folder = TextChatService:FindFirstChild("AdminCommands")
		local chatOk = folder ~= nil
		if chatOk then
			for _, name in ADMIN_COMMANDS do
				local found = false
				for _, c in folder:GetChildren() do
					if
						c:IsA("TextChatCommand")
						and c.PrimaryAlias == "/" .. name
						and c.AutocompleteVisible == false
					then
						found = true
					end
				end
				chatOk = chatOk and found
			end
		end
		check(checks, "admin_text_chat_commands", chatOk and 1 or 0, 1, chatOk)
	end

	-- ParseNumber
	local numCases = {
		{ "1500", 1500 },
		{ "1,500", 1500 },
		{ "1.5k", 1500 },
		{ "1.5K", 1500 },
		{ "2m", 2e6 },
		{ "2M", 2e6 },
		{ "3b", 3e9 },
		{ "3B", 3e9 },
		{ "1t", 1e12 },
		{ "1T", 1e12 },
		{ "1e6", 1e6 },
		{ "0", 0 },
		{ "12.5", 12.5 },
		{ "-5", -5 },
	}
	local numBad = 0
	for _, c in numCases do
		local ok, v = pcall(AdminService.ParseNumber, c[1])
		if not ok or not nearly(v, c[2]) then
			numBad += 1
			metrics["parseNumber_" .. c[1]] = ok and tostring(v) or "error"
		end
	end
	check(checks, "admin_parse_number_formats", numBad, 0, numBad == 0)
	local junk = { "", " ", "abc", "nan", "NaN", "inf", "-inf", "1e999", "k", "1kk", "1.2.3", "1x", "$5", "--5" }
	local junkBad = 0
	for _, s in junk do
		local ok, v = pcall(AdminService.ParseNumber, s)
		if not ok or v ~= nil then
			junkBad += 1
			metrics["parseNumberJunk_" .. s] = ok and tostring(v) or "error"
		end
	end
	local okNil, vNil = pcall(AdminService.ParseNumber, nil)
	if not okNil or vNil ~= nil then
		junkBad += 1
	end
	check(checks, "admin_parse_number_junk_nil", junkBad, 0, junkBad == 0)

	-- Parse
	local okP, pName, pArgs = pcall(AdminService.Parse, "/Money 5 me")
	local parseOk = okP
		and pName == "money"
		and type(pArgs) == "table"
		and #pArgs == 2
		and pArgs[1] == "5"
		and pArgs[2] == "me"
	check(checks, "admin_parse_command", parseOk and 1 or 0, 1, parseOk)
	local okS, sName, sArgs = pcall(AdminService.Parse, "/money   5   me")
	local spacesOk = okS and sName == "money" and type(sArgs) == "table" and #sArgs == 2 and sArgs[2] == "me"
	check(checks, "admin_parse_extra_spaces", spacesOk and 1 or 0, 1, spacesOk)
	local okH, hName, hArgs = pcall(AdminService.Parse, "/help")
	local helpOk = okH and hName == "help" and type(hArgs) == "table" and #hArgs == 0
	check(checks, "admin_parse_no_args", helpOk and 1 or 0, 1, helpOk)
	local notCmd = 0
	for _, text in { "hello", "money 5", "", 5 } do
		local ok, n = pcall(AdminService.Parse, text)
		if not ok or n ~= nil then
			notCmd += 1
		end
	end
	local okPn, nPn = pcall(AdminService.Parse, nil)
	if not okPn or nPn ~= nil then
		notCmd += 1
	end
	check(checks, "admin_parse_non_command_nil", notCmd, 0, notCmd == 0)

	local cleanup = {}
	local runs = {}
	local models = {}
	local savedAllow = AdminService.AllowStudio
	local savedRunOf = AdminService.RunOf
	local addedUid = false
	local errors, badReturns = 0, 0

	-- Calls AdminService.Run; never lets it error out of the test. Returns ok (true only for a boolean true), message.
	local function admin(sender, text)
		local okCall, ok, msg = pcall(AdminService.Run, sender, text)
		if not okCall then
			errors += 1
			metrics["error_" .. tostring(text):sub(1, 40)] = tostring(ok)
			return false, nil
		end
		if type(ok) ~= "boolean" or type(msg) ~= "string" then
			badReturns += 1
		end
		return ok == true, msg
	end

	local okBody, err = pcall(function()
		AdminService.AllowStudio = false
		if table.find(AdminConfig.UserIds, ADMIN_UID) == nil then
			table.insert(AdminConfig.UserIds, ADMIN_UID)
			addedUid = true
		end

		local function standIn(name, uid)
			local p = newTestPlayer(cleanup, name)
			if uid then
				p:SetAttribute("UserId", uid)
			end
			Money.Setup(p)
			PlayerData.Setup(p)
			GachaService.Setup(p)
			return p
		end

		-- IsAdmin
		local function isAdmin(p)
			local ok, v = pcall(AdminService.IsAdmin, p)
			return ok and v == true, ok and type(v) == "boolean"
		end
		local stranger = standIn("ServerTestAdminStranger", ADMIN_STRANGER_UID)
		local listed = standIn("ServerTestAdminSender", ADMIN_UID)
		local noUid = standIn("ServerTestAdminNoUid", nil)
		local sA, sBool = isAdmin(stranger)
		check(checks, "admin_unknown_user_not_admin", sA and 1 or 0, 0, sBool and not sA)
		local nA = isAdmin(noUid)
		check(checks, "admin_no_userid_not_admin_outside_studio_rule", nA and 1 or 0, 0, not nA)
		local lA = isAdmin(listed)
		check(checks, "admin_listed_user_is_admin", lA and 1 or 0, 1, lA)
		local okNilA, nilA = pcall(AdminService.IsAdmin, nil)
		check(checks, "admin_nil_not_admin", (okNilA and nilA == false) and 1 or 0, 1, okNilA and nilA == false)
		local gone = Instance.new("Folder")
		gone.Name = "ServerTestAdminGone"
		gone:SetAttribute("UserId", ADMIN_UID)
		gone.Parent = Workspace
		gone:Destroy()
		local gA = isAdmin(gone)
		check(checks, "admin_destroyed_not_admin", gA and 1 or 0, 0, not gA)
		AdminService.AllowStudio = true
		local studioA = isAdmin(stranger)
		local wantStudio = RunService:IsStudio()
		check(checks, "admin_allow_studio_rule", studioA and 1 or 0, wantStudio and 1 or 0, studioA == wantStudio)
		AdminService.AllowStudio = false
		-- removing the UserId removes the rights
		local uidAt = table.find(AdminConfig.UserIds, ADMIN_UID)
		if uidAt and addedUid then
			table.remove(AdminConfig.UserIds, uidAt)
			local unlisted = isAdmin(listed)
			check(checks, "admin_unlisted_user_not_admin", unlisted and 1 or 0, 0, not unlisted)
			table.insert(AdminConfig.UserIds, ADMIN_UID)
		end
		local okDef, defRun = pcall(AdminService.RunOf, listed)
		check(checks, "admin_run_of_stand_in_nil", (okDef and defRun == nil) and 1 or 0, 1, okDef and defRun == nil)

		-- Non-admin: every command fails and nothing changes
		local rollable = CharacterCatalog.Rollable()
		local ids = {}
		for _, c in rollable do
			table.insert(ids, c.Id)
		end
		table.sort(ids)
		local idA, idB = ids[1], ids[2]
		GachaService.Grant(stranger, idA)
		stranger.leaderstats.Money.Value = 777
		local nonAdminCmds = {
			"/help",
			"/money 5",
			"/money 5 me",
			"/addmoney 5",
			"/addmoney -100",
			"/give " .. tostring(idB),
			"/give all",
			"/equip " .. tostring(idA),
			"/roll 1",
			"/roll 5",
			"/wipe",
			"/wipe me",
			"/narito",
			"/newplayer",
			"/tp 2",
		}
		local before = adminSnap(stranger)
		local acceptedN, changedKey = 0, nil
		for _, text in nonAdminCmds do
			local ok = admin(stranger, text)
			if ok then
				acceptedN += 1
				metrics["nonAdminAccepted_" .. text] = true
			end
			local same, key = adminSame(before, adminSnap(stranger))
			if not same and changedKey == nil then
				changedKey = text .. " -> " .. tostring(key)
			end
		end
		check(checks, "admin_non_admin_all_false", acceptedN, 0, acceptedN == 0)
		check(checks, "admin_non_admin_changes_nothing", changedKey and 1 or 0, 0, changedKey == nil)
		if changedKey then
			metrics.nonAdminChanged = changedKey
		end

		-- Admin: every command
		local p = listed
		local ls = p.leaderstats
		local function rejected(name, text)
			local b = adminSnap(p)
			local ok = admin(p, text)
			local same, key = adminSame(b, adminSnap(p))
			check(checks, name, ok and 1 or 0, 0, not ok and same)
			if not same then
				metrics[name .. "_changed"] = key
			end
		end
		local function accepted(name, text, value, limit, cond)
			local ok = admin(p, text)
			check(checks, name, value(), limit, ok and cond())
		end

		accepted(
			"admin_money_set",
			"/money 1500",
			function()
				return ls.Money.Value
			end,
			1500,
			function()
				return ls.Money.Value == 1500
			end
		)
		accepted(
			"admin_money_suffix",
			"/money 2.5k",
			function()
				return ls.Money.Value
			end,
			2500,
			function()
				return ls.Money.Value == 2500
			end
		)
		accepted(
			"admin_money_commas_me",
			"/money 1,234 me",
			function()
				return ls.Money.Value
			end,
			1234,
			function()
				return ls.Money.Value == 1234
			end
		)
		accepted(
			"admin_money_floor",
			"/money 12.9",
			function()
				return ls.Money.Value
			end,
			12,
			function()
				return ls.Money.Value == 12
			end
		)
		accepted(
			"admin_money_case_insensitive",
			"/MONEY 42",
			function()
				return ls.Money.Value
			end,
			42,
			function()
				return ls.Money.Value == 42
			end
		)
		accepted(
			"admin_money_zero",
			"/money 0",
			function()
				return ls.Money.Value
			end,
			0,
			function()
				return ls.Money.Value == 0
			end
		)
		ls.Money.Value = 321
		rejected("admin_money_negative_false", "/money -5")
		rejected("admin_money_junk_false", "/money abc")
		rejected("admin_money_nan_false", "/money nan")
		rejected("admin_money_missing_false", "/money")
		rejected("admin_money_unknown_target_false", "/money 5 zzqx_nobody_here")
		do
			local ok = admin(p, "/money 1e31")
			local v = ls.Money.Value
			local fine = v <= ADMIN_MAX_MONEY and ((ok and v == ADMIN_MAX_MONEY) or (not ok and v == 321))
			check(checks, "admin_money_cap", v, ADMIN_MAX_MONEY, fine)
		end

		ls.Money.Value = 100
		accepted(
			"admin_addmoney",
			"/addmoney 50",
			function()
				return ls.Money.Value
			end,
			150,
			function()
				return ls.Money.Value == 150
			end
		)
		accepted(
			"admin_addmoney_suffix",
			"/addmoney 1k me",
			function()
				return ls.Money.Value
			end,
			1150,
			function()
				return ls.Money.Value == 1150
			end
		)
		accepted(
			"admin_addmoney_negative_clamped",
			"/addmoney -100000",
			function()
				return ls.Money.Value
			end,
			0,
			function()
				return ls.Money.Value == 0
			end
		)
		ls.Money.Value = 55
		rejected("admin_addmoney_junk_false", "/addmoney 1kk")
		rejected("admin_addmoney_inf_false", "/addmoney inf")

		-- retired: /speed and /addspeed checks (no Speed stat, design doc 4.13, owner 2026-11-01)

		-- give / equip
		local function allocSum()
			local s = 0
			for _, stat in GachaConfig.STATS or {} do
				local v = p:GetAttribute("Alloc_" .. stat)
				s += type(v) == "number" and v or 0
			end
			return s
		end
		local function ownsId(id)
			local data = p:FindFirstChild("GachaData")
			return data ~= nil and data:FindFirstChild(id) ~= nil
		end
		local function ownedCount()
			local data = p:FindFirstChild("GachaData")
			return data and #data:GetChildren() or 0
		end
		local function pointsOk()
			return p:GetAttribute("StatPoints") == GachaConfig.EarnedPoints(ownedCount()) - allocSum()
		end
		rejected("admin_equip_unowned_false", "/equip " .. tostring(idB))
		rejected("admin_equip_unknown_false", "/equip bogus_car_zzqx")
		accepted(
			"admin_give_character",
			"/give " .. tostring(idA),
			function()
				return ownedCount()
			end,
			1,
			function()
				return ownsId(idA) and ownedCount() == 1 and pointsOk()
			end
		)
		rejected("admin_give_starter_false", "/give starter")
		rejected("admin_give_unknown_false", "/give bogus_car_zzqx")
		rejected("admin_give_missing_false", "/give")
		rejected("admin_give_unknown_target_false", "/give " .. tostring(idB) .. " zzqx_nobody_here")
		accepted(
			"admin_equip_owned",
			"/equip " .. tostring(idA),
			function()
				return p:GetAttribute("EquippedCharacter") == idA and 1 or 0
			end,
			1,
			function()
				return p:GetAttribute("EquippedCharacter") == idA
			end
		)

		-- roll
		local function rolls()
			local v = p:GetAttribute("Rolls")
			return type(v) == "number" and v or -1
		end
		local r0 = rolls()
		accepted("admin_roll_5", "/roll 5", rolls, r0 + 5, function()
			return rolls() == r0 + 5
		end)
		accepted("admin_roll_default_1", "/roll", rolls, r0 + 6, function()
			return rolls() == r0 + 6
		end)
		rejected("admin_roll_0_false", "/roll 0")
		rejected("admin_roll_above_max_false", "/roll " .. tostring(AdminConfig.MAX_ROLLS + 1))
		rejected("admin_roll_negative_false", "/roll -2")
		rejected("admin_roll_junk_false", "/roll lots")

		-- give all
		accepted("admin_give_all", "/give all", ownedCount, #ids, function()
			for _, id in ids do
				if not ownsId(id) then
					return false
				end
			end
			return ownedCount() == #ids and pointsOk()
		end)
		local allocated = GachaService.Allocate(p, (GachaConfig.STATS or {})[1])
		check(checks, "admin_give_all_points_spendable", allocated and 1 or 0, 1, allocated == true and pointsOk())

		-- wipe
		ls.Money.Value = 999
		accepted(
			"admin_wipe",
			"/wipe",
			function()
				return ls.Money.Value + ownedCount() + allocSum() + math.max(rolls(), 0)
			end,
			0,
			function()
				return ls.Money.Value == 0
					and ownedCount() == 0
					and allocSum() == 0
					and rolls() == 0
					and p:GetAttribute("EquippedCharacter") == CharacterCatalog.STARTER_ID
					and p:GetAttribute("StatPoints") == 0
			end
		)
		ls.Money.Value = 5
		rejected("admin_wipe_unknown_target_false", "/wipe zzqx_nobody_here")

		-- narito (the wipe above left nothing owned). /newplayer is never run here: the save scenario tests its reset.
		accepted("admin_narito", "/narito", ownedCount, 1, function()
			return ownedCount() == 1 and ownsId("leaf_hero")
		end)

		-- help / unknown / not a command
		local okHelp, helpMsg = admin(p, "/help")
		local listsAll = type(helpMsg) == "string"
		if listsAll then
			for _, name in ADMIN_COMMANDS do
				if not string.find(string.lower(helpMsg), "/" .. name, 1, true) then
					listsAll = false
				end
			end
		end
		check(checks, "admin_help_true", okHelp and 1 or 0, 1, okHelp)
		check(checks, "admin_help_lists_commands", listsAll and 1 or 0, 1, listsAll)
		-- /help lists exactly the ORDER list, which is also what Start registers as chat commands
		local unregistered = {}
		for name in AdminService.Commands do
			-- line start + trailing space so "/give" does not match "/givemoney"
			if type(helpMsg) ~= "string" or not string.find(helpMsg, "\n/" .. name .. " ", 1, true) then
				table.insert(unregistered, name)
			end
		end
		check(checks, "admin_every_command_registered", #unregistered, 0, #unregistered == 0)
		if #unregistered > 0 then
			metrics.unregisteredCommands = table.concat(unregistered, ",")
			warn("[SERVERTEST] admin commands missing from ORDER: " .. metrics.unregisteredCommands)
		end
		rejected("admin_unknown_command_false", "/fly 100")
		rejected("admin_not_a_command_false", "money 5")

		-- Run never errors and refuses garbage
		local garbage = {
			{ p, nil },
			{ p, 42 },
			{ p, "" },
			{ p, "/" },
			{ p, "/money" },
			{ p, string.rep("a", 10000) },
			{ p, "/" .. string.rep("a", 10000) },
			{ p, "/money 5 " .. string.rep("x", 5000) },
			{ nil, "/money 5" },
			{ gone, "/money 5" },
		}
		local garbageAccepted = 0
		local b = adminSnap(p)
		for _, g in garbage do
			if admin(g[1], g[2]) then
				garbageAccepted += 1
			end
		end
		local sameG = adminSame(b, adminSnap(p))
		check(checks, "admin_garbage_false", garbageAccepted, 0, garbageAccepted == 0 and sameG)

		-- /tp and run:JumpToTrack on a real run of the chain (with and without NPC)
		local specs = type(TrackRegistry.Chain) == "function" and TrackRegistry.Chain() or {}
		check(checks, "admin_chain_has_two_tracks", #specs, 2, #specs >= 2)
		if #specs < 2 then
			return
		end
		local entries
		entries, models = buildNpcChain(ADMIN_ORIGIN, "ServerTestAdminTrack", specs)
		local okRoute, route = pcall(RaceService.BuildRoute, entries)
		local routeOk = okRoute
			and type(route) == "table"
			and type(route.Path) == "table"
			and type(route.Path.WorldWaypoints) == "table"
			and type(route.Tracks) == "table"
			and #route.Tracks == 2
			and type(route.Tracks[2].StartIndex) == "number"
		check(checks, "admin_route_built", routeOk and 1 or 0, 1, routeOk)
		if not routeOk then
			return
		end
		local wps = route.Path.WorldWaypoints
		local n = #wps
		local t2 = route.Tracks[2]
		local s2, n1, n2 = t2.StartIndex, route.Tracks[1].Number, t2.Number
		local C2 = TrackBuilder.CashFor(n2)
		local startCF = entries[1].Model.Start.CFrame + Vector3.new(0, Runner.LIFT, 0)
		local strict = PhysicsTargets.lap.MinUpYStrict
		local maxDev = (PhysicsTargets.race or {}).MaxPathDeviation

		local function tpRun(npcMode)
			local pre = npcMode and "admin_tp_npc_" or "admin_tp_"
			local runner = Runner.new()
			runner.Name = "ServerTestAdminRunner"
			runner:PivotTo(startCF)
			runner.Parent = Workspace
			table.insert(cleanup, runner)
			local racer = standIn("ServerTestAdminRacer", ADMIN_UID)
			local outsider = standIn("ServerTestAdminOutsider", ADMIN_STRANGER_UID)
			local money = racer.leaderstats.Money
			local events, clock0 = {}, os.clock()
			local options = {
				Npc = npcMode,
				NpcSpeeds = { [n1] = NPC_SLOW, [n2] = NPC_SLOW },
				LoseScreenSeconds = NPC_LOSE_SCREEN,
				OnRaceEvent = function(ev)
					if type(ev) == "table" then
						table.insert(events, { Event = ev, T = os.clock() - clock0 })
					end
				end,
			}
			local okRun, run = pcall(RaceService.NewRun, runner, route, racer, options)
			local started = okRun and type(run) == "table"
			check(checks, pre .. "run_started", started and 1 or 0, 1, started)
			if not started then
				metrics[pre .. "error"] = tostring(run)
				return
			end
			table.insert(runs, run)
			local hasJump = type(run.JumpToTrack) == "function"
			check(checks, pre .. "run_has_jump_to_track", hasJump and 1 or 0, 1, hasJump)
			AdminService.RunOf = function(who)
				if who == racer or who == outsider then
					return run
				end
				return nil
			end
			local root = runner.PrimaryPart
			local driver = run.Driver
			frames(ADMIN_TP_SETTLE)
			if npcMode then
				local s1 = false
				for _, rec in events do
					s1 = s1 or (rec.Event.Type == "Start" and rec.Event.Track == n1)
				end
				check(checks, pre .. "track1_race_in_progress", s1 and 1 or 0, 1, s1)
			end

			-- Bad jumps and refused /tp: all in one frame (no yield), so the runner can not have moved
			local pos0, idx0, paid0, ev0, money0 = root.Position, driver.Index, run.PaidTotal, #events, money.Value
			local bank0 = run.PaidTotal
			local badJumps = 0
			if hasJump then
				for _, bad in { 0, -1, 99, n2 + 0.5, 0 / 0, math.huge, "x" } do
					local okC, res = pcall(run.JumpToTrack, run, bad)
					if not okC or res ~= false then
						badJumps += 1
					end
				end
				local okC, res = pcall(run.JumpToTrack, run, nil)
				if not okC or res ~= false then
					badJumps += 1
				end
			end
			check(checks, pre .. "jump_bad_number_false", badJumps, 0, hasJump and badJumps == 0)
			local tpAccepted = 0
			for _, text in { "/tp 99", "/tp 0", "/tp abc", "/tp", "/tp " .. n2 .. " zzqx_nobody_here" } do
				if admin(racer, text) then
					tpAccepted += 1
				end
			end
			check(checks, pre .. "tp_bad_args_false", tpAccepted, 0, tpAccepted == 0)
			local outsiderOk = admin(outsider, "/tp " .. n2)
			check(checks, pre .. "tp_non_admin_false", outsiderOk and 1 or 0, 0, not outsiderOk)
			local moved = (root.Position - pos0).Magnitude
			local unchanged = moved <= 0.01
				and driver.Index == idx0
				and run.PaidTotal == paid0
				and #events == ev0
				and money.Value == money0
			check(checks, pre .. "refused_jumps_move_nothing", moved, 0.01, unchanged)

			-- The jump
			local off0 = run.OffTrackSeconds or 0
			local results0 = type(run.Results) == "table" and #run.Results or 0
			local tJump = os.clock() - clock0
			local okTp = admin(racer, "/tp " .. n2)
			local idxNow = driver.Index
			check(checks, pre .. "command_true", okTp and 1 or 0, 1, okTp)
			check(checks, pre .. "driver_index_at_start", idxNow, s2, idxNow >= s2 and idxNow <= s2 + 3)
			RunService.Heartbeat:Wait()
			local cf = root.CFrame
			local d = hdist(cf.Position, wps[s2])
			local near = RaceService.START_AHEAD + ADMIN_TP_SLACK
			check(checks, pre .. "runner_at_track_start", d, near, d <= near)
			local dir = flatV(wps[s2 + 1] - wps[s2])
			local lat = dir.Magnitude > 1e-6 and flatV(cf.Position - wps[s2]):Dot(dir.Unit:Cross(Vector3.yAxis)) or 99
			check(
				checks,
				pre .. "runner_in_lane",
				math.abs(lat),
				ADMIN_LANE_TOLERANCE,
				math.abs(lat) <= ADMIN_LANE_TOLERANCE
			)
			check(checks, pre .. "runner_upright", cf.UpVector.Y, 0.98, cf.UpVector.Y >= 0.98)
			local facing = dir.Magnitude > 1e-6 and flatV(cf.LookVector):Dot(dir.Unit) or -1
			check(checks, pre .. "runner_faces_path", facing, 0.9, facing >= 0.9)
			check(checks, pre .. "not_finished", run.Finished == true and 1 or 0, 0, run.Finished ~= true)
			local paidNow = run.PaidTotal == paid0 and money.Value == money0
			check(checks, pre .. "jump_pays_nothing", run.PaidTotal - paid0, 0, paidNow)
			if npcMode then
				-- SPAWN_AND_ROLLS_SPEC section 3: admin /tp pays nothing (no run bank, owner 2026-11-10)
				local bankSame = type(bank0) == "number" and run.PaidTotal == bank0
				check(checks, pre .. "jump_bank_unchanged", num(run.PaidTotal), num(bank0), bankSame)
			end

			-- Drive on from Track 2's start
			local idx, minUp, dev = s2, 1, 0
			frames(ADMIN_TP_DRIVE, function()
				-- the rig's feet (bounding-box bottom) run on the path, as the car chassis did at ride height
				local bcf, bsize = runner:GetBoundingBox()
				local pos = bcf.Position - bcf.UpVector * (bsize.Y / 2)
				local bestD = math.huge
				for i = idx, math.min(idx + 25, n) do
					local dd = (wps[i] - pos).Magnitude
					if dd < bestD then
						bestD, idx = dd, i
					end
				end
				minUp = math.min(minUp, root.CFrame.UpVector.Y) -- upright everywhere, loops included (spec section 2)
				dev = math.max(dev, (nearestOnPolyline(wps, pos, math.max(idx - 3, 1), math.min(idx + 3, n - 1))))
			end)
			local runMin = type(run.MinUpY) == "number" and run.MinUpY or -1
			local worst = math.min(minUp, runMin)
			check(checks, pre .. "never_tilted", worst, strict, type(strict) == "number" and worst >= strict)
			check(checks, pre .. "sticks_to_path", dev, maxDev or -1, type(maxDev) == "number" and dev <= maxDev)
			local offDelta = (run.OffTrackSeconds or 0) - off0
			check(checks, pre .. "not_off_track", offDelta, 0, offDelta == 0)
			-- no_flip_recoveries retired with the car (docs/WORLD_REDESIGN_SPEC.md section 2): a rail runner cannot flip
			local progressed = driver.Index - s2
			check(checks, pre .. "drives_on", progressed, 3, progressed >= 3)
			local passedPad2 = driver.Index >= (t2.PadIndex or math.huge)
			local delta = run.PaidTotal - paid0
			local moneyOk = (delta == 0 or (delta == C2 and passedPad2)) and money.Value - money0 == delta
			check(checks, pre .. "earlier_pads_never_paid", delta, 0, moneyOk)
			if npcMode then
				local resultTrack1, resultAfter, start2 = false, false, false
				for _, rec in events do
					local ev = rec.Event
					if ev.Type == "Result" and ev.Track == n1 then
						resultTrack1 = true
					end
					if ev.Type == "Result" and rec.T >= tJump then
						resultAfter = true
					end
					if
						ev.Type == "Start"
						and ev.Track == n2
						and rec.T >= tJump
						and rec.T <= tJump + ADMIN_EVENT_WAIT
					then
						start2 = true
					end
				end
				local results1 = type(run.Results) == "table" and #run.Results or -1
				check(
					checks,
					pre .. "race_dropped_no_result",
					resultTrack1 and 1 or 0,
					0,
					not resultTrack1 and not resultAfter and results1 == results0
				)
				check(checks, pre .. "start_event_for_target", start2 and 1 or 0, 1, start2)
				check(checks, pre .. "race_track_is_target", num(run.RaceTrack), n2, run.RaceTrack == n2)
			end

			-- /tp with no run
			AdminService.RunOf = function()
				return nil
			end
			local noRun = admin(racer, "/tp " .. n2)
			check(checks, pre .. "no_run_false", noRun and 1 or 0, 0, not noRun)
			AdminService.RunOf = savedRunOf
		end
		tpRun(false)
		tpRun(true)
	end)

	-- restore everything
	AdminService.AllowStudio = savedAllow
	AdminService.RunOf = savedRunOf
	if addedUid then
		local i = table.find(AdminConfig.UserIds, ADMIN_UID)
		if i then
			table.remove(AdminConfig.UserIds, i)
		end
	end
	for _, run in runs do
		pcall(function()
			run:Destroy()
		end)
	end
	for _, inst in cleanup do
		inst:Destroy()
	end
	for _, m in models do
		m:Destroy()
	end

	check(checks, "admin_run_never_errors", errors, 0, errors == 0)
	check(checks, "admin_run_returns_bool_and_message", badReturns, 0, badReturns == 0)
	check(checks, "admin_no_error", okBody and 1 or 0, 1, okBody)
	if not okBody then
		metrics.error = tostring(err)
	end
	return result("admin", checks, metrics)
end

-- Roll animation, server side (docs/ROLL_ANIMATION_SPEC.md, design doc 4.31). BRIEF (owner, 2026-10-02; bar changed 2026-11-05, design doc 4.40): "A roll is emphasized when the car is
-- undiscovered AND its odds are at least 100x the player's 3rd-rarest discovered car (while the player has discovered
-- fewer than 3 cars, 100x the starter, which counts as 1). The rarity name alone never triggers it. Every emphasized roll is
-- announced in global chat." Every number below is copied from the spec, never from an implementation.
local ROLL_ANIM_TIMES = { POP = 0.12, SPIN = 1.5, LAND = 0.2, EXIT = 0.2, SWITCH = 0.3, FIT_INTERVAL = 2.8 }
local ROLL_ANIM_HOLD = {
	Common = 0.5,
	Uncommon = 0.5,
	Rare = 0.6,
	Epic = 0.75,
	Legendary = 1.5,
	Mythic = 2.5,
	Secret = 4,
	Eternal = 5, -- design doc 4.47
}
local ROLL_ANIM_LAYOUT = {
	REEL_CARS = 16,
	LAND_POP = 1.15,
	COMPACT_WIDTH = 0.12, -- owner decision 6: smaller compact roll
	COMPACT_MIN = 100,
	COMPACT_MAX = 230,
	COMPACT_HEIGHT = 110, -- spec "Views": figure height (the 30 % of screen height cap is checked by ui_roll_anim)
	COMPACT_TOP = 8, -- spec "Views": px from the screen top to the normal roll
	COMPACT_SCREEN_SHARE = 0.3, -- spec "Views": the figure is at most this share of the screen height
	COMPACT_GAP = 8,
	PANEL_TOP = 138, -- 60 + COMPACT_GAP + 66 + 4: not tied to the figure, the compact roll hides while a panel is open
	ENLARGED_FACTOR = 3,
	ENLARGED_WIDTH = 0.6,
}
local ROLL_ANIM_ENLARGED_MAX = Vector2.new(780, 336)
local ROLL_ANIM_REELS = 4000 -- seeded reels for the filler odds (15 fillers each)
local ROLL_ANIM_REEL_SEED = 20261002
local ROLL_ANIM_NEAR_MISS_SEED = 4402
local ROLL_ANIM_SERVICE_SEED = 9917
local ROLL_ANIM_SERVICE_ROLLS = 60
local ROLL_ANIM_TIMING_TOL = 0.05 -- s: a task.wait is never shorter than asked; slack for clock granularity only
local ROLL_ANIM_LATE = 1.5 -- s: how late a timed auto-roll may come under test load

-- Spec: Duration = TimeScale(interval) x (POP + SPIN + LAND + Hold(rarity) + EXIT), + 2 x SWITCH (never scaled) when
-- emphasized. TimeScale(interval) = min(1, interval / FIT_INTERVAL).
local function rollAnimDuration(rarity, emphasized, rollInterval)
	local t = ROLL_ANIM_TIMES
	local d = t.POP + t.SPIN + t.LAND + (ROLL_ANIM_HOLD[rarity] or ROLL_ANIM_HOLD.Common) + t.EXIT
	d *= math.min(1, rollInterval / t.FIT_INTERVAL)
	if emphasized then
		d += 2 * t.SWITCH
	end
	return d
end

-- A Random stand-in returning the given NextNumber values in order (the last one repeats).
local function seqRoller(values)
	local i = 0
	return {
		NextNumber = function(_self)
			i += 1
			return values[math.min(i, #values)]
		end,
	}
end

function Scenarios.roll_anim()
	local checks, metrics = {}, {}
	local CharacterCatalog, GachaConfig, GachaService = gachaModules()
	local RollAnimConfig = sharedModule("RollAnimConfig")
	local baseOk = CharacterCatalog ~= nil
		and GachaConfig ~= nil
		and GachaService ~= nil
		and type(GachaConfig.Roll) == "function"
		and type(GachaConfig.ROLL_INTERVAL) == "number"
	check(checks, "roll_anim_gacha_modules", baseOk and 1 or 0, 1, baseOk)
	if not baseOk then
		return result("roll_anim", checks, metrics)
	end
	local interval = GachaConfig.ROLL_INTERVAL
	local tiers = { 3, 2.61, 2.27, 2 } -- the player's roll interval at each Roll Speed tier the spec names
	-- Every character below comes from the place's own expected cast (design doc 4.47: a world's rolls give that
	-- world's rollable characters only), picked by the part it plays in the rule under test, never by a typed id or
	-- Chance: World 2's Chance values are proposed. World 1: GACHA_CATALOG, and the picks are the ids named beside them.
	local placeCast = gachaWorldCast(sharedModule("WorldConfig").Id)
	local seeds = gachaSeedsOf(placeCast) -- World 1: GACHA_SEED's ids, sea_navigator ... db_hero
	local topSeed, secondSeed = seeds[#seeds], seeds[#seeds - 1] -- World 1: db_hero (Secret), leaf_crow (Mythic)
	local validIds, catchAllId, rarest, rareFloor = {}, nil, nil, math.huge
	for _, c in placeCast do
		validIds[c.Id] = true
		if c.Chance == 1 then
			catchAllId = c.Id
		end
		if not c.Event and c.Chance and (not rarest or c.Chance > rarest.Chance) then
			rarest = c -- World 1: a Secret; World 2 has no Secret, its rarest is an Eternal
		end
		-- the least rare Rare-or-rarer odds of this cast (World 1: 500, the start of the Rare band)
		if c.Chance and c.Rarity ~= "Common" and c.Rarity ~= "Uncommon" then
			rareFloor = math.min(rareFloor, c.Chance)
		end
	end
	-- Design doc 4.40's bar, on the place's cast: `barThird` as the 3rd-rarest discovered and `barTarget` the character
	-- nearest above 100 times its odds (the least rare such pair). World 1: db_green (1 in 20) and sea_swords (1 in
	-- 2000), exactly on the bar.
	local barThird, barTarget = nil, nil
	for _, third in placeCast do
		for _, target in placeCast do
			local fits = not third.Event
				and not target.Event
				and third.Chance > 1
				and target.Chance >= 100 * third.Chance
				and target.Chance < secondSeed.Chance
			if fits then
				local ratio = target.Chance / third.Chance
				local best = barThird and barTarget.Chance / barThird.Chance
				if not best or ratio < best or (ratio == best and third.Chance < barThird.Chance) then
					barThird, barTarget = third, target
				end
			end
		end
	end
	local fixturesOk = catchAllId ~= nil
		and rarest ~= nil
		and #seeds >= 3
		and barThird ~= nil
		and topSeed.Id ~= catchAllId
		and secondSeed.Id ~= catchAllId
	if placeCast == GACHA_CATALOG then -- World 1 keeps its fixed fixtures: the picks are GACHA_SEED, db_green, sea_swords
		fixturesOk = fixturesOk and #seeds == #GACHA_SEED and barThird.Id == "db_green" and barTarget.Id == "sea_swords"
		fixturesOk = fixturesOk and rareFloor == GACHA_ODDS_BANDS.Rare[1] and rarest.Rarity == "Secret"
		for i, c in GACHA_SEED do
			fixturesOk = fixturesOk and seeds[i] ~= nil and seeds[i].Id == c.Id
		end
	end
	check(checks, "roll_anim_world_fixtures", fixturesOk and 1 or 0, 1, fixturesOk)
	if not fixturesOk then
		return result("roll_anim", checks, metrics)
	end
	local rarestId = rarest.Id

	-- RollAnimConfig: constants and pure functions
	local cfgOk = RollAnimConfig ~= nil
		and type(RollAnimConfig.Hold) == "function"
		and type(RollAnimConfig.Duration) == "function"
		and type(RollAnimConfig.ExtraPause) == "function"
		and type(RollAnimConfig.Reel) == "function"
		and type(RollAnimConfig.TimeScale) == "function"
		and type(RollAnimConfig.SpinSlots) == "function"
	check(checks, "roll_anim_config_api_exists", cfgOk and 1 or 0, 1, cfgOk)
	if cfgOk then
		local constBad = {}
		for name, want in ROLL_ANIM_TIMES do
			if not nearly(RollAnimConfig[name], want) then
				table.insert(constBad, name)
			end
		end
		for name, want in ROLL_ANIM_LAYOUT do
			if not nearly(RollAnimConfig[name], want) then
				table.insert(constBad, name)
			end
		end
		local enlargedMax = RollAnimConfig.ENLARGED_MAX
		if
			typeof(enlargedMax) ~= "Vector2"
			or not nearly(enlargedMax.X, ROLL_ANIM_ENLARGED_MAX.X)
			or not nearly(enlargedMax.Y, ROLL_ANIM_ENLARGED_MAX.Y)
		then
			table.insert(constBad, "ENLARGED_MAX")
		end
		check(checks, "roll_anim_constants", #constBad, table.concat(constBad, ","), #constBad == 0)
		local holdTableBad = type(RollAnimConfig.HOLD) ~= "table" and 1 or 0
		local holdFnBad = 0
		for rarity, want in ROLL_ANIM_HOLD do
			if holdTableBad == 0 and not nearly(RollAnimConfig.HOLD[rarity], want) then
				holdTableBad += 1
			end
			local ok, got = pcall(RollAnimConfig.Hold, rarity)
			if not ok or not nearly(got, want) then
				holdFnBad += 1
			end
		end
		check(checks, "roll_anim_hold_table", holdTableBad, 0, holdTableBad == 0)
		check(checks, "roll_anim_hold_per_rarity", holdFnBad, 0, holdFnBad == 0)
		local unknownBad = 0
		for _, bad in { "Bogus", "", "common", 5 } do
			local ok, got = pcall(RollAnimConfig.Hold, bad)
			if not ok or not nearly(got, ROLL_ANIM_HOLD.Common) then
				unknownBad += 1
			end
		end
		local okNil, gotNil = pcall(RollAnimConfig.Hold, nil)
		if not okNil or not nearly(gotNil, ROLL_ANIM_HOLD.Common) then
			unknownBad += 1
		end
		check(checks, "roll_anim_hold_unknown_is_common", unknownBad, 0, unknownBad == 0)

		local scaleBad = {}
		for _, iv in { 3, 2.8, 2.61, 2.27, 2, 1.4 } do
			local ok, got = pcall(RollAnimConfig.TimeScale, iv)
			if not ok or not nearly(got, math.min(1, iv / ROLL_ANIM_TIMES.FIT_INTERVAL)) then
				table.insert(scaleBad, tostring(iv))
			end
		end
		check(checks, "roll_anim_time_scale_formula", #scaleBad, table.concat(scaleBad, ","), #scaleBad == 0)

		-- SpinSlots(interval): one slot per filler, each longer than the one before it, summing to the scaled SPIN
		-- (the result comes in at Land, spec "Phases")
		local slotsBad = {}
		for _, iv in tiers do
			local ok, slots = pcall(RollAnimConfig.SpinSlots, iv)
			local total = 0
			if not ok or type(slots) ~= "table" or #slots ~= ROLL_ANIM_LAYOUT.REEL_CARS - 1 then
				table.insert(slotsBad, ("%g s: not %d slots"):format(iv, ROLL_ANIM_LAYOUT.REEL_CARS - 1))
			else
				for i, slot in slots do
					total += slot
					if i > 1 and slot <= slots[i - 1] then
						table.insert(slotsBad, ("%g s: slot %d not longer"):format(iv, i))
					end
				end
				local want = ROLL_ANIM_TIMES.SPIN * math.min(1, iv / ROLL_ANIM_TIMES.FIT_INTERVAL)
				if math.abs(total - want) > 1e-6 then
					table.insert(slotsBad, ("%g s: sum %.3f want %.3f"):format(iv, total, want))
				end
			end
		end
		check(checks, "roll_anim_spin_slots", #slotsBad, table.concat(slotsBad, "; "), #slotsBad == 0)

		local durBad, pauseBad, nilBad, switchBad = 0, 0, 0, 0
		local rarities = table.clone(GACHA_RARITY_ORDER)
		table.insert(rarities, "Bogus")
		for _, rarity in rarities do
			for _, emphasized in { false, true } do
				for _, iv in tiers do
					local want = rollAnimDuration(rarity, emphasized, iv)
					local okD, gotD = pcall(RollAnimConfig.Duration, rarity, emphasized, iv)
					if not okD or type(gotD) ~= "number" or math.abs(gotD - want) > 1e-6 then
						durBad += 1
					end
					local okP, gotP = pcall(RollAnimConfig.ExtraPause, rarity, emphasized, iv)
					if not okP or type(gotP) ~= "number" or math.abs(gotP - math.max(0, want - iv)) > 1e-6 then
						pauseBad += 1
					end
				end
				-- No interval given: the base ROLL_INTERVAL applies
				local want = rollAnimDuration(rarity, emphasized, interval)
				local okD, gotD = pcall(RollAnimConfig.Duration, rarity, emphasized)
				if not okD or type(gotD) ~= "number" or math.abs(gotD - want) > 1e-6 then
					nilBad += 1
				end
				local okP, gotP = pcall(RollAnimConfig.ExtraPause, rarity, emphasized, nil)
				if not okP or type(gotP) ~= "number" or math.abs(gotP - math.max(0, want - interval)) > 1e-6 then
					nilBad += 1
				end
			end
			-- SWITCH is not scaled: an emphasized roll is 2 x SWITCH longer at every interval
			for _, iv in tiers do
				local okE, withSwitch = pcall(RollAnimConfig.Duration, rarity, true, iv)
				local okN, without = pcall(RollAnimConfig.Duration, rarity, false, iv)
				if
					not (okE and okN and type(withSwitch) == "number" and type(without) == "number")
					or math.abs(withSwitch - without - 2 * ROLL_ANIM_TIMES.SWITCH) > 1e-6
				then
					switchBad += 1
				end
			end
		end
		check(checks, "roll_anim_duration_formula", durBad, 0, durBad == 0)
		check(checks, "roll_anim_extra_pause_formula", pauseBad, 0, pauseBad == 0)
		check(checks, "roll_anim_no_interval_uses_base", nilBad, 0, nilBad == 0)
		check(checks, "roll_anim_switch_not_scaled", switchBad, 0, switchBad == 0)
		-- Common to Epic finish inside the interval at every tier, with no extra pause (roll rate does not change)
		local fitBad = {}
		for _, rarity in { "Common", "Uncommon", "Rare", "Epic" } do
			for _, iv in tiers do
				local okD, d = pcall(RollAnimConfig.Duration, rarity, false, iv)
				local okP, extra = pcall(RollAnimConfig.ExtraPause, rarity, false, iv)
				if not (okD and okP and type(d) == "number" and d <= iv and extra == 0) then
					table.insert(fitBad, ("%s at %g s"):format(rarity, iv))
				end
			end
		end
		check(checks, "roll_anim_common_to_epic_fit_every_tier", #fitBad, table.concat(fitBad, ","), #fitBad == 0)
		local okC, commonD = pcall(RollAnimConfig.Duration, "Common", false)
		commonD = okC and type(commonD) == "number" and commonD or math.huge
		check(
			checks,
			"roll_anim_common_fits_interval",
			commonD == math.huge and -1 or commonD,
			interval,
			commonD <= interval
		)
		local okS, secretP = pcall(RollAnimConfig.ExtraPause, "Secret", true)
		local wantS = rollAnimDuration("Secret", true, interval) - interval
		check(
			checks,
			"roll_anim_secret_needs_pause",
			okS and type(secretP) == "number" and secretP or -1,
			wantS,
			okS and type(secretP) == "number" and wantS > 0 and math.abs(secretP - wantS) <= 1e-6
		)

		-- Reel(rng, resultId): REEL_CARS ids, the last is the result, the rest are real luck-1 rolls, none equal to the
		-- slot before it and the last filler not equal to the result (spec "Cycle characters")
		local n = ROLL_ANIM_LAYOUT.REEL_CARS
		local function reel(rng, id)
			local ok, r = pcall(RollAnimConfig.Reel, rng, id)
			if ok and type(r) == "table" then
				return r
			end
			return nil
		end
		local lenBad, lastBad, idBad, adjacentBad, lastFillerBad = 0, 0, 0, 0, 0
		for k, c in placeCast do
			for s = 1, 20 do
				local r = reel(Random.new(1000 * k + s), c.Id)
				if not r or #r ~= n then
					lenBad += 1
				end
				if not r or r[#r] ~= c.Id then
					lastBad += 1
				end
				if r then
					for _, id in r do
						if not validIds[id] then
							idBad += 1
						end
					end
					for i = 2, #r - 1 do
						if r[i] == r[i - 1] then
							adjacentBad += 1
						end
					end
					if #r >= 2 and r[#r - 1] == c.Id then
						lastFillerBad += 1
					end
				end
			end
		end
		check(checks, "reel_length", lenBad, 0, lenBad == 0)
		check(checks, "reel_last_is_result", lastBad, 0, lastBad == 0)
		check(checks, "reel_all_rollable", idBad, 0, idBad == 0)
		check(checks, "reel_no_adjacent_repeat", adjacentBad, 0, adjacentBad == 0)
		check(checks, "reel_last_filler_differs_from_result", lastFillerBad, 0, lastFillerBad == 0)
		local detBad, indepBad = 0, 0
		for s = 1, 200 do
			local a = reel(Random.new(s), topSeed.Id)
			local b = reel(Random.new(s), topSeed.Id)
			local c = reel(Random.new(s), catchAllId)
			if not (a and b and #a == #b) then
				detBad += 1
			else
				for i = 1, #a do
					if a[i] ~= b[i] then
						detBad += 1
						break
					end
				end
			end
			-- no planting: the fillers do not depend on what was rolled. Only the last filler may differ (its redraw avoids
			-- the result), and then each side is a Common or Uncommon redraw or the plain draw of the other reel's result.
			if not (a and c and #a == n and #c == n) then
				indepBad += 1
			else
				for i = 1, n - 2 do
					if a[i] ~= c[i] then
						indepBad += 1
						break
					end
				end
				local function fromRule(own, otherResult)
					local spec = CharacterCatalog.Get(own)
					return own == otherResult or (spec and (spec.Rarity == "Common" or spec.Rarity == "Uncommon"))
				end
				if a[n - 1] ~= c[n - 1] and not (fromRule(a[n - 1], c[n]) and fromRule(c[n - 1], a[n])) then
					indepBad += 1
				end
			end
		end
		check(checks, "reel_deterministic_per_seed", detBad, 0, detBad == 0)
		check(checks, "reel_fillers_independent_of_result", indepBad, 0, indepBad == 0)

		-- The odds the filler rule really produces, exactly: per filler slot, id -> probability. Slot 1 is a plain luck-1
		-- roll. A later slot keeps a plain roll unless it repeats the slot before it (or, the last one, equals the result);
		-- then it is redrawn from Common and Uncommon only, without those ids, weighted 1 / Chance (owner 2026-11-04).
		-- So Rare and rarer only ever come from the plain roll and are never above their plain odds.
		local lowWeight = {}
		for _, c in placeCast do
			if not c.Event and (c.Rarity == "Common" or c.Rarity == "Uncommon") then
				lowWeight[c.Id] = 1 / c.Chance
			end
		end
		local function fillerOdds(plain, resultId)
			local slots = { plain }
			for slot = 2, n - 1 do
				local isLast = slot == n - 1
				local odds = {}
				for id in plain do
					odds[id] = 0
				end
				for prevId, prevP in slots[slot - 1] do
					local rejected = plain[prevId] + ((isLast and prevId ~= resultId) and plain[resultId] or 0)
					local poolTotal = 0
					for id, weight in lowWeight do
						if id ~= prevId and not (isLast and id == resultId) then
							poolTotal += weight
						end
					end
					for id, p in plain do
						if id ~= prevId and not (isLast and id == resultId) then
							odds[id] += prevP * (p + rejected * (lowWeight[id] or 0) / poolTotal)
						end
					end
				end
				slots[slot] = odds
			end
			return slots
		end

		-- Filler odds over many seeded reels match those exact odds
		local counts, fillers, reelErr = {}, 0, 0
		local rng = Random.new(ROLL_ANIM_REEL_SEED)
		for i = 1, ROLL_ANIM_REELS do
			local resultId = seeds[(i - 1) % #seeds + 1].Id
			local r = reel(rng, resultId)
			if not r or #r ~= n then
				reelErr += 1
			else
				for j = 1, n - 1 do
					counts[r[j]] = (counts[r[j]] or 0) + 1
					fillers += 1
				end
			end
		end
		check(checks, "reel_odds_sample_ok", reelErr, 0, reelErr == 0 and fillers == ROLL_ANIM_REELS * (n - 1))
		local expected = gachaExpected(1, placeCast)
		local wantCount = {} -- id -> expected fillers over the sampled reels (the results cycle through the seeds)
		for k, c in seeds do
			local reelsOf = ROLL_ANIM_REELS // #seeds + (k <= ROLL_ANIM_REELS % #seeds and 1 or 0)
			for _, odds in fillerOdds(expected, c.Id) do
				for id, p in odds do
					wantCount[id] = (wantCount[id] or 0) + reelsOf * p
				end
			end
		end
		for _, c in seeds do
			local mean = wantCount[c.Id]
			local p = fillers > 0 and mean / fillers or 0
			local tol = GACHA_SIGMAS * math.sqrt(fillers * p * (1 - p)) + GACHA_FLOOR
			local got = counts[c.Id] or 0
			metrics["reel_" .. c.Id] = got
			check(
				checks,
				"reel_odds_" .. c.Id,
				got,
				string.format("%.1f +- %.1f", mean, tol),
				fillers > 0 and math.abs(got - mean) <= tol
			)
		end
		-- The slot right before the result, for rare results and for the catch-all: its non-common share is the rule's exact
		-- one, and its Rare+ share stays within the plain luck-1 odds whatever was rolled (no fake near-miss)
		local pRarePlain = 0
		-- every rollable character (seed + expansion manifest + event variants at 0), not only the seeds
		for _, c in placeCast do
			if c.Chance and c.Chance >= rareFloor then
				pRarePlain += expected[c.Id]
			end
		end
		local nm = Random.new(ROLL_ANIM_NEAR_MISS_SEED)
		local cases = { topSeed.Id, secondSeed.Id, catchAllId }
		local slots, nonCommon, rarePlus = 0, 0, 0
		local slotsOf, rareOf = {}, {}
		for i = 1, ROLL_ANIM_REELS do
			local resultId = cases[i % #cases + 1]
			local r = reel(nm, resultId)
			if r and #r == n then
				slots += 1
				slotsOf[resultId] = (slotsOf[resultId] or 0) + 1
				local spec = CharacterCatalog.Get(r[n - 1])
				if spec and spec.Chance ~= 1 then
					nonCommon += 1
					if spec.Chance >= rareFloor then -- Rare or rarer (odds rev. 2026-10-27)
						rarePlus += 1
						rareOf[resultId] = (rareOf[resultId] or 0) + 1
					end
				end
			end
		end
		local meanNon, varNon = 0, 0
		for _, resultId in cases do
			local pNon = 1 - fillerOdds(expected, resultId)[n - 1][catchAllId]
			local count = slotsOf[resultId] or 0
			meanNon += count * pNon
			varNon += count * pNon * (1 - pNon)
			local maxOf = count * pRarePlain
				+ GACHA_SIGMAS * math.sqrt(count * pRarePlain * (1 - pRarePlain))
				+ GACHA_FLOOR
			local got = rareOf[resultId] or 0
			check(
				checks,
				"reel_no_planted_rare_before_" .. resultId,
				got,
				string.format("<= %.1f", maxOf),
				count > 0 and got <= maxOf
			)
		end
		local tolNon = GACHA_SIGMAS * math.sqrt(varNon) + GACHA_FLOOR
		check(
			checks,
			"reel_slot_before_result_odds",
			nonCommon,
			string.format("%.1f +- %.1f", meanNon, tolNon),
			slots == ROLL_ANIM_REELS and math.abs(nonCommon - meanNon) <= tolNon
		)
		local maxRare = slots * pRarePlain
			+ GACHA_SIGMAS * math.sqrt(slots * pRarePlain * (1 - pRarePlain))
			+ GACHA_FLOOR
		check(
			checks,
			"reel_no_planted_rare_before_result",
			rarePlus,
			string.format("<= %.1f", maxRare),
			slots == ROLL_ANIM_REELS and rarePlus <= maxRare
		)
	end

	-- GachaConfig.IsEmphasized(id, ownedIds): ownedIds is an array of character ids owned BEFORE the roll
	local emphOk = type(GachaConfig.IsEmphasized) == "function"
	check(checks, "emphasized_api_exists", emphOk and 1 or 0, 1, emphOk)
	if emphOk then
		local function emph(id, owned)
			local ok, r = pcall(GachaConfig.IsEmphasized, id, owned)
			if ok then
				return r
			end
			return "error"
		end
		local function expectAll(name, cases)
			local bad = {}
			for _, case in cases do
				if emph(case[1], case[2]) ~= case[3] then
					table.insert(bad, tostring(case[1]))
				end
			end
			check(checks, name, #bad, table.concat(bad, ","), #bad == 0)
		end
		-- The cases below name World 1's characters in both places: IsEmphasized reads only odds, the catalog holds
		-- every world's rows and a save keeps every world's discoveries. The place's own cast joins the two sweeps.
		local allIds, wantChance = {}, {} -- wantChance: the test-side odds, never the game catalog's
		for _, c in GACHA_CATALOG do
			table.insert(allIds, c.Id)
			wantChance[c.Id] = c.Chance
		end
		for _, c in placeCast do
			if not table.find(allIds, c.Id) then
				table.insert(allIds, c.Id)
				wantChance[c.Id] = c.Chance
			end
		end
		-- Odds: db_hero 1.6e16, leaf_crow 5e9, leaf_hero 1e7, db_tyrant 5e4, leaf_copycat 500, leaf_medic 10, sea_navigator 1
		local top3 = { "db_hero", "leaf_crow", "db_tyrant" } -- 3rd = 5e4, bar 5e6
		local low3 = { "db_hero", "leaf_crow", "leaf_medic" } -- 3rd = 10, bar 1000
		local common3 = { "sea_navigator", "leaf_medic", "leaf_copycat" } -- 3rd = catch-all, bar 100
		local four = { "db_hero", "leaf_crow", "db_tyrant", "sea_navigator" } -- 3rd = 5e4, not the least rare
		local two = { "db_hero", "leaf_crow" } -- fewer than 3: the starter's 1, bar 100
		local newCases = {}
		for _, id in allIds do
			table.insert(newCases, { id, {}, (wantChance[id] or 0) >= 100 })
		end
		expectAll("emph_nothing_owned_needs_100x_starter", newCases)
		local ownedCases = {}
		for _, id in allIds do
			table.insert(ownedCases, { id, { id }, false })
			table.insert(ownedCases, { id, table.clone(allIds), false })
		end
		expectAll("emph_owned_false", ownedCases)
		expectAll("emph_not_rollable_false", {
			{ "starter", {}, false },
			{ "no_such_car", {}, false },
			{ "", {}, false },
			{ nil, {}, false },
			{ 5, {}, false },
		})
		expectAll("emph_under_three_needs_100x_starter", {
			{ "sea_navigator", two, false },
			{ "leaf_medic", two, false },
			{ "leaf_copycat", two, true },
		})
		expectAll("emph_only_distinct_rollable_owned_count", {
			{ "leaf_medic", { "db_hero", "leaf_crow", "starter" }, false },
			{ "leaf_medic", { "db_hero", "leaf_crow", "no_such_car" }, false },
			{ "leaf_copycat", { "db_hero", "db_hero", "leaf_crow" }, true },
		})
		expectAll("emph_three_owned_catch_all_is_least_rare", {
			{ "db_tyrant", common3, true },
			{ "db_hero", common3, true },
			{ "leaf_crow", common3, true },
		})
		expectAll("emph_under_100x_third_false", {
			{ "leaf_medic", top3, false },
			{ "leaf_copycat", top3, false },
			{ "leaf_copycat", low3, false }, -- rarer than the 3rd, but only 50x
		})
		expectAll("emph_at_least_100x_third_true", {
			{ "leaf_hero", top3, true },
			{ "db_tyrant", { "db_hero", "leaf_crow", "leaf_copycat" }, true }, -- exactly 100x
		})
		-- with 4 owned the 3rd-rarest decides, not the least rare one
		expectAll("emph_uses_third_rarest_not_least", {
			{ "leaf_copycat", four, false },
		})
		local reversed = table.clone(low3)
		for i = 1, #reversed // 2 do
			reversed[i], reversed[#reversed + 1 - i] = reversed[#reversed + 1 - i], reversed[i]
		end
		expectAll("emph_owned_order_ignored", {
			{ "leaf_hero", reversed, true },
			{ "leaf_copycat", reversed, false },
		})
		-- Rarity names never matter: relabel characters (restored afterwards) so two characters share a rarity name but only
		-- the one with the rarer odds passes, and a "Secret"-named common character never passes.
		local relabel = { sea_navigator = "Rare", leaf_copycat = "Common", leaf_medic = "Secret" }
		local saved = {}
		local okRel, errRel = pcall(function()
			for id, rarity in relabel do
				local spec = CharacterCatalog.Get(id)
				saved[id] = spec.Rarity
				spec.Rarity = rarity
			end
			expectAll("emph_rarity_names_ignored", {
				{ "leaf_copycat", two, true }, -- now labelled Common, still passes on odds
				{ "sea_navigator", two, false }, -- now labelled Rare like the real leaf_copycat, still fails
				{ "leaf_medic", two, false }, -- labelled Secret, odds of an Uncommon: fails
			})
		end)
		for id, rarity in saved do
			CharacterCatalog.Get(id).Rarity = rarity
		end
		if not okRel then
			check(checks, "emph_rarity_names_ignored", 0, tostring(errRel), false)
		end
	end

	local cleanup, handles, conns = {}, {}, {}
	local originalAnnounce = GachaService.Announce
	local okBody, err = pcall(function()
		-- Remotes (GachaService.Start is called by Main at boot)
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local remotesBad = {}
		for _, name in { "RollResult", "RollAnnounce", "SetAutoRoll" } do
			local r = remotes and remotes:FindFirstChild(name)
			if not (r and r:IsA("RemoteEvent")) then
				table.insert(remotesBad, name)
			end
		end
		check(checks, "roll_anim_remotes_exist", #remotesBad, table.concat(remotesBad, ","), #remotesBad == 0)

		-- GachaService.Roll returns (id, isNew, turboMulti, emphasized, soldFor, luck, sold); an emphasized roll calls
		-- GachaService.Announce(player, id, rolls) (which fires Remotes.RollAnnounce:FireAllClients). Fake players can
		-- not receive remotes, so the announcement is observed by swapping GachaService.Announce for a spy.
		local announceOk = type(originalAnnounce) == "function"
		check(checks, "announce_api_exists", announceOk and 1 or 0, 1, announceOk)
		local calls = {}
		GachaService.Announce = function(player, id, rolls)
			table.insert(calls, { player = player, id = id, rolls = rolls })
		end
		local secret = seqRoller({ 0 }) -- hits the place's rarest base character first (rarestId: World 2's is an Eternal)
		local r1 = newTestPlayer(cleanup, "ServerTestRollAnimP1")
		GachaService.Setup(r1)
		local packed = table.pack(pcall(GachaService.Roll, r1, secret))
		local okR1 = packed[1] == true
		-- Owner, 2026-10-13 (docs/ROLL_ANIMATION_SPEC.md `RollResult` bullet): a 6th value, luck, was added (was 5).
		-- Owner, 2026-11-30, "count only what's paid" (docs/BAG_AND_AUTOSELL_SPEC.md: "its eighth value `sold` ... mark
		-- an auto-sold roll even when it paid $0"): Roll's 7th value `sold` is that remote value, true only when auto
		-- sell took the roll. r1 has auto sell off (Setup alone, no save), so it is false here.
		local sevenOk = okR1
			and packed.n == 8
			and type(packed[7]) == "number"
			and packed[7] == GachaService.Luck(r1)
			and packed[8] == false
		check(checks, "service_roll_returns_seven_values", okR1 and packed.n - 1 or -1, 7, sevenOk)
		local first = okR1 and packed[2] == rarestId and packed[3] == true and packed[4] == 1 and packed[5] == true
		check(checks, "service_roll_new_secret_emphasized", first and 1 or 0, 1, first)
		local ann1 = #calls == 1
			and calls[1].player == r1
			and calls[1].id == rarestId
			and calls[1].rolls == 1
			and r1:GetAttribute("Rolls") == 1
		check(checks, "announce_on_emphasized_roll", #calls, 1, ann1)
		local okR2, id2, new2, _, emph2 = pcall(GachaService.Roll, r1, secret)
		local second = okR2 and id2 == rarestId and new2 == false and emph2 == false
		check(checks, "service_roll_owned_not_emphasized", second and 1 or 0, 1, second)
		check(checks, "announce_not_on_owned_roll", #calls, 1, #calls == 1)

		-- Design doc 4.40: 3rd-rarest owned is barThird, the bar is 100 times its odds: barTarget, on the bar, is
		-- emphasized; the catch-all is not. World 1: db_green (1 in 20), bar 1 in 2000, sea_swords exactly on it (audit
		-- 2026-11-20, commit c80e4de: db_scholar dropped to 1 in 600, under the old leaf_medic bar of 1 in 1000).
		local r2 = newTestPlayer(cleanup, "ServerTestRollAnimP2")
		GachaService.Setup(r2)
		for _, id in { topSeed.Id, secondSeed.Id, barThird.Id } do
			GachaService.Grant(r2, id)
		end
		local before = #calls
		local barDraws = {}
		local barChance = barTarget.Chance
		for _, spec in placeCast do
			if not spec.Event and spec.Chance and spec.Chance > barChance then
				table.insert(barDraws, 0.99)
			end
		end
		table.insert(barDraws, 0)
		local okB, idB, newB, _, emphB = pcall(GachaService.Roll, r2, seqRoller(barDraws))
		local atBar = okB and idB == barTarget.Id and newB == true and emphB == true
		check(checks, "service_roll_100x_third_rarest_emphasized", atBar and 1 or 0, 1, atBar)
		local annB = #calls == before + 1
			and calls[#calls].player == r2
			and calls[#calls].id == barTarget.Id
			and calls[#calls].rolls == r2:GetAttribute("Rolls")
		check(checks, "announce_100x_third_rarest", #calls - before, 1, annB)
		before = #calls
		local okH, idH, newH, _, emphH = pcall(GachaService.Roll, r2, seqRoller({ 0.99 }))
		local hatch = okH and idH == catchAllId and newH == true and emphH == false
		check(checks, "service_roll_new_but_common_not_emphasized", hatch and 1 or 0, 1, hatch)
		check(checks, "announce_not_on_common_new_roll", #calls - before, 0, #calls == before)

		-- Roll's 7th value is true when auto sell takes the roll (docs/BAG_AND_AUTOSELL_SPEC.md, owner 2026-11-30):
		-- auto sell on at N = 1 sells the catch-all, which adds no copy.
		local r4 = newTestPlayer(cleanup, "ServerTestRollAnimP4")
		local Money = serverModule("MoneyService")
		if Money and type(Money.Setup) == "function" then
			Money.Setup(r4)
		end
		GachaService.Setup(r4)
		local sellSet = GachaService.SetAutoSell(r4, true, 1)
		local soldPacked = table.pack(pcall(GachaService.Roll, r4, seqRoller({ 0.99 })))
		local soldOk = sellSet == true
			and soldPacked[1] == true
			and soldPacked.n == 8
			and soldPacked[2] == catchAllId
			and soldPacked[3] == false
			and soldPacked[8] == true
		check(checks, "service_roll_seventh_true_when_auto_sold", soldOk and 1 or 0, 1, soldOk)

		-- Seeded rolls: the flag always equals IsEmphasized(id, owned before the roll); one announce per flag
		if type(GachaConfig.IsEmphasized) == "function" then
			local r3 = newTestPlayer(cleanup, "ServerTestRollAnimP3")
			GachaService.Setup(r3)
			before = #calls
			-- The first roll hits the rarest, so the run always holds an emphasized roll: 4.40 makes them too rare to
			-- count on from a seed. Every draw of that roll is 0, not only its first: GachaConfig.Hits draws a chance
			-- finer than DRAW_STEP in several stages (rules audit CORE-07), and each stage must hit.
			local seeded = Random.new(ROLL_ANIM_SERVICE_SEED)
			local firstRoll = true
			local rng = {
				NextNumber = function(_self)
					if firstRoll then
						return 0
					end
					return seeded:NextNumber()
				end,
			}
			local mismatch, flagged, rollErr = 0, 0, 0
			for _ = 1, ROLL_ANIM_SERVICE_ROLLS do
				local ownedBefore = {}
				for _, v in r3.GachaData:GetChildren() do
					table.insert(ownedBefore, v.Name)
				end
				local okS, id, _, _, e = pcall(GachaService.Roll, r3, rng)
				firstRoll = false
				if not okS then
					rollErr += 1
				else
					local okE, want = pcall(GachaConfig.IsEmphasized, id, ownedBefore)
					if not okE or e ~= want or type(e) ~= "boolean" then
						mismatch += 1
					end
					if e == true then
						flagged += 1
					end
				end
			end
			metrics.serviceEmphasized = flagged
			check(checks, "service_roll_no_error", rollErr, 0, rollErr == 0)
			check(checks, "service_roll_emphasized_matches_config", mismatch, 0, rollErr == 0 and mismatch == 0)
			check(
				checks,
				"announce_count_matches_emphasized",
				#calls - before,
				flagged,
				flagged >= 1 and #calls - before == flagged
			)
		end
		GachaService.Announce = originalAnnounce

		-- AUTO toggle: AutoRoll attribute (true on join, not saved, Setup never turns it back on)
		local pt = newTestPlayer(cleanup, "ServerTestRollAnimToggle")
		GachaService.Setup(pt)
		check(
			checks,
			"auto_roll_attribute_default_true",
			pt:GetAttribute("AutoRoll") == true and 1 or 0,
			1,
			pt:GetAttribute("AutoRoll") == true
		)
		pt:SetAttribute("AutoRoll", false)
		GachaService.Setup(pt)
		pcall(GachaService.Roll, pt, Random.new(1))
		check(
			checks,
			"setup_keeps_auto_roll_off",
			pt:GetAttribute("AutoRoll") == false and 1 or 0,
			1,
			pt:GetAttribute("AutoRoll") == false
		)
		local okSnap, snap = pcall(GachaService.Snapshot, pt)
		local notSaved = okSnap and type(snap) == "table" and snap.AutoRoll == nil
		check(checks, "auto_roll_not_saved", notSaved and 1 or 0, 1, notSaved)

		-- Remotes.SetAutoRoll handler: GachaService.RequestSetAutoRoll(player, value) is exactly what its
		-- OnServerEvent calls (rate limit like AllocateStat, booleans only). Returns true only if applied.
		local reqOk = type(GachaService.RequestSetAutoRoll) == "function"
		check(checks, "set_auto_roll_handler_exists", reqOk and 1 or 0, 1, reqOk)
		local cooldown = GachaService.REMOTE_COOLDOWN
		local cdOk = type(cooldown) == "number" and cooldown > 0 and cooldown <= 1
		check(checks, "set_auto_roll_cooldown_range", cdOk and cooldown or -1, "(0, 1]", cdOk)
		if reqOk and cdOk then
			local pr = newTestPlayer(cleanup, "ServerTestRollAnimRequest")
			GachaService.Setup(pr)
			local function req(v)
				local ok, r = pcall(GachaService.RequestSetAutoRoll, pr, v)
				return ok and r == true
			end
			local a = req(false)
			check(checks, "set_auto_roll_accepts_bool", a and 1 or 0, 1, a and pr:GetAttribute("AutoRoll") == false)
			local b = req(true)
			check(checks, "set_auto_roll_rate_limited", b and 1 or 0, 0, not b and pr:GetAttribute("AutoRoll") == false)
			local nonBool = 0
			for _, bad in { "true", 1, 0, {}, "false" } do
				task.wait(cooldown + 0.05)
				if req(bad) or pr:GetAttribute("AutoRoll") ~= false then
					nonBool += 1
				end
			end
			task.wait(cooldown + 0.05)
			if req(nil) or pr:GetAttribute("AutoRoll") ~= false then
				nonBool += 1
			end
			check(checks, "set_auto_roll_rejects_non_boolean", nonBool, 0, nonBool == 0)
			task.wait(cooldown + 0.05)
			local c = req(true)
			check(checks, "set_auto_roll_back_on", c and 1 or 0, 1, c and pr:GetAttribute("AutoRoll") == true)
		end

		-- The wait after a roll uses the player's own interval, in ExtraPause too (spec "Fit to the roll interval"). The
		-- interval is stubbed for these few calls only: nothing yields before it is put back.
		if cfgOk and type(GachaService.WaitAfter) == "function" then
			local pw = newTestPlayer(cleanup, "ServerTestRollAnimWaitAfter")
			local originalInterval = GachaService.RollInterval
			local waitBad = {}
			for _, iv in tiers do
				GachaService.RollInterval = function()
					return iv
				end
				for _, case in { { catchAllId, false }, { rarestId, true } } do
					local rarity = CharacterCatalog.Get(case[1]).Rarity
					local want = math.max(iv, rollAnimDuration(rarity, case[2], iv))
					local okW, got = pcall(GachaService.WaitAfter, case[1], case[2], pw)
					if not okW or type(got) ~= "number" or math.abs(got - want) > 1e-6 then
						table.insert(waitBad, ("%s at %g s: %s want %.3f"):format(case[1], iv, tostring(got), want))
					end
				end
			end
			GachaService.RollInterval = originalInterval
			check(checks, "wait_after_uses_player_interval", #waitBad, table.concat(waitBad, "; "), #waitBad == 0)
		else
			check(checks, "wait_after_uses_player_interval", "no GachaService.WaitAfter or RollAnimConfig", 0, false)
		end

		-- Timed auto-roll (both run at once): A rolls the place's forced rarest (a Secret in World 1) through StartAutoRoll(player, roller) and must
		-- wait ROLL_INTERVAL + ExtraPause before the next roll; B starts with AutoRoll = false and must not roll
		-- until it is turned back on.
		local pa = newTestPlayer(cleanup, "ServerTestRollAnimPause")
		GachaService.Setup(pa)
		local rollTimes = {}
		table.insert(
			conns,
			pa:GetAttributeChangedSignal("Rolls"):Connect(function()
				table.insert(rollTimes, os.clock())
			end)
		)
		local pb = newTestPlayer(cleanup, "ServerTestRollAnimOff")
		GachaService.Setup(pb)
		pb:SetAttribute("AutoRoll", false)
		local t0 = os.clock()
		local okA, hA = pcall(GachaService.StartAutoRoll, pa, seqRoller({ 0 }))
		local okB, hB = pcall(GachaService.StartAutoRoll, pb)
		if okA then
			table.insert(handles, hA)
		end
		if okB then
			table.insert(handles, hB)
		end
		local offUntil = t0 + interval + ROLL_ANIM_LATE
		while os.clock() < offUntil do
			task.wait(0.1)
		end
		local offRolls = pb:GetAttribute("Rolls")
		check(checks, "auto_roll_off_no_rolls", offRolls or -1, 0, okB and offRolls == 0)
		pb:SetAttribute("AutoRoll", true)
		local onAt = os.clock()
		-- measured from the switch: only a roll made AFTER AutoRoll is back on counts as resuming
		local rollsAtOn = pb:GetAttribute("Rolls") or 0
		local wantGap = interval + math.max(0, rollAnimDuration(rarest.Rarity, true, interval) - interval)
		local deadline = math.max(onAt + interval + ROLL_ANIM_LATE, t0 + interval + wantGap + 2 * ROLL_ANIM_LATE)
		local resumedAt = nil
		while os.clock() < deadline do
			if not resumedAt and (pb:GetAttribute("Rolls") or 0) > rollsAtOn then
				resumedAt = os.clock()
			end
			if resumedAt and #rollTimes >= 2 then
				break
			end
			task.wait(0.05)
		end
		local resumeIn = resumedAt and resumedAt - onAt or -1
		metrics.autoRollResumeSeconds = round(resumeIn)
		check(
			checks,
			"auto_roll_on_resumes",
			resumeIn,
			string.format("<= %.2f", interval + ROLL_ANIM_LATE),
			offRolls == 0 and resumedAt ~= nil and resumeIn <= interval + ROLL_ANIM_LATE
		)
		local riggedOk = okA and owns(pa, rarestId)
		check(checks, "auto_roll_uses_given_roller", riggedOk and 1 or 0, 1, riggedOk)
		local gap = #rollTimes >= 2 and rollTimes[2] - rollTimes[1] or -1
		metrics.autoRollPauseGap = round(gap)
		check(
			checks,
			"auto_roll_pause_after_long_roll",
			gap,
			string.format(">= %.2f", wantGap),
			riggedOk and #rollTimes >= 2 and gap >= wantGap - ROLL_ANIM_TIMING_TOL
		)
		check(
			checks,
			"auto_roll_pause_not_too_long",
			gap,
			string.format("<= %.2f", wantGap + ROLL_ANIM_LATE),
			riggedOk and #rollTimes >= 2 and gap <= wantGap + ROLL_ANIM_LATE
		)
	end)
	GachaService.Announce = originalAnnounce
	for _, h in handles do
		if type(h) == "table" and type(h.Stop) == "function" then
			pcall(h.Stop, h)
		end
	end
	for _, c in conns do
		c:Disconnect()
	end
	if not okBody then
		check(checks, "roll_anim_service_no_error", 0, tostring(err), false)
	end
	for _, inst in cleanup do
		inst:Destroy()
	end
	return result("roll_anim", checks, metrics)
end

-- Upgrade tree, PHASE 1: the pure rules in Shared/UpgradeTree over the data in Shared/UpgradeConfig
-- (docs/UPGRADE_TREE_SPEC.md, owner-confirmed; prices: docs/UPGRADE_TREE_DESIGN.md "Prices"). No server, no Instances,
-- no UI. Every number below is the owner's: never loosen one. Every UpgradeTree call is pcall-guarded, so a missing
-- or erroring function FAILS its check and never crashes the harness.
local UPG = {} -- upgrade tree test constants and helpers (one local: the chunk has a 200-local limit)
-- design doc 4.13 (owner 2026-11-01): "Speed Gain" becomes "Speed", +10 % cruise per tier (placeholder); design doc
-- 4.6 (owner 2026-11-03): the Stamina branch, +10 % stamina per tier, Weight 1 (placeholders)
UPG.BRANCH_ORDER = { "money", "luck", "rollspeed", "turbo", "speed", "walkspeed", "stamina", "inventory" }
UPG.BRANCH_TIERS =
	{ money = 5, luck = 5, rollspeed = 5, turbo = 4, speed = 5, walkspeed = 5, stamina = 5, inventory = 5 }
UPG.BRANCH_NAMES = {
	money = "Money",
	luck = "Luck",
	rollspeed = "Roll Speed",
	turbo = "Turbo",
	speed = "Speed",
	walkspeed = "Walkspeed",
	stamina = "Stamina",
	inventory = "Inventory",
}
UPG.BRANCH_WEIGHTS =
	{ inventory = 1, money = 1, luck = 1.2, rollspeed = 1.5, turbo = 2, speed = 1, walkspeed = 0.5, stamina = 1 }
UPG.BONUS = {
	money = { 0.10, 0.10, 0.10, 0.10, 0.10 }, -- owner 2026-11-03: +10 % per Money tier (was +50 %)
	luck = { 0.50, 0.50, 0.50, 0.50, 0.50 },
	rollspeed = { 0.15, 0.15, 0.15, 0.15, 0.15 },
	speed = { 0.10, 0.10, 0.10, 0.10, 0.10 },
	stamina = { 0.10, 0.10, 0.10, 0.10, 0.10 },
	inventory = { 50, 50, 50, 50, 50 }, -- bag spaces (design doc 4.36)
}
-- Owner 2026-10-27 (spec section 2, design doc "payout and price curves"): NiceRound(150 * Ratio(depth) ^ 1.5 * weight)
-- with depth base prices 150, 4.7k, 97k, 3.1m, 63m, 2.0b, 41b (replaces 150 * 50 ^ (depth - 1) * weight)
UPG.PRICES = {
	money = { 150, 4700, 97000, 3100000, 63000000 },
	luck = { 180, 5700, 120000, 3700000, 76000000 },
	rollspeed = { 230, 7100, 150000, 4600000, 95000000 },
	speed = { 150, 4700, 97000, 3100000, 63000000 },
	walkspeed = { 75, 2400, 49000, 1500000, 32000000 },
	stamina = { 150, 4700, 97000, 3100000, 63000000 }, -- Weight 1, like money and speed
	inventory = { 4700, 97000, 3100000, 63000000, 2000000000 }, -- Weight 1, forks at depth 1
	turbo = { 9500, 6200000, 4000000000, 82000000000 }, -- PriceDepth 2, 4, 6, 7
}
-- Owner, 2026-10-12 (docs/UPGRADE_TREE_SPEC.md section 4; replaces x10/15, x50/25, x100/40, x1000/100)
UPG.TURBO = {
	{ Multi = 50, Every = 50 },
	{ Multi = 200, Every = 200 },
	{ Multi = 500, Every = 500 },
	{ Multi = 1000, Every = 1000 },
}
UPG.WALKSPEED = { 20, 25, 31, 39, 49 }
UPG.ROLL_INTERVALS = { 2.609, 2.268, 2.0, 2.0, 2.0 }
UPG.ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X" }

function UPG.hexDistance(q1, r1, q2, r2)
	local dq, dr = q1 - q2, r1 - r2
	return (math.abs(dq) + math.abs(dr) + math.abs(dq + dr)) / 2
end

function UPG.deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local t = {}
	for k, x in v do
		t[k] = UPG.deepCopy(x)
	end
	return t
end

function UPG.deepEqual(a, b)
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, x in a do
		if not UPG.deepEqual(x, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

function UPG.idSet(ids)
	local s = {}
	for _, id in ids do
		s[id] = true
	end
	return s
end

function UPG.tierIds(branch, n)
	local ids = {}
	for t = 1, n do
		table.insert(ids, branch .. "_" .. t)
	end
	return ids
end

-- Upgrade tree, PHASE 2: the server side (docs/UPGRADE_TREE_DESIGN.md "Phase 2 plan", "Where the effects plug in",
-- "Data and save", "Remote"; owner rules: docs/UPGRADE_TREE_SPEC.md sections 1, 4, 6). Fake players are Folders with a
-- UserId attribute (like `data`, `gacha`, `admin`). The server state the checks read: player.Upgrades (one StringValue
-- per owned tile, Value = id), the attributes BestTrack, TurboCount (rolls since the last turbo roll), TurboEvery,
-- TurboMulti, UpgradesBuyable, and leaderstats.Money. Every service call is pcall-guarded: a missing or erroring
-- function FAILS its check and never crashes the harness. Numbers: the spec tables at the top of the phase 1 block.
UPG.SERVICE_FNS = {
	"Setup",
	"Owned",
	"Buy",
	"Bonuses",
	"RollInterval",
	"Turbo",
	"WalkSpeed",
	"ReachTrack",
	"Snapshot",
	"Apply",
	"Start",
	"SetTrackCount", -- design: Main hands in the real chain length (UpgradeService never requires RaceService)
}
UPG.RICH = 1e9
UPG.SIX_CHARACTERS = { "sea_navigator", "leaf_medic", "leaf_copycat", "db_tyrant", "leaf_hero", "leaf_crow" } -- 6 unique = 2 stat points
UPG.UID = 914300000
UPG.AUTO_ROLL_WATCH = 4 -- s: a rollspeed_5 player's first auto-roll must come at 2 s, the old interval was 3 s

function UPG.upgradesServerChecks(checks, metrics, UpgradeTree)
	local UpgradeService = serverModule("UpgradeService")
	local GachaService = serverModule("GachaService")
	local GachaConfig = sharedModule("GachaConfig")
	local Money = serverModule("MoneyService")
	local RollAnimConfig = sharedModule("RollAnimConfig")
	local RunnerService = serverModule("RunnerService")
	local function flag(name, ok)
		check(checks, name, ok and 1 or 0, 1, ok == true)
	end
	local missing = {}
	if UpgradeService then
		for _, fname in UPG.SERVICE_FNS do
			if type(UpgradeService[fname]) ~= "function" then
				table.insert(missing, fname)
			end
		end
	end
	local apiOk = UpgradeService ~= nil
		and GachaService ~= nil
		and GachaConfig ~= nil
		and Money ~= nil
		and RollAnimConfig ~= nil
		and #missing == 0
		and type(UpgradeService.REMOTE_COOLDOWN) == "number"
	if #missing > 0 then
		metrics.server_missing = table.concat(missing, ",")
	end
	flag("upgrades_server_api_exists", apiOk)
	if not apiOk then
		return
	end
	local cooldown = UpgradeService.REMOTE_COOLDOWN
	-- design "Remote": rate-limited like AllocateStat
	flag(
		"upgrades_remote_cooldown_like_allocate",
		cooldown > 0 and cooldown <= 1 and cooldown == GachaService.REMOTE_COOLDOWN
	)

	local errorCount = 0
	local function try(label, fn, ...)
		local res = table.pack(pcall(fn, ...))
		if not res[1] then
			errorCount += 1
			if errorCount <= 4 then
				metrics["server_error_" .. errorCount] = label .. ": " .. tostring(res[2])
			end
			return false, nil, nil, nil
		end
		return true, res[2], res[3], res[4]
	end
	local function svc(fname, ...)
		return try(fname, UpgradeService[fname], ...)
	end
	local function near(a, b, tol)
		return type(a) == "number" and a == a and math.abs(a - b) <= (tol or 1e-6)
	end
	local function pause()
		task.wait(cooldown + 0.05)
	end

	local cleanup = {}
	local function moneyValue(p)
		local ls = p:FindFirstChild("leaderstats")
		return ls and ls:FindFirstChild("Money")
	end
	local function moneyOf(p)
		local m = moneyValue(p)
		return m and m.Value or nil
	end
	local function setMoney(p, v)
		local m = moneyValue(p)
		if m then
			m.Value = v
		end
	end
	local function fake(name, money)
		UPG.UID += 1
		local p = Instance.new("Folder")
		p.Name = "ServerTestUpg" .. name
		p:SetAttribute("UserId", UPG.UID)
		p.Parent = Workspace
		table.insert(cleanup, p)
		pcall(Money.Setup, p)
		pcall(GachaService.Setup, p)
		svc("Setup", p)
		setMoney(p, money or 0)
		return p
	end
	-- Sorted ids of the StringValues in player.Upgrades ("<bad>" marks a malformed entry).
	local function folderIds(p)
		local f = p:FindFirstChild("Upgrades")
		local ids = {}
		if f then
			for _, v in f:GetChildren() do
				table.insert(ids, (v:IsA("StringValue") and v.Value == v.Name) and v.Name or "<bad>")
			end
		end
		table.sort(ids)
		return ids
	end
	local function joined(list)
		return table.concat(list, ",")
	end
	local function ownedSet(p)
		local ok, set = svc("Owned", p)
		return ok and type(set) == "table" and set or {}
	end
	local function apply(p, saved)
		return svc("Apply", p, saved)
	end
	local function liveTrackCount()
		local ok, chain = pcall(function()
			return TrackRegistry.Chain()
		end)
		return ok and type(chain) == "table" and #chain or 0
	end
	local function treeState(p, trackCount)
		return {
			Owned = ownedSet(p),
			Money = moneyOf(p) or 0,
			BestTrack = p:GetAttribute("BestTrack") or 0,
			TrackCount = trackCount,
		}
	end
	local function treeCount(st)
		local ok, n = pcall(UpgradeTree.BuyableCount, st)
		return ok and n or -1
	end

	local autoHandle = nil
	local function body()
		svc("SetTrackCount", 2)

		-- Timed auto-roll, started first and read at the end: with Roll Speed I-V (2.00 s) the first roll comes at
		-- 2 s, not at the old 3 s (GachaService.StartAutoRoll reads UpgradeService.RollInterval(player)).
		local pAuto = fake("AutoRoll")
		apply(pAuto, { Upgrades = UPG.tierIds("rollspeed", 5) })
		local autoT0, firstRollAt = os.clock(), nil
		local conn = pAuto:GetAttributeChangedSignal("Rolls"):Connect(function()
			firstRollAt = firstRollAt or os.clock()
		end)
		local okAuto, handle = try("StartAutoRoll", GachaService.StartAutoRoll, pAuto)
		autoHandle = okAuto and handle or nil

		-- Setup: one Upgrades folder, attributes at their fresh values (base turbo x30 every 10; x10 before c80e4de)
		local p0 = fake("Setup")
		svc("Setup", p0)
		local folders = 0
		for _, c in p0:GetChildren() do
			if c.Name == "Upgrades" then
				folders += 1
			end
		end
		local f0 = p0:FindFirstChild("Upgrades")
		local setupOk = folders == 1
			and f0 ~= nil
			and f0:IsA("Folder")
			and #f0:GetChildren() == 0
			and p0:GetAttribute("BestTrack") == 0
			and p0:GetAttribute("TurboCount") == 0
			and p0:GetAttribute("TurboEvery") == 10
			and p0:GetAttribute("TurboMulti") == 30 -- c80e4de (was 10)
			and p0:GetAttribute("UpgradesBuyable") == 0
		flag("upgrades_setup_folder_and_attributes", setupOk)
		local okO, owned0 = svc("Owned", p0)
		local n0 = 0
		if okO and type(owned0) == "table" then
			for _, v in owned0 do
				if v == true then
					n0 += 1
				end
			end
		end
		flag("upgrades_owned_start_always", okO and type(owned0) == "table" and owned0.start == true and n0 == 1)

		-- Buy: the price is taken from leaderstats.Money exactly once, the tile is granted
		local pb = fake("Buy", 10000) -- spec section 2 (owner 2026-10-27): money_1 $150, money_2 $4.7k
		local okB, r1 = svc("Buy", pb, "money_1")
		flag("upgrades_buy_ok", okB and r1 == true)
		check(checks, "upgrades_buy_takes_price_once", moneyOf(pb) or -1, 9850, moneyOf(pb) == 9850)
		flag("upgrades_buy_grants_tile", ownedSet(pb).money_1 == true and joined(folderIds(pb)) == "money_1")
		pause()
		local _, r2, why2 = svc("Buy", pb, "money_1")
		flag(
			"upgrades_buy_again_owned_no_charge",
			r2 == false and why2 == "owned" and moneyOf(pb) == 9850 and joined(folderIds(pb)) == "money_1"
		)
		pause()
		local _, r3 = svc("Buy", pb, "money_2")
		check(
			checks,
			"upgrades_buy_next_tier",
			moneyOf(pb) or -1,
			10000 - UPG.PRICES.money[1] - UPG.PRICES.money[2], -- 5150
			r3 == true
				and moneyOf(pb) == 10000 - UPG.PRICES.money[1] - UPG.PRICES.money[2]
				and joined(folderIds(pb)) == "money_1,money_2"
		)
		local pExact = fake("BuyExact", 150)
		local _, rE = svc("Buy", pExact, "money_1")
		check(checks, "upgrades_buy_exact_price", moneyOf(pExact) or -1, 0, rE == true and moneyOf(pExact) == 0)

		-- Every reject leaves Money and the owned tiles exactly as they were
		local function rejects(p, id, wantReason, alt)
			local moneyBefore, tilesBefore = moneyOf(p), joined(folderIds(p))
			local okc, r, why = svc("Buy", p, id)
			local reasonOk = wantReason == nil or why == wantReason or (alt ~= nil and why == alt)
			local good = okc
				and r == false
				and reasonOk
				and moneyOf(p) == moneyBefore
				and joined(folderIds(p)) == tilesBefore
			if not good then
				metrics["reject_" .. tostring(id) .. "_reason"] = tostring(why)
			end
			pause()
			return good
		end
		local pu = fake("RejectUnknown", UPG.RICH)
		flag(
			"upgrades_buy_rejects_unknown",
			rejects(pu, "nope", "unknown")
				and rejects(pu, "money_6", "unknown")
				and rejects(pu, "turbo_5", "unknown")
				and rejects(pu, "", "unknown")
		)
		local po = fake("RejectOwned", UPG.RICH)
		apply(po, { Upgrades = { "luck_1" } })
		flag("upgrades_buy_rejects_owned", rejects(po, "luck_1", "owned"))
		local pl = fake("RejectLocked", UPG.RICH)
		flag(
			"upgrades_buy_rejects_locked",
			rejects(pl, "money_2", "locked") and rejects(pl, "turbo_1", "locked") and rejects(pl, "luck_3", "locked")
		)
		local pm = fake("RejectMoney", 149)
		flag("upgrades_buy_rejects_money", rejects(pm, "money_1", "money") and rejects(pm, "rollspeed_1", "money"))
		-- gate (design "Remote": the reason is "gated"; the UI text "Reach Track N" is accepted too)
		local pg = fake("RejectGated", UPG.RICH)
		apply(pg, { Upgrades = { "money_1", "money_2" }, BestTrack = 0 })
		local gatedOk = rejects(pg, "money_3", "gated", "Reach Track 2")
		svc("ReachTrack", pg, 1)
		gatedOk = gatedOk and rejects(pg, "money_3", "gated", "Reach Track 2")
		svc("ReachTrack", pg, 2)
		local _, rG = svc("Buy", pg, "money_3")
		check(
			checks,
			"upgrades_buy_rejects_gated_until_best_track",
			moneyOf(pg) or -1,
			UPG.RICH - UPG.PRICES.money[3],
			gatedOk and rG == true and moneyOf(pg) == UPG.RICH - UPG.PRICES.money[3] and ownedSet(pg).money_3 == true
		)
		-- non-string ids: refused, no error, nothing changes
		local pn = fake("RejectNonString", UPG.RICH)
		local nonStr = table.pack(nil, 5, true, {}, pn, "start")
		local nonOk = true
		for i = 1, nonStr.n do
			nonOk = rejects(pn, nonStr[i], nil) and nonOk
		end
		flag("upgrades_buy_rejects_non_string_ids", nonOk)
		-- rate limit: a second buy within REMOTE_COOLDOWN is refused, after it the same buy works
		local prl = fake("RateLimit", UPG.RICH)
		local _, ra = svc("Buy", prl, "money_1")
		local _, rb = svc("Buy", prl, "walkspeed_1")
		local limitedOk = ra == true
			and rb == false
			and moneyOf(prl) == UPG.RICH - 150
			and joined(folderIds(prl)) == "money_1"
		pause()
		local _, rc = svc("Buy", prl, "walkspeed_1")
		check(
			checks,
			"upgrades_buy_rate_limited",
			moneyOf(prl) or -1,
			UPG.RICH - 225,
			limitedOk and rc == true and moneyOf(prl) == UPG.RICH - 225
		)

		-- The gate uses the real track count handed in by SetTrackCount: tier IV needs min(3, trackCount)
		svc("SetTrackCount", 10)
		local pt10 = fake("Gate10", UPG.RICH)
		apply(pt10, { Upgrades = UPG.tierIds("money", 3), BestTrack = 2 })
		local gate10 = rejects(pt10, "money_4", "gated", "Reach Track 3")
		svc("SetTrackCount", 2)
		local pt2 = fake("Gate2", UPG.RICH)
		apply(pt2, { Upgrades = UPG.tierIds("money", 3), BestTrack = 2 })
		local _, r4 = svc("Buy", pt2, "money_4")
		flag("upgrades_gate_uses_set_track_count", gate10 and r4 == true and ownedSet(pt2).money_4 == true)

		-- ReachTrack raises BestTrack only upward; junk is ignored
		local pr = fake("ReachTrack")
		svc("ReachTrack", pr, 2)
		local b1 = pr:GetAttribute("BestTrack")
		svc("ReachTrack", pr, 1)
		local b2 = pr:GetAttribute("BestTrack")
		svc("ReachTrack", pr, 3)
		local b3 = pr:GetAttribute("BestTrack")
		check(checks, "upgrades_reach_track_only_up", tonumber(b3) or -1, 3, b1 == 2 and b2 == 2 and b3 == 3)
		local junkReach = table.pack(nil, -1, 0, 0 / 0, {}, true)
		local junkOk = true
		for i = 1, junkReach.n do
			local okj = svc("ReachTrack", pr, junkReach[i])
			junkOk = junkOk and okj and pr:GetAttribute("BestTrack") == 3
		end
		flag("upgrades_reach_track_junk_ignored", junkOk)

		-- Effects per player = the pure UpgradeTree rules on the player's owned set (+ spec values)
		local sets = {
			{},
			UPG.tierIds("rollspeed", 5),
			{ "luck_1", "luck_2", "money_1" },
			{ "rollspeed_1", "turbo_1", "turbo_2", "turbo_3" },
			UPG.tierIds("walkspeed", 4),
			{ "speed_1", "speed_2", "money_5", "retired_tile" },
		}
		local matchBad = 0
		local players = {}
		for i, ids in sets do
			local p = fake("Effects" .. i)
			apply(p, { Upgrades = ids })
			players[i] = p
			local owned = UPG.idSet(ids)
			local _, b = svc("Bonuses", p)
			local _, ri = svc("RollInterval", p)
			local _, tu = svc("Turbo", p)
			local _, ws = svc("WalkSpeed", p)
			local okT, wantB = pcall(UpgradeTree.Bonuses, owned)
			local good = okT
				and UPG.deepEqual(b, wantB)
				and near(ri, UpgradeTree.RollInterval(owned), 1e-9)
				and UPG.deepEqual(tu, UpgradeTree.Turbo(owned))
				and ws == UpgradeTree.WalkSpeed(owned)
			if not good then
				matchBad += 1
			end
		end
		check(checks, "upgrades_effects_match_tree", matchBad, 0, matchBad == 0)
		local _, ri5 = svc("RollInterval", players[2])
		local _, b3s = svc("Bonuses", players[3])
		local _, tu3 = svc("Turbo", players[4])
		local _, ws4 = svc("WalkSpeed", players[5])
		local specOk = near(ri5, 2.0, 0.01)
			and type(b3s) == "table"
			and near(b3s.Luck, 1.00) -- spec table: +50 % per tier
			and near(b3s.Money, 0.10) -- owner 2026-11-03: Money +10 % per tier
			and type(tu3) == "table"
			and tu3.Multi == 500
			and tu3.Every == 500
			and ws4 == 39
		flag("upgrades_effects_spec_values", specOk)
		local bare = Instance.new("Folder")
		bare.Name = "ServerTestUpgBare"
		bare.Parent = Workspace
		table.insert(cleanup, bare)
		local _, bb = svc("Bonuses", bare)
		local _, bri = svc("RollInterval", bare)
		local _, btu = svc("Turbo", bare)
		local _, bws = svc("WalkSpeed", bare)
		local bareOk = type(bb) == "table"
			and near(bb.Money, 0)
			and near(bb.Luck, 0)
			and near(bb.Speed, 0)
			and near(bb.RollSpeed, 0)
			and near(bri, 3)
			and type(btu) == "table"
			and btu.Multi == 30 -- c80e4de (was 10)
			and btu.Every == 10
			and bws == 16
		flag("upgrades_effects_bare_player_base", bareOk)

		-- GachaConfig.Multis(alloc, bonuses): ADDED; the one-argument call is unchanged
		local okM2, m2 = try("Multis2", GachaConfig.Multis, { Luck = 2, Money = 2, Speed = 1 }, {
			Luck = 0.25,
			Money = 0.2,
			Speed = 0.1,
			RollSpeed = 0.5,
		})
		-- Speed +2 % per point (design doc 4.13); Stamina +5 % per point replaces the retired Workshop point (4.19)
		local twoOk = okM2
			and type(m2) == "table"
			and near(m2.Luck, 1.35)
			and near(m2.Money, 1.4)
			and near(m2.Speed, 1.12)
			and near(m2.Stamina, 1)
			and m2.Workshop == nil
		flag("upgrades_multis_bonuses_added", twoOk)
		local okM1, m1 = try("Multis1", GachaConfig.Multis, { Luck = 2, Money = 3, Speed = 1, Stamina = 2 })
		local okM0, m0 = try("Multis0", GachaConfig.Multis, nil)
		local oneOk = okM1
			and type(m1) == "table"
			and near(m1.Luck, 1.10)
			and near(m1.Money, 1.3)
			and near(m1.Speed, 1.02)
			and near(m1.Stamina, 1.1)
			and okM0
			and type(m0) == "table"
			and near(m0.Luck, 1)
			and near(m0.Money, 1)
			and near(m0.Speed, 1)
			and near(m0.Stamina, 1)
		flag("upgrades_multis_one_arg_unchanged", oneOk)

		-- Effects reach GachaService as ADDED percentages with stat points (spec table, +50 % per tier: 2 Luck points
		-- (+10 %) + Luck I-II (+100 %) = 2.10; the spec's "x1.35" example predates the 2026-10-21 table)
		local function withCharacters(name)
			local p = fake(name)
			for _, id in UPG.SIX_CHARACTERS do
				pcall(GachaService.Grant, p, id)
			end
			return p
		end
		local pLuck = withCharacters("GachaLuck")
		pcall(GachaService.Allocate, pLuck, "Luck")
		pcall(GachaService.Allocate, pLuck, "Luck")
		local _, luckBefore = try("Luck", GachaService.Luck, pLuck)
		apply(pLuck, { Upgrades = { "luck_1", "luck_2" } })
		local _, luckAfter = try("Luck", GachaService.Luck, pLuck)
		check(
			checks,
			"upgrades_gacha_luck_added_2_10",
			tonumber(luckAfter) or -1,
			2.10,
			near(luckBefore, 1.10) and near(luckAfter, 2.10)
		)
		local pMoney = withCharacters("GachaMoney")
		pcall(GachaService.Allocate, pMoney, "Money")
		pcall(GachaService.Allocate, pMoney, "Money")
		apply(pMoney, { Upgrades = { "money_1", "money_2" } })
		local _, mm = try("MoneyMulti", GachaService.MoneyMulti, pMoney)
		check(checks, "upgrades_gacha_money_multi_added", tonumber(mm) or -1, 1.4, near(mm, 1.4)) -- 1 + 0.2 + 0.2 (owner 2026-11-03)
		local pSpeed = withCharacters("GachaSpeed")
		pcall(GachaService.Equip, pSpeed, "leaf_copycat") -- SpeedMulti 2 (catalog), never in cruise
		pcall(GachaService.Allocate, pSpeed, "Speed")
		apply(pSpeed, { Upgrades = { "speed_1" } })
		local _, cr = try("Cruise", GachaService.Cruise, pSpeed)
		-- design doc 4.13: cruise = rarity x category x (1 + 0.02 x Speed points + Speed tree tiers' bonus)
		local wantCruise = cruiseOfChar("leaf_copycat") * (1 + 0.02 + 0.10)
		check(checks, "upgrades_gacha_speed_tree_adds_cruise", tonumber(cr) or -1, wantCruise, near(cr, wantCruise))

		-- Turbo through GachaService.Roll: TurboCount counts rolls since the last turbo roll; turbo when
		-- TurboCount + 1 >= Every, then TurboCount = 0; the turbo multi is the tier's Multi
		local pT = fake("TurboBase")
		local seqOk = true
		for k = 1, 10 do
			local okR, _, _, m = try("Roll", GachaService.Roll, pT, Random.new(8100 + k))
			local wantM = k == 10 and 30 or 1 -- base Multi 30 since c80e4de (was 10)
			local wantC = k == 10 and 0 or k
			seqOk = seqOk and okR and m == wantM and pT:GetAttribute("TurboCount") == wantC
		end
		seqOk = seqOk
			and pT:GetAttribute("Rolls") == 10
			and pT:GetAttribute("TurboEvery") == 10
			and pT:GetAttribute("TurboMulti") == 30
		flag("upgrades_turbo_base_every_10_x10", seqOk)
		local pT1 = fake("TurboTier1")
		apply(pT1, { Upgrades = { "rollspeed_1", "turbo_1" }, TurboCount = 48 })
		local attrsT1 = pT1:GetAttribute("TurboEvery") == 50 and pT1:GetAttribute("TurboMulti") == 50
		local _, _, _, ma = try("Roll", GachaService.Roll, pT1, Random.new(8201))
		local ca = pT1:GetAttribute("TurboCount")
		local _, _, _, mb = try("Roll", GachaService.Roll, pT1, Random.new(8202))
		local cb = pT1:GetAttribute("TurboCount")
		flag("upgrades_turbo_tier_1_every_50_x50", attrsT1 and ma == 1 and ca == 49 and mb == 50 and cb == 0)
		local pOver = fake("TurboOver")
		apply(pOver, { Upgrades = {}, TurboCount = 50 })
		local _, _, _, mo = try("Roll", GachaService.Roll, pOver, Random.new(8301))
		flag("upgrades_turbo_count_at_or_over_every_is_turbo", mo == 30 and pOver:GetAttribute("TurboCount") == 0)
		-- the turbo roll really rolls at Luck x tier Multi (Turbo IV: x1000)
		local pT4 = fake("TurboTier4")
		apply(pT4, { Upgrades = { "rollspeed_1", "turbo_1", "turbo_2", "turbo_3", "turbo_4" }, TurboCount = 999 })
		local _, luck4 = try("Luck", GachaService.Luck, pT4)
		local seed, idTurbo, idPlain = nil, nil, nil
		if type(luck4) == "number" then
			for sd = 1, 5000 do
				local a = GachaConfig.Roll(Random.new(sd), luck4 * 1000)
				local b = GachaConfig.Roll(Random.new(sd), luck4)
				if a ~= b then
					seed, idTurbo, idPlain = sd, a, b
					break
				end
			end
		end
		local t4Ok = false
		if seed then
			local _, idA, _, mA = try("Roll", GachaService.Roll, pT4, Random.new(seed))
			local _, idB, _, mB = try("Roll", GachaService.Roll, pT4, Random.new(seed))
			t4Ok = idA == idTurbo
				and mA == 1000
				and idB == idPlain
				and mB == 1
				and pT4:GetAttribute("TurboCount") == 1
				and pT4:GetAttribute("TurboEvery") == 1000
				and pT4:GetAttribute("TurboMulti") == 1000
		end
		flag("upgrades_turbo_tier_4_rolls_at_luck_x1000", t4Ok)
		-- buying a Turbo tier keeps the progress (capped at the new Every - 1) and does not fire a turbo roll
		local pK = fake("TurboKeep", UPG.RICH)
		apply(pK, { Upgrades = { "rollspeed_1" }, TurboCount = 9 })
		local _, rk = svc("Buy", pK, "turbo_1")
		local keepOk = rk == true
			and pK:GetAttribute("TurboCount") == 9
			and pK:GetAttribute("TurboEvery") == 50
			and pK:GetAttribute("TurboMulti") == 50
		local _, _, _, mk = try("Roll", GachaService.Roll, pK, Random.new(8401))
		keepOk = keepOk and mk == 1 and pK:GetAttribute("TurboCount") == 10
		flag("upgrades_turbo_buy_keeps_progress", keepOk)
		local pK2 = fake("TurboKeep2", UPG.RICH)
		apply(pK2, { Upgrades = { "rollspeed_1", "turbo_1" }, TurboCount = 49, BestTrack = 0 })
		local _, rk2 = svc("Buy", pK2, "turbo_2")
		local count2 = pK2:GetAttribute("TurboCount")
		flag(
			"upgrades_turbo_buy_progress_capped_below_every",
			rk2 == true
				and count2 == 49
				and pK2:GetAttribute("TurboEvery") == 200
				and pK2:GetAttribute("TurboMulti") == 200
				and type(count2) == "number"
				and count2 <= 200 - 1
		)

		-- Roll interval: GachaService.WaitAfter(id, emphasized, player) uses UpgradeService.RollInterval(player);
		-- without a player it is unchanged (GachaConfig.ROLL_INTERVAL = 3)
		local extra = RollAnimConfig.ExtraPause(GACHA_SEED[1].Rarity, false)
		local pW2 = fake("WaitAfter2")
		apply(pW2, { Upgrades = { "rollspeed_1", "rollspeed_2" } })
		local _, w5 = try("WaitAfter", GachaService.WaitAfter, GACHA_SEED[1].Id, false, players[2])
		local _, w2 = try("WaitAfter", GachaService.WaitAfter, GACHA_SEED[1].Id, false, pW2)
		local _, w0 = try("WaitAfter", GachaService.WaitAfter, GACHA_SEED[1].Id, false)
		check(
			checks,
			"upgrades_wait_after_uses_roll_interval",
			tonumber(w5) or -1,
			2 + extra,
			near(w5, 2 + extra, 0.01) and near(w2, UPG.ROLL_INTERVALS[2] + extra, 0.01) and near(w0, 3 + extra, 0.01)
		)

		-- UpgradesBuyable (the badge) = UpgradeTree.BuyableCount of the player's state, kept current when Money,
		-- the owned tiles or BestTrack change
		local pBadge = fake("Badge", 0)
		local function badgeIs(p)
			local want = treeCount(treeState(p, 2))
			return p:GetAttribute("UpgradesBuyable") == want, want
		end
		local a0 = badgeIs(pBadge)
		setMoney(pBadge, 160)
		task.wait(0.2)
		local a1, want1 = badgeIs(pBadge)
		check(
			checks,
			"upgrades_buyable_attribute_follows_money",
			tonumber(pBadge:GetAttribute("UpgradesBuyable")) or -1,
			want1,
			a0 and a1 and want1 == 4 -- walkspeed_1, money_1, speed_1, stamina_1 (design doc 4.6, owner 2026-11-03)
		)
		svc("Buy", pBadge, "money_1")
		local a2 = badgeIs(pBadge)
		pause()
		setMoney(pBadge, UPG.RICH)
		task.wait(0.2)
		local a3 = badgeIs(pBadge)
		flag("upgrades_buyable_attribute_follows_tiles", a2 and a3)
		local pBadge2 = fake("Badge2", UPG.RICH)
		apply(pBadge2, { Upgrades = { "money_1", "money_2" } })
		task.wait(0.2)
		local before = pBadge2:GetAttribute("UpgradesBuyable")
		local b4 = badgeIs(pBadge2)
		svc("ReachTrack", pBadge2, 2)
		task.wait(0.2)
		local b5 = badgeIs(pBadge2)
		flag(
			"upgrades_buyable_attribute_follows_best_track",
			b4 and b5 and type(before) == "number" and pBadge2:GetAttribute("UpgradesBuyable") == before + 1
		)

		-- Snapshot / Apply: sorted ids, unknown ids kept, start never saved, junk cleaned, a version-3 save derives
		-- TurboCount = Rolls % 10 and BestTrack 0
		local pS = fake("Snapshot")
		apply(pS, { Upgrades = { "money_2", "luck_1", "old_tile", "money_1" }, BestTrack = 3, TurboCount = 4 })
		local _, snap = svc("Snapshot", pS)
		local wantIds = { "luck_1", "money_1", "money_2", "old_tile" }
		local snapOk = type(snap) == "table"
			and UPG.deepEqual(snap.Upgrades, wantIds)
			and snap.BestTrack == 3
			and snap.TurboCount == 4
			and joined(folderIds(pS)) == joined(wantIds)
			and pS:GetAttribute("BestTrack") == 3
			and pS:GetAttribute("TurboCount") == 4
		flag("upgrades_snapshot_sorted_unknown_kept", snapOk)
		local pC = fake("ApplyClean")
		apply(pC, {
			Upgrades = { "money_2", "luck_1", "money_1", "money_1", "start", 5, true, "old_tile", string.rep("x", 65) },
			BestTrack = 3,
			TurboCount = 4,
		})
		local _, snapC = svc("Snapshot", pC)
		flag("upgrades_apply_cleans_ids", type(snapC) == "table" and UPG.deepEqual(snapC.Upgrades, wantIds))
		apply(pC, { Upgrades = { "speed_1" }, BestTrack = 1, TurboCount = 2 })
		local _, snapR = svc("Snapshot", pC)
		flag(
			"upgrades_apply_replaces_state",
			type(snapR) == "table"
				and UPG.deepEqual(snapR.Upgrades, { "speed_1" })
				and snapR.BestTrack == 1
				and joined(folderIds(pC)) == "speed_1"
		)
		local v3Bad = 0
		for i, c in { { 23, 3 }, { 40, 0 }, { 9, 9 }, { 0, 0 } } do
			local p3 = fake("ApplyV3_" .. i)
			apply(p3, { Version = 3, Money = 5, Rolls = c[1], Cars = { "leaf_copycat" }, Equipped = "starter" })
			local _, s3 = svc("Snapshot", p3)
			if
				type(s3) ~= "table"
				or s3.TurboCount ~= c[2]
				or s3.BestTrack ~= 0
				or not UPG.deepEqual(s3.Upgrades, {})
				or p3:GetAttribute("TurboCount") ~= c[2]
			then
				v3Bad += 1
			end
		end
		check(checks, "upgrades_apply_v3_turbo_from_rolls", v3Bad, 0, v3Bad == 0)
		local junkBad = 0
		local junks = table.pack(nil, "garbage", 12345, { Upgrades = "x", BestTrack = -1, TurboCount = 0 / 0 })
		for i = 1, junks.n do
			local pj = fake("ApplyJunk" .. i)
			local okj = apply(pj, junks[i])
			local _, sj = svc("Snapshot", pj)
			if
				not okj
				or type(sj) ~= "table"
				or not UPG.deepEqual(sj.Upgrades, {})
				or sj.BestTrack ~= 0
				or sj.TurboCount ~= 0
			then
				junkBad += 1
			end
		end
		check(checks, "upgrades_apply_junk_is_defaults", junkBad, 0, junkBad == 0)

		-- Regression (multiplayer): a Buy changes only the buyer. Two players with the same Money and applied state;
		-- A buys money_1, B must be untouched; then B buys luck_1 at once (the cooldown is per player, so A's buy
		-- must not block B) and A must be untouched. Buy is called directly: Remotes.BuyUpgrade.OnServerInvoke
		-- forwards to UpgradeService.Buy and can not be invoked server-side without a real client.
		local function isolationCheck()
			local applied = { Upgrades = { "rollspeed_1" }, BestTrack = 1, TurboCount = 3 }
			local pA = fake("IsoA", UPG.RICH)
			local pB = fake("IsoB", UPG.RICH)
			apply(pA, applied)
			apply(pB, applied)
			task.wait(0.2)
			local function stateOf(p)
				return {
					Money = moneyOf(p),
					Tiles = joined(folderIds(p)),
					BestTrack = p:GetAttribute("BestTrack"),
					TurboCount = p:GetAttribute("TurboCount"),
					Buyable = p:GetAttribute("UpgradesBuyable"),
				}
			end
			local isoB0 = stateOf(pB)
			local _, rA = svc("Buy", pA, "money_1")
			task.wait(0.2)
			local isoB1 = stateOf(pB)
			local aOk = rA == true
				and moneyOf(pA) == UPG.RICH - 150
				and ownedSet(pA).money_1 == true
				and joined(folderIds(pA)) == "money_1,rollspeed_1"
			local bUntouched = UPG.deepEqual(isoB0, isoB1) and ownedSet(pB).money_1 ~= true
			local isoA0 = stateOf(pA)
			local _, rB = svc("Buy", pB, "luck_1")
			task.wait(0.2)
			local isoA1 = stateOf(pA)
			local okP, luckPrice = pcall(UpgradeTree.Price, "luck_1")
			local bOk = rB == true
				and okP
				and moneyOf(pB) == UPG.RICH - luckPrice
				and joined(folderIds(pB)) == "luck_1,rollspeed_1"
			local aUntouched = UPG.deepEqual(isoA0, isoA1) and ownedSet(pA).luck_1 ~= true
			if not (bUntouched and aUntouched) then
				local function show(st)
					return string.format(
						"money=%s tiles=%s best=%s turbo=%s buyable=%s",
						tostring(st.Money),
						st.Tiles,
						tostring(st.BestTrack),
						tostring(st.TurboCount),
						tostring(st.Buyable)
					)
				end
				metrics.iso_b_before, metrics.iso_b_after = show(isoB0), show(isoB1)
				metrics.iso_a_before, metrics.iso_a_after = show(isoA0), show(isoA1)
			end
			flag("upgrades_buy_isolated_between_players", aOk and bUntouched and bOk and aUntouched)
		end
		isolationCheck()

		-- Remotes.BuyUpgrade (RemoteFunction, made by UpgradeService.Start, which Main calls at boot)
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local rf = remotes and remotes:FindFirstChild("BuyUpgrade")
		flag("upgrades_remote_buy_upgrade_exists", rf ~= nil and rf:IsA("RemoteFunction"))

		-- On-foot WalkSpeed (RunnerService): set on spawn and again after a Walkspeed purchase
		if RunnerService and type(RunnerService.OnCharacter) == "function" then
			local pWalk = fake("Walk", UPG.RICH)
			apply(pWalk, { Upgrades = { "walkspeed_1", "walkspeed_2", "walkspeed_3" }, BestTrack = 2 }) -- tier IV gate: min(3, 2 tracks) = 2
			local okWalk, walkCF = try("WalkSpawnCFrame", RunnerService.WalkSpawnCFrame)
			local model, humanoid = newFakeCharacter((okWalk and typeof(walkCF) == "CFrame") and walkCF or CFrame.new())
			model.Name = "ServerTestUpgWalkCharacter"
			table.insert(cleanup, model)
			try("OnCharacter", RunnerService.OnCharacter, pWalk, model)
			task.wait(0.5)
			local onSpawn = humanoid.WalkSpeed
			check(checks, "upgrades_walkspeed_on_spawn", onSpawn, 31, onSpawn == 31) -- spec: 20, 25, 31, 39, 49
			svc("Buy", pWalk, "walkspeed_4")
			task.wait(0.3)
			check(checks, "upgrades_walkspeed_after_buy", humanoid.WalkSpeed, 39, humanoid.WalkSpeed == 39)
		else
			flag("upgrades_walkspeed_on_spawn", false)
		end

		-- the timed auto-roll started at the top
		while os.clock() - autoT0 < UPG.AUTO_ROLL_WATCH and not firstRollAt do
			task.wait(0.1)
		end
		conn:Disconnect()
		local firstWait = firstRollAt and (firstRollAt - autoT0) or -1
		metrics.auto_roll_first_wait = math.floor(firstWait * 1000 + 0.5) / 1000
		check(
			checks,
			"upgrades_auto_roll_uses_roll_interval",
			firstWait,
			"2.0 (< 2.95)",
			okAuto and firstRollAt ~= nil and firstWait >= 2 - 0.05 and firstWait < 3 - 0.05
		)
	end

	local okBody, err = pcall(body)
	if autoHandle then
		pcall(autoHandle.Stop, autoHandle)
	end
	-- the live game's gate must see the real chain length again
	svc("SetTrackCount", liveTrackCount())
	if not okBody then
		check(checks, "upgrades_server_no_error", 0, tostring(err), false)
	end
	metrics.server_call_errors = errorCount
	for _, inst in cleanup do
		inst:Destroy()
	end
end

function Scenarios.upgrades()
	local checks = {}
	local metrics = {}
	local UpgradeTree = sharedModule("UpgradeTree")
	local UpgradeConfig = sharedModule("UpgradeConfig")
	local FN_NAMES = {
		"Tiles",
		"Get",
		"Price",
		"NiceRound",
		"RequiredTrack",
		"CanBuy",
		"BuyableCount",
		"Bonuses",
		"RollInterval",
		"Turbo",
		"WalkSpeed",
	}
	local apiOk = UpgradeTree ~= nil and UpgradeConfig ~= nil and type(UpgradeConfig.Branches) == "table"
	if apiOk then
		for _, fname in FN_NAMES do
			if type(UpgradeTree[fname]) ~= "function" then
				apiOk = false
			end
		end
	end
	check(checks, "upgrades_api_exists", apiOk and 1 or 0, 1, apiOk)
	if not apiOk then
		return result("upgrades", checks, metrics)
	end

	local function flag(name, ok, limit)
		check(checks, name, ok and 1 or 0, limit or 1, ok == true)
	end
	-- pcall wrapper: returns callOk, r1, r2. The first errors are kept in metrics for the report.
	local errorCount = 0
	local function call(fname, ...)
		local res = table.pack(pcall(UpgradeTree[fname], ...))
		if not res[1] then
			errorCount += 1
			if errorCount <= 3 then
				metrics["error_" .. errorCount] = fname .. ": " .. tostring(res[2])
			end
			return false, nil, nil
		end
		return true, res[2], res[3]
	end
	local function near(a, b, tol)
		return type(a) == "number" and a == a and math.abs(a - b) <= (tol or 1e-6)
	end
	local function state(ownedIds, money, best, trackCount)
		return { Owned = UPG.idSet(ownedIds), Money = money, BestTrack = best, TrackCount = trackCount }
	end
	local configBefore = UPG.deepCopy(UpgradeConfig)

	-- Config guard: the data still holds the owner's numbers (spec sections 1, 2, 4; design "Prices").
	local cfgOk = UpgradeConfig.START_ID == "start"
		and UpgradeConfig.BASE_PRICE == 150
		and UpgradeConfig.PRICE_GROWTH == nil -- removed 2026-10-27: prices follow PayoutCurve.Cost
		and UpgradeConfig.GATE_FROM_TIER == 3
		and UpgradeConfig.BASE_ROLL_INTERVAL == 3
		and UpgradeConfig.MIN_ROLL_INTERVAL == 2
		and UpgradeConfig.BASE_WALKSPEED == 16
		and type(UpgradeConfig.BASE_TURBO) == "table"
		and UpgradeConfig.BASE_TURBO.Multi == 30 -- c80e4de (was 10)
		and UpgradeConfig.BASE_TURBO.Every == 10
		and #UpgradeConfig.Branches == #UPG.BRANCH_ORDER
	local configTierTotal = 0
	for i, b in UpgradeConfig.Branches do
		local id = b.Id
		local list = b.Bonus or b.Tiers or b.WalkSpeed
		local n = type(list) == "table" and #list or 0
		configTierTotal += n
		local branchOk = id == UPG.BRANCH_ORDER[i]
			and n == UPG.BRANCH_TIERS[id]
			and b.Name == UPG.BRANCH_NAMES[id]
			and b.Weight == UPG.BRANCH_WEIGHTS[id]
			and (UPG.BONUS[id] == nil or UPG.deepEqual(b.Bonus, UPG.BONUS[id]))
			and (id ~= "turbo" or (UPG.deepEqual(b.Tiers, UPG.TURBO) and UPG.deepEqual(b.PriceDepth, { 2, 4, 6, 7 })))
			and b.Parent == (id == "turbo" and "rollspeed_1" or id == "inventory" and "walkspeed_1" or "start")
			and (id ~= "walkspeed" or UPG.deepEqual(b.WalkSpeed, UPG.WALKSPEED))
		cfgOk = cfgOk and branchOk
	end
	local specTotal = 0
	for _, n in UPG.BRANCH_TIERS do
		specTotal += n
	end
	cfgOk = cfgOk and configTierTotal == specTotal
	check(checks, "upgrades_config_matches_spec", configTierTotal, specTotal, cfgOk)

	-- The expected tile list, built from the config's layout (Origin + tier * Direction, Parent) and the spec's tiers.
	local expected = {}
	local expectedById = {}
	for _, b in UpgradeConfig.Branches do
		local n = UPG.BRANCH_TIERS[b.Id] or 0
		local parent = b.Parent == "start" and { Depth = 0, Q = 0, R = 0 } or expectedById[b.Parent]
		for t = 1, n do
			local e = {
				Id = b.Id .. "_" .. t,
				Branch = b.Id,
				Tier = t,
				Name = UPG.BRANCH_NAMES[b.Id] .. " " .. UPG.ROMAN[t],
				Depth = parent and parent.Depth + t or -1,
				Q = b.Origin[1] + t * b.Direction[1],
				R = b.Origin[2] + t * b.Direction[2],
				Parent = t == 1 and b.Parent or (b.Id .. "_" .. (t - 1)),
			}
			e.PriceDepth = b.PriceDepth and b.PriceDepth[t] or e.Depth
			table.insert(expected, e)
			expectedById[e.Id] = e
		end
	end

	-- Tiles()
	local okTiles, tilesRes = call("Tiles")
	local tiles = (okTiles and type(tilesRes) == "table") and tilesRes or {}
	check(checks, "upgrades_tile_count", #tiles, specTotal, #tiles == specTotal)
	local orderOk, namesOk, fieldsOk, fromConfigOk = #tiles == #expected, #tiles > 0, #tiles > 0, #tiles > 0
	local seenIds, seenHex = {}, {}
	local uniqueOk, notStartOk = #tiles > 0, #tiles > 0
	local byId = {}
	for i, tile in tiles do
		local e = expected[i]
		if type(tile) ~= "table" then
			orderOk, namesOk, fieldsOk, fromConfigOk, uniqueOk = false, false, false, false, false
			continue
		end
		if not e or tile.Id ~= e.Id then
			orderOk = false
		end
		local ee = expectedById[tile.Id]
		if not ee or tile.Name ~= ee.Name then
			namesOk = false
		end
		if
			not ee
			or tile.Branch ~= ee.Branch
			or tile.Tier ~= ee.Tier
			or tile.Depth ~= ee.Depth
			or tile.PriceDepth ~= ee.PriceDepth
			or tile.Parent ~= ee.Parent
		then
			fieldsOk = false
		end
		if not ee or tile.Q ~= ee.Q or tile.R ~= ee.R then
			fromConfigOk = false
		end
		if type(tile.Id) ~= "string" or seenIds[tile.Id] then
			uniqueOk = false
		else
			seenIds[tile.Id] = true
			byId[tile.Id] = tile
		end
		local key = tostring(tile.Q) .. "," .. tostring(tile.R)
		if type(tile.Q) ~= "number" or type(tile.R) ~= "number" or seenHex[key] then
			uniqueOk = false
		end
		seenHex[key] = true
		if tile.Q == 0 and tile.R == 0 then
			notStartOk = false
		end
	end
	flag("upgrades_tile_ids_and_order", orderOk)
	flag("upgrades_tile_names_roman", namesOk)
	flag("upgrades_tile_fields", fieldsOk)
	flag("upgrades_tile_ids_and_hex_unique", uniqueOk)
	flag("upgrades_hex_none_at_start", notStartOk)
	flag("upgrades_hex_positions_from_config", fromConfigOk)

	-- Real tree: tier I touches its Parent (Start, or rollspeed_1 for Turbo), tier n touches tier n-1.
	local tier1Ok, chainOk = #tiles > 0, #tiles > 0
	for _, e in expected do
		local tile = byId[e.Id]
		local parentId = e.Parent
		local pq, pr
		if parentId == "start" then
			pq, pr = 0, 0
		elseif byId[parentId] then
			pq, pr = byId[parentId].Q, byId[parentId].R
		end
		local touches = tile ~= nil
			and type(tile.Q) == "number"
			and type(tile.R) == "number"
			and type(pq) == "number"
			and type(pr) == "number"
			and UPG.hexDistance(tile.Q, tile.R, pq, pr) == 1
		if e.Tier == 1 then
			tier1Ok = tier1Ok and touches
		else
			chainOk = chainOk and touches
		end
	end
	flag("upgrades_hex_tier1_touches_parent", tier1Ok)
	flag("upgrades_hex_tiers_chain", chainOk)
	local turbo1 = byId.turbo_1
	local forkOk = turbo1 ~= nil and turbo1.Parent == "rollspeed_1" and turbo1.Depth == 2
	check(checks, "upgrades_turbo_forks_rollspeed_depth_2", turbo1 and tonumber(turbo1.Depth) or 0, 2, forkOk)

	-- Get
	local getOk = true
	for _, e in expected do
		local okc, t = call("Get", e.Id)
		if not okc or type(t) ~= "table" or t.Id ~= e.Id or t.Q ~= e.Q or t.R ~= e.R or t.Name ~= e.Name then
			getOk = false
		end
	end
	flag("upgrades_get", getOk)
	local getNilOk = true
	local badGet = table.pack("nope", "", "money_0", "money_6", "turbo_5", "Money_1", nil, 5, true, {})
	for i = 1, badGet.n do
		local okc, t = call("Get", badGet[i])
		if not okc or t ~= nil then
			getNilOk = false
		end
	end
	flag("upgrades_get_unknown_nil", getNilOk)

	-- NiceRound: two significant figures.
	local niceOk = true
	for _, c in
		{
			{ 726, 730 },
			{ 1597, 1600 },
			{ 150, 150 },
			{ 7730, 7700 },
			{ 34000, 34000 },
			{ 225, 230 },
			{ 165, 170 },
			{ 495, 500 },
		}
	do
		local okc, v = call("NiceRound", c[1])
		if not okc or v ~= c[2] then
			niceOk = false
		end
	end
	flag("upgrades_nice_round", niceOk)
	-- NiceRound moved to Shared/PayoutCurve (owner 2026-10-27); UpgradeTree.NiceRound stays as an alias
	local PayoutCurve = PAYOUT.module()
	local aliasOk = PayoutCurve ~= nil and type(PayoutCurve.NiceRound) == "function"
	if aliasOk then
		for _, x in { 726, 1597, 225, 4743.4, 97427.9, 0, -5 } do
			local okc, v = call("NiceRound", x)
			local okp, w = pcall(PayoutCurve.NiceRound, x)
			aliasOk = aliasOk and okc and okp and v == w
		end
	end
	flag("upgrades_nice_round_is_payout_curve", aliasOk)

	-- Price: the design table, every tile.
	local priceBad = 0
	for branch, prices in UPG.PRICES do
		for tier, want in prices do
			local okc, p = call("Price", branch .. "_" .. tier)
			if not okc or p ~= want then
				priceBad += 1
			end
		end
	end
	check(checks, "upgrades_price_table", priceBad, 0, priceBad == 0)
	local priceNilOk = true
	local badPrice = table.pack("nope", "money_6", nil, 7, {})
	for i = 1, badPrice.n do
		local okc, p = call("Price", badPrice[i])
		if not okc or p ~= nil then
			priceNilOk = false
		end
	end
	flag("upgrades_price_unknown_nil", priceNilOk)

	-- RequiredTrack: tier >= 3 needs min(tier - 1, trackCount); turbo uses its own tier number.
	local function req(id, tc, want)
		local okc, v = call("RequiredTrack", id, tc)
		return okc and v == want
	end
	local reqLowOk = true
	for _, branch in UPG.BRANCH_ORDER do
		for tier = 1, 2 do
			for _, tc in { 1, 2, 10 } do
				reqLowOk = req(branch .. "_" .. tier, tc, 0) and reqLowOk
			end
		end
	end
	flag("upgrades_required_track_tiers_1_2_ungated", reqLowOk)
	local req3Ok = req("money_3", 1, 1) and req("money_3", 2, 2) and req("luck_3", 10, 2) and req("speed_3", 2, 2)
	flag("upgrades_required_track_tier_3", req3Ok)
	local req45Ok = req("walkspeed_5", 2, 2)
		and req("money_5", 10, 4)
		and req("rollspeed_4", 2, 2)
		and req("rollspeed_4", 10, 3)
		and req("luck_5", 3, 3)
	flag("upgrades_required_track_tiers_4_5", req45Ok)
	local reqTurboOk = req("turbo_1", 10, 0)
		and req("turbo_2", 10, 0)
		and req("turbo_3", 10, 2)
		and req("turbo_3", 1, 1)
		and req("turbo_4", 10, 3)
		and req("turbo_4", 2, 2)
	flag("upgrades_required_track_turbo_own_tier", reqTurboOk)

	-- CanBuy
	local function canBuy(st, id)
		local okc, ok, reason = call("CanBuy", st, id)
		if not okc then
			return "error", "error"
		end
		return ok, reason
	end
	local function isOk(st, id)
		local ok = canBuy(st, id)
		return ok == true
	end
	local function isReason(st, id, want)
		local ok, reason = canBuy(st, id)
		return ok == false and reason == want
	end
	local RICH = 1e9
	local canOk = isOk(state({}, RICH, 0, 2), "money_1")
		and isOk(state({}, RICH, 0, 2), "walkspeed_1")
		and isOk(state({ "luck_1" }, RICH, 0, 2), "luck_2")
		and isOk(state({ "luck_1", "luck_2" }, RICH, 2, 2), "luck_3")
		and isOk(state(UPG.tierIds("speed", 4), RICH, 2, 2), "speed_5")
		and isOk(state(UPG.tierIds("money", 4), RICH, 4, 10), "money_5")
	flag("upgrades_canbuy_ok", canOk)
	local unknownOk = true
	local badBuy = table.pack("nope", "money_6", "turbo_5", "", nil, 5, true, {})
	for i = 1, badBuy.n do
		unknownOk = isReason(state({}, RICH, 10, 10), badBuy[i], "unknown") and unknownOk
	end
	flag("upgrades_canbuy_unknown", unknownOk)
	local ownedOk = isReason(state({ "money_1" }, RICH, 0, 2), "money_1", "owned")
		and isReason(state(UPG.tierIds("luck", 5), RICH, 10, 10), "luck_5", "owned")
	flag("upgrades_canbuy_owned", ownedOk)
	local lockedOk = isReason(state({}, RICH, 0, 2), "money_2", "locked")
		and isReason(state({ "luck_1", "luck_3" }, RICH, 10, 10), "luck_5", "locked")
		and isReason(state({ "speed_1" }, RICH, 10, 10), "speed_3", "locked")
	flag("upgrades_canbuy_locked", lockedOk)
	local gatedOk = isReason(state({ "money_1", "money_2" }, RICH, 0, 2), "money_3", "gated")
		and isReason(state({ "money_1", "money_2" }, RICH, 1, 2), "money_3", "gated")
		and isOk(state({ "money_1", "money_2" }, RICH, 2, 2), "money_3")
		and isReason(state(UPG.tierIds("money", 3), RICH, 2, 10), "money_4", "gated")
		and isOk(state(UPG.tierIds("money", 3), RICH, 3, 10), "money_4")
		and isOk(state(UPG.tierIds("money", 4), RICH, 2, 2), "money_5")
	flag("upgrades_canbuy_gated", gatedOk)
	local boundaryOk = isOk(state({}, 150, 0, 2), "money_1")
		and isReason(state({}, 149, 0, 2), "money_1", "money")
		and isOk(state({}, 75, 0, 2), "walkspeed_1")
		and isReason(state({}, 74, 0, 2), "walkspeed_1", "money")
		and isOk(state({ "luck_1" }, UPG.PRICES.luck[2], 0, 2), "luck_2")
		and isReason(state({ "luck_1" }, UPG.PRICES.luck[2] - 1, 0, 2), "luck_2", "money")
		and isReason(state({}, 0, 0, 2), "rollspeed_1", "money")
	flag("upgrades_canbuy_money_boundary", boundaryOk)
	-- Order of checks: unknown > owned > locked > gated > money.
	local orderCbOk = isReason(state({ "nope" }, 0, 0, 2), "nope", "unknown")
		and isReason(state({ "money_3" }, 0, 0, 2), "money_3", "owned")
		and isReason(state({}, 0, 0, 2), "money_3", "locked")
		and isReason(state({}, 0, 0, 2), "money_2", "locked")
		and isReason(state({ "money_1", "money_2" }, 0, 0, 2), "money_3", "gated")
	flag("upgrades_canbuy_reason_order", orderCbOk)
	local turboLockOk = isReason(state({}, RICH, 10, 10), "turbo_1", "locked")
		and isReason(state({ "money_1", "luck_1", "speed_1" }, RICH, 10, 10), "turbo_1", "locked")
		and isOk(state({ "rollspeed_1" }, RICH, 0, 2), "turbo_1")
		and isOk(state({ "rollspeed_1" }, UPG.PRICES.turbo[1], 0, 2), "turbo_1")
		and isReason(state({ "rollspeed_1" }, UPG.PRICES.turbo[1] - 1, 0, 2), "turbo_1", "money")
		and isReason(state({ "rollspeed_1" }, RICH, 0, 2), "turbo_2", "locked")
	flag("upgrades_canbuy_turbo_needs_rollspeed_1", turboLockOk)

	-- BuyableCount (the UPGRADES badge)
	local function buyable(st, want)
		local okc, n = call("BuyableCount", st)
		return okc and n == want
	end
	flag("upgrades_buyable_count_broke_is_0", buyable(state({}, 0, 0, 2), 0))
	-- design doc 4.6 (owner 2026-11-03): Stamina I ($150) is a 6th tier-I tile off Start (the name keeps "_is_5")
	flag("upgrades_buyable_count_rich_is_5", buyable(state({}, RICH, 0, 2), 6))
	flag("upgrades_buyable_count_turbo_unlocks", buyable(state({ "rollspeed_1" }, RICH, 0, 2), 7))
	local partialOk = buyable(state({}, 100, 0, 2), 1) -- walkspeed_1 ($75) only
		and buyable(state({}, 150, 0, 2), 4) -- + money_1, speed_1, stamina_1
		and buyable(state({ "money_1", "money_2" }, RICH, 0, 2), 5) -- money_3 gated
		and buyable(state({ "money_1", "money_2" }, RICH, 2, 2), 6)
	flag("upgrades_buyable_count_money_and_gate", partialOk)

	-- Bonuses: added percentages, pure sum of what is owned.
	local function bonuses(ids)
		local okc, b = call("Bonuses", UPG.idSet(ids))
		return okc and type(b) == "table" and b or nil
	end
	local function bonusIs(b, want)
		if not b then
			return false
		end
		for _, key in { "Money", "Luck", "Speed", "RollSpeed" } do
			if not near(b[key], want[key] or 0) then
				return false
			end
		end
		return true
	end
	flag("upgrades_bonuses_empty_zero", bonusIs(bonuses({}), {}) and bonusIs(bonuses({ "start" }), {}))
	flag("upgrades_bonuses_luck_1_2_is_1_00", bonusIs(bonuses({ "luck_1", "luck_2" }), { Luck = 1.00 }))
	-- Money +10 % per tier (owner 2026-11-03), Speed +10 % per tier (design doc 4.13)
	local fullOk = bonusIs(bonuses(UPG.tierIds("money", 5)), { Money = 0.50 })
		and bonusIs(bonuses(UPG.tierIds("luck", 5)), { Luck = 2.50 })
		and bonusIs(bonuses(UPG.tierIds("speed", 5)), { Speed = 0.50 })
		and bonusIs(bonuses(UPG.tierIds("rollspeed", 5)), { RollSpeed = 0.75 })
	flag("upgrades_bonuses_added_full_branches", fullOk)
	local sumOk = bonusIs(bonuses({ "luck_3" }), { Luck = 0.50 })
		and bonusIs(bonuses({ "money_2", "money_5", "speed_4" }), { Money = 0.20, Speed = 0.10 })
	flag("upgrades_bonuses_pure_sum_of_owned", sumOk)
	local otherOk = bonusIs(bonuses({ "walkspeed_1", "walkspeed_2", "turbo_1", "nope" }), {})
	flag("upgrades_bonuses_ignore_walkspeed_turbo_unknown", otherOk)

	-- RollInterval: 3 / product(1 + each owned tier's bonus) (compounding, owner 2026-10-22), never below 2.
	local function interval(ids)
		local okc, v = call("RollInterval", UPG.idSet(ids))
		return okc and v or nil
	end
	local base = interval({})
	check(checks, "upgrades_roll_interval_base_3", tonumber(base) or -1, 3, near(base, 3, 0.01))
	local riOk = true
	for k = 1, 5 do
		riOk = near(interval(UPG.tierIds("rollspeed", k)), UPG.ROLL_INTERVALS[k], 0.01) and riOk
	end
	riOk = near(interval({ "rollspeed_3" }), 2.609, 0.01) and riOk
	flag("upgrades_roll_interval_tiers", riOk)
	local floorOk = true
	local minSeen = math.huge
	for mask = 0, 31 do
		local ids = {}
		for t = 1, 5 do
			if bit32.btest(mask, bit32.lshift(1, t - 1)) then
				table.insert(ids, "rollspeed_" .. t)
			end
		end
		local v = interval(ids)
		if type(v) ~= "number" or v < 2 - 1e-9 then
			floorOk = false
		end
		if type(v) == "number" then
			minSeen = math.min(minSeen, v)
		end
	end
	check(checks, "upgrades_roll_interval_never_below_2", minSeen == math.huge and -1 or minSeen, ">= 2", floorOk)

	-- Turbo: highest owned tier wins.
	local function turboIs(ids, multi, every)
		local okc, v = call("Turbo", UPG.idSet(ids))
		return okc and type(v) == "table" and v.Multi == multi and v.Every == every
	end
	flag("upgrades_turbo_base", turboIs({}, 30, 10)) -- base Multi 30 since c80e4de (was 10)
	local turboTiersOk = true
	for k, want in UPG.TURBO do
		turboTiersOk = turboIs(UPG.tierIds("turbo", k), want.Multi, want.Every) and turboTiersOk
	end
	flag("upgrades_turbo_tiers", turboTiersOk)
	local turboHighOk = turboIs({ "turbo_1" }, 50, 50)
		and turboIs({ "turbo_2" }, 200, 200)
		and turboIs({ "turbo_1", "turbo_3" }, 500, 500)
		and turboIs({ "turbo_4" }, 1000, 1000)
		and turboIs({ "rollspeed_1", "luck_5" }, 30, 10)
	flag("upgrades_turbo_highest_owned_wins", turboHighOk)

	-- WalkSpeed: highest owned tier wins.
	local function walkIs(ids, want)
		local okc, v = call("WalkSpeed", UPG.idSet(ids))
		return okc and v == want
	end
	flag("upgrades_walkspeed_base_16", walkIs({}, 16))
	local walkTiersOk = true
	for k, want in UPG.WALKSPEED do
		walkTiersOk = walkIs(UPG.tierIds("walkspeed", k), want) and walkTiersOk
	end
	flag("upgrades_walkspeed_tiers", walkTiersOk)
	flag(
		"upgrades_walkspeed_highest_owned_wins",
		walkIs({ "walkspeed_5" }, 49) and walkIs({ "walkspeed_2", "walkspeed_4" }, 39) and walkIs({ "money_5" }, 16)
	)

	-- Purity: nothing mutates the owned set, the state or the config.
	local owned = UPG.idSet({ "rollspeed_1", "rollspeed_2", "luck_1", "turbo_1", "walkspeed_1", "money_3" })
	local st = { Owned = owned, Money = 5000, BestTrack = 1, TrackCount = 2 }
	local ownedBefore, stBefore = UPG.deepCopy(owned), UPG.deepCopy(st)
	call("Bonuses", owned)
	call("RollInterval", owned)
	call("Turbo", owned)
	call("WalkSpeed", owned)
	call("BuyableCount", st)
	for _, e in expected do
		call("CanBuy", st, e.Id)
	end
	local pureOk = UPG.deepEqual(owned, ownedBefore) and UPG.deepEqual(st, stBefore) and st.Owned == owned
	flag("upgrades_pure_inputs_unchanged", pureOk)
	flag("upgrades_config_unchanged", UPG.deepEqual(UpgradeConfig, configBefore))

	-- Phase 2: the server (UpgradeService, GachaService effects, turbo count, roll interval, save fields)
	UPG.upgradesServerChecks(checks, metrics, UpgradeTree)

	metrics.tiles = #tiles
	metrics.call_errors = errorCount
	return result("upgrades", checks, metrics)
end

-- name: "runner" | "scrap" | "economy" | "hud" | "auto_toggle" | "spawn_area" | "gacha" | "index" | "npc" | "bank" | "multiplayer" | "admin" | "roll_anim" | "upgrades" | "track:<Track>"
-- Scenarios that test stamina itself: they run on the real stamina (docs/TEAM_AND_STAMINA_SPEC.md "Tests").
local STAMINA_SCENARIOS = {
	team = true,
	stamina = true,
	team_bonus = true,
	sidekicks = true,
	boss_event = true,
	relics = true,
	awakening = true, -- its run_stamina section measures the stars' share of a run's seconds
	stars = true, -- its run_stamina section measures the Copies stars' share of a run's seconds (design doc 4.53)
}
function Scenarios.Run(name)
	local trackTest = string.match(name, "^track:(.+)$")
	if trackTest then
		return Scenarios.track(trackTest)
	end
	local fn = Scenarios[name]
	if type(fn) ~= "function" or name == "Run" or name == "track" then
		return result(name, { { name = "scenario_exists", value = 0, limit = 1, pass = false } }, {})
	end
	-- Team-of-3 stamina (design doc 4.3) ends every NPC run by exhaustion (a Common tires in ~13.5 s). Scenarios
	-- not about stamina get untiring stamina through the StaminaSeconds seam; a run that passes its own keeps it.
	local race = not STAMINA_SCENARIOS[name] and serverModule("RaceService")
	if not race or type(race.NewRun) ~= "function" then
		return fn()
	end
	local origNewRun = race.NewRun
	race.NewRun = function(runner, raceRoute, p, options)
		options = table.clone(options or {})
		options.StaminaSeconds = options.StaminaSeconds or { 1e6, 1e6, 1e6 }
		return origNewRun(runner, raceRoute, p, options)
	end
	local ok, res = pcall(fn)
	race.NewRun = origNewRun
	if not ok then
		error(res, 0)
	end
	return res
end

-- Phase-two tests stay in their own module so existing collaborator checks remain intact.
local Phase2Tests = require(script.Parent.Phase2Tests)
Scenarios.weather = Phase2Tests.weather
Scenarios.weather_variant_models = Phase2Tests.weather_variant_models
Scenarios.rebirth = Phase2Tests.rebirth
Scenarios.daily_login = Phase2Tests.daily_login
Scenarios.checkpoints = Phase2Tests.checkpoints
-- docs/TEAM_AND_STAMINA_SPEC.md "Tests" (c1): team of 3, stamina, swap, run end by exhaustion
Scenarios.team = require(script.Parent.StaminaTests).team
Scenarios.stamina = require(script.Parent.StaminaTests).stamina
Scenarios.team_bonus = require(script.Parent.StaminaTests).team_bonus -- design doc 4.8 (c2)
Scenarios.powerups = require(script.Parent.PowerUpTests).powerups -- design doc 4.44, docs/POWERUP_SPEC.md
-- docs/LEADERBOARD_SPEC.md section 4 retired: leaderboards removed from the plaza (design doc 4.16, owner 2026-11-01)
Scenarios.duel = require(script.Parent.DuelTests).duel -- docs/DUEL_SPEC.md section 4
Scenarios.shop_purchases = require(script.Parent.ShopPurchaseTests).shop_purchases -- docs/SHOP_PURCHASES_SPEC.md
Scenarios.environment = require(script.Parent.EnvironmentTests).environment -- docs/BIOME_DRESSING_SPEC.md
Scenarios.biome_audio = require(script.Parent.EnvironmentTests).biome_audio -- BIOME_ENVIRONMENT_SPEC 6, AUDIO_SPEC 4.6
Scenarios.music_state = require(script.Parent.MusicStateTests).music_state -- AUDIO_SPEC 5: slot priority, licensed then fallback
Scenarios.music_stings = require(script.Parent.MusicStateTests).music_stings -- AUDIO_SPEC 5: stings after Rebirth, MetaAscension, DuelWin
-- docs/BIOME_ENVIRONMENT_SPEC.md section 10 (on demand, TestConfig.OnDemand)
do
	local env = require(script.Parent.EnvironmentTests)
	Scenarios.terrain_built = env.terrain_built
	Scenarios.zone_switch = env.zone_switch
	Scenarios.server_lighting_unchanged = env.server_lighting_unchanged
	Scenarios.assets_ip = env.assets_ip
	Scenarios.tunnel_clear = env.tunnel_clear
end
-- docs/W2_RENDER_AUDIT.md: nothing shows through a road (on demand, TestConfig.OnDemand)
Scenarios.road_surface_clear = require(script.Parent.RoadSurfaceTests).road_surface_clear
Scenarios.passes = require(script.Parent.MonetizationTests).passes -- docs/MONETIZATION_SPEC.md
Scenarios.odds = require(script.Parent.MonetizationTests).odds
Scenarios.bag = require(script.Parent.MonetizationTests).bag -- docs/BAG_AND_AUTOSELL_SPEC.md
Scenarios.bag_room = require(script.Parent.BagRoomTests).bag_room -- the UI harness's bag room (BUGS.md ui-bagfull-fixture-shared-roster)
Scenarios.bag_world = require(script.Parent.BagWorldTests).bag_world -- the bag counts this world's cast only (BAG_AND_AUTOSELL_SPEC, owner 2026-12-21)
Scenarios.squad = require(script.Parent.SquadTests).squad -- docs/SQUAD_BONUS_SPEC.md (design doc 4.50)
Scenarios.gifting = require(script.Parent.GiftTests).gifting
Scenarios.gift_mailbox = require(script.Parent.GiftTests).gift_mailbox
Scenarios.slot_items = require(script.Parent.SlotItemTests).slot_items -- design doc 4.13 per-slot aura / trail (u4)
Scenarios.gems = require(script.Parent.GemTests).gems -- design doc 4.35, docs/SIDEKICK_SPEC.md "Gems"
Scenarios.npc_weather_cap = require(script.Parent.GemTests).npc_weather_cap -- design doc 4.49 "Night Race cap" (CORE-02, ECON-02)
Scenarios.sidekicks = require(script.Parent.SidekickTests).sidekicks -- design doc 4.36, docs/SIDEKICK_SPEC.md
Scenarios.sidekick_rotation = require(script.Parent.SidekickRotationTests).sidekick_rotation -- design doc 4.36 rotation
Scenarios.sidekick_follow = require(script.Parent.SidekickFollowTests).sidekick_follow -- design doc 4.36, SIDEKICK_SPEC "Display"
Scenarios.sidekick_pity = require(script.Parent.SidekickPityTests).sidekick_pity -- design doc 4.36 "Summon pity"
Scenarios.sidekick_pity_odds = require(script.Parent.SidekickPityTests).sidekick_pity_odds -- design doc 6 "Pity odds on every surface"
Scenarios.sidekick_tutorial = require(script.Parent.SidekickTutorialTests).sidekick_tutorial -- design doc 4.36 free summon
Scenarios.relics = require(script.Parent.RelicTests).relics -- design doc 4.38, docs/RELIC_SPEC.md
Scenarios.boss_arena = require(script.Parent.BossArenaTests).boss_arena -- design doc 4.37, docs/BOSS_EVENT_SPEC.md "Arena"
-- design doc 4.37 "Big Raga's sky arena, B", BOSS_EVENT_SPEC "Sky arena B" (owner 2026-11-30): his arena as late meshes
Scenarios.boss_raga_arena_b = require(script.Parent.BossArenaTests).boss_raga_arena_b
-- design doc 4.37, docs/BOSS_EVENT_SPEC.md: the event server (b5)
Scenarios.boss_paid = require(script.Parent.BossPaidTests).boss_paid -- docs/BOSS_EVENT_SPEC.md "Paid spawn" (b9)
Scenarios.boss_event = require(script.Parent.BossEventTests).make({ newFakeCharacter = newFakeCharacter }).boss_event
-- docs/BOSS_EVENT_SPEC.md "Boss and attacks": pose data, timing and rise, client visuals only (b7b)
Scenarios.boss_anim = require(script.Parent.BossAnimTests).boss_anim
-- design doc 4.37 "Second boss", docs/BOSS_EVENT_SPEC.md "The Elf Mage": the second boss (boss-mage T1). No new local here.
Scenarios.boss_mage_event = require(script.Parent.BossMageTests).make().boss_mage_event
Scenarios.boss_mage_arena = require(script.Parent.BossMageTests).make().boss_mage_arena
Scenarios.boss_mage_anim = require(script.Parent.BossMageTests).make().boss_mage_anim
-- design doc 4.37 "Third boss", docs/BOSS_EVENT_SPEC.md "The Golden King": the third boss (boss-king k7). No new local here.
Scenarios.boss_king_event = require(script.Parent.BossKingTests).make().boss_king_event
Scenarios.boss_king_arena = require(script.Parent.BossKingTests).make().boss_king_arena
Scenarios.boss_king_anim = require(script.Parent.BossKingTests).make().boss_king_anim
-- design doc 4.37, docs/BOSS_EVENT_SPEC.md "Boss and attacks": Sidekick attack pose data against the approved key frames (b7d)
Scenarios.sidekick_attacks = require(script.Parent.SidekickAttackTests).sidekick_attacks
-- design doc 7 "Join size": the big client-only modules are not sent at join, the first boss event publishes them
Scenarios.late_data = require(script.Parent.LateDataTests).late_data
Scenarios.race_progress_map = require(script.Parent.RaceProgressTests).race_progress_map
-- design doc 4.25 "Build after join" (owner 2026-11-10): Tracks 6-10 after join, nearest first, hold until built
Scenarios.track_loading = require(script.Parent.TrackLoadTests).track_loading
-- docs/CHARACTER_GACHA_SPEC.md "Tests": the 44-character cast plus the event-only characters
Scenarios.catalog = require(script.Parent.CatalogTests).catalog
-- design doc 4.47: per-world roll pools, Sidekick sets and cruise; World 1 unchanged
Scenarios.world2_cast = require(script.Parent.World2CastTests).world2_cast
Scenarios.world2_welcome = require(script.Parent.World2WelcomeTests).world2_welcome -- WORLD2_SPEC "Welcome"
Scenarios.badges = require(script.Parent.BadgeTests).badges -- design doc 4.51, docs/BADGES_SPEC.md
Scenarios.ascension = require(script.Parent.AscensionTests).ascension -- design doc 4.52, docs/ASCENSION_SPEC.md
Scenarios.ascension_perks = require(script.Parent.AscensionPerkTests).ascension_perks -- design doc 4.52 perk list (owner 2026-12-16), ASCENSION_SPEC 11
Scenarios.audio_settings = require(script.Parent.AudioSettingsTests).audio_settings -- design doc 4.58 saved sliders, AUDIO_SPEC 6, SAVE_SPEC v22
Scenarios.audio_sound_groups = require(script.Parent.AudioSettingsTests).audio_sound_groups -- design doc 4.58, AUDIO_SPEC 2: Get, buses, Apply, Duck
Scenarios.analytics = require(script.Parent.AnalyticsTests).analytics -- design doc 7 "Analytics", docs/ANALYTICS_SPEC.md
-- design doc 4.46 "neon dojo trim" (2026-12-08), UPGRADE_TREE_SPEC section 5 "Colours"
Scenarios.upgrade_tree_look = require(script.Parent.UpgradeLookTests).upgrade_tree_look
Scenarios.ascension_ui = require(script.Parent.AscensionUiTests).ascension_ui -- design doc 4.52 Ascension UI (ASCENSION_SPEC 9), offline half
Scenarios.relay_ui = require(script.Parent.RelayUiTests).relay_ui -- design doc 4.57 relay lobby UI (RELAY_SPEC 7), offline half
Scenarios.ghost_race = require(script.Parent.GhostRaceTests).ghost_race -- design doc 4.54, docs/GHOST_RACE_SPEC.md
Scenarios.event_drops = require(script.Parent.EventDropTests).event_drops -- design doc 4.55, WEATHER_EVENTS_SPEC "Event drops"
Scenarios.relay = require(script.Parent.RelayTests).relay -- design doc 4.57, docs/RELAY_SPEC.md (server half)
Scenarios.fix_pass = require(script.Parent.FixPassTests).fix_pass -- the UI fix pass (started by the owner 2026-12-08), offline half
Scenarios.index_card_fit = require(script.Parent.IndexCardFitTests).index_card_fit -- the Index card name at 13 px (BUGS index-card-name-width)
Scenarios.index_card_pages_fit = require(script.Parent.IndexCardPagesTests).index_card_pages_fit -- Sidekick / Relic cards at 13 px (BUGS index-sidekick-relic-card-name-width)
Scenarios.boss_hud_fit = require(script.Parent.BossHudFitTests).boss_hud_fit -- the boss Team HUD at 13 px (BOSS_EVENT_SPEC "Team HUD", BUGS boss-prep-text-fits)
Scenarios.duel_band = require(script.Parent.DuelBandTests).duel_band -- the duel panels in the shared band (DUEL_SPEC 3, owner 2026-12-21)
Scenarios.boss_guide = require(script.Parent.BossGuideTests).boss_guide -- docs/BOSS_GUIDE_SPEC.md
Scenarios.world2_team = require(script.Parent.World2TeamTests).world2_team -- design doc 4.47 Team of 3 in World 2 and its migration
-- deliverables w2-summon, w2-boss: Summon gives this place's Sidekick set with shared pity; boss models are in the place
Scenarios.world2_summon = require(script.Parent.World2ProofTests).world2_summon
Scenarios.boss_models_placed = require(script.Parent.World2ProofTests).boss_models_placed
Scenarios.awakening = require(script.Parent.AwakeningTests).awakening -- design doc 4.47 Awakening, WORLD2_SPEC "Awakening"
Scenarios.stars = require(script.Parent.StarsTests).stars -- design doc 4.53 Copies stars, docs/STARS_SPEC.md
Scenarios.stars_ui = require(script.Parent.StarsTests).stars_ui -- design doc 4.53, STARS_SPEC 3 texts (drawn: Studio ui_stars)
Scenarios.run_styles = require(script.Parent.RunStylesTests).run_styles -- design doc 4.56, CHARACTER_GACHA_SPEC "Series run styles"
Scenarios.world2_rewards = require(script.Parent.World2RewardsTests).world2_rewards -- design doc 4.47 World 2 rewards
Scenarios.world2_skies = require(script.Parent.World2SkyTests).world2_skies -- WORLD2_SPEC "Track skies" (owner question 33)
Scenarios.world2_lighting = require(script.Parent.World2LightingTests).world2_lighting -- WORLD2_SPEC "Track lighting", brighter tracks
Scenarios.w2_mesh_turn = require(script.Parent.World2MeshTurnTests).w2_mesh_turn -- WORLD2_SPEC "Blender first", import turn
-- WORLD2_SPEC "Track effects (draft, owner approval pending)": off by default, World 2 only, budget caps
Scenarios.track_fx = require(script.Parent.TrackFxTests).track_fx
Scenarios.harness_save = require(script.Parent.HarnessSaveTests).harness_save -- design doc 4.24 "Harness saves"
-- docs/OWNER_QUESTIONS.md "2026-11-24 w2-cast in game" item 1 (proposed): another world's models load on demand (Server/CharacterModelService)
Scenarios.character_models = require(script.Parent.CharacterModelTests).character_models
-- Saved-data audit 2026-11-29 (D-01 to D-08, D-11): session-locked saves through UpdateAsync (design doc section 3).
-- save_close and save_records drive lune mock seams: offline only, the Studio harness reports them as SKIP
-- (TestConfig.OfflineOnly).
Scenarios.save_close = require(script.Parent.SaveCloseTests).save_close
Scenarios.save_records = require(script.Parent.SaveCloseTests).save_records
Scenarios.gift_stale_pending = require(script.Parent.GiftTests).gift_stale_pending
-- docs/WORLDS_SPEC.md section 1: on-demand cruise speed probe for RaceConfig.MAX_CRUISE (TestConfig.OnDemand)
Scenarios.speed_probe = require(script.Parent.SpeedProbeTests).speed_probe
-- docs/PANEL_ART_GIFTING_SPEC.md: cosmetic effects on the runner, no mass/controls change, equip preserved
Scenarios.runner_effects = require(script.Parent.RunnerEffectTests).make({
	newFakeCharacter = newFakeCharacter,
	clearSpawnOfRealPlayers = clearSpawnOfRealPlayers,
})
-- Lifecycle and concurrency audits 2026-11-29 (LC-03..LC-10, C-03, C-04, C-08, C-09), red first: failures stay isolated, nobody
-- is left frozen or invisible, per-player state is released. No new local here.
do
	local lifecycle = require(script.Parent.LifecycleAuditTests).make({
		newFakeCharacter = newFakeCharacter,
		clearSpawnOfRealPlayers = clearSpawnOfRealPlayers,
	})
	Scenarios.player_tables_released_on_leave = lifecycle.player_tables_released_on_leave -- LC-03
	Scenarios.runner_state_stays_forgotten = lifecycle.runner_state_stays_forgotten -- C-08
	Scenarios.load_apply_error_fails_cleanly = lifecycle.load_apply_error_fails_cleanly -- LC-04
	Scenarios.late_track_error_releases_hold = lifecycle.late_track_error_releases_hold -- LC-05
	Scenarios.boot_isolates_failed_step = lifecycle.boot_isolates_failed_step -- LC-06
	Scenarios.boss_tick_isolates_member_error = lifecycle.boss_tick_isolates_member_error -- LC-07
	Scenarios.auto_roll_survives_roll_error = lifecycle.auto_roll_survives_roll_error -- LC-08
	Scenarios.shop_state_kept_until_leave_save = lifecycle.shop_state_kept_until_leave_save -- LC-09 / C-10
	Scenarios.failed_start_puts_avatar_back = lifecycle.failed_start_puts_avatar_back -- LC-10
	Scenarios.pad_start_waits_for_load = lifecycle.pad_start_waits_for_load -- C-03
	Scenarios.run_end_restores_slot1 = lifecycle.run_end_restores_slot1 -- C-04
	Scenarios.showdown_survives_previous_run = lifecycle.showdown_survives_previous_run -- C-09
end
-- audit 2026-11-29 T-01 (docs/audit/2026-11-29/tests.md): every remote handler called with a loading player and junk
-- arguments (offline; Studio checks the remotes exist). No new chunk-level local.
do
	Scenarios.remote_guards = require(script.Parent.RemoteGuardTests).remote_guards
end
-- Audit fixes 2026-11-20 (commit c80e4de, design doc 4.2 and 4.3): kept rolls fill empty Team slots; Auto restarts after
-- an exhausted run. No new local here.
do
	local auditFix = require(script.Parent.AuditFixTests).make({
		newFakeCharacter = newFakeCharacter,
		clearSpawnOfRealPlayers = clearSpawnOfRealPlayers,
	})
	Scenarios.team_fill = auditFix.team_fill
	Scenarios.auto_restart = auditFix.auto_restart
end
-- Security audit 2026-11-29 (full-audit fa-sec), S-01 to S-15 less S-05, S-10, S-14 (in BossEventTests and GiftTests), plus
-- U05's server side; rulings 2026-11-30. The server refuses what an exploiter's client sends. Red first. No new local here.
do
	local security = require(script.Parent.SecurityAuditTests).make({
		newFakeCharacter = newFakeCharacter,
		clearSpawnOfRealPlayers = clearSpawnOfRealPlayers,
	})
	Scenarios.passes_finished_signal_needs_ownership = security.passes_finished_signal_needs_ownership
	Scenarios.equip_mid_run_keeps_slot_cruise = security.equip_mid_run_keeps_slot_cruise
	Scenarios.boss_gear_locked_in_event = security.boss_gear_locked_in_event
	Scenarios.gift_forged_cancel_keeps_route = security.gift_forged_cancel_keeps_route
	Scenarios.gift_pending_prepare_no_write = security.gift_pending_prepare_no_write
	Scenarios.bag_sell_many_refuses_dictionary = security.bag_sell_many_refuses_dictionary
	Scenarios.duel_target_free_while_picking = security.duel_target_free_while_picking
	Scenarios.duel_countdown_forfeit_no_win = security.duel_countdown_forfeit_no_win -- S-09, design doc 4.49
	Scenarios.duel_pick_cancel = security.duel_pick_cancel -- U05 (server side), design doc 4.49
	Scenarios.duel_held_target_and_target_left = security.duel_held_target_and_target_left -- design doc 4.49 (owner 2026-11-30)
	-- S-12, an Edit-mode manual run only (lead 2026-12-21, L20d): it reads Script.Source, which needs plugin security, so
	-- no Play harness list can run it and it is in no TestConfig list. Its rule is checked offline on every full suite run by
	-- tools/lune/harness_guard_check. Run it by hand from an Edit-mode command: require ServerTest.Scenarios, then
	-- .harness_scripts_guard_studio().
	Scenarios.harness_scripts_guard_studio = security.harness_scripts_guard_studio
	Scenarios.boss_dodge_huge_index_refused = security.boss_dodge_huge_index_refused
	Scenarios.auto_toggle_burst_limited = security.auto_toggle_burst_limited
end
-- docs/WORLD_REDESIGN_SPEC.md sections 1, 2 and 7: the placeholder anime runner and the car scrap list
Scenarios.runner = require(script.Parent.RunnerTests).runner
Scenarios.scrap = require(script.Parent.RunnerTests).scrap
-- docs/WORLD_REDESIGN_SPEC.md 4.2 "Redrafted spawn pieces" (owner 2026-11-25): guards, and what waits on demand
Scenarios.plaza_build = require(script.Parent.PlazaBuildTests).plaza_build
-- docs/BUGS.md w2-dark-props: a textureless World 2 mesh is not tinted by the part's default grey
Scenarios.biome_mesh_color = require(script.Parent.BiomeMeshColorTests).biome_mesh_color
Scenarios.plaza_build_pending = require(script.Parent.PlazaBuildTests).plaza_build_pending
-- docs/BUGS.md w2-sendback-stale-team: a player sent back from World 2 keeps its stored World 2 team
Scenarios.world2_sendback = require(script.Parent.World2SendBackTests).world2_sendback
-- docs/BUGS.md admin-ranklookup-yield: a failed group rank lookup holds, checks at once share one lookup
Scenarios.admin_rank = require(script.Parent.AdminRankTests).admin_rank
-- the spawn pieces' code: nothing new before their upload, each piece once after it
Scenarios.plaza_pieces = require(script.Parent.PlazaPiecesTests).plaza_pieces
-- the Sakura Dojo Hub (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub", WORLD_REDESIGN_SPEC 4.5 "Tests"): red until the
-- build lands (contract: docs/HUB_BUILD_CONTRACT.md)
do
	local hub = require(script.Parent.HubTests)
	Scenarios.hub_layout = hub.hub_layout
	Scenarios.hub_leaderboards = hub.hub_leaderboards
	Scenarios.hub_pedestals = hub.hub_pedestals
	Scenarios.hub_altar_court = hub.hub_altar_court
	Scenarios.hub_altar_eligibility = hub.hub_altar_eligibility
	Scenarios.hub_boss_gate_eligibility = hub.hub_boss_gate_eligibility
	Scenarios.hub_items_prompt = hub.hub_items_prompt
	Scenarios.hub_quests_prompt = hub.hub_quests_prompt
	Scenarios.hub_road_clearance = hub.hub_road_clearance
	Scenarios.hub_rim_natural = hub.hub_rim_natural
	Scenarios.hub_lights = hub.hub_lights -- WRS 4.5 "Budgets": 24 lights within 256 of the spawn
	Scenarios.hub_dressing = hub.hub_dressing -- design doc 4.43 items 7, 9: the dressing kit's copies
	-- remodel draft 3 (owner 2026-12-02, design doc 4.43 item 12, WRS 4.5 "Remodel draft 3"; red until the build lands)
	Scenarios.hub_paths = hub.hub_paths -- stone paths: every front paved and connected, the World Portal's 12-wide road
	Scenarios.hub_terraces = hub.hub_terraces -- planted terraces: wall faces and stairs
	Scenarios.hub_altar_gates = hub.hub_altar_gates -- the gate ring round the Summon altar court
end
-- docs/WORLD_REDESIGN_SPEC.md sections 3, 5 and 7: the world layout (Dojos removed, design doc 4.43)
do
	local world = require(script.Parent.WorldTests).make({
		newFakeCharacter = newFakeCharacter,
		partPoly = spawnPartPoly,
		polySeparation = spawnPolySeparation,
	})
	Scenarios.world_layout = world.world_layout
	Scenarios.world_travel = world.world_travel -- design doc 4.47 travel guard and freeze (audit 2026-11-24)
	Scenarios.world_travel_freeze = world.world_travel_freeze -- review of 8557dcf: nothing earned lost mid-trip
	Scenarios.biome_runtime = world.biome_runtime -- mesh timeout, retry and shadow flag; build yield; draft lamps
	Scenarios.world_arrival = world.world_arrival -- design doc 4.47: a non-admin in World 2 goes back while locked
	Scenarios.world_travel_review = world.world_travel_review -- review of 3258513: arrival carry, hung trip, rank
	Scenarios.world_gate_rule = world.world_gate_rule -- design doc 4.47: CanEnter (admins, GATE_OPEN, Track 10, rebirth 5)
	-- docs/TRACKS_AND_BIOMES_SPEC.md "Build order and tests" step 1 (a table, so Scenarios.Run never runs it)
	Scenarios._trackChain = require(script.Parent.TrackChainTests).make({
		partPoly = spawnPartPoly,
		polySeparation = spawnPolySeparation,
	})
end

-- Rules audit 2026-11-29 (docs/audit/2026-11-29/rules.md), kinds e and f: red until the fixes land.
do
	local rulesAudit = require(script.Parent.RulesAuditTests).make({})
	Scenarios.rules_audit_names = rulesAudit.rules_audit_names -- CORE-03, SIDE-02, CORE-04
	Scenarios.rules_audit_arith = rulesAudit.rules_audit_arith -- CORE-06/07/08, ECON-08/11/15, SIDE-04, W2-03/04
	Scenarios.rules_audit_boss = rulesAudit.rules_audit_boss -- BOSS-01, BOSS-02
end

-- Exact big Money and Gems, a prototype behind Shared/BigMoney.LIVE = false (docs/BIG_MONEY_DESIGN.md).
do
	local bigMoney = require(script.Parent.BigMoneyTests)
	Scenarios.bigmoney = bigMoney.bigmoney
	Scenarios.bigmoney_service = bigMoney.bigmoney_service
	Scenarios.bigmoney_live = bigMoney.bigmoney_live -- rules_audit_arith with LIVE forced on
end

-- The Summon altar's motion and the hub's stall motions (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" item 9; offline:
-- tools/lune/altar_motion_test, since the server mock mounts no src/client)
Scenarios.altar_motion = require(script.Parent.AltarMotionTests).altar_motion

return Scenarios
