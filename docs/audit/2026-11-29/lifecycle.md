# Lifecycle, leaks and error handling audit

Repo `/home/dev/Anime-Run`, commit `a1e72285`. Read-only. Every finding below was traced in the code at the lines given.
"Confirmed by trace" means the sequence follows from the code alone. "Plausible" means the code has no guard, but I did
not find an input that triggers it today.

## Scope and what was checked

- Server: every file in `src/server` except `ServerTest`. Read in full: `Main.server`, `PlayerData`, `RunnerService`,
  `RaceService`, `BossEventService`, `DuelService`, `WorldTravel`, `ShopService`, `GiftService`, `PassService`,
  `LeaderboardService`, `BiomeAssets`, `TrackBuild`. Read in part (lifecycle points only): the other services.
- Shared: `LateData`, `WorldSave`, `BossDodge` load path.
- Client: `LoadingScreen`, `RunnerView`, `RunnerVisual`, `SidekickFollower`, `RunnerEffectMotion`, `VipTitle`,
  `BossArenaView`, and grep sweeps of all of `src/client` for `WaitForChild`, `InvokeServer`, frame-signal connects,
  `CharacterAdded`, `ScreenGui` and `ResetOnSpawn`.
- Not run: Studio, the Studio harness. Offline only: a lune script that read `ResetOnSpawn` from the three `.rbxm`
  files, and a script that looked for top-level cyclic requires.

## Checked and found sound

- Cyclic requires: none at the top level of `src/server` or `src/shared`. The known cycles use call-time requires.
- `ResetOnSpawn`: false on all 8 authored ScreenGuis and on all 16 created in client code. Client scripts live in
  StarterPlayerScripts and read `player.Character` at use, so a respawn does not strand them.
- `RaceService` runs: each has its own `PreSimulation` connection, disconnected in `run:Destroy()`, and destroys itself
  when its runner leaves the DataModel (`RaceService.luau:682-685`).
- `RunnerService`: `CharacterAdded` is wired per player and handles every spawn; `Died` is wired per character; stale
  attaches are stopped by the generation counter.
- `WorldTravel`: every yield has a timeout and a failure path; `TeleportAsync` is in `pcall`.
- DataStore, MarketplaceService, PolicyService, TeleportService, InsertService and AssetService calls: all in `pcall`.
- `LoadingScreen`: capped at 90 s. `LateData.Get` hangs are already handled at the call sites.
- Boss lane routes are cached per arena, so `ReplicatedStorage.RunRoutes` does not grow per event.

## Count by severity

| Severity | Count |
|---|---|
| Critical | 0 |
| High | 1 |
| Medium | 6 |
| Low | 5 |

---

## LC-01 (high): the leave save waits behind a yielding leaderboard write, and shutdown does not wait for it

- Where: `src/server/PlayerData.luau:586-601`, `src/server/LeaderboardService.luau:264-266` and `:124-126`.
- Sequence:
  1. `PlayerRemoving` runs the leave hooks one after another, then `release(player)` (`PlayerData.luau:586-591`).
  2. The last hook is `LeaderboardService.Write` (`LeaderboardService.luau:264`). It calls `store:SetAsync` on an
     OrderedDataStore (`:125`), which yields. It runs for every player who owns one rolled character
     (`score > 0`, `:122`).
  3. `saving[player]` is only set inside `PlayerData.Save` (`PlayerData.luau:499`), after the hook returns.
  4. When the last player leaves, the server closes. `BindToClose` (`:592-601`) finds no players and an empty
     `saving` table, so it returns at once. The handler still waiting in `SetAsync` is dropped.
- Effect: the last player's leave save never runs. Progress since the last autosave (up to 60 s) is lost. The session
  lock stays in the record, so a rejoin inside `LOCK_TIMEOUT` (120 s) waits at `PlayerData.luau:250-262` with every
  remote refused as "loading".
- Second effect, same cause: the session lock does not separate two sessions on the same server (same `SessionId`,
  `:88-94`) and `saving` is keyed by the Player instance. A player who rejoins the same server while the old instance
  is still in the hook loads the record from before the leave save. The next autosave then overwrites the leave save.
- Confidence: the ordering is confirmed by trace. That the engine closes before `SetAsync` returns is plausible (it
  depends on DataStore latency), not observed.
