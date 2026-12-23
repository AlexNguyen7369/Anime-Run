--!nonstrict
-- BRIEF: design doc 4.58, docs/AUDIO_SPEC.md 5 (slots and priority) and 1 (every licensed track has an in-house fallback;
-- a missing or failed id gives the fallback or silence, never an error). Shared/MusicState is the pure half of
-- Client/Music: Slot(state) picks the slot (boss phase 2 > boss > weather while racing > final track 10 > race >
-- plaza, per world) and Source(slot, assets, primaryFailed) picks the bank key to play (MusL_<Slot> when it has an id and
-- has not failed to load in LOAD_TIMEOUT, else the row's Fallback / <Slot>, else nil). The drawn crossfade is Studio's.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.music_state
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

local SLOTS = {
	"MusW1Plaza",
	"MusW2Plaza",
	"MusW1Race",
	"MusW2Race",
	"MusW1Final",
	"MusW2Final",
	"MusBossRaga",
	"MusBossMage",
	"MusBossKing",
	"MusBossPhase2",
	"MusWeatherNight",
	"MusWeatherGoldRush",
}

function Tests.music_state()
	local r, flag = H.report("music_state")
	local M = H.module(Shared, "MusicState")
	flag("module", M ~= nil and type(M.Slot) == "function" and type(M.Source) == "function")
	if not (M and type(M.Slot) == "function" and type(M.Source) == "function") then
		return r
	end
	flag("crossfade_1_5", M.CROSSFADE == 1.5, M.CROSSFADE, 1.5)
	flag("load_timeout_8", M.LOAD_TIMEOUT == 8, M.LOAD_TIMEOUT, 8)

	local cases = {
		-- { name, state, slot }
		{ "w1_plaza", { World = 1 }, "MusW1Plaza" },
		{ "w2_plaza", { World = 2 }, "MusW2Plaza" },
		{ "w1_race", { World = 1, Track = 3 }, "MusW1Race" },
		{ "w2_race", { World = 2, Track = 9 }, "MusW2Race" },
		{ "w1_final", { World = 1, Track = 10 }, "MusW1Final" },
		{ "w2_final", { World = 2, Track = 10 }, "MusW2Final" },
		{ "weather_night_racing", { World = 1, Track = 4, Weather = "night" }, "MusWeatherNight" },
		{ "weather_gold_racing", { World = 2, Track = 2, Weather = "gold" }, "MusWeatherGoldRush" },
		{ "weather_beats_final", { World = 1, Track = 10, Weather = "night" }, "MusWeatherNight" },
		{ "weather_rain_is_race", { World = 1, Track = 4, Weather = "rain" }, "MusW1Race" },
		{ "weather_clear_is_race", { World = 1, Track = 4, Weather = "clear" }, "MusW1Race" },
		{ "weather_in_plaza_is_plaza", { World = 1, Weather = "night" }, "MusW1Plaza" },
		{ "boss_raga", { World = 1, Boss = "boss_raga" }, "MusBossRaga" },
		{ "boss_nil_is_raga", { World = 1, Boss = true }, "MusBossRaga" },
		{ "boss_mage", { World = 2, Boss = "boss_mage" }, "MusBossMage" },
		{ "boss_king", { World = 1, Boss = "boss_king" }, "MusBossKing" },
		{ "boss_phase2", { World = 1, Boss = "boss_mage", Phase2 = true }, "MusBossPhase2" },
		{ "boss_beats_weather", { World = 1, Boss = "boss_king", Track = 10, Weather = "gold" }, "MusBossKing" },
		{ "unknown_world_is_1", { World = 7 }, "MusW1Plaza" },
	}
	for _, c in cases do
		local ok, slot = pcall(M.Slot, c[2])
		flag(("slot_%s"):format(c[1]), ok and slot == c[3], ok and tostring(slot) or "error", c[3])
	end
	local seen = {}
	for _, c in cases do
		seen[c[3]] = true
	end
	local covered = 0
	for _, slot in SLOTS do
		covered += seen[slot] and 1 or 0
	end
	flag("every_slot_reachable", covered == #SLOTS, covered, #SLOTS)

	-- Source: licensed first, the in-house fallback after a failure, silence when neither has an id
	local assets = {
		MusL_MusW1Race = { Id = "rbxassetid://9042791658", Lane = "L", Fallback = "MusW1Race" },
		MusW1Race = { Id = "rbxassetid://111", Lane = "S" },
		MusL_MusW2Race = { Id = "", Lane = "L", Fallback = "MusW2Race" },
		MusW2Race = { Id = "rbxassetid://222", Lane = "S" },
		MusW1Plaza = { Id = "rbxassetid://333", Lane = "S" },
		MusL_MusW2Plaza = { Id = "rbxassetid://444", Lane = "L", Fallback = "MusW2Plaza" },
		MusW2Plaza = { Id = "", Lane = "S" },
	}
	local function src(slot, failed)
		local ok, key = pcall(M.Source, slot, assets, failed)
		if not ok then
			return "error"
		end
		return key
	end
	flag("source_licensed_first", src("MusW1Race", false) == "MusL_MusW1Race")
	flag("source_fallback_after_fail", src("MusW1Race", true) == "MusW1Race")
	flag("source_empty_licensed_is_fallback", src("MusW2Race", false) == "MusW2Race")
	flag("source_no_licensed_row", src("MusW1Plaza", false) == "MusW1Plaza")
	flag("source_licensed_no_fallback_id", src("MusW2Plaza", false) == "MusL_MusW2Plaza")
	flag("source_both_failed_silent", src("MusW2Plaza", true) == nil)
	flag("source_unknown_slot_silent", src("MusNothing", false) == nil)
	local okNil, keyNil = pcall(M.Source, "MusW1Race", nil, false)
	flag("source_no_bank_silent", okNil and keyNil == nil)
	return r
end

return Tests
