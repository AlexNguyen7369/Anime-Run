--!nonstrict
-- The Ascension rank glow (design doc 4.52 "Shown": display only, not a 4.13 holder, never bought or equipped; docs/ASCENSION_SPEC.md 9.5, colours proposed in Shared/AscensionLook).
-- Client only, display only: every shown runner copy (RunnerVisual.TAG, any player's) whose owner's Ascension is above 0
-- carries AscensionGlow on its torso: a soft rising glow and a small light in the rank's colour. It follows Ascension
-- changes and is gone at rank 0. Reduced motion (Roblox setting or REDUCED EFFECTS) keeps the light, stops the glow.
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AscensionLook = require(Shared:WaitForChild("AscensionLook"))
local RunnerEffects = require(Shared:WaitForChild("RunnerEffects"))
local RunnerVisual = require(script.Parent:WaitForChild("RunnerVisual"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))

local NAME = "AscensionGlow"
local copies = {} -- [copy Model] = owner Player or false
local watched = {} -- [Player] = connection

local function ownerOf(copy)
	local id = copy:GetAttribute("Owner")
	return type(id) == "number" and Players:GetPlayerByUserId(id) or nil
end

local function torsoOf(copy)
	local torso = copy:FindFirstChild("Torso", true)
	if torso and torso:IsA("BasePart") then
		return torso
	end
	return copy.PrimaryPart
end

-- Puts the copy's glow in line with its owner's rank (adds, recolours or removes it).
local function paint(copy)
	local owner = copies[copy]
	local torso = torsoOf(copy)
	local holder = torso and torso:FindFirstChild(NAME)
	local colour = owner and AscensionLook.Colour(owner:GetAttribute("Ascension"))
	if not (colour and torso) then
		if holder then
			holder:Destroy()
		end
		return
	end
	if not holder then
		holder = Instance.new("Attachment")
		holder.Name = NAME
		holder.Position = Vector3.new(0, -0.5, 0)
		local glow = Instance.new("ParticleEmitter")
		glow.Name = "Glow"
		glow.Texture = RunnerEffects.TEXTURES.Nebula
		glow.LightEmission = 1
		glow.LightInfluence = 0
		glow.Rate = 14 -- proposed
		glow.Lifetime = NumberRange.new(0.8, 1.2)
		glow.Speed = NumberRange.new(1.5, 2.5)
		glow.SpreadAngle = Vector2.new(25, 25)
		glow.EmissionDirection = Enum.NormalId.Top
		glow.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.6),
			NumberSequenceKeypoint.new(1, 0.4),
		})
		glow.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		glow.Parent = holder
		local light = Instance.new("PointLight")
		light.Name = "Light"
		light.Range = 8 -- proposed
		light.Brightness = 1.5
		light.Shadows = false
		light.Parent = holder
		holder.Parent = torso
	end
	local glow, light = holder:FindFirstChild("Glow"), holder:FindFirstChild("Light")
	if glow then
		glow.Color = ColorSequence.new(colour)
		glow.Enabled = not UiMotion.Reduced()
	end
	if light then
		light.Color = colour
	end
end

local function watch(owner)
	if not owner or watched[owner] then
		return
	end
	watched[owner] = owner:GetAttributeChangedSignal("Ascension"):Connect(function()
		for copy, who in copies do
			if who == owner then
				paint(copy)
			end
		end
	end)
end

local function add(copy)
	if not copy:IsA("Model") then
		return
	end
	local owner = ownerOf(copy)
	copies[copy] = owner or false
	watch(owner)
	paint(copy)
end

CollectionService:GetInstanceAddedSignal(RunnerVisual.TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(RunnerVisual.TAG):Connect(function(copy)
	copies[copy] = nil
end)
for _, copy in CollectionService:GetTagged(RunnerVisual.TAG) do
	add(copy)
end
Players.PlayerRemoving:Connect(function(owner)
	if watched[owner] then
		watched[owner]:Disconnect()
		watched[owner] = nil
	end
end)
-- A late-joining owner (the copy tagged before the Player replicated) and the reduced-motion settings.
Players.PlayerAdded:Connect(function(owner)
	for copy, who in copies do
		if who == false and copy:GetAttribute("Owner") == owner.UserId then
			copies[copy] = owner
			watch(owner)
			paint(copy)
		end
	end
end)
local function repaintAll()
	for copy in copies do
		paint(copy)
	end
end
GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(repaintAll)
Players.LocalPlayer:GetAttributeChangedSignal("ReduceEffects"):Connect(repaintAll)
