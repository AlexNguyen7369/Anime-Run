# World redesign: design spec

Relies on `docs/GAME_DESIGN_REQUIREMENTS.md` sections 3, 4.1, 4.9, 4.10 and 5, and on
`docs/TRACKS_AND_BIOMES_SPEC.md`. Owner decisions 2026-10-28: redesign the overall map (spawn hub, player plots,
tracks and biomes, world layout) and scrap every car model, the car body included. Numbers and names are placeholders
unless stated.

## 1. Scrap list (fixed)

Nothing car-shaped stays in the game:
- The car body under the runner (`CarFactory`), car physics (`CarPhysics` raycast suspension, wheels, `VehicleSeat`),
  car handling config (`CarConfig`) and the car-only parts of `PhysicsTargets`.
- Car-themed world assets: `assets/studio/RacingGarage.rbxmx` (workshop garage kit), `RaceStartPavilion.rbxmx`, the
  empty `CarModels` folder, and the fork's whole Market (`SpawnMarketplace.rbxmx`, `MarketplaceBuilder`; owner 2026-11-04,
  section 7).
- Car icons and car art keys in the UI (e.g. the `rusty_hatchback` atlas keys in `RacerComponents` /
  `UpgradeTreeView`) and any remaining player-facing "car" wording.
- The `Cars` collision group becomes `Runners` (players still pass through each other; NPC parts never collide).

## 2. Placeholder anime runner (replaces the car body)

- Every player's active character and every NPC rival is a blocky humanoid rig: Head, Torso, 2 arms, 2 legs
  (R15-style proportions, placeholder; final art follows design doc 5), coloured from the character's series palette with a rarity
  trim. A `BillboardGui` shows the character's name (finite `MaxDistance`). A track enemy has none: its indicator is the client's `NpcIndicator` ScreenGui (design doc 4.26).
- The runner is anchored and moved by `RaceService` along the race path (the IVS rail already holds an exact speed
  everywhere): position on the right-hand lane, facing along the path, upright (up-vector Y = 1). No physics forces.
- Smooth motion (owner 2026-10-28): the
  server's anchored rig is the exact authoritative pose; each client renders the visible runner smoothly by
  interpolating along the path from the server's distance and speed, so players see no stutter. The IVS
  `rail_never_snaps` check is replaced by a client-side smoothness check.
  - Route contract (owner 2026-11-30, performance budgets (design doc 7): at most 1 + waypoints / 256 replicated
    instances per route; audit PERF-10): the runner model's attribute `RunRoute` names a Folder in
    `ReplicatedStorage.RunRoutes` (one per route, shared by its runs, whole before any run names it). The Folder has
    attributes `Count` (n waypoints), `Chunks` (k) and `Closed` (true on a lap route, else absent), and k StringValues
    named "1".."k". Chunk j holds waypoints (j-1) x 256 + 1 .. min(j x 256, n) of the route's path, in order, each
    written "x,y,z;" with every component "%.9g" (round-trips float32 exactly). 256 per chunk (`ROUTE_PACK` in
    `Server/RaceService`) is the budget's figure: it may be raised, never lowered. `Server/RaceService` writes it; `Client/RunnerVisual.RouteOf` reads it.
- Run animation is procedural and client-side (limb swing and bob from speed); it never changes the server pose.
  A character's optional `RunStyle` replaces the universal run (design doc 4.34). Both add the same client-side particle
  effect on each player's drawn runner (design doc 4.23): 3 emitters, 36 particles/s per runner (**proposed**), existing textures only.
  Dust is locked to the runner and blown back from behind the feet: at 700 studs/s world-space puffs land 70 studs apart.
