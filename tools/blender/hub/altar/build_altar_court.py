# Sakura Dojo Hub: the Summon altar COURT (design doc 4.43 "Sakura Dojo Hub" item 5, WORLD_REDESIGN_SPEC 4.5 "Summon altar
# court"). Owner review renders only: no export, no upload. Every size here is proposed.
#
# The approved altar stays at the court's centre, unchanged: its geometry comes from tools/blender/plaza/draft_altar.py
# (imported, never edited; the same functions build_altar_pieces.py exports). The court is built AROUND it:
#   sunken paved disc (ring paving), stepped stone and gold terrace ring, retaining wall + coping + low red railing, wide
#   stairs up to the plaza on the spawn side, two gold orbit rings (Move_RingA / Move_RingB), rune circles (Glow_Runes),
#   two kitsune statues on plinths, sakura banners on the rim, stone lanterns, two sakura trees, crystal planters at the
#   stair head, and Fx_ locators for the game's particles.
#
# Headless, from the repo root:
#   blender -b --factory-startup -P tools/blender/hub/altar/build_altar_court.py -- w1|w2 [renders...] [report]
#     renders: hero top section scale before turntable   (default: all). The altar always shows its open look: the
#     locked look is scrapped (owner 2026-11-30). Sizes widened to about 104 across (owner 2026-11-30, approved review).
# Frame: 1 unit = 1 stud, Z up. Origin = court centre at PLAZA level (plaza floor top, Roblox y 1). Front -Y = the spawn
# side (the stairs). The court floor is at z -4; the altar's own origin sits on it.
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "tools", "blender", "plaza"))
import build_plaza as bp  # noqa: E402
import draft_altar as da  # noqa: E402  (imported, never edited)

OUT = os.path.join(REPO, "assets", "hub_pieces", "altar")
tau, cos, sin, rad = math.tau, math.cos, math.sin, math.radians

# --- Court dimensions (studs, proposed) -----------------------------------------------------------------------------------
SINK = 4.0  # court floor below the plaza
FLOOR_Z = -SINK
R_FLOOR = 40.0  # open paved floor
R_STEP = 44.5  # terrace: step 1 from R_FLOOR, step 2 from here to R_WALL
STEP1_Z, STEP2_Z = -3.4, -2.8
R_WALL = 49.0  # inner face of the retaining wall (court floor 98 across)
R_COPE = 52.0  # coping outer edge = plaza starts (104 across, owner 2026-11-30)
R_RAIL = 51.0
RAIL_H = 2.6
STAIR_W = 50.0  # owner 2026-11-30: the layout's 50 (was 36)
XS = STAIR_W / 2 + 1.5  # cheek walls' outer face: the terrace and wall stop here in the front half
N_STEPS = 8
STAIR_TOP_Y = -math.sqrt(R_COPE**2 - XS**2)  # top tread's back edge: where the coping's arc meets the cheek walls
STAIR_RUN = 1.4
STAIR_BOT_Y = STAIR_TOP_Y + N_STEPS * STAIR_RUN  # -32.8

# --- Palettes -------------------------------------------------------------------------------------------------------------
PAL = {
	"w1": {
		"ct_pave": "#EBDBD2", "ct_pave2": "#D9B3A8", "ct_pave3": "#C9A0A0", "ct_paved": "#A97F86", "ct_wall": "#C9A79C", "ct_wall2": "#AE8C84",
		"ct_cap": "#E9D5C6", "ct_gold": "#F2B53A", "ct_goldd": "#C98E22", "ct_red": "#C8202A", "ct_red2": "#951820", "ct_fox": "#F7F2EA",
		"ct_fox2": "#E3D9CD", "ct_ear": "#F7A8C8", "ct_dark": "#2A2228", "ct_bark": "#5E3B2C", "ct_bl1": "#F7A8C8", "ct_bl2": "#E978A8",
		"ct_bl3": "#FFD0E2", "ct_soil": "#5A4636", "ct_planter": "#B8A39C", "ct_cloth": "#C8202A", "ct_cloth2": "#A3161F", "ct_emb": "#FFF4F0",
		"ct_lst": "#D2C0A8", "ct_lst2": "#BCA88E", "ct_crysd": "#6E8FE0", "ct_crysd2": "#9A84E8", "ct_slate": "#4A4650",
	},
	"w2": {  # Rift Shrine: dusk stone, purple cloth and rail, cyan light
		"ct_pave": "#9A8CA6", "ct_pave2": "#8A7C98", "ct_pave3": "#7C6E8C", "ct_paved": "#5E5272", "ct_wall": "#6A5E7E", "ct_wall2": "#544868",
		"ct_cap": "#8E80A0", "ct_gold": "#E8B23C", "ct_goldd": "#B07F22", "ct_red": "#5B2A9A", "ct_red2": "#3E1C70", "ct_fox": "#EEEAF4",
		"ct_fox2": "#D2CCE0", "ct_ear": "#8ADFEF", "ct_dark": "#1E1A2A", "ct_bark": "#3E2C3A", "ct_bl1": "#F08AC0", "ct_bl2": "#C860A8",
		"ct_bl3": "#FFC0E0", "ct_soil": "#3A3044", "ct_planter": "#7A6E8C", "ct_cloth": "#4A2380", "ct_cloth2": "#33175E", "ct_emb": "#8FF4FF",
		"ct_lst": "#968CA4", "ct_lst2": "#7E748E", "ct_crysd": "#2EA8C8", "ct_crysd2": "#7A4ACC", "ct_slate": "#2C2838",
	},
}
GLOWS = {
	"w1": {"Runes": ("#E83CC8", 2.2), "RunesSoft": ("#FF9BE6", 1.6), "LanternLight": ("#FFD460", 1.6), "CrystalBlue": ("#7FD0FF", 1.8),
		"CrystalLilac": ("#C7A8FF", 1.8), "RingLight": ("#FFD27A", 1.6)},
	"w2": {"Runes": ("#3CE6FF", 2.4), "RunesSoft": ("#B07CFF", 2.0), "LanternLight": ("#FFB765", 2.0), "CrystalBlue": ("#3CE6FF", 2.2),
		"CrystalLilac": ("#A070FF", 2.2), "RingLight": ("#9FF0FF", 1.8)},
}
ALTAR = {"w1": ("B", "AltarGreatLotus"), "w2": ("A", "AltarTwinRoof")}
FX_NOTES = {}  # locator name -> what the game puts there


class C(da.M):
	"""Court mesh: draft_altar's builder (prism, tube, ring3, gem, orb) in the court frame, never locked."""

	def __init__(self, name):
		super().__init__(name, False)
		self.matrix = Matrix.Identity(4)


# --- Small helpers --------------------------------------------------------------------------------------------------------
def polar(r, a, z=None):
	return (r * cos(a), r * sin(a)) if z is None else (r * cos(a), r * sin(a), z)


def front_ang(deg):
	"""Angle in radians of a direction `deg` degrees round from the front (-Y), positive toward +X."""
	return -math.pi / 2 + rad(deg)


