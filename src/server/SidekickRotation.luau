--!nonstrict
-- The 30 minute summon rotation (design doc 4.36, docs/SIDEKICK_SPEC.md "Rotation"): computed from the UTC slot alone, so every
-- server agrees with no store. Server only, so a client learns the current slot's Secret and never a future one. Clients read
-- only the ReplicatedStorage attribute SidekickRotation (Public). SidekickArt is read at call time: no Model, out of the tier.
-- Each world draws only from its own set (design doc 4.47); `world` defaults to this place's.
-- Owner 2026-12-04: 1 Mythic, 1 Legendary and 1 Rare, each from the world's whole tier and never the previous slot's pick;
-- the banner's Legendary and Rare roll at their tier's total listed odds.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.SidekickConfig)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)
local Art = require(ReplicatedStorage.Shared.SidekickArt)

local Rotation = {}
Rotation.SLOT_SECONDS = 1800

local SECRET_SALT = 0x2F6B91D7 -- never replicated: the Secret's seed cannot be rebuilt from the slot
local SEED_STEP = 1000003 -- spreads neighbouring slots across the seed range
local DRAWN = { Mythic = 0x1A7, Legendary = 0x2B9, Rare = 0x3C5 } -- tier -> seed salt
local TIER_ODDS = { Legendary = true, Rare = true } -- these roll at their tier's total (owner 2026-12-04)

local function idsOf(world, rarity, needsModel)
	local ids = {}
	for _, row in Config.Lists[world] do
		if row.Rarity == rarity and (not needsModel or (Art[row.Id] and Art[row.Id].Model)) then
			table.insert(ids, row.Id)
		end
	end
	return ids
end

function Rotation.Slot(utc)
	return math.floor(utc / Rotation.SLOT_SECONDS)
end

-- One pick from `pool` for `slot`, never the previous slot's, from the slot alone (no store, no history): an even slot draws
-- freely from its own seed; an odd slot draws from the pool minus both neighbouring even slots' picks. Two rows alternate.
local function pick(pool, slot, salt)
	local n = #pool
	if n <= 1 then
		return pool[1]
	elseif n == 2 then
		return pool[(slot + salt) % 2 + 1]
	end
	local function free(s)
		return Random.new(s * SEED_STEP + salt):NextInteger(1, n)
	end
	if slot % 2 == 0 then
		return pool[free(slot)]
	end
	local before, after, options = free(slot - 1), free(slot + 1), {}
	for i = 1, n do
		if i ~= before and i ~= after then
			table.insert(options, i)
		end
	end
	return pool[options[Random.new(slot * SEED_STEP + salt):NextInteger(1, #options)]]
end

-- { Mythic, Legendary, Rare, Common = id arrays, Secret = id }. Holds the whole rotation of any slot: only Public goes to clients.
function Rotation.For(slot, world)
	world = world or WorldConfig.Id
	local rotation = { Common = idsOf(world, "Common") }
	for tier, salt in DRAWN do
		rotation[tier] = { pick(idsOf(world, tier, true), slot, salt) }
	end
	local secrets = idsOf(world, "Secret")
	rotation.Secret = secrets[Random.new(slot * SEED_STEP + SECRET_SALT):NextInteger(1, #secrets)]
	return rotation
end

local function publicIds(rotation)
	local ids = {}
	for _, tier in { "Mythic", "Legendary", "Rare", "Common" } do
		table.move(rotation[tier], 1, #rotation[tier], #ids + 1, ids)
	end
	return ids
end

-- id -> percent, in-rotation ids only: listed odds (the banner's Legendary and Rare: their tier's total over rows with a
-- Model), with what the rest leaves split evenly across Commons. Sums to 100.
function Rotation.Odds(slot, world)
	local rotation = Rotation.For(slot, world)
	local odds, rest = {}, 100
	local ids = publicIds(rotation)
	table.insert(ids, rotation.Secret)
	for _, id in ids do
		local row = Config.Get(id)
		odds[id] = row.Odds
		if TIER_ODDS[row.Rarity] then
			odds[id] = 0
			for _, other in idsOf(world or WorldConfig.Id, row.Rarity, true) do
				odds[id] += Config.Get(other).Odds
			end
		end
		rest -= odds[id]
	end
	for _, id in rotation.Common do
		odds[id] += rest / #rotation.Common
	end
	return odds
end

-- All a client may see. SecretChoices is the same every slot; SecretId is this slot's Secret, for the Details silhouette (owner 2026-11-05).
-- Odds holds this slot's ids only, so it reveals no more than Ids and SecretId.
function Rotation.Public(slot, world)
	local choices = {}
	for _, row in Config.Lists[world or WorldConfig.Id] do
		if row.Rarity == "Secret" then
			table.insert(choices, { Name = row.Name, Odds = row.Odds })
		end
	end
	local rotation = Rotation.For(slot, world)
	return {
		Ids = publicIds(rotation),
		SecretChoices = choices,
		SecretId = rotation.Secret,
		Odds = Rotation.Odds(slot, world),
		EndsAt = (slot + 1) * Rotation.SLOT_SECONDS,
	}
end

return Rotation
