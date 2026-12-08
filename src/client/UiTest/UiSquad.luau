--!nonstrict
-- Squad Bonus on screen (design doc 4.50, docs/SQUAD_BONUS_SPEC.md section 4). Runs in either place; the current
-- viewport only (phones: run it again under the Device Simulator).
-- ui_squad_chip: Client/SquadChip's SquadChip/Chip is hidden at SquadFriends 0, and at 2 shows "SQUAD +20%" in the old
--   HUD's dark round pill (design doc 4.46 "HUD look"), centred over RacerHud/Turbo without touching it, on screen and
--   clear of the Speed / Money / Gems read-outs and the Auto / Upgrade pair; its Icon is an ImageLabel. The toast reads
--   "A FRIEND JOINED! SQUAD +20%". At 5 (a value the server never sends: it caps at 3) the chip still reads +30%.
--   The roll Details luck line names "Squad Bonus: +20%". SquadFriends is set here locally (display only) and put back.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UiTheme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiTheme"))

local PILL = Color3.fromRGB(18, 18, 21) -- Client/HudChrome PILL_COLOR, at BackgroundTransparency 0.12

local Module = {}

local function rect(gui)
	return gui.AbsolutePosition, gui.AbsolutePosition + gui.AbsoluteSize
end
local function apart(a, b)
	local a0, a1 = rect(a)
	local b0, b1 = rect(b)
	return a1.X <= b0.X or b1.X <= a0.X or a1.Y <= b0.Y or b1.Y <= a0.Y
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
			h.check(res, "text_20", label and label.Text, "SQUAD +20%", label and label.Text == "SQUAD +20%")
			h.check(res, "text_fits", label and label.TextFits, true, label and label.TextFits == true)
			h.check(res, "font_fredoka", label and label.Font.Name, "FredokaOne", label and label.Font == UiTheme.Font)
			h.check(res, "icon_imagelabel", icon and icon.ClassName, "ImageLabel", icon and icon:IsA("ImageLabel"))
			h.check(res, "pill_color", chip.BackgroundColor3, PILL, chip.BackgroundColor3 == PILL)
			local corner = chip:FindFirstChildOfClass("UICorner")
			local round = corner and corner.CornerRadius.Scale == 1
			h.check(res, "pill_round", round, true, round)
			h.check(res, "on_screen", inside(chip, gui.AbsoluteSize), true, inside(chip, gui.AbsoluteSize))
			h.check(res, "clear_of_turbo", apart(chip, turbo), true, apart(chip, turbo))
			local above = chip.AbsolutePosition.Y + chip.AbsoluteSize.Y <= turbo.AbsolutePosition.Y
			h.check(res, "above_turbo", above, true, above)
			local mid = math.abs(
				(chip.AbsolutePosition.X + chip.AbsoluteSize.X / 2)
					- (turbo.AbsolutePosition.X + turbo.AbsoluteSize.X / 2)
			)
			h.check(res, "centred_on_turbo", mid, 1, mid <= 1)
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
			h.check(res, "text_capped_30", label and label.Text, "SQUAD +30%", label and label.Text == "SQUAD +30%")
		end)
		player:SetAttribute("SquadFriends", before)
		h.check(res, "no_error", ok and "none" or tostring(err), "none", ok)
	end

	return { Scenarios = scenarios }
end

return Module
