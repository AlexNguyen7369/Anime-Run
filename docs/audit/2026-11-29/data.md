# Audit: saved data and persistence (commit a1e72285)

Scope read end to end: `src/server/PlayerData.luau`, `ShadowStore.luau`, `GiftMailbox.luau`, `GiftService.luau`,
`ShopService.luau`, `LeaderboardService.luau`, `WorldTravel.luau`, `src/shared/WorldSave.luau`, `WorldConfig.luau`,
`LeaderboardConfig.luau`, and the `Apply` / `Snapshot` pair of every service PlayerData calls (Gacha, Upgrade, Market,
Rebirth, Boost, DailyLogin, Quest, Sidekick, Relic, RaceTime, Shop).

Method: code trace, then a throwaway probe test run offline against a scratch COPY of the repo
(`lune run tools/lune/server_scenarios 1 AuditProbeTests.probe AuditProbeTests.gift_probe`; the repo itself was not
touched). "Confirmed by probe" below means the failing assertion was observed with the repo's own modules over the
repo's own `AcceptanceSupport.store` mock. Probe source:
`/tmp/claude-1000/-home-dev-Anime-Run/0421b3c0-ee5f-4629-9200-606c983a97e7/scratchpad/probe_data/src/server/ServerTest/AuditProbeTests.luau`.

Counts: critical 0, high 1, medium 5, low 5 (plus notes).

## What is sound (checked, no finding)

- One store (`PlayerStats_v2`), one key per player, every write is `UpdateAsync`; the session lock is taken in the load's
  own `UpdateAsync` (no GetAsync-then-Set gap). A failed load sets `DataFailed`, `save()` refuses `DataFailed` or
  not-`DataLoaded` players (PlayerData.luau:369-374), and a live player is kicked: I found no path where a player plays
  on defaults and then overwrites a real save.
- Unknown top-level keys survive (save starts from `table.clone(current)`); a newer `Version` is played read-only.
- World 1 / World 2: per-world keys go through `WorldSave.View` / `Fold`; World 2 never writes World 1's top-level
  progress; travel freezes the player, release-saves, then teleports; the `present` guard stops a lock retake for a
  player who left. Traced `Go`, `Failed`, `sendBack`, timeout during save, timeout during teleport: no loss found.
- Receipts: id recorded and saved before `PurchaseGranted`; a failed save answers `NotProcessedYet` and is reconciled.
- Gift mailbox claim is idempotent across an ambiguous commit (tombstones + `GiftReceipts`).
- Junk fuzz: 52 saved keys x 15 junk values through `Load` then `Save`: no throw, no stuck load (probe `p5_ran`).
- No offline earnings exist: `OfflineAt` is written (PlayerData.luau:435) and never read, so there is no clock-delta
  abuse surface. Boost expiry and daily/quest periods use server `os.time()` only.
- No MemoryStore use anywhere. DataStore request rates in steady state are well inside budget (1 UpdateAsync per
  player per 60 s; leaderboard 1 board active).
- Save size: receipts capped at 100, gift tombstones pruned at 90 days, other tables bounded by catalogs/bag caps.

## Findings

### D-01 (high) Last player leaving: leave save can be skipped at server close
- Where: `src/server/PlayerData.luau:586-600` (PlayerRemoving runs the leave hooks before `release`; BindToClose waits
  only on `saving`), `src/server/LeaderboardService.luau:264-266` and `:124-126` (the hook yields on
  `OrderedDataStore:SetAsync`), started live at `src/server/Main.server.luau:244`.
- Sequence: the only player in a server leaves. `PlayerRemoving` calls `pcall(hook, player)`; the leaderboard hook
  yields in `SetAsync` (score > 0 for any player owning a character). `release(player)` has not run, so
  `saving[player]` is not set. The empty server starts closing; `BindToClose` finds `Players:GetPlayers()` empty and
  `next(saving) == nil`, and returns at once. Nothing holds the server open for the release save. Result: everything
  since the last autosave (up to 60 s plus) is lost, and the record keeps this server's lock, so the next join waits
  up to `LOCK_TIMEOUT` (120 s) and then loads the stale record.
