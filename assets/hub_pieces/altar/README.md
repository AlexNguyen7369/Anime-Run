# Summon altar court (Sakura Dojo Hub, both worlds)

Rules: design doc 4.43 "Sakura Dojo Hub" item 5, WORLD_REDESIGN_SPEC 4.5 "Summon altar court". All sizes are **proposed**.
Owner review 2026-11-30 ("everything else looks fine to me, approved"): the court is widened to about 104 across (tri budget
about 13,500 per world, proposed); the rings go round the whole altar; World 2 collars purple, World 1 red; the banners stay on
the rim; the altar's **locked look is scrapped**: the court always shows the open altar.

Builders (renders only, no export, no upload):
- `tools/blender/hub/altar/build_altar_court.py -- w1|w2 [hero top section scale before turntable]` and `-- w1|w2 report`
- `tools/blender/hub/altar/altar_motion.py -- w1|w2 [tide orrery surge] [--preview]` and `-- w1|w2 sheets`

The approved altars stand at the centre **unchanged**, built by `tools/blender/plaza/draft_altar.py`'s own functions
(imported, never edited): World 1 AltarGreatLotus (66.2 x 43.2, 9,652 tris), World 2 AltarTwinRoof (67.1 x 39.8, 7,468
tris), on the court floor 4 studs below the plaza. The white figure is a plain stand-in for the Mythic model.

## Static renders (`W1_*` World 1, `W2_*` World 2 Rift Shrine dusk)
`*_court_hero` (3/4 from the plaza side), `*_court_top`, `*_court_section` / `*_court_section_stairs` (cut, brown = ground,
5-stud capsules), `*_court_scale`, `*_court_before_after` (same camera), `*_court_turntable` (4 angles).

