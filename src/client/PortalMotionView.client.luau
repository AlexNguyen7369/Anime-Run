--!nonstrict
-- The plaza portal motion in game (design doc 4.48 "Plaza portal motion", owner 2026-11-29; docs/PORTAL_MOTION_SPEC.md).
-- Display only: the client builds the moving pieces round the World Portal, Race Start and the Boss Gate (the hub streams
-- out during a race, so they are the client's) and replays the motion sheets from the clock alone (Client/PortalMotion);
-- the server decides nothing about it.
--   - workspace.PortalMotion: one Model per landmark ("WorldPortal", "RaceStart", "BossGate"); every BasePart or Model child
--     is one moving piece, named as its sheet's piece. The Boss Gate's door leaves and fire (pieces cut from its open mesh,
--     counted apart from the budget) sit in its Folder "GateParts"; the emitters' anchors in each landmark's "Emitters".
--   - A piece whose mesh key has an uploaded mesh (Server/PortalPieceLoader, ReplicatedStorage.PortalPieces) is MeshParts;
--     otherwise stand-in Parts sized from the exporter's boxes (Client/PortalPieceKeys) or the sheet. The Boss Gate's leaves
--     and fire (cut from its open mesh) are built only as their meshes and only once Server/PlazaDressing stood the body in
--     place of the whole open mesh (ReplicatedStorage BossGateSplit, PortalMotion.BuildsPiece): until then BossGateOpen
--     stands whole and no leaf or fire is drawn over it.
--   - Places: Race Start at the torii (Shared/PlazaAssets HeroTorii), the World Portal and the Boss Gate where SpawnArea's
--     WorldGate and BossGate stand now, facing the spawn (they move with SpawnArea).
--   - Each ParticleEmitter shows its uploaded texture (PortalFx_Glint, _Ember, _Shard; PortalMotion.EmitterTexture), tinted by
--     the sheet's colour (World 2's return gate blue).
--   - Poses 30 times a second (proposed), only within 300 studs of the camera (proposed, BiomeAmbience's distance).
--   - Roblox Reduced Motion: each sheet's Reduced sheet (owner 2026-11-29, "Slow drift"). REDUCED EFFECTS (ReduceEffects):
--     every portal emitter off, the pieces still move (owner 2026-11-29, "follow the toggle").
--   - World Portal: `near` while this player stands within the sheet's distance of the doorway (eased); locked, the same
--     full loop under the gate's own locked look (owner 2026-11-30, "Full motion, locked tint"). World 1's gate to World 2
--     closed for this player (its Portal's Locked attribute, the flag its locked look is built from, or the opening rule
--     unmet: Shared/WorldConfig.MeetsGateRule of BestTrack and RebirthBest, design doc 4.52): every emitter of it off, the shards still
--     move; on again at once when it opens for them (attribute signals, not the place poll) (owner 2026-11-30).
--     World 2's gate back to World 1: its violet colours in the sheet's return-gate blue (PortalMotion.Palette, owner
--     2026-11-30). Its shards' 0.25 size and its smaller particles are the sheet's own (owner 2026-11-30).
--   - Boss Gate: closed (Shared/BossGateConfig.IsOpen false) plays gyre2, bare; when it opens for this player the change
--     plays gyre3 from that moment (charge-in, burst, the leaves swing); open already when first seen, the open loop.
--   - Sound (AUDIO_SPEC 4.5, Client/WorldAudio): a WorldPortalHum loop on the World Portal's Portal part and a
--     WorldRaceGateHum loop on the pagoda gate's PrimaryPart, once per part instance (found by the same 1 s place poll; a
--     streamed-in part is a new one, its Sound goes with it). The change plays WorldBossGateCharge at the gate, then
--     WorldBossGateBurst at the sheet's break; a gate open when first seen plays neither.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PortalMotion = require(script.Parent:WaitForChild("PortalMotion"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))
local WorldAudio = require(script.Parent:WaitForChild("WorldAudio"))
local Sheets = require(script.Parent:WaitForChild("PortalMotionSheets"))
local Keys = require(script.Parent:WaitForChild("PortalPieceKeys"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GateConfig = require(Shared:WaitForChild("BossGateConfig"))
local HubLayout = require(Shared:WaitForChild("HubLayout"))
local Layout = require(Shared:WaitForChild("PlazaAssets"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))

local player = Players.LocalPlayer
-- Unlocks read the highest rebirth ever reached (design doc 4.52, docs/ASCENSION_SPEC.md section 6), never the current level
local RebirthConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("RebirthConfig"))
local function rebirthBest()
	return RebirthConfig.Best(player:GetAttribute("RebirthBest"), player:GetAttribute("RebirthLevel"))
end

local STEP = 1 / 30 -- s between poses (proposed)
local CULL_DISTANCE = 300 -- studs from the camera (proposed)
local ANCHOR_POLL = 1 -- s between looks for the gates' places
local TOP = 1 -- SpawnArea.TOP_Y: the floor's top, the sheets' z = 0 (Race Start)
-- Each gate's base, the sheets' z = 0: the Sakura Dojo Hub stands the Boss Gate and the World Portal on their terraces
-- (Shared/HubLayout.GateBase, owner 2026-11-30 L6); Race Start's pagoda gate stands on the floor
local BASE = { RaceStart = TOP, WorldPortal = HubLayout.GateBase.WorldPortal, BossGate = HubLayout.GateBase.BossGate }
local LONG_OPEN = 100 -- s: a gate already open when first seen plays the open loop
local VISIBLE = 1e-3 -- a piece scaled under this is not there
local BAR = 0.35 -- studs: a stand-in outline's bar
local IMPORT_TURN = CFrame.Angles(0, math.pi, 0) -- the glTF import turns a mesh 180 degrees (Server/PlazaDressing)
local DEFAULT_BODY = Color3.fromRGB(46, 40, 41)
local BURST = { SealBurst = true } -- one burst at the break (the sheet's note: Emit, not a steady rate)
local LANDS = { "WorldPortal", "RaceStart", "BossGate" }
local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
-- The gate's break, seconds after it opens: gyre3's `swap` (doors, fire, burst all start there)
local GATE_SHEET = Sheets[PortalMotion.LANDMARKS.BossGate.Sheet]
local GATE_BREAK = GATE_SHEET.events.open.curves.swap.t0
local HUM = { WorldPortal = "WorldPortalHum", RaceStart = "WorldRaceGateHum" }
local hummed = setmetatable({}, { __mode = "k" }) -- part -> its hum Sound (one per part instance)

local folder = Instance.new("Folder")
folder.Name = "PortalMotion"
folder.Parent = Workspace

local landmarks = {} -- land -> state (below)
local nameIndex = setmetatable({}, { __mode = "k" }) -- sheet -> piece name -> index
local emitterIndex = setmetatable({}, { __mode = "k" }) -- sheet -> emitter name -> index

-- The colours each landmark shows in place of its sheet's: World 2's gate back to World 1 is blue (owner 2026-11-30)
local PALETTES = {
	WorldPortal = PortalMotion.Palette(Sheets[PortalMotion.LANDMARKS.WorldPortal.Sheet], WorldConfig.Id),
}
local function tintHex(land, hex)
	local map = PALETTES[land]
	return hex and map and map[string.upper(hex)] or hex
end
local function tintColor(land, color)
	local map = PALETTES[land]
	local to = map and map["#" .. string.upper(color:ToHex())]
	return to and Color3.fromHex(to) or color
end

local function indexOf(cache, sheet, list)
	local map = cache[sheet]
	if not map then
		map = {}
		for i, x in sheet[list] or {} do
			map[x.name] = i
		end
		cache[sheet] = map
	end
	return map
end

local function v3(t)
	return Vector3.new(t[1], t[2], t[3])
end
local function sheetVec(t) -- a sheet-frame vector in Roblox's frame
	return Vector3.new(t[1], t[3], -t[2])
end

-- Settings ---------------------------------------------------------------------------------------------------------------
-- Both switches come from Client/UiMotion (one source); this view treats them apart.
local reducedMotion = UiMotion.ReducedMotion
local reduceEffects = UiMotion.ReduceEffects

-- The Boss Gate's open moment for this player. Until its landmark has been near the camera once (the join, the attributes
-- still arriving), a gate that is open already plays the open loop, not the change.
local gateOpen, openAt, seenGate = false, nil, false
local function refreshGate()
	local open = GateConfig.IsOpen(ReplicatedStorage:GetAttribute(GateConfig.OPEN_ATTRIBUTE), rebirthBest())
	if open and not gateOpen then
		openAt = seenGate and os.clock() or os.clock() - LONG_OPEN
	elseif not open then
		openAt = nil
	end
	gateOpen = open
end
ReplicatedStorage:GetAttributeChangedSignal(GateConfig.OPEN_ATTRIBUTE):Connect(refreshGate)
player:GetAttributeChangedSignal("RebirthLevel"):Connect(refreshGate)
player:GetAttributeChangedSignal("RebirthBest"):Connect(refreshGate)
refreshGate()

-- Pieces -----------------------------------------------------------------------------------------------------------------
local function newPart(parent, name, size, color, neon)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = neon and Enum.Material.Neon or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function hexOr(hex, fallback)
	return hex and Color3.fromHex(hex) or fallback
end

-- The parts of one piece: { Part, Center (studs in the piece frame at scale 1), Size, Color, Neon, Turn }
local function buildParts(parent, sheet, sp, key, land)
	local parts = {}
	local templates = ReplicatedStorage:FindFirstChild("PortalPieces")
	local template = key and templates and templates:FindFirstChild(key)
	if template then
		for _, t in template:GetChildren() do
			if t:IsA("MeshPart") then
				local part = t:Clone()
				part.Color = tintColor(land, part.Color)
				part.Parent = parent
				table.insert(parts, {
					Part = part,
					Center = part:GetAttribute("Center") or Vector3.zero,
					Size = part.Size,
					Color = part.Color,
					Neon = part.Material == Enum.Material.Neon,
					Turn = IMPORT_TURN,
				})
			end
		end
		return parts
	end
	local band = sp.mesh and sp.mesh.kind == "band"
	local boxes = {}
	local row = key and Keys.Pieces[key]
	if row then
		local names = {}
		for name in row.Parts do
			table.insert(names, name)
		end
		table.sort(names)
		for _, name in names do
			local p = row.Parts[name]
			table.insert(boxes, {
				Name = name,
				Size = v3(p.Size),
				Center = v3(p.Center),
				Color = p.Glow and Color3.fromHex(tintHex(land, p.Glow))
					or hexOr(tintHex(land, p.Colour), DEFAULT_BODY),
				Neon = p.Glow ~= nil,
			})
		end
	else
		local size = sp.mesh and sp.mesh.size or { 1, 1, 1 }
		local mats = sp.mesh and sp.mesh.mats or {}
		local mat = mats[1] and sheet.materials and sheet.materials[mats[1]]
		table.insert(boxes, {
			Name = "Body",
			Size = Vector3.new(size[1], size[3], size[2]),
			Center = Vector3.zero,
			Color = hexOr(mat and tintHex(land, mat.colour), DEFAULT_BODY),
			Neon = mat ~= nil and mat.neon == true,
		})
	end
	for _, b in boxes do
		local size = Vector3.new(math.max(b.Size.X, 0.05), math.max(b.Size.Y, 0.05), math.max(b.Size.Z, 0.05))
		if band then -- an outline or a ring of light: four bars round its box, not a filled plate
			local w, h = size.X, size.Y
			for _, bar in
				{
					{ Vector3.new(w, BAR, BAR), Vector3.new(0, h / 2, 0) },
					{ Vector3.new(w, BAR, BAR), Vector3.new(0, -h / 2, 0) },
					{ Vector3.new(BAR, h, BAR), Vector3.new(w / 2, 0, 0) },
					{ Vector3.new(BAR, h, BAR), Vector3.new(-w / 2, 0, 0) },
				}
			do
				table.insert(parts, {
					Part = newPart(parent, b.Name, bar[1], b.Color, b.Neon),
					Center = b.Center + bar[2],
					Size = bar[1],
					Color = b.Color,
					Neon = b.Neon,
					Turn = CFrame.identity,
				})
			end
		else
			table.insert(parts, {
				Part = newPart(parent, b.Name, size, b.Color, b.Neon),
				Center = b.Center,
				Size = size,
				Color = b.Color,
				Neon = b.Neon,
				Turn = CFrame.identity,
			})
		end
	end
	return parts
end

-- One moving piece: a lone part is the piece itself (named after it), several sit in a Model of that name
local function buildPiece(parent, sheet, sp, key, land)
	local model = Instance.new("Model")
	model.Name = sp.name
	local parts = buildParts(model, sheet, sp, key, land)
	local root
	if #parts == 1 then
		root = parts[1].Part
		root.Name = sp.name
		root.Parent = parent
		model:Destroy()
	else
		model.PrimaryPart = parts[1] and parts[1].Part
		model.Parent = parent
		root = model
	end
	for _, p in parts do
		p.Part.Transparency = 1
	end
	return { Name = sp.name, Root = root, Parts = parts, Hidden = true }
end

local function shade(base, glow)
	if glow <= 1 then
		return base:Lerp(BLACK, (1 - glow) * 0.8)
	end
	return base:Lerp(WHITE, math.min((glow - 1) * 0.35, 0.6))
end

local function hide(piece)
	if not piece.Hidden then
		piece.Hidden = true
		for _, p in piece.Parts do
			p.Part.Transparency = 1
		end
	end
end

-- Moves one piece to its pose (gathers the moves for one BulkMoveTo)
local function place(piece, frame, cf, scale, glow, alpha, moveParts, moveCFrames)
	if scale.X <= VISIBLE or alpha <= 0.01 then
		hide(piece)
		return
	end
	local at = frame * cf
	local resize = piece.Scale == nil or (piece.Scale - scale).Magnitude > 1e-3
	local relook = piece.Hidden or math.abs((piece.Alpha or -1) - alpha) > 0.005
	local reglow = piece.Hidden or math.abs((piece.Glow or -1) - glow) > 0.02
	for _, p in piece.Parts do
		table.insert(moveParts, p.Part)
		table.insert(moveCFrames, at * CFrame.new(p.Center * scale) * p.Turn)
		if resize then
			local s = p.Size * scale
			p.Part.Size = Vector3.new(math.max(s.X, 0.001), math.max(s.Y, 0.001), math.max(s.Z, 0.001))
		end
		if relook then
			p.Part.Transparency = 1 - alpha
		end
		if reglow and p.Neon then
			p.Part.Color = shade(p.Color, glow)
		end
	end
	if resize then
		piece.Scale = scale
	end
	piece.Alpha, piece.Glow, piece.Hidden = alpha, glow, false
end

-- Emitters ---------------------------------------------------------------------------------------------------------------
local function nearestFace(dir)
	local ax, ay, az = math.abs(dir.X), math.abs(dir.Y), math.abs(dir.Z)
	if ay >= ax and ay >= az then
		return dir.Y >= 0 and Enum.NormalId.Top or Enum.NormalId.Bottom
	elseif ax >= az then
		return dir.X >= 0 and Enum.NormalId.Right or Enum.NormalId.Left
	end
	return dir.Z >= 0 and Enum.NormalId.Back or Enum.NormalId.Front
end

local function buildEmitter(parent, sheet, sheetName, em, land)
	local box = em.box and sheetVec(em.box) or Vector3.new(0.2, 0.2, 0.2)
	local anchor = newPart(
		parent,
		em.name,
		Vector3.new(math.max(math.abs(box.X), 0.2), math.max(math.abs(box.Y), 0.2), math.max(math.abs(box.Z), 0.2)),
		WHITE,
		false
	)
	anchor.Transparency = 1
	local mat = sheet.materials and sheet.materials[em.mat]
	local e = Instance.new("ParticleEmitter")
	e.Name = em.name
	e.Enabled = false
	e.Rate = em.rate
	e.Lifetime = NumberRange.new(em.lifetime * 0.8, em.lifetime)
	e.Speed = NumberRange.new(em.speed * 0.7, em.speed * 1.3)
	e.SpreadAngle = Vector2.new(em.spread or 20, em.spread or 20)
	e.EmissionDirection = nearestFace(sheetVec(em.dir or { 0, 0, 1 }))
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.12, em.size),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Color = ColorSequence.new(hexOr(mat and tintHex(land, mat.colour), WHITE))
	e.LightEmission = 1
	-- its uploaded texture (docs/PORTAL_EXPORT.md "Emitter textures"), tinted by Color above; Roblox's default until it has one
	local texture = PortalMotion.EmitterTexture(Keys, sheetName, em.name)
	if texture then
		e.Texture = texture
	end
	e.Parent = anchor
	return { Name = em.name, At = em.at, Rate = em.rate, Accel = em.accel, Anchor = anchor, Emitter = e }
