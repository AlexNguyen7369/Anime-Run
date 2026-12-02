# Summon altar court: gate ring (draft 3, owner 2026-12-02)

DRAFT ONLY (design doc 4.24): not exported, uploaded or read by the game. All sizes are proposed.
Script: `tools/blender/hub/altar_gates/build_altar_gates.py` (`blender -b --factory-startup -P <script> -- --world 1|2 --out assets/hub_pieces/altar_gates [--no-renders] [hero top spawn spawncam back]`).

**Status: FINAL (2026-12-02).** Both `.blend` files are final.

## Files
- `altar_gates_w1.blend` (Sakura), `altar_gates_w2.blend` (Rift Shrine). Each holds only collection **`AltarGates`**: empty `AltarGates_Root`
  (the parent) and the meshes `AltarGate_Main`, `AltarGate_Side090`, `AltarGate_Side180`, `AltarGate_Side270`, `AltarGates_Wall`,
  `AltarGates_Sakura` (the 4 trees, kept apart so a layout can drop them). Every object's origin = the court centre; the vertices are in court-local coordinates.
- Renders, 1600 x 900, with the altar court (`build_altar_court.py`, imported, unchanged): `w<n>_hero.jpg` (3/4 view from the front right),
  `w<n>_top.jpg` (plan, the spawn at the bottom), `w<n>_spawn.jpg` (from the spawn, eye height 7 at 128), `w<n>_spawncam.jpg` (player camera, 16 high, 146 back),
  `w<n>_back.jpg` (from behind on the left).
- `stats_w<n>.json`: triangles, bounding box, gate records.

## Frame and placement
The altar court's frame: 1 unit = 1 stud, Z up, origin = court centre at **plaza level** (plaza floor top), **-Y toward the spawn** (the court's stairs).
Bearing 0 = toward the spawn, +90 = +X (the right of a player at the spawn looking at the altar). In the hub: place it like the court,
`build_plaza.place(cx, cz, TOP, (-cx, -cz))` with (cx, cz) = (93.8, -87.1) per report.md. Then local +X = Roblox direction (0.681, 0.733) (the spawn's left, -R).

| Gate | Bearing | Court-local centre | Hub world (x, z), court at (93.8, -87.1) | Clear opening (w x h) |
|---|---|---|---|---|
| Main gate (roofed, two wing bays) | 0 | (0, -64) | (46.9, -43.6) | main bay **39 x 31**; wing bays 8.7 x 14.9 each (walkable); 56.4 walkable in all |
| Side torii 090 | 90 | (63, 0) | (136.7, -40.9) | 13.9 x 13.6 |
| Side torii 180 | 180 | (0, 63) | (140.0, -129.9) | 13.9 x 13.6 |
| Side torii 270 | 270 | (-63, 0) | (50.9, -133.3) | 13.9 x 13.6 |
| Open wall gaps (lantern piers both sides) | 55, 130, 230, 305 | r 63 | | 9.0 each |

The shimenawa ropes hang below the tie beams: lowest point z 28.3 on the main gate and 11.5 on the side gates (shide papers hang lower; they are paper, not collision).

## Footprint
- Wall ring: centreline **r 63**, 1.3 thick (coping 1.8), stone 2.8 high, red rail top 4.6, lantern piers 5.9 (**the highest part of the wall is 5.91**).
  From the main gate the wall runs straight from its wing ends (+-35.2, -64) to the ring at bearings +-45.
- Walk between the court's coping (r 52) and the wall's inner face (r 62.4): about 10 studs. The court's own banners (r 53.6) stand on it.
- Main gate: 75 wide (platform), 14 deep (its stone lanterns stand to 11.9 in front of its centreline), top of the ridge ornament z 54.6 (roof base 40.4).
- Side torii: 24 wide on the plinth (kasagi 26.8), posts 18 tall, kasagi top z 21.6.
- Bounding box (court-local): x -75.0..76.5, y -76.1..67.0, z 0..54.6. Furthest point from the centre: **r 83.0** (the main gate's front corners,
  toward the spawn); r 81.2 without the trees; behind (bearing 180) nothing passes r 67.5.
- Road check for the layout: report.md gives the court's r-56 footprint 28.1 from the nearest road wall, so roads are at r 84.1 or more; the ring
  stays inside r 83.0, but at the main gate's bearing (toward the plateau's interior) only. Re-run the CLEAR check (2 studs) once it is placed.

## Triangles (same in both worlds)
| Object | Tris |
|---|---|
| AltarGate_Main | 4,224 |
| AltarGate_Side090 / 180 / 270 | 1,086 each |
| AltarGates_Wall | 2,712 |
| AltarGates_Sakura (4 trees) | 1,744 |
| **Total** | **11,938** (target under ~12,000) |

Materials: base colour + emission only (build_plaza.mat). 23 body colours (hubkit's `h_*` plus `g_rope`, `g_rope2`, `g_paper`, `dark`), 3 glows: `h_lamp` (lanterns),
`h_crest` (crests), `h_neon` (the toned line under the eaves and along the wall).
World 2 (Rift Shrine) takes the court's W2 colours: purple lacquer for red, dusk stone, dark slate; neon cyan, crest pale cyan, lamps warm.

## View of the altar from the spawn
The main bay is 39 wide at 64 from the court centre: from the spawn the whole altar (66 wide) fits inside it. From eye height 7 at the spawn everything
under z 55 at the altar shows under the tie beam. Only the rope's line crosses: World 1's lotus tips and World 2's top crystal sit just behind the rope from
the spawn (see `w<n>_spawn.jpg`, `w<n>_spawncam.jpg`); the Mythic, the altar body and the rings stay clear.

## Not fitted / open
- No Fx locators and no particles (the court already has its own); petals off the main roof could use the pagoda's `Fx_Petals` idea.
- The tree at side gate 180 was dropped to stay under 12,000 triangles. The hub draft's bushes at r 58.5 and banners at r 54 round the court
  (draft_sakura_hub.py dressing) would stand on the new walk or in the wall; the layout should drop them inside r 66.
- No paving under the walk: the floor or layout script paves it.
