"""Sakura Dojo Hub, set "boards": the 3 leaderboards on their shared plinth and the 3 gamepass pedestals in front of their
wall (design doc 4.43 "Sakura Dojo Hub" items 2 and 3, WORLD_REDESIGN_SPEC 4.5; sizes proposed). Owner review round:
renders only, no export, no upload.

Pieces (1 Blender unit = 1 stud, Z up, front faces -Y; each piece's origin is its own ground centre):
  Board_MoneyEarned, Board_Rolls, Board_RarestCharacter   gabled wooden frame, tiled roof, crown (gold, silver, bronze)
  Panel_MoneyEarned, Panel_Rolls, Panel_RarestCharacter   the flat cream part the game's SurfaceGui goes on (PANEL size)
  LeaderboardPlinth                                       shared stone plinth, 4 lanterns, crown-and-laurel plaque
  GamepassPedestal1..3                                    octagonal stone and gold plinths, aura ring Glow_aura_<colour>
  Move_Aura1..3                                           floating aura hoops (client spins them), own origin at the hoop
  GamepassWall                                            low stone wall, end lanterns, diamond-and-laurel crest
  Fx_* empties                                            particle locators (client effects), see FX
Renders put stand-ins for the Fx (sparkles, shimmer) and a mock of the panel's SurfaceGui (an image texture).

Headless:
  blender -b --factory-startup -P tools/blender/hub/boards/build_boards.py -- [--world 1|2] [--shots a,b,...] [--small]
      [--export DIR]   (also writes GLBs with tools/blender/plaza/piece_export.py into DIR, never build/plaza)
Writes assets/hub_pieces/boards/*.jpg, panel_mock_<Id>.png and stats_w<world>.json.
"""

import json
import math
import os
import subprocess
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender", "plaza"))
import build_plaza as bp  # noqa: E402  (M mesh builder, mat, palette)

ARGS = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []


def arg(name, default=None):
	return ARGS[ARGS.index(name) + 1] if name in ARGS else default


# --out: where the review renders, mocks and stats go (default the approved set's folder)
OUT = os.path.abspath(arg("--out", os.path.join(ROOT, "assets", "hub_pieces", "boards")))


WORLD = int(arg("--world", "1"))
SMALL = "--small" in ARGS
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

# --- Palette (one per set, flat colours; World 2 only swaps a few, design doc 4.47) ---
PAL = {
	"hb_stone": "#D9B3A8", "hb_stone2": "#C49E94", "hb_stone3": "#E8CFC6", "hb_joint": "#B38C82",
	"hb_slate": "#4A4650", "hb_slate2": "#5C5763", "hb_wood": "#8A5A2B", "hb_wood2": "#6B4220", "hb_wood3": "#A06A35",
	"hb_gold": "#F2B53A", "hb_gold2": "#C98E22", "hb_cream": "#F6ECD2", "hb_red": "#C8202A", "hb_silver": "#C9D1DA",
	"hb_bronze": "#C9814A", "hb_inset": "#6B5A55", "hb_gem": "#A85BE0", "hb_gem2": "#D9A8FF", "hb_plaque": "#7A1E2A",
	"hb_plaque2": "#4B2A6E", "hb_leaf": "#E0A02E",
}
GLOW = {
	"lamp": ("#FFD460", 1.2),  # the plaza's lantern glow name (PlazaLook LampLight keys on Glow_lamp)
	"trim": ("#FFC94A", 1.1),  # thin neon trim under the roofs (owner: "keep, toned to fit")
	"aura_purple": ("#A75BFF", 1.1), "aura_orange": ("#FF8A1E", 1.1), "aura_blue": ("#2F7BFF", 1.1),
}
if WORLD == 2:  # Rift Shrine: dusk, cyan accents (PlazaLook WORLD2, plaza_w2.py B)
	PAL.update({"hb_slate": "#3E3A55", "hb_slate2": "#4E4A68", "hb_plaque": "#2B2F6E"})
	GLOW.update({"trim": ("#3CE6FF", 1.4), "lamp": ("#FFB765", 1.6)})
bp.PAL.update(PAL)
bp.GLOW.update(GLOW)

BOARDS = [  # LeaderboardConfig.Boards, in sign order, read left to right from the spawn
	("MoneyEarned", "MONEY EARNED", "hb_gold"),
	("Rolls", "MOST ROLLS", "hb_silver"),
	("RarestCharacter", "RAREST CHARACTER", "hb_bronze"),
	# design doc 4.52 Ascension (owner 2026-12-09, art approved): the fourth board on the same plinth, a violet crown (the
	# set's gem colour, near ASCENSION_SPEC 9.4's rank 4 violet); --boards 3 builds the approved three-board row
	("Ascension", "HIGHEST ASCENSION", "hb_gem"),
]
BOARDS = BOARDS[: int(arg("--boards", str(len(BOARDS))))]
BOARD_W, BOARD_H = 14.0, 20.0  # proposed, WORLD_REDESIGN_SPEC 4.5
PANEL = (10.0, 0.2, 12.5)  # Panel_<Id>: width x depth x height (studs); centre in the board's frame below
PANEL_C = (0.0, -0.1, 7.85)
BOARD_STEP = 16.0  # board centres along the plinth
PLINTH_TOP = 3.4
PLAQUE_Z = 2.0  # plaque centre height on the plinth front
PED_ACROSS, PED_GAP = 7.0, 4.0  # octagons 7 across (flat to flat), 4 apart
PED_STEP = PED_ACROSS + PED_GAP
AURAS = ("aura_purple", "aura_orange", "aura_blue")
FX = {}  # name -> (location in the set frame, what goes there)


def rot_y(a):
	return Matrix.Rotation(a, 3, "Y")


def rot_z(a):
	return Matrix.Rotation(a, 3, "Z")


