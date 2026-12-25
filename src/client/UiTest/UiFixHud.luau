--!nonstrict
-- UI fix pass (owner 2026-12-08, "start the fix pass too"): bugs against rules already written. The current viewport
-- only (phones: run again under the Device Simulator; the text floor bites on phones, where AnimeSkin scales tokens).
-- ui_fix_text_floor (design doc 4.42 "Nothing under 13 px"): with each of RacerRebirth, RacerStats and RacerSettings
--   open (Settings' PLAYER PROFILE cards judged too), every drawn text reads at 13 px or more on screen: a fixed TextSize
--   times every UIScale above it; a scaled text's UITextSizeConstraint.MinTextSize as it stands (a scaled text with none
--   may shrink to anything). Roblox fits scaled text in the drawn box and clamps it there, so that minimum is screen px
--   already: the lead's Studio run (2026-12-08, Rebirth at UIScale 0.611) had the footer line's 28-unit box at 17.1 px
--   with MinTextSize 22 and TextFits false, which only a 22 px (not 22 x 0.611) minimum explains.
--   The duel panels (docs/BUGS.md duel-panels-text-under-13; lead 2026-12-21): with DuelUi/PickPanel, then
--   DuelUi/InvitePanel open, every drawn text reads at 13 px or more as DRAWN (written while their Index frame's roles
--   kept a px(10) minimum, docs/BUGS.md index-frame-min-text-size, since floored at 13): a fixed TextSize times its
--   UIScales; a scaled text the largest whole size up to its MaxTextSize at which it fits its box, as Roblox draws it.
--   Opening and closing PickPanel sends a stray "Cancel" that DuelService answers NoRequest (no duel is pending).
--   The Index cards (docs/BUGS.md index-card-text-under-13; lead 2026-12-21, taller card): with RacerIndex open on the
--   Characters gallery, each drawn card's odds and Info (the speed multi) read at 14 px or more and its name and Equip
--   caption at 13 or more, as DRAWN (as the duel block), and each fits its box at that floor size (no overflow); the
--   gallery's host carries the 16-unit AnimeScrollFade.
--   The Index's Sidekick and Relic pages (L37): each tab opened, every card's name, as its real name, drawn at 13 px or
--   more and fitting its box at 13 px (index_sidekicks_* / index_relics_*).
--   The Team page (L22): with RacerTeam/Panel open, every drawn text at 13 px or more (its tabs 14) as drawn. Its fixed
--   texts follow the page's Fit scale (window height / 1080): run it at a short window (375 px) too.
--   The Summon page (L38; docs/BUGS.md summon-scroll-text-floor): with RacerSidekicks/Canvas open, every drawn text
--   (TextBoxes too) at 13 px or more as drawn; its fixed texts follow the canvas's ResponsiveScale, so run it on a phone
--   (874 x 402) too. Owner ruling 2026-12-24 ("Summon page small text boxes at the 13 px floor": the boxes grow, the texts
--   stay; Shared/SummonFit): every drawn text's box (its padding off) is at least one 13 px line tall per line of its text
--   (summon_text_box_holds_line). A text that still overflows its box at its drawn size (its width: not ruled) is listed
--   in summon_text_overflow_info, which never fails.
-- ui_fix_rebirth_clip: with RacerRebirth open, every drawn text fits its box and its glyphs (TextBounds placed by its
--   alignment) lie inside every clipping ancestor; the WARNING title's first letter starts clear of its plate's tint
--   bar (AnimePlate), which is drawn in the title's own vermilion.
-- ui_fix_quest_in_progress (design doc 4.42 / 4.46: quests are "ready, in progress and claimed"): a quest with some but
--   not all progress shows "IN PROGRESS" on its button, never "LOCKED". QuestDailyProgress / QuestDailyClaimed are set
--   locally (display only; the server decides) and put back.
-- ui_fix_run_lane (HUD_LAYOUT_SPEC 5 "Run lane", proposed): with RacerHud/RaceMap shown, the card (title row, progress
--   canvas, TIME / PB) sits in the right lane: top 8 px or more under WorldHud/WorldLabel, right edge 8 px or more left
--   of HudChrome/ShopColumn, left edge out of the centre third (>= 2/3 of the screen width), bottom 8 px or more above
--   the Turbo bar; it never touches the World label, the top-right pills or the column. The compact roll
--   (RollToast/Toast): on phones (viewport height 500 or less) its bottom stays within the top 30 % of the screen; with
--   the card shown its right edge stays 8 px or more left of the card.
-- ui_fix_team_seconds: every drawn stamina Seconds number of the team row is fully on screen and touches neither the
--   Turbo bar nor the Auto button (HudChrome AutoSlot), sampled while the active circle grows and bobs.
-- ui_fix_rebirth_bar (proposed colours): the requirement fill is vermilion (Dojo VermLight to Verm) while the cost is not
--   met; once it is, Money green (Palette.Money to MoneyDeep) when UiTheme.Rebirth.MetFillGreen is on (lead proposal,
--   kept off by the owner 2026-12-08), else still vermilion (the current rule). Driven by a local RebirthLevel (a level the Money
--   cannot pay, then one it can), put back after, over the server's rebirth_fill Money (twice the first cost, so both
--   exist on any save); the client never writes Money (the server's income tick would race it).
-- ui_fix_footer_plate (design doc 4.46 footer lacquer plate; lead's Studio run 2026-12-09: "REBIRTH LEVEL 20" 88 px wide
--   on a 78 px plate at 1271x601): with RacerRebirth open at a local RebirthLevel of 9, 10 and 20 (put back after), the
--   footer line's glyphs lie inside its FooterPlate with PLATE_MARGIN px or more on each side; RacerStats' points line
--   and RacerSettings' footer are judged as they stand. Desktop and phone (run again under the Device Simulator).
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")

local FLOOR = 13 -- px on screen (design doc 4.42)
local PLATE_MARGIN = 2 -- px of plate each side of the footer text (proposed: the least that reads as a plate)

local Module = {}

local function drawn(gui)
	local o = gui
	while o and o:IsA("GuiObject") do
		if not o.Visible then
			return false
		end
		o = o.Parent
	end
	local root = gui:FindFirstAncestorWhichIsA("LayerCollector")
	return root == nil or root.Enabled
end
local function isText(d)
	return (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and d.TextTransparency < 1
end
-- The product of every UIScale on `gui` and above it.
local function scaleOf(gui)
	local scale, o = 1, gui
	while o and not o:IsA("LayerCollector") do
		local s = o:FindFirstChildOfClass("UIScale")
		if s then
			scale *= s.Scale
		end
		o = o.Parent
	end
	return scale
end
-- The smallest size the text can draw at, in screen px.
local function screenPx(t)
	local scale = scaleOf(t)
	if t.TextScaled then
		local limit = t:FindFirstChildOfClass("UITextSizeConstraint")
		return limit and limit.MinTextSize or 1 -- screen px (see the header), not times the UIScales
	end
	return t.TextSize * scale
end
-- The text's box on screen, its UIPadding taken off.
local function textBox(t)
	local size = t.AbsoluteSize
	local pad = t:FindFirstChildOfClass("UIPadding")
	if pad then
		local scale = scaleOf(t)
		local w = pad.PaddingLeft.Scale * size.X + pad.PaddingLeft.Offset * scale
		w += pad.PaddingRight.Scale * size.X + pad.PaddingRight.Offset * scale
		local hgt = pad.PaddingTop.Scale * size.Y + pad.PaddingTop.Offset * scale
		hgt += pad.PaddingBottom.Scale * size.Y + pad.PaddingBottom.Offset * scale
		size -= Vector2.new(w, hgt)
	end
	return size
end
-- Measuring (L47 part 2, docs/BUGS.md text-measure-timeout). GetTextBoundsAsync loads the font face before it measures
-- and throws when that load fails (the lead's World 2 run, 2026-12-22: "HttpError: Timedout" on every call, for bundled
-- rbxasset faces that measured in World 1). A throw is not "does not fit": the face is tried MEASURE_TRIES times, then
-- counts as unloadable for the rest of the run (so a run does not wait out every timeout) and its texts are estimated by
-- GetTextSize in the Enum.Font of the same family with the nearest weight. When that enum's weight or style differs
-- (Kalam Bold set in Enum.Font.Kalam), the text is set in a box MEASURE_SLACK times narrower and judged MEASURE_SLACK
-- times wider, so an estimate is no more lenient than the face. A face with no Enum.Font of its family is not measured:
-- it does not fit, and says why. Both values are proposed.
local MEASURE_TRIES = 3 -- proposed
-- proposed (the lead, 2026-12-22; was 1.1, not safe). Measured by the lead (World 1, Edit, where faces load): exact /
-- estimate = GetTextBoundsAsync(Font.new(family, weight)).X / GetTextSize(text, px, Enum.Font).X, the largest over the
-- 8 Index texts (Mumon Rider, 1 in 1, 19 studs/s, EQUIP, The Golden King, Gojio's Sixfold Eyes, Cursed Talisman, Raga's
-- Wheel), panel texts (REBIRTH, Rebirth for x2 Gold, Total Distance, Best Time 1:23.45, Settings, Music Volume, SUMMON
-- x10, Team Power 12,345, Equip Best, Auto Delete Rares, 0123456789, Daily Reward Day 7, CLAIM!, Not enough coins) and
-- WWWWWWWW, mmmmmmmm, iiiiiiii, at 13, 14 and 18 px, for each face's nearest-weight enum:
--   Kalam Bold on Kalam               1.125 (real text at 14 px: "Settings" 1.097)
--   TitilliumWeb Bold                 1.188 ("iiiiiiii", pixel rounding on narrow glyphs; real texts at most 1.061)
--   TitilliumWeb Heavy                1.294 ("iiiiiiii"; real text at 14 px: "Settings" 1.091)
--   GothamSSm Bold on GothamBold      1.000
--   GothamSSm Heavy on GothamBlack    1.000 (a lighter Gotham for Heavy, 1.154, is never picked)
--   PermanentMarker                   1.000
-- The same ratio for heights is 1.000 everywhere, and a same-weight enum gives 1.000. 1.35 covers the worst, 1.294, with
-- margin. The slack only makes an estimate stricter (the box narrowed, the width judged wider): a larger slack risks a
-- false failure, never a false pass. A tie in weight goes to the heavier enum.
local MEASURE_SLACK = 1.35 -- proposed
local unloadable = {} -- face key -> the error, for this run
local enumFaces -- family -> { { Enum.Font, weight, style } }, in Enum.Font's order
local function resetMeasure()
	table.clear(unloadable)
end
local function faceKey(f)
	return ("%s|%s|%s"):format(f.Family, f.Weight.Name, f.Style.Name)
end
-- The Enum.Font of the face's family with the nearest weight (the same style first; a tie to the heavier enum, which
-- draws no narrower), and whether it is the same face.
local function enumFor(f)
	if not enumFaces then
		enumFaces = {}
		for _, item in Enum.Font:GetEnumItems() do
			local ok, g = pcall(Font.fromEnum, item)
			if ok and g then
				enumFaces[g.Family] = enumFaces[g.Family] or {}
				table.insert(enumFaces[g.Family], { item, g.Weight, g.Style })
			end
		end
	end
	local best, bestGap, bestWeight
	for _, row in enumFaces[f.Family] or {} do
		local gap = math.abs(row[2].Value - f.Weight.Value) + (row[3] == f.Style and 0 or 10000)
		if best == nil or gap < bestGap or (gap == bestGap and row[2].Value > bestWeight) then
			best, bestGap, bestWeight = row[1], gap, row[2].Value
		end
	end
	return best, bestGap == 0
end
-- Whether the text fits `box` at `px`, and how it was measured: "exact", "estimated" or "unmeasured: <error>".
local function fitsAt(t, px, box)
	local f = t.FontFace
	local key = faceKey(f)
	local width = t.TextWrapped and box.X or 1e6
	local err = unloadable[key]
	if err == nil then
		local params = Instance.new("GetTextBoundsParams")
		params.Text, params.Font, params.Size, params.Width = t.Text, f, px, width
		for try = 1, MEASURE_TRIES do
			local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
			if ok then
				return bounds.X <= box.X + 0.5 and bounds.Y <= box.Y + 0.5, "exact"
			end
			err = tostring(bounds)
			if try < MEASURE_TRIES then
				task.wait(0.25 * try)
			end
		end
		unloadable[key] = err
	end
	local item, same = enumFor(f)
	if item == nil then
		return false, "unmeasured: " .. err
	end
	local slack = same and 1 or MEASURE_SLACK
	local ok, size = pcall(TextService.GetTextSize, TextService, t.Text, px, item, Vector2.new(width / slack, 1e6))
	if not ok then
		return false, "unmeasured: " .. err .. "; " .. tostring(size)
	end
	return size.X * slack <= box.X + 0.5 and size.Y <= box.Y + 0.5, "estimated"
end
-- What fitsAt fell back on this run, for the info row: "all exact" or each estimated face and its error.
local function measureInfo()
	local out = {}
	for key, err in unloadable do
		table.insert(out, key .. ": " .. err)
	end
	table.sort(out)
	return #out == 0 and "all exact" or ("estimated: " .. table.concat(out, "; "))
end
-- The size a text is drawn at, in screen px: a fixed TextSize times every UIScale above it; a scaled text the largest
-- whole size from its MinTextSize up to its MaxTextSize (screen px, see the header) at which it fits its box.
local function drawnPx(t)
	if not t.TextScaled then
		return t.TextSize * scaleOf(t)
	end
	local limit = t:FindFirstChildOfClass("UITextSizeConstraint")
	local lo, hi = limit and limit.MinTextSize or 1, math.min(limit and limit.MaxTextSize or 100, 100)
	local box = textBox(t)
	if fitsAt(t, hi, box) then
		return hi
	end
	lo = math.floor(lo)
	while hi - lo > 1 do
		local mid = math.floor((lo + hi) / 2)
		if fitsAt(t, mid, box) then
			lo = mid
		else
			hi = mid
		end
	end
	return lo
end
-- Where the glyphs are drawn: TextBounds placed in the box by the alignment (padding included).
local function glyphs(t)
	local pos, size = t.AbsolutePosition, t.AbsoluteSize
	local pad = t:FindFirstChildOfClass("UIPadding")
	local scale = scaleOf(t)
	if pad then
		local l = pad.PaddingLeft.Scale * size.X + pad.PaddingLeft.Offset * scale
		local r = pad.PaddingRight.Scale * size.X + pad.PaddingRight.Offset * scale
		local tp = pad.PaddingTop.Scale * size.Y + pad.PaddingTop.Offset * scale
		local b = pad.PaddingBottom.Scale * size.Y + pad.PaddingBottom.Offset * scale
		pos, size = pos + Vector2.new(l, tp), size - Vector2.new(l + r, tp + b)
	end
	local bounds = t.TextBounds
	local x = pos.X
	if t.TextXAlignment == Enum.TextXAlignment.Center then
		x = pos.X + (size.X - bounds.X) / 2
	elseif t.TextXAlignment == Enum.TextXAlignment.Right then
		x = pos.X + size.X - bounds.X
	end
	local y = pos.Y
	if t.TextYAlignment == Enum.TextYAlignment.Center then
		y = pos.Y + (size.Y - bounds.Y) / 2
	elseif t.TextYAlignment == Enum.TextYAlignment.Bottom then
		y = pos.Y + size.Y - bounds.Y
	end
	return Vector2.new(x, y), Vector2.new(x + bounds.X, y + bounds.Y)
end

function Module.Build(h)
	local scenarios = {}
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local function list(res, name, wrong)
		h.check(res, name, #wrong == 0 and "none" or table.concat(wrong, "; "), "none", #wrong == 0)
	end

	local function floorChecks(res, guiName, tag)
		local gui = playerGui:FindFirstChild(guiName)
		local small, count = {}, 0
		for _, d in gui and gui:GetDescendants() or {} do
			if isText(d) and drawn(d) and d.AbsoluteSize.X > 0 then
				count += 1
				local px = screenPx(d)
				if px < FLOOR - 0.01 then
					table.insert(small, ("%s %q %.1fpx"):format(d:GetFullName(), d.Text, px))
				end
			end
		end
		h.check(res, tag .. "_texts_found", count, ">= 1", count >= 1)
		list(res, tag .. "_text_13px", small)
	end

	function scenarios.ui_fix_text_floor(res)
		resetMeasure() -- each run measures afresh (a face unloadable last run is tried again)
		for _, name in { "RacerRebirth", "RacerStats", "RacerSettings" } do
			local restore = h.setPanels({ name .. "/Panel" })
			task.wait(0.3) -- the layout passes are deferred
			floorChecks(res, name, name)
			if name == "RacerSettings" then
				-- the PLAYER PROFILE tab: its cards are sized by the same layout pass while hidden, so judge them as
				-- they would draw (the profile host is the only hidden part of their chain)
				local gui = playerGui:FindFirstChild(name)
				local host = gui and gui:FindFirstChild("PlayerProfile", true)
				local small, count = {}, 0
				for _, d in host and host:GetDescendants() or {} do
					if isText(d) then
						count += 1
						local px = screenPx(d)
						if px < FLOOR - 0.01 then
							table.insert(small, ("%s %q %.1fpx"):format(d:GetFullName(), d.Text, px))
						end
					end
				end
				h.check(res, "RacerSettings_profile_texts_found", count, ">= 1", count >= 1)
				list(res, "RacerSettings_profile_text_13px", small)
			end
			restore()
		end
		-- The duel panels, as drawn (see the header)
		for _, path in { "DuelUi/PickPanel", "DuelUi/InvitePanel" } do
			local restore = h.setPanels({ path })
			task.wait(0.3) -- the layout passes are deferred
			local gui = playerGui:FindFirstChild("DuelUi")
			local panel = gui and gui:FindFirstChild(string.match(path, "/(.+)$"))
			local tag = string.gsub(path, "/", "_")
			local small, count = {}, 0
			for _, d in panel and panel:GetDescendants() or {} do
				if isText(d) and drawn(d) and d.AbsoluteSize.X > 0 then
					count += 1
					local px = drawnPx(d)
					if px < FLOOR - 0.01 then
						table.insert(small, ("%s %q %.1fpx"):format(d:GetFullName(), d.Text, px))
					end
				end
			end
			h.check(res, tag .. "_shown", panel ~= nil and drawn(panel), true, panel ~= nil and drawn(panel))
			h.check(res, tag .. "_texts_found", count, ">= 1", count >= 1)
			list(res, tag .. "_drawn_text_13px", small)
			restore()
		end
	end

	-- The Index cards, as drawn (see the header)
	local function indexCards(res)
		local restore = h.setPanels({ "RacerIndex/Panel" })
		task.wait(0.3) -- the layout passes are deferred
		local gui = playerGui:FindFirstChild("RacerIndex")
		local host = gui and gui:FindFirstChild("GridHost", true)
		local gallery = host and host:FindFirstChild("Gallery")
		local small, spill, tiles = {}, {}, 0
		for _, tile in gallery and gallery:GetChildren() or {} do
			if tile:IsA("GuiObject") and drawn(tile) and tile:FindFirstChild("CharacterName") then
				tiles += 1
				local parts = { { tile.CharacterName, 13 } }
				for _, pair in { { "Odds", 14 }, { "Info", 14 } } do
					local label = tile:FindFirstChild(pair[1])
					if label then
						table.insert(parts, { label, pair[2] })
					end
				end
				local equip = tile:FindFirstChild("Equip")
				for _, d in equip and equip:GetChildren() or {} do
					if d:IsA("TextLabel") then
						table.insert(parts, { d, 13 })
					end
				end
				for _, pair in parts do
					local label, floor = pair[1], pair[2]
					if isText(label) and drawn(label) and label.Text ~= "" and label.AbsoluteSize.X > 0 then
						local px = drawnPx(label)
						if px < floor - 0.01 then
							table.insert(
								small,
								("%s %q %.1fpx < %d"):format(label:GetFullName(), label.Text, px, floor)
							)
						end
						-- the floor holds only if the text fits its box at that size (a floor over a short box overflows)
						local fits, how = fitsAt(label, floor, textBox(label))
						if not fits then
							table.insert(
								spill,
								("%s %q at %d px (%s)"):format(label:GetFullName(), label.Text, floor, how)
							)
						end
					end
				end
			end
			if tiles >= 14 then
				break -- two desktop rows are enough: every card is laid out alike
			end
		end
		h.check(res, "index_cards_found", tiles, ">= 1", tiles >= 1)
		list(res, "index_card_text_drawn_floor", small)
		list(res, "index_card_text_fits_at_floor", spill)
		local fade = host and host:FindFirstChild("AnimeScrollFade")
		h.check(res, "index_scroll_fade", fade ~= nil, true, fade ~= nil)
		restore()
	end
	-- The Index's Sidekick and Relic card pages (docs/BUGS.md index-sidekick-relic-card-name-width, L37): each tab opened
	-- as InventoryTabs' show() does (InventoryTab, then only that page visible), every card's name drawn at 13 px or more
	-- and fitting its box at 13 px. An unowned card reads "???", so each name is judged with its real name (the
	-- config's, by the tile's Id) for the check and put back after: the box must hold every name the page can show.
	local function indexCardPages(res)
		local shared = ReplicatedStorage:WaitForChild("Shared")
		local configs = {
			Sidekicks = require(shared:WaitForChild("SidekickConfig")),
			Relics = require(shared:WaitForChild("RelicConfig")),
		}
		local restore = h.setPanels({ "RacerIndex/Panel" })
		task.wait(0.3)
		local gui = playerGui:FindFirstChild("RacerIndex")
		local host = gui and gui:FindFirstChild("GridHost", true)
		local was = gui and gui:GetAttribute("InventoryTab")
		local shown = {}
		for _, pageName in { "Gallery", "EnemiesPage", "SidekicksPage", "RelicsPage" } do -- InventoryTabs' pages
			local page = host and host:FindFirstChild(pageName)
			if page then
				shown[page] = page.Visible
			end
		end
		for _, tab in { "Sidekicks", "Relics" } do
			local pageName = tab .. "Page"
			local tag = "index_" .. string.lower(tab)
			local page = host and host:FindFirstChild(pageName)
			if gui and page then
				gui:SetAttribute("InventoryTab", tab)
				for other in shown do
					other.Visible = other == page
				end
			end
			task.wait(0.4) -- the deferred restyle (IndexAnimeStyle queues on InventoryTab) and layout
			local small, spill, tiles, texts = {}, {}, 0, {}
			for _, tile in page and page:GetChildren() or {} do
				local name = tile:IsA("GuiObject") and drawn(tile) and tile:FindFirstChild("CharacterName")
				local row = name and configs[tab].Get(tile.Name)
				if name and row and row.Name then
					tiles += 1
					texts[name] = name.Text
					name.Text = row.Name
				end
			end
			task.wait(0.1) -- the new texts laid out
			for name in texts do
				if isText(name) and drawn(name) and name.AbsoluteSize.X > 0 then
					local px = drawnPx(name)
					if px < FLOOR - 0.01 then
						table.insert(small, ("%s %q %.1fpx < %d"):format(name:GetFullName(), name.Text, px, FLOOR))
					end
					local fits, how = fitsAt(name, FLOOR, textBox(name))
					if not fits then
						table.insert(spill, ("%s %q at %d px (%s)"):format(name:GetFullName(), name.Text, FLOOR, how))
					end
				end
			end
			for name, text in texts do
				name.Text = text
			end
			h.check(res, tag .. "_tab_shown", page ~= nil and drawn(page), true, page ~= nil and drawn(page))
			h.check(res, tag .. "_cards_found", tiles, ">= 5", tiles >= 5)
			list(res, tag .. "_card_name_drawn_floor", small)
			list(res, tag .. "_card_text_fits_at_floor", spill)
		end
		for page, visible in shown do
			page.Visible = visible
		end
		if gui then
			gui:SetAttribute("InventoryTab", was)
		end
		restore()
	end
	-- The Team page (docs/BUGS.md team-fixed-text-under-13, L22): with RacerTeam/Panel open, every drawn text reads at
	-- 13 px or more (tabs 14), as drawn; its fixed texts are drawn times the page's Fit scale (window height / 1080), so
	-- this bites at short windows (run again at 375 px or so)
	local function teamTexts(res)
		local restore = h.setPanels({ "RacerTeam/Panel" })
		task.wait(0.4) -- layout and the deferred floor
		local gui = playerGui:FindFirstChild("RacerTeam")
		local panel = gui and gui:FindFirstChild("Panel")
		local small, count = {}, 0
		for _, d in panel and panel:GetDescendants() or {} do
			-- TextBoxes too (Search), by their text or placeholder
			local box = d:IsA("TextBox") and (d.Text ~= "" or d.PlaceholderText ~= "")
			if (isText(d) or box) and drawn(d) and d.AbsoluteSize.X > 0 then
				count += 1
				local floor = (d.Parent and d.Parent.Name == "Tabs") and 14 or FLOOR
				local px = drawnPx(d)
				if px < floor - 0.01 then
					table.insert(small, ("%s %q %.1fpx < %d"):format(d:GetFullName(), d.Text, px, floor))
				end
			end
		end
		h.check(res, "team_texts_found", count, ">= 1", count >= 1)
		list(res, "team_text_drawn_floor", small)
		restore()
	end
	-- The Summon page (see the header): the floor and a box under one 13 px line fail (owner ruling 2026-12-24); any
	-- other overflow is info
	local function summonTexts(res)
		local restore = h.setPanels({ "RacerSidekicks/Canvas" })
		task.wait(0.5) -- the page's layout and the deferred floor
		local gui = playerGui:FindFirstChild("RacerSidekicks")
		local canvas = gui and gui:FindFirstChild("Canvas")
		local small, short, spill, count = {}, {}, {}, 0
		for _, d in canvas and canvas:GetDescendants() or {} do
			local box = d:IsA("TextBox") and (d.Text ~= "" or d.PlaceholderText ~= "")
			if (isText(d) or box) and drawn(d) and d.AbsoluteSize.X > 0 then
				count += 1
				local px = drawnPx(d)
				if px < FLOOR - 0.01 then
					table.insert(small, ("%s %q %.1fpx"):format(d:GetFullName(), d.Text, px))
				end
				local lines = select(2, string.gsub(d.Text, "\n", "")) + 1
				local tall = textBox(d).Y
				if tall < FLOOR * lines - 0.5 then
					table.insert(short, ("%s %q box %.1f px < %d"):format(d:GetFullName(), d.Text, tall, FLOOR * lines))
				end
				if d.Text ~= "" and not fitsAt(d, math.max(px, FLOOR), textBox(d)) then
					local size = textBox(d)
					table.insert(
						spill,
						("%s %q at %.0f px in %.0fx%.0f"):format(
							d:GetFullName(),
							d.Text,
							math.max(px, FLOOR),
							size.X,
							size.Y
						)
					)
				end
			end
		end
		h.check(res, "summon_page_shown", canvas ~= nil and drawn(canvas), true, canvas ~= nil and drawn(canvas))
		h.check(res, "summon_texts_found", count, ">= 1", count >= 1)
		list(res, "summon_text_drawn_floor", small)
		list(res, "summon_text_box_holds_line", short)
		h.check(
			res,
			"summon_text_overflow_info",
			#spill == 0 and "none" or (#spill .. ": " .. table.concat(spill, "; ")),
			"info: widths not ruled (heights: summon_text_box_holds_line)",
			true
		)
		restore()
	end
	local textFloor = scenarios.ui_fix_text_floor
	function scenarios.ui_fix_text_floor(res)
		textFloor(res)
		indexCards(res)
		indexCardPages(res)
		teamTexts(res)
		summonTexts(res)
		-- info, never fails: a face GetTextBoundsAsync could not load was judged by estimate (docs/BUGS.md
		-- text-measure-timeout)
		h.check(res, "text_measure_info", measureInfo(), "info: estimated faces listed", true)
	end

	function scenarios.ui_fix_rebirth_clip(res)
		local restore = h.setPanels({ "RacerRebirth/Panel" })
		task.wait(0.3)
		local gui = playerGui:FindFirstChild("RacerRebirth")
		local cut = {}
		for _, d in gui and gui:GetDescendants() or {} do
			if isText(d) and drawn(d) and d.AbsoluteSize.X > 0 then
				if not d.TextFits then
					table.insert(cut, d:GetFullName() .. " does not fit")
				end
				local g0, g1 = glyphs(d)
				local o = d.Parent
				while o and o:IsA("GuiObject") do
					if o.ClipsDescendants then
						local c0, c1 = o.AbsolutePosition, o.AbsolutePosition + o.AbsoluteSize
						if g0.X < c0.X - 0.5 or g0.Y < c0.Y - 0.5 or g1.X > c1.X + 0.5 or g1.Y > c1.Y + 0.5 then
							table.insert(cut, ("%s cut by %s"):format(d:GetFullName(), o.Name))
						end
					end
					o = o.Parent
				end
			end
		end
		list(res, "rebirth_text_unclipped", cut)
		local warning = gui and gui:FindFirstChild("Warning", true)
		local title = warning and warning:FindFirstChild("WarningTitle")
		local bar = warning and warning:FindFirstChild("AnimePlate")
		h.check(res, "warning_parts", title ~= nil and bar ~= nil, true, title ~= nil and bar ~= nil)
		if title and bar then
			local g0 = glyphs(title)
			local barRight = bar.AbsolutePosition.X + bar.AbsoluteSize.X
			local clear = g0.X >= barRight + 1
			h.check(res, "warning_w_clear_of_bar", ("%.1f vs %.1f"):format(g0.X, barRight), ">= bar + 1", clear)
		end
		restore()
	end

	function scenarios.ui_fix_quest_in_progress(res)
		local QuestConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("QuestConfig"))
		local PanelSwitch = require(script.Parent.Parent:WaitForChild("PanelSwitch"))
		local quest = QuestConfig.Daily[1]
		h.check(res, "quest_target_above_1", quest and quest.Target, "> 1", quest ~= nil and quest.Target > 1)
		if not quest or quest.Target <= 1 then
			return
		end
		local saved = {
			QuestDailyProgress = player:GetAttribute("QuestDailyProgress"),
			QuestDailyClaimed = player:GetAttribute("QuestDailyClaimed"),
		}
		local ok, err = pcall(function()
			player:SetAttribute("QuestDailyProgress", HttpService:JSONEncode({ [quest.Id] = 1 }))
			player:SetAttribute("QuestDailyClaimed", "{}")
			PanelSwitch.Action("Quests")
			task.wait(0.6)
			local row
			for _, d in playerGui:GetDescendants() do
				if d.Name == quest.Id and d:IsA("GuiButton") and d:FindFirstChild("Claim") and drawn(d) then
					row = d
				end
			end
			h.check(res, "quest_row_shown", row ~= nil, true, row ~= nil)
			if not row then
				return
			end
			h.check(
				res,
				"quest_row_in_progress",
				row:GetAttribute("AnimeRow"),
				"Progress",
				row:GetAttribute("AnimeRow") == "Progress"
			)
			local texts = {}
			for _, d in { row.Claim, table.unpack(row.Claim:GetDescendants()) } do
				if isText(d) and drawn(d) then
					table.insert(texts, d.Text)
				end
			end
			local shown = table.concat(texts, " | ")
			h.check(res, "quest_button_not_locked", shown, "no LOCKED", not string.find(shown, "LOCKED", 1, true))
			h.check(
				res,
				"quest_button_in_progress",
				shown,
				"IN PROGRESS",
				string.find(shown, "IN PROGRESS", 1, true) ~= nil
			)
		end)
		if PanelSwitch.IsOpen("Daily") then
			PanelSwitch.Close("Daily")
		end
		for name, value in saved do
			player:SetAttribute(name, value)
		end
		h.check(res, "ran_without_error", ok and "ok" or tostring(err), "ok", ok)
	end

	local function rectOf(g)
		return g.AbsolutePosition, g.AbsolutePosition + g.AbsoluteSize
	end
	local function touching(a, b)
		local a0, a1 = rectOf(a)
		local b0, b1 = rectOf(b)
		return not (a1.X <= b0.X or b1.X <= a0.X or a1.Y <= b0.Y or b1.Y <= a0.Y)
	end

	function scenarios.ui_fix_run_lane(res)
		local racer = playerGui:WaitForChild("RacerHud", 10)
		local card = racer and racer:FindFirstChild("RaceMap")
		local chrome = playerGui:FindFirstChild("HudChrome")
		local column = chrome and chrome:FindFirstChild("ShopColumn")
		local top = chrome and chrome:FindFirstChild("TopRight")
		local world = playerGui:FindFirstChild("WorldHud") and playerGui.WorldHud:FindFirstChild("WorldLabel")
		local turbo = racer and racer:FindFirstChild("Turbo")
		local parts = card and column and top and turbo
		h.check(res, "lane_parts", parts ~= nil, true, parts ~= nil)
		if not parts then
			return
		end
		local wasShown = card.Visible
		card.Visible = true -- the card shows during a race; its spot is fitted every frame either way
		task.wait(0.3)
		local screen = racer.AbsoluteSize
		local c0, c1 = rectOf(card)
		local origin = racer.AbsolutePosition
		local leftLimit = origin.X + screen.X * 2 / 3
		local wrong = {}
		if world and world.Visible then
			local _, w1 = rectOf(world)
			if c0.Y < w1.Y + 8 - 0.5 then
				table.insert(wrong, ("top %.1f above World label bottom %.1f + 8"):format(c0.Y, w1.Y))
			end
			if touching(card, world) then
				table.insert(wrong, "touches the World label")
			end
		end
		if column.Visible and c1.X > column.AbsolutePosition.X - 8 + 0.5 then
			table.insert(wrong, ("right %.1f past column %.1f - 8"):format(c1.X, column.AbsolutePosition.X))
		end
		if c0.X < leftLimit - 0.5 then
			table.insert(wrong, ("left %.1f inside the centre third (%.1f)"):format(c0.X, leftLimit))
		end
		if c1.Y > turbo.AbsolutePosition.Y - 8 + 0.5 then
			table.insert(wrong, ("bottom %.1f below Turbo top %.1f - 8"):format(c1.Y, turbo.AbsolutePosition.Y))
		end
		if touching(card, top) then
			table.insert(wrong, "touches the top-right pills")
		end
		list(res, "map_in_right_lane", wrong)

		local rollGui = playerGui:FindFirstChild("RollToast")
		local toast = rollGui and rollGui:FindFirstChild("Toast", true)
		h.check(res, "toast_exists", toast ~= nil, true, toast ~= nil)
		if toast then
			local inset = GuiService:GetGuiInset().Y
			local camera = workspace.CurrentCamera
			local view = camera and camera.ViewportSize or Vector2.new(1920, 1080)
			local t0, t1 = rectOf(toast)
			if view.Y <= 500 then
				local bottom = t1.Y + inset
				h.check(
					res,
					"toast_top_band",
					("%.1f of %.1f"):format(bottom, view.Y),
					"<= 30 %",
					bottom <= 0.3 * view.Y + 0.5
				)
			end
			h.check(
				res,
				"toast_left_of_lane",
				("%.1f vs %.1f"):format(t1.X, c0.X),
				"<= card - 8",
				t1.X <= c0.X - 8 + 0.5
			)
			h.check(res, "toast_on_screen", t0.Y + inset >= -0.5, true, t0.Y + inset >= -0.5)
		end
		card.Visible = wasShown
	end

	function scenarios.ui_fix_team_seconds(res)
		local racer = playerGui:WaitForChild("RacerHud", 10)
		local row = racer and racer:FindFirstChild("Level") and racer.Level:FindFirstChild("Team")
		local turbo = racer and racer:FindFirstChild("Turbo")
		local chrome = playerGui:FindFirstChild("HudChrome")
		local auto = chrome and chrome:FindFirstChild("AutoSlot")
		local autoParts = {}
		for _, d in auto and auto:GetDescendants() or {} do
			if d:IsA("GuiObject") and d.Name ~= "TouchHit" and drawn(d) and d.AbsoluteSize.X > 0 then
				if d:IsA("ImageLabel") or d:IsA("ImageButton") then
					table.insert(autoParts, d)
				end
			end
		end
		h.check(res, "seconds_parts", row ~= nil and turbo ~= nil, true, row ~= nil and turbo ~= nil)
		if not (row and turbo) then
			return
		end
		local wrong, seen = {}, 0
		local screen = racer.AbsoluteSize
		local origin = racer.AbsolutePosition
		for _ = 1, 15 do
			for _, slot in row:GetChildren() do
				local number = slot:FindFirstChild("Seconds")
				if number and drawn(number) and number.Text ~= "" then
					seen += 1
					local n0, n1 = rectOf(number)
					if touching(number, turbo) then
						table.insert(wrong, slot.Name .. " Seconds under the Turbo bar")
					end
					for _, part in autoParts do
						if touching(number, part) then
							table.insert(wrong, slot.Name .. " Seconds on Auto's " .. part.Name)
						end
					end
					if
						n0.X < origin.X - 0.5
						or n0.Y < origin.Y - 0.5
						or n1.X > origin.X + screen.X + 0.5
						or n1.Y > origin.Y + screen.Y + 0.5
					then
						table.insert(wrong, slot.Name .. " Seconds off screen")
					end
				end
			end
			task.wait(0.1)
		end
		h.check(res, "seconds_shown", seen, ">= 1 (a team member)", seen >= 1)
		local unique, out = {}, {}
		for _, w in wrong do
			if not unique[w] then
				unique[w] = true
				table.insert(out, w)
			end
		end
		list(res, "seconds_clear", out)
	end

	function scenarios.ui_fix_rebirth_bar(res)
		local RebirthConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RebirthConfig"))
		local UiTheme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiTheme"))
		local AnimeSkin = require(script.Parent.Parent:WaitForChild("AnimeSkin"))
		local money = player:FindFirstChild("leaderstats") and player.leaderstats:FindFirstChild("Money")
		h.check(res, "rebirth_money_found", money ~= nil, true, money ~= nil)
		if not money then
			return
		end
		-- The state is driven by the shown rebirth level (a local RebirthLevel attribute: the server writes it only on a
		-- rebirth), never by a client Money write: the server's income tick puts the real Money back within about 0.1 s and the
		-- fill repaints (lead's Studio run 2026-12-08). Unmet: the highest level whose cost is above the Money, met: the
		-- lowest whose cost the Money covers, both below MAX_LEVEL, each kept clear of the Money by a factor of 2 so the
		-- income during the wait cannot cross it.
		-- The server's rebirth_fill (UiScenarios.Needs) puts Money at twice the first rebirth's cost: level 0 is then met
		-- and the last level unmet on any save. Waited for, as the write replicates.
		local fixed = 2 * RebirthConfig.Requirements(0).Money
		local deadline = os.clock() + 5
		while money.Value < fixed and os.clock() < deadline do
			task.wait(0.05)
		end
		h.check(res, "rebirth_fill_money", money.Value, ">= " .. fixed, money.Value >= fixed)
		local now = money.Value
		local unmetLevel, metLevel
		for level = 0, RebirthConfig.MAX_LEVEL - 1 do
			local cost = RebirthConfig.Requirements(level).Money
			if cost > 2 * now then
				unmetLevel = level -- the last one wins: the biggest gap
			elseif cost * 2 <= now and metLevel == nil then
				metLevel = level
			end
		end
		h.check(res, "rebirth_unmet_level", unmetLevel, "a level costing > 2 x Money", unmetLevel ~= nil)
		h.check(res, "rebirth_met_level", metLevel, "a level costing <= Money / 2", metLevel ~= nil)
		local before = player:GetAttribute("RebirthLevel")
		local restore = h.setPanels({ "RacerRebirth/Panel" })
		local ok, err = pcall(function()
			local gui = playerGui:FindFirstChild("RacerRebirth")
			local fill
			for _, d in gui and gui:GetDescendants() or {} do
				if d.Name == "Fill" and d:FindFirstChild("DojoFill") then
					fill = d
				end
			end
			h.check(res, "rebirth_fill_found", fill ~= nil, true, fill ~= nil)
			if not fill then
				return
			end
			local function colours()
				local keys = fill.DojoFill.Color.Keypoints
				return keys[1].Value, keys[#keys].Value
			end
			local function same(c, want)
				return math.abs(c.R - want.R) + math.abs(c.G - want.G) + math.abs(c.B - want.B) < 0.01
			end
			local D = AnimeSkin.Dojo.Colors
			if unmetLevel then
				player:SetAttribute("RebirthLevel", unmetLevel)
				task.wait(0.3)
				local a, b = colours()
				local still = not RebirthConfig.CanRebirth(unmetLevel, money.Value)
				h.check(res, "rebirth_unmet_held", still, true, still)
				local verm = same(a, D.VermLight) and same(b, D.Verm)
				h.check(res, "rebirth_fill_vermilion_unmet", tostring(a) .. " " .. tostring(b), "VermLight Verm", verm)
			end
			if metLevel then
				player:SetAttribute("RebirthLevel", metLevel)
				task.wait(0.3)
				local a, b = colours()
				local still = RebirthConfig.CanRebirth(metLevel, money.Value)
				h.check(res, "rebirth_met_held", still, true, still)
				-- Green only behind UiTheme.Rebirth.MetFillGreen (lead proposal, kept off by the owner 2026-12-08); off, the current
				-- rule holds: vermilion when met too (ui_rebirth rebirth_bar_fill_green_when_met, design doc 4.46).
				local greenOn = UiTheme.Rebirth ~= nil and UiTheme.Rebirth.MetFillGreen == true
				local metOk = if greenOn
					then same(a, UiTheme.Palette.Money) and same(b, UiTheme.Palette.MoneyDeep)
					else same(a, D.VermLight) and same(b, D.Verm)
				h.check(
					res,
					"rebirth_fill_met",
					tostring(a) .. " " .. tostring(b),
					greenOn and "Money MoneyDeep" or "VermLight Verm",
					metOk
				)
			end
		end)
		player:SetAttribute("RebirthLevel", before)
		restore()
		h.check(res, "rebirth_bar_ran", ok and "ok" or tostring(err), "ok", ok)
	end

	-- The plate's room round a footer line's glyphs, in screen px; a string naming what is wrong, or nil.
	local function plateGap(line)
		local plate = line.Parent and line.Parent:FindFirstChild("FooterPlate")
		if not plate then
			return "no FooterPlate"
		end
		if not drawn(plate) then
			return "FooterPlate hidden"
		end
		local g0, g1 = glyphs(line)
		local p0, p1 = rectOf(plate)
		local left, right = g0.X - p0.X, p1.X - g1.X
		local top, bottom = g0.Y - p0.Y, p1.Y - g1.Y
		local least = math.min(left, right, top, bottom)
		if least < PLATE_MARGIN - 0.5 then
			return ("%q %.0fx%.0f on plate %.0fx%.0f (room L %.1f R %.1f T %.1f B %.1f)"):format(
				line.Text,
				line.TextBounds.X,
				line.TextBounds.Y,
				plate.AbsoluteSize.X,
				plate.AbsoluteSize.Y,
				left,
				right,
				top,
				bottom
			)
		end
		return nil
	end

	function scenarios.ui_fix_footer_plate(res)
		local before = player:GetAttribute("RebirthLevel")
		local restore = h.setPanels({ "RacerRebirth/Panel" })
		local ok, err = pcall(function()
			local gui = playerGui:FindFirstChild("RacerRebirth")
			local line = gui and gui:FindFirstChild("AnimeFooterLine", true)
			h.check(res, "rebirth_footer_found", line ~= nil, true, line ~= nil)
			if not line then
				return
			end
			-- The old plate failed only under a panel UIScale below about 0.72 ((88 + 40) x s < 88 + 4): record the scale,
			-- so a run in a large window reads as not reproducing the 2026-12-09 case (it passed at any scale either way)
			local panelScale = scaleOf(line)
			h.check(
				res,
				"rebirth_footer_scale",
				("%.3f"):format(panelScale),
				"recorded (below 0.72 reproduces the 2026-12-09 case)",
				true
			)
			for _, level in { 9, 10, 20 } do
				player:SetAttribute("RebirthLevel", level)
				task.wait(0.3) -- TextBounds, then the plate's fit
				local want = ("REBIRTH LEVEL %d"):format(level)
				h.check(res, "rebirth_footer_text_" .. level, line.Text, want, line.Text == want)
				local wrong = plateGap(line)
				h.check(res, "rebirth_footer_in_plate_" .. level, wrong or "inside", "inside", wrong == nil)
			end
		end)
		player:SetAttribute("RebirthLevel", before)
		restore()
		h.check(res, "rebirth_footer_ran", ok and "ok" or tostring(err), "ok", ok)
		-- the same plate under RacerStats' points and RacerSettings' footer, as they stand
		for _, spec in { { "RacerStats", "Points" }, { "RacerSettings", "AnimeFooterLine" } } do
			local back = h.setPanels({ spec[1] .. "/Panel" })
			task.wait(0.3)
			local gui = playerGui:FindFirstChild(spec[1])
			local line = gui and gui:FindFirstChild(spec[2], true)
			local shown = line ~= nil and isText(line) and drawn(line)
			h.check(res, spec[1] .. "_footer_found", shown, true, shown)
			if shown then
				local wrong = plateGap(line)
				h.check(res, spec[1] .. "_footer_in_plate", wrong or "inside", "inside", wrong == nil)
			end
			back()
		end
	end

	return { Scenarios = scenarios }
end

return Module
