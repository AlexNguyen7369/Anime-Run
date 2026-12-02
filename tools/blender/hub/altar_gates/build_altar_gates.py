"""The gate ring round the Summon altar court of the Sakura Dojo Hub (owner 2026-12-02, remodel draft 3: "Spawn altar should
have gates around it"). DRAFT ONLY (design doc 4.24): nothing here is read by the game, exported or uploaded.

One grand roofed main gate on the spawn side (the court's stairs), three smaller torii side gates (lanterns, shimenawa rope,
shide papers, sakura crest, a thin toned neon line), linked by a low stone wall with a red balustrade (under 6 studs) that
leaves four more open gaps between lantern piers. Sakura trees flank the gates (their own object, so a layout can drop them).

Frame: the altar court's own (tools/blender/hub/altar/build_altar_court.py): 1 unit = 1 stud, Z up, origin = court centre
at PLAZA level (plaza floor top), -Y toward the spawn (the court's stairs). Bearings: 0 = toward the spawn, +90 = +X (the
right of someone at the spawn looking at the altar). In the hub: build_plaza.place(cx, cz, TOP, (-cx, -cz)), as the court.

Headless, from the repo root:
  blender -b --factory-startup -P tools/blender/hub/altar_gates/build_altar_gates.py -- --world 1|2 --out <dir> [--no-renders]
Writes <dir>/altar_gates_w<n>.blend (collection "AltarGates", only the gates), the renders (hero, top, spawn view, with the
altar court built by build_altar_court.py, imported, never edited) and <dir>/stats_w<n>.json.
"""

import json
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
HUB = os.path.abspath(os.path.join(HERE, ".."))
for p in (os.path.join(HUB, "dressing"), os.path.join(HUB, "gates"), os.path.join(HUB, "altar")):
	if p not in sys.path:
		sys.path.insert(0, p)
sys.dont_write_bytecode = True

import hubkit as hk  # noqa: E402

M = hk.M
bp = hk.bp
tau, cos, sin, rad = math.tau, math.cos, math.sin, math.radians

# --- Sizes (studs, all proposed) ------------------------------------------------------------------------------------------
R_RING = 63.0  # wall centreline (court coping ends at r 52, its banners stand at r 53.6)
MAIN_Y = -64.0  # the main gate's centreline (the court's crystal planters reach y -58.5)
MAIN_POST_X, MAIN_POST_R = 21.5, 2.0  # clear opening between the round posts: 2 * (21.5 - 2.0) = 39
MAIN_WING_X, MAIN_WING_R = 33.5, 1.3
MAIN_NUKI_Z = 32.0  # tie beam centre; its underside is the main opening's clear height (31)
MAIN_ROOF_Z = 40.4
SIDE_BEARINGS = (90.0, 180.0, 270.0)
SIDE_POST_X, SIDE_POST_R = 8.0, 1.05  # clear opening 2 * (8.0 - 1.05) = 13.9
SIDE_H = 18.0
GAPS = (55.0, 130.0, 230.0, 305.0)  # open gaps in the wall (bearing), each GAP_W clear between lantern piers
GAP_W = 9.0
WALL_H, WALL_T = 2.8, 1.3  # stone wall (to the coping top) and thickness
RAIL_TOP = 4.6  # red balustrade on the wall
PIER_TOP = 5.9  # lantern piers at the gaps: the tallest part of the wall (rule: under ~6)
MAIN_END = (MAIN_WING_X + 1.7, MAIN_Y)  # the wall meets the main gate's wing footing here
MAIN_JOIN = 45.0  # ...and runs straight to the ring at this bearing
# The runner lane (HubLayout.LanePath, the OutlineTrack strip 1.2 wide) crosses the ring behind the court (lead, 2026-12-02):
# the wall is open wherever the strip plus a 1-stud margin would meet the wall or a lantern pier, and each run ends with a pier
# as at the gaps. Lane from assets/hub_draft3/lane_stairs.json (tools/blender/hub/hub_lane_stairs.luau, candidate A); the court
# centre and frame as the hub places it (remodel draft 3: build_plaza.place(93.8, -87.1, TOP, (-93.8, 87.1))).
LANE_FILE = os.path.join(HUB, "..", "..", "..", "assets", "hub_draft3", "lane_stairs.json")
COURT_AT = (93.8, -87.1)
LANE_CLEAR = 0.6 + 1.0 + 1.9  # the strip's half width, the margin, a pier's half diagonal (2.6 base) and a little over

# --- Palettes: World 1 Sakura (hubkit's own), World 2 Rift Shrine (the court's W2 colours: dusk stone, purple lacquer) ----
EXTRA = {"g_rope": "#D9C08A", "g_rope2": "#B89A5E", "g_paper": "#FBF7F0"}
W2_PAL = {
	"h_red": "#5B2A9A", "h_red2": "#3E1C70", "h_stone": "#8A7C98", "h_stone2": "#6A5E7E", "h_stone3": "#9A8CA6", "h_stone4": "#544868",
	"h_lstone": "#968CA4", "h_lstone2": "#7E748E", "h_lstone3": "#A89EB6", "h_slate": "#2C2838", "h_slate2": "#3E3850", "h_board": "#1E1A2A",
	"h_bark": "#3E2C3A", "h_bark2": "#55404E", "h_pink": "#F08AC0", "h_pink2": "#C860A8", "h_pink3": "#FFC0E0", "h_black": "#1E1A2A",
	"dark": "#1E1A2A", "g_rope": "#C9B48A", "g_rope2": "#9C8660", "g_paper": "#EEEAF4",
}
W2_GLOW = {"h_crest": ("#8FF4FF", 1.6), "h_lamp": ("#FFC060", 2.4), "h_neon": ("#3CE6FF", 2.0)}