- Confidence: ordering confirmed by trace; whether the engine resumes the yielded thread before the process ends is
  timing-dependent (plausible). For a low-population game "last player leaves" is the common case.
- Test: `close_waits_for_leave_save_behind_yielding_hook`
  - Lives: new `src/server/ServerTest/SaveCloseTests.luau`, exported as `Scenarios.save_close`, run offline with
    `lune run tools/lune/server_scenarios 1 SaveCloseTests.save_close`. Needs the lune mock's `BindToClose`
    (tools/lune/server_scenarios.luau:436, a no-op today) to keep its callbacks, and a seam to call PlayerData's
    PlayerRemoving handler for a fake player.
  - Setup: `H.store({ [KeyFor(uid)] = { Version = 19, Money = 100 } })`, `PlayerData.SetStore(store)`, `H.player`,
    `Load`; `PlayerData.OnLeaving(function() task.wait(0.2) end)`.
  - Steps: set Money 5000; fire the PlayerRemoving handler; immediately run the BindToClose callback to its return.
  - Assert: when the callback returns, `store.data[key].Money == 5000 and store.data[key].Lock == nil`.
- Fix (one line): mark the player as pending before the hooks run (or have BindToClose wait on a "leaving" set).

### D-02 (medium) Potion and Market ids this build does not know are deleted from the save
- Where: `src/server/BoostService.luau:43-63` (Apply reads only config ids) and `:65-82` (Snapshot writes only config
  ids), `src/server/MarketService.luau:54` and `:20-29`, `src/server/RaceTimeService.luau:12-18`; the snapshot
  replaces the whole stored table at `src/server/PlayerData.luau:459-461`.
- Sequence: a record holds `Boosts = { LuckIII = 2, FutureIX = 3 }` or `OwnedAuras = { "future_aura" }` (an id added by
  a newer build without a VERSION bump, or an id renamed/removed later). A server without that id loads it, then its
  first save writes `Boosts` / `OwnedAuras` / `OwnedTrails` / `RaceBestTimes` rebuilt from its own config: the unknown
  entries are gone for good. Potions are Robux grants (ShopService, gifts). Old servers keep running after a publish,
  so a hop new server -> old server is enough. Cars, Upgrades, Sidekicks and Relics do keep unknown ids
  ("a rollback destroys nothing", SidekickService.luau:349); these four tables do not.
- Confidence: confirmed by probe (`p2_unknown_boost_kept`, `p2_unknown_aura_kept`, `p2_unknown_trail_kept`,
  `p2_unknown_track_time_kept` all fail).
- Test: `unknown_boost_and_market_ids_survive_save`
  - Lives: `Scenarios.data` (src/server/ServerTest/Scenarios.luau, next to `unknown_ids_survive_save`), using that
    scenario's `makeStore`.
  - Setup: `makeStore({ Player_9101 = seeded({ Version = 19, Rolls = 1, Boosts = { LuckIII = 2, FutureIX = 3 },
    OwnedAuras = { "future_aura" }, OwnedTrails = { "future_trail" }, RaceBestTimes = { ["99"] = 12.5 } }) })`.
  - Steps: `PlayerData.Load(p, 9101)`; `PlayerData.Save(p, 9101, true)`.
  - Assert: `rec.Boosts.FutureIX == 3 and table.find(rec.OwnedAuras, "future_aura") and
    table.find(rec.OwnedTrails, "future_trail") and viewed(rec).RaceBestTimes["99"] == 12.5`.
- Fix: carry unknown entries of these tables from the stored record into the snapshot.

### D-03 (medium) A stale server can overwrite the save after a newer session released it
- Where: `src/server/PlayerData.luau:88-94` (`lockedElsewhere` only refuses a live foreign lock) and `:441-467`
  (a save with no lock in the record always writes). There is no session counter in the record.
