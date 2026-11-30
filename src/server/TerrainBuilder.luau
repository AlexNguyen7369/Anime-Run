--!nonstrict
-- Writes the world's terrain from Shared/TerrainShape at every server start (docs/BIOME_ENVIRONMENT_SPEC.md 3.1).
-- Deterministic, in CHUNK x CHUNK chunks with one task.wait() each, the plaza and Track 1 first, then outward. A chunk
-- wholly past the skirt of every road (and clear of every shaped feature) is not written (audit PERF-03); a chunk that
-- runs long yields between its column rows too, so no step runs past STEP_MAX (TerrainMaxStep, TerrainBuildSeconds).
-- Publishes ReplicatedStorage TerrainProgress (0-1) and TerrainReady = true. On success the safety baseplate drops
-- to BASEPLATE_TOP and turns invisible and the track Ground tiles stop rendering and colliding (spec 2.4); on a
-- failure both stay as they are.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local TerrainShape = require(ReplicatedStorage:WaitForChild("Shared").TerrainShape)

local TerrainBuilder = {}
TerrainBuilder.CHUNK = 256 -- placeholder: studs per chunk side
TerrainBuilder.BASEPLATE_TOP = -60 -- placeholder: below the deepest terrain floor
-- placeholder: a chunk yields between column rows once its step has run this long, so a step stays under the 0.05 s
-- budget (owner 2026-11-30) by at most one row of work; on a fast server a chunk is one step, as before
TerrainBuilder.SLICE = 0.03
-- voxel resolution and LIFT (placeholder) live in Shared/TerrainShape (VOXEL_RES, VOXEL_LIFT, Voxel), shared with the
-- biome harness: the smooth-terrain mesher draws a column's surface LIFT above `voxel bottom + occupancy * RES`, so
-- occupancy is written LIFT lower and the corridor shows 2 studs under the road top (road top 1, corridor -1)
local RES = TerrainShape.VOXEL_RES
TerrainBuilder.LIFT = TerrainShape.VOXEL_LIFT
local M = Enum.Material

-- Spec 3.4 palette (global per material; colours are placeholders). Water colour is set per zone on the client.
TerrainBuilder.PALETTE = {
	[M.Grass] = "5DA04A",
	[M.LeafyGrass] = "3FB59A",
	[M.Ground] = "A07B52",
	[M.Mud] = "2A2440",
	[M.Slate] = "2E2A3E",
	[M.Rock] = "8A6E52", -- owner 2026-10-31: warm brown stone (was 7C8C99, read blue; 9C8F7E too light for the texture)
	[M.Sandstone] = "B8834F",
	[M.Sand] = "F3E2B3",
	[M.Salt] = "F2F2EE",
	[M.Limestone] = "DADAD2",
	[M.Basalt] = "2E2E3A",
	[M.Cobblestone] = "9E9E9E",
	[M.Asphalt] = "1C1828",
	[M.Concrete] = "6B6B78",
	[M.Pavement] = "E6E9EE",
	[M.Snow] = "FFFFFF",
	[M.CrackedLava] = "FF6A1A", -- owner redesign 2026-10-31, spec 3.4 (placeholder)
}

