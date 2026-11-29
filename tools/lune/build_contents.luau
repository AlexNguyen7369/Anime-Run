-- What the two release builds ship (audit 2026-11-29 T-07, T-21, T-22, T-34, T-35; docs/audit/2026-11-29/tests.md).
-- Builds both places with Rojo into a temp folder (or reads the two files given), then checks:
--   T-07 (a) Main's first statement is the non-Studio strip and names ServerTest and UiTest, and both folders are at
--        exactly ServerScriptService.Server.ServerTest and StarterPlayer.StarterPlayerScripts.Client.UiTest (a rename
--        would silently defeat the strip);
--        (b) every Script and LocalScript under those two folders has RunService:IsStudio() in its first 30 lines (script
--        start order is not defined: one without its own guard may run before Main removes it on a live server);
--   T-35 (c) TestConfig.Enabled is false;
--   T-21 no LocalScript or Script ships Disabled; no empty Folder under ReplicatedStorage.Shared;
--   T-34 the only writers of the ServerTestRunning attribute are under ServerTest;
--   T-22 every $path of both project files exists; the two trees are equal once ReplicatedStorage.WorldId is removed;
--        WorldId.Value is 2 in world2.project.json and absent from default.project.json.
-- Run from the repo root:  lune run tools/lune/build_contents [w1.rbxl w2.rbxl]      exit 1 on any failed check.
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail and tostring(detail) or ""))
	end
end

local builds = {}
if process.args[1] and process.args[2] then
	builds = { { "w1", process.args[1] }, { "w2", process.args[2] } }
else
	local dir = (process.env.TMPDIR or "/tmp") .. "/animerun_build_contents_" .. tostring(os.time())
	fs.writeDir(dir)
	for _, row in { { "w1", "default.project.json" }, { "w2", "world2.project.json" } } do
		local out = dir .. "/" .. row[1] .. ".rbxl"
		local built = process.exec("rojo", { "build", row[2], "-o", out })
		check(row[1] .. "_rojo_build", built.ok, built.stderr)
		table.insert(builds, { row[1], out })
	end
end

local function at(root, path)
	local node = root
	for part in string.gmatch(path, "[^%.]+") do
		node = node and node:FindFirstChild(part)
	end
	return node
end
local function isScript(inst)
	return inst.ClassName == "Script" or inst.ClassName == "LocalScript"
end
local function firstLines(source, n)
	local out, count = {}, 0
	for line in string.gmatch(source .. "\n", "([^\n]*)\n") do
		count += 1
		if count > n then
			break
		end
		table.insert(out, line)
	end
	return table.concat(out, "\n")
end
-- the first statement of a source: skip the --!directive and comment lines
local function firstStatement(source)
	local lines = {}
	local started = false
	for line in string.gmatch(source .. "\n", "([^\n]*)\n") do
		if not started then
			if string.match(line, "^%s*$") or string.match(line, "^%s*%-%-") then
				continue
			end
			started = true
		end
		table.insert(lines, line)
		if string.match(line, "^end%s*$") then
			break
		end
	end
	return table.concat(lines, "\n")
end

local TEST_FOLDERS = {
	"ServerScriptService.Server.ServerTest",
	"StarterPlayer.StarterPlayerScripts.Client.UiTest",
}

