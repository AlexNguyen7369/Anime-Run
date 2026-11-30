--!nonstrict
-- Offline test of the Summon altar's motion and the hub's small stall motions (owner 2026-11-30, design doc 4.43 "Sakura Dojo
-- Hub" item 9; WORLD_REDESIGN_SPEC 4.5 "Altar motion and floor", "Build answers", "Stalls"): runs
-- Server/ServerTest/AltarMotionTests.Run with Client/PortalMotion (the formulas), Shared/AltarMotion and
-- Shared/AltarMotionSheets, against the JSON sheets (tools/blender/hub/altar/motion/) and the sources' wiring. The server mock
-- (tools/lune/server_scenarios) mounts no src/client, so this is the offline run of AltarMotionTests.altar_motion.
-- Run from the repo root: `lune run tools/lune/altar_motion_test.luau`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")
local R = require("@lune/roblox")
local ROOT = process.env.ROOT or process.cwd

-- A script tree over a source folder (ModuleScripts only), so a module may require its siblings as in the game
local loaded = {}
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
local function node(path, parent, name)
	return setmetatable({ _path = path, _parent = parent, Name = name }, Node)
end
function Node:FindFirstChild(k)
	local p = self._path .. "/" .. k
	if fs.isFile(p .. ".luau") or fs.isDir(p) then
		return node(p, self, k)
	end
	return nil
end
function Node:WaitForChild(k)
	return assert(self:FindFirstChild(k), "no child " .. k .. " in " .. self._path)
end
local function load(n)
	if loaded[n._path] ~= nil then
		return loaded[n._path]
	end
	local file = fs.isDir(n._path) and n._path .. "/init.luau" or n._path .. ".luau"
	local env = { CFrame = R.CFrame, Vector3 = R.Vector3, script = n, typeof = typeof }
	env.require = function(m)
		return load(m)
	end
	local chunk = luau.load(fs.readFile(file), { debugName = file, environment = env })
	loaded[n._path] = chunk()
	return loaded[n._path]
end

local function try(folder, name)
	local n = folder:FindFirstChild(name)
	if not n then
		print(("FAIL module %s/%s missing"):format(folder.Name, name))
		return nil
	end
	local ok, m = pcall(load, n)
	if not ok then
		print(("FAIL module %s/%s does not load: %s"):format(folder.Name, name, tostring(m)))
		return nil
	end
	return m
end

local client = node(ROOT .. "/src/client", nil, "Client")
local shared = node(ROOT .. "/src/shared", nil, "Shared")
local server = node(ROOT .. "/src/server", nil, "Server")
local tests = server:WaitForChild("ServerTest")
local Tests = assert(try(tests, "AltarMotionTests"), "AltarMotionTests does not load")

local json = {}
for _, world in { "w1", "w2" } do
	for _, key in { "surge", "summon" } do
		local name = ("altar_%s_%s"):format(world, key)
		json[name] = serde.decode("json", fs.readFile(ROOT .. "/tools/blender/hub/altar/motion/" .. name .. ".json"))
	end
end
-- JSON null is absent in Luau: drop it from the decoded sheets so the generated table compares equal
local function dropNull(v)
	if type(v) == "table" then
		for k, x in v do
			if x == nil then
				v[k] = nil
			else
				dropNull(x)
			end
		end
	end
end
dropNull(json)

local sources = {}
for _, path in
	{
		"src/client/AltarMotionView.client.luau",
		"src/client/HubPieceMotion.client.luau",
		"src/server/SidekickService.luau",
		"src/server/AltarPieceLoader.luau",
		"src/server/Main.server.luau",
	}
do
	sources[path] = fs.isFile(ROOT .. "/" .. path) and fs.readFile(ROOT .. "/" .. path) or nil
end

local pass, fail = 0, 0
Tests.Run({
	Engine = try(client, "PortalMotion"),
	Motion = try(shared, "AltarMotion"),
	Sheets = try(shared, "AltarMotionSheets"),
	Broadcast = try(server, "AltarBroadcast"),
	Json = json,
	Sources = sources,
}, function(name, value, limit, ok)
	if ok then
		pass += 1
	else
		fail += 1
	end
	print(("%s %s: %s (limit %s)"):format(ok and "ok  " or "FAIL", name, tostring(value), tostring(limit)))
end)
print(("altar_motion: %d passed, %d failed"):format(pass, fail))
process.exit(fail == 0 and pass > 0 and 0 or 1)
