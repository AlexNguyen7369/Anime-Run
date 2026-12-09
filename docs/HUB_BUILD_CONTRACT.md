# Sakura Dojo Hub: build contract (tests first)

Rules: design doc 4.43 "Sakura Dojo Hub" items 1-11 (item 9's approved picks), `docs/WORLD_REDESIGN_SPEC.md` 4.5,
LEADERBOARD_SPEC "Returning", SIDEKICK_SPEC "Summon altar", design doc 4.37 with item 8. Positions: `assets/hub_draft/report.md`
"Positions (draft 2)" and "Plateau" (copied test side into `src/server/ServerTest/HubDraft.luau`). Every name and number below
is **proposed**; the tests hold the build to it. The server decides every number; the client only displays.

Tests (red until the build lands; the remodel draft 3 and draft 4 tests are listed in "Remodel draft 3" and "Remodel draft 4" below): `src/server/ServerTest/HubTests.luau` (`hub_layout`, `hub_leaderboards`, `hub_pedestals`,
`hub_altar_court`, `hub_altar_eligibility`, `hub_boss_gate_eligibility`, `hub_items_prompt`, `hub_quests_prompt`,
`hub_road_clearance`, `hub_rim_natural`), plus the updated `plaza_build`, `plaza_pieces`, `spawn_area`, `world_layout`,
`zone_switch` (`zone_0_covers_plateau`) and `ui_plaza_on_foot`.
Offline: `lune run tools/lune/server_scenarios <1|2> Scenarios.hub_layout ...`.

## Frame
World (x, z), the spawn at (0, 0) (= SpawnArea hub-local minus `SpawnArea.CENTRE` (118, -80)). Facing Race Start
(-0.7328, 0.6805), the player's right (-0.6805, -0.7328). Angle: degrees from straight ahead, + to the right.

## `src/shared/HubLayout.luau` (new)
| Name | Value |
|---|---|
| `FACING`, `RIGHT` | `Vector2` as above |
| `Positions[key]` | `Vector2` world: `WorldPortal` (-68.9, 20.9) (replaced 2026-12-02 by DD 4.43 "Sakura Dojo Hub" item 12: (43.5, 120.4), turned -30; `Leaderboards` (27.4, 71.9); WRS 4.5 "Remodel draft 3", **proposed**; replaced 2026-12-02 by DD 4.43 item 13: `WorldPortal` and `WorldPortalTerrace` (-13.88, 111.14) yaw 0, `BossTerrace` and `BossGate` (136.3, 7.17) yaw 0, `Leaderboards` (7.64, -129.91) yaw 0 (replaced 2026-12-09 by design doc 4.52, owner "A: move ~9 studs (Recommended)": (0.30, -124.33) yaw 0, four boards, 68 x 8); "Remodel draft 4" below), `RaceGate`, `StartPad`, `Carpet`, `IslandLeft`, `IslandRight`, `Sensei`, `BestRoll`, `BossTerrace`, `WorldPortalTerrace`, `Leaderboards`, `Pedestals`, `Index`, `Market`, `Shop`, `Quests`, `Team`, `Items`, `AltarCourt` (draft 2, within 2.5), plus `BossGate` (the gate on its terrace; `BossGateConfig.SPOT` equals it) |
| `Sizes[key]` | `Vector2` footprint (across, deep) for the pieces that have one in the draft (`WorldPortalTerrace` 38 x 30, L6) |
| `Plateau` | `{ Rim = { [angle] = studs } every 15 deg from -180 to 165 (report "Ridge heights reached" Rim column), MinX = -92 }` |
| `RimAt(angleDeg)` | the rim's distance from the spawn at any angle (within 4 of the 15-degree samples) |
| `Bands` | `{ RoadBand = {...}, RimCap = {...}, Bank = { From = 15, To = 75, MaxOver = 6 } }` (report "Plateau" lists) |
| `ROAD_CLEARANCE` | 2 |
| `SLOPE` | `{ MaxDeg = 35, Rise = 20, OutcropMax = 12 }` |
| `Court` | `{ Floor = 98, Rim = 104, Sunken = 4, Stairs = 50 }` |
| `Lane` | `{ Inset = 6, BankInset = 10 }` |
| `LanePath()` | the lane's closed centre line, world `Vector2` points (answer 8) |
| `Pedestals` | `{ Count = 3, Across = 7, Gap = 4, Auras = { "Purple", "Orange", "Blue" } }` |
| `Eligibility` | `{ Altar = 2, BossGate = 2 }` (`SidekickConfig.UnlockRebirth` stays 2; `HudFromRebirth` stays 1) |
| `Denied` | `{ Altar = <text>, BossGate = <text containing "Rebirth 2"> }` (wording proposed: "Rebirth 2 needed") |
| `Prompts[name]` | `{ Model, Action, Object, Open, Tab?, Header?, Rebirth? }` for `OpenSidekicks` (Open "Sidekicks", Rebirth "Altar"), `OpenBosses` (Open "Bosses", Rebirth "BossGate"), `OpenItems` (Model "ItemsStall", Action "Items", Object "ITEMS", reach 10, Open "Market", Tab "Potions", Header), `OpenQuests` (Model "QuestsBoard", Action "Quests", Object "QUESTS", reach 10, Open "Quests", Header), `OpenTeam` (Model "TeamAltar", Action "Team", Open "Team") |

## `src/server/HubPrompts.luau` (new)
- `Decide(player, promptName) -> { Open = <panel>, Tab = <tab>? } | { Denied = <text> } | nil`: reads only the server's
  `RebirthLevel` attribute and `HubLayout`; extra arguments are ignored.
- `Triggered(prompt, player)`: the server's `ProximityPromptService.PromptTriggered` handler: `Decide`, then `Send`.
- `Send(player, result)`: a seam; fires `Remotes.HubPrompt` (RemoteEvent) to that player only. The client opens what it is told
  (PanelSwitch, the Bosses popup, the Market on its Potions tab) or shows the denied text; it never decides eligibility itself.
- `Start()`.

## `Shared/SpawnArea` children (hub-local build)
`StartGate` (pagoda gate before the pad), `StartPad` (unchanged), `PadLink` (the pad's link to Track 1, exempt from the road
gap), `Carpet`, `BlossomIslandL`, `BlossomIslandR`, `CheckpointNpc`, `BestRoll`, `BossTerrace` (raised, `Stair` parts), `BossGate`
(on the terrace, both worlds), `PortalTerrace`, `WorldGate` (on it), `Leaderboards/Board_<Id>` (Model; `Panel` part; SurfaceGui
`Board` adorned to it; `Row1`..`Row10` each with TextLabels `Rank`, `Name`, `Value`), `GamepassPedestals/Pedestal1..3` (Model,
PrimaryPart, attribute `Aura`), `IndexBoard`, `Marketplace`, `ShopStall`, `QuestsBoard` (prompt `OpenQuests`), `TeamAltar` (the
Team stall, prompt `OpenTeam`), `ItemsStall` (prompt `OpenItems`), `AltarCourt` (`CourtFloor` parts top y -3, `Stair` parts),
`SidekickAltar` (at the court's centre, no `LockSpot`), `OutlineTrack` (the lane), `Floor*` (plateau collision stand-ins). Every
hub piece Model has a PrimaryPart whose LookVector is its front. Retired: `Deck`, `Bastion`, `SpawnArea.SAKURA_PIT`,
`SpawnArea.FloorRects`, `PlazaAssets` rows `GreatSakura`, `HeroTorii`, `*Bud*`, and any `Altar*Locked` placement.

## Remodel draft 3 (owner 2026-12-02; design doc 4.43 "Sakura Dojo Hub" item 12; WRS 4.5 "Remodel draft 3")
All values **proposed**; the server builds everything, the client only displays.
- `Shared/HubRemodel` (generated by `tools/blender/hub/write_hub_remodel.py` from `assets/hub_draft3/remodel_w{1,2}.json`;
  `--check` fails if the table differs): `{ Version = 1, [1] = <world>, [2] = <world> }`, world (x, z) with the spawn at (0, 0),
  y world height. `<world>`: `Portal` ("A"), `FloorTop` (1), `Paths` `{ { Name, Kind = "main" | "garden", Width, Lit, Points } }`,
  `Plazas` `{ { Name, Kind = "plaza", Centre, Radius, Band } }`, `Polys` `{ { Name, Kind, Points } }` (carpet avenue, race plaza,
  court approach), `Rings` `{ { Name, Kind = "court", Centre, R0, R1 } }` (the court walk), `Kerb` `{ Height, Width }`,
  `Terraces` `{ { Name, Points, Top, Steps = { { From, To, Width, Count } } } }`, `MoundProfile` ("cosine-max") and `Mounds`
  `{ { Centre, Radius, Height } }`, `Pond` `{ Centre, Radius, Depth, WaterY, Axes, Along, Bridge = { From, To, Width } }`,
  `Ground` `{ Grass = 5 Color3, Hill = 6 Color3 }`, `Paving` / `PavingPart` / `Images` (keys `main`, `garden`, `plaza`, `band`,
  `court`: the `Shared/HubPieceAssets` floor row, its textured part and the image id), `PavingTint` `{ garden = Color3 }`.
- `Server/HubPaths` builds from it. `SpawnArea` children:
  - `HubPaths` (Folder): paving Parts `Path*`, `Plaza*`, `Poly*`, `Ring*`, each with attributes `Feature` (the data's Name) and
    `Kind`; kerbs `Kerb*`. Flush on the floor (top at most 0.05 over it); no paving or kerb on the runner lane.
  - `HubTerraces` (Folder): one Model per data terrace, named as its Name (planted fill, retaining walls), its steps parts named
    `Stair`.
  - `AltarGates` (Model, PrimaryPart at the court centre, LookVector toward the spawn): `Main`, `Side090`, `Side180`, `Side270`
    (Models, PrimaryPart LookVector = front) and `Wall` (Model), the stand-ins the meshes `AltarGate_Main`, `AltarGate_Side`
    (3 copies), `AltarGates_Wall` and `AltarGates_Sakura` stand on.
  - `KoiPond` (Model): `PondBed` (collides), `PondWater` (at `WaterY`), `PondRim` stones, `BridgeDeck` (the walkable deck).
  - The `HubFloor` brick mesh is not placed (WRS 4.5 "Altar motion and floor", replaced 2026-12-02).
- `Shared/HubPieceAssets` rows may carry `Tris` (the mesh's triangles, for the budget checks) and `Court`
  (`{ { At = Vector3, Yaw } }`, placements in the altar court's frame, for the gate ring pieces).
- Tests (`src/server/ServerTest/HubTests.luau`, data `HubDraft.luau`): `hub_paths` (remodel module and version, every feature
  built, portal road built and the World Portal by its road (replaced 2026-12-02 by "Remodel draft 4": the World Portal stands at the end of `portal (the Boss Gate's road)`; `portal road` is not built), spawn plaza, paths connected, paved fronts, kerbs, clear of
  roads, off the lane and stairs, carpet kept); `hub_terraces` (one Model per terrace, top as data, stairs reach the top, wall
  faces); `hub_altar_gates` (built, main gate at its spot facing the spawn, opening, altar in view from the spawn, round the
  court, wall low); `hub_dressing`'s remodel checks (`dressing_off_paving`, `dressing_no_plants_by_court`, `dressing_paths_built`,
  `dressing_lane_path`, and the dressing triangle budget `D.Budget.Dressing`).
  Also (peer review, 2026-12-02): `hub_paths` `paths_paving_textured` (every paving part carries one of `HubRemodel[w].Images`) and
  `paths_hub_parts_within_budget` (BaseParts under `HubPaths`, `HubTerraces` and `KoiPond` at most `D.Budget.HubParts` 800,
  **proposed**); `hub_terraces` `terraces_w<n>_most_with_steps` (at least `D.Terraces.WithSteps` 11 terraces with Steps; replaced 2026-12-02 by "Remodel draft 4": 4 terraces, all 4 with Steps).

## Remodel draft 4 (owner 2026-12-02; design doc 4.43 "Sakura Dojo Hub" item 13; WRS 4.5 "Remodel draft 4")
All values **proposed** (from `assets/hub_draft4/report.md` and its exports); the arrangement is fixed. The server builds everything;
the client only displays. Data: `Shared/HubRemodel` is regenerated from `assets/hub_draft4/remodel_w{1,2}.json` (`Draft` 4; its
`Pieces` table gives the moved pieces' `Pos`, `Yaw` and `Front`, which `HubLayout.Positions` / `Yaw` take), and `Shared/HubDressing`
from `assets/hub_draft4/dressing_w{1,2}.json`; `HubDraft.luau` (test side) holds the numbers below. Tests are written red first:
- Positions (`hub_layout`, `spawn_area`, `plaza_build`): `WorldPortalTerrace` / `WorldPortal` at (-13.88, 111.14), `BossTerrace` /
  `BossGate` at (136.3, 7.17) (`BossGateConfig.SPOT` equals it), `Leaderboards` at (7.64, -129.91) (replaced 2026-12-09 by design doc 4.52, owner "A: move ~9 studs (Recommended)": four boards on one 68 x 8 plinth at (0.30, -124.33)), each within 1 stud, each yaw 0
  (its PrimaryPart LookVector within 5 degrees of the direction to the spawn); every other piece at its draft-3 spot.
- Clearances (`hub_layout`, `hub_road_clearance`): the moved pieces' footprints (terraces with their stairs, the boards' 47 x 8; since 2026-12-09 the real four-board plinth, 68 x 8)
  at least 2 from every road of both worlds, 3 off the runner lane (`LanePath()`, 1.2 wide), 4 off the court's gate ring wall and
  main gate, 4 off every stall, inside `RimAt`, and not on the spawn plaza.
- Paths (`hub_paths`): `boss road`, `boss stair foot`, `shop - boss`, `boss - court gate 090`, `portal (the Boss Gate's road)`,
  `portal stair foot`, `best roll - portal`, `items - boards` and the `boards` plaza are built; `boss + portal trunk`, `portal road`,
  `boards - portal`, `boards - index`, the boards' draft-3 plaza and `shop - court gate 090` are not; the World Portal stands at
  the end of its road and the Boss Gate at the end of its own; every paved feature is reached from the spawn plaza on paving.
- Path closed by the boards (`hub_paths` `paths_items_gate270_closed`): the Leaderboards' footprint crosses the
  `items - court gate 270` path's centreline, so no walkable paving runs past them along it; Items, side gate 270 (from the
  court walk) and the boards' plaza are still reached on paving.
- Four boards (2026-12-09, design doc 4.52; `docs/ASCENSION_SPEC.md` section 8; values **proposed**): `hub_leaderboards`
  `boards_placed_four`, `boards_centred_on_row` (centres -24 / -8 / 8 / 24 seen from the spawn, within 0.1),
  `boards_mesh_row_waits_for_all` (`PlazaDressing.BoardRowReady`: no LeaderboardRow mesh loads until the plinth and every placed
  board's `Board_<Id>` are uploaded); `hub_layout`: the Leaderboards leave the right row's front-to-back angle order (they now
  stand behind the Items stall seen from the spawn, +133.0 against Items' +135) and `hub_order_right_boards_behind_items` asks
  that they stand on the right, further from the spawn than Items and within 5 degrees of its bearing (**proposed**).
- Stall sightlines (`hub_dressing` `dressing_sightlines_clear`): for each of Index, Market, Shop, the pedestals, Quests, Team,
  Items, the Leaderboards, the Boss Gate and the World Portal, no dressing copy (its kit part boxes) is inside the clear zone (the
  hull of the walk spawn, the join camera's eye and the piece's footprint, grown by 4); and no ray from the join camera or the
  spawn eye to the 9 points of a front (3 across x 3 heights, 3 to 11 over its floor) hits a `HubDressing` copy or a mound first.
- Interior trees (`hub_dressing` `dressing_interior_trees_few_small`): inside the plateau (inside the runner lane) at most 6
  dressing trees per world, each scale at most 0.9; the trees of approved piece models (sakura islands, court, gate ring) are not
  counted.
- Big trees only on the rim (`hub_dressing` `dressing_big_trees_rim_only`): every dressing tree over scale 0.9 stands on the rim or
  the hillside (outside the runner lane, group `Ring`); at least 20 ring trees per world (export 21).
- Interior dressing (`hub_dressing` `dressing_interior_cut`): interior copies at most 85 per world (draft 4's approved export; the
  current export has 81); counts match `HubDressing.Counts`; the dressing triangles at most `D.Budget.Dressing` (90,000; export
  53,776).
- Terraces (`hub_terraces`): 4 terraces per world, all 4 with Steps (`D.Terraces.WithSteps` 4).
- Old spots (`hub_paths`, `hub_layout`): no paving, piece or stall within 4 studs of draft 3's World Portal (43.5, 120.4) or
  Leaderboards (27.4, 71.9) spots; the `KoiPond` stays where it was.
- World Portal in the join view (`plaza_build` `join_WorldPortal_whole_in_frame`, replacing `l5_join_WorldPortal_out_of_frame` (draft 3; before it `l5_join_WorldPortal_in_frame`)): at
  `SpawnArea.JOIN_CAMERA` (Head 7.0) every corner of the portal's mesh box lies inside the 16:9, 70-degree join frame; Race Start
  stays in frame.
- Kept and unchanged: the paving texture and parts checks of draft 3, the lane, the court and gate ring checks, the 2-stud road
  rule. The Boss Gate's prompt and look tests (`hub_boss_gate_eligibility`, `boss_gate_open_any_rebirth`) read the gate from
  `BossGateConfig`, so they follow the move.

## Other modules
- `Shared/HubDressing` (the dressing kit's copies, design doc 4.43 items 7, 9): `Placements[key] = { { Pos = Vector3 world, Face =
  Vector2 or Vector3 }, ... }` for this world, and `Counts[key]` = the per-key count of the placements json it is made from.
  `hub_dressing`: every key has an uploaded hub mesh (`PlazaPieces.HubRow`); every copy (its mesh row's part boxes) >= 2 from
  every road, off the red carpet, the lane (`LanePath()`, 1.2 wide) and every `Stair` part; counts match `Counts`.
- `LeaderboardConfig.LIVE_BOARDS = { "MoneyEarned", "Rolls", "RarestCharacter" }`; Main starts `LeaderboardService` with it.
  (Since 2026-12-09, design doc 4.52: `"Ascension"` is listed and placed too, four `Board_<Id>` models centred on the row,
  `Spacing` 16; `hub_leaderboards` judges all four; `docs/ASCENSION_SPEC.md` section 8.)
  `render` fills `Rank`, `Name`, `Value` (Rolls values end in " rolls"); empty board: `NO_DATA` in Row1, other rows blank.
- `BossGateConfig.LIVE_IN = { [1] = true, [2] = true }`; `BossGuideConfig.LIVE_IN` stays World 2 only.
- `PlazaMerchants` adds `ItemsStall` = `leaf_medic`, `QuestsBoard` = `fr_hero`, `TeamAltar` = `sea_captain` (seven rows).
- `PlazaAssets.Exclusive` at pedestal 1 (the left one seen from the spawn), feet on its top (y 3.5), facing the spawn.
- `PlazaPieceLook.Altar(locked)` (if kept) never hides the open altar.
- `TerrainShape.Height(x, z)` includes the hub's outside slope and ring; zone 0 covers the plateau (see answer 7).
- `Client/PlazaWayfinding` headers `Wayfinding_Items` and `Wayfinding_Quests` (new), the others over their new spots.

## Answers and choices recorded in WRS 4.5, and what the tests pin
Owner (2026-11-30, WRS 4.5 "Build answers"):
1. World Portal: whole in the join view (Balcony prow 1 kept; `plaza_build` `l5_join_WorldPortal_in_frame`). (Spot and
   "whole in the join view" replaced 2026-12-02 by DD 4.43 "Sakura Dojo Hub" item 12: ahead-left at (43.5, 120.4), out of the
   join view; WRS 4.5 "Remodel draft 3". `l5_join_WorldPortal_in_frame` no longer matches the rule; the checks are revised with the build. Replaced again 2026-12-02 by DD 4.43 item 13: the Boss Gate's old spot (-13.88, 111.14), whole in the join view, so a join-frame check holds again; "Remodel draft 4" below.) Option A (owner
   2026-12-01, WRS 4.5 "World Portal spot, option A", CAMERA_SPEC "Join"; report.md / report_w1.json "world"): terrace
   38 x 30, top +6, at +26 / 72 (-68.9, 20.9); the portal on the terrace's centre; both turned 10 degrees left of facing the
   spawn (`HubDraft` `Turn = -10`; the portal's facing checks, the gate frame and the lane's terrace footprint use the turn);
   `SpawnArea.JOIN_CAMERA.Head` 7.0 (was 5.5). `GATE.At` (`gate_*_place`, 0.15), `l5_landmark_WorldGate` (2.5), spawn_area's
   WorldGate row (2.5, facing within 10 degrees of the turned direction) and `hub_config_at_WorldPortal` read it; no check takes
   the spot from the build's own HubLayout. Islands +-30 / 38, r 9. `hub_meshes_clear_of_roads` (2 studs) stays strict.
2. Boss Gate: at rebirth 2+ the prompt opens the Bosses popup with or without an event (the teleport only in the event
   window); below rebirth 2 denied with or without one (`hub_boss_gate_eligibility`; `plaza_build`
   `boss_gate_press_no_event_opens`; the other `boss_gate_press_*_nothing` press at rebirth 2 so each tests its own condition).

Lead's choices, WRS 4.5 (proposed):
- Court: stairs 50 (within 2; WRS 4.5 table "wide stairs (about 50)", report.md "stairs 36 -> 50"; the altar model widened to
  50), floor 98, rim 104 (A1 "about 104"; altar README sizes). The altar's model spot at the court's centre within 1
  (`altar_model_spot_centred`, `court_altar_at_centre`).
- Pedestal height 2.5 (boards README), Saitamo feet y 3.5.
5. Items / Quests prompts: ObjectText "ITEMS" / "QUESTS", reach 10, as the Shop stall's.
6. Sensei faces the red carpet (the path to Race Start): `plaza_build` faces the nearest point of the carpet's axis;
   `spawn_area`'s "faces the path" is that axis.
7. Zone 0: `zone_switch` `zone_0_covers_plateau` (points just inside the rim every 15 degrees are zone 0), not a radius: a circle
   reaching the rim (213) would swallow Track 1, so the build may need a shaped zone 0 (for example `BiomeEnvironment.ZoneAt`
   testing the plateau outline from `HubLayout.RimAt` before the radius); `zone_at_track_1` must stay green.
8. Runner lane detour: `HubLayout.LanePath()` returns the lane's closed centre line (Vector2 world points). Away from the World
   Portal terrace (over 20 studs from its footprint) it is the rim less 6 (10 on the bank) within 1.5; round the terrace it
   detours over its front and stairs, keeping 2 studs plus the strip's half width (0.6) off the footprint. Strips
   (`hub_lane_strips_on_path`) and lapping runners (`ui_plaza_on_foot`) stay within 1.5 of it: one tolerance for both, because
   both read a centre line off the same polyline.
