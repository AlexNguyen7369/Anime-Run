--!nonstrict
-- Runs the UI compatibility scenarios (UiScenarios) on the client and prints machine-readable results:
--   [UITEST] START
--   [UITEST] {"scenario":"ui_layout","pass":false,"checks":[{"name":...,"value":...,"limit":...,"pass":...}]}
--   [UITEST] END pass=N fail=N
-- Also mirrored into the LocalPlayer attribute "UiTestResult" (JSON) for execute_luau readers. Every result attribute
-- this harness sets (UiTestResult, UiTestScenarioResult, UiTestClickResult, UiTestClickTarget) is on the CLIENT's
-- LocalPlayer and does NOT replicate: read it in the client datamodel (or the console), never from the server.
-- Read it only AFTER the run: a Studio MCP execute_luau call in the Client datamodel puts Camera.CameraType back to its
-- value at the call's start when it returns, so a client poll during a run breaks a held camera for a frame
-- (docs/BUGS.md ui-boss-view-mcp-restore). Trigger and wait from the Server datamodel.
-- Trigger: ReplicatedStorage attribute UiTestRun = true (set it to false first if it is already true).
-- Clicks: ReplicatedStorage attribute UiTestClick = <UiSpec.Clicks Id> (set it to nil between clicks, and clear
-- UiTestClickDone before each click); see the protocol in UiSpec.Clicks. Owned by ui-test-writer.
-- Screenshots of a held run: ReplicatedStorage attribute UiRunVisualCapture, set on the client (UiRunVisual, at Capture).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiRunVisual = require(script.Parent:WaitForChild("UiRunVisual"))

local player = Players.LocalPlayer
local busy = false

-- The short line printed after a server-driven scenario's or click's "[UITEST] {json}" (L31): tools/studio/read_owed
-- falls back to it when the full line can not be read back from the Output. Names only, at most 8 failing checks.
local RESULT_FAILS = 8
local function resultLine(res, json)
	local checks, fails = (type(res) == "table" and res.checks) or {}, {}
	local failed = 0
	for _, check in checks do
		if not check.pass then
			failed += 1
			if #fails < RESULT_FAILS then
				table.insert(fails, (string.gsub(tostring(check.name), "[,%s]", "_")))
			end
		end
	end
	local name = type(res) == "table" and tostring(res.scenario) or "?"
	return ("[UITEST] RESULT %s pass=%s checks=%d fail=%d chars=%d fails=%s"):format(
		(string.gsub(name, "%s", "_")),
		tostring(type(res) == "table" and res.pass == true),
		#checks,
		failed,
		#json,
		table.concat(fails, ",")
	)
end

-- Normal play (no harness attribute set) runs no test code: UiScenarios loads and starts its observers on the first
-- harness request (a server fixture UiTestSetup, UiTestRun, UiTestClick, UiTestScenario or a capture), or at once
-- when one is already set on join.
-- A load that errors (UiScenarios fails to compile, its require or Init throws) or never finishes must not latch the
-- harness (L42): start() reports "[UITEST] HARNESS LOAD ERROR <err>" and returns false, err, and every trigger then
-- answers with a failed result carrying that error (and fires the done relay), so an owed row reads FAIL, not TIMEOUT.
-- The next trigger tries the load again.
local LOAD_WAIT = 120 -- s a trigger waits for the load before it reports it as stuck
local UiScenarios, starting, loadError = nil, false, nil
local function start()
	if UiScenarios then
		return true
	end
	if not starting then
		starting, loadError = true, nil
		task.spawn(function()
			local ok, err = pcall(function()
				local scenarios = require(script.Parent:WaitForChild("UiScenarios"))
				scenarios.Init() -- runs once: UiScenarios is set only after it returns
				UiScenarios = scenarios
			end)
			if not ok then
				loadError = tostring(err)
				print("[UITEST] HARNESS LOAD ERROR " .. loadError)
			end
			starting = false
		end)
	end
	local deadline = os.clock() + LOAD_WAIT
	while starting and not UiScenarios do -- this trigger or another one is loading it
		if os.clock() > deadline then
			local err = ("UiScenarios did not load in %d s (its require or Init yields)"):format(LOAD_WAIT)
			print("[UITEST] HARNESS LOAD ERROR " .. err)
			return false, err
		end
		task.wait()
	end
	if UiScenarios then
		return true
	end
	return false, loadError or "UiScenarios did not load"
