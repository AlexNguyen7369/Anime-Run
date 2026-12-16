--!nonstrict
-- Copies stars (design doc 4.53, docs/STARS_SPEC.md): a character's star level 0-5 from its saved Copies count (counted,
-- never spent). Each star: +5% of that character's base Stamina. Stamina only. Pure.
local StarConfig = {}

StarConfig.THRESHOLDS = { 5, 15, 40, 100, 250 } -- Copies for stars 1..5 (proposed, design doc 4.53)
StarConfig.STAMINA_PER_STAR = 0.05 -- proposed (design doc 4.53): +25% at 5 stars
StarConfig.MAX_STARS = #StarConfig.THRESHOLDS
StarConfig.GLYPH = "★"

-- The star level of `copies` (0 for anything not a number >= the first threshold).
function StarConfig.StarLevel(copies)
	if type(copies) ~= "number" or copies ~= copies or copies < 0 then
		return 0
	end
	copies = math.floor(copies)
	local stars = 0
	for i, need in StarConfig.THRESHOLDS do
		if copies >= need then
			stars = i
		end
	end
	return stars
end

local function clean(stars)
	return type(stars) == "number" and stars == stars and math.clamp(math.floor(stars), 0, StarConfig.MAX_STARS) or 0
end
StarConfig.Clean = clean

-- The base Stamina multi at `stars` (exactly 1 at 0 stars).
function StarConfig.StaminaMulti(stars)
	return 1 + StarConfig.STAMINA_PER_STAR * clean(stars)
end

-- Copies still needed for the next star at `copies`, and that star; nil at MAX_STARS.
function StarConfig.NextNeed(copies)
	local stars = StarConfig.StarLevel(copies)
	local need = StarConfig.THRESHOLDS[stars + 1]
	if not need then
		return nil
	end
	local have = type(copies) == "number" and copies == copies and math.max(0, math.floor(copies)) or 0
	return need - have, stars + 1
end

-- "★★★" for `stars` (empty at 0).
function StarConfig.Glyphs(stars)
	return string.rep(StarConfig.GLYPH, clean(stars))
end

-- The Details line (docs/STARS_SPEC.md 3, proposed): "Stars: 2 (+10% Stamina) · 25 more Copies to 3★" or "... · max".
function StarConfig.DetailsText(copies)
	local stars = StarConfig.StarLevel(copies)
	local head =
		string.format("Stars: %d (+%d%% Stamina)", stars, math.round(StarConfig.STAMINA_PER_STAR * 100 * stars))
	local more, nextStar = StarConfig.NextNeed(copies)
	if not more then
		return head .. " · max"
	end
	return string.format(
		"%s · %d more Cop%s to %d%s",
		head,
		more,
		more == 1 and "y" or "ies",
		nextStar,
		StarConfig.GLYPH
	)
end

return StarConfig
