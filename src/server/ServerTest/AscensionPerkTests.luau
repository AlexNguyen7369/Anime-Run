--!nonstrict
-- BRIEF: design doc 4.52 perk list (owner 2026-12-16), docs/ASCENSION_SPEC.md section 11. Ascension points buy "Bag +10"
-- (1 point, +10 character Bag spaces, up to 5 times) and three Ascension trails (violet / gold / prism, 1 / 2 / 3 points,
-- owned once, equipped in the normal trail slots like Market trails, never speed). The server decides every buy
-- (Remotes.AscensionPerkBuy): points, caps, no refund. Saved in AscensionPerks (PlayerData VERSION 21; old saves empty).
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.ascension_perks
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Server = script.Parent.Parent
local Tests = {}

local UID = -75600 -- fake players' UserIds count down from here
local VERSION = 22 -- 22: AudioSettings (design doc 4.58); PlayerData: 21 adds AscensionPerks (design doc 4.52 perk list, owner 2026-12-16)
local BAG, VIOLET, GOLD, PRISM =
	"bag_plus_10", "ascension_violet_trail", "ascension_gold_trail", "ascension_prism_trail"

local function near(a, b)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= 1e-6 * math.max(1, math.abs(b))
end

function Tests.ascension_perks()
	local r, flag = H.report("ascension_perks")
	local config = H.module(Shared, "AscensionConfig")
	local market = H.module(Shared, "MarketConfig")
	local service = H.module(Server, "AscensionService")
	local marketService = H.module(Server, "MarketService")
	local data = H.module(Server, "PlayerData")
	local gacha = H.module(Server, "GachaService")
	local api = config ~= nil
		and market ~= nil
		and service ~= nil
		and marketService ~= nil
		and data ~= nil
		and gacha ~= nil
		and type(config.PERKS) == "table"
		and type(config.Perk) == "function"
		and type(config.CleanPerks) == "function"
		and type(config.BagBonus) == "function"
		and type(config.CanBuyPerk) == "function"
		and type(service.BuyPerk) == "function"
		and type(service.ApplyPerks) == "function"
		and type(service.PerksSnapshot) == "function"
	flag("perks_api_exists", api == true)
	if not api then
		return r
	end
	local R = config.Reasons

	-- 11.1: the rows of DD 4.52's perk list, in order
	local want = {
		{ BAG, "Bag", 1, 5 },
		{ VIOLET, "Trail", 1, 1 },
		{ GOLD, "Trail", 2, 1 },
		{ PRISM, "Trail", 3, 1 },
	}
	flag("perks_four_rows", #config.PERKS == 4, #config.PERKS, 4)
	for i, row in want do
		local perk = config.PERKS[i] or {}
		flag(
			"perk_row_" .. row[1],
			perk.Id == row[1] and perk.Kind == row[2] and perk.Cost == row[3] and perk.Max == row[4],
			("%s %s %s %s"):format(tostring(perk.Id), tostring(perk.Kind), tostring(perk.Cost), tostring(perk.Max)),
			("%s %s %d %d"):format(row[1], row[2], row[3], row[4])
		)
		flag("perk_named_" .. row[1], type(perk.Name) == "string" and perk.Name ~= "")
	end
	flag("perk_bag_gives_10", (config.Perk(BAG) or {}).Bag == 10, (config.Perk(BAG) or {}).Bag, 10)
	flag("perk_unknown_nil", config.Perk("rainbow_trail") == nil and config.Perk(nil) == nil and config.Perk(5) == nil)
	flag("perk_remote_name", config.PERK_REMOTE == "AscensionPerkBuy", tostring(config.PERK_REMOTE), "AscensionPerkBuy")
	flag("bag_bonus_counts", config.BagBonus({ [BAG] = 3, [VIOLET] = 1 }) == 30, config.BagBonus({ [BAG] = 3 }), 30)
	flag("bag_bonus_capped", config.BagBonus({ [BAG] = 99 }) == 50, config.BagBonus({ [BAG] = 99 }), 50)
	flag("bag_bonus_junk", config.BagBonus(nil) == 0 and config.BagBonus("x") == 0)
	-- the ids are new: never a Market id, never a character id
	for _, row in want do
		local sold = false
		for _, kind in { "Aura", "Trail", "Potion" } do
			for _, item in market.Items[kind] do
				sold = sold or item.Id == row[1]
			end
		end
		flag("perk_id_not_a_market_item_" .. row[1], not sold)
	end
	local clean = config.CleanPerks({ Spent = 2, Owned = { [BAG] = 9, [GOLD] = 1, nope = 3, [VIOLET] = -2 } })
	flag(
		"clean_perks_caps_and_drops",
		clean.Owned[BAG] == 5 and clean.Owned[GOLD] == 1 and clean.Owned.nope == nil and (clean.Owned[VIOLET] or 0) == 0
	)
	flag("clean_perks_spent_covers_owned", clean.Spent == 7, clean.Spent, 7)
	local empty = config.CleanPerks(nil)
	flag("clean_perks_nil_empty", empty.Spent == 0 and next(empty.Owned) == nil)

	local cleanup = {}
	local nextId = UID
	local oldCooldown = service.PERK_COOLDOWN
	local ok, err = xpcall(function()
		service.PERK_COOLDOWN = 0 -- the rate limit is tested on its own below
		local function fresh(points)
			nextId -= 1
			local p = H.player(cleanup, nextId)
			data.Setup(p)
			gacha.Setup(p)
			service.ApplyPerks(p, {})
			p:SetAttribute("DataLoaded", true)
			p:SetAttribute("Ascension", points)
			p:SetAttribute("AscensionPoints", points)
			return p
		end
		local function state(p)
			local s = {
				points = p:GetAttribute("AscensionPoints"),
				spent = p:GetAttribute("AscensionSpent"),
				cap = gacha.BagCap(p),
			}
			for _, perk in config.PERKS do
				s[perk.Id] = p:GetAttribute("AscensionPerk_" .. perk.Id)
			end
			return s
		end
		local function refused(label, p, id, reason)
			local before = state(p)
			local accepted, message = service.BuyPerk(p, id)
			flag("buy_refused_" .. label, accepted == false, tostring(accepted), "false")
			flag("buy_refused_" .. label .. "_reason", message == reason, tostring(message), reason)
			flag("buy_refused_" .. label .. "_changes_nothing", H.same(before, state(p)))
		end

		-- Bag +10: points, +10 spaces each, up to 5 (DD 4.52)
		local p = fresh(10)
		local baseCap = gacha.BagCap(p)
		local accepted, count = service.BuyPerk(p, BAG)
		flag("buy_bag_ok", accepted == true and count == 1, tostring(accepted) .. " " .. tostring(count))
		flag("buy_takes_cost", p:GetAttribute("AscensionPoints") == 9, p:GetAttribute("AscensionPoints"), 9)
		flag("buy_adds_spent", p:GetAttribute("AscensionSpent") == 1, p:GetAttribute("AscensionSpent"), 1)
		flag("buy_bag_count_attr", p:GetAttribute("AscensionPerk_" .. BAG) == 1)
		flag("bag_cap_plus_10", gacha.BagCap(p) == baseCap + 10, gacha.BagCap(p), baseCap + 10)
		flag("bag_cap_attr_refreshed", p:GetAttribute("BagCap") == baseCap + 10, p:GetAttribute("BagCap"), baseCap + 10)
		for _ = 2, 5 do
			service.BuyPerk(p, BAG)
		end
		flag("bag_five_buys", p:GetAttribute("AscensionPerk_" .. BAG) == 5, p:GetAttribute("AscensionPerk_" .. BAG), 5)
		flag("bag_cap_plus_50", gacha.BagCap(p) == baseCap + 50, gacha.BagCap(p), baseCap + 50)
		refused("bag_sixth", p, BAG, R.PerkMax)
		flag("bag_points_left", p:GetAttribute("AscensionPoints") == 5, p:GetAttribute("AscensionPoints"), 5)

		-- Trails: owned once, cost 1 / 2 / 3
		accepted = service.BuyPerk(p, GOLD)
		flag("buy_gold_trail_ok", accepted == true)
		flag("gold_trail_cost_2", p:GetAttribute("AscensionPoints") == 3, p:GetAttribute("AscensionPoints"), 3)
		flag("gold_trail_owned_copy", market.Copies(p, "Trail", GOLD) == 1, market.Copies(p, "Trail", GOLD), 1)
		refused("gold_trail_twice", p, GOLD, R.PerkOwned)
		refused("prism_short_points", fresh(2), PRISM, R.NoPoints)
		refused("zero_points", fresh(0), VIOLET, R.NoPoints)
		local q = fresh(3)
		refused("unknown_id", q, "rainbow_trail", R.UnknownPerk)
		refused("nil_id", q, nil, R.UnknownPerk)
		refused("table_id", q, { Id = VIOLET }, R.UnknownPerk)
		local pz = fresh(3)
		pz:SetAttribute("DataLoaded", false)
		refused("unloaded", pz, VIOLET, R.NotLoaded)
		pz:SetAttribute("DataLoaded", true)
		pz:SetAttribute("Travelling", true)
		refused("travelling", pz, VIOLET, R.Travelling)
		pz:SetAttribute("Travelling", nil)
		pz:SetAttribute("AutoRacing", true)
		flag("auto_race_does_not_block", service.BuyPerk(pz, VIOLET) == true)

		-- No refund path: neither the Market nor a second module sells a perk back
		flag("no_refund_api", service.RefundPerk == nil and service.SellPerk == nil)

		-- Trails equip in the normal slots like Market trails, and never add speed (DD 4.52)
		local t = fresh(6)
		service.BuyPerk(t, PRISM)
		local cruiseBefore = gacha.CruiseFor(t, "starter")
		local equipped, why = marketService.Equip(t, "Trail", PRISM, 2)
		flag("trail_equips_in_slot", equipped == true, tostring(why))
		flag("trail_slot_attr", t:GetAttribute(market.SlotAttribute(2, "Trail")) == PRISM)
		flag(
			"trail_never_adds_speed",
			near(gacha.CruiseFor(t, "starter"), cruiseBefore),
			gacha.CruiseFor(t, "starter"),
			cruiseBefore
		)
		local item = market.Get("Trail", PRISM)
		flag("trail_item_speed_1", item ~= nil and item.SpeedMulti == 1, item and item.SpeedMulti, 1)
		flag("trail_multi_1", market.TrailMulti(t, 2) == 1, market.TrailMulti(t, 2), 1)
		local unowned = fresh(6)
		local eq2, why2 = marketService.Equip(unowned, "Trail", VIOLET, 1)
		flag("unowned_trail_cannot_equip", eq2 == false, tostring(why2))
		-- the Market never sells one, for Money or otherwise
		unowned.leaderstats.Money.Value = 1e30
		local bought = marketService.Purchase(unowned, "Trail", VIOLET)
		flag("market_never_sells_perk_trail", bought == false and market.Copies(unowned, "Trail", VIOLET) == 0)
		flag("market_get_finds_perk_trail", market.Get("Trail", VIOLET) ~= nil)
		local wear = type(market.Wearable) == "function" and market.Wearable("Trail") or {}
		local listed = {}
		for _, w in wear do
			listed[w.Id] = true
		end
		flag("backpack_lists_perk_trails", listed[VIOLET] and listed[GOLD] and listed[PRISM] and listed.rainbow_trail)
		local effects = H.module(Shared, "RunnerEffects")
		local profiles = effects and effects.Profiles or {}
		flag("effect_profiles_exist", profiles[VIOLET] ~= nil and profiles[GOLD] ~= nil and profiles[PRISM] ~= nil)
		local art = H.module(Shared, "MarketArtConfig") or {}
		flag("trail_icons_exist", art[VIOLET] ~= nil and art[GOLD] ~= nil and art[PRISM] ~= nil)
		-- Market save keeps perk trails out of OwnedTrails (ownership is AscensionPerks)
		local snap = marketService.Snapshot(t)
		flag("owned_trails_never_saves_perk", table.find(snap.OwnedTrails, PRISM) == nil)

		-- Remote guard: a second request inside the cooldown is refused and changes nothing
		service.PERK_COOLDOWN = 5
		local g = fresh(5)
		local first = service.BuyPerk(g, VIOLET)
		refused("rate_limited", g, BAG, R.Wait)
		flag("rate_limited_first_ok", first == true)
		service.PERK_COOLDOWN = 0
		-- ten fast buys never pass the cap or the points
		local spam = fresh(3)
		for _ = 1, 10 do
			service.BuyPerk(spam, BAG)
		end
		flag(
			"spam_spends_only_points",
			spam:GetAttribute("AscensionPoints") == 0 and spam:GetAttribute("AscensionPerk_" .. BAG) == 3,
			tostring(spam:GetAttribute("AscensionPoints"))
				.. " "
				.. tostring(spam:GetAttribute("AscensionPerk_" .. BAG))
		)

		-- Save: VERSION 21; old saves start empty; round trip; junk cleaned; trail equip survives the load
		local clone = Server.PlayerData:Clone()
		clone.Name, clone.Parent = "ServerTestAscensionPerkData", Server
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
		local old, oldId = join({ Version = 20, Ascension = 2, AscensionPoints = 2, RebirthBest = 20 })
		flag("migration_20_empty_perks", (old:GetAttribute("AscensionSpent") or 0) == 0)
		flag(
			"migration_20_points_kept",
			old:GetAttribute("AscensionPoints") == 2,
			old:GetAttribute("AscensionPoints"),
			2
		)
		saveData.Save(old, oldId)
		local oldRecord = store.data[saveData.KeyFor(oldId)] or {}
		flag("save_version_current", oldRecord.Version == VERSION, oldRecord.Version, VERSION)
		flag(
			"migration_20_writes_empty_perks",
			type(oldRecord.AscensionPerks) == "table"
				and oldRecord.AscensionPerks.Spent == 0
				and next(oldRecord.AscensionPerks.Owned or { x = 1 }) == nil
		)
		local cur, curId = join({
			Version = VERSION,
			Ascension = 6,
			AscensionPoints = 1,
			RebirthBest = 20,
			AscensionPerks = { Spent = 5, Owned = { [BAG] = 2, [PRISM] = 1 } },
			SlotItems = { { Trail = PRISM }, {}, {} },
		})
		flag("load_bag_count", cur:GetAttribute("AscensionPerk_" .. BAG) == 2)
		flag("load_trail_owned", market.Copies(cur, "Trail", PRISM) == 1)
		flag("load_trail_stays_equipped", cur:GetAttribute(market.SlotAttribute(1, "Trail")) == PRISM)
		flag("load_spent", cur:GetAttribute("AscensionSpent") == 5, cur:GetAttribute("AscensionSpent"), 5)
		flag("load_bag_cap", gacha.BagCap(cur) == baseCap + 20, gacha.BagCap(cur), baseCap + 20)
		saveData.Save(cur, curId)
		local record = store.data[saveData.KeyFor(curId)] or {}
		local saved = record.AscensionPerks or {}
		flag(
			"save_round_trip",
			saved.Spent == 5 and saved.Owned and saved.Owned[BAG] == 2 and saved.Owned[PRISM] == 1,
			H.same(saved, { Spent = 5, Owned = { [BAG] = 2, [PRISM] = 1 } }) and "same" or "differs"
		)
		flag("save_owned_trails_no_perk", table.find(record.OwnedTrails or {}, PRISM) == nil)
		local junk = join({ Version = VERSION, AscensionPerks = { Spent = "x", Owned = { [BAG] = 77, zz = 1 } } })
		flag("junk_bag_capped", junk:GetAttribute("AscensionPerk_" .. BAG) == 5)
		flag(
			"junk_spent_covers_owned",
			junk:GetAttribute("AscensionSpent") == 5,
			junk:GetAttribute("AscensionSpent"),
			5
		)
		local unowned2 = join({ Version = VERSION, SlotItems = { { Trail = GOLD }, {}, {} } })
		flag("unowned_trail_dropped_on_load", unowned2:GetAttribute(market.SlotAttribute(1, "Trail")) == nil)

		-- Shared across worlds: a top-level key
		local perWorld = {}
		for _, key in require(Shared.WorldConfig).PROGRESS_KEYS do
			perWorld[key] = true
		end
		flag("perks_shared_across_worlds", not perWorld.AscensionPerks)

		-- /wipe resets the perks with the other Ascension keys (proposed) and takes the trail off its slot
		local admin = H.module(Server, "AdminService")
		if admin then
			H.patch(admin, "IsAdmin", function()
				return true
			end)
			local w = fresh(4)
			service.BuyPerk(w, BAG)
			service.BuyPerk(w, VIOLET)
			marketService.Equip(w, "Trail", VIOLET, 1)
			admin.Run(w, "/wipe")
			flag(
				"admin_wipe_resets_perks",
				(w:GetAttribute("AscensionSpent") or 0) == 0
					and w:GetAttribute("AscensionPerk_" .. BAG) == nil
					and market.Copies(w, "Trail", VIOLET) == 0
					and w:GetAttribute(market.SlotAttribute(1, "Trail")) == nil
			)
			H.restoreAll()
		end
	end, debug.traceback)
	flag("ascension_perks_ran", ok, ok and 1 or tostring(err), 1)
	service.PERK_COOLDOWN = oldCooldown
	H.restoreAll()
	for _, item in cleanup do
		pcall(function()
			item:Destroy()
		end)
	end
	return r
end

return Tests
