--!nonstrict
-- BRIEF: design doc 4.51 Badges (owner 2026-12-08), docs/BADGES_SPEC.md. Seven milestone badges, awarded once by the server
-- in both worlds; an id of 0 is "not created yet" and never awarded; the join check awards what the save already shows; a
-- failed award is retried on the next trigger and never breaks play; UserHasBadgeAsync is asked once per player, badge and
-- session. Every Roblox call goes through an injected fake adapter (BadgeAwards.SetAdapter): never the real BadgeService.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.badges
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Server = script.Parent.Parent
local Tests = {}

local KEYS = { "FirstVictory", "TrackTenChampion", "Reborn", "BossBreaker", "MythicPull", "RiftWalker", "SquadUp" }
local UID = -75100 -- fake players' UserIds count up from here

-- A fake BadgeService: records every call; `owned[userId][badgeId]` is Roblox's truth. `failAward` / `failHas`: how many of
-- the next calls error; `falseAward`: how many of the next awards return false.
local function fakeAdapter()
	local fake = { owned = {}, awards = {}, hasCalls = {}, failAward = 0, failHas = 0, falseAward = 0 }
	function fake.Has(userId, badgeId)
		local key = userId .. ":" .. badgeId
		fake.hasCalls[key] = (fake.hasCalls[key] or 0) + 1
		if fake.failHas > 0 then
			fake.failHas -= 1
			error("fake UserHasBadgeAsync failed")
		end
		return fake.owned[userId] ~= nil and fake.owned[userId][badgeId] == true
	end
	function fake.Award(userId, badgeId)
		local key = userId .. ":" .. badgeId
		if fake.failAward > 0 then
			fake.failAward -= 1
			error("fake AwardBadge failed")
		end
		if fake.falseAward > 0 then
			fake.falseAward -= 1
			return false
		end
		fake.awards[key] = (fake.awards[key] or 0) + 1
		fake.owned[userId] = fake.owned[userId] or {}
		fake.owned[userId][badgeId] = true
		return true
	end
	function fake.count(userId, badgeId)
		return fake.awards[userId .. ":" .. badgeId] or 0
	end
	function fake.total()
		local n = 0
		for _, c in fake.awards do
			n += c
		end
		return n
	end
	return fake
end

local function rollableOf(catalog, rarity, world)
	for _, spec in catalog.Rollable(world) do
		if spec.Rarity == rarity and spec.Rollable then
			return spec.Id
		end
	end
	return nil
end

