--!nonstrict
-- Squad Bonus on screen (design doc 4.50, docs/SQUAD_BONUS_SPEC.md section 4). Runs in either place; the current
-- viewport only (phones: run it again under the Device Simulator).
-- ui_squad_chip: Client/SquadChip's SquadChip/Chip is hidden at SquadFriends 0, and at 2 shows "SQUAD" (white) then
--   "+20%" (UiTheme.Palette.Gold, the approved art of 2026-12-08), both outlined, in the old HUD's dark round pill
--   (design doc 4.46 "HUD look", in the "Neon dojo trim" lacquer of 2026-12-08); its Icon (an ImageLabel) shows HudIcons.Squad, hidden with no gap while that id is
--   empty. The chip is near RacerHud/Turbo (within NEAR px) without touching it, on screen and clear of the Speed /
--   Money / Gems read-outs, the Auto / Upgrade pair, TeamHud's team row (portraits with their glow, arcs and seconds,
--   bonus badge, marker, card: every visible descendant), every
--   visible touch button (TouchGui, ContextActionGui) and the weather / potion strip. The toast reads
--   "A FRIEND JOINED! SQUAD +20%". At 5 (a value the server never sends: it caps at 3) the chip still reads +30%.
--   The roll Details luck line names "Squad Bonus: +20%". SquadFriends is set here locally (display only) and put back.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UiTheme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiTheme"))

local PILL = UiTheme.Trim.Lacquer -- 4.46 "Neon dojo trim" (owner 2026-12-08): the pills' lacquer
local WHITE = UiTheme.Palette.White
local GOLD = UiTheme.Palette.Gold -- the HUD gold of the approved chip art (owner 2026-12-08)
local Icons = require(script.Parent.Parent:WaitForChild("RollToast"):WaitForChild("Ui"):WaitForChild("HudIcons"))

local NEAR = 140 -- px: the chip stays this close to the Turbo bar (proposed)

local Module = {}

local function rect(gui)
	return gui.AbsolutePosition, gui.AbsolutePosition + gui.AbsoluteSize
end
local function apart(a, b)
	local a0, a1 = rect(a)
	local b0, b1 = rect(b)
	return a1.X <= b0.X or b1.X <= a0.X or a1.Y <= b0.Y or b1.Y <= a0.Y
end
-- Drawn: visible up the whole chain and its ScreenGui enabled.
local function shown(gui)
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
local function inside(gui, screen)
	local root = gui:FindFirstAncestorWhichIsA("LayerCollector")
	local origin = root and root.AbsolutePosition or Vector2.zero
	local p0, p1 = rect(gui)
	p0, p1 = p0 - origin, p1 - origin
	return p0.X >= 0 and p0.Y >= 0 and p1.X <= screen.X + 0.5 and p1.Y <= screen.Y + 0.5
end

