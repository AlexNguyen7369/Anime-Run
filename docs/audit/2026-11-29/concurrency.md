# Concurrency and state audit: server (commit a1e72285)

Scope: `src/server/*.luau` (not `ServerTest`), plus `src/shared/WorldSave.luau` and `src/shared/LateData.luau` where the server paths go through them. Read-only. Every finding was traced through the code; two were also reproduced offline (see "Evidence").

Counts: critical 0, high 1, medium 3, low 6.

## What was checked and found sound

These paths were traced end to end and no fault was found:

- Session lock in `PlayerData.Load` / `save` across two servers, including a leave during a load in flight.
- `WorldTravel.Go`: freeze, release save, timeout during the save, timeout during `TeleportAsync`, stale `TeleportInitFailed`, lock retake.
- `ShopService.ProcessReceipt`: the same receipt twice, a failed save, a leave during the save, a travel freeze during the save.
- Gift routing and mailbox claim (`GiftService`, `GiftMailbox.Merge`, the potion delta after a save).
- Boss event: join twice, stage 1 pay once, `End` inside the tick loop, leave and rejoin HP, paid start against the timer.
- Duel state machine against boss join, travel and the auto restart.
- All currency remotes (upgrade, market, potion, summon, sell, rebirth, daily, quest, code): each checks and spends with no yield in between.

## Test conventions used below

- New module `src/server/ServerTest/ConcurrencyTests.luau`, shape of `AuditFixTests.luau`: `Tests.make(helpers)` returns one function per scenario, each returns `H.report(name)`; checks are `flag(label, ok, value, limit)`.
- Registered in `Scenarios.luau` beside the `AuditFixTests` block (about line 12394) and listed in `TestConfig.luau`.
- Offline where no engine is needed: `lune run tools/lune/server_scenarios 1 ConcurrencyTests.<name>:make`.
- Fake players are Folders in Workspace; the store is `makeStore` from `Scenarios.data` (its `onUpdate` hook can hold an `UpdateAsync` open).
- Where a test needs a seam that does not exist yet, it is named. The repo's tests already start with an `_api_exists` flag, so a missing seam fails the test today.

## Evidence

Offline probe, run in a scratch copy of `src` and `tools/lune` (the repo was not touched): `/tmp/claude-1000/-home-dev-Anime-Run/0421b3c0-ee5f-4629-9200-606c983a97e7/scratchpad/conc-copy/src/server/ServerTest/ConcProbe.luau`.

- `ConcProbe.hook` (C-01): store log right after `PlayerRemoving` is `... lb_set_start`; the release save's `UpdateAsync` starts only after `lb_set_end`.
- `ConcProbe.rejoin` (C-02): the rejoin's load finished with Money 100 before the leave save; afterwards the store held Money 500 with `Lock = nil`; the new session's next save wrote Money 100.

---

## C-01 (high): the leave save waits behind a yielding leave hook, and shutdown does not wait for it

- Files: `src/server/LeaderboardService.luau:264-266` (hook), `:124-126` (`SetAsync` yields); `src/server/PlayerData.luau:586-591` (hooks run before `release`), `:592-600` (`BindToClose` waits only on `saving`).
- Confidence: confirmed by trace and by the offline probe for the ordering. The loss itself needs the server to close, which the last player leaving causes; Roblox's exact shutdown timing was not measured.
- Sequence:
  1. The last player in a server leaves. `PlayerRemoving` runs the leave hooks in order: `RunnerService.forget`, `BossEventService` left, then `LeaderboardService.Write`.
  2. `Write` calls `store:SetAsync` on the RarestCharacter board (any player who owns one rolled character) and yields. `release(player)` has not run, so `saving` is empty and `releasing[player]` is unset.
  3. The server starts closing. `BindToClose` sees no players and an empty `saving`, and returns at once.
  4. The server ends before `SetAsync` returns. The release save never runs.
