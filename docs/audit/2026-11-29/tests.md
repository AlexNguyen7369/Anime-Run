# Audit: test suite and build health (Anime Run, commit a1e72285)

Date 2026-11-29. Read-only: nothing in the repo was edited or committed, Studio and Blender were not used.
Scratch output is in `/tmp/claude-1000/-home-dev-Anime-Run/0421b3c0-ee5f-4629-9200-606c983a97e7/scratchpad/audit/work/`.

Two delegated read-only reviews covered the 49k lines of `src/server/ServerTest` and the 39k lines of
`src/client/UiTest`. I re-opened the lines behind their top items (marked "verified"); the rest of their items are
quoted as they reported them (marked "delegate").

## 1. Map of the tests

| Layer | Where | Runner | Size |
|---|---|---|---|
| Server scenarios (Studio) | `src/server/ServerTest/*.luau` | `Harness.server.luau`, trigger attribute `ServerTestRun`, list in `TestConfig.luau` | 61 files, 48,678 lines, about 4,480 checks |
| Track briefs | `ServerTest/TrackTests/*.luau` (10, World 1), `TrackTests/World2/*.luau` (10) | added by the harness as `track:<Name>` | data only |
| UI scenarios (Studio client) | `src/client/UiTest/*.luau` | `UiTestHarness.client.luau`, trigger `UiTestRun` / `UiTestClick` / `UiTestScenario` | 32 files, 38,867 lines, about 2,400 checks |
| UI fixtures | `ServerTest/UiTestSetup.server.luau` | Studio only (`IsStudio` guard at line 20) | 2,247 lines, 66 static setup ids |
| Offline server scenarios | `tools/lune/server_scenarios.luau` | lune, mock DataModel, one scenario per argument | no fixed list |
| Offline biome harness | `tools/lune/biome_harness.luau` | lune, `WORLD=2` for World 2 | 2,961 lines |
| Small offline tests | `tools/lune/reexport_compare_test.luau`, `tools/summon/check_hybrid.luau` | lune | |

Registration (verified by script):

- `TestConfig.Scenarios` has 86 names, `OnDemand` has 7. All 93 resolve to a function in `Scenarios.luau`.
- Registered but in no list: `plaza_build_pending` (documented: its row list is empty).
- Never registered in `Scenarios.luau`, so no Studio run can reach them: `World2TrackTests.world2_tracks`,
  `WorldIdTests.world_id_race`. Both are lune-only and no file lists them as a required run.
- UI: 93 scenario functions, 83 in `UiScenarios.Names`. 2 on demand, 3 manual. 5 registered but listed nowhere
  (`ui_catalog_manifest`, `ui_shared_frames`, `ui_gift_cards`, `ui_cosmetic_art`, `ui_daily_cards`), and
  `ui_race_progress_map` is not wired to the harness at all (verified: one reference each, 0 in `Names`).
- UI clicks: 267 ids, none runs inside `UiTestRun`; 9 are manual (delegate).
- There is no CI (`.github` absent) and no toolchain pin file (no aftman, rokit or foreman file).

## 2. Offline results: exact commands and outcomes

All run from `/home/dev/Anime-Run` with `~/.local/bin` on PATH. Versions: lune 0.10.5, Rojo 7.7.0, stylua 2.5.2,
selene 0.31.0.

| Command | Result |
|---|---|
| `stylua --check src` | PASS, exit 0, no output |
| `selene src` | exit 1: 0 errors, 19 warnings, 0 parse errors (14 of the 19 are in test files) |
| `rojo build default.project.json -o w1.rbxl` | PASS, exit 0, 4,095,973 bytes |
| `rojo build world2.project.json -o w2.rbxl` | PASS, exit 0, 4,096,099 bytes |
| `lune run tools/lune/reexport_compare_test` | PASS, exit 0 ("COMPARE TEST ok") |
| `lune run tools/summon/check_hybrid.luau /home/dev/Anime-Run` | PASS, exit 0 |
| `lune run tools/lune/biome_harness.luau` (World 1) | PASS, exit 0, 0 FAIL lines (PLAZA 4/0, EDGE 10/0, PLATE 62/0, PLATE TILES 310/0, GRASS 103,086/0) |
| `WORLD=2 lune run tools/lune/biome_harness.luau` | DID NOT FINISH: killed by my 900 s limit (exit 124) while still in the per-track section, with other lune jobs sharing the machine. 0 FAIL lines up to that point: W2 CHECKS 13,531/0, PLAZA 15/0, FX ORIGIN 10/0, HAZE BAND 6/0, ROAD 57/0, GROUP 7/0. Its own exit code is unknown; it needs a rerun alone. |
| `lune run tools/lune/server_scenarios <world> <target>` for 96 targets, each its own process, 180 s limit | see below |