end

-- Landmarks --------------------------------------------------------------------------------------------------------------
local function usedPieces(row)
	local skip, seen, out = {}, {}, {}
	for _, n in row.Skip or {} do
		skip[n] = true
	end
	for _, sheetName in { row.Sheet, row.Closed } do
		local sheet = sheetName and Sheets[sheetName]
		for _, sp in sheet and sheet.pieces or {} do
			if not skip[sp.name] and not seen[sp.name] then
				seen[sp.name] = true
				table.insert(out, { Sheet = sheet, SheetName = sheetName, Piece = sp })
			end
		end
	end
	return out
end

local function usedEmitters(row)
	local skip, seen, out = {}, {}, {}
	for _, n in row.Skip or {} do
		skip[n] = true
	end
	for _, sheetName in { row.Sheet, row.Closed } do
		local sheet = sheetName and Sheets[sheetName]
		for _, em in sheet and sheet.emitters or {} do
			if not skip[em.name] and not seen[em.name] then
				seen[em.name] = true
				table.insert(out, { Sheet = sheet, SheetName = sheetName, Emitter = em })
			end
		end
	end
	return out
end

local function build(land)
	local row = PortalMotion.LANDMARKS[land]
	local model = Instance.new("Model")
	model.Name = land
	local gateParts, anchors = Instance.new("Folder"), Instance.new("Folder")
	gateParts.Name, anchors.Name = "GateParts", "Emitters"
	local state = { Land = land, Model = model, Pieces = {}, Emitters = {}, Near = 0, Closed = false }
	local templates = ReplicatedStorage:FindFirstChild("PortalPieces")
	local split = ReplicatedStorage:GetAttribute(GateConfig.SPLIT_ATTRIBUTE) == true
	for _, u in usedPieces(row) do
		local key = Keys.Sheets[u.SheetName] and Keys.Sheets[u.SheetName][u.Piece.name]
		local hasMesh = key ~= nil and templates ~= nil and templates:FindFirstChild(key) ~= nil
		if PortalMotion.BuildsPiece(u.Piece, hasMesh, split) then
			local parent = u.Piece.from_mesh and gateParts or model
			table.insert(state.Pieces, buildPiece(parent, u.Sheet, u.Piece, key, land))
		end
	end
	for _, u in usedEmitters(row) do
		table.insert(state.Emitters, buildEmitter(anchors, u.Sheet, u.SheetName, u.Emitter, land))
	end
	if #gateParts:GetChildren() > 0 then
		gateParts.Parent = model
	else
		gateParts:Destroy()
	end
	anchors.Parent = model
	model.Parent = folder
	return state
