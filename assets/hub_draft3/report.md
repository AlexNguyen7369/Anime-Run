# Sakura Dojo Hub: remodel draft 3 (World Portal candidates A and B)

DRAFT ONLY (design doc 4.24). Owner request 2026-12-02 ("populate the terrain with roads and pavement ... Move the world gate towrads the gate altar area (but away from it) ... Spawn altar should ghave gates around it ... Show me a full blender remodel"); answers: World Portal "Draft both, I'll pick", roads "Stone paths between pieces".
Script: `tools/blender/plaza/remodel_sakura_hub.py` (`blender -b --factory-startup -P tools/blender/plaza/remodel_sakura_hub.py -- --world 1|2 --portal A|B`). Generated; do not hand-edit.
Built on draft 2 (`draft_sakura_hub.py`, imported, not edited): its roads, plateau, mountain ring (35-degree rule), railing, runner lane and sky are kept; its blockout pieces and dressing are replaced by the real hub models (`build/hub/pieces/*`), the altar gate ring (`assets/hub_pieces/altar_gates/altar_gates_w<n>.blend`) and the new ground.

## World 1

### Candidate A: toward the Boss Gate (ahead-left)

- Position: world (43.5, 120.4), -67.0 deg / 128.0 from the spawn, turned -30 deg off facing the spawn.
- Gap to its neighbour (Boss Gate terrace): **16.0** studs.
- Road clearance (terrace, portal mesh and tidal3 rings): World 1 roads 43.7, World 2 roads 119.5 (rule 2). Runner lane: 7.9 inside it.
- Nearest pieces: index 10.7, boss 16.0, boards 25.2, market 35.3, best 61.9, isl_l 69.2
- Join view (JOIN_CAMERA Head 7): Race Start 100.0% of its mesh in frame, 93% seen (cover {'K_StoneLanternA_Body.014': 2, 'K_StoneLanternA_Body.018': 2, 'K_StoneLanternA_Body.017': 2}); World Portal 0.0% in frame (margin -1293.5 px), 0% seen -> **out of the join view (not in view)**.
- Nudges: boards [35.0, 123.1] -> [27.4, 71.9] (-63 / 128 -> -68 / 77: candidate A takes the Leaderboards' spot; moved in front of the Index (still first on the left, front to back), 9.7 from the Boss terrace, 7.9 from the Index, 25 from the portal terrace, out of the join view)
- Renders: `w1_A_before_after.jpg`, `w1_A_join.jpg`, `w1_A_overview.jpg`, `w1_A_refview.jpg`, `w1_A_top.jpg`, `w1_A_track_a.jpg`, `w1_A_track_b.jpg`, `w1_A_walk_altar.jpg`, `w1_A_walk_stalls.jpg`

### Candidate B: toward the Summon altar court (behind-right)

- Position: world (-14.6, -55.1), +118.0 deg / 57.0 from the spawn, turned -15 deg off facing the spawn.
- Gap to its neighbour (altar gate ring (final)): **10.5** studs; nearest point 91.7 from the court centre.
- Road clearance (terrace, portal mesh and tidal3 rings): World 1 roads 56.9, World 2 roads 56.9 (rule 2). Runner lane: 43.8 inside it.
- Nearest pieces: quests 4.9, peds 9.9, team 10.2, items 26.7, court 36.1, isl_r 40.8
- Join view (JOIN_CAMERA Head 7): Race Start 100.0% of its mesh in frame, 93% seen (cover {'K_StoneLanternA_Body.019': 2, 'K_StoneLanternA_Body.023': 2, 'K_StoneLanternA_Body.022': 2}); World Portal 0.0% in frame (margin -13827437.5 px), 0% seen -> **out of the join view (not in view)**.
- Nudges: none.
- Renders: `w1_B_before_after.jpg`, `w1_B_join.jpg`, `w1_B_overview.jpg`, `w1_B_refview.jpg`, `w1_B_top.jpg`, `w1_B_track_a.jpg`, `w1_B_track_b.jpg`, `w1_B_walk_altar.jpg`, `w1_B_walk_stalls.jpg`

### Ground and dressing (World 1, candidate A)

- Altar gate ring: final (lead's AltarGates collection, placed like the court).
- Interior: mounds up to 4.3 studs (max ground slope 34.6 deg, rule 35); 12 raised planted terraces with stone retaining walls (tops 5.6, 6.8, 4.9, 5.6, 5.6, 4.0, 4.8, 3.3, 3.9, 5.5, 4.0, 5.5 over the floor), steps on 11 of them.
- Dressing (kit GLBs as linked copies): FlowerBed 20, RidgeTorii 6, RockSetA 19, RockSetB 13, RockSetC 9, SakuraBushA 33, SakuraBushB 32, SakuraBushC 25, SakuraBushFar 31, SakuraTreeA 44, SakuraTreeB 48, SakuraTreeC 24, StoneLanternA 21, StoneLanternB 12, X_Bench 24, X_Moss 72, X_Shrub 161; petals 2853.
- Outside: 46 trees and 2 outcrops on the ring and hillside, layered colour on the terrain (foot grass, darker woods, mossy crests, rock where steep).

Triangles (this scene; every copy counted):

| Category | Tris | New in draft 3 |
|---|---|---|
| pieces | 43,117 | yes |
| court | 23,038 | yes |
| gates | 11,938 | yes |
| ground | 35,082 | yes |
| paving | 15,532 | yes |
| kerbs | 14,424 | yes |
| walls | 2,380 | yes |
| water | 4,952 | yes |
| trees | 60,544 | yes |
| bushes | 53,900 | yes |
| rocks | 7,168 | yes |
| lanterns | 8,664 | yes |
| benches | 1,152 | yes |
| beds | 9,200 | yes |
| petals | 2,853 | yes |
| ring | 51,736 | yes |
| T_Terrain (draft 2, kept) | 72,692 | no |
| Ctx_Roads (draft 2, kept) | 36,432 | no |
| P_railing (draft 2, kept) | 5,472 | no |
| P_isl (draft 2, kept) | 1,296 | no |
| T_Bank (draft 2, kept) | 840 | no |
| P_lane (draft 2, kept) | 720 | no |
| H_Spawn (draft 2, kept) | 592 | no |
| P_drones (draft 2, kept) | 496 | no |
| P_race (draft 2, kept) | 448 | no |
| P_waterfalls (draft 2, kept) | 384 | no |
| P_best (draft 2, kept) | 348 | no |
| H_SpawnRim (draft 2, kept) | 192 | no |
| H_Carpet (draft 2, kept) | 148 | no |
| P_sensei (draft 2, kept) | 132 | no |
| Ctx_Player (draft 2, kept) | 72 | no |
| Ctx_StartLine (draft 2, kept) | 12 | no |
| P_pad (draft 2, kept) | 12 | no |
| Ctx_Ground (draft 2, kept) | 8 | no |
| **whole scene** | **465,976** | |
| whole scene without Track roads (context) | 429,452 | |

Clearance to roads (plan, studs to the wall's outer face; rule 2, the pad's link exempt):

| Category | World 1 roads | World 2 roads |
|---|---|---|
| ground | 2.0 | 2.0 |
| kerbs | 2.7 | 2.7 |
| petals | 2.8 | 2.8 |
| paving | 3.0 | 3.0 |
| ring | 3.1 | 8.0 |
| pieces | 3.7 | 3.7 |
| bushes | 4.1 | 4.1 |
| walls | 5.0 | 5.0 |
| beds | 12.2 | 12.2 |
| trees | 15.9 | 15.9 |
| water | 18.4 | 18.4 |
| rocks | 21.0 | 21.0 |
| gates | 22.1 | 107.6 |
| lanterns | 22.7 | 22.7 |
| court | 38.2 | 124.0 |
| benches | 45.6 | 45.6 |

Outside slope from Track 1 (race camera, the two rendered views): at [182.0, -166.8] max window 0.0 deg; at [20.2, 206.2] max window 0.0 deg (rule 35 over a 20-stud rise).

## World 2

### Candidate A: toward the Boss Gate (ahead-left)

- Position: world (43.5, 120.4), -67.0 deg / 128.0 from the spawn, turned -30 deg off facing the spawn.
- Gap to its neighbour (Boss Gate terrace): **16.0** studs.
- Road clearance (terrace, portal mesh and tidal3 rings): World 1 roads 43.7, World 2 roads 119.5 (rule 2). Runner lane: 7.9 inside it.
- Nearest pieces: index 10.7, boss 16.0, boards 25.2, market 35.3, best 61.9, isl_l 69.2
- Join view (JOIN_CAMERA Head 7): Race Start 100.0% of its mesh in frame, 93% seen (cover {'K_StoneLanternA_Body.014': 2, 'K_StoneLanternA_Body.018': 2, 'K_StoneLanternA_Body.017': 2}); World Portal 0.0% in frame (margin -1293.5 px), 0% seen -> **out of the join view (not in view)**.
- Nudges: boards [35.0, 123.1] -> [27.4, 71.9] (-63 / 128 -> -68 / 77: candidate A takes the Leaderboards' spot; moved in front of the Index (still first on the left, front to back), 9.7 from the Boss terrace, 7.9 from the Index, 25 from the portal terrace, out of the join view)
- Renders: `w2_A_join.jpg`, `w2_A_overview.jpg`, `w2_A_refview.jpg`, `w2_A_top.jpg`, `w2_A_track_a.jpg`, `w2_A_track_b.jpg`, `w2_A_walk_altar.jpg`, `w2_A_walk_stalls.jpg`

### Candidate B: toward the Summon altar court (behind-right)

- Position: world (-14.6, -55.1), +118.0 deg / 57.0 from the spawn, turned -15 deg off facing the spawn.
- Gap to its neighbour (altar gate ring (final)): **10.5** studs; nearest point 91.7 from the court centre.
- Road clearance (terrace, portal mesh and tidal3 rings): World 1 roads 56.9, World 2 roads 56.9 (rule 2). Runner lane: 43.8 inside it.
- Nearest pieces: quests 4.9, peds 9.9, team 10.2, items 26.7, court 36.1, isl_r 40.8
- Join view (JOIN_CAMERA Head 7): Race Start 100.0% of its mesh in frame, 93% seen (cover {'K_StoneLanternA_Body.019': 2, 'K_StoneLanternA_Body.023': 2, 'K_StoneLanternA_Body.022': 2}); World Portal 0.0% in frame (margin -13827437.5 px), 0% seen -> **out of the join view (not in view)**.
- Nudges: none.
- Renders: `w2_B_join.jpg`, `w2_B_overview.jpg`, `w2_B_refview.jpg`, `w2_B_top.jpg`, `w2_B_track_a.jpg`, `w2_B_track_b.jpg`, `w2_B_walk_altar.jpg`, `w2_B_walk_stalls.jpg`

### Ground and dressing (World 2, candidate A)

- Altar gate ring: final (lead's AltarGates collection, placed like the court).
- Interior: mounds up to 4.3 studs (max ground slope 34.6 deg, rule 35); 12 raised planted terraces with stone retaining walls (tops 5.6, 6.8, 4.9, 5.6, 5.6, 4.0, 4.8, 3.3, 3.9, 5.5, 4.0, 5.5 over the floor), steps on 11 of them.
- Dressing (kit GLBs as linked copies): FlowerBed 20, RidgeTorii 6, RockSetA 19, RockSetB 13, RockSetC 9, SakuraBushA 33, SakuraBushB 32, SakuraBushC 25, SakuraBushFar 31, SakuraTreeA 44, SakuraTreeB 48, SakuraTreeC 24, StoneLanternA 21, StoneLanternB 12, X_Bench 24, X_Moss 72, X_Shrub 161; petals 2853.
- Outside: 46 trees and 2 outcrops on the ring and hillside, layered colour on the terrain (foot grass, darker woods, mossy crests, rock where steep).

Triangles (this scene; every copy counted):

| Category | Tris | New in draft 3 |
|---|---|---|
| pieces | 43,117 | yes |
| court | 20,402 | yes |
| gates | 11,938 | yes |
| ground | 35,082 | yes |
| paving | 15,532 | yes |
| kerbs | 14,424 | yes |
| walls | 2,380 | yes |
| water | 4,952 | yes |
| trees | 60,544 | yes |
| bushes | 53,900 | yes |
| rocks | 7,168 | yes |
| lanterns | 8,664 | yes |
| benches | 1,152 | yes |
| beds | 9,200 | yes |
| petals | 2,853 | yes |
| ring | 51,736 | yes |
| T_Terrain (draft 2, kept) | 72,692 | no |
| Ctx_Roads (draft 2, kept) | 20,736 | no |
| P_railing (draft 2, kept) | 5,472 | no |
| P_isl (draft 2, kept) | 1,296 | no |
| T_Bank (draft 2, kept) | 840 | no |
| W2_Rift (draft 2, kept) | 808 | no |
| P_lane (draft 2, kept) | 720 | no |
| H_Spawn (draft 2, kept) | 592 | no |
| P_drones (draft 2, kept) | 496 | no |
| P_race (draft 2, kept) | 448 | no |
| P_waterfalls (draft 2, kept) | 384 | no |
| P_best (draft 2, kept) | 348 | no |
| H_SpawnRim (draft 2, kept) | 192 | no |
| W2_Island0 (draft 2, kept) | 192 | no |
| W2_Island2 (draft 2, kept) | 192 | no |
| W2_Island4 (draft 2, kept) | 192 | no |
| H_Carpet (draft 2, kept) | 148 | no |
| P_sensei (draft 2, kept) | 132 | no |
| Ctx_Player (draft 2, kept) | 72 | no |
| W2_Island1 (draft 2, kept) | 72 | no |
| W2_Island3 (draft 2, kept) | 72 | no |
| Ctx_StartLine (draft 2, kept) | 12 | no |
| P_pad (draft 2, kept) | 12 | no |
| Ctx_Ground (draft 2, kept) | 8 | no |
| **whole scene** | **449,172** | |
| whole scene without Track roads (context) | 428,344 | |

Clearance to roads (plan, studs to the wall's outer face; rule 2, the pad's link exempt):

| Category | World 1 roads | World 2 roads |
|---|---|---|
| ground | 2.0 | 2.0 |
| kerbs | 2.7 | 2.7 |
| petals | 2.8 | 2.8 |
| paving | 3.0 | 3.0 |
| ring | 3.1 | 8.0 |
| pieces | 3.7 | 3.7 |
| bushes | 4.1 | 4.1 |
| walls | 5.0 | 5.0 |
| beds | 12.2 | 12.2 |
| trees | 15.9 | 15.9 |
| water | 18.4 | 18.4 |
| rocks | 21.0 | 21.0 |
| gates | 22.1 | 107.6 |
| lanterns | 22.7 | 22.7 |
| court | 38.2 | 124.0 |
| benches | 45.6 | 45.6 |

## Not met / open

- World 1, A: gap to the neighbour 16.0 (aim 8-15)
- World 2, A: gap to the neighbour 16.0 (aim 8-15)
- Design doc 4.43 item 1 ("Ahead-right on a matching terrace: the World Portal") and item 11 ("the World Portal on the ahead-right terrace") are fixed rules: adopting either candidate changes them, so the owner's pick has to be written into the design doc and WORLD_REDESIGN_SPEC 4.5 (with its date) before any build.
- Candidate A gap 16.0 instead of 8-15: at 8-15 studs from the Boss terrace (left of it, about -64 / 66) the portal is 35-60% inside the join frame, which breaks the fixed rule (whole if in view); no spot is whole there. A therefore stands at the closest spot fully outside the join frame (its nearest point about 7 px past the frame's left edge at 1600 wide; a JOIN_CAMERA change would bring its edge in). The Leaderboards had to move for it (listed above).
- Candidate B needs no nudge: it stands between the right street and the spawn plaza, 10.5 from the gate ring's main-gate corner (91.7 from the court centre, outside the lead's r 85), 4.9 from the Quests board, 10.2 from the Team stall; its stairs land on the spawn plaza.
- Ring outcrops: few rock outcrops fit on the outside (most spots are within a crown plus 2 studs of a road); the hillside reads through layered colour, trees and undergrowth instead.
- Sensei and Best Roll stay draft-2 blockouts (no hub GLB exists for them); the railing, runner lane, mossy bank, waterfalls and the Race Start sign are draft 2's.
- The ground, paving, kerbs and walls are draft meshes: in Studio the grass and mounds would be Terrain, the paths textured Parts or MeshParts; the triangle counts above are for budgeting only.
