-- docs/STUDIO_OWED.md: the Studio runs still owed, per world (L23, lead 2026-12-21). From the repo root:
--   lune run tools/lune/studio_owed            checks the list and the Studio-only done relay; exit 1 on any fail
--   lune run tools/lune/studio_owed <world>    the same, then writes build/studio/run_owed_w<world>.lua: the run order of
--                                              that world's rows spliced into tools/studio/run_owed.server.luau, to paste
--                                              into execute_luau (Server)
-- Checks:
--   the tables: one per world, the fixed columns, Kind server/ui/click, Viewport the world's window or phone, Budget 30-1800 s,
--     no row twice, every leftovers row's scenario exists in this source (Scenarios.luau or Client/UiTest);
--   the run order: every server row, then the UI rows, then the click rows, each in table order (fixture below);
--   the build: the generated script compiles (Luau) and carries the world's rows;
--   the relay (Server/ServerTest/UiTestDone): its RemoteEvent is made only after a RunService:IsStudio() return and
--     only while SaveIsolated is true; the handler checks the sender is the test player and the name a bounded string;
--     the client harness only looks it up (no WaitForChild) and no other source names it.
--   Each source rule is also run against a broken copy (selftest_*), which must fail: the red proof.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local DOC = "docs/STUDIO_OWED.md"
local TEMPLATE = "tools/studio/run_owed.server.luau"
local WINDOW = { [1] = "1271x406", [2] = "1271x599" }
local COLUMNS = { "Scenario", "Kind", "Viewport", "Budget", "Branch", "Proves", "Source" }
local HERE_BRANCH = "leftovers" -- rows of this branch must name a scenario this source has

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
		print(("  PASS %s"):format(name))
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
	return ok
end

-- Code only: comments dropped, so a comment naming a call does not count.
local function code(source)
	source = string.gsub(source, "%-%-%[(=*)%[.-%]%1%]", "")
	return (string.gsub(source, "%-%-[^\n]*", ""))
end

local function trim(s)
	return (string.match(s, "^%s*(.-)%s*$"))
end

local function cells(line)
	local out = {}
	local body = string.match(line, "^|(.*)|%s*$")
	if not body then
		return nil
	end
	for cell in string.gmatch(body .. "|", "([^|]*)|") do
		table.insert(out, trim(cell))
	end
	return out
end