- Universal run pose, all **proposed** placeholders. Sources give no reliable angles for this style, so these are tuned by eye:
  - Torso 30 deg forward about the hips (supported: a faster run leans more; the angle is the owner's look choice).
  - Arms pump +-50 deg opposite the legs, 10 deg back bias, 6 deg outward (supported: arm opposite leg; the angles are inferred).
  - Head 24 deg back from the torso, keeps the bob (inferred: eyes ahead, the ninja run's ratio).
  - Legs swing 65 deg (inferred: larger swing at speed). Cadence unchanged. A torso-only lean is the rig's limit: guides prefer leaning the whole body.
- The player's avatar is hidden while racing, as before; the Humanoid stays for camera and respawn.
- Auras and trails attach to the runner's Torso instead of the car.
- Kept from IVS: exact cruise speed at once on every start / checkpoint / restart, stays within
  `MaxPathDeviation` of the path, pad paid once per pass, NPC race and checkpoint payouts unchanged (owner 2026-11-10: no run bank, pay at each checkpoint).
- Retired with the car: flip recovery (a rail runner cannot flip), car physics scenarios (`static_settle`, `accel`,
  `brake`, `skidpad`, `car_size`, `flip_recovery`, car lap bots). Replaced by `runner` scenarios (below).
  The non-flip checks inside `flip_recovery` (live aura re-target, fastest character at max stat) move to `runner`.
- Owner 2026-10-29:
  - Instant start: a run starts at once, with no cancellable "Teleporting" phase (there is no seat to wait for).
  - Index tiles and leaderboard pedestals show the character's placeholder runner rig.
  - While racing, the camera follows the visible runner.
  - The hidden avatar is welded inside the runner's Torso; the Humanoid stays.
  - A mid-race character switch works as the IVS mid-race car switch.
  - The rarest-character leaderboard is titled "RAREST CHARACTER".
- Owner 2026-10-30:
  - Rail-fall recovery is retired with the car: the anchored runner cannot leave the rail. Its checks and the
    `RailFallRecoverySeconds` target (owner 2026-10-20) go.
  - Instant start covers solo runs only. A duel keeps its "Teleporting" hold while both runners wait for the
    countdown.

## 3. World layout

- The spawn hub sits at the world centre. The track chain starts at the
  hub's start gate and spirals outward, one biome sector per track (Track 1 nearest the hub, Track 10 outermost).
- Every track and the hub keep the IVS no-overlap rules; the safety baseplate covers everything plus a margin.
- Exact coordinates are chosen by the world build, inside these rules.
- Owner 2026-10-30 (placeholders, tunable): world centre = origin (0, 0); baseplate margin 20 studs; the torii
  start gate is at least 16 studs tall; Track 1 starts within one road width (40 studs) of the start gate.
- Owner 2026-10-30 (placeholder, tunable): "spirals outward" means each track's mean centre-line distance from
  the plaza centre (XZ) is greater than the previous track's; Track 1 has the smallest.
- Owner 2026-10-30: a track's "biome sector" may be a ring band of the spiral (about 1.5 laps around the plaza),
  not an angular wedge.
- 2026-11-26: World 2's layout follows WORLD2_SPEC "World 2 track layout" (owner: a wider World 2 layout, spacing
  "About 600 studs" road edge to road edge; the square spiral of long straights is the lead's pick and the >= 600 floor
  the lead's reading, both under the owner's nightly pre-approval); it still spirals outward. World 1 is unchanged.

## 4. Spawn hub: anime town plaza

- One `SpawnLocation` at the plaza centre (the only one in the place).
- **Spawn scatter** (owner 2026-11-26: "Go ahead and expand spawn location radius to your descretion"; lead's choice under owner
  2026-11-26, every number **proposed**): a player put at the walk spawn (join, respawn, Stop) stands at its centre when no
  other player's avatar is within 3.5 studs of it; otherwise at the first free spot (no avatar within 3.5 studs) of 18 on two
  rings round it, 6 at 4 studs and 12 at 8 studs (fixed spots, the search starting at a random spot of each ring); with none free, at the spot farthest from
  every avatar. Every spot is on the spawn disc (radius 9.5) and faces the start gate as the centre does. The server places
  every avatar after the engine spawns it, so the `SpawnLocation` part keeps its 12 x 12 look (`SpawnArea.SCATTER`,
  `SpawnArea.ScatterCFrame`, Server/RunnerService; test players without a client stay at the centre).
- **Plaza size** (owner 2026-11-26: "Go ahead and expand spawn location radius to your descretion. You approve this change";
  lead's choice under owner 2026-11-26, every size **proposed**; design doc 4.43 "Wider floor"; the same in both worlds):
  the walkable floor grows on its three open sides; nothing approved moves (the spawn at (0, 0), the ring of 84 with its
  six buildings, and every "Unchanged" item below keep their spots). World (x, z) edges: west -94 (unchanged, 2.00 studs
  from Track 1's first straight), east 131.6, north 132, south -119, so the floor is 225.6 x 251 (was 188 x 220). The
  approved `Floor` part stays 188 x 220 on the spawn; growth parts of the same paving and top join it
  (`SpawnArea.FLOOR_REACH`, `SpawnArea.FloorRects`): FloorEast, FloorSouth and two FloorNorth parts either side of a tree
  pit of open ground at x 68 to 92 round the Great Sakura's trunk, which stands past the old north edge. Measured with the
  real track chains (2026-11-26), every gap at least today's 2.00: World 1 and World 2 east 56.4, north 30.0, south 2.00;
  World 2 option C (66856b89) east clear, north 30.0, south 2.00. South stops at -119: at -132 Track 1's wall would be 0.69
  studs off. Scenery the spawn-area pruning clears grows with the floor.
- **Start gate**: a large torii-style gate; walking through it starts the run (the
  IVS `StartPad` rules and cooldown, tag `StartPad`).
- **Two wings** (owner 2026-11-10, design doc 4.24; replaces the service row; **positions replaced 2026-11-11 by the Spawn showpiece below**): same panels, prompts and remotes as now. Positions were Roblox world (x, z) at the floor, from the Blender draft `assets/plaza_draft/Layout_C.png`. The path axis runs from the spawn (0, 0) to the gate pad (-84, 78).
  - Economy wing, each front facing (0.68, 0.73): Shop (-13.7, -50.0), Potions (-29.8, -35.1), Market (-46.0, -20.1), Index (-62.1, -5.1). (Potions removed 2026-11-30, 4.4.)
  - Summon wing, each front facing (-0.68, -0.73): Best Roll (43.3, 14.3), Sidekick summon altar (26.8, 40.6), Saitamo exclusive pedestal (-3.4, 53.7) (owner 2026-11-10; was Legends (0.8, 53.8) and (-7.6, 53.5)).
  - Sensei (-80.0, 57.9), facing the path. The Great Sakura stays at (80, 118). The Sidekicks stall is removed.
  - Floating headers move with their buildings; the altar gets a SIDEKICKS header like the row's.
- **Replaced 2026-11-25 (owner, 4.2):** the Index, Team altar and Saitamo pedestal positions and the sky-loop posts below give way to the fuller layout of 4.2; every other position in this section stays.
- **Spawn showpiece** (owner picked draft C "Terrace, wide court" 2026-11-11, design doc 4.43; built the same day): a raised landmark at the spawn, the six service buildings on a ring round it, every front facing the spawn. Roblox world (x, z) at the floor; sizes proposed, the arrangement fixed.
  - Terrace (`Showpiece` mesh over `SpawnArea`'s Terrace1-3 cylinder stand-ins, which keep the collision): 3 steps of radius 26 / 20 / 14, each 0.8 tall, top at y 3.4 (`SpawnArea.SPAWN_TOP`); the SpawnLocation and the walk spawn on the top step; a spawn disc of radius 9.5 with a neon rim; a petal moat from radius 10 to 13.4 with 8 bloom jets and 8 small lanterns baked into the mesh. The spawn mosaic is retired. The path's stones start 27 studs out (replaced 2026-11-29 by the owner's L5 deck, 4.3: they start at 56).
  - Saitamo exclusive pedestal on the middle step at (11.6, 12.5), rig feet at y 5.2, facing the spawn (-0.68, -0.73) (moved 2026-11-25 to (-16.5, 4.4), 4.2; moved 2026-11-29 by the owner's L5 to slot 1 of the deck, 4.3, and still hidden).
  - Ring of radius 84 (`build_plaza.py` `ring_spot`): one slot every 45 degrees from the gate's angle, the slot on the gate axis empty and the one before it the Team altar (owner 2026-11-17, design doc 4.45: (-3.1, 83.9), a stacked octagonal shrine of 3 tiers with cyan edge light, prompt "Team", sizes **proposed**). Shop (-83.9, -3.1), Potions (-57.2, -61.6), Market (3.1, -83.9), Index (61.6, -57.2), Best Roll (83.9, 3.1), Sidekick summon altar (57.2, 61.6). The draft had the ring at 88, where the Shop and Best Roll backs touched the floor edge (x +-94).
  - Unchanged: gate pad (-84, 78), torii and its 4 lanterns, Sensei (-80.0, 57.9) facing the path, Great Sakura (80, 118), sky loop (radius 62: the ring stands outside it, the terrace inside), the 188 x 220 `Floor` part (the floor grows round it, "Plaza size" below). (The sky loop is replaced 2026-11-30 by the outline track, 4.4.)
  - Floating headers move with their buildings (Client/PlazaWayfinding). Positions are copied in `SpawnArea`, `LeaderboardConfig.BEST_ROLL`, `PlazaWayfinding`, the `spawn_area` scenario and `PlazaAssets` (generated).
- **Index board** (scroll wall) and the checkpoint NPC as a **sensei**
  (same `CheckpointService` rules).
- Look: a few lanterns, one cherry tree, stone paving, wooden roofs; no logos or real names (design doc section 5).

### 4.1 Cyber accents (owner 2026-11-10, design doc 4.24 "Dojo with cyber accents")
Added on top of the plaza as built; nothing is moved, hidden or relit, and there is no wall, door or enclosure.
`Server/PlazaAccents` builds them once at start (Workspace folder `PlazaAccents`, called from `Main` in a `pcall`, so
a failure only warns). Places come from `Shared/PlazaAssets` `Placed` and the Blender draft's geometry. Every part is
anchored, non-colliding (CanCollide, CanTouch and CanQuery off) and casts no shadow. Sizes, colours, amounts and
positions are **proposed**; warm gold, amber and paper, one pink accent, matching the HUD.
- **Torii** (pad (-84, 78)): a gold neon line on both faces of the tie beam (26 wide, 27 up) and an amber line up the
  inner side of each post (22 tall, 3 to 25 up). 4 parts.
- **RACE START scanning ring** (replaced by the owner's portal pick `gyro`, owner 2026-11-29, `docs/PORTAL_MOTION_SPEC.md`; kept until that build ships): a vertical gold holo ring (radius 7, centre 8.5 up, 14 bars, 25% clear) in the gate's
  opening, turning about its vertical axis on near clients (tag `BiomeSpin`, `Client/BiomeAmbience`). 14 parts.
- **Stall roofs**: a neon line under the lower roof's front eave of Shop (gold, 14.5 wide), Potions (pink, 14.5; removed 2026-11-30, 4.4) and
  Market (amber, 20). 3 parts (2 since 2026-11-30).
- **Wall screens**: one small lit screen per stall on the back wall's inner face, seen through the open front, a neon
  frame in the stall's colour round a paper-to-amber glow: Shop and Potions (removed 2026-11-30, 4.4) 4 x 2.2 at 6.2 up, Market 5 x 1.6 at
  6.8 up. 6 parts (4 since 2026-11-30).
- **Drones**: 4 warm steel discs (4 across) with a gold rim (one pink) and an amber lamp with a soft light, 15 to 18
  above the 4 stone lanterns by the gate, bobbing on near clients (tag `BiomeBob`). 12 parts.
- Total 39 parts, 4 lights. No new client script, asset or sound.


### 4.2 Redrafted spawn pieces (owner 2026-11-25; looks approved as renders; on in both worlds, except the boss gate and its guide, which have their own switches; the merchants' switch is on, owner 2026-11-25; the boss gate and its guide are on in World 2, owner 2026-11-26)
The same in both worlds unless a line says otherwise (owner: "consistent with world"); replaces "services unchanged" in
WORLD2_SPEC for the stalls. Renders: `assets/plaza_draft2`. Prompts and panels stay; positions stay except those the fuller layout below replaces; every size **proposed**.
- **Proposed**: a piece with any of its parts missing after loading counts as not loaded, so its stand-in stays (the sky loop has none and is absent; the sky loop is removed 2026-11-30, 4.4).
- World gate: gate draft B (shrine gatehouse). Position, lock rule and destination unchanged. Proposed: the label moves up,
  a non-disc touch part, a locked and an open mesh.
  - Position replaced 2026-11-29 by the owner's L5 (4.3: plaza (-40, 110), hub-local (78, 30)), then 2026-11-30 by hub
    layout H1 (4.4: plaza (-70.51, 2.70), on the right; first H1 build (-71.4, 18.6)). Lock rule and destination unchanged.
  - Label replaced 2026-11-30 by 4.4 "Gate label": it hangs in front of the roof, toward the spawn, so the roof still never
    hides it.
- Boss gate (new): gate draft A (stone ring). Owner 2026-11-25: stands next to the Summon altar (read of "spawn altar";
  spot S4 (2.5, 94.8) facing the spawn, full size, owner 2026-11-25 "approved all", orchestrator's reading), does the same as clicking the Bosses button (opens the Bosses
  popup), closed while no boss event is active and open while one is. **Proposed**: closed, its prompt does nothing; it
  changes no boss rule, timing or reward; below the rebirth level that hides the Bosses button it stays closed.
  Owner 2026-11-25: the closed gate is the approved draft as it was (no added rim or back plate).
  Owner 2026-11-26: "Ensure boss gate added to world 2 location, gate A of approved gate blends": the gate stands in World 2's
  spawn at S4 with the uploaded draft A meshes (`BossGateClosed` 125398438490160, `BossGateOpen` 85973554587379);
  `BossGateConfig.LIVE` is true in World 2 only. World 1 keeps it off (the owner named World 2; lead's reading). The guide
  keeps his own switch (`BossGuideConfig.LIVE`): on in World 2 only too (owner 2026-11-26, "Approve 1-4", item 4), the same
  per-world table as the gate's.
- Layout (owner 2026-11-25): the Saitamo statue and the Index board may move so they block nothing (the world gate, the
  Summon altar and the boss gate from the spawn). Fuller layout approved (owner 2026-11-25, same words and reading): statue (-16.5, 4.4) (replaced 2026-11-29 by the owner's L5 slot 1, 4.3), Index (76.7, -34.2), Team altar (-35.0, 76.4), loop posts 45 to 19, 100 to 75, 315 to 322 degrees; to fix while building: the gate's left pillar cut on the join view, the statue over the RACE START sign. The
  Index keeps its prompt, panel and header. The sky loop and its posts (removed 2026-11-30, 4.4) stay in that
  layout. Owner, same day: "propose new format of spawn if needed": a fuller new layout may also be proposed; nothing
  moves until the owner approves it.
- Summon altar: World 1 draft B (great lotus), World 2 draft A (twin-roof stage). The only difference between the worlds'
  pieces. Prompt, summon page, Rebirth 2 lock and the turning Mythic are unchanged, but the Mythic's size on
  the new altars: 17.5 studs (World 1), 25 (World 2); the floating header stands over the crest (owner 2026-11-25).
  Locked, the Mythic is a silhouette of colour (74, 66, 92) on the lotus and (132, 120, 152) on the dark roof stage (owner 2026-11-25), kept after the Studio
  pictures with no contrast limit (owner 2026-11-25, question 31: "keep colours, drop the limit"; measured worst 1.51 on the lotus and
  1.03 on the roof stage, `tools/blender/plaza/locked_backdrop.py`, for reference only). **Proposed**: it is opaque, and today's
  altar keeps (24, 22, 30) at 25% clear.
- Markets: draft B (rift shrine) for Shop, Potions, Market, Index and Sensei in both worlds. The cyber accents stay on them (owner 2026-11-25). (Potions removed 2026-11-30, 4.4.)
- Merchants (owner 2026-11-25, "approved merchant casts"): existing roster models, the same in both worlds: Shop
  `sea_navigator` (Nammi), Potions `leaf_medic` (Sakara; removed 2026-11-30 with its stall, 4.4), Market `ds_flame` (Rengoko), Index `fr_mage` (Frierin), Sensei
  `leaf_copycat` (Kakashe), display names the tweaked ones (design doc 5). Static. Owner 2026-11-25: Kakashe is the
  smaller one (draft 0.75, the Sensei header stays), and Frierin may load in World 1 (her rig there loads her, 4.47 "Models"). Each shows the rig's floating name but Kakashe,
  who stands under the Sensei header (owner 2026-11-25). **Proposed**: they hold the approved draft's poses (static turns of the existing rigs' limbs, no animation).
  On (`PlazaPieces.MERCHANTS_LIVE`, owner 2026-11-25: "merchants can be added already to merge"); the Sensei merchant replaces
  SpawnArea's dummy. Owner 2026-11-25 "Readable from spawn": each name is as large as it can be without covering its stall's
  sign or header. **Proposed** (docs/BUGS.md merchant-names-cover-signs): names sized in studs, not pixels, per stall the largest
  height (0.05 steps) that never covers the stall's sign from the spawn or from 20 to 40 studs in front (`plaza_pieces`
  merchant_name_clear_*), as wide as its letters (0.62 of the height each); on an attachment 0.15 studs over the merchant's hair
  top (measured from the built meshes), moved toward the stall's front where that lets it grow; shown within
  RunnerFactory.NAME_DISTANCE (120); readable means at least 16 px tall from the spawn on a 1080 px screen at 70 degrees field
  of view (`merchant_name_readable_*`). Shop 1.7 studs, 1.5 forward (16.1 px); Potions 1.9, 1 forward (17.8 px; removed 2026-11-30, 4.4); Index 1.8 (16.8 px);
  Marketplace: its sign is 1.29 studs over Rengoko's hair and 2.75 in front, so no readable name over the hair clears it; owner
  2026-11-26 "Readable, rare overlap": "Rengoko's name is the same readable size as the others (about 1.7 studs) and may touch
  the MARKET sign from high side camera angles near the stall, never from the spawn or at player eye height" (the test allows
  overlap only in its raised, eye 12, 30 degree side views). **Proposed**: 1.75 studs, 2.25 forward, its bottom 5.65 over
  the feet, in front of the top of the hair (the hair reaches at most 0.98 forward; `merchant_name_over_hair_*` checks no view
  sees the name through it), 16.7 px; it clears the sign in all 30 views.
- Boss gate guide (owner 2026-11-25): `jk_strongest` (Gojio) stands at the boss gate; a player who walks up presses E to
  start a conversation that gives information about the boss gate. **Proposed**: a short dialogue (what bosses are, when
  the gate opens, how to join, rewards), text only, nothing granted, usable whether the gate is open or closed (not below rebirth 1, owner 2026-11-25); names and
  wording in the tweaked forms, lines and popup layout B approved by the owner 2026-11-25; the E prompt is separate from the gate's own prompt so both can be reached.

### 4.3 Balcony prow, spawn layout L5 (owner 2026-11-29, design doc 4.43 "Balcony prow")
Owner 2026-11-29, approval page https://claude.ai/artifact/CaPY2cgKpvXSxBTGN5P5ss: "spawn L5"; follow-up on the Saitamo
pedestal: "stays hidden". Source: `docs/SPAWN_LAYOUT_DRAFT.md` L5, `tools/blender/plaza/draft_spawn_layouts.py`, renders
`assets/spawn_draft/L5_*.jpg`. The same in both worlds (4.2). Sizes **proposed**, the arrangement fixed (owner 2026-11-29).
Coordinates: plaza (x, z) with the spawn at (0, 0), as section 4; `SpawnArea`'s hub-local frame is (x + 118, z - 80).
- Spawn (owner 2026-11-29, unchanged): one `SpawnLocation` at the plaza centre on the terrace's top step, facing Race Start
  along the path; the StartPad stays where it is (section 7 "Sight line"). Join view: Race Start ahead, the World Portal 27
  degrees left, the Boss Gate 49 degrees left; the pedestal row on the right.
- Landmarks (owner 2026-11-29): only the World Portal moves. Every other position is as in section 4 and 4.2.

| Landmark | Plaza (x, z) | Hub-local (x, z) | Studs from spawn | Turn from the spawn facing |
|---|---|---|---|---|
| Spawn | (0, 0) | (118, -80) | 0 | |
| Race Start (gate pad, torii) | (-84.0, 78.0) | (34.0, -2.0) | 115 | ahead |
| World Portal (moved; was (76, -96), hub-local (194, -176)) | (-40.0, 110.0) | (78.0, 30.0) | 117 | 27 L |
| Boss Gate, spot S4 (built 1.5 studs inward, `BossGateConfig.SHIFT`) | (2.5, 94.8) | (120.5, 14.8) | 93 (built spot (2.5, 93.3)) | 49 L |
| Team altar | (-35.0, 76.4) | (83.0, -3.6) | 84 | 22 L |
| Sensei | (-80.0, 57.9) | (38.0, -22.1) | 99 | 7 R |
| Summon altar | (57.2, 61.6) | (175.2, -18.4) | 84 | 90 L |
| Great Sakura | (80.0, 118.0) | (198.0, 38.0) | 143 | 81 L |
| Best Roll | (83.9, 3.1) | (201.9, -76.9) | 84 | 135 L |
| Index | (76.7, -34.2) | (194.7, -114.2) | 84 | 161 L |
| Market | (3.1, -83.9) | (121.1, -163.9) | 84 | 135 R |
| Potions | (-57.2, -61.6) | (60.8, -141.6) | 84 | 90 R (removed 2026-11-30, 4.4) |
| Shop | (-83.9, -3.1) | (34.1, -83.1) | 84 | 45 R |

- World Portal (owner 2026-11-29): gate draft B at plaza (-40, 110), hub-local (78, 30), facing the spawn as before; look,
  label, lock rule, destination and touch box unchanged. (Position replaced 2026-11-30 by 4.4: plaza (-70.51, 2.70),
  hub-local (47.49, -77.30), on the right.) It replaces the "Position ... unchanged" of 4.2, WORLD2_SPEC "Gate"
  hub-local (194, -176) and `SpawnArea.WORLD_GATE_POS` (`src/shared/SpawnArea.luau`). In World 2 it is the return gate at the
  same spot.
- Boss Gate (owner 2026-11-29, unchanged): S4 (2.5, 94.8) as 4.2. L5 does not turn or move it.
- Terrace deck (owner 2026-11-29): the three steps of radius 26 / 20 / 14 stay; a deck is added over their gate side, a raised
  prow toward Race Start: 24 wide, at the spawn's height (y 3.4, `SpawnArea.SPAWN_TOP`), from 13.5 to 48 studs out along the
  path, with a balustrade, ending in four broad steps down to the path at 56 studs. The path's stones start at 56 studs (was 27);
  the path stays 12 wide and plain (section 7). The stairs end 6 studs before the sky loop's arch posts (the loop is removed 2026-11-30, 4.4). It needs a new
  `Showpiece` mesh and new collision stand-ins in `SpawnArea`.
- Pedestal slots (owner 2026-11-29): four bastions on the deck's right-hand balustrade (the player's right, facing Race Start),
  each 8.4 square with 1.6 between them; the left side stays open to the gates (since 4.4 the World Portal is on the right; owner question in `docs/OWNER_QUESTIONS.md` "2026-11-30 hub layout H1"). Each slot is the Saitamo pedestal's plinth.
  All four are built as sealed lotus buds: a slot with no statue shows a sleeping white glow and a sealed lotus bud on a gold
  collar. Slot 1 is the Saitamo pedestal's place; it stays hidden (`PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE = false`, owner
  2026-11-29 "stays hidden"), so slot 1 shows the bud; turning the switch on puts the statue, header and prompt of section 7 on
  slot 1. Slots 2 to 4 have no pass.
  Facing (owner 2026-11-30, "Face the path"): every slot, and the statue on slot 1 when it returns, turns toward the walkway as drafted, so players walking to the race see them front-on; this replaces the older "statue faces the spawn" reading for the slots.

| Slot | Plaza (x, z) | Hub-local (x, z) | Floor y | Studs from spawn | Turn | Along / beside the path |
|---|---|---|---|---|---|---|
| 1 Saitamo (hidden: bud) | (-23.7, 0.9) | (94.3, -79.1) | 3.4 | 24 | 41 R | 18 / 16 R |
| 2 empty (bud) | (-31.1, 7.7) | (86.9, -72.3) | 3.4 | 32 | 29 R | 28 / 16 R |
| 3 empty (bud) | (-38.4, 14.5) | (79.6, -65.5) | 3.4 | 41 | 22 R | 38 / 16 R |
| 4 empty (bud) | (-45.7, 21.3) | (72.3, -58.7) | 3.4 | 50 | 18 R | 48 / 16 R |

- What each fixed line becomes (owner 2026-11-29): section 4 "Terrace ... The path's stones start 27 studs out" and 7 "Spawn":
  the deck above, stones from 56. Section 4 and 7 Saitamo pedestal spots, 4.2's statue (-16.5, 4.4), design doc 4.24
  "Exclusive pedestal" and 4.43 "Spawn showpiece", MONETIZATION_SPEC's pedestal line: slot 1 above, hidden. 4.2 "World gate
  ... Position ... unchanged" and WORLD2_SPEC "Gate": the World Portal row above. Kept word for word (the sky loop, the Potions stall and the Shop and Index slots replaced 2026-11-30 by 4.4): one `SpawnLocation` at
  the plaza centre (section 4); the spawn faces the gate, the path runs straight to the StartPad, the StartPad stays (section
  7 "Sight line"); "Unchanged: gate pad (-84, 78), torii and its 4 lanterns, Sensei, Great Sakura, sky loop, the `Floor`
  part" (section 4); the floor edges and every piece at least 2 studs inside them; the ring of 84 and its buildings.

### 4.4 Hub layout H1 (owner 2026-11-30, design doc 4.43 "Hub layout H1")
Both worlds' hubs. Left and right are the player's at the spawn (0, 0) facing Race Start: facing (-0.7328, 0.6805), right
(-0.6805, -0.7328) (world x, z; world = hub-local - `SpawnArea.CENTRE` (118, -80)). Positions **proposed**; the
arrangement is fixed (owner 2026-11-30). This replaces the World Portal's place of 4.3, the Shop, Potions and Index slots
of 4.2 and 4.3, and the sky loop of section 7.

| Piece | World (x, z) | Hub-local | Side | Note |
|---|---|---|---|---|
| World Portal (`SpawnArea.WORLD_GATE_POS`) | (-70.51, 2.70) | (47.49, -77.30) | 41 R, 71 out | front faces the spawn (0.9993, -0.0383); was (-40, 110), 27 L; first H1 build (-71.4, 18.6) moved after the Studio check (shards over the floor edge) |
| Boss Gate S4 (World 2) | (2.5, 94.8) | (120.5, 14.8) | 49 L | unchanged |
| Summon altar | (57.2, 61.6) | (175.2, -18.4) | 90 L | unchanged |
| Team altar, Best Roll, Sensei, Great Sakura | as 4.2 / 4.3 | | | unchanged |
| Shop | (-27.18, -79.481) | (90.82, -159.481) | 114 R | was (-83.9, -3.1); faces the spawn |
| Market | (3.109, -83.942) | (121.109, -163.942) | 135 R | unchanged (cluster anchor) |
| Index board | (35.661, -76.055) | (153.661, -156.055) | 158 R | was (76.7, -34.2); faces the spawn |
| Potions stall | removed | | | stall, `leaf_medic` keeper, sign, header, accents and prompt |

- **Merchant cluster** (**proposed**): Shop, Market and Index on the ring of 84 behind the spawn, about 6 studs between
  footprints, every footprint corner within 48 studs of the Market (the cluster radius). Each stall's stand-in, keeper,
  prompt, sign, header and accents move and turn with it; the keepers' names keep `merchant_name_readable_*`.
- **Outline track** (replaces the sky loop, its ribbon mesh and its posts; **proposed** values): a thin neon strip on the
  paved floor along its outline, inset 5 studs from `FLOOR_REACH` and round the Great Sakura's tree pit (`SAKURA_PIT`):
  corners (-89, -114), (126.6, -114), (126.6, 127), (97, 127), (97, 105), (63, 105), (63, 127), (-89, 127), closed
  (lap about 957 studs). Width 1.2, 0.1 thick, top 0.12 over the floor top, colour #39C8FF in World 1 and the World 2
  plaza cyan (design doc 4.47); no collision, touch, query or shadow. Built by `SpawnArea` as Model `OutlineTrack` from
  one corner list (`SpawnArea.OutlineTrack()`), which the client also follows.
- **Runners**: 3 client-only rigs (design doc 4.24 "2-3"), evenly spaced along the lap, on the floor at hip height, 80
  studs/s (**proposed**), turning at the corners; hidden while the camera is over 450 studs from the plaza; trails off
  with Reduced Motion. They are not players or NPC rivals and touch nothing.
- **Clear**: nothing of the new layout stands on the spawn terrace, the deck, the path or the gate pad; the strip lies
  flat and passes under the torii and past the World Portal's foot without blocking a walk.
- **Join view**: Race Start, the RACE START sign and the World Portal stay in the join frame (`l5_join_*`).
  `SpawnArea.JOIN_CAMERA.Head` 4.5 -> 5.5 (**proposed**, `docs/CAMERA_SPEC.md` "Join") keeps the portal's roof inside the
  frame. The pedestal bastions on the right hide about a fifth of the portal's lower-left from the join eye (owner
  question, `docs/OWNER_QUESTIONS.md` "2026-11-30 hub layout H1").
- Uploaded plaza and portal meshes keep their ids; only their placements move.
- **Limits the tests hold** (**proposed**): World Portal footprint at least 3 studs from the deck and its bastions and 5
  from the path; the outline strip at least 0.5 studs from any ground piece (a part whose bottom is under 6 studs over the floor top) and 4
  from the floor edge; each runner within 1 stud of the lane, at y 8 or lower, and moving; the strip's Transparency 0.15.
- **Generated tables**: `Shared/PlazaAssets` and `Shared/PlazaPieceAssets` carry the H1 placements, and the generator
  sources (`tools/blender/plaza/build_plaza.py`, `export_plaza_l5.py`, `plaza_l5_layout.json`, `upload_plaza.py`,
  `upload_pieces.py`) produce them byte for byte (the hand-edit exception of 2026-11-30 is closed).
- **Shards inside the floor** (**proposed**): the World Portal's `tidal3` pieces, posed from the sheet with no player near
  and with a player near, keep their rotated boxes at least 1 stud inside every floor edge (`world_portal_shards_inside_floor`,
  `Client/PortalMotionChecks`, run offline and in game). The shards may pass over pedestal bastion 4 (about 20 studs up).
- **Gate label** (**proposed**): the World Portal's label ("WORLD 2 / COMING SOON" in World 1, "WORLD 1 / ENTER" in World 2)
  hangs 15 studs up and 16 studs toward the spawn from the Portal's centre, sized 16 x 5 studs, so the roof never hides it
  and it clears the RACE START header in the join view by at least 8 px at 400, 720 and 1080 px tall
  (`join_labels_clear`). Text and colours stay.
- **Owner question**: in World 2 the Boss Gate guide Gojio's name tag is cut off at the left edge of the join view; no small
  tweak brings it in without losing the World Portal from the frame, and the Boss Gate stays (`docs/OWNER_QUESTIONS.md`
  "2026-11-30 hub layout H1").

## 5. Player plots: removed (owner 2026-11-11, design doc 4.43)

- Removed: the 7 plots, the Dojo squad (Showcase), the workshop stat boost and levels, the WORKSHOP panel and the remotes `WorkshopOpen`, `WorkshopUpgrade`, `SetWorkshopStat` and `SetShowcase`.
- Refund: at the first load after the change, a save with `WorkshopLevel` above 1 gets Money += the sum of `PayoutCurve.Cost(500, level - 1)` for levels 2 to `WorkshopLevel`, once (save VERSION 19); `WorkshopLevel`, `WorkshopStat` and `Showcase` are dropped at the next save.
- Retired tests: `dojo`, `workshop`, `workshop_phase2`, `workshop_boost`, `showcase`, `ui_workshop_modal`, `ui_workshop_showcase`; a `data` check covers the refund.

## 6. Tracks and biomes

As in `docs/TRACKS_AND_BIOMES_SPEC.md` (lengths x1.25 per track, 10 anime biomes), placed along the spiral.

## 7. First impression pass (owner 2026-11-03, design doc 4.24)

Draft: `tools/blender/plaza/build_plaza.py` (1 Blender unit = 1 stud, positions are world studs), reviewed by the owner
before any Studio work. All values below are **proposed**. Mesh and tri counts: printed by the build. Ledger: `tools/blender/plaza/plaza_assets.json`.
- **Sight line**: the spawn faces the gate across the plaza. The main path runs straight
  from the spawn to the StartPad. The SpawnLocation stays at the plaza centre and the StartPad stays where it is.
- **Start gate**: torii about 2x taller and turned to face the spawn along the path. Footprint stays clear of the road.
- **Path** (owner 2026-11-04): 12 wide and plain, with 2 stone lanterns on each side at its gate end. No small torii, lantern strings or banners.
- **Service positions**: section 4 Two wings (owner 2026-11-10; replaces the x = -72 service row).
- **Market** (owner 2026-11-04): one in-house stall built from the plaza kit in `build_plaza.py`, with auras and trails on display; it opens the same Market panel. No fork art (`SpawnMarketplace`, `MarketplaceBuilder` retired), no vendor stalls, no courtyard.
- **Rebirth** (owner 2026-11-04): the shrine is removed; Rebirth opens from its HUD tile.
- **Best Roll**: pedestal of radius 9 on the showpiece ring at (83.9, 3.1) (section 4, design doc 4.43; was the summon wing, before that (-8.5, -75)).
- **Spawn**: the 3-step terrace (section 4 Spawn showpiece): the `Showpiece` mesh over `SpawnArea`'s Terrace steps, with the spawn disc, its neon rim and the petal moat on top. The stone mosaic is retired (design doc 4.43). The terrace gains the L5 deck toward Race Start (owner 2026-11-29, 4.3).
- **Sky loop legs**: the leg in front of the MARKET sign moves to about 200 degrees (owner 2026-11-04). (Removed 2026-11-30 with the sky loop, 4.4.)
- **Exclusive pedestal** (owner 2026-11-10; replaces the 2 Legends, design doc 4.24 and 4.35; its place is L5 slot 1 since owner 2026-11-29, 4.3): one pedestal about 9 studs tall on the terrace's middle step at (11.6, 12.5), facing the spawn (design doc 4.43; was the summon wing's gate end), glow ring in the Mythic colour. Client-only (`Client/PlazaSkyLoop`, `PlazaAssets.Exclusive`): Saitamo's model, a `Shared/PlazaHeader` header SAITAMO over a MYTHIC label, and a prompt that opens the 999 Robux pass and names 350 studs/s; the prompt is off once owned. No Legends remain. **Hidden for now** (owner 2026-11-29): `PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE = false` keeps the stand and statue out of the spawn; the pass and code stay.
- **Sky loop**: a raised ribbon above the plaza at radius about 62, height about 30, carrying the client-only runners. (Removed 2026-11-30, owner: replaced by the outline track, 4.4.)
- **Wayfinding**: RACE START banner on the torii under its tie beam; large flat MARKET sign on the Market, facing +x (owner 2026-11-04; no arch). Client/PlazaWayfinding draws the floating labels (Race Start from `PlazaAssets.Landmarks`)
  as client-only attachments, so streaming never hides them.
- **Service headers** (owner 2026-11-04; the POTIONS header removed 2026-11-30 with its stall, 4.4): `Shared/PlazaHeader` builds every floating header, plain GUI Instances with no image asset. Emblems and colours (proposed): RACE START green star, MARKET purple gem, SHOP blue gem, POTIONS magenta gem, INDEX gold star, SENSEI orange star. Client/PlazaWayfinding draws Race Start, Market, Shop, Potions and Index; Market, Shop, Potions and Index share one size, show out to about 150 studs and hide within about 10. SpawnArea builds Sensei on the server.
- **Reveal** (Client/ArrivalFlow): first join, after the loading screen, a skippable camera sweep of about 5 s that ends, skipped or not, behind the player looking at the gate; Reduced Motion: a still of the plaza, then a cut.
- **Starter pick**: popup with a lighter dim, opens after the reveal, with a watchdog so it always opens. A pick plays a petal burst and the character's hero pose beside the spawn for about 4 s; the first auto-roll waits about 5 s so its result card does not cover it.
- **Trail**: 12 flat neon discs along the path pulsing in a wave toward the gate, with petals drifting the same way, until the first run. Reduced Motion: steady discs, no petals.
- **Daily hold**: the Daily panel's auto-open waits until a new player's first run ends; its HUD button still works. "New" survives a rejoin: no money earned, no track beaten, no Daily claimed.
- **Gate burst**: petals and gold at the pad when a new player's first run starts within 40 studs of the gate.
- **Fresh-save checks**: in Studio only, ReplicatedStorage attribute `TestSaveKey` = "<name>" (set in Edit before Play) plays on a separate save `Test_<name>_<userId>`; a new name is a new save. Read once at server start; leaderboards skip these sessions. Clear it afterwards: the `data` scenario expects real keys. Do not send gifts in a test session: `GiftRoutes_v1` still uses the real buyer id.
- **Harness saves** (design doc 4.24, 2026-11-24): `ServerTest/HarnessSave.Isolate()` runs before any harness changes a player (server tests, `UiTestSetup` fixtures, `UiTestSetupRequest`, and on `UiTestRun` / `UiTestClick` / `UiTestScenario` set from the Server datamodel). It calls `PlayerData.IsolateForTests()`: saves go to `Server/ShadowStore`, an in-memory store that reads each key from the DataStore once and never writes it; `PlayerData.SetStore(nil)` returns to that copy. Gift routes go to memory, leaderboards skip. The server then sets ReplicatedStorage `SaveIsolated` = true; the client harness waits 10 s for it and otherwise reports `save_isolated` failed and runs nothing. A trigger set only on the Client datamodel is refused. The real save keeps this session's lock until it times out (120 s), so the next Play can wait up to that long to load. Test: ServerTest `harness_save`.
- **Load** (2026-11-10): the loading screen waits for `TerrainNearReady` (plaza and Track 1 terrain, their stand-in ground cleared), `PlazaReady` and, per on-screen character (team, Legends, starters), the `CharacterModels` attribute `Loaded_<id>` (set after each model's load, failed or not). It then preloads what is on screen in 4 streams: images only from HUD ScreenGuis visible at join; hidden panels load behind the game. After the screen closes and `CharacterModels` Ready is set, the other characters preload `LATER_CHUNK` (4) at a time with `LATER_PAUSE` (0.5 s) between calls (placeholders). The starter pick and the pick reveal wait on their own ids' `Loaded_<id>`.
- **Sensei**: beside the gate (section 4; `CheckpointConfig.NPC_POS`).
- **Trees** (owner 2026-11-04): one Great Sakura, at (80, 118), just past the floor's edge, clear of the road, with a solid invisible trunk. No smaller trees, planters or benches.
- **Atmosphere**: zone 0 has a petal emitter (Rate 10, Reduced Effects rules as other zones) and `AmbForest` + `SfxWindChime` at volume 0.2.
- **Index icon**: a fan of three cards, in-house (`tools/blender/plaza/index_icon.py`), replaces the car (section 1).

## 8. Tests (written first)

- `runner`: body is a humanoid rig with no wheels / VehicleSeat / suspension; anchored; upright (up Y >= 0.999) on
  every track at normal and max stat speed; on path (deviation <= `MaxPathDeviation`); exact cruise speed; pad paid
  once; NPC rival uses the same rig.
- `scrap`: no `CarFactory`, `CarPhysics`, `CarConfig`, `VehicleSeat`, wheel parts or car assets in the place or in
  `src/`; no `Cars` collision group.
- `world_layout`: hub at the centre, Track 1 start at the start gate, no overlaps, baseplate
  covers everything, one SpawnLocation.
- Track tests per `TRACKS_AND_BIOMES_SPEC.md`.
