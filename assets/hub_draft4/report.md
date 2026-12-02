# Sakura Dojo Hub: remodel draft 4 (less clutter, Leaderboards behind the spawn, World Portal on the Boss spot, Boss Gate back-left)

DRAFT ONLY (design doc 4.24): nothing uploaded, src/ untouched. Owner 2026-12-02, verbatim: "remove thesmall trees in between the okayers spawnpoint and thethe right and left merchant stallls so they hard visible, move the leaderaboards behind the character spawn point. should be to the right of the spawnaltar and along the paving of the road (closes off one of the roads). Replace Boss Gate location with world gate and then have boss gate shoft alll the way down to the left of the shop merchant. Remove as much visual clutter and detail, the detail of the roads are good but too muhc trees, can minimize them and make them smaller", then "only have bigger sakura trees on the very outside of the spawnlocation".

Script: `tools/blender/plaza/remodel_sakura_hub_d4.py` (imports draft 3's `remodel_sakura_hub.py` and patches it at run time; draft 3 is unchanged and still reproducible with its own command). `blender -b --factory-startup -P tools/blender/plaza/remodel_sakura_hub_d4.py -- --world 1|2 [--boss B1|B2] [--export] [--baseline]`; this report: `... -- --report` (Blender's Python). Frame: spawn (0, 0), FACING (-0.7328, 0.6805), RIGHT (-0.6805, -0.7328); (right, ahead) in studs; angle / distance from the spawn, + right; yaw = degrees off facing the spawn, + right.

## Choices

