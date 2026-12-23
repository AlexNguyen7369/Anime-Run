--!nonstrict
-- Security audit S-12 (low), offline (L20c, lead 2026-12-21): every *.server.luau directly under ServerTest guards itself
-- with IsStudio() before its first require, so a live server never runs the test harness. The same rule as
-- SecurityAuditTests.harness_scripts_guard_studio, which needs Script.Source and so plugin security (an Edit-mode
-- command run); here the sources are read as files. Comments do not count. At least one script must be found.
-- Run from the repo root:  lune run tools/lune/harness_guard_check [<folder>]   (default src/server/ServerTest)
-- Exit 1 on any failing check.
local fs = require("@lune/fs")
local process = require("@lune/process")

local DIR = process.args[1] or "src/server/ServerTest"

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end

local names = {}
for _, name in fs.readDir(DIR) do
	if string.match(name, "%.server%.luau$") and fs.isFile(DIR .. "/" .. name) then
		table.insert(names, name)
	end
end
table.sort(names)
for _, name in names do
	local script = string.match(name, "^(.-)%.server%.luau$")
	local code = string.gsub(fs.readFile(DIR .. "/" .. name), "%-%-[^\n]*", "") -- comments do not count
	local guard = string.find(code, "IsStudio%(%)")
	local firstRequire = string.find(code, "require%s*%(")
	check(
		"harness_guard_studio_" .. script,
		guard ~= nil and (firstRequire == nil or guard < firstRequire),
		("IsStudio at %s, first require at %s"):format(tostring(guard), tostring(firstRequire))
	)
end
check("harness_guard_scripts_found", #names >= 1, #names)

print(("[HARNESS_GUARD] %s pass=%d fail=%d"):format(DIR, pass, fail))
process.exit(fail > 0 and 1 or 0)
