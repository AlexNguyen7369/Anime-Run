--!strict
-- Permanent catalog contract (docs/CHARACTER_GACHA_SPEC.md): Id is a save key, never rename or reuse it.
-- Event-only: never rolled; drops on NPC tracks won during the "rain" weather (design doc 4.55, Server/EventDropService).
return {
	Id = "ds_water",
	Name = "Giyo",
	Rarity = "Epic",
	Chance = 160000,
	SpeedMulti = 6,
	Order = 18,
	Category = "Marathoner",
	Series = "ds",
	Archetype = "swordsman",
	Event = "rain",
	Model = nil,
}
