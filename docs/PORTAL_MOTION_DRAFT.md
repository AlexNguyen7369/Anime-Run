# Portal motion drafts (goal `blender-redo`, deliverable `br-portals`)

Status: **draft for the owner, 2026-11-29. Blender only. Nothing here is in the game, uploaded, or a rule.**
Owner's request (2026-11-29): "blender vfx and dynamic moving parts of portal physics. World Portal, Boss Gate, Race
Start, etc, shards should be dynamically moving and visually appealing apart from its static appeal."

Today every portal is static; the only thing that moves is the 14-bar scanning ring at Race Start. This draft adds
moving shards to three plaza landmarks. The approved gate meshes are not edited: the moving pieces are new and stand
round them.

## What to look at
Everything is under `assets/portal_draft/<portal>/`. Per rendition folder:

| File | What it shows |
|---|---|
| `loop*.mp4` | the loop, played twice (12 frames a second; `*_24fps.mp4` for the three recommended ones) |
| `strip*.jpg` | 8 frames of the loop in one picture (12 for the Boss Gate's change); the white tick grows with time |
| `still*.jpg` | one frame at 1280 x 720: does it look good frozen |
| `far*.jpg`, `far_strip*.jpg` | the view from 150 studs at Roblox's 70 degree field of view; the strip is the middle of that frame enlarged 2.5 times |
| `reduced_strip*.jpg` | the Reduced Motion variant over the same 8 seconds |
| `<portal>/static_*.jpg` | the approved gate alone, no moving piece |

Recommended set, quickest look: `world_portal/tidal/loop_24fps.mp4`, `boss_gate/gyre/clip_transition_24fps.mp4`
(then `loop_closed_24fps.mp4`, `loop_open_24fps.mp4`), `race_start/launch/loop_24fps.mp4`.

## How the motion is described ("portal physics" without physics)
No simulation. Every moving piece's place, turn, size and glow is a formula of the time alone, so a small client
script can replay it from the clock and it loops exactly. The formulas are in `tools/blender/portals/motion.py`
(plain Python, no Blender); the numbers are in the motion sheets `tools/blender/portals/motion/<portal>_<rendition>.json`.
Blender is keyed from the same sheet (after a round trip through JSON), so the renders and the sheets cannot differ.
`python3 tools/blender/portals/check_sheets.py` replays every sheet without Blender and prints counts, the loop seam
(0.0000 for all), the space swept and the top speed.

- **Fields** are the portal's "field": named values that repeat (a tide that tightens, holds and lets go with overshoot;
  a heartbeat; a lock-then-turn). Pieces do not move on their own whim: each has **gains** on those fields, so
  everything tightens, flares and springs back together, large pieces less and small pieces more.
- **Pieces** follow one of three paths: an orbit (centre, axis, radius, period, phase, plus sway, breathing, bob,
  tumble), a stream (from A to B once per period, with a helix and a fade at both ends), or fixed.
- **States** are 0 to 1 values the client eases itself: `near` (a player is close), `dormant` (the gate is locked).
- **Events** are curves of the seconds since something happened: the Boss Gate's `open`.
- **Emitters** are ordinary ParticleEmitters (rate, lifetime, speed, spread, texture); Blender shows small stand-ins.
- A piece that mixes stone and neon faces needs two MeshParts (one material each): counted as "parts" below.

Limits kept in every rendition: at most 40 moving pieces, simple low-triangle meshes, glow by neon and a few
emitters, no beam (they vanish past about 500 studs), no full-screen flash, the large pieces carry the far view.

## World Portal (shrine gatehouse, draft B)
Static look: `world_portal/static_open.jpg`, `static_locked.jpg`, `static_open_far.jpg`.

