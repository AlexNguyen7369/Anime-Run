# Sakura Dojo Hub: gates (owner review round)

Design doc 4.43 "Sakura Dojo Hub" items 1, 8, 9 and 11; WORLD_REDESIGN_SPEC 4.5 (sizes proposed). Renders only: nothing is
exported or uploaded. Scripts: `tools/blender/hub/gates/` (`pagoda.py`, `terraces.py`, `render_gates.py`); shared look and stage
in `tools/blender/hub/dressing/hubkit.py`.

```
blender -b --factory-startup -P tools/blender/hub/gates/render_gates.py -- pagoda boss world   # renders + stats.json
blender -b --factory-startup -P tools/blender/hub/gates/render_gates.py -- stats               # numbers only
```

Local frame of every piece: 1 unit = 1 stud, x right, -y front (toward the spawn), z up, floor top 0. Meshes are
`build_plaza.M` (flat colour per face), so `tools/blender/plaza/piece_export.run()` can export them later as `Body` plus
`Glow_<name>` parts without rework.

## Pieces

| Piece | Size W x D x H (studs) | Tris | Body colours | Glow parts | Fx locators |
|---|---|---|---|---|---|
| RaceStartPagoda | 46.0 x 11.9 x 38.4 | 4,010 | 15 | Glow_h_crest, Glow_h_lamp, Glow_h_neon | Fx_CrestGlow, Fx_PetalsL, Fx_PetalsR |
| BossTerrace (top 40 x 30 at +8, stairs 16 wide) | 41.4 x 42.5 x 14.5 | 1,614 | 9 | Glow_h_flame, Glow_h_flame2 | Fx_BrazierL, Fx_BrazierR |
| WorldPortalTerrace (top 38 x 30 at 6, stairs 14 wide) | 39.4 x 40.1 x 10.0 | 1,242 | 8 | none | none |
| **This set** | | **6,866** of 26,000 (proposed) | 16 in all (<= 64) | | |

Approved meshes shown standing on the terraces, unchanged and not counted above (built by `build_gate_boss.py` and
`build_gate_world.py`, imported read-only): BossGateClosed 10,662 tris, BossGateOpen 9,970, WorldGateLocked 10,060,
WorldGateOpen 8,148 (each 35.3-35.5 x 29.6). The gyro rings in the pagoda's opening are the approved portal motion's own
19 pieces (924 tris), rebuilt read-only from `tools/blender/portals/race_start.py` and its sheet at 0.7 s (locked flat).

### Race Start pagoda gate
- Two tiers: the upper hip roof (40 wide, dark slate, upturned gold-trimmed eaves, gold ridge) with a front gable holding
  the glowing sakura crest (radius 2.5, gold ring); lower wing roofs over the side bays. Red posts with gold bands on warm
  stone bases, a gold-dotted bracket band, red lattice in the side bays.
- RACE START board: dark plum board in a gold frame, 22.2 x 4.4, front face at y -2.85, centre z 22. The words are game
  text (a SurfaceGui or the existing sign), drawn in the renders only (`pagoda.SIGN`). The back of the board is a plain red
  panel.
- Checkered flags (4 x 3 cells, black and white) on black poles leaning out from both main posts; red banners with a pink
  sakura crest on all four posts; six hanging lanterns (Glow_h_lamp) under the eaves.
- Thin toned neon line under the eaves, front and back (Glow_h_neon: gold #FFC446 in World 1, owner 2026-11-30; cyan
  #3CE6FF in World 2). The crest stays pink in both worlds.
- Opening: clear 22.4 wide (inner post faces x +-11.2) and 19.8 tall (the board's foot). The gyro's outer ring reaches
  x +-9.05 and z 18.35 at its centre height 9.3, so 2.15 studs spare each side and 1.45 under the board, with the sheet's
  motion unchanged (the darts leave through the eye along +y). Runners (5-stud capsules) pass with room to spare.
- Depth 11.9 with the eaves and the gable (the hub draft's 12).
- No moving parts of its own. Fx locators: crest pulse and sparkle, petals drifting off the upper roof (client).

### Boss Gate terrace
- Warm-stone retaining block (dark foot course, pale coping, pilasters, scored courses), top 40 x 30 at +8, 10 steps
  (rise 0.8, tread 1.2) toward the spawn between stone cheek walls with red stair rails; red railings round the top edge,
  open at the stairs.
- Two purple-flame braziers (dark iron bowls with gold rims, flat Glow flame tongues) on the front corners; Fx locators
  for flicker and violet embers.
- The approved Boss Gate stands whole on the top at (0, 0, 8), closed and open renders.
- Kit copies placed with it (dressing set, not in this mesh): komainu pair at the stair foot, two crest banners at the
  back corners, four sakura bushes.

### World Portal terrace
- Same build, top 6 (owner-approved lower), 8 steps (rise 0.75), stairs 14 wide, red railings.
- The approved World Gate B stands whole on it: World 1 locked (violet, to World 2) and open renders; World 2 shows the
  cyan return gate (draft_gate COLOURS cyan, as PlazaLook).
- Kit copies: two stone lanterns at the stair foot, a crystal cluster on each back corner, three bushes.

## Renders
- `RaceStartPagoda/`: `pagoda_hero` (3/4 from the carpet side, with carpet, lanterns, trees, bushes, pad and road
  stand-ins), `pagoda_front`, `pagoda_side`, `pagoda_back`, `pagoda_scale` (four 5-stud capsules), `pagoda_turntable`
  (4 angles), `pagoda_w2_hero`, `pagoda_w2_front`. The gyro rings are in every view.
- `BossTerrace/`: `boss_hero_closed`, `boss_hero_open`, `boss_front`, `boss_side`, `boss_scale`, `boss_turntable`, `boss_w2_hero`.
- `WorldPortalTerrace/`: `world_hero_locked`, `world_hero_open`, `world_front`, `world_side`, `world_scale`,
  `world_turntable`, `world_w2_hero` (cyan return gate).
- White translucent motes mark where an Fx effect goes (stand-ins only). `stats.json` holds every number.

## From the reference vs our choice
- Reference: two-tier red and gold pagoda, upturned slate eaves, pink crest in the upper gable, RACE START board, checkered
  flags both sides, red crest banners, hanging lanterns; terraces with stairs, red railings, komainu, purple braziers.
- Ours: the crest sits in a front gable on the hip roof (keeps the 12-stud depth); lattice in the side bays; the board's
  back is plain; gold neon in World 1; terrace stonework (foot course, pilasters, coping); the World terrace dressing
  (lanterns, crystals); brazier placement on the terrace's front corners.

## Owner answers (2026-11-30, review approved with the recommended answers)
- G1: the 26,000 budget counts new geometry only: this set is 6,866.
- G2: World 1 neon trim is gold (#FFC446); World 2 stays cyan. Re-rendered.
- G3: the crest stays pink in World 2. G4: the braziers stay purple. G5: komainu accepted.
- L6: the World Portal terrace stays 30 deep with the approved gate unchanged; the hub layout moves it about 10 studs
  toward the spawn (layout set, not this one).
