--!nonstrict
-- Character bag and auto sell rules (docs/BAG_AND_AUTOSELL_SPEC.md, design doc 4.36). Numbers are placeholders except
-- BASE, PASS_BONUS and the tree's 50 per tier (owner 2026-11-04).
local BagConfig = {}

BagConfig.BASE = 80
BagConfig.PASS_BONUS = 100
BagConfig.MAX_SELL_CHANCE = 1e18
BagConfig.NEW_SAVE_CHANCE = 1 -- a brand new save's auto sell N: Commons, 1 in 1 (owner 2026-11-20, design doc 4.41)

-- What a sale would pay (owner 2026-11-30, design doc 4.41 "count only what's paid"): the total, held to the room left
-- under the Money cap that the server publishes as the player attribute ROOM_ATTRIBUTE (set only while the room is under
-- 2^53, nil otherwise). Display only: the server decides the payment (MoneyService.Award).
BagConfig.ROOM_ATTRIBUTE = "MoneyRoom"

function BagConfig.Payout(total, room)
	if type(room) ~= "number" or room ~= room then
		return total
	end
	return math.min(total, math.max(0, room))
end

BagConfig.SELL_PRICE = {
	Common = 2, -- audit 2026-11-20 (was 5)
	Uncommon = 10,
	Rare = 25,
	Epic = 100,
	Legendary = 500,
	Mythic = 2500,
	Secret = 10000,
	Eternal = 25000, -- World 2 (design doc 4.47), proposed
}

-- `perkBonus`: the Ascension Bag +10 perks' spaces (design doc 4.52, docs/ASCENSION_SPEC.md 11.5).
function BagConfig.Cap(hasPass, treeBonus, perkBonus)
	return BagConfig.BASE + (hasPass and BagConfig.PASS_BONUS or 0) + (treeBonus or 0) + (perkBonus or 0)
end

-- The whole number a player typed for "1 in N", or nil when it is not one in range.
function BagConfig.CleanChance(n)
	if type(n) ~= "number" or n ~= n or n < 1 or n > BagConfig.MAX_SELL_CHANCE or math.floor(n) ~= n then
		return nil
	end
	return n
end

-- Does auto sell take this roll? A character with no Chance or no price is never sold.
function BagConfig.ShouldSell(on, chance, spec)
	return on == true
		and BagConfig.CleanChance(chance) ~= nil
		and type(spec) == "table"
		and type(spec.Chance) == "number"
		and spec.Chance <= chance
		and BagConfig.SELL_PRICE[spec.Rarity] ~= nil
end

return BagConfig
