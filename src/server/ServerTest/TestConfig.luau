--!nonstrict
-- Flip Enabled to true (or set ReplicatedStorage attribute "ServerTestRun" = true during play) and press Play.
-- Results are printed as "[SERVERTEST] {json}" lines and a final "[SERVERTEST] END pass=N fail=N".
--
-- Scenarios listed here are the always-on checks. The car physics scenarios (static_settle, accel, brake, skidpad,
-- car_size, flip_recovery, car lap bots) are retired with the car body (docs/WORLD_REDESIGN_SPEC.md section 2).
-- Every file in ServerTest/TrackTests/ is added automatically as `track:<Name>` by the harness (those files are
-- written by test-writer, before the track exists).

return {
	Enabled = false,
	-- Scenarios whose every expectation is World 1's: in another world the harness reports them as SKIP with this
	-- reason, counted apart from pass and fail. A SKIP is missing World 2 coverage, never a pass: the open list is
	-- docs/OWNER_QUESTIONS.md "World 2 test coverage gaps".
	World1Only = {
		environment = "names World 1's ten biomes; World 2's are checked offline only (tools/lune/biome_harness.luau, WORLD=2), no Studio scenario yet",
		-- audit 2026-11-29 T-11: World 2 has no tunnel, so this checked nothing there and reported a literal pass
		tunnel_clear = "World 1's tunnel (spec 3.5); World 2's tracks have none",
		assets_ip = "requires all ten World 1 theme modules (EnvironmentTests BIOMES); World 2 ships only Speedway and Snow of them since audit PERF-15 (globIgnorePaths in world2.project.json), no World 2 Studio scenario yet",
	},
	-- audit 2026-11-29 T-11: World 2's own scenarios; in World 1 the harness reports them as SKIP, never a pass.
	World2Only = {
		world2_lighting = 'World 2\'s track lighting floors (WORLD2_SPEC "Track lighting"); World 1 has its own lighting',
	},
	-- Scenarios that need the offline lune mock (tools/lune/server_scenarios.luau seams: BindToClose callbacks, faked
	-- task.wait / os.clock, Folder players with a UserId): in Studio, in any world and also when named in ServerTestOnly,
	-- the harness reports them as SKIP with this reason. They run fully offline only; a SKIP here is never a pass.
	OfflineOnly = {
		save_close = "needs the lune mock's BindToClose seam; run offline: lune run tools/lune/server_scenarios <1|2> SaveCloseTests.save_close",
		save_records = "fakes task.wait / os.clock and Folder UserIds through the lune mock; run offline: lune run tools/lune/server_scenarios <1|2> SaveCloseTests.save_records",
	},
	-- Every TrackTests file is the brief of one World 1 track (owner limits per track).
	World1TrackTests = "briefs of World 1's ten tracks; World 2 runs its own, TrackTests/World2",
	Scenarios = {
		"runner",
		"scrap",
		"chain",
		"money",
		"race",
		"economy",
		"data",
		"hud",
		"auto_toggle",
		"spawn_area",
		"plaza_pieces", -- WORLD_REDESIGN_SPEC 4.2: the pieces' code, off before the upload and on after
		"plaza_build", -- WORLD_REDESIGN_SPEC 4.2: the guards (PlazaBuildTests.PENDING is empty since the merchants, 2026-11-25)
		"gacha",
		"catalog",
		"index",
		"npc",
		"bank",
		"multiplayer",
		"admin",
		"roll_anim", -- both worlds: the reel and the 4.40 bar are held to the place's own cast (World 2: World2CastTests)
		"upgrades",
		"weather",
		"weather_variant_models", -- offline fixtures for weather_variant_own_model_* (BUGS.md weather-variant-model-lookup)
		"rebirth",
		"daily_login",
		"checkpoints",
		"team",
		"stamina",
		"team_bonus",
		"duel",
		"shop_purchases",
		"passes",
		"odds",
		"bag",
		"bag_room", -- the UI harness bag room, offline (BUGS.md ui-bagfull-fixture-shared-roster)
		"bag_world", -- the bag counts this world's cast only (BAG_AND_AUTOSELL_SPEC, owner 2026-12-21)
		"squad", -- design doc 4.50 Squad Bonus (docs/SQUAD_BONUS_SPEC.md)
		"environment",
		"gifting",
		"gift_mailbox",
		"slot_items",
		"gems",
		"npc_weather_cap", -- full-audit CORE-02 / ECON-02: an enemy after weather is capped at MAX_CRUISE - 1
		"sidekicks",
		"sidekick_rotation",
		"world2_cast",
		"world2_welcome", -- WORLD2_SPEC "Welcome": Worlds.W2.Welcomed, once, old saves and World 1 keep it
		"badges", -- design doc 4.51, docs/BADGES_SPEC.md: once per key, id 0 never, join check, retry, cached
		"upgrade_tree_look", -- design doc 4.46 "neon dojo trim": the Upgrades tree in ink and gold, states apart
		"ascension_ui", -- design doc 4.52, ASCENSION_SPEC 9 (proposed): tab, button, texts, titles, rank glow colours
		"relay_ui", -- design doc 4.57, RELAY_SPEC 7 (proposed): relay lobby strip, picker, START, busy check, Closed toasts
		"biome_audio", -- BIOME_ENVIRONMENT_SPEC 6, AUDIO_SPEC 4.6: every zone's Audio names bank keys, World 2 included
		"music_state", -- AUDIO_SPEC 5: Client/Music slot priority and licensed-then-fallback source
		"music_stings", -- AUDIO_SPEC 5: the music sting after Rebirth, MetaAscension and DuelWin, nothing after boss or track wins
		"run_styles", -- design doc 4.56, CHARACTER_GACHA_SPEC "Series run styles": resolution, poses, accent, NPC pose only
		"ascension_perks", -- design doc 4.52 perk list (owner 2026-12-16), ASCENSION_SPEC 11
		"audio_settings", -- design doc 4.58 saved sliders (owner 2026-12-23), AUDIO_SPEC 6, SAVE_SPEC v22
		"audio_sound_groups", -- design doc 4.58, AUDIO_SPEC 2: SoundGroups Get, buses, Apply, Duck
		"ghost_race", -- design doc 4.54, docs/GHOST_RACE_SPEC.md: pace maths, show rules, NEW BEST, no ghost in duels/bosses
		"event_drops", -- design doc 4.55, WEATHER_EVENTS_SPEC "Event drops": matching weather, won track only, 1 in 400 without luck
		"relay", -- design doc 4.57, docs/RELAY_SPEC.md: free friends, cap 3, hand-off at the same distance, pay to all, own-leg credit
		"fix_pass", -- the UI fix pass (owner picks 2026-12-08: phone band maths, gift pills; lead, proposed: owned tokens)
		"duel_band", -- DUEL_SPEC 3: the duel panels in the shared band, 13 px text (owner 2026-12-21)
		"index_card_fit", -- 4.42: the Index card name at 13 px (BUGS index-card-name-width)
		"index_card_pages_fit", -- 4.42: Sidekick / Relic card names at 13 px (BUGS index-sidekick-relic-card-name-width)
		"boss_hud_fit", -- BOSS_EVENT_SPEC "Team HUD": the cells and the plate at 13 px (BUGS boss-prep-text-fits)
		"boss_guide", -- docs/BOSS_GUIDE_SPEC.md: Gojio at the boss gate, text only
		"world2_team",
		"awakening", -- design doc 4.47: World 2 stars from Copies, World 1 unchanged
		"stars", -- design doc 4.53, docs/STARS_SPEC.md: Copies stars, +5% base Stamina per star, Stamina only
		"stars_ui", -- design doc 4.53, STARS_SPEC 3: Details text and star glyphs (drawn: Studio ui_stars)
		"world2_rewards", -- WORLD2_SPEC "Rewards": World 2 pad Cash, first-clear Gems per world
		"world2_skies", -- WORLD2_SPEC "Track skies": four draft skies behind TrackSkyConfig.LIVE, id 0 changes nothing
		"track_fx", -- WORLD2_SPEC "Track effects (draft)": LIVE off, World 1 untouched, budget caps, dragon clearance
		"world2_lighting", -- WORLD2_SPEC "Track lighting": brightness floors per track (owner 2026-11-26)
		"w2_mesh_turn", -- WORLD2_SPEC "Blender first": Open Cloud import turn corrected for World 2 meshes
		"world2_summon", -- design doc 4.47 "Pity counts stay shared", SIDEKICK_SPEC "World 2 set": Summon gives this place's set
		"boss_models_placed", -- the four boss models startBoss loads are in this place's ServerStorage.BakedModels
		"harness_save", -- design doc 4.24 "Harness saves": a harness run never writes the live save
		"powerups", -- PowerUpTests: registered in Scenarios but missing here until 2026-11-24
		"character_models",
		"sidekick_follow",
		"sidekick_pity",
		"sidekick_pity_odds", -- design doc 6 "Pity odds on every surface" (owner 2026-11-30): SidekickConfig.ShownOdds
		"sidekick_tutorial",
		"relics",
		"boss_arena",
		"boss_raga_arena_b", -- BossArenaTests: Big Raga's arena B as late meshes (owner 2026-11-30)
		"boss_event",
		"boss_anim",
		"boss_paid",
		"boss_mage_event",
		"boss_mage_arena",
		"boss_mage_anim",
		"boss_king_event",
		"boss_king_arena",
		"boss_king_anim",
		"sidekick_attacks",
		"late_data",
		"runner_effects",
		"race_progress_map",
		"world_layout",
		"world_travel", -- design doc 4.47: one trip at a time, frozen until departure, restored on failure
		"world_travel_freeze", -- review of 8557dcf: Depart before the release save, freeze, lock retake, hung teleport
		"biome_mesh_color", -- docs/BUGS.md w2-dark-props: World 2 textureless meshes are white, World 1 as loaded
		"biome_runtime", -- World 2 runtime review: BiomeAssets timeout / retry / CastShadow, build yield, draft lamps
		"world2_sendback", -- docs/BUGS.md w2-sendback-stale-team: a sent-back arrival keeps the stored World 2 team
		"admin_rank", -- docs/BUGS.md admin-ranklookup-yield: no 2 s yield per check while rank lookups fail
		"world_arrival", -- design doc 4.47: a non-admin who arrives in World 2 while the gate is locked goes back
		"world_travel_review", -- review of 3258513: arrival save carry, hung trip, InitFailed, Depart, rank "unknown"
		"world_gate_rule", -- design doc 4.47: one opening rule for the gate, Go and the arrival check (GATE_OPEN stays false)
		"track_loading",
		"team_fill", -- audit fixes 2026-11-20 (commit c80e4de): kept rolls fill empty Team slots
		"auto_restart", -- audit fixes 2026-11-20 (commit c80e4de): Auto restarts 3 s after an exhausted run
		-- lifecycle and concurrency audits 2026-11-29 (Server/ServerTest/LifecycleAuditTests)
		"player_tables_released_on_leave", -- LC-03: the load guard lets a departed player go
		"runner_state_stays_forgotten", -- C-08: no RunnerService state comes back after forget
		"load_apply_error_fails_cleanly", -- LC-04: an Apply error fails the load and hands the lock back
		"late_track_error_releases_hold", -- LC-05: one late track's error builds the rest and holds no run
		"boot_isolates_failed_step", -- LC-06: a failed start-up step does not stop the later ones
		"boss_tick_isolates_member_error", -- LC-07: one member's error does not stop or strand the event
		"auto_roll_survives_roll_error", -- LC-08: auto-roll keeps rolling after an error
		"shop_state_kept_until_leave_save", -- LC-09 / C-10: codes survive a late leave save
		"failed_start_puts_avatar_back", -- LC-10: a failed start leaves the avatar visible and walking
		"pad_start_waits_for_load", -- C-03: the StartPad waits for the save to load
		"run_end_restores_slot1", -- C-04: slot 1's character on foot after a run
		"showdown_survives_previous_run", -- C-09: a stopped run's timer keeps the next run's showdown
		"gift_stale_pending", -- saved-data audit 2026-11-29 D-05: a paid gift keeps its recipient
		"save_close", -- saved-data audit 2026-11-29 D-01, D-11: OfflineOnly, a SKIP in Studio
		"save_records", -- saved-data audit 2026-11-29 D-02..D-04, D-06..D-08: OfflineOnly, a SKIP in Studio
		"remote_guards", -- audit 2026-11-29 T-01: remote handlers with a loading player and junk (calls offline only)
		"sound_groups_live", -- lead 2026-11-30: the mute's limit; every Sound in Workspace has a SoundGroup (after join, after a race)
		-- the Sakura Dojo Hub (owner 2026-11-30, WORLD_REDESIGN_SPEC 4.5 "Tests"), written red before the build
		"hub_layout",
		"hub_leaderboards",
		"hub_pedestals",
		"hub_altar_court",
		"hub_altar_eligibility",
		"hub_boss_gate_eligibility",
		"hub_items_prompt",
		"hub_quests_prompt",
		"hub_road_clearance",
		"hub_rim_natural",
		"hub_lights",
		"hub_dressing",
		"altar_motion", -- the Summon altar's motion and the hub's stall motions (4.43 item 9; offline: tools/lune/altar_motion_test)
		-- L20b (2026-12-21): registered in Scenarios.luau but in no list until now; each green offline in both worlds unless noted
		"hub_paths",
		"hub_terraces",
		"hub_altar_gates",
		"ascension", -- design doc 4.52
		"analytics", -- design doc 7 "Analytics"
		-- security audit 2026-11-29 (SecurityAuditTests, rulings 2026-11-30)
		"passes_finished_signal_needs_ownership",
		"equip_mid_run_keeps_slot_cruise",
		"boss_gear_locked_in_event",
		"gift_forged_cancel_keeps_route",
		"gift_pending_prepare_no_write",
		"bag_sell_many_refuses_dictionary",
		"duel_target_free_while_picking",
		"duel_countdown_forfeit_no_win",
		"duel_pick_cancel",
		"duel_held_target_and_target_left",
		"boss_dodge_huge_index_refused",
		"auto_toggle_burst_limited", -- red offline only: the lune mock's signal has no Once (RunnerService:377)
		-- rules audit 2026-11-29 (RulesAuditTests); rules_audit_names with the CORE-04 ruling (owner 2026-11-30)
		"rules_audit_names",
		"rules_audit_arith",
		"rules_audit_boss",
		-- Shared/BigMoney prototype (LIVE = false; docs/BIG_MONEY_DESIGN.md): data only, no world
		"bigmoney",
		"bigmoney_service",
		"bigmoney_live",
		-- performance audit 2026-11-29: the three that need no live world (PerfAuditTests header)
		"perf_route_payload",
		"perf_runner_particles",
		"perf_duel_idle_alloc",
	},
	-- Not in the full suite (each takes minutes). Run on demand during play:
	--   ReplicatedStorage:SetAttribute("ServerTestOnly", "speed_probe"); ReplicatedStorage:SetAttribute("ServerTestRun", true)
	-- ServerTestOnly (comma-separated names) runs only those scenarios; clear it (nil) for the full suite again.
	OnDemand = {
		"speed_probe", -- docs/WORLDS_SPEC.md section 1: highest green cruise speed for RaceConfig.MAX_CRUISE
		-- docs/BIOME_ENVIRONMENT_SPEC.md section 10 (dev tool, no full-harness gate; each waits for TerrainReady):
		--   ServerTestOnly = "terrain_built,zone_switch,server_lighting_unchanged,assets_ip"
		"terrain_built",
		"zone_switch",
		"server_lighting_unchanged",
		"assets_ip",
		"tunnel_clear", -- spec 3.5: tunnel roof >= 12 over the road, clear of checkpoints
		"road_surface_clear", -- docs/W2_RENDER_AUDIT.md: no part, terrain or Grass through any road; supports under it
		-- performance audit 2026-11-29, PERF-02 / PERF-03 (L20b): read the live world Main.server builds (Studio only)
		"perf_build_stall", -- every late track's BuildStall under BUILD_STALL_MAX
		"perf_terrain_budget", -- waits for TerrainReady, like terrain_built
	},
}
