# Duels (player vs player)

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.

Cited by: `src/shared/DuelConfig.luau`, `src/server/DuelService.luau`, `src/server/RaceService.luau`,
`src/server/RunnerService.luau`, `src/server/Main.server.luau`, `src/client/DuelUi.client.luau`,
`src/server/ServerTest/DuelTests.luau`, `src/server/ServerTest/Scenarios.luau`, `src/client/UiTest/UiDuel.luau`,
`src/client/UiTest/UiSpec.luau`, `src/client/UiTest/UiScenarios.luau`.

Design doc rules (DD 4.48, lines 912-920; owner 2026-11-30, approved as recommended):

> - Duel numbers are the shipped `DuelConfig` values (no stake; request cooldown 10 s, track pick 15 s, invite 15 s,
>   countdown 3 s, race timeout 180 s; **placeholders**), to be written into `docs/DUEL_SPEC.md` from the code for
>   review (ECON-13)
> - While a requester picks a track, only the requester is busy: the target stays free for other requests and is held
>   only once the invite is sent (S-08)
> - Closing the track picker without a pick (X, Escape or another panel) cancels the request at once (U05)
> - A forfeit before the release (leaving, Stop or Auto off before or during the countdown) ends the duel with no win
>   for anyone; a forfeit after the release still gives the other player the win (S-09)

Two more owner rulings, DD 4.48 on branch orch/full-audit/fa-duelboss (owner 2026-11-30):

> (a) A pick whose target is already held by another duel cancels the request with "Busy".
> (b) A target who leaves while being picked cancels the request quietly: the picker closes, with no message.

Other DD lines that touch duels:
- DD 4.35, lines 428-429: "Duels, exhaustion, a losing finish and daily login pay none" (no Gems).
- DD 4.37, line 475: "A player in a duel can teleport in (owner 2026-11-05)."
- DD 4.3, line 92: the Auto restart after a soft end happens "unless the player, a duel or an event changed the state
  first (owner 2026-11-20)".
- DD 4.33, line 416: "panels close on outside click (Duel excluded)".
- DD 7, line 993: `DuelWins` is a saved field.
- DD 7, line 1025: "the idle duel tick allocates at most 16 KB per 10,000 ticks".
- Change log 2026-10-30 (line 1161): "instant start is solo only, duels keep the countdown hold."

IVS name carried over: the save key and attribute names are unchanged (`DuelWins`, `AutoRacing`); a "runner" is the
character model that IVS called the car.

## 1. Rules

1. **Request.** Player A requests a duel against player B with the "Duel" prompt on B's on-foot avatar
   (`src/server/DuelService.luau:303-325`). The request is refused, and nothing changes, when
   (`src/server/DuelService.luau:132-148`):
   - A is B: `Self`;
   - either save is not loaded (or failed): `NotLoaded`;
   - either player is not on foot (dead, auto racing, or `RaceEvent` not `Off`): `NotOnFoot`
     (`src/server/DuelService.luau:79-86`);
   - either player is already in a duel: `Busy`. Under S-08 the target counts as busy only once held (rule 3);
   - A's last accepted request is less than `REQUEST_COOLDOWN` ago: `Cooldown`.
   A refused prompt tells A why (`src/server/DuelService.luau:320-323`).
2. **Track pick.** An accepted request asks A at once to pick a track (`PickTrack`, with B's name and the list,
   `src/server/DuelService.luau:152`). The list is Track 1 up to the lower of both players' unlocked tracks; a
   player's unlocked track is `BestTrack + 1`, at least 1 and at most the route's track count
   (`src/server/DuelService.luau:54-68`). A pick outside a freshly computed list is refused (`BadTrack`,
   `src/server/DuelService.luau:162-164`). B is not told anything before the pick (`src/server/DuelService.luau:105`).
   - While A picks, only A is busy; B stays free for other requests (S-08).
   - Closing the picker without a pick (X, Escape or another panel) cancels the request at once (U05).
   - A pick whose target is already held by another duel cancels the request with "Busy" (ruling a).
   - If B leaves while A picks, the request is cancelled quietly: A's picker closes, with no message (ruling b).
   - No pick within `PICK_TIMEOUT` cancels the request (`PickTimeout`, `src/server/DuelService.luau:236-239`).