The 96 targets are every function registered in `Scenarios.luau` (94, on-demand ones included) plus the two
unregistered modules. Selene warnings: 17 `shadowing`, 1 `unused_variable` (`TEXT_COLOR`), 1
`roblox_manual_fromscale_or_fromoffset`.

| | World 1 | World 2 |
|---|---|---|
| Targets | 96 | 96 |
| Green (fail=0) | 53 | 54 |
| Red (at least one failed check) | 30 | 29 |
| NOT RUN (error before any report) | 6 | 6 |
| Timed out at 180 s | 7 | 7 |
| Checks passed / failed | 8,056 / 120 | 8,276 / 130 |

- Red, World 1: admin 68/2, assets_ip 61/3, auto_restart 2/1, auto_toggle 2/3, bank 2/1, biome_runtime 10/3,
  boss_arena 153/1, boss_king_arena 95/1, boss_mage_event 289/2, boss_models_placed 5/9, boss_paid 176/3, duel 12/3,
  index 37/1, late_data 76/30, multiplayer 2/3, npc 22/1, powerups 1/1, relics 690/3, runner 25/1,
  shop_purchases 51/2, spawn_area 18/2, stamina 7/2, terrain_built 0/1, tunnel_clear 0/1, upgrades 94/2,
  weather 885/2, world_arrival 13/1, world_layout 0/2, world_travel_freeze 1/1, zone_switch 14/32.
- Red, World 2: the same list without tunnel_clear; biome_runtime 10/4, late_data 74/32, weather 804/2,
  zone_switch 6/40.
- NOT RUN, both worlds: environment, server_lighting_unchanged (`EnvironmentTests.luau:359` nil `GetChildren`),
  money, race, speed_probe (`TrackBuilder.luau:609` nil `X`), scrap (`FindFirstAncestorWhichIsA` missing in the mock).
- Timed out, both worlds: boss_event, gems, race_progress_map, road_surface_clear, runner_effects, team_fill,
  track_loading.

How to read the reds: the failures I sampled are all the mock's limits, not game faults. Examples:
`shop_redeem_remote_exists`, `remote_BossBuy`, `admin_message_remote`, `upgrades_remote_buy_upgrade_exists` (the
runner starts only GachaService and SidekickService, so other remotes do not exist), `boss_models_placed`
(`ServerStorage.BakedModels` is not in the repo), `weather_npc_live_route_available` (no built track). I did not
check every red line, so a real fault hidden among them is not ruled out. That is finding T-02: offline, a real
regression looks the same as these.

## 3. Findings

Count by severity: critical 0, high 6, medium 19, low 10 (35 in total).

Convention for proposed tests: server checks go in `src/server/ServerTest/<Name>Tests.luau` as a function returning
`H.report(name)` results, registered in `Scenarios.luau` and listed in `TestConfig.Scenarios`; UI checks go in
`src/client/UiTest/Ui<Name>.luau` and `UiScenarios.Names`; checks that need no engine go in `tools/lune/`.

### High

**T-01. Remote handlers are never called by the server suite.** `src/server/GachaService.luau:1164-1265`,
`ShopService.luau:372-383`, `MarketService.luau:155-167`, `BoostService.luau:164-169`, `UpgradeService.luau:284`,
`RebirthService.luau:99`, `QuestService.luau:171`, `DailyLoginService.luau:117`, `GiftService.luau:245`,
`RelicService.luau:198`, `SidekickService.luau:433`, `BossEventService.luau:1211`, `CheckpointService.luau:40`,
`DuelService.luau:344`, `RunnerService.luau:555`. 29 handlers; the only test that reads one back is
`AwakeningTests.luau:271`, offline only, and it returns early in Studio (line 278). Tests call the service functions
directly, so the closure around them (the `loading(player)` guard, the cooldown, argument routing) is untested.
Lets through: a handler that drops its guard or passes client arguments wrongly. Example of the kind of gap this
hides: `SellSpares` and `SellSparesMany` (`GachaService.luau:1172`, `1181`) call `accept` but not `loading`, unlike
`EquipCharacter` and `SetTeam` beside them; no test would notice either way.
Test: `remote_guards` in `ServerTest/RemoteGuardTests.luau`, run offline and listed in a pinned offline list
(T-02). For every remote under `ReplicatedStorage.Remotes` with a handler: (a) with a fake player whose data is
still loading, the call returns `false` (or nothing) and `Money`, `Gems` and `GachaData` are unchanged;
(b) with `nil`, a table, `0/0`, `1e308` and a 10,000-character string as each argument, `pcall` is true and the same
three values are unchanged; (c) a second call inside the cooldown returns `false`. Plus
`flag("every_remote_has_a_row", #covered == #handlers)` so a new remote fails until it has a row.

