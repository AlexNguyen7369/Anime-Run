--!nonstrict
-- Biome harness (docs/BIOME_ENVIRONMENT_SPEC.md 3.2): runs the real TrackBuilder, BiomeThemes, BiomeDressing.Prune,
-- TerrainShape.Prepare and BiomeDressing.SnapToTerrain on the track chain in Lune, Instances from @lune/roblox.
-- Run from the repo root: `lune run tools/lune/biome_harness.luau`. Env: ROOT (repo root, default cwd), N (tracks,
-- default 10), WORLD=2 (World 2's tracks and themes), HUBONLY=1 (stop after the HUB CORRIDOR check), NOFIGHT=1 (no fight scenes, fw7), NOTUNNEL=1 (no biome has a Tunnel, fw8: the framework's identity
-- check), SIGNED=1 (every ledger row counts as reviewed), ONLY=1 (print every padded prop over 1 stud), NOMESH=1 (fallback parts instead of one part per mesh),
-- TUNNEL=1 (give Track 7 the spec 3.5 example Tunnel and a pinned test hero outside the bays, and check it: no terrain in the
-- box, ceiling >= 12 studs, every prop inside the walls or on a bay platform, pinned heroes in their bays, the gate
-- before the start portal).
-- Reports per track: padded / pinned props, gap > 1 stud against TerrainShape.Height and against the drawn voxel
-- surface (TerrainBuilder columns every 4 studs, bilinear between column centres), pinned heroes, and corridor cells
-- changed by the pads.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")
local R = require("@lune/roblox")
local ROOT = process.env.ROOT or process.cwd
local failed = false -- any printed FAIL line makes the process exit 1 at the end
-- PERF groups (docs/audit/2026-11-29/performance.md): the modules' task.wait calls, and the longest os.clock stretch
-- between two of them since `at` was last reset
local PERF_YIELDS = { n = 0, at = os.clock(), worst = 0 }
local rawPrint = print
print = function(...)
	-- audit 2026-11-29 T-29: every argument, not only the first (a FAIL printed as a later argument was missed)
	for i = 1, select("#", ...) do
		failed = failed or string.find(tostring((select(i, ...))), "FAIL", 1, true) ~= nil
	end
	rawPrint(...)
end

-- Model methods Lune lacks: bounding box oriented like the first part (props are yaw-only, all parts share it).
-- parts(prop): the BaseParts of a prop, the prop itself when it is a bare part (audit PERF-04: BiomeDressing unwraps a
-- one-part Model into its part), so every per-part check sees the same parts either way
local function parts(m)
	local o = m:IsA("BasePart") and { m } or {}
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(o, d)
		end
	end
	return o
end
local propParts = parts -- the same, for blocks where a local `parts` list shadows it (the tunnel checks)
R.implementMethod("Model", "GetBoundingBox", function(m)
	local ps = parts(m)
	local rot = ps[1] and ps[1].CFrame.Rotation or R.CFrame.identity
	local lo, hi = R.Vector3.new(math.huge, math.huge, math.huge), R.Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, p in ps do
		local h = p.Size / 2
		for _, s in
			{
				{ -1, -1, -1 },
				{ -1, -1, 1 },
				{ -1, 1, -1 },
				{ -1, 1, 1 },
				{ 1, -1, -1 },
				{ 1, -1, 1 },
				{ 1, 1, -1 },
				{ 1, 1, 1 },
			}
		do
			local w = p.CFrame:PointToWorldSpace(R.Vector3.new(h.X * s[1], h.Y * s[2], h.Z * s[3]))
			local l = rot:PointToObjectSpace(w)
			lo, hi = lo:Min(l), hi:Max(l)
		end
	end
	return R.CFrame.new(rot:PointToWorldSpace((lo + hi) / 2)) * rot, hi - lo
end)
for _, cls in { "Part", "WedgePart", "MeshPart", "TrussPart", "CornerWedgePart", "SpawnLocation", "Seat" } do
	pcall(R.implementProperty, cls, "Position", function(p)
		return p.CFrame.Position
	end, function(p, v)
		p.CFrame = p.CFrame.Rotation + v
	end)
end
local pivots = setmetatable({}, { __mode = "k" })
R.implementMethod("Model", "GetPivot", function(m)
	if not pivots[m] then
		local cf = m:GetBoundingBox()
		pivots[m] = cf
	end
	return pivots[m]
end)
R.implementMethod("Model", "PivotTo", function(m, to)
	local from = m:GetPivot()
	local delta = to * from:Inverse()
	for _, p in parts(m) do
		p.CFrame = delta * p.CFrame
		p.Position = p.CFrame.Position
	end
	pivots[m] = to
end)
-- PERF-04: a prop may be a bare BasePart. The engine's PVInstance methods on a part, which Lune lacks: GetPivot is
-- CFrame * PivotOffset and PivotTo moves the part so that holds. No GetBoundingBox: the engine has none on a part
-- (game code calling it must fail here too); tests use boxOf.
for _, cls in { "Part", "WedgePart", "MeshPart", "TrussPart", "CornerWedgePart", "SpawnLocation", "Seat" } do
	pcall(R.implementMethod, cls, "GetPivot", function(p)
		return p.CFrame * p.PivotOffset
	end)
	pcall(R.implementMethod, cls, "PivotTo", function(p, to)
		p.CFrame = to * p.PivotOffset:Inverse()
		p.Position = p.CFrame.Position -- Lune stores Position apart from CFrame
	end)
end
-- A prop's box: a Model's GetBoundingBox; a bare part's own CFrame and Size (what GetBoundingBox gave for the one-part
-- Model it was unwrapped from)
local function boxOf(prop)
	if prop:IsA("BasePart") then
		return prop.CFrame, prop.Size
	end
	return prop:GetBoundingBox()
end
-- A prop's direct child `name`; a bare part stands for its one child, named by its PartName attribute (PERF-04)
local function propChild(prop, name)
	if prop:IsA("BasePart") then
		return prop:GetAttribute("PartName") == name and prop or nil
	end
	return prop:FindFirstChild(name)
end

-- script tree over the filesystem
local cache = {}
local Node = {}
Node.__index = function(self, k)
	if Node[k] then
		return Node[k]
	end
	if k == "Parent" then
		return rawget(self, "_parent")
	end
	return self:FindFirstChild(k)
end
function Node.new(path, parent, name)
	return setmetatable({ _path = path, _parent = parent, Name = name, _kids = {} }, Node)
end
local TREE = {} -- path -> { [childName] = true } built eagerly (fs yields, metamethods cannot)
local FILES = {}
local function walk(dir)
	TREE[dir] = {}
	for _, f in fs.readDir(dir) do
		local p = dir .. "/" .. f
		if fs.isDir(p) then
			TREE[dir][f] = true
			walk(p)
		elseif f:match("%.luau$") and f ~= "init.luau" then
			TREE[dir][(f:gsub("%.luau$", ""))] = true
			FILES[dir .. "/" .. f:gsub("%.luau$", "")] = fs.readFile(p)
		elseif f == "init.luau" then
			FILES[dir] = fs.readFile(p)
		end
	end
end
walk(ROOT .. "/src/shared")
function Node:FindFirstChild(k)
	if self._kids[k] then
		return self._kids[k]
	end
	local t = TREE[self._path]
	if t and t[k] then
		self._kids[k] = Node.new(self._path .. "/" .. k, self, k)
		return self._kids[k]
	end
	return nil
end
function Node:WaitForChild(k)
	return assert(self:FindFirstChild(k), "no child " .. k .. " in " .. self._path)
end
function Node:IsA(c)
	return c == (FILES[self._path] and "ModuleScript" or "Folder") -- a directory without init.luau is a Folder
end
function Node:GetChildren()
	local o = {}
	for k in TREE[self._path] or {} do
		table.insert(o, self:FindFirstChild(k))
	end
	table.sort(o, function(a, b)
		return a.Name < b.Name
	end)
	return o
end
local tags = {}
local tagged = {} -- tag -> { [instance] = true }, for HasTag (BiomeDressing's PERF-04 unwrap keeps BiomeMesh props)
local CS = {
	AddTag = function(_, i, t)
		tags[t] = tags[t] or {}
		table.insert(tags[t], i)
		tagged[t] = tagged[t] or setmetatable({}, { __mode = "k" })
		tagged[t][i] = true
	end,
	HasTag = function(_, i, t)
		return tagged[t] ~= nil and tagged[t][i] == true
	end,
	GetTagged = function(_, t)
		return tags[t] or {}
	end,
}
local game = {
	GetService = function(_, s)
		if s == "CollectionService" then
			return CS
		end
		if s == "ReplicatedStorage" and process.env.WORLD == "2" then -- Shared/WorldConfig reads WorldId
			return {
				FindFirstChild = function(_, name)
					if name == "WorldId" then
						local id = R.Instance.new("IntValue")
						id.Value = 2
						return id
					end
					return nil
				end,
			}
		end
		return setmetatable({}, {
			__index = function()
				return function() end
			end,
		})
	end,
}
WARNS = {}
-- Lune's CFrame.lookAt mirrors Z, so a prop beside a diagonal road is turned wrong offline. Every run but NOTUNNEL=1
-- uses Roblox's lookAt (fw9: the tunnel fit checks need the real yaw; the mirrored one turned 7 of Track 7's
-- wall-hugging Rhythm props through its wall offline only); NOTUNNEL=1 keeps the mirror, so its IDENTITY hash stays
-- comparable with older runs.
local CF = R.CFrame
if not process.env.NOTUNNEL then
	CF = setmetatable({
		lookAt = function(at, target, up)
			local look = (target - at).Unit
			local right = look:Cross(up or R.Vector3.new(0, 1, 0)).Unit
			return R.CFrame.fromMatrix(at, right, right:Cross(look))
		end,
	}, { __index = R.CFrame })
end
local function req(node)
	if type(node) == "string" then
		return require(node)
	end
	if cache[node._path] ~= nil then
		return cache[node._path]
	end
	local src = assert(FILES[node._path], "no module " .. node._path)
	-- Lune keeps Position and CFrame as separate stored properties: sync them after each single-line write
	local out = {}
	local lines = {}
	for line in (src .. "\n"):gmatch("(.-)\n") do
		table.insert(lines, line)
	end
	for li, line in lines do
		local nxt = lines[li + 1] or ""
		if nxt:match("^%s*[%*%+%-/]") and not nxt:match("^%s*%-%-") then
			table.insert(out, line)
			continue
		end
		-- a trailing comment is set aside, so a commented write is synced too (PERF-04: BiomeDressing moves a bare-part
		-- prop with `prop.CFrame = cf -- ...`); not when a quote comes before the "--" (it may be inside a string)
		local code, tail = line, ""
		local at = string.find(line, "%s%-%-")
		if at and not string.find(string.sub(line, 1, at), "[\"']") then
			code, tail = string.sub(line, 1, at - 1), string.sub(line, at)
		end
		local ind, obj = code:match("^(%s*)([%w_%.]+)%.CFrame = .+[^%(,{]$")
		local ind2, obj2 = code:match("^(%s*)([%w_%.]+)%.Position [%-%+]?= .*Vector3.+[^%(,{]$")
		if obj and not code:find("%-%-") then
			line = code .. "; __syncP(" .. obj .. ")" .. tail
		elseif obj2 then
			line = code .. "; __syncC(" .. obj2 .. ")" .. tail
		end
		table.insert(out, line)
	end
	src = table.concat(out, "\n")
	if node.Name == "TerrainShape" then
		src = src:gsub(
			"\nreturn TerrainShape%s*$",
			"\nTerrainShape._st = function() return state end\nTerrainShape._sample = function(x, z) return sample(x, z) end\nreturn TerrainShape\n"
		)
	end
	local env = setmetatable({
		script = node,
		game = game,
		require = req,
		Instance = R.Instance,
		Vector3 = R.Vector3,
		Vector2 = R.Vector2,
		CFrame = CF,
		Color3 = R.Color3,
		ColorSequence = R.ColorSequence,
		ColorSequenceKeypoint = R.ColorSequenceKeypoint,
		NumberSequence = R.NumberSequence,
		NumberSequenceKeypoint = R.NumberSequenceKeypoint,
		NumberRange = R.NumberRange,
		UDim2 = R.UDim2,
		UDim = R.UDim,
		Enum = R.Enum,
		BrickColor = R.BrickColor,
		Font = R.Font,
		task = {
			wait = function()
				local now = os.clock()
				PERF_YIELDS.n += 1
				PERF_YIELDS.worst = math.max(PERF_YIELDS.worst, now - PERF_YIELDS.at)
				PERF_YIELDS.at = now
			end,
			spawn = function(f, ...)
				f(...)
			end,
			defer = function() end,
		},
		__syncP = function(x)
			pcall(function()
				x.Position = x.CFrame.Position
			end)
		end,
		__syncC = function(x)
			pcall(function()
				x.CFrame = x.CFrame.Rotation + x.Position
			end)
		end,
		warn = function(...)
			table.insert(WARNS, table.concat({ ... }, " "))
		end,
	}, { __index = getfenv() })
	local v = luau.load(src, { environment = env, debugName = node.Name })()
	cache[node._path] = v
	return v
end

local Shared = Node.new(ROOT .. "/src/shared", nil, "Shared")
local World = {}
World.Shared = Shared
World.require = req
World.R = R

function World.build(count)
	local TB = req(Shared.TrackBuilder)
	local TReg = req(Shared.TrackRegistry)
	local Tunnel = req(Shared.Tunnel)
	local Themes = req(Shared.BiomeThemes)
	local entries, models = {}, {}
	local origin = TB.CHAIN_ORIGIN
	for _, spec in TReg.Chain() do
		if spec.Number <= count then
			local model, layout = TB.Build(spec, origin)
			model.Name = spec.Name
			local _, parts = Tunnel.Build(model, layout, Themes[spec.Biome], origin)
			if parts > 0 then
				print(string.format("TUNNEL %s parts %d", spec.Name, parts))
			end
			table.insert(
				entries,
				{ Layout = layout, Origin = origin, Model = model, Number = spec.Number, Biome = spec.Biome }
			)
			table.insert(models, model)
			origin = TB.EndCFrame(layout, origin)
		end
	end
	return entries, models
end

-- The spec 3.5 example (Track 7, section 7 values) for TUNNEL=1; the biome module owns the real one. World 1 only:
-- WORLD=2 loads no Desert theme, so the example is skipped there (its own tunnels are still checked)
if process.env.TUNNEL and not req(Shared.BiomeThemes).Desert then
	print("INFO TUNNEL=1: no Desert theme in this world, the spec 3.5 example Tunnel is skipped")
elseif process.env.TUNNEL then
	req(Shared.BiomeThemes).Desert.Tunnel = {
		Width = 120, -- fw8 (owner 2026-11-01): the target width, narrowed per side near other tracks
		Height = 26,
		Wall = { Material = R.Enum.Material.CeramicTiles, Color = "#E9E4D6", Stripe = "#3FA7A0" },
		Ceiling = { Material = R.Enum.Material.Concrete, Color = "#8C8A84" },
		Floor = { Material = R.Enum.Material.Concrete, Color = "#8C8A84" },
		LightEvery = 24,
		Bays = {
			{ From = 0.12, To = 0.17, Side = "Left", Depth = 40, Height = 30 },
			{ From = 0.33, To = 0.40, Side = "Left", Depth = 60, Height = 40 },
			{ From = 0.58, To = 0.63, Side = "Right", Depth = 40, Height = 30 },
			{ From = 0.82, To = 0.90, Side = "Both", Depth = 50, Height = 30 },
		},
		Portals = true,
	}
	-- pinned test hero (fw6): one where no bay is (a warning, not built). fw8: the Track 7 redesign pins its own
	-- heroes in all four bays (Left, Right, Both), so the old Blossom Shrine test pins are gone
	local lm = req(Shared.BiomeThemes).Desert.Landmarks
	local def = table.clone(lm.Props[1])
	def.Hero, def.At, def.Name = true, 0.5, "Pin" .. def.Name -- own name: scatter looks landmarks up by name
	table.insert(lm.Props, def)
end

-- NOFIGHT=1: no biome builds its fight scene (fw7), so the IDENTITY hash must match the one from before fw7
if process.env.NOFIGHT then
	for _, theme in req(Shared.BiomeThemes) do
		if type(theme) == "table" then
			theme.FightScene = nil
		end
	end
end
-- NOTUNNEL=1 (fw8): no biome has a Tunnel, so the IDENTITY hash must match the one from before any tunnel change
if process.env.NOTUNNEL then
	for _, theme in req(Shared.BiomeThemes) do
		if type(theme) == "table" then
			theme.Tunnel = nil
		end
	end
