# Leftovers: bug fixes, missing tests and owner rulings (feature/alex/leftovers -> main)

Measured at leftovers tip 0252289f (2026-12-21): merges, rulings and totals after that tip are not in this draft.

Draft PR body (L27, final pass L34, 2026-12-21). The deliverables are the task merges on `feature/alex/leftovers` since `main`
(`git log origin/main..origin/feature/alex/leftovers --merges`, oldest first; the one sync merge, cfb5b96d, which
brought leftovers into orch/leftovers/portrait-outline, carries no deliverable), then the owner rulings of 2026-12-21
and what is not in this PR.

## Deliverables

Bugs and fixes (docs/BUGS.md has each entry, its test and its Studio state):

- L2 (11fff007): four UI harness bugs already fixed, marked in BUGS.
- L1 (4f6721ef): regression tests for four client bugs fixed in 9fa7618b (`ui_leftover_client_bugs`).
- L3 (bfdbed53): late model retry (proposed 30 / 60 / 120 s) and shared-model preload.
- L4 (e228a0a7): Index Enemies tab overlap on phones re-checked, not reproducible; BUGS updated.
- L1b (28af5739): `ui_index` checks Team slots 2-3 keep EQUIP and the green border.
- L6 (ce7bf96b): drive flake already fixed (d90bbdc); BUGS notes the runner_effects rename.
- L5 (1514dbcb): Market phone-band and compact-roll tests follow HUD_LAYOUT_SPEC 5 and 6.
- L2b (a2dde44b): DismissDaily marks today shown; `ui_team` always tears down.
- L11 (6bee7fbe): PanelSwitch drops a delayed or pending open on Close or a newer open (`panel_switch_test` 17/0,
  11 red before).
- L10 (79ad3dc3): duel panels fit the DUEL_SPEC 3 area, Body 13 px or more on desktop (superseded by L24).
- L7 (038a3e2d): the rig's PrimaryPart is re-sent after a tag-in Restyle (`ui_tagin_primarypart` red, then 5/5 in
  World 1).
- L9 (a597f6d4): phones hide the team row while a panel is open (owner, design doc 4.27).
- L8 (879035a1): the last internal car names renamed; saved keys and store names kept (design doc 7,
  LEADERBOARD_SPEC).
- L12 (2c4e7006, 249dc5b3, f59fb0b6): about 130 HUD_LAYOUT_SPEC citations re-pointed (docs); block faces outward by
  construction with an InwardFaces check (11 of 29 models red before; no asset rebuilt).
- L16 (743d628e): block normals before/after review sheet.
- L15 (d1f4085d): the weather variant model check uses `RunnerFactory.HasModel` (`weather_variant_models` 4/0, red
  before).
- L13 (fbc24635): shared chrome text floor 13 px, tabs 14 (design doc 4.42); 4.27 rail-tab exception.
- L17 (34956b90): `boss_king_arena` ids present since the 2026-11-30 uploads; pinned offline (106/0).
- L14 (a961d33e): portrait outline inks only background the figure encloses (`test_outline.py` red, then 3/3);
  review sheet, no asset replaced.
- L19 (0d64aee9): the bag-room fixture frees whole entries and restores them (`bag_room` 12/0, red before).
- L13b (0edfb61c): Index, side and Team tab and text floors; Index card 200 / 175 with 4.42 spacing and 14 px odds.
- L21 (bc756485): `tools/blender/run_checks.sh` runs the outline and block-normals checks (SKIP without Blender).
- L22 (9211e65e): Team page text floor 13 px drawn (tabs 14) at any height.
- L20, L20b (198dbae9): `registration_check` 52 -> 13: 26 server scenarios wired, 6 UI scenarios reachable.
- L20c (085ad825): PERF-15 build check, world-aware catalog manifest, harness guard check, PowerUpView and
  SidekickAltarView tests, the altar model no longer rebuilt while streamed out.