end

-- `front` (optional Vector2): the gate's own front when it is turned off facing the spawn (HubLayout.Front)
local function flatFrame(position, toward, base, front)
	local here = Vector3.new(position.X, base or TOP, position.Z)
	local face = front and Vector3.new(front.X, 0, front.Y) or Vector3.new(toward.X - here.X, 0, toward.Z - here.Z)
	face = face.Magnitude > 1e-3 and face.Unit or Vector3.zAxis
	return CFrame.lookAt(here, here - face) -- local +Z, the sheets' front, faces the spawn
end

local function rowFrame(key)
	for _, r in Layout.Placed do
		if r.Key == key then
			local here = Vector3.new(r.Pos.X, TOP, r.Pos.Z)
			return CFrame.lookAt(here, here - r.Face)
		end
	end
	return nil
end

-- World 1's gate to World 2 closed for this player (owner 2026-11-30): locked (the flag its locked look is built from), or
-- this player has not met the opening rule. The gate back to World 1 is never closed.
local watchedPortal, portalWatch = nil, nil
local function gateClosed(portal)
	if not portal then
		return false
	end
	if portal:GetAttribute("Locked") == true then
		return true
	end
	if portal:GetAttribute("TargetWorld") ~= 2 then
		return false
	end
	return not WorldConfig.MeetsGateRule(player:GetAttribute("BestTrack"), rebirthBest())
