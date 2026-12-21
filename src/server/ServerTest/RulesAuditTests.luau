--!nonstrict
-- BRIEF: rules audit 2026-11-29 (docs/audit/2026-11-29/rules.md), kinds e (arithmetic edge cases) and f (design doc
-- section 5 names). Written before any fix: red by design. Never loosen a check to make it pass; a finding the owner rules
-- out is dropped here with the date.
-- Scenarios (Scenarios.luau registers them):
--   rules_audit_names: CORE-03 / SIDE-02 no_plain_real_names_in_tests, CORE-04 world2_ids_hold_no_source_word.
--   rules_audit_arith: CORE-06, CORE-07, CORE-08, ECON-08, ECON-11, ECON-15, SIDE-04, W2-03, W2-04.
--   rules_audit_boss: BOSS-01 low_leave_rejoin_keeps_hp, BOSS-02 fail_unsaved_credit_not_spendable.
-- Seams the checks need that game code does not have yet (checked first, never added here):
--   MoneyService.PadTouched(player, pad): what a WinPad touch pays (ECON-11); the Touched closure in MoneyService.Start
--     is not reachable from a test.
-- Real names are stored only as { length, hash } (CatalogTests' djb2 encoding, owner 2026-10-28).
-- Offline: lune run tools/lune/server_scenarios <1|2> RulesAuditTests.rules_audit_arith:make (and the other two).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Server = script.Parent.Parent

local Tests = {}

local UID = 990141000
local T0 = 3000000 -- fake boss clock start
local BIG = 2 ^ 53 -- the first double that is not followed by its whole successor

-- How a check reads a balance change (docs/BIG_MONEY_DESIGN.md, 2026-11-30): with Shared/BigMoney.LIVE false, the
-- leaderstat and the Gems attribute as written (red until the wider format is on); with it true, the exact balance
-- MoneyService keeps, of which those are the nearest doubles. The amounts each check asks for are unchanged.
local BigMoney = require(ReplicatedStorage.Shared.BigMoney)
local function moneyNow(Money, p)
	return BigMoney.LIVE and Money.Balance(p) or Money.Setup(p).Value
end
local function gemsNow(Money, p)
	return BigMoney.LIVE and Money.GemsBalance(p) or p:GetAttribute("Gems")
end
local function minus(a, b) -- a - b, exactly when either is a BigMoney
	if BigMoney.is(a) or BigMoney.is(b) then
		return BigMoney.toNumber(BigMoney.sub(a, b))
	end
	return a - b
end

-- CORE-03 / SIDE-02: the "Based on" names the audit found in plain text in ServerTest (BossGuideTests, SidekickTests,
-- RelicTests), lowercased. Matched as whole words: no letter right before or after, so a tweak that adds letters passes.
local SOURCE_NAME_HASHES = {
	{ 4, 2090109301 },
	{ 7, 1127691033 },
	{ 10, 1988314233 },
	{ 11, 1189860394 },
	{ 9, 941810296 },
	{ 7, 1090972917 },
	{ 9, 789293634 },
	{ 4, 2090299606 },
	{ 4, 2090320722 },
	{ 5, 262503269 },
	{ 7, 2081047238 },
	{ 6, 143515652 },
	{ 7, 452982226 },
	{ 6, 167538156 },
	{ 8, 963842139 },
	{ 7, 996327512 },
	{ 4, 2090688398 },
	{ 4, 2090706162 },
	{ 7, 35406450 },
	{ 7, 365765244 },
	{ 13, 1736323879 },
	{ 6, 480391554 },
}

-- CORE-04: words of World 2 source names and series titles the audit found in ids (docs/CHARACTER_GACHA_SPEC.md "Based
-- on"). Third field true: a whole "_" segment only (CatalogTests.realNameIn).
local W2_SOURCE_WORDS = {
	{ 5, 264649723, true },
	{ 6, 143891643, true },
	{ 6, 6842106, true },
	{ 5, 271303269, true },
	{ 4, 2090730916, true },
	{ 3, 193505552, true },
}

local function nameHash(s)
	local x = 5381
	for i = 1, #s do
		x = (x * 33 + string.byte(s, i)) % 2147483647
	end
	return x
end

-- The "length:hash" of the first SOURCE_NAME_HASHES name standing as a whole word in `text` (lowercased), or nil.
local function sourceWordIn(text)
	for _, entry in SOURCE_NAME_HASHES do
		local len, hash = entry[1], entry[2]
		for i = 1, #text - len + 1 do
			local before = i > 1 and string.sub(text, i - 1, i - 1) or ""
			local after = string.sub(text, i + len, i + len)
			if
				not string.match(before, "%a")
				and not string.match(after, "%a")
				and nameHash(string.sub(text, i, i + len - 1)) == hash
			then
				return len .. ":" .. hash
			end
		end
	end
	return nil
end

-- Every script under the folders `src/` maps to (default.project.json).
local function shippedScripts()
	local roots = { Server, Shared }
	local late = game:GetService("ServerStorage"):FindFirstChild("LateData")
	local first = game:GetService("ReplicatedFirst")
	local starter = game:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
	for _, root in { late, first, starter and starter:FindFirstChild("Client") } do
		if root then
			table.insert(roots, root)
		end
	end
	local list = {}
	for _, root in roots do
		if root:IsA("LuaSourceContainer") then
			table.insert(list, root)
		end
		for _, d in root:GetDescendants() do
			if d:IsA("LuaSourceContainer") then
				table.insert(list, d)
			end
		end
	end
	return list
end

local function folderPlayer(cleanup, name)
	local p = Instance.new("Folder")
	p.Name = "ServerTestRulesAudit_" .. name
	p:SetAttribute("UserId", UID + #cleanup + 1)
	p.Parent = Workspace
	table.insert(cleanup, p)
	return p
end

function Tests.make(_deps)
	local out = {}

	------------------------------------------------------------------------------------------------------------------------
	-- Kind f: section 5 names
	------------------------------------------------------------------------------------------------------------------------
	function out.rules_audit_names()
		local r, flag = H.report("rules_audit_names")

		-- CORE-03 / SIDE-02: no shipped script holds a listed source name in plain text. Source reads only with plugin
		-- rights (Studio edit mode), not in a play server or the lune runner: checked only where it is readable.
		local scripts, read, hits = shippedScripts(), 0, {}
		for _, s in scripts do
			local readable, source = pcall(function()
				return s.Source
			end)
			if readable and type(source) == "string" then
				read += 1
				local key = sourceWordIn(string.lower(source))
				if key then
					table.insert(hits, s:GetFullName() .. " " .. key)
				end
			end
		end
		r.metrics.scripts_found = #scripts
		r.metrics.scripts_read = read
		if read > 0 then
			flag("no_plain_real_names_in_tests", #hits == 0, table.concat(hits, ", "), "")
		else
			r.metrics.source_unreadable = true
		end

		-- CORE-04: World 2 character and series ids hold no word of the real name (design doc section 5, ids are saves).
		local catalogTests = require(script.Parent.CatalogTests)
		local catalog = require(Shared.CharacterCatalog)
		local series = require(Shared.SeriesCatalog)
		local ids = {}
		for _, spec in catalog.Everything() do
			if spec.World == 2 then
				table.insert(ids, spec.Id)
			end
		end
		for _, s in series.List do
			if s.World == 2 then
				table.insert(ids, s.Id)
			end
		end
		table.sort(ids)
		flag("world2_ids_found", #ids >= 40, #ids, 40)
		-- Owner 2026-11-30 (design doc 5 "World 2 ids kept", rulings-2026-11-30 CORE-04): these 34 ids stay as they are
		-- (ids are save keys: no rename, no migration). They are allowed by name; every other World 2 id is still checked.
		local KEPT = {
			dan_granny = true,
			kaiju = true,
			kaiju_axe = true,
			kaiju_blade = true,
			kaiju_captain = true,
			kaiju_hero = true,
			kaiju_ice = true,
			kaiju_nine = true,
			punch = true,
			punch_cyborg = true,
			punch_fist = true,
			punch_monster = true,
			punch_psychic = true,
			punch_rider = true,
			punch_serpent = true,
			punch_speed = true,
			punch_void = true,
			saw = true,
			saw_blood = true,
			saw_bomb = true,
			saw_control = true,
			saw_fox = true,
			saw_hero = true,
			saw_katana = true,
			saw_nervous = true,
			solo = true,
			solo_ant = true,
			solo_beast = true,
			solo_blade = true,
			solo_flame = true,
			solo_goliath = true,
			solo_mage = true,
			solo_monarch = true,
			solo_vice = true,
		}
		local kept = 0
		for _ in KEPT do
			kept += 1
		end
		flag("world2_kept_ids_are_the_34", kept == 34, kept, 34)
		local bad = {}
		for _, id in ids do
			if not KEPT[id] and catalogTests.realNameIn(string.lower(id), W2_SOURCE_WORDS) then
				table.insert(bad, id)
			end
		end
		flag("world2_ids_hold_no_source_word", #bad == 0, table.concat(bad, ","), "")
		return r
	end

	------------------------------------------------------------------------------------------------------------------------
	-- Kind e: Money, Gems, odds, policy, boards
	------------------------------------------------------------------------------------------------------------------------
	function out.rules_audit_arith()
		local r, flag = H.report("rules_audit_arith")
		local cleanup = {}
		local function section(name, body)
			local ok, err = xpcall(body, debug.traceback)
			flag(name .. "_completed", ok, ok and 1 or tostring(err))
		end
		local Money = require(Server.MoneyService)
		local Gacha = require(Server.GachaService)
		local Catalog = require(Shared.CharacterCatalog)

		-- CORE-06: the upgrade tree, set up first, makes Money a NumberValue (an IntValue stops at about 9.2e18).
		section("upgrade_money", function()
			local Upgrade = require(Server.UpgradeService)
			local p = folderPlayer(cleanup, "UpgradeFirst")
			Upgrade.Setup(p)
			local stats = p:FindFirstChild("leaderstats")
			local value = stats and stats:FindFirstChild("Money")
			flag(
				"upgrade_setup_makes_number_money",
				value ~= nil and value:IsA("NumberValue"),
				value and value.ClassName,
				"NumberValue"
			)
		end)

		-- CORE-07: every listed chance can be drawn at its exact odds (design doc 4.2 min(1, luck / Chance)); the six finer than
		-- 2^-53 through the staged draw, every other one as before. Fixed Chance values are never changed for this.
		section("odds_reachable", function()
			local GachaConfig = require(Shared.GachaConfig)
			flag("draw_hits_exists", type(GachaConfig.Hits) == "function" and type(GachaConfig.Roll) == "function")
			if type(GachaConfig.Hits) ~= "function" then
				return
			end
			-- A stand-in for Random: hands out `values` in order, then 0.5. Draws counts the calls.
			local function scripted(values)
				local rng = { Draws = 0 }
				function rng:NextNumber()
					self.Draws += 1
					local v = values[self.Draws]
					return v == nil and 0.5 or v
				end
				return rng
			end
			local function hits(p, values)
				local rng = scripted(values)
				return GachaConfig.Hits(rng, p) == true, rng.Draws
			end
			-- The largest value `draw` (1-based) may take and still hit, every other draw 0: bisected over [0, 1].
			local function threshold(p, draw, draws)
				local lo, hi = 0, 1
				for _ = 1, 200 do
					local mid = (lo + hi) / 2
					if mid == lo or mid == hi then
						break
					end
					local values = table.create(draws, 0)
					values[draw] = mid
					if hits(p, values) then
						lo = mid
					else
						hi = mid
					end
				end
				return hi -- the first value that misses: P(draw < hi) = hi
			end
			local count, tiny = 0, 0
			for _, spec in Catalog.Everything() do
				if spec.Rollable and type(spec.Chance) == "number" and spec.Chance > 1 then
					count += 1
					local p = 1 / spec.Chance
					local allZero, draws = hits(p, table.create(64, 0))
					local isTiny = p < 2 ^ -53
					tiny += isTiny and 1 or 0
					if p < GachaConfig.DRAW_STEP then
						-- The draw's exact probability, from its stages: each stage's pass share times the last one's.
						local exact = 1
						for d = 1, draws do
							exact *= threshold(p, d, draws)
						end
						local label = isTiny and "draw_exact_odds_" or "draw_odds_unchanged_"
						flag(
							label .. spec.Id,
							allZero and math.abs(exact - p) <= p * 1e-9,
							("%.17g"):format(exact),
							("%.17g"):format(p)
						)
					else
						-- One draw, as before: hits just below p, misses at p.
						local below = hits(p, { p * (1 - 2 ^ -52), 0, 0, 0 })
						local at = hits(p, { p, 0, 0, 0 })
						flag("draw_odds_unchanged_" .. spec.Id, allZero and below and not at and draws == 1, draws, 1)
					end
					if isTiny then
						flag("draw_reaches_tiny_chance_" .. spec.Id, allZero, draws, "hit")
						-- Through the real roll, rarest first: one sure miss for every rarer check, then all zeros.
						local world = spec.World or 1
						local values = {}
						for _, other in Catalog.Rollable(world) do
							if other.Id == spec.Id then
								break
							end
							table.insert(values, 0.9999999)
						end
						for _ = 1, draws do
							table.insert(values, 0)
						end
						local rolled = GachaConfig.Roll(scripted(values), 1, world)
						flag("roll_can_return_" .. spec.Id, rolled == spec.Id, tostring(rolled), spec.Id)
					end
				end
			end
			flag("listed_odds_are_reachable_found", count > 0 and tiny == 6, tiny, 6)
		end)

		-- CORE-08: an award adds exactly what it says, past 2^53 too (none lost, none made).
		section("money_whole_dollars", function()
			for _, start in { BIG, BIG + 2 } do
				local p = folderPlayer(cleanup, "Whole" .. (start - BIG))
				local money = Money.Setup(p)
				money.Value = start
				Money.Award(p, 1)
				local tag = start == BIG and "money_keeps_whole_dollars" or "money_keeps_whole_dollars_plus_2"
				local gained = minus(moneyNow(Money, p), start)
				flag(tag, gained == 1, gained, 1)
			end
		end)

		-- W2-03: a price subtracts exactly its amount past 2^53 (a $150-class tile is not free or dearer).
		section("price_exact_past_2_53", function()
			local Upgrade = require(Server.UpgradeService)
			local Tree = require(Shared.UpgradeTree)
			local p = folderPlayer(cleanup, "Price")
			local money = Money.Setup(p)
			Upgrade.Setup(p)
			local start = 2 ^ 60
			money.Value = start
			local state = { Owned = Upgrade.Owned(p), Money = start, BestTrack = 0, TrackCount = Upgrade.TrackCount() }
			local tile = nil
			for _, t in Tree.Tiles() do
				local price = Tree.Price(t.Id)
				if Tree.CanBuy(state, t.Id) and price and price % 256 ~= 0 then
					tile = t.Id
					break
				end
			end
			flag("price_tile_found", tile ~= nil)
			if not tile then
				return
			end
			local price = Tree.Price(tile)
			local bought = Upgrade.Buy(p, tile)
			flag("price_tile_bought", bought == true, tostring(bought), "true")
			local paid = minus(start, moneyNow(Money, p))
			flag("money_exact_past_2_53", paid == price, paid, price)
		end)

		-- ECON-08, design doc 4.41 "Huge balances" (owner 2026-11-30): a spare-copy sale never pays $0 below the cap and
		-- always goes through (the copy is taken, nothing is lost). Both Money modes are checked, each forced inside a
		-- scoped block that puts Shared/BigMoney.LIVE back even if a check errors (every service reads the module field at
		-- call time, so the toggle takes effect):
		--   LIVE on: below the cap the exact price; at the cap what fits under it (the room left, possibly $0).
		--   LIVE off (the rollback): below the cap the nearest storable amount to the price, at least one storable step,
		--   never $0; at the cap what fits, possibly $0.
		section("bag_sale_huge", function()
			local Bag = require(Shared.BagConfig)
			local common = nil
			for _, spec in Catalog.Rollable() do
				if spec.Rarity == "Common" then
					common = spec
					break
				end
			end
			flag("bag_common_found", common ~= nil)
			if not common then
				return
			end
			local price = Bag.SELL_PRICE.Common
			local CAP = 1e30 -- the double the game has always capped at (design doc 4.41)

			-- One player with 1 spare Common; `setBalance(p, money)` sets the balance; returns what the sale did.
			local function sellAt(name, setBalance)
				local p = folderPlayer(cleanup, "BagHuge" .. name)
				Gacha.Setup(p)
				local money = Money.Setup(p)
				Gacha.Grant(p, common.Id)
				p.GachaData[common.Id]:SetAttribute("Copies", 1)
				p:SetAttribute("DataLoaded", true)
				setBalance(p, money)
				local start = moneyNow(Money, p)
				local ok = Gacha.SellSpares(p, common.Id, 1)
				local after = moneyNow(Money, p)
				return ok, minus(after, start), Gacha.Copies(p, common.Id), minus(after, CAP), money
			end
			local function withLive(live, body)
				local saved = BigMoney.LIVE
				BigMoney.LIVE = live
				local ok, err = xpcall(body, debug.traceback)
				BigMoney.LIVE = saved
				flag(
					"bag_sale_live_restored_" .. tostring(live),
					BigMoney.LIVE == saved,
					tostring(BigMoney.LIVE),
					saved
				)
				if not ok then
					error(err, 0)
				end
			end

			withLive(true, function()
				local ok, paid, copies, over = sellAt("LiveOn", function(_, money)
					money.Value = 2 ^ 60
				end)
				flag("bag_sale_at_huge_money_live_goes_through", ok == true, tostring(ok), "true")
				flag("bag_sale_at_huge_money_live_takes_copy", copies == 0, copies, 0)
				flag("bag_sale_at_huge_money_live_pays_exact", paid == price, paid, price)

				-- $1 under the cap: what fits is $1 (the Common price is more than that)
				ok, paid, copies, over = sellAt("LiveNearCap", function(p, money)
					money.Value = CAP
					Money.Adjust(p, -1)
				end)
				local fits = math.min(price, 1)
				flag("bag_sale_near_cap_live_goes_through", ok == true, tostring(ok), "true")
				flag("bag_sale_near_cap_live_takes_copy", copies == 0, copies, 0)
				flag("bag_sale_near_cap_live_pays_what_fits", paid == fits, paid, fits)
				flag("bag_sale_near_cap_live_ends_at_cap", over == 0, over, 0)

				ok, paid, copies, over = sellAt("LiveCap", function(_, money)
					money.Value = CAP
				end)
				flag("bag_sale_at_cap_live_goes_through", ok == true, tostring(ok), "true")
				flag("bag_sale_at_cap_live_takes_copy", copies == 0, copies, 0)
				flag("bag_sale_at_cap_live_pays_zero", paid == 0, paid, 0)
				flag("bag_sale_at_cap_live_stays_at_cap", over == 0, over, 0)
			end)

			withLive(false, function()
				local start = 2 ^ 60
				local ok, paid, copies, _, money = sellAt("LiveOff", function(_, m)
					m.Value = start
				end)
				-- One storable step at `start`: 2^(exponent - 53) with math.frexp's exponent.
				local _, exponent = math.frexp(start)
				local step = 2 ^ (exponent - 53)
				local want = math.max(step, math.floor(price / step + 0.5) * step)
				local rise = money.Value - start
				flag("bag_sale_at_huge_money_goes_through", ok == true, tostring(ok), "true")
				flag("bag_sale_at_huge_money_takes_copy", copies == 0, copies, 0)
				flag("bag_sale_at_huge_money_loses_nothing", money.Value >= start, rise, 0)
				flag(
					"bag_sale_at_huge_money_pays_nearest_storable",
					rise == want and rise > 0 and paid == rise,
					rise,
					want
				)

				local over
				ok, paid, copies, over = sellAt("OffCap", function(_, m)
					m.Value = CAP
				end)
				flag("bag_sale_at_cap_goes_through", ok == true, tostring(ok), "true")
				flag("bag_sale_at_cap_takes_copy", copies == 0, copies, 0)
				flag("bag_sale_at_cap_pays_zero", paid == 0, paid, 0)
				flag("bag_sale_at_cap_stays_at_cap", over == 0, over, 0)
			end)
		end)

		-- ECON-11: a WinPad touch pays nothing outside a won race (the race already pays at its finish).
		section("winpad_touch", function()
			local seam = type(Money.PadTouched) == "function"
			flag("winpad_touch_handler_exposed", seam, "MoneyService.PadTouched", "function")
			if not seam then
				return
			end
			local CollectionService = game:GetService("CollectionService")
			local pad = Instance.new("Part")
			pad.Name = "ServerTestRulesAuditPad"
			pad:SetAttribute("Cash", 100)
			CollectionService:AddTag(pad, "WinPad")
			pad.Parent = Workspace
			table.insert(cleanup, pad)
			local p = folderPlayer(cleanup, "Pad")
			local money = Money.Setup(p)
			local before = money.Value
			Money.PadTouched(p, pad)
			flag("winpad_touch_pays_nothing_in_npc_run", money.Value == before, money.Value, before)
		end)

		-- ECON-15: a failed policy read on a gem prompt does not switch off paid Luck the join read allowed.
		section("policy_prompt", function()
			local Shop = require(Server.ShopService)
			local Pass = require(Server.PassService)
			local Monetization = require(Shared.MonetizationConfig)
			local p = folderPlayer(cleanup, "Policy")
			p:SetAttribute("DataLoaded", true)
			p:SetAttribute("PaidRandomRestricted", false)
			local ok, err = pcall(function()
				Shop.SetPrompt(function() end)
				Shop.SetPolicy(function()
					error("policy down")
				end)
				Shop.PromptGems(p, Monetization.GemPacks[1].Id)
			end)
			Shop.SetPolicy(nil)
			Shop.SetPrompt(nil)
			flag("policy_prompt_ran", ok, ok and 1 or tostring(err))
			flag(
				"policy_failed_prompt_read_keeps_allowed",
				Pass.PaidLuckAllowed(p) == true,
				tostring(p:GetAttribute("PaidRandomRestricted")),
				"false"
			)
		end)

		-- SIDE-04: a Gem spend or award moves the balance by exactly its amount at 1e18.
		section("gems_huge", function()
			local p = folderPlayer(cleanup, "Gems")
			p:SetAttribute("Gems", 1e18)
			local before = gemsNow(Money, p)
			local spent = Money.SpendGems(p, 45)
			local taken = minus(before, gemsNow(Money, p))
			flag("gems_cap_keeps_whole_numbers_spend", spent ~= nil and taken == 45, taken, 45)
			before = gemsNow(Money, p)
			Money.AddGems(p, 30)
			local added = minus(gemsNow(Money, p), before)
			flag("gems_cap_keeps_whole_numbers_add", added == 30, added, 30)
		end)

		-- W2-04: the MONEY EARNED board still orders players past 9e18.
		section("board_order", function()
			local Board = require(Server.LeaderboardService)
			local a, b = folderPlayer(cleanup, "BoardA"), folderPlayer(cleanup, "BoardB")
			a:SetAttribute("MoneyEarned", 1e19)
			b:SetAttribute("MoneyEarned", 1e20)
			local sa, sb = Board.Scores(a).MoneyEarned, Board.Scores(b).MoneyEarned
			flag("money_earned_board_orders_past_9e18", sb > sa, ("%.17g vs %.17g"):format(sb, sa), "b > a")
		end)

		for _, item in cleanup do
			pcall(function()
				item:Destroy()
			end)
		end
		return r
	end

	------------------------------------------------------------------------------------------------------------------------
	-- Kind e: boss events
	------------------------------------------------------------------------------------------------------------------------
	function out.rules_audit_boss()
		local r, flag = H.report("rules_audit_boss")
		local cleanup = {}
		local function eq(name, actual, expected)
			flag(name, actual == expected, actual, expected)
		end
		local function section(name, body)
			local ok, err = xpcall(body, debug.traceback)
			flag(name .. "_completed", ok, ok and 1 or tostring(err))
		end
		local S, Cfg = require(Server.BossEventService), require(Shared.BossEventConfig)
		local Shop = require(Server.ShopService)
		local Monetization = require(Shared.MonetizationConfig)
		local gacha, sidekick = require(Server.GachaService), require(Server.SidekickService)
		local rollable = require(Shared.CharacterCatalog).Rollable()
		local oldHooks = table.clone(S.Hooks)

		local module = Server.PlayerData:Clone()
		module.Name, module.Parent = "ServerTestRulesAuditData", Server
		table.insert(cleanup, module)
		local data = require(module)
		local store = H.store()
		data.SetStore(store)

		local clock = T0
		local nextId, online, ids = UID + 500, {}, {}
		local function fighter()
			nextId += 1
			store.data[data.KeyFor(nextId)] = { Version = 19 }
			local p = H.player(cleanup, nextId)
			ids[p], online[nextId] = nextId, p
			data.Load(p, nextId)
			gacha.Grant(p, rollable[1].Id)
			local _, entry = sidekick.Grant(p, "side_knight")
			sidekick.Equip(p, rollable[1].Id, entry)
			return p
		end
		local function install()
			S.Hooks.DamageMulti = function()
				return 1
			end
			for _, name in { "Arrive", "Depart", "Chat", "MoveChat", "RewardPopup", "BossHits" } do
				S.Hooks[name] = function() end
			end
			S.Hooks.PayStage = function()
				return true
			end
			S.Hooks.StartRun = function(_, team, lane)
				local run = { TargetSpeed = 0, Waiting = false, Team = team, Lane = lane, Slot = 1, Revives = {} }
				run.Stamina = table.create(3, 100)
				function run:Destroy() end
				function run:ReviveAt(seconds)
					table.insert(self.Revives, seconds)
				end
				return run
			end
		end
		local function to(t)
			clock = T0 + t
			S.Advance(clock)
		end
		S.SetClock(function()
			return clock
		end)

		-- BOSS-01: leave then rejoin before 3:00 gives the boss no HP back beyond the leaver's own 7,500 share.
		section("leave_rejoin", function()
			clock = T0
			S.Reset(T0)
			install()
			S.Start("Test")
			local HP = Cfg.HpPerPlayer
			local FIGHT = Cfg.PrepSeconds + Cfg.IntroSeconds
			local a, b = fighter(), fighter()
			S.Join(a)
			S.Join(b)
			to(FIGHT)
			for _ = 1, 10000 do
				if S.State().Hp <= HP / 2 or not S.IsIn(a) then
					break
				end
				S.RecordHit(a)
			end
			local low = S.State().Hp
			flag("test_low_boss", low <= HP / 2 and low > 1 and S.IsIn(a), low, HP / 2)
			S.Leave(b, "Left")
			eq("leave_floor_of_1", S.State().Hp, 1)
			local rejoined = S.Join(b)
			flag("rejoin_allowed_before_close", rejoined == true, tostring(rejoined), "true")
			flag("low_leave_rejoin_keeps_hp", S.State().Hp <= low, S.State().Hp, low)
		end)

		-- BOSS-02: a credit whose receipt no save has confirmed is not spendable (one purchase, one event).
		section("unsaved_credit", function()
			clock = T0
			S.Reset(T0)
			install()
			local failSave = false
			Shop.SetPlayers({
				GetPlayerByUserId = function(_, id)
					return online[id]
				end,
			})
			Shop.SetSave(function(p)
				if failSave then
					return false
				end
				return data.Save(p, ids[p], false)
			end)
			local p = fighter()
			failSave = true
			local decision = Shop.ProcessReceipt({
				PlayerId = ids[p],
				ProductId = Monetization.BossSpawn.ProductId,
				PurchaseId = "rules-audit-boss-1",
			})
			eq("fail_retry", decision, Enum.ProductPurchaseDecision.NotProcessedYet)
			eq("fail_credit_kept", p:GetAttribute("BossCredit") or 0, 1)
			eq("fail_unsaved_credit_not_spendable", (Shop.UseBossCredit(p)), false)
			eq("fail_unsaved_no_event", ReplicatedStorage:GetAttribute("BossEventPhase") ~= nil, false)
			failSave = false
		end)

		pcall(function()
			for _, name in { "SetPlayers", "SetSave", "SetPrompt", "SetPolicy" } do
				Shop[name](nil)
			end
		end)
		pcall(function()
			for name in S.Hooks do
				S.Hooks[name] = oldHooks[name]
			end
			for name, fn in oldHooks do
				S.Hooks[name] = fn
			end
			S.SetClock(nil)
			S.Reset(workspace:GetServerTimeNow())
		end)
		for _, item in cleanup do
			pcall(function()
				item:Destroy()
			end)
		end
		return r
	end

	return out
end

return Tests