def use_world(n):
	hk.use_world(n)
	bp.PAL.update(EXTRA)
	if n == 2:
		bp.PAL.update(W2_PAL)
		bp.GLOW.update(W2_GLOW)
	bp._mats.clear()


# --- Geometry helpers (all on build_plaza.M, so piece_export could take the meshes later) ---------------------------------
def bearing_dir(b):
	"""Unit (x, y) of bearing b degrees: 0 = -Y (the spawn), 90 = +X."""
	return Vector((sin(rad(b)), -cos(rad(b))))


def frame_at(b, r):
	"""Local frame of a gate on the ring at bearing b: local -Y faces out (away from the court)."""
	d = bearing_dir(b)
	return Matrix.Translation((d.x * r, d.y * r, 0)) @ Matrix.Rotation(rad(b), 4, "Z")


def tube(m, pts, r, material, sides=6, caps=True):
	"""A round tube through pts (a rope, a branch)."""
	pts = [Vector(p) for p in pts]
	rings = []
	for i, p in enumerate(pts):
		t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
		u = t.orthogonal().normalized()
		v = t.cross(u)
		rr = r[i] if isinstance(r, (list, tuple)) else r
		rings.append([p + (u * cos(k / sides * tau) + v * sin(k / sides * tau)) * rr for k in range(sides)])
	for a, b in zip(rings, rings[1:]):
		for k in range(sides):
			m.face([a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]], material)
	if caps:
		m.face(rings[0][::-1], material)
		m.face(rings[-1], material)


def curved_beam(m, half, z0, lift, d, h, top, side, y=0.0, n=12, p=2.4):
	"""A beam across x in [-half, half] whose ends sweep up by `lift` (a torii's kasagi): d deep (y), h tall."""
	secs = []
	for i in range(n + 1):
		x = -half + 2 * half * i / n
		z = z0 + lift * (abs(x) / half) ** p
		secs.append([Vector((x, y - d / 2, z)), Vector((x, y + d / 2, z)), Vector((x, y + d / 2, z + h)), Vector((x, y - d / 2, z + h))])
	for a, b in zip(secs, secs[1:]):
		m.face([a[0], b[0], b[1], a[1]], side)  # bottom
		m.face([a[3], a[2], b[2], b[3]], top)  # top
		m.face([a[0], a[3], b[3], b[0]], side)  # front
		m.face([a[1], b[1], b[2], a[2]], side)  # back
	m.face(secs[0][::-1], side)
	m.face(secs[-1], side)


def rope(m, half, z, sag, r, y, n=10):
	"""A shimenawa: a thick straw rope sagging between x = -half and +half, with darker wraps; returns points on it."""
	pts = [Vector((-half + 2 * half * i / n, y, z - sag * (1 - (2 * i / n - 1) ** 2))) for i in range(n + 1)]
	radii = [r * (0.7 + 0.3 * (1 - (2 * i / n - 1) ** 2)) for i in range(n + 1)]  # thickest in the middle
	tube(m, pts, radii, "g_rope", sides=7)
	for i in (2, 5, 8):
		c = pts[i]
		m.box((r * 0.5, radii[i] * 2.2, radii[i] * 2.2), tuple(c), "g_rope2")
	return pts


def shide(m, x, y, z, s=1.0):
	"""A zigzag white paper streamer hanging from z (four steps), a two-sided flat strip."""
	w, h = 0.55 * s, 0.75 * s
	for k in range(4):
		cx = x + (0.3 if k % 2 else -0.3) * s
		z1 = z - k * h * 0.92
		q = [(cx - w / 2, y, z1 - h), (cx + w / 2, y, z1 - h), (cx + w / 2, y, z1), (cx - w / 2, y, z1)]
		m.face(q, "g_paper")
		m.face(q[::-1], "g_paper")


def tassel(m, x, y, z, s=1.0):
	"""A straw fringe hanging from the rope."""
	m.cyl(0.35 * s, 1.6 * s, (x, y, z - 1.6 * s), "g_rope", n=6, r2=0.15 * s)


def crest(m, c, r, y, petal="h_crest", centre="h_gold", depth=0.2, ring=None):
	"""A low-poly five-petal sakura crest standing in the xz plane, facing -y (no back cap: it sits on a board)."""
	cx, cz = c
	shape = ((0.2, 0.0), (0.5, 0.3), (0.95, 0.2), (0.82, 0.0), (0.95, -0.2), (0.5, -0.3))
	for k in range(5):
		a = math.pi / 2 + k / 5 * tau
		ca, sa = cos(a), sin(a)
		pts = [(cx + u * r * ca - w * r * sa, cz + u * r * sa + w * r * ca) for u, w in shape]
		F = [Vector((x, y, z)) for x, z in pts]
		B = [Vector((x, y + depth, z)) for x, z in pts]
		m.face([F[0], F[1], F[2], F[3]][::-1], petal)
		m.face([F[0], F[3], F[4], F[5]][::-1], petal)
		for i in range(6):
			j = (i + 1) % 6
			m.face([F[i], B[i], B[j], F[j]][::-1], petal)
	ctr = [Vector((cx + r * 0.24 * cos(k / 6 * tau), y - 0.08, cz + r * 0.24 * sin(k / 6 * tau))) for k in range(6)]
	m.face(ctr[::-1], centre)
	if ring:
		m.hoop(r * 1.12, (cx, y + depth / 2, cz), r * 0.1, ring, n=16)


