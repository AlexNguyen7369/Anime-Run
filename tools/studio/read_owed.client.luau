--!nonstrict
-- Reads a finished run of tools/studio/run_owed.server.luau (docs/STUDIO_OWED.md). Paste into execute_luau (Client)
-- once ReplicatedStorage OwedDone is true. Returns one line per row: PASS / FAIL / TIMEOUT / SKIP / ERROR, the
-- [SERVERTEST] check counts for a server row, and for a UI row the failing checks of its last "[UITEST] {json}" line
-- in this client's Output since the run started. Flags a window that is not the row's Viewport.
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

-- the last [UITEST] result per scenario in this client's Output since the run started
local uiLast = {}
for _, entry in LogService:GetLogHistory() do
	local message = entry.message
	if (entry.timestamp or 0) + 1 >= startedAt and type(message) == "string" then
		local json = string.match(message, "^%[UITEST%] (%{.*%})$")
		if json then
			local okJson, res = pcall(HttpService.JSONDecode, HttpService, json)
			if okJson and type(res) == "table" and type(res.scenario) == "string" then
				uiLast[res.scenario] = res
			end
		end
	end
end

local camera = workspace.CurrentCamera
local size = camera and camera.ViewportSize
local window = size and ("%dx%d"):format(math.floor(size.X + 0.5), math.floor(size.Y + 0.5)) or "?"

local lines, counts = {}, {}
for _, row in results do
	local result = string.upper(tostring(row.result))
	counts[result] = (counts[result] or 0) + 1
	local line = ("%-8s %-6s %s (%ds)"):format(result, tostring(row.kind), tostring(row.name), row.seconds or 0)
	if row.kind == "server" and (row.pass or row.fail) then
		line ..= (" checks %d/%d"):format(row.pass or 0, row.fail or 0)
		for _, fail in row.fails or {} do
			line ..= "\n    FAIL " .. tostring(fail)
		end
	end
	if row.kind == "ui" or row.kind == "click" then
		local res = uiLast[(row.kind == "click" and "click:" or "") .. row.name]
		if res then
			local fails = {}
			for _, check in res.checks or {} do
				if not check.pass then
					table.insert(
						fails,
						("%s=%s (limit %s)"):format(tostring(check.name), tostring(check.value), tostring(check.limit))
					)
				end
			end
			line ..= (" checks %d/%d"):format(#(res.checks or {}) - #fails, #fails)
			for i = 1, math.min(#fails, MAX_FAILS_SHOWN) do
				line ..= "\n    FAIL " .. fails[i]
			end
			if #fails > MAX_FAILS_SHOWN then
				line ..= ("\n    ... %d more"):format(#fails - MAX_FAILS_SHOWN)
			end
		else
			line ..= " (no [UITEST] line in this client's Output)"
		end
		if row.viewport ~= window and row.viewport ~= "phone" then
			line ..= (" WINDOW %s, row wants %s"):format(window, tostring(row.viewport))
		end
	end
	table.insert(lines, line)
end
local summary = {}
for _, key in { "PASS", "FAIL", "TIMEOUT", "SKIP", "ERROR" } do
	if counts[key] then
		table.insert(summary, key .. "=" .. counts[key])
	end
end
table.insert(lines, 1, "[OWED] rows=" .. #results .. " " .. table.concat(summary, " "))
local text = table.concat(lines, "\n")
print(text)
return text
