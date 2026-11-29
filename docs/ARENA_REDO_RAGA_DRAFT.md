# Big Raga's sky arena: Blender remodel drafts (br-arena-raga, 2026-11-29)

Goal `blender-redo`, deliverable `br-arena-raga`. Drafts and renders only. Nothing here is uploaded, built in game or a rule:
the owner picks from the renders first. No rule, test, `src/` file, other doc or existing script was changed.

- Scripts (all new): `tools/blender/arena/build_raga_arena_v2.py` (shared build), `build_raga_arena_v2a.py`,
  `build_raga_arena_v2b.py` (one per rendition), `build_raga_arena_v2_model.py` (run once: builds the approved boss with
  `tools/blender/build_boss_event.py` `boss_raga()` into `build/arena/boss_raga_for_arena.blend`; its atlas output is
  redirected to `build/`, so no tracked asset is rewritten).
- Run: `blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v2a.py -- [--fast] [--save] [shot name part ...]`
  (about 10 s per shot at 1280x720, EEVEE, 48 samples).
- Renders: `assets/arena_draft/redo_raga/RagaArenaV2<A|B>_<shot>.jpg` (rendered PNG, stored JPEG quality 88): 19 files.
  Counts: printed as `BUDGET` and `TRIS` lines, and `build/arena/raga_arena_v2<a|b>_report.json` (not tracked).
- What it replaces: the present sky arena, `src/client/BossArenaView.client.luau` from `tools/blender/arena/build_arena.py`
  (about 1,650 primitive parts: ring, 6 arches, 12 colonnade bays, dais, cloud slabs and about 180 puffs). No render of that
  draft is in the repo; the comparison below is against that script and builder.

## A rule conflict to settle first

The task brief asked for Phase 2 as "dim, blood-red tone". The rules say the opposite: design doc 4.37 and
`BOSS_EVENT_SPEC.md` "Phase 2": "the atmosphere stays darkish for the rest of Phase 2, with no red tint (owner 2026-11-06,
replaces blood red)". I did not choose: `02_event_p2` shows the rule (darkish, no red), and
`02b_event_p2_blood_red_NOT_THE_RULE` shows the retired red tone for comparison only. The owner decides.

## What is fixed, and what every rendition keeps (asserted by the script on each run)

Concept (design doc 4.37): a separate circular sky arena, "clouds, heaven and Olympus style", white marble and gold, the boss
huge in the middle on a dais, a cloud sea below.

| Item | Value | Source |
| --- | --- | --- |
| Ring | inner radius 550, width 80, 7 lanes (lane centres 555.7 to 624.3), about 3,700 studs a lap | spec "Arena", `BossArenaConfig` |
| Dais | radius 190, top 50 under the deck, flat | spec "Arena" |
| Boss | the approved model, 561 x 0.75 = 421 to the head top, 603 with the wheel; 1.25 x in Phase 2 (754), feet on the dais | spec "Arena", "Phase 2" |
| Rise | from under the track, through the dais, 1.5 s | spec row 1:00, `BossRaga:Step` |
| Event camera | yaw 75 inward, pitch 26 up, 40 studs from the runner's torso, eye at least 6 over the deck, vertical FOV 100, locked | spec "Arena" Camera, `RunnerView` |
| Phase 2 tone | darkish, no red tint; a client grade (-0.08 after the scream, proposed) | spec "Phase 2" |

Measured in the draft: wheel top 603.4, feet 0.0 on the dais; the boss at rest reaches r 298. The eye stands at r 590.6 on
lane 1, 624.8 on lane 4 and 659.1 on lane 7 (outside the track on lanes 5 to 7).

Envelope the script enforces (the last three are my limits, not rules):

- Nothing on the lane band: no mesh vertex between 0.25 and 60 studs over r 550 to 630. Lane lines and inlays are flat.
- Camera zone, r 630 to 668: nothing between 1.5 and 60 studs. The eye passes here on lanes 5 to 7.
- His sweep: nothing solid inside r 536 above the dais top. Arm plus sword at the Phase 2 size reach about r 531 (my estimate
  from the model: 6.5 units x 65.3 x 1.25), so the whole hole is his. Clouds and mist are effects and may fill it below the
  deck's level.