def banner(m, x, y, z0, z1, w):
	"""A red cloth with a V-cut foot and a gold rod and bands, the sakura crest on it, flat on a post's front (-y)."""
	m.box((w + 0.8, 0.3, 0.3), (x, y + 0.1, z1 + 0.15), "h_gold")
	cloth = [(x - w / 2, z1), (x + w / 2, z1), (x + w / 2, z0 + 0.9), (x, z0), (x - w / 2, z0 + 0.9)]
	hk.prism(m, cloth, y - 0.15, y, "h_red")
	for z in (z1 - 0.5, z0 + 1.35):
		m.box((w - 0.3, 0.06, 0.16), (x, y - 0.17, z), "h_gold")
	crest(m, (x, (z0 + z1) / 2 + 0.4), w * 0.36, y - 0.28, petal="h_pink3", centre="h_gold", depth=0.12)


def toro(m, x, y, z, s=1.0):
	"""A stone lantern (about 6.7 s tall), hexagonal, glowing fire box."""
	for r, h, zz, mt, r2 in ((1.25, 0.6, 0, "h_lstone2", None), (0.55, 3.0, 0.6, "h_lstone", 0.45), (1.1, 0.45, 3.6, "h_lstone2", None),
		(0.8, 1.25, 4.05, "h_lamp", None), (1.6, 0.9, 5.3, "h_lstone", 0.3), (0.3, 0.45, 6.2, "h_lstone2", 0.08)):
		m.cyl(r * s, h * s, (x, y, z + zz * s), mt, n=6, r2=None if r2 is None else r2 * s)


def sakura_tree(m, x, y, rnd, h=13.0, r=5.5, seed=1):
	base = Vector((x, y, 0))
	lean = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) * 0.8
	fork = base + Vector((0, 0, h * 0.5)) + lean
	m.cyl(1.4, 0.4, (x, y, 0), "h_bark2", n=7, r2=1.0)
	tube(m, [base, base + Vector((0, 0, h * 0.25)) + lean * 0.4, fork], [0.85, 0.7, 0.55], "h_bark", sides=6)
	tips = []
	for i in range(3):
		a = i / 3 * tau + rnd.uniform(-0.3, 0.3)
		rr = r * rnd.uniform(0.5, 0.7)
		tip = base + Vector((rr * cos(a), rr * sin(a), h * rnd.uniform(0.7, 0.85)))
		tube(m, [fork, (fork + tip) / 2 + Vector((0, 0, 0.6)), tip], [0.4, 0.3, 0.2], "h_bark", sides=5, caps=False)
		tips.append(tip)
	for i, t in enumerate(tips):
		hk.puff(m, r * rnd.uniform(0.5, 0.62), tuple(t), ["h_pink3", "h_pink", "h_pink2"], squash=0.72, seed=seed * 10 + i, sub=2)
	hk.puff(m, r * 0.7, tuple(base + Vector((0, 0, h * 0.92))), ["h_pink3", "h_pink", "h_pink2"], squash=0.7, seed=seed * 10 + 9, sub=2)


# --- The main gate (local: centre (0, 0) on its own floor, -Y out toward the spawn) ----------------------------------------
def _dormer(m, y0, y1, base, apex, half):
	"""The front gable on the main roof with the glowing sakura crest (after the Race Start pagoda's)."""
	tri = [(-half, base), (half, base), (0, apex)]
	hk.prism(m, tri[::-1], y0, y1, "h_red", "h_slate2", "h_slate2")
	over = 0.8
	for s in (-1, 1):
		top0, top1 = Vector((0, y0 - over, apex + 0.6)), Vector((0, y1, apex + 0.6))
		low0, low1 = Vector((s * (half + over * 1.3), y0 - over, base - 0.6)), Vector((s * (half + over * 1.3), y1, base - 0.6))
		q = [top0, low0, low1, top1] if s > 0 else [top0, top1, low1, low0]
		m.face(q, "h_slate")
		th = Vector((0, 0, -0.5))
		m.face([p + th for p in q][::-1], "h_slate2")
		m.beam(top0 + Vector((0, -0.15, 0.1)), low0 + Vector((0, -0.15, 0.1)), 0.6, "h_gold", 4)
		m.beam(low0 + Vector((0, -0.15, 0.1)), low0 + Vector((s * 1.1, -0.3, 1.0)), 0.55, "h_gold", 4)
	m.box((1.0, 1.1, 1.6), (0, y0 - over + 0.2, apex + 1.2), "h_gold")
	crest(m, (0, base + (apex - base) * 0.38), 2.6, y0 - 0.35, petal="h_crest", centre="h_gold", depth=0.3, ring="h_gold")


