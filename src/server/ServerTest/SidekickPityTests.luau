--!nonstrict
-- BRIEF: design doc 4.36 "Summon pity" (owner 2026-11-05), section 6, docs/SIDEKICK_SPEC.md "Pity". SidekickTests and
-- SidekickRotationTests hold the rest of the Sidekick rules.
-- Owner ruling, relayed 2026-11-05: a Mythic resets only the Mythic count; the Legendary count neither resets nor pauses on it.
-- A Secret has no pity, resets nothing and advances both counts.
-- Contract these tests assume beyond the brief (implementer: report a change, do not loosen):
--   Natural rolls go through SidekickConfig.Roll, read from the table at call time. The tests replace it to rig the rarity.
--     A guarantee may skip that roll, or call it with a filtered list: the rig then rolls that list normally.
--   Snapshot, the saved record and the attributes all carry the same SidekickPity and SidekickLegendaryPity.
--   SidekickPity = PityCount - 1 at rest means the next summon is the guaranteed Mythic, and the same for the Legendary count,
--     so Details can show the updated odds (section 6) from the attributes and SidekickConfig alone.
--   When both land on one summon, the Legendary count stays at LegendaryPityCount - 1 or above, so the next summon pays it.
--     Its exact value is not pinned. Any saved value at or above a threshold pays on the next summon.
--   A result has Pity = true only when guaranteed; other results leave it out or false.
-- On demand: ReplicatedStorage attributes ServerTestOnly = "sidekick_pity", then ServerTestRun = true.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Server = script.Parent.Parent
local Tests = {}

local UID = 990138000
local VERSION = 22 -- 22: AudioSettings (design doc 4.58); 21: AscensionPerks (design doc 4.52 perk list); 20: Ascension (design doc 4.52); 19: Dojos removed (design doc 4.43); 18: BossCredit; 17: SidekickPity, SidekickLegendaryPity
local SLOT0 = 1000000 -- far from today, so the live slot cannot pass by accident
local MYTHIC_AT, LEGENDARY_AT = 300, 100 -- design doc 4.36

