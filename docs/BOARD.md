# Board

## Doing
- world2 w2-cast: 42 World 2 models and drawn portraits (docs/WORLD2_CAST.md), branch orch/world2/cast (drafts done 2026-11-23, 37 of 42 at 7/10; in game on orch/world2/cast-ingame 2026-11-24; Studio run and merge left)
- u5 / c3 compatibility check: stopped on the owner's word 2026-11-04, not fully verified. UI `[UITEST] END pass=44 fail=0`; server `[CARTEST] END pass=49 fail=1` (`data`, fix 0fa4d06 not run), final server run skipped; audit FAIL, 5 of 6 addressed, not re-audited

- boss-event b5: event server
- boss-king k9: rules audit round 2, then PR into main with a fresh reviewer (doing 2026-11-11)

## Next
- world2 Studio queue (blocked: Studio MCP not connected 2026-11-24): `roll_anim`, `world2_summon`, `boss_models_placed` in the World 2 window; boss leftovers; full server suite in World 1 (handoff.md top)
- boss-anim-rework follow-up: Enuma beam follows Ea's full turn (retire `BEAM_YAW_SLACK` with the older hips check), beam lands on the deck, near-camera Zoltraak circles, barrage room brightness (see handoff.md)
- boss-king: owner's look at `/boss king` in Studio and rulings on `docs/OWNER_QUESTIONS.md` (2026-11-11 boss-king open items)
- boss-mage-2: owner plays `/elfboss` and rules on `docs/OWNER_QUESTIONS.md` (2026-11-11 boss-mage-2), pose data join size first
- hud-team t4: Team icon N3 uploaded and wired (2026-11-12); `ui_team`, `ui_hud` to run inside m12
- boss-mage-2: owner plays `/elfboss` (slow rhythm, golem 1,000 HP per player) and looks at the Team panel against draft A
- boss-mage m12: owner plays `/boss mage` and rules on `docs/OWNER_QUESTIONS.md` (2026-11-11), then full harness and PR into main
- boss-event: Sidekick portraits await owner's upload word; b6 onward: `docs/ORCHESTRATOR_GOALS.md`
- Design doc 4.25 track loading: Tracks 1-5 first, the rest by proximity

