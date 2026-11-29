# The Golden King's arena: Blender remodel drafts (br-arena, 2026-11-29)

Goal `blender-redo`, deliverable `br-arena`. Drafts and renders only. Nothing here is uploaded, built in game or a rule yet:
the owner picks a rendition from the renders first. No rule, test, `src/` file or existing script was changed.

- Scripts: `tools/blender/arena/build_king_arena_v2.py` (shared build) and one thin script per rendition,
  `build_king_arena_v2a.py`, `build_king_arena_v2b.py`, `build_king_arena_v2c.py`.
- Run: `blender -b --factory-startup -P tools/blender/arena/build_king_arena_v2a.py -- [--fast] [--extra] [--save] [shot name part ...]`
  (about 20 s for all 9 shots at 1280x720, EEVEE, 64 samples).
- Renders: `assets/arena_draft/redo/KingArenaV2<A|B|C>_<shot>.jpg (rendered as PNG, stored as JPG q88)`. Counts: `build/arena/king_arena_v2<a|b|c>_report.json`
  (not tracked; the run prints the same as `TRIS` and `PIECES` lines).
- Old draft to beat: `assets/arena_draft/KingArena_*.png` (`build_king_arena.py`, approved 2026-11-12).

## What every rendition keeps (asserted by the script on each run)

- Ring inner radius 110, 7 lanes of 8 (outer edge 166), wall foot 250, mound foot 67, mound top exactly 35, the king 44 studs
  with his feet 12 over the mound.
- Nothing stands on the lane band (the lanes are flat paving with gold lines; no mesh has a vertex over r 110 to 166 below
  z 140). Inside the ring nothing but the mound is over 12 studs (the four inner braziers end at 11.6 with their flames).
- The air over the ring is empty, so the portal dome (40 to 60 studs from his centre) and the 370 degree beam sweep are clear.
  Masts, pennants, awnings, towers and chains are all outside r 210.
- Event camera exactly as the rule: yaw 75, 40 back, FOV 80, eye 10, pitch 8. Runners are in frame on lanes 1, 4 and 7
  (shots 01 and 07).
- Concept list unchanged: sandstone stadium, tiered stands, arcade, glazed gate, winged lions, red banners, treasure mound.
- No real name in any file, object, material or text. The boss stand-in is a block figure named `KingStandIn`; the frieze
  beast and the winged sun are our own drawings.

One limit is new and mine, not a rule: from the lanes out to r 210 nothing is taller than 3 studs, because the locked camera's
eye travels there (about r 200 on lane 7). The old draft's outer ruin groups stood in that zone; they now stand at r 214 to 250.

## Shots (per rendition, same cameras)

| File suffix | View |
| --- | --- |
| `01_event_cam` | The locked event camera on lane 4: the picture players see for the whole fight |
| `02_wide` | Wide establishing view from the top tier |
| `03_gate` | The glazed gate close up, both lions |
| `04_lions_banners` | A winged lion on its plinth, banners and stands behind |
| `05_mound` | The treasure mound close up, the stand-in hovering |
| `06_plan` | Top-down plan, lane band tinted and ruled, fixed radii ringed and labelled |
| `07_event_cam_lane1`, `07_event_cam_lane7` | Extra: the same camera on the inner and outer lane |
| `08_event_cam_half_lap` | Extra: the same camera half a lap on, looking at the royal box side |

The hero spot moved from -100 to -58 degrees so the gate stands beside the king instead of behind him. The camera rule is
unchanged; only where on the lap the still was taken.

## Renditions

Triangles are counted as the game would get them: each module split into one mesh per material class (stone, paving, glazed
tile, cloth, gold, palette). "Pieces" are placed MeshParts; "meshes" are unique uploads. Flames, lamp glows and gold glints
are counted apart because in game they are particles and lights, not meshes. The largest single mesh is 12,018 triangles in
all three (limit 20,000; the script fails above it).

