--!nonstrict
-- BRIEF: Phase 2 scenarios (weather, rebirth, daily login, checkpoints).
-- retired: workshop_phase2 and workshop_offline (Dojos removed, design doc 4.43, owner 2026-11-11).
-- Weather: rain luck 2, night NPC speed 1.25/money 2, gold money 3, expiry,
-- actual rolls/payouts and Event-only catalog eligibility. No owner prices assumed.
-- Weather, owner 2026-10-13 (design doc "Weather events", WEATHER_EVENTS_SPEC "Schedule"): a weather every
-- 15 minutes start to start for 3 minutes, five weathers picked with equal chance (clear, rain, night, gold,
-- aurora), clear changes nothing, aurora luck 1.5 / money 1.5, WeatherConfig.Describe.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Server = script.Parent.Parent
local Tests = {}

local function module(parent, name)
	local source = parent:FindFirstChild(name)
	if not source then
		return nil
	end
	local ok, value = pcall(require, source)
	return ok and value or nil
end

local function report(name)
	local r = { scenario = name, pass = true, checks = {}, metrics = {} }
	local function flag(label, ok, value, limit)
		table.insert(
			r.checks,
			{ name = label, pass = ok == true, value = value or (ok and 1 or 0), limit = limit or 1 }
		)
		r.pass = r.pass and ok == true
	end
	return r, flag
end

local function near(a, b, tolerance)
	return type(a) == "number" and a == a and math.abs(a - b) <= (tolerance or 1e-6)
end

-- An event-only character's model (docs/CHARACTER_GACHA_SPEC.md `Model`: a name under ReplicatedStorage.CharacterModels,
-- nil shows the "?" placeholder). Model == Id is this test's own rule (no spec line; kept, never loosened). When set it
-- is the character's own template, found where the product
-- finds it: Shared/RunnerFactory.HasModel (ReplicatedStorage.CharacterModels/<Model or id>, the folder of MeshPart
-- templates Server/CharacterModelService loads). Was ReplicatedStorage.CarModels, scrapped (WORLD_REDESIGN_SPEC 1).
local function variantModelOk(spec)
	if spec.Model == nil then
		return true
	end
	local factory = module(Shared, "RunnerFactory")
	return spec.Model == spec.Id and factory ~= nil and factory.HasModel(spec.Id) == true
end

