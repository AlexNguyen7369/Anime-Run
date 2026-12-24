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
- **Plaza size** (the square floor, its growth parts and tree pit, and "nothing approved moves" replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" items 1, 5, 7 and 9) (owner 2026-11-26: "Go ahead and expand spawn location radius to your descretion. You approve this change";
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
- **Start gate**: a large torii-style gate (the torii replaced 2026-11-30 by the pagoda gate, 4.5); walking through it starts the run (the
  IVS `StartPad` rules and cooldown, tag `StartPad`).
- **Two wings** (owner 2026-11-10, design doc 4.24; replaces the service row; **positions replaced 2026-11-11 by the Spawn showpiece below**): same panels, prompts and remotes as now. Positions were Roblox world (x, z) at the floor, from the Blender draft `assets/plaza_draft/Layout_C.png`. The path axis runs from the spawn (0, 0) to the gate pad (-84, 78).
  - Economy wing, each front facing (0.68, 0.73): Shop (-13.7, -50.0), Potions (-29.8, -35.1), Market (-46.0, -20.1), Index (-62.1, -5.1). (Potions removed 2026-11-30, 4.4.)
  - Summon wing, each front facing (-0.68, -0.73): Best Roll (43.3, 14.3), Sidekick summon altar (26.8, 40.6), Saitamo exclusive pedestal (-3.4, 53.7) (owner 2026-11-10; was Legends (0.8, 53.8) and (-7.6, 53.5)).
  - Sensei (-80.0, 57.9), facing the path. The Great Sakura stays at (80, 118). The Sidekicks stall is removed.
  - Floating headers move with their buildings; the altar gets a SIDEKICKS header like the row's.
- **Replaced 2026-11-25 (owner, 4.2):** the Index, Team altar and Saitamo pedestal positions and the sky-loop posts below give way to the fuller layout of 4.2; every other position in this section stays.
- **Spawn showpiece** (owner picked draft C "Terrace, wide court" 2026-11-11, design doc 4.43; built the same day): a raised landmark at the spawn, the six service buildings on a ring round it, every front facing the spawn. Roblox world (x, z) at the floor; sizes proposed, the arrangement fixed.
  - Terrace (`Showpiece` mesh over `SpawnArea`'s Terrace1-3 cylinder stand-ins, which keep the collision): 3 steps of radius 26 / 20 / 14, each 0.8 tall, top at y 3.4 (`SpawnArea.SPAWN_TOP`); the SpawnLocation and the walk spawn on the top step; a spawn disc of radius 9.5 with a neon rim; a petal moat from radius 10 to 13.4 with 8 bloom jets and 8 small lanterns baked into the mesh. The spawn mosaic is retired. The path's stones start 27 studs out (replaced 2026-11-29 by the owner's L5 deck, 4.3: they start at 56).
  - Saitamo exclusive pedestal on the middle step at (11.6, 12.5), rig feet at y 5.2, facing the spawn (-0.68, -0.73) (moved 2026-11-25 to (-16.5, 4.4), 4.2; moved 2026-11-29 by the owner's L5 to slot 1 of the deck, 4.3, and still hidden; replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 3: pedestal 1 of three on the right, facing the spawn, still hidden).
  - Ring of radius 84 (`build_plaza.py` `ring_spot`): one slot every 45 degrees from the gate's angle, the slot on the gate axis empty and the one before it the Team altar (owner 2026-11-17, design doc 4.45: (-3.1, 83.9), a stacked octagonal shrine of 3 tiers with cyan edge light, prompt "Team", sizes **proposed**). Shop (-83.9, -3.1), Potions (-57.2, -61.6), Market (3.1, -83.9), Index (61.6, -57.2), Best Roll (83.9, 3.1), Sidekick summon altar (57.2, 61.6) (the ring's spots, the Team altar's included, replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" items 1, 5 and 6). The draft had the ring at 88, where the Shop and Best Roll backs touched the floor edge (x +-94).
  - Unchanged: gate pad (-84, 78), torii and its 4 lanterns, Sensei (-80.0, 57.9) facing the path, Great Sakura (80, 118), sky loop (radius 62: the ring stands outside it, the terrace inside), the 188 x 220 `Floor` part (the floor grows round it, "Plaza size" below). (The sky loop is replaced 2026-11-30 by the outline track, 4.4. The torii and its 4 lanterns, the Great Sakura, the `Floor` and the ring's positions replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub"; the gate pad and the Sensei stay. The Sensei's spot replaced by 4.5 draft 2, approved with design doc 4.43 "Sakura Dojo Hub" item 9, confirmed by the owner 2026-12-24, "go ahead with your rulings to the questions": world (-85.7, 40.0), flanking the Race Start gate's right end, **proposed**; was (-80.0, 57.9).)
  - Floating headers move with their buildings (Client/PlazaWayfinding). Positions are copied in `SpawnArea`, `LeaderboardConfig.BEST_ROLL`, `PlazaWayfinding`, the `spawn_area` scenario and `PlazaAssets` (generated).
- **Index board** (scroll wall) and the checkpoint NPC as a **sensei**
  (same `CheckpointService` rules).
- Look: a few lanterns, one cherry tree (replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub": many sakura, lanterns along the carpet and rim), stone paving, wooden roofs; no logos or real names (design doc section 5).

### 4.1 Cyber accents (owner 2026-11-10, design doc 4.24 "Dojo with cyber accents")
Added on top of the plaza as built; nothing is moved, hidden or relit, and there is no wall, door or enclosure.
`Server/PlazaAccents` builds them once at start (Workspace folder `PlazaAccents`, called from `Main` in a `pcall`, so
a failure only warns). Places come from `Shared/PlazaAssets` `Placed` and the Blender draft's geometry. Every part is
anchored, non-colliding (CanCollide, CanTouch and CanQuery off) and casts no shadow. Sizes, colours, amounts and
positions are **proposed**; warm gold, amber and paper, one pink accent, matching the HUD.
- **Torii** (pad (-84, 78); replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub": thin neon trim on the pagoda gate and the roofs, toned to fit): a gold neon line on both faces of the tie beam (26 wide, 27 up) and an amber line up the
  inner side of each post (22 tall, 3 to 25 up). 4 parts.
- **RACE START scanning ring** (replaced by the owner's portal pick `gyro`, owner 2026-11-29, `docs/PORTAL_MOTION_SPEC.md`; kept until that build ships): a vertical gold holo ring (radius 7, centre 8.5 up, 14 bars, 25% clear) in the gate's
  opening, turning about its vertical axis on near clients (tag `BiomeSpin`, `Client/BiomeAmbience`). 14 parts.
- **Stall roofs**: a neon line under the lower roof's front eave of Shop (gold, 14.5 wide), Potions (pink, 14.5; removed 2026-11-30, 4.4) and
  Market (amber, 20). 3 parts (2 since 2026-11-30).
- **Wall screens** (dropped 2026-11-30, 4.5, design doc 4.43 "Sakura Dojo Hub" item 7): one small lit screen per stall on the back wall's inner face, seen through the open front, a neon
  frame in the stall's colour round a paper-to-amber glow: Shop and Potions (removed 2026-11-30, 4.4) 4 x 2.2 at 6.2 up, Market 5 x 1.6 at
  6.8 up. 6 parts (4 since 2026-11-30).
- **Drones** (spots replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub"; the drones stay, restyled): 4 warm steel discs (4 across) with a gold rim (one pink) and an amber lamp with a soft light, 15 to 18
  above the 4 stone lanterns by the gate, bobbing on near clients (tag `BiomeBob`). 12 parts.
- Total 39 parts, 4 lights. No new client script, asset or sound.


### 4.2 Redrafted spawn pieces (owner 2026-11-25; looks approved as renders; on in both worlds, except the boss gate and its guide, which have their own switches; the merchants' switch is on, owner 2026-11-25; the boss gate and its guide are on in World 2, owner 2026-11-26)
The same in both worlds unless a line says otherwise (owner: "consistent with world"); replaces "services unchanged" in
WORLD2_SPEC for the stalls. Renders: `assets/plaza_draft2`. Prompts and panels stay; positions stay except those the fuller layout below replaces; every size **proposed**.
- **Proposed**: a piece with any of its parts missing after loading counts as not loaded, so its stand-in stays (the sky loop has none and is absent; the sky loop is removed 2026-11-30, 4.4).
- World gate: gate draft B (shrine gatehouse). Position, lock rule and destination unchanged. Proposed: the label moves up,
  a non-disc touch part, a locked and an open mesh.
  - Position replaced 2026-11-29 by the owner's L5 (4.3: plaza (-40, 110), hub-local (78, 30)), then 2026-11-30 by hub
    layout H1 (4.4: plaza (-70.51, 2.70), on the right; first H1 build (-71.4, 18.6)); replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 1: the ahead-right terrace; replaced 2026-12-02 by 4.5 "Remodel draft 3", design doc 4.43 "Sakura Dojo Hub" item 12: the ahead-left terrace beside the Boss Gate, world (43.5, 120.4); replaced 2026-12-02 by 4.5 "Remodel draft 4", design doc 4.43 "Sakura Dojo Hub" item 13: the Boss Gate's old spot, world (-13.88, 111.14), whole in the join view. Lock rule and destination unchanged.
  - Label replaced 2026-11-30 by 4.4 "Gate label": it hangs in front of the roof, toward the spawn, so the roof still never
    hides it.
- Boss gate (new): gate draft A (stone ring). Owner 2026-11-25: stands next to the Summon altar (spot replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 8: the ahead-left terrace; replaced 2026-12-02 by 4.5 "Remodel draft 4", item 13: back-left behind the Shop, world (136.3, 7.17)) (read of "spawn altar";
  spot S4 (2.5, 94.8) facing the spawn, full size, owner 2026-11-25 "approved all", orchestrator's reading), does the same as clicking the Bosses button (opens the Bosses
  popup), closed while no boss event is active and open while one is. **Proposed**: closed, its prompt does nothing (replaced 2026-11-30, owner, design doc 4.43 item 9: at rebirth 2+ the prompt opens the Bosses popup even with no event; below rebirth 2 it denies; 4.5); it
  changes no boss rule, timing or reward; below the rebirth level that hides the Bosses button it stays closed (replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 8: below rebirth 2 its prompt shows a locked message; from rebirth 2 it opens the Bosses popup; the look's rebirth condition replaced 2026-12-02 by 4.5 "Boss Gate" Look: open in an event for every rebirth).
  Owner 2026-11-25: the closed gate is the approved draft as it was (no added rim or back plate).
  Owner 2026-11-26: "Ensure boss gate added to world 2 location, gate A of approved gate blends": the gate stands in World 2's
  spawn at S4 with the uploaded draft A meshes (`BossGateClosed` 125398438490160, `BossGateOpen` 85973554587379);
  `BossGateConfig.LIVE` is true in World 2 only. World 1 keeps it off (the owner named World 2; lead's reading) (replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 8: on in both worlds; the guide stays World 2 only). The guide
  keeps his own switch (`BossGuideConfig.LIVE`): on in World 2 only too (owner 2026-11-26, "Approve 1-4", item 4), the same
  per-world table as the gate's.
- Layout (owner 2026-11-25): the Saitamo statue and the Index board may move so they block nothing (the world gate, the
  Summon altar and the boss gate from the spawn). Fuller layout approved (owner 2026-11-25, same words and reading): statue (-16.5, 4.4) (replaced 2026-11-29 by the owner's L5 slot 1, 4.3), Index (76.7, -34.2), Team altar (-35.0, 76.4) (Index and Team altar spots replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub"), loop posts 45 to 19, 100 to 75, 315 to 322 degrees; to fix while building: the gate's left pillar cut on the join view, the statue over the RACE START sign. The
  Index keeps its prompt, panel and header. The sky loop and its posts (removed 2026-11-30, 4.4) stay in that
  layout. Owner, same day: "propose new format of spawn if needed": a fuller new layout may also be proposed; nothing
  moves until the owner approves it.
- Summon altar: World 1 draft B (great lotus), World 2 draft A (twin-roof stage). The only difference between the worlds'
  pieces. Prompt, summon page, Rebirth 2 lock and the turning Mythic are unchanged, but the Mythic's size on
  the new altars: 17.5 studs (World 1), 25 (World 2); the floating header stands over the crest (owner 2026-11-25).
  Locked, the Mythic is a silhouette of colour (74, 66, 92) on the lotus and (132, 120, 152) on the dark roof stage (owner 2026-11-25), kept after the Studio
  pictures with no contrast limit (owner 2026-11-25, question 31: "keep colours, drop the limit"; measured worst 1.51 on the lotus and
  1.03 on the roof stage, `tools/blender/plaza/locked_backdrop.py`, for reference only). **Proposed**: it is opaque, and today's
  altar keeps (24, 22, 30) at 25% clear. (The altar's locked look and the locked Mythic silhouette colours scrapped 2026-11-30
  by design doc 4.43 "Sakura Dojo Hub" item 5: the altar always shows its open look and its prompt denies a player below rebirth 2; 4.5.)
- Markets: draft B (rift shrine) for Shop, Potions, Market, Index and Sensei in both worlds. The cyber accents stay on them (owner 2026-11-25). (Potions removed 2026-11-30, 4.4.)
- Merchants (owner 2026-11-25, "approved merchant casts"): existing roster models, the same in both worlds: Shop
  `sea_navigator` (Nammi), Potions `leaf_medic` (Sakara; removed 2026-11-30 with its stall, 4.4; returns 2026-11-30 as the Items keeper, 4.5, S1; the new Quests keeper `fr_hero` (Himmal) and Team keeper `sea_captain` (Lufy) are in 4.5), Market `ds_flame` (Rengoko), Index `fr_mage` (Frierin), Sensei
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
| Sensei (spot replaced 2026-11-30 by 4.5 draft 2, approved with design doc 4.43 "Sakura Dojo Hub" item 9, owner confirmed 2026-12-24: world (-85.7, 40.0), hub-local (32.3, -40.0), **proposed**) | (-80.0, 57.9) | (38.0, -22.1) | 99 | 7 R |
| Summon altar | (57.2, 61.6) | (175.2, -18.4) | 84 | 90 L |
| Great Sakura | (80.0, 118.0) | (198.0, 38.0) | 143 | 81 L |
| Best Roll (spot replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 1: world (-42.0, 84.1), **proposed**) | (83.9, 3.1) | (201.9, -76.9) | 84 | 135 L |
| Index | (76.7, -34.2) | (194.7, -114.2) | 84 | 161 L |
| Market | (3.1, -83.9) | (121.1, -163.9) | 84 | 135 R |
| Potions | (-57.2, -61.6) | (60.8, -141.6) | 84 | 90 R (removed 2026-11-30, 4.4) |
| Shop | (-83.9, -3.1) | (34.1, -83.1) | 84 | 45 R |

- World Portal (owner 2026-11-29): gate draft B at plaza (-40, 110), hub-local (78, 30), facing the spawn as before; look,
  label, lock rule, destination and touch box unchanged. (Position replaced 2026-11-30 by 4.4: plaza (-70.51, 2.70),
  hub-local (47.49, -77.30), on the right; replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 1: the ahead-right terrace; replaced 2026-12-02 by 4.5 "Remodel draft 3", design doc 4.43 "Sakura Dojo Hub" item 12: the ahead-left terrace beside the Boss Gate, world (43.5, 120.4); replaced 2026-12-02 by 4.5 "Remodel draft 4", design doc 4.43 "Sakura Dojo Hub" item 13: the Boss Gate's old spot, world (-13.88, 111.14), whole in the join view.) It replaces the "Position ... unchanged" of 4.2, WORLD2_SPEC "Gate"
  hub-local (194, -176) and `SpawnArea.WORLD_GATE_POS` (`src/shared/SpawnArea.luau`). In World 2 it is the return gate at the
  same spot.
- Boss Gate (owner 2026-11-29, unchanged): S4 (2.5, 94.8) as 4.2. L5 does not turn or move it. (S4 replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 8: the ahead-left terrace, both worlds; replaced 2026-12-02 by 4.5 "Remodel draft 4", item 13: back-left behind the Shop.)
- Terrace deck (owner 2026-11-29; replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 4: the deck is removed): the three steps of radius 26 / 20 / 14 stay; a deck is added over their gate side, a raised
  prow toward Race Start: 24 wide, at the spawn's height (y 3.4, `SpawnArea.SPAWN_TOP`), from 13.5 to 48 studs out along the
  path, with a balustrade, ending in four broad steps down to the path at 56 studs. The path's stones start at 56 studs (was 27);
  the path stays 12 wide and plain (section 7). The stairs end 6 studs before the sky loop's arch posts (the loop is removed 2026-11-30, 4.4). It needs a new
  `Showpiece` mesh and new collision stand-ins in `SpawnArea`.
- Pedestal slots (owner 2026-11-29; replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 3: three pedestals on the right, no buds, facing the spawn): four bastions on the deck's right-hand balustrade (the player's right, facing Race Start),
  each 8.4 square with 1.6 between them; the left side stays open to the gates (since 4.4 the World Portal is on the right; owner question in `docs/OWNER_QUESTIONS.md` "2026-11-30 hub layout H1"). Each slot is the Saitamo pedestal's plinth.
  All four are built as sealed lotus buds: a slot with no statue shows a sleeping white glow and a sealed lotus bud on a gold
  collar. Slot 1 is the Saitamo pedestal's place; it stays hidden (`PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE = false`, owner
  2026-11-29 "stays hidden"), so slot 1 shows the bud; turning the switch on puts the statue, header and prompt of section 7 on
  slot 1. Slots 2 to 4 have no pass.
  Facing (owner 2026-11-30, "Face the path"; for the new pedestals replaced the same day by "Face the spawn", 4.5): every slot, and the statue on slot 1 when it returns, turns toward the walkway as drafted, so players walking to the race see them front-on; this replaces the older "statue faces the spawn" reading for the slots.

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
  part" (section 4); the floor edges and every piece at least 2 studs inside them; the ring of 84 and its buildings. (The torii,
  the Great Sakura, the `Floor` and its edges, the ring of 84 and its buildings, and the deck and slot 1 above replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub".)

### 4.4 Hub layout H1 (owner 2026-11-30, design doc 4.43 "Hub layout H1")
Both worlds' hubs. Left and right are the player's at the spawn (0, 0) facing Race Start: facing (-0.7328, 0.6805), right
(-0.6805, -0.7328) (world x, z; world = hub-local - `SpawnArea.CENTRE` (118, -80)). Positions **proposed**; the
arrangement is fixed (owner 2026-11-30). This replaces the World Portal's place of 4.3, the Shop, Potions and Index slots
of 4.2 and 4.3, and the sky loop of section 7. (The positions below and the outline corners round `SAKURA_PIT` are replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub".)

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
  corners (replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 10: the round outline) (-89, -114), (126.6, -114), (126.6, 127), (97, 127), (97, 105), (63, 105), (63, 127), (-89, 127), closed
  (lap about 957 studs). Width 1.2, 0.1 thick, top 0.12 over the floor top, colour #39C8FF in World 1 and the World 2
  plaza cyan (design doc 4.47); no collision, touch, query or shadow. Built by `SpawnArea` as Model `OutlineTrack` from
  one corner list (`SpawnArea.OutlineTrack()`), which the client also follows.
- **Runners**: 3 client-only rigs (design doc 4.24 "2-3"), evenly spaced along the lap, on the floor at hip height, 80
  studs/s (**proposed**), turning at the corners; hidden while the camera is over 450 studs from the plaza; trails off
  with Reduced Motion. They are not players or NPC rivals and touch nothing.
- **Clear**: nothing of the new layout stands on the spawn terrace, the deck, the path or the gate pad; the strip lies
  flat and passes under the torii and past the World Portal's foot without blocking a walk.
- **Join view**: Race Start, the RACE START sign and the World Portal stay in the join frame (`l5_join_*`) (the World Portal's part replaced 2026-12-02 by 4.5 "Remodel draft 3": the portal is out of the join view; brought back 2026-12-02 by 4.5 "Remodel draft 4": the portal is whole in the join view).
  `SpawnArea.JOIN_CAMERA.Head` 4.5 -> 5.5 (**proposed**, `docs/CAMERA_SPEC.md` "Join") keeps the portal's roof inside the
  frame. The pedestal bastions on the right hide about a fifth of the portal's lower-left from the join eye (owner
  question, `docs/OWNER_QUESTIONS.md` "2026-11-30 hub layout H1").
- Uploaded plaza and portal meshes keep their ids; only their placements move.
- **Limits the tests hold** (**proposed**): World Portal footprint at least 3 studs from the deck and its bastions and 5
  from the path (replaced 2026-12-01 by 4.5 option A: at least 3 from the red carpet, lead's reading, proposed; moot since 2026-12-02, 4.5 "Remodel draft 3": the portal stands ahead-left, far from the carpet; still moot under "Remodel draft 4"); the outline strip at least 0.5 studs from any ground piece (a part whose bottom is under 6 studs over the floor top) and 4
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

### 4.5 Sakura Dojo Hub (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub")
Both worlds' hubs, rebuilt from the owner's reference (look and layout only). The Blender layout draft 2 and the full
review were approved by the owner on 2026-11-30 with every recommended pick (design doc 4.43 item 9: L1-L6, A1-A4,
B1-B5, S1-S5, G1-G5, D1-D3); its positions are `assets/hub_draft/report.md` "Positions (draft 2)", which this section
follows. Every size, position and budget here stays **proposed** (tunable); the arrangement is fixed by the design doc. Directions use the frame of 4.4: facing (-0.7328, 0.6805), right (-0.6805,
-0.7328), world (x, z), spawn (0, 0). Positions below are given as an angle from straight ahead (+ to the right) and a
distance from the spawn.

**Ground.** Floor top y 1, spawn terrace unchanged (top y 3.4). Layout draft picks (owner 2026-11-30, design doc 4.43 item 9): the plateau fills the unused space inside Track 1's loop to the left and behind (about 1.4 times the first draft's area; the bigger lobby keeps its lower hills, L1, and the off-centre spawn, L2); the gate stands just ahead of the pad; the outside slope is 30 degrees; the World Portal terrace top is at most 6; the ridge has a saddle behind the Boss Gate (since 2026-12-02, "Remodel draft 4", the saddle lies behind the World Portal; kept there by the owner, "a, keep the dip"). The redrafted positions in `assets/hub_draft/report.md` are approved (owner 2026-11-30) and replace the first-plan angles and distances; the table below keeps the sizes and notes. Zone 0 (the plaza's lighting and ambience zone) is reshaped to cover the plateau without taking in Track 1 (lead's choice 2026-11-30, **proposed**). Before the plateau grew, the floor allows about 128 studs ahead and 138 to
the right before the west edge (x -94, 2 studs from Track 1's first straight, which runs back along the hub's right
side from the Race Start pad), and about 175 behind and 180 to the left. The plateau's rim follows `assets/hub_draft/report.md` "Plateau"
(from the spawn: ahead about 134, behind about 213, left about 213, right about 124; x >= -92 on the right and
ahead-right), proposed. The L5 prow deck, the L5 slots, the Great Sakura and its tree pit, and the `FloorRects` growth parts are
retired; the floor is rebuilt as one paved plateau plus collision stand-ins.

**Floor** (owner 2026-11-30, design doc 4.43 item 7: "brick tiles like what it shows in the reference photo with evident
divider"): stone brick tiles, warm pink-beige, laid in rings round the centre, with visible joints. Tile size, joint
width and colour and the band layout are **proposed**; the values follow the floor sample in `assets/hub_pieces/floor/`
once the owner approves it. World 2: the same tiles in the Rift Shrine palette (**proposed**).

| Piece | Position | Size | Note |
|---|---|---|---|
| Race Start pagoda gate | report.md (ahead, just before the pad) | 46 wide, 38 tall, 2 tiers (L3) | pad (-84, 78) and its link to Track 1 unchanged; gyro motion kept in the opening; crest pink in both worlds (G3) |
| Red carpet | report.md | 14 wide, to the gate's front | blossom motifs; lanterns both sides |
| Sakura islands | +-30 / 38 | radius 9 | one tree each (about 10 tall), low rail |
| Sensei | report.md (flanking the gate's right end) | | faces the red carpet, the path to Race Start (lead's choice 2026-11-30, **proposed**) |
| Best Roll pedestal | report.md (flanking the gate's left end) | as today | mirroring the Sensei |
| Boss Gate terrace | report.md (upper left) (replaced 2026-12-02 by "Remodel draft 4": B1, world (136.3, 7.17), back-left behind the Shop; its old spot holds the World Portal) | about 40 x 30 | stairs toward the spawn; gate faces the spawn; purple braziers (G4), generic komainu (G5) |
| World Portal terrace | (Spot replaced 2026-12-02 by "Remodel draft 3" below: candidate A, ahead-left beside the Boss Gate, world (43.5, 120.4), -67 / 128, facing its road (drafted yaw -30 off facing the spawn, **proposed**), out of the join view; replaced again 2026-12-02 by "Remodel draft 4": the Boss Gate's old spot, world (-13.88, 111.14), yaw 0, whole in the join view.) option A (owner 2026-12-01, "A approved"): terrace +26 / 72, about (-68.9, 20.9); the portal on the terrace centre; terrace and portal both turned 10 degrees left of facing the spawn; join camera Head 7.0 (`docs/CAMERA_SPEC.md` "Join"). (The +34 / 74 spot, world (-73.1, 11.4), with the portal at +34 / 86, owner 2026-11-30 "Keep it, whole in frame", replaced 2026-12-01.) | 38 x 30, top +6 | the approved World Portal unchanged and whole in the join view (replaced 2026-12-02: out of the join view, "Remodel draft 3"); kept inside x >= -92 |
| Leaderboards | report.md (upper left) (replaced 2026-12-02 by "Remodel draft 3": world (27.4, 71.9), -68 / 77, in front of the Index; replaced again 2026-12-02 by "Remodel draft 4": L1, world (7.64, -129.91), behind the spawn beside Items) | 3 boards, each 15.6 wide at the eaves x 20.8 tall to the crown (B3) (4 since 2026-12-09, design doc 4.52: HIGHEST ASCENSION added, one plinth 68 x 8) | one plinth, crowns gold/silver/bronze (the fourth violet, 2026-12-09); no header (B5); spot since 2026-12-09 (0.30, -124.33), "Remodel draft 4" "Fourth board" |
| Gamepass pedestals | report.md | 3 octagons, 7 across, 4 apart | aura rings purple, orange, blue; no figures, no lotus bud, no header (B5); each faces the spawn (owner 2026-11-30, "Face the spawn"); pedestal 1 is the hidden Saitamo place, the left (purple) one seen from the front (B2), plain like 2 and 3 |
| Index / Market / Shop | report.md (left) | stalls about 22 to 26 wide, the Shop 25 (S2) | fronts face the spawn |
| Quests / Team / Items | report.md (right) | stalls about 22 to 26 wide | fronts face the spawn |
| Summon altar court | report.md (behind) | about 104 across (A1), sunken 4 | wide stairs (about 50) from the plateau |

**Summon altar court.** Built on each world's existing altar mesh (World 1 AltarGreatLotus about 66 wide; World 2
AltarTwinRoof about 67 wide), which stays at the court's centre and is not remodelled. Added around it: a sunken
paved disc about 104 across (A1), a stepped gold and stone base ring, two gold rings orbiting the whole altar (A2; moving parts, about one
turn per 12 s and 18 s, opposite ways), magenta rune circles on the floor that pulse, two kitsune statues on short
plinths (collars red in World 1, purple in World 2, A3), 8 red sakura banners on the rim outside the railing (A4), lanterns, two sakura trees and a stream of petals rising round the Mythic model
(particles). The prompt and the turning Mythic model stay (SIDEKICK_SPEC); the locked look below rebirth 2 is scrapped (owner 2026-11-30): the court always shows the open look and the prompt denies a player below rebirth 2 with a short message (proposed). Moving
parts and particles are client-side; the gold rings, rune circles and every other court motion are part of the altar's
motion and follow "Altar motion and floor" below under Reduced Motion and REDUCED EFFECTS (owner 2026-11-30, M4-M5). The
altar's motion is outside design doc 4.48's fixed budget, which covers the three portal landmarks; it has its own budget
(owner 2026-11-30, M3, below).

**Leaderboards.** `LeaderboardService` and `LeaderboardConfig` are kept; only the board models change. Each board is
its own mesh with a cream panel part carrying a SurfaceGui: title, rows 1-10, #1 to #3 larger with crown colours. Rows
render in two columns, the name on the left and the value on the right (B1); Most Rolls values end in " rolls" (B4).
Stores, writes and reads are unchanged.
`LeaderboardService.render` targets the new models by name (`SpawnArea/Leaderboards/Board_<Id>`). Money Earned and
Most Rolls writes resume; Rarest Character continues. Fresh-save and harness sessions skip writes (design doc 4.24).

**Boss Gate.** Built in both worlds (`BossGateConfig.LIVE_IN` both true). Anybody can walk to it. Owner 2026-11-30,
"Opens Bosses popup": for a player at rebirth 2 or more its prompt opens the Bosses popup as before (4.2, design doc
4.37), where the event rules (teleport window, equipped Sidekick) apply unchanged; below rebirth 2 the gate shows a
locked message instead (wording **proposed**: "Rebirth 2 needed"). The rebirth-2 lock is at the gate only: the Bosses
button and the 30-minute invite keep their own rules. Its closed and open looks stay (4.2). Look (owner 2026-12-02, verbatim: "boss gate open for everyone"; design doc 4.43 "Sakura Dojo Hub" item 8; OWNER_QUESTIONS "2026-12-02 Boss Gate look below rebirth 2", A): closed while no event is active, open while one is, for every player at any rebirth including 0 (`BossGateConfig.IsOpen` no longer reads rebirth); the prompt's rebirth-2 lock is unchanged; tests `plaza_build` `boss_gate_open_any_rebirth`, `ui_boss_gate` `below_rebirth_looks_open` and `rebirth_0_looks_open`. Gojio (BOSS_GUIDE_SPEC) stays
World 2 only, so `BossGuideConfig.LIVE_IN` no longer matches the gate's.

**Stalls.** Items: potion stall front (bottles, red and yellow awning); prompt "Items" opens the Market on its Potions
tab; keeper `leaf_medic` (Sakara) returns (S1). Quests: gold-framed noticeboard under a small roof, its sign about 12 x
1.5 (S5); prompt "Quests" opens the Quests panel; keeper `fr_hero` (Himmal, S1), a World 2 character who loads in World 1
because a rig wears him (design doc 4.47 "Models"), as Frierin does. Team: a purple merchant stall with three generic
busts on gold, purple and green plinths (no character likeness, S3) on the Team altar's slab; prompt "Team" (design doc
4.45); keeper `sea_captain` (Lufy, S1). Motion (S4): the Market's aura ring turns and the Shop's gem floats, both off
under Reduced Motion and REDUCED EFFECTS. Prompts (lead's choice 2026-11-30, **proposed**, the Shop stall's values): Items
ObjectText "ITEMS", ActionText "Items"; Quests ObjectText "QUESTS", ActionText "Quests"; reach 10 for both.
Headers follow design doc 4.24 "Service headers"; the Items header and the Quests header are new (owner 2026-11-30, "Yes, both").

**Cyber accents** (owner 2026-11-30, "Keep, toned to fit"; replaces 4.1's torii trim, wall screens and drone spots). Thin
neon trim on the stall roofs and the pagoda gate and the drones stay, restyled to the Sakura Dojo look (warm gold and
sakura pink, thinner lines); the trim is gold in World 1 (G2) and cyan in World 2; the stall wall screens are dropped.

**Mountain ring and outside terrain.** Inside: stylised stepped cliff meshes (about 8 segments), sakura woods, lanterns,
two waterfalls into pools on the left and behind. Ridge about 8 to 12 studs above the floor, up to 17 (as drafted, L1:
the bigger plateau leaves a 22 to 30 stud strip before Track 1), with a saddle behind the Boss Gate terrace and peaks
either side (design doc 4.43 item 9) (the Boss Gate moved 2026-12-02 by "Remodel draft 4"; the ridge is drawn as before, so the saddle now lies behind the World Portal; kept there by the owner 2026-12-02, verbatim: "a, keep the dip", `docs/OWNER_QUESTIONS.md` "2026-12-02 Sakura Dojo Hub remodel draft 4"). Gaps at Race Start and the terraces (since 2026-12-02, "Remodel draft 4": the gap is at the World Portal terrace; none at the Boss Gate's B1, owner "a, keep the dip"). Outside: smooth Terrain (grass, ground, rock, a little moss) generated by
`TerrainShape`, sloping from the ridge down to the surrounding ground and blending into the track biome's terrain and
dressing. Proposed rule: from any road, no visible terrain face is steeper than 35 degrees over a rise of more than 20 studs,
apart from rock outcrops under 12 studs tall; no part wall faces a road. Along the right side (Track 1 within a few
studs) and on the right-behind side by the floor's south edge (z -119, Track 1 about 2 studs off, toward the altar
court and Items) the ring is a low mossy stone bank no taller than 6 studs above the floor, with the red railing on it.
Nothing of the hub or its terrain comes within 2 studs of any road (**proposed**, the floor's present gap).

**Altar motion and floor (owner 2026-11-30, "yes approved all", design doc 4.43 item 9).** Motion `surge` "Summon Surge" (sheets `tools/blender/hub/altar/motion/altar_{w1,w2}_surge.json`, 10 s loop, renders `assets/hub_pieces/altar/motion/`); the altar meshes are re-uploaded in parts (World 1: 13 back-row and crown petals; World 2: 11 fan pleats), shapes unchanged; budget per court 30 new moving pieces, 16 cut pieces, 6 emitters, 150 particles; Reduced Motion slow drift (period x4, no breath/beat/surge/burst; spirits, helix and ring riders hidden), REDUCED EFFECTS emitters off with pieces moving (this replaces "off under both" above for the altar); a 2 s summon moment to be drafted for approval. Summon moment built (owner "Approve as shown"); under Reduced Motion it is a slow 1-stud lift and glow over 2.4 s (rise 1.2 s, settle 1.2 s) so no point moves faster than 2 studs/s (lead's choice 2026-11-30, **proposed**); everyone within about 300 studs of the court sees it (server broadcast, display only; a summon while a moment plays starts none; lead's choice, **proposed**). Floor: 4 x 2 bricks, running bond, rings over the whole plateau via a floor mesh with ring UVs (replaced 2026-12-02 by "Remodel draft 3", design doc 4.43 item 12: the bricks pave the paths, plazas, court approach and court walk; the floor between is grass with mounds, terraces and gardens; the HubFloor mesh is not placed) (tile texture 16 x 16 studs, joints 0.2; `assets/hub_pieces/floor/`), bands 2 wide and 0.2 high (about 1,110 tris), no radial seams, spawn terrace steps paved too; all **proposed** sizes.

**Build answers (owner 2026-11-30, design doc 4.43 item 9).** Summon moment approved as drafted (`tools/blender/hub/altar/motion/altar_{w1,w2}_summon.json`, 2 s, renders `assets/hub_pieces/altar/motion/*/summon/`); the court is trimmed to 13,500 triangles per world as exported (one-sided or thicker railing and banner cloth); the World Portal terrace moves until the portal is whole in the join view (Balcony prow item 1 kept; replaced 2026-12-02 by "Remodel draft 3": out of the join view; whole in the join view again since "Remodel draft 4", on the Boss Gate's old spot): terrace at +34 / 74 (world (-73.1, 11.4)), 3 studs further out than draft 2 and 10 degrees toward the Race Start axis, the portal 12 studs behind its centre at +34 / 86 (about (-85.0, 13.3)); asked again, the owner answered "Keep it, whole in frame" (2026-11-30, https://claude.ai/artifact/E3hUmWyvtdk437aG7zCZK1), which replaces L6's "toward the spawn"; at rebirth 2+ the Boss Gate prompt opens the Bosses popup with or without an event.

**World Portal spot, option A (owner 2026-12-01, "A approved", design doc 4.43 item 9).** (Spot, the 3.5-stud road note for this spot, the carpet clearance and "whole in the join view" replaced 2026-12-02 by "Remodel draft 3" below; the old spot holds the koi pond; Head 7.0 and the islands stay. Spot replaced again 2026-12-02 by "Remodel draft 4": the Boss Gate's old spot, whole in the join view.) Terrace 38 x 30, top +6, at +26 / 72 (world about (-68.9, 20.9)), the approved portal on its centre; terrace and portal turned 10 degrees left of facing the spawn; the full portal extent (29.6-deep body, tidal3 rings) 3.5 studs from both worlds' roads and inside the rim; join camera Head 7.0 (CAMERA_SPEC "Join"). Sakura islands ±30 / 38, radius 9. Positions in `assets/hub_draft/report.md`; this replaces the +34 / 74 spot of "Build answers". The portal keeps at least 3 studs from the red carpet (the carpet is not a road; option A puts it 3.45 away; lead's reading, **proposed**).

**Remodel draft 3 (owner 2026-12-02, "go with A, approved all, just make sure there is a road path to World Gate as well"; design doc 4.43 "Sakura Dojo Hub" item 12).** Review page https://claude.ai/artifact/7aXB7MLAtkv9Dx4dGUBk2j; numbers from `assets/hub_draft3/report.md` (candidate A), `assets/hub_pieces/altar_gates/notes.md` and `tools/blender/plaza/remodel_sakura_hub.py` `network()`. Every value here is **proposed**; the arrangement is fixed by the design doc. Both worlds use the same numbers.

| Piece | Position | Note |
|---|---|---|
| World Portal (candidate A) (replaced 2026-12-02 by "Remodel draft 4": the Boss Gate's old spot, whole in the join view; this spot becomes lawn) | world (43.5, 120.4), -67 / 128, terrace and portal face their road: drafted yaw -30 degrees off facing the spawn (**proposed**) | replaces option A's +26 / 72; terrace 38 x 30, top +6 as before; 16.0 studs from the Boss Gate terrace (the draft aimed at 8-15; closer spots are partly inside the join frame); 43.7 studs from World 1's roads, 119.5 from World 2's; out of the join view at Head 7 (nearest point about 7 px past the frame's left edge at 1600 wide) |
| Leaderboards (replaced 2026-12-02 by "Remodel draft 4": L1 behind the spawn beside Items; this spot becomes lawn) | world (27.4, 71.9), -68 / 77 | was -63 / 128 (draft 2); in front of the Index, still first on the left; 9.7 from the Boss terrace, 7.9 from the Index, 25 from the portal terrace; out of the join view |
| Koi pond | +30 / 64 (on the old portal spot, +26 / 72) | ellipse about 25 x 16, its short axis along the koi bridge path; a red arched bridge |
| Altar gate ring | court centre (93.8, -87.1); court-local frame, -Y toward the spawn | see below |

**Paths and plazas** (stone paving with brick bands about every 18 studs, stone kerbs; widths are full widths):
- Plazas: round the spawn terrace (radius 37); a stone avenue 24 wide along the red carpet from 24 to 96 ahead (the carpet stays on it); the Race Start plaza (about 30 deep x 86 wide); a plaza at the Boss Gate stair foot (r 12), the World Portal stair foot (r 11), the Leaderboards (r 13), each left-street stall (r 10) and each right-street piece (r 9).
- Race Start gate (Studio run 4, lead 2026-12-02, **proposed**): world (-73.16, 69.92), 1.93 from draft 2's (-73.3, 68.0): moved toward the pad so the built gate's back stands within 1 of the pad (about 0.6; the pad (-84, 78) is fixed), and 1.5 to the right so its post keeps 0.64 off the runner lane. Facing unchanged.
- Main paths (the portal trunk, the portal road and the Leaderboards path replaced 2026-12-02 by "Remodel draft 4": the Boss Gate's road serves the World Portal; the Boss Gate and the Leaderboards get new paths there): Boss Gate 10 wide from the spawn plaza along -40 degrees; the **boss + portal trunk**, 12 wide, from the spawn plaza (-40 / 34) to -40 / 70, then the **portal road**, 12 wide, to the portal's stair foot (owner: "a road path to World Gate"); Leaderboards 9 wide; the left street (Index, Market, Shop) and the right street (pedestals, Quests, Team, Items) 10 wide each.
- Garden paths (flagstones, 6 wide; replaced in part 2026-12-02 by "Remodel draft 4": Best Roll's path now ends at the World Portal, the two Leaderboards paths and the Shop to gate 090 path are removed, the Items to gate 270 path is closed by the Leaderboards, the behind-left walk becomes the Boss Gate's road): Best Roll to the Boss Gate; Leaderboards to the World Portal; Leaderboards to the Index; the Shop to the court's side gate 090 and Items to side gate 270 (8 wide through the gates); the koi bridge path from the carpet avenue over the pond to the pedestals; a behind-left garden walk between the Shop and the court.
- Court: an approach 44 wide through the main gate to the court's stairs; a paved walk round the court from r 52.3 to r 62.4.
- A promenade about 5 wide under the runner lane (not in the Race Start gap) was drafted; dropped 2026-12-02 (lead's decision, **proposed**): it is not built, because the lane strips must stay off paving.
- Along the paths (draft counts, World 1, candidate A; the Studio build trims them): 33 stone lanterns and 24 benches. (Replaced 2026-12-02 by "Remodel draft 4": 8 lanterns, the carpet's, and 1 bench inside the plateau.)

**Ground and dressing.** (Counts, terraces and tree sizes replaced 2026-12-02 by "Remodel draft 4" "Dressing"; the mound and slope limits and the r 66 rule stay.) Mounds up to about 4.3 studs, no ground slope over 35 degrees, kept low in the join view; 12 raised planted terraces with stone retaining walls, tops 3.3 to 6.8 over the floor, steps on 11; no mound, tree or bush within r 66 of the court centre. These are the draft's counts (`assets/hub_draft3/report.md`, World 1 and World 2 alike, candidate A); the Studio build trims them: 116 sakura trees in three sizes (44 / 48 / 24), 121 sakura bushes (including 31 far bushes) and 161 shrubs, 20 flower beds, 41 rock sets, 72 moss patches, 2,853 petals. Outside: layered hillside colour (foot grass, darker woods, mossy crests, rock where steep), 46 trees and 2 rock outcrops on the ring and hillside, and 6 ridge torii; few outcrops fit (most spots are within 2 studs plus a crown of a road). Clearances to every road stay at least 2 (draft, World 1 roads: ground 2.0, kerbs 2.7, paving 3.0, pieces 3.7). Terrain material (lead, Studio runs 4 and 5, 2026-12-02; mound feet 2026-12-21, **proposed**): Grass on the open lawn and the mounds; Ground under every paved or built cell (`HubTerrain.Cover`: paths, plazas, polys, terraces, the koi pond, the court, the spawn terrace, grown by the kerb and a margin), a mound's foot included, so no grass blade rises through paving (`ServerTest` `hub_paved_terrain_no_grass`, `tools/lune/biome_harness` GRASS HUB).

**Altar gate ring** (`assets/hub_pieces/altar_gates/`, final 2026-12-02; court-local, 1 unit = 1 stud, origin the court centre at plaza level; bearing 0 toward the spawn):
- Main gate (roofed, two wing bays) at bearing 0, centre (0, -64), hub world (46.9, -43.6): 75 wide on its platform, 14 deep, ridge top 54.6; main bay clear 39 wide x 31 tall (from the spawn the whole altar, about 66 wide, fits inside it; only the rope line crosses World 1's lotus tips and World 2's top crystal); wing bays 8.7 x 14.9, walkable, 56.4 walkable in all.
- Side torii at bearings 90, 180, 270 (r 63): 24 wide on the plinth, posts 18 tall, top 21.6, clear 13.9 x 13.6; hub world (136.7, -40.9), (140.0, -129.9), (50.9, -133.3).
- Wall: centreline r 63, 1.3 thick (coping 1.8), stone 2.8 high, red rail top 4.6, lantern piers 5.9 (its highest part); open walk-through gaps 9 wide at bearings 55, 130, 230, 305 with lantern piers both sides (the 130 and 230 gaps replaced 2026-12-02, see "Runner lane openings" below; 55 and 305 stay); from the main gate the wall runs straight from its wing ends to the ring at bearings ±45.
- 4 sakura trees on the ring (kept apart so a layout can drop them; the 090 and 270 trees moved 2026-12-02, below). Furthest point r 83.0 (the main gate's front corners); behind, nothing past r 67.5. Re-check the 2-stud road clearance once placed.
- About 11,900 triangles per world as drawn (target under 12,000; replaced 2026-12-02 below). World 2 takes the court's Rift Shrine colours. No particles of its own.
- **Runner lane openings** (owner 2026-12-02, verbatim: "keep the lane openings, finish end to end" (option A of `docs/OWNER_QUESTIONS.md` "2026-12-02 altar gate wall vs runner lane"); the openings are fixed, their bearings and the tree spots **proposed**; lead's fix 2026-12-02 for item 10's runner lane; `assets/hub_pieces/altar_gates/notes.md` "Runner lane openings"): the lane crosses the ring behind the court, so the wall, coping, neon line and red rail are open wherever the lane's centre comes within 3.5 studs of the wall's centreline: court bearings 124.7-149.5 and 199.8-250.0 (these replace the drawn 9-wide gaps at 130 and 230; the gaps at 55 and 305 stay); each opening ends with a lantern pier. The 090 and 270 ring trees stood over the lane and moved to court-local (67.9, -15.0) and (-65.3, -15.1). Triangles as exported: Main 4,286, Side 971 (3 copies), Wall 1,790, Sakura 1,456; 10,445 per world placed (budget 12,000).

**Studio budget (lead's proposal 2026-12-02, **proposed**).** The draft scene (draft counts, every copy counted) is 465,976 triangles in World 1 and 449,172 in World 2 (the review page showed about 475,000 and 458,000 before the last re-run). Breakdown per world: trees 60,544, bushes 53,900, ring dressing 51,736, ground 35,082, paving 15,532, kerbs 14,424, pieces 43,117, court 23,038 (World 2 20,402), gate ring 11,938, beds 9,200, lanterns 8,664, rocks 7,168, water 4,952, petals 2,853, walls 2,380, benches 1,152; draft 2's kept terrain 72,692 and context roads 36,432 (World 2 20,736). For Studio: the ground, mounds and grass become Terrain; paths, kerbs and terrace walls become textured Parts or MeshParts (not counted as mesh triangles); the tree, bush and outside-tree counts come down. Budget per world for the remodel's additions: the gate ring 12,000; the new dressing (trees, bushes, rocks, beds, lanterns, benches, ridge torii, outside trees, placed copies counted) at most 90,000 (raised 2026-12-02 by the lead from 40,000, still **proposed**: at 40,000 the plateau kept 24 of the draft's 116 trees and no outer-hillside trees, against the owner's "too barren"); the budgets above for gates, court, boards, stalls, ground, kit and cliffs unchanged. Parts built for the paving, terraces and koi pond (SpawnArea `HubPaths`, `HubTerraces`, `KoiPond`): at most 800 per world (lead's proposal 2026-12-02, **proposed**). Every paving part carries its paving texture. The lights limit above stays.

**Join view.** The World Portal is out of the join view at Head 7 (design doc 4.43 item 12; replaced 2026-12-02 by "Remodel draft 4": whole in the join view, item 13); the join frame keeps Race Start (100% in frame, about 93% seen past the carpet lanterns) and the RACE START sign. `SpawnArea.JOIN_CAMERA` is not changed by this draft (CAMERA_SPEC "Join").

**This replaces** (owner 2026-12-02): the World Portal terrace row and the Leaderboards row of the table above, "World Portal spot, option A"'s spot and "whole in the join view", "Build answers"' "whole in the join view", 4.4's "Join view" for the portal and its carpet clearance limit. Everything else stays.

**Remodel draft 4 (owner 2026-12-02, "B1, L1, keep in view, approved"; design doc 4.43 "Sakura Dojo Hub" item 13).** Review page https://claude.ai/artifact/EuagHVGUtRrTNkw77TRbvA ("Sakura Hub Draft 4"); numbers from `assets/hub_draft4/report.md` (main candidate B1 / L1), exports `assets/hub_draft4/remodel_w{1,2}.json` (`Draft` 4, `Pieces`) and `dressing_w{1,2}.json`, script `tools/blender/plaza/remodel_sakura_hub_d4.py`. Every value here is **proposed**; the arrangement is fixed by the design doc. Both worlds use the same numbers. Angles and distances from the spawn as above (+ right); (right, ahead) in studs; yaw is degrees off facing the spawn, + right.

| Piece | World (x, z) | (right, ahead) | Angle / distance | Yaw | Note |
|---|---|---|---|---|---|
| World Portal terrace and portal | (-13.88, 111.14) | (-72.0, 85.8) | -40.0 / 112.0 | 0 | the Boss Gate terrace's draft-3 spot; terrace 38 x 30, top +6, unchanged; faces the spawn and its road (front (0.124, -0.992)) |
| Boss Gate terrace and gate (B1) | (136.3, 7.17) | (-98.0, -95.0) | -134.1 / 136.5 | 0 | back-left behind the Shop, in line with the left row; stairs and gate face the spawn; terrace about 40 x 30 as before |
| Leaderboards (L1) | (7.64, -129.91) (replaced 2026-12-09 by design doc 4.52, owner "A: move ~9 studs (Recommended)": four boards on one 68 x 8 plinth at (0.30, -124.33), about +133.0 / 124.3, (right, ahead) (90.9, -84.8)) | (90.0, -94.0) | +136.2 / 130.1 | 0 | behind the spawn, right of the court seen from the spawn, beside Items; 47 x 8 footprint (68 x 8 since 2026-12-09), 20.8 tall; across the `items - court gate 270` path |

Not picked (owner): B2 (133.63, 12.38), yaw 90, the nearest fit to "left of the Shop", which itself does not fit (about 28 studs between the Shop's outer face and the runner lane; the terrace with its stairs needs about 38 x 40 plus margins; the nearest fit is 64 studs from it); L2 (20.96, -136.14), yaw -10. Unchanged: every other piece at its draft-3 spot. Old spots: draft 3's World Portal (43.5, 120.4) and Leaderboards (27.4, 71.9) become lawn; the koi pond stays at +30 / 64 (its rim rocks thinned from 7 to 4).

**Clearances** (plan studs; draft values, both worlds): rim = inside the smaller of HubLayout's baked rim and the draft's plateau rim; lane = to the runner lane strip's edge (`HubLayout.LanePath`, 1.2 wide); road = to the outer wall face of every track road of both worlds; court = to the gate ring's wall (r 63, 1.3 thick) or the main gate's platform and lanterns.

| Piece | Rim | Lane | Road | Court | Nearest stall |
|---|---|---|---|---|---|
| Boss Gate B1 | 11.2 | 4.9 | 35.7 | 21.8 | Shop 7.0 |
| Leaderboards L1 | 12.3 | 5.7 | 42.7 | 9.6 | Items 5.9 |
| Leaderboards, four boards at (0.30, -124.33), 68 x 8 (2026-12-09) | 10.8 | 3.6 | 49.6 | 4.2 | Items 4.3 |
| World Portal | 30.7 | 23.1 | 66.6 | 120.0 | Index 43.9 |

Minimum rules used for the moved pieces (**proposed**): 2 from every road (design doc item 9), 3 off the runner lane, 4 off the court's wall and main gate, 4 off every stall, outside the spawn plaza; no terrace, board or new plaza on the runner lane, so `HubLayout.Lane`'s portal detour stays off. Every paved feature is reached from the spawn plaza on paving, with the closed path cut where the boards stand.

Renders: the owner-approved World 1 top and boards views are `assets/hub_draft4/w1_top_approved.jpg` and `w1_boards_approved.jpg`; `w1_top.jpg` and `w1_boards.jpg` are re-rendered after the lead's build fixes below; the other renders are from the approved run.

**Fourth board (owner 2026-12-09, design doc 4.52; verbatim "A: move ~9 studs (Recommended)").** HIGHEST ASCENSION joins the row on one wider plinth (centres -24 / -8 / 8 / 24, plinth 68 x 8; `docs/ASCENSION_SPEC.md` section 8, renders `assets/hub_pieces/boards_asc/`). A 68 x 8 row does not fit L1 (runner lane 1.8, court ring 0.0 against 3 and 4), so the row moves to world (0.30, -124.33), yaw 0, facing the spawn (clearances in the table above). `remodel_sakura_hub_d4.py` takes the spot and the 68-wide row (candidate L1, now the moved spot) and re-exports `assets/hub_draft4/remodel_w{1,2}.json`, `dressing_w{1,2}.json` and `lane_stairs.json`; the boards' plaza and the closed path follow the row, the closed path's last leg through the post nearest the row's centre on the Items side (2 off it). Values **proposed**.

**Paths and plazas** (draft 3's paving, roads, kerbs and widths otherwise unchanged; the export's `Paths` and `Plazas` are the list):
- World Portal: `portal (the Boss Gate's road)`, 10 wide, draft 3's Boss Gate road up its axis; `portal stair foot` plaza r 12; `best roll - portal` garden path, 6 wide. Removed: `boss + portal trunk`, `portal road`, `boards - portal`.
- Boss Gate: `boss road`, 10 wide, from the spawn plaza (draft 3's behind-left garden walk, widened); `boss stair foot` plaza r 12; `shop - boss`, 6 wide; `boss - court gate 090`, 6 wide (replaces `shop - court gate 090`); `gate 090`, 8 wide.
- Leaderboards: `items - court gate 270 (closed by the Leaderboards)`, 6 wide, from Items square on into the middle board's post (6 off the row's centre on the Items side; since 2026-12-09, four boards: the post nearest the centre on the Items side, 2 off it), ending 1 behind the row's line; no paving past the boards toward gate 270 (lawn there) (lead's build fix 2026-12-02, the drafted path only clipped the row's end; confirmed by the owner 2026-12-02, asked directly, answer "As built"; the path's points **proposed**); `items - boards`, 6 wide, ends at the `boards` plaza (r 9) at their front; `gate 270`, 8 wide, reached from the court walk inside the ring; the `gate 090` and `gate 270` stubs run through their gates to r 60, and `court walk link (gate 090 side)` / `court walk link (gate 270 side)`, 4 wide at r 60 inside the wall and clear of the court stairs, join the side arcs to the approach where the built walk leaves out the stair corners (lead's build fix 2026-12-02, **proposed**). Removed: the boards' draft-3 spur, plaza and `boards - index`.
- The draft's paving parts estimate is in the export (`PartsTrisEstimate`); the 800-part limit of "Studio budget" above stays.

**Sightlines** (owner: stalls "hard visible"; design doc item 13). Clear zone (**proposed**): for each stall or piece (Index, Market, Shop, pedestals, Quests, Team, Items, Leaderboards, Boss Gate, World Portal), the hull of the spawn, the join camera's eye (CAMERA_SPEC "Join", Head 7.0) and the piece's footprint, grown by 4 studs. No tree, bush, rock, moss, flower bed, bench or lantern stands in any clear zone, and the mounds are flattened there. Draft check: rays to 9 points on each front (3 across x 3 heights, 3 to 11 over its floor) from the join camera and from the player's eye on the spawn terrace; no ray is blocked by dressing. Only piece-against-piece cover remains, as drafted: Quests 8/9 (the pedestal row's wall), the Leaderboards 1/9 from the join camera and 3/9 from the spawn eye (the Items stall and one gate-ring tree in front; their upper half and crowns show; accepted with L1; not re-measured at the four-board spot of 2026-12-09, which stands about 2 degrees off the Items stall's bearing (L1 about 1.2) and 6 nearer the spawn; renders `assets/hub_pieces/boards_asc/w1_L4_boards.jpg`), the Boss Gate 8/9 from the join camera (a gate-ring tree), the World Portal 7/9 from the spawn eye (the left sakura island's own tree). The side stalls stand 70 to 140 degrees off the join camera's axis, outside its frame (about 51 degrees each side); they are fully seen when the player turns.

**Join view.** The World Portal is whole in the join view at Head 7.0 (owner "keep in view"): 100% of its mesh in frame, 99% seen, 84.4 px inside the frame's edge in the draft render; Race Start 100% in frame, 93% seen. `SpawnArea.JOIN_CAMERA` is not changed (CAMERA_SPEC "Join").

**Dressing** (owner: "too muhc trees, can minimize them and make them smaller"; "only have bigger sakura trees on the very outside of the spawnlocation").

| Count, draft scene, per world | Draft 3 | Draft 4 |
|---|---|---|
| Trees inside the plateau (with the 2 sakura island trees) | 70 | 9 |
| Trees on the rim and hillside | 46 | 33 |
| Planted terraces | 12 | 4 |
| Bushes and shrubs inside | 205 | 38 |
| Rocks and moss inside | 111 | 11 |
| Lanterns inside (the 8 carpet lanterns) | 33 | 8 |
| Benches inside | 24 | 0 |
| Flower beds inside | 20 | 4 |
| All interior dressing | 463 | 70 (85% less) |

- Tree scale: inside the plateau about 0.45 to 0.87 in the draft scene (about 60% of draft 3's 0.75 to 1.45), at most 0.9 in the game export; outside on the rim and hillside 1.15 to 1.85 where the canopy keeps 1.6 off the runner lane and 3 off the roads, else 1.0 or skipped (game export 1.02 to 1.54). A tree over scale 0.9 stands only on the rim or the hillside (dressing group `Ring`).
- Game export (`dressing_w<n>.json`, what the build places after the 2-stud, lane, stair and budget checks): interior copies 234 -> 81, of them trees 37 -> 5 (4 terrace trees, 1 garden tree); outside (ring trees, ridge torii, railing, waterfalls) 253 -> 295, ring trees 31 -> 21; dressing triangles 101,868 -> 53,776 (inside the 90,000 budget of "Studio budget" above, which stays); 32 copies dropped by the checks.
- Terraces: 4 (`Terrace1`-`Terrace4`, `Top` 4.8 to 8.3 in World 1's export, the json's units), each with one flight of steps.
- Trees that are part of approved piece models (the sakura islands', the altar court's and the gate ring's) are not dressing and stay as approved.
- Triangles, whole draft scene: World 1 465,556 -> 324,851, World 2 448,752 -> 308,047; interior dressing 143,481 -> 19,968 (86% less). Paving, kerbs, pieces, court, gates, ground and water as draft 3 (paving 15,532 -> 14,764 and kerbs 14,424 -> 13,476 with the removed paths).
- Road clearance by category (draft, minimum over both worlds' roads, rule 2): pieces 3.7, court 38.2, gates 31.0, ground 2.0, paving 3.0, kerbs 2.5, walls 30.7, water 18.3, trees 32.1, bushes 4.6, rocks 10.1, lanterns 22.7, beds 17.8, petals 3.9, ring 4.4.
- Lead's build fixes, 2026-12-02 (**proposed**): the ring trees take their own random seed and a skip rate of 0.3; the World Portal has a clear zone like the stalls; and dressing is cleared from the clear zones by each copy's kit part boxes with a 1-stud margin (not by its foot), which dropped 5 copies.

**Mountain ring.** Drawn as in draft 3 (fewer, bigger trees on it). Design doc item 9's saddle "behind the Boss Gate" now lies behind the World Portal; it stays behind the World Portal, and no saddle or ring gap is added at B1 (owner 2026-12-02, verbatim: "a, keep the dip", `docs/OWNER_QUESTIONS.md` "2026-12-02 Sakura Dojo Hub remodel draft 4").

**This replaces** (owner 2026-12-02): in "Remodel draft 3", the World Portal and Leaderboards rows, the portal trunk, portal road and Leaderboards main path, the garden paths named above, the lanterns and benches along the paths, the dressing counts, sizes and 12 terraces of "Ground and dressing", and "Join view"'s "out of the join view"; in the table above, the Boss Gate terrace, World Portal terrace and Leaderboards spots. Everything else stays.

**Runner lane.** The neon lane of 4.4 runs on the plateau inside the railing, inset about 6 (10 on the bank), round the whole outer rim (L4);
it detours round the front and stairs of the World Portal terrace, which leaves only about 3 studs behind it to the rim (lead's
choice 2026-11-30, **proposed**; for the old spot: at the draft 3 spot the terrace stands about 7.9 studs inside the lane, 2026-12-02, so no detour is drawn, **proposed**);
crossing the carpet's head and passing above the altar stairs; 3 runners as today; World 2 cyan.

**Budgets (proposed).** Gates 26,000 triangles of new geometry only; the approved gate meshes (about 20,700) were budgeted
when they were approved (G1); altar additions about 13,500 per world (A1); boards and pedestals 6,700 (raised 2026-12-09 by the lead from 6,000, still **proposed**: the owner's fourth board, HIGHEST ASCENSION, adds about 660 and the set exports at 6,093 after two-siding); stalls
14,000; ground 8,000; dressing kit 9,000 (placed as copies); cliffs and waterfalls 18,000. Lantern and crystal glow is
emissive, not lights: the hub adds no more than 8 lights and stays inside the 24-within-256 budget (RENDERING_SPEC). The remodel's additions have their own budget ("Remodel draft 3", 2026-12-02).

**World 2.** Same layout, pieces and ring with the Rift Shrine palette (dusk, cyan accents), its own expanded TwinRoof
court, the floating islands (three moved further out, L5) and the rift outside the ring (`PlazaLook`).

**This replaces** (owner 2026-11-30): section 4 "Plaza size" (square floor, growth parts, tree pit, "nothing approved moves"), "Start gate" (the torii), "Unchanged" (torii and its 4 lanterns, Great
Sakura, `Floor`) and "Look"'s one cherry tree; 4.1 torii neon, wall screens and drone spots; 4.2 the boss gate's spot,
"World 1 keeps it off", "below the rebirth level that hides the Bosses button it stays closed" and the proposed "closed,
its prompt does nothing" for players at rebirth 2+; 4.2 the Index and
Team altar spots; 4.2 the World gate position; section 4 "Spawn showpiece"'s Saitamo pedestal spot and ring of 84 spots
(Team altar, Best Roll, Sidekick altar); 4.3 the deck and the pedestal slots, the World Portal row, the Boss Gate at S4
and "Kept word for word"'s torii, Great Sakura, `Floor` and ring of 84; 4.4 the positions table and the outline corners round
`SAKURA_PIT`; section 7 "Start gate", "Path", "Best Roll", "Spawn"'s L5 deck, "Exclusive pedestal"'s slot, "Wayfinding"'s torii
banner and "Trees". Everything else
stays.

**Tests.** Written red first: `hub_leaderboards`, `hub_pedestals` (3, no prompt, no figure), `hub_altar_court`,
`hub_boss_gate_eligibility` (rebirth 1 gets the locked message, rebirth 2 opens the Bosses popup),
`hub_altar_eligibility` (rebirth 1 gets the denied message and no summon page; rebirth 2 opens the page; both worlds show
the open look; rebirth read from the server's value), `hub_items_prompt`,
`hub_rim_natural` (terrain samples along every road that sees the hub), `hub_road_clearance`; `plaza_build`,
`plaza_pieces`, `spawn_area`, `world_layout`, the environment zone checks and `ui_plaza_on_foot` updated to the new
positions.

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
- **Start gate**: torii about 2x taller and turned to face the spawn along the path (replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub": the pagoda gate). Footprint stays clear of the road.
- **Path** (owner 2026-11-04; replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub": the red carpet with lanterns): 12 wide and plain, with 2 stone lanterns on each side at its gate end. No small torii, lantern strings or banners.
- **Service positions**: section 4 Two wings (owner 2026-11-10; replaces the x = -72 service row).
- **Market** (owner 2026-11-04): one in-house stall built from the plaza kit in `build_plaza.py`, with auras and trails on display; it opens the same Market panel. No fork art (`SpawnMarketplace`, `MarketplaceBuilder` retired), no vendor stalls, no courtyard.
- **Rebirth** (owner 2026-11-04): the shrine is removed; Rebirth opens from its HUD tile.
- **Best Roll**: pedestal of radius 9 on the showpiece ring at (83.9, 3.1) (spot replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub": beside the Race Start gate opposite the Sensei) (section 4, design doc 4.43; was the summon wing, before that (-8.5, -75)).
- **Spawn**: the 3-step terrace (section 4 Spawn showpiece): the `Showpiece` mesh over `SpawnArea`'s Terrace steps, with the spawn disc, its neon rim and the petal moat on top. The stone mosaic is retired (design doc 4.43). The terrace gains the L5 deck toward Race Start (owner 2026-11-29, 4.3; the deck replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 4: removed, the red carpet starts at the terrace).
- **Sky loop legs**: the leg in front of the MARKET sign moves to about 200 degrees (owner 2026-11-04). (Removed 2026-11-30 with the sky loop, 4.4.)
- **Exclusive pedestal** (owner 2026-11-10; replaces the 2 Legends, design doc 4.24 and 4.35; its place is L5 slot 1 since owner 2026-11-29, 4.3; replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 3: pedestal 1 of three, facing the spawn, still hidden): one pedestal about 9 studs tall on the terrace's middle step at (11.6, 12.5), facing the spawn (design doc 4.43; was the summon wing's gate end), glow ring in the Mythic colour. Client-only (`Client/PlazaSkyLoop`, `PlazaAssets.Exclusive`): Saitamo's model, a `Shared/PlazaHeader` header SAITAMO over a MYTHIC label, and a prompt that opens the 999 Robux pass and names 350 studs/s; the prompt is off once owned. No Legends remain. **Hidden for now** (owner 2026-11-29): `PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE = false` keeps the stand and statue out of the spawn; the pass and code stay.
- **Sky loop**: a raised ribbon above the plaza at radius about 62, height about 30, carrying the client-only runners. (Removed 2026-11-30, owner: replaced by the outline track, 4.4.)
- **Wayfinding**: RACE START banner on the torii under its tie beam (on the pagoda gate from 2026-11-30, 4.5); large flat MARKET sign on the Market, facing +x (owner 2026-11-04; no arch). Client/PlazaWayfinding draws the floating labels (Race Start from `PlazaAssets.Landmarks`)
  as client-only attachments, so streaming never hides them.
- **Service headers** (owner 2026-11-04; the POTIONS header removed 2026-11-30 with its stall, 4.4; ITEMS and QUESTS headers added 2026-11-30, 4.5): `Shared/PlazaHeader` builds every floating header, plain GUI Instances with no image asset. Emblems and colours (proposed): RACE START green star, MARKET purple gem, SHOP blue gem, POTIONS magenta gem, INDEX gold star, SENSEI orange star. Client/PlazaWayfinding draws Race Start, Market, Shop, Potions and Index; Market, Shop, Potions and Index share one size, show out to about 150 studs and hide within about 10. SpawnArea builds Sensei on the server.
- **Reveal** (Client/ArrivalFlow): first join, after the loading screen, a skippable camera sweep of about 5 s that ends, skipped or not, behind the player looking at the gate; Reduced Motion: a still of the plaza, then a cut.
- **Starter pick**: popup with a lighter dim, opens after the reveal, with a watchdog so it always opens. A pick plays a petal burst and the character's hero pose beside the spawn for about 4 s; the first auto-roll waits about 5 s so its result card does not cover it.
- **Trail**: 12 flat neon discs along the path pulsing in a wave toward the gate, with petals drifting the same way, until the first run. Reduced Motion: steady discs, no petals.
- **Daily hold**: the Daily panel's auto-open waits until a new player's first run ends; its HUD button still works. "New" survives a rejoin: no money earned, no track beaten, no Daily claimed.
- **Gate burst**: petals and gold at the pad when a new player's first run starts within 40 studs of the gate.
- **Fresh-save checks**: in Studio only, ReplicatedStorage attribute `TestSaveKey` = "<name>" (set in Edit before Play) plays on a separate save `Test_<name>_<userId>`; a new name is a new save. Read once at server start; leaderboards skip these sessions. Clear it afterwards: the `data` scenario expects real keys. Do not send gifts in a test session: `GiftRoutes_v1` still uses the real buyer id.
- **Harness saves** (design doc 4.24, 2026-11-24): `ServerTest/HarnessSave.Isolate()` runs before any harness changes a player (server tests, `UiTestSetup` fixtures, `UiTestSetupRequest`, and on `UiTestRun` / `UiTestClick` / `UiTestScenario` set from the Server datamodel). It calls `PlayerData.IsolateForTests()`: saves go to `Server/ShadowStore`, an in-memory store that reads each key from the DataStore once and never writes it; `PlayerData.SetStore(nil)` returns to that copy. Gift routes go to memory, leaderboards skip. The server then sets ReplicatedStorage `SaveIsolated` = true; the client harness waits 10 s for it and otherwise reports `save_isolated` failed and runs nothing. A trigger set only on the Client datamodel is refused. The real save keeps this session's lock until it times out (120 s), so the next Play can wait up to that long to load. Test: ServerTest `harness_save`. `UiTestScenarioDone` (2026-12-21, lead, L23): a RemoteEvent that `ServerTest/UiTestDone` makes only in Studio and only once `SaveIsolated` is true. The client UI harness fires it (name, pass) after a `UiTestScenario` result, or (id, pass, "click") after a `UiTestClick` result. The server accepts it only from the session's first player, for a name of at most 64 characters [%w_] equal to the current `UiTestScenario` (or `UiTestClick` for a click), and only sets the ReplicatedStorage attribute `UiTestScenarioDone` = "<name>:pass|fail" (a click: "click:<id>:pass|fail"), which tools/studio/run_owed waits on.
- **Load** (2026-11-10): the loading screen waits for `TerrainNearReady` (plaza and Track 1 terrain, their stand-in ground cleared), `PlazaReady` and, per on-screen character (team, Legends, starters), the `CharacterModels` attribute `Loaded_<id>` (set after each model's load, failed or not). It then preloads what is on screen in 4 streams: images only from HUD ScreenGuis visible at join; hidden panels load behind the game. After the screen closes and `CharacterModels` Ready is set, the other characters preload `LATER_CHUNK` (4) at a time with `LATER_PAUSE` (0.5 s) between calls (placeholders). The starter pick and the pick reveal wait on their own ids' `Loaded_<id>`.
- **Sensei**: beside the gate (section 4; `CheckpointConfig.NPC_POS`).
- **Trees** (owner 2026-11-04; replaced 2026-11-30 by 4.5, design doc 4.43 "Sakura Dojo Hub" item 7: many sakura, the Great Sakura retired): one Great Sakura, at (80, 118), just past the floor's edge, clear of the road, with a solid invisible trunk. No smaller trees, planters or benches.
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