**T-02. No automated gate, and the one written down is always red.** `.claude/orchestrator.md` (`tests.always:
["stylua src", "selene src"]`), `tools/lune/server_scenarios.luau:588-617`. `selene src` exits 1 on every run
(19 warnings), there is no CI, and no file lists which offline scenarios must be green: 30 red, 6 not run and 7
timed out per world is the normal state. Lets through: any real offline regression, because it is one more red
among the 43.
Check: `tools/lune/offline_suite.luau`, holding a literal table per world of the scenarios that are green offline
today with their check counts (World 1: 53 rows, World 2: 54), running each and asserting `fail == 0` and
`pass >= baseline`; exit 1 otherwise. Add `selene src` with warnings fixed or `--allow-warnings`, and assert its
exit code is 0. Run both from a CI workflow on every pull request.

**T-03. Money and Gem expectations are read from the code under test.** Verified sites:
`ServerTest/Scenarios.luau:528` and `:1033` (`PayoutCurve.WORLD2_STEP`), `:8915` and `:8990`
(`TrackBuilder.CashFor`, `Checkpoint.Bonus`), `:8942` (`GachaService.MoneyMulti`); delegate:
`TrackChainTests.luau:572-579`, `GemTests.luau:123-139` and `:200-210`, `World2RewardsTests.luau:190-225`,
`BossPaidTests.luau:464-466` (Gem pack amounts and count), `RelicTests.luau:411` and `:667`,
`StaminaTests.luau:1058`. About 27 sites. Lets through: a wrong checkpoint bonus table, World 2 pad step, money
multiplier, Gem reward or Gem pack size, as long as it is positive.
Test: in each file, a literal table copied from the design doc, as `Scenarios.luau:118-124` (`PAYOUT.CASH`) already
does for World 1 pad cash. Exact assertions: `bank_bonus_literal_<n>`: `Checkpoint.Bonus(n) == LITERAL[n]`;
`w2_pad_cash_literal_<n>`: `TrackBuilder.CashFor(n) == W2_CASH[n]` for n = 1..10; `gem_track_win_literal`,
`gem_first_clear_literal`; `gem_pack_<id>_amount`: `pack.Gems == LITERAL[id]` and `#GemPacks == LITERAL_COUNT`.

**T-04. UI purchase tests cannot see a wrong prompt, price or result.** `src/client/UiTest/UiShopMarket.luau:107-112`
(verified): `shop_no_purchase_prompt` connects to `Prompt*PurchaseFinished`, which fires when a prompt closes, so a
Robux prompt that opens and stays open passes. `UiBossPaid.luau:72-83` (verified): `checkState` runs the same three
checks (button shown, text, active) for `coming_soon`, `able`, `credit` and `no_sidekick`, so price and action text
are never read. Delegate: `UiBossPaid.luau:205-214` accepts any non-empty error text; every buy, claim and rebirth
click goes to an intercepting proxy, so no UI test sees a successful server answer; `UiShopMarket.luau:484-518`
skips price text when the pass is owned.
Tests in `UiBossPaid.luau`: `boss_paid_<state>_action_text`: `BossAction.Text == UiSpec.BossPaid[state].Action` and
`boss_paid_<state>_price`: the price label equals `UiSpec.BossPaid[state].Price`, with different literals per
state. In `UiShopMarket.luau`: replace the listener with a spy on the prompt call (wrap
`MarketplaceService.PromptProductPurchase` and `PromptGamePassPurchase` through the existing `spy` setup) and assert
`#promptCalls == 0` after a "Coming soon" click. New `ui_purchase_success` scenario with a fixture that lets one
`MarketPurchase` through on the isolated save: after the click, the tile shows "Owned" and the Money label fell by
the literal price.

