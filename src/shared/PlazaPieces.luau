--!nonstrict
-- The spawn pieces (WORLD_REDESIGN_SPEC 4.2): which mesh stands where, by world and state. Every row of PlazaPieceAssets with Asset 0
-- is not uploaded yet, and the plaza keeps today's mesh or stand-in there; the upload only fills the ids. Read by Shared/SpawnArea
-- (stand-ins, collision), Server/PlazaDressing (meshes, signs), Server/PlazaAccents, Server/PlazaMerchantRigs and the clients.
-- Sizes are the drafts', **proposed**. Frames: a service's -Z is its front (SpawnArea), so a draft's (x, y, z) is (-x, z, y) here.
local BossGateConfig = require(script.Parent.BossGateConfig)
local WorldConfig = require(script.Parent.WorldConfig)

local PlazaPieces = {}

PlazaPieces.Assets = require(script.Parent.PlazaPieceAssets)
-- The plaza portal pieces (design doc 4.48; written by tools/blender/portals/upload_portals.py), empty until that table exists
local portalModule = script.Parent:FindFirstChild("PortalPieceAssets")
PlazaPieces.PortalAssets = portalModule and require(portalModule) or {}
-- The Boss Gate's open mesh in parts (owner 2026-11-29, "Swinging doors"; PORTAL_MOTION_SPEC "Uploads"): the static body stands
-- here in BossGateOpen's place; the two leaves and the fire move on the client (Client/PortalMotionView)
PlazaPieces.GATE_BODY = "BossGateOpenBody"
PlazaPieces.GATE_MOVING = { "BossGateLeafL", "BossGateLeafR", "BossGateFireSheet" }
local TODAYS_MODEL_SIZE = 7 -- studs, the turning Mythic's largest extent in today's altar
-- The merchants' switch: on (owner 2026-11-25: "merchants can be added already to merge"). Cast, poses and rulings: owner 2026-11-25
-- (Frierin may load in World 1, Kakashe is the smaller one). Off, the Sensei dummy stays and no merchant stands.
PlazaPieces.MERCHANTS_LIVE = true
-- The Saitamo exclusive pedestal (stand and statue): hidden from the spawn for now, code and game pass kept (owner 2026-11-29).
PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE = false
-- Spawn layout L5's pedestal slots (WORLD_REDESIGN_SPEC 4.3, owner 2026-11-29; tools/blender/plaza/plaza_l5_layout.json): plaza
-- position (floor y 3.4) of each slot in fill order, on the deck's right-hand bastions. Slot 1 is the Saitamo pedestal's place
-- (PlazaAssets LegendPedestal and Exclusive). Every slot faces the walkway as drafted (owner 2026-11-30 "Face the path"): toward
-- the path, 0.55 back toward the spawn.
PlazaPieces.L5_SLOTS = {
	Vector3.new(-23.737, 3.4, 0.89),
	Vector3.new(-31.065, 3.4, 7.694),
	Vector3.new(-38.393, 3.4, 14.499),
	Vector3.new(-45.721, 3.4, 21.303),
}
PlazaPieces.L5_SLOT_FACE = Vector3.new(0.9494, 0, 0.3142)
PlazaPieces.ALTAR_TAGS = { Locked = "PlazaAltarLocked", Unlocked = "PlazaAltarUnlocked" } -- Shared/PlazaPieceLook, per player

-- The locked Mythic's silhouette. Today's altar: placeholder. Per new altar (below): the colours are the owner's (2026-11-25); opaque is
-- **proposed** (WORLD_REDESIGN_SPEC 4.2).
local TODAYS_LOCKED = { Color = Color3.fromRGB(24, 22, 30), Transparency = 0.25 } -- placeholders
-- Per world: the altar's look, what its model stands on over the floor (studs, and studs ahead of the centre), its lock label's
-- spot (altar frame) and the height of its floating header (over the crest, owner 2026-11-25)
local ALTARS = {
	{
		Look = "GreatLotus",
		ModelSize = 17.5, -- owner 2026-11-25
		Stand = 10.3,
		Ahead = 0,
		Lock = Vector3.new(0, 8.9, -13.4),
		Locked = { Color = Color3.fromRGB(74, 66, 92), Transparency = 0 },
		HeaderY = 66,
	},
	{
		Look = "TwinRoof",
		ModelSize = 25, -- owner 2026-11-25
		Stand = 8.55,
		Ahead = 0.8,
		Lock = Vector3.new(0, 8, -17.2),
		Locked = { Color = Color3.fromRGB(132, 120, 152), Transparency = 0 },
		HeaderY = 80,
	},
}

