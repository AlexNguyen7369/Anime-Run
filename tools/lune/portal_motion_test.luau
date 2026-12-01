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
	local env = { CFrame = R.CFrame, Vector3 = R.Vector3, Vector2 = R.Vector2, script = n, typeof = typeof }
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

-- The World Portal's spot (world_portal_shards_inside_floor): Shared/SpawnArea's WORLD_GATE_POS (hub-local) less CENTRE (the
-- spawn, world (0, 0)); its front Shared/HubLayout.Front("WorldPortal") (option A, owner 2026-12-01, design doc 4.43 item 9,
-- WRS 4.5 "World Portal spot, option A": turned 10 degrees left of facing the spawn); the shards held at least 1 inside the
-- plateau's rim (HubLayout.RimAt), as option A's draft measured. Was: facing the spawn, inside the square Floor's box.
local function gateSpot()
	local src = fs.readFile(ROOT .. "/src/shared/SpawnArea.luau")
	local function vec(name)
		local x, z = string.match(src, "SpawnArea%." .. name .. " = Vector2%.new%(([%-%d%.]+),%s*([%-%d%.]+)%)")
		return x and R.Vector2.new(tonumber(x), tonumber(z)) or nil
	end
	local at, centre = vec("WORLD_GATE_POS"), vec("CENTRE")
	local shared = node(ROOT .. "/src/shared", nil, "Shared")
	local okLayout, Hub = pcall(load, shared:FindFirstChild("HubLayout") or shared)
	Hub = okLayout and type(Hub) == "table" and type(Hub.RimAt) == "function" and type(Hub.Front) == "function" and Hub
		or nil
	if not (at and centre and Hub) then
		print(
			"FAIL world_gate_spot: WORLD_GATE_POS / CENTRE in src/shared/SpawnArea.luau or Shared/HubLayout (RimAt, Front) missing"
		)
		return nil
	end
	return {
		At = at - centre,
		Face = Hub.Front("WorldPortal"),
		MinX = Hub.Plateau.MinX, -- WRS 4.5 table: "kept inside x >= -92" (margin 0)
		RimGap = function(x, z)
			local p = R.Vector2.new(x, z)
			local a = math.deg(math.atan2(p:Dot(Hub.RIGHT), p:Dot(Hub.FACING)))
			return Hub.RimAt(a) - p.Magnitude
		end,
	}
end

local pass, fail = 0, 0
Checks.Run({
	PortalMotion = try("PortalMotion"),
	Sheets = try("PortalMotionSheets"),
	Keys = try("PortalPieceKeys"),
	Fixture = fixture,
	Json = json,
	TextureLedger = serde.decode("json", fs.readFile(ROOT .. "/tools/blender/portals/portal_textures.json")),
	Gate = gateSpot(),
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