function Tests.sidekick_pity()
	local r, flag = H.report("sidekick_pity")
	local Cfg = require(Shared.SidekickConfig)
	local Admin = require(Server.AdminService)
	local S = require(Server.SidekickService)
	local Rotation = require(Server.SidekickRotation)
	local oldRoll, oldStudio = Cfg.Roll, Admin.AllowStudio
	local cleanup = {}
	local function section(name, fn)
		local ok, err = xpcall(fn, debug.traceback)
		flag(name .. "_completed", ok, ok and 1 or tostring(err))
	end

	flag("config_mythic_count", Cfg.PityCount == MYTHIC_AT, Cfg.PityCount, MYTHIC_AT)
	flag("config_legendary_count", Cfg.LegendaryPityCount == LEGENDARY_AT, Cfg.LegendaryPityCount, LEGENDARY_AT)

	-- Every natural roll gives this rarity of the slot, when the list holds it.
	local want = "Common"
	Cfg.Roll = function(rng, rows)
		for _, row in rows do
			if row.Rarity == want then
				return row
			end
		end
		return oldRoll(rng, rows)
	end
	Admin.AllowStudio = true

	-- One slot for most sections, and two whose rotations differ for the carry across a slot change (owner 2026-12-04: the
	-- Mythic, Legendary and Rare change every slot).
	local slotA, slotB, mythicOf, data, store
	local function at(slot)
		S.SetClock(function()
			return slot * Rotation.SLOT_SECONDS + 60
		end)
	end
	-- Inside a section, so a setup error still reaches the stub and clock reset at the end.
	section("setup", function()
		for slot = SLOT0, SLOT0 + 200 do
			local a, b = Rotation.For(slot), Rotation.For(slot + 1)
			if a.Legendary[1] ~= b.Legendary[1] or a.Secret ~= b.Secret then
				slotA, slotB = slot, slot + 1
				break
			end
		end
		flag("test_found_rotation_change", slotA ~= nil)
		at(slotA)
		mythicOf = Rotation.For(slotA).Mythic[1]

		local module = Server.PlayerData:Clone()
		module.Name, module.Parent = "ServerTestPityData", Server
		table.insert(cleanup, module)
		data = require(module)
		store = H.store()
		data.SetStore(store)
	end)

	local nextId = UID
	local function loaded(saved)
		nextId += 1
		store.data[data.KeyFor(nextId)] = saved
		local p = H.player(cleanup, nextId)
		local loadedOk = data.Load(p, nextId)
		p:SetAttribute("RebirthLevel", Cfg.UnlockRebirth)
		return p, nextId, loadedOk
	end
	local function withCounts(mythic, legendary)
		return loaded({ Version = VERSION, SidekickPity = mythic, SidekickLegendaryPity = legendary })
	end
	local function autoSellAll(p)
		for _, row in Cfg.List do
			S.SetAutoSell(p, row.Rarity, true)
		end
		return p
	end
	local function summon(p, count)
		p:SetAttribute("Gems", count == 1 and Cfg.SummonCost or Cfg.TenCost)
		return S.Summon(p, count)
	end
	local function one(p)
		local ok, results = summon(p, 1)
		return ok == true and results[1] or {}
	end
	local function rarity(result)
		local row = Cfg.Get(result.Id)
		return row and row.Rarity
	end
	local function isMythic(result)
		return result.Id == mythicOf and result.Pity == true
	end
	local function isLegendary(result)
		return rarity(result) == "Legendary"
			and table.find(Rotation.For(slotA).Legendary, result.Id) ~= nil
			and result.Pity == true
	end
	local function plain(result, kind)
		return rarity(result) == kind and result.Pity ~= true
	end
	-- Attributes and Snapshot both hold the counts.
	local function expect(label, p, mythic, legendary)
		local snap = S.Snapshot(p)
		local got = p:GetAttribute("SidekickPity")
		local gotLegendary = p:GetAttribute("SidekickLegendaryPity")
		flag(label .. "_mythic", got == mythic, got, mythic)
		flag(label .. "_legendary", gotLegendary == legendary, gotLegendary, legendary)
		flag(label .. "_snapshot", snap.SidekickPity == mythic and snap.SidekickLegendaryPity == legendary)
	end
	local function frozen(p)
		return {
			H.copy(S.Snapshot(p)),
			p:GetAttribute("Gems"),
			p:GetAttribute("SidekickPity"),
			p:GetAttribute("SidekickLegendaryPity"),
		}
	end
	local function fillBag(p, leave)
		for _ = 1, Cfg.BagSize - leave do
			S.Grant(p, Cfg.List[1].Id)
		end
	end

	section("full_run", function()
		-- Real summons, all Common, across a slot change. The Legendary count lands at 100 and 200, then with the Mythic at 300.
		local p = autoSellAll(loaded(nil))
		expect("new_player", p, 0, 0)
		want = "Common"
		local commons, legendaries, attributes = true, 0, true
		for i = 1, MYTHIC_AT - 1 do
			if i == 151 then
				at(slotB)
			end
			local result = one(p)
			if i % LEGENDARY_AT == 0 then
				legendaries += rarity(result) == "Legendary" and result.Pity == true and 1 or 0
				attributes = attributes and p:GetAttribute("SidekickLegendaryPity") == 0
			else
				commons = commons and plain(result, "Common")
			end
			attributes = attributes and p:GetAttribute("SidekickPity") == i
		end
		flag("run_commons_plain", commons)
		flag("run_legendary_each_100", legendaries == 2, legendaries, 2)
		flag("run_counts_every_summon", attributes)
		expect("run_at_threshold", p, MYTHIC_AT - 1, LEGENDARY_AT - 1)
		local last = one(p)
		local mythicB = Rotation.For(slotB).Mythic[1]
		flag("run_300th_new_slots_mythic", last.Id == mythicB and last.Pity == true, last.Id, mythicB)
		flag("run_mythic_count_reset", p:GetAttribute("SidekickPity") == 0, p:GetAttribute("SidekickPity"), 0)
		local after = one(p)
		flag("run_legendary_pays_next", rarity(after) == "Legendary" and after.Pity == true, after.Id)
		expect("run_after_both", p, 1, 0)
		at(slotA)
	end)

	section("guarantees", function()
		want = "Common"
		local p = autoSellAll(withCounts(MYTHIC_AT - 1, 10))
		expect("loaded_attributes", p, MYTHIC_AT - 1, 10)
		flag("mythic_guaranteed", isMythic(one(p)))
		expect("mythic_resets_only_its_count", p, 0, 11)

		p = autoSellAll(withCounts(10, LEGENDARY_AT - 1))
		flag("legendary_guaranteed", isLegendary(one(p)))
		expect("legendary_resets_only_its_count", p, 11, 0)

		-- A random Legendary: all of the slot's appear, each from a fresh guarantee.
		local seen = {}
		for _ = 1, 40 do
			local again = autoSellAll(withCounts(0, LEGENDARY_AT - 1))
			seen[one(again).Id] = true
		end
		for _, id in Rotation.For(slotA).Legendary do
			flag("legendary_random_" .. id, seen[id] == true)
		end

		-- Over a threshold, as a save could hold, still pays.
		p = autoSellAll(withCounts(5000, 3))
		flag("over_mythic_threshold_pays", isMythic(one(p)))
		p = autoSellAll(withCounts(3, 5000))
		flag("over_legendary_threshold_pays", isLegendary(one(p)))
	end)

	section("natural", function()
		for _, case in
			{
				{ "Mythic", 0, 11 },
				{ "Legendary", 11, 0 },
				{ "Secret", 11, 11 },
				{ "Rare", 11, 11 },
				{ "Common", 11, 11 },
			}
		do
			want = case[1]
			local p = autoSellAll(withCounts(10, 10))
			local result = one(p)
			flag("natural_plain_" .. case[1], plain(result, case[1]), result.Id)
			expect("natural_" .. case[1], p, case[2], case[3])
		end
		-- A natural Mythic advances the Legendary count, up to its guarantee.
		want = "Mythic"
		local m = autoSellAll(withCounts(10, LEGENDARY_AT - 2))
		one(m)
		expect("natural_mythic_advances_legendary", m, 0, LEGENDARY_AT - 1)
		want = "Common"
		flag("natural_mythic_then_legendary_pays", isLegendary(one(m)))
		expect("natural_mythic_then_paid", m, 1, 0)
	end)

	section("both_on_one", function()
		want = "Common"
		local p, id = withCounts(MYTHIC_AT - 1, LEGENDARY_AT - 1)
		autoSellAll(p)
		flag("both_mythic_wins", isMythic(one(p)))
		flag("both_mythic_count_reset", p:GetAttribute("SidekickPity") == 0)
		local pending = p:GetAttribute("SidekickLegendaryPity")
		flag(
			"both_legendary_pending",
			type(pending) == "number" and pending >= LEGENDARY_AT - 1,
			pending,
			LEGENDARY_AT - 1
		)

		-- The waiting Legendary survives a rejoin.
		flag("both_save_ok", data.Save(p, id, true) == true)
		local back = autoSellAll(loaded(H.copy(store.data[data.KeyFor(id)])))
		flag("both_legendary_pays_after_rejoin", isLegendary(one(back)))
		expect("both_after_pay", back, 1, 0)
	end)

	section("free_summon", function()
		want = "Common"
		local p = autoSellAll(withCounts(4, 4))
		flag("free_ok", (S.GrantFreeSummon(p)) == true)
		expect("free_counts", p, 5, 5)
		local top = autoSellAll(withCounts(MYTHIC_AT - 1, 4))
		local ok, results = S.GrantFreeSummon(top)
		flag("free_can_be_guaranteed", ok == true and isMythic(results[1]))
		expect("free_guarantee_resets", top, 0, 5)
	end)

	section("ten", function()
		want = "Common"
		local p = autoSellAll(withCounts(10, LEGENDARY_AT - 4))
		local ok, results = summon(p, 10)
		flag("ten_ok", ok == true and #results == 10)
		for i, result in results do
			flag(
				"ten_legendary_slot_" .. i,
				i == 4 and isLegendary(result) or i ~= 4 and plain(result, "Common"),
				result.Id
			)
		end
		expect("ten_counts", p, 20, 6)

		-- Both land on the 5th: the Mythic, then the Legendary on the 6th, then the counts run on.
		p = autoSellAll(withCounts(MYTHIC_AT - 5, LEGENDARY_AT - 5))
		ok, results = summon(p, 10)
		flag("ten_both_ok", ok == true and #results == 10)
		for i, result in results do
			local fine
			if i == 5 then
				fine = isMythic(result)
			elseif i == 6 then
				fine = isLegendary(result)
			else
				fine = plain(result, "Common")
			end
			flag("ten_both_slot_" .. i, fine, result.Id)
		end
		expect("ten_both_counts", p, 5, 4)

		want = "Legendary"
		p = autoSellAll(withCounts(10, 10))
		summon(p, 10)
		expect("ten_natural_legendaries", p, 20, 0)
		want = "Common"
	end)

	section("refused", function()
		want = "Common"
		local function refused(label, p, ...)
			local before = frozen(p)
			flag(label .. "_refused", (S.Summon(p, ...)) == false)
			flag(label .. "_nothing_moved", H.same(frozen(p), before))
		end
		local full = withCounts(7, 7)
		fillBag(full, 0)
		full:SetAttribute("Gems", Cfg.TenCost)
		refused("full_bag_1", full, 1)
		refused("full_bag_10", full, 10)
		local before = frozen(full)
		flag("full_bag_free_refused", (S.GrantFreeSummon(full)) == false)
		flag("full_bag_free_nothing_moved", H.same(frozen(full), before))

		local nearly = withCounts(7, 7)
		fillBag(nearly, 9)
		nearly:SetAttribute("Gems", Cfg.TenCost)
		refused("nine_free_10", nearly, 10)

		local poor = withCounts(MYTHIC_AT - 1, LEGENDARY_AT - 1)
		poor:SetAttribute("Gems", Cfg.SummonCost - 1)
		refused("few_gems_1", poor, 1)
		poor:SetAttribute("Gems", Cfg.TenCost - 1)
		refused("few_gems_10", poor, 10)

		local locked = withCounts(7, 7)
		locked:SetAttribute("Gems", Cfg.TenCost)
		locked:SetAttribute("RebirthLevel", Cfg.UnlockRebirth - 1)
		refused("locked", locked, 1)
		locked:SetAttribute("RebirthLevel", Cfg.UnlockRebirth)
		refused("bad_count", locked, 3)

		-- The guarantee is what must fit: Commons would sell, but the Mythic stays, so a full bag refuses it.
		local waiting = withCounts(MYTHIC_AT - 1, 7)
		fillBag(waiting, 0)
		S.SetAutoSell(waiting, "Common", true)
		waiting:SetAttribute("Gems", Cfg.SummonCost)
		refused("full_bag_kept_guarantee", waiting, 1)
		flag("guarantee_waits_room", S.Sell(waiting, S.Snapshot(waiting).Sidekicks[1].Entry) == true)
		flag("guarantee_paid_after_room", isMythic(one(waiting)))
		expect("guarantee_paid_counts", waiting, 0, 8)
	end)

	section("auto_sold", function()
		want = "Common"
		local p = autoSellAll(withCounts(MYTHIC_AT - 1, 4))
		local result = one(p)
		flag("sold_guarantee_is_mythic", isMythic(result))
		flag("sold_marked", result.Sold == true and result.Entry == nil)
		flag("sold_nothing_kept", #S.Snapshot(p).Sidekicks == 0)
		local value = Cfg.Get(mythicOf).SellGems
		flag("sold_pays", p:GetAttribute("Gems") == value, p:GetAttribute("Gems"), value)
		expect("sold_guarantee_resets", p, 0, 5)
		local plainSold = autoSellAll(withCounts(4, 4))
		one(plainSold)
		expect("sold_common_counts", plainSold, 5, 5)

		local keeper = withCounts(MYTHIC_AT - 1, 4)
		local kept = one(keeper)
		flag("kept_guarantee_is_mythic", isMythic(kept) and kept.Sold ~= true)
		local bag = S.Snapshot(keeper).Sidekicks
		flag("kept_in_bag", #bag == 1 and bag[1].Id == mythicOf and bag[1].Entry == kept.Entry)
		flag("kept_costs_listed", keeper:GetAttribute("Gems") == 0, keeper:GetAttribute("Gems"), 0)
	end)

	section("saves", function()
		want = "Common"
		-- Round trip at each threshold: the record matches the attributes, and the rejoin pays.
		local p, id = withCounts(MYTHIC_AT - 2, LEGENDARY_AT - 2)
		autoSellAll(p)
		one(p)
		expect("save_at_threshold", p, MYTHIC_AT - 1, LEGENDARY_AT - 1)
		flag("save_ok", data.Save(p, id, true) == true)
		local record = store.data[data.KeyFor(id)]
		flag("save_version", record.Version == VERSION, record.Version, VERSION)
		flag(
			"save_mythic_matches_attribute",
			record.SidekickPity == p:GetAttribute("SidekickPity"),
			record.SidekickPity
		)
		flag(
			"save_legendary_matches_attribute",
			record.SidekickLegendaryPity == p:GetAttribute("SidekickLegendaryPity"),
			record.SidekickLegendaryPity
		)
		local back = loaded(H.copy(record))
		expect("rejoin_keeps", back, MYTHIC_AT - 1, LEGENDARY_AT - 1)
		flag("rejoin_mythic_pays", isMythic(one(autoSellAll(back))))

		local legendaryAt, legendaryId = withCounts(9, LEGENDARY_AT - 1)
		data.Save(legendaryAt, legendaryId, true)
		local legendaryBack = autoSellAll(loaded(H.copy(store.data[data.KeyFor(legendaryId)])))
		flag("rejoin_legendary_pays", isLegendary(one(legendaryBack)))

		for _, version in { 14, 16 } do
			local old, oldId, oldOk = loaded({ Version = version, Money = 5 })
			flag("old_v" .. version .. "_loads", oldOk == true)
			expect("old_v" .. version, old, 0, 0)
			data.Save(old, oldId, true)
			local upgraded = store.data[data.KeyFor(oldId)]
			flag(
				"old_v" .. version .. "_upgrades",
				upgraded.Version == VERSION and upgraded.SidekickPity == 0 and upgraded.SidekickLegendaryPity == 0
			)
		end

		for _, case in
			{
				{ "negative", -1 },
				{ "text", "7" },
				{ "bool", true },
				{ "table", {} },
				{ "nan", 0 / 0 },
			}
		do
			expect("junk_" .. case[1], withCounts(case[2], case[2]), 0, 0)
		end
		expect("whole_kept", withCounts(7, 8), 7, 8)
		local function whole(value)
			return type(value) == "number" and value >= 0 and value < math.huge and value == math.floor(value)
		end
		for label, junk in { fraction = 7.5, huge = math.huge } do
			local cleaned = withCounts(junk, junk)
			local snap = S.Snapshot(cleaned)
			flag("clean_" .. label .. "_whole", whole(snap.SidekickPity) and whole(snap.SidekickLegendaryPity))
			flag("clean_" .. label .. "_attribute", cleaned:GetAttribute("SidekickPity") == snap.SidekickPity)
		end
	end)

	section("wipe", function()
		want = "Common"
		local p, id = withCounts(MYTHIC_AT - 1, LEGENDARY_AT - 1)
		flag("wipe_ok", Admin.Run(p, "/wipe") == true)
		expect("wipe_resets", p, 0, 0)
		data.Save(p, id, true)
		local record = store.data[data.KeyFor(id)]
		flag("wipe_saves", record.SidekickPity == 0 and record.SidekickLegendaryPity == 0)
	end)

	Cfg.Roll, Admin.AllowStudio = oldRoll, oldStudio
	S.SetClock()
	for _, instance in cleanup do
		instance:Destroy()
	end
	return r
end

-- BRIEF: design doc section 6 "Pity odds on every surface" and docs/SIDEKICK_SPEC.md "Shown pity odds" (owner 2026-11-30,
-- "Both show pity odds"): while a tier is due (SidekickConfig.DueTier) every summon surface shows the odds the next summon
-- rolls at: the due tier 100%, split evenly over the banner's Sidekicks of that tier, every other outcome 0%. No tier due:
-- the rotation's base odds. One shared function gives these odds, and the server's pity roll pays only from the tier it marks.
-- Contract these tests assume beyond the brief (implementer: report a change, do not loosen):
--   SidekickConfig.ShownOdds(rows, mythicPity, legendaryPity) -> { [id] = percent }, pure (rows are not changed). `rows` are
--     SidekickConfig-like rows with Id, Rarity and Odds (percent; the banner's rows with its Secret), as Server/SidekickService
--     slotRows builds them. The result has exactly the rows' ids. The tier is DueTier's, so a due tier with no rows on
--     offer falls back as DueTier does (the Legendary when it is due too, else base odds).
-- On demand: ReplicatedStorage attributes ServerTestOnly = "sidekick_pity_odds", then ServerTestRun = true.
function Tests.sidekick_pity_odds()
	local r, flag = H.report("sidekick_pity_odds")
	local Cfg = require(Shared.SidekickConfig)
	local S = require(Server.SidekickService)
	local Rotation = require(Server.SidekickRotation)
	local cleanup = {}
	local M, L = Cfg.PityCount, Cfg.LegendaryPityCount
	local EPS = 1e-6
	local function section(name, fn)
		local ok, err = xpcall(fn, debug.traceback)
		flag(name .. "_completed", ok, ok and 1 or tostring(err))
	end

	flag("shown_odds_is_function", type(Cfg.ShownOdds) == "function", type(Cfg.ShownOdds), "function")
	-- nil and the reason when ShownOdds is missing, errors or returns no table: every check then fails on its own.
	local function shown(rows, mythic, legendary)
		if type(Cfg.ShownOdds) ~= "function" then
			return nil, "SidekickConfig.ShownOdds missing"
		end
		local ok, value = pcall(Cfg.ShownOdds, rows, mythic, legendary)
		if not ok then
			return nil, tostring(value)
		end
		return type(value) == "table" and value or nil, type(value) == "table" and nil or ("returned " .. type(value))
	end
	-- nil when `got` holds exactly the rows' ids, each at want(row) within EPS, and sums to 100 within EPS.
	local function oddsProblem(rows, got, want)
		local sum, ids = 0, {}
		for _, row in rows do
			ids[row.Id] = true
			local value = got[row.Id]
			if type(value) ~= "number" then
				return row.Id .. " has no number"
			elseif math.abs(value - want(row)) > EPS then
				return ("%s %s, want %s"):format(row.Id, tostring(value), tostring(want(row)))
			end
			sum += value
		end
		for id in got do
			if not ids[id] then
				return "extra id " .. tostring(id)
			end
		end
		if math.abs(sum - 100) > EPS then
			return "sums to " .. tostring(sum)
		end
		return nil
	end
	local function count(rows, rarity)
		local n = 0
		for _, row in rows do
			n += row.Rarity == rarity and 1 or 0
		end
		return n
	end
	-- What the rule says the next summon rolls at, from DueTier itself.
	local function expected(rows, mythic, legendary)
		local tier = Cfg.DueTier(mythic, legendary, rows)
		local n = tier and count(rows, tier) or 0
		return function(row)
			if not tier then
				return row.Odds
			end
			return row.Rarity == tier and 100 / n or 0
		end,
			tier
	end
	local function case(label, rows, mythic, legendary, wantTier)
		local want, tier = expected(rows, mythic, legendary)
		flag(label .. "_due_tier", tier == wantTier, tostring(tier), tostring(wantTier))
		local before = {}
		for i, row in rows do
			before[i] = row.Odds
		end
		local got, why = shown(rows, mythic, legendary)
		flag(label, got ~= nil and oddsProblem(rows, got, want) == nil, got and oddsProblem(rows, got, want) or why)
		local untouched = true
		for i, row in rows do
			untouched = untouched and row.Odds == before[i]
		end
		flag(label .. "_rows_untouched", untouched)
		return got
	end
	local function without(rows, rarity)
		local out = {}
		for _, row in rows do
			if row.Rarity ~= rarity then
				table.insert(out, table.clone(row))
			end
		end
		-- Base odds stay a list that sums to 100: the gap goes to the first Common.
		local sum = 0
		for _, row in out do
			sum += row.Odds
		end
		for _, row in out do
			if row.Rarity == "Common" then
				row.Odds += 100 - sum
				break
			end
		end
		return out
	end

	-- A banner like a rotation's: 1 Mythic, 2 Legendaries, a Rare, 2 Commons and a Secret, summing to 100.
	local banner = {
		{ Id = "t_mythic", Rarity = "Mythic", Odds = 0.5 },
		{ Id = "t_legend_a", Rarity = "Legendary", Odds = 1 },
		{ Id = "t_legend_b", Rarity = "Legendary", Odds = 1 },
		{ Id = "t_rare", Rarity = "Rare", Odds = 12 },
		{ Id = "t_common_a", Rarity = "Common", Odds = 42.7495 },
		{ Id = "t_common_b", Rarity = "Common", Odds = 42.7495 },
		{ Id = "t_secret", Rarity = "Secret", Odds = 0.001 },
	}
	section("pure", function()
		case("none_due_base", banner, 10, 10, nil)
		case("none_due_fresh", banner, 0, 0, nil)
		case("one_short_base", banner, M - 2, L - 2, nil)
		local legendary = case("legendary_due", banner, 10, L - 1, "Legendary")
		flag(
			"legendary_due_split_50_50",
			legendary ~= nil
				and math.abs((legendary.t_legend_a or 0) - 50) <= EPS
				and math.abs((legendary.t_legend_b or 0) - 50) <= EPS,
			legendary and tostring(legendary.t_legend_a) .. "/" .. tostring(legendary.t_legend_b) or "none"
		)
		local mythic = case("mythic_due", banner, M - 1, 10, "Mythic")
		flag("mythic_due_100", mythic ~= nil and math.abs((mythic.t_mythic or 0) - 100) <= EPS)
		local both = case("both_due_mythic_wins", banner, M - 1, L - 1, "Mythic")
		flag("both_due_legendaries_0", both ~= nil and both.t_legend_a == 0 and both.t_legend_b == 0)
		case("over_mythic_threshold", banner, 5000, 3, "Mythic")
		case("over_legendary_threshold", banner, 3, 5000, "Legendary")
		local secret = case("secret_never_shown_when_due", banner, M - 1, 0, "Mythic")
		flag("secret_0_when_due", secret ~= nil and secret.t_secret == 0)

		-- A due tier with no rows on offer falls back as DueTier does.
		local noMythic = without(banner, "Mythic")
		case("mythic_due_none_offered_base", noMythic, M - 1, 0, nil)
		case("mythic_due_none_offered_legendary_due", noMythic, M - 1, L - 1, "Legendary")
		local noLegendary = without(banner, "Legendary")
		case("legendary_due_none_offered_base", noLegendary, 0, L - 1, nil)
		case("legendary_due_none_offered_mythic_due", noLegendary, M - 1, L - 1, "Mythic")
		case("both_due_none_offered_base", without(noMythic, "Legendary"), M - 1, L - 1, nil)
		-- Three of a tier: an even split that is not a round number still sums to 100.
		local three = table.clone(banner)
		table.insert(three, { Id = "t_legend_c", Rarity = "Legendary", Odds = 0 })
		case("legendary_due_three_way", three, 0, L - 1, "Legendary")
	end)

	-- The live rotations of this world, built as SidekickService builds a slot's rows.
	local function slotRows(slot)
		local odds, rows = Rotation.Odds(slot), {}
		for _, row in Cfg.List do
			if odds[row.Id] then
				local inSlot = table.clone(row)
				inSlot.Odds = odds[row.Id]
				table.insert(rows, inSlot)
			end
		end
		return rows
	end
	section("rotations", function()
		for slot = SLOT0, SLOT0 + 5 do
			local rows = slotRows(slot)
			local tag = "slot" .. (slot - SLOT0)
			flag(tag .. "_has_mythic_and_legendaries", count(rows, "Mythic") >= 1 and count(rows, "Legendary") >= 1)
			case(tag .. "_base", rows, 0, 0, nil)
			case(tag .. "_legendary_due", rows, 0, L - 1, "Legendary")
			case(tag .. "_mythic_due", rows, M - 1, 0, "Mythic")
			case(tag .. "_both_due", rows, M - 1, L - 1, "Mythic")
		end
	end)

	-- Real summons at a due count: every paid result is a Sidekick ShownOdds shows above 0, of the tier it shows at 100%,
	-- and every Sidekick it shows above 0 is paid by some summon. Natural rolls stay real.
	local data, store
	section("server_setup", function()
		S.SetClock(function()
			return SLOT0 * Rotation.SLOT_SECONDS + 60
		end)
		local module = Server.PlayerData:Clone()
		module.Name, module.Parent = "ServerTestPityOddsData", Server
		table.insert(cleanup, module)
		data = require(module)
		store = H.store()
		data.SetStore(store)
	end)
	local nextId = 990138600
	local function withCounts(mythic, legendary)
		nextId += 1
		store.data[data.KeyFor(nextId)] =
			{ Version = VERSION, SidekickPity = mythic, SidekickLegendaryPity = legendary }
		local p = H.player(cleanup, nextId)
		data.Load(p, nextId)
		p:SetAttribute("RebirthLevel", Cfg.UnlockRebirth)
		for _, row in Cfg.List do
			S.SetAutoSell(p, row.Rarity, true)
		end
		return p
	end
	-- The tier a shown table puts at 100% (summed over its rows), or nil.
	local function shownTier(rows, got)
		local sums = {}
		for _, row in rows do
			sums[row.Rarity] = (sums[row.Rarity] or 0) + (got[row.Id] or 0)
		end
		for rarity, sum in sums do
			if math.abs(sum - 100) <= EPS then
				return rarity
			end
		end
		return nil
	end
	-- Replays one summon's results against ShownOdds from the counts before each result. Returns a problem or nil, and
	-- marks the ids paid into `paidSeen`.
	local function replay(rows, mythic, legendary, results, paidSeen)
		for i, result in results do
			local row = Cfg.Get(result.Id)
			local got, why = shown(rows, mythic, legendary)
			if not got then
				return why
			end
			local due = Cfg.DueTier(mythic, legendary, rows)
			if result.Pity == true then
				if not ((got[result.Id] or 0) > 0) then
					return ("result %d %s paid but shown at %s"):format(i, result.Id, tostring(got[result.Id]))
				elseif shownTier(rows, got) ~= row.Rarity then
					return ("result %d %s (%s) paid, shown tier %s"):format(
						i,
						result.Id,
						row.Rarity,
						tostring(shownTier(rows, got))
					)
				end
				paidSeen[result.Id] = true
			elseif due then
				return ("result %d %s not paid while %s shown at 100%%"):format(i, result.Id, due)
			end
			mythic = row.Rarity == "Mythic" and 0 or mythic + 1
			legendary = row.Rarity == "Legendary" and 0 or legendary + 1
		end
		return nil
	end
	section("server_agrees", function()
		local rows = slotRows(SLOT0)
		for _, start in
			{
				{ "mythic_due", M - 1, 10 },
				{ "legendary_due", 10, L - 1 },
				{ "both_due", M - 1, L - 1 },
			}
		do
			local label, mythic, legendary = start[1], start[2], start[3]
			local got = shown(rows, mythic, legendary) or {}
			local problem, paidSeen = nil, {}
			for _ = 1, 40 do
				local p = withCounts(mythic, legendary)
				p:SetAttribute("Gems", Cfg.SummonCost)
				local ok, results = S.Summon(p, 1)
				if ok ~= true then
					problem = problem or ("summon refused: " .. tostring(results))
					break
				end
				problem = problem or replay(rows, mythic, legendary, results, paidSeen)
			end
			flag("server_" .. label .. "_paid_as_shown", problem == nil, problem or 1)
			local unpaid = {}
			for id, odds in got do
				if odds > 0 and not paidSeen[id] then
					table.insert(unpaid, id)
				end
			end
			flag(
				"server_" .. label .. "_every_shown_sidekick_paid",
				next(got) ~= nil and #unpaid == 0,
				next(got) == nil and "no shown odds" or table.concat(unpaid, ",")
			)
		end
		-- A 10x through both thresholds (the Mythic on the 5th, the Legendary on the 6th), natural rolls between.
		local problem, paidSeen = nil, {}
		for _ = 1, 5 do
			local p = withCounts(M - 5, L - 5)
			p:SetAttribute("Gems", Cfg.TenCost)
			local ok, results = S.Summon(p, 10)
			if ok ~= true then
				problem = problem or ("10x refused: " .. tostring(results))
				break
			end
			problem = problem or replay(rows, M - 5, L - 5, results, paidSeen)
		end
		flag("server_ten_paid_as_shown", problem == nil, problem or 1)
	end)

	S.SetClock()
	for _, instance in cleanup do
		instance:Destroy()
	end
	return r
end

return Tests
