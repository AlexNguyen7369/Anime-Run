# Spawn layout drafts (goal blender-redo, deliverable br-spawn)

Status: Blender drafts for the owner to pick from, 2026-11-29. Nothing here is in the game, exported or uploaded. No rule
is changed by this file: each layout lists the fixed rules it would change, and those wait for the owner
(WORLD_REDESIGN_SPEC.md:151, "nothing moves until the owner approves it").

- Script: `tools/blender/plaza/draft_spawn_layouts.py` (new; no existing script is changed).
- Renders and numbers: `assets/spawn_draft/` (`L<n>_plan.jpg`, `_join.jpg`, `_pedestals.jpg`, `_back.jpg`, plus
  `_arrival.jpg` and `_join_all_sold.jpg`; `compare_<shot>.jpg` puts the six layouts side by side; `report.json`).
- Rebuild: `blender -b --factory-startup -P tools/blender/plaza/draft_spawn_layouts.py` (about 16 s for everything;
  `-- L2 --fast` for one quick layout, `-- --check` for the numbers only).

## 1. How to read it

- **Coordinates** are plaza (x, z) in studs with the spawn at (0, 0), as in WORLD_REDESIGN_SPEC 4. `SpawnArea`'s
  hub-local frame is (x + 118, z - 80). North is +z.
- **Left and right** are the player's, standing on the spawn and facing Race Start. "Turn" is how far the player turns
  from that facing to look at a landmark. On a 16:9 screen the join frame reaches 51 degrees either side.
- **Pieces** are the real ones at full size: terrace, torii, path, Great Sakura, sky loop and pedestal from
  `build_plaza.py`; world gate draft B, locked; boss gate draft A, closed; the great lotus altar; the draft B stalls,
  Index and Sensei dais. Each is built by its own script and only placed here. The floor is the grown one
  (west -94, east 131.6, north 132, south -119).
- **Stand-ins**: every figure is a plain block figure (the statue 9 studs, Best Roll 19.2, the avatar 5.5). Merchants,
  the cyber accents, the sky-loop runners and the floating landmark headers are not drawn; the Saitamo header is.
- **Join view**: Roblox's default third-person camera, 12.5 studs behind the avatar and 5 above its root, looking
  through the head, field of view 70, 16:9. **Arrival view**: `Client/ArrivalFlow`'s last reveal frame
  (`FINAL_POS` (8.8, 8.5, -8.2) looking at (-84, 15, 78)), which a first join ends on.
- **In frame / seen**: an 11 x 11 grid on the target's front; "in frame" is the share inside the 16:9 frame, "seen"
  the share in the frame that a straight line from the camera reaches (the avatar and every piece count as cover).
- **Empty slot**: the same plinth as the Saitamo one with a sleeping white glow and a sealed lotus bud on a gold
  collar, so an unsold slot reads as an ornament. **All sold** shots fill every slot with a 9-stud figure, to show what
  the row grows into.
- **Scores** are my judgement from the renders and the numbers, 0 to 10 each: join view, sight lines to the World
  Portal and the Boss Gate, walking distance, pedestal visibility without blocking play, room to grow, clutter, phone
  readability.

Not covered: World 2's look (its altar is the twin-roof stage, a similar footprint, and its portal is open; the layouts
are meant for both worlds as WORLD_REDESIGN_SPEC 4.2 asks), the spawn scatter (an avatar up to 8 studs off the centre
sees a slightly shifted frame), prompts, collision and the tests.

## 2. What every layout keeps

Kept by all six, word for word:

- "One `SpawnLocation` at the plaza centre" (docs/WORLD_REDESIGN_SPEC.md:78).
- "the spawn faces the gate across the plaza ... The SpawnLocation stays at the plaza centre and the StartPad stays
  where it is" (docs/WORLD_REDESIGN_SPEC.md:202).
- "Unchanged: gate pad (-84, 78), torii and its 4 lanterns, Sensei (-80.0, 57.9) facing the path, Great Sakura
  (80, 118), sky loop ..., the 188 x 220 `Floor` part" (docs/WORLD_REDESIGN_SPEC.md:109). No sky-loop post moves.
- The floor edges and the 2 studs to the tracks (docs/WORLD_REDESIGN_SPEC.md:86): every moved piece and every slot
  stands at least 2 studs inside the floor.
- Market, Potions, Index, Best Roll, the Summon altar and the Team altar stay where they are in all six.

