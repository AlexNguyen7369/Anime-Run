--!nonstrict
-- BRIEF: design doc 4.55 Event characters drop during their weather, docs/WEATHER_EVENTS_SPEC.md "Event drops" (owner
-- 2026-12-16). Server/EventDropService rolls once per won NPC track for the event-only character of the running
-- weather, 1 in WeatherConfig.EVENT_DROP_CHANCE (400, proposed), never scaled by Luck, and grants it through
-- GachaService.Grant (first copy discovers, later ones add Copies; a full bag keeps it). The roll uses an injected random
-- source here (EventDropService.SetRandom), so every check is deterministic. The Index text is WeatherConfig.DropText.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.event_drops   (FRAMES=1)
local RunService = game:GetService("RunService")
local H = require(script.Parent.AcceptanceSupport)
local Shared = game:GetService("ReplicatedStorage").Shared
local Server = script.Parent.Parent
local Tests = {}
local UID = 990155000

local EVENT_CHARS = { rain = "ds_water", night = "jk_night", gold = "sea_gold" }

function Tests.event_drops()
	local r, flag = H.report("event_drops")
	local cleanup, runs = {}, {}
	local drops = H.module(Server, "EventDropService")
	local weather = require(Server.WeatherService)
	local ok, err = xpcall(function()
		local WeatherConfig = require(Shared.WeatherConfig)
		local catalog = require(Shared.CharacterCatalog)
		flag(
			"event_drop_api",
			drops ~= nil
				and type(drops.OnTrackWon) == "function"
				and type(drops.SetRandom) == "function"
				and type(WeatherConfig.DropText) == "function"
		)
		-- DD 4.55: 1 in 400 (proposed, WeatherConfig.EVENT_DROP_CHANCE)
		flag("drop_chance_literal_400", WeatherConfig.EVENT_DROP_CHANCE == 400, WeatherConfig.EVENT_DROP_CHANCE, 400)
		if not drops then
			return
		end
		-- owner ruling 2026-12-24: drops happen in World 1 only (the event characters are World 1's cast). The checks
		-- below judge World 1 in both suites through the seam EventDropService.WorldId; World 2's are at the end.
		flag("event_drop_world_seam", drops.WorldId == nil, tostring(drops.WorldId), "nil")
		drops.WorldId = 1

		-- the three event-only characters, their weathers, and never in a roll list (DD 3 as amended by 4.55)
		for event, id in EVENT_CHARS do
			local spec = catalog.Get(id)
			flag("event_char_" .. id .. "_event", spec ~= nil and spec.Event == event, spec and spec.Event, event)
			for world = 1, 2 do
				local inRolls = false
				for _, s in catalog.Rollable(world) do
					inRolls = inRolls or s.Id == id
				end
				flag("event_char_never_rollable_" .. id .. "_w" .. world, not inRolls)
			end
		end
		local gachaConfig = require(Shared.GachaConfig)
		local rolled = 0
		local seeded = Random.new(4554)
		for _ = 1, 3000 do
			local id = gachaConfig.Roll(seeded, 1e6) -- a huge luck reaches the rarest entries
			local spec = catalog.Get(id)
			rolled += (spec and spec.Event) and 1 or 0
		end
		flag("event_chars_never_rolled_at_huge_luck", rolled == 0, rolled, 0)

		-- Index text (proposed): "Drops in <weather> weather", title case
		flag(
			"drop_text_rain",
			WeatherConfig.DropText("rain") == "Drops in Rain weather",
			WeatherConfig.DropText("rain")
		)
		flag(
			"drop_text_night",
			WeatherConfig.DropText("night") == "Drops in Night Race weather",
			WeatherConfig.DropText("night")
		)
		flag(
			"drop_text_gold",
			WeatherConfig.DropText("gold") == "Drops in Gold Rush weather",
			WeatherConfig.DropText("gold")
		)
		flag("drop_text_unknown_nil", WeatherConfig.DropText("nope") == nil)

		local gacha = require(Server.GachaService)
		local module = Server.PlayerData:Clone()
		module.Name, module.Parent = "ServerTestDropData", Server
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
		local function copies(p, id)
			local entry = p:FindFirstChild("GachaData") and p.GachaData:FindFirstChild(id)
			return entry and (entry:GetAttribute("Copies") or 0) or nil
		end
		-- the injected source: records every n it is asked for, answers `hit` (1 = a drop) or n (a miss)
		local asked = {}
		local hit = true
		drops.SetRandom(function(n)
			table.insert(asked, n)
			return hit and 1 or n
		end)
		local at = workspace:GetServerTimeNow()

		-- only during the matching weather
		for event, id in EVENT_CHARS do
			weather.SetEvent(event, at)
			local p = newPlayer()
			local got = drops.OnTrackWon(p, 1)
			flag("drop_in_" .. event .. "_gives_" .. id, got == id and gacha.Owns(p, id), got, id)
			for other, otherId in EVENT_CHARS do
				if other ~= event then
					flag("drop_in_" .. event .. "_not_" .. otherId, not gacha.Owns(p, otherId))
				end
			end
		end
		for _, event in { "clear", "aurora", "" } do
			weather.SetEvent(event, at)
			local p = newPlayer()
			local got = drops.OnTrackWon(p, 1)
			local any = false
			for _, id in EVENT_CHARS do
				any = any or gacha.Owns(p, id)
			end
			flag("no_drop_in_" .. (event == "" and "no_weather" or event), got == nil and not any, got)
		end

		-- a miss gives nothing
		weather.SetEvent("rain", at)
		hit = false
		local missed = newPlayer()
		flag("miss_gives_nothing", drops.OnTrackWon(missed, 1) == nil and not gacha.Owns(missed, "ds_water"))
		hit = true

		-- the chance asked of the random source is 1 in 400, whatever the luck (Rain is Luck x2; potions, passes too)
		table.clear(asked)
		weather.SetEvent("rain", at)
		local lucky = newPlayer()
		lucky:SetAttribute("AdminLuck", 1000)
		drops.OnTrackWon(lucky, 3)
		flag("random_asked_once", #asked == 1, #asked, 1)
		flag("chance_not_scaled_by_luck", asked[1] == WeatherConfig.EVENT_DROP_CHANCE, asked[1], 400)
		flag("player_luck_above_1_in_test", gacha.Luck(lucky) > 1, gacha.Luck(lucky), 1)

		-- first copy discovers, a later one adds Copies (DD 4.53)
		local owner = newPlayer()
		local before = gacha.UniqueCount(owner)
		drops.OnTrackWon(owner, 1)
		flag("first_drop_discovers", copies(owner, "ds_water") == 0, copies(owner, "ds_water"), 0)
		flag("first_drop_index_count", gacha.UniqueCount(owner) == before + 1, gacha.UniqueCount(owner), before + 1)
		drops.OnTrackWon(owner, 2)
		flag("owned_drop_adds_copy", copies(owner, "ds_water") == 1, copies(owner, "ds_water"), 1)
		local rolls = owner:GetAttribute("Rolls") or 0
		flag("drop_moves_no_rolls", rolls == 0, rolls, 0)

		-- full bag: kept (a grant that is not a roll ignores the cap), never auto sold
		local full = newPlayer()
		-- this place's cast: only it takes bag space (BAG_AND_AUTOSELL_SPEC "Space", owner 2026-12-21)
		gacha.Grant(full, catalog.All()[1].Id)
		full.GachaData:GetChildren()[1]:SetAttribute("Copies", 1000)
		full:SetAttribute("AutoSell", true)
		full:SetAttribute("AutoSellChance", 1e18)
		flag("bag_is_full", gacha.BagFull(full))
		drops.OnTrackWon(full, 1)
		flag("full_bag_still_gets_drop", gacha.Owns(full, "ds_water"))

		-- lead ruling 2026-12-16: a drop never says "rolled" and never shows the catalog odds; it reads
		-- "<Name> dropped in <weather> weather!" with "1 in 400" (WEATHER_EVENTS_SPEC "Event drops", text proposed)
		flag("drop_line_api", type(WeatherConfig.DropLine) == "function" and type(WeatherConfig.DropOdds) == "function")
		if type(WeatherConfig.DropLine) == "function" and type(WeatherConfig.DropOdds) == "function" then
			local giyo = catalog.Get("ds_water").Name
			local line = WeatherConfig.DropLine("rain", giyo)
			flag("drop_line_rain", line == giyo .. " dropped in Rain weather!", line)
			flag(
				"drop_line_gold",
				WeatherConfig.DropLine("gold", "X") == "X dropped in Gold Rush weather!",
				WeatherConfig.DropLine("gold", "X")
			)
			flag("drop_line_no_rolled", line ~= nil and not string.find(string.lower(line), "roll", 1, true), line)
			flag("drop_odds_1_in_400", WeatherConfig.DropOdds() == "1 in 400", WeatherConfig.DropOdds(), "1 in 400")
			flag("drop_line_unknown_nil", WeatherConfig.DropLine("nope", "X") == nil)
		end

		-- the popup and the chat line are told it was a drop, and in which weather
		local shown, announced = {}, {}
		local realShow, realAnnounce = gacha.ShowDrop, gacha.Announce
		gacha.Announce = function(p, id, total, drop)
			table.insert(announced, { Id = id, Drop = drop })
			return realAnnounce(p, id, total, drop)
		end
		gacha.ShowDrop = function(p, id, isNew, drop)
			table.insert(shown, { Id = id, IsNew = isNew, Drop = drop })
			return realShow(p, id, isNew, drop)
		end
		local okShow, showErr = pcall(function()
			weather.SetEvent("night", at)
			drops.OnTrackWon(newPlayer(), 1)
		end)
		gacha.ShowDrop, gacha.Announce = realShow, realAnnounce
		flag("show_drop_no_error", okShow, okShow and 1 or tostring(showErr))
		flag(
			"popup_told_drop_weather",
			#shown == 1 and shown[1].Id == "jk_night" and shown[1].Drop == "night",
			shown[1] and tostring(shown[1].Drop),
			"night"
		)
		flag(
			"chat_told_drop_weather",
			#announced == 1 and announced[1].Drop == "night",
			announced[1] and tostring(announced[1].Drop),
			"night"
		)

		-- audit advisory D: a drop pays no Money with auto sell on, leaves the Team and the Discoveries quest alone
		weather.SetEvent("rain", at)
		local money = require(Server.MoneyService)
		local quest = require(Server.QuestService)
		local seller = newPlayer()
		gacha.Grant(seller, catalog.All()[1].Id) -- this place's cast, as `full` above
		seller.GachaData:GetChildren()[1]:SetAttribute("Copies", 1000)
		seller:SetAttribute("AutoSell", true)
		seller:SetAttribute("AutoSellChance", 1e18)
		local teamBefore = seller:GetAttribute("Team")
		local moneyBefore = money.Balance(seller)
		local discoveries = 0
		local realProgress = quest.Progress
		quest.Progress = function(p, metric, amount)
			if metric == "Discoveries" then
				discoveries += 1
			end
			return realProgress(p, metric, amount)
		end
		local okSeller, sellerErr = pcall(drops.OnTrackWon, seller, 1)
		quest.Progress = realProgress
		flag("seller_drop_no_error", okSeller, okSeller and 1 or tostring(sellerErr))
		flag("seller_got_drop", gacha.Owns(seller, "ds_water"))
		flag("auto_sell_drop_pays_no_money", money.Balance(seller) == moneyBefore, money.Balance(seller), moneyBefore)
		flag(
			"drop_leaves_team",
			seller:GetAttribute("Team") == teamBefore,
			tostring(seller:GetAttribute("Team")),
			tostring(teamBefore)
		)
		flag("drop_no_discoveries_quest", discoveries == 0, discoveries, 0)

		-- only on a WON NPC track: RaceService calls the drop on a win, never on a loss
		local RaceService = require(Server.RaceService)
		local factory = require(Shared.RunnerFactory)
		local NpcRacer, npcConfig = require(Shared.NpcRacer), require(Shared.NpcConfig)
		local points = {}
		for i = 0, 4 do
			table.insert(points, Vector3.new(0, 2300, -i * 20))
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
		local function race(p, npcSpeed)
			local runner = factory.build(catalog.All()[1].Id)
			runner.Name, runner.Parent = "ServerTestDropRunner", p
			local run
			run = RaceService.NewRun(runner, route, p, {
				Npc = true,
				StartTrack = 1,
				NpcSpeeds = { [1] = npcSpeed },
				OnRaceEvent = function(event)
					if event.Type == "Result" and run then
						run.Connection:Disconnect()
						if run.RailConnection then
							run.RailConnection:Disconnect()
						end
					end
				end,
			})
			table.insert(runs, run)
			run.Driver.Index = route.Tracks[1].FinishIndex
			RunService.PreSimulation:Wait()
			RunService.PostSimulation:Wait()
			local result = run.Results[1]
			run:Destroy()
			return result and result.Result
		end
		weather.SetEvent("rain", at)
		local winner = newPlayer()
		local outcome = race(winner, 0.001)
		flag("race_win", outcome == "Win", outcome, "Win")
		flag("won_track_drops", gacha.Owns(winner, "ds_water"))
		local loser = newPlayer()
		outcome = race(loser, require(Shared.RaceConfig).MAX_CRUISE - 1)
		flag("race_loss", outcome == "Lose", outcome, "Lose")
		flag("lost_track_no_drop", not gacha.Owns(loser, "ds_water"))
		-- audit advisory D: a finish while Travelling (Server/WorldTravel's freeze) is no win, so no drop
		local traveller = newPlayer()
		traveller:SetAttribute("Travelling", true)
		outcome = race(traveller, 0.001)
		traveller:SetAttribute("Travelling", nil)
		flag("travelling_finish_not_a_win", outcome == "Lose", outcome, "Lose")
		flag("travelling_finish_no_drop", not gacha.Owns(traveller, "ds_water"))

		-- owner ruling 2026-12-24: World 2 rolls no event drop, in any weather, and asks the random source nothing
		drops.WorldId = 2
		hit = true
		table.clear(asked)
		for event, id in EVENT_CHARS do
			weather.SetEvent(event, at)
			local p = newPlayer()
			local got = drops.OnTrackWon(p, 1)
			flag("world2_no_drop_in_" .. event, got == nil and not gacha.Owns(p, id), got, "nil")
		end
		flag("world2_random_never_asked", #asked == 0, #asked, 0)
		weather.SetEvent("rain", at)
		local w2winner = newPlayer()
		outcome = race(w2winner, 0.001)
		flag("world2_race_win", outcome == "Win", outcome, "Win")
		flag("world2_won_track_no_drop", not gacha.Owns(w2winner, "ds_water"))
		-- without the seam the place's own world decides: this suite's World 1 drops, World 2 does not
		drops.WorldId = nil
		local WorldConfig = require(Shared.WorldConfig)
		local placeGot = drops.OnTrackWon(newPlayer(), 1)
		flag(
			"place_world_decides",
			(placeGot ~= nil) == (WorldConfig.Id == 1),
			tostring(placeGot),
			WorldConfig.Id == 1 and "ds_water" or "nil"
		)
	end, debug.traceback)
	flag("event_drops_completed", ok, ok and 1 or tostring(err))
	if drops and type(drops.SetRandom) == "function" then
		drops.SetRandom(nil)
	end
	if drops then
		drops.WorldId = nil
	end
	pcall(weather.SetEvent, "", workspace:GetServerTimeNow())
	for _, run in runs do
		pcall(run.Destroy, run)
	end
	for _, instance in cleanup do
		instance:Destroy()
	end
	return r
end

return Tests