end

-- The answer to a trigger when UiScenarios could not be loaded.
local function loadFailure(scenario, err)
	return {
		scenario = scenario,
		pass = false,
		error = "harness load error: " .. tostring(err),
		checks = { { name = "harness_loaded", value = tostring(err), limit = "UiScenarios loads", pass = false } },
	}
end
local TRIGGERS = { "UiTestSetup", "UiTestRun", "UiTestClick", "UiTestScenario", UiRunVisual.CAPTURE_ATTR }
for _, name in TRIGGERS do
	if ReplicatedStorage:GetAttribute(name) ~= nil then
		start()
	end
	ReplicatedStorage:GetAttributeChangedSignal(name):Connect(start)
end

-- Design doc 4.24 "Harness saves": nothing runs until the server says this session writes to memory only
-- (ReplicatedStorage attribute SaveIsolated, set by Server/ServerTest/HarnessSave). A trigger set on the client
-- alone never reaches the server, so it is refused here.
local ISOLATE_WAIT = 10
local function isolated(what)
	local deadline = os.clock() + ISOLATE_WAIT
	while ReplicatedStorage:GetAttribute("SaveIsolated") ~= true do
		if os.clock() > deadline then
			warn(
				"[UITEST] REFUSED "
					.. what
					.. ": the save is not isolated. Set the trigger attribute from the Server datamodel."
			)
			return false
		end
		task.wait(0.1)
	end
	return true
end

local function refusal(scenario)
	return {
		scenario = scenario,
		pass = false,
		error = "save not isolated",
		checks = { { name = "save_isolated", value = false, limit = true, pass = false } },
	}
end

local function runAll()
	if busy then
		return
	end
	busy = true
	if not isolated("UiTestRun") then
		local res = refusal("save_isolated")
		print("[UITEST] START")
		print("[UITEST] " .. HttpService:JSONEncode(res))
		player:SetAttribute("UiTestResult", HttpService:JSONEncode({ pass = 0, fail = 1, results = { res } }))
		print("[UITEST] END pass=0 fail=1")
		busy = false
		return
	end
	local loaded, loadErr = start()
	if not loaded then
		local res = loadFailure("harness_load", loadErr)
		local json = HttpService:JSONEncode(res)
		print("[UITEST] START")
		print("[UITEST] " .. json)
		print(resultLine(res, json))
		player:SetAttribute("UiTestResult", HttpService:JSONEncode({ pass = 0, fail = 1, results = { res } }))
		print("[UITEST] END pass=0 fail=1")
		busy = false
		return
	end
	print("[UITEST] START")
	pcall(UiScenarios.PlayWithoutPasses)
	pcall(UiScenarios.DismissWelcome)
	pcall(UiScenarios.DismissDaily) -- docs/BUGS.md ui-harness-daily-popup
	local results, pass, fail = {}, 0, 0
	for _, name in UiScenarios.Names do
		local ok, res = pcall(UiScenarios.Run, name)
		if not ok then
			res = {
				scenario = name,
				pass = false,
				error = tostring(res),
				checks = { { name = "scenario_ran", value = tostring(res), limit = "no error", pass = false } },
			}
		end
		table.insert(results, res)
		if res.pass then
			pass += 1
		else
			fail += 1
		end
		print("[UITEST] " .. HttpService:JSONEncode(res))
	end
	player:SetAttribute("UiTestResult", HttpService:JSONEncode({ pass = pass, fail = fail, results = results }))
	-- Checks only a person can do (UiSpec.Clicks Manual): listed so the report shows them as MANUAL, never as passes
	for _, click in UiScenarios.ManualClicks() do
		print(("[UITEST] MANUAL %s reason=%s"):format(click.Id, click.Manual))
	end
	-- Whole scenarios only a person can do (UiSpec.ManualScenarios), run by hand with UiTestScenario
	for _, scenario in UiScenarios.ManualScenarios() do
		print(("[UITEST] MANUAL %s reason=%s"):format(scenario.Name, scenario.Manual))
	end
	pcall(UiScenarios.RestoreSetups) -- the states UiScenarios.Needs asked for go back as they were
	print(("[UITEST] END pass=%d fail=%d"):format(pass, fail))
	pcall(UiScenarios.CloseFixturePanels)
	busy = false
end

