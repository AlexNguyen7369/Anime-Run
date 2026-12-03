# Summon altar court MOTION drafts (owner 2026-11-30: "i still want the dynamic frame shots and motion animation of the summon
# altar. (like what was done for the world portal and boss gate)"). Renders and motion sheets only: no export, no upload.
#
# Same method as the plaza portal motion (design doc 4.48, docs/PORTAL_MOTION_SPEC.md): closed-form motion, every moving
# piece's place, turn, size and glow a formula of the clock (tools/blender/portals/motion.py, imported, never edited);
# stage.py (imported, never edited) builds and keys the pieces from the sheet after a JSON round trip, so the renders and the
# sheets cannot differ. Sheets: tools/blender/hub/altar/motion/altar_<world>_<key>.json. Renders:
# assets/hub_pieces/altar/motion/<world>/<key>/.
#
# Sheet frame = the court frame of build_altar_court.py: studs, origin at the court centre at plaza level, x right, y back
# (front -y = the spawn side), z up. Roblox = (x, z, -y) about the court's place.
# Extra sheet keys (not in motion.py): a piece's "sym" (its mesh looks the same after 1/sym of a turn about its spin axis;
# the seam check allows that), "from_mesh" (cut out of the approved altar mesh: counted apart, as the Boss Gate's leaves).
#
#   blender -b --factory-startup -P tools/blender/hub/altar/altar_motion.py -- w1|w2 [tide orrery surge] [--preview] [--reduced]
#   blender -b --factory-startup -P tools/blender/hub/altar/altar_motion.py -- w1|w2 sheets      (sheets and counts only)
#   blender -b --factory-startup -P tools/blender/hub/altar/altar_motion.py -- w1|w2 summon-sheet (the summon sheet only)
import json
import math
import os
import shutil
import subprocess
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
for p in (HERE, os.path.join(REPO, "tools", "blender", "portals"), os.path.join(REPO, "tools", "blender", "plaza")):
	sys.path.insert(0, p)
import build_altar_court as bac  # noqa: E402
import build_plaza as bp  # noqa: E402
import draft_altar as da  # noqa: E402  (never edited)
import motion  # noqa: E402  (never edited)
import stage  # noqa: E402  (never edited)

OUTM = os.path.join(REPO, "assets", "hub_pieces", "altar", "motion")
stage.SHEETS = os.path.join(HERE, "motion")
TMP = os.path.join(REPO, "build", "altar_motion")
FPS = 30
tau, cos, sin, rad = math.tau, math.cos, math.sin, math.radians
FZ = bac.FLOOR_Z

# --- per world ------------------------------------------------------------------------------------------------------------
WORLD = {
	"w1": {
		"spot": (0.0, 0.0, 19.05 + FZ),
		"rings": [("A", 30.0, (0, 2.0, 28.0), (9, 0, 0)), ("B", 27.0, (0, 2.0, 34.5), (0, -13, 0))],
		"motes": (8.0, -8.0),  # radius, height below the Mythic spot: inside the lotus crown, over the seed pod
		"stream": (5.5, 7.5),  # petal helix radius (inside the crown)
		"fx": {"fxRune": ("#E83CC8", 2.4), "fxRuneSoft": ("#FF9BE6", 1.8), "fxRing": ("#FFD27A", 1.8), "fxMote": ("#FFE6A8", 2.6), "fxPetal": ("#FF9CCB", 1.4), "fxSpark": ("#FF9BE6", 3.0), "fxGlint": ("#DFF4FF", 3.0)},
	},
	"w2": {
		"spot": (0.0, -0.8, 21.05 + FZ),
		"rings": [("A", 35.0, (0, 3.0, 41.0), (7, 0, 0)), ("B", 31.0, (0, 3.0, 48.0), (0, -10, 0))],
		"motes": (10.0, -6.0),
		"stream": (6.0, 11.0),
		"fx": {"fxRune": ("#3CE6FF", 2.6), "fxRuneSoft": ("#B07CFF", 2.2), "fxRing": ("#9FF0FF", 2.0), "fxMote": ("#BFF6FF", 2.6), "fxPetal": ("#FF9CD8", 1.4), "fxSpark": ("#7FF0FF", 3.0), "fxGlint": ("#C8FBFF", 3.0)},
	},
}
RUNES = [(0.0, -26.5, 6.0), (-26.0, -22.0, 4.5), (26.0, -22.0, 4.5)]  # as build_altar_court.court()
RENAME = {"Runes": "fxRune", "RunesSoft": "fxRuneSoft", "RingLight": "fxRing"}

# --- pieces cut from the approved altar mesh, without editing it ------------------------------------------------------------
CUTS = {}  # src -> [(faces [(points, material)], pivot, info)]


def altar_parts(world):
	"""The approved altar (open look) built by draft_altar's own function. Its builder methods are wrapped for the call only
	(nothing in the file changes) to note which faces each petal call made, so single petals / fan pleats can move.
	Returns the altar meshes with the cut faces taken out, and fills CUTS."""
	key = bac.ALTAR[world][0]
	rec = []
	lotus0, petal0 = da.M.lotus, da.M.petal

	def lotus(self, ang, base_r, length, width, lean, curl, z, *a, **k):
		n0 = len(self.f)
		lotus0(self, ang, base_r, length, width, lean, curl, z, *a, **k)
		rec.append(("lotus", self.name, n0, len(self.f), ang, base_r, z, length))

	def petal(self, *a, **k):
		petal0(self, *a, **k)
		rec.append(("petal", self.name, len(self.f)))

	da.M.lotus, da.M.petal = lotus, petal
	try:
		parts, spot, size, info = da.CONCEPTS[key](False)
	finally:
		da.M.lotus, da.M.petal = lotus0, petal0
	by = {p.name: p for p in parts}
	cuts, src = [], None
	if world == "w1":
		src = by["B_Petals"]
		for r in rec:  # the tall back rows and the crown (length 25 and over); the low splayed petals stay still
			if r[0] == "lotus" and r[1] == "B_Petals" and r[7] >= 25:
				_, _, n0, n1, ang, base_r, z, L = r
				pivot = (base_r * cos(ang), base_r * sin(ang), z + FZ)
				cuts.append((range(n0, n1), pivot, {"axis": (-sin(ang), cos(ang), 0.0), "ang": ang, "length": L}))
	else:
		src = by["A_Body"]
		start = [r[2] for r in rec if r[0] == "petal" and r[1] == "A_Body"][-1]  # the fan's pleats follow the dais petals
		n, per = 11, 18
		for k in range(n):
			rg = range(start + per * k, start + per * (k + 1))
			ys = [src.v[i].y for f in rg for i in src.f[f]]
			assert 16.3 <= min(ys) and max(ys) <= 17.95, ("fan pleat faces not where expected", k, min(ys), max(ys))
			am = 30 + 120 * (k + 0.5) / n
			cuts.append((rg, (0.0, 16.4, 19.0 + FZ), {"axis": (0.0, 1.0, 0.0), "am": am}))
	drop = set()
	CUTS[world] = []
	for rg, pivot, inf in cuts:
		faces = [([src.v[i] + Vector((0, 0, FZ)) - Vector(pivot) for i in src.f[f]], src.mats[src.fm[f]]) for f in rg]
		CUTS[world].append((faces, pivot, inf))
		drop.update(rg)
	keep = da.M(src.name, False)
	for idx, (f, fm) in enumerate(zip(src.f, src.fm)):
		if idx in drop:
			continue
		keep.face([src.v[i] for i in f], src.mats[fm])  # da.M maps nothing while unlocked
	out = [keep if p is src else p for p in parts]
	return [p for p in out if p.f]