New in every alternative, and so a rule to write before any game work (ORCHESTRATOR_GOALS br-game already lists
"game-pass pedestal slots"): pedestal slots beyond the one Saitamo pedestal, and what an empty one shows.

## 3. Findings that shaped the layouts

1. **Today the World Portal is behind the player.** It stands 171 degrees round from the spawn facing, 122 studs away:
   0% in the join frame. The Boss Gate is 49 degrees left, 80% in the frame, cut by its left edge.
2. **Only two places put the World Portal in the join frame at full size.** The north edge beside the Boss Gate
   (27 degrees left, 117 studs), which needs nothing else to move; and the Shop's place on the right (38 to 42 degrees,
   73 to 76 studs), which needs the Shop to move. A third, between the Shop and the Sensei on the right, does not fit:
   the best spot found by a 1-stud search, (-73, 27), leaves 0.2 studs to its neighbours and 0.9 to the floor edge.
3. **On the right the portal has to stand close**, 76 studs at most because of the west edge, so it looks larger than
   Race Start (115 studs away) and touches the frame edge. On the north edge it is as far as Race Start and reads as
   its neighbour.
4. **Statues near the camera cover the gates behind them.** With every slot sold: a terrace slot 62 degrees left
   took the Boss Gate from 80% to 53% seen (moved in L1); statues on a left balustrade took the World Portal from 93%
   to 55% (L5 now uses the right side only). Slots 40 or more studs out cost 8% at most.
5. **The baseline's listed fault is partly reproduced.** From the centre of the spawn the Saitamo statue at (-16.5, 4.4)
   stands beside the torii's right post and its header beside the torii's top; the RACE START sign itself is 100% seen
   in both cameras. docs/PLAZA_BUILD_PLAN.md:57 has it "over RACE START"; a scattered avatar a few studs to the left
   would see that. The "left pillar cut" (line 56) did not show here: the torii's 12% cover is almost all the sky loop's
   ribbon crossing its top beam, in every layout.
6. **The RACE START sign is small on a phone in every layout** (2.4-stud letters at 115 studs). The floating Race
   Start header, not drawn here, carries it in the game. No layout changes that, because the pad cannot move.

## 4. Layouts

### L0 Baseline (today's plaza)

The plaza as built and approved. One pedestal, the Saitamo one, on the terrace's middle step (hidden in the game since
2026-11-29, shown here as designed); no place planned for more.

| Landmark | (x, z) | Studs from spawn | Turn |
|---|---|---|---|
| Race Start (torii, pad) | (-84.0, 78.0) | 115 | ahead |
| World Portal | (76.0, -96.0) | 122 | 171 R |
| Boss Gate | (2.5, 93.3) | 93 | 49 L |
| Market | (3.1, -83.9) | 84 | 135 R |
| Sensei | (-80.0, 57.9) | 99 | 7 R |
| Great Sakura | (80.0, 118.0) | 143 | 81 L |
| Summon altar | (57.2, 61.6) | 84 | 90 L |
| Team altar | (-35.0, 76.4) | 84 | 22 L |
| Best Roll | (83.9, 3.1) | 84 | 135 L |
| Shop | (-83.9, -3.1) | 84 | 45 R |
| Potions | (-57.2, -61.6) | 84 | 90 R |
| Index | (76.7, -34.2) | 84 | 161 L |

| Slot | (x, z) | Floor y | Studs from spawn | Turn |
|---|---|---|---|---|
| 1 Saitamo | (-16.5, 4.4) | 2.6 | 17 | 28 R |

| Target | Join: in frame / seen | Arrival: in frame / seen |
|---|---|---|
| RACE START sign | 100% / 100% | 100% / 100% |
| Race Start torii | 100% / 88% | 100% / 82% (the avatar covers 13%) |
| World Portal | 0% / 0% | 0% / 0% |
| Boss Gate | 80% / 80% | 91% / 91% |
| Saitamo statue | 100% / 100% | 100% / 100% |

Critique: Race Start is centred and clear, and the plaza is calm. The World Portal cannot be found without turning
right round. The statue is the largest thing in the frame after the avatar and its header sits against the torii's
top. There is nowhere for a second pedestal.

### L1 Terrace Crown (moves nothing)

Nothing moves. The terrace's middle step becomes a crown of plinths: the Saitamo pedestal keeps its approved spot, a
second mirrors it across the way down to the path, and two more stand at the sides of the step, toward the wings.

