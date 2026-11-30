# Rebirth

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.

Cited by: `src/shared/RebirthConfig.luau:8`, `:19`, `src/server/RebirthService.luau:30`,
`src/client/RollToast/RacerUiController.luau:448`, `src/client/UiTest/UiSpec.luau:267`, `:416`, `:479`, `:510`,
`src/server/ServerTest/Phase2Tests.luau:851`, `:1046`, `src/server/ServerTest/Scenarios.luau:3236`.

Carried over from IVS (car -> character rename only); IVS's Speed reset, levels and XP are gone (DD 4.13, 4.14).
Code: `Shared/RebirthConfig` (numbers), `Server/RebirthService` (the reset), `Server/GachaService` (luck, cruise,
stat points), `Client/RollToast/RacerUiController` (panel). Tests: `Phase2Tests.luau` `rebirth` (from line 823).

## Rule (DD 4.14, lines 207-219)

- "Each rebirth level gives: luck multi, +5% cruise (owner 2026-11-03; placeholder, `RebirthConfig.SPEED_PER_REBIRTH`,
  +100% at rebirth 20, capped by `MAX_CRUISE`) and +1 stat point (the "stat boost")."
- "Stat points are spent in the Rebirth panel's STATS tab (owner 2026-11-05; 4.40)."
- "Money stat point: each Index stat point in Money adds +10% to race payouts, additive with the other stat points
  (placeholder; `GachaConfig.PER_POINT.Money`) (owner 2026-11-30, approved as recommended)."
- "Rebirth resets Money."
- "Player levels and XP are removed. Rebirth n+1 needs Money >= `BASE_MONEY` x `MONEY_GROWTH`^n: $100K for rebirth 1,
  x10 each up to rebirth 7, then x4 each (placeholder; ...). Old saves keep `Level` / `XP` unread. The rebirth XP
  multi is gone; the luck totals table is unchanged."
- DD 4.35 (line 432): "Rebirth keeps Gems." DD 4.47 (line 844): Rebirth is shared across worlds.

## Automatic bonus rev. 4

A rebirth gives its rewards at once; nothing is chosen. Numbers from `src/shared/RebirthConfig.luau`:

| Reward | Value | Status | Code |
|---|---|---|---|
| Luck | a TOTAL multi per level from the table below (not stacked per rebirth) | owner 2026-10-27 rev. 4 (code); DD 4.14 line 219 "the luck totals table is unchanged" | `RebirthConfig.luau:8-10`, `:28-34` |
| Cruise | +5% per level, additive with the Speed stat points and the tree's Speed branch; +100% at 20 | **placeholder**, DD 4.14 line 208 | `RebirthConfig.luau:18`, `:37-39` |
| Stat point | +1 per level | fixed, DD 4.14 line 209 "+1 stat point" | `RebirthConfig.luau:19`, `:51-53` |
| Money multi | none (x1) | DD 4.14 lists no Money reward | `RebirthConfig.luau:41-43` |

Luck totals (`RebirthConfig.TOTALS`, `src/shared/RebirthConfig.luau:10`; pinned by `Phase2Tests.luau:854`):

| Level | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Luck | x1 | x1.5 | x2 | x2.5 | x3 | x3.5 | x4 | x5 | x6 | x7.5 | x10 |

| Level | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 |
|---|---|---|---|---|---|---|---|---|---|---|
| Luck | x1e2 | x1e3 | x1e4 | x1e5 | x1e6 | x1e7 | x1e8 | x1e9 | x1e10 | x1e11 |

- Rebirth 20 is the last (`MAX_LEVEL = #TOTALS`, `src/shared/RebirthConfig.luau:11`). A level above 20 (bad data) reads
  as 20 for luck and cruise (`:33`, `:38`).
- Luck: the total multiplies the player's luck (`src/server/GachaService.luau:905-907`). Cruise: the bonus joins the
  additive part of the speed multi (`src/server/GachaService.luau:845`), then `MAX_CRUISE` caps cruise (DD 4.13).
- Stat points: earned points = Index points + rebirth level x 1 (`src/server/GachaService.luau:184-187`). They are
  derived, never saved (`src/shared/RebirthConfig.luau:50`). Allocations are saved in `StatAlloc` (DD 3 line 43).
- Money stat point: +0.10 per point (`src/shared/GachaConfig.luau:21`), **placeholder** per DD 4.14 lines 213-214.

## Cost

`Requirements(n).Money = 1e5 x 10^min(n, 6) x 4^max(0, n - 6)`, n = current level
(`src/shared/RebirthConfig.luau:14-17`, `:55-62`). **placeholder** (DD 4.14 lines 216-217).

| Rebirth | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
|---|---|---|---|---|---|---|---|---|---|---|
| Money | $100K | $1M | $10M | $100M | $1B | $10B | $100B | $400B | $1.6T | $6.4T |

Rebirth n continues x4 up to rebirth 20 at 1e11 x 4^13 = 6.7108864e18 (pinned: `Phase2Tests.luau:891-913`). Past the
last rebirth the requirement stays at that value (`src/shared/RebirthConfig.luau:56`).

## Rules (server)

`Remotes.Rebirth` (RemoteFunction, no argument; `src/server/RebirthService.luau:92-104`). The server decides everything.

1. **Need.** Money >= `Requirements(level).Money` and level < 20 (`src/shared/RebirthConfig.luau:64-69`).
2. **Effect.** Money is set to 0, `RebirthLevel` goes up by 1, free stat points and the luck attribute are refreshed
   (`src/server/RebirthService.luau:81-89`). Reply `true, newLevel`.
