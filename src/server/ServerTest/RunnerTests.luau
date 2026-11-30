--!nonstrict
-- BRIEF: docs/WORLD_REDESIGN_SPEC.md (owner 2026-10-28), design doc sections 4.1 and 4.10. Written by test-writer
-- BEFORE the runner exists; never loosen a limit to make it pass.
-- `runner` (section 2 + 7): every player's character and every NPC rival is a blocky humanoid rig (Head, Torso,
--   2 arms, 2 legs) with no wheels / VehicleSeat / suspension, anchored and moved by RaceService along the race path:
--   upright (up Y >= 0.999) on every track at a normal (Epic) and a max (Secret) character cruise, on the path
--   (deviation <= PhysicsTargets.race.MaxPathDeviation), at exactly its cruise speed from the first second, every pad
--   paid once. A BillboardGui shows the character's name (finite MaxDistance; an NPC has none, its indicator is on the
--   client, design doc 4.26). Auras and trails attach to the Torso.
-- `scrap` (section 1 + 7): no CarFactory / CarPhysics / CarConfig, no VehicleSeat or wheel parts, no car assets
--   (RacingGarage, RaceStartPavilion, CarModels), no car-only PhysicsTargets, no `Cars` collision group (`Runners`).
-- Test seam (not named by the spec): Shared/RunnerFactory.build(characterId) -> Model (PrimaryPart set), the body
-- RaceService.NewRun runs, as CarFactory.build was.
--
-- SMOOTH-MOTION CONTRACT (owner 2026-10-28, spec section 2; replaces the IVS `rail_never_snaps` check). The server's
-- anchored rig is the exact authoritative pose; clients interpolate the visible runner from what the server publishes.
-- Server (RaceService, every run), checked by `runner_<normal|max>_publishes_*` below:
--   * Attributes on the runner model (the Model passed to RaceService.NewRun; replicates to every client):
--       RunRoute    string  name of a Folder in ReplicatedStorage.RunRoutes that holds the run's route path:
--                           packed (audit PERF-10, owner 2026-11-30: at most 1 + waypoints / 256 replicated
--                           instances per route): attributes Count = n waypoints and Chunks = k, and k StringValues
--                           named "1".."k"; chunk j holds waypoints (j-1)*256+1 .. min(j*256, n) of
--                           route.Path.WorldWaypoints, in order, each written "x,y,z;" with every component "%.9g"
--                           (Server/RaceService.routeName; decoded by decodeRoute below)
--                           (exists before RunRoute is set; one folder per route, shared by its runs)
--       RunDistance number  studs along that path (arc length from waypoint 1) of the rig's current pose
--       RunSpeed    number  studs/s the rig moves along the path now (= run.TargetSpeed while running)
--   * Published at least every PUBLISH_INTERVAL s, so RunDistance + RunSpeed x (time since it changed) is the rig's
--     arc position within DISTANCE_TOLERANCE + RunSpeed x FRAME_LAG; RunDistance never decreases during one pass
--     (a restart / loop back to the start is the only backward jump, and the client snaps there).
-- Client (checked by the client harness, src/client/UiTest `ui_runner_smooth` and `ui_speed_dial`):
--   * The visible runner is a Workspace Model with the CollectionService tag "VisibleRunner" and attribute Owner =
--     the owner's UserId (it may be the server rig itself, moved locally each frame, or a client copy). Each frame it
--     is placed at the path point for RunDistance + RunSpeed x (time since RunDistance changed): every frame's step
--     is about RunSpeed x dt, never a zero step followed by a double one (the IVS stutter: 3.7, 0, 3.7, 0 studs).
--   * The camera follows the visible runner while racing (`ui_camera_follows_runner`, ruling 2026-10-28).
-- NPC rivals are outside this contract: their pose is already computed on each client (NpcRacerView ->
-- NpcRacer.PoseAt from the shared profile), never replicated from the server.
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local H = require(script.Parent.AcceptanceSupport)
local Server = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")