Landmarks: all as L0.

| Slot | (x, z) | Floor y | Studs from spawn | Turn |
|---|---|---|---|---|
| 1 Saitamo | (-16.5, 4.4) | 2.6 | 17 | 28 R |
| 2 empty | (-5.6, 16.1) | 2.6 | 17 | 28 L |
| 3 empty | (-9.3, -14.3) | 2.6 | 17 | 100 R |
| 4 empty | (13.6, 10.3) | 2.6 | 17 | 100 L |

Join view: as L0 for every target, with one slot sold or with all four (the side slots are outside the frame).

Fixed rules it would change: none. It adds slots 2 to 4, which is the new rule of section 2.

Critique: the cheapest option and the only one that changes no rule, but it fixes neither sight line. Two 9-stud
statues 17 studs from the camera frame the torii like guards, which is striking with one sold and crowded with two;
their headers stand against the torii's top. The step holds four at most (plinths need 26 degrees between them), and
two of the four are out of the join frame. Every runner leaving the terrace passes within 8 studs of slots 1 and 2,
so the buy prompt's reach needs care.

### L2 Gate Row and Honour Avenue (one landmark moves)

The World Portal comes round to the north edge, beside the Boss Gate, so all three ways out stand in a row ahead and
to the left. The pedestals line the path as an avenue of honour between the terrace and Race Start.

| Landmark | (x, z) | Studs from spawn | Turn | Was |
|---|---|---|---|---|
| World Portal | (-40.0, 110.0) | 117 | 27 L | (76, -96), 171 R |

All others as L0.

| Slot | (x, z) | Floor y | Studs from spawn | Turn | Along / beside the path |
|---|---|---|---|---|---|
| 1 Saitamo | (-40.9, 14.8) | 1.0 | 44 | 23 R | 40 / 17 R |
| 2 empty | (-17.7, 39.7) | 1.0 | 44 | 23 L | 40 / 17 L |
| 3 empty | (-49.7, 22.9) | 1.0 | 55 | 18 R | 52 / 17 R |
| 4 empty | (-26.5, 47.8) | 1.0 | 55 | 18 L | 52 / 17 L |
| 5 empty | (-65.8, 37.9) | 1.0 | 76 | 13 R | 74 / 17 R |
| 6 empty | (-42.7, 62.8) | 1.0 | 76 | 13 L | 74 / 17 L |