end
local function refreshClosed()
	local state = landmarks.WorldPortal
	if state then
		state.Closed = gateClosed(watchedPortal)
	end
end
local function watchPortal(portal)
	if portal == watchedPortal then
		return
	end
	if portalWatch then
		portalWatch:Disconnect()
	end
	watchedPortal = portal
	portalWatch = portal and portal:GetAttributeChangedSignal("Locked"):Connect(refreshClosed) or nil
end
player:GetAttributeChangedSignal("BestTrack"):Connect(refreshClosed)
player:GetAttributeChangedSignal("RebirthLevel"):Connect(refreshClosed)
player:GetAttributeChangedSignal("RebirthBest"):Connect(refreshClosed)

-- Where each landmark stands now, or nil while its gate is not here; `parts`: land -> the gate's part its sounds sit on
local function anchorFrames()
	local frames = { RaceStart = rowFrame("HeroTorii") }
	local parts = {}
	local area = Workspace:FindFirstChild("SpawnArea")
	if not area then
		return frames, nil, parts
	end
	local spawn = area:FindFirstChild("Spawn")
	local toward = spawn and spawn:IsA("BasePart") and spawn.CFrame.Position or area:GetPivot().Position
	-- Race Start's gyro in the pagoda gate's opening (the torii and its mesh row are gone with the Sakura Dojo Hub, item 1)
	local raceGate = area:FindFirstChild("StartGate")
	if raceGate and raceGate:IsA("Model") and raceGate.PrimaryPart then
		parts.RaceStart = raceGate.PrimaryPart
		if not frames.RaceStart then
			frames.RaceStart = flatFrame(raceGate.PrimaryPart.CFrame.Position, toward, BASE.RaceStart)
		end
	end
	local portal = nil
	for land, name in { WorldPortal = "WorldGate", BossGate = "BossGate" } do
		local gate = area:FindFirstChild(name)
		if gate and gate:IsA("Model") then
			local at = gate.PrimaryPart and gate.PrimaryPart.CFrame.Position or gate:GetPivot().Position
			-- the World Portal turned 10 degrees left of facing the spawn (option A, owner 2026-12-01)
			frames[land] =
				flatFrame(at, toward, BASE[land], land == "WorldPortal" and HubLayout.Front("WorldPortal") or nil)
			if land == "WorldPortal" then
				portal = gate:FindFirstChild("Portal")
				parts.WorldPortal = portal and portal:IsA("BasePart") and portal or nil
			else
				parts.BossGate = gate.PrimaryPart or gate:FindFirstChildWhichIsA("BasePart")
			end
		end
	end
	return frames, portal, parts
