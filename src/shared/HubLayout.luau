--!nonstrict
-- The Sakura Dojo Hub's layout (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" items 1-11; docs/WORLD_REDESIGN_SPEC.md
-- 4.5; docs/HUB_BUILD_CONTRACT.md). One table for both worlds: the server builds from it (Shared/SpawnArea) and decides the
-- prompts with it (Server/HubPrompts); the clients only display. Positions are assets/hub_draft/report.md "Positions (draft 2)"
-- (with the lead's L6 redraft of the World Portal terrace and the islands), every size and position **proposed** in the spec.
-- Frame: world (x, z) with the spawn at (0, 0) (= SpawnArea hub-local minus SpawnArea.CENTRE); FACING looks at Race Start,
-- RIGHT is the player's right there; an angle is degrees from straight ahead, + to the right.
local HubLayout = {}

HubLayout.FACING = Vector2.new(-0.7328, 0.6805)
HubLayout.RIGHT = Vector2.new(-0.6805, -0.7328)

-- World (x, z) of each piece's spot (its footprint centre; the gates stand on their terraces)
HubLayout.Positions = {
	-- the draft's (-73.3, 68.0) moved 1.2 away from the spawn and 1.5 to its right (Studio run 4, 2026-12-02): the gate's back
	-- within 1 of the pad ("the gate and pad touch by design", about 0.6) and its right post clear of the runner lane, proposed
	RaceGate = Vector2.new(-73.16, 69.92),
	StartPad = Vector2.new(-84.0, 78.0),
	Carpet = Vector2.new(-44.3, 41.2),
	IslandLeft = Vector2.new(-11.19, 36.32), -- -30 / 38 (option A, owner 2026-12-01)
	IslandRight = Vector2.new(-37.04, 8.47), -- +30 / 38
	Sensei = Vector2.new(-85.7, 40.0),
	BestRoll = Vector2.new(-42.0, 84.1),
	-- remodel draft 4, Boss Gate B1 (owner 2026-12-02, "B1, L1, keep in view, approved"; design doc 4.43 item 13, WRS 4.5
	-- "Remodel draft 4"; assets/hub_draft4/report.md): -134 / 136.5, the back-left corner past the Shop, in line with the left
	-- row, facing the spawn, its own 10-wide road. Was -40 / 112 (-13.9, 111.1), the World Portal's spot now.
	BossTerrace = Vector2.new(136.3, 7.17),
	-- -40 / 112, on the Boss terrace's draft-3 spot, facing the spawn up its road (remodel draft 4, owner 2026-12-02; design doc
	-- 4.43 item 13, WRS 4.5 "Remodel draft 4"); whole in the join view. Was draft 3's -67 / 128 (43.5, 120.4), now lawn.
	WorldPortalTerrace = Vector2.new(-13.88, 111.14),
	WorldPortal = Vector2.new(-13.88, 111.14), -- on the terrace's centre
	-- Leaderboards L1, +136 / 130: behind the spawn, right of the Summon altar court, between the gate ring and the Items stall,
	-- standing across the Items - court gate 270 path, facing the spawn (remodel draft 4, owner 2026-12-02). Was -68 / 77
	-- (27.4, 71.9), now lawn. Four boards since 2026-12-09 (design doc 4.52, owner "A: move ~9 studs (Recommended)";
	-- docs/ASCENSION_SPEC.md section 8): the 68 x 8 row moved about 9 studs from L1's (7.64, -129.91), where it missed the
	-- runner lane and court ring clearances.
	Leaderboards = Vector2.new(0.3, -124.33),
	Pedestals = Vector2.new(-53.3, -38.9),
	Index = Vector2.new(54.3, 84.0),
	Market = Vector2.new(110.2, 89.6),
	Shop = Vector2.new(133.3, 48.8),
	Quests = Vector2.new(-46.9, -64.8),
	Team = Vector2.new(-25.7, -90.4),
	Items = Vector2.new(4.1, -111.9),
	AltarCourt = Vector2.new(93.8, -87.1),
}
-- Footprints (across, deep), deep along the line to the spawn
HubLayout.Sizes = {
	RaceGate = Vector2.new(46, 12),
	StartPad = Vector2.new(16, 16),
	Carpet = Vector2.new(14, 67),
	BossTerrace = Vector2.new(40, 30),
	WorldPortalTerrace = Vector2.new(38, 30),
	Leaderboards = Vector2.new(68, 8), -- the four-board plinth with its lower step (47: the three-board row's eaves)
	Pedestals = Vector2.new(29, 11),
	Index = Vector2.new(26, 16),
	Market = Vector2.new(26, 16),
	Shop = Vector2.new(25, 16),
	Quests = Vector2.new(22, 10),
	Team = Vector2.new(26, 16),
	Items = Vector2.new(26, 16),
}
HubLayout.IslandRadius = 9
HubLayout.IslandTree = 10 -- studs tall (the right island stands in the join view's line to the World Portal)

-- The two terraces (L6 and WRS 4.5; proposed): each top over the floor (the Boss Gate's +8, the World Portal's +6) on its whole
-- footprint, a flight of Top / StepRise steps, StairWidth wide, StepRun deep each, out in front of it (toward the spawn, as
-- drafted). The gate stands on the terrace's centre.
HubLayout.Terrace = {
	Top = { BossTerrace = 8, WorldPortalTerrace = 6 },
	StairWidth = { BossTerrace = 20, WorldPortalTerrace = 14 },
	StepRise = 1,
	StepRun = 1,
}
-- The terrace `key`'s top over the floor, and its steps
function HubLayout.TerraceTop(key)
	return HubLayout.Terrace.Top[key]
end
function HubLayout.TerraceSteps(key)
	return math.round(HubLayout.Terrace.Top[key] / HubLayout.Terrace.StepRise)
end
-- Each gate's base: the top of its terrace (world y; the floor top is 1). Client/PortalMotionView stands the gates' motion there.
HubLayout.GateBase =
	{ BossGate = 1 + HubLayout.Terrace.Top.BossTerrace, WorldPortal = 1 + HubLayout.Terrace.Top.WorldPortalTerrace }
-- The Boss Gate on its terrace's centre
HubLayout.Positions.BossGate = HubLayout.Positions.BossTerrace
-- Pieces turned off facing the spawn (degrees, + right): none since remodel draft 4 (owner 2026-12-02: the World Portal, the
-- Boss Gate and the Leaderboards all face the spawn, yaw 0). Was the World Portal and its terrace 30 to the left (draft 3).
HubLayout.Yaw = {}
-- The unit (x, z) a piece's front points along: toward the spawn, turned by its Yaw
function HubLayout.Front(key)
	local to = (-HubLayout.Positions[key]).Unit
	local a = math.rad(HubLayout.Yaw[key] or 0)
	return Vector2.new(to.X * math.cos(a) - to.Y * math.sin(a), to.X * math.sin(a) + to.Y * math.cos(a))
end

-- The plateau's rim from the spawn, one value per degree from -180 to 179 (report.md "Plateau" draft 2 sampled every 15 degrees
-- and joined straight, cut back where a road of either world's chain comes within 2.3 studs (2 plus a margin; HubTests
-- roadPolys' boxes) and where the lane would cross x -92 by the Race Start gap). Baked offline (lead's build, 2026-11-30).
local RIM = {
	213.00,
	211.19,
	209.40,
	207.59,
	205.80,
	204.00,
	202.19,
	200.40,
	198.59,
	196.80,
	195.00,
	193.19,
	191.40,
	189.59,
	187.80,
	186.00,
	184.80,
	183.59,
	182.40,
	181.19,
	180.00,
	178.80,
	177.59,
	176.40,
	175.19,
	174.00,
	172.80,
	171.59,
	170.40,
	169.19,
	168.00,
	167.66,
	167.33,
	167.00,
	166.66,
	166.33,
	166.00,
	165.66,
	165.33,
	165.00,
	164.66,
	164.33,
	164.00,
	163.66,
	163.33,
	163.00,
	163.46,
	163.93,
	164.40,
	164.86,
	165.33,
	165.80,
	166.26,
	166.73,
	167.19,
	167.66,
	168.13,
	168.59,
	169.06,
	169.53,
	170.00,
	171.33,
	172.66,
	174.00,
	175.33,
	176.66,
	178.00,
	179.33,
	180.66,
	182.00,
	183.33,
	184.66,
	186.00,
	187.33,
	188.66,
	190.00,
	191.53,
	193.06,
	194.59,
	196.13,
	197.66,
	199.19,
	200.73,
	202.26,
	203.80,
	205.33,
	206.86,
	208.40,
	209.93,
	211.46,
	213.00,
	210.80,
	208.59,
	206.40,
	204.19,
	202.00,
	199.80,
	197.59,
	195.40,
	193.19,
	191.00,
	188.80,
	186.59,
	184.40,
	182.19,
	180.00,
	178.93,
	177.86,
	176.80,
	175.73,
	174.66,
	173.59,
	172.53,
	171.46,
	170.40,
	169.33,
	168.26,
	167.19,
	166.13,
	165.06,
	164.00,
	164.33,
	164.66,
	165.00,
	165.33,
	165.66,
	166.00,
	166.33,
	166.66,
	167.00,
	167.33,
	167.66,
	168.00,
	168.33,
	168.66,
	169.00,
	168.26,
	167.53,
	166.80,
	166.06,
	165.33,
	164.59,
	163.86,
	163.13,
	162.40,
	161.66,
	160.93,
	160.19,
	159.46,
	158.73,
	158.00,
	157.33,
	156.66,
	156.00,
	155.33,
	154.66,
	154.00,
	153.33,
	152.66,
	152.00,
	151.33,
	150.66,
	150.00,
	149.33,
	148.66,
	148.00,
	147.06,
	146.13,
	145.19,
	144.26,
	143.33,
	142.40,
	141.46,
	140.53,
	139.59,
	138.66,
	137.73,
	136.80,
	134.70,
	132.52,
	130.45,
	128.48,
	126.61,
	122.08,
	120.34,
	118.66,
	117.09,
	115.61,
	114.19,
	112.84,
	111.56,
	110.34,
	109.12,
	108.03,
	106.98,
	105.98,
	105.03,
	104.12,
	103.27,
	102.45,
	101.70,
	100.93,
	100.23,
	99.59,
	99.00,
	98.43,
	97.89,
	97.40,
	96.93,
	96.50,
	96.00,
	95.73,
	95.40,
	95.09,
	94.83,
	94.58,
	94.37,
	94.19,
	94.03,
	93.91,
	93.81,
	93.73,
	93.70,
	93.69,
	93.70,
	93.76,
	93.83,
	93.93,
	94.06,
	94.23,
	94.42,
	94.64,
	94.89,
	95.17,
	95.48,
	95.81,
	96.19,
	96.59,
	97.04,
	97.51,
	98.00,
	98.56,
	99.14,
	99.75,
	100.40,
	101.09,
	101.87,
	102.65,
	103.47,
	104.34,
	105.25,
	106.20,
	107.22,
	108.29,
	109.40,
	110.62,
	111.86,
	112.73,
	113.59,
	114.46,
	115.33,
	116.20,
	117.06,
	117.93,
	118.80,
	119.66,
	120.53,
	121.40,
	122.26,
	123.13,
	124.00,
	124.13,
	124.26,
	124.40,
	124.53,
	124.66,
	124.80,
	124.93,
	125.06,
	125.20,
	125.33,
	125.46,
	125.59,
	125.73,
	125.86,
	126.00,
	127.33,
	128.66,
	130.00,
	131.33,
	132.66,
	134.00,
	135.33,
	136.66,
	138.00,
	139.33,
	140.66,
	142.00,
	143.33,
	144.66,
	146.00,
	146.40,
	146.80,
	147.19,
	147.59,
	148.00,
	148.40,
	148.80,
	149.19,
	149.59,
	150.00,
	150.40,
	150.80,
	151.19,
	151.59,
	152.00,
	152.46,
	152.93,
	153.40,
	153.86,
	154.33,
	154.80,
	155.26,
	155.73,
	156.19,
	156.66,
	157.13,
	157.59,
	158.06,
	158.53,
	159.00,
	160.40,
	161.80,
	163.19,
	164.59,
	166.00,
	167.40,
	168.80,
	170.19,
	171.59,
	173.00,
	174.40,
	175.80,
	177.19,
	178.59,
	180.00,
	182.19,
	184.40,
	186.59,
	188.80,
	191.00,
	193.19,
	195.40,
	197.59,
	199.80,
	202.00,
	204.19,
	206.40,
	208.59,
	210.80,
}
HubLayout.Plateau = { Rim = {}, MinX = -92 }
for a = -180, 165, 15 do
	HubLayout.Plateau.Rim[a] = RIM[a + 181]
end

-- Studs from the rim to the nearest road's wall face (the chain's road boxes, the same in both worlds), one value per degree
-- from 0 to 110 (the right side, where Track 1 runs about 2 off the rim): where it is under HubTerrain.GUARD + 2 the terrain
-- leaves out the mossy bank and SpawnArea builds it from Parts (lead 2026-12-01). Baked with the rim.
local RIM_ROAD = {
	8.78,
	5.78,
	2.88,
	2.31,
	2.32,
	2.34,
	2.34,
	2.32,
	2.32,
	2.32,
	2.31,
	2.30,
	2.35,
	2.33,
	2.32,
	2.32,
	2.31,
	2.32,
	2.31,
	2.32,
	2.30,
	2.34,
	2.35,
	2.34,
	2.32,
	2.32,
	2.32,
	2.31,
	2.32,
	2.31,
	2.41,
	2.32,
	2.31,
	2.32,
	2.30,
	2.31,
	2.31,
	2.30,
	2.31,
	2.30,
	2.30,
	2.32,
	2.31,
	2.31,
	2.31,
	2.30,
	2.31,
	2.31,
	2.31,
	2.30,
	2.30,
	2.31,
	2.31,
	2.31,
	2.31,
	2.32,
	2.32,
	2.32,
	2.32,
	2.32,
	2.34,
	2.32,
	2.33,
	2.33,
	2.34,
	2.35,
	2.31,
	2.31,
	2.31,
	2.31,
	2.32,
	2.33,
	2.33,
	2.33,
	2.34,
	2.31,
	2.31,
	2.67,
	3.08,
	3.54,
	4.03,
	4.58,
	5.18,
	5.81,
	6.50,
	7.24,
	8.02,
	8.84,
	9.73,
	10.65,
	11.62,
	13.13,
	14.67,
	16.23,
	17.83,
	19.45,
	21.10,
	22.78,
	24.48,
	26.20,
	27.96,
	29.74,
	31.54,
	33.36,
	35.21,
	37.08,
	38.43,
	39.84,
	41.30,
	42.74,
	44.13,
}
function HubLayout.RimRoadGap(angleDeg)
	local a = ((angleDeg + 180) % 360) - 180
	if a < 0 or a >= 110 then
		return math.huge
	end
	local i = math.floor(a)
	local t = a - i
	return RIM_ROAD[i + 1] + (RIM_ROAD[i + 2] - RIM_ROAD[i + 1]) * t
