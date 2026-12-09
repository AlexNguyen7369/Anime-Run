--!nonstrict
-- BRIEF: the Ascension UI's pure rules (design doc 4.52; docs/ASCENSION_SPEC.md section 9, all proposed): when the ASCEND
-- tab shows, the button's state and status, the view's texts, the confirm title, the profile title line, and the rank
-- titles and rank glow colours (Shared/AscensionLook). The drawn checks are the Studio UI scenarios ui_ascension and
-- ui_ascension_phone (Client/UiTest/UiAscension).
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.ascension_ui
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

local function distance(a, b)
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B)
end

function Tests.ascension_ui()
	local r, flag = H.report("ascension_ui")
	local look = H.module(Shared, "AscensionLook")
	local config = H.module(Shared, "AscensionConfig")
	local rebirth = H.module(Shared, "RebirthConfig")
	flag("look_module", look ~= nil)
	flag("config_module", config ~= nil and rebirth ~= nil)
	if not (look and config and rebirth) then
		return r
	end
	local MAX, TOP = config.MAX_RANK, rebirth.MAX_LEVEL

	-- 9.4: one original title and one colour per rank, none at rank 0
	local titles, colours = look.Titles or {}, look.Colours or {}
	flag("one_title_per_rank", #titles == MAX, #titles, MAX)
	flag("one_colour_per_rank", #colours == MAX, #colours, MAX)
	local seen, badTitle = {}, 0
	for _, t in titles do
		if type(t) ~= "string" or t == "" or seen[t] then
			badTitle += 1
		end
		seen[t] = true
	end
	flag("titles_named_and_unique", badTitle == 0, badTitle, 0)
	local closest = math.huge
	for i = 1, #colours do
		for j = i + 1, #colours do
			if typeof(colours[i]) == "Color3" and typeof(colours[j]) == "Color3" then
				closest = math.min(closest, distance(colours[i], colours[j]))
			else
				closest = 0
			end
		end
	end
	flag("colours_apart", closest >= 0.25, math.floor(closest * 100) / 100, 0.25)
	flag("no_title_at_rank_0", type(look.Title) == "function" and look.Title(0) == nil)
	flag("no_colour_at_rank_0", type(look.Colour) == "function" and look.Colour(0) == nil)
	flag("title_rank_1", type(look.Title) == "function" and look.Title(1) == titles[1])
	flag("colour_rank_max", type(look.Colour) == "function" and look.Colour(MAX) == colours[MAX])
	flag("title_clamped", type(look.Title) == "function" and look.Title(MAX + 5) == titles[MAX])

	-- 9.1: the tab shows from RebirthBest MAX_LEVEL or rank 1
	if type(look.TabVisible) == "function" then
		flag("tab_hidden_below", look.TabVisible(TOP - 1, 0) == false)
		flag("tab_hidden_fresh", look.TabVisible(nil, nil) == false)
		flag("tab_shown_at_best", look.TabVisible(TOP, 0) == true)
		flag("tab_shown_ascended", look.TabVisible(0, 1) == true)
	else
		flag("tab_visible_api", false)
	end

	-- 9.2: the button follows AscensionConfig.CanAscend; the status says why
	if type(look.ButtonState) == "function" then
		local low = look.ButtonState(TOP - 1, 0)
		flag("inactive_below", low.Active == false)
		flag("label_ascend_below", low.Label == "ASCEND", low.Label, "ASCEND")
		local wantLow = ("Reach rebirth %d to Ascend (now %d)"):format(TOP, TOP - 1)
		flag("status_below", low.Status == wantLow, low.Status, wantLow)
		local ready = look.ButtonState(TOP, 3)
		flag("active_at_top", ready.Active == true)
		flag("status_ready", ready.Status == "Ready to Ascend", ready.Status, "Ready to Ascend")
		local maxed = look.ButtonState(TOP, MAX)
		flag("inactive_at_max", maxed.Active == false)
		flag("label_max", maxed.Label == "MAX", maxed.Label, "MAX")
		flag("status_max", maxed.Status == "Max ascension reached", maxed.Status, "Max ascension reached")
		local agree = true
		for level = 0, TOP + 1 do
			for rank = 0, MAX do
				agree = agree and look.ButtonState(level, rank).Active == config.CanAscend(level, rank)
			end
		end
		flag("active_matches_server_rule", agree)
	else
		flag("button_state_api", false)
	end

	-- 9.2 / 9.3 texts from AscensionConfig
	local function text(name, ...)
		local fn = look[name]
		return type(fn) == "function" and fn(...) or nil
	end
	local rankWant = ("ASCENSION RANK 3 / %d"):format(MAX)
	flag("rank_text", text("RankText", 3) == rankWant, text("RankText", 3), rankWant)
	flag("points_singular", text("PointsText", 1) == "1 ASCENSION POINT", text("PointsText", 1))
	flag("points_plural", text("PointsText", 2) == "2 ASCENSION POINTS", text("PointsText", 2))
	local luckWant = ("x%d Luck (Ascension x%d)"):format(config.LUCK_PER_RANK, config.LuckMulti(3))
	flag("gives_luck", text("GivesLuckText", 2) == luckWant, text("GivesLuckText", 2), luckWant)
	local pointWant = config.POINTS_PER_ASCENSION == 1 and "+1 Ascension Point"
		or ("+%d Ascension Points"):format(config.POINTS_PER_ASCENSION)
	flag("gives_point", text("GivesPointText") == pointWant, text("GivesPointText"), pointWant)
	flag("confirm_title", text("ConfirmTitle", 3) == "ASCEND TO RANK 4?", text("ConfirmTitle", 3))
	flag("resets_line", look.Resets == "RESETS: Rebirth level, Money", look.Resets)
	-- DD 4.52 (owner readings 2026-12-09): everything but the rebirth level and Money, stat points and World 2 named
	local stays = type(look.Stays) == "string" and look.Stays or ""
	local missing = {}
	for _, item in { "Everything else", "stat points", "World 2" } do
		if not string.find(stays, item, 1, true) then
			table.insert(missing, item)
		end
	end
	flag("stays_lists_kept", #missing == 0, #missing == 0 and "all" or table.concat(missing, ","), "all")
	-- owner answer PR #42 Q4 (2026-12-09): the confirm card says rebirth Luck and the speed bonus restart at level 0
	local restart = type(look.ConfirmRestart) == "string" and look.ConfirmRestart or ""
	local restartMissing = {}
	for _, item in { "Luck", "speed bonus", "level 0" } do
		if not string.find(restart, item, 1, true) then
			table.insert(restartMissing, item)
		end
	end
	flag(
		"confirm_restart_line",
		#restartMissing == 0,
		#restartMissing == 0 and restart or ("missing " .. table.concat(restartMissing, ",")),
		"Luck, speed bonus, level 0"
	)
	-- one short line: it must fit the phone card's single line at 13 px (ASCENSION_SPEC 9.3)
	flag("confirm_restart_short", #restart > 0 and #restart <= 48, #restart, "1..48 chars")
	flag("profile_none", text("ProfileText", 0) == "None yet", text("ProfileText", 0))
	local profileWant = "Rank 3 · " .. tostring(titles[3])
	flag("profile_rank", text("ProfileText", 3) == profileWant, text("ProfileText", 3), profileWant)
	return r
end

return Tests
