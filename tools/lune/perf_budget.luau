--!nonstrict
-- Performance budgets that need no track build (docs/audit/2026-11-29/performance.md). Written red first: every check
-- below fails on the code of 2026-11-29. The structural budgets that need the built world (instances, flags, lights,
-- terrain chunks, late-track yields) are the PERF groups in tools/lune/biome_harness.luau.
--   lune run tools/lune/perf_budget.luau          (from the repo root; ROOT overrides it)
-- Prints "PERF FAIL <check>" per problem, "PERF <group> CHECKS pass=<n> fail=<n>" per group, exits 1 on any FAIL.
-- Thresholds marked "proposed" are the audit's, awaiting the owner (design doc: values marked proposed are tunable).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local R = require("@lune/roblox")
local ROOT = process.env.ROOT or process.cwd

local failed = false
local function group(name)
	local g = { pass = 0, fail = 0 }
	function g.check(label, ok, value, limit)
		if ok then
			g.pass += 1
		else
			g.fail += 1
			failed = true
			print(string.format("PERF FAIL %s value=%s limit=%s", label, tostring(value), tostring(limit)))
		end
	end
	function g.done()
		print(string.format("PERF %s CHECKS pass=%d fail=%d", name, g.pass, g.fail))
	end
	return g
end

-- PERF-01 (high): RunnerVisual.RouteOf, the client's route lookup -------------------------------------------------------
-- The real Client/RunnerVisual source over a stand-in RunRoutes folder. The stand-in's FindFirstChild scans its
-- children in order and GetChildren copies them, as the engine does, so the loop's cost shape is the engine's.
-- A ChildAdded / ChildRemoved signal is offered so a fix that tracks arrival by signal runs here too.
local function newSignal()
	local s = { List = {} }
	function s:Connect(fn)
		table.insert(self.List, fn)
		return {
			Connected = true,
			Disconnect = function() end,
		}
	end
	s.Once = s.Connect
	function s:Fire(...)
		for _, fn in self.List do
			fn(...)
		end
	end
	return s
end
local function newNode(name, className)
	local node = {
		Name = name,
		ClassName = className,
		_kids = {},
		_attrs = {},
		ChildAdded = newSignal(),
		ChildRemoved = newSignal(),
		AttributeChanged = newSignal(),
	}
	function node:FindFirstChild(n)
		for _, c in self._kids do
			if c.Name == n then
				return c
			end
		end
		return nil
	end
	function node:WaitForChild(n)
		return self:FindFirstChild(n)
	end
	function node:GetChildren()
		return table.clone(self._kids)
	end
	function node:GetAttribute(k)
		return self._attrs[k]
	end
	function node:GetAttributeChangedSignal()
		return self.AttributeChanged
	end
	function node:SetAttribute(k, v)
		self._attrs[k] = v
		self.AttributeChanged:Fire(k)
	end
	function node:IsA(c)
		return c == self.ClassName
	end
	function node:Add(child)
		table.insert(self._kids, child)
		child.Parent = self
		self.ChildAdded:Fire(child)
	end
	return node
end

local runRoutes = newNode("RunRoutes", "Folder")
local replicated = newNode("ReplicatedStorage", "ReplicatedStorage")
replicated:Add(runRoutes)
local shared = newNode("Shared", "Folder")
replicated:Add(shared)
local STUBS = { -- RouteOf reads only PathDriver.Arc; the rest is what the module reads at load
	CharacterCatalog = {},
	RunnerFactory = { SCALE = 1, PARTS = {} },
	PathDriver = {
		Arc = function(wps) -- cumulative length, linear like the real one
			local arc, total = { 0 }, 0
			for i = 2, #wps do
				total += (wps[i] - wps[i - 1]).Magnitude
				arc[i] = total
			end
			return arc
		end,
	},
}
for name in STUBS do
	shared:Add(newNode(name, "ModuleScript"))
end
local fakeGame = {
	GetService = function(_, s)
		if s == "ReplicatedStorage" then
			return replicated
		end
		return newNode(s, s)
	end,
}
local source = fs.readFile(ROOT .. "/src/client/RunnerVisual.luau")
local RunnerVisual = luau.load(source, {
	debugName = "RunnerVisual",
	environment = setmetatable({
		game = fakeGame,
		workspace = fakeGame:GetService("Workspace"),
		require = function(m)
			return assert(STUBS[m.Name], "perf_budget: no stub for " .. tostring(m.Name))
		end,
		Vector3 = R.Vector3,
		CFrame = R.CFrame,
	}, { __index = getfenv() }),
})()