local function runClick(id)
	while busy do
		task.wait(0.1)
	end
	busy = true
	local ok, res
	local loaded, loadErr
	if isolated("UiTestClick") then
		loaded, loadErr = start()
	end
	if loaded then
		pcall(UiScenarios.DismissWelcome) -- as before a run: a lone click must not press under World 2's welcome
		pcall(UiScenarios.DismissDaily)
		ok, res = pcall(UiScenarios.RunClick, id)
	elseif loadErr ~= nil then
		ok, res = true, loadFailure("click:" .. tostring(id), loadErr)
	else
		ok, res = true, refusal("click:" .. tostring(id))
	end
	if not ok then
		res = {
			scenario = "click:" .. tostring(id),
			pass = false,
			error = tostring(res),
			checks = { { name = "click_ran", value = tostring(res), limit = "no error", pass = false } },
		}
	end
	if UiScenarios then
		pcall(UiScenarios.CloseFixturePanels)
	end
	local json = HttpService:JSONEncode(res)
	print("[UITEST] " .. json)
	print(resultLine(res, json))
	player:SetAttribute("UiTestClickResult", json)
	-- the same Studio-only relay as a UiTestScenario's (Server/ServerTest/UiTestDone), for a server-driven click
	local done = ReplicatedStorage:FindFirstChild("UiTestScenarioDone")
	if done and done:IsA("RemoteEvent") and type(id) == "string" then
		done:FireServer(id, type(res) == "table" and res.pass == true, "click")
	end
	busy = false
end

ReplicatedStorage:GetAttributeChangedSignal("UiTestRun"):Connect(function()
	if ReplicatedStorage:GetAttribute("UiTestRun") == true then
		task.spawn(runAll)
	end
end)

ReplicatedStorage:GetAttributeChangedSignal("UiTestClick"):Connect(function()
	local id = ReplicatedStorage:GetAttribute("UiTestClick")
	if type(id) == "string" and id ~= "" then
		task.spawn(runClick, id)
	end
end)

-- Short fixture-driven checks for world-pad transitions and weather states.
ReplicatedStorage:GetAttributeChangedSignal("UiTestScenario"):Connect(function()
	local name = ReplicatedStorage:GetAttribute("UiTestScenario")
	if type(name) ~= "string" or name == "" then
		return
	end
	task.spawn(function()
		while busy do
			task.wait(0.1)
		end
		busy = true
		if not isolated("UiTestScenario") then
			local json = HttpService:JSONEncode(refusal(name))
			print("[UITEST] " .. json)
			player:SetAttribute("UiTestScenarioResult", json)
			busy = false
			return
		end
		local ok, res
		local loaded, loadErr = start()
		if loaded then
			pcall(UiScenarios.PlayWithoutPasses)
			pcall(UiScenarios.DismissWelcome)
			pcall(UiScenarios.DismissDaily) -- docs/BUGS.md ui-harness-daily-popup
			ok, res = pcall(UiScenarios.Run, name)
		else
			ok, res = true, loadFailure(name, loadErr)
		end
		if not ok then
			res = {
				scenario = name,
				pass = false,
				checks = { { name = "scenario_ran", value = tostring(res), limit = "no error", pass = false } },
			}
		end
		if UiScenarios then
			pcall(UiScenarios.RestoreSetups)
			pcall(UiScenarios.CloseFixturePanels)
		end
		local json = HttpService:JSONEncode(res)
		print("[UITEST] " .. json)
		print(resultLine(res, json))
		player:SetAttribute("UiTestScenarioResult", json)
		-- Studio-only relay for a server-driven run (Server/ServerTest/UiTestDone; made only while the save is isolated):
		-- the server cannot read this client's result. Looked up, never waited for: no remote, nothing sent.
		local done = ReplicatedStorage:FindFirstChild("UiTestScenarioDone")
		if done and done:IsA("RemoteEvent") then
			done:FireServer(name, type(res) == "table" and res.pass == true)
		end
		busy = false
	end)
end)

ReplicatedStorage:GetAttributeChangedSignal(UiRunVisual.CAPTURE_ATTR):Connect(function()
	local command = ReplicatedStorage:GetAttribute(UiRunVisual.CAPTURE_ATTR)
	if type(command) == "string" and command ~= "" then
		task.spawn(UiRunVisual.Capture, command)
	end
end)

if ReplicatedStorage:GetAttribute("UiTestRun") == true then
	task.spawn(runAll)
end