| Target | Join: in frame / seen | Arrival: in frame / seen | Join, all sold: seen |
|---|---|---|---|
| RACE START sign | 100% / 100% | 100% / 100% | 100% |
| Race Start torii | 100% / 88% | 100% / 82% | 88% |
| World Portal | 100% / 99% | 100% / 97% | 92% (slot 2's statue covers 8%) |
| Boss Gate | 80% / 80% | 91% / 91% | 80% |
| Saitamo statue | 100% / 100% | 100% / 100% | 100% |

Clearances: every piece 2 studs or more from its neighbours and the floor edge; the slots stand 6 studs clear of the
path's kerb and miss the sky-loop arch posts at 62 studs along.

Fixed rules it would change:
- "World gate: gate draft B (shrine gatehouse). Position, lock rule and destination unchanged."
  (docs/WORLD_REDESIGN_SPEC.md:139); "`SpawnArea.WorldGate`, hub-local (194, -176) on the plaza's south-east corner"
  (docs/WORLD2_SPEC.md:163); `SpawnArea.WORLD_GATE_POS` (src/shared/SpawnArea.luau:694). New hub-local (78, 30).
- "Fuller layout approved (owner 2026-11-25 ...): statue (-16.5, 4.4)" (docs/WORLD_REDESIGN_SPEC.md:151) and the
  pedestal lines that follow it (docs/WORLD_REDESIGN_SPEC.md:212, docs/GAME_DESIGN_REQUIREMENTS.md:328 and :597,
  docs/MONETIZATION_SPEC.md:59): the Saitamo pedestal leaves the terrace for slot 1. Line 151 already lets the statue
  move "so [it blocks] nothing".
- Possibly "**Path** (owner 2026-11-04): 12 wide and plain, with 2 stone lanterns on each side at its gate end. No
  small torii, lantern strings or banners." (docs/WORLD_REDESIGN_SPEC.md:205). The path itself is untouched and the
  plinths stand 6 studs off its kerb, but six of them line it: the owner's call whether that is still "plain".

Critique: one move fixes the worst fault. The portal sits at Race Start's distance, a little smaller than the torii,
so it reads as the next thing over without taking the eye from the middle; a runner on the path passes 53 studs from
it. The avenue is seen by everyone walking to the race and nobody walks through it. Weak points: both gates are on
the left, so the right half of the frame holds only the Sensei and the Shop; the Boss Gate is still cut by the frame
edge; at 44 studs the statue stands about half as tall in the frame as it does on the terrace; the left-hand slots stand in front of the
portal's foot once sold.

### L3 Three Gates Fan

Adventure ahead, services behind. The World Portal takes the Shop's place on the right and the Boss Gate comes 5
degrees toward the path, so Race Start stands in the middle of a fan of three gates, all inside the join frame. The
Shop joins the other stalls behind the spawn. The pedestals stand on an arc of radius 44 inside the fan.

| Landmark | (x, z) | Studs from spawn | Turn | Was |
|---|---|---|---|---|
| World Portal | (-75.7, 6.5) | 76 | 38 R | (76, -96), 171 R |
| Boss Gate | (-6.9, 95.8) | 96 | 43 L | (2.5, 93.3), 49 L |
| Shop | (48.2, -68.8) | 84 | 168 R | (-83.9, -3.1), 45 R |

All others as L0.

| Slot | (x, z) | Floor y | Studs from spawn | Turn |
|---|---|---|---|---|
| 1 Saitamo | (-39.9, 18.5) | 1.0 | 44 | 18 R |
| 2 empty | (-21.4, 38.4) | 1.0 | 44 | 18 L |
| 3 empty | (-43.2, 8.3) | 1.0 | 44 | 32 R |
| 4 empty | (-11.5, 42.5) | 1.0 | 44 | 32 L |
| 5 empty | (-42.5, -11.5) | 1.0 | 44 | 58 R |
| 6 empty | (8.3, 43.2) | 1.0 | 44 | 58 L |

| Target | Join: in frame / seen | Arrival: in frame / seen | Join, all sold: seen |
|---|---|---|---|
| RACE START sign | 100% / 100% | 100% / 100% | 100% |
| Race Start torii | 100% / 88% | 100% / 82% | 88% |
| World Portal | 97% / 90% | 100% / 97% | 83% (slot 3's statue 7%, the sky loop 6%) |
| Boss Gate | 100% / 98% | 100% / 97% | 92% (slot 6's statue 8%) |
| Saitamo statue | 100% / 100% | 100% / 100% | 100% |

Clearances: all 2 studs or more.

Fixed rules it would change:
- The World gate's position (docs/WORLD_REDESIGN_SPEC.md:139, docs/WORLD2_SPEC.md:163, src/shared/SpawnArea.luau:694).
  New hub-local (42.3, -73.5).
- "Boss gate (new) ... spot S4 (2.5, 94.8) facing the spawn, full size, owner 2026-11-25 "approved all""
  (docs/WORLD_REDESIGN_SPEC.md:141); `BossGateConfig.SPOT` (src/shared/BossGateConfig.luau:18). It moves 9.7 studs.
- "Ring of radius 84 ...: one slot every 45 degrees from the gate's angle ... Shop (-83.9, -3.1)" and "sizes
  proposed, the arrangement fixed" (docs/WORLD_REDESIGN_SPEC.md:108 and :105; docs/GAME_DESIGN_REQUIREMENTS.md:597).
  The Shop keeps the ring's radius, 123 degrees further round, between the Market and the Index.
- The statue's spot (docs/WORLD_REDESIGN_SPEC.md:151 and the lines listed under L2).

Critique: the best sight lines of the set: three gates in one frame, 38 and 43 degrees either side, and the shortest
walk to the portal. But the portal, 76 studs away, is the largest thing in the frame, larger than Race Start, and its
roof runs to the frame's right edge: it pulls the eye off the middle. Three pieces move, one of them the Shop, which
a new player needs early and now has to turn right round to find. The arc is tidy with two sold and busy with six.

### L4 Crossroads

A paved cross street, 10 wide, meets the path 56 studs out from the spawn at a round crossing of radius 10: right to
the World Portal, which takes the Shop's place, left to the Boss Gate, which stays where it is, ahead to Race Start.
The four corners of the crossing carry the pedestals, so every runner walks between them.

| Landmark | (x, z) | Studs from spawn | Turn | Was |
|---|---|---|---|---|
| World Portal | (-72.9, 0.8) | 73 | 42 R | (76, -96), 171 R |
| Shop | (48.2, -68.8) | 84 | 168 R | (-83.9, -3.1), 45 R |

All others as L0. The crossing's centre is (-41.0, 38.1).

| Slot | (x, z) | Floor y | Studs from spawn | Turn | Along / beside the path |
|---|---|---|---|---|---|
| 1 Saitamo | (-21.3, 41.0) | 1.0 | 46 | 20 L | 44 / 16 L |
| 2 empty | (-42.4, 18.2) | 1.0 | 46 | 20 R | 44 / 16 R |
| 3 empty | (-39.6, 58.0) | 1.0 | 70 | 13 L | 68 / 16 L |
| 4 empty | (-60.7, 35.3) | 1.0 | 70 | 13 R | 68 / 16 R |

| Target | Join: in frame / seen | Arrival: in frame / seen | Join, all sold: seen |
|---|---|---|---|
| RACE START sign | 100% / 100% | 100% / 100% | 100% |
| Race Start torii | 100% / 88% | 100% / 82% | 88% |
| World Portal | 93% / 85% | 100% / 93% | 85% (the sky loop 7%) |
| Boss Gate | 80% / 80% | 91% / 91% | 80% |
| Saitamo statue | 100% / 100% | 100% / 100% | 100% |

Clearances: the World Portal stands 2.4 studs from the sky-loop post at 200 degrees; slots 3 and 4 stand 2.8 and 2.9
from the loop's arch posts. All others 3 or more.

Fixed rules it would change:
- The World gate's position (as L3). New hub-local (45.1, -79.2).
- The Shop's ring slot (as L3).
- "The main path runs straight from the spawn to the StartPad" (docs/WORLD_REDESIGN_SPEC.md:202) still holds; the
  cross street and the crossing are new paving beside "**Path** ... 12 wide and plain" (docs/WORLD_REDESIGN_SPEC.md:205).
- The statue's spot (as L2).

Critique: the streets do the wayfinding that signs do elsewhere, and the Boss Gate does not move. But the portal is
cut by the right edge of the frame and the Boss Gate by the left, so neither gate is whole on join; the portal
dominates as in L3; the crossing sits under the sky loop's arch, between its two posts, where four plinths, two posts
and the street kerbs make the busiest spot of any layout. Four slots, with no obvious fifth.

### L5 Balcony Prow

The terrace grows a raised prow toward Race Start: a deck 24 wide at the spawn's own height (y 3.4) from 13.5 to 48
studs along the path, with a balustrade, ending in four broad steps down to the path at 56 studs. The pedestals stand
on four bastions of the right-hand balustrade, above the plaza and out of the walkway; the left side stays open to the
gates. The World Portal stands on the north edge as in L2.

| Landmark | (x, z) | Studs from spawn | Turn | Was |
|---|---|---|---|---|
| World Portal | (-40.0, 110.0) | 117 | 27 L | (76, -96), 171 R |

All others as L0.

| Slot | (x, z) | Floor y | Studs from spawn | Turn | Along / beside the path |
|---|---|---|---|---|---|
| 1 Saitamo | (-23.7, 0.9) | 3.4 | 24 | 41 R | 18 / 16 R |
| 2 empty | (-31.1, 7.7) | 3.4 | 32 | 29 R | 28 / 16 R |
| 3 empty | (-38.4, 14.5) | 3.4 | 41 | 22 R | 38 / 16 R |
| 4 empty | (-45.7, 21.3) | 3.4 | 50 | 18 R | 48 / 16 R |

| Target | Join: in frame / seen | Arrival: in frame / seen | Join, all sold: seen |
|---|---|---|---|
| RACE START sign | 100% / 100% | 100% / 100% | 100% |
| Race Start torii | 100% / 88% | 100% / 82% | 88% |
| World Portal | 100% / 100% | 100% / 100% | 100% |
| Boss Gate | 80% / 80% | 91% / 91% | 80% |
| Saitamo statue | 100% / 100% | 100% / 100% | 100% |

Clearances: the bastions are 8.4 square with 1.6 between them (plinths 2.4 apart); the stairs end 6 studs before the
sky loop's arch posts.

Fixed rules it would change:
- The World gate's position (as L2).
- "Terrace ...: 3 steps of radius 26 / 20 / 14, each 0.8 tall, top at y 3.4 ... The path's stones start 27 studs
  out." with "the arrangement fixed" (docs/WORLD_REDESIGN_SPEC.md:106 and :105; :210; docs/GAME_DESIGN_REQUIREMENTS.md:597).
  The three steps stay; the deck is added over their gate side, and the path's stones start at 56 studs. It needs a
  new `Showpiece` mesh and new collision stand-ins in `SpawnArea`.
- The statue's spot (as L2): it stays on the terrace, on a bastion instead of the middle step.

Critique: the best join frame of the set: Boss Gate, World Portal and Race Start left to centre, the Saitamo statue
large on the right with its header on clear sky, nothing covering anything, and it stays that way with all four sold
because the row recedes along the balustrade. The statue is 24 studs from the spawn, beside the only way down, yet
16 studs off the walking line and behind a rail. Weak points: it is the most building (a new terrace mesh and
collision); the deck is only 2.4 studs above the floor, so "overlook" is modest and the deck barely reads as raised in
the join frame; four slots, and a fifth would need a bastion at the stair foot; runners who want the Shop or Potions
must walk round the rail or jump it.

## 5. Scores

| | Join view | Sight lines | Walking | Pedestal | Room to grow | Clutter | Phone | Total / 70 |
|---|---|---|---|---|---|---|---|---|
| L0 Baseline | 6 | 3 | 6 | 5 | 1 | 7 | 5 | 33 |
| L1 Terrace Crown | 5 | 3 | 6 | 6 | 4 | 5 | 6 | 35 |
| L2 Gate Row and Honour Avenue | 8 | 7 | 7 | 7 | 8 | 6 | 6 | 49 |
| L3 Three Gates Fan | 7 | 9 | 8 | 7 | 7 | 5 | 7 | 50 |
| L4 Crossroads | 6 | 7 | 8 | 6 | 5 | 5 | 6 | 43 |
| L5 Balcony Prow | 9 | 7 | 7 | 9 | 6 | 7 | 8 | 53 |

Why, in one line each:
- Join view: Race Start is centred and its sign 100% seen in all six. Marks go down for a statue or header against
  the torii (L0, L1), a gate larger than Race Start (L3, L4) or cut gates (L4).
- Sight lines: L0 and L1 leave the portal behind the player. L2 and L5 put it 27 degrees left, whole, with the Boss
  Gate 80% framed. L3 has both gates whole. L4 has both cut.
- Walking: Race Start is 115 studs in all. The portal is 122 behind (L0, L1), 117 ahead (L2, L5), 73 to 76 (L3, L4).
- Pedestal: size in the join frame, whether it is on the way, whether anything is covered when all are sold.
- Room to grow: slots (1, 4, 6, 6, 4, 4) and whether more could follow.
- Phone: how large the things that matter are on a small screen. The sign's letters are small in every layout.

## 6. Recommendation

1. **L5 Balcony Prow** if the terrace may change. It has the clearest first second and the best place for a paid
   showpiece: large, on the way, never in the way, and unharmed by later pedestals.
2. **L2 Gate Row and Honour Avenue** if only one piece may move. It shares L5's portal spot, costs one position
   change plus the plinths, and has the most slots. A variant worth a render if the owner leans this way: L2 with a
   single right-hand row, which keeps the left side clear of the portal as L5 does.
3. **L3 Three Gates Fan** only if three whole gates in one frame matter more than Race Start being the largest thing
   in it, and the owner accepts the Shop behind the spawn.

Not recommended: L1 (no rule changed, but the portal stays behind the player and the terrace is full at four) and L4
(most new paving for the weakest frame of the four that move the portal).

Common to 1 and 2, and the single change with the most effect: the World Portal to (-40, 110).

## 7. For the owner

1. Pick a layout, or a mix (the portal's spot and the pedestal row are separate choices).
2. May the World Portal move? Every layout that brings it into the join frame changes
   docs/WORLD_REDESIGN_SPEC.md:139.
3. May the terrace change shape (L5)?
4. Is a row of plinths beside the path still a "plain" path (L2)?
5. How many game-pass slots to plan for, and is the sealed lotus bud right for an empty one?
6. The Saitamo pedestal is hidden since 2026-11-29: does it come back with the new layout, or do the plinths go in
   empty first?
7. The Boss Gate is cut by the join frame's left edge in every layout but L3. Moving it 5 degrees (L3's spot,
   (-6.9, 95.8)) fixes that in any layout and changes docs/WORLD_REDESIGN_SPEC.md:141: wanted?