- Effect: progress since the last autosave (up to 60 s) is lost, and the session lock stays in the record. A rejoin within `LOCK_TIMEOUT` (120 s) of that autosave waits on the lock with no data loaded.
- Why tests miss it: `Write` returns early when `PlayerData.Isolated` or `TestSave` is set, so the hook never yields in a harness session.
- Test: `leave_save_starts_before_hooks_yield`
  - Where: `ConcurrencyTests.luau`, offline and Studio.
  - Seam: `PlayerData.Leaving(player)`, the body of the `PlayerRemoving` handler (today a closure in `Start`).
  - Setup: `PlayerData.SetStore(makeStore())`; fake player loaded with `PlayerData.Load(p, 9801)`; `PlayerData.OnLeaving(function() if armed then task.wait(0.3) end end)` with `armed = true`.
  - Steps: note `store.updates`; `p.Parent = nil`; `task.spawn(PlayerData.Leaving, p)`; read `store.updates` in the same resumption, with no yield.
  - Assertion: `store.updates == before + 1` (the release save's `UpdateAsync` was issued before any hook yielded). Today it is `before + 0`.
  - Second assertion: after 1 s, `store.data[key].Lock == nil` and `Money` is the final value.
- Fix in one line: start the release save before (or independently of) any hook that can yield, and make `BindToClose` wait for leave handlers still running.

## C-02 (medium): a rejoin to the same server loads before the old session's leave save, which then strips the new session's lock

- Files: `src/server/PlayerData.luau:88-94` (`lockedElsewhere` passes any lock with this server's id), `:231-240` (load takes the lock), `:447`, `:466` (a release save writes `Lock = nil` without checking who holds it), `:493-495` (the leave save queues behind a save in flight), `:586-591`.
- Confidence: confirmed by trace and by the offline probe. How often a player rejoins the same server inside the window is plausible, not measured; C-01's hook yield widens the window.
- Sequence:
  1. Player object P1 has an autosave in flight (snapshot Money 300). P1 earns to 500 and leaves.
  2. The leave save waits in `while saving[player]` (or behind the C-01 hook).
  3. The same user rejoins this server as P2. `Load(P2)` finds this server's own lock, is not refused, and loads what is stored (100 or 300).
  4. The autosave finishes; P1's leave save writes Money 500 and `Lock = nil`.
  5. P2 plays from stale state with no lock in the record. P2's next save overwrites 500 with its own state.
- Effect: rollback of everything since the last stored save, and the record is unlocked while a session is live.
- Test: `rejoin_same_server_waits_for_release`
  - Where: `ConcurrencyTests.luau`, offline and Studio.
  - Setup: `makeStore({ [KeyFor(9802)] = { Money = 100, Version = 19 } })`; `Load(p1, 9802)`; `store.onUpdate` holds update number 2 open (`coroutine.yield`) until the test resumes it.
  - Steps: Money 300; `task.spawn(PlayerData.Save, p1, 9802)`; Money 500; `p1.Parent = nil`; `task.spawn(PlayerData.Save, p1, 9802, true)`; `task.spawn(PlayerData.Load, p2, 9802)`; `task.wait(0.1)`; resume the held update; `task.wait(0.5)`; `PlayerData.Save(p2, 9802)`.
  - Assertions: `p2.leaderstats.Money.Value == 500`; `store.data[key].Lock.Id == PlayerData.SessionId()`; after P2's save `store.data[key].Money == 500`. Today: 100, `Lock == nil`, 100.
- Fix in one line: a load waits for any pending or running save of the same user id in this server.

## C-03 (medium): the StartPad starts a run before the save has loaded

- Files: `src/server/RunnerService.luau:488-504` (`PadTouched` has no load check) against `:555-557` (the remote has one); `src/server/RaceService.luau:360-369`, `:485-499` (the run pays Money, Gems, potions, BestTrack, best times); `src/server/PlayerData.luau:193-220` (`apply` then overwrites all of it), `:222-263` (a load can wait up to 120 s on a lock).
- Confidence: confirmed by trace.
- Sequence:
  1. A player joins while their record is locked (server hop, or the stale lock from C-01). The load retries for up to `LOCK_WAIT`.
  2. The avatar walks onto the StartPad. `PadTouched` checks `BossEvent`, `Travelling`, the avatar and the cooldown, not `DataLoaded`, and starts a run.
  3. The run uses the default state: starter team, Checkpoint 1, BestTrack 0. Wins pay Money, first-clear Gems and potions.
  4. The load finishes. `apply` replaces Money, Gems, potions, BestTrack, quests and best times. The run keeps going with the stale team snapshot and start track.
- Effect: up to two minutes of visible earnings vanish; the live run ignores the saved Team and Checkpoint until it is restarted.
- Test: `pad_start_waits_for_load`
  - Where: `ConcurrencyTests.luau`, Studio (needs `helpers.newFakeCharacter`, as `AuditFixTests.auto_restart`).
  - Setup: fake player with no `DataLoaded` and no `DataFailed`; `RunnerService.OnCharacter(p, character)`.
  - Steps: `local started = RunnerService.PadTouched(p, character:FindFirstChild("Left Leg"))`.
  - Assertions: `started == false` and `RunnerService.IsAutoRacing(p) == false`. Then `p:SetAttribute("DataLoaded", true)` and the same call returns `true`. Today the first call returns `true`.
  - Note: existing tests that start a run by pad with a fake that never sets `DataLoaded` (for example `BossEventTests` line 275) will need the attribute set.
- Fix in one line: `PadTouched` refuses while the save is loading, as the `SetAutoRace` remote does.

## C-04 (medium): `EquippedCharacter` is not put back to Team slot 1 when a run ends

- Files: `src/server/RaceService.luau:373-380` (`setSlot` writes it), `:890-913` (`Destroy` clears `RunSlot` but not it); `src/server/RunnerService.luau:243-246`, `:285` (the next runner is built from it); `src/server/RaceService.luau:188` (a duel run takes `GachaService.Cruise(player)`, which reads it, and never calls `setSlot`); `src/server/BossEventService.luau:835`, `:771-773` (captured at join, restored at leave).
- Confidence: confirmed by trace. Intent is from `GachaService.luau:5-6` ("Team[1] on foot") and `docs/TEAM_AND_STAMINA_SPEC.md` line 184 ("slot 1 on foot").
- Sequence:
  1. An NPC run swaps to slot 2 or 3, then ends there (stop, or exhaustion, which always ends on the last slot).
  2. On foot, `EquippedCharacter` is still that slot's character; the HUD `Cruise` is computed from it.
  3. A duel is accepted. The duel runner is built as that character and races at its cruise. A normal run corrects itself at `refill`; a duel run does not.
  4. A boss join captures the stale value in `member.Equipped` and restores it at leave.
- Effect: duels (which change the saved `DuelWins`) are run by the wrong Team member after most runs.
- Test: `run_end_restores_slot1`
  - Where: `ConcurrencyTests.luau`, Studio (needs a runner and route, as `StaminaTests`).
  - Setup: fake player owning A and B, `GachaService.SetTeam(p, { A, B })`; `RaceService.NewRun(runner, route, p, { Npc = true, StaminaSeconds = { 0.2, 60 } })`.
  - Steps: wait until `p:GetAttribute("RunSlot") == 2`; `run:Destroy()`.
  - Assertion: `p:GetAttribute("EquippedCharacter") == A`. Today it is `B`.
- Fix in one line: the end of a stamina run sets `EquippedCharacter` back to `Team[1]`.

## C-05 (low): `BindToClose` can return in the one-frame gap before a queued leave save starts

- Files: `src/server/PlayerData.luau:493-499` (the waiter polls with `task.wait()`), `:597-600` (the shutdown loop ends when `saving` is empty).
- Confidence: plausible. The gap exists by trace; whether a poll lands in it depends on engine resume order.
- Sequence: an autosave is in flight for the only (or last leaving) player; the leave save waits in `while saving[player]`; the autosave ends and clears `saving`; before the waiter's next resume the shutdown loop polls, sees an empty table and returns; the leave save never runs.
- Test: `shutdown_sees_queued_release`
  - Where: `ConcurrencyTests.luau`, offline and Studio.
  - Seam: `PlayerData.SavesPending()`, the condition `BindToClose` loops on.
  - Setup: loaded fake player; `store.onUpdate` holds the autosave's update open with `coroutine.yield`.
  - Steps: `task.spawn(PlayerData.Save, p, id)`; `task.spawn(PlayerData.Save, p, id, true)`; resume the held update with `task.spawn(thread)`; read `PlayerData.SavesPending()` in the same resumption.
  - Assertion: `PlayerData.SavesPending() == true`. Today the table it stands for is empty at that point.
- Fix in one line: count a queued save as pending from the moment it is requested.

## C-06 (low): a failed leave save is never tried again and leaves the lock

- Files: `src/server/PlayerData.luau:579-585` (`releasing[player]` is set before the save and never cleared), `:475-487` (a store error returns false).
- Confidence: confirmed by trace.
- Sequence: the release `UpdateAsync` errors once (throttle, outage); `release` returns; nothing retries. The record keeps the last autosave and this server's lock, so the next join elsewhere waits up to 120 s.
- Test: `leave_save_retries_store_error`
  - Where: `ConcurrencyTests.luau`, offline and Studio. Seam: `PlayerData.Leaving(player)` (as C-01).
  - Setup: loaded fake player, Money set to 900; `store.onUpdate` raises an error on the next update only.
  - Steps: `PlayerData.Leaving(p)`; wait for it to return.
  - Assertions: `store.data[key].Money == 900` and `store.data[key].Lock == nil`. Today: the old Money and a lock with this server's id.
- Fix in one line: retry the release save a bounded number of times before giving up.

## C-07 (low): `PlayerData.Start` keeps every Player object for the server's life

- Files: `src/server/PlayerData.luau:565-571` (`loading[player] = true`, a strong table, never cleared).
- Confidence: confirmed by trace.
- Effect: each Player instance, its folders and attributes stay referenced after leaving. That also keeps the entries of every weak-keyed per-player table (`QuestService`, `SidekickService`, `RelicService`, `RaceTimeService` state) alive, so they never empty on a long-lived server.
- Test: `load_guard_released_on_leave`
  - Where: `ConcurrencyTests.luau`, offline and Studio. Seams: `PlayerData.Leaving(player)` and `PlayerData.Tracked()` (count of players the load guard holds).
  - Steps: note `PlayerData.Tracked()`; run the join path for a fake player; `PlayerData.Leaving(p)`; wait for the save.
  - Assertion: `PlayerData.Tracked()` equals the count from before the join. Today it is one higher.
- Fix in one line: clear the guard entry when the player leaves (or make the table weak-keyed).

## C-08 (low): `RunnerService` state for a player comes back after `forget`

- Files: `src/server/RunnerService.luau:393-398` (`SetAutoRace(player, false)` writes `generation[player]` even for an unknown player), `:522-534` (`forget`), `:620-621`; callers after `forget`: `src/server/BossEventService.luau:293-295` via `:768-770` (leave hook registered after `forget`), `src/server/DuelService.luau:127` via `:375`.
- Confidence: confirmed by trace for the boss path (hook order is fixed: `forget` first, boss left second); plausible for the duel path (depends on `PlayerRemoving` connection order).
- Sequence: a boss event member leaves; hook 1 `forget` clears the tables; hook 2 releases the member and calls `Depart`, which calls `SetAutoRace(player, false)`; that sets `generation[player] = 1` in a strong table keyed by the departed Player.
- Effect: one leaked entry (and Player object) per such leave.
- Test: `runner_state_stays_forgotten`
  - Where: `ConcurrencyTests.luau`, Studio. Seam: `RunnerService.Tracked(player)` (true when any per-player table holds the player).
  - Setup: fake player and character, `OnCharacter`, joined to a test boss event as `BossEventTests` does.
  - Steps: `p.Parent = nil`; `PlayerData.Leaving(p)`.
  - Assertion: `RunnerService.Tracked(p) == false`. Today `generation[p]` is 1.
- Fix in one line: `SetAutoRace` ignores a player `RunnerService` no longer knows.

## C-09 (low): a stopped run's showdown timer clears the next run's `ShowdownActive`

- Files: `src/server/RaceService.luau:370` (`showdownToken` is per run), `:450-457` (the `task.delay`), `:890-913` (`Destroy` does not cancel it).
- Confidence: confirmed by trace.
- Sequence: run A starts a race at t = 0 (token 1, clear due at t = 2); the player stops at 0.8 s and starts again at 1.6 s (toggle cooldown 0.75 s); run B sets `ShowdownActive` (due to clear at 3.6 s); at t = 2 run A's callback finds its own token unchanged and clears the attribute 1.6 s early.
- Effect: display only. `SidekickTutorial` and `BagFullTip` may show over the VS banner.
- Test: `showdown_survives_previous_run`
  - Where: Studio only, a `Scenarios` entry that uses the session's real Player (the block runs only for `IsA("Player")`); SKIP offline.
  - Steps: `SetAutoRace(player, true)`; wait 0.8 s; `SetAutoRace(player, false)`; wait 0.8 s; `SetAutoRace(player, true)`; wait until 2.2 s after the first start.
  - Assertion: `player:GetAttribute("ShowdownActive") == true`. Today it is nil.
- Fix in one line: `run:Destroy` bumps `showdownToken` (or the token is per player).

## C-10 (low): `ShopService` drops receipts and codes 60 s after leave, even if the leave save has not taken its snapshot

- Files: `src/server/ShopService.luau:399-407` (`task.delay(60)` sets `state[player] = nil`), `:34-41`, `:121-129` (`Snapshot` then builds an empty state); `src/server/PlayerData.luau:386`, `:430-431` (the save writes it), `:493-495` (the snapshot is taken only after the queue clears).
- Confidence: plausible. It needs the leave save's start delayed past 60 s (a hung save in flight, or the C-01 hook on a hung store).
- Sequence: the player leaves; the leave save waits more than 60 s; `state[player]` is dropped; the save then snapshots empty `Receipts` and `Codes` and writes them.
- Effect: redeemed codes can be redeemed again; receipt ids are forgotten.
- Test: `shop_state_outlives_slow_leave_save`
  - Where: `ConcurrencyTests.luau`, offline and Studio. Seam: `ShopService.STATE_KEEP_SECONDS` (today the literal 60) so the test can set it to 0.2, and `ShopService.Left(player)` (the `PlayerRemoving` body).
  - Setup: loaded fake player; `ShopService.Redeem(p, <a code from CodeConfig>)`; `store.onUpdate` holds an autosave open.
  - Steps: `task.spawn(PlayerData.Save, p, id)`; `p.Parent = nil`; `ShopService.Left(p)`; `task.spawn(PlayerData.Save, p, id, true)`; wait 0.5 s; resume the held update; wait for the release save.
  - Assertion: `table.find(store.data[key].Codes, CODE) ~= nil`. Today `Codes` is empty.
- Fix in one line: drop the shop state when the leave save has finished, not on a timer.
