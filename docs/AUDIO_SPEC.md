# Audio spec (design doc 4.58, 4.33, section 5)

Owner 2026-12-23: full audio rehaul. The research behind it (5 lanes: Roblox competitors, gacha and anime conventions,
Roblox audio tech, code audit, moment inventory) is summarised in section 9. Fixed (owner, DD 4.58 / 4.33 / 5): one
bank, the four top groups, every licensed track has an in-house fallback, settings saved through the server, section 8.
Everything else here, keys and group children included, is **proposed** or **placeholder**.

## 1. Sources and the bank
- One bank: `src/shared/AudioBank.luau` is the ledger; `assets/sfx/AudioBank/<Key>.model.json` holds one `Sound` per
  key (both project files map it to `ServerStorage/AudioBank`); the server copies the folder to
  `ReplicatedStorage/AudioBank` at start. It replaces `UiSounds` and `ImpactSounds` (4.33 as changed 2026-12-23).
- Ledger row:
  `Key = { Id = "rbxassetid://N", Lane = "S"|"D"|"L", Family = "ui"|"sfx"|"sting"|"music"|"ambience",
  Source = "tools/audio/<script>.py seed N" | "<creator>: <asset name>", Lufs = -17.0, Peak = -1.5, Seconds = 1.2,
  Variants = { "Key_1", ... } (optional), Fallback = "Key" (music only), Reviewed = "<date> <who>, heard" }`.
- Lanes: **S** in-house synthesized (`tools/audio/`, seeded, reproducible; source files in `assets/audio/<Area>/`);
  **D** free Creator Store sound (creator logged, no anime IP, no script); **L** Roblox-licensed music (APM, Monstercat,
  Epidemic or other Roblox-licensed catalogue; creator logged; never sold, never offered as a track picker).
- Every L track has an S fallback (`Fallback`). A missing or failed id gives silence or the fallback, never an error.
- Uploads go under the owner's account through the owner-approved upload flow and are granted to both universes
  (World 1 and World 2). A grant cannot be undone; only bank keys the owner approved are uploaded.

## 2. Mix
- SoundService top groups (fixed): `Music` (child `MusicDuck`, its children `MusicA`, `MusicB`), `UiSfx`, `WorldSfx`,
  `Ambience` (child `AmbienceDuck`, its children `AmbienceA`, `AmbienceB`). `SoundMute` zeroes top groups as today (4.33); nothing writes
  `Sound.Volume` after creation.
- Sliders write top groups on the client: `Music = Master * Music`, `UiSfx = WorldSfx = Master * Sfx`,
  `Ambience = Master * Ambience`. A write while muted is recorded and restored on unmute (`SoundMute`).
- Loudness of the files (placeholder): music -17 LUFS-I, stings -16 LUFS-I, ambience -24 LUFS-I, SFX peak -3 dBFS and
  UI peak -6 dBFS then balanced by ear; true peak at most -1.5 dBTP (four stings, RollSecret,
  RollEternal, BossDefeat and MusStingRebirth, sit at -1.2 to -1.4 dBTP: accepted, at most -1.0; lead 2026-12-23,
  proposed; BossDefeat, a 2.4 s sting, also reads -17.6 LUFS-I against -16: accepted the same way). OGG Vorbis q6, 44.1 kHz; SFX mono, music and
  ambience stereo. Bank volumes sit between 0.3 and 1 (no more x4.5 boosts), except ambience
  loops and one-shots, which keep BIOME_ENVIRONMENT_SPEC 6's ranges (placeholder).
- Ducking: a cue row's `Duck = { To = 0.25, Hold = 1.0 }` tweens `MusicDuck` and `AmbienceDuck` down for
  the sting, then back over 0.6 s. Ducks never stack lower than the lowest asked. Every duck takes both;
  ambience never goes under 0.5 (`SoundGroups.AMBIENCE_DUCK_FLOOR`; lead 2026-12-23, proposed).

## 3. Cue playback rules (`Client/UiFeedback`)
- Call sites still use `UiFeedback.Play(cue, gui, opts)`; a moment never plays a sound any other way. World sounds
  (3D, in `WorldSfx`) use `UiFeedback.PlayAt(cue, attachmentOrPart)`.