-- Server/CharacterModelService loads models in the background (its root's Ready attribute turns true when done): a live
-- check of a character with art waits for that, at most `seconds`, so it judges the loaded place, not the load's race.
local function waitModelsReady(seconds)
	local deadline = os.clock() + seconds
	repeat
		local root = ReplicatedStorage:FindFirstChild("CharacterModels")
		if root and root:GetAttribute("Ready") == true then
			return
		end
		task.wait(0.2)
	until os.clock() > deadline
end

local function fake(name, data, gacha)
	local p = Instance.new("Folder")
	p.Name = "ServerTestPhase2" .. name
	p:SetAttribute("UserId", -74001)
	p.Parent = Workspace
	data.Setup(p)
	gacha.Setup(p)
	return p
end

function Tests.weather()
	local r, flag = report("weather")
	local weather = module(Server, "WeatherService")
	local config = module(Shared, "WeatherConfig")
	local data = module(Server, "PlayerData")
	local gacha = module(Server, "GachaService")
	local money = module(Server, "MoneyService")
	local catalog = module(Shared, "CharacterCatalog")
	local gachaConfig = module(Shared, "GachaConfig")
	local api = weather
		and config
		and data
		and gacha
		and money
		and catalog
		and gachaConfig
		and type(weather.Current) == "function"
		and type(weather.SetEvent) == "function"
		and type(weather.Tick) == "function"
		and type(weather.Multipliers) == "function"
	flag("weather_api_exists", api == true)
	if not api then
		return r
	end
	local p = fake("Weather", data, gacha)
	local pad = Instance.new("Part")
	local resources = {}
	local extraPlayers = {}
	pad:SetAttribute("Cash", 113)
	game:GetService("CollectionService"):AddTag(pad, "WinPad")
	local ok, err = pcall(function()
		local at = Workspace:GetServerTimeNow()
		weather.SetEvent("", at)
		local baseLuck, baseMoney = gacha.Luck(p), gacha.MoneyMulti(p)
		-- Spec table (owner, 2026-10-13): Luck, Money, NPC speed. "clear" is a real pick that changes nothing.
		local expected = {
			clear = { 1, 1, 1 },
			rain = { 2, 1, 1 },
			night = { 1, 2, 1.25 },
			gold = { 1, 3, 1 },
			aurora = { 1.5, 1.5, 1 },
		}
		-- "" is the state between weathers; "clear" is now a weather id, so "" is labelled "none".
		local function label(id)
			return id == "" and "none" or id
		end
		for _, id in { "clear", "rain", "night", "gold", "aurora" } do
			local values = expected[id]
			flag("weather_set_" .. id, weather.SetEvent(id, at) == true)
			local current, expiry = weather.Current()
			flag("weather_current_" .. id, current == id and near(expiry, at + config.DURATION))
			flag(
				"weather_replicated_" .. id,
				ReplicatedStorage:GetAttribute("WeatherEvent") == id
					and near(ReplicatedStorage:GetAttribute("WeatherEndsAt"), expiry)
			)
			local mult = weather.Multipliers()
			flag(
				"weather_exact_multipliers_" .. id,
				mult.Luck == values[1] and mult.Money == values[2] and mult.NpcSpeed == values[3]
			)
			flag("weather_reaches_gacha_luck_" .. id, near(gacha.Luck(p), baseLuck * values[1]))
			flag("weather_reaches_money_multi_" .. id, near(gacha.MoneyMulti(p), baseMoney * values[2]))
			local quote = math.floor(113 * baseMoney * values[2])
			flag("weather_reaches_checkpoint_quote_" .. id, money.Quote(p, pad) == quote)
			local balance = p.leaderstats.Money.Value
			flag(
				"weather_reaches_paid_collect_" .. id,
				money.Collect(p, pad, at) == quote and p.leaderstats.Money.Value == balance + quote
			)
			flag(
				"weather_collect_still_once_" .. id,
				money.Collect(p, pad, at) == 0 and p.leaderstats.Money.Value == balance + quote
			)
			weather.Tick(expiry - 0.001)
			flag("weather_active_until_expiry_" .. id, weather.Current() == id)
			weather.Tick(expiry)
			local clear, ends = weather.Current()
			mult = weather.Multipliers()
			flag(
				"weather_expires_exactly_" .. id,
				clear == "" and ends == 0 and mult.Luck == 1 and mult.Money == 1 and mult.NpcSpeed == 1
			)
			flag(
				"weather_expiry_restores_consumers_" .. id,
				near(gacha.Luck(p), baseLuck)
					and near(gacha.MoneyMulti(p), baseMoney)
					and money.Quote(p, pad) == math.floor(113 * baseMoney)
			)
			at += config.DURATION + 10
		end
		weather.SetEvent("rain", at)
		local id, ends = weather.Current()
		flag("weather_invalid_event_rejected", weather.SetEvent("invalid", at) == false and weather.Current() == id)
		flag("weather_invalid_time_rejected", weather.SetEvent("night", 0 / 0) == false)
		local unchanged, unchangedEnds = weather.Current()
		flag("weather_invalid_request_preserves_expiry", unchanged == id and unchangedEnds == ends)
		local races = module(Server, "RaceService")
		-- the runner body (docs/WORLD_REDESIGN_SPEC.md section 2)
		local factory = module(Shared, "RunnerFactory")
		local characters = module(Shared, "CharacterCatalog")
		local route = races and races.GetRoute()
		flag("weather_npc_live_route_available", route ~= nil and factory ~= nil and characters ~= nil)
		if route and factory and characters then
			for _, event in { "", "night", "clear", "aurora" } do
				weather.SetEvent(event, at)
				local runner = factory.build(characters.All()[1].Id)
				runner.Parent = Workspace
				table.insert(resources, runner)
				local start
				local run = races.NewRun(runner, route, p, {
					Npc = true,
					OnRaceEvent = function(ev)
						if ev.Type == "Start" then
							start = ev
						end
					end,
				})
				table.insert(resources, run)
				local wantSpeed = route.Tracks[1].Npc.Config.Speed * (event == "" and 1 or expected[event][3])
				flag("weather_reaches_npc_track_start_" .. label(event), start ~= nil and near(start.Speed, wantSpeed))
				run:Destroy()
				resources[#resources] = nil
				runner:Destroy()
				resources[#resources] = nil
			end
		end
		-- A deterministic first rare-character threshold demonstrates that Roll consumes the doubled luck.
		local target
		for _, spec in catalog.Rollable() do
			if not spec.Event and spec.Chance and spec.Chance > 2 * baseLuck then
				target = spec
				break
			end
		end
		flag("weather_roll_discriminating_catalog_fixture", target ~= nil)
		if target then
			-- Events filtered before RNG sampling may shift indices: supply by active eligible order.
			local function sample(event)
				local eligible = {}
				for _, spec in catalog.Rollable() do
					if spec.Chance and (not spec.Event or spec.Event == event) then
						table.insert(eligible, spec)
					end
				end
				local index, firstDraw = 0, nil
				return {
					NextNumber = function()
						index += 1
						if eligible[index] == target then
							firstDraw = index
						end
						-- One uniform u = 1.5 * baseLuck / Chance through GachaConfig.Hits' stages (CORE-07): the k-th
						-- draw of the target's check is u / DRAW_STEP^(k-1), so each stage compares u with the chance.
						return firstDraw
								and math.min(
									0.999999,
									1.5 * baseLuck / target.Chance / gachaConfig.DRAW_STEP ^ (index - firstDraw)
								)
							or 0.999999
					end,
				}
			end
			weather.SetEvent("", at)
			p:SetAttribute("TurboCount", 0)
			local dry = gacha.Roll(p, sample(""))
			weather.SetEvent("rain", at)
			p:SetAttribute("TurboCount", 0)
			local wet = gacha.Roll(p, sample("rain"))
			flag("weather_rain_changes_actual_roll_threshold", dry ~= target.Id and wet == target.Id)
		end
		-- BRIEF (owner, 2026-10-13; design doc "Weather events": "Luck from an event is free, but the displayed
		-- odds must still update while it is active"; WEATHER_EVENTS_SPEC "Displayed odds"): Roll returns the
		-- roll's luck as its 6th value, GachaService.Luck(player) at that moment, WITHOUT the turbo multi.
		do
			local function rollLuck(event, turboCount)
				weather.SetEvent(event, at)
				p:SetAttribute("TurboCount", turboCount)
				local want = gacha.Luck(p)
				local _, _, turboMulti, _, _, luck = gacha.Roll(p, {
					NextNumber = function()
						return 0.999999
					end,
				})
				return luck, want, turboMulti
			end
			local clearLuck, clearWant = rollLuck("", 0)
			flag(
				"weather_roll_luck_none",
				type(clearLuck) == "number" and clearLuck == clearWant and near(clearLuck, baseLuck),
				type(clearLuck) == "number" and clearLuck or -1,
				baseLuck
			)
			-- x2 is exact in floating point, so "exactly 2x" is an equality, not a tolerance.
			-- x1.5 (aurora) may differ by one rounding step depending on the product order, so it gets a tolerance.
			for _, event in { "clear", "rain", "night", "gold", "aurora" } do
				local luck, want = rollLuck(event, 0)
				local factor = expected[event][1]
				local limit = factor * baseLuck
				flag(
					"weather_roll_luck_" .. event,
					type(luck) == "number"
						and luck == want
						and (luck == factor * clearLuck or event == "aurora" and near(luck, factor * clearLuck, 1e-9)),
					type(luck) == "number" and luck or -1,
					limit
				)
			end
			-- TurboCount 9 makes this the turbo roll (x30 with no Turbo tier since c80e4de): the multi is the 3rd value, never in luck.
			local turboLuck, turboWant, turboMulti = rollLuck("rain", 9)
			flag(
				"weather_roll_luck_excludes_turbo",
				type(turboMulti) == "number"
					and turboMulti > 1
					and type(turboLuck) == "number"
					and turboLuck == turboWant
					and near(turboLuck, 2 * baseLuck),
				type(turboLuck) == "number" and turboLuck or -1,
				2 * baseLuck
			)
			local restoredLuck, restoredWant = rollLuck("", 0)
			flag(
				"weather_roll_luck_restored_after_clear",
				type(restoredLuck) == "number" and restoredLuck == restoredWant and restoredLuck == clearLuck,
				type(restoredLuck) == "number" and restoredLuck or -1,
				baseLuck
			)
			p:SetAttribute("TurboCount", 0)
		end
		-- Spec: "Three permanent catalog keys are available only during their matching event (Clear and Aurora
		-- have none)."
		for _, event in { "clear", "aurora" } do
			local count = 0
			for _, spec in catalog.All() do
				if spec.Event == event then
					count += 1
				end
			end
			flag("weather_no_event_only_character_" .. event, count == 0, count, 0)
		end
		for _, event in { "rain", "night", "gold" } do
			local eventCharacter
			for _, spec in catalog.All() do
				if spec.Event == event then
					eventCharacter = spec
					break
				end
			end
			-- docs/CHARACTER_GACHA_SPEC.md "Event-only characters": ds_water (rain), jk_night (night), sea_gold (gold).
			-- They are World 1 characters: World 2's catalog has no event-only character (none is specified).
			local world1 = require(game:GetService("ReplicatedStorage").Shared.WorldConfig).Id == 1
			flag("weather_event_only_character_exists_" .. event, (eventCharacter ~= nil) == world1)
			if eventCharacter then
				if eventCharacter.Model ~= nil then
					waitModelsReady(60)
				end
				flag("weather_variant_own_model_" .. event, variantModelOk(eventCharacter))
				for _, active in { "", "rain", "night", "gold", "clear", "aurora" } do
					-- the state must really be `active`: a refused SetEvent would leave the previous weather on
					local set = weather.SetEvent(active, at) == true and weather.Current() == active
					local eligible = {}
					for _, spec in catalog.Rollable() do
						if spec.Chance and (not spec.Event or spec.Event == active) then
							table.insert(eligible, spec)
						end
					end
					local index = 0
					local rng = {
						NextNumber = function()
							index += 1
							-- Inactive: target the event character in the UNFILTERED order,
							-- proving a missing filter can actually select it.
							local order = active == event and eligible or catalog.Rollable()
							return order[index] == eventCharacter and 0 or 0.999999
						end,
					}
					p:SetAttribute("TurboCount", 0)
					local rolled = gacha.Roll(p, rng)
					flag(
						"weather_event_character_eligibility_" .. event .. "_" .. label(active),
						set and rolled ~= eventCharacter.Id -- owner 2026-11-03: not rollable in any weather
					)
				end
			end
		end
		-- Every current character gets a deterministic boundary test in EVERY weather
		-- state, including variants beyond the first character of each event.
		local catchAll
		for _, spec in catalog.All() do
			if spec.Chance == 1 then
				catchAll = spec.Id
			end
		end
		for _, active in { "", "rain", "night", "gold", "clear", "aurora" } do
			local eligible = {}
			for _, spec in catalog.Rollable() do
				if spec.Chance ~= 1 and (spec.Event == nil or spec.Event == active) then
					table.insert(eligible, spec)
				end
			end
			local draws = 0
			local fallback = gachaConfig.Roll({
				NextNumber = function()
					draws += 1
					return 1
				end,
			}, 1, active)
			flag(
				"weather_filters_before_rng_" .. label(active),
				draws == #eligible and fallback == catchAll,
				draws,
				#eligible
			)
			for _, candidate in catalog.All() do
				local allowed = candidate.Event == nil -- owner 2026-11-03: event characters are never rolled
				if candidate.Chance ~= 1 then
					for _, boundary in { "below", "equal" } do
						local index, firstDraw = 0, nil
						local rng = {
							NextNumber = function()
								index += 1
								local order = allowed and eligible or catalog.Rollable()
								if order[index] == candidate then
									firstDraw = index
								end
								-- One uniform u through GachaConfig.Hits' stages (CORE-07): u / DRAW_STEP^(k-1) on the
								-- k-th draw of the candidate's check, so "below" hits and "equal" misses at every chance.
								local u = (boundary == "below" and 0.5 or 1) / candidate.Chance
								return firstDraw and math.min(1, u / gachaConfig.DRAW_STEP ^ (index - firstDraw)) or 1
							end,
						}
						local got = gachaConfig.Roll(rng, 1, active)
						local want = allowed and boundary == "below" and candidate.Id or catchAll
						-- When filtered, the unfiltered target index can hit a normal
						-- character; the required assertion is exclusion of this event character.
						flag(
							"weather_catalog_roll_" .. candidate.Id .. "_" .. label(active) .. "_" .. boundary,
							allowed and got == want or not allowed and got ~= candidate.Id
						)
					end
				else
					local got = gachaConfig.Roll({
						NextNumber = function()
							return 1
						end,
					}, 1, active)
					flag("weather_catalog_catch_all_" .. label(active), got == candidate.Id and candidate.Event == nil)
				end
			end
		end
		-- Event restrictions affect acquisition only. Every current character remains
		-- owned, equippable, indexed and serializable after its event ends.
		weather.SetEvent("", at)
		-- Starter choice (design doc 4.21): only from the list, only once, only while the popup is owed.
		do
			local fresh = fake("StarterPick", data, gacha)
			table.insert(extraPlayers, fresh)
			flag("starter_pick_refused_without_popup", gacha.PickStarter(fresh, "starter_sea") == false)
			fresh:SetAttribute("NeedsStarter", true)
			flag("starter_pick_refuses_other_ids", gacha.PickStarter(fresh, "leaf_hero") == false)
			flag("starter_pick_accepted", gacha.PickStarter(fresh, "starter_sea") == true)
			flag("starter_pick_is_team", fresh:GetAttribute("Team") == "starter_sea")
			flag(
				"starter_pick_owned",
				gacha.Copies(fresh, "starter_sea") >= 0 and gacha.Equip(fresh, "starter_sea") == true
			)
			flag("starter_pick_only_once", gacha.PickStarter(fresh, "starter_db") == false)
			-- audit 2026-11-29 T-33: "Copies >= 0" above holds for anyone; owned means an entry in the save's Cars list
			flag("starter_pick_in_save", table.find(gacha.Snapshot(fresh).Cars or {}, "starter_sea") ~= nil)
		end
		local inventory = fake("EntireCatalog", data, gacha)
		table.insert(extraPlayers, inventory)
		-- retired: the CarSpeedMulti / SpeedMulti part (design doc 4.13, owner 2026-11-01: no Speed stat, the
		-- character's SpeedMulti never enters cruise)
		for _, spec in catalog.All() do
			flag("catalog_grant_" .. spec.Id, gacha.Grant(inventory, spec.Id) == true)
			flag(
				"catalog_equip_after_event_" .. spec.Id,
				gacha.Equip(inventory, spec.Id) == true and inventory:GetAttribute("EquippedCharacter") == spec.Id
			)
		end
		flag(
			"catalog_all_discoveries_count",
			gacha.UniqueCount(inventory) == #catalog.All()
				and gacha.EarnedPoints(inventory) == math.floor(#catalog.All() / gachaConfig.DISCOVERIES_PER_POINT)
		)
		local snapshot = gacha.Snapshot(inventory)
		local restored = fake("EntireCatalogRestored", data, gacha)
		table.insert(extraPlayers, restored)
		gacha.Apply(restored, snapshot)
		flag(
			"catalog_all_characters_round_trip",
			#snapshot.Cars == #catalog.All()
				and gacha.UniqueCount(restored) == #catalog.All()
				and restored:GetAttribute("EquippedCharacter") == inventory:GetAttribute("EquippedCharacter")
		)
		for _, spec in catalog.All() do
			local owned = restored:FindFirstChild("GachaData")
			flag("catalog_saved_ownership_" .. spec.Id, owned ~= nil and owned:FindFirstChild(spec.Id) ~= nil)
		end
	end)
	-- BRIEF (owner, 2026-10-13; docs/GAME_DESIGN_REQUIREMENTS.md "Weather events", docs/WEATHER_EVENTS_SPEC.md
	-- "Schedule" and "Weather icon"): "A weather starts every 15 minutes (WeatherConfig.INTERVAL, start to start)
	-- and lasts 3 minutes (DURATION) ... The server picks one id from WeatherConfig.Order with equal chance
	-- (1 in 5): clear, rain, night, gold, aurora. An explicit WeatherService.SetEvent(id, at) restarts the 15
	-- minutes from at; a weather that simply expires does not move the next start." "Describe lists every
	-- multiplier that is not 1 as LUCK x2, MONEY x2, NPC SPEED x1.25, joined by ' • ', and returns NO BONUS for
	-- Clear, for '' and for an unknown id."
	local scheduleOk, scheduleErr = pcall(function()
		local interval, duration = config.INTERVAL, config.DURATION
		flag("weather_interval_15_minutes", interval == 15 * 60, type(interval) == "number" and interval or -1, 900)
		flag("weather_duration_3_minutes", duration == 3 * 60, type(duration) == "number" and duration or -1, 180)
		flag("weather_random_interval_removed", config.MIN_INTERVAL == nil and config.MAX_INTERVAL == nil)
		local wantOrder = { "clear", "rain", "night", "gold", "aurora" }
		local wantNames =
			{ clear = "CLEAR", rain = "RAIN", night = "NIGHT RACE", gold = "GOLD RUSH", aurora = "AURORA" }
		local wantMultis = {
			clear = { 1, 1, 1 },
			rain = { 2, 1, 1 },
			night = { 1, 2, 1.25 },
			gold = { 1, 3, 1 },
			aurora = { 1.5, 1.5, 1 },
		}
		local order = type(config.Order) == "table" and config.Order or {}
		local orderExact = #order == #wantOrder
		for i, id in wantOrder do
			orderExact = orderExact and order[i] == id
		end
		flag("weather_order_exact_five", orderExact, #order, #wantOrder)
		local inOrder = {}
		for _, id in wantOrder do
			inOrder[id] = true
			local spec = type(config.Events) == "table" and config.Events[id] or nil
			local values = wantMultis[id]
			flag("weather_config_name_" .. id, type(spec) == "table" and spec.Name == wantNames[id])
			flag(
				"weather_config_icon_" .. id,
				type(spec) == "table" and type(spec.Icon) == "string" and spec.Icon ~= ""
			)
			flag(
				"weather_config_multipliers_" .. id,
				type(spec) == "table"
					and spec.Luck == values[1]
					and spec.Money == values[2]
					and spec.NpcSpeed == values[3]
			)
		end

		-- Schedule. Every time is explicit; the background loop is suspended while ServerTestRunning is true.
		local timed = type(interval) == "number" and type(duration) == "number" and interval > duration + 1
		-- true when an automatic weather from Order is running that started at `start`
		local function startedAt(start)
			local id, ends = weather.Current()
			return inOrder[id] == true
				and near(ends, start + duration)
				and ReplicatedStorage:GetAttribute("WeatherEvent") == id
				and near(ReplicatedStorage:GetAttribute("WeatherEndsAt"), start + duration)
		end
		local t = Workspace:GetServerTimeNow() + 100000
		-- 1. From the state between weathers: SetEvent("", t) restarts the 15 minutes from t.
		local quiet, onTime = false, false
		if timed then
			weather.SetEvent("", t)
			weather.Tick(t + interval - 1)
			quiet = weather.Current() == ""
			weather.Tick(t + interval)
			onTime = startedAt(t + interval)
		end
		flag("weather_none_nothing_before_interval", quiet)
		flag("weather_none_starts_exactly_at_interval", onTime)
		-- 2. The automatic weather that started at s = t + INTERVAL counts start to start: the next one is at
		-- s + INTERVAL, and its own expiry at s + DURATION moves nothing.
		local s = t + (timed and interval or 0)
		local expired, stillQuiet, nextOnTime = false, false, false
		if timed and onTime then
			weather.Tick(s + duration)
			expired = weather.Current() == ""
			weather.Tick(s + interval - 1)
			stillQuiet = weather.Current() == ""
			weather.Tick(s + interval)
			nextOnTime = startedAt(s + interval)
		end
		flag("weather_auto_expires_after_duration", expired)
		flag("weather_auto_expiry_does_not_move_next_start", stillQuiet)
		flag("weather_auto_start_to_start_interval", nextOnTime)
		-- 3. An explicit weather, for every id: it expires through Tick and the next start stays at at + INTERVAL.
		for _, id in wantOrder do
			t += 100000
			local set, gone, calm, again = false, false, false, false
			if timed then
				set = weather.SetEvent(id, t) == true and weather.Current() == id
				weather.Tick(t + duration)
				gone = weather.Current() == ""
				weather.Tick(t + interval - 1)
				calm = weather.Current() == ""
				weather.Tick(t + interval)
				again = startedAt(t + interval)
			end
			flag("weather_schedule_expires_" .. id, set and gone)
			flag("weather_schedule_nothing_before_interval_" .. id, set and calm)
			flag("weather_schedule_starts_exactly_at_interval_" .. id, set and again)
		end

		-- Equal chance: 2000 automatic picks. The band is about 6.7 standard deviations around 1/5, so a uniform
		-- pick practically never fails it, while a missing weather (0) or a 3-weather pick (1/3) always does.
		local PICKS = 2000
		local counts, valid = {}, 0
		if timed then
			for _ = 1, PICKS do
				t += interval + duration + 10
				weather.SetEvent("", t)
				weather.Tick(t + interval)
				local id = weather.Current()
				if inOrder[id] then
					valid += 1
					counts[id] = (counts[id] or 0) + 1
				end
			end
		end
		weather.SetEvent("")
		flag("weather_pick_always_from_order", valid == PICKS, valid, PICKS)
		for _, id in wantOrder do
			local share = (counts[id] or 0) / PICKS
			flag("weather_pick_share_" .. id, share >= 0.14 and share <= 0.26, share, 0.2)
		end

		-- Describe: multipliers that are not 1, in the order Luck, Money, NPC speed.
		local describe = config.Describe
		flag("weather_describe_api_exists", type(describe) == "function")
		local function described(name, id, want)
			local called, got = pcall(function()
				return describe(id)
			end)
			flag(
				"weather_describe_" .. name,
				called and got == want,
				called and type(got) == "string" and got or -1,
				want
			)
		end
		described("rain", "rain", "LUCK x2")
		described("night", "night", "MONEY x2 • NPC SPEED x1.25")
		described("gold", "gold", "MONEY x3")
		described("aurora", "aurora", "LUCK x1.5 • MONEY x1.5")
		described("clear", "clear", "NO BONUS")
		described("none", "", "NO BONUS")
		described("unknown", "nope", "NO BONUS")
		described("nil", nil, "NO BONUS")
	end)
	weather.SetEvent("")
	flag("weather_schedule_no_runtime_error", scheduleOk, nil, scheduleOk and 1 or tostring(scheduleErr))
	-- BRIEF (owner, 2026-10-12; docs/WEATHER_EVENTS_SPEC.md "Sky"): "Each event also changes the sky, and the
	-- clear state restores the exact baseline values that WeatherService.Start saved. No uploaded skybox
	-- textures: the server sets Lighting.Atmosphere (Color, Density, Haze), Terrain.Clouds (Cover, Density,
	-- Color) and Lighting.Sky.StarCount from WeatherConfig.Events[id].Sky." Table: Rain = grey-blue, dense,
	-- hazy / heavy cover, dark / 0 stars; Night Race = dark violet, thin / light cover / many stars;
	-- Gold Rush = warm gold, light haze / thin, golden / 0 stars. Numbers come from the config, never from here.
	-- Owner, 2026-10-13: Aurora = teal-green, thin / light cover, violet / many stars. "clear is a real pick with
	-- its own 3 minutes, but it has no Sky, ClockTime, Brightness or Color effect: Lighting and the sky stay at
	-- the baseline."
	local skyOk, skyErr = pcall(function()
		local Lighting = game:GetService("Lighting")
		local ids = { "rain", "night", "gold", "aurora" }
		local function only(parent, class)
			local found, count = nil, 0
			for _, child in parent:GetChildren() do
				if child:IsA(class) then
					found = found or child
					count += 1
				end
			end
			return found, count
		end
		local function num(v)
			return type(v) == "number" and v == v and math.abs(v) ~= math.huge
		end
		local function shaped(sky)
			return type(sky) == "table"
				and type(sky.Atmosphere) == "table"
				and typeof(sky.Atmosphere.Color) == "Color3"
				and num(sky.Atmosphere.Density)
				and num(sky.Atmosphere.Haze)
				and type(sky.Clouds) == "table"
				and num(sky.Clouds.Cover)
				and num(sky.Clouds.Density)
				and typeof(sky.Clouds.Color) == "Color3"
				and num(sky.StarCount)
		end
		local skies, allShaped = {}, true
		for _, id in ids do
			local sky = config.Events[id] and config.Events[id].Sky
			local good = shaped(sky)
			flag("weather_sky_config_shape_" .. id, good)
			flag(
				"weather_sky_config_ranges_" .. id,
				good
					and sky.Atmosphere.Density >= 0
					and sky.Atmosphere.Density <= 1
					and sky.Atmosphere.Haze >= 0
					and sky.Clouds.Cover >= 0
					and sky.Clouds.Cover <= 1
					and sky.Clouds.Density >= 0
					and sky.Clouds.Density <= 1
					and sky.StarCount >= 0
					and sky.StarCount % 1 == 0
			)
			skies[id] = good and sky or nil
			allShaped = allShaped and good
		end
		local rain, night, gold, aurora = skies.rain, skies.night, skies.gold, skies.aurora
		flag(
			"weather_sky_rain_densest_haziest",
			allShaped
				and rain.Atmosphere.Density > night.Atmosphere.Density
				and rain.Atmosphere.Density > gold.Atmosphere.Density
				and rain.Atmosphere.Density > aurora.Atmosphere.Density
				and rain.Atmosphere.Haze > night.Atmosphere.Haze
				and rain.Atmosphere.Haze > gold.Atmosphere.Haze
				and rain.Atmosphere.Haze > aurora.Atmosphere.Haze
		)
		flag(
			"weather_sky_rain_heaviest_cloud_cover",
			allShaped
				and rain.Clouds.Cover > night.Clouds.Cover
				and rain.Clouds.Cover > gold.Clouds.Cover
				and rain.Clouds.Cover > aurora.Clouds.Cover
		)
		flag(
			"weather_sky_night_thinnest_atmosphere",
			allShaped
				and night.Atmosphere.Density < rain.Atmosphere.Density
				and night.Atmosphere.Density <= gold.Atmosphere.Density
		)
		flag(
			"weather_sky_stars_only_at_night_and_aurora",
			allShaped and rain.StarCount == 0 and gold.StarCount == 0 and night.StarCount > 0 and aurora.StarCount > 0
		)
		flag(
			"weather_sky_aurora_teal_green_atmosphere",
			allShaped and aurora.Atmosphere.Color.G > aurora.Atmosphere.Color.R,
			allShaped and aurora.Atmosphere.Color.G - aurora.Atmosphere.Color.R or -1,
			0
		)
		flag(
			"weather_sky_aurora_violet_clouds",
			allShaped and aurora.Clouds.Color.B > aurora.Clouds.Color.G,
			allShaped and aurora.Clouds.Color.B - aurora.Clouds.Color.G or -1,
			0
		)
		flag(
			"weather_sky_gold_warm_atmosphere",
			allShaped and gold.Atmosphere.Color.R > gold.Atmosphere.Color.B,
			allShaped and gold.Atmosphere.Color.R - gold.Atmosphere.Color.B or -1,
			0
		)
		flag(
			"weather_sky_gold_thin_golden_clouds",
			allShaped and gold.Clouds.Density < rain.Clouds.Density and gold.Clouds.Color.R > gold.Clouds.Color.B
		)

		-- Main ran WeatherService.Start() before the harness: the three instances must already exist.
		weather.SetEvent("")
		local atmosphere, atmospheres = only(Lighting, "Atmosphere")
		local skyBox, skyBoxes = only(Lighting, "Sky")
		local clouds, cloudCount = only(Workspace.Terrain, "Clouds")
		flag("weather_sky_atmosphere_exists", atmospheres == 1, atmospheres, 1)
		flag("weather_sky_skybox_exists", skyBoxes == 1, skyBoxes, 1)
		flag("weather_sky_clouds_exist", cloudCount == 1, cloudCount, 1)
		local live = atmosphere ~= nil and skyBox ~= nil and clouds ~= nil
		local function read()
			return {
				atmosphere.Color,
				atmosphere.Density,
				atmosphere.Haze,
				clouds.Cover,
				clouds.Density,
				clouds.Color,
				skyBox.StarCount,
			}
		end
		-- The clear state IS the baseline Start saved; a read-back of a property is exact.
		local baseline = live and read() or nil
		local function restored()
			if not (live and allShaped) then
				return false
			end
			local got = read()
			for i, want in baseline do
				if got[i] ~= want then
					return false
				end
			end
			return true
		end
		-- Instance properties are 32-bit floats: "exactly the config value" is within one float step.
		local function applied(id)
			local sky = skies[id]
			return live
				and sky ~= nil
				and atmosphere.Color == sky.Atmosphere.Color
				and near(atmosphere.Density, sky.Atmosphere.Density, 1e-5)
				and near(atmosphere.Haze, sky.Atmosphere.Haze, 1e-5)
				and near(clouds.Cover, sky.Clouds.Cover, 1e-5)
				and near(clouds.Density, sky.Clouds.Density, 1e-5)
				and clouds.Color == sky.Clouds.Color
				and skyBox.StarCount == sky.StarCount
		end
		local at = Workspace:GetServerTimeNow()
		for _, id in ids do
			weather.SetEvent(id, at)
			local _, expiry = weather.Current()
			flag("weather_sky_applied_" .. id, applied(id))
			weather.Tick(expiry - 0.001)
			flag("weather_sky_held_until_expiry_" .. id, applied(id))
			weather.Tick(expiry)
			flag("weather_sky_restored_on_expiry_" .. id, weather.Current() == "" and restored())
			at += config.DURATION + 10
			weather.SetEvent(id, at)
			flag("weather_sky_reapplied_" .. id, applied(id))
			weather.SetEvent("", at)
			flag("weather_sky_restored_on_clear_" .. id, restored())
		end
		-- Clear is a weather that changes nothing: started over Rain or Aurora, the sky and Lighting are the same
		-- as with no weather active. ClockTime and Brightness are read back from Lighting, hence the tolerance.
		weather.SetEvent("", at)
		local lightingBase = { Lighting.ClockTime, Lighting.Brightness, Lighting.OutdoorAmbient }
		local function lightingRestored()
			return near(Lighting.ClockTime, lightingBase[1], 1e-3)
				and near(Lighting.Brightness, lightingBase[2], 1e-4)
				and Lighting.OutdoorAmbient == lightingBase[3]
		end
		for _, before in { "rain", "aurora" } do
			at += config.DURATION + 10
			local changed = weather.SetEvent(before, at) == true and applied(before)
			local set = weather.SetEvent("clear", at) == true
			local current, ends = weather.Current()
			local active = set and current == "clear" and near(ends, at + config.DURATION)
			flag("weather_clear_starts_after_" .. before, changed and active)
			flag("weather_clear_keeps_sky_baseline_after_" .. before, changed and active and restored())
			flag("weather_clear_keeps_lighting_baseline_after_" .. before, changed and active and lightingRestored())
			weather.Tick(at + config.DURATION - 0.001)
			flag(
				"weather_clear_held_until_expiry_after_" .. before,
				changed and active and weather.Current() == "clear" and restored() and lightingRestored()
			)
			weather.Tick(at + config.DURATION)
			flag(
				"weather_clear_expires_to_baseline_after_" .. before,
				changed and active and weather.Current() == "" and restored() and lightingRestored()
			)
		end
		-- One event replacing another must not move the baseline: clear restores Start's values, not rain's.
		weather.SetEvent("rain", at)
		weather.SetEvent("night", at)
		flag("weather_sky_switch_applies_new_event", applied("night"))
		weather.SetEvent("gold", at)
		weather.SetEvent("", at)
		flag("weather_sky_restored_after_event_switch", restored())
		local _, atmospheresAfter = only(Lighting, "Atmosphere")
		local _, skyBoxesAfter = only(Lighting, "Sky")
		local _, cloudsAfter = only(Workspace.Terrain, "Clouds")
		flag(
			"weather_sky_no_duplicate_instances",
			atmospheresAfter == 1 and skyBoxesAfter == 1 and cloudsAfter == 1,
			atmospheresAfter + skyBoxesAfter + cloudsAfter,
			3
		)
	end)
	weather.SetEvent("")
	flag("weather_sky_no_runtime_error", skyOk, nil, skyOk and 1 or tostring(skyErr))
	for i = #resources, 1, -1 do
		pcall(function()
			resources[i]:Destroy()
		end)
	end
	for _, extra in extraPlayers do
		extra:Destroy()
	end
	p:Destroy()
	pad:Destroy()
	flag("weather_no_runtime_error", ok, nil, ok and 1 or tostring(err))
	return r
end

-- weather_variant_own_model_*'s lookup on fixtures, offline (BUGS.md weather-variant-model-lookup): no event-only
-- character has art yet, so the live check only ever took its Model == nil branch. A fixture variant with a Model is
-- judged against a fixture model folder in the place the product loads models into, plus the cases that must fail.
function Tests.weather_variant_models()
	local r, flag = report("weather_variant_models")
	local root = ReplicatedStorage:FindFirstChild("CharacterModels")
	local made = root == nil
	if made then
		root = Instance.new("Folder")
		root.Name = "CharacterModels"
		root.Parent = ReplicatedStorage
	end
	local id = "zz_fixture_rain_variant"
	local folder = Instance.new("Folder") -- as Server/CharacterModelService loads it: a Folder of MeshPart templates
	folder.Name = id
	local part = Instance.new("MeshPart")
	part.Name = "Torso"
	part.Parent = folder
	folder.Parent = root
	flag("variant_model_nil_ok", variantModelOk({ Id = id, Event = "rain", Model = nil }))
	flag("variant_model_loaded_ok", variantModelOk({ Id = id, Event = "rain", Model = id }))
	flag(
		"variant_model_not_own_fails",
		not variantModelOk({ Id = id, Event = "rain", Model = "zz_fixture_other" }),
		nil,
		nil
	)
	folder:Destroy()
	flag("variant_model_missing_fails", not variantModelOk({ Id = id, Event = "rain", Model = id }))
	if made then
		root:Destroy()
	end
	return r
end

-- BRIEF (owner, 2026-10-12; docs/GAME_DESIGN_REQUIREMENTS.md "Rebirth system", docs/SAVE_SPEC.md sections 2 and 3):
-- "Rebirthing resets Money" (design doc 4.14: there is no Speed stat). RebirthService.Rebirth(player) needs the Money
-- requirement (owner 2026-11-01: Level/XP removed) and sets leaderstats.Money to 0. A refused rebirth changes nothing. The rebirth level, characters, upgrades,
-- MoneyEarned and DuelWins survive.
function Tests.rebirth()
	local r, flag = report("rebirth")
	local service = module(Server, "RebirthService")
	local data = module(Server, "PlayerData")
	local gacha = module(Server, "GachaService")
	local upgrades = module(Server, "UpgradeService")
	local config = module(Shared, "RebirthConfig")
	local api = service
		and data
		and gacha
		and upgrades
		and config
		and type(service.Rebirth) == "function"
		and type(config.Requirements) == "function"
		and type(upgrades.Apply) == "function"
		and type(upgrades.Snapshot) == "function"
	flag("rebirth_api_exists", api == true)
	if not api then
		return r
	end
	local gachaConfig = module(Shared, "GachaConfig")
	-- design doc "Rebirth system": "Rebirth Points per rebirth: 1" (placeholder, owner 2026-10-15)
	local perRebirth = config.POINTS_PER_REBIRTH
	flag("rebirth_points_per_rebirth_is_1", perRebirth == 1, perRebirth, 1)
	-- design doc "Rebirth system", owner 2026-10-27 rev. 4 (docs/REBIRTH_SPEC.md "Automatic bonus rev. 4"): the
	-- rebirth level sets one TOTAL multi from a fixed table: level 0 = 1, then 1.5, 2, 2.5, 3, 3.5, 4, 5, 6, 7.5, 10,
	-- then x10 per rebirth up to 1e11 at rebirth 20 (the last one; later levels stay 1e11). Luck uses the same multi.
	local TOTALS = { 1.5, 2, 2.5, 3, 3.5, 4, 5, 6, 7.5, 10, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11 }
	flag("rebirth_max_level_is_20", config.MAX_LEVEL == 20, config.MAX_LEVEL, 20)
	local tableOk = type(config.TOTALS) == "table" and #config.TOTALS == #TOTALS
	for i, want in TOTALS do
		tableOk = tableOk and config.TOTALS[i] == want
	end
	flag("rebirth_totals_table_rev4", tableOk)
	for _, case in
		{
			{ 0, 1 },
			{ 1, 1.5 },
			{ 2, 2 },
			{ 9, 7.5 },
			{ 10, 10 },
			{ 11, 100 },
			{ 12, 1000 },
			{ 20, 1e11 },
			{ 21, 1e11 },
		}
	do
		local level, want = case[1], case[2]
		local got = config.LuckMulti(level)
		flag("rebirth_multi_level_" .. level .. "_is_" .. tostring(want), got == want, got, want)
	end
	local curveOk = config.LuckMulti(0) == 1
	for level = 1, 40 do
		local got = config.LuckMulti(level)
		curveOk = curveOk and got == TOTALS[math.min(level, #TOTALS)]
	end
	flag("rebirth_multi_follows_totals_then_flat", curveOk)
	local huge = config.LuckMulti(1e9)
	flag("rebirth_multi_level_1e9_is_1e11", huge == 1e11, huge, 1e11)
	flag(
		"rebirth_late_step_and_effective_cap_removed",
		config.LATE_STEP == nil and config.MAX_EFFECTIVE_MULTIPLIER == nil
	)
	flag("rebirth_rev3_step_removed", config.EARLY_STEP == nil and config.ADD_UNTIL == nil)
	-- Owner 2026-11-01 (Level/XP removed): Money needed for the next rebirth = $100K x 10^RebirthLevel, flat past
	-- the last rebirth. Pinned as literals. Audit 2026-11-20 (commit c80e4de, design doc 4.14): x10 each up to
	-- rebirth 7, then x4 each: 1e5 x 10^min(n,6) x 4^max(0,n-6), so level 19 (and past) = 1e11 x 4^13 = 6.7108864e18
	-- (was 1e24).
	flag(
		"rebirth_money_requirement",
		config.Requirements(0).Money == 1e5
			and config.Requirements(1).Money == 1e6
			and config.Requirements(6).Money == 1e11
			and config.Requirements(7).Money == 4e11
			and config.Requirements(8).Money == 1.6e12
			and config.Requirements(19).Money == 6.7108864e18
			and config.Requirements(25).Money == 6.7108864e18
			and config.Requirements(0).Level == nil,
		config.Requirements(0).Money,
		1e5
	)
	flag(
		"rebirth_cannot_rebirth_at_max",
		config.CanRebirth(20, math.huge) == false
			and config.CanRebirth(25, math.huge) == false
			and config.CanRebirth(19, 6.7108864e18) == true -- c80e4de (was 1e24)
			and config.CanRebirth(19, 6.7108864e18 - 1e9) == false
	)
	flag("rebirth_old_x10_totals_removed", config.REBIRTH_TOTALS == nil and config.REPEAT_FACTOR == nil)
	-- design doc 4.14: the old SpeedGainMulti stays gone; the cruise gain is SpeedBonus (owner 2026-11-03)
	flag("rebirth_speed_gain_multi_removed", config.SpeedGainMulti == nil)
	local speedBonus, perLevel = config.SpeedBonus, config.SPEED_PER_REBIRTH
	flag(
		"rebirth_speed_bonus",
		type(speedBonus) == "function"
			and type(perLevel) == "number"
			and near(speedBonus(0), 0)
			and near(speedBonus(1), perLevel)
			and near(speedBonus(20), 20 * perLevel)
			and near(speedBonus(25), speedBonus(20)) -- capped at MAX_LEVEL
			and near(speedBonus(nil), 0)
			and near(speedBonus(0 / 0), 0)
	)
	local nextOk = type(config.NextMultiplier) == "function"
	for _, level in { 0, 1, 9, 10, 18, 19, 20, 21 } do
		nextOk = nextOk and config.NextMultiplier(level) == config.LuckMulti(level + 1)
	end
	flag("rebirth_next_multiplier_is_next_level_total", nextOk)
	flag(
		"rebirth_old_factor_tables_removed",
		config.REBIRTH_MULTIPLIERS == nil
			and config.REPEAT_MULTIPLIER == nil
			and config.SPEED_GAIN_MULTIPLIER == nil
			and config.LUCK_MULTIPLIER == nil
	)
	local players = {}
	local oldCooldown = service.REMOTE_COOLDOWN
	local ok, err = pcall(function()
		service.REMOTE_COOLDOWN = 0 -- the remote's rate limit is tested on its own below
		local need = config.Requirements(0).Money
		local function ready(name, money)
			local p = fake("Rebirth" .. name, data, gacha)
			table.insert(players, p)
			p:SetAttribute("DataLoaded", true)
			p:SetAttribute("MoneyEarned", 9000)
			p:SetAttribute("DuelWins", 3)
			p.leaderstats.Money.Value = money
			gacha.Grant(p, "leaf_medic")
			gacha.Grant(p, "leaf_copycat")
			gacha.Equip(p, "leaf_copycat")
			upgrades.Apply(p, { Upgrades = { "money_1", "rollspeed_1" }, BestTrack = 2, TurboCount = 7 })
			return p
		end
		local function untouched(p, money, level)
			return p.leaderstats.Money.Value == money and p:GetAttribute("RebirthLevel") == level
		end
		-- every refusal leaves Money and the rebirth level alone
		local function refused(label, p, change, restore)
			local money = p.leaderstats.Money.Value
			change()
			local accepted = service.Rebirth(p)
			flag("rebirth_refused_" .. label, accepted == false)
			flag(
				"rebirth_refused_" .. label .. "_keeps_money",
				untouched(p, money, 0),
				p.leaderstats.Money.Value,
				money
			)
			restore()
		end
		local low = ready("Low", need - 1)
		refused("below_money", low, function() end, function() end)
		local p = ready("Main", need)
		refused("unloaded", p, function()
			p:SetAttribute("DataLoaded", false)
		end, function()
			p:SetAttribute("DataLoaded", true)
		end)
		refused("failed_load", p, function()
			p:SetAttribute("DataFailed", true)
		end, function()
			p:SetAttribute("DataFailed", nil)
		end)
		refused("auto_racing", p, function()
			p:SetAttribute("AutoRacing", true)
		end, function()
			p:SetAttribute("AutoRacing", nil)
		end)

		-- Rebirth Points (owner 2026-10-15): spend every index point first, so any free point after the rebirth
		-- can only come from the rebirth itself
		for _ = 1, 100 do
			if not gacha.Allocate(p, "Speed") then
				break
			end
		end
		local pointsBefore = p:GetAttribute("StatPoints")
		local charactersBefore = gacha.Snapshot(p)
		local upgradesBefore = upgrades.Snapshot(p)
		-- owner 2026-10-22: a rebirth keeps characters, so it keeps copies (the showcase is removed, design doc 4.43)
		gacha.Grant(p, "leaf_copycat") -- a duplicate: 1 copy, no Money
		local accepted, newLevel = service.Rebirth(p)
		flag("rebirth_accepted_at_required_money", accepted == true and newLevel == 1)
		flag("rebirth_level_raised", p:GetAttribute("RebirthLevel") == 1, p:GetAttribute("RebirthLevel"), 1)
		flag("rebirth_resets_money", p.leaderstats.Money.Value == 0, p.leaderstats.Money.Value, 0)
		-- retired: rebirth_resets_speed / resets_shown_speed / speed_stat_is_0 (design doc 4.13 / 4.14: no Speed stat)
		flag(
			"rebirth_no_speed_stat",
			p:FindFirstChild("BaseSpeed") == nil and p.leaderstats:FindFirstChild("Speed") == nil
		)
		-- design doc "Rebirth system" (owner 2026-10-27 rev. 4): rebirth 1 = total x1.5 (no points, aura or trail here)
		flag(
			"rebirth_multiplier_refreshes_immediately",
			p:GetAttribute("SpeedGainMulti") == nil and p:GetAttribute("LuckMulti") == 1.5,
			p:GetAttribute("LuckMulti"),
			1.5
		)
		local charactersAfter = gacha.Snapshot(p)
		flag(
			"rebirth_keeps_characters",
			#charactersAfter.Cars == #charactersBefore.Cars
				and table.find(charactersAfter.Cars, "leaf_medic") ~= nil
				and table.find(charactersAfter.Cars, "leaf_copycat") ~= nil
				and charactersAfter.Equipped == "leaf_copycat"
				and p:GetAttribute("EquippedCharacter") == "leaf_copycat"
		)
		flag("rebirth_keeps_copies", type(gacha.Copies) == "function" and gacha.Copies(p, "leaf_copycat") == 1)
		local upgradesAfter = upgrades.Snapshot(p)
		flag(
			"rebirth_keeps_upgrades",
			#upgradesAfter.Upgrades == #upgradesBefore.Upgrades
				and table.find(upgradesAfter.Upgrades, "money_1") ~= nil
				and table.find(upgradesAfter.Upgrades, "rollspeed_1") ~= nil
				and upgradesAfter.BestTrack == 2
				and upgradesAfter.TurboCount == 7
		)
		flag("rebirth_keeps_money_earned", p:GetAttribute("MoneyEarned") == 9000, p:GetAttribute("MoneyEarned"), 9000)
		flag("rebirth_keeps_duel_wins", p:GetAttribute("DuelWins") == 3, p:GetAttribute("DuelWins"), 3)

		-- Rebirth Points (docs/REBIRTH_SPEC.md "Rules (server)"): earned = index points + RebirthLevel * per rebirth;
		-- they join the free StatPoints pool and are spent through the normal Allocate path
		local per = (type(perRebirth) == "number" and perRebirth >= 1) and perRebirth or 1
		flag("rebirth_index_points_spent_before", pointsBefore == 0, pointsBefore, 0)
		local pointsAfter = p:GetAttribute("StatPoints")
		flag(
			"rebirth_grants_stat_points",
			type(pointsBefore) == "number" and pointsAfter == pointsBefore + per,
			pointsAfter,
			(tonumber(pointsBefore) or 0) + per
		)
		local wantEarned = gachaConfig.EarnedPoints(gacha.UniqueCount(p)) + 1 * per
		flag(
			"rebirth_earned_points_include_rebirths",
			gacha.EarnedPoints(p) == wantEarned,
			gacha.EarnedPoints(p),
			wantEarned
		)
		-- Owner 2026-11-01: rebirth level 5 requires $10B.
		local high = ready("Money1e10", 1e10)
		high:SetAttribute("RebirthLevel", 5)
		local highOk, highNext = service.Rebirth(high)
		flag("rebirth_money_1e10_requirement", config.Requirements(5).Money == 1e10, config.Requirements(5).Money, 1e10)
		flag("rebirth_money_1e10_accepted", highOk == true and highNext == 6, highNext, 6)
		flag("rebirth_money_1e10_zeroes_money", high.leaderstats.Money.Value == 0, high.leaderstats.Money.Value, 0)

		-- docs/BIG_MONEY_DESIGN.md D7 (phase 2, fa-econ2): with exact Money LIVE (Shared/BigMoney.LIVE) the requirement is
		-- compared with the exact balance (MoneyService.Balance), so a player short by even $1 is refused with today's
		-- reply "Reach <MoneyText>" and keeps the level and the balance; exactly the requirement passes and Money goes to
		-- 0. Level 15's requirement (1e11 x 4^9 = 2.62144e16) is past 2^53, where a double steps by 4; level 14's
		-- (6.5536e15) is below it and shows no change. With LIVE off, today's double compare stays.
		local BigMoney = module(Shared, "BigMoney")
		local moneyService = module(Server, "MoneyService")
		local HudFormat = module(Shared, "HudFormat")
		local function withLive(live, body)
			local old = BigMoney.LIVE
			BigMoney.LIVE = live
			local okBody, errBody = pcall(body)
			BigMoney.LIVE = old
			if not okBody then
				error(errBody, 0)
			end
		end
		-- a player at `level` whose exact balance is the requirement + delta
		local function exactReady(name, level, delta)
			local q = ready(name, 0)
			q:SetAttribute("RebirthLevel", level)
			moneyService.Balance(q) -- adopts the 0 written above
			moneyService.Adjust(q, config.Requirements(level).Money)
			if delta ~= 0 then
				moneyService.Adjust(q, delta)
			end
			return q
		end
		withLive(true, function()
			for _, case in { { 15, "past_2_53", true }, { 14, "below_2_53", false } } do
				local level, tag, past = case[1], case[2], case[3]
				local required = config.Requirements(level).Money
				flag(
					"rebirth_exact_" .. tag .. "_requirement_" .. (past and "is" or "is_not") .. "_past_2_53",
					(required > 2 ^ 53) == past,
					required,
					2 ^ 53
				)
				local want = BigMoney.sub(required, 1)
				local short = exactReady("Exact" .. tag .. "Short", level, -1)
				local balanceBefore = BigMoney.toString(moneyService.Balance(short))
				local shortOk, shortMsg = service.Rebirth(short)
				local reply = "Reach " .. HudFormat.MoneyText(required)
				flag(
					"rebirth_exact_" .. tag .. "_short_by_1_refused",
					shortOk == false and shortMsg == reply,
					("ok=%s msg=%s balance=%s"):format(tostring(shortOk), tostring(shortMsg), balanceBefore),
					("ok=false msg=%s balance=%s"):format(reply, BigMoney.toString(want))
				)
				flag(
					"rebirth_exact_" .. tag .. "_short_by_1_keeps_level_and_balance",
					short:GetAttribute("RebirthLevel") == level and BigMoney.eq(moneyService.Balance(short), want),
					("level=%s balance=%s"):format(
						tostring(short:GetAttribute("RebirthLevel")),
						BigMoney.toString(moneyService.Balance(short))
					),
					("level=%d balance=%s"):format(level, BigMoney.toString(want))
				)
				local exact = exactReady("Exact" .. tag .. "At", level, 0)
				local atOk, atNext = service.Rebirth(exact)
				flag(
					"rebirth_exact_" .. tag .. "_at_requirement_accepted",
					atOk == true
						and atNext == level + 1
						and exact:GetAttribute("RebirthLevel") == level + 1
						and exact.leaderstats.Money.Value == 0
						and BigMoney.isZero(moneyService.Balance(exact)),
					("ok=%s level=%s money=%s"):format(
						tostring(atOk),
						tostring(exact:GetAttribute("RebirthLevel")),
						tostring(exact.leaderstats.Money.Value)
					),
					("ok=true level=%d money=0"):format(level + 1)
				)
			end
		end)
		-- LIVE off: the shown double is the balance, as today (at the requirement passes, one double step under is refused)
		withLive(false, function()
			local required = config.Requirements(15).Money
			local at = ready("DoubleAt", required)
			at:SetAttribute("RebirthLevel", 15)
			local atOk = service.Rebirth(at)
			local under = ready("DoubleUnder", required - 4) -- one double step under 2.62144e16
			under:SetAttribute("RebirthLevel", 15)
			local underOk = service.Rebirth(under)
			flag(
				"rebirth_live_off_compares_shown_double",
				atOk == true
					and at:GetAttribute("RebirthLevel") == 16
					and underOk == false
					and untouched(under, required - 4, 15),
				("at=%s under=%s"):format(tostring(atOk), tostring(underOk)),
				"at=true under=false"
			)
		end)
		-- rebirth 20 is the last: refused with "Max rebirth" at any level, Money untouched
		local maxed = ready("Max", 1e30)
		maxed:SetAttribute("RebirthLevel", 20)
		local maxOk, maxMsg = service.Rebirth(maxed)
		flag("rebirth_refused_at_max_rebirth", maxOk == false and maxMsg == "Max rebirth", maxMsg, "Max rebirth")
		flag("rebirth_refused_at_max_keeps_money", untouched(maxed, 1e30, 20), maxed.leaderstats.Money.Value, 1e30)
		local luckBefore = p:GetAttribute("Alloc_Luck") or 0
		local spent = gacha.Allocate(p, "Luck")
		flag(
			"rebirth_point_allocates",
			spent == true and p:GetAttribute("Alloc_Luck") == luckBefore + 1,
			p:GetAttribute("Alloc_Luck"),
			luckBefore + 1
		)
		flag(
			"rebirth_point_allocate_drops_stat_points",
			p:GetAttribute("StatPoints") == (tonumber(pointsAfter) or 0) - 1,
			p:GetAttribute("StatPoints"),
			(tonumber(pointsAfter) or 0) - 1
		)

		-- the next rebirth needs the next milestone: refused, and the stats earned since are not wiped
		p.leaderstats.Money.Value = 60
		local again = service.Rebirth(p)
		flag(
			"rebirth_refused_next_milestone_keeps_money",
			again == false and untouched(p, 60, 1),
			p.leaderstats.Money.Value,
			60
		)
		-- rate limit: a second request inside REMOTE_COOLDOWN is refused and changes nothing
		service.REMOTE_COOLDOWN = 60
		local spam = ready("Spam", need - 1)
		service.Rebirth(spam) -- refused (money), starts the cooldown
		spam.leaderstats.Money.Value = need
		local spammed = service.Rebirth(spam)
		flag("rebirth_refused_cooldown_keeps_money", spammed == false and untouched(spam, need, 0))

		-- Load trim: PlayerData.Load runs GachaService.Apply BEFORE RebirthService.Apply, so the trim must count the
		-- SAVED RebirthLevel; rebirth-funded allocations survive, anything beyond index + rebirth points is cut.
		-- the Workshop stat point is retired (design doc 4.19), so the trimmed stat is Money
		local function loaded(name, moneyAlloc)
			local q = fake("Rebirth" .. name, data, gacha)
			table.insert(players, q)
			q:SetAttribute("RebirthLevel", 0) -- not applied yet, as in PlayerData.Load
			local save = {
				Cars = { "leaf_copycat", "sea_navigator", "leaf_medic" },
				StatAlloc = { Money = moneyAlloc, Speed = 1 },
				RebirthLevel = 2,
			}
			gacha.Apply(q, save)
			local index = gachaConfig.EarnedPoints(gacha.UniqueCount(q))
			local trimmed = { Money = q:GetAttribute("Alloc_Money"), Speed = q:GetAttribute("Alloc_Speed") }
			service.Apply(q, save)
			return q, index, trimmed
		end
		local keep, index, kept = loaded("LoadKeep", 2 * per)
		flag("rebirth_load_index_points_is_1", index == 1, index, 1)
		flag("rebirth_load_keeps_rebirth_allocations", kept.Money == 2 * per and kept.Speed == 1, kept.Money, 2 * per)
		flag("rebirth_load_stat_points_0", keep:GetAttribute("StatPoints") == 0, keep:GetAttribute("StatPoints"), 0)
		flag(
			"rebirth_load_earned_points",
			gacha.EarnedPoints(keep) == index + 2 * per,
			gacha.EarnedPoints(keep),
			index + 2 * per
		)
		local _, _, cut = loaded("LoadOver", 2 * per + 3)
		flag("rebirth_load_trims_over_allocation", cut.Money == 2 * per and cut.Speed == 1, cut.Money, 2 * per)
	end)
	service.REMOTE_COOLDOWN = oldCooldown
	for _, p in players do
		p:Destroy()
	end
	flag("rebirth_no_runtime_error", ok, nil, ok and 1 or tostring(err))
	return r
end

-- BRIEF (owner, 2026-10-12; docs/GAME_DESIGN_REQUIREMENTS.md "Economy (Money)", docs/SAVE_SPEC.md section 3): Money
-- comes ONLY from race cash-outs (owner 2026-10-22: duplicate characters are no longer sold, they add a copy). "Daily login rewards contain no Money (no Money field on
-- any day; every day grants a potion or the guaranteed rare character). DailyLoginService.Claim never changes
-- leaderstats.Money." Seven days.
function Tests.daily_login()
	local r, flag = report("daily_login")
	local service = module(Server, "DailyLoginService")
	local config = module(Shared, "DailyLoginConfig")
	local boostConfig = module(Shared, "BoostConfig")
	local boosts = module(Server, "BoostService")
	local data = module(Server, "PlayerData")
	local gacha = module(Server, "GachaService")
	local api = service
		and config
		and boostConfig
		and boosts
		and data
		and gacha
		and type(service.Claim) == "function"
		and type(config.Rewards) == "table"
		and type(boostConfig.Get) == "function"
		and type(boosts.Count) == "function"
		and type(gacha.UniqueCount) == "function"
	flag("daily_login_api_exists", api == true)
	if not api then
		return r
	end
	local DAYS = 7
	flag("daily_rewards_seven_days", #config.Rewards == DAYS, #config.Rewards, DAYS)
	for day = 1, DAYS do
		local reward = config.Rewards[day]
		local isTable = type(reward) == "table"
		flag("daily_reward_" .. day .. "_has_no_money", isTable and reward.Money == nil)
		local potion = isTable and type(reward.Boost) == "string" and boostConfig.Get(reward.Boost) ~= nil
		flag("daily_reward_" .. day .. "_grants_potion_or_rare", isTable and (potion or reward.GuaranteedRare == true))
	end
	local players = {}
	local oldCooldown = service.REMOTE_COOLDOWN
	local ok, err = pcall(function()
		service.REMOTE_COOLDOWN = 0
		for day = 1, DAYS do
			local reward = config.Rewards[day]
			local p = fake("Daily" .. day, data, gacha)
			table.insert(players, p)
			p:SetAttribute("DataLoaded", true)
			p.leaderstats.Money.Value = 1234
			-- yesterday's claim was day - 1, so this claim is `day` (UTC day number, as the service counts it)
			p:SetAttribute("DailyLast", math.floor(os.time() / 86400) - 1)
			p:SetAttribute("DailyStreak", day - 1)
			local potionsBefore = type(reward) == "table" and reward.Boost and boosts.Count(p, reward.Boost) or 0
			local charactersBefore = gacha.UniqueCount(p)
			local claimed, info = service.Claim(p)
			flag(
				"daily_claim_" .. day .. "_succeeds",
				claimed == true and type(info) == "table" and info.Day == day,
				type(info) == "table" and tonumber(info.Day) or -1,
				day
			)
			flag(
				"daily_claim_" .. day .. "_money_unchanged",
				p.leaderstats.Money.Value == 1234,
				p.leaderstats.Money.Value,
				1234
			)
			local resultMoney = type(info) == "table" and info.Money or nil
			flag(
				"daily_claim_" .. day .. "_result_has_no_money",
				type(info) == "table" and not (type(resultMoney) == "number" and resultMoney > 0)
			)
			flag("daily_claim_" .. day .. "_no_money_earned", (p:GetAttribute("MoneyEarned") or 0) == 0)
			local gotPotion = type(reward) == "table"
				and reward.Boost ~= nil
				and boosts.Count(p, reward.Boost) == potionsBefore + (reward.BoostCount or 1)
			local gotCharacter = type(reward) == "table"
				and reward.GuaranteedRare == true
				and gacha.UniqueCount(p) == charactersBefore + 1
			flag("daily_claim_" .. day .. "_grants_potion_or_rare", gotPotion or gotCharacter)
			-- a second claim the same day is refused and still pays nothing
			local twice = service.Claim(p)
			flag("daily_claim_" .. day .. "_once_per_day", twice == false and p.leaderstats.Money.Value == 1234)
		end
		-- ECON-01 / Day 7 (docs/GAME_DESIGN_REQUIREMENTS.md 4.46 "Daily rewards", owner 2026-11-30, approved as
		-- recommended): "After Day 7 the streak starts again at Day 1 the next day, so an unbroken streak cycles Days 1
		-- to 7". Day 7 claimed yesterday: today's claim is Day 1 with Day 1's reward, and no guaranteed character.
		local first = config.Rewards[1]
		local wrap = fake("DailyWrap", data, gacha)
		table.insert(players, wrap)
		wrap:SetAttribute("DataLoaded", true)
		wrap:SetAttribute("DailyLast", math.floor(os.time() / 86400) - 1)
		wrap:SetAttribute("DailyStreak", DAYS)
		local potionsBefore = first.Boost and boosts.Count(wrap, first.Boost) or 0
		local charactersBefore = gacha.UniqueCount(wrap)
		local claimed, info = service.Claim(wrap)
		flag(
			"daily_claim_after_day7_restarts",
			claimed == true and type(info) == "table" and info.Day == 1 and info.Rare == nil,
			type(info) == "table" and tonumber(info.Day) or -1,
			1
		)
		flag(
			"daily_claim_after_day7_streak_is_1",
			wrap:GetAttribute("DailyStreak") == 1,
			wrap:GetAttribute("DailyStreak"),
			1
		)
		flag(
			"daily_claim_after_day7_pays_day_1",
			(first.Boost == nil or boosts.Count(wrap, first.Boost) == potionsBefore + (first.BoostCount or 1))
				and gacha.UniqueCount(wrap) == charactersBefore + (first.GuaranteedRare and 1 or 0),
			gacha.UniqueCount(wrap) - charactersBefore,
			first.GuaranteedRare and 1 or 0
		)
	end)
	service.REMOTE_COOLDOWN = oldCooldown
	for _, p in players do
		p:Destroy()
	end
	flag("daily_login_no_runtime_error", ok, nil, ok and 1 or tostring(err))
	return r
end

-- Checkpoints (design doc 4.15, owner 2026-11-02): open up to BestTrack + 1, saved pick clamped, bonus +10% per
-- track past the checkpoint, cap x2 (placeholders read from the config, not hard-coded).
function Tests.checkpoints()
	local r, flag = report("checkpoints")
	local C = module(Shared, "CheckpointConfig")
	flag("checkpoint_config_exists", C ~= nil)
	if not C then
		return r
	end
	flag("checkpoint_max_new_player", C.Max(0, 10) == 1, C.Max(0, 10), 1)
	flag("checkpoint_max_next_unbeaten", C.Max(3, 10) == 4, C.Max(3, 10), 4)
	flag("checkpoint_max_capped_at_last", C.Max(10, 10) == 10, C.Max(10, 10), 10)
	flag("checkpoint_locked_past_next", not C.IsOpen(5, 3, 10) and C.IsOpen(4, 3, 10))
	flag(
		"checkpoint_rejects_bad_numbers",
		not C.IsOpen(1.5, 5, 10) and not C.IsOpen(0, 5, 10) and not C.IsOpen("2", 5, 10)
	)
	flag("checkpoint_effective_clamped", C.Effective(7, 3, 10) == 4 and C.Effective(nil, 3, 10) == 1)
	flag("checkpoint_bonus_none_on_checkpoint", C.Bonus(0) == 1, C.Bonus(0), 1)
	local want = 1 + 3 * C.BONUS_PER_TRACK
	flag("checkpoint_bonus_per_track", near(C.Bonus(3), math.min(C.BONUS_CAP, want), 1e-9), C.Bonus(3), want)
	flag("checkpoint_bonus_capped", C.Bonus(1000) == C.BONUS_CAP, C.Bonus(1000), C.BONUS_CAP)
	flag("checkpoint_bonus_cap_x3", C.BONUS_CAP == 3, C.BONUS_CAP, 3) -- commit c80e4de (design doc 4.15, was x2)
	return r
end

return Tests