| Rendition | Pieces (parts) | Triangles | Emitters / particles | Verdict |
|---|---|---|---|---|
| `iris` Iris Arch | 24 (35) | 640 | 1 / 14 | good close, weak far |
| `stream` Tidal Stream | 27 (44) | 744 | 1 / 14 | rejected |
| `crown` Crown Orrery | 29 (47) | 928 | 1 / 14 | good far, plain close |
| `tidal` Tidal Crown | 28 (45) | 864 | 5 / 30 | **recommended** |

- **Iris Arch.** Eleven stone blades with a lit ridge stand in a horseshoe round the arch, tips to the rift, and a
  second row of ten small crystals outside them. They never go round (a full circle would pass through the floor
  and the walkway): a slow sway runs along the row one way and along the outer row the other way. Every 8 s the
  tide draws them in: each blade turns in its own plane like the leaf of a camera iris, the row tightens by a fifth,
  the ridges flare, then it springs back past rest and settles while a bright outline of the doorway is thrown out
  over the stone frame. Two faint outlines are drawn into the rift all the time. Weakness: at 150 studs only the
  glow pulse reads; between tides the motion is quiet.
- **Tidal Stream.** Shards spiral out of the rift down the approach on a widening cone, hang, and are pulled back
  in. Rejected: it reads as confetti in front of the door, it fills the place where players walk, it has no shape
  as a still, and from far it is a smudge. The first version with stone blocks was worse (it hid the rift).
- **Crown Orrery.** Three rings about the gatehouse's vertical axis, each tilted its own way so they cross: six
  slow stones with a crystal heart round the eaves (a turn in 48 s), eight upright crystals turning the other way
  (32 s), twelve quick chips low and wide. Seen from far the stones stick out past the roof's outline and pass
  behind the building, which is the strongest far read of the four. Weakness: close up the doorway itself does
  nothing new, and the chips add clutter for little.
- **Tidal Crown (recommended).** The iris's eleven blades for the close view, the crown's two crossing rings
  (six stones, eight crystals) for the far view, all on one tide; no chips, no outer row. Polish pass: the stones
  became faceted splinters with a crystal through them (the first were boxy), the rings tilt so their front side
  stays below the label's line of sight, four crystals leave a short trail of sparkles, the blades open when a
  player comes near (`clip_near.mp4`: they swing to lie along the arch and every ring widens), and a locked gate
  has its own quiet look (`clip_locked.mp4`: blades turned shut over the bars, glow low, no ripples, slow sheet).
  `clip_cyan.mp4` is the same motion in the World 1 return gate's colours at World 2's dusk.
  Still weak: the stones are grey on a dark facade, so close up they read less than the crystals.

## Boss Gate (stone ring, draft A)
Static look: `boss_gate/static_closed.jpg`, `static_open.jpg`, `static_closed_far.jpg`.
Each rendition has three clips: closed (loop), open (loop), transition (6 s, the change).

| Rendition | New pieces (parts) | Triangles | Emitters / particles | Verdict |
|---|---|---|---|---|
| `halo` Broken Halo | 26 (41) | 1,976 | 6 / 68 | alternative |
| `gyre` Thorn Gyre | 31 (51) | 688 | 8 / 74 | **recommended** |

Both also move 3 pieces cut from the open mesh the game already has (two door leaves, the fire). Of the new pieces,
9 flame tongues, the shock ring and the seam glow are shared.

- **Broken Halo.** Seven heavy fragments of a shattered outer ring hang in a fan in the gate's own plane, the two
  horns standing in its gaps, a broken shackle under each. Closed: held close, a slow sway, and on a heartbeat every
  4 s (two thumps) all of them drop 1.3 studs and recover while a crack in each glows dull red. Open: thrown a
  quarter further out, leaning, shivering, cracks lit, eight small stones flung furthest. Weakness: the fragments
  are bulky, they widen the landmark from 35 to 75 studs when open, they cover the horns' outline, and they are
  three times the triangles (the chains).