def clip_x(poly, keep_right):
	"""Sutherland-Hodgman: the part of a convex 2D polygon with x >= XS (keep_right) or x <= -XS."""
	inside = (lambda p: p[0] >= XS) if keep_right else (lambda p: p[0] <= -XS)
	edge = XS if keep_right else -XS
	out = []
	for i in range(len(poly)):
		a, b = poly[i], poly[(i + 1) % len(poly)]
		if inside(a):
			out.append(a)
		if inside(a) != inside(b):
			t = (edge - a[0]) / (b[0] - a[0])
			out.append((edge, a[1] + (b[1] - a[1]) * t))
	return out


def cut(poly):
	"""Removes the stairs' slot (|x| < XS in the front half) from a 2D polygon."""
	cx, cy = sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)
	if cy >= 0 or all(abs(p[0]) >= XS for p in poly) and all((p[0] > 0) == (cx > 0) for p in poly):
		return poly
	return clip_x(poly, cx > 0)


def ring_sector(m, r0, r1, z0, z1, n, tops, wall=None, outer_wall=None, slot=True):
	"""An annulus r0..r1, top at z1; `tops` cycles per segment. wall: inner riser material (z0..z1); outer_wall likewise."""
	for k in range(n):
		a0, a1 = k / n * tau, (k + 1) / n * tau
		q = [polar(r0, a0), polar(r1, a0), polar(r1, a1), polar(r0, a1)]
		q = cut(q) if slot else q
		if len(q) >= 3 and tops:
			m.face([(x, y, z1) for x, y in q], tops[k % len(tops)])
		for r, mat, inward in ((r0, wall, True), (r1, outer_wall, False)):
			if not mat:
				continue
			seg = [polar(r, a0), polar(r, a1)]
			if slot:
				s2 = cut(seg + [seg[1], seg[0]])  # a degenerate quad clips like the segment
				if len(s2) < 2:
					continue
				xs = sorted(set(s2), key=lambda p: math.atan2(p[1], p[0]))
				seg = [xs[0], xs[-1]] if len(xs) >= 2 else seg
				if seg[0] == seg[1]:
					continue
			a, b = seg
			f = [(b[0], b[1], z0), (a[0], a[1], z0), (a[0], a[1], z1), (b[0], b[1], z1)] if inward else [(a[0], a[1], z0), (b[0], b[1], z0), (b[0], b[1], z1), (a[0], a[1], z1)]
			m.face(f, mat)


def ell(m, c, rx, ry, rz, material, n=10, rows=6):
	"""A faceted ellipsoid."""
	for i in range(rows):
		p0, p1 = math.pi * i / rows - math.pi / 2, math.pi * (i + 1) / rows - math.pi / 2
		pt = lambda p, k: (c[0] + rx * cos(p) * cos(k / n * tau), c[1] + ry * cos(p) * sin(k / n * tau), c[2] + rz * sin(p))
		for k in range(n):
			q = [pt(p0, k), pt(p0, k + 1), pt(p1, k + 1), pt(p1, k)]
			m.face(q[:3] if i == rows - 1 else ([q[0], q[2], q[3]] if i == 0 else q), material)


def blob(m, r, c, material, rnd, squash=0.8, jitter=0.18):
	"""A low faceted lump: icosphere, one subdivision (80 tris)."""
	bm = bmesh.new()
	bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1)
	cv = Vector(c)
	pts = {v.index: cv + Vector((v.co.x * r * (1 + rnd.uniform(-jitter, jitter)), v.co.y * r * (1 + rnd.uniform(-jitter, jitter)), v.co.z * r * squash * (1 + rnd.uniform(-jitter, jitter)))) for v in bm.verts}
	for f in bm.faces:
		m.face([pts[v.index] for v in f.verts], material)
	bm.free()


def lantern(m, x, y, z, s=1.0):
	"""bp.lantern_geo's stone lantern, in the court's palette."""
	for r, h, zz, mt, r2 in ((1.2, 0.6, 0, "ct_lst2", None), (0.55, 3.2, 0.6, "ct_lst", 0.45), (1.05, 0.4, 3.8, "ct_lst2", None), (0.8, 1.2, 4.2, "LanternLight", None), (1.5, 0.9, 5.4, "ct_lst", 0.3), (0.3, 0.4, 6.3, "ct_lst2", 0.1)):
		m.cyl(r * s, h * s, (x, y, z + zz * s), mt, n=6, r2=None if r2 is None else r2 * s)


# --- The court ------------------------------------------------------------------------------------------------------------
def floor(m):
	z = FLOOR_Z
	m.face([polar(10, k / 24 * tau, z) for k in range(24)], "ct_pave3")  # under the altar
	bands = ((10, 19, 24, ("ct_pave",)), (19, 24, 32, ("ct_pave2", "ct_pave")), (24, 28.4, 40, ("ct_pave",)), (28.8, 33, 48, ("ct_pave2", "ct_pave3")), (33.3, 36.5, 56, ("ct_pave",)), (36.8, R_FLOOR + 0.3, 60, ("ct_pave2",)))
	for r0, r1, n, tops in bands:
		ring_sector(m, r0, r1, z, z, n, tops, slot=False)
	ring_sector(m, 28.4, 28.8, z, z + 0.04, 48, ("ct_gold",), slot=False)  # gold inlay
	ring_sector(m, 33.0, 33.3, z, z, 56, ("ct_paved",), slot=False)
	ring_sector(m, 36.5, 36.8, z, z + 0.04, 60, ("ct_gold",), slot=False)
	# terrace: two steps, stone risers with gold nosing
	ring_sector(m, R_FLOOR, R_STEP, z, STEP1_Z, 64, ("ct_pave2", "ct_pave3"), wall="ct_wall")
	ring_sector(m, R_FLOOR, R_FLOOR + 0.35, STEP1_Z, STEP1_Z + 0.05, 64, ("ct_gold",))
	ring_sector(m, R_STEP, R_WALL, STEP1_Z, STEP2_Z, 64, ("ct_pave", "ct_pave2"), wall="ct_wall")
	ring_sector(m, R_STEP, R_STEP + 0.35, STEP2_Z, STEP2_Z + 0.05, 64, ("ct_gold",))
	# retaining wall: inner face, a gold band near the top, and the coping at plaza level
	ring_sector(m, R_WALL, R_WALL, STEP2_Z, -0.7, 64, None, wall="ct_wall2")
	ring_sector(m, R_WALL - 0.12, R_WALL, -0.7, -0.35, 64, ("ct_gold",), wall="ct_gold")
	ring_sector(m, R_WALL - 0.4, R_COPE, -0.35, 0.3, 64, ("ct_cap",), wall="ct_cap", outer_wall="ct_cap")
	# underground skirt and bottom (below the plaza, never seen): they close the court's underside, so the exporter needs no
	# back-face copies of the floor (owner 2026-11-30, "Trim to fit")
	ring_sector(m, R_COPE, R_COPE, FLOOR_Z - 1.0, -0.35, 64, None, outer_wall="ct_wall2", slot=False)
	m.face([polar(R_COPE, -k / 64 * tau, FLOOR_Z - 1.0) for k in range(64)], "ct_wall2")


