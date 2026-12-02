--!nonstrict
-- The Sakura Dojo Hub's stone paths and garden structures, remodel draft 3 (owner 2026-12-02, design doc 4.43 "Sakura Dojo
-- Hub" item 12; docs/WORLD_REDESIGN_SPEC.md 4.5 "Remodel draft 3"; assets/hub_draft3/report.md candidate A;
-- tools/blender/plaza/remodel_sakura_hub.py network()). Built by Shared/SpawnArea.Build on the server from Shared/HubRemodel
-- (generated; the world's table, world (x, z) with the spawn at (0, 0), y world height, floor top 1):
--   HubPaths (Folder): the paving, flush on the plateau floor (top TOP + LIFT at most 0.05 over it), textured with the floor
--     set's images (HubRemodel Paving keys of Shared/HubPieceAssets images; a missing key falls back to a plain material):
--     Path_<name>_<i> (a box per kept polyline stretch, a round joint at every corner and end), Plaza_<name> (a disc; its
--     band ring Plaza_<name>_Band_<i>), Poly_<name> (a box, or wedge pairs), Ring_<name>_<i> (the court walk's segments),
--     and the stone kerbs Kerb_<name>_<i> along the paving's outer edge (one Kerb rule). Paving collides (CanTouch off), but
--     a piece by the runner lane does not (PlazaBuildTests outline_track_clear_of_ground_parts); kerbs never collide.
--   HubTerraces (Model): Terrace_<name> each: its planted Fill (grass), stone retaining Wall parts and Stair parts.
--   KoiPond (Model): the pond on the old World Portal spot: PondBed (collides), PondWater (at WaterY), PondRim stones
--     and the arched Bridge (collision only when Shared/HubDressing carries a bridge mesh).
-- Mounds and the ground colours are Shared/HubTerrain's and SpawnArea's (the floor). Every number here is **proposed**.
-- The server decides and builds all of it; the clients only display.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HubLayout = require(Shared.HubLayout)
local WorldConfig = require(Shared.WorldConfig)

local HubPaths = {}

HubPaths.FOLDER = "HubPaths"
HubPaths.TOP = 1 -- the plateau floor's top (SpawnArea.TOP_Y)
-- paving tops over the floor by kind (at most 0.05, the brief's flush rule): where two kinds overlap the plaza, poly and ring
-- pieces lie a hair over the paths so the overlap never flickers
HubPaths.LIFT = { plaza = 0.045, poly = 0.045, court = 0.045, main = 0.035, garden = 0.03, promenade = 0.03 }
HubPaths.THICK = 0.4 -- studs of paving under its top (into the floor stand-ins)
HubPaths.BAND = { Every = 18, Width = 1.2, Plaza = 1.2 } -- brick bands across main paths and round the plazas (draft)
HubPaths.KERB = { Height = 0.35, Width = 0.8 } -- used when HubRemodel gives no Kerb rule
HubPaths.RIM_MARGIN = 1 -- paving keeps this inside the rim (the draft's clip)
HubPaths.ROAD_GAP = 2.6 -- and this off every road wall (the draft's clip; the rim keeps it already)
HubPaths.COURT_CUT = 52.3 -- the sunken court's coping: no path paving inside (the court walk starts here)
HubPaths.POND_GAP = 0.6 -- paths stop this short of the pond's water (the bridge spans it)
HubPaths.LANE_GAP = 0.75 -- no paving or kerb within this of the lane's centre line beyond its own reach (strip 1.2 wide)
HubPaths.STRIP = 2 -- studs: a non-rectangular poly is paved in strips this wide
HubPaths.FILL_STRIP = 2 -- studs: a terrace's planted fill (when not one cylinder) and the pond, in strips this wide
HubPaths.KERB_CHORD = 6 -- studs: a round edge's kerb in chords about this long
HubPaths.PART_BUDGET = 800 -- proposed: parts in HubPaths, HubTerraces and KoiPond together, per world
HubPaths.WALL_SEGMENTS = 10 -- about this many wall boxes round a terrace
HubPaths.LANE_CLEAR = 2.2 -- a paving part nearer the runner lane than this does not collide (strip half width + TrackClear)
HubPaths.STEP_RISE = 0.8 -- the most a terrace step rises
HubPaths.TILE = { Paving = 16, Band = Vector2.new(8, 2) } -- studs per image tile (tools/blender/hub/floor/export_floor.py)
-- Plain looks when an image is missing (placeholders, the draft's colours)
local STONE = { Color3.fromRGB(205, 187, 158), Color3.fromRGB(176, 166, 160) } -- by world
local FLAG = { Color3.fromRGB(190, 178, 160), Color3.fromRGB(160, 152, 160) }
local BAND = { Color3.fromRGB(150, 84, 62), Color3.fromRGB(120, 84, 110) }
local KERB = { Color3.fromHex("#B9A497"), Color3.fromHex("#9A8C98") }
local WALL = { Color3.fromHex("#A99A92"), Color3.fromHex("#8A7E90") }
local WATER = { Color3.fromHex("#4FA9C2"), Color3.fromHex("#3F7FB0") }
local BED = Color3.fromRGB(52, 62, 56)
local ROCK = Color3.fromRGB(128, 120, 112)
local VERMILION = Color3.fromRGB(205, 52, 36)
local PLANK = Color3.fromRGB(150, 98, 60)
local GRASS = Color3.fromHex("5DA04A")

local function world()
	return WorldConfig.Id == 2 and 2 or 1
end

-- This world's table of Shared/HubRemodel, or nil (generated; until it exists the hub keeps its plain floor)
function HubPaths.Data()
	local m = Shared:FindFirstChild("HubRemodel")
	if not m then
		return nil
	end
	local ok, t = pcall(require, m)
	local w = ok and type(t) == "table" and t[world()] or nil
	return type(w) == "table" and w or nil
end

-- The paving image of a kind ("main", "garden", "plaza", "band", "court") for this world's HubRemodel table: its Images[kind]
-- (an id, or { Id, StudsPerTile }), else the Texture of Shared/HubPieceAssets row Paving[kind] (its "_W2" row first in World
-- 2), part PavingPart[kind] (Bands for the band, else Paving). Returns id, tile (Vector2 studs) or nil.
function HubPaths.PavingImage(data, kind)
	local band = kind == "band"
	local entry = type(data.Images) == "table" and data.Images[kind] or nil
	if entry == nil then
		local m = Shared:FindFirstChild("HubPieceAssets")
		local ok, assets = pcall(function()
			return m and require(m)
		end)
		assets = ok and type(assets) == "table" and assets or {}
		local key = type(data.Paving) == "table" and data.Paving[kind] or nil
		local partKey = type(data.PavingPart) == "table" and data.PavingPart[kind] or (band and "Bands" or "Paving")
		local row = nil
		if type(key) == "string" then
			row = (world() == 2 and string.sub(key, -3) ~= "_W2" and assets[key .. "_W2"]) or assets[key]
		end
		local part = type(row) == "table" and type(row.Parts) == "table" and row.Parts[partKey] or nil
		entry = type(part) == "table" and part.Texture or nil
	end
	local id, tile = nil, nil
	if type(entry) == "number" then
		id = entry
	elseif type(entry) == "table" then
		id = entry.Id or entry.Texture or entry.Image or entry.Asset
		local st = entry.StudsPerTile
		if typeof(st) == "Vector2" then
			tile = st
		elseif type(st) == "table" and type(st[1]) == "number" then
			tile = Vector2.new(st[1], st[2] or st[1])
		elseif type(st) == "number" then
			tile = Vector2.new(st, st)
		end
	end
	if type(id) ~= "number" or id == 0 then
		return nil
	end
	return id, tile or (band and HubPaths.TILE.Band or Vector2.one * HubPaths.TILE.Paving)
end

-- Geometry (plan, world x, z) ----------------------------------------------------------------------------------------------

local function segDist(p, a, b)
	local ab = b - a
	local l2 = ab:Dot(ab)
	local t = l2 > 0 and math.clamp((p - a):Dot(ab) / l2, 0, 1) or 0
	return (p - (a + ab * t)).Magnitude
end

local function insidePoly(p, pts)
	local inside = false
	local j = #pts
	for i = 1, #pts do
		local a, b = pts[i], pts[j]
		if (a.Y > p.Y) ~= (b.Y > p.Y) and p.X < (b.X - a.X) * (p.Y - a.Y) / (b.Y - a.Y) + a.X then
			inside = not inside
		end
		j = i
	end
	return inside
end

local function polySdf(p, pts)
	local d = math.huge
	for i = 1, #pts do
		d = math.min(d, segDist(p, pts[i], pts[i % #pts + 1]))
	end
	return insidePoly(p, pts) and -d or d
end

local function polyArea(pts)
	local s = 0
	for i = 1, #pts do
		local a, b = pts[i], pts[i % #pts + 1]
		s += a.X * b.Y - b.X * a.Y
	end
	return s / 2
end

local function centroid(pts)
	local c = Vector2.zero
	for _, p in pts do
		c += p
	end
	return c / math.max(#pts, 1)
end

local function rimOk(p, margin)
	local a, r = HubLayout.Polar(p)
	return r <= HubLayout.RimAt(a) - margin and p.X >= HubLayout.Plateau.MinX + margin
end

-- the runner lane's centre line, for the collision rule (cached per build)
local function laneDistFn()
	local ok, lane = pcall(HubLayout.LanePath)
	lane = ok and lane or {}
	-- the lane's points every half stud, for the rectangle test
	local pts = {}
	for i = 1, #lane do
		local a, b = lane[i], lane[i % #lane + 1]
		local n = math.max(1, math.ceil((b - a).Magnitude * 2))
		for k = 0, n - 1 do
			table.insert(pts, a + (b - a) * (k / n))
		end
	end
	return function(p)
		local best = math.huge
		for i = 1, #lane do
			best = math.min(best, segDist(p, lane[i], lane[i % #lane + 1]))
		end
		return best
	end,
		pts
end

-- Parts --------------------------------------------------------------------------------------------------------------------

-- the build's context: parent folder, frame (SpawnArea.Base), the hub-local offset of the spawn
local function ctx(parent, frame, centre)
	return { Parent = parent, Frame = frame, C = centre, W = world(), Count = 0 }
end

local function loc(c, p, y)
	return Vector3.new(p.X + c.C.X, y, p.Y + c.C.Y)
end

local function newPart(c, class, name, size, cf, colour, material, collide)
	local part = Instance.new(class)
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = c.Frame * cf
	part.Color = colour
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = collide ~= false
	part.CanTouch = false
	if c.Feature then
		part:SetAttribute("Feature", c.Feature)
		part:SetAttribute("Kind", c.Kind)
	end
	part.Parent = c.Parent
	c.Count += 1
	return part
end

-- a flat paving part: no shadow, its top textured with `look` ({ Id, Tile } or a plain material)
local function flat(part, look)
	part.CastShadow = false
	if look.Id then
		local tex = Instance.new("Texture")
		tex.Name = "Paving"
		tex.Face = Enum.NormalId.Top
		tex.Texture = "rbxassetid://" .. look.Id
		tex.StudsPerTileU = look.Tile.X
		tex.StudsPerTileV = look.Tile.Y
		if look.Tint then
			tex.Color3 = look.Tint
		end
		tex.Parent = part
	end
	return part
end

-- A box in plan: centre m (world Vector2), along unit dir, length x width, top at y, `thick` deep
local function planBox(c, name, m, dir, length, width, top, thick, look, collide)
	local at = loc(c, m, top - thick / 2)
	local cf = CFrame.lookAt(at, at + Vector3.new(dir.X, 0, dir.Y))
	return newPart(c, "Part", name, Vector3.new(width, thick, length), cf, look.Color, look.Material, collide)
end

-- A flat disc (cylinder, its axis upright) centred on world p
local function disc(c, name, p, radius, top, thick, look, collide)
	local part = newPart(
		c,
		"Part",
		name,
		Vector3.new(thick, radius * 2, radius * 2),
		CFrame.new(loc(c, p, top - thick / 2)) * CFrame.Angles(0, 0, math.rad(90)),
		look.Color,
		look.Material,
		collide
	)
	part.Shape = Enum.PartType.Cylinder
	return part
end

-- A rectangle's frame when the 4 points make one: centre, unit along, length, width
local function rectangle(pts)
	if #pts ~= 4 then
		return nil
	end
	for i = 1, 4 do
		local a, b, d = pts[i], pts[i % 4 + 1], pts[(i + 1) % 4 + 1]
		local u, v = b - a, d - b
		if math.abs(u:Dot(v)) > 1e-3 * u.Magnitude * v.Magnitude then
			return nil
		end
	end
	local u, v = pts[2] - pts[1], pts[3] - pts[2]
	if u.Magnitude < v.Magnitude then
		return centroid(pts), v.Unit, v.Magnitude, u.Magnitude
	end
	return centroid(pts), u.Unit, u.Magnitude, v.Magnitude
end

-- The paving --------------------------------------------------------------------------------------------------------------

-- The look of a paving kind: the HubRemodel Paving key's image over white (tinted by PavingTint), else a plain stone
local function looks(data, w)
	local tints = type(data.PavingTint) == "table" and data.PavingTint or {}
	local function look(key, _band, colour, material)
		local id, tile = HubPaths.PavingImage(data, key)
		if id then
			local tint = typeof(tints[key]) == "Color3" and tints[key] or nil
			return {
				Id = id,
				Tile = tile,
				Tint = tint,
				Color = tint or Color3.new(1, 1, 1),
				Material = Enum.Material.SmoothPlastic,
			}
		end
		return { Color = colour, Material = material }
	end
	return {
		main = look("main", false, STONE[w], Enum.Material.Slate),
		plaza = look("plaza", false, STONE[w], Enum.Material.Slate),
		garden = look("garden", false, FLAG[w], Enum.Material.Slate),
		court = look("court", false, STONE[w], Enum.Material.Slate),
		band = look("band", true, BAND[w], Enum.Material.Brick),
	}
end

-- Every paved shape's signed distance (< 0 on the paving), for the kerbs
local function shapes(data)
	local list = {}
	for _, path in data.Paths or {} do
		local pts, hw = path.Points or {}, (path.Width or 6) / 2
		table.insert(list, {
			Name = path.Name,
			Sdf = function(p)
				local d = math.huge
				for i = 1, #pts - 1 do
					d = math.min(d, segDist(p, pts[i], pts[i + 1]))
				end
				if #pts == 1 then
					d = (p - pts[1]).Magnitude
				end
				return d - hw
			end,
		})
	end
	for _, plaza in data.Plazas or {} do
		table.insert(list, {
			Name = plaza.Name,
			Sdf = function(p)
				return (p - plaza.Centre).Magnitude - plaza.Radius
			end,
		})
	end
	for _, poly in data.Polys or {} do
		local pts = poly.Points or {}
		table.insert(list, {
			Name = poly.Name,
			Sdf = function(p)
				return #pts >= 3 and polySdf(p, pts) or math.huge
			end,
		})
	end
	for _, ring in data.Rings or {} do
		table.insert(list, {
			Name = ring.Name,
			Sdf = function(p)
				local d = (p - ring.Centre).Magnitude
				return math.max(ring.R0 - d, d - ring.R1)
			end,
		})
	end
	return list
end

local function union(list, p)
	local d = math.huge
	for _, s in list do
		d = math.min(d, s.Sdf(p))
	end
	return d
end

-- Builds the paving into `folder`. Returns the count of parts.
-- the polygon's span along the line o + dir * t: the first and last crossing (t), or an empty span
local function lineSpan(pts, o, dir)
	local ts = {}
	for i = 1, #pts do
		local a, b = pts[i], pts[i % #pts + 1]
		local e = b - a
		local den = dir.X * e.Y - dir.Y * e.X
		if math.abs(den) > 1e-9 then
			local w = a - o
			local t = (w.X * e.Y - w.Y * e.X) / den
			local u = (w.X * dir.Y - w.Y * dir.X) / den
			if u >= 0 and u <= 1 then
				table.insert(ts, t)
			end
		end
	end
	if #ts < 2 then
		return 0, -1
	end
	return math.min(table.unpack(ts)), math.max(table.unpack(ts))
end

-- the stretches of o + dir * [lo, hi] where ok(point) holds, sampled every half stud
local function runsAlong(o, dir, lo, hi, ok)
	local runs, from = {}, nil
	local n = math.max(1, math.ceil((hi - lo) * 2))
	for k = 0, n do
		local t = lo + (hi - lo) * k / n
		local good = ok(o + dir * t)
		if good and not from then
			from = t
		elseif not good and from then
			table.insert(runs, { from, lo + (hi - lo) * (k - 1) / n })
			from = nil
		end
	end
	if from then
		table.insert(runs, { from, hi })
	end
	local out = {}
	for _, run in runs do
		if run[2] - run[1] > 0.3 then
			table.insert(out, run)
		end
	end
	return out
end

local function paving(c, data, laneDist, lanePts)
	local w = c.W
	local L = looks(data, w)
	local court = HubLayout.Positions.AltarCourt
	local pondShape = HubLayout.PondShape(data.Pond)
	local function keep(p, hw)
		if not rimOk(p, HubPaths.RIM_MARGIN + hw) then
			return false
		end
		if court and (p - court).Magnitude < HubPaths.COURT_CUT then
			return false
		end
		if HubLayout.InPond(pondShape, p, HubPaths.POND_GAP) then
			return false
		end
		return laneDist(p) > hw + HubPaths.LANE_GAP
	end
	-- is the plan rectangle (centre m, unit dir along, len x wid) off the runner lane (its strip and LANE_GAP)?
	local function rectClear(m, dir, len, wid)
		local across = Vector2.new(-dir.Y, dir.X)
		local reach = math.sqrt(len * len + wid * wid) / 2
		if laneDist(m) > reach + HubPaths.LANE_GAP then
			return true
		end
		for _, q in lanePts do
			local d = q - m
			if
				math.abs(d:Dot(dir)) <= len / 2 + HubPaths.LANE_GAP
				and math.abs(d:Dot(across)) <= wid / 2 + HubPaths.LANE_GAP
			then
				return false
			end
		end
		return true
	end
	-- is the plan point q, with `hw` studs round it, on paveable ground (inside the rim, off the court's cut, off the pond)?
	local function areaOk(q, hw)
		if not rimOk(q, HubPaths.RIM_MARGIN + hw) then
			return false
		end
		if court and (q - court).Magnitude < HubPaths.COURT_CUT + hw then
			return false
		end
		return not HubLayout.InPond(pondShape, q, HubPaths.POND_GAP + hw)
	end
	local function collide(part, p, reach)
		if laneDist(p) < reach + HubPaths.LANE_CLEAR then
			part.CanCollide = false
		end
		return part
	end
	local thick = HubPaths.THICK
	-- a shape paved in strips STRIP wide along dir (spanAt(o, dir) -> lo, hi: the shape's stretch on the line o + dir * t),
	-- each cut round the lane, the court, the pond and the rim
	local function stripFill(name, spanAt, dir, v0, v1, top, look)
		local across = Vector2.new(-dir.Y, dir.X)
		local n = math.max(1, math.ceil((v1 - v0) / HubPaths.STRIP))
		for k = 0, n - 1 do
			local s0, s1 = v0 + (v1 - v0) * k / n, v0 + (v1 - v0) * (k + 1) / n
			local hw = (s1 - s0) / 2
			local lo, hi = -math.huge, math.huge
			for _, sv in { s0 + 0.02, (s0 + s1) / 2, s1 - 0.02 } do
				local a, b = spanAt(across * sv, dir)
				lo, hi = math.max(lo, a), math.min(hi, b)
			end
			if hi - lo > 0.3 then
				local o = across * ((s0 + s1) / 2)
				for _, run in
					runsAlong(o, dir, lo, hi, function(q)
						return laneDist(q) > hw + HubPaths.LANE_GAP and areaOk(q, hw)
					end)
				do
					local mid = o + dir * ((run[1] + run[2]) / 2)
					collide(
						flat(planBox(c, name, mid, dir, run[2] - run[1], s1 - s0, top, thick, look, true), look),
						mid,
						(run[2] - run[1]) / 2 + hw
					)
				end
			end
		end
	end
	for _, path in data.Paths or {} do
		c.Feature, c.Kind = path.Name, path.Kind
		local pts = path.Points or {}
		local kind = path.Kind == "garden" and "garden" or (path.Kind == "promenade" and "garden" or "main")
		local look = L[kind]
		local top = HubPaths.TOP + (HubPaths.LIFT[path.Kind] or HubPaths.LIFT[kind])
		local width = path.Width or 6
		local hw = width / 2
		local banded = kind == "main"
		local n, walked = 0, 0
		local function name()
			n += 1
			return ("Path_%s_%d"):format(tostring(path.Name), n)
		end
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local len = (b - a).Magnitude
			if len > 0.05 then
				local dir = (b - a).Unit
				-- the kept stretches of this segment (centre line samples every stud)
				local runs, from = {}, nil
				local steps = math.max(1, math.ceil(len))
				for k = 0, steps do
					local t = len * k / steps
					local ok = keep(a + dir * t, hw)
					if ok and not from then
						from = t
					elseif not ok and from then
						table.insert(runs, { from, len * (k - 1) / steps })
						from = nil
					end
				end
				if from then
					table.insert(runs, { from, len })
				end
				for _, run in runs do
					-- pieces between the brick bands (main paths: one band every BAND.Every along the path)
					local cuts = { run[1] }
					if banded then
						local first = math.ceil((walked + run[1]) / HubPaths.BAND.Every) * HubPaths.BAND.Every - walked
						local t = first
						while t < run[2] - HubPaths.BAND.Width do
							if t > run[1] + HubPaths.BAND.Width then
								table.insert(cuts, t)
							end
							t += HubPaths.BAND.Every
						end
					end
					table.insert(cuts, run[2])
					for k = 1, #cuts - 1 do
						local t0, t1 = cuts[k], cuts[k + 1]
						local bw = (k > 1) and HubPaths.BAND.Width / 2 or 0
						if k > 1 then
							local mid = a + dir * t0
							collide(
								flat(
									planBox(c, name(), mid, dir, HubPaths.BAND.Width, width, top, thick, L.band, true),
									L.band
								),
								mid,
								hw + 1
							)
						end
						local s0, s1 = t0 + bw, t1 - ((k + 1 < #cuts) and HubPaths.BAND.Width / 2 or 0)
						if s1 - s0 > 0.05 then
							local mid = a + dir * ((s0 + s1) / 2)
							collide(
								flat(planBox(c, name(), mid, dir, s1 - s0, width, top, thick, look, true), look),
								mid,
								math.sqrt(hw * hw + ((s1 - s0) / 2) ^ 2)
							)
						end
					end
				end
				walked += len
			end
		end
		-- round joints at every corner and both ends (capsule polylines)
		for _, p in pts do
			if keep(p, hw) then
				collide(flat(disc(c, name(), p, hw, top, thick, look, true), look), p, hw)
			end
		end
	end
	for _, plaza in data.Plazas or {} do
		c.Feature, c.Kind = plaza.Name, plaza.Kind
		local p, r = plaza.Centre, plaza.Radius
		local whole = typeof(p) == "Vector2" and type(r) == "number" and laneDist(p) > r + HubPaths.LANE_GAP
		for k = 0, 23 do
			local q = whole and p + Vector2.new(math.cos(k * math.pi / 12), math.sin(k * math.pi / 12)) * r
			whole = whole and areaOk(q, 0) and true or false
		end
		if typeof(p) == "Vector2" and type(r) == "number" and not whole then
			-- crossing the rim, the court, the pond or the lane: strips cut round them, no band
			stripFill(("Plaza_%s"):format(tostring(plaza.Name)), function(o, dir)
				local d = o - p
				local along = d:Dot(dir)
				local off2 = d:Dot(d) - along * along
				if off2 >= r * r then
					return 0, -1
				end
				local h = math.sqrt(r * r - off2)
				return -along - h, -along + h
			end, Vector2.xAxis, p.Y - r, p.Y + r, HubPaths.TOP + HubPaths.LIFT.plaza, L.plaza)
		elseif whole then
			local look = L.plaza
			local top = HubPaths.TOP + HubPaths.LIFT.plaza
			local band = plaza.Band and (type(plaza.Band) == "number" and plaza.Band or HubPaths.BAND.Plaza) or 0
			local inner = math.max(r - band, 0.5)
			collide(
				flat(disc(c, ("Plaza_%s"):format(tostring(plaza.Name)), p, inner, top, thick, look, true), look),
				p,
				inner
			)
			if band > 0 then
				-- the band ring round the edge, in segments that meet the inner disc
				local segs = math.clamp(math.ceil(2 * math.pi * r / 8), 8, 24)
				local rm = (inner + r) / 2
				for k = 1, segs do
					local ang = (k - 0.5) / segs * 2 * math.pi
					local u = Vector2.new(math.cos(ang), math.sin(ang))
					local m = p + u * rm
					local len = 2 * r * math.tan(math.pi / segs)
					collide(
						flat(
							planBox(
								c,
								("Plaza_%s_Band_%d"):format(tostring(plaza.Name), k),
								m,
								Vector2.new(-u.Y, u.X),
								len,
								r - inner,
								top,
								thick,
								L.band,
								true
							),
							L.band
						),
						m,
						len / 2 + band
					)
				end
			end
		end
	end
	for _, poly in data.Polys or {} do
		c.Feature, c.Kind = poly.Name, poly.Kind
		local pts = poly.Points or {}
		if #pts >= 3 then
			local kind = poly.Kind == "plaza" and "plaza" or "main"
			local look = L[kind]
			local top = HubPaths.TOP + HubPaths.LIFT.poly
			local name = ("Poly_%s"):format(tostring(poly.Name))
			local m, dir, len, wid = rectangle(pts)
			local whole = m ~= nil and rectClear(m, dir, len, wid)
			for i = 1, whole and #pts or 0 do
				local e0, e1 = pts[i], pts[i % #pts + 1]
				for f = 0, 1, 0.1 do
					whole = whole and areaOk(e0:Lerp(e1, f), 0)
				end
			end
			if whole then
				collide(
					flat(planBox(c, name, m, dir, len, wid, top, thick, look, true), look),
					m,
					math.sqrt(len * len + wid * wid) / 2
				)
			else
				-- strips along the polygon's longest edge, each cut to the polygon (the narrowest of its two edges and its
				-- middle) and round the lane, the court, the pond and the rim
				dir = nil
				local longest = 0
				for i = 1, #pts do
					local e = pts[i % #pts + 1] - pts[i]
					if e.Magnitude > longest then
						longest, dir = e.Magnitude, e.Unit
					end
				end
				local across = Vector2.new(-dir.Y, dir.X)
				local v0, v1 = math.huge, -math.huge
				for _, q in pts do
					v0, v1 = math.min(v0, q:Dot(across)), math.max(v1, q:Dot(across))
				end
				stripFill(name, function(o, d)
					return lineSpan(pts, o, d)
				end, dir, v0, v1, top, look)
			end
		end
	end
	for _, ring in data.Rings or {} do
		c.Feature, c.Kind = ring.Name, ring.Kind
		local p, r0, r1 = ring.Centre, ring.R0, ring.R1
		if typeof(p) == "Vector2" and type(r0) == "number" and type(r1) == "number" and r1 > r0 then
			local look = L.court
			local top = HubPaths.TOP + HubPaths.LIFT.court
			local segs = math.clamp(math.ceil(2 * math.pi * r1 / 8), 16, 64)
			local rm = (r0 + r1) / 2
			local n = 0
			for k = 1, segs do
				local ang = (k - 0.5) / segs * 2 * math.pi
				local u = Vector2.new(math.cos(ang), math.sin(ang))
				local m = p + u * rm
				-- not where a poly paves it already (the court's approach through the main gate)
				local covered = false
				for _, poly in data.Polys or {} do
					if poly.Points and #poly.Points >= 3 and insidePoly(m, poly.Points) then
						covered = true
						break
					end
				end
				local len = 2 * r1 * math.tan(math.pi / segs)
				local tangent = Vector2.new(-u.Y, u.X)
				-- nor over the court's stairs, nor on the runner lane
				if court and not covered then
					local toSpawn = (-court).Unit
					local side = Vector2.new(-toSpawn.Y, toSpawn.X)
					for _, sx in { -1, 1 } do
						for _, sy in { -1, 1 } do
							local q = m + tangent * (sx * len / 2) + u * (sy * (r1 - r0) / 2) - court
							local ahead = q:Dot(toSpawn)
							if ahead > 30 and ahead < HubPaths.COURT_CUT + 0.5 and math.abs(q:Dot(side)) < 26 then
								covered = true
							end
						end
					end
				end
				if not covered and rimOk(m, HubPaths.RIM_MARGIN) and rectClear(m, tangent, len, r1 - r0) then
					n += 1
					collide(
						flat(
							planBox(
								c,
								("Ring_%s_%d"):format(tostring(ring.Name), n),
								m,
								Vector2.new(-u.Y, u.X),
								len,
								r1 - r0,
								top,
								thick,
								look,
								true
							),
							look
						),
						m,
						len / 2 + (r1 - r0) / 2
					)
				end
			end
		end
	end
end

-- The kerbs: stone edging along the paving's outer edge (the union's boundary), never colliding, off the court's coping, the
-- pond's rim stones, the runner lane and the rim
local function kerbs(c, data, laneDist)
	local K = type(data.Kerb) == "table" and data.Kerb or {}
	local height, width = K.Height or HubPaths.KERB.Height, K.Width or HubPaths.KERB.Width
	local list = shapes(data)
	local court = HubLayout.Positions.AltarCourt
	local pondShape = HubLayout.PondShape(data.Pond)
	local colour = KERB[c.W]
	local function allowed(q)
		if not rimOk(q, 0.5) then
			return false
		end
		if court and (q - court).Magnitude < HubPaths.COURT_CUT + 1.2 then
			return false
		end
		if HubLayout.InPond(pondShape, q, 1.5) then
			return false
		end
		return laneDist(q) > 1.6
	end
	-- an edge sample: on the boundary when just outside it nothing else is paved
	local function onEdge(q, normal)
		return allowed(q) and union(list, q + normal * 0.4) > 0.15
	end
	local counts = {}
	local function kerb(owner, a, b, normal)
		local len = (b - a).Magnitude
		if len < 0.3 then
			return
		end
		counts[owner] = (counts[owner] or 0) + 1
		local mid = (a + b) / 2 + normal * (width / 2)
		local bottom = HubPaths.TOP - 0.2
		local top = HubPaths.TOP + height
		local at = loc(c, mid, (top + bottom) / 2)
		local dir = (b - a).Unit
		local part = newPart(
			c,
			"Part",
			("Kerb_%s_%d"):format(tostring(owner), counts[owner]),
			Vector3.new(width, top - bottom, len + 0.1),
			CFrame.lookAt(at, at + Vector3.new(dir.X, 0, dir.Y)),
			colour,
			Enum.Material.Slate,
			false
		)
		part.CastShadow = false
		part.CanQuery = false
	end
	-- a straight edge a -> b with its outward normal: runs of edge samples, one kerb each
	local STEP = 2
	local function straight(owner, a, b, normal)
		local len = (b - a).Magnitude
		if len < 0.5 then
			return
		end
		local dir = (b - a).Unit
		local n = math.max(1, math.ceil(len / STEP))
		local from = nil
		for k = 0, n do
			local q = a + dir * (len * k / n)
			local ok = onEdge(q, normal)
			if ok and not from then
				from = q
			elseif not ok and from then
				kerb(owner, from, a + dir * (len * (k - 1) / n), normal)
				from = nil
			end
		end
		if from then
			kerb(owner, from, b, normal)
		end
	end
	-- a circle's edge (centre p, radius r, outward), chord kerbs between edge samples
	local function circle(owner, p, r, sign)
		local n = math.clamp(math.ceil(2 * math.pi * r / HubPaths.KERB_CHORD), 8, 48)
		local prev, prevOk = nil, false
		for k = 0, n do
			local ang = k / n * 2 * math.pi
			local u = Vector2.new(math.cos(ang), math.sin(ang))
			local q = p + u * r
			local ok = onEdge(q, u * sign)
			if ok and prevOk then
				local mid = ((prev + q) / 2 - p).Unit * sign
				kerb(owner, prev, q, mid)
			end
			prev, prevOk = q, ok
		end
	end
	for _, path in data.Paths or {} do
		local pts, hw = path.Points or {}, (path.Width or 6) / 2
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			if (b - a).Magnitude > 0.05 then
				local dir = (b - a).Unit
				local nrm = Vector2.new(-dir.Y, dir.X)
				straight(path.Name, a + nrm * hw, b + nrm * hw, nrm)
				straight(path.Name, b - nrm * hw, a - nrm * hw, -nrm)
			end
		end
		for _, p in pts do
			circle(path.Name, p, hw, 1)
		end
	end
	for _, plaza in data.Plazas or {} do
		if typeof(plaza.Centre) == "Vector2" and type(plaza.Radius) == "number" then
			circle(plaza.Name, plaza.Centre, plaza.Radius, 1)
		end
	end
	for _, poly in data.Polys or {} do
		local pts = poly.Points or {}
		if #pts >= 3 then
			local ccw = polyArea(pts) > 0
			for i = 1, #pts do
				local a, b = pts[i], pts[i % #pts + 1]
				if (b - a).Magnitude > 0.05 then
					local dir = (b - a).Unit
					-- outward: right of the edge when the points run counter-clockwise (x, z plan)
					local nrm = ccw and Vector2.new(dir.Y, -dir.X) or Vector2.new(-dir.Y, dir.X)
					straight(poly.Name, a, b, nrm)
				end
			end
		end
	end
	-- the court walk is edged by the court's coping and the gate ring's wall: no kerb of its own
end

-- Terraces: a planted fill (grass), stone retaining walls round it, steps (Stair parts) down to the path
local function terraces(c, data, parent, laneDist)
	local model = Instance.new("Model")
	model.Name = "HubTerraces"
	local w = c.W
	local grass = {}
	for _, g in type(data.Ground) == "table" and type(data.Ground.Grass) == "table" and data.Ground.Grass or {} do
		if typeof(g) == "Color3" and g.G > g.R and g.G > g.B then
			table.insert(grass, g)
		end
	end
	for ti, t in data.Terraces or {} do
		local pts = t.Points or {}
		if #pts >= 3 and type(t.Top) == "number" then
			local m = Instance.new("Model")
			m.Name = tostring(t.Name or ("Terrace" .. ti))
			local tc = ctx(m, c.Frame, c.C)
			tc.W = w
			local top = t.Top
			local bottom = HubPaths.TOP - 0.3
			local colour = grass[(ti - 1) % math.max(#grass, 1) + 1] -- the greens of Ground.Grass
			colour = typeof(colour) == "Color3" and colour or GRASS
			local fillLook = { Color = colour, Material = Enum.Material.Grass }
			-- the wall's outline: the data polygon (its outer face) taken every few points, about WALL_SEGMENTS chords; the
			-- wall stands inside each chord, the fill inside the wall
			local cen = centroid(pts)
			local stride = math.max(1, math.floor(#pts / HubPaths.WALL_SEGMENTS))
			local outline = {}
			for i = 1, #pts, stride do
				table.insert(outline, pts[i])
			end
			local rMin, rMax, rSum = math.huge, 0, 0
			for _, q in pts do
				local r = (q - cen).Magnitude
				rMin, rMax, rSum = math.min(rMin, r), math.max(rMax, r), rSum + r
			end
			local round = rMax - rMin <= 0.1 * (rSum / #pts)
			-- the fill: one cylinder for a round terrace whose box stays off the lane (the lane test reads a part's box),
			-- else strips FILL_STRIP wide, each the polygon's narrowest span over its width (the wall covers the ends)
			local inset = 0.9
			local chordIn = rMin * math.cos(math.pi / #outline) - inset + 0.05
			if round and laneDist(cen) > chordIn * math.sqrt(2) + 1.6 then
				local fill = disc(tc, "Fill", cen, chordIn, top, top - bottom, fillLook, true)
				fill.CastShadow = false
			else
				local v0, v1 = math.huge, -math.huge
				for _, q in pts do
					v0, v1 = math.min(v0, q.Y), math.max(v1, q.Y)
				end
				local strips = math.max(1, math.ceil((v1 - v0) / HubPaths.FILL_STRIP))
				for k = 0, strips - 1 do
					local s0, s1 = v0 + (v1 - v0) * k / strips, v0 + (v1 - v0) * (k + 1) / strips
					local lo, hi = -math.huge, math.huge
					for _, sv in { s0 + 0.02, (s0 + s1) / 2, s1 - 0.02 } do
						local l0, l1 = lineSpan(pts, Vector2.yAxis * sv, Vector2.xAxis)
						lo, hi = math.max(lo, l0), math.min(hi, l1)
					end
					if hi - lo > 0.2 then
						planBox(
							tc,
							"Fill",
							Vector2.new((lo + hi) / 2, (s0 + s1) / 2),
							Vector2.xAxis,
							hi - lo,
							s1 - s0 + 0.02,
							top,
							top - bottom,
							fillLook,
							true
						).CastShadow =
							false
					end
				end
			end
			-- the retaining wall: one stone box per chord, inside it (the data points are the wall's outer face), a hair over
			-- the fill's top (the coping)
			local ccw = polyArea(outline) > 0
			for i = 1, #outline do
				local a, b = outline[i], outline[i % #outline + 1]
				local len = (b - a).Magnitude
				if len > 0.05 then
					local dir = (b - a).Unit
					local nrm = ccw and Vector2.new(dir.Y, -dir.X) or Vector2.new(-dir.Y, dir.X)
					local wall = planBox(
						tc,
						"Wall",
						(a + b) / 2 - nrm * (inset / 2),
						dir,
						len + 0.4,
						inset,
						top + 0.15,
						top + 0.15 - bottom,
						{ Color = WALL[w], Material = Enum.Material.Slate },
						true
					)
					wall.CastShadow = true
				end
			end
			-- steps from the terrace's edge (From) out to the path (To), none rising more than STEP_RISE
			for _, s in t.Steps or {} do
				if typeof(s.From) == "Vector2" and typeof(s.To) == "Vector2" and (s.To - s.From).Magnitude > 0.3 then
					-- from the end at the terrace (the nearer its centre) down to the path, Count steps (none rising more
					-- than STEP_RISE)
					local hi, lo = s.From, s.To
					if (s.To - cen).Magnitude < (s.From - cen).Magnitude then
						hi, lo = s.To, s.From
					end
					local rise = top - HubPaths.TOP
					local n = math.max(1, math.ceil(rise / HubPaths.STEP_RISE - 1e-6))
					if type(s.Count) == "number" and s.Count >= n then
						n = math.floor(s.Count)
					end
					local run = (lo - hi).Magnitude / n
					local dir = (lo - hi).Unit
					for k = 0, n - 1 do
						local stepTop = top - rise * k / n
						local mid = hi + dir * (run * (k + 0.5))
						planBox(
							tc,
							"Stair",
							mid,
							dir,
							run + 0.05,
							s.Width or 5,
							stepTop,
							stepTop - (HubPaths.TOP - 0.2),
							{ Color = KERB[w], Material = Enum.Material.Slate },
							true
						).CastShadow =
							false
					end
				end
			end
			local root = Instance.new("Part")
			root.Name = "Root"
			root.Anchored = true
			root.CanCollide = false
			root.CanTouch = false
			root.CanQuery = false
			root.Transparency = 1
			root.Size = Vector3.one
			root.CFrame = c.Frame * CFrame.new(loc(c, cen, top - 0.5)) -- inside the fill: the body top stays the data Top
			root.Parent = m
			m.PrimaryPart = root
			m:SetAttribute("Top", top)
			m.Parent = model
		end
	end
	model.Parent = parent
	return model
end

-- The koi pond: a sunken bed, a walkable water surface just under the floor, rim stones and the red arched bridge
local function koiPond(c, data, parent, dressingHasBridge)
	local pond = data.Pond
	if not HubLayout.PondShape(pond) then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "KoiPond"
	local pc = ctx(model, c.Frame, c.C)
	pc.W = c.W
	local shape = HubLayout.PondShape(pond)
	local depth = pond.Depth or 1.7
	local waterY = type(pond.WaterY) == "number" and pond.WaterY or HubPaths.TOP - 0.35
	-- bed and water: strips a stud wide along the ellipse's long axis, out to the floor's cut (SpawnArea.FLOOR.PondCut 0.5)
	local long, short = shape.A, shape.B
	local la, lb = shape.a, shape.b
	if lb > la then
		long, short, la, lb = shape.B, shape.A, shape.b, shape.a
	end
	local grow = 0.6
	local half = lb + grow
	local strips = math.max(1, math.ceil(2 * half / HubPaths.FILL_STRIP))
	for k = 0, strips - 1 do
		local s0, s1 = -half + 2 * half * k / strips, -half + 2 * half * (k + 1) / strips
		local lo, hi = math.huge, -math.huge
		for _, sv in { s0, (s0 + s1) / 2, s1 } do
			local t0, t1 = HubLayout.PondChord(shape, shape.C + short * sv, long, grow)
			if t0 then
				lo, hi = math.min(lo, t0), math.max(hi, t1)
			end
		end
		if hi > lo then
			local mid = shape.C + short * ((s0 + s1) / 2) + long * ((lo + hi) / 2)
			planBox(
				pc,
				"PondBed",
				mid,
				long,
				hi - lo,
				s1 - s0 + 0.02,
				HubPaths.TOP - depth,
				1,
				{ Color = BED, Material = Enum.Material.Slate },
				true
			).CastShadow =
				false
			-- the surface at WaterY, see-through; a runner wades in (the bed collides) and steps or jumps out
			local water = planBox(
				pc,
				"PondWater",
				mid,
				long,
				hi - lo,
				s1 - s0,
				waterY,
				0.2,
				{ Color = WATER[c.W], Material = Enum.Material.Glass },
				false
			)
			water.Transparency = 0.35
			water.CastShadow = false
			water.CanQuery = false
		end
	end
	-- rim stones round the ellipse, just outside the floor's cut
	local n = math.clamp(math.ceil(2 * math.pi * math.max(la, lb) / 3.5), 12, 32)
	local function rimAt(ang)
		return shape.C + shape.A * ((shape.a + 1.1) * math.cos(ang)) + shape.B * ((shape.b + 1.1) * math.sin(ang))
	end
	for k = 1, n do
		local a0, a1 = (k - 1) / n * 2 * math.pi, k / n * 2 * math.pi
		local p0, p1 = rimAt(a0), rimAt(a1)
		local stone = planBox(
			pc,
			"PondRim",
			(p0 + p1) / 2,
			(p1 - p0).Unit,
			(p1 - p0).Magnitude + 0.2,
			1.2,
			HubPaths.TOP + 0.25,
			0.6,
			{ Color = ROCK, Material = Enum.Material.Rock },
			false
		)
		stone.CastShadow = false
	end
	local b = pond.Bridge
	if type(b) == "table" and typeof(b.From) == "Vector2" and typeof(b.To) == "Vector2" then
		local width = b.Width or 5
		local len = (b.To - b.From).Magnitude
		local dir = (b.To - b.From).Unit
		local rise = math.clamp(len / 7, 1.2, 2.2) -- the arch's crown over the floor (draft 2.2 over a 22-stud span)
		local segs = 8
		local function at(s)
			local t = s / segs
			local p = b.From + dir * (len * t)
			return Vector3.new(p.X + c.C.X, HubPaths.TOP + 0.35 + rise * math.sin(math.pi * t), p.Y + c.C.Y)
		end
		for k = 0, segs - 1 do
			local p0, p1 = at(k), at(k + 1)
			local mid = (p0 + p1) / 2 - Vector3.new(0, 0.175, 0)
			local deck = newPart(
				pc,
				"Part",
				"BridgeDeck",
				Vector3.new(width, 0.35, (p1 - p0).Magnitude + 0.15),
				CFrame.lookAt(mid, mid + (p1 - p0)),
				PLANK,
				Enum.Material.WoodPlanks,
				true
			)
			if dressingHasBridge then
				deck.Transparency = 1 -- the bridge mesh shows; the deck is its collision
				deck.CastShadow = false
			else
				for _, side in { -1, 1 } do
					local rail = newPart(
						pc,
						"Part",
						"BridgeRail",
						Vector3.new(0.3, 0.3, (p1 - p0).Magnitude + 0.1),
						CFrame.lookAt(mid, mid + (p1 - p0)) * CFrame.new(side * (width / 2 + 0.1), 1.4, 0),
						VERMILION,
						Enum.Material.SmoothPlastic,
						false
					)
					rail.CastShadow = false
					if k % 2 == 0 then
						newPart(
							pc,
							"Part",
							"BridgePost",
							Vector3.new(0.35, 1.6, 0.35),
							CFrame.new(p0)
								* CFrame.new(
									Vector3.new(-dir.Y, 0, dir.X) * (side * (width / 2 + 0.1)) + Vector3.new(0, 0.6, 0)
								),
							VERMILION,
							Enum.Material.SmoothPlastic,
							false
						)
					end
				end
			end
		end
	end
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.Transparency = 1
	root.Size = Vector3.one
	root.CFrame = c.Frame * CFrame.new(loc(c, pond.Centre, HubPaths.TOP))
	root.Parent = model
	model.PrimaryPart = root
	model.Parent = parent
	return model
end

-- Does the world's dressing carry a bridge mesh (Shared/HubDressing Placements key with "Bridge")?
local function dressingBridge()
	local m = Shared:FindFirstChild("HubDressing")
	local ok, t = pcall(function()
		return m and require(m)
	end)
	for key, list in (ok and type(t) == "table" and type(t.Placements) == "table") and t.Placements or {} do
		if string.find(key, "Bridge", 1, true) and type(list) == "table" and #list > 0 then
			return true
		end
	end
	return false
end

-- Builds the paths, terraces and pond into `area` (the SpawnArea model) in `frame` (SpawnArea.Base), the spawn at hub-local
-- `centre` (SpawnArea.CENTRE). No HubRemodel for this world: nothing is built. Returns the HubPaths folder or nil.
function HubPaths.Build(area, frame, centre, dataOrNil)
	local data = dataOrNil or HubPaths.Data()
	if not data then
		return nil
	end
	local laneDist, lanePts = laneDistFn()
	local folder = Instance.new("Folder")
	folder.Name = HubPaths.FOLDER
	local c = ctx(folder, frame, centre)
	local ok, err = pcall(function()
		paving(c, data, laneDist, lanePts)
		c.Feature, c.Kind = nil, nil
		kerbs(c, data, laneDist)
	end)
	if not ok then
		warn("[HubPaths] paving: " .. tostring(err))
	end
	folder.Parent = area
	local ok2, err2 = pcall(function()
		terraces(c, data, area, laneDist)
		koiPond(c, data, area, dressingBridge())
	end)
	if not ok2 then
		warn("[HubPaths] garden: " .. tostring(err2))
	end
	-- the parts it built (HubPaths, HubTerraces, KoiPond), for the budget
	local count = 0
	for _, name in { HubPaths.FOLDER, "HubTerraces", "KoiPond" } do
		local node = area:FindFirstChild(name)
		for _, d in node and node:GetDescendants() or {} do
			if d:IsA("BasePart") or d.ClassName == "WedgePart" then
				count += 1
			end
		end
	end
	folder:SetAttribute("Parts", count)
	return folder
end

return HubPaths
