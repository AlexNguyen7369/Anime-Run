--!nonstrict
-- Performance audit 2026-11-29 (docs/audit/2026-11-29/performance.md), server budgets, written red first. A threshold
-- with a doc citation is the doc's; one marked "proposed" is the audit's, awaiting the owner.
-- Contract these tests assume beyond the code of 2026-11-29 (implementer: report a change, do not loosen):
--   PERF-02: every Workspace.Track.<name> (attribute Number) gets attribute BuildStall once built: the longest stretch in
--     seconds (os.clock) that its build, prune and snap ran between two yields.
--   PERF-03: ReplicatedStorage attributes TerrainBuildSeconds (what the "[TERRAIN] built in" print computes) and
--     TerrainMaxStep (seconds), set before TerrainReady: the longest stretch the whole terrain build ran between two
--     yields (TerrainBuilder.SLICE slices a chunk, so this is stricter than the longest single writeChunk;
--     BIOME_ENVIRONMENT_SPEC 3.1 "Build timing").
-- perf_route_payload, perf_runner_particles and perf_duel_idle_alloc need no live world and also run in Lune:
--   lune run tools/lune/server_scenarios 1 PerfAuditTests.perf_route_payload
-- perf_build_stall and perf_terrain_budget read the live world built by Main.server (Studio only).
local H = require(script.Parent.AcceptanceSupport)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Server = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Tests = {}

local TRACK_COUNT = 10
local BUILD_TIMEOUT = 60 -- s for Tracks 6-10 (TrackLoadTests.BUILD_TIMEOUT)
local TERRAIN_WAIT = 120 -- s for TerrainReady (the 45 s budget plus a slow Studio)
-- proposed (audit PERF-02): RaceService.PUBLISH_INTERVAL; the runner contract allows 0.25 s between RunDistance
-- updates, and a 0.1 s stall plus one publish period stays inside it
Tests.BUILD_STALL_MAX = 0.1
Tests.TERRAIN_SECONDS_MAX = 45 -- docs/BIOME_ENVIRONMENT_SPEC.md:154 (approved budget there, owner 2026-11-30)
Tests.TERRAIN_STEP_MAX = 0.05 -- proposed (audit PERF-03): three 60 Hz frames, half of PUBLISH_INTERVAL
Tests.ROUTE_WAYPOINTS = 8548 -- World 1's live route (audit census, RaceService.GetRoute().Path.WorldWaypoints)
Tests.ROUTE_PACK = 256 -- proposed (audit PERF-10): one container per route plus one packed value per 256 waypoints
-- WORLD2_SPEC.md:525 (proposed there): a whole track's effects hold at most 400 steady particles
-- (TrackFxConfig.Budget.MaxParticlesPerTrack); proposed (audit PERF-11): one runner's aura and trail no more than that
Tests.RUNNER_PARTICLES_MAX = 400
Tests.DUEL_TICKS = 10000
Tests.DUEL_ALLOC_KB = 16 -- proposed (audit PERF-14): an idle Tick allocates nothing; 16 KB is collector noise

local function until_(seconds, fn)
	local t0 = os.clock()
	while not fn() and os.clock() - t0 < seconds do
		task.wait(0.25)
	end
	return fn()
end

-- PERF-10: the race path as published for the client (contract RunRoute): today one Vector3Value per waypoint
function Tests.perf_route_payload()
	local r, flag = H.report("perf_route_payload")
	local RaceService = H.module(Server, "RaceService")
	local apiOk = RaceService ~= nil and type(RaceService.PrepareRoute) == "function"
	flag("route_api_exists", apiOk)
	if not apiOk then
		return r
	end
	local n = Tests.ROUTE_WAYPOINTS
	local wps = table.create(n)
	for i = 1, n do
		wps[i] = Vector3.new(0, 0, -4 * i)
	end
	local path = { WorldWaypoints = wps } -- a test-only path: its folder is removed after
	local ok, name = pcall(RaceService.PrepareRoute, path)
	local root = ReplicatedStorage:FindFirstChild("RunRoutes")
	local folder = ok and root and type(name) == "string" and root:FindFirstChild(name)
	flag("route_published", folder ~= nil, ok and tostring(name) or tostring(name), "a RunRoutes folder")
	if not folder then
		return r
	end
	local instances = 1 + #folder:GetDescendants()
	local limit = 1 + math.ceil(n / Tests.ROUTE_PACK)
	r.metrics.route_instances = instances
	flag("route_payload_packed", instances <= limit, instances, limit)
	folder:Destroy()
	return r
end