def stairs(m):
	z = 0.0
	for i in range(N_STEPS):
		y0 = STAIR_TOP_Y + i * STAIR_RUN  # this tread's back edge (toward the plaza)
		top = -(i + 1) * SINK / N_STEPS
		y1 = y0 + STAIR_RUN
		h0 = top + SINK / N_STEPS  # the tread above
		hw = STAIR_W / 2
		tz = top + (0.01 if i == N_STEPS - 1 else 0.0)
		m.face([(-hw, y0, tz), (hw, y0, tz), (hw, y1, tz), (-hw, y1, tz)], "ct_pave")  # tread
		m.face([(-hw, y0, top), (hw, y0, top), (hw, y0, h0), (-hw, y0, h0)][::-1], "ct_wall")  # riser, facing the court
		m.box((STAIR_W - 0.6, 0.3, 0.08), (0, y0 + 0.15, top + 0.03), "ct_gold") if i else None
	# landing between the top step and the coping's arc, at plaza level
	a = math.asin(XS / R_COPE)
	arc = [polar(R_COPE - 0.01, -math.pi / 2 - a + 2 * a * k / 12) for k in range(13)]
	m.face([(x, y, 0.0) for x, y in [(XS, STAIR_TOP_Y)] + [(-XS, STAIR_TOP_Y)] + arc[1:-1]][::-1], "ct_pave3")
	# floor between the bottom step and the paved disc (at 50 wide the disc's edge curves away at the corners)
	yf = -math.sqrt(R_FLOOR**2 - XS**2)
	m.face([(-XS, STAIR_BOT_Y, FLOOR_Z + 0.02), (XS, STAIR_BOT_Y, FLOOR_Z + 0.02), (XS, yf, FLOOR_Z + 0.02), (-XS, yf, FLOOR_Z + 0.02)], "ct_pave2")
	# cheek walls: from the floor to the coping, capped, gold edge; a lantern on each end
	for s in (-1, 1):
		x = s * (STAIR_W / 2 + 0.75)
		yb = -math.sqrt(R_FLOOR**2 - XS**2)  # down to the paved disc, so the terrace's cut ends are covered
		yt = -math.sqrt(R_COPE**2 - (STAIR_W / 2 + 1.5) ** 2)
		m.box((1.5, yb - yt, 4.3), (x, (yb + yt) / 2, FLOOR_Z + 2.15), "ct_wall")
		m.box((1.9, yb - yt + 0.4, 0.4), (x, (yb + yt) / 2, 0.5), "ct_cap")
		m.box((1.95, yb - yt + 0.45, 0.12), (x, (yb + yt) / 2, 0.3), "ct_gold")
		m.cyl(1.1, 1.0, (x, yb - 0.6, 0.7), "ct_cap", n=8)
		lantern(m, x, yb - 0.6, 1.7, 0.8)


def railing(m):
	"""Low red railing on the coping; open over the stairs."""
	n = 30
	posts = []
	for k in range(n + 1):
		a = k / n * tau
		p = polar(R_RAIL, a)
		if p[1] < 0 and abs(p[0]) < XS + 0.2:
			posts.append(None)
			continue
		posts.append(p)
	for k in range(n):
		p, q = posts[k], posts[k + 1]
		if p is None:
			continue
		m.box((0.5, 0.5, RAIL_H + 0.25), (p[0], p[1], 0.3 + (RAIL_H + 0.25) / 2), "ct_red", rot=Matrix.Rotation(k / n * tau, 3, "Z"))
		if q is None:
			continue
		for h, w, mt in ((RAIL_H - 0.1, 0.34, "ct_red"), (1.1, 0.24, "ct_red2")):
			c = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, 0.3 + h)
			L = math.hypot(q[0] - p[0], q[1] - p[1])
			m.box((w, L, w), c, mt, rot=Matrix.Rotation(math.atan2(q[1] - p[1], q[0] - p[0]) - math.pi / 2, 3, "Z"))
	# the stair-head end posts are taller, gold capped
	for s in (-1, 1):
		x, y = s * (XS + 0.4), -math.sqrt(R_RAIL**2 - (XS + 0.4) ** 2)
		m.box((0.8, 0.8, RAIL_H + 1.2), (x, y, 0.3 + (RAIL_H + 1.2) / 2), "ct_red")
		m.gem((x, y, 0.3 + RAIL_H + 1.6), 0.6, 1.2, "ct_gold", 4)


def rune_circle(m, cx, cy, r, z=FLOOR_Z + 0.06, spin=0.0):
	"""Flat rune circle: two rings, 12 rune strokes between them, a hexagram in the middle. Abstract marks only."""
	pt = lambda rr, a: (cx + rr * cos(a + spin), cy + rr * sin(a + spin), z)
	n = 32
	for r0, r1, mt in ((r - 0.45, r, "Runes"), (r * 0.7 - 0.25, r * 0.7, "RunesSoft")):
		for k in range(n):
			a0, a1 = k / n * tau, (k + 1) / n * tau
			m.face([pt(r0, a0), pt(r1, a0), pt(r1, a1), pt(r0, a1)], mt)
	for k in range(12):  # strokes: alternating bar and chevron
		a = k / 12 * tau
		rm = (r * 0.7 + r - 0.45) / 2
		w = 0.18
		if k % 2:
			m.face([pt(rm - r * 0.1, a - w / r), pt(rm + r * 0.1, a - w / r), pt(rm + r * 0.1, a + w / r), pt(rm - r * 0.1, a + w / r)], "Runes")
		else:
			m.face([pt(rm - r * 0.08, a - 0.12), pt(rm + r * 0.1, a), pt(rm - r * 0.08, a + 0.12)], "Runes")
	for t in (0, 1):  # hexagram: two triangles of thin strips
		corners = [Vector(pt(r * 0.62, t * math.pi / 3 + k * tau / 3 + math.pi / 2)) for k in range(3)]
		for k in range(3):
			a, b = corners[k], corners[(k + 1) % 3]
			d = (b - a).normalized()
			nrm = Vector((-d.y, d.x, 0)) * 0.13
			m.face([a - nrm, b - nrm, b + nrm, a + nrm], "RunesSoft")
	FX_NOTES.setdefault("Fx_RuneSparkle", "rune-pulse sparkles: slow rising motes in the rune colour, pulse with the circle's glow (about 6 alive per circle)")


def orbit_ring(m, r, kind):
	"""A gold orbit ring about the origin, lying flat (the object's own transform tilts and places it)."""
	flat = Matrix.Rotation(math.pi / 2, 3, "X")
	if kind == "A":
		m.ring3((0, 0, 0), r, 0.55, "ct_gold", rot=flat, n=48, sides=6)
		m.ring3((0, 0, 0), r - 0.55, 0.2, "RingLight", rot=flat, n=48, sides=3)
		for k in range(6):
			a = k / 6 * tau
			m.gem((r * cos(a), r * sin(a), 0), 1.0, 2.6, "ct_goldd", 6)
	else:  # B: a double band with rungs, like a ladder hoop
		for dz in (-0.6, 0.6):
			m.tube([((r) * cos(k / 48 * tau), (r) * sin(k / 48 * tau), dz) for k in range(48)], 0.26, "ct_gold", 4, closed=True)
		for k in range(16):
			a = k / 16 * tau
			m.box((0.3, 0.5, 1.2), (r * cos(a), r * sin(a), 0), "ct_goldd", rot=Matrix.Rotation(a, 3, "Z"))
		for k in range(4):
			a = k / 4 * tau + tau / 8
			m.gem((r * cos(a), r * sin(a), 0), 0.8, 2.2, "RingLight", 4)