def _copy(m, c):
	for f, fm in zip(c.f, c.fm):
		name = c.mats[fm]
		m.face([c.v[i] for i in f], RENAME.get(name, name))


def k_cut(m, s, rng, mats, world, index):
	for pts, mat in CUTS[world][index][0]:
		m.face(pts, mat)


def k_ring(m, s, rng, mats, r, style):
	c = bac.C("ring")
	bac.orbit_ring(c, r, style)
	_copy(m, c)


def k_rune(m, s, rng, mats, r, halo=False, flat=False):
	c = bac.C("rune")
	if flat:  # a plain band of light, 1.2 wide
		bac.ring_sector(c, r - 1.2, r, 0, 0, 64, (mats[0],), slot=False)
	elif halo:
		bac.ring_sector(c, 21.0, 21.6, 0, 0, 36, ("Runes",), slot=False)
		bac.ring_sector(c, 22.4, 22.65, 0, 0, 36, ("RunesSoft",), slot=False)
		for k in range(12):  # small strokes between the two rings, so the turn shows
			a = k / 12 * tau
			c.face([(21.75 * cos(a - 0.02), 21.75 * sin(a - 0.02), 0), (22.25 * cos(a), 22.25 * sin(a), 0), (21.75 * cos(a + 0.02), 21.75 * sin(a + 0.02), 0)], "RunesSoft")
	else:
		bac.rune_circle(c, 0, 0, r, z=0.0)
	_copy(m, c)


def k_orb(m, s, rng, mats, r=0.5):
	c = bac.C("orb")
	c.gem((0, 0, 0), r, r * 2.6, mats[0], 6)
	c.orb((0, 0, 0), r * 0.62, mats[0], 6, 3)
	_copy(m, c)


def k_petal(m, s, rng, mats, L=1.4):
	"""A sakura petal, two-sided, long axis +z, notched tip."""
	w = L * 0.36
	pts = [(0, 0, -L / 2), (w, 0, -L * 0.05), (w * 0.7, 0, L * 0.38), (0.08, 0, L / 2 - 0.12), (0, 0, L * 0.38), (-0.08, 0, L / 2 - 0.12), (-w * 0.7, 0, L * 0.38), (-w, 0, -L * 0.05)]
	m.face(pts, mats[0])
	m.face(pts[::-1], mats[-1])


def k_blossom(m, s, rng, mats, R=1.3):
	"""A five-petal sakura blossom, facing local +z (the orbit's path), with a gold heart."""
	for k in range(5):
		a = k / 5 * tau
		c = (R * 0.55 * cos(a), R * 0.55 * sin(a))
		p = [(0, 0, 0), (c[0] + R * 0.42 * cos(a - 1.0), c[1] + R * 0.42 * sin(a - 1.0), 0.15), (R * cos(a), R * sin(a), 0.3), (c[0] + R * 0.42 * cos(a + 1.0), c[1] + R * 0.42 * sin(a + 1.0), 0.15)]
		m.face(p, mats[0])
		m.face(p[::-1], mats[0])
	m.face([(0.3 * cos(k / 5 * tau), 0.3 * sin(k / 5 * tau), 0.32) for k in range(5)], "ct_gold")


stage.KINDS.update({"altar_cut": k_cut, "court_ring": k_ring, "court_rune": k_rune, "court_orb": k_orb, "court_petal": k_petal, "court_blossom": k_blossom})


# --- piece makers ----------------------------------------------------------------------------------------------------------
def mesh(kind, mats=(), **args):
	return {"kind": kind, "size": [1, 1, 1], "seed": 1, "mats": list(mats), "args": args}


def ring_pieces(world, spins, gimbal=None, gains=None, tilt_gains=None):
	out = []
	for (style, r, c, tilt), period in zip(WORLD[world]["rings"], spins):
		p = {"name": "Ring" + style, "mesh": mesh("court_ring", r=r, style=style), "path": "fixed", "centre": list(c), "axis": [0, 0, 1], "tilt": list(tilt), "spin": {"axis": [0, 0, 1], "period": period}, "sym": 6 if style == "A" else 4}
		if gimbal:
			p["gimbal"] = {"axis": [0, 0, 1], "period": gimbal[style]}
		if gains:
			p["gains"] = gains[style]
		if tilt_gains:
			p["tilt_gains"] = tilt_gains[style]
		out.append(p)
	return out


def rune_pieces(world, period, glow=0.7, gains=None):
	out = []
	for i, (x, y, r) in enumerate(RUNES):
		out.append({"name": "Rune%d" % (i + 1), "mesh": mesh("court_rune", r=r), "path": "fixed", "centre": [x, y, FZ + 0.06], "axis": [0, 0, 1], "spin": {"axis": [0, 0, 1], "period": period * (-1 if i % 2 else 1)}, "glow": glow, "gains": gains or {}, "sym": 6})
	if world == "w1":
		out.append({"name": "RuneHalo", "mesh": mesh("court_rune", r=21, halo=True), "path": "fixed", "centre": [0, 0, FZ + 0.06], "axis": [0, 0, 1], "spin": {"axis": [0, 0, 1], "period": -period * 3}, "glow": glow, "gains": gains or {}, "sym": 12})
	return out