- Fix in one line: mark the player as saving before the hooks run, or run the leaderboard write after the release save.
- Test: `leave_save_not_behind_leaderboard`
  - Lives in: new `src/server/ServerTest/LifecycleTests.luau`, registered in `Scenarios.luau`; needs no engine, so it
    also runs with `lune run tools/lune/server_scenarios 1 LifecycleTests.leave_save_not_behind_leaderboard`.
  - Setup: `PlayerData.SetStore(H.store({ Player_9901 = { Money = 5, Version = 19 } }))`. `LeaderboardService.SetStore`
    with a store whose `SetAsync` yields until the test sets a flag. Fake player 9901 loaded with `PlayerData.Load`,
    given one rolled character, Money set to 777.
  - Steps: run the leave path for the player in a new thread (the body of the `PlayerRemoving` handler; it needs a
    seam such as `PlayerData.Leave(player)`, so the first check is `leave_api_exists`). Do not release the gate.
  - Assertion: straight after the call returns to the test, `store.updates == before + 1`,
    `store.data.Player_9901.Money == 777` and `store.data.Player_9901.Lock == nil`. Today `updates` is unchanged.

## LC-02 (medium): the leave save is tried once

- Where: `src/server/PlayerData.luau:440-487` and `:579-585`.
- Sequence: `release()` sets `releasing[player]` and calls `PlayerData.Save` once. If `UpdateAsync` throws, `save`
  returns false (`:487`) and nothing tries again. A load is tried 3 times (`LOAD_RETRIES`, `:52`); a leave save is not.
  `BindToClose` only waits for saves in flight (`:598`).
- Effect: one DataStore error at the moment a player leaves loses up to 60 s of progress and leaves the session lock
  for up to 120 s.
- Confidence: confirmed by trace.
- Fix in one line: retry a failed release save a bounded number of times, inside the shutdown window.
- Test: `release_save_retries_store_error`
  - Lives in: `LifecycleTests.luau` (lune-runnable).
  - Setup: `H.store` with a record for 9902; a wrapper that makes the next `UpdateAsync` throw once, then succeed.
    Fake player loaded, Money set to 321.
  - Steps: run the leave path (same seam as LC-01) and wait for it to return.
  - Assertion: `store.data.Player_9902.Money == 321` and `store.data.Player_9902.Lock == nil`. Today Money is the
    loaded value and `Lock.Id` is this session.

## LC-03 (medium): `loading[player]` is never cleared, so no departed player is ever collected

- Where: `src/server/PlayerData.luau:565-571`.
- Sequence: `onPlayer` sets `loading[player] = true` in a plain table held by the `PlayerAdded` connection. Nothing
  removes the entry. The key is a strong reference to the Player.
- Effect: every Player who ever joined stays referenced for the server's life. This also defeats every weak-keyed
  per-player table that relies on collection: `SidekickService.state` (`SidekickService.luau:19`), `RelicService.state`
  (`:21`), `QuestService.state` (`:9`), `RaceTimeService.records` (`:5`), `PlayerData.giftReceipts` (`:60`) and the
  `lastRequest` tables. Memory grows with every join on a long-lived server.
- Related, smaller: `RunnerService.SetAutoRace(player, false)` writes `generation[player]` again after `forget`
  cleared it (`RunnerService.luau:394-397`). `DuelService.finish` does this for a player who left mid-duel
  (`DuelService.luau:127`) when its `PlayerRemoving` handler runs after RunnerService's.
- Confidence: confirmed by trace.
- Fix in one line: clear `loading[player]` when the load ends or the player leaves.
- Test: `player_tables_released_on_leave`
  - Lives in: `LifecycleTests.luau`.
  - Setup: in-memory store; a fake player run through the join path, then the leave path.
  - Steps: after the leave save returns, read a new debug counter `PlayerData.Tracked()` (the count of players held in
    `loading`; first check `tracked_api_exists`). For the second site: start a duel between two fake players, call
    `RunnerService`'s leave hook for one, then `DuelService.PlayerLeft`, wait one Heartbeat.
  - Assertion: `PlayerData.Tracked() == 0`; and `RunnerService.SetAutoRace(left, false)` leaves
    `RunnerService.IsTracked(left) == false` (new read-only seam). Today the first is 1 and the second true.

## LC-04 (medium): an error while applying a loaded save leaves the player loading forever

- Where: `src/server/PlayerData.luau:193-220`, `:294`, `:571`.
- Sequence: `PlayerData.Load` runs under `task.spawn` with no `pcall`. It takes the session lock (`:231-240`), then
  calls `apply` (`:294`), which calls 12 services' `Apply`. A throw in any of them ends the thread before
  `DataLoaded` (`:299`) and without `DataFailed`.