def main_gate():
	m = M("AltarGate_Main")
	PLQ = (MAIN_NUKI_Z + 1.0 + MAIN_ROOF_Z - 1.9) / 2
	# threshold: two shallow stone steps, the walk through stays level with the plaza beyond them
	hk.flat_prism(m, [(-37.5, -7), (37.5, -7), (37.5, 7), (-37.5, 7)], 0.0, 0.3, "h_stone2", "h_stone4")
	hk.flat_prism(m, [(-35, -5.6), (35, -5.6), (35, 5.6), (-35, 5.6)], 0.3, 0.6, "h_stone3", "h_stone2")
	m.box((70.4, 0.25, 0.08), (0, -5.5, 0.64), "h_gold")
	m.box((70.4, 0.25, 0.08), (0, 5.5, 0.64), "h_gold")
	z0 = 0.6
	for s in (-1, 1):
		x = s * MAIN_POST_X
		# main post: stone footing, black kamaki, red round post, gold bands
		m.box((5.6, 5.6, 1.0), (x, 0, z0 + 0.5), "h_stone")
		m.box((6.0, 6.0, 0.3), (x, 0, z0 + 0.15), "h_stone2")
		m.cyl(2.45, 1.8, (x, 0, z0 + 1.0), "h_black", n=12, r2=2.25)
		m.cyl(MAIN_POST_R, MAIN_ROOF_Z - z0 - 1.0, (x, 0, z0 + 1.0), "h_red", n=12, r2=MAIN_POST_R * 0.88)
		for zb in (3.4, MAIN_NUKI_Z - 3.4):
			m.cyl(MAIN_POST_R * 1.08, 0.45, (x, 0, zb), "h_gold", n=12)
		# ryobu-style stays front and back, with little capped roofs
		for y in (-3.6, 3.6):
			m.cyl(0.75, 9.0, (x, y, z0), "h_red", n=8, r2=0.65)
			m.box((1.6, 1.6, 0.5), (x, y, z0 + 0.25), "h_stone3")
			m.box((2.2, 2.2, 0.35), (x, y, z0 + 9.15), "h_slate")
			m.cyl(1.35, 0.7, (x, y, z0 + 9.3), "h_slate", n=4, r2=0.2)
			m.box((0.5, abs(y) - MAIN_POST_R + 0.4, 0.6), (x, y / 2, z0 + 7.6), "h_red2")
		# wing post
		xw = s * MAIN_WING_X
		m.box((3.6, 3.6, 0.9), (xw, 0, z0 + 0.45), "h_stone")
		m.cyl(1.6, 1.2, (xw, 0, z0 + 0.9), "h_black", n=10, r2=1.5)
		m.cyl(MAIN_WING_R, 21.0 - z0 - 0.9, (xw, 0, z0 + 0.9), "h_red", n=10, r2=MAIN_WING_R * 0.9)
		m.cyl(MAIN_WING_R * 1.1, 0.35, (xw, 0, 3.2), "h_gold", n=10)
		# wing tie beam, transom lattice, wing roof
		xm = s * (MAIN_POST_X + MAIN_WING_X) / 2
		span = MAIN_WING_X - MAIN_POST_X
		m.box((span + 2.0, 1.3, 1.1), (xm, 0, 18.4), "h_red")
		m.box((span + 1.0, 1.0, 0.5), (xm, 0, 15.7), "h_red2")
		for k in range(5):
			m.box((0.28, 0.5, 2.2), (s * (MAIN_POST_X + 2.4 + k * (span - 4.8) / 4), 0, 16.9), "h_red2")
		m.box((span + 3.4, 2.6, 0.7), (xm, 0, 20.4), "h_wood2")
		m.roof(xm, 0, 20.9, span + 7.0, 9.4, 3.4, "h_slate", ridge=0.3, lift=1.6, trim="h_gold", hip_rings=2)
		for y in (-4.6, 4.6):
			m.box((span + 5.0, 0.16, 0.16), (xm, y * 0.93, 20.7), "h_neon")
		hk.hang_lantern(m, xm, -3.2, 20.2, s=1.1)
		# banners on the main posts' front faces
		banner(m, x, -MAIN_POST_R - 0.15, 8.6, 19.2, 2.7)
	# main tie beam (nuki), the plaque, the head beam
	m.box((2 * MAIN_POST_X + 8.0, 1.9, 2.0), (0, 0, MAIN_NUKI_Z), "h_red")
	for s in (-1, 1):
		m.box((0.8, 2.1, 2.2), (s * (MAIN_POST_X + 3.4), 0, MAIN_NUKI_Z), "h_gold")
	m.box((7.6, 1.0, 5.4), (0, 0, PLQ), "h_gold")
	m.box((6.6, 1.2, 4.4), (0, 0, PLQ), "h_board")
	crest(m, (0, PLQ), 1.7, -0.95, petal="h_crest", centre="h_gold", depth=0.2)
	m.box((2 * MAIN_POST_X + 14.0, 2.8, 1.6), (0, 0, MAIN_ROOF_Z - 1.1), "h_red")
	m.box((2 * MAIN_POST_X + 12.0, 3.2, 0.9), (0, 0, MAIN_ROOF_Z - 0.2), "h_wood2")
	for k in range(-4, 5):  # bracket blocks
		for y in (-1.7, 1.7):
			m.box((1.0, 0.45, 0.8), (k * 5.0, y, MAIN_ROOF_Z - 0.1), "h_gold")
	m.roof(0, 0, MAIN_ROOF_Z + 0.3, 2 * MAIN_POST_X + 26.0, 12.4, 7.6, "h_slate", ridge=0.55, lift=2.8, trim="h_gold", hip_rings=3)
	_dormer(m, -5.9, -0.8, MAIN_ROOF_Z + 2.4, MAIN_ROOF_Z + 12.2, 9.4)
	for y in (-1, 1):  # the toned neon line under the eaves, front and back
		m.box((2 * MAIN_POST_X + 18.0, 0.18, 0.18), (0, y * 5.75, MAIN_ROOF_Z + 0.05), "h_neon")
	m.box((2 * MAIN_POST_X + 6.0, 0.14, 0.14), (0, -1.0, MAIN_NUKI_Z - 1.05), "h_neon")
	# the great shimenawa across the opening, with shide papers and straw tassels
	half = MAIN_POST_X - MAIN_POST_R + 0.3
	pts = rope(m, half, MAIN_NUKI_Z - 1.6, 1.0, 1.15, -1.3, n=12)
	for i in (2, 4, 6, 8, 10):
		p = pts[i]
		shide(m, p.x, p.y - 0.9, p.z - 0.6, 1.25)
	for i in (3, 5, 7, 9):
		p = pts[i]
		tassel(m, p.x, p.y, p.z - 0.9, 1.0)
	# hanging lanterns under the main eaves, front and back
	for x in (-15.0, 15.0):
		for y in (-4.6, 4.6):
			hk.hang_lantern(m, x, y, MAIN_ROOF_Z - 0.4, s=1.35)
	# two big stone lanterns before the wing bays
	for s in (-1, 1):
		toro(m, s * (MAIN_POST_X + MAIN_WING_X) / 2, -10.5, 0.0, 1.15)
	return m


