--!nonstrict
-- The Summon altar court's meshes (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" item 9, M2: the approved altar
-- uploaded again in parts, shapes unchanged; WORLD_REDESIGN_SPEC 4.5 "Altar motion and floor"), display only. Mirrors
-- Server/PortalPieceLoader: a client cannot load a Model asset, so this loads every uploaded key the altar uses from the hub
-- registry (Shared/HubPieceAssets, rows as Shared/PlazaPieceAssets: Asset 0 = not uploaded; World 2's own copy keyed
-- "<key>_W2") in the background:
--   - the moving pieces' meshes (rings, runes, motes, spirits, the summon ring, the petals or fan pleats) go to
--     ReplicatedStorage.AltarPieces/<key> (MeshParts with their Center attribute); Client/AltarMotionView builds and moves
--     them, keeping a stand-in for a key with no folder;
--   - the court's static meshes (CourtBody, CourtDressing) stand at the court once both loaded;
--   - the altar body (the approved altar less its moving pieces) stands in place of the whole altar only once it and every
--     cut piece loaded; then the whole altar's parts are hidden and ReplicatedStorage AltarSplit is set, and only then do the
--     clients build the petals / pleats (never both, as the Boss Gate's split).
-- Until the registry exists, or while a key has no id, this does nothing there and the stand-ins stay.
local CollectionService = game:GetService("CollectionService")
local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SoundGroups = require(Shared:WaitForChild("SoundGroups"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local AltarMotion = require(Shared:WaitForChild("AltarMotion"))
local Data = require(Shared:WaitForChild("AltarMotionSheets"))
local PlazaPieces = require(Shared:WaitForChild("PlazaPieces"))

local AltarPieceLoader = {}

local IMPORT_TURN = CFrame.Angles(0, math.pi, 0) -- the glTF import turns a mesh 180 degrees (Server/PlazaDressing)
local COURT_WAIT = 120 -- s to wait for SpawnArea.AltarCourt before standing the static meshes

local function partName(name) -- without the number Blender adds to a repeated one ("Body.001")
	return (string.gsub(name, "%.%d+$", ""))
end

-- One registry row's MeshParts in a Folder named `key`, each with its Center attribute, or nil when it failed
local function load(key, row)
	-- LoadAsset needs the assets' owner in Studio, so collaborators load a copy saved in the place (named by asset id)
	local baked = ServerStorage:FindFirstChild("BakedModels")
	local copy = baked and baked:FindFirstChild(tostring(row.Asset))
	local ok, asset
	for attempt = 1, 3 do
		ok, asset = pcall(function()
			return copy and copy:Clone() or InsertService:LoadAsset(row.Asset)
		end)
		if ok then
			break
		end
		task.wait(attempt)
	end
	if not ok then
		warn("[AltarPieceLoader] " .. key .. " failed to load, the stand-in stays: " .. tostring(asset))
		return nil
	end
	SoundGroups.Adopt(asset) -- a Sound in an uploaded model is silenced by the SOUND toggle through its group
	local parts, found = Instance.new("Folder"), {}
	parts.Name = key
	for _, d in asset:GetDescendants() do
		local name = partName(d.Name)
		local spec = d:IsA("MeshPart") and row.Parts and row.Parts[name]
		if spec and not found[name] then
			found[name] = true
			d.Name = name
			d.Anchored, d.CanCollide, d.CanTouch, d.CanQuery = true, false, false, false
			d.Size = spec.Size
			d:SetAttribute("Center", spec.Center)
			if spec.Glow then
				d.Material = Enum.Material.Neon
				d.TextureID = ""
				d.Color = Color3.fromHex(spec.Glow)
				d.CastShadow = false
			end
			d.Parent = parts
		end
	end
	asset:Destroy()
	for name in row.Parts or {} do
		if not found[name] then
			warn("[AltarPieceLoader] " .. key .. " misses part " .. name .. ", the stand-in stays")
			parts:Destroy()
			return nil
		end
	end
	return parts
end

-- The court's frame (Shared/AltarMotion.CourtFrame), or nil while SpawnArea has no AltarCourt
local function courtFrame()
	local area = Workspace:FindFirstChild("SpawnArea")
	local courtModel = area and area:FindFirstChild("AltarCourt")
	if not courtModel then
		return nil
	end
	local target = area:FindFirstChild("SidekickAltar") or courtModel
	local centre = target:IsA("Model")
			and (target.PrimaryPart and target.PrimaryPart.Position or target:GetPivot().Position)
		or target:IsA("BasePart") and target.Position
		or nil
	if not centre then
		return nil
	end
	local spawn = area:FindFirstChild("Spawn")
	local toward = spawn and spawn:IsA("BasePart") and spawn.Position or area:GetPivot().Position
	return AltarMotion.CourtFrame(centre, toward - centre)
end

-- Stands a loaded static mesh (its parts about the court's origin, pivot in court-local Roblox studs) in `parent`
local function stand(parts, frame, pivot, parent, name)
	local model = Instance.new("Model")
	model.Name = name
	for _, part in parts:GetChildren() do
		local p = part:Clone()
		p.CFrame = frame * CFrame.new(pivot) * CFrame.new(p:GetAttribute("Center") or Vector3.zero) * IMPORT_TURN
		p.Parent = model
	end
	model.Parent = parent
	return model
end

-- Hides a stand-in or the whole altar mesh: every BasePart invisible (its collision and any prompt in it stay)
local function hide(root)
	local list = root:IsA("BasePart") and { root } or {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	for _, d in list do
		d.Transparency = 1
		d.CastShadow = false
	end
end

function AltarPieceLoader.Start()
	local module = Shared:FindFirstChild("HubPieceAssets")
	if not module then
		return
	end
	local ok, assets = pcall(require, module)
	if not ok or type(assets) ~= "table" then
		return
	end
	local world = WorldConfig.Id
	local pieces = Data.Pieces[AltarMotion.Row(world).Key]
	if not pieces then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = AltarMotion.FOLDER
	folder.Parent = ReplicatedStorage

	-- the moving pieces' meshes for the clients
	local cutKeys, seen = {}, {}
	for _, row in pieces.Sheet do
		if row.Cut then
			table.insert(cutKeys, row.Mesh)
		end
	end
	local loaded = {} -- key -> Folder
	local waits = {}
	local function fetch(key)
		local row = AltarMotion.AssetRow(assets, key, world)
		if not row or row.Asset == 0 or seen[key] then
			return
		end
		seen[key] = true
		local done = Instance.new("BindableEvent")
		waits[key] = done
		task.spawn(function()
			loaded[key] = load(key, row)
			done:Fire()
		end)
	end
	for _, row in pieces.Sheet do
		fetch(row.Mesh)
	end
	fetch(pieces.Body)
	for _, key in pieces.Court or {} do
		fetch(key)
	end
	local function await(key)
		if waits[key] and loaded[key] == nil then
			waits[key].Event:Wait()
		end
		return loaded[key]
	end

	-- moving meshes to the clients (a cut piece too: the client builds it only once AltarSplit is set)
	for _, row in pieces.Sheet do
		local key = row.Mesh
		if waits[key] then
			task.spawn(function()
				local parts = await(key)
				if parts and not folder:FindFirstChild(key) then
					parts.Parent = folder
				end
			end)
		end
	end

	task.spawn(function()
		local t0 = os.clock()
		local frame = courtFrame()
		while not frame and os.clock() - t0 < COURT_WAIT do
			task.wait(1)
			frame = courtFrame()
		end
		if not frame then
			return
		end
		local area = Workspace:FindFirstChild("SpawnArea")
		local meshes = Instance.new("Model")
		meshes.Name = "AltarCourtMeshes"
		-- the court's static meshes, once every one of them loaded
		local court = {}
		for _, key in pieces.Court or {} do
			court[key] = waits[key] and await(key) or nil
		end
		if PlazaPieces.Loaded(pieces.Court, court) then
			for _, key in pieces.Court do
				stand(court[key], frame, Vector3.zero, meshes, key)
			end
			-- the court's stand-in parts keep their collision (the sunken floor, the stairs) and stop drawing
			local standIn = area and area:FindFirstChild("AltarCourt")
			if standIn then
				hide(standIn)
			end
		end
		-- the altar body in place of the whole altar, only with every cut piece loaded (never both)
		local needs = { pieces.Body, table.unpack(cutKeys) }
		local have = {}
		for _, key in needs do
			have[key] = waits[key] and await(key) or nil
		end
		local split = PlazaPieces.Loaded(needs, have)
		if split then
			stand(have[pieces.Body], frame, Vector3.new(0, pieces.CourtFloorY or -4, 0), meshes, pieces.Body)
		end
		if #meshes:GetChildren() > 0 then
			meshes.Parent = area or Workspace
		else
			meshes:Destroy()
		end
		if split then
			-- the whole altar: the meshes tagged as the plaza altar (Server/PlazaDressing, also those it stands later) and
			-- SidekickAltar's own parts (its prompt and the Mythic on top stay: only the parts stop drawing)
			for _, tag in PlazaPieces.ALTAR_TAGS or {} do
				for _, d in CollectionService:GetTagged(tag) do
					hide(d)
				end
				CollectionService:GetInstanceAddedSignal(tag):Connect(hide)
			end
			local altar = area and area:FindFirstChild("SidekickAltar")
			if altar then
				hide(altar)
			end
			ReplicatedStorage:SetAttribute(AltarMotion.SPLIT_ATTRIBUTE, true)
		end
	end)
end

return AltarPieceLoader
