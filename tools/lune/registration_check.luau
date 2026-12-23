-- Tests that no run reaches, and literal passes (audit 2026-11-29 T-10, T-11, T-20, T-31; docs/audit/2026-11-29/tests.md).
-- Reads the test sources as text (no engine). Checks:
--   T-10 every scenario function exported by a ServerTest/*Tests.luau module (`function Tests.<name>(`) is assigned in
--        Scenarios.luau or pinned in tools/lune/offline_suite.luau as "<Module>.<name>"; every Scenarios.<name> is in
--        TestConfig.Scenarios or OnDemand (or ONLY_WIRED below, with a reason); every UI scenario function
--        (`ui_<name>` defined in UiTest) is named as a string somewhere else in UiTest (Names, FixtureChecks,
--        ManualScenarios, a Needs or OnDemand row);
--   T-31 every UI After handler (`after.<name>`) is used by a click in UiSpec.luau;
--   T-11 no `flag("<name>", true)` literal pass in either test folder;
--   T-20 every src/client/*.client.luau and src/server/*Service.luau is named in at least one test file (ServerTest,
--        UiTest, or a tools/lune test that offline_suite runs), or is in UNTESTED with a reason.
-- Run from the repo root:  lune run tools/lune/registration_check       exit 1 on any failed check.
local fs = require("@lune/fs")
local process = require("@lune/process")

local SERVER = "src/server/ServerTest"
local UI = "src/client/UiTest"

-- Scenario functions registered in Scenarios.luau but deliberately in no TestConfig list.
local ONLY_WIRED = {
	plaza_build_pending = "PlazaBuildTests.PENDING is empty since the merchants (2026-11-25): nothing to run",
	harness_scripts_guard_studio = "an Edit-mode manual run only (lead 2026-12-21): it reads Script.Source, which needs plugin security; offline cover: tools/lune/harness_guard_check",
}
-- Exported functions of *Tests modules that are helpers, not scenarios (called by a scenario, never run alone).
local HELPERS = {}
-- Client scripts and services no test names yet (audit T-20). Empty on purpose: every row needs a reason.
local UNTESTED = {}

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail and tostring(detail) or ""))
	end
end

local function files(dir, pattern)
	local out = {}
	local function walk(d)
		for _, name in fs.readDir(d) do
			local path = d .. "/" .. name
			if fs.isDir(path) then
				walk(path)
			elseif string.match(name, pattern) then
				table.insert(out, path)
			end
		end
	end
	walk(dir)
	table.sort(out)
	return out
end
local function read(path)
	return fs.readFile(path)
end

local scenarios = read(SERVER .. "/Scenarios.luau")
local testConfig = read(SERVER .. "/TestConfig.luau")
local suite = fs.isFile("tools/lune/offline_suite.luau") and read("tools/lune/offline_suite.luau") or ""

-- T-10, server: every Tests.<name> function is reachable
for _, path in files(SERVER, "Tests%.luau$") do
	local module = string.match(path, "([%w_]+)%.luau$")
	local src = read(path)
	for name in string.gmatch(src, "\nfunction Tests%.([%w_]+)%(") do
		local key = module .. "." .. name
		-- builders (make) and capitalised helpers (RaceProgressTests.Geometry) are not scenarios
		if not HELPERS[key] and name ~= "make" and not string.match(name, "^%u") then
			local assigned = string.find(scenarios, "%." .. name .. "[%s\n]*=") ~= nil
				or string.find(scenarios, "function Scenarios%." .. name .. "%(") ~= nil
			local pinned = string.find(suite, '"' .. key .. '"', 1, true) ~= nil
			check("server_reachable_" .. key, assigned or pinned, "not in Scenarios.luau and not in offline_suite")
		end
	end
end
-- every Scenarios.<name> is in a TestConfig list
local registered = {}
for name in string.gmatch(scenarios, "\nfunction Scenarios%.([%w_]+)%(") do
	registered[name] = true
end
for name in string.gmatch(scenarios, "\n%s*Scenarios%.([%w_]+) =") do
	registered[name] = true
end
for name in registered do
	if name ~= "Run" and name ~= "track" and string.sub(name, 1, 1) ~= "_" and not ONLY_WIRED[name] then
		check(
			"server_listed_" .. name,
			string.find(testConfig, '"' .. name .. '"', 1, true) ~= nil,
			"in Scenarios.luau but in no TestConfig list"
		)
	end
end

-- T-10, UI: every ui_<name> scenario function is named somewhere else
local uiFiles = files(UI, "%.luau$")
local uiText = {}
for _, path in uiFiles do
	uiText[path] = read(path)
end
local defined = {}
for path, src in uiText do
	for _, pattern in
		{ "function [%w_]+%.(ui_[%w_]+)%(", "[%w_]+%.(ui_[%w_]+) = function", '%["(ui_[%w_]+)"%] = function' }
	do
		for name in string.gmatch(src, pattern) do
			defined[name] = defined[name] or path
		end
	end
end
for name in defined do
	local quoted = 0
	for _, src in uiText do
		for _ in string.gmatch(src, '"' .. name .. '"') do
			quoted += 1
		end
		-- run from inside another scenario (UiContracts: ui_contracts calls scenarios.ui_checkpoints(res))
		for before in string.gmatch(src, "([%w_]*)%s+[%w_]+%." .. name .. "%(res%)") do
			if before ~= "function" then
				quoted += 1
			end
		end
	end
	check("ui_reachable_" .. name, quoted > 0, "no list names it (UiScenarios.Names, FixtureChecks, ManualScenarios)")
end

-- every UiTest module is required by another (UiRaceProgressMap's own Run() is reached by nothing)
for path in uiText do
	local module = string.match(path, "([%w_]+)%.luau$")
	if module ~= "UiTestHarness.client" and not string.match(path, "%.client%.luau$") then
		local required = false
		for other, src in uiText do
			if
				other ~= path and (string.find(src, "%." .. module .. "%)") or string.find(src, '"' .. module .. '"%)'))
			then
				required = true
			end
		end
		check("ui_module_required_" .. module, required, "no UiTest file requires it")
	end
end

-- T-31: every After handler is used by a click
local spec = uiText[UI .. "/UiSpec.luau"] or ""
-- Clicks UiSpec takes from another UiTest module (`require(...("<Module>")).Click`, e.g. LifecycleUiAuditTests): the
-- names in that module's own `.Click = { ... }` table's After list count as listed too (L20c, lead 2026-12-21).
local moduleAfter = {}
for module in string.gmatch(spec, 'require%(script%.Parent:WaitForChild%("([%w_]+)"%)%)%.Click') do
	local src = uiText[UI .. "/" .. module .. ".luau"] or ""
	local block = string.match(src, "\n[%w_]+%.Click = (%b{})")
	for list in string.gmatch(block or "", "After = (%b{})") do
		for name in string.gmatch(list, '"([%w_]+)"') do
			moduleAfter[name] = module
		end
	end
end
local function clickListed(name)
	return string.find(spec, '"' .. name .. '"', 1, true) ~= nil or moduleAfter[name] ~= nil
end
for path, src in uiText do
	for name in string.gmatch(src, "\n%s*after%.([%w_]+) = function") do
		check("after_used_" .. name, clickListed(name), "no click lists it")
	end
	for name in string.gmatch(src, "\n%s*function after%.([%w_]+)%(") do
		check("after_used_" .. name, clickListed(name), "no click lists it")
	end
	local _ = path
end

-- T-11: no literal pass
for _, dir in { SERVER, UI } do
	for _, path in files(dir, "%.luau$") do
		local src = read(path)
		for name in string.gmatch(src, 'flag%("([%w_]+)", true%)') do
			check("no_literal_pass_" .. name, false, path)
		end
	end
end

-- T-20: every client script and service is named by a test
local testText = {}
for _, dir in { SERVER, UI } do
	for _, path in files(dir, "%.luau$") do
		table.insert(testText, read(path))
	end
end
-- The offline tests of client scripts in tools/lune (run as tool("<name>", "lune", { "run", "tools/lune/<name>" })), but
-- only those offline_suite runs: a file there that no run reaches names nothing (2026-12-21, L20).
for name in string.gmatch(suite, '"run", "tools/lune/([%w_]+)"') do
	local path = "tools/lune/" .. name .. ".luau"
	if fs.isFile(path) then
		table.insert(testText, read(path))
	end
end
local function named(name)
	for _, src in testText do
		if string.find(src, name, 1, true) then
			return true
		end
	end
	return false
end
for _, path in files("src/client", "%.client%.luau$") do
	if not string.find(path, "/UiTest/", 1, true) then
		local name = string.match(path, "([%w_]+)%.client%.luau$")
		check("client_tested_" .. name, UNTESTED[name] ~= nil or named(name), "no test file names it")
	end
end
for _, name in fs.readDir("src/server") do
	local service = string.match(name, "^([%w_]+Service)%.luau$")
	if service then
		check("service_tested_" .. service, UNTESTED[service] ~= nil or named(service), "no test file names it")
	end
end

print(("[REGISTRATION] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