def prism(m, n, r0, r1, z0, z1, material, phase=None, c=(0, 0)):
	"""An n-sided prism (r = circumradius); with the default phase a flat side faces -Y."""
	ph = math.pi / n if phase is None else phase
	ph -= math.pi / 2
	lo = [(c[0] + r0 * math.cos(ph + k / n * math.tau), c[1] + r0 * math.sin(ph + k / n * math.tau), z0) for k in range(n)]
	hi = [(c[0] + r1 * math.cos(ph + k / n * math.tau), c[1] + r1 * math.sin(ph + k / n * math.tau), z1) for k in range(n)]
	for k in range(n):
		m.face([lo[k], lo[(k + 1) % n], hi[(k + 1) % n], hi[k]], material)
	m.face(lo[::-1], material)
	if r1 > 0:
		m.face(hi, material)


def ring_band(m, n, ri, ro, z0, z1, material, phase=None):
	"""A flat n-sided frame (inner and outer circumradius) between z0 and z1."""
	ph = (math.pi / n if phase is None else phase) - math.pi / 2
	pt = lambda r, k, z: (r * math.cos(ph + k / n * math.tau), r * math.sin(ph + k / n * math.tau), z)
	for k in range(n):
		j = (k + 1) % n
		m.face([pt(ri, k, z1), pt(ri, j, z1), pt(ro, j, z1), pt(ro, k, z1)], material)
		m.face([pt(ro, k, z0), pt(ro, j, z0), pt(ro, j, z1), pt(ro, k, z1)], material)
		m.face([pt(ri, j, z0), pt(ri, k, z0), pt(ri, k, z1), pt(ri, j, z1)], material)
		m.face([pt(ro, k, z0), pt(ri, k, z0), pt(ri, j, z0), pt(ro, j, z0)], material)


def disc_front(m, r, c, depth, material, n=8):
	"""A short n-sided disc standing upright, its face toward -Y."""
	cx, cy, cz = c
	ph = math.pi / n
	f = [(cx + r * math.cos(ph + k / n * math.tau), cy - depth, cz + r * math.sin(ph + k / n * math.tau)) for k in range(n)]
	b = [(p[0], cy, p[2]) for p in f]
	m.face(f, material)
	for k in range(n):
		j = (k + 1) % n
		m.face([f[k], b[k], b[j], f[j]], material)


def flat(m, a, b, w, material, y):
	"""A flat strip from a to b (x, z) at depth y, facing -Y: stems, leaves, joint lines."""
	d = Vector((b[0] - a[0], b[1] - a[1]))
	n = Vector((-d.y, d.x)).normalized() * w / 2
	pts = [(a[0] - n.x, a[1] - n.y), (b[0] - n.x, b[1] - n.y), (b[0] + n.x, b[1] + n.y), (a[0] + n.x, a[1] + n.y)]
	m.face([(x, y, z) for x, z in pts], material)


def leaf_face(m, q, d, length, width, material, y):
	"""A flat diamond leaf facing -Y, centred at q (x, z), pointing along d."""
	d = Vector(d).normalized()
	n = Vector((-d.y, d.x))
	pts = [q - d * length / 2, q - n * width / 2, q + d * length / 2, q + n * width / 2]
	m.face([(p.x, y, p.y) for p in pts], material)


def laurel(m, cx, cy, cz, r, material, leaves=7, side=1, leaf=(0.55, 0.24)):
	"""One laurel branch drawn flat on a plaque (front -Y): a stem arcing from below the centre up round its side, leaf
	pairs angled toward the tip. side 1 is the right-hand branch, -1 its mirror."""
	a0, a1 = math.radians(-100), math.radians(55)
	pt = lambda a: Vector((cx + side * r * math.cos(a), cz + r * math.sin(a)))
	for k in range(leaves):
		a, b = a0 + (a1 - a0) * k / leaves, a0 + (a1 - a0) * (k + 1) / leaves
		flat(m, pt(a), pt(b), 0.13, material, cy)
		p = pt(b)
		t = Vector((-side * math.sin(b), math.cos(b)))  # toward the tip
		o = Vector((side * math.cos(b), math.sin(b)))  # outward
		for s in (-1, 1):
			d = (t + s * 0.85 * o).normalized()
			leaf_face(m, p + d * leaf[0] * 0.5, d, leaf[0], leaf[1], material, cy - 0.01)
	leaf_face(m, pt(a1) + Vector((-side * math.sin(a1), math.cos(a1))) * leaf[0] * 0.45, (-side * math.sin(a1), math.cos(a1)), leaf[0], leaf[1], material, cy - 0.01)


def crown(m, c, material, s=1.0):
	"""A 5-point crown with a red front jewel; c is its base centre."""
	cx, cy, cz = c
	prism(m, 10, 0.95 * s, 0.95 * s, cz, cz + 0.55 * s, material, c=(cx, cy))
	prism(m, 10, 1.02 * s, 1.02 * s, cz, cz + 0.16 * s, material, c=(cx, cy))
	for k in range(5):
		a = -math.pi / 2 + k / 5 * math.tau
		px, py = cx + 0.8 * s * math.cos(a), cy + 0.8 * s * math.sin(a)
		prism(m, 4, 0.3 * s, 0.0, cz + 0.5 * s, cz + 1.35 * s, material, c=(px, py))
		m.box((0.2 * s, 0.2 * s, 0.2 * s), (px, py, cz + 1.4 * s), material, rot=rot_z(math.pi / 4))
	m.box((0.36 * s, 0.14 * s, 0.36 * s), (cx, cy - 0.98 * s, cz + 0.3 * s), "hb_red", rot=rot_y(math.pi / 4))


def lantern(m, x, y, z, s=1.0):
	"""A small stone lantern: base, post, glowing firebox, pyramid cap and finial. Returns its top."""
	prism(m, 6, 0.55 * s, 0.5 * s, z, z + 0.35 * s, "hb_stone2", c=(x, y))
	m.box((0.42 * s, 0.42 * s, 1.1 * s), (x, y, z + 0.9 * s), "hb_stone")
	m.box((1.05 * s, 1.05 * s, 0.18 * s), (x, y, z + 1.53 * s), "hb_stone2")
	m.box((0.78 * s, 0.78 * s, 0.75 * s), (x, y, z + 2.0 * s), "lamp")
	for sx in (-1, 1):
		for sy in (-1, 1):
			m.box((0.16 * s, 0.16 * s, 0.75 * s), (x + sx * 0.44 * s, y + sy * 0.44 * s, z + 2.0 * s), "hb_wood2")
	prism(m, 4, 0.95 * s, 0.12 * s, z + 2.38 * s, z + 2.9 * s, "hb_slate", phase=0, c=(x, y))
	m.box((0.2 * s, 0.2 * s, 0.3 * s), (x, y, z + 3.0 * s), "hb_gold")
	return z + 3.15 * s