def kitsune(m, x, y, z, face_deg):
	"""A generic white fox guardian sitting on a short plinth, red collar and bib, gold bell. Not any known character."""
	A = 1 / cos(math.pi / 8)
	m.local = Matrix.Translation((x, y, z)) @ Matrix.Rotation(rad(face_deg), 4, "Z")
	m.prism(da.ngon(2.9 * A), 0, 0.5, "ct_lst2", "ct_lst2")
	m.prism(da.ngon(2.5 * A), 0.5, 2.6, "ct_lst", "ct_lst")
	m.prism(da.ngon(2.9 * A), 2.6, 3.0, "ct_gold", "ct_gold")
	m.prism(da.ngon(2.75 * A), 3.0, 3.3, "ct_lst2", "ct_lst2")
	b = 3.3  # fox base
	ell(m, (0, 0.7, b + 1.4), 1.8, 1.9, 1.5, "ct_fox", 8, 4)  # haunches
	ell(m, (0, 0.0, b + 3.1), 1.25, 1.2, 2.1, "ct_fox", 8, 4)  # torso
	ell(m, (0, -0.75, b + 2.8), 0.95, 0.7, 1.5, "ct_fox2", 6, 3)  # chest fluff
	for s in (-1, 1):
		m.tube([(s * 0.6, -0.95, b + 3.2), (s * 0.62, -1.25, b + 0.4)], 0.34, "ct_fox", 6)
		ell(m, (s * 0.62, -1.45, b + 0.3), 0.45, 0.6, 0.3, "ct_fox2", 6, 3)
		ell(m, (s * 1.3, -0.2, b + 0.4), 0.5, 0.9, 0.35, "ct_fox2", 6, 3)  # hind paws
	ell(m, (0, -0.35, b + 5.7), 1.15, 1.05, 0.95, "ct_fox", 10, 5)  # head
	m.tube([(0, -1.2, b + 5.55), (0, -2.55, b + 5.35)], 0.55, "ct_fox", 6, r1=0.18)  # snout
	m.orb((0, -2.6, b + 5.38), 0.2, "ct_dark", 6, 3)
	for s in (-1, 1):
		m.face([(s * 0.25, -0.3, b + 6.45), (s * 1.05, -0.05, b + 6.25), (s * 0.8, -0.15, b + 8.0)], "ct_fox")  # ear front
		m.face([(s * 0.4, -0.38, b + 6.5), (s * 0.9, -0.22, b + 6.38), (s * 0.78, -0.3, b + 7.55)], "ct_ear")
		m.face([(s * 1.05, -0.05, b + 6.25), (s * 0.25, -0.3, b + 6.45), (s * 0.65, 0.35, b + 6.45), ], "ct_fox2")
		m.face([(s * 0.25, -0.3, b + 6.45), (s * 0.65, 0.35, b + 6.45), (s * 0.8, -0.15, b + 8.0)], "ct_fox2")
		m.face([(s * 0.65, 0.35, b + 6.45), (s * 1.05, -0.05, b + 6.25), (s * 0.8, -0.15, b + 8.0)], "ct_fox2")
		m.box((0.55, 0.12, 0.14), (s * 0.48, -1.18, b + 5.95), "ct_dark", rot=Matrix.Rotation(s * rad(-18), 3, "Y"))  # closed eyes
		m.box((0.45, 0.1, 0.1), (s * 0.55, -1.1, b + 6.25), "ct_red", rot=Matrix.Rotation(s * rad(-30), 3, "Y"))  # brow mark
	# collar, bib and bell
	m.ring3((0, -0.25, b + 4.75), 1.0, 0.22, "ct_red", rot=Matrix.Rotation(math.pi / 2 - 0.25, 3, "X"), n=14, sides=4)
	m.face([(-0.95, -0.95, b + 4.55), (0.95, -0.95, b + 4.55), (0, -1.35, b + 3.1)], "ct_red")
	m.face([(0.95, -0.92, b + 4.55), (-0.95, -0.92, b + 4.55), (0, -1.32, b + 3.1)], "ct_red2")
	m.orb((0, -1.32, b + 4.35), 0.32, "ct_gold", 8, 4)
	# tail: up behind the back, plume tip
	m.tube([(0, 1.8, b + 0.9), (0.3, 2.9, b + 2.4), (0.5, 3.0, b + 4.4)], 0.55, "ct_fox", 6, r1=1.15)
	m.tube([(0.5, 3.0, b + 4.4), (0.4, 2.5, b + 6.2), (0.1, 1.6, b + 7.0)], 1.15, "ct_fox", 6, r1=0.2)
	m.orb((0.1, 1.55, b + 7.05), 0.45, "ct_fox2", 6, 3)
	m.local = Matrix.Identity(4)


def banner(m, x, y, z, face_ang):
	"""A tall red sakura banner on a gold-tipped pole; the cloth faces the court centre. Two-sided cloth."""
	m.local = Matrix.Translation((x, y, z)) @ Matrix.Rotation(face_ang, 4, "Z")
	H = 15.0
	m.cyl(0.9, 0.6, (0, 0, 0), "ct_lst2", n=8)
	m.cyl(0.32, H, (0, 0, 0.6), "ct_red2", n=6, r2=0.26)
	m.gem((0, 0, H + 1.2), 0.5, 1.5, "ct_gold", 4)
	m.box((5.0, 0.35, 0.35), (1.9, 0, H - 0.2), "ct_gold")
	x0, x1, top, bot = -0.3, 4.1, H - 0.4, H - 9.6
	outline = [(x0, top), (x1, top), (x1, bot), ((x0 + x1) / 2, bot + 1.3), (x0, bot)]
	front = [(x, -0.06, z) for x, z in outline]
	back = [(x, 0.06, z) for x, z in outline]
	def flat(pts, mat, out_y):
		"""One face in a plane y = const, wound so its front points along out_y (-1 or +1)."""
		p = [Vector(q) for q in pts]
		ny = (p[1] - p[0]).cross(p[2] - p[1]).y
		m.face(pts if ny * out_y > 0 else pts[::-1], mat)

	# a closed slab 0.12 thick with every face pointing out: no back face needs a copy at export (owner 2026-11-30, "Trim to fit")
	flat(front, "ct_cloth", -1)
	flat(back, "ct_cloth2", 1)
	for k in range(5):
		j = (k + 1) % 5
		q = [Vector(front[k]), Vector(front[j])]
		mid = (q[0] + q[1]) / 2
		quad = [front[k], front[j], back[j], back[k]]
		pv = [Vector(v) for v in quad]
		nrm = (pv[1] - pv[0]).cross(pv[2] - pv[1])
		centre = Vector(((x0 + x1) / 2, 0, (top + bot) / 2))
		m.face(quad if nrm.dot(mid - centre) > 0 else quad[::-1], "ct_cloth2")
	for side in (-0.09, 0.09):  # gold top band and a sakura emblem on both faces, 0.03 off the slab
		o = -1 if side < 0 else 1
		flat([(x0, side, top), (x1, side, top), (x1, side, top - 0.6), (x0, side, top - 0.6)], "ct_gold", o)
		cx, cz = (x0 + x1) / 2, top - 3.4
		for k in range(5):
			a = k / 5 * tau + math.pi / 2
			c = (cx + 0.75 * cos(a), side, cz + 0.75 * sin(a))
			flat([(cx, side, cz), (c[0] + 0.55 * cos(a - 0.9), side, c[2] + 0.55 * sin(a - 0.9)), (cx + 1.35 * cos(a), side, cz + 1.35 * sin(a)), (c[0] + 0.55 * cos(a + 0.9), side, c[2] + 0.55 * sin(a + 0.9))], "ct_emb", o)
		flat([(cx + 0.35 * cos(k / 5 * tau), side, cz + 0.35 * sin(k / 5 * tau)) for k in range(5)], "ct_gold", o)
	m.local = Matrix.Identity(4)


