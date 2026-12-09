--!nonstrict
-- The spawn hub: the Sakura Dojo Hub (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" items 1-11, docs/WORLD_REDESIGN_SPEC.md
-- 4.5, docs/HUB_BUILD_CONTRACT.md). One paved plateau round the spawn (its rim Shared/HubLayout.RimAt), the game's only
-- SpawnLocation on the spawn terrace, a red carpet to the pagoda Race Start gate before the StartPad (walking onto the pad
-- starts the run, Server/RunnerService), the Boss Gate and the World Portal on their terraces, the leaderboards upper left,
-- the Index, Market and Shop on the left, the gamepass pedestals, Quests board, Team and Items stalls on the right, the sunken
-- Summon altar court behind the spawn, every front facing the spawn, the Sensei and the Best Roll pedestal flanking the gate,
-- and the runner lane round the rim. Players join and respawn here on foot, and Stop sends them back here. Every piece here is
-- the plain stand-in for its mesh (Server/PlazaDressing): the prompts and collision stay on them.
-- Everything is placed in the local space of Track 1's flattened Start part (SpawnArea.Base; forward -Z, right +X); the spawn
-- is hub-local CENTRE, and Shared/HubLayout's world (x, z) (spawn at (0, 0)) is hub-local minus CENTRE.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local BossGateConfig = require(script.Parent.BossGateConfig)
local HubLayout = require(script.Parent.HubLayout)
local HubTerrain = require(script.Parent.HubTerrain)
local LeaderboardConfig = require(script.Parent.LeaderboardConfig)
local CheckpointConfig = require(script.Parent.CheckpointConfig)
local PlazaHeader = require(script.Parent.PlazaHeader)
local PlazaLook = require(script.Parent.PlazaLook)
local WorldLabel = require(script.Parent.WorldLabel)
local PlazaMerchants = require(script.Parent.PlazaMerchants)
local PlazaPieces = require(script.Parent.PlazaPieces)
local UiTheme = require(script.Parent.UiTheme)
local WorldConfig = require(script.Parent.WorldConfig)

local SpawnArea = {}