# --- Leaderboards ---
def board(bid, crown_mat):
	"""One board in its own frame: origin at its bottom centre (on the plinth top)."""
	m = bp.M("Board_" + bid)
	hw = BOARD_W / 2
	# sill and feet
	m.box((13.2, 1.4, 1.0), (0, 0, 0.5), "hb_wood")
	m.box((13.4, 1.5, 0.18), (0, 0, 1.05), "hb_gold")
	for sx in (-1, 1):
		x = sx * 6.2
		m.box((0.95, 0.95, 15.0), (x, 0, 7.5), "hb_wood3")  # posts
		m.box((1.2, 1.2, 0.35), (x, 0, 0.18), "hb_gold2")
		m.box((1.15, 1.15, 0.3), (x, 0, 14.3), "hb_gold")
	# backing board and the gold frame round the panel (the panel itself is Panel_<Id>)
	m.box((11.5, 0.5, 13.4), (0, 0.25, 7.8), "hb_wood2")
	pw, ph = PANEL[0], PANEL[2]
	cz = PANEL_C[2]
	fw = 0.38
	m.box((pw + 2 * fw, 0.42, fw), (0, -0.14, cz + ph / 2 + fw / 2), "hb_gold")
	m.box((pw + 2 * fw, 0.42, fw), (0, -0.14, cz - ph / 2 - fw / 2), "hb_gold")
	for sx in (-1, 1):
		m.box((fw, 0.42, ph), (sx * (pw / 2 + fw / 2), -0.14, cz), "hb_gold")
	# header beam with the gold medallion in the board's crown colour
	m.box((13.8, 1.3, 1.1), (0, 0, 15.05), "hb_wood")
	m.box((13.9, 1.36, 0.16), (0, 0, 14.55), "hb_gold")
	# gable: front and back triangles, roof slabs, tile ribs, ridge, gold bargeboards, neon trim under the eaves
	ridge_z, eave_z = 18.1, 15.5
	gy0, gy1 = -1.0, 0.9
	for y, order in ((gy0, 1), (gy1, -1)):
		tri = [(-6.6, y, 15.6), (6.6, y, 15.6), (0, y, ridge_z - 0.1)]
		m.face(tri[::order], "hb_wood")
	run, rise = hw + 0.3, ridge_z - eave_z
	ang = math.atan2(rise, run)
	ln = math.hypot(run, rise)
	ry0, ry1 = -1.7, 1.5
	for sx in (-1, 1):
		mid = (sx * run / 2, (ry0 + ry1) / 2, (ridge_z + eave_z) / 2 + 0.2)
		m.box((ln + 0.2, ry1 - ry0, 0.5), mid, "hb_slate", rot=rot_y(sx * ang))
		for k in range(1, 5):  # tile courses
			t = k / 5
			px, pz = sx * run * t, ridge_z - rise * t + 0.42
			m.box((0.22, ry1 - ry0 + 0.06, 0.16), (px, (ry0 + ry1) / 2, pz), "hb_slate2", rot=rot_y(sx * ang))
		a, b = Vector((0, ry0 - 0.05, ridge_z + 0.3)), Vector((sx * (run + 0.25), ry0 - 0.05, eave_z + 0.12))
		m.beam(a, b, 0.4, "hb_gold")
		m.beam((sx * (run - 0.2), ry0 + 0.2, eave_z - 0.12), (sx * (run - 0.2), ry1 - 0.2, eave_z - 0.12), 0.12, "trim")
		m.box((0.5, 0.5, 0.5), (sx * (run + 0.2), ry0 - 0.05, eave_z + 0.05), "hb_gold", rot=rot_y(sx * ang))
	m.beam((0, ry0 - 0.1, ridge_z + 0.45), (0, ry1 + 0.1, ridge_z + 0.45), 0.5, "hb_slate2")
	m.beam((-run + 0.4, ry0 - 0.02, eave_z - 0.15), (run - 0.4, ry0 - 0.02, eave_z - 0.15), 0.1, "trim")
	disc_front(m, 0.75, (0, gy0, 16.4), 0.15, "hb_gold", n=8)
	disc_front(m, 0.45, (0, gy0 - 0.15, 16.4), 0.1, crown_mat, n=8)
	# crown on a gold knob at the ridge's front end
	m.box((0.9, 0.9, 0.35), (0, -0.9, ridge_z + 0.75), "hb_gold2")
	crown(m, (0, -0.9, ridge_z + 0.9), crown_mat, s=1.2)
	FX["Fx_CrownSparkle_" + bid] = ((0, -0.9, ridge_z + 2.0), "soft twinkle sparkles round the crown, a few per second")
	return m


def panel(bid):
	m = bp.M("Panel_" + bid)
	m.box(PANEL, PANEL_C, "hb_cream")
	return m


