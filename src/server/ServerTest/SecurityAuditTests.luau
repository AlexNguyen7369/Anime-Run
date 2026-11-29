--!nonstrict
-- BRIEF: the 2026-11-29 security audit (full-audit fa-sec), findings S-01 to S-15. Each scenario does what an exploiter's
-- client would make the server do (a forged engine signal, a remote fired mid-run, a dictionary where a list belongs) and
-- asserts the server refuses: no grant, no state change, no error. Written red first: each fails today for its finding.
-- Rules: design doc 4.13 (cruise fixed at run start), 4.35/4.36 and docs/MONETIZATION_SPEC.md (passes, gifts),
-- 4.37 and docs/BOSS_EVENT_SPEC.md (boss event), docs/TEAM_AND_STAMINA_SPEC.md. Never loosen a check to make one pass.
--
-- Seams the fixes must add (each scenario's first check asserts it, so it is red until then):
--   PassService.PurchaseFinished(player, gamepassId, purchased): the PromptGamePassPurchaseFinished handler's body (S-01).
--   GiftService.PromptFinished(userId, productId, purchased): the PromptProductPurchaseFinished handler's body (S-04).
--   RunnerService.RequestSetAutoRace(player, enabled): the SetAutoRace remote's body, rate limit included (S-15).
--
-- S-03 (gear moved mid-event) has no rule in the docs (BossEventTests header: "changing gear mid-event" not pinned): the
-- check asserts the audit's reading and waits for the owner. S-10 is not here: BOSS_EVENT_SPEC's timeline row 1:00-3:00
-- ("a leaver before teleporting closes removes 7,500 from both", proposed) is what the code does. S-05, S-09, S-14: owner calls.
--
-- Fake players are Folders. helpers.newFakeCharacter (Scenarios.luau) is needed only by auto_toggle_burst_limited; offline
-- (lune, make({})) that scenario stops at its seam or fixture check.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local H = require(script.Parent.AcceptanceSupport)
local Server = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Tests = {}

local UID = 990429000
local T0 = 1000000 -- the boss event's fake server clock

local function approx(a, b)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-6
end

local function waitFor(seconds, done)
	local deadline = os.clock() + seconds
	while not done() and os.clock() < deadline do
		RunService.Heartbeat:Wait()
	end
	return done() == true
end

local function folderPlayer(cleanup, name, userId)
	local p = Instance.new("Folder")
	p.Name = "ServerTestSecurity_" .. name
	if userId then
		p:SetAttribute("UserId", userId)
	end
	p.Parent = Workspace
	table.insert(cleanup, p)
	return p
end

local function destroyAll(cleanup)
	for i = #cleanup, 1, -1 do
		pcall(function()
			cleanup[i]:Destroy()
		end)
	end
end

-- Boss event fixture: the service on an injected clock with quiet hooks, an isolated PlayerData clone (as BossEventTests).
-- body(fx) gets { S, Cfg, to, newPlayer, wear, log }. Everything is put back afterwards, even after an error.
local function withBossEvent(flag, prefix, body)
	local S = H.module(Server, "BossEventService")
	local Cfg = H.module(Shared, "BossEventConfig")
	local ok, err = pcall(function()
		local gacha = require(Server.GachaService)
		local sidekick = require(Server.SidekickService)
		local catalog = require(Shared.CharacterCatalog)
		local cleanup = {}
		local oldHooks = table.clone(S.Hooks)
		local clock = T0
		local inner, innerErr = xpcall(function()
			local module = Server.PlayerData:Clone()
			module.Name, module.Parent = "ServerTestSecurityData", Server
			table.insert(cleanup, module)
			local data = require(module)
			data.SetStore(H.store())
			local nextId = UID
			local function newPlayer()
				nextId += 1
				local p = H.player(cleanup, nextId)
				data.Load(p, nextId)
				return p
			end
			local function wear(p, charId, sideId)
				gacha.Grant(p, charId)
				local _, entry = sidekick.Grant(p, sideId)
				sidekick.Equip(p, charId, entry)
				return entry
			end
			local chars = {}
			for _, spec in catalog.All() do
				if spec.Rollable and spec.Id ~= catalog.STARTER_ID then
					table.insert(chars, spec.Id)
				end
			end
			local log = { Runs = {} }
			S.Hooks.DamageMulti = function()
				return 1
			end
			for _, name in { "Arrive", "Depart", "Chat", "MoveChat", "RewardPopup", "BossHits" } do
				S.Hooks[name] = function() end
			end
			S.Hooks.PayStage = function()
				return true
			end
			S.Hooks.StartRun = function(p, team, lane)
				local line = {}
				for slot in team do
					table.insert(line, slot)
				end
				local run = {
					TargetSpeed = 0,
					Waiting = false,
					Team = team,
					Lane = lane,
					Slot = 1,
					Line = line,
					Stamina = table.create(#team, 100),
				}
				function run:Destroy() end
				function run:ReviveAt() end
				log.Runs[p] = run
				return run
			end
			S.SetClock(function()
				return clock
			end)
			S.Reset(T0)
			S.Start("Test")
			local function to(t)
				clock = T0 + t
				S.Advance(clock)
			end
			body({ S = S, Cfg = Cfg, to = to, newPlayer = newPlayer, wear = wear, chars = chars, log = log })
		end, debug.traceback)
		pcall(function()
			for name, fn in oldHooks do
				S.Hooks[name] = fn
			end
			S.SetClock(nil)
			S.Reset(workspace:GetServerTimeNow())
		end)
		destroyAll(cleanup)
		if not inner then
			error(innerErr, 0)
		end
	end)
	flag(prefix .. "_no_error", ok, ok and 1 or tostring(err))
end

function Tests.make(helpers)
	helpers = helpers or {}
	local out = {}

	-- S-01 (critical): PromptGamePassPurchaseFinished is relayed by the client; `purchased` alone must never grant a pass.
	function out.passes_finished_signal_needs_ownership()
		local r, flag = H.report("passes_finished_signal_needs_ownership")
		local PassService = H.module(Server, "PassService")
		local gacha = H.module(Server, "GachaService")
		flag("passes_finished_api_exists", PassService ~= nil and type(PassService.PurchaseFinished) == "function")
		if not (PassService and gacha and type(PassService.PurchaseFinished) == "function") then
			return r
		end
		local catalog = require(Shared.CharacterCatalog)
		local Monetization = require(Shared.MonetizationConfig)
		local byId = {}
		for _, pass in Monetization.Gamepasses do
			byId[pass.Id] = pass
		end
		local cleanup = {}
		local ok, err = pcall(function()
			local p = folderPlayer(cleanup, "PassForged", UID + 1)
			gacha.Setup(p)
			PassService.Setup(p)
			p:SetAttribute("DataLoaded", true)
			PassService.SetOwnerCheck(function()
				return false -- Roblox says: not owned
			end)
			for _, id in { "exclusive_runner", "money_2x", "vip" } do
				pcall(PassService.PurchaseFinished, p, byId[id].GamepassId, true)
			end
			RunService.Heartbeat:Wait()
			flag("passes_forged_signal_no_exclusive", not PassService.Owns(p, "exclusive_runner"))
			flag("passes_forged_signal_no_money_2x", not PassService.Owns(p, "money_2x"))
			flag("passes_forged_signal_no_vip", not PassService.Owns(p, "vip"))
			flag(
				"passes_forged_signal_no_exclusive_runner_saved",
				p.GachaData:FindFirstChild(catalog.EXCLUSIVE_ID) == nil
			)
			-- A real purchase (Roblox confirms) still grants at once
			PassService.SetOwnerCheck(function(_, gamepassId)
				return gamepassId == byId.money_2x.GamepassId
			end)
			pcall(PassService.PurchaseFinished, p, byId.money_2x.GamepassId, true)
			flag("passes_confirmed_purchase_grants", PassService.Owns(p, "money_2x"))
		end)
		PassService.SetOwnerCheck(nil)
		destroyAll(cleanup)
		flag("passes_finished_no_error", ok, ok and 1 or tostring(err))
		return r
	end

	-- S-02 (high): EquipCharacter mid-run must not swap the slot's fixed cruise (design doc 4.13) for another character's.
	-- Runs the run's own code (RaceService.NewRun on an arena lane, so no track route is needed); the remote calls Equip.
	function out.equip_mid_run_keeps_slot_cruise()
		local r, flag = H.report("equip_mid_run_keeps_slot_cruise")
		local gacha = H.module(Server, "GachaService")
		local race = H.module(Server, "RaceService")
		local factory = H.module(Shared, "RunnerFactory")
		local Arena = H.module(Shared, "BossArenaConfig")
		local money = H.module(Server, "MoneyService")
		local api = gacha and race and factory and Arena and money and type(race.NewRun) == "function"
		flag("equip_mid_run_api_exists", api == true)
		if not api then
			return r
		end
		local catalog = require(Shared.CharacterCatalog)
		local cleanup, runs = {}, {}
		local ok, err = pcall(function()
			local p = folderPlayer(cleanup, "EquipMidRun", UID + 2)
			money.Setup(p)
			gacha.Setup(p)
			gacha.Apply(p, { Version = 19 })
			p:SetAttribute("DataLoaded", true)
			-- The slowest and the fastest rollable characters the player owns
			local slow, fast
			for _, spec in catalog.Rollable() do
				gacha.Grant(p, spec.Id)
			end
			for _, spec in catalog.Rollable() do
				local c = gacha.CruiseFor(p, spec.Id, 1)
				if not slow or c < gacha.CruiseFor(p, slow, 1) then
					slow = spec.Id
				end
				if not fast or c > gacha.CruiseFor(p, fast, 1) then
					fast = spec.Id
				end
			end
			flag("equip_fixture_fast_is_faster", gacha.CruiseFor(p, fast, 1) > gacha.CruiseFor(p, slow, 1))
			gacha.Equip(p, slow)
			local runner = factory.build(slow)
			runner.Name, runner.Parent = "ServerTestSecurityRunner", p
			table.insert(cleanup, runner)
			local run = race.NewRun(runner, { Path = Arena.LaneRoute(1), Pads = {}, Tracks = {} }, p, {
				Boss = true,
				Team = { slow },
				StaminaSeconds = { 60 },
			})
			table.insert(runs, run)
			p:SetAttribute("AutoRacing", true)
			local fixed = run.TargetSpeed
			flag(
				"equip_fixture_run_at_slot_cruise",
				approx(fixed, gacha.CruiseFor(p, slow, 1, { slow })),
				fixed,
				gacha.CruiseFor(p, slow, 1, { slow })
			)
			-- The exploit: EquipCharacter(<fastest owned, not the running slot's>) while racing
			gacha.Equip(p, fast)
			run:Refresh() -- what RunnerService does on the EquippedCharacter change
			flag("equip_mid_run_target_speed_fixed", approx(run.TargetSpeed, fixed), run.TargetSpeed, fixed)
			flag(
				"equip_mid_run_equipped_kept",
				p:GetAttribute("EquippedCharacter") == slow,
				p:GetAttribute("EquippedCharacter"),
				slow
			)
			-- Admin /kami keeps its own cruise mid-run (the branch exists for it)
			p:SetAttribute("AdminKami", true)
			gacha.Equip(p, catalog.KAMI_ID)
			run:Refresh()
			local kami = gacha.CruiseFor(p, catalog.KAMI_ID, 1)
			flag("equip_mid_run_admin_kami_cruise", approx(run.TargetSpeed, kami), run.TargetSpeed, kami)
		end)
		for _, run in runs do
			pcall(function()
				run:Destroy()
			end)
		end
		destroyAll(cleanup)
		flag("equip_mid_run_no_error", ok, ok and 1 or tostring(err))
		return r
	end

	-- S-03 (medium, NEEDS OWNER: no rule says whether gear may change mid-event): a Sidekick or Relic moved onto the slot
	-- about to hit must not raise that slot's damage.
	function out.boss_gear_locked_in_event()
		local r, flag = H.report("boss_gear_locked_in_event")
		local S = H.module(Server, "BossEventService")
		local Relic = H.module(Server, "RelicService")
		local Sidekick = H.module(Server, "SidekickService")
		flag("boss_gear_api_exists", S ~= nil and Relic ~= nil and Sidekick ~= nil)
		if not (S and Relic and Sidekick) then
			return r
		end
		withBossEvent(flag, "boss_gear", function(fx)
			local c1, c2 = fx.chars[1], fx.chars[2]
			local p = fx.newPlayer()
			local strong = fx.wear(p, c1, "side_knight")
			fx.wear(p, c2, "side_chain")
			local _, relic = Relic.Grant(p, "relic_nail") -- Damage +6%
			Relic.Equip(p, c1, relic)
			flag("boss_gear_fixture_joined", fx.S.Join(p) == true)
			fx.S.SetTeam(p, { c1, c2 })
			fx.to(fx.Cfg.PrepSeconds + fx.Cfg.IntroSeconds + 1)
			flag("boss_gear_fixture_running", fx.log.Runs[p] ~= nil)
			local d = fx.S.RecordHit(p, 2)
			flag("boss_gear_fixture_slot_2_hits", type(d) == "number" and d > 0, d, "> 0")
			-- Sidekick: the strong entry moved from c1 onto c2 (slot 2) mid-event
			local okSide = Sidekick.Equip(p, c2, strong)
			flag("boss_gear_sidekick_equip_refused", okSide == false, tostring(okSide), "false")
			local d2 = fx.S.RecordHit(p, 2)
			flag("boss_gear_sidekick_move_no_gain", approx(d2, d), d2, d)
			-- Relic: the Damage Relic moved from c1 onto c2 mid-event
			local okRelic = Relic.Equip(p, c2, relic)
			flag("boss_gear_relic_equip_refused", okRelic == false, tostring(okRelic), "false")
			local d3 = fx.S.RecordHit(p, 2)
			flag("boss_gear_relic_move_no_gain", approx(d3, d), d3, d)
		end)
		return r
	end

	-- S-13 (low): BossDodge(2^60, stamp) from a member must be refused, not raise inside the invoke.
	function out.boss_dodge_huge_index_refused()
		local r, flag = H.report("boss_dodge_huge_index_refused")
		local S = H.module(Server, "BossEventService")
		flag("boss_dodge_api_exists", S ~= nil and type(S.Dodge) == "function")
		if not (S and type(S.Dodge) == "function") then
			return r
		end
		withBossEvent(flag, "boss_dodge", function(fx)
			local p = fx.newPlayer()
			fx.wear(p, fx.chars[1], "side_knight")
			flag("boss_dodge_fixture_joined", fx.S.Join(p) == true)
			fx.to(fx.Cfg.PrepSeconds + fx.Cfg.IntroSeconds + 1)
			flag("boss_dodge_fixture_running", fx.log.Runs[p] ~= nil and fx.log.Runs[p].Waiting == false)
			-- The audit's press: refused as invalid, inside the call
			local called, okPress, reason = pcall(fx.S.Dodge, p, 2 ^ 60, 0)
			flag("boss_dodge_huge_index_no_error", called, called and 1 or tostring(okPress))
			flag(
				"boss_dodge_huge_index_invalid_press",
				called and okPress == false and reason == "Invalid press",
				tostring(reason),
				"Invalid press"
			)
			-- Other huge whole indices: any refusal, never an error
			for _, index in { 2 ^ 53, 2 ^ 40 + 7, 1e15 + 3 } do
				local calledAt, okAt = pcall(fx.S.Dodge, p, index, 0)
				local tag = "boss_dodge_index_" .. string.format("%.0f", index)
				flag(tag .. "_no_error", calledAt, calledAt and 1 or tostring(okAt))
				flag(tag .. "_refused", calledAt and okAt == false)
			end
		end)
		return r
	end

	-- Gift fixture, as GiftTests.gifting: an injected store, players and mailbox; everything restored afterwards.
	local function withGifts(flag, prefix, body)
		local service = require(Server.GiftService)
		local config = require(Shared.MonetizationConfig)
		local product = config.Products[1]
		local oldId, oldCooldown, oldTimeout = product.GiftProductId, service.COOLDOWN, service.PENDING_TIMEOUT
		local function player(id)
			return {
				UserId = id,
				GetAttribute = function(_, name)
					return name == "DataLoaded" and true or nil
				end,
			}
		end
		local fx = { service = service, product = product, store = H.store(), mailbox = {}, online = {} }
		fx.sender, fx.recipient = player(UID + 11), player(UID + 12)
		fx.online[fx.sender.UserId], fx.online[fx.recipient.UserId] = fx.sender, fx.recipient
		local ok, err = pcall(function()
			product.GiftProductId = 99887766
			service.COOLDOWN = 0
			service.SetStore(fx.store)
			service.SetPlayers({
				GetPlayerByUserId = function(_, id)
					return fx.online[id]
				end,
			})
			service.SetMailbox(function(uid, purchaseId, gift)
				fx.mailbox[uid] = fx.mailbox[uid] or {}
				fx.mailbox[uid][purchaseId] = fx.mailbox[uid][purchaseId] or H.copy(gift)
				return true
			end)
			body(fx)
		end)
		product.GiftProductId, service.COOLDOWN, service.PENDING_TIMEOUT = oldId, oldCooldown, oldTimeout
		service.SetStore(nil)
		service.SetPlayers(nil)
		service.SetMailbox(nil)
		flag(prefix .. "_no_error", ok, ok and 1 or tostring(err))
	end

	-- S-04 (medium): a forged "not purchased" signal for the buyer's id must not drop the buyer's pending gift.
	function out.gift_forged_cancel_keeps_route()
		local r, flag = H.report("gift_forged_cancel_keeps_route")
		local service = H.module(Server, "GiftService")
		flag("gift_prompt_finished_api_exists", service ~= nil and type(service.PromptFinished) == "function")
		if not (service and type(service.PromptFinished) == "function") then
			return r
		end
		withGifts(flag, "gift_forged_cancel", function(fx)
			local s, product = fx.service, fx.product
			flag("gift_forged_fixture_prepared", s.Prepare(fx.sender, product.Id, fx.recipient.UserId) == true)
			pcall(s.PromptFinished, fx.sender.UserId, product.GiftProductId, false) -- the forged signal
			local decision = s.ProcessReceipt({
				PlayerId = fx.sender.UserId,
				ProductId = product.GiftProductId,
				PurchaseId = "security-forged-1",
			})
			flag(
				"gift_forged_cancel_receipt_granted",
				decision == Enum.ProductPurchaseDecision.PurchaseGranted,
				tostring(decision),
				"PurchaseGranted"
			)
			local box = fx.mailbox[fx.recipient.UserId]
			flag("gift_forged_cancel_delivered", box ~= nil and box["security-forged-1"] ~= nil)
		end)
		return r
	end

	-- S-06 (low): PrepareGift while a live pending gift blocks must not write to the DataStore.
	function out.gift_pending_prepare_no_write()
		local r, flag = H.report("gift_pending_prepare_no_write")
		withGifts(flag, "gift_pending_prepare", function(fx)
			local s, product = fx.service, fx.product
			flag("gift_pending_fixture_prepared", s.Prepare(fx.sender, product.Id, fx.recipient.UserId) == true)
			local writes = fx.store.writes
			local okAgain, reason = s.Prepare(fx.sender, product.Id, fx.recipient.UserId)
			flag(
				"gift_pending_prepare_refused",
				okAgain == false and reason == "Finish your pending gift first",
				tostring(reason),
				"Finish your pending gift first"
			)
			for _ = 1, 4 do
				s.Prepare(fx.sender, product.Id, fx.recipient.UserId)
			end
			flag("gift_pending_prepare_no_write", fx.store.writes == writes, fx.store.writes, writes)
		end)
		return r
	end

	-- S-07 (low): SellSparesMany takes a list; a dictionary (string keys, `#ids` 0) is refused before any work.
	function out.bag_sell_many_refuses_dictionary()
		local r, flag = H.report("bag_sell_many_refuses_dictionary")
		local gacha = H.module(Server, "GachaService")
		local money = H.module(Server, "MoneyService")
		flag("bag_sell_many_api_exists", gacha ~= nil and money ~= nil and type(gacha.SellSparesMany) == "function")
		if not (gacha and money and type(gacha.SellSparesMany) == "function") then
			return r
		end
		local catalog = require(Shared.CharacterCatalog)
		local cleanup = {}
		local ok, err = pcall(function()
			local p = folderPlayer(cleanup, "SellDict", UID + 3)
			local cash = money.Setup(p)
			gacha.Setup(p)
			gacha.Apply(p, { Version = 19 })
			local id = catalog.Rollable()[1].Id
			gacha.Grant(p, id)
			p.GachaData[id]:SetAttribute("Copies", 4)
			p:SetAttribute("DataLoaded", true)
			local function unsold()
				return cash.Value == 0 and gacha.Copies(p, id) == 4
			end
			for name, ids in
				{
					dictionary = { a = id },
					mixed = { id, extra = id },
					sparse = { [1] = id, [1000000] = id },
				}
			do
				local okSell, reason = gacha.SellSparesMany(p, ids)
				flag(
					"bag_sell_many_" .. name .. "_refused",
					okSell == false and reason == "Invalid list",
					tostring(reason),
					"Invalid list"
				)
				flag("bag_sell_many_" .. name .. "_unsold", unsold(), gacha.Copies(p, id), 4)
				-- put back whatever a sale took, so each case starts the same
				cash.Value = 0
				p.GachaData[id]:SetAttribute("Copies", 4)
			end
			-- A plain list still sells (the refusal is about shape, not about selling)
			flag("bag_sell_many_list_sells", gacha.SellSparesMany(p, { id }) == true and gacha.Copies(p, id) == 0)
		end)
		destroyAll(cleanup)
		flag("bag_sell_many_no_error", ok, ok and 1 or tostring(err))
		return r
	end

	-- S-08 (low): a duel request must not lock the target before the requester picks a track.
	function out.duel_target_free_while_picking()
		local r, flag = H.report("duel_target_free_while_picking")
		local Duel = H.module(Server, "DuelService")
		local Runner = H.module(Server, "RunnerService")
		flag("duel_target_api_exists", Duel ~= nil and Runner ~= nil and type(Duel.Request) == "function")
		if not (Duel and Runner) then
			return r
		end
		local cleanup, players, characters = {}, {}, {}
		local oldGetCharacter = Runner.GetCharacter
		local now = 5000
		local ok, err = pcall(function()
			Duel.SetClock(function()
				return now
			end)
			Duel.SetNotify(function() end)
			-- On foot without physics: a Humanoid with health, RaceEvent "Off", not racing
			Runner.GetCharacter = function(player)
				return characters[player] or oldGetCharacter(player)
			end
			local function onFoot(name, n)
				local p = folderPlayer(cleanup, "Duel" .. name, UID + 20 + n)
				p:SetAttribute("DataLoaded", true)
				p:SetAttribute("AutoRacing", false)
				p:SetAttribute("RaceEvent", "Off")
				local model = Instance.new("Model")
				model.Name = "ServerTestSecurityDuelChar"
				local humanoid = Instance.new("Humanoid")
				humanoid.Health = 100
				humanoid.Parent = model
				model.Parent = Workspace
				table.insert(cleanup, model)
				characters[p] = model
				table.insert(players, p)
				return p
			end
			local a, b, c = onFoot("A", 1), onFoot("B", 2), onFoot("C", 3)
			flag("duel_target_fixture_requested", Duel.Request(a, b) == true)
			flag("duel_target_free_before_pick", Duel.StateOf(b) == "None", Duel.StateOf(b), "None")
			local accepted, reason = Duel.Request(c, b)
			flag("duel_target_second_request_accepted", accepted == true, tostring(reason), "true")
		end)
		for _, p in players do
			pcall(Duel.PlayerLeft, p)
		end
		Runner.GetCharacter = oldGetCharacter
		pcall(Duel.SetClock, nil)
		pcall(Duel.SetNotify, nil)
		destroyAll(cleanup)
		flag("duel_target_no_error", ok, ok and 1 or tostring(err))
		return r
	end

	-- S-12 (low): every *.server.luau under ServerTest guards itself with IsStudio() before its first require.
	-- Script.Source is readable only with plugin security (an Edit-mode command run); elsewhere the check cannot be made.
	function out.harness_scripts_guard_studio()
		local r, flag = H.report("harness_scripts_guard_studio")
		local checked = 0
		for _, item in script.Parent:GetChildren() do
			if item:IsA("Script") then
				local readable, source = pcall(function()
					return item.Source
				end)
				flag("harness_guard_source_readable_" .. item.Name, readable and type(source) == "string")
				if readable and type(source) == "string" then
					checked += 1
					local code = string.gsub(source, "%-%-[^\n]*", "") -- comments do not count
					local guard = string.find(code, "IsStudio%(%)")
					local firstRequire = string.find(code, "require%s*%(")
					flag(
						"harness_guard_studio_" .. item.Name,
						guard ~= nil and (firstRequire == nil or guard < firstRequire),
						guard or -1,
						firstRequire or -1
					)
				end
			end
		end
		flag("harness_guard_scripts_found", checked >= 1, checked, 1)
		return r
	end

	-- S-15 (low): SetAutoRace toggled from a client must not build a runner on every accepted On.
	function out.auto_toggle_burst_limited()
		local r, flag = H.report("auto_toggle_burst_limited")
		local Runner = H.module(Server, "RunnerService")
		local PlayerData = H.module(Server, "PlayerData")
		local money = H.module(Server, "MoneyService")
		flag("auto_toggle_request_api_exists", Runner ~= nil and type(Runner.RequestSetAutoRace) == "function")
		if not (Runner and PlayerData and money and type(Runner.RequestSetAutoRace) == "function") then
			return r
		end
		flag("auto_toggle_fixture_character_helper", type(helpers.newFakeCharacter) == "function")
		if type(helpers.newFakeCharacter) ~= "function" then
			return r
		end
		local walkCF = Runner.WalkSpawnCFrame()
		local release = helpers.clearSpawnOfRealPlayers and helpers.clearSpawnOfRealPlayers(walkCF.Position)
			or function() end
		local cleanup = {}
		local p = folderPlayer(cleanup, "AutoToggle", UID + 30)
		local character = helpers.newFakeCharacter(CFrame.new(walkCF.Position + Vector3.new(0, 3, 0)))
		table.insert(cleanup, character)
		local builds = 0
		local conn = CollectionService:GetInstanceAddedSignal(Runner.RUNNER_TAG):Connect(function(rig)
			if rig:IsDescendantOf(p) or Runner.GetRunner(p) == rig then
				builds += 1
			end
		end)
		local ok, err = pcall(function()
			money.Setup(p)
			PlayerData.Setup(p)
			Runner.OnCharacter(p, character)
			flag(
				"auto_toggle_fixture_on_foot",
				waitFor(2, function()
					return p:GetAttribute("AutoRacing") == false
				end)
			)
			local accepted = 0
			for i = 1, 10 do
				local on = i % 2 == 1
				Runner.RequestSetAutoRace(p, on)
				task.wait(0.8) -- just over TOGGLE_COOLDOWN (0.75 s): every request passes today's limit
				accepted += 1
			end
			task.wait(0.5)
			r.metrics.toggles_sent = accepted
			r.metrics.runner_builds = builds
			flag("auto_toggle_builds_at_most_4", builds <= 4, builds, 4)
		end)
		conn:Disconnect()
		pcall(Runner.SetAutoRace, p, false)
		task.wait(0.1)
		destroyAll(cleanup)
		release()
		flag("auto_toggle_no_error", ok, ok and 1 or tostring(err))
		return r
	end

	return out
end

return Tests
