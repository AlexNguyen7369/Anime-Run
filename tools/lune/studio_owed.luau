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

-- A click's UiSpec.Clicks NeedSetup ids (L31): the server setups the runner applies before it, the way ui-tester does.
-- `source` is UiSpec.luau without comments. Returns the list ({} when the click lists none), nil for an unknown id, or
-- false and a reason when NeedSetup is not a literal list of strings (a computed one cannot be read here).
local function clickNeeds(source, id)
	local at = string.find(source, '\n%s*Id = "' .. string.gsub(id, "%W", "%%%0") .. '",')
	if not at then
		return nil
	end
	local depth, open = 0, nil
	for i = at, 1, -1 do
		local ch = string.sub(source, i, i)
		if ch == "}" then
			depth += 1
		elseif ch == "{" then
			if depth == 0 then
				open = i
				break
			end
			depth -= 1
		end
	end
	local block = open and string.match(source, "^%b{}", open)
	if not block then
		return false, "no table round Id " .. id
	end
	local need = string.match(block, "NeedSetup = ([^\n]*)")
	if not need then
		return {}
	end
	local list = string.match(block, "NeedSetup = (%b{})")
	if not list or string.find(need, "^{") == nil then
		return false, "NeedSetup of " .. id .. " is not a literal list"
	end
	local ids = {}
	for item in string.gmatch(list, "[^{},%s][^,}]*") do
		local name = string.match(item, '^"([%w_:]+)"%s*$')
		if not name then
			return false, "NeedSetup of " .. id .. " holds " .. item
		end
		table.insert(ids, name)
	end
	return ids
end

-- Setups the runner's full 'restore' (UiTestSetup setups.restore) does not undo: only the client's UiTestSetupRequest
-- 'restore:<id>' does, and the server datamodel has no route to it. A click row needing one would leak it into every
-- later row, so the build check refuses it (L31b, lead 2026-12-21: no new server route).
local UNDONE_ONLY_BY_CLIENT = {
	no_passes = "passes stay off for the rest of the session",
}

-- Problems for this branch's click rows whose NeedSetup holds such a setup, naming the row and the setup.
local function leakProblems(world, rows, needsOf)
	local problems = {}
	for _, row in rows do
		if row.kind == "click" and row.branch == HERE_BRANCH then
			for _, id in needsOf(row.name) or {} do
				if UNDONE_ONLY_BY_CLIENT[id] then
					table.insert(
						problems,
						("World %d line %d %s: NeedSetup %s, which the server restore can not undo (%s)"):format(
							world,
							row.line or 0,
							row.name,
							id,
							UNDONE_ONLY_BY_CLIENT[id]
						)
					)
				end
			end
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