**T-05. The roll-odds test cannot fail for the rarest characters.** `ServerTest/Scenarios.luau:5612-5621`
(verified; `GACHA_ROLLS = 100000`, `GACHA_SIGMAS = 4`, `GACHA_FLOOR = 3` at 5194-5198). For a 1 in 50,000 character
the mean is 2 and the tolerance about 8.7, so 0 to 10 hits pass: five times the stated rate is green. Also
`:5908` `auto_roll_rate` passes for 2 to 5 rolls in 10 s against a 3 s rule.
Test in `Scenarios.gacha`: `roll_weight_literal_<id>`: the picker's weight table at luck 1 equals a literal table of
the design doc's 1-in-N values for every character (exact, no sampling); `roll_odds_rarity_<tier>_<tag>`: the summed
count per rarity within 4 sigma of the summed literal rate; and for each character with mean below 30, a second run
of the picker restricted to its rarity tier (1,000,000 draws) with `math.abs(got - mean) <= 4 * sigma` and no floor.

**T-06. The save on leave and on shutdown has no test.** `src/server/PlayerData.luau:577-600`. `BindToClose` appears
0 times in the test folders. The `releasing` table (one release save per player), the leave hooks run before the
save, and the 25 s wait for saves in flight are all untested. Lets through: a double write on shutdown, a hook error
that skips the save, or a shutdown that returns before saves finish (lost progress).
Test: `data_release` section in `Scenarios.data` on its fake store. This needs `PlayerData` to expose the two
callbacks (as `PlayerData.OnLeave(player)` and `PlayerData.OnClose()`); then: `release_once`: calling `OnClose()`
then `OnLeave(p)` gives `store.writes[key] == 1`; `release_after_hook_error`: with a leave hook that errors, the
write still happens; `close_waits_for_saves`: with a store whose write yields 0.5 s, `OnClose()` returns only after
`store.writes[key] == 1`; `release_clears_lock`: the stored record has no session lock.

### Medium

**T-07. Test code is in both place files and is removed only at run time, untested.**
`src/server/Main.server.luau:3-13`, `default.project.json:33-44`, `world2.project.json` (same mapping). Measured in
the built files: `ServerScriptService.Server.ServerTest` is 81 scripts and 1,968,460 source bytes (82 % of server
script bytes); `StarterPlayerScripts.Client.UiTest` is 32 scripts and 1,561,494 bytes (45 % of client script bytes).
`Main` destroys both folders when not in Studio. No test covers that, and none can in Studio. `Harness.server.luau`
has no `IsStudio` guard of its own (`UiTestSetup.server.luau:20` has one), so on a live server it may start and
require all 61 test modules before `Main` removes it; script start order is not defined. I found no way for a
player to trigger it: the trigger attributes are server-side, and `PlayerData.IsolateForTests`
(`PlayerData.luau:118-121`) refuses outside Studio. Not verified: what a live server actually does, since nothing
here ran one.
Checks: `tools/lune/build_contents.luau`, run on both built files: (a) the first statement of
`Main.server.luau` is the non-Studio block and names `ServerTest` and `UiTest`, and both paths exist in the build at
exactly `ServerScriptService.Server.ServerTest` and `StarterPlayer.StarterPlayerScripts.Client.UiTest` (a rename
would silently defeat the strip); (b) every `Script` and `LocalScript` under those two folders has
`RunService:IsStudio()` in its first 30 lines; (c) `TestConfig.Enabled == false`. Better: move both folders out of
the shipped tree into a `test.project.json` overlay, and assert they are absent from the two release builds.

**T-08. `Scenarios.data` leaves the save store on a test fake.** `ServerTest/Scenarios.luau:4724` (verified: 33
`SetStore` calls, no `SetStore(nil)` in the file; the wrapper at 4743 restores only `TestSave`). Every later
scenario, and the Studio tester's own player, then saves into `sN`. The live save is not at risk
(`PlayerData.luau:98-100` never returns to the DataStore after isolation), but results depend on run order.
Test: last line of the wrapper at `Scenarios.luau:4745`: `PlayerData.SetStore(nil)` in the restore path, and in
`harness_save`: `flag("store_is_isolated_copy_after_data", PlayerData.CurrentStore() == isolatedCopy)` run after
`data` (needs a read accessor).

**T-09. A scenario with zero checks passes.** `ServerTest/Scenarios.luau:159-165` (`result`),
`AcceptanceSupport.luau:41-53` (`report` starts `pass = true`), `UiTest/UiScenarios.luau:281`,
`tools/lune/server_scenarios.luau:600-613` (`pass=0 fail=0` exits 0). Lets through: a scenario whose body is skipped
or emptied.
Check: in `Harness.server.luau` after `Scenarios.Run`, and in `UiScenarios.Run`: if `#res.checks == 0` then add a
failed check `has_checks`. In the lune runner: count `pass + fail == 0` as a failed run.