- L20d (761d4259): `boss_line_run_test` (20 checks, 6 mutations red).
- L20e (62dd970a): `runner_effect_motion_test` (22) and `best_roll_view_test` (14), mutations red.
- L24 (8887fe29): duel panels in the shared panel band (owner 2026-12-21); DuelArea retired.
- L23 (e678f7df): docs/STUDIO_OWED.md and a one-pass Studio runner (`run_owed`, `read_owed`) with a Studio-only
  UI done relay.
- L25 (56e5ac16): the bag cap counts only this world's cast (owner 2026-12-21): `GachaService.InBag` gates `BagUsed`;
  cap 80 unchanged (`bag_world` 25/0, red on the old count).
- W2 dark props (665e5413): BUGS w2-dark-props triaged (fixed in code, 12 meshes still owed); `run_checks.sh` runs
  the `w2_vertex_colours` check. No asset exported or uploaded.
- Golem loft (9df5b020): boss_golem lofts with the fixed block loft; the convex check also catches chord faces (red on
  the old loft, 29 of 29 models green).
- Portrait re-render (7543c280): 76 ids re-rendered with the L14 fix (73 portraits, 33 heads), the rest byte-identical;
  review sheets and an upload manifest in assets/review/portrait_outline_2026-12-21. Not uploaded.
- BUGS triage (0f6c881b): ten unmarked BUGS lines triaged with evidence (8 FIXED, 2 open); the W2 grass harness
  regression noted.
- L20f (220a4eb7): spec Tests sections list today's offline tests; `biome_ambience_test` 58 checks (9 mutations red).
- BiomeMeshes test (14cf9d29): `biome_meshes_test` 34 checks (6 mutations red).
- Block rebuild (a558fc19): the 11 block-built models and boss_golem rebuilt with the fixed loft (same face counts),
  renders and portraits; review sheet and upload manifest. Not uploaded; the golem's re-baked BossMagePoses was held
  back to ship with its upload.
- L26 (821b8b32): 1,077 stale code-line citations re-pointed in 28 specs (digits only); Cited-by lists fixed.
- L28 (4b3fed4b): `solid_blocks` keeps the fixed loft's winding and asks for the convex check (old loft red 9/9,
  current green; same tris and points); review sheet.
- L20g (1cad388a): `vfx_showcase_test` 27 checks (10 mutations red).
- Citations (8b4a25a3): 24 stale doc-line citations in src/ and tools/ comments re-pointed (comments only).
- Dead Daily-Bag checks (28b9b03b): re-pointed at the Backpack (`potions_misc_tab`, `potions_use` clicks, `boost_owned`
  fixture); not yet run in Studio.
- L27 (c8268e88): README Tests (`tools` mode, Studio-owed workflow) and this PR body's first draft.
- L29 (61a5b70f): one-page owner decision sheet, docs/proposals/owner_decisions_2026-12-21.md.
- L26b (73b54b98): `EXCLUDED` reason line numbers re-pointed; biome_harness 3-layer limit marked approved.
- Test isolation (f8f954b6): `real_players_load_state_kept` guard (Studio harness and lune mirror), REAL_PLAYER start
  line, `REAL_PLAYER=1` offline stand-in.
- L30 (21b048d9) and its follow-up (809157d9): LEADERBOARD_SPEC Best Roll at WRS 4.5 (-42.0, 84.1), WRS 220 marked
  replaced; the Sensei position is an owner question (the docs disagree).
- L32 (05a628d2): boss Team HUD text fits at the 13 px floor on desktop (`BossHudFit`, proposed sizes in
  BOSS_EVENT_SPEC); `boss_hud_fit` 24, `ui_theme_check` 13. Phones are an owner question.
- Grass regression (d9197ece, 511a17dc): hub mound columns under paving are Ground (GRASS HUB check red first, 2,221
  columns green); the lawn checks are held for the owner (BUGS w2-grass-through-road).
