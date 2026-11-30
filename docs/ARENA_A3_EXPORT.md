# The Golden King's arena A3: mesh export

Status 2026-11-30: exported and checked offline. Nothing is uploaded and nothing in `src/` is written. The owner's approval
(2026-11-29) covers uploads only after the Studio check with stand-ins is green.

Rules: `docs/BOSS_EVENT_SPEC.md` "The Golden King's arena, A3" (budget 160,000 triangles and 300 placed mesh pieces, 20,000
triangles a mesh, his per-boss late data). Look: pass 3 of `docs/ARENA_REDO_DRAFT.md`, built unchanged from
`tools/blender/arena/build_king_arena_v4.py` (rendition A3).

## How to run

```
blender -b --factory-startup -P tools/blender/arena/king_model_for_arena.py                      # once
blender -b --factory-startup -P tools/blender/arena/export_king_arena_a3.py                      # export (about 12 s)
blender -b --factory-startup -P tools/blender/arena/export_king_arena_a3.py -- --check --holes   # re-import and render
python3 tools/blender/arena/upload_king_arena_a3.py --self-test
python3 tools/blender/arena/upload_king_arena_a3.py                                              # --dry is the default
python3 tools/blender/arena/gen_king_arena_late.py                                               # the game's late table
```

- Export writes `build/arena/king_a3/` (untracked): one `<mesh key>.glb` per unique mesh, `images/<key>.png`, `layout.json`,
  and the same table as `tools/blender/arena/king_a3_layout.json` (tracked; the proposal for the game's table). Two runs give
  the same file.
- `upload_king_arena_a3.py` follows `tools/blender/plaza/upload_pieces.py`: ledger `tools/blender/arena/king_a3_assets.json`
  (106 mesh rows since 2026-11-30: `Asset` is the MeshPart's MeshId, which `Client/BossKingArenaView` loads with
  `CreateMeshPartAsync`; `Model` the uploaded Model id; `Uploaded`; `Reviewed`), `--registry` writes `src/late/BossKingArena/BossKingArenaAssets.luau` without uploading (a child of his late table, so
  the ids stay late data: design doc 7 "Join size"; it was `src/shared/` until 2026-11-30, where the late_data test's
  `arena_ids_not_in_shared` would fail), `--upload` sends the
  meshes (`--images` also the images), an id enters the table only once its ledger row is `Reviewed`, `Asset = 0` is a
  stand-in. 2026-11-30: the 106 meshes were uploaded from Studio (`open_cloud_invoke` under the owner's login, not this
  script's `--upload`), resolved to MeshIds and signed `2026-11-30 rules-auditor`; `--registry` wrote the table. The 12
  images were uploaded the same day as assetType Image (Image_<key> rows; `Asset` is the image id the client sets as
  `TextureContent`), signed `2026-11-30 rules-auditor`.

- `gen_king_arena_late.py` writes `src/late/BossKingArena/init.luau` (tracked, generated, `--check` compares) from the table:
  `Meshes[key] = { Asset = 0, Triangles, Size, StandIn, CastShadow, Texture?, Tint?, DoubleSided?, Mound?, Placed = { CFrame } }`
  (Placed is the box centre, so no `Center`), `Images`, `Primitives`, `Colliders`, `Lights`, `Effects`. It reads each `Asset` from
  the `BossKingArenaAssets` child when that exists, so an upload needs no edit. `Client/BossKingArenaView` places it (stand-in
  Parts while `Asset` is 0). No hashes in the table: its strings are scanned for 6-digit runs as asset ids.

## Counts

| | Export | Limit |
| --- | --- | --- |
| Mesh triangles, placed | 158,664 | 160,000 |
| Placed mesh pieces | 289 | 300 |
| Unique meshes (uploads) | 106 | |
| Largest mesh | `MoundProps_Palette`, 10,262 triangles | 20,000 |
| Palette colours | 34 | 64 |
| Drawn images | 12 | |
| Point lights | 5 | 12 |
| Flames / lamp glows / glints (effects, not meshes) | 56 / 76 / 74 | |

The draft's own count is 158,760 triangles and 269 pieces; the export has 20 more pieces and 96 fewer triangles because:

- a piece is a module cut by what draws it: the palette (vertex colours) or one image. A MeshPart has one texture, so a
  module's "glazed" or "paving" class with two or three images becomes two or three pieces;
- the backdrop (2,933 studs wide, over the 2,048 limit) is cut into 6 meshes (+5); `MoundProps_Palette` is cut in two at
  20,000 corners (+1);
- the ground plane to the horizon (96 triangles, 8,400 studs wide) is not a mesh: it is listed under `Primitives` for the
  builder to lay from Parts (-1 piece, -96 triangles);
- the two bay variants share their masonry mesh (same geometry: one upload, 38 placements);
- the lane re-cut below (+3).

## Lane re-cut (2026-11-30)

The game's test `a3_lanes_clear` judges each placed mesh by its box (corner radii, and the centre's radius less half the
box diagonal) against the lane band (r 110 to 166, 0.3 slack). Eight merged meshes had boxes over the band though no face
was: the inner court (3), the outer court (3) and two backdrop cuts. `fits()` in the export applies the same measure, and a
mesh that fails it is cut into ring sectors (`sweep()`), each in a frame turned to its sector so its box stays on one side:
inner court 11 meshes (palette 6, coins 4, masonry 1), outer court 21 (palette 8, coins 8, masonry 5), backdrop cuts 3 and
4 into 3 and 4. That is 31 more pieces, over the 14 spare, so the bays' frieze strips (4 triangles a bay, 38 placements)
are joined into 10 ring sectors of up to 4 bays (2 uploads; same faces, same picture): 28 fewer. Net 289 pieces, the
triangles unchanged. Every other mesh and placement is as before (positions to 0.0001 studs). The check render and
the one-sided test give the same numbers as before (3.34 of 255; 0.00%).

## The table (`king_a3_layout.json`)

- Frame: studs, Roblox axes (Blender x, z, -y), relative to the arena centre on the deck (the paving's top). A mesh's origin
  is its box centre, as Roblox makes it on import.
- `Meshes`: `Hash`, `Tris`, `Verts` (corners), `Size`, `Center` (in its module's frame), `Colors` (palette names) or
  `Texture` (image key; `Tint`: vertex colours darken the image, the gold hill's three tones), `StandIn` colour,
  `DoubleSided`, `Asset` 0.
- `Placed`: `Name`, `Mesh`, `Pos`, `YawDeg`, `CFrame` (12 numbers as `CFrame.new` takes them), `Size`, `Color` (white: the
  colour is in the mesh), `CastShadow`, `CanCollide`, `CanTouch`, `CanQuery`. All three collision flags are off on every
  piece. `CastShadow` is off for the floor sheets and the backdrop.
- `ImportTurn`: Open Cloud's GLB import turns the geometry 180 degrees about Y (`docs/WORLD2_SPEC.md` "Import turn"). The
  CFrames are the draft's; the builder multiplies a real mesh's CFrame by `CFrame.Angles(0, math.pi, 0)` and a stand-in's not.
- `Colliders`: one floor disc (radius 256, top at the deck), **proposed**; the builder's own deck may stand for it.
- `Primitives`: the ground ring (r 256 to 4,200, 0.5 under the deck, `#C89862`).
- `Lights`, `Sun`, `Effects` (below).

## Lights (5 of 12)

| Name | Position | Colour | Range | Brightness | Draft watts |
| --- | --- | --- | --- | --- | --- |
| KingLight | [8.0344, 69.0, 24.7275] | #FFEFC4 | 60 | 2 | 14000 |
| KingLight1 | [17.3974, 69.0, -19.3218] | #FFEFC4 | 60 | 2 | 14000 |
| KingLight2 | [-25.4318, 69.0, -5.4057] | #FFEFC4 | 60 | 2 | 14000 |
| MoundLight | [8.0344, 62.0, 24.7275] | #FFDA9E | 60 | 3 | 30000 |
| MoundLight1 | [-8.0344, 62.0, -24.7275] | #FFDA9E | 60 | 3 | 30000 |

Range and Brightness are **proposed** (Blender watts do not map to Roblox numbers); tune in Studio. No shadows. The three
King lights stand round him at chest height, the two Mound lights over the mound. `Sun` holds the draft's sun (azimuth 62,
elevation 17 degrees) for the lighting profile.

## Effects (not meshes, not in the budget)

- Halo: radius 30, strength 0.8 idle and 0.16 faded, `#FFD470`, no rays, a camera-facing card centred
  72 studs over the deck and 14 studs behind his centre along the view. A boss effect: off under the Effects toggle and
  Reduced Motion.
- Flames: 56 positions with a size (fire bowls and braziers). Lamps: 76 arcade lamp glows (size 0.35). Glints:
  74 (70 on the mound, 4 on the throne; one emitter each group in game).

## Check

`build/arena/king_a3/reimport_check.jpg`: left the approved `assets/arena_draft/redo/KingArenaV4A3_01_event_cam.jpg`,
right the exported GLBs alone, placed from the table, under the draft's sky, sun, king, runners and camera, with the
table's lights and effects drawn as stand-ins. Mean difference 3.34 of 255; 4.5% of pixels over 24 apart. Looked at: the
stands, towers, mound, lanes, inlays and banners match. Differences seen: the gold lane lines and gold trim are matt (the
draft's metal and self-glow are material settings, not in a vertex-coloured mesh), and the draft's soft light and dark
mottle on stone, paving and coins is not exported.

`--holes` renders five views one-sided as Roblox draws (meshes marked `DoubleSided` both-sided) against both sides drawn:
0.00% of pixels differ in all five (event camera, wide, gate, mound, half lap). The first run found the 70 sand drifts
wound downward; level floor sheets are now turned face up on export.

## Not done, and open points for the owner or the builder

1. No upload, no Studio check, no `src/` table. The import turn, vertex colour and `DoubleSided` behaviour are untested in
   Studio for these meshes.
2. `DoubleSided` is set on 84 of 106 meshes: any mesh with an open edge (cloth, cards, builder faces). It is conservative and costs
   overdraw, not triangles (reversed copies would not fit the 1,336 spare triangles). **Proposed.**
3. The ground ring as Parts is outside the 300-piece count as the spec words it ("each placed MeshPart"). Owner's call if
   those Parts should count.
4. 12 images, where the spec names 9: the 3 more are the crowd card and the two lane inlays (medallion, start band; saved
   with the 30% mix baked in). The sky image is not exported here.
5. Image upload in `upload_king_arena_a3.py` (`assetType` "Image") has never been run from this repo.
6. Gold's metal look, the gold self-glow (0.16 / 0.08 / 0.02) and the mottle need a decision: material settings per piece
   in the builder, or left flat.
7. Light Range and Brightness, the floor collider and `CastShadow` choices are proposed.
8. (2026-11-30, found by `BossKingTests` `a3_lanes_clear`) Eight mesh boxes cross the lane band (r 110 to 166) above 0.3 studs,
   though no vertex does: `InnerCourt_Palette`, `_Coins`, `_Masonry` (geometry r 77 to 102.5, boxes about 183 wide round the
   centre), `OuterCourt_Palette`, `_Coins`, `_Masonry` (geometry r 222 to 245, boxes about 470 wide) and `Backdrop_Palette3`,
   `_Palette4`. The tests judge a piece by its box (a ring-shaped mesh fails; cut meshes over the stands in sectors), and a
   stand-in Part of such a box would bury the lanes. The export must cut them per ruin group or sector, within the 14 spare
   pieces (one image a piece: for example the courts' groups with palette only, the backdrop in more sectors).

## Dry-run upload list (2026-11-30)

`python3 tools/blender/arena/upload_king_arena_a3.py`: 106 meshes and 12 images, 5,012,315 bytes; nothing sent, nothing written.

| Mesh | Triangles | Placed | Total | Drawn with | Double sided | Bytes | Hash |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `Bay1_Palette` | 2271 | 19 | 43149 | palette | yes | 157556 | `576a95ff1cb6195c` |
| `Bay0_Palette` | 2048 | 19 | 38912 | palette | yes | 143764 | `e2045636a54e3bd8` |
| `MoundProps_Palette` | 10262 | 1 | 10262 | palette | yes | 702636 | `f0d0e990806b9b30` |
| `Banner_Palette` | 818 | 10 | 8180 | palette | yes | 57348 | `884529405f127d05` |
| `Bay0_Masonry` | 186 | 38 | 7068 | masonry | yes | 17056 | `7dfefba2e528cd3a` |
| `RoyalBox_Palette` | 5633 | 1 | 5633 | palette | yes | 390460 | `c5aca249b1cef4c4` |
| `Gate_Palette` | 3479 | 1 | 3479 | palette | yes | 242476 | `c8a954b3e2520775` |
| `Portal_Palette` | 1354 | 2 | 2708 | palette | yes | 95540 | `3db3b54250ac9ed2` |
| `Brazier_Palette` | 150 | 16 | 2400 | palette | yes | 11204 | `833de134ec8d9051` |
| `FloorInlay_Palette` | 2080 | 1 | 2080 | palette | no | 147632 | `6006e7d427d42beb` |
| `Floor_LaneA` | 2016 | 1 | 2016 | laneA | no | 142056 | `0166d84e425ea352` |
| `Pylon_Palette` | 490 | 4 | 1960 | palette | yes | 35212 | `b591647834ea0c21` |
| `MoundStone_Palette` | 1836 | 1 | 1836 | palette | no | 125736 | `c076ba37ac27697d` |
| `MoundProps_Palette2` | 1756 | 1 | 1756 | palette | yes | 112712 | `cb264a9114780727` |
| `Lion_Palette` | 1754 | 1 | 1754 | palette | yes | 123316 | `5a6853186792f2c5` |
| `Lion2_Palette` | 1754 | 1 | 1754 | palette | yes | 123316 | `11a79f7566a872c6` |
| `MoundGold_Coins` | 1624 | 1 | 1624 | coins | yes | 205824 | `8b8bcce325a075d6` |
| `Floor_LaneB` | 1440 | 1 | 1440 | laneB | no | 101736 | `df5558509deaf318` |
| `Awning_Palette` | 139 | 9 | 1251 | palette | yes | 10992 | `84c03c0012e23d31` |
| `Floor_Palette` | 1152 | 1 | 1152 | palette | no | 81692 | `e8fbee6c66d0b0b0` |
| `InnerCourt_Palette_A` | 1056 | 1 | 1056 | palette | yes | 69604 | `ce75f06ad2b8f3a0` |
| `InnerCourt_Palette_D` | 1036 | 1 | 1036 | palette | yes | 68320 | `36ade62b87f091e4` |
| `RoyalTower_Palette` | 929 | 1 | 929 | palette | yes | 66092 | `45c68ae9d5ae0d99` |
| `InnerCourt_Palette_E` | 892 | 1 | 892 | palette | yes | 57864 | `d2540d2e192d75ce` |
| `InnerCourt_Palette_B` | 862 | 1 | 862 | palette | yes | 55896 | `4c2898b9c9a7bbc2` |
| `SideTower_Palette` | 409 | 2 | 818 | palette | yes | 29708 | `374303f155043ecc` |
| `OuterCourt_Palette_A` | 694 | 1 | 694 | palette | yes | 47332 | `877c23ccdf3752a2` |
| `OuterCourt_Palette_E` | 694 | 1 | 694 | palette | yes | 47332 | `3c88c9eb8066a4d2` |
| `InnerCourt_Palette_C` | 666 | 1 | 666 | palette | yes | 45248 | `7356e397f5408099` |
| `InnerCourt_Palette_F` | 656 | 1 | 656 | palette | yes | 44548 | `1255410b575cc563` |
| `Floor_Meander` | 576 | 1 | 576 | meander | no | 41256 | `7234f0b5fc8ca360` |
| `Stair_Palette` | 280 | 2 | 560 | palette | yes | 20580 | `392938fd5147a826` |
| `Bay1_Crowd` | 28 | 19 | 532 | crowd | yes | 2944 | `8aeadfd2bb91d786` |
| `Bay0_Crowd` | 26 | 19 | 494 | crowd | yes | 2804 | `7c7b89d10e8d765a` |
| `LaneInlay_Palette` | 490 | 1 | 490 | palette | no | 51000 | `1e9b3b2e7b2de813` |
| `OuterCourt_Palette_B` | 404 | 1 | 404 | palette | yes | 27792 | `76af0ede92716844` |
| `OuterCourt_Palette_D` | 404 | 1 | 404 | palette | yes | 27796 | `a6a4559050824958` |
| `OuterCourt_Palette_G` | 404 | 1 | 404 | palette | yes | 27792 | `3903f4446f9e301c` |
| `MoundProps_Coins` | 339 | 1 | 339 | coins | yes | 26844 | `63da94237ad3ad5e` |
| `Backdrop_Palette6` | 326 | 1 | 326 | palette | yes | 23864 | `a8542837ddea79f5` |
| `Backdrop_Palette2` | 308 | 1 | 308 | palette | yes | 22600 | `eded2316579db961` |
| `OuterCourt_Palette_C` | 290 | 1 | 290 | palette | yes | 20580 | `0927fd10e948864a` |
| `OuterCourt_Palette_F` | 290 | 1 | 290 | palette | yes | 20584 | `b3f1746a605a6af2` |
| `OuterCourt_Palette_H` | 290 | 1 | 290 | palette | yes | 20580 | `db4fc7deb76b8ad7` |
| `Floor_Frieze` | 288 | 1 | 288 | frieze | no | 21088 | `cfc2792033a71719` |
| `Floor_Pave` | 240 | 1 | 240 | pave | no | 19300 | `70873fd3ba0300b7` |
| `Backdrop_Palette4_C` | 238 | 1 | 238 | palette | yes | 17680 | `388b06422d494df0` |
| `Backdrop_Palette5` | 216 | 1 | 216 | palette | yes | 16164 | `fe006cce80f0c1d8` |
| `Backdrop_Palette` | 200 | 1 | 200 | palette | yes | 15040 | `02da08cb3e9a2f60` |
| `Backdrop_Palette3_B` | 172 | 1 | 172 | palette | yes | 13084 | `9b072592c7399a5f` |
| `MoundStone_Masonry` | 168 | 1 | 168 | masonry | no | 11168 | `d4cd9f74c833d956` |
| `Banner_BannerTex` | 16 | 10 | 160 | bannerTex | yes | 2068 | `cbf6f6ad744b2b26` |
| `Portal_Masonry` | 74 | 2 | 148 | masonry | yes | 7452 | `23253ba7e24cb2cc` |
| `Pylon_Masonry` | 36 | 4 | 144 | masonry | no | 3440 | `914ba47c79f44083` |
| `Bay_Frieze_01` | 16 | 9 | 144 | frieze | yes | 2100 | `def64a006b558d75` |
| `Backdrop_Palette4_B` | 126 | 1 | 126 | palette | yes | 9836 | `2b03c70ae06dc703` |
| `LaneInlay_Medal` | 112 | 1 | 112 | medal | no | 8832 | `d4005a5f16ea5e0e` |
| `Gate_Glazed` | 110 | 1 | 110 | glazed | yes | 10156 | `07e493c6d1aa2aab` |
| `InnerCourt_Coins_A` | 91 | 1 | 91 | coins | yes | 8588 | `80c7ad8296004ea7` |
| `InnerCourt_Coins_B` | 91 | 1 | 91 | coins | yes | 8584 | `8106aef8021c9a2a` |
| `InnerCourt_Coins_C` | 91 | 1 | 91 | coins | yes | 8584 | `ab6954027d8c4349` |
| `InnerCourt_Coins_D` | 91 | 1 | 91 | coins | yes | 8584 | `144ba268cae6dc72` |
| `OuterCourt_Coins_A` | 91 | 1 | 91 | coins | yes | 8580 | `f660c24a11514ae2` |
| `OuterCourt_Coins_E` | 91 | 1 | 91 | coins | yes | 8580 | `b8e73f7e8efdd367` |
| `InnerCourt_Masonry_A` | 80 | 1 | 80 | masonry | yes | 6628 | `442beaac03937408` |
| `Backdrop_Palette3_A` | 74 | 1 | 74 | palette | yes | 6224 | `0a99b3a95ac520a7` |
| `Backdrop_Palette4_A` | 74 | 1 | 74 | palette | yes | 6228 | `18657bcbe1753ef4` |
| `OuterCourt_Coins_C` | 59 | 1 | 59 | coins | yes | 5384 | `367e7fd5d6d8eef3` |
| `OuterCourt_Coins_F` | 59 | 1 | 59 | coins | yes | 5384 | `38581d499919ec84` |
| `OuterCourt_Coins_H` | 59 | 1 | 59 | coins | yes | 5384 | `662670cb47b564fa` |
| `RoyalBox_Masonry` | 54 | 1 | 54 | masonry | yes | 4712 | `0de84afa808e5441` |
| `Pylon_BannerTex` | 12 | 4 | 48 | bannerTex | yes | 1784 | `9ba31ed3f4d3b5d8` |
| `Pylon_Glazed` | 12 | 4 | 48 | glazed | no | 1784 | `2f71bbf1acb33f57` |
| `RoyalBox_Coins` | 45 | 1 | 45 | coins | yes | 5612 | `5c51ceefadac1dfb` |
| `Stair_Masonry` | 20 | 2 | 40 | masonry | yes | 2360 | `2a4b9f842b4df505` |
| `RoyalTower_Glazed` | 36 | 1 | 36 | glazed | no | 3460 | `e3ff0e6242704344` |
| `RoyalTower_Masonry` | 36 | 1 | 36 | masonry | no | 3448 | `e54ab2212e0c9bfc` |
| `OuterCourt_Coins_B` | 32 | 1 | 32 | coins | yes | 4224 | `143e7b98a1abe3b1` |
| `OuterCourt_Coins_D` | 32 | 1 | 32 | coins | yes | 4224 | `cee841d6fd78d1ec` |
| `OuterCourt_Coins_G` | 32 | 1 | 32 | coins | yes | 4224 | `1d175d9ba121de00` |
| `RoyalTower_BannerTex` | 30 | 1 | 30 | bannerTex | yes | 3060 | `e32182f8eac7164a` |
| `Backdrop_Palette3_C` | 26 | 1 | 26 | palette | yes | 2856 | `c7b5bcc60c931711` |
| `Gate_Masonry` | 24 | 1 | 24 | masonry | no | 2596 | `4e6896195e10c8d7` |
| `SideTower_BannerTex` | 12 | 2 | 24 | bannerTex | yes | 1792 | `d88d88a23ec5cc32` |
| `SideTower_Glazed` | 12 | 2 | 24 | glazed | no | 1764 | `fa54a5ac95cbe675` |
| `SideTower_Masonry` | 12 | 2 | 24 | masonry | no | 1760 | `f0f2bcf8933db99b` |
| `Pylon_Frieze` | 6 | 4 | 24 | frieze | yes | 1360 | `e275bc4cb587b5a8` |
| `OuterCourt_Masonry_A` | 20 | 1 | 20 | masonry | yes | 2372 | `10c7c5d4581bfa4a` |
| `OuterCourt_Masonry_B` | 20 | 1 | 20 | masonry | yes | 2340 | `7cf61cea42ae7c20` |
| `OuterCourt_Masonry_C` | 20 | 1 | 20 | masonry | yes | 2356 | `bcb994160e7f49c6` |
| `OuterCourt_Masonry_D` | 20 | 1 | 20 | masonry | yes | 2324 | `b03cd89262d141f8` |
| `OuterCourt_Masonry_E` | 20 | 1 | 20 | masonry | yes | 2372 | `709084324617cf5d` |
| `RoyalBox_Frieze` | 18 | 1 | 18 | frieze | yes | 2272 | `b998c7f57ebafb55` |
| `Backdrop_Palette4_D` | 16 | 1 | 16 | palette | yes | 2156 | `eeb2ef0c06bfdb41` |
| `LaneInlay_StartBand` | 14 | 1 | 14 | startBand | no | 1964 | `1b2d9379d871150c` |
| `Gate_Frieze` | 14 | 1 | 14 | frieze | yes | 1980 | `08ef67a270d33a19` |
| `Lion_Masonry` | 12 | 1 | 12 | masonry | no | 1820 | `fcdb991fff05f504` |
| `Lion2_Masonry` | 12 | 1 | 12 | masonry | no | 1820 | `c56a5cd2b6c5ef2b` |
| `RoyalBox_BannerTex` | 12 | 1 | 12 | bannerTex | yes | 1816 | `4af84ac4e7cbcb44` |
| `Lion_Frieze` | 8 | 1 | 8 | frieze | yes | 1564 | `c71728f941a97a25` |
| `Lion2_Frieze` | 8 | 1 | 8 | frieze | yes | 1564 | `b23ad23d13ed31f2` |
| `RoyalTower_Frieze` | 8 | 1 | 8 | frieze | yes | 1484 | `2b9452874ae6c2b9` |
| `SideTower_Frieze` | 4 | 2 | 8 | frieze | yes | 1220 | `09d624841f4fe70e` |
| `Bay_Frieze_10` | 8 | 1 | 8 | frieze | yes | 1536 | `79c6b719bfb19441` |
| `Portal_Frieze` | 2 | 2 | 4 | frieze | yes | 1104 | `c111f3eb04c37ebe` |
| `RoyalBox_Pave` | 2 | 1 | 2 | pave | no | 1044 | `b642ea16b1201e3a` |

| Image | Size | Mapping | Bytes | Hash |
| --- | --- | --- | --- | --- |
| `bannerTex` | 192x480 | mesh UVs | 8057 | `19eb85835de3844d` |
| `coins` | 192x192 | 8 studs a repeat | 14747 | `47850d8953dde779` |
| `crowd` | 512x57 | mesh UVs | 4392 | `ac8ece67ba735119` |
| `frieze` | 320x48 | mesh UVs | 1567 | `8a894dae1216eb2e` |
| `glazed` | 256x256 | 16 studs a repeat | 6672 | `05756d77030e6a54` |
| `laneA` | 256x128 | mesh UVs | 53399 | `17fe8e39dac08ba9` |
| `laneB` | 256x128 | mesh UVs | 51352 | `abc337d43763aeab` |
| `masonry` | 512x512 | 32 studs a repeat | 376462 | `fc3c2ea314882250` |
| `meander` | 192x160 | mesh UVs | 1587 | `e00743710a9fea60` |
| `medal` | 160x160 | mesh UVs | 35174 | `31671c6d5c7272a6` |
| `pave` | 384x384 | 32 studs a repeat | 227082 | `df33bff6eedbbc79` |
| `startBand` | 128x80 | mesh UVs | 4332 | `c3ebea7c25d2dc05` |