**T-10. Tests that no run reaches.** `ServerTest/World2TrackTests.luau:16` (`world2_tracks`: the only check of
World 2's road gap and layout briefs without Studio), `ServerTest/WorldIdTests.luau:13` (`world_id_race`, the
regression test for bug w2-worldid-race), `UiTest/UiContracts.luau:258`, `:316`, `:422`, `:476`, `:493`,
`UiTest/UiRaceProgressMap.luau:15`; fixtures `boss_live` and `boss_live_hits`
(`UiTestSetup.server.luau:2216`, `:2228`) are requested by nothing (delegate). Both lune-only tests are green today
(World 2: run by me), but nothing requires running them.
Check: `tools/lune/registration_check.luau`: every `Tests.<name>` function exported by a `*Tests.luau` module is
either assigned in `Scenarios.luau` or named in the offline list of T-02; every key of `S` in `UiScenarios` is in
`Names`, `FixtureChecks` or `ManualScenarios`. Assert both difference sets are empty.

**T-11. Wrong-world runs report a pass instead of a SKIP.** `ServerTest/World2LightingTests.luau:40-42`
(`flag("world2_only", true)`), `World2TrackTests.luau:21-23`, `EnvironmentTests.luau:1495`
(`flag("no_tunnel", true)`, always the outcome in World 2), `UiTest/UiWorld2.luau:94-98`. The harness's own rule
(`TestConfig.luau:13-15`) is that missing coverage is a SKIP, never a pass.
Check: add these names to a `TestConfig.World2Only` table handled like `World1Only`
(`Harness.server.luau:99-110`), and delete the literal-true lines; `registration_check` asserts no
`flag(<name>, true)` literal exists in the test folders.

**T-12. A UI scenario that errors skips its restore, and nothing times a scenario out.**
`UiTest/UiScenarios.luau:9498` (verified: `fn(res)` is unprotected; the restore loop follows it). After an error,
`hud_unlock`, `team_full`, `index_states` and `quiet` stay applied for every later scenario; a hang leaves
`busy = true` for the session.
Check: wrap as `local ok, err = xpcall(fn, debug.traceback, res)`, run the restore loop, then
`check(res, "scenario_ran", err, "no error", ok)`. New `ui_harness_self` scenario: a stub scenario that errors after
requesting `team_full`; assert `UiScenarios.Applied.team_full == nil` afterwards.

**T-13. A failed fixture is not a failed check.** `UiTest/UiScenarios.luau:9493-9496` (verified: only sets
`res.setup_error`), `ServerTest/UiTestSetup.server.luau:1838-1841` (sets `UiTestSetupError` and still sets
`UiTestSetupDone`), `:2165` (unknown `restore:<id>` returns ok) (delegate for the server lines).
Check: in `Run`, `check(res, "setup_" .. id, err, "ok", ok)`; `ui_harness_self`: `RequestSetup("no_such_id")`
returns `false`.

**T-14. Track briefs drop a check when a field is missing, and `Biome` is read by nothing.**
`ServerTest/Scenarios.luau:676-735` (verified pattern `if expect.MinWidth then`), all 20 brief files (delegate:
`Biome` set in 15, never compared; `MinLength`, `MaxLength`, `MinLoops` read but set by no brief). Lets through: a
deleted limit, or a track given another track's biome.
Check in `Scenarios.track`: `brief_fields_present`: every name in a literal required list (`Number`, `Closed`,
`MinWidth`, `MinRadius`, `TargetLength`, `StraightEndsMin`, `Checkpoint`, `NoOverlap`, `RunnerRuns`) is non-nil in
`expect`; `biome`: `spec.Biome == expect.Biome` when the brief states one; `min_check_count`: `#checks >= 12`.

**T-15. Guards that only work offline.** `ServerTest/AwakeningTests.luau:278-282` (Studio cannot read a callback,
so the three remote checks never run there), `ServerTest/BossEventTests.luau:1577-1579`
(`boss_hits_no_server_listener` needs readable `Source`; not readable in a play server) (delegate).
Check: both go into the pinned offline list (T-02), where they do run; in Studio they report through the SKIP path,
not as an absent check.

