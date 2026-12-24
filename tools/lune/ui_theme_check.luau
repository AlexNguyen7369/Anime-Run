-- UI theme fix pass (2026-12-08; docs/HUD_LAYOUT_SPEC.md section 8 "Theme", design doc 4.45 / 4.46 fonts, HUD_LAYOUT_SPEC
-- section 7 reduced motion and gamepad focus; section 7 below, 2026-12-21: the phone team row, design doc 4.27). Offline:
-- a unit test of UiTheme.SnapRadius plus source scans of the
-- code-built UI (files headed "GENERATED from" are left to their generator, ui/tooling/gen_atlas.py).
--   lune run tools/lune/ui_theme_check      (from the repo root; exit 1 on any failure)
-- A line that keeps its own dark outline on purpose carries the tag "theme: own outline" with its reason.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print("FAIL " .. name .. (detail and (": " .. detail) or ""))
	end
end

-- Source files ----------------------------------------------------------------------------------------------------------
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
local files = {}
for _, path in walk("src", {}) do
	local source = fs.readFile(path)
	if not source:find("GENERATED from", 1, true) then
		files[path] = source
	end
end
local function lines(source)
	local out, n = {}, 0
	for line in (source .. "\n"):gmatch("(.-)\n") do
		n += 1
		out[n] = line
	end
	return out
end

-- 3. SnapRadius: nearest token, ties round up, the same whatever order the Radius table was built in -------------------
do
	local env = {
		Enum = roblox.Enum,
		Font = roblox.Font,
		Color3 = roblox.Color3,
		UDim = roblox.UDim,
		Vector2 = roblox.Vector2,
		ColorSequence = roblox.ColorSequence,
		math = math,
		string = string,
		table = table,
		pairs = pairs,
		ipairs = ipairs,
	}
	local UiTheme = luau.load(fs.readFile("src/shared/UiTheme.luau"), { debugName = "UiTheme", environment = env })()
	local snap = UiTheme.SnapRadius
	check("snap_exposed", type(snap) == "function", "UiTheme.SnapRadius missing")
	if type(snap) == "function" then
		local want = {
			[0] = 0,
			[1] = 8,
			[3] = 8,
			[4] = 8,
			[6] = 8,
			[8] = 8,
			[9] = 8,
			[10] = 12,
			[11] = 12,
			[12] = 12,
			[13] = 12,
			[14] = 16,
			[15] = 16,
			[16] = 16,
			[20] = 16,
			[24] = 24,
			[999] = 999,
		}
		local orders = {
			{ "S", "M", "L" },
			{ "L", "M", "S" },
			{ "M", "L", "S" },
			{ "M", "S", "L" },
			{ "L", "S", "M" },
			{ "S", "L", "M" },
		}
		local tokens = { S = 8, M = 12, L = 16 }
		for _, order in orders do
			local radius = {}
			for _, key in order do
				radius[key] = tokens[key]
			end
			UiTheme.Radius = radius
			for px, expected in want do
				local got = snap(px)
				check(
					"snap_" .. px .. "_" .. table.concat(order),
					got == expected,
					"got " .. tostring(got) .. ", want " .. expected
				)
			end
		end
	end
end

-- 1. Kit fonts: no Gotham, Nunito or Fredoka in the tooltip and the VS banner (design doc 4.46 popups and banners).
-- Not Client/TeamUi, for good: Team Select keeps Nunito (owner 2026-12-08, "keep Nunito"; design doc 4.45, and
-- UiSpec.Theme.GuiFontFamilies.RacerTeam). docs/OWNER_QUESTIONS.md 2026-12-08 is answered.
for _, path in { "src/client/UiTooltip.luau", "src/client/EnemyShowdown.client.luau" } do
	local source = files[path] or ""
	for _, banned in { "Enum.Font.Gotham", "Nunito", "FredokaOne", "UiTheme.Font" } do
		local at = source:find(banned, 1, true)
		check("font_" .. path .. "_" .. banned, at == nil, "still uses " .. banned)
	end
end

-- 2. One outline: the outline colour is UiTheme.Outline, never pasted; no other dark stroke without the tag -------------
local function dark(line)
	for r, g, b in line:gmatch("fromRGB%(%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*%)") do
		if tonumber(r) <= 60 and tonumber(g) <= 60 and tonumber(b) <= 70 then
			return true
		end
	end
	return line:find("Color3%.new%(%s*0%s*,%s*0%s*,%s*0%s*%)") ~= nil
end
for path, source in files do
	if path ~= "src/shared/UiTheme.luau" then
		local clean = true
		for n, line in lines(source) do
			local where = path .. ":" .. n
			if line:find("fromRGB%(%s*18%s*,%s*22%s*,%s*43%s*%)") then
				clean = false
				check("outline_pasted_" .. where, false, "use UiTheme.Outline")
			end
			local strokeLine = line:lower():find("stroke") or line:find("OUTLINE%s*=")
			if strokeLine and dark(line) and not line:find("theme: own outline", 1, true) then
				clean = false
				check("outline_dark_" .. where, false, "a dark stroke colour: UiTheme.Outline, or tag it")
			end
		end
		if clean then
			check("outline_" .. path, true)
		end
	end
end

-- 3. Corner radii on the 8 / 12 / 16 tokens (0 and 24+ pills are left alone) --------------------------------------------
local TOKENS = { [0] = true, [8] = true, [12] = true, [16] = true }
for path, source in files do
	for n, line in lines(source) do
		local where = path .. ":" .. n
		for px in line:gmatch("CornerRadius%s*=%s*UDim%.new%(%s*0%s*,%s*(%d+)%s*%)") do
			local v = tonumber(px)
			check("radius_" .. where, TOKENS[v] or v >= 24, px .. " px is off the tokens")
		end
		for px in line:gmatch("UiTheme%.Corner%([^,%)]+,%s*(%d+)%s*%)") do
			local v = tonumber(px)
			check("radius_" .. where, TOKENS[v] or v >= 24, px .. " px is off the tokens")
		end
	end
end

-- 4. Reduced Motion and REDUCED EFFECTS through Client/UiMotion's switches ----------------------------------------------
for _, path in
	{
		"src/client/PortalMotionView.client.luau",
		"src/client/AltarMotionView.client.luau",
		"src/client/HubPieceMotion.client.luau",
	}
do
	local source = files[path] or ""
	check(
		"motion_uses_uimotion_" .. path,
		source:find('WaitForChild("UiMotion")', 1, true) ~= nil,
		"does not require UiMotion"
	)
	check(
		"motion_no_own_read_" .. path,
		source:find("ReducedMotionEnabled", 1, true) == nil,
		"reads ReducedMotionEnabled itself"
	)
	check(
		"motion_no_own_attr_" .. path,
		source:find('"ReduceEffects"', 1, true) == nil,
		"reads the ReduceEffects attribute itself"
	)
end
do
	local motion = files["src/client/UiMotion.luau"] or ""
	check(
		"uimotion_reduced_motion",
		motion:find("function UiMotion.ReducedMotion()", 1, true) ~= nil,
		"UiMotion.ReducedMotion missing"
	)
	check(
		"uimotion_reduce_effects",
		motion:find("function UiMotion.ReduceEffects()", 1, true) ~= nil,
		"UiMotion.ReduceEffects missing"
	)
end

-- 5. Gamepad focus: the pickers set a first selection --------------------------------------------------------------------
for _, path in { "src/client/StarterPick.client.luau", "src/client/GiftPicker.luau" } do
	local source = files[path] or ""
	check("focus_take_" .. path, source:find("focus.Take(", 1, true) ~= nil, "no PopupFocus Take")
	check("focus_release_" .. path, source:find("focus.Release()", 1, true) ~= nil, "no PopupFocus Release")
end
do
	local source = files["src/client/SlotPicker.luau"] or ""
	check("focus_slot_picker", source:find("GuiService.SelectedObject", 1, true) ~= nil, "SlotPicker sets no selection")
end

