--!nonstrict
-- Offline test of the loading screen's up-front character preload (design doc 4.24; docs/BUGS.md loading-shared-model):
-- runs src/first/LoadingScreen.client.luau with stubbed services and checks which character models it preloads before the
-- screen opens, and whose Loaded_<model> it waits for. A team member who wears another character's model (soul_hollow
-- wears foe_soul) must have that model preloaded up front, as any other team member's.
-- The catalog, assets and plaza layout are stubbed here (the real Shared modules need the game tree); the shape is the
-- real one: CharacterCatalog.Get(id).Model names the folder in ReplicatedStorage.CharacterModels, nil means the id itself.
-- Run from the repo root: `lune run tools/lune/loading_screen_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local R = require("@lune/roblox")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/first/LoadingScreen.client.luau")

local STOP = "LOADING_SCREEN_TEST_STOP" -- thrown by the stub RenderStepped: the screen's open loop is reached, the up-front preload is over

-- Anything the screen builds or reads that the checks do not look at: every index, call and assignment is accepted.
local function stopped(err)
	return string.find(tostring(err), STOP, 1, true) ~= nil
end

local blob
blob = setmetatable({}, {
	__index = function()
		return blob
	end,
	__newindex = function() end,
	__call = function()
		return blob
	end,
})

local function folder(name, parent)
	local f = R.Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function modelFolder(root, model)
	local f = folder(model, root)
	local part = R.Instance.new("MeshPart")
	part.Name = "Torso"
	part.MeshId = "rbxassetid://" .. model -- unique per model: the screen keys meshes by MeshId and TextureID
	part.TextureID = ""
	part.Parent = f
	return f, part
end

-- One run of the screen. Returns what PreloadAsync got and the model ids it waited on (polled Loaded_ while false).
-- `case` = { Team, World, Catalog, Late = { [model] = true } (Loaded_ turns true only after the screen polls it once) }
local function run(case)
	local models = R.Instance.new("Folder")
	models.Name = "CharacterModels"
	models:SetAttribute("Ready", true)
	local parts = {}
	for _, model in { "foe_soul", "leaf_hero", "sea_captain", "db_hero", "punch_hero", "solo_hero" } do
		local _, part = modelFolder(models, model)
		parts[model] = part
		models:SetAttribute("Loaded_" .. model, not case.Late[model])
	end
	local assets = {}
	for model in parts do
		assets[model] = { Asset = 1 }
	end
	local modules = {
		CharacterCatalog = {
			Get = function(id)
				return case.Catalog[id]
			end,
		},
		CharacterModelAssets = assets,
		PlazaAssets = { Exclusive = { Id = "punch_hero" } },
		WorldConfig = { Id = case.World },
		BiomeEnvironment = {
			Asset = function()
				return { Faces = {} }
			end,
		},
	}
	local Shared = {}
	for name, m in modules do
		Shared[name] = { _module = m }
	end
	function Shared:WaitForChild(name)
		return Shared[name]
	end
	local attrs = { TerrainNearReady = true, PlazaReady = true }
	local ReplicatedStorage = {
		Shared = Shared,
		GetAttribute = function(_, k)
			return attrs[k]
		end,
		FindFirstChild = function(_, k)
			return (k == "CharacterModels" and models) or (k == "Shared" and Shared) or nil
		end,
	}
	ReplicatedStorage.WaitForChild = ReplicatedStorage.FindFirstChild

	local preloaded = {}
	local ContentProvider = {
		RequestQueueSize = 0,
		PreloadAsync = function(_, list)
			for _, item in list do
				preloaded[item] = true
			end
		end,
	}
	local playerGui = folder("PlayerGui")
	local LocalPlayer = {
		GetAttribute = function(_, k)
			return k == "Team" and case.Team or nil
		end,
		WaitForChild = function(_, k)
			return k == "PlayerGui" and playerGui or blob
		end,
		FindFirstChild = function(_, k)
			return k == "PlayerGui" and playerGui or nil
		end,
		RequestStreamAroundAsync = function() end,
		PlayerScripts = blob,
	}
	local Workspace = folder("Workspace")
	local services = {
		ContentProvider = ContentProvider,
		Lighting = folder("Lighting"),
		Players = { LocalPlayer = LocalPlayer },
		ReplicatedFirst = { RemoveDefaultLoadingScreen = function() end },
		ReplicatedStorage = ReplicatedStorage,
		RunService = {
			RenderStepped = {
				Wait = function()
					error(STOP)
				end,
			},
		},
		TweenService = blob,
		Workspace = Workspace,
	}

	-- A small scheduler: task.wait parks the running thread; the driver below resumes the parked ones in turns.
	local parked = {}
	local waitedOn = {}
	local env = setmetatable({
		game = {
			GetService = function(_, name)
				return assert(services[name], "no stub service " .. name)
			end,
			IsLoaded = function()
				return true
			end,
		},
		require = function(token)
			return assert(type(token) == "table" and token._module, "require of a non-module")
		end,
		Instance = {
			new = function()
				return blob
			end,
		},
		Enum = blob,
		Color3 = blob,
		ColorSequence = blob,
		UDim2 = blob,
		Vector2 = blob,
		Vector3 = blob,
		TweenInfo = blob,
		task = {
			spawn = function(f, ...)
				local co = coroutine.create(f)
				local ok, err = coroutine.resume(co, ...)
				if not ok and not stopped(err) then
					error(err, 0)
				end
				return co
			end,
			wait = function()
				for model in case.Late do
					if models:GetAttribute("Loaded_" .. model) ~= true then
						waitedOn[model] = true
					end
				end
				table.insert(parked, coroutine.running())
				return coroutine.yield()
			end,
		},
		warn = function() end,
		print = function() end,
	}, { __index = _G })
	-- not _G's: the screen's own os.clock deadlines need the real clock
	env.os = os
	env.string, env.table, env.math, env.pcall, env.typeof = string, table, math, pcall, typeof

	local main = coroutine.create(luau.load(SOURCE, { debugName = "LoadingScreen.client.luau", environment = env }))
	local ok, err = coroutine.resume(main)
	assert(ok or stopped(err), tostring(err))
	for _ = 1, 50 do -- each turn: the late models finish loading on the server, then the parked threads go on
		for model in case.Late do
			models:SetAttribute("Loaded_" .. model, true)
		end
		local now = parked
		parked = {}
		for _, co in now do
			local resumed, why = coroutine.resume(co)
			assert(resumed or stopped(why), tostring(why))
		end
		if #parked == 0 then
			break
		end
	end
	return preloaded, parts, waitedOn
end

local pass, fail = 0, 0
local function flag(name, ok, value, want)
	if ok then
		pass += 1
	else
		fail += 1
		print(("FAIL %s (got %s, want %s)"):format(name, tostring(value), tostring(want)))
	end
end

-- 1. Own world: soul_hollow wears foe_soul; a team member with its own model alongside.
local catalog = {
	soul_hollow = { Model = "foe_soul", World = 1 },
	solo_hero = { World = 1 },
	leaf_hero = {},
	sea_captain = {},
	db_hero = {},
	punch_hero = {},
}
local preloaded, parts = run({ Team = "soul_hollow,solo_hero", World = 1, Catalog = catalog, Late = {} })
flag("shared_model_preloaded_up_front", preloaded[parts.foe_soul] == true, preloaded[parts.foe_soul], true)
flag("own_model_preloaded_up_front", preloaded[parts.solo_hero] == true, preloaded[parts.solo_hero], true)
flag("starter_models_preloaded_up_front", preloaded[parts.leaf_hero] and preloaded[parts.db_hero] == true)
flag("exclusive_preloaded_up_front", preloaded[parts.punch_hero] == true)

-- 2. Another world's member wearing a shared model: its model loads on demand, and the screen waits for that model.
catalog.soul_hollow = { Model = "foe_soul", World = 2 }
local late, lateParts, waitedOn =
	run({ Team = "soul_hollow", World = 1, Catalog = catalog, Late = { foe_soul = true } })
flag("late_shared_model_waited_for", waitedOn.foe_soul == true, waitedOn.foe_soul, true)
flag("late_shared_model_preloaded_up_front", late[lateParts.foe_soul] == true, late[lateParts.foe_soul], true)

-- 3. Nobody on the team wears foe_soul: it is not preloaded up front (it loads behind the game).
local none, noneParts = run({ Team = "solo_hero", World = 1, Catalog = catalog, Late = {} })
flag("unworn_model_not_up_front", none[noneParts.foe_soul] == nil, none[noneParts.foe_soul], nil)

print(("[loading_screen_test] passed=%d failed=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