-- PERF-11: steady particles (Rate x mean Lifetime) of the worst Market aura plus the worst Market trail on one runner
function Tests.perf_runner_particles()
	local r, flag = H.report("perf_runner_particles")
	local RunnerEffects = H.module(Shared, "RunnerEffects")
	local MarketConfig = H.module(Shared, "MarketConfig")
	local apiOk = RunnerEffects ~= nil
		and MarketConfig ~= nil
		and type(RunnerEffects.ApplyProfile) == "function"
		and type(MarketConfig.Items) == "table"
	flag("effects_api_exists", apiOk)
	if not apiOk then
		return r
	end
	local rig = Instance.new("Model")
	rig.Name = "ServerTestPerfParticles"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CFrame = CFrame.new(0, -500, 0)
	root.Parent = rig
	rig.PrimaryPart = root
	local function steady(kind, id)
		RunnerEffects.ApplyProfile(rig, kind, id)
		local sum = 0
		for _, d in rig:GetDescendants() do
			if d:IsA("ParticleEmitter") then
				sum += d.Rate * (d.Lifetime.Min + d.Lifetime.Max) / 2
			end
		end
		return sum
	end
	local worst = {}
	for _, kind in { "Aura", "Trail" } do
		worst[kind] = { 0, "none" }
		for _, item in MarketConfig.Items[kind] or {} do
			local ok, n = pcall(steady, kind, item.Id)
			if ok and n > worst[kind][1] then
				worst[kind] = { n, item.Id }
			end
		end
	end
	rig:Destroy()
	local total = math.round(worst.Aura[1] + worst.Trail[1])
	r.metrics.worst_pair = worst.Aura[2] .. "+" .. worst.Trail[2]
	flag("runner_particle_budget", total <= Tests.RUNNER_PARTICLES_MAX, total, Tests.RUNNER_PARTICLES_MAX)
	return r
end

-- PERF-14: DuelService.Tick runs every Heartbeat for the life of the server; with no duel it should allocate nothing.
-- Studio refuses collectgarbage("collect"), so there the collector may hide part of the growth (the check can only
-- under-report).
function Tests.perf_duel_idle_alloc()
	local r, flag = H.report("perf_duel_idle_alloc")
	local DuelService = H.module(Server, "DuelService")
	local apiOk = DuelService ~= nil and type(DuelService.Tick) == "function"
	flag("duel_api_exists", apiOk)
	if not apiOk then
		return r
	end
	pcall(collectgarbage, "collect")
	local before = collectgarbage("count")
	for _ = 1, Tests.DUEL_TICKS do
		DuelService.Tick()
	end
	local grown = math.round(collectgarbage("count") - before)
	flag("duel_tick_idle_no_alloc", grown <= Tests.DUEL_ALLOC_KB, grown, Tests.DUEL_ALLOC_KB)
	return r
end

-- PERF-02 (Studio): each late track's build, prune and snap yields often enough that no stall exceeds BUILD_STALL_MAX
function Tests.perf_build_stall()
	local r, flag = H.report("perf_build_stall")
	local folder = Workspace:FindFirstChild("Track")
	local function byNumber()
		local found = {}
		for _, model in folder and folder:GetChildren() or {} do
			local number = model:GetAttribute("Number")
			if type(number) == "number" then
				found[number] = model
			end
		end
		return found
	end
	flag("tracks_present", byNumber()[1] ~= nil)
	if not byNumber()[1] then
		return r
	end
	local allBuilt = until_(BUILD_TIMEOUT, function()
		local found = byNumber()
		for n = 1, TRACK_COUNT do
			if not (found[n] and type(found[n]:GetAttribute("BuiltAt")) == "number") then
				return false
			end
		end
		return true
	end)
	flag("all_tracks_built", allBuilt)
	local found = byNumber()
	for n = 6, TRACK_COUNT do
		local stall = found[n] and found[n]:GetAttribute("BuildStall")
		flag(
			("live_track_%d_build_stall"):format(n),
			type(stall) == "number" and stall <= Tests.BUILD_STALL_MAX,
			stall == nil and "missing" or stall,
			Tests.BUILD_STALL_MAX
		)
	end
	return r
end

-- PERF-03 (Studio): the terrain is written within the spec's budget, one bounded step per frame
function Tests.perf_terrain_budget()
	local r, flag = H.report("perf_terrain_budget")
	local started = ReplicatedStorage:GetAttribute("TerrainReady") ~= nil
	flag("terrain_build_started", started)
	if not started then
		return r
	end
	local ready = until_(TERRAIN_WAIT, function()
		return ReplicatedStorage:GetAttribute("TerrainReady") == true
	end)
	flag("terrain_ready", ready)
	local seconds = ReplicatedStorage:GetAttribute("TerrainBuildSeconds")
	local step = ReplicatedStorage:GetAttribute("TerrainMaxStep")
	flag(
		"terrain_within_budget",
		type(seconds) == "number" and seconds <= Tests.TERRAIN_SECONDS_MAX,
		seconds == nil and "missing" or seconds,
		Tests.TERRAIN_SECONDS_MAX
	)
	flag(
		"terrain_step_bounded",
		type(step) == "number" and step <= Tests.TERRAIN_STEP_MAX,
		step == nil and "missing" or step,
		Tests.TERRAIN_STEP_MAX
	)
	return r
end

return Tests
