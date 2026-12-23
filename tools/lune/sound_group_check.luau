-- lead 2026-11-30: the mute's implementation limit; every Sound our content makes carries a SoundGroup
-- (BIOME_ENVIRONMENT_SPEC 6). Client/SoundMute silences a Sound through its SoundGroup, or because it sits under
-- SoundService, PlayerGui or a character: an ungrouped Sound made at runtime in plain Workspace is not silenced. This
-- offline guard fails when our content ships or makes such a Sound. Its Studio half is ServerTest/SoundGroupTests
-- (sound_groups_live: the live Workspace after join and after a race). Checks:
--   shipped_<project>:<path>  every Sound in what the Rojo project files map (.rbxm, .rbxmx, .model.json, inline
--     $className) has a SoundGroup, or lands where the mute reaches it: SoundService, StarterGui (PlayerGui), or
--     Workspace (ImpactSounds.server runs SoundGroups.Adopt(workspace) at start). A Sound in ServerStorage or
--     ReplicatedStorage is a template: it passes only when TEMPLATES names the consumer that clones it and that
--     consumer's clone site passes the source check below.
--   source_<file>:<line>  every Instance.new("Sound") and every Clone of a Sound (a variable or expression named
--     *sound*) outside the test folders sets <var>.SoundGroup before <var>.Parent, or is in PARENT_OK with the parent
--     it must use and a proof line (it lands under PlayerGui or SoundService). Instance.new("Sound", parent) fails.
--   loader_<file>  every source file that loads uploaded models (LoadAsset, GetObjects, InsertService) or clones the
--     place's ServerStorage.BakedModels copies runs SoundGroups.Adopt on them.
-- Prints NOT COVERED for what can not be checked offline. Run from the repo root:
--   lune run tools/lune/sound_group_check        exit 1 on any failed check.
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local PROJECTS = { "default.project.json", "world2.project.json" }
local TEST_DIRS = { "src/client/UiTest/", "src/server/ServerTest/" }

-- Template Sounds (never played where they are shipped): DataModel path prefix -> the consumer that clones them
local TEMPLATES = {
	["ServerStorage.AudioBank"] = {
		Consumer = "src/client/UiFeedback.luau", -- clones a bank Sound per play, its SoundGroup set first
		Why = "the audio bank (docs/AUDIO_SPEC.md 1), copied to ReplicatedStorage by ImpactSounds.server; every cue play clones one into UiSfx / WorldSfx",
	},
	["ReplicatedStorage.AudioBank"] = {
		Consumer = "src/client/UiFeedback.luau",
		Why = "ImpactSounds.server's copy of the bank; UiFeedback clones each play into its group",
	},
}
-- Sound sites that parent before (or without) a SoundGroup because they land where the mute reaches them.
-- "<file>:<var>" -> { Parent = the exact right-hand side of its Parent line, Proof = { file, plain text }, Why }
-- Empty since 2026-12-23 (AUDIO_SPEC 3): RacerMotion's engine press tick is gone; the press plays the bank's UiPress.
local PARENT_OK = {}
local NOT_COVERED = {
	"the place file's own saved content (Workspace and ServerStorage of the .rbxl, e.g. ServerStorage.BakedModels): not in the repo; ImpactSounds.server adopts Workspace at start, sound_groups_live walks it in Studio",
	"uploaded models' contents (biome, portal, plaza, character assets): fetched at runtime; only their loaders' SoundGroups.Adopt call is checked (loader_*)",
	"Clones of a Sound held in a variable or expression not named *sound*, and Sounds inside cloned models: not followed by the source scan",
	"Roblox's own Sounds (RbxCharacterSounds under a character): the mute reaches them through the character",
}

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail and tostring(detail) or ""))
	end
end

local function files(dir, out)
	out = out or {}
	if fs.isFile(dir) then
		table.insert(out, dir)
		return out
	end
	if not fs.isDir(dir) then
		return out
	end
	for _, name in fs.readDir(dir) do
		files(dir .. "/" .. name, out)
	end
	return out
end