def cut_pieces(world, wobble=None, tilt_by=None):
	"""wobble: (amp deg, period, phase_by_angle). tilt_by: (field, deg): a lean on a field."""
	out = []
	for i, (_, pivot, inf) in enumerate(CUTS[world]):
		if world == "w1":
			amp_k, phase = 1.0, (inf["ang"] / tau) % 1.0
		else:  # pleats fan out about the fan's hinge: the outer pleats most
			amp_k, phase = -(inf["am"] - 90) / 60, 0.0
		p = {"name": ("Petal%02d" if world == "w1" else "Pleat%02d") % (i + 1), "mesh": mesh("altar_cut", world=world, index=i), "path": "fixed", "centre": list(pivot), "axis": [0, 0, 1], "from_mesh": True}
		if wobble:
			amp, per, by_angle = wobble
			p["wobble"] = {"axis": list(inf["axis"]), "amp": round(amp * amp_k, 3), "period": per, "phase": phase if by_angle else 0.0}
		if tilt_by:
			p["tilt_gains"] = [{"by": tilt_by[0], "axis": list(inf["axis"]), "deg": round(tilt_by[1] * amp_k, 3)}]
		out.append(p)
	return out


def mote_pieces(world, n, period, gains=None, r_scale=1.0):
	sx, sy, sz = WORLD[world]["spot"]
	r, dz = WORLD[world]["motes"]
	return [{"name": "Mote%d" % (k + 1), "mesh": mesh("court_orb", ("fxMote",), r=0.45), "path": "orbit", "centre": [sx, sy, sz + dz], "axis": [0, 0, 1], "ref": [1, 0, 0], "radius": r * r_scale, "period": period, "phase": k / n, "bob": {"amp": 1.0, "period": period / 2, "phase": k / n}, "face": "path", "gains": gains or {}} for k in range(n)]


def petal_emitter(world, rate=8, life=4.0):
	sx, sy, sz = WORLD[world]["spot"]
	r0, r1 = WORLD[world]["stream"]
	return {"name": "PetalStream", "at": [sx, sy, sz - 9], "box": [r1 * 1.6, r1 * 1.6, 1], "dir": [0, 0, 1], "spread": 18, "speed": 7.0, "lifetime": life, "rate": rate, "size": 0.55, "accel": [0, 0, -0.6], "mat": "fxPetal", "texture": "sakura petal, pink, spinning", "reduced": "off"}


def sparkle_emitters(rate=2, life=3.0):
	return [{"name": "RuneSparkle%d" % (i + 1), "at": [x, y, FZ + 0.3], "box": [r * 1.4, r * 1.4, 0.2], "dir": [0, 0, 1], "spread": 10, "speed": 1.6, "lifetime": life, "rate": rate, "size": 0.3, "mat": "fxSpark", "texture": "soft four-point glint in the rune colour", "reduced": "off"} for i, (x, y, r) in enumerate(RUNES)]


def glint_emitters():
	return [{"name": "CrystalGlint" + t, "at": [s * 32.5, -55.0, 7.2], "box": [3, 3, 3], "dir": [0, 0, 1], "spread": 60, "speed": 0.4, "lifetime": 1.2, "rate": 2, "size": 0.4, "mat": "fxGlint", "texture": "four-point star glint", "reduced": "off"} for s, t in ((-1, "L"), (1, "R"))]


def base(world, key, title, idea, loop):
	return {"portal": "altar_" + world, "rendition": key, "title": title, "idea": idea, "loop": loop, "fields": {}, "states": {}, "pieces": [], "emitters": [], "beams": [], "reduced": {"slow": 4.0, "hide": []}}


# --- the three candidates --------------------------------------------------------------------------------------------------
def tide(world):
	"""Calm: everything breathes on one slow breath (5 s); the rings drift round, the runes glow with the breath."""
	s = base(world, "tide", "Lotus Tide" if world == "w1" else "Rift Tide", "calm: one slow breath every 5 s; petals (or the fan) breathe, rings drift and bob, runes glow with it, motes circle, petals rise", 10.0)
	s["fields"] = {"breath": {"shape": "sine", "period": 5.0}, "glowp": {"shape": "sine", "period": 5.0, "phase": 0.2}}
	s["pieces"] = (
		ring_pieces(world, (60.0, -40.0), gains={"A": {"breath": {"axial": 0.9, "glow": 0.6}}, "B": {"breath": {"axial": -0.7, "glow": 0.6}}})
		+ rune_pieces(world, 10.0, 0.6, {"glowp": {"glow": 1.0}})
		+ cut_pieces(world, wobble=(2.5 if world == "w1" else 3.0, 5.0, world == "w1"))
		+ mote_pieces(world, 6, 10.0, {"breath": {"glow": 0.8}})
	)
	s["emitters"] = [petal_emitter(world, 6)] + sparkle_emitters(2)
	return s


