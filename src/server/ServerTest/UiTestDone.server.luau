--!nonstrict
-- Studio only, test harness: tells the server datamodel that a UiTestScenario ended (docs/STUDIO_OWED.md, L23 lead
-- 2026-12-21). The client UI harness keeps its result on its own LocalPlayer, which does not replicate, so a run driven
-- from the server (tools/studio/run_owed.server.luau) waits on this instead of a fixed sleep.
--   RemoteEvent ReplicatedStorage.UiTestScenarioDone, made here only in Studio and only once the session's save is
--   isolated (SaveIsolated, Server/ServerTest/HarnessSave). Client/UiTest/UiTestHarness fires it (name, pass[, "click"]) after
--   a scenario's or click's "[UITEST] {json}" line; nothing else makes it or listens to it.
--   ReplicatedStorage attribute UiTestScenarioDone = "<name>:pass" or "<name>:fail" for the scenario the server asked
--   for (ReplicatedStorage UiTestScenario), or "click:<id>:pass|fail" for the click it asked for (UiTestClick, fired
--   with kind "click"), from the session's test player only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end

local UiTestDone = {
	REMOTE = "UiTestScenarioDone",
	ATTRIBUTE = "UiTestScenarioDone",
	MAX_NAME = 64, -- UI scenario names are short ids (ui_runner_view_isolates_bad_rig is 31)
}

-- The session's test player: Studio Play's own player, the first to join. A second client in a multi-client test
-- cannot report for it.
local function testPlayer()
	return Players:GetPlayers()[1]
end

local function onDone(player, name, pass, kind)
	if player ~= testPlayer() then
		return
	end
	if type(name) ~= "string" or #name == 0 or #name > UiTestDone.MAX_NAME or string.find(name, "[^%w_]") then
		return
	end
	if type(pass) ~= "boolean" or (kind ~= nil and kind ~= "click") then
		return
	end
	-- only the scenario or click the server asked for: a stale or invented name never ends a wait
	local asked = ReplicatedStorage:GetAttribute(kind == "click" and "UiTestClick" or "UiTestScenario")
	if asked ~= name then
		return
	end
	local prefix = kind == "click" and "click:" or ""
	ReplicatedStorage:SetAttribute(UiTestDone.ATTRIBUTE, prefix .. name .. ":" .. (pass and "pass" or "fail"))
end

local function make()
	if
		ReplicatedStorage:GetAttribute("SaveIsolated") ~= true or ReplicatedStorage:FindFirstChild(UiTestDone.REMOTE)
	then
		return
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = UiTestDone.REMOTE
	remote.OnServerEvent:Connect(onDone)
	remote.Parent = ReplicatedStorage
end

ReplicatedStorage:GetAttributeChangedSignal("SaveIsolated"):Connect(make)
make()
