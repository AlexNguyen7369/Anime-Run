# Sakura Dojo Hub: export (2026-11-30)

Status: **exported, checked in Blender, uploaded 2026-11-30 and checked in Studio** (see "Uploads" below). IP review
(BIOME_ENVIRONMENT_SPEC 4.1 step 3) and the ledger's `Reviewed` signatures are still owed; until then the registry writes
`Asset = 0` and the game keeps its stand-ins. Rules: design doc 4.43 "Sakura Dojo Hub", WORLD_REDESIGN_SPEC 4.5 (owner approved every model 2026-11-30).
The altar set is exported separately (`build/hub/pieces/altar_w1|w2`, its own manifest) and is not counted here.

GLBs go to `build/hub/pieces/<set>_w<n>/` (not in git), **never** `build/plaza/pieces`: `upload_pieces.py` rewrites
`Shared/PlazaPieceAssets` from every set in that folder, so hub files there would enter the plaza table.
`upload_pieces.py` was not run (it cannot point at another folder or ledger, so not even `--dry`).

## How it was made

| Set | Entry point | Through |
|---|---|---|
| boards | `tools/blender/hub/boards/export_boards.py -- --world 1\|2 [--check]` | `build_boards.main()` (renders, mocks, stats off; its `--export` step captured) |
| stalls | `tools/blender/hub/stalls/export_stalls.py -- [--check]` | `build_stalls.pieces()` |
| gates | `tools/blender/hub/gates/export_gates.py -- [--check]` | `pagoda.build()`, `terraces.boss_terrace()` / `world_terrace()` |
| dressing | `tools/blender/hub/dressing/export_dressing.py -- [--check]` | `dressing_kit.KIT` |
| floor | `tools/blender/hub/floor/export_floor.py -- --world 1\|2` | `draft_sakura_hub.py`'s `H_Floor` + `floor_kit` bands; `floor_kit.terrace_faces()` (HubTerrace) |

All run headless: `blender -b --factory-startup -P <script> -- ...`. The first four go through
`tools/blender/plaza/piece_export.run` via `tools/blender/hub/dressing/hub_export.py` (output folder, GLB read-back,
manifests): one palette per set (64 colours at most), `Body` / `Body2` split at 20,000 corners, `Glow_<name>` parts,
TRI_MAX / VERT_MAX / SIZE_MAX asserts, reversed copies of faces whose back shows. World 1 before World 2 (boards, floor).

**Smooth shading (owner D1).** `assets/hub_pieces/dressing/piece_export_smooth.patch` is applied to `piece_export.py`. It
only acts on meshes that carry `m.cn` (hubkit puffs), so every other export is unchanged: spawn layout L5 re-exported to a
scratch folder before and after the patch gives byte-identical GLBs and `l5.json`, hashes equal to the uploaded ledger
(`TerraceDeck` a27222dd12c50aad 732 tris 50,000 bytes, `PedestalBud` faf5daf26364e251 260 tris 21,576 bytes, `MainPath`
e7c6fa71a757e1a2 156 tris 13,060 bytes) and `--check` the same as PLAZA_L5_EXPORT.md (0.03, 0.05, 0.01 of 255, back faces
0.00%). In the hub GLBs every canopy, bush and bush-skirt face carries its corner normals (all 3 corners off the flat normal);
trunks and every other piece stay flat.

## Totals against the budgets (WRS 4.5, proposed)

Triangles as exported (with the reversed copies piece_export adds).

| Set | Pieces | Tris (one world) | Budget | World 2 |
|---|---|---|---|---|
| gates (new geometry: RaceStartPagoda, BossTerrace, WorldPortalTerrace) | 3 | 7,230 | 26,000 new geometry only (G1) | same GLBs (Glow_h_neon cyan in game) |
| boards (3 boards, 3 panels, plinth, 3 pedestals, 3 Move_Aura hoops, wall) | 14 | 5,431 | 6,000 | own GLBs for the 5 pieces with roof slate / plaque colour (3,403 tris); 9 shared |
| stalls (6 stalls + MarketStall_Move_AuraRing, ShopStall_Move_FloatGem; QuestsBoard roof rewound and closed 2026-11-30, back faces seen 0.00%) | 8 | 11,000 | 14,000 | same GLBs (trim_gold cyan in game) |
| dressing kit (placed as copies) | 24 | 8,736 | 9,000 | same GLBs (lamp glow warmer in game) |
| floor bands | (part of HubFloor) | 1,110 | about 1,500 | same mesh, own texture |
| floor paving | (part of HubFloor) | 6,538 | ground 8,000 (with the bands: 7,648) | same mesh, own texture |
| paved spawn terrace (HubTerrace: `Paving` 384, `Risers` 384) | 1 | 768 | none set (with HubFloor: 8,416, over the ground 8,000 if counted there) | same mesh, own textures |

