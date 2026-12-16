--!nonstrict
-- The Ascension UI (design doc 4.52; docs/ASCENSION_SPEC.md section 9, all proposed). Studio scenarios:
--   ui_ascension        the ASCEND tab (hidden / shown, both strips, the row fits three), the view's states (below the
--                       level, ready, max rank) against Shared/AscensionLook and AscensionConfig, the confirm step
--                       (cancel sends nothing, confirm sends one argument-free Ascend, the reply shows), closing resets
--                       the view, the profile's ASCENSION row and the runner rank glow (Client/AscensionGlow), at the desktop view.
--   ui_ascension_phone  the same view at a phone-height game view (<= UiSpec.PhoneMaxHeight; run it there): two
--                       columns, nothing scrolls, everything inside the panel, 13 px text that fits, no button under
--                       another or under text, the confirm card over the content.
--   Both also judge the PERKS page (ASCENSION_SPEC 9.7, DD 4.52 perk list owner 2026-12-16): the PERKS button opens it
--   over the content, four cards inside it that follow AscensionLook.PerkCard, a buy takes two presses and sends one
--   AscensionPerkBuy(perkId) (intercepted by ascend_spy), BACK closes it.
-- The view's state is driven by local attributes (RebirthLevel, RebirthBest, Ascension, AscensionPoints), put back
-- after: the client only displays them. Presses go through the panel's test seam (RacerRebirth/AscendTest/Press, the
-- buttons' own handlers: a LocalScript can not fire Activated). Remotes.Ascend is the ascend_spy proxy
-- (UiScenarios.Needs), so nothing here really Ascends.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local FLOOR = 13 -- px on screen (design doc 4.42)
local PHONE_MAX = 500 -- UiSpec.PhoneMaxHeight
local ATTRS = { "RebirthLevel", "RebirthBest", "Ascension", "AscensionPoints", "AscensionSpent" }
-- the perk counts (AscensionPerk_<id>) are added from AscensionConfig.PERKS in Build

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
local function scaleOf(gui)
	local scale, o = 1, gui
	while o and not o:IsA("LayerCollector") do
		local s = o:FindFirstChildOfClass("UIScale")
		if s and s.Name ~= "MotionScale" and s.Name ~= "HoverScale" then
			scale *= s.Scale
		end
		o = o.Parent
	end
	return scale
end
local function screenPx(t)
	if t.TextScaled then
		local limit = t:FindFirstChildOfClass("UITextSizeConstraint")
		return limit and limit.MinTextSize or 1
	end
	return t.TextSize * scaleOf(t)
end
local function rectOf(g)
	local p, s = g.AbsolutePosition, g.AbsoluteSize
	return { x0 = p.X, y0 = p.Y, x1 = p.X + s.X, y1 = p.Y + s.Y }
end
local function inside(inner, outer)
	return inner.x0 >= outer.x0 - 0.5
		and inner.y0 >= outer.y0 - 0.5
		and inner.x1 <= outer.x1 + 0.5
		and inner.y1 <= outer.y1 + 0.5
end
local function overlap(a, b)
	return a.x0 < b.x1 - 0.5 and b.x0 < a.x1 - 0.5 and a.y0 < b.y1 - 0.5 and b.y0 < a.y1 - 0.5
end
local function rstr(r)
	return ("(%d,%d %dx%d)"):format(r.x0, r.y0, r.x1 - r.x0, r.y1 - r.y0)
end

