--!nonstrict
-- Lane C's cue rows (docs/AUDIO_SPEC.md 3, 4.4, 4.5, 5): boss events, world sounds and the music stings. Client/UiFeedback
-- (Lane B) merges every module in UiFeedbackCues at load. Row fields per AUDIO_SPEC 3: Sound (bank key), Volume, Pitch,
-- Variants, PitchJitter, VolJitter (dB), Voices, Cooldown (s), Duck = { To, Hold }, OptIn, Motion. Every value is a
-- placeholder to balance by ear; volumes sit in 0.3-1 (AUDIO_SPEC 2). Stings (BossEnraged, BossVictory, BossDefeat,
-- WorldWeatherStart, Mus*) are signatures: no jitter, no variants. Display only.
local REPEAT = { PitchJitter = 0.04, VolJitter = 1.5 } -- AUDIO_SPEC 3: repeating sounds

local function rep(row)
	for k, v in REPEAT do
		if row[k] == nil then
			row[k] = v
		end
	end
	return row
end

return {
	-- Boss events (4.4). REDUCED EFFECTS never cuts these: telegraph sounds help play.
	BossRiseRumble = { Sound = "BossRiseRumble", Volume = 0.8, Voices = 1, Cooldown = 1 },
	BossRoar = { Sound = "BossRoar", Volume = 0.9, Voices = 1, Cooldown = 0.5 },
	BossSlash = rep({ Sound = "BossSlash", Volume = 0.8, Voices = 2 }),
	BossImpact = rep({ Sound = "BossImpact", Volume = 0.9, Voices = 2 }),
	BossCharge = { Sound = "BossCharge", Volume = 0.75, Voices = 1, Cooldown = 0.5 },
	BossWheelClick = rep({ Sound = "BossWheelClick", Volume = 0.5, Voices = 2 }),
	BossEnraged = { Sound = "BossEnraged", Volume = 0.9, Voices = 1, Cooldown = 1, Duck = { To = 0.4, Hold = 1.5 } },
	BossScream = {
		Sound = "BossScream",
		Volume = 0.9,
		Voices = 1,
		Cooldown = 2,
		Duck = { To = 0.3, Hold = 5 },
		Motion = { "Shake" },
	},
	MageLightning = rep({
		Sound = "MageLightning_1",
		Variants = { "MageLightning_1", "MageLightning_2", "MageLightning_3" },
		Volume = 0.8,
		Voices = 3,
	}),
	MageBarrage = rep({ Sound = "MageBarrage", Volume = 0.8, Voices = 1 }),
	GolemSlam = rep({ Sound = "GolemSlam", Volume = 0.9, Voices = 2 }),
	GolemSweep = rep({ Sound = "GolemSweep", Volume = 0.8, Voices = 1 }),
	KingGates = { Sound = "KingGates", Volume = 0.85, Voices = 1, Cooldown = 0.5 },
	KingCharge = { Sound = "KingCharge", Volume = 0.8, Voices = 1, Cooldown = 0.5 },
	KingEnuma = { Sound = "KingEnuma", Volume = 0.9, Voices = 1, Cooldown = 0.5 },
	KingShields = rep({ Sound = "KingShields", Volume = 0.75, Voices = 1 }),
	BossTelegraph = rep({ Sound = "BossTelegraph", Volume = 0.6, Voices = 2, Cooldown = 0.08 }),
	BossNiceDodge = { Sound = "BossNiceDodge", Volume = 0.7, Voices = 1, Motion = { "Pop" } },
	BossHit = rep({ Sound = "BossHit", Volume = 0.7, Voices = 2, Motion = { "Shake" } }),
	BossVictory = { Sound = "BossVictory", Volume = 0.9, Voices = 1, Cooldown = 2, Duck = { To = 0, Hold = 3 } },
	BossDefeat = { Sound = "BossDefeat", Volume = 0.8, Voices = 1, Cooldown = 2, Duck = { To = 0.2, Hold = 2.4 } },
	BossInvite = { Sound = "BossInvite", Volume = 0.7, Voices = 1, Cooldown = 1, Motion = { "Pop" } },

	-- World (4.5): weather start sting, boss gate, travel, locked gate. The weather layers and portal hums are loops,
	-- not cues (Client/BiomeEnvironment, Client/WorldAudio.Loop3D).
	WorldWeatherStart = { Sound = "WorldWeatherStart", Volume = 0.7, Voices = 1, Cooldown = 2 },
	WorldBossGateCharge = { Sound = "WorldBossGateCharge", Volume = 0.8, Voices = 1, Cooldown = 1 },
	WorldBossGateBurst = { Sound = "WorldBossGateBurst", Volume = 0.9, Voices = 1, Cooldown = 1 },
	WorldTravel = { Sound = "WorldTravel", Volume = 0.8, Voices = 1, Cooldown = 1 },
	WorldGateLocked = rep({
		Sound = "WorldGateLocked",
		Volume = 0.6,
		Voices = 1,
		Cooldown = 0.25,
		Motion = { "Shake" },
	}),

	-- Music stings (5): the music ducks to 0 under them
	MusStingVictory = {
		Sound = "MusStingVictory",
		Volume = 0.9,
		Voices = 1,
		Cooldown = 1,
		Duck = { To = 0, Hold = 4.7 },
	},
	MusStingRebirth = {
		Sound = "MusStingRebirth",
		Volume = 0.9,
		Voices = 1,
		Cooldown = 1,
		Duck = { To = 0, Hold = 5.8 },
	},
	MusStingAscension = {
		Sound = "MusStingAscension",
		Volume = 0.9,
		Voices = 1,
		Cooldown = 1,
		Duck = { To = 0, Hold = 6 },
	},
}
