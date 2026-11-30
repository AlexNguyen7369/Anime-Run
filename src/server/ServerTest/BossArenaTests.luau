--!nonstrict
-- BRIEF: design doc 4.37, docs/BOSS_EVENT_SPEC.md "Arena" (task b4): the arena's numbers, 7 lanes and the closed rail.
-- Owner values (radius 550, width 80, 7 lanes, y about 1,200, dais 190) are asserted literally. The boss is the
-- model's 561 / 804 times BossScale (owner 2026-11-10: drawn smaller so the whole boss fits the frame).
-- The draft's direction comes from tools/blender/arena/build_arena.py. Everything else is read from the config.
-- Contract these tests assume beyond the brief:
--   Shared/BossArenaConfig: Center, InnerRadius, Width, Lanes, Y, BossHeight, BossTotalHeight, DaisRadius,
--   LaneRadius(lane), LaneRoute(lane), LaneLength(lane). Lane 1 is the innermost.
--   LaneRoute returns one cached { WorldWaypoints, Curvature, Width, Closed = true } per lane. The last waypoint repeats
--   the first, so PathDriver.Arc(wps)[n] is the lap. Curvature is 1 / radius (the sign is free).
--   PathDriver.PoseAt(wps, arc, dist, hint, closed): closed = route.Closed wraps dist and heading. Without it nothing changes.
--   A server-built arena sits under workspace.BossArena, which the clear-of-the-world checks skip.
-- On demand: ReplicatedStorage attributes ServerTestOnly = "boss_arena", then ServerTestRun = true.
local H = require(script.Parent.AcceptanceSupport)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Server = script.Parent.Parent
local PathDriver = require(Shared.PathDriver)
local WorldConfig = require(Shared.WorldConfig)
local Tests = {}

local LAP_TOLERANCE = 50 -- spec rounds lane 4's lap to the nearest hundred: "about 3,700"
local Y_TOLERANCE = 100 -- "y about 1,200", final value set by a Studio read
local RUNNER_ROOM = 5.75 -- the draft's runner height, wider than the rig: lanes this far apart cannot touch
local DAIS_DEPTH = 120 -- the draft's dais stem hangs this far under the track top
local SPEEDS = { 0.4, 13.34 } -- one 60 Hz step at 24 and 800 studs/s (spec "Laps")

local function near(a, b, tolerance)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= tolerance
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function angle(a, b)
	return math.atan2(a:Cross(b).Magnitude, a:Dot(b))
end

local function samePose(a, b)
	return (a.Position - b.Position).Magnitude < 0.01 and angle(a.LookVector, b.LookVector) < 1e-3
end

