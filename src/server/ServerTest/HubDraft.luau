--!nonstrict
-- The Sakura Dojo Hub's approved numbers, test side (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" items 1-11;
-- docs/WORLD_REDESIGN_SPEC.md 4.5). Copied from assets/hub_draft/report.md "Positions (draft 2)", "Plateau" and "Ridge
-- heights reached" (report_w1.json / report_w2.json, the same plateau in both worlds). Every size and position here is
-- **proposed** in the spec: the build's numbers live in Shared/HubLayout (docs/HUB_BUILD_CONTRACT.md) and the tests hold
-- that module to these within each check's tolerance. Change a number here only with the spec.
-- Frame (WRS 4.5): world (x, z) with the spawn at (0, 0) (= SpawnArea hub-local minus SpawnArea.CENTRE); facing Race Start
-- (-0.7328, 0.6805); the player's right (-0.6805, -0.7328); an angle is degrees from straight ahead, + to the right.
local D = {}

D.Facing = Vector2.new(-0.7328, 0.6805)
D.Right = Vector2.new(-0.6805, -0.7328)
D.FloorTop = 1 -- "Floor top y 1" (WRS 4.5 Ground; SpawnArea.TOP_Y)
D.SpawnTop = 3.4 -- the spawn terrace, unchanged
D.PosTol = 2.5 -- studs: plaza_build / spawn_area's spot tolerance (a footprint centre that is not the build origin)