def plinth(n):
	m = bp.M("LeaderboardPlinth")
	w = BOARD_STEP * (n - 1) + BOARD_W + 4
	m.box((w + 2, 8.0, 0.7), (0, -0.5, 0.35), "hb_stone2")  # lower step
	m.box((w, 5.0, PLINTH_TOP - 0.7), (0, 0, (PLINTH_TOP + 0.7) / 2), "hb_stone")  # upper tier
	m.box((w + 0.3, 5.3, 0.2), (0, 0, PLINTH_TOP - 0.1), "hb_stone3")  # coping
	m.box((w + 0.32, 5.32, 0.14), (0, 0, PLINTH_TOP - 0.27), "hb_gold")
	for k in range(-6, 7):  # block joints on the front
		if abs(k) <= 1:
			continue  # behind the plaque
		flat(m, (k * w / 14, 0.85), (k * w / 14, PLINTH_TOP - 0.45), 0.1, "hb_joint", -2.52)
	flat(m, (-w / 2, 1.9), (w / 2, 1.9), 0.08, "hb_joint", -2.52)
	# shared plaque: gold frame, deep red field, a crown between two laurel branches (our own drawing)
	m.box((13.0, 0.3, 2.9), (0, -2.6, PLAQUE_Z), "hb_gold")
	m.box((12.4, 0.2, 2.4), (0, -2.75, PLAQUE_Z), "hb_plaque")
	crown(m, (0, -3.1, PLAQUE_Z - 0.75), "hb_gold", s=0.8)
	for side in (-1, 1):
		laurel(m, side * 0.35, -2.98, PLAQUE_Z - 0.05, 1.0, "hb_leaf", leaves=5, side=side, leaf=(0.42, 0.18))
		for k in range(3):  # gold studs along the field
			leaf_face(m, Vector((side * (4.0 + k * 0.95), PLAQUE_Z)), (1, 1), 0.36, 0.36, "hb_gold", -2.86)
	for x in [(k - (n - 1) / 2) * BOARD_STEP + d for k in range(n) for d in (-8,)] + [((n - 1) / 2) * BOARD_STEP + 8]:
		if abs(x) < 7.0:
			continue  # an even row puts a gap (and a lantern) at the centre: the plaque stands there
		lantern(m, x, -3.4, 0.7, s=1.0)
		FX["Fx_LanternGlow_%+.0f" % x] = ((x, -3.4, 2.0), "faint warm flicker (light only, shared with the plaza lanterns)")
	FX["Fx_PlaqueGlint"] = ((0, -3.1, PLAQUE_Z), "slow gold glint across the plaque, every few seconds")
	return m


# --- Gamepass pedestals ---
def pedestal(k):
	m = bp.M("GamepassPedestal%d" % (k + 1))
	R = lambda across: across / 2 / math.cos(math.pi / 8)  # circumradius of an octagon of the given flat width
	prism(m, 8, R(7.0), R(7.0), 0.0, 0.6, "hb_stone2")
	prism(m, 8, R(6.7), R(6.7), 0.6, 0.85, "hb_gold")
	prism(m, 8, R(6.3), R(6.3), 0.85, 1.9, "hb_stone")
	for j in range(8):  # dark inset panels on the faces
		a = -math.pi / 2 + j / 8 * math.tau
		d = 6.3 / 2 + 0.02
		c, t = Vector((d * math.cos(a), d * math.sin(a), 1.37)), Vector((-math.sin(a), math.cos(a), 0))
		m.face([c - t * 0.88 + Vector((0, 0, -0.33)), c + t * 0.88 + Vector((0, 0, -0.33)), c + t * 0.88 + Vector((0, 0, 0.33)), c - t * 0.88 + Vector((0, 0, 0.33))][::-1], "hb_inset")
	m.box((2.0, 0.1, 0.42), (0, -6.3 / 2 - 0.08, 1.37), "hb_gold")  # front nameplate: the side that faces the spawn
	prism(m, 8, R(6.85), R(6.85), 1.9, 2.15, "hb_gold")
	prism(m, 8, R(6.45), R(6.45), 2.15, 2.45, "hb_stone3")
	ring_band(m, 8, R(5.5), R(6.05), 2.45, 2.52, AURAS[k])  # the aura ring, inset in the top
	ring_band(m, 8, R(6.86), R(6.98), 1.97, 2.08, AURAS[k])  # a thin glowing line round the gold lip
	FX["Fx_AuraShimmer%d" % (k + 1)] = (((k - 1) * PED_STEP, 0, 3.6), "soft aura shimmer: slow rising wisps and motes in the ring's colour")
	return m


def aura_hoop(k):
	"""Move_Aura<N>: a thin floating hoop round the pedestal's top; its origin is the hoop's centre (client spins it)."""
	m = bp.M("Move_Aura%d" % (k + 1))
	n, r, w = 20, 2.75, 0.16
	tilt = Matrix.Rotation(math.radians(10), 3, "X")
	pts = lambda rr, z: [tilt @ Vector((rr * math.cos(j / n * math.tau), rr * math.sin(j / n * math.tau), z)) for j in range(n)]
	rings = [pts(r - w / 2, -w / 2), pts(r + w / 2, -w / 2), pts(r + w / 2, w / 2), pts(r - w / 2, w / 2)]
	for i in range(4):
		a, b = rings[i], rings[(i + 1) % 4]
		for j in range(n):
			jj = (j + 1) % n
			m.face([a[j], b[j], b[jj], a[jj]], AURAS[k])
	return m


def wall(n):
	m = bp.M("GamepassWall")
	w = PED_STEP * (n - 1) + PED_ACROSS + 9
	y = 6.2
	m.box((w, 1.4, 0.5), (0, y, 0.25), "hb_stone2")
	m.box((w - 0.4, 1.1, 3.3), (0, y, 0.5 + 1.65), "hb_stone")
	for k in range(-7, 8):
		if abs(k) <= 1:
			continue
		flat(m, (k * w / 16, 0.6), (k * w / 16, 3.7), 0.1, "hb_joint", y - 0.57)
	flat(m, (-w / 2 + 0.2, 2.1), (w / 2 - 0.2, 2.1), 0.08, "hb_joint", y - 0.57)
	m.box((w + 0.4, 1.9, 0.3), (0, y, 3.95), "hb_slate")  # tile coping
	m.box((w + 0.2, 1.2, 0.3), (0, y, 4.25), "hb_slate2")
	m.beam((-w / 2, y - 0.97, 3.78), (w / 2, y - 0.97, 3.78), 0.1, "trim")
	m.box((w + 0.5, 0.12, 0.14), (0, y - 0.95, 4.02), "hb_gold")
	for sx in (-1, 1):  # end posts with lanterns
		x = sx * (w / 2 + 0.6)
		m.box((1.6, 1.8, 4.2), (x, y, 2.1), "hb_stone2")
		m.box((1.9, 2.1, 0.25), (x, y, 4.3), "hb_gold")
		lantern(m, x, y, 4.42, s=0.8)
		FX["Fx_WallLantern%+d" % sx] = ((x, y, 6.0), "faint warm flicker (light only)")
	# crest: gold frame, purple field, a diamond between two laurel branches (our own drawing)
	cz = 5.6
	m.box((9.6, 1.0, 3.6), (0, y, cz), "hb_gold")
	m.box((9.0, 0.3, 3.0), (0, y - 0.6, cz), "hb_plaque2")
	gem_front(m, (0, y - 0.75, cz + 0.05), 1.15)
	for side in (-1, 1):
		laurel(m, side * 0.6, y - 0.78, cz - 0.1, 1.35, "hb_leaf", leaves=6, side=side, leaf=(0.5, 0.22))
	m.box((2.6, 1.1, 0.4), (0, y, cz + 2.0), "hb_gold2")
	m.box((0.6, 0.6, 0.6), (0, y, cz + 2.45), "hb_gold", rot=rot_y(math.pi / 4))
	FX["Fx_CrestSparkle"] = ((0, y - 1.2, cz + 0.1), "gem sparkle: a few star glints on the diamond")
	return m


