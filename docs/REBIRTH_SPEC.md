# Rebirth

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/shared/RebirthConfig.luau:8`, `:19`, `src/server/RebirthService.luau:32`,
`src/client/RollToast/RacerUiController.luau:463`, `src/client/UiTest/UiSpec.luau:283`, `:474`, `:537`, `:570`,
`src/server/ServerTest/Phase2Tests.luau:924`, `:1119`, `src/server/ServerTest/Scenarios.luau:3329`.

Carried over from IVS (car -> character rename only); IVS's Speed reset, levels and XP are gone (DD 4.13, 4.14).
Code: `Shared/RebirthConfig` (numbers), `Server/RebirthService` (the reset), `Server/GachaService` (luck, cruise,
stat points), `Client/RollToast/RacerUiController` (panel). Tests: `Phase2Tests.luau` `rebirth` (from line 825).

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
- DD 4.35 (line 432): "Rebirth keeps Gems." DD 4.47 (line 864): Rebirth is shared across worlds.

## Automatic bonus rev. 4

A rebirth gives its rewards at once; nothing is chosen. Numbers from `src/shared/RebirthConfig.luau`:

| Reward | Value | Status | Code |
|---|---|---|---|
| Luck | a TOTAL multi per level from the table below (not stacked per rebirth) | owner 2026-10-27 rev. 4 (code); DD 4.14 line 219 "the luck totals table is unchanged" | `RebirthConfig.luau:8-10`, `:28-34` |
| Cruise | +5% per level, additive with the Speed stat points and the tree's Speed branch; +100% at 20 | **placeholder**, DD 4.14 line 208 | `RebirthConfig.luau:18`, `:37-39` |
| Stat point | +1 per level | fixed, DD 4.14 line 209 "+1 stat point" | `RebirthConfig.luau:19`, `:64-66` |
| Highest rebirth (DD 4.52) | stat points, unlocks and badges read `RebirthBest` (`RebirthConfig.Best`), the highest level ever reached; the Luck total, cruise and cost read the current level | DD 4.52 (owner 2026-12-09) | `docs/ASCENSION_SPEC.md` section 6 |
| Money multi | none (x1) | DD 4.14 lists no Money reward | `RebirthConfig.luau:41-43` |

Luck totals (`RebirthConfig.TOTALS`, `src/shared/RebirthConfig.luau:10`; pinned by `Phase2Tests.luau:927`):

| Level | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Luck | x1 | x1.5 | x2 | x2.5 | x3 | x3.5 | x4 | x5 | x6 | x7.5 | x10 |

| Level | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 |
|---|---|---|---|---|---|---|---|---|---|---|
| Luck | x1e2 | x1e3 | x1e4 | x1e5 | x1e6 | x1e7 | x1e8 | x1e9 | x1e10 | x1e11 |

- Rebirth 20 is the last (`MAX_LEVEL = #TOTALS`, `src/shared/RebirthConfig.luau:11`). A level above 20 (bad data) reads
  as 20 for luck and cruise (`:33`, `:38`).
- Luck: the total multiplies the player's luck (`src/server/GachaService.luau:985-987`). Cruise: the bonus joins the
  additive part of the speed multi (`src/server/GachaService.luau:931`), then `MAX_CRUISE` caps cruise (DD 4.13).
- Stat points: earned points = Index points + rebirth level x 1 (`src/server/GachaService.luau:189-194`). They are
  derived, never saved (`src/shared/RebirthConfig.luau:63`). Allocations are saved in `StatAlloc` (DD 3 line 43).
- Money stat point: +0.10 per point (`src/shared/GachaConfig.luau:21`), **placeholder** per DD 4.14 lines 213-214.

## Cost

`Requirements(n).Money = 1e5 x 10^min(n, 6) x 4^max(0, n - 6)`, n = current level
(`src/shared/RebirthConfig.luau:14-17`, `:68-75`). **placeholder** (DD 4.14 lines 216-217).

| Rebirth | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
|---|---|---|---|---|---|---|---|---|---|---|
| Money | $100K | $1M | $10M | $100M | $1B | $10B | $100B | $400B | $1.6T | $6.4T |

Rebirth n continues x4 up to rebirth 20 at 1e11 x 4^13 = 6.7108864e18 (pinned: `Phase2Tests.luau:964-986`). Past the
last rebirth the requirement stays at that value (`src/shared/RebirthConfig.luau:69`).

## Rules (server)

`Remotes.Rebirth` (RemoteFunction, no argument; `src/server/RebirthService.luau:117-129`). The server decides everything.

