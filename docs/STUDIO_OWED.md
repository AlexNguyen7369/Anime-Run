# Studio runs owed

Every Studio scenario still owed, per world, compiled 2026-12-21 (agent-1, L23) from docs/BUGS.md ("Studio run owed",
"Studio proof owed", "World 1 run owed", "Studio rerun owed"), the agents' reports (handoff.md, commit messages) and
docs/OWNER_QUESTIONS.md. Run them in one pass once the Mac tunnel is back:

1. `lune run tools/lune/studio_owed <world>` checks this file and writes `build/studio/run_owed_w<world>.lua`
   (the list below, in run order, spliced into `tools/studio/run_owed.server.luau`).
2. Play the world's place at its window (World 1: 1271x406, the phone band; World 2: 1271x599), then paste
   `build/studio/run_owed_w<world>.lua` into execute_luau (Server). It runs every row whose Branch is the one the
   place serves (default `leftovers`), sets ReplicatedStorage `OwedDone` = true and returns at once (the run goes on).
3. When `OwedDone` is true, paste `tools/studio/read_owed.client.luau` into execute_luau (Client) for the
   pass and fail per scenario, with the failing checks.

Rules for the tables (checked by `tools/lune/studio_owed`):

- Kind is `server` (ServerTestOnly + ServerTestRun), `ui` (UiTestScenario) or `click` (UiTestClick, a UiSpec.Clicks Id). A UI scenario's server fixtures (its
  UiScenarios.Needs) run on their own. A click row gets the server setups ui-tester runs round a click: `snapshot`, the
  click's UiSpec NeedSetup ids (read at build time; a computed NeedSetup fails the build check), the click, then `restore`
  (L31). A click whose NeedSetup holds a setup that `restore` cannot undo (`no_passes`) fails the build check
  (L31b). The press itself is still a real mouse press: whoever drives Studio presses at the harness's `[UITEST] CLICK`
  target and sets UiTestClickDone, as for any click; with no press the row times out.
- A UI or click row is PASS only when the client's Output shows its result line and that line passed; a relay pass with no
  readable line is UNVERIFIED, which is not a pass (L31).
- Viewport is the window the row must run at: the world's default, or `phone` for a row that needs the Device Emulator
  (run separately; the runner skips any row whose Viewport is not the one it was given).
