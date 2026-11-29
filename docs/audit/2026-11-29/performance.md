# Anime Run: performance and optimization audit

Commit a1e72285, read-only. Dimension: per-frame work, instance and effect budgets, replication, load time, long idle
sessions, phone-class devices, server and client.

## Summary

| Severity | Count |
|---|---|
| critical | 0 |
| high | 2 |
| medium | 8 |
| low | 7 |

No finding breaks the game on a desktop. The two high findings are both one-off stalls: a client freeze the first
time a runner is drawn (PERF-01) and server freezes while Tracks 6-10 build behind a fresh server (PERF-02). The
medium findings are budget items that add up on a phone: always-replicated instances, shadow casters, lights,
terrain volume, fog overdraw and uncapped runner particles.

Per-frame Luau is in good shape overall. Most HUD loops write only on change, effects have budgets
(`TrackFxConfig.Budget`, `BiomeDressing.BUDGET`, `EdgeHaze.ZONE_PARTS_MAX`), server tables keyed by player are weak, and
remote traffic is small at the intended server size.

## How the numbers were taken

Nothing ran in Studio. Engine-side costs (frame time, GPU, network bytes) are therefore traced or plausible, never
measured. Offline numbers come from copies of `tools/lune/biome_harness.luau` cut after the build, prune, terrain
prepare and snap steps, with a counting block appended. The mesh stand-in in those copies sets the same flags as
`Server/BiomeAssets.Clone` (anchored, no collide, no touch, no query, `CastShadow = size.Magnitude > 30`).

| Script (in this folder) | What it prints |
|---|---|
| `census3_harness.luau` | per-track and total instance, class, flag and tag counts; parts, shadow casters, lights and emitters within 1,024 and 256 studs of road samples every 400 studs; route waypoints |
| `perf_models_chunks.luau` | Model wrappers by part count; terrain chunks beyond `SKIRT` |
| `perf_haze_terrain.luau` | edge-haze panels and fog parts per zone; terrain box, chunk count, `TerrainShape.Column` cost on 40 sampled chunks |
| `perf_late_build.luau` | no-yield time of `Prune` + `Prune` + `SnapToTerrain` for one target track |
| `perf_routeof_bench.luau` | `RunnerVisual.RouteOf`'s lookup loop for n = 1,000 to 8,548 |

Outputs: `census3_w1.txt`, `census3_w2.txt`, `census2_w1.txt`, `census_w2.txt`, `perf_*_w1.txt`, `perf_*_w2.txt`.

Limits of these numbers:
- Lune times are from a machine under load (load average about 6.5) and Lune's Instance bridge is slower than the
  engine's. Use them for shape and ratio, not as engine milliseconds.
- World 2 props are uploaded meshes. The harness counts each as one part; triangle counts are not known offline.
- `Players.MaxPlayers` is not in the repo. `docs/OWNER_QUESTIONS.md:28` says 7 is needed and that Edit mode read 60.
  Findings that scale with players give both.

World census (after prune and snap):

| | World 1 | World 2 |
|---|---|---|
| Instances under `Workspace.Track` | 55,485 | 30,170 |
| BaseParts | 39,791 | 16,892 |
| Models | 14,045 | 13,023 |
| Road / Walls / Supports / Tunnel parts | 5,704 / 11,408 / 722 / 3,087 | 1,186 / 2,372 / 0 / 0 |
| Lights (PointLight + SurfaceLight) | 94 + 1,150 | 158 + 0 |
| ParticleEmitters (server-built) | 274 | 0 |
| Route waypoints, length | 8,548, 97,204 studs | 8,196, 97,832 studs |
| Worst parts within 1,024 studs of a road sample | 6,876 (mean 3,706) | 1,680 (mean 676) |
| Worst lights within 1,024 / 256 studs | 482 / 73 | 37 / 11 |

## Findings

### PERF-01 (high): quadratic route lookup freezes the client once, and allocates every frame until then

- **Where**: `src/client/RunnerVisual.luau:240-266` (`RouteOf`), fed by `src/server/RaceService.luau:131-157`
  (`routeName`).
- **Cost**: the server publishes the race path as one `Vector3Value` per waypoint, named "1" to "n". `RouteOf` then
  calls `folder:FindFirstChild(tostring(i))` for i = 1..n. `FindFirstChild` scans children in order, so the loop makes
  about n²/2 name comparisons: 36.5 million for World 1's 8,548 waypoints (33.6 million for World 2's 8,196), in one
  frame. Lune run of the same loop: 10.7 ms at n = 1,000, 33.3 ms at 2,000, 148.9 ms at 4,000, 893 ms at 8,548. A
  single pass over `GetChildren()` took 27 ms for the same folder.