- L31, L31b (fd3ba6c4): the Studio-owed runner prepares each click's NeedSetup (snapshot, setups, click, restore) and
  refuses a click needing a setup the restore can not undo; the harness prints a short `[UITEST] RESULT` line; the
  reader reports a relay pass with no readable result line as UNVERIFIED.
- Race map tests (1cc86402): `ui_race_progress_map`'s stale checks follow RACE_PROGRESS_MAP_SPEC 3 (nested fade, status
  pill, split at progress); hill fixture on World 2.
- Daily and gift tests (a4ff1ae2): `ui_daily_cards` and `ui_gift_cards` follow the 2026-12-08 no-gifting ruling, the
  ECON-01 oracle and a scroll settle wait.
- R2 (0252289f): World 1 `ui_toast` short-window checks fixed on leftovers by 11a60857 (Studio 96/0); TopRight y=-51
  is the GUI inset, by rule.

Direct commits on the branch (no merge):

- README.md (c59ef61c, 42aae6b0; L27 adds the Studio-owed workflow and the `tools` run).
- `offline_suite` `tools` mode (a847f7c6): `lune run tools/lune/offline_suite tools` runs only the lints and standalone
  checks; a world number skips them.
- Rules: design doc 4.27 team row on phones and HUD_LAYOUT_SPEC (227b072b); the owner answers of 2026-12-21 written into
  the design doc, BOSS_EVENT_SPEC, CHARACTER_GACHA_SPEC, POWERUP_SPEC and SIDEKICK_SPEC (1862c40c).
- Owner questions, answers and notes in docs/OWNER_QUESTIONS.md (last: ee91c29e).

## Owner rulings implemented (2026-12-21)

From docs/OWNER_QUESTIONS.md and the design doc change log (2026-12-21, "use recommendations for owner questions"):

- Phones hide the team row while a panel is open (design doc 4.27): L9.
- The bag cap counts only the characters of this world's cast: L25 (the reading for characters with no world is an
  open owner note, b7032a5a).
- Duel panels move into the shared 4.42 band, DUEL_SPEC 3 rewritten: L24.
- Phone Index keeps 3 columns; design doc 4.46 amended (was 5): written, code unchanged (it already used 3).
- Each event-only character wears its own model (CHARACTER_GACHA_SPEC): written; L15's check holds it.
- Far power-up rings and the altar model hold still; the boss line's refill puffs and gradual close-up; team smoke is a
  team effect, so fewer puffs under REDUCED EFFECTS stands (POWERUP_SPEC, SIDEKICK_SPEC, BOSS_EVENT_SPEC): written;
  L20c and L20d tests hold them. The behaviours L20e, L20f and L20g's tests pin are recorded as owner notes
  (c188db6e, d4a9e5ce, 0708eebc).

## Owner questions added 2026-12-21

Every section of docs/OWNER_QUESTIONS.md dated 2026-12-21; the open ones are also on one page in
docs/proposals/owner_decisions_2026-12-21.md.