- Budget is the most seconds the runner waits for the row before it records a timeout and moves on (a UI row
  or click row normally ends early on the harness's UiTestScenarioDone; a server row on ServerTestRunning = false).
- Run order: every server row, then the UI rows, then the click rows, each in table order. A Branch other than `leftovers` names a
  branch the scenario exists on only (it is not run from this branch's places).

## World 1

| Scenario | Kind | Viewport | Budget | Branch | Proves | Source |
| --- | --- | --- | --- | --- | --- | --- |
| boss_king_arena | server | 1271x406 | 240 | leftovers | arena_ids_listed counts the 106 uploaded A3 mesh ids (offline 106/0) | BUGS boss-king-arena-ids-empty |
| weather | server | 1271x406 | 300 | leftovers | weather_variant_own_model_* use RunnerFactory.HasModel | BUGS weather-variant-model-lookup (L15) |
| roll_anim | server | 1271x406 | 300 | leftovers | the scenario follows the place's cast (offline 77/77) | OWNER_QUESTIONS World 2 test coverage gaps item 3 (e9d7cfad) |
| auto_toggle_burst_limited | server | 1271x406 | 240 | leftovers | AutoRacing toggles in a burst are rate-limited (red offline only: the lune mock's signal has no Once) | TestConfig, L20b c9af4d40 (registration: reachable since the fork for the first time) |
| relay | server | 1271x406 | 300 | rec7 | no runner write after EndLeg judged by value; expect 160/0, twice | PR #48, agent-1 relay-endleg-write 01f147fa |
| ui_leftover_client_bugs | ui | 1271x406 | 120 | leftovers | daily reply clears and fades; Secret rainbow stroke on screen; Enemies tab N / M DEFEATED | BUGS daily-status-never-clears, secret-rainbow-border-invisible, enemies-page-wrong-count (L1) |
| ui_index | ui | 1271x406 | 180 | leftovers | team_later_slots_equip_and_green: slots 2-3 keep EQUIP and the green border | BUGS index-equip-on-team-members (L1b) |
| ui_team | ui | 1271x406 | 300 | leftovers | boss button waits for SHOW_WAIT; page closed at end; teardown runs on error | BUGS ui-team-boss-button-race, ui-team-page-left-open, ui-team-teardown-on-error |
| ui_market | ui | 1271x406 | 180 | leftovers | market_detail_matches_item taps a tile first in the phone band | BUGS ui-market-detail-phone-band |
| ui_toast | ui | 1271x406 | 180 | leftovers | compact roll within the top 30 % (UiSpec.Compact.PhoneShare) | BUGS ui-short-window-contracts |
| ui_roll_anim | ui | 1271x406 | 240 | leftovers | compact_model_over_odds under the phone-band cap | BUGS ui-short-window-contracts |
| ui_hitboxes | ui | 1271x406 | 180 | leftovers | OpenTeam over panels after the owner's answer (a), L9 | BUGS ui-short-window-contracts |
| ui_bag_full | ui | 1271x406 | 180 | leftovers | makeBagRoom (BagRoom) frees room on the shared 89-character save | BUGS ui-bagfull-fixture-shared-roster (L19) |
| ui_ascension | ui | 1271x406 | 240 | leftovers | bag-room setup; text floor TextFits | BUGS ui-bagfull-fixture-shared-roster, index-frame-min-text-size |
| ui_roll_emphasized | ui | 1271x406 | 180 | leftovers | bag-room setup on the shared save | BUGS ui-bagfull-fixture-shared-roster |
| ui_runner_view_isolates_bad_rig | ui | 1271x406 | 180 | leftovers | bag-room setup on the shared save | BUGS ui-bagfull-fixture-shared-roster |
| ui_upgrades_hud_stays_hidden | ui | 1271x406 | 180 | leftovers | bag-room setup on the shared save | BUGS ui-bagfull-fixture-shared-roster |
| ui_boss_gate | ui | 1271x406 | 180 | leftovers | DismissDaily marks the auto-open done (no late popup) | BUGS ui-harness-daily-late-open |
| ui_fix_text_floor | ui | 1271x406 | 240 | leftovers | duel, Index and frame text drawn at 13 px or more (tabs 14) | BUGS duel-panels-text-under-13, index-frame-min-text-size, index-card-text-under-13, index-tabs-no-14-floor, team-text-floor (L10, L13) |
| ui_fix_rebirth_clip | ui | 1271x406 | 180 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size |
| ui_neon_trim | ui | 1271x406 | 180 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size |
| ui_boss_guide | ui | 1271x406 | 180 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size |
| ui_progression_layout | ui | 1271x406 | 180 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size |
| ui_progression_hud | ui | 1271x406 | 180 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size |
| ui_boss | ui | 1271x406 | 300 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size ("ui_boss_event") |
| ui_layout | ui | 1271x406 | 600 | leftovers | Index tabs clear of Close on phones; 14 px tabs fit; card grid; duel_* fit | BUGS index-enemies-tab-phone-overlap, inventory-tabs-min-1, index-tabs-no-14-floor, team-text-floor, index-card-text-under-13, duel-panels-text-under-13 |
| ui_shared_frames | ui | 1271x406 | 180 | leftovers | reused Header children not duplicated or left covering | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| ui_daily_cards | ui | 1271x406 | 180 | leftovers | the seven Daily reward cards and their states | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| ui_gift_cards | ui | 1271x406 | 180 | leftovers | the Shop's gift cards | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| ui_cosmetic_art | ui | 1271x406 | 180 | leftovers | 5 trails and 3 auras, each its own icon | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| ui_catalog_manifest | ui | 1271x406 | 180 | leftovers | CHARACTER_GACHA_SPEC Launch cast Index tiles, this world's catalog (catch-all Chance 1, L20c 29937d37) | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| ui_race_progress_map | ui | 1271x406 | 180 | leftovers | the race progress map on a fresh Hud.Build (RACE_PROGRESS_MAP_SPEC Look) | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| daily_claim | click | 1271x406 | 120 | leftovers | claiming the Daily; After daily_shows_server_streak (completion marks and Claim follow DailyStreak / DailyLast) | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| open_daily_claimed | click | 1271x406 | 120 | leftovers | opening the Daily once claimed; After daily_shows_server_streak (completion marks and Claim follow DailyStreak / DailyLast) | L20b c9af4d40 (registration: reachable since the fork for the first time) |

## World 2

| Scenario | Kind | Viewport | Budget | Branch | Proves | Source |
| --- | --- | --- | --- | --- | --- | --- |
| road_surface_clear | server | 1271x599 | 300 | leftovers | no_grass_under_any_road | BUGS w2-grass-through-road |
| boss_king_arena | server | 1271x599 | 240 | leftovers | arena_ids_listed counts the 106 uploaded A3 mesh ids | BUGS boss-king-arena-ids-empty |
| weather | server | 1271x599 | 300 | leftovers | weather_variant_own_model_* use RunnerFactory.HasModel | BUGS weather-variant-model-lookup (L15) |
| roll_anim | server | 1271x599 | 300 | leftovers | the scenario follows the place's cast (offline 77/77) | OWNER_QUESTIONS World 2 test coverage gaps item 3 (e9d7cfad) |
| auto_toggle_burst_limited | server | 1271x599 | 240 | leftovers | AutoRacing toggles in a burst are rate-limited (red offline only: the lune mock's signal has no Once) | TestConfig, L20b c9af4d40 (registration: reachable since the fork for the first time) |
| ui_tagin_primarypart | ui | 1271x599 | 180 | leftovers | the client rig's PrimaryPart is the Torso after a tag-in (World 1 green 5 of 5) | BUGS first-tag-in-camera-on-avatar (L7) |
| ui_leftover_client_bugs | ui | 1271x599 | 120 | leftovers | daily reply clears and fades; Secret rainbow stroke on screen; Enemies tab N / M DEFEATED | BUGS daily-status-never-clears, secret-rainbow-border-invisible, enemies-page-wrong-count (L1) |
| ui_index | ui | 1271x599 | 180 | leftovers | team_later_slots_equip_and_green | BUGS index-equip-on-team-members (L1b) |
| ui_team | ui | 1271x599 | 300 | leftovers | teardown runs on error; no regression | BUGS ui-team-teardown-on-error |
| ui_bag_full | ui | 1271x599 | 180 | leftovers | makeBagRoom (BagRoom) frees room on the shared save | BUGS ui-bagfull-fixture-shared-roster (L19) |
| ui_ascension | ui | 1271x599 | 240 | leftovers | bag-room setup; text floor TextFits | BUGS ui-bagfull-fixture-shared-roster, index-frame-min-text-size |
| ui_roll_emphasized | ui | 1271x599 | 180 | leftovers | bag-room setup on the shared save | BUGS ui-bagfull-fixture-shared-roster |
| ui_runner_view_isolates_bad_rig | ui | 1271x599 | 180 | leftovers | bag-room setup on the shared save | BUGS ui-bagfull-fixture-shared-roster |
| ui_upgrades_hud_stays_hidden | ui | 1271x599 | 180 | leftovers | bag-room setup on the shared save | BUGS ui-bagfull-fixture-shared-roster |
| ui_boss_gate | ui | 1271x599 | 180 | leftovers | DismissDaily marks the auto-open done (no late popup) | BUGS ui-harness-daily-late-open |
| ui_fix_text_floor | ui | 1271x599 | 240 | leftovers | duel, Index and frame text drawn at 13 px or more (tabs 14) | BUGS duel-panels-text-under-13, index-frame-min-text-size, index-card-text-under-13, index-tabs-no-14-floor, team-text-floor (L10, L13) |
| ui_fix_rebirth_clip | ui | 1271x599 | 180 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size |
| ui_neon_trim | ui | 1271x599 | 180 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size |
| ui_boss_guide | ui | 1271x599 | 180 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size |
| ui_progression_layout | ui | 1271x599 | 180 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size |
| ui_progression_hud | ui | 1271x599 | 180 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size |
| ui_boss | ui | 1271x599 | 300 | leftovers | TextFits after the 13 px floor | BUGS index-frame-min-text-size ("ui_boss_event") |
| ui_layout | ui | 1271x599 | 600 | leftovers | Index tabs clear of Close on phones; 14 px tabs fit; card grid; duel_* fit | BUGS index-enemies-tab-phone-overlap, inventory-tabs-min-1, index-tabs-no-14-floor, team-text-floor, index-card-text-under-13, duel-panels-text-under-13 |
| ui_shared_frames | ui | 1271x599 | 180 | leftovers | reused Header children not duplicated or left covering | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| ui_daily_cards | ui | 1271x599 | 180 | leftovers | the seven Daily reward cards and their states | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| ui_gift_cards | ui | 1271x599 | 180 | leftovers | the Shop's gift cards | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| ui_cosmetic_art | ui | 1271x599 | 180 | leftovers | 5 trails and 3 auras, each its own icon | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| ui_catalog_manifest | ui | 1271x599 | 180 | leftovers | CHARACTER_GACHA_SPEC Launch cast Index tiles, this world's catalog (catch-all Chance 1, L20c 29937d37) | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| ui_race_progress_map | ui | 1271x599 | 180 | leftovers | the race progress map on a fresh Hud.Build (RACE_PROGRESS_MAP_SPEC Look) | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| daily_claim | click | 1271x599 | 120 | leftovers | claiming the Daily; After daily_shows_server_streak (completion marks and Claim follow DailyStreak / DailyLast) | L20b c9af4d40 (registration: reachable since the fork for the first time) |
| open_daily_claimed | click | 1271x599 | 120 | leftovers | opening the Daily once claimed; After daily_shows_server_streak (completion marks and Claim follow DailyStreak / DailyLast) | L20b c9af4d40 (registration: reachable since the fork for the first time) |

## Not run by the runner (by hand)

- World 2 relay already ran (1/0, lead 2026-12-21); World 1's is the rec7 row above.
- Both worlds, feature/alex/rec7 (PR #48): the full server and UI runs against a main baseline at the same window
  (lead's handoff 2026-12-21; the World 2 full run was cut by the tunnel drop).
- World 2: pictures of Tracks 6, 7 and 1 near the camera, grass under the road (BUGS w2-grass-through-road).
- Both worlds: ui_team with the player attribute UiTestTeamThrow = true, which throws right after the reopen; the
  Team page must end closed (BUGS ui-team-teardown-on-error).
- Both worlds: ui_boss_gate alone with Daily unclaimed, DailyBoosts AutoShownDay = -1 and a panel open when it starts
  (BUGS ui-harness-daily-late-open).
- Both worlds: a duel or relay invite card closed within 0.15 s of a held ForceClose must not flash open or play its
  open sound (BUGS panelswitch-delayed-open-not-cancelled; offline panel_switch_test).
- Both worlds: walk away from the Summon altar until the hub streams out, then back: no Mythic model is built while the
  altar is streamed out and one shows on return (SidekickAltarView; BUGS altar-model-shown-while-streamed-out, L20c; offline
  sidekick_altar_view_test streamed_out_removed). No scenario drives streaming, so it is by hand.
- Both worlds: long character names at 13 px in an Index card about 70 px wide (index_card_text_fits_at_floor), and
  the blank band under Sidekick and Relic tiles (BUGS index-card-text-under-13).
- Phones (Device Emulator, height 500 or less): look at the duel panels in the shared band (L24, owner 2026-12-21;
  BUGS duel-panels-text-under-13) at a real phone size.
