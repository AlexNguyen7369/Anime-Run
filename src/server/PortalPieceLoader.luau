--!nonstrict
-- The plaza portal pieces' meshes (design doc 4.48, docs/PORTAL_MOTION_SPEC.md), display only. The client builds and moves
-- the pieces (Client/PortalMotionView); a client cannot load a Model asset, so this loads every uploaded key of
-- Shared/PortalPieceAssets (written by tools/blender/portals/upload_portals.py; Asset 0 = not uploaded) in the background
-- and puts its MeshParts in ReplicatedStorage.PortalPieces/<key>, each with its Center attribute. A key with no folder
-- stays a stand-in part on the client. Until the table exists this does nothing.
local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local SoundGroups = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundGroups"))

local PortalPieceLoader = {}

local function partName(name) -- without the number Blender adds to a repeated one ("Body.001")
	return (string.gsub(name, "%.%d+$", ""))
end

local function load(folder, key, row)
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
		warn("[PortalPieceLoader] " .. key .. " failed to load, the client keeps its stand-in: " .. tostring(asset))
		return
	end
	SoundGroups.Adopt(asset) -- a Sound in an uploaded model is silenced by the SOUND toggle through its group
	local parts, found = Instance.new("Folder"), {}
	parts.Name = key
	for _, d in asset:GetDescendants() do
		local name = partName(d.Name)
		local spec = d:IsA("MeshPart") and row.Parts[name]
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
	for name in row.Parts do
		if not found[name] then
			warn("[PortalPieceLoader] " .. key .. " misses part " .. name .. ", the client keeps its stand-in")
			parts:Destroy()
			return
		end
	end
	parts.Parent = folder
end

function PortalPieceLoader.Start()
	local module = ReplicatedStorage:WaitForChild("Shared"):FindFirstChild("PortalPieceAssets")
	if not module then
		return
	end
	local rows = require(module)
	local folder = Instance.new("Folder")
	folder.Name = "PortalPieces"
	folder.Parent = ReplicatedStorage
	for key, row in rows do
		if row.Asset ~= 0 then
			task.spawn(load, folder, key, row)
		end
	end
end

return PortalPieceLoader
