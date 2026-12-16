--!nonstrict
-- BRIEF: design doc 4.54 Ghost races, docs/GHOST_RACE_SPEC.md (owner 2026-12-16). The parts that run without a client:
-- the ghost's pace maths and show rules (Shared/GhostRace), the NEW BEST rule, and the server's race events the ghost
-- reads (Start.BestTime, Result.NewBest), which a duel run and a boss event run never send. The drawn ghost, the toast
-- and the GHOST toggle are the Studio UI scenario ui_ghost_race (Client/UiTest/UiGhostRace).
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.ghost_race   (FRAMES=1)
local RunService = game:GetService("RunService")
local H = require(script.Parent.AcceptanceSupport)
local Shared = game:GetService("ReplicatedStorage").Shared
local Server = script.Parent.Parent
local Tests = {}
local UID = 990154000

local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
end

function Tests.ghost_race()
	local r, flag = H.report("ghost_race")
	local cleanup, runs = {}, {}
	local ok, err = xpcall(function()
		local GhostRace = H.module(Shared, "GhostRace")
		flag(
			"ghost_race_api",
			GhostRace ~= nil
				and type(GhostRace.ShouldShow) == "function"
				and type(GhostRace.Profile) == "function"
				and type(GhostRace.Fraction) == "function"
				and type(GhostRace.IsNewBest) == "function"
		)
		if not GhostRace then
			return
		end
		local NpcRacer, TrackBuilder = require(Shared.NpcRacer), require(Shared.TrackBuilder)

		-- Look: 0.6 transparency (proposed, spec 4); toast text NEW BEST (proposed, spec 6); setting attribute (spec 7)
		flag("ghost_transparency_literal", GhostRace.TRANSPARENCY == 0.6, GhostRace.TRANSPARENCY, 0.6)
		flag("ghost_toast_text_literal", GhostRace.TOAST_TEXT == "NEW BEST", GhostRace.TOAST_TEXT, "NEW BEST")
		flag("ghost_setting_attribute", GhostRace.SETTING == "GhostRace", GhostRace.SETTING, "GhostRace")

		-- Pace (spec 3): even along the lane, at the finish exactly BestTime after the start
		local path = {
			Waypoints = { Vector3.new(0, 0, 0), Vector3.new(0, 0, -30), Vector3.new(0, 0, -100) },
			Curvature = { 0, 0.5, 0 }, -- a corner the NPC would slow for; the ghost's pace ignores it
			Length = 100,
		}
		local best = 20
		local profile = GhostRace.Profile(path, best)
		flag("pace_total_time_is_best", near(profile.TotalTime, best), profile.TotalTime, best)
		flag("pace_first_waypoint_at_0", near(profile.Times[1], 0), profile.Times[1], 0)
		flag("pace_even_middle_waypoint", near(profile.Times[2], best * 0.3), profile.Times[2], best * 0.3)
		flag("pace_last_waypoint_at_best", near(profile.Times[3], best), profile.Times[3], best)
		local half = NpcRacer.PoseAt(path, profile, best / 2).Position
		flag("pace_half_time_half_way", near(half.Z, -50, 1e-3), half.Z, -50)
		local over = NpcRacer.PoseAt(path, profile, best * 3).Position
		flag("pace_stops_at_finish", near(over.Z, -100, 1e-3), over.Z, -100)
		local before = NpcRacer.PoseAt(path, profile, -5).Position
		flag("pace_waits_at_start", near(before.Z, 0, 1e-3), before.Z, 0)
		flag("fraction_half", near(GhostRace.Fraction(10, 20), 0.5), GhostRace.Fraction(10, 20), 0.5)
		flag("fraction_clamped_low", GhostRace.Fraction(-1, 20) == 0, GhostRace.Fraction(-1, 20), 0)
		flag("fraction_clamped_high", GhostRace.Fraction(99, 20) == 1, GhostRace.Fraction(99, 20), 1)
		flag("fraction_no_best_is_0", GhostRace.Fraction(5, nil) == 0, GhostRace.Fraction(5, nil), 0)

		-- Rail (spec 3): the player's own right-hand lane, not the NPC's left one
		local entry = NpcRacer.ChainEntries()[1]
		local mine = NpcRacer.LanePath(entry, TrackBuilder.LANE_OFFSET)
		local npcLane = NpcRacer.LanePath(entry)
		local right = TrackBuilder.RacePath(entry.Layout, TrackBuilder.LANE_OFFSET)
		local d1 = (mine.Waypoints[1] - entry.Origin:PointToWorldSpace(right.Waypoints[1])).Magnitude
		flag("ghost_lane_is_player_lane", d1 < 1e-3, d1, 0)
		local apart = (mine.Waypoints[1] - npcLane.Waypoints[1]).Magnitude
		flag(
			"ghost_lane_not_npc_lane",
			near(apart, 2 * TrackBuilder.LANE_OFFSET, 0.5),
			apart,
			2 * TrackBuilder.LANE_OFFSET
		)

		-- Show rules (spec 2, 5)
		local start = { Type = "Start", Track = 1, ServerStart = 0, BestTime = 12.5 }
		local function show(event, state)
			return GhostRace.ShouldShow(event, state or {}) == true
		end
		flag("show_with_best_time", show(start))
		flag("no_ghost_without_best", not show({ Type = "Start", Track = 1, ServerStart = 0 }))
		flag("no_ghost_zero_best", not show({ Type = "Start", Track = 1, ServerStart = 0, BestTime = 0 }))
		flag("no_ghost_nan_best", not show({ Type = "Start", Track = 1, ServerStart = 0, BestTime = 0 / 0 }))
		flag("no_ghost_inf_best", not show({ Type = "Start", Track = 1, ServerStart = 0, BestTime = math.huge }))
		flag("no_ghost_string_best", not show({ Type = "Start", Track = 1, ServerStart = 0, BestTime = "12" }))
		flag("no_ghost_on_result", not show({ Type = "Result", Track = 1, BestTime = 12 }))
		flag("no_ghost_setting_off", not show(start, { Setting = false }))
		flag("ghost_setting_unset_is_on", show(start, { Setting = nil }))
		flag("no_ghost_in_duel", not show(start, { DuelActive = true }))
		flag("no_ghost_in_boss_event", not show(start, { BossEvent = true }))
		flag("no_ghost_in_relay", not show(start, { Relay = true }))

		-- NEW BEST (spec 6): a win the server marked NewBest, beating a best that existed at the Start
		local win = { Type = "Result", Result = "Win", PlayerTime = 10, BestTime = 10, NewBest = true }
		flag("new_best_toast_on_beaten_best", GhostRace.IsNewBest(win, 12) == true)
		flag("no_toast_first_win", GhostRace.IsNewBest(win, nil) ~= true)
		flag(
			"no_toast_not_new_best",
			GhostRace.IsNewBest(
				{ Type = "Result", Result = "Win", PlayerTime = 13, BestTime = 12, NewBest = false },
				12
			) ~= true
		)
		flag(
			"no_toast_on_loss",
			GhostRace.IsNewBest(
				{ Type = "Result", Result = "Lose", PlayerTime = 9, BestTime = 12, NewBest = false },
				12
			) ~= true
		)

		-- The server's events (spec 2): Start carries the saved best, Result carries NewBest; duels and bosses send no Start
		local RaceService, gacha = require(Server.RaceService), require(Server.GachaService)
		local factory, catalog = require(Shared.RunnerFactory), require(Shared.CharacterCatalog)
		local npcConfig = require(Shared.NpcConfig)
		local times = require(Server.RaceTimeService)
		local module = Server.PlayerData:Clone()
		module.Name, module.Parent = "ServerTestGhostData", Server
		table.insert(cleanup, module)
		local data = require(module)
		data.SetStore(H.store())
		local nextId = UID
		local function newPlayer()
			nextId += 1
			local p = H.player(cleanup, nextId)
			data.Setup(p)
			gacha.Setup(p)
			return p
		end
		local points = {}
		for i = 0, 4 do
			table.insert(points, Vector3.new(0, 2200, -i * 20))
		end
		local lane =
			{ Waypoints = { points[1], points[1] + Vector3.new(0, 0, -0.01) }, Curvature = { 0, 0 }, Length = 0.01 }
		local route = {
			Path = { WorldWaypoints = points, Curvature = table.create(5, 0), Width = 40, Closed = false },
			Pads = {},
			Tracks = {
				{
					Number = 1,
					StartIndex = 1,
					FinishIndex = 3,
					Npc = { Config = npcConfig.For(1), Path = lane, Profile = NpcRacer.Profile(lane, 1) },
				},
				{
					Number = 2,
					StartIndex = 3,
					FinishIndex = 5,
					Npc = { Config = npcConfig.For(2), Path = lane, Profile = NpcRacer.Profile(lane, 1) },
				},
			},
		}
		local function startRun(p, options, onRoute)
			local runner = factory.build(catalog.All()[1].Id)
			runner.Name, runner.Parent = "ServerTestGhostRunner", p
			local events = {}
			local run
			options.OnRaceEvent = function(event)
				table.insert(events, event)
				if event.Type == "Result" and run then -- no second frame: the next track must not start
					run.Connection:Disconnect()
					if run.RailConnection then
						run.RailConnection:Disconnect()
					end
				end
			end
			run = RaceService.NewRun(runner, onRoute or route, p, options)
			table.insert(runs, run)
			return run, events
		end
		local function ofType(events, kind)
			local list = {}
			for _, e in events do
				if e.Type == kind then
					table.insert(list, e)
				end
			end
			return list
		end

		-- never won: Start has no best, so no ghost
		local fresh = newPlayer()
		local run, events = startRun(fresh, { Npc = true, StartTrack = 1, NpcSpeeds = { [1] = 0.001 } })
		local starts = ofType(events, "Start")
		flag("server_start_sent", #starts >= 1, #starts, 1)
		flag("server_no_best_no_ghost", starts[1] and starts[1].BestTime == nil and not show(starts[1]))
		run:Destroy()

		-- a saved best of 1000 s: the Start carries it, a win beats it, Result says NewBest
		local won = newPlayer()
		times.Apply(won, { RaceBestTimes = { ["1"] = 1000 } })
		run, events = startRun(won, { Npc = true, StartTrack = 1, NpcSpeeds = { [1] = 0.001 } })
		starts = ofType(events, "Start")
		flag(
			"server_start_carries_best",
			starts[1] and starts[1].BestTime == 1000,
			starts[1] and starts[1].BestTime,
			1000
		)
		flag("server_best_shows_ghost", starts[1] ~= nil and show(starts[1]))
		run.Driver.Index = route.Tracks[1].FinishIndex
		RunService.PreSimulation:Wait()
		RunService.PostSimulation:Wait()
		local results = ofType(events, "Result")
		local res = results[1]
		flag("server_result_win", res and res.Result == "Win", res and res.Result, "Win")
		flag("server_result_new_best", res and res.NewBest == true and res.BestTime < 1000, res and res.BestTime, 1000)
		flag(
			"new_best_toast_from_server_result",
			res ~= nil and GhostRace.IsNewBest(res, starts[1] and starts[1].BestTime)
		)
		flag("server_best_saved", (times.Best(won, 1) or math.huge) < 1000, times.Best(won, 1), 1000)
		run:Destroy()

		-- a duel run (docs/DUEL_SPEC.md) races no NPC: no Start, so no ghost
		local duelist = newPlayer()
		times.Apply(duelist, { RaceBestTimes = { ["1"] = 1000 } })
		run, events = startRun(duelist, { Duel = { Track = 1, OnFinish = function() end } })
		RunService.PreSimulation:Wait()
		RunService.PostSimulation:Wait()
		flag("duel_sends_no_start", #ofType(events, "Start") == 0, #ofType(events, "Start"), 0)
		run:Destroy()

		-- a boss event run (design doc 4.37) races no NPC: no Start, so no ghost
		local Arena = require(Shared.BossArenaConfig)
		local boss = newPlayer()
		times.Apply(boss, { RaceBestTimes = { ["1"] = 1000 } })
		local okBoss, bossErr = pcall(function()
			run, events = startRun(
				boss,
				{ Boss = true, Team = { catalog.All()[1].Id } },
				{ Path = Arena.LaneRoute(1), Pads = {}, Tracks = {} }
			)
			RunService.PreSimulation:Wait()
			RunService.PostSimulation:Wait()
			flag("boss_sends_no_start", #ofType(events, "Start") == 0, #ofType(events, "Start"), 0)
			run:Destroy()
		end)
		flag("boss_run_no_error", okBoss, okBoss and 1 or tostring(bossErr))
	end, debug.traceback)
	flag("ghost_race_completed", ok, ok and 1 or tostring(err))
	for _, run in runs do
		pcall(run.Destroy, run)
	end
	for _, instance in cleanup do
		instance:Destroy()
	end
	return r
end

return Tests
