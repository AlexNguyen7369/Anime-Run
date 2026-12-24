# Race Progress Map

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/client/RaceProgressMap.luau`, `src/client/UiTest/UiRaceProgressMap.luau`,
`src/client/UiTest/UiSpec.luau` (`UiSpec.RaceMapLook`), `src/server/ServerTest/RaceProgressTests.luau`.

The map is carried over from IVS (car -> character: "the car" in old comments is the player's runner). It is the small
heading-up route view shown at the top right while the player races a track against its NPC rival (DD 3, "One NPC
rival per track"). It is display only: the server decides the race result, the times and the personal bests (DD 3,
"Server decides every number that matters; the client only displays").

## 1. Parts

| Part | Code | Role |
|---|---|---|
| Route maths | `src/shared/RaceProgressMap.luau` | Pure functions: route build, progress, point, view projection, status, time format |
| Map view | `src/client/RaceProgressMap.luau` | Draws the route, YOU and the rival on the HUD's `RaceMap` card |
| Card layout | `src/client/RollToast/Ui/RacerHud.luau:139-145`, `:232-238` | Generated frame `RaceMap` and its `RaceMapCanvas` |
| Attach | `src/client/RollToast/RacerUiController.luau:51` | `require(client.RaceProgressMap).Attach(hud)` |
| Personal bests | `src/server/RaceTimeService.luau` | Server-owned best time per track, saved by `PlayerData` |

`NpcRacerView` (loser screen) also uses `RaceProgressMap.FormatTime` for its time lines
(`src/client/NpcRacerView.client.luau:341-344`).

## 2. Progress

- Progress is the distance along the route in 3D, as a share of the route's 3D length. X / Z is used only to draw
  (`src/shared/RaceProgressMap.luau:2`, `:5-26`). A hill counts its slope length.
- `Progress(route, position, previous, maxAdvanceStuds)` projects the runner onto the nearest route segment inside a
  forward window that starts at the previous progress, so progress never goes back and a loop or bridge that passes the
  same X / Z twice is read on the right deck (`:28-55`). Default window: the larger of 32 studs and 4% of the route
  (**proposed**, `:34`).
- The view feeds the window from the runner's last frame step x 2 + 32 studs for YOU (`src/client/RaceProgressMap.luau:455-460`)
  and from the rival's speed x frame time x 1.1 + 32 studs for the rival (`:468`) (**proposed**).
- YOU follows the player's lane (`TrackBuilder.LANE_OFFSET`); the rival follows `NpcRacer.LanePath` and its speed
  profile from the server's `Start` event (`src/client/RaceProgressMap.luau:55-78`, `:351`, `:467`). The rival's pose is
  computed on the client from the server's start time and speed (DD 3, "client-side only").

## 3. Look (owner 2026-10-27)

The look below is the one the code cites as the owner's 2026-10-27 pick; the design doc has no line for it. Every size
and colour is **proposed**.

- Heading-up tactical view: the runner stays at the centre and the route turns under it
  (`src/shared/RaceProgressMap.luau:93-112`; `src/client/RaceProgressMap.luau:470`). The view shows 260 studs over the
  whole canvas height (130 studs from the centre to the top or bottom edge); the width follows the canvas aspect so the
  route is never stretched (`VIEW_SPAN`, `src/client/RaceProgressMap.luau:27`; `ViewPoint`'s `verticalSpan`,
  `src/shared/RaceProgressMap.luau:96-112`). (Amended to the code by the owner 2026-12-24, "go ahead with your rulings to the questions"; was "260 studs from
  the centre to the top or bottom edge".)
- Only the current track's route is drawn, as three `Path2D` lines (`:371-379`). The drawn route is the road's centre
  line (`Route = lane(0)`, `src/client/RaceProgressMap.luau:72`), while YOU runs the player's right lane beside it
  (`PlayerRoute`, `TrackBuilder.LANE_OFFSET` 10 studs, `:73`), so the YOU marker sits a few px beside the line
  (owner 2026-12-24, "go ahead with your rulings to the questions": keep the road centre line):

| Line | Colour | Thickness | Meaning |
|---|---|---|---|
| `RouteOutline` | `UiTheme.Outline` | 12 | whole visible stretch |
| `RouteDriven` | violet (164, 107, 255) | 6 | behind the player |
| `RouteAhead` | cyan (61, 224, 255) | 6 | ahead of the player |

- The lines split exactly at the player's progress on the drawn route (the point at the player's progress share along
  the centre line, not the point nearest YOU) (`:223-265`). `Path2D` holds at most 100 control points, so the
  visible run is thinned to 99 points per line plus the split point (`:249-250`). The lines are redrawn only when the
  view moves more than 1.5 px or turns more than 1.5 degrees, or the canvas resizes (`REBUILD_PX`, `REBUILD_COS`,
  `:29`, `:31`, `:268-284`).
- The route fades out at all four canvas edges: two nested `CanvasGroup`s (`RouteFade`, `RouteFadeY`) with a
  `UIGradient` clear at 0-12% and 88-100% (`:108-119`, `:359-370`). Segments more than 15% of the view outside the canvas
  are dropped (`VIEW_MARGIN`, `:28`, `:232-245`). The canvas clips (`:139`).
- Markers (`:184-207`, `:380-433`):

| Marker | Look |
|---|---|
| `YouDot` | 22 px circle, the player's headshot (48 x 48 thumbnail), white halo, caption "YOU", a "▲" heading chevron above it |
| `NpcDot` | 18 px circle in `Palette.Behind` with "◆", caption = the rival's `NpcConfig` label in upper case, "track01_NPC" read as "T1 NPC", cut to 10 characters (`:37-41`) |
| `Start` | "START" pill, 52 x 20 |
| `Finish` | 24 x 24 checkered tile, 3 x 3 squares |

- An off-screen rival is clamped to the edge, 7% in from it, so it stays visible (`src/shared/RaceProgressMap.luau:114-129`;
  `src/client/RaceProgressMap.luau:472`).
- Text uses the one theme (FredokaOne, dark outline 1.5; `HUD_LAYOUT_SPEC` section 8): `src/client/RaceProgressMap.luau:98-106`,
  `:158-170`. The card itself is transparent: no fill, shadow or stroke; each text line except the status sits on its
  own dark plate at 0.45 transparency (`MAP_PLATE`, `:30`, `:161-167`). The status is a pill (`:146-156`, `:292-312`).
- Text lines: title `TRACK <n> · <BIOME NAME>` (the biome's `DisplayName`, as the enemy showdown shows; `:69`, `:77`),
  `TIME mm:ss.cc`, `PB mm:ss.cc` or `PB --` (`:435-438`).
- The card ignores input: every part is `Active = false`, `Selectable = false` (`:85-96`, `:138`, `:171-175`).

## 4. Status and time

- Status word: `EVEN` while the two progress shares are within 1% of each other, else `AHEAD` or `BEHIND`
  (`src/shared/RaceProgressMap.luau:131-134`; the 1% is **proposed**).
- When not even, the status adds the gap in seconds with one decimal: the rival's time at the player's progress against
  the player's clock, e.g. `AHEAD 1.4s` (`src/client/RaceProgressMap.luau:476-483`; `TimeAt`,
  `src/shared/RaceProgressMap.luau:136-151`). Presentation only.
- Pill colour: `Palette.Ahead` for AHEAD, `Palette.Behind` for BEHIND, `Palette.Muted` for EVEN
  (`src/client/RaceProgressMap.luau:304-306`).
- A lead change (AHEAD to BEHIND or back, a tie in between kept) plays the `EnemyPass` feedback on the pill, with sound
  only when the player takes the lead (`:291-302`; `docs/UI_FEEDBACK_SPEC.md`).
- Time format: `mm:ss.cc`, centiseconds floored (`src/shared/RaceProgressMap.luau:153-156`). The clock is server time
  minus the race's `ServerStart` (`src/client/RaceProgressMap.luau:573`).

## 5. Place on screen

- `RaceMap` is 360 x 260 with its canvas 340 x 196 at (10, 44) (`src/client/RollToast/Ui/RacerHud.luau:139-145`,
  `:232-238`) (**proposed**).
- Each frame the map is placed in the right lane (`fit`, `src/client/RaceProgressMap.luau:491-552`; HUD_LAYOUT_SPEC 5
  "Run lane", UI fix pass 2026-12-08; all **proposed**), its top-right corner fixed (`AnchorPoint` (1, 0)):
  - Right edge: 20 px from the screen's right edge (10 at viewport height 500 or less), and 8 px (`LANE_GAP`) left of
    `HudChrome`'s right column (`ShopColumn`) when it shows.
  - Top: 8 px under the World label (`WorldHud/WorldLabel`) when it shows, else 8 px under the top-right pills
    (`HudChrome/TopRight`), else 68 px from the top (64 at viewport height 500 or less).
  - The lane ends at the screen's centre third on the left (the runner) and 8 px above the Turbo bar below. Where the
    lane is smaller than the card, the card scales down (its `UIScale` = Ui/RacerHud's zoom, phones height / 390 clamped
    0.85-1.15, desktop height / 720 clamped 0.6-1.4, times the lane's share, never under `LANE_MIN_SCALE` 0.4), placed
    in whole px rounded inwards.
  - The map has a fixed spot in the lane and never pushes HUD entries (`:548-551`).
  (Amended to the code by the owner 2026-12-24, "go ahead with your rulings to the questions"; was "anchored top right, 68 px from the top ... keeps 8 px left of
  the column", with no World label, pills, centre-third, Turbo or scaling rules.)
- The World label sits right of the map, above the right column (`src/client/WorldHud.client.luau:3-5`; DD 4.47).

## 6. When it shows

- Hidden until a `Start` event of the `NpcRace` remote for a known track with a valid `ServerStart` and a positive
  `Speed` (`src/client/RaceProgressMap.luau:330-346`). Any other event type (duel events included) never shows it.
- On `Start` it clears the old route, draws the new track and fades in over 0.25 s (`FADE_IN`, `:34`, `:314-328`);
  under reduced motion (`UiMotion.Reduced()`) it appears at once (DD 4.20).
- On `Result`, `Reset` or `Stop` it hides and empties at once, with no exit animation (`:334-341`;
  `HUD_LAYOUT_SPEC` section 10).
- While shown, it is visible only when the racer HUD is enabled and the roll showcase (`RollShowcase`) is not open
  (`:286-289`).
- The headshot loads in its own thread so a slow thumbnail never delays a draw (`:577-594`).

## 7. Personal bests

- A best time is kept per track, per player, by the server only (`src/server/RaceTimeService.luau`). Only a won race
  records a time, and only when it beats the old one (`src/server/RaceService.luau:546-551`;
  `src/server/RaceTimeService.luau:68-80`). A lost race, a stop, a track jump, a finish while `Travelling` (World 2
  freeze) and a finish with no NPC record nothing (`src/server/RaceService.luau:540-551`; RaceProgressTests
  "incomplete_stop_no_pb", "jump_no_pb", "non_npc_finish_no_pb").
- Valid time: a finite number above 0 on a track of `TrackRegistry.Chain()`; keys are track numbers as strings
  (`src/server/RaceTimeService.luau:12-22`).
- The `Start` event carries only this player's best for that track (nil during a relay; (owner 2026-12-24, "go ahead with your rulings to the questions"))
  (`BestTime`; `src/server/RaceService.luau:507`); the
  `Result` event carries `BestTime` and `NewBest` (`:614-624`).
- Saved as `RaceBestTimes` (DD 7 "Save"); World 2 keeps its own under `Worlds.W2` (DD 4.47 line 865). Unknown track
  keys of another build with a real time are kept on save (`src/server/PlayerData.luau:516-536`; DD 7 "Unknown ids are
  kept").
- Published read-only as player attributes `RaceBest<track>` (`src/server/RaceTimeService.luau:24-28`). DD 4.29
  (lines 387-389): "No new saved data: it reads `BestTrack` and the race best times, published read-only as player
  attributes `RaceBest<track>`, which other players can read (owner, same day)."

## 8. Tests

- `race_progress_map` (`src/server/ServerTest/RaceProgressTests.luau:418`): geometry (3D length, bridges, loops,
  monotonic window, aspect-preserving `Normalized`, `ViewPoint`, edge clamp, status 1%, time format, `TimeAt`),
  records (win-only, faster only, per player, per track) and persistence (old saves load, atomic save, round trip).
- `ui_race_progress_map` (`src/client/UiTest/UiRaceProgressMap.luau`): look per `UiSpec.RaceMapLook`
  (`src/client/UiTest/UiSpec.luau:4703-4713`), show / hide rules, PB text, status pill, showcase and HUD hiding,
  clean-up. Run in both worlds through the UI harness (L20b). Where the place's chain has no hill (World 2), the hill
  checks use World 1's `Hill` track on a second fresh HUD, fed through `Attach`'s test-only `Entries` option.

## Open

- `src/server/ServerTest/RaceProgressTests.luau:2-3` calls the best times "private win-only PBs" and cites
  `docs/SAVE_SPEC.md` "VERSION 11". DD 4.29: best times are "published read-only as player attributes
  `RaceBest<track>`, which other players can read"; DD 7: the save is "VERSION 19". The code behaves as the DD says
  (attributes on the player, `src/server/RaceTimeService.luau:24-28`); only the test comment is stale. No ruling id.
- The look is cited as "owner 2026-10-27" but has no DD line. Owner to confirm the look and its numbers, or leave them
  **proposed**.
