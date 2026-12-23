--!nonstrict
-- Runs the physics scenarios and prints machine-readable results for the test agents.
--   [SERVERTEST] START
--   [SERVERTEST] {"scenario":"accel","pass":true,...}
--   [SERVERTEST] SKIP <scenario> reason=<why>   (a World 1 scenario in another world: missing coverage, not a pass)
--   [SERVERTEST] END pass=5 fail=0 skip=0
-- Also mirrored into ReplicatedStorage attribute "ServerTestResult" (JSON) for execute_luau readers.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

-- Design doc 4.24: a dev tool, Studio only, no effect on a live server (audit S-12: never rely on Main destroying it first)
if not RunService:IsStudio() then
	return
end

local TestConfig = require(script.Parent.TestConfig)
-- Design doc 7 "Join size": what a joining client gets, read at load, before any boss event can publish (LateDataTests).
do
	local LateData = require(script.Parent.LateDataTests)
	local snapshot = {}
	for _, service in LateData.JOIN_CONTAINERS do
		for _, name in LateData.NAMES do
			snapshot[service .. "." .. name] = game:GetService(service):FindFirstChild(name, true) ~= nil
		end
	end
	require(script.Parent.AcceptanceSupport).JoinSnapshot = snapshot
end
local Scenarios = require(script.Parent.Scenarios)

local running = false

-- Harness stability fix, NOT a loosening: no limit or expectation changed. The first scenarios of a
-- cold start were disturbed by start-up frame hitches (tracks/money building right before the run),
-- so wait for the world to settle first.
local WARMUP_MIN_SECONDS = 3
local WARMUP_STABLE_FRAMES = 90
local WARMUP_MAX_DT = 0.03
local WARMUP_CAP_SECONDS = 20

local function warmUp()
	local start = os.clock()
	local frames, streak = 0, 0
	while true do
		local dt = RunService.Heartbeat:Wait()
		frames += 1
		if dt < WARMUP_MAX_DT then
			streak += 1
		else
			streak = 0
		end
		local waited = os.clock() - start
		local stable = waited >= WARMUP_MIN_SECONDS and streak >= WARMUP_STABLE_FRAMES
		if stable or waited >= WARMUP_CAP_SECONDS then
			print(("[SERVERTEST] WARMUP frames=%d waited=%.1f stable=%s"):format(frames, waited, tostring(stable)))
			return
		end
	end
end