local MIN_UP_Y = 0.999 -- spec section 7: upright, up-vector Y >= 0.999
local SPEED_TOLERANCE = 0.01 -- "exact cruise speed": measured distance / (target x time), whole run
local FIRST_SECOND_TOLERANCE = 0.05 -- "at once": the first second already covers target x 1 s (no ramp)
local MIN_TRACK_SAMPLES = 5 -- frames measured on each track, so an unmeasured track can never pass
local DEVIATION_GRACE = 3 -- s, or DEVIATION_GRACE_STUDS travelled: the IVS rule kept by spec section 2
local DEVIATION_GRACE_STUDS = 30
local WINDOW_SLACK = 36 -- studs of path searched past the reach of one frame
local PUBLISH_INTERVAL = 0.25 -- s: longest gap between RunDistance updates (contract above)
local DISTANCE_TOLERANCE = 2 -- studs between the published arc position and the rig's
local FRAME_LAG = 0.05 -- s: the test may read the attributes up to ~3 frames before / after the rig moved
local FALL_BAND = 8 -- studs: the IVS RaceService.RAIL_FALL_HEIGHT fall band, mirrored below the lowest road point
local BODY_PARTS = { "Head", "Torso" }
local FORBIDDEN_CLASSES = { "VehicleSeat", "Seat", "Constraint", "BodyMover" }

local Tests = {}

local ROUTE_PACK = 256 -- waypoints per StringValue of a packed route (contract RunRoute above)

-- A packed RunRoute folder, decoded strictly by the encoder's rule (Server/RaceService.routeName): every child is a
-- StringValue named "1".."k" with k = the Chunks attribute, at most 1 + n / ROUTE_PACK of them; chunk j is wholly
-- "x,y,z;" records (nothing else in the text) and holds exactly min(ROUTE_PACK, n - (j-1)*ROUTE_PACK) of them.
-- Returns the waypoints in order and the number of contract breaks (0 = well formed). Test seam: Tests.decodeRoute.
local function decodeRoute(folder, n)
	local wps, bad = {}, 0
	local k = folder:GetAttribute("Chunks")
	local kids = folder:GetChildren()
	if type(k) ~= "number" or k ~= math.ceil(n / ROUTE_PACK) or #kids ~= k or k > 1 + n / ROUTE_PACK then
		bad += 1
	end
	if folder:GetAttribute("Count") ~= n then
		bad += 1
	end
	for j = 1, type(k) == "number" and k or 0 do
		local v = folder:FindFirstChild(tostring(j))
		if not (v and v:IsA("StringValue")) then
			bad += 1
			continue
		end
		local before = #wps
		local rest = string.gsub(v.Value, "([^,;]+),([^,;]+),([^,;]+);", function(x, y, z)
			local px, py, pz = tonumber(x), tonumber(y), tonumber(z)
			if px and py and pz then
				table.insert(wps, Vector3.new(px, py, pz))
			else
				bad += 1
			end
			return ""
		end)
		if rest ~= "" or #wps - before ~= math.min(ROUTE_PACK, n - (j - 1) * ROUTE_PACK) then
			bad += 1
		end
	end
	return wps, bad
end
Tests.decodeRoute = decodeRoute

local function finite(x)
	return type(x) == "number" and x == x and x > -math.huge and x < math.huge
end

-- The rig's limbs and body parts: Head, Torso, parts named *Arm*, parts named *Leg*.
local function rigShape(model)
	local shape = { arms = {}, legs = {}, wheels = 0, forbidden = 0, unanchored = 0, parts = 0 }
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			shape.parts += 1
			if not d.Anchored then
				shape.unanchored += 1
			end
			if string.find(string.lower(d.Name), "wheel", 1, true) then
				shape.wheels += 1
			end
			if string.find(d.Name, "Arm", 1, true) then
				table.insert(shape.arms, d.Name)
			elseif string.find(d.Name, "Leg", 1, true) then
				table.insert(shape.legs, d.Name)
			end
		end
		for _, class in FORBIDDEN_CLASSES do
			if d:IsA(class) then
				shape.forbidden += 1
			end
		end
	end
	table.sort(shape.arms)
	table.sort(shape.legs)
	shape.key = table.concat(shape.arms, ",") .. "|" .. table.concat(shape.legs, ",")
	return shape
end

