# The Golden King's arena, Blender remodel (goal blender-redo, deliverable br-arena, owner 2026-11-29). Drafts and renders only:
# nothing here ships, and nothing is built in game before the owner approves a rendition from the renders.
# This file is the shared core. One thin script per rendition calls main():
#   blender -b --factory-startup -P tools/blender/arena/build_king_arena_v2a.py -- [--fast] [shot ...]   A golden hour, faithful upgrade
#   blender -b --factory-startup -P tools/blender/arena/build_king_arena_v2b.py -- ...                  B dusk, fire light
#   blender -b --factory-startup -P tools/blender/arena/build_king_arena_v2c.py -- ...                  C grand royal, afternoon
# Renders go to assets/arena_draft/redo/KingArenaV2<R>_<nn>_<shot>.png, the triangle and piece table to
# build/arena/king_arena_v2<r>_report.json (also printed as "TRIS" and "PIECES" lines).
#
# Fixed by the game's rules (BOSS_EVENT_SPEC "The Golden King's arena", BossArenaConfig king row); asserted in checks():
#   1 Blender unit = 1 stud, floor z 0, centre at the origin. Ring inner radius 110, 7 lanes of 8 (outer edge 166), wall foot 250,
#   dais (mound foot) 67, mound top 35, the king 44 studs (8 x a character) hovering 12 over the mound. Nothing stands on the lane
#   band; nothing inside the ring but the mound is taller than 12; the air over the ring stays clear for the portal dome (40 to 60
#   studs from his centre) and the 370 degree beam sweep. Event camera: yaw 75, 40 back, FOV 80, eye 10, pitch 8.
# This draft adds its own limit: between the lanes and radius 210 nothing is taller than 3 studs, because the locked camera's eye
# travels there (about r 200 on lane 7).
# Concept list (design doc 4.37, fixed): sandstone stadium, tiered stands, arcade, glazed gate, winged lions, red banners,
# treasure mound. Everything added is detail inside that list. No real names anywhere: the boss stand-in is "KingStandIn".
# Mesh plan: every module is one mesh per material class (stone, paving, glazed, cloth, palette...), instanced round the ring.
# A material class is one tiling image or one palette (vertex colour) so a piece is one MeshPart with one texture.
import json
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

ARGV = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "arena_draft", "redo")
BUILD = os.path.join(ROOT, "build", "arena")
FAST = "--fast" in ARGV
RES = (1280, 720)

# --- Gameplay geometry (fixed) ---
R_IN, LANES, LANE_W = 110.0, 7, 8.0
R_OUT = R_IN + LANES * LANE_W  # 166
R_WALL = 250.0
DAIS_R, MOUND_TOP = 67.0, 35.0
CHAR_H = 5.5
KING_H, HOVER = 8 * CHAR_H, 12.0
INNER_MAX_H = 12.0
CAM_CLEAR_R, CAM_CLEAR_H = 210.0, 3.0  # this draft's own limit for the camera's travel zone
CAM = dict(yaw=75, pitch=8, back=40.0, up=10.0, fov=80)
TH0 = math.radians(-58)  # the hero shot's runner spot: the camera looks across the mound at the gate

# --- The stadium ---
SEG = 40
SEG_A = math.tau / SEG
GATE_A = math.radians(90)
POD_H = 20.0
TIER_D, TIER_H = 22.0, 16.0
R_STAND = R_WALL + 6

G = {}  # the rendition's settings, filled by main()

RENDITIONS = {
	"A": dict(
		title="Golden hour", tiers=3, storeys=1, tower_h=146.0, lion_s=1.15, pylons=False, awn_step=3, zig_h=380.0,
		sky="sunset", sun=(62, 17, 8.5, (1.0, 0.58, 0.30)), amb="#8E7CA8", amb_s=0.6, fire=6.0, fire_w=0.0, lamp=3.0, haze=0.00018,
		king_glow=4000, look="AgX - Punchy", exposure=0.0,
	),
	"B": dict(
		title="Dusk, fire light", tiers=3, storeys=1, tower_h=146.0, lion_s=1.15, pylons=False, awn_step=3, zig_h=380.0,
		sky="dusk", sun=(128, 34, 0.9, (0.55, 0.66, 1.0)), amb="#34346A", amb_s=0.5, fire=22.0, fire_w=1.0, lamp=14.0, haze=0.0004, haze_col=(1.0, 0.8, 0.6, 1),
		king_glow=3000, look="AgX - Punchy", exposure=0.1,
	),
	"C": dict(
		title="Grand royal, afternoon", tiers=4, storeys=2, tower_h=190.0, lion_s=1.7, pylons=True, awn_step=2, zig_h=520.0,
		sky="afternoon", sun=(-25, 27, 5.8, (1.0, 0.85, 0.64)), amb="#93A8D8", amb_s=0.8, pal={"zig": "#DCC29C", "zig2": "#CBB08C", "zigBlue": "#8AA0D0", "city": "#DDBE94", "city2": "#C9A880"}, fire=5.0, fire_w=0.0, lamp=2.0, haze=0.00015, haze_col=(0.9, 0.95, 1.0, 1),
		king_glow=2500, look="AgX - Punchy", exposure=-0.1,
	),
}


def geo():
	"""Derived stadium heights for the rendition."""
	G["R_TOP"] = R_STAND + G["tiers"] * TIER_D
	G["Z_TOP"] = POD_H + G["tiers"] * TIER_H
	G["ARC_SPR"], G["ARC_H"] = 18.0, 36.0  # arch spring and wall top over the top walk
	G["ARC_TOP"] = G["Z_TOP"] + G["ARC_H"] + 5.4 + (26.0 if G["storeys"] == 2 else 0)


PAL = {
	"sand": "#D6AC78", "sand2": "#C99C6A", "sandLo": "#A87C52", "sandHi": "#E8C590", "sandOut": "#C8955E", "recess": "#2A1A18",
	"blue": "#2C3C9C", "blue2": "#1B2670", "teal": "#1F7A8C", "gold": "#E8B23C", "gold2": "#B8862A", "goldHi": "#FFD86A",
	"bronze": "#7A5226", "iron": "#3A3230", "banner": "#A41E2A", "banner2": "#7A1220", "cream": "#E9D8B4", "steel": "#D4D6DC",
	"hilt": "#5A3A22", "chest": "#7A3A1E", "chestBlue": "#24307E", "chestRed": "#9A1E24", "gemR": "#E0203A", "gemB": "#2A62E8",
	"gemG": "#22B05A", "urn": "#8E5A3A", "urn2": "#5C3A26", "statue": "#DDB06A", "statueLo": "#A8783C", "wood": "#6A4426",
	"zig": "#C99A80", "zig2": "#B58670", "zigBlue": "#6C78B8", "city": "#C9A078", "city2": "#B48C68", "ground": "#C89862",
	"kingGold": "#F2C230", "kingNavy": "#1E2240", "kingSkin": "#F1D6C0", "kingHair": "#FFE27A", "kingRed": "#C0141E",
	"run1": "#D8432E", "run2": "#2E6AD8", "run3": "#32A852", "runDark": "#26262C", "runSkin": "#F0C8A0",
}
METAL = {"gold": (0.75, 0.32), "gold2": (0.7, 0.4), "goldHi": (0.8, 0.25), "bronze": (0.6, 0.45), "iron": (0.5, 0.5), "steel": (0.9, 0.25), "kingGold": (0.5, 0.4)}
GLOSS = {"blue": 0.3, "blue2": 0.3, "teal": 0.3, "gemR": 0.1, "gemB": 0.1, "gemG": 0.1, "chestBlue": 0.4, "chestRed": 0.4}
# Material class per material: a class is one tiling image or the palette; a module is exported as one mesh per class.
CLASS = {
	"masonry": "stone", "pave": "paving", "paveP": "paving", "laneA": "paving", "laneB": "paving", "glazed": "glazed", "frieze": "glazed",
	"meander": "glazed", "bannerTex": "cloth", "coins": "gold", "flame": "fx", "flameCore": "fx", "ember": "fx", "sparkle": "fx", "shaft": "fx",
	"lampGlow": "fx",
}

_mats = {}
COLL = None
REG = []  # (name, object, instances)
FIRES = []  # world (position, size)
PLACED = []  # (object, tag)


def T(v):
	return Matrix.Translation(v)


def R(a, axis="Z"):
	return Matrix.Rotation(a, 4, axis)


def S(s):
	return Matrix.Scale(s, 4) if not isinstance(s, tuple) else Matrix.Diagonal((*s, 1))


def pol(r, a, z=0.0):
	return Vector((r * math.cos(a), r * math.sin(a), z))


def lane_r(i):
	return R_IN + (i - 0.5) * LANE_W


def hexc(h):
	return np.array([int(h[i : i + 2], 16) for i in (1, 3, 5)], float) / 255


def rgb(h):
	def lin(c):
		return c / 12.92 if c < 0.04045 else ((c + 0.055) / 1.055) ** 2.4

	return tuple(lin(c) for c in hexc(h)) + (1,)


def bsdf_of(m):
	return next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def mat(name):
	if name not in _mats:
		m = bpy.data.materials.new(name)
		b = bsdf_of(m)
		b.inputs["Base Color"].default_value = rgb(PAL[name])
		b.inputs["Roughness"].default_value = GLOSS.get(name, 0.85)
		if name in METAL:
			b.inputs["Metallic"].default_value, b.inputs["Roughness"].default_value = METAL[name]
			b.inputs["Emission Color"].default_value = rgb(PAL[name])
			b.inputs["Emission Strength"].default_value = 0.16
		_mats[name] = m
	return _mats[name]


def glow_mat(name, color, strength, alpha=1.0):
	m = bpy.data.materials.new(name)
	b = bsdf_of(m)
	b.inputs["Base Color"].default_value = (0, 0, 0, 1)
	b.inputs["Emission Color"].default_value = rgb(color)
	b.inputs["Emission Strength"].default_value = strength
	if alpha < 1:
		b.inputs["Alpha"].default_value = alpha
		m.surface_render_method = "BLENDED"
		m.use_backface_culling = False
	_mats[name] = m


def np_image(name, img):
	h, w, _ = img.shape
	bimg = bpy.data.images.new(name, w, h, alpha=False)
	bimg.pixels.foreach_set(np.concatenate([np.clip(img, 0, 1), np.ones((h, w, 1))], axis=2).astype(np.float32).ravel())
	bimg.pack()
	return bimg


def tex_mat(name, image, scale=None, rough=0.9, metal=0.0, emit=0.0, weather=0.0):
	"""An image on the mesh UVs (scale None) or box projected on object coordinates, scale studs a repeat. weather: a large soft
	light and dark mottle multiplied in (vertex colour in game)."""
	m = bpy.data.materials.new(name)
	nt = m.node_tree
	b = bsdf_of(m)
	tex = nt.nodes.new("ShaderNodeTexImage")
	tex.image = image
	tc = nt.nodes.new("ShaderNodeTexCoord")
	if scale:
		mp = nt.nodes.new("ShaderNodeMapping")
		mp.inputs["Scale"].default_value = (1 / scale,) * 3
		nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
		nt.links.new(mp.outputs["Vector"], tex.inputs["Vector"])
		tex.projection, tex.projection_blend = "BOX", 0.0
	col = tex.outputs["Color"]
	if weather:
		ns = nt.nodes.new("ShaderNodeTexNoise")
		ns.inputs["Scale"].default_value = 0.035
		ns.inputs["Detail"].default_value = 3.0
		nt.links.new(tc.outputs["Object"], ns.inputs["Vector"])
		ramp = nt.nodes.new("ShaderNodeMapRange")
		ramp.inputs["From Min"].default_value, ramp.inputs["From Max"].default_value = 0.3, 0.7
		ramp.inputs["To Min"].default_value, ramp.inputs["To Max"].default_value = 1 - weather, 1 + weather * 0.6
		nt.links.new(ns.outputs["Fac"], ramp.inputs["Value"])
		mul = nt.nodes.new("ShaderNodeVectorMath")
		mul.operation = "SCALE"
		nt.links.new(col, mul.inputs[0])
		nt.links.new(ramp.outputs["Result"], mul.inputs["Scale"])
		col = mul.outputs["Vector"]
	nt.links.new(col, b.inputs["Base Color"])
	b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value = rough, metal
	if emit:
		nt.links.new(col, b.inputs["Emission Color"])
		b.inputs["Emission Strength"].default_value = emit
	_mats[name] = m


