--!nonstrict
-- Interactive UI stays inside the device safe area (docs/HUD_LAYOUT_SPEC.md section 7). DeviceSafeInsets, like the
-- authored IgnoreGuiInset = true, does not reserve the top bar, so nothing moves on screens without a notch.
-- Full-screen dims and overlays bleed edge to edge: they take ScreenInsets None, since IgnoreGuiInset = true alone is
-- DeviceSafeInsets and stops short of a notch (same size on screens without one).
local Players = game:GetService("Players")

local FULL_BLEED = { PanelDim = true, LoserScreen = true, RollShowcase = true, NpcIndicator = true, RelayFlash = true } -- RelayFlash: the relay hand-off veil

local function apply(gui)
	if gui:IsA("ScreenGui") then
		gui.ScreenInsets = FULL_BLEED[gui.Name] and Enum.ScreenInsets.None or Enum.ScreenInsets.DeviceSafeInsets
	end
end

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
playerGui.ChildAdded:Connect(apply)
for _, gui in playerGui:GetChildren() do
	apply(gui)
end