def gem_front(m, c, s):
	"""A cut diamond seen from the front: faceted front fan toward -Y, flat back."""
	cx, cy, cz = c
	outline = [(-0.55, 0.45), (0.55, 0.45), (1.0, 0.05), (0.0, -1.05), (-1.0, 0.05)]
	pts = [Vector((cx + x * s, cy, cz + z * s)) for x, z in outline]
	tip = Vector((cx, cy - 0.45 * s, cz + 0.05 * s))
	table = [Vector((cx + x * s * 0.5, cy - 0.35 * s, cz + 0.32 * s)) for x in (-0.55, 0.55)]
	m.face([pts[0], pts[1], table[1], table[0]], "hb_gem2")
	m.face([table[0], table[1], tip], "hb_gem2")
	m.face([pts[1], pts[2], tip, table[1]], "hb_gem")
	m.face([pts[4], pts[0], table[0], tip], "hb_gem")
	m.face([pts[2], pts[3], tip], "hb_gem2")
	m.face([pts[3], pts[4], tip], "hb_gem")
	m.face(pts[::-1], "hb_gem")


# --- Panel mock (SurfaceGui stand-in for the renders) ---
MOCK_ROWS = {
	"MoneyEarned": ["$4.82Qa", "$1.37Qa", "$918T", "$402T", "$255T", "$97.1T", "$41.6T", "$8.20T", "$2.44T", "$615B"],
	"Rolls": ["48,210", "31,977", "25,004", "19,880", "12,345", "9,870", "7,402", "5,116", "3,090", "1,204"],
	"RarestCharacter": ["1 in 25M", "1 in 10M", "1 in 5M", "1 in 2.5M", "1 in 1M", "1 in 750K", "1 in 500K", "1 in 250K", "1 in 100K", "1 in 50K"],
	"Ascension": ["Rank 10", "Rank 9", "Rank 7", "Rank 6", "Rank 5", "Rank 4", "Rank 3", "Rank 3", "Rank 2", "Rank 1"],
}
CROWN_TXT = ["#9A6400", "#5A6472", "#8A4418"]
CROWN_BAR = ["#F5CF6E", "#CDD5DF", "#E8B48C"]
CROWN_BADGE = ["#E0A01E", "#8E99A8", "#B8692E"]
# Proposed SurfaceGui layout on the 10 x 12.5 panel (PixelsPerStud 50 -> 500 x 625 px), top to bottom:
LAYOUT = {"pad": 10, "title": 84, "gap": 8, "top": 68, "rest": 44}