- **Thorn Gyre (recommended).** Twelve stone thorns with an ember vein turn in a tilted ring round the horns, about
  the vertical axis. Closed: one turn in 96 s, every thorn aimed down at the seal like a hung blade, the ring
  tightening a little on the heartbeat; eight small dark stones creep the other way close over the ring's crown;
  a line of dull red down the doors' meeting edge flares with each beat. Open: the thorns point outward in a
  sunburst a quarter wider, a turn in 8 s, veins lit, the small stones thrown low and wide and quick (a turn in
  5.3 s), nine tongues of flame licking in front of the fire on three different beats, embers rising.
  Polish pass: the second ring of small quick stones (parallax against the big slow thorns), ember trails behind
  four thorns, and smaller open radii for the sky loop's sake: it passes about 31 studs from the gate's centre, 30 up. At rest the
  open thorns reach about 28 studs out; at the blast's peak their tips reach about 33 for a moment, some 5 studs
  below the loop on that side. Computed, not seen in Studio.
- **The change (both renditions).** 0 to 1.05 s: everything is drawn in against the doors and trembles, the seam
  and the veins brighten. 1.2 s: the seal breaks: the closed mesh gives way to the open one, one ring of light is
  thrown out from the opening (to 2.9 times its size, gone in 0.75 s; it never fills the screen), a burst of 26
  sparks, the doors swing back over 0.8 s with a small overshoot, the fire grows from the sill, and the thorns are
  blown out past their open rest and ring down to it over about 1.5 s.
- **Rejected:** the two together ("Halo and Gyre", previewed, not kept): too heavy, the gate's own shape was lost.
  A turning ward wheel behind the gate: it is exactly the "added rim or back plate" the owner ruled out. Cubes for
  the halo's stones: they read as bricks.

## Race Start (torii and scanning ring)
Static look: `race_start/today/` (the gate as it is now, its 14-bar ring turning).

| Rendition | Pieces (parts) | Triangles | Emitters / particles | Verdict |
|---|---|---|---|---|
| `slipstream` Slipstream | 28 (28) | 620 | 1 / 8 | rejected as the main idea |
| `gyro` Starter Gyro | 26 (40) | 1,132 | 1 / 8 | good |
| `launch` Launch Gate | 40 (54) | 1,380 | 4 / 20 | **recommended** |

- **Slipstream.** Today's ring stays; ten arrowheads in an arch of lanes inside the opening, nine lying on the
  pad and road, and eight streaks of light through the gate's windows all pour along the running direction, gathering
  speed, surging every 4 s. Weakness: busy rather than striking, the arrows look like signs, a still frame of it
  is a scatter of yellow, and it does nothing to the ring.
- **Starter Gyro.** The 14-bar ring becomes three nested rings of arc shards (8 black lacquer, 6 vermilion, 5
  gold; the outer two with a gold inlay). Each ring's shards run round it, and each ring tumbles on its own
  diameter like a gyroscope. Every 4 s they lock flat into one eye for 1.4 s and brighten ("ready"), then let go:
  a thin ring of light, six darts fired through the eye up and out over the road ("go"), and the rings tumble
  through 1, -1 and 2 turns to lock again together. Locked, it is a clean target-like emblem in the opening, which
  is its still frame. It reads from 150 studs (`far_strip.jpg`).
- **Launch Gate (recommended).** The gyro, plus six floor arrows and eight streaks from the slipstream that are
  held back while the rings are locked and released on the "go". Polish pass: the streaks' lanes were moved into the
  gate's own windows (between the two beams, over the top beam, the opening's upper corners) so nothing crosses a
  beam or goes wider than the posts; the darts were made solid and fan upward; three of them leave a trail; the
  count was cut from 45 to 40. Weakness: the darts fly away from a viewer who stands in front, so from the spawn
  side the "go" is carried by the ring of light and the tumble more than by the darts; a streak can pass in front
  of a corner of the RACE START sign from a low side view.

