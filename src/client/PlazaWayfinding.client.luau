--!nonstrict
-- The floating headers over Race Start, the stalls (Market, Shop, Index, Team, Items, Quests) and the Sidekick summon altar
-- (design doc 4.24 Wayfinding, Service headers; 4.43 "Sakura Dojo Hub"): client
-- display only. Each hangs on an attachment in Terrain at a fixed world position, so streaming never hides it. Shown on foot
-- only, and not up close where the landmark's own sign reads. Sizes and distances are proposed placeholders.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Layout = require(Shared:WaitForChild("PlazaAssets"))
local PlazaHeader = require(Shared:WaitForChild("PlazaHeader"))
local PlazaPieces = require(Shared:WaitForChild("PlazaPieces"))
local SidekickConfig = require(Shared:WaitForChild("SidekickConfig"))

local MAX_DISTANCE = 260
local HIDE_WITHIN = 20
-- The wings' headers stay near them and hide sooner: their prompts open within 10-16 studs.
local ROW_MAX_DISTANCE = 150
local ROW_HIDE_WITHIN = 10
local ROW_SIZE = UDim2.new(11, 60, 4, 24) -- studs plus pixels: grows as you get closer, still reads far away
-- Sakura Dojo Hub (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" items 1, 5, 6; WRS 4.5): each header over its piece's
-- front at Shared/HubLayout's spot (world, the spawn at (0, 0)), Front studs toward the spawn and y clearing its roof (heights
-- proposed); the Items and Quests headers are new ("Yes, both"), the Sidekicks one stands over the sunken court's altar.
local HubLayout = require(Shared:WaitForChild("HubLayout"))
local function over(key, front, y)
	local at = HubLayout.Positions[key]
	local p = at + (-at).Unit * front
	return Vector3.new(p.X, y, p.Y)
end
local LABELS = {
	{
		Key = "RaceStart",
		Text = "RACE START",
		Shape = "Star",
		Color = Color3.fromRGB(42, 170, 80),
		At = Layout.Landmarks.RaceStart,
		Size = PlazaHeader.RACE_START_SIZE,
		MaxDistance = MAX_DISTANCE,
		HideWithin = HIDE_WITHIN,
	},
	{
		Key = "Market",
		Text = "MARKET",
		Shape = "Gem",
		Color = Color3.fromRGB(122, 63, 184),
		At = over("Market", 5.5, 20),
		Size = ROW_SIZE,
		MaxDistance = ROW_MAX_DISTANCE,
		HideWithin = ROW_HIDE_WITHIN,
	},
	{
		Key = "Sidekicks",
		Text = "SIDEKICKS",
		Shape = "Star",
		Color = Color3.fromRGB(30, 150, 170),
		At = over("AltarCourt", 0, 17), -- the summon altar at the court's centre, on the floor 4 under the plaza
		Size = ROW_SIZE,
		MaxDistance = ROW_MAX_DISTANCE,
		HideWithin = ROW_HIDE_WITHIN,
	},
	{
		Key = "Team",
		Text = "TEAM",
		Shape = "Star",
		Color = Color3.fromRGB(46, 200, 208), -- UiTheme.Dojo.Cyan, the Team page's accent
		At = over("Team", 5, 16), -- the Team stall (item 6)
		Size = ROW_SIZE,
		MaxDistance = ROW_MAX_DISTANCE,
		HideWithin = ROW_HIDE_WITHIN,
	},
	{
		Key = "Shop",
		Text = "SHOP",
		Shape = "Gem",
		Color = Color3.fromRGB(40, 110, 220),
		At = over("Shop", 5, 18),
		Size = ROW_SIZE,
		MaxDistance = ROW_MAX_DISTANCE,
		HideWithin = ROW_HIDE_WITHIN,
	},
	{
		Key = "Index",
		Text = "INDEX",
		Shape = "Star",
		Color = Color3.fromRGB(240, 180, 30),
		At = over("Index", 0, 20),
		Size = ROW_SIZE,
		MaxDistance = ROW_MAX_DISTANCE,
		HideWithin = ROW_HIDE_WITHIN,
	},
	{
		Key = "Items",
		Text = HubLayout.Prompts.OpenItems.Header,
		Shape = "Gem",
		Color = Color3.fromRGB(150, 60, 170),
		At = over("Items", 5, 16),
		Size = ROW_SIZE,
		MaxDistance = ROW_MAX_DISTANCE,
		HideWithin = ROW_HIDE_WITHIN,
	},
	{
		Key = "Quests",
		Text = HubLayout.Prompts.OpenQuests.Header,
		Shape = "Star",
		Color = Color3.fromRGB(46, 160, 110),
		At = over("Quests", 5, 16),
		Size = ROW_SIZE,
		MaxDistance = ROW_MAX_DISTANCE,
		HideWithin = ROW_HIDE_WITHIN,
	},
}

-- The new altar is taller than today's: its header stands over the crest (the court's floor is HubLayout.Court.Sunken under
-- the plaza)
local altar = PlazaPieces.Altar()
for _, spec in LABELS do
	if altar and spec.Key == "Sidekicks" then
		spec.At = Vector3.new(spec.At.X, altar.HeaderY - HubLayout.Court.Sunken, spec.At.Z)
	end
end

local player = Players.LocalPlayer
-- Unlocks read the highest rebirth ever reached (design doc 4.52, docs/ASCENSION_SPEC.md section 6), never the current level
local RebirthConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("RebirthConfig"))
local function rebirthBest()
	return RebirthConfig.Best(player:GetAttribute("RebirthBest"), player:GetAttribute("RebirthLevel"))
end
local shown = {}
for _, spec in LABELS do
	local anchor = Instance.new("Attachment")
	anchor.Name = "Wayfinding_" .. spec.Key
	anchor.Parent = Workspace.Terrain
	anchor.WorldPosition = spec.At

	local gui = PlazaHeader.Build(anchor, "Label", spec.Text, spec.Shape, spec.Color, spec.Size, spec.MaxDistance)
	table.insert(shown, { Gui = gui, Position = spec.At, HideWithin = spec.HideWithin, Key = spec.Key })
end

while true do
	local camera = Workspace.CurrentCamera
	local focus = camera and camera.Focus.Position or Vector3.zero
	local racing = player:GetAttribute("AutoRacing") == true
	-- the altar's sign waits for rebirth 1 (owner 2026-11-20, design doc 4.36)
	local early = rebirthBest() < SidekickConfig.HudFromRebirth
	for _, label in shown do
		local flat = (label.Position - focus) * Vector3.new(1, 0, 1)
		label.Gui.Enabled = not racing
			and flat.Magnitude > label.HideWithin
			and not (early and label.Key == "Sidekicks")
	end
	task.wait(0.25)
end