end

-- A hum on each gate part not yet humming (nil from Loop3D, no bank id: tried again at the next poll)
local function hum(parts)
	for land, key in HUM do
		local part = parts[land]
		local sound = part and hummed[part]
		if part and not (sound and sound.Parent == part) then
			hummed[part] = WorldAudio.Loop3D(key, part)
		end
	end
end

local function refreshAnchors()
	local frames, portal, parts = anchorFrames()
	watchPortal(portal)
	hum(parts)
	for _, land in LANDS do
		local frame = frames[land]
		if frame then
			local state = landmarks[land] or build(land)
			landmarks[land] = state
			state.Frame = frame
			state.SoundPart = parts[land]
			if land == "WorldPortal" then
				state.Closed = gateClosed(portal)
			end
		end
	end
end

local function rebuildLand(land)
	local state = landmarks[land]
	if state then
		state.Model:Destroy()
		local fresh = build(land)
		fresh.Frame, fresh.Closed, fresh.Near = state.Frame, state.Closed, state.Near
		fresh.SoundPart, fresh.ChargeFor, fresh.BreakFor = state.SoundPart, state.ChargeFor, state.BreakFor
		landmarks[land] = fresh
	end
end
ReplicatedStorage:GetAttributeChangedSignal(GateConfig.SPLIT_ATTRIBUTE):Connect(function()
	rebuildLand("BossGate")
end)