3. **Invite and answer.** The pick sends B an invite (`Invite`, with A's name and the track,
   `src/server/DuelService.luau:165-169`). From here B is held. B accepts or declines
   (`src/server/DuelService.luau:173-181`). A decline cancels (`Declined`). No answer within `INVITE_TIMEOUT` is a
   decline (`InviteTimeout`, `src/server/DuelService.luau:240-243`). On accept, rule 1's loaded and on-foot checks run
   again; a failure cancels with `NotOnFoot` (`src/server/DuelService.luau:182-187`).
4. **Countdown.** On accept both players get `DuelActive` and a runner held at the picked track's start; slot 2
   stands `DUEL_SLOT_GAP` studs to the left (`src/server/DuelService.luau:188-213`,
   `src/server/RunnerService.luau:287-290`, `src/server/RunnerService.luau:315-318`). When both are seated, both get
   `Countdown` with `ServerStart = server time + COUNTDOWN` (`src/server/DuelService.luau:201-210`). `COUNTDOWN`
   after that the server releases both runners in the same step (`src/server/DuelService.luau:222-233`,
   `src/server/DuelService.luau:252-255`).
5. **Race.** A duel run races that one track only: no NPC, no pad pay, no checkpoint, no power-ups; it finishes once
   at the track's finish (`src/server/RaceService.luau:172-173`, `src/server/RaceService.luau:652-659`,
   `src/server/RaceService.luau:856-868`; `src/server/ServerTest/PowerUpTests.luau:174-175`). Run time never counts a
   hold (`src/server/RaceService.luau:772-774`). The first to the finish wins; equal times are a draw; nobody
   finished `RACE_TIMEOUT` after the release is a draw (`src/server/DuelService.luau:257-269`).
6. **Forfeit.** Leaving, Stop or Auto off, death, a respawn or the team tiring is a forfeit
   (`src/server/DuelService.luau:217-220`; a tired duel runner goes back on foot, `src/server/RaceService.luau:842-843`).
   - Before the release (before or during the countdown): the duel ends with no win for anyone (S-09).
   - After the release: the other player wins (S-09). Both out at once is a draw.
   - Joining a boss event during the countdown or race is a forfeit (`src/server/BossEventService.luau:819-822`);
     world travel is a leave (`src/server/WorldTravel.luau:50`).
7. **End.** Each player gets `Result` (Win, Lose or Draw, the track, both times); the winner gets `DuelWins + 1`; both
   go back on foot at the walk spawn (`src/server/DuelService.luau:113-129`). No stake: a duel moves no Money and no
   Gems (DD 4.35, lines 428-429). `DuelWins` is saved, clamped to 0 .. `MAX_DUEL_WINS`
   (`src/server/PlayerData.luau:50`, `:270`, `:582`).
8. **Prompt.** Every on-foot avatar carries the server-made `DuelPrompt` (key F, hold 0.5 s, line of sight not
   needed), disabled while its owner auto races (`src/server/DuelService.luau:303-325`, `:364-369`). The client hides
   its own prompt (`src/client/DuelUi.client.luau:327-349`).
9. **Leaving.** A target who leaves while being picked cancels the request quietly: the picker closes, with no
   message (ruling b, DD 4.48 on branch orch/full-audit/fa-duelboss, owner 2026-11-30). Any other leave during Picking
   or Invited cancels with `Left`; during the countdown or race it is a forfeit (rule on forfeits above, S-09)
   (`src/server/DuelService.luau:287-296`). A world-travel leave keeps the request cooldown
   (`src/server/DuelService.luau:297-300`).

## 2. Numbers

`src/shared/DuelConfig.luau`, pinned by `src/server/ServerTest/DuelTests.luau:28-35`.