def orrery(world):
	"""Lively: the rings precess like an orrery's, blossoms and orbs ride round them, a helix of petals climbs round the
	Mythic, the runes spin and beat on a 2 s pulse."""
	s = base(world, "orrery", "Blossom Orrery", "lively: rings precess with blossoms and orbs riding them, a helix of petals climbs round the Mythic, runes spin on a 2 s beat", 8.0)
	s["fields"] = {"beat": {"shape": "beat", "period": 2.0, "width": 0.07, "hits": [[0.0, 1.0], [0.18, 0.5]]}}
	s["pieces"] = ring_pieces(world, (48.0, -32.0), gimbal={"A": 8.0, "B": -8.0}, gains={"A": {"beat": {"glow": 0.7}}, "B": {"beat": {"glow": 0.7}}})
	# riders go against their ring's precession: about one turn in 8 s in the world
	for (style, r, c, tilt), per, kind in zip(WORLD[world]["rings"], (-4.0, 4.0), ("court_blossom", "court_orb")):
		q = motion.qaxis((1, 0, 0), rad(tilt[0]))
		q = motion.qmul(q, motion.qaxis((0, 1, 0), rad(tilt[1])))
		normal = motion.qrot(q, (0, 0, 1))
		ref = motion.qrot(q, (1, 0, 0))
		for k in range(4):
			s["pieces"].append({"name": "%s%s%d" % ("Blossom" if kind == "court_blossom" else "Orb", style, k + 1), "mesh": mesh(kind, ("fxPetal",) if kind == "court_blossom" else ("fxMote",), **({} if kind == "court_blossom" else {"r": 0.8})), "path": "orbit", "centre": list(c), "axis": [round(x, 5) for x in normal], "ref": [round(x, 5) for x in ref], "radius": r, "period": per, "phase": k / 4 + (0.125 if style == "B" else 0), "face": "path", "spin": {"axis": [0, 0, 1], "period": 2.0}, "gimbal": {"axis": [0, 0, 1], "period": 8.0 if style == "A" else -8.0}, "gains": {"beat": {"scale": 0.35, "glow": 0.8}}})
	sx, sy, sz = WORLD[world]["spot"]
	r0, r1 = WORLD[world]["stream"]
	for k in range(12):
		s["pieces"].append({"name": "StreamPetal%02d" % (k + 1), "mesh": mesh("court_petal", ("fxPetal",)), "path": "stream", "from": [sx, sy, sz - 9], "to": [sx, sy, sz + 20], "period": 4.0, "phase": k / 12, "helix": {"r0": r0, "r1": r1, "turns": 1.25, "phase": (k % 3) / 3}, "fade": [0.12, 0.2], "face": "path", "wobble": {"axis": [0, 1, 0], "amp": 40, "period": 1.0, "phase": k / 12}, "scale": 1.3})
	s["pieces"] += rune_pieces(world, 8.0, 0.7, {"beat": {"glow": 1.6, "scale": 0.06}})
	s["pieces"] += cut_pieces(world, wobble=(4.0 if world == "w1" else 4.0, 4.0, world == "w1"))
	s["emitters"] = sparkle_emitters(3) + glint_emitters()
	s["reduced"]["hide"] = [p["name"] for p in s["pieces"] if p["name"].startswith(("StreamPetal", "BlossomA", "OrbB"))]
	return s


def surge(world):
	"""Grand: a summoning surge every 5 s. Everything draws in and rises (the rings level and lift, the motes tighten round
	the Mythic, the petals close a little), spirits climb from the runes, then it lets go with a flare and a spring past rest."""
	s = base(world, "surge", "Summon Surge", "grand: every 5 s the court draws in and rises (rings level and lift, motes tighten, petals close), spirits climb from the runes, then it lets go with a flare", 10.0)
	s["fields"] = {
		"surge": {"shape": "inhale", "period": 5.0, "rise": 0.25, "full": 0.5, "release": 0.62, "damp": 3.0, "freq": 1.5},
		"flare": {"shape": "window", "period": 5.0, "a": 0.6, "b": 0.86, "e": 0.07},
	}
	s["pieces"] = ring_pieces(
		world,
		(60.0, -40.0),
		gains={"A": {"surge": {"axial": 4.0, "scale": -0.06, "glow": 1.2}, "flare": {"glow": 1.0}}, "B": {"surge": {"axial": 3.0, "scale": -0.07, "glow": 1.2}, "flare": {"glow": 1.0}}},
		tilt_gains={"A": [{"by": "surge", "axis": [1, 0, 0], "deg": -WORLD[world]["rings"][0][3][0]}], "B": [{"by": "surge", "axis": [0, 1, 0], "deg": -WORLD[world]["rings"][1][3][1]}]},
	)
	s["pieces"] += rune_pieces(world, 10.0, 0.7, {"surge": {"glow": 1.4, "scale": 0.12}, "flare": {"glow": 1.2}})
	s["pieces"] += cut_pieces(world, wobble=(1.2, 5.0, world == "w1"), tilt_by=("surge", -5.0 if world == "w1" else 4.0))
	s["pieces"] += mote_pieces(world, 8, 10.0, {"surge": {"radius": -0.3, "axial": 3.0, "glow": 1.2}, "flare": {"scale": 0.5}})
	for i, (x, y, r) in enumerate(RUNES):  # spirits climbing from each rune circle
		for k in range(3):
			s["pieces"].append({"name": "Spirit%d%d" % (i + 1, k + 1), "mesh": mesh("court_orb", ("fxRuneSoft",), r=0.6), "path": "stream", "from": [x, y, FZ + 0.5], "to": [x, y, FZ + 18.0], "period": 2.5, "phase": k / 3, "ease": 0.8, "helix": {"r0": r * 0.55, "r1": r * 0.2, "turns": 0.75, "phase": k / 3}, "fade": [0.15, 0.3], "face": "path", "gains": {"surge": {"scale": 0.5, "glow": 1.0}}})
	sx, sy, sz = WORLD[world]["spot"]
	s["emitters"] = [petal_emitter(world, 8), *sparkle_emitters(2), {"name": "SurgeBurst", "at": [sx, sy, sz], "box": [6, 6, 10], "dir": [0, 0, 1], "spread": 180, "speed": 9.0, "lifetime": 1.2, "rate": 20, "size": 0.35, "mat": "fxSpark", "texture": "soft four-point glint", "gate": {"by": "flare", "min": 0.5, "soft": 0.2}, "reduced": "off", "note": "only while the flare is up (the release): about 1.5 s of every 5 s"}]
	s["reduced"]["hide"] = [p["name"] for p in s["pieces"] if p["name"].startswith("Spirit")]
	return s


