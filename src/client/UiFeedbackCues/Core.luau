--!nonstrict
-- Cue rows for UI, rolls, meta and racing (docs/AUDIO_SPEC.md sections 3 and 4.1-4.3; design doc 4.33 / 4.58). Pure data:
-- Client/UiFeedback merges every module in this folder (Core first; Lane C's World.luau holds boss, world and music
-- stings). Every value is a placeholder unless the spec says fixed. Cue names are the call sites' moment names; old cue
-- names are kept where a moment already had one (AUDIO_SPEC 4: the old cue in brackets).
--   Sound       bank key (Shared/AudioBank); no Sound: motion only
--   Variants    bank keys, round-robin with no repeat of the last (AUDIO_SPEC 3)
--   Tiers       opts.Tier picks <Sound>_<tier>, 1..Tiers (RaceCashOut, RaceCount)
--   OffSound    played instead with opts.Off (a toggle turned off)
--   Volume      overrides the bank's Volume; Pitch: PlaybackSpeed (opts.Pitch wins)
--   PitchJitter fraction (repeating sounds 0.04); VolJitter dB (repeating 1.5); signature stings never jitter
--   Voices      at most this many at once, the oldest stops (default 1); Cooldown s between plays (default 0.05)
--   Duck        { To, Hold }: Shared/SoundGroups.Duck under the sting; Looped: the Sound loops until stopped
--   Group       a SoundGroup made under UiSfx for this cue (UiFeedback.SetGroupVolume writes it; never a top group)
--   OptIn       plays only with opts.Sound = true; RarePlusMutes: silent under ROLL SOUNDS = Rare+
--   Motion      UiMotion presets run in order (no Motion: the call site keeps its own)
local REPEAT = { PitchJitter = 0.04, VolJitter = 1.5 }

local function repeating(row)
	for k, v in REPEAT do
		if row[k] == nil then
			row[k] = v
		end
	end
	return row
end

