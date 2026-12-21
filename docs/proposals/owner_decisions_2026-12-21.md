# Owner decisions, 2026-12-21 (one page)

Every question added to docs/OWNER_QUESTIONS.md on 2026-12-21 that is still unanswered, at leftovers 8b4a25a3. Each
row comes from its entry there (section named in brackets). Already answered today and not repeated: the team row on
phones, duel panels, the 11 block-built models, bag cap per world, event-only models, portrait re-render, phone Index
columns, and the L20c / L20d behaviours.

## Needs your key or your hands

| # | Question | Lead's recommendation | If yes | Blocked until answered |
| --- | --- | --- | --- | --- |
| 1 | Set ROBLOX_OPEN_CLOUD_KEY and ROBLOX_CREATOR_ID on the devbox so the prepared uploads can go up? [Nine more Sidekicks ..., upload status] | None stated (an action, not an approval): the portrait and 12-model uploads are approved; batch 11 is row 2, the nine Sidekicks row 9 | The 76 re-rendered portraits, the 12 rebuilt models (with the golem's held-back poses) and World 2 batch 11 are uploaded from their manifests | Every upload: the game keeps the old portraits, models and dark World 2 meshes |
| 2 | Upload World 2 re-export batch 11 (12 meshes still on linear colours; 10 are placed and draw dark)? [World 2 dark props: re-export batch 11] | Go | Bake, upload with your key, Studio compare, apply (docs/W2_REEXPORT_PLAN.md batch 11) | The 10 dark buildings in AntIsland, DevilTokyo, ElvenPlains, HauntedTunnel, KaijuBase and RuinedCityZ |

## Rule wording only (recommend: write as coded)

The code already does these (rows 3-5 are held by new offline tests); only the spec text is missing or stale.

| # | Question | Lead's recommendation | If yes | Blocked until answered |
| --- | --- | --- | --- | --- |
| 3 | Runner effects' motion paths (orbit, orbitZ, precess, box, ring; tagged Attachments only; no FxBase or Parent: left alone) and the Best Roll statue's turn, bob and wing flap details [More unwritten client behaviours, L20e] | Write into PANEL_ART_GIFTING_SPEC 2 and LEADERBOARD_SPEC 3a as they are; rates stay proposed | Two spec edits; runner_effect_motion_test and best_roll_view_test keep their checks | The specs stay silent on what the tests hold |
| 4 | Ambient prop motion details (tagged non-Models ignored, untagging stops it, BasePivot first, vertical bob, roll about Z, ReducedStill resumes, exact rest) [BiomeAmbience behaviours, L20f] | Write into BIOME_DRESSING_SPEC "Ambient motion" as they are | One spec edit; biome_ambience_test keeps its checks | As above |
| 5 | The admin VFX showcase: does "within SHOW_RADIUS" include the edge, and write its other behaviours (hip height, facing and moving along the loop, run cycle at SPEED, names, no character = nothing built, rebuilt on return)? [VFX showcase, L20g] | Edge inclusive, as coded; write the rest into ADMIN_COMMANDS_SPEC 7 as they are | One spec edit; vfx_showcase_test can check the edge | The edge check stays open in the test |
| 6 | Mesh preloading: BIOME_ENVIRONMENT_SPEC 8 says Mesh, Texture and Skybox; the code and BIOME_DRESSING_SPEC preload Texture and Skybox only [Biome specs disagree on mesh preloading] | Amend BIOME_ENVIRONMENT_SPEC 8 to match the code | One spec line; no code change | The two specs keep disagreeing |
| 7 | Stale spec wording: LEADERBOARD_SPEC 40, 41, 67; RENDERING_SPEC 108, 146, 157/191; RACE_PROGRESS_MAP_SPEC 104; SPAWN_AND_ROLLS_SPEC 22; WEATHER_EVENTS_SPEC 217 [Specs that no longer match the code, L26] | Amend the specs to the code, which was reviewed when it changed | Spec edits only | The specs describe code that is gone or changed |
| 8 | The Best Roll pedestal and the Sensei: LEADERBOARD_SPEC 88/102 and CHECKPOINT_SPEC 56-57 still give the old ring coordinates, (83.9, 3.1) and (-80.0, 57.9); the code places them beside the Race Start gate at (-42.0, 84.1) and (-85.7, 40.0), as design doc 4.43 "Sakura Dojo Hub" item 1 moved them (WORLD_REDESIGN_SPEC 4.5, coordinates **proposed**) [Specs that no longer match the code, L26] | None in the entry ("your call which is right"); suggested here: amend both specs to WRS 4.5, since the code follows design doc 4.43 and a "no" would break it | Two spec edits; nothing moves in game | The specs cite coordinates the design doc replaced |

## Real choices

| # | Question | Lead's recommendation | If yes | Blocked until answered |
| --- | --- | --- | --- | --- |
| 9 | Rebuild the nine World 2 Sidekicks with the same chord fault (side_acrobat, side_box, side_cat, side_dark, side_dragon, side_general, side_hound, side_lucky, side_shaman) and re-upload them with the others? [Nine more Sidekicks with the block chord fault] | Yes: rebuild with the fixed builder, review sheet, re-upload (L28 already fixed solid_blocks) | 54 of their parts change shading (same faces and points), and plates laid on the old surface can sink: side_lucky's red collar band and knot shrink to a thin line and its head patch gets smaller, so those need lifting first. Sheet: assets/review/block_normals_2026-12-21/solid_blocks_before_after.png. The upload needs #1 | They keep the chord faces |
| 10 | Characters with no world (the three starter picks, the starter, Kami, unknown ids) count toward the bag in both worlds; `punch_hero` only in World 1 [Bag cap: characters with no world, L25] | None stated; built that way and marked proposed in BAG_AND_AUTOSELL_SPEC "Space" | Yes = keep as built and drop "proposed"; no = say which should count nowhere | The rule stays proposed |

Row 1 is an action for you (set the key), row 8's suggestion is the sheet's, not the lead's, and row 10 has no recommendation: 'all recommended' covers rows 2-9.

Reply with the numbers you approve, or 'all recommended'.
