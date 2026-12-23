--!nonstrict
-- Runs the Studio scenarios still owed (docs/STUDIO_OWED.md) one by one, then sets ReplicatedStorage OwedDone = true.
-- Studio only. Do not paste this file: paste build/studio/run_owed_w<world>.lua, which `lune run tools/lune/studio_owed
-- <world>` writes from it with the world's rows in run order. Paste it into execute_luau (Server) during Play; it
-- starts the run and returns at once. Then read the results on the Client with tools/studio/read_owed.client.luau.
--   server row: ReplicatedStorage ServerTestOnly = <name>, ServerTestRun false then true; done when the server harness
--     puts ServerTestRunning back to false (ServerTestResult holds the JSON).
--   ui row: ReplicatedStorage UiTestScenario nil then <name>; done when Server/ServerTest/UiTestDone sets
--     UiTestScenarioDone = "<name>:pass" or "<name>:fail" (relayed from the client harness).
--   click row: the same with ReplicatedStorage UiTestClick = <UiSpec.Clicks Id>, done on "click:<id>:pass|fail". First
--     the server setups ui-tester runs round a click (UiSpec.ServerSetup, Server/ServerTest/UiTestSetup): 'snapshot',
--     then the click's NeedSetup ids (row.setup, from UiSpec at build time), and 'restore' after it, whatever happened.
--     A setup that fails makes the row an error without clicking.
--     Known limits (lead 2026-12-21, accepted as they are):
--       - the full 'restore' cannot undo no_passes, so studio_owed refuses a click row that needs it (L31b);
--       - studio_owed reads a click's NeedSetup from the first `Id = "<id>",` in UiSpec;
--       - rows of a branch other than leftovers get setup = {} (that UiSpec may differ), so they run without fixtures;
--       - read_owed spots a cut [UITEST] line by its "scenario" key, so a line cut before that key goes unnoticed
--         (the verdict does not depend on it).
--   Each row has a budget (seconds); past it the row is a timeout and the next one starts.
-- Results: ReplicatedStorage OwedResults (JSON list of { name, kind, viewport, result, seconds, pass, fail, fails }),
-- then OwedDone = true.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BRANCH = "leftovers" -- rows of this Branch only (docs/STUDIO_OWED.md); the place must serve that branch
local VIEWPORT = nil -- rows of this Viewport only; nil = the world's window (the list's first row's)
local WORLD = nil --[[STUDIO_OWED:WORLD]]
local OWED = nil --[[STUDIO_OWED:LIST]]
local UI_GRACE = 120 -- seconds a timed-out UI row may still take to end before the next row starts
local SETUP_BUDGET = 30 -- seconds one server setup (UiTestSetup) may take
local MAX_FAILS_KEPT = 8 -- failing server checks kept per row (the client cannot read the server's Output)

if not RunService:IsStudio() or not RunService:IsServer() then
	return "run_owed: Studio Server datamodel only"
end
if type(OWED) ~= "table" then
	return "run_owed: paste build/studio/run_owed_w<world>.lua (lune run tools/lune/studio_owed <world>), not the template"
end
local worldId = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WorldConfig")).Id
if worldId ~= WORLD then
	return ("run_owed: this list is World %s's, the place is World %s"):format(tostring(WORLD), tostring(worldId))
end
if ReplicatedStorage:GetAttribute("OwedRunning") == true then
	return "run_owed: a run is already going (OwedRunning)"
end
if not VIEWPORT then -- the world's window: the first row that is not a phone row
	for _, row in OWED do
		if row.viewport ~= "phone" then
			VIEWPORT = row.viewport
			break
		end
	end
end

local rows = {}
for _, row in OWED do
	if row.branch == BRANCH and row.viewport == VIEWPORT then
		table.insert(rows, row)
	end
end

local function waitUntil(budget, done)
	local deadline = os.clock() + budget
	while os.clock() < deadline do
		if done() then
			return true
		end
		task.wait(0.25)
	end
	return done()
end

local function runServer(row)
	if ReplicatedStorage:GetAttribute("ServerTestRunning") == true then
		waitUntil(row.budget, function()
			return ReplicatedStorage:GetAttribute("ServerTestRunning") ~= true
		end)
	end
	ReplicatedStorage:SetAttribute("ServerTestResult", nil)
	ReplicatedStorage:SetAttribute("ServerTestOnly", row.name)
	ReplicatedStorage:SetAttribute("ServerTestRun", false)
	ReplicatedStorage:SetAttribute("ServerTestRun", true)
	local ended = waitUntil(row.budget, function()
		return ReplicatedStorage:GetAttribute("ServerTestResult") ~= nil
			and ReplicatedStorage:GetAttribute("ServerTestRunning") ~= true
	end)
	ReplicatedStorage:SetAttribute("ServerTestOnly", nil)
	if not ended then
		return "timeout"
	end
	local ok, res = pcall(HttpService.JSONDecode, HttpService, ReplicatedStorage:GetAttribute("ServerTestResult"))
	if not ok or type(res) ~= "table" then
		return "error", 0, 0
	end
	local pass, fail, fails = 0, 0, {}
	for _, scenario in res.results or {} do
		for _, check in scenario.checks or {} do
			if check.pass then
				pass += 1
			else
				fail += 1
				if #fails < MAX_FAILS_KEPT then
					table.insert(
						fails,
						("%s=%s (limit %s)"):format(tostring(check.name), tostring(check.value), tostring(check.limit))
					)
				end
			end
		end
		if scenario.error then
			table.insert(fails, "error: " .. string.sub(tostring(scenario.error), 1, 200))
		end
	end
	if (res.skip or 0) > 0 and (res.pass or 0) + (res.fail or 0) == 0 then
		return "skip", pass, fail, fails
	end
	return ((res.fail or 0) == 0 and (res.pass or 0) > 0) and "pass" or "fail", pass, fail, fails
end

-- One UiSpec.ServerSetup step through Server/ServerTest/UiTestSetup: UiTestSetup = "<id>:<nonce>", done when
-- UiTestSetupDone holds the same string; UiTestSetupError names a failure. Returns nil, or the reason it failed.
local nonce = 0
local function serverSetup(id)
	nonce += 1
	local request = ("%s:owed%d_%d"):format(id, os.time(), nonce)
	ReplicatedStorage:SetAttribute("UiTestSetup", request)
	local done = waitUntil(SETUP_BUDGET, function()
		return ReplicatedStorage:GetAttribute("UiTestSetupDone") == request
	end)
	if not done then
		return id .. ": no UiTestSetupDone in " .. SETUP_BUDGET .. " s"
	end
	local err = ReplicatedStorage:GetAttribute("UiTestSetupError")
	if type(err) == "string" and string.sub(err, 1, #request) == request then
		return id .. ": " .. string.sub(err, #request + 2)
	end
	return nil
end

local function runUi(row)
	-- a ui row sets UiTestScenario, a click row UiTestClick; the relay reports "<name>:..." or "click:<id>:..."
	local trigger = row.kind == "click" and "UiTestClick" or "UiTestScenario"
	local key = (row.kind == "click" and "click:" or "") .. row.name
	if row.kind == "click" then
		local problem = serverSetup("snapshot")
		for _, id in row.setup or {} do
			if problem then
				break
			end
			problem = serverSetup(id)
		end
		if problem then
			local restoreProblem = serverSetup("restore")
			return "error", nil, nil, { "setup " .. problem, restoreProblem and ("restore " .. restoreProblem) or nil }
		end
	end
	ReplicatedStorage:SetAttribute("UiTestScenarioDone", nil)
	ReplicatedStorage:SetAttribute(trigger, nil)
	task.wait() -- a name left from a manual run must replicate as nil first, or setting it again is no change
	ReplicatedStorage:SetAttribute(trigger, row.name)
	local value
	local function ended()
		value = ReplicatedStorage:GetAttribute("UiTestScenarioDone")
		return value == key .. ":pass" or value == key .. ":fail"
	end
	local result = "timeout"
	if waitUntil(row.budget, ended) then
		result = value == key .. ":pass" and "pass" or "fail"
	else
		-- the client harness runs one scenario at a time: let this one end (its late result is kept for the reader)
		-- before the next row starts, so one timeout does not eat the next row's budget
		waitUntil(UI_GRACE, ended)
	end
	ReplicatedStorage:SetAttribute(trigger, nil)
	if row.kind == "click" then
		local problem = serverSetup("restore")
		if problem then -- state may leak into the next rows: whatever the click did, the row is an error
			return "error", nil, nil, { "restore " .. problem, "click itself: " .. result }
		end
	end
	return result
end

ReplicatedStorage:SetAttribute("OwedDone", false)
ReplicatedStorage:SetAttribute("OwedResults", nil)
ReplicatedStorage:SetAttribute("OwedRunning", true)
ReplicatedStorage:SetAttribute("OwedStartedAt", os.time())
task.spawn(function()
	local results = {}
	for i, row in rows do
		print(("[OWED] %d/%d %s %s"):format(i, #rows, row.kind, row.name))
		local started = os.clock()
		local ok, result, pass, fail, fails = pcall(row.kind == "server" and runServer or runUi, row)
		if not ok then
			warn("[OWED] " .. row.name .. ": " .. tostring(result))
			result = "error"
		end
		local entry = {
			name = row.name,
			kind = row.kind,
			viewport = row.viewport,
			result = result,
			seconds = math.floor(os.clock() - started + 0.5),
			pass = pass,
			fail = fail,
			fails = fails,
		}
		table.insert(results, entry)
		print("[OWED] " .. HttpService:JSONEncode(entry))
		ReplicatedStorage:SetAttribute("OwedResults", HttpService:JSONEncode(results))
	end
	print(("[OWED] END rows=%d"):format(#rows))
	ReplicatedStorage:SetAttribute("OwedRunning", false)
	ReplicatedStorage:SetAttribute("OwedDone", true)
end)
return ("run_owed: World %d, %d rows (branch %s, viewport %s) started; wait for ReplicatedStorage OwedDone"):format(
	worldId,
	#rows,
	BRANCH,
	tostring(VIEWPORT)
)
