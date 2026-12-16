--!nonstrict
-- The character series and their preset trios (docs/CHARACTER_GACHA_SPEC.md "Series and preset teams", design doc
-- 4.8). Ids are permanent save keys, like character ids. RunStyle: the series' run (design doc 4.56; Shared/RunStyles).
local SeriesCatalog = {}

SeriesCatalog.List = {
	{
		Id = "leaf",
		Name = "Narito Shippudon",
		Preset = { Name = "Team Seven", Members = { "leaf_hero", "leaf_avenger", "leaf_medic" } },
	},
	{
		Id = "db",
		RunStyle = "PowerSurge", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "Dragon Bawl Z",
		Preset = { Name = "Sayan Pride", Members = { "db_hero", "db_prince", "db_scholar" } },
	},
	{
		Id = "sea",
		RunStyle = "StretchStride", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "One Peace",
		Preset = { Name = "Straw Crew", Members = { "sea_captain", "sea_swords", "sea_cook" } },
	},
	{
		Id = "ds",
		RunStyle = "BreathDash", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "Demon Slicer",
		Preset = { Name = "Kamada Squad", Members = { "ds_hero", "ds_thunder", "ds_boar" } },
	},
	{
		Id = "jk",
		RunStyle = "HexSprint", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "Jujitsu Kaisan",
		Preset = { Name = "First Years", Members = { "jk_vessel", "jk_shadows", "jk_nails" } },
	},
	{
		Id = "mha",
		RunStyle = "HeroCharge", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "My Hero Akademia",
		Preset = { Name = "Class 1-A", Members = { "mha_hero", "mha_blast", "mha_icefire" } },
	},
	{
		Id = "soul",
		RunStyle = "BladeStep", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "Bleech",
		Preset = { Name = "Substitute Squad", Members = { "soul_substitute", "soul_ice", "soul_fang" } },
	},
	-- World 2 (design doc 4.47): preset names proposed
	{
		Id = "saw",
		RunStyle = "ChainRush", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "Saw Man",
		World = 2,
		Preset = { Name = "Division Four", Members = { "saw_hero", "saw_blood", "saw_fox" } },
	},
	{
		Id = "solo",
		RunStyle = "ShadowGlide", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "Solo Levelup",
		World = 2,
		Preset = { Name = "Ajin Guild", Members = { "solo_monarch", "solo_blade", "solo_vice" } },
	},
	{
		Id = "punch",
		RunStyle = "PlainJog", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "One Punch",
		World = 2,
		Preset = { Name = "S-Class", Members = { "punch_psychic", "punch_fist", "punch_cyborg" } },
	},
	{
		Id = "dan",
		RunStyle = "TurboScramble", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "Dandadun",
		World = 2,
		Preset = { Name = "Occult Club", Members = { "dan_turbo", "dan_psychic", "dan_idol" } },
	},
	{
		Id = "kaiju",
		RunStyle = "TitanStride", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "Kaijo No. 8",
		World = 2,
		Preset = { Name = "Third Division", Members = { "kaiju_hero", "kaiju_ice", "kaiju_axe" } },
	},
	{
		Id = "fr",
		RunStyle = "MageDrift", -- design doc 4.56, proposed (CHARACTER_GACHA_SPEC "Series run styles")
		Name = "Frierin",
		World = 2,
		Preset = { Name = "Frierin Party", Members = { "fr_mage", "fr_staff", "fr_axe" } },
	},
}

local byId = {}
for _, series in SeriesCatalog.List do
	byId[series.Id] = series
end

-- The series with this id, or nil.
function SeriesCatalog.Get(id)
	return byId[id]
end

-- Team bonus of a full team (design doc 4.8): "Preset", series (its 3 ids are a preset trio, any order), else
-- "Series", series (all 3 share one Series), else nil. `seriesOf(id)` returns a character's Series. Teams of 1-2: nil.
-- Both worlds (4.47, owner 2026-11-26): exactly 3 members, so a list of 4 gets none.
function SeriesCatalog.TeamBonus(ids, seriesOf)
	if type(ids) ~= "table" or #ids ~= 3 or ids[1] == ids[2] or ids[1] == ids[3] or ids[2] == ids[3] then
		return nil, nil
	end
	for _, series in SeriesCatalog.List do
		local members = series.Preset and series.Preset.Members
		if members and table.find(members, ids[1]) and table.find(members, ids[2]) and table.find(members, ids[3]) then
			return "Preset", series
		end
	end
	local first = seriesOf(ids[1])
	if first and seriesOf(ids[2]) == first and seriesOf(ids[3]) == first and byId[first] then
		return "Series", byId[first]
	end
	return nil, nil
end

return SeriesCatalog