-- Meshes of today's that a piece of the same key stands in for; the Market's sign board is in its new mesh. MainPath: L5's path,
-- its stones from 56 studs (WORLD_REDESIGN_SPEC 4.3). No Potions stall or sky loop since hub layout H1 (owner 2026-11-30).
local SAME_KEY = { "SHOPStall", "MarketStall", "IndexBoard", "MainPath" }
-- Flat signs on the new boards: piece -> { sign text, studs ahead of the piece's origin, height over the floor }
local SIGNS = {
	SHOPStall = { "SHOP", 5.93, 11.2 },
	MarketStall = { "MARKET", 4.15, 11.7 },
	IndexBoard = { "RUNNER INDEX", -0.1, 10.7 },
}

function PlazaPieces.Ready(key)
	local row = PlazaPieces.Assets[key]
	return row ~= nil and row.Asset ~= 0
end

-- True when every part of the Boss Gate's open mesh is uploaded (the body and the parts that move).
function PlazaPieces.SplitReady()
	for _, key in { PlazaPieces.GATE_BODY, table.unpack(PlazaPieces.GATE_MOVING) } do
		local row = PlazaPieces.PortalAssets[key]
		if not (row and row.Asset ~= 0) then
			return false
		end
	end
	return true
end

function PlazaPieces.GateKey(locked)
	return locked and "WorldGateLocked" or "WorldGateOpen"
end

-- True when the world gate in that state has its mesh.
function PlazaPieces.GateReady(locked)
	return PlazaPieces.Ready(PlazaPieces.GateKey(locked))
end

-- This world's altar, or nil until both its states are uploaded.
function PlazaPieces.Altar()
	local altar = ALTARS[WorldConfig.Id]
	local key = "Altar" .. altar.Look
	return PlazaPieces.Ready(key .. "Locked") and PlazaPieces.Ready(key .. "Unlocked") and altar or nil
end

-- Studs: the turning Mythic's largest extent on the altar that stands here.
function PlazaPieces.AltarModelSize()
	local altar = PlazaPieces.Altar()
	return altar and altar.ModelSize or TODAYS_MODEL_SIZE
end

-- How the Mythic looks on the altar that stands here while it is locked: { Color, Transparency }.
function PlazaPieces.LockedLook()
	local altar = PlazaPieces.Altar()
	return altar and altar.Locked or TODAYS_LOCKED
end

-- A mesh's name without the number Blender adds to a repeated one ("Body.001"): the key of the table's Parts.
function PlazaPieces.PartName(name)
	return (string.gsub(name, "%.%d+$", ""))
end

-- True when every part of the row is in `parts`: a piece with a part missing counts as not loaded, so its stand-in stays.
function PlazaPieces.Complete(row, parts)
	for name in row.Parts do
		if not parts[name] then
			return false
		end
	end
	return true
end

-- True when every key of `needs` is in `loaded`.
function PlazaPieces.Loaded(needs, loaded)
	for _, key in needs or {} do
		if not loaded[key] then
			return false
		end
	end
	return true
end

-- What Server/PlazaDressing stands: Assets (key -> row to load), Placed ({ Key, Pos, Face, Tag?, Needs? }: placed when every key of
-- Needs loaded), Signs, Replaces (SpawnArea path -> the keys that must have loaded before that stand-in is hidden) and GateSplit
-- (the keys that must all load for the Boss Gate's body to stand in place of BossGateOpen; nil while BossGateOpen stands whole).
function PlazaPieces.Plan(layout, gateLocked)
	local assets, placed, signs = table.clone(layout.Assets), {}, {}
	local replaces = {}
	local swapped = {}
	for _, key in SAME_KEY do
		if PlazaPieces.Ready(key) then
			swapped[key] = true
			assets[key] = PlazaPieces.Assets[key]
		end
	end
	if swapped.MarketStall then
		assets.MarketSign = nil
	end
	for _, row in layout.Placed do
		if
			not (row.Key == "MarketSign" and swapped.MarketStall)
			and not (row.Key == "LegendPedestal" and not PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE)
		then
			table.insert(placed, row)
		end
	end
	local function stand(key, tag, needs, row)
		row = row or PlazaPieces.Assets[key]
		assets[key] = row
		table.insert(placed, { Key = key, Pos = row.Pos, Face = row.Face, Tag = tag, Needs = needs })
	end
	if PlazaPieces.GateReady(gateLocked) then
		local key = PlazaPieces.GateKey(gateLocked)
		stand(key)
		replaces.WorldGate = { key }
	end
	local altar = PlazaPieces.Altar()
	if altar then
		local needs = { "Altar" .. altar.Look .. "Locked", "Altar" .. altar.Look .. "Unlocked" }
		stand(needs[1], PlazaPieces.ALTAR_TAGS.Locked, needs)
		stand(needs[2], PlazaPieces.ALTAR_TAGS.Unlocked, needs)
		replaces.SidekickAltar = needs
	end
	local closed, open = BossGateConfig.MESH.Closed, BossGateConfig.MESH.Open
	local gateSplit = nil
	if BossGateConfig.LIVE and PlazaPieces.Ready(closed) and PlazaPieces.Ready(open) then
		local needs = { closed, open }
		if PlazaPieces.SplitReady() then
			-- the body in place of the whole open mesh, never both; it stands only once every part loaded, so the leaves and the
			-- fire the client moves are loaded here too (not placed)
			local body = PlazaPieces.GATE_BODY
			needs = { closed, body, table.unpack(PlazaPieces.GATE_MOVING) }
			stand(closed, BossGateConfig.CLOSED_TAG, needs)
			stand(body, BossGateConfig.OPEN_TAG, needs, PlazaPieces.PortalAssets[body])
			for _, key in PlazaPieces.GATE_MOVING do
				assets[key] = PlazaPieces.PortalAssets[key]
			end
			gateSplit = needs
		else
			stand(closed, BossGateConfig.CLOSED_TAG, needs)
			stand(open, BossGateConfig.OPEN_TAG, needs)
		end
		replaces.BossGate = needs
	end
	-- Spawn layout L5 (WORLD_REDESIGN_SPEC 4.3): the terrace deck over SpawnArea.Deck's collision, and a sealed lotus bud on every
	-- slot with no statue (slot 1 too while the Saitamo pedestal is hidden)
	if PlazaPieces.Ready("TerraceDeck") then
		stand("TerraceDeck")
		replaces.Deck = { "TerraceDeck" }
	end
	if PlazaPieces.Ready("PedestalBud") then
		assets.PedestalBud = PlazaPieces.Assets.PedestalBud
		for i, pos in PlazaPieces.L5_SLOTS do
			if i > 1 or not PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE then
				table.insert(placed, { Key = "PedestalBud", Pos = pos, Face = PlazaPieces.L5_SLOT_FACE })
			end
		end
		replaces.PedestalSlots = { "PedestalBud" }
	end
	if PlazaPieces.Ready("SenseiDais") then
		stand("SenseiDais")
		replaces["CheckpointNpc/Dais"] = { "SenseiDais" }
	end
	for _, row in layout.Signs do
		local sign = row
		for key, at in SIGNS do
			if swapped[key] and at[1] == row.Text then
				local piece = PlazaPieces.Assets[key]
				sign = table.clone(row)
				sign.Pos = piece.Pos + piece.Face * at[2] + Vector3.new(0, at[3], 0)
				sign.Face = piece.Face -- on the board, wherever the piece stands and turns (hub layout H1 moved the Shop)
			end
		end
		table.insert(signs, sign)
	end
	return { Assets = assets, Placed = placed, Signs = signs, Replaces = replaces, GateSplit = gateSplit }
end

return PlazaPieces