- The dais top stays flat: the seal is an inlay at most 0.15 high.

What the camera really shows (worked out before composing, and it drove the design): it looks across the lanes at the boss,
not along the track. The lower 30% of the frame is the lane band. The kerb hides the dais top and his feet from lanes 4 to 7.
The outer terrace next to the player is behind the camera. Visible: the far three quarters of the ring, the sky, and the
track ahead entering at the right edge from about 200 studs on. So the backdrop behind him is sky and cloud, the landmarks
must be very large to read at 1,100 to 1,400 studs, and nothing near the player's own side of the ring is ever seen.

## Shots (per rendition, same cameras)

| File suffix | View |
| --- | --- |
| `01_event_p1` | The locked event camera on lane 4, Phase 1: the picture players see for the whole fight |
| `02_event_p2` | Same camera, Phase 2 as the rule has it: boss 1.25 x, darkish, no red |
| `02b_event_p2_blood_red_NOT_THE_RULE` | Same, with the retired blood-red tone, for the owner's comparison only |
| `03_event_lane1`, `04_event_lane7` | Same camera on the inner and outer lane |
| `05_event_half_lap` | Same camera half a lap on (his back) |
| `06_wide` | Wide establishing view from above |
| `07_dais_rise` | Close on the dais, the boss half risen through it |
| `08_plan` | Top-down plan: lane band tinted and ruled, dais, sweep and camera zone ringed, landmarks named |
| `09_event_arch_passing` | A only: the event camera 3 degrees before an arch, the worst case of an arch crossing the boss |

Runners are block stand-ins at 5.75 studs: the local team of 3 in a line and two other teams ahead. No HUD is drawn; the HP
bar covers the top of the frame in game.

## Shared by both renditions

- Eight landmarks, one every 45 degrees, each on its own bastion outside r 730 and 170 to 400 studs tall, so a half lap never
  repeats: Great Temple (0), Sun Gate (45, two obelisks holding a gold ring), Heaven's Gate (90, a 300-stud arch), Round
  Temple (135, gold dome), Beacon Tower (180), Hanging Garden (225, the only green), Great Rings (270, an armillary of four
  gold rings that echoes his wheel) and Colossal Columns (315, broken, one top floating).
- Between them: 16 colonnade bays (9 columns each, gold cornice, a brazier at each end) at r 694, and 8 arch positions.
- Deck: quiet marble slab courses on the lanes, matt gold lane lines, and a flat low-contrast threshold band (darker marble,
  not gold) across the lanes on each landmark's axis. Inner kerb 2.5 high as built, with a gold line and studs.
- Outer edge, changed: the present 5-stud rail and 3-stud plinth stand in the eye's path and hide the outer lanes' runners
  from their own camera (my first lane 7 render showed a wall where the team should be). Here the outer kerb is 1.2 high, the
  camera zone is level with the deck, and the terrace steps up to 3 at r 668.