def summon(world):
	"""The summon moment (owner 2026-11-30, M6): a 2 s one-shot on top of the surge loop, keyed by the seconds since a
	summon. Every curve is 0 before it and back to 0 (or to a whole turn) by 2 s, so it starts at any phase of the surge and
	hands back to the loop as if nothing happened. Adds one piece (a ring of light along the floor) and one emitter."""
	s = surge(world)
	s["rendition"], s["title"] = "summon", "Summon moment"
	s["idea"] = "2 s one-shot on any phase of Summon Surge: the court draws in hard, the rings flatten and spin one fast turn, a flash and a ring of light run along the floor, a burst of glints, then a spring back to the loop"
	s["oneshot"] = 2.0
	s["events"] = {"summon": {"note": "seconds since the summon (client: when this player's summon result arrives); plays on top of the surge loop", "curves": {
		"draw": {"shape": "bump", "t0": 0.0, "t1": 0.5, "t2": 1.7},
		"ease": {"shape": "bump", "t0": 0.0, "t1": 0.8, "t2": 2.0},
		"spinA": {"shape": "ramp", "t0": 0.15, "t1": 1.7},
		"flash": {"shape": "bump", "t0": 0.45, "t1": 0.62, "t2": 1.25},
		"kick": {"shape": "spring", "t0": 0.6, "damp": 4.0, "freq": 1.2},
		"shock": {"shape": "ramp", "t0": 0.55, "t1": 1.35},
		"shockA": {"shape": "bump", "t0": 0.55, "t1": 0.65, "t2": 1.35},
	}}}
	s["reduced"]["zero"] = ["draw", "spinA", "flash", "kick", "shock", "shockA"]  # Reduced Motion keeps only "ease": a slow 1-stud lift and a glow swell
	# Reduced Motion's own "ease" (lead 2026-11-30): the lift rises over 1.2 s (not 0.8) and settles over 1.2 s, so a ring's
	# rim (the lift and its slow spin at once) stays under "about 2 studs/s" (design doc 4.48); within 2 s it cannot (Ring B's
	# rim spins at 1.4 studs/s), so the Reduced moment lasts 2.4 s. The full moment is unchanged. Read by the game's
	# Shared/AltarMotion.Reduced; motion.reduced() (the renders) does not know this key and keeps the full curve.
	s["reduced"]["curves"] = {"ease": {"shape": "bump", "t0": 0.0, "t1": 1.2, "t2": 2.4}}
	for p in s["pieces"]:
		g = p.setdefault("gains", {})
		n = p["name"]
		if n.startswith("Ring"):
			sign = 1 if n == "RingA" else -1
			g.update({"draw": {"axial": 2.0, "glow": 1.2}, "ease": {"axial": 1.0, "glow": 0.8}, "flash": {"glow": 2.0}, "kick": {"scale": 0.06}, "spinA": {"spin": sign}})
			tilt = WORLD[world]["rings"][0 if n == "RingA" else 1][3]
			p.setdefault("tilt_gains", []).append({"by": "draw", "axis": [1, 0, 0] if n == "RingA" else [0, 1, 0], "deg": -0.5 * (tilt[0] or tilt[1])})
		elif n.startswith("Rune"):
			g.update({"ease": {"glow": 1.0}, "flash": {"glow": 2.5}, "kick": {"scale": 0.2}})
		elif n.startswith("Mote"):
			g.update({"draw": {"radius": -0.4, "axial": 3.0, "glow": 1.0}, "flash": {"scale": 0.8}})
		elif n.startswith("Spirit"):
			g.update({"draw": {"scale": 0.8, "glow": 1.5}})
		elif p.get("from_mesh"):
			tg = p["tilt_gains"][0]
			p["tilt_gains"] += [{"by": "draw", "axis": tg["axis"], "deg": round(tg["deg"] * 1.4, 3)}, {"by": "kick", "axis": tg["axis"], "deg": round(-tg["deg"] * 0.8, 3)}]
	s["pieces"].append({"name": "SummonRing", "mesh": mesh("court_rune", ("fxRing",), r=20, flat=True), "path": "fixed", "centre": [0, 0, FZ + 0.12], "axis": [0, 0, 1], "alpha": 0.0, "glow": 1.5, "gains": {"shock": {"scale": 1.25}, "shockA": {"alpha": 1.0}}, "note": "a ring of light thrown out along the floor from r 20 to r 45 (inside the terrace) and gone in 0.8 s; invisible otherwise"})
	sx, sy, sz = WORLD[world]["spot"]
	s["emitters"].append({"name": "SummonBurst", "at": [sx, sy, sz], "box": [8, 8, 12], "dir": [0, 0, 1], "spread": 180, "speed": 14.0, "lifetime": 1.0, "rate": 60, "size": 0.45, "mat": "fxSpark", "texture": "soft four-point glint", "gate": {"by": "flash", "min": 0.5, "soft": 0.2}, "reduced": "off", "note": "only during the flash (about 0.5 s): Emit about 30"})
	s["reduced"]["hide"] = s["reduced"]["hide"] + ["SummonRing"]
	return s


CANDIDATES = {"tide": tide, "orrery": orrery, "surge": surge}
RECOMMENDED = "surge"


# --- checks ----------------------------------------------------------------------------------------------------------------
def seam(sheet):
	"""Largest difference between t = 0 and t = loop over the pieces (position, size, turn), allowing a turn by 1/sym about
	the spin axis for symmetric meshes. 0 = a seamless loop."""
	L = sheet["loop"]
	e0, e1 = motion.env(sheet, 0.0), motion.env(sheet, L)
	worst = 0.0
	for p in sheet["pieces"]:
		a, b = motion.pose(p, 0.0, e0), motion.pose(p, L, e1)
		best = 9.0
		sym = p.get("sym", 1)
		for k in range(sym):
			q = motion.qmul(b[1], motion.qaxis(p["spin"]["axis"], -tau * k / sym)) if p.get("spin") else b[1]
			d = 2 * (1 - abs(sum(x * y for x, y in zip(a[1], q))))
			best = min(best, d)
		worst = max(worst, math.dist(a[0], b[0]) + abs(a[2][0] - b[2][0]) + best + abs(a[3] - b[3]))
	return worst


def rim_speed(sheet):
	"""The fastest point of a spinning ring or rune (its rim), studs/s; motion.extent() measures centres only."""
	fast = 0.0
	for p in sheet["pieces"]:
		if p.get("spin") and p["mesh"]["kind"] in ("court_ring", "court_rune"):
			r = p["mesh"]["args"].get("r", 1)
			if p["mesh"]["args"].get("halo"):
				r = 22.7
			fast = max(fast, tau * r / abs(p["spin"]["period"]))
	return round(fast, 1)