# --- Drawn textures (each is one small tiling image in game) ---
def tx_masonry():
	"""Worn sandstone courses, 32 studs a repeat: 8 courses of 4, blocks 8 long, staggered; tone per block, chipped corners, stains."""
	px, n = 16, 32
	w = n * px
	rng = np.random.default_rng(5)
	U, V = np.meshgrid((np.arange(w) + 0.5) / px, (np.arange(w) + 0.5) / px)
	img = np.tile(hexc("#D2A572"), (w, w, 1))
	img *= (1 + rng.normal(0, 0.025, (w, w)))[..., None]
	for row in range(8):
		off = (row % 2) * 4 + (row // 2 % 2) * 2
		for col in range(-1, 5):
			x0 = off + col * 8
			sel = (V >= row * 4) & (V < row * 4 + 4) & (U >= x0) & (U < x0 + 8)
			tone = rng.uniform(0.84, 1.08)
			tint = np.array([1.0, rng.uniform(0.96, 1.02), rng.uniform(0.9, 1.04)])
			img[sel] *= tone * tint
			img[sel & (V - row * 4 > 3.3)] *= 0.93  # a shadowed lower edge: worn, rounded blocks
			img[sel & (V - row * 4 < 0.5)] *= 1.05
			img[(np.abs(U - x0) < 0.11) & (V >= row * 4) & (V < row * 4 + 4)] *= 0.66
			if rng.random() < 0.45:  # a chipped corner
				cx, cy = x0 + rng.choice([0, 8]), row * 4 + rng.choice([0, 4])
				img[(np.abs(U - cx) + np.abs(V - cy)) < rng.uniform(0.5, 1.1)] *= 0.62
		img[np.abs(V - row * 4) < 0.11] *= 0.66
	for _ in range(7):  # water stains running down
		x, y, ln, wd = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(5, 12), rng.uniform(0.6, 1.6)
		d = np.clip(1 - np.abs((U - x + n / 2) % n - n / 2) / wd, 0, 1) * np.clip(((V - y) % n) / ln, 0, 1) * (((V - y) % n) < ln)
		img *= (1 - 0.16 * d)[..., None]
	return np_image("KingV2Masonry", img)


def crack(img, rng, px, n, m, x, y, length, dark=0.55):
	a = rng.uniform(0, math.tau)
	for _ in range(int(length * px)):
		a += rng.normal(0, 0.25)
		x, y = (x + math.cos(a) / px) % n, (y + math.sin(a) / px) % m
		img[int(y * px) % (m * px), int(x * px) % (n * px)] *= dark


def tx_pave():
	"""Cracked flagstones for the courts, 32 studs a repeat: slabs of mixed length in 6 courses, worn tone, cracks, lost corners."""
	px, n = 12, 32
	w = n * px
	rng = np.random.default_rng(12)
	U, V = np.meshgrid((np.arange(w) + 0.5) / px, (np.arange(w) + 0.5) / px)
	img = np.tile(hexc("#D7B68A"), (w, w, 1))
	img *= (1 + rng.normal(0, 0.03, (w, w)))[..., None]
	rows = [0, 6, 10, 16, 22, 26, 32]
	for r0, r1 in zip(rows, rows[1:]):
		x = rng.uniform(0, 4)
		while x < n + 8:
			ln = rng.choice([4, 6, 8, 10])
			sel = (V >= r0) & (V < r1) & ((U - x) % n < ln) if x + ln > n else (V >= r0) & (V < r1) & (U >= x) & (U < x + ln)
			img[sel] *= rng.uniform(0.82, 1.08) * np.array([1.0, rng.uniform(0.96, 1.02), rng.uniform(0.9, 1.05)])
			img[(np.abs((U - x) % n) < 0.14) & (V >= r0) & (V < r1)] *= 0.6
			if rng.random() < 0.3:
				img[sel & ((np.abs(((U - x) % n) - ln) + np.abs(V - r1)) < rng.uniform(1.0, 2.2))] *= 0.55  # a lost corner
			x += ln
		img[np.abs(V - r0) < 0.14] *= 0.6
	for _ in range(16):
		crack(img, rng, px, n, n, rng.uniform(0, n), rng.uniform(0, n), rng.uniform(4, 14))
	return np_image("KingV2Pave", img)


def tx_lane(seed, base):
	"""One lane course on UVs: 16 studs along, 8 across: two rows of long slabs, a few cracks, a worn running line in the middle."""
	px, n, m = 16, 16, 8
	rng = np.random.default_rng(seed)
	U, V = np.meshgrid((np.arange(n * px) + 0.5) / px, (np.arange(m * px) + 0.5) / px)
	img = np.tile(hexc(base), (m * px, n * px, 1))
	img *= (1 + rng.normal(0, 0.025, (m * px, n * px)))[..., None]
	for row in range(2):
		for col in range(-1, 3):
			x0 = col * 8 + row * 4
			sel = (V >= row * 4) & (V < row * 4 + 4) & (U >= x0) & (U < x0 + 8)
			img[sel] *= rng.uniform(0.9, 1.07)
			img[(np.abs(U - x0) < 0.1) & (V >= row * 4) & (V < row * 4 + 4)] *= 0.68
		img[np.abs(V - row * 4) < 0.1] *= 0.68
	img *= (1 + 0.07 * np.exp(-((V - 4) ** 2) / 3))[..., None]
	for _ in range(3):
		crack(img, rng, px, n, m, rng.uniform(0, n), rng.uniform(0, m), rng.uniform(2, 6), 0.62)
	return np_image(f"KingV2Lane{seed}", img)


ROSETTE = lambda U, V, cx, cy, r: (((U - cx) ** 2 + (V - cy) ** 2 < (0.38 * r) ** 2)) | (
	((U - cx) ** 2 + (V - cy) ** 2 < r**2) & (np.cos(8 * np.arctan2(V - cy, U - cx)) > 0.15) & ((U - cx) ** 2 + (V - cy) ** 2 > (0.5 * r) ** 2)
)
BEAST = [  # our own striding beast, 20 x 11, for the glazed friezes
	"....................",
	"..............##....",
	".............#####..",
	"..#.........######..",
	".#..###########.#...",
	".#.#############....",
	".#.############.....",
	"..##..######.##.....",
	"...#..#....#..#.....",
	"...#..#....#..#.....",
	"..##.##...##.##.....",
]


def beast_mask(U, V, x0, y0, s):
	"""The beast drawn with its lower left corner at (x0, y0), s studs per cell."""
	bm = np.array([[c == "#" for c in row] for row in BEAST])[::-1]
	i, j = np.floor((V - y0) / s).astype(int), np.floor((U - x0) / s).astype(int)
	ok = (i >= 0) & (i < bm.shape[0]) & (j >= 0) & (j < bm.shape[1])
	out = np.zeros(U.shape, bool)
	out[ok] = bm[i[ok], j[ok]]
	return out


def tx_glazed():
	"""The gate's glazed brick, 16 studs a repeat: deep blue courses, a gold beast row, a rosette row, gold and white lines."""
	px, n = 16, 16
	w = n * px
	rng = np.random.default_rng(3)
	U, V = np.meshgrid((np.arange(w) + 0.5) / px, (np.arange(w) + 0.5) / px)
	img = np.tile(hexc("#2A3A9A"), (w, w, 1))
	for row in range(16):
		for col in range(-1, 9):
			x0 = col * 2 + (row % 2)
			img[(V >= row) & (V < row + 1) & (U >= x0) & (U < x0 + 2)] *= rng.uniform(0.82, 1.12)
		img[np.abs(V - row) < 0.05] *= 0.72
	gold, white = hexc("#F0C040"), hexc("#E8E0C8")
	img[beast_mask(U, V, 1.0, 9.2, 0.42) | beast_mask(U, V, 9.0, 9.2, 0.42)] = gold
	for cx in (2, 6, 10, 14):
		img[ROSETTE(U, V, cx, 3.6, 1.25)] = gold if cx % 4 == 2 else white
	for y, c, t in ((0.5, gold, 0.28), (6.8, gold, 0.2), (7.6, white, 0.12), (15.3, gold, 0.28), (14.4, white, 0.12)):
		img[np.abs(V - y) < t] = c
	return np_image("KingV2Glazed", img)


def tx_frieze():
	"""An inlaid tile frieze strip on UVs: 16 studs along, v 0-1 across: beast, rosette, beast, rosette on blue between gold lines."""
	px, n, h = 20, 16, 2.4
	U, V = np.meshgrid((np.arange(n * px) + 0.5) / px, (np.arange(int(h * px)) + 0.5) / px)
	img = np.tile(hexc("#27379A"), (int(h * px), n * px, 1))
	img *= (0.92 + 0.12 * ((np.floor(U * 2) + np.floor(V * 2.5)) % 2))[..., None]
	gold, white = hexc("#F2C244"), hexc("#EAE2CC")
	img[beast_mask(U, V, 0.6, 0.38, 0.155) | beast_mask(U, V, 8.6, 0.38, 0.155)] = gold
	for cx in (6, 14):
		img[ROSETTE(U, V, cx, 1.2, 0.8)] = white
		img[(U - cx) ** 2 + (V - 1.2) ** 2 < 0.3**2] = gold
	img[(V < 0.22) | (V > h - 0.22)] = gold
	return np_image("KingV2Frieze", img)


def tx_meander():
	"""The floor band on UVs: 12 studs along, 10 across: blue, a gold key line, gold edges, a thin white inner line."""
	px = 16
	w, h = 12 * px, 10 * px
	U, V = np.meshgrid((np.arange(w) + 0.5) / px, (np.arange(h) + 0.5) / px)
	img = np.tile(hexc("#2A3692"), (h, w, 1))
	img *= (0.93 + 0.1 * ((np.floor(U) + np.floor(V)) % 2))[..., None]
	g = (V < 0.7) | (V > 9.3)
	t = 0.5
	key = [((0, 2.5), (0, 7.5)), ((0, 7.5), (8, 7.5)), ((8, 7.5), (8, 4)), ((8, 4), (3.5, 4)), ((3.5, 4), (3.5, 5.5)), ((3.5, 5.5), (5.5, 5.5)),
		((0, 2.5), (11, 2.5)), ((11, 2.5), (11, 7.5)), ((11, 7.5), (12, 7.5))]
	for (x1, y1), (x2, y2) in key:
		g |= (U >= min(x1, x2) - t) & (U <= max(x1, x2) + t) & (V >= min(y1, y2) - t) & (V <= max(y1, y2) + t)
	img[g] = hexc("#EAB840")
	img[(np.abs(V - 1.15) < 0.1) | (np.abs(V - 8.85) < 0.1)] = hexc("#E8E0C8")
	return np_image("KingV2Meander", img)


def tx_banner():
	"""The red banner on UVs, 16 x 40 studs: folds, a gold border, our gold winged sun, chevrons below."""
	px, w, h = 12, 16, 40
	U, V = np.meshgrid((np.arange(w * px) + 0.5) / px, (np.arange(h * px) + 0.5) / px)
	img = np.tile(hexc("#A81C28"), (h * px, w * px, 1))
	img *= (0.86 + 0.14 * np.cos(U / w * math.tau * 3))[..., None]
	gold, hi = hexc("#F0C040"), hexc("#FFE08A")
	border = (U < 0.9) | (U > w - 0.9) | (V > h - 0.9)
	border |= (np.abs(U - 1.6) < 0.12) | (np.abs(U - (w - 1.6)) < 0.12)
	cx, cy = w / 2, 26.0
	X, Y = U - cx, V - cy
	d = np.hypot(X, Y)
	sun = d < 1.7
	rays = (d > 2.1) & (d < 3.3) & (np.cos(12 * np.arctan2(Y, X)) > 0.3) & (np.abs(X) < 2.2)
	ax = np.abs(X)
	wing = (ax > 1.9) & (ax < 6.3) & (Y < 1.6 + 0.25 * (ax - 1.9)) & (Y > -0.4 - 0.75 * (6.3 - ax))
	feather = wing & ((np.floor((Y + 0.2 * ax) / 0.8) % 2 == 0) | (ax < 3.0))
	tail = (np.abs(X) < 1.5 - 0.0 * Y) & (Y < -2.0) & (Y > -5.2) & (np.abs(X) < 0.35 + 0.33 * (-Y - 2.0)) & (np.floor(np.abs(X) / 0.42) % 2 == 0)
	chev = np.zeros(U.shape, bool)
	for k in range(3):
		y0 = 6.0 + k * 3.2
		chev |= (np.abs((V - y0) - 0.45 * np.abs(X)) < 0.45) & (np.abs(X) < 5.8)
	img[border | rays | feather | tail | chev] = gold
	img[sun] = hi
	img[wing & ~feather] = hexc("#C8922C")
	return np_image("KingV2Banner", img)


def tx_coins():
	"""A heap of gold coins, 8 studs a repeat: overlapping discs with a lit rim and a shadowed side."""
	px, n = 24, 8
	w = n * px
	rng = np.random.default_rng(8)
	U, V = np.meshgrid((np.arange(w) + 0.5) / px, (np.arange(w) + 0.5) / px)
	img = np.tile(hexc("#B87A16"), (w, w, 1))
	for _ in range(300):
		cx, cy, r = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(0.5, 0.95)
		dx, dy = (U - cx + n / 2) % n - n / 2, (V - cy + n / 2) % n - n / 2
		d = np.hypot(dx, dy)
		tone = rng.uniform(0.85, 1.15)
		img[d < r] = hexc("#F0B020") * tone
		img[(d < r) & (d > r * 0.72)] = hexc("#FFD860") * tone
		img[(d < r) & (dy < -r * 0.55)] *= 0.72
	return np_image("KingV2Coins", img)


def vnoise(U, V, gx, gy, seed):
	g = np.random.default_rng(seed).random((gy + 2, gx))
	x, y = U * gx, V * gy
	x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
	fx, fy = x - x0, y - y0
	fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
	x0 %= gx
	x1 = (x0 + 1) % gx
	y0 = np.clip(y0, 0, gy)
	y1 = np.clip(y0 + 1, 0, gy + 1)
	return (g[y0, x0] * (1 - fx) + g[y0, x1] * fx) * (1 - fy) + (g[y1, x0] * (1 - fx) + g[y1, x1] * fx) * fy


def fbm(U, V, seed, sx=12, sy=20):
	return 0.5 * vnoise(U, V, sx, sy, seed) + 0.26 * vnoise(U, V, sx * 3, sy * 3, seed + 1) + 0.15 * vnoise(U, V, sx * 8, sy * 7, seed + 2) + 0.09 * vnoise(U, V, sx * 20, sy * 16, seed + 3)


SKIES = {
	# stops by elevation, cloud dark / lit colours, cloud cover, sun elevation drawn, sun colour, ray strength, stars
	"sunset": dict(stops=[(-90, "#6A4048"), (0, "#FFC46A"), (3, "#FFA25C"), (7, "#F47E72"), (12, "#C45E94"), (19, "#8A4C9C"), (32, "#56408E"), (55, "#30306E"), (90, "#1A1E50")],
		cloud=("#43285F", "#FF9A5C"), cover=0.50, sun_el=6, sun="#FFE0A0", rays=0.45, stars=0, away="#C06A9A", lift=1.7),
	"dusk": dict(stops=[(-90, "#1A1428"), (0, "#F0703C"), (2.5, "#C84A4A"), (6, "#7E3470"), (12, "#3E2A6E"), (24, "#1E2054"), (50, "#10143A"), (90, "#080A24")],
		cloud=("#141230", "#D8584A"), cover=0.47, sun_el=-2, sun="#FFB070", rays=0.10, stars=1, away="#2A2A60", lift=1.2),
	"afternoon": dict(stops=[(-90, "#C8B090"), (0, "#F6DEB0"), (4, "#EED8BC"), (10, "#BCD0E4"), (22, "#7EAEE0"), (45, "#4A86D0"), (90, "#2A5CAE")],
		cloud=("#B9A6C8", "#FFF4E0"), cover=0.52, sun_el=36, sun="#FFF6D8", rays=0.0, stars=0, away="#A8C4E8"),
}


def sky_image(kind):
	"""Equirectangular drawn sky (Blender's mapping): gradient by elevation, a sun with rays, layered clouds lit toward the sun."""
	sk = SKIES[kind]
	w, h = 3072, 1536
	U, V = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
	az = (0.5 - U) * math.tau
	el = (V - 0.5) * math.pi
	sun_a = math.radians(G["sun"][0]) if kind != "dusk" else math.radians(62)
	es = math.radians(sk["sun_el"])
	cos_t = np.cos(el) * math.cos(es) * np.cos(az - sun_a) + np.sin(el) * math.sin(es)
	th = np.degrees(np.arccos(np.clip(cos_t, -1, 1)))
	ed = np.degrees(el)
	xs = [s[0] for s in sk["stops"]]
	daz = np.degrees((az - sun_a + math.pi) % math.tau - math.pi)
	ee = np.where(ed > 0, ed / (1 + sk.get("lift", 0.0) * np.exp(-((daz / 60) ** 2))), ed)  # the warm band climbs higher toward the sun
	img = np.stack([np.interp(ee, xs, [hexc(s[1])[c] for s in sk["stops"]]) for c in range(3)], axis=2)
	away = (0.5 - 0.5 * np.cos(az - sun_a))[..., None]
	k_away = 0.85 if kind == "dusk" else 0.3
	img = img * (1 - k_away * away * (ed[..., None] < 14) * (ed[..., None] > -1)) + hexc(sk["away"]) * k_away * away * (ed[..., None] < 14) * (ed[..., None] > -1)
	if sk["stars"]:
		rng = np.random.default_rng(2)
		st = (rng.random((h, w)) > 0.9991) * rng.uniform(0.3, 1.6, (h, w)) * np.clip((ed - 8) / 20, 0, 1)
		img += st[..., None] * np.array([1.0, 0.95, 0.85])
		ma, me = math.radians(G["sun"][0]), math.radians(G["sun"][1])  # the moon stands where the cool key light comes from
		ct = np.cos(el) * math.cos(me) * np.cos(az - ma) + np.sin(el) * math.sin(me)
		tm = np.degrees(np.arccos(np.clip(ct, -1, 1)))
		img += hexc("#E8E4FF") * ((tm < 2.6) * 1.6 + np.exp(-tm / 5) * 0.25)[..., None]
	# clouds: two layers of streaky noise, lit on the sun side and from below near the horizon
	for seed, lo, hi, amt in ((1, 5, 60, 0.9), (11, 2.5, 22, 0.75)):
		n = fbm(U, V, seed, 14, 34 if seed == 1 else 60)
		band = np.clip((ed - lo) / 5, 0, 1) * np.clip((hi - ed) / (hi * 0.35), 0, 1)
		c = np.clip((n - sk["cover"]) / 0.10, 0, 1) * band
		edge = np.clip((n - sk["cover"]) / 0.22, 0, 1)
		lit = np.clip(np.exp(-th / (38 if kind != "afternoon" else 400)) * (1.25 - 0.6 * edge), 0, 1)[..., None]
		cloud = hexc(sk["cloud"][0]) * (1 - lit) + hexc(sk["cloud"][1]) * lit
		img = img * (1 - amt * c[..., None]) + cloud * amt * c[..., None]
	east = np.cos(el) * np.sin(az - sun_a)
	up = np.sin(el) * math.cos(es) - np.cos(el) * math.sin(es) * np.cos(az - sun_a)
	psi = np.arctan2(east, up)
	rays = (0.5 + 0.5 * np.cos(psi * 13 + 2.5 * vnoise(U, V, 8, 4, 9))) ** 4 * np.exp(-th / 26) * (ed > 0)
	glow = np.exp(-th / 7) * 0.7 + np.exp(-th / 2.2) * 1.4 + (th < 1.6) * 2.5
	if kind == "dusk":
		glow = np.exp(-th / 12) * 0.5
	img += hexc(sk["sun"]) * glow[..., None] + hexc("#FFB070") * (sk["rays"] * rays)[..., None]
	return np_image("KingV2Sky", img)


# --- Mesh builder: hard faceted, a matrix stack, optional UVs ---
class P:
	def __init__(self, name):
		self.name, self.v, self.f, self.fm, self.uv, self.mats = name, [], [], [], [], []
		self.mx = Matrix.Identity(4)
		self.fires = []

	def push(self, mtx):
		outer = self

		class Ctx:
			def __enter__(self):
				self.old = outer.mx
				outer.mx = outer.mx @ mtx

			def __exit__(self, *a):
				outer.mx = self.old

		return Ctx()

	def fire(self, c, size=1.0, shadow=False):
		self.fires.append((self.mx @ Vector(c), size, shadow))

	def face(self, pts, material, uv=None):
		if material not in self.mats:
			self.mats.append(material)
		i = len(self.v)
		self.v.extend(self.mx @ Vector(p) for p in pts)
		self.f.append(tuple(range(i, i + len(pts))))
		self.fm.append(self.mats.index(material))
		self.uv.append(uv)

	def obox(self, size, mtx, material, top=None):
		sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
		p = [mtx @ Vector((a * sx, b * sy, d * sz)) for a in (-1, 1) for b in (-1, 1) for d in (-1, 1)]
		for k, q in enumerate(((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3))):
			self.face([p[i] for i in q], top if (top and k == 5) else material)

	def box(self, size, c, material, top=None):
		self.obox(size, T(c), material, top)

	def hexa(self, pts, material, top=None):
		b, t = pts[:4], pts[4:]
		self.face(b[::-1], material)
		self.face(t, top or material)
		for k in range(4):
			self.face([b[k], b[(k + 1) % 4], t[(k + 1) % 4], t[k]], material)

	def cyl(self, r, h, c, material, n=8, r2=None, mtx=None, caps=True):
		r2 = r if r2 is None else r2
		m = (mtx if mtx is not None else Matrix.Identity(4)) @ T(c) if mtx is None else mtx
		lo = [m @ Vector((r * math.cos(k / n * math.tau), r * math.sin(k / n * math.tau), 0)) for k in range(n)]
		hi = [m @ Vector((r2 * math.cos(k / n * math.tau), r2 * math.sin(k / n * math.tau), h)) for k in range(n)]
		for k in range(n):
			self.face([lo[k], lo[(k + 1) % n], hi[(k + 1) % n], hi[k]], material)
		if caps:
			self.face(lo[::-1], material)
			self.face(hi, material)

	def lathe(self, prof, c, n=10, mtx=None):
		"""prof: [(r, z, material of the band above)], bottom to top; closed at both ends."""
		m = mtx if mtx is not None else T(c)
		rings = [[m @ Vector((r * math.cos(k / n * math.tau), r * math.sin(k / n * math.tau), z)) for k in range(n)] for r, z, _ in prof]
		for i in range(len(prof) - 1):
			for k in range(n):
				self.face([rings[i][k], rings[i][(k + 1) % n], rings[i + 1][(k + 1) % n], rings[i + 1][k]], prof[i][2])
		self.face(rings[0][::-1], prof[0][2])
		self.face(rings[-1], prof[-2][2])

	def beam(self, a, b, w, material, d=None):
		a, b = Vector(a), Vector(b)
		z = (b - a).normalized()
		x = z.orthogonal().normalized()
		y = z.cross(x)
		m = Matrix((x, y, z)).transposed().to_4x4()
		self.obox((w, d or w, (b - a).length), T((a + b) / 2) @ m, material)

	def blob(self, r, c, material, squash=0.5, jitter=0.18, sub=2, rng=None):
		rng = rng or random.Random(int(abs(c[0] * 7 + c[1] * 13)) + 1)
		bm = bmesh.new()
		bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
		cv = Vector(c)
		pos = {v.index: cv + Vector((v.co.x * r * (1 + rng.uniform(-jitter, jitter)), v.co.y * r * (1 + rng.uniform(-jitter, jitter)), max(v.co.z, -0.05) * r * squash * (1 + rng.uniform(-jitter, jitter)))) for v in bm.verts}
		for fa in bm.faces:
			if all(vt.co.z < -0.04 for vt in fa.verts):
				continue
			self.face([pos[vt.index] for vt in fa.verts], material)
		bm.free()

	def build(self):
		me = bpy.data.meshes.new(self.name)
		me.from_pydata([tuple(p) for p in self.v], [], self.f)
		for n in self.mats:
			me.materials.append(_mats[n] if n in _mats else mat(n))
		me.polygons.foreach_set("material_index", self.fm)
		if any(u is not None for u in self.uv):
			layer = me.uv_layers.new()
			for poly, uv in zip(me.polygons, self.uv):
				if uv:
					for li, q in zip(poly.loop_indices, uv):
						layer.data[li].uv = q
		me.update()
		ob = bpy.data.objects.new(self.name, me)
		COLL.objects.link(ob)
		return ob


def place(p, angles=(0.0,), tag="scenery"):
	"""Build p once and instance it turned by each angle. Fires are recorded in world space."""
	ob = p.build()
	obs = []
	for k, a in enumerate(angles):
		o = ob if k == 0 else ob.copy()
		if k:
			COLL.objects.link(o)
		o.matrix_world = R(a)
		obs.append(o)
		o.visible_shadow = tag != "backdrop"
		PLACED.append((o, tag))
		for c, size, sh in p.fires:
			FIRES.append((R(a) @ c, size, sh))
	REG.append((p.name, ob, len(angles), tag))
	return obs


def chord_box(p, r1, r2, z1, z2, material, ah=None, top=None, a0=0.0):
	"""A block between two flat chords of the bay (apothems r1 and r2), half angle ah, centred on angle a0."""
	t = math.tan(ah if ah is not None else SEG_A / 2)
	with p.push(R(a0)):
		p.hexa([(r1, -r1 * t, z1), (r2, -r2 * t, z1), (r2, r2 * t, z1), (r1, r1 * t, z1), (r1, -r1 * t, z2), (r2, -r2 * t, z2), (r2, r2 * t, z2), (r1, r1 * t, z2)], material, top)


def uv_strip(p, x, y0, y1, z0, z1, material, u_len=16.0):
	"""A textured strip on the plane at x facing the centre: whole repeats of u_len along y."""
	reps = max(1, round(abs(y1 - y0) / u_len))
	p.face([(x, y0, z0), (x, y1, z0), (x, y1, z1), (x, y0, z1)], material, [(0, 0), (reps, 0), (reps, 1), (0, 1)])


def arch_panel(p, x0, x1, yc, w, half, z0, zs, top, material, soffit=None, n=6, back=None):
	"""A wall slab from x0 (the face toward the centre) to x1, y within half of yc, z0 to top, with a round arched opening of half
	width w: jambs z0 to zs, a half circle above. back: a material for a recess wall closing the opening at x1."""
	soffit = soffit or material
	crown = zs + w
	assert crown < top, (crown, top)
	arc = [(w * math.cos(math.pi / 2 * k / n), zs + w * math.sin(math.pi / 2 * k / n)) for k in range(n + 1)]  # (w, zs) to (0, crown)
	for s in (-1, 1):
		seq = [(s * half, zs)] + [(s * y, z) for y, z in arc] + [(0, top)]
		for x in (x0, x1):
			for a, b in zip(seq, seq[1:]):
				p.face([(x, yc + s * half, top), (x, yc + a[0], a[1]), (x, yc + b[0], b[1])], material)
			p.face([(x, yc + s * w, z0), (x, yc + s * half, z0), (x, yc + s * half, zs), (x, yc + s * w, zs)], material)
		ring = [(s * w, z0)] + [(s * y, z) for y, z in arc]
		for a, b in zip(ring, ring[1:]):
			p.face([(x0, yc + a[0], a[1]), (x0, yc + b[0], b[1]), (x1, yc + b[0], b[1]), (x1, yc + a[0], a[1])], soffit)
		p.face([(x0, yc + s * half, z0), (x0, yc + s * half, top), (x1, yc + s * half, top), (x1, yc + s * half, z0)], material)
	p.face([(x0, yc - half, top), (x0, yc + half, top), (x1, yc + half, top), (x1, yc - half, top)], material)
	if back:
		p.face([(x1 - 0.05, yc - w, z0), (x1 - 0.05, yc + w, z0), (x1 - 0.05, yc + w, crown), (x1 - 0.05, yc - w, crown)], back)


def arch_ring(p, x0, x1, yc, zs, r1, r2, material, n=10, legs=None):
	"""A half-annulus moulding round an arch head, x0 to x1 thick; legs: carry it down the jambs to this z."""
	pts = [(math.cos(math.pi * k / n), math.sin(math.pi * k / n)) for k in range(n + 1)]
	for (c0, s0), (c1, s1) in zip(pts, pts[1:]):
		a, b, c, d = (yc + r1 * c0, zs + r1 * s0), (yc + r2 * c0, zs + r2 * s0), (yc + r2 * c1, zs + r2 * s1), (yc + r1 * c1, zs + r1 * s1)
		p.face([(x0, *a), (x0, *b), (x0, *c), (x0, *d)], material)
		p.face([(x0, *b), (x1, *b), (x1, *c), (x0, *c)], material)
		p.face([(x0, *a), (x0, *d), (x1, *d), (x1, *a)], material)
	if legs is not None:
		for s in (-1, 1):
			p.box((x1 - x0, r2 - r1, zs - legs), ((x0 + x1) / 2, yc + s * (r1 + r2) / 2, (zs + legs) / 2), material)


def ring_uv(p, r1, r2, z, material, n=144, u_len=16.0, a1=0.0, a2=math.tau, flip=False):
	"""A flat ring band with polar UVs: whole repeats of u_len studs round the middle radius, v 0-1 across (1-0 if flip)."""
	reps = max(1, round((a2 - a1) * (r1 + r2) / 2 / u_len))
	v0, v1 = (1, 0) if flip else (0, 1)
	for k in range(n):
		a, b = a1 + (a2 - a1) * k / n, a1 + (a2 - a1) * (k + 1) / n
		ua, ub = reps * k / n, reps * (k + 1) / n
		p.face([pol(r1, a, z), pol(r2, a, z), pol(r2, b, z), pol(r1, b, z)], material, [(ua, v0), (ua, v1), (ub, v1), (ub, v0)])


def ring_flat(p, r1, r2, z, material, n=96):
	for k in range(n):
		a, b = k / n * math.tau, (k + 1) / n * math.tau
		if r1 <= 0:
			p.face([(0, 0, z), pol(r2, a, z), pol(r2, b, z)], material)
		else:
			p.face([pol(r1, a, z), pol(r2, a, z), pol(r2, b, z), pol(r1, b, z)], material)


def merlon(p, c, w, d, h, material="sand"):
	"""A stepped merlon: three steps narrowing upward, the crenellation of the glazed gate, used on every wall top."""
	x, y, z = c
	for k, f in enumerate((1.0, 0.64, 0.28)):
		p.box((d, w * f, h / 3), (x, y, z + h / 3 * (k + 0.5)), material)


def column(p, c, h, r=1.8, n=10, bowl=False):
	"""A banded column: stone base, tapered shaft, two blue bands edged in gold, a flared gold capital; bowl: a fire bowl on top."""
	x, y, z = c
	p.box((r * 3.0, r * 3.0, 1.2), (x, y, z + 0.6), "sandLo")
	hb = h - 3.6
	prof = [(r * 1.25, 1.2, "sandHi"), (r * 1.25, 2.0, "sand"), (r, 2.4, "sand")]
	for f in (0.3, 0.72):
		zb = 2.4 + hb * f
		prof += [(r * 0.97, zb - 0.25, "gold"), (r * 1.1, zb, "blue"), (r * 1.1, zb + 1.6, "gold"), (r * 0.95, zb + 1.85, "sand")]
	prof += [(r * 0.88, h - 2.2, "gold"), (r * 1.5, h - 0.9, "gold"), (r * 1.6, h - 0.5, "sandHi"), (r * 1.6, h, "sandHi")]
	p.lathe(prof, None, n, T((x, y, z)))
	if bowl:
		fire_bowl(p, (x, y, z + h), 1.0)


def fire_bowl(p, c, s=1.0, lit=True, shadow=False):
	"""A bronze bowl with embers and a low-poly flame; the top of the flame is 5.2 s over c."""
	x, y, z = c
	p.lathe([(0.9 * s, 0, "bronze"), (0.7 * s, 0.6 * s, "bronze"), (1.9 * s, 1.5 * s, "gold2"), (2.3 * s, 2.2 * s, "gold"), (2.1 * s, 2.3 * s, "ember"), (0.0, 2.35 * s, "ember")], None, 8, T((x, y, z)))
	if lit:
		rng = random.Random(int(x * 3 + y * 5 + z))
		for k in range(3):
			a = k * 2.1 + rng.uniform(0, 1)
			p.cyl(0.85 * s, (2.0 + 0.5 * k) * s, None, "flame", n=5, r2=0.04, mtx=T((x + 0.55 * s * math.cos(a), y + 0.55 * s * math.sin(a), z + 2.2 * s)), caps=False)
		p.cyl(0.6 * s, 2.0 * s, None, "flameCore", n=5, r2=0.04, mtx=T((x, y, z + 2.2 * s)), caps=False)
		p.fire((x, y, z + 3.6 * s), s, shadow)


def brazier(p, c, s=1.0, shadow=False):
	"""A standing brazier: stone foot, bronze stem with a gold knot, bowl and flame. 11.3 s tall with the flame."""
	x, y, z = c
	p.box((3.4 * s, 3.4 * s, 1.4 * s), (x, y, z + 0.7 * s), "sandLo")
	p.box((2.6 * s, 2.6 * s, 1.0 * s), (x, y, z + 1.9 * s), "sand")
	p.lathe([(0.75 * s, 2.4 * s, "bronze"), (0.5 * s, 3.8 * s, "gold"), (0.85 * s, 4.2 * s, "gold"), (0.5 * s, 4.6 * s, "bronze"), (0.6 * s, 6.1 * s, "bronze")], None, 6, T((x, y, z)))
	fire_bowl(p, (x, y, z + 6.1 * s), s, shadow=shadow)


def chain(p, a, b, sag, links=12, w=0.5, material="iron"):
	"""A chain as alternating flat links along a sagging line."""
	a, b = Vector(a), Vector(b)
	pts = [a.lerp(b, k / links) - Vector((0, 0, sag * 4 * (k / links) * (1 - k / links))) for k in range(links + 1)]
	for k, (q0, q1) in enumerate(zip(pts, pts[1:])):
		p.beam(q0, q1, w if k % 2 == 0 else w * 0.45, material, d=w * 0.45 if k % 2 == 0 else w)


def obelisk(p, c, h, w=5.0):
	x, y, z = c
	p.box((w * 1.8, w * 1.8, 2.0), (x, y, z + 1.0), "sandLo")
	p.box((w * 1.4, w * 1.4, 2.4), (x, y, z + 3.2), "masonry", top="sandHi")
	b, t, z0, z1 = w / 2, w * 0.3, z + 4.4, z + h - w
	p.hexa([(x - b, y - b, z0), (x + b, y - b, z0), (x + b, y + b, z0), (x - b, y + b, z0), (x - t, y - t, z1), (x + t, y - t, z1), (x + t, y + t, z1), (x - t, y + t, z1)], "sand")
	zb = z0 + (z1 - z0) * 0.22
	p.box((w * 0.94, w * 0.94, 2.4), (x, y, zb), "blue")
	for dz in (-1.4, 1.4):
		p.box((w * 1.0, w * 1.0, 0.4), (x, y, zb + dz), "gold")
	for k in range(4):
		a = k * math.pi / 2 + math.pi / 4
		q0, q1 = (x + t * 1.414 * math.cos(a), y + t * 1.414 * math.sin(a), z1), (x + t * 1.414 * math.cos(a + math.pi / 2), y + t * 1.414 * math.sin(a + math.pi / 2), z1)
		p.face([q0, q1, (x, y, z + h)], "goldHi")


# --- Treasure props ---
def chest(p, c, yaw, s=1.0, body="chest"):
	with p.push(T(c) @ R(yaw) @ S(s)):
		p.box((3.4, 2.3, 1.8), (0, 0, 0.9), body, top="coins")
		p.obox((3.5, 2.4, 0.6), T((0, 1.15, 1.8)) @ R(-1.9, "X") @ T((0, -1.2, 0.3)), body)
		for x in (-1.2, 1.2):
			p.box((0.35, 2.4, 1.9), (x, 0, 0.95), "gold")
		p.box((0.6, 0.2, 0.7), (0, -1.2, 1.3), "goldHi")
		p.blob(1.3, (0, 0, 1.7), "coins", squash=0.45, sub=1)


def gem(p, c, material, s=1.0):
	p.obox((0.9 * s, 0.9 * s, 0.9 * s), T(c) @ R(0.8, "X") @ R(0.6, "Y"), material)


def crown(p, c, s=1.0):
	x, y, z = c
	p.cyl(1.7 * s, 1.2 * s, (x, y, z), "gold", n=8, r2=1.95 * s)
	for k in range(8):
		a = k / 8 * math.tau
		p.cyl(0.36 * s, (1.1 if k % 2 == 0 else 0.7) * s, None, "goldHi", n=4, r2=0.02, mtx=T((x + 1.85 * s * math.cos(a), y + 1.85 * s * math.sin(a), z + 1.2 * s)), caps=False)
	p.cyl(1.5 * s, 0.9 * s, (x, y, z + 0.4 * s), "chestRed", n=8)
	gem(p, (x + 1.9 * s, y, z + 0.6 * s), "gemB", 0.6 * s)


def goblet(p, c, s=1.0):
	p.lathe([(0.9 * s, 0, "gold"), (0.25 * s, 0.35 * s, "gold"), (0.25 * s, 1.5 * s, "gold"), (1.15 * s, 3.0 * s, "goldHi"), (0.0, 2.7 * s, "goldHi")], None, 8, T(c))


def urn(p, c, s=1.0, material="urn"):
	p.lathe([(0.9 * s, 0, material), (1.9 * s, 2.0 * s, "gold"), (2.0 * s, 2.5 * s, material), (1.2 * s, 4.6 * s, "urn2"), (1.5 * s, 5.4 * s, "coins"), (0.0, 5.7 * s, "coins")], None, 8, T(c))


def shield(p, c, yaw, tilt, r):
	"""A round sun-burst shield on its rim, leaning back by tilt, facing yaw."""
	m = T(c) @ R(yaw) @ R(math.pi / 2 - tilt, "Y")
	p.cyl(r, 0.6, None, "gold", n=16, mtx=m)
	p.cyl(r * 0.82, 0.14, None, "blue", n=16, mtx=m @ T((0, 0, 0.6)))
	for k in range(16):
		a = k / 16 * math.tau
		w, tip = (0.16, 0.8) if k % 2 == 0 else (0.1, 0.55)
		q = lambda rr, aa: m @ Vector((rr * r * math.cos(aa), rr * r * math.sin(aa), 0.8))
		p.face([q(0.2, a - w), q(tip, a), q(0.2, a + w)], "goldHi")
	p.cyl(r * 0.22, 0.6, None, "goldHi", n=8, mtx=m @ T((0, 0, 0.7)), r2=r * 0.1)


def sword(p, base, yaw, tilt, s=1.0, tip_down=True):
	with p.push(T(base) @ R(yaw) @ R(tilt, "Y") @ S(s)):
		p.box((0.9, 0.22, 7.0), (0, 0, 3.5), "steel")
		p.box((3.2, 0.5, 0.5), (0, 0, 7.2), "gold")
		p.box((0.5, 0.5, 2.0), (0, 0, 8.4), "hilt")
		p.box((0.9, 0.9, 0.9), (0, 0, 9.7), "goldHi")


def trident(p, base, yaw, tilt, s=1.0):
	with p.push(T(base) @ R(yaw) @ R(tilt, "Y") @ S(s)):
		p.box((0.45, 0.45, 12), (0, 0, 6), "gold2")
		p.box((3.6, 0.45, 0.5), (0, 0, 12), "gold")
		for x in (-1.6, 0, 1.6):
			p.cyl(0.32, 3.2 if x == 0 else 2.4, None, "goldHi", n=4, r2=0.03, mtx=T((x, 0, 12.2)), caps=False)


def ingots(p, c, yaw, s=1.0):
	with p.push(T(c) @ R(yaw) @ S(s)):
		for row, n in enumerate((3, 2, 1)):
			for k in range(n):
				p.box((1.1, 2.6, 0.7), ((k - (n - 1) / 2) * 1.25, 0, 0.35 + row * 0.72), "goldHi" if (row + k) % 2 else "gold")


def heap(p, r, c, squash=0.42, material="coins", sub=2):
	p.blob(r, c, material, squash=squash, jitter=0.15, sub=sub)


def stump(p, c, r, h, band=True, n=8):
	x, y, z = c
	p.box((r * 2.5, r * 2.5, 1.2), (x, y, z + 0.6), "sandLo")
	prof = [(r * 1.15, 1.2, "sandHi"), (r, 1.9, "sand")]
	if band:
		prof += [(r, 1.2 + h * 0.55, "blue"), (r * 1.08, 1.2 + h * 0.55 + 1.3, "sand")]
	prof += [(r * 0.96, 1.2 + h, "sandLo"), (r * 0.5, 1.2 + h + 0.4, "sandLo")]
	p.lathe(prof, None, n, T((x, y, z)))


def drum(p, c, yaw, r, ln):
	"""A fallen column drum lying on the floor."""
	p.cyl(r, ln, None, "sand", n=8, mtx=T((c[0], c[1], c[2] + r * 0.92)) @ R(yaw) @ R(math.pi / 2, "Y") @ T((0, 0, -ln / 2)))
	p.cyl(r * 1.06, 1.0, None, "blue", n=8, mtx=T((c[0], c[1], c[2] + r * 0.92)) @ R(yaw) @ R(math.pi / 2, "Y") @ T((0, 0, -ln * 0.2)))


def rubble(p, c, n, size, seed, spread=4.0):
	rng = random.Random(seed)
	for _ in range(n):
		s = size * rng.uniform(0.5, 1.2)
		q = (c[0] + rng.uniform(-spread, spread), c[1] + rng.uniform(-spread, spread), c[2] + s * 0.35)
		p.obox((s * rng.uniform(1.0, 1.8), s, s * 0.8), T(q) @ R(rng.uniform(0, 3)) @ R(rng.uniform(-0.3, 0.3), "X"), rng.choice(("sand", "sand2", "sandLo")))


def coins_flat(p, c, n, spread, seed):
	"""Loose coins lying on the floor: flat hexagons."""
	rng = random.Random(seed)
	for _ in range(n):
		a, d = rng.uniform(0, math.tau), spread * math.sqrt(rng.random())
		x, y, r = c[0] + d * math.cos(a), c[1] + d * math.sin(a), rng.uniform(0.35, 0.6)
		p.face([(x + r * math.cos(k * math.pi / 3), y + r * math.sin(k * math.pi / 3), c[2] + 0.06) for k in range(6)], "goldHi" if rng.random() < 0.5 else "gold")


# --- The winged lion ---
LION_STONE = dict(body="statue", lo="statueLo", w1="statue", w2="blue", w3="gold", beard="blue2", crown="gold", band="goldHi", eye="recess")
LION_GOLD = dict(body="gold", lo="gold2", w1="gold", w2="goldHi", w3="gold", beard="gold2", crown="goldHi", band="goldHi", eye="recess")


def lion(p, mtx, mats=LION_STONE):
	"""A striding winged lion with a crowned, bearded human head, facing local +X, paws on z 0; about 30 long and 36 to the wing
	tips at scale 1. Polychrome: stone body, lapis beard and middle feathers, gold crown and feather tips."""
	M = mats
	with p.push(mtx):
		for x, y, fwd in ((9.5, 3.6, 1.6), (7.0, -3.6, -1.2), (-8.0, 3.6, 1.2), (-10.5, -3.6, -1.6)):
			p.obox((3.4, 3.2, 9.4), T((x, y, 5.2)) @ R(0.1 * fwd, "Y"), M["body"])
			p.box((4.6, 3.8, 1.6), (x + 0.8 + 0.5 * fwd, y, 0.8), M["lo"])
			p.box((3.7, 3.4, 0.7), (x, y, 8.4), M["band"])
		p.box((24, 8.2, 8.0), (0, 0, 13.2), M["body"])
		p.box((8.5, 9.4, 11.0), (9.0, 0, 13.6), M["body"])
		p.box((9.5, 9.2, 9.6), (-8.2, 0, 13.4), M["body"])
		p.box((25, 8.6, 0.8), (0, 0, 10.2), M["band"])  # a belly band
		for k in range(5):  # chest curls: stepped rows
			p.box((1.0, 8.2 - k * 0.9, 1.5), (13.6, 0, 10.2 + k * 1.6), M["lo"])
		p.box((6.4, 6.6, 6.0), (10.6, 0, 20.6), M["body"])  # neck
		p.box((6.6, 6.2, 6.6), (12.6, 0, 25.4), M["body"])  # head: the face stays bare stone
		p.box((1.1, 1.6, 2.4), (16.3, 0, 25.6), M["body"])  # nose
		for y in (-1.7, 1.7):
			p.box((0.3, 1.5, 0.8), (15.95, y, 26.7), M["eye"])
			p.box((0.5, 1.9, 0.5), (16.0, y, 27.4), M["beard"])  # brows
			p.box((1.6, 0.8, 2.6), (12.2, y * 2.0, 25.8), M["lo"])  # ears
		p.box((0.3, 2.6, 0.4), (15.95, 0, 23.9), M["eye"])  # mouth
		for k, (w, h) in enumerate(((6.0, 1.7), (5.2, 1.7), (4.4, 1.7), (3.4, 1.7))):  # the squared beard in tiers, under the chin
			p.box((2.6 - 0.25 * k, w, h), (15.1, 0, 22.6 - k * 1.75), M["beard"])
			p.box((2.7 - 0.25 * k, w + 0.1, 0.3), (15.1, 0, 21.85 - k * 1.75), M["band"])
		p.box((3.4, 7.6, 9.6), (8.6, 0, 23.2), M["beard"])  # the long hair behind, banded
		for z in (19.6, 22.4, 25.2):
			p.box((3.6, 7.8, 0.4), (8.6, 0, z), M["band"])
		p.lathe([(3.6, 28.7, M["band"]), (3.7, 29.6, M["crown"]), (4.0, 33.2, M["band"]), (4.4, 34.0, M["crown"]), (3.4, 35.0, M["crown"]), (0.0, 35.8, M["crown"])], None, 8, T((12.4, 0, 0)))
		for s in (-1, 1):
			p.obox((0.7, 0.8, 4.0), T((15.2, s * 2.6, 31.2)) @ R(s * 0.5, "X"), M["band"])  # horns round the crown
			with p.push(T((6.5, s * 4.9, 17.6)) @ R(-s * math.radians(13))):  # a wing: three rows of feathers fanning back and up
				for j, key in enumerate(("w1", "w2", "w3")):
					for i in range(7):
						th = math.radians(3 + i * 11.5)
						r0, r1 = (0.0, 7.0, 13.0)[j] + 0.25 * i, (9.5, 16.5, 23.0)[j] + (0.9 + 0.5 * j) * i
						c = Vector((-math.cos(th), 0, math.sin(th))) * ((r0 + r1) / 2) + Vector((0, s * 0.5 * j, 0))
						mt = M[key] if i % 2 == 0 else (M["lo"] if j == 0 else M["band"] if j == 2 else M["beard"])
						p.obox((r1 - r0, 0.7, 3.2 + 0.3 * j), T(c) @ R(th, "Y"), mt)
				p.obox((6.0, 1.4, 6.0), T((-1.0, 0, 1.5)) @ R(0.6, "Y"), M["w3"])  # the shoulder boss
		for k, (x, z, a) in enumerate(((-13.6, 14.5, -0.5), (-15.6, 11.0, -0.15), (-15.2, 7.0, 0.5), (-13.2, 4.6, 1.1))):  # the tail
			p.obox((1.5, 1.5, 4.6), T((x, 0, z)) @ R(a, "Y"), M["body"] if k < 3 else M["beard"])


def lion_plinth(p, mtx, ln=30.0, w=15.0, h=17.0):
	with p.push(mtx):
		p.box((ln + 4, w + 4, 2.4), (0, 0, 1.2), "sandLo")
		p.box((ln + 1, w + 1, 1.6), (0, 0, 3.2), "sandHi")
		p.box((ln, w, h - 7.4), (0, 0, 4.0 + (h - 7.4) / 2), "masonry")
		zb = 4.0 + (h - 7.4) * 0.5
		for s in (-1, 1):
			with p.push(R(0 if s > 0 else math.pi)):
				uv_strip(p, -ln / 2 - 0.08, -w / 2 + 0.6, w / 2 - 0.6, zb - 1.3, zb + 1.3, "frieze")
			p.face([(-ln / 2 + 0.6, s * (w / 2 + 0.08), zb - 1.3), (ln / 2 - 0.6, s * (w / 2 + 0.08), zb - 1.3), (ln / 2 - 0.6, s * (w / 2 + 0.08), zb + 1.3), (-ln / 2 + 0.6, s * (w / 2 + 0.08), zb + 1.3)], "frieze", [(0, 0), (2, 0), (2, 1), (0, 1)])
		p.box((ln + 1.6, w + 1.6, 1.4), (0, 0, h - 2.7), "sandHi")
		p.box((ln + 3, w + 3, 0.8), (0, 0, h - 1.6), "gold")
		p.box((ln + 0.6, w + 0.6, 1.2), (0, 0, h - 0.6), "sand")


# --- The floor ---
def floor():
	"""Paving with polar courses: the inner court, 7 lanes with gold lines, the outer court; inlaid bands and spokes. All flat."""
	p = P("KingV2Floor")
	ring_flat(p, 0, DAIS_R - 1, -0.02, "pave", 48)
	for k, r in enumerate(np.arange(DAIS_R - 1, R_IN - 11, 8.0)):  # inner court courses
		ring_uv(p, r, min(r + 8, R_IN - 11), 0, "laneB" if k % 2 else "laneA", flip=bool(k % 2))
	ring_uv(p, R_IN - 11, R_IN - 1, 0.0, "meander", u_len=12.0)
	ring_flat(p, R_IN - 1, R_IN, 0.0, "gold2", 144)
	for k in range(LANES):
		ring_uv(p, R_IN + k * LANE_W, R_IN + (k + 1) * LANE_W, 0, "laneA" if k % 2 == 0 else "laneB", flip=bool(k % 2))
	ring_flat(p, R_OUT, R_OUT + 1, 0.0, "gold2", 144)
	ring_uv(p, R_OUT + 1, R_OUT + 11, 0.0, "meander", u_len=12.0)
	ring_flat(p, R_OUT + 11, R_WALL + 6, -0.01, "pave", 96)
	ring_uv(p, 206, 209, 0.02, "frieze", u_len=16.0)
	ring_flat(p, 209, 209.6, 0.02, "gold2", 144)
	ring_flat(p, 205.4, 206, 0.02, "gold2", 144)
	place(p, tag="floor")
	q = P("KingV2FloorInlay")
	for k in range(1, LANES):  # the lane lines: flat gold, a hair over the paving
		ring_flat(q, R_IN + k * LANE_W - 0.3, R_IN + k * LANE_W + 0.3, 0.03, "gold", 144)
	for k in range(SEG):  # outer court: a glazed spoke toward each pier, gold edged
		a = k * SEG_A
		for r1, r2, hw, m, z in ((180, 204, 1.6, "gold2", 0.02), (181, 203, 1.1, "blue", 0.04), (211, 246, 1.6, "gold2", 0.02), (212, 245, 1.1, "blue", 0.04)):
			q.face([pol(r1, a, z) + pol(hw, a - math.pi / 2), pol(r2, a, z) + pol(hw, a - math.pi / 2), pol(r2, a, z) + pol(hw, a + math.pi / 2), pol(r1, a, z) + pol(hw, a + math.pi / 2)], m)
	for k in range(32):  # inner court: a sun burst round the mound, long and short rays
		a = k / 32 * math.tau
		r2, hw = (97.5, 1.9) if k % 2 == 0 else (88, 1.2)
		q.face([pol(DAIS_R - 2, a - hw / 60, 0.03), pol(r2, a, 0.03), pol(DAIS_R - 2, a + hw / 60, 0.03)], "gold" if k % 2 == 0 else "blue")
	place(q, tag="floor")
	g = P("KingV2Ground")
	ring_flat(g, R_WALL + 6, 4200, -0.5, "ground", 48)
	place(g, tag="backdrop")


def floor_wear():
	"""Broken and lifted flagstones, sand drifts and loose coins outside the lanes: low relief the lanes do not get."""
	p = P("KingV2FloorWear")
	rng = random.Random(21)
	for k in range(46):
		inner = k % 3 == 0
		r, a = (rng.uniform(72, 97), rng.uniform(0, math.tau)) if inner else (rng.uniform(214, 244), rng.uniform(0, math.tau))
		c = pol(r, a, 0)
		if rng.random() < 0.55:  # a lifted, tilted slab over a dark gap
			sx, sy = rng.uniform(4, 7), rng.uniform(3, 5)
			p.obox((sx + 0.8, sy + 0.8, 0.08), T((c.x, c.y, 0.03)) @ R(a + 0.3), "recess")
			p.obox((sx, sy, 0.5), T((c.x, c.y, 0.3)) @ R(a + 0.3) @ R(rng.uniform(-0.12, 0.12), "X") @ R(rng.uniform(-0.1, 0.1), "Y"), "sandHi" if rng.random() < 0.5 else "sand2")
		else:  # a sand drift
			p.blob(rng.uniform(3, 6), (c.x, c.y, 0), "sandOut", squash=0.12, sub=1, rng=rng)
	for k in range(SEG):  # sand blown against the podium foot
		if k % 3 != 1:
			a = (k + 0.5) * SEG_A + rng.uniform(-0.05, 0.05)
			if abs((a - GATE_A + math.pi) % math.tau - math.pi) > 0.3:
				c = pol(R_WALL - 2.5, a, 0)
				p.blob(rng.uniform(5, 9), (c.x, c.y, 0), "sandOut", squash=0.2, sub=1, rng=rng)
	place(p)


# --- The stadium bay: podium, tiers, arcade. Built round +X, 9 degrees wide ---
def bay(variant):
	p = P(f"KingV2Bay{variant}")
	t = math.tan(SEG_A / 2)
	hw = R_WALL * t
	Z_TOP, R_TOP = G["Z_TOP"], G["R_TOP"]
	# podium: plinth course, an arched niche, a pilaster on the bay line, cornice, tile frieze, cap
	chord_box(p, R_WALL - 1.3, R_WALL + 0.2, 0, 2.4, "sandLo")
	chord_box(p, R_WALL - 0.8, R_WALL + 0.2, 2.4, 3.2, "sandHi")
	arch_panel(p, R_WALL, R_WALL + 4.5, 0, 7.5, hw, 0, 7.0, 16.6, "masonry", soffit="sandLo", back="recess")
	arch_ring(p, R_WALL - 0.5, R_WALL, 0, 7.0, 7.5, 8.7, "sandHi", n=8, legs=3.2)
	p.box((0.9, 2.2, 2.0), (R_WALL - 0.6, 0, 15.2), "gold")  # the key stone
	for s in (-1, 1):
		p.box((1.6, 2.5, 13.4), (R_WALL - 0.7, s * (hw - 1.25), 9.9), "sand")
		p.box((2.0, 2.7, 1.0), (R_WALL - 0.8, s * (hw - 1.35), 3.7), "sandLo")
		p.box((2.2, 2.9, 0.9), (R_WALL - 0.9, s * (hw - 1.45), 16.2), "sandHi")
	chord_box(p, R_WALL - 1.2, R_WALL + 4.5, 16.6, 17.4, "sandHi")
	chord_box(p, R_WALL - 0.3, R_WALL + 4.5, 17.4, 19.5, "blue2")
	uv_strip(p, R_WALL - 0.34, -hw, hw, 17.4, 19.5, "frieze", 16.0 * hw * 2 / 32.0)
	chord_box(p, R_WALL - 1.0, R_STAND + 0.2, 19.5, POD_H, "sandHi", top="pave")
	# the niche's treasure: two variants
	if variant == 0:
		heap(p, 5.0, (R_WALL + 1.6, 0.5, 0), 0.55, sub=1)
		urn(p, (R_WALL + 1.6, -3.6, 0.6), 1.0)
		chest(p, (R_WALL - 0.2, 3.0, 1.2), 1.2, 0.9, "chestBlue")
	else:
		urn(p, (R_WALL + 1.8, 2.6, 0), 1.25, "urn2")
		urn(p, (R_WALL + 1.4, -2.4, 0), 1.0)
		heap(p, 3.4, (R_WALL + 0.6, -0.4, 0), 0.4, sub=1)
		ingots(p, (R_WALL - 0.4, -4.4, 0.4), 0.5, 0.9)
	# a bronze ring and a chain swag under the frieze
	for s in (-1, 1):
		p.box((0.5, 1.3, 1.3), (R_WALL - 0.9, s * (hw - 4.2), 14.6), "bronze")
	chain(p, (R_WALL - 1.1, -(hw - 4.2), 14.2), (R_WALL - 1.1, -9.2, 14.2), 1.6, 8, 0.45)
	chain(p, (R_WALL - 1.1, hw - 4.2, 14.2), (R_WALL - 1.1, 9.2, 14.2), 1.6, 8, 0.45)
	# tiers of seats: parapet with a blue band and a gold cap, four seat steps, cushions
	rng = random.Random(40 + variant)
	for i in range(G["tiers"]):
		r0, z0 = R_STAND + i * TIER_D, POD_H + i * TIER_H
		chord_box(p, r0, r0 + 1.4, z0, z0 + 4.6, "masonry")
		chord_box(p, r0 - 0.15, r0 + 1.55, z0 + 2.5, z0 + 3.7, "blue")
		chord_box(p, r0 - 0.3, r0 + 1.7, z0 + 4.6, z0 + 5.1, "gold")
		chord_box(p, r0 - 0.3, r0 + 1.7, z0, z0 + 0.6, "sandLo")
		d = (TIER_D - 5.0) / 4
		for j in range(4):
			rs = r0 + 5.0 + j * d
			chord_box(p, rs, rs + d + (0.0 if j < 3 else 0.01), z0 + j * 4, z0 + (j + 1) * 4, "sand2" if j % 2 else "sand", top="sandHi")
			for _ in range(1):  # cushions and cloths left on the seats
				y = rng.uniform(-0.8, 0.8) * rs * t
				p.box((2.6, rng.uniform(2.5, 6.0), 0.5), (rs + 2.2, y, z0 + (j + 1) * 4 + 0.25), rng.choice(("banner", "blue", "cream", "banner2", "teal")))
		ya = (0.5 if variant == 0 else -0.5) * r0 * t  # an aisle carpet up the steps, blue or red by bay
		for j in range(4):
			rs = r0 + 5.0 + j * d
			cm = "blue" if variant == 0 else "banner"
			p.face([(rs - 0.06, ya - 2.4, z0 + j * 4), (rs - 0.06, ya + 2.4, z0 + j * 4), (rs - 0.06, ya + 2.4, z0 + (j + 1) * 4 + 0.06), (rs - 0.06, ya - 2.4, z0 + (j + 1) * 4 + 0.06)], cm)
			p.face([(rs - 0.06, ya - 2.4, z0 + (j + 1) * 4 + 0.06), (rs - 0.06, ya + 2.4, z0 + (j + 1) * 4 + 0.06), (rs + d, ya + 2.4, z0 + (j + 1) * 4 + 0.06), (rs + d, ya - 2.4, z0 + (j + 1) * 4 + 0.06)], cm)
		if i == 0 and variant == 1:  # sun shields hung on the first parapet
			for y in (-8.5, 8.5):
				p.cyl(1.9, 0.5, None, "gold", n=10, mtx=T((r0 - 0.2, y, z0 + 2.9)) @ R(-math.pi / 2, "Y"))
				p.cyl(0.8, 0.4, None, "blue", n=6, mtx=T((r0 - 0.7, y, z0 + 2.9)) @ R(-math.pi / 2, "Y"))
		if (i + variant) % 2 == 1:  # a doorway into the stands
			p.box((0.4, 7.4, 9.0), (r0 + 4.9, 0, z0 + 4.5), "sandHi")
			p.box((0.5, 5.4, 7.8), (r0 + 4.75, 0, z0 + 3.9), "recess")
	# the top walk and the outer wall under it
	chord_box(p, R_TOP, R_TOP + 16, Z_TOP - 2.0, Z_TOP, "sandLo", top="pave")
	chord_box(p, R_TOP + 12, R_TOP + 16, -0.5, Z_TOP - 2.0, "masonry")
	# the arcade: two round arches a bay, half columns with gold capitals, key stones, cornice, tile frieze, stepped merlons
	RA = R_TOP + 3.0
	spr, top = Z_TOP + G["ARC_SPR"], Z_TOP + G["ARC_H"]
	for h in (-1, 1):
		with p.push(R(h * SEG_A / 4)):
			hw2 = RA * math.tan(SEG_A / 4)
			arch_panel(p, RA, RA + 6, 0, hw2 - 3.4, hw2, Z_TOP, spr, top, "masonry", soffit="sandLo", n=6)
			arch_ring(p, RA - 0.5, RA, 0, spr, hw2 - 3.4, hw2 - 2.3, "sandHi", n=8)
			p.box((1.0, 2.0, 2.6), (RA - 0.6, 0, spr + hw2 - 2.6), "gold")
			p.box((1.2, 6.9, 1.0), (RA - 0.5, hw2, spr - 0.5), "sandHi")
			col = [(1.9, 0, "sandLo"), (1.9, 1.2, "sand"), (1.45, 1.6, "sand"), (1.45, 6.0, "blue"), (1.5, 7.3, "sand"), (1.3, spr - Z_TOP - 2.6, "gold"), (2.1, spr - Z_TOP - 1.2, "sandHi"), (2.1, spr - Z_TOP - 1.0, "sandHi")]
			p.lathe(col, None, 8, T((RA - 1.0, hw2, Z_TOP)))
			# a hanging lamp in each arch
			zc = spr + hw2 - 3.4
			chain(p, (RA + 3, 0, zc), (RA + 3, 0, zc - 7.0), 0, 5, 0.4)
			p.lathe([(0.3, zc - 9.6, "bronze"), (1.5, zc - 8.6, "gold2"), (1.7, zc - 7.6, "gold"), (1.4, zc - 7.5, "lampGlow"), (0.0, zc - 6.4, "lampGlow")], None, 6, T((RA + 3, 0, 0)))
			p.fire((RA + 3, 0, zc - 7.2), 0.35)
	chord_box(p, RA - 1.3, RA + 7.3, top, top + 1.5, "sandHi")
	chord_box(p, RA - 0.3, RA + 6.3, top + 1.5, top + 4.4, "blue2")
	uv_strip(p, RA - 0.34, -RA * t, RA * t, top + 1.5, top + 4.4, "frieze", 16.0 * RA * t * 2 / 48.0)
	chord_box(p, RA - 1.0, RA + 7.0, top + 4.4, top + 5.4, "sandHi")
	ztop = top + 5.4
	if G["storeys"] == 2:  # C: an upper loggia of small banded columns under a second frieze
		for k in range(4):
			y = (k - 1.5) * RA * t / 2
			column(p, (RA + 1.5, y, ztop), 19.0, 1.5, 8)
		chord_box(p, RA - 0.6, RA + 6.6, ztop + 19.0, ztop + 21.0, "sandHi")
		chord_box(p, RA - 0.2, RA + 6.2, ztop + 21.0, ztop + 24.4, "blue2")
		uv_strip(p, RA - 0.24, -RA * t, RA * t, ztop + 21.0, ztop + 24.4, "frieze", 16.0 * RA * t * 2 / 48.0)
		chord_box(p, RA - 1.0, RA + 7.0, ztop + 24.4, ztop + 26.0, "gold")
		chord_box(p, RA + 5.0, RA + 6.2, ztop, ztop + 19.0, "masonry")  # the loggia's back wall, with a window
		ztop += 26.0
	for k in range(4):
		merlon(p, (RA + 0.6, (k - 1.5) * RA * t / 2, ztop), 7.0, 2.4, 6.0, "sand" if k % 2 else "sandHi")
	if variant == 0:  # a mast and a red pennant on every second bay line
		y = -RA * t
		p.box((0.5, 0.5, 20), (RA + 2.5, y, ztop + 10), "gold2")
		p.box((1.0, 1.0, 1.0), (RA + 2.5, y, ztop + 20.5), "goldHi")
		p.face([(RA + 2.5, y + 0.3, ztop + 19.6), (RA + 2.5, y + 0.3, ztop + 13.6), (RA + 1.2, y + 12.5, ztop + 15.6)], "banner")
		p.face([(RA + 2.5, y + 0.3, ztop + 18.4), (RA + 2.5, y + 0.3, ztop + 14.8), (RA + 1.6, y + 9.0, ztop + 16.2)], "gold")
	return p


def awning():
	"""A striped cloth awning over the top tier on four poles: one bay wide, sagging between the poles."""
	p = P("KingV2Awning")
	Z_TOP, R_TOP = G["Z_TOP"], G["R_TOP"]
	t = math.tan(SEG_A / 2)
	r1, r2 = R_TOP - 26.0, R_TOP + 2.6
	z1, z2 = Z_TOP + 8.0, Z_TOP + 21.0
	n, strips = 5, 6
	for k in range(strips):
		for j in range(n):
			f0, f1 = j / n, (j + 1) / n
			ra, rb = r1 + (r2 - r1) * f0, r1 + (r2 - r1) * f1
			za, zb = z1 + (z2 - z1) * f0 - 3.0 * math.sin(math.pi * f0), z1 + (z2 - z1) * f1 - 3.0 * math.sin(math.pi * f1)
			ya, yb = -0.86 + 1.72 * k / strips, -0.86 + 1.72 * (k + 1) / strips
			p.face([(ra, ya * ra * t, za), (rb, ya * rb * t, zb), (rb, yb * rb * t, zb), (ra, yb * ra * t, za)], "banner" if k % 2 == 0 else "cream")
	for s in (-1, 1):
		p.box((0.6, 0.6, 14.0), (r1, s * 0.86 * r1 * t, Z_TOP - 6.0 + 7.0), "gold2")
		p.box((1.1, 1.1, 1.1), (r1, s * 0.86 * r1 * t, Z_TOP + 8.4), "goldHi")
		p.beam((r1, s * 0.86 * r1 * t, z1), (r2, s * 0.86 * r2 * t, z2), 0.4, "wood")
	for k in range(strips + 1):  # a gold fringe on the front edge
		y = (-0.86 + 1.72 * k / strips) * r1 * t
		p.face([(r1, y - 1.6, z1), (r1, y + 1.6, z1), (r1 - 0.3, y, z1 - 2.2)], "gold")
	return p


def banner_set():
	"""Two tall banded columns on the podium walk with fire bowls, a gold rod, and a long red banner with the winged sun."""
	p = P("KingV2Banner")
	h = min(G["Z_TOP"] - POD_H + 4.0, 62.0)
	x, hy = R_WALL + 2.6, 11.5
	for s in (-1, 1):
		column(p, (x, s * hy, POD_H), h, 2.1, 10, bowl=True)
	zr = POD_H + h - 5.0
	p.beam((x, -hy, zr), (x, hy, zr), 0.7, "gold")
	for s in (-1, 1):
		p.box((1.2, 1.2, 1.2), (x, s * 8.6, zr), "goldHi")
	n, w, ln = 8, 8.0, 40.0
	for j in range(n):  # the cloth: hangs toward the centre side of the rod, with a slow billow
		f0, f1 = j / n, (j + 1) / n
		xa, xb = x - 0.5 - 1.3 * math.sin(f0 * 4.0) * f0, x - 0.5 - 1.3 * math.sin(f1 * 4.0) * f1
		za, zb = zr - ln * f0, zr - ln * f1
		p.face([(xa, -w, za), (xa, w, za), (xb, w, zb), (xb, -w, zb)], "bannerTex", [(0, 1 - f0), (1, 1 - f0), (1, 1 - f1), (0, 1 - f1)])
	xe, ze = x - 0.5 - 1.3 * math.sin(4.0), zr - ln
	for s in (-1, 1):  # a swallow tail with gold tassels
		p.face([(xe, s * w, ze), (xe, 0, ze), (xe - 0.3, s * w * 0.55, ze - 6.0)], "banner")
		p.box((0.6, 0.6, 1.6), (xe - 0.3, s * w * 0.55, ze - 6.6), "gold")
	return p


def stairway():
	"""A grand stair up the podium, toward the centre: 10 steps between low side walls with lion-paw blocks."""
	p = P("KingV2Stair")
	n, w = 10, 16.0
	for k in range(n):
		x0 = R_WALL - 0.5 - (n - k) * 2.6
		p.box((R_WALL + 1 - x0, w, 2.0), ((x0 + R_WALL + 1) / 2, 0, k * 2.0 + 1.0), "sand" if k % 2 else "sand2", top="sandHi")
	for s in (-1, 1):
		p.hexa([(R_WALL - 27.5, s * (w / 2 + 2.4) - 1.2, 0), (R_WALL + 1, s * (w / 2 + 2.4) - 1.2, 0), (R_WALL + 1, s * (w / 2 + 2.4) + 1.2, 0), (R_WALL - 27.5, s * (w / 2 + 2.4) + 1.2, 0),
			(R_WALL - 27.5, s * (w / 2 + 2.4) - 1.2, 3.0), (R_WALL + 1, s * (w / 2 + 2.4) - 1.2, 23.0), (R_WALL + 1, s * (w / 2 + 2.4) + 1.2, 23.0), (R_WALL - 27.5, s * (w / 2 + 2.4) + 1.2, 3.0)], "masonry", top="sandHi")
		p.box((4.0, 4.0, 5.0), (R_WALL - 29, s * (w / 2 + 2.4), 2.5), "sandLo", top="gold")
	p.box((26, 5.0, 0.12), (R_WALL - 13, 0, 2.08), "banner")  # a red runner on the lowest tread; the rest reads from its colour
	for k in range(n):
		x0 = R_WALL - 0.5 - (n - k) * 2.6
		p.box((2.7, 5.0, 0.1), (x0 + 1.3, 0, (k + 1) * 2.0 + 0.05), "banner")
	return p


# --- The gate, at angle 0 here (placed at GATE_A): towers, glazed arch wall, doors, emblem ---
def gate():
	p = P("KingV2Gate")
	HT = G["tower_h"]
	HW = HT - 30.0
	x0 = R_WALL - 8.0
	for s in (-1, 1):
		yc = s * 28.0
		p.box((36, 26, HT), (x0 + 16, yc, HT / 2), "masonry")
		p.box((37.5, 27.5, 5.0), (x0 + 16, yc, 2.5), "sandLo")
		p.box((38, 28, 1.6), (x0 + 16, yc, 5.8), "sandHi")
		for dy in (-1, 1):  # corner buttresses
			p.box((3.4, 3.4, HT - 6), (x0 - 0.4, yc + dy * 11.6, HT / 2 + 3), "sand")
		# the glazed face panel in a gold frame, with a beast frieze high and low
		z1, z2 = 30.0, HT - 30.0
		p.box((0.8, 17.6, z2 - z1 + 1.6), (x0 - 0.2, yc, (z1 + z2) / 2), "gold")
		p.box((1.0, 16.0, z2 - z1), (x0 - 0.4, yc, (z1 + z2) / 2), "glazed")
		p.box((1.3, 3.0, z2 - z1 - 16), (x0 - 0.5, yc, (z1 + z2) / 2), "recess")  # a tall slit window
		p.box((1.5, 4.4, 1.0), (x0 - 0.5, yc, (z1 + z2) / 2 + (z2 - z1 - 16) / 2 + 0.5), "gold")
		for z in (14.0, 22.0, HT - 20.0):
			p.box((37.4, 27.4, 2.6), (x0 + 16, yc, z + 1.3), "blue2")
			uv_strip(p, x0 - 2.74, yc - 13.7, yc + 13.7, z, z + 2.6, "frieze")
			p.box((37.8, 27.8, 0.5), (x0 + 16, yc, z - 0.25), "gold")
			p.box((37.8, 27.8, 0.5), (x0 + 16, yc, z + 2.85), "gold")
		p.box((40, 30, 2.4), (x0 + 16, yc, HT - 8.8), "sandHi")
		p.box((38, 28, 7.6), (x0 + 16, yc, HT - 3.8), "glazed")
		p.box((40.4, 30.4, 1.2), (x0 + 16, yc, HT + 0.6), "gold")
		for k in range(4):
			merlon(p, (x0 - 1.4, yc + (k - 1.5) * 7.3, HT + 1.2), 6.0, 2.6, 7.0, "sandHi")
			merlon(p, (x0 + 33.4, yc + (k - 1.5) * 7.3, HT + 1.2), 6.0, 2.6, 7.0, "sandHi")
		for k in range(4):
			with p.push(T((x0 + 16 + (k - 1.5) * 8.5, yc + s * 14.4, HT + 1.2)) @ R(math.pi / 2)):
				merlon(p, (0, 0, 0), 6.0, 2.6, 7.0, "sandHi")
		# a great banner down each tower's inner flank is left out: the face is the glazed panel
		p.box((0.7, 0.7, 26), (x0 + 16, yc, HT + 14), "gold2")
		p.face([(x0 + 16, yc + 0.4, HT + 26), (x0 + 16, yc + 0.4, HT + 16), (x0 + 15, yc + 18, HT + 19.5)], "banner")
		p.face([(x0 + 16, yc + 0.4, HT + 24), (x0 + 16, yc + 0.4, HT + 18), (x0 + 15.4, yc + 12, HT + 20.3)], "gold")
	# the arch wall between the towers: glazed, with nested gold and blue mouldings
	w, zs = 10.5, 30.0
	xw = x0 + 4.0
	arch_panel(p, xw, xw + 14, 0, w, 15.0, 0, zs, HW, "glazed", soffit="blue2", n=10)
	arch_ring(p, xw - 1.0, xw, 0, zs, w, w + 1.3, "gold", n=12, legs=0.0)
	arch_ring(p, xw - 0.6, xw, 0, zs, w + 1.3, w + 3.3, "blue", n=12, legs=0.0)
	arch_ring(p, xw - 1.2, xw, 0, zs, w + 3.3, w + 4.4, "gold", n=12, legs=0.0)
	for k in range(11):  # the rayed fan over the arch
		a = math.pi * (k + 0.5) / 11
		r1, r2, hw = w + 5.4, (w + 16.5 if k % 2 == 1 else w + 12.5), 0.085
		q = lambda r, aa: (xw - 0.25, r * math.cos(aa), zs + r * math.sin(aa))
		if abs(q(r2, a)[1]) < 14.4:
			p.face([q(r1, a - hw), q(r2, a), q(r1, a + hw)], "goldHi")
	# our winged sun over the fan, in relief
	ze = min(zs + w + 26.0, HW - 22.0)
	p.cyl(4.2, 1.2, None, "goldHi", n=14, mtx=T((xw, 0, ze)) @ R(-math.pi / 2, "Y"))
	p.cyl(5.4, 0.6, None, "gold", n=14, mtx=T((xw, 0, ze)) @ R(-math.pi / 2, "Y"))
	for s in (-1, 1):
		for j in range(3):
			p.obox((0.7, 8.2 - j * 1.7, 1.5), T((xw - 0.4, s * (6.0 + (8.2 - j * 1.7) / 2), ze + 1.6 - j * 1.8)) @ R(s * 0.10, "X"), "gold" if j != 1 else "goldHi")
	for z in (HW - 14.0,):
		p.box((14.6, 30, 3.0), (xw + 7, 0, z + 1.5), "blue2")
		uv_strip(p, xw - 0.34, -15, 15, z, z + 3.0, "frieze")
		p.box((15.0, 30, 0.5), (xw + 7, 0, z - 0.25), "gold")
		p.box((15.0, 30, 0.5), (xw + 7, 0, z + 3.25), "gold")
	p.box((16, 30, 1.6), (xw + 7, 0, HW + 0.8), "gold")
	for k in range(4):
		merlon(p, (xw + 1.2, (k - 1.5) * 7.4, HW + 1.6), 6.0, 2.6, 7.0, "sandHi")
	# the doors: bronze leaves swung open toward the arena, gold bands and studs, a gold sun grille in the arch head
	for s in (-1, 1):
		with p.push(T((xw + 1.0, s * w, 0)) @ R(s * math.radians(-62))):
			p.box((1.0, w, zs), (0, -s * w / 2, zs / 2), "bronze")
			for z in (4.0, 12.0, 20.0, 27.0):
				p.box((1.3, w, 1.4), (0, -s * w / 2, z), "gold")
				for k in range(4):
					p.box((1.7, 0.8, 0.8), (0, -s * (1.4 + k * 2.6), z), "goldHi")
			p.box((1.5, 1.2, 4.0), (-0.3, -s * (w - 1.0), 14.0), "goldHi")
	for k in range(9):
		a = math.pi * (k + 0.5) / 9
		p.beam((xw + 2, 0, zs), (xw + 2, w * math.cos(a), zs + w * math.sin(a)), 0.5, "gold")
	p.box((1.0, 2 * w, 0.9), (xw + 2, 0, zs + 0.45), "gold")
	# flanking columns with fire bowls, a low apron of three steps
	for s in (-1, 1):
		column(p, (x0 - 5.5, s * 15.5, 1.5), 54.0, 2.6, 10, bowl=True)
	for k in range(3):
		p.box((14.0 - k * 4.0, 50 - k * 4, 0.5), (x0 - 7.0 + k * 2.0, 0, 0.25 + k * 0.5), "sandHi" if k % 2 == 0 else "sand")
	p.box((34, 8.0, 0.1), (x0 - 4, 0, 1.56), "banner")
	# chains from the towers down to the lions' plinths are added with the statues
	return p


def statues():
	"""The two winged lions on tall plinths flanking the gate towers, facing the mound, chained to the towers; a brazier by each.
	A and B: on the court against the podium. C: colossal, raised on a block built into the first tiers of the stands."""
	out = []
	s_l = G["lion_s"]
	high = s_l > 1.3
	for side in (-1, 1):
		p = P("KingV2Lion")
		y = side * (41.0 + 7.5 * s_l + 5.0)
		x, ph = (R_WALL + 28.0, POD_H + TIER_H + 4.0) if high else (R_WALL - 19.4, 15.0 * s_l)
		lion_plinth(p, T((x, y, 0)), 32.0 * s_l, 15.0 * s_l, ph)
		lion(p, T((x + 1.0, y, ph)) @ R(math.pi) @ S(s_l))
		for dy in (-1, 1):
			chain(p, (x + dy * 6.0 * s_l, y - side * 7.6 * s_l, ph - 1.0), (x + dy * 9.0, side * 41.2, ph + 26.0), 5.0, 14, 0.9, "bronze")
		brazier(p, (R_WALL - 12.0, y + side * (7.5 * s_l + 9.0), 0), 1.25, shadow=True)
		G.setdefault("lion_pos", (R(GATE_A) @ Vector((x, y, ph)), s_l))
		out.append(p)
	return out


def royal_box():
	"""The royal box opposite the gate, crowd-less: a balcony over the podium on arches, a canopy on banded columns, the empty
	gold throne, a banner hung over the rail, two stairs, two small winged lions. Built round +X, placed at GATE_A + pi."""
	p = P("KingV2RoyalBox")
	x0, x1, hy, zb = R_WALL - 13.0, R_WALL + 30.0, 23.0, 26.0
	p.box((x1 - x0, 2 * hy, zb), ((x0 + x1) / 2, 0, zb / 2), "masonry", top="pave")
	p.box((x1 - x0 + 2, 2 * hy + 2, 2.6), ((x0 + x1) / 2, 0, 1.3), "sandLo")
	for y in (-14.0, 0.0, 14.0):  # blind arches on the front
		arch_ring(p, x0 - 0.5, x0, y, 9.0, 4.6, 5.8, "sandHi", n=8, legs=2.6)
		p.box((0.3, 9.2, 6.4), (x0 - 0.1, y, 5.8), "recess")
		p.cyl(4.6, 0.3, None, "recess", n=12, mtx=T((x0 - 0.2, y, 9.0)) @ R(-math.pi / 2, "Y"))
		heap(p, 3.2, (x0 - 1.0, y, 2.6), 0.45, sub=1)
	p.box((x1 - x0 + 1, 2 * hy + 1, 2.6), ((x0 + x1) / 2, 0, zb - 6.0), "blue2")
	uv_strip(p, x0 - 0.54, -hy, hy, zb - 7.3, zb - 4.7, "frieze")
	p.box((x1 - x0 + 2, 2 * hy + 2, 1.0), ((x0 + x1) / 2, 0, zb - 0.5), "gold")
	for k in range(9):  # the rail: gold posts and a rail
		y = (k - 4) * hy / 4.2
		p.box((0.9, 0.9, 3.6), (x0 + 0.8, y, zb + 1.8), "gold")
	p.box((1.2, 2 * hy, 0.7), (x0 + 0.8, 0, zb + 3.8), "goldHi")
	# the canopy: four tall banded columns, gold beams, a red and gold cloth roof, a stepped pediment with the sun
	hc = 34.0
	for cx in (x0 + 4.0, x0 + 30.0):
		for s in (-1, 1):
			column(p, (cx, s * (hy - 3.5), zb), hc, 2.0, 10)
	zt = zb + hc
	for s in (-1, 1):
		p.box((30, 2.2, 2.4), (x0 + 17, s * (hy - 3.5), zt + 1.2), "gold2")
	for cx in (x0 + 4.0, x0 + 30.0):
		p.box((2.2, 2 * hy - 4, 2.4), (cx, 0, zt + 1.2), "gold2")
	n = 6
	for k in range(8):
		ya, yb = -hy + 3 + k * (2 * hy - 6) / 8, -hy + 3 + (k + 1) * (2 * hy - 6) / 8
		for j in range(n):
			f0, f1 = j / n, (j + 1) / n
			xa, xb = x0 + 2 + 30 * f0, x0 + 2 + 30 * f1
			za, zc = zt + 2.5 - 3.0 * math.sin(math.pi * f0), zt + 2.5 - 3.0 * math.sin(math.pi * f1)
			p.face([(xa, ya, za), (xb, ya, zc), (xb, yb, zc), (xa, yb, za)], "banner" if k % 2 == 0 else "banner2")
	for k in range(9):
		y = -hy + 3 + k * (2 * hy - 6) / 8
		p.face([(x0 + 2, y - 2.6, zt + 2.5), (x0 + 2, y + 2.6, zt + 2.5), (x0 + 1.7, y, zt - 1.5)], "gold")
	p.box((2.4, 2 * hy - 2, 3.0), (x0 + 3.2, 0, zt + 4.0), "sandHi")
	for k in range(5):
		merlon(p, (x0 + 3.2, (k - 2) * 8.4, zt + 5.5), 6.4, 2.4, 6.0, "sandHi")
	p.cyl(4.0, 1.0, None, "goldHi", n=14, mtx=T((x0 + 1.9, 0, zt + 4.0)) @ R(-math.pi / 2, "Y"))
	for s in (-1, 1):
		for j in range(3):
			p.obox((0.6, 7.4 - j * 1.6, 1.3), T((x0 + 1.7, s * (5.6 + (7.4 - j * 1.6) / 2), zt + 5.0 - j * 1.5)), "gold")
	# the throne: three gold-edged steps, a seat, a high back with a sun disc, lion arm rests; empty
	tx = x0 + 26.0
	for k in range(3):
		p.box((12 - k * 2.4, 16 - k * 3, 1.0), (tx + k * 1.2, 0, zb + 0.5 + k), "sandHi" if k % 2 == 0 else "blue")
		p.box((12.2 - k * 2.4, 16.2 - k * 3, 0.25), (tx + k * 1.2, 0, zb + 1.0 + k), "gold")
	p.box((5.0, 6.4, 3.0), (tx + 3.0, 0, zb + 4.5), "gold")
	p.box((4.6, 5.6, 0.7), (tx + 2.8, 0, zb + 6.3), "banner")
	p.box((1.4, 7.4, 13.0), (tx + 5.4, 0, zb + 9.5), "gold")
	p.box((1.0, 5.0, 7.0), (tx + 4.8, 0, zb + 10.4), "banner")
	p.cyl(3.4, 0.9, None, "goldHi", n=14, mtx=T((tx + 5.0, 0, zb + 17.6)) @ R(-math.pi / 2, "Y"))
	for k in range(12):
		a = k / 12 * math.tau
		p.beam((tx + 5.2, 3.4 * math.cos(a), zb + 17.6 + 3.4 * math.sin(a)), (tx + 5.2, 5.2 * math.cos(a), zb + 17.6 + 5.2 * math.sin(a)), 0.5, "gold")
	for s in (-1, 1):
		p.box((4.8, 1.2, 2.2), (tx + 2.8, s * 3.6, zb + 6.6), "goldHi")
		p.box((1.4, 1.6, 1.6), (tx + 0.2, s * 3.6, zb + 7.4), "gold")
		fire_bowl(p, (x0 + 3.0, s * (hy - 9.0), zb), 1.2)
		p.box((3.0, 3.0, 0.01), (x0 + 3.0, s * (hy - 9.0), zb), "bronze")
	# the banner over the rail, down the front
	n, w, ln = 6, 6.5, 21.0
	for j in range(n):
		f0, f1 = j / n, (j + 1) / n
		p.face([(x0 - 0.9 - 0.4 * math.sin(f0 * 3), -w, zb + 4.2 - ln * f0), (x0 - 0.9 - 0.4 * math.sin(f0 * 3), w, zb + 4.2 - ln * f0), (x0 - 0.9 - 0.4 * math.sin(f1 * 3), w, zb + 4.2 - ln * f1), (x0 - 0.9 - 0.4 * math.sin(f1 * 3), -w, zb + 4.2 - ln * f1)],
			"bannerTex", [(0, 1 - f0 * 0.62), (1, 1 - f0 * 0.62), (1, 1 - f1 * 0.62), (0, 1 - f1 * 0.62)])
	p.box((30, 6.0, 0.1), (x0 + 15, 0, zb + 0.06), "banner")
	# stairs along the podium on both sides, and two small winged lions on the stair heads
	for s in (-1, 1):
		for k in range(13):
			y = s * (hy + 1.3 + (12 - k) * 2.6)
			p.box((9.0, 2.6, (k + 1) * 2.0), (R_WALL - 5.0, y, (k + 1) * 1.0), "sand" if k % 2 else "sand2", top="sandHi")
		p.box((1.4, 36.0, 3.0), (R_WALL - 10.0, s * (hy + 19.0), 1.5), "masonry", top="sandHi")
		lion_plinth(p, T((x0 - 6.0, s * (hy + 9.0), 0)) @ R(0), 14.0, 7.0, 7.0)
		lion(p, T((x0 - 6.0, s * (hy + 9.0), 7.0)) @ R(math.pi) @ S(0.42))
	return p


def side_portal():
	"""A champions' door in the podium (east and west): a projecting frame, a raised gold portcullis on chains, two obelisks."""
	p = P("KingV2Portal")
	x0 = R_WALL - 7.0
	arch_panel(p, x0, R_WALL + 3, 0, 8.0, 17.0, 0, 13.0, 30.0, "masonry", soffit="sandLo", n=8, back="recess")
	arch_ring(p, x0 - 0.7, x0, 0, 13.0, 8.0, 9.6, "gold", n=10, legs=0.0)
	arch_ring(p, x0 - 0.4, x0, 0, 13.0, 9.6, 11.4, "blue", n=10, legs=0.0)
	p.box((11, 35.4, 2.6), (x0 + 5, 0, 26.0 + 1.3), "blue2")
	uv_strip(p, x0 - 0.74, -17.7, 17.7, 26.0, 28.6, "frieze")
	p.box((12, 36, 1.2), (x0 + 5, 0, 30.6), "gold")
	for k in range(5):
		merlon(p, (x0 + 1.4, (k - 2) * 7.0, 31.2), 6.0, 2.4, 6.0, "sandHi")
	for k in range(7):  # the portcullis, raised half way
		p.box((0.6, 0.6, 12.5), (x0 + 3.0, (k - 3) * 2.3, 14.5), "gold2")
	for z in (10.0, 14.0, 18.0):
		p.box((0.7, 15.6, 0.6), (x0 + 3.0, 0, z), "gold")
	for k in range(7):
		p.cyl(0.45, 1.6, None, "goldHi", n=4, r2=0.03, mtx=T((x0 + 3.0, (k - 3) * 2.3, 8.3)) @ R(math.pi, "X"), caps=False)
	for s in (-1, 1):
		p.box((1.6, 1.6, 1.6), (x0 - 0.8, s * 13.0, 23.0), "bronze")
		chain(p, (x0 - 1.2, s * 13.0, 22.4), (x0 - 1.2, s * 13.0, 2.0), 0, 12, 0.7, "bronze")
		p.box((2.4, 2.4, 2.0), (x0 - 1.2, s * 13.0, 1.0), "sandLo")
		obelisk(p, (R_WALL - 20.0, s * 26.0, 0), 58.0, 5.4)
		brazier(p, (R_WALL - 21.0, s * 12.0, 0), 1.0)
	return p


def pylon():
	"""C only: a great stepped tower behind the arcade on the diagonals, glazed bands, merlons and a long banner."""
	p = P("KingV2Pylon")
	R_TOP, HT = G["R_TOP"], G["tower_h"] + 50.0
	xc = R_TOP + 20.0
	for k, (w, z0, z1) in enumerate(((46, 0, HT * 0.55), (38, HT * 0.55, HT * 0.82), (30, HT * 0.82, HT))):
		p.box((w, w, z1 - z0), (xc, 0, (z0 + z1) / 2), "masonry")
		p.box((w + 1.2, w + 1.2, 3.0), (xc, 0, z1 - 5.5), "blue2")
		uv_strip(p, xc - w / 2 - 0.64, -w / 2, w / 2, z1 - 7.0, z1 - 4.0, "frieze")
		p.box((w + 2.4, w + 2.4, 1.4), (xc, 0, z1 - 0.7), "gold")
		for j in range(3):
			merlon(p, (xc - w / 2 + 0.4, (j - 1) * w / 3.2, z1), w / 4.4, 2.4, 6.5, "sandHi")
	p.box((1.0, 20.0, HT * 0.3), (xc - 23.6, 0, HT * 0.36), "glazed")
	p.box((0.7, 0.7, 30), (xc, 0, HT + 15), "gold2")
	n, w, ln = 6, 9.0, 60.0
	for j in range(n):
		f0, f1 = j / n, (j + 1) / n
		xa, xb = xc - 19.6 - 0.8 * math.sin(f0 * 4), xc - 19.6 - 0.8 * math.sin(f1 * 4)
		p.face([(xa, -w, HT * 0.82 - 10 - ln * f0), (xa, w, HT * 0.82 - 10 - ln * f0), (xb, w, HT * 0.82 - 10 - ln * f1), (xb, -w, HT * 0.82 - 10 - ln * f1)], "bannerTex", [(0, 1 - f0), (1, 1 - f0), (1, 1 - f1), (0, 1 - f1)])
	p.beam((xc - 19.6, -w - 1, HT * 0.82 - 10), (xc - 19.6, w + 1, HT * 0.82 - 10), 0.9, "gold")
	fire_bowl(p, (xc, 0, HT + 0.0), 3.0)
	return p


def backdrop():
	"""Outside the stadium: the stepped tower beyond the gate, hazed, and a low flat-roofed city round the walls."""
	p = P("KingV2Backdrop")
	H = G["zig_h"]
	c = pol(900, GATE_A)
	tiers = 6
	for k in range(tiers):
		w = 620 - k * 95
		z0, z1 = H * k / tiers * 0.92, H * (k + 1) / tiers * 0.92
		p.box((w, w, z1 - z0), (c.x, c.y, (z0 + z1) / 2), "zig" if k % 2 == 0 else "zig2")
		p.box((w + 6, w + 6, (z1 - z0) * 0.12), (c.x, c.y, z1 - (z1 - z0) * 0.06), "zig2" if k % 2 == 0 else "zig")
	p.box((90, 90, H * 0.08), (c.x, c.y, H * 0.96), "zigBlue")
	for k in range(tiers):  # the great stair toward the arena
		w = 620 - k * 95
		p.box((70, 60, H * (k + 1) / tiers * 0.92), (c.x, c.y - w / 2 - 20 + k * 6, H * (k + 1) / tiers * 0.46), "zig2")
	rng = random.Random(77)
	for k in range(150):
		a, r = rng.uniform(0, math.tau), rng.uniform(G["R_TOP"] + 90, 1500)
		if abs((a - GATE_A + math.pi) % math.tau - math.pi) < 0.5 and r > 500:
			continue
		q = pol(r, a)
		w, h = rng.uniform(40, 110), rng.uniform(18, 60) * (1.8 if rng.random() < 0.12 else 1)
		p.obox((w, w * rng.uniform(0.6, 1.2), h), T((q.x, q.y, h / 2)) @ R(rng.uniform(0, 1.5)), rng.choice(("city", "city2", "zig")))
	place(p, tag="backdrop")


# --- Ruins and court dressing ---
def inner_court():
	"""Between the mound and the lanes, everything under 12 studs: 8 ruin groups with treasure, 4 great braziers, loose coins."""
	p = P("KingV2InnerCourt")
	rng = random.Random(5)
	for k in range(8):
		a = math.radians(22.5 + 45 * k)
		c = pol(88, a)
		with p.push(T(c) @ R(a)):
			if k % 2 == 0:
				stump(p, (0, -7, 0), 2.4, 6.6)
				drum(p, (-5, 4, 0), 0.5, 2.3, 9.0)
				drum(p, (4, 9, 0), 2.0, 2.3, 5.0)
				heap(p, 5.2, (2, 0, 0), 0.42, sub=1)
				chest(p, (5, -2.5, 1.0), 2.4, 1.2, "chestRed")
				shield(p, (-1.5, -2, 2.4), 2.6, 0.5, 3.0)
				sword(p, (3, 3, -1.5), 1.0, 0.25, 0.9)
			else:
				p.box((3.0, 15, 5.0), (0, 0, 2.5), "masonry", top="sandHi")  # a broken length of wall with a tile band
				p.box((3.2, 15.2, 1.2), (0, 0, 3.4), "blue")
				p.box((3.0, 6, 3.4), (0, -4.5, 6.7), "masonry", top="sandHi")
				p.box((3.4, 4, 0.8), (0, -4.5, 8.8), "gold")
				rubble(p, (-4, 5, 0), 5, 2.4, 60 + k, 3.5)
				heap(p, 4.4, (5, 2, 0), 0.4, sub=1)
				urn(p, (6, -5, 0), 1.0)
				urn(p, (4.5, -8, 0), 0.75, "urn2")
				ingots(p, (-5, -6, 0), 0.8, 1.3)
				goblet(p, (7.5, 4.5, 1.2), 0.9)
			for nm in ("gemR", "gemB", "gemG"):
				gem(p, (rng.uniform(-8, 8), rng.uniform(-8, 8), 0.5), nm, 1.1)
		coins_flat(p, (c.x, c.y, 0), 26, 11, 300 + k)
	for k in range(4):  # the four great braziers on the diagonals, flame top under 12
		c = pol(100, math.radians(45 + 90 * k))
		brazier(p, (c.x, c.y, 0), 1.03, shadow=True)
	place(p, tag="inner")


def outer_court():
	"""Against the podium (r 214 to 250): standing braziers on every second pier line, broken blocks, jars, a few treasure heaps."""
	p = P("KingV2Brazier")
	brazier(p, (R_WALL - 9.0, 0, 0), 1.25)
	skip = lambda a: min(abs((a - b + math.pi) % math.tau - math.pi) for b in (GATE_A, GATE_A + math.pi, 0.0, math.pi)) < 0.2
	place(p, [k * SEG_A for k in range(0, SEG, 2) if not skip(k * SEG_A)])
	q = P("KingV2OuterCourt")
	rng = random.Random(9)
	for k in range(10):
		a = math.radians(36 * k + 13)
		if skip(a):
			a += 0.25
		c = pol(232, a)
		with q.push(T(c) @ R(a)):
			if k % 2 == 0:
				stump(q, (0, 0, 0), 2.8, rng.uniform(9, 16))
				drum(q, (6, 6, 0), 1.2, 2.6, 10.0)
				rubble(q, (2, -7, 0), 6, 3.0, 80 + k, 4.5)
				heap(q, 4.6, (9, -3, 0), 0.4, sub=1)
				chest(q, (8, 2, 0.8), 2.6, 1.3)
			else:
				q.box((4.0, 18, 9), (4, 0, 4.5), "masonry", top="sandHi")
				q.box((4.2, 18.2, 1.6), (4, 0, 6.0), "blue")
				q.box((4.0, 7, 7), (4, 5.5, 12.5), "masonry", top="sandHi")
				rubble(q, (-3, -4, 0), 7, 3.2, 90 + k, 5.0)
				urn(q, (-2, 7, 0), 1.5)
				urn(q, (-5, 3.5, 0), 1.1, "urn2")
				shield(q, (0.5, -4, 3.2), math.pi, 0.4, 3.8)
				heap(q, 3.8, (-6, -8, 0), 0.4, sub=1)
	place(q)


# --- The centre mound ---
HILL = [(0, 31.0), (8, 29.5), (16, 25.5), (24, 20.5), (32, 15.0), (40, 10.0), (48, 6.0), (56, 2.8), (62, 1.1), (DAIS_R, 0.05)]
STEPS = [(52, 3.0), (43, 7.5), (34, 12.5), (25, 18.0), (16, 24.0), (10.5, 30.5)]  # the stone core: (half width, top z)


def gold_z(r, a):
	base = float(np.interp(r, [h[0] for h in HILL], [h[1] for h in HILL]))
	lobes = 1 + 0.26 * math.sin(3 * a + 1.0) + 0.16 * math.sin(5 * a + 2.3) + 0.08 * math.sin(11 * a)
	f = min(1.0, r / 30.0)
	return min(base * (1 + (lobes - 1) * f), 31.4)


def mound():
	"""The treasure mound: a stepped stone core with four stairs, buried in a gold hill, crowned with a sun dais; chests, shields,
	crowns, goblets, weapons, jars, ingots, idols and gems on the gold. Top at exactly MOUND_TOP."""
	st = P("KingV2MoundStone")
	for k, (hw, z) in enumerate(STEPS):
		z0 = STEPS[k - 1][1] if k else 0
		with st.push(R(math.pi / 8)):
			st.cyl(hw / math.cos(math.pi / 8), z - z0, (0, 0, z0), "masonry", n=8)
			st.cyl(hw / math.cos(math.pi / 8) + 0.5, 0.9, (0, 0, z - 0.9), "sandHi", n=8)
		if k < 5:
			st.cyl(hw / math.cos(math.pi / 8) - 0.2, 1.4, None, "blue2", n=8, mtx=R(math.pi / 8) @ T((0, 0, z0 + (z - z0) * 0.45)))
	for q in range(4):  # a stair up each face
		with st.push(R(q * math.pi / 2)):
			for k, (hw, z) in enumerate(STEPS[:5]):
				z0 = STEPS[k - 1][1] if k else 0
				for j in range(4):
					st.box((1.6, 11, (z - z0) * (j + 1) / 4), (hw + 6.4 - j * 1.6 - 0.8, 0, z0 + (z - z0) * (j + 1) / 8), "sand" if j % 2 else "sandHi")
				for s in (-1, 1):
					st.box((7, 1.6, z - z0 + 1.6), (hw + 3.2, s * 6.3, (z + z0) / 2 + 0.8), "sandLo", top="gold")
	# the sun dais on top
	st.cyl(9.0, 1.2, (0, 0, 30.5), "sandHi", n=12)
	st.cyl(7.4, 0.9, (0, 0, 31.7), "gold", n=12)
	gd = P("KingV2MoundGold")
	na, nr = 56, 15
	rs = [DAIS_R * (i / nr) ** 0.9 for i in range(nr + 1)]
	rng = random.Random(3)
	grid = [[None] * na for _ in range(nr + 1)]
	for i, r in enumerate(rs):
		for k in range(na):
			a = k / na * math.tau + (0.5 / na * math.tau if i % 2 else 0)
			z = gold_z(r, a) * (1 + rng.uniform(-0.09, 0.09)) if 0 < i < nr else gold_z(r, a)
			grid[i][k] = pol(r, a, min(max(z, 0.02), 32.4) if i < nr else 0.02)
	for i in range(nr):
		for k in range(na):
			a, b, c, d = grid[i][k], grid[i + 1][k], grid[i + 1][(k + 1) % na], grid[i][(k + 1) % na]
			if i == 0:
				gd.face([a, b, c], "coins")
			elif i % 2:
				gd.face([a, b, d], "coins")
				gd.face([b, c, d], "coins")
			else:
				gd.face([a, b, c], "coins")
				gd.face([a, c, d], "coins")
	pr = P("KingV2MoundProps")
	on = lambda r, a, dz=0.0: pol(r, a, gold_z(r, a) + dz)
	# the crown of the mound: a great sun shield lying on the dais, a crown on it, to exactly 35
	pr.cyl(6.4, 0.7, (0, 0, 32.6), "gold", n=16)
	pr.cyl(5.3, 0.25, (0, 0, 33.3), "blue", n=16)
	for k in range(16):
		a = k / 16 * math.tau
		w, tip = (0.16, 5.0) if k % 2 == 0 else (0.1, 3.6)
		pr.face([pol(1.4, a - w, 33.58), pol(tip, a, 33.58), pol(1.4, a + w, 33.58)], "goldHi")
	pr.cyl(1.6, MOUND_TOP - 33.55, (0, 0, 33.55), "goldHi", n=10, r2=0.9)
	rng = random.Random(11)
	big = [(26, 0.35, "chestBlue", 2.6), (30, 2.3, "chestRed", 2.4), (36, 4.3, "chestBlue", 2.8), (44, 1.3, "chest", 2.2), (47, 3.3, "chestRed", 2.2), (40, 5.5, "chest", 2.4), (52, 0.2, "chestBlue", 2.0)]
	for r, a, body, s in big:
		c = on(r, a, -0.6)
		s = min(s, (MOUND_TOP - 1.0 - c.z) / 6.4)
		chest(pr, c, a + math.pi + rng.uniform(-0.4, 0.4), s, body)
		for nm in ("gemR", "gemB", "gemG"):
			gem(pr, on(r + rng.uniform(3, 6), a + rng.uniform(-0.2, 0.2), 0.4), nm, 1.4)
	def spot(r1, r2, h):
		"""A place on the gold where a prop h tall stays under the mound's top."""
		while True:
			r, a = rng.uniform(r1, r2), rng.uniform(0, math.tau)
			if gold_z(r, a) + h < MOUND_TOP - 0.6:
				return r, a

	for r, a, rad in ((33, 1.75, 6.0), (41, -0.55, 5.6), (38, 3.6, 5.0), (50, 5.0, 4.4), (30, 5.0, 4.6)):
		rad = min(rad, (MOUND_TOP - 1.0 - gold_z(r, a)) / 1.8)
		shield(pr, on(r, a, rad * 0.75), a, 0.5, rad)
	for k in range(7):
		s = rng.uniform(1.2, 1.9)
		crown(pr, on(*spot(16, 50, 2.5 * s), 0.1), s)
	for k in range(12):
		s = rng.uniform(1.0, 1.6)
		goblet(pr, on(*spot(18, 58, 3.2 * s), -0.2), s)
	for k in range(12):
		s = rng.uniform(1.1, 1.6)
		sword(pr, on(*spot(14, 52, 8.0 * s), -2.5 * s), rng.uniform(0, 6), rng.uniform(-0.35, 0.35), s)
	for k in range(5):
		s = rng.uniform(1.0, 1.3)
		trident(pr, on(*spot(22, 48, 15.5 * s), -1.0), rng.uniform(0, 6), rng.uniform(-0.3, 0.3), s)
	for k in range(10):
		s = rng.uniform(1.0, 1.7)
		urn(pr, on(*spot(30, 62, 5.5 * s), -0.6), s, rng.choice(("urn", "urn2", "blue2")))
	for k in range(9):
		s = rng.uniform(1.4, 2.2)
		ingots(pr, on(*spot(24, 60, 2.2 * s), -0.2), rng.uniform(0, 3), s)
	for k in range(4):  # gold idols of the winged lion, half sunk
		r, a = (28, 44, 36, 52)[k], (1.1, 2.9, 4.9, 6.0)[k]
		lion(pr, T(on(r, a, -1.0)) @ R(a + rng.uniform(-0.5, 0.5)) @ R(rng.uniform(-0.15, 0.15), "X") @ S(0.30), LION_GOLD)
	for k in range(4):  # banded column stumps poking through the gold
		r, a = (46, 54, 42, 57)[k], (0.75, 2.6, 3.95, 5.6)[k]
		stump(pr, on(r, a, -2.0), 2.4, rng.uniform(5, 8))
	for k in range(40):
		r, a = rng.uniform(10, 64), rng.uniform(0, math.tau)
		gem(pr, on(r, a, 0.3), rng.choice(("gemR", "gemB", "gemG")), rng.uniform(1.0, 1.9))
	for k in range(4):  # coins spilling off the foot onto the paving
		a = k * math.pi / 2 + 0.6
		coins_flat(pr, pol(DAIS_R + 1, a), 40, 6, 500 + k)
	sp = P("KingV2MoundSparkle")
	for k in range(70):  # glints: one ParticleEmitter in game
		r, a = rng.uniform(4, 62), rng.uniform(0, math.tau)
		c, s = on(r, a, 0.9), rng.uniform(0.25, 0.5)
		for m in (R(0), R(math.pi / 2), R(math.pi / 2, "X")):
			sp.obox((s * 3.4, s * 0.25, s * 0.25), T(c) @ m, "sparkle")
	obs = [place(x, tag="mound")[0] for x in (st, gd, pr)]
	place(sp, tag="fx")
	for o in obs:
		hi = max(o.data.vertices, key=lambda v: v.co.z)
		print(f"MOUND {o.name}: top {hi.co.z:.2f} at r {math.hypot(hi.co.x, hi.co.y):.1f}")
	top = max((o.matrix_world @ v.co).z for o in obs for v in o.data.vertices)
	foot = max(math.hypot(v.co.x, v.co.y) for o in obs[:2] for v in o.data.vertices)
	return top, foot


# --- Stand-ins: the king (never his real name), three runners ---
class King:
	"""A block stand-in 44 studs tall, hovering 12 over the mound, arms crossed: gold plate, navy under-suit, a red waist cloth,
	spiked pale gold hair. The approved jointed model replaces it in game; this only holds his place and size."""

	def __init__(self, z_top):
		self.feet = z_top + HOVER
		p = P("KingStandIn")
		u = KING_H / 7.6
		with p.push(S(u)):
			for s in (-1, 1):
				p.box((0.95, 0.95, 1.5), (s * 0.52, 0, 0.75), "kingGold")
				p.box((1.05, 1.05, 0.5), (s * 0.52, -0.05, 1.6), "kingGold")
				p.box((0.85, 0.85, 1.4), (s * 0.52, 0, 2.35), "kingNavy")
				p.box((1.0, 1.0, 0.7), (s * 0.52, 0, 2.7), "kingGold")
				p.box((1.35, 1.25, 0.8), (s * 1.5, 0, 4.9), "kingGold")
				p.box((1.5, 1.35, 0.3), (s * 1.6, 0, 5.3), "kingGold")
				p.box((0.8, 0.8, 1.3), (s * 1.42, -0.1, 3.95), "kingNavy")
				p.obox((0.8, 0.8, 1.6), T((s * 0.75, -0.72, 3.9)) @ R(s * 1.15, "Y"), "kingGold")
				p.obox((0.25, 1.5, 2.5), T((s * 0.85, 0.15, 2.2)) @ R(s * -0.12, "Y"), "kingRed")
			p.box((2.0, 1.0, 2.0), (0, 0, 4.1), "kingGold")
			p.box((2.1, 1.1, 0.45), (0, 0, 3.25), "kingNavy")
			p.box((1.2, 0.3, 1.2), (0, -0.55, 4.3), "kingNavy")
			p.obox((1.9, 0.25, 2.6), T((0, 0.72, 2.0)) @ R(-0.14, "X"), "kingRed")
			p.box((1.2, 1.2, 1.2), (0, 0, 5.75), "kingSkin")
			p.box((1.3, 1.3, 0.5), (0, 0.05, 6.5), "kingHair")
			for s in (-1, -0.5, 0, 0.5, 1):
				p.obox((0.42, 0.42, 1.3), T((s * 0.45, 0.12, 6.95)) @ R(s * 0.5, "Y") @ R(-0.35, "X"), "kingHair")
			for s in (-1, 1):
				p.box((0.22, 0.05, 0.12), (s * 0.28, -0.61, 5.85), "kingRed")
		self.ob = place(p, tag="king")[0]
		bsdf = bsdf_of(_mats["kingGold"])
		bsdf.inputs["Emission Strength"].default_value = 0.3
		zs = [v.co.z for v in self.ob.data.vertices]
		self.z0, self.h = min(zs), max(zs) - min(zs)
		self.scale = KING_H / self.h
		self.head = self.feet + KING_H
		self.face(TH0)

	def face(self, th):
		self.ob.matrix_world = R(th + math.pi / 2) @ T((0, 0, self.feet - self.z0 * self.scale)) @ S(self.scale)


def runners():
	obs = []
	for col in ("run1", "run2", "run3"):
		p = P("RunnerStandIn")
		for s in (-1, 1):
			p.box((0.9, 0.9, 2.5), (s * 0.5, 0, 1.25), "runDark")
			p.box((0.8, 0.8, 2.0), (s * 1.4, 0, 3.4), col)
		p.box((2.0, 1.0, 2.0), (0, 0, 3.5), col)
		p.box((1.2, 1.2, 1.2), (0, 0, 5.0), "runSkin")
		p.box((1.3, 1.3, 0.4), (0, 0.05, 5.3), "runDark")
		obs.append(place(p, tag="runner")[0])
	return obs


def set_spot(king, runner_obs, th, lane=4):
	for k, ob in enumerate(runner_obs):
		a = th + k * 8 / lane_r(lane)
		ob.matrix_world = T(pol(lane_r(lane), a, 0)) @ R(a + math.pi)
	king.face(th)


# --- Lights, sky, cameras ---
def setup(scene, king):
	for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
		try:
			scene.render.engine = eng
			break
		except TypeError:
			pass
	ee = scene.eevee
	ee.taa_render_samples = 16 if FAST else 64
	for k, v in (("use_shadows", True), ("use_raytracing", True), ("use_volumetric_shadows", True), ("volumetric_tile_size", "4"), ("volumetric_samples", 96), ("volumetric_start", 1.0), ("volumetric_end", 1100.0), ("volumetric_sample_distribution", 0.75), ("shadow_pool_size", "1024")):
		try:
			setattr(ee, k, v)
		except (AttributeError, TypeError) as e:
			print("EEVEE setting skipped:", k, e)
	scene.render.resolution_x, scene.render.resolution_y = RES
	scene.render.image_settings.file_format = "PNG"
	scene.view_settings.view_transform = "AgX"
	scene.view_settings.look = G["look"]
	scene.view_settings.exposure = G["exposure"]
	world = bpy.data.worlds.new("KingV2World")
	scene.world = world
	nt = world.node_tree
	bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
	env = nt.nodes.new("ShaderNodeTexEnvironment")
	env.image = sky_image(G["sky"])
	# the camera sees the drawn sky; the scene is lit by a flat ambience mixed with a little of the sky (Roblox: Ambient + sky)
	amb = nt.nodes.new("ShaderNodeMix")
	amb.data_type = "RGBA"
	amb.inputs["Factor"].default_value = 0.3
	amb.inputs["A"].default_value = tuple(c * G["amb_s"] for c in rgb(G["amb"])[:3]) + (1,)
	nt.links.new(env.outputs["Color"], amb.inputs["B"])
	mix = nt.nodes.new("ShaderNodeMix")
	mix.data_type = "RGBA"
	nt.links.new(nt.nodes.new("ShaderNodeLightPath").outputs["Is Camera Ray"], mix.inputs["Factor"])
	nt.links.new(amb.outputs["Result"], mix.inputs["A"])
	nt.links.new(env.outputs["Color"], mix.inputs["B"])
	nt.links.new(mix.outputs["Result"], bg.inputs["Color"])
	az, el, energy, col = G["sun"]
	sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
	d = pol(math.cos(math.radians(el)), math.radians(az), math.sin(math.radians(el)))
	sun.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
	sun.data.energy, sun.data.color, sun.data.angle = energy, col, math.radians(2.0)
	scene.collection.objects.link(sun)
	mid = (king.feet + king.head) / 2
	for k in range(3):  # the king's soft gold glow (a PointLight in game)
		lt = bpy.data.objects.new("KingGlow", bpy.data.lights.new("KingGlow", "POINT"))
		lt.location = pol(18, TH0 + k * math.tau / 3, mid)
		lt.data.color, lt.data.energy, lt.data.shadow_soft_size, lt.data.use_shadow = (1.0, 0.85, 0.5), G["king_glow"], 6, False
		scene.collection.objects.link(lt)
	for k in range(5):  # warm glints over the gold (PointLights in game)
		lt = bpy.data.objects.new("MoundGlint", bpy.data.lights.new("MoundGlint", "POINT"))
		lt.location = pol(34 if k else 0, TH0 + k * math.tau / 4, 34 if k else 44)
		lt.data.color, lt.data.energy, lt.data.shadow_soft_size, lt.data.use_shadow = (1.0, 0.78, 0.4), G["king_glow"] * 12, 8, False
		scene.collection.objects.link(lt)
	if G["fire_w"] > 0:  # fire light: every flame a warm point light; only the big ones cast shadows
		for c, size, sh in FIRES:
			lt = bpy.data.objects.new("FireLight", bpy.data.lights.new("FireLight", "POINT"))
			lt.location = c + Vector((0, 0, 1.0))
			lt.data.color = (1.0, 0.52, 0.2)
			lt.data.energy = G["fire_w"] * (14000 if size >= 1 else 5000) * size * size
			lt.data.shadow_soft_size = 1.5 * size
			lt.data.use_shadow = sh
			scene.collection.objects.link(lt)
	if G["haze"] > 0:  # dust in the air: a volume over the stadium, so the sun and the fires draw shafts through the arches
		bm = bmesh.new()
		bmesh.ops.create_cube(bm, size=1)
		me = bpy.data.meshes.new("KingV2Dust")
		bm.to_mesh(me)
		bm.free()
		ob = bpy.data.objects.new("KingV2Dust", me)
		ob.scale, ob.location = (900, 900, 260), (0, 0, 129)
		m = bpy.data.materials.new("KingV2DustMat")
		nt2 = m.node_tree
		out = next(n for n in nt2.nodes if n.type == "OUTPUT_MATERIAL")
		for lk in list(nt2.links):
			nt2.links.remove(lk)
		vs = nt2.nodes.new("ShaderNodeVolumeScatter")
		vs.inputs["Density"].default_value = G["haze"]
		vs.inputs["Anisotropy"].default_value = 0.55
		vs.inputs["Color"].default_value = G.get("haze_col", (1.0, 0.72, 0.5, 1))
		nt2.links.new(vs.outputs["Volume"], out.inputs["Volume"])
		me.materials.append(m)
		scene.collection.objects.link(ob)
		G["dust_ob"] = ob
	ng = bpy.data.node_groups.new("KingV2Comp", "CompositorNodeTree")
	ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
	rl, glare, out = ng.nodes.new("CompositorNodeRLayers"), ng.nodes.new("CompositorNodeGlare"), ng.nodes.new("NodeGroupOutput")
	glare.inputs["Type"].default_value = "Bloom"
	glare.inputs["Threshold"].default_value = 1.0
	glare.inputs["Size"].default_value = 0.8
	glare.inputs["Strength"].default_value = 0.4
	glare.name = "Glare"
	ng.links.new(rl.outputs["Image"], glare.inputs["Image"])
	ng.links.new(glare.outputs["Image"], out.inputs["Image"])
	scene.compositing_node_group = ng
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.sensor_fit = "VERTICAL"
	cam.data.clip_start, cam.data.clip_end = 0.3, 9000
	scene.collection.objects.link(cam)
	scene.camera = cam
	return cam


def aim(cam, eye, look, fov):
	eye, look = Vector(eye), Vector(look)
	cam.location = eye
	cam.rotation_euler = (look - eye).to_track_quat("-Z", "Y").to_euler()
	cam.data.angle_y = math.radians(fov)
	bpy.context.view_layer.update()


def lane_pose(lane, th):
	"""The locked event camera: CAM.back behind the runner, turned CAM.yaw inward, eye CAM.up over the floor, pitched up."""
	run = pol(lane_r(lane), th, 0)
	y = math.radians(CAM["yaw"])
	tan = Vector((-math.sin(th), math.cos(th), 0))
	d = (tan * math.cos(y) - pol(1, th, 0) * math.sin(y)).normalized()
	eye = run - d * CAM["back"] + Vector((0, 0, CAM["up"]))
	assert eye.length < R_WALL - 2.5
	return eye, eye + d * 100 + Vector((0, 0, 100 * math.tan(math.radians(CAM["pitch"])))), CAM["fov"]


def plan_overlay():
	"""For the plan: the lane band tinted, its 7 lanes ruled, the fixed radii ringed and labelled."""
	obs = []
	glow_mat("ovLine", "#FFFFFF", 2.0)
	glow_mat("ovBand", "#30E0FF", 0.9, alpha=0.38)
	z = G["ARC_TOP"] + 60
	p = P("PlanOverlay")
	ring_flat(p, R_IN, R_OUT, z, "ovBand", 144)
	for k in range(LANES + 1):
		ring_flat(p, R_IN + k * LANE_W - 0.35, R_IN + k * LANE_W + 0.35, z + 0.5, "ovLine", 144)
	for r in (DAIS_R, CAM_CLEAR_R, R_WALL, G["R_TOP"]):
		ring_flat(p, r - 0.8, r + 0.8, z + 0.5, "ovLine", 144)
	obs += place(p, tag="overlay")
	for r, label in ((DAIS_R, f"mound foot r {DAIS_R:.0f}"), (R_IN + 28, "lane band r 110 to 166, 7 lanes of 8: kept empty"), (CAM_CLEAR_R, f"camera zone to r {CAM_CLEAR_R:.0f}: nothing over 3 studs"), (R_WALL, f"wall foot r {R_WALL:.0f}"), (G["R_TOP"], f"stands top r {G['R_TOP']:.0f}")):
		cu = bpy.data.curves.new("PlanLabel", "FONT")
		cu.body, cu.size, cu.align_x = label, 15, "CENTER"
		cu.materials.append(_mats["ovLine"])
		t = bpy.data.objects.new("PlanOverlayText", cu)
		t.location = (0, -r + 5, z + 1)
		COLL.objects.link(t)
		obs.append(t)
	return obs


def shots():
	"""(name, eye, look, fov, ortho scale or 0, lane)"""
	R_TOP, Z_TOP = G["R_TOP"], G["Z_TOP"]
	e, l, fv = lane_pose(4, TH0)
	opp = GATE_A + math.pi
	lp, ls = G["lion_pos"]
	lion_c = lp + Vector((0, 0, 17 * ls))
	out = [
		("01_event_cam", e, l, fv, 0, 4),
		("02_wide", pol(R_TOP - 30, math.radians(207), Z_TOP - 4), Vector((24, 50, 6)), 62, 0, 4),
		("03_gate", pol(150, GATE_A - math.radians(9), 12), pol(R_WALL - 6, GATE_A + math.radians(0.5), 50 + (G["tower_h"] - 132) * 0.3), 74, 0, 4),
		("04_lions_banners", lion_c + (R(GATE_A) @ Vector((-78 * ls / 1.15, -50, -14 * ls / 1.15))), lion_c + (R(GATE_A) @ Vector((10, 12, 4))), 56, 0, 4),
		("05_mound", pol(104, TH0 - 0.25, 11), Vector((0, 0, 42)), 62, 0, 4),
		("06_plan", Vector((0, 0, 1400)), Vector((0, 0.01, 0)), 0, 2 * (R_TOP + 24), 4),
	]
	for lane in (1, 7):  # extra: the same locked camera on the inner and the outer lane
		e, l, fv = lane_pose(lane, TH0)
		out.append((f"07_event_cam_lane{lane}", e, l, fv, 0, lane))
	e, l, fv = lane_pose(4, TH0 + math.pi)
	out.append(("08_event_cam_half_lap", e, l, fv, 0, 4))
	return out


def checks(mound_top, mound_foot):
	bad = []
	for ob, tag in PLACED:
		if tag in ("floor", "runner", "king", "overlay", "fx", "backdrop"):
			continue
		mw = ob.matrix_world
		for v in ob.data.vertices:
			q = mw @ v.co
			r = math.hypot(q.x, q.y)
			if R_IN - 0.3 < r < R_OUT + 0.3 and q.z < 140:
				bad.append(f"{ob.name} over the lane band at r {r:.1f} z {q.z:.1f}")
				break
			if r <= R_IN - 0.3 and q.z > INNER_MAX_H and tag != "mound":
				bad.append(f"{ob.name} {q.z:.1f} high inside the ring at r {r:.1f}")
				break
			if R_OUT + 0.3 <= r < CAM_CLEAR_R and q.z > CAM_CLEAR_H:
				bad.append(f"{ob.name} {q.z:.1f} high in the camera zone at r {r:.1f}")
				break
	assert abs(mound_top - MOUND_TOP) < 0.05, mound_top
	assert mound_foot <= DAIS_R + 0.01, mound_foot
	assert not bad, "\n".join(bad)
	print(f"CHECK lane band empty; inner props under {INNER_MAX_H:.0f}; camera zone to r {CAM_CLEAR_R:.0f} under {CAM_CLEAR_H:.0f}; mound top {mound_top:.2f}, foot r {mound_foot:.1f}")


def report(rend):
	"""Triangles per mesh piece (a module split by material class), instances, totals. A piece over 20,000 fails."""
	rows, total_tris, total_inst, uniq = [], 0, 0, 0
	for name, ob, inst, tag in REG:
		if tag in ("runner", "king", "overlay"):
			continue
		me = ob.data
		me.calc_loop_triangles()
		by = {}
		for tri in me.loop_triangles:
			mname = me.materials[tri.material_index].name
			cls = CLASS.get(mname, "palette")
			by[cls] = by.get(cls, 0) + 1
		for cls, n in sorted(by.items()):
			assert n <= 20000, (name, cls, n)
			rows.append(dict(piece=f"{name}.{cls}", tris=n, instances=inst, total=n * inst, group=tag))
			total_tris += n * inst
			total_inst += inst
			uniq += 1
	rows.sort(key=lambda r: -r["total"])
	for r in rows:
		print(f"TRIS {r['piece']}: {r['tris']} x {r['instances']} = {r['total']}")
	print(f"PIECES rendition {rend}: {uniq} unique meshes, {total_inst} placed pieces, {total_tris} triangles; largest mesh {max(r['tris'] for r in rows)}; fires {len(FIRES)}")
	os.makedirs(BUILD, exist_ok=True)
	with open(os.path.join(BUILD, f"king_arena_v2{rend.lower()}_report.json"), "w") as f:
		json.dump(dict(rendition=rend, unique_meshes=uniq, placed_pieces=total_inst, triangles=total_tris, fires=len(FIRES), rows=rows), f, indent=1)


def main(rend):
	global COLL
	bpy.ops.wm.read_factory_settings(use_empty=True)
	G.clear()
	G.update(RENDITIONS[rend])
	geo()
	PAL.update(G.get("pal", {}))
	os.makedirs(OUT, exist_ok=True)
	scene = bpy.context.scene
	COLL = scene.collection
	tex_mat("masonry", tx_masonry(), 32, weather=0.16)
	tex_mat("pave", tx_pave(), 32, weather=0.12)
	tex_mat("laneA", tx_lane(1, "#DCBC90"))
	tex_mat("laneB", tx_lane(2, "#CDAA7C"))
	tex_mat("glazed", tx_glazed(), 16, rough=0.35)
	tex_mat("frieze", tx_frieze(), rough=0.35)
	tex_mat("meander", tx_meander(), rough=0.5)
	tex_mat("bannerTex", tx_banner(), rough=0.8)
	tex_mat("coins", tx_coins(), 8, rough=0.3, metal=0.6, emit=0.32)
	glow_mat("flame", "#FF7A1E", G["fire"])
	glow_mat("flameCore", "#FFD860", G["fire"] * 1.8)
	glow_mat("ember", "#FF5A14", G["fire"] * 0.6)
	glow_mat("lampGlow", "#FFB040", G["lamp"])
	glow_mat("sparkle", "#FFF0B0", 12)

	floor()
	floor_wear()
	gate_like = lambda a, c, half: abs((a - c + math.pi) % math.tau - math.pi) < half - 1e-6
	keep = [k for k in range(SEG) if not gate_like((k + 0.5) * SEG_A, GATE_A, SEG_A)]
	for v in (0, 1):
		place(bay(v), [(k + 0.5) * SEG_A for k in keep if k % 2 == v])
	place(gate(), [GATE_A])
	for p in statues():
		place(p, [GATE_A])
	place(royal_box(), [GATE_A + math.pi])
	place(side_portal(), [0.0, math.pi])
	place(banner_set(), [GATE_A + s * math.radians(d) for d in (27, 63, 99, 135, 165) for s in (-1, 1)])  # the 10 red banners
	place(stairway(), [GATE_A + math.radians(d) for d in (-18, 18)])
	place(awning(), [(k + 0.5) * SEG_A for k in keep if k % G["awn_step"] == 1])
	if G["pylons"]:
		place(pylon(), [math.radians(45 + 90 * k) for k in range(4)])
	inner_court()
	outer_court()
	backdrop()
	top, foot = mound()
	king = King(top)
	runner_obs = runners()
	set_spot(king, runner_obs, TH0)
	bpy.context.view_layer.update()
	checks(top, foot)
	report(rend)
	print(f"GEOMETRY ring {R_IN:.0f}-{R_OUT:.0f}, wall foot {R_WALL:.0f}, stands top r {G['R_TOP']:.0f} z {G['Z_TOP']:.0f}, arcade top {G['ARC_TOP']:.0f}, gate towers {G['tower_h']:.0f}; mound top {top:.1f}; king feet {king.feet:.1f}, head {king.head:.1f}")

	cam = setup(scene, king)
	overlay = plan_overlay()
	bpy.context.preferences.filepaths.save_version = 0
	if "--save" in ARGV:
		bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BUILD, f"king_arena_v2{rend.lower()}.blend"))
	want = [a for a in ARGV if not a.startswith("--")]
	extra = "--extra" in ARGV
	for name, eye, look, fov, ortho, lane in shots():
		if want and not any(w in name for w in want):
			continue
		if not want and name[:2] in ("07", "08") and not extra:
			continue
		set_spot(king, runner_obs, TH0 + (math.pi if "half_lap" in name else 0), lane)
		for o in overlay:
			o.hide_render = not ortho
		if "dust_ob" in G:
			G["dust_ob"].hide_render = bool(ortho)
		cam.data.type = "ORTHO" if ortho else "PERSP"
		scene.compositing_node_group.nodes["Glare"].inputs["Strength"].default_value = 0 if ortho else 0.4
		if ortho:
			cam.data.ortho_scale = ortho
			cam.location, cam.rotation_euler = eye, (0, 0, 0)
		else:
			aim(cam, eye, look, fov)
		scene.render.filepath = os.path.join(OUT, f"KingArenaV2{rend}_{name}.png")
		bpy.ops.render.render(write_still=True)
		print("SHOT", scene.render.filepath)
