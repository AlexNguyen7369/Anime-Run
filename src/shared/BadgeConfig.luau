--!nonstrict
-- Milestone badges (design doc 4.51, docs/BADGES_SPEC.md). One badge set for the universe: both worlds read these ids.
-- Names and descriptions are generic (design doc section 5: no real character or series names) and **proposed**.
-- An id of 0 means "not created yet": Server/BadgeAwards never awards it. The icons wait for the owner's approval of the
-- art; after that the owner creates each badge on the Creator Dashboard and pastes its id here (BADGES_SPEC "Owner steps").
local BadgeConfig = {}

BadgeConfig.IDS = {
	FirstVictory = 0,
	TrackTenChampion = 0,
	Reborn = 0,
	BossBreaker = 0,
	MythicPull = 0,
	RiftWalker = 0,
	SquadUp = 0,
}

-- In BADGES_SPEC's order: { Key, Name, Description }
BadgeConfig.List = {
	{ Key = "FirstVictory", Name = "First Victory", Description = "Win your first race against a rival." },
	{ Key = "TrackTenChampion", Name = "Track Ten Champion", Description = "Beat Track 10 in the first world." },
	{ Key = "Reborn", Name = "Reborn", Description = "Rebirth for the first time." },
	{ Key = "BossBreaker", Name = "Boss Breaker", Description = "Help defeat a boss in a boss event." },
	{ Key = "MythicPull", Name = "Mythic Pull", Description = "Roll a Mythic character." },
	{ Key = "RiftWalker", Name = "Rift Walker", Description = "Arrive in the second world." },
	{ Key = "SquadUp", Name = "Squad Up", Description = "Play with a friend in the same server." },
}

-- World 1's track a Track Ten Champion beats (design doc 4.51)
BadgeConfig.TRACK_TEN = 10

-- The badge id of `key`, or 0 when it is not created yet or not a badge key.
function BadgeConfig.Id(key)
	local id = BadgeConfig.IDS[key]
	return type(id) == "number" and id > 0 and math.floor(id) or 0
end

return BadgeConfig