function Module.Build(h)
	local scenarios = {}
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	function scenarios.ui_squad_chip(res)
		local before = player:GetAttribute("SquadFriends")
		local ok, err = pcall(function()
			local gui = playerGui:WaitForChild("SquadChip", 10)
			local chip = gui and gui:FindFirstChild("Chip")
			local hud = playerGui:FindFirstChild("RacerHud")
			local turbo = hud and hud:FindFirstChild("Turbo")
			h.check(res, "chip_exists", chip ~= nil, true, chip ~= nil)
			h.check(res, "turbo_exists", turbo ~= nil, true, turbo ~= nil)
			if not (chip and turbo) then
				return
			end
			player:SetAttribute("SquadFriends", 0)
			task.wait(0.1)
			h.check(res, "hidden_at_0", chip.Visible, false, chip.Visible == false)

			player:SetAttribute("SquadFriends", 2)
			task.wait(0.2)
			local label, icon = chip:FindFirstChild("Label"), chip:FindFirstChild("Icon")
			h.check(res, "shown_at_2", chip.Visible, true, chip.Visible == true)
			local pct = chip:FindFirstChild("Percent")
			-- Owner 2026-12-08 approved art: "SQUAD" white, "+N%" in the HUD gold, two outlined labels
			h.check(res, "text_squad", label and label.Text, "SQUAD", label and label.Text == "SQUAD")
			h.check(res, "text_squad_white", label and label.TextColor3, WHITE, label and label.TextColor3 == WHITE)
			h.check(res, "percent_exists", pct ~= nil, true, pct ~= nil)
			h.check(res, "percent_20", pct and pct.Text, "+20%", pct and pct.Text == "+20%")
			h.check(res, "percent_gold", pct and pct.TextColor3, GOLD, pct and pct.TextColor3 == GOLD)
			for _, t in { label, pct } do
				if t then
					local stroke = t:FindFirstChildOfClass("UIStroke")
					local outlined = stroke ~= nil and stroke.Color == UiTheme.Outline
					h.check(res, t.Name .. "_outlined", outlined, true, outlined)
					h.check(res, t.Name .. "_fits", t.TextFits, true, t.TextFits == true)
					h.check(res, t.Name .. "_font_fredoka", t.Font.Name, "FredokaOne", t.Font == UiTheme.Font)
					h.check(res, t.Name .. "_in_chip", apart(t, chip) == false, true, not apart(t, chip))
				end
			end
			if label and pct then
				local after = pct.AbsolutePosition.X >= label.AbsolutePosition.X + label.AbsoluteSize.X - 0.5
				h.check(res, "percent_after_squad", after, true, after)
			end
			h.check(res, "icon_imagelabel", icon and icon.ClassName, "ImageLabel", icon and icon:IsA("ImageLabel"))
			-- The icon id is one constant (HudIcons.Squad); empty until the owner uploads assets/ui/squad/squad_icon_128.png
			local iconId = Icons.Squad and Icons.Squad.Image
			h.check(res, "icon_constant", type(iconId), "string", type(iconId) == "string")
			h.check(res, "icon_uses_constant", icon and icon.Image, iconId, icon and icon.Image == iconId)
			if icon and iconId == "" then
				h.check(res, "empty_icon_hidden", icon.Visible, false, icon.Visible == false)
				-- no blank gap: SQUAD starts where the icon would have
				local gap = label and (label.AbsolutePosition.X - chip.AbsolutePosition.X)
				local plain = label and gap <= label.AbsoluteSize.Y
				h.check(res, "no_gap_without_icon", gap, "<= text height", plain)
			elseif icon then
				h.check(res, "icon_shown", icon.Visible, true, icon.Visible == true)
				local leftOf = label and icon.AbsolutePosition.X + icon.AbsoluteSize.X <= label.AbsolutePosition.X + 0.5
				h.check(res, "icon_left_of_text", leftOf, true, leftOf)
			end
			h.check(res, "pill_color", chip.BackgroundColor3, PILL, chip.BackgroundColor3 == PILL)
			local corner = chip:FindFirstChildOfClass("UICorner")
			local round = corner and corner.CornerRadius.Scale == 1
			h.check(res, "pill_round", round, true, round)
			h.check(res, "on_screen", inside(chip, gui.AbsoluteSize), true, inside(chip, gui.AbsoluteSize))
			h.check(res, "clear_of_turbo", apart(chip, turbo), true, apart(chip, turbo))
			-- Near the Turbo bar (design doc 4.50): at most NEAR px between the two rects (lead's phone check 2026-12-08
			-- moved it off the team row, so "centred over the bar" is gone; the spot is proposed, SQUAD_BONUS_SPEC 4)
			local c0, c1 = rect(chip)
			local t0, t1 = rect(turbo)
			local dx = math.max(0, t0.X - c1.X, c0.X - t1.X)
			local dy = math.max(0, t0.Y - c1.Y, c0.Y - t1.Y)
			local gap = math.max(dx, dy)
			h.check(res, "near_turbo", gap, NEAR, gap <= NEAR)
			-- Clear of the team row (TeamHud: the three portraits, the bonus badge, the marker, the info card)
			local level = hud:FindFirstChild("Level")
			local row = level and level:FindFirstChild("Team")
			local overlay = level and level:FindFirstChild("TeamOverlay")
			h.check(res, "team_row_exists", row ~= nil, true, row ~= nil)
			-- Each child with every visible descendant (a circle's Glow reaches 7 px past it, the stamina seconds sit 12 px
			-- left and 6 px below, the arc segments): one check per child, naming the first piece the chip touches.
			local function touching(o)
				local parts = o:GetDescendants()
				table.insert(parts, 1, o)
				for _, part in parts do
					if
						part:IsA("GuiObject")
						and shown(part)
						and part.AbsoluteSize.X > 0
						and part.AbsoluteSize.Y > 0
					then
						if not apart(chip, part) then
							return part:GetFullName()
						end
					end
				end
				return nil
			end
			for _, holder in { row, overlay } do
				for _, o in holder and holder:GetChildren() or {} do
					if o:IsA("GuiObject") and shown(o) then
						local hit = touching(o)
						h.check(res, "clear_of_team_" .. o.Name, hit or "none", "none", hit == nil)
					end
				end
			end
			-- Clear of every visible touch button (Roblox's TouchGui controls and ContextActionService buttons)
			for _, guiName in { "TouchGui", "ContextActionGui" } do
				local g = playerGui:FindFirstChild(guiName)
				for _, o in g and g:GetDescendants() or {} do
					if o:IsA("GuiButton") and shown(o) then
						h.check(res, "clear_of_touch_" .. o.Name, apart(chip, o), true, apart(chip, o))
					end
				end
			end
			-- Clear of the bottom-right status strip (weather icon, potion bottles)
			local progression = playerGui:FindFirstChild("RacerProgression")
			for _, name in { "WeatherIcon", "PotionStatus" } do
				local o = progression and progression:FindFirstChild(name)
				if o and o:IsA("GuiObject") and shown(o) and o.AbsoluteSize.X > 0 then
					h.check(res, "clear_of_" .. name, apart(chip, o), true, apart(chip, o))
				end
			end
			for _, name in { "Speed", "Money", "Gems" } do
				local o = hud:FindFirstChild(name)
				if o and o:IsA("GuiObject") and o.Visible then
					h.check(res, "clear_of_" .. name, apart(chip, o), true, apart(chip, o))
				end
			end
			local chrome = playerGui:FindFirstChild("HudChrome")
			for _, name in { "AutoSlot", "UpgradeSlot" } do
				local o = chrome and chrome:FindFirstChild(name, true)
				if o and o:IsA("GuiObject") and o.Visible then
					h.check(res, "clear_of_" .. name, apart(chip, o), true, apart(chip, o))
				end
			end
			local toast = playerGui:FindFirstChild("TeamToast") and playerGui.TeamToast:FindFirstChild("Toast")
			local toastText = toast and toast.Text
			local want = "A FRIEND JOINED! SQUAD +20%"
			h.check(res, "toast_joined", toastText, want, toastText == want)

			-- Details names the bonus
			local RollOptions = require(script.Parent.Parent:WaitForChild("RollOptions"))
			RollOptions.OpenDetails()
			task.wait(0.3)
			local details = playerGui:FindFirstChild("RollOptions") and playerGui.RollOptions:FindFirstChild("Details")
			local line = details and details:FindFirstChild("Luck")
			local named = line and string.find(line.Text, "Squad Bonus: +20%", 1, true) ~= nil
			h.check(res, "details_names_bonus", line and line.Text, "Squad Bonus: +20%", named)
			h.check(res, "details_line_fits", line and line.TextFits, true, line and line.TextFits == true)
			if details then
				RollOptions.Shut(details)
			end

			player:SetAttribute("SquadFriends", 5)
			task.wait(0.2)
			local capped = chip:FindFirstChild("Percent")
			h.check(res, "text_capped_30", capped and capped.Text, "+30%", capped and capped.Text == "+30%")
		end)
		player:SetAttribute("SquadFriends", before)
		h.check(res, "no_error", ok and "none" or tostring(err), "none", ok)
	end

	return { Scenarios = scenarios }
end

return Module
