# Big Raga's sky arena, rendition B: mesh export

Status 2026-11-30: exported and checked offline; built in game from the late table (offline tests only). 2026-11-30: all 109
meshes and 3 images uploaded under the owner's login (Studio `open_cloud_invoke`, not this script's `--upload`), all Approved;
meshes resolved to MeshIds (sizes within 1%), all signed `2026-11-30 rules-auditor`; `--registry` (then `stylua`) wrote the table.

Owner 2026-11-30: "raga B, pylons, sunset profile yes, budget yes, rail 1.2 yes, CastShadow off yes". Look: rendition B "Last
light", pass 3 of `docs/ARENA_REDO_RAGA_DRAFT.md`, built unchanged from `tools/blender/arena/build_raga_arena_v4.py` (on
`_v3`, on `_v2`). Not yet written into `docs/BOSS_EVENT_SPEC.md` or the design doc: that is the owner's rule text to add.

## How to run

```
blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v2_model.py                 # once
blender -b --factory-startup -P tools/blender/arena/export_raga_arena_b.py                       # export (about 15 s)
blender -b --factory-startup -P tools/blender/arena/export_raga_arena_b.py -- --check --holes    # re-import and render
python3 tools/blender/arena/upload_raga_arena_b.py --self-test
python3 tools/blender/arena/upload_raga_arena_b.py                                               # --dry is the default
python3 tools/blender/arena/gen_raga_arena_late.py                                               # the game's late table
```

- `gen_raga_arena_late.py` (2026-11-30) writes `src/late/BossRagaArena/init.luau` (tracked, generated, `--check` compares) from the
  table: `Meshes[key] = { Asset = 0, Triangles, Size, StandIn, CastShadow, Module, Kind, Texture?, Glow?, DoubleSided?, Puffs?,
  BandEdge?, Extents?, Placed = { CFrame } }` (Placed is the box centre, so no `Center`), `Images`, `Primitives`, `FarPuffs`,
  `Colliders`, `Lights`, `LightPool`, `Lighting = { Phase1, Phase2 }` (Roblox values, **proposed**) and `Effects`. It reads each
  `Asset` from the `BossRagaArenaAssets` child when that exists, so an upload needs no edit. No hashes, no 6-digit runs.
  `--measure` re-reads the GLBs into `tools/blender/arena/raga_b_measured.json` (tracked): the BandEdge rows' vertex extents per
  placement (kerb r 542 to 550.003, 2.7 high; rail r 630 to 633, 1.45 high) and each cloud mesh's puffs (its connected pieces;
  `CloudLake` 90, though buried faces split one puff, so 91 pieces). The generator asserts the puffs add up to the export's 455.