def tree(m, x, y, z, rnd, h=17.0, r=7.0):
	"""A compact sakura (cheaper than bp.sakura: 80-tri blobs)."""
	lean = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) * 0.6
	base = Vector((x, y, z))
	m.cyl(1.2, 0.5, (x, y, z), "ct_bark", n=7, r2=0.9)
	fork = base + Vector((0, 0, h * 0.5)) + lean
	m.tube([base, base + Vector((0, 0, h * 0.25)) + lean * 0.3, fork], 0.8, "ct_bark", 6, r1=0.55)
	n = 7
	for i in range(n):
		a = i / n * tau + rnd.uniform(-0.2, 0.2)
		rr = r * rnd.uniform(0.45, 0.75)
		tip = base + Vector((rr * cos(a), rr * sin(a), h * rnd.uniform(0.68, 0.86)))
		if i % 2 == 0:
			m.tube([fork, (fork + tip) / 2 + Vector((0, 0, 0.6)), tip], 0.4, "ct_bark", 5, r1=0.2)
		blob(m, r * rnd.uniform(0.42, 0.55), tip, rnd.choice(("ct_bl1", "ct_bl1", "ct_bl2", "ct_bl3")), rnd)
	blob(m, r * 0.62, base + Vector((0, 0, h * 0.88)), "ct_bl1", rnd)
	blob(m, r * 0.4, base + Vector((r * 0.15, -r * 0.1, h * 1.0)), "ct_bl3", rnd)


def crystal_planter(m, x, y, z, rnd):
	m.cyl(3.4, 0.5, (x, y, z), "ct_lst2", n=12)
	m.cyl(3.1, 1.4, (x, y, z + 0.5), "ct_planter", n=12, r2=3.3)
	m.cyl(3.45, 0.2, (x, y, z + 1.85), "ct_gold", n=12)  # a closed gold rim (no back faces to copy at export)
	m.cyl(3.0, 0.05, (x, y, z + 2.05), "ct_soil", n=12)
	shards = ((0, 0, 7.0, 1.2, 0, "CrystalBlue"), (1.3, 0.6, 4.6, 0.85, 18, "CrystalLilac"), (-1.2, 0.8, 5.0, 0.9, -16, "CrystalBlue"), (0.5, -1.4, 3.6, 0.75, 22, "ct_crysd2"), (-0.9, -1.1, 3.0, 0.7, -24, "ct_crysd"), (1.8, -0.6, 2.4, 0.55, 30, "ct_crysd"))
	for dx, dy, h, r, tilt, mt in shards:
		ax = Vector((dx, dy, 0)).normalized() if (dx or dy) else Vector((1, 0, 0))
		rot = Matrix.Rotation(rad(tilt), 4, Vector((-ax.y, ax.x, 0)))
		m.local = Matrix.Translation((x + dx, y + dy, z + 2.0)) @ rot
		m.cyl(r, h * 0.75, (0, 0, 0), mt, n=6, r2=r * 0.85)
		m.cyl(r * 0.85, h * 0.25, (0, 0, h * 0.75), mt, n=6, r2=0.0)
	m.local = Matrix.Identity(4)
	for k in range(5):  # small sakura tufts round the rim
		a = k / 5 * tau + 0.4
		blob(m, 0.8, (x + 2.6 * cos(a), y + 2.6 * sin(a), z + 2.2), "ct_bl1" if k % 2 else "ct_bl3", rnd, 0.7)


# --- Placement per world --------------------------------------------------------------------------------------------------
def court(world):
	"""Returns (static meshes {name: C}, moving parts [(C, matrix, note)], fx [(name, point, note)])."""
	rnd = random.Random(11)
	body = C("CourtBody")
	floor(body)
	stairs(body)
	railing(body)
	deco = C("CourtDressing")
	# rune circles: one in front of the altar, one each side; World 1 also rings the lotus base
	runes = C("CourtRunes")
	spots = [(0, -26.5, 6.0), (-26.0, -22.0, 4.5), (26.0, -22.0, 4.5)]
	if world == "w1":
		ring_sector(runes, 21.0, 21.6, FLOOR_Z, FLOOR_Z + 0.06, 48, ("Runes",), slot=False)
		ring_sector(runes, 22.4, 22.65, FLOOR_Z, FLOOR_Z + 0.06, 48, ("RunesSoft",), slot=False)
	for i, (x, y, r) in enumerate(spots):
		rune_circle(runes, x, y, r, spin=i * 0.3)
	# kitsune on the terrace's front corners, facing the stairs' axis and the spawn
	fox_a = 42
	for s in (-1, 1):
		p = polar(R_STEP + 0.3, front_ang(s * fox_a))
		kitsune(deco, p[0], p[1], STEP1_Z, s * 22)
	# stone lanterns on the upper terrace step
	for d in (64, 92, 150, 180, -64, -92, -150):
		p = polar(R_WALL - 2.2, front_ang(d))
		lantern(deco, p[0], p[1], STEP2_Z)
	for s in (-1, 1):  # at the stairs' foot
		lantern(deco, s * (STAIR_W / 2 - 2.0), STAIR_BOT_Y + 2.2, FLOOR_Z, 0.9)
	# two sakura trees on the terrace, left and right of the altar
	for s in (-1, 1):
		p = polar(R_STEP + 0.8, front_ang(s * 121))
		tree(deco, p[0], p[1], STEP1_Z, rnd)
	# red sakura banners on the rim, outside the railing
	for d in (38, 75, 112, 150, -38, -75, -112, -150):
		a = front_ang(d)
		p = polar(R_COPE + 1.6, a)
		banner(deco, p[0], p[1], 0.0, a + math.pi / 2)
	# crystal planters at the stair head (plaza level)
	for s in (-1, 1):
		crystal_planter(deco, s * 32.5, -55.0, 0.0, rnd)
	static = {"CourtBody": body, "CourtDressing": deco, "CourtRunes": runes}
	# moving parts: orbit rings
	if world == "w1":
		ring_a, ring_b = C("Move_RingA"), C("Move_RingB")
		orbit_ring(ring_a, 30.0, "A")
		orbit_ring(ring_b, 27.0, "B")
		ma = Matrix.Translation((0, 2.0, FLOOR_Z + 32.0)) @ Matrix.Rotation(rad(9), 4, "X")
		mb = Matrix.Translation((0, 2.0, FLOOR_Z + 38.5)) @ Matrix.Rotation(rad(-13), 4, "Y")
	else:
		ring_a, ring_b = C("Move_RingA"), C("Move_RingB")
		# the twin-roof stage is broad to its top (fan, pagodas): the rings ride above the pagoda roofs, round the fan
		orbit_ring(ring_a, 35.0, "A")
		orbit_ring(ring_b, 31.0, "B")
		ma = Matrix.Translation((0, 3.0, FLOOR_Z + 45.0)) @ Matrix.Rotation(rad(7), 4, "X")
		mb = Matrix.Translation((0, 3.0, FLOOR_Z + 52.0)) @ Matrix.Rotation(rad(-10), 4, "Y")
	moving = [
		(ring_a, ma, "turns about the court's vertical axis, one turn per 12 s (proposed); tilt kept"),
		(ring_b, mb, "turns the other way, one turn per 18 s (proposed); tilt kept"),
	]
	# Fx locators
	key = ALTAR[world][0]
	spot = Vector(da.CONCEPTS[key](False)[1]) + Vector((0, 0, FLOOR_Z))
	fx = [("Fx_PetalStream", spot - Vector((0, 0, 9)), "petal stream rising round the Mythic model: pink sakura petals spiralling up (radius 6-11, about 40 alive, 4 s life)" if world == "w1" else "petal stream rising round the Mythic model: pink and cyan petals spiralling up (about 40 alive)")]
	for i, (x, y, r) in enumerate(spots):
		fx.append(("Fx_RuneSparkle%d" % (i + 1), Vector((x, y, FLOOR_Z + 0.2)), FX_NOTES["Fx_RuneSparkle"]))
	for s, tag in ((-1, "L"), (1, "R")):
		fx.append(("Fx_CrystalGlint" + tag, Vector((s * 32.5, -55.0, 7.0)), "slow glints on the crystal tips (2-3 alive)"))
		p = polar(R_STEP + 0.8, front_ang(s * 121))
		fx.append(("Fx_TreePetals" + tag, Vector((p[0], p[1], 12.0)), "falling sakura petals under the tree (about 10 alive)"))
	return static, moving, fx


