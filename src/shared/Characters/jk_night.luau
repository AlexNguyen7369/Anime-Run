--!strict
-- Permanent catalog contract (docs/CHARACTER_GACHA_SPEC.md): Id is a save key, never rename or reuse it.
-- Event-only: never rolled; drops on NPC tracks won during the "night" weather (design doc 4.55, Server/EventDropService).
return {
	Id = "jk_night",
	Name = "Toje",
	Rarity = "Legendary",
	Chance = 4.3e7,
	SpeedMulti = 8,
	Order = 28,
	Category = "Sprinter",
	Series = "jk",
	Archetype = "brawler",
	Event = "night",
	Model = nil,
}
