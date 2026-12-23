# Audio rehaul Phase 2: lane contract (lead, 2026-12-23)

Owner approved every sample ("approved all", 2026-12-23). Rules: design doc 4.58, 4.33, 5; `docs/AUDIO_SPEC.md`.
Base branch: `feature/alex/audio-rehaul` (local; has the rules, `assets/audio/**.ogg`, `assets/audio/ledger.json`).
Each lane branches from it, writes tests red first, runs `stylua src` + `selene src` + the lune offline suite, then a
`rules-auditor` pass, commits on its lane branch, and reports to `animerun-bd`. The lead merges A, then B, then C into
`feature/alex/audio-rehaul`, fills the uploaded ids, runs Studio, and opens the PR. Nobody merges to main or pushes main.
No uploads by lanes (the lead uploads). No Studio runs by lanes unless the lead asks (one world at a time).

## Shared interfaces (so lanes can work in parallel)

### Lane A owns `src/shared/SoundGroups.luau` (client helpers added)
- Names: `MUSIC = "Music"`, `MUSIC_DUCK = "MusicDuck"`, `AMBIENCE = "Ambience"`, `AMBIENCE_DUCK = "AmbienceDuck"`,
  `UI = "UiSfx"`, existing `WORLD`, `MUTE`.
- `SoundGroups.Get(name)`: client, FindFirstChild-or-create under SoundService (Music/MusicDuck nested as
  Music > MusicDuck; Ambience > AmbienceDuck), Volume 1 at creation. Every module uses this, never Instance.new.
- `SoundGroups.MusicBus()` -> MusicDuck group (parent for MusicA/MusicB). `SoundGroups.AmbienceBus()` -> AmbienceDuck.
- `SoundGroups.Duck(to: number, hold: number)`: tween MusicDuck (and AmbienceDuck to max(to, 0.5)) down over 0.08 s,
  hold, back to 1 over 0.6 s; overlapping ducks keep the lowest target and the latest end.
- `SoundGroups.Apply(settings)`: writes Music = Master*Music, UiSfx = WorldSfx = Master*Sfx, Ambience = Master*Ambience.
- `Shared/AudioSettings` (A): defaults, clamp/round, `Get()` (client cache), `Changed` signal, `RollSoundsRarePlus()`.

### Lane B owns `src/shared/AudioBank.luau`, `assets/sfx/AudioBank/*.model.json`, `src/client/UiFeedback.luau`
- `AudioBank.Assets[key] = { Id, Lane, Family, Source, Lufs, Peak, Seconds, Variants?, Volume, Fallback?, Reviewed }`
  generated from `assets/audio/ledger.json` by `tools/audio/write_bank.py` (B writes it; ids from
  `/home/dev/AnimeRun/audio-work/upload/uploaded.json` when present, else `Id = ""` -> silence, never an error).
  Includes every key: rolls, UI, meta, race, boss, world, ambience, music (Lane L rows for music too, see below).
  The existing biome ambience ids (`AmbForest`, `SfxWindChime`, ...) move in under their current key names (Lane D).
- `UiFeedback.Play(cue, gui?, opts?)` and new `UiFeedback.PlayAt(cue, parentPartOrAttachment, opts?)` (3D, WorldSfx).
  Row fields per AUDIO_SPEC 3. `Duck` calls `SoundGroups.Duck`. `opts.Tier` picks `<Sound>_<Tier>` (cash-out ladder).
- Cue rows for boss/world/music stings live in `src/client/UiFeedbackCues/World.luau` (Lane C writes it; B's
  UiFeedback merges every module in `UiFeedbackCues` at load). B writes `UiFeedbackCues/Core.luau` for its own.
- Renamed keys: `RollTurbo`, `RollStarterPick`, `RollAutoOn` (were Turbo, StarterPick, AutoOn).

### Lane C owns `src/client/Music.client.luau`, `src/client/UiFeedbackCues/World.luau`, biome `Audio` tables,
boss/world call sites, `src/client/BiomeEnvironment.client.luau` audio bits
- Music slots read `AudioBank.Assets["Mus..."]`; L primary ids below are `Assets["MusL_<Slot>"]` rows (B adds them to the
  bank with `Lane = "L"`, `Fallback = "<Slot>"`); fallback after 8 s not loaded.

| Slot | Licensed primary (APMOfficial) |
|---|---|
| MusW1Plaza | 95012971325885 Akiba Vibe |
| MusW2Plaza | 1842959451 Crystal City (owner 2026-12-23: replaced Infinite Void) |
| MusW1Race | 9042791658 Driving Electro Rock |
| MusW2Race | 72987766089965 Digital Revolution |
| MusW1Final | 134766455010964 Cobra Steel (Underscore) |
| MusW2Final | 101690334917465 Unleash the Fire (Underscore) |
| MusBossRaga | 1837246602 Demonic Torment |
| MusBossMage | 116315815173589 Phantom Nova (Underscore) |
| MusBossKing | 135102649170289 The Great Dynasties (Underscore) |
| MusBossPhase2 | 1843498124 Into The Abyss - No SFX |
| MusWeatherNight | 9040337653 Night Driver (a) |
| MusWeatherGoldRush | 1847692770 Edm Party Time |
| MusStingVictory | 1836473422 Victory Fanfare Sting |
| MusStingRebirth | 1839901317 Heavenly sting |
| MusStingAscension | 9039943805 Heroic Ascension Tag 1 |

## File ownership (do not edit another lane's files; ask the lead)
- A: SoundGroups, AudioSettings (shared), PlayerData (AudioSettings v22), settings server service + remote,
  RacerSettings/RacerUiController settings rows, SaveTests/SoundGroupTests/RemoteGuardTests rows, HUD settings scenarios.
- B: AudioBank, write_bank.py, assets/sfx/AudioBank, both project files, ImpactSounds.server -> bank copy, UiSounds
  removal, UiFeedback(+Cues/Core), RacerMotion press tick, call sites in RollToast/SidekickView/TeamHud/RaceProgressMap/
  NpcRacerView/EnemyShowdown/ProgressionUi/ShopUi/MarketUi/BoostDailyUi/HudChrome/CheckpointBonusPopup/DuelUi/RelayUi/
  ascension + power-up + ghost UI, sound_group_check, UiFeedbackChecks, UiScenarios/UiSpec pins.
- C: Music, UiFeedbackCues/World, BiomeThemes/*.luau Audio tables + BiomeEnvironment (shared module + client),
  BossVfx/BossKingVfx/BossMageVfx/BossEventUi/BossRewardPopup hooks, weather + portal + world travel call sites,
  EnvironmentTests, a music state test.