- Sequence: server A holds the player; its lock goes dead (120 s without a successful autosave: `LOCK_TIMEOUT` is only
  2 x the 60 s autosave, so one failed autosave is enough). The player joins server B, which takes the dead lock and
  loads the last stored state. The player plays on B and leaves; B's release save writes `Lock = nil`. A's delayed
  leave save (or late autosave) now sees no lock, is not refused, and writes A's old snapshot over B's session:
  Money, characters and the `Receipts` list of B's session are gone (Roblox already got `PurchaseGranted`).
- Confidence: confirmed by probe on the mock (`p7_stale_save_refused`, `p7_newer_money_kept`: stored Money 150, want
  900). Live trigger needs A's write to land later than B's whole session: plausible, rare.
- Test: `stale_session_save_refused_after_newer_release`
  - Lives: `Scenarios.data`, v8 lock block (next to `timed_out_lock_is_taken_over`).
  - Setup: `makeStore({ Player_9102 = { Version = 19, Money = 100 } })`; `PlayerData.SetClock` with a variable T.
  - Steps: `SetSessionId("A")`, Load pA, Money 150; `T += 200`; `SetSessionId("B")`, Load pB, Money 900,
    `Save(pB, 9102, true)`; `SetSessionId("A")`, `local wrote = Save(pA, 9102, true)`.
  - Assert: `wrote ~= true and store.data.Player_9102.Money == 900`.
- Fix: store a per-load session counter in the record and refuse a save whose counter is older.

### D-04 (medium) Rejoin to the same server can load before the old instance's leave save
- Where: `src/server/PlayerData.luau:88-94` (same `SessionId` is never "elsewhere"), `:492-507` (`saving` is keyed by
  Player instance, so the new instance's load is not queued behind the old instance's save).
- Sequence: player leaves; the release save is queued (behind an in-flight autosave of that player, or slow in the
  store). The player rejoins and lands in the same server (usual when there is one server). `Load` of the new Player
  instance passes the lock check at once (same JobId) and reads the record from before the release save. The release
  save then lands and sets `Lock = nil`; the live player now holds stale data in memory with no lock, and the next
  autosave writes the stale state back. Loss: the old instance's progress since its last autosave.
- Confidence: confirmed by probe when the load reaches the store first (`p1_rejoin_has_final_money` 100 vs 5000,
  `p1_record_locked_for_live_player`, `p1_store_keeps_final_money`); the live ordering is plausible, not proven.
- Test: `same_server_rejoin_waits_for_leave_save`
  - Lives: `Scenarios.data` lock block; `makeStore` with its `onUpdate` hook.
  - Setup: record `{ Version = 19, Money = 100 }`; Load p1 (uid 9103); Money 5000; p2 = second fake player, same uid.
  - Steps: `store.onUpdate = function() store.onUpdate = nil; task.spawn(PlayerData.Load, p2, 9103) end`;
    `PlayerData.Save(p1, 9103, true)`; wait until p2 has `DataLoaded`.
  - Assert: `val(p2, "Money") == 5000` and `type(store.data.Player_9103.Lock) == "table"`.
- Fix: key the in-flight save set by userId and make `Load` wait for it.

### D-05 (medium) A paid gift can go to the wrong recipient, and the next gift receipt never completes
- Where: `src/server/GiftService.luau:137-147` (an unpaid-looking `Pending` older than `PENDING_TIMEOUT` is replaced)
  and `:185-203` (a receipt is routed by `ProductId` to whatever `Pending` is there).
- Sequence: buyer prepares gift A (product P, recipient X) and pays. `ProcessReceipt` fails at the route write (store
  error), answers `NotProcessedYet`; `Pending` A still has no `PurchaseId`. More than 600 s later the buyer prepares
  gift B (same product, recipient Y): A is "stale" and is replaced. Roblox replays receipt A: it matches `Pending` B by
  product and is delivered to Y. X never gets the gift. If the buyer also pays B, receipt B finds
  `pending.PurchaseId ~= info.PurchaseId`, then no pending at all: `NotProcessedYet` for ever.
