--!nonstrict
-- BRIEF: docs/WORLD_REDESIGN_SPEC.md 4.2 "Redrafted spawn pieces" (owner 2026-11-25, "approved all": spot S4 and the
-- fuller layout), written red before the build.
--   gate_*: the world gate as gate draft B (tools/blender/plaza/draft_gate.py concept_b). Place, facing, destination and
--     lock rule unchanged; a touch part that is no disc and fills B's doorway; the label over B's roof; a locked and an
--     open mesh in Shared/PlazaPieces, inside today's gate footprint.
--   boss_gate_*: draft A (draft_boss_gate.py) at S4 facing the spawn, whole on the floor, its own prompt, a closed and an
--     open mesh, and the guide with a prompt of its own; its off switch (boss_gate_off_*), look and prompt rule.
--   altar_*: World 1 the great lotus (draft B), World 2 the twin-roof stage (draft A), a locked and an unlocked mesh of
--     each, so a player below rebirth 2 sees it locked. Place, prompt and the model spot stay.
--   merchant_*: Shared/PlazaMerchants' cast, the same in both worlds, standing static at the five stalls.
--   stall_*: the services' places, facings and prompts. The Index and the Team altar move to the fuller layout; every other
--     row passes before the build and must stay so.
--   layout_*: the statue of the fuller layout (its sky loop posts went with the loop, hub layout H1).
--   hub_*, outline_track_*, *_mesh_at_stand_in: hub layout H1 (owner 2026-11-30, design doc 4.43 "Hub layout H1",
--     WORLD_REDESIGN_SPEC 4.4): the world gate on the right, the Boss Gate and the altar on the left, Shop, Market and Index in
--     one cluster facing the spawn, no potion merchant, the outline track in place of the sky loop, nothing new on the spawn,
--     the deck, the path or the gate pad, and every mesh placement on its stand-in.
-- Sakura Dojo Hub (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub", WORLD_REDESIGN_SPEC 4.5), updated red before the build:
--   every spot below is assets/hub_draft/report.md "Positions (draft 2)" (ServerTest/HubDraft); the boss gate is built in both
--   worlds on its terrace (back-left past the Shop, remodel draft 4) and its prompt answers rebirth 2 (item 8); the altar is the
--   open look only, at the court's centre behind the spawn (item 5); the merchants' cast adds the Items, Quests and Team keepers (S1). Retired with their
--   rules: the L5 deck, bastions, slots and buds (items 3, 4), the path's stones from 56 (the red carpet, item 1), the square
--   floor, its growth parts and the Great Sakura's pit (items 7, 9; floor edges are now the plateau's rim), the outline track's
--   corner list (item 10: it follows the rim, hub_layout), the H1 cluster radius (item 5 moves the cluster left). The new
--   pieces' own checks are HubTests (hub_*). Contract: docs/HUB_BUILD_CONTRACT.md.
-- Sizes are the drafts' (**proposed** in the spec). Names the build does not have yet (PlazaAssets keys and LoopPosts, the
-- altar's Look attribute, PlazaMerchants, MerchantSpot, BossGate, OpenBosses, TalkBossGuide) are this test's contract,
-- **proposed**.
-- It builds a fresh plaza outside the DataModel, so hub-local positions are read directly (world + (118, -80)). Not covered
-- here: the wiring of the client scripts (ui_boss_gate), the meshes' looks, the client's altar display and locked label, header heights, loading of the merchants' models
-- (4.47 "every world shows" is open), collision by walking, the boss event states, views from the spawn.
-- Offline: lune run tools/lune/server_scenarios <1|2> PlazaBuildTests.plaza_build PlazaBuildTests.plaza_build_pending
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Draft = require(script.Parent.HubDraft)
local Shared = ReplicatedStorage.Shared
local Tests = {}

-- hub-local spot of a drafted piece (ServerTest/HubDraft: world, the spawn at (0, 0))
local function drafted(key)
	return Draft.Pieces[key].At + Vector2.new(118, -80)
end

local TOL = 0.15 -- studs: the approved spots are written to 0.1
local FLOOR = 1 -- SpawnArea.TOP_Y
local HUB = Vector2.new(118, -80) -- SpawnArea.CENTRE: the spawn, hub-local

-- Draft B (draft_gate.py: --stats, AR, SPRING, DAIS): studs over the floor, gate-local
local GATE = {
	-- hub-local. Was (194, -176) ("Position ... unchanged", 4.2); replaced by the owner's L5 (2026-11-29, WORLD_REDESIGN_SPEC
	-- 4.3 "World Portal": plaza (-40, 110), hub-local (78, 30); design doc 4.43 "Balcony prow" 1, 4.47; WORLD2_SPEC "Gate"),
	-- the same spot in both worlds (World 2's return gate)
	-- replaced by the owner's hub layout H1 (2026-11-30, WORLD_REDESIGN_SPEC 4.4 "World Portal": plaza (-71.4, 18.6),
	-- hub-local (46.6, -61.4), on the player's right; design doc 4.43 "Hub layout H1" 1). Was (78, 30).
	-- moved after the lead's Studio check (2026-11-30, WORLD_REDESIGN_SPEC 4.4 table: plaza (-70.51, 2.70), hub-local
	-- (47.49, -77.30), front (0.9993, -0.0383), so its shards stay over the floor). Was (46.6, -61.4).
	-- replaced by the Sakura Dojo Hub (owner 2026-11-30, design doc 4.43 item 1, L6 and "whole in the join view"; WRS 4.5,
	-- report.md "World Portal terrace"): on the ahead-right terrace, option A (owner 2026-12-01): +26 / 72, turned 10 degrees left, the approved gate unchanged. Was (47.49, -77.30).
	-- replaced by remodel draft 3, candidate A (owner 2026-12-02, design doc 4.43 item 12, WRS 4.5 "Remodel draft 3"): ahead-left
	-- beside the Boss Gate, -67 / 128, world (43.5, 120.4), turned 30 degrees left (HubDraft). Was +26 / 72 (-68.9, 20.9).
	-- replaced by remodel draft 4 (owner 2026-12-02, design doc 4.43 item 13, WRS 4.5 "Remodel draft 4"): on the Boss terrace's
	-- old spot -40 / 112, world (-13.88, 111.14), facing the spawn (HubDraft).
	At = drafted("WorldPortal"),
	DoorWidth = 17.2, -- 2 * AR
	DoorMinWidth = 15, -- no gap wide enough to run past the touch part
	DoorTop = 24.2, -- SPRING + AR
	SillMax = 2.5, -- the touch part starts at a runner's feet (dais 1.2, threshold 1.9)
	ChestMin = 8, -- and reaches over a runner
	RoofTop = 36.5,
	MeshMax = Vector3.new(35.7, 36.6, 30), -- x, y, z: today's gate's footprint, B's height
}

