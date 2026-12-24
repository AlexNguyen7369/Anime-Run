# Relay Runs

Spec for design doc 4.57 "Relay runs" (owner 2026-12-16, rules only; build after 4.53-4.56). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it. Values marked **proposed** or
**open question** are tunable. **Status: approved by the owner 2026-12-16 ("relay spec approved, use your recommended answers, build it"); the three former open questions are answered below (design doc 4.57).**

## 1. Rules (from design doc 4.57)

- A host and up to 2 more players in the same server, each a Roblox friend of the host (the same friend check as
  4.50, `SquadService`), start one relay run together from the start pad.
- Each player's own team of up to 3 runs one leg. A leg ends when that team is exhausted (4.3). The next player's team
  takes over on the same track at the same distance. The run ends when the last team is exhausted or a track is lost.
- Every relay player is paid each won track's full pad value at its finish (no split), and the exhausted share at the end.
  Each player's own multipliers (rebirth, upgrades, weather, gamepasses) apply to their own payout.
- A player who leaves or presses Stop is skipped; the relay goes on with the others. Duels, boss events and ghosts
  (4.54) never mix with a relay.

## 2. Flow (all **proposed**)

1. **Invite.** The host opens a "Relay" button on the start-pad prompt. A picker lists friends in the server who are
   free (not racing, in a duel, in a boss event or in another relay). The host sends up to 2 invites; each shows a
   15 s accept card (same card style and timeout as duel invites, `DUEL_SPEC.md` 2).
2. **Lobby.** Accepted players appear in a 3-slot lobby strip in leg order (host first, then by accept time). The host
   presses START when at least 1 friend has accepted. Leaving the lobby or the server removes that slot.
3. **Run.** Everyone is moved to the route's start. Only the active leg's runner is on the rail; the other players'
   cameras follow it (the race camera, 4.12) and their HUD shows "LEG 2 of 3 — <name>". Invites need both players on
   foot and free, by the same busy check as duel invites (`DUEL_SPEC.md` 2: `RaceEvent` Off, not in a duel, boss event,
   another relay or Travelling). The NPC rival races the
   active runner exactly as in a solo run (one NPC known time per track; section 3).
4. **Hand-off.** At the active team's exhaustion the next player's lead runner appears at the same rail distance, with
   a 1 s hand-off flash. The flash is display only: the NPC never pauses and the incoming team keeps running from
   that distance at its own cruise, so a hand-off costs no time (owner 2026-12-16, design doc 4.57 (a)).
5. **End.** Exhausted (last team) or lost: everyone sees their own result card and returns to the spawn. Auto (4.3)
   does not restart a relay.

## 3. Server

- New `RelayService` (server) owns relay state: `{ Host, Players = {p1, p2, p3}, Leg, Track, Distance }`.
- It reuses `RaceService.NewRun` with a relay option rather than a second race loop: the rail, NPC timing,
  checkpoints and payout code stay single-sourced. At each finish it pays every relay player through the same
  cash-out path (4.15 checkpoint, 2.4 notice).
- Checkpoint and `BestTrack`: each player's own saved values update only for tracks won during their own leg
  (owner 2026-12-16, design doc 4.57 (b)). Pad pay still goes to every relay player.
- Skipped first clears: when a player's `BestTrack` moves past tracks during their relay leg (a guest with `BestTrack`
  2 wins Track 5), they are also paid the first-clear Gems of every skipped track, the tracks above their old
  `BestTrack` up to the won one (Tracks 3 and 4 here), besides the won track's own (owner 2026-12-24, verbatim
  "go ahead with your rulings to the questions", option (b); design doc 4.57 (b)).
- `RaceBestTimes` (ghost data, 4.54) is never written by a relay finish.
- Analytics: custom event `RelayStarted` (players count) and `RelayFinished` (tracks won); no funnel step.
- Remote: one `Remotes.Relay` RemoteEvent (the duel pattern, section 6); the server checks friendship, busy state and
  the 3-player cap on every call.
