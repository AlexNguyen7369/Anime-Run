"""The two raised gate terraces of the Sakura Dojo Hub (design doc 4.43 "Sakura Dojo Hub" items 1, 8 and 9,
WORLD_REDESIGN_SPEC 4.5): the Boss Gate terrace (ahead-left, top +8, about 40 x 30, stairs toward the spawn, purple-flame
braziers, red railings; a komainu pair from the dressing kit at the stair foot) and the World Portal terrace (ahead-right,
top 6, owner-approved lower; 38 wide; stairs; red railings). The approved gates stand on them unchanged, built by their
own scripts (tools/blender/plaza/build_gate_boss.py, build_gate_world.py; imported, never edited).

Local frame: x right, -y front (the stairs, toward the spawn), z up, plateau floor top 0. The gate stands at (0, 0, TOP)
facing -y. Owner review round: renders only (render_gates.py), no export.
"""

import math
import os
import sys

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "dressing"))
import hubkit as hk  # noqa: E402

M = hk.M
bp = hk.bp

# Proposed sizes. The approved gates' own daises are 35.2 x 29.6 (boss) and 35.6 x 29.6 (world): the low octagonal step
# reaches y +-14.8, the gate body above it +-10.4 / +-7.2. A top 30 deep carries either whole.
BOSS = {"W": 40.0, "D": 30.0, "TOP": 8.0, "STAIR_W": 16.0, "STEPS": 10}
WORLD = {"W": 38.0, "D": 30.0, "TOP": 6.0, "STAIR_W": 14.0, "STEPS": 8}
RUN = 1.2  # stair tread depth


def railing(m, a, b, z0=0.0, z1=None, post_at_start=True, post_at_end=True):
	"""A low red railing from a to b (x, y), its foot rising from z0 to z1 (a stair rail when they differ): top rail,
	mid rail, balusters about every 4 studs, posts with gold caps at the ends."""
	z1 = z0 if z1 is None else z1
	A, B = Vector((a[0], a[1], z0)), Vector((b[0], b[1], z1))
	L = (B - A).length
	n = max(1, round(L / 4))
	up = Vector((0, 0, 1))
	m.beam(A + up * 2.55, B + up * 2.55, 0.42, "h_red", 4)
	m.beam(A + up * 1.3, B + up * 1.3, 0.26, "h_red2", 4)
	for k in range(1, n):
		p = A.lerp(B, k / n)
		m.box((0.28, 0.28, 2.5), (p.x, p.y, p.z + 1.25), "h_red")
	for p, on in ((A, post_at_start), (B, post_at_end)):
		if on:
			m.box((0.7, 0.7, 2.9), (p.x, p.y, p.z + 1.45), "h_red")
			m.box((0.9, 0.9, 0.2), (p.x, p.y, p.z + 2.95), "h_gold")
			m.cyl(0.36, 0.45, (p.x, p.y, p.z + 3.05), "h_gold2", n=4, r2=0.0)


def _block(m, W, D, top, pilasters=True):
	"""The terrace: a warm-stone retaining block with a dark foot course, a pale coping and pilasters on the front."""
	m.box((W + 0.8, D + 0.8, 1.2), (0, 0, 0.6), "h_stone4")
	m.box((W, D, top - 1.8), (0, 0, 1.2 + (top - 1.8) / 2), "h_stone2")
	m.box((W + 0.6, D + 0.6, 0.6), (0, 0, top - 0.3), "h_stone3")
	m.face([(-W / 2, -D / 2, top + 0.001), (W / 2, -D / 2, top + 0.001), (W / 2, D / 2, top + 0.001), (-W / 2, D / 2, top + 0.001)], "h_stone")
	if pilasters:
		for s in (-1, 1):
			for x in (W / 2 - 1.0, W / 2 - 6.5):
				m.box((1.6, 0.8, top - 1.8), (s * x, -D / 2 - 0.3, 1.2 + (top - 1.8) / 2), "h_stone")
			for y in (-D / 2 + 6, 0, D / 2 - 6):
				m.box((0.8, 1.6, top - 1.8), (s * (W / 2 + 0.3), y, 1.2 + (top - 1.8) / 2), "h_stone")
	for s in (-1, 1):  # a few courses scored into the face
		for z in (3.2, 5.4) if top > 6 else (3.4,):
			m.box((W + 0.04, 0.1, 0.12), (0, s * (D / 2 + 0.02), z), "h_stone4")


