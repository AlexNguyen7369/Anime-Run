# Worlds: cruise cap, places and the speed across worlds

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/server/ServerTest/TestConfig.luau:145`, `src/server/ServerTest/SpeedProbeTests.luau:2`,
`src/server/ServerTest/SpeedProbeTests.luau:25`, `src/server/ServerTest/Scenarios.luau:3082`,
`src/server/ServerTest/Scenarios.luau:12809`.

Related specs (this file does not repeat them): `docs/WORLD_REDESIGN_SPEC.md` (World 1 layout, DD 4.10),
`docs/WORLD2_SPEC.md` (World 2: place, save, travel, gate, tracks, cast; DD 4.47). Where this spec and WORLD2_SPEC
cover the same point, WORLD2_SPEC holds the detail and this spec only points to it.

The file name comes from the IVS fork (Idle Vehicle Simulator). IVS "car" = Anime Run "character"; its "cruise speed"
is a character's run speed in studs/s.

## 1. Cruise cap and the speed probe

### Rule
- DD 4.13 line 179: "Speed multi = everything that scales that fixed cruise, multiplied together, capped by
  `MAX_CRUISE` (800 studs/s)". Fixed (no marker in the DD).
- DD 4.5 line 110: "the result counts inside `MAX_CRUISE` (800), the only cruise cap: there is no damping step
  (`CruiseStatMulti` is retired) and no `MAX_CRUISE_TOTAL_MULTI` (CORE-09) (owner 2026-11-30, approved as
  recommended)."
- DD 4.13 line 196: "Kami cruises at 800 studs/s, equal to `MAX_CRUISE`."
- DD 4.13 line 178: later enemies "scale up from there, staying below `MAX_CRUISE`". With weather, DD 4.49 lines
  979-980: "after the weather multiplier an enemy's speed is capped at `MAX_CRUISE - 1` (799 studs/s, **proposed**)"
  (CORE-02). Enemy detail: `docs/NPC_RACER_SPEC.md`, `docs/NPC_RIVAL_SPEC.md`.
- The one timed exception is the Speed power-up (DD 4.44, `docs/POWERUP_SPEC.md`). It is outside this spec.

### Code today
| Item | Value | Where |
|---|---|---|
| `RaceConfig.MAX_CRUISE` | 800 studs/s | `src/shared/RaceConfig.luau:10` |
| Cruise formula | `min(base x category x multi, MAX_CRUISE) x carry` | `src/shared/RaceConfig.luau:66-67` |
| Admin spec cruise | `AdminCruise` wins, uncapped (Kami's is 800) | `src/shared/RaceConfig.luau:56-59` |

- An unknown rarity runs as Common, an unknown category as Balanced; a bad multi (<= 0, NaN, infinite, not a
  number) counts as 1 (`src/shared/RaceConfig.luau:28-30`, `:60-65`).
- Test: `cruise_cap_is_800` and `cruise_never_above_cap` (`src/server/ServerTest/Scenarios.luau:3082-3105`) check the
  value, that no multi up to 1e300 passes 800, and that the cap is reached.

### Speed probe (how 800 was measured)
The code records the owner's 2026-10-27 method (`src/server/ServerTest/SpeedProbeTests.luau:2-5`, `:10` comment on
`RaceConfig.luau:10`): the probe finds the highest speed that runs every track clean, minus 10 %, kept within
700 .. 800. The DD fixes 800; the probe is a measurement only and does not change the cap by itself.

- On demand only, not in the full suite: `TestConfig.OnDemand` (`src/server/ServerTest/TestConfig.luau:144-145`). Run
  with `ServerTestOnly = "speed_probe"` and `ServerTestRun = true` (`TestConfig.luau:141-143`).
- Steps: 600, 700, 800, 900, 1000, 1250, 1500, 2000, 3000 studs/s (`SpeedProbeTests.luau:25`; the steps above 1000
  added by the owner 2026-10-28, `:15-17`).
- Per step the whole track chain (`TrackRegistry.Chain`) is auto-raced with `RaceConfig.Cruise` stubbed to the step
  speed, then restored (`SpeedProbeTests.luau:8-10`).
- Green step: 0 flips, up-vector Y >= `PhysicsTargets.lap.MinUpYStrict` (0.9, `src/shared/PhysicsTargets.luau:11`)
  and path deviation <= `race.MaxPathDeviation` (5 studs, `PhysicsTargets.luau:14`) on every track
  (`SpeedProbeTests.luau:12-13`).
- Reported: `highest_green` and `highest_green_contiguous` (every lower step green too; the one to use for the cap)
  (`SpeedProbeTests.luau:209-210`, `:241-245`).
- Only `speed_probe_ran`, `speed_probe_cruise_restored` and `speed_probe_600_green` can fail
  (`SpeedProbeTests.luau:266-268`); 700 and up are data.
- Probe knobs, all **proposed**: `MUST_BE_GREEN` 600, `SAMPLE_AFTER_STUDS` 30, `MIN_TRACK_SAMPLES` 5, `RESYNC` 30
  studs, `STALL_SECONDS` 8, `TIMEOUT_MARGIN` 30 s (`SpeedProbeTests.luau:26-32`).

## 2. Worlds and places

- DD 4.47 line 859: "World 2 is a **separate place** in the same universe, built from the same source tree
  (`world2.project.json` adds `ReplicatedStorage.WorldId = 2`; `Shared/WorldConfig`)."
- `src/shared/WorldConfig.luau`:

| Field | Value | Line |
|---|---|---|
| `COUNT` | 2 | 9 |
| `PLACES[1]` | 102957063656302 | 13 |
| `PLACES[2]` | 79352569024576 | 14 |
| `PROGRESS_KEYS` | `BestTrack`, `Checkpoint`, `RaceBestTimes`, `Team`, `Equipped` | 19 |
| `GATE_OPEN` | false | 23 |
| `GATE_TRACK` | 10 | 26 |
| `GATE_REBIRTH` | 5 | 27 |

- `WorldConfig.Id` reads `ReplicatedStorage.WorldId` (an IntValue, clamped to 1..COUNT); no value means World 1
  (`WorldConfig.luau:43-44`). `world2.project.json:19-24` sets it to 2; `default.project.json` has none.
- A pure client waits for `game.Loaded` before reading it (`WorldConfig.luau:36-42`; docs/BUGS.md
  w2-worldid-race).
- `WorldConfig.SaveKey(id)`: nil for World 1 (top level of the save), `"W2"` for World 2 (`WorldConfig.luau:47-49`).
- `TrackRegistry` loads `Shared/Tracks/World2` in World 2 (`src/shared/TrackRegistry.luau:7-8`).
- Place ids, the gate, travel, the save layout and the World 2 tracks: `docs/WORLD2_SPEC.md` "Place", "Save",
  "Travel and gate", "Tracks".

## 3. World 1 layout (DD 4.10)

DD 4.10 line 160: "Anime town plaza hub at the centre, the track chain spiralling out from the hub's start gate through
the 10 biomes." Detail: `docs/WORLD_REDESIGN_SPEC.md` section 3 "World layout". World 2's wider layout:
`docs/WORLD2_SPEC.md` "World 2 track layout". Nothing more here.

## 4. Speed across worlds

- DD 4.47 lines 878-880: "Speed: one rarity cruise table serves both worlds (`RaceConfig.RARITY_BASE`) with a
  per-world carry factor: World 1 characters run at x0.1 in World 2 (`CARRY_CRUISE`, **proposed**); the studs/s band
  stays World 1's (48-800). World 2 adds the Eternal rarity (cruise 780, fixed ...) (W2-06, W2-07)".
- DD 4.47 line 929: "A World 1 character (Saitamo included) runs at x0.1 of its final cruise in World 2. The starter
  and the starter picks run the same in both worlds ... World 2 characters run in World 1 at full cruise."

| Item | Value | Status | Where |
|---|---|---|---|
| `RARITY_BASE` (one table) | Common 24 ... Secret 700 | DD 4.13 "proposed" | `src/shared/RaceConfig.luau:13-22` |
| `RARITY_BASE.Eternal` | 780 | fixed (DD 4.47 lines 880, 917; W2-07) | `RaceConfig.luau:21` |
| `CARRY_CRUISE` | 0.1 | **proposed** (DD 4.47 line 879) | `RaceConfig.luau:23` |

- The carry applies after the cap: `min(base x category x multi, 800) x 0.1` when the place is World 2 and the spec's
  `World` is 1 (`RaceConfig.luau:66-67`). Catalog specs default to `World = 1`
  (`src/shared/CharacterCatalog.luau:94`); the starters have no `World` and so run the same in both
  (`CharacterCatalog.luau:70-71`).
- The other Eternal numbers are fixed too (DD 4.47 line 926: "cruise 780, stamina 32 s, roll hold 5 s, sells for
  25,000 (fixed ...)"): `src/shared/StaminaConfig.luau:17`, `src/shared/RollAnimConfig.luau:25`,
  `src/shared/BagConfig.luau:31`.
- Boss events: DD 4.47 lines 911-913: "Unchanged includes damage and lap speed: inside a boss event a World 1 character
  uses its full cruise, not the x0.1 carry (W2-01)". Detail: `docs/BOSS_EVENT_SPEC.md`. Boss damage, the boss team
  order and the boss team cruise call `GachaService.CruiseFor(..., noCarry = true)`, which passes world 1 to
  `RaceConfig.Cruise` (`src/server/BossEventService.luau:421`, `:454`, `:555-556`; `src/server/GachaService.luau:842`,
  `:857`).
- Awakening stars (World 2 only) join the speed multi before the cap: `docs/WORLD2_SPEC.md` "Awakening".

## 5. Per-world progress

DD 4.47 line 864: "Shared across worlds: Money, Gems, Rebirth, stat points, Index, Copies, Sidekicks, Relics, passes.
Per world: `BestTrack`, `Checkpoint`, `RaceBestTimes` (World 2 saves them under `Worlds.W2` ...) and the team." The
per-world keys are `WorldConfig.PROGRESS_KEYS` (section 2). Load, fold and migration rules: `docs/WORLD2_SPEC.md`
"Save".

## 6. Travel and gate

DD 4.47 line 861: the gate "is **locked for everyone** for now ("COMING SOON"); admins travel with `/world2` and back
with `/world1`." Opening rule (owner 2026-11-24): World 1 Track 10 beaten and rebirth >= 5, no Money cost
(`WorldConfig.luau:23-27`, `src/server/WorldTravel.luau:89-106`). The client reads the opening rule alone
(`WorldConfig.MeetsGateRule`, `WorldConfig.luau:28-34`) to show World 1's gate closed for a player who has not
unlocked World 2, with its particles off (DD 4.48 lines 975-978, owner 2026-11-30); the server's check stays
`WorldTravel.CanEnter`. Travel, arrival check and the W2-02 rule (an undecided arrival is frozen and earns nothing):
`docs/WORLD2_SPEC.md` "Travel and gate". Admin commands: `docs/ADMIN_COMMANDS_SPEC.md`.
Where the gate stands: DD 4.43 "Hub layout H1" (owner 2026-11-30): the World Portal is on the right of the spawn facing,
at hub-local (47.49, -77.30), world (-70.51, 2.70), in both worlds (`SpawnArea.WORLD_GATE_POS`); its motion follows the gate
(DD 4.48; `docs/WORLD_REDESIGN_SPEC.md` 4.4, `docs/PORTAL_MOTION_SPEC.md`). Replaced 2026-11-30 by DD 4.43 "Sakura Dojo Hub"
item 1 (owner): the World Portal stands on the ahead-right terrace (`docs/WORLD_REDESIGN_SPEC.md` 4.5, **proposed**). Replaced
2026-12-02 by DD 4.43 "Sakura Dojo Hub" item 12 (owner, candidate A): the ahead-left terrace beside the Boss Gate, world
(43.5, 120.4), in both worlds (`docs/WORLD_REDESIGN_SPEC.md` 4.5 "Remodel draft 3", **proposed**). Replaced 2026-12-02 by DD
4.43 "Sakura Dojo Hub" item 13 (owner, "keep in view"): the Boss Gate's old spot ahead-left, world (-13.88, 111.14), facing
the spawn, whole in the join view, in both worlds (`docs/WORLD_REDESIGN_SPEC.md` 4.5 "Remodel draft 4", **proposed**).

## 7. Tests

- `cruise_cap_is_800`, `cruise_never_above_cap`: full suite (`Scenarios.luau:3082-3105`).
- `speed_probe`: on demand (`Scenarios.luau:12809-12810`, `SpeedProbeTests.luau`).
- World 2 speed, Eternal and carry: `world2_cast` (`src/server/ServerTest/World2CastTests.luau`); the boss hit without
  the carry: `boss_hit_same_in_both_worlds` (`World2CastTests.luau:719`).
- Undecided arrival (W2-02): `unknown_arrival_is_not_paid` (`src/server/ServerTest/World2SendBackTests.luau:145`).

## Open
- Fixed (commit 03ab3d21): W2-01. Boss damage and the boss team cruise call `GachaService.CruiseFor` with
  `noCarry`, so a World 1 character keeps its full cruise in a World 2 boss event
  (`src/server/BossEventService.luau:421`, `:454`, `:555-556`; `src/server/GachaService.luau:857`); test
  `boss_hit_same_in_both_worlds` (`src/server/ServerTest/World2CastTests.luau:719`).
- Fixed (commit c4bc1f5c): W2-02. `Arrive` sets `Travelling` from the join in World 2
  (`src/server/WorldTravel.luau:354-358`); `Arrived` keeps the freeze on a refusal or an unknown admin check and ends
  it once the player may stay (`WorldTravel.luau:321-333`); test `unknown_arrival_is_not_paid`
  (`src/server/ServerTest/World2SendBackTests.luau:145`).
- W2-07: DD 4.47 line 926 fixes the Eternal numbers; the code comments still say "proposed"
  (`src/shared/RaceConfig.luau:21`, `src/shared/StaminaConfig.luau:17`, `src/shared/RollAnimConfig.luau:25`,
  `src/shared/BagConfig.luau:31`). Values match; comments only. Still open.
- W2-06 (wording only, optional): DD 4.47 line 878 "one rarity cruise table serves both worlds"; the comment at
  `src/shared/NpcConfig.luau:45` still says "the per-world cruise table". Still open.
- Fixed (commit c4bc1f5c): CORE-02. The enemy is capped at `MAX_CRUISE - 1` (799, **proposed**) after the weather
  multiplier (`src/server/RaceService.luau:428-429`); tests `npc_speed_under_cap_in_every_weather_<id>`,
  `weather_night_npc_under_max_cruise`. Detail in `docs/NPC_RACER_SPEC.md`.
- Question: the probe's "minus 10 %, kept within 700 .. 800" method (`SpeedProbeTests.luau:2-5`) is recorded only in
  code comments, not in the DD. Should it be written into DD 4.13 as how `MAX_CRUISE` may change, or stay a dev note?
