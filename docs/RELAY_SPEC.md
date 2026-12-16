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
- `RaceBestTimes` (ghost data, 4.54) is never written by a relay finish.
- Analytics: custom event `RelayStarted` (players count) and `RelayFinished` (tracks won); no funnel step.
- Remote: one `Remotes.Relay` RemoteEvent (the duel pattern, section 6); the server checks friendship, busy state and
  the 3-player cap on every call.
- Server notes (all **proposed**, relay server build 2026-12-16):
  - Each leg is its own `RaceService.NewRun` on that player's held runner, with `options.Relay`. The next leg resumes
    the same distance, track and race clock (the NPC's `ServerStart` and known time carry over), so the rail, NPC
    timing and payout code stay single-sourced.
  - Waiting players are held at Track 1's start (6 studs apart in leg order); a player whose leg ended is held there
    again until the end.
  - Win extras of a track (track and first-clear Gems, the win boost, an event drop, the Races quest, badges) go to
    the active leg's player only, with the checkpoint and `BestTrack`; pad pay goes to everyone (**proposed**, lead
    reading 2026-12-16, follows 4.57 (b)).
  - Checkpoint bonus (4.15): a relay is one run from Track 1 for everyone, whatever each player's saved `Checkpoint`,
    so k counts from Track 1 and a hand-off does not restart it (a hand-off is not a run end); a loss or the end of the
    relay ends the run (**proposed**, relay server build 2026-12-16).
  - Friendship (4.50) is checked at `Invite`, again at `Respond` (accept) and for every member at `Start`; busy state and
    the cap at every call (**proposed** reading of "on every call").
  - Analytics `RelayStarted` (`Players - n`) and `RelayFinished` (`Tracks - n`) are sent once for each relay player.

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
- `Result` `{ Won = tracks won, Banked = this player's money from the relay, Lost = true|false }`: to each player at
  the end.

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
- Stop or death mid-relay: that player is out, gets their `Result` at once and no later pay (**proposed**, open for
  the owner: 4.57 says a player who stops "is skipped" but not whether they are still paid for later wins); if they
  were running, the next player takes over at the same distance.

Player attributes (server sets, client reads; all cleared when the relay ends):
- `RelayState` = `"Lobby"` | `"Running"`; `RelayHost` = host userId.
- `RelayLeg`, `RelayLegs` (numbers) and `RelayActive` (active runner's userId) while Running. Spectators' cameras follow
  the runner whose `Owner` is `RelayActive`.

Tests: server scenario `relay` (ServerTest + lune target, both worlds); UI scenarios `ui_relay_lobby` (picker, accept
card, lobby strip) and `ui_relay_run` (LEG banner, hand-off flash, spectator camera, result card), desktop and phone.

## 7. In-run client (all **proposed**; `Client/RelayRun`, agent 1, 2026-12-16)

- Banner: "LEG n of m — <name>" (the active runner's display name, "Racer" when they left) on a lacquer plate with the
  gold rim at the top centre of the panel band, 26 px heading text with the dark outline, sized to the text; shown while
  `RelayState` is `Running`, from `RelayLeg`, `RelayLegs` and `RelayActive`. A skipped leg jumps (section 6).
- Hand-off flash: at each `Handoff` after the first, a light white veil (60% clear, fading out) with "HAND-OFF!" for
  1 s; display only, it takes no input and nothing waits for it (design doc 4.57 (a)). Under Reduced Motion the veil
  does not show, only the text.
- Camera: while `RelayState` is `Running`, the race camera (4.12) follows the drawn runner whose `Owner` is
  `RelayActive` (the player's own runner on their own leg); it goes back to the avatar when the relay ends or when this
  player's own `Result` arrives (Stop or death: out while the others continue).
- Ghost: none while `RelayState` is set; setting it removes one (4.54).
- Result card: RELAY COMPLETE (the last team exhausted) or RELAY LOST, "Tracks won: N", "Banked: $X" (HudFormat), on a
  lacquer card in the middle of the panel band; it hides by itself after 6 s and takes no input. It stands in for the
  exhausted popup in a relay.
- One layout scale, never under 0.82, so the 16 px body (design doc 4.42) stays over 13 px and the outlined text over 16 px on a phone
  (4.42). Studio tests: `ui_relay_run`, `ui_relay_run_phone` (`Client/UiTest/UiRelayRun`, `UiSpec.RelayRun`).