def report(sheet, tris_by=None):
	c = stage.counts(sheet) if all("tris" in p for p in sheet["pieces"]) else {}
	lo, hi, fast = motion.extent(sheet, step=0.05)
	red = motion.reduced(sheet)
	rlo, rhi, rfast = motion.extent(red, step=0.2)
	line = {
		"key": sheet["rendition"], "title": sheet["title"], "loop": sheet["loop"], "seam": round(seam(sheet), 5),
		"moving_new": len([p for p in sheet["pieces"] if not p.get("from_mesh")]), "from_altar_mesh": len([p for p in sheet["pieces"] if p.get("from_mesh")]),
		"emitters": len(sheet["emitters"]), "particles": sum(max(1, round(e["rate"] * e["lifetime"])) for e in sheet["emitters"]),
		"tris_new": c.get("triangles"), "mesh_parts": c.get("mesh_parts"), "swept": [lo, hi], "top_speed_centres": fast, "top_speed_rims": rim_speed(sheet),
		"reduced_pieces": len(red["pieces"]), "reduced_top_speed": max(rfast, rim_speed(red)), "reduced_loop": red["loop"],
	}
	print("MOTION", json.dumps(line), flush=True)
	return line


# --- rendering -------------------------------------------------------------------------------------------------------------
def fx_mats(world):
	for name, (colour, strength) in WORLD[world]["fx"].items():
		bp._mats.pop(name, None)
		stage.fx_mat(name, colour, strength)


def setup(world, sheet):
	parts = altar_parts(world)
	scene, cam, info = bac.build_scene(world, motion=True, altar_parts=parts)
	col = bpy.data.collections["AltarCourt"]
	fx_mats(world)
	stage.bloom(scene, threshold=1.0, strength=0.5)
	scene.render.image_settings.file_format = "PNG"
	scene.render.resolution_x, scene.render.resolution_y = 1280, 720
	scene.eevee.taa_render_samples = 16
	obs = stage.build(col, sheet)
	return scene, cam, col, obs


def far_view(cam, world):
	# from the spawn: the court's centre is about 120 studs behind it; a player's camera a little behind and above the head
	cam.data.type = "PERSP"
	cam.data.sensor_fit = "VERTICAL"
	cam.data.angle_y = rad(70)
	cam.location = Vector((0, -128, 12))
	cam.rotation_euler = (Vector((0, 0, 14)) - cam.location).to_track_quat("-Z", "Y").to_euler()


def hero_view(cam, world):
	cam.data.sensor_fit = "AUTO"
	bac.look(cam, *bac.HERO[world][:2], lens=bac.HERO[world][2])


def render_seq(scene, folder, frames):
	shutil.rmtree(folder, ignore_errors=True)
	os.makedirs(folder)
	for f in frames:
		scene.frame_set(f)
		scene.render.filepath = os.path.join(folder, "%04d.png" % f)
		bpy.ops.render.render(write_still=True)
	print("FRAMES", folder, len(frames), flush=True)


def ffmpeg(*a):
	subprocess.run(["ffmpeg", "-v", "error", "-y", *a], check=True)


def label_strip(files_times, out, title, cols=4, tile=(480, 270)):
	tmp = os.path.join(os.path.dirname(files_times[0][0]), "_strip")
	shutil.rmtree(tmp, ignore_errors=True)
	os.makedirs(tmp)
	for i, (f, t) in enumerate(files_times):
		ffmpeg("-i", f, "-vf", "scale=%d:%d,drawtext=text='t %.2f s':x=10:y=8:fontsize=24:fontcolor=white:box=1:boxcolor=black@0.55:boxborderw=4" % (tile[0], tile[1], t), os.path.join(tmp, "%02d.png" % i))
	rows = math.ceil(len(files_times) / cols)
	ffmpeg("-start_number", "0", "-i", os.path.join(tmp, "%02d.png"), "-vf", "tile=%dx%d:padding=4:color=white,pad=iw:ih+40:0:40:color=white,drawtext=text='%s':x=12:y=8:fontsize=26:fontcolor=black" % (cols, rows, title.replace(":", "\\:").replace("'", "")), "-frames:v", "1", "-q:v", "3", out)
	shutil.rmtree(tmp)
	print("STRIP", out, flush=True)


