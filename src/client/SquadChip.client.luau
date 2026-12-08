--!nonstrict
-- Squad Bonus on the HUD (design doc 4.50, docs/SQUAD_BONUS_SPEC.md section 4), display only: the server keeps the
-- friend count on the player (SquadFriends, Server/SquadService) and GachaConfig.SquadLuck gives the percent.
-- * Chip: "SQUAD +N%" in the old HUD's dark round pill (design doc 4.46 "HUD look", the look of HudChrome's pills and
--   WorldHud's label), centred 6 px over the Turbo bar in the hidden LEVEL bar's slot, scaled with the Turbo bar,
--   hidden while N is 0. It is its own ScreenGui: no RacerHud or HudChrome element moves or resizes.
-- * Toast: through TeamToast's Message attribute when the count goes up or down.
-- Position, art and toast text are proposed (design doc 4.50).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Shared")
local GachaConfig = require(shared:WaitForChild("GachaConfig"))
local UiTheme = require(shared:WaitForChild("UiTheme"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GAP = 6 -- px over the Turbo bar at full size (proposed)
local HEIGHT = 22 -- px at full size (proposed)
local TURBO_HEIGHT = 32 -- the Turbo bar's full-size height (RacerHud), so the chip scales with it
local PAD = 10 -- px of pill either side of the content (proposed)
-- Design doc 4.46 "HUD look": HudChrome's pill (PILL_COLOR, PILL_TRANSPARENCY), as WorldHud copies it.
local PILL_COLOR = Color3.fromRGB(18, 18, 21)
local PILL_TRANSPARENCY = 0.12

local root = Instance.new("ScreenGui")
root.Name = "SquadChip"
root.ResetOnSpawn = false
root.IgnoreGuiInset = true -- the same frame as RacerHud, whose Turbo bar it follows
root.DisplayOrder = 1

local chip = Instance.new("Frame")
chip.Name = "Chip"
chip.AnchorPoint = Vector2.new(0.5, 1)
chip.BackgroundColor3 = PILL_COLOR
chip.BackgroundTransparency = PILL_TRANSPARENCY
chip.BorderSizePixel = 0
chip.Visible = false
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(1, 0)
corner.Parent = chip -- no border: the old pills have none, only their text is outlined

-- TODO(art): the Squad icon waits for the owner's approval on the badge-art branch (agent 3 is drawing it); until
-- then the slot is empty.
local icon = Instance.new("ImageLabel")
icon.Name = "Icon"
icon.Image = ""
icon.BackgroundTransparency = 1
icon.AnchorPoint = Vector2.new(0, 0.5)
icon.ScaleType = Enum.ScaleType.Fit
icon.Parent = chip

local label = Instance.new("TextLabel")
label.Name = "Label"
label.BackgroundTransparency = 1
label.AnchorPoint = Vector2.new(0, 0.5)
label.Font = UiTheme.Font
label.TextColor3 = UiTheme.Palette.White
label.TextXAlignment = Enum.TextXAlignment.Left
label.Text = ""
UiTheme.Stroke(label, 1.5, UiTheme.Outline)
label.Parent = chip

chip.Parent = root
root.Parent = playerGui

local function friends()
	local n = player:GetAttribute("SquadFriends")
	return type(n) == "number" and n == n and math.max(0, math.floor(n)) or 0
end

local function percent(n)
	return math.floor(GachaConfig.SquadLuck(n) * 100 + 0.5)
end

local hud = playerGui:WaitForChild("RacerHud")
local turbo = hud:WaitForChild("Turbo") -- the bar's wrapper frame (its Face is refs.Turbo)

local function place()
	local n = friends()
	local size = turbo.AbsoluteSize
	chip.Visible = n > 0 and hud.Enabled and turbo.Visible and size.Y > 0
	if not chip.Visible then
		return
	end
	local scale = size.Y / TURBO_HEIGHT
	local h = math.max(1, math.floor(HEIGHT * scale + 0.5))
	label.Text = "SQUAD +" .. percent(n) .. "%"
	label.TextSize = math.max(8, math.floor((HEIGHT - 6) * scale + 0.5))
	local textW = label.TextBounds.X
	local pad = math.floor(PAD * scale + 0.5)
	local iconW = h - 6 * scale
	icon.Size = UDim2.fromOffset(iconW, iconW)
	icon.Position = UDim2.new(0, pad, 0.5, 0)
	label.Position = UDim2.new(0, pad + iconW + 4 * scale, 0.5, 0)
	label.Size = UDim2.fromOffset(textW + 2, h)
	chip.Size = UDim2.fromOffset(pad * 2 + iconW + 4 * scale + textW, h)
	-- AbsolutePosition is in inset space; this gui ignores the inset like RacerHud, so measure from its origin.
	local origin = hud.AbsolutePosition
	local at = turbo.AbsolutePosition - origin
	chip.Position = UDim2.fromOffset(at.X + size.X / 2, at.Y - math.floor(GAP * scale + 0.5))
end

for _, gui in { turbo, hud } do
	gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
end
hud:GetPropertyChangedSignal("Enabled"):Connect(place)
turbo:GetPropertyChangedSignal("Visible"):Connect(place)
label:GetPropertyChangedSignal("TextBounds"):Connect(place)

-- Toast (text proposed): up "A FRIEND JOINED!", down "A FRIEND LEFT." or "SQUAD BONUS OFF"; the first count after
-- joining only when above 0. A capped count that does not move shows nothing.
local toastGui = playerGui:WaitForChild("TeamToast")
local shown = nil
local function changed()
	if player:GetAttribute("SquadFriends") == nil then
		place() -- the server has not finished the first count yet
		return
	end
	local n = friends()
	local wasVisible = chip.Visible
	place()
	if chip.Visible and not wasVisible then
		UiMotion.Pop(chip)
	end
	if n == shown then
		return
	end
	local text
	if shown == nil then
		text = n > 0 and ("SQUAD +" .. percent(n) .. "%: FRIENDS HERE") or nil
	elseif n > shown then
		text = "A FRIEND JOINED! SQUAD +" .. percent(n) .. "%"
	elseif n > 0 then
		text = "A FRIEND LEFT. SQUAD +" .. percent(n) .. "%"
	else
		text = "SQUAD BONUS OFF"
	end
	shown = n
	if text then
		toastGui:SetAttribute("Message", text)
	end
end
player:GetAttributeChangedSignal("SquadFriends"):Connect(changed)
changed()