- The hole: a cloud lake round the dais (90 puffs, all under the deck's level, lower near the dais), so he stands in cloud and
  rises out of it. Dais: flat gold and glowing seal, pilastered drum, 8 spouts pouring cloud, a rock keel with hanging shards.
- Rise: a ring of mist on the dais, the seal brightening, a faint light shaft. All three are effects.
- Sky scenery: 9 floating islands (small temples, gold-leaf trees) at 1,150 to 1,900 studs, cloud peaks close behind the
  terrace placed between the landmark axes so no landmark loses its sky, low cumulus towers, small clouds adrift, a horizon
  bank, a cloud sea that fades to the horizon colour.
- Hull: banded marble over a rock keel, ribs, bastions with hanging keels.

## Renditions

Triangles are counted as the game would get them: one mesh per material class (palette, gold, lane textures, neon). The deck is
one ring in the draft and counted as 8 sectors. Flames, cloud falls, mist and the light shaft are effects, counted apart.
Clouds are counted as puffs (sphere-mesh parts, as the present arena's).

| | A Olympus noon | B Last light |
| --- | --- | --- |
| Mesh triangles | 84,902 | 82,598 |
| Placed pieces | 146 | 146 |
| Unique meshes | 22 | 22 |
| Largest mesh | 14,112 (the deck, before its 8 sectors) | same |
| Effects (not meshes in game) | 2,870 tris in 27 pieces | 2,958 tris in 35 pieces |
| Cloud puffs | 545 | 545 |
| Real point lights (plus the sun) | 0 | 12, pooled |
| Standing fires (glow only) | 96 | 112 |
| Boss | 7,840 tris, 18 parts (unchanged) | same |

Budget I propose, and the script fails above it: 100,000 mesh triangles, 200 placed pieces, 580 cloud puffs, 12 real point
lights. Reasoning: the present arena is about 1,650 parts, so 146 meshes is far fewer draw items; the 16 bays are a third of
the triangles (27,776) and are one mesh instanced; nothing else is on screen in the event but the boss and the teams. The
weak number is the puffs: 545 against about 180 today. They are the cheapest thing to cut (the lake and the peaks carry the
picture; the sea puffs and far towers can thin out). Not tested on a phone.

### A. Olympus noon (faithful upgrade)

Idea: the approved look in clear high daylight, every part of it detailed, with the arches over the lanes kept.

- Light: sun at 52 degrees from behind the camera's left, deep blue zenith so his pale body and gold wheel stand against
  dark sky, pale horizon, a 22-degree halo round the sun (seen in the half-lap shot).
- Arches: 8 full arches over all 7 lanes. The outer pylon moved out to r 690, past the camera zone (today it stands in the
  eye's path on lanes 6 and 7). The inner 16 x 26 pylon became a 4 x 5 pier in the kerb line.
- Improved over the present arena: 8 landmarks instead of none, 16 bays instead of 12, a detailed dais and hull, the cloud
  lake, islands, a real sky; the outer lanes can see their own team.

Weak points:
- `09_event_arch_passing`: even slimmed, the pier is a white bar about 22 px wide beside him and the rib crosses the top of
  the frame, 8 times a lap (every 0.6 s at 800 studs/s). That is the cost of keeping the arches.
- Arch ribs and tall landmarks on the sun side throw soft shadow lines across the lanes.
- White marble, white cloud and a pale grey boss under noon light read clean but a little toy-like; the least mood of the two.
- The top right of `01` is busy where a near arch, the Great Rings and an island overlap.

### B. Last light (sunset, open sky over the lanes)

Idea: the same Olympus at sunset. Nothing crosses the lanes: each arch is replaced by a beacon pylon on the terrace with a gold
crescent and a fire on top. The arena lights itself: windows glow, orbs and the seal glow, every brazier burns.

- Light: sun 8.5 degrees up, placed so that in the hero shot it sits in Heaven's Gate; sky from orange through rose and
  violet to indigo with a few stars high up; warm light on one side of him, violet shade on the other.
- 12 real point lights, capped at the 60-stud reach a PointLight has, moved to the 12 fires nearest the camera before each
  shot (a client-side pool). The other 100 fires only glow.
- Improved over the present arena: all of A's, plus a mood the present arena does not have and a view of him that no arch
  ever cuts.

Weak points:
- The low sun lays long shadows across the lanes: lit and shaded bands of moderate contrast. Softer than my first pass, not gone.
- In `01` his front is in shade; he reads by outline and by the warm edge, less by surface detail. `05` (half lap) has him
  fully sunlit and is the strongest still.
- It changes the arena's time of day (rule item 3). The sun stands still, so one side of the lap is always the bright side.
- Phase 2's darker grade on top of dusk leaves him a dark figure (`02`); the fires and the seal carry that frame.

### Weak in both

- His size in the frame is set by the fixed camera, ring and scale: about a third of the frame's height. The arena cannot
  change it. His feet and the dais are hidden by the kerb from lanes 4 to 7.
- The lower 30% is plain lane paving. That is deliberate, but it is not exciting; only the threshold bands break it.
- Clouds are faceted puffs with a soft edge glow. They read as cloud in the event shot and as lumps in the wide shot.
- Rim light: Roblox has one sun and a PointLight reaches 60 studs, so a 421-stud boss cannot have a real rim light. I used
  none. He is separated by sky colour (A) and by the low sun (B). A glow card behind him would be a boss effect and a rule.
- Landmarks are block-built: they read at 1,200 studs, less so close up.

## Passes

1. First build. Weak: he stood in shade against a mid-blue sky; the hero spot sat under an arch; clouds read as snowballs;
   B's sky had a hard seam and B was burnt out by fire lights with no reach limit; the rise shot was buried in cloud.
2. Sun moved and sky deepened; soft-edged clouds, low towers and a horizon bank; fire lights capped to 60 studs; cloud peaks
   between the landmark axes; islands lifted into the sky band; lane thresholds; a milder Phase 2 grade; higher rise camera
   with the seal lit.
3. The lane 7 render showed the 5-stud rail hiding the team: outer kerb lowered, camera zone flattened. Matt lane lines (B's
   glints), clouds adrift, the arch pier slimmed and an honest arch-passing shot, hero spot moved to bring a threshold into
   the foreground and, in B, the sun into the gate. Budget limits tightened to the measured counts.

## My ranking

1. B. The stronger picture in every event shot, and the only one where nothing ever crosses the boss.
2. A. Closest to the approved daylight look and the safest read of the boss's surface, but flatter, and the arches cost a bar
   across him 8 times a lap.

A mix is possible and not rendered: B's open lanes and pylons under A's daylight.

## Rule items for the owner

1. Phase 2 tone: the rule says no red tint; the brief asked for blood red. Both are rendered. Keep the rule or change it.
2. Arches over the lanes: keep them slim (A) or remove them for pylons (B).
3. Time of day: the arena zone's lighting profile is daylight today. B needs a sunset profile; World 2's raised arena (y 2,340)
   would take the same one.
4. Outer rail: lower it from 5 to 1.2 and level the camera zone (r 630 to 668, nothing over 1.5 studs). Adopt as a rule or
   keep the present rail.
5. His sweep: nothing solid inside r 536 above the dais top. The r 531 reach is my estimate; measure it from the baked moves.
6. Cloud lake in the hole and mist, seal glow and light shaft on the rise: new effects. Do they obey the Effects toggle and
   Reduced Motion? The lake is scenery; the rise effects are boss effects.
7. Threshold bands on the lanes: flat, darker marble, on each landmark's axis. Big Raga has the Dodge bar and no floor
   telegraphs, but the lanes are shared ground: accept or drop.
8. Budget: a mesh build needs its own limits in place of the part count: 100,000 triangles, 200 pieces, 580 puffs, 12 lights
   proposed.
9. Uploads and join size: 22 meshes and 3 small drawn images (2 lane courses, terrace paving) plus a sky. They load as Big
   Raga's late data (design doc 7 "Join size"), never at join.
10. Shadows: tall landmarks shade the lanes. Either accept it or turn `CastShadow` off on landmark meshes.
11. New pieces inside the concept: 8 landmarks, 9 far islands, 16 bays (12 today), 8 arch positions (6 today), the beacon
    pylons, banners (deep blue with a gold disc).
12. Fires: flames as particles, at most 12 pooled PointLights (B), and a ruling on whether scenery fires obey the Effects toggle.
13. Far scenery in game: islands, peaks and towers stand 1,150 to 6,000 studs out. Small parts are culled at that range and
    Beams vanish past about 500 studs, so they must be few large meshes and the cloud falls must be meshes, not Beams.
14. What the render has that Roblox does not: soft ambient shading in corners, the air's distance fade as a true volume, and
    bloom on the glows. Expect a flatter picture in game.
15. Export work not done: face winding, hidden-face removal, UVs, collision (deck only), the boss's facing against the
    landmark layout (I set his front toward 258 degrees; the game fixes it).
