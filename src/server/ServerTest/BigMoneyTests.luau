--!nonstrict
-- BRIEF: exact big Money and Gems (docs/BIG_MONEY_DESIGN.md; design doc 4.41 "Huge balances", owner 2026-11-30: a wider
-- format approved by the owner 2026-11-30). Live: Shared/BigMoney.LIVE = true.
-- Scenarios (Scenarios.luau registers them):
--   bigmoney: the pure module against a decimal-string oracle (add, sub, compare, mul, text, nearest double, scale).
--   bigmoney_service: MoneyService with LIVE forced on (exact awards, spends, Gems, save fields, stale-text rule) and
--     forced off (today's doubles, no save fields), on Folder players.
--   bigmoney_live: rules_audit_arith with LIVE forced on (CORE-08, W2-03, SIDE-04 must pass there).
-- Offline: lune run tools/lune/server_scenarios <1|2> BigMoneyTests.bigmoney (and the others); with :make,
--   BigMoneyTests.live_<scenario>:make runs any of data, save_records, economy, bag, gacha, shop_purchases,
--   rules_audit_arith with LIVE forced on.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local H = require(script.Parent.AcceptanceSupport)
local BigMoney = require(ReplicatedStorage.Shared.BigMoney)
local Server = script.Parent.Parent

local Tests = {}

local UID = 990142000
local TWO53 = 2 ^ 53

-- Runs `body` with BigMoney.LIVE set to `live`, then puts the flag back, also when body errors.
local function withLive(live, body)
	local old = BigMoney.LIVE
	BigMoney.LIVE = live
	local ok, err = xpcall(body, debug.traceback)
	BigMoney.LIVE = old
	if not ok then
		error(err, 0)
	end
end

-- Deterministic draws (Park-Miller: every product stays below 2^53)
local function rng(seed)
	local state = seed
	return function(lo, hi)
		state = (state * 16807) % 2147483647
		return lo + state % (hi - lo + 1)
	end
end

-- Decimal-string oracle on non-negative digit strings ------------------------------------------------------------------

local function strip(s)
	return string.match(s, "^0*(%d-)$") ~= "" and string.match(s, "^0*(%d-)$") or "0"
end

local function strCompare(a, b)
	a, b = strip(a), strip(b)
	if #a ~= #b then
		return #a < #b and -1 or 1
	end
	return a == b and 0 or (a < b and -1 or 1)
end

local function strAdd(a, b)
	local out, carry = {}, 0
	local i, j = #a, #b
	while i >= 1 or j >= 1 or carry > 0 do
		local t = (i >= 1 and tonumber(string.sub(a, i, i)) or 0)
			+ (j >= 1 and tonumber(string.sub(b, j, j)) or 0)
			+ carry
		table.insert(out, 1, tostring(t % 10))
		carry = t >= 10 and 1 or 0
		i -= 1
		j -= 1
	end
	return strip(table.concat(out))
end

local function strSubPos(a, b) -- a >= b
	local out, borrow = {}, 0
	local i, j = #a, #b
	while i >= 1 do
		local t = tonumber(string.sub(a, i, i)) - (j >= 1 and tonumber(string.sub(b, j, j)) or 0) - borrow
		borrow = t < 0 and 1 or 0
		table.insert(out, 1, tostring(t < 0 and t + 10 or t))
		i -= 1
		j -= 1
	end
	return strip(table.concat(out))
end

local function strSub(a, b) -- signed text
	local c = strCompare(a, b)
	if c == 0 then
		return "0"
	elseif c > 0 then
		return strSubPos(strip(a), strip(b))
	end
	return "-" .. strSubPos(strip(b), strip(a))
end

local function strMul(a, b)
	local digits = {}
	for i = 1, #a + #b do
		digits[i] = 0
	end
	for i = #a, 1, -1 do
		for j = #b, 1, -1 do
			local k = i + j
			local t = digits[k] + tonumber(string.sub(a, i, i)) * tonumber(string.sub(b, j, j))
			digits[k] = t % 10
			digits[k - 1] += math.floor(t / 10)
		end
	end
	for k = #digits, 2, -1 do -- settle carries
		if digits[k] >= 10 then
			digits[k - 1] += math.floor(digits[k] / 10)
			digits[k] %= 10
		end
	end
	local parts = {}
	for k = 1, #digits do
		parts[k] = tostring(digits[k])
	end
	return strip(table.concat(parts))
end

local function randomDigits(draw, maxLength)
	local length = draw(1, maxLength)
	local kind = draw(1, 6)
	local parts = {}
	for i = 1, length do
		if kind == 1 then
			parts[i] = "9" -- carry chains
		elseif kind == 2 then
			parts[i] = i == 1 and "1" or "0" -- borrow chains
		else
			parts[i] = tostring(draw(0, 9))
		end
	end
	return strip(table.concat(parts))
end

------------------------------------------------------------------------------------------------------------------------

function Tests.bigmoney()
	local r, flag = H.report("bigmoney")
	local B = BigMoney
	local started = os.clock()

	flag("live_on_owner_2026_11_30", B.LIVE == true, tostring(B.LIVE), "true")

	-- Constructors and refusals
	local good = {
		{ 0, "0" },
		{ 1, "1" },
		{ -5, "-5" },
		{ TWO53 - 1, "9007199254740991" },
		{ TWO53, "9007199254740992" },
		{ 2 ^ 60, "1152921504606846976" },
		{ 1e30, "1000000000000000019884624838656" }, -- the double 1e30, the cap
		{ "000123", "123" },
		{ "-0", "0" },
		{ "9007199254740993", "9007199254740993" },
	}
	local wrong = 0
	for _, case in good do
		local v = B.from(case[1])
		if v == nil or B.toString(v) ~= case[2] then
			wrong += 1
		end
	end
	flag("from_and_text", wrong == 0, wrong, 0)
	local refused = 0
	for _, bad in { 1.5, 0 / 0, math.huge, -math.huge, "12a", "", "1e5", " 1", "+1", string.rep("9", 41), {}, true } do
		if B.from(bad) == nil then
			refused += 1
		end
	end
	flag("from_refuses_junk", refused == 12, refused, 12)

	-- add, sub, compare, text against the oracle
	local draw = rng(20261130)
	local addWrong, subWrong, cmpWrong, textWrong, mulWrong, numberWrong = 0, 0, 0, 0, 0, 0
	for _ = 1, 3000 do
		local a, b = randomDigits(draw, 31), randomDigits(draw, 31)
		local A, Bv = B.parse(a), B.parse(b)
		if B.toString(A) ~= a then
			textWrong += 1
		end
		if B.toString(B.add(A, Bv)) ~= strAdd(a, b) then
			addWrong += 1
		end
		if B.toString(B.sub(A, Bv)) ~= strSub(a, b) then
			subWrong += 1
		end
		-- signed: (a - b) + b == a, and -(b) compares below a non-negative a
		if B.toString(B.add(B.sub(A, Bv), Bv)) ~= a then
			subWrong += 1
		end
		if B.compare(A, Bv) ~= strCompare(a, b) or B.compare(B.sub(B.ZERO, Bv), A) > 0 and not B.isZero(Bv) then
			cmpWrong += 1
		end
		if B.toNumber(A) ~= tonumber(a) then -- tonumber reads decimal text to the nearest double
			numberWrong += 1
		end
	end
	for _ = 1, 300 do
		local a, b = randomDigits(draw, 16), randomDigits(draw, 15)
		if B.toString(B.mul(a, b)) ~= strMul(a, b) then
			mulWrong += 1
		end
	end
	flag("add_matches_oracle", addWrong == 0, addWrong, 0)
	flag("sub_matches_oracle", subWrong == 0, subWrong, 0)
	flag("compare_matches_oracle", cmpWrong == 0, cmpWrong, 0)
	flag("text_round_trip", textWrong == 0, textWrong, 0)
	flag("mul_matches_oracle", mulWrong == 0, mulWrong, 0)
	flag("nearest_double_matches_tonumber", numberWrong == 0, numberWrong, 0)

	-- Nearest double: ties to even, and every whole double comes back as itself
	local ties = {
		{ "9007199254740993", TWO53 }, -- 2^53 + 1: tie, even is 2^53
		{ "9007199254740995", TWO53 + 4 }, -- 2^53 + 3: tie, even is 2^53 + 4
		{ "18014398509481986", 2 ^ 54 }, -- 2^54 + 2: tie, even is 2^54
		{ "18014398509481990", 2 ^ 54 + 8 }, -- 2^54 + 6: tie, even is 2^54 + 8
		{ "18014398509481987", 2 ^ 54 + 4 }, -- above the tie
		{ "-9007199254740995", -(TWO53 + 4) },
	}
	local tieWrong = 0
	for _, case in ties do
		if B.toNumber(case[1]) ~= case[2] then
			tieWrong += 1
		end
	end
	flag("nearest_double_ties_to_even", tieWrong == 0, tieWrong, 0)
	local tripWrong = 0
	for _ = 1, 2000 do
		local x = math.floor(math.ldexp(1 + draw(0, 2 ^ 30) / 2 ^ 30, draw(0, 99)))
		local v = B.from(x)
		if B.toNumber(v) ~= x or B.toString(v) ~= string.format("%.0f", x) then
			tripWrong += 1
		end
	end
	flag("whole_doubles_round_trip", tripWrong == 0, tripWrong, 0)

	-- Exactness past 2^53: the findings' own sums
	flag("plus_one_past_2_53", B.toString(B.add(TWO53, 1)) == "9007199254740993")
	flag("small_price_at_2_60", B.toString(B.sub(2 ^ 60, 150)) == "1152921504606846826")
	flag("gem_spend_at_1e18", B.toString(B.sub(1e18, 45)) == "999999999999999955")
	flag("sale_at_2_60", B.toNumber(B.sub(B.add(2 ^ 60, 2), 2 ^ 60)) == 2)

	-- Scale: 6 decimals, half up, then toward zero
	local scaleCases = {
		{ 10, 0.7, "7" }, -- the double 0.7 is a hair under: read as the decimal 0.7
		{ 3, 1.1, "3" },
		{ 1000, 1.1, "1100" },
		{ 999, 1.5, "1498" }, -- 1498.5 rounds toward zero
		{ 7, 0, "0" },
		{ "9007199254740993", 2, "18014398509481986" },
		{ "9007199254740993", 1, "9007199254740993" },
		{ 2 ^ 60, 1.5, "1729382256910270464" },
		{ 100, 1.1 * 2 * 3, "660" }, -- 6.6000000000000005 is read as 6.6
		{ 5, 0.0000004, "0" }, -- under half a millionth: 0
		{ 1000000, 0.0000005, "1" }, -- half a millionth rounds up to one
	}
	local scaleWrong = {}
	for _, case in scaleCases do
		local got = B.scale(case[1], case[2])
		if got == nil or B.toString(got) ~= case[3] then
			table.insert(scaleWrong, tostring(case[1]) .. "x" .. tostring(case[2]) .. "=" .. tostring(got))
		end
	end
	flag("scale_rules", #scaleWrong == 0, table.concat(scaleWrong, " "), "")
	flag(
		"scale_refuses_bad_multiplier",
		B.scale(1, -1) == nil and B.scale(1, 0 / 0) == nil and B.scale(1, 1e10) == nil and B.scale(1, "2") == nil
	)
	local doubleWrong = 0
	for _ = 1, 300 do
		local a = randomDigits(draw, 31)
		if not B.eq(B.scale(a, 2), B.add(a, a)) then
			doubleWrong += 1
		end
	end
	flag("scale_by_two_is_add", doubleWrong == 0, doubleWrong, 0)

	-- Helpers
	flag("commas", B.commas("9007199254740993") == "9,007,199,254,740,993" and B.commas(0) == "0")
	flag("commas_negative", B.commas(-1234) == "-1,234" and B.commas(123) == "123")
	flag("clamp", B.eq(B.clamp(-3, 0, 10), 0) and B.eq(B.clamp(11, 0, 10), 10) and B.eq(B.clamp(4, 0, 10), 4))
	local x = B.from(TWO53)
	B.add(x, 1)
	B.sub(x, 1)
	flag("values_are_immutable", B.toString(x) == "9007199254740992")
	flag("is", B.is(x) and not B.is(5) and not B.is("5"))
	flag("tostring_metamethod", tostring(B.from("12345678901234567890")) == "12345678901234567890")

	-- Speed: what an award costs (add + nearest double) at a 1e29 balance
	local balance = B.parse("12345678901234567890123456789")
	local t0 = os.clock()
	for _ = 1, 10000 do
		balance = B.add(balance, 100)
		B.toNumber(balance)
	end
	local perAward = (os.clock() - t0) / 10000
	r.metrics.award_microseconds = math.floor(perAward * 1e6 * 100 + 0.5) / 100
	flag("award_under_50_microseconds", perAward < 50e-6, r.metrics.award_microseconds, 50)
	r.metrics.seconds = os.clock() - started
	return r
end

------------------------------------------------------------------------------------------------------------------------

local function folderPlayer(cleanup, name)
	local p = Instance.new("Folder")
	p.Name = "ServerTestBigMoney_" .. name
	p:SetAttribute("UserId", UID + #cleanup + 1)
	p.Parent = Workspace
	table.insert(cleanup, p)
	return p
end

function Tests.bigmoney_service()
	local r, flag = H.report("bigmoney_service")
	local Money = require(Server.MoneyService)
	local cleanup = {}
	local ok, err = xpcall(function()
		withLive(true, function()
			-- Awards: whole dollars land past 2^53; the leaderstat shows the nearest double
			local p = folderPlayer(cleanup, "Award")
			local money = Money.Setup(p)
			money.Value = TWO53
			p:SetAttribute("MoneyEarned", 0)
			local shown = Money.Award(p, 1)
			flag("award_exact", BigMoney.toString(Money.Balance(p)) == "9007199254740993")
			flag("award_shows_nearest", shown == TWO53 and money.Value == TWO53, money.Value, TWO53)
			flag("award_counts_earned", p:GetAttribute("MoneyEarned") == 1)
			Money.Award(p, 1)
			flag("second_award_exact", BigMoney.toString(Money.Balance(p)) == "9007199254740994")
			flag("second_award_shows", money.Value == TWO53 + 2, money.Value, TWO53 + 2)
			flag("award_refuses_junk", Money.Award(p, 0) == nil and Money.Award(p, 0 / 0) == nil)
			-- a sale (third argument) pays exactly too
			money.Value = 2 ^ 60
			Money.Award(p, 2, true)
			flag("sale_exact", BigMoney.toNumber(BigMoney.sub(Money.Balance(p), 2 ^ 60)) == 2)

			-- Other code writing the leaderstat (a rebirth reset, an old-style path) is taken as the new balance
			money.Value = 0
			flag("direct_write_adopted", BigMoney.isZero(Money.Balance(p)))
			money.Value = 500
			Money.Award(p, 1)
			flag("adopted_then_award", money.Value == 501 and BigMoney.eq(Money.Balance(p), 501))

			-- Spends: exact compare and subtract
			money.Value = TWO53
			Money.Award(p, 1) -- exact 2^53 + 1, shown 2^53
			flag("spend_exact", Money.Spend(p, TWO53) == 1 and BigMoney.eq(Money.Balance(p), 1))
			money.Value = TWO53 -- exact 2^53
			flag("spend_refuses_short", Money.Spend(p, TWO53 + 2) == nil and money.Value == TWO53)
			flag("spend_refuses_junk", Money.Spend(p, 0) == nil and Money.Spend(p, "5") == nil)
			money.Value = 2 ^ 60
			Money.Spend(p, 150)
			flag("spend_small_price_at_2_60", BigMoney.toNumber(BigMoney.sub(2 ^ 60, Money.Balance(p))) == 150)

			-- Cap: never past the double 1e30
			money.Value = 1e30
			Money.Award(p, 1e20)
			flag("award_caps", money.Value == 1e30 and BigMoney.eq(Money.Balance(p), 1e30))

			-- A sale at or near the cap (owner 2026-11-30, design doc 4.41): it goes through and pays what fits under the cap
			-- (possibly $0), the copies are gone and the balance is the cap, so a full bag can always be emptied. Auto sell
			-- at the cap sells the roll for $0 and the balance stays at the cap. A sale landing exactly on the cap pays in full.
			do
				local Gacha = require(Server.GachaService)
				local Relic = require(Server.RelicService)
				local Catalog = require(ReplicatedStorage.Shared.CharacterCatalog)
				local Bag = require(ReplicatedStorage.Shared.BagConfig)
				local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
				local common = nil
				for _, spec in Catalog.Rollable() do
					if spec.Rarity == "Common" then
						common = spec
						break
					end
				end
				local price = Bag.SELL_PRICE.Common
				local cap = BigMoney.toString(1e30)
				local seller = folderPlayer(cleanup, "CapSale")
				Gacha.Setup(seller)
				local cash = Money.Setup(seller)
				Gacha.Grant(seller, common.Id)
				seller.GachaData[common.Id]:SetAttribute("Copies", 3)
				seller:SetAttribute("DataLoaded", true)
				-- the exact balance: the cap (the double 1e30) plus `delta` (0 or a minus)
				local function capPlus(delta)
					-- a changed leaderstat resets the exact store when next read (an equal write would not)
					cash.Value = 0
					Money.Balance(seller)
					cash.Value = 1e30
					if delta ~= 0 then
						Money.Adjust(seller, delta)
					end
				end
				-- `left`: the copies expected after the sale
				local function gachaSale(label, delta, left, sell)
					capPlus(delta)
					local sold = sell()
					local after = BigMoney.toString(Money.Balance(seller))
					flag(
						"cap_" .. label .. "_sold_copies_gone_balance_cap",
						sold == true and Gacha.Copies(seller, common.Id) == left and after == cap,
						("sold=%s copies=%s/%s money=%s"):format(
							tostring(sold),
							Gacha.Copies(seller, common.Id),
							left,
							after
						)
					)
				end
				gachaSale("gacha_sale_at_cap", 0, 2, function()
					return (Gacha.SellSpares(seller, common.Id, 1))
				end)
				gachaSale("gacha_sale_near_cap", -(price - 1), 1, function() -- room for less than the price
					return (Gacha.SellSpares(seller, common.Id, 1))
				end)
				gachaSale("gacha_mass_sale_at_cap", 0, 0, function()
					return (Gacha.SellSparesMany(seller, { common.Id }))
				end)
				-- lands exactly on the cap: paid in full
				seller.GachaData[common.Id]:SetAttribute("Copies", 2)
				capPlus(-price)
				local landOk = Gacha.SellSpares(seller, common.Id, 1)
				flag(
					"cap_gacha_sale_to_cap_pays",
					landOk == true and BigMoney.toString(Money.Balance(seller)) == cap,
					BigMoney.toString(Money.Balance(seller)),
					cap
				)

				local relicRow = nil
				for _, list in RelicConfig.Bosses do
					for _, row in list do
						local spec = RelicConfig.Get(row.Id)
						if spec and not spec.Chest and Bag.SELL_PRICE[spec.Rarity] then
							relicRow = row
							break
						end
					end
					if relicRow then
						break
					end
				end
				flag("cap_relic_found", relicRow ~= nil)
				if relicRow then
					local holder = folderPlayer(cleanup, "CapRelic")
					local relicCash = Money.Setup(holder)
					local _, entry = Relic.Grant(holder, relicRow.Id)
					relicCash.Value = 1e30
					local sold = Relic.Sell(holder, entry)
					local kept = false
					for _, row in Relic.Snapshot(holder).Relics or {} do
						kept = kept or row.Entry == entry
					end
					flag(
						"cap_relic_sale_sold_gone_balance_cap",
						sold == true and not kept and BigMoney.toString(Money.Balance(holder)) == cap,
						("sold=%s kept=%s money=%s"):format(
							tostring(sold),
							tostring(kept),
							BigMoney.toString(Money.Balance(holder))
						)
					)
				end

				-- Auto sell at the cap: the roll is sold, no copy is added, the balance stays at the cap, and the roll reports
				-- what was paid (SoldFor $0, or the room left near the cap) with its own Sold flag; MoneyEarned counts only
				-- what was paid (owner 2026-11-30, 4.41: the server decides every number).
				local roller = folderPlayer(cleanup, "CapAutoSell")
				Gacha.Setup(roller)
				local rollCash = Money.Setup(roller)
				roller:SetAttribute("DataLoaded", true)
				roller:SetAttribute("AutoSell", true)
				roller:SetAttribute("AutoSellChance", Bag.MAX_SELL_CHANCE)
				local function soldRoll()
					for _ = 1, 50 do
						local id, _, _, _, soldFor, _, sold = Gacha.Roll(roller)
						if id and sold == true then
							return id, soldFor
						end
					end
					return nil, nil
				end
				rollCash.Value = 1e30
				roller:SetAttribute("MoneyEarned", 5)
				local soldId, soldFor = soldRoll()
				flag(
					"cap_auto_sell_for_zero_balance_cap",
					soldId ~= nil
						and Gacha.Copies(roller, soldId) == 0
						and BigMoney.toString(Money.Balance(roller)) == cap
						and rollCash.Value == 1e30,
					("sold=%s money=%s"):format(tostring(soldId), BigMoney.toString(Money.Balance(roller)))
				)
				flag("cap_auto_sell_reports_sold_for_zero", soldId ~= nil and soldFor == 0, tostring(soldFor), 0)
				flag(
					"cap_auto_sell_money_earned_unchanged",
					roller:GetAttribute("MoneyEarned") == 5,
					roller:GetAttribute("MoneyEarned"),
					5
				)
				-- one dollar of room: the sale reports $1 (every sell price is at least $2)
				rollCash.Value = 0
				Money.Balance(roller)
				rollCash.Value = 1e30
				Money.Adjust(roller, -1)
				local nearId, nearFor = soldRoll()
				flag(
					"cap_auto_sell_near_cap_reports_room_left",
					nearId ~= nil and nearFor == 1 and BigMoney.toString(Money.Balance(roller)) == cap,
					tostring(nearFor),
					1
				)
				flag(
					"cap_auto_sell_near_cap_money_earned_room_left",
					roller:GetAttribute("MoneyEarned") == 6,
					roller:GetAttribute("MoneyEarned"),
					6
				)
				-- below the cap the roll reports its full price, as before
				rollCash.Value = 1000
				local fullId, fullFor = soldRoll()
				local fullSpec = fullId and Catalog.Get(fullId)
				flag(
					"auto_sell_below_cap_reports_price",
					fullSpec ~= nil and fullFor == Bag.SELL_PRICE[fullSpec.Rarity],
					tostring(fullFor),
					fullSpec and Bag.SELL_PRICE[fullSpec.Rarity] or -1
				)
			end

			-- What a sale would pay, for the Backpack's sale dialog and mass-sell bar (owner 2026-11-30, "count only what's
			-- paid"): the server publishes MoneyRoom, the room left under the cap, only while it is under 2^53 (nil
			-- otherwise: no sale comes near it, and normal play replicates nothing new); the client shows
			-- BagConfig.Payout(total, room).
			do
				local Bag = require(ReplicatedStorage.Shared.BagConfig)
				local q = folderPlayer(cleanup, "Room")
				local qm = Money.Setup(q)
				qm.Value = 1000
				Money.Award(q, 1)
				flag(
					"room_nil_far_below_cap",
					q:GetAttribute("MoneyRoom") == nil,
					tostring(q:GetAttribute("MoneyRoom"))
				)
				qm.Value = 1e30
				-- Changed handlers run deferred in the engine, so a raw write by other code (Rebirth, Upgrade, Admin,
				-- PlayerData) updates MoneyRoom at the next resumption point
				task.wait()
				flag("room_zero_at_cap", q:GetAttribute("MoneyRoom") == 0, tostring(q:GetAttribute("MoneyRoom")), 0)
				Money.Adjust(q, -1) -- the shown double stays 1e30; the exact store moves
				flag(
					"room_follows_exact_store",
					q:GetAttribute("MoneyRoom") == 1,
					tostring(q:GetAttribute("MoneyRoom")),
					1
				)
				Money.Award(q, 2, true)
				flag(
					"room_after_sale_at_cap",
					q:GetAttribute("MoneyRoom") == 0,
					tostring(q:GetAttribute("MoneyRoom")),
					0
				)
				Money.Spend(q, 5)
				flag("room_after_spend", q:GetAttribute("MoneyRoom") == 5, tostring(q:GetAttribute("MoneyRoom")), 5)
				qm.Value = 0 -- a direct write (a rebirth)
				task.wait() -- Changed runs deferred: MoneyRoom follows at the next resumption point
				flag(
					"room_after_direct_write",
					q:GetAttribute("MoneyRoom") == nil,
					tostring(q:GetAttribute("MoneyRoom"))
				)
				local payout = Bag.Payout
				flag(
					"payout_preview",
					type(payout) == "function"
						and payout(10, nil) == 10
						and payout(10, 3) == 3
						and payout(10, 0) == 0
						and payout(10, -4) == 0
						and payout(10, "x") == 10,
					type(payout)
				)
			end

			-- Admin adjust: signed, held at 0
			money.Value = TWO53
			Money.Adjust(p, 3)
			flag("adjust_exact", BigMoney.toString(Money.Balance(p)) == "9007199254740995")
			Money.Adjust(p, -1e20)
			flag("adjust_floor_zero", money.Value == 0 and BigMoney.isZero(Money.Balance(p)))

			-- Gems
			local g = folderPlayer(cleanup, "Gems")
			g:SetAttribute("Gems", 1e18)
			flag("gems_spend_exact", Money.SpendGems(g, 45) ~= nil)
			flag("gems_spend_amount", BigMoney.toString(Money.GemsBalance(g)) == "999999999999999955")
			Money.AddGems(g, 30)
			flag("gems_add_exact", BigMoney.toString(Money.GemsBalance(g)) == "999999999999999985")
			flag("gems_attribute_nearest", g:GetAttribute("Gems") == 1e18, g:GetAttribute("Gems"), 1e18)
			g:SetAttribute("Gems", 40)
			flag("gems_spend_short", Money.SpendGems(g, 45) == nil and g:GetAttribute("Gems") == 40)
			flag("gems_small_unchanged", Money.SpendGems(g, 15) == 25 and Money.AddGems(g, 5) == 30)

			-- Save fields and the stale-text rule
			money.Value = TWO53
			Money.Award(p, 1)
			g:SetAttribute("Gems", 1e18)
			Money.SpendGems(g, 45)
			local fields = Money.SaveFields(p)
			flag("save_fields_money", fields and fields.MoneyExact == "9007199254740993")
			flag("save_fields_gems", Money.SaveFields(g).GemsExact == "999999999999999955")
			local function load(name, record, asSaved)
				local q = folderPlayer(cleanup, name)
				local m = Money.Setup(q)
				m.Value = record.Money or 0
				q:SetAttribute("Gems", record.Gems or 0)
				Money.ApplySave(q, record, asSaved)
				return BigMoney.toString(Money.Balance(q)), BigMoney.toString(Money.GemsBalance(q))
			end
			local m1, g1 = load("Match", {
				Money = TWO53,
				MoneyExact = "9007199254740993",
				Gems = 1e18,
				GemsExact = "999999999999999955",
			})
			flag("load_takes_matching_text", m1 == "9007199254740993" and g1 == "999999999999999955", m1 .. " " .. g1)
			local m2, g2 = load("Stale", { Money = 5, MoneyExact = "9007199254740993", Gems = 7, GemsExact = "99" })
			flag("load_older_build_number_wins", m2 == "5" and g2 == "7", m2 .. " " .. g2)
			local m3 = load("Plain", { Money = 2 ^ 60 })
			flag("load_without_text", m3 == "1152921504606846976", m3)
			local m4 = load("Junk", { Money = 12, MoneyExact = "12x" })
			local m5 = load("Negative", { Money = 0, MoneyExact = "-0" })
			local m6 = load("OverCap", { Money = 1e30, MoneyExact = "1" .. string.rep("0", 31) })
			local m7 = load("Number", { Money = 12, MoneyExact = 12 })
			flag("load_refuses_bad_text", m4 == "12" and m5 == "0" and m6 == BigMoney.toString(1e30) and m7 == "12")
			local m8 = load("Refund", { Money = TWO53, MoneyExact = "9007199254740993" }, false)
			flag("load_refund_number_wins", m8 == "9007199254740992", m8)
		end)

		-- Through the real save (an isolated PlayerData clone and an in-memory store): a LIVE server, then an older
		-- build (LIVE off) that keeps the text as an unknown key, then a LIVE server again.
		local module = Server.PlayerData:Clone()
		module.Name, module.Parent = "ServerTestBigMoneyData", Server
		table.insert(cleanup, module)
		local data = require(module)
		local store = H.store()
		data.SetStore(store)
		local nextId = UID + 500
		local function session(live, record)
			local result
			withLive(live, function()
				nextId += 1
				store.data[data.KeyFor(nextId)] = record
				local p = H.player(cleanup, nextId)
				local loadedOk = data.Load(p, nextId)
				result = { Player = p, Id = nextId, Ok = loadedOk }
			end)
			return result
		end
		local function save(live, s)
			local saved
			withLive(live, function()
				saved = data.Save(s.Player, s.Id, true)
			end)
			return saved, store.data[data.KeyFor(s.Id)]
		end
		local first = session(true, {
			Version = 19,
			Money = TWO53,
			MoneyExact = "9007199254740993",
			Gems = 1e18,
			GemsExact = "999999999999999955",
			FutureKey = "kept",
		})
		withLive(true, function()
			flag("save_load_live_ok", first.Ok == true)
			flag("save_load_live_money", BigMoney.toString(Money.Balance(first.Player)) == "9007199254740993")
			flag("save_load_live_gems", BigMoney.toString(Money.GemsBalance(first.Player)) == "999999999999999955")
			Money.Award(first.Player, 2)
			Money.SpendGems(first.Player, 5)
		end)
		local savedOk, record = save(true, first)
		flag("save_live_ok", savedOk == true)
		flag(
			"save_live_writes_text",
			record.MoneyExact == "9007199254740995" and record.GemsExact == "999999999999999950",
			tostring(record.MoneyExact) .. " " .. tostring(record.GemsExact)
		)
		flag("save_live_number_is_nearest", record.Money == TWO53 + 4 and record.Gems == 1e18, record.Money, TWO53 + 4)
		flag("save_live_no_version_bump", record.Version == 20 and record.FutureKey == "kept", record.Version, 20)

		-- An older build: plays the record on doubles, never reads the text, keeps it
		local older = session(false, H.copy(record))
		-- A save written with LIVE reads on an older build from the old numbers alone (the nearest doubles)
		flag(
			"older_build_reads_live_save",
			older.Ok == true
				and Money.Setup(older.Player).Value == TWO53 + 4
				and older.Player:GetAttribute("Gems") == 1e18,
			Money.Setup(older.Player).Value,
			TWO53 + 4
		)
		Money.Setup(older.Player).Value = 100 -- e.g. a rebirth to 0 and a $100 win
		local _, olderRecord = save(false, older)
		flag("older_build_keeps_text", olderRecord.MoneyExact == "9007199254740995", olderRecord.MoneyExact)
		flag("older_build_writes_number", olderRecord.Money == 100, olderRecord.Money, 100)

		-- Back on a LIVE server: Money no longer matches the text, so the number wins; Gems still match
		local back = session(true, H.copy(olderRecord))
		withLive(true, function()
			flag("after_older_build_number_wins", BigMoney.toString(Money.Balance(back.Player)) == "100")
			flag(
				"after_older_build_gems_text_kept",
				BigMoney.toString(Money.GemsBalance(back.Player)) == "999999999999999950"
			)
		end)

		-- An old save without the exact fields loads exactly as before: the stored numbers are the balance
		local plain = session(true, { Version = 19, Money = 2 ^ 60, Gems = 12345 })
		local small = session(true, { Version = 19, Money = 1234, Gems = 0 })
		withLive(true, function()
			flag("old_save_loads_ok", plain.Ok == true and small.Ok == true)
			flag(
				"old_save_money_is_number",
				BigMoney.toString(Money.Balance(plain.Player)) == "1152921504606846976"
					and Money.Setup(plain.Player).Value == 2 ^ 60
					and BigMoney.eq(Money.Balance(small.Player), 1234),
				BigMoney.toString(Money.Balance(plain.Player))
			)
			flag(
				"old_save_gems_is_number",
				BigMoney.eq(Money.GemsBalance(plain.Player), 12345) and plain.Player:GetAttribute("Gems") == 12345
			)
		end)
		local _, plainRecord = save(true, plain)
		flag(
			"old_save_resaved_same_numbers",
			plainRecord.Money == 2 ^ 60
				and plainRecord.Gems == 12345
				and plainRecord.MoneyExact == "1152921504606846976"
				and plainRecord.GemsExact == "12345"
				and plainRecord.Version == 20,
			tostring(plainRecord.MoneyExact) .. " " .. tostring(plainRecord.GemsExact)
		)

		-- Exact round trip past 2^53 through the real save: digits below one double step survive save and load
		local trip = session(true, { Version = 19, Money = 0, Gems = 0 })
		withLive(true, function()
			Money.Adjust(trip.Player, 2 ^ 60)
			Money.Adjust(trip.Player, 3)
			Money.AddGems(trip.Player, 1e25)
			Money.AddGems(trip.Player, 7)
		end)
		local _, tripRecord = save(true, trip)
		flag(
			"round_trip_saved_text",
			tripRecord.MoneyExact == "1152921504606846979"
				and tripRecord.GemsExact == BigMoney.toString(BigMoney.add(1e25, 7)),
			tostring(tripRecord.MoneyExact) .. " " .. tostring(tripRecord.GemsExact)
		)
		flag("round_trip_saved_numbers", tripRecord.Money == 2 ^ 60 and tripRecord.Gems == 1e25, tripRecord.Money)
		local tripBack = session(true, H.copy(tripRecord))
		withLive(true, function()
			flag(
				"round_trip_loaded_exact",
				BigMoney.toString(Money.Balance(tripBack.Player)) == "1152921504606846979"
					and BigMoney.eq(Money.GemsBalance(tripBack.Player), BigMoney.add(1e25, 7)),
				BigMoney.toString(Money.Balance(tripBack.Player))
			)
			Money.Award(tripBack.Player, 1)
			flag(
				"round_trip_then_award",
				BigMoney.toString(Money.Balance(tripBack.Player)) == "1152921504606846980",
				BigMoney.toString(Money.Balance(tripBack.Player))
			)
		end)
		data.SetStore(nil)

		-- With LIVE off: today's doubles, no save fields, loads ignore the text
		withLive(false, function()
			local p = folderPlayer(cleanup, "Off")
			local money = Money.Setup(p)
			money.Value = TWO53
			Money.Award(p, 1)
			flag("off_award_as_before", money.Value == TWO53, money.Value, TWO53)
			flag("off_no_save_fields", Money.SaveFields(p) == nil)
			money.Value = 7
			Money.ApplySave(p, { Money = 7, MoneyExact = "7" })
			flag("off_balance_is_leaderstat", BigMoney.eq(Money.Balance(p), 7))
			p:SetAttribute("Gems", 50)
			flag("off_gems_as_before", Money.SpendGems(p, 45) == 5 and Money.AddGems(p, 1) == 6)
			-- LIVE off (design doc 4.41, owner 2026-11-30): past 2^53 a sale goes through and pays the nearest storable
			-- amount, never $0 below the cap (a sum that rounds back adds one storable step); at the cap it pays what fits.
			-- An award that is not a sale keeps today's rounding. The second return is what was paid.
			local step60 = 2 ^ (61 - 53) -- one storable step at 2^60: 256
			money.Value = 2 ^ 60
			local shownSale, paidSale = Money.Award(p, 2, true)
			flag(
				"off_sale_past_2_53_pays_nearest_storable",
				shownSale == 2 ^ 60 + step60 and paidSale == step60,
				tostring(paidSale),
				step60
			)
			money.Value = 2 ^ 60
			local _, paidBig = Money.Award(p, 1000, true) -- 1000 rounds to 1024, four steps
			flag(
				"off_sale_rounds_to_nearest",
				money.Value == 2 ^ 60 + 1024 and paidBig == 1024,
				tostring(paidBig),
				1024
			)
			money.Value = 2 ^ 60
			Money.Award(p, 2)
			flag("off_award_not_sale_rounds_as_before", money.Value == 2 ^ 60, money.Value, 2 ^ 60)
			money.Value = 1e30
			p:SetAttribute("MoneyEarned", 0)
			local shownCap, paidCap = Money.Award(p, 2, true)
			flag(
				"off_sale_at_cap_pays_what_fits",
				shownCap == 1e30 and paidCap == 0 and p:GetAttribute("MoneyEarned") == 0,
				tostring(paidCap),
				0
			)
			money.Value = 500
			local _, paidSmall = Money.Award(p, 7, true)
			flag("off_sale_small_exact", money.Value == 507 and paidSmall == 7, money.Value, 507)
			-- Changed handlers run deferred in the engine, so a raw write by other code (Rebirth, Upgrade, Admin,
			-- PlayerData) updates MoneyRoom at the next resumption point
			money.Value = 1e30
			task.wait()
			flag("off_room_zero_at_cap", p:GetAttribute("MoneyRoom") == 0, tostring(p:GetAttribute("MoneyRoom")), 0)
			money.Value = 5
			task.wait() -- deferred Changed, as above
			flag("off_room_nil_below", p:GetAttribute("MoneyRoom") == nil, tostring(p:GetAttribute("MoneyRoom")))
			-- MoneyService's own writes publish MoneyRoom at once (as setMoney, Spend and Adjust do), with no yield: a
			-- sale's caller may read the room on the next line. An Award that hits the cap leaves no room.
			Money.Award(p, 1e30)
			flag("off_award_room_at_once", p:GetAttribute("MoneyRoom") == 0, tostring(p:GetAttribute("MoneyRoom")), 0)
		end)
	end, debug.traceback)
	for _, inst in cleanup do
		inst:Destroy()
	end
	flag("bigmoney_service_completed", ok, ok and 1 or tostring(err))
	return r
end

------------------------------------------------------------------------------------------------------------------------

-- A scenario run with LIVE forced on: the same checks, reported under live_<name>.
local function live(run, name)
	return function()
		local report
		withLive(true, function()
			report = run()
		end)
		report.scenario = "live_" .. name
		return report
	end
end

function Tests.bigmoney_live()
	return live(function()
		return require(script.Parent.RulesAuditTests).make({}).rules_audit_arith()
	end, "rules_audit_arith")()
end

function Tests.make(_deps)
	local out = {}
	for _, name in { "data", "save_records", "economy", "bag", "gacha", "shop_purchases", "rules_audit_arith" } do
		out["live_" .. name] = live(function()
			return require(script.Parent.Scenarios)[name]()
		end, name)
	end
	return out
end

return Tests