-- One chunk: heights first (for min / max and slope), then the shaped layer with WriteVoxels and the floor below
-- it with one FillBlock. `slice()` runs after each row of columns (it may yield; the voxels do not depend on it).
local function writeChunk(terrain, cx, cz, slice)
	local n = TerrainBuilder.CHUNK // RES
	local h, water, mat, cliff, limit = table.create(n * n), {}, table.create(n * n), {}, {}
	local holeLo, holeHi = {}, {} -- tunnel hollows (spec 3.5): no voxel from lo up to hi
	local lo, hi = math.huge, -math.huge
	for i = 1, n do
		local x = cx + (i - 0.5) * RES
		for k = 1, n do
			local z = cz + (k - 0.5) * RES
			local idx = (i - 1) * n + k
			local y, w, m, c, l, tlo, thi = TerrainShape.Column(x, z)
			h[idx], water[idx], mat[idx], cliff[idx], limit[idx] = y, w, m, c, l
			holeLo[idx], holeHi[idx] = tlo, thi
			-- fw9 (root cause of corridor_clear_7 in the first bend): the hollow floor too, or a chunk whose every
			-- column lies under the tunnel earth starts its voxels above the hollow and the Rock FillBlock below fills it
			lo = math.min(lo, tlo or y)
			hi = math.max(hi, w or y)
		end
		slice()
	end
	local y0 = math.floor(lo / RES) * RES - RES -- one full voxel below the lowest surface
	local y1 = math.ceil(hi / RES) * RES
	local ny = (y1 - y0) // RES
	local mats, occ = table.create(n), table.create(n)
	for i = 1, n do
		local mi, oi = table.create(ny), table.create(ny)
		for j = 1, ny do
			mi[j], oi[j] = table.create(n), table.create(n)
		end
		for k = 1, n do
			local idx = (i - 1) * n + k
			local y, w = h[idx], water[idx]
			local m = mat[idx]
			if cliff[idx] then
				local ia, ib = math.max(1, i - 1), math.min(n, i + 1)
				local ka, kb = math.max(1, k - 1), math.min(n, k + 1)
				local slope = math.max(
					math.abs(h[(ib - 1) * n + k] - h[(ia - 1) * n + k]) / ((ib - ia) * RES),
					math.abs(h[(i - 1) * n + kb] - h[(i - 1) * n + ka]) / ((kb - ka) * RES)
				)
				if slope > limit[idx] then
					m = cliff[idx]
				end
			end
			local tlo, thi = holeLo[idx], holeHi[idx]
			for j = 1, ny do
				local kind, o = TerrainShape.Voxel(y, w, tlo, thi, y0 + (j - 1) * RES)
				mi[j][k], oi[j][k] = kind == "Ground" and m or kind == "Water" and M.Water or M.Air, o
			end
		end
		mats[i], occ[i] = mi, oi
		slice()
	end
	local size = TerrainBuilder.CHUNK
	terrain:WriteVoxels(Region3.new(Vector3.new(cx, y0, cz), Vector3.new(cx + size, y1, cz + size)), RES, mats, occ)
	local floor = math.min(TerrainShape.FLOOR, y0 - 2 * RES)
	if y0 > floor then
		terrain:FillBlock(
			CFrame.new(cx + size / 2, (floor + y0) / 2, cz + size / 2),
			Vector3.new(size, y0 - floor, size),
			M.Rock
		)
	end
end

-- `keep`: optional test on a Ground tile; only passing tiles clear (near-ready clears the plaza and Track 1 first). The
-- baseplate always goes: its tiles are up to 2048 studs, and the raised plate would show over the plaza.
local function finish(trackModels, baseplate, keep)
	for _, tile in baseplate and baseplate:GetDescendants() or {} do
		if tile:IsA("BasePart") then
			tile.Position =
				Vector3.new(tile.Position.X, TerrainBuilder.BASEPLATE_TOP - tile.Size.Y / 2, tile.Position.Z)
			tile.Transparency = 1
			tile.CanCollide = true
		elseif tile:IsA("Decal") then
			-- a Texture or Decal on the authored Baseplate still draws on an invisible part (a Studio template
			-- baseplate carries its grid Texture): it showed wherever no terrain covers the plate (spec 2.4)
			tile.Transparency = 1
		end
	end
	for _, model in trackModels do
		for _, tile in model:GetChildren() do
			if tile.Name == "Ground" and tile:IsA("BasePart") and (not keep or keep(tile)) then
				tile.Transparency = 1
				tile.CanCollide = false
				tile.CanQuery = false
			end
		end
	end
end

-- The loading screen may let players in; TerrainNearReadyAt = os.clock() of the first time (Server/ServerTest/TrackLoadTests)
local function nearReady()
	if not ReplicatedStorage:GetAttribute("TerrainNearReady") then
		ReplicatedStorage:SetAttribute("TerrainNearReadyAt", os.clock())
	end
	ReplicatedStorage:SetAttribute("TerrainNearReady", true)
end

-- Studs from a road's centre line (a ZonePolyline point) within which a chunk's centre keeps the chunk: the skirt, the
-- road half-width and clearance, the polyline step and the chunk's half-diagonal (audit PERF-03, biome harness TERRAIN).
-- Every column of a chunk past it lies more than SKIRT + 40 past the nearest road: only floor nobody sees.
local function reach()
	return TerrainShape.SKIRT + 40 + TerrainShape.POLY_STEP + math.floor(TerrainBuilder.CHUNK * math.sqrt(2) / 2)
end