1. **Need.** Money >= `Requirements(level).Money` and level < 20 (`src/shared/RebirthConfig.luau:77-82`). With exact
   Money on (`BigMoney.LIVE`) the server compares the exact balance (`MoneyService.Balance`) with the exact requirement,
   so a balance even $1 short is refused; with it off, the leaderstat double is compared
   (`src/server/RebirthService.luau:61-74`, `:99`; `docs/BIG_MONEY_DESIGN.md` decision D7, commit b6ccdac5). The client
   lights the button from the shown double (`RebirthConfig.CanRebirth`); the server decides.
2. **Effect.** Money is set to 0, `RebirthLevel` goes up by 1, free stat points and the luck attribute are refreshed
   (`src/server/RebirthService.luau:102-114`). Reply `true, newLevel`. With exact Money on (DD 4.41 "Exact big Money
   and Gems", owner 2026-11-30) the write of 0 also resets the exact balance (`MoneyExact`) and the `MoneyRoom`
   attribute: MoneyService takes a leaderstat value it did not write as the new exact balance
   (`src/server/MoneyService.luau:39-44`, `:75-81`; commit 0d39cb1b, live since 5501ff57).
3. **Kept.** Characters, `Copies`, the Team, upgrade tiles, `BestTrack`, `TurboCount`, `MoneyEarned`, `DuelWins`,
   Gems, stat allocations, Sidekicks and Relics. Only Money and the level change (`src/server/RebirthService.luau:102-113`;
   pinned `Phase2Tests.luau:1097-1117`). Per-world keys are untouched (DD 4.47).
4. **Replies.** A refusal changes nothing and returns `false, message`. In order (`src/server/RebirthService.luau:76-101`):

| Message | When | Status |
|---|---|---|
| "Please wait" | within 0.5 s of the last request | **proposed** |
| "Data not loaded" | save not loaded, or the load failed | **proposed** |
| "Travelling" | frozen as a travelling player (`Travelling`; the World 2 undecided arrival or a trip) | rule: WORLD2_SPEC "Undecided arrival" (W2-02, owner 2026-11-30: a frozen player gains nothing); wording **proposed**; commit c4bc1f5c |
| "Stop Auto before rebirthing" | `AutoRacing` is on | **proposed** |
| "Stats not ready" | no `leaderstats.Money` | **proposed** |
| "Max rebirth" | level is already 20 | follows the luck table |
| "Reach $X" | Money below the requirement; `$X` = `HudFormat.MoneyText(required)` | wording **proposed** |

   The panel shows the reply on its button for 2.5 s (**proposed**), "REBIRTH COMPLETE" on success
   (`src/client/RollToast/RacerUiController.luau:617-628`). UiSpec's allowed replies: `src/client/UiTest/UiSpec.luau:570-578`.
5. **Rebirth Points.** Earned = Index points + `RebirthLevel` x `POINTS_PER_REBIRTH`; they join the free `StatPoints`
   pool and are spent through the normal Allocate path (`src/server/GachaService.luau:189-198`, `:850`).
6. **Load.** `RebirthLevel` is saved; a bad value loads as 0 (`src/server/RebirthService.luau:48-55`,
   `src/shared/RebirthConfig.luau:21-26`). Saved `Level` / `XP` from old saves are never read (DD 4.14).

## Player list

- `leaderstats.Rebirth` (IntValue) mirrors `RebirthLevel` and sits after Money in the Roblox player list (owner
  2026-10-27 per `Scenarios.luau:3329`). It waits for Money so the order holds and follows the attribute, so admin
  commands and loads update it (`src/server/RebirthService.luau:28-46`).
- This is the player list, not a plaza leaderboard (those are removed, DD 4.16).

## Panel

- Opens from the Rebirth HUD tile on its REBIRTH tab; the header has REBIRTH and STATS tabs (DD 4.40 line 567:
  "Stats has no HUD tile. It is a category of the Rebirth panel ... The free stat point badge shows on the Rebirth tile
  and on the STATS tab."). Code: `src/client/RollToast/RacerUiController.luau:481-538`.
- Layout nodes come from `ui/specs/RacerRebirth.ui.json`; the controller only binds values
  (`src/client/UiTest/UiSpec.luau:283-287`). Sections, top down: Header, Warning, Rewards, Requirements, REBIRTH button
  (`src/client/UiTest/UiSpec.luau:483-552`). Look: DD 4.46 (ink and vermilion headings on paper).
- Phones (viewport height <= 500; UI fix pass, **lead 2026-12-08, layout proposed**): the same sections in two columns
  so nothing scrolls (the earlier phone scroll list was also a lead layout). Under the Warning, the left column holds
  NEXT REBIRTH and its three rewards as one-line rows (each holds 13 px text with 6 px to spare, DD 4.42); the right
  column holds Requirements with the REBIRTH button under it, or beside it when the panel is too short to stack them.
  Content, order of reading and behaviour are unchanged. Code: `src/client/RollToast/RacerUiController.luau` Rebirth
  layout, `if g.Phone then` (about `:1844-1867`); model `src/client/UiTest/UiResponsive.luau` Rebirth row. Tests:
  `ui_fix_rebirth_clip`, `ui_layout` (`text_clear_of_buttons_rebirth_open_*`).
- Warning: "Rebirth resets your Money (Robux purchases stay)" (`src/client/RollToast/RacerUiController.luau:469`).
- NEXT REBIRTH shows three tiles, each with an icon (DD 4.14 lines 209-211: "Luck and speed show the total after the
  next rebirth; the stat point tile shows the points that rebirth gives"):
  - Luck: "x<total> Luck" from `NextMultiplier(level)` = the luck total of level + 1 (x1.5 at level 0).
  - Speed: "+<n>% Speed" from `SpeedBonus(level + 1)` (+5% at level 0, +100% at 19), with the speed icon.
  - Stat point: "+1 Stat Point".
  Code: `src/client/RollToast/RacerUiController.luau:588-591`, `:580-585`; spec `src/client/UiTest/UiSpec.luau:534-544`.
- Requirements: a bar filled by Money / required, text "$money / $required"; at level 20 "MAX REBIRTH" and a full bar
  (`src/client/RollToast/RacerUiController.luau:589-598`).
  Fill colour: vermilion, met or not (the current rule; owner 2026-12-08, picked "Merge as built (Recommended)", which keeps
  `UiTheme.Rebirth.MetFillGreen` off). The lead's green-when-met proposal (`docs/OWNER_QUESTIONS.md` "2026-12-08 UI fix
  pass") stays built behind that flag, off; turning it on needs the owner (`src/client/RollToast/RacerUiController.luau`, `paintRebirthFill`).
- Button: REBIRTH, active only when the server's rule (Rules item 1) holds on the shown numbers; "MAX" at level 20.
  It only asks; a success plays the rebirth moment (DD 4.33) (`src/client/RollToast/RacerUiController.luau:599-629`).
- Footer: "REBIRTH LEVEL n" on its lacquer plate, which fits the text at any UIScale (`docs/HUD_LAYOUT_SPEC.md` "Footer
  plates", Studio check `ui_fix_footer_plate` at levels 9, 10, 20) (`RacerUiController.luau` `refreshRebirth`, `footerLine`).

## Where the rebirth level gates other things (for reference; rules live in their sections)

- Rebirth 1: Summon and Bosses buttons, the plaza SIDEKICKS sign and the Bag's Sidekicks and Relics tabs show (DD 4.36
  line 438). Rebirth 2: the Sidekick vendor and its free summon (DD 4.36 line 440).
- World 2 opening rule: World 1 Track 10 beaten and rebirth >= 5 (DD 4.47 line 862).

## Open

- `src/shared/RebirthConfig.luau:19` marks `POINTS_PER_REBIRTH = 1` "placeholder, owner 2026-10-15", and
  `Phase2Tests.luau:921` calls it a placeholder. DD 4.14 (line 209) says "+1 stat point" with no marker, so it is fixed.
  The value matches; only the marker differs. No ruling id.
- The luck totals table is on the DD list "Not changed, waiting on the owner" ("rebirth luck table", change log
  2026-11-20 entry, line 1346), while DD 4.14 (line 219) says "the luck totals table is unchanged". The code keeps the rev. 4 table. No
  ruling id.
- No DD rule for refusing a rebirth while Auto race is on ("Stop Auto before rebirthing",
  `src/server/RebirthService.luau:88-90`), or for refusing it when the save failed to load (`:82-84`; other services
  let a failed-load session play unsaved). Both are shipped behaviour, **proposed**. No ruling id.
- Fixed (commit b6ccdac5): "Travelling" (W2-02) is in UiSpec's allowed button replies
  (`src/client/UiTest/UiSpec.luau:578`); `tools/lune/reply_format_check` checks every RebirthService reply is listed
  (`rebirth_replies_in_button_replies`), and the Studio check `rebirth_travelling_reply_readable` reads the label.
- Fixed (commit b6ccdac5): with exact Money LIVE the rebirth compares the exact balance with the exact requirement
  (`src/server/RebirthService.luau:61-74`; `docs/BIG_MONEY_DESIGN.md` D7), so from rebirth 16 a balance $1 short is
  refused; check `rebirth_exact_past_2_53_short_by_1_refused` (`src/server/ServerTest/Phase2Tests.luau`).
