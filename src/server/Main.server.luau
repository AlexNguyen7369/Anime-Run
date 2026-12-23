--!nonstrict
-- Test code never reaches a live server or phone: it is about a third of the client's script bytes and samples GUI every frame.
if not game:GetService("RunService"):IsStudio() then
	local tests = script.Parent:FindFirstChild("ServerTest")
	local uiTests = game:GetService("StarterPlayer").StarterPlayerScripts:FindFirstChild("Client")
	uiTests = uiTests and uiTests:FindFirstChild("UiTest")
	if tests then
		tests:Destroy()
	end
	if uiTests then
		uiTests:Destroy()
	end
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

-- Remotes whose services start after the track build: made now, so a joining client's WaitForChild never waits on
-- the build. Each service reuses its remote by name.
do
	local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = ReplicatedStorage
	for _, name in
		{
			"Duel",
			"Relay",
			"BossHits",
			"AdminMessage",
			"BossEventChat",
			"MarketOpen",
			"HubPrompt",
			"BadgeAwarded", -- Server/BadgeAwards: a new badge, to that player (Client/AudioMoments plays MetaBadge)
		}
	do
		if not remotes:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = remotes
		end
	end
end

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiomeDressing = require(Shared.BiomeDressing)
local TrackBuilder = require(Shared.TrackBuilder)
local TrackRegistry = require(Shared.TrackRegistry)
local SpawnArea = require(Shared.SpawnArea)
local VfxArea = require(Shared.VfxArea)
local TerrainShape = require(Shared.TerrainShape)
local Tunnel = require(Shared.Tunnel)
local BiomeThemes = require(Shared.BiomeThemes)
local TerrainBuilder = require(script.Parent.TerrainBuilder)
local AdminService = require(script.Parent.AdminService)
local RunnerService = require(script.Parent.RunnerService)
local GachaService = require(script.Parent.GachaService)
local MoneyService = require(script.Parent.MoneyService)
local PlayerData = require(script.Parent.PlayerData)
local RaceService = require(script.Parent.RaceService)
local UpgradeService = require(script.Parent.UpgradeService)
local WeatherService = require(script.Parent.WeatherService)
local MarketService = require(script.Parent.MarketService)
local RebirthService = require(script.Parent.RebirthService)
local AscensionService = require(script.Parent.AscensionService)
local BoostService = require(script.Parent.BoostService)
local DailyLoginService = require(script.Parent.DailyLoginService)
local DuelService = require(script.Parent.DuelService)
local CheckpointService = require(script.Parent.CheckpointService)
local QuestService = require(script.Parent.QuestService)
local ShopService = require(script.Parent.ShopService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local TrackBuild = require(script.Parent.TrackBuild)

-- Props with a Mesh def load it from the asset ledger, or fall back to parts (docs/BIOME_ENVIRONMENT_SPEC.md 4.2)
BiomeDressing.Assets = require(script.Parent.BiomeAssets)

-- Tracks are chained in Number order: each one starts where the previous one's finish checkpoint is.
local chain = TrackRegistry.Chain()
assert(#chain > 0, "no numbered tracks found")

local folder = Instance.new("Folder")
folder.Name = "Track"
folder.Parent = Workspace

-- Build after join (design doc 4.25): every track's layout now (pure maths: the route, terrain shape and baseplate
-- span the whole chain), the models of Tracks 1-5 before the join and the rest behind the game (end of this script).
local JOIN_TRACKS = 5
local entries = {}
local origin = TrackBuilder.CHAIN_ORIGIN
for _, spec in chain do
	local layout = TrackBuilder.Layout(spec)
	table.insert(entries, { Layout = layout, Origin = origin, Number = spec.Number, Biome = spec.Biome, Spec = spec })
	TrackBuild.SetPending(spec.Number, true)
	origin = TrackBuilder.EndCFrame(layout, origin)
end

local BUILD_DEBUG = game:GetService("RunService"):IsStudio() -- os.clock timing prints of each track build
local function buildTrack(entry)
	local spec = entry.Spec
	local t0 = os.clock()
	BiomeDressing.Assets.Preload({ spec.Biome }) -- no-op when the join preload below already started its meshes
	local t1 = os.clock()
	local model, layout = TrackBuilder.Build(spec, entry.Origin)
	model.Name = spec.Name
	-- an enclosed tunnel over the road when the biome has one (docs/BIOME_ENVIRONMENT_SPEC.md 3.5), before Prune
	local tunnel, tunnelParts = Tunnel.Build(model, layout, BiomeThemes[spec.Biome], entry.Origin)
	if tunnel then
		print(string.format("[TUNNEL] %s: %d parts", spec.Name, tunnelParts))
	end
	model.Parent = folder
	entry.Layout, entry.Model = layout, model
	if BUILD_DEBUG then
		print(string.format("[BUILD] %s: meshes %.2f s, build %.2f s", spec.Name, t1 - t0, os.clock() - t1))
	end
end

-- Every mesh of the join tracks loads in parallel first (each up to BiomeAssets.TIMEOUT), not one by one in the build
do
	local biomes = {}
	for i = 1, math.min(JOIN_TRACKS, #entries) do
		table.insert(biomes, entries[i].Biome)
	end
	BiomeDressing.Assets.Preload(biomes)
end
local trackModels = {} -- the built models; late tracks join it, so TerrainBuilder's final pass reaches them too
-- Start-up (lifecycle audit LC-06): each step runs isolated (Server/Boot), so one that fails warns and the rest still start:
-- the saves (PlayerData) and the receipt handler (ShopService) never wait on a track, the plaza or a cosmetic step.
local track1Start, spawnArea, plate
-- One try at building `entry` with build(entry): a try that fails leaves no half-built model behind for the retry.
local function buildOne(entry, build)
	local ok, err = pcall(build, entry)
	if not ok then
		if entry.Model then
			local at = table.find(trackModels, entry.Model)
			if at then
				table.remove(trackModels, at)
			end
			entry.Model:Destroy()
			entry.Model = nil
		end
		error(err, 0)
	end
end
local function plazaList()
	return { spawnArea }
end
local bootReport = require(script.Parent.Boot).Run({
	{
		Name = "JoinTracks",
		Required = false,
		Fn = function()
			for i = 1, math.min(JOIN_TRACKS, #entries) do
				TrackBuild.TryBuild(entries[i].Number, function()
					buildOne(entries[i], buildTrack)
				end) -- retried once; a second failure marks it failed (design doc 4.25)
				task.wait() -- ~98k studs of road: one track per frame keeps Studio under its unyielding-script limit
			end
			for _, entry in entries do
				if entry.Model then
					table.insert(trackModels, entry.Model)
				end
			end
		end,
	},
	{
		-- The plaza hub beside Track 1's start: players join, respawn and stop here, and walk through its torii to race
		Name = "Plaza",
		Required = false,
		Fn = function()
			track1Start = entries[1].Model:FindFirstChild("Start", true).CFrame
			spawnArea = SpawnArea.Build(track1Start)
			spawnArea.Parent = Workspace
		end,
	},
	{
		Name = "BossGuide",
		Required = false,
		Fn = function()
			require(script.Parent.BossGuide).Start(track1Start) -- Gojio at the boss gate (WORLD_REDESIGN_SPEC 4.2)
		end,
	},
	{
		Name = "BossGate",
		Required = false,
		Fn = function()
			require(script.Parent.BossGate).Start() -- WORLD_REDESIGN_SPEC 4.2: open while a boss event is active
		end,
	},
	{
		Name = "WorldTravel",
		Required = false,
		Fn = function() -- the open world gate and the World 2 arrival check (design doc 4.47)
			local WorldTravel = require(script.Parent.WorldTravel)
			WorldTravel.IsAdmin = AdminService.IsAdmin
			WorldTravel.Start()
			local WorldWelcome = require(script.Parent.WorldWelcome) -- World 2's first-arrival welcome
			WorldWelcome.Start()
		end,
	},
	{
		-- The lighting baseline goes in before WeatherService snapshots it (docs/RENDERING_SPEC.md)
		Name = "Lighting",
		Required = false,
		Fn = function()
			require(Shared.LightingConfig).Apply()
		end,
	},
	{
		-- The player's runner auto-races the whole chain at the speed from their saved stats
		Name = "RaceService",
		Required = true,
		Fn = function()
			RaceService.Start(RaceService.BuildRoute(entries))
		end,
	},
	{ Name = "WeatherService", Required = false, Fn = WeatherService.Start },
	{
		Name = "CharacterModelService",
		Required = false,
		Fn = function()
			require(script.Parent.CharacterModelService).Start() -- loads the uploaded runner models in the background
		end,
	},
	{ Name = "PlayerData", Required = true, Fn = PlayerData.Start },
	{
		Name = "UpgradeService",
		Required = true,
		Fn = function()
			UpgradeService.SetTrackCount(#chain) -- the tree's tier gate (docs/UPGRADE_TREE_DESIGN.md)
			UpgradeService.Start() -- the money upgrade tree: Remotes.BuyUpgrade and the UPGRADES badge
		end,
	},
	{ Name = "GachaService", Required = true, Fn = GachaService.Start }, -- free auto-rolls, the character index and stat points
	{ Name = "MoneyService", Required = true, Fn = MoneyService.Start },
	{ Name = "RunnerService", Required = true, Fn = RunnerService.Start },
	{
		Name = "PlazaDressing",
		Required = false,
		Fn = function()
			require(script.Parent.PlazaDressing).Start(spawnArea) -- the plaza meshes, in the background (design doc 4.24)
		end,
	},
	{
		Name = "PlazaAccents", -- cyber accents on top of the plaza (4.24 "Dojo with cyber accents")
		Required = false,
		Fn = function()
			require(script.Parent.PlazaAccents).Build()
		end,
	},
	{
		Name = "PortalPieceLoader",
		Required = false,
		Fn = function()
			task.spawn(require(script.Parent.PortalPieceLoader).Start) -- the portal pieces' meshes for the clients (design doc 4.48)
		end,
	},
	{
		Name = "AltarPieceLoader",
		Required = false,
		Fn = function()
			-- the Summon altar court's meshes (design doc 4.43 "Sakura Dojo Hub" item 9); nothing until the hub registry has ids
			task.spawn(require(script.Parent.AltarPieceLoader).Start)
		end,
	},
	{
		Name = "Prune", -- scenery keeps clear of every road and the plaza
		Required = false,
		Fn = function()
			BiomeDressing.Prune(trackModels, plazaList())
		end,
	},
	{
		-- Terrain shape (docs/BIOME_ENVIRONMENT_SPEC.md 3.1): flat at the plaza, checkpoints, WinPads and the VFX floor
		Name = "TerrainShape",
		Required = false,
		Fn = function()
			-- the VFX floor is built on the first `/tp vfxarea` (AdminService), so its ground is cleared as an XZ box
			local half = Vector2.new(VfxArea.FLOOR_SIZE.X, VfxArea.FLOOR_SIZE.Z) / 2
			local centre = Vector2.new(VfxArea.CENTER.X, VfxArea.CENTER.Z)
			local clear = { { Min = centre - half, Max = centre + half } }
			for _, entry in entries do
				if entry.Model then
					table.insert(clear, entry.Model:FindFirstChild("Checkpoint"))
					table.insert(clear, entry.Model:FindFirstChild("WinPad", true))
				else
					table.insert(clear, TrackBuilder.CheckpointBox(entry.Layout, entry.Origin)) -- not built yet
				end
			end
			TerrainShape.Prepare(entries, clear, plazaList())
			for _, entry in entries do
				ReplicatedStorage:SetAttribute("BiomeZone_" .. entry.Number, TerrainShape.ZonePolyline(entry.Number))
			end
			ReplicatedStorage:SetAttribute("PlazaRadius", TerrainShape.PlazaRadius())
		end,
	},
	{
		Name = "SnapToTerrain",
		Required = false,
		Fn = function()
			BiomeDressing.SnapToTerrain(trackModels)
		end,
	},
	{
		-- The join tracks are released whatever failed above: a run never waits on a track that will not come (LC-05)
		Name = "JoinTracksReady",
		Required = true,
		Fn = function()
			for _, model in trackModels do
				model:SetAttribute("BuiltAt", os.clock())
			end
			for i = 1, math.min(JOIN_TRACKS, #entries) do
				if entries[i].Model then -- a failed one stays failed: no run moves onto it (design doc 4.25)
					TrackBuild.SetPending(entries[i].Number, nil)
				end
			end
		end,
	},
	{
		-- Safety baseplate (docs/WORLD_REDESIGN_SPEC.md section 3): tiles of the authored Workspace.Baseplate under the
		-- tracks and the plaza plus a margin (a part can be at most 2048 studs wide).
		Name = "Baseplate",
		Required = false,
		Fn = function()
			local MARGIN = 64
			local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
			for _, root in { folder, spawnArea } do
				for _, d in root:GetDescendants() do
					if d:IsA("BasePart") then
						local cf, size = d.CFrame, d.Size
						local half = (cf.RightVector * size.X):Abs() / 2
							+ (cf.UpVector * size.Y):Abs() / 2
							+ (cf.LookVector * size.Z):Abs() / 2
						lo = Vector2.new(math.min(lo.X, d.Position.X - half.X), math.min(lo.Y, d.Position.Z - half.Z))
						hi = Vector2.new(math.max(hi.X, d.Position.X + half.X), math.max(hi.Y, d.Position.Z + half.Z))
					end
				end
			end
			local box = TerrainShape.Box() -- the late tracks' centre lines and skirt: they have no parts yet
			if box then
				lo, hi = lo:Min(box.Min), hi:Max(box.Max)
			end
			lo, hi = TrackBuilder.PlateBox(entries, lo, hi) -- and their Ground, which can reach past that box
			lo -= Vector2.one * MARGIN
			hi += Vector2.one * MARGIN
			local authored = Workspace:FindFirstChild("Baseplate")
			local template = authored and authored:IsA("BasePart") and authored or Instance.new("Part")
			plate = Instance.new("Model")
			plate.Name = "Baseplate"
			-- a hole under the Sakura Dojo Hub's sunken altar court (its floor, y -3, is under the plate's top; the court's own
			-- floor stand-in carries the collision there): the court's XZ box, each tile cut round it into up to four
			-- rectangles, and one tile of the box's size under the court floor so nothing falls through there either
			local hole = nil
			local court = spawnArea and spawnArea:FindFirstChild("AltarCourt")
			if court then
				local cf, size = court:GetBoundingBox()
				local half = ((cf.RightVector * size.X):Abs() + (cf.LookVector * size.Z):Abs()) / 2
				hole = {
					Min = Vector2.new(cf.Position.X - half.X, cf.Position.Z - half.Z),
					Max = Vector2.new(cf.Position.X + half.X, cf.Position.Z + half.Z),
				}
			end
			local function rects(t)
				local a, b = t.Centre - t.Size / 2, t.Centre + t.Size / 2
				if not hole or hole.Min.X >= b.X or hole.Max.X <= a.X or hole.Min.Y >= b.Y or hole.Max.Y <= a.Y then
					return { { a, b } }
				end
				local hx0, hx1 = math.max(hole.Min.X, a.X), math.min(hole.Max.X, b.X)
				local out = {}
				for _, r in
					{
						{ a, Vector2.new(hx0, b.Y) },
						{ Vector2.new(hx1, a.Y), b },
						{ Vector2.new(hx0, a.Y), Vector2.new(hx1, math.max(hole.Min.Y, a.Y)) },
						{ Vector2.new(hx0, math.min(hole.Max.Y, b.Y)), Vector2.new(hx1, b.Y) },
					}
				do
					if r[2].X - r[1].X > 0.05 and r[2].Y - r[1].Y > 0.05 then
						table.insert(out, r)
					end
				end
				return out
			end
			for _, t in TrackBuilder.PlateTiles(lo, hi) do -- neighbours overlap slightly: no point falls between two tiles
				for k, r in rects(t) do
					local size, mid = r[2] - r[1], (r[1] + r[2]) / 2
					local tile = template:Clone()
					tile.Name = k == 1 and t.Name or t.Name .. "_" .. k
					tile.Anchored = true
					tile.Size = Vector3.new(size.X, template.Size.Y, size.Y)
					tile.CFrame = CFrame.new(mid.X, template.Position.Y, mid.Y)
					tile.Parent = plate
				end
			end
			if hole then -- the hole keeps its safety net, under the court's floor (its bottom y -3.5)
				local size, mid = hole.Max - hole.Min, (hole.Min + hole.Max) / 2
				local under = template:Clone()
				under.Name = "TileUnderCourt"
				under.Anchored = true
				under.Size = Vector3.new(size.X, template.Size.Y, size.Y)
				under.CFrame = CFrame.new(mid.X, -4 - template.Size.Y / 2, mid.Y)
				under.Parent = plate
			end
			if authored then
				authored:Destroy()
			end
			plate.Parent = Workspace
		end,
	},
	{
		-- The services start while the terrain writes; it then lowers and hides the baseplate (spec 2.4)
		Name = "TerrainBuilder",
		Required = false,
		Fn = function()
			task.spawn(TerrainBuilder.Build, trackModels, plate)
		end,
	},
	{ Name = "MarketService", Required = true, Fn = MarketService.Start }, -- the spawn-area aura and trail market
	{ Name = "RebirthService", Required = true, Fn = RebirthService.Start },
	{ Name = "AscensionService", Required = true, Fn = AscensionService.Start }, -- design doc 4.52
	{ Name = "BoostService", Required = true, Fn = BoostService.Start },
	{ Name = "DailyLoginService", Required = true, Fn = DailyLoginService.Start },
	{ Name = "DuelService", Required = false, Fn = DuelService.Start }, -- player vs player duels, no stake (docs/DUEL_SPEC.md)
	{
		Name = "RelayService",
		Required = false,
		Fn = function()
			require(script.Parent.RelayService).Start() -- relay runs with friends (design doc 4.57, docs/RELAY_SPEC.md)
		end,
	},
	{ Name = "CheckpointService", Required = true, Fn = CheckpointService.Start }, -- the starting track (design doc 4.15)
	{
		Name = "SidekickService",
		Required = true,
		Fn = function()
			require(script.Parent.SidekickService).Start() -- summons, bag and equip remotes (design doc 4.36)
		end,
	},
	{
		Name = "RelicService",
		Required = true,
		Fn = function()
			require(script.Parent.RelicService).Start() -- the Relic equip remote (design doc 4.38)
		end,
	},
	{
		Name = "BossEventService",
		Required = false,
		Fn = function()
			require(script.Parent.BossEventService).Init() -- the hourly boss event (design doc 4.37)
		end,
	},
	{ Name = "QuestService", Required = true, Fn = QuestService.Start }, -- UTC daily and weekly quests (docs/QUESTS_SPEC.md)
	{
		Name = "AudioSettingsService",
		Required = false,
		Fn = function()
			-- design doc 4.58: Remotes.SetAudioSettings, the saved audio sliders (docs/AUDIO_SPEC.md 6)
			require(script.Parent.AudioSettingsService).Start()
		end,
	},
	{
		Name = "BadgeAwards",
		Required = false,
		Fn = function()
			require(script.Parent.BadgeAwards).Start() -- milestone badges: join check, Squad Up (design doc 4.51)
		end,
	},
	{
		Name = "AnalyticsEvents",
		Required = false,
		Fn = function()
			-- design doc 7 "Analytics": Remotes.PanelOpened, the payout flush and the leave flush (docs/ANALYTICS_SPEC.md)
			require(script.Parent.AnalyticsEvents).Start()
		end,
	},
	{
		Name = "PassService",
		Required = true,
		Fn = function()
			require(script.Parent.PassService).Start() -- gamepass ownership and the paid random items policy
		end,
	},
	{ Name = "ShopService", Required = true, Fn = ShopService.Start }, -- Robux potion receipts and redeem codes
	{
		Name = "SquadService",
		Required = false,
		Fn = function()
			require(script.Parent.SquadService).Start() -- friends in the server raise Luck (design doc 4.50)
		end,
	},
	{ Name = "AdminService", Required = false, Fn = AdminService.Start }, -- chat admin commands (docs/ADMIN_COMMANDS_SPEC.md)
	{
		Name = "HubPrompts",
		Required = false,
		Fn = function()
			-- the hub's prompts, decided here (Sakura Dojo Hub items 5, 6, 8): Remotes.HubPrompt to the player who pressed
			require(script.Parent.HubPrompts).Start()
		end,
	},
	{
		Name = "LeaderboardService",
		Required = false,
		Fn = function()
			-- the three boards on the hub and the Best Roll pedestal (Sakura Dojo Hub item 2, LEADERBOARD_SPEC "Returning")
			LeaderboardService.Start(require(Shared.LeaderboardConfig).LIVE_BOARDS)
		end,
	},
})
if #bootReport.Failed > 0 then
	warn("[Boot] start-up steps failed: " .. table.concat(bootReport.Failed, ", "))
end

-- Tracks 6-10 behind the game (design doc 4.25), one per frame, a track a player is on or headed to first. Each is
-- pruned against every built road both ways, then snapped against every built road, pinned hero and pad;
-- TerrainBuilder writes its far zones well after this. A track that fails to build is released all the same (LC-05).
local function playerTracks()
	local list = {}
	for _, player in game:GetService("Players"):GetPlayers() do
		local run = RunnerService.GetRun(player)
		local runner = run and run.Runner
		table.insert(list, runner and (runner:GetAttribute("RunHold") or runner:GetAttribute("RunTrack")) or 1) -- on foot: plaza
	end
	return list
end
local remaining, byNumber = {}, {}
for i = JOIN_TRACKS + 1, #entries do
	table.insert(remaining, entries[i].Number)
	byNumber[entries[i].Number] = entries[i]
end
-- Each track's longest stretch between two yields of its build, prune and snap is its BuildStall (s, os.clock; budget
-- 0.1 s, owner 2026-11-30): BiomeDressing's meter, started before the mesh preload so its theme walk (CPU only) counts.
-- When the preload then waits on a mesh load, the meter restarts after the wait and the walk's time is kept as a floor.
local function buildLate(entry)
	local number = entry.Number
	BiomeDressing.StallReset()
	local walked, waited = BiomeDressing.Assets.Preload({ entry.Biome }) -- buildTrack's own call is then a no-op
	local stallFloor = 0
	if waited then
		stallFloor = walked
		BiomeDressing.StallReset()
	end
	buildTrack(entry)
	local others = table.clone(trackModels)
	table.insert(trackModels, entry.Model)
	-- one blocker grid (every built road, wall, pad and the plaza) for the three calls: none of them moves one
	local blockers = BiomeDressing.Blockers(trackModels, plazaList())
	BiomeDressing.Prune(trackModels, plazaList(), { entry.Model }, blockers)
	BiomeDressing.Prune({ entry.Model }, nil, others, blockers)
	BiomeDressing.SnapToTerrain(trackModels, { entry.Model }, blockers)
	for _, list in { RaceService.GetRoute().Tracks, RaceService.GetRoute().Pads } do
		for _, track in list do
			if track.Number == number then
				track.Pad = entry.Model:FindFirstChild("WinPad", true) -- a late track still pays
			end
		end
	end
	entry.Model:SetAttribute("BuildStall", math.max(stallFloor, BiomeDressing.Stall()))
	entry.Model:SetAttribute("BuiltAt", os.clock())
end
TrackBuild.BuildLate(remaining, function(number)
	buildOne(byNumber[number], buildLate)
end, playerTracks)