def _stairs(m, W, D, top, steps, sw):
	"""Straight stairs down the front toward the spawn, with stone cheek walls and red stair rails."""
	rise = top / steps
	y0 = -D / 2
	for j in range(1, steps + 1):
		depth = RUN
		y = y0 - (steps - j + 0.5) * RUN
		m.box((sw, depth, rise * j), (0, y, rise * j / 2), "h_stone3" if j % 2 else "h_stone")
		m.box((sw, 0.12, 0.1), (0, y - depth / 2 - 0.02, rise * j - 0.08), "h_gold2")  # a gold nosing line
	foot = y0 - steps * RUN
	for s in (-1, 1):
		x = s * (sw / 2 + 0.6)
		cheek = [(y0 + 0.5, top + 0.5), (foot, 1.0), (foot, 0.0), (y0 + 0.5, 0.0)]
		lo = [(x - 0.6, y, z) for y, z in cheek]
		hi = [(x + 0.6, y, z) for y, z in cheek]
		m.face(lo, "h_stone2")
		m.face(hi[::-1], "h_stone2")
		for k in range(4):
			m.face([lo[k], lo[(k + 1) % 4], hi[(k + 1) % 4], hi[k]], "h_stone3" if k == 0 else "h_stone2")
		railing(m, (x, y0 + 0.2), (x, foot + 0.4), top + 0.5, 1.0)
	return foot


def _edge_rails(m, W, D, top, sw):
	"""Railings round the terrace's top edge, open where the stairs come up."""
	e = 0.15
	x0, x1, y0, y1 = -W / 2 + e, W / 2 - e, -D / 2 + e, D / 2 - e
	gap = sw / 2 + 1.2
	railing(m, (x0, y0), (-gap, y0), top)
	railing(m, (gap, y0), (x1, y0), top)
	railing(m, (x0, y0), (x0, y1), top, post_at_start=False)
	railing(m, (x1, y0), (x1, y1), top, post_at_start=False)
	railing(m, (x0, y1), (x1, y1), top, post_at_start=False, post_at_end=False)


def brazier(m, x, y, z):
	"""A purple-flame brazier: a stone foot, a dark iron bowl on three legs with a gold rim, flat flame tongues (Glow)."""
	m.cyl(1.2, 0.5, (x, y, z), "h_stone4", n=8)
	for k in range(3):
		a = k / 3 * math.tau + math.pi / 6
		m.beam((x + math.cos(a) * 0.9, y + math.sin(a) * 0.9, z + 0.5), (x + math.cos(a) * 0.6, y + math.sin(a) * 0.6, z + 2.4), 0.3, "h_black", 4)
	m.cyl(0.7, 0.7, (x, y, z + 2.2), "h_black", n=8, r2=1.35)
	m.cyl(1.45, 0.2, (x, y, z + 2.9), "h_gold", n=8)
	for k, (h, w, rot) in enumerate(((3.6, 1.9, 0.0), (2.8, 1.5, 1.05), (3.1, 1.4, 2.1))):
		ca, sa = math.cos(rot), math.sin(rot)
		for kk, mat, sc in ((0, "h_flame", 1.0), (1, "h_flame2", 0.55)):
			base = Vector((x, y, z + 2.95))
			pts = [Vector((0, 0, 0)), Vector((w / 2 * sc, 0, h * 0.35 * sc)), Vector((0.15, 0, h * sc)), Vector((-w / 2 * sc, 0, h * 0.35 * sc))]
			pts = [base + Vector((p.x * ca, p.x * sa, p.z)) + Vector((-sa, ca, 0)) * (0.02 * kk) for p in pts]
			m.face(pts, mat)
			m.face(pts[::-1], mat)