- Effect: the player is neither loaded nor failed. Every remote refuses ("Data not loaded"), the auto-roll loop waits
  forever (`GachaService.luau:1275`), nobody is kicked in World 1 (only World 2 kicks, `WorldTravel.luau:356-359`), and
  the lock is held until 120 s after they leave. No save is written, so no data is lost.
- Confidence: plausible. The `Apply` functions I read sanitise their input; I found no save that makes one throw.
- Fix in one line: `pcall` the apply step and treat a failure as `DataFailed` (kick, lock handed back).
- Test: `load_apply_error_fails_cleanly`
  - Lives in: `LifecycleTests.luau` (lune-runnable).
  - Setup: store with a valid record for 9904. Replace `RelicService.Apply` with a function that errors; restore it
    in cleanup.
  - Steps: `local ok, loaded = pcall(PlayerData.Load, player, 9904)`.
  - Assertion: `ok == true`, `loaded == false`, `player:GetAttribute("DataFailed") == true`,
    `player:GetAttribute("DataLoaded") == nil`, and `store.data.Player_9904.Lock == nil`. Today `ok` is false and the
    record keeps the lock.

## LC-05 (medium): an error building one late track leaves every later track unbuilt, and runs wait on them forever

- Where: `src/server/Main.server.luau:263-283`; `src/server/RaceService.luau:417-421` and `:690-694`.
- Sequence: tracks 6-10 are built in a `while` loop on the main script thread with no `pcall`. A throw in
  `buildTrack`, `Prune` or `SnapToTerrain` for one track ends the loop. That track and all not yet built keep
  `TrackBuild` pending (`TrackBuild.SetPending(number, nil)` at `:281` is never reached).
- Effect: a run that reaches a pending track calls `hold()` and waits for `TrackBuild.IsBuilt`, which never turns
  true. The runner stands at the gate under "Loading next track"; stamina and the race clock are paused, so the run
  never ends by itself. Stopping and restarting leads to the same gate.
- Confidence: plausible (needs a throw in a biome build; the World 2 drafts are the files that change most).
- Fix in one line: `pcall` each late track's build and always clear its pending flag.
- Test: `late_track_error_releases_hold`
  - Lives in: `LifecycleTests.luau`. The loop is inline in `Main.server`, so the test needs it moved to a function,
    for example `TrackBuild.BuildLate(remaining, buildOne)` (first check `build_late_api_exists`).
  - Setup: `TrackBuild.SetPending(6, true)`, `SetPending(7, true)`. `buildOne` errors for 6 and succeeds for 7.
  - Steps: call `TrackBuild.BuildLate({ 6, 7 }, buildOne)`.
  - Assertion: the call returns without error, `TrackBuild.IsBuilt(7) == true` and `TrackBuild.IsBuilt(6) == true`
    (a failed track must not hold runs). Today the equivalent loop stops at 6 and both stay pending.

## LC-06 (medium): server start-up is one thread; a failed step leaves a server that accepts players but cannot serve them

- Where: `src/server/Main.server.luau:113-244`.
- Sequence: about 25 start-up steps run in order with no isolation (only `PlazaAccents` is in `pcall`, `:151-158`).
  `PlayerData.Start()` is at `:144`, after five track builds, the plaza, `BossGuide`, `BossGate`, `WorldTravel`,
  lighting, `RaceService`, `WeatherService` and `CharacterModelService`. `ShopService.Start()` (which sets
  `MarketplaceService.ProcessReceipt`, `ShopService.luau:397`) is at `:242`.
- Effect: a throw before `:144` means no save ever loads and nobody is kicked. A throw before `:242` means receipts
  are never processed on that server and every later remote is missing, so client scripts wait in `WaitForChild`
  with no error. The server stays up and keeps taking players.
- Confidence: plausible (needs a throw in a start-up step).
- Fix in one line: start `PlayerData` and `ShopService` first and isolate each later step, or shut the server down on
  a failed required step.
- Test: `boot_isolates_failed_step`
  - Lives in: `LifecycleTests.luau`. Needs the start-up list as data, for example `Boot.Run(steps)` (first check
    `boot_api_exists`).
  - Setup: three steps: `{ Name = "A", Required = false, Fn = error }`, `{ Name = "PlayerData", Required = true, Fn = mark }`,
    `{ Name = "Shop", Required = true, Fn = mark }`.
  - Steps: `local report = Boot.Run(steps)`.
  - Assertion: both `mark` functions ran, and `report.Failed` equals `{ "A" }`. Today the first error ends the script.