function Tests.badges()
	local r, flag = H.report("badges")
	local config = H.module(Shared, "BadgeConfig")
	local awards = H.module(Server, "BadgeAwards")
	local catalog = H.module(Shared, "CharacterCatalog")
	local world = require(Shared.WorldConfig).Id
	local api = config ~= nil
		and awards ~= nil
		and catalog ~= nil
		and type(config.IDS) == "table"
		and type(config.List) == "table"
		and type(awards.Award) == "function"
		and type(awards.SetAdapter) == "function"
		and type(awards.ResetSession) == "function"
		and type(awards.Watch) == "function"
		and type(awards.Forget) == "function"
		and type(awards.JoinCheck) == "function"
		and type(awards.RaceWon) == "function"
		and type(awards.Rebirthed) == "function"
		and type(awards.BossDefeated) == "function"
		and type(awards.Rolled) == "function"
		and type(awards.Start) == "function"
	flag("badges_api_exists", api == true)
	-- DD 4.58 / AUDIO_SPEC 4.2 MetaBadge: a real new award tells that player's client (Remotes.BadgeAwarded)
	flag(
		"notify_remote_named",
		awards and awards.REMOTE == "BadgeAwarded",
		awards and tostring(awards.REMOTE),
		"BadgeAwarded"
	)
	if not api then
		return r
	end

	-- Config: the seven keys, generic names and descriptions, every id 0 until the owner creates the badges
	local listed = {}
	for _, row in config.List do
		listed[row.Key] = row
	end
	for _, key in KEYS do
		local row = listed[key]
		flag("config_has_" .. key, row ~= nil and type(row.Name) == "string" and type(row.Description) == "string")
		flag("config_id_is_0_" .. key, config.IDS[key] == 0, config.IDS[key], 0)
		if row and catalog then
			local realNameIn = require(script.Parent.CatalogTests).realNameIn
			local text = string.gsub(string.lower(row.Name .. " " .. row.Description), "[^%w]+", "_")
			local hit = realNameIn(text)
			-- no tweaked character or series name either: the text is generic (design doc 4.51)
			local named = nil
			for _, spec in catalog.Everything() do
				if type(spec.Name) == "string" and #spec.Name >= 4 then
					if
						string.find(string.lower(row.Name .. " " .. row.Description), string.lower(spec.Name), 1, true)
					then
						named = spec.Name
					end
				end
			end
			flag("config_generic_text_" .. key, hit == nil and named == nil, hit or named or 0, 0)
		end
	end
	flag("config_has_exactly_7", #config.List == #KEYS, #config.List, #KEYS)

	local cleanup = {}
	local fake = fakeAdapter()
	local nextId = UID
	local function newPlayer()
		nextId -= 1
		return H.player(cleanup, nextId), nextId
	end
	local ids = {}
	for i, key in KEYS do
		ids[key] = 9000 + i
	end
	local notified = {} -- userId:key -> count of BadgeAwards.Notify calls
	local function notes(userId, key)
		return notified[userId .. ":" .. key] or 0
	end
	local savedNotify = awards.Notify
	local ok, err = xpcall(function()
		awards.SetAdapter(fake)
		awards.ResetSession()
		awards.Notify = function(player, key)
			local id = player:GetAttribute("UserId")
			notified[tostring(id) .. ":" .. tostring(key)] = (notified[tostring(id) .. ":" .. tostring(key)] or 0) + 1
		end

		-- An id of 0 never reaches the adapter, for every key and every trigger
		local p0, u0 = newPlayer()
		for _, key in KEYS do
			awards.Award(p0, key)
		end
		awards.RaceWon(p0, 10)
		awards.Rebirthed(p0)
		awards.BossDefeated({ p0 })
		flag("id_0_never_awards", fake.total() == 0, fake.total(), 0)
		local hasAny = 0
		for _, c in fake.hasCalls do
			hasAny += c
		end
		flag("id_0_never_asks", hasAny == 0, hasAny, 0)
		flag("unknown_key_ignored", pcall(awards.Award, p0, "NoSuchBadge") == true)
		flag("non_player_ignored", pcall(awards.Award, "not a player", "FirstVictory") == true)

		-- Created badges from here on
		for key, id in ids do
			H.patch(config.IDS, key, id)
		end

		-- Once per player per key: repeated triggers award once and stop asking Roblox
		local p1, u1 = newPlayer()
		for _ = 1, 3 do
			awards.Award(p1, "FirstVictory")
		end
		flag("awarded_once", fake.count(u1, ids.FirstVictory) == 1, fake.count(u1, ids.FirstVictory), 1)
		local asks = fake.hasCalls[u1 .. ":" .. ids.FirstVictory] or 0
		flag("has_asked_once_per_session", asks == 1, asks, 1)
		local p2, u2 = newPlayer()
		awards.Award(p2, "FirstVictory")
		flag("second_player_own_award", fake.count(u2, ids.FirstVictory) == 1, fake.count(u2, ids.FirstVictory), 1)
		flag("notify_once_on_new_award", notes(u1, "FirstVictory") == 1, notes(u1, "FirstVictory"), 1)
		flag("notify_second_player", notes(u2, "FirstVictory") == 1, notes(u2, "FirstVictory"), 1)

		-- Already owned on Roblox: asked once, cached, never awarded
		local p3, u3 = newPlayer()
		fake.owned[u3] = { [ids.Reborn] = true }
		awards.Award(p3, "Reborn")
		awards.Award(p3, "Reborn")
		flag("owned_not_awarded", fake.count(u3, ids.Reborn) == 0, fake.count(u3, ids.Reborn), 0)
		local asks3 = fake.hasCalls[u3 .. ":" .. ids.Reborn] or 0
		flag("owned_has_cached", asks3 == 1, asks3, 1)
		flag("owned_never_notifies", notes(u3, "Reborn") == 0, notes(u3, "Reborn"), 0)

		-- A failed award (error, then false) breaks nothing and is retried on the next trigger
		local p4, u4 = newPlayer()
		fake.failAward = 1
		local ran = pcall(awards.Award, p4, "BossBreaker")
		flag("failed_award_never_throws", ran == true)
		flag("failed_award_not_counted", fake.count(u4, ids.BossBreaker) == 0, fake.count(u4, ids.BossBreaker), 0)
		fake.falseAward = 1
		awards.Award(p4, "BossBreaker")
		flag("false_award_not_counted", fake.count(u4, ids.BossBreaker) == 0, fake.count(u4, ids.BossBreaker), 0)
		flag("failed_award_never_notifies", notes(u4, "BossBreaker") == 0, notes(u4, "BossBreaker"), 0)
		awards.Award(p4, "BossBreaker")
		flag("failed_award_retried", fake.count(u4, ids.BossBreaker) == 1, fake.count(u4, ids.BossBreaker), 1)
		awards.Award(p4, "BossBreaker")
		flag("retried_award_then_once", fake.count(u4, ids.BossBreaker) == 1, fake.count(u4, ids.BossBreaker), 1)
		flag("retried_award_notifies_once", notes(u4, "BossBreaker") == 1, notes(u4, "BossBreaker"), 1)
		-- The join check on a save whose milestones are already owned on Roblox: no sound (only real new awards)
		local pj, uj = newPlayer()
		fake.owned[uj] = { [ids.Reborn] = true }
		pj:SetAttribute("RebirthBest", 2)
		awards.JoinCheck(pj)
		flag("join_owned_never_notifies", notes(uj, "Reborn") == 0, notes(uj, "Reborn"), 0)
		-- A Notify error never breaks the award
		awards.Notify = function()
			error("fake notify failed")
		end
		local pn, un = newPlayer()
		flag("notify_error_never_throws", pcall(awards.Award, pn, "RiftWalker") == true)
		flag("notify_error_award_kept", fake.count(un, ids.RiftWalker) == 1, fake.count(un, ids.RiftWalker), 1)
		-- a UserHasBadgeAsync error is not cached either: the next trigger asks again and awards
		local p5, u5 = newPlayer()
		fake.failHas = 1
		flag("failed_has_never_throws", pcall(awards.Award, p5, "SquadUp") == true)
		flag("failed_has_no_award", fake.count(u5, ids.SquadUp) == 0, fake.count(u5, ids.SquadUp), 0)
		awards.Award(p5, "SquadUp")
		flag("failed_has_retried", fake.count(u5, ids.SquadUp) == 1, fake.count(u5, ids.SquadUp), 1)

		-- The session cache is dropped on leave: a rejoin asks Roblox again (and finds it owned)
		awards.Forget(p1)
		awards.Award(p1, "FirstVictory")
		local asksAfter = fake.hasCalls[u1 .. ":" .. ids.FirstVictory] or 0
		flag("forget_asks_again", asksAfter == 2, asksAfter, 2)
		flag("forget_never_reawards", fake.count(u1, ids.FirstVictory) == 1, fake.count(u1, ids.FirstVictory), 1)

		-- Triggers
		local p6, u6 = newPlayer()
		awards.RaceWon(p6, 3)
		flag("race_win_first_victory", fake.count(u6, ids.FirstVictory) == 1, fake.count(u6, ids.FirstVictory), 1)
		flag("race_win_3_no_track_ten", fake.count(u6, ids.TrackTenChampion) == 0)
		awards.RaceWon(p6, 10)
		local wantTen = world == 1 and 1 or 0 -- World 1 Track 10 only (design doc 4.51)
		flag(
			"race_win_10_track_ten_world_" .. world,
			fake.count(u6, ids.TrackTenChampion) == wantTen,
			fake.count(u6, ids.TrackTenChampion),
			wantTen
		)
		local p7, u7 = newPlayer()
		p7:SetAttribute("RebirthLevel", 1)
		awards.Rebirthed(p7)
		flag("rebirth_reborn", fake.count(u7, ids.Reborn) == 1, fake.count(u7, ids.Reborn), 1)
		local pa, ua = newPlayer()
		local pb, ub = newPlayer()
		awards.BossDefeated({ pa, pb })
		flag(
			"boss_defeated_every_member",
			fake.count(ua, ids.BossBreaker) == 1 and fake.count(ub, ids.BossBreaker) == 1
		)
		local mythic = rollableOf(catalog, "Mythic", world)
		local rare = rollableOf(catalog, "Rare", world)
		flag("catalog_has_rollable_mythic", mythic ~= nil)
		local p8, u8 = newPlayer()
		awards.Rolled(p8, rare)
		flag("rare_roll_no_mythic", fake.count(u8, ids.MythicPull) == 0)
		awards.Rolled(p8, catalog.EXCLUSIVE_ID)
		flag("exclusive_never_mythic_pull", fake.count(u8, ids.MythicPull) == 0)
		awards.Rolled(p8, mythic)
		flag("mythic_roll_awarded", fake.count(u8, ids.MythicPull) == 1, fake.count(u8, ids.MythicPull), 1)

		-- Watch: SquadFriends > 0 awards Squad Up (0 does not); DataLoaded runs the join check
		local p9, u9 = newPlayer()
		awards.Watch(p9)
		p9:SetAttribute("SquadFriends", 0)
		task.wait() -- Studio defers signal handlers (SignalBehavior Deferred)
		flag("squad_0_no_award", fake.count(u9, ids.SquadUp) == 0)
		p9:SetAttribute("SquadFriends", 2)
		task.wait() -- Studio defers signal handlers (SignalBehavior Deferred)
		flag("squad_up_awarded", fake.count(u9, ids.SquadUp) == 1, fake.count(u9, ids.SquadUp), 1)
		p9:SetAttribute("RebirthLevel", 3)
		p9:SetAttribute("DataLoaded", true)
		task.wait() -- Studio defers signal handlers (SignalBehavior Deferred)
		flag("watch_join_check_on_loaded", fake.count(u9, ids.Reborn) == 1, fake.count(u9, ids.Reborn), 1)

		-- Retro join check from the save
		local gacha = H.module(Server, "GachaService")
		local fresh, uf = newPlayer()
		fresh:SetAttribute("RebirthLevel", 0)
		fresh:SetAttribute("BestTrack", 0)
		awards.JoinCheck(fresh)
		local freshWant = world == 2 and 1 or 0 -- Rift Walker: arriving in World 2 is the milestone itself
		local fromSave = fake.count(uf, ids.Reborn)
			+ fake.count(uf, ids.TrackTenChampion)
			+ fake.count(uf, ids.MythicPull)
			+ fake.count(uf, ids.FirstVictory)
		flag("fresh_join_nothing_from_save", fromSave == 0, fromSave, 0)
		flag(
			"rift_walker_world_" .. world,
			fake.count(uf, ids.RiftWalker) == freshWant,
			fake.count(uf, ids.RiftWalker),
			freshWant
		)
		local vet, uv = newPlayer()
		vet:SetAttribute("RebirthLevel", 2)
		vet:SetAttribute(world == 1 and "BestTrack" or "World1BestTrack", 10)
		if world == 2 then
			vet:SetAttribute("BestTrack", 1) -- World 2's own progress never counts for the World 1 badge
		end
		if gacha then
			gacha.Setup(vet)
			gacha.Grant(vet, mythic)
		end
		awards.JoinCheck(vet)
		flag("retro_reborn", fake.count(uv, ids.Reborn) == 1, fake.count(uv, ids.Reborn), 1)
		flag("retro_track_ten", fake.count(uv, ids.TrackTenChampion) == 1, fake.count(uv, ids.TrackTenChampion), 1)
		flag("retro_mythic", fake.count(uv, ids.MythicPull) == 1, fake.count(uv, ids.MythicPull), 1)
		if world == 2 then
			local w2only, uw = newPlayer()
			w2only:SetAttribute("BestTrack", 10) -- World 2 Track 10 is not the World 1 milestone
			awards.JoinCheck(w2only)
			flag("w2_best_track_not_track_ten", fake.count(uw, ids.TrackTenChampion) == 0)
		end
		-- the exclusive runner alone (Mythic rarity, never rolled) is not a Mythic pull
		local exclusive, ue = newPlayer()
		if gacha then
			gacha.Setup(exclusive)
			local entry = Instance.new("StringValue") -- as GachaService.GrantExclusive adds it
			entry.Name, entry.Value = catalog.EXCLUSIVE_ID, catalog.EXCLUSIVE_ID
			entry.Parent = exclusive:FindFirstChild("GachaData")
		end
		awards.JoinCheck(exclusive)
		flag("retro_exclusive_not_mythic", fake.count(ue, ids.MythicPull) == 0)

		-- Wiring: a real Mythic roll through GachaService and a real rebirth through RebirthService reach the awards
		if gacha then
			local GachaConfig = require(Shared.GachaConfig)
			local roller, ur = newPlayer()
			gacha.Setup(roller)
			local original = H.patch(GachaConfig, "Roll", function()
				return mythic
			end)
			local rolled = gacha.Roll(roller)
			GachaConfig.Roll = original
			flag("gacha_roll_ran", rolled ~= nil)
			flag("gacha_mythic_roll_wired", fake.count(ur, ids.MythicPull) == 1, fake.count(ur, ids.MythicPull), 1)
		end
		local rebirth = H.module(Server, "RebirthService")
		local data = H.module(Server, "PlayerData")
		local rebirthConfig = require(Shared.RebirthConfig)
		if rebirth and data and gacha and not require(Shared.BigMoney).LIVE then
			local rp, ur = newPlayer()
			data.Setup(rp)
			gacha.Setup(rp)
			rp:SetAttribute("DataLoaded", true)
			rp.leaderstats.Money.Value = rebirthConfig.Requirements(0).Money
			local old = rebirth.REMOTE_COOLDOWN
			rebirth.REMOTE_COOLDOWN = 0
			local accepted = rebirth.Rebirth(rp)
			rebirth.REMOTE_COOLDOWN = old
			flag("rebirth_ran", accepted == true)
			flag("rebirth_wired", fake.count(ur, ids.Reborn) == 1, fake.count(ur, ids.Reborn), 1)
		end
		flag("id_0_player_untouched", fake.owned[u0] == nil)
	end, debug.traceback)
	flag("badges_completed", ok, ok and 1 or tostring(err))
	awards.Notify = savedNotify
	H.restoreAll()
	if awards.SetAdapter then
		awards.SetAdapter(nil) -- back to BadgeService
	end
	if awards.ResetSession then
		awards.ResetSession()
	end
	for _, p in cleanup do
		p:Destroy()
	end
	return r
end

return Tests