# --- A side gate: a sakura torii (local: centre (0, 0), -Y out) ----------------------------------------------------------
def side_gate(name):
	m = M(name)
	NUKI = SIDE_H - 3.8
	PLQ = (NUKI + 0.6 + SIDE_H - 0.4) / 2
	hk.flat_prism(m, [(-12, -4), (12, -4), (12, 4), (-12, 4)], 0.0, 0.3, "h_stone3", "h_stone2")
	for s in (-1, 1):
		x = s * SIDE_POST_X
		m.box((3.4, 3.4, 0.5), (x, 0, 0.55), "h_stone")
		m.cyl(1.4, 1.4, (x, 0, 0.8), "h_black", n=8, r2=1.28)
		m.cyl(SIDE_POST_R, SIDE_H - 0.8, (x, 0, 0.8), "h_red", n=8, r2=SIDE_POST_R * 0.86)
		m.cyl(SIDE_POST_R * 1.1, 0.3, (x, 0, 2.5), "h_gold", n=8)
		toro(m, s * (SIDE_POST_X + 4.2), -2.4, 0.3, 0.78)
		hk.hang_lantern(m, s * (SIDE_POST_X + 2.5), 0.0, NUKI - 0.7, s=0.9)
	m.box((2 * SIDE_POST_X + 6.0, 0.9, 1.2), (0, 0, NUKI), "h_red")  # nuki
	m.box((2 * SIDE_POST_X + 7.6, 1.3, 1.0), (0, 0, SIDE_H + 0.1), "h_red")  # shimaki
	curved_beam(m, SIDE_POST_X + 5.4, SIDE_H + 0.6, 1.7, 2.0, 1.3, "h_black", "h_black", n=12)  # kasagi
	for s in (-1, 1):
		m.box((0.25, 2.1, 1.4), (s * (SIDE_POST_X + 5.4), 0, SIDE_H + 0.6 + 1.7 + 0.6), "h_gold")
	m.box((1.0, 0.8, 2.8), (0, 0, PLQ), "h_red")  # gakuzuka strut
	m.box((3.0, 0.5, 3.0), (0, -0.55, PLQ), "h_gold")
	m.box((2.5, 0.55, 2.5), (0, -0.62, PLQ), "h_board")
	crest(m, (0, PLQ), 0.95, -0.98, petal="h_crest", centre="h_gold", depth=0.12)
	for y in (-1, 1):
		m.box((2 * SIDE_POST_X + 8.0, 0.14, 0.14), (0, y * 1.05, SIDE_H + 0.55), "h_neon")
	pts = rope(m, SIDE_POST_X - SIDE_POST_R + 0.2, NUKI - 1.1, 1.1, 0.5, -0.6, n=8)
	for i in (2, 4, 6):
		p = pts[i]
		shide(m, p.x, p.y - 0.45, p.z - 0.3, 0.8)
	return m


# --- The wall ring --------------------------------------------------------------------------------------------------------
def lane_local():
	"""The lane's closed centre line in court-local (x, y) (local +X = world (0.68, 0.73), local -Y toward the spawn), or []."""
	if not os.path.exists(LANE_FILE):
		return []
	cx, cz = COURT_AT
	n = math.hypot(cx, cz)
	yx, yz = cx / n, cz / n  # local +Y: away from the spawn
	xx, xz = -yz, yx  # local +X (court_frame: (fw.y, -fw.x) with fw = -Y)
	pts = json.load(open(LANE_FILE))["LanePath"]
	return [((x - cx) * xx + (z - cz) * xz, (x - cx) * yx + (z - cz) * yz) for x, z in pts]


def _seg_dist(p, a, b):
	ex, ey = b[0] - a[0], b[1] - a[1]
	L = ex * ex + ey * ey
	t = 0.0 if L == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * ex + (p[1] - a[1]) * ey) / L))
	return math.hypot(p[0] - a[0] - t * ex, p[1] - a[1] - t * ey)


def lane_dist(p, lane):
	return min(_seg_dist(p, lane[i - 1], lane[i]) for i in range(len(lane))) if lane else 1e9


def lane_cuts(step=0.25):
	"""Bearing intervals [(lo, hi)] of the ring where the lane comes within LANE_CLEAR of the wall's centreline."""
	lane = lane_local()
	out, lo = [], None
	b = MAIN_JOIN
	while b <= 360 - MAIN_JOIN:
		hit = lane_dist(tuple(bearing_dir(b) * R_RING), lane) < LANE_CLEAR
		if hit and lo is None:
			lo = b
		if not hit and lo is not None:
			out.append((lo - step, b))
			lo = None
		b += step
	if lo is not None:
		out.append((lo - step, 360 - MAIN_JOIN))
	return out