- Confidence: confirmed by probe (`paid_a_reaches_x`, `paid_a_not_sent_to_y`, `paid_b_granted` fail).
- Test: `gift_paid_receipt_keeps_its_recipient_after_stale_pending`
  - Lives: `src/server/ServerTest/GiftTests.luau`, in `Tests.gifting` (same `H.store`, `SetPlayers`, `SetMailbox`).
  - Setup: as `gifting`; players sender, X, Y online; `COOLDOWN = 0`.
  - Steps: `Prepare(sender, product.Id, X)`; `store.fail = true`; `ProcessReceipt(receiptA)` (expect retry);
    `store.fail = false`; `service.PENDING_TIMEOUT = -1`; `Prepare(sender, product.Id, Y)`;
    `ProcessReceipt(receiptA)`; `ProcessReceipt(receiptB)`.
  - Assert: `mailbox[X.UserId]["paid-A"] ~= nil and (mailbox[Y.UserId] or {})["paid-A"] == nil`, and receipt B
    returns `PurchaseGranted` with `mailbox[Y.UserId]["paid-B"] ~= nil`.
- Fix: bind the receipt to its own prepared gift (keep replaced pendings until their receipt can no longer arrive).

### D-06 (medium) The leave / shutdown save is one attempt and its error is discarded
- Where: `src/server/PlayerData.luau:440-467` (`pcall` result's error text is never logged), `:485-487` (returns
  false), `:577-583` (`releasing[player]` blocks any second try), `:592-600`.
- Sequence: player leaves (or the server shuts down); the single `UpdateAsync` throws (throttle, 5xx). `save` returns
  false with no warn; `release` never runs again. Loss: progress since the last good autosave (60 s, more if autosaves
  were failing too, also silently), and the lock stays for up to 120 s. `Load` retries 3 times; the leave save 0.
- Confidence: confirmed by trace (existing check `set_error_save_returns_false` pins the no-retry behaviour for a
  plain save).
- Test: `release_save_retries_after_store_error`
  - Lives: `Scenarios.data`; `makeStore` with `onUpdate` raising once.
  - Setup: record `{ Version = 19, Money = 100 }`; Load p (uid 9104); Money 777.
  - Steps: `local n = 0; store.onUpdate = function() n += 1; if n == 1 then error("store down") end end`;
    `local ok = PlayerData.Save(p, 9104, true)`.
  - Assert: `ok == true and store.data.Player_9104.Money == 777 and store.data.Player_9104.Lock == nil`.
- Fix: retry a release save a few times with a short wait, and warn with the error text.

### D-07 (low) A normal save queued behind the leave save takes the lock back for a player who left
- Where: `src/server/PlayerData.luau:492-507` (only callers passing `present` are protected); callers without it:
  `src/server/GiftService.luau:235-239`, `src/server/ShopService.luau:55-60` and `:171`, `PlayerData.luau:308-310`.
- Sequence: a save for player R is requested (gift arrives for R, boss credit use) just as R leaves; it waits on
  `saving[R]`, then runs after the release save and writes `Lock = { this server }`. R's next join on another server
  waits up to 120 s (kicked with "Please rejoin" if the wait runs out).
- Confidence: confirmed by probe (`p6_no_lock_after_release` fails). No data lost; a 2 minute lock-out.
- Test: `save_after_release_leaves_no_lock` in `Scenarios.data`: Load p, `Save(p, id, true)`, `p.Parent = nil`,
  `Save(p, id)`; assert `store.data[key].Lock == nil`.
- Fix: refuse a non-release save once the player's release save has run.

### D-08 (low) A join that finds a held lock writes to the store every 2 s for up to 120 s
- Where: `src/server/PlayerData.luau:227-263` (`LOAD_RETRY_WAIT` 2, `LOCK_WAIT` 120; each try is an `UpdateAsync`).
- Sequence: a server dies; its players rejoin one new server together. Each sends about 30 `UpdateAsync` per minute
  against a budget of 60 + 10 per player per minute; the store throttles and the autosaves and leave saves of players
  already there fail (see D-06: silently, with no retry).