end

-- The rim's distance from the spawn at an angle (degrees, + right), linear between the degree samples.
function HubLayout.RimAt(angleDeg)
	local a = ((angleDeg + 180) % 360) - 180
	local i = math.floor(a)
	local t = a - i
	local lo, hi = RIM[i + 181], RIM[(i + 1 + 180) % 360 + 1]
	return lo + (hi - lo) * t
end

-- report.md "Plateau": the band of hillside kept before each road, the cap where no road is near, and the low bank
HubLayout.Bands = {
	RoadBand = {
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
	},
	RimCap = {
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
	},
	Bank = { From = 15, To = 75, MaxOver = 6 },
}
HubLayout.ROAD_CLEARANCE = 2 -- studs: nothing of the hub or its terrain nearer any road (the pad's link exempt)
HubLayout.SLOPE = { MaxDeg = 35, Rise = 20, OutcropMax = 12 }

-- The Summon altar court behind the spawn (A1-A4): paved floor 98 across, Sunken under the plaza, coping 104 across, stairs 50
-- wide toward the spawn
HubLayout.Court = { Floor = 98, Rim = 104, Sunken = 4, Stairs = 50 }

-- The runner lane (item 10): round the rim, Inset inside it (BankInset on the bank, easing between the two over BankRamp degrees
-- just inside the bank's ends; lead's choice, proposed: LaneInsetAt). Where the World Portal terrace's footprint grown by
-- DetourGap reaches it, it detours over the terrace's front and stairs (lead's choice, WRS 4.5, proposed); at draft 4's spot
-- (the Boss terrace's old one, 2026-12-02) the terrace stands about 23 inside the lane, so no detour is drawn.
HubLayout.Lane = { Inset = 6, BankInset = 10, BankRamp = 10, DetourGap = 4, StairsGap = 2.75, Step = 1 }

-- The plaza point at an angle and distance from the spawn.
function HubLayout.At(angleDeg, dist)
	local r = math.rad(angleDeg)
	return (HubLayout.FACING * math.cos(r) + HubLayout.RIGHT * math.sin(r)) * dist
end

-- (x, z) -> angle (degrees, + right), distance
function HubLayout.Polar(p)
	return math.deg(math.atan2(p:Dot(HubLayout.RIGHT), p:Dot(HubLayout.FACING))), p.Magnitude
end

local function onBank(a)
	return a >= HubLayout.Bands.Bank.From and a <= HubLayout.Bands.Bank.To
end

-- The lane's inset from the rim at an angle (degrees, + right): Inset off the bank, BankInset on it, eased (cosine) over the bank's
-- first and last Lane.BankRamp degrees (inside the bank, so the lane keeps clear of the Race Start gate's right post just
-- before it).
function HubLayout.LaneInsetAt(angleDeg)
	local lane, bank = HubLayout.Lane, HubLayout.Bands.Bank
	local a = ((angleDeg + 180) % 360) - 180
	if not onBank(a) then
		return lane.Inset
	end
	local into = math.min(a - bank.From, bank.To - a) -- degrees inside the bank from its nearer end
	if into >= lane.BankRamp then
		return lane.BankInset
	end
	local t = (1 - math.cos(math.pi * into / lane.BankRamp)) / 2 -- 0 at the bank's end, 1 a ramp in
	return lane.Inset + (lane.BankInset - lane.Inset) * t
end

local function laneAt(a)
	return HubLayout.At(a, HubLayout.RimAt(a) - HubLayout.LaneInsetAt(a))
end

-- The World Portal terrace's frame: its centre, front (toward the spawn, turned by its Yaw), across, and its footprint grown in
-- front by its stairs
local function terraceFrame()
	local at = HubLayout.Positions.WorldPortalTerrace
	local look = HubLayout.Front("WorldPortalTerrace")
	return at, look, Vector2.new(-look.Y, look.X), HubLayout.Sizes.WorldPortalTerrace
end

local lanePath = nil
-- The lane's closed centre line, world (x, z) points in lap order (increasing angle). Cached.
function HubLayout.LanePath()
	if lanePath then
		return table.clone(lanePath)
	end
	local lane = HubLayout.Lane
	local pts = {}
	local a = -180
	while a < 180 do
		table.insert(pts, laneAt(a))
		a += lane.Step
	end
	-- the detour: every point inside the terrace's footprint (stairs included) grown by DetourGap is replaced by a path round
	-- the grown footprint's corners, passing in front of the stairs
	local at, look, across, size = terraceFrame()
	local stairs = HubLayout.TerraceSteps("WorldPortalTerrace") * HubLayout.Terrace.StepRun
	local stairsHalf = HubLayout.Terrace.StairWidth.WorldPortalTerrace / 2
	local ha, hl = size.X / 2 + lane.DetourGap, size.Y / 2 + lane.DetourGap
	-- in front of the platform DetourGap off, round the stairs StairsGap off (the right sakura island stands 4 in front of them)
	local stepA, front = stairsHalf + lane.StairsGap, size.Y / 2 + stairs + lane.StairsGap
	local function inBox(p)
		local d = p - at
		local l, side = d:Dot(look), math.abs(d:Dot(across))
		return side <= ha and l >= -hl and (l <= hl or (side <= stepA and l <= front))
	end
	local first, last = nil, nil
	for i, p in pts do
		if inBox(p) then
			first = first or i
			last = i
		end
	end
	if first then
		-- round the grown box by its front: from the side the lane comes in on (by its back corner if it comes in from behind),
		-- across the front, out by the other side (and its back corner if it leaves behind)
		local before, after = pts[first - 1], pts[last + 1] or pts[1]
		local side = (before - at):Dot(across) >= 0 and 1 or -1
		local function corner(sgn, l)
			return at + across * (sgn * ha) + look * l
		end
		local out = {}
		for i = 1, first - 1 do
			table.insert(out, pts[i])
		end
		if (before - at):Dot(look) < -hl then
			table.insert(out, corner(side, -hl))
		end
		local function stepCorner(sgn, l)
			return at + across * (sgn * stepA) + look * l
		end
		table.insert(out, corner(side, hl))
		table.insert(out, stepCorner(side, hl))
		table.insert(out, stepCorner(side, front))
		table.insert(out, stepCorner(-side, front))
		table.insert(out, stepCorner(-side, hl))
		table.insert(out, corner(-side, hl))
		if (after - at):Dot(look) < -hl then
			table.insert(out, corner(-side, -hl))
		end
		for i = last + 1, #pts do
			table.insert(out, pts[i])
		end
		pts = out
	end
	-- nothing west of the plateau's MinX (the lane passes the Race Start gap there)
	for i, p in pts do
		if p.X < HubLayout.Plateau.MinX + 0.8 then
			pts[i] = Vector2.new(HubLayout.Plateau.MinX + 0.8, p.Y)
		end
	end
	lanePath = pts
	return table.clone(pts)
end

-- The gamepass pedestals (item 3, B2): 3 octagons Across wide, Gap apart, facing the spawn; 1 is the left one seen from the
-- spawn. Height: the plinth (boards README, proposed); the Saitamo statue's feet stand on pedestal 1's top.
HubLayout.Pedestals = { Count = 3, Across = 7, Gap = 4, Height = 2.5, Auras = { "Purple", "Orange", "Blue" } }

-- World (x, z) of pedestal i (1 the left one seen from the spawn)
function HubLayout.PedestalAt(i)
	local row = HubLayout.Positions.Pedestals
	local view = row.Unit
	local viewRight = Vector2.new(-view.Y, view.X)
	local p = HubLayout.Pedestals
	return row + viewRight * ((i - 2) * (p.Across + p.Gap))
end

-- The rules the server applies to a prompt (design doc 4.43 items 5 and 8): rebirth needed, and what a player below it is told
HubLayout.Eligibility = { Altar = 2, BossGate = 2 }
HubLayout.Denied = { Altar = "Rebirth 2 needed", BossGate = "Rebirth 2 needed" }

-- The hub's prompts: model, action text, object text, reach, and what opens (Server/HubPrompts decides; the client opens it).
-- Header: the floating header's text (Client/PlazaWayfinding, "Yes, both").
HubLayout.Prompts = {
	OpenSidekicks = {
		Model = "SidekickAltar",
		Action = "Summon",
		Object = "SIDEKICKS",
		Open = "Sidekicks",
		Rebirth = "Altar",
	},
	OpenBosses = { Model = "BossGate", Action = "Bosses", Object = "BOSS GATE", Open = "Bosses", Rebirth = "BossGate" },
	OpenItems = {
		Model = "ItemsStall",
		Action = "Items",
		Object = "ITEMS",
		Distance = 10,
		Open = "Market",
		Tab = "Potions",
		Header = "ITEMS",
	},
	OpenQuests = {
		Model = "QuestsBoard",
		Action = "Quests",
		Object = "QUESTS",
		Distance = 10,
		Open = "Quests",
		Header = "QUESTS",
	},
	OpenTeam = { Model = "TeamAltar", Action = "Team", Object = "TEAM SETUP", Distance = 12, Open = "Team" },
}

-- The koi pond's plan (remodel draft 3, Shared/HubRemodel Pond): an ellipse, half axes Axes.X along the unit Along (the bridge's
-- line) and Axes.Y across it; a circle of Radius when the data gives no axes. Returns { C, A, B, a, b } or nil.
function HubLayout.PondShape(pond)
	if type(pond) ~= "table" or typeof(pond.Centre) ~= "Vector2" then
		return nil
	end
	local axes, along = pond.Axes, pond.Along
	if typeof(axes) == "Vector2" and typeof(along) == "Vector2" and along.Magnitude > 1e-6 then
		local A = along.Unit
		return { C = pond.Centre, A = A, B = Vector2.new(-A.Y, A.X), a = axes.X, b = axes.Y }
	end
	local r = type(pond.Radius) == "number" and pond.Radius or 0
	return { C = pond.Centre, A = Vector2.xAxis, B = Vector2.yAxis, a = r, b = r }
