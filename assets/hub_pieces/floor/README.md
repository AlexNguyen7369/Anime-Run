# Sakura Dojo Hub: plateau floor (stone brick paving)

Design doc 4.43 "Sakura Dojo Hub" item 7 "Floor" (owner 2026-11-30: "are you able to change the flooring of the lobby
into brick tiles like what it shows in the reference photo with evident divider"); WORLD_REDESIGN_SPEC 4.5. Tile size,
texture and band layout are **proposed**. Owner review only: nothing exported or uploaded.

Scripts: `tools/blender/hub/floor/floor_kit.py` (textures, concentric UVs, bands, the draft's band layout) and
`tools/blender/hub/floor/build_floor.py` (review renders). The layout draft (`tools/blender/plaza/draft_sakura_hub.py`)
calls the kit right after it builds `H_Floor`.

    blender -b --factory-startup -P tools/blender/hub/floor/build_floor.py -- [--force-textures] [closeup mid top w2 sheet]

## Textures

| File | Size | Covers | Content |
|---|---|---|---|
| `floor_tile_w1.png` | 1024 x 1024 | 16 x 16 studs (64 px/stud) | running-bond bricks 4 x 2 studs (4 per row, 8 rows, odd rows offset half a brick), warm pink-beige #D9B3A8 to #C79A92, 12% lighter accent bricks, grout #86605C |
| `floor_tile_w2.png` | 1024 x 1024 | 16 x 16 studs | same layout, dusk mauve stone #C8B2C4 to #B09BB2, faint cyan-blue grout #4A5A6C |
| `floor_band_w1.png` | 1024 x 256 | 8 x 2 studs (128 px/stud) | kerb blocks 2 x 2 studs, lighter cream stone #ECD6C9 to #DCC0B2 |
| `floor_band_w2.png` | 1024 x 256 | 8 x 2 studs | kerb blocks, light mauve #DCCDDB to #C8B6CA |

All four tile seamlessly. Joints 0.2 stud wide, darker; per-brick colour and slight hue variation; a 0.16-stud rounded,
shaded bevel on each brick's edge; two octaves of tileable noise plus speckle on the stone. Generated with numpy inside
Blender and written through Blender's image API (no PIL). `floor_textures.jpg` shows all four.

## Roblox mapping (proposed)

- **Recommended: MeshPart floor with concentric UVs.** The paving is one mesh (or a few, each under 20,000 tris) of ring
  wedges, `TextureID` = `floor_tile_w1.png` (World 2: `_w2`). UVs: U runs round the spawn (one unit = one 16-stud
  tile), V runs outward (r / 16). Each 8-stud ring has a whole number of tiles round the circle, `round(2 pi r_mid / 16)`,
  so it wraps without a seam, and the change between rings falls on a grout line (8 studs = 4 brick rows). Roblox repeats
  MeshPart UVs outside 0 to 1, so no extra setup is needed. Collision stays on the plain floor stand-in Parts underneath
  (the MeshPart is CanCollide off), as WRS 4.5 "ring paving plus collision stand-ins" already says.
- **Fallback: a `Texture` instance** on the Top face of the floor stand-in Parts, `StudsPerTileU = 16`,
  `StudsPerTileV = 16`, `Color3` white. That gives straight running bond (no rings); the bands below still draw the rings.
- Bands are MeshParts with `TextureID` = `floor_band_w<n>.png` (U = arc length / 8 studs, V = 0 to 1 across the band).
- No normal map is used in the renders, so they match what a Texture/TextureID shows; a SurfaceAppearance normal map from
  the same generator is possible later if the joints need more depth.

## Bands (raised stone kerbs)

2 studs wide, 0.2 high over the floor (walkable without a step), 0.25 chamfer each side: 6 tris per segment. Segments
under a piece's footprint, the carpet, the court stairs, the Race Start gap and the mossy bank are dropped.

| Band | Where (layout draft) | Tris |
|---|---|---|
| Spawn ring | r 27, just outside the terrace's lowest step (r 26), 36 segments, open at the carpet | 198 |
| Inner ring | r 64 round the spawn (the reference's inner ring, just past the sakura islands), 56 segments | 270 |
| Altar court rim | r 57 round the court centre, outside its gold coping, open at the 50-wide stairs | 246 |
| Carpet edges | both sides, 8 off the centre line, 27 to 94 ahead (the lanterns stand on them) | 12 |
| Plateau rim | 1.2 inside the edge under the railing, one segment per 4 degrees | 384 |
| **Total** | | **1,110** (budget ~1,500) |

The review patch in `build_floor.py` (spawn ring, inner ring, carpet edges, a rim arc) is 708 tris.

## Renders

- `floor_closeup_w1.jpg`: eye at a 5-stud player's head height, the capsule on the paving, joints and the carpet-edge band.
- `floor_mid_w1.jpg`: mid shot by the spawn terrace and its band, rings running out round the centre.
- `floor_top_w1.jpg`: orthographic top-down patch, 40 studs across: spawn band, carpet bands, concentric courses.
- `floor_closeup_w2.jpg`: World 2 dusk variant, same view.
- Layout draft re-rendered with the paving and bands (`assets/hub_draft/`): `w1_top`, `w1_overview`, `w1_join`,
  `w1_refview`, `w1_vs_reference`, `w2_overview`.

## From the reference vs my choice

- Reference: warm pink-beige stone, courses laid in rings round the centre, clearly visible darker joints, lighter
  border bands round the spawn circle and the inner plaza ring.
- My choice: 4 x 2 running-bond bricks (the reference reads as small oblong setts), 16-stud texture repeat, 8-stud rings,
  0.2-stud joints, band radii and widths, cream kerb stone, W2 colours.

## Owner decisions (2026-11-30)

Approved: 4 x 2 running bond, rings over the whole plateau, no radial seams (questions 1 to 4 below are settled), and F5:
the spawn terrace steps get the same paving.

## Paved spawn terrace (HubTerrace)

`floor_kit.terrace_faces()`, exported by `export_floor.py` as `HubTerrace.glb` beside `HubFloor.glb` (both worlds share the
mesh). Steps from `SpawnArea.TERRACE` {26, 20, 14}, 0.8 each, tops y 1.8 / 2.6 / 3.4. `Paving` (384 tris): the step tops,
0.05 over each stand-in top, 64 quads per ring, a whole number of 16-stud tiles per step (U), V = r / 16; the top step is
paved from r 9.5 out, so the spawn disc and its neon rim (r 9.0-9.5) stay as they are. `Risers` (384 tris): 0.05 outside
each stand-in step side, from the level below (1.05 = HubFloor lifted) up to the paving, kerb texture with whole 8-stud
repeats round each step. Render: `floor_terrace_w1.jpg`, `floor_terrace_w2.jpg`.

## Open questions for the owner

1. Brick shape: oblong 4 x 2 running bond (as rendered) or square 3 x 3 tiles?
2. Brick size: 4 x 2 studs reads well at player height and still shows joints from the overview; smaller (3 x 1.5) is
   closer to the reference's look from high up but blurs to plain colour from the Race Start camera.
3. Rings over the whole plateau (as rendered, as in the reference) or rings near the spawn only and straight courses
   further out (simpler: Texture instances on Parts)?
4. Spoke seams (radial kerb lines from the spawn ring, as in some reference spots): left out for now; add 8 of them
   (about 400 tris) if wanted.
5. Spawn terrace steps: still flat stone in the draft; pave them with the same texture (concentric) or keep plain?