-- h: check, setPanels, requestSetup
function Module.Build(h)
	local scenarios = {}
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local Shared = ReplicatedStorage:WaitForChild("Shared")
	local Look = require(Shared:WaitForChild("AscensionLook"))
	local Config = require(Shared:WaitForChild("AscensionConfig"))
	local RebirthConfig = require(Shared:WaitForChild("RebirthConfig"))
	local TOP, MAX = RebirthConfig.MAX_LEVEL, Config.MAX_RANK
	local PERKS = Config.PERKS or {}
	for _, perk in PERKS do
		if not table.find(ATTRS, "AscensionPerk_" .. perk.Id) then
			table.insert(ATTRS, "AscensionPerk_" .. perk.Id)
		end
	end

	local function settle(n)
		for _ = 1, n or 3 do
			RunService.RenderStepped:Wait()
		end
	end
	local function gui(name)
		return playerGui:FindFirstChild(name)
	end
	local function at(root, path)
		local node = root
		for piece in string.gmatch(path, "[^/]+") do
			node = node and node:FindFirstChild(piece)
		end
		return node
	end
	local function parts()
		local rebirth, stats = gui("RacerRebirth"), gui("RacerStats")
		local view = rebirth and at(rebirth, "Panel/Face/Ascension")
		return {
			Rebirth = rebirth,
			Panel = rebirth and at(rebirth, "Panel"),
			Face = rebirth and at(rebirth, "Panel/Face"),
			Tab = rebirth and at(rebirth, "Panel/Face/Header/Face/RebirthTabs/AscendTab"),
			Strip = rebirth and at(rebirth, "Panel/Face/Header/Face/RebirthTabs"),
			StatsTab = stats and at(stats, "Panel/Face/Header/Face/RebirthTabs/AscendTab"),
			StatsStrip = stats and at(stats, "Panel/Face/Header/Face/RebirthTabs"),
			StatsPanel = stats and at(stats, "Panel"),
			View = view,
			Button = view and view:FindFirstChild("AscendButton"),
			Confirm = view and view:FindFirstChild("Confirm"),
			PerksButton = view and view:FindFirstChild("PerksButton"),
			Perks = view and view:FindFirstChild("Perks"),
			Press = rebirth and at(rebirth, "AscendTest/Press"),
		}
	end
	local function text(node, name)
		local t = node and node:FindFirstChild(name, true)
		local isText = t ~= nil and (t:IsA("TextLabel") or t:IsA("TextButton"))
		return isText and t or nil, isText and t.Text or "missing"
	end
	local function press(p, what)
		p.Press:Fire(what)
		settle(3)
	end
	local function setState(level, best, rank, points)
		player:SetAttribute("RebirthLevel", level)
		player:SetAttribute("RebirthBest", best)
		player:SetAttribute("Ascension", rank)
		player:SetAttribute("AscensionPoints", points)
		settle(3)
	end
	local function spyCalls(attribute)
		local folder = ReplicatedStorage:FindFirstChild("UiTestAscendSpy")
		local raw = folder and folder:GetAttribute(attribute or "Calls") or "null"
		local ok, log = pcall(HttpService.JSONDecode, HttpService, raw)
		return ok and type(log) == "table" and log or nil
	end
	local function setPerks(points, counts)
		player:SetAttribute("AscensionPoints", points)
		for _, perk in PERKS do
			local n = counts[perk.Id] or 0
			player:SetAttribute("AscensionPerk_" .. perk.Id, n > 0 and n or nil)
		end
		settle(3)
	end
	local function waitCalls(n, seconds)
		local deadline = os.clock() + (seconds or 3)
		local log = spyCalls()
		while (log == nil or #log < n) and os.clock() < deadline do
			task.wait(0.05)
			log = spyCalls()
		end
		return log
	end

	-- The ASCEND view's drawn layout (both scenarios): every shown text and button inside the panel's face, 13 px or more,
	-- fitting; no button over another, no text over a button outside it; the confirm card (when shown) over the content.
	-- The restart line (owner answer PR #42 Q4, ASCENSION_SPEC 9.3): drawn with its text, under STAYS, above the
	-- buttons without touching them, at 13 px or more on screen and fitting its box.
	local function judgeRestart(res, p, tag)
		local line = p.Confirm:FindFirstChild("ConfirmRestart")
		local stays = p.Confirm:FindFirstChild("ConfirmStays")
		local yes, no = p.Confirm:FindFirstChild("ConfirmButton"), p.Confirm:FindFirstChild("CancelButton")
		local shown = line ~= nil and drawn(line) and line.Text == Look.ConfirmRestart
		h.check(res, tag .. "_confirm_restart_shown", line and line.Text, Look.ConfirmRestart, shown)
		if not (shown and stays and yes and no) then
			return
		end
		local r, s = rectOf(line), rectOf(stays)
		local top = math.min(rectOf(yes).y0, rectOf(no).y0)
		local order = r.y0 >= s.y0 + 0.5 and r.y1 <= top + 0.5
		h.check(res, tag .. "_confirm_restart_between", rstr(r), "under STAYS, above the buttons", order)
		local px = screenPx(line)
		h.check(res, tag .. "_confirm_restart_px", px, ">= 13", px >= FLOOR - 0.01)
		h.check(res, tag .. "_confirm_restart_fits", line.TextFits, true, line.TextFits)
	end
	local function judgeLayout(res, p, tag)
		local face = rectOf(p.Face)
		local outside, small, cut, hits = {}, {}, {}, {}
		local texts, buttons = {}, {}
		local confirmShown = p.Confirm and drawn(p.Confirm)
		-- an open overlay (the confirm card or the PERKS page) hides what it covers: only its own parts are judged for
		-- overlap
		local overlay = confirmShown and p.Confirm or (p.Perks and drawn(p.Perks) and p.Perks) or nil
		for _, d in p.View:GetDescendants() do
			if d:IsA("GuiObject") and drawn(d) then
				local underConfirm = overlay ~= nil and not overlay:IsAncestorOf(d) and d ~= overlay
				if not inside(rectOf(d), face) then
					table.insert(outside, d.Name .. rstr(rectOf(d)))
				end
				if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and d.TextTransparency < 1 then
					if screenPx(d) < FLOOR - 0.01 then
						table.insert(small, ("%s %.1fpx"):format(d.Name, screenPx(d)))
					end
					if not d.TextFits then
						table.insert(cut, d.Name)
					end
					if not underConfirm and not d:IsA("GuiButton") then
						table.insert(texts, d)
					end
				end
				if d:IsA("GuiButton") and not underConfirm then
					table.insert(buttons, d)
				end
				if d:IsA("ScrollingFrame") then
					table.insert(hits, "scrolls: " .. d.Name)
				end
			end
		end
		for i = 1, #buttons do
			for j = i + 1, #buttons do
				if overlap(rectOf(buttons[i]), rectOf(buttons[j])) then
					table.insert(hits, buttons[i].Name .. " x " .. buttons[j].Name)
				end
			end
			for _, t in texts do
				if not buttons[i]:IsAncestorOf(t) and overlap(rectOf(t), rectOf(buttons[i])) then
					table.insert(hits, t.Name .. " over " .. buttons[i].Name)
				end
			end
		end
		local function list(name, l)
			h.check(res, name .. "_" .. tag, #l == 0 and "none" or table.concat(l, "; "), "none", #l == 0)
		end
		list("inside_panel", outside)
		list("text_13px", small)
		list("text_fits", cut)
		list("no_overlap", hits)
		if confirmShown then
			local c = p.Confirm
			local covers = true
			for _, name in { "RankPlate", "ResetsLine", "StaysLine", "AscendButton" } do
				local node = p.View:FindFirstChild(name)
				-- a part the view hides (STAYS on phones, ASCENSION_SPEC 9.6) is not judged
				covers = covers and node ~= nil and (not drawn(node) or inside(rectOf(node), rectOf(c)))
			end
			h.check(res, "confirm_covers_content_" .. tag, covers, true, covers)
			h.check(
				res,
				"confirm_opaque_" .. tag,
				c.BackgroundTransparency,
				"<= 0.05",
				c.BackgroundTransparency <= 0.05
			)
		end
	end

	-- Shared preparation: the spy, the saved attributes, the panel open; `body(p)` runs inside, everything put back.
	local function run(res, body)
		local saved = {}
		for _, name in ATTRS do
			saved[name] = player:GetAttribute(name)
		end
		local spied, spyErr = h.requestSetup("ascend_spy")
		local remote = ReplicatedStorage:FindFirstChild("Remotes")
		remote = remote and remote:FindFirstChild("Ascend")
		local intercepted = spied == true and remote ~= nil and remote:GetAttribute("UiTestIntercepted") == true
		h.check(
			res,
			"ascend_spy_ready",
			intercepted and "ok" or tostring(spyErr or "not intercepted"),
			"ok",
			intercepted
		)
		if not intercepted then
			return -- never press CONFIRM against the real Remotes.Ascend
		end
		local restore = h.setPanels({ "RacerRebirth/Panel" })
		local ok, err = pcall(function()
			local p = parts()
			local found = p.Tab and p.StatsTab and p.View and p.Button and p.Confirm and p.Press
			h.check(res, "ascension_parts_found", found ~= nil, true, found ~= nil)
			if found then
				body(p)
			end
		end)
		h.check(res, "ran_without_error", ok and "ok" or tostring(err), "ok", ok)
		for _, name in ATTRS do
			player:SetAttribute(name, saved[name])
		end
		local p = parts()
		if p.Press then
			p.Press:Fire("Cancel")
			p.Press:Fire("RebirthTab")
		end
		restore()
	end

	-- The view's read-outs against AscensionLook for the attributes as set.
	local function judgeTexts(res, p, level, rank, points, tag)
		local want = {
			RankLine = Look.RankText(rank),
			TitleLine = Look.Title(rank) or "No title yet",
			PointsLine = Look.PointsText(points),
			LuckGive = Look.GivesLuckText(rank),
			PointGive = Look.GivesPointText(),
			ResetsLine = Look.Resets,
			StaysLine = Look.Stays,
			StatusLine = Look.ButtonState(level, rank).Status,
		}
		for name, value in want do
			local _, shown = text(p.View, name)
			h.check(res, tag .. "_" .. name, shown, value, shown == value)
		end
		local state = Look.ButtonState(level, rank)
		local _, label = text(p.Button, "AscendButtonLabel")
		if label == "missing" then
			label = p.Button.Text
		end
		h.check(res, tag .. "_button_active", p.Button.Active, state.Active, p.Button.Active == state.Active)
		h.check(res, tag .. "_button_label", label, state.Label, label == state.Label)
	end

	-- 9.7 the PERKS page: opens over the content, four cards from AscensionLook.PerkCard, two presses to buy, BACK.
	local function judgePerks(res, p, tag)
		h.check(
			res,
			tag .. "_perks_button_shown",
			p.PerksButton and drawn(p.PerksButton),
			true,
			p.PerksButton ~= nil and drawn(p.PerksButton)
		)
		h.check(
			res,
			tag .. "_perks_hidden_at_rest",
			p.Perks and drawn(p.Perks),
			false,
			p.Perks ~= nil and not drawn(p.Perks)
		)
		if not (p.PerksButton and p.Perks) then
			return
		end
		local counts = { [PERKS[2] and PERKS[2].Id or "none"] = 1 } -- the violet trail owned
		setPerks(3, counts)
		press(p, "Perks")
		local page = p.Perks
		h.check(res, tag .. "_perks_opens", drawn(page), true, drawn(page))
		local covers = true
		for _, name in { "RankPlate", "ResetsLine", "AscendButton", "PerksButton" } do
			local node = p.View:FindFirstChild(name)
			covers = covers and node ~= nil and (not drawn(node) or inside(rectOf(node), rectOf(page)))
		end
		h.check(res, tag .. "_perks_covers_content", covers, true, covers)
		h.check(
			res,
			tag .. "_perks_opaque",
			page.BackgroundTransparency,
			"<= 0.05",
			page.BackgroundTransparency <= 0.05
		)
		local _, pointsText = text(page, "PerkPoints")
		h.check(res, tag .. "_perks_points", pointsText, Look.PerkPointsText(3), pointsText == Look.PerkPointsText(3))
		local cards, bad = {}, {}
		for _, perk in PERKS do
			local card = page:FindFirstChild("Card_" .. perk.Id)
			local want = Look.PerkCard(perk.Id, counts[perk.Id] or 0, 3)
			if not (card and drawn(card)) then
				table.insert(bad, perk.Id .. " missing")
			else
				table.insert(cards, card)
				if not inside(rectOf(card), rectOf(page)) then
					table.insert(bad, perk.Id .. " outside the page")
				end
				local buy = card:FindFirstChild("BuyButton")
				if not (buy and inside(rectOf(buy), rectOf(card))) then
					table.insert(bad, perk.Id .. " button outside its card")
				end
				for name, value in { PerkName = want.Name, PerkInfo = want.Info, PerkCost = want.Cost } do
					local _, shown = text(card, name)
					if shown ~= value then
						table.insert(bad, ("%s %s %q ~= %q"):format(perk.Id, name, shown, value))
					end
				end
				if buy and (buy.Text ~= want.Label or buy.Active ~= want.Active) then
					table.insert(bad, ("%s button %s/%s"):format(perk.Id, buy.Text, tostring(buy.Active)))
				end
			end
		end
		for i = 1, #cards do
			for j = i + 1, #cards do
				if overlap(rectOf(cards[i]), rectOf(cards[j])) then
					table.insert(bad, cards[i].Name .. " x " .. cards[j].Name)
				end
			end
		end
		h.check(res, tag .. "_perk_cards", #bad == 0 and "ok" or table.concat(bad, "; "), "ok", #bad == 0)
		judgeLayout(res, p, tag .. "_perks")
		-- a buy takes two presses: the first arms the button (SURE?) and sends nothing, the second sends the id once
		local bag = PERKS[1] and PERKS[1].Id
		local bagCard = bag and page:FindFirstChild("Card_" .. bag)
		local bagBuy = bagCard and bagCard:FindFirstChild("BuyButton")
		press(p, "BuyPerk:" .. tostring(bag))
		h.check(
			res,
			tag .. "_perk_first_press_arms",
			bagBuy and bagBuy.Text,
			"SURE?",
			bagBuy ~= nil and bagBuy.Text == "SURE?"
		)
		task.wait(0.3)
		local log = spyCalls("PerkCalls")
		h.check(res, tag .. "_perk_first_press_sends_nothing", log and #log, 0, log ~= nil and #log == 0)
		press(p, "BuyPerk:" .. tostring(bag))
		local deadline = os.clock() + 3
		repeat
			task.wait(0.05)
			log = spyCalls("PerkCalls")
		until (log and #log >= 1) or os.clock() > deadline
		h.check(res, tag .. "_perk_second_press_sends_one", log and #log, 1, log ~= nil and #log == 1)
		h.check(res, tag .. "_perk_sends_id", log and log[1], bag, log ~= nil and log[1] == bag)
		task.wait(0.3)
		local _, reply = text(page, "PerkPoints")
		h.check(res, tag .. "_perk_reply_shown", reply, "Please wait", reply == "Please wait")
		-- an owned trail and a bag bought five times cannot be pressed
		setPerks(9, { [bag] = 5 })
		local _, maxLabel = text(page:FindFirstChild("Card_" .. bag), "BuyButton")
		h.check(res, tag .. "_perk_max_label", maxLabel, "MAX", maxLabel == "MAX")
		press(p, "PerksBack")
		h.check(res, tag .. "_perks_back_closes", drawn(page), false, not drawn(page))
		h.check(res, tag .. "_perks_back_view_stays", drawn(p.View), true, drawn(p.View))
		setPerks(3, {})
	end

	local function tabsFit(res, strip, tag)
		-- every shown tab takes min(300, floor((strip width - (n - 1) x list padding) / n)) design units, n the shown
		-- count (two at least; RacerUiController tabsRow, ASCENSION_SPEC 9.1), read from the live strip and its list
		local W = strip.Size.X.Offset
		local list = strip:FindFirstChildOfClass("UIListLayout")
		local padding = list and list.Padding.Offset or 0
		local tabs = {}
		for _, t in strip:GetChildren() do
			if t:IsA("GuiButton") and t.Visible then
				table.insert(tabs, t)
			end
		end
		local bad = {}
		for i, t in tabs do
			if not inside(rectOf(t), rectOf(strip)) then
				table.insert(bad, t.Name .. " outside")
			end
			for j = i + 1, #tabs do
				if overlap(rectOf(t), rectOf(tabs[j])) then
					table.insert(bad, t.Name .. " x " .. tabs[j].Name)
				end
			end
			local caption = t:FindFirstChild("AnimeCaption")
			if caption and not caption.TextFits then
				table.insert(bad, t.Name .. " caption cut")
			end
		end
		h.check(res, "tabs_fit_" .. tag, #bad == 0 and "none" or table.concat(bad, "; "), "none", #bad == 0)
		local n = math.max(2, #tabs)
		local want = math.min(300, math.floor((W - (n - 1) * padding) / n))
		local widths = {}
		for _, t in tabs do
			if t.Size.X.Offset ~= want then
				table.insert(widths, ("%s %d"):format(t.Name, t.Size.X.Offset))
			end
		end
		h.check(
			res,
			"tab_width_" .. tag,
			#widths == 0 and want or table.concat(widths, "; "),
			want,
			W > 0 and #widths == 0
		)
		return #tabs
	end

	function scenarios.ui_ascension(res)
		run(res, function(p)
			-- 9.1 hidden below RebirthBest MAX_LEVEL at rank 0, in both strips; two tabs still fit
			setState(TOP - 1, TOP - 1, 0, 0)
			h.check(res, "tab_hidden_below_best", p.Tab.Visible, false, p.Tab.Visible == false)
			h.check(res, "stats_tab_hidden_below_best", p.StatsTab.Visible, false, p.StatsTab.Visible == false)
			local two = tabsFit(res, p.Strip, "two")
			h.check(res, "two_tabs_shown", two, 2, two == 2)
			-- shown from RebirthBest MAX_LEVEL, and after a first Ascension at any level
			setState(TOP - 1, TOP, 0, 0)
			h.check(res, "tab_shown_at_best", p.Tab.Visible, true, p.Tab.Visible == true)
			h.check(res, "stats_tab_shown_at_best", p.StatsTab.Visible, true, p.StatsTab.Visible == true)
			setState(0, 0, 1, 1)
			h.check(res, "tab_shown_ascended", p.Tab.Visible, true, p.Tab.Visible == true)
			local three = tabsFit(res, p.Strip, "three")
			h.check(res, "three_tabs_shown", three, 3, three == 3)

			-- After an Ascend (rank 1, level 0, best at the top) a rebirth gives no stat point until the level passes
			-- RebirthBest (design doc 4.52 / 4.14, RebirthConfig.NextPoints): the REBIRTH view's point tile reads +0
			setState(0, TOP, 1, 1)
			local tile = p.Face:FindFirstChild("PointRewardCaption", true)
			local zero = ("+%d Stat Points"):format(RebirthConfig.NextPoints(0, TOP))
			h.check(res, "point_tile_after_ascend", tile and tile.Text, zero, tile ~= nil and tile.Text == zero)
			setState(TOP - 1, TOP - 1, 0, 0)
			local one = RebirthConfig.NextPoints(TOP - 1, TOP - 1)
			local oneText = (one == 1 and "+%d Stat Point" or "+%d Stat Points"):format(one)
			h.check(res, "point_tile_before_best", tile and tile.Text, oneText, tile ~= nil and tile.Text == oneText)
			setState(0, 0, 1, 1)

			-- The panel opens on the REBIRTH view; the tab switches it
			h.check(res, "opens_on_rebirth_view", drawn(p.View), false, not drawn(p.View))
			press(p, "AscendTab")
			h.check(res, "ascend_view_shown", drawn(p.View), true, drawn(p.View))
			local rebirthParts = {}
			for _, name in { "Warning", "Rewards", "Requirements" } do
				local node = p.Face:FindFirstChild(name)
				if node and drawn(node) then
					table.insert(rebirthParts, name)
				end
			end
			h.check(
				res,
				"rebirth_parts_hidden",
				#rebirthParts == 0 and "none" or table.concat(rebirthParts, ","),
				"none",
				#rebirthParts == 0
			)
			h.check(res, "confirm_hidden_at_rest", drawn(p.Confirm), false, not drawn(p.Confirm))
			-- the REBIRTH tab switches back, and ASCEND again
			press(p, "RebirthTab")
			h.check(res, "rebirth_tab_returns", drawn(p.View), false, not drawn(p.View))
			local warning = p.Face:FindFirstChild("Warning")
			h.check(res, "rebirth_parts_back", warning and drawn(warning), true, warning ~= nil and drawn(warning))
			press(p, "AscendTab")
			h.check(res, "ascend_view_again", drawn(p.View), true, drawn(p.View))

			-- 9.2 states
			setState(TOP - 1, TOP, 0, 0)
			judgeTexts(res, p, TOP - 1, 0, 0, "below")
			setState(TOP, TOP, 3, 3)
			judgeTexts(res, p, TOP, 3, 3, "ready")
			judgeLayout(res, p, "desktop")
			setState(TOP, TOP, MAX, MAX)
			judgeTexts(res, p, TOP, MAX, MAX, "max")
			-- 9.7 the PERKS page (desktop)
			setState(TOP, TOP, 3, 3)
			judgePerks(res, p, "desktop")
			setState(TOP, TOP, MAX, MAX)

			-- 9.3 confirm: an inactive button opens nothing
			press(p, "Ascend")
			h.check(res, "max_press_no_confirm", drawn(p.Confirm), false, not drawn(p.Confirm))
			setState(TOP - 1, TOP, 3, 3)
			press(p, "Ascend")
			h.check(res, "below_press_no_confirm", drawn(p.Confirm), false, not drawn(p.Confirm))
			-- the active button opens the card; nothing is sent
			setState(TOP, TOP, 3, 3)
			press(p, "Ascend")
			h.check(res, "press_opens_confirm", drawn(p.Confirm), true, drawn(p.Confirm))
			local _, title = text(p.Confirm, "ConfirmTitle")
			h.check(res, "confirm_title", title, Look.ConfirmTitle(3), title == Look.ConfirmTitle(3))
			local _, resets = text(p.Confirm, "ConfirmResets")
			h.check(res, "confirm_lists_resets", resets, Look.Resets, resets == Look.Resets)
			local _, stays = text(p.Confirm, "ConfirmStays")
			h.check(res, "confirm_lists_stays", stays, Look.Stays, stays == Look.Stays)
			judgeRestart(res, p, "desktop")
			judgeLayout(res, p, "desktop_confirm")
			task.wait(0.3)
			local log = spyCalls()
			h.check(res, "nothing_sent_before_confirm", log and #log, 0, log ~= nil and #log == 0)
			press(p, "Cancel")
			h.check(res, "cancel_closes", drawn(p.Confirm), false, not drawn(p.Confirm))
			task.wait(0.3)
			log = spyCalls()
			h.check(res, "cancel_sends_nothing", log and #log, 0, log ~= nil and #log == 0)
			-- confirm sends one Ascend with no argument; the reply shows on the status line
			press(p, "Ascend")
			press(p, "Confirm")
			h.check(res, "confirm_closes", drawn(p.Confirm), false, not drawn(p.Confirm))
			log = waitCalls(1)
			h.check(res, "confirm_sends_one", log and #log, 1, log ~= nil and #log == 1)
			h.check(res, "confirm_no_argument", log and log[1], 0, log ~= nil and log[1] == 0)
			task.wait(0.3)
			local _, status = text(p.View, "StatusLine")
			h.check(res, "reply_shown", status, "Please wait", status == "Please wait")

			-- closing the panel closes the card and the next open is the REBIRTH view
			press(p, "Ascend")
			local restore = h.setPanels({})
			local back = h.setPanels({ "RacerRebirth/Panel" })
			h.check(res, "reopen_on_rebirth_view", drawn(p.View), false, not drawn(p.View))
			h.check(res, "reopen_confirm_closed", drawn(p.Confirm), false, not drawn(p.Confirm))
			back()
			restore()
			-- the Stats strip's ASCEND opens the Rebirth panel on the ASCEND view
			local stats = h.setPanels({ "RacerStats/Panel" })
			press(p, "StatsAscendTab")
			task.wait(0.3)
			h.check(res, "stats_tab_opens_view", drawn(p.View), true, drawn(p.View))
			h.check(res, "stats_closed", p.StatsPanel.Visible, false, p.StatsPanel.Visible == false)
			stats()

			-- 9.5 the profile row
			local settings = gui("RacerSettings")
			local row = settings and settings:FindFirstChild("Ascension", true)
			local value = row and row:FindFirstChild("Value")
			h.check(res, "profile_row_found", value ~= nil, true, value ~= nil)
			for _, rank in { 0, 3 } do
				setState(TOP, TOP, rank, rank)
				local shown = value and value.Text or "missing"
				h.check(res, "profile_rank_" .. rank, shown, Look.ProfileText(rank), shown == Look.ProfileText(rank))
			end

			-- 9.5 the rank glow on this player's shown runners
			local mine = {}
			for _, copy in CollectionService:GetTagged("VisibleRunner") do
				if copy:GetAttribute("Owner") == player.UserId and copy.Parent then
					table.insert(mine, copy)
				end
			end
			h.check(res, "own_runner_shown", #mine, ">= 1", #mine >= 1)
			local function auras(rank)
				setState(TOP, TOP, rank, rank)
				task.wait(0.2)
				local good, total = 0, 0
				for _, copy in mine do
					local aura = copy:FindFirstChild("AscensionGlow", true)
					total += aura and 1 or 0
					local light = aura and aura:FindFirstChildWhichIsA("PointLight", true)
					if light and Look.Colour(rank) and light.Color == Look.Colour(rank) then
						good += 1
					end
				end
				return good, total
			end
			for _, rank in { 2, 7 } do
				local good = auras(rank)
				h.check(res, "glow_colour_rank_" .. rank, good, #mine, #mine > 0 and good == #mine)
			end
			local _, left = auras(0)
			h.check(res, "glow_gone_at_rank_0", left, 0, left == 0)
		end)
	end

	function scenarios.ui_ascension_phone(res)
		local camera = workspace.CurrentCamera
		local height = camera and camera.ViewportSize.Y or 0
		-- judged only at a phone-height game view (ui-tester resizes the real view); elsewhere it fails as a missing
		-- state, as the Prepare.PhoneOnly clicks do (state_missing phone_viewport)
		h.check(res, "state_missing_phone_viewport", height, "<= " .. PHONE_MAX, height > 0 and height <= PHONE_MAX)
		if height > PHONE_MAX then
			return
		end
		run(res, function(p)
			setState(TOP, TOP, 3, 3)
			local three = tabsFit(res, p.Strip, "phone_three")
			h.check(res, "phone_three_tabs", three, 3, three == 3)
			press(p, "AscendTab")
			h.check(res, "phone_view_shown", drawn(p.View), true, drawn(p.View))
			judgeTexts(res, p, TOP, 3, 3, "phone")
			judgeLayout(res, p, "phone")
			-- two columns: the rank plate on the left, the resets and the button on the right
			local plate, resets = p.View:FindFirstChild("RankPlate"), p.View:FindFirstChild("ResetsLine")
			local columns = plate and resets and rectOf(plate).x1 <= rectOf(resets).x0 + 0.5
			h.check(res, "phone_two_columns", columns == true, true, columns == true)
			local buttonRight = rectOf(p.Button).x0 >= (plate and rectOf(plate).x1 or math.huge) - 0.5
			h.check(res, "phone_button_right_column", buttonRight, true, buttonRight)
			-- ASCENSION_SPEC 9.6: STAYS on the confirm card only
			local staysLine = p.View:FindFirstChild("StaysLine")
			h.check(
				res,
				"phone_stays_on_confirm_only",
				staysLine and drawn(staysLine),
				false,
				not (staysLine and drawn(staysLine))
			)
			press(p, "Ascend")
			h.check(res, "phone_confirm_opens", drawn(p.Confirm), true, drawn(p.Confirm))
			local confirmStays = p.Confirm:FindFirstChild("ConfirmStays")
			local listed = confirmStays ~= nil and drawn(confirmStays) and confirmStays.Text == Look.Stays
			h.check(res, "phone_confirm_lists_stays", listed, true, listed)
			judgeRestart(res, p, "phone")
			judgeLayout(res, p, "phone_confirm")
			local yes, no = p.Confirm:FindFirstChild("ConfirmButton"), p.Confirm:FindFirstChild("CancelButton")
			local side = yes and no and math.abs(rectOf(yes).y0 - rectOf(no).y0) < 1
			h.check(res, "phone_confirm_buttons_side_by_side", side == true, true, side == true)
			press(p, "Cancel")
			-- below the level the longer status still fits
			setState(TOP - 1, TOP, 0, 0)
			judgeTexts(res, p, TOP - 1, 0, 0, "phone_below")
			judgeLayout(res, p, "phone_below")
			-- 9.7 the PERKS page (phone): nothing scrolls, four cards, 13 px
			setState(TOP, TOP, 3, 3)
			judgePerks(res, p, "phone")
		end)
	end

	-- After the real presses (UiSpec.Clicks ascend_*): the view, the card, nothing sent.
	local after = {}
	function after.ascend_view_shown(res)
		local p = parts()
		task.wait(0.2)
		local shown = p.View ~= nil and drawn(p.View)
		h.check(res, "ascend_tab_press_shows_view", shown, true, shown)
	end
	function after.ascend_confirm_shown(res)
		local p = parts()
		task.wait(0.2)
		local shown = p.Confirm ~= nil and drawn(p.Confirm)
		h.check(res, "ascend_press_opens_confirm", shown, true, shown)
		local log = spyCalls()
		h.check(res, "ascend_press_sends_nothing", log and #log, 0, log ~= nil and #log == 0)
	end
	function after.ascend_confirm_closed(res)
		local p = parts()
		task.wait(0.2)
		local hidden = p.Confirm ~= nil and not drawn(p.Confirm)
		h.check(res, "cancel_press_closes_confirm", hidden, true, hidden)
		local log = spyCalls()
		h.check(res, "cancel_press_sends_nothing", log and #log, 0, log ~= nil and #log == 0)
	end

	return { Scenarios = scenarios, After = after }
end

return Module
