--!nonstrict
-- Offline test of Client/BiomeMeshes, lane C (docs/BIOME_DRESSING_SPEC.md "Assets" item 2, BIOME_ENVIRONMENT_SPEC section
-- 8). A model tagged "BiomeMesh" with attribute Mesh = "<Biome>_<Prop>" and a MeshBounds box gets the baked mesh while it
-- is within LOAD_DISTANCE of the camera: meshes are built nearest first, one per key (props sharing a key share it), the
-- shown MeshPart sits on MeshBounds, is tagged BiomeAsset and hides the fallback parts. When the EditableMesh budget is
-- full the farther props keep their fallback parts. When no prop of a key is in range its mesh is destroyed (freeing the
-- budget at once) and the fallback parts show again; the freed budget then goes to the next nearest key.
-- LOAD_DISTANCE is read from the source (the spec marks it placeholder). BiomeMeshCodec.Build is replaced by a stub with
-- the same contract (an EditableMesh from AssetService:CreateEditableMesh, nil when the budget is full); the stub
-- AssetService has a fixed EditableMesh budget that EditableMesh:Destroy frees.
-- BiomeMeshes runs with stubbed services, a translation-only CFrame and fake instances; task.wait is driven by the test.
-- Run from the repo root: `lune run tools/lune/biome_meshes_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/BiomeMeshes.client.luau")
local LOAD_DISTANCE = tonumber(string.match(SOURCE, "\nlocal LOAD_DISTANCE = ([%d%.]+)"))
assert(LOAD_DISTANCE and LOAD_DISTANCE > 0, "LOAD_DISTANCE not found in BiomeMeshes.client.luau")

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end

-- Vector3 and a translation-only CFrame.
local Vector3
local V = {}
V.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	end
	return nil
end
V.__add = function(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V.__sub = function(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
Vector3 = {
	new = function(x, y, z)
		return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V)
	end,
}
local function cframeAt(p)
	return { Position = p }
end

-- Fake instances: Parent links children; Destroy unlinks and marks; IsA knows BasePart kinds; Clone copies fields.
local BASEPART = { Part = true, MeshPart = true }
local function instance(className, props)
	local self = { ClassName = className, Name = className, children = {}, destroyed = false, attrs = {} }
	for k, v in props or {} do
		self[k] = v
	end
	local fields = {}
	local obj
	obj = setmetatable({}, {
		__index = function(_, k)
			if k == "Parent" then
				return fields.Parent
			end
			return self[k]
		end,
		__newindex = function(t, k, v)
			if k == "Parent" then
				if fields.Parent then
					local list = fields.Parent.children
					for i, c in list do
						if c == t then
							table.remove(list, i)
							break
						end
					end
				end
				fields.Parent = v
				if v then
					table.insert(v.children, t)
				end
			else
				self[k] = v
			end
		end,
	})
	function self.IsA(_, kind)
		return kind == className or (kind == "BasePart" and BASEPART[className] == true)
	end
	function self.Destroy(me)
		self.destroyed = true
		me.Parent = nil
	end
	function self.GetChildren()
		return table.clone(self.children)
	end
	function self.FindFirstChild(_, n)
		for _, c in self.children do
			if c.Name == n then
				return c
			end
		end
		return nil
	end
	function self.GetAttribute(_, n)
		return self.attrs[n]
	end
	function self.Clone()
		local copy = {}
		for k, v in self do
			if type(v) ~= "function" and k ~= "children" and k ~= "attrs" and k ~= "destroyed" then
				copy[k] = v
			end
		end
		local c = instance(className, copy)
		c.source = obj
		return c
	end
	return obj
end

-- One fresh BiomeMeshes. budget: how many EditableMeshes the stub AssetService allows at once.
local function load(budget)
	local tagged = { BiomeMesh = {} }
	local tags = {} -- instance -> { tag = true }
	local camera = { CFrame = cframeAt(Vector3.new(0, 0, 0)), Focus = cframeAt(Vector3.new(0, 0, 0)) }
	local workspace = { CurrentCamera = camera, StreamingEnabled = false }
	local live, created = 0, {} -- created: keys in build order
	local building -- the key BiomeMeshCodec.Build is building
	local assetService = {}
	function assetService.CreateEditableMesh()
		if live >= budget then
			error("EditableMesh budget exceeded")
		end
		live += 1
		local mesh = instance("EditableMesh", { key = building })
		local destroy = mesh.Destroy
		mesh.Destroy = function(me)
			if not me.destroyed then
				live -= 1
			end
			destroy(me)
		end
		table.insert(created, building)
		return mesh
	end
	function assetService.CreateMeshPartAsync(_, content, options)
		return instance("MeshPart", { meshKey = content.object.key, options = options })
	end
	local shared = {
		BiomeDressing = {
			MeshFor = function(biome, name)
				return { Data = biome .. "_" .. name }
			end,
		},
		BiomeEnvironment = {
			ZoneAt = function()
				return nil
			end,
			BiomeOf = function()
				return nil
			end,
			Row = function()
				return nil
			end,
		},
		BiomeMeshAssets = { Sakura_Lantern = "rbxassetid://1" },
		BiomeMeshCodec = {
			-- same contract as the real Build: an EditableMesh, or nil when the budget is full
			Build = function(data)
				building = data
				local ok, mesh = pcall(assetService.CreateEditableMesh, assetService)
				building = nil
				if not ok then
					return nil, mesh
				end
				return mesh
			end,
		},
		BiomeThemes = {},
		RaceConfig = { MAX_CRUISE = 500 },
	}
	local sharedFolder = setmetatable({}, { __index = shared })
	local services = {
		AssetService = assetService,
		CollectionService = {
			GetTagged = function(_, tag)
				return table.clone(tagged[tag] or {})
			end,
			AddTag = function(_, inst, tag)
				tags[inst] = tags[inst] or {}
				tags[inst][tag] = true
			end,
		},
		ContentProvider = { PreloadAsync = function() end },
		Players = { LocalPlayer = { RequestStreamAroundAsync = function() end } },
		ReplicatedStorage = {
			WaitForChild = function(_, n)
				assert(n == "Shared", n)
				return sharedFolder
			end,
		},
		Workspace = workspace,
	}
	local sleepers = {}
	local env = setmetatable({
		game = {
			GetService = function(_, n)
				return assert(services[n], n)
			end,
		},
		require = function(m)
			return m
		end,
		Vector3 = Vector3,
		Content = {
			fromObject = function(o)
				return { object = o }
			end,
			fromUri = function(u)
				return { uri = u }
			end,
		},
		Enum = setmetatable({}, {
			__index = function(_, k)
				return setmetatable({}, {
					__index = function(_, m)
						return k .. "." .. m
					end,
				})
			end,
		}),
		task = {
			spawn = function(fn, ...)
				local co = coroutine.create(fn)
				assert(coroutine.resume(co, ...))
			end,
			wait = function()
				table.insert(sleepers, coroutine.running())
				coroutine.yield()
			end,
		},
	}, { __index = _G })
	local main = coroutine.create(luau.load(SOURCE, { debugName = "BiomeMeshes", environment = env }))
	assert(coroutine.resume(main)) -- runs the first range check, then waits REFRESH

	local api = { camera = camera, created = created, tags = tags }
	-- one REFRESH: every waiting loop runs once more
	function api.tick()
		local list = table.clone(sleepers)
		table.clear(sleepers)
		for _, co in list do
			if coroutine.status(co) == "suspended" then
				local ok, err = coroutine.resume(co)
				assert(ok, err)
			end
		end
	end
	function api.live()
		return live
	end
	-- a server-built prop: two fallback parts and a MeshBounds box at x along the track
	function api.prop(key, x)
		local model = instance("Model")
		model.attrs.Mesh = key
		local bounds = instance("Part", {
			Name = "MeshBounds",
			Position = Vector3.new(x, 0, 0),
			CFrame = cframeAt(Vector3.new(x, 0, 0)),
			Size = Vector3.new(4, 4, 4),
		})
		bounds.Parent = model
		for i = 1, 2 do
			local p = instance("Part", { Name = "Fallback" .. i, LocalTransparencyModifier = 0 })
			p.Parent = model
		end
		table.insert(tagged.BiomeMesh, model)
		return model
	end
	function api.moveTo(x)
		camera.CFrame = cframeAt(Vector3.new(x, 0, 0))
		camera.Focus = camera.CFrame
	end
	return api
end

local function meshOf(model)
	return model:FindFirstChild("BiomeMesh")
end
local function fallbackShown(model)
	for _, c in model.children do
		if string.match(c.Name, "^Fallback") and c.LocalTransparencyModifier ~= 0 then
			return false
		end
	end
	return true
end
local function fallbackHidden(model)
	for _, c in model.children do
		if string.match(c.Name, "^Fallback") and c.LocalTransparencyModifier ~= 1 then
			return false
		end
	end
	return true
end

-- nearest first inside LOAD_DISTANCE, fallbacks while the budget is full, nothing outside the range
do
	local v = load(3)
	local D = LOAD_DISTANCE
	-- eight keys in range at shuffled distances, one past the range, one key used twice
	local spots = {
		{ "Sakura_Gate", 0.62 },
		{ "Sakura_Lantern", 0.08 },
		{ "Sakura_Torii", 0.91 },
		{ "Sakura_Bench", 0.33 },
		{ "Sakura_Well", 0.47 },
		{ "Sakura_Shrine", 0.21 },
		{ "Sakura_Bridge", 0.76 },
		{ "Sakura_Rock", 0.14 },
	}
	local models = {}
	for _, s in spots do
		models[s[1]] = v.prop(s[1], s[2] * D)
	end
	local twin = v.prop("Sakura_Lantern", 0.5 * D)
	local far = v.prop("Sakura_Pagoda", D * 1.05)
	v.tick()

	local order = table.clone(spots)
	table.sort(order, function(a, b)
		return a[2] < b[2]
	end)
	local expected = { order[1][1], order[2][1], order[3][1] }
	check(
		"built_nearest_first",
		#v.created == 3 and v.created[1] == expected[1] and v.created[2] == expected[2] and v.created[3] == expected[3],
		table.concat(v.created, ",")
	)
	check("budget_never_exceeded", v.live() == 3, v.live())
	for i = 1, 3 do
		local m = models[expected[i]]
		local part = meshOf(m)
		check("near_shows_mesh_" .. expected[i], part ~= nil and part.meshKey == expected[i])
		check("near_hides_fallback_" .. expected[i], fallbackHidden(m))
		check(
			"mesh_on_bounds_" .. expected[i],
			part ~= nil and part.CFrame == m:FindFirstChild("MeshBounds").CFrame and part.CanCollide == false
		)
		check("mesh_tagged_BiomeAsset_" .. expected[i], part ~= nil and v.tags[part] and v.tags[part].BiomeAsset)
	end
	check(
		"textured_mesh",
		meshOf(models.Sakura_Lantern)
			and meshOf(models.Sakura_Lantern).TextureContent
			and meshOf(models.Sakura_Lantern).TextureContent.uri == "rbxassetid://1"
	)
	check("shared_key_shows_on_both", meshOf(twin) ~= nil and fallbackHidden(twin))
	for i = 4, #order do
		local m = models[order[i][1]]
		check("budget_full_keeps_fallback_" .. order[i][1], meshOf(m) == nil and fallbackShown(m))
	end
	check(
		"out_of_range_not_built",
		meshOf(far) == nil and fallbackShown(far) and not table.find(v.created, "Sakura_Pagoda")
	)

	-- steady: nothing rebuilt while the same props stay in range
	v.tick()
	check("no_rebuild_while_in_range", #v.created == 3, #v.created)

	-- the camera moves out of every range: meshes destroyed, budget freed, fallbacks back
	local shown = {}
	for i = 1, 3 do
		shown[i] = meshOf(models[expected[i]])
	end
	v.moveTo(-10 * D)
	v.tick()
	check("none_near_frees_budget", v.live() == 0, v.live())
	for i = 1, 3 do
		local m = models[expected[i]]
		check(
			"none_near_removes_mesh_" .. expected[i],
			meshOf(m) == nil and shown[i] ~= nil and shown[i].destroyed == true
		)
		check("none_near_fallback_back_" .. expected[i], fallbackShown(m))
	end
	check("twin_fallback_back", meshOf(twin) == nil and fallbackShown(twin))
end

-- a key that leaves the range releases its budget to the next nearest one
do
	local v = load(1)
	local D = LOAD_DISTANCE
	local a = v.prop("Sakura_Gate", 0.2 * D)
	local b = v.prop("Sakura_Well", 0.6 * D)
	v.tick()
	check("one_budget_nearest_only", meshOf(a) ~= nil and meshOf(b) == nil and fallbackShown(b))
	-- camera past a: a is now farther than the range, b within it
	v.moveTo(0.2 * D + 1.1 * D)
	v.tick()
	check("left_range_destroyed", meshOf(a) == nil and fallbackShown(a))
	check("freed_budget_builds_next", meshOf(b) ~= nil and fallbackHidden(b) and v.live() == 1, v.live())
end

print(("[BIOME_MESHES] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