## LC-07 (medium): one member's error stops the boss event for everyone, and it never ends

- Where: `src/server/BossEventService.luau:1075-1160` (`tick`), `:1181-1203` (`Advance`), `:1269-1276` (the loop),
  `:1039-1065` (`End`).
- Sequence: the scheduler calls `safely(BossEventService.Advance)` every 0.25 s. `tick` loops over all members with
  no isolation per member (`chargeMoves`, `chargeMinion`, `statusJson`, `RecordHit`, `TeamDamage`). A throw for one
  member ends `tick` before the end checks (`:1155-1159`) and ends `Advance` before the next event is scheduled
  (`:1189-1197`). The same state throws again on the next tick.
- Effect: the event never times out, no later event starts on that server, and every member keeps `BossEvent = true`,
  which refuses Auto Race (`RunnerService.luau:556`) and stops auto-rolls (`GachaService.luau:1072`).
- Same shape in `End()`: `release` is called for each member with no isolation (`:1049-1051`), after `event = nil`.
  A throw for one member leaves the rest with `BossEvent = true` while `Leave` returns early because there is no event
  (`:989-993`), so `BossEventLeave` cannot free them.
- Confidence: plausible. I found no input that makes a member throw today.
- Fix in one line: isolate each member's work in `tick` and `End`, and always reach the end checks.
- Test: `boss_tick_isolates_member_error`
  - Lives in: `src/server/ServerTest/BossEventTests.luau` (the event's contract file).
  - Setup: `SetClock`; start an event with two fake members A and B past the intro; replace
    `BossEventService.Hooks.DamageMulti` with a function that errors when called with A's `Spared` table.
  - Steps: `BossEventService.Advance(t)` at a time when both hit, then `BossEventService.Advance(endsAt + 1)`.
  - Assertion: `BossEventService.DamageOf(B) > 0` after the first call; after the second,
    `BossEventService.State().Phase == "Idle"` and `B:GetAttribute("BossEvent") == nil`. Today B's damage is 0 or the
    phase stays "Fight".

## LC-08 (low): server loops that die on their first error

- Where and effect:
  - `src/server/GachaService.luau:1062-1090`: a throw in `RollTick` ends that player's auto-roll thread.
    `autoRolls[player]` stays set (`:1279`), so it is never started again that session.
  - `src/server/LeaderboardService.luau:270-277`: a throw in `Refresh` (for example `stats.Odds`, `:204-206`) ends the
    board refresh for the server's life.
  - `src/server/WeatherService.luau:115-122`: a throw in `Tick` ends weather for the server's life.
  - `src/server/SidekickService.luau:456-461`: a throw in `publishRotation` freezes the published summon rotation.
- Confidence: plausible.
- Fix in one line: `pcall` each loop body and warn.
- Test: `auto_roll_survives_roll_error`
  - Lives in: `LifecycleTests.luau`.
  - Setup: loaded fake player with AutoRoll on; a `roller` whose first `NextNumber` call errors and later calls return
    0.999999; the roll interval as short as the tests already make it (or wait three real intervals).
  - Steps: `local handle = GachaService.StartAutoRoll(player, roller)`; wait three intervals.
  - Assertion: `handle.Rolls >= 1`. Today it stays 0.

## LC-09 (low): shop state is dropped 60 s after leaving, whether or not the leave save has read it

- Where: `src/server/ShopService.luau:399-407`, `:121-129`, `:34-41`.
- Sequence: `PlayerRemoving` clears `state[player]` after a fixed 60 s. `Snapshot` creates an empty state when none
  exists. A leave save that starts later than 60 s (queued behind an in-flight autosave at `PlayerData.luau:493-495`,
  or behind LC-01's hook) writes `Receipts = {}` and `Codes = {}`.
- Effect: redeemed codes can be redeemed again and receipt de-duplication for that player is gone.
- Confidence: plausible (needs a DataStore call that hangs for over a minute).
- Fix in one line: drop the state when the release save finishes, not on a timer.
- Test: `shop_state_kept_until_leave_save`
  - Lives in: `src/server/ServerTest/ShopPurchaseTests.luau`.
  - Setup: loaded fake player with `Codes = { "WELCOME" }`; a new seam `ShopService.Forget(player)` standing for the
    timer (first check `forget_api_exists`); a store whose `UpdateAsync` is gated.
  - Steps: start the release save, call `ShopService.Forget(player)` while it is blocked before its snapshot, open
    the gate.
  - Assertion: the stored record's `Codes` still equals `{ "WELCOME" }`. Today a late snapshot gives `{}`.

## LC-10 (low): a start that fails after the avatar is hidden leaves the player invisible and unable to move

- Where: `src/server/RunnerService.luau:271-317`, `:350`, `:511`.
- Sequence: `setState(player, true)` runs first (`:404`), then `spawnRunner` hides the avatar and sets WalkSpeed 0
  (`:278`) before `RunnerFactory.build` (`:285`) and `RaceService.Attach` (`:314`). A throw in either leaves
  `AutoRacing = true`, no runner, a hidden avatar. The same path is taken by the automatic restart (`:417-424`).
  `character:WaitForChild("Humanoid")` and `("HumanoidRootPart")` at `:273-274`, `:350`, `:511` have no timeout; a
  character destroyed first parks the thread, and in `OnCharacter` that happens before the old runner is removed.
- Effect: the player sees nothing and cannot walk until they press Stop Auto or respawn.
- Confidence: plausible.
- Fix in one line: on a failed start, undo the state (`standUp`) and give the waits a timeout.
- Test: `failed_start_puts_avatar_back`
  - Lives in: `src/server/ServerTest/AuditFixTests.luau` (it already holds the auto-restart tests).
  - Setup: fake player with `newFakeCharacter`, on foot; replace `RaceService.Attach` with a function that errors.
  - Steps: `pcall(RunnerService.SetAutoRace, player, true)`.
  - Assertion: `RunnerService.IsAutoRacing(player) == false`, `player:GetAttribute("AutoRacing") == false`, the
    Humanoid's `WalkSpeed > 0`, and the HumanoidRootPart's `Transparency` equals its value before the call. Today
    `AutoRacing` is true and WalkSpeed is 0.

## LC-11 (low): the Redeem button stays off after a failed call

- Where: `src/client/ShopUi.client.luau:514-524`.
- Sequence: the handler sets `redeem.Active = false`, then calls `InvokeServer` with no `pcall`. If the call throws
  (a server error in `ShopService.Redeem`, or the remote failing), the line that sets `Active = true` is never
  reached. The other client `InvokeServer` calls I sampled are inside a `pcall`; a grep heuristic found this one outside.
- Effect: the Redeem button is dead until the player rejoins.
- Confidence: plausible.
- Fix in one line: `pcall` the call and restore `Active` on every path.
- Test: `ui_shop_redeem_recovers`
  - Lives in: `src/client/UiTest/UiShopMarket.luau`, with a setup in `ServerTest/UiTestSetup.server.luau`.
  - Setup: server setup `redeem_throws` sets `Remotes.RedeemCode.OnServerInvoke` to a function that errors once.
  - Steps: open the Shop, type a code, activate Redeem, wait 1 s.
  - Assertion: the Redeem button's `Active == true` and `Status.Text ~= ""`. Today `Active` is false.

## LC-12 (low): one runner's error stops every runner and the camera on that client

- Where: `src/client/RunnerView.client.luau:323-338` and `:444-446`.
- Sequence: `stepAll` loops over every player's view and calls `step` with no isolation, inside the `RunnerView`
  render step. The camera follow code is after `stepAll()` in the same callback.
- Effect: a throw while posing one player's runner skips all later runners and the local camera follow, every frame.
- Confidence: plausible. `step`, `rebuild` and `RunnerVisual.Pose` guard missing parts; I found no input that throws.
- Fix in one line: `pcall` each view's step and drop a view that keeps failing.
- Test: `ui_runner_view_isolates_bad_rig`
  - Lives in: `src/client/UiTest/UiRunVisual.luau`.
  - Setup: `auto_racing`; the server setup adds a second tagged `RunnerRig` whose `RunRoute` names a folder with
    `Count = 2` and one malformed child (a StringValue named "2").
  - Steps: wait 1 s; sample the local visible runner's position twice, 0.5 s apart.
  - Assertion: the local runner moved more than 1 stud and `Workspace.CurrentCamera.CameraSubject` is its Torso. This
    passes today only because `RouteOf` rejects the folder; the test pins the isolation once a throwing case exists,
    so treat it as a guard, not a failing test.