**T-16. Time-dependent server checks.** Delegate, about 16 tight ones among about 165 fixed waits:
`BossEventTests.luau:4892` (whole scenario under 40 s of wall time), `:394` (8.5 s wait within -0.1 / +0.6 s),
`:4723`; `StaminaTests.luau:899-905` (drain rate from two clock samples, tolerance 0.01);
`WorldTests.luau:349-353`, `:576-590`, `:992-1000` (timeouts of 0.15 to 0.2 s against waits of 0.1 to 0.6 s);
`Scenarios.luau:11732-11744`, `:8753-8760`, `:10838-10862`, `:4518-4548`; `PowerUpTests.luau:194-199`;
`AdminRankTests.luau:57` (`took < 0.05`); `Scenarios.luau:1934-1942` (vacuous without a real auto-racing player).
Check: give these services a clock seam (`Service.Now = os.clock`, replaced by a counter in the test) and assert
exact values, for example `gap == WAIT`; where a real wait must stay, widen nothing but move the measurement to
frame counts.

**T-17. Time-dependent UI checks still in the suite.** Delegate: `UiBossEvent.luau:2004`
(`wait_view_held_throughout`, sampled every frame; one stray frame fails), `UiBossGuide.luau:188`
(`grants_nothing` over about 10 s of fixed waits; a roll in flight lands), `UiRunVisual.luau:823-839` (per-frame
checks fail when the window is throttled), `UiTeam.luau:426-437` (Bosses button after a 2 s wait),
`UiScenarios.luau:5413` and `:5451-5494` (`ui_buttons` lacks `hud_unlock` in `Needs`: the "Summon tile at rebirth
0" failure), `:9263-9313` (cooldown pairs after `task.wait(0.3)`), `UiBossKing.luau:1374-1392`,
`UiBossMage.luau:1629-1650`. Totals: 178 fixed `task.wait(n)`, 206 clock comparisons.
Check: add `hud_unlock` to `Needs.ui_buttons`; `ui_boss_guide` asserts the auto-roll thread is stopped
(`Rolls` unchanged across two frames after `quiet` and `GachaService.IsRolling(player) == false` through a fixture)
before taking its baseline; `ui_run_visual` reports SKIP when `client_rendering` measured below 30 frames per
second.

**T-18. Patched production functions with no guaranteed restore.** Delegate, 7 of about 70 patch sites:
`Scenarios.luau:10771-10784` (`GachaService.RollInterval`), `BossPaidTests.luau:458-468`
(`MoneyService.AddGems`), `BossEventTests.luau:4684` (`Cfg.RefillWaitSeconds`), `TrackFxTests.luau:23`
(`Config.LIVE`), `BossGuideTests.luau:96-100`. In Studio these run in the real server's module cache, so a test
error leaves the session altered for the scenarios after it.
Check: a helper in `AcceptanceSupport.luau`, `Support.patch(tbl, key, value)`, that records the old value, and
`Support.restoreAll()` called by `Harness.server.luau` after every scenario; `harness_save` asserts
`Support.pending() == 0` at the end of a run.

**T-19. Game pass grant on purchase is not exercised.** `src/server/PassService.luau:112-117`. The tests use
`PassService.Owns` and `SetOwnerCheck`; the `PromptGamePassPurchaseFinished` handler (unknown id, `purchased ==
false`) is never called.
Test in `MonetizationTests.passes`, after moving the handler body to `PassService.OnPurchased(player, id,
purchased)`: `pass_granted_on_purchase`: attribute `Pass_<id> == true`; `pass_not_granted_when_cancelled`: nil
with `purchased = false`; `pass_unknown_id_ignored`: no attribute and no error.

**T-20. Systems and client scripts with no test.** Ranked by player impact: (1) remote handlers (T-01);
(2) save on leave and shutdown (T-06); (3) pass purchase handler (T-19); (4) `CheckpointService` handler
(`CheckpointService.luau:40`, one test file mentions the service); (5) `TerrainBuilder` (197 lines, only the
on-demand `terrain_built`, never in the full suite); (6) `LeaderboardService` (290 lines, one mention; feeds the
Best Roll pedestal, `Main.server.luau:244`); (7) `PlazaAccents` (312 lines, 0 mentions); (8) client scripts with 0
mentions in either test folder: `PowerUpView` (188 lines), `SidekickAltarView` (176), `BossLineRun` (167),
`BiomeMeshes` (203), `EdgeHaze` (114), `BiomeAmbience` (99), `BestRollView`, `VipTitle`, `RunnerEffectMotion`,
`VfxShowcase`, `AdminChat`, `TrackFxRun`, `IndexAnimeController`; (9) `Main.server.luau` start order itself.
Check: `registration_check` (T-10) also asserts every `*.client.luau` and every `src/server/*Service.luau` is
named in at least one test file, with a literal exemption list that needs a reason per row.

**T-21. Code and data that ship but are dead or belong to the other world.**
- `src/client/AutoRaceButton.client.luau`: disabled by `AutoRaceButton.meta.json` and guarded twice by
  `if script.Parent:FindFirstChild("RollToast") then return end` (lines 2-7). Never runs.
- `src/shared/TrackValidator.luau` (6,366 bytes) and `src/shared/PhysicsTargets.luau`: required only by tests, yet
  in `ReplicatedStorage.Shared`, which every client receives. `ServerTest/IvsCarNames.luau` is test data.
- `src/shared/BiomeMeshData/` holds only `.gitkeep`: an empty Folder ships (`BiomeDressing.luau:52` waits for it).
- Each place carries both worlds: `Shared/BiomeThemes/World2` is 984,809 source bytes (ten `*Draft.luau` files of
  68 to 155 KB) and is in the World 1 build; World 1's themes are in the World 2 build. `Shared` is 1,908,080 bytes
  per client. The design doc's "Join size" rule (line 949) is about exactly this kind of data. Not verified:
  whether World 1 requires the World 2 drafts at run time.
- `Scenarios.track` still reads `MinLength`, `MaxLength`, `MinLoops`, set by no brief.
Check: `build_contents.luau` (T-07): no `LocalScript` with `Disabled = true`; no empty Folder under `Shared`; a
size budget per build (`Shared` source bytes <= a literal ceiling), and, if the owner agrees to split by world,
`Shared.BiomeThemes.World2` absent from the World 1 build.

**T-22. Project files.** `default.project.json`, `world2.project.json`. Every `$path` exists (9 of 9, all
tracked) and no path or instance name is mapped twice; no duplicate sibling script names in either build. Two
weaknesses: (a) `world2.project.json` is a full copy that differs only by the `WorldId` IntValue (verified by
diffing the parsed trees), so an edit to one file can miss the other; (b) `ServerStorage.BakedModels` is in neither
build (it lives only in the saved Studio places), so `rojo build` does not produce a playable place and
`boss_models_placed` is 5 pass / 9 fail offline.
Check: `tools/lune/project_files.luau`: parse both files, assert every `$path` exists, and assert the two trees are
equal after removing `ReplicatedStorage.WorldId`; assert `WorldId.Value == 2` in the World 2 file and its absence
in the default file.

**T-23. UI checks that vanish with the tester's state.** Delegate: `UiShopMarket.luau:484-518` (prices skipped
when the pass is owned or paid luck is restricted; a failed `no_passes` setup is only a `warn` at
`UiScenarios.luau:9441-9444`), `UiBossEvent.luau:379`, `:1127`, `:1156`, `:1470`, `:1698` and
`UiSidekickTutorial.luau:138` (geometry skipped at viewport height 500 or less), `UiScenarios.luau:5760` and
`UiBossEvent.luau:1238` (skipped with reduced effects), `UiBoostsRebirth.luau:530` (all tip checks collapse to one
pass on a second run), `UiContracts.luau:856`.
Check: each skip adds a named failed check `state_missing:<what>` (the suite already has `stateMissing`, 62 call
sites) or goes through the SKIP path; `ui_harness_self` asserts the check count of `ui_shop` equals a literal.

