--!nonstrict
-- BRIEF: the Sakura Dojo Hub (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" items 1-11 with item 9's approved picks;
-- docs/WORLD_REDESIGN_SPEC.md 4.5 "Tests"; LEADERBOARD_SPEC "Returning"; SIDEKICK_SPEC "Summon altar"; design doc 4.37 with
-- item 8). Written red BEFORE the build; never loosen a limit to make one pass. Positions are assets/hub_draft/report.md
-- "Positions (draft 2)" and "Plateau" (ServerTest/HubDraft), all **proposed** in the spec, so each is judged within a
-- tolerance; the arrangement is fixed.
--
-- Contract the build must provide (docs/HUB_BUILD_CONTRACT.md; every name **proposed**):
--   Shared/HubLayout (the server decides every number; the client only displays):
--     HubLayout.FACING, HubLayout.RIGHT      Vector2: the frame of WRS 4.5 (facing Race Start, the player's right)
--     HubLayout.Positions[<piece>]           Vector2 world (x, z), spawn (0, 0), one per HubDraft.Pieces key
--     HubLayout.Sizes[<piece>]               Vector2 footprint (w across, d deep) where HubDraft has one
--     HubLayout.Plateau = { Rim = { [angle] = studs, every 15 deg from -180 to 165 }, MinX = -92 }
--     HubLayout.RimAt(angleDeg) -> studs     the rim's distance from the spawn at an angle (+ right)
--     HubLayout.Bands = { RoadBand = { [angle] = studs }, RimCap = { [angle] = studs },
--                         Bank = { From, To, MaxOver } }
--     HubLayout.ROAD_CLEARANCE = 2;  HubLayout.SLOPE = { MaxDeg = 35, Rise = 20, OutcropMax = 12 }
--     HubLayout.Court = { Floor = 98, Rim = 104, Sunken = 4, Stairs = 50 }
--     HubLayout.Lane = { Inset = 6, BankInset = 10 }
--     HubLayout.LanePath() -> { Vector2 }    the lane's closed centre line (world), detouring round the World Portal terrace
--     HubLayout.Pedestals = { Count = 3, Across = 7, Gap = 4, Auras = { "Purple", "Orange", "Blue" } }
--     HubLayout.Eligibility = { Altar = 2, BossGate = 2 };  HubLayout.Denied = { Altar = <text>, BossGate = <text> }
--     HubLayout.Prompts[<prompt name>] = { Model, Action, Object, Open, Tab?, Header?, Rebirth? ("Altar" | "BossGate") }
--   Server/HubPrompts: Decide(player, promptName) -> { Open = <panel>, Tab = <tab>? } | { Denied = <text> } | nil
--     (reads the server's RebirthLevel attribute; takes nothing from the client), Triggered(prompt, player) (the server's
--     ProximityPromptService.PromptTriggered handler: Decide, then Send), Send(player, result) (a seam; fires
--     Remotes.HubPrompt), Start().
--   Shared/SpawnArea children: StartGate (the pagoda gate), Carpet, BlossomIslandL/R, BossTerrace, PortalTerrace,
--     Leaderboards/Board_<Id> (each a Panel part and a SurfaceGui "Board" adorned to it, rows Row1..Row10 each with TextLabels
--     Rank, Name, Value), GamepassPedestals/Pedestal1..3 (each a Model with a PrimaryPart and an "Aura" attribute),
--     AltarCourt (CourtFloor parts, Stair parts), ItemsStall (prompt OpenItems), QuestsBoard (prompt OpenQuests), TeamAltar
--     (the Team stall, prompt OpenTeam), OutlineTrack (the runner lane), Floor* (the plateau's collision stand-ins),
--     PadLink (the pad's link to Track 1, exempt from the road gap). Every hub piece Model has a PrimaryPart whose
--     LookVector is its front.
--   Shared/LeaderboardConfig.LIVE_BOARDS = { "MoneyEarned", "Rolls", "RarestCharacter" } (Main starts the service with it).
--   Shared/TerrainShape.Height(x, z) includes the hub's outside slope (WRS 4.5 "Mountain ring and outside terrain").
--
-- Offline: lune run tools/lune/server_scenarios <1|2> HubTests.hub_layout HubTests.hub_leaderboards HubTests.hub_pedestals
--   HubTests.hub_altar_court HubTests.hub_altar_eligibility HubTests.hub_boss_gate_eligibility HubTests.hub_items_prompt
--   HubTests.hub_quests_prompt HubTests.hub_road_clearance HubTests.hub_rim_natural
-- Not covered here: looks, motion, particles, headers on the client, the summon page and popups on screen (UI tests), the
-- join and arrival views (plaza_build), walking by physics.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local H = require(script.Parent.AcceptanceSupport)
local D = require(script.Parent.HubDraft)
local Shared = ReplicatedStorage.Shared
local Server = script.Parent.Parent

local Tests = {}

local HUB = Vector2.new(118, -80) -- SpawnArea.CENTRE: hub-local of the spawn; world = hub-local - HUB

local function flat(v)
	return Vector2.new(v.X, v.Z)
end

local function text(v)
	return v == nil and "missing" or tostring(v)
end

local function find(root, class, name)
	for _, d in root and root:GetDescendants() or {} do
		if d:IsA(class) and (name == nil or d.Name == name) then
			return d
		end
	end
	return nil
end

local function baseParts(root)
	local out = {}
	if root and root:IsA("BasePart") then
		table.insert(out, root)
	end
	for _, d in root and root:GetDescendants() or {} do
		if d:IsA("BasePart") then
			table.insert(out, d)
		end
	end
	return out
end

-- The 8 corners of a box.
local function corners(cf, size)
	local out = {}
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				table.insert(out, cf:PointToWorldSpace(Vector3.new(x * size.X, y * size.Y, z * size.Z) / 2))
			end
		end
	end
	return out
end

-- Convex hull (x, z) of points (monotone chain), counter-clockwise.
local function hull(pts)
	table.sort(pts, function(a, b)
		return a.X < b.X or (a.X == b.X and a.Y < b.Y)
	end)
	local function cross(o, a, b)
		return (a.X - o.X) * (b.Y - o.Y) - (a.Y - o.Y) * (b.X - o.X)
	end
	local lower, upper = {}, {}
	for _, p in pts do
		while #lower >= 2 and cross(lower[#lower - 1], lower[#lower], p) <= 1e-9 do
			table.remove(lower)
		end
		table.insert(lower, p)
	end
	for i = #pts, 1, -1 do
		local p = pts[i]
		while #upper >= 2 and cross(upper[#upper - 1], upper[#upper], p) <= 1e-9 do
			table.remove(upper)
		end
		table.insert(upper, p)
	end
	table.remove(lower)
	table.remove(upper)
	for _, p in upper do
		table.insert(lower, p)
	end
	return lower
end

-- A box's footprint as a convex polygon of world (x, z), shifted by `shift` (Vector2, added).
local function footprint(cf, size, shift)
	local pts = {}
	for _, c in corners(cf, size) do
		table.insert(pts, Vector2.new(c.X, c.Z) + (shift or Vector2.zero))
	end
	return hull(pts)
end

local function segDist(p, a, b)
	local ab = b - a
	local len2 = ab:Dot(ab)
	local t = len2 > 1e-12 and math.clamp((p - a):Dot(ab) / len2, 0, 1) or 0
	return (p - (a + ab * t)).Magnitude
end

local function inside(p, poly)
	if #poly < 3 then
		return false
	end
	for i, a in poly do
		local b = poly[i % #poly + 1]
		if (b.X - a.X) * (p.Y - a.Y) - (b.Y - a.Y) * (p.X - a.X) < -1e-9 then
			return false
		end
	end
	return true
end

-- Plan distance between two convex polygons; <= 0 when they overlap.
local function polyDist(a, b)
	if #a == 0 or #b == 0 then
		return math.huge
	end
	for _, p in a do
		if inside(p, b) then
			return 0
		end
	end
	for _, p in b do
		if inside(p, a) then
			return 0
		end
	end
	local best = math.huge
	for _, pair in { { a, b }, { b, a } } do
		local from, to = pair[1], pair[2]
		for _, p in from do
			for i, q in to do
				best = math.min(best, segDist(p, q, to[i % #to + 1]))
			end
		end
	end
	-- crossing edges with no vertex inside the other polygon
	local function crosses(p1, p2, q1, q2)
		local function o(a2, b2, c2)
			return (b2.X - a2.X) * (c2.Y - a2.Y) - (b2.Y - a2.Y) * (c2.X - a2.X)
		end
		return o(p1, p2, q1) * o(p1, p2, q2) < 0 and o(q1, q2, p1) * o(q1, q2, p2) < 0
	end
	for i, p in a do
		for j, q in b do
			if crosses(p, a[i % #a + 1], q, b[j % #b + 1]) then
				return 0
			end
		end
	end
	return best
end

-- A model's frame: its PrimaryPart's CFrame (the contract), else nil.
local function frameOf(model)
	if model == nil then
		return nil
	end
	if model:IsA("BasePart") then
		return model.CFrame
	end
	return model.PrimaryPart and model.PrimaryPart.CFrame or nil
end

-- Centre (world x, z) of a model's parts' plan box, from a hub-local build.
local function centreOf(model)
	local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
	for _, p in baseParts(model) do
		for _, c in corners(p.CFrame, p.Size) do
			lo = lo:Min(Vector2.new(c.X, c.Z))
			hi = hi:Max(Vector2.new(c.X, c.Z))
		end
	end
	if lo.X > hi.X then
		return nil
	end
	return (lo + hi) / 2 - HUB
end

-- World (x, z) of a model's spot: its PrimaryPart, else its plan box centre.
local function spotOf(model)
	local cf = frameOf(model)
	if cf then
		return flat(cf.Position) - HUB
	end
	return model and centreOf(model) or nil
end

-- How well a frame faces the spawn (1 = straight at it).
local function facesSpawn(cf)
	if not cf then
		return -1
	end
	local at = flat(cf.Position) - HUB
	local look = flat(cf.LookVector)
	if look.Magnitude < 1e-3 or at.Magnitude < 1e-3 then
		return -1
	end
	return look.Unit:Dot((-at).Unit)
end

-- A fresh hub-local plaza (spawn at HUB), as plaza_build builds it.
local function build()
	local SpawnArea = require(Shared.SpawnArea)
	return SpawnArea.Build(CFrame.new())
end

local function layout()
	return H.module(Shared, "HubLayout")
end

local function hubPrompts()
	return H.module(Server, "HubPrompts")
end

-- A fake player (a Folder, as the acceptance tests use) at a rebirth level.
local function playerAt(cleanup, id, rebirth)
	local p = H.player(cleanup, id)
	p:SetAttribute("RebirthLevel", rebirth)
	p:SetAttribute("DataLoaded", true)
	return p
end

-- Runs body in a pcall and records <scenario>_completed.
local function scenario(name, body)
	local r, flag = H.report(name)
	local cleanup = {}
	local ok, err = xpcall(function()
		body(flag, cleanup, r)
	end, debug.traceback)
	for i = #cleanup, 1, -1 do
		local item = cleanup[i]
		pcall(function()
			if typeof(item) == "function" then
				item()
			else
				item:Destroy()
			end
		end)
	end
	flag(name .. "_completed", ok, ok and 1 or tostring(err))
	return r
end

-- Road footprints (world x, z) of the whole chain, as Main.server lays it: each layout piece Width plus a 2-stud wall each
-- side (TrackBuilder WALL_THICKNESS), from TrackBuilder.CHAIN_ORIGIN. Pure maths: the same offline and in Studio.
local function roadPolys()
	local TrackBuilder, Registry = require(Shared.TrackBuilder), require(Shared.TrackRegistry)
	local out = {}
	local origin = TrackBuilder.CHAIN_ORIGIN
	for _, spec in Registry.Chain() do
		local lay = TrackBuilder.Layout(spec)
		local width = (lay.Width or 40) + 2 * 2
		for _, piece in lay.Pieces do
			local cf = origin * piece.CFrame
			local poly = footprint(cf, Vector3.new(width, 1, piece.Length))
			table.insert(out, { Poly = poly, Track = spec.Number, Centre = flat(cf.Position) })
		end
		origin = TrackBuilder.EndCFrame(lay, origin)
	end
	return out
end

-- Centre lines (world Vector3 points) of the chain's tracks
local function centreLines()
	local TrackBuilder, Registry = require(Shared.TrackBuilder), require(Shared.TrackRegistry)
	local out = {}
	local origin = TrackBuilder.CHAIN_ORIGIN
	for _, spec in Registry.Chain() do
		local lay = TrackBuilder.Layout(spec)
		local pts = {}
		for _, w in lay.Waypoints do
			table.insert(pts, origin:PointToWorldSpace(w))
		end
		table.insert(out, { Number = spec.Number, Pts = pts, Width = lay.Width or 40 })
		origin = TrackBuilder.EndCFrame(lay, origin)
	end
	return out
end

-- TerrainShape as the server prepares it. In Studio Main prepares it (wait for TerrainReady); offline it is prepared here once
-- the way Main does (the chain's layouts, their checkpoint boxes, the plaza built at Track 1's start).
local function terrain()
	local TS = require(Shared.TerrainShape)
	if TS.Ready() or workspace:FindFirstChild("SpawnArea") then
		return TS, TS.Ready()
	end
	local TrackBuilder, Registry = require(Shared.TrackBuilder), require(Shared.TrackRegistry)
	local entries, clear = {}, {}
	local origin = TrackBuilder.CHAIN_ORIGIN
	for _, spec in Registry.Chain() do
		local lay = TrackBuilder.Layout(spec)
		table.insert(entries, { Layout = lay, Origin = origin, Number = spec.Number, Biome = spec.Biome, Spec = spec })
		table.insert(clear, TrackBuilder.CheckpointBox(lay, origin))
		origin = TrackBuilder.EndCFrame(lay, origin)
	end
	local plaza = require(Shared.SpawnArea).Build(TrackBuilder.CHAIN_ORIGIN)
	local ok = pcall(TS.Prepare, entries, clear, { plaza })
	return TS, ok and TS.Ready()
end

------------------------------------------------------------------------------------------------------------------------
-- hub_layout: Shared/HubLayout holds the approved draft; the build stands every piece there (design doc 4.43 items 1, 4,
-- 7, 9, 10; WRS 4.5 table, Ground, Floor, Runner lane)
------------------------------------------------------------------------------------------------------------------------
function Tests.hub_layout()
	return scenario("hub_layout", function(flag)
		local L = layout()
		flag("hub_layout_module", L ~= nil, L and 1 or "no Shared/HubLayout", 1)
		L = L or {}
		local P = type(L.Positions) == "table" and L.Positions or {}
		local S = type(L.Sizes) == "table" and L.Sizes or {}
		local okFrame = typeof(L.FACING) == "Vector2"
			and typeof(L.RIGHT) == "Vector2"
			and (L.FACING - D.Facing).Magnitude < 1e-3
			and (L.RIGHT - D.Right).Magnitude < 1e-3
		flag(
			"hub_layout_frame",
			okFrame,
			typeof(L.FACING) == "Vector2" and tostring(L.FACING) or "missing",
			"4.5 frame"
		)

		-- config: every drafted spot and size
		for key, piece in D.Pieces do
			local at = P[key]
			local off = typeof(at) == "Vector2" and (at - piece.At).Magnitude or -1
			local tol = piece.DistTol or D.PosTol
			flag("hub_config_at_" .. key, off >= 0 and off <= tol, off, tol)
			if piece.Size then
				local size = S[key]
				local dw = typeof(size) == "Vector2" and (size - piece.Size).Magnitude or -1
				flag("hub_config_size_" .. key, dw >= 0 and dw <= 2, dw, 2)
			end
		end
		-- the plateau's rim (report.md "Plateau")
		local rimFn = type(L.RimAt) == "function" and L.RimAt or nil
		flag("hub_config_rim_function", rimFn ~= nil)
		local worstRim, worstAt = 0, nil
		for angle, want in D.Rim do
			local got = rimFn and rimFn(angle)
			local off = type(got) == "number" and math.abs(got - want) or math.huge
			if off > worstRim then
				worstRim, worstAt = off, angle
			end
		end
		flag(
			"hub_config_rim_as_drafted",
			worstRim <= D.RimTol,
			worstRim == math.huge and "missing" or ("%.1f at %s"):format(worstRim, tostring(worstAt)),
			D.RimTol
		)
		local plateau = type(L.Plateau) == "table" and L.Plateau or {}
		flag("hub_config_rim_min_x", plateau.MinX == D.RimMinX, text(plateau.MinX), D.RimMinX)
		local bands = type(L.Bands) == "table" and L.Bands or {}
		for name, want in { RoadBand = D.RoadBand, RimCap = D.RimCap } do
			local got = type(bands[name]) == "table" and bands[name] or {}
			local bad = 0
			for angle, v in want do
				bad += got[angle] == v and 0 or 1
			end
			flag("hub_config_bands_" .. name, bad == 0, bad, 0)
		end
		local bank = type(bands.Bank) == "table" and bands.Bank or {}
		flag(
			"hub_config_bank",
			bank.From == D.Bank.From and bank.To == D.Bank.To and bank.MaxOver == D.Bank.MaxOver,
			("%s %s %s"):format(text(bank.From), text(bank.To), text(bank.MaxOver)),
			("%d %d %d"):format(D.Bank.From, D.Bank.To, D.Bank.MaxOver)
		)
		flag("hub_config_road_clearance", L.ROAD_CLEARANCE == D.RoadClearance, text(L.ROAD_CLEARANCE), D.RoadClearance)
		local lane = type(L.Lane) == "table" and L.Lane or {}
		flag(
			"hub_config_lane",
			lane.Inset == D.Lane.Inset and lane.BankInset == D.Lane.BankInset,
			("%s %s"):format(text(lane.Inset), text(lane.BankInset)),
			"6 10"
		)

		-- the build
		local area = build()
		for key, piece in D.Pieces do
			local model = area:FindFirstChild(piece.Model)
			flag("hub_built_" .. key, model ~= nil, model and 1 or "no SpawnArea." .. piece.Model, 1)
			local at = model and spotOf(model)
			local want = piece.At -- the approved draft, never the build's own number
			local off = at and (at - want).Magnitude or -1
			local tol = piece.DistTol or D.PosTol
			flag("hub_at_" .. key, at ~= nil and off >= 0 and off <= tol, off, tol)
			-- polar check against the draft (the WRS table's angle / distance)
			if at then
				local a, dist = D.Polar(at)
				local da = math.abs(((a - piece.Angle + 180) % 360) - 180)
				local aTol = piece.AngleTol or math.deg(math.atan2(D.PosTol + 0.5, math.max(dist, 1))) + 1
				flag("hub_angle_" .. key, da <= aTol, ("%.1f"):format(a), piece.Angle)
			end
		end
		-- every front faces the spawn (stalls, boards, pedestals, gates, terraces; design doc 4.43 items 1, 3 and 6; the
		-- pagoda gate and the carpet look along the path)
		for _, key in
			{ "Index", "Market", "Shop", "Quests", "Team", "Items", "Leaderboards", "Pedestals", "BossTerrace" }
		do
			local model = area:FindFirstChild(D.Pieces[key].Model)
			local dot = facesSpawn(frameOf(model))
			flag("hub_faces_spawn_" .. key, dot >= 0.98, dot, 0.98)
		end
		-- sides and order (item 1): left, front to back; right, front to back
		local function along(key)
			local at = spotOf(area:FindFirstChild(D.Pieces[key].Model))
			if not at then
				return nil, nil
			end
			return at:Dot(D.Facing), at:Dot(D.Right)
		end
		for side, row in { left = D.LeftRow, right = D.RightRow } do
			local prevAngle, order = -math.huge, true
			for _, key in row do
				local t, s = along(key)
				local onSide = s ~= nil and (side == "left" and s < 0 or side == "right" and s > 0)
				flag("hub_side_" .. key .. "_" .. side, onSide, s or "missing", side == "left" and "< 0" or "> 0")
				if t then
					local a = math.abs(math.deg(math.atan2(s, t))) -- 0 ahead .. 180 behind: front to back
					order = order and a > prevAngle
					prevAngle = a
				else
					order = false
				end
			end
			flag("hub_order_" .. side .. "_front_to_back", order)
		end
		-- behind: the Summon altar court (item 5); ahead: the gate just before the pad (item 9)
		local courtAt = spotOf(area:FindFirstChild("AltarCourt"))
		if courtAt then
			local a = D.Polar(courtAt)
			flag("hub_court_behind", math.abs(a) >= 175, a, ">= 175")
		else
			flag("hub_court_behind", false, "missing", ">= 175")
		end
		local gateAt, padAt = spotOf(area:FindFirstChild("StartGate")), spotOf(area:FindFirstChild("StartPad"))
		flag(
			"hub_race_gate_before_pad",
			gateAt ~= nil and padAt ~= nil and gateAt:Dot(D.Facing) < padAt:Dot(D.Facing),
			gateAt and padAt and ("%.1f vs %.1f"):format(gateAt:Dot(D.Facing), padAt:Dot(D.Facing)) or "missing",
			"gate nearer"
		)
		-- the pad, the spawn and its terrace stay (item 1)
		local pad = area:FindFirstChild("StartPad")
		local padOff = pad and (flat(pad.CFrame.Position) - HUB - D.Pieces.StartPad.At).Magnitude or -1
		flag("hub_pad_unchanged", pad ~= nil and padOff <= 0.15, padOff, 0.15)
		local spawn = area:FindFirstChild("Spawn")
		local spawnOff = spawn and (flat(spawn.CFrame.Position) - HUB).Magnitude or -1
		flag("hub_spawn_unchanged", spawn ~= nil and spawnOff <= 0.15, spawnOff, 0.15)
		local spawnTop = spawn and spawn.CFrame.Position.Y + spawn.Size.Y / 2
		flag(
			"hub_spawn_terrace_unchanged",
			spawnTop ~= nil and math.abs(spawnTop - D.SpawnTop) <= 0.1,
			text(spawnTop),
			D.SpawnTop
		)

		-- retired (item 4: the L5 deck; item 3: the four bastion slots and their buds; item 7: the Great Sakura and its pit;
		-- WRS 4.5 Ground: the FloorRects growth parts)
		flag("hub_no_deck", area:FindFirstChild("Deck") == nil)
		flag("hub_no_bastions", find(area, "BasePart", "Bastion") == nil)
		local SpawnArea = require(Shared.SpawnArea)
		flag("hub_no_sakura_pit", SpawnArea.SAKURA_PIT == nil, SpawnArea.SAKURA_PIT and "SpawnArea.SAKURA_PIT" or 0, 0)
		flag("hub_no_floor_rects", SpawnArea.FloorRects == nil)
		local PlazaAssets = require(Shared.PlazaAssets)
		local sakura = 0
		for _, row in PlazaAssets.Placed do
			sakura += (row.Key == "GreatSakura" or string.find(row.Key, "Bud", 1, true)) and 1 or 0
		end
		flag("hub_no_great_sakura_or_buds", sakura == 0, sakura, 0)

		-- the plateau: walkable floor (top y 1) under every point inside the rim, but the sunken court, the terraces and the
		-- spawn terrace; nothing of the floor past the rim (WRS 4.5 Ground; item 9)
		local floors = {}
		for _, d in area:GetDescendants() do
			if d:IsA("BasePart") and d.CanCollide ~= false then
				local top = -math.huge
				for _, c in corners(d.CFrame, d.Size) do
					top = math.max(top, c.Y)
				end
				table.insert(floors, { Poly = footprint(d.CFrame, d.Size, -HUB), Top = top, Name = d.Name })
			end
		end
		local holes, firstHole, samples = 0, nil, 0
		for angle = -180, 165, 15 do
			local rim = rimFn and rimFn(angle) or D.RimAt(angle)
			for _, f in { 0.2, 0.4, 0.6, 0.8, 0.95 } do
				local p = D.At(angle, (rim - 3) * f)
				local inCourt = courtAt and (p - courtAt).Magnitude < D.Court.Rim / 2 + 1
				if not inCourt and p.Magnitude > 16 then
					samples += 1
					local walk = false
					for _, fl in floors do
						if fl.Top >= D.FloorTop - 0.1 and inside(p, fl.Poly) then
							walk = true
							break
						end
					end
					if not walk then
						holes += 1
						firstHole = firstHole or ("%d deg %.0f"):format(angle, (rim - 3) * f)
					end
				end
			end
		end
		flag(
			"hub_plateau_walkable",
			samples > 0 and holes == 0,
			holes == 0 and 0 or ("%d, first %s"):format(holes, firstHole),
			0
		)
		local pastRim, firstPast = 0, nil
		for _, d in area:GetChildren() do
			if d:IsA("BasePart") and string.sub(d.Name, 1, 5) == "Floor" then
				for _, c in corners(d.CFrame, d.Size) do
					local p = Vector2.new(c.X, c.Z) - HUB
					local a = D.Polar(p)
					local rim = rimFn and rimFn(a) or D.RimAt(a)
					if p.Magnitude > rim + 2 then
						pastRim += 1
						firstPast = firstPast or ("%s %.0f deg %.0f > %.0f"):format(d.Name, a, p.Magnitude, rim)
					end
				end
			end
		end
		flag("hub_floor_inside_rim", pastRim == 0, pastRim == 0 and 0 or firstPast, 0)
		local westOff = 0
		for _, d in baseParts(area) do
			if d.Name ~= "StartPad" and d.Name ~= "PadLink" then
				for _, c in corners(d.CFrame, d.Size) do
					westOff = math.min(westOff, c.X - HUB.X - D.RimMinX)
				end
			end
		end
		flag("hub_nothing_west_of_x_minus_92", westOff >= -0.05, westOff, 0)

		-- the runner lane round the whole rim, inset 6 (10 on the bank), 3 runners as today (item 10), detouring round the World
		-- Portal terrace's front and stairs (lead's choice, WRS 4.5: behind the terrace there are only about 3 studs to the rim).
		-- Shared/HubLayout.LanePath() is the lane's closed centre line (world x, z); away from the terrace it is the rim less the
		-- inset, along the detour it keeps Lane.TerraceGap off the terrace's footprint; the built strips lie on it.
		local terrace = D.Pieces.WorldPortalTerrace
		-- the terrace's front faces the spawn, turned 10 degrees left (option A, owner 2026-12-01, WRS 4.5)
		local tLook = D.Turned((-terrace.At).Unit, terrace.Turn)
		local tAcross = Vector2.new(-tLook.Y, tLook.X)
		local function terraceGap(p) -- plan distance from the terrace's footprint, 0 inside
			local d = p - terrace.At
			local dx = math.max(math.abs(d:Dot(tAcross)) - terrace.Size.X / 2, 0)
			local dz = math.max(math.abs(d:Dot(tLook)) - terrace.Size.Y / 2, 0)
			return math.sqrt(dx * dx + dz * dz)
		end
		local pathOk, path = false, nil
		if type(L.LanePath) == "function" then
			pathOk, path = pcall(L.LanePath)
		end
		path = pathOk and type(path) == "table" and #path >= 3 and path or nil
		flag("hub_lane_path", path ~= nil, path and #path or "no HubLayout.LanePath()", ">= 3 points")
		local function offPath(p)
			local best = math.huge
			for i, a in path or {} do
				best = math.min(best, segDist(p, a, path[i % #path + 1]))
			end
			return best
		end
		local insetAt = type(L.LaneInsetAt) == "function" and L.LaneInsetAt or nil
		flag("hub_lane_inset_function", insetAt ~= nil, insetAt and 1 or "no HubLayout.LaneInsetAt", 1)
		local ramp = type(L.Lane) == "table" and L.Lane.BankRamp
		flag("hub_lane_bank_ramp", type(ramp) == "number" and ramp > 0, text(ramp), "> 0 degrees")
		-- the ramp is smooth (no step over a stud between angles 1 degree apart) and keeps 6 off the bank, 10 on it
		if insetAt then
			local worstStep = 0
			for a = -180, 179 do
				worstStep = math.max(worstStep, math.abs(insetAt(a + 1) - insetAt(a)))
			end
			local ends = math.abs(insetAt(-90) - D.Lane.Inset) < 0.01
				and math.abs(insetAt(45) - D.Lane.BankInset) < 0.01
			flag("hub_lane_inset_ramps", worstStep <= 1, worstStep, 1)
			flag("hub_lane_inset_values", ends, ("%.2f %.2f"):format(insetAt(-90), insetAt(45)), "6 10")
		end
		local worstRimOff, worstRimAt, nearTerrace, detourGap = 0, nil, 0, math.huge
		local bins = {}
		for i, a in path or {} do
			local b = path[i % #path + 1]
			local n = math.max(1, math.ceil((b - a).Magnitude / 2))
			for k = 0, n - 1 do
				local p = a + (b - a) * (k / n)
				local ang = D.Polar(p)
				bins[math.floor((ang + 180) / 15) % 24] = true
				detourGap = math.min(detourGap, terraceGap(p))
				if terraceGap(p) <= D.Lane.DetourReach then
					nearTerrace += 1
				elseif insetAt then
					-- the inset ramps at the bank's edges (lead's choice, WRS 4.5 (proposed)): HubLayout.LaneInsetAt
					local rim = rimFn and rimFn(ang) or D.RimAt(ang)
					local off = math.abs(p.Magnitude - (rim - insetAt(ang)))
					if off > worstRimOff then
						worstRimOff, worstRimAt = off, ("%.0f deg"):format(ang)
					end
				end
			end
		end
		local covered = 0
		for _ in bins do
			covered += 1
		end
		flag("hub_lane_round_the_whole_rim", covered == 24, covered, 24)
		flag(
			"hub_lane_inset",
			path ~= nil and insetAt ~= nil and worstRimOff <= D.Lane.Tol,
			path == nil and "no path" or ("%.1f at %s"):format(worstRimOff, tostring(worstRimAt)),
			D.Lane.Tol
		)
		flag("hub_lane_detours_at_terrace", nearTerrace > 0, nearTerrace, "> 0 samples")
		flag(
			"hub_lane_detour_clear_of_terrace",
			path ~= nil and detourGap >= D.Lane.TerraceGap + 0.6, -- the strip's half width (1.2 wide)
			detourGap == math.huge and "no path" or detourGap,
			D.Lane.TerraceGap + 0.6
		)
		local strips = baseParts(area:FindFirstChild("OutlineTrack"))
		local worstStrip, worstStripAt = 0, nil
		for _, part in strips do
			local off = path and offPath(flat(part.CFrame.Position) - HUB) or math.huge
			if off > worstStrip then
				worstStrip, worstStripAt = off, part.Name
			end
		end
		flag(
			"hub_lane_strips_on_path",
			#strips > 0 and path ~= nil and worstStrip <= D.Lane.Tol,
			#strips == 0 and "no strips" or ("%.1f (%s)"):format(worstStrip, tostring(worstStripAt)),
			D.Lane.Tol
		)
	end)
end

------------------------------------------------------------------------------------------------------------------------
-- hub_leaderboards (item 2; LEADERBOARD_SPEC "Returning"; WRS 4.5 "Leaderboards", B1-B5)
------------------------------------------------------------------------------------------------------------------------
function Tests.hub_leaderboards()
	return scenario("hub_leaderboards", function(flag, cleanup)
		local Config = require(Shared.LeaderboardConfig)
		local Service = require(Server.LeaderboardService)
		local PlayerData = require(Server.PlayerData)
		local ids = {}
		for _, board in Config.Boards do
			table.insert(ids, board.Id)
		end
		flag(
			"boards_config_unchanged",
			table.concat(ids, " ") == "MoneyEarned Rolls RarestCharacter",
			table.concat(ids, " "),
			"MoneyEarned Rolls RarestCharacter"
		)
		local stores = {}
		for _, board in Config.Boards do
			table.insert(stores, board.Store)
		end
		flag(
			"boards_stores_unchanged",
			table.concat(stores, " ") == "LB_MoneyEarned_v1 LB_Rolls_v1 LB_RarestCar_v1",
			table.concat(stores, " ")
		)
		local live = type(Config.LIVE_BOARDS) == "table" and table.concat(Config.LIVE_BOARDS, " ") or "missing"
		flag(
			"boards_live_all_three",
			live == "MoneyEarned Rolls RarestCharacter",
			live,
			"MoneyEarned Rolls RarestCharacter"
		)

		-- the models: SpawnArea.Leaderboards/Board_<Id>, each its own model with a Panel and a SurfaceGui "Board". Geometry is
		-- judged on a fresh hub-local build; rendering on the live plaza when there is one (LeaderboardService.render reads
		-- Workspace.SpawnArea), else on the fresh build put there for the check.
		local area = build()
		local target = workspace:FindFirstChild("SpawnArea")
		if target == nil then
			area.Parent = workspace
			table.insert(cleanup, area)
			target = area
		end
		local folder = area:FindFirstChild("Leaderboards")
		flag("boards_folder", folder ~= nil, folder and 1 or "no SpawnArea.Leaderboards", 1)
		local boards = {}
		for _, id in ids do
			local sign = folder and folder:FindFirstChild("Board_" .. id)
			boards[id] = sign
			flag("board_model_" .. id, sign ~= nil and sign:IsA("Model"), sign and sign.ClassName or "missing", "Model")
			local gui = sign and sign:FindFirstChild("Board")
			flag("board_surface_gui_" .. id, gui ~= nil and gui:IsA("SurfaceGui"), gui and gui.ClassName or "missing")
			local panel = gui and (gui.Adornee or (gui.Parent and gui.Parent:IsA("BasePart") and gui.Parent))
			flag(
				"board_panel_" .. id,
				panel ~= nil and panel:IsA("BasePart") and panel.Name == "Panel",
				panel and panel.Name or "no adornee"
			)
			-- the panel's front (Face Front) toward the spawn
			local dot = panel and facesSpawn(panel.CFrame) or -1
			flag("board_faces_spawn_" .. id, dot >= 0.9, dot, 0.9)
			-- two columns per row (B1): Rank, Name, Value labels in Row1..Row10
			local bad = {}
			for i = 1, D.Board.Rows do
				local row = gui and gui:FindFirstChild("Row" .. i, true)
				local ok = row ~= nil
				for _, part in { "Rank", "Name", "Value" } do
					local label = row and row:FindFirstChild(part, true)
					ok = ok and label ~= nil and label:IsA("TextLabel")
				end
				if not ok then
					table.insert(bad, tostring(i))
				end
			end
			flag("board_rows_rank_name_value_" .. id, #bad == 0, #bad == 0 and 0 or table.concat(bad, " "), 0)
			flag("board_no_row_11_" .. id, gui == nil or gui:FindFirstChild("Row11", true) == nil)
			-- size as modelled (B3): 15.6 wide at the eaves, 20.8 tall
			local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
			for _, p in baseParts(sign) do
				for _, c in corners(p.CFrame, p.Size) do
					lo, hi = lo:Min(c), hi:Max(c)
				end
			end
			local tall = hi.Y - lo.Y
			flag(
				"board_height_" .. id,
				sign ~= nil and math.abs(tall - D.Board.Height) <= D.Board.Tol,
				sign and tall or "missing",
				D.Board.Height
			)
		end
		-- placed upper left (report.md: (35.0, 123.1), -63 / 128), read left to right from the spawn in config order
		local spot = folder and spotOf(folder)
		local off = spot and (spot - D.Pieces.Leaderboards.At).Magnitude or -1
		flag("boards_at_draft", spot ~= nil and off <= D.PosTol, off, D.PosTol)
		local order = true
		local prev = -math.huge
		for _, id in ids do
			local cf = frameOf(boards[id])
			local s = cf
				and (flat(cf.Position) - HUB):Dot(
					Vector2.new(-D.Pieces.Leaderboards.At.Y, D.Pieces.Leaderboards.At.X).Unit
				)
			-- the viewer's right while looking at the boards from the spawn is (-z, x) of the view direction
			order = order and s ~= nil and s > prev
			prev = s or prev
		end
		flag("boards_left_to_right_in_config_order", order)
		flag("boards_no_header", find(folder, "BillboardGui") == nil) -- B5

		-- rendering: two columns (B1), " rolls" (B4), "No data yet" on an empty board
		local rows = {}
		for i = 1, 12 do
			table.insert(rows, { key = tostring(900000 + i), value = 1000 - i * 7 })
		end
		local function fakeStore(empty)
			return function()
				return {
					GetSortedAsync = function()
						return {
							GetCurrentPage = function()
								return empty and {} or table.clone(rows)
							end,
						}
					end,
					SetAsync = function() end,
				}
			end
		end
		table.insert(cleanup, function()
			Service.SetStore(nil)
			Service.SetNameLookup(nil)
		end)
		Service.SetNameLookup(function(userId)
			return "Runner" .. tostring(userId % 1000)
		end)
		local shown = {}
		local targetFolder = target:FindFirstChild("Leaderboards")
		for _, id in ids do
			shown[id] = targetFolder and targetFolder:FindFirstChild("Board_" .. id)
		end
		Service.SetStore(fakeStore(false))
		Service.Refresh()
		for _, id in ids do
			local gui = shown[id] and shown[id]:FindFirstChild("Board")
			local wrong = {}
			for i = 1, D.Board.Rows do
				local row = gui and gui:FindFirstChild("Row" .. i, true)
				local rank = row and row:FindFirstChild("Rank", true)
				local name = row and row:FindFirstChild("Name", true)
				local value = row and row:FindFirstChild("Value", true)
				local want = "Runner" .. tostring((900000 + i) % 1000)
				local ok = rank ~= nil
					and string.find(rank.Text, tostring(i), 1, true) ~= nil
					and name ~= nil
					and name.Text == want
					and value ~= nil
					and value.Text ~= ""
					and string.find(value.Text, want, 1, true) == nil -- the value column holds no name
				if ok and id == "Rolls" then
					ok = string.sub(value.Text, -6) == " rolls"
				end
				if not ok then
					table.insert(
						wrong,
						("%d: %s | %s | %s"):format(
							i,
							rank and rank.Text or "-",
							name and name.Text or "-",
							value and value.Text or "-"
						)
					)
				end
			end
			flag("board_rows_render_" .. id, gui ~= nil and #wrong == 0, #wrong == 0 and 0 or wrong[1], 0)
		end
		Service.SetStore(fakeStore(true))
		Service.Refresh()
		for _, id in ids do
			local gui = shown[id] and shown[id]:FindFirstChild("Board")
			local row1 = gui and gui:FindFirstChild("Row1", true)
			local said = false
			for _, label in row1 and row1:GetDescendants() or {} do
				said = said or (label:IsA("TextLabel") and label.Text == Config.NO_DATA)
			end
			local row2 = gui and gui:FindFirstChild("Row2", true)
			local blank = true
			for _, label in row2 and row2:GetDescendants() or {} do
				blank = blank and (not label:IsA("TextLabel") or label.Text == "")
			end
			flag("board_empty_says_no_data_" .. id, said and blank)
		end

		-- writes: Money Earned and Most Rolls resume, Rarest continues; test saves and harness sessions skip them (4.24)
		local writes = {}
		Service.SetStore(function(storeName)
			return {
				SetAsync = function(_, userKey, score)
					table.insert(writes, storeName .. "=" .. tostring(score) .. "@" .. tostring(userKey))
				end,
				GetSortedAsync = function()
					error("not read here")
				end,
			}
		end)
		local p = playerAt(cleanup, 930001, 0)
		p:SetAttribute("MoneyEarned", 5000)
		p:SetAttribute("Rolls", 42)
		local owned = Instance.new("Folder")
		owned.Name = "GachaData"
		owned.Parent = p
		local rollable = require(Shared.CharacterCatalog).Rollable()
		local char = Instance.new("Folder")
		char.Name = rollable[#rollable].Id
		char.Parent = owned
		local oldTest = H.patch(PlayerData, "TestSave", "hub_leaderboards")
		local oldIso = PlayerData.Isolated
		local wroteTest = Service.Write(p)
		flag("board_write_skipped_test_save", wroteTest == false and #writes == 0, #writes, 0)
		PlayerData.TestSave = nil
		H.patch(PlayerData, "Isolated", true)
		local wroteIso = Service.Write(p)
		flag("board_write_skipped_harness_session", wroteIso == false and #writes == 0, #writes, 0)
		PlayerData.Isolated = false
		local wrote = Service.Write(p, nil)
		flag("board_write_all_three_live", wrote == true and #writes == 3, table.concat(writes, " "), 3)
		PlayerData.TestSave, PlayerData.Isolated = oldTest, oldIso
	end)
end

------------------------------------------------------------------------------------------------------------------------
-- hub_pedestals (item 3; WRS 4.5 table, B2, B5; design doc 4.24 Exclusive pedestal, still hidden)
------------------------------------------------------------------------------------------------------------------------
function Tests.hub_pedestals()
	return scenario("hub_pedestals", function(flag)
		local area = build()
		local row = area:FindFirstChild("GamepassPedestals")
		flag("pedestals_model", row ~= nil, row and 1 or "no SpawnArea.GamepassPedestals", 1)
		local named, others = {}, 0
		for _, d in row and row:GetDescendants() or {} do
			local n = tonumber(string.match(d.Name, "^Pedestal(%d+)$"))
			if n then
				named[n] = d
				others += n > 3 and 1 or 0
			end
		end
		local count = 0
		for _ in named do
			count += 1
		end
		flag("pedestals_exactly_three", count == D.Pedestal.Count and others == 0, count, D.Pedestal.Count)
		flag("pedestals_no_prompt", find(row, "ProximityPrompt") == nil)
		local figures = {}
		for _, d in row and row:GetDescendants() or {} do
			local figure = d:IsA("Humanoid")
				or d:IsA("Model") and (d.Name == "Runner" or d.Name == "Statue" or d.Name == "Merchant" or d.Name == "Rig")
				or string.find(d.Name, "Bud", 1, true) ~= nil
				or string.find(d.Name, "Statue", 1, true) ~= nil
			if figure then
				table.insert(figures, d.Name)
			end
		end
		flag("pedestals_no_figure_or_bud", #figures == 0, #figures == 0 and 0 or table.concat(figures, " "), 0)
		flag("pedestals_no_header", find(row, "BillboardGui") == nil) -- B5
		local centre = row and spotOf(row)
		local off = centre and (centre - D.Pieces.Pedestals.At).Magnitude or -1
		flag("pedestals_at_draft", centre ~= nil and off <= D.PosTol, off, D.PosTol)
		-- each faces the spawn ("Face the spawn", owner 2026-11-30)
		local viewDir = centre and centre.Unit or D.Pieces.Pedestals.At.Unit
		local viewRight = Vector2.new(-viewDir.Y, viewDir.X)
		local across = {}
		for i = 1, 3 do
			local cf = frameOf(named[i])
			local dot = facesSpawn(cf)
			flag("pedestal" .. i .. "_faces_spawn", dot >= D.Pedestal.FaceMin, dot, D.Pedestal.FaceMin)
			across[i] = cf and (flat(cf.Position) - HUB):Dot(viewRight) or nil
			local aura = named[i] and named[i]:GetAttribute("Aura")
			flag("pedestal" .. i .. "_aura", aura == D.Pedestal.Auras[i], text(aura), D.Pedestal.Auras[i])
		end
		-- seen from the front (from the spawn), 1 is the left one, then 2, then 3 (B2)
		flag(
			"pedestal1_left_seen_from_front",
			across[1] ~= nil
				and across[2] ~= nil
				and across[3] ~= nil
				and across[1] < across[2]
				and across[2] < across[3],
			("%s %s %s"):format(text(across[1]), text(across[2]), text(across[3])),
			"1 < 2 < 3"
		)
		-- 7 across, 4 apart: neighbours' centres 11 apart
		for i = 1, 2 do
			local a, b = frameOf(named[i]), frameOf(named[i + 1])
			local gap = a and b and (flat(a.Position) - flat(b.Position)).Magnitude or -1
			local want = D.Pedestal.Across + D.Pedestal.Gap
			flag("pedestals_spacing_" .. i, math.abs(gap - want) <= 1, gap, want)
		end
		-- pedestal 1 is the Saitamo pedestal's place; the statue stays hidden (EXCLUSIVE_PEDESTAL_LIVE false)
		local Pieces = require(Shared.PlazaPieces)
		flag("saitamo_still_hidden", Pieces.EXCLUSIVE_PEDESTAL_LIVE == false, tostring(Pieces.EXCLUSIVE_PEDESTAL_LIVE))
		local exclusive = require(Shared.PlazaAssets).Exclusive
		local one = frameOf(named[1])
		local moved = exclusive and one and (flat(exclusive.Pos) - (flat(one.Position) - HUB)).Magnitude or -1
		flag("saitamo_spot_is_pedestal1", moved >= 0 and moved <= 1, moved, 1)
		local face = exclusive and exclusive.Face and flat(exclusive.Face)
		local toSpawn = exclusive and (-flat(exclusive.Pos)).Unit
		local dot = face and face.Magnitude > 1e-3 and face.Unit:Dot(toSpawn) or -1
		flag("saitamo_faces_spawn", dot >= D.Pedestal.FaceMin, dot, D.Pedestal.FaceMin)
		-- no lotus bud anywhere in the plan (item 3)
		local plan = Pieces.Plan(require(Shared.PlazaAssets), false)
		local buds = 0
		for _, r0 in plan.Placed do
			buds += string.find(r0.Key, "Bud", 1, true) and 1 or 0
		end
		flag("pedestals_no_bud_planned", buds == 0, buds, 0)
	end)
end

------------------------------------------------------------------------------------------------------------------------
-- hub_altar_court (item 5; WRS 4.5 "Summon altar court", A1-A4)
------------------------------------------------------------------------------------------------------------------------
function Tests.hub_altar_court()
	return scenario("hub_altar_court", function(flag)
		local L = layout() or {}
		local court = type(L.Court) == "table" and L.Court or {}
		flag(
			"court_config",
			court.Floor == D.Court.Floor and court.Rim == D.Court.Rim and court.Sunken == D.Court.Sunken,
			("%s %s %s"):format(text(court.Floor), text(court.Rim), text(court.Sunken)),
			"98 104 4"
		)
		flag(
			"court_config_stairs",
			type(court.Stairs) == "number" and math.abs(court.Stairs - D.Court.Stairs) <= D.Court.StairsTol,
			text(court.Stairs),
			D.Court.Stairs
		)
		local area = build()
		local model = area:FindFirstChild("AltarCourt")
		flag("court_model", model ~= nil, model and 1 or "no SpawnArea.AltarCourt", 1)
		local centre = model and spotOf(model) or D.Pieces.AltarCourt.At
		local off = model and (centre - D.Pieces.AltarCourt.At).Magnitude or -1
		flag("court_at_draft", model ~= nil and off <= D.PosTol, off, D.PosTol)
		local a = D.Polar(centre)
		flag("court_behind_spawn", math.abs(a) >= 175, a, ">= 175")
		-- the altar mesh stays at the court's centre (built on the existing altar, item 5)
		local altar = area:FindFirstChild("SidekickAltar")
		local spot = find(altar, "Attachment", "ModelSpot")
		local spotOff = spot and (flat(spot.WorldCFrame.Position) - HUB - centre).Magnitude or -1
		flag("court_altar_at_centre", spot ~= nil and spotOff <= 1, spotOff, 1) -- as plaza_build's altar_model_spot_centred
		local world = require(Shared.WorldConfig).Id
		local look = altar and altar:GetAttribute("Look")
		flag("court_altar_of_this_world", altar ~= nil, text(look))

		-- the sunken paved floor: 98 across, 4 under the plaza floor
		local floorTop = D.FloorTop - D.Court.Sunken
		local floorParts = {}
		for _, d in model and model:GetDescendants() or {} do
			if d:IsA("BasePart") and d.Name == "CourtFloor" and d.CanCollide ~= false then
				table.insert(floorParts, d)
			end
		end
		local reach, badTop = 0, 0
		for _, p in floorParts do
			local top = -math.huge
			for _, c in corners(p.CFrame, p.Size) do
				top = math.max(top, c.Y)
				reach = math.max(reach, (Vector2.new(c.X, c.Z) - HUB - centre).Magnitude)
			end
			badTop += math.abs(top - floorTop) <= 0.1 and 0 or 1
		end
		flag("court_floor_parts", #floorParts > 0, #floorParts, "> 0")
		flag("court_floor_top", #floorParts > 0 and badTop == 0, badTop, 0)
		-- the floor reaches r 49 (a disc of boxes reaches its corners a little further)
		local r = D.Court.Floor / 2
		flag("court_floor_reach", reach >= r - D.Court.Tol and reach <= r * 1.1 + D.Court.Tol, reach, r)
		-- sunken: no walkable plateau part over the court disc, outside the altar and the court's own pieces
		local over, firstOver = 0, nil
		for _, d in area:GetDescendants() do
			local own = (model and d:IsDescendantOf(model)) or (altar and d:IsDescendantOf(altar))
			if d:IsA("BasePart") and not own and d.CanCollide ~= false then
				local poly = footprint(d.CFrame, d.Size, -HUB)
				for _, rad in { 10, 25, 40 } do
					for k = 0, 7 do
						local q = centre + Vector2.new(math.cos(k * math.pi / 4), math.sin(k * math.pi / 4)) * rad
						if inside(q, poly) then
							over += 1
							firstOver = firstOver or d.Name
						end
					end
				end
			end
		end
		flag("court_sunken_no_plateau_over_it", over == 0, over == 0 and 0 or firstOver, 0)

		-- wide stairs from the plateau, on the spawn side, walkable (steps no more than StepMax, tops from the floor to the court)
		local stairs = {}
		for _, d in model and model:GetDescendants() or {} do
			if d:IsA("BasePart") and d.Name == "Stair" and d.CanCollide ~= false then
				table.insert(stairs, d)
			end
		end
		flag("court_stairs", #stairs >= 4, #stairs, ">= 4")
		local toSpawn = (-centre).Unit
		local sum = Vector2.zero
		for _, s in stairs do
			sum += flat(s.CFrame.Position) - HUB - centre
		end
		local dir = #stairs > 0 and sum.Magnitude > 1e-3 and (sum / #stairs).Unit or Vector2.zero
		flag("court_stairs_toward_spawn", dir:Dot(toSpawn) >= 0.9, dir:Dot(toSpawn), 0.9)
		table.sort(stairs, function(x, y)
			return (flat(x.CFrame.Position) - HUB - centre).Magnitude
				> (flat(y.CFrame.Position) - HUB - centre).Magnitude
		end)
		local tops, widest = {}, 0
		local across = Vector2.new(-toSpawn.Y, toSpawn.X)
		for _, s in stairs do
			local top, lo, hi = -math.huge, math.huge, -math.huge
			for _, c in corners(s.CFrame, s.Size) do
				top = math.max(top, c.Y)
				local v = (Vector2.new(c.X, c.Z) - HUB):Dot(across)
				lo, hi = math.min(lo, v), math.max(hi, v)
			end
			table.insert(tops, top)
			widest = math.max(widest, hi - lo)
		end
		local worstRise = 0
		for i = 2, #tops do
			worstRise = math.max(worstRise, tops[i - 1] - tops[i])
		end
		local descends = #tops >= 2
		for i = 2, #tops do
			descends = descends and tops[i] <= tops[i - 1] + 0.01
		end
		flag("court_stairs_descend", descends)
		flag("court_stairs_step_walkable", #tops >= 2 and worstRise <= D.Court.StepMax, worstRise, D.Court.StepMax)
		flag(
			"court_stairs_reach_floor_and_court",
			#tops >= 2 and tops[1] >= D.FloorTop - 0.6 and tops[#tops] <= floorTop + D.Court.StepMax + 0.01,
			#tops >= 2 and ("%.2f .. %.2f"):format(tops[1], tops[#tops]) or "missing",
			("%.1f .. %.1f"):format(D.FloorTop, floorTop)
		)
		flag("court_stairs_wide", math.abs(widest - D.Court.Stairs) <= D.Court.StairsTol, widest, D.Court.Stairs)

		-- the prompt reachable from the court floor (SIDEKICK_SPEC: walking up opens the page)
		local prompt = find(altar, "ProximityPrompt", "OpenSidekicks")
		flag("court_prompt", prompt ~= nil)
		local solids = {}
		for _, d in altar and altar:GetDescendants() or {} do
			if d:IsA("BasePart") and d.CanCollide ~= false then
				local top = -math.huge
				for _, c in corners(d.CFrame, d.Size) do
					top = math.max(top, c.Y)
				end
				if top > floorTop + 0.6 then
					table.insert(solids, footprint(d.CFrame, d.Size, -HUB))
				end
			end
		end
		local best = math.huge
		if prompt and prompt.Parent and prompt.Parent:IsA("BasePart") then
			local at = prompt.Parent.CFrame.Position
			for x = -r, r, 2 do
				for z = -r, r, 2 do
					local q = centre + Vector2.new(x, z)
					if (q - centre).Magnitude <= r - 1.5 then
						local blocked = false
						for _, poly in solids do
							if inside(q, poly) then
								blocked = true
								break
							end
						end
						if not blocked then
							local stand = Vector3.new(q.X + HUB.X, floorTop + 3, q.Y + HUB.Y)
							best = math.min(best, (stand - at).Magnitude)
						end
					end
				end
			end
		end
		local reachP = prompt and prompt.MaxActivationDistance or 0
		flag("court_prompt_reachable", best <= reachP - 0.5, best == math.huge and "missing" or best, reachP - 0.5)
		-- the open look in this world, no lock spot (item 5: the locked look is scrapped)
		local wantLook = world == 1 and "GreatLotus" or "TwinRoof"
		flag("court_no_lock_spot", find(altar, "Attachment", "LockSpot") == nil)
		flag("court_look_world", look == nil or look == wantLook, text(look), wantLook)
	end)
end

------------------------------------------------------------------------------------------------------------------------
-- hub_altar_eligibility (item 5; SIDEKICK_SPEC "Summon altar"): rebirth 1 denied, no summon page; rebirth 2 opens it;
-- the open look in both worlds; rebirth read from the server's value
------------------------------------------------------------------------------------------------------------------------
function Tests.hub_altar_eligibility()
	return scenario("hub_altar_eligibility", function(flag, cleanup)
		local L = layout() or {}
		local need = type(L.Eligibility) == "table" and L.Eligibility.Altar
		flag("altar_rebirth_config", need == D.Rebirth.Altar, text(need), D.Rebirth.Altar)
		local Sidekick = require(Shared.SidekickConfig)
		flag("altar_rebirth_is_summon_unlock", Sidekick.UnlockRebirth == D.Rebirth.Altar, Sidekick.UnlockRebirth, 2)
		local prompts = type(L.Prompts) == "table" and L.Prompts or {}
		local row = prompts.OpenSidekicks or {}
		flag("altar_prompt_config", row.Open == "Sidekicks" and row.Rebirth == "Altar", text(row.Open))
		local denied = type(L.Denied) == "table" and L.Denied.Altar
		flag("altar_denied_text", type(denied) == "string" and #denied > 0, text(denied))

		local HP = hubPrompts()
		flag("hub_prompts_module", HP ~= nil, HP and 1 or "no Server/HubPrompts", 1)
		local decide = HP and type(HP.Decide) == "function" and HP.Decide or nil
		flag("hub_prompts_decide", decide ~= nil)
		local low = playerAt(cleanup, 931001, 1)
		local high = playerAt(cleanup, 931002, 2)
		local function ask(p, ...)
			if not decide then
				return nil
			end
			local ok, res = pcall(decide, p, "OpenSidekicks", ...)
			return ok and res or nil
		end
		local r1 = ask(low)
		flag(
			"altar_rebirth1_denied",
			type(r1) == "table" and r1.Open == nil and type(r1.Denied) == "string" and #r1.Denied > 0,
			type(r1) == "table" and text(r1.Denied or r1.Open) or text(r1),
			"a denied message"
		)
		flag(
			"altar_rebirth1_denied_text_is_config",
			type(r1) == "table" and r1.Denied == denied,
			r1 and text(r1.Denied)
		)
		flag("altar_rebirth1_no_summon_page", not (type(r1) == "table" and r1.Open == "Sidekicks"))
		local r2 = ask(high)
		flag(
			"altar_rebirth2_opens_summon_page",
			type(r2) == "table" and r2.Open == "Sidekicks" and r2.Denied == nil,
			type(r2) == "table" and text(r2.Open or r2.Denied) or text(r2),
			"Sidekicks"
		)
		-- the server's own value: extra arguments (anything a client could send) change nothing, and the attribute does
		local claimed = ask(low, 99)
		flag(
			"altar_ignores_claimed_rebirth",
			type(claimed) == "table" and claimed.Open == nil and claimed.Denied ~= nil
		)
		low:SetAttribute("RebirthLevel", 2)
		local raised = ask(low)
		flag("altar_reads_server_rebirth", type(raised) == "table" and raised.Open == "Sidekicks")
		low:SetAttribute("RebirthLevel", 1)
		-- the server answers the prompt itself: Triggered decides and sends the result to that player only
		local sent = {}
		if HP and type(HP.Triggered) == "function" and HP.Send ~= nil then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "OpenSidekicks"
			local holder = Instance.new("Part")
			prompt.Parent = holder
			holder.Parent = workspace
			table.insert(cleanup, holder)
			local before = HP.Send
			H.patch(HP, "Send", function(p, result)
				table.insert(sent, { p, result })
			end)
			pcall(HP.Triggered, prompt, low)
			pcall(HP.Triggered, prompt, high)
			H.patch(HP, "Send", before)
		end
		flag(
			"altar_triggered_sends_per_player",
			#sent == 2
				and sent[1][1] == low
				and sent[1][2].Denied ~= nil
				and sent[2][1] == high
				and sent[2][2].Open == "Sidekicks",
			#sent,
			2
		)

		-- the open look in both worlds: no locked mesh planned, the open one placed, the look never hides it
		local WorldConfig = require(Shared.WorldConfig)
		local Pieces = require(Shared.PlazaPieces)
		local Layout = require(Shared.PlazaAssets)
		local oldWorld = WorldConfig.Id
		local ids = {}
		for key, r0 in Pieces.Assets do
			ids[key], r0.Asset = r0.Asset, 1
		end
		local okRun, err = pcall(function()
			for _, w in { 1, 2 } do
				WorldConfig.Id = w
				local mine = w == 1 and "AltarGreatLotus" or "AltarTwinRoof"
				for _, gateLocked in { true, false } do
					local plan = Pieces.Plan(Layout, gateLocked)
					local locked, open = 0, 0
					for _, r0 in plan.Placed do
						if string.sub(r0.Key, 1, 5) == "Altar" and string.find(r0.Key, "Locked", 1, true) then
							locked += 1
						end
						open += (r0.Key == mine .. "Unlocked" or r0.Key == mine .. "Open" or r0.Key == mine) and 1 or 0
					end
					local key = ("altar_w%d_%s_"):format(w, gateLocked and "a" or "b")
					flag(key .. "no_locked_mesh", locked == 0, locked, 0)
					flag(key .. "open_mesh_once", open == 1, open, 1)
				end
				local area = require(Shared.SpawnArea).Build(CFrame.new())
				local altar = area:FindFirstChild("SidekickAltar")
				flag(("altar_w%d_no_lock_spot"):format(w), find(altar, "Attachment", "LockSpot") == nil)
				local lockedTag = Pieces.ALTAR_TAGS and Pieces.ALTAR_TAGS.Locked
				local tagged = 0
				for _, d in altar and altar:GetDescendants() or {} do
					tagged += lockedTag and CollectionService:HasTag(d, lockedTag) and 1 or 0
				end
				flag(("altar_w%d_no_locked_parts"):format(w), tagged == 0, tagged, 0)
			end
		end)
		WorldConfig.Id = oldWorld
		for key, r0 in Pieces.Assets do
			r0.Asset = ids[key]
		end
		flag("altar_worlds_ran", okRun, okRun and 1 or tostring(err))
		-- a client below rebirth 2 shows the open altar too (Shared/PlazaPieceLook: no per-player locked look)
		local Look = H.module(Shared, "PlazaPieceLook")
		local openTag = Pieces.ALTAR_TAGS and (Pieces.ALTAR_TAGS.Open or Pieces.ALTAR_TAGS.Unlocked)
		if Look and openTag and not workspace:FindFirstChild("SpawnArea") then
			local part = Instance.new("Part")
			part.Name = "Body"
			CollectionService:AddTag(part, openTag)
			part.Parent = workspace
			table.insert(cleanup, part)
			if type(Look.Altar) == "function" then
				pcall(Look.Altar, true) -- what a rebirth-1 client called before the change
			end
			flag("altar_open_look_for_everyone", (part.Transparency or 0) == 0, part.Transparency or 0, 0)
		end
	end)
end

------------------------------------------------------------------------------------------------------------------------
-- hub_boss_gate_eligibility (item 8; design doc 4.37; WRS 4.5 "Boss Gate")
------------------------------------------------------------------------------------------------------------------------
function Tests.hub_boss_gate_eligibility()
	return scenario("hub_boss_gate_eligibility", function(flag, cleanup)
		local Gate = require(Shared.BossGateConfig)
		local liveIn = type(Gate.LIVE_IN) == "table" and Gate.LIVE_IN or {}
		flag(
			"boss_gate_live_in_both_worlds",
			liveIn[1] == true and liveIn[2] == true,
			("%s %s"):format(text(liveIn[1]), text(liveIn[2])),
			"true true"
		)
		flag("boss_gate_live_here", Gate.LIVE == true)
		local Guide = H.module(Shared, "BossGuideConfig")
		local guideIn = Guide and type(Guide.LIVE_IN) == "table" and Guide.LIVE_IN or {}
		flag(
			"gojio_world2_only",
			guideIn[1] ~= true and guideIn[2] == true,
			("%s %s"):format(text(guideIn[1]), text(guideIn[2])),
			"false true"
		)
		-- built on the ahead-left terrace, facing the spawn (item 8)
		local L = layout() or {}
		local P = type(L.Positions) == "table" and L.Positions or {}
		local spotOff = typeof(P.BossGate) == "Vector2" and (Gate.SPOT - P.BossGate).Magnitude or -1
		flag("boss_gate_spot_from_layout", spotOff >= 0 and spotOff <= 0.01, spotOff, 0)
		local area = build()
		local gate = area:FindFirstChild("BossGate")
		flag("boss_gate_built", gate ~= nil)
		local terrace = area:FindFirstChild("BossTerrace")
		flag("boss_terrace_built", terrace ~= nil, terrace and 1 or "no SpawnArea.BossTerrace", 1)
		local gateAt = spotOf(gate)
		local tf = frameOf(terrace)
		local onTerrace = false
		if gateAt and tf then
			local loc = tf:PointToObjectSpace(Vector3.new(gateAt.X + HUB.X, tf.Position.Y, gateAt.Y + HUB.Y))
			local size = D.Pieces.BossTerrace.Size
			onTerrace = math.abs(loc.X) <= size.X / 2 and math.abs(loc.Z) <= size.Y / 2
		end
		flag("boss_gate_on_terrace", onTerrace, gateAt and tostring(gateAt) or "missing")
		local a = gateAt and D.Polar(gateAt)
		flag("boss_gate_ahead_left", a ~= nil and a < -15 and a > -75, a or "missing", "-75 .. -15")
		local dot = facesSpawn(frameOf(gate))
		flag("boss_gate_faces_spawn", dot >= 0.98, dot, 0.98)
		local terraceTop = -math.huge
		for _, p in baseParts(terrace) do
			if p.CanCollide ~= false then
				for _, c in corners(p.CFrame, p.Size) do
					terraceTop = math.max(terraceTop, c.Y)
				end
			end
		end
		flag("boss_terrace_raised", terraceTop >= D.FloorTop + 2, terraceTop, D.FloorTop + 2)
		flag("boss_terrace_stairs", find(terrace, "BasePart", "Stair") ~= nil)
		local prompt = find(gate, "ProximityPrompt", Gate.PROMPT)
		flag("boss_gate_prompt_for_anybody", prompt ~= nil and prompt.Enabled ~= false)

		-- the rule (item 8): rebirth 1 gets the locked message, rebirth 2 with a Sidekick during an event opens the Bosses popup
		local need = type(L.Eligibility) == "table" and L.Eligibility.BossGate
		flag("boss_gate_rebirth_config", need == D.Rebirth.BossGate, text(need), D.Rebirth.BossGate)
		local deniedText = type(L.Denied) == "table" and L.Denied.BossGate
		flag(
			"boss_gate_denied_text",
			type(deniedText) == "string" and string.find(deniedText, "Rebirth 2", 1, true) ~= nil,
			text(deniedText),
			D.GateDenied
		)
		local row = type(L.Prompts) == "table" and L.Prompts[Gate.PROMPT] or {}
		flag("boss_gate_prompt_config", row.Open == "Bosses" and row.Rebirth == "BossGate", text(row.Open))
		-- the Bosses button and the invite keep their own rules (rebirth 1, design doc 4.36)
		flag("bosses_button_rule_unchanged", require(Shared.SidekickConfig).HudFromRebirth == 1)

		local HP = hubPrompts()
		flag("hub_prompts_module", HP ~= nil, HP and 1 or "no Server/HubPrompts", 1)
		local phase = ReplicatedStorage:GetAttribute("BossEventPhase")
		if phase == nil then
			ReplicatedStorage:SetAttribute("BossEventPhase", "Prep")
			table.insert(cleanup, function()
				ReplicatedStorage:SetAttribute("BossEventPhase", nil)
			end)
		end
		-- a rebirth-2 player with an equipped Sidekick, through the real services (as rules_audit_boss sets one up)
		local equipped = false
		local high = playerAt(cleanup, 932002, 2)
		local okSetup, setupErr = pcall(function()
			local module = Server.PlayerData:Clone()
			module.Name, module.Parent = "ServerTestHubGateData", Server
			table.insert(cleanup, module)
			local data = require(module)
			local store = H.store()
			data.SetStore(store)
			store.data[data.KeyFor(932003)] = { Version = 19 }
			local p = H.player(cleanup, 932003)
			data.Load(p, 932003)
			p:SetAttribute("RebirthLevel", 2)
			local gacha, sidekick = require(Server.GachaService), require(Server.SidekickService)
			local rollable = require(Shared.CharacterCatalog).Rollable()
			gacha.Grant(p, rollable[1].Id)
			local _, entry = sidekick.Grant(p, "side_knight")
			equipped = sidekick.Equip(p, rollable[1].Id, entry) == true
			high = p
		end)
		flag(
			"boss_gate_setup_sidekick_equipped",
			okSetup and equipped,
			okSetup and tostring(equipped) or tostring(setupErr)
		)
		local low = playerAt(cleanup, 932001, 1)
		local function ask(p)
			if not (HP and type(HP.Decide) == "function") then
				return nil
			end
			local ok, res = pcall(HP.Decide, p, Gate.PROMPT)
			return ok and res or nil
		end
		local r1 = ask(low)
		flag(
			"boss_gate_rebirth1_locked_message",
			type(r1) == "table" and r1.Open == nil and type(r1.Denied) == "string" and r1.Denied == deniedText,
			type(r1) == "table" and text(r1.Denied or r1.Open) or text(r1),
			text(deniedText)
		)
		local r2 = ask(high)
		flag(
			"boss_gate_rebirth2_opens_bosses_popup",
			type(r2) == "table" and r2.Open == "Bosses" and r2.Denied == nil,
			type(r2) == "table" and text(r2.Open or r2.Denied) or text(r2),
			"Bosses"
		)
		-- with no event (owner 2026-11-30, WRS 4.5 "Build answers"): rebirth 2+ still opens the popup (the teleport is only in
		-- the event window); below rebirth 2 still denied. Judged only when this test owns the phase (never a live event's).
		if phase == nil then
			ReplicatedStorage:SetAttribute("BossEventPhase", nil)
			local q2, q1 = ask(high), ask(low)
			flag(
				"boss_gate_rebirth2_no_event_opens_bosses_popup",
				type(q2) == "table" and q2.Open == "Bosses" and q2.Denied == nil,
				type(q2) == "table" and text(q2.Open or q2.Denied) or text(q2),
				"Bosses"
			)
			flag(
				"boss_gate_rebirth1_no_event_denied",
				type(q1) == "table" and q1.Open == nil and q1.Denied == deniedText,
				type(q1) == "table" and text(q1.Denied or q1.Open) or text(q1),
				text(deniedText)
			)
		end
	end)
end

------------------------------------------------------------------------------------------------------------------------
-- hub_items_prompt (item 6; WRS 4.5 "Stalls", S1): Items opens the Market on its Potions tab; the Team stall keeps "Team"
------------------------------------------------------------------------------------------------------------------------
local function stallChecks(flag, cleanup, area, promptName, pieceKey)
	local want = D.Prompts[promptName]
	local model = area:FindFirstChild(want.Model)
	flag(promptName .. "_model", model ~= nil, model and 1 or "no SpawnArea." .. want.Model, 1)
	local prompt = find(model, "ProximityPrompt", promptName)
	flag(promptName .. "_prompt", prompt ~= nil)
	flag(
		promptName .. "_action",
		prompt ~= nil and prompt.ActionText == want.Action,
		prompt and prompt.ActionText or "missing",
		want.Action
	)
	flag(
		promptName .. "_key_e",
		prompt ~= nil and prompt.KeyboardKeyCode == Enum.KeyCode.E and prompt.HoldDuration == 0
	)
	if want.Object then
		flag(
			promptName .. "_object",
			prompt ~= nil and prompt.ObjectText == want.Object,
			prompt and prompt.ObjectText or "missing",
			want.Object
		)
	end
	if want.Distance then
		flag(
			promptName .. "_distance",
			prompt ~= nil and prompt.MaxActivationDistance == want.Distance,
			prompt and prompt.MaxActivationDistance or "missing",
			want.Distance
		)
	end
	local at = spotOf(model)
	local off = at and (at - D.Pieces[pieceKey].At).Magnitude or -1
	flag(promptName .. "_at_draft", at ~= nil and off <= D.PosTol, off, D.PosTol)
	flag(promptName .. "_right_side", at ~= nil and at:Dot(D.Right) > 0, at and at:Dot(D.Right) or "missing", "> 0")
	local look = prompt and prompt.Parent and prompt.Parent:IsA("BasePart") and prompt.Parent.CFrame
	local dot = look and facesSpawn(look) or facesSpawn(frameOf(model))
	flag(promptName .. "_faces_spawn", dot >= 0.98, dot, 0.98)
	-- the keeper (S1), the same in both worlds, a tweaked name (design doc 5)
	local cast = H.module(Shared, "PlazaMerchants") or {}
	local keeper = cast[want.Model]
	flag(
		promptName .. "_keeper",
		keeper ~= nil and keeper.Id == want.Keeper,
		keeper and text(keeper.Id) or "missing",
		want.Keeper
	)
	local spec = require(Shared.CharacterCatalog).Get(want.Keeper)
	flag(promptName .. "_keeper_name", spec ~= nil and spec.Name == D.KeeperNames[want.Keeper], spec and spec.Name)
	-- the server decides what opens, for anybody (no rebirth rule)
	local L = layout() or {}
	local row = type(L.Prompts) == "table" and L.Prompts[promptName] or {}
	flag(
		promptName .. "_config",
		row.Model == want.Model
			and row.Action == want.Action
			and row.Open == want.Open
			and row.Tab == want.Tab
			and row.Rebirth == nil,
		("%s %s %s %s"):format(text(row.Model), text(row.Action), text(row.Open), text(row.Tab))
	)
	local HP = hubPrompts()
	local res = nil
	if HP and type(HP.Decide) == "function" then
		local ok, r0 = pcall(HP.Decide, playerAt(cleanup, 933000 + #cleanup, 0), promptName)
		res = ok and r0 or nil
	end
	flag(
		promptName .. "_opens_" .. want.Open .. (want.Tab and "_" .. want.Tab or ""),
		type(res) == "table" and res.Open == want.Open and res.Tab == want.Tab and res.Denied == nil,
		type(res) == "table" and ("%s %s"):format(text(res.Open), text(res.Tab)) or text(res),
		want.Open .. " " .. text(want.Tab)
	)
	return row
end

function Tests.hub_items_prompt()
	return scenario("hub_items_prompt", function(flag, cleanup)
		local area = build()
		local row = stallChecks(flag, cleanup, area, "OpenItems", "Items")
		flag("OpenItems_header", type(row.Header) == "string" and #row.Header > 0, text(row.Header)) -- "Yes, both"
		stallChecks(flag, cleanup, area, "OpenTeam", "Team")
		-- the Items stall is the new potion stall: no H1-era PotionsStall or OpenPotions comes back
		flag(
			"items_not_potions_stall",
			area:FindFirstChild("PotionsStall") == nil and find(area, "ProximityPrompt", "OpenPotions") == nil
		)
	end)
end

function Tests.hub_quests_prompt()
	return scenario("hub_quests_prompt", function(flag, cleanup)
		local area = build()
		local row = stallChecks(flag, cleanup, area, "OpenQuests", "Quests")
		flag("OpenQuests_header", type(row.Header) == "string" and #row.Header > 0, text(row.Header)) -- "Yes, both"
	end)
end

------------------------------------------------------------------------------------------------------------------------
-- hub_road_clearance (item 9; WRS 4.5 "Nothing of the hub or its terrain comes within 2 studs of any road"), both worlds
------------------------------------------------------------------------------------------------------------------------
function Tests.hub_road_clearance()
	return scenario("hub_road_clearance", function(flag, _, r)
		local L = layout() or {}
		local need = type(L.ROAD_CLEARANCE) == "number" and L.ROAD_CLEARANCE or D.RoadClearance
		flag("road_clearance_config", L.ROAD_CLEARANCE == D.RoadClearance, text(L.ROAD_CLEARANCE), D.RoadClearance)
		local roads = roadPolys()
		flag("road_pieces", #roads > 0, #roads, "> 0")
		-- only roads near the hub matter; broad-phase by distance from the spawn
		local near = {}
		for _, road in roads do
			if road.Centre.Magnitude < 420 then
				table.insert(near, road)
			end
		end
		local function worstOf(polys)
			local best, which = math.huge, nil
			for _, item in polys do
				for _, road in near do
					local d = polyDist(item.Poly, road.Poly)
					if d < best then
						best, which = d, ("%s / Track %d"):format(item.Name, road.Track)
					end
				end
			end
			return best, which
		end
		-- every part of the built hub (the pad and its link to Track 1 exempt)
		local area = build()
		local parts = {}
		for _, d in baseParts(area) do
			local exempt = d.Name == "StartPad" or d.Name == "PadLink" or (d.Parent and d.Parent.Name == "PadLink")
			if not exempt then
				table.insert(parts, { Name = d:GetFullName(), Poly = footprint(d.CFrame, d.Size, -HUB) })
			end
		end
		local g, which = worstOf(parts)
		flag("hub_parts_clear_of_roads", #parts > 0 and g >= need - 0.01, ("%.2f %s"):format(g, tostring(which)), need)
		-- every mesh the shipped dressing plan stands (its boxes at Pos facing Face, an asset's front is +Z)
		local Pieces, Layout = require(Shared.PlazaPieces), require(Shared.PlazaAssets)
		local plan = Pieces.Plan(Layout, true)
		local boxes = {}
		for _, row in plan.Placed do
			local asset = plan.Assets[row.Key]
			if typeof(row.Pos) == "Vector3" and asset and asset.Parts then
				local face = typeof(row.Face) == "Vector3" and Vector3.new(row.Face.X, 0, row.Face.Z) or Vector3.zAxis
				face = face.Magnitude > 1e-3 and face.Unit or Vector3.zAxis
				local right = Vector3.new(face.Z, 0, -face.X)
				for _, p in asset.Parts do
					local centre = row.Pos + right * p.Center.X + face * p.Center.Z
					local cf = CFrame.fromMatrix(centre, right, Vector3.yAxis, face)
					table.insert(boxes, { Name = row.Key, Poly = footprint(cf, p.Size) })
				end
			end
		end
		local gm, whichMesh = worstOf(boxes)
		flag(
			"hub_meshes_clear_of_roads",
			gm >= need - 0.01,
			gm == math.huge and "none" or ("%.2f %s"):format(gm, tostring(whichMesh)),
			need
		)
		-- the plateau's rim itself (HubLayout.RimAt), but in the Race Start gap where the pad links to Track 1 (within
		-- PAD_GAP of the pad's centre: the rim at 0 degrees, 134, runs 19 past the pad)
		local rimFn = type(L.RimAt) == "function" and L.RimAt or nil
		flag("rim_function", rimFn ~= nil)
		local pad = D.Pieces.StartPad.At
		local PAD_GAP = 25
		local worstRim, worstRimAt = math.huge, nil
		for angle = -180, 179, 1 do
			local p = D.At(angle, rimFn and rimFn(angle) or D.RimAt(angle))
			if (p - pad).Magnitude > PAD_GAP then
				for _, road in near do
					local d = inside(p, road.Poly) and 0 or math.huge
					if d > 0 then
						for i, q in road.Poly do
							d = math.min(d, segDist(p, q, road.Poly[i % #road.Poly + 1]))
						end
					end
					if d < worstRim then
						worstRim, worstRimAt = d, ("%d deg, Track %d"):format(angle, road.Track)
					end
				end
			end
		end
		flag("rim_clear_of_roads", worstRim >= need - 0.05, ("%.2f %s"):format(worstRim, tostring(worstRimAt)), need)
		-- the hub's terrain: no terrain over the corridor's top (y -0.9) within 2 studs of a road's wall (report.md "terrain
		-- (any cell over y -0.9)"), where the hub's slope meets the road
		local TS, ready = terrain()
		r.metrics.terrain_ready = ready
		if ready then
			local high, firstHigh = 0, nil
			for _, line in centreLines() do
				local half = line.Width / 2 + 2
				for i = 2, #line.Pts do
					local a, b = line.Pts[i - 1], line.Pts[i]
					local mid = Vector2.new(a.X + b.X, a.Z + b.Z) / 2
					if mid.Magnitude < 330 then
						local along = Vector2.new(b.X - a.X, b.Z - a.Z)
						if along.Magnitude > 1e-3 then
							local side = Vector2.new(-along.Y, along.X).Unit
							for _, sgn in { -1, 1 } do
								for _, out in { 0.5, 1.5 } do
									local q = mid + side * sgn * (half + out)
									local y = TS.Height(q.X, q.Y)
									if type(y) == "number" and y > -0.9 then
										high += 1
										firstHigh = firstHigh
											or ("Track %d at %.0f,%.0f y %.1f"):format(line.Number, q.X, q.Y, y)
									end
								end
							end
						end
					end
				end
			end
			flag("hub_terrain_clear_of_roads", high == 0, high == 0 and 0 or firstHigh, 0)
		else
			flag("hub_terrain_ready", false, "TerrainShape not prepared (Studio: wait for TerrainReady)", "ready")
		end
	end)
end

------------------------------------------------------------------------------------------------------------------------
-- hub_rim_natural (item 9; WRS 4.5 "Mountain ring and outside terrain", proposed rule): outside terrain sampled along
-- every road that sees the hub; no visible face steeper than 35 deg over a 20-stud rise apart from outcrops < 12 tall; no
-- Part wall faces a road; the bank (right side) no taller than 6 over the floor
------------------------------------------------------------------------------------------------------------------------
function Tests.hub_rim_natural()
	return scenario("hub_rim_natural", function(flag, _, r)
		local L = layout() or {}
		local slope = type(L.SLOPE) == "table" and L.SLOPE or {}
		flag(
			"rim_slope_config",
			slope.MaxDeg == D.Slope.MaxDeg and slope.Rise == D.Slope.Rise and slope.OutcropMax == D.Slope.OutcropMax,
			("%s %s %s"):format(text(slope.MaxDeg), text(slope.Rise), text(slope.OutcropMax)),
			"35 20 12"
		)
		local rimFn = type(L.RimAt) == "function" and L.RimAt or D.RimAt
		local TS, ready = terrain()
		r.metrics.terrain_ready = ready
		flag("rim_terrain_ready", ready, ready and 1 or "TerrainShape not prepared (Studio: wait for TerrainReady)", 1)
		local lines = centreLines()
		if ready then
			-- From each road sample near the hub, march toward the spawn from just past the wall to the rim, 2 studs a step.
			-- Window: the steepest rise of more than Rise studs, as atan(Rise / shortest run that climbs it).
			local worst, worstAt, samples = 0, nil, 0
			local ringTop, ringTopAt = -math.huge, nil
			local bankTop, bankTopAt = -math.huge, nil
			for _, line in lines do
				local half = line.Width / 2 + 2
				for i = 1, #line.Pts, 3 do
					local p = line.Pts[i]
					local at = Vector2.new(p.X, p.Z)
					local dist = at.Magnitude
					local a = D.Polar(at)
					local rim = rimFn(a)
					if dist > rim and dist - rim < 120 then
						samples += 1
						local toward = (-at).Unit
						local hs = {}
						local s = half + 1
						while s <= dist - rim + 1 do
							local q = at + toward * s
							table.insert(hs, TS.Height(q.X, q.Y) or -1)
							s += 2
						end
						for j = 1, #hs do
							for k = j + 1, #hs do
								if hs[k] - hs[j] >= D.Slope.Rise then
									local deg = math.deg(math.atan2(hs[k] - hs[j], (k - j) * 2))
									if deg > worst then
										worst, worstAt = deg, ("Track %d at %.0f,%.0f"):format(line.Number, at.X, at.Y)
									end
									break
								end
							end
						end
						-- the ring's height over the floor just outside the rim
						local q = D.At(a, rim + 2)
						local y = TS.Height(q.X, q.Y) or -1
						if y - D.FloorTop > ringTop then
							ringTop, ringTopAt = y - D.FloorTop, ("%.0f deg"):format(a)
						end
						if a >= D.Bank.From and a <= D.Bank.To and y - D.FloorTop > bankTop then
							bankTop, bankTopAt = y - D.FloorTop, ("%.0f deg"):format(a)
						end
					end
				end
			end
			r.metrics.samples = samples
			flag("rim_samples", samples > 0, samples, "> 0")
			flag(
				"rim_no_face_steeper_than_35_over_20",
				samples > 0 and worst <= D.Slope.MaxDeg,
				("%.1f %s"):format(worst, tostring(worstAt)),
				D.Slope.MaxDeg
			)
			flag(
				"rim_bank_low",
				bankTop <= D.Bank.MaxOver,
				bankTop == -math.huge and "no bank samples" or ("%.1f at %s"):format(bankTop, tostring(bankTopAt)),
				D.Bank.MaxOver
			)
			-- the ring is there: left and behind (outside the bank and the Race Start gap) the hills just outside the rim reach
			-- at least RidgeMin over the floor (report.md "Ridge heights reached": 6.9 to 16.7 there; WRS 4.5 "about 8 to 12")
			local low, lowAt = math.huge, nil
			for _, angle in
				{ -180, -165, -150, -135, -120, -105, -90, -75, -60, -45, -30, -15, 105, 120, 135, 150, 165 }
			do
				local rim = rimFn(angle)
				local peak = -math.huge
				for k = 2, 30, 2 do
					local q = D.At(angle, rim + k)
					peak = math.max(peak, (TS.Height(q.X, q.Y) or -1) - D.FloorTop)
				end
				if peak < low then
					low, lowAt = peak, angle
				end
			end
			flag(
				"rim_ring_rises_left_and_behind",
				low >= D.RidgeMin,
				("%.1f at %s deg"):format(low, tostring(lowAt)),
				D.RidgeMin
			)
			flag(
				"rim_ridge_as_drafted",
				ringTop <= D.RidgeMaxOver + 1,
				ringTop == -math.huge and "missing" or ("%.1f at %s"):format(ringTop, tostring(ringTopAt)),
				D.RidgeMaxOver + 1
			)
		end
		-- no Part wall faces a road: a hub part on the ring (outside rim - 12, not the gates or the pad) with a vertical face
		-- at least 6 tall and 8 wide whose outward normal points to a road within 80 studs
		local area = build()
		local walls, firstWall = 0, nil
		local skip = { StartPad = true, PadLink = true, StartGate = true, WorldGate = true, PortalTerrace = true }
		for _, d in baseParts(area) do
			local top = d
			while top.Parent and top.Parent ~= area do
				top = top.Parent
			end
			if not skip[top.Name] and (d.Transparency or 0) < 1 then
				local p = flat(d.CFrame.Position) - HUB
				local a = D.Polar(p)
				if p.Magnitude > rimFn(a) - 12 then
					for _, axis in
						{ { d.CFrame.RightVector, d.Size.X, d.Size.Z }, { d.CFrame.LookVector, d.Size.Z, d.Size.X } }
					do
						local n, depth, width = axis[1], axis[2], axis[3]
						local tall = d.Size.Y * math.abs(d.CFrame.UpVector.Y)
						if math.abs(n.Y) < 0.2 and tall >= 6 and width >= 8 then
							for _, sgn in { -1, 1 } do
								local normal = Vector2.new(n.X, n.Z).Unit * sgn
								local face = p + normal * depth / 2
								for _, line in lines do
									for i = 1, #line.Pts, 4 do
										local q = Vector2.new(line.Pts[i].X, line.Pts[i].Z)
										local v = q - face
										if v.Magnitude < 80 and v.Magnitude > 1e-3 and v.Unit:Dot(normal) > 0.7 then
											walls += 1
											firstWall = firstWall
												or ("%s faces Track %d"):format(d:GetFullName(), line.Number)
											break
										end
									end
								end
							end
						end
					end
				end
			end
		end
		flag("rim_no_part_wall_faces_road", walls == 0, walls == 0 and 0 or firstWall, 0)
	end)
end

------------------------------------------------------------------------------------------------------------------------
-- hub_lights (WRS 4.5 "Budgets": the hub adds no more than 8 lights and stays inside the 24-within-256 budget; design doc
-- section 7 / RENDERING_SPEC): every Light (PointLight, SpotLight, SurfaceLight) under SpawnArea, PlazaDressing,
-- PlazaAccents and Track 1's model within 256 studs of the spawn, at most 24. Shadow-casting parts within 1,024 of the
-- spawn (hub and accents, plus Track 1 on a live server): at most 3,500 (RENDERING_SPEC; reported in the metrics too).
-- Offline the meshes are not loaded, so PlazaDressing's lights are counted from its rule (Server/PlazaDressing loadAsset):
-- one PointLight per placed mesh with a Glow_lamp part while Shared/PlazaLook.LampLight is set (World 2), for every plan row
-- within 256 (Pos) and every hub mesh row uploaded for this world (PlazaPieces.HubRow), each counted wherever it stands (an
-- upper bound: the hub's stands are all within 256). On a live server the PlazaDressing folder's own lights are counted.
------------------------------------------------------------------------------------------------------------------------
function Tests.hub_lights()
	return scenario("hub_lights", function(flag, cleanup, r)
		local LIMIT, RADIUS, SHADOW_LIMIT, SHADOW_RADIUS = 24, 256, 3500, 1024
		local live = workspace:FindFirstChild("SpawnArea")
		local roots = {}
		local origin -- the spawn, in the roots' own coordinates
		if live then
			local spawn = live:FindFirstChild("Spawn")
			origin = spawn and flat(spawn.CFrame.Position) or Vector2.zero
			table.insert(roots, { live, origin })
		else
			table.insert(roots, { build(), HUB })
		end
		local accents = workspace:FindFirstChild("PlazaAccents")
		if not accents then
			local ok, built = pcall(function()
				return require(Server.PlazaAccents).Build()
			end)
			accents = ok and built or nil
			if accents and accents.Parent == nil then
				table.insert(cleanup, accents)
			end
		end
		flag("lights_accents_built", accents ~= nil)
		if accents then
			table.insert(roots, { accents, live and origin or Vector2.zero })
		end
		local dressing = workspace:FindFirstChild("PlazaDressing")
		if dressing then
			table.insert(roots, { dressing, origin })
		end
		local track = workspace:FindFirstChild("Track")
		local chain = require(Shared.TrackRegistry).Chain()
		local track1 = track and chain[1] and track:FindFirstChild(chain[1].Name)
		if track1 then
			table.insert(roots, { track1, origin or Vector2.zero })
		end
		r.metrics.track1_counted = track1 ~= nil -- offline no track is built: Track 1's lights count only on a server

		local lights, shadows, byRoot = 0, 0, {}
		for _, pair in roots do
			local root, at = pair[1], pair[2]
			local n = 0
			for _, d in root:GetDescendants() do
				if d:IsA("PointLight") or d:IsA("SpotLight") or d:IsA("SurfaceLight") then
					local holder = d.Parent
					local pos = holder
						and (
							holder:IsA("BasePart") and holder.CFrame.Position
							or holder:IsA("Attachment") and holder.WorldPosition
						)
					if pos and (flat(pos) - at).Magnitude <= RADIUS then
						n += 1
					end
				elseif d:IsA("BasePart") and d.CastShadow ~= false and (d.Transparency or 0) < 1 then
					if (flat(d.CFrame.Position) - at).Magnitude <= SHADOW_RADIUS then
						shadows += 1
					end
				end
			end
			lights += n
			byRoot[root.Name] = n
		end
		-- PlazaDressing's lamp lights, offline (its rule, above)
		local estimated = 0
		if not dressing then
			local Look = H.module(Shared, "PlazaLook") or {}
			if Look.LampLight then
				local Pieces = require(Shared.PlazaPieces)
				local Layout = require(Shared.PlazaAssets)
				local plan = Pieces.Plan(Layout, require(Shared.WorldConfig).Id == 1)
				for _, row in plan.Placed do
					local asset = plan.Assets[row.Key]
					if asset and asset.Parts and asset.Parts.Glow_lamp and typeof(row.Pos) == "Vector3" then
						estimated += flat(row.Pos).Magnitude <= RADIUS and 1 or 0
					end
				end
				local seen = {}
				for key in Pieces.HubAssets or {} do
					local base = string.gsub(key, "_W2$", "")
					local row = not seen[base] and Pieces.HubRow(base)
					seen[base] = true
					if row and row.Parts and row.Parts.Glow_lamp then
						estimated += 1
					end
				end
			end
			byRoot.PlazaDressingRule = estimated
		end
		lights += estimated
		r.metrics.lights_by_root = byRoot
		r.metrics.shadow_parts = shadows
		local parts = {}
		for name, n in byRoot do
			table.insert(parts, ("%s %d"):format(name, n))
		end
		table.sort(parts)
		flag("hub_lights_within_256", lights <= LIMIT, ("%d (%s)"):format(lights, table.concat(parts, ", ")), LIMIT)
		flag("hub_shadow_parts_within_1024", shadows <= SHADOW_LIMIT, shadows, SHADOW_LIMIT)
	end)
end

------------------------------------------------------------------------------------------------------------------------
-- hub_dressing (design doc 4.43 "Sakura Dojo Hub" items 7 and 9: many sakura trees and bushes, lanterns, rocks, banners,
-- ridge torii, pools; WRS 4.5 "Mountain ring" and "Budgets" (the dressing kit placed as copies)). Contract (proposed, for the
-- builder's table): Shared/HubDressing.Placements[key] = { { Pos = Vector3 (world, the spawn at (0, 0)), Face = Vector2 or
-- Vector3 (front, x z) }, ... } for this world, and HubDressing.Counts[key] = the per-key count of the placements json the
-- table is made from (written by the export, so a hand edit of either shows). Checks: every key has an uploaded hub mesh
-- (PlazaPieces.HubRow: a HubPieceAssets id); every copy (its mesh row's part boxes at Pos facing Face) stays >= 2 studs from
-- every road (WRS 4.5, as hub_road_clearance) and off the red carpet, the runner lane (HubLayout.LanePath(), the strip's half
-- width 0.6) and every Stair part of the hub; the counts per key match Counts.
------------------------------------------------------------------------------------------------------------------------
function Tests.hub_dressing()
	return scenario("hub_dressing", function(flag, _, r)
		local Dressing = H.module(Shared, "HubDressing")
		flag("dressing_module", Dressing ~= nil, Dressing and 1 or "no Shared/HubDressing", 1)
		local placements = Dressing and type(Dressing.Placements) == "table" and Dressing.Placements or {}
		local counts = Dressing and type(Dressing.Counts) == "table" and Dressing.Counts or nil
		flag("dressing_counts_table", counts ~= nil, counts and 1 or "no HubDressing.Counts", 1)
		local Pieces = require(Shared.PlazaPieces)
		local L = layout() or {}
		local need = D.RoadClearance
		local roads = {}
		for _, road in roadPolys() do
			if road.Centre.Magnitude < 420 then
				table.insert(roads, road)
			end
		end
		-- the carpet (HubDraft: 14 x 67 along the facing), the lane and the hub's stairs
		local carpet = D.Pieces.Carpet
		local carpetPoly = footprint(
			CFrame.lookAt(
				Vector3.new(carpet.At.X, 0, carpet.At.Y),
				Vector3.new(carpet.At.X + D.Facing.X, 0, carpet.At.Y + D.Facing.Y)
			),
			Vector3.new(carpet.Size.X, 1, carpet.Size.Y)
		)
		local lane = nil
		if type(L.LanePath) == "function" then
			local ok, path = pcall(L.LanePath)
			lane = ok and type(path) == "table" and #path >= 3 and path or nil
		end
		flag("dressing_lane_path", lane ~= nil)
		local stairs = {}
		for _, d in build():GetDescendants() do
			if d:IsA("BasePart") and d.Name == "Stair" then
				table.insert(stairs, footprint(d.CFrame, d.Size, -HUB))
			end
		end
		local keys, noId, nearRoad, onCarpet, onLane, onStairs, wrongCount = 0, {}, {}, {}, {}, {}, {}
		local total = 0
		for key, list in placements do
			keys += 1
			local row = Pieces.HubRow(key)
			if not (row and row.Parts) then
				table.insert(noId, key)
			end
			if counts and counts[key] ~= #list then
				table.insert(wrongCount, ("%s %d vs %s"):format(key, #list, tostring(counts[key])))
			end
			for i, copy in list do
				total += 1
				local pos = copy.Pos
				local face = copy.Face
				face = typeof(face) == "Vector3" and Vector2.new(face.X, face.Z)
					or typeof(face) == "Vector2" and face
					or nil
				face = face and face.Magnitude > 1e-3 and face.Unit or Vector2.new(0, 1)
				local f3 = Vector3.new(face.X, 0, face.Y)
				local right = Vector3.new(f3.Z, 0, -f3.X)
				local polys = {}
				for _, p in row and row.Parts or {} do
					local centre = pos + right * p.Center.X + Vector3.yAxis * p.Center.Y + f3 * p.Center.Z
					table.insert(polys, footprint(CFrame.fromMatrix(centre, right, Vector3.yAxis, f3), p.Size))
				end
				local name = ("%s #%d"):format(key, i)
				for _, poly in polys do
					for _, road in roads do
						if polyDist(poly, road.Poly) < need - 0.01 then
							table.insert(nearRoad, name .. " / Track " .. road.Track)
							break
						end
					end
					if polyDist(poly, carpetPoly) <= 0 then
						table.insert(onCarpet, name)
					end
					for _, st in stairs do
						if polyDist(poly, st) <= 0 then
							table.insert(onStairs, name)
							break
						end
					end
					if lane then
						for j, a in lane do
							local b = lane[j % #lane + 1]
							local seg = footprint(
								CFrame.lookAt(
									Vector3.new((a.X + b.X) / 2, 0, (a.Y + b.Y) / 2),
									Vector3.new(b.X, 0, b.Y) + Vector3.new(1e-6, 0, 0)
								),
								Vector3.new(1.2, 1, (b - a).Magnitude)
							)
							if polyDist(poly, seg) <= 0 then
								table.insert(onLane, name)
								break
							end
						end
					end
				end
			end
		end
		r.metrics.dressing_copies = total
		local function shown(list)
			return #list == 0 and 0 or ("%d: %s"):format(#list, table.concat(list, ", ", 1, math.min(#list, 4)))
		end
		flag("dressing_keys", keys > 0, keys, "> 0")
		flag("dressing_keys_have_mesh_ids", keys > 0 and #noId == 0, shown(noId), 0)
		flag("dressing_clear_of_roads", keys > 0 and #nearRoad == 0, shown(nearRoad), 0)
		flag("dressing_off_carpet", keys > 0 and #onCarpet == 0, shown(onCarpet), 0)
		flag("dressing_off_lane", keys > 0 and lane ~= nil and #onLane == 0, shown(onLane), 0)
		flag("dressing_off_stairs", keys > 0 and #onStairs == 0, shown(onStairs), 0)
		flag("dressing_counts_match_json", keys > 0 and counts ~= nil and #wrongCount == 0, shown(wrongCount), 0)
	end)
end

return Tests
