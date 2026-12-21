# Duels (player vs player)

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/shared/DuelConfig.luau`, `src/server/DuelService.luau`, `src/server/RaceService.luau`,
`src/server/RunnerService.luau`, `src/server/Main.server.luau`, `src/client/DuelUi.client.luau`,
`src/server/ServerTest/DuelTests.luau`, `src/server/ServerTest/Scenarios.luau`, `src/client/UiTest/UiDuel.luau`,
`src/client/UiTest/UiSpec.luau`, `src/client/UiTest/UiScenarios.luau`.

Design doc rules (DD 4.49, lines 985-995; owner 2026-11-30, approved as recommended):

> - Duel numbers are the shipped `DuelConfig` values (no stake; request cooldown 10 s, track pick 15 s, invite 15 s,
>   countdown 3 s, race timeout 180 s; **placeholders**), to be written into `docs/DUEL_SPEC.md` from the code for
>   review (ECON-13)
> - While a requester picks a track, only the requester is busy: the target stays free for other requests and is held
>   only once the invite is sent (S-08)
> - Closing the track picker without a pick (X, Escape or another panel) cancels the request at once (U05)
> - A forfeit before the release (leaving, Stop or Auto off before or during the countdown) ends the duel with no win
>   for anyone; a forfeit after the release still gives the other player the win (S-09)

Two more owner rulings, DD 4.49, lines 991-992 (owner 2026-11-30):

> (a) A pick whose target is already held by another duel cancels the request with "Busy".
> (b) A target who leaves while being picked cancels the request quietly: the picker closes, with no message.

Other DD lines that touch duels:
- DD 4.35, lines 429-430: "Duels, exhaustion, a losing finish and daily login pay none" (no Gems).
- DD 4.37, line 476: "A player in a duel can teleport in (owner 2026-11-05)."
- DD 4.3, line 92: the Auto restart after a soft end happens "unless the player, a duel or an event changed the state
  first (owner 2026-11-20)".
- DD 4.33, line 417: "panels close on outside click (Duel excluded)".
- DD 7, line 1073: `DuelWins` is a saved field.
- DD 7, line 1106: "the idle duel tick allocates at most 16 KB per 10,000 ticks".
- Change log 2026-10-30 (line 1263): "instant start is solo only, duels keep the countdown hold."

IVS name carried over: the save key and attribute names are unchanged (`DuelWins`, `AutoRacing`); a "runner" is the
character model that IVS called the car.

## 1. Rules

1. **Request.** Player A requests a duel against player B with the "Duel" prompt on B's on-foot avatar
   (`src/server/DuelService.luau:351-373`). The request is refused, and nothing changes, when
   (`src/server/DuelService.luau:154-171`):
   - A is B: `Self`;
   - either save is not loaded (or failed), or either player is frozen by a world trip (`Travelling`): `NotLoaded`
     (`src/server/DuelService.luau:86-92`);
   - either player is not on foot (dead, auto racing, or `RaceEvent` not `Off`): `NotOnFoot`
     (`src/server/DuelService.luau:94-101`);
   - A is in a duel, or B is held or picking a request of their own: `Busy`
     (`src/server/DuelService.luau:164-167`). A target that someone else is still picking for is not busy (S-08);
   - A's last accepted request is less than `REQUEST_COOLDOWN` ago: `Cooldown`.
   A refused prompt tells A why (`src/server/DuelService.luau:367-371`).
2. **Track pick.** An accepted request makes A busy (B is not held) and asks A at once to pick a track (`PickTrack`,
   with B's name and the list, `src/server/DuelService.luau:172-176`). The list is Track 1 up to the lower of both
   players' unlocked tracks; a player's unlocked track is `BestTrack + 1`, at least 1 and at most the route's track
   count (`src/server/DuelService.luau:54-68`). A pick outside a freshly computed list is refused (`BadTrack`,
   `src/server/DuelService.luau:185-187`). B is not told anything before the pick
   (`src/server/DuelService.luau:119-124`).
   - While A picks, only A is busy; B stays free for other requests (S-08).
   - Closing the picker without a pick (X, Escape or another panel) cancels the request at once (U05): the client
     sends `("Cancel")` and the server ends the request with no message to anyone
     (`src/client/DuelUi.client.luau:173-182`, `src/server/DuelService.luau:201-210`).
   - A pick whose target is already held by another duel cancels the request with "Busy" (ruling a); the code does
     the same when the target is picking a request of their own (`src/server/DuelService.luau:188-192`).
   - If B leaves while A picks, the request is cancelled quietly: A's picker closes, with no message (ruling b). The
     server sends `Cancelled { Reason = "TargetLeft" }` and the client closes the panels with no toast
     (`src/server/DuelService.luau:331-335`, `src/client/DuelUi.client.luau:294-295`, `:381-385`).
   - No pick within `PICK_TIMEOUT` cancels the request (`PickTimeout`, `src/server/DuelService.luau:276-279`).
3. **Invite and answer.** The pick sends B an invite (`Invite`, with A's name and the track,
   `src/server/DuelService.luau:193-197`). From here B is held. B accepts or declines
   (`src/server/DuelService.luau:213-221`). A decline cancels (`Declined`). No answer within `INVITE_TIMEOUT` is a
   decline (`InviteTimeout`, `src/server/DuelService.luau:280-283`). On accept, rule 1's loaded and on-foot checks run
   again; a failure cancels with `NotOnFoot` (`src/server/DuelService.luau:222-227`).
4. **Countdown.** On accept both players get `DuelActive` and a runner held at the picked track's start; slot 2
   stands `DUEL_SLOT_GAP` studs to the left (`src/server/DuelService.luau:228-254`,
   `src/server/RunnerService.luau:291-294`, `src/server/RunnerService.luau:319-322`). When both are seated, both get
   `Countdown` with `ServerStart = server time + COUNTDOWN` (`src/server/DuelService.luau:241-250`). `COUNTDOWN`
   after that the server releases both runners in the same step (`src/server/DuelService.luau:262-273`,
   `src/server/DuelService.luau:295-298`).
5. **Race.** A duel run races that one track only: no NPC, no pad pay, no checkpoint, no power-ups; it finishes once
   at the track's finish (`src/server/RaceService.luau:173-174`, `src/server/RaceService.luau:657-664`,
   `src/server/RaceService.luau:861-875`; `src/server/ServerTest/PowerUpTests.luau:174-175`). Run time never counts a
   hold (`src/server/RaceService.luau:777-779`). The first to the finish wins; equal times are a draw; nobody
   finished `RACE_TIMEOUT` after the release is a draw (`src/server/DuelService.luau:299-312`).
6. **Forfeit.** Leaving, Stop or Auto off, death, a respawn or the team tiring is a forfeit
   (`src/server/DuelService.luau:257-260`; a tired duel runner goes back on foot, `src/server/RaceService.luau:847-848`).
   - Before the release (before or during the countdown): the duel ends with no win for anyone (S-09). Nobody gets a
     `Result` or `DuelWins`; the players still there get `Cancelled` with `Left` (the other player left) or `Forfeit`
     (`src/server/DuelService.luau:286-288`, `:129-137`). `Forfeit` shows the default "DUEL CANCELLED" toast.
   - After the release: the other player wins (S-09). Both out at once is a draw (`src/server/DuelService.luau:289-294`).
   - Joining a boss event during the countdown or race is a forfeit (`src/server/BossEventService.luau:834-837`);
     world travel is a leave (`src/server/WorldTravel.luau:50`).
7. **End.** Each player gets `Result` (Win, Lose or Draw, the track, both times); the winner gets `DuelWins + 1`; both
   go back on foot at the walk spawn (`src/server/DuelService.luau:127-151`). No stake: a duel moves no Money and no
   Gems (DD 4.35, lines 429-430). `DuelWins` is saved, clamped to 0 .. `MAX_DUEL_WINS`
   (`src/server/PlayerData.luau:50`, `:298`, `:602`).
8. **Prompt.** Every on-foot avatar carries the server-made `DuelPrompt` (key F, hold 0.5 s, line of sight not
   needed), disabled while its owner auto races (`src/server/DuelService.luau:351-373`, `:414-419`). The client hides
   its own prompt (`src/client/DuelUi.client.luau:343-365`).
9. **Leaving.** A target who leaves while being picked cancels the request quietly: the picker closes, with no
   message (ruling b, DD 4.49:992, owner 2026-11-30). Any other leave during Picking or Invited cancels with `Left`
   (the leaver is not told); during the countdown it ends the duel with no win, during the race it is a forfeit (rule
   6, S-09) (`src/server/DuelService.luau:330-344`). A world-travel leave keeps the request cooldown
   (`src/server/DuelService.luau:345-348`).

## 2. Numbers

`src/shared/DuelConfig.luau`, pinned by `src/server/ServerTest/DuelTests.luau:40-47`.

| Name | Value | Where | Status |
|---|---|---|---|
| `REQUEST_COOLDOWN` | 10 s between two requests of one player | `src/shared/DuelConfig.luau:5` | **placeholder** (DD 4.49:986) |
| `PICK_TIMEOUT` | 15 s to pick a track | `src/shared/DuelConfig.luau:6` | **placeholder** (DD 4.49:986) |
| `INVITE_TIMEOUT` | 15 s to answer; no answer is a decline | `src/shared/DuelConfig.luau:7` | **placeholder** (DD 4.49:986) |
| `COUNTDOWN` | 3 s hold once both are seated | `src/shared/DuelConfig.luau:8` | **placeholder** (DD 4.49:987) |
| `RACE_TIMEOUT` | 180 s after the release, then a draw | `src/shared/DuelConfig.luau:9` | **placeholder** (DD 4.49:987) |
| `PROMPT_DISTANCE` | 10 studs | `src/shared/DuelConfig.luau:10` | **proposed** |
| `REMOTE_INTERVAL` | 0.25 s between two client messages | `src/shared/DuelConfig.luau:11` | **proposed** |
| Prompt hold | 0.5 s | `src/server/DuelService.luau:362` | **proposed** |
| `DUEL_SLOT_GAP` | 8 studs between the held runners | `src/server/RunnerService.luau:70` | **proposed** |
| `MAX_DUEL_WINS` | 1e9 (save clamp) | `src/server/PlayerData.luau:50` | **proposed** |
| Client invite fallback close | `INVITE_TIMEOUT` + 1 s | `src/client/DuelUi.client.luau:239` | **proposed** |
| Result / cancel toast | 3 s | `src/client/DuelUi.client.luau:318` | **proposed** |
| Stake | none | `src/shared/DuelConfig.luau:2` | fixed (DD 4.49:986 "no stake") |

Performance (DD 7, line 1106, fixed): the idle duel tick allocates at most 16 KB per 10,000 ticks.

## 3. Implementation

- `Shared/DuelConfig`: the numbers of section 2.
- `Server/DuelService` (`src/server/DuelService.luau`): one table per pair; phases
  `Picking` -> `Invited` -> `Countdown` -> `Racing` (`:7-8`). While picking only A is in `duelOf`; B is added at the
  pick (`:174`, `:196`). API: `Start`, `Request`, `Pick`, `Cancel`, `Respond`, `StateOf`, `Unlocked`, `Choices`,
  `Tick`, `PlayerLeft`; test seams `SetClock`, `SetNotify` (`:31-39`). `Tick` runs every Heartbeat (`:426`). Started
  optional from `src/server/Main.server.luau:355`.
- `Remotes.Duel` (RemoteEvent, `src/server/DuelService.luau:386-391`; also made in `src/server/Main.server.luau:24`).
  - Client to server: `("Pick", n)`, `("Respond", boolean)`, `("Cancel")` (U05), at most one message per
    `REMOTE_INTERVAL` (`src/server/DuelService.luau:392-405`).
  - Server to client, one table: `PickTrack { Opponent, Tracks }`, `Invite { Opponent, Track }`,
    `Countdown { Track, ServerStart }`, `Result { Result, Track, Time, OpponentTime }`, `Cancelled { Reason }`.
  - Refusal reasons: `Self`, `NotLoaded`, `NotOnFoot`, `Busy`, `Cooldown`, `NoRequest`, `BadTrack`. Cancel reasons:
    `PickTimeout`, `InviteTimeout`, `Declined`, `NotOnFoot`, `Left`, `Busy` (ruling a), `TargetLeft` (ruling b, quiet)
    and `Forfeit` (S-09, a forfeit before the release).
- `RaceService.NewRun` option `Duel = { Track, OnFinish(run, seconds) }` (`src/server/RaceService.luau:173-174`,
  `:223`): section 1 rule 5.
- `RunnerService.SetAutoRace(player, true, { Track, Slot, OnSeated })` holds the runner at the start
  (`src/server/RunnerService.luau:275-277`, `:430-450`); `RunnerService.ReleaseDuel(player, { Track, OnFinish })`
  starts the run (`src/server/RunnerService.luau:495-503`). A held runner sets `RaceEvent = "Teleporting"`
  (`src/server/RunnerService.luau:319-320`).
- `Client/DuelUi` (`src/client/DuelUi.client.luau`), display only; contract in `src/client/UiTest/UiSpec.luau:3356-3551`.
  - `PickPanel` ("PICK A TRACK", "vs <name>", `Track<n>` buttons "TRACK <n>" three across, X close) and
    `InvitePanel` ("DUEL REQUEST", "<name> challenges you on Track <n>", ACCEPT and DECLINE), both in the DD 4.42
    Index frame with no logo (`:42-125`). Registered with `PanelSwitch` as `DuelPick` and `DuelInvite`; the two are
    never open together (`:170-196`). The picker closing without a pick sends `("Cancel")` (`:173-182`).
  - `Countdown`: 3, 2, 1 from `ServerStart`, then "GO!" for about 1 s (`:246-278`).
  - `Toast` (3 s): "YOU WIN!" (green), "YOU LOSE" (red), "DRAW"; cancel texts: Declined "DUEL DECLINED",
    InviteTimeout "NO ANSWER", PickTimeout "DUEL CANCELLED", Left "OPPONENT LEFT", NotOnFoot "PLAYER IS RACING",
    Busy "PLAYER IS BUSY", Cooldown "WAIT A MOMENT", NotLoaded "PLAYER NOT READY", any other (including `Forfeit`)
    "DUEL CANCELLED"; `TargetLeft` shows no toast (`:280-323`, `:381-388`). Texts are **proposed**. The toast hides
    when a panel opens (`:337-341`).
  - Panels sit in the shared panel band like every other panel (owner 2026-12-21, the lead's recommendation; design
    doc 4.42 "Panel size"; on phones the phone band, docs/UI_SCROLL_SPEC.md "Phone band"): Client/PanelBand.Fit, at
    most the frame's width, centred in the band, the frame's aspect inside it. This replaces "centred, below the Race
    button and above the TURBO bar" (2026-10, checked by ui_layout until 2026-12-21). Text meets the 13 px floor
    (design doc 4.42) at every window (tested at 874x402, 1271x406, 1271x599 and 1920x1080).

## 4. Tests

- `duel` harness scenario: `src/server/ServerTest/DuelTests.luau`, run from `src/server/ServerTest/Scenarios.luau:12731`.
  It covers every refusal of rule 1, the unlock list of rule 2 and an out-of-list pick, both timeouts, decline,
  forfeits by stop, leave and death, winner by finish order, no Money change, `DuelWins` saved and loaded, and the
  runner stability rules (`src/server/ServerTest/DuelTests.luau:2-29`). It needs the live route (Studio).
- UI: `ui_duel` fixtures and the clicks `duel_pick_track`, `duel_pick_close`, `duel_accept`, `duel_decline`, plus the
  panel-switch and Escape clicks that send `("Cancel")` from the picker
  (`src/client/UiTest/UiSpec.luau:3491-3551`, `src/client/UiTest/UiDuel.luau`).
- Audit tests named by the 2026-11-30 rulings: `duel_target_free_before_pick`, `duel_target_second_request_accepted`
  (S-08, `src/server/ServerTest/SecurityAuditTests.luau:648-650`), `duel_held_target_and_target_left` (rulings a and
  b, `:677`), `duel_countdown_forfeit_no_win` (S-09, `:720`), `ui_duel_pick_close_cancels` (U05) and
  `ui_duel_pick_target_left_quiet` (ruling b) (`src/client/UiTest/UiAuditUi.luau:386`, `:446`),
  `duel_tick_idle_no_alloc` (PERF-14, `src/server/ServerTest/PerfAuditTests.luau:139`).

## Open

- Fixed (commit 03ab3d21): S-08. `Request` puts only the requester in `duelOf`; the target is held from the pick on
  (`src/server/DuelService.luau:164-174`, `:196`). DuelTests `busy_target_asked` and `busy_target_asks` now expect
  acceptance; `busy_target_asks_requester` stays `Busy` (`src/server/ServerTest/DuelTests.luau:19-23`, `:792`).
- Fixed (commit 03ab3d21): ruling (a). `Pick` cancels with `Busy` when the target is already in another duel
  (`src/server/DuelService.luau:188-192`); test `duel_held_target_and_target_left` (541d1d3d).
- Fixed (commit 03ab3d21): U05. Closing the picker (X, Escape, another panel) sends `("Cancel")`
  (`src/client/DuelUi.client.luau:173-182`) and `DuelService.Cancel` ends the request at once
  (`src/server/DuelService.luau:201-210`, `:402-403`); `duel_pick_close` now expects the remote
  (`src/client/UiTest/UiSpec.luau:3497-3504`).
- Fixed (commit 117c5c21): ruling (b). A leaving target ends the requests picking for it with the quiet reason
  `TargetLeft` (`src/server/DuelService.luau:331-335`); the client closes the panels with no toast
  (`src/client/DuelUi.client.luau:294-295`, `:381-385`).
- Fixed (commit 03ab3d21): S-09. A forfeit during the countdown ends the duel with no `Result` and no `DuelWins`
  (`src/server/DuelService.luau:286-288`, `:129-137`); `duel_forfeit_leave` now expects no win
  (`src/server/ServerTest/DuelTests.luau:1358-1361`).
- PERF-14: DD 7:1106 "the idle duel tick allocates at most 16 KB per 10,000 ticks". Still open: `Tick` makes two
  tables every Heartbeat even with no duel (`seen = {}` and `table.clone(duelOf)`,
  `src/server/DuelService.luau:317-326`).