-- Rig checks shared by the player's runner and the NPC rival.
local function checkRig(flag, pre, model)
	local shape = rigShape(model)
	for _, name in BODY_PARTS do
		local part = model:FindFirstChild(name, true)
		flag(pre .. "has_" .. string.lower(name), part ~= nil and part:IsA("BasePart"))
	end
	flag(pre .. "two_arms", #shape.arms == 2, #shape.arms, 2)
	flag(pre .. "two_legs", #shape.legs == 2, #shape.legs, 2)
	flag(pre .. "no_wheels", shape.wheels == 0, shape.wheels, 0)
	-- no VehicleSeat / Seat, no suspension springs or physics movers: the rail moves an anchored rig
	flag(pre .. "no_seat_or_suspension", shape.forbidden == 0, shape.forbidden, 0)
	flag(pre .. "anchored", shape.parts > 0 and shape.unanchored == 0, shape.unanchored, 0)
	flag(pre .. "primary_part", model.PrimaryPart ~= nil)
	return shape
end

-- A BillboardGui with a finite MaxDistance whose text contains `name` (any text when name is nil).
local function nameLabel(model, name)
	for _, gui in model:GetDescendants() do
		if gui:IsA("BillboardGui") and finite(gui.MaxDistance) and gui.MaxDistance > 0 then
			for _, label in gui:GetDescendants() do
				if label:IsA("TextLabel") and (name == nil or string.find(label.Text, name, 1, true)) then
					return true
				end
			end
		end
	end
	return false
end

-- Every effect instance RunnerEffects adds hangs off the Torso (an Attachment on it, a Trail/Beam between two of
-- its Attachments, a ParticleEmitter on it or on one of its Attachments). Returns ok, number of effect objects.
local function effectsOnTorso(model, before)
	local torso = model:FindFirstChild("Torso", true)
	local count, ok = 0, torso ~= nil
	local function onTorso(inst)
		local parent = inst and inst.Parent
		return parent ~= nil and (parent == torso or (parent:IsA("Attachment") and parent.Parent == torso))
	end
	for _, d in model:GetDescendants() do
		if not before[d] then
			if d:IsA("Attachment") then
				count += 1
				ok = ok and d.Parent == torso
			elseif d:IsA("Trail") or d:IsA("Beam") then
				count += 1
				ok = ok and onTorso(d.Attachment0) and onTorso(d.Attachment1)
			elseif d:IsA("ParticleEmitter") then
				count += 1
				ok = ok and onTorso(d)
			end
		end
	end
	return ok and count > 0, count
end

-- Distance from p to the polyline pts over segments lo..hi: distance, segment index, fraction along that segment.
local function nearest(pts, p, lo, hi)
	local bestD, bestI, bestT = math.huge, lo, 0
	for i = math.max(lo, 1), math.min(hi, #pts - 1) do
		local a, b = pts[i], pts[i + 1]
		local ab = b - a
		local len2 = ab:Dot(ab)
		if len2 > 1e-6 then
			local t = math.clamp((p - a):Dot(ab) / len2, 0, 1)
			local d = (p - (a + ab * t)).Magnitude
			if d < bestD then
				bestD, bestI, bestT = d, i, t
			end
		end
	end
	return bestD, bestI, bestT
end

-- The rig's feet: the bottom centre of its bounding box (the point that runs on the road).
local function feet(model)
	local cf, size = model:GetBoundingBox()
	return cf.Position - cf.UpVector * (size.Y / 2)
end

function Tests.runner()
	local r, flag = H.report("runner")
	local metrics = r.metrics
	local RunnerFactory = H.module(Shared, "RunnerFactory")
	local RaceService = H.module(Server, "RaceService")
	local Money = H.module(Server, "MoneyService")
	local PlayerData = H.module(Server, "PlayerData")
	local RaceConfig = H.module(Shared, "RaceConfig")
	local NpcRacer = H.module(Shared, "NpcRacer")
	local NpcConfig = H.module(Shared, "NpcConfig")
	local Catalog = H.module(Shared, "CharacterCatalog")
	local Effects = H.module(Shared, "RunnerEffects")
	local MarketConfig = H.module(Shared, "MarketConfig")
	local GachaService = H.module(Server, "GachaService")
	local TrackBuilder = H.module(Shared, "TrackBuilder")
	local Targets = H.module(Shared, "PhysicsTargets")
	local maxDev = Targets and Targets.race and Targets.race.MaxPathDeviation
	local apiOk = RunnerFactory ~= nil
		and type(RunnerFactory.build) == "function"
		and RaceService ~= nil
		and type(RaceService.NewRun) == "function"
		and type(RaceService.GetRoute) == "function"
		and Money ~= nil
		and PlayerData ~= nil
		and RaceConfig ~= nil
		and type(RaceConfig.Cruise) == "function"
		and GachaService ~= nil
		and type(GachaService.Setup) == "function"
		and type(GachaService.Grant) == "function"
		and type(GachaService.Equip) == "function"
		and NpcRacer ~= nil
		and type(NpcRacer.BuildModel) == "function"
		and NpcConfig ~= nil
		and Catalog ~= nil
		and type(Catalog.All) == "function"
		and Effects ~= nil
		and type(Effects.ApplyProfile) == "function"
		and MarketConfig ~= nil
		and TrackBuilder ~= nil
		and type(TrackBuilder.CashFor) == "function"
		and type(maxDev) == "number"
	flag("runner_api_exists", apiOk)
	if not apiOk then
		return r
	end

	local character = Catalog.All()[1]
	local charId = character and character.Id
	flag("runner_test_character", type(charId) == "string")
	local okBuild, body = pcall(RunnerFactory.build, charId)
	okBuild = okBuild and typeof(body) == "Instance" and body:IsA("Model")
	flag("runner_builds", okBuild)
	if not okBuild then
		return r
	end

	-- 1. The rig itself: humanoid, nothing car-shaped, anchored, a name label
	local playerShape = checkRig(flag, "runner_", body)
	flag("runner_name_label", nameLabel(body, character.Name))
	metrics.player_rig = playerShape.key

	-- 2. The NPC rival uses the same rig
	local okNpc, npc = pcall(NpcRacer.BuildModel, NpcConfig.For(1))
	okNpc = okNpc and typeof(npc) == "Instance" and npc:IsA("Model")
	flag("npc_builds", okNpc)
	if okNpc then
		local npcShape = checkRig(flag, "npc_", npc)
		flag("npc_same_rig", npcShape.key == playerShape.key and #playerShape.arms == 2)
		-- was npc_name_label: the indicator is the client's ScreenGui (design doc 4.26; ui_billboards checks it)
		flag(
			"npc_no_label_on_rig",
			npc.Name == "NPC_" .. NpcConfig.For(1).Label
				and not npc:FindFirstChild("NpcLabel", true)
				and not npc:FindFirstChild("NameLabel", true)
		)
		metrics.npc_rig = npcShape.key
		npc:Destroy()
	end

	-- 3. Auras and trails attach to the Torso
	for _, kind in { "Aura", "Trail" } do
		local item = MarketConfig.Items and MarketConfig.Items[kind] and MarketConfig.Items[kind][1]
		local id = item and item.Id
		local before = {}
		for _, d in body:GetDescendants() do
			before[d] = true
		end
		local okApply = id ~= nil and pcall(Effects.ApplyProfile, body, kind, id)
		local onTorso, count = effectsOnTorso(body, before)
		flag(string.lower(kind) .. "_attaches_to_torso", okApply and onTorso, count, 1)
	end
	body:Destroy()

	-- 4. Run by the real RaceService along the live route (every track) at a normal and a max character cruise
	-- (design doc 4.13: fixed cruise per rarity x category; was HALF_STAT / MAX_STAT stat speed)
	local route = RaceService.GetRoute()
	local routeOk = type(route) == "table"
		and type(route.Path) == "table"
		and type(route.Path.WorldWaypoints) == "table"
		and #route.Path.WorldWaypoints >= 2
		and type(route.Tracks) == "table"
		and #route.Tracks >= 1
		and type(route.Pads) == "table"
	flag("runner_live_route", routeOk)
	if not routeOk then
		return r
	end
	local wps = route.Path.WorldWaypoints
	local n = #wps
	local arc = { 0 }
	for i = 2, n do
		arc[i] = arc[i - 1] + (wps[i] - wps[i - 1]).Magnitude
	end
	local wantCash = 0
	for _, pad in route.Pads do
		wantCash += TrackBuilder.CashFor(pad.Number)
	end
	-- which track a waypoint index is on
	local function trackAt(i)
		for k, t in route.Tracks do
			if i >= (t.StartIndex or 0) and i < (t.FinishIndex or 0) then
				return k
			end
		end
		return nil
	end

	-- The player runs character `id` (owned and equipped; Kami through the admin flag) at its plain cruise
	local function equip(player, id)
		GachaService.Setup(player)
		if id == Catalog.KAMI_ID then
			player:SetAttribute("AdminKami", true)
		else
			GachaService.Grant(player, id)
		end
		GachaService.Equip(player, id)
	end
	local function cruiseOf(id)
		return RaceConfig.Cruise(Catalog.Get(id))
	end

	-- opts (optional): Started(run, player, st) once the run exists
	local function runAs(id, opts)
		opts = opts or {}
		local st = { ok = false, minUp = 1, minY = math.huge, dev = 0, devN = 0, dist = 0, want = 0, perTrack = {} }
		-- smooth-motion contract samples (header): frames read, frames missing an attribute, worst errors
		local pub = { n = 0, missing = 0, distErr = 0, speedErr = 0, age = 0, backward = 0, wrongTrack = 0 }
		st.pub = pub
		local model = RunnerFactory.build(id)
		model.Name = "ServerTestRunner"
		model.Parent = Workspace
		local player = Instance.new("Folder")
		player.Name = "ServerTestRunnerPlayer"
		player.Parent = Workspace
		local okSetup = pcall(function()
			Money.Setup(player)
			PlayerData.Setup(player)
			equip(player, id)
		end)
		local okRun, run = false, nil
		if okSetup then
			okRun, run = pcall(RaceService.NewRun, model, route, player, nil)
		end
		if not okRun or type(run) ~= "table" then
			st.err = tostring(run)
			model:Destroy()
			player:Destroy()
			return st
		end
		st.ok = true
		st.target0 = run.TargetSpeed
		if opts.Started then
			opts.Started(run, player, st)
		end
		local changedAt = os.clock()
		local distConn = model:GetAttributeChangedSignal("RunDistance"):Connect(function()
			changedAt = os.clock()
		end)
		local lastPub = nil
		local timeout = arc[n] / (0.5 * math.max(cruiseOf(id), 1)) + 40
		local torso = model:FindFirstChild("Torso", true)
		local prev = model.PrimaryPart and model.PrimaryPart.Position
		local idx, t, unanchored, firstDist = 1, 0, 0, 0
		-- Time is the rail's clock (Heartbeat dt can jump with no wall-clock time). A real stall still fails: this
		-- clock keeps growing while distance does not, and a stale publish keeps ageing across frames.
		local railStart = os.clock()
		local railClock, railPrev = railStart, railStart
		local railConn = RunService.PreSimulation:Connect(function()
			railClock = os.clock()
		end)
		while t < timeout and not run.Finished do
			RunService.Heartbeat:Wait()
			local dt = railClock - railPrev
			railPrev = railClock
			t = railClock - railStart
			local primary = model.PrimaryPart
			if not primary or run.Finished then
				break
			end
			local pos = primary.Position
			st.minY = math.min(st.minY, pos.Y)
			local moved = prev and (pos - prev).Magnitude or 0
			prev = pos
			local target = type(run.TargetSpeed) == "number" and run.TargetSpeed or 0
			st.dist += moved
			st.want += target * dt
			if t <= 1 then
				firstDist += moved
				st.firstWant = (st.firstWant or 0) + target * dt
			end
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and not d.Anchored then
					unanchored += 1
				end
			end
			local up = math.min(primary.CFrame.UpVector.Y, torso and torso.CFrame.UpVector.Y or -1)
			st.minUp = math.min(st.minUp, up)
			-- route index: search ahead only as far as the rig can have run this frame
			local reach = arc[idx] + 2 * math.max(moved, target * dt) + WINDOW_SLACK
			local hi = idx
			while hi < n and arc[hi] <= reach do
				hi += 1
			end
			local d, seg, frac = nearest(wps, feet(model), math.max(idx - 3, 1), hi)
			idx = seg
			local k = trackAt(idx)
			if k then
				local pt = st.perTrack[k] or { n = 0, minUp = 1 }
				pt.n += 1
				pt.minUp = math.min(pt.minUp, up)
				st.perTrack[k] = pt
			end
			if t > DEVIATION_GRACE or st.dist >= DEVIATION_GRACE_STUDS then
				st.dev = math.max(st.dev, d)
				st.devN += 1
				-- the published arc position, extrapolated as a client does, is where the rig is
				local rd, rs, rr =
					model:GetAttribute("RunDistance"), model:GetAttribute("RunSpeed"), model:GetAttribute("RunRoute")
				pub.n += 1
				if finite(rd) and finite(rs) and type(rr) == "string" and rr ~= "" then
					local age = railClock - changedAt
					local rigArc = arc[seg] + frac * (arc[seg + 1] - arc[seg])
					pub.distErr = math.max(pub.distErr, math.abs(rd + rs * age - rigArc) - rs * FRAME_LAG)
					pub.speedErr = math.max(pub.speedErr, math.abs(rs - target) / math.max(target, 1))
					pub.age = math.max(pub.age, age)
					if lastPub and rd < lastPub - 1e-3 then
						pub.backward += 1
					end
					lastPub = rd
					pub.route = rr
					-- RunTrack (design doc 4.18) names the track the rig is on, away from its edges (publish lag)
					local k2 = trackAt(seg)
					local t2 = k2 and route.Tracks[k2]
					if t2 then
						local lo = arc[t2.StartIndex] or 0
						local hi2 = math.min(arc[t2.FinishIndex] or math.huge, arc[route.Pads[k2].Index] or math.huge)
						local slack = rs * (age + FRAME_LAG) + 5
						if
							rigArc > lo + slack
							and rigArc < hi2 - slack
							and model:GetAttribute("RunTrack") ~= t2.Number
						then
							pub.wrongTrack += 1
						end
					end
				else
					pub.missing += 1
				end
			end
		end
		distConn:Disconnect()
		railConn:Disconnect()
		st.finished = run.Finished == true
		st.runMinUp = type(run.MinUpY) == "number" and run.MinUpY or -1
		st.kept = model.Parent ~= nil
		st.firstDist = firstDist
		st.unanchored = unanchored
		task.wait(1) -- linger by the last pad: a second payout would show now
		st.payouts = run.Payouts
		local money = player:FindFirstChild("leaderstats") and player.leaderstats:FindFirstChild("Money")
		st.balance = money and money.Value or -1
		pcall(function()
			run:Destroy()
		end)
		st.trackCleared = model:GetAttribute("RunTrack") == nil
		model:Destroy()
		player:Destroy()
		return st
	end

	-- an Epic Balanced (about the old HALF_STAT cruise) and a Secret Balanced, as the race scenario uses
	for _, case in { { "normal", H.worldChar("ds_sister") }, { "max", H.worldChar("db_hero") } } do
		local label, id = case[1], case[2]
		local st = runAs(id)
		local pre = "runner_" .. label .. "_"
		flag(pre .. "run_started", st.ok)
		if st.ok then
			local want = cruiseOf(id)
			flag(
				pre .. "target_is_cruise",
				type(st.target0) == "number" and math.abs(st.target0 - want) <= 0.01,
				st.target0 or -1,
				want
			)
			flag(pre .. "finished", st.finished)
			flag(pre .. "stays_anchored", st.unanchored == 0, st.unanchored, 0)
			flag(pre .. "upright", st.minUp >= MIN_UP_Y, st.minUp, MIN_UP_Y)
			for k, track in route.Tracks do
				local pt = st.perTrack[k] or { n = 0, minUp = -1 }
				flag(
					pre .. "upright_track" .. tostring(track.Number),
					pt.n >= MIN_TRACK_SAMPLES and pt.minUp >= MIN_UP_Y,
					pt.minUp,
					MIN_UP_Y
				)
			end
			flag(pre .. "on_path", st.devN >= MIN_TRACK_SAMPLES and st.dev <= maxDev, st.dev, maxDev)
			local ratio = st.want > 0 and st.dist / st.want or -1
			flag(pre .. "exact_cruise_speed", math.abs(ratio - 1) <= SPEED_TOLERANCE, ratio, 1)
			local first = st.firstWant and st.firstWant > 0 and st.firstDist / st.firstWant or -1
			flag(pre .. "cruise_at_once", math.abs(first - 1) <= FIRST_SECOND_TOLERANCE, first, 1)
			flag(
				pre .. "pad_paid_once",
				st.payouts == #route.Pads and st.balance == wantCash,
				st.payouts or -1,
				#route.Pads
			)
			-- smooth-motion contract (header): what a client needs to interpolate the visible runner
			local pub = st.pub
			flag(pre .. "publishes_attributes", pub.n >= MIN_TRACK_SAMPLES and pub.missing == 0, pub.missing, 0)
			flag(
				pre .. "publishes_distance",
				pub.n >= MIN_TRACK_SAMPLES and pub.missing == 0 and pub.distErr <= DISTANCE_TOLERANCE,
				pub.distErr,
				DISTANCE_TOLERANCE
			)
			flag(
				pre .. "publishes_speed",
				pub.n >= MIN_TRACK_SAMPLES and pub.missing == 0 and pub.speedErr <= SPEED_TOLERANCE,
				pub.speedErr,
				SPEED_TOLERANCE
			)
			flag(
				pre .. "publishes_often",
				pub.n >= MIN_TRACK_SAMPLES and pub.age <= PUBLISH_INTERVAL + FRAME_LAG,
				pub.age,
				PUBLISH_INTERVAL + FRAME_LAG
			)
			flag(pre .. "publishes_distance_forward", pub.n >= MIN_TRACK_SAMPLES and pub.backward == 0, pub.backward, 0)
			-- the route folder holds the run's path, waypoint for waypoint, packed (contract RunRoute)
			local runRoutes = ReplicatedStorage:FindFirstChild("RunRoutes")
			local folder = runRoutes and pub.route and runRoutes:FindFirstChild(pub.route)
			local wrong = folder and 0 or n
			if folder then
				local got, bad = decodeRoute(folder, n)
				local count = 0
				for i, p in got do
					if wps[i] and (p - wps[i]).Magnitude <= 1e-3 then
						count += 1
					end
				end
				wrong = bad + math.abs(n - count) + math.abs(#got - n)
			end
			flag(pre .. "publishes_route", wrong == 0, wrong, 0)
			flag(pre .. "publishes_track", pub.n >= MIN_TRACK_SAMPLES and pub.wrongTrack == 0, pub.wrongTrack, 0)
			flag(pre .. "track_cleared_on_stop", st.trackCleared == true)
			metrics[label .. "_dev"] = math.round(st.dev * 1000) / 1000
			metrics[label .. "_speed_ratio"] = math.round(ratio * 10000) / 10000
		end
	end

	-- 5. Top cruise (re-homed from the retired IVS flip_recovery scenario, its car-only seat / chassis / flip checks
	-- stay retired): Kami at MAX_CRUISE (design doc 4.13, owner 2026-11-01) runs the whole route on its path,
	-- upright, never below the map. retired: high_multi_shown_multi_is_character_multi and the SpeedFor targets
	-- (design doc 4.13: the character's SpeedMulti never enters cruise; no Speed stat).
	do
		local st = runAs(Catalog.KAMI_ID)
		flag("high_multi_run_started", st.ok)
		if st.ok then
			local want = RaceConfig.MAX_CRUISE
			local ts = type(st.target0) == "number" and st.target0 or -1
			flag("high_multi_target_is_max_cruise", math.abs(ts - want) <= 1e-6 * want, ts, want)
			local lowestRoad = math.huge
			for _, w in wps do
				lowestRoad = math.min(lowestRoad, w.Y)
			end
			local floorY = lowestRoad - FALL_BAND
			local minUpStrict = Targets.lap and Targets.lap.MinUpYStrict or 0.9
			flag("high_multi_runner_kept", st.kept == true)
			flag("high_multi_finished", st.finished)
			flag("high_multi_sticks_to_path", st.devN >= MIN_TRACK_SAMPLES and st.dev <= maxDev, st.dev, maxDev)
			flag("high_multi_never_below_map", st.minY >= floorY, st.minY, floorY)
			flag(
				"high_multi_never_tilted",
				st.devN >= MIN_TRACK_SAMPLES and st.minUp >= minUpStrict,
				st.minUp,
				minUpStrict
			)
			flag("high_multi_run_never_tilted", st.runMinUp >= minUpStrict, st.runMinUp, minUpStrict)
			metrics.high_multi_target = math.round(want)
		end
	end

	-- 6. retired: live aura mid-race (aura_live_*) (docs/TEAM_AND_STAMINA_SPEC.md "Speed", design doc 4.19: cruise is
	-- fixed for the whole run at run start)
	return r
end

-- Every instance in the place the server can see (the synced src/ modules and the built world).
local function placeDescendants()
	local out = {}
	for _, name in
		{
			"Workspace",
			"ReplicatedStorage",
			"ReplicatedFirst",
			"ServerScriptService",
			"ServerStorage",
			"StarterPlayer",
			"StarterGui",
			"StarterPack",
			"Lighting",
		}
	do
		local ok, service = pcall(game.GetService, game, name)
		if ok and service then
			for _, d in service:GetDescendants() do
				table.insert(out, d)
			end
		end
	end
	return out
end

function Tests.scrap()
	local r, flag = H.report("scrap")
	local named =
		{ CarFactory = 0, CarPhysics = 0, CarConfig = 0, RacingGarage = 0, RaceStartPavilion = 0, CarModels = 0 }
	local seats, wheels = 0, 0
	-- Big Raga's approved divine wheel lives in these two model folders; it is not a leftover vehicle wheel.
	local sidekickModels = ReplicatedStorage:FindFirstChild("SidekickModels")
	local bossModels = ReplicatedStorage:FindFirstChild("BossModels")
	local bakedModels = game:GetService("ServerStorage"):FindFirstChild("BakedModels")
	for _, d in placeDescendants() do
		if named[d.Name] then
			named[d.Name] += 1
		end
		if d:IsA("VehicleSeat") then
			seats += 1
		end
		if
			d:IsA("BasePart")
			and string.find(string.lower(d.Name), "wheel", 1, true)
			and not (sidekickModels and d:IsDescendantOf(sidekickModels))
			and not (bossModels and d:IsDescendantOf(bossModels))
			and not (bakedModels and d:IsDescendantOf(bakedModels))
		then
			wheels += 1
		end
	end
	for _, name in { "CarFactory", "CarPhysics", "CarConfig", "RacingGarage", "RaceStartPavilion", "CarModels" } do
		flag("no_" .. name, named[name] == 0, named[name], 0)
	end
	flag("no_vehicle_seat", seats == 0, seats, 0)
	flag("no_wheel_parts", wheels == 0, wheels, 0)
	-- the car-only parts of PhysicsTargets (the retired car physics scenarios' limits)
	local Targets = H.module(ReplicatedStorage:WaitForChild("Shared"), "PhysicsTargets")
	local carOnly = 0
	for _, key in { "static_settle", "accel", "brake", "skidpad" } do
		if Targets and Targets[key] ~= nil then
			carOnly += 1
		end
	end
	flag("no_car_physics_targets", Targets ~= nil and carOnly == 0, carOnly, 0)
	-- `Cars` becomes `Runners`: players still pass through each other
	local function registered(name)
		local ok, yes = pcall(PhysicsService.IsCollisionGroupRegistered, PhysicsService, name)
		return ok and yes == true
	end
	flag("no_cars_collision_group", not registered("Cars"))
	flag("runners_collision_group", registered("Runners"))
	local okC, collide = pcall(PhysicsService.CollisionGroupsAreCollidable, PhysicsService, "Runners", "Runners")
	flag("runners_pass_through_each_other", registered("Runners") and okC and collide == false)

	-- IVS car leftovers in UI and data (docs/WORLD_REDESIGN_SPEC.md section 1: scrap all player-facing car
	-- wording): the baked StarterGui, and every generated UI builder (Client/**/Ui/<Name>.Build) built into a
	-- scratch folder, as a client's PlayerGui would hold it.
	local IvsCars = require(script.Parent.IvsCarNames)
	local scratch = Instance.new("Folder")
	scratch.Name = "ScrapUiBuild"
	local starterPlayer = game:GetService("StarterPlayer")
	for _, m in starterPlayer:GetDescendants() do
		if m:IsA("ModuleScript") and m.Parent and m.Parent.Name == "Ui" then
			local okReq, ui = pcall(require, m)
			if okReq and type(ui) == "table" and type(ui.SpecHash) == "string" and type(ui.Build) == "function" then
				pcall(ui.Build, scratch)
			end
		end
	end
	local scanned = scratch:GetDescendants()
	for _, d in placeDescendants() do
		table.insert(scanned, d)
	end
	local guiNames, artKeys, displayNames, wording = {}, {}, {}, {}
	local function add(list, d, what)
		if #list < 20 then
			table.insert(list, d:GetFullName() .. " " .. what)
		end
	end
	-- every string an instance shows or stores: Text, PlaceholderText, StringValue, string attributes
	local function strings(d)
		local out = {}
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
			table.insert(out, d.Text)
		end
		if d:IsA("TextBox") then
			table.insert(out, d.PlaceholderText)
		end
		if d:IsA("StringValue") then
			table.insert(out, d.Value)
		end
		for _, v in d:GetAttributes() do
			if type(v) == "string" then
				table.insert(out, v)
			end
		end
		return out
	end
	local inGui = function(d)
		return d:IsA("GuiBase2d") or d:FindFirstAncestorWhichIsA("LayerCollector") ~= nil
	end
	for _, d in scanned do
		local gui = inGui(d)
		-- PreviewCar, CarsTab, CarId (attribute), Car, Car_x: "Car" as a CamelCase word, so Card / CardBody / Cards pass
		if gui and string.find(d.Name, "Cars?%f[%L]") then
			add(guiNames, d, "name")
		end
		if gui then
			for key in d:GetAttributes() do
				if string.find(key, "Cars?%f[%L]") then
					add(guiNames, d, "attribute " .. key)
				end
			end
		end
		local texts = strings(d)
		local lowName = string.lower(d.Name)
		for _, car in IvsCars do
			if string.find(lowName, car.Id, 1, true) then
				add(artKeys, d, "name " .. car.Id)
			end
			local lowCar = string.lower(car.Name)
			for _, text in texts do
				local low = string.lower(text)
				if string.find(low, car.Id, 1, true) then
					add(artKeys, d, ("%q"):format(text))
				end
				if string.find(low, lowCar, 1, true) then
					add(displayNames, d, ("%q"):format(text))
				end
			end
		end
		if gui then
			for _, text in texts do
				if string.find(string.lower(text), "%f[%a]cars?%f[%A]") then
					add(wording, d, ("%q"):format(text))
				end
			end
		end
	end
	scratch:Destroy()
	flag("no_car_gui_names", #guiNames == 0, table.concat(guiNames, "; "), 0)
	flag("no_car_art_keys", #artKeys == 0, table.concat(artKeys, "; "), 0)
	flag("no_car_display_names", #displayNames == 0, table.concat(displayNames, "; "), 0)
	flag("no_car_wording_in_gui", #wording == 0, table.concat(wording, "; "), 0)
	return r
end

return Tests