SpawnArea.CENTRE = Vector2.new(118, -80) -- local (x, z) of the spawn (HubLayout's (0, 0))
SpawnArea.PAD_CENTRE = Vector2.new(34, -2) -- local (x, z) of the StartPad, behind the Race Start gate
SpawnArea.PAD_SIZE = 16
-- A box symmetric about the spawn that stays on the plateau where the World Portal stands (its west edge is the plateau's MinX,
-- x -92); tools/lune/portal_motion_test reads it for "Shards inside the floor" (WORLD_REDESIGN_SPEC 4.4, PORTAL_MOTION_SPEC)
SpawnArea.FLOOR_SIZE = Vector2.new(184, 184)
SpawnArea.TOP_Y = 1 -- floor top = road top
SpawnArea.START_COOLDOWN = 2 -- seconds after a stop or a pad start before the pad can start that player again
SpawnArea.WALK_ROOT_HEIGHT = 3 -- HumanoidRootPart height above the floor top when standing
SpawnArea.TAG = "StartPad"

local THICKNESS = 3 -- reaches the Baseplate top (y = -2) so the floor never shows a gap underneath
local PAD_RAISE = 0.2
local SPAWN_SIZE = 12
local LABEL_DISTANCE = 150

-- Anime town palette (placeholders)
local STONE = Color3.fromRGB(158, 152, 140)
local VERMILION = Color3.fromRGB(205, 52, 36)
local BLACK = Color3.fromRGB(34, 30, 30)
local WOOD = Color3.fromRGB(150, 98, 60)
local DARK_WOOD = Color3.fromRGB(82, 52, 36)
local ROOF_TILE = Color3.fromRGB(58, 62, 72)
local PAPER = Color3.fromRGB(246, 236, 210)
local LANTERN_GLOW = Color3.fromRGB(255, 196, 120)
local PAVING = Color3.fromRGB(205, 187, 158) -- warm paving (design doc 4.24, placeholder)
local CARPET_RED = Color3.fromRGB(170, 34, 40)
local SAKURA_PINK = Color3.fromRGB(255, 176, 206)

-- Hub-local (x, z) of a HubLayout position (world, the spawn at (0, 0))
local function hubLocal(key)
	return HubLayout.Positions[key] + SpawnArea.CENTRE
end
SpawnArea.HubLocal = hubLocal

-- The terrace under the spawn (4.43): step radii bottom up, each TERRACE_STEP tall; the SpawnLocation and the walk spawn
-- sit on the top step. Server/PlazaDressing lays the Showpiece mesh (spawn disc, moat, lanterns) and the paved HubTerrace
-- over these plain steps.
SpawnArea.TERRACE = { 26, 20, 14 }
SpawnArea.TERRACE_STEP = 0.8
SpawnArea.SPAWN_TOP = SpawnArea.TOP_Y + #SpawnArea.TERRACE * SpawnArea.TERRACE_STEP

-- The Sidekick summon altar (design doc 4.36, docs/SIDEKICK_SPEC.md "Summon altar"): sizes proposed placeholders.
local ALTAR_TIERS = { 30, 23, 16 } -- octagon widths across the flats, bottom to top (about 32)
local ALTAR_TIER_HEIGHT = 1.2 -- per tier; a runner walks up them
local ALTAR_PILLAR_RADIUS = 7 -- pillars on the top tier's diagonals, outside the ring and clear of the stairs
local ALTAR_PILLAR_HEIGHT = 10
local ALTAR_HALO_RADIUS = 5 -- the client shows the rotation's Mythic inside it (Client/SidekickAltarView)
local ALTAR_HALO_HEIGHT = 7.5 -- halo centre above the top tier
local ALTAR_PROMPT_DISTANCE = 16 -- from the prompt's part: reaches the court floor in front of the altar's dais
local ALTAR_PROMPT_UP = 2 -- the prompt's part over the altar's base, so the sunken court reaches it (proposed)
local ALTAR_STONE = Color3.fromRGB(176, 170, 160)
local ALTAR_DARK = Color3.fromRGB(46, 42, 52)
local ALTAR_GOLD = Color3.fromRGB(232, 178, 60)
local ALTAR_NEON = Color3.fromRGB(46, 200, 208)

-- Track 1's start, flattened: yaw only, at ground level (the local space every plaza and plot position uses)
local function base(startCFrame)
	local look = startCFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 1e-3 and flat.Unit or Vector3.new(0, 0, -1)
	local p = Vector3.new(startCFrame.Position.X, 0, startCFrame.Position.Z)
	return CFrame.lookAt(p, p + flat)
end

SpawnArea.Base = base

-- A local frame at (x, z), height y, facing the local point (tx, tz) (its -Z looks there).
local function facing(startCFrame, x, z, tx, tz, y)
	local here = Vector3.new(x, y or SpawnArea.TOP_Y, z)
	return base(startCFrame) * CFrame.lookAt(here, Vector3.new(tx, here.Y, tz))
end

local function world(startCFrame, x, z, y)
	local p = base(startCFrame):PointToWorldSpace(Vector3.new(x, 0, z))
	return Vector3.new(p.X, y or SpawnArea.TOP_Y, p.Z)
end

-- World box (Y = TOP_Y) of a size.X x size.Y rectangle centred on `cf`.
local function box(cf, size)
	local lo, hi = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
	for _, x in { -size.X / 2, size.X / 2 } do
		for _, z in { -size.Y / 2, size.Y / 2 } do
			local w = cf:PointToWorldSpace(Vector3.new(x, 0, z))
			lo = Vector3.new(math.min(lo.X, w.X), 0, math.min(lo.Z, w.Z))
			hi = Vector3.new(math.max(hi.X, w.X), 0, math.max(hi.Z, w.Z))
		end
	end
	return {
		Min = Vector3.new(lo.X, SpawnArea.TOP_Y, lo.Z),
		Max = Vector3.new(hi.X, SpawnArea.TOP_Y, hi.Z),
	}
end

-- World corners (Y = TOP_Y) of the plaza floor (the plateau's box round its rim) and of the start pad.
function SpawnArea.Bounds(startCFrame)
	local c, p = SpawnArea.CENTRE, SpawnArea.PAD_CENTRE
	local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
	for a = -180, 179, 3 do
		local q = HubLayout.At(a, HubLayout.RimAt(a))
		q = Vector2.new(math.max(q.X, HubLayout.Plateau.MinX), q.Y)
		lo, hi = lo:Min(q), hi:Max(q)
	end
	local mid = (lo + hi) / 2 + c
	return {
		Area = box(base(startCFrame) * CFrame.new(mid.X, 0, mid.Y), hi - lo),
		Pad = box(base(startCFrame) * CFrame.new(p.X, 0, p.Y), Vector2.one * SpawnArea.PAD_SIZE),
	}
end

-- Where an avatar stands on the plaza: the terrace top at its centre, facing the start gate.
function SpawnArea.WalkCFrame(startCFrame)
	local c, p = SpawnArea.CENTRE, SpawnArea.PAD_CENTRE
	return facing(startCFrame, c.X, c.Y, p.X, p.Y, SpawnArea.SPAWN_TOP + SpawnArea.WALK_ROOT_HEIGHT)
end

-- The join camera (WORLD_REDESIGN_SPEC 7 "Sight line" and "Reveal", 4.3 "Join view"; numbers proposed, the draft's join_eye in
-- tools/blender/plaza/draft_spawn_layouts.py, Roblox's default third person): JOIN_CAMERA.Back studs behind the walk spawn along
-- the path and Up over its root, looking through the head (Head over the terrace top), so Race Start is ahead and the World
-- Portal ahead on the right (hub layout H1). Client/JoinCamera sets it once per join, in both worlds (CAMERA_SPEC "Join";
-- Head 5.5 since hub layout H1, owner 2026-11-30, was 4.5).
SpawnArea.JOIN_CAMERA = { Back = 12.5, Up = 5, Head = 7 } -- Head 7.0 since World Portal option A (owner 2026-12-01), was 5.5

function SpawnArea.JoinCamera(startCFrame)
	local c, p, j = SpawnArea.CENTRE, SpawnArea.PAD_CENTRE, SpawnArea.JOIN_CAMERA
	local axis = (p - c).Unit
	local eye = Vector3.new(
		c.X - axis.X * j.Back,
		SpawnArea.SPAWN_TOP + SpawnArea.WALK_ROOT_HEIGHT + j.Up,
		c.Y - axis.Y * j.Back
	)
	return base(startCFrame) * CFrame.lookAt(eye, Vector3.new(c.X, SpawnArea.SPAWN_TOP + j.Head, c.Y))
end

-- The start frame SpawnArea.Build was given, read back from its built Spawn part (no turn of its own, at CENTRE): for the
-- client, which may not have Track 1's start streamed in.
function SpawnArea.StartFromSpawn(spawnPart)
	local c = SpawnArea.CENTRE
	local p = spawnPart.CFrame:PointToWorldSpace(Vector3.new(-c.X, 0, -c.Y))
	return CFrame.new(p.X, 0, p.Z) * spawnPart.CFrame.Rotation
end

-- Spawn scatter (WORLD_REDESIGN_SPEC 4, owner 2026-11-26 "expand spawn location radius to your descretion"; lead's choice, every
-- number proposed): no avatar within Spacing studs of another at the walk spawn. Rings round it, each spot on the spawn disc
-- (radius 9.5).
SpawnArea.SCATTER = { Spacing = 3.5, Rings = { { Radius = 4, Spots = 6 }, { Radius = 8, Spots = 12 } } }

-- Where a player stands at the walk spawn `centre` (a CFrame) with other avatars at `occupied` (Vector3s): the centre when it is
-- free, else the first free spot of the rings (fixed spots; the search starts at `turn`, 0 to 1 of a lap, on each ring), else
-- the spot farthest from every avatar. Every spot keeps the centre's height and facing.
function SpawnArea.ScatterCFrame(centre, occupied, turn)
	local spacing = SpawnArea.SCATTER.Spacing
	local function nearest(cf)
		local best = math.huge
		for _, p in occupied do
			best = math.min(best, Vector2.new(p.X - cf.X, p.Z - cf.Z).Magnitude)
		end
		return best
	end
	if nearest(centre) >= spacing then
		return centre
	end
	local best, bestGap = centre, nearest(centre)
	for _, ring in SpawnArea.SCATTER.Rings do
		local first = math.floor((turn or 0) * ring.Spots)
		for j = 0, ring.Spots - 1 do
			local a = ((first + j) % ring.Spots) / ring.Spots * 2 * math.pi
			local cf = centre * CFrame.new(ring.Radius * math.cos(a), 0, ring.Radius * math.sin(a))
			local gap = nearest(cf)
			if gap >= spacing then
				return cf
			end
			if gap > bestGap then
				best, bestGap = cf, gap
			end
		end
	end
	return best
end

-- An anchored part. Decoration (collide = false) also leaves touch and query alone.
local function block(parent, name, size, cframe, color, material, collide)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	-- design doc 7: no touch events but where a touch does something (the StartPad, the world gate's touch parts set it back)
	p.CanTouch = false
	if collide == false then
		p.CanCollide = false
		p.CanQuery = false
	end
	p.Parent = parent
	return p
end

-- An octagonal slab `width` across the flats and `height` tall centred on `cframe`: 4 bars of the width by the edge
-- length, turned 45 degrees apart (their union is the octagon). Returns the 4 parts. Shared with Client/TeamUi's altars.
function SpawnArea.Octagon(parent, name, width, height, cframe, color, material, collide)
	local parts = {}
	for k = 0, 3 do
		parts[k + 1] = block(
			parent,
			name,
			Vector3.new(width, height, width * math.tan(math.pi / 8)),
			cframe * CFrame.Angles(0, k * math.pi / 4, 0),
			color,
			material,
			collide
		)
	end
	return parts
end

-- The Sakura altar (design doc 4.45, owner 2026-11-17 mockup: "one slab with a sakura logo embedded"): one octagonal
-- dark-wood slab `width` across and `height` tall standing on `cframe` (its base), a thin cyan neon rim round its top
-- edge, a soft pink glowing top and a five-petal sakura emblem inlaid in it. Shared by the plaza Team altar and the
-- Team Setup page. Returns { Slab, Rim, Top, Petals } part lists.
local SAKURA_WOOD = Color3.fromRGB(70, 42, 32)
local SAKURA_RIM = Color3.fromRGB(46, 200, 208)
local SAKURA_TOP = Color3.fromRGB(236, 104, 156)
local SAKURA_PETAL = Color3.fromRGB(255, 214, 230)
local SAKURA_HEART = Color3.fromRGB(255, 226, 150)
function SpawnArea.SakuraAltar(parent, cframe, width, height)
	local out = {}
	out.Slab = SpawnArea.Octagon(
		parent,
		"Slab",
		width,
		height,
		cframe * CFrame.new(0, height / 2, 0),
		SAKURA_WOOD,
		Enum.Material.Wood
	)
	-- The rim slab sits just under the top, so only its lip shows as a line.
	out.Rim = SpawnArea.Octagon(
		parent,
		"Rim",
		width + 0.3,
		0.2,
		cframe * CFrame.new(0, height - 0.14, 0),
		SAKURA_RIM,
		Enum.Material.Neon,
		false
	)
	out.Top = SpawnArea.Octagon(
		parent,
		"Top",
		width - 1,
		0.06,
		cframe * CFrame.new(0, height + 0.03, 0),
		SAKURA_TOP,
		Enum.Material.SmoothPlastic, -- Neon washes out to white in a ViewportFrame
		false
	)
	out.Petals = {}
	local r = width * 0.13
	for k = 0, 4 do
		local a = k * math.pi * 2 / 5
		local petal = block(
			parent,
			"Petal",
			Vector3.new(r * 0.9, 0.08, r * 1.5),
			cframe * CFrame.new(0, height + 0.08, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -r * 0.85),
			SAKURA_PETAL,
			Enum.Material.SmoothPlastic,
			false
		)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere -- an ellipse: the petal's outline
		mesh.Parent = petal
		table.insert(out.Petals, petal)
	end
	table.insert(
		out.Petals,
		block(
			parent,
			"Heart",
			Vector3.new(r * 0.5, 0.1, r * 0.5),
			cframe * CFrame.new(0, height + 0.1, 0),
			SAKURA_HEART,
			Enum.Material.SmoothPlastic,
			false
		)
	)
	return out
end

local function glow(parent, range)
	local light = Instance.new("PointLight")
	light.Color = LANTERN_GLOW
	light.Brightness = 1.2
	light.Range = range or 14
	light.Shadows = false -- local light only; the global Lighting / weather stays as it is
	light.Parent = parent
end

-- A BillboardGui of text lines { name, text, colour } over `adornee`.
local function billboard(adornee, name, lines, size, height, distance)
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	WorldLabel.Tag(gui)
	gui.Size = size
	gui.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	gui.MaxDistance = distance or LABEL_DISTANCE
	gui.LightInfluence = 0
	gui.Parent = adornee
	for i, line in lines do
		local label = Instance.new("TextLabel")
		label.Name = line[1]
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0, (i - 1) / #lines)
		label.Size = UDim2.fromScale(1, 1 / #lines)
		label.Font = UiTheme.Font
		label.TextScaled = true
		label.Text = line[2]
		label.TextColor3 = line[3] or Color3.new(1, 1, 1)
		UiTheme.Stroke(label, 2)
		label.Parent = gui
	end
	return gui
end

local function surfaceText(part, face, name, text, colour, ppsOrNil)
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = face
	if ppsOrNil then
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = ppsOrNil
	end
	gui.LightInfluence = 0
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Name = "Title"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = UiTheme.Font
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = colour
	label.Parent = gui
	return label
end

-- A ProximityPrompt on `anchor` (a part of the feature itself, so the plaza needs no extra parts). Returns anchor.
local function addPrompt(anchor, name, action, object, distance)
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action
	p.ObjectText = object
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.HoldDuration = 0
	p.MaxActivationDistance = distance or 10
	p.RequiresLineOfSight = false
	p.Parent = anchor
	return anchor
end

-- An invisible anchor carrying a ProximityPrompt.
local function prompt(parent, cframe, name, action, object, distance)
	local anchor = block(parent, "PromptAnchor", Vector3.new(1, 1, 1), cframe, PAPER, nil, false)
	anchor.Transparency = 1
	anchor.CastShadow = false
	return addPrompt(anchor, name, action, object, distance)
end

-- Where a merchant will stand (Shared/PlazaMerchants): an empty marker on `part`, in the service's frame.
local function merchantSpot(model, part, frame)
	local row = PlazaMerchants[model.Name]
	local spot = Instance.new("Attachment")
	spot.Name = "MerchantSpot"
	spot:SetAttribute("CharacterId", row.Id)
	spot.Parent = part
	spot.WorldCFrame = frame * CFrame.new(row.Feet)
end

-- The stand-ins of the uploaded stalls (Shared/PlazaPieces): plain blocks on the meshes' solid parts, read off their top views.
-- { name, size, centre, colour }; the first holds the prompt. Proposed.
local PIECE_STAND_INS = {
	SHOPStall = {
		{ "Counter", Vector3.new(9.6, 3.8, 2.6), Vector3.new(0, 1.9, -2.9), WOOD },
		{ "Deck", Vector3.new(16, 0.7, 11.6), Vector3.new(0, 0.35, 0), STONE },
		{ "BackWall", Vector3.new(12, 11, 1.4), Vector3.new(0, 5.5, 4.4), STONE },
		{ "SideWall", Vector3.new(2, 8, 5), Vector3.new(-8, 4, 1.4), STONE },
		{ "SideWall", Vector3.new(2, 8, 5), Vector3.new(8, 4, 1.4), STONE },
	},
	MarketStall = {
		{ "Counter", Vector3.new(12.6, 3.9, 2.6), Vector3.new(0, 1.95, -4), WOOD },
		{ "Deck", Vector3.new(20.6, 0.7, 10.6), Vector3.new(0, 0.35, 0), STONE },
		{ "BackWall", Vector3.new(19, 8.6, 0.6), Vector3.new(0, 4.3, 4.9), STONE },
		{ "SideWall", Vector3.new(0.6, 8.6, 4.9), Vector3.new(-9.5, 4.3, 2.45), STONE },
		{ "SideWall", Vector3.new(0.6, 8.6, 4.9), Vector3.new(9.5, 4.3, 2.45), STONE },
	},
	IndexBoard = {
		{ "Scroll", Vector3.new(12.4, 12.6, 0.8), Vector3.new(0, 6.3, 0.1), PAPER },
		{ "Deck", Vector3.new(24, 0.7, 6), Vector3.new(0, 0.35, -0.6), STONE },
		{ "Wing", Vector3.new(6, 8, 0.8), Vector3.new(-8.8, 4, 0), STONE },
		{ "Wing", Vector3.new(6, 8, 0.8), Vector3.new(8.8, 4, 0), STONE },
	},
}

-- The model's frame: an invisible Root at `f` on the floor, its LookVector the front (every hub piece, the contract)
local function root(m, f)
	local r = block(m, "Root", Vector3.one, f * CFrame.new(0, 0.5, 0), STONE, nil, false)
	r.Transparency = 1
	r.CastShadow = false
	m.PrimaryPart = r
	return r
end

-- Builds piece `key`'s stand-in in `m` at the service's frame, with its prompt, or returns nil until the piece is uploaded.
local function pieceStandIn(m, f, key, promptName, action, object, distance)
	if not PlazaPieces.Ready(key) then
		return nil
	end
	local first
	for _, row in PIECE_STAND_INS[key] do
		local part = block(m, row[1], row[2], f * CFrame.new(row[3]), row[4], Enum.Material.Slate)
		first = first or part
	end
	addPrompt(first, promptName, action, object, distance)
	root(m, f)
	merchantSpot(m, first, f)
	return first
end

-- A wooden market stall facing the spawn: counter (with the prompt), posts, a tiled roof, a cloth curtain with its sign.
-- `object` and `distance` default to the title and 10.
local function stall(parent, startCFrame, name, x, z, cloth, title, promptName, action, piece, object, distance)
	local m = Instance.new("Model")
	m.Name = name
	object, distance = object or title, distance or 10
	local f = facing(startCFrame, x, z, SpawnArea.CENTRE.X, SpawnArea.CENTRE.Y)
	if pieceStandIn(m, f, piece, promptName, action, object, distance) then
		m.Parent = parent
		return m
	end
	local counter =
		block(m, "Counter", Vector3.new(10, 3.6, 2), f * CFrame.new(0, 1.8, -2), WOOD, Enum.Material.WoodPlanks)
	for _, px in { -4.8, 4.8 } do
		block(m, "Post", Vector3.new(0.8, 9, 0.8), f * CFrame.new(px, 4.5, -3.4), DARK_WOOD, Enum.Material.Wood)
	end
	block(m, "BackWall", Vector3.new(12, 8, 0.8), f * CFrame.new(0, 4, 3), DARK_WOOD, Enum.Material.Wood)
	block(
		m,
		"Roof",
		Vector3.new(12, 0.6, 9),
		f * CFrame.new(0, 10, -0.5) * CFrame.Angles(math.rad(-12), 0, 0),
		ROOF_TILE,
		Enum.Material.Slate,
		false
	)
	local curtain = block(
		m,
		"Curtain",
		Vector3.new(9.6, 2.2, 0.2),
		f * CFrame.new(0, 7.6, -3.6),
		cloth,
		Enum.Material.Fabric,
		false
	)
	UiTheme.Stroke(surfaceText(curtain, Enum.NormalId.Front, "Sign", title, Color3.new(1, 1, 1), 25), 2)
	addPrompt(counter, promptName, action, object, distance)
	root(m, f)
	merchantSpot(m, counter, f)
	m.Parent = parent
	return m
end

-- The Race Start gate (design doc 4.43 "Sakura Dojo Hub" items 1 and 9, L3: a pagoda gate 46 wide and 38 tall just before the
-- pad, replacing the torii; WRS 4.5): two pillars either side of the 40-stud opening, the lower roof 46 wide and the upper 32,
-- a plaque. The pillars collide; the roofs and the opening are free. Its front faces the spawn. The mesh (HubPieceAssets
-- RaceStartPagoda) replaces it later.
SpawnArea.RACE_GATE = { Width = 46, Height = 38, Pillar = 3, Opening = 40, PostAhead = 4 }
local function pagodaGate(startCFrame)
	local g = SpawnArea.RACE_GATE
	local gate = Instance.new("Model")
	gate.Name = "StartGate"
	local at = hubLocal("RaceGate")
	local gf = facing(startCFrame, at.X, at.Y, SpawnArea.CENTRE.X, SpawnArea.CENTRE.Y)
	-- the pillars stand at the footprint's front (toward the spawn), so the runner lane passing behind the gate's right end
	-- clears them (WRS 4.5 "Runner lane")
	local post = (g.Opening + g.Pillar) / 2
	for _, side in { -1, 1 } do
		block(
			gate,
			"Post",
			Vector3.new(g.Pillar, 22, g.Pillar),
			gf * CFrame.new(side * post, 11, -g.PostAhead),
			VERMILION
		)
	end
	block(gate, "Beam", Vector3.new(g.Width, 1.6, 2.4), gf * CFrame.new(0, 19, 0), VERMILION, nil, false)
	block(
		gate,
		"Roof",
		Vector3.new(g.Width, 1.4, 3),
		gf * CFrame.new(0, 22.4, 0),
		ROOF_TILE,
		Enum.Material.Slate,
		false
	)
	block(gate, "Tower", Vector3.new(24, 9, 2.4), gf * CFrame.new(0, 27.6, 0), VERMILION, nil, false)
	block(
		gate,
		"UpperRoof",
		Vector3.new(32, 1.4, 3),
		gf * CFrame.new(0, g.Height - 0.7, 0),
		ROOF_TILE,
		Enum.Material.Slate,
		false
	)
	local plaque = block(gate, "Plaque", Vector3.new(6, 3, 0.6), gf * CFrame.new(0, 16, -1.5), BLACK, nil, false)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		surfaceText(plaque, face, "Plaque" .. face.Name, "RUN", Color3.fromRGB(255, 214, 90))
	end
	root(gate, gf)
	return gate
end

-- The Sidekick summon altar (design doc 4.36), plain Parts so it adds nothing to load, an original design: three
-- octagonal stone tiers with steps on the path side, 4 dark pillars with gold caps, a neon ring on the top tier and a
-- vertical gold halo facing the path. Its prompt is the old stall's (Client/PlazaPrompts opens the summon page, which
-- shows the rebirth lock); Client/SidekickAltarView shows the rotation's Mythic at the ModelSpot attachment.
-- The uploaded altars' stand-ins (Shared/PlazaPieces): their tiers, steps and the stand the model is on, at the drafts' sizes
-- (tools/blender/plaza/draft_altar.py); the meshes do not collide. `f`: the floor at its centre, -Z the front.
local ALTAR_STAIRS = { GreatLotus = 11, TwinRoof = 18 } -- width
local function pieceAltar(m, f, piece)
	m:SetAttribute("Look", piece.Look)
	local function disc(name, height, radius, y, z)
		local p = block(
			m,
			name,
			Vector3.new(height, radius * 2, radius * 2),
			f * CFrame.new(0, y + height / 2, z or 0) * CFrame.Angles(0, 0, math.rad(90)),
			ALTAR_STONE,
			Enum.Material.Slate
		)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	local function slab(name, size, x, y, z)
		return block(m, name, size, f * CFrame.new(x, y + size.Y / 2, z), ALTAR_STONE, Enum.Material.Slate)
	end
	local rise, fronts, last
	if piece.Look == "GreatLotus" then
		rise, fronts = 1.2, { -18.4, -16, -12.6 }
		for i, radius in { 18.4, 16, 12.6 } do
			last = disc("Tier", rise, radius, (i - 1) * rise)
		end
		disc("Stand", piece.Stand - 3.6, 6, 3.6)
	else
		rise, fronts = 1.4, { -16, -13, -10.2 }
		-- each deck: its full width between the cut corners, and the front strip between them
		for i, row in { { 33.4, 19.2 }, { 32.2, 18.4 }, { 31, 17.6 } } do
			local half, front, back = row[1], fronts[i], row[2]
			local y = (i - 1) * rise
			local from, to = front + 9, back - 6
			last = slab("Tier", Vector3.new(half * 2, rise, to - from), 0, y, (from + to) / 2)
			slab("Front", Vector3.new((half - 9) * 2, rise, 9), 0, y, front + 4.5)
			slab("Back", Vector3.new((half - 6) * 2, rise, 6), 0, y, back - 3)
		end
		disc("Stand", piece.Stand - 4.2, 7, 4.2, -piece.Ahead)
		for _, x in { -24, 24 } do -- the two pagodas
			slab("Tower", Vector3.new(9, 12, 10), x, 4.2, 7.5)
		end
	end
	for i, front in fronts do -- a half step before each tier's front
		slab("Step", Vector3.new(ALTAR_STAIRS[piece.Look], rise / 2, 1.2), 0, (i - 1) * rise, front - 0.6)
	end
	local function spot(name, cf)
		local at = Instance.new("Attachment")
		at.Name = name
		at.Parent = last
		at.WorldCFrame = cf
	end
	spot("ModelSpot", f * CFrame.new(0, piece.Stand + piece.ModelSize / 2, -piece.Ahead))
	-- no LockSpot: the altar's locked look is scrapped (Sakura Dojo Hub item 5); a player below rebirth 2 is told so
	-- (Server/HubPrompts)
	glow(last, 20)
	-- the prompt's own part, in front of the model's stand, low enough that the court floor in front of the tiers reaches it
	m.PrimaryPart = prompt(
		m,
		f * CFrame.new(0, ALTAR_PROMPT_UP, -4.9),
		"OpenSidekicks",
		"Summon",
		"SIDEKICKS",
		ALTAR_PROMPT_DISTANCE
	)
	return m
end

local function altar(startCFrame)
	local m = Instance.new("Model")
	m.Name = "SidekickAltar"
	-- at the centre of the sunken court behind the spawn, on its floor (Sakura Dojo Hub item 5, altar README "on the court floor
	-- 4 studs below the plaza")
	local at = hubLocal("AltarCourt")
	local af = facing(startCFrame, at.X, at.Y, SpawnArea.CENTRE.X, SpawnArea.CENTRE.Y, 0)
	local top = SpawnArea.TOP_Y - HubLayout.Court.Sunken
	local piece = PlazaPieces.Altar()
	if piece then
		return pieceAltar(m, af * CFrame.new(0, top, 0), piece)
	end
	local h, side = ALTAR_TIER_HEIGHT, math.tan(math.pi / 8)
	local topPart
	for i, width in ALTAR_TIERS do
		local tierY = top + (i - 1) * h
		-- An octagon is 4 bars of its width by its edge length, turned 45 degrees apart
		for k = 0, 3 do
			local bar = block(
				m,
				"Tier" .. i,
				Vector3.new(width, h, width * side),
				af * CFrame.new(0, tierY + h / 2, 0) * CFrame.Angles(0, k * math.pi / 4, 0),
				i == 2 and STONE or ALTAR_STONE,
				Enum.Material.Slate
			)
			if i == #ALTAR_TIERS and k == 0 then
				topPart = bar
			end
		end
		-- A half step in front of the tier's path-side flat (its front is -Z)
		block(
			m,
			"Step",
			Vector3.new(width * side, h / 2, 2),
			af * CFrame.new(0, tierY + h / 4, -width / 2 - 1),
			ALTAR_STONE,
			Enum.Material.Slate
		)
	end
	local deck = top + #ALTAR_TIERS * h
	local r = ALTAR_PILLAR_RADIUS
	for k = 0, 3 do
		local spot = af * CFrame.Angles(0, math.pi / 4 + k * math.pi / 2, 0) * CFrame.new(0, 0, -r)
		block(
			m,
			"Pillar",
			Vector3.new(1.6, ALTAR_PILLAR_HEIGHT, 1.6),
			spot * CFrame.new(0, deck + ALTAR_PILLAR_HEIGHT / 2, 0),
			ALTAR_DARK,
			Enum.Material.Basalt
		)
		block(
			m,
			"Cap",
			Vector3.new(2.3, 0.8, 2.3),
			spot * CFrame.new(0, deck + ALTAR_PILLAR_HEIGHT + 0.4, 0),
			ALTAR_GOLD,
			Enum.Material.Metal,
			false
		)
	end
	local ringApothem = ALTAR_TIERS[#ALTAR_TIERS] / 2 - 2.4
	for k = 0, 7 do
		local seg = block(
			m,
			"Ring",
			Vector3.new(2 * ringApothem * side + 0.4, 0.1, 0.5),
			af * CFrame.Angles(0, k * math.pi / 4, 0) * CFrame.new(0, deck + 0.05, -ringApothem),
			ALTAR_NEON,
			Enum.Material.Neon,
			false
		)
		seg.CastShadow = false
	end
	local haloY, segments = deck + ALTAR_HALO_HEIGHT, 20
	for i = 0, segments - 1 do
		local a = i * 2 * math.pi / segments
		local seg = block(
			m,
			"Halo",
			Vector3.new(2 * ALTAR_HALO_RADIUS * math.tan(math.pi / segments) + 0.1, 0.5, 0.5),
			af
				* CFrame.new(0, haloY, 0)
				* CFrame.Angles(0, 0, a)
				* CFrame.new(ALTAR_HALO_RADIUS, 0, 0)
				* CFrame.Angles(0, 0, math.pi / 2),
			ALTAR_GOLD,
			Enum.Material.Neon,
			false
		)
		seg.CastShadow = false
	end
	local modelSpot = Instance.new("Attachment")
	modelSpot.Name = "ModelSpot"
	modelSpot.Parent = topPart
	modelSpot.WorldCFrame = af * CFrame.new(0, haloY, 0) -- -Z faces the path
	glow(topPart, 20)
	m.PrimaryPart = addPrompt(topPart, "OpenSidekicks", "Summon", "SIDEKICKS", ALTAR_PROMPT_DISTANCE)
	return m
end

-- The world gate (design doc 4.47, docs/WORLD2_SPEC.md "Gate"): an original rift ring about 41 degrees right of the spawn's view of
-- Race Start (hub layout H1, WORLD_REDESIGN_SPEC 4.4, owner 2026-11-30: plaza (-70.51, 2.70), proposed, moved after the Studio
-- check so its shards stay over the floor; first H1 build (-71.4, 18.6); was L5's (-40, 110) on the left, before that hub-local
-- (194, -176)), clear of the deck and the path, facing the spawn (front (0.9993, -0.0383)); the same spot in both worlds. In World 1 it leads to World 2 and is locked (chains, a padlock plate, a
-- solid barrier, "COMING SOON") until WorldConfig.GATE_OPEN; admins use /world2. In World 2 it is open and leads back to
-- World 1: its Portal part (tag WorldGate, attribute TargetWorld) sends a runner on touch (Server/WorldTravel). Sizes and
-- colours proposed.
-- Sakura Dojo Hub remodel draft 4 (owner 2026-12-02, "B1, L1, keep in view, approved"; design doc 4.43 item 13): on the
-- Boss terrace's old spot -40 / 112, facing the spawn up its road, whole in the join view (Shared/HubLayout
-- Positions.WorldPortal (-13.88, 111.14), Front). Was draft 3's -67 / 128 (43.5, 120.4) turned 30 left, before that option
-- A's +26 / 72 (hub-local (49.1, -59.09)), before that hub-local (47.49, -77.30).
SpawnArea.WORLD_GATE_POS = HubLayout.Positions.WorldPortal + SpawnArea.CENTRE -- hub-local (x, z)
SpawnArea.WORLD_GATE_TAG = "WorldGate"
local RING_RADIUS = 11
local RING_SEGMENTS = 16
-- The gate label (WORLD_REDESIGN_SPEC 4.4 "Gate label", proposed 2026-11-30): it hangs 3 studs up and 16 studs toward the
-- spawn from the Portal's centre, in front of the roof so the roof never hides it, sized in studs (16 x 5). Up was 15: on the
-- Sakura Dojo Hub's terrace (6 higher, farther out) 3 keeps it clear of the RACE START header in the join view (lead's
-- build, proposed).
local GATE_LABEL_UP, GATE_LABEL_OUT = 3, 16
local GATE_LABEL_SIZE = UDim2.fromScale(16, 5) -- UDim2.new(16, 0, 5, 0): 16 x 5 studs on a BillboardGui

-- The label on an Attachment on `portal`. `f` is the gate's frame (-Z toward the spawn); the spot is taken in it so a turned
-- Portal (the ring's cylinder) hangs it the same way.
local function gateLabel(portal, f, target, locked)
	local spot = portal.CFrame.Position + f:VectorToWorldSpace(Vector3.new(0, GATE_LABEL_UP, -GATE_LABEL_OUT))
	local at = Instance.new("Attachment")
	at.Name = "LabelAnchor"
	at.CFrame = CFrame.new(portal.CFrame:PointToObjectSpace(spot))
	at.Parent = portal
	local gui = billboard(at, "Label", {
		{ "Title", target == 2 and "WORLD 2" or "WORLD 1", Color3.fromRGB(235, 220, 255) },
		{ "State", locked and "COMING SOON" or "ENTER", Color3.fromRGB(255, 214, 90) },
	}, GATE_LABEL_SIZE, 0, LABEL_DISTANCE)
	gui.Adornee = at
	return gui
end

-- The uploaded gatehouse's stand-in (Shared/PlazaPieces, draft_gate.py B): dais, two jamb walls and a lintel round a doorway 17.2 wide
-- and 24.2 high, its touch part filling the doorway from a runner's feet, the label in front of the roof (gateLabel).
local function pieceGate(m, f, target, locked, swirl)
	-- no dais of its own: the terrace is its base (L6)
	for _, side in { -1, 1 } do
		block(m, "Jamb", Vector3.new(7.6, 26, 4), f * CFrame.new(side * 12.4, 13, 0), DARK_WOOD, Enum.Material.Wood)
	end
	-- 3 deep (was 5): the terrace puts the gate 2 studs from x -92 (WRS 4.5)
	block(m, "Lintel", Vector3.new(34, 4, 3), f * CFrame.new(0, 28, 0), ROOF_TILE, Enum.Material.Slate, false)
	local portal =
		block(m, "Portal", Vector3.new(16.6, 23, 1), f * CFrame.new(0, 12.7, 0), swirl, Enum.Material.Neon, false)
	portal.Transparency = locked and 0 or 0.25
	portal:SetAttribute("TargetWorld", target)
	portal:SetAttribute("Locked", locked)
	if locked then
		portal.Color = Color3.fromRGB(74, 34, 144)
		portal.Material = Enum.Material.SmoothPlastic
		local wall = block(m, "Barrier", Vector3.new(17.2, 24.2, 1), f * CFrame.new(0, 12.1, -0.6), BLACK)
		wall.Transparency = 1
		wall.CanTouch = true -- touching it tells the player why (Server/WorldTravel: "COMING SOON")
		wall:SetAttribute("TargetWorld", target)
		wall:SetAttribute("Locked", true)
		CollectionService:AddTag(wall, SpawnArea.WORLD_GATE_TAG)
	else
		portal.CanTouch = true
		CollectionService:AddTag(portal, SpawnArea.WORLD_GATE_TAG)
	end
	local light = Instance.new("PointLight")
	light.Color = swirl
	light.Brightness = 2
	light.Range = 24
	light.Shadows = false
	light.Parent = portal
	gateLabel(portal, f, target, locked)
	m.PrimaryPart = portal
	return m
end

local function worldGate(startCFrame)
	local target = WorldConfig.Id == 1 and 2 or 1
	local locked = target == 2 and not WorldConfig.GATE_OPEN
	local swirl = target == 2 and Color3.fromRGB(150, 70, 255) or Color3.fromRGB(70, 210, 255)
	local m = Instance.new("Model")
	m.Name = "WorldGate"
	local pos = SpawnArea.WORLD_GATE_POS
	-- on the terrace's top (HubLayout.GateBase)
	-- facing the spawn turned by its Yaw (none since remodel draft 4)
	local front = HubLayout.Front("WorldPortal")
	local f = facing(startCFrame, pos.X, pos.Y, pos.X + front.X, pos.Y + front.Y, HubLayout.GateBase.WorldPortal)
	if PlazaPieces.GateReady(locked) then
		return pieceGate(m, f, target, locked, swirl)
	end
	local centre = f * CFrame.new(0, RING_RADIUS + 3, 0)
	-- two leaning obsidian monoliths (the terrace is the dais)
	for _, side in { -1, 1 } do
		block(
			m,
			"Monolith",
			Vector3.new(3.4, RING_RADIUS * 2 + 8, 4),
			f * CFrame.new(side * (RING_RADIUS + 3.5), RING_RADIUS + 4, 0) * CFrame.Angles(0, 0, math.rad(side * 6)),
			BLACK,
			Enum.Material.Basalt
		)
	end
	-- The ring: stone segments with a neon inner lip
	for i = 0, RING_SEGMENTS - 1 do
		local a = i / RING_SEGMENTS * math.pi * 2
		local seg = centre * CFrame.Angles(0, 0, a) * CFrame.new(0, RING_RADIUS, 0)
		local len = 2 * math.pi * RING_RADIUS / RING_SEGMENTS + 0.6
		block(m, "Ring", Vector3.new(len, 2.4, 3), seg, Color3.fromRGB(70, 64, 80), Enum.Material.Slate, false)
		block(m, "RingGlow", Vector3.new(len, 0.4, 3.2), seg * CFrame.new(0, -1.3, 0), swirl, Enum.Material.Neon, false)
	end
	-- The portal face
	local portal = block(
		m,
		"Portal",
		Vector3.new(0.4, RING_RADIUS * 2 - 1.5, RING_RADIUS * 2 - 1.5),
		centre * CFrame.Angles(0, math.rad(90), 0),
		swirl,
		Enum.Material.Neon,
		false
	)
	portal.Shape = Enum.PartType.Cylinder
	portal.Transparency = locked and 0 or 0.25
	if locked then
		portal.Color = Color3.fromRGB(74, 34, 144) -- dim, sealed: the chains read in front of it (Blender draft)
		portal.Material = Enum.Material.SmoothPlastic
	end
	portal:SetAttribute("TargetWorld", target)
	portal:SetAttribute("Locked", locked)
	if not locked then
		portal.CanTouch = true
		CollectionService:AddTag(portal, SpawnArea.WORLD_GATE_TAG)
	end
	if locked then
		-- Crossed chains and a padlock plate; an invisible wall so nobody walks into the ring
		for _, tilt in { 40, -40 } do
			block(
				m,
				"Chain",
				Vector3.new(RING_RADIUS * 2.1, 1.4, 1.4),
				centre * CFrame.new(0, 0, -1.2) * CFrame.Angles(0, 0, math.rad(tilt)),
				Color3.fromRGB(120, 116, 110),
				Enum.Material.DiamondPlate,
				false
			)
		end
		local lock = block(
			m,
			"Padlock",
			Vector3.new(5, 5.6, 1.8),
			centre * CFrame.new(0, -0.8, -2.2),
			Color3.fromRGB(214, 168, 60),
			Enum.Material.Metal,
			false
		)
		block(
			m,
			"Shackle",
			Vector3.new(3.2, 3, 1),
			lock.CFrame * CFrame.new(0, 3.8, 0),
			Color3.fromRGB(150, 150, 150),
			Enum.Material.Metal,
			false
		)
		local wall = block(
			m,
			"Barrier",
			Vector3.new(RING_RADIUS * 2 + 4, RING_RADIUS * 2 + 6, 1),
			f * CFrame.new(0, RING_RADIUS + 3, 0),
			BLACK
		)
		wall.Transparency = 1
		wall.CanTouch = true -- touching it tells the player why (Server/WorldTravel: "COMING SOON")
		wall:SetAttribute("TargetWorld", target)
		wall:SetAttribute("Locked", true)
		CollectionService:AddTag(wall, SpawnArea.WORLD_GATE_TAG)
	end
	local light = Instance.new("PointLight")
	light.Color = swirl
	light.Brightness = 2
	light.Range = 24
	light.Shadows = false
	light.Parent = portal
	gateLabel(portal, f, target, locked)
	m.PrimaryPart = portal
	return m
end
SpawnArea.WorldGate = worldGate

-- The boss gate's plain stand-in (WORLD_REDESIGN_SPEC 4.2; place, prompt and mesh slots in Shared/BossGateConfig): a stepped
-- dais, two spires and a stone ring round shut doors (closed) or a fire (open), in draft A's box. Built closed. Nobody walks
-- through: its prompt opens the Bosses popup (Client/BossEventUi). Sizes and colours proposed.
local BOSS_RING = Color3.fromRGB(138, 58, 50)
local BOSS_DARK, BOSS_FIRE = Color3.fromRGB(46, 40, 41), Color3.fromRGB(255, 122, 30)
local BOSS_CENTRE, BOSS_OPENING = 13.4, 8.8 -- the opening's centre height and radius (draft_boss_gate.py C, RI)

local function bossGate(startCFrame)
	local m = Instance.new("Model")
	m.Name = "BossGate"
	local c, pos = SpawnArea.CENTRE, BossGateConfig.POS
	-- on its terrace's platform (Sakura Dojo Hub item 8): the terrace is its base, so it has no steps of its own
	local f = facing(startCFrame, pos.X + c.X, pos.Y + c.Y, c.X, c.Y, HubLayout.GateBase.BossGate)
	for _, side in { -1, 1 } do
		block(
			m,
			"Spire",
			Vector3.new(4, 26, 5),
			f * CFrame.new(side * 13.4, 15, 0) * CFrame.Angles(0, 0, math.rad(side * 3)),
			BOSS_DARK,
			Enum.Material.Basalt
		)
	end
	local centre = f * CFrame.new(0, BOSS_CENTRE, 0)
	local segments, ringRadius = 16, BOSS_OPENING + 1.5
	for i = 0, segments - 1 do
		block(
			m,
			"Ring",
			Vector3.new(2 * ringRadius * math.tan(math.pi / segments) + 0.8, 3, 4),
			centre * CFrame.Angles(0, 0, i / segments * 2 * math.pi) * CFrame.new(0, ringRadius, 0),
			BOSS_RING,
			Enum.Material.Slate,
			i == 0 or i > segments / 2 -- the top half is out of reach
		)
	end
	for _, side in { -1, 1 } do
		local door = block(
			m,
			"Door",
			Vector3.new(BOSS_OPENING, BOSS_OPENING * 2, 1.6),
			centre * CFrame.new(side * BOSS_OPENING / 2, 0, 0),
			BOSS_DARK,
			Enum.Material.Metal
		)
		CollectionService:AddTag(door, BossGateConfig.CLOSED_TAG)
	end
	local fire = block(
		m,
		"Fire",
		Vector3.new(1.4, BOSS_OPENING * 2, BOSS_OPENING * 2),
		centre * CFrame.Angles(0, math.rad(90), 0),
		BOSS_FIRE,
		Enum.Material.Neon,
		false
	)
	fire.Shape = Enum.PartType.Cylinder
	fire.Transparency = 1
	fire.CastShadow = false
	CollectionService:AddTag(fire, BossGateConfig.OPEN_TAG)
	-- The model's frame, at the spot's centre on the floor; the prompt stands in front of the gate
	root(m, f)
	local at = BossGateConfig.PROMPT_OFFSET
	prompt(
		m,
		f * CFrame.new(at.X, 3, -at.Y),
		BossGateConfig.PROMPT,
		"Bosses",
		"BOSS GATE",
		BossGateConfig.PROMPT_DISTANCE
	)
	return m
end
SpawnArea.BossGate = bossGate

-- A box part from (t0..t1 along `dir`, a0..a1 across) in world plan coordinates (the spawn at (0, 0)), top at `top`.
local function planBox(parent, name, frame, dir, t0, t1, a0, a1, top, depth, colour, material)
	local across = Vector2.new(-dir.Y, dir.X)
	local mid = dir * ((t0 + t1) / 2) + across * ((a0 + a1) / 2) + SpawnArea.CENTRE
	local at = Vector3.new(mid.X, top - depth / 2, mid.Y)
	return block(
		parent,
		name,
		Vector3.new(a1 - a0, depth, t1 - t0),
		frame * CFrame.lookAt(at, at + Vector3.new(dir.X, 0, dir.Y)),
		colour,
		material
	)
end

-- This world's table of Shared/HubRemodel (remodel draft 3, owner 2026-12-02, design doc 4.43 item 12; generated by
-- tools/blender/plaza/remodel_sakura_hub.py), or nil until it exists: then the plateau keeps its paved floor
function SpawnArea.Remodel()
	local m = script.Parent:FindFirstChild("HubRemodel")
	local ok, t = pcall(function()
		return m and require(m)
	end)
	local w = ok and type(t) == "table" and t[WorldConfig.Id == 2 and 2 or 1] or nil
	return type(w) == "table" and w or nil
end

-- The plateau's collision stand-ins (WRS 4.5 Ground; Server/PlazaDressing lays the HubFloor mesh FLOOR_LIFT over them): one
-- floor, top TOP_Y, out to the rim (Shared/HubLayout.RimAt) and no further west than Plateau.MinX, with the sunken court and
-- the koi pond (remodel draft 3) left open. Radial boxes SECTOR degrees wide whose outer corners stand on the rim; where one
-- crosses a hole it is cut in strips COURT_STRIP wide round the hole's circle (the court's COURT_CUT). With remodel draft 3
-- the floor is the garden's lawn (the Terrain's Grass colour; the paths are Server/HubPaths' parts on it) and no paving mesh
-- covers it; without it, paving.
SpawnArea.FLOOR = { Sector = 3, Inner = 8, CourtCut = 52, CourtStrip = 1, Lift = 0.05, PondCut = 0.5 }
SpawnArea.GRASS = Color3.fromHex("5DA04A") -- Server/TerrainBuilder.PALETTE Grass: the mounds' Terrain matches the floor
local function plateauFloor(model, frame, remodel)
	local F = SpawnArea.FLOOR
	local holes = { { At = HubLayout.Positions.AltarCourt, R = F.CourtCut } }
	-- the koi pond: its ellipse (HubLayout.PondShape) grown by POND_CUT, so no floor part covers its ends
	local pond = remodel and HubLayout.PondShape(remodel.Pond) or nil
	if pond and pond.a > 0 and pond.b > 0 then
		local grow = SpawnArea.FLOOR.PondCut
		table.insert(holes, { At = pond.C, R = math.max(pond.a, pond.b) + grow, Pond = pond, Grow = grow })
	end
	-- the garden's lawn: one colour, the Terrain's Grass (Server/TerrainBuilder.PALETTE), so the radial floor parts show no
	-- seams (F4) and the Terrain mounds meet the floor without one (Terrain colours are one per material for the place, and
	-- Track 1's grass shares it); the variation is the mounds', terraces' and dressing's
	local lawn = remodel ~= nil
	local minX = HubLayout.Plateau.MinX + 0.05
	local n = 0
	local function part(dir, t0, t1, a0, a1)
		if t1 - t0 < 0.05 or a1 - a0 < 0.05 then
			return
		end
		n += 1
		local p = planBox(
			model,
			"Floor" .. n,
			frame,
			dir,
			t0,
			t1,
			a0,
			a1,
			SpawnArea.TOP_Y,
			THICKNESS,
			PAVING,
			Enum.Material.Pavement
		)
		p.TopSurface = Enum.SurfaceType.Smooth
		if lawn then
			p.Color = SpawnArea.GRASS
			p.Material = Enum.Material.Grass
		end
	end
	for a0 = -180, 180 - F.Sector, F.Sector do
		local mid = a0 + F.Sector / 2
		local rim = math.huge
		for a = a0 - 0.5, a0 + F.Sector + 0.5, 0.5 do
			rim = math.min(rim, HubLayout.RimAt(a))
		end
		local dir = HubLayout.At(mid, 1)
		local across = Vector2.new(-dir.Y, dir.X)
		local hw = rim * math.tan(math.rad(F.Sector / 2 + 0.1))
		local t1 = math.sqrt(rim * rim - hw * hw)
		-- no corner west of MinX
		if dir.X < 0 then
			for _, sgn in { -1, 1 } do
				local ax = across.X * sgn * hw
				t1 = math.min(t1, (minX - ax) / dir.X)
			end
		end
		local near = {}
		for _, h in holes do
			local ct, ca = h.At:Dot(dir), h.At:Dot(across)
			if not (math.abs(ca) > h.R + hw or ct + h.R < F.Inner or ct - h.R > t1) then
				table.insert(near, { T = ct, A = ca, R = h.R, Pond = h.Pond, Grow = h.Grow })
			end
		end
		if #near == 0 then
			part(dir, F.Inner, t1, -hw, hw)
		else
			local strips = math.ceil(2 * hw / F.CourtStrip)
			for k = 0, strips - 1 do
				local u0 = -hw + 2 * hw * k / strips
				local u1 = -hw + 2 * hw * (k + 1) / strips
				-- the strip's open stretches: [Inner, t1] less every hole's chord over it
				local cuts = {}
				for _, h in near do
					if h.Pond then
						-- the ellipse's chords across the strip's width, joined (sampled every ~0.25 stud)
						local lo, hi = math.huge, -math.huge
						for q = 0, 4 do
							local c0, c1 = HubLayout.PondChord(h.Pond, across * (u0 + (u1 - u0) * q / 4), dir, h.Grow)
							if c0 then
								lo, hi = math.min(lo, c0), math.max(hi, c1)
							end
						end
						if hi > lo then
							table.insert(cuts, { lo, hi })
						end
					else
						local m = (h.A >= u0 and h.A <= u1) and 0 or math.min(math.abs(u0 - h.A), math.abs(u1 - h.A))
						if m < h.R then
							local half = math.sqrt(h.R * h.R - m * m)
							table.insert(cuts, { h.T - half, h.T + half })
						end
					end
				end
				table.sort(cuts, function(x, y)
					return x[1] < y[1]
				end)
				local from = F.Inner
				for _, cut in cuts do
					part(dir, from, math.min(t1, cut[1]), u0, u1)
					from = math.max(from, cut[2])
				end
				part(dir, from, t1, u0, u1)
			end
		end
	end
end

-- The red carpet (item 1): from the spawn terrace to the Race Start gate's front, 14 wide, along the path. Scenery over the
-- paving (no collision).
local function carpet(startCFrame)
	local m = Instance.new("Model")
	m.Name = "Carpet"
	local at, size = hubLocal("Carpet"), HubLayout.Sizes.Carpet
	local f = facing(startCFrame, at.X, at.Y, SpawnArea.PAD_CENTRE.X, SpawnArea.PAD_CENTRE.Y)
	local run = block(
		m,
		"CarpetRun",
		Vector3.new(size.X, 0.06, size.Y),
		f * CFrame.new(0, 0.04, 0),
		CARPET_RED,
		Enum.Material.Fabric,
		false
	)
	run.CastShadow = false
	for _, side in { -1, 1 } do
		block(
			m,
			"CarpetEdge",
			Vector3.new(0.5, 0.08, size.Y),
			f * CFrame.new(side * (size.X / 2 - 0.25), 0.05, 0),
			ALTAR_GOLD,
			Enum.Material.Fabric,
			false
		).CastShadow =
			false
	end
	root(m, f)
	return m
end

-- A sakura island (item 7): a round planter, a small tree (HubLayout.IslandTree tall; it stands in the join view's line to the
-- World Portal). Canopy and planter are scenery; the trunk collides.
local function island(startCFrame, name, key)
	local m = Instance.new("Model")
	m.Name = name
	local at, r, tall = hubLocal(key), HubLayout.IslandRadius, HubLayout.IslandTree
	local f = facing(startCFrame, at.X, at.Y, SpawnArea.CENTRE.X, SpawnArea.CENTRE.Y)
	local planter = block(
		m,
		"Planter",
		Vector3.new(0.8, r * 2, r * 2),
		f * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, math.rad(90)),
		STONE,
		Enum.Material.Slate,
		false -- a low rim: scenery (the trunk collides), so the runner lane may pass close in front of the stairs
	)
	planter.Shape = Enum.PartType.Cylinder
	local trunk = block(
		m,
		"Trunk",
		Vector3.new(tall * 0.55, 1.4, 1.4),
		f * CFrame.new(0, 0.8 + tall * 0.275, 0) * CFrame.Angles(0, 0, math.rad(90)),
		DARK_WOOD,
		Enum.Material.Wood
	)
	trunk.Shape = Enum.PartType.Cylinder
	local canopy = block(
		m,
		"Canopy",
		Vector3.one * tall * 0.5,
		f * CFrame.new(0, 0.8 + tall * 0.75, 0),
		SAKURA_PINK,
		Enum.Material.SmoothPlastic,
		false
	)
	canopy.Shape = Enum.PartType.Ball
	root(m, f)
	return m
end

-- A raised terrace (L6: the Boss Gate's and the World Portal's): the platform HubLayout.TerraceTop(key) over the floor on its
-- whole footprint HubLayout.Sizes[key], centred on its spot and facing HubLayout.Front(key), a flight of Stair parts out in front.
local function terrace(startCFrame, name, key)
	local T, size = HubLayout.Terrace, HubLayout.Sizes[key]
	local m = Instance.new("Model")
	m.Name = name
	local at = hubLocal(key)
	local front = HubLayout.Front(key) -- toward the spawn, turned by its Yaw
	local f = facing(startCFrame, at.X, at.Y, at.X + front.X, at.Y + front.Y, 0)
	local bottom = SpawnArea.TOP_Y - THICKNESS
	local steps = HubLayout.TerraceSteps(key)
	local top = SpawnArea.TOP_Y + HubLayout.TerraceTop(key)
	block(
		m,
		"Platform",
		Vector3.new(size.X, top - bottom, size.Y),
		f * CFrame.new(0, (top + bottom) / 2, 0),
		STONE,
		Enum.Material.Slate
	)
	-- the stairs out in front, the top step against the platform
	for i = 1, steps do
		local stepTop = SpawnArea.TOP_Y + i * T.StepRise
		local z = -size.Y / 2 - (steps - i + 0.5) * T.StepRun
		block(
			m,
			"Stair",
			Vector3.new(T.StairWidth[key], stepTop - bottom, T.StepRun),
			f * CFrame.new(0, (stepTop + bottom) / 2, z),
			STONE,
			Enum.Material.Slate
		)
	end
	root(m, f * CFrame.new(0, SpawnArea.TOP_Y, 0))
	return m
end

-- The sunken Summon altar court behind the spawn (item 5, A1-A4, HubLayout.Court): a paved floor Floor across Sunken under the
-- plaza, a retaining wall to the plaza's height out to the coping (Rim across), open on the spawn side where Stairs-wide
-- stairs (steps under 1 stud) come down from the plateau. The altar stands at its centre on the floor.
local COURT_STEPS = { 0.6, -0.2, -1.0, -1.8, -2.6 } -- stair tops from the plateau down (proposed)
local COURT_STEP_RUN = 2
local function altarCourt(startCFrame)
	local C = HubLayout.Court
	local m = Instance.new("Model")
	m.Name = "AltarCourt"
	local at = hubLocal("AltarCourt")
	local f = facing(startCFrame, at.X, at.Y, SpawnArea.CENTRE.X, SpawnArea.CENTRE.Y, 0)
	local floorTop = SpawnArea.TOP_Y - C.Sunken
	SpawnArea.Octagon(
		m,
		"CourtFloor",
		C.Floor,
		1,
		f * CFrame.new(0, floorTop - 0.5, 0),
		ALTAR_STONE,
		Enum.Material.Slate
	)
	local inner, outer = C.Floor / 2, C.Rim / 2
	local wallR = (inner + outer) / 2
	local opening = math.asin((C.Stairs / 2 + 1) / wallR)
	local segments = 36
	for k = 0, segments - 1 do
		local a = (k + 0.5) / segments * 2 * math.pi -- 0 is the front (-Z, toward the spawn)
		local off = math.abs(((a + math.pi) % (2 * math.pi)) - math.pi)
		if off > opening then
			block(
				m,
				"CourtWall",
				Vector3.new(2 * wallR * math.tan(math.pi / segments) + 0.2, SpawnArea.TOP_Y - floorTop, outer - inner),
				f * CFrame.Angles(0, -a, 0) * CFrame.new(0, (SpawnArea.TOP_Y + floorTop) / 2, -wallR),
				ALTAR_STONE,
				Enum.Material.Slate
			)
		end
	end
	for i, stepTop in COURT_STEPS do
		local z = -(outer - (i - 0.5) * COURT_STEP_RUN)
		block(
			m,
			"Stair",
			Vector3.new(C.Stairs, stepTop - (floorTop - 0.5), COURT_STEP_RUN),
			f * CFrame.new(0, (stepTop + floorTop - 0.5) / 2, z),
			ALTAR_STONE,
			Enum.Material.Slate
		)
	end
	root(m, f * CFrame.new(0, SpawnArea.TOP_Y, 0))
	return m
end

-- The gate ring round the Summon altar court (remodel draft 3, owner 2026-12-02, design doc 4.43 item 12; WRS 4.5 "Altar gate
-- ring"; assets/hub_pieces/altar_gates/notes.md, final): Model AltarGates (its root at the court centre facing the spawn) with
-- Main, Side090, Side180, Side270 (roots at the gates, facing out) and Wall: plain stand-ins Server/PlazaDressing hides once
-- the meshes load (AltarGate_Main, AltarGate_Side three times, AltarGates_Wall, AltarGates_Sakura), keeping their collision:
-- the gates' posts and the wall as simple boxes; the main gate's three bays, the side torii's openings and the wall's openings
-- stay walkable. Court-local frame as notes.md: bearing 0 toward the spawn, +90 the court-local +X (the spawn's left); a
-- bearing-b point at r is (r sin b, -r cos b), in the court's frame f (facing the spawn, -Z toward it) (-r sin b, -r cos b).
-- The wall as re-exported (2026-12-02): open from 124.7 to 149.5 and from 199.8 to 250.0 degrees, where the runner lane
-- crosses the ring (the mesh is open there too; owner question in docs/OWNER_QUESTIONS.md), and the 9-wide gaps at 55 and
-- 305; a wall box that would still come near the lane is left out.
SpawnArea.ALTAR_GATES = {
	Main = { Dist = 64, Clear = 39, Post = 4, WingEnd = 35.2, WingPost = 3, Depth = 3, Height = 36, WingHeight = 15 },
	Side = { Bearings = { 90, 180, 270 }, Dist = 63, Clear = 13.9, Post = 2, Height = 18 },
	Wall = {
		R = 63,
		Thick = 1.8,
		Height = 4.6,
		From = 45,
		Gaps = { 55, 305 },
		Openings = { { 124.7, 149.5 }, { 199.8, 250.0 } }, -- court bearings, degrees: the lane's crossings
		Gap = 9,
		Piece = 6,
		LaneClear = 2,
	},
}
local GATE_RED = Color3.fromRGB(196, 40, 36)
local function altarGates(startCFrame)
	local G = SpawnArea.ALTAR_GATES
	local m = Instance.new("Model")
	m.Name = "AltarGates"
	local at = hubLocal("AltarCourt")
	local f = facing(startCFrame, at.X, at.Y, SpawnArea.CENTRE.X, SpawnArea.CENTRE.Y, SpawnArea.TOP_Y)
	local function spot(b, r) -- court bearing b, radius r -> the court frame's local (x, z)
		local a = math.rad(b)
		return -r * math.sin(a), -r * math.cos(a)
	end
	-- the runner lane in hub-local plan, for the wall's lane rule
	local ok, lane = pcall(HubLayout.LanePath)
	lane = ok and lane or {}
	local base0 = base(startCFrame)
	local function nearLane(localCf, half)
		local w = localCf.Position
		local hub = base0:PointToObjectSpace(w)
		local p = Vector2.new(hub.X, hub.Z) - SpawnArea.CENTRE
		local best = math.huge
		for i = 1, #lane do
			local a, b = lane[i], lane[i % #lane + 1]
			local ab = b - a
			local t = ab.Magnitude > 0 and math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1) or 0
			best = math.min(best, (p - (a + ab * t)).Magnitude)
		end
		return best < half + G.Wall.LaneClear
	end
	local function sub(name, b, r, outward)
		local x, z = spot(b, r)
		local sm = Instance.new("Model")
		sm.Name = name
		sm:SetAttribute("Bearing", b)
		-- its root on the floor at the gate, facing out of the court (the main gate: toward the spawn)
		local look = outward and Vector3.new(x, 0, z).Unit or Vector3.new(0, 0, -1)
		root(sm, f * CFrame.lookAt(Vector3.new(x, 0, z), Vector3.new(x, 0, z) + look))
		sm.Parent = m
		return sm, f * CFrame.new(x, 0, z)
	end

	-- the main gate (bearing 0, 64 toward the spawn): two main posts round the 39-wide bay, two wing posts at the wing ends
	local M = G.Main
	local main, mf = sub("Main", 0, M.Dist, false)
	for _, side in { -1, 1 } do
		local px = side * (M.Clear / 2 + M.Post / 2)
		block(main, "Post", Vector3.new(M.Post, M.Height, M.Depth), mf * CFrame.new(px, M.Height / 2, 0), GATE_RED)
		local wx = side * (M.WingEnd - M.WingPost / 2)
		block(
			main,
			"Post",
			Vector3.new(M.WingPost, M.WingHeight, M.Depth),
			mf * CFrame.new(wx, M.WingHeight / 2, 0),
			GATE_RED
		)
		block(
			main,
			"WingBeam",
			Vector3.new(M.WingEnd - M.Clear / 2, 1.2, M.Depth),
			mf * CFrame.new(side * (M.Clear / 2 + M.WingEnd) / 2, M.WingHeight + 0.6, 0),
			GATE_RED,
			nil,
			false
		)
	end
	block(
		main,
		"TieBeam",
		Vector3.new(M.Clear + 2 * M.Post, 2.4, M.Depth),
		mf * CFrame.new(0, 32.4, 0),
		GATE_RED,
		nil,
		false
	)
	block(main, "Roof", Vector3.new(75, 2, 14), mf * CFrame.new(0, 41.4, 0), ROOF_TILE, Enum.Material.Slate, false)

	-- the side torii (bearings 90, 180, 270 on r 63): two posts round the 13.9-wide opening, kasagi and nuki out of reach
	local S = G.Side
	for _, b in S.Bearings do
		local gate = sub(("Side%03d"):format(b), b, S.Dist, true)
		-- across the opening: the ring's tangent (the gate frame's x once turned to face out)
		local x, z = spot(b, S.Dist)
		local out = Vector3.new(x, 0, z).Unit
		local tangent = Vector3.new(-out.Z, 0, out.X)
		local tf = f * CFrame.fromMatrix(Vector3.new(x, 0, z), tangent, Vector3.yAxis, -out)
		for _, side in { -1, 1 } do
			block(
				gate,
				"Post",
				Vector3.new(S.Post, S.Height, S.Post),
				tf * CFrame.new(side * (S.Clear / 2 + S.Post / 2), S.Height / 2, 0),
				GATE_RED
			)
		end
		block(gate, "Kasagi", Vector3.new(26.8, 1.4, 2.2), tf * CFrame.new(0, 20.9, 0), BLACK, nil, false)
		block(gate, "Nuki", Vector3.new(22, 1, 1.2), tf * CFrame.new(0, 16.4, 0), GATE_RED, nil, false)
	end

	-- the wall: ring r 63 from bearing 45 to 315 (past the back), open at the side gates and the four gaps, and the two straight
	-- runs from the main gate's wing ends to the ring at +-45
	local W = G.Wall
	local wall = Instance.new("Model") -- no root of its own: every part of it stands on the ring
	wall.Name = "Wall"
	wall.Parent = m
	local openings = {}
	for _, b in S.Bearings do
		table.insert(openings, { b, math.deg((S.Clear / 2 + S.Post) / W.R) })
	end
	for _, b in W.Gaps do
		table.insert(openings, { b, math.deg((W.Gap / 2) / W.R) })
	end
	local function open(b)
		for _, o in openings do
			if math.abs(b - o[1]) < o[2] then
				return true
			end
		end
		for _, o in W.Openings do
			if b > o[1] and b < o[2] then
				return true
			end
		end
		return false
	end
	local function piece(x0, z0, x1, z1)
		local a, b = Vector3.new(x0, 0, z0), Vector3.new(x1, 0, z1)
		local len = (b - a).Magnitude
		if len < 0.2 then
			return
		end
		local mid = (a + b) / 2 + Vector3.new(0, W.Height / 2, 0)
		local cf = f * CFrame.lookAt(mid, mid + (b - a))
		if nearLane(cf, len / 2 + W.Thick / 2) then
			return
		end
		block(wall, "Wall", Vector3.new(W.Thick, W.Height, len + 0.1), cf, STONE, Enum.Material.Slate)
	end
	-- the ring in runs between the openings, cut every W.Piece studs
	local runs, from, last = {}, nil, nil
	for b = W.From, 360 - W.From, 0.25 do
		if open(b) then
			if from then
				table.insert(runs, { from, last })
				from = nil
			end
		else
			from = from or b
			last = b
		end
	end
	if from then
		table.insert(runs, { from, last })
	end
	for _, run in runs do
		local n = math.max(1, math.ceil(math.rad(run[2] - run[1]) * W.R / W.Piece))
		for k = 0, n - 1 do
			local x0, z0 = spot(run[1] + (run[2] - run[1]) * k / n, W.R)
			local x1, z1 = spot(run[1] + (run[2] - run[1]) * (k + 1) / n, W.R)
			piece(x0, z0, x1, z1)
		end
	end
	for _, side in { -1, 1 } do
		local x0, z0 = spot(0, M.Dist)
		x0 = -side * M.WingEnd -- court-local +-35.2 at the main gate's line (the frame's x is court-local -x)
		local x1, z1 = spot(side * W.From, W.R)
		piece(x0, z0, x1, z1)
	end
	root(m, f) -- the court's centre, facing the spawn: the wall and sakura meshes' frame
	return m
end

-- The leaderboards upper left (item 2, B1-B5, LEADERBOARD_SPEC "Returning"): one Board_<Id> model per board, read left to
-- right from the spawn in LeaderboardConfig order, each facing the spawn: a base, two posts, the Panel carrying the SurfaceGui
-- "Board" (a title and Row1..Row10, each Rank, Name and Value; Server/LeaderboardService fills them), a roof. No header (B5).
local function boardGui(panel, sign, title)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Front
	gui.Adornee = panel
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.MaxDistance = LABEL_DISTANCE
	gui.Parent = sign
	local head = Instance.new("TextLabel")
	head.Name = "Title"
	head.BackgroundTransparency = 1
	head.Size = UDim2.fromScale(1, 0.12)
	head.Font = UiTheme.Font
	head.TextScaled = true
	head.Text = title
	head.TextColor3 = Color3.fromRGB(255, 214, 90)
	head.Parent = gui
	local rows = LeaderboardConfig.TOP_N
	for i = 1, rows do
		local row = Instance.new("Frame")
		row.Name = "Row" .. i
		row.BackgroundTransparency = 1
		row.Position = UDim2.fromScale(0.03, 0.13 + (i - 1) * 0.086)
		row.Size = UDim2.fromScale(0.94, 0.084)
		row.Parent = gui
		for _, col in { { "Rank", 0, 0.12 }, { "Name", 0.13, 0.5 }, { "Value", 0.64, 0.36 } } do
			local label = Instance.new("TextLabel")
			label.Name = col[1]
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromScale(col[2], 0)
			label.Size = UDim2.fromScale(col[3], 1)
			label.Font = UiTheme.Font
			label.TextScaled = true
			label.TextXAlignment = col[1] == "Value" and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
			label.Text = (col[1] == "Name" and i == 1) and LeaderboardConfig.NO_DATA or ""
			label.TextColor3 = Color3.new(1, 1, 1)
			label.Parent = row
		end
	end
	return gui
end

local function leaderboards(startCFrame)
	local B = LeaderboardConfig.BOARD
	local folder = Instance.new("Model")
	folder.Name = "Leaderboards"
	local here = hubLocal("Leaderboards")
	-- the row's frame (-Z toward the spawn), as Server/PlazaDressing stands the boards' meshes on it (HubPieceAssets Placement
	-- LeaderboardRow: each board At (-24 / -8 / 8 / 24, 3.4, -0.4) in the mesh's frame, whose x runs the other way and whose
	-- +Z is toward the spawn): the boards stand parallel to the row, centred on it, MoneyEarned on the viewer's left (design
	-- doc 4.52: four boards, docs/ASCENSION_SPEC.md section 8)
	local rf = facing(startCFrame, here.X, here.Y, SpawnArea.CENTRE.X, SpawnArea.CENTRE.Y)
	root(folder, rf)
	local placed = {}
	for _, board in LeaderboardConfig.Boards do
		if board.Placed ~= false then
			table.insert(placed, board)
		end
	end
	for i, board in placed do
		local f = rf * CFrame.new(-(i - (#placed + 1) / 2) * B.Spacing, 0, B.RowBack)
		local sign = Instance.new("Model")
		sign.Name = "Board_" .. board.Id
		block(sign, "Base", Vector3.new(B.Width - 2, 1, 3), f * CFrame.new(0, 0.5, 0), STONE, Enum.Material.Slate)
		for _, side in { -1, 1 } do
			block(
				sign,
				"Post",
				Vector3.new(0.8, B.Height - 2, 0.8),
				f * CFrame.new(side * (B.PanelSize.X / 2 + 1), (B.Height - 2) / 2, 0),
				DARK_WOOD,
				Enum.Material.Wood
			)
		end
		-- the panel exactly on the mesh's Panel_<Id> (its centre PanelUp over the floor, PanelBack behind the board's line, 0.2
		-- thick), PanelProud nearer the spawn so its SurfaceGui lies on the mesh panel's face, not under it
		local panel = block(
			sign,
			"Panel",
			Vector3.new(B.PanelSize.X, B.PanelSize.Y, B.PanelThick),
			f * CFrame.new(0, B.PanelUp, B.PanelBack - B.PanelProud),
			BLACK,
			Enum.Material.SmoothPlastic
		)
		block(
			sign,
			"Roof",
			Vector3.new(B.Width, 1.4, 4),
			f * CFrame.new(0, B.Height - 0.7, 0),
			ROOF_TILE,
			Enum.Material.Slate,
			false
		)
		boardGui(panel, sign, board.Title)
		sign.PrimaryPart = panel
		sign.Parent = folder
	end
	return folder
end

-- The gamepass pedestals (item 3, B2, B5): 3 octagons on the right, facing the spawn, an aura ring each (purple, orange, blue:
-- Move_Aura1..3, Client/HubPieceMotion turns the meshes'); no prompt, figure, bud or header. Pedestal 1 (the left one seen from
-- the spawn) is the hidden Saitamo pedestal's place (PlazaAssets.Exclusive).
local AURA_COLOURS = {
	Purple = Color3.fromRGB(170, 90, 255),
	Orange = Color3.fromRGB(255, 150, 40),
	Blue = Color3.fromRGB(60, 170, 255),
}
local function gamepassPedestals(startCFrame)
	local P = HubLayout.Pedestals
	local row = Instance.new("Model")
	row.Name = "GamepassPedestals"
	local here = hubLocal("Pedestals")
	root(row, facing(startCFrame, here.X, here.Y, SpawnArea.CENTRE.X, SpawnArea.CENTRE.Y))
	for i = 1, P.Count do
		local p = HubLayout.PedestalAt(i) + SpawnArea.CENTRE
		local f = facing(startCFrame, p.X, p.Y, SpawnArea.CENTRE.X, SpawnArea.CENTRE.Y)
		local m = Instance.new("Model")
		m.Name = "Pedestal" .. i
		m:SetAttribute("Aura", P.Auras[i])
		local bars = SpawnArea.Octagon(
			m,
			"Plinth",
			P.Across,
			P.Height,
			f * CFrame.new(0, P.Height / 2, 0),
			STONE,
			Enum.Material.Marble
		)
		local ring = block(
			m,
			"Move_Aura" .. i,
			Vector3.new(0.2, P.Across + 1, P.Across + 1),
			f * CFrame.new(0, P.Height + 0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
			AURA_COLOURS[P.Auras[i]],
			Enum.Material.Neon,
			false
		)
		ring.Shape = Enum.PartType.Cylinder
		ring.Transparency = 0.4
		ring.CastShadow = false
		m.PrimaryPart = bars[1]
		m.Parent = row
	end
	return row
end

-- The runner lane (item 10, WRS 4.5 "Runner lane"; replaces hub layout H1's outline track): a thin neon strip on the paving
-- along Shared/HubLayout.LanePath() (round the rim, Lane.Inset inside it, BankInset on the bank, detouring round the World
-- Portal terrace's front), Width across and Thickness tall with its top Top over the floor; scenery only (no collision,
-- touch, query or shadow). Client/PlazaSkyLoop laps its runners along the same path.
SpawnArea.OUTLINE_TRACK = { Inset = 5, Width = 1.2, Top = 0.12, Thickness = 0.1 }
SpawnArea.OUTLINE_TRACK_SPEED = 80 -- studs/s, each runner (proposed)
SpawnArea.OUTLINE_TRACK_RUNNERS = 3 -- evenly spaced round the lap (design doc 4.24 "2-3")

-- The lane's centre line: the closed list of world (x, z) points (the first not repeated), in lap order.
function SpawnArea.OutlineTrack()
	return HubLayout.LanePath()
end

-- The low mossy bank on the right (design doc 4.43 item 9, WRS 4.5 "Mountain ring": a natural bank no taller than 6 with the
-- railing on it), from Parts where the terrain leaves it out (Track 1 runs about 2 off the rim there, inside the terrain's road
-- corridor: Shared/HubTerrain fades its bank by the rim's road gap, HubLayout.RimRoadGap; lead 2026-12-01). Segments every
-- STEP degrees just inside the rim (Inset off it, so the road keeps its 2), each a foot block and a narrower crest, the crest
-- HubTerrain.BankAt(angle) over the floor times the share the terrain leaves out; Grass in Track 1's green, every Rock-th foot
-- mossy stone. Its inner edge stays LaneGap outside the runner lane over the whole segment, and it is shrunk off the terrace, the Race Start gate, the pad
-- and the Sensei. Collides (nobody steps off the edge); small pieces cast no shadow.
SpawnArea.BANK = {
	From = 11,
	To = 96,
	Step = 2,
	Inset = 0.4,
	LaneGap = 2, -- the lane strip's half width (0.6) and ends, the lane's ground clearance (0.5), and a margin
	MinWidth = 1.5,
	Rock = 5,
	Green = Color3.fromHex("5DA04A"),
	Stone = Color3.fromRGB(104, 112, 92),
}
-- The part bank's share at an angle: 1 where the terrain has no bank (the rim within HubTerrain.GUARD of a road), 0 where the
-- terrain's own bank stands (GUARD + 2 or more)
function SpawnArea.BankShare(angleDeg)
	local gap = HubLayout.RimRoadGap(angleDeg)
	return 1 - math.clamp((gap - HubTerrain.GUARD) / 2, 0, 1)
end

local function bankObstacles()
	-- oriented boxes { centre, front, half across, half deep } (world), grown by 0.5
	local out = {}
	local function add(at, front, w, d)
		table.insert(out, { at, front.Unit, w / 2 + 0.5, d / 2 + 0.5 })
	end
	local T = HubLayout.Terrace
	local tAt, tFront = HubLayout.Positions.WorldPortalTerrace, HubLayout.Front("WorldPortalTerrace")
	local size = HubLayout.Sizes.WorldPortalTerrace
	add(tAt, tFront, size.X, size.Y)
	local stairs = HubLayout.TerraceSteps("WorldPortalTerrace") * T.StepRun
	add(tAt + tFront * (size.Y / 2 + stairs / 2), tFront, T.StairWidth.WorldPortalTerrace, stairs)
	local gate = HubLayout.Positions.RaceGate
	add(gate, -gate, HubLayout.Sizes.RaceGate.X, HubLayout.Sizes.RaceGate.Y)
	local pad = HubLayout.Positions.StartPad
	add(pad, -pad, HubLayout.Sizes.StartPad.X, HubLayout.Sizes.StartPad.Y)
	local sensei = HubLayout.Positions.Sensei
	add(sensei, -sensei, 9, 9)
	return out
end

local function blocked(p, obstacles)
	for _, o in obstacles do
		local d = p - o[1]
		local across = Vector2.new(-o[2].Y, o[2].X)
		if math.abs(d:Dot(across)) <= o[3] and math.abs(d:Dot(o[2])) <= o[4] then
			return true
		end
	end
	return false
end

local function mossyBank(startCFrame)
	local B = SpawnArea.BANK
	local m = Instance.new("Model")
	m.Name = "MossyBank"
	local frame = base(startCFrame)
	local obstacles = bankObstacles()
	local k = 0
	for a0 = B.From, B.To - B.Step, B.Step do
		local mid = a0 + B.Step / 2
		local h = HubTerrain.BankAt(mid) * SpawnArea.BankShare(mid)
		if h < 0.3 then
			continue
		end
		h = math.min(h, HubLayout.Bands.Bank.MaxOver)
		-- over the segment: the nearest the rim comes, and the farthest out the lane runs (its strip and a margin, LaneGap)
		local rim, lane = math.huge, -math.huge
		for a = a0, a0 + B.Step, 0.25 do
			rim = math.min(rim, HubLayout.RimAt(a))
			lane = math.max(lane, HubLayout.RimAt(a) - HubLayout.LaneInsetAt(a))
		end
		local outer = rim - B.Inset
		local dir = HubLayout.At(mid, 1)
		local across = Vector2.new(-dir.Y, dir.X)
		local half = outer * math.tan(math.rad(B.Step / 2)) + 0.3 -- a little overlap with the neighbours
		-- nothing west of the plateau's MinX: pull the outer edge in until both outer corners are east of it
		while outer > 0 do
			local west = math.min((dir * outer + across * half).X, (dir * outer - across * half).X)
			if west >= HubLayout.Plateau.MinX + 0.1 then
				break
			end
			outer -= 0.25
		end
		local width = math.min(HubTerrain.BANK.Width, outer - lane - B.LaneGap)
		-- shrink off the obstacles: every corner of the foot clear
		while width >= B.MinWidth do
			local inner = outer - width
			local clear = true
			for _, t in { inner, (inner + outer) / 2, outer } do
				for _, s in { -half, 0, half } do
					if blocked(dir * t + across * s, obstacles) then
						clear = false
					end
				end
			end
			if clear then
				break
			end
			width -= 0.5
		end
		if width < B.MinWidth then
			continue
		end
		k += 1
		local inner = outer - width
		local foot = planBox(
			m,
			"BankFoot",
			frame,
			dir,
			inner,
			outer,
			-half,
			half,
			SpawnArea.TOP_Y + h * 0.55,
			THICKNESS + h * 0.55,
			B.Green,
			Enum.Material.Grass
		)
		if k % B.Rock == 0 then
			foot.Material, foot.Color = Enum.Material.Rock, B.Stone -- mossy stone
		end
		local crest = planBox(
			m,
			"BankCrest",
			frame,
			dir,
			inner + width * 0.2,
			outer - width * 0.15,
			-half,
			half,
			SpawnArea.TOP_Y + h,
			h * 0.45 + 0.2,
			B.Green,
			Enum.Material.Grass
		)
		for _, part in { foot, crest } do
			part.CastShadow = false -- low and many: no shadow (lead 2026-12-01)
		end
	end
	return m
end

local function outlineTrack(startCFrame)
	local m = Instance.new("Model")
	m.Name = "OutlineTrack"
	local t, c = SpawnArea.OUTLINE_TRACK, SpawnArea.CENTRE
	local glowRow = PlazaLook.Glow and PlazaLook.Glow.Glow_neonb
	local colour = Color3.fromHex(glowRow or "#39C8FF") -- World 1: the sky loop's blue; World 2: the plaza cyan
	local y = SpawnArea.TOP_Y + t.Top - t.Thickness / 2
	local pts = SpawnArea.OutlineTrack()
	local frame = base(startCFrame)
	for i, a in pts do
		local b = pts[i % #pts + 1]
		local len = (b - a).Magnitude
		if len > 1e-3 then
			local mid = (a + b) / 2 + c
			local dir = (b - a).Unit
			local at = Vector3.new(mid.X, y, mid.Y)
			-- half the width past each end, so the joints close
			local strip = block(
				m,
				"Strip" .. i,
				Vector3.new(t.Width, t.Thickness, len + t.Width),
				frame * CFrame.lookAt(at, at + Vector3.new(dir.X, 0, dir.Y)),
				colour,
				Enum.Material.Neon,
				false
			)
			strip.CastShadow = false
			strip.Transparency = 0.15
		end
	end
	return m
end

function SpawnArea.Build(startCFrame)
	local model = Instance.new("Model")
	model.Name = "SpawnArea"
	local top = SpawnArea.TOP_Y
	local c, pc = SpawnArea.CENTRE, SpawnArea.PAD_CENTRE
	local frame = base(startCFrame)

	-- The plateau's floor (collision stand-ins), out to the rim, the court (and the koi pond) left open; grass under remodel
	-- draft 3's paths, else paved
	local remodel = SpawnArea.Remodel()
	plateauFloor(model, frame, remodel)

	-- The terrace under the spawn (design doc 4.43): stone steps a runner walks up, the paved terrace mesh laid over them
	local firstStep
	for i, radius in SpawnArea.TERRACE do
		local step = block(
			model,
			"Terrace" .. i,
			Vector3.new(SpawnArea.TERRACE_STEP, radius * 2, radius * 2),
			frame * CFrame.new(c.X, top + (i - 0.5) * SpawnArea.TERRACE_STEP, c.Y) * CFrame.Angles(0, 0, math.rad(90)),
			STONE,
			Enum.Material.Slate
		)
		step.Shape = Enum.PartType.Cylinder
		firstStep = firstStep or step
	end

	-- The one SpawnLocation, on the terrace top at the plaza centre
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(SPAWN_SIZE, 1, SPAWN_SIZE)
	spawn.CFrame = frame * CFrame.new(c.X, SpawnArea.SPAWN_TOP + 0.05 - 0.5, c.Y) -- a hair above the step so the two never z-fight
	spawn.Neutral = true
	spawn.Duration = 0 -- no force field
	spawn.Color = Color3.fromRGB(196, 186, 168)
	spawn.Material = Enum.Material.Slate
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.BottomSurface = Enum.SurfaceType.Smooth
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end
	spawn.Parent = model
	model.PrimaryPart = firstStep

	-- StartPad behind the Race Start gate: walking onto it starts the run
	local pad = block(
		model,
		"StartPad",
		Vector3.new(SpawnArea.PAD_SIZE, 1, SpawnArea.PAD_SIZE),
		frame * CFrame.new(pc.X, top + PAD_RAISE - 0.5, pc.Y),
		Color3.fromRGB(176, 64, 48),
		Enum.Material.WoodPlanks
	)
	pad.CanTouch = true -- walking onto it starts the run (Server/RunnerService)
	CollectionService:AddTag(pad, SpawnArea.TAG)
	-- "START RUN" painted on the pad's top, read from the gate's opening (a floating label 20 over the pad sat on Race Start's
	-- gyro ring in the opening behind the pagoda gate, Studio 2026-12-01)
	UiTheme.Stroke(surfaceText(pad, Enum.NormalId.Top, "Label", "START RUN", Color3.fromRGB(255, 230, 160), 20), 2)
	glow(pad, 18)
	pagodaGate(startCFrame).Parent = model
	carpet(startCFrame).Parent = model
	island(startCFrame, "BlossomIslandL", "IslandLeft").Parent = model
	island(startCFrame, "BlossomIslandR", "IslandRight").Parent = model
	terrace(startCFrame, "PortalTerrace", "WorldPortalTerrace").Parent = model
	worldGate(startCFrame).Parent = model
	terrace(startCFrame, "BossTerrace", "BossTerrace").Parent = model
	if BossGateConfig.LIVE then
		bossGate(startCFrame).Parent = model
	end
	mossyBank(startCFrame).Parent = model
	outlineTrack(startCFrame).Parent = model
	leaderboards(startCFrame).Parent = model
	gamepassPedestals(startCFrame).Parent = model

	-- The sunken court behind the spawn with the Summon altar at its centre (design doc 4.36, item 5)
	altarCourt(startCFrame).Parent = model
	altarGates(startCFrame).Parent = model
	altar(startCFrame).Parent = model

	-- Remodel draft 3's stone paths, kerbs, planted terraces and koi pond (Server/HubPaths, from Shared/HubRemodel; the server
	-- builds them, a client never runs this)
	if remodel then
		local server = game:GetService("ServerScriptService"):FindFirstChild("Server")
		local paths = server and server:FindFirstChild("HubPaths")
		if paths then
			local ok, err = pcall(function()
				require(paths).Build(model, frame, SpawnArea.CENTRE, remodel)
			end)
			if not ok then
				warn("[SpawnArea] HubPaths: " .. tostring(err))
			end
		end
	end

	-- The stalls (item 6): each stand-in's origin is its mesh's origin (Shared/PlazaAssets, PlazaPieceAssets)
	local shopAt = hubLocal("Shop")
	stall(
		model,
		startCFrame,
		"ShopStall",
		shopAt.X,
		shopAt.Y,
		Color3.fromRGB(40, 90, 170),
		"SHOP",
		"OpenShop",
		"Open Shop",
		"SHOPStall"
	)
	local questsAt, teamAt, itemsAt = hubLocal("Quests"), hubLocal("Team"), hubLocal("Items")
	local P = HubLayout.Prompts
	stall(
		model,
		startCFrame,
		"QuestsBoard",
		questsAt.X,
		questsAt.Y,
		Color3.fromRGB(46, 120, 90),
		"QUESTS",
		"OpenQuests",
		P.OpenQuests.Action,
		nil,
		P.OpenQuests.Object,
		P.OpenQuests.Distance
	)
	stall(
		model,
		startCFrame,
		"TeamAltar",
		teamAt.X,
		teamAt.Y,
		Color3.fromRGB(236, 104, 156),
		"TEAM",
		"OpenTeam",
		P.OpenTeam.Action,
		nil,
		P.OpenTeam.Object,
		P.OpenTeam.Distance
	)
	stall(
		model,
		startCFrame,
		"ItemsStall",
		itemsAt.X,
		itemsAt.Y,
		Color3.fromRGB(150, 60, 170),
		"ITEMS",
		"OpenItems",
		P.OpenItems.Action,
		nil,
		P.OpenItems.Object,
		P.OpenItems.Distance
	)
	-- The Market, sized to its MarketStall mesh (same origin; the deck front is 5.5 ahead). Deck, counter, front posts and
	-- the closed rear collide; the curtains are cloth and the roof is out of reach.
	local marketplace = Instance.new("Model")
	marketplace.Name = "Marketplace"
	local marketAt = hubLocal("Market")
	local mf = facing(startCFrame, marketAt.X, marketAt.Y, SpawnArea.CENTRE.X, SpawnArea.CENTRE.Y)
	local marketCounter = pieceStandIn(marketplace, mf, "MarketStall", "OpenMarket", "Browse Market", "Market", 8)
	if not marketCounter then
		block(
			marketplace,
			"Deck",
			Vector3.new(20, 0.5, 11),
			mf * CFrame.new(0, 0.25, 0),
			WOOD,
			Enum.Material.WoodPlanks
		)
		marketCounter = block(
			marketplace,
			"Counter",
			Vector3.new(12.4, 3.9, 2.6),
			mf * CFrame.new(0, 2.45, -3.8),
			WOOD,
			Enum.Material.WoodPlanks
		)
		for _, px in { -9.5, -6.6, 6.6, 9.5 } do
			block(
				marketplace,
				"Post",
				Vector3.new(0.9, 8.6, 0.9),
				mf * CFrame.new(px, 4.6, -4.9),
				DARK_WOOD,
				Enum.Material.Wood
			)
		end
		block(
			marketplace,
			"BackWall",
			Vector3.new(19, 8.6, 0.6),
			mf * CFrame.new(0, 4.6, 4.9),
			DARK_WOOD,
			Enum.Material.Wood
		)
		for _, px in { -9.5, 9.5 } do
			block(
				marketplace,
				"SideWall",
				Vector3.new(0.6, 8.6, 4.9),
				mf * CFrame.new(px, 4.6, 2.45),
				DARK_WOOD,
				Enum.Material.Wood
			)
		end
		block(
			marketplace,
			"Roof",
			Vector3.new(23, 0.6, 14),
			mf * CFrame.new(0, 9.2, 0),
			ROOF_TILE,
			Enum.Material.Slate,
			false
		)
		local marketCurtain = block(
			marketplace,
			"Curtain",
			Vector3.new(12.2, 2.2, 0.2),
			mf * CFrame.new(0, 7.6, -4.8),
			Color3.fromRGB(122, 63, 184),
			Enum.Material.Fabric,
			false
		)
		UiTheme.Stroke(surfaceText(marketCurtain, Enum.NormalId.Front, "Sign", "MARKET", Color3.new(1, 1, 1), 25), 2)
		addPrompt(marketCounter, "OpenMarket", "Browse Market", "Market", 8)
		root(marketplace, mf)
		merchantSpot(marketplace, marketCounter, mf)
	end
	CollectionService:AddTag(marketCounter, "MarketPad") -- after the prompt: Server/MarketService reads it when tagged
	marketplace.Parent = model

	-- Index board: a wooden frame holding a paper scroll
	local index = Instance.new("Model")
	index.Name = "IndexBoard"
	local indexAt = hubLocal("Index")
	local xf = facing(startCFrame, indexAt.X, indexAt.Y, SpawnArea.CENTRE.X, SpawnArea.CENTRE.Y)
	if not pieceStandIn(index, xf, "IndexBoard", "OpenIndex", "Open Index", "Runner Index", 12) then
		for _, px in { -10.5, 10.5 } do
			block(index, "Post", Vector3.new(1, 11, 1), xf * CFrame.new(px, 5.5, 0), DARK_WOOD, Enum.Material.Wood)
		end
		local scroll =
			block(index, "Scroll", Vector3.new(19, 8, 0.4), xf * CFrame.new(0, 6.4, 0), PAPER, Enum.Material.Fabric)
		local sgui = Instance.new("SurfaceGui")
		sgui.Name = "Scroll"
		sgui.Face = Enum.NormalId.Front
		sgui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sgui.PixelsPerStud = 25
		sgui.LightInfluence = 0
		sgui.Parent = scroll
		for i, line in { { "Title", "RUNNER INDEX", 0, 0.55 }, { "Sub", "Every runner you have met", 0.6, 0.3 } } do
			local text = Instance.new("TextLabel")
			text.Name = line[1]
			text.BackgroundTransparency = 1
			text.Position = UDim2.fromScale(0.05, line[3])
			text.Size = UDim2.fromScale(0.9, line[4])
			text.Font = UiTheme.Font
			text.TextScaled = true
			text.Text = line[2]
			text.TextColor3 = i == 1 and Color3.fromRGB(150, 30, 30) or DARK_WOOD
			text.Parent = sgui
		end
		addPrompt(scroll, "OpenIndex", "Open Index", "Runner Index", 12)
		root(index, xf)
		merchantSpot(index, scroll, xf)
	end
	index.Parent = model

	-- The Best Roll Ever pedestal (docs/LEADERBOARD_SPEC.md 3a). LeaderboardService fills the labels and puts a runner
	-- on the CharacterMount; Client/BestRollView turns it.
	local cfg = LeaderboardConfig.BEST_ROLL
	local stoneDark, gold = Color3.fromRGB(110, 106, 100), Color3.fromRGB(230, 186, 80)
	-- A round platform: returns its Pedestal part (with CharacterMount on top) and a Stats billboard above it
	local function pedestal(parent, x, z, radius, statsSize, statsHeight, textDistance)
		-- name, bottom and top as fractions of HEIGHT, radius inset (the stripe sits in a groove)
		for _, layer in
			{ { "Pedestal", 0, 0.4, 0, stoneDark }, { "Stripe", 0.4, 0.6, 0.2, gold }, { "Top", 0.6, 1, 0, STONE } }
		do
			local disc = Instance.new("Part")
			disc.Name = layer[1]
			disc.Shape = Enum.PartType.Cylinder -- the axis is the part's X: turned upright below
			disc.Anchored = true
			local diameter = (radius - layer[4]) * 2
			disc.Size = Vector3.new((layer[3] - layer[2]) * cfg.HEIGHT, diameter, diameter)
			disc.CFrame = frame
				* CFrame.new(x, top + (layer[2] + layer[3]) / 2 * cfg.HEIGHT, z)
				* CFrame.Angles(0, 0, math.rad(90))
			disc.Color = layer[5]
			disc.Material = Enum.Material.Slate
			disc.TopSurface = Enum.SurfaceType.Smooth
			disc.BottomSurface = Enum.SurfaceType.Smooth
			disc.Parent = parent
		end
		local part = parent.Pedestal
		local mount = Instance.new("Attachment")
		mount.Name = "CharacterMount"
		mount.Parent = part
		mount.WorldCFrame = frame * CFrame.new(x, top + cfg.HEIGHT, z)
		local stats = Instance.new("BillboardGui")
		stats.Name = "Stats"
		WorldLabel.Tag(stats)
		stats.Size = statsSize -- studs: the text keeps its size in the world
		stats.Adornee = mount -- upright, unlike the turned cylinder: the offset below points straight up
		stats.StudsOffsetWorldSpace = Vector3.new(0, statsHeight, 0)
		stats.MaxDistance = textDistance
		stats.LightInfluence = 0
		stats.Parent = part
		return part, stats
	end
	local function stat(stats, name, y, height, colour, value)
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0, y)
		label.Size = UDim2.fromScale(1, height)
		label.Font = UiTheme.Font
		label.TextScaled = true
		label.TextColor3 = colour
		UiTheme.Stroke(label, 2)
		label.Text = value
		label.Parent = stats
	end

	local best = Instance.new("Model")
	best.Name = "BestRoll"
	local _, bestStats = pedestal(best, cfg.X, cfg.Z, cfg.RADIUS, UDim2.fromScale(36, 11), 26, cfg.TEXT_DISTANCE)
	stat(bestStats, "Title", 0, 0.4, Color3.new(1, 1, 1), "BEST ROLL EVER")
	stat(bestStats, "Odds", 0.4, 0.22, Color3.fromRGB(255, 214, 90), LeaderboardConfig.NO_DATA)
	stat(bestStats, "Character", 0.62, 0.2, Color3.new(1, 1, 1), "")
	stat(bestStats, "Player", 0.82, 0.18, Color3.fromRGB(200, 220, 255), "")
	best.Parent = model

	-- The sensei (design doc 4.15, checkpoints): a rig on a stone dais; its prompt opens the Tracks panel
	-- (Client/CheckpointUi).
	local npc = Instance.new("Model")
	npc.Name = "CheckpointNpc"
	local spot = CheckpointConfig.NPC_POS
	local here = world(startCFrame, spot.X, spot.Y, top)
	local face = world(startCFrame, CheckpointConfig.NPC_FACE.X, CheckpointConfig.NPC_FACE.Y, top)
	local stand = CFrame.lookAt(here, face)
	local dais = block(
		npc,
		"Dais",
		Vector3.new(0.6, 8, 8),
		stand * CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(90)),
		STONE,
		Enum.Material.Slate,
		false
	)
	dais.Shape = Enum.PartType.Cylinder
	-- Only the server can build a rig from a description; anywhere else the dais and prompt still work.
	local ok, rig = pcall(function()
		local look = Instance.new("HumanoidDescription")
		look.HeadColor = Color3.fromRGB(240, 204, 170)
		look.TorsoColor = Color3.fromRGB(240, 240, 232) -- a white training gi
		look.LeftArmColor = look.TorsoColor
		look.RightArmColor = look.TorsoColor
		look.LeftLegColor = Color3.fromRGB(40, 40, 60)
		look.RightLegColor = look.LeftLegColor
		return Players:CreateHumanoidModelFromDescription(look, Enum.HumanoidRigType.R6) -- R6: few parts
	end)
	if ok and rig then
		rig.Name = "Rig"
		for _, part in rig:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
			end
		end
		local humanoid = rig:FindFirstChildOfClass("Humanoid")
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		rig:PivotTo(stand * CFrame.new(0, 0.6 + 3, 0)) -- an R6 root stands 3 studs above the feet
		rig.Parent = npc
	end
	local anchor = prompt(
		npc,
		stand * CFrame.new(0, 3, 0),
		"OpenCheckpoints",
		"Tracks",
		"Track overview",
		CheckpointConfig.PROMPT_DISTANCE
	)
	local title = PlazaHeader.Build(
		anchor,
		"Title",
		"SENSEI",
		"Star",
		Color3.fromRGB(244, 124, 32),
		UDim2.new(9, 40, 3.4, 16),
		CheckpointConfig.TEXT_DISTANCE
	)
	title.StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0)
	npc.PrimaryPart = anchor
	merchantSpot(npc, anchor, stand)
	npc.Parent = model

	-- Decoration: Server/PlazaDressing places the meshes (design doc 4.24).
	return model
end

return SpawnArea