local function rebuild(key)
	for land in landmarks do
		local uses = false
		for sheetName, map in Keys.Sheets do
			local row = PortalMotion.LANDMARKS[land]
			if sheetName == row.Sheet or sheetName == row.Closed then
				for _, k in map do
					uses = uses or k == key
				end
			end
		end
		if uses then
			rebuildLand(land)
		end
	end
end
task.spawn(function()
	local templates = ReplicatedStorage:WaitForChild("PortalPieces", 60)
	if templates then
		templates.ChildAdded:Connect(function(child)
			rebuild(child.Name)
		end)
		for _, child in templates:GetChildren() do
			rebuild(child.Name)
		end
	end
end)

-- Which sheet a landmark plays now, and with what
local function play(state)
	local row = PortalMotion.LANDMARKS[state.Land]
	local slow = reducedMotion()
	if state.Land == "BossGate" then
		local sheet = Sheets[openAt and row.Sheet or row.Closed]
		return slow and PortalMotion.Reduced(sheet) or sheet, { eventAt = openAt and { open = openAt } or nil }
	end
	local sheet = Sheets[row.Sheet]
	-- A locked World Portal plays the same full loop (owner 2026-11-30, "Full motion, locked tint"): the gate's own locked
	-- look is the tint; the sheet's `dormant` state is not used
	if slow then
		return PortalMotion.Reduced(sheet), {}
	end
	return sheet, { states = sheet.states and sheet.states.near and { near = PortalMotion.Smooth(state.Near) } or nil }