def mock_panel(bid, title):
	"""Renders the panel's mock face to OUT/panel_mock_<Id>.png with an ortho camera; everything emissive."""
	import bmesh

	scene = bpy.context.scene
	made = []
	keep = (scene.render.resolution_x, scene.render.resolution_y, scene.camera, scene.render.filepath, scene.render.image_settings.file_format)
	org = Vector((5000, 5000, 0))
	W, H = 500, 625  # px; 1 px = 0.02 studs
	u = PANEL[0] / W

	def emis(hexc, name):
		mt = bpy.data.materials.new(name)
		mt.use_nodes = True
		nt = mt.node_tree
		for nd in list(nt.nodes):
			nt.nodes.remove(nd)
		e = nt.nodes.new("ShaderNodeEmission")
		e.inputs["Color"].default_value = bp.rgb(hexc)
		o = nt.nodes.new("ShaderNodeOutputMaterial")
		nt.links.new(e.outputs[0], o.inputs[0])
		return mt

	def rect(x0, y0, x1, y1, hexc, z=0.0, circle=False):
		me = bpy.data.meshes.new("mockrect")
		bm = bmesh.new()
		if circle:
			bmesh.ops.create_circle(bm, cap_ends=True, segments=24, radius=(x1 - x0) / 2 * u)
			for v in bm.verts:
				v.co += Vector(((x0 + x1) / 2 * u - PANEL[0] / 2, PANEL[2] / 2 - (y0 + y1) / 2 * u, z))
		else:
			vs = [bm.verts.new((x * u - PANEL[0] / 2, PANEL[2] / 2 - y * u, z)) for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
			bm.faces.new(vs[::-1])
		bm.to_mesh(me)
		bm.free()
		me.materials.append(emis(hexc, "mockm"))
		ob = bpy.data.objects.new("mockrect", me)
		ob.location = org
		scene.collection.objects.link(ob)
		made.append(ob)

	font = bpy.data.fonts.load(FONT, check_existing=True)

	def text(s, x, y, size, hexc, align="LEFT"):
		cu = bpy.data.curves.new("mocktxt", "FONT")
		cu.body, cu.font, cu.size = s, font, size * u
		cu.align_x, cu.align_y = align, "CENTER"
		cu.materials.append(emis(hexc, "mockt"))
		ob = bpy.data.objects.new("mocktxt", cu)
		ob.location = org + Vector((x * u - PANEL[0] / 2, PANEL[2] / 2 - y * u, 0.02))
		scene.collection.objects.link(ob)
		made.append(ob)

	L = LAYOUT
	rect(0, 0, W, H, "#F6ECD2", z=-0.01)
	rect(L["pad"], L["pad"], W - L["pad"], L["pad"] + L["title"], "#E3A532")
	rect(L["pad"] + 6, L["pad"] + 6, W - L["pad"] - 6, L["pad"] + L["title"] - 6, "#F2B53A", z=0.005)
	text(title, W / 2, L["pad"] + L["title"] / 2 + 2, 44 if len(title) < 14 else 36, "#4A2A12", "CENTER")
	y = L["pad"] + L["title"] + L["gap"]
	vals = MOCK_ROWS[bid]
	for i in range(10):
		h = L["top"] if i < 3 else L["rest"]
		cy = y + h / 2
		if i < 3:
			rect(L["pad"], y + 3, W - L["pad"], y + h - 3, CROWN_BAR[i])
			rect(L["pad"] + 8, cy - 25, L["pad"] + 58, cy + 25, CROWN_BADGE[i], z=0.005, circle=True)
			text("#%d" % (i + 1), L["pad"] + 33, cy + 1, 26, "#FFFFFF", "CENTER")
			text("Player%d" % (i + 1), L["pad"] + 72, cy + 1, 36, CROWN_TXT[i])
			text(vals[i], W - L["pad"] - 12, cy + 1, 34, CROWN_TXT[i], "RIGHT")
		else:
			if i % 2 == 1:
				rect(L["pad"], y + 2, W - L["pad"], y + h - 2, "#EFE2C4")
			text("#%d" % (i + 1), L["pad"] + 33, cy + 1, 25, "#7A5A3A", "CENTER")
			text("Player%d" % (i + 1), L["pad"] + 72, cy + 1, 27, "#5A3A1E")
			text(vals[i], W - L["pad"] - 12, cy + 1, 26, "#5A3A1E", "RIGHT")
		y += h
	cam = bpy.data.objects.new("MockCam", bpy.data.cameras.new("MockCam"))
	cam.data.type = "ORTHO"
	cam.data.ortho_scale = PANEL[2]
	cam.data.sensor_fit = "VERTICAL"
	cam.location = org + Vector((0, 0, 10))
	scene.collection.objects.link(cam)
	made.append(cam)
	scene.camera = cam
	scene.render.resolution_x, scene.render.resolution_y = W * 2, H * 2
	scene.render.image_settings.file_format = "PNG"
	path = os.path.join(OUT, "panel_mock_%s.png" % bid)
	scene.render.filepath = path
	hidden = [ob for ob in scene.objects if ob not in made and not ob.hide_render]
	for ob in hidden:
		ob.hide_render = True
	bpy.ops.render.render(write_still=True)
	for ob in hidden:
		ob.hide_render = False
	for ob in made:
		bpy.data.objects.remove(ob)
	scene.render.resolution_x, scene.render.resolution_y, scene.camera, scene.render.filepath, scene.render.image_settings.file_format = keep
	return path


def panel_material(path):
	mt = bpy.data.materials.new("PanelMock")
	mt.use_nodes = True
	nt = mt.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	tex = nt.nodes.new("ShaderNodeTexImage")
	tex.image = bpy.data.images.load(path)
	nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
	nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])  # a SurfaceGui is unlit (LightInfluence 0)
	bsdf.inputs["Emission Strength"].default_value = 0.2
	bsdf.inputs["Roughness"].default_value = 0.9
	return mt


def dress_panel(ob, path):
	"""Puts the mock on the panel object's front (-Y) face, with UVs."""
	me = ob.data
	me.materials.append(panel_material(path))
	uv = me.uv_layers.new(name="UVMap")
	x0, z0 = PANEL_C[0] - PANEL[0] / 2, PANEL_C[2] - PANEL[2] / 2
	for poly in me.polygons:
		if poly.normal.y < -0.9:
			poly.material_index = len(me.materials) - 1
			for li in poly.loop_indices:
				co = me.vertices[me.loops[li].vertex_index].co
				uv.data[li].uv = ((co.x - x0) / PANEL[0], (co.z - z0) / PANEL[2])