- Server notes (all **proposed**, relay server build 2026-12-16):
  - Each leg is its own `RaceService.NewRun` on that player's held runner, with `options.Relay`. The next leg resumes
    the same distance, track and race clock (the NPC's `ServerStart` and known time carry over), so the rail, NPC
    timing and payout code stay single-sourced.
  - Waiting players are held at Track 1's start (6 studs apart in leg order); a player whose leg ended is held there
    again until the end. The first leg goes to the first player in leg order whose hold succeeds (normally the host; a
    failed hold passes it on, and `Handoff.Leg` is that player's place). A hold still in flight when the relay ends, or
    when that player is dropped, is released back to the spawn as it lands (**proposed**, PR #48 review 2026-12-16).
  - A player answering an invite stays busy for other invites until the answer is done (the friend check yields).
  - Win extras of a track (track and first-clear Gems, the win boost, an event drop, the Races quest, badges) go to
    the active leg's player only, with the checkpoint and `BestTrack`; pad pay goes to everyone (lead reading
    2026-12-16, follows 4.57 (b); confirmed by the owner 2026-12-24, "go ahead with your rulings to the questions").
  - Checkpoint bonus (4.15): a relay is one run from Track 1 for everyone, whatever each player's saved `Checkpoint`,
    so k counts from Track 1 and a hand-off does not restart it (a hand-off is not a run end); a loss or the end of the
    relay ends the run (**proposed**, relay server build 2026-12-16).
  - Friendship (4.50) is checked at `Invite`, again at `Respond` (accept) and for every member at `Start`; busy state and
    the cap at every call (**proposed** reading of "on every call").
  - Analytics `RelayStarted` (`Players - n`) is sent once for each relay player at the start; `RelayFinished`
    (`Tracks - n`, the tracks won so far) once for each relay player when their relay ends for them: taken out (Stop,
    death, Leave or leaving the server) or the end.

## 4. Party API (answered: not used)

Only Roblox friends of the host fill a relay (owner 2026-12-16, design doc 4.57 (c)). The Party API is not a lobby
source.

## 5. Tests (written red first when the build starts)

- Server: invite only to free friends; cap 3; hand-off at the same distance; leaving mid-leg skips to the next;
  last team exhausted ends the run; a loss ends it; each player paid the full pad value; own multipliers only;
  no `RaceBestTimes` write; no relay during duel/boss.
- UI: invite picker, accept card timeout, lobby strip, LEG banner, result card; desktop and phone.

## 6. Contract (server <-> client; lead 2026-12-16, so server and UI are built in parallel)

Remote `ReplicatedStorage.Remotes.Relay` (RemoteEvent), rate-limited like `Duel`.

Client to server, `FireServer(action, value)`:
- `"Invite", userId` (host; the friend must be in the server and free; at most 2 pending or accepted)
- `"Respond", true|false` (the invited player)
- `"Start"` (host; needs at least 1 accepted)
- `"Leave"` (anyone in the lobby or run; a host leaving the lobby closes it; mid-run see 1 "skipped")

Server to client, `FireClient(player, msg)` with `msg.Kind`:
- `Invited` `{ Host = userId, Seconds = 15 }`: show the accept card.
- `Lobby` `{ Host = userId, Players = { userId... } (leg order), Pending = { userId... } }`: to every lobby member on
  each change.
- `Closed` `{ Reason = "Declined" | "Timeout" | "HostLeft" | "Busy" | "NotFriend" | "Full" | "Ended" }`.
- `Handoff` `{ Leg = n, Legs = m, Player = userId }`: to every relay player at the start and each hand-off.
- `Result` `{ Won = tracks won, Banked = this player's money from the relay, Lost = true|false, Out = true?,
  Failed = true? }`: to each player at the end. `Out = true` only for a player taken out mid-relay (Stop, death or
  Leave); the end-of-relay `Result` has no `Out`. `Failed = true`: a track build failure, or no player could be
  seated (the relay never ran); `Lost = false` (**proposed**, lead 2026-12-16). At the relay's end the server clears
  the relay attributes before firing `Result`; a player taken out has theirs cleared before their `Result` too
  (lead 2026-12-16).

Readings (lead 2026-12-16, approved):
- `Closed` is a notice to the player it is sent to; whether a player is in a relay is the `RelayState` attribute. A
  refused `Invite` answers the host with `NotFriend`, `Busy` or `Full` (an open lobby stays). A decline tells the host
  `Declined`; an invite timeout tells the host and the invitee `Timeout`; a host leaving the lobby tells the others
  `HostLeft`. A lobby left with no accepted or pending friend closes. `Ended` goes to a player whose relay ends
  without a `Result`.
- The host's `RelayState` is `"Lobby"` from the first invite that went out.
- `Handoff.Leg` is the player's place in the leg order, so a skipped leg jumps (leg 2 skipped: "LEG 3 of 3").
  `Legs` and `RelayLegs` are the player count at START.
- `Remotes.NpcRace` events of a relay go to every relay player (spectators see the NPC). `Start` has no `BestTime`
  and `Result` has `NewBest = false` (no ghost, 4.54).
- No `RunEvent` `Exhausted` in a relay: the relay `Result` replaces it. `CashOut` still goes to each paid player.
- Stop, death or Leave mid-relay: that player is out, gets their `Result` at once and no later pay (answered, owner
  2026-12-24, "go ahead with your rulings to the questions": confirmed as built; 4.57's "is skipped" means no pay, pad pay included, for tracks won after they are
  out); if they were running, the next player takes over at the same distance.
- Last leg out: when the player on the last leg presses Stop, dies or leaves (or every later player is no longer
  ready), the relay ends with no team exhausted. That leg ends "Stopped", so the stopper gets YOU'RE OUT, no exhausted
  share is paid to anyone (as a solo Stop pays none), and the others get their end `Result` (`Lost = false`, no
  `Failed`: RELAY COMPLETE, section 8) (answered, owner 2026-12-24, "go ahead with your rulings to the questions": confirmed as built).

Player attributes (server sets, client reads; all cleared when the relay ends):
- `RelayState` = `"Lobby"` | `"Running"`; `RelayHost` = host userId.
- `RelayLeg`, `RelayLegs` (numbers) and `RelayActive` (active runner's userId) while Running. Spectators' cameras follow
  the runner whose `Owner` is `RelayActive`.

Tests: server scenario `relay` (ServerTest + lune target, both worlds); UI scenarios `ui_relay_lobby` (picker, accept
card, lobby strip) and `ui_relay_run` (LEG banner, hand-off flash, spectator camera, result card), desktop and phone.

## 7. Lobby UI (client; all **proposed**, 2026-12-16, built from section 2 steps 1-2 and the section 6 contract)

Code: `src/client/RelayUi.client.luau` (ScreenGui `RelayUi`) draws; `src/shared/RelayLook.luau` holds its pure rules
(texts, slots, who may be invited, START, Closed toasts), tested offline by `Scenarios.relay_ui`
(`src/server/ServerTest/RelayUiTests.luau`). The client decides nothing: every action is a `Remotes.Relay` request the
server checks again (section 6). Look and sizes follow design doc 4.42 (the Index frame, `AnimeSkin`, the 4.42 text
sizes: nothing under 13 px, no outline under 16 px; buttons and friend rows 40 tall in the frame's units, not the duel
card's 44, lead 2026-12-16). Both the Relay panel and the accept card open in the band every panel shares (`Client/PanelBand`,
`docs/HUD_LAYOUT_SPEC.md` section 6) at the frame's full width, as `Client/PanelFrame`'s panels do; at the duel panels'
fixed 0.58 x 0.43 of the screen the frame drew its captions at 9 px on a 1271 x 599 window (Studio `ui_relay_lobby`,
2026-12-21).

- **Start-pad prompt.** The client puts a `ProximityPrompt` named `RelayPrompt` (ActionText `Relay`, ObjectText
  `RELAY RUN`, 12 studs, no hold) on every part tagged `StartPad`. It shows while the player is free (the busy check of
  section 2 step 3, read from the replicated attributes: `DataLoaded`, not `Travelling`, not `AutoRacing`, `RaceEvent`
  `Off`, no `DuelActive`, no `BossEvent`, no `RelayState`) or in a lobby (`RelayState` `Lobby`); it opens the Relay
  panel. Walking onto the pad still starts a solo run as before. One prompt per pad: a pad that streams out, loses its
  tag or is destroyed drops its prompt, and a pad that comes back gets one new prompt (`RelayLook.PromptAdd` /
  `PromptDrop`; PR #48 review, 2026-12-16).
- **Relay panel** (`RelayUi/RelayPanel`, PanelSwitch `Relay`, title `RELAY RUN`, the duel panels' frame):
  - the 3-slot strip (`Strip/Slot1..3`) in leg order: `LEG n`, the player's name and a mark: `HOST` (the host),
    `READY` (accepted), `INVITED` (pending), `OPEN` (empty). Slots fill from `Lobby.Players` (leg order), then
    `Lobby.Pending`, then open;
  - for the host (or before any lobby), the friend picker (`Friends`): one `Friend_<userId>` row per Roblox friend in
    the server who is free and not already in the lobby or pending, by name; each row's press sends `Invite, userId`.
    With no invites left (3 players and pending in all) the list hides and reads `LOBBY FULL`; with no free friend it
    reads `NO FREE FRIENDS HERE`;
  - `START` (host only) sends `Start`; it is lit when at least 1 friend has accepted, else greyed and a press sends
    nothing;
  - `LEAVE` (in a lobby) sends `Leave` and closes the panel; the close X only hides the panel (the prompt opens it
    again).
  - Each `Lobby` message redraws the strip. Only the one that makes this player a member (the host's first, a
    guest's accept) opens the panel; later ones do not reopen it over another panel (`RelayLook.LobbyOpensPanel`;
    lead, PR #48 review, 2026-12-16). `RelayState` `Running` or cleared closes it.
- **Accept card** (`RelayUi/InvitePanel`, PanelSwitch `RelayInvite`, title `RELAY INVITE`): the duel invite card's style
  and buttons. Text `<host> invites you to a relay run (<s> s)`, counting down from `Invited.Seconds` (15). `ACCEPT`
  sends `Respond, true`, `DECLINE` sends `Respond, false`; both close the card. Any other dismissal of a live card
  (another panel opening over it, Escape, the X) sends `Respond, false` once, so the host does not wait out the 15 s.
  Unanswered, the card closes itself 1 s after the seconds run out, as the duel card does; that close, and one caused by
  a `Closed` or by `RelayState` `Running`, sends nothing. A card held back behind another page's close guard (Team
  Setup's unsaved draft) is not dismissed by that: it shows once the guard is answered, counts down and answers as
  above; if its invite closes while it waits (a `Closed`, the timeout, `Running`), it does not show. Backing out of
  the guard's question leaves the invite unanswered until the timeout. Lead decision 2026-12-17 (proposed): that is
  correct, because a card the player never saw is not a decline; the host's 15 s timeout ends it.
  (`RelayLook.CardCloseSends` / `CardAnswer`; lead, PR #48 review, 2026-12-16.)
  Only that held-back card is shut when it comes up. A card opened with no invite (only the UI tests open it that way)
  stays open like the duel card and sends nothing on any button, so the HUD rule that the roll toast hides while a panel
  is open holds for it too (`RelayLook.CardOnShow` / `CardClosedWhileHeld`; **proposed**, rec7 R1 2026-12-21, for the lead to confirm in the
  PR #48 review).
- **Closed toasts** (`RelayUi/Toast`, the duel toast's look and place, 3 s): `Declined` `RELAY DECLINED`, `Timeout`
  `NO ANSWER`, `HostLeft` `HOST LEFT`, `Busy` `PLAYER IS BUSY`, `NotFriend` `NOT A FRIEND`, `Full` `RELAY FULL`,
  `Ended` `RELAY ENDED` (sent only when no `Result` follows), any other reason `RELAY CLOSED`. A `Closed` is a notice to
  its receiver (lead 2026-12-16, from the server build): it always closes the accept card and never closes the panel by
  itself, so a refused or declined invite leaves the host's lobby open. The toast stays over the Relay panel and hides
  when any other panel opens.
- **Lobby clear-down.** Membership is `RelayState` (nil = in no relay; the host gets `Lobby` from the first invite).
  When it clears, the host's panel stays open and goes back to the no-lobby view (strip all `OPEN`, the picker), so
  the host can invite again; a guest's panel closes.
- **Test seam** (Studio only): `RelayUi/RelayTest` holds BindableEvents `Feed` (a server message, plus `TestFriends`
  for a fake friend list) and `Press` (the buttons' own handlers), and the attributes `Offline` (sends are logged, not
  fired), `Sent` (JSON list of the logged sends) and `Prompts` (the live start-pad prompts). Studio scenario
  `ui_relay_lobby` (`src/client/UiTest/UiRelayLobby.luau`) judges it at the desktop and the phone view.

## 8. In-run client (all **proposed**; `Client/RelayRun`, agent 1, 2026-12-16)

- Banner: "LEG n of m — <name>" (the active runner's display name, "Racer" when they left) on a lacquer plate with the
  gold rim at the top centre of the panel band, 26 px heading text with the dark outline, sized to the text; shown while
  `RelayState` is `Running`, from `RelayLeg`, `RelayLegs` and `RelayActive`. A skipped leg jumps (section 6). Where the
  band starts above the bottom of the compact roll's slot (`RollToast.Toast`, a button; on phones the band starts at the
  top inset + 8 px, over the roll), the banner sits 8 px under that slot instead, whether or not the roll shows at that
  moment, so it never covers the roll and does not jump with each auto roll (lead 2026-12-21, from Studio World 1
  1271x406; HUD_LAYOUT_SPEC 6).
- Hand-off flash: at each `Handoff` after the first, "HAND-OFF!" at 0.4 of the screen height (clear of the HUD columns)
  over a light white veil (60% clear, fading out), for 1 s; display only, it takes no input and nothing waits for it
  (design doc 4.57 (a)). The veil is its own ScreenGui `RelayFlash` under every other ScreenGui, as the world dim, so it
  tints only the world and the HUD, panels and popups stay bright, the same every run (lead 2026-12-16: no DisplayOrder
  lies between the HUD's 1 and the panels' 2). Under Reduced Motion the veil does not show, only the text.
- Camera: while `RelayState` is `Running`, the race camera (4.12) follows the drawn runner whose `Owner` is
  `RelayActive` (the player's own runner on their own leg); it goes back to the avatar when the relay ends or when this
  player's own `Result` arrives (Stop, death or Leave: out while the others continue).
- Ghost: none while `RelayState` is `Running` (or the result card shows); a relay starting to run removes one (4.54). In
  a relay `Lobby` the player may still run solo from the pad, so the ghost runs there (PR #48 review, lead 2026-12-16).
- Result card: YOU'RE OUT when the `Result` carries `Out = true` (this player taken out by Stop, death or Leave while
  the others run on; section 6), else RELAY ENDED when it carries `Failed = true` (a track failure, or no player
  could be seated), else RELAY LOST (a track lost) or RELAY COMPLETE (the last team exhausted): priority Out >
  Failed > Lost > Complete, RELAY ENDED **proposed** (lead 2026-12-16). The title comes from the message, never from the attribute order (lead 2026-12-16).
  Then "Tracks won: N" and "Banked: $X" (HudFormat). A lacquer card in the middle of the panel band that hides by itself
  after 6 s and takes no input. Any `Result` ends this player's banner and camera follow until `RelayState` next
  changes. While the card shows, the world dim shows behind it through the standard path (`PanelSwitch.DimWith`,
  `PanelDim`): design doc 4.42 "Overlap and dim", every panel and popup "without exception" (lead 2026-12-16; replaces
  the earlier no-dim note).
- While `RelayState` is `Running`, or while the result card shows (a player out, the attributes already cleared), no
  loser screen (`Client/NpcRacerView`) and no TEAM EXHAUSTED toast (`Client/TeamToast`) shows: the result card replaces
  them. In a relay `Lobby` both show for the player's solo runs, as outside a relay, since no card replaces them there
  (PR #48 review, lead 2026-12-16; `Client/RelayRun.Suppresses`). Duels and boss events read 4.57 more widely (the
  server refuses them while `RelayState` is set, Lobby included), since they are separate activities; the ghost, the
  loser screen and the toast belong to the solo run itself. The two readings differ on purpose.
- One layout scale, never under 0.82, so the 16 px body (design doc 4.42) stays over 13 px and the outlined text over 16
  px on a phone. Studio tests: `ui_relay_run`, `ui_relay_run_phone` (`Client/UiTest/UiRelayRun`, `UiSpec.RelayRun`).
