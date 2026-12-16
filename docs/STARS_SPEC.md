# Copies stars

Written 2026-12-16 from design doc 4.53 (owner 2026-12-16, picked "Stamina stars, keep copies (Recommended)"; change log
line of 2026-12-16). The design doc (`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Every number and look added here is **proposed** unless the rule states it.

Code: `Shared/StarConfig` (thresholds, multi, texts), `Shared/StaminaConfig.Seconds` (applies it),
`Server/GachaService.CopyStars` (the server's count). Client: `Client/StarBadge` (the drawn stars) on the Index card
(`RollToast/RacerUiController` refreshIndex), the roster card (`Client/RosterCard`: Backpack Characters tab and the Team
panel roster), the Team altar nameplate (`Client/TeamUi`) and the Backpack Details line (`Client/BackpackUi`
characterFacts). Tests: `Server/ServerTest/StarsTests.luau` `stars` (server, offline, both worlds) and `stars_ui`
(texts, offline); Studio UI scenario `ui_stars` (`Client/UiTest/UiStars.luau`, drawn stars).

## 1. Rule (DD 4.53)

- Every character has a star level 0-5 from its saved `Copies` count (the duplicates after the first, as saved; no new
  saved key). Copies are counted, never spent by stars: selling and mass selling lower `Copies` (auto-sell, design doc 4.41, only stops a new copy being added) and the
  star level follows.
- Thresholds: 5 / 15 / 40 / 100 / 250 Copies for stars 1-5 (**proposed**, `StarConfig.THRESHOLDS`).
- Each star: +5% Stamina for that character (**proposed**, `StarConfig.STAMINA_PER_STAR`; 5 stars = +25%). It multiplies
  the character's base Stamina before the other stamina sources (4.6, 4.7), which stack as they do now.
- Stamina only: never cruise speed (4.13), Luck, Money or Gems. The server decides.

## 2. Server

- `StarConfig.StarLevel(copies)`: the highest star whose threshold `copies` reaches; 0 for nil, NaN, negative or
  non-number; whole copies only (floored). `StarConfig.StaminaMulti(stars)` = `1 + 0.05 x stars`, stars clamped 0-5.
- `GachaService.CopyStars(player, id)` = `StarLevel(GachaService.Copies(player, id))`: 0 for a character not owned, an
  NPC or a non-player.
- Formula (`docs/TEAM_AND_STAMINA_SPEC.md` "Stamina"): `Base x StarMulti(stars)` replaces `Base`; every later factor is
  unchanged. `StaminaConfig.Seconds(spec, multi, stars)` takes the stars as its third argument (nil = 0 stars, so every
  caller without a player is unchanged).
- The three server readers pass `GachaService.CopyStars(player, id)`: the run's stamina snapshot
  (`RaceService` snapshotStamina, NPC races and boss events), the Team row (`GachaService.RefreshTeam`,
  `TeamStamina<n>`) and the boss team row (`BossEventService` publishTeam, `BossTeamStamina<n>`).
- A run reads the stars once, at its start, like every other stamina source: a sale during a run changes the next run.
- When a write to `Copies` changes the star level of a Team member (a duplicate roll, a sale, a mass sale, a World 2
  Awakening), the server refreshes the Team row (`TeamStamina<n>`) at once.
- World 2 Awakening (4.47) still spends Copies. **Open question (owner, asked 2026-12-16)**: 4.53 names only selling as
  lowering Copies; whether Awakening's spend may lower the Copies star level is not in the design doc.
  As built until the owner answers: the star level is read from the Copies left (rule 1, "worked out from its saved
  Copies"), so an Awakening can lower it; Awakening stars (`Stars` attribute, World 2) and Copies stars stack. The test
  `w2_awaken_drops_copy_star` pins this reading and changes with the owner's answer.

## 3. Display (all **proposed**)

- Stars: a row of 1-5 small gold "★" (`UiTheme.Palette.Unbanked` gold; dark outline at 16 px or more on screen, none
  below: design doc 4.42 "no outline under 16 px") named `CopyStars`, attribute `CopyStars` = the count; no row at 0
  stars. The client reads the replicated `GachaData.<id>.Copies` and counts the stars with `StarConfig.StarLevel`
  (display only; the server's numbers decide the Stamina).
  - Index card: top-left under the card's top edge, owned cards only (an undiscovered card shows none).
  - Roster card (Backpack Characters tab): bottom-left, on the cruise line, left of the cruise; the row is as wide as
    the card allows (smaller, never under 13 px on screen, to keep five stars inside the card).
  - Every row is just wide enough for the stars it shows, plus room for the outline only when there is one.
  - Team altar nameplate: centred just under the plate (the plate face has no room beside the rarity: the gear icons
    fill its right side).
- Details (the Backpack card's hover / tap hint): the facts line, then `Stars: N (+X% Stamina)` and the Copies needed
  for the next star: `· K more Copies to 3★` (`· 1 more Copy to 3★` for one), or `· max` at 5 stars
  (`StarConfig.DetailsText(copies)`). At 0 stars: `Stars: 0 (+0% Stamina) · K more Copies to 1★`.
- Redraw: the Index and the open Team page redraw when a Copies change moves a card's stars; the Backpack Characters
  view already redraws on every Copies change.
- The Stamina seconds in Details stay the base seconds (as today), and so does the roster cards' Stamina sort
  (**proposed**); the Team row shows the server's seconds with stars.

## 4. Tests

- Server `stars` (both worlds): thresholds incl. 0, 4, 5, 14, 15, 249, 250, 1000; bad input; multi 0 and 5 stars; a
  Team row with 5 Copies equals `Seconds(spec, multi) x 1.05`; 250 and 1000 Copies give exactly x1.25; selling down to 4
  drops the star and the Team row; mass sell drops it; cruise and Luck are the same at 0 and 250 Copies; an NPC / no
  player has no stars; the run snapshot (`RunSeconds1`) carries the stars.
- Offline `stars_ui`: `StarConfig.DetailsText` at 0, 4, 5, 249, 250 Copies; `StarConfig.Glyphs`.
- Studio `ui_stars` (lead runs): an owned character set locally to 0 / 4 / 5 / 40 / 250 Copies shows 0 / 0 / 1 / 3 / 5
  stars on its Index card, Backpack card (Characters view) and Team altar nameplate, none on an undiscovered Index card,
  text >= 13 px, fitting, inside the card; Copies are put back after. The Details hint shows on hover / tap only, which a
  LocalScript can not drive: its text is judged by `stars_ui`, its look by a screenshot.