| | A Golden hour | B Dusk, fire light | C Grand royal, afternoon |
| --- | --- | --- | --- |
| Mesh triangles | 151,479 | 151,479 | 200,796 |
| Placed pieces | 281 | 281 | 304 |
| Unique meshes | 52 | 52 | 56 |
| Effect stand-ins (not meshes in game) | 6,836 tris in 72 pieces | same | 7,084 tris in 76 pieces |
| Fire and lamp points | 126 | 126 | 130 |
| Stands top / arcade top / gate towers | 68 / 109 / 146 | same | 84 / 151 / 190 |

Phone budget, my proposal: at most 160,000 mesh triangles and 300 placed pieces for the arena (C would need 210,000 and
310). Reasoning: the arena is the only scenery on screen during the event, the boss is under 3,000 triangles, and 80 of the
pieces are two bay meshes repeated 19 times each, which the engine draws as instances. The stadium bays are 57% of A's
triangles (86,000), so that is where to cut: the draft keeps every hidden box face, and dropping faces that touch or sit
inside another block should save about a fifth at export. That saving is an estimate, not measured. Not tested on a phone.

### A. Golden hour (faithful upgrade)

Idea: the approved stadium with the same layout and sunset, every surface detailed, and the sun raised to 17 degrees behind
the gate so the camera side of the floor is sunlit with long shadows instead of sitting in shade.

Improved over the old draft:
- Walls: worn stone courses with chipped corners and stains, a plinth course, arched treasure niches with moulded rings and
  gold key stones, bronze rings with chain swags, an inlaid glazed tile frieze (striding beast and rosette) round the whole
  podium and again under the arcade's stepped merlons.
- Stands: real seat steps, banded parapets with gold caps, doorways, blue and red aisle carpets, cushions left on seats, sun
  shields on the first parapet, striped awnings on poles over the top tier. No crowd.
- Arcade: two round arches per bay (76 in all, was 38), half columns with gold capitals, a hanging lamp in every arch,
  stepped merlons, masts with red pennants.
- Gate: taller towers (146, was about 119) with glazed panels, three frieze bands and slit windows; nested gold and blue arch
  mouldings, a rayed fan, the winged sun in relief, bronze doors standing open with gold studs, a sun grille in the arch
  head, fire-bowl columns. The stepped tower beyond now rises over the wall.
- Winged lions: rebuilt with a bare stone face, a tiered lapis beard, banded hair, a horned gold crown and three rows of
  fanned feathers (stone, lapis, gold). On tall plinths with a tile band, chained to the towers, a brazier beside each. They
  moved from in front of the gate to beside its towers (camera zone).
- New inside the concept: a crowd-less royal box opposite the gate (balcony on blind arches, red canopy on four banded
  columns, empty gold throne, banner over the rail, two stairs, two small lions); a champions' door east and west with a
  raised gold portcullis on chains and two obelisks; 16 standing braziers along the podium.
- Mound: stepped stone core with four stairs, buried in a coin-textured gold hill, a sun dais on top; 7 chests, 5 sun
  shields, crowns, goblets, swords, tridents, jars, ingot stacks, 4 gold lion idols, gems, coins spilled onto the paving.
- Floor: polar paving courses, cracked slabs, a sun burst round the mound, meander bands each side of the lanes, glazed
  spokes to every pier, lifted slabs and sand drifts outside the lanes. The lane band itself is kept plain so strike marks
  read.
- Sky and light: warm band lifted toward the sun, rays, layered clouds, dust haze with shafts through the gate and arches.

Known weak points:
- With FOV 80 the far wall is a thin band and the king is small; the fine wall detail (frieze, chains, niches) is mostly
  lost in the event shot and only pays off near the wall. The mound and floor carry that shot.
- The lions are still block-built. The face reads at the gate, not from across the arena.
- The stands seen from afar are bands of sand colour with small colour flecks; without a crowd they stay a little empty.
- The lower 40% of the event shot is plain lane paving. That is deliberate (telegraphs), but it is not exciting.
- Gold reads because of extra warm lights over the mound and a little self-glow, not from reflection alone.

### B. Dusk, fire light

Idea: A's geometry after sunset. A deep blue sky with stars, a moon and a last ember band at the horizon; the arena is lit
by its own fires: 16 podium braziers, 4 great braziers round the mound, fire bowls on the banner and gate columns, a lamp
glowing in every arcade arch. Pools of warm light on stone, cool moonlit shade between them.