-- The world-space top of a part, rotation included.
local function partTop(part)
	local cf, s = part.CFrame, part.Size
	return cf.Y
		+ (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
end

function Tests.boss_arena()
	local r, flag = H.report("boss_arena")

	local function section(name, body)
		local ok, err = xpcall(body, debug.traceback)
		flag(name .. "_completed", ok, ok and 1 or tostring(err))
	end

	-- Runs with or without the config: the race rail must not change.
	section("open_path", function()
		local wps = { Vector3.new(0, 0, 0), Vector3.new(10, 0, 0), Vector3.new(10, 0, 10) }
		local arc = PathDriver.Arc(wps)
		flag("open_arc", arc[1] == 0 and arc[2] == 10 and arc[3] == 20)
		local function poseIs(label, dist, position, look, segment)
			local cf, k = PathDriver.PoseAt(wps, arc, dist)
			local same = samePose(cf, (PathDriver.PoseAt(wps, arc, dist, nil, false)))
			flag(
				label,
				same
					and k == segment
					and (cf.Position - position).Magnitude < 1e-3
					and angle(cf.LookVector, look.Unit) < 1e-3
			)
		end
		poseIs("open_middle_blends_heading", 5, Vector3.new(5, 0, 0), Vector3.new(2, 0, 1), 1)
		poseIs("open_clamps_before_start", -5, Vector3.new(0, 0, 0), Vector3.new(1, 0, 0), 1)
		poseIs("open_clamps_past_end", 25, Vector3.new(10, 0, 10), Vector3.new(0, 0, 1), 2)
		-- A path that ends where it starts is still open unless it says otherwise.
		local loop = {
			Vector3.new(0, 0, 0),
			Vector3.new(10, 0, 0),
			Vector3.new(10, 0, 10),
			Vector3.new(0, 0, 10),
			Vector3.new(0, 0, 0),
		}
		local cf = PathDriver.PoseAt(loop, PathDriver.Arc(loop), 41)
		flag("open_loop_does_not_wrap", (cf.Position - loop[5]).Magnitude < 1e-3)
		flag("open_loop_keeps_end_heading", angle(cf.LookVector, Vector3.new(0, 0, -1)) < 1e-3)
	end)

	local Cfg = H.module(Shared, "BossArenaConfig")
	flag("config_exists", Cfg ~= nil)
	if not Cfg then
		return r
	end

	section("owner_values", function()
		flag("inner_radius_550", Cfg.InnerRadius == 550, Cfg.InnerRadius, 550) -- owner 2026-11-06
		flag("width_80", Cfg.Width == 80, Cfg.Width, 80)
		flag("lanes_7", Cfg.Lanes == 7, Cfg.Lanes, 7)
		-- World 2: owner 2026-11-27 "Raise World 2's arena", about 2,330 (BOSS_EVENT_SPEC "Height"); World 1 about 1,200
		if WorldConfig.Id == 2 then
			flag("y_about_2330_world2", near(Cfg.Y, 2330, Y_TOLERANCE), Cfg.Y, 2330)
		else
			flag("y_about_1200", near(Cfg.Y, 1200, Y_TOLERANCE), Cfg.Y, 1200)
		end
		flag("center_is_at_y", typeof(Cfg.Center) == "Vector3" and near(Cfg.Center.Y, Cfg.Y, 0.01))
		local scale = Cfg.BossScale
		flag("boss_scale_in_range", type(scale) == "number" and scale > 0 and scale <= 1, scale)
		scale = type(scale) == "number" and scale or 1
		-- The model's own heights (561 head top, 804 wheel top) times BossScale; the ring does not scale it.
		flag("boss_height_fixed", near(Cfg.BossHeight, 561 * scale, 1.5 * scale), Cfg.BossHeight, 561 * scale) -- the draft measures 560
		flag("boss_height_about_560", near(Cfg.BossHeight, 560 * scale, 2 * scale), Cfg.BossHeight, 560 * scale)
		flag("boss_total_804", near(Cfg.BossTotalHeight, 804 * scale, 1 * scale), Cfg.BossTotalHeight, 804 * scale) -- the draft measures 804.4
		flag("dais_190", Cfg.DaisRadius == 190, Cfg.DaisRadius, 190)
		flag("dais_clears_inner_edge", Cfg.DaisRadius < Cfg.InnerRadius, Cfg.DaisRadius, Cfg.InnerRadius)
		local lap = Cfg.LaneLength(4)
		flag("lap_lane4_about_3700", near(lap, 3700, LAP_TOLERANCE), lap, 3700)
	end)

	section("lanes", function()
		local inner, outer, pitches = Cfg.InnerRadius, Cfg.InnerRadius + Cfg.Width, {}
		local ordered, inside, longer = true, true, true
		for lane = 1, Cfg.Lanes do
			local radius = Cfg.LaneRadius(lane)
			inside = inside and radius - inner >= RUNNER_ROOM / 2 and outer - radius >= RUNNER_ROOM / 2
			if lane > 1 then
				local gap = radius - Cfg.LaneRadius(lane - 1)
				ordered = ordered and gap >= RUNNER_ROOM
				longer = longer and Cfg.LaneLength(lane) > Cfg.LaneLength(lane - 1)
				table.insert(pitches, gap)
			end
		end
		flag("lanes_distinct_inner_to_outer", ordered)
		flag("lanes_inside_edges_with_room", inside)
		flag("lanes_longer_outward", longer)
		flag("lanes_even", #pitches > 0 and math.max(table.unpack(pitches)) - math.min(table.unpack(pitches)) < 0.01)
	end)

	for lane = 1, Cfg.Lanes or 0 do
		section("route_" .. lane, function()
			local route = Cfg.LaneRoute(lane)
			local tag = "_lane_" .. lane
			local wps, radius, C = route.WorldWaypoints, Cfg.LaneRadius(lane), Cfg.Center
			local arc = PathDriver.Arc(wps)
			local n, lap = #wps, arc[#wps]
			local function pose(dist, hint)
				return PathDriver.PoseAt(wps, arc, dist, hint, route.Closed)
			end

			flag("route_cached" .. tag, rawequal(route, Cfg.LaneRoute(lane)))
			flag("route_closed" .. tag, route.Closed == true)
			flag("route_width" .. tag, type(route.Width) == "number" and route.Width > 0 and route.Width <= Cfg.Width)
			flag("route_repeats_first" .. tag, (wps[n] - wps[1]).Magnitude < 1e-3)
			flag("route_length" .. tag, near(Cfg.LaneLength(lane), lap, 0.01), Cfg.LaneLength(lane), lap)

			local onCircle, curved, hugs = true, #route.Curvature == n, true
			for i, p in wps do
				onCircle = onCircle and near(flat(p - C).Magnitude, radius, 0.01) and near(p.Y, Cfg.Y, 0.01)
				curved = curved and near(math.abs(route.Curvature[i]), 1 / radius, 1e-6)
				if i < n then
					-- The rail cuts corners between points; a runner must stay in its own lane.
					hugs = hugs and radius - flat((p + wps[i + 1]) / 2 - C).Magnitude < RUNNER_ROOM / 2
				end
			end
			flag("route_on_circle" .. tag, onCircle)
			flag("route_curvature" .. tag, curved)
			flag("route_stays_in_lane" .. tag, hugs)

			-- Closed wrap: any whole number of laps away is the same pose.
			local wraps = samePose(pose(lap), pose(0))
			for _, d in { 0, 1, lap / 3, lap / 2, lap - 1 } do
				wraps = wraps and samePose(pose(d), pose(d + lap)) and samePose(pose(d), pose(d + 3 * lap))
			end
			flag("closed_wrap" .. tag, wraps)

			-- Heading follows the circle, the way the draft runs (counter-clockwise from above).
			local tangent, ccw = true, true
			for i = 0, 11 do
				local cf, k = pose(lap * i / 12)
				local out = flat(cf.Position - C).Unit
				tangent = tangent and k >= 1 and k < n and math.abs(cf.LookVector:Dot(out)) < 0.01
				ccw = ccw and out:Cross(cf.LookVector).Y > 0
			end
			flag("heading_tangent" .. tag, tangent)
			flag("heading_counter_clockwise" .. tag, ccw)

			-- Seam: a step across it moves like a step anywhere else, with the live hint a runner carries.
			for _, ds in SPEEDS do
				local function walk(from)
					local worstStep, worstTurn, hintOk = 0, 0, true
					local d = from
					local last, hint = pose(d)
					for _ = 1, 40 do
						d += ds
						local cf, k = pose(d, hint)
						hintOk = hintOk and samePose(cf, pose(d))
						worstStep = math.max(worstStep, math.abs((cf.Position - last.Position).Magnitude - ds))
						worstTurn = math.max(worstTurn, angle(last.LookVector, cf.LookVector))
						last, hint = cf, k
					end
					return worstStep, worstTurn, hintOk
				end
				local seamStep, seamTurn, seamHint = walk(lap - 20 * ds)
				local _, baseTurn = walk(lap / 4)
				local speed = "_" .. ds .. tag
				flag("seam_step_even" .. speed, seamStep <= 0.05 * ds, seamStep, 0.05 * ds)
				-- 1e-3 rad is CFrame noise at this radius; a seam without wrapped tangents jumps about 0.04 rad.
				flag("seam_heading_even" .. speed, seamTurn <= 1.5 * baseTurn + 1e-3, seamTurn, 1.5 * baseTurn + 1e-3)
				flag("seam_hint_agrees" .. speed, seamHint)
			end
		end)
	end

	-- What a server test can read: parts by their tops, and rays through the ring for terrain and anything else.
	-- The boss and arena visuals build on the client (spec), so they are not seen here.
	section("clear_of_world", function()
		local arena = workspace:FindFirstChild("BossArena")
		local limit, tallest, tallestName = Cfg.Y - DAIS_DEPTH, -math.huge, "none"
		for _, part in workspace:GetDescendants() do
			if part:IsA("BasePart") and not part:IsA("Terrain") and not (arena and part:IsDescendantOf(arena)) then
				local top = partTop(part)
				if top > tallest then
					tallest, tallestName = top, part:GetFullName()
				end
			end
		end
		r.metrics.tallest_part = tallestName
		flag("arena_above_tallest_part", tallest < limit, tallest, limit)

		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { arena }
		local clear = true
		for i = 0, 35 do
			local a = math.rad(i * 10)
			local at = Cfg.Center + Vector3.new(math.cos(a), 0, math.sin(a)) * Cfg.LaneRadius(4)
			clear = clear and workspace:Raycast(at + Vector3.new(0, 200, 0), Vector3.new(0, -400, 0), params) == nil
		end
		flag("ring_band_empty", clear)
	end)

	return r
end

-- Big Raga's sky arena B "Last light" (owner 2026-11-30, design doc 4.37 "Big Raga's sky arena, B"; BOSS_EVENT_SPEC "Sky arena B";
-- design doc 7 "Join size"; docs/ARENA_RAGA_B_EXPORT.md, tools/blender/arena/raga_b_layout.json). Red first: written before the
-- mesh build. Contract (implementer: report a change, do not loosen):
--   ServerStorage.LateData.BossRagaArena: a ModuleScript (src/late/BossRagaArena/init.luau, generated from raga_b_layout.json),
--     his per-boss late data, never at join; BossCatalog.Get("boss_raga").Arena = "BossRagaArena", so BossEventService delivers it
--     with his event and removes it after. Uploaded ids come from its child ModuleScript BossRagaArenaAssets (written by
--     upload_raga_arena_b.py --registry; never src/shared): every Asset > 0 in Meshes is listed there (any nesting, as a number
--     or "rbxassetid://<id>").
--   Meshes = { [key] = row }, row = { Asset = <integer, 0 = not uploaded: a stand-in>, Triangles = <integer > 0, as exported>,
--     Size = <Vector3, the mesh's box>, Center = <Vector3 or nil, in the piece's frame>, Placed = { <CFrame from Arena.Center on
--     the deck>, ... }, CastShadow = <boolean>, Module = <the export's module name: "Lm..." landmarks, "WingPylon" pylons,
--     "Island<n>" islands, "Cloud..." clouds, "Ring", "Colonnade", "Dais">, Kind = <"mesh" | "glow" | "cloud" | an image key>,
--     Puffs = <integer, cloud rows: the puffs merged into the mesh>, BandEdge = <true for the inner kerb and outer rail sectors>,
--     Extents = <BandEdge rows: one { RMin, RMax, YMin, YMax } per Placed entry, from the placed mesh's VERTICES (the exporter
--     transforms every vertex by its placement; RMin/RMax the nearest and farthest horizontal distance from the arena's axis,
--     YMin/YMax heights over the deck)> };
--     FarPuffs = { <one row per puff not in a mesh> }; Rail = { OuterHeight = 1.2 }; Lights = { <PointLight rows> };
--     Images = { [key] = { Asset } }; Lighting = { Phase1 = { ClockTime, Ambient, OutdoorAmbient (Color3), Atmosphere =
--     { Color, Decay (Color3), Density } }, Phase2 = { Grade = { TintColor (Color3), Brightness }, Ambient, AirColor (Color3),
--     SkyTint = { r, g, b } } } (Roblox values of the export's descriptor; all proposed).
--   Budget (owner 2026-11-30, fixed): placed pieces (sum of #Placed, clouds included, as the export counts 176) <= 200; mesh
--     triangles of the non-cloud rows (Triangles x #Placed) <= 100,000; cloud puffs (sum of Puffs x #Placed, plus #FarPuffs) <= 580;
--     point lights <= 12. Cloud-row triangles <= 60,000, their own cap outside the 100,000 (owner 2026-11-30, BOSS_EVENT_SPEC "Big
--     Raga arena B, follow-ups": "everything asked is approved"; was proposed by the export).
--   Lane band (owner 2026-11-30 "pylons": nothing crosses the lanes): r InnerRadius to InnerRadius + Width (550 to 630) from
--     BossArenaConfig. No placed box with any part between BAND_SLACK and BAND_CEILING over the deck reaches into it, judged
--     exactly (the box's footprint polygon: its nearest point to the axis and its farthest corner, as the export measures). A
--     BandEdge row is judged by its recorded vertex Extents instead of its box: a box round a 22.5 degree kerb or rail sector reaches
--     10 to 12 studs into the band though no vertex does. BAND_SLACK 0.3 is the export's and the King's A3 slack (the spec's
--     artist line says 0.25, proposed; the ring's low sheet stands 0.27); BAND_CEILING 60 is the spec's (proposed).
--   CastShadow false on every landmark, pylon and island row (owner 2026-11-30). Pylons: WingPylon rows placed (8 proposed); no
--     module or key names an arch. Outer rail (owner 2026-11-30, 1.2 studs): Rail.OuterHeight 1.2, and the RingRailOut rows'
--     boxes top at 1.2 to 1.5 over the deck (gold studs on it reach 1.45, the export).
--   Lighting: BiomeEnvironment.Profile(ARENA_ZONE, "boss_raga") (and nil) is the Phase 1 sunset (owner 2026-11-30 "sunset profile
--     yes"): its Lighting.ClockTime, Ambient and Atmosphere.Color are the descriptor's Phase1 values, ClockTime 16.5 to 19, its air
--     warm (R > B). Phase 2 (owner 2026-11-06, darkish, no red tint): the descriptor's Grade.TintColor, Ambient and AirColor
--     have R <= G and R <= B, and SkyTint red <= green <= blue (the doc's own measure, 0.13, 0.22, 0.9).
-- On demand: ReplicatedStorage attributes ServerTestOnly = "boss_raga_arena_b", then ServerTestRun = true.
local RAGA = "boss_raga"
local B_PIECES_MAX, B_TRIANGLES_MAX, B_PUFFS_MAX, B_LIGHTS_MAX = 200, 100000, 580, 12 -- owner 2026-11-30, fixed
local B_CLOUD_TRIANGLES_MAX = 60000 -- owner 2026-11-30 (BOSS_EVENT_SPEC "Big Raga arena B, follow-ups"); was the export's proposal
local BAND_SLACK, BAND_CEILING, EDGE_EPS = 0.3, 60, 0.05
local RAIL_MIN, RAIL_MAX = 1.15, 1.5
local T0 = 4000000

local function stringsIn(value, out)
	if type(value) == "string" then
		table.insert(out, value)
	elseif type(value) == "number" and value >= 100000 and value % 1 == 0 then
		table.insert(out, string.format("%d", value))
	elseif type(value) == "table" then
		for _, item in value do
			stringsIn(item, out)
		end
	end
	return out
end

-- The convex hull (XZ) of points, counter-clockwise (monotone chain).
local function hull(points)
	table.sort(points, function(a, b)
		return a.X < b.X or (a.X == b.X and a.Y < b.Y)
	end)
	local function cross(o, a, b)
		return (a.X - o.X) * (b.Y - o.Y) - (a.Y - o.Y) * (b.X - o.X)
	end
	local lower, upper = {}, {}
	for _, p in points do
		while #lower >= 2 and cross(lower[#lower - 1], lower[#lower], p) <= 0 do
			table.remove(lower)
		end
		table.insert(lower, p)
	end
	for i = #points, 1, -1 do
		local p = points[i]
		while #upper >= 2 and cross(upper[#upper - 1], upper[#upper], p) <= 0 do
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

-- A placed box's exact reach from the arena's axis: nearest and farthest horizontal distance, bottom and top over the deck.
local function boxReach(cf, size)
	local half, flatPoints, bottom, top = size / 2, {}, math.huge, -math.huge
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local c = cf:PointToWorldSpace(half * Vector3.new(sx, sy, sz))
				table.insert(flatPoints, Vector2.new(c.X, c.Z))
				bottom, top = math.min(bottom, c.Y), math.max(top, c.Y)
			end
		end
	end
	local poly = hull(flatPoints)
	local rMax, inside, rMin = 0, true, math.huge
	for i, a in poly do
		local b = poly[i % #poly + 1]
		rMax = math.max(rMax, a.Magnitude)
		inside = inside and ((b.X - a.X) * (0 - a.Y) - (b.Y - a.Y) * (0 - a.X)) >= 0
		local d = b - a
		local t = d.Magnitude > 0 and math.clamp(-a:Dot(d) / d:Dot(d), 0, 1) or 0
		rMin = math.min(rMin, (a + d * t).Magnitude)
	end
	return inside and 0 or rMin, rMax, bottom, top
end

local function isColor(c)
	return typeof(c) == "Color3"
end

function Tests.boss_raga_arena_b()
	local r, flag = H.report("boss_raga_arena_b")
	local function section(name, body)
		local ok, err = xpcall(body, debug.traceback)
		flag(name .. "_completed", ok, ok and 1 or tostring(err))
	end
	local function eq(label, actual, expected)
		flag(label, actual == expected, actual, expected)
	end
	local Cfg = H.module(Shared, "BossArenaConfig")
	local data = H.lateData("BossRagaArena")
	flag("raga_arena_late_table_exists", type(data) == "table")
	local rows = type(data) == "table" and type(data.Meshes) == "table" and data.Meshes or {}

	section("b_meshes", function()
		local count, pieces, triangles, cloudTriangles, puffs, uploaded = 0, 0, 0, 0, 0, 0
		local bad, onBand, edgeBad, shadows, arches, pylons, edgeRows = {}, {}, {}, {}, {}, 0, 0
		local railTops, railBad = 0, {}
		local inner, outer = Cfg.InnerRadius, Cfg.InnerRadius + Cfg.Width
		for key, row in rows do
			count += 1
			local placed = type(row) == "table" and row.Placed
			local valid = type(row) == "table"
				and type(row.Asset) == "number"
				and row.Asset >= 0
				and row.Asset % 1 == 0
				and type(row.Triangles) == "number"
				and row.Triangles > 0
				and row.Triangles % 1 == 0
				and typeof(row.Size) == "Vector3"
				and row.Size.X > 0
				and row.Size.Y > 0
				and row.Size.Z > 0
				and (row.Center == nil or typeof(row.Center) == "Vector3")
				and type(row.CastShadow) == "boolean"
				and type(row.Module) == "string"
				and type(placed) == "table"
				and #placed > 0
			for _, cf in type(placed) == "table" and placed or {} do
				valid = valid and typeof(cf) == "CFrame"
			end
			if not valid then
				table.insert(bad, tostring(key))
				continue
			end
			local module = row.Module
			local cloud = row.Kind == "cloud" or string.sub(module, 1, 5) == "Cloud"
			pieces += #placed
			if cloud then
				cloudTriangles += row.Triangles * #placed
				puffs += (tonumber(row.Puffs) or 0) * #placed
				if type(row.Puffs) ~= "number" or row.Puffs < 1 then
					table.insert(bad, tostring(key) .. ":no_puffs")
				end
			else
				triangles += row.Triangles * #placed
			end
			uploaded += row.Asset > 0 and 1 or 0
			local landmark = string.sub(module, 1, 2) == "Lm"
			local pylon = module == "WingPylon"
			local island = string.match(module, "^Island%d*$") ~= nil
			if (landmark or pylon or island) and row.CastShadow ~= false then
				table.insert(shadows, tostring(key))
			end
			pylons += pylon and #placed or 0
			if
				string.find(string.lower(module), "arch", 1, true) or string.find(string.lower(key), "arch", 1, true)
			then
				table.insert(arches, tostring(key))
			end
			local isRail = string.sub(key, 1, 11) == "RingRailOut"
			if row.BandEdge == true then
				edgeRows += 1
				local extents = row.Extents
				if type(extents) ~= "table" or #extents ~= #placed then
					table.insert(edgeBad, tostring(key) .. ":no_vertex_extents")
				else
					for i, e in extents do
						local ok = type(e) == "table"
							and type(e.RMin) == "number"
							and type(e.RMax) == "number"
							and type(e.YMin) == "number"
							and type(e.YMax) == "number"
						if not ok then
							table.insert(edgeBad, ("%s#%d:bad_extent"):format(key, i))
						elseif
							e.YMax > BAND_SLACK
							and e.YMin < BAND_CEILING
							and e.RMax > inner + EDGE_EPS
							and e.RMin < outer - EDGE_EPS
						then
							table.insert(edgeBad, ("%s#%d:r%.2f-%.2f"):format(key, i, e.RMin, e.RMax))
						end
					end
				end
			end
			for i, place in placed do
				local rMin, rMax, bottom, top = boxReach(place * CFrame.new(row.Center or Vector3.zero), row.Size)
				if isRail then
					railTops += 1
					if top < RAIL_MIN or top > RAIL_MAX then
						table.insert(railBad, ("%s#%d:%.2f"):format(key, i, top))
					end
				end
				if
					row.BandEdge ~= true
					and top > BAND_SLACK
					and bottom < BAND_CEILING
					and rMax > inner
					and rMin < outer
				then
					table.insert(onBand, ("%s#%d"):format(key, i))
				end
			end
		end
		r.metrics.b_mesh_rows = count
		r.metrics.b_pieces = pieces
		r.metrics.b_triangles = triangles
		r.metrics.b_cloud_triangles = cloudTriangles
		r.metrics.b_puffs = puffs
		r.metrics.b_uploaded_rows = uploaded
		r.metrics.b_pylons = pylons
		r.metrics.b_band_edge_rows = edgeRows
		flag("b_mesh_rows_listed", count > 0, count)
		eq("b_mesh_rows_valid", table.concat(bad, ","), "")
		flag("b_pieces_at_most_200", pieces > 0 and pieces <= B_PIECES_MAX, pieces, B_PIECES_MAX)
		flag("b_triangles_at_most_100000", triangles > 0 and triangles <= B_TRIANGLES_MAX, triangles, B_TRIANGLES_MAX)
		flag(
			"b_cloud_triangles_at_most_60000",
			cloudTriangles <= B_CLOUD_TRIANGLES_MAX,
			cloudTriangles,
			B_CLOUD_TRIANGLES_MAX
		)
		local far = type(data) == "table" and type(data.FarPuffs) == "table" and #data.FarPuffs or 0
		r.metrics.b_far_puffs = far
		flag("b_puffs_at_most_580", puffs > 0 and puffs + far <= B_PUFFS_MAX, puffs + far, B_PUFFS_MAX)
		local lights = type(data) == "table" and type(data.Lights) == "table" and #data.Lights or -1
		flag("b_lights_at_most_12", lights >= 0 and lights <= B_LIGHTS_MAX, lights, B_LIGHTS_MAX)
		eq("b_band_clear_by_box", table.concat(onBand, ","), "")
		flag("b_band_edge_rows_listed", edgeRows > 0, edgeRows)
		eq("b_band_edge_clear_by_vertices", table.concat(edgeBad, ","), "")
		eq("b_no_shadow_landmarks_pylons_islands", table.concat(shadows, ","), "")
		flag("b_pylons_placed", pylons > 0, pylons)
		eq("b_no_arches", table.concat(arches, ","), "")
		eq(
			"b_rail_outer_height_1_2",
			type(data) == "table" and type(data.Rail) == "table" and data.Rail.OuterHeight,
			1.2
		)
		flag("b_rail_rows_placed", railTops > 0, railTops)
		eq("b_rail_top_1_2_to_1_5", table.concat(railBad, ","), "")
		local images = type(data) == "table" and data.Images
		flag("b_images_table", images == nil or type(images) == "table")
	end)

	-- The sunset (Phase 1) and the darkish no-red grade (Phase 2), applied from the descriptor.
	section("b_lighting", function()
		local Env = H.module(Shared, "BiomeEnvironment")
		local L = type(data) == "table" and type(data.Lighting) == "table" and data.Lighting or {}
		local p1, p2 = type(L.Phase1) == "table" and L.Phase1 or {}, type(L.Phase2) == "table" and L.Phase2 or {}
		flag("b_lighting_descriptor", next(p1) ~= nil and next(p2) ~= nil)
		local zone = Env and Env.ARENA_ZONE
		local his = Env and Env.Profile(zone, RAGA)
		flag("b_profile_same_for_nil_boss", Env ~= nil and rawequal(his, Env.Profile(zone, nil)))
		local lighting = type(his) == "table" and his.Lighting or {}
		local clock = lighting.ClockTime
		flag("b_sunset_clock_16_5_to_19", type(clock) == "number" and clock >= 16.5 and clock <= 19, clock)
		flag(
			"b_sunset_clock_from_descriptor",
			type(p1.ClockTime) == "number" and type(clock) == "number" and math.abs(clock - p1.ClockTime) < 0.01,
			clock,
			p1.ClockTime
		)
		local function same(a, b)
			return isColor(a) and isColor(b) and math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.02
		end
		flag("b_sunset_ambient_from_descriptor", same(lighting.Ambient, p1.Ambient))
		local air = type(his) == "table" and his.Atmosphere and his.Atmosphere.Color
		local wantAir = type(p1.Atmosphere) == "table" and p1.Atmosphere.Color
		flag("b_sunset_air_from_descriptor", same(air, wantAir))
		flag("b_sunset_air_warm", isColor(air) and air.R > air.B, isColor(air) and air:ToHex() or tostring(air))
		local function noRed(label, c)
			flag(
				label,
				isColor(c) and c.R <= c.G and c.R <= c.B,
				isColor(c) and c:ToHex() or tostring(c),
				"R <= G and R <= B"
			)
		end
		noRed("b_phase2_grade_no_red", type(p2.Grade) == "table" and p2.Grade.TintColor)
		noRed("b_phase2_ambient_no_red", p2.Ambient)
		noRed("b_phase2_air_no_red", p2.AirColor)
		local tint = p2.SkyTint
		flag(
			"b_phase2_sky_tint_r_le_g_le_b",
			type(tint) == "table" and tint[1] <= tint[2] and tint[2] <= tint[3],
			type(tint) == "table" and table.concat(tint, ",") or tostring(tint)
		)
		local grade = type(p2.Grade) == "table" and p2.Grade.Brightness
		flag("b_phase2_darkish", type(grade) == "number" and grade < 0, grade)
	end)

	-- Design doc 7 "Join size": his arena's meshes and images are his per-boss late data, never loaded at join.
	section("b_late_data", function()
		local Catalog = H.module(Shared, "BossCatalog")
		local row = Catalog and Catalog.Get(RAGA)
		eq("b_catalog_arena_names_late_table", row and row.Arena, "BossRagaArena")
		local folder = game:GetService("ServerStorage"):FindFirstChild("LateData")
		local module = folder and folder:FindFirstChild("BossRagaArena")
		flag("b_late_module_is_module_script", module ~= nil and module:IsA("ModuleScript"))
		local ids = {}
		for _, item in rows do
			if type(item) == "table" and type(item.Asset) == "number" and item.Asset > 0 then
				ids[string.format("%d", item.Asset)] = true
			end
		end
		for _, image in type(data) == "table" and type(data.Images) == "table" and data.Images or {} do
			for _, text in stringsIn(image, {}) do
				for id in string.gmatch(text, "%d%d%d%d%d%d+") do
					ids[id] = true
				end
			end
		end
		local count = 0
		for _ in ids do
			count += 1
		end
		r.metrics.b_arena_ids = count -- 0 until the uploads (they wait for the Studio check with stand-ins)
		-- Uploaded ids come from the child module, never src/shared.
		local child = module and module:FindFirstChild("BossRagaArenaAssets")
		local listed = {}
		if child then
			local okChild, assets = pcall(require, child)
			for _, text in stringsIn(okChild and assets or {}, {}) do
				for id in string.gmatch(text, "%d%d%d%d%d%d+") do
					listed[id] = true
				end
			end
		end
		local unlisted = {}
		for id in ids do
			if not listed[id] then
				table.insert(unlisted, id)
			end
		end
		eq("b_ids_from_assets_child_module", table.concat(unlisted, ","), "")
		local function leaks(text, where, out)
			for id in ids do
				if type(text) == "string" and string.find(text, id, 1, true) then
					table.insert(out, where .. ":" .. id)
				end
			end
		end
		local inShared = {}
		for _, m in Shared:GetChildren() do
			local name = m.Name
			local named = string.find(name, "Boss", 1, true)
				or string.find(name, "Raga", 1, true)
				or string.find(name, "Arena", 1, true)
				or string.find(name, "Biome", 1, true)
				or string.find(name, "Art", 1, true)
			if m:IsA("ModuleScript") and named then
				for _, text in stringsIn(H.module(Shared, name) or {}, {}) do
					leaks(text, name, inShared)
				end
			end
		end
		eq("b_ids_not_in_shared", table.concat(inShared, ","), "")
		local S = H.module(Server, "BossEventService")
		flag("b_service_exists", S ~= nil)
		if not S then
			return
		end
		local function delivered()
			local f = ReplicatedStorage:FindFirstChild("LateData")
			return f ~= nil and f:FindFirstChild("BossRagaArena") ~= nil
		end
		local ok, err = pcall(function()
			S.SetClock(function()
				return T0
			end)
			S.Reset(T0)
			S.Start("Admin", RAGA)
			flag("b_delivered_for_event", delivered())
			S.End("Admin")
			flag("b_removed_after_event", not delivered())
		end)
		flag("b_delivery_ran", ok, ok and 1 or tostring(err))
		pcall(function()
			S.SetClock(nil)
			S.Reset(workspace:GetServerTimeNow())
		end)
	end)

	return r
end

return Tests
