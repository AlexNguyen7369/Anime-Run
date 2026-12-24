# Spawn and Rolls

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/server/RunnerService.luau:5`, `src/server/ServerTest/Scenarios.luau` (`:1831`, `:1940`, `:2481`,
`:2660`, `:6062`, `:8067`, `:9156`, `:9409`, `:10399`), `src/client/UiTest/UiScenarios.luau:2239`.

Carried over from IVS (car -> character: "the car" in old comments is the player's runner; IVS "seat" has no
counterpart, the runner starts at once). It covers where a player stands on foot, how a run starts and stops, what a
run pays, turbo luck and the enlarged roll view. Section numbers match the citations.

## 1. Spawn area

- Players join and respawn on foot in the spawn area, and Stop sends them back there (`src/server/RunnerService.luau:5-8`,
  `:565-579`). DD 2 step 5: the exhausted team "returns to the spawn".
- Layout is DD 4.43 "Spawn showpiece" (line 616): "A 3-step stone terrace of radius 26, 20 and 14 (each step 0.8 tall,
  top at y 3.4) carries the SpawnLocation and the walk spawn on its top step ... Sizes are **proposed**; the
  arrangement is fixed." Code: `SpawnArea.TERRACE = { 26, 20, 14 }`, `TERRACE_STEP = 0.8`, `SPAWN_TOP` = 1 + 3 x 0.8
  = 3.4 (`src/shared/SpawnArea.luau:68-70`); the one `SpawnLocation`, neutral, no force field, on the terrace top
  (`:1868-1875`). Plaza positions and the floor (the square wider floor of DD 4.43 line 645 and its `FLOOR_REACH` are gone, replaced
  by DD 4.43 "Sakura Dojo Hub" item 9's round plateau: one floor at `SpawnArea.TOP_Y` out to the rim,
  `HubLayout.Plateau` / `HubLayout.RimAt`, no further west than `Plateau.MinX` -92, `src/shared/SpawnArea.luau:1018-1040`,
  `src/shared/HubLayout.luau:462`; amended to the code (owner 2026-12-24, "go ahead with your rulings to the questions")) are
  ruled in DD 4.43 and `docs/WORLD_REDESIGN_SPEC.md` 4 and 4.2 (fuller layout, owner 2026-11-25), as changed by DD 4.43
  "Hub layout H1" (owner 2026-11-30; WORLD_REDESIGN_SPEC 4.4): the World Portal on the right of the spawn facing at
  (-70.51, 2.70), Market, Shop and Index in one cluster behind the spawn, no potion merchant, and a blue outline track
  round the square floor (`SpawnArea.OutlineTrack`) with 3 client-only runners in place of the sky loop. These positions,
  the square floor and the terrace's L5 deck are replaced 2026-11-30 by design doc 4.43 "Sakura Dojo Hub" (owner; `docs/WORLD_REDESIGN_SPEC.md` 4.5,
  positions **proposed** until the Blender draft is approved); the code above holds until that build lands.
- Walk spawn: the terrace top at the plaza centre, root 3 studs above the top (`WALK_ROOT_HEIGHT`), facing the start
  gate (`src/shared/SpawnArea.luau:38`, `:140-144`; `src/server/RunnerService.luau:173-178`).
- Spawn scatter (DD 4.43 line 646, numbers **proposed**): "a player stands at the walk spawn when it is free and
  otherwise at a free spot of two rings round it on the spawn disc ... Players without a client (tests) stand at the
  walk spawn." Code: spacing 3.5 studs; rings of radius 4 (6 spots) and 8 (12 spots); the search starts at a random
  turn; with no free spot the spot farthest from every avatar (`src/shared/SpawnArea.luau:172-208`;
  `src/server/RunnerService.luau:180-198`).
- After a teleport to the walk spawn the server puts a real player's avatar back for 2 s whenever it is more than
  8 studs away horizontally, or more than 1.5 studs below the spot (a first join's avatar can land inside the terrace;
  commit cb38d6d1), because the client can undo one teleport (`PLACE_HOLD`, `PLACE_SLACK`, `PLACE_SINK`,
  `src/server/RunnerService.luau:36-41`, `:200-227`) (**proposed**).
- On foot the avatar walks at the player's walk speed (upgrade tree Walkspeed, base 16; `src/shared/UpgradeConfig.luau:19`).

## 2. Start is an event

- A run starts from the Auto toggle (`Remotes.SetAutoRace`; DD 4.40 "Auto state") or by walking onto the StartPad under
  the torii (DD 2 step 3: "Start a run on the start pad"). Both go through `RunnerService.SetAutoRace`
  (`src/server/RunnerService.luau:430-450`, `:547-563`).
- The start is one step: the runner is built at Track 1's start line (or the checkpoint track, DD 4.15), the hidden
  avatar is welded inside its Torso, and the run starts on the same frame. It never paths from the spawn area
  (`:274-327`). The owner's IVS bug of 2026-10-01 ("Stop then Auto Race quickly made the car path from the spawn area")
  is the reason for this rule (`src/server/ServerTest/Scenarios.luau:1940-1941`, `:2660-2666`).
- Player attribute `RaceEvent`: `Racing` while a run is on, `Off` on foot, `Teleporting` only while a duel runner waits
  at its start (`src/server/RunnerService.luau:261-268`, `:319-326`). `AutoRacing` is the state the Auto button shows.
- The last request wins: a new start or stop bumps a generation counter, so an older pending start never runs
  (`:260-268`, `:430-450`).
- Limits:

| Limit | Value | Ref |
|---|---|---|
| Auto toggle requests from one player | 1 per 1 s (`TOGGLE_COOLDOWN`; DD 4.40 "No spin during the 1 s press lock") | `src/server/RunnerService.luau:31`, `:597-608` |
| StartPad after any start or stop | 2 s (`START_COOLDOWN`, **proposed**) | `src/shared/SpawnArea.luau:37`; `src/server/RunnerService.luau:559` |
| Auto restart after an exhausted run | 3 s (`RESTART_DELAY`, **proposed**, DD 4.3 line 91 and change log line 1332) | `src/server/RunnerService.luau:32`, `:455-464` |

- No start while dead, before the save has loaded, while `Travelling` (World travel), or (pad and remote) during a boss
  event (`src/server/RunnerService.luau:439-440`, `:547-555`, `:597-600`).
- A start that fails puts the avatar back on foot, visible, with `AutoRacing` off (lifecycle audit LC-10,
  `src/server/RunnerService.luau:344-357`).

## 3. Track payouts

DD 2 step 4 (owner 2026-11-10, "replaces the run bank / UNBANKED"): "Each track won pays its pad value straight into
Money as the team crosses that track's finish (checkpoint), with a short "Cashed out +$X" notice". DD 2 step 5 sets
exhaustion, stop and loss.

- NPC runs (every player run): a won track pays `floor(MoneyService.Quote(player, pad) x CheckpointConfig.Bonus)` at
  its finish and sends `{ Kind = "CashOut", Amount, Track }` (`src/server/RaceService.luau:16-19`, `:394-416`,
  `:579-587`). There is no bank, no `Unbanked` attribute and no cash-out at run end.
- Exhausted team: the current track's pad value x covered share x `EXHAUSTION_SHARE` (1.0, **proposed**; the "placeholder" note is only a code comment) x the
  checkpoint bonus (`src/server/RaceService.luau:822-839`; `src/shared/StaminaConfig.luau:23`).
- Stop, death, leave: nothing more is paid (`src/server/RunnerService.luau:447-448`).
- Loss: nothing for that track; earlier payouts stay (DD 2 step 5).
- A run without NPC (tests only) pays each pad directly as the runner passes it (`payPads`,
  `src/server/RaceService.luau:659-680`).
- Admin `/tp` (`run:JumpToTrack`) pays nothing: pads before the target count as paid for this pass and the race in
  progress is dropped with no result (`src/server/RaceService.luau:772-807`; owner 2026-11-10 per
  `src/server/ServerTest/Scenarios.luau:10399`).

## 4. Turbo luck

DD 3 (line 42, the auto-roll row): "Auto-roll every 3 s (placeholder), turbo luck every 10th roll x30 (placeholder; x10
until 2026-11-20), rarest-first roll check `min(1, luck / Chance)`".

| Value | Code | Status |
|---|---|---|
| Roll interval 3 s | `GachaConfig.ROLL_INTERVAL` (`src/shared/GachaConfig.luau:9`) | **placeholder** (DD 3) |
| Turbo every 10th roll | `GachaConfig.TURBO_EVERY`, `UpgradeConfig.BASE_TURBO.Every` (`src/shared/GachaConfig.luau:14`; `src/shared/UpgradeConfig.luau:20`) | **placeholder** (DD 3) |
| Turbo luck x30 | `GachaConfig.TURBO_LUCK`, `UpgradeConfig.BASE_TURBO.Multi` (`src/shared/GachaConfig.luau:15`; `src/shared/UpgradeConfig.luau:20`) | **placeholder** (DD 3) |
| Fastest interval 2 s; 1 s with 2x Auto-Roll | `UpgradeConfig.MIN_ROLL_INTERVAL` (`src/shared/UpgradeConfig.luau:17`); `src/server/GachaService.luau:1154-1159` | DD 4.39 line 556 |

- The live count is the saved `TurboCount`: each roll advances it; the roll that reaches the tier's `Every` rolls at
  luck x the tier's `Multi` and resets it (`src/server/UpgradeService.luau:158-172`). Upgrade tree Turbo tiers change
  `Every` and `Multi` (`docs/UPGRADE_TREE_SPEC.md`). The bar shows `TurboCount` of `TurboEvery`.
- A roll refused at a full bag leaves `Rolls` and `TurboCount` unmoved (DD 4.41; `src/server/GachaService.luau:442-458`).
- Auto-roll loop: one tick per interval while `AutoRoll` is on, not during a starter pick, a boss event (DD 4.37 line
  513) or a trip; the wait after a roll grows by the roll animation's extra pause (DD 4.31 line 411)
  (`src/server/GachaService.luau:1161-1212`). A tick makes 1 roll plus one per Extra Roll pass (DD 4.39 line 557);
  the rarest plays (`:543-574`).
- A save with 0 rolls starts with `AutoRoll` off until the tutorial turns it on (DD 4.21 lines 286-289;
  `src/server/GachaService.luau:733-746`).

## 5. Roll showcase

The enlarged roll view (`RollShowcase` ScreenGui, `src/client/RollToast/Ui/RollShowcase.luau`, driven by
`src/client/RollToast/init.client.luau`). Look and timings: DD 4.31, DD 4.40 and `docs/ROLL_ANIMATION_SPEC.md` "Views";
this section keeps only what the tests cite.

- Clicking the compact roll at the top centre opens it; an emphasized roll (DD 4.40, `GachaConfig.IsEmphasized`) opens
  it by itself and drops back to compact after the roll (`src/client/RollToast/init.client.luau:7-13`, `:854-873`).
- Opening closes Index, Stats, Settings and Rebirth, shows the dim backdrop and blur and hides the racer HUD (and so the
  race map) (`:1003-1015`).
- It holds the AUTO toggle (`Remotes.SetAutoRoll`, labels "AUTO: ON" / "AUTO: OFF"; it does not close the view) and
  "Tap anywhere to close"; a click on the backdrop closes it (`src/client/UiTest/UiSpec.luau:373-386`, `:459`).
- It draws above the HUD and duel UI and below the loser screen (`DisplayOrder` 14,
  `src/client/RollToast/init.client.luau:68`).

## Open

- `src/server/GachaService.luau:429-430` says "x5 every 10th roll with no Turbo tier". DD 3: "turbo luck every 10th
  roll x30 (placeholder; x10 until 2026-11-20)". The code value is x30 (`src/shared/UpgradeConfig.luau:20`); only the
  comment is stale. No ruling id.
- `src/server/RunnerService.luau:5-8` names the "Auto Race" button (`Client/AutoRaceButton`) and "Stop Auto". DD 4.31:
  "Auto race is a toggle labelled "Auto"; the top-centre Auto Race button is gone". `src/client/AutoRaceButton.client.luau`
  is dormant (`AutoRaceButton.meta.json` `Disabled: true`); comment and dead file only. No ruling id.
- Two turbo sources: `GachaConfig.IsTurbo` / `TurboProgress` count by `Rolls` (`src/shared/GachaConfig.luau:129-136`),
  while live rolls use `TurboCount` (`src/server/UpgradeService.luau:158-172`). Same result for a save that never changed
  Turbo tier; owner or lead to confirm `TurboCount` is the rule.
