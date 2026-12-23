--!nonstrict
-- Squad Bonus on the HUD (design doc 4.50, docs/SQUAD_BONUS_SPEC.md section 4), display only: the server keeps the
-- friend count on the player (SquadFriends, Server/SquadService) and GachaConfig.SquadLuck gives the percent.
-- * Chip: "SQUAD" (white) "+N%" (UiTheme.Palette.Gold) after the HudIcons.Squad icon (art approved 2026-12-08), in the
--   old HUD's round pill in the Neon dojo trim (design doc 4.46 "HUD look" and "Neon dojo trim": lacquer, gold rim,
--   glow; Client/NeonTrim, the look of HudChrome's pills and WorldHud's label), scaled with the Turbo bar, hidden while N is 0. Spot (proposed, SQUAD_BONUS_SPEC 4): level with
--   the Turbo bar on its right, past anything there; else on its left; else above the team row, centred; always within
--   NEAR px of the bar and clear of the team row (TeamHud sits in the retired Level bar's place over the bar), the
--   read-outs, the Auto / Upgrade pair, the weather / potion strip and every touch button. It is its own ScreenGui: no
--   other element moves or resizes.
-- * Toast: through TeamToast's Message attribute when the count goes up or down.
-- Position and toast text are proposed; the art is approved (design doc 4.50, owner 2026-12-08).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local shared = ReplicatedStorage:WaitForChild("Shared")
local GachaConfig = require(shared:WaitForChild("GachaConfig"))
local UiTheme = require(shared:WaitForChild("UiTheme"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))
local UiFeedback = require(script.Parent:WaitForChild("UiFeedback"))
local HudIcons = require(script.Parent:WaitForChild("RollToast"):WaitForChild("Ui"):WaitForChild("HudIcons"))
local NeonTrim = require(script.Parent:WaitForChild("NeonTrim"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GAP = 8 -- px between the chip and the Turbo bar or anything it steps past, at full size (proposed)
local NEAR = 140 -- px: the farthest the chip may sit from the Turbo bar (proposed)
local RECHECK = 0.2 -- s between spot checks: the team row's active circle grows, bobs and shrinks
local HEIGHT = 22 -- px at full size (proposed)
local TURBO_HEIGHT = 32 -- the Turbo bar's full-size height (RacerHud), so the chip scales with it
local PAD = 10 -- px of pill either side of the content (proposed)

local root = Instance.new("ScreenGui")
root.Name = "SquadChip"
root.ResetOnSpawn = false
root.IgnoreGuiInset = true -- the same frame as RacerHud, whose Turbo bar it follows
root.DisplayOrder = 1

local chip = Instance.new("Frame")
chip.Name = "Chip"
chip.AnchorPoint = Vector2.new(0, 0)
chip.BorderSizePixel = 0
chip.Visible = false
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(1, 0)
corner.Parent = chip
NeonTrim.Lacquer(chip) -- HudChrome's pills' lacquer and gold rim (design doc 4.46 "Neon dojo trim")
NeonTrim.Rim(chip)

-- The approved icon (owner 2026-12-08), one constant: HudIcons.Squad. While its id is empty the icon is hidden and the
-- text starts where it would have been, so no blank gap shows.
local icon = Instance.new("ImageLabel")
icon.Name = "Icon"
icon.Image = HudIcons.Squad.Image
icon.Visible = icon.Image ~= ""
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

-- "+N%" in the HUD gold (the approved chip art, owner 2026-12-08), its own outlined label right after "SQUAD".
local percentLabel = label:Clone()
percentLabel.Name = "Percent"
percentLabel.TextColor3 = UiTheme.Palette.Gold
percentLabel.Parent = chip

chip.Parent = root
root.Parent = playerGui
NeonTrim.Glow(chip)

local function friends()
	local n = player:GetAttribute("SquadFriends")
	return type(n) == "number" and n == n and math.max(0, math.floor(n)) or 0
end

local function percent(n)
	return math.floor(GachaConfig.SquadLuck(n) * 100 + 0.5)
end

local hud = playerGui:WaitForChild("RacerHud")
local turbo = hud:WaitForChild("Turbo") -- the bar's wrapper frame (its Face is refs.Turbo)

-- Drawn: visible up the whole chain, its ScreenGui enabled, with some size.
local function drawn(gui)
	local o = gui
	while o and o:IsA("GuiObject") do
		if not o.Visible then
			return false
		end
		o = o.Parent
	end
	local layer = gui:FindFirstAncestorWhichIsA("LayerCollector")
	return (layer == nil or layer.Enabled) and gui.AbsoluteSize.X > 0 and gui.AbsoluteSize.Y > 0
end

-- Screen rects { x0, y0, x1, y1 } (AbsolutePosition space) the chip must not touch.
local function blockers()
	local out = {}
	local function add(o)
		if o and o:IsA("GuiObject") and drawn(o) then
			local p, z = o.AbsolutePosition, o.AbsoluteSize
			table.insert(out, { p.X, p.Y, p.X + z.X, p.Y + z.Y })
		end
	end
	local function addAll(holder, buttonsOnly)
		for _, o in holder and holder:GetDescendants() or {} do
			if not buttonsOnly or o:IsA("GuiButton") then
				add(o)
			end
		end
	end
	for _, name in { "Turbo", "Speed", "Money", "Gems" } do
		add(hud:FindFirstChild(name))
	end
	local level = hud:FindFirstChild("Level")
	if level then
		-- TeamHud: portraits, glow, arcs, seconds, bonus badge, marker, info card
		addAll(level:FindFirstChild("Team"))
		addAll(level:FindFirstChild("TeamOverlay"))
	end
	local chrome = playerGui:FindFirstChild("HudChrome")
	for _, name in { "AutoSlot", "UpgradeSlot" } do
		add(chrome and chrome:FindFirstChild(name, true))
	end
	local progression = playerGui:FindFirstChild("RacerProgression")
	for _, name in { "WeatherIcon", "PotionStatus" } do
		add(progression and progression:FindFirstChild(name))
	end
	-- Roblox's mobile controls and any ContextActionService touch button
	addAll(playerGui:FindFirstChild("TouchGui"), true)
	addAll(playerGui:FindFirstChild("ContextActionGui"), true)
	return out
end

local function hits(r, list)
	for _, b in list do
		if r[1] < b[3] and r[3] > b[1] and r[2] < b[4] and r[4] > b[2] then
			return b
		end
	end
	return nil
end

-- Steps a w x h rect from (x, y) in direction (dx, dy) past each blocker it touches; nil once it leaves the screen or
-- goes farther than NEAR from the Turbo bar.
local function search(list, x, y, w, h, dx, dy, gap, screen0, screen1, t)
	for _ = 1, 24 do
		local r = { x, y, x + w, y + h }
		if r[1] < screen0.X or r[2] < screen0.Y or r[3] > screen1.X or r[4] > screen1.Y then
			return nil
		end
		local far = math.max(0, t[1] - r[3], r[1] - t[3], t[2] - r[4], r[2] - t[4])
		if far > NEAR then
			return nil
		end
		local b = hits(r, list)
		if not b then
			return r
		end
		if dx == 0 and dy == 0 then
			return nil -- a check only: the spot is no longer clear
		elseif dx > 0 then
			x = b[3] + gap
		elseif dx < 0 then
			x = b[1] - gap - w
		else
			y = b[2] - gap - h
		end
	end
	return nil
end

local current = nil -- the chip's last spot { x0, y0, x1, y1 } (AbsolutePosition space)
local function spot(scale)
	local w, h = chip.Size.X.Offset, chip.Size.Y.Offset
	local gap = math.floor(GAP * scale + 0.5)
	local p, z = turbo.AbsolutePosition, turbo.AbsoluteSize
	local t = { p.X, p.Y, p.X + z.X, p.Y + z.Y }
	local screen0 = root.AbsolutePosition
	local screen1 = screen0 + root.AbsoluteSize
	local list = blockers()
	-- keep a spot that is still clear and still the same size: no jumping while nothing is in the way
	local keep = current
		and current[3] - current[1] == w
		and current[4] - current[2] == h
		and search(list, current[1], current[2], w, h, 0, 0, gap, screen0, screen1, t)
	local midY = (t[2] + t[4]) / 2 - h / 2
	local r = keep
		or search(list, t[3] + gap, midY, w, h, 1, 0, gap, screen0, screen1, t)
		or search(list, t[1] - gap - w, midY, w, h, -1, 0, gap, screen0, screen1, t)
		or search(list, (t[1] + t[3]) / 2 - w / 2, t[2] - gap - h, w, h, 0, -1, gap, screen0, screen1, t)
		or { t[3] + gap, midY, t[3] + gap + w, midY + h } -- nowhere clear: beside the bar (a finding for ui_squad_chip)
	current = r
	chip.Position = UDim2.fromOffset(r[1] - screen0.X, r[2] - screen0.Y)
end

local function place()
	local n = friends()
	local size = turbo.AbsoluteSize
	chip.Visible = n > 0 and hud.Enabled and turbo.Visible and size.Y > 0
	if not chip.Visible then
		return
	end
	local scale = size.Y / TURBO_HEIGHT
	local h = math.max(1, math.floor(HEIGHT * scale + 0.5))
	local textSize = math.max(8, math.floor((HEIGHT - 6) * scale + 0.5))
	label.Text = "SQUAD"
	percentLabel.Text = "+" .. percent(n) .. "%"
	label.TextSize, percentLabel.TextSize = textSize, textSize
	local squadW, percentW = label.TextBounds.X, percentLabel.TextBounds.X
	local space = math.floor(4 * scale + 0.5) -- between the icon and the text, and between the two words
	local pad = math.floor(PAD * scale + 0.5)
	local iconW = icon.Visible and math.floor(h - 6 * scale + 0.5) or 0
	local x = pad
	icon.Size = UDim2.fromOffset(iconW, iconW)
	icon.Position = UDim2.new(0, x, 0.5, 0)
	if icon.Visible then
		x += iconW + space
	end
	label.Position = UDim2.new(0, x, 0.5, 0)
	label.Size = UDim2.fromOffset(squadW + 2, h)
	x += squadW + space
	percentLabel.Position = UDim2.new(0, x, 0.5, 0)
	percentLabel.Size = UDim2.fromOffset(percentW + 2, h)
	chip.Size = UDim2.fromOffset(x + percentW + pad, h)
	spot(scale)
end
for _, gui in { turbo, hud } do
	gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
end
hud:GetPropertyChangedSignal("Enabled"):Connect(place)
turbo:GetPropertyChangedSignal("Visible"):Connect(place)
label:GetPropertyChangedSignal("TextBounds"):Connect(place)
percentLabel:GetPropertyChangedSignal("TextBounds"):Connect(place)
-- Things around the bar move on their own (the team row's active circle, a potion bottle, a touch button): recheck.
local since = 0
RunService.Heartbeat:Connect(function(dt)
	since += dt
	if since >= RECHECK then
		since = 0
		place()
	end
end)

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
		UiFeedback.Play("MetaSquadJoin") -- docs/AUDIO_SPEC.md 4.2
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
