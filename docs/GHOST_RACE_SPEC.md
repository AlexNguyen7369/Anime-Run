# Ghost Race Spec

Rule source: `docs/GAME_DESIGN_REQUIREMENTS.md` section 4.54 (owner 2026-12-16, "implement all", recommendation 3 as
recommended). Every value below marked **proposed** is tunable; the rest is the rule.

## 1. What it is
- On an NPC track the player has already won, a see-through copy of the player's active runner (the ghost) runs the
  track at the pace of the player's saved best time on that track.
- "Already won" = the player has a best time for that track. Best times are recorded only on a win
  (`Server/RaceTimeService.Record`, called from `Server/RaceService` `finishRace` on a win), saved as `RaceBestTimes`
  (PlayerData VERSION 11). No new saved key, no new remote.
- Client only, like the NPC rival (design doc section 3): the ghost is created in the owning client's Workspace, other
  players never see it, and it never changes a result, a payout or any server number.

## 2. Data
- The server already sends what the ghost needs on `Remotes.NpcRace` to the owning player:
  - `Start` event: `Track`, `ServerStart` (server clock at the track's start), `BestTime` (the best time before this
    race, or nil when the track was never won).
  - `Result` event: `Result` ("Win" / "Lose"), `PlayerTime`, `BestTime`, `NewBest` (the server decided the finish set a
    new best).
- No `BestTime` (nil, not a positive finite number) = no ghost.
- `Start` is only sent for NPC races. Duel runs (`docs/DUEL_SPEC.md`) and boss event runs (4.37) race no NPC and send no
  `Start`, so they never get a ghost. The client also refuses a ghost while the player attribute `DuelActive` or
  `BossEvent` is true. Relay runs (4.57, `docs/RELAY_SPEC.md`) send no `BestTime` on `Start`, `NewBest = false` on
  `Result` and never write `RaceBestTimes` (`RaceService.NewRun`'s `options.Relay`; tested in `Scenarios.relay`), so
  they never get a ghost.

## 3. Pace and path
- Rail: the player's own lane, `TrackBuilder.RacePath(layout, LANE_OFFSET)` placed at the track's chain origin
  (`NpcRacer.LanePath(entry, TrackBuilder.LANE_OFFSET)`), the same right-hand lane the player's runner runs
  (**proposed**; 4.54 names no lane).
- Pace: even along the lane. `t` seconds after `ServerStart` the ghost is at distance `Length x t / BestTime`, so it
  reaches the finish exactly `BestTime` seconds after the start (**proposed**: an even pace, not a replay of the best
  run). After the finish it stands at the finish line until the next `Start`, `Reset` or `Stop` (**proposed**).
- Code: `Shared/GhostRace` (pure maths: `ShouldShow`, `Profile`, `Fraction`, `IsNewBest`), posed with
  `NpcRacer.PoseAt` and `Client/RunnerVisual.Pose` like the NPC (reuses the NPC's rail-follow code).

## 4. Look
- A clone of the player's visible runner (`VisibleRunner` copy, `Client/RunnerView`), taken at the track's `Start`.
- Every part at transparency 0.6 (**proposed**, `GhostRace.TRANSPARENCY`): a part already more see-through keeps its
  own value. No aura, no trail: every ParticleEmitter, Trail, Beam, BillboardGui, Light and the run-style accent is
  removed (**proposed**). No collision, no touch, no query.
- Named `Ghost_<UserId>`, attribute `IsGhost = true`, parented to Workspace on this client only.
- No name label and no indicator arrow (**proposed**; the NPC keeps its own, design doc 4.26).

## 5. When it shows and goes
- Shown at a `Start` event when `GhostRace.ShouldShow` is true: a positive `BestTime`, the Ghost setting on, not in a
  duel or boss event.
- Removed at the next `Start` (a new track builds its own ghost), at `Reset` (a loss), at `Stop`, when the setting is
  turned off (at once, mid-race), and when the player enters a duel or boss event (**proposed**, except that 4.54 rules
  it out of duels and boss events).
- Turning the setting back on mid-race does not bring the ghost back until the next track's `Start` (**proposed**).

## 6. NEW BEST toast
- On a `Result` event with `Result = "Win"` and `NewBest = true` for a track that had a best time at its `Start`
  (`GhostRace.IsNewBest(result, priorBest)`), the client shows a short toast "NEW BEST" (**proposed** text) with the new
  time, e.g. "NEW BEST 0:12.34" (the time after the words is **proposed**). The first win of a track sets a best time but beats none, so it shows no toast.
- The server decides the best time (`RaceTimeService.Record`); the client only shows the event's values.
- Toast (all **proposed**): ScreenGui `GhostToast` (DisplayOrder 5, under panels), one TextLabel `Toast` 340 x 44 px,
  top centre 150 px down (under the race bar), gold, 2.0 s then hidden; UiTheme font and stroke; pops with
  `UiMotion.Pop` (reduced effects: no pop).
  Shown whether or not the Ghost setting is on (it is about the time, not the ghost) (**proposed**).

## 7. Setting
- Settings row GHOST, ON / OFF pill like the other rows, below TRACK CAMERA; the panel keeps its size and fits one more
  row (`SETTINGS_KEYS` gains "Ghost") (row place, upper-case label and panel size **proposed**).
- Stored as the LocalPlayer attribute `GhostRace`, session-local like `TrackCamera` (4.12) and `TopDownView` (not
  saved). Unset = ON (default ON, **proposed**).

## 8. Tests
- Offline (`Scenarios.ghost_race`, `Server/ServerTest/GhostRaceTests`): pace maths (finish at exactly BestTime, half
  way at half the time, clamped before 0 and after the finish), `ShouldShow` false without a best time, with a bad
  best time, with the setting off, in a duel or boss event; the server's `Start` carries the saved best and `Result`
  carries `NewBest`; a duel run and a boss event run send no `Start`; `IsNewBest` false on a first win and on a loss.
- Studio UI (`ui_ghost_race`, `Client/UiTest/UiGhostRace`): a fake `Start` with a best time builds `Ghost_<UserId>` in
  Workspace with every visible part at transparency >= 0.6 and no ParticleEmitter / Trail / Beam; no best time, no
  ghost; the GHOST toggle off removes it and the next `Start` builds none; the `NewBest` result shows the
  `GhostToast` text; click rows `ghost_off` / `ghost_on` flip the attribute and the label.