def produce(world, key, preview=False, reduced=False):
	sheet = CANDIDATES[key](world)
	altar_parts(world)  # fills CUTS for the sheet-only counts below
	scene, cam, col, obs = setup(world, sheet)
	sheet = stage.bake(sheet, obs, round(sheet["loop"] * FPS) + 1, FPS)  # keys every frame of one loop (+1: the seam frame)
	out = os.path.join(OUTM, world, key)
	os.makedirs(out, exist_ok=True)
	n = round(sheet["loop"] * FPS)
	tag = "%s %s (%s) - %s" % (world.upper(), sheet["title"], key, "one loop %.0f s" % sheet["loop"])
	hero_view(cam, world)
	scratch = os.path.join(TMP, "%s_%s" % (world, key))
	if preview:
		scene.render.resolution_x, scene.render.resolution_y = 640, 360
		scene.eevee.taa_render_samples = 8
		frames = [1 + round(i * n / 8) for i in range(8)]
		render_seq(scene, scratch + "_pre", frames)
		label_strip([(os.path.join(scratch + "_pre", "%04d.png" % f), (f - 1) / FPS) for f in frames], os.path.join(TMP, "%s_%s_preview.jpg" % (world, key)), tag)
		return sheet
	frames = list(range(1, n + 1))
	render_seq(scene, scratch, frames)
	ffmpeg("-framerate", str(FPS), "-i", os.path.join(scratch, "%04d.png"), "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-movflags", "+faststart", os.path.join(out, "loop.mp4"))
	picks = [1 + round(i * n / 10) for i in range(10)]
	label_strip([(os.path.join(scratch, "%04d.png" % f), (f - 1) / FPS) for f in picks], os.path.join(out, "strip.jpg"), tag, cols=5, tile=(384, 216))
	shutil.copy(os.path.join(scratch, "%04d.png" % (1 + n // 3)), os.path.join(TMP, "%s_%s_still.png" % (world, key)))
	far_view(cam, world)
	scene.frame_set(1 + round(n * 0.55))
	scene.render.image_settings.file_format = "JPEG"
	scene.render.filepath = os.path.join(out, "far.jpg")
	bpy.ops.render.render(write_still=True)
	scene.render.image_settings.file_format = "PNG"
	stage.write_sheet(sheet, "altar_%s_%s" % (world, key))
	if reduced:
		stage.clear(obs)
		slow = motion.reduced(sheet)
		obs = stage.build(col, slow)
		stage.bake(slow, obs, n + 1, FPS)
		hero_view(cam, world)
		frames = [1 + round(i * n / 8) for i in range(8)]
		render_seq(scene, scratch + "_reduced", frames)
		label_strip([(os.path.join(scratch + "_reduced", "%04d.png" % f), (f - 1) / FPS) for f in frames], os.path.join(out, "reduced_strip.jpg"), "%s %s - Reduced Motion (slow drift), the same %.0f s" % (world.upper(), sheet["title"], sheet["loop"]))
	report(sheet)
	return sheet


def handback(world):
	"""How far the summon sheet is from the plain surge loop just before a summon and 2 s after it, over summons fired at
	20 phases of the loop (studs + size + turn + glow + alpha). 0 = seamless."""
	sm, sg = summon(world), surge(world)
	base_by = {p["name"]: p for p in sg["pieces"]}
	worst_before, worst_after = 0.0, 0.0
	for i in range(20):
		T0 = i * sg["loop"] / 20 + 0.137
		for tau, slot in ((-0.001, 0), (2.0, 1)):
			t = T0 + tau
			e1, e0 = motion.env(sm, t, None, {"summon": T0}), motion.env(sg, t)
			for p in sm["pieces"]:
				if p["name"] not in base_by:
					a = motion.pose(p, t, e1)
					d = a[4]  # the summon ring: only its alpha matters (0 = gone)
				else:
					a, b = motion.pose(p, t, e1), motion.pose(base_by[p["name"]], t, e0)
					rot = 2 * (1 - abs(sum(x * y for x, y in zip(a[1], b[1]))))  # the summon's extra turn is a whole one
					d = math.dist(a[0], b[0]) + abs(a[2][0] - b[2][0]) + rot + abs(a[3] - b[3]) + abs(a[4] - b[4])
				if slot:
					worst_after = max(worst_after, d)
				else:
					worst_before = max(worst_before, d)
	return round(worst_before, 4), round(worst_after, 4)


def produce_summon(world, T0=3.3):
	sheet = summon(world)
	scene, cam, col, obs = setup(world, sheet)
	ev = {"summon": T0}
	n = 4 * FPS
	t_start = T0 - 1.0
	sheet = stage.bake(sheet, obs, n + 1, FPS, None, ev, t0=t_start)
	out = os.path.join(OUTM, world, "summon")
	os.makedirs(out, exist_ok=True)
	scratch = os.path.join(TMP, "%s_summon" % world)
	hero_view(cam, world)
	frames = list(range(1, n + 1))
	render_seq(scene, scratch, frames)
	ffmpeg("-framerate", str(FPS), "-i", os.path.join(scratch, "%04d.png"), "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-movflags", "+faststart", os.path.join(out, "clip.mp4"))
	at = lambda tau_: 1 + round((tau_ + 1.0) * FPS)  # frame of tau seconds since the summon
	taus = [i * 2.0 / 9 for i in range(10)]
	label_strip([(os.path.join(scratch, "%04d.png" % at(x)), x) for x in taus], os.path.join(out, "strip.jpg"), "%s Summon moment - seconds since the summon (fired at surge loop time %.1f s)" % (world.upper(), T0), cols=5, tile=(384, 216))
	far_view(cam, world)
	scene.frame_set(at(0.62))
	scene.render.image_settings.file_format = "JPEG"
	scene.render.filepath = os.path.join(out, "far_peak.jpg")
	bpy.ops.render.render(write_still=True)
	scene.render.image_settings.file_format = "PNG"
	stage.write_sheet(sheet, "altar_%s_summon" % world)
	stage.clear(obs)
	slow = motion.reduced(sheet)
	obs = stage.build(col, slow)
	stage.bake(slow, obs, n + 1, FPS, None, ev, t0=t_start)
	hero_view(cam, world)
	render_seq(scene, scratch + "_reduced", [at(x) for x in taus])
	label_strip([(os.path.join(scratch + "_reduced", "%04d.png" % at(x)), x) for x in taus], os.path.join(out, "reduced_strip.jpg"), "%s Summon moment - Reduced Motion (plain short move, no flash, ring, spin or burst)" % world.upper(), cols=5, tile=(384, 216))
	lo, hi, fast = motion.extent(slow, None, ev, step=0.05)
	line = {"key": "summon", "new_pieces": len([p for p in sheet["pieces"] if not p.get("from_mesh")]), "from_altar_mesh": len([p for p in sheet["pieces"] if p.get("from_mesh")]), "emitters": len(sheet["emitters"]), "particles": sum(max(1, round(e["rate"] * e["lifetime"])) for e in sheet["emitters"]), "tris_new": stage.counts(sheet)["triangles"], "handback_before_after": handback(world), "reduced_top_speed_centres": fast}
	print("SUMMON", json.dumps(line), flush=True)


# --- export (owner 2026-11-30, M2: the approved altar uploaded again in parts, shapes unchanged) ----------------------------------
EXPORT_GLOW = {"fxMote": "MoteLight", "fxRuneSoft": "RunesSoft", "fxRune": "Runes", "fxRing": "RingLight", "fxPetal": "PetalLight"}


def export(world):
	"""Court pieces and the split altar through piece_export's own API (imported, not edited): GLBs and set JSONs into
	build/hub/pieces/altar_<world>/, plus assets/hub_pieces/altar/export_manifest_<world>.json. No upload."""
	import piece_export as pe
	from mathutils import Matrix

	pe.OUT = os.path.join(REPO, "build", "hub", "pieces", "altar_" + world)
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bp._mats.clear()
	bp.PAL.update(da.ALT_PAL)
	bp.GLOW.update(da.ALT_GLOW)
	bp.PAL.update(bac.PAL[world])
	bp.GLOW.update(bac.GLOWS[world])
	for fxn, gname in EXPORT_GLOW.items():
		if gname not in bp.GLOW:
			bp.GLOW[gname] = WORLD[world]["fx"][fxn]
	RENAME.clear()  # pieces keep the game's glow names (Runes, RunesSoft, RingLight)
	altar_name = bac.ALTAR[world][1]
	parts = altar_parts(world)
	sheet = summon(world)  # the surge pieces and the summon ring: every piece the picked motion uses
	manifest = {"world": world, "frame": "court origin = the court centre at plaza level (floor top); Roblox CFrame = CFrame.new(x, z, -y) of the Blender point; meshes are Y-up GLBs about their pivot", "court_floor_y": bac.FLOOR_Z, "sheets": ["tools/blender/hub/altar/motion/altar_%s_surge.json" % world, "tools/blender/hub/altar/motion/altar_%s_summon.json" % world], "pieces": {}, "fx": {}}

	def rb(v):
		return [round(v[0], 4), round(v[2], 4), round(-v[1], 4)]

	# 1. the approved altar: body without the cut faces, plus each petal / pleat about its root
	body = pe.joined(altar_name + "Body", parts)
	body.matrix = Matrix.Translation((0, 0, bac.FLOOR_Z))
	altar_set = [(body.name, body)]
	manifest["pieces"][body.name] = {"mesh": body.name, "set": "altar_split", "pivot": rb((0, 0, bac.FLOOR_Z)), "moving": False, "cut": False, "note": "the approved %s (open look) less its moving pieces; shapes unchanged" % altar_name}
	for i, (faces, pivot, inf) in enumerate(CUTS[world]):
		key = "%s%s%02d" % (altar_name, "Petal" if world == "w1" else "Pleat", i + 1)
		m = bp.M(key, Matrix.Translation(pivot))
		for pts, mat in faces:
			m.face(pts, mat)
		altar_set.append((key, m))
		piece = ("Petal%02d" if world == "w1" else "Pleat%02d") % (i + 1)
		manifest["pieces"][key] = {"mesh": key, "set": "altar_split", "sheet_piece": piece, "pivot": rb(pivot), "hinge_axis": rb(inf["axis"]), "moving": True, "cut": True, "note": "cut from the approved altar mesh; turns about its root (hinge axis) per the sheet"}
	# 2. the court: static meshes, then one mesh per moving-piece shape (several sheet pieces may share one)
	static, moving, fx = bac.court(world)
	court_set = []
	for name in ("CourtBody", "CourtDressing"):
		m = static[name]
		m.matrix = Matrix.Identity(4)
		court_set.append((name, m))
		manifest["pieces"][name] = {"mesh": name, "set": "altar_court", "pivot": rb((0, 0, 0)), "moving": False, "cut": False}
	shapes = {}
	for p in sheet["pieces"]:
		if p.get("from_mesh"):
			continue
		spec = json.loads(json.dumps(p["mesh"]))
		spec["mats"] = [EXPORT_GLOW.get(x, x) for x in spec["mats"]]
		sig = json.dumps(spec, sort_keys=True)
		if sig not in shapes:
			key = "Court" + {"court_ring": "Ring%s" % spec["args"].get("style", ""), "court_rune": "Rune", "court_orb": "Orb", "court_petal": "Petal", "court_blossom": "Blossom"}[spec["kind"]]
			if spec["kind"] == "court_rune":
				key += "Halo" if spec["args"].get("halo") else "Flat" if spec["args"].get("flat") else "R%g" % spec["args"]["r"]
			if spec["kind"] == "court_orb":
				key += "R%g" % spec["args"].get("r", 0.5)
			key = key.replace(".", "_")
			m = stage.mesh_of(key, spec)
			court_set.append((key, m))
			shapes[sig] = key
		rest = p.get("centre") or p.get("from")
		manifest["pieces"][p["name"]] = {"mesh": shapes[sig], "set": "altar_court", "sheet_piece": p["name"], "pivot": rb(rest), "moving": True, "cut": False, "note": "pose (place, turn, size, glow, alpha) from the sheet each frame; the pivot is its rest centre"}
	for name, pt, note in fx:
		manifest["fx"][name] = {"at": rb(pt), "note": note}
	for e in sheet["emitters"]:
		at = e["at"] if not isinstance(e["at"], str) else None
		manifest["fx"]["Emitter_" + e["name"]] = {"at": rb(at) if at else e["at"], "box": rb(e.get("box", (0, 0, 0))), "rate": e["rate"], "lifetime": e["lifetime"], "size": e["size"], "texture": e.get("texture"), "gate": e.get("gate"), "note": e.get("note", "")}
	out = {}
	out.update(pe.run("altar_%s_split" % world, altar_set))
	out.update(pe.run("altar_%s_court" % world, court_set))
	for key, info in manifest["pieces"].items():
		got = out.get(info["mesh"])
		if got:
			info["tris"] = sum(q["Tris"] for q in got["Parts"].values())
			info["parts"] = sorted(got["Parts"])
			info["hash"] = got["Hash"]
	path = os.path.join(bac.OUT, "export_manifest_%s.json" % world)
	with open(path, "w") as f:
		json.dump(manifest, f, indent="\t")
		f.write("\n")
	print("MANIFEST", path, len(manifest["pieces"]), "pieces", len(manifest["fx"]), "fx", flush=True)


def sheets_only(world):
	for key in CANDIDATES:
		sheet = CANDIDATES[key](world)
		parts = altar_parts(world)
		scene, cam, info = bac.build_scene(world, motion=True, altar_parts=parts)
		fx_mats(world)
		stage.build(bpy.data.collections["AltarCourt"], sheet)
		stage.write_sheet(sheet, "altar_%s_%s" % (world, key))
		report(sheet)


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	world = "w2" if "w2" in argv else "w1"
	altar_parts(world)
	if "summon" in argv:
		produce_summon(world)
		return
	if "export" in argv:
		export(world)
		return
	if "summon-sheet" in argv:  # the summon moment's sheet only, no render: -- w1|w2 summon-sheet
		sheet = summon(world)
		bac.build_scene(world, motion=True, altar_parts=altar_parts(world))
		fx_mats(world)
		stage.build(bpy.data.collections["AltarCourt"], sheet)
		stage.write_sheet(sheet, "altar_%s_summon" % world)
		report(sheet)
		return
	if "sheets" in argv:
		sheets_only(world)
		return
	keys = [a for a in argv if a in CANDIDATES] or list(CANDIDATES)
	for key in keys:
		produce(world, key, preview="--preview" in argv, reduced="--reduced" in argv or key == RECOMMENDED)


if __name__ == "__main__":
	main()