Every set is inside its budget.

## To upload: 56 Models and 4 Images

| Folder | GLBs | Bytes | Images |
|---|---|---|---|
| `build/hub/pieces/boards_w1/` | 14 | 379,692 | |
| `build/hub/pieces/boards_w2/` | 5 (`Board_MoneyEarned`, `Board_Rolls`, `Board_RarestCharacter`, `LeaderboardPlinth`, `GamepassWall`) | 246,404 | |
| `build/hub/pieces/stalls_w1/` | 8 | 753,156 | |
| `build/hub/pieces/gates_w1/` | 3 | 491,072 | |
| `build/hub/pieces/dressing_w1/` | 24 | 832,192 | |
| `build/hub/pieces/floor_w1/` | 2 (`HubFloor`: parts `Paving`, `Bands`; `HubTerrace`: parts `Paving`, `Risers`) | 537,120 + 53,112 | `floor_tile_w1.png` 1024x1024, `floor_band_w1.png` 1024x256 |
| `build/hub/pieces/floor_w2/` | 0 (World 1's meshes) | | `floor_tile_w2.png` 1024x1024, `floor_band_w2.png` 1024x256 |

The three `Panel_<Id>` GLBs are the same mesh (hash 0ba84000f2dc56ae): one upload would do, or none if the panels are plain
Parts (boards README). Manifests: `assets/hub_pieces/<set>/export_manifest_w1.json` and `_w2.json` (piece -> file, upload
or shared, tris, size, parts with corners, centre and Glow colour, moving parts with pivots, Fx locators, placements for
non-kit pieces, World 2 body colours). Each folder also holds piece_export's `hub_<set>.json` and, after `--check`, its
`check/` renders.

## How they were uploaded (plan, done 2026-11-30: see "Uploads")

As PORTAL_EXPORT.md "Uploads" did:
1. Copy each folder to the Mac: `rsync -a build/hub/pieces/<set>_w<n>/ <mac>:~/AnimeRun-uploads/<set>/w<n>/` (GLBs and
   PNGs only; `check/` can stay behind), and check md5 against the build.
2. In Studio, under the owner's login, `open_cloud_invoke`: each GLB as a **Model** (display name as `upload_pieces.py`
   names them, `AnimeRun_Plaza_<key>`; World 2's own boards GLBs with a `_W2` suffix), each PNG as an **Image**. Poll every
   operation to done and record moderation.
3. Studio check: load each Model through InsertService, every part of its manifest row present, sizes within 0.05 studs.
4. IP review (BIOME_ENVIRONMENT_SPEC 4.1 step 3) from the `check/` renders, then sign the ledger rows.
5. Ids into a **hub ledger of their own** (not `plaza_pieces.json`), and a hub registry written from the manifests, as
   `--registry` does for the plaza. Neither exists yet.

## Checks

- Exporter asserts (TRI_MAX 20,000, VERT_MAX 20,000 corners, SIZE_MAX 2,048, palette 64): all pass. Largest part:
  RaceStartPagoda `Body` 7,456 corners; floor `Paving` 13,076 corners, 266.7 x 325.2 studs. Palettes: boards 21, stalls
  47, gates 16, dressing 39 of 64.
- Read-back of every GLB (`hub_export.readback`): part names and triangles equal the exporter's rows.
- Per-piece re-import render (`--check`, draft mesh beside the re-imported GLB, five views with and without back faces):
  - boards, gates, stalls, flat dressing pieces: 0.00 to 0.05 of 255.
  - Smooth canopies and bushes: 1.2 to 2.4 of 255. Expected: the draft side renders flat faces and the GLB smooth ones.
  - Back faces seen: 0.00% everywhere except BossTerrace 0.07%, LilyPool 0.04%, GamepassWall 0.02%. (QuestsBoard was
    0.48%, dark patches on its small gable roof seen from above; fixed 2026-11-30: build_stalls' own gable winds both
    slopes outward and closes the slab's ends; re-exported, 0.00%.)
- Floor: GLB re-imported in Blender with the same parts, triangles, box and UVs. All 3,269 paving faces of the draft were
  wound facing down (Blender draws both sides, Roblox only the front), so the export turns them to face up; the bands
  already faced up.

## Open points for the owner

1. **Floor height.** The paving's top is y 1.0, the same as the floor stand-in Parts' top, so it would flicker. Proposal:
   place HubFloor 0.05 higher, as L5 lifted its lowest step (`STEP_LIFT`). That is a placement value, not a mesh change.
2. **Spawn terrace steps paved** (owner 2026-11-30, F5): exported as `HubTerrace` (floor set, both worlds share the mesh;
   tile texture on the step tops with a whole number of tiles per step, kerb texture on the risers; 768 tris). It is built
   in place, already offset from SpawnArea's plain steps: paving 0.05 over each step top (y 1.85 / 2.65 / 3.45), risers 0.05
   outside each step side (r 26.05 / 20.05 / 14.05), the first riser from y 1.05 (HubFloor lifted 0.05). The top step is
   paved from r 9.5 out, so the spawn disc and its neon rim stay as they are. Offsets in `floor/export_manifest_w<n>.json`
   `YOffsets` and `Pieces.HubTerrace.Steps`. If the Showpiece's own steps and step nosing (r - 0.6 to r at top + 0.05) stay
   in game, they coincide with this paving: drop them or keep the Showpiece to its disc, moat and lanterns.
3. **Key names.** `IndexBoard` and `MarketStall` are already keys in `plaza_pieces.json` (the set B stalls). A separate hub
   ledger and registry avoid the clash; if the hub rows go into `PlazaPieceAssets`, they need new names (for example a
   `Hub` prefix).
4. **QuestsBoard roof**: 0.48% back-face pixels from above. Fix with reversed copies of those faces, or check in Studio.
5. **Rim skirt**: the floor's edge faces down to the ground (360 tris) are left out. The plateau and terrain stand-ins
   draw that edge.

## Uploads (2026-11-30)

Uploaded under the owner's account (userId 232682736) through the Roblox Studio MCP's `open_cloud_invoke` (World 2 window,
place 79352569024576), from the Mac copy `~/AnimeRun-uploads/hub/<set>_w<n>/` (GLBs and PNGs only; all 105 files md5-equal
to `build/hub/pieces/`). Before the upload every file was re-checked against its manifest: the manifest `Hash` equals the
exporter's own `hub_<set>.json` / `altar_w<n>_{court,split}.json` hash, and the GLB read back (`hub_export.glb_info`) has the
manifest's part names, triangles and bytes.

- 103 uploads: 99 Models + 4 Images. Models: the 56 hub GLBs less 2 (the three identical `Panel_*` GLBs went up once, as
  `Panel_MoneyEarned`; `Panel_Rolls` and `Panel_RarestCharacter` are ledger rows with `SameAs` and the same id) = 54, plus
  the altar sets: World 1 24 (`AltarGreatLotusBody`, 13 petals, 10 court meshes), World 2 21 (`AltarTwinRoofBody`, 11 pleats,
  9 court meshes; every World 2 altar mesh has its own hash, so all are World 2's own). Images: `floor_tile_w1/w2`,
  `floor_band_w1/w2`.
- Display names `AnimeRun_Hub_<key>`, World 2's own GLBs `AnimeRun_Hub_<key>_W2`; meshes as Model, textures as Image (the id
  is the image id).
- Every operation polled to done; every asset's moderation is **Approved** (103 of 103; none rejected or pending).
- Studio check (Edit datamodel of the World 2 window; nothing parented, place not saved): each of the 101 Model keys loaded
  through `InsertService:LoadAsset`, every part of its manifest row present, every size within 0.05 studs of the export
  (worst 0.049: the flat 0.05-thick rune decals, `CourtRune*`, import thinner; 0.001 on HubFloor and ItemsStall; 0.000 the
  rest). Then destroyed.

Ids: ledger `tools/blender/hub/hub_pieces.json` (per key: Asset, Hash, Kind, Moderation, Op, Reviewed (empty), Set, World,
Uploaded; Images also Md5). `tools/blender/hub/write_hub_registry.py` writes `src/shared/HubPieceAssets.luau` from the ledger
and the manifests (rows as `PlazaPieceAssets`; World 2 keys `<key>_W2`, written for World 2's own uploads and for shared
meshes whose World 2 row differs in glow colours or textures, those carrying World 1's id). As `upload_pieces.py`, an id
enters the table only once its ledger row is `Reviewed` and its hash matches: after the IP review signs the rows, run
`python3 tools/blender/hub/write_hub_registry.py` again.
