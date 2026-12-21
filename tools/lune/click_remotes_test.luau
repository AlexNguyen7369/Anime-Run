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
-- (review) exactly these two call sites: the kept list replaces what is judged, and the opened set is
-- Click.openedPanels of the panels seen just before the press (not a wider set, not every declared panel)
check(
	"key_split_call_site",
	string.find(
		scenarios,
		"local fired = ClickRemotes.Split(Click.firedSince(preSpy), Click.openedPanels(prePanels))",
		1,
		true
	) ~= nil
)
check(
	"click_split_call_site",
	string.find(scenarios, "fired = ClickRemotes.Split(fired, Click.openedPanels(prePanels))", 1, true) ~= nil
)
-- both prePanels snapshots are the panels' real Visible (PanelSwitch reports on Visible turning true)
local _, snaps = string.gsub(scenarios, "\t+prePanels%[p%] = o and o%.Visible\n", "")
check("pre_panels_are_visible_snapshots", snaps == 2, snaps)
-- PanelSwitch sends the name as its only argument (Split keeps any report with more)
local switch = fs.readFile(ROOT .. "/src/client/PanelSwitch.luau")
check("panel_switch_reports_name_only", string.find(switch, "remote:FireServer(name)", 1, true) ~= nil)

-- (review) Click.openedPanels itself, run on fake panels: only hidden before AND visible after, only declared
-- PanelSwitch panels, under their PanelSwitch name. (Loaded from UiScenarios' own text with its helpers stubbed.)
local NAMES = { ["DailyBoosts/ModalBackdrop"] = "Daily", ["ShopUi/Backdrop"] = "Shop", ["RacerTeam/Panel"] = "Team" }
local PANELS = { "DailyBoosts/ModalBackdrop", "ShopUi/Backdrop", "RacerTeam/Panel", "Foo/Panel" }
local openedPanels
do
	local s = string.find(scenarios, "function Click.openedPanels(prePanels)", 1, true)
	local e = s and string.find(scenarios, "\nend\n", s, true)
	if s and e then
		local now = {}
		local env = setmetatable({
			Click = {},
			UiSpec = { PanelSwitch = { Names = NAMES } },
			allPanels = function()
				return PANELS
			end,
			findPath = function(p)
				return now[p]
			end,
		}, { __index = _G })
		local ok, chunk =
			pcall(luau.load, string.sub(scenarios, s, e + 4), { debugName = "openedPanels", environment = env })
		if ok then
			chunk()
			openedPanels = function(pre, after)
				table.clear(now)
				for p, visible in after do
					now[p] = { Visible = visible }
				end
				return env.Click.openedPanels(pre)
			end
		end
	end
end
check("opened_panels_loads", openedPanels ~= nil)
local function keys(t)
	local out = {}
	for k in t or {} do
		table.insert(out, k)
	end
	table.sort(out)
	return table.concat(out, ",")
end
if openedPanels then
	local D, S, T, F = PANELS[1], PANELS[2], PANELS[3], PANELS[4]
	check("opened_hidden_to_visible", keys(openedPanels({ [D] = false }, { [D] = true })) == "Daily")
	check("opened_not_if_visible_before", keys(openedPanels({ [D] = true }, { [D] = true })) == "")
	check("opened_not_if_missing_before", keys(openedPanels({}, { [D] = true })) == "")
	check("opened_not_if_hidden_after", keys(openedPanels({ [D] = false }, { [D] = false })) == "")
	check("opened_not_if_missing_after", keys(openedPanels({ [D] = false }, {})) == "")
	check("opened_not_undeclared_name", keys(openedPanels({ [F] = false }, { [F] = true })) == "")
	local both = openedPanels({ [D] = false, [S] = true, [T] = false }, { [D] = true, [S] = false, [T] = true })
	check("opened_each_switch_name", keys(both) == "Daily,Team", keys(both))
	-- end to end: a click that opened Team (as its Expect.Panels says) but also reported Shop keeps the Shop report
	local kept2 = split({ call("PanelOpened", "Team"), call("PanelOpened", "Shop") }, both)
	check("stray_report_beside_open_kept", #kept2 == 1 and kept2[1].args[1] == "Shop", names(kept2))
end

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

-- (review) dailyButton itself, run on a fake pill: it reads the Caption label (HudChrome pill(): the TextButton's Text
-- is ""), and a claimed countdown passes within DailyBoosts.TimerTolerance at one and at two hour digits (HudChrome
-- refreshes every 0.25 s, so the label lags the harness's clock by up to a second).
local spec = fs.readFile(ROOT .. "/src/client/UiTest/UiSpec.luau")
local offText = string.match(spec, 'DailyText = { %[false%] = "([^"]+)"')
local onText = string.match(spec, 'DailyText = { %[false%] = "[^"]+", %[true%] = "([^"]+)" }')
local tolerance = tonumber(string.match(spec, "TimerTolerance = (%d+)"))
check("spec_countdown_is_hud_format", onText ~= nil and onText == hudFormat, tostring(onText))
local dailyButton
do
	local s = string.find(test, "\tlocal function dailyButton()", 1, true)
	local e = s and string.find(test, "\n\tend\n", s, true)
	if s and e and offText and onText and tolerance then
		local env = setmetatable({
			h = {},
			DB = { Daily = "pill", DailyText = { [false] = offText, [true] = onText }, TimerTolerance = tolerance },
			os = { time = os.time },
		}, { __index = _G })
		local cur = {}
		env.attr = function(n)
			return cur.attr(n)
		end
		env.today = function()
			return cur.today()
		end
		local src = string.sub(test, s, e + 5) .. "return dailyButton\n"
		local ok, chunk = pcall(luau.load, src, { debugName = "dailyButton", environment = env })
		if ok then
			local fn = chunk()
			dailyButton = function(claimed, nowLeft, buttonText, captionText)
				local now = 20000 * 86400 + (86400 - nowLeft)
				local caption = captionText
					and {
						Text = captionText,
						IsA = function(_, c)
							return c == "TextLabel"
						end,
					}
				local button = {
					Text = buttonText,
					IsA = function(_, c)
						return c == "TextButton"
					end,
					FindFirstChild = function(_, n)
						return n == "Caption" and caption or nil
					end,
				}
				env.h.find = function(p)
					return p == "pill" and button or nil
				end
				env.os.time = function()
					return now
				end
				cur.today = function()
					return now // 86400
				end
				cur.attr = function(n)
					return n == "DailyLast" and (claimed and now // 86400 or now // 86400 - 1) or nil
				end
				local _, _, passed = fn()
				return passed
			end
		end
	end
end
check("daily_button_loads", dailyButton ~= nil)
if dailyButton then
	local function clock(left)
		return string.format(hudFormat, left // 3600, left // 60 % 60, left % 60)
	end
	for _, left in { 6 * 3600 + 12 * 60 + 37, 15 * 3600 + 4 * 60 + 9 } do
		local digits = left >= 36000 and "2" or "1"
		check("daily_exact_" .. digits .. "h", dailyButton(true, left, "", clock(left)) == true)
		check("daily_lag_1s_" .. digits .. "h", dailyButton(true, left, "", clock(left + 1)) == true)
		check("daily_off_5s_" .. digits .. "h", dailyButton(true, left, "", clock(left + 5)) == false)
	end
	-- the hour loses a digit while the label lags: 10:00:00 is still shown at 9:59:59 left
	check("daily_lag_across_hour_digit", dailyButton(true, 36000 - 1, "", clock(36000)) == true)
	check("daily_claimed_words_fail", dailyButton(true, 5000, "", offText) == false)
	check("daily_unclaimed_words_pass", dailyButton(false, 5000, "", offText) == true)
	check("daily_unclaimed_clock_fails", dailyButton(false, 5000, "", clock(5000)) == false)
	-- the button's own Text is not what is drawn: a countdown there with the Caption saying "Daily" fails
	check("daily_reads_caption_not_text", dailyButton(true, 5000, clock(5000), offText) == false)
	check("daily_no_caption_fails", dailyButton(false, 5000, offText, nil) == false)
	check("daily_prefix_kept", dailyButton(true, 5000, "", "x" .. clock(5000)) == false)
end

print(("[CLICK_REMOTES] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
