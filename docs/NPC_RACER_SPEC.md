# NPC Racer

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/client/NpcRacerView.client.luau`, `src/client/UiTest/UiSpec.luau`, `src/client/UiTest/UiScenarios.luau`,
`src/server/ServerTest/Scenarios.luau`.

Scope: how the per-track enemy races the player (server decision, client drawing, loser screen). The cast, the
indicator and the edge pointer are owned by `docs/NPC_RIVAL_SPEC.md`; this spec only cross-references them. The name
"NPC racer" is carried over from IVS (car -> character): the NPC is a running character, not a car.

## 1. Rules from the design doc

- DD 3:39: "One NPC rival per track, client-side only, left lane; player wins if they reach the finish before the
  NPC's known time" (`NpcRacer`, `NpcConfig`).
- DD 2:29: "**Loss** (NPC reaches a track's finish first): loser screen; back to the start track. Money already paid at
  earlier checkpoints stays (owner 2026-11-10: there is no bank to empty)."
- DD 4.4:100-101: "The NPC's track time is fixed when the track starts; if the player's team reaches the finish later,
  the player loses. A swap to a slower character mid-track can turn a win into a loss: team order is part of the
  strategy." DD 4.4:102: track power-ups "change the team's speed and stamina on the way, so they count too."
- DD 4.3:79: "At 0 stamina the next non-empty slot takes over at once, at its own cruise speed. The NPC race timer
  keeps running."
- DD 4.15:233-234: "A run starts on the checkpoint track; a loss sends the runner back to the start of the checkpoint
  track; after the last track the run loops back to it."
- DD 4.26:370-372: "Every track's NPC is an enemy (a villain) from the anime of that track's biome ... Race rules and
  NPC speeds are unchanged. The player sees one enemy at a time: the one they are racing now."
- DD 4.28:381-383: "When a track race starts, a short banner names the enemy ... Display only: the race does not pause
  and no input is blocked. Timing and layout are placeholders".
- DD 4.49:999-1001 (CORE-02, ECON-02, owner 2026-11-30, approved as recommended): "weather never lifts an enemy to
  `MAX_CRUISE` or above (4.13): after the weather multiplier an enemy's speed is capped at `MAX_CRUISE - 1` (799
  studs/s, **proposed**), so a team at 800 can still win Track 10 during a Night Race."

## 2. Enemy speed

`NpcConfig.For(n)` (`src/shared/NpcConfig.luau:65-76`) gives each track's enemy: `Speed = Tracks[n].Speed` or the
formula `BASE_SPEED x SPEED_GROWTH ^ (n - 1)` (:71).

| Name | Value | Ref | Status |
|---|---|---|---|
| `BASE_SPEED` (Track 1) | 48 studs/s | `src/shared/NpcConfig.luau:13` | **placeholder** (DD 4.13:173 "NPC formula, placeholder, `48 x 1.363^(n-1)`") |
| `SPEED_GROWTH` | 1.363 | `src/shared/NpcConfig.luau:14` | **placeholder** (same DD line) |
| Tracks 2-8 | 56 / 66 / 88 / 130 / 190 / 280 / 410 studs/s | `src/shared/NpcConfig.luau:34-40` | **placeholder** (DD 4.13:173-174, owner 2026-11-20) |
| Track 9 (formula) | about 572 studs/s | `src/shared/NpcConfig.luau:41`, :71 | **placeholder** (formula) |
| Track 10 (formula) | about 779 studs/s | `src/shared/NpcConfig.luau:42`, :71 | **placeholder** (formula) |
| Weather cap | `MAX_CRUISE - 1` = 799 studs/s | DD 4.49:999-1001 | **proposed** (CORE-02) |

- DD 4.13:177-178 (owner 2026-11-05): "a starter or other Common with no multis never outruns the Track 1 enemy. A Rare
  is about level with it. Later enemies scale up from there, staying below `MAX_CRUISE`." `MAX_CRUISE` is 800
  (`src/shared/RaceConfig.luau:10`).
- World 2 uses the same speeds with its own enemies (`NpcConfig.World2`, `src/shared/NpcConfig.luau:47-58`; the World 2
  place swaps it in at :60-62). DD 4.47:934: "World 2's enemies are the rollable villains (Track 10: Makina)." Cast:
  `docs/WORLD2_SPEC.md` "Tracks". The per-world carry factor applies to characters, not enemies (DD 4.47:878-880, W2-06).
- Recommended speed on the Tracks panel: `math.floor(Speed) + 1` (`src/shared/NpcConfig.luau:79-81`; DD 4.15:230,
  "proposed").
- Weather: at each race start the speed is multiplied by the current weather's `NpcSpeed`, then capped at
  `MAX_CRUISE - 1` = 799 studs/s (**proposed**, DD 4.49:999-1001) (`src/server/RaceService.luau:483-484`). Only Night
  Race changes it, x1.25 (`src/shared/WeatherConfig.luau:34`; **placeholder**, DD 4.49:996-997): Track 10 in a Night
  Race runs 779 x 1.25 = 974, capped to 799.
- A test hook `options.NpcSpeeds[n]` replaces the speed (`src/server/RaceService.luau:480`).

## 3. Path and track time

- The enemy runs the LEFT lane: the race path shifted `-TrackBuilder.LANE_OFFSET` (10 studs; the player runs +10, right)
  (`src/shared/NpcRacer.luau:34-45`, `src/shared/TrackBuilder.luau:39`).
- No physics. `NpcRacer.Profile` gives the time at every waypoint, so the track time is known at the start
  (`src/shared/NpcRacer.luau:48-64`). It keeps the IVS corner limit: in a curve the speed is at most
  `sqrt(GRIP_MU x g x GRIP_FRACTION / curvature)`, `GRIP_MU = 1.2`, `GRIP_FRACTION = 0.55` (:16-18, :50-54; carried
  from IVS "so NPC track times are unchanged", DD 3). See Open for the wording question.
- Enemies have no stamina (`docs/NPC_RIVAL_SPEC.md`).

## 4. Race flow (server)

`src/server/RaceService.luau`, NPC mode (`options.Npc`, set for every player run at :1057).

1. Route: each track entry gets its enemy config, lane and profile (:70-89).
2. Race start (`startRace`, :441-490): waits until the track is built (:443-448), applies the weather multiplier and
   the 799 cap (:453-454), rebuilds the profile if the speed changed (:455-458), records `NpcTime = profile.TotalTime`
   (:459), rolls the track's power-ups (:461-466), and sends `Start` { Track, ServerStart, Speed, Color, Label, Model,
   BestTime } (:467-476). It also sets `ShowdownActive` on the player for `SHOWDOWN_SECONDS` = 2 (**proposed**, :67,
   :477-489).
3. Every tick the run's `runTime` grows by the rail step except while the run is held (:845-847). When the runner
   reaches the track's finish index the race is decided (:848-854).
4. Decision (`finishRace`, :507-606): `win = playerTime < NpcTime and not frozen` (:513). A tie loses (strict `<`;
   DD 3:39 "before"). A player frozen by World travel (`Travelling`) does not win (:510-513; W2-02).
5. Win: best time recorded, quest progress, pad cash x checkpoint bonus paid at the finish, Gems paid (:491-505); the
   next track's race starts, or after the last track the run loops back to the start track (:582-593).
6. Loss: nothing is paid; earlier payouts stay (:566). The runner goes back at once (`backToStart`, :598), stamina
   refills from slot 1 (:600-602), `Reset` { Track = start track, LostAt } is sent (:603) and the start track's race
   starts again (:604, :497-504). The loser screen is presentation only; the reset does not wait for it (:596-597).
7. Stop: `Stop` is sent (:1013-1015) and `ShowdownActive` is cleared (:1007-1012).

Events go only to the owning player (`npcRemote:FireClient(player, event)`, :320-322); the remote is
`Remotes.NpcRace` (:1081-1085). Players pass through each other (`Runners` collision group, :63, :1091).

## 5. Drawing the enemy (client)

`src/client/NpcRacerView.client.luau`.

- On `Start` the previous enemy is removed and a new one is built in this client's Workspace only (:131-148, :144).
  Lanes are built once from the same chain as the server (:27-31). The event's Speed, Color, Label and Model win over
  the local config (:138-141).
- The model (`NpcRacer.BuildModel`, `src/shared/NpcRacer.luau:106-127`) is the runner rig in the enemy's model, or a
  clone from `ReplicatedStorage.NpcModels`; its own name label is removed; every part is anchored, with CanCollide,
  CanTouch and CanQuery off (:91-100). It is named `NPC_<Label>` with attributes `IsNpc` and `TrackNumber` (:122-124).
- Each render step after the camera, the pose is `NpcRacer.PoseAt(path, profile, serverNow - ServerStart)`; the run
  animation stops when the enemy reaches its finish (:422-437).
- Indicator and edge pointer: `docs/NPC_RIVAL_SPEC.md` and DD 4.26:373-377. Code: :35-120 (indicator 340 x 96 px,
  pointer 150 x 84 px, margins 175 / 60 / 175 px; placeholders).
- `Reset` and `Stop` remove the enemy (:406-407, :417-418).
- Showdown banners (DD 4.28) are drawn by `src/client/EnemyShowdown.client.luau` from the same events (VS 1.6 s,
  DEFEATED 1.4 s, at least 1 s before the next VS; :26-29; placeholders).

## Loser screen (owner 2026-10-27)

Shown on a `Result` with `Result = "Lose"` (`src/client/NpcRacerView.client.luau:415-420`). Non-interactive overlay.

| Item | Value | Ref | Status |
|---|---|---|---|
| Time on screen | `LOSE_SCREEN_SECONDS` = 3 s | `src/shared/NpcConfig.luau:15` | **proposed** |
| ScreenGui | `LoserScreen`, DisplayOrder 61, above every other game GUI | :163-169 | **proposed** |
| Shade | full screen, RGB(40, 6, 16), transparency 0.3 | :170-176 | **proposed** |
| Card | 834 x 431 px, overhang 14, Index frame (DD 4.42), shrinks to fit small screens | :152, :178-201, :231 | **proposed** |
| Banner | "YOU LOST" on a vermilion band (DD 4.46) | :228-244 | **proposed** |
| Row stagger | 0.06 s; ribbon slide 0.25 s; row slide 0.22 s from 0.12 s | :153, :344-364 | **proposed** |

Rows, top to bottom (:251-259, :327-333):

| Row | Text |
|---|---|
| `NpcName` | the enemy's `Label` |
| `TrackTitle` | `TRACK <n> · <BIOME NAME>` |
| `YourTime` | `YOUR TIME <time>` (or `--`) |
| `NpcTime` | `ENEMY TIME <time>` (or `--`) |
| `Gap` | `+<seconds>s`, 2 decimals, never below 0 |
| `Pb` | `PB <best time>` or `PB --` |
| `BackTo` | `Back to the start` (start track 1) or `Back to checkpoint <n>` |

- A countdown bar drains over `LOSE_SCREEN_SECONDS` (:366-372); the screen hides when it ends (:374-378).
- REDUCED EFFECTS: rows show at once, with no slide (:350-363).
- The next `Start` or `Reset` never cuts the recap short; once its time is up they hide it at once (:381-386,
  :401-403, :414). `Reset` updates the `BackTo` row to the reset track (:408-413). `Stop` hides it at once (:417-420).
- The race itself does not wait: the server has already reset the runner and started the next race (section 4).

## 6. Tests

- `src/server/ServerTest/Scenarios.luau:6663` ("NPC racer + multiplayer pass-through"): NPC per player, left lane,
  loss resets, payouts kept, pass-through. Test numbers (`NPC_SLOW` 5, `NPC_FAST` 60, lose screen 1 s) are test values
  (:6680-6687).
- `src/client/UiTest/UiSpec.luau:4585` (`UiSpec.Loser`) and `src/client/UiTest/UiScenarios.luau:1865`, :1888, :7427:
  the loser recap and its timing.
- `docs/NPC_RIVAL_SPEC.md` "Tests": `npc`, `ui_billboards`.
- Weather cap: `npc_weather_cap` (`src/server/ServerTest/Scenarios.luau:12895`, `src/server/ServerTest/GemTests.luau:408-411`).

## Open

- Fixed (commit c4bc1f5c): CORE-02 / ECON-02. `startRace` caps the enemy at `RaceConfig.MAX_CRUISE - 1` (799,
  **proposed**) after the weather multiplier (`src/server/RaceService.luau:483-484`); tests
  `npc_speed_under_cap_in_every_weather_<id>`, `weather_night_npc_under_max_cruise`
  (`src/server/ServerTest/GemTests.luau:408-411`).
- Wording question, not a DD conflict: `docs/NPC_RIVAL_SPEC.md` says enemies "run the whole track at their speed", but
  `NpcRacer.Profile` slows them in tight curves (`src/shared/NpcRacer.luau:16-18`, :50-53), while the player's runner
  holds cruise everywhere (DD 3:41). Owner to confirm the corner limit stays. Still open.
- Wording question: `docs/NPC_RIVAL_SPEC.md` says "A loss plays out to the finish, then the loser screen shows ... and
  the player goes back". Code decides at the player's finish, resets the runner at once and shows the loser screen as
  an overlay during the next race (`src/server/RaceService.luau:647-655`, `src/client/NpcRacerView.client.luau:412-431`).
  The comment `src/shared/NpcConfig.luau:15` ("before the player is sent back to the spawn") is stale. Still open.
- Dormant test hook: `options.LoseScreenSeconds` is listed (`src/server/RaceService.luau:190`) but nothing in
  RaceService reads it. Still open.
- W2-06 (optional): the comment `src/shared/NpcConfig.luau:45` ("the per-world cruise table keeps the studs/s band")
  should read "one rarity table plus the per-world carry factor" (DD 4.47:878-880). Still open.
