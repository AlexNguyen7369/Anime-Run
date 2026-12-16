--!nonstrict
-- BRIEF: design doc 7 "Analytics" (owner 2026-12-09), docs/ANALYTICS_SPEC.md. The server sends Roblox AnalyticsService
-- events: the onboarding funnel (each step once per player), an economy event for every Money and Gems source and sink
-- (the amount paid or taken, the right currency, transaction type and item, the balance after), and three custom events
-- (panel opened through a rate-limited, server-validated remote; boss event entered; duel started). Events never block or
-- fail a game action: with an AnalyticsService that errors on every call, every action here still goes through.
-- Every Roblox call goes through an injected fake adapter (AnalyticsEvents.SetAdapter): never the real AnalyticsService.
-- Offline: FRAMES=1 lune run tools/lune/server_scenarios <1|2> Scenarios.analytics
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Server = script.Parent.Parent
local Tests = {}

local UID = 77300000

-- A fake AnalyticsService: records every call in order. `fail`: every call errors.
local function fakeAdapter()
	local fake = { calls = {}, fail = false }
	local function record(kind, row)
		if fake.fail then
			error("fake AnalyticsService failed")
		end
		row.kind = kind
		table.insert(fake.calls, row)
	end
	function fake.Economy(player, flow, currency, amount, ending, transactionType, itemSku, fields)
		record("Economy", {
			player = player,
			flow = flow,
			currency = currency,
			amount = amount,
			ending = ending,
			type = transactionType,
			sku = itemSku,
			fields = fields,
		})
	end
	function fake.Onboarding(player, step, stepName, fields)
		record("Onboarding", { player = player, step = step, name = stepName, fields = fields })
	end
	function fake.Custom(player, eventName, value, fields)
		record("Custom", { player = player, name = eventName, value = value, fields = fields })
	end
	-- The calls for `player` of `kind` matching `where` (a table of field = value)
	function fake.find(player, kind, where)
		local out = {}
		for _, row in fake.calls do
			if row.player == player and row.kind == kind then
				local match = true
				for key, value in where or {} do
					if row[key] ~= value then
						match = false
					end
				end
				if match then
					table.insert(out, row)
				end
			end
		end
		return out
	end
	-- The steps sent for `player`, in order; without step 1 ("Joined", sent at a brand new save's load) unless `all`
	function fake.steps(player, all)
		local out = {}
		for _, row in fake.find(player, "Onboarding") do
			if all or row.step ~= 1 then
				table.insert(out, row.step)
			end
		end
		return out
	end
	return fake
end

function Tests.analytics()
	local r, flag = H.report("analytics")
	local A = H.module(Server, "AnalyticsEvents")
	local api = A ~= nil
		and type(A.SetAdapter) == "function"
		and type(A.Source) == "function"
		and type(A.Sink) == "function"
		and type(A.Flush) == "function"
		and type(A.Step) == "function"
		and type(A.PanelOpened) == "function"
		and type(A.BossEventEntered) == "function"
		and type(A.DuelStarted) == "function"
		and type(A.Rebirthed) == "function"
		and type(A.Ascended) == "function"
		and type(A.Start) == "function"
	flag("analytics_api_exists", api == true)
	if not api then
		return r
	end
	local world = require(Shared.WorldConfig).Id

	-- The guide's limits: at most 10 currencies, 100 custom event names, 100 funnel steps, 3 custom fields
	flag("two_currencies", A.MONEY == "Money" and A.GEMS == "Gems")
	flag("steps_11", #A.STEPS == 11, #A.STEPS, 11) -- 9-11: owner 2026-12-16 (docs/ANALYTICS_SPEC.md section 2)
	local names = {}
	for _, name in A.STEPS do
		names[name] = true
	end
	for _, name in
		{
			"Joined",
			"Starter Picked",
			"First Roll",
			"First Race",
			"First Race Won",
			"First Sidekick",
			"First Rebirth",
			"First Ascension",
			"Team Full",
			"First Loss",
			"First Upgrade",
		}
	do
		flag("step_named_" .. name, names[name] == true)
	end
	-- step numbers never change meaning: the new steps are appended
	flag("step_9_team_full", A.STEPS[9] == "Team Full", A.STEPS[9])
	flag("step_10_first_loss", A.STEPS[10] == "First Loss", A.STEPS[10])
	flag("step_11_first_upgrade", A.STEPS[11] == "First Upgrade", A.STEPS[11])
	local panels = 0
	for _ in A.PANELS do
		panels += 1
	end
	flag("panel_list_bounded", panels > 0 and panels <= 50, panels, 50)

	local cleanup, runs = {}, {}
	local fake = fakeAdapter()
	local saved = {}
	local function keep(tbl, key, value)
		saved[#saved + 1] = { tbl, key, tbl[key] }
		tbl[key] = value
	end
	local ok, err = xpcall(function()
		A.SetAdapter(fake)
		A.ResetSession()
		local clockNow = 1000
		A.SetClock(function()
			return clockNow
		end)

		local gacha, money = require(Server.GachaService), require(Server.MoneyService)
		local catalog = require(Shared.CharacterCatalog)
		local BigMoney = require(Shared.BigMoney)
		local module = Server.PlayerData:Clone()
		module.Name, module.Parent = "ServerTestAnalyticsData", Server
		table.insert(cleanup, module)
		local data = require(module)
		local store = H.store()
		data.SetStore(store)
		local nextId = UID
		local function loaded(save)
			nextId += 1
			store.data[data.KeyFor(nextId)] = save
			local p = H.player(cleanup, nextId)
			data.Load(p, nextId)
			return p, nextId
		end
		local function cash(p)
			return p.leaderstats.Money.Value
		end
		local function setCash(p, value)
			if BigMoney.LIVE then
				money.Adjust(p, value - cash(p))
			else
				p.leaderstats.Money.Value = value
			end
		end
		local function gems(p)
			return p:GetAttribute("Gems") or 0
		end
		local function setGems(p, value)
			p:SetAttribute("Gems", value)
			if BigMoney.LIVE then
				money.ApplySave(p, { Gems = value })
			end
		end
		-- One economy call for `p` matching `where`: its row, or nil (and the count)
		local function one(p, where)
			local rows = fake.find(p, "Economy", where)
			return #rows == 1 and rows[1] or nil, #rows
		end

		-- 1. The module alone ---------------------------------------------------------------------------------------------
		local p1 = loaded(nil)
		setCash(p1, 500)
		A.Source(p1, A.MONEY, 120, A.T.Gameplay, "Test")
		local row, n = one(p1, { flow = "Source", currency = "Money", sku = "Test" })
		flag("source_once", n == 1, n, 1)
		flag("source_amount", row ~= nil and row.amount == 120, row and row.amount, 120)
		flag("source_type", row ~= nil and row.type == "Gameplay")
		flag("source_ending_balance", row ~= nil and row.ending == cash(p1), row and row.ending, cash(p1))
		setGems(p1, 40)
		A.Sink(p1, A.GEMS, 15, A.T.Shop, "TestSink")
		row, n = one(p1, { flow = "Sink", currency = "Gems", sku = "TestSink" })
		flag("sink_once_positive", n == 1 and row.amount == 15 and row.ending == 40, row and row.amount, 15)
		local before = #fake.calls
		for _, bad in { 0, -5, 0 / 0, math.huge, "12", nil } do
			A.Source(p1, A.MONEY, bad, A.T.Gameplay, "Bad")
		end
		A.Source(p1, "Coins", 5, A.T.Gameplay, "Bad")
		A.Source("not a player", A.MONEY, 5, A.T.Gameplay, "Bad")
		flag("bad_amounts_ignored", #fake.calls == before, #fake.calls - before, 0)
		-- batched: summed, nothing sent until the flush, then one event with the sum and the balance then
		A.Source(p1, A.MONEY, 10, A.T.Gameplay, "Batch", true)
		A.Source(p1, A.MONEY, 15, A.T.Gameplay, "Batch", true)
		flag("batch_waits", #fake.find(p1, "Economy", { sku = "Batch" }) == 0)
		setCash(p1, 777)
		A.Flush(p1)
		row, n = one(p1, { sku = "Batch" })
		flag("batch_sends_sum_once", n == 1 and row.amount == 25, row and row.amount, 25)
		flag("batch_balance_at_flush", row ~= nil and row.ending == 777, row and row.ending, 777)
		A.Flush(p1)
		flag("flush_twice_sends_once", #fake.find(p1, "Economy", { sku = "Batch" }) == 1)
		-- funnel steps: once each per player; unknown names ignored
		A.Step(p1, "First Roll")
		A.Step(p1, "First Roll")
		A.Step(p1, "No Such Step")
		local steps = fake.steps(p1)
		flag("step_once", #steps == 1 and steps[1] == 3, #steps, 1)
		local p1b = loaded(nil)
		A.Step(p1b, "First Roll")
		flag("step_per_player", #fake.steps(p1b) == 1)

		-- 2. A failing AnalyticsService never throws and never stops an action ---------------------------------------------
		fake.fail = true
		local threw = false
		for _, call in
			{
				function()
					A.Source(p1, A.MONEY, 1, A.T.Gameplay, "Fail")
				end,
				function()
					A.Sink(p1, A.GEMS, 1, A.T.Shop, "Fail")
				end,
				function()
					A.Step(p1b, "First Race")
				end,
				function()
					A.BossEventEntered(p1, "big_raga")
				end,
				function()
					A.DuelStarted(p1, 1)
				end,
				function()
					A.Rebirthed(p1, 1, 10)
				end,
				function()
					A.Ascended(p1, 1, 10)
				end,
				function()
					A.Source(p1, A.MONEY, 1, A.T.Gameplay, "FailBatch", true)
					A.Flush(p1)
				end,
			}
		do
			if not pcall(call) then
				threw = true
			end
		end
		flag("failing_service_never_throws", not threw)
		-- a real action with the failing service: a spare sale still pays and still sells
		local seller = loaded(nil)
		local spareId = nil
		for _, spec in catalog.All() do
			if spec.Rollable and require(Shared.BagConfig).SELL_PRICE[spec.Rarity] then
				spareId = spec.Id
				break
			end
		end
		gacha.Grant(seller, spareId)
		gacha.Grant(seller, spareId)
		local cashBefore = cash(seller)
		local sold = gacha.SellSpares(seller, spareId)
		flag("failing_service_action_goes_through", sold == true and cash(seller) > cashBefore)
		flag("failing_service_sends_nothing", #fake.find(seller, "Economy") == 0)
		fake.fail = false

		-- 3. Panel opened: guarded and rate-limited -------------------------------------------------------------------------
		local viewer = loaded(nil)
		local loading = H.player(cleanup, UID - 1) -- no save loaded
		flag("panel_loading_refused", A.PanelOpened(loading, "Shop") == false)
		flag("panel_unknown_refused", A.PanelOpened(viewer, "Hacked") == false)
		for _, junk in { nil, 5, {}, true, string.rep("x", 10000), 0 / 0 } do
			flag("panel_junk_refused_" .. typeof(junk), A.PanelOpened(viewer, junk) == false)
		end
		flag("panel_known_sent", A.PanelOpened(viewer, "Shop") == true)
		local shop = fake.find(viewer, "Custom", { name = "PanelOpened" })
		flag(
			"panel_event_shape",
			#shop == 1 and shop[1].value == 1 and shop[1].fields and shop[1].fields[1] == "Panel - Shop"
		)
		flag("panel_repeat_refused", A.PanelOpened(viewer, "Shop") == false)
		clockNow += A.PANEL_REPEAT
		flag("panel_repeat_after_wait", A.PanelOpened(viewer, "Shop") == true)
		local list = {}
		for name in A.PANELS do
			if name ~= "Shop" then
				table.insert(list, name)
			end
		end
		table.sort(list)
		local accepted = 2
		for _, name in list do
			if A.PanelOpened(viewer, name) then
				accepted += 1
			end
		end
		flag("panel_per_minute_cap", accepted == A.PANEL_PER_MINUTE, accepted, A.PANEL_PER_MINUTE)
		clockNow += 61
		flag("panel_cap_resets", A.PanelOpened(viewer, list[1]) == true)
		-- the remote: Start creates Remotes.PanelOpened with a handler that goes through the same guard
		A.Start()
		local remote = ReplicatedStorage.Remotes:FindFirstChild(A.PANEL_REMOTE)
		flag("panel_remote_exists", remote ~= nil and remote:IsA("RemoteEvent"))
		local handlers = {}
		pcall(function()
			for _, connection in remote.OnServerEvent.List do
				table.insert(handlers, connection.Fn)
			end
		end)
		if #handlers > 0 then
			local remoteViewer = loaded(nil)
			handlers[1](remoteViewer, "Hacked")
			handlers[1](remoteViewer, "Market")
			handlers[1](remoteViewer, "Market")
			local got = fake.find(remoteViewer, "Custom", { name = "PanelOpened" })
			flag("panel_remote_guarded", #got == 1, #got, 1)
		else
			r.metrics.panel_remote_handler = "not read (Studio can not read a remote's connections)"
		end

		-- 4. Wiring: every source and sink through the real services, once, with the right amount and type ---------------
		-- Spare sales (Money source, Shop)
		local seller2 = loaded(nil)
		local price = require(Shared.BagConfig).SELL_PRICE[catalog.Get(spareId).Rarity]
		gacha.Grant(seller2, spareId)
		gacha.Grant(seller2, spareId)
		gacha.Grant(seller2, spareId)
		local c0 = cash(seller2)
		gacha.SellSpares(seller2, spareId, 1)
		row, n = one(seller2, { sku = "SellSpares" })
		flag("sell_spares_once", n == 1, n, 1)
		flag("sell_spares_amount", row ~= nil and row.amount == price, row and row.amount, price)
		flag(
			"sell_spares_shape",
			row ~= nil and row.flow == "Source" and row.currency == "Money" and row.type == "Shop"
		)
		flag("sell_spares_balance", row ~= nil and row.ending == cash(seller2) and cash(seller2) == c0 + price)
		gacha.SellSparesMany(seller2, { spareId })
		local rows = fake.find(seller2, "Economy", { sku = "SellSpares" })
		flag("sell_many_once_more", #rows == 2 and rows[2].amount == price, #rows, 2)

		-- Rolls: the first roll is step 3, once; a roll auto sell takes is a batched Money source
		local GachaConfig = require(Shared.GachaConfig)
		local roller = loaded(nil)
		local oldRoll = H.patch(GachaConfig, "Roll", function()
			return spareId
		end)
		roller:SetAttribute("AutoSell", false)
		gacha.Roll(roller)
		gacha.Roll(roller)
		local rollSteps = fake.steps(roller)
		flag("first_roll_step_once", #rollSteps == 1 and rollSteps[1] == 3, #rollSteps, 1)
		local autoSeller = loaded(nil)
		autoSeller:SetAttribute("AutoSell", true)
		autoSeller:SetAttribute("AutoSellChance", 1e9) -- everything sells
		local a0 = cash(autoSeller)
		gacha.Roll(autoSeller)
		gacha.Roll(autoSeller)
		local paidBySales = cash(autoSeller) - a0
		flag("auto_sell_waits_for_flush", #fake.find(autoSeller, "Economy", { sku = "AutoSell" }) == 0)
		A.Flush(autoSeller)
		row, n = one(autoSeller, { sku = "AutoSell" })
		flag("auto_sell_summed_once", n == 1 and paidBySales > 0, n, 1)
		flag("auto_sell_amount", row ~= nil and row.amount == paidBySales, row and row.amount, paidBySales)
		flag("auto_sell_shape", row ~= nil and row.flow == "Source" and row.currency == "Money" and row.type == "Shop")
		GachaConfig.Roll = oldRoll

		-- Starter: a brand new World 1 save is step 1, the pick step 2 (World 2 never asks for a starter)
		local newbie = loaded(nil)
		if world == 1 then
			local newSteps = fake.steps(newbie, true)
			flag("new_save_joined_step", #newSteps == 1 and newSteps[1] == 1, #newSteps, 1)
			gacha.PickStarter(newbie, catalog.STARTER_PICKS[1])
			gacha.PickStarter(newbie, catalog.STARTER_PICKS[1])
			local after = fake.steps(newbie, true)
			flag("starter_step_once", #after == 2 and after[2] == 2, #after, 2)
			local veteran = loaded({ Version = 19, Rolls = 50, Cars = { spareId } })
			flag("old_save_no_joined_step", #fake.steps(veteran, true) == 0, #fake.steps(veteran, true), 0)
		else
			flag("world2_no_joined_step", #fake.steps(newbie, true) == 0, #fake.steps(newbie, true), 0)
		end

		-- Market aura (Money sink, Shop, item = kind:id)
		local MarketConfig = require(Shared.MarketConfig)
		local market = require(Server.MarketService)
		keep(market, "REMOTE_COOLDOWN", 0)
		local aura = MarketConfig.Items.Aura[1]
		local buyer = loaded(nil)
		setCash(buyer, aura.Price + 5)
		local bought = market.Purchase(buyer, "Aura", aura.Id)
		row, n = one(buyer, { flow = "Sink" })
		flag("market_bought", bought == true)
		flag("market_sink_once", n == 1, n, 1)
		flag(
			"market_sink_shape",
			row ~= nil
				and row.amount == aura.Price
				and row.currency == "Money"
				and row.type == "Shop"
				and row.sku == "Aura:" .. aura.Id
				and row.ending == 5
		)
		market.Purchase(buyer, "Aura", aura.Id) -- refused: short of Money
		flag("market_refused_not_logged", #fake.find(buyer, "Economy", { flow = "Sink" }) == 1)

		-- Potion (Money sink, Shop, item = potion id)
		local boosts = require(Server.BoostService)
		keep(boosts, "REMOTE_COOLDOWN", 0)
		local potion = MarketConfig.Items.Potion[1]
		local drinker = loaded(nil)
		setCash(drinker, potion.Price)
		boosts.Purchase(drinker, potion.Id)
		row, n = one(drinker, { flow = "Sink" })
		flag("potion_sink_once", n == 1, n, 1)
		flag(
			"potion_sink_shape",
			row ~= nil
				and row.amount == potion.Price
				and row.type == "Shop"
				and row.sku == potion.Id
				and row.ending == 0
		)

		-- Upgrade tile (Money sink, Shop, item = tile id)
		local upgrades, tree = require(Server.UpgradeService), require(Shared.UpgradeTree)
		keep(upgrades, "REMOTE_COOLDOWN", 0)
		local builder = loaded(nil)
		setCash(builder, 1e12)
		local boughtTile = nil
		for _, tile in tree.Tiles() do
			local id = type(tile) == "table" and tile.Id or tile
			if upgrades.Buy(builder, id) == true then
				boughtTile = id
				break
			end
		end
		row, n = one(builder, { flow = "Sink" })
		flag("upgrade_bought", boughtTile ~= nil)
		flag(
			"upgrade_sink_shape",
			boughtTile ~= nil
				and row ~= nil
				and row.amount == tree.Price(boughtTile)
				and row.sku == boughtTile
				and row.ending == cash(builder)
		)
		-- step 11 (owner 2026-12-16): the purchase that takes the owned tiles from none to one, with no rebirth
		local builderSteps = fake.steps(builder)
		flag("first_upgrade_step", #builderSteps == 1 and builderSteps[1] == 11, #builderSteps, 1)
		local function buyAny(p)
			for _, tile in tree.Tiles() do
				local id = type(tile) == "table" and tile.Id or tile
				if upgrades.Buy(p, id) == true then
					return id
				end
			end
			return nil
		end
		buyAny(builder)
		flag("second_upgrade_no_step", #fake.steps(builder) == 1, #fake.steps(builder), 1)
		-- a save that already owns a tile: its next purchase is not a first (no session guard involved)
		local owner = loaded({ Version = 21, Upgrades = { boughtTile }, Rolls = 1 })
		setCash(owner, 1e12)
		local ownerBought = buyAny(owner)
		flag("owned_tile_save_no_upgrade_step", ownerBought ~= nil and #fake.steps(owner) == 0, #fake.steps(owner), 0)
		-- a reborn player (RebirthBest above 0) whose tree is empty is not onboarding
		local rebornBuilder = loaded(nil)
		rebornBuilder:SetAttribute("RebirthBest", 1)
		setCash(rebornBuilder, 1e12)
		local rebornBought = buyAny(rebornBuilder)
		flag(
			"reborn_upgrade_no_step",
			rebornBought ~= nil and #fake.steps(rebornBuilder) == 0,
			#fake.steps(rebornBuilder),
			0
		)
		-- a refused purchase sends nothing
		local broke = loaded(nil)
		setCash(broke, 0)
		buyAny(broke)
		flag("refused_upgrade_no_step", #fake.steps(broke) == 0, #fake.steps(broke), 0)

		-- step 9 Team Full (owner 2026-12-16): a team change that takes the team from fewer than 3 to 3, in World 1, by a
		-- player with no rebirth (as steps 10 and 11; PR #47 review); World 2 never sends it
		local fullWant = world == 1 and 1 or 0
		local trio = {}
		for _, spec in catalog.All() do
			if #trio < 3 and spec.Rollable then
				table.insert(trio, spec.Id)
			end
		end
		local filler = loaded(nil)
		for _, id in trio do
			gacha.Grant(filler, id)
		end
		local setTwo = gacha.SetTeam(filler, { trio[1], trio[2] })
		flag("team_two_no_step", setTwo == true and #fake.steps(filler) == 0, #fake.steps(filler), 0)
		local setThree = gacha.SetTeam(filler, { trio[1], trio[2], trio[3] })
		local fillSteps = fake.steps(filler)
		flag(
			"team_full_step",
			setThree == true and #fillSteps == fullWant and (fullWant == 0 or fillSteps[1] == 9),
			#fillSteps,
			fullWant
		)
		gacha.SetTeam(filler, { trio[1] })
		gacha.SetTeam(filler, { trio[3], trio[2], trio[1] })
		flag("team_full_once", #fake.steps(filler) == fullWant, #fake.steps(filler), fullWant)
		-- a reborn player (RebirthBest above 0) who refills a team is not onboarding
		local rebornFiller = loaded(nil)
		rebornFiller:SetAttribute("RebirthBest", 1)
		for _, id in trio do
			gacha.Grant(rebornFiller, id)
		end
		gacha.SetTeam(rebornFiller, { trio[1], trio[2] })
		local rebornThree = gacha.SetTeam(rebornFiller, { trio[1], trio[2], trio[3] })
		flag(
			"reborn_team_full_no_step",
			rebornThree == true and #fake.steps(rebornFiller) == 0,
			#fake.steps(rebornFiller),
			0
		)
		local rebornRoll = loaded(nil)
		rebornRoll:SetAttribute("RebirthLevel", 1)
		for _, id in trio do
			gacha.Grant(rebornRoll, id)
		end
		gacha.SetTeam(rebornRoll, { trio[1], trio[2] })
		gacha.FillTeam(rebornRoll, trio[3])
		flag(
			"reborn_fill_team_full_no_step",
			#fake.steps(rebornRoll) == 0 and #gacha.TeamList(rebornRoll) == 3,
			#fake.steps(rebornRoll),
			0
		)
		-- a save loaded with a full team: reordering it is not a first
		local fullSave = loaded({ Version = 21, Cars = trio, Team = trio, Rolls = 3 })
		gacha.SetTeam(fullSave, { trio[3], trio[2], trio[1] })
		flag("full_save_reorder_no_step", #fake.steps(fullSave) == 0, #fake.steps(fullSave), 0)
		-- a refused team change sends nothing
		local refusedTeam = loaded(nil)
		gacha.SetTeam(refusedTeam, { trio[1], trio[2], trio[3] }) -- not owned
		flag("refused_team_no_step", #fake.steps(refusedTeam) == 0, #fake.steps(refusedTeam), 0)
		-- a kept roll filling the third slot (GachaService.FillTeam) is a team change too
		local rollFill = loaded(nil)
		for _, id in trio do
			gacha.Grant(rollFill, id)
		end
		gacha.SetTeam(rollFill, { trio[1], trio[2] })
		gacha.FillTeam(rollFill, trio[3])
		local rollFillSteps = fake.steps(rollFill)
		flag(
			"fill_team_full_step",
			#rollFillSteps == fullWant and (fullWant == 0 or rollFillSteps[1] == 9),
			#rollFillSteps,
			fullWant
		)
		flag("upgrade_sink_once", n == 1, n, 1)

		-- Rebirth (Money sink of the whole balance, Gameplay) and the first rebirth step 7, once
		local rebirth, rebirthConfig = require(Server.RebirthService), require(Shared.RebirthConfig)
		keep(rebirth, "REMOTE_COOLDOWN", 0)
		local reborn = loaded(nil)
		local need = rebirthConfig.Requirements(0).Money
		setCash(reborn, need + 3)
		local rebirthed = rebirth.Rebirth(reborn)
		row, n = one(reborn, { flow = "Sink", sku = "Rebirth" })
		flag("rebirth_ran", rebirthed == true)
		flag("rebirth_sink_once", n == 1, n, 1)
		flag(
			"rebirth_sink_whole_balance",
			row ~= nil and row.amount == need + 3 and row.type == "Gameplay" and row.ending == 0,
			row and row.amount,
			need + 3
		)
		local rebirthSteps = fake.steps(reborn)
		flag("first_rebirth_step", #rebirthSteps == 1 and rebirthSteps[1] == 7)
		setCash(reborn, rebirthConfig.Requirements(1).Money)
		rebirth.Rebirth(reborn)
		flag("second_rebirth_no_step", #fake.steps(reborn) == 1)
		flag("second_rebirth_sink", #fake.find(reborn, "Economy", { sku = "Rebirth" }) == 2)
		-- after an Ascension (rank saved as the Ascension attribute) level 1 is not a first rebirth
		local ascended = loaded(nil)
		ascended:SetAttribute("Ascension", 1)
		setCash(ascended, need)
		rebirth.Rebirth(ascended)
		flag("rebirth_after_ascension_no_step", #fake.steps(ascended) == 0)

		-- Ascension hook (integration): a Money sink and step 8 on rank 1 only
		local climber = loaded(nil)
		setCash(climber, 0)
		A.Ascended(climber, 1, 5000)
		A.Ascended(climber, 2, 6000)
		local ascRows = fake.find(climber, "Economy", { sku = "Ascension" })
		flag("ascension_sinks", #ascRows == 2 and ascRows[1].amount == 5000 and ascRows[1].flow == "Sink")
		local ascSteps = fake.steps(climber)
		flag("first_ascension_step_once", #ascSteps == 1 and ascSteps[1] == 8)
		-- wired (integration): a real Ascend reports its Money sink and step 8
		local ascension = require(Server.AscensionService)
		keep(ascension, "REMOTE_COOLDOWN", 0)
		local ascender = loaded(nil)
		ascender:SetAttribute("RebirthLevel", rebirthConfig.MAX_LEVEL)
		setCash(ascender, 777)
		local ascendedOk = ascension.Ascend(ascender)
		local wiredRows = fake.find(ascender, "Economy", { sku = "Ascension" })
		flag(
			"ascend_wired_sink",
			ascendedOk == true and #wiredRows == 1 and wiredRows[1].amount == 777 and wiredRows[1].flow == "Sink",
			#wiredRows,
			1
		)
		local wiredSteps = fake.steps(ascender)
		flag("ascend_wired_step", #wiredSteps == 1 and wiredSteps[1] == 8)

		-- Quests (Gems source, Gameplay, item = quest id)
		local quests, QuestConfig = require(Server.QuestService), require(Shared.QuestConfig)
		keep(quests, "REMOTE_COOLDOWN", 0)
		local quester = loaded(nil)
		local quest = QuestConfig.Daily[1]
		quests.Progress(quester, quest.Metric, quest.Target)
		local g0 = gems(quester)
		quests.Claim(quester, false, quest.Id)
		quests.Claim(quester, false, quest.Id) -- already claimed: nothing
		row, n = one(quester, { currency = "Gems" })
		flag("quest_source_once", n == 1, n, 1)
		flag(
			"quest_source_shape",
			row ~= nil
				and row.flow == "Source"
				and row.amount == quest.Gems
				and row.type == "Gameplay"
				and row.sku == quest.Id
				and row.ending == g0 + quest.Gems
		)

		-- Sidekicks: summon (Gems sink, Shop), auto sold (Gems source, Shop), hand sell (Gems source, Shop), step 6
		local sidekicks, SideConfig = require(Server.SidekickService), require(Shared.SidekickConfig)
		keep(sidekicks, "REMOTE_COOLDOWN", 0)
		local summoner = loaded(nil)
		summoner:SetAttribute("RebirthLevel", SideConfig.UnlockRebirth)
		local freeOk = sidekicks.GrantFreeSummon(summoner)
		local sideSteps = fake.steps(summoner)
		flag("free_summon_ran", freeOk == true)
		flag("first_sidekick_step", #sideSteps == 1 and sideSteps[1] == 6)
		flag("free_summon_no_economy", #fake.find(summoner, "Economy") == 0)
		local cost = sidekicks.CostFor(summoner, 1)
		setGems(summoner, cost + 2)
		local summoned, results = sidekicks.Summon(summoner, 1)
		row, n = one(summoner, { flow = "Sink", currency = "Gems" })
		flag("summon_ran", summoned == true)
		flag("summon_sink_once", n == 1, n, 1)
		flag(
			"summon_sink_shape",
			row ~= nil and row.amount == cost and row.type == "Shop" and row.sku == "Summon1",
			row and row.amount,
			cost
		)
		flag("summon_no_second_step", #fake.steps(summoner) == 1)
		local entry = type(results) == "table" and results[1] and results[1].Entry
		local sellValue = entry and SideConfig.Get(results[1].Id).SellGems
		if entry then
			local gBefore = gems(summoner)
			sidekicks.Sell(summoner, entry)
			row, n = one(summoner, { flow = "Source", sku = "SellSidekick" })
			flag("sidekick_sell_once", n == 1, n, 1)
			flag(
				"sidekick_sell_shape",
				row ~= nil and row.amount == sellValue and row.currency == "Gems" and row.ending == gBefore + sellValue
			)
		else
			flag("sidekick_entry_kept", false)
		end
		-- every rarity auto sold: the summon's sale is a Gems source
		local autoSide = loaded(nil)
		autoSide:SetAttribute("RebirthLevel", SideConfig.UnlockRebirth)
		local all = {}
		for _, sideRow in SideConfig.List do
			all[sideRow.Rarity] = true
		end
		sidekicks.SetAutoSell(autoSide, all)
		setGems(autoSide, sidekicks.CostFor(autoSide, 1))
		local autoOk, autoResults = sidekicks.Summon(autoSide, 1)
		local soldGems = 0
		for _, result in type(autoResults) == "table" and autoResults or {} do
			if result.Sold then
				soldGems += SideConfig.Get(result.Id).SellGems
			end
		end
		row, n = one(autoSide, { flow = "Source", sku = "SidekickAutoSell" })
		flag("summon_auto_sell_ran", autoOk == true and soldGems > 0, soldGems)
		flag("summon_auto_sell_once", n == 1 and row.amount == soldGems, row and row.amount, soldGems)

		-- Relic sale (Money source, Shop) and the boss stage pay (Money stage 1, Gems stage 2; Gameplay)
		local relics, RelicConfig = require(Server.RelicService), require(Shared.RelicConfig)
		keep(relics, "REMOTE_COOLDOWN", 0)
		local relicOwner = loaded(nil)
		local relicId = RelicConfig.Bosses[RelicConfig.Order[1]][1].Id
		local grantedRelic, relicEntry = relics.Grant(relicOwner, relicId)
		if grantedRelic then
			local relicPrice = require(Shared.BagConfig).SELL_PRICE[RelicConfig.Get(relicId).Rarity]
			local soldRelic, why = relics.Sell(relicOwner, relicEntry)
			flag("relic_sold", soldRelic == true, tostring(why))
			row, n = one(relicOwner, { sku = "SellRelic" })
			flag("relic_sell_once", n == 1, n, 1)
			flag(
				"relic_sell_shape",
				row ~= nil and row.amount == relicPrice and row.flow == "Source" and row.currency == "Money"
			)
		else
			flag("relic_granted", false, tostring(relicId))
		end
		local bossEvents = require(Server.BossEventService)
		local Cfg = require(Shared.BossEventConfig)
		local fighter = loaded(nil)
		bossEvents.Hooks.PayStage(fighter, 1, nil)
		bossEvents.Hooks.PayStage(fighter, 2, nil)
		local s1 = fake.find(fighter, "Economy", { sku = "BossStage1" })
		local s2 = fake.find(fighter, "Economy", { sku = "BossStage2" })
		flag(
			"boss_stage1_money",
			#s1 == 1 and s1[1].currency == "Money" and s1[1].amount == Cfg.Phase1Money and s1[1].type == "Gameplay"
		)
		flag("boss_stage2_gems", #s2 == 1 and s2[1].currency == "Gems" and s2[1].amount == Cfg.Phase2Gems)

		-- Robux Gem pack (Gems source, IAP, item = pack id): once per receipt, never on a repeat of it
		local Shop = require(Server.ShopService)
		local Monetization = require(Shared.MonetizationConfig)
		local payer, payerId = loaded(nil)
		local online = { [payerId] = payer }
		Shop.SetPlayers({
			GetPlayerByUserId = function(_, id)
				return online[id]
			end,
		})
		Shop.SetSave(function()
			return true
		end)
		local pack = Monetization.GemPacks[1]
		local granted = Enum.ProductPurchaseDecision.PurchaseGranted
		local decision =
			Shop.ProcessReceipt({ PlayerId = payerId, ProductId = pack.ProductId, PurchaseId = "analytics-1" })
		Shop.ProcessReceipt({ PlayerId = payerId, ProductId = pack.ProductId, PurchaseId = "analytics-1" })
		row, n = one(payer, { type = "IAP" })
		flag("gem_pack_granted", decision == granted)
		flag("gem_pack_once", n == 1, n, 1)
		flag(
			"gem_pack_shape",
			row ~= nil and row.amount == pack.Gems and row.currency == "Gems" and row.sku == pack.Id,
			row and row.amount,
			pack.Gems
		)
		Shop.SetPlayers(nil)
		Shop.SetSave(nil)

		-- Custom: boss event entered and duel started (bounded fields)
		local guest = loaded(nil)
		A.BossEventEntered(guest, "big_raga")
		A.DuelStarted(guest, 3)
		local boss = fake.find(guest, "Custom", { name = "BossEventEntered" })
		local duel = fake.find(guest, "Custom", { name = "DuelStarted" })
		flag("boss_entered_shape", #boss == 1 and boss[1].fields[1] == "Boss - big_raga")
		flag("duel_started_shape", #duel == 1 and duel[1].fields[1] == "Track - 3")

		-- 5. Races (World 1 first race / first win steps; batched race Money and Gems) ---------------------------------
		local RaceService = require(Server.RaceService)
		local GemConfig = require(Shared.GemConfig)
		local factory = require(Shared.RunnerFactory)
		local npc, npcConfig = require(Shared.NpcRacer), require(Shared.NpcConfig)
		local points = {}
		for i = 0, 8 do
			table.insert(points, Vector3.new(0, 2100, -i * 20))
		end
		local pad = Instance.new("Part")
		pad:SetAttribute("Cash", 10)
		CollectionService:AddTag(pad, "WinPad")
		table.insert(cleanup, pad)
		local route = {
			Path = { WorldWaypoints = points, Curvature = table.create(9, 0), Width = 40, Closed = false },
			Pads = {},
			Tracks = {},
		}
		for number = 1, 4 do
			local start = (number - 1) * 2 + 1
			local path = {
				Waypoints = { points[start], points[start] + Vector3.new(0, 0, -0.01) },
				Curvature = { 0, 0 },
				Length = 0.01,
			}
			table.insert(route.Tracks, {
				Number = number,
				StartIndex = start,
				FinishIndex = start + 2,
				Pad = number == 1 and pad or nil,
				Npc = { Config = npcConfig.For(number), Path = path, Profile = npc.Profile(path, 1) },
			})
		end
		local function startRun(p, options, onRoute)
			local runner = factory.build(catalog.All()[1].Id)
			runner.Name, runner.Parent = "ServerTestAnalyticsRunner", p
			local run
			options.OnRaceEvent = function(event)
				if event.Type == "Result" and run then
					run.Connection:Disconnect()
					if run.RailConnection then
						run.RailConnection:Disconnect()
					end
				end
			end
			run = RaceService.NewRun(runner, onRoute or route, p, options)
			table.insert(runs, run)
			return run
		end
		local function reach(run, index)
			run.Driver.Index = index
			RunService.PreSimulation:Wait()
			RunService.PostSimulation:Wait()
		end
		local function raceTrack(p, number, npcSpeed)
			local run = startRun(p, { Npc = true, StartTrack = number, NpcSpeeds = { [number] = npcSpeed } })
			reach(run, route.Tracks[number].FinishIndex)
			local result = run.Results[1]
			run:Destroy()
			return result and result.Result
		end
		local SLOW, FAST = 0.001, require(Shared.RaceConfig).MAX_CRUISE - 1
		local loser = loaded(nil)
		local outcome = raceTrack(loser, 1, FAST)
		raceTrack(loser, 1, FAST)
		local loserSteps = fake.steps(loser)
		-- World 1: step 4 (first race) and step 10 (first loss, owner 2026-12-16), each once over two losses
		local wantLoser = world == 1 and 2 or 0
		flag("race_loss_ran", outcome == "Lose", outcome)
		flag("first_race_step_once_world_" .. world, #loserSteps == wantLoser, #loserSteps, wantLoser)
		if world == 1 then
			flag("first_race_step_is_4", loserSteps[1] == 4)
			flag("first_loss_step_is_10", loserSteps[2] == 10, loserSteps[2], 10)
		end
		-- step 10 needs no rebirth: a reborn player's loss is not onboarding (step 4 still follows BestTrack 0)
		local rebornLoser = loaded(nil)
		rebornLoser:SetAttribute("RebirthBest", 1)
		raceTrack(rebornLoser, 1, FAST)
		local rebornLoss = 0
		for _, step in fake.steps(rebornLoser) do
			rebornLoss += step == 10 and 1 or 0
		end
		flag("reborn_loss_no_step", rebornLoss == 0, rebornLoss, 0)
		flag("race_loss_no_economy", #fake.find(loser, "Economy") == 0)
		local winner = loaded(nil)
		local m0, gm0 = cash(winner), gems(winner)
		outcome = raceTrack(winner, 1, SLOW)
		local wonMoney, wonGems = cash(winner) - m0, gems(winner) - gm0
		flag("race_win_ran", outcome == "Win" and wonMoney > 0 and wonGems > 0, outcome)
		local winnerSteps = fake.steps(winner)
		if world == 1 then
			-- a win is no loss: no step 10
			flag("first_win_steps_4_5", #winnerSteps == 2 and winnerSteps[1] == 4 and winnerSteps[2] == 5)
		else
			flag("world2_no_race_steps", #winnerSteps == 0, #winnerSteps, 0)
		end
		flag("race_pay_batched", #fake.find(winner, "Economy") == 0)
		raceTrack(winner, 1, SLOW)
		flag("second_win_no_step", #fake.steps(winner) == #winnerSteps)
		wonMoney, wonGems = cash(winner) - m0, gems(winner) - gm0
		A.Flush(winner)
		local raceMoney = fake.find(winner, "Economy", { currency = "Money", sku = "RaceWin" })
		local raceGems = fake.find(winner, "Economy", { currency = "Gems", sku = "RaceWin" })
		flag(
			"race_money_summed",
			#raceMoney == 1 and raceMoney[1].amount == wonMoney and raceMoney[1].type == "Gameplay",
			raceMoney[1] and raceMoney[1].amount,
			wonMoney
		)
		local wantGems = 2 * GemConfig.TrackWin(1) + GemConfig.FirstClear(1)
		flag(
			"race_gems_summed",
			#raceGems == 1 and raceGems[1].amount == wonGems and wonGems == wantGems,
			raceGems[1] and raceGems[1].amount,
			wantGems
		)
		-- a run with no NPC collects its pad (payPads): a batched Money source of its own
		local padRoute = table.clone(route)
		padRoute.Pads = { { Pad = pad, Index = 3, Number = 1 } }
		local walker = loaded(nil)
		local w0 = cash(walker)
		local padRun = startRun(walker, { Npc = false }, padRoute)
		reach(padRun, 3)
		padRun:Destroy()
		local padPaid = cash(walker) - w0
		A.Flush(walker)
		row, n = one(walker, { sku = "RacePad" })
		flag("race_pad_ran", padPaid > 0, padPaid)
		flag("race_pad_once", n == 1 and row.amount == padPaid, row and row.amount, padPaid)
	end, debug.traceback)
	flag("analytics_completed", ok, ok and 1 or tostring(err))
	for _, run in runs do
		pcall(function()
			run:Destroy()
		end)
	end
	for i = #saved, 1, -1 do
		local row = saved[i]
		row[1][row[2]] = row[3]
	end
	H.restoreAll()
	A.SetAdapter(nil)
	A.SetClock(nil)
	A.ResetSession()
	for _, p in cleanup do
		p:Destroy()
	end
	return r
end

return Tests
