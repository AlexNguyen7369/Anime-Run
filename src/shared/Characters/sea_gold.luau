--!strict
-- Permanent catalog contract (docs/CHARACTER_GACHA_SPEC.md): Id is a save key, never rename or reuse it.
-- Event-only: never rolled; drops on NPC tracks won during the "gold" weather (design doc 4.55, Server/EventDropService).
return {
	Id = "sea_gold",
	Name = "Rojer",
	Rarity = "Legendary",
	Chance = 6.2e8,
	SpeedMulti = 10,
	Order = 35,
	Category = "Balanced",
	Series = "sea",
	Archetype = "swordsman",
	Event = "gold",
	Model = nil,
}
