--!nonstrict
-- BRIEF: design doc 4.52 Ascension (owner 2026-12-09), docs/ASCENSION_SPEC.md. From rebirth 20 the server's Ascend resets
-- the rebirth level and Money to 0 and adds a rank and an Ascension point, keeping everything else; RebirthBest (the highest
-- rebirth ever reached, saved) drives stat points, World 2, unlocks and badges; only the rebirth Luck total, the rebirth
-- cruise bonus and the next cost stay on the current level; x2 character-roll Luck per rank (never summons); a HIGHEST
-- ASCENSION board. Remote guards: refused while not eligible, rate limited, arguments ignored.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.ascension
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Server = script.Parent.Parent
local Tests = {}

local UID = -75300 -- fake players' UserIds count down from here

local function near(a, b)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= 1e-6 * math.max(1, math.abs(b))
end

function Tests.ascension()
	local r, flag = H.report("ascension")
	local config = H.module(Shared, "AscensionConfig")
	local rebirthConfig = H.module(Shared, "RebirthConfig")
	local service = H.module(Server, "AscensionService")
	local rebirth = H.module(Server, "RebirthService")
	local data = H.module(Server, "PlayerData")
	local gacha = H.module(Server, "GachaService")
	local upgrades = H.module(Server, "UpgradeService")
	local api = config ~= nil
		and service ~= nil
		and rebirth ~= nil
		and data ~= nil
		and gacha ~= nil
		and type(config.LuckMulti) == "function"
		and type(config.CanAscend) == "function"
		and type(config.CleanRank) == "function"
		and type(config.Reasons) == "table"
		and type(service.Ascend) == "function"
		and type(service.Start) == "function"
	flag("ascension_api_exists", api == true)
	if not api then
		return r
	end
	local MAX = rebirthConfig.MAX_LEVEL

	-- Config (DD 4.52; values proposed)
	flag("config_max_rank_10", config.MAX_RANK == 10, config.MAX_RANK, 10)
	flag("config_luck_per_rank_2", config.LUCK_PER_RANK == 2, config.LUCK_PER_RANK, 2)
	flag("config_points_per_ascension_1", config.POINTS_PER_ASCENSION == 1, config.POINTS_PER_ASCENSION, 1)
	flag("config_remote_name", config.REMOTE == "Ascend", tostring(config.REMOTE), "Ascend")
	flag(
		"config_luck_multi",
		config.LuckMulti(0) == 1
			and config.LuckMulti(1) == 2
			and config.LuckMulti(3) == 8
			and config.LuckMulti(10) == 1024
			and config.LuckMulti(99) == 1024
			and config.LuckMulti(nil) == 1
			and config.LuckMulti(0 / 0) == 1
	)
	flag(
		"config_can_ascend",
		config.CanAscend(MAX, 0) == true
			and config.CanAscend(MAX - 1, 0) == false
			and config.CanAscend(MAX, config.MAX_RANK - 1) == true
			and config.CanAscend(MAX, config.MAX_RANK) == false
			and config.CanAscend(nil, 0) == false
	)
	flag("config_clean_rank", config.CleanRank(-3) == 0 and config.CleanRank(2.7) == 2 and config.CleanRank("x") == 0)

	local cleanup = {}
	local nextId = UID
	local oldCooldown = service.REMOTE_COOLDOWN
	local ok, err = xpcall(function()
		service.REMOTE_COOLDOWN = 0 -- the rate limit is tested on its own below
		local function fresh(level, money, rank, best)
			nextId -= 1
			local p = H.player(cleanup, nextId)
			data.Setup(p)
			gacha.Setup(p)
			p:SetAttribute("DataLoaded", true)
			p:SetAttribute("RebirthLevel", level)
			p:SetAttribute("RebirthBest", best or level)
			p:SetAttribute("Ascension", rank or 0)
			p:SetAttribute("AscensionPoints", rank or 0)
			p.leaderstats.Money.Value = money or 0
			gacha.RefreshPoints(p)
			return p
		end
		local function state(p)
			return {
				level = p:GetAttribute("RebirthLevel"),
				money = p.leaderstats.Money.Value,
				rank = p:GetAttribute("Ascension"),
				points = p:GetAttribute("AscensionPoints"),
				best = p:GetAttribute("RebirthBest"),
			}
		end
		local function same(a, b)
			return a.level == b.level
				and a.money == b.money
				and a.rank == b.rank
				and a.points == b.points
				and a.best == b.best
		end
		-- every refusal answers false with the reason and changes nothing
		local function refused(label, p, reason, change, restore)
			change()
			local before = state(p)
			local accepted, message = service.Ascend(p)
			flag("ascend_refused_" .. label, accepted == false, tostring(accepted), "false")
			flag("ascend_refused_" .. label .. "_reason", message == reason, tostring(message), reason)
			flag("ascend_refused_" .. label .. "_changes_nothing", same(before, state(p)))
			restore()
		end
		local none = function() end
		local R = config.Reasons

		-- Eligibility: rebirth MAX_LEVEL and a rank below MAX_RANK (DD 4.52)
		refused("below_max_level", fresh(MAX - 1, 1e30), R.NotMax, none, none)
		refused("at_max_rank", fresh(MAX, 1e30, config.MAX_RANK, MAX), R.MaxRank, none, none)
		local p = fresh(MAX, 123456, 0, MAX)
		refused("unloaded", p, R.NotLoaded, function()
			p:SetAttribute("DataLoaded", false)
		end, function()
			p:SetAttribute("DataLoaded", true)
		end)
		refused("failed_load", p, R.NotLoaded, function()
			p:SetAttribute("DataFailed", true)
		end, function()
			p:SetAttribute("DataFailed", nil)
		end)
		refused("travelling", p, R.Travelling, function()
			p:SetAttribute("Travelling", true)
		end, function()
			p:SetAttribute("Travelling", nil)
		end)
		refused("auto_racing", p, R.AutoRacing, function()
			p:SetAttribute("AutoRacing", true)
		end, function()
			p:SetAttribute("AutoRacing", nil)
		end)

		-- The Ascend itself
		gacha.Grant(p, "leaf_medic")
		gacha.Grant(p, "leaf_copycat")
		gacha.Grant(p, "leaf_copycat") -- a copy
		gacha.Equip(p, "leaf_copycat")
		upgrades.Apply(p, { Upgrades = { "money_1" }, BestTrack = 7, TurboCount = 3 })
		p:SetAttribute("Gems", 4321)
		p:SetAttribute("MoneyEarned", 9000)
		p:SetAttribute("DuelWins", 5)
		p:SetAttribute("Checkpoint", 3)
		p:SetAttribute("SidekickPity", 17)
		gacha.RefreshPoints(p)
		local earnedBefore = gacha.EarnedPoints(p)
		local freeBefore = p:GetAttribute("StatPoints")
		local carsBefore = #gacha.Snapshot(p).Cars
		local accepted, rank = service.Ascend(p, "junk", 99, { Ascension = 10 }) -- arguments are ignored
		flag(
			"ascend_accepted_at_max_level",
			accepted == true and rank == 1,
			tostring(accepted) .. " " .. tostring(rank)
		)
		flag("ascend_resets_rebirth_level", p:GetAttribute("RebirthLevel") == 0, p:GetAttribute("RebirthLevel"), 0)
		flag("ascend_resets_money", p.leaderstats.Money.Value == 0, p.leaderstats.Money.Value, 0)
		flag("ascend_rank_plus_1", p:GetAttribute("Ascension") == 1, p:GetAttribute("Ascension"), 1)
		flag("ascend_points_plus_1", p:GetAttribute("AscensionPoints") == 1, p:GetAttribute("AscensionPoints"), 1)
		flag("ascend_keeps_rebirth_best", p:GetAttribute("RebirthBest") == MAX, p:GetAttribute("RebirthBest"), MAX)
		flag("ascend_keeps_characters", #gacha.Snapshot(p).Cars == carsBefore, #gacha.Snapshot(p).Cars, carsBefore)
		flag("ascend_keeps_copies", gacha.Copies(p, "leaf_copycat") == 1, gacha.Copies(p, "leaf_copycat"), 1)
		flag("ascend_keeps_team", p:GetAttribute("EquippedCharacter") == "leaf_copycat")
		local up = upgrades.Snapshot(p)
		flag("ascend_keeps_upgrades", table.find(up.Upgrades, "money_1") ~= nil and up.BestTrack == 7)
		flag("ascend_keeps_gems", p:GetAttribute("Gems") == 4321, p:GetAttribute("Gems"), 4321)
		flag("ascend_keeps_money_earned", p:GetAttribute("MoneyEarned") == 9000, p:GetAttribute("MoneyEarned"), 9000)
		flag("ascend_keeps_duel_wins", p:GetAttribute("DuelWins") == 5, p:GetAttribute("DuelWins"), 5)
		flag("ascend_keeps_checkpoint", p:GetAttribute("Checkpoint") == 3, p:GetAttribute("Checkpoint"), 3)
		flag("ascend_keeps_summon_pity", p:GetAttribute("SidekickPity") == 17, p:GetAttribute("SidekickPity"), 17)
		-- stat points come from RebirthBest (DD 4.52): none are lost
		flag("ascend_keeps_earned_points", gacha.EarnedPoints(p) == earnedBefore, gacha.EarnedPoints(p), earnedBefore)
		flag(
			"ascend_keeps_free_points",
			p:GetAttribute("StatPoints") == freeBefore,
			p:GetAttribute("StatPoints"),
			freeBefore
		)
		-- the rebirth Luck total follows the current level (1 at level 0); the rank's x2 is on top
		flag("ascend_luck_multi_current_level", p:GetAttribute("LuckMulti") == 1, p:GetAttribute("LuckMulti"), 1)
		flag("ascend_cruise_bonus_current_level", near(rebirthConfig.SpeedBonus(p:GetAttribute("RebirthLevel")), 0))

		-- Luck: x LUCK_PER_RANK ^ rank on the character-roll total, multiplicative (DD 4.52)
		local a, b = fresh(3, 0, 0, 3), fresh(3, 0, 2, 3)
		local la, lb = gacha.Luck(a), gacha.Luck(b)
		flag("luck_rank_2_is_x4", near(lb, la * 4), lb, la * 4)
		local c = fresh(3, 0, config.MAX_RANK, 3)
		flag("luck_max_rank_x1024", near(gacha.Luck(c), la * 1024), gacha.Luck(c), la * 1024)
		-- Luck only (DD 4.52): no cruise, never Money (rules audit 2026-12-09: judged on the real multipliers)
		flag(
			"rank_never_changes_cruise",
			near(gacha.CruiseFor(c, "starter"), gacha.CruiseFor(a, "starter")),
			gacha.CruiseFor(c, "starter"),
			gacha.CruiseFor(a, "starter")
		)
		flag(
			"rank_never_changes_money",
			near(gacha.MoneyMulti(c), gacha.MoneyMulti(a)),
			gacha.MoneyMulti(c),
			gacha.MoneyMulti(a)
		)

		-- The Rebirth panel's stat point tile (DD 4.14 "the points that rebirth gives"): with stat points from RebirthBest
		-- (DD 4.52), the next rebirth gives a point only past the best (RebirthConfig.NextPoints)
		local np = rebirthConfig.NextPoints
		flag(
			"next_rebirth_points",
			type(np) == "function"
				and np(0, 0) == rebirthConfig.POINTS_PER_REBIRTH
				and np(4, 4) == rebirthConfig.POINTS_PER_REBIRTH
				and np(0, MAX) == 0
				and np(MAX - 1, MAX) == 0
				and np(3, nil) == rebirthConfig.POINTS_PER_REBIRTH
		)

		-- Rebirth after Ascending: RebirthBest = max(best, level), never down
		local q = fresh(0, rebirthConfig.Requirements(0).Money, 1, MAX)
		local rebirthed = rebirth.Rebirth(q)
		flag("rebirth_after_ascend_ok", rebirthed == true)
		flag("rebirth_keeps_higher_best", q:GetAttribute("RebirthBest") == MAX, q:GetAttribute("RebirthBest"), MAX)
		local s = fresh(4, rebirthConfig.Requirements(4).Money, 0, 4)
		rebirth.Rebirth(s)
		flag("rebirth_raises_best", s:GetAttribute("RebirthBest") == 5, s:GetAttribute("RebirthBest"), 5)

		-- Readers of the rebirth level as an unlock use RebirthBest (DD 4.52)
		local asc = fresh(0, 0, 1, MAX)
		flag(
			"stat_points_from_best",
			gacha.EarnedPoints(asc) >= rebirthConfig.Points(MAX),
			gacha.EarnedPoints(asc),
			rebirthConfig.Points(MAX)
		)
		local travel = H.module(Server, "WorldTravel")
		local worldConfig = require(Shared.WorldConfig)
		if travel then
			H.patch(travel, "IsAdmin", function()
				return false, "no"
			end)
			H.patch(travel, "World1Best", function()
				return 99
			end)
			H.patch(worldConfig, "GATE_OPEN", true)
			local _, reason = travel.CanEnter(asc, 2)
			flag(
				"world2_gate_reads_best",
				reason ~= "Reach Rebirth " .. worldConfig.GATE_REBIRTH,
				tostring(reason),
				"not a rebirth refusal"
			)
			H.restoreAll()
		end
		local hub = H.module(Server, "HubPrompts")
		local decided = hub and hub.Decide(asc, "OpenSidekicks")
		flag("hub_prompt_reads_best", decided ~= nil and decided.Denied == nil, decided and tostring(decided.Denied))
		local sidekicks = H.module(Server, "SidekickService")
		if sidekicks then
			asc:SetAttribute("Gems", 0)
			local _, why = sidekicks.Summon(asc, 1)
			flag(
				"sidekick_unlock_reads_best",
				why ~= "Reach rebirth " .. require(Shared.SidekickConfig).UnlockRebirth,
				tostring(why)
			)
		end
		-- Summons never take the Ascension Luck (DD 4.52, 4.36): SidekickService reads neither the roll luck nor the rank
		local okSource, source = pcall(function()
			return Server.SidekickService.Source
		end)
		if okSource and type(source) == "string" and source ~= "" then
			flag(
				"summons_never_read_ascension_luck",
				string.find(source, "GachaService.Luck", 1, true) == nil
					and string.find(source, "Ascension", 1, true) == nil
					and string.find(source, ".Luck(", 1, true) == nil
			)
		else
			r.metrics.sidekick_source_unreadable = true -- Source reads only with plugin rights (offline: never)
		end
		-- and in behaviour (rules audit 2026-12-09): a real summon at rank 0 and at rank 10 hands the roll the same odds
		-- rows and nothing else (SidekickConfig.Roll captured; its result is the first row, so pity and the bag move alike)
		if sidekicks then
			local sidekickConfig = require(Shared.SidekickConfig)
			local seen = {}
			H.patch(sidekickConfig, "Roll", function(random, rows, extra)
				table.insert(seen, { rows = rows, extra = extra, random = typeof(random) })
				return rows[1]
			end)
			local function oddsFor(level)
				table.clear(seen)
				local summoner = fresh(MAX, 0, level, MAX)
				summoner:SetAttribute("Gems", 1e9)
				sidekicks.Summon(summoner, 1)
				return seen[1]
			end
			local low, high = oddsFor(0), oddsFor(config.MAX_RANK)
			H.restoreAll()
			flag(
				"summon_odds_same_at_any_rank",
				low ~= nil and high ~= nil and H.same(low.rows, high.rows) and low.extra == nil and high.extra == nil,
				low and high and "compared" or "no roll captured",
				"compared"
			)
		end
		local badgeConfig, awards = H.module(Shared, "BadgeConfig"), H.module(Server, "BadgeAwards")
		if badgeConfig and awards then
			local given = 0
			awards.SetAdapter({
				Has = function()
					return false
				end,
				Award = function()
					given += 1
					return true
				end,
			})
			awards.ResetSession()
			H.patch(badgeConfig.IDS, "Reborn", 9301)
			awards.JoinCheck(asc)
			local deadline = os.clock() + 2
			while given == 0 and os.clock() < deadline do
				task.wait(0.05)
			end
			flag("reborn_badge_reads_best", given >= 1, given, 1)
			H.restoreAll()
			awards.SetAdapter(nil)
			awards.ResetSession()
		end

		-- Admin: /setrebirth raises RebirthBest, never lowers it; /wipe resets the three
		local admin = H.module(Server, "AdminService")
		if admin then
			H.patch(admin, "IsAdmin", function()
				return true
			end)
			local t = fresh(2, 0, 0, 2)
			admin.Run(t, "/setrebirth 20")
			flag(
				"admin_setrebirth_raises_best",
				t:GetAttribute("RebirthBest") == MAX,
				t:GetAttribute("RebirthBest"),
				MAX
			)
			admin.Run(t, "/setrebirth 3")
			flag(
				"admin_setrebirth_keeps_best",
				t:GetAttribute("RebirthBest") == MAX,
				t:GetAttribute("RebirthBest"),
				MAX
			)
			t:SetAttribute("Ascension", 4)
			t:SetAttribute("AscensionPoints", 4)
			admin.Run(t, "/wipe")
			flag(
				"admin_wipe_resets_ascension",
				t:GetAttribute("RebirthBest") == 0
					and t:GetAttribute("Ascension") == 0
					and t:GetAttribute("AscensionPoints") == 0
			)
			H.restoreAll()
		end

		-- Remote guard: a second request inside the cooldown is refused and changes nothing
		service.REMOTE_COOLDOWN = 5
		local g = fresh(MAX, 1e6, 0, MAX)
		local first = service.Ascend(g)
		g:SetAttribute("RebirthLevel", MAX) -- eligible again at once
		local before = state(g)
		local second, why = service.Ascend(g)
		flag("remote_rate_limited", first == true and second == false and why == R.Wait, tostring(why), R.Wait)
		flag("remote_rate_limited_changes_nothing", same(before, state(g)))
		service.REMOTE_COOLDOWN = 0
		-- ten fast calls at max rank never pass MAX_RANK
		local spam = fresh(MAX, 1e6, config.MAX_RANK - 1, MAX)
		for _ = 1, 10 do
			spam:SetAttribute("RebirthLevel", MAX)
			service.Ascend(spam)
		end
		flag(
			"spam_capped_at_max_rank",
			spam:GetAttribute("Ascension") == config.MAX_RANK,
			spam:GetAttribute("Ascension"),
			config.MAX_RANK
		)

		-- Save: the three keys round-trip; old saves get RebirthBest = RebirthLevel; junk is cleaned
		local clone = Server.PlayerData:Clone()
		clone.Name, clone.Parent = "ServerTestAscensionData", Server
		table.insert(cleanup, clone)
		local saveData = require(clone)
		local store = H.store()
		saveData.SetStore(store)
		local function join(saved)
			nextId -= 1
			store.data[saveData.KeyFor(nextId)] = saved
			local pl = H.player(cleanup, nextId)
			saveData.Load(pl, nextId)
			return pl, nextId
		end
		local old = join({ Version = 19, RebirthLevel = 7, StatAlloc = { Luck = 0 } })
		flag("old_save_best_is_level", old:GetAttribute("RebirthBest") == 7, old:GetAttribute("RebirthBest"), 7)
		flag("old_save_rank_0", old:GetAttribute("Ascension") == 0, old:GetAttribute("Ascension"), 0)
		flag("old_save_points_0", old:GetAttribute("AscensionPoints") == 0, old:GetAttribute("AscensionPoints"), 0)
		local cur, curId = join({
			Version = 20,
			RebirthLevel = 2,
			RebirthBest = MAX,
			Ascension = 3,
			AscensionPoints = 2,
			StatAlloc = { Luck = rebirthConfig.Points(MAX) },
		})
		flag("load_rank", cur:GetAttribute("Ascension") == 3, cur:GetAttribute("Ascension"), 3)
		flag("load_points", cur:GetAttribute("AscensionPoints") == 2, cur:GetAttribute("AscensionPoints"), 2)
		flag("load_best", cur:GetAttribute("RebirthBest") == MAX, cur:GetAttribute("RebirthBest"), MAX)
		local alloc = gacha.Snapshot(cur).StatAlloc
		flag(
			"load_keeps_alloc_from_best",
			alloc and alloc.Luck == rebirthConfig.Points(MAX),
			alloc and alloc.Luck,
			rebirthConfig.Points(MAX)
		)
		saveData.Save(cur, curId)
		local record = store.data[saveData.KeyFor(curId)] or {}
		flag("save_version_22", record.Version == 22, record.Version, 22) -- 22: AudioSettings (DD 4.58); 21: AscensionPerks
		flag(
			"save_writes_three_keys",
			record.Ascension == 3 and record.AscensionPoints == 2 and record.RebirthBest == MAX,
			tostring(record.Ascension) .. " " .. tostring(record.AscensionPoints) .. " " .. tostring(record.RebirthBest)
		)
		local junk = join({ Version = 20, RebirthLevel = 4, RebirthBest = -9, Ascension = 99, AscensionPoints = "x" })
		flag("junk_best_at_least_level", junk:GetAttribute("RebirthBest") == 4, junk:GetAttribute("RebirthBest"), 4)
		flag(
			"junk_rank_capped",
			junk:GetAttribute("Ascension") == config.MAX_RANK,
			junk:GetAttribute("Ascension"),
			config.MAX_RANK
		)
		flag("junk_points_0", junk:GetAttribute("AscensionPoints") == 0, junk:GetAttribute("AscensionPoints"), 0)

		-- Shared across worlds like Rebirth (DD 4.52 as amended 2026-12-09): none of the three is a per-world key
		local perWorld = {}
		for _, key in require(Shared.WorldConfig).PROGRESS_KEYS do
			perWorld[key] = true
		end
		flag("keys_shared_across_worlds", not (perWorld.Ascension or perWorld.AscensionPoints or perWorld.RebirthBest))

		-- Board: HIGHEST ASCENSION, store LB_Ascension_v1 (DD 4.52), written and read, no hub sign until placed
		local lbConfig = require(Shared.LeaderboardConfig)
		local row = nil
		for _, board in lbConfig.Boards do
			if board.Id == "Ascension" then
				row = board
			end
		end
		flag(
			"board_ascension_config",
			row ~= nil and row.Title == "HIGHEST ASCENSION" and row.Store == "LB_Ascension_v1",
			row and (tostring(row.Title) .. " " .. tostring(row.Store)) or "missing"
		)
		flag("board_ascension_live", table.find(lbConfig.LIVE_BOARDS, "Ascension") ~= nil)
		local board = H.module(Server, "LeaderboardService")
		local scores = board and board.Scores(cur)
		flag("board_ascension_score_is_rank", scores ~= nil and scores.Ascension == 3, scores and scores.Ascension, 3)
	end, debug.traceback)
	flag("ascension_ran", ok, ok and 1 or tostring(err), 1)
	service.REMOTE_COOLDOWN = oldCooldown
	H.restoreAll()
	for _, item in cleanup do
		pcall(function()
			item:Destroy()
		end)
	end
	return r
end

return Tests
