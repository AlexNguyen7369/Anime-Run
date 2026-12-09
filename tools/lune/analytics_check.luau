-- Analytics source scan (design doc 7 "Analytics", owner 2026-12-09; docs/ANALYTICS_SPEC.md). Offline, from the repo root:
--   lune run tools/lune/analytics_check      (exit 1 on any failure)
-- 1. Every Money and Gems change in src/server (MoneyService.Award / AddGems / Spend / SpendGems / Collect, and a direct
--    write of the Money leaderstat) has an AnalyticsEvents call within the next LOOKAHEAD lines, or carries the tag
--    "analytics: not logged" with its reason. MoneyService itself, PlayerData's load, AdminService (admin commands are
--    not player economy) and the tests are left out. So a new source or sink fails here until it is logged.
-- 2. Every panel Client/PanelSwitch registers is in AnalyticsEvents.PANELS, so the server never refuses a real panel.
-- The behaviour (amounts, types, once-only steps, the remote's guard) is Server/ServerTest/AnalyticsTests.
local fs = require("@lune/fs")
local process = require("@lune/process")

local LOOKAHEAD = 12
local SKIP = {
	["src/server/MoneyService.luau"] = "the wallet itself",
	["src/server/PlayerData.luau"] = "the load sets the saved balance",
	["src/server/AdminService.luau"] = "admin commands are not player economy (docs/ANALYTICS_SPEC.md)",
}

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print("FAIL " .. name .. (detail and (": " .. detail) or ""))
	end
end

local function walk(dir, out)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			walk(path, out)
		elseif name:match("%.luau$") then
			table.insert(out, path)
		end
	end
	return out
end
local function lines(source)
	local out, n = {}, 0
	for line in (source .. "\n"):gmatch("(.-)\n") do
		n += 1
		out[n] = line
	end
	return out
end

-- 1. Currency changes ----------------------------------------------------------------------------------------------------
local CHANGES = {
	"MoneyService%)?%.Award%(",
	"MoneyService%)?%.AddGems%(",
	"MoneyService%)?%.Spend%(",
	"MoneyService%)?%.SpendGems%(",
	"MoneyService%)?%.Collect%(",
	"[mM]oney%.Value%s*%-=",
	"[mM]oney%.Value%s*=%s*0%s*$",
}
local found = 0
for _, path in walk("src/server", {}) do
	if not SKIP[path] and not path:find("/ServerTest/", 1, true) then
		local all = lines(fs.readFile(path))
		for n, line in all do
			local code = line:gsub("%-%-.*$", "")
			for _, pattern in CHANGES do
				if code:find(pattern) then
					found += 1
					local logged = line:find("analytics: not logged", 1, true) ~= nil
					for k = n, math.min(n + LOOKAHEAD, #all) do
						if all[k]:find("AnalyticsEvents%.") then
							logged = true
						end
					end
					check("logged_" .. path .. ":" .. n, logged, "no AnalyticsEvents call after this change")
					break
				end
			end
		end
	end
end
check("currency_changes_found", found >= 15, tostring(found) .. " found")

-- 2. Panels ----------------------------------------------------------------------------------------------------------------
local analytics = fs.readFile("src/server/AnalyticsEvents.luau")
local block = analytics:match("AnalyticsEvents%.PANELS = (%b{})") or ""
local allowed = {}
for name in block:gmatch("([%w_]+)%s*=%s*true") do
	allowed[name] = true
end
local registered = {}
for _, path in walk("src/client", {}) do
	if path:find("/UiTest/", 1, true) then
		continue -- the Studio UI tests' own probe panels
	end
	local source = fs.readFile(path)
	for name in source:gmatch('Register%(%s*"([%w_]+)"') do
		registered[name] = path
	end
	-- a name held in a local (BossGuideUi's NAME) or a table of panels (RacerUiController's racerPanels)
	local named = source:match('local NAME = "([%w_]+)"')
	if named and source:find("Register%(NAME") then
		registered[named] = path
	end
	local tbl = source:match("local racerPanels = (%b{})")
	if tbl then
		for name in tbl:gmatch("([%w_]+)%s*=") do
			registered[name] = path
		end
	end
end
local count = 0
for name, path in registered do
	count += 1
	check("panel_allowed_" .. name, allowed[name] == true, "registered in " .. path .. ", not in AnalyticsEvents.PANELS")
end
check("panels_found", count >= 10, tostring(count) .. " found")

print(string.format("analytics_check: pass %d, fail %d", pass, fail))
process.exit(fail == 0 and 0 or 1)
