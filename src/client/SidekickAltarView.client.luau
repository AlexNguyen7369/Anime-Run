--!nonstrict
-- The Sidekick summon altar's display (design doc 4.36, docs/SIDEKICK_SPEC.md "Summon altar"): inside the altar's halo,
-- the current rotation's Mythic as its actual 3D model, cloned from the models the summon page uses, turning slowly and
-- swapped when the pool rotates. Every player sees the open altar and the Mythic as it is: the locked look and its
-- "Rebirth 2" label are scrapped (Sakura Dojo Hub item 5, owner 2026-11-30); a player below rebirth 2 is told so when they
-- press the prompt (Server/HubPrompts). Client display only: reads the published rotation (Client/SidekickView), no remote.
-- Reduced Motion: no turning.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SidekickConfig"))
local PlazaPieceLook = require(ReplicatedStorage.Shared:WaitForChild("PlazaPieceLook"))
local PlazaPieces = require(ReplicatedStorage.Shared:WaitForChild("PlazaPieces"))
local SidekickView = require(script.Parent:WaitForChild("SidekickView"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))

local MODEL_SIZE = PlazaPieces.AltarModelSize() -- studs, the model's largest extent
local TURN_SPEED = math.rad(30) -- placeholder: radians per second
local TURN_DISTANCE = 250 -- placeholder: studs; farther away the model holds still

local area = Workspace:WaitForChild("SpawnArea")
-- The hub streams out during a race and back in as new instances: look the spot up again whenever it is gone
local function findSpot()
	local altar = area:FindFirstChild("SidekickAltar")
	return altar and altar:FindFirstChild("ModelSpot", true)
end
local spot = findSpot()
while not spot do
	area.DescendantAdded:Wait() -- streaming may deliver the top tier late
	spot = findSpot()
end
local models = ReplicatedStorage:WaitForChild("SidekickModels")

local shown, shownKey, rel = nil, nil, CFrame.identity
local angle = 0

local function mythicId()
	for _, id in SidekickView.Rotation().Ids or {} do
		local row = Config.Get(id)
		if row and row.Rarity == "Mythic" then
			return id
		end
	end
	return nil
end

local function refresh()
	local id = models:GetAttribute("Ready") == true and mythicId() or nil
	PlazaPieceLook.Altar(false) -- the open altar for everyone
	if not spot.Parent then
		spot = findSpot() or spot
	end
	-- streamed out: show nothing until the altar is back (a parentless attachment reads its offset as world)
	local key = spot.Parent and id or nil
	if key == shownKey then
		return
	end
	if shown then
		shown:Destroy()
		shown = nil
	end
	shownKey = key
	local source = key and models:FindFirstChild(key) -- key, not id: nothing while the spot is streamed out (BUGS altar-model-shown-while-streamed-out)
	if not source then
		return
	end
	local model = source:Clone()
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	local _, extents = model:GetBoundingBox()
	local biggest = math.max(extents.X, extents.Y, extents.Z)
	if biggest > 0 then
		model:ScaleTo(model:GetScale() * MODEL_SIZE / biggest)
	end
	-- Centre the model's box on the spot, its front toward the path; rel keeps that while it turns
	model:PivotTo(spot.WorldCFrame) -- the model's pivot front (-Z) meets the spot's, which faces the path
	local box = model:GetBoundingBox()
	model:PivotTo(model:GetPivot() + (spot.WorldPosition - box.Position))
	rel = spot.WorldCFrame:ToObjectSpace(model:GetPivot())
	model.Name = "SidekickAltarModel"
	model.Parent = Workspace
	shown = model
end

ReplicatedStorage:GetAttributeChangedSignal("SidekickRotation"):Connect(refresh)
models:GetAttributeChangedSignal("Ready"):Connect(refresh)
models.ChildAdded:Connect(refresh)
area.DescendantAdded:Connect(function(d)
	if d.Name == "ModelSpot" then
		refresh()
	end
end)
for _, tag in PlazaPieces.ALTAR_TAGS do
	CollectionService:GetInstanceAddedSignal(tag):Connect(function()
		PlazaPieceLook.Altar(false)
	end)
end
refresh()

RunService.RenderStepped:Connect(function(dt)
	if not shown or not spot.Parent or UiMotion.Reduced() then
		return
	end
	local camera = Workspace.CurrentCamera
	if camera and (camera.Focus.Position - spot.WorldPosition).Magnitude > TURN_DISTANCE then
		return
	end
	angle = (angle + dt * TURN_SPEED) % (2 * math.pi)
	shown:PivotTo(spot.WorldCFrame * CFrame.Angles(0, angle, 0) * rel)
end)
