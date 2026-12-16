--!nonstrict
-- Ascension (design doc 4.52, owner 2026-12-09; docs/ASCENSION_SPEC.md): the endgame prestige after rebirth 20. Server
-- and client read the same numbers here; the server decides every Ascend (Server/AscensionService).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RebirthConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RebirthConfig"))

local AscensionConfig = {}

AscensionConfig.MAX_RANK = 10 -- proposed (design doc 4.52)
AscensionConfig.LUCK_PER_RANK = 2 -- proposed: x2 character-roll Luck per rank, multiplicative with the rebirth total
AscensionConfig.POINTS_PER_ASCENSION = 1 -- design doc 4.52: "Each Ascension gives 1 Ascension point"
AscensionConfig.REMOTE = "Ascend" -- ReplicatedStorage.Remotes.Ascend (RemoteFunction)
AscensionConfig.REMOTE_COOLDOWN = 0.5 -- proposed: seconds between two Ascend requests (as Rebirth's)

-- A whole number in 0..MAX_RANK; anything else is 0.
function AscensionConfig.CleanRank(rank)
	if type(rank) ~= "number" or rank ~= rank or rank == math.huge or rank == -math.huge then
		return 0
	end
	return math.clamp(math.floor(rank), 0, AscensionConfig.MAX_RANK)
end

-- A whole count >= 0 (Ascension points); anything else is 0.
function AscensionConfig.CleanCount(n)
	if type(n) ~= "number" or n ~= n or n == math.huge then
		return 0
	end
	return math.max(0, math.floor(n))
end

-- The character-roll Luck factor of a rank: LUCK_PER_RANK ^ rank (1 at rank 0). Never summons, Money, Gems or cruise.
function AscensionConfig.LuckMulti(rank)
	return AscensionConfig.LUCK_PER_RANK ^ AscensionConfig.CleanRank(rank)
end

-- The server's rule on the shown numbers: rebirth level at RebirthConfig.MAX_LEVEL and a rank below MAX_RANK.
function AscensionConfig.CanAscend(level, rank)
	return RebirthConfig.CleanLevel(level) >= RebirthConfig.MAX_LEVEL
		and AscensionConfig.CleanRank(rank) < AscensionConfig.MAX_RANK
end

-- Perks (design doc 4.52 perk list, owner 2026-12-16; docs/ASCENSION_SPEC.md section 11). Costs, the Bag size and the
-- buy caps are the design doc's (proposed there); names, ids and colours are proposed. Perks never add speed: a trail
-- here is a Market-style trail with SpeedMulti 1 (MarketConfig registers it), never sold for Money.
AscensionConfig.PERKS = {
	{
		Id = "bag_plus_10",
		Name = "Bag +10",
		Kind = "Bag",
		Cost = 1,
		Max = 5,
		Bag = 10,
		Description = "+10 character Bag spaces.",
	},
	{
		Id = "ascension_violet_trail",
		Name = "Violet Ascension Trail",
		Kind = "Trail",
		Cost = 1,
		Max = 1,
		Color = Color3.fromRGB(160, 110, 255),
		Accent = Color3.fromRGB(235, 220, 255),
		Description = "A violet ribbon earned by Ascending. Looks only, no speed.",
	},
	{
		Id = "ascension_gold_trail",
		Name = "Gold Ascension Trail",
		Kind = "Trail",
		Cost = 2,
		Max = 1,
		Color = Color3.fromRGB(255, 205, 60),
		Accent = Color3.fromRGB(255, 248, 200),
		Description = "A gold ribbon earned by Ascending. Looks only, no speed.",
	},
	{
		Id = "ascension_prism_trail",
		Name = "Prism Ascension Trail",
		Kind = "Trail",
		Cost = 3,
		Max = 1,
		Color = Color3.fromRGB(255, 255, 255),
		Accent = Color3.fromRGB(190, 160, 255),
		Description = "A ribbon in every hue earned by Ascending. Looks only, no speed.",
	},
}
AscensionConfig.PERK_REMOTE = "AscensionPerkBuy" -- ReplicatedStorage.Remotes.AscensionPerkBuy (RemoteFunction)
AscensionConfig.PERK_COOLDOWN = 0.5 -- proposed: seconds between two perk buys (as REMOTE_COOLDOWN)

local perkById = {}
for _, perk in AscensionConfig.PERKS do
	perkById[perk.Id] = perk
end

-- The PERKS row of `id`, nil for anything else.
function AscensionConfig.Perk(id)
	return type(id) == "string" and perkById[id] or nil
end

-- A saved AscensionPerks value, cleaned: { Spent, Owned = { [id] = count } }. Unknown ids go, counts are whole and in
-- 0..Max, and Spent never reads below what the owned perks cost (points never refund).
function AscensionConfig.CleanPerks(saved)
	saved = type(saved) == "table" and saved or {}
	local owned, cost = {}, 0
	local list = type(saved.Owned) == "table" and saved.Owned or {}
	for _, perk in AscensionConfig.PERKS do
		local n = math.min(AscensionConfig.CleanCount(list[perk.Id]), perk.Max)
		if n > 0 then
			owned[perk.Id] = n
			cost += n * perk.Cost
		end
	end
	return { Spent = math.max(AscensionConfig.CleanCount(saved.Spent), cost), Owned = owned }
end

-- Extra character Bag spaces from the owned Bag perks (0..50).
function AscensionConfig.BagBonus(owned)
	owned = type(owned) == "table" and owned or {}
	local bonus = 0
	for _, perk in AscensionConfig.PERKS do
		if perk.Kind == "Bag" then
			bonus += math.min(AscensionConfig.CleanCount(owned[perk.Id]), perk.Max) * perk.Bag
		end
	end
	return bonus
end

-- The buy rule on the shown numbers (after the server's session checks): true, or false and the reason.
function AscensionConfig.CanBuyPerk(points, count, id)
	local perk = AscensionConfig.Perk(id)
	local R = AscensionConfig.Reasons
	if not perk then
		return false, R.UnknownPerk
	end
	if AscensionConfig.CleanCount(count) >= perk.Max then
		return false, perk.Max == 1 and R.PerkOwned or R.PerkMax
	end
	if AscensionConfig.CleanCount(points) < perk.Cost then
		return false, R.NoPoints
	end
	return true
end

-- The refusal strings the remote replies with (docs/ASCENSION_SPEC.md "Remote"); the UI shows them as they are.
AscensionConfig.Reasons = {
	Wait = "Please wait",
	NotLoaded = "Data not loaded",
	Travelling = "Travelling",
	AutoRacing = "Stop Auto before ascending",
	NotReady = "Stats not ready",
	NotMax = "Reach rebirth " .. RebirthConfig.MAX_LEVEL,
	MaxRank = "Max ascension",
	-- perks (section 11.3)
	UnknownPerk = "Unknown perk",
	PerkOwned = "Already owned",
	PerkMax = "Max bought",
	NoPoints = "Not enough points",
}

return AscensionConfig