-- 6. Footer plate (lead's Studio run 2026-12-09: "REBIRTH LEVEL 20" 88 px on a 78 px plate at UIScale 0.611): the plate's
-- width in the panel's units, from the text's screen px and the UIScales above it, holds the text with room on both sides
do
	local env = {
		Enum = roblox.Enum,
		Font = roblox.Font,
		Color3 = roblox.Color3,
		UDim = roblox.UDim,
		Vector2 = roblox.Vector2,
		ColorSequence = roblox.ColorSequence,
		math = math,
		string = string,
		table = table,
		pairs = pairs,
		ipairs = ipairs,
	}
	local UiTheme = luau.load(fs.readFile("src/shared/UiTheme.luau"), { debugName = "UiTheme", environment = env })()
	local units = UiTheme.FooterPlateUnits
	check("footer_plate_exposed", type(units) == "function", "UiTheme.FooterPlateUnits missing")
	if type(units) == "function" then
		-- text px, the UIScale product, pad: the plate on screen (units x scale) is the text plus pad x 2 x scale a side
		for _, case in
			{
				{ 88, 0.611, 10 }, -- the lead's run: REBIRTH LEVEL 20 at desktop 1271x601
				{ 80, 0.611, 10 }, -- REBIRTH LEVEL 9
				{ 88, 1, 10 },
				{ 88, 0.45, 10 }, -- a phone
				{ 120, 0.3, 10 },
				{ 0, 0.611, 10 },
			}
		do
			local text, scale, pad = case[1], case[2], case[3]
			local onScreen = units(text, scale, pad) * scale
			local side = (onScreen - text) / 2
			check(
				("footer_plate_holds_%d_at_%.3f"):format(text, scale),
				side >= 2 and math.abs(side - 2 * pad * scale) <= 1,
				("plate %.1f px for %d px text (%.1f a side)"):format(onScreen, text, side)
			)
		end
		check("footer_plate_scale_zero_safe", units(88, 0, 10) >= 88 + 40, tostring(units(88, 0, 10)))
	end
	local tall = UiTheme.FooterPlateHeightUnits
	check("footer_plate_height_exposed", type(tall) == "function", "UiTheme.FooterPlateHeightUnits missing")
	if type(tall) == "function" then
		-- line box units, text px high, scale, pad: 3 px or more of plate above and below the text on screen
		for _, case in { { 28, 16, 0.611, 10 }, { 38, 16, 0.45, 10 }, { 47, 16, 0.3, 10 }, { 20, 16, 0.611, 10 } } do
			local box, text, scale, pad = case[1], case[2], case[3], case[4]
			local side = (tall(box, text, scale, pad) * scale - text) / 2
			check(
				("footer_plate_height_%d_at_%.3f"):format(box, scale),
				side >= 3 and tall(box, text, scale, pad) >= box + pad,
				("%.1f px above and below"):format(side)
			)
		end
	end
	local style = fs.readFile("src/client/IndexAnimeStyle.luau")
	check(
		"footer_plate_uses_units",
		style:find("UiTheme.FooterPlateUnits(", 1, true) ~= nil,
		"Dojo.FooterPlate does not size by UiTheme.FooterPlateUnits"
	)
	check(
		"footer_plate_uses_height",
		style:find("UiTheme.FooterPlateHeightUnits(", 1, true) ~= nil,
		"Dojo.FooterPlate does not size by UiTheme.FooterPlateHeightUnits"
	)
end

-- 7. Phone team row (design doc 4.27, owner 2026-12-21; HUD_LAYOUT_SPEC "Hidden while a panel is open"): at viewport
-- height 500 or less (PanelBandMath.PHONE_MAX_HEIGHT) the team row hides while a panel is open, on the same condition as
-- the Auto / Upgrade pair (one shared test, PanelBandMath.HideUnderPanel); taller screens and no open panel keep it drawn.
-- The drawn checks are Studio ui_panels (UiSpec.HiddenWhilePanelOpen "phone_band") and ui_hitboxes (OpenTeam).
do
	local band = luau.load(fs.readFile("src/shared/PanelBandMath.luau"), {
		debugName = "PanelBandMath",
		environment = { type = type, math = math },
	})()
	local hide = band.HideUnderPanel
	check("team_row_shared_condition_exposed", type(hide) == "function", "PanelBandMath.HideUnderPanel missing")
	if type(hide) == "function" then
		for _, case in
			{
				{ 406, true, true }, -- the lead's phone-band window, a panel open
				{ 500, true, true }, -- the limit is inclusive
				{ 375, false, false }, -- no panel open: drawn
				{ 501, true, false }, -- taller screens keep it drawn
				{ 768, true, false },
				{ nil, true, false }, -- no camera yet
			}
		do
			local got = hide(case[1], case[2])
			check(
				("hide_under_panel_%s_%s"):format(tostring(case[1]), tostring(case[2])),
				got == case[3],
				("got %s, want %s"):format(tostring(got), tostring(case[3]))
			)
		end
	end
	local chrome = fs.readFile("src/client/HudChrome.client.luau")
	check(
		"pair_uses_shared_condition",
		chrome:find("BandMath.HideUnderPanel(", 1, true) ~= nil,
		"HudChrome does not hide the Auto / Upgrade pair through PanelBandMath.HideUnderPanel"
	)
	local team = fs.readFile("src/client/TeamHud.client.luau")
	check(
		"team_row_uses_shared_condition",
		team:find("BandMath.HideUnderPanel(", 1, true) ~= nil and team:find("PanelSwitch.AnyOpen()", 1, true) ~= nil,
		"TeamHud does not hide the row through PanelBandMath.HideUnderPanel(..., PanelSwitch.AnyOpen())"
	)
	check(
		"team_row_follows_panels",
		team:find("PanelSwitch.OnChange(", 1, true) ~= nil,
		"TeamHud does not re-check the row when a panel opens or closes (PanelSwitch.OnChange)"
	)
	local spec = fs.readFile("src/client/UiTest/UiSpec.luau")
	check(
		"team_row_declared_hidden_phone_band",
		spec:find('["RacerHud/Level/Team"] = "phone_band"', 1, true) ~= nil,
		'UiSpec.HiddenWhilePanelOpen has no ["RacerHud/Level/Team"] = "phone_band"'
	)
end

-- 8. Text floor (design doc 4.42 "Nothing under 13 px"; lead 2026-12-21, docs/BUGS.md index-frame-min-text-size): the
-- shared chrome's scaled texts never shrink under 13 px at any frame scale. AnimeSkin's floorLimit is run on stand-in
-- constraints; every MinTextSize the three style modules write is the floor, except the 4.27 phone tab exception.
do
	local skin = fs.readFile("src/client/AnimeSkin.luau")
	local index = fs.readFile("src/client/IndexAnimeStyle.luau")
	local quest = fs.readFile("src/client/QuestAnimeStyle.luau")
	check(
		"text_floor_is_13",
		skin:find("local TEXT_FLOOR = 13\n") ~= nil and index:find("local TEXT_FLOOR = 13 ") ~= nil
	)
	local body = skin:match("\n(local function floorLimit%(limit, size, floor%)\n.-\nend)\n")
	check("floor_limit_found", body ~= nil, "AnimeSkin has no local function floorLimit(limit, size, floor)")
	if body then
		local fn = luau.load("local TEXT_FLOOR = 13\n" .. body .. "\nreturn floorLimit", {
			debugName = "floorLimit",
			environment = { math = math },
		})()
		for _, size in { 4, 6, 10, 12.2, 13, 20, 43.8, 72 } do
			local limit = fn({ MinTextSize = 1, MaxTextSize = 100 }, size)
			check(
				("floor_limit_at_%s"):format(size),
				limit.MinTextSize == 13 and limit.MaxTextSize == math.max(size, 13),
				("min %s max %s"):format(limit.MinTextSize, limit.MaxTextSize)
			)
			-- a tab (4.42 toolbar: 14 px or more)
			local tab = fn({ MinTextSize = 1, MaxTextSize = 100 }, size, 14)
			check(
				("tab_floor_limit_at_%s"):format(size),
				tab.MinTextSize == 14 and tab.MaxTextSize == math.max(size, 14),
				("min %s max %s"):format(tab.MinTextSize, tab.MaxTextSize)
			)
		end
		-- a lower floor than 13 is never honoured
		local low = fn({ MinTextSize = 1, MaxTextSize = 100 }, 20, 6)
		check("floor_limit_never_under_13", low.MinTextSize == 13, low.MinTextSize)
	end
	-- Every MinTextSize write in the shared chrome: the floor (TEXT_FLOOR / floorLimit), or the 4.27 exception
	-- (a line under a phoneRailTab test)
	for path, source in
		{
			["src/client/AnimeSkin.luau"] = skin,
			["src/client/IndexAnimeStyle.luau"] = index,
			["src/client/QuestAnimeStyle.luau"] = quest,
		}
	do
		local all = lines(source)
		for n, line in all do
			if line:find("MinTextSize%s*=") and not line:find("^%s*%-%-") then
				local floor = line:find("TEXT_FLOOR", 1, true) ~= nil
				local exception = (all[n - 1] or ""):find("phoneRailTab(", 1, true) ~= nil
				check(("text_floor_%s:%d"):format(path, n), floor or exception, line)
			end
		end
	end
	-- The roles go through the floor; the heading's kanji and sub line carry it (4.46 decoration is not exempt)
	check("racer_fixed_role_floored", skin:find("label.TextSize = math.max(size, TEXT_FLOOR)", 1, true) ~= nil)
	check(
		"index_frame_role_floored",
		skin:find('floorLimit(limit, size, role == "Tab" and TAB_FLOOR or nil)', 1, true) ~= nil
	)
	-- 4.42 toolbar: tab text 14 px or more
	check("tab_floor_is_14", skin:find("local TAB_FLOOR = 14\n") ~= nil)
	check(
		"tab_caption_floored",
		skin:find('floorLimit(caption:FindFirstChildOfClass("UITextSizeConstraint"), 20, TAB_FLOOR)', 1, true) ~= nil
	)
	check("quest_tab_floored", select(2, quest:gsub('role == "Tab" and Skin.TabFloor', "")) == 2)
	check("quest_role_floored", quest:find("Skin.FloorLimit(limit, size,", 1, true) ~= nil)
	check("heading_kanji_floored", index:find("for _, label in { kanji, sub } do", 1, true) ~= nil)
	-- the 4.27 exception: only Backpack and Market mark their tabs
	local marked = {}
	for path, source in files do
		if source:find('SetAttribute("AnimeRailTab", true)', 1, true) then
			table.insert(marked, (path:match("([^/]+)%.client%.luau$") or path))
		end
	end
	table.sort(marked)
	check(
		"rail_tabs_only_backpack_market",
		table.concat(marked, ",") == "BackpackUi,MarketUi",
		table.concat(marked, ",")
	)
end

-- 9. Text floor outside the shared chrome (L13b, lead 2026-12-21; docs/BUGS.md index-tabs-no-14-floor,
-- inventory-tabs-min-1, team-text-floor): no literal MinTextSize under 13 in the client (the 4.27 phone tab exception
-- sits under a phoneRailTab test); the Index's tabs, the SIDEKICKS / RELICS copies and the Team page's tabs keep 14.
do
	for path, source in files do
		if path:find("^src/client/") and not path:find("/UiTest/") then
			local all = lines(source)
			for n, line in all do
				local value = line:match("MinTextSize%s*=%s*(%d+%.?%d*)")
				if value and not line:find("^%s*%-%-") then
					local exception = (all[n - 1] or ""):find("phoneRailTab(", 1, true) ~= nil
					check(("literal_min_text_%s:%d"):format(path, n), tonumber(value) >= 13 or exception, line)
				end
			end
		end
	end
	local index = fs.readFile("src/client/IndexAnimeStyle.luau")
	local _, uses = index:gsub("tabFloor%(", "")
	check("index_tabs_floored", uses >= 3, uses .. " tabFloor( found, want the helper and both caption passes")
	check("index_tab_floor_is_14", index:find("local TAB_FLOOR = 14 ", 1, true) ~= nil)
	local inventory = fs.readFile("src/client/RollToast/Ui/InventoryTabs.luau")
	check("inventory_side_tabs_14", inventory:find("limit.MinTextSize = 14", 1, true) ~= nil)
	local team = fs.readFile("src/client/TeamUi.client.luau")
	check("team_fit_text_floor", team:find("MinTextSize = TEXT_FLOOR", 1, true) ~= nil)
	-- (L22: the tabs' floor is the page-wide floorText, tabs at TAB_FLOOR)
	check("team_tabs_floored", team:find("(isTab[d] and TAB_FLOOR or TEXT_FLOOR) / floorK", 1, true) ~= nil)
	check("team_floors_13_14", team:find("local TEXT_FLOOR, TAB_FLOOR = 13, 14", 1, true) ~= nil)
end

-- 10. Index card (L13b item 4, lead 2026-12-21 option b "taller card"; docs/BUGS.md index-card-text-under-13): at the
-- smallest resting scales judged, each card text box is tall enough for its floor (odds and multi 14 px, name and
-- Equip 13), the art field keeps about its old size (97 desktop, 82.5 phone), the scroll fades over 16 units, and
-- ui_layout's grid model (UiResponsive.Grids) has the same cell heights.
do
	local index = fs.readFile("src/client/IndexAnimeStyle.luau")
	local block = index:match("\nlocal CARD = (%b{})")
	check("index_card_table", block ~= nil, "IndexAnimeStyle has no local CARD = { ... }")
	if block then
		local card = luau.load("return " .. block, { debugName = "CARD", environment = {} })()
		for _, variant in { "Desktop", "Phone" } do
			local c, scale = card[variant], card.Scale and card.Scale[variant]
			check(("card_%s_scale_judged"):format(variant), type(scale) == "number" and scale > 0)
			if c and scale then
				for part, floor in { Name = 13, Equip = 13, Info = 14, Odds = 14 } do
					local px = (c[part] or 0) * scale
					check(("card_%s_%s_%dpx"):format(variant, part, floor), px >= floor, ("%.2f px"):format(px))
				end
				local art = c.Cell - (card.Pad + c.Equip + card.Gap + c.Info + card.NameGap + c.Name + card.Gap)
				local old = variant == "Desktop" and 97 or 82.5
				check(("card_%s_art_kept"):format(variant), art >= old - 2, ("art %s, was %s"):format(art, old))
				check(
					("card_%s_odds_inside_art"):format(variant),
					card.Pad + c.Odds <= art,
					("%s > %s"):format(card.Pad + c.Odds, art)
				)
			end
		end
		check("card_scroll_fade_16", card.Fade == 16, card.Fade)
		-- 4.42 spacing: 12 card padding, 8 inside a card
		check("card_padding_12", card.Pad == 12, card.Pad)
		check("card_gaps_8", card.Gap == 8 and card.NameGap == 8, ("%s / %s"):format(card.Gap, card.NameGap))
		check("card_between_12", card.Between == 12, card.Between)
		check("card_strip_inside_art", index:find("UDim2.fromOffset(0, art - CARD.Strip)", 1, true) ~= nil)
		check("card_fade_built", index:find('"AnimeScrollFade"', 1, true) ~= nil)
		local responsive = fs.readFile("src/client/UiTest/UiResponsive.luau")
		local gallery = responsive:match('%["RacerIndex/Panel/Face/GridHost/Gallery"%] = (%b{})') or ""
		local want = ("CellHeight = { Desktop = %d, Phone = %d }"):format(card.Desktop.Cell, card.Phone.Cell)
		check("grid_model_gallery_cells", gallery:find(want, 1, true) ~= nil, want)
		check("grid_model_gallery_gap_12", gallery:find("Gap = 12,", 1, true) ~= nil)
		check(
			"grid_model_card_pages",
			responsive:find(
				("CARD_PAGE_CELLS.CellHeight = { Desktop = %d, Phone = %d }"):format(card.Desktop.Cell, card.Phone.Cell),
				1,
				true
			) ~= nil
		)
		local _, floors = index:gsub("cardText%(", "")
		check("card_texts_floored", floors >= 5, floors .. " cardText( (helper + name, info, odds, equip)")
	end
end

-- 11. Team page fixed text (L22, docs/BUGS.md team-fixed-text-under-13): every fixed-size text on the page is drawn
-- times the Fit scale k = window height / 1080, so each is raised to ceil(13 / k) (tabs 14) where its own size is
-- smaller, at layout and as texts are added; no inline rich-text size is a bare literal. The drawn sizes are Studio's
-- (ui_fix_text_floor's Team block at a short window).
do
	local team = fs.readFile("src/client/TeamUi.client.luau")
	check("team_floor_text_fn", team:find("local function floorText(d)", 1, true) ~= nil)
	check("team_floor_on_add", team:find("panel.DescendantAdded:Connect", 1, true) ~= nil)
	check(
		"team_floor_in_layout",
		team:find("floorK = k\n%s*for _, d in panel:GetDescendants%(%) do\n%s*floorText%(d%)") ~= nil
	)
	check("team_no_literal_rich_size", team:find('size="%d') == nil, "an inline <font size> literal")
	check("team_cruise_rebuilt_on_layout", team:find("floorText%(d%)\n%s*end\n%s*cruiseText%(%)") ~= nil)
	check("team_tabs_listed", team:find("for _, b in tabButtons do\n%s*isTab%[b%] = true") ~= nil)
end

-- 12. Duel panels in the shared band (DUEL_SPEC 3 rewritten, owner 2026-12-21; leftovers L24): DuelUi fits its panels
-- through Client/PanelBand.Fit at the frame's width, the L10 DuelArea special case is gone from the code and the tests,
-- and ui_layout judges both panels as band panels (UiSpec.BandPanels; the band checks' loop takes their prefixes).
do
	local duel = fs.readFile("src/client/DuelUi.client.luau")
	check("duel_panels_band_fit", duel:find("PanelBand.Fit(frame, AnimeSkin.Units.W)", 1, true) ~= nil)
	local left = {}
	for path, source in files do
		-- (the offline test asserts its absence by name)
		local code = not path:find("/ServerTest/", 1, true)
		if code and (source:find("DuelArea", 1, true) or source:find("DuelFit", 1, true)) then
			table.insert(left, path)
		end
	end
	table.sort(left)
	check("duel_area_retired", #left == 0, table.concat(left, ", "))
	local spec = fs.readFile("src/client/UiTest/UiSpec.luau")
	local bandPanels = spec:match("UiSpec.BandPanels = (%b{})") or ""
	check("duel_pick_band_panel", bandPanels:find('["DuelUi/PickPanel"] = 1200', 1, true) ~= nil)
	check("duel_invite_band_panel", bandPanels:find('["DuelUi/InvitePanel"] = 1200', 1, true) ~= nil)
	local scenarios = fs.readFile("src/client/UiTest/UiScenarios.luau")
	check(
		"duel_band_checks",
		scenarios:find("UiSpec.RacerPanelBand.Panels[panelPath] or UiSpec.Duel.Panels[panelPath]", 1, true) ~= nil
	)
	-- The relay panels share the band too (docs/RELAY_SPEC.md section 7, 2026-12-21; L43 sync of rec7): RelayUi fits
	-- them through PanelBand.Fit at the frame's width, so ui_layout must judge both as UiSpec.BandPanels (offline guard
	-- of the merged BandPanels table; the Studio band checks need the entries to solve their AnimeAspect).
	local relay = fs.readFile("src/client/RelayUi.client.luau")
	check("relay_panels_band_fit", relay:find("PanelBand.Fit(frame, AnimeSkin.Units.W)", 1, true) ~= nil)
	check("relay_panel_band_panel", bandPanels:find('["RelayUi/RelayPanel"] = 1200', 1, true) ~= nil)
	check("relay_invite_band_panel", bandPanels:find('["RelayUi/InvitePanel"] = 1200', 1, true) ~= nil)
end

-- 13. The boss Team HUD at the 13 px floor (docs/BUGS.md boss-prep-text-fits; BOSS_EVENT_SPEC "Team HUD"): since the
-- shared chrome floors every role at 13 px (section 8), a role box sized in plain units overflows at a small scale. The
-- grid's cells and the footer plate are sized by Shared/BossHudFit from the frame's scale; Scenarios.boss_hud_fit judges
-- the numbers at the UI tests' windows with the client's texts, which must match the client's.
do
	local boss = fs.readFile("src/client/BossEventUi.client.luau")
	check("boss_hud_cells_fit", boss:find("BossHudFit.CellSize(g.k, cellNames, g.Small)", 1, true) ~= nil)
	check(
		"boss_hud_plate_fit",
		boss:find("BossHudFit.PlateSize(g.k, { NOTE_TEXT, TEAM_WARNING_TEXT }, g.W, c.W, g.Small)", 1, true) ~= nil
	)
	local place = boss:match("local function placeCell%(cell%)(.-)\nend") or ""
	check(
		"boss_hud_name_row_from_fit",
		place:find("cellFit.Caption", 1, true) ~= nil and place:find("UnitSize.Caption", 1, true) == nil
	)
	check("boss_hud_no_fixed_cells", boss:find("CELL_W", 1, true) == nil and boss:find("CELL_H", 1, true) == nil)
	-- Phones (owner ruling 2026-12-24, "Boss Team HUD on phones"): the band and the grid come from BossHudFit.Grid, which
	-- Scenarios.boss_hud_fit judges; on a phone the grid's rows wrap and scroll up and down (fewer shown)
	check(
		"boss_hud_grid_from_fit",
		boss:find("local grid = BossHudFit.Grid(", 1, true) ~= nil
			and boss:find("local band = grid.Band\n", 1, true) ~= nil
			and boss:find("g.Place(list, c.X, listY, c.W, grid.ListH)", 1, true) ~= nil
	)
	check(
		"boss_hud_phone_rows_scroll",
		boss:find('local wraps = grid.Scroll == "Y"', 1, true) ~= nil
			and boss:find("wraps and Enum.ScrollingDirection.Y or Enum.ScrollingDirection.X", 1, true) ~= nil
			and boss:find("wraps and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical", 1, true) ~= nil
	)
	check("boss_hud_names_relayout", boss:find("cellNames = names", 1, true) ~= nil)
	local test = fs.readFile("src/server/ServerTest/BossHudFitTests.luau")
	for _, name in { "NOTE_TEXT", "TEAM_WARNING_TEXT" } do
		local value = boss:match("local " .. name .. ' = "([^"]+)"')
		check(
			"boss_hud_test_" .. string.lower(name),
			value ~= nil and test:find("local " .. name .. ' = "' .. value .. '"', 1, true) ~= nil,
			tostring(value)
		)
	end
	check(
		"boss_hud_test_width",
		boss:find("HUD_WIDTH, BOSSES_WIDTH = 560 * WIDE, 820 * WIDE", 1, true) ~= nil
			and test:find("local HUD_WIDTH = 820 * FRAME.W / 920", 1, true) ~= nil
	)
	-- the test's and the fit's other copies of the client's units (adoption review): the frame, the content rect, the
	-- cell's name row and padding, and the footer plate must be the client's, or boss_hud_fit judges another layout
	local skin = fs.readFile("src/client/AnimeSkin.luau")
	local index = fs.readFile("src/client/IndexAnimeStyle.luau")
	local hudFit = fs.readFile("src/shared/BossHudFit.luau")
	local units = skin:match("\nSkin%.Units = (%b{})") or ""
	local function unit(name)
		return units:match("[\n,{]%s*" .. name .. " = (%d+)")
	end
	local frame = index:match("\nlocal FRAME = (%b{})")
	local frameUnits = frame and luau.load("return " .. frame, { debugName = "FRAME", environment = {} })() or {}
	check(
		"boss_hud_test_frame",
		frame ~= nil
			and test:find(
					("local FRAME = { W = %d, H = %d, PhoneW = %d, PhoneH = %d }"):format(
						frameUnits.W or -1,
						frameUnits.H or -1,
						frameUnits.PhoneW or -1,
						frameUnits.PhoneH or -1
					),
					1,
					true
				)
				~= nil,
		tostring(frame)
	)
	local bleed = boss:match("local LIST_BLEED = (%d+)")
	local content = ("local CONTENT = { Left = %s, Top = %s, PhoneTop = %s, Bottom = %s, Gap = %s, Inner = %s, Bleed = %s }"):format(
		tostring(unit("Left")),
		tostring(unit("Top")),
		tostring(unit("PhoneTop")),
		tostring(unit("Bottom")),
		tostring(unit("Gap")),
		tostring(unit("Inner")),
		tostring(bleed)
	)
	check("boss_hud_test_content", test:find(content, 1, true) ~= nil, content)
	local caption = skin:match("Skin%.UnitSize = {[^}]-Caption = (%d+)")
	check(
		"boss_hud_fit_caption",
		caption ~= nil and hudFit:find("Caption = " .. caption .. ",", 1, true) ~= nil,
		tostring(caption)
	)
	check(
		"boss_hud_fit_pad",
		unit("Inner") ~= nil
			and hudFit:find("Pad = " .. unit("Inner") .. ", -- Client/AnimeSkin.Units.Inner", 1, true) ~= nil,
		tostring(unit("Inner"))
	)
	-- the footer plate: AnimeSkin places it at x 303/920, 312/920 wide, its top 60 above the frame's bottom, 28 tall
	check(
		"boss_hud_fit_plate",
		skin:find("footer.Position = UDim2.new(303 / 920, 0, 1, -g.px(60))", 1, true) ~= nil
			and skin:find("footer.Size = UDim2.new(312 / 920, 0, 0, g.px(28))", 1, true) ~= nil
			and hudFit:find("X = 303 / 920,", 1, true) ~= nil
			and hudFit:find("W = 312 / 920,", 1, true) ~= nil
			and hudFit:find("H = 28, -- units", 1, true) ~= nil
			and hudFit:find("Bottom = 32,", 1, true) ~= nil
	)
end

-- 14. Rebirth gates read the highest rebirth (design doc 4.52, owner 2026-12-09: unlocks, the 4.36 gates and the World 2
-- gate use RebirthBest via RebirthConfig.Best). A UI test that lowers RebirthLevel below a gate must lower RebirthBest
-- too, or a save that has rebirthed keeps the gate open and the "below" checks fail (ui_boss_guide
-- no_prompt_below_rebirth_1, leftovers L33). Tests that only read the current level (the cost, the footer's level line:
-- 4.52 keeps those on RebirthLevel) are listed.
do
	local LEVEL_ONLY = {
		["UiFixHud.luau"] = true, -- rebirth bar colours (RebirthConfig.CanRebirth) and the footer's level line
	}
	local dir = "src/client/UiTest"
	for _, name in fs.readDir(dir) do
		if name:match("%.luau$") and not LEVEL_ONLY[name] then
			local src = fs.readFile(dir .. "/" .. name)
			if src:find('SetAttribute("RebirthLevel"', 1, true) then
				check(
					"rebirth_best_pinned_" .. name,
					src:find('SetAttribute("RebirthBest"', 1, true) ~= nil,
					"sets RebirthLevel but not RebirthBest"
				)
			end
		end
	end
end

-- 15. The Index card's name row (docs/BUGS.md index-card-name-width, leftovers L36; Shared/IndexCardFit, proposed): the
-- Gallery's name row and cell grow for the longest name at 13 px. Scenarios.index_card_fit judges the numbers; here the
-- fit's copies of the card's sizes must be the client's, and the client and the ui_layout grid model must use it.
do
	local index = fs.readFile("src/client/IndexAnimeStyle.luau")
	local fit = fs.readFile("src/shared/IndexCardFit.luau")
	local block = index:match("\nlocal CARD = (%b{})")
	if block then
		local card = luau.load("return " .. block, { debugName = "CARD", environment = {} })()
		local want = {
			("Fit.Name = { Desktop = %d, Phone = %d }"):format(card.Desktop.Name, card.Phone.Name),
			("Fit.Scale = { Desktop = %s, Phone = %s }"):format(card.Scale.Desktop, card.Scale.Phone),
			("Fit.HostMargin, Fit.Inset, Fit.Between, Fit.MaxWidth, Fit.Pad = 112, 14, %d, 178, %d"):format(
				card.Between,
				card.Pad
			),
		}
		for i, line in want do
			check("index_fit_matches_card_" .. i, fit:find(line, 1, true) ~= nil, line)
		end
		check("index_fit_floor_is_name_floor", fit:find("Fit.FLOOR = " .. card.Floor.Name, 1, true) ~= nil)
	end
	-- without the CARD block the four checks above would vanish silently (adoption review)
	check("index_card_block_found", block ~= nil)
	-- the host the Gallery fits in is the frame less 112 (fit.HostMargin; adoption review)
	check("index_fit_host_margin", index:find("host.Size = UDim2.fromOffset(w - 112,", 1, true) ~= nil)
	-- the art field keeps its base size and the text stack is laid from the grown cell's bottom, so the grown row takes
	-- the added height and nothing overlaps the art (BUGS index-card-name-width "the art field keeps its size")
	check("index_art_keeps_size", index:find("local art = cardArt(card)\n", 1, true) ~= nil)
	check("index_stack_from_grown_bottom", index:find("local y = card.Cell + grow - CARD.Pad", 1, true) ~= nil)
	check("index_name_above_grown_row", index:find("y -= CARD.NameGap + card.Name + grow", 1, true) ~= nil)
	check("index_fit_columns", index:find("local cols = phone and 3 or 7", 1, true) ~= nil)
	check(
		"index_fit_max_width",
		index:find("math.min(178, math.floor((width - (cols - 1) * between) / cols))", 1, true) ~= nil
	)
	check("index_fit_inset", index:find("local width = host.Size.X.Offset - 14", 1, true) ~= nil)
	check("index_name_row_grows", index:find("UDim2.new(1, -2 * CARD.Pad, 0, card.Name + grow)", 1, true) ~= nil)
	check("index_cell_grows", index:find("CARD.Desktop).Cell + nameGrow()", 1, true) ~= nil)
	check("index_name_wraps", index:find("name.TextWrapped = true", 1, true) ~= nil)
	-- a grown row holds more lines, not bigger text (4.42's one item-name size): the largest size is one line's
	check(
		"index_name_capped_one_line",
		index:find(
			"limit.MaxTextSize = math.max(math.floor(name.AbsoluteSize.Y * line / row), limit.MinTextSize)",
			1,
			true
		)
				~= nil
			and index:find(
					'name:GetPropertyChangedSignal%("AbsoluteSize"%):Connect%(function%(%)\n%s*capName%(name%)'
				)
				~= nil
	)
	local skin = fs.readFile("src/client/IndexAnimeStyle.luau")
	local fw, pw = skin:match("local FRAME = {[^}]-W = (%d+),"), skin:match("local FRAME = {[^}]-PhoneW = (%d+),")
	check(
		"index_fit_frame_widths",
		fit:find(("Fit.FrameW = { Desktop = %s, Phone = %s }"):format(tostring(fw), tostring(pw)), 1, true) ~= nil,
		("frame %s / %s"):format(tostring(fw), tostring(pw))
	)
	local responsive = fs.readFile("src/client/UiTest/UiResponsive.luau")
	check("index_model_grows", responsive:find("gallery.Grow[variant] = fit.Grow(names, variant)", 1, true) ~= nil)
	local gallery = responsive:match('%["RacerIndex/Panel/Face/GridHost/Gallery"%] = (%b{})') or ""
	check(
		"index_model_margin",
		gallery:find("HostMargin = 112,", 1, true) ~= nil and gallery:find("MaxWidth = 178,", 1, true) ~= nil
	)
	local scenarios = fs.readFile("src/client/UiTest/UiScenarios.luau")
	check(
		"index_model_used",
		scenarios:find("gridModel.CellHeight[variant] + (gridModel.Grow and gridModel.Grow[variant] or 0)", 1, true)
			~= nil
	)
end

-- 16. Team page scaled text from DojoScroll (docs/BUGS.md team-bonus-link-floor, leftovers L36 part 2; test-writer
-- adoption: the first guard only looked for "TextScaled = false" within 4 lines of the call, on any label). DojoScroll.Text
-- and DojoScroll.Link make TextScaled labels with no UITextSizeConstraint, which the page's floorText skips (it floors
-- fixed sizes) and nothing holds at 13 px: the Team Bonus "View" link drew 11 px at 1271 x 406 and 1 px in W2. For each
-- such call in TeamUi the label is followed through the file (Link's child LinkLabel, and the local the call is bound to):
-- every top-level write to its TextScaled / TextSize / fitText before the first layout() is replayed in order, and it
-- must end either fitText'd (a 13 px MinTextSize) or TextScaled = false with an explicit TextSize, which must evaluate
-- (TeamUi's own textSize and fonts) to a size inside the label's box (Link: 0.8 of the button's height), on a label
-- under the panel that floorText walks. A write inside a function or after layout(), or the label passed on or aliased,
-- is a failure (it could undo the fix where floorText never looks again); the only "TextScaled = true" in TeamUi is
-- fitText's own (no loop turns the label back to scaled).
do
	local TEAM = "src/client/TeamUi.client.luau"
	local team = fs.readFile(TEAM)
	local L = lines(team)
	local dojo = fs.readFile("src/client/DojoScroll.luau")
	local function esc(s)
		return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
	end

	-- DojoScroll's side: Text makes a scaled label; Link's label is the child LinkLabel made by Text at 0.8 of the button
	check(
		"team_dojo_text_is_scaled",
		dojo:find(
			'local function text%(name, parent, props%)\n%s*local label = make%("TextLabel", name, parent, {[^}]-TextScaled = true'
		) ~= nil
	)
	local linkScale =
		tonumber(dojo:match('text%("LinkLabel", button, {\n%s*Size = UDim2%.fromScale%(1, ([%d%.]+)%)') or "")
	check(
		"team_dojo_link_label_found",
		linkScale ~= nil,
		'DojoScroll.Link\'s text("LinkLabel", button, { Size = ... })'
	)

	-- TeamUi's side: floorText skips only scaled texts and raises the rest to ceil(13 / k); fitText's Min is the floor
	check(
		"team_floor_skips_only_scaled",
		team:find(
			'local function floorText%(d%)\n%s*if not %(d:IsA%("TextLabel"%) or d:IsA%("TextButton"%) or d:IsA%("TextBox"%)%) or d%.TextScaled then\n%s*return\n'
		) ~= nil
	)
	check(
		"team_floor_raises",
		team:find("math%.max%(own, math%.ceil%(%(isTab%[d%] and TAB_FLOOR or TEXT_FLOOR%) / floorK%)%)") ~= nil
	)
	check("team_floor_13", team:find("local TEXT_FLOOR, TAB_FLOOR = 13, 14", 1, true) ~= nil)
	check(
		"team_fittext_min_floor",
		team:find(
			"local function fitText%(gui, maxSize%)\n%s*gui%.TextScaled = true\n[^\n]*\n[^\n]*\n[^\n]*\n[^\n]*\n%s*{ MaxTextSize = math%.max%(maxSize, TEXT_FLOOR%), MinTextSize = TEXT_FLOOR }"
		) ~= nil
	)
	local scaledTrue = 0
	for _ in team:gmatch("TextScaled%s*=%s*true") do
		scaledTrue += 1
	end
	check(
		"team_only_fittext_sets_scaled",
		scaledTrue == 1,
		scaledTrue .. ' "TextScaled = true" in TeamUi (fitText\'s only)'
	)
	local firstLayout
	for i, line in L do
		if line:match("^layout%(%)%s*$") then
			firstLayout = i
			break
		end
	end
	check("team_first_layout_call", firstLayout ~= nil)
	firstLayout = firstLayout or #L + 1

	-- Sizes: TeamUi's own fonts and textSize, evaluated
	local env = {
		Enum = roblox.Enum,
		Font = roblox.Font,
		Color3 = roblox.Color3,
		UDim = roblox.UDim,
		Vector2 = roblox.Vector2,
		ColorSequence = roblox.ColorSequence,
		math = math,
		string = string,
		table = table,
		pairs = pairs,
		ipairs = ipairs,
	}
	local UiTheme = luau.load(fs.readFile("src/shared/UiTheme.luau"), { debugName = "UiTheme", environment = env })()
	local prelude, inSize = {}, false
	for _, line in L do
		if line:match("^local function textSize%(") then
			inSize = true
		end
		if
			inSize
			or line:match("^local [%w_, ]+ = Font%.")
			or line:match("^local [%w_, ]+ = K%.[%w_]+[%w_%., K]*$")
		then
			table.insert(prelude, line)
		end
		if inSize and line:match("^end") then
			inSize = false
		end
	end
	local function evalSize(expr)
		local ok, value = pcall(function()
			local chunk = table.concat(prelude, "\n") .. "\nreturn " .. expr
			return luau.load(chunk, {
				debugName = "TeamUiSize",
				environment = {
					K = UiTheme.Scroll,
					Font = roblox.Font,
					Enum = roblox.Enum,
					string = string,
					math = math,
				},
			})()
		end)
		return ok and type(value) == "number" and value or nil
	end

	-- Ancestry: local VAR = helper("Class", "Name", PARENT, ...) or helper("Name", PARENT, ...), up to the panel
	local function defOf(var)
		for i, line in L do
			local p = line:match("^local%s+" .. esc(var) .. '%s*=%s*[%w_%.]+%(%s*"[^"]*"%s*,%s*"[^"]*"%s*,%s*([%w_]+)')
				or line:match("^local%s+" .. esc(var) .. '%s*=%s*[%w_%.]+%(%s*"[^"]*"%s*,%s*([%w_]+)')
			if p then
				return p, i
			end
		end
		return nil
	end
	local function underPanel(var)
		for _ = 1, 8 do
			if var == "panel" then
				return true
			end
			var = defOf(var)
			if not var then
				return false
			end
		end
		return false
	end
	local function heightOf(var)
		local _, at = defOf(var)
		if not at then
			return nil
		end
		for j = at, math.min(at + 30, #L) do
			local h = L[j]:match("Size = UDim2%.fromOffset%(%s*[%d%.]+%s*,%s*([%d%.]+)%s*%)")
			if h then
				return tonumber(h)
			end
			if j > at and L[j]:match("^}%)") then
				break
			end
		end
		return nil
	end

	local calls = 0
	for i, line in L do
		local kind = line:match("DojoScroll%.(Link)%(") or line:match("DojoScroll%.(Text)%(")
		if kind then
			calls += 1
			local name = "team_dojo_" .. kind:lower() .. "_line_" .. i
			local refs, parent, box = {}, nil, nil
			local alias = line:match("^local%s+([%w_]+)%s*=%s*DojoScroll%.")
			if kind == "Link" then
				parent = line:match("DojoScroll%.Link%(%s*([%w_]+)%s*,")
				if parent then
					table.insert(refs, parent .. ".LinkLabel")
					local h = heightOf(parent)
					box = h and linkScale and h * linkScale
				end
			else
				parent = line:match('DojoScroll%.Text%(%s*"[^"]*"%s*,%s*([%w_]+)')
			end
			if alias then
				table.insert(refs, alias)
			end
			local tracked = #refs > 0 and not line:match("^%s")
			check(
				name .. "_tracked",
				tracked,
				"a call whose label the check cannot follow (top level, a named button or a local)"
			)
			check(
				name .. "_under_panel",
				parent ~= nil and underPanel(parent),
				"the label is not under the panel floorText walks"
			)
			local state, sizeExpr, stray = "scaled", nil, {}
			for j = i + 1, #L do
				local l = L[j]:gsub("%s*%-%-.*$", "")
				for _, ref in refs do
					local r = esc(ref)
					if l:find(r .. "%f[^%w_]") then
						local early = j < firstLayout and not l:match("^%s")
						local scaled = l:match("^" .. r .. "%.TextScaled%s*=%s*(%w+)%s*$")
						local size = l:match("^" .. r .. "%.TextSize%s*=%s*(.-)%s*$")
						local fit = l:match("^fitText%(%s*" .. r .. "%s*[,%)]")
						local other = l:match("^" .. r .. "%.[%w_]+%s*=") and not l:find("Text[SC][a-z]*%s*=")
						if early and scaled then
							state = scaled == "false" and "fixed" or "scaled"
						elseif early and size then
							sizeExpr = size
						elseif early and fit then
							state = "fit"
						elseif early and other then
							-- a plain property (FontFace, TextColor3): harmless
						elseif
							l:find("TextScaled", 1, true)
							or l:find("TextSize", 1, true)
							or l:find("fitText", 1, true)
						then
							table.insert(stray, j)
						elseif not l:match("^%s*" .. r .. "%.[%w_]+%s*=") then
							table.insert(stray, j) -- passed on or aliased: the check cannot follow it
						end
					end
				end
			end
			check(
				name .. "_no_late_or_hidden_write",
				#stray == 0,
				"lines "
					.. table.concat(stray, ", ")
					.. " touch the label inside a function, after layout() or through another name"
			)
			check(
				name .. "_held",
				state == "fit" or state == "fixed",
				"the label ends " .. state .. " (not fitText, not TextScaled = false)"
			)
			if state == "fixed" then
				local size = sizeExpr and evalSize(sizeExpr)
				check(
					name .. "_size_set",
					size ~= nil and size > 0,
					"no TextSize (or not evaluable): " .. tostring(sizeExpr)
				)
				if kind == "Link" then
					check(
						name .. "_size_in_box",
						size ~= nil and box ~= nil and size <= box,
						string.format(
							"TextSize %s in a %s-unit box",
							tostring(size),
							box and string.format("%.1f", box) or "?"
						)
					)
				end
			end
		end
	end
	check("team_dojo_calls_found", calls >= 1, "no DojoScroll.Link / Text call in TeamUi (moved? update this check)")

	-- Other DojoScroll.Text / Link callers in src/client: each label bound to a local gets TextScaled = false or is passed
	-- to a fit / floor helper in its file. KNOWN_OPEN: the Summon page's labels have no floor at all (reported to the lead
	-- 2026-12-21 by the test-writer, adopting team-bonus-link-floor; no Studio check reads the Summon page's sizes): the
	-- count is pinned, so a new unfloored call fails and a fix must lower it here.
	local KNOWN_OPEN = {} -- SummonScroll was 5 (summon-scroll-text-floor, fixed in L38: floorText on each label)
	local open = {}
	for path, source in files do
		if path:find("^src/client/") and path ~= TEAM and path ~= "src/client/DojoScroll.luau" then
			for _, line in lines(source) do
				if line:find("DojoScroll%.Link%(") or line:find("DojoScroll%.Text%(") then
					local v = line:match("local%s+([%w_]+)%s*=[^=]*DojoScroll%.")
					local held = false
					if v then
						local r = esc(v)
						held = source:find("%f[%w_]" .. r .. "%.TextScaled%s*=%s*false") ~= nil
							or source:find("[Ff]it%w*%(%s*" .. r .. "%s*[,%)]") ~= nil
							or source:find("[Ff]loor%w*%(%s*" .. r .. "%s*[,%)]") ~= nil
					end
					if not held then
						open[path] = (open[path] or 0) + 1
					end
				end
			end
		end
	end
	for path, n in open do
		check(
			"dojo_text_floored_" .. path,
			n == (KNOWN_OPEN[path] or 0),
			n .. " unfloored DojoScroll.Link / Text calls, pinned " .. (KNOWN_OPEN[path] or 0)
		)
	end
	for path, n in KNOWN_OPEN do
		check(
			"dojo_text_known_open_" .. path,
			open[path] ~= nil,
			"0 unfloored now, pinned " .. n .. ": lower KNOWN_OPEN"
		)
	end
end

-- 17. The Index's Sidekick and Relic card pages (docs/BUGS.md index-sidekick-relic-card-name-width, leftovers L37;
-- Shared/IndexCardFit.PageGrow, proposed): each page's name row and cell grow for its own longest name, and the ui_layout
-- grid model follows. Scenarios.index_card_pages_fit judges the numbers.
do
	local index = fs.readFile("src/client/IndexAnimeStyle.luau")
	check(
		"index_pages_grow_in_place",
		index:find('local grow = page == "Gallery" and nameGrow() or pageGrow(page)', 1, true) ~= nil
	)
	check("index_pages_cell_grows", index:find("CARD%.Desktop%)%.Cell\n%s*%+ pageGrow%(pageName%)") ~= nil)
	check(
		"index_pages_world_names",
		index:find("IndexCardFit.PageGrow(page, WorldConfig.Id, variant, SidekickConfig, RelicConfig)", 1, true) ~= nil
	)
	local responsive = fs.readFile("src/client/UiTest/UiResponsive.luau")
	check(
		"index_pages_model_grow",
		responsive:find("cells.Grow[variant] = fit.PageGrow(page, world, variant, sidekicks, relics)", 1, true) ~= nil
	)
	for _, page in { "SidekicksPage", "RelicsPage" } do
		check(
			"index_pages_model_own_table_" .. page,
			responsive:find('["RacerIndex/Panel/Face/GridHost/' .. page .. '"] = table.clone(CARD_PAGE_CELLS)', 1, true)
				~= nil
		)
	end
	-- the pages list what RacerComponents builds: this world's Sidekick set and the boss drops; every boss's relics
	local comps = fs.readFile("src/client/RollToast/Ui/RacerComponents.luau")
	check(
		"index_pages_sidekick_source",
		comps:find("for _, list in { SidekickConfig.List, SidekickConfig.BossDrops } do", 1, true) ~= nil
	)
	check(
		"index_pages_relic_source",
		comps:find("for _, boss in RelicConfig.Order do\n%s*for _, row in RelicConfig.Bosses%[boss%] do") ~= nil
	)
end

-- 18. Studio's ui_fix_text_floor reads the Sidekick and Relic card pages too (UiFixHud indexCardPages; L37 adoption): it
-- runs inside ui_fix_text_floor, opens both tabs as InventoryTabs' show() does, judges every card name as its real name
-- (the config's Get by the tile's Id) at the 13 px floor, drawn and fitting its box, and puts the texts and tab back.
do
	local hud = fs.readFile("src/client/UiTest/UiFixHud.luau")
	local body = hud:match("local function indexCardPages%(res%)(.-)\n\tend\n") or ""
	check("fix_hud_pages_block", body ~= "")
	check("fix_hud_pages_run", hud:find("indexCards%(res%)\n%s*indexCardPages%(res%)\n%s*teamTexts%(res%)") ~= nil)
	check("fix_hud_pages_both_tabs", body:find('for _, tab in { "Sidekicks", "Relics" } do', 1, true) ~= nil)
	check("fix_hud_pages_open_tab", body:find('gui:SetAttribute("InventoryTab", tab)', 1, true) ~= nil)
	check("fix_hud_pages_only_page_visible", body:find("other.Visible = other == page", 1, true) ~= nil)
	check(
		"fix_hud_pages_real_names",
		body:find("configs[tab].Get(tile.Name)", 1, true) ~= nil and body:find("name.Text = row.Name", 1, true) ~= nil
	)
	check(
		"fix_hud_pages_drawn_floor",
		body:find("drawnPx(name)", 1, true) ~= nil and body:find("px < FLOOR - 0.01", 1, true) ~= nil
	)
	check("fix_hud_pages_fits_box", body:find("fitsAt(name, FLOOR, textBox(name))", 1, true) ~= nil)
	check("fix_hud_pages_not_vacuous", body:find('tag .. "_cards_found", tiles, ">= 5", tiles >= 5', 1, true) ~= nil)
	check(
		"fix_hud_pages_put_back",
		body:find("name.Text = text", 1, true) ~= nil
			and body:find('gui:SetAttribute("InventoryTab", was)', 1, true) ~= nil
			and body:find("page.Visible = visible", 1, true) ~= nil
	)
end

-- 19. Leftovers L38 (docs/BUGS.md summon-scroll-text-floor). Run, not read: the floor code is cut out of its file and run
-- on stand-in instances (Lune's Instances have no signals), so what is checked is the size each text ends at.
-- (a) Team "View" link: TeamUi's own floorText and fitLink are run at short window heights (k = height / 1080); the
-- link's text (floorText's size) must fit its label (DojoScroll's LinkLabel share of the button's height), and the
-- button stay clear of the pill below (bonusPill's y) and inside the left scroll (SCROLL_R). fitLink is proposed.
-- (b) Summon page: SummonScroll's floorText, label() and its page-wide floorAll block are run on a stand-in canvas with
-- a ResponsiveScale: every text on the canvas (the template's, nested, label()'s, added later, turned to scaled) ends at
-- >= 13 px drawn (a scaled one gets a constraint Min >= 13, a fixed one TextSize x k >= 13 and never under its own
-- size), and again after each change of the canvas's Scale, in both directions (no ratchet).
do
	-- Stand-in instances: only what the floor code calls. Property signals fire at once; task.defer is queued.
	local function signal()
		local s = { fns = {} }
		function s:Connect(fn)
			table.insert(self.fns, fn)
			return { Disconnect = function() end }
		end
		function s:Fire(...)
			for _, fn in table.clone(self.fns) do
				fn(...)
			end
		end
		return s
	end
	local DEFAULTS = { TextScaled = false, TextSize = 14, MinTextSize = 1, MaxTextSize = 100, Scale = 1 }
	local M = {}
	local mock
	function M:IsA(class)
		return rawget(self, "_class") == class
	end
	function M:GetChildren()
		return table.clone(rawget(self, "_kids"))
	end
	function M:GetDescendants()
		local out = {}
		local function go(o)
			for _, c in rawget(o, "_kids") do
				table.insert(out, c)
				go(c)
			end
		end
		go(self)
		return out
	end
	function M:FindFirstChild(name)
		for _, c in rawget(self, "_kids") do
			if c.Name == name then
				return c
			end
		end
		return nil
	end
	function M:FindFirstChildOfClass(class)
		for _, c in rawget(self, "_kids") do
			if rawget(c, "_class") == class then
				return c
			end
		end
		return nil
	end
	function M:GetAttribute(k)
		return rawget(self, "_attrs")[k]
	end
	function M:SetAttribute(k, v)
		rawget(self, "_attrs")[k] = v
	end
	function M:GetPropertyChangedSignal(p)
		local sigs = rawget(self, "_changed")
		sigs[p] = sigs[p] or signal()
		return sigs[p]
	end
	local meta = {
		__index = function(o, k)
			if M[k] then
				return M[k]
			end
			local v = rawget(o, "_props")[k]
			if v == nil then
				return DEFAULTS[k]
			end
			return v
		end,
		__newindex = function(o, k, v)
			local props = rawget(o, "_props")
			local old = o[k]
			if k == "Parent" then
				if old then
					local kids = rawget(old, "_kids")
					table.remove(kids, table.find(kids, o))
				end
				props.Parent = v
				if v then
					table.insert(rawget(v, "_kids"), o)
					local a = v
					while a do
						rawget(a, "DescendantAdded"):Fire(o)
						a = rawget(a, "_props").Parent
					end
				end
				return
			end
			props[k] = v
			local sig = rawget(o, "_changed")[k]
			if old ~= v and sig then
				sig:Fire()
			end
		end,
	}
	function mock(class, name, props, parent)
		local o = setmetatable({
			_class = class,
			_props = { Name = name or class },
			_kids = {},
			_attrs = {},
			_changed = {},
			DescendantAdded = signal(),
		}, meta)
		for k, v in props or {} do
			o[k] = v
		end
		if parent then
			o.Parent = parent
		end
		return o
	end
	local deferred = {}
	local function flush()
		while #deferred > 0 do
			table.remove(deferred, 1)()
		end
	end
	local function env(extra)
		local e = {
			math = math,
			string = string,
			table = table,
			pairs = pairs,
			ipairs = ipairs,
			tostring = tostring,
			setmetatable = setmetatable, -- a weak-keyed table (L39: SummonScroll's watched texts)
			Instance = {
				new = function(class)
					return mock(class)
				end,
			},
			task = {
				defer = function(fn, ...)
					local args = table.pack(...)
					table.insert(deferred, function()
						fn(table.unpack(args, 1, args.n))
					end)
				end,
			},
		}
		for k, v in extra do
			e[k] = v
		end
		return e
	end
	-- source:sub from the line starting `from` up to the end of the first line equal to `to` after it
	local function cut(source, from, to)
		local a = source:find(from, 1, true)
		if not a then
			return nil
		end
		local b = source:find("\n" .. to .. "\n", a, true)
		return b and source:sub(a, b + #to + 1) or nil
	end
	local function drawnOk(t, k)
		if t.TextScaled then
			local c = t:FindFirstChildOfClass("UITextSizeConstraint")
			return c ~= nil and c.MinTextSize >= 13 and c.MaxTextSize >= c.MinTextSize,
				c and ("scaled, constraint %d..%d"):format(c.MinTextSize, c.MaxTextSize) or "scaled, no constraint"
		end
		return t.TextSize * k >= 13 - 1e-9, ("TextSize %d x %.3f = %.2f px"):format(t.TextSize, k, t.TextSize * k)
	end

	-- (a) Team "View" link ------------------------------------------------------------------------------------------
	local team = fs.readFile("src/client/TeamUi.client.luau")
	local dojo = fs.readFile("src/client/DojoScroll.luau")
	local linkShare =
		tonumber(dojo:match('text%("LinkLabel", button, {\n%s*Size = UDim2%.fromScale%(1, ([%d%.]+)%)') or "")
	local bx, by = team:match('"BonusButton", header, {.-Position = UDim2%.fromOffset%((%d+), (%d+)%)')
	local pillY = team:match('box%("Pill", bonusInfo, %d+, (%d+),')
	local scrollR = team:match("local SCROLL_R = (%d+)")
	local linkSizeExpr = team:match("\nbonusButton%.LinkLabel%.TextSize = ([^\n]-)%s*%-%-")
		or team:match("\nbonusButton%.LinkLabel%.TextSize = ([^\n]-)\n")
	check(
		"team_link_layout_found",
		linkShare and bx and pillY and scrollR and linkSizeExpr,
		"LinkLabel share, BonusButton position, bonusPill y, SCROLL_R or the link's TextSize line not found"
	)
	local chunk = table.concat({
		cut(team, "local function textSize(face, size)", "end") or "",
		team:match("\nlocal TEXT_FLOOR, TAB_FLOOR = [^\n]+\n") or "",
		"local floorK, isTab = 1, {}",
		cut(team, "local function floorText(d)", "end") or "",
		cut(team, "local LINK_W, LINK_H", "end") or "", -- the link's sizes and fitLink
		"return {",
		"\tsetK = function(k) floorK = k end,",
		"\tfloorText = floorText,",
		"\tfitLink = fitLink,",
		"\tlinkSize = function() return " .. (linkSizeExpr or "nil") .. " end,",
		"}",
	}, "\n")
	local UiTheme = luau.load(fs.readFile("src/shared/UiTheme.luau"), {
		debugName = "UiTheme",
		environment = {
			Enum = roblox.Enum,
			Font = roblox.Font,
			Color3 = roblox.Color3,
			UDim = roblox.UDim,
			Vector2 = roblox.Vector2,
			ColorSequence = roblox.ColorSequence,
			math = math,
			string = string,
			table = table,
			pairs = pairs,
			ipairs = ipairs,
		},
	})()
	-- the button starts at its declared Size; without a fitLink it keeps it (so the box is still measured)
	local bw, bh = team:match('"BonusButton", header, {.-Size = UDim2%.fromOffset%((%d+), (%d+)%)')
	local button =
		mock("TextButton", "BonusButton", { Size = roblox.UDim2.fromOffset(tonumber(bw) or 0, tonumber(bh) or 0) })
	local okTeam, teamApi = pcall(function()
		return luau.load(chunk, {
			debugName = "TeamUi link",
			environment = env({
				tabButtons = {},
				bonusButton = button,
				KALAM = UiTheme.Scroll.Script,
				UDim2 = roblox.UDim2,
			}),
		})()
	end)
	check(
		"team_link_code_runs",
		okTeam and type(teamApi) == "table" and teamApi.fitLink ~= nil,
		"textSize, floorText or fitLink not found / not runnable in TeamUi: " .. tostring(teamApi)
	)
	if okTeam and type(teamApi) == "table" and linkShare and bx and pillY and scrollR then
		local fitLink = teamApi.fitLink or function() end
		-- 1080 down to the shortest window in the tests (360); 402 = the 874 x 402 phone
		for _, height in { 1080, 599, 406, 402, 375, 360 } do
			local k = height / 1080
			local link = mock("TextLabel", "LinkLabel", { TextSize = teamApi.linkSize() }, button)
			teamApi.setK(k)
			local ran = pcall(function()
				teamApi.floorText(link)
				fitLink()
			end)
			local size = button.Size
			local w, h = size and size.X.Offset or 0, size and size.Y.Offset or 0
			local tag = ("_h%d"):format(height)
			check("team_link_runs" .. tag, ran and size ~= nil, "floorText / fitLink errored or set no Size")
			check(
				"team_link_text_floored" .. tag,
				link.TextSize * k >= 13 - 1e-9,
				("TextSize %d x %.3f"):format(link.TextSize, k)
			)
			check(
				"team_link_holds_text" .. tag,
				linkShare * h >= link.TextSize,
				("label %.1f units < text %d"):format(linkShare * h, link.TextSize)
			)
			check(
				"team_link_clear_of_pill" .. tag,
				tonumber(by) + h <= tonumber(pillY),
				("bottom %d > pill %s"):format(tonumber(by) + h, pillY)
			)
			check(
				"team_link_inside_scroll" .. tag,
				tonumber(bx) + w <= tonumber(scrollR),
				("right %d > %s"):format(tonumber(bx) + w, scrollR)
			)
			link.Parent = nil
		end
	end
	-- layout() sets the scale, floors the page, then fits the link (a fit before floorK = k would use the last scale)
	local body = cut(team, "local function layout()", "end") or ""
	local kAt, fitAt = body:find("\n%s*floorK = k\n"), body:find("\n%s*fitLink%(%)\n")
	check(
		"team_link_fit_in_layout",
		kAt ~= nil and fitAt ~= nil and kAt < fitAt,
		"layout() has no fitLink() after floorK = k"
	)

	-- (b) Summon page ---------------------------------------------------------------------------------------------------
	local summon = fs.readFile("src/client/SummonScroll.luau")
	local head = cut(summon, "local TEXT_FLOOR = ", "end") -- TEXT_FLOOR, floorK and floorText
	local labelFn = cut(summon, "local function label(name, canvas, x, y, w, h, props)", "end")
	local pageWide =
		summon:match('\n(\tlocal responsive = canvas:FindFirstChild%("ResponsiveScale"%)\n.-\n\tfloorAll%(%)\n)')
	check(
		"summon_floor_code_found",
		head and labelFn and pageWide,
		"floorText, label() or the page-wide floorAll block"
	)
	local okSummon, api = pcall(function()
		return luau.load(
			(head or "")
				.. "\n"
				.. (labelFn or "")
				.. "\nreturn { floorText = floorText, label = label, apply = function(canvas)\n"
				.. (pageWide or "")
				.. "\nend }",
			{
				debugName = "SummonScroll floor",
				environment = env({
					place = function() end,
					CONTENT_Z = 1,
					DojoScroll = {
						Text = function(name, parent)
							return mock("TextLabel", name, { TextScaled = true }, parent)
						end,
					},
				}),
			}
		)()
	end)
	check("summon_floor_code_runs", okSummon and type(api) == "table", tostring(api))
	if okSummon and type(api) == "table" then
		local canvas = mock("Frame", "Canvas")
		local responsive = mock("UIScale", "ResponsiveScale", { Scale = 0.666 }, canvas)
		local inner = mock("Frame", "Inner", nil, mock("Frame", "Mid", nil, canvas))
		local texts = {
			scaled = mock("TextLabel", "Scaled", { TextScaled = true }, canvas),
			scaledLow = mock("TextLabel", "ScaledLow", { TextScaled = true }, inner),
			small = mock("TextLabel", "Small", { TextSize = 12 }, inner),
			big = mock("TextLabel", "Big", { TextSize = 40 }, canvas),
			button = mock("TextButton", "Button", { TextSize = 14 }, inner),
			box = mock("TextBox", "Box", { TextSize = 10 }, canvas),
		}
		mock("UITextSizeConstraint", "Old", { MinTextSize = 1, MaxTextSize = 10 }, texts.scaledLow) -- the template's own
		texts.labelled = api.label("Labelled", canvas, 0, 0, 100, 20, {}) -- DojoScroll.Text's scaled label
		texts.labelFixed = api.label("LabelFixed", canvas, 0, 0, 100, 20, { TextScaled = false, TextSize = 11 })
		local function all(k, when)
			local n = 0
			for _, d in canvas:GetDescendants() do
				if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
					n += 1
					local ok, detail = drawnOk(d, k)
					check(("summon_floor_%s_%s"):format(when, d.Name), ok, detail)
				end
			end
			check("summon_floor_texts_seen_" .. when, n >= 8, n .. " texts")
		end
		local ok, err = pcall(function()
			api.apply(canvas)
			flush()
			all(0.666, "k0666")
			check("summon_floor_own_size_kept", texts.big.TextSize == 40, "40 -> " .. texts.big.TextSize)
			check(
				"summon_floor_template_limit_raised",
				texts.scaledLow:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize >= 13
			)
			-- the canvas's scale changes (a window resized): every fixed text again, down and back up
			responsive.Scale = 0.447
			flush()
			all(0.447, "k0447")
			check(
				"summon_floor_small_on_scale",
				texts.small.TextSize == math.ceil(13 / 0.447),
				"TextSize " .. texts.small.TextSize
			)
			responsive.Scale = 1
			flush()
			all(1, "k1")
			check(
				"summon_floor_no_ratchet",
				texts.small.TextSize == 13 and texts.labelFixed.TextSize == 13,
				"TextSize " .. texts.small.TextSize
			)
			responsive.Scale = 0.447
			flush()
			-- the page's own code sets a size: that is the base, still floored
			texts.small.TextSize = 50
			check("summon_floor_page_size_kept", texts.small.TextSize == 50, "TextSize " .. texts.small.TextSize)
			texts.small.TextSize = 8
			flush()
			check(
				"summon_floor_page_size_floored",
				texts.small.TextSize * 0.447 >= 13,
				"TextSize " .. texts.small.TextSize
			)
			-- texts added after Apply, nested, fixed and scaled; a fixed one turned to scaled
			mock("TextLabel", "LateFixed", { TextSize = 9 }, inner)
			mock("TextButton", "LateScaled", { TextScaled = true }, canvas)
			texts.big.TextScaled = true
			flush()
			all(0.447, "late")
			-- L39: a text added after Apply as fixed, floored, then turned to scaled (and one nested deeper) gets the
			-- 13 px constraint too, not only the texts present at Apply
			local lateTurned = mock("TextLabel", "LateTurned", { TextSize = 20 }, canvas)
			local lateDeep = mock("TextButton", "LateDeep", { TextSize = 20 }, mock("Frame", "LateFrame", nil, inner))
			flush()
			lateTurned.TextScaled = true
			lateDeep.TextScaled = true
			flush()
			for _, t in { lateTurned, lateDeep } do
				local ok, detail = drawnOk(t, 0.447)
				check("summon_floor_late_turned_scaled_" .. t.Name, ok, detail)
			end
			-- hooked once: a text added, removed and added again still floors once per change (no stacked hooks)
			local again = mock("TextLabel", "Again", { TextSize = 20 }, canvas)
			flush()
			again.Parent = nil
			again.Parent = canvas
			flush()
			local sig = rawget(again, "_changed").TextScaled
			local n = sig and #sig.fns or 0
			check("summon_floor_hook_once", n == 1, n .. " TextScaled hooks")
			-- a copy of a watched text (Clone copies its attributes) is still hooked when it joins the page
			local copy = mock("TextLabel", "Copy", { TextSize = 20 })
			for k, v in rawget(again, "_attrs") do
				copy:SetAttribute(k, v)
			end
			copy.Parent = canvas
			flush()
			copy.TextScaled = true
			flush()
			local okCopy, detailCopy = drawnOk(copy, 0.447)
			check("summon_floor_copy_turned_scaled", okCopy, detailCopy)
			-- L40: a copy of a floored fixed text (Clone copies SummonBaseTextSize and SummonFlooredTextSize) still gets its
			-- TextSize hook: when page code later sets a small size on it, it is floored again at once, not at the next
			-- change of scale; and it is hooked once
			local fixedCopy = mock("TextLabel", "FixedCopy", { TextSize = texts.small.TextSize })
			for key, value in rawget(texts.small, "_attrs") do
				fixedCopy:SetAttribute(key, value)
			end
			fixedCopy.Parent = canvas
			flush()
			fixedCopy.TextSize = 8
			flush()
			check(
				"summon_floor_copy_page_size_floored",
				fixedCopy.TextSize * 0.447 >= 13 - 1e-9,
				("TextSize %d x 0.447"):format(fixedCopy.TextSize)
			)
			fixedCopy.TextSize = 60
			check("summon_floor_copy_page_size_kept", fixedCopy.TextSize == 60, "TextSize " .. fixedCopy.TextSize)
			local sizeSig = rawget(fixedCopy, "_changed").TextSize
			local sizeHooks = sizeSig and #sizeSig.fns or 0
			check("summon_floor_copy_size_hook_once", sizeHooks == 1, sizeHooks .. " TextSize hooks")
			-- (L40 adoption) the hook ignores its own write (SummonFlooredTextSize is set before TextSize): after the page
			-- set 8 and the floor raised it, the base is still the page's 8, not the floored size (which would ratchet)
			fixedCopy.TextSize = 8
			flush()
			check(
				"summon_floor_copy_own_write_ignored",
				fixedCopy:GetAttribute("SummonBaseTextSize") == 8 and fixedCopy.TextSize == math.ceil(13 / 0.447),
				("base %s, TextSize %d"):format(
					tostring(fixedCopy:GetAttribute("SummonBaseTextSize")),
					fixedCopy.TextSize
				)
			)
			-- (L40 adoption) a copy of a floored text floors from the original's base (copied SummonBaseTextSize), not from
			-- its floored size: base 20 floored to 30 at k 0.447; at k 1 the copy is back at 20
			local based = mock("TextLabel", "Based", { TextSize = 20 }, canvas)
			flush()
			local basedCopy = mock("TextLabel", "BasedCopy", { TextSize = based.TextSize })
			for key, value in rawget(based, "_attrs") do
				basedCopy:SetAttribute(key, value)
			end
			basedCopy.Parent = canvas
			flush()
			local floored = basedCopy.TextSize
			responsive.Scale = 1
			flush()
			check(
				"summon_floor_copy_base_from_original",
				floored == math.ceil(13 / 0.447) and based.TextSize == 20 and basedCopy.TextSize == 20,
				("copy %d at k 0.447, %d at k 1 (original %d)"):format(floored, basedCopy.TextSize, based.TextSize)
			)
			responsive.Scale = 0.447
			flush()
			-- the once-guard does not keep a removed text alive (its keys are weak): a text added, floored and removed,
			-- with no other reference, is collected. A text still on the page keeps its entry in Studio too: its own
			-- TextScaled hook (held by the engine's connection) holds it. A collected text cannot be re-added, so there
			-- is no "removed, collected, added again" case. Luau has no collectgarbage("collect"): garbage is made until
			-- the probe empties, with a bound. The text lives on a coroutine's stack, so no stale stack slot of this
			-- function holds it.
			local probe = setmetatable({}, { __mode = "k" })
			local function addAndRemove()
				local gone = mock("TextLabel", "Gone", { TextSize = 20 }, canvas)
				flush()
				gone.TextScaled = true
				flush() -- the constraint the floor adds is a DescendantAdded too
				gone.Parent = nil
				probe[gone] = true
			end
			local co = coroutine.create(addAndRemove)
			local added, addErr = coroutine.resume(co)
			co = nil
			check("summon_floor_removed_text_runs", added and #deferred == 0, tostring(addErr))
			local rounds = 0
			while next(probe) ~= nil and rounds < 300 do
				rounds += 1
				for _ = 1, 10000 do
					local _ = {}
				end
			end
			check(
				"summon_floor_removed_text_released",
				next(probe) == nil,
				"a removed text still held after " .. rounds .. " rounds of garbage"
			)
		end)
		check("summon_floor_runs", ok, tostring(err))
	end

	-- 19 (d). The Index card's stack stays placeCard's (L47, docs/BUGS.md index-card-name-over-equip; design doc 4.42
	-- Index cards). RollToast/RacerUiController refreshIndex still writes the old card's rows from the tile's bottom
	-- (Name {1, -62}, Info {1, -78}) on every refresh, after IndexAnimeStyle placed them top-down: with the grown name row
	-- (IndexCardFit) the name then ran over Info and the Equip button (Studio pass 3b, W2 1271x599: Name 268-305, Equip
	-- 292-310). This runs the real placeCard (and its keepPlaced) on stand-in cards, then the real refreshIndex lines,
	-- and judges the stack in card units: Odds, art, Name, Info, Equip top-down, inside the card, none over another.
	do
		local style = fs.readFile("src/client/IndexAnimeStyle.luau")
		local controller = fs.readFile("src/client/RollToast/RacerUiController.luau")
		local cardBlock = cut(style, "local CARD = {", "}")
		local artFn = cut(style, "local function cardArt(card)", "end")
		-- nameGrow, pageGrow, capName, placeCard and keepPlaced: from the Gallery's names to restyleTile
		local a = style:find("\tlocal galleryNames = IndexCardFit.GalleryNames(CharacterCatalog)", 1, true)
		local b = style:find("\n\tlocal function restyleTile(tile)", 1, true)
		local placeBlock = a and b and style:sub(a, b) or nil
		local legacy = controller:match("\n(\t\ttile%.Info%.Position = [^\n]*\n\t\ttile%.Name%.Position = [^\n]*)\n")
		check("index_stack_sources", cardBlock and artFn and placeBlock and legacy ~= nil, "a block was not found")
		local UDim2 = {}
		local udim = {
			__eq = function(a, b)
				return a.xs == b.xs and a.xo == b.xo and a.ys == b.ys and a.yo == b.yo
			end,
		}
		function UDim2.new(xs, xo, ys, yo)
			return setmetatable({ xs = xs or 0, xo = xo or 0, ys = ys or 0, yo = yo or 0 }, udim)
		end
		function UDim2.fromOffset(x, y)
			return UDim2.new(0, x, 0, y)
		end
		function UDim2.fromScale(x, y)
			return UDim2.new(x, 0, y, 0)
		end
		local viewport = { Y = 599 }
		local grows = {}
		local fit = {
			GalleryNames = function()
				return {}
			end,
			Grow = function(_, variant)
				return grows.Gallery[variant]
			end,
			PageGrow = function(page, _, variant)
				return grows[page][variant]
			end,
		}
		local e = env({
			UDim2 = UDim2,
			workspace = { CurrentCamera = { ViewportSize = viewport } },
			IndexCardFit = fit,
			CharacterCatalog = {},
			WorldConfig = { Id = 2 },
			SidekickConfig = {},
			RelicConfig = {},
			styled = {},
			mock = mock,
			flush = flush,
		})
		local src = (cardBlock or "")
			.. "\n"
			.. (artFn or "")
			.. "\nlocal styled = {}\n"
			.. (placeBlock or "")
			.. "\nreturn { place = placeCard, styled = styled, CARD = CARD }\n"
		local okLoad, api = pcall(function()
			return luau.load(src, { debugName = "IndexAnimeStyle.placeCard", environment = e })()
		end)
		check("index_stack_block_loads", okLoad, tostring(api))
		local okLegacy, refresh = pcall(function()
			return luau.load(
				"local tile, owned = ...\n" .. (legacy or ""),
				{ debugName = "RacerUiController.refreshIndex", environment = env({ UDim2 = UDim2 }) }
			)
		end)
		check("index_stack_legacy_loads", okLegacy, tostring(refresh))
		if okLoad and okLegacy then
			-- top and bottom of a part in card units: Y scale is of the card's height
			local function span(o, h)
				local top = o.Position.ys * h + o.Position.yo
				return top, top + o.Size.ys * h + o.Size.yo
			end
			for _, case in
				{
					{ "Gallery", "Desktop", 599, 22 },
					{ "Gallery", "Phone", 402, 19 },
					{ "Gallery", "Desktop", 599, 0 },
					{ "SidekicksPage", "Desktop", 599, 44 },
					{ "RelicsPage", "Desktop", 599, 66 },
					{ "RelicsPage", "Phone", 402, 38 },
				}
			do
				local page, variant, height, grow = case[1], case[2], case[3], case[4]
				grows[page] = { [variant] = grow }
				viewport.Y = height
				local host = mock("Frame", page)
				local tile = mock("Frame", "punch_rider", nil, host)
				local parts = {}
				for _, n in { "Art", "CharacterName", "Info", "Odds", "Equip" } do
					parts[n] = mock(n == "Equip" and "TextButton" or "TextLabel", n, {
						Position = UDim2.new(0, 8, 0, 0),
						Size = UDim2.new(1, -16, 0, 20),
						AbsoluteSize = { X = 0, Y = 0 },
						Visible = true,
					}, tile)
				end
				for n, part in parts do
					rawget(tile, "_props")[n] = part -- tile.Art, tile.CharacterName: a child by name, as in Roblox
				end
				api.styled[tile] = { Field = mock("Frame", "ArtField"), Strip = mock("Frame", "RarityStrip") }
				api.place(tile)
				-- placed again: the hooks are not stacked, and none is missing: one per part and property (adoption L47-T:
				-- every part and Size too, not only the name's Position)
				api.place(tile)
				local counts, once = {}, true
				for _, n in { "CharacterName", "Info", "Odds", "Equip" } do
					for _, prop in { "Position", "Size" } do
						local sig = rawget(parts[n], "_changed")[prop]
						local hooks = sig and #sig.fns or 0
						once = once and hooks == 1
						table.insert(counts, ("%s.%s %d"):format(n, prop, hooks))
					end
				end
				check(
					"index_stack_hooked_once_" .. page .. "_" .. variant .. "_grow" .. grow,
					once,
					table.concat(counts, ", ")
				)
				-- refreshIndex's three refreshes (owned, unowned, owned again), then a stray writer (adoption L47-T) that
				-- moves and resizes every hooked part the old bottom-up way: the stack comes back each time
				for pass, owned in { true, false, true, "stray" } do
					if owned == "stray" then
						for _, n in { "CharacterName", "Info", "Odds", "Equip" } do
							parts[n].Position = UDim2.new(0, 8, 1, -40)
							parts[n].Size = UDim2.new(1, -16, 0, 30)
						end
					else
						-- refreshIndex's own order: rows, then the Equip row shown or hidden
						refresh({ Info = parts.Info, Name = parts.CharacterName }, owned)
						parts.Equip.Visible = owned
					end
					flush()
					local card = api.CARD[variant]
					local h = card.Cell + grow
					local tag = ("index_stack_%s_%s_grow%d_%s"):format(
						page,
						variant,
						grow,
						({ "owned", "unowned", "owned_again", "stray" })[pass]
					)
					local oddsTop, oddsBottom = span(parts.Odds, h)
					local artTop, artBottom = span(parts.Art, h)
					local nameTop, nameBottom = span(parts.CharacterName, h)
					local infoTop, infoBottom = span(parts.Info, h)
					local equipTop, equipBottom = span(parts.Equip, h)
					local fieldBottom = api.styled[tile].Field.Size.yo
					local detail = ("odds %g-%g art %g-%g field 0-%g name %g-%g info %g-%g equip %g-%g card %g"):format(
						oddsTop,
						oddsBottom,
						artTop,
						artBottom,
						fieldBottom,
						nameTop,
						nameBottom,
						infoTop,
						infoBottom,
						equipTop,
						equipBottom,
						h
					)
					check(tag .. "_name_row", nameBottom - nameTop == card.Name + grow, detail)
					check(tag .. "_name_above_info", nameBottom <= infoTop, detail)
					check(tag .. "_info_above_equip", infoBottom <= equipTop, detail)
					check(tag .. "_name_below_odds", oddsBottom <= nameTop, detail)
					-- the portrait and its art field end above the name (4.42: the name a full Gap under the strip)
					check(
						tag .. "_name_below_art",
						artBottom <= nameTop and fieldBottom + api.CARD.Gap <= nameTop,
						detail
					)
					check(
						tag .. "_inside_card",
						oddsTop >= 0 and math.max(nameBottom, infoBottom, equipBottom) <= h,
						detail
					)
				end
			end
		end
	end
end

-- 19 (c). The Studio side (UiFixHud ui_fix_text_floor, L38): the Summon page block runs, opens RacerSidekicks/Canvas, judges
-- each drawn text as drawn (drawnPx, not the TextSize alone), fails on no texts or one under the floor, and lists overflow
-- as info that never fails while docs/OWNER_QUESTIONS.md "Summon page small text boxes" is open.
do
	local hud = fs.readFile("src/client/UiTest/UiFixHud.luau")
	local fn = hud:match("\n\tlocal function summonTexts%(res%)\n(.-)\n\tend\n")
	check("studio_summon_block", fn ~= nil, "UiFixHud has no summonTexts(res)")
	check(
		"studio_summon_block_runs",
		-- a call line of its own in ui_fix_text_floor's body, after textFloor (any other blocks may sit between: the L37
		-- adoption's indexCardPages does)
		string.find(
			(hud:match("function scenarios%.ui_fix_text_floor%(res%)\n%s*textFloor%(res%)\n(.-)\n\tend\n") or "")
				.. "\n",
			"\n%s*summonTexts%(res%)\n"
		) ~= nil,
		"summonTexts(res) is not called by ui_fix_text_floor"
	)
	fn = fn or ""
	check("studio_summon_opens_canvas", fn:find('h.setPanels({ "RacerSidekicks/Canvas" })', 1, true) ~= nil)
	check("studio_summon_as_drawn", fn:find("local px = drawnPx(d)", 1, true) ~= nil)
	check("studio_summon_floor_fails", fn:find('list(res, "summon_text_drawn_floor", small)', 1, true) ~= nil)
	check("studio_summon_non_vacuous", fn:find('"summon_texts_found", count, ">= 1", count >= 1', 1, true) ~= nil)
	-- Owner ruling 2026-12-24 ("Summon page small text boxes at the 13 px floor": the boxes grow): a box shorter than one
	-- 13 px line per line of its text fails; what else overflows (the width, not ruled) stays info
	check(
		"studio_summon_box_holds_line",
		fn:find("if tall < FLOOR * lines - 0.5 then", 1, true) ~= nil
			and fn:find('list(res, "summon_text_box_holds_line", short)', 1, true) ~= nil
	)
	check(
		"studio_summon_overflow_info",
		fn:find('"summon_text_overflow_info",', 1, true) ~= nil and fn:find('ruled[^"]*%)",%s*true%s*%)') ~= nil,
		"the rest of the overflow is info (pass true): widths are not ruled"
	)
end

-- 20. L47 part 2 (docs/BUGS.md text-measure-timeout). Studio's ui_fix_text_floor judges text by
-- TextService:GetTextBoundsAsync, which throws when its font face fails to load (W2 2026-12-22: "HttpError: Timedout"
-- on every call). Run, not read: UiFixHud's own textBox .. drawnPx is cut out and run on stand-in labels and a stand-in
-- TextService that throws always, throws once, or measures. A throw is not "does not fit": the face is tried
-- MEASURE_TRIES (3) times, then estimated by GetTextSize in its family's Enum.Font of the nearest weight, never more
-- leniently than the face itself (MEASURE_SLACK when the weight or style differs); a face with no such enum fails as
-- unmeasured. Stand-in metrics: a glyph 0.5 em wide (0.55 bold or heavier, i.e. 1.1 x), a line 1.35 em, wrapped by width.
do
	local hud = fs.readFile("src/client/UiTest/UiFixHud.luau")
	local a = hud:find("\nlocal function textBox(t)", 1, true)
	local b = hud:find("\n-- Where the glyphs are drawn", 1, true)
	check("measure_block_found", a ~= nil and b ~= nil, "UiFixHud textBox .. drawnPx not found")
	local block = a and b and hud:sub(a, b) or ""
	local function v2(x, y)
		return setmetatable({ X = x, Y = y }, {
			__sub = function(p, q)
				return v2(p.X - q.X, p.Y - q.Y)
			end,
		})
	end
	local W = { Regular = { Name = "Regular", Value = 400 }, Bold = { Name = "Bold", Value = 700 } }
	W.Heavy = { Name = "Heavy", Value = 800 }
	W.Medium, W.SemiBold = { Name = "Medium", Value = 500 }, { Name = "SemiBold", Value = 600 }
	local S = { Normal = { Name = "Normal" }, Italic = { Name = "Italic" } }
	local KALAM, GOTHAM = "rbxasset://fonts/families/Kalam.json", "rbxasset://fonts/families/GothamSSm.json"
	local function face(family, weight, style)
		return { Family = family, Weight = weight, Style = style or S.Normal }
	end
	local enumFaces = {
		{ { Name = "Gotham" }, face(GOTHAM, W.Regular) },
		{ { Name = "GothamMedium" }, face(GOTHAM, W.Medium) },
		{ { Name = "GothamBold" }, face(GOTHAM, W.Bold) },
		{ { Name = "GothamBlack" }, face(GOTHAM, W.Heavy) },
		{ { Name = "Kalam" }, face(KALAM, W.Regular) },
		-- a family whose heavier enum is listed first: a tie (Medium 500 between 400 and 600) still goes to the heavier
		{ { Name = "TieSemiBold" }, face("rbxasset://fonts/families/Tie.json", W.SemiBold) },
		{ { Name = "TieRegular" }, face("rbxasset://fonts/families/Tie.json", W.Regular) },
		{ { Name = "Unknown" }, nil }, -- Font.fromEnum throws on it
	}
	local faceOfEnum = {}
	for _, row in enumFaces do
		faceOfEnum[row[1]] = row[2]
	end
	local function metric(text, px, weight, width)
		local w = #text * px * (weight.Value >= 700 and 0.55 or 0.5)
		local lines = math.max(1, math.ceil(w / width - 1e-9))
		return v2(lines > 1 and width or w, lines * px * 1.35)
	end
	local ts = { mode = "ok", calls = 0, throws = 0, used = nil }
	function ts:GetTextBoundsAsync(p)
		ts.calls += 1
		if ts.mode == "throw" or (ts.mode == "once" and ts.calls == 1) then
			ts.throws += 1
			error("HttpError: Timedout", 0)
		end
		return metric(p.Text, p.Size, p.Font.Weight, p.Width)
	end
	function ts:GetTextSize(text, px, enum, frame)
		ts.used = enum.Name
		ts.sizeCalls = (ts.sizeCalls or 0) + 1
		if ts.sizeThrows then
			error("GetTextSize failed", 0)
		end
		return metric(text, px, faceOfEnum[enum].Weight, frame.X)
	end
	local e = {
		math = math,
		string = string,
		table = table,
		pairs = pairs,
		ipairs = ipairs,
		next = next,
		type = type,
		pcall = pcall,
		error = error,
		tostring = tostring,
		TextService = ts,
		Vector2 = { new = v2 },
		Instance = {
			new = function()
				return {}
			end,
		},
		task = { wait = function() end },
		Enum = {
			Font = {
				GetEnumItems = function()
					local out = {}
					for _, row in enumFaces do
						table.insert(out, row[1])
					end
					return out
				end,
			},
			FontWeight = W,
			FontStyle = S,
		},
		Font = {
			fromEnum = function(enum)
				return faceOfEnum[enum] or error("no face")
			end,
		},
		scaleOf = function()
			return 1
		end,
	}
	setmetatable(e, {
		__index = function()
			return nil
		end,
	})
	local ok, M = pcall(function()
		return luau.load(
			"local scaleOf = scaleOf\n"
				.. block
				.. "\nreturn { fitsAt = fitsAt, drawnPx = drawnPx, reset = resetMeasure, info = measureInfo }",
			{ debugName = "UiFixHud measure", environment = e }
		)()
	end)
	check("measure_block_runs", ok and type(M) == "table", tostring(M))
	if not (ok and type(M) == "table") then
		M = {
			fitsAt = function()
				return false, "?"
			end,
			drawnPx = function()
				return 0
			end,
		}
	end
	local function label(text, f, w, h, opts)
		opts = opts or {}
		local kids = {}
		if opts.min then
			kids.UITextSizeConstraint = { MinTextSize = opts.min, MaxTextSize = opts.max }
		end
		return {
			Text = text,
			FontFace = f,
			TextWrapped = opts.wrapped ~= false,
			TextScaled = opts.min ~= nil,
			TextSize = 14,
			AbsoluteSize = v2(w, h),
			FindFirstChildOfClass = function(_, class)
				return kids[class]
			end,
		}
	end
	local function run(mode, t, px)
		if M.reset then
			M.reset()
		end
		ts.mode, ts.calls, ts.throws, ts.used, ts.sizeThrows, ts.sizeCalls = mode, 0, 0, nil, false, 0
		local fits, how = M.fitsAt(t, px, t.AbsoluteSize)
		return fits, tostring(how)
	end
	local kalamBold = face(KALAM, W.Bold)
	-- the W2 probe's Odds: "1 in 1" Kalam Bold, 99 x 20 at 14 px fits (bold 46.2 x 18.9; the estimate 42 x 1.35 = 56.7, 18.9)
	local odds = label("1 in 1", kalamBold, 99, 20)
	local fits, how = run("throw", odds, 14)
	check("measure_timeout_still_fits", fits == true, ("fits %s (%s)"):format(tostring(fits), how))
	check("measure_timeout_estimated", how == "estimated", how)
	check("measure_timeout_kalam_enum", ts.used == "Kalam", tostring(ts.used))
	check("measure_timeout_tries", ts.throws == 3, ("GetTextBoundsAsync threw %d times"):format(ts.throws))
	-- the same face again in the run: not tried again (a W2 run would wait out every timeout)
	ts.calls, ts.throws = 0, 0
	fits = M.fitsAt(odds, 14, odds.AbsoluteSize)
	check("measure_unloadable_face_kept", ts.calls == 0 and fits == true, ("%d more calls"):format(ts.calls))
	-- a fresh run tries again
	fits, how = run("ok", odds, 14)
	check("measure_reset_per_run", how == "exact" and ts.calls == 1, ("%s, %d calls"):format(how, ts.calls))
	-- an estimate never passes a text the face would overflow
	fits, how = run("throw", label("1 in 1", kalamBold, 40, 20, { wrapped = false }), 14)
	check("measure_estimate_too_wide_fails", fits == false, how)
	-- "EQUIP" Kalam Bold at 13 in 34 x 18.3, wrapped: bold 35.75 wraps to 2 lines (35.1 tall); regular 32.5 would fit
	fits, how = run("throw", label("EQUIP", kalamBold, 34, 18.3), 13)
	check("measure_estimate_not_lenient_wrap", fits == false, how)
	-- the nearest weight: GothamSSm Bold is Enum GothamBold (exact, no slack), Heavy Italic GothamBlack (slack)
	fits, how = run("throw", label("ABCDEFGHIJ", face(GOTHAM, W.Bold), 71.6, 20, { wrapped = false }), 13)
	check(
		"measure_estimate_same_weight",
		ts.used == "GothamBold" and fits == true,
		("%s %s"):format(tostring(ts.used), tostring(fits))
	)
	fits, how = run("throw", label("ABCDEFGHIJ", face(GOTHAM, W.Heavy, S.Italic), 71.6, 20, { wrapped = false }), 13)
	check(
		"measure_estimate_other_style_slack",
		ts.used == "GothamBlack" and fits == false,
		("%s %s"):format(tostring(ts.used), tostring(fits))
	)
	-- a Heavy face is never estimated with a lighter Gotham (the lead's World 1 ratios: Gotham 1.154, GothamMedium 1.120,
	-- over the slack), and a tie in weight goes to the heavier enum (SemiBold 600: GothamMedium 500 / GothamBold 700)
	run("throw", label("ABCDEFGHIJ", face(GOTHAM, W.Heavy), 99, 20), 13)
	check("measure_heavy_picks_black", ts.used == "GothamBlack", tostring(ts.used))
	run("throw", label("ABCDEFGHIJ", face(GOTHAM, W.SemiBold), 99, 20), 13)
	check("measure_weight_tie_heavier", ts.used == "GothamBold", tostring(ts.used))
	-- a face with no Enum.Font of its family: not measured, says why
	fits, how = run("throw", label("1 in 1", face("rbxassetid://123", W.Bold), 99, 20), 14)
	check(
		"measure_unmeasured_fails",
		fits == false and how:find("unmeasured", 1, true) ~= nil and how:find("Timedout", 1, true) ~= nil,
		how
	)
	-- one throw, then a measure: the measure counts (exact)
	fits, how = run("once", odds, 14)
	check(
		"measure_retry_then_exact",
		fits == true and how == "exact" and ts.calls == 2,
		("%s %s, %d calls"):format(tostring(fits), how, ts.calls)
	)
	-- measured as before: the bounds against the box, 0.5 px slack
	fits, how = run("ok", label("1 in 1", kalamBold, 46.5, 19), 14)
	check("measure_exact_fits", fits == true and how == "exact", how)
	fits, how = run("ok", label("1 in 1", kalamBold, 45.5, 19, { wrapped = false }), 14)
	check("measure_exact_too_wide", fits == false and how == "exact", how)
	-- a scaled text (13..22) in the Odds box: drawn at 15 (the largest whose 1.35 em line is within 20 + 0.5), measured or not
	for _, mode in { "ok", "throw" } do
		if M.reset then
			M.reset()
		end
		ts.mode, ts.calls = mode, 0
		local px = M.drawnPx(label("1 in 1", kalamBold, 99, 20, { min = 13, max = 22 }))
		check("measure_drawn_px_" .. mode, px == 15, ("drawnPx %s"):format(tostring(px)))
	end
	-- L47-T (test-writer adoption): tightened. An estimate is exactly as strict as MEASURE_SLACK (1.35, the lead
	-- 2026-12-22) on both sides, with a box between the regular width and 1.35 x it (the old "40 px" case failed even
	-- with no slack at all). "1 in 1" at 14: Kalam Regular 42.0, x 1.35 = 56.7; the box limit is box + 0.5.
	fits, how = run("throw", label("1 in 1", kalamBold, 50, 20, { wrapped = false }), 14)
	check("measure_estimate_slack_judged_wider", fits == false and how == "estimated", ("%s %s"):format(tostring(fits), how))
	fits, how = run("throw", label("1 in 1", kalamBold, 56.1, 20, { wrapped = false }), 14)
	check("measure_estimate_slack_not_under_1_35", fits == false and how == "estimated", ("%s %s"):format(tostring(fits), how))
	fits, how = run("throw", label("1 in 1", kalamBold, 56.3, 20, { wrapped = false }), 14)
	check("measure_estimate_slack_exactly_1_35", fits == true and how == "estimated", ("%s %s"):format(tostring(fits), how))
	-- wrapped, the estimate is laid out 1.35 x narrower: "1 in 1" at 14 in 50 wide is one line regular (42 <= 50) but
	-- two lines in 50 / 1.35 = 37.0, 37.8 tall over a 20 px box
	fits, how = run("throw", label("1 in 1", kalamBold, 50, 20), 14)
	check("measure_estimate_wrap_narrower", fits == false and how == "estimated", ("%s %s"):format(tostring(fits), how))
	-- and the narrowed layout is what is judged: "1 in 1 1 in 1" at 14 (regular 91 wide) in 50 x 60, wrapped, sets in
	-- 50 / 1.35 = 37.0 as 3 lines (56.7 tall, as the bold face would: 100.1 in 50 is 3 lines) and fits; a wrapped
	-- estimate is not failed for its own wrap width times the slack
	fits, how = run("throw", label("1 in 1 1 in 1", kalamBold, 50, 60), 14)
	check("measure_estimate_wrapped_multiline_fits", fits == true and how == "estimated", ("%s %s"):format(tostring(fits), how))
	fits, how = run("throw", label("1 in 1 1 in 1", kalamBold, 50, 56), 14)
	check("measure_estimate_wrapped_multiline_tall", fits == false and how == "estimated", ("%s %s"):format(tostring(fits), how))
	-- the estimate's height is judged too (a 12 px box under a 18.9 px line)
	fits, how = run("throw", label("1 in 1", kalamBold, 99, 12), 14)
	check("measure_estimate_height_judged", fits == false and how == "estimated", ("%s %s"):format(tostring(fits), how))
	-- unmeasured always fails, also when GetTextSize itself throws, and stays failed for the run (the cache keeps it)
	ts.sizeThrows = true
	fits, how = (function()
		if M.reset then
			M.reset()
		end
		ts.mode, ts.calls, ts.throws, ts.used, ts.sizeCalls = "throw", 0, 0, nil, 0
		return M.fitsAt(odds, 14, odds.AbsoluteSize)
	end)()
	how = tostring(how)
	ts.sizeThrows = false
	check(
		"measure_size_throw_unmeasured",
		fits == false and how:find("^unmeasured: ") ~= nil and how:find("Timedout", 1, true) ~= nil
			and how:find("GetTextSize failed", 1, true) ~= nil,
		("%s %s"):format(tostring(fits), how)
	)
	local noEnum = label("1 in 1", face("rbxassetid://123", W.Bold), 99, 20)
	fits, how = run("throw", noEnum, 14)
	check("measure_unmeasured_no_estimate", fits == false and ts.sizeCalls == 0 and ts.throws == 3, how)
	ts.calls, ts.throws = 0, 0
	local fits2, how2 = M.fitsAt(noEnum, 14, noEnum.AbsoluteSize)
	check(
		"measure_unmeasured_stays_failed",
		fits2 == false and tostring(how2):find("^unmeasured: ") ~= nil and ts.calls == 0,
		("%s %s, %d calls"):format(tostring(fits2), tostring(how2), ts.calls)
	)
	-- the retry count is exactly MEASURE_TRIES = 3: two throws then a measure counts as exact; a 4th try never happens
	if M.reset then
		M.reset()
	end
	ts.mode, ts.calls, ts.throws = "throw", 0, 0
	local twice = { mode = "twice" }
	local realBounds = ts.GetTextBoundsAsync
	ts.GetTextBoundsAsync = function(self, p)
		if twice.mode == "twice" and ts.calls < 2 then
			ts.calls += 1
			ts.throws += 1
			error("HttpError: Timedout", 0)
		end
		ts.calls += 1
		return metric(p.Text, p.Size, p.Font.Weight, p.Width)
	end
	fits, how = M.fitsAt(odds, 14, odds.AbsoluteSize)
	ts.GetTextBoundsAsync = realBounds
	check(
		"measure_third_try_counts",
		fits == true and how == "exact" and ts.calls == 3,
		("%s %s, %d calls"):format(tostring(fits), tostring(how), ts.calls)
	)
	check("measure_tries_value", hud:find("\nlocal MEASURE_TRIES = 3 ") ~= nil, "MEASURE_TRIES is not 3")
	-- MEASURE_SLACK is 1.35, and never under 1.3 (the lead's worst measured nearest-weight ratio is 1.294)
	local slackValue = tonumber(hud:match("\nlocal MEASURE_SLACK = ([%d%.]+)"))
	check("measure_slack_value", slackValue == 1.35, ("MEASURE_SLACK %s, not 1.35"):format(tostring(slackValue)))
	check("measure_slack_at_least_1_3", slackValue ~= nil and slackValue >= 1.3, ("MEASURE_SLACK %s < 1.3"):format(tostring(slackValue)))
	-- the unloadable cache is per face, for every text of that face: another Kalam Bold text is not tried again, a
	-- Kalam Regular or GothamSSm Bold face still is (measured exact)
	run("throw", odds, 14)
	ts.mode, ts.calls, ts.throws = "ok", 0, 0
	fits, how = M.fitsAt(label("EQUIP", kalamBold, 99, 20), 13, v2(99, 20))
	check("measure_unloadable_by_face", ts.calls == 0 and how == "estimated", ("%s, %d calls"):format(tostring(how), ts.calls))
	fits, how = M.fitsAt(label("EQUIP", face(KALAM, W.Regular), 99, 20), 13, v2(99, 20))
	check("measure_other_weight_tried", ts.calls == 1 and how == "exact", ("%s, %d calls"):format(tostring(how), ts.calls))
	fits, how = M.fitsAt(label("EQUIP", face(GOTHAM, W.Bold), 99, 20), 13, v2(99, 20))
	check("measure_other_family_tried", ts.calls == 2 and how == "exact", ("%s, %d calls"):format(tostring(how), ts.calls))
	fits, how = M.fitsAt(label("EQUIP", face(KALAM, W.Bold, S.Italic), 99, 20), 13, v2(99, 20))
	check("measure_other_style_tried", ts.calls == 3 and how == "exact", ("%s, %d calls"):format(tostring(how), ts.calls))
	-- the info row's text names the estimated face and its error, and a fresh run is "all exact"
	local info = M.info and tostring(M.info()) or "?"
	check(
		"measure_info_names_face",
		info:find("^estimated: ") ~= nil and info:find(KALAM .. "|Bold|Normal: HttpError: Timedout", 1, true) ~= nil,
		info
	)
	if M.reset then
		M.reset()
	end
	check("measure_info_all_exact", M.info and M.info() == "all exact", M.info and tostring(M.info()) or "?")
	-- the heavier tie-break does not hang on Enum.Font's order (the heavier enum listed first here)
	run("throw", label("ABCDEFGHIJ", face("rbxasset://fonts/families/Tie.json", W.Medium), 99, 20), 13)
	check("measure_weight_tie_heavier_any_order", ts.used == "TieSemiBold", tostring(ts.used))
	-- a Heavy face estimated in GothamBlack is the same weight: no slack (the lead's ratio 1.000), 71.5 fits 71.6
	fits, how = run("throw", label("ABCDEFGHIJ", face(GOTHAM, W.Heavy), 71.6, 20, { wrapped = false }), 13)
	check(
		"measure_heavy_black_no_slack",
		ts.used == "GothamBlack" and fits == true and how == "estimated",
		("%s %s %s"):format(tostring(ts.used), tostring(fits), how)
	)
	-- the floors stay 13 / 14 px (design doc 4.42): FLOOR 13, Index card name and Equip 13, Odds and Info 14, Team tabs 14
	check("measure_floor_13", hud:find("\nlocal FLOOR = 13 ") ~= nil, "FLOOR is not 13")
	check(
		"measure_index_floors",
		hud:find("local parts = { { tile.CharacterName, 13 } }", 1, true) ~= nil
			and hud:find('for _, pair in { { "Odds", 14 }, { "Info", 14 } } do', 1, true) ~= nil
			and hud:find("table.insert(parts, { d, 13 })", 1, true) ~= nil
			and hud:find('d.Parent.Name == "Tabs") and 14 or FLOOR', 1, true) ~= nil,
		"an Index / Team floor is not 13 / 14"
	)
	-- the Studio run starts each run afresh (the first statement of the first ui_fix_text_floor, which the later one
	-- wraps as textFloor) and names what was estimated
	local bodies = {}
	for body in hud:gmatch("function scenarios%.ui_fix_text_floor%(res%)\n(.-)\n\tend\n") do
		table.insert(bodies, body)
	end
	check(
		"measure_reset_in_text_floor",
		bodies[1] ~= nil and bodies[1]:match("^%s*resetMeasure%(%)") ~= nil,
		"ui_fix_text_floor does not start with resetMeasure()"
	)
	check(
		"measure_info_row",
		table.concat(bodies, "\n"):find('h.check(res, "text_measure_info", measureInfo(),', 1, true) ~= nil,
		"no text_measure_info row"
	)
end

print(string.format("ui_theme_check: pass %d, fail %d", pass, fail))
process.exit(fail == 0 and 0 or 1)