-- Parses the doc: { [world] = { rows }, errors = { ... } }. A row: { name, kind, viewport, budget, branch, proves,
-- source, line }.
local function parse(text)
	local worlds, errors = {}, {}
	local world, header = nil, nil
	local n = 0
	for line in string.gmatch(text .. "\n", "([^\n]*)\n") do
		n += 1
		local w = string.match(line, "^## World (%d+)%s*$")
		if w then
			world, header = tonumber(w), nil
			if worlds[world] then
				table.insert(errors, ("line %d: World %d has two tables"):format(n, world))
			end
			worlds[world] = {}
		elseif string.match(line, "^## ") then
			world, header = nil, nil
		elseif world and string.match(line, "^|") then
			local row = cells(line)
			if not header then
				header = row
				local same = #row == #COLUMNS
				for i, column in COLUMNS do
					same = same and row[i] == column
				end
				if not same then
					table.insert(
						errors,
						("line %d: World %d columns are %s, want %s"):format(
							n,
							world,
							table.concat(row, ", "),
							table.concat(COLUMNS, ", ")
						)
					)
				end
			elseif string.match(line, "^|%s*%-%-%-") then
				-- the separator row
			elseif #row ~= #COLUMNS then
				table.insert(errors, ("line %d: %d cells, want %d"):format(n, #row, #COLUMNS))
			else
				table.insert(worlds[world], {
					name = row[1],
					kind = row[2],
					viewport = row[3],
					budget = tonumber(row[4]),
					branch = row[5],
					proves = row[6],
					source = row[7],
					line = n,
				})
			end
		end
	end
	return worlds, errors
end

-- Row rules for one world: a list of problems.
local function rowProblems(world, rows, exists)
	local problems, seen = {}, {}
	for _, row in rows do
		local at = ("World %d line %d %s"):format(world, row.line, row.name)
		if not string.match(row.name, "^[%w_]+$") or #row.name > 64 then
			table.insert(problems, at .. ": name not a scenario id")
		end
		if row.kind ~= "server" and row.kind ~= "ui" and row.kind ~= "click" then
			table.insert(problems, at .. ": Kind " .. row.kind)
		end
		if row.viewport ~= WINDOW[world] and row.viewport ~= "phone" then
			table.insert(
				problems,
				at .. ": Viewport " .. row.viewport .. ", want " .. tostring(WINDOW[world]) .. " or phone"
			)
		end
		if not row.budget or row.budget ~= math.floor(row.budget) or row.budget < 30 or row.budget > 1800 then
			table.insert(problems, at .. ": Budget " .. tostring(row.budget))
		end
		if not string.match(row.branch, "^[%w_%-/]+$") then
			table.insert(problems, at .. ": Branch " .. row.branch)
		end
		if row.proves == "" or row.source == "" then
			table.insert(problems, at .. ": Proves and Source must be filled")
		end
		local key = row.name .. "|" .. row.branch .. "|" .. row.viewport
		if seen[key] then
			table.insert(problems, at .. ": twice (line " .. seen[key] .. ")")
		end
		seen[key] = row.line
		if exists and row.branch == HERE_BRANCH and not exists(row.kind, row.name) then
			table.insert(problems, at .. ": no such " .. row.kind .. " scenario in this source")
		end
	end
	return problems
end

-- Run order: every server row, then the UI rows, each in table order.
local function order(rows)
	local out = {}
	for _, kind in { "server", "ui", "click" } do
		for _, row in rows do
			if row.kind == kind then
				table.insert(out, row)
			end
		end
	end
	return out
end

local function luaString(s)
	return string.format("%q", s)
end

-- The pasteable script for `world`: the template with WORLD and the ordered rows filled in.
local function build(template, world, rows)
	local parts = { "{\n" }
	for _, row in order(rows) do
		table.insert(
			parts,
			("\t{ name = %s, kind = %s, viewport = %s, budget = %d, branch = %s },\n"):format(
				luaString(row.name),
				luaString(row.kind),
				luaString(row.viewport),
				row.budget,
				luaString(row.branch)
			)
		)
	end
	table.insert(parts, "}")
	local list = table.concat(parts)
	local out, a = string.gsub(template, "nil %-%-%[%[STUDIO_OWED:WORLD%]%]", tostring(world), 1)
	local b
	out, b = string.gsub(out, "nil %-%-%[%[STUDIO_OWED:LIST%]%]", function()
		return list
	end, 1)
	return out, a == 1 and b == 1
end

-- Source rules for the Studio-only relay ----------------------------------------------------------------------------
local REMOTE = "UiTestScenarioDone"

-- the server receiver: problems, empty when the rules hold
local function relayProblems(source)
	local c = code(source)
	local problems = {}
	local studioReturn = string.find(c, "if not RunService:IsStudio%(%) then%s+return%s+end")
	local make = string.find(c, 'Instance%.new%("RemoteEvent"%)')
	if not make then
		table.insert(problems, "no RemoteEvent made")
	elseif not studioReturn or studioReturn > make then
		table.insert(problems, "RemoteEvent made without a RunService:IsStudio() return before it")
	end
	local _, count = string.gsub(c, 'Instance%.new%("RemoteEvent"%)', "")
	if count > 1 then
		table.insert(problems, "more than one RemoteEvent made")
	end
	local makeFn = string.match(c, "local function make%(%)(.-)\nend")
	local gate = makeFn and string.find(makeFn, 'GetAttribute%("SaveIsolated"%) ~= true.-then%s+return')
	local made = makeFn and string.find(makeFn, 'Instance%.new%("RemoteEvent"%)')
	if not gate or not made or gate > made then
		table.insert(problems, "RemoteEvent not gated on SaveIsolated == true inside make()")
	end
	local handler = string.match(c, "local function onDone%(player, name, pass, kind%)(.-)\nend")
	if not handler then
		table.insert(problems, "no onDone(player, name, pass, kind) handler")
	else
		if not string.find(handler, "player ~= testPlayer%(%)") then
			table.insert(problems, "handler does not check the sender is the test player")
		end
		if not string.find(handler, 'type%(name%) ~= "string"') or not string.find(handler, "#name > ") then
			table.insert(problems, "handler does not bound the name (string, length)")
		end
		if not string.find(handler, 'kind ~= nil and kind ~= "click"') then
			table.insert(problems, "handler does not refuse a kind other than nil or click")
		end
		if not string.find(handler, 'kind == "click" and "UiTestClick" or "UiTestScenario"') then
			table.insert(problems, "handler does not check a click against UiTestClick")
		end
	end
	if not string.find(c, "OnServerEvent:Connect%(onDone%)") then
		table.insert(problems, "OnServerEvent not connected to onDone")
	end
	return problems
end

-- the client harness: looks the remote up, never waits for it
local function harnessProblems(source)
	local c = code(source)
	local problems = {}
	if not string.find(c, 'FindFirstChild%("' .. REMOTE .. '"%)') then
		table.insert(problems, "client harness does not look the remote up with FindFirstChild")
	end
	if string.find(c, 'WaitForChild%("' .. REMOTE .. '"') then
		table.insert(problems, "client harness waits for the remote")
	end
	if string.find(c, "OnClientEvent") and string.find(c, REMOTE .. "[^\n]*OnClientEvent") then
		table.insert(problems, "client listens to the remote")
	end
	return problems
end

local function listFiles(dir, out)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			listFiles(path, out)
		elseif string.match(name, "%.luau$") then
			table.insert(out, path)
		end
	end
	return out
end

-- Run ----------------------------------------------------------------------------------------------------------------
local world = tonumber(process.args[1])

print("[STUDIO_OWED] list")
local worlds, errors = parse(fs.readFile(DOC))
check("doc_parses", #errors == 0, table.concat(errors, "; "))
local uiSources = {}
for _, path in listFiles("src/client/UiTest", {}) do
	table.insert(uiSources, code(fs.readFile(path)))
end
local scenarios = code(fs.readFile("src/server/ServerTest/Scenarios.luau"))
local uiSpec = code(fs.readFile("src/client/UiTest/UiSpec.luau"))
local function exists(kind, name)
	local n = string.gsub(name, "%W", "%%%0")
	if kind == "server" then
		return string.find(scenarios, "\n%s*Scenarios%." .. n .. "%s*=") ~= nil
			or string.find(scenarios, "function Scenarios%." .. n .. "%(") ~= nil
	end
	if kind == "click" then
		return string.find(uiSpec, '\n%s*Id = "' .. n .. '",') ~= nil
	end
	for _, source in uiSources do
		for _, pattern in
			{
				"function S%." .. n .. "%(",
				"\nS%." .. n .. "%s*=",
				"function scenarios%." .. n .. "%(",
				"scenarios%." .. n .. "%s*=",
			}
		do
			if string.find(source, pattern) then
				return true
			end
		end
	end
	return false
end
for w in WINDOW do
	local rows = worlds[w] or {}
	check(("world%d_has_rows"):format(w), #rows > 0, #rows)
	local problems = rowProblems(w, rows, exists)
	check(("world%d_rows_valid"):format(w), #problems == 0, table.concat(problems, "; "))
end
for w in worlds do
	check(("world%d_known"):format(w), WINDOW[w] ~= nil, "no window for World " .. w)
end

print("[STUDIO_OWED] parse and order fixtures")
do
	local fixture = table.concat({
		"## World 1",
		"",
		"| " .. table.concat(COLUMNS, " | ") .. " |",
		"| --- | --- | --- | --- | --- | --- | --- |",
		"| ui_a | ui | 1271x406 | 60 | leftovers | a | s |",
		"| srv_b | server | 1271x406 | 60 | leftovers | b | s |",
		"| ui_c | ui | phone | 60 | leftovers | c | s |",
		"| srv_d | server | 1271x406 | 60 | rec7 | d | s |",
		"| click_f | click | 1271x406 | 60 | leftovers | f | s |",
		"| ui_e | ui | 1271x406 | 90 | leftovers | e | s |",
		"## Not a world",
		"| ignored | x | y | z | w | v | u |",
	}, "\n")
	local fw, ferr = parse(fixture)
	check("fixture_parses", #ferr == 0 and fw[1] ~= nil and #fw[1] == 6, #ferr > 0 and ferr[1] or #(fw[1] or {}))
	local names = {}
	for _, row in order(fw[1] or {}) do
		table.insert(names, row.name)
	end
	local got = table.concat(names, ",")
	check("fixture_order_server_then_ui", got == "srv_b,srv_d,ui_a,ui_c,ui_e,click_f", got)
	local bad = parse(table.concat({
		"## World 2",
		"| Scenario | Kind | Viewport | Budget | Branch | Proves | Source |",
		"| --- | --- | --- | --- | --- | --- | --- |",
		"| ui_a | client | 1271x406 | 5 | leftovers |  | s |",
		"| ui_a | client | 1271x406 | 5 | leftovers |  | s |",
	}, "\n"))
	local problems = rowProblems(2, bad[2], nil)
	-- kind, viewport (World 1's window in World 2), budget, proves; the second row again, and twice
	check("fixture_bad_rows_found", #problems == 9, #problems .. ": " .. table.concat(problems, "; "))
	local _, missing = parse("## World 1\n| Scenario | Kind |\n| --- | --- |\n| a | ui |\n")
	check("fixture_bad_columns_found", #missing >= 1, #missing)
end

print("[STUDIO_OWED] build")
local template = fs.readFile(TEMPLATE)
for w in WINDOW do
	local text, filled = build(template, w, worlds[w] or {})
	check(("world%d_build_filled"):format(w), filled)
	local compiled = pcall(luau.compile, text)
	check(("world%d_build_compiles"):format(w), compiled)
	local _, rowsIn = string.gsub(text, "\t{ name = ", "")
	check(("world%d_build_has_every_row"):format(w), rowsIn == #(worlds[w] or {}), rowsIn)
	if w == world then
		fs.writeDir("build/studio")
		local path = ("build/studio/run_owed_w%d.lua"):format(w)
		fs.writeFile(path, text)
		print(("[STUDIO_OWED] wrote %s (%d rows)"):format(path, rowsIn))
	end
end
check("template_unfilled_refuses", string.find(template, "paste build/studio/run_owed_w") ~= nil)

print("[STUDIO_OWED] relay")
local relaySource = fs.readFile("src/server/ServerTest/UiTestDone.server.luau")
local relay = relayProblems(relaySource)
check("relay_studio_isolated_validated", #relay == 0, table.concat(relay, "; "))
local harness = harnessProblems(fs.readFile("src/client/UiTest/UiTestHarness.client.luau"))
check("harness_looks_up_only", #harness == 0, table.concat(harness, "; "))
local others = {}
for _, path in listFiles("src", {}) do
	if
		path ~= "src/server/ServerTest/UiTestDone.server.luau"
		and path ~= "src/client/UiTest/UiTestHarness.client.luau"
		and string.find(code(fs.readFile(path)), REMOTE, 1, true)
	then
		table.insert(others, path)
	end
end
check("no_other_source_names_remote", #others == 0, table.concat(others, ", "))
-- red proof: each rule fails on a broken copy
local function broken(name, from, to)
	local copy, n = string.gsub(relaySource, from, to, 1)
	check("selftest_" .. name, n == 1 and #relayProblems(copy) > 0, n == 1 and "rule did not fail" or "edit missed")
end
broken("no_studio_guard", "if not RunService:IsStudio%(%) then%s+return%s+end", "")
broken("no_isolation_gate", 'GetAttribute%("SaveIsolated"%) ~= true or ', "")
broken("no_player_check", "if player ~= testPlayer%(%) then", "if false then")
broken("no_name_bound", "#name > UiTestDone%.MAX_NAME", "false")
broken(
	"two_remotes",
	'local remote = Instance%.new%("RemoteEvent"%)',
	'local remote = Instance.new("RemoteEvent")\n\tInstance.new("RemoteEvent")'
)
broken("not_connected", "OnServerEvent:Connect%(onDone%)", "Name = remote.Name")
broken(
	"made_outside_make",
	'\tlocal remote = Instance%.new%("RemoteEvent"%)',
	'\tlocal remote = ReplicatedStorage:FindFirstChild("x")'
)
broken("any_kind", ' or %(kind ~= nil and kind ~= "click"%)', "")
broken("click_vs_scenario", 'kind == "click" and "UiTestClick" or "UiTestScenario"', '"UiTestScenario"')
-- the existence rules: an unknown click id and server name fail; an indented registration counts
check("selftest_unknown_click", not exists("click", "no_such_click_id"), "an unknown click id passed")
check("selftest_unknown_server", not exists("server", "no_such_scenario"), "an unknown server scenario passed")
check("selftest_indented_server", exists("server", "auto_toggle_burst_limited"), "indented Scenarios.x = not found")
local listening = harnessProblems('ReplicatedStorage:FindFirstChild("' .. REMOTE .. '").OnClientEvent:Connect(print)')
check("selftest_harness_listens", #listening > 0, "rule did not fail")
local waiting = harnessProblems('ReplicatedStorage:WaitForChild("' .. REMOTE .. '"):FireServer("x", true)')
check("selftest_harness_wait", #waiting > 0, "rule did not fail")

print(("[STUDIO_OWED] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