def tris(m):
	return sum(len(f) - 2 for f in m.f)


def box_of(ms):
	vs = [m.matrix @ v for m in ms for v in m.v]
	xs, ys, zs = zip(*vs)
	return (min(xs), max(xs)), (min(ys), max(ys)), (min(zs), max(zs))


# --- Scene and renders ----------------------------------------------------------------------------------------------------
def alpha_mat(name, colour, strength, alpha):
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	b.inputs["Base Color"].default_value = bp.rgb(colour)
	b.inputs["Emission Color"].default_value = bp.rgb(colour)
	b.inputs["Emission Strength"].default_value = strength
	b.inputs["Alpha"].default_value = alpha
	for attr, val in (("surface_render_method", "BLENDED"), ("blend_method", "BLEND")):
		try:
			setattr(m, attr, val)
		except (AttributeError, TypeError):
			pass
	return m


def solid(name, colour, emit=0.0):
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	b.inputs["Base Color"].default_value = bp.rgb(colour)
	b.inputs["Roughness"].default_value = 0.8
	if emit:
		b.inputs["Emission Color"].default_value = bp.rgb(colour)
		b.inputs["Emission Strength"].default_value = emit
	return m


def set_mat(ob, material):
	ob.data.materials.clear()
	ob.data.materials.append(material)
	ob.visible_shadow = False


def scene_setup(world):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bp._mats.clear()
	scene = bpy.context.scene
	try:
		scene.render.engine = "BLENDER_EEVEE"
	except TypeError as e:
		print("ENGINE", e)
	scene.render.resolution_x, scene.render.resolution_y = 1600, 900
	scene.render.image_settings.file_format = "JPEG"
	scene.render.image_settings.quality = 90
	scene.view_settings.view_transform = "Standard"
	if hasattr(scene, "eevee"):
		scene.eevee.taa_render_samples = 32
	w = bpy.data.worlds.new("Back")
	w.use_nodes = True
	bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
	bg.inputs["Color"].default_value = bp.rgb("#E9DADB" if world == "w1" else "#4E4270")
	bg.inputs["Strength"].default_value = 0.6 if world == "w1" else 0.55
	scene.world = w
	sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
	if world == "w1":
		sun.data.energy, sun.data.color = 2.6, (1.0, 0.86, 0.68)
		sun.rotation_euler = (rad(58), 0, rad(-30))
	else:
		sun.data.energy, sun.data.color = 2.2, bp.rgb("#FFB08A")[:3]
		sun.rotation_euler = (rad(70), 0, rad(-40))
	sun.data.angle = rad(4)
	scene.collection.objects.link(sun)
	fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "SUN"))
	fill.data.energy, fill.data.use_shadow = (0.8, False)
	fill.data.color = (1.0, 0.88, 0.86) if world == "w1" else bp.rgb("#7A9CFF")[:3]
	fill.rotation_euler = (rad(60), 0, rad(150))
	scene.collection.objects.link(fill)
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.clip_end = 3000
	scene.collection.objects.link(cam)
	scene.camera = cam
	return scene, cam


def plaza_ground(col, world, court_on=True):
	"""Preview only: the plaza floor round the court (or a whole disc for the 'before' shot)."""
	bp.PAL.update(pz1="#D6CAC6", pz2="#C2B2AE")
	g = C("Preview_Plaza")
	r0 = R_COPE if court_on else 0.0
	n = 72
	for k in range(n):
		a0, a1 = k / n * tau, (k + 1) / n * tau
		for ra, rb_, mt in ((r0, 70, "pz1"), (70, 73, "pz2"), (73, 160, "pz1")):
			q = [polar(ra, a0, 0), polar(rb_, a0, 0), polar(rb_, a1, 0), polar(ra, a1, 0)]
			g.face(q, mt)
	ob = g.build(col)
	ob.data.materials[0] = solid("PlazaPreview", "#D6CAC6" if world == "w1" else "#6E6680")
	if len(ob.data.materials) > 1:
		ob.data.materials[1] = solid("PlazaPreview2", "#C2B2AE" if world == "w1" else "#5E566E")
	return ob


def mythic_standin(col, spot, size, locked):
	"""Preview only: where the game stands the turning Mythic. A plain generic figure, no character."""
	s = C("Preview_Mythic")
	h = size
	s.cyl(h * 0.13, h * 0.42, (0, 0, -h * 0.5), "ct_fox2", n=8, r2=h * 0.1)  # legs/robe
	s.cyl(h * 0.17, h * 0.3, (0, 0, -h * 0.08), "ct_fox2", n=8, r2=h * 0.2)  # torso
	s.orb((0, 0, h * 0.34), h * 0.13, "ct_fox2", 10, 6)
	for x in (-1, 1):
		s.tube([(x * h * 0.2, 0, h * 0.18), (x * h * 0.32, -h * 0.05, -h * 0.12)], h * 0.05, "ct_fox2", 6)
	s.matrix = Matrix.Translation(spot)
	ob = s.build(col)
	set_mat(ob, solid("MythicStandIn", "#17151E" if locked else "#E9E2FF", 0 if locked else 0.6))
	ob.visible_shadow = True
	t = bpy.data.curves.new("MythicLabel", "FONT")
	t.body, t.size, t.align_x = "Mythic model (game)", 1.6, "CENTER"
	to = bpy.data.objects.new("Preview_MythicLabel", t)
	to.matrix_world = Matrix.Translation(spot + Vector((0, -12, h * 0.62))) @ Matrix.Rotation(math.pi / 2, 4, "X")
	to.data.materials.append(solid("LabelWhite", "#FFFFFF", 1.0))
	col.objects.link(to)
	return [ob, to]