-- Each service: hub-local spot (as built today, the Index and the Team altar as the fuller layout), what it faces, its prompt. Distances are the prompts' own.
local STALLS = {
	{
		Name = "ShopStall",
		At = drafted("Shop"), -- Sakura Dojo Hub draft 2 (WRS 4.5); was (90.820, -159.481), before that (34.058, -83.109)
		Prompt = "OpenShop",
		Action = "Open Shop",
		Object = "SHOP",
		Distance = 10,
	},
	{
		Name = "Marketplace",
		At = drafted("Market"), -- Sakura Dojo Hub draft 2; was (121.109, -163.942)
		Prompt = "OpenMarket",
		Action = "Browse Market",
		Object = "Market",
		Distance = 8,
	},
	{
		Name = "IndexBoard",
		At = drafted("Index"), -- Sakura Dojo Hub draft 2; was (153.661, -156.055), before that (194.7, -114.2)
		Prompt = "OpenIndex",
		Action = "Open Index",
		Object = "Runner Index",
		Distance = 12,
	},
	{
		Name = "CheckpointNpc",
		-- Sakura Dojo Hub draft 2: flanking the gate's right end; was (38.021, -22.109) facing the path (106.066, 51.170). Faces
		-- the red carpet, the path to Race Start (lead's choice, WRS 4.5 (proposed)): the nearest point of the carpet's axis
		-- (the spawn along the facing), hub-local.
		At = drafted("Sensei"),
		Face = Draft.Facing * Draft.Pieces.Sensei.At:Dot(Draft.Facing) + Vector2.new(118, -80),
		Prompt = "OpenCheckpoints",
		Action = "Tracks",
		Object = "Track overview",
	},
	{
		Name = "TeamAltar",
		At = drafted("Team"), -- the Team merchant stall, Sakura Dojo Hub draft 2 (item 6, S3); was (83, -3.6)
		Prompt = "OpenTeam",
		Action = "Team",
		Object = "TEAM SETUP",
		Distance = 12,
	},
	{
		Name = "SidekickAltar",
		At = drafted("AltarCourt"), -- the court's centre behind the spawn (item 5); was (175.158, -18.445)
		Prompt = "OpenSidekicks",
		Action = "Summon",
		Object = "SIDEKICKS",
		Distance = 16,
	},
	-- new stalls (item 6, owner 2026-11-30): action text as WRS 4.5 "Stalls"
	{
		Name = "ItemsStall",
		At = drafted("Items"),
		Prompt = "OpenItems",
		Action = "Items",
		Object = "ITEMS", -- object text and reach as the Shop stall's: lead's choice, WRS 4.5 (proposed)
		Distance = 10,
	},
	{
		Name = "QuestsBoard",
		At = drafted("Quests"),
		Prompt = "OpenQuests",
		Action = "Quests",
		Object = "QUESTS",
		Distance = 10,
	},
}

-- Fuller layout (owner 2026-11-25). PosTol as the spawn_area scenario: a small inward shift of the boss gate stays inside
-- it (its base is 0.2 from the floor's south edge at the exact spot, a fault to fix while building).
local LAYOUT = {
	PosTol = 2.5,
	-- the Boss Gate on its terrace (Sakura Dojo Hub item 8; remodel draft 4, B1 (136.3, 7.17), 40 x 30, design doc 4.43 item 13):
	-- within the terrace's half depth of its centre. Was the ahead-left terrace (-13.9, 111.1), before that S4 (2.5, 94.8).
	BossTerrace = drafted("BossTerrace"),
	TerraceReach = 15 + 2.5,
	-- the Saitamo spot: pedestal 1, the left of the three seen from the spawn (item 3, B2), 11 from the row's centre (7 across, 4
	-- apart), facing the spawn ("Face the spawn", owner 2026-11-30). Was L5 slot 1 (-23.7, 0.9) facing the path.
	Statue = (function()
		local row = Draft.Pieces.Pedestals.At
		local view = row.Unit
		return row - Vector2.new(-view.Y, view.X) * (Draft.Pedestal.Across + Draft.Pedestal.Gap)
	end)(),
	FloorMargin = 1, -- studs inside the plateau's rim (proposed)
	GuideApart = 4, -- studs between the gate's and the guide's prompt parts, so both can be reached (proposed)
}

-- Spawn layout L5 "Balcony prow" (owner 2026-11-29, design doc 4.43 "Balcony prow"; WORLD_REDESIGN_SPEC 4.3, the same in both
-- worlds; sizes proposed, the arrangement fixed). Plaza (x, z) with the spawn at (0, 0); hub-local = plaza + HUB. The path frame:
-- t studs along the path from the spawn toward Race Start, s studs to the player's right (Roblox: right of (x, z) is (-z, x)).
-- Contract names the build does not have yet (**proposed**): SpawnArea.Deck, a Model of the deck's collision stand-ins
-- (deck, balustrade, stairs) with four parts named Bastion at the slots; a dressing row whose Key holds "Bud" on each slot
-- (PlazaPiecesTests checks the plan); the TerraceDeck and L5 MainPath rows of Shared/PlazaPieceAssets (docs/PLAZA_L5_EXPORT.md).
local L5 = {
	-- Landmarks the build places exactly, plaza (x, z) and tolerance: Sakura Dojo Hub draft 2 (WRS 4.5). The pad and the spawn
	-- stay (item 1); the World Portal stands on its terrace (L6, not redrafted: within the terrace's half depth). The Great
	-- Sakura is retired (item 7).
	Landmarks = {
		{ "Spawn", Vector2.new(0, 0), 2.5 },
		{ "RaceStart", Vector2.new(-84.0, 78.0), 2.5 },
		{ "RaceGate", Draft.Pieces.RaceGate.At, 2.5 },
		-- the World Portal on its terrace's centre (remodel draft 4, owner 2026-12-02; was draft 3's candidate A, option A before)
		{ "WorldGate", Draft.Pieces.WorldPortal.At, 2.5 },
	},
	GeomTol = 0.5, -- as spawn_area SPAWN_GEOM_TOL
	TopTol = 0.1, -- as spawn_area SPAWN_TOP_TOL
	EdgeMin = 2, -- "every piece at least 2 studs inside" the floor's edge (4.3, kept): now the plateau's rim (item 9)
	-- The join camera (draft_spawn_layouts.py join_eye, Roblox's default third person): JoinBack studs behind the avatar along the
	-- path and JoinUp over its root (root = terrace top + 3), looking through the head (terrace top + Head); 70 degrees vertical, a
	-- 16:9 frame. Read from SpawnArea.JOIN_CAMERA below (hub layout H1: Head 4.5 -> 5.5; option A 2026-12-01: 7.0, docs/CAMERA_SPEC.md "Join"); these are
	-- the spec's values, pinned by join_camera_numbers.
	JoinBack = 12.5,
	JoinUp = 5,
	Head = 7.0, -- World Portal option A (owner 2026-12-01, CAMERA_SPEC "Join"): whole in the join view; was 5.5
	Fov = 70,
	Aspect = 16 / 9,
	CoverSkip = 3, -- studs: a hit within this of the target is the target's own (draft visibility())
	-- Targets (draft targets()): centre (plaza x, z), width across the view, bottom and top over the floor
	-- Race Start's banner hangs on the pagoda gate (item 1, 4.24 Wayfinding), the gate 46 wide and 38 tall (L3, WRS 4.5 table);
	-- both at the gate's spot. Was the torii over the pad, 31.0 wide.
	RaceStartSign = { Draft.Pieces.RaceGate.At, 19.5, 18.6, 24.6 },
	RaceStartTorii = { Draft.Pieces.RaceGate.At, 46, 0, 38 },
	-- the World Portal's box (35.5 wide, 36.5 tall), judged where the build stands the portal: since remodel draft 4 (owner
	-- 2026-12-02, design doc 4.43 item 13) whole in the join view again (join_WorldPortal_whole_in_frame); draft 3 had it out
	-- (l5_join_WorldPortal_out_of_frame); before that "Balcony prow" 1 "whole in the join view" (JOIN_CAMERA Head 7.0 stays)
	WorldPortal = { Draft.Pieces.WorldPortal.At, 35.5, 0, 36.5 }, -- on its terrace (report.md); was (-70.51, 2.70)
	Grid = 11,
}

local CAST = { -- owner 2026-11-25, "approved merchant casts"; names are the tweaked ones (design doc 5)
	ShopStall = { "sea_navigator", "Nammi" },
	Marketplace = { "ds_flame", "Rengoko" },
	IndexBoard = { "fr_mage", "Frierin" },
	CheckpointNpc = { "leaf_copycat", "Kakashe" },
	-- Sakura Dojo Hub keepers (owner 2026-11-30, WRS 4.5 "Stalls", S1)
	ItemsStall = { "leaf_medic", "Sakara" },
	QuestsBoard = { "fr_hero", "Himmal" },
	TeamAltar = { "sea_captain", "Lufy" },
}

-- Hub layout H1 (owner 2026-11-30, design doc 4.43 "Hub layout H1", WORLD_REDESIGN_SPEC 4.4; positions and sizes proposed, the
-- arrangement fixed). Plaza (x, z).
local H1 = {
	-- the merchant cluster: Shop, Market, Index, every footprint corner within Radius of the Market, about Gap apart
	ClusterCentre = Vector2.new(3.109, -83.942),
	ClusterRadius = 48,
	ClusterGap = 6,
	-- each stall's mesh key (PlazaPieceAssets and PlazaAssets.Placed) and the SpawnArea stand-in it stands on
	Stalls = { { "SHOPStall", "ShopStall" }, { "MarketStall", "Marketplace" }, { "IndexBoard", "IndexBoard" } },
	-- the outline track: SpawnArea.OUTLINE_TRACK and the closed corner list of SpawnArea.OutlineTrack()
	Track = { Inset = 5, Width = 1.2, Top = 0.12, Thickness = 0.1 },
	Corners = {
		Vector2.new(-89, -114),
		Vector2.new(126.6, -114),
		Vector2.new(126.6, 127),
		Vector2.new(97, 127),
		Vector2.new(97, 105),
		Vector2.new(63, 105),
		Vector2.new(63, 127),
		Vector2.new(-89, 127),
	},
	-- World 1 the sky loop's blue; World 2 the plaza cyan (design doc 4.47; Shared/PlazaLook Glow.Glow_neonb)
	Colour = { Color3.fromHex("#39C8FF"), Color3.fromHex("#3CE6FF") },
	TrackEdgeMin = 4, -- the strip (half width and 0.6 ends included) stays this far inside the floor's edges and off the tree pit
	-- studs from the strip to every colliding ground part but Floor*, StartPad (the strip passes under it) and Terrace*;
	-- a ground part starts under RunnerHeight over the floor (roofs and eaves pass over a lapping runner)
	TrackClear = 0.5,
	RunnerHeight = 6,
	-- the World Portal's clearances (WORLD_REDESIGN_SPEC 4.4; the plan measured 3.68 to the bastions and 5.09 to the path on the
	-- mesh's box; the stand-in's 30-wide dais octagon reaches about 0.4 further toward the bastions)
	GateDeckMin = 3,
	-- the World Portal's gap to the red carpet: 3 (was H1's proposed 5): option A's approved spot puts it 3.45 from the carpet,
	-- which is not a road (design doc 4.43 item 9, option A; lead's reading, WRS 4.5, proposed)
	GatePathMin = 3,
	-- 4.4 "Gate label" (proposed, 2026-11-30): the World Portal's label clears the RACE START header in the join view by this
	-- many px at each screen height (16:9)
	LabelGap = 8,
	LabelHeights = { 400, 720, 1080 },
}

local function find(root, class, name)
	for _, d in root and root:GetDescendants() or {} do
		if d:IsA(class) and (name == nil or d.Name == name) then
			return d
		end
	end
	return nil
end

local function flat(v)
	return Vector2.new(v.X, v.Z)
end

-- The union of an asset's parts, as Vector3 size and lowest y; nil without the asset.
local function bounds(asset)
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, p in asset and asset.Parts or {} do
		local a, b = p.Center - p.Size / 2, p.Center + p.Size / 2
		lo = Vector3.new(math.min(lo.X, a.X), math.min(lo.Y, a.Y), math.min(lo.Z, a.Z))
		hi = Vector3.new(math.max(hi.X, b.X), math.max(hi.Y, b.Y), math.max(hi.Z, b.Z))
	end
	return hi.X >= lo.X and hi - lo or nil, lo.Y
end

-- True if the segment a-b passes through the box (cf, size).
local function segmentHitsBox(a, b, cf, size)
	local la, lb = cf:PointToObjectSpace(a), cf:PointToObjectSpace(b)
	local t0, t1 = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local h, d = size[axis] / 2, lb[axis] - la[axis]
		if math.abs(d) < 1e-9 then
			if math.abs(la[axis]) > h then
				return false
			end
		else
			local u, v = (-h - la[axis]) / d, (h - la[axis]) / d
			t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
			if t0 > t1 then
				return false
			end
		end
	end
	return true
end

-- The 8 world corners of a part's box.
local function partCorners(part)
	local cf, s, out = part.CFrame, part.Size / 2, {}
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				table.insert(out, cf:PointToWorldSpace(Vector3.new(x * s.X, y * s.Y, z * s.Z)))
			end
		end
	end
	return out
end

-- The world box of an asset's part stood at Pos facing Face (an asset's front is its +Z, as boss_gate_mesh_*).
local function assetBox(pos, face, p)
	local f = Vector3.new(face.X, 0, face.Z).Unit
	local right = Vector3.new(f.Z, 0, -f.X)
	local centre = pos + right * p.Center.X + Vector3.yAxis * p.Center.Y + f * p.Center.Z
	return CFrame.fromMatrix(centre, right, Vector3.yAxis, f), p.Size
end

