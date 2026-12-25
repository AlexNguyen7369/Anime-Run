-- The offline gate (audit 2026-11-29 T-02, T-07, T-09, T-15; docs/audit/2026-11-29/tests.md). A pinned list of the server
-- scenarios that are green offline, per world, with a floor on their passed checks taken from the run of 2026-11-29 at
-- a1e72285, raised since as targets turned green or grew (2026-11-30 fa-rollanim: World 1: 54 green, World 2: 56).
-- Each runs in its own process through tools/lune/server_scenarios; a target passes when it reports fail = 0, at least
-- one check (a run with zero checks is a fail, T-09) and pass >= its floor.
-- Every other registered target is in EXCLUDED with the reason it is not green offline; nothing is silently left out
-- (tools/lune/registration_check asserts every scenario is in Scenarios.luau or here).
-- 2026-11-30 (fa-cleanup): server_scenarios sets ServerTestRunning as the Studio harness does, so an event started without a
-- boss is Big Raga, not a random pick: relics (World 1) and boss_mage_event (both worlds) are green and pinned here, and
-- relics in World 2 no longer goes red on the draws that picked another boss.
-- Also: stylua --check src, selene src (0 errors; warnings no more than SELENE_WARNINGS_MAX, today's count),
-- tools/lune/reexport_compare_test, tools/lune/reply_format_check (fa-econ2), tools/summon/check_hybrid.luau and
-- tools/lune/sound_group_check (lead 2026-11-30, the mute's limit), tools/lune/ui_theme_check (2026-12-08) and
-- tools/lune/analytics_check (2026-12-09, design doc 7 "Analytics"), each exit 0.
-- 2026-11-30 (fa-fix-loss): a row may carry a third field, extra environment for its run: FRAMES = "1" drives RunService
-- frames in server_scenarios (its header), so gems and race_progress_map (they wait on a race finish) run offline and are
-- pinned here. race_progress_map's floor 254 is its count once PlayerData.carryUnknown drops "01" (design doc 7 "Unknown
-- ids are kept" covers track numbers only); until that code fix it is red on v11_payload_and_release (253/1).
-- A red here is a finding to report, never a floor to lower.
--   lune run tools/lune/offline_suite [1|2|tools]  (from the repo root; SUITE_JOBS=<n> parallel runs, default 4)
local process = require("@lune/process")
local task = require("@lune/task")

local TIMEOUT = 300 -- s per target
local SELENE_WARNINGS_MAX = 19 -- 2026-11-29: 17 shadowing, 1 unused_variable, 1 roblox_manual_fromscale_or_fromoffset

-- { target, passed-check floor, extra environment or nil }
local GREEN = {
	[1] = {
		{ "Scenarios.admin_rank", 16 },
		{ "Scenarios.awakening", 44 },
		{ "Scenarios.bag", 113 },
		{ "Scenarios.biome_mesh_color", 17 },
		{ "Scenarios.boss_anim", 120 },
		{ "Scenarios.boss_guide", 101 },
		{ "Scenarios.boss_king_anim", 328 },
		{ "Scenarios.boss_king_arena", 106 }, -- 2026-12-21 (L17): green since the A3 uploads of 2026-11-30 (BUGS boss-king-arena-ids-empty)
		{ "Scenarios.boss_king_event", 101 },
		{ "Scenarios.boss_mage_anim", 408 },
		{ "Scenarios.boss_mage_arena", 87 },
		{ "Scenarios.boss_mage_event", 301 }, -- new 2026-11-30 (ServerTestRunning set offline)
		{ "Scenarios.catalog", 21 },
		{ "Scenarios.chain", 14 },
		{ "Scenarios.character_models", 43 },
		{ "Scenarios.checkpoints", 11 },
		{ "Scenarios.daily_login", 59 },
		{ "Scenarios.data", 158 },
		{ "Scenarios.economy", 12 },
		{ "Scenarios.gacha", 408 },
		{ "Scenarios.gems", 85, { FRAMES = "1" } }, -- new 2026-11-30 (fa-fix-loss: FRAMES)
		{ "Scenarios.gifting", 38 },
		{ "Scenarios.gift_mailbox", 33 },
		{ "Scenarios.harness_save", 24 },
		{ "Scenarios.hud", 35 },
		{ "Scenarios.odds", 21 },
		{ "Scenarios.passes", 55 },
		{ "Scenarios.plaza_build_pending", 1 },
		{ "Scenarios.plaza_build", 271 },
		{ "Scenarios.plaza_pieces", 324 },
		{ "Scenarios.race_progress_map", 254, { FRAMES = "1" } }, -- new 2026-11-30 (fa-fix-loss: FRAMES)
		{ "Scenarios.rebirth", 60 },
		{ "Scenarios.relics", 722 }, -- new 2026-11-30 (ServerTestRunning set offline)
		{ "Scenarios.roll_anim", 78 },
		{ "Scenarios.sidekick_attacks", 619 },
		{ "Scenarios.sidekick_follow", 97 },
		{ "Scenarios.sidekick_pity", 202 }, -- owner 2026-12-04: one banner Legendary, so one legendary_random_ check
		{ "Scenarios.sidekick_rotation", 419 }, -- owner 2026-12-04: 1 Legendary + 1 Rare per slot, so fewer per-id checks; 18 new rule checks
		{ "Scenarios.sidekicks", 361 },
		{ "Scenarios.sidekick_tutorial", 54 },
		{ "Scenarios.slot_items", 21 },
		{ "Scenarios.squad", 54 }, -- new 2026-12-08 (design doc 4.50 Squad Bonus)
		{ "Scenarios.team_bonus", 17 },
		{ "Scenarios.team", 45 },
		{ "Scenarios.track_fx", 107 },
		{ "Scenarios.w2_mesh_turn", 4 },
		{ "Scenarios.world2_cast", 121 },
		{ "Scenarios.world2_rewards", 21 },
		{ "Scenarios.world2_sendback", 23 },
		{ "Scenarios.world2_skies", 8 },
		{ "Scenarios.world2_summon", 21 },
		{ "Scenarios.world2_team", 42 },
		{ "Scenarios.weather_variant_models", 4 }, -- new 2026-12-21 (L15: weather_variant_own_model_* lookup fixtures)
		{ "Scenarios.bag_room", 12 }, -- new 2026-12-21 (L19: the UI harness bag room on a save over the cap)
		{ "Scenarios.bag_world", 25 }, -- new 2026-12-21 (L25: the bag counts this world's cast only, owner 2026-12-21)
		{ "Scenarios.world2_welcome", 26 },
		{ "Scenarios.badges", 73 }, -- design doc 4.51 (2026-12-08); 73 with BadgeAwarded notify (2026-12-23)
		{ "Scenarios.ascension", 82 }, -- design doc 4.52 (2026-12-09)
		{ "Scenarios.ascension_perks", 98 }, -- design doc 4.52 perk list (owner 2026-12-16)
		{ "Scenarios.audio_settings", 47 }, -- design doc 4.58 saved sliders (owner 2026-12-23), AUDIO_SPEC 6, SAVE_SPEC v22
		{ "Scenarios.audio_sound_groups", 40 }, -- design doc 4.58, AUDIO_SPEC 2: SoundGroups Get, buses, Apply, Duck
		{ "Scenarios.analytics", 132, { FRAMES = "1" } }, -- design doc 7 "Analytics" (2026-12-09; funnel steps 9-11 2026-12-16)
		{ "Scenarios.ghost_race", 45, { FRAMES = "1" } }, -- design doc 4.54 Ghost races (2026-12-16)
		{ "Scenarios.event_drops", 67, { FRAMES = "1" } }, -- design doc 4.55 Event drops (2026-12-16; +8 World 1 only, owner ruling 2026-12-24)
		{ "Scenarios.relay", 185, { FRAMES = "1", SIGNALS = "deferred" } }, -- design doc 4.57 Relay runs, server half (2026-12-16; +10 Result.Out; +22 PR #48 fixes; +3 no seat; +6 re-review; +1 values at Result, deferred like Studio 2026-12-21; +7 leave while a leg starts, R3 2026-12-21; +4 adoption review; +14 skipped first clears, owner ruling 2026-12-24)
		{ "Scenarios.upgrade_tree_look", 39 }, -- design doc 4.46 "neon dojo trim" (2026-12-08)
		{ "Scenarios.ascension_ui", 50 }, -- design doc 4.52 Ascension UI (2026-12-09; +2 restart line; +14 perks 2026-12-16)
		{ "Scenarios.relay_ui", 111 }, -- design doc 4.57 relay lobby UI rules (RELAY_SPEC 7, 2026-12-16; +6 accept card CardOnShow / CardClosedWhileHeld, rec7 R1 2026-12-21; +2 adoption review)
		{ "Scenarios.stars", 63 }, -- design doc 4.53 Copies stars (2026-12-16)
		{ "Scenarios.stars_ui", 14 }, -- design doc 4.53, STARS_SPEC 3 texts (2026-12-16)
		{ "Scenarios.run_styles", 56 }, -- design doc 4.56 Series run styles (2026-12-16; +4 NPC stride)
		{ "Scenarios.music_stings", 15 }, -- AUDIO_SPEC 5: stings after Rebirth, MetaAscension, DuelWin (2026-12-23)
		{ "Scenarios.music_state", 31 }, -- AUDIO_SPEC 5: music slot priority, licensed then fallback (2026-12-23)
		{ "Scenarios.biome_audio", 47 }, -- BIOME_ENVIRONMENT_SPEC 6 bank keys (2026-12-23; needs Shared/AudioBank, Lane B)
		{ "Scenarios.fix_pass", 17 }, -- the UI fix pass (owner 2026-12-08)
		{ "Scenarios.duel_band", 14 }, -- DUEL_SPEC 3: duel panels in the shared band, 13 px text (owner 2026-12-21)
		{ "Scenarios.index_card_fit", 18 }, -- 4.42: the Index card name at 13 px (BUGS index-card-name-width)
		{ "Scenarios.index_card_pages_fit", 31 }, -- 4.42: Sidekick / Relic card names at 13 px (BUGS index-sidekick-relic-card-name-width)
		{ "Scenarios.boss_hud_fit", 42 }, -- BOSS_EVENT_SPEC "Team HUD": cells and plate at 13 px (BUGS boss-prep-text-fits); phones too, the grid gives way (owner ruling 2026-12-24)
		{ "Scenarios.world_gate_rule", 35 },
		-- the Sakura Dojo Hub (owner 2026-11-30, WRS 4.5 "Tests"): green since the option A build (2026-12-01)
		{ "Scenarios.hub_layout", 155 }, -- 2026-12-02: remodel draft 4 moved-piece checks, hub_koi_pond_kept (design doc 4.43 item 13)
		{ "Scenarios.hub_dressing", 19 }, -- 2026-12-02: remodel draft 4 dressing (assets/hub_draft4): interior, ring, sightlines
		{ "Scenarios.hub_paths", 81 }, -- 2026-12-02: remodel draft 4 (design doc 4.43 item 13): gate roads, closed path, old spots
		{ "Scenarios.hub_terraces", 25 }, -- 2026-12-02: remodel draft 4: 4 terraces, all with steps
		{ "Scenarios.hub_altar_gates", 16 },
		{ "Scenarios.hub_leaderboards", 39 }, -- 2026-12-09: + boards_placed_three (design doc 4.52 Ascension board)
		{ "Scenarios.hub_pedestals", 20 },
		{ "Scenarios.hub_altar_court", 22 },
		{ "Scenarios.hub_altar_eligibility", 28 },
		{ "Scenarios.hub_boss_gate_eligibility", 23 },
		{ "Scenarios.hub_items_prompt", 27 },
		{ "Scenarios.hub_quests_prompt", 15 },
		{ "Scenarios.hub_road_clearance", 8 },
		{ "Scenarios.hub_rim_natural", 9 },
		{ "Scenarios.hub_lights", 4 }, -- WRS 4.5 "Budgets" (2026-12-01)
		{ "Scenarios.world_travel_review", 55 },
		{ "Scenarios.world_travel", 27 },
		{ "WorldIdTests.world_id_race", 4 },
		{ "RemoteGuardTests.remote_guards", 170 }, -- new 2026-11-29 (T-01); 170 with SetAudioSettings (design doc 4.58)
		-- L20b (2026-12-21): registered in Scenarios.luau but in no list until now; today's counts
		{ "Scenarios.passes_finished_signal_needs_ownership", 7, { FRAMES = "1" } }, -- waits a Heartbeat (SecurityAuditTests:186)
		{ "Scenarios.equip_mid_run_keeps_slot_cruise", 7 },
		{ "Scenarios.boss_gear_locked_in_event", 18 },
		{ "Scenarios.gift_forged_cancel_keeps_route", 5 },
		{ "Scenarios.gift_pending_prepare_no_write", 4 },
		{ "Scenarios.bag_sell_many_refuses_dictionary", 9 },
		{ "Scenarios.duel_target_free_while_picking", 15 },
		{ "Scenarios.duel_countdown_forfeit_no_win", 14 },
		{ "Scenarios.duel_pick_cancel", 13 },
		{ "Scenarios.duel_held_target_and_target_left", 16 },
		{ "Scenarios.boss_dodge_huge_index_refused", 12 },
		{ "Scenarios.rules_audit_names", 3 },
		{ "Scenarios.rules_audit_arith", 146 },
		{ "Scenarios.rules_audit_boss", 10 },
		{ "Scenarios.bigmoney", 25 },
		{ "Scenarios.bigmoney_service", 81 },
		{ "Scenarios.bigmoney_live", 146 },
		{ "Scenarios.perf_route_payload", 3 },
		{ "Scenarios.perf_runner_particles", 2 },
		{ "Scenarios.perf_duel_idle_alloc", 2 },
	},
	[2] = {
		{ "Scenarios.admin_rank", 16 },
		{ "Scenarios.awakening", 83 },
		{ "Scenarios.bag", 113 },
		{ "Scenarios.biome_mesh_color", 17 },
		{ "Scenarios.boss_anim", 120 },
		{ "Scenarios.boss_guide", 101 },
		{ "Scenarios.boss_king_anim", 328 },
		{ "Scenarios.boss_king_arena", 106 }, -- 2026-12-21 (L17): green since the A3 uploads of 2026-11-30 (BUGS boss-king-arena-ids-empty)
		{ "Scenarios.boss_king_event", 101 },
		{ "Scenarios.boss_mage_anim", 408 },
		{ "Scenarios.boss_mage_arena", 87 },
		{ "Scenarios.boss_mage_event", 301 }, -- new 2026-11-30 (ServerTestRunning set offline)
		{ "Scenarios.catalog", 21 },
		{ "Scenarios.chain", 14 },
		{ "Scenarios.character_models", 43 },
		{ "Scenarios.checkpoints", 11 },
		{ "Scenarios.daily_login", 59 },
		{ "Scenarios.data", 158 },
		{ "Scenarios.economy", 12 },
		{ "Scenarios.gacha", 396 },
		{ "Scenarios.gems", 85, { FRAMES = "1" } }, -- new 2026-11-30 (fa-fix-loss: FRAMES)
		{ "Scenarios.gifting", 38 },
		{ "Scenarios.gift_mailbox", 33 },
		{ "Scenarios.harness_save", 24 },
		{ "Scenarios.hud", 35 },
		{ "Scenarios.odds", 21 },
		{ "Scenarios.passes", 55 },
		{ "Scenarios.plaza_build_pending", 1 },
		{ "Scenarios.plaza_build", 271 },
		{ "Scenarios.plaza_pieces", 324 },
		{ "Scenarios.race_progress_map", 254, { FRAMES = "1" } }, -- new 2026-11-30 (fa-fix-loss: FRAMES)
		{ "Scenarios.rebirth", 60 },
		{ "Scenarios.relics", 722 },
		{ "Scenarios.roll_anim", 78 },
		{ "Scenarios.sidekick_attacks", 619 },
		{ "Scenarios.sidekick_follow", 93 },
		{ "Scenarios.sidekick_pity", 202 }, -- owner 2026-12-04: one banner Legendary, so one legendary_random_ check
		{ "Scenarios.sidekick_rotation", 419 }, -- owner 2026-12-04: 1 Legendary + 1 Rare per slot, so fewer per-id checks; 18 new rule checks
		{ "Scenarios.sidekicks", 361 },
		{ "Scenarios.sidekick_tutorial", 54 },
		{ "Scenarios.slot_items", 21 },
		{ "Scenarios.squad", 54 }, -- new 2026-12-08 (design doc 4.50 Squad Bonus)
		{ "Scenarios.team_bonus", 17 },
		{ "Scenarios.team", 45 },
		{ "Scenarios.track_fx", 137 },
		{ "Scenarios.w2_mesh_turn", 9 },
		{ "Scenarios.world2_cast", 121 },
		{ "Scenarios.world2_lighting", 61 },
		{ "Scenarios.world2_rewards", 21 },
		{ "Scenarios.world2_sendback", 23 },
		{ "Scenarios.world2_skies", 81 },
		{ "Scenarios.world2_summon", 21 },
		{ "Scenarios.world2_team", 43 },
		{ "Scenarios.weather_variant_models", 4 }, -- new 2026-12-21 (L15: weather_variant_own_model_* lookup fixtures)
		{ "Scenarios.bag_room", 12 }, -- new 2026-12-21 (L19: the UI harness bag room on a save over the cap)
		{ "Scenarios.bag_world", 25 }, -- new 2026-12-21 (L25: the bag counts this world's cast only, owner 2026-12-21)
		{ "Scenarios.world2_welcome", 24 },
		{ "Scenarios.badges", 74 }, -- design doc 4.51 (2026-12-08); 74 with BadgeAwarded notify (2026-12-23)
		{ "Scenarios.ascension", 82 }, -- design doc 4.52 (2026-12-09)
		{ "Scenarios.ascension_perks", 98 }, -- design doc 4.52 perk list (owner 2026-12-16)
		{ "Scenarios.audio_settings", 47 }, -- design doc 4.58 saved sliders (owner 2026-12-23), AUDIO_SPEC 6, SAVE_SPEC v22
		{ "Scenarios.audio_sound_groups", 40 }, -- design doc 4.58, AUDIO_SPEC 2: SoundGroups Get, buses, Apply, Duck
		{ "Scenarios.analytics", 128, { FRAMES = "1" } }, -- design doc 7 "Analytics" (2026-12-09; funnel steps 9-11 2026-12-16)
		{ "Scenarios.ghost_race", 45, { FRAMES = "1" } }, -- design doc 4.54 Ghost races (2026-12-16)
		{ "Scenarios.event_drops", 67, { FRAMES = "1" } }, -- design doc 4.55 Event drops (2026-12-16; +8 World 1 only, owner ruling 2026-12-24)
		{ "Scenarios.relay", 185, { FRAMES = "1", SIGNALS = "deferred" } }, -- design doc 4.57 Relay runs, server half (2026-12-16; +10 Result.Out; +22 PR #48 fixes; +3 no seat; +6 re-review; +1 values at Result, deferred like Studio 2026-12-21; +7 leave while a leg starts, R3 2026-12-21; +4 adoption review; +14 skipped first clears, owner ruling 2026-12-24)
		{ "Scenarios.upgrade_tree_look", 39 }, -- design doc 4.46 "neon dojo trim" (2026-12-08)
		{ "Scenarios.ascension_ui", 50 }, -- design doc 4.52 Ascension UI (2026-12-09; +2 restart line; +14 perks 2026-12-16)
		{ "Scenarios.relay_ui", 111 }, -- design doc 4.57 relay lobby UI rules (RELAY_SPEC 7, 2026-12-16; +6 accept card CardOnShow / CardClosedWhileHeld, rec7 R1 2026-12-21; +2 adoption review)
		{ "Scenarios.stars", 65 }, -- design doc 4.53 Copies stars (2026-12-16)
		{ "Scenarios.stars_ui", 14 }, -- design doc 4.53, STARS_SPEC 3 texts (2026-12-16)
		{ "Scenarios.run_styles", 56 }, -- design doc 4.56 Series run styles (2026-12-16; +4 NPC stride)
		{ "Scenarios.music_stings", 15 }, -- AUDIO_SPEC 5: stings after Rebirth, MetaAscension, DuelWin (2026-12-23)
		{ "Scenarios.music_state", 31 }, -- AUDIO_SPEC 5: music slot priority, licensed then fallback (2026-12-23)
		{ "Scenarios.biome_audio", 53 }, -- BIOME_ENVIRONMENT_SPEC 6 bank keys (2026-12-23; needs Shared/AudioBank, Lane B)
		{ "Scenarios.fix_pass", 17 }, -- the UI fix pass (owner 2026-12-08)
		{ "Scenarios.duel_band", 14 }, -- DUEL_SPEC 3: duel panels in the shared band, 13 px text (owner 2026-12-21)
		{ "Scenarios.index_card_fit", 18 }, -- 4.42: the Index card name at 13 px (BUGS index-card-name-width)
		{ "Scenarios.index_card_pages_fit", 31 }, -- 4.42: Sidekick / Relic card names at 13 px (BUGS index-sidekick-relic-card-name-width)
		{ "Scenarios.boss_hud_fit", 42 }, -- BOSS_EVENT_SPEC "Team HUD": cells and plate at 13 px (BUGS boss-prep-text-fits); phones too, the grid gives way (owner ruling 2026-12-24)
		{ "Scenarios.world_gate_rule", 35 },
		-- the Sakura Dojo Hub (owner 2026-11-30, WRS 4.5 "Tests"): green since the option A build (2026-12-01)
		{ "Scenarios.hub_layout", 155 }, -- 2026-12-02: remodel draft 4 moved-piece checks, hub_koi_pond_kept (design doc 4.43 item 13)
		{ "Scenarios.hub_dressing", 19 }, -- 2026-12-02: remodel draft 4 dressing (assets/hub_draft4): interior, ring, sightlines
		{ "Scenarios.hub_paths", 81 }, -- 2026-12-02: remodel draft 4 (design doc 4.43 item 13): gate roads, closed path, old spots
		{ "Scenarios.hub_terraces", 25 }, -- 2026-12-02: remodel draft 4: 4 terraces, all with steps
		{ "Scenarios.hub_altar_gates", 16 },
		{ "Scenarios.hub_leaderboards", 39 }, -- 2026-12-09: + boards_placed_three (design doc 4.52 Ascension board)
		{ "Scenarios.hub_pedestals", 20 },
		{ "Scenarios.hub_altar_court", 22 },
		{ "Scenarios.hub_altar_eligibility", 28 },
		{ "Scenarios.hub_boss_gate_eligibility", 23 },
		{ "Scenarios.hub_items_prompt", 27 },
		{ "Scenarios.hub_quests_prompt", 15 },
		{ "Scenarios.hub_road_clearance", 8 },
		{ "Scenarios.hub_rim_natural", 9 },
		{ "Scenarios.hub_lights", 4 }, -- WRS 4.5 "Budgets" (2026-12-01)
		{ "Scenarios.world_travel_review", 55 },
		{ "Scenarios.world_travel", 27 },
		{ "World2TrackTests.world2_tracks", 121 },
		{ "WorldIdTests.world_id_race", 4 },
		{ "RemoteGuardTests.remote_guards", 170 }, -- new 2026-11-29 (T-01); 170 with SetAudioSettings (design doc 4.58)
		-- L20b (2026-12-21): registered in Scenarios.luau but in no list until now; today's counts
		{ "Scenarios.passes_finished_signal_needs_ownership", 7, { FRAMES = "1" } }, -- waits a Heartbeat (SecurityAuditTests:186)
		{ "Scenarios.equip_mid_run_keeps_slot_cruise", 7 },
		{ "Scenarios.boss_gear_locked_in_event", 18 },
		{ "Scenarios.gift_forged_cancel_keeps_route", 5 },
		{ "Scenarios.gift_pending_prepare_no_write", 4 },
		{ "Scenarios.bag_sell_many_refuses_dictionary", 9 },
		{ "Scenarios.duel_target_free_while_picking", 15 },
		{ "Scenarios.duel_countdown_forfeit_no_win", 14 },
		{ "Scenarios.duel_pick_cancel", 13 },
		{ "Scenarios.duel_held_target_and_target_left", 16 },
		{ "Scenarios.boss_dodge_huge_index_refused", 12 },
		{ "Scenarios.rules_audit_names", 3 },
		{ "Scenarios.rules_audit_arith", 146 },
		{ "Scenarios.rules_audit_boss", 10 },
		{ "Scenarios.bigmoney", 25 },
		{ "Scenarios.bigmoney_service", 81 },
		{ "Scenarios.bigmoney_live", 146 },
		{ "Scenarios.perf_route_payload", 3 },
		{ "Scenarios.perf_runner_particles", 2 },
		{ "Scenarios.perf_duel_idle_alloc", 2 },
	},
}

-- target = why it is not in GREEN (mock limits unless marked NOT VERIFIED)
local EXCLUDED = {
	[1] = {
		["World2TrackTests.world2_tracks"] = "World 1: checks only that it is not World 2 (one literal pass, audit T-11)",
		["Scenarios.world2_lighting"] = "World 2 only (audit T-11): no check in World 1; Studio reports it as SKIP (TestConfig.World2Only)",
		["Scenarios.admin"] = "Remotes.AdminMessage missing: the runner starts only GachaService and SidekickService (red 68/2)",
		["Scenarios.assets_ip"] = "needs TerrainReady (terrain is not built offline) (red 61/3)",
		["Scenarios.auto_restart"] = "mock signal has no Once (RunnerService:377) (red 2/1)",
		["Scenarios.auto_toggle"] = "Remotes.SetAutoRace and the live chain are absent offline (no RunnerService.Start, no built track) (red 2/3)",
		["Scenarios.bank"] = "needs a built NPC chain and a driven run (no physics offline) (red 2/1)",
		["Scenarios.biome_runtime"] = "BiomeAssets loading and build yields need the engine's asset loader (red 10/3)",
		["Scenarios.boss_arena"] = "WorldRoot:Raycast missing in the mock (BossArenaTests:238) (red 153/1)",
		["Scenarios.boss_event"] = "times out (> 180 s) offline (TIMEOUT)",
		["Scenarios.boss_models_placed"] = "ServerStorage.BakedModels is not in the repo (Studio places only) (red 5/9)",
		["Scenarios.boss_paid"] = "Remotes BossBuy / GemPackBuy / BossUseCredit missing: ShopService is not started by the runner (red 176/3)",
		["Scenarios.duel"] = "Remotes.Duel missing and no live three-track route offline (red 12/3)",
		["Scenarios.environment"] = "NOT RUN: EnvironmentTests:384 nil GetChildren (no built biomes offline) (NOTRUN)",
		["Scenarios.index"] = "no built track: TrackBuilder:618 indexes a nil part (mock) (red 37/1)",
		["Scenarios.late_data"] = "the join snapshot is taken by Harness.server only, never offline (red 74/32)",
		["Scenarios.money"] = "NOT RUN: TrackBuilder:618 nil X (no built track offline) (NOTRUN)",
		["Scenarios.multiplayer"] = "no NPC race remote and no collision groups in the mock (red 2/3)",
		["Scenarios.npc"] = "needs a built NPC chain and a driven run (no physics offline) (red 22/1)",
		["Scenarios.powerups"] = "no live route offline (no built track) (red 1/1)",
		["Scenarios.race"] = "NOT RUN: TrackBuilder:618 nil X (no built track offline) (NOTRUN)",
		["Scenarios.road_surface_clear"] = "times out (> 180 s) offline (TIMEOUT)",
		["Scenarios.runner_effects"] = "times out (> 180 s) offline (TIMEOUT)",
		["Scenarios.runner"] = "no live route offline (no built track) (red 25/1)",
		["Scenarios.scrap"] = "NOT RUN: FindFirstAncestorWhichIsA is missing in the mock (NOTRUN)",
		["Scenarios.server_lighting_unchanged"] = "NOT RUN: EnvironmentTests:384 nil GetChildren (no built biomes offline) (NOTRUN)",
		["Scenarios.shop_purchases"] = "Remotes.RedeemCode missing and no live test player offline (red 51/2)",
		["Scenarios.spawn_area"] = "no built spawn area or live chain offline (red 13/2; the floor checks moved to hub_layout with the Sakura Dojo Hub)",
		["Scenarios.speed_probe"] = "NOT RUN: TrackBuilder:618 nil X (no built track offline) (NOTRUN)",
		["Scenarios.stamina"] = "no RunEvent remote and no live route offline (red 7/2)",
		["Scenarios.team_fill"] = "times out (> 180 s) offline (TIMEOUT)",
		["Scenarios.terrain_built"] = "needs TerrainReady (terrain is not built offline) (red 0/1)",
		["Scenarios.track_loading"] = "times out (> 180 s) offline (TIMEOUT)",
		["Scenarios.tunnel_clear"] = "no tunnel folders offline (World 1 tracks not built) (red 0/1)",
		["Scenarios.upgrades"] = "Remotes.BuyUpgrade missing: UpgradeService is not started by the runner (red 94/2)",
		["Scenarios.weather"] = "no live NPC route offline (no built track) (red 885/2)",
		["Scenarios.world_arrival"] = "arrival_wired_to_admin_check reads a Source, not readable offline (NOT VERIFIED) (red 13/1)",
		["Scenarios.world_layout"] = "no built hub or Track 1 start offline (red 0/2)",
		["Scenarios.world_travel_freeze"] = "mock signal has no Once (RunnerService:377) (red 1/1)",
		["Scenarios.zone_switch"] = "needs TerrainReady and the plaza attributes (not built offline) (red 14/32)",
		["Scenarios.altar_motion"] = "needs Client/PortalMotion, which the server mock does not mount (src/client); its checks run offline in tools/lune/altar_motion_test (a tool below, green)",
		["Scenarios.sound_groups_live"] = "live Workspace after join and a race: no player, no WorldSfx (ImpactSounds.server not run) and no built track offline (red 3/3); its offline half is tools/lune/sound_group_check",
		["Scenarios.auto_toggle_burst_limited"] = "mock signal has no Once (RunnerService:377) (red 2/1); in TestConfig.Scenarios for Studio (L20b)",
		["Scenarios.harness_scripts_guard_studio"] = "reads Script.Source, which needs plugin security (an Edit-mode command run) (red 0/3); in no TestConfig list (L20b)",
		["Scenarios.perf_build_stall"] = "reads the live tracks Main.server builds (Studio only, PerfAuditTests header) (red 0/1); TestConfig.OnDemand (L20b)",
		["Scenarios.perf_terrain_budget"] = "waits for TerrainReady (Studio only, PerfAuditTests header) (red 0/1); TestConfig.OnDemand (L20b)",
	},
	[2] = {
		["Scenarios.tunnel_clear"] = "World 1 only (audit T-11): World 2 has no tunnel; Studio reports it as SKIP (TestConfig.World1Only)",
		["Scenarios.admin"] = "Remotes.AdminMessage missing: the runner starts only GachaService and SidekickService (red 68/2)",
		["Scenarios.assets_ip"] = "needs TerrainReady (terrain is not built offline) (red 61/3)",
		["Scenarios.auto_restart"] = "mock signal has no Once (RunnerService:377) (red 2/1)",
		["Scenarios.auto_toggle"] = "Remotes.SetAutoRace and the live chain are absent offline (no RunnerService.Start, no built track) (red 2/3)",
		["Scenarios.bank"] = "needs a built NPC chain and a driven run (no physics offline) (red 2/1)",
		["Scenarios.biome_runtime"] = "BiomeAssets loading and build yields need the engine's asset loader (red 10/4)",
		["Scenarios.boss_arena"] = "WorldRoot:Raycast missing in the mock (BossArenaTests:238) (red 153/1)",
		["Scenarios.boss_event"] = "times out (> 180 s) offline (TIMEOUT)",
		["Scenarios.boss_models_placed"] = "ServerStorage.BakedModels is not in the repo (Studio places only) (red 5/9)",
		["Scenarios.boss_paid"] = "Remotes BossBuy / GemPackBuy / BossUseCredit missing: ShopService is not started by the runner (red 176/3)",
		["Scenarios.duel"] = "Remotes.Duel missing and no live three-track route offline (red 12/3)",
		["Scenarios.environment"] = "NOT RUN: EnvironmentTests:384 nil GetChildren (no built biomes offline) (NOTRUN)",
		["Scenarios.index"] = "no built track: TrackBuilder:618 indexes a nil part (mock) (red 37/1)",
		["Scenarios.late_data"] = "the join snapshot is taken by Harness.server only, never offline (red 74/32)",
		["Scenarios.money"] = "NOT RUN: TrackBuilder:618 nil X (no built track offline) (NOTRUN)",
		["Scenarios.multiplayer"] = "no NPC race remote and no collision groups in the mock (red 2/3)",
		["Scenarios.npc"] = "needs a built NPC chain and a driven run (no physics offline) (red 22/1)",
		["Scenarios.powerups"] = "no live route offline (no built track) (red 1/1)",
		["Scenarios.race"] = "NOT RUN: TrackBuilder:618 nil X (no built track offline) (NOTRUN)",
		["Scenarios.road_surface_clear"] = "times out (> 180 s) offline (TIMEOUT)",
		["Scenarios.runner_effects"] = "times out (> 180 s) offline (TIMEOUT)",
		["Scenarios.runner"] = "no live route offline (no built track) (red 25/1)",
		["Scenarios.scrap"] = "NOT RUN: FindFirstAncestorWhichIsA is missing in the mock (NOTRUN)",
		["Scenarios.server_lighting_unchanged"] = "NOT RUN: EnvironmentTests:384 nil GetChildren (no built biomes offline) (NOTRUN)",
		["Scenarios.shop_purchases"] = "Remotes.RedeemCode missing and no live test player offline (red 51/2)",
		["Scenarios.spawn_area"] = "no built spawn area or live chain offline (red 13/2; the floor checks moved to hub_layout with the Sakura Dojo Hub)",
		["Scenarios.speed_probe"] = "NOT RUN: TrackBuilder:618 nil X (no built track offline) (NOTRUN)",
		["Scenarios.stamina"] = "no RunEvent remote and no live route offline (red 7/2)",
		["Scenarios.team_fill"] = "times out (> 180 s) offline (TIMEOUT)",
		["Scenarios.terrain_built"] = "needs TerrainReady (terrain is not built offline) (red 0/1)",
		["Scenarios.track_loading"] = "times out (> 180 s) offline (TIMEOUT)",
		["Scenarios.upgrades"] = "Remotes.BuyUpgrade missing: UpgradeService is not started by the runner (red 94/2)",
		["Scenarios.weather"] = "no live NPC route offline (no built track) (red 804/2)",
		["Scenarios.world_arrival"] = "arrival_wired_to_admin_check reads a Source, not readable offline (NOT VERIFIED) (red 13/1)",
		["Scenarios.world_layout"] = "no built hub or Track 1 start offline (red 0/2)",
		["Scenarios.world_travel_freeze"] = "mock signal has no Once (RunnerService:377) (red 1/1)",
		["Scenarios.zone_switch"] = "needs TerrainReady and the plaza attributes (not built offline) (red 6/40)",
		["Scenarios.altar_motion"] = "needs Client/PortalMotion, which the server mock does not mount (src/client); its checks run offline in tools/lune/altar_motion_test (a tool below, green)",
		["Scenarios.sound_groups_live"] = "live Workspace after join and a race: no player, no WorldSfx (ImpactSounds.server not run) and no built track offline (red 3/3); its offline half is tools/lune/sound_group_check",
		["Scenarios.auto_toggle_burst_limited"] = "mock signal has no Once (RunnerService:377) (red 2/1); in TestConfig.Scenarios for Studio (L20b)",
		["Scenarios.harness_scripts_guard_studio"] = "reads Script.Source, which needs plugin security (an Edit-mode command run) (red 0/3); in no TestConfig list (L20b)",
		["Scenarios.perf_build_stall"] = "reads the live tracks Main.server builds (Studio only, PerfAuditTests header) (red 0/1); TestConfig.OnDemand (L20b)",
		["Scenarios.perf_terrain_budget"] = "waits for TerrainReady (Studio only, PerfAuditTests header) (red 0/1); TestConfig.OnDemand (L20b)",
	},
}

-- `tools` (2026-12-21): only the tool block below (lints and lune tests), no world targets; a world number skips it.
local only = if process.args[1] == "tools" then 0 else tonumber(process.args[1])
local jobs = tonumber(process.env.SUITE_JOBS) or 4
local results, running = {}, 0
local failed = 0

local function run(world, target, floor, env)
	local out = process.exec(
		"timeout",
		{ tostring(TIMEOUT), "lune", "run", "tools/lune/server_scenarios", tostring(world), target },
		env and { env = env } or nil -- added to this process's environment, which the run inherits
	)
	local text = out.stdout .. "\n" .. out.stderr
	local pass, fail =
		string.match(text, "%[LUNE%] " .. string.gsub(target, "%p", "%%%0") .. " world=%d+ pass=(%d+) fail=(%d+)")
	pass, fail = tonumber(pass), tonumber(fail)
	local why
	if out.code == 124 then
		why = "timed out after " .. TIMEOUT .. " s"
	elseif not pass then
		why = "NOT RUN: " .. (string.match(text, "NOT RUN: ([^\n]*)") or ("no report, exit " .. out.code))
	elseif pass + fail == 0 then
		why = "zero checks"
	elseif fail > 0 then
		local first = {}
		for line in string.gmatch(text, "  FAIL ([^\n]*)") do
			if #first < 3 then
				table.insert(first, string.sub(line, 1, 160))
			end
		end
		why = ("fail=%d: %s"):format(fail, table.concat(first, " | "))
	elseif pass < floor then
		why = ("pass=%d under the floor %d"):format(pass, floor)
	end
	table.insert(results, { world, target, why, pass or 0, floor })
end

for _, world in { 1, 2 } do
	if only and only ~= world then
		continue
	end
	for _, row in GREEN[world] do
		while running >= jobs do
			task.wait(0.2)
		end
		running += 1
		task.spawn(function()
			local ok, err = pcall(run, world, row[1], row[2], row[3])
			if not ok then
				table.insert(results, { world, row[1], "runner error: " .. tostring(err), 0, row[2] })
			end
			running -= 1
		end)
	end
end
while running > 0 do
	task.wait(0.2)
end
table.sort(results, function(a, b)
	return a[1] < b[1] or a[1] == b[1] and a[2] < b[2]
end)
local passTotal = 0
for _, r in results do
	passTotal += r[4]
	if r[3] then
		failed += 1
		print(("[SUITE] RED w%d %s: %s"):format(r[1], r[2], r[3]))
	end
end

-- Tools that must exit 0
local function tool(name, program, args, judge)
	local out = process.exec(program, args)
	local why
	if judge then
		why = judge(out) -- selene exits 1 on warnings alone: its own judge reads the counts
	elseif out.code ~= 0 then
		why = "exit " .. out.code
	end
	if why then
		failed += 1
		print(("[SUITE] RED %s: %s"):format(name, why))
	else
		print(("[SUITE] green %s"):format(name))
	end
end
if not only or only == 0 then
	tool("stylua --check src", "stylua", { "--check", "src" })
	tool("selene src", "selene", { "src" }, function(out)
		local errors = tonumber(string.match(out.stdout, "(%d+) errors")) or -1
		local parse = tonumber(string.match(out.stdout, "(%d+) parse errors")) or -1
		local warnings = tonumber(string.match(out.stdout, "(%d+) warnings")) or -1
		if errors ~= 0 or parse ~= 0 or warnings < 0 or warnings > SELENE_WARNINGS_MAX then
			return ("errors=%d parse=%d warnings=%d (max %d)"):format(errors, parse, warnings, SELENE_WARNINGS_MAX)
		end
		return nil
	end)
	tool("reexport_compare_test", "lune", { "run", "tools/lune/reexport_compare_test" })
	tool("reply_format_check", "lune", { "run", "tools/lune/reply_format_check" }) -- fa-econ2: U23 leftover, W2-02
	tool("check_hybrid", "lune", { "run", "tools/summon/check_hybrid.luau", process.cwd })
	-- lead 2026-11-30: the mute's implementation limit; every Sound our content makes carries a SoundGroup
	tool("sound_group_check", "lune", { "run", "tools/lune/sound_group_check" })
	tool("ui_feedback_rules_test", "lune", { "run", "tools/lune/ui_feedback_rules_test" }) -- 2026-12-23: audio bank + cue rules (AUDIO_SPEC 1, 3)
	tool("audio_moments_test", "lune", { "run", "tools/lune/audio_moments_test" }) -- 2026-12-23: run wind, steps, star up, badge (AUDIO_SPEC 4.2, 4.3)
	tool("audio_release_test", "lune", { "run", "tools/lune/audio_release_test" }) -- 2026-12-23: skip releases the duck; toggles pass Off (AUDIO_SPEC 4.1)
	tool("audio_loudness_check", "lune", { "run", "tools/lune/audio_loudness_check" }) -- 2026-12-23: bank files within their loudness targets (AUDIO_SPEC 2, 7)
	tool("analytics_check", "lune", { "run", "tools/lune/analytics_check" }) -- 2026-12-09: every Money / Gems change logged, panel names
	tool("ui_theme_check", "lune", { "run", "tools/lune/ui_theme_check" }) -- 2026-12-08 UI fix pass: fonts, outline, radii, motion switches, picker focus
	-- the real RacerComponents Sidekick / Relic pages draw only names IndexCardFit.PageNames sizes for (L37; BUGS
	-- index-sidekick-relic-card-name-width)
	tool("index_page_names_test", "lune", { "run", "tools/lune/index_page_names_test" })
	-- the Summon altar's motion and the hub's stall motions (design doc 4.43 item 9): Server/ServerTest/AltarMotionTests offline
	tool("altar_motion_test", "lune", { "run", "tools/lune/altar_motion_test" })
	-- the loading screen preloads the model a team member wears, a shared one too (docs/BUGS.md loading-shared-model)
	tool("loading_screen_test", "lune", { "run", "tools/lune/loading_screen_test" })
	-- PanelSwitch's delayed opens are dropped by a Close or a newer open (docs/BUGS.md panelswitch-delayed-open-not-cancelled)
	tool("panel_switch_test", "lune", { "run", "tools/lune/panel_switch_test" })
	-- the VIP title shows only for the pass and hides while running; its chat tag only for the pass (design doc 4.35; L20)
	tool("vip_title_test", "lune", { "run", "tools/lune/vip_title_test" })
	-- admin replies in chat are escaped, one message a line, bad payloads dropped (docs/ADMIN_COMMANDS_SPEC.md; L20)
	tool("admin_chat_test", "lune", { "run", "tools/lune/admin_chat_test" })
	-- VfxShowcase (ADMIN_COMMANDS_SPEC 7): one local runner per VfxArea item near the area, own loops, cleared on leaving (L20g)
	tool("vfx_showcase_test", "lune", { "run", "tools/lune/vfx_showcase_test" })
	-- TrackFxRun starts TrackFx only after game.Loaded; IndexAnimeController styles RacerIndex after its tabs (L20)
	tool("client_launchers_test", "lune", { "run", "tools/lune/client_launchers_test" })
	-- PERF-15: World 1's project file ships no BiomeThemes/World2 (build config; L20c, replaces TrackFxTests' literal pass)
	tool("world1_ships_check", "lune", { "run", "tools/lune/world1_ships_check" })
	-- S-12: every ServerTest *.server.luau checks IsStudio() before its first require (harness_scripts_guard_studio's rule,
	-- which needs plugin security in Studio; L20c)
	tool("harness_guard_check", "lune", { "run", "tools/lune/harness_guard_check" })
	-- PowerUpView: one ring per untaken power-up, pops on take, cleared at the run's end, idle turn and REDUCED EFFECTS (L20c)
	tool("powerup_view_test", "lune", { "run", "tools/lune/powerup_view_test" })
	-- SidekickAltarView: the rotation's Mythic, inert clone, swap, streaming out and back, turn rules (L20c)
	tool("sidekick_altar_view_test", "lune", { "run", "tools/lune/sidekick_altar_view_test" })
	-- BossLineRun: rigs behind the front from BossLine / BossTeam, slot changes with smoke, closing up, cleanup (L20d)
	tool("boss_line_run_test", "lune", { "run", "tools/lune/boss_line_run_test" })
	-- RunnerEffectMotion: tagged attachments only; orbit / orbitZ / precess / box / ring paths; reduced motion at rest (L20e)
	tool("runner_effect_motion_test", "lune", { "run", "tools/lune/runner_effect_motion_test" })
	-- BestRollView: spin about the mount, Hover bob above it, wings flap opposite about their hinge, late parts (L20e)
	tool("best_roll_view_test", "lune", { "run", "tools/lune/best_roll_view_test" })
	-- docs/STUDIO_OWED.md parses and orders; the Studio-only UiTestScenarioDone relay stays Studio and SaveIsolated only (L23)
	tool("studio_owed", "lune", { "run", "tools/lune/studio_owed" })
	-- L35: which remotes a click is judged on (PanelOpened of a panel it opened) and the Daily countdown parse
	tool("click_remotes_test", "lune", { "run", "tools/lune/click_remotes_test" })
	-- BiomeAmbience: BiomeSpin / BiomeBob about BasePivot, near only, ReducedStill rest, late parts join the pose (L20f)
	tool("biome_ambience_test", "lune", { "run", "tools/lune/biome_ambience_test" })
	-- BiomeMeshes: lane C meshes nearest first within LOAD_DISTANCE, fallbacks while the budget is full, destroyed out of range
	tool("biome_meshes_test", "lune", { "run", "tools/lune/biome_meshes_test" })
	-- UiTest/IntroFill: ui_boss intro fill reads judged only while the client draws frames; a stall is named (w1-market-boss)
	tool("intro_fill_test", "lune", { "run", "tools/lune/intro_fill_test" })
	-- UiTest/ToastKeptPlaying: ui_toast keeps-playing judgement; Exit then a replaced RollSerial proves Idle (R5-T)
	tool("toast_kept_playing_test", "lune", { "run", "tools/lune/toast_kept_playing_test" })
	-- UiTest/DailyCardLayout: ui_daily_cards' card layout on BoostDailyUi's own placeDaily, desktop and phone frames; one
	-- layout on every screen (design doc 4.46 "Daily rewards", owner 2026-12-22; L47-T)
	tool("daily_cards_layout_test", "lune", { "run", "tools/lune/daily_cards_layout_test" })
	-- Shared/SummonFit: the Summon page's boxes hold a 13 px line at every scale, 1:1 at desktop, neighbours in order
	-- (owner ruling 2026-12-24, "Summon page small text boxes at the 13 px floor"; BUGS summon-scroll-text-floor)
	tool("summon_fit_test", "lune", { "run", "tools/lune/summon_fit_test" })
	-- L42: every UiTest module compiles and keeps its main chunk under 180 locals (past 200 the require fails in Studio)
	tool("uitest_locals_check", "lune", { "run", "tools/lune/uitest_locals_check" })
	-- the hub's dressing table matches the layout draft's export (keys, counts, positions; design doc 4.43 items 7, 9)
	tool("write_hub_dressing --check", "python3", { "tools/blender/hub/write_hub_dressing.py", "--check" })
	tool("write_hub_remodel --check", "python3", { "tools/blender/hub/write_hub_remodel.py", "--check" })
	tool("write_hub_registry --check", "python3", { "tools/blender/hub/write_hub_registry.py", "--check" })
end

local excluded = 0
for _, list in EXCLUDED do
	for _ in list do
		excluded += 1
	end
end
print(("[SUITE] targets=%d red=%d passed_checks=%d excluded=%d"):format(#results, failed, passTotal, excluded))
process.exit(failed > 0 and 1 or 0)