TREE_CANOPY = 6.0 * (0.7 + 0.62) + 0.8 + 0.4  # a gate tree's widest canopy reach from its foot (sakura_tree, r up to 6, lean 0.8)


HUB_LAYOUT = os.path.join(HUB, "..", "..", "..", "src", "shared", "HubLayout.luau")
REMODEL = os.path.join(HUB, "..", "..", "..", "assets", "hub_draft3", "remodel_w1.json")  # paths and plazas (same in both worlds)


def world_of(spot):
	cx, cz = COURT_AT
	n = math.hypot(cx, cz)
	yx, yz = cx / n, cz / n
	xx, xz = -yz, yx
	return cx + spot[0] * xx + spot[1] * yx, cz + spot[0] * xz + spot[1] * yz


def paved_gap(spot):
	"""Studs from the court-local spot to the hub's paving (remodel draft 3 paths, plazas, polys, rings); 1e9 without the file."""
	if not os.path.exists(REMODEL):
		return 1e9
	doc = json.load(open(REMODEL))
	x, z = world_of(spot)
	m = 1e9
	for q in doc["Paths"]:
		for a, b in zip(q["Points"], q["Points"][1:]):
			m = min(m, _seg_dist((x, z), a, b) - q["Width"] / 2)
	for q in doc["Plazas"]:
		m = min(m, math.hypot(x - q["Centre"][0], z - q["Centre"][1]) - q["Radius"])
	for q in doc["Rings"]:
		d = math.hypot(x - q["Centre"][0], z - q["Centre"][1])
		m = min(m, max(q["R0"] - d, d - q["R1"]))
	return m


def inside_plateau(spot, margin):
	"""True when the court-local spot is at least `margin` inside the plateau's rim (HubLayout's baked RIM, one per degree)."""
	import re

	src = open(HUB_LAYOUT).read()
	rim = [float(v) for v in re.search(r"local RIM = \{(.*?)\}", src, re.S).group(1).split(",") if v.strip()]
	cx, cz = COURT_AT
	n = math.hypot(cx, cz)
	yx, yz = cx / n, cz / n
	xx, xz = -yz, yx
	wx, wz = cx + spot[0] * xx + spot[1] * yx, cz + spot[0] * xz + spot[1] * yz
	F, R = (-0.7328, 0.6805), (-0.6805, -0.7328)
	a = math.degrees(math.atan2(wx * R[0] + wz * R[1], wx * F[0] + wz * F[1]))
	i = math.floor(a)
	lo, hi = rim[i + 180], rim[(i + 181) % 360]
	return math.hypot(wx, wz) <= lo + (hi - lo) * (a - i) - margin


def clear_of_lane(spot, torii):
	"""The nearest spot to `spot` (court-local) whose foot is at least the strip's half width plus a 1-stud margin plus the
	canopy's reach from the lane's centre line, outside the wall (r 67 to 80), on the plateau (canopy reach inside the rim)
	and clear of the torii at bearing `torii` (15 studs either side of its axis). Unchanged when already clear or when there
	is no lane file."""
	lane = lane_local()
	need = 0.6 + 1.0 + TREE_CANOPY
	if not lane or lane_dist(spot, lane) >= need:
		return spot
	best = None
	for rr in [67.0 + 0.5 * k for k in range(27)]:
		for k in range(-240, 241):
			b = torii + k * 0.25
			c = bearing_dir(b) * rr
			if abs(rr * sin(rad(b - torii))) < 15.0 or lane_dist((c.x, c.y), lane) < need:
				continue
			if not inside_plateau((c.x, c.y), TREE_CANOPY) or paved_gap((c.x, c.y)) < 3.0:
				continue  # on the plateau; the trunk's flare (1.4), a kerb (0.6) and a stud off the paving
			d = math.hypot(c.x - spot[0], c.y - spot[1])
			if best is None or d < best[0]:
				best = (d, (c.x, c.y))
	return best[1] if best else spot


def wall_cuts():
	"""Merged bearing intervals where the ring is open: the side torii, the gaps, the lane crossings. Each with a flag: True
	when its ends carry lantern piers (a gap or a lane crossing; a torii's plinth closes its own)."""
	cuts = [(b - math.degrees(12.6 / R_RING), b + math.degrees(12.6 / R_RING), False) for b in SIDE_BEARINGS]
	cuts += [(b - math.degrees((GAP_W / 2 + 1.3) / R_RING), b + math.degrees((GAP_W / 2 + 1.3) / R_RING), True) for b in GAPS]
	cuts += [(lo, hi, True) for lo, hi in lane_cuts()]
	cuts.sort()
	merged = []
	for lo, hi, pier in cuts:
		if merged and lo <= merged[-1][1]:
			a, b, p_ = merged[-1]
			merged[-1] = (a, max(b, hi), p_ or pier)
		else:
			merged.append((lo, hi, pier))
	return merged