- **World Portal** (terrace and portal) on the Boss terrace's draft-3 spot, yaw 0: it faces the spawn and its road, which is the Boss Gate's old road straight up its axis (`portal (the Boss Gate's road)`, 10 wide) with the old stair-foot plaza (r 12) and the Best Roll link. The draft-3 portal roads (`boss + portal trunk`, `portal road`, `boards - portal`) are gone.
- **Its draft-3 spot** (-67 / 128) becomes **plain lawn** (no pond: the koi pond never stood there; it stays at its own spot +30 / 64, draft 2's portal spot, as in draft 3, and only its rim rocks were thinned from 7 to 4).
- **Leaderboards: L1**, behind the spawn and right of the Summon altar court, between the gate ring and the Items stall, facing the spawn, standing across draft 3's **`items - court gate 270`** path, which is therefore closed there (fix 2026-12-02, contract `paths_items_gate270_closed`: draft 3's straight line only clipped the row's far corner, so the path now bends 6 studs in front of the row and meets it square on through the post 6 studs from the middle (the built row is solid at walking height only at its posts), ending 1 behind the row's line so its round end stops at the back face; no paving continues past the boards toward gate 270, lawn there; the side gate 090 and 270 stubs now run through their gates onto the court walk, r 60, instead of stopping 0.6 short of it, and two 4-wide `court walk link` paths at r 60 join the walk's side arcs to the court approach, as the built walk leaves out its segments over the stairs' corners; the ring's trees draw from their own seed and 30% of candidates are skipped, not 45%). Every piece is still reached on paving: Items by the right street, the side gate 270 from the court walk inside the ring, the court by its approach. A plaza (r 9) is laid at the boards' front where the path from the Items stall now ends. The boards' draft-3 spot (-68 / 77) is lawn; its spur, plaza and `boards - index` link are gone.
- **Only one road fits.** The search (boards 47 x 8 facing the spawn, every spot behind the spawn and right of the court at 2-stud steps: 2+ from roads, 3+ off the runner lane, 4+ off the court's wall and main gate, 4+ off every stall, outside the spawn plaza) found two roads the boards can stand across: `items - court gate 270` (13 spots) and the right street's first leg at about (+38, -16) (28 spots). The second is **not used**: it stands 0-2 studs off the spawn plaza, and the 47-wide, 20.8-tall row would stand between the spawn and Quests, Team and Items (bearings about 85 to 140), against item 1 of this request, so it is not drafted. **L2** (rendered) is a second spot on the same path: 14 further back and turned 10 degrees left. Seen from the spawn, less of the row stands behind the Items stall (spawn-eye rays 4/9 clear against 3/9). It is only 3.4 from the court's wall and also stands across the short `gate 270` stub.
- **Seen from the spawn, the Leaderboards stand behind the Items stall** (both lie on bearing about 135 to 136). The 20.8-tall boards show their upper half and crowns over the stall (`w<n>_boards.jpg`), but the Items stall covers their lower panels. This is the price of "between the court and Team/Items, across a road". The other way out is to swap the Items stall and the boards (the boards on the Items spot, Items on L1). That needs an owner answer.
- **Boss Gate: B1** (main), the back-left corner past the Shop, in line with the left row, facing the spawn, with its own road from the spawn plaza (draft 3's behind-left garden walk widened to 10, `boss road`), a stair-foot plaza (r 12), a link from the Shop's plaza (`shop - boss`) and on to the court's side gate 090 (`boss - court gate 090`, replacing draft 3's `shop - court gate 090`).
- **B2 does not fit as asked** (left of the Shop, toward the rim). Between the Shop's outer face and the runner lane there are about 28 studs, and the terrace with its stairs needs 38 x 40 plus margins. The search over every spot and yaw (-90 to +90) back-left of the Shop found that the nearest fit is 64 studs from that spot, in the same corner as B1. **B2 as rendered** is that nearest fit: the same corner, turned 90 degrees so its stairs face the court's side gate 090.

## Positions (both worlds)

| Piece | World (x, z) | (right, ahead) | angle / dist | Yaw |
|---|---|---|---|---|
| World Portal terrace and portal | (-13.88, 111.14) | (-72.0, 85.8) | -40.0 / 112.0 | 0 |
| Boss Gate terrace and gate (B1) | (136.3, 7.17) | (-98.0, -95.0) | -134.1 / 136.5 | 0 |
| Leaderboards (L1) | (7.64, -129.91) | (90.0, -94.0) | +136.2 / 130.1 | 0 |
| Leaderboards (L2, alternative) | (20.96, -136.14) | (85.5, -108.0) | +141.6 / 137.7 | -10 |
| Boss Gate terrace and gate (B2, nearest fit) | (133.63, 12.38) | (-100.0, -89.5) | -131.8 / 134.2 | 90 |

Unchanged: every other piece (draft 3's positions). Old spots: Boss terrace (-13.9, 111.1) is now the World Portal's; draft 3's World Portal (43.5, 120.4) and Leaderboards (27.4, 71.9) are lawn.

## Space checks (plan studs; negative = overlap)

Rim: inside the smaller of HubLayout's baked rim and the draft's plateau rim. Lane: to the runner lane strip's edge (HubLayout.LanePath, 1.2 wide). Road: to the outer wall face of every track road of both worlds (rule: 2). Court: to the gate ring's wall (r 63, 1.3 thick) or the main gate's platform and lanterns.

| Piece | rim | lane | road | court | Shop | Market | Index | Items | Team | on paths |
|---|---|---|---|---|---|---|---|---|---|---|
| Boss Gate B1 | 11.2 | 4.9 | 35.7 | 21.8 | 7.0 | 48.8 | 73.8 | 138.9 | 149.5 | boss road, shop - boss, boss - court gate 090 |
| Boss Gate B2 | 10.2 | 5.5 | 35.8 | 18.5 | 6.7 | 48.8 | 68.2 | 139.5 | 150.4 | boss road, shop - boss |
| Leaderboards L1 | 12.3 | 5.7 | 42.7 | 9.6 | 187.0 | 215.0 | 197.0 | 5.9 | 25.6 | items - court gate 270 (closed by the Leaderboards) |
| Leaderboards L2 | 11.1 | 4.4 | 37.3 | 3.4 | 187.3 | 217.9 | 203.5 | 11.5 | 32.6 | items - court gate 270 (closed by the Leaderboards), gate 270 |
| World Portal | 30.7 | 23.1 | 66.6 | 120.0 | 129.9 | 98.2 | 43.9 | 194.1 | 169.5 | portal (the Boss Gate's road), best roll - portal |

Reachability on paving from the spawn plaza (paths, plazas and the court walk that touch are linked; the closed path is cut where the boards stand):
- B1_L1: every paved feature reached
- B1_L2: every paved feature reached
- B2_L1: every paved feature reached

Runner lane: no terrace, board or new plaza is on it (the lane values above); the lane path is draft 3's (no terrace comes near it, so HubLayout's portal detour stays off).

## World 1

### Sightlines from the join camera (CAMERA_SPEC "Join", Head 7.0) and from the player's eye on the spawn terrace

Rays to 9 points on each stall's front (3 across x 3 heights, 3 to 11 over its floor); clear = the first thing hit is the stall itself. "In join frame" = the stall's centre inside the join camera's 16:9, 70-degree frame.

| Stall | join camera clear | blockers | spawn eye clear | in join frame |
|---|---|---|---|---|
| index | 9/9 | - | 9/9 | no |
| market | 9/9 | - | 9/9 | no |
| shop | 9/9 | - | 9/9 | no |
| peds | 9/9 | - | 9/9 | no |
| quests | 8/9 | P_peds_GamepassWall_Body 1 | 8/9 | no |
| team | 9/9 | - | 9/9 | no |
| items | 9/9 | - | 9/9 | no |
| boards | 1/9 | P_items_Body 3, P_items_Glow_pot_p 1, P_items_Glow_pot_o 1, AltarGates_Sakura 3 | 3/9 | no |
| boss | 8/9 | AltarGates_Sakura 1 | 9/9 | no |
| world | 9/9 | - | 7/9 | yes |

No tree, bush, rock, bed, bench or lantern stands in any clear zone (the hull of the spawn, the join camera and each stall's footprint, grown by 4); the mounds are flattened there. No stall is hidden by dressing. The side stalls are out of the join camera's frame at any planting: they stand 70 to 140 degrees off its axis, and the frame reaches about 51 degrees each side. They are fully seen when the player turns, from the join camera's eye and from the spawn. The only blocked rays are piece against piece: Quests 1/9 by the pedestal row's wall, the Leaderboards by the Items stall in front of them (their upper half shows), and the World Portal 2/9 from the spawn eye by the left BlossomIsland's own small tree.

Join view: Race Start 100.0% of its mesh in frame, 93% seen; World Portal (on the Boss spot) 100.0% in frame, 99% seen, margin 84.4 px.

### Dressing before (draft 3, candidate A) and after

| Count (copies in the scene) | draft 3 | draft 4 |
|---|---|---|
| Trees inside the plateau (incl. the 2 BlossomIsland trees) | 70 | 9 |
| Trees on the rim and hillside (outside) | 46 | 33 |
| Planted terraces | 12 | 4 |
| Bushes and shrubs inside | 205 | 38 |
| Rocks and moss inside | 111 | 11 |
| Lanterns inside (8 carpet lanterns kept) | 33 | 8 |
| Benches inside | 24 | 0 |
| Flower beds inside | 20 | 4 |
| **All interior dressing** | **463** | **70** (85% less) |

Interior tree scale: draft 3 0.75-1.45 (terraces up to 1.5); draft 4 about 0.45-0.87 (60%); outside: draft 3 0.85-1.5, draft 4 1.15-1.85 where the canopy keeps 1.6 off the runner lane and 3 off the roads, else shrunk to 1.0 or skipped (bigger, owner).

| Triangles (scene) | draft 3 | draft 4 |
|---|---|---|
| trees | 60,544 | 7,264 |
| bushes | 53,900 | 6,660 |
| rocks | 7,168 | 1,200 |
| lanterns | 8,664 | 2,368 |
| benches | 1,152 | 0 |
| beds | 9,200 | 1,840 |
| petals | 2,853 | 636 |
| ring | 51,736 | 37,832 |
| paving | 15,532 | 14,764 |
| kerbs | 14,424 | 13,476 |
| pieces | 43,117 | 43,117 |
| court | 23,038 | 23,038 |
| gates | 11,518 | 11,518 |
| ground | 35,082 | 35,082 |
| walls | 2,380 | 808 |
| water | 4,952 | 4,952 |
| interior dressing (trees..petals) | 143,481 | 19,968 (86% less) |
| **whole scene** | **465,556** | **324,851** |
| whole scene without the track roads | 429,032 | 288,327 |

Game export (`dressing_w1.json`, what the build places after the 2-stud, lane, stair and budget checks): interior 234 -> 81 copies (trees 37 -> 5), outside (ring, ridge torii, railing, waterfalls) 253 -> 295 (ring trees 31 -> 21); dressing triangles 101,868 -> 53,776; dropped by the checks 32.

Road clearance by category (min of both worlds' roads, rule 2): pieces 3.7, court 38.2, gates 31.0, ground 2.0, paving 3.0, kerbs 2.5, walls 30.7, water 18.3, trees 32.1, bushes 4.6, rocks 10.1, lanterns 22.7, beds 17.8, petals 3.9, ring 4.4.

Renders: `w1_B2_boss.jpg`, `w1_B2_top.jpg`, `w1_L2_boards.jpg`, `w1_L2_top.jpg`, `w1_before_after.jpg`, `w1_boards.jpg`, `w1_boss.jpg`, `w1_join.jpg`, `w1_overview.jpg`, `w1_top.jpg`, `w1_walk_stalls.jpg`, `w1_walk_stalls_right.jpg`

## World 2

### Sightlines from the join camera (CAMERA_SPEC "Join", Head 7.0) and from the player's eye on the spawn terrace

Rays to 9 points on each stall's front (3 across x 3 heights, 3 to 11 over its floor); clear = the first thing hit is the stall itself. "In join frame" = the stall's centre inside the join camera's 16:9, 70-degree frame.

| Stall | join camera clear | blockers | spawn eye clear | in join frame |
|---|---|---|---|---|
| index | 9/9 | - | 9/9 | no |
| market | 9/9 | - | 9/9 | no |
| shop | 9/9 | - | 9/9 | no |
| peds | 9/9 | - | 9/9 | no |
| quests | 8/9 | P_peds_GamepassWall_Body 1 | 8/9 | no |
| team | 9/9 | - | 9/9 | no |
| items | 9/9 | - | 9/9 | no |
| boards | 1/9 | P_items_Body 3, P_items_Glow_pot_p 1, P_items_Glow_pot_o 1, AltarGates_Sakura 3 | 3/9 | no |
| boss | 8/9 | AltarGates_Sakura 1 | 9/9 | no |
| world | 9/9 | - | 7/9 | yes |

No tree, bush, rock, bed, bench or lantern stands in any clear zone (the hull of the spawn, the join camera and each stall's footprint, grown by 4); the mounds are flattened there. No stall is hidden by dressing. The side stalls are out of the join camera's frame at any planting: they stand 70 to 140 degrees off its axis, and the frame reaches about 51 degrees each side. They are fully seen when the player turns, from the join camera's eye and from the spawn. The only blocked rays are piece against piece: Quests 1/9 by the pedestal row's wall, the Leaderboards by the Items stall in front of them (their upper half shows), and the World Portal 2/9 from the spawn eye by the left BlossomIsland's own small tree.

Join view: Race Start 100.0% of its mesh in frame, 93% seen; World Portal (on the Boss spot) 100.0% in frame, 99% seen, margin 84.4 px.

### Dressing before (draft 3, candidate A) and after

| Count (copies in the scene) | draft 3 | draft 4 |
|---|---|---|
| Trees inside the plateau (incl. the 2 BlossomIsland trees) | 70 | 9 |
| Trees on the rim and hillside (outside) | 46 | 33 |
| Planted terraces | 12 | 4 |
| Bushes and shrubs inside | 205 | 38 |
| Rocks and moss inside | 111 | 11 |
| Lanterns inside (8 carpet lanterns kept) | 33 | 8 |
| Benches inside | 24 | 0 |
| Flower beds inside | 20 | 4 |
| **All interior dressing** | **463** | **70** (85% less) |

Interior tree scale: draft 3 0.75-1.45 (terraces up to 1.5); draft 4 about 0.45-0.87 (60%); outside: draft 3 0.85-1.5, draft 4 1.15-1.85 where the canopy keeps 1.6 off the runner lane and 3 off the roads, else shrunk to 1.0 or skipped (bigger, owner).

| Triangles (scene) | draft 3 | draft 4 |
|---|---|---|
| trees | 60,544 | 7,264 |
| bushes | 53,900 | 6,660 |
| rocks | 7,168 | 1,200 |
| lanterns | 8,664 | 2,368 |
| benches | 1,152 | 0 |
| beds | 9,200 | 1,840 |
| petals | 2,853 | 636 |
| ring | 51,736 | 37,832 |
| paving | 15,532 | 14,764 |
| kerbs | 14,424 | 13,476 |
| pieces | 43,117 | 43,117 |
| court | 20,402 | 20,402 |
| gates | 11,518 | 11,518 |
| ground | 35,082 | 35,082 |
| walls | 2,380 | 808 |
| water | 4,952 | 4,952 |
| interior dressing (trees..petals) | 143,481 | 19,968 (86% less) |
| **whole scene** | **448,752** | **308,047** |
| whole scene without the track roads | 427,924 | 287,219 |

Game export (`dressing_w2.json`, what the build places after the 2-stud, lane, stair and budget checks): interior 234 -> 81 copies (trees 37 -> 5), outside (ring, ridge torii, railing, waterfalls) 253 -> 295 (ring trees 31 -> 21); dressing triangles 101,868 -> 53,776; dropped by the checks 32.

Road clearance by category (min of both worlds' roads, rule 2): pieces 3.7, court 38.2, gates 31.0, ground 2.0, paving 3.0, kerbs 2.5, walls 30.7, water 18.3, trees 32.1, bushes 4.6, rocks 10.1, lanterns 22.7, beds 17.8, petals 3.9, ring 4.4.

Renders: `w2_B2_boss.jpg`, `w2_B2_top.jpg`, `w2_L2_boards.jpg`, `w2_L2_top.jpg`, `w2_boards.jpg`, `w2_boss.jpg`, `w2_join.jpg`, `w2_overview.jpg`, `w2_top.jpg`, `w2_walk_stalls.jpg`, `w2_walk_stalls_right.jpg`

Note: the B2 and L2 runs above were measured before the 2026-12-02 export fixes (closed-path bend, World Portal clear zone, part-box clearing); B1 / L1 and the exports are current.

## Exports (main candidate B1 / L1, both worlds)

- `remodel_w1.json`, `remodel_w2.json`: draft 3's format (paths, plazas, polys, rings, terraces, mounds, pond, paving), plus `Draft` 4 and `Pieces` (the moved pieces' positions, yaw and front; HubLayout must take these at build).
- `dressing_w1.json`, `dressing_w2.json`: draft 3's format; every copy's kit part boxes (scaled, both import turns) stay 4 + 1 off every clear zone (the stalls, the Leaderboards, the Boss Gate and the World Portal), as the contract's `dressing_sightlines_clear` measures; checked against `lane_stairs.json` of this folder (draft 3's LanePath with the stair boxes of the moved Boss and World Portal terraces and the court's steps).

## Rules to record before any build (not changed here)

- Design doc 4.43 "Sakura Dojo Hub" item 1: "Ahead-left on a raised terrace with stairs: the Boss Gate" and "Left, front to back: Leaderboards, Index, Market, Shop" (and item 12's World Portal beside the Boss Gate). This request moves the World Portal onto the Boss spot, the Boss Gate back-left past the Shop and the Leaderboards behind-right. The owner's words cover it; the lead records it as item 13 and in WRS 4.5 before code.
- Item 12 says the World Portal is out of the join view. On the Boss spot it is **whole in the join view** (numbers above), which meets the older "whole if in view" rule. Please confirm "whole in the join view" with the owner (or ask for a nudge).
- Item 7 ("many sakura trees (woods on the mountain ring, two by the carpet, two by the altar)") and item 9's "many small sakura bushes and more decoration" are reversed inside the plateau by this request. Kept: the two small BlossomIsland trees by the carpet (SpawnArea's own) and the two trees that are part of the approved altar gate ring model.
- HubLayout.Positions / Yaw (WorldPortalTerrace, WorldPortal, BossTerrace, Leaderboards) and HubLayout.Lane's portal-detour note need the values above; HubPrompts and tests that use the old spots follow.