-- Every chunk Build writes, in write order: { X, Z (min corner, studs), Size }. The CHUNK grid over TerrainShape.Box(),
-- minus each chunk whose centre lies past reach() of every road and that no shaped feature reaches
-- (TerrainShape.FeatureIn); the plaza (zone 0) and Track 1 first, then zones outward, nearest first within a zone.
-- Call after TerrainShape.Prepare (and the pads).
function TerrainBuilder.Chunks()
	local box, size = TerrainShape.Box(), TerrainBuilder.CHUNK
	local ix0, iz0 = math.floor(box.Min.X / size), math.floor(box.Min.Y / size)
	local nx, nz = math.floor(box.Max.X / size) - ix0 + 1, math.floor(box.Max.Y / size) - iz0 + 1
	-- near[i * nz + k]: chunk (ix0 + i, iz0 + k) has its centre within reach of some polyline point
	local near, r = {}, reach()
	local span = math.ceil(r / size)
	for n = 1, 255 do
		local line = TerrainShape.ZonePolyline(n)
		for x, z in string.gmatch(line or "", "([-%d%.]+),([-%d%.]+)") do
			local px, pz = tonumber(x), tonumber(z)
			local ci, ck = math.floor(px / size) - ix0, math.floor(pz / size) - iz0
			for i = math.max(0, ci - span), math.min(nx - 1, ci + span) do
				local dx = (ix0 + i + 0.5) * size - px
				for k = math.max(0, ck - span), math.min(nz - 1, ck + span) do
					local dz = (iz0 + k + 0.5) * size - pz
					if dx * dx + dz * dz <= r * r then
						near[i * nz + k] = true
					end
				end
			end
		end
	end
	local chunks = {}
	for i = 0, nx - 1 do
		local cx = (ix0 + i) * size
		for k = 0, nz - 1 do
			local cz = (iz0 + k) * size
			if near[i * nz + k] or TerrainShape.FeatureIn(cx, cz, cx + size, cz + size) then
				local mx, mz = cx + size / 2, cz + size / 2
				local key = TerrainShape.Zone(mx, mz) * 1e7 + math.sqrt(mx * mx + mz * mz)
				table.insert(chunks, { X = cx, Z = cz, Size = size, Key = key })
			end
		end
	end
	table.sort(chunks, function(a, b)
		return a.Key < b.Key
	end)
	return chunks
end

-- Call after TerrainShape.Prepare (task.spawn it: it yields once per chunk, and between rows of a long chunk)
function TerrainBuilder.Build(trackModels, baseplate)
	local t0 = os.clock()
	local terrain = Workspace.Terrain
	ReplicatedStorage:SetAttribute("TerrainReady", false)
	ReplicatedStorage:SetAttribute("TerrainProgress", 0)
	ReplicatedStorage:SetAttribute("TerrainNearReady", false)
	-- the longest run between two yields (TerrainMaxStep), from the start of each step
	local stepAt, maxStep = t0, 0
	local function yield()
		maxStep = math.max(maxStep, os.clock() - stepAt)
		task.wait()
		stepAt = os.clock()
	end
	local function slice()
		if os.clock() - stepAt >= TerrainBuilder.SLICE then
			yield()
		end
	end
	local ok, err = pcall(function()
		terrain:Clear() -- no terrain is saved in the place (spec 3.1)
		for material, hex in TerrainBuilder.PALETTE do
			terrain:SetMaterialColor(material, Color3.fromHex(hex))
		end
		local chunks = TerrainBuilder.Chunks()
		for i, c in chunks do
			-- The plaza and Track 1 are built: the loading screen need not wait for the far biomes (design doc 4.24)
			if c.Key >= 2e7 and not ReplicatedStorage:GetAttribute("TerrainNearReady") then
				-- The player is about to see this area: its stand-in ground must go now, not at the end.
				-- shortcut: Ground tiles are judged by their centre and reach 2048 studs, so on a fresh server, for up to
				-- about 25 s, a cleared tile can open a gap over unwritten far land and a far tile can cover near land. Off the
				-- road and cosmetic; clear by chunk as it is written if anyone reports it.
				finish(trackModels, baseplate, function(tile)
					return TerrainShape.Zone(tile.Position.X, tile.Position.Z) <= 1
				end)
				nearReady()
			end
			writeChunk(terrain, c.X, c.Z, slice)
			ReplicatedStorage:SetAttribute("TerrainProgress", i / #chunks)
			yield()
		end
		return #chunks
	end)
	if not ok then
		warn("[TERRAIN] build failed, far stand-in ground kept: " .. tostring(err))
		nearReady() -- nothing more is coming: do not hold the loading screen
		return false
	end
	finish(trackModels, baseplate)
	local seconds = os.clock() - t0
	print(string.format("[TERRAIN] built in %.1fs, chunks=%d", seconds, err))
	ReplicatedStorage:SetAttribute("TerrainBuildSeconds", seconds)
	ReplicatedStorage:SetAttribute("TerrainMaxStep", math.max(maxStep, os.clock() - stepAt))
	nearReady()
	ReplicatedStorage:SetAttribute("TerrainReady", true)
	return true
end

return TerrainBuilder
