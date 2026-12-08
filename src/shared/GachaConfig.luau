--!nonstrict
-- Gacha, index and stat-point rules (placeholder numbers from the design doc). Pure functions, so the
-- server and the tests share them. The server decides every roll; clients only display.

local CharacterCatalog = require(script.Parent.CharacterCatalog)

local GachaConfig = {}

GachaConfig.ROLL_INTERVAL = 3 -- seconds between free auto-rolls
GachaConfig.DISCOVERIES_PER_POINT = 3 -- every 3 unique characters in the index grant 1 stat point

-- Turbo luck: every TURBO_EVERY-th roll (Rolls = 10, 20, ...) rolls with TURBO_LUCK times the player's luck.
-- Derived from the saved roll count, so nothing extra is saved.
GachaConfig.TURBO_EVERY = 10
GachaConfig.TURBO_LUCK = 30 -- placeholder (audit 2026-11-20, was 10); UpgradeConfig.BASE_TURBO.Multi is the live value

-- The Workshop stat retired 2026-11-03 (design doc 4.19): saved Alloc.Workshop points are never read, so they are free
GachaConfig.STATS = { "Speed", "Money", "Luck", "Stamina" }
GachaConfig.PER_POINT = { -- each point adds this to its multi (additive, easier to tune)
	Speed = 0.02, -- +2 % cruise per point (placeholder, design doc 4.13; RaceConfig.SpeedMulti)
	Money = 0.1, -- race payouts
	Luck = 0.05, -- character roll odds
	Stamina = 0.05, -- +5 % stamina per point (placeholder, design doc 4.6; StaminaConfig.Multi)
}

