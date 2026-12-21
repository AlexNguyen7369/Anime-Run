--!nonstrict
-- Offline test of Client/UiTest/ClickRemotes (L35): a click that opens a registered panel also sends
-- Remotes.PanelOpened(<that panel's PanelSwitch name>) (docs/ANALYTICS_SPEC.md "PanelOpened remote": PanelSwitch fires
-- it whenever a registered panel opens). Split(fired, opened) puts exactly one such call per panel the click opened
-- aside; every other call stays and is judged by Expect.Remote: a PanelOpened for a panel that did not open, a second
-- one for the same panel, one with extra arguments, and any other remote.
-- Run from the repo root: `lune run tools/lune/click_remotes_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, tostring(detail or "")))
	end
end

local path = ROOT .. "/src/client/UiTest/ClickRemotes.luau"
local ClickRemotes
if fs.isFile(path) then
	local okLoad, chunk = pcall(luau.load, fs.readFile(path), { debugName = "ClickRemotes" })
	ClickRemotes = okLoad and chunk() or nil
end
check("module_loads", type(ClickRemotes) == "table" and type(ClickRemotes.Split) == "function", path)

local function names(list)
	local out = {}
	for _, f in list do
		table.insert(out, f.name .. "(" .. table.concat(f.args, ",") .. ")")
	end
	return table.concat(out, " ")
end
local function split(fired, opened)
	if not (ClickRemotes and ClickRemotes.Split) then
		return { { name = "unsplit", args = {} } }, {}
	end
	return ClickRemotes.Split(fired, opened)
end
local function call(name, ...)
	return { name = name, args = { ... } }
end

-- the Daily pill opens Daily: its PanelOpened is part of the click
local kept, aside = split({ call("PanelOpened", "Daily") }, { Daily = true })
check("opened_panel_report_set_aside", #kept == 0 and #aside == 1, names(kept))
-- a report for a panel the click did not open stays (a stray open)
kept = split({ call("PanelOpened", "Shop") }, { Daily = true })
check("other_panel_report_kept", #kept == 1 and kept[1].args[1] == "Shop", names(kept))
-- nothing opened: every report stays
kept = split({ call("PanelOpened", "Daily") }, {})
check("no_open_report_kept", #kept == 1, names(kept))
-- one report per opened panel: a second one stays
kept = split({ call("PanelOpened", "Daily"), call("PanelOpened", "Daily") }, { Daily = true })
check("second_report_kept", #kept == 1, names(kept))
-- gameplay remotes always stay, beside a set-aside report
kept, aside = split({ call("PanelOpened", "Daily"), call("DailyClaim") }, { Daily = true })
check("gameplay_remote_kept", #kept == 1 and kept[1].name == "DailyClaim" and #aside == 1, names(kept))
-- a report with extra arguments is not PanelSwitch's
kept = split({ call("PanelOpened", "Daily", "x") }, { Daily = true })
check("extra_args_kept", #kept == 1, names(kept))
-- the opened set is not changed by the split
local opened = { Daily = true }
split({ call("PanelOpened", "Daily") }, opened)
check("opened_not_mutated", opened.Daily == true)
-- the remote's name is the analytics one (AnalyticsEvents.PANEL_REMOTE)
local events = fs.readFile(ROOT .. "/src/server/AnalyticsEvents.luau")
local remote = string.match(events, 'AnalyticsEvents%.PANEL_REMOTE = "([%w_]+)"')
check("remote_name_matches_server", ClickRemotes and ClickRemotes.REMOTE == remote, tostring(remote))

-- the harness uses it on both remote checks (click and key), with the panels the click opened
local scenarios = fs.readFile(ROOT .. "/src/client/UiTest/UiScenarios.luau")
local _, uses = string.gsub(scenarios, "ClickRemotes%.Split%(", "")
check("harness_uses_split_twice", uses == 2, uses)

-- L35 also: open_daily_claimed's daily_button_follows_server_daily_last reads the HUD Daily pill's countdown. HudChrome
-- writes "%d:%02d:%02d" (one hour digit under 10 h); the harness's parse must read that, at 1 and at 2 hour digits.
local hud = fs.readFile(ROOT .. "/src/client/HudChrome.client.luau")
local hudFormat = string.match(hud, 'dailyText%.Text = string%.format%("([^"]+)"')
local test = fs.readFile(ROOT .. "/src/client/UiTest/UiBoostsRebirth.luau")
local parse = string.match(test, 'local hh, mm, ss = string%.match%(text, "([^"]+)"%)')
check("daily_parse_found", hudFormat ~= nil and parse ~= nil, tostring(hudFormat) .. " / " .. tostring(parse))
if hudFormat and parse then
	for _, left in { 6 * 3600 + 12 * 60 + 37, 23 * 3600 + 59 * 60 + 59, 5 } do
		local shown = string.format(hudFormat, left // 3600, left // 60 % 60, left % 60)
		local hh, mm, ss = string.match(shown, parse)
		local back = hh and (tonumber(hh) * 3600 + tonumber(mm) * 60 + tonumber(ss))
		check("daily_parse_reads_" .. shown, back == left, tostring(back))
	end
end

print(("[CLICK_REMOTES] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