- Confidence: request count confirmed by trace (existing check `locked_load_attempts`); throttling itself plausible.
- Test: `locked_load_backs_off` in `Scenarios.data`, next to `locked_load_wait7_attempts`: record locked by another
  session for the whole wait, `LOCK_WAIT = 120`, fake `task.wait`; assert `store.updates <= 15`.
- Fix: grow the wait between lock retries (2, 4, 8 ... s).

### D-09 (low) A read-only session (save written by a newer VERSION) gives the player no notice
- Where: `src/server/PlayerData.luau:288-292` and `:468-473`; `DataReadOnly` is read nowhere else in `src`.
- Sequence: World 1 and World 2 are published separately. One place is published with VERSION n+1, the other still
  runs n. A player saves in the new place and travels (or hops to an old server): the whole session is played, nothing
  is written, purchases answer `NotProcessedYet`, and only a server `warn` says so.
- Confidence: confirmed by trace.
- Test: `read_only_load_tells_the_player` in `Scenarios.data`: record `{ Version = DATA_VERSION + 1, Money = 5 }`,
  Load p; assert a player-facing signal exists, e.g. `p:GetAttribute("DataReadOnly") == true` and the UI suite check
  `ui_data_read_only_notice_shown` (new, `UiScenarios`) sees a visible notice.
- Fix: show a notice (or kick with a "please rejoin" message) when `DataReadOnly` is set.

### D-10 (low) No store object: a live player is flagged `DataFailed` but not kicked
- Where: `src/server/PlayerData.luau:187-191` returns before the kick at `:281-286`.
- Sequence: `GetDataStore` throws once at first use (`getStore`, :102-111, retried only on the next call); the joining
  player gets `DataFailed` and plays a whole session that is never saved, without the "could not load" kick every
  other load failure gives.
- Confidence: confirmed by trace; `GetDataStore` throwing in a live server is rare.
- Test: `no_store_kicks_like_a_failed_load` in `Scenarios.data`: needs a seam to make `getStore()` return nil and a
  kick seam; assert the kick seam was called with `PlayerData.FAIL_KICK`.
- Fix: route the no-store branch through the same failure path as a failed load.

### D-11 (low) Shutdown save is taken before the leave hooks run
- Where: `src/server/PlayerData.luau:592-595` (`release` straight from BindToClose) vs `:586-590` (hooks only in
  PlayerRemoving, after `releasing[player]` is already set).
- Sequence: on a server shutdown the snapshot is written before `RunnerService` / `BossEventService.Leave` /
  `LeaderboardService.Write` run, so whatever those hooks change is not in the final save and the Best Roll board is
  not updated. I found no saved field those hooks change today (Team is not touched by the boss event), so the present
  effect is a stale board entry only.
- Confidence: ordering confirmed by trace; no present data loss found.
- Test: `shutdown_runs_leave_hooks_before_save` in the D-01 file: hook sets Money to 42; run the BindToClose callback;
  assert `store.data[key].Money == 42`.
- Fix: run the leave hooks inside `release`.

## Notes (not findings)

- `docs/SAVE_SPEC.md` and `docs/LEADERBOARD_SPEC.md` are cited by the code and tests as the save and board rules but
  are not in `docs/`. The save rules I could check against are only the code comments and design doc lines 340-341,
  594, 945.
- Leaderboard scores are capped at 9e18 (int64), acknowledged in a comment (LeaderboardService.luau:83-85); only the
  RarestCharacter board is started. Board writes are `SetAsync`, harmless here (the value is recomputed each time).
- `PlayerData.ResetToNew` (admin `/newplayer`) keeps gifts but drops `Receipts` and `Worlds`; by design, admin only.
- `Start`'s `loading` table (PlayerData.luau:565) keeps every Player instance for the server's life (memory only).
- Not run: Studio, a live DataStore, teleports. Every "plausible" above is a live-timing question the mock cannot settle.