**T-24. UI names that promise more than they check.** Delegate: `UiAccessibility.luau:787-794` (`ui_panel_focus`
runs mouse checks only; gamepad logic is in the manual scenario, which sends no input), `:612-614`
(`ui_safe_insets` on desktop: safe rectangle equals the screen), `UiResponsive.luau:1-19` (six viewports solved
from a hand-kept port, last regenerated 2026-10-26; the real phone layout code never runs), `UiTeam.luau:864-868`
(prompts checked for existence, never triggered), `UiBossGate.luau:31-33`.
Check: `ui_safe_insets` sets a non-zero inset through `GuiService` test seams or the Device Simulator and asserts
every HUD root's `AbsolutePosition.Y >= inset.Top`; rename the others to `*_mouse_only`, `*_model_only` until they
do more.

**T-25. World 2 runs with less coverage than World 1.** `ServerTest/TestConfig.luau:16-18` (`environment` skipped
in World 2), `Harness.server.luau:111-118`; documented in `docs/OWNER_QUESTIONS.md:242-255` (`npc` and `weather`
narrowed to World 1 inside scenarios that still report a pass). The World 2 biome checks exist only offline.
Check: `environment_w2` in `EnvironmentTests.luau`, taking its biome list from `TrackRegistry.Chain()` in World 2,
with the same prop-count, corridor and ledger checks; the offline `WORLD=2` biome run added to the pinned list.

