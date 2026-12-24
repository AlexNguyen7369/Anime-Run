# Biome dressing: run-by scenery, baked meshes and ambient motion

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/shared/BiomeDressing.luau`, `src/shared/BiomeMeshCodec.luau`, `src/client/BiomeAmbience.client.luau`,
`src/client/BiomeMeshes.client.luau`, `src/server/ServerTest/EnvironmentTests.luau`,
`src/server/ServerTest/Scenarios.luau` (`Scenarios.environment`, :12909).

Related specs (this one never contradicts them; they win on their topics):
- `docs/TRACKS_AND_BIOMES_SPEC.md` "Biomes": the biome list, the `BiomeThemes` + `BiomeDressing` pattern, the
  length-scaled budget, Track 1's torii gate, horizon offsets, night biomes.
- `docs/BIOME_ENVIRONMENT_SPEC.md`: terrain (3, incl. 3.2 snap and pads, 3.5 tunnel), meshes and the asset ledger (4),
  client atmosphere (5), performance and REDUCED EFFECTS (8), tests (10).
- `docs/WORLD2_SPEC.md` "Blender first": World 2's explicit draft placements and the import turn.

This spec covers only what the dressing builder and its two client helpers do. "IVS" names (Speedway, Forest, Docks,
...) are the theme keys kept from Idle Vehicle Simulator; players see only the anime display names (TRACKS_AND_BIOMES_SPEC
"Lengths", owner 2026-10-30).

## 1. Design rules this follows

- DD 4.9 (line 145-146): "Every track has an anime-inspired biome: one per series (Tracks 1-6, in series order) plus 4
  classic anime worlds (Tracks 7-10). Biomes follow section 5 (evoke, never copy logos or symbols)."
- DD 4.9 (line 151-154): "Full biome worlds (owner 2026-10-30): each track is a full world, not props along a road.
  The layers are code-generated Terrain + water, in-house uploaded meshes, per-zone client atmosphere (...) and
  ambient audio. Biome sky and light changes are client-local only; the server's `Lighting` stays untouched. Heavy
  layers follow the REDUCED EFFECTS setting."
- DD 4.25 (line 366): Tracks 6-10 build after join, "one track at a time (...), each build yielding inside: at least
  once per 200 props and no stretch over 0.1 s without a yield, an approved performance budget (owner 2026-11-30,
  approved as recommended)".
- DD 7 "Performance budgets" (lines 1091-1107, owner 2026-11-30, approved as recommended), the lines that touch
  dressing: line 1099 "No one-part Model wrappers around props."; line 1100 "`CanTouch` only on WinPads; flat road
  slabs cast no shadows; at most 3,500 shadow casters within 1,024 studs."; line 1101 "Lights: at most 24 within 256
  studs and at most 128 within 1,024 studs."
- DD 5 (line 1011-1014): no ripped model or texture; free Creator Store assets only with the IP check, scripts stripped,
  id and creator in the biome asset ledger.

## 2. Themes

- Track number to theme key (`EnvironmentTests.luau:24`): 1 Speedway, 2 Forest, 3 Docks, 4 Suburb, 5 PirateCoast,
  6 City, 7 Desert, 8 Snow, 9 Volcano, 10 Space. Display names (`EnvironmentTests.luau:27-38`) are the TRACKS_AND_BIOMES_SPEC
  "Biomes" working names (Leafwind Village ... Green Alien Planet).
- Each theme (`Shared/BiomeThemes[key]`) has `DisplayName`, `Ground` (Color, Material), `Sky` (Color tint), `Gate`
  (Color, Material, optional Glow, Skip, Index), and prop layers `Rhythm`, `Landmarks`, `Horizon`, optional `Scatter`,
  `Blocks`, `Particles`, `FightScene`, `Tunnel`, `Placed` / `Lights` / `Heroes` (World 2 drafts). Checked by
  `EnvironmentTests.luau:559-582`.
- A prop def has `Name`, `Size`, `Parts` (fallback parts), and optional `Mesh` (ledger key), `Hero`, `At`, `Pad`,
  `Glow`, `Tag`, `CastShadow`, `ImportTurn`.
- No real character, series or place names in theme data, and no asset id inherited from IVS
  (`EnvironmentTests.luau:584-606`; DD 5).

## 3. Build (`BiomeDressing.Build`, `src/shared/BiomeDressing.luau:942`)

Deterministic: the same inputs give the same prop names and CFrames (no randomness; `hash` at :634 gives variety;
pinned by `deterministic_<n>`, `EnvironmentTests.luau:618-624`).

Order of work inside one track:
1. An `Environment` folder under the track model; attribute `Biome` set (:948-951).
2. Ground tiles take the theme colour and material and sit `GROUND_STEP` lower per track number, so neighbouring
   grounds do not z-fight (:956-966, :31).
3. Gate (Layers 4, below), unless `Gate.Skip` (Track 1: the plaza torii is its gate, owner 2026-10-30; the pagoda gate of design doc 4.43 "Sakura Dojo Hub" item 1 stands in for it from 2026-11-30) (:992).
4. World 2 explicit placements and draft lamps (`placed`, :787; WORLD2_SPEC "Blender first").
5. Pinned heroes (`At`), then Track 7's fight scene, then landmarks at corners, crests and every `Landmarks.Every`
   waypoints, and horizon pieces at corners and every `HORIZON_EVERY` waypoints (:1004-1129).
6. Rhythm, blocks and scatter share what budget is left (:1131-1157).

### Layers

| Layer | Name prefix | Where | Code |
|---|---|---|---|
| 4 Gate | `Gate` (posts, beam, sign) | waypoint `GATE_INDEX` = 4 or `Gate.Index`; on a tunnel track, before the portal | :553-631 |
| Landmarks | `Landmark_<i>` | corner outsides, crests, every `Every` waypoints; glow and particles | :1100-1122 |
| Horizon | `Horizon_<i>` | corner insides and every `HORIZON_EVERY` = 30 waypoints | :1103, :1123-1129 |
| Rhythm | `Rhythm_<i>L/R` | both sides every `Every` waypoints (step widened when the share is short) | :1132-1150 |
| 7 Scatter | `Scatter_<tag>`, `Patch_<tag>` | between `Near` and `Far` from the road edge, 4 interleaved passes | :641-696 |
| 8 Particles | `BiomeParticles` | one per landmark, on its first part | :120-147, :287-289 |
| 9 Blocks | `Block_<slot><L/R><row>` | street-wall rows every `Spacing` studs, `Rows` deep, no overlaps | :717-770 |
| Placed (World 2) | `Placed_<k>`, `Lamp_<i>` | the approved Blender draft's positions | :787-884 |
| Fight scene (Track 7) | `FightScene` | the tunnel bay covering `At` | :1385 on |

- Gate sign: a `GateSign` part with `GateSignGui` on the face toward the oncoming runner and one `Biome` label, the
  display name in upper case (:517-551). The recommended-Speed line is retired with the Speed stat (DD 4.13, owner
  2026-11-01).
- Tunnel track (Track 7, BIOME_ENVIRONMENT_SPEC 3.5): props stand inside the walls or on a bay platform unless their
  layer has `Surface = true`; no ground patches inside a tunnel (:971-990, :666).

### Rules

| Value | Number | Status | Code |
|---|---|---|---|
| `CLEARANCE`: studs every prop keeps from any road, wall, checkpoint, pad or spawn-area part | 8 | **proposed** | :16 |
| `BUDGET`: BaseParts per `BUDGET_STUDS` of track, never below `BUDGET` | 1200 per 3000 | **placeholder** (owner 2026-10-27, length-scaled 2026-10-30; TRACKS_AND_BIOMES_SPEC "Biomes") | :17-18, :970 |
| Budget cost of a prop | 1 for an uploaded mesh known to load, else its parts (+1 for most layers) | as BIOME_ENVIRONMENT_SPEC 4.5 "a mesh counts as 1 part" | :151-155 |
| Shares of the leftover budget | Rhythm 0.35, Blocks 0.35, Scatter the rest (Rhythm 0.5 without Blocks); a theme may set `Shares` | **proposed** | :50, :1133-1134 |
| `SCALE` (Scale) | Landmarks x1.75, Horizon x2, Scatter x1.5; Rhythm and gate x1 | **placeholder** (owner 2026-10-27) | :20 |
| Horizon fit | `HORIZON_FIT` 1, 0.75, 0.5, 1/3 of Offset; if none fits, the piece shrinks by 0.25 steps toward x1 | **proposed** | :35, :1026-1032 |
| `GATE_HEIGHT` | 28 studs; sign 8 studs tall, at most 48 wide | **proposed** | :21, :517, :616 |
| `PARTICLE_MAX_RATE` | 8 per second per landmark emitter | **placeholder** | :22, :136 |
| Landmark glow | PointLight Range 24, Shadows off | **proposed** | :280-286 |
| Gate glow | PointLight Range 30, Shadows off | **proposed** | :622-628 |
| `PLACED_LIGHTS` (World 2 draft lamps per track) | 48, brightest first; Range clamp(sqrt(W)/8, 8, 60), Brightness 1.5 | **placeholder** | :774, :873-874 |
| `LAMP_REACH` | 4 studs | **placeholder** | :786 |
| `PATCH_THICKNESS` | 0.2 studs, no shadow | **proposed** | :36, :674-680 |
| `HERO_STRAIGHT` (hero spot) | straights of 200+ studs or corner exits | BIOME_ENVIRONMENT_SPEC 4.3 | :39, :467-470 |
| `YIELD_EVERY` | a yield every 200 props placed | DD 4.25 (fixed, owner 2026-11-30) | :161, :295-299 |

- City skyscrapers (Track 6): the old IVS rule (detailed part-built towers, 25+ parts, glass bands, neon crown) is
  retired; Track 6's heroes are uploaded meshes with a part fallback, and Track 6 keeps one street-wall row (owner
  2026-11-03) (`EnvironmentTests.luau:805-808`, :1138-1139). Track 6 has no particles (BIOME_ENVIRONMENT_SPEC 7).
- Night biomes (4, 5, 9) and Track 7 tint only their own props and ground; dressing creates no Atmosphere, Sky or
  Clouds and never changes `Lighting` (TRACKS_AND_BIOMES_SPEC "Biomes"; DD 4.9).

### Every prop

- One `Model` per prop (`place`, :202-301), base centre on the ground, -Z facing the road.
- Every BasePart is Anchored, `CanCollide`, `CanTouch` and `CanQuery` false (`visual`, :112-117). Lights have
  `Shadows = false`.
- Shadows: a prop casts a shadow only when its size is over 30 studs across, unless the def sets `CastShadow`
  (:272-279; BIOME_ENVIRONMENT_SPEC 8).
- Heroes (`Hero = true`): attribute `Hero`, `Pinned` when `At` is set; `ModelStreamingMode = Atomic`, LevelOfDetail SLIM
  (StreamingMesh fallback), cloned from `ReplicatedStorage.HeroLodTemplate` (:203-205, :227-242; BIOME_ENVIRONMENT_SPEC
  4.3).
- Attributes for later steps: `Tunnel` (snap leaves it), `Pad` (snap levels a pad), `ImportTurn` (World 2 draft mesh,
  turned 180 degrees about Y by `MeshCFrame`, :192-200), `PlacedGroup`, `BasePivot` (ambient motion rest pose).

## 4. Prune (`BiomeDressing.Prune`, :1330)

- Runs after the chain is built (`Main.server.luau:255-259`) and twice for each late track
  (`Main.server.luau:528-529`).
- Removes every `Environment` child whose parts, each grown by `CLEARANCE` in its own axes, touch a blocker: any track's
  `Road`, `Walls`, `Checkpoint` and `WinPad`, and the spawn area (`extra`, tested as vertical columns at any height)
  (:1207-1318).
- World 2 draft placements (`Placed_`) skip every track's Road and Walls (the draft has its own 24+ stud clearance,
  owner 2026-11-23 / 2026-11-24) but still keep off checkpoints, pads and the spawn area; the pieces of one cut prop go
  together (:1320-1355).
- Pinned by `EnvironmentTests.luau:843` on (a probe on Track 1's road is pruned, one high above survives) and the
  `clearance_value` check (:528).

## 5. Snap to terrain (`BiomeDressing.SnapToTerrain`, :1631)

Follows BIOME_ENVIRONMENT_SPEC 3.2. Summary of what the code does:
- Pinned heroes first: pushed out of a road corridor (steps of `SNAP_SLIDE_STEP` = 4 up to `SNAP_SLIDE_MAX` = 24 studs),
  raised to the natural height at their centre on a levelled pad; kept at the base if raised into a road's clearance
  (:1644-1714).
- Then two passes, padded props (houses, pad grown by `PAD_MARGIN` = 4 studs) before the rest. Each prop is lifted to the
  ground under its footprint (at most `SNAP_SINK` = 1 stud below its centre ground; a landmark may overhang at most
  `SNAP_OVERHANG` = 6 studs). A prop that does not fit slides toward its road; if it still does not fit it is removed,
  except a hero while its biome has `HERO_FLOOR` = 2 heroes or fewer, or a pinned hero (:1724-1934).
- Tunnel props and draft placements stay where built.
- All five snap values are **placeholder** in the code (:40-46) except `HERO_FLOOR` (owner 2026-10-31, BIOME_ENVIRONMENT_SPEC
  3.2).

## Assets

Two mesh paths, both with a part fallback so the world is complete with no assets (BIOME_ENVIRONMENT_SPEC 4.2).

1. Uploaded meshes (lane A/B/D, BIOME_ENVIRONMENT_SPEC 4.1-4.4): a def with `Mesh = "<AssetKey>"` gets one MeshPart from
   `BiomeDressing.Assets` (the server registry `Server/BiomeAssets`, set at `Main.server.luau:64`) when its ledger row is
   usable; otherwise its `Parts` are built (:210-223, :243-257).
2. Baked EditableMesh props (lane C, near the camera only):
   - Data: `Shared/BiomeMeshData/<Biome>` modules, read by `BiomeDressing.MeshFor` (:52-61). Format
     (`BiomeMeshCodec.luau:3-4`): base64 of u16 vertex count, u16 index count, per vertex int16 x, y, z in 1/256 stud and
     u16 u, v, then u16 triangle indices; written by `blender/biomes/export_biome_props.py`.
   - The server builds the fallback parts plus an invisible `MeshBounds` box at the mesh's real size, sets attribute
     `Mesh = "<Biome>_<Prop>"` and tags the model `BiomeMesh` (:258-271). A baked mesh keeps its proportions, scaled to
     the def's height (`footprint`, :63-67).
   - `BiomeMeshCodec.Build` decodes the data into an EditableMesh centred on its box, with flat per-face normals, skips
     degenerate triangles, and copies it to a fixed-size mesh to save the client's editable memory budget; it returns
     nil when the budget is full (`BiomeMeshCodec.luau:36-85`).
   - `Client/BiomeMeshes` builds a mesh only while a prop using it is within `LOAD_DISTANCE` = 1024 studs of the
     camera, nearest first, checked every `REFRESH` = 0.25 s; it destroys the mesh when no prop is in range and shows
     the fallback parts everywhere else or when the budget is full (`BiomeMeshes.client.luau:26-27`, :150-203). The
     shown MeshPart is non-colliding, casts a shadow only over 30 studs across, and is tagged `BiomeAsset` so
     REDUCED EFFECTS turns its shadow off (:112-115, :127-140).
   - Today `BiomeMeshAssets` is empty and `Shared/BiomeMeshData` holds only `.gitkeep`: every anime prop is built from
     parts or uploaded meshes, so this path is dormant (`BiomeMeshAssets.luau:2-3`; IVS meshes removed, DD 5).
3. Loading at high speed (DD 4.18): `Client/BiomeMeshes` also preloads each usable Texture and Skybox ledger id of the
   camera's zone and the next track once (`PRELOAD_POLL` = 1 s), and while the camera focus moves between 150 studs/s
   and 1.5 x `MAX_CRUISE` it requests streaming `STREAM_LEAD` = 1.5 s ahead every 0.25 s
   (`BiomeMeshes.client.luau:28-88`). These match BIOME_ENVIRONMENT_SPEC 8 (placeholders).
4. Triangle caps checked by the test: at most 20,000 triangles and 60,000 vertices per baked mesh
   (`EnvironmentTests.luau:102-103`; BIOME_ENVIRONMENT_SPEC 4.3 "Up to 20k triangles", placeholder).

## Ambient motion

`Client/BiomeAmbience` (`src/client/BiomeAmbience.client.luau`) moves tagged props on each client only; the server's
copies never move.

- A theme def with `Tag = "BiomeSpin"` or `"BiomeBob"` gets the tag and a `BasePivot` attribute, its rest pose
  (`BiomeDressing.luau:290-293`; updated after snapping, :1707-1709, :1928-1930).
- BiomeSpin: turns about its vertical axis. BiomeBob: bobs up and down and rocks, like a moored ship, phase offset by
  its X position (`BiomeAmbience.client.luau:84-92`).
- Only props within `AMBIENCE_DISTANCE` of the camera move; the near list is refreshed every `NEAR_INTERVAL`, and near
  props move every frame (:56-98). Parts that stream in later are moved to the current pose (:29-38).
- A model with attribute `ReducedStill` returns to rest once and stays still while the player's `ReduceEffects` is on
  (the World 2 plaza rift) (:8, :71-76). Other tagged props keep moving under REDUCED EFFECTS.
- As built (written into this spec by the owner 2026-12-24, "go ahead with your rulings to the questions"; rates **proposed**):
  - Only Models are moved: a tagged instance that is not a Model is ignored (:24). Untagging a model stops its motion
    (it is dropped from the list where it stands, :45-51).
  - The rest pose is the server's `BasePivot` when the model has one; it wins over the client's `GetPivot`, which is
    used only when there is no `BasePivot` (:28, :35-36).
  - The bob moves the model vertically only, over its rest pivot's x / z; the rock is a roll about the pivot's Z axis
    (:88-91).
  - A `ReducedStill` model moves again once `ReduceEffects` is off (:71-79). Returning to rest puts its parts back
    exactly at their rest pose (:72-75).
- Tested offline by `tools/lune/biome_ambience_test` (in `tools/lune/offline_suite`, 2026-12-21): spin and bob about
  BasePivot, near props only, ReducedStill at rest, late parts joining the current pose.

| Value | Number | Status | Code |
|---|---|---|---|
| `AMBIENCE_DISTANCE` | 300 studs | **proposed** | :15 |
| `SPIN_SPEED` | 0.6 rad/s | **proposed** | :16 |
| `BOB_HEIGHT` | 1.2 studs | **proposed** | :17 |
| `BOB_RATE` | 1.4 rad/s; roll 0.05 rad at 0.7 x the rate | **proposed** | :18, :91 |
| `NEAR_INTERVAL` | 0.25 s | **proposed** | :56 |

## 6. REDUCED EFFECTS hooks

Dressing builds everything on the server; the client switches the heavy layers (BIOME_ENVIRONMENT_SPEC 8):
- landmark emitters are tagged `BiomeEmitter` (`EMITTER_TAG`, `BiomeDressing.luau:23`, :145) and turned off;
- fight-scene beams and lights and World 2 draft lamps are tagged `BiomeEffect` (`EFFECT_TAG`, :1369, :877) and hidden
  or dimmed;
- baked meshes are tagged `BiomeAsset` and lose their shadow (`BiomeMeshes.client.luau:137`).

## 7. Acceptance (harness scenario `environment`)

`EnvironmentTests.environment` (`EnvironmentTests.luau:519`), registered as `Scenarios.environment`
(`Scenarios.luau:12909`). It builds the chain twice, unparented, and checks for every chain track:
- an `Environment` folder and the `Biome` attribute; the theme pieces of section 2;
- every BasePart anchored with `CanCollide`, `CanTouch` and `CanQuery` false;
- after `Prune`, no prop within `CLEARANCE` of any road, wall, checkpoint, pad or spawn-area part;
- the part count within the length-scaled budget (`EnvironmentTests.luau:919-920`);
- two builds give the same prop names and CFrames;
- a gate on the first straight with the biome sign facing the runner (Track 1: the torii within 150 studs; the pagoda gate once the Sakura Dojo Hub lands)
  (:926-985);
- landmarks, horizon, at least 10 scatter props and 5 flat patches on the ground after Prune (:104-110, :1026);
- particles: only `BiomeParticles`, one per landmark, Rate at most 8; Track 7's fight scene at most 12 emitters;
  Track 6 none (:1065-1106);
- Track 6 street wall: at least 60 blocks, no overlaps, 70% coverage of probes (:126-129, :1117);
- `Lighting`, its children, fog, colour shift and exposure unchanged, night biomes included (:1218-1219).

The on-demand dev scenarios `terrain_built` (:1339), `tunnel_clear` (:1521), `zone_switch` (:1618),
`server_lighting_unchanged` (:1721) and `assets_ip` (:1842) belong to BIOME_ENVIRONMENT_SPEC section 10.

## Open

- DD 7 line 1099: "No one-part Model wrappers around props." `place` wraps every prop in a `Model`, one MeshPart or one
  part included (`src/shared/BiomeDressing.luau:202-301`), and each ground patch is a one-part `Patch_` Model
  (:682-685). BIOME_ENVIRONMENT_SPEC 8 still says "Dressing models default to `Nonatomic`". Ruling "Perf: Model
  wrappers" (PERF-04, owner 2026-11-30); code fix not landed.
- DD 4.25 line 366 and DD 7 line 1095-1096: a late track build yields "at least once per 200 props and no stretch over
  0.1 s without a yield". `Prune` (:1330-1358) and `SnapToTerrain` (:1631-1936) never yield, and each rebuilds the
  blocker grid; the only yield is in `place` (:295-299). Ruling "Perf: late track build" (PERF-02, owner 2026-11-30);
  code fix not landed.
- DD 7 line 1101: "Lights: at most 24 within 256 studs and at most 128 within 1,024 studs." The dressing adds a
  PointLight per glowing landmark (:280-286), one on each glowing gate (:622-628) and up to `PLACED_LIGHTS` = 48 draft
  lamps per World 2 track (:774, :848-882) with no count against that budget. The audit's over-budget counts come from
  Track 7's tunnel strips (PERF-06); whether dressing lights alone stay inside the budget is not measured. Question for
  the owner: should `PLACED_LIGHTS` and landmark glows be capped by the 24 / 256 budget?
- `src/shared/BiomeMeshData/` holds only `.gitkeep` and `BiomeMeshAssets` is empty, so the EditableMesh path
  (`BiomeMeshes.client.luau`, `BiomeMeshCodec.luau`) is dormant code shipped to every client (audit T-21). No DD rule
  is broken; question for the owner: keep it for lane C or remove it.