Improved over the old draft: everything in A, plus a mood the old draft does not have. The gold mound and the king are the
brightest things in the frame, which helps him read in the larger room.

Known weak points:
- It depends on about 126 point lights (8 casting shadows). That is too many for phones; in game most would have to be
  glow without light, and the picture would lose its light pools.
- The stands and the gate's tile colours fall into shade; the gate is less of a landmark than in A or C.
- It changes the arena's time of day (see rule items). The rule already swaps the sky to dusk during two of his moves; in
  B that swap would have almost nothing to change.
- The "long shadows" come only from the four inner braziers and are soft.

### C. Grand royal, afternoon

Idea: grander architecture in clear late-afternoon light. A fourth tier of stands, an upper loggia of banded columns over the
arcade, gate towers 190 high, four great stepped towers on the diagonals with 60-stud banners and fire bowls, colossal lions
(1.7 x) raised on blocks built into the stands beside the gate, twice as many awnings, a taller stepped tower beyond. Blue
sky, warm side light, cream paving.

Improved over the old draft: everything in A, plus height. The wall fills more of the event shot and the diagonal towers
give the lap landmarks in every direction.

Known weak points:
- 200,796 triangles: a third over A, and over my proposed budget.
- Daylight is the least dramatic of the three and the least like the approved sunset concept; the king's gold has less
  contrast against pale stone than against a violet sky.
- The colossal lions sit high beside the towers and are partly hidden by them from the event camera.
- The afternoon sky is plain next to A and B.

## My ranking

1. A: closest to the approved concept, the strongest event shot, and the cheapest to build honestly.
2. B: the most striking stills, but the look rests on lights phones cannot afford.
3. C: the grandest building, the weakest mood. Its towers and fourth tier could be added to A's lighting if the owner wants
   both; that mix is not rendered.

All three clearly beat the old draft on detail. On the event shot alone the margin is smaller than on the close-ups,
because the fixed camera is wider now (FOV 80; the old approved stills used FOV 60 and a higher eye).

## What an in-game build would need (rule items for the owner)

1. Budget rule. `KING_ARENA_PARTS_MAX` is 1,250 parts for a primitive build. A mesh build needs its own limits: triangles,
   placed pieces, unique meshes, lights. Proposed above.
2. Uploads. 52 meshes (56 for C) and 9 drawn images (stone, court paving, 2 lane courses, glazed brick, tile frieze,
   meander band, banner, coins), plus 1 sky. All are loaded as per-boss late data.
3. Colour. Most triangles are flat palette colour: vertex colour or one small palette image. The stone's large light and
   dark mottle is vertex colour too.
4. Lighting profile. The spec has sunset at `ClockTime` 17.7. A raises the sun to about 17 degrees; B is night; C is
   afternoon. B and C change that rule, and all three need the dusk sky swap during his portal and beam moves checked against them.
5. What the render has that Roblox does not. The dust shafts are a true volume and the shade has soft bounce light. In game
   the shafts would be translucent meshes or particles (Beams vanish past about 500 studs), and shade will be flatter.
   Owner rule "Blender renders are the final look": expect a visible gap here unless this is accepted.
6. Fires. Flames as particles, a capped number of PointLights, and a ruling on whether arena fires obey the Effects toggle
   and Reduced Motion (they are scenery, not boss effects).
7. Counts that differ from the spec's proposed numbers: 8 ruin groups inside the ring (spec 6), 10 banners kept plus one on
   the royal box rail and pennants; taller walls and gate; lions beside the towers; the royal box, the two side doors, the
   obelisks, braziers and awnings are new pieces inside the concept list.
8. The 3-stud limit out to r 210 for the camera's path: adopt it as a rule or drop it.
9. The king's approved jointed model was not in this worktree, so renders use a block stand-in at his size and height.
10. Export work not done here: face winding, hidden-face removal, UVs for the box-projected stone, collision (floor only).

## Pass 2 (2026-11-29, after the blind art review: "iterate")

Review scores for pass 1 (immersion / detail / readability / mood / improvement): A 6/6/7/7/6, B 6/5/6/8/5, C 6/7/7/5/6.
Pass 2 is based on A and makes A2 (golden hour) and B2 (dusk, fire light). C2 was not made. Pass-1 files are kept.