### Low

**T-26. The owner's latest switch is not pinned.** `ServerTest/PlazaPiecesTests.luau:187`
(`exclusive_pedestal_follows_switch` compares against the switch itself). Commit 3976c659 hid the pedestal on the
owner's word; turning `PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE` back on passes every test. `merchants_switch_on`
(`PlazaBuildTests.luau:596`) shows the pattern.
Test: `flag("exclusive_pedestal_hidden_owner_2026_11_29", Pieces.EXCLUSIVE_PEDESTAL_LIVE == false)`.

**T-27. Toolchain not pinned.** No `rokit.toml` or `aftman.toml`; the tools are whatever is in `~/.local/bin`.
Check: add the pin file; CI runs `rokit install` and prints the four versions.

**T-28. Selene warnings.** 19 warnings, 14 in `BossEventTests.luau` (9), `Scenarios.luau` (4), `RelicTests.luau`
(1); live code: `AnimeSkin.luau`, `BossEventUi.client.luau`, `SidekickAttackView.luau`, `RaceService.luau`,
`UiBossEvent.luau`. Check: fix them, then the gate is `selene src` with exit 0.

**T-29. The biome harness decides pass or fail by text.** `tools/lune/biome_harness.luau:19-24`: a run fails when
the first argument of any `print` contains "FAIL". A failure printed in a later argument is missed, and an
information line with that word fails the run. Check: a `fail(message)` function that sets the flag; a self-test
that a deliberately bad pin makes the exit code 1.

**T-30. The lune runner hides warnings and starts two services only.** `tools/lune/server_scenarios.luau:519`
(`warn = function() end`), `:584-586`. Most offline reds are missing remotes. Check: start the same services as
`Main.server.luau` does, and collect `warn` lines into the report.

**T-31. Three UI post-conditions are used by no click.** `UiTest/UiBoostsRebirth.luau:677-690`
(`bag_shows_server_inventory`, `daily_shows_server_streak`, `boost_not_optimistic`) (delegate). Check:
`registration_check` asserts every After handler is used by a click.

**T-32. Order and real-player dependence.** `auto_racing` and `auto_roll_on` are not in `RESTORE_AFTER`, so every
UI scenario after `ui_runner_smooth` runs while racing and rolling (delegate). Check: add them to `RESTORE_AFTER`,
or have each scenario state its start state in `Needs`.

**T-33. A few tautologies.** About 6 of 4,480 server checks (delegate): `Phase2Tests.luau:403` (`Copies >= 0`),
`SidekickFollowTests.luau:82` (`Offset(row, 3.3) == Offset(row, 3.3)`), `PowerUpTests.luau:226`,
`UiScenarios.luau:8035-8042` (spec compared to itself); names off by content: `Scenarios.luau:5859`
(`turbo_roll_uses_luck_x10` checks x30), `:8969`. Check: replace with literals from the doc; rename.

**T-34. Live code branches on a test attribute.** `src/server/BossEventService.luau:261`, `:1272`,
`WeatherService.luau:118`, `LeaderboardService.luau:268` read `ServerTestRunning`. Only the server can set it, so
players cannot. Check: `build_contents` asserts the only writers of `ServerTestRunning` are under `ServerTest`.

**T-35. Nothing checks that `TestConfig.Enabled` is committed as false.** `ServerTest/TestConfig.luau:11`,
`Harness.server.luau:169`. Covered by check (c) of T-07.

## 4. Answers to the six questions, in short

1. Offline runs: section 2.
2. Tests that cannot fail, flaky tests, over-promising names: T-03, T-04, T-05, T-09, T-11, T-13 to T-18, T-23,
   T-24, T-33. The suite is mostly sound: literal-true checks are rare (about 6 server-side, 6 UI-side) and most
   early returns follow a failed check. The damaging pattern is expectations taken from the code under test.
3. Untested systems and remotes: T-01, T-06, T-19, T-20, T-25.
4. Place builds: both build and both hold what the project files map; World 2 differs only by `WorldId = 2`.
   Test code is inside both files and is removed at run time by `Main` (T-07). `UiTestSetup` and its test remotes
   are Studio-guarded. Admin commands are gated by owner, listed ids or group rank; the Studio allowance is
   and-ed with `IsStudio` (`AdminService.luau:127-132`). `BakedModels` is not in the builds (T-22).
5. Dead code and unused modules: T-21.
6. Project files: no missing path, no double mapping; duplication and the missing `BakedModels` are T-22.
