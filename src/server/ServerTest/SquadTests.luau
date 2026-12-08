--!nonstrict
-- BRIEF: design doc 4.50 Squad Bonus; docs/SQUAD_BONUS_SPEC.md. Scenario `squad`, both worlds.
-- Numbers are the docs' values, written here as literals. Never loosen a limit to make one pass.
-- Fake players are Folders; the friend check and the player list are SquadService seams, put back even after an error.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local H = require(script.Parent.AcceptanceSupport)
local Server = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")

local GachaConfig = require(Shared.GachaConfig)
local GachaService = require(Server.GachaService)
local PassService = require(Server.PassService)

local TOL = 1e-9
local Tests = {}

local function near(a, b)
	return type(a) == "number" and type(b) == "number" and a == a and math.abs(a - b) <= TOL * math.max(1, math.abs(b))
end

function Tests.squad()
	local r, flag = H.report("squad")
	local cleanup = {}
	local SquadService, WeatherService
	local weatherBefore
	local ok, err = pcall(function()
		-- Config (DD 4.50: FRIEND_LUCK 0.1, FRIEND_CAP 3, placeholders)
		flag("squad_friend_luck_0_1", GachaConfig.FRIEND_LUCK == 0.1, GachaConfig.FRIEND_LUCK, 0.1)
		flag("squad_friend_cap_3", GachaConfig.FRIEND_CAP == 3, GachaConfig.FRIEND_CAP, 3)
		local squadLuck = GachaConfig.SquadLuck
		flag("squad_luck_fn", type(squadLuck) == "function")
		for _, row in { { 0, 0 }, { 1, 0.1 }, { 2, 0.2 }, { 3, 0.3 }, { 5, 0.3 } } do
			local got = squadLuck and squadLuck(row[1])
			flag("squad_luck_" .. row[1] .. "_friends", near(got, row[2]), got, row[2])
		end
		for name, bad in { nan = 0 / 0, negative = -2, text = "3", inf = math.huge } do
			local got = squadLuck and squadLuck(bad)
			-- math.huge friends is still "at most 3": the cap, never more
			local want = name == "inf" and 0.3 or 0
			flag("squad_luck_clean_" .. name, near(got, want), got, want)
		end

		local gotNil = squadLuck and squadLuck(nil)
		flag("squad_luck_clean_nil", near(gotNil, 0), gotNil, 0)

		SquadService = require(Server.SquadService)
		WeatherService = require(Server.WeatherService)
		weatherBefore = WeatherService.Current()
		flag("squad_refresh_60", SquadService.REFRESH_SECONDS == 60, SquadService.REFRESH_SECONDS, 60)

		-- A world of fake players: `friends` holds "a|b" pairs, `broken` pairs whose check errors.
		local everyone, friends, broken, asked = {}, {}, {}, 0
		local function key(a, b)
			return a.Name < b.Name and a.Name .. "|" .. b.Name or b.Name .. "|" .. a.Name
		end
		SquadService.SetPlayerList(function()
			return table.clone(everyone)
		end)
		SquadService.SetFriendCheck(function(a, b)
			asked += 1
			if broken[key(a, b)] then
				error("IsFriendsWith: HTTP 500")
			end
			return friends[key(a, b)] == true
		end)
		SquadService.Reset()
		local n = 0
		local function join(policyAllowed)
			n += 1
			local p = Instance.new("Folder")
			p.Name = string.format("SquadTest%02d", n)
			p:SetAttribute("UserId", 990500000 + n)
			if policyAllowed then
				p:SetAttribute("PaidRandomRestricted", false)
			end
			p.Parent = Workspace
			table.insert(cleanup, p)
			GachaService.Setup(p)
			PassService.Setup(p)
			table.insert(everyone, p)
			SquadService.OnAdded(p)
			return p
		end
		local function leave(p)
			-- Roblox still lists the leaving player during PlayerRemoving: it stays in the list while OnRemoving runs
			SquadService.OnRemoving(p)
			table.remove(everyone, table.find(everyone, p))
		end
		local function friendsOf(p)
			return p:GetAttribute("SquadFriends")
		end

		-- Alone: 0, set at join
		local me = join(true)
		flag("squad_alone_zero", friendsOf(me) == 0, friendsOf(me), 0)
		local base = GachaService.Luck(me)
		flag("squad_alone_luck_1", near(base, 1), base, 1)

		-- Non-friends never count
		local strangers = { join(), join() }
		flag("squad_non_friends_zero", friendsOf(me) == 0, friendsOf(me), 0)
		flag("squad_non_friends_luck_unchanged", near(GachaService.Luck(me), base), GachaService.Luck(me), base)
		flag("squad_stranger_zero", friendsOf(strangers[1]) == 0, friendsOf(strangers[1]), 0)

		-- 1, 3 and 5 friends: +10%, +30%, +30% (capped); a friend joining recounts the players already here
		local function friendJoins()
			-- befriend `me` by the name the next joiner gets, so its own join already counts the pair
			friends[(function(a, b)
				return a < b and a .. "|" .. b or b .. "|" .. a
			end)(me.Name, string.format("SquadTest%02d", n + 1))] =
				true
			return join()
		end
		local mine = { friendJoins() }
		flag("squad_one_friend", friendsOf(me) == 1, friendsOf(me), 1)
		flag("squad_one_friend_luck_1_1", near(GachaService.Luck(me) / base, 1.1), GachaService.Luck(me) / base, 1.1)
		flag("squad_friend_sees_me", friendsOf(mine[1]) == 1, friendsOf(mine[1]), 1)
		flag("squad_stranger_still_zero", friendsOf(strangers[1]) == 0, friendsOf(strangers[1]), 0)
		table.insert(mine, friendJoins())
		table.insert(mine, friendJoins())
		flag("squad_three_friends", friendsOf(me) == 3, friendsOf(me), 3)
		flag("squad_three_luck_1_3", near(GachaService.Luck(me) / base, 1.3), GachaService.Luck(me) / base, 1.3)
		table.insert(mine, friendJoins())
		table.insert(mine, friendJoins())
		flag("squad_five_capped_3", friendsOf(me) == 3, friendsOf(me), 3)
		flag("squad_five_luck_1_3", near(GachaService.Luck(me) / base, 1.3), GachaService.Luck(me) / base, 1.3)
		local five = SquadService.Count(me)
		flag("squad_count_uncapped_5", five == 5, five, 5)

		-- Friends leaving lower the count (the leaving player is never counted, though still listed)
		leave(table.remove(mine))
		leave(table.remove(mine))
		flag("squad_four_left_three", friendsOf(me) == 3, friendsOf(me), 3)
		leave(table.remove(mine))
		flag("squad_leave_lowers_to_2", friendsOf(me) == 2, friendsOf(me), 2)
		flag("squad_two_luck_1_2", near(GachaService.Luck(me) / base, 1.2), GachaService.Luck(me) / base, 1.2)

		-- Cache: a second recount asks nothing new for pairs already answered
		local before = asked
		SquadService.Recount(me)
		flag("squad_cache_no_new_checks", asked == before, asked - before, 0)
		flag("squad_recount_same", friendsOf(me) == 2, friendsOf(me), 2)

		-- An IsFriendsWith error counts as not a friend, and is asked again later (not cached)
		local flaky = friendJoins()
		SquadService.Reset() -- forget the answers so the next count asks again
		broken[key(me, flaky)] = true
		SquadService.Recount(me)
		flag("squad_error_not_friend", friendsOf(me) == 2, friendsOf(me), 2)
		broken[key(me, flaky)] = nil
		SquadService.Recount(me)
		flag("squad_error_not_cached", friendsOf(me) == 3, friendsOf(me), 3)
		leave(flaky)
		flag("squad_flaky_left", friendsOf(me) == 2, friendsOf(me), 2)

		-- A throwing check for every pair: nobody counts, nothing errors
		SquadService.SetFriendCheck(function()
			error("IsFriendsWith down")
		end)
		SquadService.Reset()
		local okDown = pcall(SquadService.Recount, me)
		flag("squad_all_errors_no_throw", okDown)
		flag("squad_all_errors_zero", friendsOf(me) == 0, friendsOf(me), 0)
		SquadService.SetFriendCheck(function(a, b)
			return friends[key(a, b)] == true
		end)
		SquadService.Recount(me)
		flag("squad_back_after_errors", friendsOf(me) == 2, friendsOf(me), 2)

		-- Luck only: cruise and Money do not move with the bonus (DD 4.50; 4.13)
		local cruise1, money1 = GachaService.Cruise(me), GachaService.MoneyMulti(me)
		me:SetAttribute("SquadFriends", 0)
		flag("squad_cruise_unchanged", near(GachaService.Cruise(me), cruise1), GachaService.Cruise(me), cruise1)
		flag("squad_money_unchanged", near(GachaService.MoneyMulti(me), money1), GachaService.MoneyMulti(me), money1)
		me:SetAttribute("SquadFriends", 2)

		-- Summons untouched (DD 4.36): the Gem cost and the summon roll read nothing from it
		local Sidekicks = require(Server.SidekickService)
		local function summonRead(friendCount)
			me:SetAttribute("SquadFriends", friendCount)
			local rng = Random.new(4242)
			local rolls = {}
			for i = 1, 20 do
				local row = Sidekicks.Roll(rng)
				rolls[i] = type(row) == "table" and (row.Id or row.Rarity) or tostring(row)
			end
			return Sidekicks.CostFor(me, 1), Sidekicks.CostFor(me, 10), table.concat(rolls, ",")
		end
		local c1, c10, rolls0 = summonRead(0)
		local d1, d10, rolls3 = summonRead(3)
		flag("squad_summon_cost_1_unchanged", c1 == d1, d1, c1)
		flag("squad_summon_cost_10_unchanged", c10 == d10, d10, c10)
		flag("squad_summon_rolls_unchanged", rolls0 == rolls3)
		me:SetAttribute("SquadFriends", 2)

		-- Stacks like VIP's additive part: with rebirth, a Luck potion and Rain, Squad x1 reads exactly as VIP does,
		-- and Squad x1 over none is (1 + 0.1) / 1 under the same multipliers
		local function stacked(name, vip, squad)
			local p = Instance.new("Folder")
			p.Name = "SquadStack" .. name
			p:SetAttribute("PaidRandomRestricted", false)
			p.Parent = Workspace
			table.insert(cleanup, p)
			GachaService.Setup(p)
			PassService.Setup(p)
			p:SetAttribute("RebirthLevel", 3)
			p:SetAttribute("BoostUntil_LuckII", os.time() + 600)
			if vip then
				p:SetAttribute("Pass_vip", true)
			end
			p:SetAttribute("SquadFriends", squad)
			return GachaService.Luck(p)
		end
		WeatherService.SetEvent("rain")
		local none, vipOnly, squadOne, both =
			stacked("None", false, 0), stacked("Vip", true, 0), stacked("Squad", false, 1), stacked("Both", true, 1)
		flag("squad_stack_multipliers_live", none > 1.5 * 2 - TOL, none, 3) -- rebirth 3 x potion x1.5 x rain x2
		flag("squad_stack_equals_vip", near(squadOne, vipOnly), squadOne, vipOnly)
		flag("squad_stack_ratio_1_1", near(squadOne / none, 1.1), squadOne / none, 1.1)
		flag("squad_stack_with_vip_1_2", near(both / none, 1.2), both / none, 1.2)
		local three = stacked("Three", false, 3)
		flag("squad_stack_three_1_3", near(three / none, 1.3), three / none, 1.3)

		-- Not paid luck: a player whose policy restricts paid random items still gets it (spec Q2, conservative build)
		local restricted = Instance.new("Folder")
		restricted.Name = "SquadRestricted"
		restricted.Parent = Workspace
		table.insert(cleanup, restricted)
		GachaService.Setup(restricted)
		PassService.Setup(restricted)
		local plain = GachaService.Luck(restricted)
		restricted:SetAttribute("SquadFriends", 1)
		flag(
			"squad_restricted_still_gets",
			near(GachaService.Luck(restricted) / plain, 1.1),
			GachaService.Luck(restricted) / plain,
			1.1
		)

		-- A forged or broken attribute value never gives more than the cap
		restricted:SetAttribute("SquadFriends", 99)
		flag(
			"squad_attr_capped_in_luck",
			near(GachaService.Luck(restricted) / plain, 1.3),
			GachaService.Luck(restricted) / plain,
			1.3
		)

		-- Nothing is saved (DD 4.50)
		local gachaSave = GachaService.Snapshot(me)
		local saved = false
		for k in gachaSave do
			saved = saved or tostring(k):find("Squad") ~= nil
		end
		flag("squad_not_in_gacha_save", not saved)

		-- A player leaving cleans their own cache rows and is not recounted
		for _, p in table.clone(everyone) do
			leave(p)
		end
		flag("squad_all_left_ok", #everyone == 0)
	end)
	if SquadService then
		SquadService.SetFriendCheck(nil)
		SquadService.SetPlayerList(nil)
		SquadService.Reset()
	end
	if WeatherService then
		WeatherService.SetEvent(weatherBefore or "")
	end
	for _, p in cleanup do
		p:Destroy()
	end
	flag("squad_no_error", ok, ok and 1 or tostring(err))
	return r
end

return Tests