## Reduced Motion (proposed)
One rule for all three, written in each sheet's `reduced` block and applied by `motion.reduced()`: every period is 4
times longer, no field moves anything (no tide, heartbeat, lock, flare or ripple), no sway, breathing or wobble, no
emitters, the flashing pieces (ripples, shock ring, flames, seam glow, darts, streaks) are absent, and `near` is
ignored. What is left is the still composition drifting slowly: World Portal top speed 1.2 studs/s, Boss Gate 8.2
(open) and Race Start 7.7 (floor arrows) against 13, 33 and 78 in full. The Boss Gate still changes state, as a
plain 0.55 s move with no charge, blast or ring. It would switch on `UiMotion.Reduced()` (the game's REDUCED EFFECTS
or the device's Reduced Motion), as the UI does.

## Against the yardstick (WORLD2_SPEC "Budget", per track: 14 emitters, 400 particles, 40 moving props, 30 Hz)
| Recommended | Pieces | MeshParts | Triangles | Emitters | Particles | Top speed |
|---|---|---|---|---|---|---|
| World Portal `tidal` | 28 | 45 | 864 | 5 | 30 | 13 studs/s |
| Boss Gate `gyre` | 31 (+3 from the open mesh) | 51 | 688 | 8 | 74 | 33 studs/s |
| Race Start `launch` | 40 | 54 | 1,380 | 4 | 20 | 78 studs/s |

Each is inside the per-track numbers on its own. All three together (a World 2 plaza, where the boss gate is on) are
99 pieces, 150 MeshParts, 17 emitters and 124 particles: over 40 pieces and 14 emitters if the plaza as a whole is
held to one track's budget.

## What the owner must decide before any in-game build
1. **The pick per portal**: Tidal Crown, Thorn Gyre, Launch Gate are the recommendations; any other rendition, or none.
2. **A budget rule for plaza landmarks.** None exists. Proposed: per landmark at most 40 moving pieces, 14 emitters,
   400 particles, moved 30 times a second, only within 300 studs of the camera (today's `BiomeAmbience` distance).
   Is that per landmark, or for the whole plaza (then the three must shrink to about a third each)?
3. **Two MeshParts per stone-and-neon piece**, or simpler one-material pieces (fewer parts, flatter look).
4. **Reduced Motion**: slow drift as above, or fully still (what the World 2 plaza rift does today, `ReducedStill`).
5. **Boss Gate closed look.** The rule says "the closed gate is the approved draft as it was (no added rim or back
   plate)". The mesh is untouched, but the gyre adds 12 thorns and 8 small stones floating over the closed gate and a
   glowing seam on the doors. Allowed? If not: closed stays bare and the thorns appear only at the change.
6. **Boss Gate change.** The swinging doors and growing fire need the open mesh uploaded again in parts (body, two
   leaves, fire). Without that the game keeps today's instant swap, hidden by the ring of light and the blast (cheaper,
   slightly worse). The gate opens per player (rebirth level), so each client times the change itself.
7. **Race Start ring.** Launch Gate replaces the 14-bar scanning ring of WORLD_REDESIGN_SPEC 4.1 (its values are
   "proposed") with 19 arc shards. The 4 s ready/go beat is decoration: tie it to nothing, or fire it when the local
   player's run starts?
8. **World Portal extras.** The locked gate in World 1 gets the quiet look, or nothing until it opens. The near
   reaction (34 studs, proposed). The two rings sweep about 46 x 44 studs in the air, 20 studs up and higher (the gate's
   own footprint limit is 35.7 x 30 on the ground): accepted? The label at 36.5 up: the rings' front side stays under
   about 29, to be checked in Studio from 80 to 150 studs.
9. **Uploads.** About 7 to 9 small meshes per portal and 3 or 4 drawn particle textures, under the asset ledger rules.

Not checked, and so open: nothing was run in Roblox Studio. Blender's bloom stands in for Roblox's and is stronger on
white; neon in daylight will be flatter in game. The renders use a plain floor and sky, not the real plaza, so no
neighbour (stall, altar, Track 1 wall, sky loop and its posts) was tested against the swept space; only the sky
loop's distance was computed, as above. The stand-in sparks are not real particles. The hub streams out during a race, so a build
would create the pieces on the client from the sheet.

