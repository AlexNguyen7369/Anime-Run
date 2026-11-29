# The Elf Mage's colosseum: Blender remodel drafts (br-arena-mage, 2026-11-29)

Goal `blender-redo`, deliverable `br-arena-mage`. Drafts and renders only. Nothing here is uploaded, built in game or a rule yet:
the owner picks a rendition from the renders first. No rule, test, `src/` file, other doc or existing script was changed.
Not reviewed by anyone but me yet: the blind review is still to come.

- Scripts: `tools/blender/arena/build_mage_arena_v2.py` (shared build), one thin script per rendition
  (`build_mage_arena_v2a.py`, `build_mage_arena_v2b.py`), and `build_mage_arena_v2_model.py` (run once: it builds her approved
  model with `tools/blender/build_boss_mage.py` `build()` and `pose(..., "hover")`, both unchanged, and saves it to
  `build/arena/boss_mage_for_arena.blend`).
- Run: `blender -b --factory-startup -P tools/blender/arena/build_mage_arena_v2a.py -- [--fast] [--save] [shot name part ...]`
  (about 25 s for all 11 shots at 1280x720, EEVEE, 64 samples; Blender 5.2.2, headless).
- Renders: `assets/arena_draft/redo_mage/MageArenaV2<A|B>_<shot>.jpg` (rendered as PNG, stored as JPEG quality 88): 22 files.
  Counts: `build/arena/mage_arena_v2<a|b>_report.json` (not tracked; the run prints the same as `TRIS` and `PIECES` lines).
- To beat: the approved draft `tools/blender/arena/build_colosseum.py` (owner 2026-11-11) and today's primitive build
  `src/client/BossColosseum.luau` (about 1,030 parts).

## Her fixed concept

Design doc 4.37 "Second boss" and `BOSS_EVENT_SPEC.md` "The Elf Mage": an enclosed round stone colosseum; ochre stone with an
inlaid motif, 8 relief pillars, great doors, a broken dome; she hovers in the middle and is lowered from the broken dome. The owner
approved that look on 2026-11-11. Both renditions keep every item of that list; everything added is detail inside it.

## The envelope every rendition keeps (asserted by the script on each run)

| What | Value | Source |
| --- | --- | --- |
| Lane ring | inner radius 70, 7 lanes of 8, outer edge 126 | `BossArenaConfig` colosseum row |
| Kerb, walkway, stands | kerb to 127, walkway to 141, 3 stands of 1.2 rise to the wall | `BossColosseum.luau` |
| Wall | inner face at radius 164, 70 high | `WallRadius`, `WallHeight` |
| Dome | springs at 83 on radius 149, rises 60, open above 67.5 degrees (radius 57): her way in | `BossColosseum.luau` |
| Her | 44 studs (8 x a character), feet 8 over the floor, facing +Y of the draft (Roblox -Z) | `BossHeight`, `HoverY`, `BossMage` rest |
| Centre disc | radius 40 | spec "centre disc radius 40" |
| Golem | 1.6 x her height (70 studs), 42 studs from her at the draft's (40, -12) | `GolemAnchor` |
| Eye rule | nothing nearer the centre than 160.5 stands higher than the eye, 6 studs | `BossColosseum.luau` header |
| Event camera | yaw 75, pitch 14, zoom 40, eye at least 6 over the deck, FOV 100 | `BossCatalog` `boss_mage` `Camera`, `CameraFov` |

What the script checks, vertex by vertex:
- Lanes: nothing on them but the flat paving and the 0.1 stud lane lines, and the air over them is empty up to the dome.
  Lightning and the barrage strike "all lanes, the centre and the walkway", and the lasers run to the floor or the wall.
- Centre floor (inside 70): flat, nothing over 0.6. The golem is 70 studs tall and about as wide, 42 studs from her, so the old
  rubble piles inside the ring are gone.