def boss_terrace():
	"""Returns (M, fx, placements): the terrace mesh, its Fx locators, and kit copies placed with it (key, x, y, z, yaw)."""
	c = BOSS
	m = M("BossTerrace")
	_block(m, c["W"], c["D"], c["TOP"])
	foot = _stairs(m, c["W"], c["D"], c["TOP"], c["STEPS"], c["STAIR_W"])
	_edge_rails(m, c["W"], c["D"], c["TOP"], c["STAIR_W"])
	for s in (-1, 1):
		brazier(m, s * 17.2, -12.4, c["TOP"])
	fx = [
		("Fx_BrazierL", (-17.2, -12.4, c["TOP"] + 3.4), "purple flame flicker and rising violet embers (client)"),
		("Fx_BrazierR", (17.2, -12.4, c["TOP"] + 3.4), "purple flame flicker and rising violet embers (client)"),
	]
	place = [
		("KomainuL", -c["STAIR_W"] / 2 - 4.2, foot + 1.0, 0.0, 0.0),
		("KomainuR", c["STAIR_W"] / 2 + 4.2, foot + 1.0, 0.0, 0.0),
		("CrestBanner", -c["W"] / 2 + 1.6, c["D"] / 2 - 1.6, c["TOP"], 0.0),
		("CrestBanner", c["W"] / 2 - 1.6, c["D"] / 2 - 1.6, c["TOP"], 0.0),
		("SakuraBushB", -c["STAIR_W"] / 2 - 8.5, foot + 2.5, 0.0, 0.4),
		("SakuraBushA", c["STAIR_W"] / 2 + 8.0, foot + 2.0, 0.0, 1.1),
		("SakuraBushC", -c["W"] / 2 - 2.5, -4.0, 0.0, 1.5),
		("SakuraBushB", c["W"] / 2 + 2.6, -8.0, 0.0, 0.2),
	]
	return m, fx, place, foot


def world_terrace():
	c = WORLD
	m = M("WorldPortalTerrace")
	_block(m, c["W"], c["D"], c["TOP"])
	foot = _stairs(m, c["W"], c["D"], c["TOP"], c["STEPS"], c["STAIR_W"])
	_edge_rails(m, c["W"], c["D"], c["TOP"], c["STAIR_W"])
	place = [
		("StoneLanternA", -c["STAIR_W"] / 2 - 3.6, foot + 1.5, 0.0, 0.0),
		("StoneLanternA", c["STAIR_W"] / 2 + 3.6, foot + 1.5, 0.0, 0.0),
		("CrystalClusterI", -c["W"] / 2 + 2.4, c["D"] / 2 - 2.4, c["TOP"], 0.3),
		("CrystalClusterL", c["W"] / 2 - 2.4, c["D"] / 2 - 2.4, c["TOP"], 1.2),
		("SakuraBushA", -c["STAIR_W"] / 2 - 7.0, foot + 2.0, 0.0, 0.4),
		("SakuraBushC", c["STAIR_W"] / 2 + 7.5, foot + 2.6, 0.0, 1.1),
		("SakuraBushB", -c["W"] / 2 - 2.5, -6.0, 0.0, 1.5),
	]
	return m, [], place, foot


# --- the approved gates (read-only) ---
def boss_gate(closed=True):
	import build_gate_boss as bg  # noqa: F401  (its import adds the gate's palette)
	import draft_boss_gate as db

	return db.gate(closed, Matrix.Identity(4), 1.0, "BossGate")


def world_gate(locked=True, world=1):
	import build_gate_world  # noqa: F401
	import draft_gate as dg

	bp.GLOW.update(dg.COLOURS["violet" if world == 1 else "cyan"])  # violet: the gate to World 2; cyan: World 2's return gate
	g = dg.gate("B", locked)
	g.matrix = Matrix.Identity(4)
	return g
