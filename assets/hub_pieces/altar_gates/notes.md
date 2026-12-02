# Summon altar court: gate ring (draft 3, owner 2026-12-02)

Approved 2026-12-02 (design doc 4.43 item 12); exported, uploaded and IP-reviewed 2026-12-02 (ids in tools/blender/hub/hub_pieces.json). All sizes are proposed.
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
| Open wall gaps (lantern piers both sides) | 55, 305 | r 63 | | 9.0 each |
| Lane openings (lantern piers both sides; 2026-12-02 later) | 124.7-149.5 (takes in the 130 gap), 199.8-250.0 (takes in the 230 gap) | r 63 | | about 27 and 55 along the ring |

The shimenawa ropes hang below the tie beams: lowest point z 28.3 on the main gate and 11.5 on the side gates (shide papers hang lower; they are paper, not collision).

## Runner lane openings (lead, 2026-12-02 later)
Kept by the owner 2026-12-02, verbatim: "keep the lane openings, finish end to end" (`docs/OWNER_QUESTIONS.md` "2026-12-02 altar gate wall vs runner lane", A).
The hub's runner lane (`HubLayout.LanePath`, the OutlineTrack strip 1.2 wide; `assets/hub_draft3/lane_stairs.json`, candidate A) runs over the ring
behind the court. The wall, coping, neon line and red rail are open wherever the lane's centre comes within 3.5 studs of the wall's centreline
(`LANE_CLEAR` = the strip's half width 0.6 + a 1-stud margin + a lantern pier's half diagonal 1.9): bearings **124.7-149.5** and **199.8-250.0**.
These take in the old 130 and 230 gaps; each opening ends with a lantern pier, as the gaps do. Nearest wall vertex to the lane's centre: 1.68
studs (the strip's edge plus the margin is 1.6). Side torii 180 and 270 stay 3.19 and 3.46 from it.

The two side-torii trees stood over the lane (270's trunk about 0.9 from the strip's centre, 90's canopy over it) and were moved
(`clear_of_lane`): each foot is now at least 0.6 + 1 + its canopy reach (9.1, the most a gate tree spreads) from the lane, inside the
plateau rim by that reach, 3 off the hub's paving, outside the wall and 15 off the torii's axis. The 090 tree is now at court-local (67.9, -15.0),
r 69.5, bearing 77.5, hub world (128.95, -27.14), 29.6 from the lane. The 270 tree is at (-65.3, -15.1), r 67.0, bearing 283.0, hub world
(38.33, -124.68), 22.1 from the lane. Both are on the spawn side of their torii; nearest canopy to the lane 16.4.

## Footprint
- Wall ring: centreline **r 63**, 1.3 thick (coping 1.8), stone 2.8 high, red rail top 4.6, lantern piers 5.9 (**the highest part of the wall is 5.91**).
  From the main gate the wall runs straight from its wing ends (+-35.2, -64) to the ring at bearings +-45.
- Walk between the court's coping (r 52) and the wall's inner face (r 62.4): about 10 studs. The court's own banners (r 53.6) stand on it.
- Main gate: 75 wide (platform), 14 deep (its stone lanterns stand to 11.9 in front of its centreline), top of the ridge ornament z 54.6 (roof base 40.4).
- Side torii: 24 wide on the plinth (kasagi 26.8), posts 18 tall, kasagi top z 21.6.
- Bounding box (court-local): x -69.7..73.9, y -76.1..67.0, z 0..54.6 (since the trees moved). Furthest point from the centre: **r 83.0** (the main gate's front corners,
  toward the spawn); r 81.2 without the trees; behind (bearing 180) nothing passes r 67.5.
- Road check for the layout: report.md gives the court's r-56 footprint 28.1 from the nearest road wall, so roads are at r 84.1 or more; the ring
  stays inside r 83.0, but at the main gate's bearing (toward the plateau's interior) only. Re-run the CLEAR check (2 studs) once it is placed.

## Triangles (same in both worlds)
| Object | Tris |
|---|---|
| AltarGate_Main | 4,224 |
| AltarGate_Side090 / 180 / 270 | 1,086 each |
| AltarGates_Wall | 2,292 (2,712 before the lane openings) |
| AltarGates_Sakura (4 trees) | 1,744 |
| **Total** | **11,518** (target under ~12,000) |

As exported for the game (`tools/blender/hub/altar_gates/export_altar_gates.py`: faces no player can see dropped, then piece_export's back-face
copies): AltarGate_Main 4,286, AltarGate_Side 971 (3 copies), AltarGates_Wall 1,790, AltarGates_Sakura 1,456; **10,445 per world placed**
(WRS 4.5 budget 12,000). Hashes W1 / W2: Wall 09f26bbb7e471a7a / a8d32c93a3393a97, Sakura 1431f4fab5602649 / 5f866d7a809b5abd,
Main 06f0fbccde5b62b3 / bd9eb3a3a28edab1, Side 1a9560e548259ac2 / 2c7657a14a5ad797.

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
