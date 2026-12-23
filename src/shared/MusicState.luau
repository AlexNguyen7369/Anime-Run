--!nonstrict
-- The pure half of Client/Music (design doc 4.58, docs/AUDIO_SPEC.md 5 and 1). Display only: music never decides anything.
-- Slot(state) -> the music slot for the state the server already replicates. Priority (AUDIO_SPEC 5): boss (Phase 2 >
--   the boss's own theme) > weather while racing > final track 10 > race > plaza; per world (1 or 2).
--   state = { World = 1|2, Boss = BossCatalog id | true (in the event; true or an unknown id = Big Raga),
--   Phase2 = bool, Track = racing track number or nil (the plaza), Weather = WeatherConfig.Events key or nil }.
-- Source(slot, assets, primaryFailed) -> the bank key to play: the licensed MusL_<Slot> while it has an id and has not
--   failed to load within LOAD_TIMEOUT, else its Fallback (default <Slot>) when that has an id, else nil (silence).
local MusicState = {}

MusicState.CROSSFADE = 1.5 -- s between MusicA and MusicB (AUDIO_SPEC 5)
MusicState.LOAD_TIMEOUT = 8 -- s a licensed track may take to load before the fallback plays (AUDIO_SPEC 5)
MusicState.FINAL_TRACK = 10 -- the final zone (biome 10) in both worlds
MusicState.LICENSED_PREFIX = "MusL_" -- Lane L bank rows (tools/audio/PHASE2_CONTRACT.md)

local BOSS = {
	boss_raga = "MusBossRaga",
	boss_mage = "MusBossMage",
	boss_golem = "MusBossMage", -- the Mage's golem, if it is ever the event's id
	boss_king = "MusBossKing",
}
local WEATHER = { night = "MusWeatherNight", gold = "MusWeatherGoldRush" } -- rain, aurora, clear: the race theme

function MusicState.Slot(state)
	state = state or {}
	local w = state.World == 2 and "W2" or "W1"
	if state.Boss then
		if state.Phase2 then
			return "MusBossPhase2"
		end
		return BOSS[state.Boss] or "MusBossRaga"
	end
	local track = tonumber(state.Track)
	if track then
		local weather = WEATHER[state.Weather or ""]
		if weather then
			return weather
		end
		if track == MusicState.FINAL_TRACK then
			return "Mus" .. w .. "Final"
		end
		return "Mus" .. w .. "Race"
	end
	return "Mus" .. w .. "Plaza"
end

local function usable(row)
	return type(row) == "table"
		and type(row.Id) == "string"
		and row.Id ~= ""
		and string.match(row.Id, "^rbxassetid://0*$") == nil
end

function MusicState.Source(slot, assets, primaryFailed)
	if type(slot) ~= "string" or type(assets) ~= "table" then
		return nil
	end
	local licensedKey = MusicState.LICENSED_PREFIX .. slot
	local licensed = assets[licensedKey]
	if not primaryFailed and usable(licensed) then
		return licensedKey
	end
	local fallback = type(licensed) == "table" and type(licensed.Fallback) == "string" and licensed.Fallback or slot
	if usable(assets[fallback]) then
		return fallback
	end
	return nil
end

return MusicState