-- Squad Bonus (design doc 4.50, docs/SQUAD_BONUS_SPEC.md): each Roblox friend in the same server adds FRIEND_LUCK to the
-- additive Luck part (like VIP's +10%), counting at most FRIEND_CAP friends. Server/SquadService keeps the count.
GachaConfig.FRIEND_LUCK = 0.1 -- placeholder
GachaConfig.FRIEND_CAP = 3 -- placeholder

GachaConfig.RARITY_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret", "Eternal" }
GachaConfig.RARITY_COLORS = {
	Common = Color3.fromRGB(180, 180, 180),
	Uncommon = Color3.fromRGB(90, 200, 90),
	Rare = Color3.fromRGB(70, 140, 255),
	Epic = Color3.fromRGB(170, 80, 230),
	Legendary = Color3.fromRGB(255, 170, 40),
	Mythic = Color3.fromRGB(255, 70, 110),
	Secret = Color3.fromRGB(20, 20, 20),
	Eternal = Color3.fromRGB(60, 235, 225), -- World 2 (design doc 4.47), proposed
}

-- Duplicates are never sold, they add a copy (the bag, design doc 4.41). The workshop Showcase that once used them is
-- gone (design doc 4.43).
GachaConfig.MAX_SAVED_COPIES = 1e9

local function count(n)
	if type(n) ~= "number" or n ~= n or n < 0 or n == math.huge then
		return 0
	end
	return math.floor(n)
end

-- One draw that is true with probability `p` (0-1), exactly, even when `p` is finer than one NextNumber's step
-- (rules audit CORE-07: Chance up to 9e18, 1 / 9e18 is about 2^-63). A chance of at least STEP is one draw, as before.
-- A finer one is drawn in stages: the first draw must land under STEP (probability STEP), then the rest of the chance
-- (p / STEP) is drawn the same way, so the product is p. STEP is coarse enough that a draw of any granularity down to
-- 2^-20 lands under it with exactly that probability; 1 / 9e18 takes at most 4 draws, the extra ones only after a hit.
GachaConfig.DRAW_STEP = 2 ^ -20
function GachaConfig.Hits(rng, p)
	if p >= 1 then
		return rng:NextNumber() < 1 -- one draw, as every check always made
	end
	local step = GachaConfig.DRAW_STEP
	while p < step and p > 0 do
		if rng:NextNumber() >= step then
			return false
		end
		p /= step
	end
	return rng:NextNumber() < p
end

-- One roll: checks characters rarest first, each hits with min(1, luck / N), the first hit wins, else the catch-all.
-- `world` (default: this place's) picks the roll pool (design doc 4.47).
function GachaConfig.Roll(rng, luck, world)
	if type(luck) ~= "number" or luck ~= luck or luck < 1 then
		luck = 1
	end
	local rollable = CharacterCatalog.Rollable(world)
	for i, spec in rollable do
		-- The last one is the catch-all (Chance = 1): it takes every roll the others miss, no draw needed.
		if i == #rollable or GachaConfig.Hits(rng, math.min(1, luck / spec.Chance)) then
			return spec.Id
		end
	end
	return nil
end

-- The exact chance of every outcome at `luck`, walking the same order as GachaConfig.Roll: { { Spec, Chance (0-1) } }.
-- A check only runs if every rarer check missed, so a chance is not simply luck / N (design doc 6).
function GachaConfig.Odds(luck, world)
	if type(luck) ~= "number" or luck ~= luck or luck < 1 then
		luck = 1
	end
	local rollable = CharacterCatalog.Rollable(world)
	local odds, left = {}, 1
	for i, spec in rollable do
		local hit = i == #rollable and 1 or math.min(1, luck / spec.Chance)
		table.insert(odds, { Spec = spec, Chance = left * hit })
		left *= 1 - hit
	end
	return odds
end

-- GachaConfig.Odds as display percentages: 3 significant digits, the most likely outcome takes the rounding so the
-- list sums to exactly 100. { { Spec, Percent } }, most likely first.
function GachaConfig.OddsPercents(luck, world)
	local rows = {}
	for _, row in GachaConfig.Odds(luck, world) do
		if row.Chance > 0 then
			table.insert(rows, { Spec = row.Spec, Percent = tonumber(string.format("%.3g", row.Chance * 100)) })
		end
	end
	table.sort(rows, function(a, b)
		return a.Percent > b.Percent
	end)
	local rest = 100
	for i = 2, #rows do
		rest -= rows[i].Percent
	end
	if rows[1] then
		rows[1].Percent = rest
	end
	return rows
end

-- True if roll number `rollNumber` (1 = the first roll ever) is a turbo roll.
function GachaConfig.IsTurbo(rollNumber)
	return count(rollNumber) > 0 and count(rollNumber) % GachaConfig.TURBO_EVERY == 0
end

-- Rolls done towards the next turbo roll, 0 .. TURBO_EVERY - 1 (the bar's fill).
function GachaConfig.TurboProgress(rolls)
	return count(rolls) % GachaConfig.TURBO_EVERY
end

-- An emphasized roll plays in the enlarged view and is announced to the server (design doc 4.40): the character is
-- undiscovered (not in `ownedIds`, the player's characters before this roll) and at least EMPHASIS_MULTI times rarer
-- than the player's EMPHASIS_RANK-th-rarest discovered one; with fewer discovered, than the starter, which counts as
-- 1. Rarer = larger Chance (the catch-all is 1). Rarity names never matter.
GachaConfig.EMPHASIS_RANK = 3
GachaConfig.EMPHASIS_MULTI = 100

function GachaConfig.IsEmphasized(id, ownedIds)
	local spec = CharacterCatalog.Get(id)
	if not spec or not spec.Rollable then
		return false
	end
	local chances = {}
	local seen = {}
	for _, owned in (type(ownedIds) == "table" and ownedIds or {}) do
		if owned == id then
			return false
		end
		local ownedSpec = CharacterCatalog.Get(owned)
		if ownedSpec and ownedSpec.Rollable and not seen[owned] then
			seen[owned] = true
			table.insert(chances, ownedSpec.Chance or 0)
		end
	end
	table.sort(chances, function(a, b)
		return a > b
	end)
	return (spec.Chance or 0) >= (chances[GachaConfig.EMPHASIS_RANK] or 1) * GachaConfig.EMPHASIS_MULTI
end

-- The Squad Bonus for `friends` friends present: FRIEND_LUCK x min(friends, FRIEND_CAP). Anything that is not a
-- usable count (not a number, NaN, below 0) gives 0; a fraction counts its whole friends.
function GachaConfig.SquadLuck(friends)
	if type(friends) ~= "number" or friends ~= friends or friends < 0 then
		return 0
	end
	return GachaConfig.FRIEND_LUCK * math.min(math.floor(friends), GachaConfig.FRIEND_CAP)
end

-- Stat points earned from the index: floor(unique / DISCOVERIES_PER_POINT).
function GachaConfig.EarnedPoints(uniqueCount)
	return math.floor(count(uniqueCount) / GachaConfig.DISCOVERIES_PER_POINT)
end

-- Multis from allocated points: { Speed, Money, Luck, Stamina }, each 1 + points * PER_POINT. `bonuses` (optional,
-- the upgrade tree's UpgradeTree.Bonuses) is ADDED on top: 1 + points * PER_POINT + bonuses[stat].
function GachaConfig.Multis(alloc, bonuses)
	alloc = type(alloc) == "table" and alloc or {}
	bonuses = type(bonuses) == "table" and bonuses or {}
	local multis = {}
	for _, stat in GachaConfig.STATS do
		local extra = bonuses[stat]
		if type(extra) ~= "number" or extra ~= extra or extra < 0 or extra == math.huge then
			extra = 0
		end
		multis[stat] = 1 + count(alloc[stat]) * GachaConfig.PER_POINT[stat] + extra
	end
	return multis
end

return GachaConfig