-- What waits (owner 2026-11-25: guards always on in plaza_build, these on demand in plaza_build_pending). 0 checks (the merchants landed
-- 2026-11-25; TestConfig's OnDemand entry went with them). The gate's and the
-- altar's geometry is judged as if the pieces were uploaded (Shared/PlazaPieces; plaza_pieces has the state before). When a
-- row's work lands, take the row out here: the check is then a guard of plaza_build. Keep the count in TestConfig's comment.
local PENDING = {}

local function run(scenario, pending)
	local r, record = H.report(scenario)
	local seen = {}
	local function flag(key, ...)
		seen[key] = true
		if (PENDING[key] ~= nil) == pending then
			record(key, ...)
		end
	end
	local WorldConfig, SpawnArea = require(Shared.WorldConfig), require(Shared.SpawnArea)
	local PlazaAssets, Catalog = require(Shared.PlazaAssets), require(Shared.CharacterCatalog)
	local Pieces = H.module(Shared, "PlazaPieces")
	local pieceRows = Pieces and Pieces.Assets or {}
	-- Runs fn as if the spawn pieces were uploaded (made-up ids, put back)
	local function uploaded(fn)
		local ids = {}
		for key, row in pieceRows do
			ids[key], row.Asset = row.Asset, 1
		end
		local okRun, result = pcall(fn)
		for key, row in pieceRows do
			row.Asset = ids[key]
		end
		if not okRun then
			error(result, 0)
		end
		return result
	end
	local world = WorldConfig.Id
	local function text(v)
		return v == nil and "missing" or tostring(v)
	end

	local oldOpen = WorldConfig.GATE_OPEN
	-- The boss gate's switch (lead 2026-11-25): its checks below run with it on; boss_gate_off_* with it off. As shipped it is on
	-- in World 2 only (owner 2026-11-26: "Ensure boss gate added to world 2 location"; World 1 keeps it off).
	local Switch, GuideSwitch = H.module(Shared, "BossGateConfig"), H.module(Shared, "BossGuideConfig")
	local gateWas, guideWas = Switch and Switch.LIVE, GuideSwitch and GuideSwitch.LIVE
	local ok, err = xpcall(function()
		-- Sakura Dojo Hub item 8 (owner 2026-11-30): built in both worlds (was World 2 only, owner 2026-11-26)
		local gateShipped = true
		flag("boss_gate_switch_by_world", gateWas == gateShipped, text(gateWas), tostring(gateShipped))
		Switch.LIVE = false
		local offArea = SpawnArea.Build(CFrame.new())
		flag("boss_gate_off_not_built", offArea:FindFirstChild("BossGate") == nil)
		flag("boss_gate_off_no_prompt", find(offArea, "ProximityPrompt", "OpenBosses") == nil)
		local CollectionService = game:GetService("CollectionService")
		local tagged = 0
		for _, d in offArea:GetDescendants() do
			tagged += (CollectionService:HasTag(d, Switch.CLOSED_TAG) or CollectionService:HasTag(d, Switch.OPEN_TAG)) and 1 or 0
		end
		flag("boss_gate_off_no_tag", tagged == 0, tagged, 0)
		flag("boss_gate_off_never_open", not Switch.IsOpen(true, 99))
		-- the fuller layout does not wait for the gate
		for _, name in { "IndexBoard", "TeamAltar" } do
			flag("boss_gate_off_keeps_" .. name, offArea:FindFirstChild(name) ~= nil)
		end
		local live = workspace:FindFirstChild("SpawnArea")
		if live then
			flag("boss_gate_live_as_switched", (live:FindFirstChild("BossGate") ~= nil) == (gateWas == true))
		end
		local Service = H.module(script.Parent.Parent, "BossGate")
		if Service and not live then
			ReplicatedStorage:SetAttribute(Switch.OPEN_ATTRIBUTE, nil)
			Service.Start()
			ReplicatedStorage:SetAttribute("BossEventPhase", "Fight")
			local state = ReplicatedStorage:GetAttribute(Switch.OPEN_ATTRIBUTE)
			flag("boss_gate_off_no_attribute", state == nil, text(state), "nil")
			ReplicatedStorage:SetAttribute("BossEventPhase", nil)
		end
		Switch.LIVE = true
		local area = SpawnArea.Build(CFrame.new())

		-- Guards: positions, facings and prompts (green before the build too)
		for _, s in STALLS do
			local model = area:FindFirstChild(s.Name)
			local prompt = find(model, "ProximityPrompt", s.Prompt)
			local key = "stall_" .. s.Name
			flag(key .. "_prompt", prompt ~= nil)
			if prompt then
				flag(key .. "_action", prompt.ActionText == s.Action, prompt.ActionText, s.Action)
				flag(key .. "_object", prompt.ObjectText == s.Object, prompt.ObjectText, s.Object)
				local reach = s.Distance or require(Shared.CheckpointConfig).PROMPT_DISTANCE
				flag(key .. "_distance", prompt.MaxActivationDistance == reach, prompt.MaxActivationDistance, reach)
				flag(key .. "_key_e", prompt.KeyboardKeyCode == Enum.KeyCode.E and prompt.HoldDuration == 0)
				-- the prompt part stands on the service's axis, on its front or at its centre
				local part = prompt.Parent
				local dir = ((s.Face or HUB) - s.At).Unit
				local rel = flat(part.CFrame.Position) - s.At
				local aside = math.abs(rel.X * dir.Y - rel.Y * dir.X)
				flag(key .. "_on_axis", aside <= TOL, aside, TOL)
				flag(key .. "_front", rel:Dot(dir) >= -TOL and rel:Dot(dir) <= 5, rel:Dot(dir), 5)
				-- the altar's prompt part is one bar of an octagon, turned its own way; the Team altar is a stall now (item 6), so
				-- its front faces the spawn like the others
				if s.Name ~= "SidekickAltar" then
					local look = flat(part.CFrame.LookVector)
					flag(key .. "_facing", look:Dot(dir) >= 0.999, look:Dot(dir), 0.999)
				end
			end
		end

		-- The wider floor's square, its growth parts and floor_reach are retired (Sakura Dojo Hub items 7 and 9, WRS 4.5 Ground:
		-- one paved plateau; FloorRects and SAKURA_PIT retired). The plateau is checked in HubTests.hub_layout.

		-- Spawn layout L5 "Balcony prow" (owner 2026-11-29, WORLD_REDESIGN_SPEC 4.3, design doc 4.43), both worlds
		local axis = (SpawnArea.PAD_CENTRE - HUB).Unit
		local right = Vector2.new(-axis.Y, axis.X)
		local function along(p) -- hub-local (x, z) -> (t along the path, s to its right)
			local d = p - HUB
			return d:Dot(axis), d:Dot(right)
		end
		-- Landmarks the build places exactly (the ring's buildings: stall_* above and spawn_area's showpiece spots)
		local exactly = {}
		local spawnPart, padPart = area:FindFirstChild("Spawn"), area:FindFirstChild("StartPad")
		exactly.Spawn = spawnPart and flat(spawnPart.CFrame.Position)
		exactly.RaceStart = padPart and flat(padPart.CFrame.Position)
		local worldGate = area:FindFirstChild("WorldGate")
		local portalPart = worldGate and worldGate:FindFirstChild("Portal")
		exactly.WorldGate = portalPart and flat(portalPart.CFrame.Position)
		local raceGate = area:FindFirstChild("StartGate")
		local raceRoot = raceGate and (raceGate:IsA("BasePart") and raceGate or raceGate.PrimaryPart)
		exactly.RaceGate = raceRoot and flat(raceRoot.CFrame.Position)
		for _, row in L5.Landmarks do
			local got, want, tol = exactly[row[1]], row[2] + HUB, row[3]
			local off = got and (got - want).Magnitude or -1
			flag("l5_landmark_" .. row[1], got ~= nil and off <= tol, got and off or "missing", tol)
		end
		-- the World Portal faces the spawn from its new spot (4.3: "facing the spawn as before")
		local gateLook = portalPart and flat(portalPart.CFrame.LookVector) or Vector2.zero
		-- turned by the draft's Turn off facing the spawn (remodel draft 4: 0; was 30 left in draft 3, 10 in option A)
		local gateTurn = Draft.Pieces.WorldPortal.Turn
		local gateToSpawn = exactly.WorldGate and gateLook:Dot(Draft.Turned((HUB - exactly.WorldGate).Unit, gateTurn))
			or -1
		flag("l5_world_gate_faces_spawn", gateToSpawn >= 0.98, gateToSpawn, 0.98)

		-- The spawn and every scatter spot face Race Start (section 4 "Spawn scatter", section 7 "Sight line"; kept by L5).
		-- spawn_area judges the same on the live server; here on the fresh build (0.9 as SPAWN_FACING).
		local walk = SpawnArea.WalkCFrame(CFrame.new())
		local toPad = (SpawnArea.PAD_CENTRE - flat(walk.Position)).Unit
		local worstFace = flat(walk.LookVector).Unit:Dot(toPad)
		local taken = {}
		for i = 1, 20 do
			local cf = SpawnArea.ScatterCFrame(walk, taken, (i * 0.618) % 1)
			table.insert(taken, cf.Position)
			worstFace =
				math.min(worstFace, flat(cf.LookVector).Unit:Dot((SpawnArea.PAD_CENTRE - flat(cf.Position)).Unit))
		end
		flag("l5_spawn_and_scatter_face_race_start", worstFace >= 0.9, worstFace, 0.9)

		-- Join inside geometry (Studio 2026-11-30, World 1 first join on c14bf83a: the avatar inside Terrace1 at y ~1, stuck in
		-- GettingUp). Section 4: the SpawnLocation and the walk spawn are on the terrace's top step, every scatter spot on the spawn
		-- disc. A standing avatar's box (JOIN_BOX wide, 5 tall from its feet, feet WALK_ROOT_HEIGHT under the root, lifted 0.1)
		-- at the walk spawn and at each of the 18 scatter spots, and the box the engine spawns into over the whole SpawnLocation
		-- top, overlap no colliding part of the plaza (stand-ins included). spawn_area judges the real avatar in Studio.
		local solids = {}
		for _, d in area:GetDescendants() do
			if d:IsA("BasePart") and d.CanCollide ~= false then
				table.insert(solids, d)
			end
		end
		local function footprint(cf, size)
			local pts, dirs = {}, {}
			for _, x in { -1, 1 } do
				for _, y in { -1, 1 } do
					for _, z in { -1, 1 } do
						local w = cf:PointToWorldSpace(Vector3.new(x * size.X, y * size.Y, z * size.Z) / 2)
						table.insert(pts, w)
					end
				end
			end
			for _, v in { cf.RightVector, cf.UpVector, cf.LookVector } do
				local d = Vector2.new(v.X, v.Z)
				if d.Magnitude > 1e-3 then
					table.insert(dirs, d.Unit)
				end
			end
			return pts, dirs
		end
		local function boxesOverlap(cfA, sizeA, cfB, sizeB)
			local a, da = footprint(cfA, sizeA)
			local b, db = footprint(cfB, sizeB)
			local function range(pts, f)
				local least, most = math.huge, -math.huge
				for _, p in pts do
					local v = f(p)
					least, most = math.min(least, v), math.max(most, v)
				end
				return least, most
			end
			local ay0, ay1 = range(a, function(p)
				return p.Y
			end)
			local by0, by1 = range(b, function(p)
				return p.Y
			end)
			if ay1 <= by0 + 0.01 or by1 <= ay0 + 0.01 then
				return false
			end
			for _, dirs in { da, db } do
				for _, d in dirs do
					for _, ax in { d, Vector2.new(-d.Y, d.X) } do
						local f = function(p)
							return p.X * ax.X + p.Z * ax.Y
						end
						local a0, a1 = range(a, f)
						local b0, b1 = range(b, f)
						if a1 <= b0 + 0.05 or b1 <= a0 + 0.05 then
							return false
						end
					end
				end
			end
			return true
		end
		local JOIN_BOX = 4
		local function standsClear(rootCF)
			local feet = rootCF.Position.Y - SpawnArea.WALK_ROOT_HEIGHT
			local cf = CFrame.new(rootCF.Position.X, feet + 0.1 + 2.5, rootCF.Position.Z) * rootCF.Rotation
			local hits = {}
			for _, part in solids do
				if boxesOverlap(cf, Vector3.new(JOIN_BOX, 5, JOIN_BOX), part.CFrame, part.Size) then
					table.insert(hits, part.Name)
				end
			end
			return hits
		end
		local spots = { walk }
		for i = 1, 18 do
			table.insert(spots, CFrame.new(taken[i]) * walk.Rotation)
		end
		local blocked = {}
		for i, spot in spots do
			local hits = standsClear(spot)
			if #hits > 0 then
				table.insert(
					blocked,
					("%s: %s"):format(i == 1 and "walk" or "spot " .. (i - 1), table.concat(hits, " "))
				)
			end
		end
		flag("join_spots_clear_of_plaza", #blocked == 0, #blocked == 0 and 0 or table.concat(blocked, "; "), 0)
		local spawnLoc = area:FindFirstChild("Spawn")
		local engineHits = {}
		if spawnLoc then
			local top = spawnLoc.CFrame.Position.Y + spawnLoc.Size.Y / 2
			local cf = CFrame.new(spawnLoc.CFrame.Position.X, top + 0.1 + 2.5, spawnLoc.CFrame.Position.Z)
			for _, part in solids do
				if
					part ~= spawnLoc
					and boxesOverlap(cf, Vector3.new(spawnLoc.Size.X, 5, spawnLoc.Size.Z), part.CFrame, part.Size)
				then
					table.insert(engineHits, part.Name)
				end
			end
		end
		flag(
			"join_spawn_location_top_clear",
			spawnLoc ~= nil and #engineHits == 0,
			spawnLoc and (#engineHits == 0 and 0 or table.concat(engineHits, " ")) or "no Spawn",
			0
		)
		-- the walk spawn's feet stand on the terrace top, not under it (the capture: y ~1, the floor)
		local feetY = walk.Position.Y - SpawnArea.WALK_ROOT_HEIGHT
		flag("join_feet_on_terrace_top", math.abs(feetY - SpawnArea.SPAWN_TOP) <= L5.TopTol, feetY, SpawnArea.SPAWN_TOP)

		-- The L5 deck, its stairs, the four bastions and slots and slot 1's feet are retired (Sakura Dojo Hub items 3 and 4: the
		-- deck is removed, three gamepass pedestals replace the slots; HubTests.hub_pedestals).
		local spawnTop = SpawnArea.SPAWN_TOP

		-- the Saitamo pedestal stays hidden (owner 2026-11-29 "stays hidden"): the switch is off and nothing of it is planned
		flag(
			"l5_saitamo_hidden",
			Pieces.EXCLUSIVE_PEDESTAL_LIVE == false,
			tostring(Pieces.EXCLUSIVE_PEDESTAL_LIVE),
			"false"
		)
		local shippedPlan = Pieces.Plan(PlazaAssets, not WorldConfig.GATE_OPEN and world == 1)
		local pedestalRows = 0
		for _, row in shippedPlan.Placed do
			pedestalRows += row.Key == "LegendPedestal" and 1 or 0
		end
		flag("l5_saitamo_no_stand_planned", pedestalRows == 0, pedestalRows, 0)

		-- The deck's mesh and the path's stones from 56 are retired with the deck (item 4); the red carpet runs from the spawn
		-- terrace to the gate (item 1, HubTests.hub_layout).

		-- Floor edges (kept, now the plateau's rim, Sakura Dojo Hub item 9): every part of the moved pieces (the World Portal as
		-- shipped and as uploaded) and the uploaded gate meshes stand at least 2 studs inside the rim (Shared/HubLayout.RimAt, else
		-- the draft's) and east of x -92 (WRS 4.5).
		local hubLayout = H.module(Shared, "HubLayout")
		local rimAt = hubLayout and type(hubLayout.RimAt) == "function" and hubLayout.RimAt or Draft.RimAt
		local function edgeGap(p) -- hub-local
			local q = p - HUB
			local a = Draft.Polar(q)
			return math.min(rimAt(a) - q.Magnitude, q.X - Draft.RimMinX)
		end
		-- the rim alone (Shared/HubLayout.RimAt), as option A's draft measured the portal (owner 2026-12-01, design doc 4.43 item 9;
		-- WRS 4.5 "World Portal spot, option A": "inside the rim"); the rim is itself held at x >= -92 where that binds
		local function rimGap(p) -- hub-local
			local q = p - HUB
			return rimAt(Draft.Polar(q)) - q.Magnitude
		end
		local function partsGap(root)
			local g = math.huge
			for _, d in root and root:GetDescendants() or {} do
				if d:IsA("BasePart") then
					for _, c in partCorners(d) do
						g = math.min(g, edgeGap(Vector2.new(c.X, c.Z)))
					end
				end
			end
			return g
		end
		local pieceGate = uploaded(function()
			return SpawnArea.WorldGate(CFrame.new())
		end)
		for name, root in { WorldGate = worldGate, WorldGatePiece = pieceGate } do
			local g = partsGap(root)
			flag(
				"l5_" .. name .. "_inside_floor",
				g >= L5.EdgeMin and g < math.huge,
				g == math.huge and "missing" or g,
				L5.EdgeMin
			)
		end
		for _, key in { "WorldGateLocked", "WorldGateOpen" } do
			local asset, g = pieceRows[key], math.huge
			-- the mesh in the gate's frame (turned by the draft's Turn, 0 since remodel draft 4), against the rim
			local face = exactly.WorldGate and Draft.Turned((HUB - exactly.WorldGate).Unit, gateTurn)
			for _, p in face and asset and asset.Parts or {} do
				local pos = Vector3.new(exactly.WorldGate.X, FLOOR, exactly.WorldGate.Y)
				local cf, size = assetBox(pos, Vector3.new(face.X, 0, face.Y), p)
				local probe = Instance.new("Part")
				probe.Size, probe.CFrame = size, cf
				for _, c in partCorners(probe) do
					g = math.min(g, rimGap(Vector2.new(c.X, c.Z)))
				end
			end
			flag(
				"l5_" .. key .. "_mesh_inside_floor",
				g >= L5.EdgeMin and g < math.huge,
				g == math.huge and "missing" or g,
				L5.EdgeMin
			)
			-- and east of x -92 (WRS 4.5 table, World Portal terrace "kept inside x >= -92"), margin 0
			local west = math.huge
			for _, p in face and asset and asset.Parts or {} do
				local pos = Vector3.new(exactly.WorldGate.X, FLOOR, exactly.WorldGate.Y)
				local cf, size = assetBox(pos, Vector3.new(face.X, 0, face.Y), p)
				local probe = Instance.new("Part")
				probe.Size, probe.CFrame = size, cf
				for _, c in partCorners(probe) do
					west = math.min(west, c.X - HUB.X - Draft.RimMinX)
				end
			end
			flag(
				"l5_" .. key .. "_mesh_east_of_min_x",
				west >= 0 and west < math.huge,
				west == math.huge and "missing" or west,
				0
			)
		end

		-- Join view (4.3 "Join view", design doc 4.43 "Balcony prow" 1): from the default join camera, Race Start (torii and sign)
		-- and the World Portal are whole in the 16:9 frame, and no part or mesh covers the RACE START sign. Cover: every visible
		-- part of the plaza as shipped (the boss gate by its switch) but the torii and the pad, and the box of every mesh the
		-- shipped dressing plan stands but the torii's own (the sky loop's exclusion went with the loop, hub layout H1 2026-11-30).
		-- Not covered: the merchants' rigs, the floating headers, the client's statue (hidden, owner 2026-11-29).
		local axis3 = Vector3.new(axis.X, 0, axis.Y)
		local spawn3 = Vector3.new(HUB.X, 0, HUB.Y)
		-- the join camera's numbers as SpawnArea ships them (one source with SpawnArea.JoinCamera), pinned to the spec's
		local J = type(SpawnArea.JOIN_CAMERA) == "table" and SpawnArea.JOIN_CAMERA or {}
		local joinNumbers = ("%s %s %s"):format(tostring(J.Back), tostring(J.Up), tostring(J.Head))
		local wantNumbers = ("%s %s %s"):format(tostring(L5.JoinBack), tostring(L5.JoinUp), tostring(L5.Head))
		flag("join_camera_numbers", joinNumbers == wantNumbers, joinNumbers, wantNumbers)
		local eye = spawn3 - axis3 * (J.Back or L5.JoinBack) + Vector3.new(0, spawnTop + 3 + (J.Up or L5.JoinUp), 0)
		local camera = CFrame.lookAt(eye, spawn3 + Vector3.new(0, spawnTop + (J.Head or L5.Head), 0))
		local tanV = math.tan(math.rad(L5.Fov / 2))
		local tanH = tanV * L5.Aspect
		local function inFrame(p)
			local l = camera:PointToObjectSpace(p)
			local depth = -l.Z
			return depth > 0 and math.abs(l.X / depth) <= tanH and math.abs(l.Y / depth) <= tanV
		end
		local function grid(target)
			local c, w, y0, y1 = target[1] + HUB, target[2], target[3], target[4]
			local d = (c - Vector2.new(eye.X, eye.Z)).Unit
			local across = Vector2.new(d.Y, -d.X)
			local pts = {}
			for i = 0, L5.Grid - 1 do
				for j = 0, L5.Grid - 1 do
					local u, v = (i + 0.5) / L5.Grid - 0.5, (j + 0.5) / L5.Grid
					local at = c + across * u * w
					table.insert(pts, Vector3.new(at.X, FLOOR + y0 + (y1 - y0) * v, at.Y))
				end
			end
			return pts
		end
		-- each target where the build stands it (the pad, the portal), at the draft's size
		local padAt, portalAt = exactly.RaceGate or exactly.RaceStart or HUB, exactly.WorldGate or HUB
		local function targetAt(target, spot)
			return { spot - HUB, target[2], target[3], target[4] }
		end
		local targets = {
			RaceStartTorii = targetAt(L5.RaceStartTorii, padAt),
			RaceStartSign = targetAt(L5.RaceStartSign, padAt),
			WorldPortal = targetAt(L5.WorldPortal, portalAt),
		}
		for name, target in targets do
			local framed, pts = 0, grid(target)
			for _, p in pts do
				framed += inFrame(p) and 1 or 0
			end
			if name == "WorldPortal" then
				-- remodel draft 4 (owner 2026-12-02, "B1, L1, keep in view, approved"; design doc 4.43 item 13, CAMERA_SPEC "Join",
				-- contract "World Portal in the join view"): on the Boss terrace's old spot the World Portal is whole in the join
				-- view at Head 7.0: its box's grid and every corner of its mesh boxes (PlazaPieceAssets WorldGateLocked /
				-- WorldGateOpen parts, on the terrace top, facing the spawn) inside the 16:9, 70-degree frame. Replaces draft 3's
				-- l5_join_WorldPortal_out_of_frame (and, before it, l5_join_WorldPortal_in_frame).
				local corners, inCorners = 0, 0
				local gateY = FLOOR + Draft.TerraceTop.WorldPortalTerrace
				local face = exactly.WorldGate and Draft.Turned((HUB - exactly.WorldGate).Unit, gateTurn)
				for _, key in { "WorldGateLocked", "WorldGateOpen" } do
					local asset = pieceRows[key]
					for _, p in face and asset and asset.Parts or {} do
						local cf, size = assetBox(
							Vector3.new(exactly.WorldGate.X, gateY, exactly.WorldGate.Y),
							Vector3.new(face.X, 0, face.Y),
							p
						)
						local probe = Instance.new("Part")
						probe.Size, probe.CFrame = size, cf
						for _, c in partCorners(probe) do
							corners += 1
							inCorners += inFrame(c) and 1 or 0
						end
					end
				end
				flag(
					"join_WorldPortal_whole_in_frame",
					framed == #pts and corners > 0 and inCorners == corners,
					("grid %d of %d, mesh corners %d of %d"):format(framed, #pts, inCorners, corners),
					"all"
				)
			else
				flag("l5_join_" .. name .. "_in_frame", framed == #pts, ("%d of %d"):format(framed, #pts), #pts)
			end
		end
		-- The join camera (Studio 2026-11-30, World 2 join on c14bf83a: the camera looked down -Z, Race Start, the World 1 portal
		-- and buds 2-4 behind or beside it). Section 7 "Sight line" and 4.3 "Join view": every join, in both worlds, new or returning
		-- player, the camera starts behind the avatar looking at Race Start, not only the avatar's facing. Contract (proposed):
		-- SpawnArea.JoinCamera(startCFrame) is that camera's CFrame, which the client sets on every join. Its look points at the
		-- StartPad within SPAWN_FACING (0.9, spawn_area) and Race Start's torii and sign are whole in its 16:9 frame.
		local joinCamera = type(SpawnArea.JoinCamera) == "function" and SpawnArea.JoinCamera(CFrame.new()) or nil
		flag("join_camera_contract", typeof(joinCamera) == "CFrame", joinCamera and 1 or "no SpawnArea.JoinCamera", 1)
		local camLook = joinCamera and flat(joinCamera.LookVector) or Vector2.zero
		local camToPad = joinCamera and (SpawnArea.PAD_CENTRE - flat(joinCamera.Position)).Unit or Vector2.zero
		local camDot = camLook.Magnitude > 1e-3 and camLook.Unit:Dot(camToPad) or -1
		flag("join_camera_looks_at_race_start", camDot >= 0.9, camDot, 0.9)
		for _, name in { "RaceStartTorii", "RaceStartSign" } do
			local framed, pts = 0, grid(targets[name])
			for _, p in pts do
				local l = joinCamera and joinCamera:PointToObjectSpace(p)
				local depth = l and -l.Z or 0
				framed += (depth > 0 and math.abs(l.X / depth) <= tanH and math.abs(l.Y / depth) <= tanV) and 1 or 0
			end
			flag("join_camera_" .. name .. "_in_frame", framed == #pts, ("%d of %d"):format(framed, #pts), #pts)
		end
		local behindPortal = joinCamera and joinCamera:PointToObjectSpace(Vector3.new(portalAt.X, 18, portalAt.Y)).Z < 0
		flag("join_camera_world_portal_ahead", behindPortal == true, behindPortal and 1 or 0, 1)

		-- WORLD_REDESIGN_SPEC 4.4 "Gate label" (proposed, 2026-11-30): in the join view (the l5_join camera above) the World
		-- Portal's label and the RACE START header stay at least LabelGap px apart at 400, 720 and 1080 px tall (16:9) (the gate
		-- label whole in the frame went with "whole in the join view", 2026-12-02; reported as information). Each label's centre: its adornee (an Attachment's world position, else the part's)
		-- plus StudsOffsetWorldSpace, and StudsOffset along the camera; its px size Offset + Scale * H / (2 depth tan 35).
		-- RACE START: Client/PlazaWayfinding hangs it at PlazaAssets.Landmarks.RaceStart (world, the spawn at (0, 0)) with
		-- Shared/PlazaHeader.RACE_START_SIZE (the one number the client builds it with). Its own box already pokes over the
		-- frame's top (not from H1): that is reported, as information, in join_labels_race_start_in_frame_info.
		do
			local function rectOf(centre, size, sizeOffset, h)
				local l = camera:PointToObjectSpace(centre)
				local depth = -l.Z
				if depth <= 0 then
					return nil
				end
				local w = h * L5.Aspect
				local perStud = h / (2 * depth * tanV)
				local pw, ph = size.X.Offset + size.X.Scale * perStud, size.Y.Offset + size.Y.Scale * perStud
				local cx = w / 2 * (1 + l.X / depth / tanH) + (sizeOffset and sizeOffset.X or 0) * pw
				local cy = h / 2 * (1 - l.Y / depth / tanV) - (sizeOffset and sizeOffset.Y or 0) * ph
				return { L = cx - pw / 2, R = cx + pw / 2, T = cy - ph / 2, B = cy + ph / 2, W = w, H = h }
			end
			local function over(box)
				return math.max(-box.L, -box.T, box.R - box.W, box.B - box.H, 0)
			end
			local gateGui = worldGate and find(worldGate, "BillboardGui", "Label")
			local gateCentre = nil
			if gateGui then
				local ad = gateGui.Adornee or gateGui.Parent
				local base = nil
				if ad and ad:IsA("Attachment") then
					local part = ad.Parent
					base = part and part:IsA("BasePart") and (part.CFrame * ad.CFrame).Position or nil
				elseif ad and ad:IsA("BasePart") then
					base = ad.CFrame.Position
				end
				if base then
					gateCentre = base
						+ (gateGui.StudsOffsetWorldSpace or Vector3.zero)
						+ camera:VectorToWorldSpace(gateGui.StudsOffset or Vector3.zero)
				end
			end
			local PlazaHeader = require(Shared.PlazaHeader)
			local raceSize = PlazaHeader.RACE_START_SIZE
			local raceAt = PlazaAssets.Landmarks and PlazaAssets.Landmarks.RaceStart
			local raceCentre = raceAt and raceAt + Vector3.new(HUB.X, 0, HUB.Y)
			local fails, info = {}, {}
			if not gateCentre then
				table.insert(fails, "no World Portal Label billboard on an Attachment or part")
			end
			if typeof(raceSize) ~= "UDim2" then
				table.insert(fails, "no PlazaHeader.RACE_START_SIZE")
			end
			if not raceCentre then
				table.insert(fails, "no PlazaAssets.Landmarks.RaceStart")
			end
			local worst = math.huge
			if #fails == 0 then
				for _, h in H1.LabelHeights do
					local g = rectOf(gateCentre, gateGui.Size, gateGui.SizeOffset, h)
					local rs = rectOf(raceCentre, raceSize, nil, h)
					if not (g and rs) then
						table.insert(fails, ("%d px: a label behind the camera"):format(h))
						continue
					end
					local gap = math.max(rs.L - g.R, g.L - rs.R, rs.T - g.B, g.T - rs.B)
					worst = math.min(worst, gap)
					if gap < H1.LabelGap then
						table.insert(fails, ("%d px: gap %.1f"):format(h, gap))
					end
					-- the gate label in the frame was "whole in the join view"'s; since remodel draft 3 (owner 2026-12-02, design doc
					-- 4.43 item 12) the portal is out of the join view, so its label may be out too: only the gap is held
					table.insert(info, ("%d px: gate label %.0f px outside"):format(h, over(g)))
					table.insert(info, ("%d px: %.0f px outside"):format(h, over(rs)))
				end
			end
			flag(
				"join_labels_clear",
				#fails == 0,
				#fails == 0 and ("least gap %.1f px"):format(worst) or table.concat(fails, "; "),
				("gap >= %d px"):format(H1.LabelGap)
			)
			-- information only (always passes): how far RACE START's own box reaches past the frame
			flag(
				"join_labels_race_start_in_frame_info",
				true,
				#info > 0 and table.concat(info, "; ") or "not measured",
				"information"
			)
		end

		Switch.LIVE = gateWas
		local view = SpawnArea.Build(CFrame.new())
		Switch.LIVE = true
		local covers = {}
		for _, d in view:GetDescendants() do
			local own = d:IsDescendantOf(view:FindFirstChild("StartGate")) or d.Name == "StartPad"
			if d:IsA("BasePart") and not own and (d.Transparency or 0) < 1 then
				table.insert(covers, { d.Name, d.CFrame, d.Size })
			end
		end
		for _, row in shippedPlan.Placed do
			local asset = shippedPlan.Assets[row.Key]
			if asset and row.Key ~= "HeroTorii" then -- the sky loop's exclusion went with the loop (hub layout H1)
				for _, p in asset.Parts do
					local cf, size = assetBox(row.Pos + Vector3.new(HUB.X, 0, HUB.Y), row.Face, p)
					table.insert(covers, { row.Key, cf, size })
				end
			end
		end
		local seenPts, cover = 0, {}
		local signPts = grid(targets.RaceStartSign)
		for _, p in signPts do
			local dir = p - eye
			local stop = eye + dir.Unit * (dir.Magnitude - L5.CoverSkip)
			local hit = nil
			for _, c in covers do
				if segmentHitsBox(eye, stop, c[2], c[3]) then
					hit = c[1]
					break
				end
			end
			if hit then
				cover[hit] = (cover[hit] or 0) + 1
			else
				seenPts += 1
			end
		end
		local coverText = {}
		for k, n in cover do
			table.insert(coverText, k .. " " .. n)
		end
		table.sort(coverText)
		flag(
			"l5_join_race_start_sign_not_covered",
			seenPts == #signPts,
			seenPts == #signPts and #signPts or table.concat(coverText, ", "),
			#signPts
		)

		-- The fuller layout's statue
		local exclusive = PlazaAssets.Exclusive
		local moved = (flat(exclusive.Pos) - LAYOUT.Statue).Magnitude
		flag("layout_statue", moved <= LAYOUT.PosTol, moved, LAYOUT.PosTol)
		-- Facing: replaced 2026-11-30 (owner "Face the path", WORLD_REDESIGN_SPEC 4.3 "Pedestal slots" Facing; was "faces the
		-- spawn"): every slot and the statue on slot 1 turn toward the walkway as drafted (draft_spawn_layouts.py ped_face "path":
		-- across to the path and 0.55 back toward the walker coming from the spawn). Same 0.98 as before.
		-- Facing: "Face the spawn" (owner 2026-11-30, Sakura Dojo Hub item 3; replaces L5's "Face the path")
		local front = flat(exclusive.Face).Unit:Dot((-flat(exclusive.Pos)).Unit)
		flag("layout_statue_faces_spawn", front >= 0.98, front, 0.98)
		-- layout_loop_posts retired 2026-11-30: hub layout H1 (owner 2026-11-30, design doc 4.43 "Hub layout H1" 5) removes the sky
		-- loop and its posts; the outline track's checks below take its place.

		-- Hub layout H1 (owner 2026-11-30, design doc 4.43 "Hub layout H1", WORLD_REDESIGN_SPEC 4.4), both worlds
		-- Footprints on the floor plane: a part's (or a box's) 8 corners and its turned axes, and the gap between two (SAT; <= 0
		-- overlaps)
		local function print2d(cf, size)
			local pts, dirs = {}, {}
			for _, x in { -1, 1 } do
				for _, y in { -1, 1 } do
					for _, z in { -1, 1 } do
						local w = cf:PointToWorldSpace(Vector3.new(x * size.X, y * size.Y, z * size.Z) / 2)
						table.insert(pts, Vector2.new(w.X, w.Z))
					end
				end
			end
			for _, v in { cf.RightVector, cf.UpVector, cf.LookVector } do
				local d = Vector2.new(v.X, v.Z)
				if d.Magnitude > 1e-3 then
					table.insert(dirs, d.Unit)
				end
			end
			return { Points = pts, Dirs = dirs }
		end
		local function gap2d(a, b)
			local best = -math.huge
			for _, poly in { a, b } do
				for _, d in poly.Dirs do
					for _, ax in { d, Vector2.new(-d.Y, d.X) } do
						local aMin, aMax, bMin, bMax = math.huge, -math.huge, math.huge, -math.huge
						for _, p in a.Points do
							aMin, aMax = math.min(aMin, p:Dot(ax)), math.max(aMax, p:Dot(ax))
						end
						for _, p in b.Points do
							bMin, bMax = math.min(bMin, p:Dot(ax)), math.max(bMax, p:Dot(ax))
						end
						best = math.max(best, bMin - aMax, aMin - bMax)
					end
				end
			end
			return best
		end
		local function partsOf(root, collidingOnly)
			local out = {}
			for _, d in root and root:GetDescendants() or {} do
				if d:IsA("BasePart") and (not collidingOnly or d.CanCollide ~= false) then
					table.insert(out, { Name = d.Name, CFrame = d.CFrame, Size = d.Size })
				end
			end
			return out
		end
		-- the boxes of a mesh row's parts stood at `frame` (an asset's front is its +Z, as assetBox)
		local function meshBoxes(key, frame)
			local out, row = {}, pieceRows[key]
			for _, p in frame and row and row.Parts or {} do
				local look = frame.LookVector
				local cf, size = assetBox(frame.Position, look, p)
				table.insert(out, { Name = key, CFrame = cf, Size = size })
			end
			return out
		end
		local function closest(listA, listB)
			local g, pair = math.huge, nil
			for _, a in listA do
				local pa = print2d(a.CFrame, a.Size)
				for _, b in listB do
					local d = gap2d(pa, print2d(b.CFrame, b.Size))
					if d < g then
						g, pair = d, a.Name .. "/" .. b.Name
					end
				end
			end
			return g, pair
		end
		local function value(g, pair)
			return g == math.huge and "missing" or ("%.2f %s"):format(g, pair or "")
		end
		local function sideOf(p) -- hub-local; > 0: the player's right at the spawn, facing Race Start
			local _, s = along(p)
			return s
		end

		-- 1. The world gate ahead-left on the Boss terrace's old spot (design doc 4.43 item 13, owner 2026-12-02, remodel draft 4:
		-- -40 / 112, within the draft's 1 stud; was item 12's -67 / 128, hub_world_gate_left_item_12, and before it on the
		-- right, hub_world_gate_right); the Boss Gate (World 2's, built here with its switch on) and the Summon altar on the left
		local gateSide = exactly.WorldGate and sideOf(exactly.WorldGate)
		local gateOff = exactly.WorldGate and (exactly.WorldGate - drafted("WorldPortal")).Magnitude or -1
		local gateTol = Draft.Pieces.WorldPortal.DistTol or Draft.PosTol
		flag(
			"hub_world_gate_left_item_13",
			gateSide ~= nil and gateSide < 0 and gateOff >= 0 and gateOff <= gateTol,
			gateSide and ("side %.1f, %.1f off the item-13 spot"):format(gateSide, gateOff) or "missing",
			("< 0, within %.1f"):format(gateTol)
		)
		local bossModel = area:FindFirstChild("BossGate")
		local bossPart = bossModel and bossModel.PrimaryPart
		local bossSide = bossPart and sideOf(flat(bossPart.CFrame.Position))
		flag("hub_boss_gate_left", bossSide ~= nil and bossSide < 0, bossSide or "missing", "< 0")
		local altarModel = area:FindFirstChild("SidekickAltar")
		local altarPart = altarModel and altarModel.PrimaryPart
		-- the altar moves behind the spawn (Sakura Dojo Hub item 5; was on the left, H1 item 2)
		local altarAlong = altarPart and (along(flat(altarPart.CFrame.Position)))
		flag("hub_altar_behind", altarAlong ~= nil and altarAlong < -100, altarAlong or "missing", "< -100")

		-- 2. Every mesh placement stands on its stand-in: the gate's meshes on the built Portal, facing as it does; each stall's
		-- mesh (Shared/PlazaPieceAssets) and its Placed row (Shared/PlazaAssets: the legacy mesh, the accents) on the stall's frame
		local gateLook2 = portalPart and flat(portalPart.CFrame.LookVector)
		for _, key in { "WorldGateLocked", "WorldGateOpen" } do
			local row = pieceRows[key]
			local at = row and row.Pos and flat(row.Pos) + HUB
			local off = at and exactly.WorldGate and (at - exactly.WorldGate).Magnitude or -1
			flag("gate_mesh_at_stand_in_" .. key, at ~= nil and exactly.WorldGate ~= nil and off <= TOL, off, TOL)
			local dot = row and row.Face and gateLook2 and flat(row.Face).Unit:Dot(gateLook2.Unit) or -1
			flag("gate_mesh_faces_as_stand_in_" .. key, dot >= 0.98, dot, 0.98)
		end
		local stallFrames = {}
		for _, pair in H1.Stalls do
			local key, name = pair[1], pair[2]
			local model = area:FindFirstChild(name)
			local spot = find(model, "Attachment", "MerchantSpot")
			local merchant = require(Shared.PlazaMerchants)[name]
			-- MerchantSpot = the stall's frame * its keeper's Feet (SpawnArea merchantSpot); the frame's look faces the spawn
			local frame = spot and merchant and spot.WorldCFrame * CFrame.new(-merchant.Feet)
			stallFrames[name] = frame
			local here = frame and flat(frame.Position)
			local hereLook = frame and flat(frame.LookVector).Unit
			local rows = { { "stall_mesh", pieceRows[key] } }
			for _, placedRow in PlazaAssets.Placed do
				if placedRow.Key == key then
					table.insert(rows, { "stall_placed_row", placedRow })
				end
			end
			if #rows == 1 then
				table.insert(rows, { "stall_placed_row", nil })
			end
			for _, r0 in rows do
				local row = r0[2]
				local at = row and row.Pos and flat(row.Pos) + HUB
				local off = at and here and (at - here).Magnitude or -1
				flag(r0[1] .. "_at_stand_in_" .. key, at ~= nil and here ~= nil and off <= TOL, off, TOL)
				local dot = row and row.Face and hereLook and flat(row.Face).Unit:Dot(hereLook) or -1
				flag(r0[1] .. "_faces_as_stand_in_" .. key, dot >= 0.98, dot, 0.98)
			end
		end

		-- 3. Shop, Market and Index (the left side since Sakura Dojo Hub item 5): about 6 studs apart or more, their meshes never
		-- meet, each facing the spawn (stall_*_facing above)
		local footprints, standIns, meshes = {}, {}, {}
		for _, pair in H1.Stalls do
			local key, name = pair[1], pair[2]
			standIns[name] = partsOf(area:FindFirstChild(name), true)
			meshes[name] = meshBoxes(key, stallFrames[name])
			local boxes = partsOf(area:FindFirstChild(name), false)
			for _, b in meshes[name] do
				table.insert(boxes, b)
			end
			footprints[name] = boxes
			-- the cluster radius round the Market is retired: item 5 moves Shop, Market and Index to the left side, front to back
			-- Index, Market, Shop (HubTests.hub_layout)
		end

		-- the gap between neighbours' footprints (their colliding stand-ins); their meshes' part boxes never meet
		for _, pair in { { "ShopStall", "Marketplace" }, { "Marketplace", "IndexBoard" } } do
			local g, between = closest(standIns[pair[1]], standIns[pair[2]])
			flag(
				"hub_cluster_gap_" .. pair[1] .. "_" .. pair[2],
				g >= H1.ClusterGap and g < math.huge,
				value(g, between),
				H1.ClusterGap
			)
			local gm, meshPair = closest(meshes[pair[1]], meshes[pair[2]])
			flag(
				"hub_cluster_meshes_apart_" .. pair[1] .. "_" .. pair[2],
				gm > 0 and gm < math.huge,
				value(gm, meshPair),
				"> 0"
			)
		end

		-- 4. No potion merchant (4.43 "Hub layout H1" 4): no stall, prompt, mesh, sign or keeper (merchant_cast_is_four)
		flag("stall_no_PotionsStall", area:FindFirstChild("PotionsStall") == nil)
		flag("no_prompt_OpenPotions", find(area, "ProximityPrompt", "OpenPotions") == nil)
		local potionRows = {}
		if PlazaAssets.Assets.POTIONSStall then
			table.insert(potionRows, "PlazaAssets.Assets")
		end
		if pieceRows.POTIONSStall then
			table.insert(potionRows, "PlazaPieceAssets")
		end
		for _, list in { { "Placed", shippedPlan.Placed }, { "PlazaAssets.Placed", PlazaAssets.Placed } } do
			for _, row in list[2] do
				if row.Key == "POTIONSStall" then
					table.insert(potionRows, list[1])
				end
			end
		end
		for _, list in { { "Signs", shippedPlan.Signs }, { "PlazaAssets.Signs", PlazaAssets.Signs } } do
			for _, row in list[2] do
				if row.Text == "POTIONS" then
					table.insert(potionRows, list[1] .. " POTIONS")
				end
			end
		end
		flag(
			"no_potions_meshes_or_signs",
			#potionRows == 0,
			#potionRows == 0 and 0 or table.concat(potionRows, ", "),
			0
		)

		-- 5. No sky loop (4.43 "Hub layout H1" 5): no ribbon mesh, posts or loop numbers anywhere
		local loopLeft = {}
		if PlazaAssets.Assets.SkyLoop then
			table.insert(loopLeft, "PlazaAssets.Assets")
		end
		if pieceRows.SkyLoop then
			table.insert(loopLeft, "PlazaPieceAssets (posts " .. tostring(pieceRows.SkyLoop.Posts ~= nil) .. ")")
		end
		for _, list in { { "PlazaAssets.Placed", PlazaAssets.Placed }, { "Plan", shippedPlan.Placed } } do
			for _, row in list[2] do
				if row.Key == "SkyLoop" then
					table.insert(loopLeft, list[1])
				end
			end
		end
		if shippedPlan.Assets.SkyLoop then
			table.insert(loopLeft, "Plan.Assets")
		end
		for _, field in { "LoopRadius", "LoopHeight" } do
			if PlazaAssets[field] ~= nil then
				table.insert(loopLeft, field)
			end
		end
		if area:FindFirstChild("SkyLoop", true) then
			table.insert(loopLeft, "SpawnArea.SkyLoop")
		end
		flag("no_sky_loop", #loopLeft == 0, #loopLeft == 0 and 0 or table.concat(loopLeft, ", "), 0)

		-- 6. The outline track: SpawnArea.OUTLINE_TRACK, the corner list SpawnArea.OutlineTrack() (from FLOOR_REACH and
		-- SAKURA_PIT) and Model OutlineTrack, one flat neon strip along it
		local T = type(SpawnArea.OUTLINE_TRACK) == "table" and SpawnArea.OUTLINE_TRACK or {}
		local gotNumbers = ("%s %s %s %s"):format(
			tostring(T.Inset),
			tostring(T.Width),
			tostring(T.Top),
			tostring(T.Thickness)
		)
		local trackSpec = H1.Track
		local wantTrack = ("%s %s %s %s"):format(trackSpec.Inset, trackSpec.Width, trackSpec.Top, trackSpec.Thickness)
		flag("outline_track_numbers", gotNumbers == wantTrack, gotNumbers, wantTrack)
		-- The corner list (SpawnArea.OutlineTrack() from FLOOR_REACH and SAKURA_PIT) is retired: the lane follows the plateau's
		-- rim inside the railing (Sakura Dojo Hub item 10, WRS 4.5 "Runner lane"; HubTests.hub_layout hub_lane_*).

		local outline = area:FindFirstChild("OutlineTrack")
		local strips = {}
		for _, d in outline and outline:GetDescendants() or {} do
			if d:IsA("BasePart") then
				table.insert(strips, d)
			end
		end
		flag(
			"outline_track_model",
			outline ~= nil and outline:IsA("Model") and #strips > 0,
			outline and #strips or "no SpawnArea.OutlineTrack",
			"a Model with strips"
		)
		-- each strip: flat, Width across, Thickness tall, its top Top over the floor
		local badStrip = {}
		for _, part in strips do
			local across, tall = math.min(part.Size.X, part.Size.Z), part.Size.Y
			local top = part.CFrame.Position.Y + tall / 2
			local up = math.abs(part.CFrame.UpVector.Y)
			if
				up < 0.999
				or math.abs(across - trackSpec.Width) > 0.01
				or math.abs(tall - trackSpec.Thickness) > 0.01
				or math.abs(top - (FLOOR + trackSpec.Top)) > 0.01
			then
				table.insert(badStrip, ("%s %.2f x %.2f top %.2f"):format(part.Name, across, tall, top))
			end
		end
		flag(
			"outline_track_strip_size",
			#strips > 0 and #badStrip == 0,
			#badStrip == 0 and #strips or table.concat(badStrip, "; "),
			"all"
		)
		local wantColour = H1.Colour[world]
		local offColour, loose = {}, {}
		for _, part in strips do
			local c = part.Color
			local same = math.abs(c.R - wantColour.R) < 0.003
				and math.abs(c.G - wantColour.G) < 0.003
				and math.abs(c.B - wantColour.B) < 0.003
			if not same or part.Material ~= Enum.Material.Neon then
				table.insert(offColour, part.Name)
			end
			if not part.Anchored or part.CanCollide or part.CanTouch or part.CanQuery or part.CastShadow then
				table.insert(loose, part.Name)
			end
		end
		flag(
			"outline_track_colour_w" .. world,
			#strips > 0 and #offColour == 0,
			#strips == 0 and "no strips" or #offColour == 0 and 0 or table.concat(offColour, " "),
			"neon " .. wantColour:ToHex()
		)
		flag(
			"outline_track_no_collide_touch_query",
			#strips > 0 and #loose == 0,
			#strips == 0 and "no strips" or #loose == 0 and 0 or table.concat(loose, " "),
			0
		)
		-- inside the plateau's rim by the lane's inset (Sakura Dojo Hub item 10 "inside the railing"; WRS 4.5 "Runner lane": inset
		-- about 6, 10 on the bank, ramped at its edges, Shared/HubLayout.LaneInsetAt), within the lane tolerance. Was a fixed 4
		-- from the floor's edges; near the Race Start gap the rim is held at x -92 (WRS 4.5), so 4 from x -92 contradicted it.
		local insetAt = hubLayout and type(hubLayout.LaneInsetAt) == "function" and hubLayout.LaneInsetAt or nil
		local laneShort, laneShortAt = math.huge, nil
		for _, part in strips do
			local p = flat(part.CFrame.Position) - HUB
			local a = Draft.Polar(p)
			local need = insetAt and insetAt(a) or Draft.Lane.Inset
			local short = (rimAt(a) - p.Magnitude) - (need - Draft.Lane.Tol)
			if short < laneShort then
				laneShort, laneShortAt = short, ("%s at %.0f deg"):format(part.Name, a)
			end
		end
		flag(
			"outline_track_inside_floor",
			#strips > 0 and insetAt ~= nil and laneShort >= 0,
			insetAt == nil and "no HubLayout.LaneInsetAt"
				or laneShort == math.huge and "missing"
				or ("%.2f (%s)"):format(laneShort, tostring(laneShortAt)),
			">= 0 (rim - inset - tol)"
		)
		-- clear of every colliding ground part of the plaza: it passes the torii and the World Portal's foot without touching them
		local ground = {}
		for _, d in area:GetDescendants() do
			local own = outline and d:IsDescendantOf(outline)
			local skip = string.sub(d.Name, 1, 5) == "Floor"
				or d.Name == "StartPad"
				or string.sub(d.Name, 1, 7) == "Terrace"
			if d:IsA("BasePart") and not own and not skip and d.CanCollide ~= false then
				local bottom = math.huge
				for _, c in partCorners(d) do
					bottom = math.min(bottom, c.Y)
				end
				if bottom < FLOOR + H1.RunnerHeight then
					table.insert(ground, { Name = d.Name, CFrame = d.CFrame, Size = d.Size })
				end
			end
		end
		local laneGap, lanePair = closest(partsOf(outline, false), ground)
		flag(
			"outline_track_clear_of_ground_parts",
			#strips > 0 and laneGap >= H1.TrackClear,
			value(laneGap, lanePair),
			H1.TrackClear
		)

		-- 7. Nothing blocks the spawn, the deck, the path or the gate pad: no part of the moved pieces (the World Portal as shipped
		-- and as uploaded, its meshes, the Shop, Market and Index and their meshes, the outline track) overlaps the spawn, its
		-- terrace, the deck (bastions and stairs included), the path (its stones from 56 studs to the pad) or the pad (the strip
		-- passes under the pad: WORLD_REDESIGN_SPEC 4.4); the World Portal keeps the plan's clearances
		-- the red carpet (Sakura Dojo Hub item 1, draft 2: 14 wide, centre 60 ahead, 67 long, from the spawn terrace to the
		-- gate's front) replaces the path and the deck here
		local carpet = Draft.Pieces.Carpet
		local carpetMid = carpet.At + HUB
		local pathBand = {
			Name = "Carpet",
			CFrame = CFrame.lookAt(
				Vector3.new(carpetMid.X, FLOOR, carpetMid.Y),
				Vector3.new(carpetMid.X + axis.X, FLOOR, carpetMid.Y + axis.Y)
			),
			Size = Vector3.new(carpet.Size.X, 1, carpet.Size.Y),
		}
		local blockers = { pathBand }
		for _, name in { "Spawn", "Terrace1", "Terrace2", "Terrace3" } do
			local p = area:FindFirstChild(name)
			if p and p:IsA("BasePart") then
				table.insert(blockers, { Name = name, CFrame = p.CFrame, Size = p.Size })
			end
		end
		local padBox = padPart and { { Name = "StartPad", CFrame = padPart.CFrame, Size = padPart.Size } } or {}
		local gateFrame = portalPart
			and exactly.WorldGate
			and (function()
				local d = Draft.Turned((HUB - exactly.WorldGate).Unit, gateTurn) -- option A's turn
				local at = Vector3.new(exactly.WorldGate.X, FLOOR, exactly.WorldGate.Y)
				return CFrame.lookAt(at, at + Vector3.new(d.X, 0, d.Y))
			end)()
		local gateBoxes = partsOf(worldGate, false)
		for _, b in partsOf(pieceGate, false) do
			table.insert(gateBoxes, b)
		end
		for _, key in { "WorldGateLocked", "WorldGateOpen" } do
			for _, b in meshBoxes(key, gateFrame) do
				table.insert(gateBoxes, b)
			end
		end
		local pieces = { WorldGate = gateBoxes, OutlineTrack = partsOf(outline, false) }
		for name, boxes in footprints do
			pieces[name] = boxes
		end
		for name, boxes in pieces do
			-- the lane crosses the carpet's head (WRS 4.5 "Runner lane"): it is held to the spawn and the pad only
			local g, pair = closest(boxes, name == "OutlineTrack" and { table.unpack(blockers, 2) } or blockers)
			if name ~= "OutlineTrack" then
				local gPad, pairPad = closest(boxes, padBox)
				if gPad < g then
					g, pair = gPad, pairPad
				end
			end
			flag("hub_clear_" .. name, #boxes > 0 and g > 0, value(g, pair), "> 0")
		end
		-- hub_world_gate_clear_of_deck retired with the deck (item 4)
		local pathGap = closest(gateBoxes, { pathBand })
		flag(
			"hub_world_gate_clear_of_carpet",
			pathGap >= H1.GatePathMin and pathGap < math.huge,
			value(pathGap),
			H1.GatePathMin
		)

		-- Boss gate A and its guide
		local boss = area:FindFirstChild("BossGate")
		flag("boss_gate_model", boss ~= nil, boss and 1 or "no SpawnArea.BossGate", 1)
		local bossPrompt = find(boss, "ProximityPrompt", "OpenBosses")
		flag(
			"boss_gate_prompt",
			bossPrompt ~= nil and bossPrompt.KeyboardKeyCode == Enum.KeyCode.E,
			bossPrompt and 1 or "missing",
			1
		)
		local root = boss and boss.PrimaryPart
		local bossAt = root and flat(root.CFrame.Position)
		local bossLook = root and flat(root.CFrame.LookVector) or Vector2.zero
		local far = bossAt and (bossAt - LAYOUT.BossTerrace).Magnitude or -1
		flag("boss_gate_on_terrace", bossAt ~= nil and far <= LAYOUT.TerraceReach, far, LAYOUT.TerraceReach)
		-- remodel draft 4 (design doc 4.43 item 13, contract "Positions"): the gate at B1 within 1 stud (the terrace's centre)
		local b1Tol = Draft.Pieces.BossTerrace.DistTol or Draft.PosTol
		flag("boss_gate_at_b1", bossAt ~= nil and far <= b1Tol, far, b1Tol)
		local toSpawn = bossAt and bossLook:Dot((HUB - bossAt).Unit) or -1
		flag("boss_gate_faces_spawn", toSpawn >= 0.98, toSpawn, 0.98)
		for _, key in { "BossGateClosed", "BossGateOpen" } do
			local asset = pieceRows[key]
			flag(
				"boss_gate_mesh_" .. key,
				asset ~= nil and asset.Asset ~= 0,
				asset and asset.Asset or "no row",
				"an id"
			)
			-- every corner of its parts' boxes, stood at the gate's spot, is over the floor (an asset's front is its +Z)
			local margin = nil
			for _, p in bossAt and asset and asset.Parts or {} do
				for _, sx in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local lx, lz = p.Center.X + sx * p.Size.X / 2, p.Center.Z + sz * p.Size.Z / 2
						local at = bossAt + bossLook * lz + Vector2.new(bossLook.Y, -bossLook.X) * lx
						local gap = edgeGap(at)
						margin = math.min(margin or gap, gap)
					end
				end
			end
			local wide = margin ~= nil and margin >= LAYOUT.FloorMargin
			flag("boss_gate_mesh_" .. key .. "_on_plaza", wide, margin or "missing", LAYOUT.FloorMargin)
		end
		-- The guide is its own model (Server/BossGuide): in the world only while both switches are on (BossGuideTests has
		-- all four states). Its checks read what Start puts there; a live server's own guide is judged as switched.
		local Guide = H.module(script.Parent.Parent, "BossGuide")
		local guide
		if live then
			local want = gateWas == true and guideWas == true
			guide = workspace:FindFirstChild("BossGuide")
			flag("boss_guide_live_as_switched", (guide ~= nil) == want, guide and 1 or 0, want and 1 or 0)
			guide = guide or Guide and Guide.Build(CFrame.new())
		elseif Guide then
			GuideSwitch.LIVE = false
			Guide.Start(CFrame.new())
			flag("boss_guide_absent_while_off", workspace:FindFirstChild("BossGuide") == nil)
			GuideSwitch.LIVE = true
			Guide.Start(CFrame.new())
			guide = workspace:FindFirstChild("BossGuide")
			flag("boss_guide_present_while_on", guide ~= nil)
			if guide then
				guide.Parent = nil
			end
		end
		local talk = find(guide, "ProximityPrompt", "TalkBossGuide")
		flag("boss_guide_prompt", talk ~= nil and talk.KeyboardKeyCode == Enum.KeyCode.E, talk and 1 or "missing", 1)
		local guideRig = guide and guide:FindFirstChild("Rig")
		local guideId = guideRig and guideRig:GetAttribute("CharacterId")
		flag("boss_guide_is_jk_strongest", guideId == "jk_strongest", text(guideId), "jk_strongest")
		local apart = bossPrompt
				and talk
				and (bossPrompt.Parent.CFrame.Position - talk.Parent.CFrame.Position).Magnitude
			or -1
		flag("boss_gate_prompts_apart", apart >= LAYOUT.GuideApart, apart, LAYOUT.GuideApart)
		local reach = bossPrompt and talk and bossPrompt.MaxActivationDistance + talk.MaxActivationDistance or math.huge
		flag("boss_gate_prompts_never_both", apart > reach, apart, reach == math.huge and "missing" or reach)
		-- The shared layout (Shared/BossGateConfig): the gate stands by it, and its two prompts' reaches never meet
		local GateConfig = H.module(Shared, "BossGateConfig")
		flag("boss_gate_config", GateConfig ~= nil)
		if GateConfig then
			local a, b = GateConfig.At(GateConfig.PROMPT_OFFSET), GateConfig.At(GateConfig.GUIDE_OFFSET)
			local gap, both = (a - b).Magnitude, GateConfig.PROMPT_DISTANCE + GateConfig.GUIDE_PROMPT_DISTANCE
			flag("boss_gate_config_reaches_apart", gap > both, gap, both)
			local at = bossPrompt and flat(bossPrompt.Parent.CFrame.Position) - HUB
			local off = at and (at - a).Magnitude or -1
			flag("boss_gate_prompt_by_config", at ~= nil and off <= TOL, off, TOL)
			local placed = bossAt and (bossAt - HUB - GateConfig.POS).Magnitude or -1
			flag("boss_gate_by_config", bossAt ~= nil and placed <= TOL, placed, TOL)
			-- a stand-in inside the mesh's box, on the floor with the same margin
			local least = math.huge
			for _, d in boss and boss:GetDescendants() or {} do
				if d:IsA("BasePart") then
					for _, sx in { -1, 1 } do
						for _, sz in { -1, 1 } do
							local w = d.CFrame * Vector3.new(sx * d.Size.X / 2, 0, sz * d.Size.Z / 2)
							least = math.min(least, edgeGap(Vector2.new(w.X, w.Z)))
						end
					end
				end
			end
			flag("boss_gate_stand_in_on_plaza", least >= LAYOUT.FloorMargin and least < math.huge, least, 1)
			-- the look is open with an active event for every rebirth (owner 2026-12-02, "boss gate open for everyone"); the
			-- prompt answers rebirth 2 (Sakura Dojo Hub item 8: below it a locked message, HubTests.hub_boss_gate_eligibility)
			local need = require(Shared.SidekickConfig).HudFromRebirth
			local gateNeed = Draft.Rebirth.BossGate
			flag(
				"boss_gate_closed_without_event",
				not GateConfig.IsOpen(false, need) and not GateConfig.IsOpen(nil, need)
			)
			flag(
				"boss_gate_open_any_rebirth",
				GateConfig.IsOpen(true, 0) and GateConfig.IsOpen(true, need - 1) and GateConfig.IsOpen(true)
			)
			flag("boss_gate_open_in_event", GateConfig.IsOpen(true, need))
			local built = { Closed = 0, Open = 0 }
			for _, d in boss and boss:GetDescendants() or {} do
				built.Closed += CollectionService:HasTag(d, GateConfig.CLOSED_TAG) and (d.Transparency or 0) == 0 and 1 or 0
				built.Open += CollectionService:HasTag(d, GateConfig.OPEN_TAG) and d.Transparency == 1 and 1 or 0
			end
			flag("boss_gate_built_closed", built.Closed > 0 and built.Open > 0)

			-- The client's part (Client/BossGateView, Client/BossEventUi) through the functions it runs.
			local Look = H.module(Shared, "BossGateLook")
			flag("boss_gate_look_module", Look ~= nil)
			if Look and not live then -- never repaints a live server's gate
				boss.Parent = workspace
				for _, state in { { "open", true }, { "closed", false } } do
					Look.Apply(state[2])
					local wrong, shadows = 0, 0
					for tag, shown in { [GateConfig.CLOSED_TAG] = not state[2], [GateConfig.OPEN_TAG] = state[2] } do
						for _, part in CollectionService:GetTagged(tag) do
							wrong += part.Transparency == (shown and 0 or 1) and 0 or 1
							local shadow = shown and tag == GateConfig.CLOSED_TAG
							shadows += part.CastShadow == shadow and 0 or 1
						end
					end
					flag("boss_gate_look_" .. state[1], wrong == 0, wrong, 0)
					flag("boss_gate_look_shadows_" .. state[1], shadows == 0, shadows, 0)
				end
			end
			flag("boss_gate_prompt_rule", type(GateConfig.PromptOpens) == "function")
			if GateConfig.PromptOpens and not live then
				local function press(p, button, panel, active, rebirth)
					return GateConfig.PromptOpens(p, button, panel, active, rebirth)
				end
				local outside = Instance.new("ProximityPrompt")
				outside.Name = GateConfig.PROMPT
				flag("boss_gate_press_open", press(bossPrompt, true, false, true, gateNeed) == true)
				-- with no event, rebirth 2+ still opens the popup (owner 2026-11-30, WRS 4.5 "Build answers"; was: a closed gate does
				-- nothing); below rebirth 2 never
				flag("boss_gate_press_no_event_opens", press(bossPrompt, true, false, false, gateNeed) == true)
				flag("boss_gate_press_no_state_opens", press(bossPrompt, true, false, nil, gateNeed) == true)
				flag(
					"boss_gate_press_no_event_below_rebirth_2_nothing",
					press(bossPrompt, true, false, false, gateNeed - 1) == false
				)
				flag(
					"boss_gate_press_below_rebirth_2_nothing",
					press(bossPrompt, true, false, true, gateNeed - 1) == false
				)
				-- at rebirth 2, so each still tests its own condition (no button, a panel open, another prompt, not in the world,
				-- the switch off)
				flag("boss_gate_press_no_button_nothing", press(bossPrompt, false, false, true, gateNeed) == false)
				flag("boss_gate_press_panel_open_nothing", press(bossPrompt, true, true, true, gateNeed) == false)
				flag("boss_gate_press_other_prompt_nothing", press(talk, true, false, true, gateNeed) == false)
				flag("boss_gate_press_not_in_world_nothing", press(outside, true, false, true, gateNeed) == false)
				GateConfig.LIVE = false
				flag("boss_gate_press_off_nothing", press(bossPrompt, true, false, true, gateNeed) == false)
				GateConfig.LIVE = true
			end
			if not live and boss then
				boss.Parent = area
			end
		end
		-- The server's state follows the attribute the Bosses panel reads
		local Gate = H.module(script.Parent.Parent, "BossGate")
		flag("boss_gate_service", Gate ~= nil)
		if Gate and GateConfig and not workspace:FindFirstChild("SpawnArea") then -- never moves a live event's state
			local before = ReplicatedStorage:GetAttribute("BossEventPhase")
			ReplicatedStorage:SetAttribute("BossEventPhase", nil)
			Gate.Start()
			local key = GateConfig.OPEN_ATTRIBUTE
			flag("boss_gate_state_closed", ReplicatedStorage:GetAttribute(key) == false)
			for _, phase in { "Prep", "Fight" } do
				ReplicatedStorage:SetAttribute("BossEventPhase", phase)
				flag("boss_gate_state_open_" .. phase, ReplicatedStorage:GetAttribute(key) == true)
			end
			ReplicatedStorage:SetAttribute("BossEventPhase", nil)
			flag("boss_gate_state_closes", ReplicatedStorage:GetAttribute(key) == false)
			ReplicatedStorage:SetAttribute("BossEventPhase", before)
		end

		-- World gate B. The gate that ships (the table's own ids) and the one with ids filled in hold the same rules; draft B's
		-- geometry is judged on the second, under the first's names.
		local function gate(open)
			WorldConfig.GATE_OPEN = open
			local shipped = SpawnArea.WorldGate(CFrame.new())
			local piece = uploaded(function()
				return SpawnArea.WorldGate(CFrame.new())
			end)
			WorldConfig.GATE_OPEN = oldOpen
			return { { "", shipped }, { "piece_", piece } }
		end
		for _, state in { { "locked", false }, { "open", true } } do
			local locked = world == 1 and not state[2] -- World 2's gate leads back and is always open
			for _, build in gate(state[2]) do
				local m = build[2]
				local portal = m:FindFirstChild("Portal")
				local key = "gate_" .. build[1] .. state[1]
				flag(key .. "_portal", portal ~= nil)
				if not portal then
					continue
				end
				local at = flat(portal.CFrame.Position)
				flag(key .. "_place", (at - GATE.At).Magnitude <= TOL, (at - GATE.At).Magnitude, TOL)
				local target = world == 1 and 2 or 1
				flag(
					key .. "_destination",
					portal:GetAttribute("TargetWorld") == target,
					portal:GetAttribute("TargetWorld"),
					target
				)
				flag(
					key .. "_lock_rule",
					portal:GetAttribute("Locked") == locked,
					text(portal:GetAttribute("Locked")),
					text(locked)
				)
				flag(key .. "_touch", (portal.CanTouch == true) == not locked)
				local barrier = m:FindFirstChild("Barrier")
				flag(key .. "_barrier", (barrier ~= nil and barrier.CanCollide ~= false) == locked)
				-- the box of the touch part in the gate's own frame: x across the doorway, z through it
				-- the gate's own frame, turned by the draft's Turn (0 since remodel draft 4; 30 left in draft 3)
				local gd = Draft.Turned((HUB - GATE.At).Unit, Draft.Pieces.WorldPortal.Turn)
				local gp = Vector3.new(GATE.At.X, FLOOR, GATE.At.Y)
				local frame = CFrame.lookAt(gp, gp + Vector3.new(gd.X, 0, gd.Y))
				local rel, s = frame:ToObjectSpace(portal.CFrame), portal.Size
				local x = math.abs(rel.RightVector.X) * s.X
					+ math.abs(rel.UpVector.X) * s.Y
					+ math.abs(rel.LookVector.X) * s.Z
				local y = math.abs(rel.RightVector.Y) * s.X
					+ math.abs(rel.UpVector.Y) * s.Y
					+ math.abs(rel.LookVector.Y) * s.Z
				-- over the portal's terrace top (+6, WRS 4.5 table, design doc 4.43 item 9 L6), not the floor: the sill and the
				-- head are the doorway's own, and the gate stands on its terrace
				local lift = Draft.TerraceTop.WorldPortalTerrace
				local bottom, top = rel.Position.Y - y / 2 - lift, rel.Position.Y + y / 2 - lift
				flag(key .. "_touch_fills_doorway", x >= GATE.DoorMinWidth, x, GATE.DoorMinWidth)
				local named = "gate_" .. state[1]
				if build[1] == "piece_" then
					flag(
						named .. "_touch_not_a_disc",
						portal.Shape ~= Enum.PartType.Cylinder,
						text(portal.Shape),
						"no Cylinder"
					)
					flag(
						named .. "_touch_fits_doorway",
						x <= GATE.DoorWidth + TOL and top <= GATE.DoorTop + TOL,
						x,
						GATE.DoorWidth
					)
					flag(
						named .. "_touch_at_runner_height",
						bottom <= GATE.SillMax and top >= GATE.ChestMin,
						bottom,
						GATE.SillMax
					)
				end
				local label = find(m, "BillboardGui", "Label")
				-- WORLD_REDESIGN_SPEC 4.4 "Gate label" (replaces 4.2's label over the roof, 2026-11-30): the roof never hides the
				-- label because its anchor (an Attachment's or the part's spot plus StudsOffsetWorldSpace) stands on the spawn
				-- side of the gatehouse's front face, and it reads over the doorway: its top (anchor + half its Scale height in
				-- studs) over GATE.DoorTop. The front face: the farther toward the spawn of the built gate's box and MeshMax's
				-- half depth, in the gate frame above (-Z toward the spawn).
				if build[1] == "piece_" then
					local anchor = nil
					local ad = label and (label.Adornee or label.Parent)
					if ad and ad:IsA("Attachment") and ad.Parent and ad.Parent:IsA("BasePart") then
						anchor = (ad.Parent.CFrame * ad.CFrame).Position
					elseif ad and ad:IsA("BasePart") then
						anchor = ad.CFrame.Position
					end
					anchor = anchor and anchor + (label.StudsOffsetWorldSpace or Vector3.zero)
					local frontFace = GATE.MeshMax.Z / 2
					for _, d in m:GetDescendants() do
						if d:IsA("BasePart") then
							local pr = frame:ToObjectSpace(d.CFrame)
							local zx = math.abs(pr.RightVector.Z) * d.Size.X
								+ math.abs(pr.UpVector.Z) * d.Size.Y
								+ math.abs(pr.LookVector.Z) * d.Size.Z
							frontFace = math.max(frontFace, -pr.Position.Z + zx / 2)
						end
					end
					local ahead = anchor and -frame:PointToObjectSpace(anchor).Z or -math.huge
					local labelTop = anchor and anchor.Y - FLOOR + label.Size.Y.Scale / 2 or -math.huge
					local okFront = ahead > frontFace and labelTop > GATE.DoorTop
					flag(
						named .. "_label_in_front_of_roof",
						okFront,
						anchor and ("%.2f toward the spawn, top %.2f"):format(ahead, labelTop) or "no label anchor",
						("> front %.2f, top > %.1f"):format(frontFace, GATE.DoorTop)
					)
				end
				local state2 = find(label, "TextLabel", "State")
				local want = locked and "COMING SOON" or "ENTER"
				flag(key .. "_label_text", state2 ~= nil and state2.Text == want, text(state2 and state2.Text), want)
			end
		end
		for _, key in { "WorldGateLocked", "WorldGateOpen" } do
			local asset = pieceRows[key]
			flag("gate_mesh_" .. key, asset ~= nil and asset.Asset ~= 0, asset and asset.Asset or "no row", "an id")
			local size, low = bounds(asset)
			local m = GATE.MeshMax
			flag(
				"gate_mesh_" .. key .. "_footprint",
				size ~= nil and size.X <= m.X + TOL and size.Z <= m.Z + TOL and size.Y <= m.Y + TOL,
				text(size),
				tostring(m)
			)
			flag("gate_mesh_" .. key .. "_on_floor", size ~= nil and math.abs(low) <= TOL, size and low or "missing", 0)
		end

		-- Summon altar per world
		local altar = area:FindFirstChild("SidekickAltar")
		local look = uploaded(function()
			return SpawnArea.Build(CFrame.new()).SidekickAltar:GetAttribute("Look")
		end)
		local wantLook = world == 1 and "GreatLotus" or "TwinRoof"
		flag("altar_look_of_this_world", look == wantLook, text(look), wantLook)
		-- the open look only (Sakura Dojo Hub item 5: the locked look is scrapped); the open mesh keeps its row
		for _, state in { "Unlocked" } do
			local key = "Altar" .. wantLook .. state
			flag(
				"altar_mesh_" .. state,
				pieceRows[key] ~= nil and pieceRows[key].Asset ~= 0,
				pieceRows[key] and pieceRows[key].Asset or "no row",
				"an id"
			)
		end
		local spot = find(altar, "Attachment", "ModelSpot")
		flag("altar_model_spot", spot ~= nil)
		if spot then
			-- the court's centre behind the spawn (item 5, draft 2); was (175.158, -18.445)
			local off = (flat(spot.WorldCFrame.Position) - drafted("AltarCourt")).Magnitude
			flag("altar_model_spot_centred", off <= 1, off, 1) -- draft A's spot is 0.8 ahead of the centre
		end

		-- Merchants (on: owner 2026-11-25), stood as PlazaDressing does once the stalls are in
		local Rigs = H.module(script.Parent.Parent, "PlazaMerchantRigs")
		flag("merchants_switch_on", Pieces.MERCHANTS_LIVE == true)
		if Rigs then
			uploaded(function()
				Rigs.Stand(area)
			end)
		end
		local source = Shared:FindFirstChild("PlazaMerchants")
		local cast = source and require(source) or nil
		flag("merchant_cast_module", cast ~= nil, cast and 1 or "no Shared/PlazaMerchants", 1)
		local rows = 0
		for _ in cast or {} do
			rows += 1
		end
		-- seven since the Sakura Dojo Hub added the Items, Quests and Team keepers (owner 2026-11-30, S1); was four (hub layout H1)
		flag("merchant_cast_is_seven", rows == 7, rows, 7)
		for stall, want in CAST do
			local id, name = want[1], want[2]
			local row = cast and cast[stall]
			flag("merchant_" .. stall .. "_id", row ~= nil and row.Id == id, text(row and row.Id), id)
			local spec = Catalog.Get(id)
			flag(
				"merchant_" .. stall .. "_tweaked_name",
				spec ~= nil and spec.Name == name,
				text(spec and spec.Name),
				name
			)
			local model = area:FindFirstChild(stall)
			local at = find(model, "Attachment", "MerchantSpot")
			flag(
				"merchant_" .. stall .. "_stands_there",
				at ~= nil and at:GetAttribute("CharacterId") == id,
				at and text(at:GetAttribute("CharacterId")) or "no MerchantSpot",
				id
			)
			-- whatever stands at the stall as the merchant is scenery: nothing moves, collides or answers a touch or query
			local moving = 0
			local rig = find(model, "Model", "Merchant")
			for _, d in rig and rig:GetDescendants() or {} do
				local still = not d:IsA("BasePart")
					or (d.Anchored and not d.CanCollide and not d.CanTouch and not d.CanQuery)
				if not still or d:IsA("Script") or d:IsA("Animator") or d:IsA("ProximityPrompt") then
					moving += 1
				end
			end
			flag("merchant_" .. stall .. "_static", at ~= nil and moving == 0, at and moving or "no MerchantSpot", 0)
		end
		local npc = area:FindFirstChild("CheckpointNpc")
		-- the Sensei merchant replaced SpawnArea's dummy (a guard since the switch is on, owner 2026-11-25). Offline SpawnArea
		-- builds no dummy rig, so offline this only sees the merchant standing; on a server it also sees the dummy gone.
		local dummy = npc ~= nil and npc:FindFirstChild("Rig") ~= nil
		flag(
			"merchant_sensei_replaces_the_dummy",
			npc ~= nil
				and not dummy
				and find(npc, "Attachment", "MerchantSpot") ~= nil
				and npc:FindFirstChild("Merchant") ~= nil,
			dummy and "the dummy still stands" or 1,
			"no dummy"
		)
	end, debug.traceback)
	WorldConfig.GATE_OPEN = oldOpen
	if Switch and GuideSwitch then
		Switch.LIVE, GuideSwitch.LIVE = gateWas, guideWas
	end
	record(scenario .. "_completed", ok, ok and 1 or tostring(err))
	if not pending then -- a pending name that no check carries would hide nothing and count for nothing
		local lost = {}
		for key in PENDING do
			if not seen[key] then
				table.insert(lost, key)
			end
		end
		record("pending_names_are_checks", #lost == 0, #lost == 0 and 1 or table.concat(lost, " "), 1)
	end
	return r
end

function Tests.plaza_build()
	return run("plaza_build", false)
end

function Tests.plaza_build_pending()
	return run("plaza_build_pending", true)
end

return Tests