local function isTest(path)
	for _, prefix in TEST_DIRS do
		if string.sub(path, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function plain(text)
	return (string.gsub(text, "%p", "%%%0"))
end

-- Source check -------------------------------------------------------------------------------------------------------
local sourceOk = {} -- file -> true when every Sound site in it passed
local siteCount = 0

local function followVar(path, lines, i, var)
	local key = path .. ":" .. var
	local group, parent, parentRhs
	for j = i + 1, math.min(#lines, i + 120) do
		local line = lines[j]
		if not group and string.match(line, "^%s*" .. plain(var) .. "%.SoundGroup%s*=") then
			group = j
		end
		local rhs = string.match(line, "^%s*" .. plain(var) .. "%.Parent%s*=%s*(.-)%s*$")
		if rhs then
			parent, parentRhs = j, rhs
			break
		end
	end
	if group and parent and group < parent then
		return true
	end
	local allowed = PARENT_OK[key]
	if allowed then
		local proof = fs.isFile(allowed.Proof[1]) and fs.readFile(allowed.Proof[1]) or ""
		local found = string.find(proof, allowed.Proof[2], 1, true) ~= nil
		if parentRhs == allowed.Parent and found then
			return true
		end
		return false,
			("PARENT_OK %s is stale: Parent = %s (want %s), proof %s"):format(
				key,
				tostring(parentRhs),
				allowed.Parent,
				found and "found" or "missing"
			)
	end
	if not parent then
		return false, var .. " is never parented in the 120 lines after it is made (can not follow)"
	end
	if not group then
		return false, ("%s.Parent at line %d with no SoundGroup set"):format(var, parent)
	end
	return false, ("%s.SoundGroup at line %d is set after %s.Parent at line %d"):format(var, group, var, parent)
end

local usedAllow = {}
for _, path in files("src") do
	if not string.match(path, "%.luau$") or isTest(path) then
		continue
	end
	local text = fs.readFile(path)
	local lines = string.split(text, "\n")
	local fileOk = true
	for i, line in lines do
		local code = string.gsub(line, "%-%-.*$", "")
		local site, ok, why
		if string.find(code, 'Instance.new("Sound"', 1, true) then
			site = true
			if string.find(code, 'Instance.new("Sound",', 1, true) then
				ok, why = false, 'Instance.new("Sound", parent) parents before any SoundGroup'
			else
				local var = string.match(code, '([%w_%.]+)%s*=%s*Instance%.new%("Sound"%)')
				if var then
					ok, why = followVar(path, lines, i, var)
					usedAllow[path .. ":" .. var] = true
				else
					ok, why = false, "a Sound not assigned to a variable (can not follow)"
				end
			end
		elseif string.find(code, ":Clone()", 1, true) then
			local var, expr = string.match(code, "([%w_%.]+)%s*=%s*(.-):Clone%(%)")
			local named = string.lower(var or "") .. " " .. string.lower(expr or code)
			if string.find(named, "sound", 1, true) then
				site = true
				if var then
					ok, why = followVar(path, lines, i, var)
					usedAllow[path .. ":" .. var] = true
				else
					ok, why = false, "a Sound Clone not assigned to a variable (can not follow)"
				end
			end
		end
		if site then
			siteCount += 1
			fileOk = fileOk and ok
			check(("source_%s:%d"):format(path, i), ok, why)
		end
	end
	sourceOk[path] = fileOk
end
for key in PARENT_OK do
	check("source_parent_ok_used_" .. key, usedAllow[key] == true, "no Sound site matches this PARENT_OK row")
end

-- Loader check -------------------------------------------------------------------------------------------------------
for _, path in files("src") do
	if not string.match(path, "%.luau$") or isTest(path) then
		continue
	end
	local text = string.gsub(fs.readFile(path), "%-%-[^\n]*", "")
	local loads = string.find(text, "LoadAsset", 1, true)
		or string.find(text, "GetObjects", 1, true)
		or string.find(text, "InsertService", 1, true)
		or string.find(text, "BakedModels", 1, true) -- the place's saved copies of uploads (cloned like a load)
	if loads then
		check(
			"loader_" .. path,
			string.find(text, "SoundGroups.Adopt(", 1, true) ~= nil,
			"loads models, no SoundGroups.Adopt"
		)
	end
end

-- Shipped content check ----------------------------------------------------------------------------------------------
local workspaceAdopted = fs.isFile("src/server/ImpactSounds.server.luau")
	and string.find(fs.readFile("src/server/ImpactSounds.server.luau"), "SoundGroups.Adopt(workspace)", 1, true)
		~= nil
local shippedSounds = 0

local bankShipped = {} -- project -> Sounds shipped in ServerStorage.AudioBank
local function judge(project, dmPath, groupName)
	shippedSounds += 1
	if string.sub(dmPath, 1, #"ServerStorage.AudioBank.") == "ServerStorage.AudioBank." then
		bankShipped[project] = (bankShipped[project] or 0) + 1
	end
	local service = string.match(dmPath, "^([^%.]+)")
	local ok, why = false, nil
	if groupName then
		ok = true
	elseif service == "SoundService" or service == "StarterGui" then
		ok = true
	elseif service == "Workspace" then
		ok, why = workspaceAdopted, "ungrouped in Workspace and ImpactSounds.server no longer adopts Workspace"
	elseif service == "ServerStorage" or service == "ReplicatedStorage" then
		local row
		for prefix, r in TEMPLATES do
			if string.sub(dmPath, 1, #prefix) == prefix then
				row = r
			end
		end
		if not row then
			why = "a template with no SoundGroup and no TEMPLATES row naming its consumer"
		elseif sourceOk[row.Consumer] ~= true then
			why = "consumer " .. row.Consumer .. " fails the source check (or is missing)"
		else
			ok = true
		end
	else
		why = "ungrouped Sound in " .. tostring(service)
	end
	check(("shipped_%s:%s"):format(project, dmPath), ok, why)
end

local function walkInstance(project, dmPath, inst)
	if inst:IsA("Sound") then
		local okRef, group = pcall(function()
			return inst.SoundGroup
		end)
		judge(project, dmPath, okRef and group and group.Name or nil)
	end
	for _, child in inst:GetChildren() do
		walkInstance(project, dmPath .. "." .. child.Name, child)
	end
end

local function walkModelJson(project, dmPath, node)
	if node.className == "Sound" then
		local props = node.properties or {}
		judge(project, dmPath, props.SoundGroup and "set" or nil)
	end
	for _, child in node.children or {} do
		walkModelJson(project, dmPath .. "." .. (child.name or "?"), child)
	end
end

local readModels = 0
local function walkFile(project, dmPath, file, isRoot)
	if string.match(file, "%.rbxmx?$") then
		readModels += 1
		local okRead, roots = pcall(roblox.deserializeModel, fs.readFile(file))
		check("shipped_read_" .. file, okRead, roots)
		if okRead then
			for _, root in roots do
				-- a $path to a model file is the node itself (one root takes the node's name)
				walkInstance(project, isRoot and #roots == 1 and dmPath or dmPath .. "." .. root.Name, root)
			end
		end
	elseif string.match(file, "%.model%.json$") then
		readModels += 1
		local okRead, node = pcall(serde.decode, "json", fs.readFile(file))
		check("shipped_read_" .. file, okRead, node)
		if okRead then
			local name = string.match(file, "([^/]+)%.model%.json$")
			walkModelJson(project, isRoot and dmPath or dmPath .. "." .. name, node)
		end
	end
end

local function walkNode(project, dmPath, node)
	if node["$className"] == "Sound" then
		local props = node["$properties"] or {}
		judge(project, dmPath, props.SoundGroup and "set" or nil)
	end
	local path = node["$path"]
	if type(path) == "string" then
		if fs.isFile(path) then
			walkFile(project, dmPath, path, true)
		elseif fs.isDir(path) then
			for _, file in files(path) do
				-- folder/sub/X.model.json -> dmPath.sub.X
				local rel = string.sub(file, #path + 2)
				local dir = string.match(rel, "^(.*)/[^/]+$")
				local base = dir and (dmPath .. "." .. string.gsub(dir, "/", ".")) or dmPath
				walkFile(project, base, file, false)
			end
		end
	end
	for key, child in node do
		if type(child) == "table" and string.sub(key, 1, 1) ~= "$" then
			walkNode(project, dmPath == "" and key or dmPath .. "." .. key, child)
		end
	end
end

for _, project in PROJECTS do
	if fs.isFile(project) then
		local tree = serde.decode("json", fs.readFile(project)).tree
		walkNode(project, "", tree)
	else
		check("project_exists_" .. project, false, "missing")
	end
end

-- docs/AUDIO_SPEC.md 7: the check covers the bank; every project ships it (its Sounds are templates, judged above)
for _, project in PROJECTS do
	check("bank_shipped_" .. project, (bankShipped[project] or 0) > 0, "no Sound under ServerStorage.AudioBank")
end

print(
	("[SOUNDGROUP] sources: %d Sound sites; shipped: %d model files, %d Sounds; Workspace adopted at start: %s"):format(
		siteCount,
		readModels,
		shippedSounds,
		tostring(workspaceAdopted)
	)
)
for _, line in NOT_COVERED do
	print("  NOT COVERED " .. line)
end
print(("[SOUNDGROUP] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