- Scripts: `tools/blender/arena/build_king_arena_v3.py` (pass-2 build, on top of the unchanged pass-1 core),
  `build_king_arena_v3a2.py`, `build_king_arena_v3b2.py`, and `king_model_for_arena.py` (run once: it builds the approved
  king with `tools/blender/build_boss_king.py` `build()` and saves him to `build/arena/boss_king_for_arena.blend`; it writes
  nothing else).
- Renders: `assets/arena_draft/redo/KingArenaV3<A2|B2>_<shot>.jpg` (JPEG quality 88), the same 6 shots plus the 07 and 08
  extras: 18 files. Counts: `build/arena/king_arena_v2<a2|b2>_report.json`.
- The script's checks still pass: lane band empty, inner props under 12, mound top 35.00, foot 67.0, camera zone under 3.
- The hero spot is now -72 degrees (was -58), so the start band lies in the foreground. The camera rule is unchanged.

### What changed, by review point

1. The king reads. The approved model replaces the block figure (2,254 triangles shown; Ea and the key hidden, as in the
   approved 2026-11-12 draft). His scale (44 studs) and hover (feet 47) are untouched. Behind him is a gold halo: a soft
   disc with a ring and 24 rays that always faces the camera. Three warm point lights stand round him at chest height, and
   his own texture glows a little more (0.4). He is against open sky on every lane; the wall line is below his feet.
   His height in the frame is set by the fixed camera and cannot grow: 104 px of 720 on lane 4, 119 on lane 1, 92 on lane 7.
   The old 01b had 149 px only because it used FOV 60.
2. The mound no longer blows out. Coin albedo is pushed to orange, the hill has three tones with dark gold in its hollows,
   self-glow is cut from 0.32 to 0.16 / 0.08 / 0.02, and the five fill lights are now two.
3. Landmarks all round the lap, about every 45 degrees: the gate (90), a 170-stud royal tower pair with a 15-stud gold sun
   disc, a stepped crest and a banner over the royal box (270), a 138-stud tower with a 62-stud banner over each side door
   (0 and 180), and four 196-stud stepped corner towers with 60-stud banners and fire bowls (the diagonals).
4. The lower part of the event shot: lanes stay flat, with grimy, chipped borders and a worn running line in the lane
   texture, an inlaid blue and gold start band, a sun medallion in each lane every 45 degrees, flat sand drifts over both
   edges of the band, and the long shadows of the towers and banners across the lanes (A2).
5. The stands: a seated crowd as one textured card per seat row (24 triangles a bay; robes in the arena's colours, no
   faces), dark red and deep blue cloth with a gold sun on every parapet, and flag poles on the tiers. The royal box is
   still empty.
6. B2's lights: 12 real point lights and the moon (3 on the king, 2 on the mound, the 4 great braziers by the mound, the 2
   braziers by the lions, 1 more). 20 other standing fires get a baked light pool instead: a flat glow card on the floor
   and on the wall behind (vertex colour or an emissive decal in game). The remaining 105 flames and arcade lamps only
   glow. Pass 1's B had 126 fire lights plus 8 on the king and mound. A2 uses 5 point lights and the sun.

### Counts (A2 and B2 share their geometry)

| | A2 | B2 |
| --- | --- | --- |
| Mesh triangles | 161,848 | 161,848 |
| Placed pieces | 346 | 346 |
| Unique meshes | 68 | 68 |
| Largest mesh | 12,018 | 12,018 |
| Effect stand-ins (particles, glow cards) | 7,208 tris in 77 pieces | 7,288 tris in 78 pieces |
| Real point lights (plus sun or moon) | 5 | 12 |
| Baked light pools / glow-only flames and lamps | none / 132 | 20 / 105 |

This is over the budget I proposed in pass 1 (160,000 triangles, 300 pieces): by 1,848 triangles and 46 pieces. The bays
are 92,131 of the triangles; the same hidden-face saving (an estimate, not measured) would bring it under.

### Honest read against the old 01b and the review

