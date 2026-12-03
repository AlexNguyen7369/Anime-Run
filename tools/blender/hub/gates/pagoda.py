"""The Race Start pagoda gate of the Sakura Dojo Hub (design doc 4.43 "Sakura Dojo Hub" item 1, WORLD_REDESIGN_SPEC 4.5):
a two-tier red and gold gate with upturned dark-slate eaves, a glowing sakura crest in the upper gable, the RACE START
banner board, checkered flags both sides, red sakura-crest banners and a thin toned neon line under the eaves.
46 wide (owner-approved, standing just ahead of the start pad), at most 12 deep with the eaves (assets/hub_draft/report.md).
The opening keeps the gyro portal motion (docs/PORTAL_MOTION_SPEC.md "gyro": rings about (0, 0, 9.3), outer radius 8.6)
with the sheet's motion unchanged: clear opening 22.4 wide and 19.8 tall.

Local frame: x right, -y front (toward the spawn and the carpet), +y the runners' way out to the pad and Track 1, z up,
floor top 0. Owner review round: renders only (render_gates.py), no export.
"""

import math
import os
import sys

from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "dressing"))
import hubkit as hk  # noqa: E402

M = hk.M
bp = hk.bp

WIDTH = 46.0
POST_X, POST_W = 12.6, 2.8  # main posts: inner faces at x +-11.2
WING_X, WING_W = 20.8, 1.6
BOARD_Z = (19.8, 24.2)  # the RACE START board: its bottom is the opening's clear height
GYRO_CZ, GYRO_R = 9.3, 8.6  # race_start.CZ and the Outer ring's radius
SIGN = {"Text": "RACE START", "At": (0, -2.95, 22.0), "Size": 2.7}  # game-side text (SurfaceGui / sign), drawn in the renders only


def _post(m, x, w, z0, z1, bands):
	m.box((w, w, z1 - z0), (x, 0, (z0 + z1) / 2), "h_red")
	for z in bands:
		m.box((w + 0.35, w + 0.35, 0.45), (x, 0, z), "h_gold")
	m.box((w * 0.18, w + 0.06, z1 - z0 - 1.0), (x, 0, (z0 + z1) / 2), "h_red2")  # a shadow groove down the middle of each face


def _base(m, x, s, h):
	m.box((s, s, h), (x, 0, h / 2), "h_stone")
	m.box((s + 0.3, s + 0.3, 0.3), (x, 0, h - 0.15), "h_stone3")
	m.box((s + 0.5, s + 0.5, 0.35), (x, 0, 0.17), "h_stone2")


def _banner(m, x, y, z0, z1, w):
	"""A red cloth with a V-cut foot, a gold rod and a pink sakura crest, hanging flat on a post face (front, -y)."""
	m.box((w + 0.8, 0.3, 0.3), (x, y + 0.1, z1 + 0.15), "h_gold")
	cloth = [(x - w / 2, z1), (x + w / 2, z1), (x + w / 2, z0 + 0.9), (x, z0), (x - w / 2, z0 + 0.9)]
	hk.prism(m, cloth, y - 0.15, y, "h_red")
	for z in (z1 - 0.5, z0 + 1.35):
		m.box((w - 0.3, 0.06, 0.16), (x, y - 0.17, z), "h_gold")
	hk.sakura_crest(m, (x, (z0 + z1) / 2 + 0.4), w * 0.36, y - 0.28, petal="h_pink3", centre="h_gold", depth=0.12)


def _flag(m, s):
	"""A checkered flag on a black pole, leaning out from the main post at the board's height."""
	a = Vector((s * (POST_X - 0.6), -2.9, 20.2))
	b = Vector((s * 17.4, -3.6, 26.0))
	m.beam(a, b, 0.28, "h_black", 6)
	m.cyl(0.3, 0.5, tuple(b), "h_gold", n=6, r2=0.0)
	u = (b - a).normalized()
	down = Vector((0, 0, -1))
	v = (down - u * down.dot(u)).normalized()
	cell = 1.05
	o = a + u * ((b - a).length - 4 * cell - 0.3) + Vector((0, -0.05, 0))
	hk.checker(m, o, u, v, 4, 3, cell)


def _dormer(m):
	"""The front gable on the upper roof: a red triangle with the glowing crest, slate slopes, gold barge boards."""
	y0, y1 = -5.2, -0.6
	apex, base, half = 36.6, 28.0, 8.8
	tri = [(-half, base), (half, base), (0, apex)]
	hk.prism(m, tri[::-1], y0, y1, "h_red", "h_slate2", "h_slate2")
	over = 0.7  # the slate slopes overhang the triangle
	for s in (-1, 1):
		top0, top1 = Vector((0, y0 - over, apex + 0.55)), Vector((0, y1, apex + 0.55))
		low0, low1 = Vector((s * (half + over * 1.2), y0 - over, base - 0.5)), Vector((s * (half + over * 1.2), y1, base - 0.5))
		q = [top0, low0, low1, top1] if s > 0 else [top0, top1, low1, low0]
		m.face(q, "h_slate")
		th = Vector((0, 0, -0.45))
		m.face([p + th for p in q][::-1], "h_slate2")
		m.beam(top0 + Vector((0, -0.15, 0.1)), low0 + Vector((0, -0.15, 0.1)), 0.55, "h_gold", 4)  # barge board
		m.beam(low0 + Vector((0, -0.15, 0.1)), low0 + Vector((s * 1.0, -0.25, 0.9)), 0.5, "h_gold", 4)  # upturned tip
	m.box((0.9, 1.0, 1.4), (0, y0 - over + 0.2, apex + 1.1), "h_gold")  # ridge ornament
	m.box((2.0, 0.4, 0.4), (0, y0 - 0.1, base + 0.3), "h_gold")
	hk.sakura_crest(m, (0, 31.3), 2.5, y0 - 0.35, petal="h_crest", centre="h_gold", depth=0.3, ring="h_gold")