- The open top: no dome piece nearer the axis than 52 studs (the pale ring sits on the game's radius 57); she comes down from 110 up.
- Between the lanes and radius 160.5: nothing over 4 studs (the game allows 6), and nothing over the line from the lane-7 eye
  (radius about 160, 6 up) to the outer edge of lane 7. That second limit is new and mine: a prop above that line would hide strike
  marks on the outer lane from the player running on it. It is why the balustrade is only 2.4 high.
- One allowance of mine: wall furniture (pillar torch and capital, door lintel, a bough) may stand out as far as radius 157.5 where it is
  12 studs or more over the deck, twice the eye height. The game's own torch already reaches 159.9.
- Hangings: vines hang from the pale ring only, no lower than 105 studs, outside radius 52.

The camera in the draft: an orbit round the runner, 40 studs out, pitched up 14, so the eye always sits on its 6-stud floor. On
lane 4 the eye is at radius 137, on lane 7 at 159.8. With FOV 100 her body is 98 px of 720 on lane 4, 118 on lane 1, 84 on lane 7.
Nothing in an arena can change that.

What the fixed camera shows, and what I composed for:
- The top half of the frame is the dome. Today that is a plain dark shell. It now carries the picture: ribs, a pale ring, the sky.
- Behind her head and shoulders, from every point of the lap, is the lower third of the far dome. It is kept dark and plain on
  purpose: no pale ribs, no stars below 16% of the dome's height. Behind her legs is the far wall.
- The bottom 40% is the lane band. It stays plain stone. Its interest comes from light (the pool from the open top with the ribs'
  shadows) and from the walkway and stands at the frame's sides, not from decor on the lanes.
- She faces +Y, so the hero still is taken from the great doors' side (runner at 94 degrees) with the seal door behind her.

## Shots (per rendition, same cameras)

| File suffix | View |
| --- | --- |
| `01_event_cam` | The locked event camera on lane 4: the picture players see for the whole fight |
| `02_event_cam_lane1`, `03_event_cam_lane7` | The same camera on the inner and the outer lane |
| `04_event_cam_half_lap` | The same camera half a lap on (she is seen from behind) |
| `05_wide` | Wide establishing view from under the dome's spring |
| `06_her_space` | Close on her from the inner lane: the centre circle, the seal door, the open top |
| `07_plan` | Top-down plan, dome hidden; lane band tinted and ruled, fixed radii, the golem's spot, the open top, the 8 landmarks |
| `08_event_cam_quarter_lap`, `09_event_cam_three_quarter_lap` | The same camera a quarter and three quarters of a lap on |
| `10_wall_detail` | A pillar, a motif panel and a statue alcove from the walkway |
| `11_breach` | The breach in the wall and the tree outside |

## What both renditions add (same geometry, except B's meadow and crystals)

- Wall, 24 panels of 15 degrees, the game's own bands by height: a dark dado of big blocks, a moulded pale band, the motif panel
  (the approved motif, redrawn at one per panel with a groove round the inlay and a few lost stones), a pale ledge on dentils, the
  dark blue recess band turned into a blind arcade of about 105 small round arches on colonnettes with a lamp in every other arch, the
  diamond frieze, a stepped cornice on corbels.
- 8 relief pillars: plinth with a lit niche, fluted shaft, gold disc with a star, an iron bracket torch, a carved panel (stem, bar
  and diamond head), a five-step capital with gold. Still 3.4 studs deep.
- One landmark every 45 degrees, so half a lap never repeats: statue alcove (0), breach with the sky and a tree (45), great iron
  doors (90), three leaded lancet windows (135), statue alcove with an orb (180), a violet tapestry of the motif (225), the seal
  door with a great bronze disc and chains (270), a bronze star dial (315). The two hooded statues are our own generic figures.
- Dome: two dark steps, a shell of slate coffers with a faded star map, 8 ribs over the pillars, 8 lighter ones between, two
  ring ribs, a pale ring with gold round the open top, panels fallen away from the top down (a panel never hangs alone), vines.
- Floor: lanes in the game's two tones with slab joints and fine cracks at low contrast; pale lane lines; the walkway in flagstone
  courses with a low-contrast diamond border by the kerb; the game's rayed medallion kept inside a new inlaid circle out to the
  centre disc's 40 studs; the radial checker brought closer in tone.
- Stands: a dwarf balustrade with 16 aisle gaps, aisle steps, fallen column drums, rubble piles, a fallen dome slab, 24 votive
  clusters (candles in A, pale lilies in B).
- Her: the approved model in its approved hover pose (3,352 triangles; the jointed one is 4,148), not changed; a spot light from
  the open top and three small lights round her.

Counts are as the game would get them: each module split into one mesh per material class (stone, paving, inlay, dome, metal,
cloth, glass, flora, palette). Flames, baked light pools and motes are counted apart: in game they are particles and vertex colour.

| | A Amber dusk | B Twilight bloom |
| --- | --- | --- |
| Mesh triangles | 55,208 | 86,293 |
| Placed mesh pieces | 170 | 203 |
| Unique meshes | 56 | 61 |
| Largest mesh | 3,288 | 3,288 |
| Effect stand-ins (not meshes in game) | 934 tris in 38 pieces | 1,122 tris in 54 pieces |
| Real lights | 12 and the sun | 12 and the moon |
| Drawn images | 17 and 1 sky | 18, 6 glow masks and 1 sky |

Lights, the same 12 in both: the 8 pillar torches (the game has these 8 today), 1 spot on her from the open top, 3 small lights
round her. Everything else that glows is glow without light: the lamps in the arcade, candles, lilies, crystals, the statues'
staff and orb, the windows, the inlays in B. The soft pools on the wall behind each torch and on the stands under the windows
are flat cards in the draft: vertex colour or a decal in game.

Budget, my proposal: at most 90,000 mesh triangles, 220 placed pieces and 12 lights for this arena (the script fails above the
first two). Reasons: the room is smaller than the Golden King's (160,000 and 300 approved for it): its wall is 1,030 studs round
against 1,570 and it has no tiered stadium; it shares the screen with a 4,148-triangle boss, a golem and up to 140 bolts or beams
in a 2 second window; 124 of A's 170 pieces are 12 meshes repeated 6 to 24 times, which the engine draws as instances. A uses 61%
of that budget; B uses 96%, and a third of B is flower heads (24,080), the first thing to thin. Not tested on a phone.

### A. Amber dusk (faithful upgrade)

Idea: the approved room at the profile's own hour. Ochre stone under warm torch light, violet dusk in the shade and through the
broken dome, a slanting pool of late light from the open top across the centre and the inner lanes.

Improved over today:
- The dome is a place now: ribs, the ring, sky and clouds through the breaks, shafts in the dust. Today it is a black lid.
- The wall has depth and eight different landmarks; today it is the same motif 32 times between identical pillars.
- She reads against a dark, plain band of dome from every point of the lap, with a cool white light on her in a warm room.
- The floor has light on it and real paving; the stands have a rail, candles and fallen stone instead of three bare steps.

Weak points:
- She is 98 px tall. Her face reads; her staff and tails do not at that size.
- The lanes are still plain, by design. Without the light pool the bottom third is flat brown stone.
- The light pool needs a sun about 70 degrees up. The profile's `ClockTime` 17.6 puts it near the horizon (rule item 3).
- The fallen panels have straight edges and the ribs stand alone in the holes; close up it is plainly low-poly.
- The statue alcoves glow from a flat card behind the figure; from the walkway it looks like a lit orange panel.
- Candles are white dots at any distance; the stands still read as quiet rather than furnished.
- The wall's fine detail (dentils, colonnettes, the frieze) is texture-sized on the far wall in the event shot.

### B. Twilight bloom (mana light, flower field)

Idea: the same room long abandoned, at night. Moonlight and stars through the dome, torches burning pale blue, the motif, the
centre circle, the seal and the dial glowing faintly with mana, a meadow of white and blue flowers over the stands and round
the centre floor, crystal clusters at the wall foot, blossom on the tree in the breach, lilies for candles.

Improved over today: everything in A, plus a mood of its own that fits her. She is the brightest, whitest thing in a blue
room, so she separates better than in A. The stands read as full (flowers) instead of empty.

Weak points:
- It changes the arena's hour and palette: the ochre reads grey-violet, so "ochre stone" holds only in the albedo (rule item 4).
- Her strike lighting dims the room to a dark blue-violet. B already sits near that, so the dim has less to change, and the
  lightning's deep violet glow has less colour contrast on a blue floor than on A's warm one. Not tested with the real effects.
- Flowers lie on the centre floor, where strike marks also land (flat, dark on pale stone). The lanes and walkway have none.
- The glowing inlays, lilies and crystals are unlit glow. The strike dim lowers `Lighting`, which does not dim glow (rule item 6).
- 86,293 triangles, 96% of my budget; flower heads are 24,080 of them, and close to the eye on lanes 6 and 7 they are blocky.
- Stars in the fresco, stars in the sky and motes together make the dome busy; from lane 7 it is close to too much.
- The torches read white rather than blue once exposed.

## My ranking

1. B for the picture: stronger mood, and she reads best in it. It needs two owner rulings (hour and palette, glow under the
   strike dim) and a check of the lightning on blue before it could be built.
2. A for safety: it is the approved concept with no new rule but the sun angle, 61% of the budget, and it beats today's
   build on every shot. Its event shot is good, not striking.

If the owner wants one build: A's lighting as the arena's rest state with B's meadow, crystals and glowing inlays is possible on
this geometry; that mix is not rendered.

## Passes made (what I saw and fixed)

1. First event shot: her light showed as a streak in the dust, the baked pool cards darkened the floor (black base under the
   glow), a sky gap ran round the dome's foot, motes were snow. Fixed all four.
2. The room was one brown. Ambient moved to violet with warm torches; the light from the open top was turned to fall toward
   the hero camera, so the pool and the ribs' shadows lie on the lanes in front of it and she is lit from behind.
3. The walkway's box-projected paving drew long parallel lines; replaced by polar flagstone courses with a border.
4. Dome holes left panels hanging and a comb of shards round the ring; holes now grow from the top down and shards are rarer.
5. Her light blew out her face; key and self-glow were cut by half, bloom reduced; pools behind the seal door's lamps removed.
6. Lane 7: a 3.4 stud balustrade and stand props hid the outer lane from its own camera. Added the lane-7 sight line to the
   checks and lowered the balustrade, candles, drums and rubble under it.
7. B: flower beds were flat green slabs with hard edges (now clumps cut by the image's alpha, smaller blooms, one 45 degree
   sector placed 8 times); the star map and the inlay glow were turned down so she stays the brightest thing.

## Rule items for the owner

1. Budget. The colosseum's limit is about 1,150 parts for a primitive build. A mesh build needs its own: proposed 90,000
   triangles, 220 placed pieces, 12 lights, 56 to 61 meshes and 17 or 18 drawn images, all delivered as per-boss late data.
2. Eight landmarks are new pieces inside the concept: two statue alcoves, a breach with a tree outside, windows, a tapestry, a
   seal door (the approved draft had a disc door; the game builds two identical doors), a star dial. Also new: the arcade in
   the recess band, the balustrade, votive candles or lilies, vines.
3. The light from the open top. Both renditions use a sun or moon about 70 degrees up from the seal door's side. `COLOSSEUM`
   has `ClockTime` 17.6 (proposed). Either change the profile's hour and latitude, or fake the pool with one spot light and a
   translucent shaft, or drop it. Phones without shadows get no pool at all. The pool crosses the lanes: check strike marks on it.
4. B's hour and palette (night, blue grade, pale blue torch flames) against "ochre stone" and the dusk profile.
5. No rubble inside the ring. Today's build has three piles there, up to 4.5 studs; the golem's spot and the strikes want the
   floor flat. The draft removes them.
6. Glow under the strike dim. The spec dims `Lighting` and "the arena's own torches" to 20%. Unlit glow (lamps, candles,
   windows, B's inlays, lilies and crystals) and baked pools do not follow `Lighting`; they need their own dim or stay lit.
7. The two limits of mine: the lane-7 sight line, and wall furniture out to 157.5 above 12 studs. Adopt or drop.
8. Her facing. I took her rest as facing Roblox -Z (`BossMage` rest has no turn), so the hero still is from the great doors'
   side. If the pose data turns her, the hero spot moves; the arena does not change.
9. Motes are already in the profile's particle list; flames would be particles. A ruling is needed on whether arena flames and
   motes obey the Effects toggle and Reduced Motion (they are scenery, not boss effects).
10. What the render has that Roblox does not: a true dust volume with shafts, soft bounce in the shade, bloom. In game the
    shafts would be translucent meshes or particles, and the shade will be flatter. Owner rule "Blender renders are the final
    look": expect a visible gap here.
11. Export work not done: face winding, hidden faces, UVs for the box-projected stone, collision (the deck only), and the
    renders use her 6-part model in the hover pose, not the jointed rig with its baked idle.

## Pass 2 (2026-11-29, after the blind review: "iterate, one short pass")

Review scores for pass 1, A / B: immersion 7 / 8, detail 6 / 7, readability 6 / 5, mood 7 / 8, improvement 8 / 7. Verdict: show
A first, B as the mood alternative, and render A's light with B's meadow as C. Pass-1 files are kept. Not reviewed again yet.

- Scripts: `tools/blender/arena/build_mage_arena_v3.py` (on top of the unchanged pass-1 build), `build_mage_arena_v3a.py`,
  `build_mage_arena_v3b.py`, `build_mage_arena_v3c.py`, and `build_mage_arena_v3_today.py`.
- Renders: `assets/arena_draft/redo_mage/MageArenaV3<A|B|C>_<shot>.jpg`, the same 11 shots: 33 files.
- Today, for a side-by-side: `Today_01_event_cam.jpg`, `Today_wide.jpg`, `Today_plan.jpg`. They are the approved draft shell with
  the in-game wall at 164, walkway and stands (`build_vault.py`'s plain shell of `build_colosseum.py`, both only imported), the
  game's event camera, and that draft's block stand-in for her at 8 x. It is the Blender twin of the game's build, not a Studio capture.
- The script's envelope checks still pass on all three.

### What changed, by review point

1. Rib shadows on the lanes. The sun or moon through the dome is gone. One spot from the open top lights a pool that ends at
   radius 62, inside the lane ring, so no shadow stripe and no pool edge crosses a lane. Ambient is raised to make up for it.
   Cost: the dome's holes no longer throw light, and the floor is more evenly lit than in pass 1.
2. Her light. A key spot from the front and above, a cool rim spot from behind and above, the old three small lights removed.
   The two torches behind her in the hero shot (pillars at 247.5 and 292.5 degrees) and their glow cards are halved.
3. The lower 40%. Lane courses have a worn tone per slab (about 0.89 to 1.08), soft dark slab edges and slow mottling, still
   with no decor and no props. The walkway's diamond border is at about a third of its pass-1 contrast.
4. From behind. The frieze and cornice still span the breach and the dome above it is whole, so the lower dome is dark all
   round; the windows glow at half strength. Her hair, tails and staff glow a little more than her body, and the staff head has
   a small glow and light.
5. Stands. A and C: 24 clusters of three iron lanterns, 1.3 to 1.9 studs high, each with a warm baked pool, instead of
   candles. B: no flowers inside radius 70, motes halved (200 to 100), no glowing stars in the lower 42% of the dome, lane and
   walkway stone 15% lighter.

C is A's light, stone and lanterns with B's flower beds and blooms on the stands and blossom on the tree; no crystals, no
glowing inlays, no flowers inside the ring.

| | A | B | C |
| --- | --- | --- | --- |
| Mesh triangles | 57,210 | 86,360 | 84,978 |
| Placed mesh pieces | 170 | 202 | 186 |
| Unique meshes | 57 | 61 | 59 |
| Real lights | 12, no sun | 12, no moon | 12, no sun |

The 12 lights: 8 pillar torches, the pool spot, her key, her rim, the staff light. All three are under 90,000 and 220.

### Honest read against the five points

- 1 and 3 are met in every event shot: no stripes, the pool stays on the centre floor, the lanes show slabs and tone only.
- 2: she is brighter than the wall behind her and the torches at her boots are quieter. The rim is fixed to the room's -Y
  side, so it is a rim from the hero half of the lap and a second key from the other half.
- 4: from behind she stands against dark dome in 04, 08 and 09; the staff glow is one bright point beside her. Her back is
  still a white block: that is the model.
- 5: weakest. Lanterns read as lanterns near the camera (03) and as specks with a faint warm pool across the room. A's stands
  are better than candle dots but still quiet in 01. C's flowers fill them more.
- Without the light through the dome, A lost some of its pass-1 drama; it is calmer and safer for strike marks.

### Ranking after pass 2

1. A: as the review asked, shown first. 2. C: A's safety with fuller stands, 49% more triangles. 3. B: the mood option;
its two rulings (hour and palette, glow under the strike dim) still stand.

### Rule items added or changed

12. Replaces item 3: no sun angle is needed now. The pool is one spot light (SpotLight in game) on the centre disc.
13. The staff glow, the hair and staff self-glow and the rim light are effects on the boss: do they obey the Effects toggle?
14. Twelve lights use the whole cap; four of them are hers. On phones the two spots' shadows can be off with no loss on the lanes.
15. The breach is now a hole under a standing cornice, not a gap into the dome.