-- report.md "Positions (draft 2)": world (x, z), angle, distance, footprint (w x d) and the SpawnArea child the build names
-- (contract, docs/HUB_BUILD_CONTRACT.md). Side: the player's side at the spawn facing Race Start.
D.Pieces = {
	RaceGate = { At = Vector2.new(-73.3, 68.0), Angle = 0, Dist = 100, Size = Vector2.new(46, 12), Model = "StartGate" },
	StartPad = { At = Vector2.new(-84.0, 78.0), Angle = 0, Dist = 115, Size = Vector2.new(16, 16), Model = "StartPad" },
	Carpet = { At = Vector2.new(-44.3, 41.2), Angle = 0, Dist = 60, Size = Vector2.new(14, 67), Model = "Carpet" },
	-- World Portal option A (owner 2026-12-01, WRS 4.5 "World Portal spot, option A"; report_w1.json isl_l / isl_r): +-30 / 38, r 9
	IslandLeft = { At = Vector2.new(-11.3, 36.4), Angle = -30, Dist = 38, Radius = 9, Model = "BlossomIslandL" },
	IslandRight = { At = Vector2.new(-37.1, 8.5), Angle = 30, Dist = 38, Radius = 9, Model = "BlossomIslandR" },
	Sensei = { At = Vector2.new(-85.7, 40.0), Angle = 18, Dist = 95, Radius = 4, Model = "CheckpointNpc" },
	BestRoll = { At = Vector2.new(-42.0, 84.1), Angle = -21, Dist = 94, Radius = 9, Model = "BestRoll" },
	-- Remodel draft 4 (owner 2026-12-02, "B1, L1, keep in view, approved"; design doc 4.43 item 13; WRS 4.5 "Remodel draft 4";
	-- docs/HUB_BUILD_CONTRACT.md "Remodel draft 4"; assets/hub_draft4/report.md "Positions"): the moved pieces within 1 stud
	-- (DistTol), each facing the spawn (yaw 0, Turn 0; its front within 5 degrees, D.Draft4.FaceDeg).
	-- Boss Gate B1: the back-left corner past the Shop, in line with the left row, -134.1 / 136.5. Was -40 / 112 (-13.9, 111.1),
	-- the World Portal's spot now.
	BossTerrace = {
		At = Vector2.new(136.3, 7.17),
		Angle = -134.1,
		Dist = 136.5,
		DistTol = 1,
		Size = Vector2.new(40, 30),
		Model = "BossTerrace",
	},
	-- the World Portal on the Boss terrace's draft-3 spot, -40 / 112, the terrace 38 x 30, top +6 as before, facing the spawn up
	-- its road; whole in the join view. Was draft 3's -67 / 128 (43.5, 120.4) turned -30, out of the join view; before that
	-- option A's +26 / 72 (-68.9, 20.9).
	WorldPortalTerrace = {
		At = Vector2.new(-13.88, 111.14),
		Angle = -40,
		Dist = 112,
		DistTol = 1,
		Turn = 0,
		Size = Vector2.new(38, 30),
		TopMax = 6, -- over the floor (L6: "no taller than the right-side bank", WRS "top at most +6")
		Model = "PortalTerrace",
	},
	-- the approved World Portal on the terrace's centre, facing the spawn. plaza_build's GATE.At and spawn_area's WorldGate row
	-- read this. Was (43.5, 120.4) turned -30 (draft 3), before that (-68.9, 20.9), before that (-84.97, 13.28).
	WorldPortal = {
		At = Vector2.new(-13.88, 111.14),
		Angle = -40,
		Dist = 112,
		DistTol = 1,
		Turn = 0,
		Model = "WorldGate",
	},
	-- Leaderboards L1: behind the spawn, right of the Summon altar court, between the gate ring and the Items stall, across the
	-- Items - court gate 270 path, facing the spawn. Was -68 / 77 (27.4, 71.9) (draft 3), now lawn. Four boards since
	-- 2026-12-09 (design doc 4.52, owner "A: move ~9 studs (Recommended)"; docs/ASCENSION_SPEC.md section 8): the row's real
	-- plinth, 68 x 8, moved about 9 studs from L1's (7.64, -129.91) (+136.2 / 130.1, 47 x 8), where it misses the lane and the
	-- court ring's clearances.
	Leaderboards = {
		At = Vector2.new(0.30, -124.33),
		Angle = 133.0,
		Dist = 124.3,
		DistTol = 1,
		Size = Vector2.new(68, 8),
		Model = "Leaderboards",
	},
	Pedestals = {
		At = Vector2.new(-53.3, -38.9),
		Angle = 79,
		Dist = 66,
		Size = Vector2.new(29, 11),
		Model = "GamepassPedestals",
	},
	Index = { At = Vector2.new(54.3, 84.0), Angle = -80, Dist = 100, Size = Vector2.new(26, 16), Model = "IndexBoard" },
	Market = {
		At = Vector2.new(110.2, 89.6),
		Angle = -98,
		Dist = 142,
		Size = Vector2.new(26, 16),
		Model = "Marketplace",
	},
	Shop = { At = Vector2.new(133.3, 48.8), Angle = -117, Dist = 142, Size = Vector2.new(25, 16), Model = "ShopStall" },
	Quests = {
		At = Vector2.new(-46.9, -64.8),
		Angle = 97,
		Dist = 80,
		Size = Vector2.new(22, 10),
		Model = "QuestsBoard",
	},
	Team = { At = Vector2.new(-25.7, -90.4), Angle = 117, Dist = 94, Size = Vector2.new(26, 16), Model = "TeamAltar" },
	Items = { At = Vector2.new(4.1, -111.9), Angle = 135, Dist = 112, Size = Vector2.new(26, 16), Model = "ItemsStall" },
	AltarCourt = { At = Vector2.new(93.8, -87.1), Angle = 180, Dist = 128, Radius = 56, Model = "AltarCourt" },
}
-- design doc 4.43 item 1: left, front to back; right, front to back (report.md order by angle). Remodel draft 4 (item 13): the
-- Leaderboards moved behind-right past the Items stall (+136.2) and the Boss Gate to the back-left past the Shop (-134.1), in
-- line with the left row. Was left: Leaderboards, Index, Market, Shop; right: Pedestals, Quests, Team, Items. Since 2026-12-09
-- (design doc 4.52, owner "A: move ~9 studs (Recommended)") the four-board row stands behind the Items stall seen from the
-- spawn (+133.0 / 124.3 against Items' +135 / 112), so it closes the right row from behind, not past it by angle:
-- BehindItems (hub_layout hub_order_right_boards_behind_items: on the right, further than Items, within AngleGap of it).
D.LeftRow = { "Index", "Market", "Shop", "BossTerrace" }
D.RightRow = { "Pedestals", "Quests", "Team", "Items" }
D.BehindItems = { Key = "Leaderboards", AngleGap = 5 }

-- report.md "Plateau" and "Ridge heights reached": the rim's distance from the spawn every 15 degrees (+ right). Ahead 134,
-- behind 212.8, left 212.8, right 124; x >= -92 on the right and ahead-right.
D.Rim = {
	[-180] = 213,
	[-165] = 186,
	[-150] = 168,
	[-135] = 163,
	[-120] = 170,
	[-105] = 190,
	[-90] = 213,
	[-75] = 180,
	[-60] = 164,
	[-45] = 169,
	[-30] = 158,
	[-15] = 148,
	[0] = 134,
	[15] = 106,
	[30] = 96,
	[45] = 94,
	[60] = 98,
	[75] = 111,
	[90] = 124,
	[105] = 126,
	[120] = 146,
	[135] = 152,
	[150] = 159,
	[165] = 180,
}
D.RimTol = 4 -- studs (the report rounds to 1; the floor mesh follows a smooth outline)
D.RimMinX = -92 -- "x >= -92 on the right and ahead-right"
-- "The rim runs out until it is BAND studs from a road (...), capped at (...)": angle -> studs
D.RoadBand = {
	[-180] = 22,
	[-150] = 24,
	[-120] = 26,
	[-90] = 28,
	[-60] = 30,
	[-35] = 30,
	[-14] = 10,
	[0] = 2,
	[100] = 2,
	[116] = 10,
	[135] = 26,
	[160] = 26,
}
D.RimCap = {
	[-180] = 260,
	[-135] = 260,
	[-90] = 260,
	[-60] = 220,
	[-40] = 165,
	[-20] = 150,
	[0] = 134,
	[20] = 128,
	[60] = 124,
	[100] = 124,
	[135] = 160,
	[160] = 240,
}
-- WRS 4.5 "Mountain ring": the bank (from +15 to +75, and the right-behind corner by the floor's south edge) is no taller than 6
-- over the floor; the ridge elsewhere about 8 to 12, up to 17 (as drafted, L1)
D.Bank = { From = 15, To = 75, MaxOver = 6 }
D.RidgeMaxOver = 17
D.RidgeMin = 6 -- the lowest drafted ridge outside the bank and the Race Start gap is 6.9 (+105); test reading, proposed

-- WRS 4.5 "Mountain ring and outside terrain" (proposed rule): from any road no visible terrain face steeper than 35 degrees
-- over a rise of more than 20 studs, apart from rock outcrops under 12 studs tall; no part wall faces a road; nothing of the
-- hub or its terrain within 2 studs of any road (the pad's link to Track 1 exempt)
D.Slope = { MaxDeg = 35, Rise = 20, OutcropMax = 12 }
D.RoadClearance = 2

-- WRS 4.5 "Summon altar court" and assets/hub_pieces/altar/README.md "Sizes": the paved floor 98 across (r 49), 4 below the
-- plaza, the coping 104 across (A1 "about 104"), stairs from the plateau about 50 wide (report "stairs 36 -> 50 wide"; the
-- altar README's render had 36; WRS 4.5 table "wide stairs (about 50)", the altar model widened to match; all proposed;
-- floor 98, rim 104)
D.Court = { Floor = 98, Rim = 104, Sunken = 4, Stairs = 50, StairsTol = 2, Tol = 3, StepMax = 1 }
-- assets/hub_pieces/boards/README.md (B3): each board 15.6 wide at the eaves x 20.8 tall; the panel 10 x 12.5
D.Board = { Width = 15.6, Height = 20.8, Tol = 1, Rows = 10 }
-- The four boards' centres along the row, seen from the spawn (+ right), in LeaderboardConfig order (design doc 4.52,
-- docs/ASCENSION_SPEC.md section 8: Spacing 16, the row centred); CentreTol studs
D.Board.Centres = { -24, -8, 8, 24 }
D.Board.CentreTol = 0.1
-- WRS 4.5 table: 3 octagons, 7 across, 4 apart; aura rings purple, orange, blue; pedestal 1 the left (purple) one seen from the
-- front (B2)
D.Pedestal = { Count = 3, Across = 7, Gap = 4, Auras = { "Purple", "Orange", "Blue" }, FaceMin = 0.98 }
-- WRS 4.5 "Runner lane": inside the railing, inset about 6 (10 on the bank), round the whole outer rim
-- Tol: studs a lane strip (server) or a lapping runner (client) may stand off HubLayout.LanePath() or its inset; 1 for both
-- (lead 2026-12-01). The inset at the bank's edges ramps smoothly from 6 to 10 (lead's choice, WRS 4.5 (proposed)): the
-- expectation is Shared/HubLayout.LaneInsetAt(deg) (with Lane.BankRamp), never a step. TerraceGap: the lane keeps this far off
-- the World Portal terrace's footprint (plus the strip's half width). At draft 4's spot (the Boss terrace's old one) the terrace
-- stands about 23 inside the lane (draft 3's: 7.9), so no detour is drawn (WRS 4.5 "Runner lane", 2026-12-02, proposed): the
-- lane is the rim less the inset everywhere. The moved pieces keep D.Draft4.Clear.Lane off the strip (B1 about 4.9).
-- DetourReach is kept for reference only (the old ahead-right spot's detour, retired 2026-12-02).
D.Lane = { Inset = 6, BankInset = 10, Tol = 1, TerraceGap = 2, DetourReach = 20 }
-- terrace tops over the floor (WRS 4.5 table and design doc 4.43 item 9, L6: the World Portal terrace "top at most +6"; the
-- Boss Gate terrace +8 as drafted): a gate's touch part is measured from its terrace's top, not the floor
D.TerraceTop = { BossTerrace = 8, WorldPortalTerrace = 6 }
-- design doc 4.43 items 5 and 8: rebirth 2 or more
D.Rebirth = { Altar = 2, BossGate = 2 }
-- WRS 4.5 "Boss Gate" wording (**proposed**): "Rebirth 2 needed"
D.GateDenied = "Rebirth 2 needed"
-- WRS 4.5 "Stalls" (S1) and design doc 4.43 item 6: the hub prompts (action text, what opens), keepers
D.Prompts = {
	-- object text and reach as the Shop stall's ("SHOP", 10): lead's choice, WRS 4.5 (proposed)
	OpenItems = {
		Model = "ItemsStall",
		Action = "Items",
		Object = "ITEMS",
		Distance = 10,
		Open = "Market",
		Tab = "Potions",
		Keeper = "leaf_medic",
	},
	OpenQuests = {
		Model = "QuestsBoard",
		Action = "Quests",
		Object = "QUESTS",
		Distance = 10,
		Open = "Quests",
		Keeper = "fr_hero",
	},
	OpenTeam = { Model = "TeamAltar", Action = "Team", Open = "Team", Keeper = "sea_captain" },
	OpenSidekicks = { Model = "SidekickAltar", Action = "Summon", Open = "Sidekicks" },
	OpenBosses = { Model = "BossGate", Action = nil, Open = "Bosses" },
}
D.KeeperNames = { leaf_medic = "Sakara", fr_hero = "Himmal", sea_captain = "Lufy" } -- tweaked names (design doc 5)

-- Remodel draft 3 (owner 2026-12-02, design doc 4.43 item 12; WRS 4.5 "Remodel draft 3"; assets/hub_draft3/report.md
-- candidate A; tools/blender/plaza/remodel_sakura_hub.py network(); every value proposed). Shared/HubRemodel holds the data
-- (docs/HUB_BUILD_CONTRACT.md "Remodel draft 3"); SpawnArea builds it.
D.Remodel = {
	-- Remodel draft 4 (design doc 4.43 item 13, WRS 4.5 "Remodel draft 4"; assets/hub_draft4/report.md "Choices"): each gate
	-- by its own main road, one path from the spawn plaza to its stair foot: the World Portal by the Boss Gate's old road
	-- (straight up its axis), the Boss Gate by "boss road" (draft 3's behind-left garden walk widened). Both 10 wide as the
	-- approved export (the draft-3 portal roads "boss + portal trunk" / "portal road" were 12; draft 4's data has 10).
	GateRoads = {
		WorldPortal = { Path = "portal (the Boss Gate's road)", Key = "WorldPortalTerrace", Stairs = 6 },
		BossGate = { Path = "boss road", Key = "BossTerrace", Stairs = 8 },
	},
	MainWidth = 10,
	SpawnPlaza = 37, -- the plaza round the spawn terrace (radius)
	SpawnRing = 31, -- probe circle on the spawn plaza (outside the terrace's r 26)
	FrontReach = 6, -- studs: paving within this of every piece's front point
	Touch = 1, -- studs: two paving parts within this are connected
	Clear = 2, -- studs: paving and kerbs off a road wall (WRS 4.5 rule 2)
	CourtKeep = 66, -- "no mound, tree or bush within r 66 of the court centre"
	-- the pieces with a front: the draft key, how deep the stairs are in front (the terrace top at 1:1, HubLayout.Terrace) and
	-- the SpawnArea model; the court's main gate is AltarGates.Main
	Fronts = {
		BossGate = { Key = "BossTerrace", Stairs = 8 },
		WorldPortal = { Key = "WorldPortalTerrace", Stairs = 6 },
		Leaderboards = { Key = "Leaderboards" },
		Index = { Key = "Index" },
		Market = { Key = "Market" },
		Shop = { Key = "Shop" },
		Pedestals = { Key = "Pedestals" },
		Quests = { Key = "Quests" },
		Team = { Key = "Team" },
		Items = { Key = "Items" },
		RaceStart = { Key = "RaceGate" },
	},
}
-- assets/hub_pieces/altar_gates/notes.md (final 2026-12-02) and WRS 4.5 "Altar gate ring": court-local, -Y toward the spawn,
-- bearing 0 toward the spawn. The main gate at (0, -64), hub world (46.9, -43.6), main bay 39 wide x 31 tall; side torii at
-- bearings 90, 180, 270 on r 63; the wall's centreline r 63, its highest part 5.91 (the lantern piers); from the main gate the
-- wall runs straight from its wing ends (+-35.2, -64) to the ring at +-45.
D.AltarGates = {
	MainAt = Vector2.new(46.9, -43.6),
	MainDist = 64,
	MainDepth = 14, -- the main gate's platform depth: its front point is half of it toward the spawn
	FaceTol = 10, -- degrees
	Opening = 30, -- studs clear across the main bay (lead's test reading of "wide enough that the whole altar stays in view")
	ClearHeights = { 2.5, 10, 20 }, -- over the floor top: the rays through the main bay
	WallTop = 6, -- over the floor top
	Ring = { Min = 60, Max = 66 },
	StraightTo = 75, -- the straight runs from the main gate's wing ends (r about 73) to the ring at +-45
	StraightBearing = 50, -- degrees: wall parts within this of bearing 0 may be on the straight runs
	Sides = { Side090 = 90, Side180 = 180, Side270 = 270 },
	Eye = 7, -- over the floor top at the spawn (notes.md "eye height 7")
	Meshes = {
		Main = "AltarGate_Main",
		Side = "AltarGate_Side",
		Wall = "AltarGates_Wall",
		Sakura = "AltarGates_Sakura",
	},
}
-- Remodel draft 4 (owner 2026-12-02; design doc 4.43 item 13; WRS 4.5 "Remodel draft 4"; docs/HUB_BUILD_CONTRACT.md "Remodel
-- draft 4"; assets/hub_draft4/report.md and its exports, every value proposed)
D.Draft4 = {
	FaceDeg = 5, -- each moved piece's front within this of the direction to the spawn (yaw 0)
	-- the paths and plazas built, and draft 3's gone (contract "Paths")
	Built = {
		"boss road",
		"boss stair foot",
		"shop - boss",
		"boss - court gate 090",
		"portal (the Boss Gate's road)",
		"portal stair foot",
		"best roll - portal",
		"items - boards",
		"boards",
	},
	Gone = { "boss + portal trunk", "portal road", "boards - portal", "boards - index", "shop - court gate 090" },
	-- the path the Leaderboards stand across (its data Name starts with this) and the side gate it led to
	Closed = "items - court gate 270",
	Gate270 = "gate 270",
	-- clearances of the moved pieces (contract "Clearances"): roads 2, the lane 3 (its strip 1.2 wide), the court's ring wall and
	-- main gate 4, every stall 4, inside RimAt, off the spawn plaza (r 37)
	Clear = { Road = 2, Lane = 3, Court = 4, Stall = 4, SpawnPlaza = 37 },
	-- draft 3's spots, now lawn: no paving, piece or stall within Gap of them
	OldSpots = { WorldPortal = Vector2.new(43.5, 120.4), Leaderboards = Vector2.new(27.4, 71.9) },
	OldGap = 4,
	-- the koi pond stays where draft 3 put it (contract "Old spots": "the KoiPond stays where it was"), within PondTol
	KoiPond = Vector2.new(-62.39, 14.27),
	PondTol = 1,
	-- dressing (contract "Stall sightlines", "Interior trees", "Big trees", "Interior dressing")
	Sightline = {
		Pieces = {
			"Index",
			"Market",
			"Shop",
			"Pedestals",
			"Quests",
			"Team",
			"Items",
			"Leaderboards",
			"BossTerrace",
			"WorldPortalTerrace",
		},
		Grow = 4, -- the clear zone: the hull of the walk spawn, the join camera's eye and the footprint, grown by this
		Across = { -0.3, 0, 0.3 }, -- the 9 points of a front: across (times its width) x heights over its floor
		Heights = { 3, 7, 11 },
		Inset = 1, -- the points stand this far inside the front face
		SpawnEye = 7.9, -- world y: the player's eye on the spawn terrace (3.4 + root 3 + 1.5, the draft's)
		Near = 2, -- a hit within this of the target is the piece's own
	},
	InteriorTreesMax = 6, -- inside the runner lane, per world (trees of approved piece models not counted)
	InteriorTreeScale = 0.9, -- at most; a tree over it is big and stands only in the Ring group, outside the lane
	RingTreesMin = 20, -- the export has 21
	InteriorMax = 85, -- dressing copies inside the runner lane, per world (the export; draft 3 had 234)
}

-- WRS 4.5 "Remodel draft 3", "Ground and dressing": 12 planted terraces, tops 3.3 to 6.8 over the floor, steps on 11; the
-- lead's test reading: a wall face obeys the 35 / 20 rule (D.Slope) or is at most 7 high with steps; steps rise at most 1
-- WithSteps: at least this many terraces have steps (design doc 4.43 item 12 "most with steps"; the approved report: 11 of 12)
-- Remodel draft 4 (design doc 4.43 item 13, contract "Terraces"): 4 terraces per world, all 4 with steps (was 12, 11 with steps)
D.Terraces = { MaxWithSteps = 7, StepMax = 1, TopTol = 0.3, WithSteps = 4, Count = 4 }
-- WRS 4.5 "Studio budget" (lead's proposal 2026-12-02, proposed): per world, the gate ring 12,000 triangles; the new dressing
-- (trees, bushes, rocks, beds, lanterns, benches, ridge torii, outside trees, placed copies counted) at most 90,000 (raised
-- 2026-12-02 by the lead from 40,000, still proposed). Keys of Shared/HubDressing counted as "new dressing" (the draft-2
-- railing, lamp posts, banners, komainu, lily pools and crystals are the earlier budgets'):
D.Budget = {
	Dressing = 90000,
	GateRing = 12000,
	-- the lead's part budget (2026-12-02, proposed, WRS 4.5 "Studio budget"): BaseParts under SpawnArea.HubPaths,
	-- HubTerraces and KoiPond per world
	HubParts = 800,
	DressingKeys = {
		"SakuraTree",
		"SakuraBush",
		"RockSet",
		"FlowerBed",
		"StoneLantern",
		"Bench",
		"RidgeTorii",
		"Shrub",
		"Moss",
	},
}

-- (x, z) -> angle (degrees, + right) and distance from the spawn
function D.Polar(p)
	local a = math.deg(math.atan2(p:Dot(D.Right), p:Dot(D.Facing)))
	return a, p.Magnitude
end

-- the drafted rim at an angle, linear between the 15-degree samples
function D.RimAt(angle)
	local a = ((angle + 180) % 360) - 180
	local lo = math.floor(a / 15) * 15
	local hi = lo + 15
	local rlo = D.Rim[lo]
	local rhi = D.Rim[hi > 165 and -180 or hi]
	local t = (a - lo) / 15
	return rlo + (rhi - rlo) * t
end

-- a look direction (x, z) turned by deg (+ to its right; Roblox: right of (x, z) is (-z, x))
function D.Turned(look, deg)
	local r = math.rad(deg or 0)
	return look * math.cos(r) + Vector2.new(-look.Y, look.X) * math.sin(r)
end

-- the plaza point at an angle and distance
function D.At(angle, dist)
	local r = math.rad(angle)
	return (D.Facing * math.cos(r) + D.Right * math.sin(r)) * dist
end

return D
