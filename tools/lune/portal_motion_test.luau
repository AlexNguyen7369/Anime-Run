--!nonstrict
-- Offline test of the plaza portal motion (design doc 4.48, docs/PORTAL_MOTION_SPEC.md): Client/PortalMotion and
-- Client/PortalMotionSheets against the reference tools/blender/portals/motion.py, through the fixture
-- tools/lune/portal_motion_fixture.json (python3 tools/blender/portals/portal_motion_fixture.py) and the JSON sheets.
-- The checks are Client/UiTest/PortalMotionChecks, the same the in-game scenario ui_portal_motion runs.
-- Also: Server/PlazaAccents no longer builds Race Start's 14-bar ScanRing.
-- Run from the repo root: `lune run tools/lune/portal_motion_test.luau`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")
local R = require("@lune/roblox")
local ROOT = process.env.ROOT or process.cwd

-- A script tree over src/client (ModuleScripts only), so a module may require its siblings as in the game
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
local client = node(ROOT .. "/src/client", nil, "Client")

local function try(name)
	local n = client:FindFirstChild(name)
	if not n then
		print(("FAIL module Client/%s missing (src/client/%s.luau)"):format(name, name))
		return nil
	end
	local ok, m = pcall(load, n)
	if not ok then
		print(("FAIL module Client/%s does not load: %s"):format(name, tostring(m)))
		return nil
	end
	return m
end

local Checks = load(client:WaitForChild("UiTest"):WaitForChild("PortalMotionChecks"))
local fixture = serde.decode("json", fs.readFile(ROOT .. "/tools/lune/portal_motion_fixture.json"))
local json = {}
for _, name in Checks.SHEETS do
	json[name] = serde.decode("json", fs.readFile(ROOT .. "/tools/blender/portals/motion/" .. name .. ".json"))
end

local pass, fail = 0, 0
Checks.Run({
	PortalMotion = try("PortalMotion"),
	Sheets = try("PortalMotionSheets"),
	Keys = try("PortalPieceKeys"),
	Fixture = fixture,
	Json = json,
	TextureLedger = serde.decode("json", fs.readFile(ROOT .. "/tools/blender/portals/portal_textures.json")),
}, function(name, value, limit, ok)
	if ok then
		pass += 1
	else
		fail += 1
	end
	print(("%s %s: %s (limit %s)"):format(ok and "ok  " or "FAIL", name, tostring(value), tostring(limit)))
end)
-- Race Start: gyro replaces the 14-bar scanning ring of the cyber accents (design doc 4.48, 4.24): Server/PlazaAccents no
-- longer builds it (the in-game scenario looks for it in the plaza too)
local accents = fs.readFile(ROOT .. "/src/server/PlazaAccents.luau")
local ring = string.find(accents, "ScanRing", 1, true) ~= nil or string.find(accents, "SCAN_SEGMENTS", 1, true) ~= nil
if ring then
	fail += 1
else
	pass += 1
end
print(
	("%s race_start_scan_ring_gone: %s (limit none)"):format(
		ring and "FAIL" or "ok  ",
		ring and "PlazaAccents still builds ScanRing" or "none"
	)
)
print(("portal_motion: %d passed, %d failed"):format(pass, fail))
process.exit(fail == 0 and pass > 0 and 0 or 1)