- Row fields: `Sound` (bank key), `Volume`, `Pitch`, `Variants` (round-robin, no repeat of the last), `PitchJitter`
  (default 0; repeating sounds 0.04), `VolJitter` (dB, default 0; repeating 1.5), `Voices` (max at once, default 1;
  oldest stops), `Cooldown` (default 0.05 s), `Duck`, `OptIn`.
- Signature stings (`Roll*` landings, `MetaRebirth`, `MetaAscension`, `Mus*` stings) have no jitter and no variants.
- Button press tick: `UiPress` (bank, `UiSfx`) replaces the engine `volume_slider.ogg`; it is skipped when the same press
  also plays a cue. No hover sound. Reduced motion keeps sound; SOUND off silences everything.

## 4. Moments and keys
Old cue in brackets where one exists.

### 4.1 Rolls (rarity ladder)
| Rarity | Key | Hold (roll spec; placeholder except Eternal) | Sound (placeholder) |
|---|---|---|---|
| spin | `RollTick_1..4` | per reel step | 25 ms tick, pitch +1 semitone per step [RollTick] |
| Common | `RollCommon` | 0.5 s | soft pop [RollLand1, silent] |
| Uncommon | `RollUncommon` | 0.5 s | two-note rising chime [RollLand1] |
| Rare | `RollRare` | 0.6 s | bell + 3-note arpeggio + sparkle [RollLand2] |
| Epic | `RollEpic` | 0.75 s | short riser, purple pad swell, impact, 4-note arpeggio [RollLand3] |
| Legendary | `RollLegendary` | 1.5 s | gold bell tell at once, riser, ~0.4 s silence, impact + fanfare, Duck 0.3 [RollLand4] |
| Mythic | `RollMythic` | 2.5 s | Legendary build, then promotion shatter + key change up, Duck 0.2 [RollLand5] |
| Secret | `RollSecret` | 4 s | the signature sting (the game's audio logo), Duck 0 [RollSecret] |
| Eternal | `RollEternal` | 5 s (DD 4.47, fixed) | the signature sting, darker mix (its own fixed file, not a `Variants` entry), Duck 0 [RollSecret] |
- A sting fits inside its hold at the shortest TimeScale (2 s interval: hold x0.71); any tail past that is a release
  under -30 dB.
- Tap to skip a Secret or Eternal takeover (ROLL_ANIMATION_SPEC) fades the sting over 0.2 s and releases the duck: music and
  ambience return to full over 0.2 s (proposed).
- A tick that rolls several characters plays only the rarest one's sting (as the animation does).
- `RollAnnounce`: the server-wide big-roll announcement chime for everyone else on the server.
- ROLL SOUNDS = Rare+ silences only the `RollCommon` and `RollUncommon` landings; spin ticks play for every roll.
- Sidekick summons and Relic chests reuse the ladder; Eternal gets `RollEternal` (fixes the silent fallback).
- Also: `RollTurbo` [Turbo], `RollStarterPick` [StarterPick], `RollAutoOn` [AutoOn].

### 4.2 UI and meta
`UiPress_1..3`, `UiPanelOpen` [PanelOpen], `UiPanelClose` [PanelClose, now wired], `UiTab` [TabSwitch],
`UiToggleOn` / `UiToggleOff` [Toggle], `UiEquip` [Equip], `UiDenied` [Denied], `UiToastLow/Mid/High` [Toast*],
`UiBadgeNew` [BadgeNew], `MetaUpgrade` [UpgradeBought], `MetaCoin_1..4` [MoneyBig, sell], `MetaMarketBuy`
[MarketBought], `MetaShopBuy` [ShopBought], `MetaDailyClaim` [DailyClaim], `MetaQuestClaim` [QuestClaim],
`MetaRebirth` [Rebirth], `MetaAscension` (new), `MetaStarUp` (new), `MetaBadge` (new; on `Remotes.BadgeAwarded`, which `Server/BadgeAwards` fires to the player on a real new award only, after any roll in progress; `Client/AudioMoments`, lead 2026-12-23), `MetaSquadJoin` (new).

### 4.3 Racing
`RaceVs` [EnemyVs] (solo track start), `RaceCount_3/2/1` (the duel countdown's numbers, with Pop), `RaceGo` (new; only where a countdown exists, the duel), `RaceRunWind` (loop on the local runner, pitch and
volume follow speed), `RaceStep_1..5` (local runner footsteps, quiet, volume 0.2: the one sfx row under 0.3, ambience one-shots are exempt per section 2; wind and steps are 2D in
`UiSfx`, the SFX slider covers them), `RacePowerSpeed`, `RacePowerStamina`,
`RaceStaminaLow` (once per runner when it turns red), `RaceTagIn` [TagIn], `RaceLeadGain` [EnemyPass], `RaceLeadLose`,
`RaceTrackWon` [EnemyDefeated], `RaceCashOut_1..5` (display tier from the payout the server sent as a share of current
Money: 1 / 5 / 15 / 40 %, placeholder) [MoneySmall],
`RaceCheckpointBonus` [CheckpointBonus], `RaceLose` [LoseRibbon; LoseRow stays silent], `RaceExhausted` [Exhausted],
`RaceNewBest`, `RaceHandOff` (relay), `RaceDuelTick` (retired 2026-12-23 lead: the duel countdown plays `RaceCount_3/2/1`; the key stays in the bank unused), `RaceDuelInvite` [DuelInvite], `RaceDuelWin`
[DuelWin], `RaceDuelLose` [DuelLose].

### 4.4 Boss events
Every `-- cue:` hook in `BossVfx`, `BossKingVfx`, `BossMageVfx` and `BossEventUi` gets its key: `BossRiseRumble`,
`BossRoar`, `BossSlash`, `BossImpact`, `BossCharge`, `BossWheelClick`, `BossEnraged`, `BossScream` [BossScream, gains
sound], `MageLightning_1..3`, `MageBarrage`, `GolemSlam`, `GolemSweep`, `KingGates`, `KingCharge`, `KingEnuma`,
`KingShields`, `BossTelegraph` (dodge bar), `BossNiceDodge`, `BossHit`, `BossVictory`, `BossDefeat`, `BossInvite`.
REDUCED EFFECTS does not cut boss audio (telegraph sounds help play).

### 4.5 World
Weather: `WorldWeatherStart` plus a layer loop under `Ambience` while it lasts (`WorldRainLoop`, `WorldNightLoop`,
`WorldGoldRushLoop`, `WorldAuroraLoop`). Portals (3D loops in `WorldSfx`, rolloff 10-60 studs): `WorldPortalHum`,
`WorldRaceGateHum`, `WorldBossGateCharge`, `WorldBossGateBurst`. `WorldTravel`, `WorldGateLocked`.

### 4.6 Ambience (BIOME_ENVIRONMENT_SPEC 6 rules hold)
A biome module's `Audio` names bank keys (`Loop = "AmbW1Wasteland"`); the existing World 1 ambience ids move into the
bank under their current key names (`AmbForest`, `SfxWindChime`, ...), so nothing else changes for them.
World 1 replacements: Tournament Wasteland `AmbW1Wasteland`, Burning Cursed City `AmbW1BurningCity`, Skypeia
`AmbW1Skypeia` (+ `AmbW1SkypeiaBell`), Spirit Realm Desert `AmbW1SpiritDesert` (so Space and Volcano stop sharing an
id). World 2: `AmbW2<Biome>` loop + `AmbW2<Biome>_A/_B` one-shots for all 10 biomes, `AmbW2RiftShrine` for its plaza.

## 5. Music
| Slot | State | Mood, BPM (placeholder) |
|---|---|---|
| `MusW1Plaza` / `MusW2Plaza` | in the plaza | lo-fi city-pop 90 / dusk synth 85 |
| `MusW1Race` / `MusW2Race` | racing tracks 1-9 | energetic electro / synth-rock 150 |
| `MusW1Final` / `MusW2Final` | racing track 10 | epic final-zone 155 |
| `MusBossRaga`, `MusBossMage`, `MusBossKing` | boss arena, Phase 1 | 165-175, one per boss |
| `MusBossPhase2` | boss Phase 2 | more intense, 170 |
| `MusWeatherNight`, `MusWeatherGoldRush` | weather active while racing | race-theme variants |
| `MusStingVictory`, `MusStingRebirth`, `MusStingAscension` | one-shots | 3-6 s, music ducks to 0 under them |
- `Client/Music` picks the slot from state the server already replicates (zone, world, track index, boss phase,
  weather); priority boss > weather > final > race > plaza. Crossfade 1.5 s between `MusicA` and `MusicB`.
- Each slot plays its L track; if it is not loaded after 8 s or fails, it plays the S fallback.
- Stings follow the same Hybrid rule (design doc 4.58): a sting plays its licensed track when that track has loaded
  (licensed and in-house stings are preloaded at join), else its in-house fallback, so it always lands on cue. Rebirth plays
  `MusStingRebirth` after `MetaRebirth`'s burst, Ascension
  `MusStingAscension` after `MetaAscension`, a duel win `MusStingVictory` after `RaceDuelWin`; a boss win plays
  `BossVictory` only and a track win `RaceTrackWon` only (too frequent for a music sting).
  The sting follows its moment's cue by a delay (lead 2026-12-23, placeholder): Rebirth 1.6 s, Ascension 2.5 s, duel win
  0.8 s (`Shared/MusicStings`), and it still plays if the panel closed meanwhile.
- Music is display only and never decides anything.

## 6. Settings and save
- Rows in Settings: MASTER, MUSIC, SFX, AMBIENCE sliders (0-100 %, step 5, defaults 100 / 70 / 100 / 100), SOUND toggle,
  ROLL SOUNDS (All / Rare+, default All).
- Saved as `AudioSettings = { Master, Music, Sfx, Ambience, Muted, RollSounds }` (VERSION 22, `docs/SAVE_SPEC.md`).
  Missing = defaults. The client sends `SetAudioSettings` (at most 4 per second, debounced on slider release); the
  server clamps numbers to 0-1, rounds to 0.05, accepts only `"All"`/`"Rare+"`, and saves it with the profile.
- On join the client applies the saved settings before any music starts; the music stays silent until they arrive.

## 7. Tests
- Offline: `tools/lune/audio_loudness_check` (every bank file within its family target, from the ledger's
  ebur128 readings; SFX and UI true peak at most 1.5 dB above their sample-peak target), `sound_group_check` covers the
  bank, music and 3D world sounds (group set before Parent; the RacerMotion exception is removed).
- UI: every bank key loads (TimeLength > 0); every cue resolves; variants rotate; cooldown and voices; duck tweens and
  restores; sliders write top groups; slider while muted is restored; ROLL SOUNDS Rare+ silences Common.
- Server: `AudioSettings` save, load, migrate from 21, clamp, rate limit; `SetAudioSettings` is in
  `RemoteGuardTests.HANDLERS` (loading and junk guards); music state picks the right slot.

## 8. IP (design doc section 5, fixed)
No show audio, theme melody, jingle, station melody, voice line or sound-alike voice. Melodies are original. Licensed
tracks with an anime show's name or that cover anime music are not used.
Owner 2026-12-23: a licensed title close to an anime technique or term is swapped too (MusW2Plaza "Infinite Void" →
APM "Crystal City", 1842959451). Every licensed track is heard before it ships (owner listening pass).
Owner 2026-12-24, "i listened, record the licensed tracks as heard": the 15 licensed picks are heard; no Swap or
Drop was marked, so all 15 stay.

## 9. Research summary (2026-12-23)
- Roblox competitors: rarity-escalating roll audio is the genre's audio hook (Sol's RNG, PS99 Huge hatch); music by
  state or zone (Grow a Garden, Bee Swarm), a standout final-zone track; separate music volume is expected.
- Evidence: SFX reliably raise player experience; music's added benefit is uncertain, so rolls and SFX come first.
- Gacha: tell rarity once and early, silence before top hits, promotion beat for the top tier, never rely on sound alone.
- Fatigue: variants, small pitch and volume jitter, voice limits; keep signatures fixed.
- Loudness -16 to -18 LUFS-I for mobile; Roblox does not normalise, so files are normalised before upload.
- Licensed Roblox music is free but can be taken down, so every licensed slot has an in-house fallback.
