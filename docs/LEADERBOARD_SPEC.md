# Leaderboards and the Best Roll pedestal

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/server/LeaderboardService.luau`, `src/shared/LeaderboardConfig.luau`,
`src/client/BestRollView.client.luau`, `src/shared/SpawnArea.luau`, `src/client/UiTest/UiSpec.luau`,
`src/server/ServerTest/Scenarios.luau`.

Design doc rules:

- DD 4.16, lines 242-245 (owner 2026-11-01): "All leaderboards are removed from the plaza for now. Board data stores
  are left untouched." "The Best Roll pedestal stays and keeps showing the server's best roll." "Speed Doubler game
  passes are removed for now".
- DD 4.13, line 192 (owner 2026-11-01): removed "the Speed leaderboard".
- DD 4.43, line 620 (owner 2026-11-11): the Best Roll building stands on the showpiece ring at (83.9, 3.1), front
  facing the spawn. (Spot replaced 2026-11-30 by DD 4.43 "Sakura Dojo Hub" item 1: beside the Race Start gate opposite the
  Sensei, at world (-42.0, 84.1) (`docs/WORLD_REDESIGN_SPEC.md` 4.5, **proposed**).)
- DD 4.43 "Sakura Dojo Hub" item 2 (owner 2026-11-30): the leaderboards return as new board models; the logic and stores
  are kept (replaces DD 4.16's removal).
- DD 7, line 1085 (owner 2026-11-30, approved as recommended): `docs/LEADERBOARD_SPEC.md` is written from the code for
  review.
- DD 4.24, line 353: a fresh-save Studio session (`TestSaveKey`) "skips leaderboards".

IVS name carried over: the store `LB_RarestCar_v1` keeps its IVS "Car" name (car -> character); a store name is
permanent.

## 1. Status

**Returning (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" item 2):** the three boards come back as new Blender board models on the hub's left side: the dormant MoneyEarned and Rolls boards start again (their writes resume) and RarestCharacter continues, while the service logic, config and stores below stay unchanged. The 3-board list (Money Earned, Most Rolls, Rarest Character) is **proposed**, as in WORLD_REDESIGN_SPEC 4.5. Rows render in two columns, the name on the left and the value on the right; Most Rolls values end in " rolls" (owner 2026-11-30, review picks B1 and B4); stores, writes and reads are unchanged. Placement and panel layout: `docs/WORLD_REDESIGN_SPEC.md` 4.5 "Leaderboards". Until that build lands, the status below describes the code.

**Ascension (design doc 4.52, owner 2026-12-09):** a fourth board, "HIGHEST ASCENSION" (`Id` `Ascension`, store
`LB_Ascension_v1`, score = the rank, written when above 0, value "Rank n", **proposed**), on the same plinth as the three
(amends 4.43 item 2; placement and model **proposed**). It is in `LIVE_BOARDS`, so it is written and read now, and no
board has `Placed = false`, so the hub builds all four signs on the one plinth (`src/shared/LeaderboardConfig.luau:11-25`,
`src/shared/SpawnArea.luau:1554`; `docs/ASCENSION_SPEC.md` section 8). (The code is right: owner 2026-12-24, "go ahead with your rulings to the questions". Was:
"`Placed = false` keeps the hub from building its sign until the wider plinth and fourth board mesh are approved".)

`LeaderboardService` starts with all four `LIVE_BOARDS` (MoneyEarned, Rolls, RarestCharacter, Ascension), so each is
written and read, and `RarestCharacter` also feeds the Best Roll pedestal (3a) (`src/server/Main.server.luau:500-506`,
`src/shared/LeaderboardConfig.luau:25`; DD 4.43 "Sakura Dojo Hub" item 2). `Shared/SpawnArea` builds one `Board_<Id>`
sign per board in `Workspace.SpawnArea.Leaderboards` (`src/shared/SpawnArea.luau:1494-1565`). (The code is right:
owner 2026-12-24, "go ahead with your rulings to the questions". Was: "Leaderboards are retired ... starts with the `RarestCharacter` board alone", from DD 4.16's
removal, which item 2 replaces.)

## 2. Boards

`src/shared/LeaderboardConfig.luau:10-25`. Every board below is live (section 1); the hub's signs show them. (Heading and
"Written today" cells amended to the code (owner 2026-12-24, "go ahead with your rulings to the questions"); was "Boards (dormant)", MoneyEarned and Rolls "no".)

| Board | Title | Store | Score | Written today |
|---|---|---|---|---|
| `MoneyEarned` | MONEY EARNED | `LB_MoneyEarned_v1` | `MoneyEarned` attribute | yes |
| `Rolls` | MOST ROLLS | `LB_Rolls_v1` | `Rolls` attribute | yes |
| `RarestCharacter` | RAREST CHARACTER | `LB_RarestCar_v1` | the highest `Chance` among owned characters | yes |

- The Speed board (`LB_Speed_v3`) was removed with the Speed stat; its store is untouched
  (`src/shared/LeaderboardConfig.luau:12-13`).
- Scores are whole numbers from 0 to 9e18 (OrderedDataStore int64) (`src/server/LeaderboardService.luau:79-85`,
  `:111-126`). The MONEY EARNED board stores scores above 9e18 log-scaled, so the order stays correct and about 13
  significant digits show (DD 4.41 line 589, owner 2026-11-30; `moneyScore` / `moneyFromScore`, `:91-108`; commit
  6ae63a87). `SCALE_STEP` 1024 and `SCALE_PER_LOG` 8e12 are **proposed** (`:92-93`).
- Writes (`src/server/LeaderboardService.luau:129-154`): when a player leaves and every `WRITE_INTERVAL` for everyone
  in the server; only scores above 0; never from a save that did not load, a test save or a harness session.
- Reads (`src/server/LeaderboardService.luau:257-278`): every `REFRESH`, the top `TOP_N` of each active board, names
  looked up once per user (fallback "Player <id>"). Every DataStore call is in `pcall`; a failure keeps the last good
  rows; with no store the labels say `NO_DATA`. The loops pause while server tests run
  (`src/server/LeaderboardService.luau:302-328`).
- Signs: `render` writes each board's rows (`Rank`, `Name`, `Value`; an empty board says `NO_DATA` in Row1, the rest
  blank) into `SpawnArea/Leaderboards/Board_<Id>` (`src/server/LeaderboardService.luau:198-226`). The sign sizes and
  spacing are `LeaderboardConfig.BOARD` (`src/shared/LeaderboardConfig.luau:26-40`); the old `SIGN_SIZE`, `SIGN_X` and
  `SIGN_Z` are gone. (Amended to the code (owner 2026-12-24, "go ahead with your rulings to the questions"); was "Dormant sign code".)

| Number | Value | Where | Status |
|---|---|---|---|
| `TOP_N` | 10 rows | `src/shared/LeaderboardConfig.luau:5` | **proposed** |
| `REFRESH` | 60 s between reads | `src/shared/LeaderboardConfig.luau:6` | **proposed** |
| `WRITE_INTERVAL` | 300 s between writes | `src/shared/LeaderboardConfig.luau:7` | **proposed** |
| `NO_DATA` | "No data yet" | `src/shared/LeaderboardConfig.luau:8` | **proposed** |
| Score cap | 9e18 (MONEY EARNED: log-scaled above it, DD 4.41) | `src/server/LeaderboardService.luau:84`, `:91` | **proposed** |

## 3. Plaza

No leaderboard signs or banners on the plaza (DD 4.16).

### 3a. Best Roll Ever pedestal

The pedestal stays and shows the best roll (DD 4.16, line 244).

- Built by `Shared/SpawnArea` as `Workspace.SpawnArea.BestRoll` (`src/shared/SpawnArea.luau:2109-2171`): a round
  three-layer stone platform with a gold stripe (`Pedestal`, `Stripe`, `Top`), a `CharacterMount` attachment on top,
  and a `Stats` billboard with `Title` "BEST ROLL EVER", `Odds`, `Character` and `Player`.
- Placed beside the Race Start gate, flanking its left end opposite the Sensei, at world (-42.0, 84.1) (DD 4.43 "Sakura
  Dojo Hub" item 1, owner 2026-11-30; `docs/WORLD_REDESIGN_SPEC.md` 4.5 and `assets/hub_draft/report.md` "Positions
  (draft 2)", **proposed**; `src/shared/HubLayout.luau:23`, `src/shared/LeaderboardConfig.luau:44-46`). Was its ring
  slot at (83.9, 3.1) (DD 4.43 "Spawn showpiece", owner 2026-11-11), kept under "Hub layout H1" (owner 2026-11-30).
- Filled by `LeaderboardService` from row 1 of the `RarestCharacter` board (`src/server/LeaderboardService.luau:227-254`):
  `Odds` = "1 in <Chance>" (`HudFormat.Odds`), `Character` = the catalog character with that `Chance`, `Player` =
  "by <name>"; `NO_DATA` with no row. The character's runner rig stands on the mount at `MODEL_SCALE`, its name label
  removed; it is rebuilt only when the character changes.
- `Client/BestRollView` turns the rig at `SPIN` degrees per second, bobs it when the rig has `Hover`, and flaps parts
  named `Wing_L` / `Wing_R`; display only, nothing replicates per frame (`src/client/BestRollView.client.luau:1-67`).
  As built (written into this spec by the owner 2026-12-24, "go ahead with your rulings to the questions"; rates **proposed**):
  - It turns the rig about the pedestal's `Pedestal/CharacterMount`: each part's place relative to the mount is read
    once, at first sight, from the server's placement (parts that stream in late are read when they arrive); model
    pivots are not used. A rig with no mount does not move. A part's entry goes when its runner leaves the world.
  - Bob (only with `Hover`): the rig rises (`LIFT` 1 + sin(2 t) x `BOB` 0.4) x `MODEL_SCALE` studs above the mount, so
    the bob's lowest point stays above it; rate 2 radians per second.
  - Wings: `Wing_L` and `Wing_R` flap in opposite directions about their own `PivotOffset` (the wing's inner edge),
    `FLAP` 25 degrees x sin(5 t).
- Contract: `src/client/UiTest/UiSpec.luau:1562-1570` (`BestRollStats`).

| Number | Value | Where | Status |
|---|---|---|---|
| Position (world) | (-42.0, 84.1); was (83.9, 3.1) | `src/shared/HubLayout.luau:23`, `src/shared/LeaderboardConfig.luau:44-46` | beside the gate opposite the Sensei fixed (DD 4.43 "Sakura Dojo Hub" item 1); coordinates and size **proposed** (WRS 4.5) |
| `RADIUS` | 9 studs | `src/shared/LeaderboardConfig.luau:47` | **proposed** |
| `HEIGHT` | 2 studs | `src/shared/LeaderboardConfig.luau:48` | **proposed** |
| `MODEL_SCALE` | 3.5 | `src/shared/LeaderboardConfig.luau:49` | **proposed** |
| `SPIN` | 45 degrees/s | `src/shared/LeaderboardConfig.luau:50` | **proposed** |
| `TEXT_DISTANCE` | 150 studs | `src/shared/LeaderboardConfig.luau:51` | **proposed** |
| Bob | lift 1, amplitude 0.4 studs (x `MODEL_SCALE`); wing flap 25 degrees | `src/client/BestRollView.client.luau:15-17` | **proposed** |
| Billboard | 36 x 11 studs, 26 studs up | `src/shared/SpawnArea.luau:2166` | **proposed** |

## 4. Tests

The leaderboard scenario is retired with the boards (`src/server/ServerTest/Scenarios.luau:12873`). The pedestal's
labels are checked by `BestRollStats` (`src/client/UiTest/UiSpec.luau:1562-1570`). Harness sessions never reach the
boards (`src/server/ServerTest/HarnessSave.luau:3`, `src/server/LeaderboardService.luau:130-132`).
The pedestal runner's motion (3a) is tested offline by `tools/lune/best_roll_view_test` (in `tools/lune/offline_suite`,
2026-12-21): the turn about the CharacterMount, Hover's bob above it, the wings' flap, late-streamed parts.

## Open

- Question, DD 4.16:244 "keeps showing the server's best roll". The pedestal shows row 1 of the global
  `LB_RarestCar_v1` store: the rarest character any player ever owned in any server, not this server's best
  (`src/server/LeaderboardService.luau:237-241`). It counts owned characters, so a character got without a roll (a
  grant or admin command) counts too (`src/server/LeaderboardService.luau:111-119`). Owner to confirm the reading.
- Question, DD 4.16:243 "Board data stores are left untouched". The `RarestCharacter` store is still written to feed
  the pedestal (`src/server/LeaderboardService.luau:299-301`, `:316-328`; `src/server/Main.server.luau:486`). The
  `MoneyEarned`, `Rolls` and Speed stores are not written. Owner to confirm that writing the one store the pedestal
  needs is allowed.