## Sizes (studs; origin = court centre at plaza level)
| Part | Size |
|---|---|
| Court floor (paved disc, ring paving, gold inlays) | 98 across (r 49 to the wall), 4 below the plaza |
| Coping / plaza edge | 104 across; low red railing (2.6) on it at r 51, open over the stairs |
| Terrace ring (stone and gold, 2 steps of 0.6) | r 40 to 49 |
| Retaining wall | 2.8 above the terrace, gold band, coping 0.3 proud |
| Stairs (spawn side) | 50 wide (owner 2026-11-30, the layout's width; was 36), 8 steps (0.5 rise, 1.4 run), gold nosing, cheek walls with lanterns down to the paved disc; crystal planters at x +-32.5 |
| Whole footprint (with banners and planters) | 105.7 x 110.5 |
| Kitsune x2 (generic white foxes, red collars W1 / purple W2) | about 11.3 tall with plinth (6.3 across) |
| Banners x8 on the rim / lanterns x11 / sakura trees x2 / crystal planters x2 | 17 / 6.7 / about 17 / crystals up to about 9 |
| Rune circles | front r 6, sides r 4.5; World 1 also a double ring r 21-22.7 round the lotus base |
| Ring A / Ring B, World 1 | r 30 at 28 over the court floor (tilt 9 deg) / r 27 at 34.5 (tilt 13 deg) |
| Ring A / Ring B, World 2 | r 35 at 49 / r 31 at 56 (above the pagoda roofs, round the fan) |

Draft triangles of the court (all additions incl. rings and runes, before export): World 1 11,555, World 2 11,363; exported totals below.
Palette: 28 body colours + 6 glow per world.

## Motion drafts (owner 2026-11-30: "dynamic frame shots and motion animation of the summon altar")
Same method as the portal motion (design doc 4.48, `docs/PORTAL_MOTION_SPEC.md`): closed-form, every moving piece's place,
turn, size and glow a formula of the clock (`tools/blender/portals/motion.py` and `stage.py`, imported, never edited); the
renders are keyed from the sheets after a JSON round trip. Sheets: `tools/blender/hub/altar/motion/altar_<w1|w2>_<key>.json`.
Renders: `assets/hub_pieces/altar/motion/<w1|w2>/<key>/`: `strip.jpg` (10 frames over one loop, time-labelled),
`loop.mp4` (one loop, 1280 x 720, 30 fps, Eevee, plaza-side hero camera), `far.jpg` (from the spawn, about 128 studs,
70 deg); `surge/reduced_strip.jpg` (Reduced Motion "slow drift", same seconds).

| Candidate | Idea | Loop | New moving pieces W1 / W2 | Cut from altar mesh W1 / W2 | Emitters / particles | Tris added W1 / W2 | Top speed W1 / W2 (centres; rims) | Reduced |
|---|---|---|---|---|---|---|---|---|
| `tide` Lotus Tide / Rift Tide | calm: one breath every 5 s; petals (W2 the fan) breathe, rings drift and bob, runes glow, 6 motes circle, petals rise | 10 s | 12 / 11 | 13 / 11 | 4 / 42 | 2,822 / 2,618 | 5.2 / 6.4; 4.9 | 25 / 22 pieces, 1.6 studs/s |
| `orrery` Blossom Orrery | lively: rings precess, 4 blossoms and 4 orbs ride them, a 12-petal helix climbs round the Mythic, runes spin on a 2 s beat | 8 s | 26 / 25 | 13 / 11 | 5 / 31 | 2,986 / 2,782 | 24.1 / 27.9; 6.1 | 19 / 16 pieces, 1.5 |
| `surge` **Summon Surge** (recommended) | grand: every 5 s the court draws in and rises (rings level and lift, motes tighten, petals close), 9 spirits climb from the runes, then a flare and a spring past rest | 10 s | 23 / 22 | 13 / 11 | 5 / 74 | 3,218 / 3,014 | 15.5 / 17.1; 4.9 | 27 / 24 pieces, 1.6 |

All loops seam 0.0000 (a ring may come back turned by a whole knob step: its sheet's `sym`). With the motion pieces the
court totals at most 12,849 (W1 surge) / 12,645 (W2 surge) tris, under 13,500.

- **Cut pieces, approved mesh not edited**: draft_altar's builder calls are wrapped at run time (nothing in the file
  changes) to note which faces each petal call makes. World 1: the 13 tall back-row and crown petals each turn about
  their own root. World 2: the fan's 11 pleats fan about its hinge. In the game this needs the altar mesh uploaded again
  in parts (body without those petals or pleats, plus each one), as for the Boss Gate's leaves; the geometry stays the
  approved one. Without that split the candidates still work, minus the breathing (0 pieces from the mesh).
- **Emitters** (game ParticleEmitters; off under REDUCED EFFECTS, as design doc 4.48): `PetalStream` (rising round the
  Mythic), `RuneSparkle1..3`, `CrystalGlintL/R` (orrery), `SurgeBurst` (surge, only during the 1.5 s flare).
- **Reduced Motion**: periods x4, no breath, beat, surge, wobble or emitter; the spirits (surge), the helix petals and
  ring riders (orrery) hidden; at most 1.6 studs/s.
- **Proposed altar budget** (in the spirit of the portal budget, 81 pieces / 16 emitters for three landmarks): one
  altar court at most **30 new moving pieces**, **16 pieces cut from the altar mesh** (counted apart), **6 emitters**,
  **150 particles**; moved only within 300 studs of the camera. Surge uses 23 / 13 / 5 / 74 (W1).
- **Summon moment** (not drafted, proposed for later): a 2 s one-shot on a summon: the surge's draw-in at once, the rings
  flatten and spin one fast turn, a single ring of light along the floor, `SurgeBurst` doubled.

## Owner picks (2026-11-30, "yes approved all")
Summon Surge in both worlds; the altar mesh re-uploaded in parts (W1 13 petals, W2 11 fan pleats, shapes unchanged); the
altar budget above; Reduced Motion as drafted; REDUCED EFFECTS turns the emitters off and the pieces keep moving.

## Summon moment (draft for approval): `altar_<w>_summon.json`, `motion/<w>/summon/`
A 2 s one-shot keyed by seconds since the summon, laid over the surge loop (the same pieces, plus `SummonRing` and the
`SummonBurst` emitter). Curves: `draw` (0-0.5-1.7 s: rings lift 2 studs and half-flatten, motes tighten and rise, petals or
pleats close), `ease` (slow 1-stud lift and glow swell), `spinA` (rings one extra whole turn, 0.15-1.7 s), `flash`
(0.45-1.25 s glow flare; gates the burst), `kick` (spring past rest from 0.6 s), `shock` / `shockA` (a floor ring of light
from r 20 to r 45, gone by 1.35 s). Every curve is back to 0 (or a whole turn) by 2 s, so it starts at any surge phase and
hands back: checked over 20 phases, 0.0000 before and 0.0007 after 2 s.
Reduced Motion: only `ease` stays (no draw, spin, flash, kick, ring or burst): 1.9 studs/s at most. REDUCED EFFECTS: emitters
(including `SummonBurst`) off. Counts: 24 new pieces W1 / 23 W2, 13 / 11 cut, 6 emitters, 134 particles (budget 30 / 16 / 6 / 150).
Files: `strip.jpg` (10 frames over the 2 s), `clip.mp4` (4 s: 1 s loop, the moment, 1 s loop; summon fired at loop time
3.3 s), `far_peak.jpg` (from the spawn at 0.62 s), `reduced_strip.jpg`.

## Export (no upload): `altar_motion.py -- w1|w2 export [--check]`
Through `tools/blender/plaza/piece_export.py`'s own `run()` (imported, not edited; only its `OUT` is pointed elsewhere) into
`build/hub/pieces/altar_<w>/`: set `altar_<w>_split` (`AltarGreatLotusBody` + `AltarGreatLotusPetal01..13`, or
`AltarTwinRoofBody` + `AltarTwinRoofPleat01..11`, each about its root) and set `altar_<w>_court` (`CourtBody`,
`CourtDressing`, `CourtRingA/B`, rune meshes, orb meshes, `CourtRuneFlat` for the summon ring). Manifest:
`export_manifest_<w>.json` (sheet piece -> mesh, pivot relative to the court origin in Roblox axes, hinge axis for cut pieces,
moving/cut flags, tris, parts, hash; Fx locators and emitters with notes). The exporter's "clear / loop post / floor edge"
line is for the old plaza and means nothing here.

"Trim to fit" (owner 2026-11-30): the exported court must stay within 13,500 triangles per world, back-face copies included.
The court's underside is closed by an underground skirt and bottom (below the plaza, never seen), the banner cloth is a closed
slab with every face pointing out, the planters' gold rims are closed rings, the railing has 30 bays without post caps, the
foxes' bodies are a little coarser: back-face copies fell from 1,236 faces to 46 (+ the flat rune decals). Exported triangles:

| | World 1 | World 2 |
|---|---|---|
| CourtBody + CourtDressing | 3,818 + 5,288 | 3,818 + 5,288 |
| Motion meshes, one each (rings 970/968 + 1,024, runes 316 + 316, halo 312 W1, orbs 36 + 36, summon ring 256) | 3,266 | 2,952 |
| **Total, one per mesh** | **12,372** | **12,058** |
| **Total, every instance** (3 runes, 8 motes, 9 spirits) | **13,228** | **12,914** |

Exporter checks (`--check`, 2026-11-30): every piece passed run()'s asserts and the GLB round trip; render diff at most
0.03 of 255; back faces seen 0.00-0.07 % for the court and the bodies. The World 2 fan pleats, checked alone, show 0.1-3.1 %
(the approved fan is two thin layers open at the pleat edges; in place the neighbours cover it, and the shapes stay
unchanged by rule).

## Open questions for the owner
None open (summon moment approved 2026-11-30).