| Name | Value | Where | Status |
|---|---|---|---|
| `REQUEST_COOLDOWN` | 10 s between two requests of one player | `src/shared/DuelConfig.luau:5` | **placeholder** (DD 4.48:913) |
| `PICK_TIMEOUT` | 15 s to pick a track | `src/shared/DuelConfig.luau:6` | **placeholder** (DD 4.48:913) |
| `INVITE_TIMEOUT` | 15 s to answer; no answer is a decline | `src/shared/DuelConfig.luau:7` | **placeholder** (DD 4.48:913) |
| `COUNTDOWN` | 3 s hold once both are seated | `src/shared/DuelConfig.luau:8` | **placeholder** (DD 4.48:914) |
| `RACE_TIMEOUT` | 180 s after the release, then a draw | `src/shared/DuelConfig.luau:9` | **placeholder** (DD 4.48:914) |
| `PROMPT_DISTANCE` | 10 studs | `src/shared/DuelConfig.luau:10` | **proposed** |
| `REMOTE_INTERVAL` | 0.25 s between two client messages | `src/shared/DuelConfig.luau:11` | **proposed** |
| Prompt hold | 0.5 s | `src/server/DuelService.luau:314` | **proposed** |
| `DUEL_SLOT_GAP` | 8 studs between the held runners | `src/server/RunnerService.luau:66` | **proposed** |
| `MAX_DUEL_WINS` | 1e9 (save clamp) | `src/server/PlayerData.luau:50` | **proposed** |
| Client invite fallback close | `INVITE_TIMEOUT` + 1 s | `src/client/DuelUi.client.luau:226` | **proposed** |
| Result / cancel toast | 3 s | `src/client/DuelUi.client.luau:302` | **proposed** |
| Stake | none | `src/shared/DuelConfig.luau:2` | fixed (DD 4.48:913 "no stake") |

Performance (DD 7, line 1025, fixed): the idle duel tick allocates at most 16 KB per 10,000 ticks.

## 3. Implementation

- `Shared/DuelConfig`: the numbers of section 2.
- `Server/DuelService` (`src/server/DuelService.luau`): one table per pair in `duelOf` for both players; phases
  `Picking` -> `Invited` -> `Countdown` -> `Racing` (`:7-8`). API: `Start`, `Request`, `Pick`, `Respond`, `StateOf`,
  `Unlocked`, `Choices`, `Tick`, `PlayerLeft`; test seams `SetClock`, `SetNotify` (`:32-39`). `Tick` runs every
  Heartbeat (`:376`). Started optional from `src/server/Main.server.luau:348`.
- `Remotes.Duel` (RemoteEvent, `src/server/DuelService.luau:338-343`; also made in `src/server/Main.server.luau:24`).
  - Client to server: `("Pick", n)`, `("Respond", boolean)`, at most one message per `REMOTE_INTERVAL`
    (`src/server/DuelService.luau:344-355`). U05 adds a cancel action for a picker closed without a pick.
  - Server to client, one table: `PickTrack { Opponent, Tracks }`, `Invite { Opponent, Track }`,
    `Countdown { Track, ServerStart }`, `Result { Result, Track, Time, OpponentTime }`, `Cancelled { Reason }`.
  - Refusal reasons: `Self`, `NotLoaded`, `NotOnFoot`, `Busy`, `Cooldown`, `NoRequest`, `BadTrack`. Cancel reasons:
    `PickTimeout`, `InviteTimeout`, `Declined`, `NotOnFoot`, `Left`, and `Busy` (ruling a).
- `RaceService.NewRun` option `Duel = { Track, OnFinish(run, seconds) }` (`src/server/RaceService.luau:172-173`,
  `:222`): section 1 rule 5.
- `RunnerService.SetAutoRace(player, true, { Track, Slot, OnSeated })` holds the runner at the start
  (`src/server/RunnerService.luau:271-272`, `:426-447`); `RunnerService.ReleaseDuel(player, { Track, OnFinish })`
  starts the run (`src/server/RunnerService.luau:491-498`). A held runner sets `RaceEvent = "Teleporting"`
  (`src/server/RunnerService.luau:315-316`).