## "Etc" candidates (noted, not drafted)
- **Summon altar.** A ring of shards over the stage on the same tide; on a roll it tightens and lets go in the
  result's rarity colour (after the result, so it shows no odds). The strongest next candidate.
- **World 2 plaza rift disc** (`PlazaAccents`, already tagged `BiomeSpin`): the tide sheet would fit it as it is.
- **Team altar.** Three small shards, one per team slot, lit when the slot is filled.

## Scripts
`tools/blender/portals/`: `motion.py` (the formulas), `stage.py` (Blender: build, key, render, strip, mp4, sheet),
`world_portal.py`, `boss_gate.py`, `race_start.py` (the renditions), `check_sheets.py`.
Run: `blender -b --factory-startup --python tools/blender/portals/<file>.py -- <rendition>... [--preview] [--smooth] [--static] [--sheets]`
(`boss_gate.py` also takes `closed`, `open`, `transition`). Frames go to `build/portal_draft` or `$PORTAL_TMP`.
No ffmpeg on the machine: the mp4s are written by Blender's own encoder. Existing scripts are imported, not changed.

## Pass 2 (2026-11-29, after a blind review of the strips: verdict "iterate")
New renditions beside the pass 1 ones (nothing was overwritten): `world_portal/tidal2`, `boss_gate/gyre2`,
`race_start/launch2`, each with the same files as before plus `*_24fps.mp4`; sheets `motion/*2.json`; `check_sheets.py`
passes (seam 0.0000, all inside the yardstick). The review also found that `halo` fails the closed-look rule (its slabs
read as an added rim): it stays in the folder as a rejected draft.

| Pass 2 | Pieces | MeshParts | Triangles | Emitters / particles | Top speed | Reduced top speed |
|---|---|---|---|---|---|---|
| World Portal `tidal2` | 26 | 41 | 1,048 | 5 / 35 | 27 studs/s | 1.9 |
| Boss Gate `gyre2` | 31 (+3 from the open mesh) | 51 | 688 | 8 / 74 | 33 | 2.0 |
| Race Start `launch2` | 38 | 52 | 1,348 | 4 / 20 | 41 | 7.7 |

1. **World Portal blades looked hostile, like the boss's thorns.** They are now nine violet crystal leaves with a
   rounded tip, a lit ridge over about 60% of each face, and no stone anywhere on this gate (the ring's slabs are
   crystal too). Stone and ember belong to the Boss Gate only. Seen: reads as a ring of petals round the arch, clearly
   a different thing from the thorns. The two-tone ridge gives each leaf a slightly striped centre.
