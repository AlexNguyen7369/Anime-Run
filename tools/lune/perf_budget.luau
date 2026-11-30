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
-- Budget (design doc 7 "Performance budgets", owner 2026-11-30): a world ships at most 64 KB of the other world's theme
-- modules. Measured on the SHIPPED set, as Rojo 7.7 builds it from each project file:
-- * shipped: a .luau under src/shared/BiomeThemes inside a `$path` mapped under a client-replicated service
--   (ReplicatedStorage, ReplicatedFirst, StarterPlayer, StarterGui, StarterPack, Workspace), and not removed by the
--   project's top-level `globIgnorePaths`. Rojo matches each pattern against every file and folder path below a
--   `$path`, relative to the project file's folder (no leading "./"); an ignored folder drops all it holds; a folder's
--   init.luau is never matched itself (it is the folder). Rojo 7.7's globs (globset, separators not literal): `*` and
--   `?` also match "/", `**/` and `/**/` match zero or more folders, `[...]` / `[!...]` / `[^...]` classes, `{a,b}`.
-- * required, by BiomeThemes/init.luau: World 1 its KEYS; World 2 its WORLD2_USES and every file of World2/ (the
--   themes and the Drafts they require). Kit and init by both.
-- theme_payload_world<n>: bytes of shipped files the world does not require <= 64 KB.
-- theme_required_shipped_world<n>: every required file is shipped (an over-broad ignore fails here).
do
	local serde = require("@lune/serde")
	local g = group("PAYLOAD")
	local REL = "src/shared/BiomeThemes"
	local dir = ROOT .. "/" .. REL
	local init = fs.readFile(dir .. "/init.luau")
	local function list(name)
		local body = assert(string.match(init, "local " .. name .. " = (%b{})"), "no " .. name .. " in BiomeThemes")
		local out = {}
		for key in string.gmatch(body, '"(%w+)"') do
			table.insert(out, key)
		end
		return out
	end
	-- every .luau under BiomeThemes: relative path (from the project folder) -> bytes
	local files = {}
	local function scan(rel)
		for _, f in fs.readDir(ROOT .. "/" .. rel) do
			local p = rel .. "/" .. f
			if fs.isDir(ROOT .. "/" .. p) then
				scan(p)
			elseif string.match(f, "%.luau$") then
				files[p] = #fs.readFile(ROOT .. "/" .. p)
			end
		end
	end
	scan(REL)
	local function required(world)
		local req = { [REL .. "/init.luau"] = true, [REL .. "/Kit.luau"] = true }
		for _, key in list(world == 1 and "KEYS" or "WORLD2_USES") do
			req[REL .. "/" .. key .. ".luau"] = true
		end
		if world == 2 then
			for p in files do
				if string.sub(p, 1, #REL + 8) == REL .. "/World2/" then
					req[p] = true
				end
			end
		end
		return req
	end

	-- Glob matching as Rojo 7.7 does it (see above). Tokens: lit, any (any run, "/" included), one (any one char),
	-- class, dirs (empty, or any run ending in "/").
	local function expandBraces(pat)
		local a = string.find(pat, "{", 1, true)
		if not a then
			return { pat }
		end
		local depth, b = 0, nil
		for i = a, #pat do
			local c = string.sub(pat, i, i)
			depth += c == "{" and 1 or c == "}" and -1 or 0
			if depth == 0 then
				b = i
				break
			end
		end
		assert(b, "globIgnorePaths: unclosed { in " .. pat)
		local inner, parts, from, d = string.sub(pat, a + 1, b - 1), {}, 1, 0
		for i = 1, #inner do
			local c = string.sub(inner, i, i)
			d += c == "{" and 1 or c == "}" and -1 or 0
			if c == "," and d == 0 then
				table.insert(parts, string.sub(inner, from, i - 1))
				from = i + 1
			end
		end
		table.insert(parts, string.sub(inner, from))
		local out = {}
		for _, part in parts do
			for _, e in expandBraces(string.sub(pat, 1, a - 1) .. part .. string.sub(pat, b + 1)) do
				table.insert(out, e)
			end
		end
		return out
	end
	local function tokenize(pat)
		local toks, i, n = {}, 1, #pat
		while i <= n do
			local c = string.sub(pat, i, i)
			if string.sub(pat, i, i + 1) == "**" then
				local atStart = i == 1 or string.sub(pat, i - 1, i - 1) == "/"
				if atStart and string.sub(pat, i + 2, i + 2) == "/" then
					table.insert(toks, { k = "dirs" }) -- "**/": zero or more folders
					i += 3
				else
					table.insert(toks, { k = "any" })
					i += 2
				end
			elseif c == "*" then
				table.insert(toks, { k = "any" })
				i += 1
			elseif c == "?" then
				table.insert(toks, { k = "one" })
				i += 1
			elseif c == "[" then
				local j = string.find(pat, "]", i + 2, true)
				assert(j, "globIgnorePaths: unclosed [ in " .. pat)
				local body, neg = string.sub(pat, i + 1, j - 1), false
				if string.sub(body, 1, 1) == "!" or string.sub(body, 1, 1) == "^" then
					neg, body = true, string.sub(body, 2)
				end
				local set, k = {}, 1
				while k <= #body do
					if string.sub(body, k + 1, k + 1) == "-" and k + 2 <= #body then
						table.insert(set, { string.byte(body, k), string.byte(body, k + 2) })
						k += 3
					else
						table.insert(set, { string.byte(body, k), string.byte(body, k) })
						k += 1
					end
				end
				table.insert(toks, { k = "class", set = set, neg = neg })
				i = j + 1
			else
				if c == "\\" and i < n then
					i += 1
					c = string.sub(pat, i, i)
				end
				table.insert(toks, { k = "lit", c = c })
				i += 1
			end
		end
		return toks
	end
	local function matchToks(toks, s)
		local memo = {}
		local function m(ti, si)
			local key = ti * 4096 + si
			if memo[key] ~= nil then
				return memo[key]
			end
			local t, ok = toks[ti], false
			if not t then
				ok = si > #s
			elseif t.k == "lit" then
				ok = string.sub(s, si, si) == t.c and m(ti + 1, si + 1)
			elseif t.k == "one" then
				ok = si <= #s and m(ti + 1, si + 1)
			elseif t.k == "class" then
				if si <= #s then
					local b, inSet = string.byte(s, si), false
					for _, r in t.set do
						inSet = inSet or (b >= r[1] and b <= r[2])
					end
					ok = inSet ~= t.neg and m(ti + 1, si + 1)
				end
			elseif t.k == "any" then
				for j = si, #s + 1 do
					if m(ti + 1, j) then
						ok = true
						break
					end
				end
			else -- dirs: "" or any run ending in "/"
				ok = m(ti + 1, si)
				for j = si, #s do
					if ok then
						break
					end
					ok = string.sub(s, j, j) == "/" and m(ti + 1, j + 1)
				end
			end
			memo[key] = ok
			return ok
		end
		return m(1, 1)
	end
	local function compile(patterns)
		local out = {}
		for _, pat in patterns do
			for _, e in expandBraces(pat) do
				table.insert(out, tokenize(e))
			end
		end
		return out
	end
	-- self-check of the matcher on cases measured with `rojo sourcemap` (Rojo 7.7.0, 2026-11-30)
	for _, case in
		{
			{ "src/*/World2", REL .. "/World2", true },
			{ "src/shared/BiomeThemes/World2/**", REL .. "/World2/AntIsland.luau", true },
			{ "src/shared/BiomeThemes/World2/**", REL .. "/World2", false },
			{ "src/shared/BiomeThemes/**/Snow.luau", REL .. "/Snow.luau", true },
			{ "src/shared/**/Snow.luau", REL .. "/Snow.luau", true },
			{ "**/Snow.luau", REL .. "/Snow.luau", true },
			{ "src?shared/BiomeThemes/City.luau", REL .. "/City.luau", true },
			{ "src/shared/BiomeThemes/*Draft.luau", REL .. "/World2/AntIslandDraft.luau", true },
			{ "src/shared/BiomeThemes/{City,Docks}.luau", REL .. "/Docks.luau", true },
			{ "src/shared/BiomeThemes/[!C]*.luau", REL .. "/City.luau", false },
			{ "src/shared/BiomeThemes/[CD]*.luau", REL .. "/Desert.luau", true },
			{ "./src/shared/BiomeThemes/City.luau", REL .. "/City.luau", false },
			{ "src/shared/BiomeThemes/City", REL .. "/City.luau", false },
			{ "SRC/shared/BiomeThemes/City.luau", REL .. "/City.luau", false },
		}
	do
		local hit = false
		for _, toks in compile({ case[1] }) do
			hit = hit or matchToks(toks, case[2])
		end
		assert(hit == case[3], string.format("perf_budget glob matcher: %s on %s", case[1], case[2]))
	end

	-- Shipped set of one project file: the client-replicated `$path` roots and the ignore patterns
	local CLIENT = {
		ReplicatedStorage = true,
		ReplicatedFirst = true,
		StarterPlayer = true,
		StarterGui = true,
		StarterPack = true,
		Workspace = true,
	}
	local function shippedSet(project)
		local json = serde.decode("json", fs.readFile(ROOT .. "/" .. project))
		local roots = {}
		local function walkTree(node, client)
			if type(node) ~= "table" then
				return
			end
			if client and type(node["$path"]) == "string" then
				table.insert(roots, (string.gsub(string.gsub(node["$path"], "^%./", ""), "/$", "")))
			end
			for k, child in node do
				if type(k) == "string" and string.sub(k, 1, 1) ~= "$" then
					walkTree(child, client)
				end
			end
		end
		for service, node in json.tree or {} do
			if type(service) == "string" and string.sub(service, 1, 1) ~= "$" then
				walkTree(node, CLIENT[service] == true)
			end
		end
		local ignore = compile(json.globIgnorePaths or {})
		local function ignored(path)
			for _, toks in ignore do
				if matchToks(toks, path) then
					return true
				end
			end
			return false
		end
		local shipped = {}
		for p in files do
			for _, root in roots do
				if p == root or string.sub(p, 1, #root + 1) == root .. "/" then
					-- every file or folder path below the root, down to the file (a folder's init.luau is the folder)
					local last = string.match(p, "/init%.luau$") and string.match(p, "^(.*)/init%.luau$") or p
					local gone, at = false, #root + 1
					while not gone do
						local slash = string.find(last, "/", at + 1, true)
						local prefix = slash and string.sub(last, 1, slash - 1) or last
						if #prefix > #root then
							gone = ignored(prefix)
						end
						if not slash then
							break
						end
						at = slash
					end
					if not gone then
						shipped[p] = true
					end
				end
			end
		end
		return shipped, #roots
	end

	for _, w in { { 1, "default.project.json" }, { 2, "world2.project.json" } } do
		local world, project = w[1], w[2]
		local shipped, roots = shippedSet(project)
		local req = required(world)
		local unused, unusedFiles, missing = 0, 0, {}
		for p, n in files do
			if shipped[p] and not req[p] then
				unused += n
				unusedFiles += 1
			end
		end
		for p in req do
			if not shipped[p] then
				table.insert(missing, (string.gsub(p, "^" .. REL .. "/", "")))
			end
		end
		table.sort(missing)
		print(
			string.format(
				"PERF PAYLOAD world %d (%s): %d client $path roots, unused theme source shipped %d KB in %d files",
				world,
				project,
				roots,
				unused // 1024,
				unusedFiles
			)
		)
		-- design doc 7 "Performance budgets" (owner 2026-11-30): at most 64 KB of the other world's theme modules
		g.check(
			string.format("theme_payload_world%d", world),
			unused <= 64 * 1024,
			string.format("%d KB", unused // 1024),
			"64 KB"
		)
		g.check(
			string.format("theme_required_shipped_world%d", world),
			#missing == 0,
			#missing == 0 and "0" or table.concat(missing, ","),
			"0 missing"
		)
	end
	g.done()
end

process.exit(failed and 1 or 0)