local Cues = {
	-- UI (4.2)
	UiPress = repeating({ Variants = { "UiPress_1", "UiPress_2", "UiPress_3" }, Voices = 2 }),
	PanelOpen = { Sound = "UiPanelOpen" },
	PanelClose = { Sound = "UiPanelClose" },
	TabSwitch = { Sound = "UiTab" },
	Toggle = { Sound = "UiToggleOn", OffSound = "UiToggleOff" },
	Equip = { Sound = "UiEquip", Motion = { "Pop" } },
	Denied = { Sound = "UiDenied", Motion = { "Shake" } },
	ToastLow = { Sound = "UiToastLow" },
	ToastMid = { Sound = "UiToastMid" },
	ToastHigh = { Sound = "UiToastHigh", Motion = { "Slam" } },
	BadgeNew = { Sound = "UiBadgeNew", OptIn = true },
	-- Meta and economy (4.2)
	ShopBought = { Sound = "MetaShopBuy", Motion = { "Pop" } },
	MarketBought = { Sound = "MetaMarketBuy", Motion = { "Impact", "Fly" } },
	UpgradeBought = { Sound = "MetaUpgrade", Motion = { "Impact" } },
	DailyClaim = { Sound = "MetaDailyClaim", Motion = { "Slam", "Burst" } },
	QuestClaim = { Sound = "MetaQuestClaim", Motion = { "Pop", "Shine", "Burst" } },
	Rebirth = { Sound = "MetaRebirth", Duck = { To = 0.2, Hold = 2 }, Motion = { "Slam", "Burst", "Shake" } },
	RebirthBar = { Motion = { "Fill" } }, -- the requirement bar following Money; not a moment, so silent
	MoneySmall = {}, -- a plain Money gain stays silent; a cash-out plays RaceCashOut
	MoneyBig = repeating({
		Variants = { "MetaCoin_1", "MetaCoin_2", "MetaCoin_3", "MetaCoin_4" },
		PitchJitter = 0.03,
		Voices = 3,
		Motion = { "Fly" },
	}),
	MetaAscension = { Sound = "MetaAscension", Duck = { To = 0, Hold = 3 } },
	MetaStarUp = { Sound = "MetaStarUp" },
	MetaBadge = { Sound = "MetaBadge" },
	MetaSquadJoin = { Sound = "MetaSquadJoin" },
	-- Rolls (4.1). No Burst in any roll row (ROLL_ANIMATION_SPEC bans speed streaks).
	RollTick = {
		Variants = { "RollTick_1", "RollTick_2", "RollTick_3", "RollTick_4" },
		VolJitter = 1,
		Voices = 3,
		Cooldown = 0.02,
	},
	RollCommon = { Sound = "RollCommon", RarePlusMutes = true },
	RollUncommon = { Sound = "RollUncommon", RarePlusMutes = true },
	RollRare = { Sound = "RollRare" },
	RollEpic = { Sound = "RollEpic", Motion = { "Pop" } },
	RollLegendary = { Sound = "RollLegendary", Duck = { To = 0.3, Hold = 1.5 }, Motion = { "Impact" } },
	RollMythic = { Sound = "RollMythic", Duck = { To = 0.2, Hold = 2.5 }, Motion = { "Shine" } },
	RollSecret = { Sound = "RollSecret", Duck = { To = 0, Hold = 4 }, Motion = { "Slam", "Shake" } },
	RollEternal = { Sound = "RollEternal", Duck = { To = 0, Hold = 5 }, Motion = { "Slam", "Shake" } },
	RollAnnounce = { Sound = "RollAnnounce", Cooldown = 2 },
	Turbo = { Sound = "RollTurbo", Motion = { "Pop", "Fill", "Shine" } },
	StarterPick = { Sound = "RollStarterPick", Motion = { "Slam" } },
	AutoOn = { Sound = "RollAutoOn", Motion = { "Burst" } }, -- the auto-roll tutorial's last step (design doc 4.21)
	-- Racing (4.3)
	EnemyVs = { Sound = "RaceVs", Motion = { "Slam" } },
	RaceCount = { Sound = "RaceCount", Tiers = 3 },
	RaceGo = { Sound = "RaceGo" },
	RaceRunWind = { Sound = "RaceRunWind", Looped = true, Group = "RaceRun" },
	RaceStep = repeating({
		Variants = { "RaceStep_1", "RaceStep_2", "RaceStep_3", "RaceStep_4", "RaceStep_5" },
		Voices = 2,
		Cooldown = 0.08,
	}),
	RacePowerSpeed = { Sound = "RacePowerSpeed" },
	RacePowerStamina = { Sound = "RacePowerStamina" },
	RaceStaminaLow = { Sound = "RaceStaminaLow" },
	TagIn = { Sound = "RaceTagIn", Motion = { "Pop" } },
	EnemyPass = { Sound = "RaceLeadGain", OptIn = true, Motion = { "Pop" } }, -- taking the lead (lead 2026-12-23)
	RaceLeadLose = { Sound = "RaceLeadLose" },
	EnemyDefeated = { Sound = "RaceTrackWon", Duck = { To = 0.4, Hold = 1.5 }, Motion = { "Slam", "Burst" } },
	RaceCashOut = { Sound = "RaceCashOut", Tiers = 5 },
	CheckpointBonus = { Sound = "RaceCheckpointBonus", Motion = { "Pop", "Fly" } },
	LoseRibbon = { Sound = "RaceLose", Motion = { "Impact" } },
	LoseRow = {}, -- silent (lead 2026-12-23)
	Exhausted = { Sound = "RaceExhausted", Motion = { "Shake" } },
	RaceNewBest = { Sound = "RaceNewBest" },
	RaceHandOff = { Sound = "RaceHandOff" },
	DuelTick = { Sound = "RaceDuelTick", Motion = { "Pop" } },
	DuelInvite = { Sound = "RaceDuelInvite", Motion = { "Pop" } },
	DuelWin = { Sound = "RaceDuelWin", Motion = { "Slam", "Burst" } },
	DuelLose = { Sound = "RaceDuelLose", Motion = { "Shake" } },
	-- Boss Phase 2 (Client/BossVfx "cue:"); World.luau (Lane C) may replace this row
	BossScream = { Sound = "BossScream", Motion = { "Shake" } },
}

return Cues
