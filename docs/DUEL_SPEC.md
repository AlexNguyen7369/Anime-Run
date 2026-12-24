# Duels (player vs player)

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/shared/DuelConfig.luau`, `src/server/DuelService.luau`, `src/server/RaceService.luau`,
`src/server/RunnerService.luau`, `src/server/Main.server.luau`, `src/client/DuelUi.client.luau`,
`src/server/ServerTest/DuelTests.luau`, `src/server/ServerTest/Scenarios.luau`, `src/client/UiTest/UiDuel.luau`,
`src/client/UiTest/UiSpec.luau`, `src/client/UiTest/UiScenarios.luau`.

Design doc rules (DD 4.49, lines 1027-1037; owner 2026-11-30, approved as recommended):

> - Duel numbers are the shipped `DuelConfig` values (no stake; request cooldown 10 s, track pick 15 s, invite 15 s,
>   countdown 3 s, race timeout 180 s; **placeholders**), to be written into `docs/DUEL_SPEC.md` from the code for
>   review (ECON-13)
> - While a requester picks a track, only the requester is busy: the target stays free for other requests and is held
>   only once the invite is sent (S-08)
> - Closing the track picker without a pick (X, Escape or another panel) cancels the request at once (U05)
> - A forfeit before the release (leaving, Stop or Auto off before or during the countdown) ends the duel with no win
>   for anyone; a forfeit after the release still gives the other player the win (S-09)

Two more owner rulings, DD 4.49, lines 1033-1034 (owner 2026-11-30):

> (a) A pick whose target is already held by another duel cancels the request with "Busy".
> (b) A target who leaves while being picked cancels the request quietly: the picker closes, with no message.

Other DD lines that touch duels:
- DD 4.35, lines 433-434: "Duels, exhaustion, a losing finish and daily login pay none" (no Gems).
- DD 4.37, line 480: "A player in a duel can teleport in (owner 2026-11-05)."
- DD 4.3, line 92: the Auto restart after a soft end happens "unless the player, a duel or an event changed the state
  first (owner 2026-11-20)".
- DD 4.33, line 421: "panels close on outside click (Duel excluded)".
- DD 7, line 1247: `DuelWins` is a saved field.
- DD 7, line 1280: "the idle duel tick allocates at most 16 KB per 10,000 ticks".
- Change log 2026-10-30 (line 1471): "instant start is solo only, duels keep the countdown hold."

IVS name carried over: the save key and attribute names are unchanged (`DuelWins`, `AutoRacing`); a "runner" is the
character model that IVS called the car.

## 1. Rules

1. **Request.** Player A requests a duel against player B with the "Duel" prompt on B's on-foot avatar
   (`src/server/DuelService.luau:365-387`). The request is refused, and nothing changes, when
   (`src/server/DuelService.luau:155-176`):
   - A is B: `Self`;
   - either player is in a relay (`RelayState` set, lobby or run; design doc 4.57 "never mix"): `Busy`
     (`src/server/DuelService.luau:159-162`);
   - either save is not loaded (or failed), or either player is frozen by a world trip (`Travelling`): `NotLoaded`
     (`src/server/DuelService.luau:87-93`);
   - either player is not on foot (dead, auto racing, or `RaceEvent` not `Off`): `NotOnFoot`
     (`src/server/DuelService.luau:95-102`);
   - A is in a duel, or B is held or picking a request of their own: `Busy`
     (`src/server/DuelService.luau:169-172`). A target that someone else is still picking for is not busy (S-08);
   - A's last accepted request is less than `REQUEST_COOLDOWN` ago: `Cooldown`.
   A refused prompt tells A why (`src/server/DuelService.luau:381-385`).
2. **Track pick.** An accepted request makes A busy (B is not held) and asks A at once to pick a track (`PickTrack`,
   with B's name and the list, `src/server/DuelService.luau:177-181`). The list is Track 1 up to the lower of both
   players' unlocked tracks; a player's unlocked track is `BestTrack + 1`, at least 1 and at most the route's track
   count (`src/server/DuelService.luau:55-69`). A pick outside a freshly computed list is refused (`BadTrack`,
   `src/server/DuelService.luau:190-192`). B is not told anything before the pick
   (`src/server/DuelService.luau:120-125`).
   - While A picks, only A is busy; B stays free for other requests (S-08).
   - Closing the picker without a pick (X, Escape or another panel) cancels the request at once (U05): the client
     sends `("Cancel")` and the server ends the request with no message to anyone
     (`src/client/DuelUi.client.luau:175-184`, `src/server/DuelService.luau:206-215`).
   - A pick whose target is already held by another duel cancels the request with "Busy" (ruling a); the code does
     the same when the target is picking a request of their own (`src/server/DuelService.luau:193-197`).
   - If B leaves while A picks, the request is cancelled quietly: A's picker closes, with no message (ruling b). The
     server sends `Cancelled { Reason = "TargetLeft" }` and the client closes the panels with no toast
     (`src/server/DuelService.luau:345-349`, `src/client/DuelUi.client.luau:296-297`, `:383-387`).
   - No pick within `PICK_TIMEOUT` cancels the request (`PickTimeout`, `src/server/DuelService.luau:287-290`).
3. **Invite and answer.** The pick sends B an invite (`Invite`, with A's name and the track,
   `src/server/DuelService.luau:198-202`). From here B is held. B accepts or declines
   (`src/server/DuelService.luau:218-226`). A decline cancels (`Declined`). No answer within `INVITE_TIMEOUT` is a
   decline (`InviteTimeout`, `src/server/DuelService.luau:291-294`). On accept, rule 1's loaded and on-foot checks run
   again; a failure cancels with `NotOnFoot` (`src/server/DuelService.luau:227-236`). A player who joined a relay
   since the request cancels it with `Busy` (`src/server/DuelService.luau:228-231`, design doc 4.57).
4. **Countdown.** On accept both players get `DuelActive` and a runner held at the picked track's start; slot 2
   stands `DUEL_SLOT_GAP` studs to the left (`src/server/DuelService.luau:237-264`,
   `src/server/RunnerService.luau:291-294`, `src/server/RunnerService.luau:319-322`). When both are seated, both get
   `Countdown` with `ServerStart = server time + COUNTDOWN` (`src/server/DuelService.luau:252-261`). `COUNTDOWN`
   after that the server releases both runners in the same step (`src/server/DuelService.luau:273-284`,
   `src/server/DuelService.luau:306-309`).
5. **Race.** A duel run races that one track only: no NPC, no pad pay, no checkpoint, no power-ups; it finishes once
   at the track's finish (`NewRun`'s `Duel` option, `src/server/RaceService.luau:192-193`; the jump to the duel's track,
   `:810-817`; the finish and `OnFinish`, `:1066-1077`; `src/server/ServerTest/PowerUpTests.luau:174-175`). Run time
   never counts a hold (the step's `if not run.Holding`, `src/server/RaceService.luau:975-977`). The first to the finish wins; equal times are a draw; nobody
   finished `RACE_TIMEOUT` after the release is a draw (`src/server/DuelService.luau:310-323`).
6. **Forfeit.** Leaving, Stop or Auto off, death, a respawn or the team tiring is a forfeit
   (`src/server/DuelService.luau:268-271`; a tired duel runner goes back on foot, the exhausted branch's `SetAutoRace(player, false)`,
   `src/server/RaceService.luau:1052-1053`).
   - Before the release (before or during the countdown): the duel ends with no win for anyone (S-09). Nobody gets a
     `Result` or `DuelWins`; the players still there get `Cancelled` with `Left` (the other player left) or `Forfeit`
     (`src/server/DuelService.luau:297-299`, `:130-138`). `Forfeit` shows the default "DUEL CANCELLED" toast.
   - After the release: the other player wins (S-09). Both out at once is a draw (`src/server/DuelService.luau:300-305`).
   - Joining a boss event during the countdown or race is a forfeit (`src/server/BossEventService.luau:855-858`);
     world travel is a leave (`src/server/WorldTravel.luau:51`).
7. **End.** Each player gets `Result` (Win, Lose or Draw, the track, both times); the winner gets `DuelWins + 1`; both
   go back on foot at the walk spawn (`src/server/DuelService.luau:128-152`). No stake: a duel moves no Money and no
   Gems (DD 4.35, lines 433-434). `DuelWins` is saved, clamped to 0 .. `MAX_DUEL_WINS`
   (`src/server/PlayerData.luau:51`, `:302`, `:611`).
8. **Prompt.** Every on-foot avatar carries the server-made `DuelPrompt` (key F, hold 0.5 s, line of sight not
   needed), disabled while its owner auto races (`src/server/DuelService.luau:365-387`, `:428-433`). The client hides
   its own prompt (`src/client/DuelUi.client.luau:345-367`).
9. **Leaving.** A target who leaves while being picked cancels the request quietly: the picker closes, with no
   message (ruling b, DD 4.49:1034, owner 2026-11-30). Any other leave during Picking or Invited cancels with `Left`
   (the leaver is not told); during the countdown it ends the duel with no win, during the race it is a forfeit (rule
   6, S-09) (`src/server/DuelService.luau:344-358`). A world-travel leave keeps the request cooldown
   (`src/server/DuelService.luau:359-362`).

## 2. Numbers

`src/shared/DuelConfig.luau`, pinned by `src/server/ServerTest/DuelTests.luau:40-47`.

| Name | Value | Where | Status |
|---|---|---|---|
| `REQUEST_COOLDOWN` | 10 s between two requests of one player | `src/shared/DuelConfig.luau:5` | **placeholder** (DD 4.49:1028) |
| `PICK_TIMEOUT` | 15 s to pick a track | `src/shared/DuelConfig.luau:6` | **placeholder** (DD 4.49:1028) |
| `INVITE_TIMEOUT` | 15 s to answer; no answer is a decline | `src/shared/DuelConfig.luau:7` | **placeholder** (DD 4.49:1028) |
| `COUNTDOWN` | 3 s hold once both are seated | `src/shared/DuelConfig.luau:8` | **placeholder** (DD 4.49:1029) |
| `RACE_TIMEOUT` | 180 s after the release, then a draw | `src/shared/DuelConfig.luau:9` | **placeholder** (DD 4.49:1029) |
| `PROMPT_DISTANCE` | 10 studs | `src/shared/DuelConfig.luau:10` | **proposed** |
| `REMOTE_INTERVAL` | 0.25 s between two client messages | `src/shared/DuelConfig.luau:11` | **proposed** |
| Prompt hold | 0.5 s | `src/server/DuelService.luau:376` | **proposed** |
| `DUEL_SLOT_GAP` | 8 studs between the held runners | `src/server/RunnerService.luau:70` | **proposed** |
| `MAX_DUEL_WINS` | 1e9 (save clamp) | `src/server/PlayerData.luau:51` | **proposed** |
| Client invite fallback close | `INVITE_TIMEOUT` + 1 s | `src/client/DuelUi.client.luau:241` | **proposed** |
| Result / cancel toast | 3 s | `src/client/DuelUi.client.luau:320` | **proposed** |
| Stake | none | `src/shared/DuelConfig.luau:2` | fixed (DD 4.49:1028 "no stake") |

Performance (DD 7, line 1280, fixed): the idle duel tick allocates at most 16 KB per 10,000 ticks.

## 3. Implementation

- `Shared/DuelConfig`: the numbers of section 2.
- `Server/DuelService` (`src/server/DuelService.luau`): one table per pair; phases
  `Picking` -> `Invited` -> `Countdown` -> `Racing` (`:7-8`). While picking only A is in `duelOf`; B is added at the
  pick (`:179`, `:201`). API: `Start`, `Request`, `Pick`, `Cancel`, `Respond`, `StateOf`, `Unlocked`, `Choices`,
  `Tick`, `PlayerLeft`; test seams `SetClock`, `SetNotify` (`:32-40`). `Tick` runs every Heartbeat (`:440`). Started
  optional from `src/server/Main.server.luau:411`.
- `Remotes.Duel` (RemoteEvent, `src/server/DuelService.luau:400-405`; also made in `src/server/Main.server.luau:24`).
  - Client to server: `("Pick", n)`, `("Respond", boolean)`, `("Cancel")` (U05), at most one message per
    `REMOTE_INTERVAL` (`src/server/DuelService.luau:406-419`).
  - Server to client, one table: `PickTrack { Opponent, Tracks }`, `Invite { Opponent, Track }`,
    `Countdown { Track, ServerStart }`, `Result { Result, Track, Time, OpponentTime }`, `Cancelled { Reason }`.
  - Refusal reasons: `Self`, `NotLoaded`, `NotOnFoot`, `Busy`, `Cooldown`, `NoRequest`, `BadTrack`. Cancel reasons:
    `PickTimeout`, `InviteTimeout`, `Declined`, `NotOnFoot`, `Left`, `Busy` (ruling a), `TargetLeft` (ruling b, quiet)
    and `Forfeit` (S-09, a forfeit before the release).
- `RaceService.NewRun` option `Duel = { Track, OnFinish(run, seconds) }` (`src/server/RaceService.luau:192-193`,
  `local duel`, `:249`): section 1 rule 5.
- `RunnerService.SetAutoRace(player, true, { Track, Slot, OnSeated })` holds the runner at the start
  (`src/server/RunnerService.luau:275-277`, `:430-450`); `RunnerService.ReleaseDuel(player, { Track, OnFinish })`
  starts the run (`src/server/RunnerService.luau:510-518`). A held runner sets `RaceEvent = "Teleporting"`
  (`src/server/RunnerService.luau:319-320`).
- `Client/DuelUi` (`src/client/DuelUi.client.luau`), display only; contract in `src/client/UiTest/UiSpec.luau:3708-3904`.
  - `PickPanel` ("PICK A TRACK", "vs <name>", `Track<n>` buttons "TRACK <n>" three across, X close) and
    `InvitePanel` ("DUEL REQUEST", "<name> challenges you on Track <n>", ACCEPT and DECLINE), both in the DD 4.42
    Index frame with no logo (`:44-127`). Registered with `PanelSwitch` as `DuelPick` and `DuelInvite`; the two are
    never open together (`:172-198`). The picker closing without a pick sends `("Cancel")` (`:175-184`).
  - `Countdown`: 3, 2, 1 from `ServerStart`, then "GO!" for about 1 s (`:248-280`).
  - `Toast` (3 s): "YOU WIN!" (green), "YOU LOSE" (red), "DRAW"; cancel texts: Declined "DUEL DECLINED",
    InviteTimeout "NO ANSWER", PickTimeout "DUEL CANCELLED", Left "OPPONENT LEFT", NotOnFoot "PLAYER IS RACING",
    Busy "PLAYER IS BUSY", Cooldown "WAIT A MOMENT", NotLoaded "PLAYER NOT READY", any other (including `Forfeit`)
    "DUEL CANCELLED"; `TargetLeft` shows no toast (`:282-325`, `:383-390`). Texts are **proposed**. The toast hides
    when a panel opens (`:339-343`).
  - Panels sit in the shared panel band like every other panel (owner 2026-12-21, the lead's recommendation; design
    doc 4.42 "Panel size"; on phones the phone band, docs/UI_SCROLL_SPEC.md "Phone band"): Client/PanelBand.Fit, at
    most the frame's width, centred in the band, the frame's aspect inside it. This replaces "centred, below the Race
    button and above the TURBO bar" (2026-10, checked by ui_layout until 2026-12-21). Text meets the 13 px floor
    (design doc 4.42) at every window (tested at 874x402, 1271x406, 1271x599 and 1920x1080).

## 4. Tests

- `duel` harness scenario: `src/server/ServerTest/DuelTests.luau`, run from `src/server/ServerTest/Scenarios.luau:12907`.
  It covers every refusal of rule 1, the unlock list of rule 2 and an out-of-list pick, both timeouts, decline,
  forfeits by stop, leave and death, winner by finish order, no Money change, `DuelWins` saved and loaded, and the
  runner stability rules (`src/server/ServerTest/DuelTests.luau:2-29`). It needs the live route (Studio).
- UI: `ui_duel` fixtures and the clicks `duel_pick_track`, `duel_pick_close`, `duel_accept`, `duel_decline`, plus the
  panel-switch and Escape clicks that send `("Cancel")` from the picker
  (`src/client/UiTest/UiSpec.luau:3844-3904`, `src/client/UiTest/UiDuel.luau`).
- Audit tests named by the 2026-11-30 rulings: `duel_target_free_before_pick`, `duel_target_second_request_accepted`
  (S-08, `src/server/ServerTest/SecurityAuditTests.luau:648-650`), `duel_held_target_and_target_left` (rulings a and
  b, `:677`), `duel_countdown_forfeit_no_win` (S-09, `:720`), `ui_duel_pick_close_cancels` (U05) and
  `ui_duel_pick_target_left_quiet` (ruling b) (`src/client/UiTest/UiAuditUi.luau:507`, `:584`),
  `duel_tick_idle_no_alloc` (PERF-14, `src/server/ServerTest/PerfAuditTests.luau:141`).

## Open

- Fixed (commit 03ab3d21): S-08. `Request` puts only the requester in `duelOf`; the target is held from the pick on
  (`src/server/DuelService.luau:169-179`, `:201`). DuelTests `busy_target_asked` and `busy_target_asks` now expect
  acceptance; `busy_target_asks_requester` stays `Busy` (`src/server/ServerTest/DuelTests.luau:19-23`, `:792`).
- Fixed (commit 03ab3d21): ruling (a). `Pick` cancels with `Busy` when the target is already in another duel
  (`src/server/DuelService.luau:193-197`); test `duel_held_target_and_target_left` (541d1d3d).
- Fixed (commit 03ab3d21): U05. Closing the picker (X, Escape, another panel) sends `("Cancel")`
  (`src/client/DuelUi.client.luau:175-184`) and `DuelService.Cancel` ends the request at once
  (`src/server/DuelService.luau:206-215`, `:416-417`); `duel_pick_close` now expects the remote
  (`src/client/UiTest/UiSpec.luau:3852-3857`).
- Fixed (commit 117c5c21): ruling (b). A leaving target ends the requests picking for it with the quiet reason
  `TargetLeft` (`src/server/DuelService.luau:345-349`); the client closes the panels with no toast
  (`src/client/DuelUi.client.luau:296-297`, `:383-387`).
- Fixed (commit 03ab3d21): S-09. A forfeit during the countdown ends the duel with no `Result` and no `DuelWins`
  (`src/server/DuelService.luau:297-299`, `:130-138`); `duel_forfeit_leave` now expects no win
  (`src/server/ServerTest/DuelTests.luau:1358-1361`).
- Closed (owner 2026-12-24, "go ahead with your rulings to the questions"): PERF-14, DD 7:1280 "the idle duel tick allocates at most 16 KB per 10,000 ticks".
  `Tick` returns early when there is no duel, before it makes any table (`next(duelOf) == nil`,
  `src/server/DuelService.luau:328-331`, which cites PERF-14); `seen = {}` and `table.clone(duelOf)` run only while a
  duel exists (`:333-334`). Test `duel_tick_idle_no_alloc`.
