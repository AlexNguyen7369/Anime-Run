# Plaza portal motion (owner 2026-11-29, design doc 4.48)

Owner 2026-11-29, approval page https://claude.ai/artifact/CaPY2cgKpvXSxBTGN5P5ss: "portals: tidal3, gyro, gyre3 / closed
gyre2; ... budgets yes"; follow-ups the same day: Reduced Motion "Slow drift", Boss Gate change "Swinging doors", portal
emitters "follow the toggle". Drafts and renders: `docs/PORTAL_MOTION_DRAFT.md`, `assets/portal_draft/`. Display only: no
prompt, lock rule, destination, boss rule or reward changes. Lines marked (owner 2026-11-29) are fixed; every period, radius,
rate and size taken from the sheets is the artist's number and **proposed** (tuned in Studio).

## Sources (owner 2026-11-29)
- Motion sheets, `tools/blender/portals/motion/`: `world_portal_tidal3.json` (World Portal), `race_start_gyro.json` (Race
  Start), `boss_gate_gyre3.json` (Boss Gate open and the change), `boss_gate_gyre2.json` (Boss Gate closed).
- Formulas: `tools/blender/portals/motion.py` (`field()`, `curve()`, `pose()`, `particle()`, `reduced()`); check:
  `python3 tools/blender/portals/check_sheets.py` (counts, loop seam 0.0000, swept space, top speed). The renders are keyed
  from the same sheets.
- Sheet frame: portal-local studs, x right, y back (front -y), z up; Roblox = (x, z, -y).

## Rules (owner 2026-11-29)
- **Closed-form motion, no physics**: each moving piece's place, turn, size, glow and alpha is a formula of the clock, of
  eased states (`near`, `dormant`) and, for the Boss Gate, of the seconds since it opened. The client replays the sheet; the
  loops repeat exactly; the server decides nothing about it. The pieces are built on the client (the hub streams out during a
  race).
- **The approved gate meshes are not edited**; the moving pieces are new and stand round them. The one exception is the Boss
  Gate's open mesh, uploaded again in parts (body, two door leaves, fire) so the doors swing and the fire grows.
- **Plaza effect budget** (fixed): all three landmarks together at most **81 moving pieces** and **16 particle emitters**.
  Pieces cut from the existing gate meshes count apart. The picks use 81 pieces and 14 emitters (table below).
  **Proposed**, not ruled: per landmark at most 40 moving pieces, 14 emitters and 400 particles; moved 30 times a second;
  moved only within 300 studs of the camera (today's `BiomeAmbience` distance); no Beam (they vanish past about 500 studs).
- **Reduced Motion** ("Slow drift"): with Roblox Reduced Motion on, the client plays each sheet's `reduced` block: the still
  composition drifting slowly, no piece faster than about 2 studs/s; no pulse, flash, ripple, tide, heartbeat, lock, dart,
  flame, ember or emitter; the `near` state is ignored. The Boss Gate still changes state, as a plain short move.
- **REDUCED EFFECTS** ("follow the toggle"): the game's Effects setting (`ReduceEffects`) turns every portal emitter off;
  the moving pieces stay.

## Budget (counts from the sheets)

| Landmark | Sheet | Moving pieces | From existing meshes | MeshParts | Triangles | Emitters | Particles | Top speed | Reduced top speed |
|---|---|---|---|---|---|---|---|---|---|
| World Portal | `tidal3` | 24 | 0 | 37 | 968 | 5 | 35 | 19.8 studs/s | 1.9 |
| Race Start | `gyro` | 26 | 0 | 40 | 1,132 | 1 | 8 | 34.1 | 0.9 |
| Boss Gate | `gyre3` open and change, `gyre2` closed | 31 | 3 (two leaves, fire) | 51 | 688 | 8 | 74 | 32.8 open, 0 closed | 2.0 |
| **Plaza** | | **81** (cap 81) | 3 | 128 | 2,788 | **14** (cap 16) | 117 | | |

A stone-and-neon piece is two MeshParts, one material each (the MeshPart column assumes that, **proposed**). The `gyre3`
sheet's own count is 10 emitters and 4 existing pieces: its 2 horn wisps and its moving seal and chains belong to its closed
look, which is not used.

## World Portal: `tidal3` "Tidal Crown"
- Pieces (**proposed** values): 7 violet crystal leaves (`Leaf`) on an arch of radius 16.4 round the rift, each with one lit
  ridge; a ring of 6 crystal slabs (`Slab`, radius 22.5, one turn in 30 s) and a ring of 8 upright crystals (`Crystal`,
  radius 21.0, one turn in 20 s the other way, each spinning once in 5 s), tilted so they cross over the roof; 2 inner
  doorway outlines (`RippleIn`) and one thrown-out outline (`RippleOut`). No stone and no ember: those are the Boss Gate's.
- Motion: loop 5 s. A tide every 5 s draws everything in (leaves 8% inward with a 12% shrink and an iris turn of up to 50
  degrees), the ridges flare, then it lets go past rest and settles. A wave runs round the arch every 2.5 s (each leaf turns
  6 degrees to and fro and slides along the row); the bright outline is thrown out over the stone frame on the wave. No leaf
  outline comes closer than 0.22 studs to the rift's outline over the whole loop, `near` included.
- States: `near` (a player within 34 studs of the doorway, eased over 0.9 s): the leaves swing open along the arch and every
  ring widens. Locked (owner 2026-11-30, "Full motion, locked tint"; replaces the drafted `dormant`, the Reduced sheet with
  no emitters): a locked portal plays the full `tidal3` loop and its emitters, with the gate's existing locked look on top
  (dimmer rift, lock sign), so World 1 still sees moving shards; the sheet's `dormant` state is not used. Reduced Motion and
  REDUCED EFFECTS apply as for an open portal.
- Emitters: `RiftMotes` (6 a second, 2.5 s life) and 4 `CrownGlint` trails on crystals (4 a second, 1.25 s).
- Swept space: x -22.9 to 22.6, y -21.7 to 21.7, z 5.0 to 34.6.
- Reduced: periods 4 times longer, no tide, wave or wobble, the 3 outlines hidden, no emitters: 21 pieces, 1.9 studs/s.

## Race Start: `gyro` "Starter Gyro"
Replaces the 14-bar RACE START scanning ring of WORLD_REDESIGN_SPEC 4.1 (owner 2026-11-29).
- Pieces (**proposed** values): three nested rings of arc shards in the torii's opening: 8 black lacquer (`Outer`, radius
  8.6, a turn in 16 s), 6 vermilion (`Middle`, 6.6, 12 s the other way), 5 gold (`Inner`, 4.7, 10 s); the outer two with a
  gold inlay; 6 darts (`Dart`, a stream once per 4 s, spinning once a second); one ring of light (`GoRing`).