- `Client/DuelUi` (`src/client/DuelUi.client.luau`), display only; contract in `src/client/UiTest/UiSpec.luau:3336-3485`.
  - `PickPanel` ("PICK A TRACK", "vs <name>", `Track<n>` buttons "TRACK <n>" three across, X close) and
    `InvitePanel` ("DUEL REQUEST", "<name> challenges you on Track <n>", ACCEPT and DECLINE), both in the DD 4.42
    Index frame with no logo (`:80-125`). Registered with `PanelSwitch` as `DuelPick` and `DuelInvite`; the two are
    never open together (`:170-185`).
  - `Countdown`: 3, 2, 1 from `ServerStart`, then "GO!" for about 1 s (`:233-265`).
  - `Toast` (3 s): "YOU WIN!" (green), "YOU LOSE" (red), "DRAW"; cancel texts: Declined "DUEL DECLINED",
    InviteTimeout "NO ANSWER", PickTimeout "DUEL CANCELLED", Left "OPPONENT LEFT", NotOnFoot "PLAYER IS RACING",
    Busy "PLAYER IS BUSY", Cooldown "WAIT A MOMENT", NotLoaded "PLAYER NOT READY", any other "DUEL CANCELLED"
    (`:267-307`). Texts are **proposed**. The toast hides when a panel opens (`:321-325`).
  - Panels sit centred, below the Race button and above the TURBO bar (`src/client/UiTest/UiSpec.luau:3394-3397`).

## 4. Tests

- `duel` harness scenario: `src/server/ServerTest/DuelTests.luau`, run from `src/server/ServerTest/Scenarios.luau:12317`.
  It covers every refusal of rule 1, the unlock list of rule 2 and an out-of-list pick, both timeouts, decline,
  forfeits by stop, leave and death, winner by finish order, no Money change, `DuelWins` saved and loaded, and the
  runner stability rules (`src/server/ServerTest/DuelTests.luau:2-7`).
- UI: `ui_duel` fixtures and the clicks `duel_pick_track`, `duel_pick_close`, `duel_accept`, `duel_decline`
  (`src/client/UiTest/UiSpec.luau:3413-3485`, `src/client/UiTest/UiDuel.luau`).
- Audit tests named by the 2026-11-30 rulings: `duel_target_free_before_pick`, `duel_target_second_request_accepted`
  (S-08), `ui_duel_pick_close_cancels` (U05), `duel_countdown_forfeit_no_win` (S-09), `duel_tick_idle_no_alloc`
  (PERF-14).

## Open

- S-08: DD 4.48:916-917 "only the requester is busy: the target stays free for other requests and is held only once
  the invite is sent". Code holds both players from the request: `src/server/DuelService.luau:142-144` and `:151`.
  DuelTests `busy_target_asked`, `busy_target_asks`, `busy_target_asks_requester`
  (`src/server/ServerTest/DuelTests.luau:775-780`) pin the old rule.
- Ruling (a): "A pick whose target is already held by another duel cancels the request with "Busy"". `Pick` has no
  such check (`src/server/DuelService.luau:157-170`); today it cannot happen only because of the S-08 difference above.
- U05: DD 4.48:918 "Closing the track picker without a pick (X, Escape or another panel) cancels the request at
  once". The X only closes the panel and sends nothing (`src/client/DuelUi.client.luau:309-311`); the server has no
  cancel action (`src/server/DuelService.luau:350-354`); the request waits for `PickTimeout`.
  `src/client/UiTest/UiSpec.luau:3467` (`duel_pick_close`, `Remote = false`) pins the old rule.
- Ruling (b): "A target who leaves while being picked cancels the request quietly: the picker closes, with no
  message". Code sends A `Cancelled { Reason = "Left" }` (`src/server/DuelService.luau:290-291`, `:102-109`) and the
  client shows "OPPONENT LEFT" (`src/client/DuelUi.client.luau:274`).
- S-09: DD 4.48:919-920 "A forfeit before the release ... ends the duel with no win for anyone". Code gives the other
  player `Win` and `DuelWins + 1` for a forfeit during the countdown too (`src/server/DuelService.luau:244-251`,
  `:117-119`). DuelTests `duel_forfeit_leave` (`src/server/ServerTest/DuelTests.luau:1309-1314`) pins the old rule.
- PERF-14: DD 7:1025 "the idle duel tick allocates at most 16 KB per 10,000 ticks". `Tick` makes two tables every
  Heartbeat even with no duel (`table.clone(duelOf)` and `seen = {}`, `src/server/DuelService.luau:274-283`).