local function runBatch()
	-- Design doc 4.24 "Harness saves": scenarios that use the live player never reach the live save.
	local isolated, refusal = pcall(require(script.Parent.HarnessSave).Isolate)
	if not isolated then
		warn("[SERVERTEST] REFUSED " .. tostring(refusal))
		ReplicatedStorage:SetAttribute("ServerTestRun", false)
		return
	end
	ReplicatedStorage:SetAttribute("ServerTestRunning", true)
	local weatherModule = script.Parent.Parent:FindFirstChild("WeatherService")
	local weather = weatherModule and require(weatherModule)
	if weather then
		weather.SetEvent("")
	end
	print("[SERVERTEST] START")
	warmUp()
	-- The real players' load state before the first scenario: a join load that failed (DataFailed from the start) is told
	-- apart from a scenario that changed it (real_players_load_state_kept below).
	for _, player in game:GetService("Players"):GetPlayers() do
		print(
			("[SERVERTEST] REAL_PLAYER %s DataLoaded=%s DataFailed=%s"):format(
				player.Name,
				tostring(player:GetAttribute("DataLoaded")),
				tostring(player:GetAttribute("DataFailed"))
			)
		)
	end

	-- Track the worst frame time per scenario (reported as metrics.max_dt).
	local maxDt = 0
	local dtConn = RunService.Heartbeat:Connect(function(dt)
		if dt > maxDt then
			maxDt = dt
		end
	end)
	local results, pass, fail = {}, 0, 0

	local names = table.clone(TestConfig.Scenarios)
	local trackTests = script.Parent:FindFirstChild("TrackTests")
	-- on-demand subset (e.g. TestConfig.OnDemand's speed_probe): only the named scenarios, no track tests
	local only = ReplicatedStorage:GetAttribute("ServerTestOnly")
	if type(only) == "string" and only ~= "" then
		names = string.split((string.gsub(only, "%s", "")), ",")
		trackTests = nil
	end
	-- Written against World 1's tracks or biomes (TestConfig.World1Only, and every TrackTests file): in
	-- another world they are reported as SKIP, never as a pass or a fail.
	local world1 = require(ReplicatedStorage.Shared.WorldConfig).Id == 1
	local skipped = {}
	if not world1 then
		local kept = {}
		for _, name in names do
			if TestConfig.World1Only[name] then
				table.insert(skipped, { name, TestConfig.World1Only[name] })
			else
				table.insert(kept, name)
			end
		end
		names = kept
		if trackTests then
			for _, module in trackTests:GetChildren() do
				if module:IsA("ModuleScript") then
					table.insert(skipped, { "track:" .. module.Name, TestConfig.World1TrackTests })
				end
			end
			-- World 2's own briefs (WORLD2_SPEC "World 2 track layout"), run as track:<Name> like World 1's
			trackTests = trackTests:FindFirstChild("World2")
		end
	end
	-- audit 2026-11-29 T-11: World 2's own scenarios are a SKIP in World 1, as World 1's are in World 2
	if world1 and TestConfig.World2Only then
		local kept = {}
		for _, name in names do
			if TestConfig.World2Only[name] then
				table.insert(skipped, { name, TestConfig.World2Only[name] })
			else
				table.insert(kept, name)
			end
		end
		names = kept
	end
	-- Offline-only scenarios (TestConfig.OfflineOnly) need the lune mock's seams: in Studio they are always a SKIP.
	if TestConfig.OfflineOnly then
		local kept = {}
		for _, name in names do
			if TestConfig.OfflineOnly[name] then
				table.insert(skipped, { name, TestConfig.OfflineOnly[name] })
			else
				table.insert(kept, name)
			end
		end
		names = kept
	end
	for _, skip in skipped do
		print("[SERVERTEST] SKIP " .. skip[1] .. " reason=" .. skip[2])
	end
	if trackTests then
		local found = {}
		for _, module in trackTests:GetChildren() do
			if module:IsA("ModuleScript") then
				table.insert(found, "track:" .. module.Name)
			end
		end
		table.sort(found)
		table.move(found, 1, #found, #names + 1, names)
	end

	local Support = require(script.Parent.AcceptanceSupport)
	for _, name in names do
		maxDt = 0
		local realBefore = Support.realPlayersSnapshot()
		local ok, res = pcall(Scenarios.Run, name)
		if not ok then
			res = { scenario = name, pass = false, error = tostring(res), checks = {}, metrics = {} }
		end
		-- audit 2026-11-29 T-18: put back every production value a test patched through AcceptanceSupport.patch; one
		-- left patched by a scenario that did not error is a fail of that scenario (it would alter every later one)
		local leftPatched = Support.restoreAll()
		if leftPatched > 0 and type(res.checks) == "table" then
			table.insert(res.checks, { name = "patches_restored", value = leftPatched, limit = 0, pass = false })
			res.pass = false
		end
		-- lead 2026-12-21: a scenario that leaves a real player's DataLoaded / DataFailed changed fails, and the state is
		-- put back (every later scenario that needs a loaded real player would fail for it, depending on the order)
		local realChanged, realWhat = Support.realPlayersRestore(realBefore)
		if realChanged > 0 and type(res.checks) == "table" then
			table.insert(
				res.checks,
				{ name = "real_players_load_state_kept", value = realWhat, limit = 0, pass = false }
			)
			res.pass = false
		end
		-- audit 2026-11-29 T-09: a scenario that ran zero checks (body skipped or emptied) is a fail, never a pass
		if type(res.checks) ~= "table" or #res.checks == 0 then
			res.checks = type(res.checks) == "table" and res.checks or {}
			table.insert(res.checks, { name = "has_checks", value = 0, limit = 1, pass = false })
			res.pass = false
		end
		if type(res.metrics) == "table" then
			res.metrics.max_dt = math.floor(maxDt * 1000 + 0.5) / 1000
		end
		table.insert(results, res)
		if res.pass then
			pass += 1
		else
			fail += 1
		end
		print("[SERVERTEST] " .. HttpService:JSONEncode(res))
		-- yield between scenarios: one long batch must never run past Studio's script timeout (10 s without a yield)
		task.wait()
	end
	dtConn:Disconnect()
	ReplicatedStorage:SetAttribute(
		"ServerTestResult",
		HttpService:JSONEncode({ pass = pass, fail = fail, skip = #skipped, skipped = skipped, results = results })
	)
	print(("[SERVERTEST] END pass=%d fail=%d skip=%d"):format(pass, fail, #skipped))
	ReplicatedStorage:SetAttribute("ServerTestRun", false)
	ReplicatedStorage:SetAttribute("ServerTestRunning", false)
end

-- One batch at a time; `running` is put back however the batch ends (an error outside a scenario's own pcall too), so a
-- failed batch never blocks the next run
local function runAll()
	if running then
		return
	end
	running = true
	local ok, err = xpcall(runBatch, debug.traceback)
	if not ok then
		warn("[SERVERTEST] batch error " .. tostring(err))
		print("[SERVERTEST] END error=" .. HttpService:JSONEncode(tostring(err)))
		ReplicatedStorage:SetAttribute("ServerTestRun", false)
		ReplicatedStorage:SetAttribute("ServerTestRunning", false)
	end
	running = false
end

ReplicatedStorage:GetAttributeChangedSignal("ServerTestRun"):Connect(function()
	if ReplicatedStorage:GetAttribute("ServerTestRun") == true then
		task.spawn(runAll)
	end
end)

if TestConfig.Enabled then
	task.delay(2, runAll)
end