## Done
- 2026-12-23 audio rehaul (PR #53, 59670229): AudioBank (207 keys, 162 in-house uploads Approved), saved Master/Music/SFX/Ambience sliders (SAVE v22), Hybrid music and stings, ambience both worlds, boss/weather/portal audio; offline red 0 both worlds; Studio server 177/0 both worlds, UI 139/6 (W1 six pass alone after fixes; W2 same as baseline); two rules audits fixed. Owed: owner hears the 15 licensed picks, in-game listening pass
- 2026-12-23 handoff docs (PR #52) and leftovers follow-ups (PR #51, f0d3a8d1) merged into main
- 2026-12-23 leftovers goal merged into main (PR #50, 566e24bd)
- 2026-12-22 rec7 relay runs merged into main (PR #48, d50e60d5)
- 2026-12-21 Sidekick Details per-rotation rates: already on main (93b2b790, tests fe3cf67b, pity odds 224221e2); covered by ui_sidekicks sidekick_odds_dialog_per_sidekick and Scenarios.sidekick_rotation; board item was stale (agent 1)
- 2026-11-24 world2 w2-roll-anim (e9d7cfad, feature/alex/world2-place): `roll_anim` follows each world's cast, World 2 skip removed; offline lune World 1 77/77, World 2 77/77; rules audit PASS; Studio run owed in both places
- 2026-11-23 ui-scroll: every GUI in the Scroll Dojo look with the centre-out handscroll, merged into main (PR #27)
- 2026-11-17 PR #21 into main: car-vocab rename, power-up boosts, Sakura Dojo pages; runner 88/88 and 12 more scenarios fail=0; audits PASS; fresh review APPROVE
- 2026-11-17 power-up boosts (62b797d, feature/alex/powerup-boost): Speed x1.2 for 1 s, Stamina holds the drain 2 s, 1 per 500 studs; `powerups` 25/25 fail=0; rules audit PASS
- boss-vfx-360: Zoltraak lasers, Gates dome (radius 85), Enuma 360 energy beam; PR #18 (done 2026-11-13)
- 2026-11-13 boss-anim-rework and summon-ui: jointed rigs, re-keyed moves, Blender-matched Elf Mage and Golden King effects, king arena and camera, galaxy summon tests and tutorial; owner pre-approved; PR #16 from feature/alex/boss-look-match
- 2026-11-12 hud-team t4 Team icon N3 (0188684) and t5 Team panel draft A (850af85) on feature/alex/boss-mage: team 28/28, ui_team 52/52, ui_panels 1044/1044, ui_backpack_characters 35/37 (pre-existing tab reds); rules audit PASS; page https://claude.ai/artifact/9k3a5yLP9djbZN4WCivdar
- 2026-11-12 PR #8 feature/alex/anime-world merged into main (4f9e2dc): hud-tech, Dojos removed + showpiece C, track power-ups; fresh review APPROVE; full harness waived by the owner
- 2026-11-11 boss-mage m12 the owner's way: anime-world merged into boss-mage (481a82d), merge audit PASS, full harness waived; boss-mage merged into boss-king for play (556434f)
- 2026-11-12 boss-mage-2 follow-ups and hud-team (1b6c59a): golem HP per player, slower rhythm, golem every 6 s, per-boss late data with removal after the event (lazy-data merged), Bosses and Team buttons in a second column, Team panel A, world dim on every panel: `late_data` 90, `boss_mage_event` 291, `boss_mage_anim` 288, `ui_boss` 485, `ui_team` 42, `ui_panels` 1162 and the other targeted boss and HUD scenarios fail=0; rules audit PASS round 2
- 2026-11-11 boss-king Studio verify: boss_king_arena 56, boss_king_anim 133, boss_king_event 101, relics 702, sidekicks 352, sidekick_attacks 619, boss_mage_event 281, boss_mage_anim 286, boss_event 1862, boss_arena 155; UI ui_boss_king 14, _dodge 13, _vfx 35, _rewards 12, ui_boss_fortified 14, ui_boss_cards 63, ui_boss_dodge 13, ui_boss_mage 16, _dodge 10, _rewards 12, ui_boss 468, ui_relics 30, all fail=0; live /boss king seen; audit round 1 FAIL fixed (64ec107)
- 2026-11-11 boss-king k4-k8: key frames (pre-approved), art uploaded, server, tests, client, bake; merged up to f947eb7 on `feature/alex/boss-king`; stylua / selene / rojo build green; harness not yet run
- 2026-11-11 boss-king k1 `/new-boss` skill (ebf9016), k2 models boss_king 2,862 tris, side_king 2,534, side_mage 3,148 (4f98427), k3 vault draft script (88b6867); docs and Blender only, no upload, no Studio
- 2026-11-11 boss-king k0: The Golden King rules, evidence, goal, Sidekick self-drop rule for every boss (72fafa4 on `feature/alex/boss-king`); rules audit PASS, docs only
- 2026-11-12 boss-mage-2 g0-g6: Elf Mage spam strikes over 2 s, Stone Golem miniboss, 3-circle rhythm, Bosses cards draft B, her Relics and chest, drop list hidden (3c843fa): `boss_mage_event` 281, `boss_mage_anim` 286, `relics` 674, `ui_boss_mage_vfx` 55, `ui_boss_cards` 45, `ui_boss_golem` 16, `ui_boss` 468, `ui_boss_phase2` 91 and the other targeted boss scenarios fail=0; rules audit PASS
- 2026-11-11 boss-mage m0-m11: The Elf Mage second boss built and pushed on `feature/alex/boss-mage`; targeted boss scenarios green in Studio
- 2026-11-11 powerups p1 Track power-ups (752cf76): Speed x1.5 for 3 s and Stamina +5 s rings on the path, H2 badge, overfill seconds; `powerups` 22, `stamina` 33, `race` 52, `track_loading` 82 fail=0; rules audit PASS round 2; shots https://claude.ai/artifact/JEqy1rJqA7gCLrfZ4gdy1d
- 2026-11-11 dojo-removal r4 Spawn showpiece C in game (2c70abd): terrace, ring of radius 84, pedestal on the middle step; `world_layout`, `spawn_area`, `environment` pass=3 fail=0, `ui_billboards` pass; rules audit PASS round 2; Studio shots https://claude.ai/artifact/3Cw9qTVqJwKKpB71S84xDS
- 2026-11-10 hud-tech h1 gold frame tiles, L2 left block, Tile and Boss icons (c722398, 0a2ef57): ui_buttons 14/0, ui_hud 16/0, ui_layout 838/95 (pre-h1 reds), audit PASS; exhaustion eye 160 up, 13 deg (74eb084, boss_event not run)
- 2026-11-10 boss audit: flat boss image removed, running camera 75 / 26 / 6, boss mesh preload, BossScale 0.75; owner approved from Studio screenshots; no harness run (owner: targeted tests only); exhaustion-view arch post (OWNER_QUESTIONS item 4) open
- 2026-11-06 boss-polish Phase 2 scream 6 s and zoomed, dim and blood red tone, red title, ring radius 550, lower dais, bigger auras and trails, zoomed exhaustion view, 40-stud event camera: `[CARTEST]` 55 of 55, `[UITEST]` pass=50 fail=6 (reds in handoff, re-run stopped on the owner's word), audit PASS round 3
- 2026-11-06 boss-phase2 Phase 2, line run, chests, rewards popup, Relic art, phone load fixes: `[CARTEST] END pass=64 fail=1` (fixed, `scrap` pass after), `[UITEST] END pass=54 fail=2` (exempted, those pass alone); rules audit 3 rounds, findings fixed, not re-audited after the last
- 2026-11-05 boss-event b4 arena blockout: boss_arena 154, race 52, npc 117 checks pass; owner approved size; rules audit deferred to b11
- 2026-11-05 boss-event b3 Sidekicks (a661c4f): `[CARTEST]` pass=7 fail=0, sidekicks 212 checks; ui_layout 962 checks, ui_backpack_characters 24, ui_buttons 9, all pass; rules audit deferred to b11
- 2026-11-05 boss-event b2 Gems: `[CARTEST]` pass=6 fail=0; b1 models owner-approved (5ec6ae0), not uploaded
- 2026-11-04 sensei-cards s1 Tracks panel as road-screenshot cards: `ui_checkpoints` 369 fail=0; `checkpoint_selected_no_remote`, `checkpoint_locked_no_remote`, `checkpoint_select_track` 390 each fail=0; `checkpoint_close`, `checkpoint_switch_to_index` 19 each fail=0; `checkpoint_escape` MANUAL; rules audit PASS round 2
- 2026-11-04 market copies Up to 3 copies of each aura and trail (6184cc9): slot_items 21, vehicle_effects 130 fail=0; ui_market 100 checks fail=0 at 0, 1, 3 copies; real BUY and slot clicks on desktop; rules audit not run
- 2026-11-04 roll-anim r4 Drawn portraits and head art: 44 + 44 uploaded; `roll_anim`, `hud`, `gacha`, `scrap`, `catalog` pass=5 fail=0; `ui_layout` 962 checks fail=0; `ui_roll_anim`, `ui_roll_emphasized`, `ui_index`, `ui_backpack_characters`, `ui_starter_pick`, `ui_showdown`, `ui_defeated` fail=0; rules audit PASS
- 2026-11-04 declutter d3 In-house Market stall, 2 gate Legends (d553ec1): spawn_area, world_layout, dojo, workshop pass=4 fail=0, rules audit PASS
- 2026-11-04 villains v1 + v2 (ad8f9cb): 9 redesigned models, 8 rollable: catalog 21, gacha 318 fail=0, audit PASS
- 2026-11-04 roll-anim r1-r3 Roll animation (147f02d): `roll_anim`, `hud`, `gacha`, `scrap` pass=4 fail=0; `ui_roll_anim`, `ui_roll_emphasized`, `ui_toast`, `ui_hitboxes`, `ui_buttons`, `ui_hud`, `ui_reduced_motion` fail=0; `ui_layout` 962 checks fail=2 (Index EnemiesTab, BUGS); rules audit PASS
- 2026-11-04 c6, c7, s1, s2 (c91c1d4): enemy banners, Defeated Enemies page, Bleech series: ui_showdown 10, ui_defeated 5, catalog 20, gacha 278 all fail=0, audit PASS
- 2026-11-04 declutter d1, d2 Clear spawn plaza (68e565a): spawn_area, world_layout, dojo, workshop pass=4 fail=0, rules audit PASS
- 2026-11-04 c5 Screen-edge pointer for the track enemy (8691b0e): `ui_billboards` 21 checks fail=0, rules audit PASS
Older entries: `current_progress.md`.
- 2026-11-04 c5 Track enemies: biome-matched cast, always-visible indicator, 9 new models (8dea3f3): `npc` 117 checks fail=0, `ui_billboards` 12 checks fail=0, rules audit PASS
- 2026-11-03 first-impression fi5: plaza petals and audio, trunks, Index icon: pass=8 fail=0, rules audit findings fixed
- 2026-11-03 first-impression fi3, fi4, load optimization: fresh server 40-44 s (was 65-77), pass=4 fail=0, rules audit PASS round 4; gate burst, real fresh save, phone, Reduced Motion not seen
- 2026-11-03 first-impression fi1 + fi2 (5759bae): plaza and Dojo meshes, loading screen, Market and Race Start landmarks: world_layout, spawn_area, dojo, workshop pass=4 fail=0; rules audit PASS round 2
- 2026-11-03 trim t1: stale docs and unused assets removed
