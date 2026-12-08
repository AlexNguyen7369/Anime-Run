--!nonstrict
-- Neon dojo trim (design doc 4.46 "Neon dojo trim", owner 2026-12-08; docs/UI_NEON_TRIM_SPEC.md): the HUD recolour's
-- pieces, every value from UiTheme.Trim. A recolour only: nothing here moves or resizes a shape.
-- * Lacquer(gui, keepTransparency): Trim.Lacquer, at Trim.LacquerTransparency unless the shape keeps its own.
-- * Rim(gui): a "NeonRim" border UIStroke in Trim.Gold on the shape itself (a shape with no border stroke yet; a text
--   label keeps its Contextual text outline as its first UIStroke).
-- * InnerRim(gui, zIndex): for a shape whose own border stroke is taken (the team ring): a see-through "NeonRim" frame
--   inset by the rim's thickness, whose border stroke lies just inside the shape's edge. No fill, takes no input.
-- * Glow(target): one "NeonGlow" ImageLabel (ObjectValue Target) behind the target: a direct child of the target's
--   ScreenGui, one ZIndex under the target's top frame, so it is in no layout and draws under every part of the shape.
--   It follows the target's rect grown by Trim.GlowSize every frame and shows only while the target is drawn.
-- * Turbo(face, fill): the generated Turbo bar (Ui/RacerHud bakes its colours): lacquer track (the baked gradient off),
--   its border stroke turned into the gold rim, a glow, and a Trim.FillFrom to Trim.FillTo fill.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UiTheme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiTheme"))
local Trim = UiTheme.Trim

local NeonTrim = {}

function NeonTrim.Lacquer(gui, keepTransparency)
	gui.BackgroundColor3 = Trim.Lacquer
	if not keepTransparency then
		gui.BackgroundTransparency = Trim.LacquerTransparency
	end
	return gui
end

local function stroke(parent)
	local s = Instance.new("UIStroke")
	s.Name = "NeonRim"
	s.Color = Trim.Gold
	s.Thickness = Trim.RimThickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

function NeonTrim.Rim(gui)
	local existing = gui:FindFirstChild("NeonRim")
	return existing or stroke(gui)
end

function NeonTrim.InnerRim(gui, zIndex)
	local existing = gui:FindFirstChild("NeonRim")
	if existing then
		return existing
	end
	local inset = Trim.RimThickness
	local frame = Instance.new("Frame")
	frame.Name = "NeonRim"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.new(1, -2 * inset, 1, -2 * inset)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.ZIndex = zIndex or gui.ZIndex
	local corner = gui:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = frame
	end
	stroke(frame)
	frame.Parent = gui
	return frame
end

-- Glows ------------------------------------------------------------------------------------------------------------
local glows = {} -- glow -> target

local function topOf(gui)
	local o = gui
	while o.Parent and not o.Parent:IsA("LayerCollector") do
		o = o.Parent
	end
	return o
end

local function drawn(gui)
	local o = gui
	while o and o:IsA("GuiObject") do
		if not o.Visible then
			return false
		end
		o = o.Parent
	end
	return true
end

local function follow(glow, target)
	local root = glow.Parent
	local grow = Trim.GlowSize
	local origin = root.AbsolutePosition
	local p, s = target.AbsolutePosition - origin, target.AbsoluteSize
	local position = UDim2.fromOffset(p.X - grow, p.Y - grow)
	local size = UDim2.fromOffset(s.X + 2 * grow, s.Y + 2 * grow)
	if glow.Position ~= position then
		glow.Position = position
	end
	if glow.Size ~= size then
		glow.Size = size
	end
	local shown = drawn(target)
	if glow.Visible ~= shown then
		glow.Visible = shown
	end
	local z = topOf(target).ZIndex - 1
	if glow.ZIndex ~= z then
		glow.ZIndex = z
	end
end

local stepper
local function step()
	for glow, target in glows do
		if target.Parent == nil or glow.Parent == nil then
			glows[glow] = nil
			glow:Destroy()
		else
			follow(glow, target)
		end
	end
end

function NeonTrim.Glow(target)
	local root = target:FindFirstAncestorWhichIsA("LayerCollector")
	assert(root, "NeonTrim.Glow: the target is not in a ScreenGui")
	for glow, t in glows do
		if t == target then
			return glow
		end
	end
	local half = Trim.GlowImageSize / 2
	local glow = Instance.new("ImageLabel")
	glow.Name = "NeonGlow"
	glow.BackgroundTransparency = 1
	glow.BorderSizePixel = 0
	glow.Active = false
	glow.Image = Trim.GlowImage
	glow.ImageColor3 = Trim.Glow
	glow.ImageTransparency = Trim.GlowTransparency
	-- 9-sliced on the image's centre: the soft falloff is 2 x GlowSize wide, half under the shape's edge, half outside
	glow.ScaleType = Enum.ScaleType.Slice
	glow.SliceCenter = Rect.new(half - 1, half - 1, half + 1, half + 1)
	glow.SliceScale = 2 * Trim.GlowSize / half
	local value = Instance.new("ObjectValue")
	value.Name = "Target"
	value.Value = target
	value.Parent = glow
	glow.Parent = root
	glows[glow] = target
	follow(glow, target)
	if not stepper then
		stepper = RunService.Heartbeat:Connect(step)
	end
	return glow
end

-- The generated Turbo bar --------------------------------------------------------------------------------------------
function NeonTrim.Turbo(face, fill)
	face.BackgroundColor3 = Trim.Lacquer
	for _, child in face:GetChildren() do
		if child:IsA("UIGradient") then
			child.Enabled = false -- the baked navy gradient would tint the lacquer
		end
	end
	local edge = face:FindFirstChildOfClass("UIStroke")
	if edge then
		edge.Color = Trim.Gold
		edge.Thickness = Trim.RimThickness
	else
		stroke(face)
	end
	NeonTrim.Glow(face)
	fill.BackgroundColor3 = UiTheme.Palette.White
	local gradient = fill:FindFirstChild("NeonFill") or Instance.new("UIGradient")
	gradient.Name = "NeonFill"
	gradient.Rotation = 0
	gradient.Color = ColorSequence.new(Trim.FillFrom, Trim.FillTo)
	gradient.Parent = fill
end

return NeonTrim
