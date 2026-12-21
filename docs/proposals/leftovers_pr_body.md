# Leftovers: bug fixes, missing tests and owner rulings (feature/alex/leftovers -> main)

Measured at leftovers tip 8b4a25a3 (2026-12-21): merges, rulings and totals after that tip are not in this draft.

Draft PR body (L27, 2026-12-21). The deliverables are the task merges on `feature/alex/leftovers` since `main`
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

Direct commits on the branch (no merge):

- README.md (c59ef61c, 42aae6b0; L27 adds the Studio-owed workflow and the `tools` run).
- `offline_suite` `tools` mode (a847f7c6): `lune run tools/lune/offline_suite tools` runs only the lints and standalone
  checks; a world number skips them.
- Rules: design doc 4.27 team row on phones and HUD_LAYOUT_SPEC (227b072b); the owner answers of 2026-12-21 written into
  the design doc, BOSS_EVENT_SPEC, CHARACTER_GACHA_SPEC, POWERUP_SPEC and SIDEKICK_SPEC (1862c40c).
- Owner questions, answers and notes in docs/OWNER_QUESTIONS.md.

## Owner rulings implemented (2026-12-21)

From docs/OWNER_QUESTIONS.md and the design doc change log (2026-12-21, "use recommendations for owner questions"):

- Phones hide the team row while a panel is open (design doc 4.27): L9.
- The bag cap counts only the characters of this world's cast: L25 (owner note b7032a5a on characters with no world).
- Duel panels move into the shared 4.42 band, DUEL_SPEC 3 rewritten: L24.
- Phone Index keeps 3 columns; design doc 4.46 amended (was 5): written, code unchanged (it already used 3).
- Each event-only character wears its own model (CHARACTER_GACHA_SPEC): written; L15's check holds it.
- Far power-up rings and the altar model hold still; the boss line's refill puffs and gradual close-up; team smoke is a
  team effect, so fewer puffs under REDUCED EFFECTS stands (POWERUP_SPEC, SIDEKICK_SPEC, BOSS_EVENT_SPEC): written;
  L20c and L20d tests hold them. The behaviours L20e, L20f and L20g's tests pin are recorded as owner notes
  (c188db6e, d4a9e5ce, 0708eebc).

## Offline totals

`lune run tools/lune/offline_suite <1|2|tools>` on this branch (8b4a25a3 plus this docs commit):

- World 1: 109 targets, red 0, 8,964 passed checks
- World 2: 111 targets, red 0, 9,275 passed checks
- tools (StyLua, Selene and the lune and python checks): 28 checks, red 0

90 scenarios are excluded with a reason in `EXCLUDED` (World 1 46, World 2 44).

## Studio

Not run in Studio for this PR (the Mac tunnel was down). Every Studio run owed, per world, with what it proves and
where it came from, is in docs/STUDIO_OWED.md (World 1 34 rows, World 2 31, and a by-hand list). The runner built by
`lune run tools/lune/studio_owed <w>` runs a world's rows for one branch and window in one pass (README "Tests");
World 1's `relay` row belongs to feature/alex/rec7.

## Not in this PR

- Uploads: the re-rendered portraits and heads (7543c280) and the rebuilt block models and boss_golem (a558fc19) are in
  this PR as files only. Their upload manifests are in assets/review; the uploads need the Open Cloud key (owner
  question 07b6505a). Until then the game keeps the old uploaded ids. The boss_golem upload must ship together with
  the held-back src/late/BossMagePoses.luau from 1348bbfc (golem bind, scale, anchor and in-betweens fit only the new
  GLB; assets/review/block_normals_2026-12-21/UPLOAD_MANIFEST.md).
- Open owner questions: nine more World 2 Sidekicks with block chords (BUGS w2-sidekick-block-chords), biome mesh
  preloading (bf7e1052), World 2 re-export batch 11 (ed7a32a4), specs that no longer match the code (L26, 3f9fffc8).
- Relay runs (PR #48, feature/alex/rec7) and anything else on rec7.
- Any Studio proof: see docs/STUDIO_OWED.md.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