2. **The main motion vanished at 150 studs.** Leaves 1.6 times wider (5.8 studs) and thicker, ridge glow raised, tide
   35% instead of 20%. Seen in `tidal2/far_strip.jpg`: the leaf ring now registers at 150 studs and its tightening is
   visible; it is still small at that distance (the whole gate is 17% of the screen's height).
3. **The blades sat still between tides.** Loop and tide are 5 s (were 8), and every leaf turns 6 degrees to and fro
   and slides along the row as a wave that runs round the arch every 2.5 s. Seen: no two strip frames are the same,
   though between tides the difference is a gentle one, as asked, not a second event.
4. **launch's streaks left the frame with no target.** In `launch2` six streaks, twice as thick, start at the eye of
   the rings and come out toward the plaza 15 to 19 degrees above level. Honest result: close up they are now loud
   and legible, but they still cross and leave the frame, pass in front of the sign, and at 150 studs are a small
   flicker beside the rings. They also now travel **against** the running direction (darts and floor arrows still go
   with it), which muddles "go". **Recommendation changed to `gyro`** (same still, 12 fewer pieces than `launch2`):
   the lock, flash and tumble carry the idea alone.
5. **Boss Gate closed look.** `gyre2`'s closed gate is bare: the approved closed draft as it was, plus only the
   seam glow beating on the doors. The thorns and small stones do not exist until the change; at the break they are
   thrown out of the opening, growing as they fly, to the same open ring. Honest note: from the front the seam glow
   is almost hidden by the seal and chains, so `gyre2` closed is in effect still. The floating-thorn closed look is
   kept as the owner's **alternative**: `boss_gate/gyre` (its open state and change are otherwise the same).
   Reduced Motion for `gyre2` turns the open rings 16 times slower: 2.0 studs/s at most (was 8.2).

Recommendations after pass 2: **`tidal2`, `gyre2` (alternative closed look: `gyre`), `gyro`.** Decision 5 in the list
above becomes "bare closed gate (drafted default) or floating thorns (`gyre`)"; decision 7 is unchanged for `gyro`.
Still not run in Studio.

## Pass 3 (2026-11-29, after the second blind review)
Picks after review 2: `tidal2` with fixes, `gyro` for Race Start (`launch2` dropped), `gyre2`'s bare closed gate as the
default with `gyre`'s floating thorns as the owner's alternative. Pass 3 adds `world_portal/tidal3` and
`boss_gate/gyre3` (same files as before, `*_24fps.mp4`, sheets `motion/*3.json`); `check_sheets.py` passes.

| Pass 3 | Pieces | MeshParts | Triangles | Emitters / particles | Top speed | Reduced top speed |
|---|---|---|---|---|---|---|
| World Portal `tidal3` | 24 | 37 | 968 | 5 / 35 | 20 studs/s | 1.9 |
| Boss Gate `gyre3` | 31 (+4 from existing meshes) | 51 | 688 | 10 / 90 | 0.6 closed, 33 open | 2.0 |

1. **`tidal3`: seven leaves, one solid glow, no leaf over the rift.** Seven leaves instead of nine, set further out
   (radius 16.4, was 13.6) and in front of the eave, so the doors, pillars and lanterns show between them. Each ridge
   is one colour (the two-tone stripes are gone). The tide is capped: 8% inward with the iris turn and a 12% shrink;
   a replay of the sheet over the whole loop, near state included, finds the leaf outline never closer than 0.22
   studs to the rift's outline. Honest cost: with the tide capped the tightening is smaller at 150 studs than in
   `tidal2` (the glow pulse and the bright wave carry it), and the two top leaves stand in front of the roof's edge,
   where the ring's slabs also pass, so the roof corners are busy.
2. **`gyre3` change: the charge-in is back.** From 0.1 to 1.0 s the twelve thorns and eight stones push out of the
   doors' seam as a tight upright cluster in front of the seal, growing from nothing and trembling; at 1.2 s the seal
   breaks and they are blown out to the open ring. Nothing appears from nowhere (`strip_transition.jpg`, fourth and
   fifth frames).
3. **`gyre3` closed: motion with no added structure.** The gate's own seal and chains shudder on a soft heartbeat
   (0.14 studs toward the viewer and a 0.8 degree twist; 0.6 studs/s at the seal's centre, about 2 at the chain
   ends) and a small ember wisp rises from each horn tip (2 emitters, 8 particles each). Reduced Motion: no shudder, no
   wisps. Honest result: inside that speed cap the closed gate still reads as almost still in a strip; the wisps are
   a few red specks above the horns. It is alive in the video, not in a still. Louder closed motion means either a
   faster shudder or the `gyre` alternative.
   **Needs the owner's ruling:** the seal and chains are part of the approved closed mesh. Moving them changes no
   shape, but it is motion on a gate ruled "as it was", and it needs the closed mesh uploaded in two parts (body; seal
   and chains). Without the ruling, closed stays `gyre2` (bare, seam glow only) plus, if allowed, the wisps.

Recommendations after pass 3: **`tidal3`, `gyre3` (fallback `gyre2`; alternative closed look `gyre`), `gyro`.**
Still not run in Studio.
