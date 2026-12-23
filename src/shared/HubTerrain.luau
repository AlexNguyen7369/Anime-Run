--!nonstrict
-- The Sakura Dojo Hub's ground in Terrain (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" item 9;
-- docs/WORLD_REDESIGN_SPEC.md 4.5 "Mountain ring and outside terrain"; assets/hub_draft/report.md "Plateau", "Ridge heights
-- reached", "Outside slope"). Pure: Shared/TerrainShape reads it per column, Shared/BiomeEnvironment for zone 0.
--   Inside the rim (Shared/HubLayout.RimAt): flat ground under the plateau floor, the mossy bank on the right side and the
--   right-behind corner (no taller than 6 over the floor), the altar court dug under its sunken floor.
--   Outside the rim, up to the first road along the ray from the spawn: the ring. A steep inner face (stylised cliff meshes
--   dress it later) up to a ridge about 8 to 12 over the floor (up to 17), a saddle behind the Boss Gate terrace and peaks
--   either side, then a natural outside face at OUT_DEG down to the ground; capped by CAP_DEG from CLEAR studs off every
--   road, so nothing comes within 2 studs of a road and no outside face is steeper than 35 degrees.
-- Same plateau and ring in both worlds (report.md "How the road is built": World 1's Track 1 is the binding case); the road
-- cap is the world's own roads. Every number here is **proposed** (WRS 4.5) unless the spec gives it.
local HubTerrain = {}

HubTerrain.TOP = 1 -- the plateau floor's top (SpawnArea.TOP_Y, WRS 4.5 Ground)
HubTerrain.GROUND = -1 -- TerrainShape.GROUND_TOP: the ground beside the roads and under the floor
HubTerrain.CLEAR = 2 -- WRS 4.5: nothing of the hub or its terrain within 2 studs of any road (HubLayout.ROAD_CLEARANCE)
HubTerrain.OUT_DEG = 28 -- proposed: the outside face (the approved "natural 30-degree hillside", 2 under it as drafted)
HubTerrain.CAP_DEG = 30 -- proposed: the slope a hill may rise from CLEAR + 1 studs off a road (report.md "Outside slope")
HubTerrain.INNER_RISE = 4 -- proposed: studs of rise per stud on the inner face, rim to crest (the cliff meshes' face; the draft's crest sits about 2 inside)
HubTerrain.REACH = 120 -- studs: past the rim the ring is looked for no farther than this (report.md: 60)
HubTerrain.NOISE = 0.15 -- proposed: the ridge's height varies by this fraction along the ring (peaks and saddles)
HubTerrain.ROUGH = 0.8 -- proposed: studs of surface roughness on the outside face, off the road and the rim
-- Terrain material colours are one per place (Server/TerrainBuilder.PALETTE): LeafyGrass is Space's teal, so the hub's grass
-- and moss are Grass, Track 1's green (lead 2026-12-01), the bare verges Ground and the steep faces Rock
-- Spec 10 terrain_built "corridor": no terrain voxel within a road's Width / 2 + BiomeDressing.CLEARANCE (8) of its centre
-- line above road Y - 0.5. GUARD: studs past a road's wall face (Width / 2 + 2) where no hub terrain rises over the
-- ground: CLEARANCE - 2, + 1 for the grid's road distance and a voxel's reach (TerrainShape passes it)
HubTerrain.GUARD = 7
-- WRS 4.5: the mossy bank, a rounded mound WIDTH wide inside the rim, HEIGHT over the floor at its crest (rule: no taller
-- than 6); report.md draft 2 builds it 5 tall, 8 wide, from +11 (the Race Start gap's edge) to about +96 (Track 1's first
-- corner by the floor's south edge)
HubTerrain.BANK = { Height = 5, Width = 8, Sink = 0.6 }
HubTerrain.BANK_KNOTS = { { 11, 0 }, { 15, 1 }, { 90, 1 }, { 96, 0 } } -- angle, weight
-- report.md "Ridge heights reached" and "Does not fit": the ridge over the floor top by angle (+ right), cosine between
-- knots; the road cap lowers it where Track 1 is too near (World 1: 8 at -180 .. 17 at -30). Saddle at -40, behind the
-- Boss Gate terrace until remodel draft 4 and behind the World Portal terrace since (kept there, owner 2026-12-02: "a, keep
-- the dip"; none added at B1), peaks either side (-48, -30); none in the Race Start gap (-7 to +11) and outside the bank (+11 to +96),
-- where the ground by the road is flat.
HubTerrain.RIDGE_KNOTS = {
	{ -180, 10 },
	{ -165, 10 },
	{ -150, 10 },
	{ -135, 11 },
	{ -120, 11 },
	{ -105, 12 },
	{ -90, 12 },
	{ -75, 12 },
	{ -60, 12 },
	{ -48, 13 },
	{ -40, 9 },
	{ -30, 17 },
	{ -18, 15 },
	{ -10, 10 },
	{ -7, 0 },
	{ 11, 0 },
	{ 96, 0 },
	{ 100, 6 },
	{ 105, 9 },
	{ 120, 13 },
	{ 135, 10 },
	{ 150, 10 },
	{ 165, 10 },
}
-- Zone 0 (BIOME_ENVIRONMENT_SPEC 2.1; WRS 4.5 Ground): the plateau, and past its rim the ground on the hub's side of the
-- road up to PlazaRadius; a road (its width and walls) and the land beyond it are the track's
HubTerrain.ZONE_ROAD = 24 -- studs from a centre line: Width / 2 + the 2-stud wall + CLEAR (Width 40)

-- Remodel draft 3 (owner 2026-12-02, design doc 4.43 item 12, WRS 4.5 "Remodel draft 3"): the garden's low mounds between the
-- paths are Terrain over the plateau floor (Shared/HubRemodel Mounds: Height * (1 + cos(pi d / Radius)) / 2 within Radius,
-- combined by max), sunk MOUND_SINK under the floor at their foot so no face is coplanar with it, every one held under
-- MOUND_DEG (WRS 4.5: no ground slope over 35 degrees) and GUARD off every road. Proposed.
HubTerrain.MOUND_SINK = 0.4
-- The ring's layered colour by material (lead 2026-12-02, design doc 4.43 item 12; proposed): bands by the share of the ridge's
-- height (Foot, Mid, Crest) and noise patches past Patch; only while HubRemodel exists. Materials the ring already uses only
-- (Grass, Ground, Rock; no LeafyGrass by any track).
-- Mostly green (Studio run 3: the Ground and Rock palette colours are both brown, so the bands read as bare slopes): rock on
-- the crest only where the slow noise passes CrestRock, ground mid-slope past MidGround, patches past Patch.
HubTerrain.LAYERS = { Foot = 0.2, Mid = 0.4, Crest = 0.8, CrestRock = 0.25, MidGround = 0.35, Patch = 0.5 }
HubTerrain.MOUND_DEG = 34

-- Shared/HubLayout (docs/HUB_BUILD_CONTRACT.md), required on first use
local layout, layoutTried = nil, false
function HubTerrain.Layout()
	if not layoutTried then
		layoutTried = true
		local m = script.Parent:FindFirstChild("HubLayout")
		local ok, L = pcall(function()
			return m and require(m)
		end)
		layout = ok and type(L) == "table" and type(L.RimAt) == "function" and L or nil
	end
	return layout
end

-- This world's table of Shared/HubRemodel (generated), required on first use; nil until it exists
local remodel, remodelTried = nil, false
function HubTerrain.Remodel()
	if not remodelTried then
		remodelTried = true
		local ok, R = pcall(function()
			local m = script.Parent:FindFirstChild("HubRemodel")
			local all = m and require(m)
			local wc = script.Parent:FindFirstChild("WorldConfig")
			local id = wc and require(wc).Id or 1
			return type(all) == "table" and all[id == 2 and 2 or 1] or nil
		end)
		remodel = ok and type(R) == "table" and R or nil
	end
	return remodel
end

-- The mounds of HubRemodel, each held to the slope rule: { C, R, H, Box } (nil without HubRemodel)
function HubTerrain.Mounds()
	local R = HubTerrain.Remodel()
	if not R or type(R.Mounds) ~= "table" then
		return nil
	end
	local out = {}
	local sink, tanMax = HubTerrain.MOUND_SINK, math.tan(math.rad(HubTerrain.MOUND_DEG))
	for _, m in R.Mounds do
		if typeof(m.Centre) == "Vector2" and type(m.Radius) == "number" and type(m.Height) == "number" then
			if m.Radius > 0 and m.Height > 0 then
				-- the steepest point of (H + sink) (1 + cos(pi d / R)) / 2 is (H + sink) pi / (2 R)
				local h = math.min(m.Height, tanMax * 2 * m.Radius / math.pi - sink)
				if h > 0 then
					table.insert(out, { C = m.Centre, R = m.Radius, H = h })
				end
			end
		end
	end
	return out
end

-- What the lawn's grass must not grow under (Studio run 5: Terrain grass blades poked through the paths): every paved part of
-- HubRemodel (paths, plazas, polys, the court walk, their kerbs) and the terraces, the koi pond, the court and the spawn
-- terrace, grown by COVER_MARGIN. A grid of COVER_CELL-stud cells, a cell covered when its centre is within the margin plus
-- the cell's half diagonal of a footprint. Returns { Cells, X0, Z0 } or nil.
HubTerrain.COVER_MARGIN = 1
HubTerrain.COVER_CELL = 1
HubTerrain.SPAWN_TERRACE = 26 -- SpawnArea.TERRACE[1]: the spawn terrace's radius
local function segDist(px, pz, a, b)
	local abx, abz = b.X - a.X, b.Y - a.Y
	local l2 = abx * abx + abz * abz
	local t = l2 > 0 and math.clamp(((px - a.X) * abx + (pz - a.Y) * abz) / l2, 0, 1) or 0
	local dx, dz = px - (a.X + abx * t), pz - (a.Y + abz * t)
	return math.sqrt(dx * dx + dz * dz)
end
local function polySdf(px, pz, pts)
	local d, inside, j = math.huge, false, #pts
	for i = 1, #pts do
		local a, b = pts[i], pts[j]
		if (a.Y > pz) ~= (b.Y > pz) and px < (b.X - a.X) * (pz - a.Y) / (b.Y - a.Y) + a.X then
			inside = not inside
		end
		d = math.min(d, segDist(px, pz, a, b))
		j = i
	end
	return inside and -d or d
end
function HubTerrain.Cover(R, L)
	if type(R) ~= "table" then
		return nil
	end
	local C = HubTerrain.COVER_CELL
	local kerb = type(R.Kerb) == "table" and R.Kerb.Width or 0.8
	local grow = kerb + HubTerrain.COVER_MARGIN + C * 0.71
	local cells = {}
	-- marks every cell of the box (x0, z0)-(x1, z1) whose centre has sdf(x, z) <= grow
	local function mark(x0, z0, x1, z1, sdf)
		for i = math.floor((x0 - grow) / C), math.floor((x1 + grow) / C) do
			for k = math.floor((z0 - grow) / C), math.floor((z1 + grow) / C) do
				local key = i * 65536 + k
				if not cells[key] and sdf((i + 0.5) * C, (k + 0.5) * C) <= grow then
					cells[key] = true
				end
			end
		end
	end
	local function circle(c, r)
		mark(c.X - r, c.Y - r, c.X + r, c.Y + r, function(x, z)
			return math.sqrt((x - c.X) ^ 2 + (z - c.Y) ^ 2) - r
		end)
	end
	local function polygon(pts)
		if type(pts) ~= "table" or #pts < 3 then
			return
		end
		local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
		for _, p in pts do
			x0, z0, x1, z1 = math.min(x0, p.X), math.min(z0, p.Y), math.max(x1, p.X), math.max(z1, p.Y)
		end
		mark(x0, z0, x1, z1, function(x, z)
			return polySdf(x, z, pts)
		end)
	end
	for _, path in type(R.Paths) == "table" and R.Paths or {} do
		local pts, hw = path.Points or {}, (path.Width or 6) / 2
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			mark(
				math.min(a.X, b.X) - hw,
				math.min(a.Y, b.Y) - hw,
				math.max(a.X, b.X) + hw,
				math.max(a.Y, b.Y) + hw,
				function(x, z)
					return segDist(x, z, a, b) - hw
				end
			)
		end
	end
	for _, plaza in type(R.Plazas) == "table" and R.Plazas or {} do
		if typeof(plaza.Centre) == "Vector2" and type(plaza.Radius) == "number" then
			circle(plaza.Centre, plaza.Radius)
		end
	end
	for _, poly in type(R.Polys) == "table" and R.Polys or {} do
		polygon(poly.Points)
	end
	for _, ring in type(R.Rings) == "table" and R.Rings or {} do
		if typeof(ring.Centre) == "Vector2" and type(ring.R1) == "number" then
			local r0 = ring.R0 or 0
			local c = ring.Centre
			mark(c.X - ring.R1, c.Y - ring.R1, c.X + ring.R1, c.Y + ring.R1, function(x, z)
				local d = math.sqrt((x - c.X) ^ 2 + (z - c.Y) ^ 2)
				return math.max(r0 - d, d - ring.R1)
			end)
		end
	end
	for _, t in type(R.Terraces) == "table" and R.Terraces or {} do
		polygon(t.Points)
	end
	local pond = R.Pond
	if type(pond) == "table" and typeof(pond.Centre) == "Vector2" then
		local r = type(pond.Radius) == "number" and pond.Radius or 0
		if typeof(pond.Axes) == "Vector2" then
			r = math.max(r, pond.Axes.X, pond.Axes.Y)
		end
		circle(pond.Centre, r + 1)
	end
	local at = L and L.Positions and L.Positions.AltarCourt
	if typeof(at) == "Vector2" and type(L.Court) == "table" and type(L.Court.Rim) == "number" then
		circle(at, L.Court.Rim / 2)
	end
	circle(Vector2.zero, HubTerrain.SPAWN_TERRACE)
	return cells
end

-- Is (x, z) under a covered cell (HubTerrain.Cover)?
function HubTerrain.Covered(cells, x, z)
	local C = HubTerrain.COVER_CELL
	return cells ~= nil and cells[math.floor(x / C) * 65536 + math.floor(z / C)] == true
end

-- The mounds' ground at (x, z) (world y), or nil off every mound
function HubTerrain.MoundAt(mounds, x, z)
	local best = nil
	local TOP, sink = HubTerrain.TOP, HubTerrain.MOUND_SINK
	for _, m in mounds do
		local dx, dz = x - m.C.X, z - m.C.Y
		if math.abs(dx) < m.R and math.abs(dz) < m.R then
			local d2 = dx * dx + dz * dz
			if d2 < m.R * m.R then
				local y = TOP - sink + (m.H + sink) * (1 + math.cos(math.pi * math.sqrt(d2) / m.R)) / 2
				best = best and math.max(best, y) or y
			end
		end
	end
	return best
end

-- The rim every degree (index 1 = -180), from HubLayout.RimAt; nil without HubLayout
local rims = nil
local facing, right = Vector2.new(-0.7328, 0.6805), Vector2.new(-0.6805, -0.7328)
local function rimTable()
	if rims == nil then
		local L = HubTerrain.Layout()
		rims = false
		if L then
			facing = typeof(L.FACING) == "Vector2" and L.FACING or facing
			right = typeof(L.RIGHT) == "Vector2" and L.RIGHT or right
			local t = table.create(361)
			for k = 0, 360 do
				t[k + 1] = L.RimAt(k - 180)
			end
			rims = t
		end
	end
	return rims or nil
end

function HubTerrain.Ready()
	return rimTable() ~= nil
end

local function clamp01(x)
	return x < 0 and 0 or x > 1 and 1 or x
end

local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

-- Periodic cosine interpolation of { angle, value } knots sorted from -180 (report.md's draft does the same)
local function knots(list, a)
	a = ((a + 180) % 360) - 180
	local n = #list
	for i = 1, n do
		local k0, k1 = list[i], list[i % n + 1]
		local a0, a1 = k0[1], k1[1] + (i == n and 360 or 0)
		local b = a < a0 and a + 360 or a
		if b >= a0 and b <= a1 then
			local u = a1 > a0 and (b - a0) / (a1 - a0) or 0
			return k0[2] + (k1[2] - k0[2]) * (1 - math.cos(math.pi * u)) / 2
		end
	end
	return list[1][2]
end

-- (x, z) -> angle (degrees from facing Race Start, + right) and distance from the spawn (the world origin)
function HubTerrain.Polar(x, z)
	rimTable()
	local p = Vector2.new(x, z)
	return math.deg(math.atan2(p:Dot(right), p:Dot(facing))), p.Magnitude
end

-- The rim's distance from the spawn at an angle (linear between the per-degree samples), or nil without HubLayout
function HubTerrain.RimAt(a)
	local t = rimTable()
	if not t then
		return nil
	end
	local f = ((a + 180) % 360)
	local i = math.floor(f)
	return t[i + 1] + (t[i + 2] - t[i + 1]) * (f - i)
end

-- The farthest rim (studs from the spawn), 0 without HubLayout
function HubTerrain.FarRim()
	local t = rimTable()
	local far = 0
	for _, r in t or {} do
		far = math.max(far, r)
	end
	return far
end

-- The bank's crest over the floor at an angle (0 where there is none), WIDTH / 2 inside the rim: the railing stands on it
function HubTerrain.BankAt(a)
	return HubTerrain.BANK.Height * knots(HubTerrain.BANK_KNOTS, a)
end

-- The ridge's drafted height over the floor at an angle (before the road cap)
function HubTerrain.RidgeAt(a)
	return knots(HubTerrain.RIDGE_KNOTS, a)
end

-- Prepares the per-degree tables. roadDist(x, z): studs from (x, z) to the nearest road's wall face (negative inside).
-- Returns the prepared hub (pass it to At), or nil without HubLayout.
function HubTerrain.Prepare(roadDist, guard)
	local t = rimTable()
	if not t then
		return nil
	end
	guard = guard or HubTerrain.GUARD
	local hub = { Gap = table.create(361), Ridge = table.create(361), Bank = table.create(361), Guard = guard }
	local far = 0
	for k = 0, 360 do
		local a = k - 180
		local rim = t[k + 1]
		far = math.max(far, rim)
		-- out along the ray from the rim to the first road (its wall face) or REACH
		local r = math.rad(a)
		local dir = facing * math.cos(r) + right * math.sin(r)
		local gap = HubTerrain.REACH
		for s = 0, HubTerrain.REACH, 2 do
			local q = dir * (rim + s)
			if roadDist(q.X, q.Y) <= 0 then
				gap = s
				break
			end
		end
		hub.Gap[k + 1] = gap
		hub.Ridge[k + 1] = HubTerrain.RidgeAt(a)
		-- the bank only where its whole foot stays GUARD off the road (Track 1 runs 2 studs off most of the right side's rim,
		-- so there the bank is the hub's mesh, not terrain): full from GUARD + 2 studs of rim-to-road, none under GUARD
		local rimPt = dir * rim
		local fit = clamp01((roadDist(rimPt.X, rimPt.Y) - guard) / 2)
		hub.Bank[k + 1] = HubTerrain.BankAt(a) * fit
	end
	hub.Reach = far + HubTerrain.REACH
	hub.Mounds = HubTerrain.Mounds()
	hub.Layered = HubTerrain.Remodel() ~= nil
	hub.Cover = hub.Layered and HubTerrain.Cover(HubTerrain.Remodel(), HubTerrain.Layout()) or nil
	-- the altar court (WRS 4.5 "Summon altar court"): its floor HubLayout.Court.Sunken under the plateau's, dug a stud more
	local L = HubTerrain.Layout()
	local court = L.Court
	local at = L.Positions and L.Positions.AltarCourt
	if type(court) == "table" and typeof(at) == "Vector2" and type(court.Rim) == "number" then
		hub.Court = { C = at, R = court.Rim / 2 + 1, Y = HubTerrain.TOP - (court.Sunken or 4) - 1 }
	end
	return hub
end

local function perDegree(arr, a)
	local f = ((a + 180) % 360)
	local i = math.floor(f)
	return arr[i + 1] + (arr[i + 2] - arr[i + 1]) * (f - i), math.min(arr[i + 1], arr[i + 2])
end

-- The hub's ground at (x, z), roadD the studs to the nearest road's wall face there. Returns nil where the hub has no say
-- (past its reach, or past the first road), else kind, y and the surface material:
--   "Floor": under the plateau (y the ground under the floor, the bank or the court's dig; a 4th value "Lawn" under remodel
--   draft 3's grass floor off the roads' guard band)
--   "Ring": outside the rim, before the first road; y the ring's top and cap the most any other ground there may reach
--   (the caller takes the ring where it is over the track's ground capped so)
function HubTerrain.At(hub, x, z, roadD)
	local r2 = x * x + z * z
	if not hub or r2 > hub.Reach * hub.Reach then
		return nil
	end
	local a, r = HubTerrain.Polar(x, z)
	local rim = HubTerrain.RimAt(a)
	local u = r - rim
	local G, TOP, M = HubTerrain.GROUND, HubTerrain.TOP, Enum.Material
	if u < 0 then
		-- under the garden's lawn (remodel draft 3) the ground is Grass too, so a mound's foot, the pond's and the court's
		-- edges never show bare soil between the paths (Studio run 3); by the roads it stays the bare corridor's Ground
		local covered = HubTerrain.Covered(hub.Cover, x, z)
		local lawn = hub.Layered and roadD >= hub.Guard and not covered
		local y, mat = G, lawn and M.Grass or M.Ground
		local bank = perDegree(hub.Bank, a)
		local w = HubTerrain.BANK.Width
		if bank > 0 and -u < w and roadD >= hub.Guard then
			-- crest at bank (BankAt), the edges just under the floor's top so no face is coplanar with it
			local s = math.sin(math.pi * -u / w) ^ 0.7
			local h = bank * s - HubTerrain.BANK.Sink * (1 - s)
			if TOP + h > G then
				y, mat = TOP + h, M.Grass
			end
		end
		-- the garden's mounds (remodel draft 3), off the roads' guard band
		if hub.Mounds and roadD >= hub.Guard then
			local my = HubTerrain.MoundAt(hub.Mounds, x, z)
			if my and my > y and my > TOP - HubTerrain.MOUND_SINK + 0.05 then
				-- a mound's grass shows: Grass, kept so by TerrainShape; but where a mound's foot runs under the paving's cover
				-- (a terrace, the koi bridge path, the pond) Ground, as the rest of the cover, so no blade pokes through a
				-- paved part (docs/BUGS.md w2-grass-through-road, harness GRASS HUB)
				y, mat, lawn = my, covered and M.Ground or M.Grass, hub.Layered and not covered
			end
		end
		local c = hub.Court
		if c then
			local dx, dz = x - c.C.X, z - c.C.Y
			if dx * dx + dz * dz <= c.R * c.R then
				y = math.min(y, c.Y)
			end
		end
		-- "Lawn": remodel draft 3's grass floor, away from the roads' guard band (TerrainShape keeps its Grass by the floor's slabs)
		return "Floor", y, mat, lawn and "Lawn" or nil
	end
	local _, gap = perDegree(hub.Gap, a)
	if u > gap then
		return nil
	end
	-- what any other ground here may reach (the track's own hills on its inner side): the same slope from the road, and
	-- under the inner face from the rim, so the ring stays the highest ground and no face is steeper than the ring's
	local clear = HubTerrain.CLEAR
	local cap = math.min(
		G + math.tan(math.rad(HubTerrain.CAP_DEG)) * math.max(roadD - clear - 1, 0),
		TOP + HubTerrain.INNER_RISE * u
	)
	cap = roadD < clear and G or math.max(cap, G)
	local H = perDegree(hub.Ridge, a)
	if H <= 0 then
		return "Ring", G, M.Ground, cap
	end
	H *= 1 + HubTerrain.NOISE * math.clamp(math.noise(x / 140, z / 140, 11.3) * 2, -1, 1)
	local crest = H / HubTerrain.INNER_RISE
	local y = math.min(TOP + HubTerrain.INNER_RISE * u, TOP + H)
	if u > crest then
		y = TOP + H - math.tan(math.rad(HubTerrain.OUT_DEG)) * (u - crest)
	end
	y = math.min(y, G + math.tan(math.rad(HubTerrain.CAP_DEG)) * math.max(roadD - clear - 1, 0))
	y += HubTerrain.ROUGH * math.noise(x / 46, z / 46, 5.7) * smooth((roadD - clear - 6) / 12) * smooth((u - 2) / 6)
	if roadD < clear or y < G then
		y = G
	end
	local mat = M.Grass
	-- remodel draft 3's layered hillside (design doc 4.43 item 12; Terrain colours are one per material, so by material):
	-- on the outside face, grass at the foot, bare ground patches mid-slope, rock (or moss, the grass) on the crest, and small
	-- rock and ground patches by noise; the inner face stays as it was (the cliff meshes dress it)
	if hub.Layered and u > crest then
		local f = (y - G) / math.max(TOP + H - G, 1) -- 0 at the foot, 1 on the crest
		local n1 = math.noise(x / 23, z / 23, 7.9)
		local n2 = math.noise(x / 9, z / 9, 2.3)
		if f > HubTerrain.LAYERS.Crest then
			mat = n1 > HubTerrain.LAYERS.CrestRock and M.Rock or M.Grass
		elseif f > HubTerrain.LAYERS.Mid then
			mat = n1 > HubTerrain.LAYERS.MidGround and M.Ground or M.Grass
		end
		if f > HubTerrain.LAYERS.Foot and n2 > HubTerrain.LAYERS.Patch then
			mat = n1 > 0 and M.Rock or M.Ground
		end
	end
	if roadD < clear + 2 or y <= G + 0.5 then
		mat = M.Ground -- the road side, where the track's corridor is bare too
	end
	return "Ring", y, mat, cap
end

-- Zone 0 (BiomeEnvironment.ZoneAt, TerrainShape.Zone): is (x, z) the hub's, given the plaza radius and nearest(x, z) ->
-- the distance to the nearest centre line and the distance of that centre-line point from the spawn? The plateau is;
-- past its rim the ground before the road is, within radius; the road itself and the land beyond it are not.
function HubTerrain.InZone0(x, z, radius, nearest)
	local r2 = x * x + z * z
	if r2 > radius * radius then
		return false
	end
	local a, r = HubTerrain.Polar(x, z)
	local rim = HubTerrain.RimAt(a)
	if not rim or r <= rim then
		return true -- without HubLayout, the old round zone
	end
	local d, qr = nearest(x, z)
	if d <= HubTerrain.ZONE_ROAD then
		return false
	end
	return qr >= r -- the nearest road lies farther out: the ground between the rim and it
end

return HubTerrain