- Before the folder is complete, line 251 calls `#folder:GetChildren()` on every call. `RunnerView` calls `RouteOf`
  once per runner per render step, and again per PreSimulation step for the local runner
  (`src/client/RunnerView.client.luau:238`); `PowerUpView` retries every 0.25 s. Each call builds a table of up to
  8,548 entries and throws it away.
- **When it bites**: every client, once per session, the first frame after the route finishes replicating while a
  runner is in view. That is normally the first Auto Race press. Worst on phones, where the join is also the slowest.
- **Confidence**: measured for shape (Lune), traced for the engine. The quadratic growth is certain; the engine's
  absolute time is not measured.
- **Test**: `ui_route_build`, new file `src/client/UiTest/UiPerf.luau`, limits in `UiSpec.Perf`, fixture in
  `Server/ServerTest/UiTestSetup.server.luau` beside `RUN_VISUAL` (which already publishes a route folder of its own).
  - Setup: the fixture publishes two folders in `ReplicatedStorage.RunRoutes`: `UiPerfRouteHalf` with 4,274 waypoints
    and `UiPerfRouteFull` with 8,548 (the live route's count, read from `RaceService.GetRoute().Path.WorldWaypoints`),
    and `UiPerfRoutePartial` with 8,000 children and `Count = 8,548`.
  - Steps: wait until both full folders have every child. Time `RunnerVisual.RouteOf("UiPerfRouteHalf")` and
    `RunnerVisual.RouteOf("UiPerfRouteFull")` with `os.clock`, best of 3 fresh names each. Then time 200 calls of
    `RouteOf("UiPerfRoutePartial")`.
  - Asserts: `route_build_linear`: full time ≤ 3 × half time (`UiSpec.Perf.RouteScaling = 3`). A linear build gives 2;
    the current loop gives 4 or more (6 in Lune). The ratio is independent of the machine. `route_partial_cheap`: the
    200 partial calls total ≤ 2 ms (`UiSpec.Perf.RoutePartialSeconds = 0.002`), 10 µs each, which is an attribute read
    and a count compare; today each call copies 8,000 children.
- **Fix in one line**: read the children once into a table indexed by `tonumber(child.Name)`, and track arrival with
  `ChildAdded` instead of `GetChildren()` per call.

### PERF-02 (high): each late track's prune and snap runs without a yield while players race

- **Where**: `src/server/Main.server.luau:263-285` (the loop for Tracks 6-10), calling
  `src/shared/BiomeDressing.luau:1211` (`Prune`, twice) and `:1487` (`SnapToTerrain`). The only `task.wait` in
  `BiomeDressing` is the one in `place` (line 267).
- **Cost**: per late track the loop calls `Prune`, `Prune` and `SnapToTerrain` back to back. Each call rebuilds the
  blocker grid from every built track's road, wall and pad part (`clearance`, line 1159: about 18,000 parts in World 1)
  and then tests every prop of the target, with no yield. Lune times for exactly that sequence on one target:

  | Track | Props | Prune x2 | Snap | Total, no yield |
  |---|---|---|---|---|
  | 6 | 649 | 1.18 s | 22.58 s | 23.76 s |
  | 7 | 977 | 1.32 s | 1.80 s | 3.11 s |
  | 8 | 2,113 | 1.26 s | 5.58 s | 6.84 s |
  | 9 | 4,296 | 1.19 s | 10.33 s | 11.52 s |
  | 10 | 4,186 | 1.23 s | 7.65 s | 8.88 s |

  The engine is faster than Lune, by a factor this audit did not measure. At 10 times faster the stalls are 0.3 to
  2.4 s each, five times per server start.
- **When it bites**: the first minute of every fresh server, after players are let in (design doc 4.25 "Build after
  join"). Every run's rail jumps by the stall (`RaceService.luau:686-689` uses wall-clock time for this reason), no
  remote is answered, and attribute publishes stop.
- **Confidence**: measured offline for the missing yield and the cost shape; engine magnitude plausible.
- **Test A (Studio)**: `track_build_stall`, in `src/server/ServerTest/TrackLoadTests.luau`, registered as
  `Scenarios.track_build_stall` beside `track_loading`.
  - Contract added to that file's header: every `Workspace.Track.<name>` gets attribute `BuildStall`, the longest
    stretch in seconds (`os.clock`) that its build, prune and snap ran between two yields.
  - Steps: wait for `BuiltAt` on all 10 tracks (`BUILD_TIMEOUT`, as `track_loading` does), read `BuildStall`.
  - Asserts: `live_track_<n>_build_stall` for n = 6..10: `BuildStall <= 0.1`. Reason: 0.1 s is
    `RaceService.PUBLISH_INTERVAL`, and the runner contract allows at most 0.25 s between `RunDistance` updates; a
    0.1 s stall plus one publish period stays inside it. Red today: the attribute does not exist.
- **Test B (offline)**: a `LATEBUILD CHECKS pass=<n> fail=<n>` block in `tools/lune/biome_harness.luau`, after the snap.
  - Steps: count `task.wait` calls (the harness already supplies `task`) during `BD.Prune(models, { spawnArea }, { m })`,
    `BD.Prune({ m }, nil, others)` and `BD.SnapToTerrain(models, { m })` for each of Tracks 6-10.
  - Assert: yields ≥ `math.floor(props / BiomeDressing.YIELD_EVERY)` per track (YIELD_EVERY = 200, the build's own
    rule). Red today: 0 yields for 649 to 4,296 props.
- **Fix in one line**: yield every `YIELD_EVERY` props inside `Prune` and `SnapToTerrain` and build the blocker grid
  once per late track.

### PERF-03 (medium): the whole terrain is rewritten on every server start

- **Where**: `src/server/TerrainBuilder.luau:45-107` (`writeChunk`) and `:143-196` (`Build`);
  `src/shared/TerrainShape.luau:27` (`SKIRT = 900`) and `:537-538` (the box).
- **Cost**: World 1's box is 10,161 × 10,136 studs: 1,600 chunks of 256 studs, 6,553,600 columns, an estimated 36.5
  million voxels (mean 22,835 per sampled chunk). Each chunk is one frame of work: 4,096 `TerrainShape.Column` calls
  (22 ms per chunk in Lune, 35 s for the world), 64 × (2 + 2 × layers) table allocations (about 900 for 6 voxel layers), and one
  `WriteVoxels`. One `TerrainProgress` attribute write per chunk replicates to every client. 225 of the 1,600 chunks
  (14%) lie wholly beyond `SKIRT` of every road and are written anyway because the box is a rectangle.
  World 2's box is 9,680 × 10,440 studs: 1,596 chunks, 6,537,216 columns, an estimated 6.9 million voxels (flatter
  land), 27 ms per chunk and 44 s of `Column` in Lune.
- **When it bites**: about 1,600 consecutive heavy server frames on every fresh server, overlapping the join and
  PERF-02. The spec's budget is "at most 45 s on the Studio server" (`docs/BIOME_ENVIRONMENT_SPEC.md:145`), and the
  only record of it is a `print`.
- **Confidence**: measured for counts; traced for the per-frame cost; whether 45 s is met is not known.
- **Test A (Studio)**: `terrain_budget`, in `src/server/ServerTest/EnvironmentTests.luau`, registered as
  `Scenarios.terrain_budget`.
  - Contract: `ReplicatedStorage` attributes `TerrainBuildSeconds` (the value the `[TERRAIN] built in` print already
    computes) and `TerrainMaxStep` (longest single `writeChunk`, seconds).
  - Asserts: `terrain_within_budget`: `TerrainBuildSeconds <= 45` (the spec's number). `terrain_step_bounded`:
    `TerrainMaxStep <= 0.05` (three 60 Hz frames, half of `PUBLISH_INTERVAL`). Red today: neither attribute exists.
- **Test B (offline)**: `TERRAIN CHECKS` block in `tools/lune/biome_harness.luau` after `TS.Prepare`.
  - Assert: chunks whose centre is farther than `SKIRT + 40 + 64 + 181` studs (skirt, road half-width and clearance,
    `POLY_STEP`, chunk half-diagonal) from every `ZonePolyline` point = 0. Red today: 225 (World 1).
- **Fix in one line**: skip chunks beyond the skirt of every road, and write far zones on demand or ship them saved.

### PERF-04 (medium): one always-replicated Model per prop

- **Where**: `src/shared/BiomeDressing.luau:171-270` (`place`).
- **Cost**: every prop is wrapped in a Model. With `StreamingEnabled`, parts stream by distance but default Models are
  sent to every client at join and stay (the code relies on this: `src/client/TrackFx.luau:495` "the model itself
  always replicates; its parts may not"). World 1 has 14,045 Models under `Workspace.Track` and World 2 has 13,023.
  Before the snap, 12,781 of World 1's 15,131 Models held exactly one BasePart; 12,706 of those are neither a hero nor
  tagged. World 2 has 13,023 Models for 13,191 Environment parts (13,004 of
  them meshes), so nearly every Model there wraps one mesh. Each carries a name and up to five attributes (`Pad`, `Tunnel`, `ImportTurn`, `PlacedGroup`,
  `BasePivot`).
- **When it bites**: join payload and client memory for the whole session, including Tracks 6-10 that the player may
  never reach; the late tracks' Models arrive in bursts during the first minute. `TrackFx` walks them all once a second
  (PERF-16).
- **Confidence**: measured for counts; traced for the replication rule.
- **Test (offline)**: `MODEL CHECKS` block in `tools/lune/biome_harness.luau` after the snap.
  - Assert per track: Models with exactly one BasePart descendant, no `Hero` attribute and no `BasePivot` attribute
    = 0. Reason: such a wrapper adds one unstreamed instance per prop; its attributes can sit on the part. Red today:
    12,706 (World 1).
- **Test (Studio, measurement)**: `ui_join_instances` in `UiPerf.luau`: on a client that has not left the plaza,
  count descendants of `Workspace.Track` models whose `Number` is 6 or more; assert ≤ 500 per track
  (`UiSpec.Perf.FarTrackInstances`; a track's folders, road model and heroes), today 2,700 to 12,900 in World 1.
- **Fix in one line**: place single-part props as bare parts with the attributes on the part.

### PERF-05 (medium): road, wall, support and tunnel parts keep default CastShadow, CanTouch and CanQuery

- **Where**: `src/shared/TrackBuilder.luau:316-328` (`newPart`) used for Road, Walls and Supports at `:448-503`;
  `src/shared/Tunnel.luau` (`newPart` users; only light strips and bands turn flags off at `:525` and `:575-576`).
- **Cost** (World 1): 19,441 parts have `CanTouch = true` (Road 5,704, Walls 11,408, Supports 722, Tunnel 1,473). Only
  win pads, the start pad and world gates have a `Touched` listener (`MoneyService.luau:137`,
  `RunnerService.luau:572`, `WorldTravel.luau:413`). 27,149 parts cast shadows: Walls 11,408, Road 5,704, Tunnel
  1,937, Environment 7,234. A flat road slab stands 1 stud out of the terrain (`ROAD_THICKNESS = 2`,
  `GROUND_TOP = -1`); 5,704 road slabs less 722 supports leaves about 4,980 flat ones. Worst shadow-caster count
  within the 1,024-stud streaming radius: 4,980 (Track 3), mean 2,575.
- World 2: 3,691 parts with `CanTouch = true` (Road 1,186, Walls 2,372); 14,294 shadow casters, 10,593 of them
  Environment meshes (81% of the 13,004 mesh props are over 30 studs across, so they cast); worst within 1,024 studs:
  1,520.
- **When it bites**: shadow-map rendering on any device with `GlobalShadows` on (the default; REDUCED EFFECTS is the
  only switch), every frame on every track. `CanTouch` costs broad-phase pairs only where an avatar walks on a track.
- **Confidence**: measured for counts; plausible for GPU cost.
- **Test (offline)**: `FLAG CHECKS` block in `tools/lune/biome_harness.luau`.
  - Asserts: `touch_only_on_pads`: BaseParts with `CanTouch = true` under each track model = parts tagged `WinPad`
    (10 in all). Red today: 19,441. `flat_road_no_shadow`: `Road` parts with no `Support<i>` sibling and
    `CastShadow = true` = 0. Red today: about 4,980. `shadow_casters_in_radius`: worst count within 1,024 studs of
    any 400-stud road sample ≤ 3,500 (today's worst less the flat road slabs' share), red today at 4,980.
- **Fix in one line**: set `CanTouch = false` in `newPart` and `CastShadow = false` on unsupported road slabs.

### PERF-06 (medium): 1,150 SurfaceLights in Track 7's tunnel, and a per-frame flicker scan

- **Where**: `src/shared/Tunnel.luau:560-600` (strip every `LightEvery = 24` studs plus side rows);
  `src/client/BiomeEnvironment.client.luau:649-663` (flicker).
- **Cost**: World 1 Track 7 has 3,087 tunnel parts and 1,150 `SurfaceLight`s (tag `TunnelLight` = 1,150). Worst light
  count within 1,024 studs of a road sample: 482 (from Track 5, beside the tunnel); within 256 studs: 73 (Track 7).
  World 1's mean within 1,024 studs is 164. The flicker handler runs every Heartbeat over one strip in 11 (about 105
  strips): `FindFirstChildOfClass`, a distance, `GetAttribute`, `math.noise`, and for strips within 300 studs two
  property writes per frame.
- **When it bites**: Track 7 and the tracks beside it. Each streamed-in light is a light-grid update, and a flicker
  write re-lights its voxels.
- **Confidence**: measured for counts; plausible for render cost.
- **Test (offline)**: `LIGHT CHECKS` block in `tools/lune/biome_harness.luau`.
  - Asserts: `lights_near`: Light instances within 256 studs of any road sample ≤ 24. Reason: one ceiling row over
    the 512-stud diameter is 512 / 24 = 21 strips, plus 3 scene lights. Red today: 73. `lights_in_radius`: within
    1,024 studs ≤ 128 (one row over 2,048 studs is 85, plus landmark lamps). Red today: 482.
- **Fix in one line**: one light per several strips (the strips are Neon and read as lit already), and flicker by
  toggling on a timer instead of scanning every frame.

### PERF-07 (medium): World 2's edge fog is nine nested transparent walls with no reduced-effects switch

- **Where**: `src/client/EdgeHaze.client.luau:53-87` (`build`), `src/shared/EdgeHaze.luau:17-33`.
- **Cost**: each panel is drawn as 9 full-height layers (`EdgeHaze.Layers()` = 9), each up to 1,024 studs long and 153
  to 233 studs tall, 0.3 studs apart, on both sides of the track. Every pixel that looks at the band is blended up to
  9 times, and the band is built to fill the horizon from the run camera. Measured for World 2: 14 to 44 panels per zone, so 126 to 396 fog parts (Track 8 is the largest), well under
  `ZONE_PARTS_MAX = 1,500`; one layer of Track 8's band is 6.3 million square studs of wall (a mean panel is about
  620 × 233 studs), 57 million with the 9 layers stacked. The script is not in the list
  of files that read `ReduceEffects` or `UiMotion.Reduced`, so REDUCED EFFECTS does not thin it.
- **When it bites**: every frame on every World 2 track, on fill-rate-limited GPUs (phones).
- **Confidence**: traced for the layer count and the missing switch; measured for part counts; plausible for GPU cost.
- **Test (offline)**: extend the existing `EDGE CHECKS` block in `tools/lune/biome_harness.luau` (line 1125 on).
  - Assert: `edge_layers_reduced`: `#EdgeHaze.Layers(true)` (a new `reduced` argument) ≤ 3. Reason: 3 layers keep a
    solid base, one soft step and the top fade, a third of the overdraw. Red today: the function takes no argument
    and returns 9.
- **Test (Studio)**: `ui_edge_haze_reduced` in `UiPerf.luau`: in World 2 on Track 8, set `ReduceEffects = true`,
  wait 1 s, assert `#Workspace.EdgeHaze:GetChildren()` ≤ a third of the count before. Red today: unchanged.
- **Fix in one line**: build fewer layers when `ReduceEffects` is on.

### PERF-08 (medium): a Lua callback on every instance that enters or leaves Workspace

- **Where**: `src/client/SidekickUi.client.luau:349-355` (`workspace.DescendantAdded` and `DescendantRemoving`,
  connected for the whole session).
- **Cost**: two handlers run for every instance streamed in or out, to keep a set of BillboardGuis. World 1 has 0.41
  parts per stud of route (39,791 / 97,204), so a runner at `RaceConfig.MAX_CRUISE` (800 studs/s) streams about 330
  parts in and 330 out per second, more on Tracks 8-10 (0.6 parts per stud and above), plus lights, emitters, every
  rebuilt runner copy, power-up rings and fog parts. That is 700 to 1,000 callbacks a second for a set that changes a
  few times a minute.
- **When it bites**: all session long while racing, worst at high cruise on the late tracks.
- **Confidence**: traced; the rate is derived from measured counts.
- **Test (Studio)**: `ui_stream_churn` in `UiPerf.luau`.
  - Setup: two folders of 4,000 anchored, non-colliding Parts each, built unparented.
  - Steps: for each of 10 rounds, time `folder.Parent = target; task.defer(resume); coroutine.yield()` and then the
    same for `folder.Parent = nil`, once with `target = workspace` and once with a `WorldModel` in `ReplicatedStorage`
    (no workspace signal reaches it).
  - Assert: median workspace time ≤ 1.5 × median WorldModel time + 1 ms (`UiSpec.Perf.StreamHookRatio`). Reason:
    with no global hook the two differ only by the engine's own work. Red today by the cost of 8,000 handler
    resumptions per round. This is a measurement with real noise; run it with Studio in front.
- **Fix in one line**: tag the world's BillboardGuis where they are made and read `CollectionService:GetTagged`.

### PERF-09 (medium): every runner is posed every frame at any distance

- **Where**: `src/client/RunnerView.client.luau:298` (`FAR_STUDS = math.huge`, the far rate is off), `:299-314`
  (`stepAll`), `:219-294` (`step`); `src/client/RunnerVisual.luau:67-96` (`poseRun`).
- **Cost** per runner per render step: 4 `GetAttribute` on the rig, 2 on its owner through `GetPlayerByUserId`, a
  `CharacterCatalog.Get` by attribute (`poseOf`), 6 `FindFirstChild` by name, about 25 CFrame products and 7 CFrame
  writes, and `RunStyleFx.SetMoving`'s attribute read. The local runner is stepped a second time in PreSimulation
  (`:483-484`). A rig's Model replicates to every client wherever it is, so the count is every racing player on the
  server, not the visible ones: 7 at the intended server size, 60 if `MaxPlayers` is still 60.
- **When it bites**: every frame, scaling with players. Small at 7; about 420 CFrame writes and 360 name lookups a
  frame at 60.
- **Confidence**: traced. No frame time measured.
- **Test (Studio)**: `far_runner_idle`, added to `src/client/UiTest/UiRunVisual.luau` (limits in
  `UiSpec.RunVisual`), using the existing `RUN_VISUAL` fixture.
  - Setup: one fixture rig running on a route 3,000 studs from the camera (beyond `StreamingTargetRadius` 1,024 plus
    `StreamingMinRadius` 256), one within 100 studs.
  - Steps: count `GetPropertyChangedSignal("CFrame")` fires on each drawn copy's Torso over `SampleSeconds` (2 s).
  - Asserts: far copy ≤ 2 writes (`UiSpec.RunVisual.FarPoseWrites`): it cannot be on screen, so it needs no pose.
    Near copy ≥ 0.9 × render frames, so `pos_no_pop` keeps its meaning. Red today: the far copy gets one write per
    frame (about 120).
- **Fix in one line**: skip `step` for copies beyond the streaming radius and cache each copy's limb parts.

### PERF-10 (medium): the race path costs 8,548 replicated instances

- **Where**: `src/server/RaceService.luau:128-157` (comment: "folders are never removed").
- **Cost**: `ReplicatedStorage.RunRoutes.Route1` holds 8,548 `Vector3Value`s in World 1 (8,196 in World 2), sent to
  every client at join and kept. Each boss arena adds 7 lanes × 145 waypoints = 1,015 more the first time its event
  starts. The client already computes the same chain from `TrackRegistry` and `TrackBuilder`
  (`TrackFxPlan.ChainOrigins`, `NpcRacer.ChainEntries`), and the waypoints as raw data are 103 KB.
- **When it bites**: join time and client memory on every device; it is also the input of PERF-01.
- **Confidence**: measured for counts.
- **Test (Studio)**: `route_payload`, in `src/server/ServerTest/RunnerTests.luau` (the RunRoute contract lives
  there), registered as `Scenarios.route_payload`.
  - Steps: after `RaceService.Start`, count `ReplicatedStorage.RunRoutes:GetDescendants()` and the live route's
    waypoints.
  - Assert: descendants ≤ routes × (1 + waypoints / 256) (`one container per route plus one packed value per 256
    waypoints`). Red today: 8,549 against 35.
- **Fix in one line**: publish each route as packed buffers or let the client derive the chain route itself.

### PERF-11 (low): runner auras and trails have no particle cap and ignore REDUCED EFFECTS

- **Where**: `src/shared/RunnerEffects.luau:1072-1127` and `:1164-1175` (emitters at their profile's `rate`);
  `src/client/RunnerView.client.luau:101-131` (the copy re-enables every emitter); `src/client/RunStyleFx.luau`.
- **Cost**: steady-state particles (rate × mean lifetime) per profile: `void_trail` 488 (9 emitters, 453/s),
  `rainbow_trail` 174, `solar_trail` 162, `ascended_aura` 111 (10 emitters), `ember_aura` 97. Worst pair: 599 per
  runner, plus `RunStyleFx`'s 36/s. Every emitter exists twice per runner (server rig, disabled locally, and the
  drawn copy). Only a boss event thins them (`EVENT_AURA_RATE = 0.25`). For scale, a whole track's own effects are
  capped at 400 (`TrackFxConfig.Budget.MaxParticlesPerTrack`).
- **When it bites**: several players with top Market items at the start line or in a duel, on a phone.
- **Confidence**: measured from the profile tables (parsed offline); plausible for GPU cost.
- **Test (offline and Studio)**: check `effects_particle_budget` added to `src/server/ServerTest/RunnerEffectTests.luau`
  (runs under `Scenarios.runner_effects` and `lune run tools/lune/server_scenarios 1 Scenarios.runner_effects`).
  - Steps: for every Market aura and trail pair, `RunnerEffects.Apply` to a rig and sum `Rate × (Lifetime.Min +
    Lifetime.Max) / 2` over its emitters.
  - Assert: ≤ 400 (`TrackFxConfig.Budget.MaxParticlesPerTrack`: one runner should not cost more than a whole track's
    effects). Red today: 599 for `ascended_aura` + `void_trail`.
- **Fix in one line**: scale other players' emitter rates by distance and by `ReduceEffects`.

### PERF-12 (low): the run tick does test bookkeeping and a full-rate PivotTo for a rig no client draws

- **Where**: `src/server/RaceService.luau:681-880` (PreSimulation per run): `place()` at `:703` calls
  `runner:PivotTo` every frame (`:249`); `:750` reads `PrimaryPart.CFrame.UpVector` for `MinUpY`; `:850-852` computes
  `pathDeviation()` (two segment projections); `:771` allocates `gone = {}` every frame of a boss run.
- **Cost**: per racing player per server frame. Clients hide the rig and draw from `RunDistance` at 10 Hz
  (`RunnerView.client.luau:1-6`), so the 60 Hz pose is used only for the carried avatar and streaming focus. `MinUpY`
  and `MaxPathDeviation` are read only by tests (an anchored rail rig cannot tilt or leave the path).
- **When it bites**: scales with players; small at 7.
- **Confidence**: traced.
- **Test (Studio)**: `run_tick_writes`, in `src/server/ServerTest/RunnerTests.luau`, `Scenarios.run_tick_writes`.
  - Steps: start a run for a fake player, count `GetPropertyChangedSignal("CFrame")` fires on the rig's Torso over
    2 s and the server Heartbeat count.
  - Assert: Torso writes ≤ 2 s × 20 Hz × 1.1 = 44 (twice the 10 Hz publish rate, with 10% slack:
    clients interpolate from `RunDistance`, so a faster pose buys nothing). Red today: one per frame (about 120).
- **Fix in one line**: move the rig at the publish rate and compute the two test metrics only under the test flag.

### PERF-13 (low): private state on Player attributes fans out to every client

- **Where**: `src/server/RaceService.luau:337-346` (`Stamina1..3`, every 0.1 s), `:266-272` (`RunDistance` on the
  rig, every 0.1 s); `src/server/SidekickService.luau:45-49`, `RelicService.luau:36-37`, `QuestService.luau:58-61`
  (whole bags as JSON); 79 fixed plus 10 templated attribute names set on players across `src/server`.
- **Cost**: Player attributes replicate to all clients. A racing player changes about 20 attribute values a second
  (`RunDistance` and the draining slot's `Stamina`), so each client receives about 20 × players updates a second: 140
  at 7 players, 1,200 at 60. A bag change resends the whole JSON string to everyone.
- **When it bites**: only if servers are larger than 7.
- **Confidence**: traced.
- **Test (Studio)**: `private_state_scope`, in `src/server/ServerTest/StaminaTests.luau`,
  `Scenarios.private_state_scope`.
  - Steps: run a fake player's NPC run for 2 s; count `AttributeChanged` fires on the Player instance.
  - Assert: ≤ 2 s × 2 Hz × 3 slots + 10 = 22 (`a HUD bar that eases client-side needs two updates a second`). Red
    today: about 20 a second from the active slot alone, 40 or more over the window.
- **Fix in one line**: publish stamina at 2 Hz with the drain rate, as `RunDistance` + `RunSpeed` already do for
  position.

### PERF-14 (low): the idle duel tick allocates two tables every Heartbeat

- **Where**: `src/server/DuelService.luau:274-283` (`table.clone(duelOf)` and `seen = {}`), connected at `:376`.
- **Cost**: 120 short-lived tables a second on the server for the life of the server, with no duel running.
- **Confidence**: traced.
- **Test (offline and Studio)**: check `tick_idle_no_alloc` in `src/server/ServerTest/DuelTests.luau`
  (`Scenarios.duel`; also runs under `tools/lune/server_scenarios`).
  - Steps: with no duel, `collectgarbage("count")` before and after 10,000 `DuelService.Tick()` calls with the
    collector stopped by a full collect first.
  - Assert: growth ≤ 16 KB. Red today: about 10,000 × 2 empty tables, over 600 KB.
- **Fix in one line**: return early when `next(duelOf) == nil`.

### PERF-15 (low): each world ships the other world's theme modules

- **Where**: `default.project.json:9-11` and `world2.project.json:9-11` (both map all of `src/shared`);
  `src/shared/BiomeThemes/init.luau` (requires only its own world's).
- **Cost**: `src/shared/BiomeThemes/World2` is 993 KB of source that World 1 clients download and never require;
  World 2 clients download eight unused World 1 themes (the rest of the 1.3 MB folder).
- **When it bites**: join download and memory, every client.
- **Confidence**: measured (file sizes); traced for replication.
- **Test (offline)**: `tools/lune/project_payload.luau` (new, in the style of `trackfx_meshids.luau`): read both
  project files, sum the bytes of `.luau` files under `src/shared/BiomeThemes` that the world's `init.luau` does not
  require; assert ≤ 64 KB per world. Red today: 993 KB (World 1).
- **Fix in one line**: map `BiomeThemes/World2` only in `world2.project.json` and the unused World 1 themes only in
  `default.project.json`.

### PERF-16 (low): TrackFx rescans every prop of the track once a second inside RenderStepped

- **Where**: `src/client/TrackFx.luau:106-133` (`propsOf`), called from the render step at `:543-560`.
- **Cost**: once a second, in one frame: `GetChildren` of the track's Environment (989 to 2,601 Models in World 2),
  a `string.match` and `FindFirstChild` per Model, `GetBoundingBox` for those without a main part, then three
  nearest-first sorts. The list changes only when props stream in or out.
- **When it bites**: a spike once a second on every World 2 track; worst on Track 10 (2,601 props).
- **Confidence**: traced; counts measured.
- **Test (Studio)**: `fx_rescan_cost`, in `UiPerf.luau`.
  - Steps: in World 2 on Track 10, record the longest RenderStepped-to-RenderStepped script time over 10 s with
    `os.clock` around a wrapped `TrackFx` step (expose `TrackFx.Step` for the test).
  - Assert: the slowest step ≤ 2 ms (`an eighth of a 60 Hz frame for a background effect pass`). Red today is
    expected on Track 10 but not measured.
- **Fix in one line**: keep the prop list and update it from `ChildAdded` / `ChildRemoved`.

### PERF-17 (low): small per-frame churn in the HUD

- **Where**: `src/client/RollToast/RacerUiController.luau:1432-1437` and `:1505-1511`: two number-to-text formats
  every Heartbeat even when the values have not changed, and a `UDim2.new` written to `wrapper.Position` every frame.
  `src/client/RollToast/init.client.luau:1373`, `src/client/PanelBand.luau:78-89` (one Heartbeat connection per fitted
  panel, each walking its ancestors).
- **Cost**: a few hundred short strings and UDim2 values a second for hours. Garbage only; no layout work, since
  equal values are not written to the labels.
- **Confidence**: traced.
- **Test (Studio)**: `ui_idle_alloc` in `UiPerf.luau`: with the player on foot and no value changing, measure
  `collectgarbage("count")` growth of the client over 10 s after a full collect; assert ≤ 256 KB
  (`UiSpec.Perf.IdleAllocKb`; an idle HUD has nothing to format). Not measured today.
- **Fix in one line**: skip the format when the eased value equals the last one shown.

## Checked and found sound

- Server tables keyed by player are weak-keyed in every service (`grep __mode src/server`): no leak across joins.
- Remote traffic: rolls every 3 s per player to the owner only; `BossHits`, `RunEvent`, `NpcRace` are `FireClient`
  to the owner. Two `FireAllClients` (rare-roll announce, boss chat). No per-frame remote.
- Route folders are cached per path (`RaceService.luau:116`, `BossArenaConfig.luau:43-67`): no growth per event.
- `BiomeMeshes.client.luau`'s EditableMesh path has no data (`BiomeMeshAssets` is empty), so its 0.25 s scan is over
  an empty tag.
- `RunnerView` destroys the old copy on every rebuild; `NpcRacerView`, `PowerUpView` and `EdgeHaze` destroy what they
  replace.
- `Main.server.luau:1-13` removes `ServerTest` and `UiTest` outside Studio.
- World part density is moderate: at most 6,876 parts within the 1,024-stud streaming radius in World 1.
- Autosave is spread over 60 s per player; leaderboard reads every 60 s and writes every 300 s.

## Not covered

- Boss fight effects (`BossVfx`, `BossKingVfx`, `BossMageVfx`, `SidekickAttackView`): read for structure only; their
  instance counts per move and their cleanup were not traced.
- Panel UIs (Index, Backpack, Team, Shop): open-time cost and scrolling lists were not audited.
- The spawn plaza's part, SurfaceGui and light counts (the harness builds it, this audit did not count it).
- Real frame times, memory and network on a phone: nothing here was run in the engine.