# --- Scene ---
def setup_scene():
	scene = bpy.context.scene
	for ob in list(scene.objects):
		bpy.data.objects.remove(ob)
	scene.render.engine = "BLENDER_EEVEE"
	scene.render.resolution_x, scene.render.resolution_y = (800, 450) if SMALL else (1600, 900)
	scene.render.image_settings.file_format = "JPEG"
	scene.render.image_settings.quality = 90
	scene.view_settings.view_transform = "Standard"
	try:
		scene.eevee.use_shadows = True
	except AttributeError:
		pass
	world = bpy.data.worlds.new("Back")
	world.use_nodes = True
	bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
	bg.inputs["Color"].default_value = bp.rgb("#EDE3E6" if WORLD == 1 else "#7A5AA8")
	bg.inputs["Strength"].default_value = 0.55 if WORLD == 1 else 0.5
	scene.world = world
	sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
	sun.data.energy = 2.6 if WORLD == 1 else 2.0
	sun.data.color = (1.0, 0.84, 0.66) if WORLD == 1 else (1.0, 0.69, 0.54)
	sun.data.angle = math.radians(6)
	sun.rotation_euler = (math.radians(58 if WORLD == 1 else 72), 0, math.radians(-35))
	scene.collection.objects.link(sun)
	ground = bpy.data.meshes.new("Ground")
	r = 400
	ground.from_pydata([(-r, -r, 0), (r, -r, 0), (r, r, 0), (-r, r, 0)], [], [(0, 1, 2, 3)])
	gm = bpy.data.materials.new("GroundM")
	gm.use_nodes = True
	b = next(n for n in gm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	b.inputs["Base Color"].default_value = bp.rgb("#CFCACC" if WORLD == 1 else "#5E5470")
	b.inputs["Roughness"].default_value = 1.0
	ground.materials.append(gm)
	g = bpy.data.objects.new("Ground", ground)
	g.location.z = -0.01
	scene.collection.objects.link(g)
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.clip_end = 3000
	scene.collection.objects.link(cam)
	scene.camera = cam
	return scene, cam


def glow_mat(name, hexc, strength, alpha):
	mt = bpy.data.materials.new(name)
	mt.use_nodes = True
	b = next(n for n in mt.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	b.inputs["Base Color"].default_value = bp.rgb(hexc)
	b.inputs["Emission Color"].default_value = bp.rgb(hexc)
	b.inputs["Emission Strength"].default_value = strength
	b.inputs["Alpha"].default_value = alpha
	try:
		mt.surface_render_method = "BLENDED"
	except AttributeError:
		pass
	return mt


def standin_sprites(col, centre, hexc, count, radius, z0, z1, size, seed, name):
	"""Render-only stand-in for a particle effect: small translucent glowing diamonds."""
	import random

	rnd = random.Random(seed)
	mt = glow_mat(name + "M", hexc, 3.0, 0.55)
	vs, fs = [], []
	for k in range(count):
		a = rnd.uniform(0, math.tau)
		rr = radius * math.sqrt(rnd.uniform(0.15, 1))
		c = Vector(centre) + Vector((rr * math.cos(a), rr * math.sin(a), rnd.uniform(z0, z1)))
		s = size * rnd.uniform(0.5, 1.0)
		i = len(vs)
		vs += [c + Vector((0, 0, s)), c + Vector((s * 0.6, 0, 0)), c + Vector((0, 0, -s)), c + Vector((-s * 0.6, 0, 0))]
		fs.append((i, i + 1, i + 2, i + 3))
	me = bpy.data.meshes.new(name)
	me.from_pydata(vs, [], fs)
	me.materials.append(mt)
	ob = bpy.data.objects.new(name, me)
	col.objects.link(ob)
	return ob


def player(col, x, y, name="ScalePlayer"):
	"""A 5-stud-tall capsule stand-in for a player."""
	me = bpy.data.meshes.new(name)
	import bmesh

	bm = bmesh.new()
	bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=0.9)
	for v in bm.verts:
		v.co.z = v.co.z + (3.2 if v.co.z > 0 else 0) + 0.9
	bm.to_mesh(me)
	bm.free()
	mt = bpy.data.materials.new("PlayerM")
	mt.use_nodes = True
	next(n for n in mt.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = bp.rgb("#3C8BE0")
	me.materials.append(mt)
	ob = bpy.data.objects.new(name, me)
	ob.location = (x, y, 0)
	col.objects.link(ob)
	return ob


def tris(m):
	return sum(len(f) - 2 for f in m.f)


def main():
	os.makedirs(OUT, exist_ok=True)
	scene, cam = setup_scene()
	sets = {}
	for name in ("Boards", "Pedestals", "Standins", "Fx", "Scale"):
		c = bpy.data.collections.new(name)
		scene.collection.children.link(c)
		sets[name] = c
	pieces = []  # (key, M, collection)
	nb = len(BOARDS)
	for i, (bid, title, cm) in enumerate(BOARDS):
		x = (i - (nb - 1) / 2) * BOARD_STEP
		place = Matrix.Translation((x, 0.4, PLINTH_TOP))
		b, p = board(bid, cm), panel(bid)
		b.matrix, p.matrix = place.copy(), place.copy()
		pieces += [(b.name, b, "Boards"), (p.name, p, "Boards")]
		for k in [k for k in FX if k.endswith(bid)]:
			loc, what = FX.pop(k)
			FX[k] = (tuple(place @ Vector(loc)), what)
	pieces.append(("LeaderboardPlinth", plinth(nb), "Boards"))
	PX = 90  # the pedestal set stands apart from the boards in the render scene
	for k in range(3):
		ped = pedestal(k)
		ped.matrix = Matrix.Translation(((k - 1) * PED_STEP + PX, 0, 0))
		hoop = aura_hoop(k)
		hoop.matrix = Matrix.Translation(((k - 1) * PED_STEP + PX, 0, 4.3))
		pieces += [(ped.name, ped, "Pedestals"), (hoop.name, hoop, "Pedestals")]
	wl = wall(3)
	wl.matrix = Matrix.Translation((PX, 0, 0))
	pieces.append(("GamepassWall", wl, "Pedestals"))
	for k in list(FX):  # pedestal and wall Fx were made in the pedestal set's frame
		if k.startswith(("Fx_AuraShimmer", "Fx_CrestSparkle", "Fx_WallLantern")):
			loc, what = FX[k]
			FX[k] = ((loc[0] + PX, loc[1], loc[2]), what)

	stats = {}
	objs = {}
	for key, m, cname in pieces:
		ob = m.build(sets[cname])
		objs[key] = ob
		xs, ys, zs = zip(*m.v)
		stats[key] = {"tris": tris(m), "size_studs_WxDxH": [round(max(xs) - min(xs), 2), round(max(ys) - min(ys), 2), round(max(zs) - min(zs), 2)], "materials": sorted(set(m.mats))}
	for bid, title, _ in BOARDS:
		dress_panel(objs["Panel_" + bid], mock_panel(bid, title))
	for k, (loc, what) in FX.items():
		e = bpy.data.objects.new(k, None)
		e.empty_display_type = "SPHERE"
		e.empty_display_size = 0.4
		e.location = loc
		e["what"] = what
		sets["Fx"].objects.link(e)
	# Render-only stand-ins for the effects
	for k, (loc, what) in FX.items():
		if k.startswith("Fx_AuraShimmer"):
			i = int(k[-1]) - 1
			col = GLOW[AURAS[i]][0]
			standin_sprites(sets["Standins"], (loc[0], loc[1], 2.5), col, 26, 2.6, 0.2, 3.4, 0.22, 7 + i, "Standin_" + k)
		elif k.startswith(("Fx_CrownSparkle", "Fx_CrestSparkle")):
			standin_sprites(sets["Standins"], loc, "#FFF2C0", 8, 1.5, -0.8, 1.0, 0.32, len(k), "Standin_" + k)

	total_boards = sum(v["tris"] for k, v in stats.items() if k.startswith(("Board_", "Panel_", "LeaderboardPlinth")))
	total_peds = sum(v["tris"] for k, v in stats.items() if k.startswith(("Gamepass", "Move_Aura")))
	used = sorted({n for _, m, _ in pieces for n in m.mats})
	summary = {
		"world": WORLD, "pieces": stats, "tris_boards_set": total_boards, "tris_pedestal_set": total_peds,
		"tris_total": total_boards + total_peds, "budget": 6700,  # WRS 4.5 "Budgets", raised 2026-12-09 for the fourth board
		"palette_body": [n for n in used if n not in GLOW], "glow": {n: GLOW[n][0] for n in used if n in GLOW},
		"panel": {"size_studs_WxHxD": [PANEL[0], PANEL[2], PANEL[1]], "centre_in_board_frame_xyz_blender": list(PANEL_C), "layout_px_at_50pps": LAYOUT},
		"fx": {k: {"pos_blender": [round(c, 2) for c in v[0]], "what": v[1]} for k, v in FX.items()},
		"pedestal_set_offset_x_in_render_scene": PX,
	}
	with open(os.path.join(OUT, "stats_w%d.json" % WORLD), "w") as f:
		json.dump(summary, f, indent=1)
	print("STATS", json.dumps({k: v["tris"] for k, v in stats.items()}), "boards", total_boards, "peds", total_peds)

	if arg("--export"):
		export(pieces, arg("--export"))

	shots(scene, cam, sets, objs)


def export(pieces, folder):
	"""Optional GLB export through piece_export (into `folder`, never build/plaza)."""
	import piece_export

	piece_export.OUT = folder
	keep = {}
	for key, m, _ in pieces:
		keep[key] = m.matrix
		m.matrix = Matrix.Identity(4)
	piece_export.run("hub_boards", [(key, m) for key, m, _ in pieces])
	for key, m, _ in pieces:
		m.matrix = keep[key]


def look(cam, eye, at, fov=40):
	cam.location = Vector(eye)
	cam.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
	cam.data.sensor_fit = "VERTICAL"
	cam.data.angle_y = math.radians(fov)


def render(scene, name):
	scene.render.filepath = os.path.join(OUT, name + ".jpg")
	bpy.ops.render.render(write_still=True)
	print("SHOT", name, flush=True)
	return scene.render.filepath


def turntable(scene, cam, centre, dist, height, name, fov=40):
	keep = (scene.render.resolution_x, scene.render.resolution_y)
	scene.render.resolution_x, scene.render.resolution_y = 800, 450
	parts = []
	for k, a in enumerate((-30, 60, 150, 240)):
		r = math.radians(a - 90)
		eye = (centre[0] + dist * math.cos(r), centre[1] + dist * math.sin(r), centre[2] + height)
		look(cam, eye, centre, fov)
		parts.append(render(scene, "_tt_%s_%d" % (name, k)))
	scene.render.resolution_x, scene.render.resolution_y = keep
	out = os.path.join(OUT, name + ".jpg")
	subprocess.run(["ffmpeg", "-v", "error", "-y"] + sum((["-i", p] for p in parts), []) + ["-filter_complex", "xstack=inputs=4:layout=0_0|w0_0|0_h0|w0_h0", "-q:v", "3", out], check=True)
	for p in parts:
		os.remove(p)
	print("SHOT", name)


def shots(scene, cam, sets, objs):
	want = arg("--shots")
	want = set(want.split(",")) if want else None
	w = "" if WORLD == 1 else "_w2"
	sc = sets["Scale"]
	sp = player(sc, -9.0, -7.5)
	sp2 = player(sc, 90 - 7.5, -6.0, "ScalePlayer2")

	def vis(boards, peds, scale=False):
		sets["Boards"].hide_render = not boards
		sets["Pedestals"].hide_render = not peds
		sets["Scale"].hide_render = not scale
		sets["Fx"].hide_render = True

	todo = []
	B = (0, 0, 11)
	nb = len(BOARDS)
	half = (nb - 1) / 2 * BOARD_STEP  # the outer boards' centres, +-
	wide = half / 16  # 1 for the three-board row: its cameras as approved
	last = half  # the panel close-up shows the last board (the newest)
	todo.append(("boards_hero", lambda: (vis(True, False), look(cam, (-26 * wide, -50 * wide, 19), (1, 0, 12), 44))))
	todo.append(("boards_front", lambda: (vis(True, False, True), look(cam, (0, -36 - half * 1.25, 11.5), (0, 0, 11), 40))))
	if WORLD == 1:
		todo.append(("boards_side", lambda: (vis(True, False), look(cam, (-62 * wide, -14, 14), (-6 * wide, 0, 11), 40))))
		for i, (bid, _, _) in enumerate(BOARDS):
			x = (i - (nb - 1) / 2) * BOARD_STEP
			todo.append(("board_%s_hero" % bid, lambda x=x: (vis(True, False), look(cam, (x - 12, -28, 13), (x, 0.4, 13), 45))))
		todo.append(("board_panel_closeup", lambda: (vis(True, False), look(cam, (last, -19, 11.3), (last, 0, 11.1), 45))))
		todo.append(("boards_scale", lambda: (vis(True, False, True), look(cam, (-26, -44, 8), (-4, 0, 9), 45))))
		todo.append(("boards_turntable", None))
		todo.append(("pedestals_side", lambda: (vis(False, True), look(cam, (90 + 40, -18, 10), (90, 2, 2.5), 40))))
		todo.append(("pedestals_closeup", lambda: (vis(False, True), look(cam, (90 - 7, -11, 6.5), (90 - 11, 0, 2.6), 45))))
		todo.append(("pedestals_top", lambda: (vis(False, True), look(cam, (90, -6, 46), (90, 1.5, 0), 45))))
		todo.append(("pedestals_scale", lambda: (vis(False, True, True), look(cam, (90 - 18, -30, 7), (90, 1, 3.5), 45))))
		todo.append(("pedestals_turntable", None))
	else:
		todo.append(("board_panel_closeup", lambda: (vis(True, False), look(cam, (last, -19, 11.3), (last, 0, 11.1), 45))))
	todo.append(("pedestals_hero", lambda: (vis(False, True), look(cam, (90 - 17, -27, 11), (90, 2, 3), 44))))
	for name, fn in todo:
		if want and name not in want:
			continue
		if name == "boards_turntable":
			vis(True, False)
			turntable(scene, cam, B, 62 * max(1, wide), 14, name + w)
		elif name == "pedestals_turntable":
			vis(False, True)
			turntable(scene, cam, (90, 2, 3), 40, 14, name + w)
		else:
			fn()
			render(scene, name + w)


if __name__ == "__main__":
	main()