def previews(col, world, fx, spot):
	"""Stand-ins for the particles: petals spiralling up, sparkles over the runes, ring motion arcs."""
	rnd = random.Random(3)
	p = C("Preview_Petals")
	for i in range(90):
		t = i / 90
		a = t * tau * 3.2 + rnd.uniform(-0.3, 0.3)
		r = rnd.uniform(6.5, 12)
		c = Vector((r * cos(a), r * sin(a), spot.z - 9 + t * 34 + rnd.uniform(-1, 1)))
		u = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))).normalized()
		v = u.orthogonal().normalized()
		s = rnd.uniform(0.35, 0.6)
		p.face([c + u * s, c + v * s * 0.6, c - u * s, c - v * s * 0.6], "ct_bl1")
	ob = p.build(col)
	set_mat(ob, alpha_mat("PetalFx", "#FF9CCB" if world == "w1" else "#9FE8FF", 1.2, 0.85))
	sp = C("Preview_Sparkles")
	for name, pt, _ in fx:
		if not name.startswith("Fx_RuneSparkle"):
			continue
		for i in range(10):
			c = pt + Vector((rnd.uniform(-4, 4), rnd.uniform(-4, 4), rnd.uniform(0.5, 4.5)))
			sp.gem(c, rnd.uniform(0.12, 0.25), rnd.uniform(0.6, 1.0), "Runes", 4)
	ob = sp.build(col)
	set_mat(ob, alpha_mat("SparkleFx", bp.GLOW["RunesSoft"][0], 3.0, 0.9))


def fx_empties(col, fx):
	for name, pt, note in fx:
		e = bpy.data.objects.new(name, None)
		e.empty_display_type, e.empty_display_size = "SPHERE", 1.0
		e.location = pt
		e["note"] = note
		col.objects.link(e)


def capsule(col, x, y, z, name, colour="#2F6FE0"):
	"""Preview: a 5-stud player stand-in."""
	c = C(name)
	c.cyl(0.9, 3.2, (0, 0, 0.9), "ct_dark", n=10)
	c.orb((0, 0, 0.9), 0.9, "ct_dark", 10, 4)
	c.orb((0, 0, 4.1), 0.9, "ct_dark", 10, 4)
	c.matrix = Matrix.Translation((x, y, z))
	ob = c.build(col)
	set_mat(ob, solid("Capsule" + colour, colour))
	ob.visible_shadow = True
	return ob


def build_scene(world, locked=False, court_on=True, motion=False, altar_parts=None):
	"""motion: the court without its moving parts (rings, rune circles) and particle stand-ins: altar_motion.py keys them.
	altar_parts: the approved altar's meshes to stand (altar_motion.py passes them with its cut pieces taken out)."""
	scene, cam = scene_setup(world)
	bp.PAL.update(da.ALT_PAL)
	bp.GLOW.update(da.ALT_GLOW)
	bp.PAL.update(PAL[world])
	bp.GLOW.update(GLOWS[world])
	col = bpy.data.collections.new("AltarCourt")
	scene.collection.children.link(col)
	key, name = ALTAR[world]
	parts, spot, size, info = da.CONCEPTS[key](locked)
	if altar_parts is not None:
		parts = altar_parts
	shift = Matrix.Translation((0, 0, FLOOR_Z if court_on else 0.0))
	altar_obs = []
	for p in parts:
		if p.f:
			p.matrix = shift.copy()
			altar_obs.append(p.build(col))
	spot_w = shift @ Vector(spot)
	mythic_standin(col, spot_w, size, locked)
	plaza_ground(col, world, court_on)
	out = {"altar": parts, "spot": spot_w, "static": {}, "moving": [], "fx": []}
	if court_on:
		static, moving, fx = court(world)
		if motion:
			static.pop("CourtRunes")
			moving = []
		for m in static.values():
			m.build(col)
		for m, mtx, note in moving:
			m.matrix = mtx
			ob = m.build(col)
			ob["note"] = note
		fx_empties(col, fx)
		if not locked and not motion:
			previews(col, world, fx, spot_w)
		out.update(static=static, moving=moving, fx=fx)
	if world == "w2":
		for x, y in ((-30, -40), (30, -40), (0, 30)):
			lt = bpy.data.objects.new("CyanFill", bpy.data.lights.new("CyanFill", "POINT"))
			lt.data.energy, lt.data.color, lt.data.shadow_soft_size = 30000, bp.rgb("#3CE6FF")[:3], 4
			lt.location = (x, y, 30)
			col.objects.link(lt)
	if not locked:
		lt = bpy.data.objects.new("AltarGlow", bpy.data.lights.new("AltarGlow", "POINT"))
		lt.data.energy, lt.data.color, lt.data.shadow_soft_size = 9000, bp.rgb("#FF8AD0" if world == "w1" else "#B07CFF")[:3], 3
		lt.location = spot_w + Vector((0, -14, 2))
		lt.data.use_shadow = False
		col.objects.link(lt)
	return scene, cam, out


def look(cam, eye, at, lens=None, ortho=None, clip=0.3):
	cam.location = Vector(eye)
	cam.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
	cam.data.clip_start = clip
	if ortho:
		cam.data.type, cam.data.ortho_scale = "ORTHO", ortho
	else:
		cam.data.type = "PERSP"
		cam.data.lens = lens or 30


def shot(scene, name, res=(1600, 900)):
	scene.render.resolution_x, scene.render.resolution_y = res
	scene.render.filepath = os.path.join(OUT, name + ".jpg")
	bpy.ops.render.render(write_still=True)
	print("SHOT", name, flush=True)


HERO = {"w1": ((44, -112, 38), (0, -4, 6), 24), "w2": ((48, -124, 42), (0, -4, 13), 22)}


def label(col, txt, pos, size=2.2, rot_x=math.pi / 2, rot_z=0.0, colour="#1E1A2A"):
	t = bpy.data.curves.new("L", "FONT")
	t.body, t.size, t.align_x = txt, size, "CENTER"
	ob = bpy.data.objects.new("Preview_Label", t)
	ob.matrix_world = Matrix.Translation(pos) @ Matrix.Rotation(rot_z, 4, "Z") @ Matrix.Rotation(rot_x, 4, "X")
	ob.data.materials.append(solid("Lbl" + colour, colour, 0.4))
	ob.visible_shadow = False
	col.objects.link(ob)
	return ob


