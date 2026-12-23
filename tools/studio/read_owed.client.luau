--!nonstrict
-- Reads a finished run of tools/studio/run_owed.server.luau (docs/STUDIO_OWED.md). Paste into execute_luau (Client)
-- once ReplicatedStorage OwedDone is true. Returns one line per row: PASS / FAIL / TIMEOUT / SKIP / ERROR, the
-- [SERVERTEST] check counts for a server row, and for a UI row the failing checks of its last "[UITEST] {json}" line
-- in this client's Output since the run started. Flags a window that is not the row's Viewport.
-- A UI or click row is PASS only when this client's Output shows its result and that result passed: the full
-- "[UITEST] {json}" line or, when that line cannot be read, the short "[UITEST] RESULT" line the harness prints after
-- it (L31). The relay's pass alone is UNVERIFIED (not a pass); a pass whose line shows a failure is FAIL.
local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MAX_FAILS_SHOWN = 8

local raw = ReplicatedStorage:GetAttribute("OwedResults")
if ReplicatedStorage:GetAttribute("OwedDone") ~= true then
	return "read_owed: the run is not done (OwedDone is not true); partial results: " .. tostring(raw)
end
local ok, results = pcall(HttpService.JSONDecode, HttpService, raw or "")
if not ok or type(results) ~= "table" then
	return "read_owed: no OwedResults"
end
local startedAt = ReplicatedStorage:GetAttribute("OwedStartedAt") or 0

-- The verdict for one row (pure; tools/lune/studio_owed tests it). full = the decoded "[UITEST] {json}" result, summary =
-- { pass, checks, fail, fails } from a "[UITEST] RESULT" line, cut = the length of a "[UITEST] {" line for this scenario
-- that did not decode. Returns the verdict and the text after the row's name.
local function classify(row, full, summary, cut)
	local result = string.upper(tostring(row.result))
	if row.kind ~= "ui" and row.kind ~= "click" then
		local detail = ""
		if row.pass or row.fail then
			detail = (" checks %d/%d"):format(row.pass or 0, row.fail or 0)
		end
		return result, detail
	end
	local fails, detail = {}, nil
	-- flagFalse: the line's own pass flag is false; shownFailing: the line counts a failing check
	local linePasses, flagFalse, shownFailing
	if full then
		for _, check in full.checks or {} do
			if not check.pass then
				table.insert(
					fails,
					("%s=%s (limit %s)"):format(tostring(check.name), tostring(check.value), tostring(check.limit))
				)
			end
		end
		detail = (" checks %d/%d"):format(#(full.checks or {}) - #fails, #fails)
		linePasses = #fails == 0 and full.pass ~= false
		flagFalse = full.pass == false
		shownFailing = #fails > 0
	elseif summary then
		for _, name in summary.fails or {} do
			table.insert(fails, name)
		end
		detail = (" checks %d/%d (from the RESULT line)"):format(
			(summary.checks or 0) - (summary.fail or 0),
			summary.fail or 0
		)
		linePasses = summary.pass == true and (summary.fail or 0) == 0
		flagFalse = summary.pass ~= true
		shownFailing = (summary.fail or 0) > 0
	else
		detail = " (no [UITEST] line in this client's Output)"
		if cut then
			detail = (" (a [UITEST] line of %d chars for it did not decode: cut short?)"):format(cut)
		end
	end
	if result == "PASS" then
		if linePasses == nil then
			result = "UNVERIFIED"
		elseif not linePasses then
			result = "FAIL"
		end
	end
	-- A FAIL whose line shows no failing check says why (docs/BUGS.md owed-fail-with-zero-failing-checks)
	if result == "FAIL" and linePasses ~= nil and not shownFailing and #fails == 0 then
		if row.result == "fail" then
			detail ..= " (relay said fail; its line shows no failure)"
		end
		if flagFalse then
			detail ..= " (line pass=false with no failing check)"
		end
	end
	for i = 1, math.min(#fails, MAX_FAILS_SHOWN) do
		detail ..= "\n    FAIL " .. fails[i]
	end
	if #fails > MAX_FAILS_SHOWN then
		detail ..= ("\n    ... %d more"):format(#fails - MAX_FAILS_SHOWN)
	end
	return result, detail
end

-- Per scenario in this client's Output since the run started: the last full result, the last RESULT line and the
-- length of the last full line that did not decode
local uiLast, uiSummary, uiCut = {}, {}, {}
for _, entry in LogService:GetLogHistory() do
	local message = entry.message
	if (entry.timestamp or 0) + 1 >= startedAt and type(message) == "string" then
		local name, passed, checks, failed, fails =
			string.match(message, "^%[UITEST%] RESULT (%S+) pass=(%a+) checks=(%d+) fail=(%d+) chars=%d+ fails=(.*)$")
		if name then
			local list = {}
			for item in string.gmatch(fails, "[^,]+") do
				table.insert(list, item)
			end
			uiSummary[name] =
				{ pass = passed == "true", checks = tonumber(checks), fail = tonumber(failed), fails = list }
		elseif string.sub(message, 1, 10) == "[UITEST] {" then
			local json = string.match(message, "^%[UITEST%] (%{.*%})$")
			local okJson, res = false, nil
			if json then
				okJson, res = pcall(HttpService.JSONDecode, HttpService, json)
			end
			if okJson and type(res) == "table" and type(res.scenario) == "string" then
				uiLast[res.scenario] = res
			else
				local scenario = string.match(message, '"scenario":"([^"]+)"')
				if scenario then
					uiCut[scenario] = #message
				end
			end
		end
	end
end

local camera = workspace.CurrentCamera
local size = camera and camera.ViewportSize
local window = size and ("%dx%d"):format(math.floor(size.X + 0.5), math.floor(size.Y + 0.5)) or "?"

local lines, counts = {}, {}
for _, row in results do
	local key = (row.kind == "click" and "click:" or "") .. tostring(row.name)
	local result, detail = classify(row, uiLast[key], uiSummary[key], uiCut[key])
	counts[result] = (counts[result] or 0) + 1
	local line = ("%-10s %-6s %s (%ds)"):format(result, tostring(row.kind), tostring(row.name), row.seconds or 0)
		.. detail
	for _, fail in row.fails or {} do -- the runner's own notes: failing server checks, a click's setup or restore
		line ..= "\n    FAIL " .. tostring(fail)
	end
	if row.kind == "ui" or row.kind == "click" then
		if row.viewport ~= window and row.viewport ~= "phone" then
			line ..= (" WINDOW %s, row wants %s"):format(window, tostring(row.viewport))
		end
	end
	table.insert(lines, line)
end
local summary = {}
for _, key in { "PASS", "UNVERIFIED", "FAIL", "TIMEOUT", "SKIP", "ERROR" } do
	if counts[key] then
		table.insert(summary, key .. "=" .. counts[key])
	end
end
table.insert(lines, 1, "[OWED] rows=" .. #results .. " " .. table.concat(summary, " "))
local text = table.concat(lines, "\n")
print(text)
return text
