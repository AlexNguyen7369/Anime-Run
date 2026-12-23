--!nonstrict
-- Saved player stats: Money, the character gacha (inventory, equipped character, rolls, stat allocation), the upgrade tree
-- (owned tiles, BestTrack, TurboCount). There is no Speed stat (owner 2026-11-01, design doc
-- 4.13): an old save's Speed is kept in the record but never read. The server owns them: leaderstats replicate down to clients, nothing a client sends ever changes a value. Data is
-- kept in a DataStore; if the store cannot be read (Studio without API access, outage) the player is
-- flagged DataFailed and their stats are never written, so a failed load can not wipe a save (a live player is then
-- kicked with a rejoin message). A record written by a newer VERSION is played read-only (DataReadOnly), never written.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BoostConfig = require(Shared:WaitForChild("BoostConfig"))
local MarketConfig = require(Shared:WaitForChild("MarketConfig"))
local TrackRegistry = require(Shared:WaitForChild("TrackRegistry"))
local RebirthConfig = require(Shared:WaitForChild("RebirthConfig"))
local PayoutCurve = require(Shared:WaitForChild("PayoutCurve"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local WorldSave = require(Shared:WaitForChild("WorldSave"))
local MoneyService = require(script.Parent.MoneyService)
local GachaService = require(script.Parent.GachaService)
local UpgradeService = require(script.Parent.UpgradeService)
local MarketService = require(script.Parent.MarketService)
local RebirthService = require(script.Parent.RebirthService)
local AscensionService = require(script.Parent.AscensionService)
local AudioSettingsService = require(script.Parent.AudioSettingsService)
local BoostService = require(script.Parent.BoostService)
local DailyLoginService = require(script.Parent.DailyLoginService)
local QuestService = require(script.Parent.QuestService)
local ShopService = require(script.Parent.ShopService)
local GiftMailbox = require(script.Parent.GiftMailbox)
local RaceTimeService = require(script.Parent.RaceTimeService)
local SidekickService = require(script.Parent.SidekickService)
local RelicService = require(script.Parent.RelicService)
local ShadowStore = require(script.Parent.ShadowStore)

local PlayerData = {}

local STORE_NAME = "PlayerStats_v2" -- v2: test saves wiped for the Speed stat scale (owner 2026-10-30); v1 kept untouched
local VERSION = 22 -- 22: AudioSettings (design doc 4.58, owner 2026-12-23; docs/AUDIO_SPEC.md 6); 21: AscensionPerks (design doc 4.52 perk list, owner 2026-12-16; docs/ASCENSION_SPEC.md 11.2); 20: Ascension, AscensionPoints, RebirthBest (design doc 4.52, docs/ASCENSION_SPEC.md); 19: Dojos removed, workshop level prices refunded once (design doc 4.43); 18: BossCredit (docs/BOSS_EVENT_SPEC.md "Paid spawn"); 17: SidekickPity, SidekickLegendaryPity (design doc 4.36); 16: Relics, RelicGear (design doc 4.38); 15: Sidekicks, CharacterGear, SidekickAutoSell, SidekickFreeUsed (design doc 4.36); 14: Gems (design doc 4.35); 13: Team of up to 3 ids (docs/TEAM_AND_STAMINA_SPEC.md); 12: car Copies and the workshop Showcase (GachaService); 11: per-track NPC race personal bests
-- 8: session lock, MoneyEarned, DuelWins; 9: Receipts, Codes (docs/SAVE_SPEC.md)
local MAX_MONEY = 1e30 -- owner 2026-10-27: World 2 payouts reach about 1e20
local AUTOSAVE_SECONDS = 60
-- A save keeps every stored key it does not write: the retired ones (Speed, design doc 4.13; EquippedAura /
-- EquippedTrail, replaced by SlotItems (u4); Level, XP) stay in old saves, never read, and a newer server's fields
-- survive this one. Only these go, dropped at the first VERSION 19 save (design doc 4.43):
local DROPPED_KEYS = { "WorkshopLevel", "WorkshopStat", "Showcase" }
local GIFT_TOMBSTONE_DAYS = 90 -- a claimed gift's mailbox entry and receipt are pruned this long after it arrived
local MAX_DUEL_WINS = 1e9

-- Session lock (docs/SAVE_SPEC.md): the saved record names the server that holds it, so two servers never
-- write the same save.
PlayerData.LOCK_TIMEOUT = 120 -- seconds: a lock this old is dead and may be taken
PlayerData.LOAD_RETRIES = 3 -- attempts in total
PlayerData.LOAD_RETRY_WAIT = 2 -- seconds between attempts (a store error waits attempt x this)
PlayerData.LOCK_WAIT = PlayerData.LOCK_TIMEOUT -- seconds a load keeps retrying a lock another server holds
PlayerData.FAIL_KICK = "Your data could not load. Please rejoin."
-- Saved-data audit 2026-11-29 D-08: a held lock is asked again LOCK_STEADY_TRIES times LOAD_RETRY_WAIT apart (the other
-- server is usually saving the player out right now), then the wait doubles up to LOCK_MAX_WAIT; the last wait is cut
-- to what is left of LOCK_WAIT.
PlayerData.LOCK_STEADY_TRIES = 3
PlayerData.LOCK_MAX_WAIT = 30
-- D-06: a release save (leave, shutdown) hit by a store error is tried again RELEASE_RETRIES times, waiting 1, 2, 4 s
-- (7 s in all, inside BindToClose's 30 s).
PlayerData.RELEASE_RETRIES = 3
PlayerData.RELEASE_RETRY_WAIT = 1

local store = nil
local clock = os.time
-- Save queue by save key (not Player instance), so a rejoin of the same user waits for the old instance's leave save
-- (D-04). saving[key]: a save of that key is in flight. pending[key]: saves of that key waiting or in flight.
local saving = {}
local pending = {}
local giftReceipts = setmetatable({}, { __mode = "k" })
-- D-03: every load that takes the lock gets the next session number (Lock.Seq; each save also keeps it in the record's
-- SessionSeq, so it outlives a released lock). A save from a session older than the stored one is refused unless this
-- server started that newer session itself, so a stale server never overwrites a newer session on another server,
-- even one that already released the lock. Load writes nothing but the lock, as before.
local sessions = setmetatable({}, { __mode = "k" }) -- [player] = the session number of its load
local issued = {} -- [server session id][save key] = the highest session number this server's loads took

local function cleanSeq(value)
	return type(value) == "number" and value == value and value < 2 ^ 52 and math.max(0, math.floor(value)) or 0
end

local function storedSeq(record)
	if type(record) ~= "table" then
		return 0
	end
	return math.max(cleanSeq(record.SessionSeq), type(record.Lock) == "table" and cleanSeq(record.Lock.Seq) or 0)
end

-- True when the stored record belongs to a newer session than `mySeq` that another server started.
local function newerSession(record, key, mySeq)
	if type(mySeq) ~= "number" then
		return false
	end
	local seq = storedSeq(record)
	local mine = issued[PlayerData.SessionId()]
	return seq > mySeq and seq > (mine and mine[key] or 0)
end
-- D-07: players whose release save has run; a later normal save for one who left never takes the lock back.
local released = setmetatable({}, { __mode = "k" })

function PlayerData.SetClock(fn)
	clock = fn or os.time
end

local leaveHooks = {}
-- LC-03: the load guard holds only players still here (Leaving drops them); releasing is weak, one release save each.
local loading = {}
local releasing = setmetatable({}, { __mode = "k" })

local defaultSession = nil
local sessionId = nil

-- This server's id in save locks: game.JobId, or a GUID made once when JobId is empty (Studio).
function PlayerData.SessionId()
	if sessionId then
		return sessionId
	end
	if not defaultSession then
		defaultSession = game.JobId ~= "" and game.JobId or HttpService:GenerateGUID(false)
	end
	return defaultSession
end

-- Tests: act as another server. nil restores the default.
function PlayerData.SetSessionId(id)
	sessionId = id
end

-- True when another server holds a lock that has not timed out.
local function lockedElsewhere(record, at)
	local lock = type(record) == "table" and record.Lock
	return type(lock) == "table"
		and lock.Id ~= PlayerData.SessionId()
		and type(lock.At) == "number"
		and at - lock.At < PlayerData.LOCK_TIMEOUT
end

local isolated = nil -- the in-memory store, once a test harness has started in this session

local noStore = false -- test seam: SetStore(false), no store can be opened (as when GetDataStore throws)
local kickFn = nil -- test seam: SetKick(fn), replaces the kick of every load failure

function PlayerData.SetStore(newStore)
	noStore = newStore == false
	if noStore then
		store = nil
		return
	end
	store = newStore or isolated -- nil after IsolateForTests goes back to the copy, never to the DataStore
end

-- Test seam: fn(player, message) replaces the kick of every load failure, Studio included; nil puts the real kick back.
function PlayerData.SetKick(fn)
	kickFn = fn
end

local function getStore()
	if noStore then
		return nil
	end
	if store == nil then
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(STORE_NAME)
		end)
		if ok then
			store = result
		end
	end
	return store
end

-- Studio only (design doc 4.24 "Harness saves"): from this call on, this session's saves go to an in-memory copy of
-- the save (Server/ShadowStore: each key read once from the store in use, nothing written back). There is no way
-- back in the same session. Called by every test harness before it changes a player. Waits for a save already in
-- flight, which still carries the state from before the tests. Returns true when the session is isolated. Yields.
function PlayerData.IsolateForTests()
	if not RunService:IsStudio() then
		return false
	end
	if not isolated then
		isolated = ShadowStore.new(getStore())
		store = isolated
		PlayerData.Isolated = true
	end
	while next(pending) do
		task.wait()
	end
	return true
end

-- Studio only: ReplicatedStorage attribute TestSaveKey = "<name>", set in Edit, plays this server on a separate test save, so
-- a fresh-save check never reads or writes the tester's real save. A new name is a new save. Read once: changing it during
-- Play must not send test data to the real key. Leaderboards skip these sessions.
PlayerData.TestSave = RunService:IsStudio() and ReplicatedStorage:GetAttribute("TestSaveKey") or nil

function PlayerData.KeyFor(userId)
	if PlayerData.TestSave then
		return "Test_" .. tostring(PlayerData.TestSave) .. "_" .. tostring(userId)
	end
	return "Player_" .. tostring(userId)
end

-- Integer in [lo, hi]; anything that is not a real number becomes the default.
-- Design doc 4.43: the Money paid for workshop levels 2..n (the removed Dojos, 4.19 prices) comes back once, with the
-- VERSION 19 write. Older records never stored a Version the loader read, so a missing one counts as old.
local function workshopRefund(data)
	if (tonumber(data.Version) or 0) >= 19 or type(data.WorkshopLevel) ~= "number" then
		return 0
	end
	local refund = 0
	-- shortcut: 10 and 500 are the removed WorkshopConfig.MAX_LEVEL and first price; they never change again
	for level = 2, math.clamp(math.floor(data.WorkshopLevel), 1, 10) do
		refund += PayoutCurve.Cost(500, level - 1)
	end
	return refund
end

local function cleanInt(value, lo, hi, default)
	if type(value) ~= "number" or value ~= value then
		return default
	end
	return math.floor(math.clamp(value, lo, hi))
end

-- Creates leaderstats with Money (idempotent). Works on any Instance.
function PlayerData.Setup(player)
	RaceTimeService.Setup(player)
	MoneyService.Setup(player)
	RebirthService.Setup(player)
	BoostService.Setup(player)
	DailyLoginService.Setup(player)
	QuestService.Setup(player)
	if player:GetAttribute("RebirthLevel") == nil then
		player:SetAttribute("RebirthLevel", RebirthConfig.DEFAULT_LEVEL)
	end
	AscensionService.Setup(player)
end

-- Returns true if the stats were loaded (or newly created). Yields.
function PlayerData.Load(player, userId)
	if player:GetAttribute("DataLoaded") then
		return true
	end
	userId = userId or player.UserId
	local money = MoneyService.Setup(player)
	local function failed()
		player:SetAttribute("DataFailed", true)
		if kickFn then
			kickFn(player, PlayerData.FAIL_KICK)
		-- Studio without API access plays on unsaved; a live player is told and sent back to rejoin.
		elseif player.Parent and player:IsA("Player") and not RunService:IsStudio() then
			player:Kick(PlayerData.FAIL_KICK)
		end
		return false
	end
	local dataStore = getStore()
	if not dataStore then
		-- Design doc 7 "No save store" (D-10): no store can be opened at all, so the session could never be saved; the
		-- player is kicked as on a failed load.
		return failed()
	end

	-- D-04: a save of this key still queued or in flight (the same user's previous Player instance leaving this
	-- server) lands first, so the load reads it and the lock it takes is not released under the new session.
	local saveKey = PlayerData.KeyFor(userId)
	while pending[saveKey] do
		task.wait()
	end

	local function apply(data)
		money.Value = cleanInt(cleanInt(data.Money, 0, MAX_MONEY, 0) + workshopRefund(data), 0, MAX_MONEY, 0)
		player:SetAttribute("Gems", cleanInt(data.Gems, 0, MAX_MONEY, 0))
		MoneyService.ApplySave(player, data, workshopRefund(data) == 0) -- BigMoney.LIVE only: MoneyExact, GemsExact
		player:SetAttribute("BossCredit", cleanInt(data.BossCredit, 0, MAX_DUEL_WINS, 0)) -- version 17 and older: none
		-- Additive, older saves have none. Ids are judged at each join (BossEventService).
		player:SetAttribute(
			"LastBossTeam",
			type(data.LastBossTeam) == "string" and string.sub(data.LastBossTeam, 1, 200) or ""
		)
		-- version 20 and older: no perks. Before the gacha (Bag cap) and the Market (an equipped Ascension trail's copy).
		AscensionService.ApplyPerks(player, data)
		AudioSettingsService.Apply(player, data) -- version 21 and older: the defaults (design doc 4.58)
		GachaService.Apply(player, data) -- older saves have no gacha fields: starter character, nothing allocated
		GachaService.CheckStarter(player) -- a brand new save picks a starter (design doc 4.21)
		UpgradeService.Apply(player, data) -- version 3 and older: no tiles, BestTrack 0, TurboCount from Rolls % 10
		MarketService.Apply(player, data)
		RebirthService.Apply(player, data)
		BoostService.Apply(player, data)
		DailyLoginService.Apply(player, data)
		QuestService.Apply(player, data)
		SidekickService.Apply(player, data) -- version 14 and older: an empty bag, free summon unused; version 16 and older: pity counts 0
		RelicService.Apply(player, data) -- version 15 and older: no Relics
		RaceTimeService.Apply(player, data)
		ShopService.Apply(player, data) -- version 8 and older: no receipts, no codes
		giftReceipts[player] = type(data.GiftReceipts) == "table" and table.clone(data.GiftReceipts) or {}
		player:SetAttribute("MoneyEarned", cleanInt(data.MoneyEarned, 0, MAX_MONEY, 0))
		player:SetAttribute("DuelWins", cleanInt(data.DuelWins, 0, MAX_DUEL_WINS, 0))
		player:SetAttribute("Checkpoint", cleanInt(data.Checkpoint, 1, MAX_DUEL_WINS, 1)) -- design doc 4.15
		-- World 2's first-arrival welcome was given (Worlds.W2.Welcomed via WorldSave.View; older saves have none)
		player:SetAttribute("World2Welcomed", data.Welcomed == true or nil)
	end

	-- One UpdateAsync per attempt takes the lock. Nothing in the transform yields. A store error is retried
	-- LOAD_RETRIES times with a growing wait; a lock held by another server is retried until LOCK_WAIT has passed
	-- (that server may be saving this player out right now).
	local updated = nil
	local started = os.clock()
	local errors = 0
	local lockTries = 0
	while true do
		local refused = false
		local ok, result = pcall(function()
			return dataStore:UpdateAsync(PlayerData.KeyFor(userId), function(current)
				local at = clock()
				refused = lockedElsewhere(current, at)
				if refused then
					return nil
				end
				local record = type(current) == "table" and table.clone(current) or {}
				record.Lock = { Id = PlayerData.SessionId(), At = at, Seq = storedSeq(current) + 1 }
				return record
			end)
		end)
		if ok and not refused and type(result) == "table" then
			updated = result
			break
		end
		if not player.Parent then
			break
		end
		local wait
		if ok and refused then
			local left = PlayerData.LOCK_WAIT - (os.clock() - started)
			if left < PlayerData.LOAD_RETRY_WAIT then
				break
			end
			lockTries += 1
			local steps = math.max(0, lockTries - PlayerData.LOCK_STEADY_TRIES)
			wait = math.min(
				PlayerData.LOAD_RETRY_WAIT * 2 ^ steps,
				math.max(PlayerData.LOCK_MAX_WAIT, PlayerData.LOAD_RETRY_WAIT),
				left
			)
		else
			errors += 1 -- store error: never guess a save, ask again
			if errors >= PlayerData.LOAD_RETRIES then
				break
			end
			wait = PlayerData.LOAD_RETRY_WAIT * errors
		end
		task.wait(wait)
	end
	-- Hands this session's lock back now instead of holding it for LOCK_TIMEOUT.
	local function handBack()
		pcall(function()
			dataStore:UpdateAsync(PlayerData.KeyFor(userId), function(current)
				if type(current) ~= "table" or type(current.Lock) ~= "table" then
					return nil
				end
				if current.Lock.Id ~= PlayerData.SessionId() then
					return nil
				end
				local record = table.clone(current)
				record.Lock = nil
				return record
			end)
		end)
	end
	if updated and not player.Parent then
		handBack() -- left while the load was in flight
		return false
	end
	if not updated then
		return failed()
	end
	if (tonumber(updated.Version) or 0) > VERSION then
		-- Written by a newer server: play it, never write it (Save keeps only the lock up to date).
		player:SetAttribute("DataReadOnly", true)
		warn("PlayerData: save version " .. tostring(updated.Version) .. " is newer than " .. VERSION .. ", read-only")
	end
	-- LC-04: a service whose Apply errors fails the load cleanly: DataFailed, never DataLoaded, the lock handed back
	local okApply, applyErr = pcall(apply, WorldSave.View(updated, WorldConfig.Id)) -- World 2 reads its own track progress (4.47)
	if not okApply then
		warn("PlayerData: the load could not be applied: " .. tostring(applyErr))
		handBack()
		return failed()
	end
	-- Read-only mirror of World 1's BestTrack (top level of the save) for the World 2 gate rule (Server/WorldTravel
	-- .CanEnter, design doc 4.47); never saved.
	player:SetAttribute("World1BestTrack", math.max(0, math.floor(tonumber(updated.BestTrack) or 0)))
	local seq = type(updated.Lock) == "table" and updated.Lock.Seq or nil
	sessions[player] = seq
	if type(seq) == "number" then
		local mine = issued[PlayerData.SessionId()] or {}
		issued[PlayerData.SessionId()] = mine
		mine[saveKey] = math.max(mine[saveKey] or 0, seq)
	end
	released[player] = nil
	player:SetAttribute("DataFailed", nil)
	player:SetAttribute("DataLoaded", true)
	-- The mailbox was persisted even if the recipient was offline. Claim through the same
	-- atomic save path; a failed claim stays in the mailbox for the next autosave.
	if type(updated.GiftMailbox) == "table" and next(updated.GiftMailbox) then
		PlayerData.Save(player, userId)
	end
	return true
end

-- Server-only: enqueue without touching the recipient's session lock or other fields.
function PlayerData.EnqueueGift(userId, purchaseId, gift)
	if
		type(userId) ~= "number"
		or userId <= 0
		or userId % 1 ~= 0
		or type(purchaseId) ~= "string"
		or purchaseId == ""
		or #purchaseId > 200
		or not GiftMailbox.Valid(gift)
	then
		return false
	end
	local dataStore = getStore()
	if not dataStore then
		return false
	end
	local ok, result = pcall(function()
		return dataStore:UpdateAsync(PlayerData.KeyFor(userId), function(current)
			local record = type(current) == "table" and table.clone(current) or {}
			record.GiftMailbox = type(record.GiftMailbox) == "table" and table.clone(record.GiftMailbox) or {}
			if not record.GiftMailbox[purchaseId] then
				local entry = table.clone(gift)
				entry.Grants = table.clone(gift.Grants)
				entry.At = clock()
				record.GiftMailbox[purchaseId] = entry
			end
			return record
		end)
	end)
	return ok and type(result) == "table" and result.GiftMailbox[purchaseId] ~= nil
end

-- Claimed gifts: a mailbox entry and its receipt go together once GIFT_TOMBSTONE_DAYS old. An entry with no
-- time yet (older saves) gets this save's time, so it is pruned that long from now.
local function pruneGifts(record, at)
	local mailbox, receipts = record.GiftMailbox, record.GiftReceipts
	if type(mailbox) ~= "table" or type(receipts) ~= "table" then
		return
	end
	for purchaseId, entry in mailbox do
		if receipts[purchaseId] and type(entry) == "table" then
			if type(entry.At) ~= "number" then
				local stamped = table.clone(entry)
				stamped.At = at
				mailbox[purchaseId] = stamped
			elseif at - entry.At > GIFT_TOMBSTONE_DAYS * 86400 then
				mailbox[purchaseId] = nil
				receipts[purchaseId] = nil
			end
		end
	end
end

-- D-02: ids this build does not know (added by a newer build, or retired) in the potion bag, the Market lists and the
-- race bests are carried over from the stored record, so a save never deletes them. `view`: the stored record as this
-- world reads it (WorldSave.View). The payload's own tables are replaced, never changed in place.
local knownTracks = {}
for _, track in TrackRegistry.Chain() do
	knownTracks[tostring(track.Number)] = true
end

local function carryUnknown(payload, view)
	if type(view) ~= "table" then
		return
	end
	for _, field in { "Boosts", "ActiveBoosts" } do
		local stored = view[field]
		if type(stored) == "table" and type(payload[field]) == "table" then
			local out = nil
			for id, value in stored do
				if
					type(id) == "string"
					and #id <= 100
					and BoostConfig.Get(id) == nil
					and payload[field][id] == nil
					and type(value) == "number"
					and value == value
					and value >= 0
					and value < math.huge
				then
					out = out or table.clone(payload[field])
					out[id] = value
				end
			end
			payload[field] = out or payload[field]
		end
	end
	for _, kind in MarketConfig.SLOT_KINDS do
		local field = "Owned" .. kind .. "s"
		local stored = view[field]
		if type(stored) == "table" and type(payload[field]) == "table" then
			local out = nil
			for _, id in ipairs(stored) do
				if type(id) == "string" and #id <= 100 and MarketConfig.Get(kind, id) == nil then
					out = out or table.clone(payload[field])
					table.insert(out, id)
				end
			end
			payload[field] = out or payload[field]
		end
	end
	local times = view.RaceBestTimes
	if type(times) == "table" and type(payload.RaceBestTimes) == "table" then
		local out = nil
		for track, seconds in times do
			-- a track number of another build with a real time; junk keys and values still go
			if
				type(track) == "string"
				and string.match(track, "^[1-9]%d*$")
				and #track <= 6
				and not knownTracks[track]
				and payload.RaceBestTimes[track] == nil
				and type(seconds) == "number"
				and seconds > 0
				and seconds < math.huge
			then
				out = out or table.clone(payload.RaceBestTimes)
				out[track] = seconds
			end
		end
		payload.RaceBestTimes = out or payload.RaceBestTimes
	end
end

-- Returns true if the stats were written. Never writes for a player whose load failed or has not finished, or
-- when another server took the session lock. `release` (leave, shutdown) writes the record without a lock.
-- `frozen` (Server/WorldTravel's release save): the caller turned DataLoaded off to freeze a loaded player first.
local function save(player, userId, release, frozen)
	userId = userId or player.UserId
	-- Never write before the load finished: a leaving player whose GetAsync is still pending would
	-- otherwise overwrite their real save with defaults.
	if
		player:GetAttribute("DataFailed")
		or not (player:GetAttribute("DataLoaded") or frozen and player:GetAttribute("Travelling"))
	then
		return false
	end
	local dataStore = getStore()
	if not dataStore then
		return false
	end
	local money = MoneyService.Setup(player)
	local gacha = GachaService.Snapshot(player)
	local upgrades = UpgradeService.Snapshot(player)
	local market = MarketService.Snapshot(player)
	local boosts = BoostService.Snapshot(player)
	local daily = DailyLoginService.Snapshot(player)
	local quests = QuestService.Snapshot(player)
	local shop = ShopService.Snapshot(player)
	local sidekicks = SidekickService.Snapshot(player)
	local relics = RelicService.Snapshot(player)
	local ascension = AscensionService.Snapshot(player)
	local payload = {
		Money = cleanInt(money.Value, 0, MAX_MONEY, 0),
		Gems = cleanInt(player:GetAttribute("Gems"), 0, MAX_MONEY, 0),
		BossCredit = cleanInt(player:GetAttribute("BossCredit"), 0, MAX_DUEL_WINS, 0),
		LastBossTeam = player:GetAttribute("LastBossTeam") or "",
		Sidekicks = sidekicks.Sidekicks,
		CharacterGear = sidekicks.CharacterGear,
		SidekickAutoSell = sidekicks.SidekickAutoSell,
		SidekickFreeUsed = sidekicks.SidekickFreeUsed,
		SidekickPity = sidekicks.SidekickPity,
		SidekickLegendaryPity = sidekicks.SidekickLegendaryPity,
		Relics = relics.Relics,
		RelicGear = relics.RelicGear,
		Cars = gacha.Cars,
		Copies = gacha.Copies,
		Team = gacha.Team,
		Equipped = gacha.Equipped,
		Awakening = gacha.Awakening, -- World 2 only; WorldSave.Fold moves it under Worlds.W2
		Rolls = gacha.Rolls,
		StatAlloc = gacha.StatAlloc,
		AutoSell = gacha.AutoSell,
		AutoSellChance = gacha.AutoSellChance,
		Upgrades = upgrades.Upgrades,
		BestTrack = upgrades.BestTrack,
		TurboCount = upgrades.TurboCount,
		RebirthLevel = RebirthConfig.CleanLevel(player:GetAttribute("RebirthLevel")),
		Ascension = ascension.Ascension, -- design doc 4.52
		AscensionPoints = ascension.AscensionPoints,
		RebirthBest = ascension.RebirthBest,
		AscensionPerks = AscensionService.PerksSnapshot(player), -- design doc 4.52 perk list (VERSION 21)
		AudioSettings = AudioSettingsService.Snapshot(player), -- design doc 4.58 (VERSION 22); shared across worlds
		Boosts = boosts.Boosts,
		ActiveBoosts = boosts.ActiveBoosts,
		DailyStreak = daily.DailyStreak,
		DailyLast = daily.DailyLast,
		QuestDailyKey = quests.QuestDailyKey,
		QuestWeeklyKey = quests.QuestWeeklyKey,
		QuestDaily = quests.QuestDaily,
		QuestWeekly = quests.QuestWeekly,
		QuestDailyClaimed = quests.QuestDailyClaimed,
		QuestWeeklyClaimed = quests.QuestWeeklyClaimed,
		OwnedAuras = market.OwnedAuras,
		OwnedTrails = market.OwnedTrails,
		SlotItems = market.SlotItems, -- replaces EquippedAura / EquippedTrail (migrated to slot 1 on load)
		MoneyEarned = cleanInt(player:GetAttribute("MoneyEarned"), 0, MAX_MONEY, 0),
		DuelWins = cleanInt(player:GetAttribute("DuelWins"), 0, MAX_DUEL_WINS, 0),
		Receipts = shop.Receipts,
		Codes = shop.Codes,
		Checkpoint = cleanInt(player:GetAttribute("Checkpoint"), 1, MAX_DUEL_WINS, 1),
		RaceBestTimes = RaceTimeService.Snapshot(player),
		Welcomed = player:GetAttribute("World2Welcomed") == true or nil, -- WorldSave.Fold keeps it in Worlds.W2
		OfflineAt = clock(),
		Version = VERSION,
	}
	-- BigMoney.LIVE only (docs/BIG_MONEY_DESIGN.md "Save"): MoneyExact / GemsExact, additive, no VERSION bump.
	for key, value in MoneyService.SaveFields(player) or {} do
		payload[key] = value
	end
	local refused, readOnly = false, false
	local known = giftReceipts[player] or {}
	local mySeq = sessions[player]
	local saveKey = PlayerData.KeyFor(userId)
	local ok, result = pcall(function()
		return dataStore:UpdateAsync(saveKey, function(current)
			local at = clock()
			refused = lockedElsewhere(current, at) or newerSession(current, saveKey, mySeq) -- D-03
			if refused then
				return nil -- this server lost the session: never overwrite the other server's save
			end
			local lock = if release then nil else { Id = PlayerData.SessionId(), At = at, Seq = mySeq }
			current = type(current) == "table" and current or {}
			if (tonumber(current.Version) or 0) > VERSION then
				readOnly = true -- a newer server wrote it: keep every field, only the lock moves
				local record = table.clone(current)
				record.Lock = lock
				return record
			end
			-- Start from the stored record so keys this version does not know are kept, then overlay ours.
			local merged = table.clone(current)
			local ours = table.clone(payload)
			carryUnknown(ours, WorldSave.View(current, WorldConfig.Id))
			local worldPayload =
				WorldSave.Fold(ours, current, WorldConfig.Id, player:GetAttribute("SendingBack") == true) -- design doc 4.47
			for key, value in GiftMailbox.Merge(table.clone(worldPayload), current, known) do
				merged[key] = value
			end
			for _, key in DROPPED_KEYS do
				merged[key] = nil
			end
			pruneGifts(merged, at)
			merged.Lock = lock
			if type(mySeq) == "number" then
				merged.SessionSeq = math.max(storedSeq(current), mySeq)
			end
			return merged
		end)
	end)
	if readOnly then
		player:SetAttribute("DataReadOnly", true)
		-- nothing of this session is written; the lock moved (released on a release save), so a trip needs no save
		return false, ok == true
	end
	if ok and not refused and type(result) == "table" then
		-- Preserve any legitimate potion changes made while UpdateAsync yielded.
		for id, count in type(result.Boosts) == "table" and result.Boosts or {} do
			local item = BoostConfig.Get(id)
			if item and item.Id == id and type(count) == "number" then
				local delta = count - (boosts.Boosts[id] or 0)
				if delta > 0 then
					BoostService.Add(player, id, delta)
				end
			end
		end
		giftReceipts[player] = result.GiftReceipts
		return true
	end
	if not ok then
		return false, false, tostring(result) -- a store error (throttle, outage): the caller may try again
	end
	return false
end

-- `present`: only if the player is still in the server once the queue reaches this save (Server/WorldTravel's lock
-- retake: a player who left meanwhile was given the leave save, and a retake now would hold the lock for nobody).
-- A release save hit by a store error is tried again (D-06), and every store error is logged.
-- A normal save for a player whose release save ran and who has left writes nothing (D-07: no lock for nobody).
local function queued(key)
	pending[key] = (pending[key] or 0) + 1
	while saving[key] do
		task.wait()
	end
	saving[key] = true
end

local function unqueue(key)
	saving[key] = nil
	pending[key] = pending[key] > 1 and pending[key] - 1 or nil
end

function PlayerData.Save(player, userId, release, frozen, present)
	userId = userId or player.UserId
	local key = PlayerData.KeyFor(userId)
	queued(key)
	if (present or not release and released[player]) and not player.Parent then
		unqueue(key)
		return false, false
	end
	local attempt = 0
	local ok, result, readOnly, storeError
	while true do
		ok, result, readOnly, storeError = pcall(save, player, userId, release, frozen)
		if not ok then
			warn("PlayerData save failed: " .. tostring(result))
			break
		end
		if not storeError then
			break
		end
		warn(("PlayerData save of %s failed (attempt %d): %s"):format(key, attempt + 1, storeError))
		if not release or attempt >= PlayerData.RELEASE_RETRIES then
			break
		end
		task.wait(PlayerData.RELEASE_RETRY_WAIT * 2 ^ attempt)
		attempt += 1
	end
	if ok and result == true then
		released[player] = release and true or nil
	end
	unqueue(key)
	if not ok then
		return false
	end
	return result, readOnly == true
end

-- Admin /newplayer: replaces the save with an empty record and stops this session's saves, so the next load is a brand
-- new save. Pending gifts and their receipts stay (paid for). No lock is left, so a rejoin need not wait. The caller
-- removes the player. Returns true if the save was reset. Yields.
function PlayerData.ResetToNew(player, userId)
	if player:GetAttribute("DataFailed") or not player:GetAttribute("DataLoaded") then
		return false
	end
	local dataStore = getStore()
	if not dataStore then
		return false
	end
	userId = userId or player.UserId
	local key = PlayerData.KeyFor(userId)
	queued(key)
	local refused = false
	local ok, result = pcall(function()
		return dataStore:UpdateAsync(PlayerData.KeyFor(userId), function(current)
			refused = lockedElsewhere(current, clock())
			if refused then
				return nil
			end
			local record = type(current) == "table" and current or {}
			-- the session number stays (D-03): a stale server's save is still refused after the reset
			local seq = storedSeq(record)
			return {
				GiftMailbox = record.GiftMailbox,
				GiftReceipts = record.GiftReceipts,
				SessionSeq = seq > 0 and seq or nil,
			}
		end)
	end)
	local reset = ok and not refused and type(result) == "table"
	if reset then
		player:SetAttribute("DataLoaded", nil) -- blocks every later save, the leave save included
	end
	unqueue(key)
	return reset
end

-- Waits until the player's stats finished loading (or failed). Returns true if loaded.
function PlayerData.WaitLoaded(player, timeout)
	local deadline = os.clock() + (timeout or 10)
	while os.clock() < deadline do
		if player:GetAttribute("DataLoaded") then
			return true
		end
		if player:GetAttribute("DataFailed") or not player.Parent then
			return false
		end
		task.wait(0.1)
	end
	return false
end

-- Runs `fn(player)` when a player leaves (or the server shuts down), just before their stats are saved. What a hook
-- changes before its first yield is in the save; the save does not wait for a hook that yields (D-01, D-11).
function PlayerData.OnLeaving(fn)
	table.insert(leaveHooks, fn)
end

-- PlayerAdded's body: the load guard (a player who joined between the connect and the GetPlayers loop loads once),
-- then the load in its own thread. userId: for fake players (tests).
function PlayerData.Joining(player, userId)
	if loading[player] then
		return
	end
	loading[player] = true
	task.spawn(PlayerData.Load, player, userId)
end

-- How many players the load guard holds (LC-03: only players still in the server).
function PlayerData.Tracked()
	local count = 0
	for _ in loading do
		count += 1
	end
	return count
end

-- One release save per player: a shutdown's BindToClose and the PlayerRemoving it causes would otherwise both write.
-- The leave hooks run here, on a leave and on a shutdown (D-11), each in its own thread: what a hook changes before
-- it yields is in the save, and a hook that yields (LeaderboardService's SetAsync) never holds the save back, so
-- the save is queued (counted in `pending`) before anything can yield (D-01). The load guard lets go of the player (LC-03).
function PlayerData.Leaving(player, userId)
	if releasing[player] then
		return
	end
	releasing[player] = true
	loading[player] = nil
	for _, hook in leaveHooks do
		task.spawn(function()
			local ok, err = pcall(hook, player) -- e.g. RunnerService stops the run
			if not ok then
				warn("PlayerData leave hook failed: " .. tostring(err))
			end
		end)
	end
	PlayerData.Save(player, userId, true)
end

function PlayerData.Start()
	Players.PlayerAdded:Connect(function(player)
		PlayerData.Joining(player)
	end)
	for _, player in Players:GetPlayers() do
		PlayerData.Joining(player)
	end
	local function release(player)
		PlayerData.Leaving(player)
	end
	Players.PlayerRemoving:Connect(release)
	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			task.spawn(release, player)
		end
		-- Every save queued or in flight (the players above, players who left just before, their retries), inside
		-- Roblox's 30 s limit.
		local deadline = os.clock() + 27
		while next(pending) and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
	-- Each player is saved once per AUTOSAVE_SECONDS, spread over the interval instead of all in one tick.
	task.spawn(function()
		while true do
			local list = Players:GetPlayers()
			if #list == 0 then
				task.wait(AUTOSAVE_SECONDS)
			end
			for _, player in list do
				task.wait(AUTOSAVE_SECONDS / #list)
				if player.Parent and not releasing[player] then
					PlayerData.Save(player)
				end
			end
		end
	end)
end

return PlayerData
