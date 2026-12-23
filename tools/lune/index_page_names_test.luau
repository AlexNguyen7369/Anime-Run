--!nonstrict
-- The names Shared/IndexCardFit sizes the Index's Sidekick and Relic card pages for are the names the client draws there
-- (docs/BUGS.md index-sidekick-relic-card-name-width, leftovers L37; design doc 4.42). This runs the real
-- Client/RollToast/Ui/RacerComponents SidekicksPage and RelicsPage, for each world, over mock Instances with every item
-- owned, reads each card's CharacterName text, and checks IndexCardFit.PageNames(page, world, ...) lists it. A name the
-- client draws that PageNames misses (a new list on the page, a field other than Name) fails here, so PageGrow can
-- never size the row for a shorter set than the page shows. The real Shared modules run under a per-world
-- ReplicatedStorage (World 2 carries WorldId = 2, as world2.project.json).
-- Run from the repo root: `lune run tools/lune/index_page_names_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local ROOT = process.env.ROOT or process.cwd
local COMPONENTS = ROOT .. "/src/client/RollToast/Ui/RacerComponents.luau"

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print("FAIL " .. name .. (detail ~= nil and (": " .. tostring(detail)) or ""))
	end
end

local function signal()
	return {
		Connect = function()
			return { Disconnect = function() end }
		end,
	}
end

-- A mock Instance: properties as set, then children by name; attributes; the few methods the card pages call.
local function newInstance(class)
	local props, children, attributes = { ClassName = class, Name = class }, {}, {}
	local self
	local methods = {
		FindFirstChild = function(_, name)
			for _, child in children do
				if child.Name == name then
					return child
				end
			end
			return nil
		end,
		FindFirstChildOfClass = function(_, wanted)
			for _, child in children do
				if child.ClassName == wanted then
					return child
				end
			end
			return nil
		end,
		GetChildren = function()
			return table.clone(children)
		end,
		IsA = function(_, wanted)
			return wanted == class
		end,
		SetAttribute = function(_, key, value)
			attributes[key] = value
		end,
		GetAttribute = function(_, key)
			return attributes[key]
		end,
		GetPropertyChangedSignal = signal,
		GetAttributeChangedSignal = signal,
		Destroy = function()
			self.Parent = nil
		end,
	}
	self = setmetatable({ _children = children }, {
		__index = function(_, key)
			if props[key] ~= nil then
				return props[key]
			end
			if methods[key] then
				return methods[key]
			end
			if key == "Activated" or key == "MouseButton1Click" or key == "Changed" then
				return signal()
			end
			return methods.FindFirstChild(nil, key) -- a child by name, as an Instance
		end,
		__newindex = function(_, key, value)
			if key == "Parent" then
				local old = props.Parent
				if old then
					local list = rawget(old, "_children")
					local at = table.find(list, self)
					if at then
						table.remove(list, at)
					end
				end
				if value then
					table.insert(rawget(value, "_children"), self)
				end
			end
			props[key] = value
		end,
	})
	return self
end

local function descendants(root, out)
	for _, child in rawget(root, "_children") do
		table.insert(out, child)
		descendants(child, out)
	end
	return out
end

local datatypes = {
	Color3 = roblox.Color3,
	ColorSequence = roblox.ColorSequence,
	ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
	NumberSequence = roblox.NumberSequence,
	NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	Vector2 = roblox.Vector2,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	Rect = roblox.Rect,
	Font = roblox.Font,
	Enum = roblox.Enum,
}

-- Shared modules RacerComponents requires at load but the Sidekick and Relic pages never read (they walk the character
-- models or the track): empty stand-ins.
local STUBBED = {
	CharacterCatalog = true,
	CharacterPortraits = true,
	HudFormat = true,
	NpcConfig = true,
	RaceProgressMap = true,
}

-- One world: the real Shared modules (required by path under src/shared), a stub client around RacerComponents.
local function loadWorld(world)
	local cache = {}
	local shared
	local game
	local function requireShared(handle)
		local name = handle._shared
		if not name then
			return handle._module
		end
		if STUBBED[name] then
			return {} -- not read by the card pages
		end
		if cache[name] == nil then
			local path = ROOT .. "/src/shared/" .. name .. ".luau"
			if not fs.isFile(path) then
				path = ROOT .. "/src/shared/" .. name .. "/init.luau"
			end
			local env = setmetatable({
				game = game,
				workspace = game.Workspace,
				script = { Name = name, Parent = shared },
				require = requireShared,
			}, {
				__index = function(_, k)
					return datatypes[k] or _G[k]
				end,
			})
			for k, v in datatypes do
				env[k] = v
			end
			cache[name] = luau.load(fs.readFile(path), { debugName = name, environment = env })()
		end
		return cache[name]
	end
	shared = setmetatable({}, {
		__index = function(_, name)
			if name == "WaitForChild" or name == "FindFirstChild" then
				return function(_, child)
					return { _shared = child }
				end
			end
			return { _shared = name }
		end,
	})
	local worldId = world == 2 and {
		Value = 2,
		IsA = function(_, c)
			return c == "IntValue"
		end,
	} or nil
	local replicated = {
		WaitForChild = function(_, name)
			return name == "Shared" and shared or nil
		end,
		FindFirstChild = function(_, name)
			if name == "Shared" then
				return shared
			end
			return name == "WorldId" and worldId or nil
		end,
		GetAttribute = function() end,
		GetAttributeChangedSignal = signal,
	}
	local camera = { ViewportSize = roblox.Vector2.new(1280, 720), GetPropertyChangedSignal = signal }
	local ws = { CurrentCamera = camera }
	game = {
		Workspace = ws,
		GetService = function(_, name)
			if name == "ReplicatedStorage" then
				return replicated
			elseif name == "Workspace" then
				return ws
			end
			return setmetatable({}, {
				__index = function()
					return function()
						return signal()
					end
				end,
			})
		end,
	}
	local sidekickView = {
		Bag = function()
			local all = {}
			local config = requireShared({ _shared = "SidekickConfig" })
			-- every Sidekick of every world and every drop is owned, so the page shows each tile's name
			local lists = { config.BossDrops }
			for _, list in config.Lists do
				table.insert(lists, list)
			end
			for _, list in lists do
				for _, row in list do
					table.insert(all, { Id = row.Id })
				end
			end
			return all
		end,
		RelicBag = function()
			local all = {}
			local relics = requireShared({ _shared = "RelicConfig" })
			for _, list in relics.Bosses do
				for _, row in list do
					table.insert(all, { Id = row.Id })
				end
			end
			return all
		end,
		Art = function(tile)
			local art = newInstance("ImageLabel")
			art.Name = "Art"
			art.Parent = tile
			return art
		end,
	}
	local client = {
		WaitForChild = function(_, name)
			return name == "SidekickView" and { _module = sidekickView } or nil
		end,
	}
	local env = setmetatable({
		game = game,
		workspace = ws,
		script = { Parent = { Parent = { Parent = client } } },
		require = requireShared,
		Instance = { new = newInstance },
	}, { __index = _G })
	for k, v in datatypes do
		env[k] = v
	end
	local components = luau.load(fs.readFile(COMPONENTS), { debugName = "RacerComponents", environment = env })()
	return components, requireShared
end

for world = 1, 2 do
	local ok, components, requireShared = pcall(loadWorld, world)
	check(("world%d_client_loads"):format(world), ok, not ok and components or nil)
	if not ok then
		continue
	end
	local fit = requireShared({ _shared = "IndexCardFit" })
	local sidekicks, relics = requireShared({ _shared = "SidekickConfig" }), requireShared({ _shared = "RelicConfig" })
	local worldConfig = requireShared({ _shared = "WorldConfig" })
	check(("world%d_world_id"):format(world), worldConfig.Id == world, worldConfig.Id)
	check(("world%d_page_names_present"):format(world), type(fit.PageNames) == "function")
	if type(fit.PageNames) ~= "function" then
		continue
	end
	for _, page in { "SidekicksPage", "RelicsPage" } do
		local tag = ("world%d_%s_"):format(world, page)
		local host = newInstance("Frame")
		host.Size = roblox.UDim2.fromOffset(1180, 600)
		local refs = { GridHost = host, Gui = newInstance("ScreenGui") }
		local player = newInstance("Player")
		local built, err = pcall(components[page], refs, player, function() end)
		check(tag .. "builds", built, err)
		local drawn = {}
		for _, node in descendants(host, {}) do
			if node.Name == "CharacterName" then
				table.insert(drawn, node.Text)
			end
		end
		check(tag .. "draws_names", #drawn >= 5, #drawn)
		local listed = {}
		for _, name in fit.PageNames(page, world, sidekicks, relics) or {} do
			listed[name] = true
		end
		local missed = {}
		for _, text in drawn do
			if text == "???" or not listed[text] then
				table.insert(missed, tostring(text))
			end
		end
		check(tag .. "every_drawn_name_in_page_names", #missed == 0, table.concat(missed, ", "))
		-- and the other way: PageNames sizes for nothing the page does not show (a stale, longer name would over-grow)
		local shown = {}
		for _, text in drawn do
			shown[text] = true
		end
		local extra = {}
		for name in listed do
			if not shown[name] then
				table.insert(extra, name)
			end
		end
		check(tag .. "page_names_all_drawn", #extra == 0, table.concat(extra, ", "))
	end
end

print(string.format("index_page_names_test: pass %d, fail %d", pass, fail))
process.exit(fail == 0 and 0 or 1)