-- A route folder as Server/RaceService.routeName publishes it: one Vector3Value per waypoint named "1".."n", Count = n
-- (`have` children arrived so far, default all).
local made = 0
local function route(n, have)
	made += 1
	local folder = newNode("PerfRoute" .. made, "Folder")
	folder:SetAttribute("Count", n)
	for i = 1, have or n do
		local v = newNode(tostring(i), "Vector3Value")
		v.Value = R.Vector3.new(i, 0, 0)
		folder:Add(v)
	end
	runRoutes:Add(folder)
	return folder.Name
end
local function timeRoute(n)
	local best = math.huge
	for _ = 1, 3 do -- best of 3, each a fresh name (RouteOf caches by name)
		local name = route(n)
		local t0 = os.clock()
		local got = RunnerVisual.RouteOf(name)
		best = math.min(best, os.clock() - t0)
		assert(got and #got.Wps == n, "RouteOf did not return the full route")
	end
	return best
end

do
	local g = group("ROUTE")
	-- 8,548: World 1's live route (RaceService.GetRoute().Path.WorldWaypoints, audit census); 4,274 is half
	local FULL = 8548
	local half, full = timeRoute(FULL // 2), timeRoute(FULL)
	local ratio = full / half
	print(string.format("PERF ROUTE RouteOf half %.1f ms, full %.1f ms, ratio %.2f", half * 1e3, full * 1e3, ratio))
	-- proposed (audit PERF-01, UiSpec.Perf.RouteScaling): a linear build doubles with n (ratio 2); quadratic gives 4+
	g.check("route_build_linear", ratio <= 3, string.format("%.2f", ratio), 3)
	-- proposed (audit PERF-01, UiSpec.Perf.RoutePartialSeconds): 200 calls on a route still arriving (8,000 of 8,548)
	-- cost at most 2 ms in all, 10 us each: an attribute read and a count compare, no copy of the children
	local partial = route(FULL, 8000)
	local t0 = os.clock()
	for _ = 1, 200 do
		RunnerVisual.RouteOf(partial)
	end
	local spent = os.clock() - t0
	print(string.format("PERF ROUTE 200 partial calls %.2f ms", spent * 1e3))
	g.check("route_partial_cheap", spent <= 0.002, string.format("%.4f s", spent), "0.002 s")
	g.done()
end

-- PERF-15 (low): each world ships the other world's theme modules ------------------------------------------------------
-- Both project files map all of src/shared into ReplicatedStorage, so every .luau under src/shared/BiomeThemes reaches
-- every client at join. Unused per world, by BiomeThemes/init.luau: World 1 requires its KEYS only (never World2/);
-- World 2 requires WORLD2_USES and World2/. Kit and init are used by both.
do
	local g = group("PAYLOAD")
	local dir = ROOT .. "/src/shared/BiomeThemes"
	local init = fs.readFile(dir .. "/init.luau")
	local function list(name)
		local body = assert(string.match(init, "local " .. name .. " = (%b{})"), "no " .. name .. " in BiomeThemes")
		local out = {}
		for key in string.gmatch(body, '"(%w+)"') do
			out[key] = true
		end
		return out
	end
	local uses2 = list("WORLD2_USES")
	local function bytes(path)
		local n = 0
		for _, f in fs.readDir(path) do
			local p = path .. "/" .. f
			n += fs.isDir(p) and bytes(p) or (string.match(f, "%.luau$") and #fs.readFile(p) or 0)
		end
		return n
	end
	local unused1 = bytes(dir .. "/World2")
	local unused2 = 0
	for _, f in fs.readDir(dir) do
		local key = string.match(f, "^(%w+)%.luau$")
		if key and key ~= "init" and key ~= "Kit" and not uses2[key] then
			unused2 += #fs.readFile(dir .. "/" .. f)
		end
	end
	for world, project in { [1] = "default.project.json", [2] = "world2.project.json" } do
		local text = fs.readFile(ROOT .. "/" .. project)
		local mapsAll = string.find(text, '"%$path"%s*:%s*"src/shared"') ~= nil
		local unused = mapsAll and (world == 1 and unused1 or unused2) or 0
		print(
			string.format(
				"PERF PAYLOAD world %d (%s): unused theme source shipped %d KB",
				world,
				project,
				unused // 1024
			)
		)
		-- proposed (audit PERF-15): at most 64 KB of theme source a world's clients download and never require
		g.check(
			string.format("theme_payload_world%d", world),
			unused <= 64 * 1024,
			string.format("%d KB", unused // 1024),
			"64 KB"
		)
	end
	g.done()
end

process.exit(failed and 1 or 0)
