--!nonstrict
-- The Summon altar's motion in game (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" item 9: M1 "Summon Surge", M2 the
-- altar's petals / fan pleats cut for motion, M3 budget, M4 Reduced Motion, M5 REDUCED EFFECTS, M6 / SM1 the 2 s summon
-- moment; WORLD_REDESIGN_SPEC 4.5 "Altar motion and floor", "Build answers"). Same method as Client/PortalMotionView (design
-- doc 4.48): display only; the client builds the court's moving pieces and replays the sheets from the clock alone
-- (Client/PortalMotion's formulas through Shared/AltarMotion; sheets Shared/AltarMotionSheets); the server decides nothing.
--   - workspace.AltarMotion.Court: every BasePart or Model child is one moving piece, named as its sheet's piece; the
--     petals (World 1) or fan pleats (World 2) cut from the altar mesh sit in its Folder "AltarParts", the emitters' anchors
--     in "Emitters".
--   - A piece whose mesh key loaded (Server/AltarPieceLoader, ReplicatedStorage.AltarPieces) is MeshParts; otherwise a
--     stand-in drawn from the sheet (rings and rune circles as thin neon segments, motes and spirits as small balls). A cut
--     piece is built only as its mesh, and only once the server stood the altar body in place of the whole altar
--     (ReplicatedStorage AltarSplit): until then the approved altar stands whole and no petal is drawn over it.
--   - Place: once SpawnArea.AltarCourt stands, the court centre (SpawnArea.SidekickAltar, else AltarCourt), facing the spawn, at
--     plaza level (the sheets' z = 0); it moves with SpawnArea.
--   - Always the moment sheet: with no summon it poses exactly as the Summon Surge loop (AltarMotionTests); when someone
--     summons, Server/AltarBroadcast fires Remotes.AltarSummoned to the players near the court (the summoner too) and the
--     2 s moment plays on top from the server time it started, from any phase, and hands back.
--   - Poses 30 times a second, only within 300 studs of the camera (proposed, as the portals).
--   - Roblox Reduced Motion: the Reduced sheet (M4: period x4, no breath, beat, surge or burst; spirits and the summon ring
--     hidden; no emitter; the moment a slow 1-stud lift and glow). REDUCED EFFECTS (ReduceEffects): every emitter off, the
--     pieces keep moving (M5).
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Engine = require(script.Parent:WaitForChild("PortalMotion"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local M = require(Shared:WaitForChild("AltarMotion"))
local Data = require(Shared:WaitForChild("AltarMotionSheets"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))

local player = Players.LocalPlayer

local ANCHOR_POLL = 1 -- s between looks for the court's place
local MOMENT_KEEP = 3 -- s after a summon its event stays on (every curve rests by 2 s, 2.4 under Reduced Motion)
local VISIBLE = 1e-3 -- a piece scaled under this is not there
local BAR = 0.3 -- studs: a stand-in ring's bar
local IMPORT_TURN = CFrame.Angles(0, math.pi, 0) -- the glTF import turns a mesh 180 degrees (Server/PlazaDressing)
local DEFAULT_BODY = Color3.fromRGB(46, 40, 41)
local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
local TAU = 2 * math.pi

local ROW = M.Row(WorldConfig.Id)
local SHEET = Data.Sheets[ROW.Moment]
local PIECES = Data.Pieces[ROW.Key] or { Sheet = {} }

local folder = Instance.new("Folder")
folder.Name = "AltarMotion"
folder.Parent = Workspace

local court = nil -- the built court (below), or nil while it is not here
local nameIndex = setmetatable({}, { __mode = "k" }) -- sheet -> piece name -> index
local emitterIndex = setmetatable({}, { __mode = "k" }) -- sheet -> emitter name -> index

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

local function sheetVec(t) -- a sheet-frame vector in Roblox's frame
	return Vector3.new(t[1], t[3], -t[2])
end

local function hexOr(hex, fallback)
	return hex and Color3.fromHex(hex) or fallback
end

-- Settings ---------------------------------------------------------------------------------------------------------------
local function reducedMotion()
	return GuiService.ReducedMotionEnabled == true
end
local function reduceEffects()
	return player:GetAttribute("ReduceEffects") == true
end

-- Pieces -----------------------------------------------------------------------------------------------------------------
local function newPart(parent, name, size, color, neon, shape)
	local p = Instance.new("Part")
	p.Name = name
	if shape then
		p.Shape = shape
	end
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

local function templateFor(key)
	local templates = ReplicatedStorage:FindFirstChild(M.FOLDER)
	return key and templates and templates:FindFirstChild(key) or nil
end

-- The colour of a stand-in: its sheet material's, else the glow the manifest names (ring light gold, runes pink or cyan)
local function standInColor(sp)
	local mats = sp.mesh and sp.mesh.mats or {}
	local mat = mats[1] and SHEET.materials and SHEET.materials[mats[1]]
	if mat then
		return hexOr(mat.colour, WHITE), mat.neon ~= false
	end
	local kind = sp.mesh and sp.mesh.kind
	local name = kind == "court_ring" and "fxRing" or "fxRuneSoft"
	mat = SHEET.materials and SHEET.materials[name]
	return hexOr(mat and mat.colour, DEFAULT_BODY), true
end

-- A ring of `count` thin bars at radius r in the piece's plane (the sheet's z = 0 plane: Roblox local XZ)
local function ringBars(parts, parent, name, r, count, width, color)
	local len = TAU * r / count * 1.04
	for k = 0, count - 1 do
		local a = TAU * (k + 0.5) / count
		local size = Vector3.new(len, BAR, width)
		table.insert(parts, {
			Part = newPart(parent, name, size, color, true),
			Center = Vector3.new(r * math.cos(a), 0, -r * math.sin(a)),
			Size = size,
			Color = color,
			Neon = true,
			Turn = CFrame.Angles(0, a + math.pi / 2, 0),
		})
	end
end

-- The parts of one piece: { Part, Center (studs in the piece frame at scale 1), Size, Color, Neon, Turn }
local function buildParts(parent, sp, key)
	local parts = {}
	local template = templateFor(key)
	if template then
		for _, t in template:GetChildren() do
			if t:IsA("MeshPart") then
				local part = t:Clone()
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
	local kind = sp.mesh and sp.mesh.kind
	local args = sp.mesh and sp.mesh.args or {}
	local color = standInColor(sp)
	if kind == "court_ring" then
		ringBars(parts, parent, "Ring", args.r or 10, 12, 0.6, color)
	elseif kind == "court_rune" then
		if args.flat then
			ringBars(parts, parent, "Band", (args.r or 10) - 0.6, 16, 1.2, color)
		elseif args.halo then
			ringBars(parts, parent, "Halo", 21.8, 16, 0.6, color)
		else
			ringBars(parts, parent, "Rune", args.r or 4, 8, 0.4, color)
		end
	else -- court_orb (motes, spirits) and anything else: a small glowing ball
		local d = (args.r or 0.5) * 2
		local size = Vector3.new(d, d, d)
		table.insert(parts, {
			Part = newPart(parent, "Orb", size, color, true, Enum.PartType.Ball),
			Center = Vector3.zero,
			Size = size,
			Color = color,
			Neon = true,
			Turn = CFrame.identity,
		})
	end
	return parts
end

-- One moving piece: a lone part is the piece itself (named after it), several sit in a Model of that name
local function buildPiece(parent, sp, key)
	local model = Instance.new("Model")
	model.Name = sp.name
	local parts = buildParts(model, sp, key)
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

local function buildEmitter(parent, em)
	local box = em.box and sheetVec(em.box) or Vector3.new(0.2, 0.2, 0.2)
	local anchor = newPart(
		parent,
		em.name,
		Vector3.new(math.max(math.abs(box.X), 0.2), math.max(math.abs(box.Y), 0.2), math.max(math.abs(box.Z), 0.2)),
		WHITE,
		false
	)
	anchor.Transparency = 1
	local mat = SHEET.materials and SHEET.materials[em.mat]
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
	e.Color = ColorSequence.new(hexOr(mat and mat.colour, WHITE))
	e.LightEmission = 1
	e.Parent = anchor
	return { Name = em.name, At = em.at, Rate = em.rate, Accel = em.accel, Anchor = anchor, Emitter = e }
end

-- The court -------------------------------------------------------------------------------------------------------------
local function build()
	local model = Instance.new("Model")
	model.Name = "Court"
	local cut, anchors = Instance.new("Folder"), Instance.new("Folder")
	cut.Name, anchors.Name = "AltarParts", "Emitters"
	local state = { Model = model, Pieces = {}, Emitters = {} }
	local split = ReplicatedStorage:GetAttribute(M.SPLIT_ATTRIBUTE) == true
	for _, sp in SHEET.pieces do
		local row = PIECES.Sheet[sp.name]
		local key = row and row.Mesh
		if M.BuildsPiece(sp, templateFor(key) ~= nil, split) then
			table.insert(state.Pieces, buildPiece(sp.from_mesh and cut or model, sp, key))
		end
	end
	for _, em in SHEET.emitters or {} do
		table.insert(state.Emitters, buildEmitter(anchors, em))
	end
	if #cut:GetChildren() > 0 then
		cut.Parent = model
	else
		cut:Destroy()
	end
	anchors.Parent = model
	model.Parent = folder
	return state
end

local function rebuild()
	if court then
		local frame = court.Frame
		court.Model:Destroy()
		court = build()
		court.Frame = frame
	end
end
ReplicatedStorage:GetAttributeChangedSignal(M.SPLIT_ATTRIBUTE):Connect(rebuild)
task.spawn(function()
	local templates = ReplicatedStorage:WaitForChild(M.FOLDER, 60)
	if templates then
		templates.ChildAdded:Connect(function(child)
			for _, row in PIECES.Sheet do
				if row.Mesh == child.Name then
					rebuild()
					return
				end
			end
		end)
		if #templates:GetChildren() > 0 then
			rebuild()
		end
	end
end)

-- Where the court stands now (its centre at plaza level, its front toward the spawn), or nil while it is not here
local function anchorFrame()
	local area = Workspace:FindFirstChild("SpawnArea")
	if not area then
		return nil
	end
	-- only the hub's court (docs/HUB_BUILD_CONTRACT.md): before it, the altar stood on the plaza ring with no sunken floor
	local courtModel = area:FindFirstChild("AltarCourt")
	if not courtModel then
		return nil
	end
	local target = area:FindFirstChild("SidekickAltar") or courtModel
	local centre
	if target:IsA("Model") then
		centre = target.PrimaryPart and target.PrimaryPart.Position or target:GetPivot().Position
	elseif target:IsA("BasePart") then
		centre = target.Position
	else
		return nil
	end
	local spawn = area:FindFirstChild("Spawn")
	local toward = spawn and spawn:IsA("BasePart") and spawn.Position or area:GetPivot().Position
	return M.CourtFrame(centre, toward - centre)
end

local function refreshAnchor()
	local frame = anchorFrame()
	if frame then
		court = court or build()
		court.Frame = frame
	end
end

-- Play -------------------------------------------------------------------------------------------------------------------
-- Someone summoned (Server/AltarBroadcast, this player's own summons too): the moment from the server time it started
local summonAt = nil
task.spawn(function()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AltarSummoned", 60)
	if remote then
		remote.OnClientEvent:Connect(function(startedAt)
			local age = type(startedAt) == "number" and Workspace:GetServerTimeNow() - startedAt or 0
			summonAt = os.clock() - math.clamp(age, 0, 1)
		end)
	end
end)

local function emittersOff(state)
	for _, em in state.Emitters do
		em.Emitter.Enabled = false
	end
end

local function update(state, t, eye)
	local frame = state.Frame
	if not frame or (frame.Position - eye).Magnitude > M.CULL_DISTANCE then
		if not state.Culled then
			state.Culled = true
			emittersOff(state)
		end
		return
	end
	state.Culled = false
	if summonAt and t - summonAt > MOMENT_KEEP then
		summonAt = nil
	end
	local settings = { reducedMotion = reducedMotion(), reduceEffects = reduceEffects(), summonAt = summonAt }
	local sheet, opts = M.Play(Engine, Data.Sheets, WorldConfig.Id, settings)
	local e = Engine.Env(sheet, t, opts)
	local names = indexOf(nameIndex, sheet, "pieces")
	local moveParts, moveCFrames = {}, {}
	for _, piece in state.Pieces do
		local i = names[piece.Name]
		if i then
			local cf, scale, glow, alpha = Engine.PoseWith(sheet.pieces[i], t, e)
			place(piece, frame, cf, scale, glow, alpha, moveParts, moveCFrames)
		else
			hide(piece) -- hidden by the Reduced sheet (spirits, the summon ring)
		end
	end
	-- Emitters: off under REDUCED EFFECTS (M5) and Reduced Motion (M4); otherwise the sheet's gates
	opts.reduceEffects, opts.reducedMotion = settings.reduceEffects, settings.reducedMotion
	local emIndex = indexOf(emitterIndex, sheet, "emitters")
	for _, em in state.Emitters do
		local i = emIndex[em.Name]
		local rate = i and M.EmitterRate(Engine, sheet, i, t, opts) or 0
		if type(em.At) == "table" then
			table.insert(moveParts, em.Anchor)
			table.insert(moveCFrames, frame * CFrame.new(sheetVec(em.At)))
		end
		if em.Accel then
			em.Emitter.Acceleration = frame:VectorToWorldSpace(sheetVec(em.Accel))
		end
		local on = rate > 0.01
		if on then
			em.Emitter.Rate = em.Rate * rate
		end
		if em.Emitter.Enabled ~= on then
			em.Emitter.Enabled = on
		end
	end
	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local pollAt, last, warned = -math.huge, os.clock(), false
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if now - pollAt >= ANCHOR_POLL then
		pollAt = now
		local ok, err = pcall(refreshAnchor)
		if not ok and not warned then
			warned = true
			warn("[AltarMotionView] " .. tostring(err))
		end
	end
	if now - last < M.STEP then
		return
	end
	last = now
	local camera = Workspace.CurrentCamera
	if not (camera and court) then
		return
	end
	local ok, err = pcall(update, court, now, camera.CFrame.Position)
	if not ok and not warned then
		warned = true
		warn("[AltarMotionView] " .. tostring(err))
	end
end)
