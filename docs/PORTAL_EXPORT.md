# Plaza portal motion: exported meshes (stream bg-portals, 2026-11-29)

Status: **uploaded 2026-11-30** (section "Uploads"), after the Studio check with stand-in parts was green, on the owner's
word (2026-11-29, "Yes, upload when green"): 27 Models and 3 Images, all moderation Approved, IP review signed.
Rules: `docs/PORTAL_MOTION_SPEC.md` (owner 2026-11-29). Sheets: `tools/blender/portals/motion/`.

## Moving pieces (each unique mesh once)

`tools/blender/portals/export_portals.py` builds every piece from its sheet's own `mesh` spec (`stage.mesh_of`, as the
approved renders did) and exports one GLB per distinct geometry. A piece is at most two meshes, one material each:
`Body` (unlit faces, the set's palette texture) and `Glow` (every neon face; no material, Neon in game; its two or
three shades are vertex colours, the row's `Glow` is the shade with most area). Triangles equal the sheets' counts.

| Set | Key | Sheet pieces | Parts | Triangles |
|---|---|---|---|---|
| `world_portal` (tidal3) | `WorldPortalLeaf` | `Leaf01`..`Leaf07` (the leaf shape ignores its seed: one mesh) | Body, Glow | 40 |
| | `WorldPortalSlab` | `Slab01`..`06` | Body, Glow | 44 |
| | `WorldPortalCrystal` | `Crystal01`..`08` | Glow | 20 |
| | `WorldPortalRippleIn` | `RippleIn1`, `RippleIn2` | Glow | 88 |
| | `WorldPortalRippleOut` | `RippleOut` | Glow | 88 |
| `race_start` (gyro) | `RaceStartOuter` | `Outer01`..`08` | Body, Glow | 56 |
| | `RaceStartMiddle` | `Middle01`..`06` | Body, Glow | 56 |
| | `RaceStartInner` | `Inner01`..`05` | Glow | 28 |
| | `RaceStartDart` | `Dart01`..`06` | Glow | 16 |
| | `RaceStartGoRing` | `GoRing` | Glow | 112 |
| `boss_gate` (gyre3, gyre2) | `BossGateThorn` | `Thorn01`..`12` | Body, Glow | 28 |
| | `BossGateShrapnel` | `Shrapnel01`..`08` | Body, Glow | 20 |
| | `BossGateFlame01`..`09` | `Flame01`..`09` (nine heights and leans) | Glow | 8 each |
| | `BossGateSeamGlow` | `SeamGlow` (the only piece of the closed look, gyre2) | Glow | 8 |
| | `BossGateShockRing` | `ShockRing` | Glow | 112 |

23 meshes, 788 triangles. `gyre3` and `gyre2` share every mesh they both name. `gyre3`'s `SealChains` (its closed look)
is not used and not exported.

## Boss Gate, swinging doors (owner 2026-11-29)

The approved open gate (`draft_boss_gate.gate(False)`, asset `BossGateOpen` 85973554587379) is cut by what built it: the
faces `leaf()` and `fire()` made are found by their place in the build, so the four parts together are exactly the
existing mesh's 5,907 faces. The export checks that recording the build does not change the mesh, and that each cut part
equals the stand-in the approved renders moved. Exported by `piece_export.run` (plaza convention: `Body`, `Glow_<name>`).

| Key | What | Parts | Triangles |
|---|---|---|---|
| `BossGateOpenBody` | The static frame: everything but the leaves and the fire | Body, Glow_e1, Glow_e2, Glow_e3 | 8,058 |
| `BossGateLeafL` | Left leaf with its half of the broken seal, turned back to **shut**, hinge at the mesh origin | Body | 747 |
| `BossGateLeafR` | Right leaf, the same | Body | 747 |
| `BossGateFireSheet` | The fire, its foot (the bottom of the opening) at the mesh origin, so it grows upward | Glow_e1..e4, Glow_evoid | 966 |

10,518 triangles (today's `BossGateOpen`: 10,189; each part gets its own back faces, since the parts now move apart).
Hinges, gate-local Roblox axes (x, y, z) = sheet (x, z, -y): `LeafL` (-8.9, 0, -2.9), `LeafR` (8.9, 0, -2.9), axis Y;
open is -98 degrees times the side (L +98, R -98) about it, as the sheets' `doors` curve drives. Fire foot (0, 4.6, -0.2).
The rows' `Pos` / `Face` put each part at `BossGateOpen`'s own place (`Shared/BossGateConfig`). All of it is in
`tools/blender/portals/portal_pieces_export.json` (`BossGateSplit`), with the sheet-name-to-key map (`Sheets`), every
part's `Size` / `Center` and colours (`Pieces`) and the emitters' textures (`Emitters`).

## Emitter textures

The sheets name three custom textures; `tools/blender/portals/portal_textures.py` draws them (numpy, the roblox-vfx
helpers; white on transparency, 128 px, tinted by the emitter): `PortalFx_Glint` (RiftMotes, CrownGlint, PadSparks),
`PortalFx_Ember` (Embers, Braziers, ThornEmbers), `PortalFx_Shard` (SealBurst).

## Frames

A piece's mesh is in the sheet's piece frame (x right, y back, z up, long axis +z), its origin where `motion.pose()` puts
it. The GLB is y-up, so Roblox = (x, z, -y). Roblox's Open Cloud import then turns the geometry 180 degrees about Y
(WORLD2_SPEC "Import turn"): turn each MeshPart back about its own origin. A MeshPart's origin is its box centre: `Center`
is that centre in the piece frame, before the turn.

## How to run

```
blender -b --factory-startup -P tools/blender/portals/export_portals.py -- --check --reimport
uv run --with numpy --with pillow python tools/blender/portals/portal_textures.py
python3 tools/blender/portals/upload_portals.py --dry
```

Writes `build/portals/pieces/` (4 set files, 27 GLBs), `build/portals/textures/`, the manifest above and the checks
(`build/` is not in git). `upload_portals.py` is dry unless `--upload`: meshes go through `upload_pieces.py`'s code with
the ledger `tools/blender/portals/portal_pieces.json` and the table `src/shared/PortalPieceAssets.luau` (`--registry`
writes it with `Asset = 0`, the stand-in); textures through `upload_track_fx.py`'s code with the ledger
`tools/blender/portals/portal_textures.json`. `--self-test` checks the table without the network.

Dry run, 2026-11-29 (nothing sent, nothing written): 27 Models and 3 Decals (uploaded 2026-11-30 as Images instead, below).

```
UPLOAD BossGateFireSheet 58824 bytes 966 tris 792ee7d378b28cbf
UPLOAD BossGateFlame01 1548 bytes 8 tris ef33831cb32f46b6
UPLOAD BossGateFlame02 1552 bytes 8 tris 1598f7e69dad768c
UPLOAD BossGateFlame03 1548 bytes 8 tris 06e965d35743e72d
UPLOAD BossGateFlame04 1548 bytes 8 tris 6beac80e4fb44bea
UPLOAD BossGateFlame05 1548 bytes 8 tris 72d4ce22beb1af52
UPLOAD BossGateFlame06 1552 bytes 8 tris 83daf0c088d10ab9
UPLOAD BossGateFlame07 1548 bytes 8 tris 1b52a1fe64dce51f
UPLOAD BossGateFlame08 1552 bytes 8 tris cd1a8e1af96baf58
UPLOAD BossGateFlame09 1548 bytes 8 tris 6ef23c4faed39196
UPLOAD BossGateLeafL 56844 bytes 747 tris f21eaf3f8f6be8d3
UPLOAD BossGateLeafR 56844 bytes 747 tris 57d491f30b0eb822
UPLOAD BossGateOpenBody 589936 bytes 8058 tris 147a7b395f9af5dc
UPLOAD BossGateSeamGlow 1796 bytes 8 tris 679e63fdff90b8f6
UPLOAD BossGateShockRing 8820 bytes 112 tris 9346ec4725fd3fd5
UPLOAD BossGateShrapnel 4576 bytes 20 tris aaadaef2ec19f85e
UPLOAD BossGateThorn 5444 bytes 28 tris 53a8bc020f5cb18a
UPLOAD RaceStartDart 2352 bytes 16 tris bc1ce48a7731f2de
UPLOAD RaceStartGoRing 8820 bytes 112 tris c080a0a17ec6ce2d
UPLOAD RaceStartInner 2972 bytes 28 tris 1b42ba4b501fcbfb
UPLOAD RaceStartMiddle 6488 bytes 56 tris 7e75fde34c0c7fd9
UPLOAD RaceStartOuter 6460 bytes 56 tris 4d0cbead19ca6e91
UPLOAD WorldPortalCrystal 2728 bytes 20 tris 2b0c01a63845d51b
UPLOAD WorldPortalLeaf 6648 bytes 40 tris 6b2080d06ea51663
UPLOAD WorldPortalRippleIn 7112 bytes 88 tris b7755bf81c4bf440
UPLOAD WorldPortalRippleOut 7112 bytes 88 tris b3bb75bffcd811ff
UPLOAD WorldPortalSlab 6636 bytes 44 tris 61f098b196bc6102
DRY PortalFx_Ember       Decal     2375 bytes  would upload
DRY PortalFx_Glint       Decal     1574 bytes  would upload
DRY PortalFx_Shard       Decal     1552 bytes  would upload
DRY: nothing uploaded (pass --upload)
```

## Uploads (2026-11-30)

Uploaded under the owner's account (userId 232682736) through the Roblox Studio MCP's `open_cloud_invoke` (World 2 window), from
the Mac copy `~/AnimeRun-uploads/portals/` (all 93 files md5-equal to `build/portals/`; the build's hashes equal
`portal_pieces_export.json`'s, and the dry run above is unchanged: the 0.25 shard size is the sheet's `scale`, not the mesh).
Meshes as Model (display name `AnimeRun_Plaza_<key>`, as `upload_pieces.py` names them), textures as Image (the id is the image
id). Every operation was polled to done; every asset's moderation is Approved. A Studio check loaded each Model through
InsertService (unparented, then destroyed): every part of its row is there and each size equals the export's within 0.05
studs. `Server/PortalPieceLoader` loads the Model ids, so no MeshId is recorded. IP review (BIOME_ENVIRONMENT_SPEC 4.1 step 3)
by the rules auditor from the re-import renders and the textures: all 30 pass, signed `2026-11-30 rules-auditor`.

Ids: ledgers `tools/blender/portals/portal_pieces.json` (Asset, Hash, Op, Moderation, Reviewed) and
`tools/blender/portals/portal_textures.json`; `--registry` wrote `src/shared/PortalPieceAssets.luau` (no `Asset = 0` left).
Each emitter shows its texture: `tools/lune/portal_motion_sheets.luau` writes the sheet-to-texture map (`Emitters`) and
the signed ids (`Textures`) into `Client/PortalPieceKeys`, and `Client/PortalMotionView` sets each ParticleEmitter's Texture
(`PortalMotion.EmitterTexture`), tinted by the sheet's colour as before.

| Key | Type | Asset | Moderation |
|---|---|---|---|
| `BossGateFlame01` | Model | 135982334165466 | Approved |
| `BossGateFlame02` | Model | 127258792675103 | Approved |
| `BossGateFlame03` | Model | 100797468288718 | Approved |
| `BossGateFlame04` | Model | 73013461042091 | Approved |
| `BossGateFlame05` | Model | 70581509669626 | Approved |
| `BossGateFlame06` | Model | 118302225844381 | Approved |
| `BossGateFlame07` | Model | 79229623404990 | Approved |
| `BossGateFlame08` | Model | 89378270672390 | Approved |
| `BossGateFlame09` | Model | 132622197308220 | Approved |
| `BossGateFireSheet` | Model | 110106493578602 | Approved |
| `BossGateLeafL` | Model | 73640605918035 | Approved |
| `BossGateLeafR` | Model | 92950016848350 | Approved |
| `BossGateOpenBody` | Model | 104022425363055 | Approved |
| `BossGateSeamGlow` | Model | 84648415824374 | Approved |
| `BossGateShockRing` | Model | 78614160180187 | Approved |
| `BossGateShrapnel` | Model | 73560238057307 | Approved |
| `BossGateThorn` | Model | 77399897166200 | Approved |
| `RaceStartDart` | Model | 112412572364098 | Approved |
| `RaceStartGoRing` | Model | 118026352865522 | Approved |
| `RaceStartInner` | Model | 83123565752883 | Approved |
| `RaceStartMiddle` | Model | 83877179861983 | Approved |
| `RaceStartOuter` | Model | 119896029774908 | Approved |
| `WorldPortalCrystal` | Model | 107832278122378 | Approved |
| `WorldPortalLeaf` | Model | 92536803933543 | Approved |
| `WorldPortalRippleIn` | Model | 101246574347821 | Approved |
| `WorldPortalRippleOut` | Model | 117581608358016 | Approved |
| `WorldPortalSlab` | Model | 135000235288416 | Approved |
| `PortalFx_Ember` | Image | 118687416624170 | Approved |
| `PortalFx_Glint` | Image | 128674011280607 | Approved |
| `PortalFx_Shard` | Image | 84712384897180 | Approved |

## Checks

`--reimport` renders one frame of each pick with every piece's mesh, and the gate's body, replaced by its re-imported
GLB, beside the pick's approved still (`build/portals/reimport_check_<pick>.jpg`; left the still, right the GLBs):

| Pick | Against | Mean difference (of 255) | Looked at |
|---|---|---|---|
| `tidal3` | `world_portal/tidal3/still.jpg` | 0.74 | leaves, slabs, crystals and their lit ridges match |
| `gyro` | `race_start/gyro/still.jpg` | 0.41 | three rings and inlays match |
| `gyre3` | `boss_gate/gyre3/still_open.jpg` | 1.17 | body, open leaves, fire, thorns, stones, flames match |
| `gyre2` | `boss_gate/gyre2/still_closed.jpg` | 0.01 | the bare closed gate, identical (only `SeamGlow` is a GLB here, dim at this frame) |
| `gyre3_swing` | (`still_transition.jpg`, a different moment) | n/a | 0.4 s after the break: ring thrown, fire growing; no like-for-like still |

Gate parts (`--check`): draft against GLB 0.00 to 0.02 of 255; back faces seen 0.00 to 0.02% of pixels.

For the Studio check, not verifiable in Blender:
- Whether a Neon MeshPart shows the `Glow` vertex colours (set its Color white), and whether the import reads them as
  linear. If not, colour the part with the row's `Glow`; only the second and third shades are lost.
- `BossGateFireSheet` is five `Glow_` MeshParts and `BossGateOpenBody` four, as today's open gate; PORTAL_MOTION_SPEC's
  MeshPart column counts each cut piece as one.
- `Body` textures are the 64-cell palette at 128 px, as the plaza pieces'.
