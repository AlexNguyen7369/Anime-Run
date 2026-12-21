--!nonstrict
-- PERF-15 (docs/audit/2026-11-29/performance.md; L20c, lead 2026-12-21): World 1's place ships no World 2 biome theme or
-- draft. Read from the build config, not the running place: every $path that World 1's project file maps (following any
-- nested *.project.json it includes) is walked, and each module file under src/shared/BiomeThemes/World2 must be
-- excluded by that project's globIgnorePaths. Control: World 2's project file does ship them (so the walk finds a mapped
-- module when there is one).
-- Server/ServerTest/TrackFxTests records the World 1 skip of its draft-anchor lookup as a metric and points here.
-- Run from the repo root:
--   lune run tools/lune/world1_ships_check [<world 1 project> [<world 2 project>]]
-- defaults default.project.json and world2.project.json. Exit 1 on any failing check.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local TARGET = "src/shared/BiomeThemes/World2"
local WORLD1 = process.args[1] or "default.project.json"
local WORLD2 = process.args[2] or "world2.project.json"

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end

local function dirOf(path)
	return string.match(path, "^(.*)/[^/]*$") or "."
end
-- One spelling per path (Rojo accepts "./src/shared", "src/shared/", "a/../src/shared"): no "." or empty segments, ".."
-- resolved, no leading "./" or trailing "/".
local function normalize(path)
	local parts = {}
	for segment in string.gmatch(path, "[^/]+") do
		if segment == ".." and #parts > 0 and parts[#parts] ~= ".." then
			table.remove(parts)
		elseif segment ~= "." then
			table.insert(parts, segment)
		end
	end
	return #parts == 0 and "." or table.concat(parts, "/")
end
local function join(dir, path)
	return normalize(dir == "." and path or dir .. "/" .. path)
end

-- A Rojo glob as Lua patterns: {a,b} alternatives expanded, ** any path, * one segment, ? one character.
local function globPatterns(glob)
	local a, b, inner = string.find(glob, "{([^{}]*)}")
	if a then
		local out = {}
		for alt in string.gmatch(inner .. ",", "([^,]*),") do
			for _, p in globPatterns(string.sub(glob, 1, a - 1) .. alt .. string.sub(glob, b + 1)) do
				table.insert(out, p)
			end
		end
		return out
	end
	local pattern = string.gsub(glob, "[%^%$%(%)%%%.%[%]%+%-]", "%%%0")
	pattern = string.gsub(pattern, "%*%*", "\0")
	pattern = string.gsub(pattern, "%*", "[^/]*")
	pattern = string.gsub(pattern, "%?", "[^/]")
	pattern = string.gsub(pattern, "%z", ".*")
	return { "^" .. pattern .. "$" }
end

local function files(dir)
	local out = {}
	local function walk(d)
		for _, name in fs.readDir(d) do
			local path = d .. "/" .. name
			if fs.isDir(path) then
				walk(path)
			elseif string.match(name, "%.luau?$") then
				table.insert(out, path)
			end
		end
	end
	if fs.isDir(dir) then
		walk(dir)
	end
	return out
end

-- The module files under TARGET that the project at `projectPath` puts in its place.
local function shipped(projectPath, seen)
	seen = seen or {}
	if seen[projectPath] then
		return {}
	end
	seen[projectPath] = true
	local project = serde.decode("json", fs.readFile(projectPath))
	local base = dirOf(projectPath)
	local ignores = {}
	for _, glob in project.globIgnorePaths or {} do
		for _, p in globPatterns(glob) do
			table.insert(ignores, p)
		end
	end
	local function ignored(file)
		for _, p in ignores do
			if string.match(file, p) then
				return true
			end
		end
		return false
	end
	local out = {}
	local function visit(node)
		if type(node) ~= "table" then
			return
		end
		local path = node["$path"]
		if type(path) == "string" then
			local mapped = join(base, path)
			if string.match(mapped, "%.project%.json$") then
				for _, f in shipped(mapped, seen) do
					table.insert(out, f)
				end
			else
				-- the mapped path holds TARGET (src/shared), or sits inside it
				local inside = mapped == TARGET or string.sub(mapped, 1, #TARGET + 1) == TARGET .. "/"
				local holds = string.sub(TARGET, 1, #mapped + 1) == mapped .. "/"
				if inside or holds then
					local list = fs.isDir(mapped) and files(inside and mapped or TARGET) or { mapped }
					for _, f in list do
						if (string.sub(f, 1, #TARGET + 1) == TARGET .. "/") and not ignored(f) then
							table.insert(out, f)
						end
					end
				end
			end
		end
		for key, child in node do
			if string.sub(key, 1, 1) ~= "$" then
				visit(child)
			end
		end
	end
	visit(project.tree)
	return out
end

local modules = files(TARGET)
check("world2_themes_exist", #modules > 0, #modules)
local w1 = shipped(WORLD1)
table.sort(w1)
check("world1_ships_no_world2_themes", #w1 == 0, table.concat(w1, ","))
local w2 = shipped(WORLD2)
check("world2_ships_its_themes", #w2 == #modules, ("%d of %d"):format(#w2, #modules))

print(("[WORLD1_SHIPS] %s pass=%d fail=%d"):format(WORLD1, pass, fail))
process.exit(fail > 0 and 1 or 0)
