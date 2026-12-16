--!nonstrict
-- The plaza's Saitamo exclusive pedestal and the runners lapping its outline track (design doc 4.24, 4.35; the track replaced
-- the sky loop in hub layout H1, owner 2026-11-30, design doc 4.43 "Hub layout H1" 5, WORLD_REDESIGN_SPEC 4.4): client display
-- only, not players or NPC rivals. Saitamo stands on the pedestal under a rarity and name header, with a prompt that
-- opens its gamepass; the runners are removed while the camera is away from the plaza, so a race pays nothing for them.
-- Numbers are placeholders (proposed).
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("PlazaAssets"))
local SpawnArea = require(Shared:WaitForChild("SpawnArea"))
local RunnerFactory = require(Shared:WaitForChild("RunnerFactory"))
local CharacterCatalog = require(Shared:WaitForChild("CharacterCatalog"))
local GachaConfig = require(Shared:WaitForChild("GachaConfig"))
local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))
local PlazaHeader = require(Shared:WaitForChild("PlazaHeader"))
local RunnerVisual = require(script.Parent:WaitForChild("RunnerVisual"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))

local EXCLUSIVE_SCALE = 1.9 -- placeholder: about 9 studs tall (WORLD_REDESIGN_SPEC 7)
local EXCLUSIVE_LABEL_DISTANCE = 60
local EXCLUSIVE_PASS = "exclusive_runner" -- MonetizationConfig.Gamepasses id
local SPEED = SpawnArea.OUTLINE_TRACK_SPEED -- studs/s along the lap (about 12 s a lap)
local ACTIVE_DISTANCE = 450 -- studs from the plaza centre
local TURN_TIME = 0.15 -- seconds to ease the facing round a corner
-- Evenly spaced round the lap (SpawnArea.OUTLINE_TRACK_RUNNERS of them)
local RUNNERS = {
	{ Id = "leaf_hero", Color = Color3.fromRGB(57, 200, 255) },
	{ Id = "sea_captain", Color = Color3.fromRGB(255, 138, 30) },
	{ Id = "db_hero", Color = Color3.fromRGB(57, 200, 255) },
}

