--!nonstrict
-- L42-T (2026-12-22): every src/client/UiTest module keeps its main chunk well under Luau's 200 local registers.
-- Past that limit the compiler rejects the module, the require errors in Studio, and every UI row would hang behind
-- UiTestHarness. Counted here: names declared by a `local` / `local function` at column 0 (the main chunk; a
-- tab-indented local sits in a nested scope). Comments and long strings do not count. The cap leaves headroom for the
-- registers the compiler also needs (loop variables, temporaries). Each module is also compiled with Lune's Luau.
-- Run from the repo root:  lune run tools/lune/uitest_locals_check [<file>...]   (default every src/client/UiTest/*.luau)
-- Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local CAP = 180
local DIR = "src/client/UiTest"

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end

local function stripCommentsAndLongStrings(src)
	src = string.gsub(src, "%-%-%[(=*)%[.-%]%1%]", "") -- block comments
	src = string.gsub(src, "%[(=*)%[.-%]%1%]", '""') -- long strings
	return (string.gsub(src, "%-%-[^\n]*", ""))
end

local function countTopLevelLocals(src)
	local count = 0
	for line in string.gmatch(stripCommentsAndLongStrings(src) .. "\n", "([^\n]*)\n") do
		if string.match(line, "^local%s+function%s") then
			count += 1
		else
			local names = string.match(line, "^local%s+([^=]+)")
			if names then
				for _ in string.gmatch(names, "[^,]+") do
					count += 1
				end
			end
		end
	end
	return count
end

local paths = {}
if #process.args > 0 then
	paths = process.args
else
	for _, name in fs.readDir(DIR) do
		if string.match(name, "%.luau$") then
			table.insert(paths, DIR .. "/" .. name)
		end
	end
	table.sort(paths)
end

local worst, worstPath = 0, nil
for _, path in paths do
	local source = fs.readFile(path)
	local base = string.match(path, "([^/]+)%.luau$")
	local compiled, err = pcall(luau.compile, source)
	check("uitest_compiles_" .. base, compiled, string.match(tostring(err), "^[^\n]*"))
	local n = countTopLevelLocals(source)
	if n > worst then
		worst, worstPath = n, path
	end
	check("uitest_locals_" .. base, n <= CAP, ("%d top-level locals > cap %d"):format(n, CAP))
end
check("uitest_locals_files_found", #paths >= 1, #paths)

print(("[UITEST_LOCALS] cap=%d max=%d (%s) pass=%d fail=%d"):format(CAP, worst, tostring(worstPath), pass, fail))
process.exit(fail > 0 and 1 or 0)
