--!nonstrict
-- The Ascension UI's pure rules, titles and rank glow colours (design doc 4.52; docs/ASCENSION_SPEC.md section 9). Every
-- wording, title and colour here is proposed. Display only: the server decides every Ascend (AscensionConfig.CanAscend
-- is its rule; the button only mirrors it).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AscensionConfig = require(Shared:WaitForChild("AscensionConfig"))
local RebirthConfig = require(Shared:WaitForChild("RebirthConfig"))

local Look = {}

-- One per rank, 1..MAX_RANK (ASCENSION_SPEC 9.4, proposed). Original words, no anime name (design doc 5).
Look.Titles = {
	"Ascended",
	"Risen",
	"Skyborn",
	"Starwalker",
	"Stormbound",
	"Emberheart",
	"Sunforged",
	"Bloomsoul",
	"Starstrider",
	"Transcendent",
}
-- The runner rank glow's colour per rank (display only, not a 4.13 aura) (ASCENSION_SPEC 9.4, proposed).
Look.Colours = {
	Color3.fromRGB(235, 240, 255), -- moon white
	Color3.fromRGB(90, 220, 140), -- jade
	Color3.fromRGB(80, 180, 255), -- sky
	Color3.fromRGB(160, 110, 255), -- violet
	Color3.fromRGB(60, 230, 230), -- storm cyan
	Color3.fromRGB(255, 130, 50), -- ember
	Color3.fromRGB(255, 210, 60), -- sun gold
	Color3.fromRGB(255, 120, 190), -- blossom
	Color3.fromRGB(200, 40, 70), -- crimson
	Color3.fromRGB(255, 245, 200), -- radiant
}

Look.Resets = "RESETS: Rebirth level, Money"
-- Design doc 4.52 (owner readings 2026-12-09): everything but the rebirth level and Money stays.
Look.Stays = "STAYS: Everything else, stat points and World 2 included"
-- Owner answer PR #42 Q4 (2026-12-09): the confirm card says the rebirth bonuses restart. Wording proposed; one short
-- line (48 characters at most) so it fits the phone card at 13 px.
Look.ConfirmRestart = "Rebirth Luck and speed bonus restart at level 0"

local function rank(value)
	return AscensionConfig.CleanRank(value)
end

-- The rank's title, nil at rank 0.
function Look.Title(value)
	local r = rank(value)
	return r > 0 and Look.Titles[math.min(r, #Look.Titles)] or nil
end

-- The rank glow's colour, nil at rank 0.
function Look.Colour(value)
	local r = rank(value)
	return r > 0 and Look.Colours[math.min(r, #Look.Colours)] or nil
end

-- 9.1: the ASCEND tab shows once the highest rebirth reached the top level, or after a first Ascension.
function Look.TabVisible(best, value)
	return RebirthConfig.CleanLevel(best) >= RebirthConfig.MAX_LEVEL or rank(value) >= 1
end

-- 9.2: the button's state and the status line, from the shown level and rank.
function Look.ButtonState(level, value)
	local r, lv = rank(value), RebirthConfig.CleanLevel(level)
	if r >= AscensionConfig.MAX_RANK then
		return { Active = false, Label = "MAX", Status = "Max ascension reached" }
	elseif AscensionConfig.CanAscend(lv, r) then
		return { Active = true, Label = "ASCEND", Status = "Ready to Ascend" }
	end
	return {
		Active = false,
		Label = "ASCEND",
		Status = ("Reach rebirth %d to Ascend (now %d)"):format(RebirthConfig.MAX_LEVEL, lv),
	}
end

function Look.RankText(value)
	return ("ASCENSION RANK %d / %d"):format(rank(value), AscensionConfig.MAX_RANK)
end

function Look.PointsText(points)
	local n = AscensionConfig.CleanCount(points)
	return ("%d ASCENSION POINT%s"):format(n, n == 1 and "" or "S")
end

local function whole(n)
	return n == math.floor(n) and ("%d"):format(n) or ("%.2f"):format(n)
end

-- What the next Ascension gives: the per-rank Luck factor and the Ascension factor after it (the rebirth Luck total
-- starts again from rebirth 0, design doc 4.52, so the card names only the Ascension part).
function Look.GivesLuckText(value)
	local nextRank = math.min(rank(value) + 1, AscensionConfig.MAX_RANK)
	return ("x%s Luck (Ascension x%s)"):format(
		whole(AscensionConfig.LUCK_PER_RANK),
		whole(AscensionConfig.LuckMulti(nextRank))
	)
end

function Look.GivesPointText()
	local n = AscensionConfig.POINTS_PER_ASCENSION
	return ("+%d Ascension Point%s"):format(n, n == 1 and "" or "s")
end

function Look.ConfirmTitle(value)
	return ("ASCEND TO RANK %d?"):format(math.min(rank(value) + 1, AscensionConfig.MAX_RANK))
end

-- 9.7 PERKS (design doc 4.52 perk list, owner 2026-12-16; wordings proposed). One card's texts and its button state for
-- a perk bought `count` times with `points` unspent; the button mirrors AscensionConfig.CanBuyPerk. nil for an unknown id.
function Look.PerkCard(id, count, points)
	local perk = AscensionConfig.Perk(id)
	if not perk then
		return nil
	end
	local n = AscensionConfig.CleanCount(count)
	local info = perk.Kind == "Bag"
			and ("+%d Bag spaces · %d/%d bought"):format(perk.Bag, math.min(n, perk.Max), perk.Max)
		or "Trail · equip it from the Backpack"
	local label = n >= perk.Max and (perk.Max == 1 and "OWNED" or "MAX") or "BUY"
	return {
		Name = perk.Name,
		Info = info,
		Cost = ("%d PT%s"):format(perk.Cost, perk.Cost == 1 and "" or "S"),
		Label = label,
		Active = AscensionConfig.CanBuyPerk(points, n, id) == true,
	}
end

function Look.PerkPointsText(points)
	local n = AscensionConfig.CleanCount(points)
	return ("%d POINT%s TO SPEND"):format(n, n == 1 and "" or "S")
end

-- Whether any perk can be bought now (`counts`: { [id] = times bought }); the PERKS button is vermilion then.
function Look.AnyPerkAffordable(points, counts)
	counts = type(counts) == "table" and counts or {}
	for _, perk in AscensionConfig.PERKS do
		if AscensionConfig.CanBuyPerk(points, counts[perk.Id], perk.Id) == true then
			return true
		end
	end
	return false
end

-- The Player Profile's ASCENSION row (9.5).
function Look.ProfileText(value)
	local title = Look.Title(value)
	return title and ("Rank %d · %s"):format(rank(value), title) or "None yet"
end

return Look