-- The lap: the runner lane's centre line (Shared/HubLayout.LanePath(), world x, z: round the Sakura Dojo Hub's rim, detouring
-- round the World Portal terrace; owner 2026-11-30, item 10, WRS 4.5) and each side's start along it, at the floor's top
local corners = require(Shared:WaitForChild("HubLayout")).LanePath()
local height = SpawnArea.TOP_Y + RunnerFactory.HIP_HEIGHT
local sides, lap = {}, 0
for i, a in corners do
	local b = corners[i % #corners + 1]
	local length = (b - a).Magnitude
	if length > 1e-3 then
		table.insert(sides, { From = a, Dir = (b - a).Unit, Start = lap, Length = length })
		lap += length
	end
end

-- Where a runner `s` studs round the lap stands, and the way it runs
local function along(s)
	s %= lap
	for _, side in sides do
		if s <= side.Start + side.Length then
			local p = side.From + side.Dir * (s - side.Start)
			return Vector3.new(p.X, height, p.Y), Vector3.new(side.Dir.X, 0, side.Dir.Y)
		end
	end
	local last = sides[#sides]
	local p = last.From + last.Dir * last.Length
	return Vector3.new(p.X, height, p.Y), Vector3.new(last.Dir.X, 0, last.Dir.Y)
end

local models = ReplicatedStorage:WaitForChild("CharacterModels")
if models:GetAttribute("Ready") ~= true then
	models:GetAttributeChangedSignal("Ready"):Wait()
end

-- The exclusive pedestal: the rarity label where the rig's name was, the hero name as a plaza header above it
-- (hidden while PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE is false, owner 2026-11-29)
if require(Shared:WaitForChild("PlazaPieces")).EXCLUSIVE_PEDESTAL_LIVE then
	local row = Layout.Exclusive
	local spec = CharacterCatalog.Get(row.Id)
	local color = GachaConfig.RARITY_COLORS[spec.Rarity]
	local pass
	for _, p in MonetizationConfig.Gamepasses do
		if p.Id == EXCLUSIVE_PASS then
			pass = p
		end
	end
	local rig = RunnerFactory.build(row.Id, { Label = string.upper(spec.Rarity) })
	rig.Name = "Exclusive_" .. row.Id
	rig:ScaleTo(EXCLUSIVE_SCALE)
	rig:PivotTo(
		CFrame.lookAt(row.Pos, row.Pos + row.Face) * CFrame.new(0, RunnerFactory.HIP_HEIGHT * EXCLUSIVE_SCALE, 0)
	)
	local label = rig:FindFirstChild("NameLabel")
	if label then
		label.MaxDistance = EXCLUSIVE_LABEL_DISTANCE
		local text = label:FindFirstChild("Name") -- the child label, not the Name property
		if text then
			text.TextColor3 = color
		end
	end
	local header = PlazaHeader.Build(
		rig.Head,
		"ExclusiveHeader",
		string.upper(spec.Name),
		"Star",
		color,
		UDim2.fromOffset(340, 80),
		EXCLUSIVE_LABEL_DISTANCE
	)
	header.StudsOffset = Vector3.new(0, 4.6, 0) -- above the rarity label (NameLabel sits 2.2 over the head)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BuyExclusive"
	prompt.ObjectText = spec.Name .. ": " .. spec.BaseCruise .. " studs/s"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	local player = Players.LocalPlayer
	local function refresh()
		local owned = player:GetAttribute("Pass_" .. EXCLUSIVE_PASS) == true
		prompt.ActionText = owned and "Owned" or ("Buy for " .. pass.RobuxPrice .. " Robux")
		prompt.Enabled = not owned and pass.GamepassId ~= 0
	end
	player:GetAttributeChangedSignal("Pass_" .. EXCLUSIVE_PASS):Connect(refresh)
	refresh()
	prompt.Triggered:Connect(function()
		MarketplaceService:PromptGamePassPurchase(player, pass.GamepassId)
	end)
	prompt.Parent = rig.Torso
	rig.Parent = Workspace
end

local folder = Instance.new("Folder")
folder.Name = "PlazaRunners"

local active = {}
for _, spec in RUNNERS do
	local ok, rig = pcall(RunnerFactory.build, spec.Id) -- a rig that fails to build is left out, not a gap
	if ok and rig then
		local label = rig:FindFirstChild("NameLabel")
		if label then
			label:Destroy()
		end
		local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
		top.Position, bottom.Position = Vector3.new(0, 0.3, 0), Vector3.new(0, -0.3, 0)
		top.Parent, bottom.Parent = rig.Torso, rig.Torso
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = top, bottom
		trail.Color = ColorSequence.new(spec.Color)
		trail.Transparency = NumberSequence.new(0.1, 1)
		trail.Lifetime = 0.5
		trail.LightEmission = 0.4
		trail.FaceCamera = true
		trail.Parent = rig.Torso
		rig.Parent = folder
		table.insert(active, { Rig = rig, Trail = trail, Phase = 0 })
	end
end
-- Spaced by the runners that loaded, so a rig that failed to build leaves no gap in the lap
for i, r in active do
	r.S = ((i - 1) / #active) * lap
	local _, dir = along(r.S)
	r.Look = dir
end

local lastReduced = nil
RunService.Heartbeat:Connect(function(dt)
	local camera = Workspace.CurrentCamera
	local near = camera ~= nil and camera.CFrame.Position.Magnitude <= ACTIVE_DISTANCE
	folder.Parent = near and Workspace or nil
	if not near then
		return
	end
	local reduced = UiMotion.Reduced()
	if reduced ~= lastReduced then
		lastReduced = reduced
		for _, r in active do
			r.Trail.Enabled = not reduced
		end
	end
	local ease = math.clamp(dt / TURN_TIME, 0, 1)
	for _, r in active do
		r.S = (r.S + SPEED * dt) % lap
		r.Phase = RunnerVisual.Advance(r.Phase, SPEED, dt, RunnerVisual.StrideOf(r.Rig)) -- the style's stride (4.56)
		local position, dir = along(r.S)
		local look = r.Look:Lerp(dir, ease)
		r.Look = look.Magnitude > 1e-3 and look.Unit or dir
		RunnerVisual.Pose(r.Rig, CFrame.lookAt(position, position + r.Look), r.Phase, 1)
	end
end)