3. **Kept.** Characters, `Copies`, the Team, upgrade tiles, `BestTrack`, `TurboCount`, `MoneyEarned`, `DuelWins`,
   Gems, stat allocations, Sidekicks and Relics. Only Money and the level change (`src/server/RebirthService.luau:81-88`;
   pinned `Phase2Tests.luau:1024-1044`). Per-world keys are untouched (DD 4.47).
4. **Replies.** A refusal changes nothing and returns `false, message`. In order (`src/server/RebirthService.luau:58-80`):

| Message | When | Status |
|---|---|---|
| "Please wait" | within 0.5 s of the last request | **proposed** |
| "Data not loaded" | save not loaded, or the load failed | **proposed** |
| "Stop Auto before rebirthing" | `AutoRacing` is on | **proposed** |
| "Stats not ready" | no `leaderstats.Money` | **proposed** |
| "Max rebirth" | level is already 20 | follows the luck table |
| "Reach $X" | Money below the requirement; `$X` = `HudFormat.MoneyText(required)` | wording **proposed** |

   The panel shows the reply on its button for 2.5 s (**proposed**), "REBIRTH COMPLETE" on success
   (`src/client/RollToast/RacerUiController.luau:579-590`). UiSpec's allowed replies: `src/client/UiTest/UiSpec.luau:510-518`.
5. **Rebirth Points.** Earned = Index points + `RebirthLevel` x `POINTS_PER_REBIRTH`; they join the free `StatPoints`
   pool and are spent through the normal Allocate path (`src/server/GachaService.luau:184-191`, `:768`).
6. **Load.** `RebirthLevel` is saved; a bad value loads as 0 (`src/server/RebirthService.luau:46-52`,
   `src/shared/RebirthConfig.luau:21-26`). Saved `Level` / `XP` from old saves are never read (DD 4.14).

## Player list

- `leaderstats.Rebirth` (IntValue) mirrors `RebirthLevel` and sits after Money in the Roblox player list (owner
  2026-10-27 per `Scenarios.luau:3236`). It waits for Money so the order holds and follows the attribute, so admin
  commands and loads update it (`src/server/RebirthService.luau:26-44`).
- This is the player list, not a plaza leaderboard (those are removed, DD 4.16).

## Panel

- Opens from the Rebirth HUD tile on its REBIRTH tab; the header has REBIRTH and STATS tabs (DD 4.40 line 567:
  "Stats has no HUD tile. It is a category of the Rebirth panel ... The free stat point badge shows on the Rebirth tile
  and on the STATS tab."). Code: `src/client/RollToast/RacerUiController.luau:467-514`.
- Layout nodes come from `ui/specs/RacerRebirth.ui.json`; the controller only binds values
  (`src/client/UiTest/UiSpec.luau:267-271`). Sections, top down: Header, Warning, Rewards, Requirements, REBIRTH button
  (`src/client/UiTest/UiSpec.luau:425-492`). Look: DD 4.46 (ink and vermilion headings on paper).
- Warning: "Rebirth resets your Money (Robux purchases stay)" (`src/client/RollToast/RacerUiController.luau:458`).
- NEXT REBIRTH shows three tiles, each with an icon (DD 4.14 lines 209-211: "Luck and speed show the total after the
  next rebirth; the stat point tile shows the points that rebirth gives"):
  - Luck: "x<total> Luck" from `NextMultiplier(level)` = the luck total of level + 1 (x1.5 at level 0).
  - Speed: "+<n>% Speed" from `SpeedBonus(level + 1)` (+5% at level 0, +100% at 19), with the speed icon.
  - Stat point: "+1 Stat Point".
  Code: `src/client/RollToast/RacerUiController.luau:453-456`, `:546-551`; spec `src/client/UiTest/UiSpec.luau:476-486`.
- Requirements: a bar filled by Money / required, text "$money / $required"; at level 20 "MAX REBIRTH" and a full bar
  (`src/client/RollToast/RacerUiController.luau:552-560`).
- Button: REBIRTH, active only when the server's rule (Rules item 1) holds on the shown numbers; "MAX" at level 20.
  It only asks; a success plays the rebirth moment (DD 4.33) (`src/client/RollToast/RacerUiController.luau:561-591`).
- Footer: "REBIRTH LEVEL n" (`src/client/RollToast/RacerUiController.luau:565-568`).

## Where the rebirth level gates other things (for reference; rules live in their sections)

- Rebirth 1: Summon and Bosses buttons, the plaza SIDEKICKS sign and the Bag's Sidekicks and Relics tabs show (DD 4.36
  line 438). Rebirth 2: the Sidekick vendor and its free summon (DD 4.36 line 441).
- World 2 opening rule: World 1 Track 10 beaten and rebirth >= 5 (DD 4.47 line 842).

## Open

- `src/shared/RebirthConfig.luau:19` marks `POINTS_PER_REBIRTH = 1` "placeholder, owner 2026-10-15", and
  `Phase2Tests.luau:848` calls it a placeholder. DD 4.14 (line 209) says "+1 stat point" with no marker, so it is fixed.
  The value matches; only the marker differs. No ruling id.
- The luck totals table is on the DD list "Not changed, waiting on the owner" ("rebirth luck table", change log line
  1244), while DD 4.14 (line 219) says "the luck totals table is unchanged". The code keeps the rev. 4 table. No
  ruling id.
- No DD rule for refusing a rebirth while Auto race is on ("Stop Auto before rebirthing",
  `src/server/RebirthService.luau:67-69`), or for refusing it when the save failed to load (`:64-66`; other services
  let a failed-load session play unsaved). Both are shipped behaviour, **proposed**. No ruling id.