- A2 01 and 08: the king is the first thing the eye finds (halo, face, hair, armour), the mound is orange gold with dark
  folds, and each direction has its own tower. I would put A2 in front of the owner.
- B2: the mood holds on 12 lights for the court and the mound. The stands and the gate's tiles are dim, so the crowd and
  the frieze mostly vanish; a small pale patch remains at the mound's left foot in 01. B2 is the weaker of the two.
- Still weak in both: he is about 100 px tall and nothing in the arena can change that; the lions are block-built; the
  crowd is flat cards and reads as texture, not people, at the wall.

### Added rule items for the owner (pass 2)

11. A crowd on the stands is new: static cards, no animation. Accept, or drop it for flags only.
12. The halo is an effect on the boss (a billboard behind him): does it obey the Effects toggle and Reduced Motion? The
    design doc already asks for "a soft gold glow and light on him"; the halo is stronger than that line.
13. Eight landmarks: the royal towers, two side towers and four corner towers are new pieces, taller than the wall.
14. The start band and lane medallions are drawn on the lane band. They are flat, but they share the floor with strike
    marks: check telegraph contrast on blue and gold before building.
15. B2 light cap of 12 point lights, and baked light as vertex colour or emissive decals.

## Pass 3 (2026-11-29, after the second blind review: "show A2", with three faults to fix)

Review scores for pass 2: A2 8/8/6/8/8, B2 7/6/6/8/7. Pass 3 makes A3 from A2 and B3 from B2 with the same edits.
Earlier files are kept.

- Scripts: `tools/blender/arena/build_king_arena_v4.py` (on top of the unchanged pass-1 and pass-2 builds),
  `build_king_arena_v4a3.py`, `build_king_arena_v4b3.py`. `king_model_for_arena.py` must have been run once.
- Renders: `assets/arena_draft/redo/KingArenaV4<A3|B3>_<shot>.jpg` (JPEG quality 88): the 6 shots, the 07 and 08 extras,
  and `09_event_cam_halo_faded`: 20 files. Counts: `build/arena/king_arena_v2<a3|b3>_report.json`.
- The script's checks still pass, and it now also fails a run over 160,000 mesh triangles or 300 placed mesh pieces.

### What changed

1. Lane readability. The start band and the lane medallions stay where they were but are now low-contrast inlays: 30% of
   their drawn colour over the lane's stone colour, matt. In 01 they read as worn stone carving; the gold lane lines and
   the runners are the strongest things in the bottom third. Not tested against real strike marks.
2. The halo. Idle look: radius 30 studs (was 46), so it stays inside the 40 to 60 stud portal dome; no rays; strength 0.8
   (was 2.2). Faded state for his portal and beam moves: strength 0.16, shown in `09_event_cam_halo_faded`. How it fades
   (time, trigger) is not designed here. He still reads without it: face, hair and armour against the violet sky.
3. Half lap (08). The royal tower's gold sun disc is removed. The screen wall keeps its stepped crest and gets a red
   canopy thrown forward over the box on two gold poles and three long banners; four glints sit on the empty throne. No
   second gold circle under the halo. At 08's distance the canopy is small and the throne glints are not visible; they
   show in the wide and near views.
4. Budget. Bay meshes carry 4 material classes instead of 6 (the walk's paving and the niche gold join the palette
   class), the teal and cream seat cushions are dropped (the crowd covers the seats), and the floor wear piece (lifted
   slabs and sand blobs outside the lanes) is dropped.

### Counts (A3 and B3 share their geometry)

| | A3 | B3 |
| --- | --- | --- |
| Mesh triangles | 158,760 | 158,760 |
| Placed mesh pieces | 269 | 269 |
| Real point lights (plus sun or moon) | 5 | 12 |

Both are under 160,000 and 300. Effect stand-ins (flames, lamp glows, glints, B3's light pools) are counted apart, as before.

### Honest read

- A3 fixes the three faults without losing A2's picture; the price is a quieter foreground and a king who relies on his
  own model and light more than on the halo. A3 is the one to show.
- B3 carries the same edits. Its weak points from pass 2 stand: dim stands and gate.
- Rule items 12 and 14 above are eased, not closed: the halo's states and the inlays against strike marks still need the
  owner's ruling.