def wall_runs():
	"""Wall centrelines as point lists (x, y): from the main gate's wing ends round the ring, cut by the gates, the gaps and the
	runner lane's crossings."""
	# angular stretches of ring, bearings MAIN_JOIN .. 360 - MAIN_JOIN, minus the cuts
	edges = [MAIN_JOIN]
	for lo, hi, _p in wall_cuts():
		edges += [lo, hi]
	edges.append(360 - MAIN_JOIN)
	runs = []
	for a0, a1 in zip(edges[::2], edges[1::2]):
		n = max(2, int(math.ceil(rad(a1 - a0) * R_RING / 7.5)))
		runs.append([tuple(bearing_dir(a0 + (a1 - a0) * k / n) * R_RING) for k in range(n + 1)])
	# the straight runs from the main gate's wing ends to the ring
	for s in (-1, 1):
		end = Vector((s * MAIN_END[0], MAIN_END[1]))
		ring = bearing_dir(MAIN_JOIN if s > 0 else 360 - MAIN_JOIN) * R_RING
		n = 3
		pts = [tuple(end + (ring - end) * k / n) for k in range(n + 1)]
		if s > 0:
			runs[0] = pts + runs[0][1:]
		else:
			runs[-1] = runs[-1] + pts[::-1][1:]
	return runs


def wall():
	m = M("AltarGates_Wall")
	for run in wall_runs():
		pts = [Vector((x, y, 0)) for x, y in run]
		for i, (a, b) in enumerate(zip(pts, pts[1:])):
			d = b - a
			L = d.length
			c = (a + b) / 2
			rot = Matrix.Rotation(math.atan2(d.y, d.x), 3, "Z")
			ext = 0.4  # overlap at the bends
			m.box((L + ext, WALL_T, WALL_H - 0.4), (c.x, c.y, (WALL_H - 0.4) / 2), "h_stone", rot)
			m.box((L + ext, WALL_T + 0.5, 0.4), (c.x, c.y, WALL_H - 0.2), "h_stone3", rot)  # coping
			m.box((L + ext + 0.02, WALL_T + 0.12, 0.14), (c.x, c.y, 1.4), "h_neon", rot)  # thin toned line along both faces
			m.box((L + 0.1, 0.38, 0.38), (c.x, c.y, RAIL_TOP - 0.19), "h_red", rot)  # red balustrade rail
		for p in pts:
			m.box((0.5, 0.5, RAIL_TOP - WALL_H + 0.3), (p.x, p.y, (WALL_H + RAIL_TOP + 0.3) / 2), "h_red")
	# lantern piers at both ends of each open gap and lane crossing (0.2 inside the opening's end, as the gaps always had)
	for lo, hi, pier in wall_cuts():
		if not pier:
			continue
		for b in (lo + math.degrees(0.2 / R_RING), hi - math.degrees(0.2 / R_RING)):
			d = bearing_dir(b)
			t = Vector((-d.y, d.x))
			c = d * R_RING
			_pier(m, c.x, c.y, math.atan2(t.y, t.x))
	return m


def _pier(m, x, y, ang):
	rot = Matrix.Rotation(ang, 3, "Z")
	m.box((2.6, 2.6, 0.45), (x, y, 0.225), "h_stone2", rot)
	m.box((2.2, 2.2, 3.5), (x, y, 0.45 + 1.75), "h_stone", rot)
	m.box((2.7, 2.7, 0.35), (x, y, 4.12), "h_stone3", rot)
	m.box((1.3, 1.3, 0.85), (x, y, 4.72), "h_lamp", rot)
	m.cyl(1.7, 0.7, (x, y, 5.15), "h_slate", n=4, r2=0.15)
	m.box((0.3, 0.3, 0.25), (x, y, PIER_TOP - 0.12), "h_gold")


# --- Assembly ---------------------------------------------------------------------------------------------------------------
def pieces():
	"""[(M, matrix)] in court-local coordinates, plus a list of gate records for the notes."""
	out, recs = [], []
	g = main_gate()
	g.matrix = Matrix.Translation((0, MAIN_Y, 0))
	out.append(g)
	recs.append({"name": g.name, "bearing": 0.0, "centre": [0.0, MAIN_Y], "dist": abs(MAIN_Y),
		"clear_w": round(2 * (MAIN_POST_X - MAIN_POST_R), 2), "clear_h": round(MAIN_NUKI_Z - 1.0, 2),
		"wing_bays_clear_w": round(MAIN_WING_X - MAIN_WING_R - MAIN_POST_X - MAIN_POST_R, 2), "wing_bays_clear_h": round(15.7 - 0.25 - 0.6, 2),
		"rope_low_z": round(MAIN_NUKI_Z - 1.6 - 1.0 - 1.15, 2)})
	for b in SIDE_BEARINGS:
		s = side_gate("AltarGate_Side%03d" % b)
		s.matrix = frame_at(b, R_RING)
		out.append(s)
		c = bearing_dir(b) * R_RING
		recs.append({"name": s.name, "bearing": b, "centre": [round(c.x, 2), round(c.y, 2)], "dist": R_RING,
			"clear_w": round(2 * (SIDE_POST_X - SIDE_POST_R), 2), "clear_h": round(SIDE_H - 3.8 - 0.6, 2), "rope_low_z": round(SIDE_H - 3.8 - 1.1 - 1.1 - 0.5, 2)})
	for b in GAPS:
		c = bearing_dir(b) * R_RING
		recs.append({"name": "Gap%03d" % b, "bearing": b, "centre": [round(c.x, 2), round(c.y, 2)], "dist": R_RING, "clear_w": GAP_W, "clear_h": None})
	out.append(wall())
	t = M("AltarGates_Sakura")
	rnd = random.Random(7)
	spots = [(-44.0, -64.0), (44.0, -64.0)]
	for i, b in enumerate((90.0, 270.0)):
		side = 1 if i % 2 == 0 else -1
		c = bearing_dir(b) * (R_RING + 7.5) + Vector((-bearing_dir(b).y, bearing_dir(b).x)) * side * 17.0
		spots.append((c.x, c.y))
	# the torii trees stood over the runner lane: the 270 one on it, the 90 one's canopy over it (lead, 2026-12-02)
	spots[2] = clear_of_lane(spots[2], 90.0)
	spots[3] = clear_of_lane(spots[3], 270.0)
	for i, (x, y) in enumerate(spots):
		sakura_tree(t, x, y, rnd, h=rnd.uniform(12.5, 14.5), r=rnd.uniform(5.2, 6.0), seed=i + 1)
	out.append(t)
	return out, recs