def build():
	"""Returns (M, fx locators). The gyro rings are not part of this mesh (they are the portal motion's own pieces)."""
	m = M("RaceStartPagoda")
	# --- main posts and bases ---
	for s in (-1, 1):
		_base(m, s * POST_X, 4.2, 1.6)
		_post(m, s * POST_X, POST_W, 1.6, 26.0, (2.2, 18.8, 25.2))
		_base(m, s * WING_X, 2.6, 1.2)
		_post(m, s * WING_X, WING_W, 1.2, 16.8, (1.7, 15.0))
		m.box((WING_X - POST_X - 1.0, 1.4, 1.0), (s * (POST_X + WING_X) / 2, 0, 15.9), "h_red")  # wing beam
		m.box((WING_X - POST_X - 1.0, 1.0, 0.5), (s * (POST_X + WING_X) / 2, 0, 6.0), "h_red2")  # low wing rail
		for k in range(3):  # lattice bars between the wing rail and the beam
			x = s * (POST_X + 2.2 + k * 2.3)
			m.box((0.3, 0.3, 9.4), (x, 0, 10.9), "h_red2")
	# --- the RACE START board (front) and a plain panel (back) ---
	zb0, zb1 = BOARD_Z
	m.box((23.4, 0.5, zb1 - zb0 + 0.8), (0, -2.25, (zb0 + zb1) / 2), "h_gold")
	m.box((22.2, 0.6, zb1 - zb0), (0, -2.55, (zb0 + zb1) / 2), "h_board")
	m.box((22.6, 0.5, zb1 - zb0 + 0.6), (0, 2.2, (zb0 + zb1) / 2), "h_gold2")
	m.box((21.8, 0.5, zb1 - zb0 - 0.2), (0, 2.45, (zb0 + zb1) / 2), "h_red")
	m.box((2 * POST_X - POST_W, 1.2, zb1 - zb0), (0, 0, (zb0 + zb1) / 2), "h_red2")  # the board's core between the posts
	# --- tie beam, bracket band ---
	m.box((34.0, 3.0, 1.4), (0, 0, 25.0), "h_red")
	for s in (-1, 1):
		m.box((0.7, 3.2, 1.6), (s * 17.0, 0, 25.0), "h_gold")
	m.box((30.0, 3.4, 1.0), (0, 0, 26.2), "h_wood2")
	for k in range(-4, 5):
		for y in (-1.8, 1.8):
			m.box((1.0, 0.4, 0.8), (k * 3.3, y, 26.2), "h_gold")
	# --- the upper roof (tier 1) and its front gable with the crest ---
	m.roof(0, 0, 26.7, 40.0, 10.6, 6.6, "h_slate", ridge=0.55, lift=2.4, trim="h_gold", hip_rings=3)
	_dormer(m)
	# --- the lower roofs (tier 2) over the wings ---
	for s in (-1, 1):
		m.roof(s * 17.6, 0, 16.7, 10.4, 9.6, 3.0, "h_slate", ridge=0.3, lift=1.5, trim="h_gold", hip_rings=2)
	# --- thin toned neon line under the eaves (front and back) ---
	for y in (-1, 1):
		m.box((33.0, 0.16, 0.16), (0, y * 4.7, 26.05), "h_neon")
		for s in (-1, 1):
			m.box((8.6, 0.16, 0.16), (s * 17.6, y * 4.3, 16.1), "h_neon")
	# --- lanterns under the eaves ---
	for s in (-1, 1):
		for x in (16.2, 19.0):
			hk.hang_lantern(m, s * x, -3.4, 16.3)
		hk.hang_lantern(m, s * 19.4, -3.9, 26.0, s=1.05)
	# --- banners and flags ---
	for s in (-1, 1):
		_banner(m, s * POST_X, -1.45, 6.8, 15.2, 2.3)
		_banner(m, s * WING_X, -0.85, 7.0, 14.2, 1.5)
		_flag(m, s)
	fx = [
		("Fx_CrestGlow", (0.0, -6.4, 31.3), "a soft pulse and a few sparkles on the crest (client, off under REDUCED EFFECTS)"),
		("Fx_PetalsL", (-14.0, -4.0, 30.0), "sakura petals drifting off the upper roof (client)"),
		("Fx_PetalsR", (14.0, -4.0, 30.0), "sakura petals drifting off the upper roof (client)"),
	]
	return m, fx


# --- the gyro rings (read-only: built from tools/blender/portals/race_start.py and its sheet, never edited) ---
def gyro_meshes(t=0.7):
	"""The approved gyro's three rings at time t of the sheet (0.7 s: locked flat, one eye), in the gate's frame.
	Returns [M]: one per shard, named Gyro_<piece>."""
	import motion
	import race_start as rs
	import stage

	for n, (c, k) in rs.FX.items():
		bp.GLOW[n] = (c, k)
	sheet = rs.gyro()
	e = motion.env(sheet, t)
	out = []
	for p in sheet["pieces"]:
		if not p["name"].startswith(("Outer", "Middle", "Inner")):
			continue
		pos, q, sc = motion.pose(p, t, e)[:3]
		g = stage.mesh_of("Gyro_" + p["name"], p["mesh"])
		g.matrix = Matrix.Translation(Vector(pos)) @ Quaternion(q).to_matrix().to_4x4()
		out.append(g)
	return out
