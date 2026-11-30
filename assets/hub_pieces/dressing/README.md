# Sakura Dojo Hub: dressing kit (owner review round)

Design doc 4.43 "Sakura Dojo Hub" items 7 and 9 (many sakura, lanterns, low red railing, waterfalls; owner 2026-11-30: "a lot
more small bushes of sakura" and more decoration: flower beds, rocks, lanterns, banners, ridge torii, pools);
WORLD_REDESIGN_SPEC 4.5. Renders only: nothing is exported or uploaded. Scripts: `tools/blender/hub/dressing/`
(`dressing_kit.py` the pieces, `hubkit.py` the shared palette, mesh helpers and review stage, `render_dressing.py` the renders).

```
blender -b --factory-startup -P tools/blender/hub/dressing/render_dressing.py -- pieces catalogue vignette   # all renders + stats.json
blender -b --factory-startup -P tools/blender/hub/dressing/render_dressing.py -- stats                       # numbers only
blender -b --factory-startup -P tools/blender/hub/dressing/render_dressing.py -- SakuraBushA                  # one piece
```

Each piece is one reusable mesh in its own frame (1 unit = 1 stud, x right, -y front, z up, foot at z 0), meant to be
placed many times as copies. Meshes are `build_plaza.M` (flat colour per face), so `tools/blender/plaza/piece_export.run()`
can export them later as `Body` plus `Glow_<name>` parts.

## Pieces

| Piece | Size W x D x H (studs) | Tris | Colours | Glow | Fx locators |
|---|---|---|---|---|---|
| SakuraTreeA (classic) | 13.8 x 13.5 x 14.3 | 896 | 6 | | |
| SakuraTreeB (small, round) | 10.3 x 10.6 x 10.8 | 736 | 6 | | |
| SakuraTreeC (big, broad) | 16.6 x 17.1 x 17.2 | 992 | 6 | | |
| SakuraBushA (single) | 2.6 x 2.7 x 2.2 | 320 | 5 | | |
| SakuraBushB (double) | 4.0 x 2.8 x 2.4 | 400 | 5 | | |
| SakuraBushC (low clump) | 5.4 x 3.1 x 2.6 | 560 | 5 | | |
| SakuraBushFar (one puff, outer ring and woods) | 3.0 x 3.1 x 2.4 | 100 | 5 | | |
| FlowerBed | 8.6 x 4.5 x 1.6 | 460 | 8 | | |
| StoneLanternA (tall kasuga) | 4.2 x 3.7 x 7.4 | 296 | 4 | Glow_h_lamp | |
| StoneLanternB (low snow-viewing) | 4.6 x 4.6 x 4.4 | 204 | 3 | Glow_h_lamp | |
| LampPost | 1.8 x 1.8 x 9.9 | 144 | 5 | Glow_h_lamp | |
| RailingSegment (8 long) | 8.0 x 0.6 x 2.7 | 60 | 3 | | |
| RailingPost | 1.0 x 1.0 x 3.5 | 46 | 4 | | |
| CrystalClusterL (lavender) | 4.0 x 3.9 x 4.9 | 212 | 6 | Glow_h_cryl | |
| CrystalClusterI (ice blue) | 4.3 x 3.8 x 5.9 | 234 | 6 | Glow_h_cryi | |
| KomainuL (mouth open, paw on ball) | 3.4 x 4.8 x 5.9 | 520 | 9 | | |
| KomainuR (mirror, mouth shut) | 3.4 x 4.8 x 5.9 | 428 | 8 | | |
| CrestBanner | 3.6 x 1.2 x 11.0 | 332 | 6 | | |
| RidgeTorii | 11.2 x 1.7 x 9.6 | 180 | 3 | | |
| RockSetA (one boulder) | 4.2 x 3.7 x 2.6 | 80 | 3 | | |
| RockSetB (pair) | 5.3 x 3.2 x 2.7 | 160 | 4 | | |
| RockSetC (three) | 6.7 x 4.2 x 3.7 | 240 | 4 | | |
| LilyPool | 10.0 x 10.0 x 0.8 | 452 | 10 | | Fx_Ripple |
| WaterfallStrip | 7.0 x 5.0 x 17.1 | 520 | 4 | | Fx_Mist, Fx_Spray, Fx_Flow |
| **Total** | | **8,572** of 9,000 (proposed) | 39 in the kit palette (<= 64) | | |

- Moving parts: none (every piece is static). Fx (client, off under REDUCED EFFECTS): `Fx_Ripple` slow ripples and
  drifting petals on the pool; `Fx_Mist` mist at the waterfall's foot, `Fx_Spray` sparkle at its lip, `Fx_Flow` the
  strip's flow (a scrolling texture or tint cycle; the mesh is static). White translucent motes in the renders are
  stand-ins.
- Lantern glow is a Glow part; the renders add a soft point light per lantern; in game PlazaLook's `LampLight` can do the same.
- World 2 (Rift Shrine): same meshes and body colours; dusk light; lantern glow warmer and stronger. The kit has no neon,
  so nothing turns cyan here (the gates' neon does).
- Railing: segment and post are separate so the rim can be laid out at any length (posts every 8 studs). The gate
  terraces build their own railings in-mesh with the same look.

## Renders
- Per piece, `<Key>/`: `<Key>_hero` (3/4 front), `<Key>_side`, `<Key>_scale` (5-stud capsule), `<Key>_turntable`
  (4 angles), `<Key>_w2_hero` (World 2).
- `catalogue_w1.jpg`, `catalogue_w2.jpg`: every piece at one common scale (orthographic), with its name and size.
- `vignette_w1.jpg`, `vignette_w2.jpg`: a carpet edge dressed for density: lanterns every 16 studs with a bush at
  each foot, two trees, two flower beds, rocks, a lamp post, a banner and 26 small bushes in clusters of two to four.
- `stats.json`: every number above.

## From the reference vs our choice
- Reference: puffy pink sakura trees, small round pink bushes, flower beds, glowing stone lanterns, red lamp posts, low
  red railings, lavender and ice-blue crystals, komainu by the boss stairs, red crest banners, ridge torii, rocks,
  lily-pad pools, waterfalls.
- Ours: the three tree and bush shapes, two lantern types (tall and low), a green skirt under each bush, the flower
  colours, rock moss tops, a separate mirrored komainu (Roblox cannot mirror a mesh), the waterfall's stripe pattern.

## Owner answers (2026-11-30, review approved with the recommended answers)
- D1 smooth shading: tree canopies and all bushes carry smooth corner normals (`hubkit.puff(..., smooth=True)` keeps them in
  `m.cn`; `hubkit.build()` applies them in the renders). Body colours stay flat per face. Export: `piece_export.py` is not
  edited; the change it needs is `piece_export_smooth.patch` here (export_mesh keeps `m.cn` normals as custom split normals;
  every other face stays flat). It applies cleanly (`git apply --check`) and was tried on a scratch copy: the GLB of
  SakuraBushFar and SakuraTreeA carries NORMAL. Apply it when the hub pieces are exported.
- D2 lantern stone: a warmer grey (`h_lstone` #B3A79D, `h_lstone2` #988B81, `h_lstone3` #CBC0B5) on both stone lanterns.
- D3: `SakuraBushFar` added (one puff and a low green skirt, 100 tris) for the outer ring; bushes A to C stay for paths and stalls.
- Komainu accepted (gates set G5).