- `Client/BossRagaArenaView` places it (`Client/BossArenaView` calls it in place of the primitive build): stand-in Parts while
  `Asset` is 0; a BandEdge row with no mesh gets one straight block a sector, wholly inside r 550 (kerb) or outside r 630 (rail);
  ring-shaped stand-ins spanning the axis are see-through; the far puffs and the cloud sea are sphere-mesh Parts within 2,048 studs
  (the sea's discs drawn wider by the mesh scale); the deck collider is 48 invisible blocks; lights, flames, falls and mist sit in
  `RagaArenaFx` beside `RagaArena`, the 12 lights pooled to the fires nearest the camera.
- Lighting: Phase 1 is `Shared/BiomeEnvironment`'s arena profile for him, with the descriptor's values (ClockTime 17.7, **proposed**:
  the Golden King's Studio-tuned low sun, since Roblox's sun is not the draft's 9.5 degrees by date). Phase 2: `Client/BossVfx`'s
  `BossPhase2Tone` takes `Phase2.Grade` (#CBCEFF, brightness -0.08; the scream keeps -0.22), and `Client/BiomeEnvironment` the
  ambient (#303188), air (#959EE7) and sun (#CBCEFF, half brightness) while `BossEventStage` is 2. Leaving the arena zone restores
  the plaza's profile as before. Not built: the rise beam (his rise effects stay `BossVfx`'s), the seal's Phase 2 glow x 4, the sky
  image, `DoubleSided` (an import setting).

- Export writes `build/arena/raga_b/` (untracked): one `<mesh key>.glb` per unique mesh, `images/<key>.png`, `layout.json`,
  and the same table as `tools/blender/arena/raga_b_layout.json` (tracked; the proposal for the game's table). Two runs give
  the same file (compared).
- `upload_raga_arena_b.py`: ledger `tools/blender/arena/raga_b_assets.json`; `--registry` writes
  `src/late/BossRagaArena/BossRagaArenaAssets.luau`, a child module of his arena's late table, never `src/shared` (design
  doc 7 "Join size": ids do not reach a client at join); `--upload` sends the meshes (`--images` also the images); an id
  enters the table only once its ledger row is `Reviewed`; `Asset = 0` is a stand-in. It checks the budgets, the 1.2 rail, no shadow from landmarks, pylons and islands, and no red in Phase 2.

## Counts

| | Export | Limit |
| --- | --- | --- |
| Mesh triangles, placed (clouds apart, as the draft counts) | 88,230 | 100,000 |
| Placed pieces, clouds included | 176 (119 + 57 cloud) | 200 |
| Unique meshes (uploads) | 109 | |
| Largest mesh | `CloudLake`, 15,810 triangles | 20,000 |
| Cloud puffs | 455 (379 in 57 meshes, 76 far, not meshes) | 580 |
| Cloud triangles | 57,311 | 60,000 (**proposed**, mine) |
| Palette colours | 21 | 64 |
| Drawn images | 3 | |
| Point lights | 12, pooled | 12 |
| Flames / cloud falls / mist puffs (effects, not meshes) | 56 / 27 / 26 | |

The mesh triangles equal the draft's own count (88,230). The draft counts 162 pieces; the export has 119 because:

- the ring (deck, its detail sectors, the kerb relief) is cut by zone, not by module: 4 whole sheets under the band's slack
  (lane A, lane B, camera-zone paving, and everything of the palette at or under the deck: lines, inlays, hull, ribs), then
  16 sectors each of inner kerb, outer rail, terrace (palette) and terrace paving;
- palette and gold are one vertex-coloured mesh (the draft counted two); each glow (windows, orbs, the seal) is its own mesh.
- The 16 kerb, rail and terrace-palette sectors are each one upload placed 16 times. The 16 terrace paving sectors are 16
  uploads of 18 triangles: the image's phase differs in each.

## The table (`raga_b_layout.json`)

- Frame: studs, Roblox axes (Blender x, z, -y), relative to the arena centre on the deck (the lanes' top). A mesh's origin
  is its box centre, as Roblox makes it on import.
- `Meshes`: `Hash`, `Tris`, `Verts`, `Size`, `Center`, `Kind`, `StandIn` colour, `DoubleSided`, `Module`, `Asset` 0, and
  - `Kind` `mesh`: `Colors` (palette names; the colour is in the vertices) or `Texture` (image key; the UVs run past 0..1,
    the image repeats along the ring);
  - `Kind` `glow`: no colour in the mesh; `Glow` = name, colour and the draft's strength (Neon in game). 9 pieces;
  - `Kind` `cloud`: smooth normals, no colour; `Glow` = the draft's self-glow (`#9A78C0` at 0.42 over a near-white base).
- `Placed`: `Name`, `Mesh`, `Pos`, `YawDeg`, `CFrame` (12 numbers as `CFrame.new` takes them), `Size`, `Color`, `CastShadow`,
  and the three collision flags, all off.
- `CastShadow` is off on every landmark, pylon and island piece (owner 2026-11-30), on glow pieces and on flat sheets:
  53 of 176. Bays, the ring, the dais and the clouds cast, as in the draft.
- `ImportTurn`: Open Cloud's GLB import turns the geometry 180 degrees about Y (`docs/WORLD2_SPEC.md` "Import turn"). The
  CFrames are the draft's; the builder multiplies a real mesh's CFrame by `CFrame.Angles(0, math.pi, 0)`, a stand-in's not.
- `Rail`: the outer rail is 1.2 studs. The draft already builds it so (the export asserts it); gold studs on it reach 1.45.
- `Primitives`: the cloud sea sheet (to r 60,000). `FarPuffs`: see "Clouds". `Colliders`: one deck ring, **proposed**.
- `Lights`, `LightPool`, `Lighting`, `Effects` (below).

## Lane band

Read from `src/shared/BossArenaConfig.luau` by the export (`InnerRadius` 550, `Width` 80: r 550 to 630) and compared with
the draft's numbers. Rule asserted on every mesh and again on every placed row: a box that stands higher than 0.3 studs over
the deck does not cross the band. The measure is exact (the box's nearest point to the centre, its farthest corner).

- 144 placed boxes: clear.
- 32 boxes cannot be: the 16 inner kerb sectors and the 16 outer rail sectors (`BandEdge`). The kerb's face is at r 550 and the
  rail's at r 630, the band's own edges, so a box round a 22.5 degree sector reaches 10.37 (kerb) and 12.11 (rail) studs
  into the band at its corners. No corner of these meshes is inside the band (asserted, as the draft's own check), and none
  is over 3 studs high. They carry no stand-in colour: the builder must draw no stand-in box for them, and a lane test
  must judge them by this flag, not by their box. Boxes that stay within 1 stud would need about 110 kerb and rail pieces.
- The Golden King's test takes a looser measure (centre radius less half the diagonal). By it the 16 bays and the 32
  terrace sectors would also fail though their boxes are clear; a test for this arena should use the exact one.

## Clouds

The draft has 455 puffs in 7 groups. Merged, with faces no eye can reach dropped (17,649: buried in another puff, or
looking down under the deck):

| Group | Puffs | Triangles a puff | Meshes |
| --- | --- | --- | --- |
| `CloudLake` | 90 | 320 | 1, 15,810 triangles |
| `CloudPeaks` | 96 | 320 | 13, 27,405 triangles |
| `CloudTowers` | 130 | 80 | 29, 9,978 triangles |
| `CloudAdrift` | 33 | 80 | 10, 2,585 triangles |
| `CloudWisps` | 30 | 80 | 4, 1,533 triangles |
| `CloudSeaPuffs`, `CloudBank` | 46 + 30 | | none: `FarPuffs` |

- 57 meshes, not fewer, because a MeshPart may be 2,048 studs at most and the towers and drifting clouds stand 1,500 to
  3,900 studs out, spread round the whole horizon.
- The sea's 46 puffs and the horizon bank's 30 are 980 to 3,830 studs wide before their noise, most over the 2,048 a MeshPart may be.
  Both groups are listed whole in `FarPuffs` (position, radius, squash, colours) and the sea sheet in `Primitives`. **Open**: how the
  game draws them (today's cloud slabs, or smaller copies nearer the ring).
- Cloud triangles are outside the 100,000, as the draft counts clouds in puffs. With them the arena is 145,541. The
  draft renders 320 a puff everywhere; towers, drift and wisps are at 80 here.

## Lights (12 of 12) and fires

12 PointLights, `#FFC481`, Range 60 and Brightness 3 (**proposed**), no shadows. `Lights` holds them at the 12 fires nearest
the hero spot; the rule (`LightPool`) is the draft's: the client moves them to the fires nearest the camera, 4 studs over
the flame. `Effects.Flames` lists the 56 fires (32 bay braziers, 8 pylon beacons, 16 on landmarks). The draft doc says 112
and its report 106: that count takes one large flame for several.

## Lighting (`Lighting`, a descriptor; draft numbers, Roblox values **proposed**)

| | Phase 1, sunset | Phase 2, darkish, no red |
| --- | --- | --- |
| Sky | drawn gradient by elevation: -90 #E8A078, -4 #F2B07C, 0 #FFC878, 5 #F58A62, 14 #B8588A, 30 #6A4490, 55 #33286A, 90 #1A1844; warm band toward the sun, cirrus, stars above 22 degrees | the same sky times (0.13, 0.22, 0.9) |
| Sun | azimuth 118, elevation 9.5, direction [-0.463, 0.165, -0.8708], #FFBF86, strength 4.2 | strength x 0.5, #CBCEFF |
| Ambient | #9484CC x 0.74, 35% sky; proposed `Ambient` #6E6297 | proposed #303188 |
| Fog | air #FFCBBC, density 4e-05; clouds fade to #F5A070 from 1,400 to 9,000 studs | air #959EE7 |
| Colour correction | exposure -0.1, bloom 0.35 over 1.2; proposed contrast 0.1, saturation 0.05 | proposed tint #CBCEFF, brightness -0.08 (the spec's), saturation -0.1 |
| Boss | | 1.25 x, wheel glow 1.4, seal glow x 4 |

The export fails if Phase 2's sky tint, sun or air has more red than blue (`BOSS_EVENT_SPEC` "Phase 2": no red tint). The sky
image itself is not exported.

## Effects (not meshes, not in the budget)

Flames (position, size), cloud falls (27 strips, corner points), the dais mist (26 puffs), the rise beam, the seal's glow.
The runners' contact patches are not exported (the engine's shadow).

## Check

`build/arena/raga_b/reimport_check.jpg`: left the approved `assets/arena_draft/redo_raga/RagaArenaV4B_01_event_p1.jpg` (top)
and `_02_event_p2.jpg` (bottom), right the exported GLBs alone, placed from the table. The scene is the draft's build with
every arena and cloud mesh deleted first (82 objects); its sky, sun, boss, runners, camera, flames and sea sheet stay; the
far puffs are drawn from `FarPuffs`, the lights stand at `Lights`.

- Phase 1: mean difference 1.37 of 255, 2.1% of pixels over 24 apart. Phase 2: 1.70, 2.6%.
- Looked at (the run before the clouds' shadows were turned on, 3.10 and 3.34): ring, lanes, kerb, bays, pylons, landmarks,
  islands, cloud peaks and lake match in both phases; Phase 2 is blue-violet with no red. Seen then: the garden's trees
  at the right edge were lit where the draft has them in a cloud's shade, which is why clouds cast shadows now. Still
  different: gold is matt (the draft's metal and self-glow are material settings). The final picture was not looked at again.
- `--holes` (one-sided as Roblox draws, against both sides): 0.00% of pixels differ in the event camera, lane 7, half lap
  and wide views, clouds included.

## Not done, and open points for the owner or the builder

1. No upload, no Studio check, no `src/` table, no builder. Import turn, vertex colour, repeating UVs and `DoubleSided`
   are untested in Studio for these meshes.
2. The 32 `BandEdge` kerb and rail pieces (above): no stand-in, and a test by box must exempt them.
3. The 76 far puffs and the sea sheet are not meshes (above).
4. Cloud triangles (57,311) and their limit are outside the approved 100,000.
5. `DoubleSided` on 24 of 109 meshes (any mesh with an open edge). Conservative; overdraw, not triangles. **Proposed.**
6. Every Roblox lighting value, light Range and Brightness, and the collider are proposed. The sky needs its own image.
7. Glow and cloud pieces carry no rule yet on the Effects toggle or Phase 2 (draft rule items 6, 12, 18).
8. Image upload (`assetType` "Image") has never been run from this repo.

## Dry-run upload list (2026-11-30)

`python3 tools/blender/arena/upload_raga_arena_b.py`: 109 meshes and 3 images, 4,249,296 bytes; nothing sent, nothing written.

| Mesh | Triangles | Placed | Kind | Bytes | Hash |
| --- | --- | --- | --- | --- | --- |
| `Colonnade_Palette` | 1608 | 16 | mesh | 103364 | `1448e544add20850` |
| `CloudLake` | 15810 | 1 | cloud | 324120 | `48ba3985fcabe8d5` |
| `RingKerbIn_Palette_01` | 720 | 16 | mesh, band edge | 51476 | `688bd45b7dcfba13` |
| `RingLow_Palette` | 7392 | 1 | mesh | 518464 | `beda872796762034` |
| `RingTerrace_Palette_01` | 252 | 16 | mesh | 18684 | `ceae99508698a6ad` |
| `LmTemple_Palette` | 3964 | 1 | mesh | 250696 | `67893b37abf79ed5` |
| `LmTholos_Palette` | 3252 | 1 | mesh | 202520 | `6ee43ea7d9bcd686` |
| `RingRailOut_Palette_01` | 198 | 16 | mesh, band edge | 14932 | `17d261b392cf6b76` |
| `CloudPeaks_08` | 3056 | 1 | cloud | 58908 | `f67334b85a8ae8de` |
| `CloudPeaks_04` | 2954 | 1 | cloud | 56020 | `b553f15e24e77748` |
| `LmArmillary_Palette` | 2768 | 1 | mesh | 186596 | `7566d9fa65f801c5` |
| `CloudPeaks_11` | 2696 | 1 | cloud | 52476 | `49d9aafa6ed80682` |
| `LmGarden_Palette` | 2629 | 1 | mesh | 206924 | `9a2cb6ebffbc8add` |
| `CloudPeaks_03` | 2422 | 1 | cloud | 45744 | `ffcb14dda0829b1c` |
| `CloudPeaks_01` | 2347 | 1 | cloud | 44720 | `2c6f6b5e92eeaeb2` |
| `CloudPeaks_02` | 2300 | 1 | cloud | 44268 | `268e1ced814504f6` |
| `CloudPeaks_07` | 2180 | 1 | cloud | 40856 | `8dae64e48949d2b3` |
| `Dais_Palette` | 2176 | 1 | mesh | 138412 | `66a083834db53e9f` |
| `WingPylon_Palette` | 257 | 8 | mesh | 18416 | `e1d3ac9a41c0e575` |
| `LmColossalColumns_Palette` | 2016 | 1 | mesh | 122700 | `303a77cf4507d90c` |
| `CloudPeaks_10` | 2001 | 1 | cloud | 38824 | `d822508d9ba3bf29` |
| `CloudPeaks_12` | 1942 | 1 | cloud | 37708 | `25d75335121f6845` |
| `CloudPeaks_13` | 1815 | 1 | cloud | 35908 | `0d73c0522379a6d8` |
| `CloudPeaks_09` | 1546 | 1 | cloud | 30936 | `e42e5287b6ed32a4` |
| `Island0_Palette` | 1359 | 1 | mesh | 90016 | `ce346a6ae1ec46bb` |
| `Island2_Palette` | 1359 | 1 | mesh | 90020 | `bb45868d54e47891` |
| `Island4_Palette` | 1359 | 1 | mesh | 90024 | `691b83e450c8bc37` |
| `Island6_Palette` | 1359 | 1 | mesh | 90020 | `612415c2eccca735` |
| `Island8_Palette` | 1359 | 1 | mesh | 90020 | `1141376fb8b6c90d` |
| `CloudPeaks_06` | 1254 | 1 | cloud | 23876 | `2bc85d176302d7e1` |
| `LmBeacon_Palette` | 1224 | 1 | mesh | 81800 | `6ee4903ce543ee9f` |
| `LmSunGate_Palette` | 1212 | 1 | mesh | 85188 | `4ae4bff15c79d74a` |
| `RingLow_LaneA` | 1152 | 1 | laneA | 81596 | `33d26c353d82a8c2` |
| `LmHeavenGate_Palette` | 1046 | 1 | mesh | 69796 | `601b09bb26474b63` |
| `CloudPeaks_05` | 892 | 1 | cloud | 17456 | `306e0b1bacd26217` |
| `RingLow_LaneB` | 864 | 1 | laneB | 61492 | `4b7ce6c731393f9c` |
| `Island1_Palette` | 827 | 1 | mesh | 67052 | `da77733c4fe69df4` |
| `Island3_Palette` | 827 | 1 | mesh | 67056 | `113953c047386f3b` |
| `Island5_Palette` | 827 | 1 | mesh | 67048 | `2e9a077cf43e157b` |
| `Island7_Palette` | 827 | 1 | mesh | 67052 | `b3796252573c0be1` |
| `CloudTowers_14` | 705 | 1 | cloud | 14192 | `13b426a97b71cba5` |
| `LmBeacon_Window` | 640 | 1 | glow | 32368 | `bc52a9787af32b47` |
| `CloudTowers_17` | 632 | 1 | cloud | 12748 | `a04d4b289a3b2ec4` |
| `CloudTowers_18` | 627 | 1 | cloud | 12720 | `6aa6a9def0734a83` |
| `CloudTowers_26` | 618 | 1 | cloud | 12640 | `e8fc647e8455c3b3` |
| `CloudTowers_03` | 604 | 1 | cloud | 12532 | `db69d21d56c0d91e` |
| `CloudTowers_01` | 602 | 1 | cloud | 12520 | `95e5747d1b35ece9` |
| `CloudTowers_02` | 601 | 1 | cloud | 12492 | `a7c99f0e817aed34` |
| `CloudTowers_27` | 584 | 1 | cloud | 12364 | `78fe1e890751799c` |
| `CloudWisps_04` | 411 | 1 | cloud | 10252 | `394bcfd2d6e00bdb` |
| `CloudWisps_02` | 408 | 1 | cloud | 10268 | `38078a12e6244900` |
| `CloudTowers_29` | 394 | 1 | cloud | 8320 | `7daa96c0779e69b1` |
| `CloudWisps_03` | 358 | 1 | cloud | 9088 | `1193bcfc6b8004d4` |
| `CloudWisps_01` | 356 | 1 | cloud | 9080 | `834896dc028411af` |
| `CloudTowers_09` | 320 | 1 | cloud | 6840 | `eb4e8190aba8abf0` |
| `CloudAdrift_07` | 316 | 1 | cloud | 6820 | `6c1f768b038421a1` |
| `CloudAdrift_01` | 315 | 1 | cloud | 6816 | `db18e17d016e56cc` |
| `CloudTowers_08` | 314 | 1 | cloud | 6776 | `5bf2973b643b9544` |
| `CloudTowers_11` | 314 | 1 | cloud | 6808 | `697a7f405b940a62` |
| `CloudAdrift_02` | 314 | 1 | cloud | 6808 | `1d62e0a49cb11e1f` |
| `CloudAdrift_06` | 314 | 1 | cloud | 6800 | `af2c2c447e054fcb` |
| `CloudAdrift_08` | 314 | 1 | cloud | 6808 | `4acd71840b705727` |
| `CloudAdrift_05` | 311 | 1 | cloud | 6788 | `148fef26fe727637` |
| `CloudTowers_21` | 310 | 1 | cloud | 6780 | `4493b155472d3757` |
| `CloudTowers_04` | 306 | 1 | cloud | 6728 | `f7fb9b48fd3d8f37` |
| `CloudTowers_10` | 306 | 1 | cloud | 6732 | `5d53a562f5c86e76` |
| `CloudTowers_16` | 306 | 1 | cloud | 6720 | `af35c460be15e458` |
| `CloudTowers_12` | 305 | 1 | cloud | 6700 | `5afdc3a6b219e1b9` |
| `CloudTowers_28` | 304 | 1 | cloud | 6724 | `1607a9e83f493f70` |
| `CloudTowers_15` | 303 | 1 | cloud | 6692 | `1fc1c3ccc0e9f5e3` |
| `CloudTowers_13` | 302 | 1 | cloud | 6680 | `9630f8125ee832fe` |
| `CloudTowers_22` | 294 | 1 | cloud | 6632 | `c061cf70cb0123f7` |
| `RingLow_Terrace` | 288 | 1 | terrace | 21112 | `a93bd3834e507c9a` |
| `Dais_SealGlow` | 272 | 1 | glow | 15532 | `92533e3cd8581d0a` |
| `CloudAdrift_10` | 231 | 1 | cloud | 5300 | `a3a9b4d685232991` |
| `CloudAdrift_04` | 159 | 1 | cloud | 3868 | `474cee2c8208168c` |
| `CloudTowers_05` | 157 | 1 | cloud | 3828 | `865401c181730b47` |
| `CloudAdrift_03` | 156 | 1 | cloud | 3844 | `37f597e32c3f1dbd` |
| `CloudTowers_23` | 155 | 1 | cloud | 3828 | `8411d9d49d1d250b` |
| `CloudAdrift_09` | 155 | 1 | cloud | 3832 | `b4c662e113060c0f` |
| `CloudTowers_20` | 151 | 1 | cloud | 3816 | `73a2cfea8f0548d7` |
| `CloudTowers_19` | 147 | 1 | cloud | 3732 | `9efbf4fcd7ae9b5c` |
| `LmTholos_Window` | 96 | 1 | glow | 5988 | `ebbcc7e1696181f9` |
| `LmSunGate_SunGlow` | 80 | 1 | glow | 7100 | `eeb37ffbfa41a739` |
| `LmBeacon_SunGlow` | 80 | 1 | glow | 7104 | `7cf0166820d2c3c3` |
| `LmArmillary_SunGlow` | 80 | 1 | glow | 7116 | `e9678cb542978420` |
| `CloudTowers_24` | 80 | 1 | cloud | 2372 | `0ef5390d388cc409` |
| `CloudTowers_25` | 80 | 1 | cloud | 2372 | `8f88401418583744` |
| `CloudTowers_06` | 79 | 1 | cloud | 2372 | `cbdcabc8d31fde8e` |
| `CloudTowers_07` | 78 | 1 | cloud | 2364 | `48447f09dbe0813b` |
| `LmHeavenGate_SunGlow` | 60 | 1 | glow | 5552 | `88f3a8729a9813ac` |
| `LmHeavenGate_Window` | 24 | 1 | glow | 2108 | `fbc5ba0f6cf04f42` |
| `LmTholos_SunGlow` | 20 | 1 | glow | 2420 | `4406d7da90287cec` |
| `RingTerrace_Terrace_01` | 18 | 1 | terrace | 2272 | `c37490d2fa4354e9` |
| `RingTerrace_Terrace_02` | 18 | 1 | terrace | 2272 | `f8f5c7f58c38a8dc` |
| `RingTerrace_Terrace_03` | 18 | 1 | terrace | 2268 | `a68fe781464ada3f` |
| `RingTerrace_Terrace_04` | 18 | 1 | terrace | 2272 | `a05ebe100f4a09ed` |
| `RingTerrace_Terrace_05` | 18 | 1 | terrace | 2272 | `7b873807737ed4e1` |
| `RingTerrace_Terrace_06` | 18 | 1 | terrace | 2272 | `5987223484022cc0` |
| `RingTerrace_Terrace_07` | 18 | 1 | terrace | 2272 | `92cb3e838d4c0f8a` |
| `RingTerrace_Terrace_08` | 18 | 1 | terrace | 2272 | `32a975acaf6f1b1d` |
| `RingTerrace_Terrace_09` | 18 | 1 | terrace | 2272 | `e1d2a22b319c10ea` |
| `RingTerrace_Terrace_10` | 18 | 1 | terrace | 2272 | `b1cfdb91f2f3578b` |
| `RingTerrace_Terrace_11` | 18 | 1 | terrace | 2268 | `720b11bc5d69c74d` |
| `RingTerrace_Terrace_12` | 18 | 1 | terrace | 2268 | `d98d68ce72579bcc` |
| `RingTerrace_Terrace_13` | 18 | 1 | terrace | 2272 | `c219ce4e051fb335` |
| `RingTerrace_Terrace_14` | 18 | 1 | terrace | 2268 | `1cdf38086a3bf0c5` |
| `RingTerrace_Terrace_15` | 18 | 1 | terrace | 2272 | `18827fc6410de4a5` |
| `RingTerrace_Terrace_16` | 18 | 1 | terrace | 2272 | `b4747ee5eddb88f9` |

| Image | Size | Bytes | Hash |
| --- | --- | --- | --- |
| `laneA` | 512x64 | 1596 | `82c7ce238d8c046d` |
| `laneB` | 512x64 | 1576 | `3a99e8ef27234f49` |
| `terrace` | 256x128 | 7808 | `68ff71d4896822ef` |
