# The Elf Mage's arena C: mesh export

Status 2026-11-30: exported and checked offline; built in game from her late table (below, not yet seen in Studio).
2026-11-30: all 143 meshes and 19 images uploaded under the owner's login (Studio `open_cloud_invoke`, not this script's
`--upload`), all Approved; meshes resolved to MeshIds (sizes within 1%), signed `2026-11-30 rules-auditor` except
`Image_banner` and `Image_motif`, held for the owner (docs/OWNER_QUESTIONS.md 2026-11-30) and signed `2026-11-30 owner`
("Use them as they are", design doc 4.37): the table holds all 162 ids (143 meshes, 19 images).

Rules: `docs/BOSS_EVENT_SPEC.md` "Colosseum C" and design doc 4.37 (owner 2026-11-30: "mage C, budget yes, landmarks yes; glow
dims with strike: yes; arena glow follows REDUCED EFFECTS: yes"): at most 90,000 mesh triangles, 220 placed mesh pieces, 12
lights; flames, baked light pools and motes counted apart; her per-boss late data. Look: pass 2 of
`docs/ARENA_REDO_MAGE_DRAFT.md`, built unchanged from `tools/blender/arena/build_mage_arena_v3.py` rendition C. The method is
the Golden King's A3 export (`docs/ARENA_A3_EXPORT.md` on `orch/.../bg-arena`).

## How to run

```
blender -b --factory-startup -P tools/blender/arena/build_mage_arena_v2_model.py               # once: her model
blender -b --factory-startup -P tools/blender/arena/export_mage_arena_c.py                     # export (about 10 s)
blender -b --factory-startup -P tools/blender/arena/export_mage_arena_c.py -- --check          # re-import and render
python3 tools/blender/arena/upload_mage_arena_c.py --self-test
python3 tools/blender/arena/upload_mage_arena_c.py                                             # --dry is the default
python3 tools/blender/arena/gen_mage_arena_late.py                                             # the game's late table
```

- Export writes `build/arena/mage_c/` (untracked): one `<key>.glb` per unique mesh, `images/<key>.png`, `layout.json`, and the
  same table as `tools/blender/arena/mage_c_layout.json` (tracked; the proposal for her late table).
- `upload_mage_arena_c.py` follows `upload_king_arena_a3.py`: ledger `tools/blender/arena/mage_c_assets.json`,
  `--registry` writes `src/late/BossMageArena/BossMageArenaAssets.luau` (a child of her late table, never `src/shared`, so ids are
  not sent at join), `--upload` sends meshes (`--images` the images too); an id enters the table only once its ledger row is
  `Reviewed`. Before anything it re-checks the budget and every placed box against the lane band read again from
  `src/shared/BossArenaConfig.luau` (`colosseum.InnerRadius`, `Width`). `--registry` (then `stylua` on the table) wrote it.
- `gen_mage_arena_late.py` writes `src/late/BossMageArena/init.luau` (tracked, generated, `--check` compares) from the table:
  `Meshes[key] = { Asset = 0, Triangles, Size, StandIn, CastShadow, Texture?, Tint?, DoubleSided?, Glow?, GlowKind?, GlowColor?,
  GlowStrength?, Placed = { CFrame } }` (Placed is the box centre, so no `Center`), `Images`, `Glow`, `Pools`, `Primitives`,
  `Colliders`, `Lights`, `Effects` (flames, motes). It reads each `Asset` from the `BossMageArenaAssets` child when that exists, so
  an upload needs no edit. `BossCatalog` `boss_mage.Arena` names it, so `BossEventService` delivers it with her event and removes
  it after. No hashes and no colour strings in the table, and 6-digit runs are taken out of its strings (the late_data tests read
  them as asset ids).
- `Client/BossMageArenaView` (replaces `Client/BossColosseum`) places it under `BossArenaPreview.MageArena`: a MeshPart per placed
  row once uploaded, a stand-in Part of the row's box in `StandIn` while `Asset` is 0; the kerb as 32 Parts and the floor
  collider; one Decal per pool on an invisible card (attribute `Pool`). Lights, flames and motes under `MageArenaFx`. Glow: tag
  `MageArenaGlow` and attribute `Glow` on the 34 glow pieces, 61 pool decals and 9 Arena lights; her strike dim (Lighting
  `BossStrikeDim`, from `BossMageVfx`, unchanged) takes pieces and pools to `Glow.StrikeDim` (0.2) and the lights to her
  strike lighting's 0.25; under REDUCED EFFECTS the glow meshes are matt in their colour, the pools hidden and the Arena lights
  off (owner 2026-11-30: the real lights too; Enabled false, not destroyed, back live at the strike dim's level when the toggle
  goes off; the tests' contract: every tagged instance at Glow 0); flames and motes also follow Roblox Reduced Motion (proposed).

## Counts

| | Export | Limit |
| --- | --- | --- |
| Mesh triangles, placed | 84,594 | 90,000 |
| Placed mesh pieces | 188 | 220 |
| Unique meshes (uploads) | 143 | |
| Largest mesh | `DomeRibs_Palette_01`, 3,200 | 20,000 |
| Palette colours | 23 | 64 |
| Drawn images | 19 (18 + the pool) | |
| Lights | 12 (8 torches, pool spot; her key, rim, staff) | 12 |
| Glow pieces / baked pools / flames / motes | 34 / 61 / 16 / 88 | apart |

The draft counts 84,978 triangles and 186 pieces. The difference: the kerb (384 triangles, r 126 to 127, 0.5 high) is under
`Primitives`, laid by the builder from the deck's own segments: its inner face is the lane band's edge, so any box round a
part of it reaches into lane 7. Pieces: a module is cut by what draws it (palette, one image, or one glow colour) and ring-shaped
groups are cut in sectors (below), so the export has more unique meshes and the wall's small repeats fewer placements.

## Lane band (r 70 to 126)

Read from `BossArenaConfig` (the export asserts the draft uses the same). A placed box passes when it is a sheet no higher than
0.3 over the deck, wholly above the dome's spring (83), or wholly inside 70 or outside 126 (nearest and farthest distance from
the arena's axis to the turned box; `Radii` on each row). A group that fails is split into the deck sheet, what is above the
spring and the rest, and the rest swept into ring sectors in frames turned to each sector. Result: **0 of 188 boxes cross**
(asserted by the export and again by the upload script).

- Stands (stands, aisles, balustrade, lantern clusters, drums): 28 sectors (palette, stand ring image, stone).
- Walkway (walk-ring image, r 127 to 141 at 0.5 high): 32 sectors. Its inner edge is 1 stud from the band, so sectors stay
  narrow; joining it with another image is not possible (one image a MeshPart).
- Wall: the small stone, frieze and motif repeats of every panel and landmark (r 150 and more) joined across modules into 17
  sectors (was 72 placements; this brought the count from 245 to 183).
- Glow: each glow colour joined arena-wide into sectors (23 Neon pieces).
- A level sheet's box is 0.05 thick in the table; the band check allows that 0.025 on the deck only. At the spring no box may
  dip under 83 (0.001 for rounding, as BossMageTests `c_spring_clear` and UiBossMage judge it): the dome's step ring, a level
  sheet lying exactly at 83 (the tread under the upper step, r 142.5 to 150, seen from below), is drawn from 82.975, so it is
  cut into 6 ring sectors of one mesh (`DomeSteps_Palette_01`, 32 triangles each, nearest 126.87), clear by their radii; it
  was one 300 by 300 box over the centre (2026-11-30, the Studio run of `ui_boss_mage_arena`; pieces 183 to 188).

## Glow (strike dim and REDUCED EFFECTS)

- `Glow.Tag = "MageArenaGlow"` on 34 Placed rows: 23 Neon meshes cut out of their modules (lamp glows `#FFB060` 5, lantern
  glows `#FFB45A` 11, the glow door `#FF8A2A` 5, blooms `#FFF0DC` 1.6; mesh `Glow = {Kind = "Neon", Color, Strength}`) and 11
  pieces whose image glows (windows' glass 1.5, seal 0.25, dial 0.3, flower beds 0.45; `Kind = "Image"`).
- `Effects.Pools`: 61 baked light pools as rows (CFrame, Size, Color, Strength, image `pool`, 64x64 with alpha): 48 lantern
  pools, 11 torch and window pools, 2 dim ones. Not meshes; the builder draws them as decals or additive cards.
- Lights carry `Role` (`Arena`: torches and pool spot; `Boss`: key, rim, staff); torches have `StrikeDim`.
- **Proposed** (not ruled): under her strike dim every tagged piece, pool and Arena light goes to 0.2 of its strength (the
  spec's torches "to about 20%"); under REDUCED EFFECTS the pools are hidden and the glow meshes drawn matt in their colour.

## Lights

Range 60 and Brightness (torches 2, pool spot 3, key 3, rim 2, staff 1.5) are **proposed**; the draft's watts, blend and colour
are kept under `Draft` in each row. Three are SpotLights (`Dir`, `AngleDeg`). No shadows. No sun (the draft has none).

## Check

`build/arena/mage_c/reimport_check.jpg` (1280x720 each side): left the approved `MageArenaV3C_01_event_cam.jpg`, right the
exported GLBs alone, placed from the table in a fresh build of the scene (her, runners, sky, motes kept), with the table's kerb,
flames, pools and lights. Mean difference 5.75 of 255; 2.9% of pixels over 24 apart. Looked at: walls, landmarks, arcade, stands,
blooms, lanterns, lanes and the broken dome match. Seen: the dome shell is a little darker and flatter (the draft's material
mottle is not exported). The first check showed a bright line round the dome's spring: the step ring there had been turned
face up like a floor sheet and was culled from below; a level sheet above 20 studs is now turned face down.

## Open points for the owner or the builder

1. Uploaded, but no Studio check; import turn, vertex colour and `DoubleSided` (95 of 143) untested in Studio.
2. The kerb as builder Parts, outside the piece count (as the King's ground ring). Owner's call if it should count.
3. The strike-dim fraction and the REDUCED EFFECTS behaviour above are proposed.
4. Light Range and Brightness, the floor collider, `CastShadow` (off for floor sheets and glow) are proposed.