def bake(m):
	"""The world-space vertices of m (its matrix applied)."""
	return [m.matrix @ v for v in m.v]


def stats(ms, recs):
	allv = [v for m in ms for v in bake(m)]
	xs, ys, zs = zip(*allv)
	per = {m.name: hk.tris(m) for m in ms}
	rmax = max(math.hypot(v.x, v.y) for v in allv)
	no_trees = [v for m in ms if m.name != "AltarGates_Sakura" for v in bake(m)]
	rmax_nt = max(math.hypot(v.x, v.y) for v in no_trees)
	wall_top = max(v.z for v in bake(next(m for m in ms if m.name == "AltarGates_Wall")))
	return {
		"tris": per, "tris_total": sum(per.values()),
		"bbox_x": [round(min(xs), 2), round(max(xs), 2)], "bbox_y": [round(min(ys), 2), round(max(ys), 2)], "bbox_z": [round(min(zs), 2), round(max(zs), 2)],
		"r_max": round(rmax, 2), "r_max_without_trees": round(rmax_nt, 2), "wall_ring_r": R_RING, "wall_top": round(wall_top, 2),
		"gates": recs, "colours": sorted({c for m in ms for c in hk.body_colours(m)}), "glow": sorted({g for m in ms for g in hk.glow_parts(m)}),
	}


def build_into(col, ms):
	root = bpy.data.objects.new("AltarGates_Root", None)
	root.empty_display_type, root.empty_display_size = "PLAIN_AXES", 4.0
	root["note"] = "court centre at plaza level; -Y toward the spawn. Place like the court: build_plaza.place(cx, cz, TOP, (-cx, -cz))"
	col.objects.link(root)
	obs = []
	for m in ms:
		mat = m.matrix
		m.v = [mat @ v for v in m.v]  # bake into court-local coordinates: every object's origin = the court centre
		m.matrix = Matrix.Identity(4)
		ob = hk.build(m, col)
		ob.parent = root
		obs.append(ob)
	return root, obs


def write_blend(world, out):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	use_world(world)
	ms, recs = pieces()
	st = stats(ms, recs)
	col = bpy.data.collections.new("AltarGates")
	bpy.context.scene.collection.children.link(col)
	build_into(col, ms)
	path = os.path.join(out, "altar_gates_w%d.blend" % world)
	bpy.context.preferences.filepaths.save_version = 0  # no .blend1 backups
	bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
	print("BLEND", path, flush=True)
	with open(os.path.join(out, "stats_w%d.json" % world), "w") as f:
		json.dump(st, f, indent=1)
	print("STATS", json.dumps({k: st[k] for k in ("tris", "tris_total", "bbox_x", "bbox_y", "bbox_z", "r_max", "r_max_without_trees", "wall_top")}), flush=True)
	return st


# --- Renders: the gates with the altar court (build_altar_court.py, imported, never edited) ---------------------------------
def render(world, out, which):
	import build_altar_court as bac

	key = "w%d" % world
	scene, cam, _info = bac.build_scene(key)
	try:
		scene.render.engine = "BLENDER_EEVEE"
	except TypeError:
		pass
	if hasattr(scene, "eevee"):
		scene.eevee.taa_render_samples = 48
	use_world(world)
	ms, _ = pieces()
	col = bpy.data.collections.new("AltarGates")
	scene.collection.children.link(col)
	_root, obs = build_into(col, ms)
	for m in ms:
		hk.lamp_lights(m, Matrix.Identity(4), watts=50 if world == 1 else 120)
	scene.render.image_settings.quality = 88
	scene.render.resolution_x, scene.render.resolution_y = 1600, 900
	shots = {
		"hero": (((104, -150, 82) if world == 1 else (108, -154, 86)), (0, -6, 8), 28),
		"spawn": ((0, -128, 7.0), (0, 0, 16), 26),
		"spawncam": ((0, -146, 16.0), (0, 0, 14), 28),
		"back": ((-80, 150, 60), (0, 0, 8), 26),
	}
	for name in which:
		if name == "top":
			bac.look(cam, (0, -0.001, 400), (0, 0, 0), ortho=280, clip=1)
		else:
			eye, at, lens = shots[name]
			bac.look(cam, eye, at, lens=lens, clip=0.5)
		scene.render.filepath = os.path.join(out, "w%d_%s.jpg" % (world, name))
		bpy.ops.render.render(write_still=True)
		print("SHOT", scene.render.filepath, flush=True)


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	world = int(argv[argv.index("--world") + 1]) if "--world" in argv else 1
	out = os.path.abspath(argv[argv.index("--out") + 1]) if "--out" in argv else os.path.join(HUB, "..", "..", "..", "assets", "hub_pieces", "altar_gates")
	os.makedirs(out, exist_ok=True)
	write_blend(world, out)
	if "--no-renders" not in argv:
		which = [a for a in argv if a in ("hero", "top", "spawn", "spawncam", "back")] or ["hero", "top", "spawn", "spawncam", "back"]
		render(world, out, which)


if __name__ == "__main__":
	main()