| Question | Status | Lead's recommendation (or the ruling) |
| --- | --- | --- |
| [Phone band over the team row](../OWNER_QUESTIONS.md#phone-band-over-the-team-row-2026-12-21-agent-4-leftovers-l5-docsbugsmd-ui-short-window-contracts) | answered | option a, hide the team row while a panel is open (owner's own pick); L9 |
| [Duel panels: DUEL_SPEC 3 vs design doc 4.42](../OWNER_QUESTIONS.md#duel-panels-duel_spec-3-vs-design-doc-442-2026-12-21-agent-2-leftovers-l10) | answered | duel panels in the shared 4.42 band; L24 |
| [Block-built models after the normals fix](../OWNER_QUESTIONS.md#block-built-models-after-the-normals-fix-2026-12-21-agent-3-leftovers-l12-bugs-sidekick-block-normals) | answered | re-render, review sheet, re-upload; fix boss_golem's loft; a558fc19, 9df5b020 (upload waits on the key) |
| [Bag cap with the shared roster](../OWNER_QUESTIONS.md#bag-cap-with-the-shared-roster-2026-12-21-agent-4-sweep-l18-bugs-ui-bagfull-fixture-shared-roster) | answered | count only this world's cast; L25 |
| [Event-only character models](../OWNER_QUESTIONS.md#event-only-character-models-2026-12-21-agent-4-l15-audit) | answered | each wears its own model; written |
| [Portrait outlines after the blob fix](../OWNER_QUESTIONS.md#portrait-outlines-after-the-blob-fix-2026-12-21-agent-1-leftovers-l14-bugs-portrait-outline-blobs) | answered | re-render and re-upload; 7543c280 (upload waits on the key) |
| [Phone Index columns: 4.46 "5 columns" vs the 13/14 px floors](../OWNER_QUESTIONS.md#phone-index-columns-446-5-columns-vs-the-1314-px-floors-2026-12-21-agent-2-leftovers-l22) | answered | keep 3 phone columns, 4.46 amended |
| [Unwritten client behaviours pinned by new tests](../OWNER_QUESTIONS.md#unwritten-client-behaviours-pinned-by-new-tests-2026-12-21-agent-3-leftovers-l20cl20d-audits) | answered | written into the specs as they are (L20c, L20d) |
| [More unwritten client behaviours pinned by tests](../OWNER_QUESTIONS.md#more-unwritten-client-behaviours-pinned-by-tests-2026-12-21-agent-3-leftovers-l20e-audit) | open | write into PANEL_ART_GIFTING_SPEC 2 and LEADERBOARD_SPEC 3a as they are (rates proposed) |
| [Bag cap: characters with no world](../OWNER_QUESTIONS.md#bag-cap-characters-with-no-world-2026-12-21-agent-4-leftovers-l25) | open | none stated; built as proposed in BAG_AND_AUTOSELL_SPEC "Space" |
| [BiomeAmbience behaviours pinned by its new test](../OWNER_QUESTIONS.md#biomeambience-behaviours-pinned-by-its-new-test-2026-12-21-agent-3-leftovers-l20f-audit) | open | write into BIOME_DRESSING_SPEC "Ambient motion" as they are |
| [World 2 dark props: re-export batch 11](../OWNER_QUESTIONS.md#world-2-dark-props-re-export-batch-11-2026-12-21-dark-props-bake-bugs-w2-dark-props) | open | go: upload batch 11 (needs the Open Cloud key) |
| [Biome specs disagree on mesh preloading](../OWNER_QUESTIONS.md#biome-specs-disagree-on-mesh-preloading-2026-12-21-biome-meshes-test-audit) | open | amend BIOME_ENVIRONMENT_SPEC 8 to the code |
| [Nine more Sidekicks with the block chord fault](../OWNER_QUESTIONS.md#nine-more-sidekicks-with-the-block-chord-fault-2026-12-21-block-rebuild-bugs-w2-sidekick-block-chords) | open | rebuild with the fixed solid_blocks (L28), review sheet, re-upload; uploads need ROBLOX_OPEN_CLOUD_KEY and ROBLOX_CREATOR_ID |
| [Specs that no longer match the code](../OWNER_QUESTIONS.md#specs-that-no-longer-match-the-code-2026-12-21-agent-2-leftovers-l26) | open | stale wording: amend the specs to the code. Best Roll fixed by L30; Sensei position open, no recommendation (the design doc disagrees with itself) |
| [VFX showcase](../OWNER_QUESTIONS.md#vfx-showcase-admin-tp-vfxarea-behaviours-pinned-by-its-new-test-2026-12-21-agent-3-l20g-audit) | open | SHOW_RADIUS edge inclusive, as coded; write the rest into ADMIN_COMMANDS_SPEC 7 |
| [Boss Team HUD on phones](../OWNER_QUESTIONS.md#boss-team-hud-on-phones-2026-12-21-agent-2-l32-docsbugsmd-boss-prep-text-fits) | open | none; which part gives way on phones (note, grid, portraits or note placement) |
| [Hub lawn vs "no grass on a slab"](../OWNER_QUESTIONS.md#hub-lawn-vs-no-grass-on-a-slab-2026-12-21-grass-regression-bugs-w2-grass-through-road) | open | none; (a) keep the lawn as built or (b) Ground under the lawn's floor parts, and the 4-stud strip bound |
| [Race progress map: drawn line and view span](../OWNER_QUESTIONS.md#race-progress-map-drawn-line-and-view-span-2026-12-21-new-ui-race-map-race_progress_map_spec-3-open-item-2) | open | keep the road centre and say so in spec 3; amend spec 3's view span to the code |
| [Daily rewards: footer wording and phone layout](../OWNER_QUESTIONS.md#daily-rewards-footer-wording-and-phone-layout-2026-12-21-new-ui-daily-gift-design-doc-446-hud-spec-10) | open | footer wording into the spec as proposed; keep the desktop layout on phones and retire the phone checks; retire click gift_account_bound_disabled |

## Offline totals

`/home/dev/AnimeRun/orch/bin/suite <1|2|tools>` (`lune run tools/lune/offline_suite <1|2|tools>`) at 0252289f:

- World 1: 110 targets, red 0, 8,988 passed checks
- World 2: 112 targets, red 0, 9,299 passed checks
- tools (StyLua, Selene and the lune and python checks): 28 checks, red 0

90 scenarios are excluded with a reason in `EXCLUDED` (World 1 46, World 2 44).

## Studio

Every Studio run owed, per world, with what it proves and where it came from, is in docs/STUDIO_OWED.md (a by-hand list
at its end). `lune run tools/lune/studio_owed <w>` builds the one-pass runner (README "Tests"); World 1's `relay` row
belongs to feature/alex/rec7.

Pass 1 (leftovers 21b048d9, before L31, L32 and the race-map and daily/gift test fixes; output in
orch/bin/owed_w1_2026-12-21.txt and owed_w2_2026-12-21.txt):

- World 1: 33 rows, 24 PASS, 9 FAIL. No result line read back: ui_market, ui_fix_text_floor, ui_layout. Checks failing:
  ui_boss_guide 2, ui_daily_cards 11, ui_gift_cards 17, ui_race_progress_map 3. Clicks daily_claim and
  open_daily_claimed: no spy set up.
- World 2: 31 rows, 23 PASS, 8 FAIL. No result line read back: ui_fix_text_floor (ui_layout read PASS from the relay
  alone). Checks failing: ui_boss_guide 2, ui_boss 3 (Team HUD text fits), ui_daily_cards 11, ui_gift_cards 17,
  ui_race_progress_map 4. The same two clicks: no spy.
- Since then: L31 sets up the clicks and adds the RESULT line, L32 fits the Team HUD text on desktop, and the race map
  and daily/gift merges bring those tests in line with their specs. ui_boss_guide's 2 failures
  (`no_prompt_below_rebirth_1`, `no_talk_below_rebirth_1`) have no fix in this PR.

Pass 2: **[PLACEHOLDER: the lead fills in Studio pass 2 here: tip, rows, PASS / UNVERIFIED / FAIL per world, what
still fails.]**

## Not in this PR

- Uploads: the re-rendered portraits and heads (7543c280) and the rebuilt block models and boss_golem (a558fc19) are in
  this PR as files only. Their upload manifests are in assets/review; the uploads need the Open Cloud key (owner
  question 07b6505a). Until then the game keeps the old uploaded ids. The boss_golem upload must ship together with
  the held-back src/late/BossMagePoses.luau from 1348bbfc (golem bind, scale, anchor and in-betweens fit only the new
  GLB; assets/review/block_normals_2026-12-21/UPLOAD_MANIFEST.md).
- Open owner questions: the 12 marked open in "Owner questions added 2026-12-21" above.
- Relay runs (PR #48, feature/alex/rec7) and anything else on rec7.
- Studio proof beyond passes 1 and 2 above (phone rows and the by-hand list): see docs/STUDIO_OWED.md.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
