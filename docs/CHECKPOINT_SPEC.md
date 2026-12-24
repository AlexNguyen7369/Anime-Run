# Sensei checkpoints

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/client/UiTest/UiContracts.luau:88`, `src/server/ServerTest/UiTestSetup.server.luau:1748`.

Code: `Shared/CheckpointConfig` (rules and numbers), `Server/CheckpointService` (the remote), `Server/RaceService`
(start, loss, loop, bonus), `Client/CheckpointUi` (Tracks panel), `Client/CheckpointBonusPopup`, `Shared/SpawnArea`
(the sensei and his prompt). Tests: `Phase2Tests.luau` checkpoint block (from line 1438), UiSpec `checkpoint_*`
(`src/client/UiTest/UiSpec.luau:4330-4439`), StaminaTests and Scenarios payout checks.

## 1. Rule (DD 4.15, lines 224-243; DD 3 line 37)

- "The plaza sensei opens the Tracks panel, one scrolling list of long horizontal cards, one per track (owner
  2026-11-04, replaces the card grid and detail pane)."
- "Clicking an open card picks it as the player's **checkpoint**, the track their runs start on
  (`Remotes.SetCheckpoint`, server-validated). The current checkpoint's card is marked. A locked card stays dimmed
  with its lock, and clicking it picks nothing."
- "Track 1 is always open. Track n opens once Track n-1 is beaten (`BestTrack >= n - 1`)."
- "The pick is saved (`Checkpoint`) and clamped to what is open. A run starts on the checkpoint track; a loss sends the
  runner back to the start of the checkpoint track; after the last track the run loops back to it."
- DD 3 (line 37), track chain row: "after the last track the run loops back to its checkpoint track (4.15; replaces
  "loops back to Track 1", CORE-10) (owner 2026-11-30, approved as recommended)".
- "**Checkpoint bonus**: in one run, each track won after the checkpoint track pays its pad cash x
  `min(BONUS_CAP, 1 + BONUS_PER_TRACK x k)`, k = tracks past the checkpoint track (placeholders +10% per track, cap
  x3, owner 2026-11-20, was x2; `CheckpointConfig`). The checkpoint track itself pays x1. k restarts when the runner
  goes back to the checkpoint (loss, loop) or the run ends (stop, team exhausted)."
- "A won track that paid the bonus shows a popup "CHECKPOINT BONUS x1.2 · $paid" (placeholder art and timing: 0.25 s
  in, 1.5 s hold, 0.5 s out; client-only display)."

## 2. Open tracks and the pick (server)

- Highest pickable track = `max(1, min(BestTrack + 1, number of tracks))` (`src/shared/CheckpointConfig.luau:25-27`).
  A track is open when it is a whole number from 1 to that (`:29-34`).
- `Remotes.SetCheckpoint(n)` (`src/server/CheckpointService.luau:19-44`). Replies, in order:

| Reply | When | Status |
|---|---|---|
| `false, "Loading"` | save not loaded (`DataLoaded` off) | **proposed** |
| `false, "Locked"` | n is not open | DD 4.15 |
| `false, "Please wait"` | within 0.5 s of the last accepted pick (`PICK_COOLDOWN`, `CheckpointConfig.luau:8`) | **proposed** |
| `true` | sets the attribute `Checkpoint` = n | DD 4.15 |

- The track count is the race route's (`src/server/CheckpointService.luau:13-16`). World 2 has its own route,
  `BestTrack` and `Checkpoint` (DD 4.47 lines 906-907; `src/shared/WorldConfig.luau:19`).
- Save: `Checkpoint` is saved and loads as a whole number of at least 1 (default 1)
  (`src/server/PlayerData.luau:303`, `:614`). It is clamped to the open tracks when it is used, not when it is
  stored: `Effective(checkpoint, BestTrack, count)` (`src/shared/CheckpointConfig.luau:37-39`).

## 3. Tracks panel (UI)

- Opened by the sensei's ProximityPrompt `OpenCheckpoints` ("Tracks", "Track overview", 10 studs,
  `src/shared/SpawnArea.luau:2215-2222`, `src/shared/CheckpointConfig.luau:15`); the prompt toggles the panel
  (`src/client/CheckpointUi.client.luau:378-383`). The sensei stands at world (-85.7, 40.0), flanking the Race Start
  gate's right end (**proposed**; WRS 4.5 draft 2, approved with DD 4.43 "Sakura Dojo Hub" item 9, confirmed by the
  owner 2026-12-24, "go ahead with your rulings to the questions"; was (-80.0, 57.9), DD 4.43 "Spawn showpiece"; `src/shared/CheckpointConfig.luau:9-11`).
- The panel uses `PanelFrame.Attach` with theme "Checkpoints" and title "Tracks" (owner 2026-10-20,
  `src/client/CheckpointUi.client.luau:89`; pinned `src/client/UiTest/UiContracts.luau:88-90`). Look: DD 4.46 Scroll
  Dojo (paper slips, vermilion rim on the checkpoint's card; `src/client/CheckpointUi.client.luau:27-35`).
- One card per track, in track order. A card shows only (DD 4.15 lines 226-228; `src/client/CheckpointUi.client.luau:163-283`):
  - the track number on a diamond;
  - a screenshot of the track's road (`TrackCards[n].Road`, no 3D render);
  - the biome's in-game name;
  - the definition (`TrackCards[n].Blurb`; copy in `TRACKS_AND_BIOMES_SPEC` "Track card definitions", proposed);
  - "RECOMMENDED SPEED " + the lowest whole speed above the enemy's cruise, `floor(enemy speed) + 1`
    (`src/shared/NpcConfig.luau:79-81`; **proposed** per DD 4.15 line 233);
  - "ENEMY " + the enemy's name.
- The current checkpoint's card (the effective one) shows a "YOUR CHECKPOINT" chip and a vermilion rim
  (`src/client/CheckpointUi.client.luau:349-361`).
- A locked card gets a paper wash at 0.4 transparency, a lock seal and "Beat Track n-1"
  (`src/client/CheckpointUi.client.luau:253-277`). Clicking it sends nothing and the hint reads "Beat Track n-1 first"
  (`:139-145`).
- Clicking an open card that is not the current one calls `SetCheckpoint(n)`; the current card sends nothing. A refusal
  shows the server's reason in the hint (`src/client/CheckpointUi.client.luau:139-159`). The card marks only follow the
  server's `Checkpoint` / `BestTrack` attributes (`:372-377`).
- Hint line (footer, moved under the header): "Click a track: your runs start there. Tracks past it in one run pay a
  bonus." (`src/client/CheckpointUi.client.luau:107`, wording **proposed**).
- Closes with X or an outside click (`src/client/CheckpointUi.client.luau:364-368`).

## 4. Runs: start, loss, loop

- Every NPC run starts on `RaceService.StartTrackFor(player)` = the effective checkpoint
  (`src/server/RaceService.luau:1202` in `NewNpcRun`, `StartTrackFor` `:1207-1210`). A start past Track 1 jumps the
  runner to that track (`NewRun`, `if npcMode and startIndex > 1`, `:818-819`).
- Loss: the runner goes back to the start of the checkpoint track at once, stamina refills from slot 1, and a `Reset`
  event names the checkpoint track and the lost track (`finishRace`'s loss branch, `src/server/RaceService.luau:645-655`,
  through `backToStart` and `startAgain`, `:525-537`).
- Win on the last track: the run loops back to the checkpoint track (`finishRace`'s win branch with `options.Loop`,
  `src/server/RaceService.luau:630-637`, `startAgain`). This is the
  DD 3 rule (CORE-10); the audit's test `loop_returns_to_checkpoint` pins it.

## 5. Checkpoint bonus

- `Bonus(k) = min(BONUS_CAP, 1 + BONUS_PER_TRACK x k)`, k = run track index - checkpoint track index
  (`src/shared/CheckpointConfig.luau:42-44`; `finishRace`, `src/server/RaceService.luau:579`).

| Constant | Value | Status | Code |
|---|---|---|---|
| `BONUS_PER_TRACK` | 0.1 (+10% per track) | **placeholder**, DD 4.15 line 239 | `CheckpointConfig.luau:17` |
| `BONUS_CAP` | 3 (x3) | **placeholder**, DD 4.15 line 240 | `CheckpointConfig.luau:18` |

- A won track pays `floor(MoneyService.Quote(pad) x Bonus(k))` into Money at its finish (`finishRace`, `src/server/RaceService.luau:579-585`).
  The checkpoint track itself has k = 0 and pays x1.
- k restarts because the run restarts at the checkpoint track index on a loss or loop, and a new run starts there.
- The exhaustion share (team exhausted) is also multiplied by `Bonus(k)` of the track being raced
  (`payShare`, `src/server/RaceService.luau:822-839`). See Open.
- World 2 applies the same bonus (`docs/WORLD2_SPEC.md` line 225).

## 6. Bonus popup

- On a `Result` win event with `Bonus > 1`, the client shows "CHECKPOINT BONUS x<bonus> · $<paid>" (the multi and
  amount in gold) below the biome welcome popup (`src/client/CheckpointBonusPopup.client.luau:92-107`).
- Timing 0.25 s in, 1.5 s hold, 0.5 s out (`src/client/CheckpointBonusPopup.client.luau:14`), **placeholder** per DD
  4.15 line 243. Client-only; it plays the "CheckpointBonus" feedback toward the Money counter when it paid
  (`:75`).

## Open

- The exhaustion share is multiplied by the checkpoint bonus (`payShare`, `src/server/RaceService.luau:836-837`). DD 4.15 gives the
  bonus to "each track won after the checkpoint track"; DD 2 step 5 pays "the per-distance share of the current
  track" and says nothing about the bonus. Not a contradiction found, but no rule covers it; `docs/WORLD2_SPEC.md`
  line 225 assumes it. Owner to confirm. No ruling id.