-- The pasteable script for `world`: the template with WORLD and the ordered rows filled in. needsOf(name) gives a
-- click row's NeedSetup ids (L31); a click row with none still gets setup = {} (snapshot and restore only).
local function build(template, world, rows, needsOf)
	local parts = { "{\n" }
	for _, row in order(rows) do
		local setup = ""
		if row.kind == "click" then
			local quoted = {}
			for _, id in (needsOf and needsOf(row.name)) or {} do
				table.insert(quoted, luaString(id))
			end
			setup = #quoted > 0 and (", setup = { " .. table.concat(quoted, ", ") .. " }") or ", setup = {}"
		end
		table.insert(
			parts,
			("\t{ name = %s, kind = %s, viewport = %s, budget = %d, branch = %s%s },\n"):format(
				luaString(row.name),
				luaString(row.kind),
				luaString(row.viewport),
				row.budget,
				luaString(row.branch),
				setup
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
-- a click row's NeedSetup must be readable here (this branch's rows only: another branch's UiSpec may differ)
local function needsOf(name)
	local ids = clickNeeds(uiSpec, name)
	return type(ids) == "table" and ids or {}
end
for w in WINDOW do
	local unreadable = {}
	for _, row in worlds[w] or {} do
		if row.kind == "click" and row.branch == HERE_BRANCH then
			local ids, why = clickNeeds(uiSpec, row.name)
			if ids == false then
				table.insert(unreadable, why)
			end
		end
	end
	check(("world%d_click_needs_readable"):format(w), #unreadable == 0, table.concat(unreadable, "; "))
	local leaks = leakProblems(w, worlds[w] or {}, needsOf)
	check(("world%d_click_needs_restorable"):format(w), #leaks == 0, table.concat(leaks, "; "))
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
	local text, filled = build(template, w, worlds[w] or {}, needsOf)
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

print("[STUDIO_OWED] click setups (L31)")
-- A click row runs its UiSpec.Clicks NeedSetup on the server first (snapshot, the ids, the click, restore), the way
-- ui-tester does: the runner gets the ids at build time.
do
	local got = clickNeeds and clickNeeds(uiSpec, "daily_claim")
	check(
		"click_needs_read",
		got ~= nil and table.concat(got, ",") == "daily_unclaimed,spy,progression_spy",
		got and table.concat(got, ",") or "no clickNeeds"
	)
	check("click_needs_unknown_nil", clickNeeds ~= nil and clickNeeds(uiSpec, "no_such_click_id") == nil)
	local computed = clickNeeds('\n{\n\tId = "gen",\n\tNeedSetup = i == 1 and need or { "spy" },\n}', "gen")
	check("click_needs_computed_refused", computed == false, tostring(computed))
	local none = clickNeeds('\n{\n\tId = "bare",\n\tGui = "X",\n}', "bare")
	check("click_needs_none_empty", type(none) == "table" and #none == 0, tostring(none))
	local built = build(template, 2, worlds[2] or {}, needsOf)
	check(
		"build_click_rows_carry_setup",
		string.find(built, 'kind = "click", [^\n]*setup = { "daily_unclaimed", "spy", "progression_spy" }') ~= nil
	)
	local runner = code(template)
	local snap = string.find(runner, 'serverSetup%("snapshot"%)')
	local each = string.find(runner, "for _, id in row%.setup or {} do")
	local trigger = string.find(runner, "SetAttribute%(trigger, row%.name%)")
	local restore = trigger and string.find(runner, 'serverSetup%("restore"%)', trigger) -- the one after the click
	check(
		"runner_setup_before_click_restore_after",
		snap and each and trigger and restore and snap < each and each < trigger and trigger < restore,
		("snapshot %s, ids %s, trigger %s, restore %s"):format(
			tostring(snap),
			tostring(each),
			tostring(trigger),
			tostring(restore)
		)
	)
end

-- a click whose restore failed leaked state into the next rows: never a pass
check(
	"runner_restore_failure_not_pass",
	string.find(code(template), 'if problem then[^\n]*%s+return "error", nil, nil, { "restore " %.%. problem') ~= nil
)

print("[STUDIO_OWED] setups restore can not undo (L31b)")
-- lead 2026-12-21: no new server route; a click row needing a setup the full 'restore' leaves in place fails the build
do
	local fixture = {
		{ name = "showcase_x", kind = "click", branch = HERE_BRANCH, line = 7 },
		{ name = "plain_y", kind = "click", branch = HERE_BRANCH, line = 8 },
	}
	local fixtureNeeds = { showcase_x = { "auto_racing", "no_passes" }, plain_y = { "spy" } }
	local problems = leakProblems and leakProblems(1, fixture, function(name)
		return fixtureNeeds[name]
	end) or {}
	check(
		"leak_row_and_setup_named",
		#problems == 1
			and string.find(problems[1], "showcase_x", 1, true) ~= nil
			and string.find(problems[1], "no_passes", 1, true) ~= nil,
		table.concat(problems, "; ")
	)
	local known = {}
	for id in UNDONE_ONLY_BY_CLIENT or {} do
		if not string.find(uiSpec, '\n%s*Id = "' .. id .. '",') then
			table.insert(known, id)
		end
	end
	check("leak_ids_are_setups", UNDONE_ONLY_BY_CLIENT ~= nil and #known == 0, table.concat(known, ", "))
end

print("[STUDIO_OWED] reader verdicts (L31)")
-- read_owed's classify(row, full, summary, cut) -> verdict, detail: a PASS needs a result line that says so.
do
	local reader = fs.readFile("tools/studio/read_owed.client.luau")
	local body = string.match(reader, "\nlocal function classify%(row, full, summary, cut%)\n.-\nend\n")
	local maxShown = string.match(reader, "\n(local MAX_FAILS_SHOWN = %d+)\n")
	local classify
	if body and maxShown then
		local okLoad, chunk = pcall(luau.load, maxShown .. body .. "\nreturn classify", { debugName = "classify" })
		classify = okLoad and chunk() or nil
	end
	check("reader_has_classify", classify ~= nil)
	local function verdict(row, full, summary, cut)
		if not classify then
			return "none"
		end
		return (classify(row, full, summary, cut))
	end
	local ui = function(result)
		return { kind = "ui", name = "ui_x", result = result }
	end
	local passing = { checks = { { name = "a", pass = true } } }
	local failing = { checks = { { name = "a", pass = true }, { name = "b", pass = false, value = 1, limit = 2 } } }
	check("verdict_pass_without_line_unverified", verdict(ui("pass"), nil, nil, nil) == "UNVERIFIED")
	check("verdict_pass_with_line_pass", verdict(ui("pass"), passing, nil, nil) == "PASS")
	check("verdict_pass_but_line_fails", verdict(ui("pass"), failing, nil, nil) == "FAIL")
	check(
		"verdict_pass_with_summary_pass",
		verdict(ui("pass"), nil, { pass = true, checks = 30, fail = 0 }, nil) == "PASS"
	)
	check(
		"verdict_pass_summary_fails",
		verdict(ui("pass"), nil, { pass = false, checks = 30, fail = 2 }, nil) == "FAIL"
	)
	check("verdict_fail_stays_fail", verdict(ui("fail"), nil, nil, 70000) == "FAIL")
	check("verdict_timeout_kept", verdict(ui("timeout"), nil, nil, nil) == "TIMEOUT")
	check("verdict_click_pass_without_line", verdict({ kind = "click", name = "c", result = "pass" }) == "UNVERIFIED")
	check(
		"verdict_server_pass",
		verdict({ kind = "server", name = "s", result = "pass", pass = 3, fail = 0 }) == "PASS"
	)
	local detail = classify and select(2, classify(ui("fail"), nil, nil, 70000)) or ""
	check("verdict_cut_line_reported", string.find(detail, "70000", 1, true) ~= nil, detail)
	-- A FAIL whose line shows no failing check names its reason (docs/BUGS.md owed-fail-with-zero-failing-checks)
	local function both(row, full, summary)
		if not classify then
			return "none", ""
		end
		return classify(row, full, summary, nil)
	end
	local v, d = both(ui("fail"), { pass = true, checks = { { name = "a", pass = true } } }, nil)
	check(
		"verdict_fail_relay_reason",
		v == "FAIL" and string.find(d, "relay said fail", 1, true) ~= nil,
		tostring(v) .. tostring(d)
	)
	v, d = both(ui("pass"), { pass = false, checks = { { name = "a", pass = true } } }, nil)
	check(
		"verdict_fail_flag_reason",
		v == "FAIL" and string.find(d, "pass=false", 1, true) ~= nil,
		tostring(v) .. tostring(d)
	)
	v, d = both(ui("fail"), nil, { pass = true, checks = 30, fail = 0 })
	check(
		"verdict_fail_summary_relay_reason",
		v == "FAIL" and string.find(d, "relay said fail", 1, true) ~= nil,
		tostring(v) .. tostring(d)
	)
	v, d = both(ui("fail"), failing, nil)
	check(
		"verdict_fail_with_failures_no_reason",
		v == "FAIL" and d == " checks 1/1\n    FAIL b=1 (limit 2)",
		tostring(v) .. tostring(d)
	)
end

print("[STUDIO_OWED] harness summary line (L31)")
-- Every [UITEST] {json} the server-driven paths print is followed by a short "[UITEST] RESULT" line that no Output
-- limit can cut, so the reader has a verdict even when the full line is unreadable.
do
	local harnessCode = code(fs.readFile("src/client/UiTest/UiTestHarness.client.luau"))
	local _, results = string.gsub(harnessCode, "print%(resultLine%(", "")
	check("harness_prints_result_lines", results >= 2, results)
	-- run it: a failing check must not throw (an error here would skip the result attribute and the relay)
	local raw = fs.readFile("src/client/UiTest/UiTestHarness.client.luau")
	local fnBody = string.match(raw, "\nlocal function resultLine%(res, json%)\n.-\nend\n")
	local cap = string.match(raw, "\n(local RESULT_FAILS = %d+)\n")
	local resultLine
	if fnBody and cap then
		local okLoad, chunk = pcall(luau.load, cap .. fnBody .. "\nreturn resultLine", { debugName = "resultLine" })
		resultLine = okLoad and chunk() or nil
	end
	local res = {
		scenario = "click:x",
		pass = false,
		checks = { { name = "a ok", pass = true }, { name = "b, bad", pass = false }, { name = "c", pass = false } },
	}
	local okRun, line = pcall(resultLine or error, res, "{}")
	check(
		"harness_result_line_runs_on_failures",
		okRun and line == "[UITEST] RESULT click:x pass=false checks=3 fail=2 chars=2 fails=b__bad,c",
		tostring(line)
	)
	check(
		"harness_result_line_format",
		string.find(harnessCode, '"%[UITEST%] RESULT %%s pass=%%s checks=%%d fail=%%d chars=%%d fails=%%s"', 1) ~= nil
	)
end

print("[STUDIO_OWED] harness load error (L42)")
-- UiScenarios that fails to load (it does not compile, its require or Init throws) must not latch the harness: every
-- trigger answers with a failed result carrying the error and fires the done relay, so an owed row reads FAIL with a
-- reason instead of TIMEOUT. The harness source runs here against a stub datamodel whose UiScenarios require throws.
do
	local serde = require("@lune/serde")
	local LOAD_ERR = "UiScenarios:9173: Out of local registers"
	local printed, fired, attrs, requires = {}, {}, {}, 0
	local listeners = {}
	local function signal(name)
		return {
			Connect = function(_, fn)
				listeners[name] = listeners[name] or {}
				table.insert(listeners[name], fn)
			end,
		}
	end
	local function spawn(fn, ...) -- runs to the first yield; a thread that waits is left parked (a latch shows as no answer)
		local co = coroutine.create(fn)
		local ok, err = coroutine.resume(co, ...)
		if not ok then
			table.insert(printed, "THREAD ERROR " .. tostring(err))
		end
	end
	local relay = {
		IsA = function(_, class)
			return class == "RemoteEvent"
		end,
		FireServer = function(_, ...)
			table.insert(fired, { ... })
		end,
	}
	local replicated = {
		GetAttribute = function(_, name)
			return attrs[name]
		end,
		SetAttribute = function(_, name, value)
			attrs[name] = value
			for _, fn in listeners[name] or {} do
				spawn(fn)
			end
		end,
		GetAttributeChangedSignal = function(_, name)
			return signal(name)
		end,
		FindFirstChild = function(_, name)
			return name == REMOTE and relay or nil
		end,
	}
	local playerAttrs = {}
	local services = {
		HttpService = {
			JSONEncode = function(_, v)
				return serde.encode("json", v)
			end,
		},
		Players = {
			LocalPlayer = {
				SetAttribute = function(_, name, value)
					playerAttrs[name] = value
				end,
			},
		},
		ReplicatedStorage = replicated,
	}
	local env = {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		script = {
			Parent = {
				WaitForChild = function(_, name)
					return name
				end,
			},
		},
		require = function(name)
			if name == "UiRunVisual" then
				return { CAPTURE_ATTR = "UiRunVisualCapture", Capture = function() end }
			end
			requires += 1
			error(LOAD_ERR, 0)
		end,
		print = function(...)
			table.insert(printed, table.concat({ ... }, " "))
		end,
		warn = function(...)
			table.insert(printed, "WARN " .. table.concat({ ... }, " "))
		end,
		task = { spawn = spawn, wait = coroutine.yield },
	}
	attrs.SaveIsolated = true
	local source = fs.readFile("src/client/UiTest/UiTestHarness.client.luau")
	local okLoad, chunk = pcall(luau.load, source, { debugName = "UiTestHarness", environment = env })
	check("harness_load_error_source_loads", okLoad, chunk)
	if okLoad then
		spawn(chunk)
	end
	local function printedWith(text)
		for _, line in printed do
			if string.find(line, text, 1, true) then
				return true
			end
		end
		return false
	end
	local function decoded(json)
		local ok, v = pcall(serde.decode, "json", json or "")
		return ok and v or nil
	end

	replicated:SetAttribute("UiTestScenario", "ui_probe")
	check(
		"harness_load_error_printed",
		printedWith("[UITEST] HARNESS LOAD ERROR " .. LOAD_ERR),
		table.concat(printed, " | ")
	)
	local scenarioRes = decoded(playerAttrs.UiTestScenarioResult)
	check(
		"harness_load_error_scenario_fails_with_reason",
		scenarioRes ~= nil
			and scenarioRes.pass == false
			and string.find(serde.encode("json", scenarioRes), LOAD_ERR, 1, true) ~= nil,
		tostring(playerAttrs.UiTestScenarioResult)
	)
	check(
		"harness_load_error_scenario_relayed",
		fired[1] ~= nil and fired[1][1] == "ui_probe" and fired[1][2] == false,
		#fired
	)
	check("harness_load_error_scenario_result_line", printedWith("[UITEST] RESULT ui_probe pass=false"))

	replicated:SetAttribute("UiTestClick", "click_probe")
	local clickRes = decoded(playerAttrs.UiTestClickResult)
	check(
		"harness_load_error_click_fails_with_reason",
		clickRes ~= nil
			and clickRes.pass == false
			and string.find(serde.encode("json", clickRes), LOAD_ERR, 1, true) ~= nil,
		tostring(playerAttrs.UiTestClickResult)
	)
	local last = fired[#fired]
	check(
		"harness_load_error_click_relayed",
		last ~= nil and last[1] == "click_probe" and last[2] == false and last[3] == "click",
		#fired
	)

	replicated:SetAttribute("UiTestRun", true)
	check("harness_load_error_run_ends", printedWith("[UITEST] END pass=0 fail=1"), table.concat(printed, " | "))
	local runRes = decoded(playerAttrs.UiTestResult)
	check("harness_load_error_run_result", runRes ~= nil and runRes.fail == 1, tostring(playerAttrs.UiTestResult))
	check("harness_load_error_retried", requires >= 3, requires) -- a failed load does not latch: each trigger retries
	check("harness_load_error_no_thread_error", not printedWith("THREAD ERROR"), table.concat(printed, " | "))
end

print(("[STUDIO_OWED] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