for _, build in builds do
	local tag, file = build[1], build[2]
	local okRead, game = pcall(function()
		return roblox.deserializePlace(fs.readFile(file))
	end)
	check(tag .. "_place_reads", okRead, okRead and nil or game)
	if not okRead then
		continue
	end

	-- (a) Main strips both test folders first thing, by these exact paths
	local main = at(game, "ServerScriptService.Server.Main")
	local first = main and firstStatement(main.Source) or ""
	check(tag .. "_main_present", main ~= nil)
	check(
		tag .. "_main_first_statement_is_strip",
		string.find(first, '^if not game:GetService%("RunService"%):IsStudio%(%) then') ~= nil
			and string.find(first, '"ServerTest"', 1, true) ~= nil
			and string.find(first, '"UiTest"', 1, true) ~= nil,
		string.sub(first, 1, 120)
	)
	for _, path in TEST_FOLDERS do
		check(tag .. "_test_folder_at_" .. path, at(game, path) ~= nil)
	end

	-- (b) every test Script / LocalScript guards itself
	for _, path in TEST_FOLDERS do
		local folder = at(game, path)
		for _, inst in folder and folder:GetDescendants() or {} do
			if isScript(inst) then
				local head = firstLines(inst.Source, 30)
				check(
					tag .. "_studio_guard_" .. inst:GetFullName(),
					string.find(head, "IsStudio%(%)") ~= nil,
					"no RunService:IsStudio() in its first 30 lines"
				)
			end
		end
	end

	-- (c) T-35: the harness is not switched on in a commit
	local config = at(game, "ServerScriptService.Server.ServerTest.TestConfig")
	check(
		tag .. "_testconfig_enabled_false",
		config ~= nil and string.find(config.Source, "\n%s*Enabled = false,") ~= nil,
		"TestConfig.Enabled must be committed as false"
	)

	-- T-21: nothing ships switched off; no empty Folder in what every client downloads
	for _, inst in game:GetDescendants() do
		if isScript(inst) and inst.Disabled == true then
			check(tag .. "_no_disabled_script_" .. inst:GetFullName(), false, "ships Disabled")
		end
	end
	local shared = at(game, "ReplicatedStorage.Shared")
	for _, inst in shared and shared:GetDescendants() or {} do
		if inst.ClassName == "Folder" and #inst:GetChildren() == 0 then
			check(tag .. "_no_empty_shared_folder_" .. inst:GetFullName(), false, "empty Folder")
		end
	end

	-- T-34: only test code turns ServerTestRunning on or off
	local testRoot = at(game, TEST_FOLDERS[1])
	for _, inst in game:GetDescendants() do
		if
			(isScript(inst) or inst.ClassName == "ModuleScript") and not (testRoot and inst:IsDescendantOf(testRoot))
		then
			local src = inst.Source
			if string.find(src, 'SetAttribute%(%s*"ServerTestRunning"') then
				check(
					tag .. "_servertestrunning_writer_" .. inst:GetFullName(),
					false,
					"writes ServerTestRunning outside ServerTest"
				)
			end
		end
	end
	check(tag .. "_scanned", true)
end

-- T-22: the two project files
local function readJson(path)
	return serde.decode("json", fs.readFile(path))
end
local w1, w2 = readJson("default.project.json"), readJson("world2.project.json")
local function walk(node, fn, path)
	fn(node, path)
	for key, child in node do
		if type(child) == "table" and string.sub(key, 1, 1) ~= "$" then
			walk(child, fn, path .. "." .. key)
		end
	end
end
for _, row in { { "default", w1 }, { "world2", w2 } } do
	walk(row[2].tree, function(node, path)
		if node["$path"] then
			local p = node["$path"]
			check(row[1] .. "_path_exists_" .. path, fs.isFile(p) or fs.isDir(p), p)
		end
	end, "tree")
end
local rs1, rs2 = w1.tree.ReplicatedStorage, w2.tree.ReplicatedStorage
check("default_has_no_worldid", rs1.WorldId == nil)
check(
	"world2_worldid_is_2",
	rs2.WorldId ~= nil and rs2.WorldId["$className"] == "IntValue" and rs2.WorldId["$properties"].Value == 2
)
local function same(a, b)
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not same(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end
local stripped = serde.decode("json", serde.encode("json", w2))
stripped.tree.ReplicatedStorage.WorldId = nil
stripped.name = w1.name
check("project_trees_equal_but_worldid", same(w1.tree, stripped.tree))

print(("[BUILD] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
