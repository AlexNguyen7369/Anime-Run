--!nonstrict
-- Offline test of two client launchers whose modules are tested elsewhere (TrackFx: Server/ServerTest/TrackFxTests;
-- IndexAnimeStyle: the UiTest contracts), checking the one rule each launcher adds:
--   TrackFxRun: TrackFx.Start runs only after game.Loaded when the game is not loaded yet (WorldConfig reads WorldId;
--     docs/BUGS.md w2-worldid-race), and at once when it is. Exactly once either way.
--   IndexAnimeController: IndexAnimeStyle.Apply gets the RacerIndex ScreenGui, and only after the header band's
--     RelicsTab exists (the tabs are built first), once.
-- Each runs with stubbed services and a manual signal for game.Loaded.
-- Run from the repo root: `lune run tools/lune/client_launchers_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end

local function source(name)
	return fs.readFile(ROOT .. "/src/client/" .. name .. ".client.luau")
end

-- TrackFxRun. A coroutine stands in for the script's thread: Loaded:Wait() yields it until the test fires Loaded.
local function trackFx(loaded)
	local started = 0
	local waiting
	local game = {
		IsLoaded = function()
			return loaded
		end,
		Loaded = {
			Wait = function()
				waiting = coroutine.running()
				coroutine.yield()
			end,
		},
	}
	local script = { Parent = {
		WaitForChild = function(_, n)
			assert(n == "TrackFx", n)
			return "TrackFx"
		end,
	} }
	local env = setmetatable({
		game = game,
		script = script,
		require = function(m)
			assert(m == "TrackFx", m)
			return {
				Start = function()
					started += 1
				end,
			}
		end,
	}, { __index = _G })
	local thread = coroutine.create(luau.load(source("TrackFxRun"), { debugName = "TrackFxRun", environment = env }))
	assert(coroutine.resume(thread))
	return function()
		return started
	end, function()
		loaded = true
		if waiting then
			assert(coroutine.resume(waiting))
		end
	end
end

do
	local started, fireLoaded = trackFx(false)
	check("trackfx_not_started_before_loaded", started() == 0, started())
	fireLoaded()
	check("trackfx_started_after_loaded", started() == 1, started())
	local started2 = trackFx(true)
	check("trackfx_started_at_once_when_loaded", started2() == 1, started2())
end

-- IndexAnimeController. WaitForChild records the order of what it waited for; Apply records its argument and the order.
do
	local order = {}
	local function node(name, children)
		return {
			Name = name,
			WaitForChild = function(_, n)
				table.insert(order, "wait:" .. n)
				return children[n]
			end,
		}
	end
	local face = node("Face", { RelicsTab = { Name = "RelicsTab" } })
	local header = node("Header", { Face = face })
	local panelFace = node("Face", { Header = header })
	local panel = node("Panel", { Face = panelFace })
	local gui = node("RacerIndex", { Panel = panel })
	local playerGui = node("PlayerGui", { RacerIndex = gui })
	local localPlayer = node("LocalPlayer", { PlayerGui = playerGui })
	local applied = {}
	local env = setmetatable({
		game = {
			GetService = function(_, n)
				assert(n == "Players", n)
				return { LocalPlayer = localPlayer }
			end,
		},
		script = {
			Parent = {
				WaitForChild = function(_, n)
					assert(n == "IndexAnimeStyle", n)
					return "IndexAnimeStyle"
				end,
			},
		},
		require = function(m)
			assert(m == "IndexAnimeStyle", m)
			return {
				Apply = function(g)
					table.insert(order, "apply")
					table.insert(applied, g)
				end,
			}
		end,
		task = { wait = function() end },
	}, { __index = _G })
	luau.load(source("IndexAnimeController"), { debugName = "IndexAnimeController", environment = env })()
	check("index_applied_once", #applied == 1, #applied)
	check("index_applied_to_racer_index", applied[1] == gui, applied[1] and applied[1].Name)
	local tab, apply = table.find(order, "wait:RelicsTab"), table.find(order, "apply")
	check("index_applied_after_relics_tab", tab ~= nil and apply ~= nil and tab < apply, table.concat(order, ","))
end

print(("[CLIENT_LAUNCHERS] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
