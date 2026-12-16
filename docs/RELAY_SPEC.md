# Relay Runs

Spec for design doc 4.57 "Relay runs" (owner 2026-12-16, rules only; build after 4.53-4.56). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it. Values marked **proposed** or
**open question** are tunable. **Status: for the owner's review. No code until the owner approves this spec.**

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
   cameras follow it (the race camera, 4.12) and their HUD shows "LEG 2 of 3 — <name>". The NPC rival races the
   active runner exactly as in a solo run (one NPC known time per track; section 3).
4. **Hand-off.** At the active team's exhaustion the next player's lead runner appears at the same rail distance, with
   a 1 s hand-off flash (no pause in the NPC's time — **open question**: pause the NPC during the flash or not).
5. **End.** Exhausted (last team) or lost: everyone sees their own result card and returns to the spawn. Auto (4.3)
   does not restart a relay.

## 3. Server

- New `RelayService` (server) owns relay state: `{ Host, Players = {p1, p2, p3}, Leg, Track, Distance }`.
- It reuses `RaceService.NewRun` with a relay option rather than a second race loop: the rail, NPC timing,
  checkpoints and payout code stay single-sourced. At each finish it pays every relay player through the same
  cash-out path (4.15 checkpoint, 2.4 notice).
- Checkpoint and `BestTrack`: each player's own saved values update only for tracks won during their own leg
  (**proposed**; alternative: all players credit every track — **open question** for the owner).
- `RaceBestTimes` (ghost data, 4.54) is never written by a relay finish.
- Analytics: custom event `RelayStarted` (players count) and `RelayFinished` (tracks won); no funnel step.
- Remotes: `RelayInvite`, `RelayRespond`, `RelayStart`, `RelayLeave`; the server checks friendship, busy state and
  the 3-player cap on every call.

## 4. Party API (open question)

Roblox's Party API (`Player.PartyId`, `SocialService`) can tell when players joined together as a party. Using the
party as a second way to fill a relay lobby (no friend check needed) would change 4.57's "friends of the host" rule,
so it needs the owner's word first.

## 5. Tests (written red first when the build starts)

- Server: invite only to free friends; cap 3; hand-off at the same distance; leaving mid-leg skips to the next;
  last team exhausted ends the run; a loss ends it; each player paid the full pad value; own multipliers only;
  no `RaceBestTimes` write; no relay during duel/boss.
- UI: invite picker, accept card timeout, lobby strip, LEG banner, result card; desktop and phone.

## Open

- NPC pause during the hand-off flash (2.4).
- Checkpoint / BestTrack credit for tracks won in another player's leg (3).
- Party API as a lobby source (4).