end
-- SIGNED=1: treat every ledger row as reviewed (exercises the fight scene's meshes and textured effects offline)
if process.env.SIGNED then
	for _, theme in req(Shared.BiomeThemes) do
		for _, row in type(theme) == "table" and theme.Assets or {} do
			row.Reviewed = row.Reviewed or "harness"
		end
	end
end

-- WORLD=2: the approved World 2 themes (docs/WORLD2_SPEC.md "Blender first", BIOME_ENVIRONMENT_SPEC 4.2-4.5, design doc
-- 5). Prints "W2 FAIL <check>" per problem and "W2 CHECKS pass=<n> fail=<n>"; LEDGER=1 stops after these checks.
local W2_APPROVED = {
	"DevilTokyo",
	"DemonCastle",
	"RuinedCityZ",
	"HauntedTunnel",
	"KaijuBase",
	"ElvenPlains",
	"AntIsland",
	"MonsterDen",
	"GoldenCity",
	"HellGate",
}
-- A prop cut into pieces for the 2048-stud limit (WORLD2_SPEC 2026-11-24) is <Prop>_p<i>: the designed prop's name
local function designed(name)
	return string.match(name, "^(.-)_p%d+$") or name
end
if process.env.WORLD == "2" then
	-- realNameIn from the server tests' own source, so the hashed name list stays in one place
	local cat = fs.readFile(ROOT .. "/src/server/ServerTest/CatalogTests.luau")
	local from, to = cat:find("local REAL_NAME_HASHES", 1, true), cat:find("function Tests.catalog", 1, true)
	local realNameIn = luau.load(cat:sub(from, to - 1) .. "\nreturn realNameIn", { debugName = "realNameIn" })()
	local Themes = req(Shared.BiomeThemes)
	local pass, fail = 0, 0
	local function check(ok, name)
		if ok then
			pass += 1
		else
			fail += 1
			print("W2 FAIL " .. name)
		end
	end
	local function strings(t, out, seen)
		if type(t) == "string" then
			table.insert(out, t)
		elseif type(t) == "table" and not seen[t] then
			seen[t] = true
			for k, v in t do
				strings(k, out, seen)
				strings(v, out, seen)
			end
		end
		return out
	end
	for _, key in W2_APPROVED do
		local t = Themes[key]
		check(t ~= nil and t.Placed ~= nil and #t.Placed > 0, key .. " has its own draft theme")
		t = t or {}
		check(
			type(t.Terrain) == "table"
				and type(t.Atmosphere) == "table"
				and type(t.Atmosphere.Lighting.ClockTime) == "number"
				and type(t.Audio) == "table"
				and type(t.Assets) == "table",
			key .. " sections"
		)
		local hit
		for _, text in strings(t, {}, {}) do
			hit = hit or realNameIn((string.gsub(string.lower(text), "[^%w]+", "_")))
		end
		check(hit == nil, key .. " no real names")
		local used, meshes, seenProp = {}, 0, {}
		for name, def in t.Props or {} do
			check(#def.Parts > 0, key .. "/" .. name .. " has a parts fallback")
			if def.Mesh then
				-- the 12-mesh cap counts designed props; a prop's pieces are one (ledger Notes list them)
				meshes += seenProp[designed(name)] and 0 or 1
				seenProp[designed(name)] = true
				used[def.Mesh] = true
				local row = t.Assets[def.Mesh]
				check(
					type(row) == "table"
						and row.Kind == "Mesh"
						and row.Lane == "B"
						and type(row.Tris) == "number"
						and type(row.Prompt) == "string"
						and row.Prompt ~= ""
						and (row.Id == nil or string.match(row.Id, "^rbxassetid://%d+$") ~= nil)
						and (row.Reviewed == nil or string.match(row.Reviewed, "^%d%d%d%d%-%d%d%-%d%d %S") ~= nil),
					key .. "/" .. def.Mesh .. " ledger row"
				)
				check(string.sub(def.Mesh, 1, #key + 4) == "W2_" .. key .. "_", def.Mesh .. " key uses the biome key")
			end
		end
		-- the track sky's row (docs/WORLD2_SPEC.md "Track skies"): the profile's Skybox, Faces form, ids 0 until uploaded
		local skyKey = t.Atmosphere and t.Atmosphere.Sky and t.Atmosphere.Sky.Skybox
		if skyKey then
			used[skyKey] = true
			local row = t.Assets[skyKey]
			local faces = type(row) == "table" and type(row.Faces) == "table"
			for _, face in { "Bk", "Dn", "Ft", "Lf", "Rt", "Up" } do
				faces = faces and string.match(row.Faces[face] or "", "^rbxassetid://%d+$") ~= nil
			end
			check(
				faces
					and row.Kind == "Skybox"
					and row.TrackSky == true
					and row.Id == row.Faces.Bk
					and skyKey == "W2_" .. key .. "_Sky",
				key .. "/" .. skyKey .. " sky ledger row"
			)
		end
		for asset in t.Assets or {} do
			check(used[asset] == true, key .. "/" .. asset .. " ledger row is used")
		end
		check(meshes <= 12, key .. " unique meshes " .. meshes .. " <= 12")
		local unknown = 0
		for _, e in t.Placed or {} do
			unknown += (t.Props[e[1]] and 0 or 1)
		end
		check(unknown == 0, key .. " placements name known props")
		-- A placed prop's mesh (def.Size times its Scale or Stretch, BiomeDressing.placed) and every fallback part
		-- must fit Roblox's 2048-stud part limit per axis, or the engine clamps it and the art changes shape
		for i, e in t.Placed or {} do
			local def, k = t.Props[e[1]], e[9] or e[6]
			if def then
				local big = def.Size * k
				for _, p in def.Parts do
					big = big:Max(p.Size * k)
				end
				local axis = math.max(big.X, big.Y, big.Z)
				check(
					axis <= 2048,
					string.format("%s Placed_%d %s fits 2048 (%.0f x %.0f x %.0f)", key, i, e[1], big.X, big.Y, big.Z)
				)
			end
		end
	end
	print(string.format("W2 CHECKS pass=%d fail=%d", pass, fail))
	if process.env.LEDGER then
		process.exit(fail == 0 and 0 or 1)
	end
end

-- Spawn plaza look per world (design doc 4.47 "Moonlit Dojo"): in World 2 the plaza profile and colours come from
-- Shared/PlazaLook's World 2 table; World 1 has none and keeps its golden hour. Prints "PLAZA FAIL <check>" per problem
-- and "PLAZA CHECKS pass=<n> fail=<n>".
do
	local Look = req(Shared.PlazaLook)
	local p = req(Shared.BiomeEnvironment).Profile(0)
	local hex = R.Color3.fromHex
	local pass, fail = 0, 0
	local function check(ok, name)
		if ok then
			pass += 1
		else
			fail += 1
			print("PLAZA FAIL " .. name)
		end
	end
	if process.env.WORLD == "2" then
		local a = Look.Atmosphere
		check(
			a ~= nil and Look.Glow ~= nil and Look.Accent ~= nil and Look.Rift ~= nil and Look.Sakura == nil,
			"World 2 table"
		)
		a = a or { Lighting = {}, Atmosphere = {}, Sky = {} }
		for _, key in { "ClockTime", "Ambient", "OutdoorAmbient", "Brightness" } do
			check(p.Lighting[key] == a.Lighting[key], "Lighting." .. key .. " from the table")
		end
		check(
			p.Atmosphere.Density == a.Atmosphere.Density and p.Atmosphere.Color == a.Atmosphere.Color,
			"fog from the table"
		)
		check(p.Sky.Skybox == nil and p.Sky.SunAngularSize == a.Sky.SunAngularSize, "dusk sky from the table")
		check(p.Particles[1].Texture == "PlazaPetal" and p.Particles[1].Color == hex("FFFFFF"), "World 1 petals kept")
		check(p.Lighting.ClockTime > 16 and p.Lighting.ClockTime < 19, "dusk clock")
		check(#(Look.Islands or {}) == 5, "five islands")
		for i, isle in Look.Islands or {} do -- outside the plaza floor (x +-94, z +-110)
			check(math.abs(isle[1]) > 94 or math.abs(isle[2]) > 110, "island " .. i .. " outside the floor")
		end
	else
		check(next(Look) == nil, "World 1 has no plaza overrides")
		check(p.Lighting.ClockTime == 16.6 and p.Lighting.OutdoorAmbient == hex("B09A88"), "golden hour kept")
		check(p.Atmosphere.Density == 0.18 and p.Sky.Skybox == "SkyGolden", "golden fog and sky kept")
		check(p.Particles[1].Color == hex("FFFFFF"), "white petals kept")
	end
	print(string.format("PLAZA CHECKS pass=%d fail=%d", pass, fail))
end

-- Measure
local BD = req(Shared.BiomeDressing)
if not process.env.NOMESH then
	-- like Studio: an uploaded mesh is one part at def.Size (BiomeAssets.Clone)
	BD.Assets = {
		Clone = function(_, _, size)
			local p = R.Instance.new("Part")
			p.Size = size
			-- Server/BiomeAssets.Clone's template has CanTouch off; the PERF FLAG group reads this mark (Lune hands out a
			-- new userdata per Instance access, so a table keyed by part would not find it again)
			p:SetAttribute("PerfMeshStandIn", true)
			return p
		end,
	}
end
local TS = req(Shared.TerrainShape)
local entries, models = World.build(tonumber(process.env.N or "10"))
-- WORLD=2 track effects (WORLD2_SPEC "Track effects"): the client's chain origins (TrackFxPlan.ChainOrigins, no streamed
-- part) are the built tracks' Start less 0.5, track by track
if process.env.WORLD == "2" then
	local Plan = req(Shared.TrackFxPlan)
	local origins = Plan.ChainOrigins(req(Shared.TrackBuilder), req(Shared.TrackRegistry).Chain())
	local opass, ofail = 0, 0
	for _, e in entries do
		local start = e.Model:FindFirstChild("Start", true)
		local want = start and start.CFrame * R.CFrame.new(0, -0.5, 0)
		local got = origins[e.Number]
		if
			want
			and got
			and (got.Position - want.Position).Magnitude < 0.01
			and got.LookVector:Dot(want.LookVector) > 0.99999
		then
			opass += 1
		else
			ofail += 1
			print("W2 FX ORIGIN FAIL track " .. tostring(e.Number))
		end
	end
	print(string.format("W2 FX ORIGIN CHECKS pass=%d fail=%d", opass, ofail))
	-- haze anchors (WORLD2_SPEC "Track effects", lead 2026-11-27): every GroundHaze row has anchors on its own ground
	-- within Budget.HazeBand of its own road (Plan.HazeBand); DIAG lists every prop key in the band per haze biome
	local Config = req(Shared.TrackFxConfig)
	local chain = req(Shared.TrackRegistry).Chain()
	local lines = Plan.CentreLines(req(Shared.TrackBuilder), chain, origins)
	local biomeOf = {}
	for _, spec in chain do
		biomeOf[spec.Number] = spec.Biome
	end
	local hpass, hfail = 0, 0
	for _, e in entries do
		local theme = Config.Tracks[biomeOf[e.Number]]
		local env = e.Model:FindFirstChild("Environment")
		if theme and env then
			local inBand, all = {}, {}
			for _, m in env:GetChildren() do
				local key = string.match(m.Name, "^Placed_") and Plan.PropName(m)
				if key then
					local cf = m:GetPivot()
					all[key] = (all[key] or 0) + 1
					if Plan.HazeBand and Plan.HazeBand(lines, cf.Position, e.Number) then
						inBand[key] = (inBand[key] or 0) + 1
					end
				end
			end
			for _, row in theme.Smoke or {} do
				if row.Preset == "GroundHaze" then
					local n = inBand[row.Prop] or 0
					if n > 0 then
						hpass += 1
					else
						hfail += 1
						print(
							string.format(
								"W2 FX HAZE BAND FAIL track %d %s: no %s in band",
								e.Number,
								biomeOf[e.Number],
								row.Prop
							)
						)
					end
					if process.env.FXDIAG then
						local s = {}
						for k, v in all do
							table.insert(s, k .. "=" .. (inBand[k] or 0) .. "/" .. v)
						end
						table.sort(s)
						print(
							string.format(
								"FXDIAG track %d %s row %s: %s",
								e.Number,
								biomeOf[e.Number],
								row.Prop,
								table.concat(s, " ")
							)
						)
					end
				end
			end
		end
	end
	print(string.format("W2 FX HAZE BAND CHECKS pass=%d fail=%d", hpass, hfail))
end
local spawnArea = R.Instance.new("Part") -- the plaza floor (SpawnArea.FLOOR_SIZE at the origin)
spawnArea.Size = R.Vector3.new(188, 1, 220)
spawnArea.CFrame = R.CFrame.new(0, -1, 0)
spawnArea.Position = spawnArea.CFrame.Position
local function placedCount(m) -- WORLD=2: draft placements standing in a track's Environment
	local n = 0
	for _, c in m.Environment:GetChildren() do
		n += string.match(c.Name, "^Placed_") and 1 or 0
	end
	return n
end
local built, plaza, finish = {}, {}, {}
local builtHeroes = {} -- track -> designed prop name -> built (before any Prune), for the hero check's message
for i, m in models do
	built[i] = placedCount(m)
	builtHeroes[i] = {}
	local theme = process.env.WORLD == "2" and req(Shared.BiomeThemes)[entries[i].Biome]
	for _, c in m.Environment:GetChildren() do
		local k = theme and theme.Placed and tonumber(string.match(c.Name, "^Placed_(%d+)$"))
		if k then
			builtHeroes[i][designed(theme.Placed[k][1])] = true
		end
	end
end
if process.env.WORLD == "2" then -- first what the other tracks and the spawn area remove, then the own finish pieces
	for i, m in models do
		local others = table.clone(models)
		table.remove(others, i)
		BD.Prune(others, { spawnArea }, { m })
		plaza[i] = placedCount(m)
		local stub = R.Instance.new("Model") -- the own Checkpoint (finish area and WinPad) without the Road and Walls
		m.Checkpoint:Clone().Parent = stub
		BD.Prune({ stub }, nil, { m })
		finish[i] = placedCount(m)
	end
end
BD.Prune(models, { spawnArea })
local w2Hits = {} -- WORLD=2: box road hits, one key per placement (biome, Placed_<k>, prop, track, rounded draft position)
-- A fresh copy of a biome's generated draft, not the table Kit.fromDraft was handed, so nothing Kit or BiomeDressing does
-- to the rows or sizes can reach what the built props are compared against.
local function freshDraft(biome)
	local node = Shared:FindFirstChild("BiomeThemes"):FindFirstChild("World2"):FindFirstChild(biome .. "Draft")
	local saved = cache[node._path]
	cache[node._path] = nil
	local raw = req(node)
	cache[node._path] = saved
	return raw
end
-- (c) A placed prop stands where its draft row says (the transform the exporter road-tested): its mesh part has the
-- row's CFrame (origin * (X, Y, Z) * YXZ(RX, Yaw, RZ), up by half its height) and Size (the draft Size times Scale or
-- Stretch), turned as BiomeDressing.MeshCFrame turns it (`turn`: the game def's ImportTurn); without a mesh (NOMESH, PartsOnly, parts fallback) every fallback part <Name><i> has its centre at
-- base * (Pos * Scale) and the draft part's size, up to the axis swap Kit.fromDraft makes for a cylinder (the only
-- change Kit may make: part shapes, mesh names and shadows; never a size or a placement). Stretched rows check the
-- part centres only. Returns ok, why.
local function placedOk(origin, row, def, prop, name, turn)
	local s = row[9] or row[6]
	local base = origin
		* R.CFrame.new(row[2], row[3], row[4])
		* R.CFrame.fromEulerAnglesYXZ(row[7] or 0, row[5], row[8] or 0)
	local mesh = propChild(prop, name)
	if mesh then
		local size = def.Size * s
		-- the placement function's own frame (BiomeDressing.MeshCFrame: a World 2 draft mesh is turned 180 degrees about its
		-- own centre against the import turn, WORLD2_SPEC "Blender first"), at the draft row's base and size: any other drift
		-- still fails
		local want, got = BD.MeshCFrame({ Size = size, ImportTurn = turn }, base), mesh.CFrame
		if
			(got.Position - want.Position).Magnitude < 0.01
			and (mesh.Size - size).Magnitude < 0.01
			-- unit vectors on both sides: the angle limit stays exactly 0.99999 (about 0.26 deg), only a vector's length (float32
			-- drift in Lune's CFrame, 1e-5 on GoldenCity Placed_483 on the wide layout) no longer counts as an angle
			and got.RightVector.Unit:Dot(want.RightVector.Unit) > 0.99999
			and got.UpVector.Unit:Dot(want.UpVector.Unit) > 0.99999
		then
			return true
		end
		return false,
			string.format(
				"mesh at %s size %s, draft row says %s size %s",
				tostring(got.Position),
				tostring(mesh.Size),
				tostring(want.Position),
				tostring(size)
			)
	end
	for j, q in def.Parts do
		local part = propChild(prop, name .. j)
		if not part then
			return false, "neither its mesh part nor fallback part " .. j .. " is built"
		end
		local want, size = base * ((q.Pos or q[2]) * s), (q.Size or q[1]) * s
		local a, b = { part.Size.X, part.Size.Y, part.Size.Z }, { size.X, size.Y, size.Z }
		table.sort(a)
		table.sort(b)
		local sizeOk = type(s) ~= "number"
			or math.abs(a[1] - b[1]) + math.abs(a[2] - b[2]) + math.abs(a[3] - b[3]) < 0.03
		if (part.CFrame.Position - want).Magnitude > 0.01 or not sizeOk then
			return false,
				string.format(
					"fallback part %d at %s size %s, draft row says %s size %s",
					j,
					tostring(part.CFrame.Position),
					tostring(part.Size),
					tostring(want),
					tostring(size)
				)
		end
	end
	return true
end
if process.env.WORLD == "2" then -- draft placements kept by the budget and own-ground rule (built), then by Prune (kept)
	local Themes = req(Shared.BiomeThemes)
	-- WORLD2_SPEC 2026-11-24: draft props are road-tested at export against every track (export_props.py, real
	-- triangles), so in the built result (a) every hero of each approved biome (its draft's Heroes, MODEL_SHOTS) has a
	-- kept placement, and (b) no kept Placed_ prop intrudes on another track's corridor. (b) approximates the exporter's
	-- triangle test: each part's box centre (a mesh is one box here) within 24 studs of another track's centre line and
	-- from its road top to 14 over it. A box is coarser than the triangles and every draft placement already passed the
	-- exporter's test, so each (b) hit goes to w2Hits, judged against tools/lune/w2_road_warn_pins.json after
	-- SnapToTerrain (the PIN block, with (c): placedOk). Prints "W2 ROAD FAIL <check>" and "W2 ROAD CHECKS pass fail".
	do
		local rpass, rfail = 0, 0
		local function rcheck(ok, name)
			if ok then
				rpass += 1
			else
				rfail += 1
				print("W2 ROAD FAIL " .. name)
			end
		end
		-- Each centre-line segment as clearance.py's corridor box: along it (2 studs past each end), 24 to each side,
		-- from its road top to 14 over its higher end. A part's oriented box against them (separating axes), every
		-- track, its own too unless the prop is in its biome's CLEAR_EXEMPT.
		local CELL = 64
		local grid = {}
		for i, e in entries do
			local wps = e.Layout.WorldWaypoints
			for j = 1, #wps - 1 do
				local a, b = wps[j], wps[j + 1]
				local d = R.Vector3.new(b.X - a.X, 0, b.Z - a.Z)
				if d.Magnitude > 1e-6 then
					local u = d.Unit
					local lo, hi = math.min(a.Y, b.Y) + 0.05, math.max(a.Y, b.Y) + 14
					local box = {
						i,
						R.CFrame.fromMatrix(
							R.Vector3.new((a.X + b.X) / 2, (lo + hi) / 2, (a.Z + b.Z) / 2),
							R.Vector3.new(-u.Z, 0, u.X),
							R.Vector3.yAxis
						),
						R.Vector3.new(24, (hi - lo) / 2, d.Magnitude / 2 + 2),
					}
					local r = d.Magnitude / 2 + 2 + 24
					local cx, cz = (a.X + b.X) / 2, (a.Z + b.Z) / 2
					for gx = math.floor((cx - r) / CELL), math.floor((cx + r) / CELL) do
						for gz = math.floor((cz - r) / CELL), math.floor((cz + r) / CELL) do
							local k = gx .. "," .. gz
							grid[k] = grid[k] or {}
							table.insert(grid[k], box)
						end
					end
				end
			end
		end
		local function sat(ca, ha, cb, hb)
			local A = { ca.RightVector, ca.UpVector, ca.LookVector }
			local B = { cb.RightVector, cb.UpVector, cb.LookVector }
			local la, lb = { ha.X, ha.Y, ha.Z }, { hb.X, hb.Y, hb.Z }
			local t = cb.Position - ca.Position
			local axes = { A[1], A[2], A[3], B[1], B[2], B[3] }
			for x = 1, 3 do
				for y = 1, 3 do
					table.insert(axes, A[x]:Cross(B[y]))
				end
			end
			for _, ax in axes do
				if ax.Magnitude > 1e-6 then
					ax = ax.Unit
					local ra, rb = 0, 0
					for k = 1, 3 do
						ra += math.abs(A[k]:Dot(ax)) * la[k]
						rb += math.abs(B[k]:Dot(ax)) * lb[k]
					end
					if math.abs(t:Dot(ax)) >= ra + rb then
						return false
					end
				end
			end
			return true
		end
		for i, e in entries do
			if table.find(W2_APPROVED, e.Biome) then
				local draftModule =
					Shared:FindFirstChild("BiomeThemes"):FindFirstChild("World2"):FindFirstChild(e.Biome .. "Draft")
				local heroes = draftModule and req(draftModule).Heroes
				rcheck(heroes ~= nil, e.Biome .. " draft lists its Heroes")
				local py = fs.readFile(ROOT .. "/tools/blender/world2/biomes/" .. e.Biome .. ".py")
				local exempt = {}
				for n in string.gmatch(string.match(py, "\nCLEAR_EXEMPT = {([^}]*)}") or "", '"(%w+)"') do
					exempt[n] = true
				end
				local kept, bad = {}, {}
				for _, prop in models[i].Environment:GetChildren() do
					local k = tonumber(string.match(prop.Name, "^Placed_(%d+)$"))
					local name = k and Themes[e.Biome].Placed[k][1]
					local ps = name and parts(prop) or {}
					if #ps > 0 then -- a hero counts only with something built (a mesh or its fallback parts)
						kept[designed(name)] = (kept[designed(name)] or 0) + 1
					end
					for _, part in ps do
						local half = part.Size / 2
						local cf = part.CFrame
						local ext = R.Vector3.new(
							math.abs(cf.RightVector.X) * half.X
								+ math.abs(cf.UpVector.X) * half.Y
								+ math.abs(cf.LookVector.X) * half.Z,
							0,
							math.abs(cf.RightVector.Z) * half.X
								+ math.abs(cf.UpVector.Z) * half.Y
								+ math.abs(cf.LookVector.Z) * half.Z
						)
						local seen = {}
						for gx = math.floor((cf.X - ext.X) / CELL), math.floor((cf.X + ext.X) / CELL) do
							for gz = math.floor((cf.Z - ext.Z) / CELL), math.floor((cf.Z + ext.Z) / CELL) do
								for _, box in grid[gx .. "," .. gz] or {} do
									if not seen[box] and not (box[1] == i and exempt[designed(name)]) then
										seen[box] = true
										if sat(cf, half, box[2], box[3]) then
											local row = Themes[e.Biome].Placed[k]
											bad[string.format(
												"%s %s %s track %d at %d,%d,%d",
												e.Biome,
												prop.Name,
												name,
												box[1],
												math.round(row[2]),
												math.round(row[3]),
												math.round(row[4])
											)] =
												true
										end
									end
								end
							end
						end
					end
				end
				for _, hero in heroes or {} do
					local inDraft = false
					for _, pe in Themes[e.Biome].Placed do
						inDraft = inDraft or designed(pe[1]) == hero
					end
					rcheck(
						kept[hero] ~= nil,
						string.format(
							"%s hero %s has a kept placement (%s)",
							e.Biome,
							hero,
							not inDraft and "dropped at export"
								or builtHeroes[i][hero] and "built, then removed by Prune"
								or "in the draft, not built: budget or own-ground rule"
						)
					)
				end
				for key in bad do
					w2Hits[key] = true
				end
			end
		end
		print(string.format("W2 ROAD CHECKS pass=%d fail=%d", rpass, rfail))
	end
	do -- a cut prop's pieces (Group, Whole) are built, skipped and pruned together: a synthetic two-piece group on Track 1
		local gpass, gfail = 0, 0
		local function gcheck(ok, name)
			if ok then
				gpass += 1
			else
				gfail += 1
				print("W2 GROUP FAIL " .. name)
			end
		end
		local TB, base = req(Shared.TrackBuilder), Themes[entries[1].Biome]
		local piece = table.clone(base.Props[base.Placed[1][1]])
		piece.Mesh, piece.Hero = nil, nil
		local function build(whole, p2)
			local theme = table.clone(base)
			theme.Props = { Piece_p1 = piece, Piece_p2 = piece }
			theme.Lights, theme.Heroes = {}, {}
			theme.Placed = {
				{ "Piece_p1", 0, -1, -150, 0, 1, Group = 1, Whole = whole },
				{ "Piece_p2", p2.X, -1, p2.Z, 0, 1, Group = 1, Whole = whole },
			}
			Themes.W2GroupTest = theme
			local spec = table.clone(entries[1].Spec or req(Shared.TrackRegistry).Chain()[1])
			spec.Biome = "W2GroupTest"
			local model = TB.Build(spec, entries[1].Origin)
			Themes.W2GroupTest = nil
			local env = model:FindFirstChild("Environment")
			return model, env and env:FindFirstChild("Placed_1"), env and env:FindFirstChild("Placed_2")
		end
		-- piece 2's own base is far off the ground; the whole prop's base is on it: both build
		local model, p1, p2 = build(R.Vector3.new(0, -1, -150), R.Vector3.new(99999, 0, 99999))
		gcheck(p1 ~= nil and p2 ~= nil, "both pieces build when the whole prop's base is on the ground")
		for n, pc in { p1, p2 } do
			local row = n == 1 and { "Piece_p1", 0, -1, -150, 0, 1 } or { "Piece_p2", 99999, -1, 99999, 0, 1 }
			local ok, why = placedOk(entries[1].Origin, row, piece, pc, piece.Name, piece.ImportTurn)
			gcheck(ok, "piece " .. n .. " stands where its row says: " .. (why or ""))
		end
		gcheck(
			p1 and p1:GetAttribute("PlacedGroup") == 1 and p2 and p2:GetAttribute("PlacedGroup") == 1,
			"pieces carry PlacedGroup"
		)
		if p1 and p2 then -- a blocker over piece 1 only: Prune removes both
			local block = R.Instance.new("Part")
			block.Size = R.Vector3.new(4, 4, 4)
			block.CFrame = parts(p1)[1].CFrame
			block.Position = block.CFrame.Position
			BD.Prune({}, { block }, { model })
			gcheck(model.Environment:FindFirstChild("Placed_1") == nil, "Prune removes the blocked piece")
			gcheck(model.Environment:FindFirstChild("Placed_2") == nil, "Prune removes its sibling piece with it")
		end
		-- both pieces' own bases on the ground, the whole prop's base off it: neither builds
		local _, q1, q2 = build(R.Vector3.new(99999, -1, 99999), R.Vector3.new(20, 0, -150))
		gcheck(q1 == nil and q2 == nil, "neither piece builds when the whole prop's base is off the ground")
		print(string.format("W2 GROUP CHECKS pass=%d fail=%d", gpass, gfail))
	end
	for i, e in entries do -- shadow casters among the kept draft props (Kit.fromDraft's NO_SHADOW)
		local casters = 0
		for _, prop in models[i].Environment:GetChildren() do
			if string.match(prop.Name, "^Placed_") then
				for _, part in parts(prop) do
					if part.CastShadow and part.Transparency < 1 then
						casters += 1
						break
					end
				end
			end
		end
		print(string.format("W2 SHADOW %s casters %d", e.Biome, casters))
	end
	for i, e in entries do
		local total = Themes[e.Biome].Placed and #Themes[e.Biome].Placed or 0
		print(
			string.format(
				"W2 PLACED %s total %d built %d clear of other tracks and the plaza %d kept %d",
				e.Biome,
				total,
				built[i],
				plaza[i],
				placedCount(models[i])
			)
		)
	end
	-- Owner 2026-11-23 (WORLD2_SPEC "Render set approvals"): an approved draft's placements keep the draft's own
	-- clearance, so their own track's Road and Walls remove none of them in Prune (other tracks' roads, the spawn area
	-- and the own finish pieces still do, counted before the test). WARN only: the placements (but the draft's CLEAR_EXEMPT spans / supports, read from
	-- tools/blender/world2/biomes/<Key>.py) whose footprint comes within 24 studs of their track's centre line, counting
	-- only parts reaching the band from the road top to 14 studs over it. The footprint is each part's box (a mesh is one
	-- box here); clearance.py's vertex test is the authority (WORLD2_SPEC).
	local pass, fail = 0, 0
	for i, e in entries do
		if table.find(W2_APPROVED, e.Biome) then
			print(
				string.format("INFO W2 %s own finish area removed %d draft placements", e.Biome, plaza[i] - finish[i])
			)
			local removed = finish[i] - placedCount(models[i])
			if removed == 0 then
				pass += 1
			else
				fail += 1
				print(
					string.format(
						"W2 FAIL %s Prune removed %d draft placements for their own Road or Walls",
						e.Biome,
						removed
					)
				)
			end
			local py = fs.readFile(ROOT .. "/tools/blender/world2/biomes/" .. e.Biome .. ".py")
			local exempt = {}
			for name in string.gmatch(string.match(py, "\nCLEAR_EXEMPT = {([^}]*)}") or "", '"(%w+)"') do
				exempt[name] = true
			end
			local wps = e.Layout.WorldWaypoints
			local close = {}
			local function seen(d, name)
				if d < 24 then
					close[name] = math.min(close[name] or d, d)
				end
			end
			for _, prop in models[i].Environment:GetChildren() do
				local k = tonumber(string.match(prop.Name, "^Placed_(%d+)$"))
				local key = k and Themes[e.Biome].Placed[k][1]
				local name = key and prop.Name .. " " .. key
				for _, part in key and not exempt[key] and parts(prop) or {} do
					local h = part.Size / 2
					local lo, hi, road, best = math.huge, -math.huge, nil, math.huge
					for _, c in
						{
							{ 1, 1, 1 },
							{ 1, 1, -1 },
							{ 1, -1, 1 },
							{ 1, -1, -1 },
							{ -1, 1, 1 },
							{ -1, 1, -1 },
							{ -1, -1, 1 },
							{ -1, -1, -1 },
						}
					do
						local y = part.CFrame:PointToWorldSpace(R.Vector3.new(c[1] * h.X, c[2] * h.Y, c[3] * h.Z)).Y
						lo, hi = math.min(lo, y), math.max(hi, y)
					end
					for _, w in wps do
						local d = (w.X - part.Position.X) ^ 2 + (w.Z - part.Position.Z) ^ 2
						if d < best then
							best, road = d, w.Y
						end
					end
					if hi <= road or lo >= road + 14 then
						continue -- under the road top, or 14+ overhead
					end
					for _, w in wps do -- the road running through the footprint
						local q = part.CFrame:PointToObjectSpace(R.Vector3.new(w.X, part.Position.Y, w.Z))
						if math.abs(q.X) <= h.X and math.abs(q.Z) <= h.Z then
							seen(0, name)
						end
					end
					for _, c in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
						for _, y in { 1, -1 } do
							local p = part.CFrame:PointToWorldSpace(R.Vector3.new(c[1] * h.X, y * h.Y, c[2] * h.Z))
							for j = 1, #wps - 1 do
								local a, b = wps[j], wps[j + 1]
								local ab = R.Vector3.new(b.X - a.X, 0, b.Z - a.Z)
								local ap = R.Vector3.new(p.X - a.X, 0, p.Z - a.Z)
								local t = math.clamp(ap:Dot(ab) / math.max(ab:Dot(ab), 1e-9), 0, 1)
								seen((ap - ab * t).Magnitude, name)
							end
						end
					end
				end
			end
			local near = {}
			for name, d in close do
				table.insert(near, { name, d })
			end
			table.sort(near, function(a, b)
				return a[2] < b[2]
			end)
			for j, n in near do
				near[j] = string.format("%s %.1f", n[1], n[2])
			end
			if #near > 0 then
				print(string.format("WARN W2 %s box footprint < 24 studs: %s", e.Biome, table.concat(near, ", ")))
			end
		end
	end
	print(string.format("W2 DRAFT CLEARANCE pass=%d fail=%d", pass, fail))
	-- tools/blender/world2/chain.py (the drafts' and the exporter's road) against the game's chain: its committed sample
	-- tools/blender/world2/chain_check.json (each track's waypoint count, every Step-th world waypoint and the last;
	-- python3 tools/blender/world2/chain.py rewrites it) within 0.05 studs of TrackBuilder's. Missing file: FAIL.
	local ok, text = pcall(fs.readFile, ROOT .. "/tools/blender/world2/chain_check.json")
	local chain, worst = ok and serde.decode("json", text) or {}, 0
	local same = ok and #chain == 10
	for i, e in entries do
		local wps, c = e.Layout.WorldWaypoints, chain[i] or { Count = -1, Step = 1, Points = {} }
		local want = math.floor((c.Count - 1) / c.Step) + 1 + ((c.Count - 1) % c.Step ~= 0 and 1 or 0)
		same = same and #wps == c.Count and #c.Points > 0 and #c.Points == want
		for n, p in c.Points do
			local w = wps[math.min((n - 1) * c.Step + 1, #wps)]
			worst = math.max(worst, math.abs(w.X - p[1]), math.abs(w.Y - p[2]), math.abs(w.Z - p[3]))
		end
	end
	print(
		string.format(
			"W2 CHAIN PARITY %s worst %.3f studs%s",
			same and worst <= 0.05 and "pass" or "FAIL",
			worst,
			ok and "" or " (no tools/blender/world2/chain_check.json: run chain.py)"
		)
	)
end
local clear = {}
for _, m in models do
	table.insert(clear, m:FindFirstChild("Checkpoint"))
	table.insert(clear, m:FindFirstChild("WinPad", true))
end
-- the VFX floor, cleared as an XZ box as Main does (it is built only on `/tp vfxarea`); a Part of the same box for the
-- GRASS checks below
local vfx = req(Shared.VfxArea)
local vfxFloor = R.Instance.new("Part")
vfxFloor.Size = vfx.FLOOR_SIZE
vfxFloor.CFrame = R.CFrame.new(vfx.CENTER)
-- The GRASS checks' slabs: paving only (owner ruling 2026-12-24 (a), OWNER_QUESTIONS "Hub lawn vs no grass on a slab";
-- docs/BUGS.md w2-grass-through-road): q34's "no grass on a slab" and the 0-4 stud strip hold for paving, not the hub's
-- lawn (design doc 4.43 item 13). spawnArea, the pre-hub plaza stand-in whose box now covers the lawn, is no longer one
-- (it was until this ruling: red on 2 slab points and 1,204 collar columns, both worlds); the hub's real paving is
-- checked column by column (GRASS HUB below). The checkpoint aprons, WinPads and the VFX floor stay in, as strict as
-- before.
local grassSlabRoots = { vfxFloor, table.unpack(clear) }
do
	local half = R.Vector2.new(vfx.FLOOR_SIZE.X, vfx.FLOOR_SIZE.Z) / 2
	local centre = R.Vector2.new(vfx.CENTER.X, vfx.CENTER.Z)
	table.insert(clear, { Min = centre - half, Max = centre + half })
end
TS.Prepare(entries, clear, { spawnArea })
-- HUB CORRIDOR (lead 2026-12-01; spec 10 terrain_built "corridor", which runs in Studio only): near the Sakura Dojo Hub
-- (Shared/HubTerrain: its bank and ring), no terrain voxel as TerrainBuilder writes it (TS.Column, TS.Voxel) within a road's
-- Width / 2 + BiomeDressing.CLEARANCE of its centre line from road Y - 0.5 to road Y + 12, sampled every 20 studs of
-- every centre line within 450 studs of the spawn, voxel columns on the 4-stud grid. HUBONLY=1 stops after this block.
do
	local STEP, BELOW, ABOVE, NEAR = 20, 0.5, 12, 450
	local res = TS.VOXEL_RES
	local samples, hits, first = 0, 0, nil
	for _, e in entries do
		local pts = {}
		for _, w in e.Layout.Waypoints do
			table.insert(pts, e.Origin:PointToWorldSpace(w))
		end
		local reach = (e.Layout.Width or 40) / 2 + TS.CLEARANCE
		local carry = 0
		for k = 2, #pts do
			local a, b = pts[k - 1], pts[k]
			local flat = R.Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local len = flat.Magnitude
			local t = STEP - carry
			while t <= len do
				local p = a:Lerp(b, t / len)
				t += STEP
				if R.Vector2.new(p.X, p.Z).Magnitude < NEAR then
					samples += 1
					local lo, hi = p.Y - BELOW, p.Y + ABOVE
					local bad = false
					for cx = math.floor((p.X - reach) / res) * res + res / 2, p.X + reach, res do
						for cz = math.floor((p.Z - reach) / res) * res + res / 2, p.Z + reach, res do
							-- the voxel column's centre within reach of this stretch of centre line (as terrain_built)
							local ab = R.Vector2.new(b.X - a.X, b.Z - a.Z)
							local ap = R.Vector2.new(cx - a.X, cz - a.Z)
							local u = math.clamp(ap:Dot(ab) / math.max(ab:Dot(ab), 1e-9), 0, 1)
							if (ap - ab * u).Magnitude <= reach and not bad then
								local y, w, _, _, _, tlo, thi = TS.Column(cx, cz)
								for yb = math.floor(lo / res) * res, hi, res do
									local kind, o = TS.Voxel(y, w, tlo, thi, yb)
									if kind == "Ground" and o > 0 and yb + o * res > lo and yb < hi then
										bad = true
										first = first
											or string.format(
												"Track %d at %.0f,%.0f,%.0f (column %.1f) road %.1f",
												e.Number,
												cx,
												yb + o * res,
												cz,
												y,
												p.Y
											)
										break
									end
								end
							end
						end
					end
					hits += bad and 1 or 0
				end
			end
			carry = len - (t - STEP)
		end
	end
	print(
		string.format(
			"HUB CORRIDOR samples %d, with terrain in the corridor %d%s",
			samples,
			hits,
			(samples > 0 and hits == 0) and "" or (" FAIL " .. tostring(first))
		)
	)
	if process.env.HUBONLY then
		process.exit(failed and 1 or 0)
	end
end
-- PERF (docs/audit/2026-11-29/performance.md, written red first): budgets on the built world. Each group prints
-- "PERF FAIL <check> value=<v> limit=<l>" per problem and "PERF <GROUP> CHECKS pass=<n> fail=<n>". A threshold with a
-- doc citation is the doc's; one marked "proposed" is the audit's, awaiting the owner. perfStructure runs after the snap
-- (MODEL, FLAG, LIGHT, TERRAIN, EDGE LAYERS, TOTAL); perfLateBuild re-runs what Main.server does per late track (Prune x2
-- and the targeted SnapToTerrain) for Tracks 6-10 and counts the yields, so it runs last. PERFONLY=1: snap Tracks 1-5,
-- then the late build of 6-10 (their snap, as the game orders it), the structure groups, and exit; about 2 minutes in
-- World 1.
local function perfGroup(name)
	local g = { pass = 0, fail = 0 }
	function g.check(label, ok, value, limit)
		if ok then
			g.pass += 1
		else
			g.fail += 1
			print(string.format("PERF FAIL %s value=%s limit=%s", label, tostring(value), tostring(limit)))
		end
	end
	function g.done()
		print(string.format("PERF %s CHECKS pass=%d fail=%d", name, g.pass, g.fail))
	end
	return g
end
local function perfStructure()
	-- MODEL (PERF-04): a Model holding exactly one BasePart, with no Hero and no BasePivot attribute, is one more
	-- always-replicated instance per prop (StreamingEnabled sends default Models at join); proposed: 0 per track, the
	-- attributes can sit on the part
	do
		local g = perfGroup("MODEL")
		for _, e in entries do
			local wrappers = 0
			for _, d in e.Model:GetDescendants() do
				if d:IsA("Model") and not d:GetAttribute("Hero") and not d:GetAttribute("BasePivot") then
					local n = 0
					for _, c in d:GetDescendants() do
						n += c:IsA("BasePart") and 1 or 0
					end
					wrappers += n == 1 and 1 or 0
				end
			end
			g.check(string.format("one_part_wrappers_track_%d", e.Number), wrappers == 0, wrappers, 0)
		end
		g.done()
	end
	-- Road samples every 400 studs of each centre line, and what stands within a streaming radius of each
	local samples = {}
	for _, e in entries do
		local acc, last = 0, nil
		for i, lp in e.Layout.Waypoints do
			local w = e.Origin:PointToWorldSpace(lp)
			acc += last and (w - last).Magnitude or 0
			last = w
			if i == 1 or acc >= 400 then
				acc = 0
				table.insert(samples, { w.X, w.Z, e.Number })
			end
		end
	end
	local casters, lights = {}, {}
	local touchBad, flatShadow, baseParts = {}, {}, 0
	for _, e in entries do
		touchBad[e.Number], flatShadow[e.Number] = 0, 0
		local supports = e.Model:FindFirstChild("Supports")
		for _, d in e.Model:GetDescendants() do
			if d:IsA("BasePart") then
				baseParts += 1
				local pos = d.CFrame.Position
				if d.CastShadow then
					table.insert(casters, { pos.X, pos.Z })
				end
				-- the WinPad (tag WinPad, by name here: Lune's Instances do not compare as table keys)
				if d.CanTouch and not d:GetAttribute("PerfMeshStandIn") and d.Name ~= "WinPad" then
					touchBad[e.Number] += 1
				end
				local i = string.match(d.Name, "^Road(%d+)$")
				if i and d.CastShadow and not (supports and supports:FindFirstChild("Support" .. i)) then
					flatShadow[e.Number] += 1
				end
			elseif d:IsA("Light") then
				local ok, pos = pcall(function()
					return d.Parent:IsA("Attachment") and d.Parent.WorldPosition or d.Parent.CFrame.Position
				end)
				if ok then
					table.insert(lights, { pos.X, pos.Z })
				end
			end
		end
	end
	local function worstWithin(points, radius)
		local r2, worst, at = radius * radius, 0, nil
		for _, s in samples do
			local n = 0
			for _, q in points do
				local dx, dz = q[1] - s[1], q[2] - s[2]
				n += (dx * dx + dz * dz <= r2) and 1 or 0
			end
			if n > worst then
				worst, at = n, s[3]
			end
		end
		return worst, at
	end
	-- FLAG (PERF-05): only WinPads have a Touched listener under a track (MoneyService); BIOME_ENVIRONMENT_SPEC.md:390
	-- has CanTouch off on meshes, proposed: off on every other track part too. A flat road slab (no Support<i>) stands
	-- 1 stud out of the terrain: proposed no shadow. Proposed: at most 3,500 shadow casters within the 1,024-stud
	-- streaming target (BIOME_ENVIRONMENT_SPEC.md:740) of any road sample (the audit's worst less the flat slabs' share).
	do
		local g = perfGroup("FLAG")
		for _, e in entries do
			local n = e.Number
			g.check(string.format("touch_only_on_pads_track_%d", n), touchBad[n] == 0, touchBad[n], 0)
			g.check(string.format("flat_road_no_shadow_track_%d", n), flatShadow[n] == 0, flatShadow[n], 0)
		end
		local worst, at = worstWithin(casters, 1024)
		g.check("shadow_casters_in_radius", worst <= 3500, string.format("%d (track %s)", worst, tostring(at)), 3500)
		g.done()
	end
	-- LIGHT (PERF-06), proposed: at most 24 lights within 256 studs of any road sample (one ceiling row over the
	-- 512-stud StreamingMinRadius diameter is 512 / 24 = 21 strips, plus 3 scene lights) and 128 within 1,024 (one row
	-- over 2,048 studs is 85, plus landmark lamps)
	do
		local g = perfGroup("LIGHT")
		local near, nearAt = worstWithin(lights, 256)
		local far, farAt = worstWithin(lights, 1024)
		g.check("lights_near", near <= 24, string.format("%d (track %s)", near, tostring(nearAt)), 24)
		g.check("lights_in_radius", far <= 128, string.format("%d (track %s)", far, tostring(farAt)), 128)
		g.done()
	end
	-- TERRAIN (PERF-03). Budget (design doc 7 "Performance budgets", owner 2026-11-30; BIOME_ENVIRONMENT_SPEC 3, Budget):
	-- no chunks past the skirt. Measured on the chunks TerrainBuilder.Build actually writes, through this contract in
	-- src/server/TerrainBuilder.luau:
	--   TerrainBuilder.Chunks() -> { { X: number, Z: number, Size: number } }
	--   Called after TerrainShape.Prepare, no arguments (it reads TerrainShape's prepared state). Every chunk Build will
	--   write, in write order: X, Z the chunk's min corner in studs, Size its side in studs. Extra fields are allowed.
	--   Build writes exactly these: one WriteVoxels per entry over [X, X + Size] x [Z, Z + Size] (any Y), and no other
	--   WriteVoxels.
	-- Checks (limits fixed):
	--   terrain_chunks_api: Chunks exists and returns that shape (red until it exists).
	--   terrain_build_writes_chunks: Build, run here on a recording Terrain with a flat stand-in Column and Voxel (the
	--     real Box, Zone and the rest), writes exactly the Chunks() set: none missing, none extra, none twice.
	--   terrain_chunks_beyond_skirt: chunks of Chunks() (real TerrainShape) whose centre is farther than
	--     SKIRT + 40 + POLY_STEP + 181 (skirt, road half-width and clearance, polyline step, half-diagonal of a 256-stud
	--     chunk) from every ZonePolyline point = 0; terrain reaches SKIRT past the outermost road (TerrainShape.SKIRT),
	--     so such a chunk holds only floor nobody sees.
	do
		local g = perfGroup("TERRAIN")
		local pts = {}
		for _, e in entries do
			for x, z in string.gmatch(TS.ZonePolyline(e.Number) or "", "([^,;]+),([^;]+)") do
				table.insert(pts, { tonumber(x), tonumber(z) })
			end
		end
		local reach = TS.SKIRT + 40 + TS.POLY_STEP + 181
		local function beyond(cx, cz)
			local best = math.huge
			for _, p in pts do
				local dx, dz = p[1] - cx, p[2] - cz
				best = math.min(best, dx * dx + dz * dz)
			end
			return math.sqrt(best) > reach
		end
		-- The real server module, on stand-ins for ReplicatedStorage, Workspace.Terrain and task. `shape` is the
		-- TerrainShape it requires: the harness's prepared one, or a proxy over it.
		local tbSource = fs.readFile(ROOT .. "/src/server/TerrainBuilder.luau")
		local function loadBuilder(shape, terrain, log)
			local attrs = {}
			local shared = setmetatable({}, {
				__index = function(_, k)
					return k == "TerrainShape" and shape or Shared[k]
				end,
			})
			local rs = {
				WaitForChild = function(_, k)
					return k == "Shared" and shared or nil
				end,
				GetAttribute = function(_, k)
					return attrs[k]
				end,
				SetAttribute = function(_, k, v)
					attrs[k] = v
				end,
			}
			rs.FindFirstChild = rs.WaitForChild
			rs.Shared = shared
			local ws = { Terrain = terrain }
			local stub = setmetatable({}, {
				__index = function()
					return function() end
				end,
			})
			local env = setmetatable({
				game = {
					GetService = function(_, s)
						return s == "ReplicatedStorage" and rs or s == "Workspace" and ws or stub
					end,
				},
				workspace = ws,
				require = function(m)
					if m == shape then
						return shape
					end
					return req(m)
				end,
				Enum = R.Enum,
				Vector3 = R.Vector3,
				CFrame = R.CFrame,
				Color3 = setmetatable({
					fromHex = function()
						return R.Color3.new()
					end,
				}, { __index = R.Color3 }),
				Region3 = {
					new = function(a, b)
						return { Min = a, Max = b }
					end,
				},
				task = {
					wait = function() end,
					spawn = function(f, ...)
						f(...)
					end,
					defer = function() end,
				},
				warn = function(...)
					table.insert(log, table.concat({ ... }, " "))
				end,
				print = function(...)
					table.insert(log, table.concat({ ... }, " "))
				end,
			}, { __index = getfenv() })
			return luau.load(tbSource, { environment = env, debugName = "TerrainBuilder" })()
		end
		local function keyOf(x, z, size)
			return string.format("%d,%d,%d", math.round(x), math.round(z), math.round(size))
		end
		-- the planned chunks, on the real TerrainShape
		local log = {}
		local okLoad, TB = pcall(loadBuilder, TS, {}, log)
		local planned, problem = nil, nil
		if not okLoad then
			problem = "load: " .. tostring(TB)
		elseif type(TB.Chunks) ~= "function" then
			problem = "missing TerrainBuilder.Chunks"
		else
			local ok, list = pcall(TB.Chunks)
			if not ok or type(list) ~= "table" then
				problem = "Chunks() failed: " .. tostring(list)
			else
				for i, c in list do
					if
						type(c) ~= "table"
						or type(c.X) ~= "number"
						or type(c.Z) ~= "number"
						or type(c.Size) ~= "number"
						or c.Size <= 0
					then
						problem = string.format("entry %d is not { X, Z, Size }", i)
						break
					end
				end
				planned = not problem and list or nil
			end
		end
		-- what Build writes: a recording Terrain, flat Column / Voxel (each chunk is cheap), the rest real
		local written, writtenFar, buildOk = {}, 0, nil
		if okLoad then
			local terrain = setmetatable({
				WriteVoxels = function(_, region)
					table.insert(written, region)
				end,
			}, {
				__index = function()
					return function() end
				end,
			})
			local flat = setmetatable({
				Column = function()
					return 0, nil, R.Enum.Material.Grass, nil, nil, nil, nil
				end,
				Voxel = function()
					return "Air", 0
				end,
			}, { __index = TS })
			local okB, B = pcall(loadBuilder, flat, terrain, log)
			local okRun, ret = false, nil
			if okB then
				okRun, ret = pcall(B.Build, {}, nil)
			end
			buildOk = okB and okRun and ret ~= false
			if not buildOk then
				print(
					"PERF TERRAIN Build did not run here: "
						.. tostring(okB and ret or B)
						.. " "
						.. table.concat(log, " | ")
				)
			end
			for _, r in written do
				local size = r.Max.X - r.Min.X
				writtenFar += beyond(r.Min.X + size / 2, r.Min.Z + size / 2) and 1 or 0
			end
		end
		local plannedFar = 0
		for _, c in planned or {} do
			plannedFar += beyond(c.X + c.Size / 2, c.Z + c.Size / 2) and 1 or 0
		end
		print(
			string.format(
				"PERF TERRAIN chunks planned %s, beyond the skirt of every road %s; Build writes %d, beyond %d",
				planned and tostring(#planned) or "?",
				planned and tostring(plannedFar) or "?",
				#written,
				writtenFar
			)
		)
		g.check("terrain_chunks_api", planned ~= nil, problem or "ok", "TerrainBuilder.Chunks() -> { {X, Z, Size} }")
		if planned then
			local want, missing, extra = {}, 0, 0
			for _, c in planned do
				local k = keyOf(c.X, c.Z, c.Size)
				want[k] = (want[k] or 0) + 1
			end
			for _, r in written do
				local k = keyOf(r.Min.X, r.Min.Z, r.Max.X - r.Min.X)
				if (want[k] or 0) > 0 then
					want[k] -= 1
				else
					extra += 1
				end
			end
			for _, n in want do
				missing += n
			end
			g.check(
				"terrain_build_writes_chunks",
				buildOk and missing == 0 and extra == 0,
				string.format("ran=%s missing=%d extra=%d", tostring(buildOk), missing, extra),
				"ran=true missing=0 extra=0"
			)
			g.check("terrain_chunks_beyond_skirt", plannedFar == 0, plannedFar, 0)
		end
		g.done()
	end
	-- EDGE LAYERS (PERF-07): World 2's band is EdgeHaze.Layers() nested full-height layers; REDUCED EFFECTS (design doc
	-- 4.10 "Heavy layers follow the REDUCED EFFECTS setting", BIOME_ENVIRONMENT_SPEC.md:752) must thin it. Approved
	-- (owner 2026-11-30, BIOME_ENVIRONMENT_SPEC.md:525): at most 3 layers when reduced, Layers(true); which 3 is
	-- proposed (:526, EdgeHaze.REDUCED_STEPS: the near-solid base, one soft step half way up the fade, the faint top)
	do
		local g = perfGroup("EDGE LAYERS")
		local EH = req(Shared.EdgeHaze)
		local full, reduced = #EH.Layers(), #EH.Layers(true)
		print(string.format("PERF EDGE LAYERS full %d reduced %d", full, reduced))
		g.check("edge_layers_reduced", reduced <= 3, reduced, 3)
		g.done()
	end
	-- TOTAL: Workspace BaseParts at most 60k counting road, dressing and meshes (BIOME_ENVIRONMENT_SPEC.md:748, proposed
	-- there); the track models only, so the plaza's share is outside this count
	do
		local g = perfGroup("TOTAL")
		print(string.format("PERF TOTAL track BaseParts %d", baseParts))
		g.check("track_baseparts_total", baseParts <= 60000, baseParts, 60000)
		g.done()
	end
end
-- LATEBUILD (PERF-02): Main.server's late-track step (Prune against the built tracks and the plaza, Prune of earlier
-- props against the new road, SnapToTerrain of the new track) for Tracks 6-10, with the task.wait calls counted.
-- Proposed: at least floor(props / BiomeDressing.YIELD_EVERY) yields per track, the build's own rule (YIELD_EVERY 200
-- props between yields); today the three calls never yield. The longest no-yield stretch is printed (Lune time: shape
-- only, the engine is faster).
local function perfLateBuild()
	local g = perfGroup("LATEBUILD")
	for i, m in models do
		if i >= 6 then
			local others = table.clone(models)
			table.remove(others, i)
			local props = #m.Environment:GetChildren()
			PERF_YIELDS.n, PERF_YIELDS.worst, PERF_YIELDS.at = 0, 0, os.clock()
			BD.Prune(models, { spawnArea }, { m })
			BD.Prune({ m }, nil, others)
			BD.SnapToTerrain(models, { m })
			PERF_YIELDS.worst = math.max(PERF_YIELDS.worst, os.clock() - PERF_YIELDS.at)
			local want = props // BD.YIELD_EVERY
			print(
				string.format(
					"PERF LATEBUILD track %d props %d yields %d longest no-yield %.2fs (Lune)",
					i,
					props,
					PERF_YIELDS.n,
					PERF_YIELDS.worst
				)
			)
			g.check(string.format("late_build_yields_track_%d", i), PERF_YIELDS.n >= want, PERF_YIELDS.n, want)
		end
	end
	g.done()
end
if process.env.PERFONLY then
	BD.SnapToTerrain(models, table.move(models, 1, math.min(5, #models), 1, {}))
	perfLateBuild()
	perfStructure()
	process.exit(failed and 1 or 0)
end
-- EDGE (BIOME_ENVIRONMENT_SPEC 5.4, WORLD2_SPEC "Band-edge haze", owner 2026-11-27 "1a"): Shared/EdgeHaze's curtains
-- from the published polylines (TerrainShape.ZonePolyline, as BiomeZone_<n>): off in World 1; in World 2 each curtain end
-- stands near its midline (as far from another track's centre line as from its own, within MID_TOL) on its own ground,
-- every curtain point ROAD_CLEAR or more from every centre line and outside the plaza, within budget.
do
	local pass, fail = 0, 0
	local function check(ok, name)
		if ok then
			pass += 1
		else
			fail += 1
			print("EDGE FAIL " .. name)
		end
	end
	local mod = Shared:FindFirstChild("EdgeHaze")
	check(mod ~= nil, "Shared/EdgeHaze exists")
	if mod then
		local EH = req(mod)
		check(EH.Enabled(1) == false, "the edge haze is off in World 1")
		check(EH.Enabled(2) == true, "the edge haze is on in World 2")
		-- the dense fog band (owner 2026-11-27 "Dense fog band"): near solid at the ground, about 200 studs tall, steps
		-- rising and fading to the top so it reads as fog; drawn as nested full-height layers whose transparencies
		-- multiply to each step (no thin strip a far panel loses before the rest)
		local bands = EH.BANDS or {}
		local rising, fading = #bands >= 3, true
		for i = 2, #bands do
			rising = rising and bands[i][1] > bands[i - 1][1]
			fading = fading and bands[i][2] > bands[i - 1][2]
		end
		check(rising and fading, "the fog band's steps rise and fade to the top")
		check(#bands > 0 and bands[1][2] <= 0.1, "the fog band is near solid at the ground")
		check(#bands > 0 and bands[#bands][2] >= 0.8, "the fog band's top step is faint")
		check(
			#bands > 0 and EH.HEIGHT == bands[#bands][1] and EH.HEIGHT >= 180 and EH.HEIGHT <= 260,
			"the fog band is about 200 studs tall"
		)
		local layers = type(EH.Layers) == "function" and EH.Layers() or {}
		local seen, tall = #layers == #bands and #layers > 0, #layers > 0
		for k, band in bands do
			local through = 1
			for j = k, #layers do
				through *= layers[j][2]
			end
			seen = seen and layers[k] ~= nil and layers[k][1] == band[1] and math.abs(through - band[2]) < 1e-6
		end
		for _, layer in layers do
			tall = tall and layer[1] - (EH.BASE or 0) >= bands[1][1]
		end
		check(seen, "the nested layers multiply to every step's transparency")
		check(tall, "every layer is at least the near-solid height (no thin strip)")
		check(type(EH.Panels) == "function", "Shared/EdgeHaze.Panels exists")
		if process.env.WORLD == "2" then
			local polys = {}
			for _, e in entries do
				local list = {}
				for x, z in string.gmatch(TS.ZonePolyline(e.Number) or "", "([^,;]+),([^;]+)") do
					table.insert(list, R.Vector2.new(tonumber(x), tonumber(z)))
				end
				polys[e.Number] = list
			end
			local function lineDist(q, list)
				local best = math.huge
				for i = 2, #list do
					local a2, b2 = list[i - 1], list[i]
					local ab = b2 - a2
					local t = math.clamp((q - a2):Dot(ab) / math.max(ab:Dot(ab), 1e-9), 0, 1)
					best = math.min(best, (q - (a2 + ab * t)).Magnitude)
				end
				return best
			end
			local plaza = TS.PlazaRadius()
			local total, worst, panelsAll = 0, 0, 0
			local function onOwnGround(q, n)
				local near, who = math.huge, nil
				for m, other in polys do
					local d = lineDist(q, other)
					if d < near then
						near, who = d, m
					end
				end
				return not (near < EH.ROAD_CLEAR - 1 or who ~= n or q.Magnitude <= plaza), near, who
			end
			for n, list in polys do
				local segs = EH.EdgesFor(polys, n, plaza)
				total += #segs
				check(
					#segs <= EH.ZONE_MAX,
					string.format("track %d has %d curtains (at most %d)", n, #segs, EH.ZONE_MAX)
				)
				local panels = type(EH.Panels) == "function" and EH.Panels(segs) or {}
				panelsAll += #panels
				check(
					#panels > 0 and #panels * #bands <= (EH.ZONE_PARTS_MAX or 0),
					string.format("track %d has %d fog parts (1 to %d)", n, #panels * #bands, EH.ZONE_PARTS_MAX or 0)
				)
				for k, pn in panels do
					for _, q in { pn.A, pn.B, (pn.A + pn.B) / 2 } do
						local ok, near, who = onOwnGround(q, n)
						if not ok then
							check(
								false,
								string.format(
									"track %d panel %d point (%.0f, %.0f): %.0f from track %s's road",
									n,
									k,
									q.X,
									q.Y,
									near,
									tostring(who)
								)
							)
						end
					end
				end
				for k, sg in segs do
					for _, q in { sg.A, sg.B, (sg.A + sg.B) / 2 } do
						local near, who = math.huge, nil
						for m, other in polys do
							local d = lineDist(q, other)
							if d < near then
								near, who = d, m
							end
						end
						if near < EH.ROAD_CLEAR - 1 or who ~= n or q.Magnitude <= plaza then
							check(
								false,
								string.format(
									"track %d curtain %d point (%.0f, %.0f): %.0f from track %s's road",
									n,
									k,
									q.X,
									q.Y,
									near,
									tostring(who)
								)
							)
						end
					end
					-- its midline point: as far from another track's centre line as from its own
					local own, other = lineDist(sg.MidA, list), math.huge
					for m, o in polys do
						if m ~= n then
							other = math.min(other, lineDist(sg.MidA, o))
						end
					end
					worst = math.max(worst, math.abs(own - other))
					if math.abs(own - other) > EH.MID_TOL then
						check(
							false,
							string.format(
								"track %d curtain %d midline point (%.0f, %.0f): %.0f from its road, %.0f from the next",
								n,
								k,
								sg.MidA.X,
								sg.MidA.Y,
								own,
								other
							)
						)
					end
				end
			end
			check(
				total > 0 and total <= EH.TOTAL_MAX,
				string.format("%d curtains in all (1 to %d)", total, EH.TOTAL_MAX)
			)
			print(
				string.format(
					"EDGE curtains %d, panels %d (%d fog parts), worst midline offset %.1f studs",
					total,
					panelsAll,
					panelsAll * #bands,
					worst
				)
			)
		end
	end
	print(string.format("EDGE CHECKS pass=%d fail=%d", pass, fail))
end
-- PLATE (WORLD_REDESIGN_SPEC 3: the safety baseplate covers every track part plus the margin, 20 placeholder): Main
-- builds the plate before the late tracks have parts, so its box is TrackBuilder.PlateBox (the terrain box and every
-- track's Ground rect, from the layouts). Every built Ground tile's world box, grown by 20, must lie inside it (Studio
-- world_layout world_baseplate_covers_everything, 2026-11-26: a T10 Ground corner was outside).
do
	local TB = req(Shared.TrackBuilder)
	local TS = req(Shared.TerrainShape)
	local pass, fail = 0, 0
	local box = TS.Box()
	if box and TB.PlateBox then
		local lo, hi = TB.PlateBox(entries, box.Min, box.Max)
		for _, e in entries do
			for _, part in e.Model:GetDescendants() do
				if part:IsA("BasePart") and part.Name == "Ground" then
					local cf, size = part.CFrame, part.Size
					local half = R.Vector2.new(
						math.abs(cf.RightVector.X) * size.X / 2 + math.abs(cf.LookVector.X) * size.Z / 2,
						math.abs(cf.RightVector.Z) * size.X / 2 + math.abs(cf.LookVector.Z) * size.Z / 2
					) + R.Vector2.new(20, 20)
					local c = R.Vector2.new(cf.Position.X, cf.Position.Z)
					if
						c.X - half.X >= lo.X
						and c.Y - half.Y >= lo.Y
						and c.X + half.X <= hi.X
						and c.Y + half.Y <= hi.Y
					then
						pass += 1
					else
						fail += 1
						print(
							string.format(
								"PLATE FAIL %s Ground at %.0f, %.0f outside the plate box",
								e.Model.Name,
								c.X,
								c.Y
							)
						)
					end
				end
			end
		end
	else
		fail += 1
		print("PLATE FAIL no TrackBuilder.PlateBox or no terrain box")
	end
	print(string.format("PLATE CHECKS pass=%d fail=%d", pass, fail))
end
-- PLATE TILES: Main's plate as built (the parts of the first JOIN tracks and the spawn area, the terrain box, PlateBox,
-- MARGIN 64; TrackBuilder.PlateTiles), and every Ground part's margin-grown corners and centre on a tile, judged exactly as
-- Studio's world_layout world_baseplate_covers_everything (margin 20, |offset| <= half size). Reproduces the seam tie of
-- 2026-11-26: a Ground tile's centre exactly on the line between two plate tiles. PLATE_OVERLAP=0 in the environment shows it.
do
	local TB = req(Shared.TrackBuilder)
	local TS = req(Shared.TerrainShape)
	local JOIN, MARGIN, TEST_MARGIN = 5, 64, 20
	local lo, hi = R.Vector2.new(math.huge, math.huge), R.Vector2.new(-math.huge, -math.huge)
	local function grow(root)
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") then
				local cf, size = d.CFrame, d.Size
				local hx = math.abs(cf.RightVector.X) * size.X / 2
					+ math.abs(cf.UpVector.X) * size.Y / 2
					+ math.abs(cf.LookVector.X) * size.Z / 2
				local hz = math.abs(cf.RightVector.Z) * size.X / 2
					+ math.abs(cf.UpVector.Z) * size.Y / 2
					+ math.abs(cf.LookVector.Z) * size.Z / 2
				lo = R.Vector2.new(math.min(lo.X, d.Position.X - hx), math.min(lo.Y, d.Position.Z - hz))
				hi = R.Vector2.new(math.max(hi.X, d.Position.X + hx), math.max(hi.Y, d.Position.Z + hz))
			end
		end
	end
	for i, e in entries do
		if i <= JOIN then
			grow(e.Model)
		end
	end
	grow(spawnArea)
	local box = TS.Box()
	lo = R.Vector2.new(math.min(lo.X, box.Min.X), math.min(lo.Y, box.Min.Y))
	hi = R.Vector2.new(math.max(hi.X, box.Max.X), math.max(hi.Y, box.Max.Y))
	lo, hi = TB.PlateBox(entries, lo, hi)
	lo -= R.Vector2.new(MARGIN, MARGIN)
	hi += R.Vector2.new(MARGIN, MARGIN)
	local overlap = process.env.PLATE_OVERLAP and tonumber(process.env.PLATE_OVERLAP) or nil
	local tiles = TB.PlateTiles(lo, hi, overlap)
	-- as the Studio test: the point in each tile's CFrame (float32, as the engine's), against the tile's half size
	local frames = {}
	for _, t in tiles do
		table.insert(frames, { R.CFrame.new(t.Centre.X, -68, t.Centre.Y), R.Vector3.new(t.Size.X, 1, t.Size.Y) })
	end
	-- with SLACK studs to spare: a point exactly on a seam between two tiles (the 2026-11-26 tie) has none without the
	-- overlap, and float error then puts it on neither in the engine (Lune's rounding happens to fall the other way)
	local SLACK = 0.01
	local function covered(x, z)
		for _, f in frames do
			local l = f[1]:PointToObjectSpace(R.Vector3.new(x, -68, z))
			if math.abs(l.X) <= f[2].X / 2 - SLACK and math.abs(l.Z) <= f[2].Z / 2 - SLACK then
				return true
			end
		end
		return false
	end
	local pass, fail, big = 0, 0, 0
	for _, t in tiles do
		big = math.max(big, t.Size.X, t.Size.Y)
	end
	for _, e in entries do
		for _, part in e.Model:GetDescendants() do
			if part:IsA("BasePart") and part.Name == "Ground" then
				local cf, size = part.CFrame, part.Size
				local hx = math.abs(cf.RightVector.X) * size.X / 2
					+ math.abs(cf.LookVector.X) * size.Z / 2
					+ TEST_MARGIN
				local hz = math.abs(cf.RightVector.Z) * size.X / 2
					+ math.abs(cf.LookVector.Z) * size.Z / 2
					+ TEST_MARGIN
				local c = cf.Position
				for _, pt in
					{
						{ c.X - hx, c.Z - hz },
						{ c.X + hx, c.Z + hz },
						{ c.X - hx, c.Z + hz },
						{ c.X + hx, c.Z - hz },
						{ c.X, c.Z },
					}
				do
					if covered(pt[1], pt[2]) then
						pass += 1
					else
						fail += 1
						print(
							string.format(
								"PLATE TILES FAIL %s Ground point (%.3f, %.3f) on no tile",
								e.Model.Name,
								pt[1],
								pt[2]
							)
						)
					end
				end
			end
		end
	end
	if big > 2048 then
		fail += 1
		print(string.format("PLATE TILES FAIL a tile is %.2f studs, over a part's 2048", big))
	end
	print(string.format("PLATE TILES CHECKS pass=%d fail=%d (%d tiles)", pass, fail, #tiles))
	-- The sky arena's height (BOSS_EVENT_SPEC "Height"; owner 2026-11-27 "Raise World 2's arena"): every built track part's
	-- top under the dais stem's foot, Y - 120, as BossArenaTests arena_above_tallest_part reads the place.
	do
		local Arena = req(Shared.BossArenaConfig)
		local tallest, tallestName = -math.huge, "none"
		for _, m in models do
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					local cf, size = d.CFrame, d.Size
					local top = d.Position.Y
						+ math.abs(cf.RightVector.Y) * size.X / 2
						+ math.abs(cf.UpVector.Y) * size.Y / 2
						+ math.abs(cf.LookVector.Y) * size.Z / 2
					if top > tallest then
						tallest, tallestName = top, d:GetFullName()
					end
				end
			end
		end
		local limit = Arena.Y - 120
		print(
			string.format(
				"ARENA HEIGHT sky arena y %.0f: tallest part top %.1f (%s) under %.0f%s",
				Arena.Y,
				tallest,
				tallestName,
				limit,
				tallest < limit and "" or " FAIL"
			)
		)
	end
	-- Boss arena sites (BOSS_EVENT_SPEC "The Elf Mage", her site and the Golden King's): at least 1,500 studs from every
	-- plate tile by BossMageTests' clear_of_world_1500 measure (the XZ distance from the site's centre to the part's centre,
	-- less half the part's size; the tile is PLATE_Y studs thick, as the authored baseplate), and inside 8192. The sky
	-- arena's site is fixed (+Z 7000, owner) and has no such check.
	local Arena = req(Shared.BossArenaConfig)
	local PLATE_Y = 16
	for _, id in { "boss_mage", "boss_king" } do
		local site = Arena.For(id)
		local nearest, nearestName = math.huge, "none"
		for _, t in tiles do
			local d = (R.Vector2.new(t.Centre.X - site.Center.X, t.Centre.Y - site.Center.Z)).Magnitude
				- R.Vector3.new(t.Size.X, PLATE_Y, t.Size.Y).Magnitude / 2
			if d < nearest then
				nearest, nearestName = d, t.Name
			end
		end
		local reach = math.max(math.abs(site.Center.X), math.abs(site.Center.Z)) + site.WallRadius
		local ok = nearest >= 1500 and reach < 8192
		print(
			string.format(
				"ARENA SITE %s centre z %.0f: nearest tile %s %.1f (>= 1500), reach %.0f (< 8192)%s",
				id,
				site.Center.Z,
				nearestName,
				nearest,
				reach,
				ok and "" or " FAIL"
			)
		)
	end
end
-- World 2's seam (WORLD2_SPEC "World 2 track layout"; TerrainShape.EXACT_FAR): with laps 760 apart the gap midline lies
-- past the stamp, so the grid's nearest track and distance there must be the true ones (to the centre waypoints, <= 12
-- studs apart) within SEAM_TOL, and the nearest track the true one wherever the second is more than 2 SEAM_TOL farther.
if process.env.WORLD == "2" then
	local SEAM_TOL, pts = 4, {}
	for _, e in entries do
		for k, w in e.Layout.Waypoints do
			local p = e.Origin:PointToWorldSpace(w)
			table.insert(pts, { e.Number, p.X, p.Z })
		end
	end
	-- inside the grid only (the centre lines' box plus STAMP); past it the grid answers by its nearest edge node
	local box = { Min = R.Vector2.new(math.huge, math.huge), Max = R.Vector2.new(-math.huge, -math.huge) }
	for _, q in pts do
		box.Min = R.Vector2.new(math.min(box.Min.X, q[2]), math.min(box.Min.Y, q[3]))
		box.Max = R.Vector2.new(math.max(box.Max.X, q[2]), math.max(box.Max.Y, q[3]))
	end
	box.Min -= R.Vector2.one * TS.STAMP
	box.Max += R.Vector2.one * TS.STAMP
	local pass, fail, worst, seed = 0, 0, 0, 12345
	for _ = 1, 3000 do
		seed = (seed * 1103515245 + 12345) % 2147483648
		local x = box.Min.X + (seed / 2147483648) * (box.Max.X - box.Min.X)
		seed = (seed * 1103515245 + 12345) % 2147483648
		local z = box.Min.Y + (seed / 2147483648) * (box.Max.Y - box.Min.Y)
		local best, bestN, second = math.huge, nil, math.huge
		local near = {}
		for _, q in pts do
			local d = math.sqrt((q[2] - x) ^ 2 + (q[3] - z) ^ 2)
			if d < (near[q[1]] or math.huge) then
				near[q[1]] = d
			end
		end
		for n, d in near do
			if d < best then
				best, bestN, second = d, n, best
			elseif d < second then
				second = d
			end
		end
		if best > TS.STAMP + 16 and best < 600 then
			local zone, d = TS.Owner(x, z, bestN)
			local ok = math.abs(d - best) <= SEAM_TOL and (zone == bestN or second - best <= 2 * SEAM_TOL)
			worst = math.max(worst, math.abs(d - best))
			if ok then
				pass += 1
			else
				fail += 1
			end
		end
	end
	print(
		string.format(
			"W2 SEAM CHECKS pass=%d fail=%d worst %.1f studs%s",
			pass,
			fail,
			worst,
			fail > 0 and " FAIL" or ""
		)
	)
end
-- Track 7's sea (BIOME_ENVIRONMENT_SPEC 2.2 "Coast", WORLD2_SPEC): drawn water under every blockade ship, none under
-- the base of any other AntIsland prop but the shore cliffs, none in any road's
-- corridor (every 4th centre waypoint of every track, across W/2 + 24 each side every 8 studs), and every other zone's
-- terrain unchanged: a checksum of Column (height to 1/4 stud, material, water) on a 96-stud grid, points that are not
-- AntIsland's and not within the seam blend of it, against the value before the sea (SEA_OTHER_HASH).
if process.env.WORLD == "2" then
	local Themes = req(Shared.BiomeThemes)
	local SEA_OTHER_HASH = 946074408 -- re-pinned 2026-12-01: the Sakura Dojo Hub's hill ring and shaped zone 0 (design doc 4.43 "Sakura Dojo Hub" item 9, src/shared/HubTerrain.luau) legitimately reshape zone 0 and Track 1's hub-side ground; was 106734784 (before the sea, 2026-11-26); taken with the sea unchanged (Track 7's sea code untouched in this change). The sea must still not move other zones' terrain
	local seaN, ships, wet, dryCorr, wetCorr = nil, 0, 0, 0, 0
	local MIN_DRAWN, dryShips = 1, {} -- studs of drawn water under each sampled point
	local landProps, wetLand = 0, {}
	for i, e in entries do
		if e.Biome == "AntIsland" then
			seaN = e.Number
			for _, prop in models[i].Environment:GetChildren() do
				local k = tonumber(string.match(prop.Name, "^Placed_(%d+)$"))
				local row = k and Themes.AntIsland.Placed[k]
				if row and row[1] ~= "Ship" and row[1] ~= "Cliff" then
					-- the island's land: the sea is the ships' band, so every other prop's base is dry (the nest and its
					-- ants stand past the coast at a spiral corner, on the draft's grass)
					local b = e.Origin:PointToWorldSpace(R.Vector3.new(row[2], row[3], row[4]))
					landProps += 1
					if TS.DrawnWater(b.X, b.Z) > 0 then
						table.insert(wetLand, string.format("%s %s at %.0f,%.0f", prop.Name, row[1], b.X, b.Z))
					end
				end
				if k and Themes.AntIsland.Placed[k][1] == "Ship" then
					local ps = parts(prop)
					local c = R.Vector3.zero
					for _, part in ps do
						c += part.Position
					end
					c /= math.max(1, #ps)
					ships += 1
					-- the water the game's writer draws (TS.DrawnWater, the writer's own voxel rule), not Column's water
					-- level: a 2-stud sea had a level under every ship and no water voxel (Studio 2026-11-26, ships on
					-- sand). Under the centre and the hull's quarter points along and across it.
					local hull = ps[1]
					local along, across =
						hull.CFrame.LookVector * hull.Size.Z / 4, hull.CFrame.RightVector * hull.Size.X / 4
					local dry = 0
					for _, q in { c, c + along, c - along, c + across, c - across } do
						if TS.DrawnWater(q.X, q.Z) < MIN_DRAWN then
							dry += 1
						end
					end
					wet += dry == 0 and 1 or 0
					if dry > 0 and #dryShips < 4 then
						table.insert(
							dryShips,
							string.format("%s at %.0f,%.0f (%d of 5 points dry)", prop.Name, c.X, c.Z, dry)
						)
					end
				end
			end
		end
		for k = 1, #e.Layout.Waypoints, 4 do
			local w = e.Origin:PointToWorldSpace(e.Layout.Waypoints[k])
			local nxt = e.Origin:PointToWorldSpace(e.Layout.Waypoints[math.min(k + 1, #e.Layout.Waypoints)])
			local t = (nxt - w) * R.Vector3.new(1, 0, 1)
			if t.Magnitude > 1e-3 then
				local right = R.Vector3.new(-t.Unit.Z, 0, t.Unit.X)
				local half = e.Layout.Width / 2 + 24
				for off = -half, half, 8 do
					local q = w + right * off
					local _, waterY = TS.Column(q.X, q.Z)
					if waterY then
						wetCorr += 1
					else
						dryCorr += 1
					end
				end
			end
		end
	end
	local box, h, pts = TS.Box(), 0, 0
	for x = box.Min.X, box.Max.X, 96 do
		for z = box.Min.Y, box.Max.Y, 96 do
			local zone = TS.Zone(x, z)
			local own, dOwn = TS.Owner(x, z, zone)
			local _, dSea = TS.Owner(x, z, seaN)
			if zone ~= seaN and dSea - dOwn > 24 then
				local y, waterY, surface = TS.Column(x, z)
				local v = string.format("%d|%s|%s", math.round(y * 4), tostring(surface), tostring(waterY))
				for c = 1, #v do
					h = (h * 31 + string.byte(v, c)) % 2147483647
				end
				pts += 1
			end
		end
	end
	local hashOk = SEA_OTHER_HASH == nil or SEA_OTHER_HASH == h
	print(
		string.format(
			"W2 SEA ships %d, drawn water under %d%s%s",
			ships,
			wet,
			ships > 0 and wet == ships and "" or " FAIL",
			#dryShips > 0 and ": " .. table.concat(dryShips, ", ") or ""
		)
	)
	print(
		string.format(
			"W2 SEA land props %d, in drawn water %d%s",
			landProps,
			#wetLand,
			landProps > 0 and #wetLand == 0 and "" or " FAIL: " .. table.concat(wetLand, ", ", 1, math.min(#wetLand, 6))
		)
	)
	print(string.format("W2 SEA corridor points %d dry, %d wet%s", dryCorr, wetCorr, wetCorr == 0 and "" or " FAIL"))
	print(
		string.format(
			"W2 SEA other zones %d points, checksum %d%s",
			pts,
			h,
			hashOk and "" or " FAIL (was " .. tostring(SEA_OTHER_HASH) .. ")"
		)
	)
end
-- docs/BUGS.md w2-grass-through-road: the engine grows grass blades on Grass terrain taller than the 2 studs between the
-- corridor's top and the road's, so no column under a road, its walls or a paving slab (checkpoint apron, WinPad, VFX
-- floor: grassSlabRoots, owner ruling 2026-12-24; the hub lawn may be Grass) is Grass. Every waypoint, across the road
-- and its walls every 4 studs.
-- GRASS HUB (docs/BUGS.md hub-mound-grass-under-paving): no column under the Sakura Dojo Hub's paving cover
-- (HubTerrain.Cover over this world's HubRemodel: paths, plazas, polys, terraces, the koi pond, the court and the spawn
-- terrace, grown by the kerb and margin) is Grass, on the 4-stud columns TerrainBuilder writes, every one in the hub's reach.
do
	local HT = req(Shared.HubTerrain)
	local hubCover = HT.Remodel() and HT.Cover(HT.Remodel(), HT.Layout()) or nil
	local gpass, gfail, first = 0, 0, {}
	local function column(where, x, z)
		local _, _, material = TS.Column(x, z)
		if material == R.Enum.Material.Grass then
			gfail += 1
			first[where] = (first[where] or 0) + 1
		else
			gpass += 1
		end
	end
	for _, e in entries do
		local wps = e.Layout.WorldWaypoints
		for j = 1, #wps - 1 do
			local a, b = wps[j], wps[j + 1]
			local d = R.Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			if d.Magnitude > 1e-6 then
				local side = R.Vector3.new(-d.Unit.Z, 0, d.Unit.X)
				for o = -22, 22, 4 do
					column("track " .. e.Number, a.X + side.X * o, a.Z + side.Z * o)
				end
			end
		end
	end
	for _, root in grassSlabRoots do
		local parts = root:IsA("BasePart") and { root } or root:GetDescendants()
		for _, part in parts do
			if part:IsA("BasePart") then
				for _, sx in { -0.5, 0, 0.5 } do
					for _, sz in { -0.5, 0, 0.5 } do
						local p = part.CFrame * R.Vector3.new(part.Size.X * sx, 0, part.Size.Z * sz)
						column("clear slab", p.X, p.Z)
					end
				end
			end
		end
	end
	local hubPaved = 0 -- GRASS HUB (see the block's head)
	if hubCover then
		local reach = math.ceil((HT.FarRim() + HT.REACH) / 4) * 4 -- the hub's whole reach (HubTerrain.Prepare)
		for x = -reach + 2, reach, 4 do
			for z = -reach + 2, reach, 4 do
				if HT.Covered(hubCover, x, z) then
					hubPaved += 1
					column("hub paving", x, z)
				end
			end
		end
	end
	for where, n in first do
		print(string.format("GRASS FAIL %s %d columns", where, n))
	end
	if hubCover and hubPaved == 0 then
		gfail += 1 -- a cover map with no column sampled is a broken check, not a pass
	end
	print(
		string.format(
			"GRASS HUB paved columns %d%s",
			hubPaved,
			hubCover and hubPaved == 0 and " FAIL (no paving sampled)" or ""
		)
	)
	print(string.format("GRASS CHECKS pass %d fail %d", gpass, gfail))
	-- The collar (owner 2026-11-25, item 3: a brown strip of 2 to 4 studs): bare ground round a clear slab, as drawn
	-- (a bare column's centre plus half a voxel), stays within COLLAR_MAX of its real footprint (turned with it, not its
	-- world box), and no Grass column is nearer than COLLAR_MIN (half a voxel: a Grass voxel's square starts outside the
	-- slab). On the 4-stud columns TerrainBuilder writes. `raw` is the same Column with the Grass corridors swapped for
	-- Plastic, so bared columns can be told apart. Every slab must face a multiple of 90 degrees: on a turned slab a
	-- voxel's corner reaches 2.83 studs from its centre, and no strip keeps both bounds (that slab FAILs).
	local COLLAR_MAX, COLLAR_MIN, HALF_VOXEL = 4, 2, 2
	local Material = R.Enum.Material
	local slabs = {}
	for _, root in grassSlabRoots do
		for _, part in root:IsA("BasePart") and { root } or root:GetDescendants() do
			if part:IsA("BasePart") then
				local cf, half = part.CFrame, part.Size / 2
				local look = R.Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
				look = look.Magnitude > 1e-4 and look.Unit or R.Vector3.new(0, 0, -1)
				local yaw = math.deg(math.atan2(look.X, look.Z)) % 90
				if math.min(yaw, 90 - yaw) > 0.01 then
					print(string.format("GRASS COLLAR FAIL slab %s faces %.2f degrees off the grid", part.Name, yaw))
					gfail += 1
				end
				local right = R.Vector3.new(-look.Z, 0, look.X)
				local function extent(axis)
					return math.abs(cf.RightVector:Dot(axis)) * half.X
						+ math.abs(cf.UpVector:Dot(axis)) * half.Y
						+ math.abs(cf.LookVector:Dot(axis)) * half.Z
				end
				table.insert(slabs, {
					Part = part,
					P = cf.Position,
					R = right,
					L = look,
					HX = extent(right),
					HZ = extent(look),
				})
			end
		end
	end
	local function past(s, x, z) -- studs from the footprint (0 inside)
		local d = R.Vector3.new(x - s.P.X, 0, z - s.P.Z)
		local ex = math.max(math.abs(d:Dot(s.R)) - s.HX, 0)
		local ez = math.max(math.abs(d:Dot(s.L)) - s.HZ, 0)
		return math.sqrt(ex * ex + ez * ez)
	end
	local cells = {} -- "x,z" -> { x, z, distance to the nearest slab, that slab }
	for _, s in slabs do
		local reach = math.sqrt(s.HX * s.HX + s.HZ * s.HZ) + 24
		for x = math.floor((s.P.X - reach) / 4) * 4 + 2, s.P.X + reach, 4 do
			for z = math.floor((s.P.Z - reach) / 4) * 4 + 2, s.P.Z + reach, 4 do
				local key, d = x .. "," .. z, past(s, x, z)
				local c = cells[key]
				if d <= 24 and (not c or d < c[3]) then
					cells[key] = { x, z, d, s }
				end
			end
		end
	end
	local function eachGrassCorridor(f)
		for _, e in entries do
			local mats = TS.Profile(e.Number).Materials
			if mats and (mats.Corridor == Material.Grass or mats.Corridor == Material.Plastic) then
				f(mats)
			end
		end
	end
	local drawn = {}
	for key, c in cells do
		local _, _, m = TS.Column(c[1], c[2])
		drawn[key] = m
	end
	eachGrassCorridor(function(mats)
		mats.Corridor = Material.Plastic
	end)
	local wide, near, cpass, widest, closest, bands = 0, 0, 0, 0, math.huge, {}
	for key, c in cells do
		local x, z, d, m = c[1], c[2], c[3], drawn[key]
		local road = math.huge
		for _, e in entries do
			local _, away = TS.Owner(x, z, e.Number)
			road = math.min(road, away)
		end
		local _, _, raw = TS.Column(x, z)
		local grassy = raw == Material.Plastic or raw == Material.Grass
		if grassy and road > TS.BARE then
			local bare = m ~= Material.Grass
			if bare and d + HALF_VOXEL > COLLAR_MAX + 1e-3 then
				wide += 1
			elseif not bare and d <= COLLAR_MIN then
				near += 1
			else
				cpass += 1
			end
			if bare then
				widest = math.max(widest, d)
			else
				closest = math.min(closest, d)
			end
			if d > 0 and d <= 14 then
				local b = math.ceil(d)
				bands[b] = bands[b] or { 0, 0 }
				bands[b][bare and 1 or 2] += 1
			end
		end
	end
	eachGrassCorridor(function(mats)
		mats.Corridor = Material.Grass
	end)
	for b = 1, 14 do
		if bands[b] then
			print(string.format("GRASS COLLAR %d-%d studs past: bare %d grass %d", b - 1, b, bands[b][1], bands[b][2]))
		end
	end
	if process.env.COLLARYAW then
		for _, s in slabs do
			print("slab", s.Part.Name, math.deg(math.atan2(s.L.X, s.L.Z)), s.HX, s.HZ, s.P.X, s.P.Z)
		end
	end
	print(
		string.format(
			"GRASS COLLAR pass %d, bare drawn past %d studs %d, grass within %d studs %d; farthest bare column %.2f, nearest grass column %.2f",
			cpass,
			COLLAR_MAX,
			wide,
			COLLAR_MIN,
			near,
			widest,
			closest
		)
	)
	if wide + near > 0 then
		print("GRASS COLLAR FAIL")
		gfail += wide + near
	end
	if process.env.GRASSONLY then -- stop here: this block alone
		process.exit(gfail > 0 and 1 or 0)
	end
end
local function corridor(x, z)
	local _, _, _, _, limit = TS.Column(x, z)
	return limit == nil
end
-- corridor heights before any pad, every 4 studs inside the world box (skirt excluded)
local box = TS.Box()
local corr, ncorr = {}, 0
for x = box.Min.X + 900, box.Max.X - 900, 4 do
	for z = box.Min.Y + 900, box.Max.Y - 900, 4 do
		if corridor(x, z) then
			corr[x .. "," .. z] = TS.Height(x, z)
			ncorr += 1
		end
	end
end
local t0 = os.clock()
local moved, dropped = BD.SnapToTerrain(models)
print(string.format("snap %.1fs moved %d dropped %d", os.clock() - t0, moved, dropped))
perfStructure() -- PERF groups (above), on the snapped world
if process.env.WORLD == "2" then
	-- After SnapToTerrain, the props as the game ships them: (c) every kept draft placement stands where its raw draft
	-- row says (placedOk), and the pins (tools/lune/w2_road_warn_pins.json): Hits, one key per box road hit the
	-- exporter's triangle test cleared (a hit not on it is a FAIL, a pin no longer hit is STALE: a FAIL with
	-- PINSTRICT=1), and Dropped, per track the draft rows not kept (more is a FAIL, fewer is STALE). PIN=write
	-- rewrites the pins from this build, only when all 10 tracks ran; rerun it after any placement change.
	local tpass, tfail, ppass, pfail, pwarn = 0, 0, 0, 0, 0
	local function pcheck(ok, name)
		if ok then
			ppass += 1
		else
			pfail += 1
			print("W2 PIN FAIL " .. name)
		end
	end
	local nDropped, ran = {}, {}
	for i, e in entries do
		if table.find(W2_APPROVED, e.Biome) then
			ran[e.Biome] = true
			local raw, kept = freshDraft(e.Biome), 0
			for _, prop in models[i].Environment:GetChildren() do
				local k = tonumber(string.match(prop.Name, "^Placed_(%d+)$"))
				if k then
					kept += 1
					local row = raw.Placed[k]
					-- the game theme's def says whether its mesh takes the import turn (Kit.fromDraft)
					local gameDef = req(Shared.BiomeThemes)[e.Biome].Props[row[1]]
					local ok, why =
						placedOk(e.Origin, row, raw.Props[row[1]], prop, row[1], gameDef and gameDef.ImportTurn)
					if ok then
						tpass += 1
					else
						tfail += 1
						print(string.format("W2 TRANSFORM FAIL %s %s %s: %s", e.Biome, prop.Name, row[1], why))
					end
				end
			end
			nDropped[tostring(i)] = #raw.Placed - kept
		end
	end
	local PINS = ROOT .. "/tools/lune/w2_road_warn_pins.json"
	local okPins, pinText = pcall(fs.readFile, PINS)
	local pins = okPins and serde.decode("json", pinText) or {}
	pins.Hits, pins.Dropped = pins.Hits or {}, pins.Dropped or {}
	local keys = {}
	for key in w2Hits do
		table.insert(keys, key)
	end
	table.sort(keys)
	if process.env.PIN == "write" then
		if #entries ~= 10 then
			pcheck(false, string.format("PIN=write refused: %d of 10 tracks ran", #entries))
		else
			local old, now = {}, {}
			for _, key in pins.Hits do
				old[key] = true
			end
			for _, key in keys do
				now[key] = true
				if not old[key] then
					print("W2 PIN added " .. key)
				end
			end
			for _, key in pins.Hits do
				if not now[key] then
					print("W2 PIN removed " .. key)
				end
			end
			local quoted, drops = {}, {}
			for _, key in keys do
				table.insert(quoted, string.format("%q", key))
			end
			for t = 1, 10 do
				if nDropped[tostring(t)] then
					table.insert(drops, string.format('"%d": %d', t, nDropped[tostring(t)]))
				end
			end
			fs.writeFile(
				PINS,
				'{\n\t"Dropped": { '
					.. table.concat(drops, ", ")
					.. ' },\n\t"Hits": [\n\t\t'
					.. table.concat(quoted, ",\n\t\t")
					.. "\n\t]\n}\n"
			)
			print("W2 PIN written " .. PINS)
			okPins, pins = true, { Hits = keys, Dropped = nDropped }
		end
	end
	pcheck(okPins, "pins file exists (tools/lune/w2_road_warn_pins.json; PIN=write makes it)")
	local pinned = {}
	for _, key in pins.Hits do
		pinned[key] = true
	end
	for _, key in keys do
		if pinned[key] then
			pwarn += 1
			print("W2 ROAD WARN pinned box hit " .. key)
		else
			pcheck(false, "box hit not pinned (the exporter's triangle test did not see it): " .. key)
		end
	end
	for _, key in pins.Hits do
		local track = tonumber(string.match(key, " track (%d+) at "))
		if ran[string.match(key, "^%S+")] and track and track <= #entries and not w2Hits[key] then
			print("W2 PIN STALE " .. key)
			pcheck(not process.env.PINSTRICT, "stale pin (PINSTRICT=1): " .. key)
		end
	end
	for t, n in nDropped do
		local pin = pins.Dropped[t]
		pcheck(
			pin ~= nil and n <= pin,
			string.format("track %s drops %d draft placements, pinned %s", t, n, tostring(pin))
		)
		if pin and n < pin then
			print(string.format("W2 PIN STALE track %s drops %d, pinned %d", t, n, pin))
			pcheck(not process.env.PINSTRICT, "stale Dropped pin (PINSTRICT=1) for track " .. t)
		end
	end
	print(string.format("W2 TRANSFORM CHECKS pass=%d fail=%d", tpass, tfail))
	print(string.format("W2 PIN CHECKS pass=%d fail=%d warn=%d", ppass, pfail, pwarn))
end
local changed = 0
for k, h in corr do
	local x, z = k:match("(.-),(.*)")
	if TS.Height(tonumber(x), tonumber(z)) ~= h then
		changed += 1
	end
end
print("corridor cells", ncorr, "changed", changed)
for _, w in WARNS do
	print("WARN", w)
end

-- The drawn voxel surface: TerrainBuilder writes one column per 4-stud voxel, centred at 2 mod 4 (chunks start at
-- multiples of 256), and the smooth-terrain mesher interpolates between column centres (approximated bilinear)
local RES = 4
local colCache = {}
local function col(i, j)
	local k = i * 1e6 + j
	local h = colCache[k]
	if not h then
		h = TS.Height(i * RES + RES / 2, j * RES + RES / 2)
		colCache[k] = h
	end
	return h
end
local function drawn(x, z)
	local fx, fz = (x - RES / 2) / RES, (z - RES / 2) / RES
	local i, j = math.floor(fx), math.floor(fz)
	local u, v = fx - i, fz - j
	return (col(i, j) * (1 - u) + col(i + 1, j) * u) * (1 - v) + (col(i, j + 1) * (1 - u) + col(i + 1, j + 1) * u) * v
end

-- Worst float (base above ground) of a prop over its footprint on a 1-stud grid, by `ground`
local function gapOf(prop, ground)
	local cf, size = boxOf(prop)
	local baseY = cf.Position.Y - size.Y / 2
	local worst, wx, wz = 0, 0, 0
	for a = -size.X / 2, size.X / 2 + 0.01, 1 do
		for b = -size.Z / 2, size.Z / 2 + 0.01, 1 do
			local p = cf:PointToWorldSpace(R.Vector3.new(math.min(a, size.X / 2), 0, math.min(b, size.Z / 2)))
			local g = baseY - ground(p.X, p.Z)
			if g > worst then
				worst, wx, wz = g, p.X, p.Z
			end
		end
	end
	return worst, wx, wz, cf, size
end
local only = process.env.ONLY
local total = { n = 0, h = 0, v = 0 }
for _, m in models do
	local env = m:FindFirstChild("Environment")
	local n, overH, overV, worstH, worstV, wname, seated, inCorr = 0, 0, 0, 0, 0, "", 0, 0
	for _, prop in env:GetChildren() do
		if
			(prop:IsA("Model") or prop:IsA("BasePart")) -- PERF-04: a one-part prop is a bare part
			and (prop:GetAttribute("Pad") or prop:GetAttribute("Pinned"))
			and not prop:GetAttribute("Tunnel") -- on the tunnel floor, not the terrain (fw6 checks below)
		then
			local g = gapOf(prop, TS.Height)
			local gv, x, z, cf, size = gapOf(prop, drawn)
			local pinned = prop:GetAttribute("Pinned")
			if pinned or (only and math.max(g, gv) > 1) then
				print(
					string.format(
						"  %s %s pinned=%s gap %.2f voxel %.2f at (%.0f,%.0f) corridor=%s base %.2f centre (%.0f,%.0f) size %.0fx%.0f",
						m.Name,
						prop.Name,
						tostring(pinned),
						g,
						gv,
						x,
						z,
						tostring(corridor(x, z)),
						cf.Position.Y - size.Y / 2,
						cf.Position.X,
						cf.Position.Z,
						size.X,
						size.Z
					)
				)
			end
			if not pinned then
				n += 1
				-- road-seated: the footprint grown by one voxel reaches a corridor (base at CorridorLow, spec 3.2)
				seated += TS.CorridorLow(cf, size + R.Vector3.new(8, 0, 8)) and 1 or 0
				inCorr += TS.CorridorLow(cf, size) and 1 or 0
				overH += g > 1 and 1 or 0
				overV += gv > 1 and 1 or 0
				worstH = math.max(worstH, g)
				if gv > worstV then
					worstV, wname = gv, prop.Name
				end
			end
		end
	end
	total.n += n
	total.h += overH
	total.v += overV
	print(
		string.format(
			"%s: padded %d (in corridor %d, within a voxel %d), gap>1 Height %d (worst %.2f), voxel %d (worst %.2f %s)",
			m.Name,
			n,
			inCorr,
			seated,
			overH,
			worstH,
			overV,
			worstV,
			wname
		)
	)
end
print(string.format("TOTAL padded %d, gap>1 Height %d, voxel %d", total.n, total.h, total.v))

-- Identity check (fw5): one hash of every terrain column (every 8 studs, skirt excluded) and every prop pivot after
-- the snap. A change that must not move any biome compares it before and after (with TUNNEL unset).
do
	local h = 0
	local function mix(v)
		h = (h * 31 + v) % 2147483647
	end
	for x = box.Min.X + 900, box.Max.X - 900, 8 do
		for z = box.Min.Y + 900, box.Max.Y - 900, 8 do
			local y, w, m, c, l = TS.Column(x, z)
			mix(math.floor(y * 1000 + 0.5))
			mix(w and math.floor(w * 1000 + 0.5) or 7)
			mix(m.Value)
			mix(c and c.Value or 3)
			mix(l and math.floor(l * 1000) or 5)
		end
	end
	local props = 0
	for _, m in models do
		for _, prop in m:FindFirstChild("Environment"):GetChildren() do
			local p = prop:IsA("Model") and prop:GetPivot().Position or prop.Position
			mix(math.floor(p.X * 100 + 0.5) % 1000003)
			mix(math.floor(p.Y * 100 + 0.5) % 1000003)
			mix(math.floor(p.Z * 100 + 0.5) % 1000003)
			props += 1
		end
	end
	print(string.format("IDENTITY hash %d props %d", h, props))
	-- fw8: the same over the tracks whose biome has no Tunnel only (their props, and the columns in their corridors),
	-- so a tunnel change can show it leaves every other biome alone
	local Themes = req(Shared.BiomeThemes)
	local own, nOwn = {}, 0
	for _, e in entries do
		own[e.Number] = Themes[e.Biome] and Themes[e.Biome].Tunnel ~= nil
	end
	h = 0
	for x = box.Min.X + 900, box.Max.X - 900, 8 do
		for z = box.Min.Y + 900, box.Max.Y - 900, 8 do
			local A, dA = TS._sample(x, z)
			if A and own[A] == false and dA <= TS.CORRIDOR then
				local y, w, m = TS.Column(x, z)
				mix(math.floor(y * 1000 + 0.5))
				mix(w and math.floor(w * 1000 + 0.5) or 7)
				mix(m.Value)
			end
		end
	end
	for _, e in entries do
		if own[e.Number] == false then
			for _, prop in e.Model:FindFirstChild("Environment"):GetChildren() do
				local p = prop:IsA("Model") and prop:GetPivot().Position or prop.Position
				mix(math.floor(p.X * 100 + 0.5) % 1000003)
				mix(math.floor(p.Y * 100 + 0.5) % 1000003)
				mix(math.floor(p.Z * 100 + 0.5) % 1000003)
				nOwn += 1
			end
		end
	end
	print(string.format("IDENTITY no-tunnel tracks hash %d props %d", h, nOwn))
	-- per track: its corridor columns, then its props (to find what a change moved)
	local per = {}
	for x = box.Min.X + 900, box.Max.X - 900, 8 do
		for z = box.Min.Y + 900, box.Max.Y - 900, 8 do
			local A, dA = TS._sample(x, z)
			if A and dA <= TS.CORRIDOR then
				local y = TS.Column(x, z)
				per[A] = ((per[A] or 0) * 31 + math.floor(y * 1000 + 0.5)) % 2147483647
			end
		end
	end
	local line = {}
	for _, e in entries do
		local ph = 0
		for _, prop in e.Model:FindFirstChild("Environment"):GetChildren() do
			local p = prop:IsA("Model") and prop:GetPivot().Position or prop.Position
			ph = (ph * 31 + math.floor(p.X * 100 + 0.5) % 1000003) % 2147483647
			ph = (ph * 31 + math.floor(p.Y * 100 + 0.5) % 1000003) % 2147483647
			ph = (ph * 31 + math.floor(p.Z * 100 + 0.5) % 1000003) % 2147483647
		end
		table.insert(line, string.format("%d:%d/%d", e.Number, per[e.Number] or 0, ph))
	end
	print("IDENTITY per track (corridor/props) " .. table.concat(line, " "))
	if process.env.DUMP then -- DUMP=<file>: every prop's pivot, to diff two runs
		local out = {}
		for _, e in entries do
			for _, prop in e.Model:FindFirstChild("Environment"):GetChildren() do
				local p = prop:IsA("Model") and prop:GetPivot().Position or prop.Position
				table.insert(out, string.format("%d %s %.2f %.2f %.2f", e.Number, prop.Name, p.X, p.Y, p.Z))
			end
		end
		fs.writeFile(process.env.DUMP, table.concat(out, "\n"))
	end
end

-- Tunnel checks (spec 3.5, TUNNEL=1): every 4 studs inside each tunnel segment's inner box the terrain column has
-- its hollow, floor at most road Y - 1 and earth only above the ceiling; every 20 studs a ray up from the road
-- centre hits a tunnel part no lower than road Y + 12; no tunnel part within CLEARANCE of a checkpoint or WinPad;
-- and the nearest other track's centre line beside each bay.
do
	local Tunnel = req(Shared.Tunnel)
	local Themes = req(Shared.BiomeThemes)
	for _, e in entries do
		local def = Themes[e.Biome].Tunnel
		local folder = e.Model:FindFirstChild("Tunnel")
		if def and folder then
			local segs, s0, s1, total, prof = Tunnel.Segments(e.Layout, e.Origin, def)
			-- fw8: a segment's inner half-width on `sgn`'s side at piece-local z (From at +Length / 2, To at -)
			local function wallAt(seg, sgn, z)
				local a, b = sgn < 0 and seg.LeftA or seg.RightA, sgn < 0 and seg.LeftB or seg.RightB
				local u = math.clamp(0.5 - z / seg.Length, 0, 1)
				return a + (b - a) * u
			end
			local bad, worst, samples = 0, math.huge, 0
			for _, seg in segs do
				local half = seg.Length / 2
				for t = -half, half, 4 do
					for x = -seg.Left + 1, seg.Right - 1, 4 do
						local p = seg.CFrame * R.CFrame.new(x, 0, -t)
						local road = p.Position.Y
						local y, _, _, _, _, lo, hi = TS.Column(p.Position.X, p.Position.Z)
						samples += 1
						local floor = lo or y
						local ok = floor <= road - 1
							and (y <= road - 1 or (hi and hi >= road + seg.Height + Tunnel.CEILING))
						if not ok then
							bad += 1
							if bad <= 5 then
								print(
									string.format(
										"  terrain in tunnel box at (%.0f,%.0f) road %.1f top %.1f lo %s hi %s",
										p.Position.X,
										p.Position.Z,
										road,
										y,
										tostring(lo),
										tostring(hi)
									)
								)
							end
						end
						if hi then
							worst = math.min(worst, hi - road)
						end
					end
				end
			end
			print(
				string.format(
					"TUNNEL %s box: %d samples, %d with terrain, lowest hollow top %.1f above road (span %.0f-%.0f of %.0f)",
					e.Model.Name,
					samples,
					bad,
					worst,
					s0,
					s1,
					total
				)
			)
			-- rays up every 20 studs along the centre line inside the span
			local parts = {}
			for _, d in folder:GetDescendants() do
				if d:IsA("BasePart") and d.CanQuery then
					table.insert(parts, d)
				end
			end
			local HIT -- the part the last ray hit
			local function rayUp(o)
				local best = math.huge
				for _, part in parts do
					local c = part.CFrame
					if
						math.abs(c.Position.X - o.X) < part.Size.Magnitude
						and math.abs(c.Position.Z - o.Z) < part.Size.Magnitude
					then
						local lo, ld = c:PointToObjectSpace(o), c:VectorToObjectSpace(R.Vector3.new(0, 1, 0))
						local t0, t1 = 0, 200
						for _, ax in { "X", "Y", "Z" } do
							local h = part.Size[ax] / 2
							if math.abs(ld[ax]) < 1e-9 then
								if math.abs(lo[ax]) > h then
									t0 = math.huge
								end
							else
								local a, b = (-h - lo[ax]) / ld[ax], (h - lo[ax]) / ld[ax]
								t0, t1 = math.max(t0, math.min(a, b)), math.min(t1, math.max(a, b))
							end
						end
						if t0 <= t1 and t0 < best then
							best, HIT = t0, part.Name
						end
					end
				end
				return best
			end
			local low, rays, open = math.huge, 0, 0
			for _, seg in segs do
				local s = math.ceil(seg.From / 20) * 20
				while s < seg.To do
					local p = (seg.CFrame * R.CFrame.new(0, 0.5, -(s - (seg.From + seg.To) / 2) / seg.Flat)).Position
					local d = rayUp(p) + 0.5
					rays += 1
					if d < 12 or d == math.huge then
						print(
							string.format(
								"  ray at s %.0f (%.0f,%.1f,%.0f): %.1f %s",
								s,
								p.X,
								p.Y,
								p.Z,
								d,
								tostring(HIT)
							)
						)
					end
					if d == math.huge then
						open += 1
					else
						low = math.min(low, d)
					end
					s += 20
				end
			end
			print(
				string.format(
					"TUNNEL %s rays: %d, open %d, lowest ceiling %.1f above road (need >= 12)",
					e.Model.Name,
					rays,
					open,
					low
				)
			)
			-- clearance to every checkpoint and WinPad (world AABBs, conservative)
			local function aabb(part)
				local cf, size = part.CFrame, part.Size
				local half = (cf.RightVector * size.X):Abs() / 2
					+ (cf.UpVector * size.Y):Abs() / 2
					+ (cf.LookVector * size.Z):Abs() / 2
				return cf.Position - half, cf.Position + half
			end
			local pads = {}
			for _, m in models do
				for _, name in { "CheckpointArea", "WinPad" } do
					local p = m:FindFirstChild(name, true)
					if p then
						local lo, hi = aabb(p)
						table.insert(pads, {
							lo - R.Vector3.one * BD.CLEARANCE,
							hi + R.Vector3.one * BD.CLEARANCE,
							m.Name .. "." .. name,
						})
					end
				end
			end
			local near = 0
			for _, part in parts do
				local lo, hi = aabb(part)
				for _, b in pads do
					if
						lo.X < b[2].X
						and hi.X > b[1].X
						and lo.Y < b[2].Y
						and hi.Y > b[1].Y
						and lo.Z < b[2].Z
						and hi.Z > b[1].Z
					then
						near += 1
						print("  tunnel part near", b[3], part.Name)
					end
				end
			end
			print(string.format("TUNNEL %s parts within CLEARANCE of a checkpoint or WinPad: %d", e.Model.Name, near))
			-- fw8: Studio test 1's corridor_clear on this track, offline. Centre line resampled every 20 studs (and every
			-- waypoint); each voxel column (centres at 2 mod 4) within road half-width + CLEARANCE of the segment to the
			-- neighbouring samples, filled as TerrainBuilder writes it (occupancy LIFT lower, the hollow from lo to hi);
			-- a hit is any filled voxel whose top is above the sample's road Y - 0.5 and whose bottom is below road Y + 12.
			do
				local lift = 2 -- TerrainBuilder.LIFT (server module, not loaded here)
				local wps, pts = e.Layout.WorldWaypoints, {}
				table.insert(pts, wps[1])
				for i = 2, #wps do
					local a, b = wps[i - 1], wps[i]
					local len = (b - a).Magnitude
					local at = 20
					while at < len do
						table.insert(pts, a:Lerp(b, at / len))
						at += 20
					end
					table.insert(pts, b)
				end
				local reach = e.Layout.Width / 2 + BD.CLEARANCE
				local hits, first, colMemo = 0, nil, {}
				local function column(x, z)
					local k = x .. "," .. z
					if not colMemo[k] then
						colMemo[k] = table.pack(TS.Column(x, z))
					end
					return colMemo[k]
				end
				-- fw9: TerrainBuilder.writeChunk writes voxels only from its chunk's y0 (a voxel under the lowest column)
				-- and FillBlocks Rock below; y0 must come from the hollow floors too, or the hollow under earth fills
				local chunkMemo = {}
				local function chunkY0(x, z)
					local cx, cz = math.floor(x / 256) * 256, math.floor(z / 256) * 256
					local k = cx .. "," .. cz
					if not chunkMemo[k] then
						local low = math.huge
						for ix = cx + 2, cx + 256, 4 do
							for iz = cz + 2, cz + 256, 4 do
								local c = column(ix, iz)
								low = math.min(low, c[6] or c[1]) -- the top, or the hollow floor (fw9)
							end
						end
						chunkMemo[k] = math.floor(low / 4) * 4 - 4
					end
					return chunkMemo[k]
				end
				for i, p in pts do
					local a, b = pts[math.max(1, i - 1)], pts[math.min(#pts, i + 1)]
					local lo, hi = p.Y - 0.5, p.Y + 12
					local bad = false
					for cx = math.floor((p.X - reach) / 4) * 4 + 2, p.X + reach, 4 do
						for cz = math.floor((p.Z - reach) / 4) * 4 + 2, p.Z + reach, 4 do
							local dx, dz = b.X - a.X, b.Z - a.Z
							local len2 = dx * dx + dz * dz
							local u = len2 > 1e-9 and math.clamp(((cx - a.X) * dx + (cz - a.Z) * dz) / len2, 0, 1) or 0
							if R.Vector2.new(a.X + dx * u - cx, a.Z + dz * u - cz).Magnitude <= reach then
								local c = column(cx, cz)
								local y, w, tlo, thi = c[1], c[2], c[6], c[7]
								for yb = math.floor(lo / 4) * 4 - 4, hi, 4 do
									local inHole = tlo and yb < thi
									local o = math.clamp(((inHole and tlo or y) - lift - yb) / 4, 0, 1)
									if yb < chunkY0(cx, cz) then
										o = 1 -- the chunk's Rock FillBlock
									end
									local top = o > 0 and yb + o * 4
									if not top and w and not inHole and yb < w - lift then
										top = yb + math.clamp((w - lift - yb) / 4, 0, 1) * 4
									end
									if top and top > lo and yb < hi then
										bad = true
										first = first
											or string.format(
												"%.0f,%.1f,%.0f road %.1f (column top %.1f hollow %s-%s)",
												cx,
												top,
												cz,
												p.Y,
												y,
												tostring(tlo),
												tostring(thi)
											)
									end
								end
							end
						end
					end
					hits += bad and 1 or 0
				end
				print(
					string.format(
						"TUNNEL %s corridor_clear: %d samples, %d hits (first %s)",
						e.Model.Name,
						#pts,
						hits,
						tostring(first)
					)
				)
			end
			-- room beside each bay, per side: the nearest other track's centre line from the bay's outer wall
			for _, bay in def.Bays or {} do
				local room = { L = math.huge, R = math.huge }
				for _, seg in segs do
					local m = (seg.From + seg.To) / 2
					if (seg.BayLeft or seg.BayRight) and m >= bay.From * total and m < bay.To * total then
						for _, o in entries do
							if o ~= e then
								for _, w in o.Layout.WorldWaypoints do
									local l = seg.CFrame:PointToObjectSpace(w)
									if math.abs(l.Z) <= seg.Length / 2 + 40 then
										local key = l.X < 0 and "L" or "R"
										local edge = (key == "L" and seg.Left or seg.Right) + Tunnel.WALL
										room[key] = math.min(room[key], math.abs(l.X) - edge)
									end
								end
							end
						end
					end
				end
				print(
					string.format(
						"TUNNEL bay %.2f-%.2f %s depth %d: outer wall to another road centre: left %.0f, right %.0f",
						bay.From,
						bay.To,
						bay.Side,
						bay.Depth,
						room.L,
						room.R
					)
				)
			end
			-- fw6 1(a): every prop of a non-Surface layer (attribute Tunnel) has all 8 box corners inside the walls
			-- under the ceiling, at road level within Width / 2 or on a bay platform (road + PLATFORM) past it; any
			-- other prop but the gate must come from a Surface layer. 1(b): each pinned hero stands in a bay, on the
			-- side of that bay. The gate stands before the start portal.
			-- a box corner (or the base centre, `floor`: it stands on the road or the platform) is inside: across
			-- the walls, under the ceiling, on a bay side past Width / 2. A prop on a slope is flat, so only its base
			-- centre is held to the floor. A segment reaches past its ends by the bend's wedge (as Tunnel parts do).
			local half = Tunnel.Edge(def, prof) -- fw8: the bay platform's road-side edge
			local function inside(p, floor, reach)
				local eps = 0.05 + Tunnel.CHORD_Y
				for _, seg in segs do
					local l = seg.CFrame:PointToObjectSpace(p)
					local x, y = l.X, l.Y
					if math.abs(l.Z) <= seg.Length / 2 + 1 + math.abs(x) * math.max(seg.TanStart, seg.TanEnd) then
						local bay = if x < 0 then seg.BayLeft else seg.BayRight
						-- fw8: past the platform edge only a bay has a platform; elsewhere the floor runs to the wall
						local floorY = bay and math.abs(x) > half + eps and Tunnel.PLATFORM or 0
						if
							x >= -wallAt(seg, -1, l.Z) - eps
							and x <= wallAt(seg, 1, l.Z) + eps
							and y <= seg.Height + eps
							-- a flat base on a pitched segment: off by up to sin(pitch) x its reach
							and (not floor or math.abs(y - floorY) <= eps + math.sqrt(1 - seg.Flat ^ 2) * reach)
						then
							return true, x, floorY
						end
					end
				end
				return false
			end
			local nIn, nBay, nOut, nOther, pins, pinsOk = 0, 0, 0, 0, 0, 0
			for _, prop in e.Model:FindFirstChild("Environment"):GetChildren() do
				if prop:GetAttribute("FightScene") then
					continue -- its dome is sunk into the platform; checked below
				elseif prop:GetAttribute("Tunnel") then
					-- every part's 8 corners (the model box here is oriented like its first part, which may be turned)
					local ok, lowY, cx, cz, n, pts = true, math.huge, 0, 0, 0, {}
					for _, part in propParts(prop) do
						if not part:IsA("BasePart") then
							continue
						end
						for _, c in { -1, 1 } do
							for _, d in { -1, 1 } do
								for _, f in { -1, 1 } do
									local p = part.CFrame:PointToWorldSpace(R.Vector3.new(c, d, f) * part.Size / 2)
									ok = ok and inside(p)
									lowY = math.min(lowY, p.Y)
									table.insert(pts, p)
								end
							end
						end
						cx, cz, n = cx + part.Position.X, cz + part.Position.Z, n + 1
					end
					local reach = 0
					for _, p in pts do
						reach = math.max(reach, R.Vector2.new(p.X - cx / n, p.Z - cz / n).Magnitude)
					end
					local okBase, x, floorY = inside(R.Vector3.new(cx / n, lowY, cz / n), true, reach)
					ok = ok and okBase
					local size = select(2, boxOf(prop))
					local onBay = floorY == Tunnel.PLATFORM -- fw8: raised onto a bay platform
					nIn += ok and 1 or 0
					nOut += ok and 0 or 1
					nBay += (ok and onBay) and 1 or 0
					if not ok and nOut <= 5 then
						-- the first corner outside, in the piece-local frame of the nearest segment along it
						local why = ""
						for _, p in pts do
							if not inside(p) then
								local best, bl
								for _, seg in segs do
									local l = seg.CFrame:PointToObjectSpace(p)
									if
										math.abs(l.Z) <= seg.Length / 2 + 1
										and (not best or math.abs(l.X) < math.abs(bl.X))
									then
										best, bl = seg, l
									end
								end
								why = best
										and string.format(
											"corner x %.2f y %.2f z %.1f of %.1f; wall %.2f / %.2f, height %.1f, s %.0f-%.0f",
											bl.X,
											bl.Y,
											bl.Z,
											best.Length,
											-wallAt(best, -1, bl.Z),
											wallAt(best, 1, bl.Z),
											best.Height,
											best.From,
											best.To
										)
									or "no segment"
								break
							end
						end
						if why == "" then
							local b = R.Vector3.new(cx / n, lowY, cz / n)
							local best, bl
							for _, seg in segs do
								local l = seg.CFrame:PointToObjectSpace(b)
								if
									math.abs(l.Z) <= seg.Length / 2 + 1 and (not best or math.abs(l.X) < math.abs(bl.X))
								then
									best, bl = seg, l
								end
							end
							why = best
									and string.format(
										"base not on the floor: x %.2f y %.2f, bay %s, s %.0f-%.0f, flat %.3f",
										bl.X,
										bl.Y,
										tostring(if bl.X < 0 then best.BayLeft else best.BayRight),
										best.From,
										best.To,
										best.Flat
									)
								or "base not on the floor"
						end
						print(
							string.format(
								"  prop %s not inside the tunnel (size %s): %s",
								prop.Name,
								tostring(size),
								why
							)
						)
					end
					if prop:GetAttribute("Pinned") then
						pins += 1
						pinsOk += (ok and onBay) and 1 or 0
						print(
							string.format(
								"  pinned %s inside=%s side x %.1f on bay=%s",
								prop.Name,
								tostring(ok),
								x or 0,
								tostring(onBay)
							)
						)
					end
				elseif prop.Name ~= "Gate" then
					nOther += 1
				end
			end
			local gateAt = "none"
			local g = e.Model:FindFirstChild("Environment"):FindFirstChild("Gate")
			if g and #segs > 0 then
				local l = segs[1].CFrame:PointToObjectSpace(g:FindFirstChild("GateBeam").Position)
				gateAt = string.format("%.1f studs before the portal face", l.Z - segs[1].Length / 2)
			end
			print(
				string.format(
					"TUNNEL %s props: inside %d (on bays %d), not inside %d, not tunnel (Surface) %d; pinned in their bay %d/%d; gate %s",
					e.Model.Name,
					nIn,
					nBay,
					nOut,
					nOther,
					pinsOk,
					pins,
					gateAt
				)
			)
			-- fw8 (owner 2026-11-01, very wide throughout): the per-side inner width outside bays (by length), the
			-- ceiling outside bays, the terrain box (walls + MARGIN) and every tunnel part's footprint against other
			-- tracks' corridors (CORRIDOR from their centre lines), and the props: per 100 studs, the longest stretch
			-- without one per side, and corners in the running lane (road half-width) or its clearance (+ wall +
			-- CLEARANCE)
			do
				local W, MG = Tunnel.WALL, Tunnel.MARGIN
				local st = {}
				for _, key in { "L", "R" } do
					st[key] = { lo = math.huge, hi = -math.huge, sum = 0, len = 0 }
				end
				local cLo, cHi, mainLen = math.huge, -math.huge, 0
				for _, seg in segs do
					local len = seg.To - seg.From
					for key, w in
						{ L = { seg.BayLeft, seg.LeftA, seg.LeftB }, R = { seg.BayRight, seg.RightA, seg.RightB } }
					do
						if not w[1] then
							local t = st[key]
							t.lo, t.hi = math.min(t.lo, w[2], w[3]), math.max(t.hi, w[2], w[3])
							t.sum += (w[2] + w[3]) / 2 * len
							t.len += len
						end
					end
					if not (seg.BayLeft or seg.BayRight) then
						cLo, cHi = math.min(cLo, seg.Height), math.max(cHi, seg.Height)
						mainLen += len
					end
				end
				for _, key in { "L", "R" } do
					local t = st[key]
					print(
						string.format(
							"TUNNEL %s width %s (half, outside bays): min %.1f avg %.1f max %.1f (target %.0f)",
							e.Model.Name,
							key == "L" and "left" or "right",
							t.lo,
							t.sum / math.max(1, t.len),
							t.hi,
							(def.Width or 60) / 2
						)
					)
				end
				local short = 0 -- stations whose raw room is below the width built (clamped to the road's minimum)
				for _, key in { "L", "R" } do
					for i, v in prof.Raw[key] do
						short += v < prof.Main[key][i] - 0.01 and 1 or 0
					end
				end
				print(
					string.format(
						"TUNNEL %s ceiling outside bays %.1f-%.1f; %d segments; stations short of room %d",
						e.Model.Name,
						cLo,
						cHi,
						#segs,
						short
					)
				)
				-- a point in another track's corridor, as TerrainShape decides it: that track is the nearest and within
				-- CORRIDOR (the junction with the previous and next track is this track's own ground)
				local function crosses(p)
					local A, dA = TS._sample(p.X, p.Y)
					if A and A ~= e.Number and dA <= TS.CORRIDOR then
						return "track " .. A
					end
					return nil
				end
				local boxHits, boxFirst = 0, nil
				for _, seg in segs do
					local cf = seg.CFrame
					local f = R.Vector2.new(cf.LookVector.X, cf.LookVector.Z).Unit
					local rv = R.Vector2.new(-f.Y, f.X)
					local c = R.Vector2.new(cf.Position.X, cf.Position.Z)
					local hz = seg.Length * seg.Flat / 2 + MG
					for z = -hz, hz + 0.01, 4 do
						for _, x in { -(seg.Left + W + MG), seg.Right + W + MG } do
							local who = crosses(c + f * math.min(z, hz) + rv * x)
							if who then
								boxHits += 1
								boxFirst = boxFirst or string.format("%s at s %.0f x %.0f", who, seg.From, x)
							end
						end
					end
				end
				local partHits, portalHits, partFirst = 0, 0, nil
				for _, part in folder:GetDescendants() do
					if part:IsA("BasePart") then
						local hx, hz = part.Size.X / 2, part.Size.Z / 2
						local hit
						-- the footprint's outline every 4 studs or less
						local function probe(x, z)
							local w = part.CFrame:PointToWorldSpace(R.Vector3.new(x, 0, z))
							hit = hit or crosses(R.Vector2.new(w.X, w.Z))
						end
						local nx, nz = math.ceil(hx / 2), math.ceil(hz / 2)
						for k = 0, nx do
							probe(-hx + 2 * hx * k / nx, -hz)
							probe(-hx + 2 * hx * k / nx, hz)
						end
						for k = 0, nz do
							probe(-hx, -hz + 2 * hz * k / nz)
							probe(hx, -hz + 2 * hz * k / nz)
						end
						if hit then
							if part.Name:match("^Portal") then
								portalHits += 1
							else
								partHits += 1
							end
							partFirst = partFirst or (part.Name .. " in " .. hit)
						end
					end
				end
				print(
					string.format(
						"TUNNEL %s corridor crossings: box samples %d (%s), parts %d, portal parts %d (%s)",
						e.Model.Name,
						boxHits,
						tostring(boxFirst),
						partHits,
						portalHits,
						tostring(partFirst)
					)
				)
				-- props: track position and side of each tunnel prop's pivot, and its part corners against the lane
				local function locate(p, from, to)
					local best, bi, bl
					for k = from or 1, to or #segs do
						local seg = segs[k]
						local l = seg.CFrame:PointToObjectSpace(p)
						if math.abs(l.Z) <= seg.Length / 2 + 2 and math.abs(l.Y) < 60 then
							if not best or math.abs(l.X) < best then
								best, bi, bl = math.abs(l.X), k, l
							end
						end
					end
					return bi, bl
				end
				local roadHalf = e.Layout.Width / 2
				local at = { L = {}, R = {} }
				local nMain, nAll, inLane, inClear = 0, 0, 0, 0
				for _, prop in e.Model:FindFirstChild("Environment"):GetChildren() do
					if prop:GetAttribute("Tunnel") and not prop:GetAttribute("FightScene") then
						local k, l = locate(prop:GetPivot().Position)
						if k then
							local seg = segs[k]
							local sAt = (seg.From + seg.To) / 2 - l.Z * seg.Flat
							local key = l.X < 0 and "L" or "R"
							table.insert(at[key], sAt)
							nAll += 1
							nMain += ((key == "L" and seg.BayLeft) or (key == "R" and seg.BayRight)) and 0 or 1
							local lane, clear = false, false
							for _, part in propParts(prop) do
								if part:IsA("BasePart") then
									for _, c in { { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } } do
										local w = part.CFrame:PointToWorldSpace(
											R.Vector3.new(c[1] * part.Size.X / 2, 0, c[2] * part.Size.Z / 2)
										)
										local _, q = locate(w, math.max(1, k - 3), math.min(#segs, k + 3))
										local x = q and math.abs(q.X) or math.huge
										lane = lane or x < roadHalf
										clear = clear or x < roadHalf + 2 + BD.CLEARANCE
									end
								end
							end
							inLane += lane and 1 or 0
							inClear += clear and 1 or 0
						end
					end
				end
				local gaps = {}
				for key, list in at do
					table.sort(list)
					local prev, worst = s0, 0
					for _, v in list do
						worst, prev = math.max(worst, v - prev), v
					end
					gaps[key] = math.max(worst, s1 - prev)
				end
				print(
					string.format(
						"TUNNEL %s tunnel props %d (outside bays %d): %.2f per 100 studs (outside bays %.2f per 100 studs of main tunnel); longest stretch without a prop: left %.0f, right %.0f; in the running lane %d, within the road clearance %d",
						e.Model.Name,
						nAll,
						nMain,
						nAll / (s1 - s0) * 100,
						nMain / math.max(1, mainLen) * 100,
						gaps.L,
						gaps.R,
						inLane,
						inClear
					)
				)
			end
			-- fw7: the fight scene is built (and survived Prune), and every part corner at or above the platform top
			-- is inside the bay box on its side: past Width / 2 on a bay segment, under the ceiling, inside the wall
			local scene = Themes[e.Biome].FightScene
			local group = e.Model:FindFirstChild("Environment"):FindFirstChild("FightScene")
			if scene then
				local sgn = scene.Side == "Right" and 1 or -1
				local corners, outBay, ceil, wall, nParts = 0, 0, 0, 0, 0
				for _, part in group and group:GetDescendants() or {} do
					if part:IsA("BasePart") then
						nParts += 1
						for _, c in { -1, 1 } do
							for _, d in { -1, 1 } do
								for _, f in { -1, 1 } do
									local p = part.CFrame:PointToWorldSpace(R.Vector3.new(c, d, f) * part.Size / 2)
									-- the nearest segment across whose length the corner lies (other turns of the track
									-- may line up along Z too)
									local found
									for _, seg in segs do
										local l = seg.CFrame:PointToObjectSpace(p)
										if
											math.abs(l.Z) <= seg.Length / 2 + 1
											and math.abs(l.Y) < 60
											and (not found or math.abs(l.X) < math.abs(found[2].X))
										then
											found = { seg, l }
										end
									end
									if found and found[2].Y >= Tunnel.PLATFORM - 0.05 then
										local seg, l = found[1], found[2]
										corners += 1
										local bay = if sgn < 0 then seg.BayLeft else seg.BayRight
										local inner = wallAt(seg, sgn, l.Z)
										if l.Y > seg.Height + 0.05 then
											ceil += 1
										end
										if l.X * sgn > inner + 0.05 then
											wall += 1
										end
										if not bay or l.X * sgn < half - 0.05 or l.X * sgn > inner + 0.05 then
											outBay += 1
										end
									elseif not found then
										outBay += 1
									end
								end
							end
						end
					end
				end
				print(
					string.format(
						"FIGHT %s built %s: items %s (no Def %s), parts %d, emitters %s, beams %s, lights %s, effects skipped %s; corners checked %d, outside the bay box %d, ceiling clip %d, wall clip %d",
						e.Model.Name,
						tostring(group ~= nil),
						tostring(group and group:GetAttribute("Items")),
						tostring(group and group:GetAttribute("MissingItems")),
						nParts,
						tostring(group and group:GetAttribute("Emitter")),
						tostring(group and group:GetAttribute("Beam")),
						tostring(group and group:GetAttribute("Light")),
						tostring(group and group:GetAttribute("Skipped")),
						corners,
						outBay,
						ceil,
						wall
					)
				)
			end
		end
	end
end
perfLateBuild() -- PERF LATEBUILD last: it prunes and snaps Tracks 6-10 again
process.exit(failed and 1 or 0)
