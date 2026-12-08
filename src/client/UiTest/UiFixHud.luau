--!nonstrict
-- UI fix pass (owner 2026-12-08, "start the fix pass too"): bugs against rules already written. The current viewport
-- only (phones: run again under the Device Simulator; the text floor bites on phones, where AnimeSkin scales tokens).
-- ui_fix_text_floor (design doc 4.42 "Nothing under 13 px"): with each of RacerRebirth, RacerStats and RacerSettings
--   open (Settings' PLAYER PROFILE cards judged too), every drawn text reads at 13 px or more on screen: TextSize, or for a scaled
--   text its UITextSizeConstraint.MinTextSize (a scaled text with none may shrink to anything), times every UIScale above
--   it.
-- ui_fix_rebirth_clip: with RacerRebirth open, every drawn text fits its box and its glyphs (TextBounds placed by its
--   alignment) lie inside every clipping ancestor; the WARNING title's first letter starts clear of its plate's tint
--   bar (AnimePlate), which is drawn in the title's own vermilion.
-- ui_fix_quest_in_progress (design doc 4.42 / 4.46: quests are "ready, in progress and claimed"): a quest with some but
--   not all progress shows "IN PROGRESS" on its button, never "LOCKED". QuestDailyProgress / QuestDailyClaimed are set
--   locally (display only; the server decides) and put back.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local FLOOR = 13 -- px on screen (design doc 4.42)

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
		return (limit and limit.MinTextSize or 1) * scale
	end
	return t.TextSize * scale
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

	return { Scenarios = scenarios }
end

return Module