end

-- Is world p inside the pond's ellipse grown by `grow` studs on both axes?
function HubLayout.InPond(shape, p, grow)
	if not shape then
		return false
	end
	local d = p - shape.C
	local a, b = shape.a + (grow or 0), shape.b + (grow or 0)
	if a <= 0 or b <= 0 then
		return false
	end
	local u, v = d:Dot(shape.A) / a, d:Dot(shape.B) / b
	return u * u + v * v < 1
end

-- The stretch t0..t1 of the line o + dir * t (dir a unit) inside the pond's ellipse grown by `grow`, or nil
function HubLayout.PondChord(shape, o, dir, grow)
	if not shape then
		return nil
	end
	local a, b = shape.a + (grow or 0), shape.b + (grow or 0)
	if a <= 0 or b <= 0 then
		return nil
	end
	local d = o - shape.C
	local pu, pv = d:Dot(shape.A) / a, d:Dot(shape.B) / b
	local du, dv = dir:Dot(shape.A) / a, dir:Dot(shape.B) / b
	local qa, qb, qc = du * du + dv * dv, 2 * (pu * du + pv * dv), pu * pu + pv * pv - 1
	local disc = qb * qb - 4 * qa * qc
	if qa < 1e-12 or disc <= 0 then
		return nil
	end
	local sq = math.sqrt(disc)
	return (-qb - sq) / (2 * qa), (-qb + sq) / (2 * qa)
end

-- Hub-local (x, z) of a world point (SpawnArea's build frame)
HubLayout.HUB = Vector2.new(118, -80)
function HubLayout.Local(p)
	return p + HubLayout.HUB
end

return HubLayout