end

local function easeNear(state, dt)
	local st = Sheets[PortalMotion.LANDMARKS[state.Land].Sheet].states
	local near = st and st.near
	if not near or not state.Frame then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local inside = root ~= nil and (root.Position - state.Frame.Position).Magnitude <= near.distance
	local step = dt / math.max(near.seconds or 0.9, 1e-3)
	state.Near = math.clamp(state.Near + (inside and step or -step), 0, 1)
end

local function emittersOff(state)
	for _, em in state.Emitters do
		em.Emitter.Enabled = false
	end
end

-- The open change's sounds, once each per opening; none for a gate open before it was seen (openAt long ago)
local function gateSounds(state, t)
	local tau = openAt and t - openAt
	if not tau or tau > GATE_BREAK + 1 then
		return
	end
	if state.ChargeFor ~= openAt and tau < GATE_BREAK then
		state.ChargeFor = openAt
		WorldAudio.PlayAt("WorldBossGateCharge", state.SoundPart)
	end
	if state.BreakFor ~= openAt and tau >= GATE_BREAK then
		state.BreakFor = openAt
		WorldAudio.PlayAt("WorldBossGateBurst", state.SoundPart)
	end
end

local function update(state, t, dt, eye)
	local frame = state.Frame
	if not frame or (frame.Position - eye).Magnitude > CULL_DISTANCE then
		if not state.Culled then
			state.Culled = true
			emittersOff(state)
		end
		return
	end
	state.Culled = false
	if state.Land == "BossGate" then
		seenGate = true
		gateSounds(state, t)
	end
	easeNear(state, dt)
	local sheet, opts = play(state)
	local e = PortalMotion.Env(sheet, t, opts)
	local names = indexOf(nameIndex, sheet, "pieces")
	local moveParts, moveCFrames = {}, {}
	local poses = {}
	for _, piece in state.Pieces do
		local i = names[piece.Name]
		if i then
			local cf, scale, glow, alpha = PortalMotion.PoseWith(sheet.pieces[i], t, e)
			poses[piece.Name] = cf
			place(piece, frame, cf, scale, glow, alpha, moveParts, moveCFrames)
		else
			hide(piece)
		end
	end
	-- Emitters: off under REDUCED EFFECTS and Reduced Motion (the Reduced sheets have none), and while World 1's gate is
	-- closed for this player (owner 2026-11-30: Enabled false, the particles out fade; nothing is removed)
	opts.reduceEffects, opts.gateClosed = reduceEffects(), state.Closed == true
	local off = opts.reduceEffects
	local emIndex = indexOf(emitterIndex, sheet, "emitters")
	for _, em in state.Emitters do
		local i = emIndex[em.Name]
		local rate = (not off and i) and PortalMotion.Emission(sheet, i, t, opts) or 0
		local at = nil -- the emitter's place: on its piece, or a point of the sheet
		if type(em.At) == "string" then
			at = poses[em.At]
		elseif type(em.At) == "table" then
			at = CFrame.new(sheetVec(em.At))
		end
		if at then
			table.insert(moveParts, em.Anchor)
			table.insert(moveCFrames, frame * CFrame.new(at.Position))
		end
		if em.Accel then
			em.Emitter.Acceleration = frame:VectorToWorldSpace(sheetVec(em.Accel))
		end
		if BURST[em.Name] then
			em.Emitter.Enabled = false
			local burst = rate > 0.5 and at ~= nil
			if burst and em.BurstFor ~= openAt then
				em.BurstFor = openAt
				em.Emitter:Emit(em.Rate)
			end
		else
			local on = rate > 0.01 and at ~= nil
			if on then
				em.Emitter.Rate = em.Rate * rate
			end
			if em.Emitter.Enabled ~= on then
				em.Emitter.Enabled = on
			end
		end
	end
	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local pollAt, last = -math.huge, os.clock()
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if now - pollAt >= ANCHOR_POLL then
		pollAt = now
		refreshAnchors()
	end
	if now - last < STEP then
		return
	end
	local dt = math.min(now - last, 0.5)
	last = now
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	for _, land in LANDS do
		local state = landmarks[land]
		if state then
			local ok, err = pcall(update, state, now, dt, eye)
			if not ok and not state.Warned then
				state.Warned = true
				warn("[PortalMotionView] " .. land .. ": " .. tostring(err))
			end
		end
	end
end)