def section_fill(col, x=-0.05):
	"""Preview: the earth's cut face at x, so the section reads as solid ground."""
	prof = [(-150, 0), (STAIR_TOP_Y - 4.5, 0), (STAIR_TOP_Y, 0)]
	for i in range(N_STEPS):
		y0 = STAIR_TOP_Y + i * STAIR_RUN
		top = -(i + 1) * SINK / N_STEPS
		prof += [(y0, top), (y0 + STAIR_RUN, top)]
	prof += [(R_FLOOR, FLOOR_Z), (R_FLOOR, STEP1_Z), (R_STEP, STEP1_Z), (R_STEP, STEP2_Z), (R_WALL, STEP2_Z), (R_WALL, 0.3), (R_COPE, 0.3), (R_COPE, 0), (150, 0)]
	prof = [(-150, -14)] + prof + [(150, -14)]
	s = C("Preview_Section")
	s.face([(x, y, z) for y, z in prof][::-1], "ct_soil")
	ob = s.build(col)
	set_mat(ob, solid("Earth", "#7A5A48"))
	return ob


def render_set(world, which):
	tag = world.upper()
	scene, cam, info = build_scene(world)
	col = bpy.data.collections["AltarCourt"]
	if "hero" in which:
		look(cam, *HERO[world][:2], lens=HERO[world][2])
		shot(scene, "%s_court_hero" % tag)
	if "top" in which:
		look(cam, (0, -0.01, 220), (0, 0, 0), ortho=124)
		shot(scene, "%s_court_top" % tag)
	if "section" in which:
		sf = section_fill(col)
		labels = [label(col, "plaza level (floor top)", (0.5, -62, -3.0), 2.0, rot_z=math.pi / 2, colour="#FFFFFF"), label(col, "court floor 4 studs down", (0.5, 0, -8.0), 2.0, rot_z=math.pi / 2, colour="#FFFFFF"), label(col, "8 steps x 0.5 rise, 1.4 run, 36 wide", (0.5, -38, -6.5), 1.2, rot_z=math.pi / 2, colour="#FFFFFF"), label(col, "terrace 2 steps, wall 2.8", (0.5, 45, -6.5), 1.2, rot_z=math.pi / 2, colour="#FFFFFF")]
		caps = [capsule(col, 0.0, -60, 0.0, "Preview_P1"), capsule(col, 0.0, -28, FLOOR_Z, "Preview_P2"), capsule(col, 0.0, 47, STEP2_Z, "Preview_P3")]
		look(cam, (200, 0, 8), (0, 0, 8), ortho=150, clip=199.0)
		shot(scene, "%s_court_section" % tag)
		look(cam, (200, -30, 2), (0, -30, 2), ortho=48, clip=199.0)
		shot(scene, "%s_court_section_stairs" % tag)
		for o in [sf] + labels + caps:
			bpy.data.objects.remove(o)
	if "scale" in which:
		pts = [(-6, -61, 0), (4, -63, 0), (-2, -41.5, -2.0), (9, -31, FLOOR_Z), (-14, -27, FLOOR_Z), (30, -36, STEP2_Z), (22, -20, FLOOR_Z), (-24, 1, STEP1_Z)]
		caps = [capsule(col, x, y, z, "Preview_Player%d" % i) for i, (x, y, z) in enumerate(pts)]
		look(cam, (24, -86, 16), (0, -20, 2), lens=24)
		shot(scene, "%s_court_scale" % tag)
		for o in caps:
			bpy.data.objects.remove(o)
	if "turntable" in which:
		frames = []
		for i, d in enumerate((0, 90, 180, 270)):
			a = front_ang(d)
			e = Vector((130 * cos(a), 130 * sin(a), 60))
			look(cam, e, (0, 0, 6), lens=26)
			name = "%s_tt%d" % (tag, i)
			shot(scene, name, (800, 450))
			frames.append(os.path.join(OUT, name + ".jpg"))
		sheet = os.path.join(OUT, "%s_court_turntable.jpg" % tag)
		os.system("ffmpeg -v error -y -i %s -i %s -i %s -i %s -filter_complex '[0][1]hstack[a];[2][3]hstack[b];[a][b]vstack' %s" % (*frames, sheet))
		for f in frames:
			os.remove(f)
	if "before" in which:
		# after: the court, from the hero camera; before: the altar alone on a flat plaza, same camera
		look(cam, *HERO[world][:2], lens=HERO[world][2])
		shot(scene, "%s_after" % tag)
		scene, cam, _ = build_scene(world, court_on=False)
		look(cam, *HERO[world][:2], lens=HERO[world][2])
		shot(scene, "%s_before" % tag)
		ba = os.path.join(OUT, "%s_court_before_after.jpg" % tag)
		b, a = os.path.join(OUT, "%s_before.jpg" % tag), os.path.join(OUT, "%s_after.jpg" % tag)
		os.system("ffmpeg -v error -y -i %s -i %s -filter_complex \"[0]scale=800:450,drawtext=text='BEFORE (current altar)':x=20:y=20:fontsize=28:fontcolor=white:box=1:boxcolor=black@0.5[x];[1]scale=800:450,drawtext=text='AFTER (expanded court)':x=20:y=20:fontsize=28:fontcolor=white:box=1:boxcolor=black@0.5[y];[x][y]hstack\" %s" % (b, a, ba))
		for f in (a, b):
			os.remove(f)


def report(world):
	bp.PAL.update(da.ALT_PAL)
	bp.GLOW.update(da.ALT_GLOW)
	bp.PAL.update(PAL[world])
	bp.GLOW.update(GLOWS[world])
	static, moving, fx = court(world)
	key, name = ALTAR[world]
	parts = [p for p in da.CONCEPTS[key](False)[0] if p.f]
	for p in parts:
		p.matrix = Matrix.Translation((0, 0, FLOOR_Z))
	total = 0
	for n, m in static.items():
		print("REPORT %s %s tris %d" % (world, n, tris(m)))
		total += tris(m)
	for m, mtx, note in moving:
		m.matrix = mtx
		(x0, x1), (y0, y1), (z0, z1) = box_of([m])
		print("REPORT %s %s tris %d box %.1f x %.1f, z %.1f..%.1f" % (world, m.name, tris(m), x1 - x0, y1 - y0, z0, z1))
		total += tris(m)
	ms = list(static.values()) + [m for m, _, _ in moving]
	(x0, x1), (y0, y1), (z0, z1) = box_of(ms)
	used = sorted({m.mats[i] for m in ms for i in m.fm})
	body = [u for u in used if u not in bp.GLOW]
	glow = [u for u in used if u in bp.GLOW]
	print("REPORT %s additions tris %d (budget 13500, proposed) box %.1f x %.1f, z %.1f..%.1f; body colours %d %s; glow %s" % (world, total, x1 - x0, y1 - y0, z0, z1, len(body), body, glow))
	(ax0, ax1), (ay0, ay1), (az0, az1) = box_of(parts)
	print("REPORT %s altar %s tris %d (unchanged) box %.1f x %.1f, z %.1f..%.1f" % (world, name, sum(tris(p) for p in parts), ax1 - ax0, ay1 - ay0, az0, az1))
	for nme, pt, note in fx:
		print("FX %s %s (%.1f, %.1f, %.1f): %s" % (world, nme, pt.x, pt.y, pt.z, note))


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	world = "w2" if "w2" in argv else "w1"
	os.makedirs(OUT, exist_ok=True)
	if "report" in argv:
		report(world)
		return
	which = [a for a in argv if a in ("hero", "top", "section", "scale", "before", "turntable")] or ["hero", "top", "section", "scale", "before", "turntable"]
	render_set(world, which)


if __name__ == "__main__":
	main()