- Motion: loop 8 s, beat 4 s. Each ring's shards run round it while the ring tumbles on its own diameter. Every 4 s the rings
  lock flat into one eye for about 1.4 s and brighten ("ready"), then let go ("go"): the ring of light, the six darts fired
  through the eye up and out over the road, and a tumble of 1, -1 and 2 turns back to the lock.
- Emitter: `PadSparks` (8 a second, 1.0 s life) on the pad.
- Swept space: x -12.4 to 12.3, y -8.5 to 21.5, z 0.1 to 28.0.
- Reduced: the three rings stay flat in the gate's plane and turn slowly in it; no tumble, lock, darts, ring of light or
  emitter: 19 pieces, 0.9 studs/s.

## Boss Gate: `gyre3` "Thorn Gyre", closed as `gyre2`
- Closed (owner 2026-11-29, "closed gyre2"): bare, the approved closed draft "as it was" (WORLD_REDESIGN_SPEC 4.2): the
  closed mesh untouched and unmoved, no thorn, stone, rim or plate added. Only `gyre2`'s seam glow (`SeamGlow`) beats on the
  doors' meeting edge on a heartbeat (every 4 s, two thumps, **proposed**). The thorns and small stones do not exist yet.
  `gyre3`'s closed shudder of the seal and chains and its horn wisps are not used.
- The change (owner 2026-11-29, `gyre3` and "Swinging doors"; times **proposed**, seconds since the gate's open attribute
  turns true; each client times it itself, since the gate opens per player): 0 to 1.05 s the charge: from 0.1 to 1.0 s the 12
  thorns and 8 small stones push out of the doors' seam as a tight upright cluster in front of the seal, growing from nothing
  and trembling, while the seam brightens. 1.2 s the seal breaks: the closed mesh gives way to the open one; one ring of light
  (`ShockRing`) is thrown out to 2.9 times its size and is gone in 0.75 s (it never fills the screen); a burst of 26 sparks
  (`SealBurst`); the two door leaves swing back over 0.8 s with a small overshoot; the fire grows from the sill (to 1.65 s);
  the thorns are blown out past their open rest and ring down to it over about 1.5 s. Nothing appears from nowhere.
- Uploads (owner 2026-11-29): the open mesh again in parts: body, `LeafL`, `LeafR`, `FireSheet`, so the doors swing and the
  fire grows.
- Open (**proposed** values): the 12 stone thorns with an ember vein point outward in a tilted sunburst round the horns, one
  turn in 8 s; the 8 small stones low, wide and quick (one turn in 5.3 s); 9 flame tongues in front of the fire on three beats
  (1, 1.33 and 2 s); embers rising; ember trails behind 4 thorns. At rest the thorns reach about 28 studs from the gate's
  centre, about 33 at the burst's peak; the sky loop passes about 31 studs from the centre, 30 up (computed, not checked in
  Studio). Swept space: x -27.1 to 27.1, y -26.8 to 26.8, z 0 to 39.
- Emitters, open only: `Embers` (12 a second), `BrazierL`, `BrazierR` (4 each), 4 `ThornEmbers` (5 each), and `SealBurst`
  (26, at the break).
- Reduced: closed and open keep their rest shapes and drift (the open rings 16 times slower, 2.0 studs/s at most); no charge,
  emerge, tremble, kick or ring; seam glow and flames hidden; no emitters; the change is a plain 0.55 s cross-move: 20 pieces.

## Far read (draft renders, 150 studs, field of view 70; not checked in Studio)
- World Portal: the glow pulse and the bright wave carry the motion; the leaf ring registers but is small (the gate is about
  17% of the screen's height); the tide's tightening is smaller than in `tidal2`.
- Race Start: the locked emblem and the tumble both read.
- Boss Gate: the change reads; the dark open thorns read weakly.
- Blender's bloom is stronger than Roblox's, and the renders use a plain floor and sky, not the real plaza.
