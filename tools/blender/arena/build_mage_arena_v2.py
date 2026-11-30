# The Elf Mage's colosseum, Blender remodel (goal blender-redo, deliverable br-arena-mage, owner 2026-11-29). Drafts and renders
# only: nothing here ships, and nothing is built in game before the owner approves a rendition from the renders.
# This file is the shared build. One thin script per rendition calls main():
#   blender -b --factory-startup -P tools/blender/arena/build_mage_arena_v2a.py -- [--fast] [--save] [shot name part ...]
#   blender -b --factory-startup -P tools/blender/arena/build_mage_arena_v2b.py -- ...
# Run tools/blender/arena/build_mage_arena_v2_model.py once first (it saves her approved model for these drafts).
# Renders go to assets/arena_draft/redo_mage/MageArenaV2<R>_<nn>_<shot>.jpg (rendered as PNG, stored as JPEG quality 88), the
# triangle and piece table to build/arena/mage_arena_v2<r>_report.json (also printed as "TRIS" and "PIECES" lines).
#
# Kept from the game's rules (BOSS_EVENT_SPEC "The Elf Mage", BossArenaConfig colosseum row, Client/BossColosseum); asserted in
# checks(): 1 Blender unit = 1 stud, floor z 0, centre at the origin, runs counter-clockwise from above.
#   Lane ring inner radius 70, 7 lanes of 8 (outer edge 126), kerb to 127, walkway to 141, 3 low stands to the wall face at 164,
#   wall 70 high, dome springing at 83 on radius 149 and rising 60 with an open top (her entrance). She is 44 studs, hovering 8.
#   Centre disc radius 40. The Stone Golem stands 42 studs from her and is 1.6 x her height, so the whole centre floor stays flat.
#   Lightning and barrage strike all lanes, the centre and the walkway: nothing stands there and the air over them is empty up
#   to the dome. Between the lanes and radius 160.5 nothing is higher than 6 studs (the running camera's eye); this draft keeps 4.
#   Event camera: yaw 75, pitch 14, zoom 40, eye at least 6 over the deck, FOV 100.
# Concept (fixed): an enclosed round colosseum of ochre stone with an inlaid motif, 8 relief pillars, great doors, a broken dome.
# Everything added is detail inside that list. No real names anywhere.
# Mesh plan: every module is one mesh per material class (a tiling image or the palette), instanced round the ring.
import json
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Vector

ARGV = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "arena_draft", "redo_mage")
BUILD = os.path.join(ROOT, "build", "arena")
MAGE_BLEND = os.path.join(BUILD, "boss_mage_for_arena.blend")
FAST = "--fast" in ARGV
RES = (1280, 720)

# --- The game's numbers (not changed here) ---
R_IN, LANES, LANE_W = 70.0, 7, 8.0
R_OUT = R_IN + LANES * LANE_W  # 126
R_KERB, R_WALK, R_WALL = 127.0, 141.0, 164.0
STAND_TIERS, STAND_RISE = 3, 1.2
WALL_H = 70.0
DOME_R, DOME_BASE, DOME_RISE = R_WALL - 15, 83.0, 60.0
OCULUS_EL = math.radians(67.5)
BOSS_H, HOVER = 44.0, 8.0
CENTRE_R = 40.0
GOLEM_R, GOLEM_H, GOLEM_YAW = 42.0, 1.6 * 44.0, 25.0
EYE_R, EYE_H = 160.5, 6.0  # Client/BossColosseum: nothing nearer the centre than 160.5 stands higher than the eye
CAM = dict(yaw=75, pitch=14, zoom=40.0, eye=6.0, fov=100)
CHAR_H = 5.5
# --- This draft's own limits ---
CLEAR_H = 4.0  # between the lanes and EYE_R (the game allows 6)
INNER_H = 0.6  # the whole centre floor: flat inlays only
MAX_LIGHTS = 12
BUDGET_TRIS, BUDGET_PIECES = 90000, 220

PILLAR_AS = [math.radians(22.5 + 45 * k) for k in range(8)]
PANEL_A = math.radians(15)  # the wall is 24 panels: 8 landmark panels on 0, 45, ... and 16 motif panels beside the pillars
PANEL_W = PANEL_A * R_WALL
DOOR_A, SEAL_A = math.radians(90), math.radians(270)
BREACH_A = math.radians(45)
TH0 = math.radians(94)  # the hero spot: she faces +Y (Roblox -Z), so the still is taken from the great doors' side

G = {}
RENDITIONS = {
	"A": dict(
		title="Amber dusk (faithful upgrade)", sky="dusk", sun=(268, 70, 3.4, (1.0, 0.70, 0.46)), amb="#6C62A0", amb_s=0.50, torch=(1.0, 0.60, 0.28),
		torch_w=70000, flame=("#FF8A2A", "#FFD878"), haze=0.00075, haze_col=(0.90, 0.76, 0.92, 1), boss_key=90000, boss_rim=26000, boss_col=(0.92, 0.90, 1.0),
		flowers=False, crystals=False, hole=(0.60, 0.80), motif_mix=0.72, motif_glow=0.0, star_glow=0.0, glass="amber", lamp="#FFB060", lamp_s=5.0,
		look="AgX - Punchy", exposure=0.25, pal={},
	),
	"B": dict(
		title="Twilight bloom (mana light, flower field)", sky="night", sun=(268, 70, 2.3, (0.56, 0.70, 1.0)), amb="#4A4A86", amb_s=0.42, torch=(0.45, 0.80, 1.0),
		torch_w=46000, flame=("#58C8FF", "#E8FBFF"), haze=0.0009, haze_col=(0.62, 0.74, 1.0, 1), boss_key=80000, boss_rim=22000, boss_col=(0.80, 0.90, 1.0),
		flowers=True, crystals=True, hole=(0.56, 0.76), motif_mix=0.62, motif_glow=0.7, star_glow=0.7, glass="moon", lamp="#7CE0FF", lamp_s=7.0,
		look="AgX - Punchy", exposure=0.38,
		pal={"ochre": "#8E6A52", "ochre2": "#7E5C48", "ochreLo": "#5E4638", "pale": "#CDBCA4", "pale2": "#B8A68E"},
	),
}

PAL = {
	"ochre": "#9A6A45", "ochre2": "#8A5C3C", "ochreLo": "#6E4A33", "pale": "#D9BE96", "pale2": "#C7A57C", "recess": "#2C3046",
	"gold": "#C99A4A", "goldHi": "#E8C068", "bronze": "#6E5634", "iron": "#2F2F33", "iron2": "#5E5D62", "iron3": "#1E1E22",
	"domeDark": "#2E2C35", "dome2": "#3A3742", "rib": "#5A4636", "laneLine": "#D8C6A6", "kerb": "#C7A57C", "wood": "#4A3424",
	"leaf": "#3E6A4A", "leaf2": "#2C5240", "bark": "#4A3A30", "blossom": "#BFD8FF", "petal": "#F2F6FF", "crystal": "#7A6AD8",
	"statue": "#B89C7C", "statueLo": "#8C745C", "candle": "#E8DCC0", "alcove": "#3A3040", "run1": "#D8432E", "run2": "#2E6AD8",
	"run3": "#32A852", "runDark": "#26262C", "runSkin": "#F0C8A0",
}
METAL = {"gold": (0.7, 0.38), "goldHi": (0.75, 0.3), "bronze": (0.6, 0.45), "iron": (0.5, 0.5), "iron2": (0.55, 0.45), "iron3": (0.5, 0.5)}
# Material class per material: a class is one tiling image (or the palette); a module is exported as one mesh per class.
CLASS = {
	"wallStone": "stone", "stone": "stone", "stoneDark": "stone", "stoneTop": "stone", "motif": "inlay", "frieze": "inlay", "circle": "inlay", "checker": "paving",
	"laneA": "paving", "laneB": "paving", "walk": "paving", "walkRing": "paving", "standRing": "paving", "dome": "dome", "door": "metal", "seal": "metal", "dial": "metal", "banner": "cloth",
	"wallDark": "stone", "motifPlain": "inlay", "glass": "glass", "flowers": "flora",
	# counted apart: flames are particles in game, pools are baked light (vertex colour or a decal), motes are particles
	"flame": "fx", "flameCore": "fx", "pool": "fx", "poolCool": "fx", "poolSmall": "fx", "mote": "fx", "ovLine": "fx", "ovBand": "fx", "ovGold": "fx",
}
_mats = {}
COLL = None
REG = []  # (name, object, instances, tag)
FIRES = []  # world position of each torch flame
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


def dome_pt(a, el, shrink=0.0):
	return pol((DOME_R - shrink) * math.cos(el), a, DOME_BASE + (DOME_RISE - shrink) * math.sin(el))


def dome_under(r):
	"""Height of the dome's inner face over radius r (the steps under the spring for r over 149)."""
	if r >= 157:
		return WALL_H
	if r >= DOME_R:
		return 77.0
	return DOME_BASE + DOME_RISE * math.sqrt(max(0.0, 1 - (r / DOME_R) ** 2))


def sight(r):
	"""This draft's height limit between the lanes and the eye's radius: under CLEAR_H and under the line from the lane-7 eye
	(radius about 160, 6 up) to the outer edge of lane 7, so a prop never hides a strike mark on the player's own lane."""
	return min(CLEAR_H, 0.2 + EYE_H * (r - R_OUT) / 34.0)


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
		b.inputs["Roughness"].default_value = 0.85
		if name in METAL:
			b.inputs["Metallic"].default_value, b.inputs["Roughness"].default_value = METAL[name]
			b.inputs["Emission Color"].default_value = rgb(PAL[name])
			b.inputs["Emission Strength"].default_value = 0.10
		_mats[name] = m
	return _mats[name]


def np_image(name, img, alpha=None):
	h, w, _ = img.shape
	bimg = bpy.data.images.new(name, w, h, alpha=alpha is not None)
	a = np.ones((h, w, 1)) if alpha is None else np.clip(alpha, 0, 1)[..., None]
	bimg.pixels.foreach_set(np.concatenate([np.clip(img, 0, 4), a], axis=2).astype(np.float32).ravel())
	bimg.pack()
	return bimg


def glow_mat(name, color, strength, alpha=1.0, image=None):
	"""An unlit glow (Neon in game). image: its alpha shapes an additive glow (a soft light pool: baked light, not a light)."""
	m = bpy.data.materials.new(name)
	nt = m.node_tree
	b = bsdf_of(m)
	if image is not None:
		out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
		tex = nt.nodes.new("ShaderNodeTexImage")
		tex.image = image
		tex.extension = "CLIP"
		em, tr, add, mul = nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeBsdfTransparent"), nt.nodes.new("ShaderNodeAddShader"), nt.nodes.new("ShaderNodeMath")
		mul.operation = "MULTIPLY"
		mul.inputs[1].default_value = strength
		em.inputs["Color"].default_value = rgb(color)
		nt.links.new(tex.outputs["Alpha"], mul.inputs[0])
		nt.links.new(mul.outputs[0], em.inputs["Strength"])
		nt.links.new(em.outputs[0], add.inputs[0])
		nt.links.new(tr.outputs[0], add.inputs[1])
		nt.links.new(add.outputs[0], out.inputs["Surface"])
		alpha = 0.5
	else:
		b.inputs["Base Color"].default_value = (0, 0, 0, 1)
		b.inputs["Emission Color"].default_value = rgb(color)
		b.inputs["Emission Strength"].default_value = strength
		b.inputs["Specular IOR Level"].default_value = 0
		if alpha < 1:
			b.inputs["Alpha"].default_value = alpha
	if alpha < 1:
		m.surface_render_method = "BLENDED"
		m.use_backface_culling = False
		m.use_transparent_shadow = True
		try:
			m.use_transparency_overlap = True
		except AttributeError:
			pass
	_mats[name] = m


def tex_mat(name, image, scale=None, rough=0.9, metal=0.0, emit=0.0, glow=None, glow_col="#FFFFFF", tint=None, weather=0.0, cutout=False):
	"""An image on the mesh UVs (scale None) or box projected on object coordinates, scale studs a repeat. tint: a colour multiplied
	in (vertex colour in game). weather: a large soft light and dark mottle (vertex colour too). glow: a mask image that emits."""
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
	k = 1.0
	if weather:
		ns = nt.nodes.new("ShaderNodeTexNoise")
		ns.inputs["Scale"].default_value = 0.03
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
	if tint is not None:
		mul = nt.nodes.new("ShaderNodeVectorMath")
		mul.operation = "MULTIPLY"
		nt.links.new(col, mul.inputs[0])
		mul.inputs[1].default_value = tint
		col = mul.outputs["Vector"]
	nt.links.new(col, b.inputs["Base Color"])
	b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value = rough, metal
	if cutout:  # the image's alpha cuts the surface (a texture with transparency in game)
		nt.links.new(tex.outputs["Alpha"], b.inputs["Alpha"])
		m.surface_render_method = "DITHERED"
	if glow is not None:
		gt = nt.nodes.new("ShaderNodeTexImage")
		gt.image = glow
		mul = nt.nodes.new("ShaderNodeVectorMath")
		mul.operation = "MULTIPLY"
		nt.links.new(gt.outputs["Color"], mul.inputs[0])
		mul.inputs[1].default_value = rgb(glow_col)[:3]
		nt.links.new(mul.outputs["Vector"], b.inputs["Emission Color"])
		b.inputs["Emission Strength"].default_value = emit
	elif emit:
		nt.links.new(col, b.inputs["Emission Color"])
		b.inputs["Emission Strength"].default_value = emit
	_mats[name] = m


# --- Drawn textures (each is one small image in game) ---
def grid(w_studs, h_studs, px):
	w, h = round(w_studs * px), round(h_studs * px)
	return np.meshgrid((np.arange(w) + 0.5) / px, (np.arange(h) + 0.5) / px)


def vnoise(U, V, gx, gy, seed):
	g = np.random.default_rng(seed).random((gy + 1, gx))
	g[-1] = g[0]
	x, y = U * gx, V * gy
	x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
	fx, fy = x - x0, y - y0
	fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
	x0, y0 = x0 % gx, y0 % gy
	x1, y1 = (x0 + 1) % gx, y0 + 1
	return (g[y0, x0] * (1 - fx) + g[y0, x1] * fx) * (1 - fy) + (g[y1, x0] * (1 - fx) + g[y1, x1] * fx) * fy


def fbm(U, V, seed, sx=6, sy=6):
	return 0.5 * vnoise(U, V, sx, sy, seed) + 0.27 * vnoise(U, V, sx * 3, sy * 3, seed + 1) + 0.15 * vnoise(U, V, sx * 8, sy * 8, seed + 2) + 0.08 * vnoise(U, V, sx * 20, sy * 20, seed + 3)


def courses(img, U, V, rng, w, rows, row_h, block, joint=0.11, dark=0.7, tone=(0.86, 1.08)):
	"""Staggered masonry courses multiplied into img: tone per block, a shadowed lower edge, joints, chipped corners."""
	for row in range(rows):
		y0 = row * row_h
		off = (row % 2) * block / 2 + (row // 2 % 2) * block / 4
		for col in range(-1, int(w / block) + 2):
			x0 = off + col * block
			sel = (V >= y0) & (V < y0 + row_h) & (U >= x0) & (U < x0 + block)
			img[sel] *= rng.uniform(*tone) * np.array([1.0, rng.uniform(0.96, 1.02), rng.uniform(0.9, 1.04)])
			img[sel & (V - y0 < row_h * 0.16)] *= 0.93
			img[sel & (V - y0 > row_h * 0.88)] *= 1.05
			img[(np.abs(U - x0) < joint) & (V >= y0) & (V < y0 + row_h)] *= dark
			if rng.random() < 0.4:
				cx, cy = x0 + rng.choice([0, block]), y0 + rng.choice([0, row_h])
				img[(np.abs(U - cx) + np.abs(V - cy)) < rng.uniform(0.4, 1.0)] *= dark - 0.06
		img[np.abs(V - y0) < joint] *= dark


def crack(img, rng, px, x, y, length, dark=0.6):
	h, w, _ = img.shape
	a = rng.uniform(0, math.tau)
	for _ in range(int(length * px)):
		a += rng.normal(0, 0.25)
		x, y = x + math.cos(a) / px, y + math.sin(a) / px
		img[int(y * px) % h, int(x * px) % w] *= dark


def tx_stone(base, seed=5):
	"""Worn ochre courses, 32 studs a repeat: 8 courses of 4, blocks 8 long, staggered; stains running down."""
	px, n = 16, 32
	rng = np.random.default_rng(seed)
	U, V = grid(n, n, px)
	img = np.tile(hexc(base), (n * px, n * px, 1)) * (1 + rng.normal(0, 0.025, (n * px, n * px)))[..., None]
	courses(img, U, V, rng, n, 8, 4, 8)
	for _ in range(7):
		x, y, ln, wd = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(5, 12), rng.uniform(0.6, 1.6)
		d = np.clip(1 - np.abs((U - x + n / 2) % n - n / 2) / wd, 0, 1) * np.clip(((y - V) % n) / ln, 0, 1) * (((y - V) % n) < ln)
		img *= (1 - 0.16 * d)[..., None]
	return np_image("MageV2Stone", img)


def motif_mask(U, V, cx, s=1.0, y0=0.0):
	"""The colosseum's inlaid motif (our own drawing, from the approved draft tools/blender/arena/build_colosseum.py draw_tile): an
	onion head with an eye on a stem, two curling arms with a hanging diamond cluster. 15 wide and 32 high at s 1."""
	mask = np.zeros(U.shape, bool)
	X, Y = (U - cx) / s, (V - y0) / s

	def seg(p, q, th):
		(x1, y1), (x2, y2) = p, q
		dx, dy = x2 - x1, y2 - y1
		t = np.clip(((X - x1) * dx + (Y - y1) * dy) / max(dx * dx + dy * dy, 1e-9), 0, 1)
		mask[:] |= (X - x1 - t * dx) ** 2 + (Y - y1 - t * dy) ** 2 <= (th / 2) ** 2

	def poly(pts, th=0.8):
		for p, q in zip(pts, pts[1:]):
			seg(p, q, th)

	def diamond(dx, dy, dw, dh):
		mask[:] |= np.abs(X - dx) / (dw / 2) + np.abs(Y - dy) / (dh / 2) <= 1

	side = [(0.14, 0), (0.5, 0.05), (0.82, 0.16), (0.98, 0.3), (1.0, 0.4), (0.9, 0.53), (0.68, 0.64), (0.42, 0.73), (0.24, 0.81), (0.13, 0.88), (0.06, 0.94), (0, 1)]
	for v0, hh, a in ((12.5, 19.5, 7.2), (14.4, 14.6, 5.0)):
		right = [(x * a, v0 + y * hh) for x, y in side]
		left = [(-x * a, v0 + y * hh) for x, y in side]
		poly(right[::-1] + left)
		poly([right[0], left[0]])
	eye = [(3.3 * math.cos(t), 21.6 + sg * 1.9 * math.sin(t)) for sg in (1, -1) for t in np.linspace(0, math.pi, 9)]
	poly(eye[:9], 0.7)
	poly(eye[9:], 0.7)
	mask |= X**2 + (Y - 21.6) ** 2 <= 1.05**2
	poly([(0, 14.4), (0, 19.0)], 0.6)
	for sg in (-1, 1):
		poly([(0, 16.4), (sg * 1.6, 17.6)], 0.5)
	poly([(0, 12.5), (0, 1)], 0.9)
	poly([(-2.5, 1), (2.5, 1)], 0.8)
	for sg in (-1, 1):
		arm = [(0, 10.6), (sg * 1.6, 12.0), (sg * 3.6, 12.6), (sg * 5.6, 11.9), (sg * 7.0, 10.3), (sg * 7.4, 8.6)]
		c, r0 = (sg * 6.0, 8.6), 1.4
		arm += [(c[0] + sg * r0 * (1 - 0.4 * t / 4.2) * math.cos(-t), c[1] + r0 * (1 - 0.4 * t / 4.2) * math.sin(-t)) for t in np.linspace(0.3, 4.2, 9)]
		poly(arm, 0.8)
		poly([(sg * 0.6, 13.6), (sg * 2.6, 14.4), (sg * 3.6, 13.6), (sg * 3.4, 12.9)], 0.6)
		poly([(sg * 6.0, 7.2), (sg * 6.0, 6.2)], 0.6)
		for ox, oy in ((0, 1.25), (-0.95, 0), (0.95, 0), (0, -1.25)):
			diamond(sg * 6.0 + ox, 4.7 + oy, 1.7, 2.3)
	return mask


def grow(mask, n=1):
	out = mask.copy()
	for _ in range(n):
		out[1:] |= out[:-1]
		out[:-1] |= out[1:]
		out[:, 1:] |= out[:, :-1]
		out[:, :-1] |= out[:, 1:]
	return out


def tx_motif(plain=False):
	"""One wall panel between the pale band and the ledge, 15 degrees of wall (42.9 studs) by 33: ochre courses with the motif inlaid in
	pale stone, small diamonds beside it. plain: the courses only (behind a banner or the dial). Returns the image and the inlay mask."""
	px = 12
	rng = np.random.default_rng(3)
	U, V = grid(PANEL_W, 33, px)
	img = np.tile(hexc(PAL["ochre"]), U.shape + (1,)) * (1 + rng.normal(0, 0.025, U.shape))[..., None]
	courses(img, U, V, rng, PANEL_W, 6, 5.5, PANEL_W / 4, joint=0.12, dark=0.74, tone=(0.9, 1.07))
	img *= (0.86 + 0.28 * fbm(U / PANEL_W, V / 33, 21, 3, 3))[..., None]
	mask = np.zeros(U.shape, bool)
	if not plain:
		cx = PANEL_W / 2
		mask = motif_mask(U, V, cx)
		for sg in (-1, 1):
			for dy, dw, dh in ((24.0, 2.6, 3.6), (30.0, 1.6, 2.2), (7.0, 1.6, 2.2), (16.0, 1.2, 1.7)):
				mask |= np.abs(U - cx - sg * 14.5) / (dw / 2) + np.abs(V - dy) / (dh / 2) <= 1
		edge = grow(mask, 1) & ~mask
		img[edge] *= 0.6  # the groove round the inlay
		pale = hexc(PAL["pale"]) * (0.9 + 0.2 * fbm(U / PANEL_W, V / 33, 4, 8, 8))[..., None]
		k = G["motif_mix"]
		img[mask] = img[mask] * (1 - k) + pale[mask] * k
		lost = mask & (fbm(U / PANEL_W, V / 33, 9, 5, 5) > 0.66)  # a few lost stones
		img[lost] = img[lost] * 0.72
		mask &= ~lost
	return np_image("MageV2MotifPlain" if plain else "MageV2Motif", img), np_image("MageV2MotifMask", np.repeat(mask[..., None].astype(float), 3, axis=2))


def tx_frieze():
	"""The diamond frieze, 8 studs a repeat and 8 high: pale diamonds in two offset rows on muted mauve stone."""
	px = 16
	U, V = grid(8, 8, px)
	rng = np.random.default_rng(8)
	img = np.tile(hexc("#7A6466"), U.shape + (1,)) * (1 + rng.normal(0, 0.03, U.shape))[..., None]
	m = np.abs((U - 4)) / 2.1 + np.abs(V - 4) / 2.1 <= 1
	m |= np.abs(((U + 4) % 8) - 4) / 0.9 + np.abs(V - 4) / 0.9 <= 1
	img[grow(m, 1) & ~m] *= 0.6
	img[m] = hexc(PAL["pale"]) * 0.95
	inner = np.abs((U - 4)) / 1.0 + np.abs(V - 4) / 1.0 <= 1
	img[inner] = hexc("#8E7468")
	img[(V < 0.7) | (V > 7.3)] = hexc(PAL["pale2"]) * 0.9
	img[(np.abs(V - 0.7) < 0.08) | (np.abs(V - 7.3) < 0.08)] *= 0.6
	return np_image("MageV2Frieze", img)


def tx_lane(seed, base):
	"""One lane course on UVs: 16 studs along, 8 across: two rows of long slabs, a few fine cracks, a worn running line. Low contrast
	on purpose: strike marks land here."""
	px = 16
	rng = np.random.default_rng(seed)
	U, V = grid(16, 8, px)
	img = np.tile(hexc(base), U.shape + (1,)) * (1 + rng.normal(0, 0.02, U.shape))[..., None]
	for row in range(2):
		for col in range(-1, 3):
			x0 = col * 8 + row * 4
			sel = (V >= row * 4) & (V < row * 4 + 4) & (U >= x0) & (U < x0 + 8)
			img[sel] *= rng.uniform(0.93, 1.05)
			img[(np.abs(U - x0) < 0.09) & (V >= row * 4) & (V < row * 4 + 4)] *= 0.78
		img[np.abs(V - row * 4) < 0.09] *= 0.78
	img *= (1 + 0.05 * np.exp(-((V - 4) ** 2) / 3))[..., None]
	img *= (0.95 + 0.1 * fbm(U / 16, V / 8, seed + 30, 4, 2))[..., None]
	for _ in range(2):
		crack(img, rng, px, rng.uniform(0, 16), rng.uniform(0, 8), rng.uniform(2, 5), 0.72)
	return np_image(f"MageV2Lane{seed}", img)


def tx_pave(base, seed=12):
	"""Cracked flagstones, 32 studs a repeat, box projected: the walkway and the stand tops."""
	px, n = 12, 32
	rng = np.random.default_rng(seed)
	U, V = grid(n, n, px)
	img = np.tile(hexc(base), U.shape + (1,)) * (1 + rng.normal(0, 0.03, U.shape))[..., None]
	rows = [0, 6, 10, 16, 22, 26, 32]
	for r0, r1 in zip(rows, rows[1:]):
		x = rng.uniform(0, 4)
		while x < n:
			ln = min(rng.choice([4, 6, 8, 10]), n - x) if x < n - 4 else n - x
			sel = (V >= r0) & (V < r1) & (U >= x) & (U < x + ln)
			img[sel] *= rng.uniform(0.84, 1.08) * np.array([1.0, rng.uniform(0.96, 1.02), rng.uniform(0.9, 1.05)])
			img[(np.abs(U - x) < 0.14) & (V >= r0) & (V < r1)] *= 0.64
			if rng.random() < 0.3:
				img[sel & ((np.abs(U - x - ln) + np.abs(V - r1)) < rng.uniform(1.0, 2.2))] *= 0.6
			x += ln
		img[np.abs(V - r0) < 0.14] *= 0.64
	for _ in range(14):
		crack(img, rng, px, rng.uniform(0, n), rng.uniform(0, n), rng.uniform(4, 12))
	return np_image(f"MageV2Pave{seed}", img)


def tx_ring(base, width, rows, seed, border=False):
	"""Flagstones for a ring on polar UVs, 32 studs round by the ring's width: staggered courses, worn tones, a few cracks. border: a
	low-contrast inlaid band of diamonds along the inner edge (the walkway's, beside the kerb)."""
	px = 12
	rng = np.random.default_rng(seed)
	U, V = grid(32, width, px)
	img = np.tile(hexc(base), U.shape + (1,)) * (1 + rng.normal(0, 0.03, U.shape))[..., None]
	y0 = 3.2 if border else 0.0
	rh = (width - y0) / rows
	for row in range(rows):
		x = -rng.uniform(0, 6)
		while x < 32:
			ln = rng.choice([5, 6, 8, 10])
			sel = (V >= y0 + row * rh) & (V < y0 + (row + 1) * rh) & (U >= x) & (U < x + ln)
			img[sel] *= rng.uniform(0.86, 1.08) * np.array([1.0, rng.uniform(0.96, 1.02), rng.uniform(0.92, 1.05)])
			img[(np.abs(U - x - ln) < 0.11) & (V >= y0 + row * rh) & (V < y0 + (row + 1) * rh)] *= 0.72
			x += ln
		img[np.abs(V - y0 - row * rh) < 0.11] *= 0.72
	img *= (0.9 + 0.2 * fbm(U / 32, V / width, seed + 5, 6, 2))[..., None]
	for _ in range(6):
		crack(img, rng, px, rng.uniform(0, 32), rng.uniform(0, width), rng.uniform(2, 7), 0.7)
	if border:
		bz = V < y0
		img[bz] = hexc(base) * 0.8 * (1 + rng.normal(0, 0.03, U.shape))[bz][..., None]
		d = np.abs((U % 4) - 2) / 1.2 + np.abs(V - 1.6) / 1.0 <= 1
		img[d] = hexc(PAL["pale2"]) * 0.82
		img[(np.abs(V - 0.3) < 0.1) | (np.abs(V - 2.9) < 0.1)] = hexc(PAL["pale2"]) * 0.8
	return np_image(f"MageV2Ring{seed}", img)


def tx_checker():
	"""The centre floor's radial checker on polar UVs: 2 fields round by 3 across, the game's two floor tones brought closer."""
	px = 16
	rng = np.random.default_rng(14)
	U, V = grid(16, 24, px)
	a, b = hexc("#C2B49C"), hexc("#9A8A76")
	odd = ((U // 8).astype(int) + (V // 8).astype(int)) % 2 == 1
	img = np.where(odd[..., None], b, a) * (1 + rng.normal(0, 0.025, U.shape))[..., None]
	img[(np.abs(U % 8) < 0.12) | (np.abs(V % 8) < 0.12)] *= 0.7
	img *= (0.92 + 0.16 * fbm(U / 16, V / 24, 3, 3, 4))[..., None]
	for _ in range(5):
		crack(img, rng, px, rng.uniform(0, 16), rng.uniform(0, 24), rng.uniform(3, 8), 0.68)
	return np_image("MageV2Checker", img)


def tx_circle():
	"""The centre disc, 80 studs across: the game's rayed bronze and gold medallion (radius 20) inside a new inlaid circle out to 40:
	a ring of diamonds, an eight-pointed star of two squares, tick marks. Returns the image and the line mask (mana glow in B)."""
	px = 8
	rng = np.random.default_rng(6)
	U, V = grid(80, 80, px)
	X, Y = U - 40, V - 40
	r, a = np.hypot(X, Y), np.arctan2(Y, X)
	stone, bronze, pale, gold = hexc("#C8BAA2"), hexc("#7E6440"), hexc(PAL["pale2"]), hexc("#D2A452")
	img = np.tile(stone, U.shape + (1,)) * (1 + rng.normal(0, 0.025, U.shape))[..., None]
	img *= (0.9 + 0.2 * fbm(U / 80, V / 80, 17, 5, 5))[..., None]
	sec = ((a / math.tau * 16) % 1 < 0.02) & (r > 20) & (r < 40)
	img[sec | (np.abs(r - 30) < 0.12)] *= 0.72  # slab joints
	line = np.zeros(U.shape, bool)
	for rr, wd in ((39.2, 0.8), (36.2, 0.35), (33.0, 0.5), (21.2, 0.5)):
		line |= np.abs(r - rr) < wd
	for k in range(2):  # the star: two squares
		c, s = math.cos(k * math.pi / 4), math.sin(k * math.pi / 4)
		d = np.maximum(np.abs(X * c + Y * s), np.abs(-X * s + Y * c))
		line |= (np.abs(d - 23.3) < 0.28) & (r < 33)
	line |= (((a / math.tau * 48) % 1) < 0.08) & (r > 36.2) & (r < 39.2)  # ticks
	ak = (a / math.tau * 16 + 0.5) % 1 - 0.5
	dia = (np.abs(ak) * math.tau / 16 * r) / 1.3 + np.abs(r - 34.6) / 1.5 <= 1
	img[grow(line | dia, 1)] *= 0.62
	img[line] = bronze
	img[dia] = pale * 0.95
	med = r < 20
	img[med] = bronze * (1 + rng.normal(0, 0.03, U.shape))[med][..., None]
	img[(r < 17.5)] = pale
	img[(r < 14)] = bronze * 0.95
	a8 = (a / math.tau * 8 + 0.5) % 1 - 0.5
	k8 = np.floor(a / math.tau * 8 + 0.5).astype(int) % 2
	long = np.where(k8 == 0, 18.5, 14.5)
	ray = (np.abs(a8) * math.tau / 8 * r < 0.8 * (1 - (r - 4.5) / (long - 4.5)) + 0.1) & (r > 4.5) & (r < long)
	img[ray] = gold
	img[r < 4.5] = gold
	img[(np.abs(r - 20) < 0.15) | (np.abs(r - 17.5) < 0.12) | (np.abs(r - 14) < 0.12) | (np.abs(r - 4.5) < 0.12)] *= 0.6
	glow = (line | ray | (r < 4.5)).astype(float)
	return np_image("MageV2Circle", img), np_image("MageV2CircleMask", np.repeat(glow[..., None], 3, axis=2))


def tx_dome():
	"""The dome's inner face, one 45 degree sector (u) from the spring to the open top (v): dark slate coffers with a faded star map in
	dull gold. Calm and dark on purpose in its lower third: it is the backdrop behind her head on every part of the lap. Returns the
	image and the star mask."""
	px = 384
	rng = np.random.default_rng(31)
	U, V = np.meshgrid((np.arange(px) + 0.5) / px, (np.arange(px) + 0.5) / px)
	img = np.tile(hexc(PAL["domeDark"]), (px, px, 1)) * (1 + rng.normal(0, 0.03, (px, px)))[..., None]
	img *= (0.8 + 0.4 * fbm(U, V, 5, 4, 4))[..., None]
	fu, fv = (U * 6) % 1, (V * 6) % 1
	frame = (fu < 0.06) | (fu > 0.94) | (fv < 0.05) | (fv > 0.95)
	inner = (fu > 0.14) & (fu < 0.86) & (fv > 0.13) & (fv < 0.87)
	img[frame] *= 0.62
	img[~inner & ~frame] *= 1.28
	stars = np.zeros((px, px))
	pts = [(rng.uniform(0.03, 0.97), rng.uniform(0.2, 0.98), rng.choice([1.2, 1.2, 1.8, 2.6])) for _ in range(46)]
	for x, y, s in pts:
		d = np.hypot(U - x, V - y) * px
		stars = np.maximum(stars, np.clip(1.2 - d / s, 0, 1))
		if s > 2.4:  # a four-pointed star
			stars = np.maximum(stars, np.clip(1 - (np.abs(U - x) * px) / 0.8, 0, 1) * np.clip(1 - np.abs(V - y) * px / 7, 0, 1))
			stars = np.maximum(stars, np.clip(1 - (np.abs(V - y) * px) / 0.8, 0, 1) * np.clip(1 - np.abs(U - x) * px / 7, 0, 1))
	for i in range(0, 30, 3):  # constellation lines
		(x1, y1, _), (x2, y2, _) = pts[i], pts[i + 1]
		if math.hypot(x2 - x1, y2 - y1) < 0.3:
			dx, dy = x2 - x1, y2 - y1
			t = np.clip(((U - x1) * dx + (V - y1) * dy) / (dx * dx + dy * dy), 0, 1)
			stars = np.maximum(stars, 0.45 * (np.hypot(U - x1 - t * dx, V - y1 - t * dy) * px < 0.6))
	stars *= np.clip((V - 0.16) / 0.25, 0, 1)  # the lower rows stay plain
	img = img * (1 - 0.8 * stars[..., None]) + hexc("#A88E58") * 0.8 * stars[..., None]
	return np_image("MageV2Dome", img), np_image("MageV2DomeStars", np.repeat(stars[..., None], 3, axis=2))


def tx_door():
	"""One great door leaf, 14.8 by 59: dark iron planks, 4 sunk panels, bronze straps with studs."""
	px = 8
	rng = np.random.default_rng(41)
	U, V = grid(14.8, 59, px)
	img = np.tile(hexc(PAL["iron2"]) * 0.8, U.shape + (1,)) * (1 + rng.normal(0, 0.04, U.shape))[..., None]
	img[(U % 3.7) < 0.14] *= 0.6
	for y0 in (5, 19, 33, 47):
		pan = (U > 2.4) & (U < 12.4) & (V > y0) & (V < y0 + 10)
		img[pan] = hexc(PAL["iron3"]) * (1 + rng.normal(0, 0.05, U.shape))[pan][..., None]
		img[pan & ((U < 2.9) | (V > y0 + 9.4))] *= 0.55
		img[pan & ((U > 11.9) | (V < y0 + 0.6))] *= 1.7
		dm = np.abs(U - 7.4) / 2.2 + np.abs(V - y0 - 5) / 3.0 <= 1
		img[dm] = hexc(PAL["bronze"]) * 0.9
	for y0 in (2.2, 16.6, 30.6, 44.6, 57.4):
		st = np.abs(V - y0) < 0.9
		img[st] = hexc(PAL["bronze"]) * (1 + rng.normal(0, 0.05, U.shape))[st][..., None]
		img[st & (np.hypot((U % 1.85) - 0.92, V - y0) < 0.36)] = hexc(PAL["goldHi"]) * 0.8
	return np_image("MageV2Door", img)


def tx_seal():
	"""The seal door's disc, 40 studs across: bronze rings, tick marks, a star of two squares and the motif's eye. Returns image, lines."""
	px = 10
	rng = np.random.default_rng(43)
	U, V = grid(40, 40, px)
	X, Y = U - 20, V - 20
	r, a = np.hypot(X, Y), np.arctan2(Y, X)
	img = np.tile(hexc("#6A5236"), U.shape + (1,)) * (1 + rng.normal(0, 0.04, U.shape))[..., None]
	img *= (0.8 + 0.4 * fbm(U / 40, V / 40, 2, 4, 4))[..., None]
	img[(r > 14.5) & (r < 18.6)] *= 0.72
	line = np.zeros(U.shape, bool)
	for rr, wd in ((19.2, 0.5), (14.2, 0.4), (9.4, 0.3)):
		line |= np.abs(r - rr) < wd
	for k in range(2):
		c, s = math.cos(k * math.pi / 4), math.sin(k * math.pi / 4)
		line |= (np.abs(np.maximum(np.abs(X * c + Y * s), np.abs(-X * s + Y * c)) - 10.0) < 0.22) & (r < 14.2)
	line |= (((a / math.tau * 32) % 1) < 0.1) & (r > 15.2) & (r < 18.0)
	t = np.linspace(0, math.pi, 30)
	for sg in (1, -1):  # the eye
		for x1, y1 in zip(5.2 * np.cos(t), sg * 3.0 * np.sin(t)):
			line |= np.hypot(X - x1, Y - y1) < 0.3
	line |= r < 1.7
	img[grow(line, 1)] *= 0.55
	img[line] = hexc("#D8AE5C")
	return np_image("MageV2Seal", img), np_image("MageV2SealMask", np.repeat(line[..., None].astype(float), 3, axis=2))


def tx_dial():
	"""The star dial's face, 30 studs across: a bronze plate with engraved hour rings and a star field."""
	px = 10
	rng = np.random.default_rng(47)
	U, V = grid(30, 30, px)
	X, Y = U - 15, V - 15
	r, a = np.hypot(X, Y), np.arctan2(Y, X)
	img = np.tile(hexc("#3A3448"), U.shape + (1,)) * (1 + rng.normal(0, 0.04, U.shape))[..., None]
	line = (np.abs(r - 14.2) < 0.3) | (np.abs(r - 10.2) < 0.18) | (np.abs(r - 6.0) < 0.14)
	line |= (((a / math.tau * 24) % 1) < 0.07) & (r > 10.2) & (r < 14.2)
	line |= (((a / math.tau * 12 + 0.5) % 1) < 0.035) & (r > 6.0) & (r < 10.2)
	for _ in range(40):
		rr, aa = rng.uniform(0.5, 5.6), rng.uniform(0, math.tau)
		line |= np.hypot(X - rr * math.cos(aa), Y - rr * math.sin(aa)) < rng.choice([0.12, 0.12, 0.22])
	img[line] = hexc("#C8A050")
	return np_image("MageV2Dial", img), np_image("MageV2DialMask", np.repeat(line[..., None].astype(float), 3, axis=2))


def tx_banner():
	"""The great tapestry, 22 by 36: deep violet cloth, a gold border, the motif in pale thread."""
	px = 10
	rng = np.random.default_rng(51)
	U, V = grid(22, 36, px)
	img = np.tile(hexc("#3A2A60"), U.shape + (1,)) * (1 + rng.normal(0, 0.035, U.shape))[..., None]
	img *= (0.9 + 0.12 * np.sin(U * 2.6))[..., None]
	border = (U < 1.6) | (U > 20.4) | (V > 34.4) | (V < 1.6)
	img[border] = hexc("#B8924A") * (1 + rng.normal(0, 0.05, U.shape))[border][..., None]
	img[(np.abs(U - 1.6) < 0.1) | (np.abs(U - 20.4) < 0.1) | (np.abs(V - 34.4) < 0.1)] *= 0.6
	m = motif_mask(U, V, 11, 0.86, 3.4)
	img[m] = hexc("#D8CDE8")
	return np_image("MageV2Banner", img)


def tx_glass(kind):
	"""One lancet's glass, 6 by 30: a leaded diamond lattice, lit from outside."""
	px = 12
	rng = np.random.default_rng(61)
	U, V = grid(6, 30, px)
	cols = [hexc(c) for c in (("#FFB25A", "#FF8A4A", "#F2D08A", "#D86A8C") if kind == "amber" else ("#7CC8FF", "#B8E6FF", "#8E8CFF", "#E8F6FF"))]
	i, j = np.floor((U + V) / 1.5).astype(int), np.floor((U - V) / 1.5).astype(int)
	pick = (i * 7 + j * 13 + (i * j) % 5) % 4
	img = np.zeros(U.shape + (3,))
	for k in range(4):
		img[pick == k] = cols[k]
	img *= (0.75 + 0.5 * rng.random(U.shape))[..., None] * (0.55 + 0.6 * np.clip(V / 30, 0, 1))[..., None]
	lead = (np.abs(((U + V) / 1.5) % 1 - 0.5) > 0.44) | (np.abs(((U - V) / 1.5) % 1 - 0.5) > 0.44) | (np.abs(U - 3) < 0.12)
	img[lead] = 0.02
	return np_image("MageV2Glass", img)


def tx_flowers():
	"""A flower meadow seen from above, 16 studs a repeat: dark blue-green leaves, white, pale blue and violet blooms. Returns the
	image and the bloom mask (a faint glow in B)."""
	px = 20
	rng = np.random.default_rng(71)
	U, V = grid(16, 16, px)
	n = fbm(U / 16, V / 16, 12, 6, 6)
	img = (hexc("#2C5A52")[None, None] * (1 - n[..., None]) + hexc("#4E8C70")[None, None] * n[..., None]) * (0.8 + 0.4 * rng.random(U.shape))[..., None]
	glow = np.zeros(U.shape + (3,))
	cols = [hexc(c) for c in ("#CFE6FF", "#FFFFFF", "#8FA8FF", "#E2C8FF", "#9CD8FF")]
	for _ in range(230):
		x, y, rr, c = rng.uniform(0, 16), rng.uniform(0, 16), rng.uniform(0.2, 0.42), cols[rng.integers(0, 5)]
		dx, dy = (U - x + 8) % 16 - 8, (V - y + 8) % 16 - 8
		a = np.arctan2(dy, dx)
		d = np.hypot(dx, dy) / (rr * (0.75 + 0.25 * np.cos(a * 5)))
		img[d < 1] = c
		glow[d < 1] = c
		img[np.hypot(dx, dy) < rr * 0.25] = hexc("#FFE08A")
	# leaves grow in clumps with the stone showing between them, so a bed has no hard outline
	alpha = np.clip((fbm(U / 16, V / 16, 5, 7, 7) - 0.47) / 0.05, 0, 1)
	alpha = np.maximum(alpha, (glow.sum(axis=2) > 0) * 1.0)
	return np_image("MageV2Flowers", img, alpha=alpha), np_image("MageV2FlowersGlow", glow)


def tx_pool():
	"""A soft round falloff: the alpha of a baked light pool."""
	px = 64
	U, V = np.meshgrid((np.arange(px) + 0.5) / px, (np.arange(px) + 0.5) / px)
	d = np.hypot(U - 0.5, V - 0.5) * 2
	a = np.clip(1 - d, 0, 1) ** 2.2
	return np_image("MageV2Pool", np.ones((px, px, 3)), alpha=a)


def sky_image(kind):
	"""The sky seen through the broken dome, the breach and the windows: an equirectangular drawn sky (Blender's mapping)."""
	w, h = 2048, 1024
	U, V = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
	ed = (V - 0.5) * 180
	if kind == "dusk":
		stops = [(-90, "#5A3A48"), (0, "#FFB26A"), (6, "#F58A72"), (14, "#C8689A"), (28, "#8A56A8"), (50, "#5A4A9A"), (90, "#3A3A82")]
		cloud, lit, cover = "#5A3A6E", "#FFB088", 0.5
	else:
		stops = [(-90, "#101024"), (0, "#4A4A98"), (8, "#32327C"), (22, "#222462"), (50, "#161A4C"), (90, "#0E1238")]
		cloud, lit, cover = "#20204E", "#5C68B0", 0.56
	xs = [s[0] for s in stops]
	img = np.stack([np.interp(ed, xs, [hexc(s[1])[c] for s in stops]) for c in range(3)], axis=2)
	if kind == "night":
		rng = np.random.default_rng(2)
		st = (rng.random((h, w)) > 0.9975) * rng.uniform(0.6, 3.0, (h, w)) * np.clip((ed - 5) / 20, 0, 1)
		img += st[..., None] * np.array([0.9, 0.95, 1.0])
	for seed, amt in ((1, 0.8), (11, 0.6)):
		n = fbm(U, V, seed, 10, 12)
		c = np.clip((n - cover) / 0.12, 0, 1) * np.clip((ed - 3) / 8, 0, 1)
		edge = np.clip((n - cover) / 0.3, 0, 1)[..., None]
		cl = hexc(lit) * (1 - edge) + hexc(cloud) * edge
		img = img * (1 - amt * c[..., None]) + cl * amt * c[..., None]
	return np_image("MageV2Sky", img)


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

	def fire(self, c):
		self.fires.append(self.mx @ Vector(c))

	def face(self, pts, material, uv=None):
		if material not in self.mats:
			self.mats.append(material)
		i = len(self.v)
		self.v.extend(self.mx @ Vector(p) for p in pts)
		self.f.append(tuple(range(i, i + len(pts))))
		self.fm.append(self.mats.index(material))
		self.uv.append(uv)

	def obox(self, size, mtx, material, top=None, skip=()):
		"""skip: face indices left out: 0 -x, 1 +x, 2 -y, 3 +y, 4 -z, 5 +z."""
		sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
		p = [mtx @ Vector((a * sx, b * sy, d * sz)) for a in (-1, 1) for b in (-1, 1) for d in (-1, 1)]
		for k, q in enumerate(((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3))):
			if k not in skip:
				self.face([p[i] for i in q], top if (top and k == 5) else material)

	def box(self, size, c, material, top=None, skip=()):
		self.obox(size, T(c), material, top, skip)

	def cyl(self, r, h, c, material, n=8, r2=None, caps=True, mtx=None):
		r2 = r if r2 is None else r2
		m = (mtx if mtx is not None else Matrix.Identity(4)) @ T(c)
		lo = [m @ Vector((r * math.cos(k / n * math.tau), r * math.sin(k / n * math.tau), 0)) for k in range(n)]
		hi = [m @ Vector((r2 * math.cos(k / n * math.tau), r2 * math.sin(k / n * math.tau), h)) for k in range(n)]
		for k in range(n):
			if r2 < 1e-6:
				self.face([lo[k], lo[(k + 1) % n], hi[k]], material)
			else:
				self.face([lo[k], lo[(k + 1) % n], hi[(k + 1) % n], hi[k]], material)
		if caps:
			self.face(lo[::-1], material)
			if r2 > 1e-6:
				self.face(hi, material)

	def lathe(self, prof, c, n=10, a0=0.0, a1=math.tau, mtx=None):
		"""prof: [(r, z, material of the band above)], bottom to top; open ends. a0..a1: a part turn (a half statue in a niche)."""
		m = (mtx if mtx is not None else Matrix.Identity(4)) @ T(c)
		full = abs(a1 - a0 - math.tau) < 1e-6
		cnt = n if full else n + 1
		rings = [[m @ Vector((r * math.cos(a0 + (a1 - a0) * k / n), r * math.sin(a0 + (a1 - a0) * k / n), z)) for k in range(cnt)] for r, z, _ in prof]
		for i in range(len(prof) - 1):
			for k in range(n):
				k2 = (k + 1) % cnt
				self.face([rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]], prof[i][2])
		if prof[-1][0] > 1e-6 and full:
			self.face(rings[-1], prof[-2][2])

	def beam(self, a, b, w, material, d=None):
		a, b = Vector(a), Vector(b)
		z = (b - a).normalized()
		x = z.orthogonal().normalized()
		y = z.cross(x)
		m = Matrix((x, y, z)).transposed().to_4x4()
		self.obox((w, d or w, (b - a).length), T((a + b) / 2) @ m, material)

	def blob(self, r, c, material, squash=0.6, jitter=0.2, sub=1, rng=None, flat=True):
		rng = rng or random.Random(int(abs(c[0] * 7 + c[1] * 13 + c[2] * 3)) + 1)
		bm = bmesh.new()
		bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
		cv = Vector(c)
		pos = {v.index: cv + Vector((v.co.x * r * (1 + rng.uniform(-jitter, jitter)), v.co.y * r * (1 + rng.uniform(-jitter, jitter)), (max(v.co.z, -0.05) if flat else v.co.z) * r * squash * (1 + rng.uniform(-jitter, jitter)))) for v in bm.verts}
		for fa in bm.faces:
			if flat and all(vt.co.z < -0.04 for vt in fa.verts):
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
	"""Build p once and instance it turned by each angle. Torch flames are recorded in world space."""
	if not p.f:
		return []
	ob = p.build()
	obs = []
	for k, a in enumerate(angles):
		o = ob if k == 0 else ob.copy()
		if k:
			COLL.objects.link(o)
		o.matrix_world = R(a)
		obs.append(o)
		PLACED.append((o, tag))
		for c in p.fires:
			FIRES.append(R(a) @ c)
	REG.append((p.name, ob, len(angles), tag))
	return obs


def steps(a0, a1, deg=2.5):
	return max(1, round(abs(a1 - a0) / math.radians(deg)))


def band(p, a0, a1, r, z0, z1, material, uv=None, n=None):
	"""A curved strip of wall facing the centre. uv: 'stone' (32 studs a repeat round and up) or (u0, u1, v0, v1) across the strip."""
	n = n or steps(a0, a1)
	for k in range(n):
		a, b = a0 + (a1 - a0) * k / n, a0 + (a1 - a0) * (k + 1) / n
		q = None
		if uv == "stone":
			q = [(R_WALL * a / 32, z0 / 32), (R_WALL * b / 32, z0 / 32), (R_WALL * b / 32, z1 / 32), (R_WALL * a / 32, z1 / 32)]
		elif isinstance(uv, tuple) and len(uv) == 2:  # (studs a repeat round, v range)
			q = [(R_WALL * a / uv[0], uv[1][0]), (R_WALL * b / uv[0], uv[1][0]), (R_WALL * b / uv[0], uv[1][1]), (R_WALL * a / uv[0], uv[1][1])]
		elif uv:
			u0, u1, v0, v1 = uv
			ua, ub = u0 + (u1 - u0) * k / n, u0 + (u1 - u0) * (k + 1) / n
			q = [(ua, v0), (ub, v0), (ub, v1), (ua, v1)]
		p.face([pol(r, a, z0), pol(r, b, z0), pol(r, b, z1), pol(r, a, z1)], material, q)


def flat(p, a0, a1, r1, r2, z, material, n=None, uv=None):
	"""A level strip between two radii. uv: studs a repeat round (polar UVs, v 0-1 across)."""
	n = n or steps(a0, a1)
	for k in range(n):
		a, b = a0 + (a1 - a0) * k / n, a0 + (a1 - a0) * (k + 1) / n
		q = None
		if uv:
			reps = max(1, round(math.tau * (r1 + r2) / 2 / uv)) / math.tau
			q = [(reps * a, 0), (reps * a, 1), (reps * b, 1), (reps * b, 0)]
		p.face([pol(r1, a, z), pol(r2, a, z), pol(r2, b, z), pol(r1, b, z)], material, q)


def ledge(p, a0, a1, r_face, r_back, z0, z1, material, top=None, under=True, n=None):
	"""A moulding standing proud of the wall: its face, its top and its underside."""
	band(p, a0, a1, r_face, z0, z1, material, n=n)
	flat(p, a0, a1, r_face, r_back, z1, top or material, n=n)
	if under:
		flat(p, a0, a1, r_face, r_back, z0, material, n=n)


def ends(p, a, r_face, r_back, z0, z1, material):
	"""The cut end of a wall section at angle a (a reveal)."""
	p.face([pol(r_face, a, z0), pol(r_back, a, z0), pol(r_back, a, z1), pol(r_face, a, z1)], material)


# --- The wall: 24 panels of 15 degrees. Bands by height, the game's own: dado, pale band, motif, ledge, gallery, frieze, cornice ---
HALF = PANEL_A / 2
ARCH_R, ARCH_SPR, GAL_D = 2.6, 52.4, 1.5


def gallery(p, a0, a1, variant=0):
	"""The dark recess band (47.5 to 57) as a blind arcade: round arches on colonnettes in front of the dark blue recess."""
	count = round((a1 - a0) / (PANEL_A / 5))
	if count < 1:
		band(p, a0, a1, R_WALL, 47.5, 57.0, "wallStone", "stone")
		return
	cw, hw = (a1 - a0) / count, ARCH_R / R_WALL
	band(p, a0, a1, R_WALL + GAL_D, 47.5, ARCH_SPR + ARCH_R, "recess", n=count)
	for i in range(count):
		ac = a0 + (i + 0.5) * cw
		band(p, ac - cw / 2, ac - hw, R_WALL, 47.5, 57.0, "wallStone", "stone", n=1)
		band(p, ac + hw, ac + cw / 2, R_WALL, 47.5, 57.0, "wallStone", "stone", n=1)
		n = 6
		for j in range(n):
			x0, x1 = -ARCH_R + 2 * ARCH_R * j / n, -ARCH_R + 2 * ARCH_R * (j + 1) / n
			z0, z1 = ARCH_SPR + math.sqrt(max(0, ARCH_R**2 - x0**2)), ARCH_SPR + math.sqrt(max(0, ARCH_R**2 - x1**2))
			b0, b1 = ac + x0 / R_WALL, ac + x1 / R_WALL
			p.face([pol(R_WALL, b0, z0), pol(R_WALL, b1, z1), pol(R_WALL, b1, 57.0), pol(R_WALL, b0, 57.0)], "wallStone", [(R_WALL * b0 / 32, z0 / 32), (R_WALL * b1 / 32, z1 / 32), (R_WALL * b1 / 32, 57 / 32), (R_WALL * b0 / 32, 57 / 32)])
			p.face([pol(R_WALL, b0, z0), pol(R_WALL + GAL_D, b0, z0), pol(R_WALL + GAL_D, b1, z1), pol(R_WALL, b1, z1)], "ochreLo")
		for sg in (-1, 1):
			ends(p, ac + sg * hw, R_WALL, R_WALL + GAL_D, 47.5, ARCH_SPR, "ochreLo")
			c = pol(R_WALL - 0.55, ac + sg * (hw + 0.5 / R_WALL), 47.5)
			p.cyl(0.42, 4.5, c, "pale2", n=5, caps=False)
			with p.push(T(c) @ R(ac)):
				p.box((1.1, 1.1, 0.5), (0, 0, 4.75), "pale", skip=(1,))
				p.box((1.1, 1.1, 0.4), (0, 0, 0.2), "pale", skip=(1, 4))
		if G["lamp_s"] and (i + variant) % 2 == 0:  # a small lamp in every other arch (a glow, not a light)
			c = pol(R_WALL + 0.7, ac, 48.6)
			p.cyl(0.45, 0.9, c, "lampGlow", n=4, r2=0.0, caps=False)
			p.cyl(0.45, -0.5, c, "lampGlow", n=4, r2=0.0, caps=False)


def wall_bands(p, a0, a1, zmin=0.0, zmax=WALL_H, motif="motif", pa=None, variant=0, lesene=False):
	"""The standard bands over an angular interval, those that lie wholly inside zmin..zmax. pa: the panel's own angles for the motif UVs."""
	ok = lambda z0, z1: z0 >= zmin - 1e-6 and z1 <= zmax + 1e-6
	pa = pa or (a0, a1)
	if ok(0, 9.5):
		band(p, a0, a1, R_WALL - 0.8, 0.0, 9.5, "wallDark", "stone")
	if ok(9.5, 12):
		ledge(p, a0, a1, R_WALL - 1.5, R_WALL, 9.5, 11.0, "pale2", under=False)
		ledge(p, a0, a1, R_WALL - 0.9, R_WALL, 11.0, 12.0, "pale", under=False)
	if ok(12, 45):
		u0, u1 = (a0 - pa[0]) / (pa[1] - pa[0]), (a1 - pa[0]) / (pa[1] - pa[0])
		if motif == "stone":
			band(p, a0, a1, R_WALL, 12.0, 45.0, "wallStone", "stone")
		else:
			band(p, a0, a1, R_WALL, 12.0, 45.0, motif, (u0, u1, 0, 1))
		if lesene:
			for a in (a0, a1):
				sg = 1 if a == a0 else -1
				ledge(p, a, a + sg * 2.4 / R_WALL, R_WALL - 0.6, R_WALL, 12.0, 45.0, "ochre2", under=False, n=1)
				ends(p, a + sg * 2.4 / R_WALL, R_WALL - 0.6, R_WALL, 12.0, 45.0, "ochreLo")
	if ok(45, 47.5):
		ledge(p, a0, a1, R_WALL - 0.8, R_WALL, 45.0, 45.7, "pale2")
		ledge(p, a0, a1, R_WALL - 1.7, R_WALL + GAL_D, 45.7, 47.5, "pale")
		nd = round((a1 - a0) * R_WALL / 3.4)  # dentils under the ledge
		for k in range(nd):
			a = a0 + (k + 0.5) * (a1 - a0) / nd
			with p.push(R(a)):
				p.box((0.8, 1.3, 1.0), (R_WALL - 0.4, 0, 44.5), "pale2", skip=(1, 5))
	if ok(47.5, 57):
		gallery(p, a0, a1, variant)
	if ok(57, 58):
		ledge(p, a0, a1, R_WALL - 0.7, R_WALL, 57.0, 58.0, "pale2")
	if ok(58, 66):
		band(p, a0, a1, R_WALL - 0.3, 58.0, 66.0, "frieze", (8.0, (0, 1)))
	if ok(66, 70):
		ledge(p, a0, a1, R_WALL - 1.0, R_WALL, 66.0, 67.5, "pale2", under=True)
		ledge(p, a0, a1, R_WALL - 2.2, R_WALL, 67.5, WALL_H, "pale")
		nc = round((a1 - a0) * R_WALL / 7.2)  # corbels under the cornice
		for k in range(nc):
			a = a0 + (k + 0.5) * (a1 - a0) / nc
			with p.push(R(a)):
				p.box((1.6, 1.6, 1.5), (R_WALL - 0.8, 0, 65.25), "pale2", skip=(1, 5))


def crack_line(p, a, z, length, seed):
	"""A crack in the wall face: a dark zigzag of thin strips."""
	rng = random.Random(seed)
	y, zz = 0.0, z
	with p.push(R(a)):
		for _ in range(int(length / 3)):
			y2, z2 = y + rng.uniform(-2.2, 2.2), zz + rng.uniform(2.2, 3.6)
			p.beam((R_WALL - 0.05, y, zz), (R_WALL - 0.05, y2, z2), 0.12, "iron3", d=0.45)
			y, zz = y2, z2


def wall_panel(variant):
	p = P(f"WallPanel{variant}")
	wall_bands(p, -HALF, HALF, variant=variant, lesene=True)
	if variant == 1:
		crack_line(p, -0.045, 13, 24, 5)
		crack_line(p, 0.07, 58, 9, 8)
	return p


def flame(p, c, s=1.0):
	x, y, z = c
	rng = random.Random(int(x * 3 + y * 5 + z))
	for k in range(3):
		a = k * 2.1 + rng.uniform(0, 1)
		p.cyl(0.6 * s, (1.6 + 0.4 * k) * s, (x + 0.35 * s * math.cos(a), y + 0.35 * s * math.sin(a), z), "flame", n=5, r2=0.0, caps=False)
	p.cyl(0.42 * s, 1.5 * s, (x, y, z), "flameCore", n=5, r2=0.0, caps=False)


def pool_card(p, pts, material="pool"):
	p.face(pts, material, [(0, 0), (1, 0), (1, 1), (0, 1)])


def pillar():
	"""A relief pillar on the wall's face, 3.4 deep: plinth with a lit niche, fluted shaft, gold disc, torch on an iron bracket, a
	carved relief panel (the motif's stem, bar and diamond head), a stepped capital under the dome rib."""
	p = P("Pillar")
	x0 = R_WALL - 3.4
	p.box((3.4, 17.0, 1.2), (x0 + 1.7, 0, 0.6), "pale", skip=(1, 4))
	p.box((3.0, 16.0, 8.6), (x0 + 1.9, 0, 5.5), "pale2", skip=(1, 4, 5))
	p.box((3.4, 17.0, 1.2), (x0 + 1.7, 0, 10.4), "pale", skip=(1,))
	p.box((0.3, 5.0, 6.4), (x0 + 0.38, 0, 4.6), "iron3", skip=(1,))  # the niche in the plinth, glowing
	p.box((0.1, 3.8, 5.2), (x0 + 0.2, 0, 4.3), "glowDoor", skip=(1,))
	p.box((0.5, 6.2, 0.7), (x0 + 0.2, 0, 8.2), "pale", skip=(1,))
	p.box((2.6, 13.0, 45.0), (x0 + 2.1, 0, 33.5), "ochre2", skip=(1, 4, 5))
	for y in (-4.4, 0, 4.4):  # flutes in the upper shaft
		p.box((0.3, 1.5, 9.5), (x0 + 0.72, y, 50.5), "ochreLo", skip=(1,))
	for y in (-6.1, 6.1):  # edge beads
		p.box((0.5, 0.8, 45.0), (x0 + 0.62, y, 33.5), "pale2", skip=(1, 4, 5))
	with p.push(T((x0 + 0.75, 0, 16.5)) @ R(math.pi / 2, "Y")):  # the gold disc with its star
		p.cyl(4.6, 0.5, (0, 0, -0.5), "gold", n=14)
		p.cyl(3.4, 0.25, (0, 0, -0.75), "bronze", n=14)
		for k in range(4):
			with p.push(R(k * math.pi / 4)):
				p.box((5.6, 0.7, 0.2), (0, 0, -0.9), "goldHi")
		p.cyl(1.1, 0.5, (0, 0, -1.3), "goldHi", n=8)
	# the torch: an iron bracket and bowl, a flame
	p.box((2.2, 0.5, 0.5), (x0 - 0.3, 0, 24.0), "iron", skip=(1,))
	p.beam((x0 + 0.6, 0, 21.6), (x0 - 1.2, 0, 23.9), 0.4, "iron")
	p.lathe([(0.35, 0, "iron"), (1.0, 0.8, "iron"), (1.25, 1.5, "bronze"), (1.1, 1.6, "bronze")], (x0 - 1.3, 0, 24.2), n=7)
	flame(p, (x0 - 1.3, 0, 25.6), 1.25)
	p.fire((x0 - 1.3, 0, 27.0))
	pool_card(p, [(R_WALL - 0.75, -11, 14), (R_WALL - 0.75, 11, 14), (R_WALL - 0.75, 11, 44), (R_WALL - 0.75, -11, 44)])
	# the relief panel
	p.box((0.6, 9.4, 17.4), (x0 + 0.5, 0, 37.5), "pale2", skip=(1,))
	p.box((0.4, 8.2, 16.2), (x0 + 0.25, 0, 37.5), "pale", skip=(1,))
	p.box((0.5, 0.9, 9.0), (x0 - 0.05, 0, 35.0), "pale2", skip=(1,))
	p.box((0.5, 5.2, 0.9), (x0 - 0.05, 0, 36.2), "pale2", skip=(1,))
	p.box((0.5, 3.0, 0.7), (x0 - 0.05, 0, 30.6), "pale2", skip=(1,))
	with p.push(T((x0 - 0.05, 0, 42.2)) @ R(math.pi / 4, "X")):
		p.box((0.5, 3.6, 3.6), (0, 0, 0), "pale2", skip=(1,))
		p.box((0.6, 1.5, 1.5), (-0.1, 0, 0), "gold", skip=(1,))
	# the capital
	for w, d, z, h, m in ((14.0, 3.0, 56.6, 1.2, "pale"), (15.6, 3.6, 58.3, 2.2, "pale2"), (17.2, 4.0, 60.5, 2.2, "pale"), (19.0, 4.2, 63.3, 3.4, "pale2"), (20.0, 4.6, 65.6, 1.2, "pale")):
		p.box((d, w, h), (R_WALL - d / 2, 0, z), m, skip=(1,))
	for y in (-8.3, 8.3):
		p.box((0.6, 2.0, 2.0), (R_WALL - 4.3, y, 63.2), "gold", skip=(1,))
	p.box((0.5, 12.0, 0.6), (R_WALL - 3.9, 0, 59.4), "gold", skip=(1,))
	p.box((4.2, 9.0, 3.8), (R_WALL - 2.1, 0, 68.1), "ochre2", skip=(1, 4))
	return p


# --- The eight landmarks, one per 45 degrees, each on its own 15 degree panel ---
def door_frame(p):
	"""The great doors' pale frame, shared by the doors and the seal door: jambs, stepped reveal, lintel with a gold inlaid eye, sill."""
	ah = 20.6 / R_WALL
	wall_bands(p, -HALF, -ah, zmax=66.0, motif="stone")
	wall_bands(p, ah, HALF, zmax=66.0, motif="stone")
	wall_bands(p, -HALF, HALF, zmin=66.0)
	x = 162.4
	for sg in (-1, 1):
		p.box((3.6, 5.2, 59.0), (x, sg * 18.0, 29.5), "pale2", skip=(4,))
		p.box((1.2, 6.0, 2.4), (x - 1.4, sg * 18.0, 1.2), "pale", skip=(4,))
		p.box((0.5, 1.2, 50.0), (x - 1.95, sg * 18.0, 29.0), "pale", skip=(4,))
		p.box((4.6, 1.0, 59.0), (x + 2.6, sg * 15.2, 29.5), "pale", skip=(4, 5))
		p.box((1.4, 5.6, 2.0), (x - 1.2, sg * 18.0, 57.0), "pale", skip=())
	p.box((4.2, 42.0, 6.4), (x - 0.2, 0, 62.2), "pale", skip=())
	p.box((0.6, 43.0, 1.0), (x - 2.3, 0, 65.4), "pale2")
	p.box((4.6, 30.0, 0.8), (x + 2.6, 0, 58.6), "pale2", skip=(5,))
	with p.push(T((x - 2.4, 0, 62.2))):  # the eye, inlaid in gold
		with p.push(R(math.pi / 4, "X")):
			p.box((0.3, 2.6, 2.6), (0, 0, 0), "gold", skip=(1,))
		for sg in (-1, 1):
			p.box((0.3, 9.0, 0.5), (0, sg * 7.5, 0), "gold", skip=(1,))
			with p.push(T((0, sg * 14.5, 0)) @ R(math.pi / 4, "X")):
				p.box((0.3, 1.5, 1.5), (0, 0, 0), "gold", skip=(1,))
	p.box((3.0, 31.0, 0.9), (161.9, 0, 0.45), "pale2", skip=(4,))
	for sg in (-1, 1):  # two iron lamp standards before the jambs (flames only: no light)
		c = (161.5, sg * 18.0, 0)
		p.lathe([(1.2, 0, "iron"), (0.5, 1.4, "iron"), (0.35, 2.2, "iron"), (0.35, 21.0, "iron"), (0.9, 21.6, "bronze"), (1.5, 22.8, "bronze"), (1.3, 23.0, "bronze")], c, n=6)
		flame(p, (c[0], c[1], 22.9), 1.2)


def great_doors():
	"""90 degrees: two dark iron leaves with sunk panels and bronze straps, ring handles, set 4 studs back in the frame."""
	p = P("GreatDoors")
	door_frame(p)
	x = 166.2
	for sg in (-1, 1):
		y0, y1 = (0.0, sg * 14.8)
		p.face([(x, y0, 0), (x, y1, 0), (x, y1, 59), (x, y0, 59)], "door", [(0, 0), (1, 0), (1, 1), (0, 1)])
		for k in range(8):  # ring handle
			a, b = k / 8 * math.tau, (k + 1) / 8 * math.tau
			p.beam((x - 0.4, sg * 3.6 + 1.7 * math.cos(a), 25 + 1.7 * math.sin(a)), (x - 0.4, sg * 3.6 + 1.7 * math.cos(b), 25 + 1.7 * math.sin(b)), 0.4, "bronze")
		p.box((0.6, 1.2, 1.2), (x - 0.3, sg * 3.6, 27.0), "gold")
	p.box((0.7, 0.6, 59.0), (x - 0.3, 0, 29.5), "iron3", skip=(4,))
	return p


def seal_door():
	"""270 degrees, behind her back as the camera sees her from the great doors: the same frame closed by a dark slab and a great
	bronze disc with rings, a star and the motif's eye, held by four chains."""
	p = P("SealDoor")
	door_frame(p)
	x = 166.2
	p.face([(x, -14.8, 0), (x, 14.8, 0), (x, 14.8, 59), (x, -14.8, 59)], "alcove")
	n, cz, rr = 28, 30.0, 14.4
	pts = [(x - 0.9, rr * math.cos(k / n * math.tau), cz + rr * math.sin(k / n * math.tau)) for k in range(n)]
	p.face(pts, "seal", [(0.5 + 0.5 * math.cos(k / n * math.tau), 0.5 + 0.5 * math.sin(k / n * math.tau)) for k in range(n)])
	for k in range(n):
		a, b = k / n * math.tau, (k + 1) / n * math.tau
		p.face([pts[k], pts[(k + 1) % n], (x, rr * math.cos(b), cz + rr * math.sin(b)), (x, rr * math.cos(a), cz + rr * math.sin(a))], "bronze")
	for sy in (-1, 1):
		for sz in (-1, 1):
			a, b = Vector((x - 0.6, sy * 10.4, cz + sz * 10.4)), Vector((x - 0.4, sy * 14.4, cz + sz * 22.0))
			for k in range(6):
				q0, q1 = a.lerp(b, k / 6), a.lerp(b, (k + 1) / 6)
				p.beam(q0, q1, 0.7 if k % 2 == 0 else 0.3, "iron", d=0.3 if k % 2 == 0 else 0.7)
	return p


def robed_figure(p, c, kind):
	"""A hooded stone figure about 29 studs tall, facing the centre: our own generic statue. kind 0 holds a tall staff, 1 an orb."""
	with p.push(T(c) @ S(1.25)):
		p.lathe([(4.4, 0, "statueLo"), (4.0, 1.0, "statue"), (3.2, 8.0, "statue"), (2.7, 14.5, "statue"), (3.3, 17.0, "statue"), (2.6, 18.4, "statue"), (1.2, 19.4, "statue"), (1.1, 20.2, "statue")], (0, 0, 0), n=8)
		for k in range(8):  # folds
			a = (k + 0.5) / 8 * math.tau
			p.beam((3.9 * math.cos(a), 3.9 * math.sin(a), 0.6), (2.75 * math.cos(a), 2.75 * math.sin(a), 14.0), 0.5, "statueLo")
		p.blob(2.5, (0.2, 0, 22.0), "statue", squash=1.1, jitter=0.06, sub=1, flat=False)
		p.box((0.8, 2.2, 2.6), (-2.0, 0, 21.6), "statueLo")
		p.lathe([(2.9, 15.6, "statueLo"), (3.6, 17.2, "statueLo"), (2.9, 18.6, "statueLo")], (0, 0, 0), n=8)
		if kind == 0:
			for sg in (-1, 1):
				p.beam((0, sg * 2.9, 17.0), (-2.6, sg * 1.2, 13.4), 1.3, "statue")
			p.beam((-3.2, 0, 0), (-3.2, 0, 26.0), 0.6, "statueLo")
			with p.push(T((-3.2, 0, 27.6)) @ R(math.pi / 4, "X")):
				p.box((0.7, 3.0, 3.0), (0, 0, 0), "gold")
				p.box((0.9, 1.3, 1.3), (0, 0, 0), "lampGlow")
		else:
			for sg in (-1, 1):
				p.beam((0, sg * 2.9, 17.0), (-3.0, sg * 1.3, 13.0), 1.3, "statue")
			p.lathe([(0.4, 11.4, "gold"), (1.9, 12.4, "gold"), (2.0, 12.9, "gold")], (-3.3, 0, 0), n=8)
			p.blob(1.5, (-3.3, 0, 14.2), "lampGlow", squash=1.0, jitter=0.0, sub=1, flat=False)


def alcove(kind):
	"""0 and 180 degrees: a round-headed alcove 24 wide and 43 high, sunk into the wall, with a hooded stone figure on a plinth,
	lit from behind by a soft glow (baked light)."""
	p = P(f"Alcove{kind}")
	hw, spr = 12.0, 31.0
	ah = hw / R_WALL
	wall_bands(p, -HALF, -ah, zmax=45.0, motif="motifPlain", pa=(-HALF, HALF))
	wall_bands(p, ah, HALF, zmax=45.0, motif="motifPlain", pa=(-HALF, HALF))
	wall_bands(p, -HALF, HALF, zmin=45.0)
	n = 10
	for j in range(n):  # the spandrels over the arch
		x0, x1 = -hw + 2 * hw * j / n, -hw + 2 * hw * (j + 1) / n
		z0, z1 = spr + math.sqrt(max(0, hw**2 - x0**2)), spr + math.sqrt(max(0, hw**2 - x1**2))
		b0, b1 = x0 / R_WALL, x1 / R_WALL
		p.face([pol(R_WALL, b0, z0), pol(R_WALL, b1, z1), pol(R_WALL, b1, 45.0), pol(R_WALL, b0, 45.0)], "wallStone", [(R_WALL * b0 / 32, z0 / 32), (R_WALL * b1 / 32, z1 / 32), (R_WALL * b1 / 32, 45 / 32), (R_WALL * b0 / 32, 45 / 32)])
		t0, t1 = math.pi * (1 - j / n), math.pi * (1 - (j + 1) / n)  # the pale archivolt
		p.beam((R_WALL - 0.7, (hw + 0.9) * math.cos(t0), spr + (hw + 0.9) * math.sin(t0)), (R_WALL - 0.7, (hw + 0.9) * math.cos(t1), spr + (hw + 0.9) * math.sin(t1)), 1.9, "pale", d=1.6)
	for sg in (-1, 1):
		p.box((1.6, 2.2, spr), (R_WALL - 0.7, sg * (hw + 0.9), spr / 2), "pale2", skip=(4,))
		p.box((2.0, 2.8, 1.6), (R_WALL - 0.8, sg * (hw + 0.9), spr - 0.8), "pale")
	with p.push(T((0, 0, spr + hw + 1.6)) @ R(math.pi / 4, "X")):
		p.box((1.8, 2.6, 2.6), (R_WALL - 0.8, 0, 0), "gold")
	prof = [(hw, 0.0, "alcove"), (hw, spr, "alcove")] + [(hw * math.cos(t), spr + hw * math.sin(t), "alcove") for t in np.linspace(0.3, math.pi / 2, 5)]
	p.lathe(prof, (R_WALL - 0.2, 0, 0), n=10, a0=-math.pi / 2, a1=math.pi / 2)
	p.lathe([(8.6, 0, "pale2"), (8.6, 1.0, "pale"), (7.6, 1.2, "pale2"), (7.6, 6.0, "pale"), (8.2, 6.2, "pale"), (8.2, 7.0, "pale")], (R_WALL - 0.3, 0, 0), n=10, a0=-math.pi / 2, a1=math.pi / 2)
	p.face([(R_WALL - 0.3 + 8.2 * math.cos(t), 8.2 * math.sin(t), 7.0) for t in np.linspace(-math.pi / 2, math.pi / 2, 11)], "pale2")
	p.box((0.6, 17.0, 7.0), (R_WALL - 0.4, 0, 3.5), "pale2", skip=(1, 4))
	robed_figure(p, (R_WALL + 3.6, 0, 7.0), kind)
	pool_card(p, [(R_WALL + 9.0, -14, 2), (R_WALL + 9.0, 14, 2), (R_WALL + 9.0, 14, 46), (R_WALL + 9.0, -14, 46)], "pool")
	for sg in (-1, 1):  # two bowls of flame on the plinth's corners (flames only)
		p.lathe([(0.5, 7.0, "bronze"), (1.2, 7.8, "bronze"), (1.1, 8.0, "bronze")], (R_WALL + 0.6, sg * 6.2, 0), n=6)
		flame(p, (R_WALL + 0.6, sg * 6.2, 7.9), 0.9)
	return p


def tree(p, c, blossom):
	"""The tree outside the breach: a leaning trunk, three boughs, faceted crowns."""
	x, y, z = c
	rng = random.Random(4)
	p.beam((x, y, z), (x - 2, y + 1.5, z + 26), 3.4, "bark")
	p.beam((x - 2, y + 1.5, z + 26), (x - 5, y + 3, z + 40), 2.4, "bark")
	for dx, dy, dz in ((-13, -9, 15), (5, 10, 17), (-10, 9, 11), (6, -11, 14)):
		p.beam((x - 2.5, y + 2, z + 28), (x + dx, y + dy, z + 28 + dz), 1.4, "bark")
		p.blob(rng.uniform(8, 11), (x + dx, y + dy, z + 30 + dz), "blossom" if blossom else "leaf", squash=0.7, jitter=0.25, sub=1, flat=False, rng=rng)
	p.blob(12, (x - 5, y + 3, z + 46), "petal" if blossom else "leaf2", squash=0.7, jitter=0.25, sub=1, flat=False, rng=rng)
	p.beam((x - 3, y, z + 22), (R_WALL - 2.6, y - 4, 38), 1.0, "bark")  # one bough reaches in through the breach
	p.blob(2.6, (R_WALL - 2.8, y - 4, 39.5), "blossom" if blossom else "leaf", squash=0.8, jitter=0.2, sub=1, flat=False, rng=rng)


BREACH_HW = 15.0  # half width of the breach, studs


def breach():
	"""45 degrees: the wall broken open above 14 to 33 studs, through the cornice into the dome: the sky, a tree outside with one
	bough reaching in, vines on the torn edges, the fallen blocks heaped on the stands (nothing over 4 studs inside radius 160.5)."""
	p = P("Breach")
	ah = BREACH_HW / R_WALL
	wall_bands(p, -HALF, -ah, motif="motifPlain", pa=(-HALF, HALF))
	wall_bands(p, ah, HALF, motif="motifPlain", pa=(-HALF, HALF))
	wall_bands(p, -ah, ah, zmax=12.0)
	rng = random.Random(9)
	tops = [41, 30, 22, 17, 14, 15, 19, 26, 33, 43]
	cw = 2 * ah / len(tops)
	for k, zt in enumerate(tops):
		a0, a1 = -ah + k * cw, -ah + (k + 1) * cw
		band(p, a0, a1, R_WALL, 12.0, zt, "wallStone", "stone", n=1)
		flat(p, a0, a1, R_WALL, R_WALL + 4, zt, "stoneTop", n=1)
		nxt = tops[k + 1] if k + 1 < len(tops) else 70
		prev = tops[k - 1] if k else 70
		if nxt < zt:
			ends(p, a1, R_WALL, R_WALL + 4, nxt, zt, "ochreLo")
		if prev < zt:
			ends(p, a0, R_WALL, R_WALL + 4, prev, zt, "ochreLo")
		if rng.random() < 0.6:
			with p.push(R((a0 + a1) / 2)):
				p.obox((3.2, 2.6, 1.8), T((R_WALL + 1.6, rng.uniform(-0.5, 0.5), zt + 0.9)) @ R(rng.uniform(-0.3, 0.3)), "stone")
	for sg in (-1, 1):  # the torn edges of the full-height wall, and vines on them
		ends(p, sg * ah, R_WALL, R_WALL + 4, tops[0 if sg < 0 else -1], WALL_H, "ochreLo")
		for k in range(5):
			a = sg * (ah + (0.6 + 1.5 * k) / R_WALL)
			ln = rng.uniform(8, 26)
			with p.push(R(a)):
				p.box((0.25, 0.9, ln), (R_WALL - 0.2, 0, 66 - ln / 2 - k * 1.2), "leaf" if k % 2 else "leaf2", skip=(1,))
	# the heap: big blocks in the gap behind the wall's stump, low ones spilled down the stands
	for k in range(22):
		r = rng.uniform(146.5, 159.0)
		a = rng.uniform(-ah * 1.15, ah * 1.15)
		tier = min(STAND_TIERS, int((r - R_WALK) / ((R_WALL - R_WALK) / STAND_TIERS)) + 1) * STAND_RISE
		s = min(rng.uniform(1.6, 4.2), (sight(r - 2.5) - tier) / 0.8)
		if s < 0.5:
			continue
		with p.push(R(a)):
			m = T((r, 0, tier + s * 0.33)) @ R(rng.uniform(0, 3)) @ R(rng.uniform(-0.2, 0.2), "X")
			p.obox((s * rng.uniform(1.0, 1.5), s * rng.uniform(0.8, 1.2), s * 0.66), m, rng.choice(["stone", "stone", "ochre2", "pale2"]))
	for k in range(16):
		with p.push(R(rng.uniform(-ah * 0.85, ah * 0.85))):
			s = rng.uniform(4.0, 7.5)
			p.obox((s, s * 1.2, s * 0.7), T((rng.uniform(166.5, 172.0), 0, rng.uniform(2.0, 17.0))) @ R(rng.uniform(0, 3)) @ R(rng.uniform(-0.4, 0.4), "Y"), rng.choice(["stone", "ochre2", "stoneDark"]))
	tree(p, (R_WALL + 17, 3, 6), G["flowers"])
	return p


def windows():
	"""135 degrees: three tall lancets of leaded glass lit from outside, pale sills and reveals, a baked pool of their light on the stands."""
	p = P("Windows")
	wall_bands(p, -HALF, HALF, zmax=12.0)
	wall_bands(p, -HALF, HALF, zmin=45.0)
	hw, sill, spr, rad = 3.0, 15.0, 36.0, 7.7
	arch = lambda x: spr + math.sqrt(max(0.0, rad**2 - (abs(x) + rad - hw) ** 2))
	cs = (-10.5, 0.0, 10.5)
	edges = [-HALF * R_WALL] + [v for c in cs for v in (c - hw, c + hw)] + [HALF * R_WALL]
	for k in range(0, len(edges), 2):  # the piers
		band(p, edges[k] / R_WALL, edges[k + 1] / R_WALL, R_WALL, 12.0, 45.0, "wallStone", "stone")
	for c in cs:
		a0, a1 = (c - hw) / R_WALL, (c + hw) / R_WALL
		band(p, a0, a1, R_WALL, 12.0, sill, "wallStone", "stone", n=1)
		ledge(p, a0 - 0.5 / R_WALL, a1 + 0.5 / R_WALL, R_WALL - 0.8, R_WALL + 1.6, sill - 0.9, sill, "pale", n=1)
		n = 6
		for j in range(n):
			x0, x1 = -hw + 2 * hw * j / n, -hw + 2 * hw * (j + 1) / n
			b0, b1 = (c + x0) / R_WALL, (c + x1) / R_WALL
			p.face([pol(R_WALL, b0, arch(x0)), pol(R_WALL, b1, arch(x1)), pol(R_WALL, b1, 45.0), pol(R_WALL, b0, 45.0)], "wallStone", [(R_WALL * b0 / 32, arch(x0) / 32), (R_WALL * b1 / 32, arch(x1) / 32), (R_WALL * b1 / 32, 45 / 32), (R_WALL * b0 / 32, 45 / 32)])
			p.face([pol(R_WALL, b0, arch(x0)), pol(R_WALL + 1.6, b0, arch(x0)), pol(R_WALL + 1.6, b1, arch(x1)), pol(R_WALL, b1, arch(x1))], "pale2")
			with p.push(R(c / R_WALL)):  # the hood mould
				p.beam((R_WALL - 0.35, x0 * 1.16, arch(x0) + 0.9), (R_WALL - 0.35, x1 * 1.16, arch(x1) + 0.9), 0.8, "pale", d=0.7)
		for a in (a0, a1):
			ends(p, a, R_WALL, R_WALL + 1.6, sill, spr, "pale2")
		band(p, a0, a1, R_WALL + 1.6, sill, arch(0), "glass", (0, 1, 0, 1), n=1)
	tw = (R_WALL - R_WALK) / STAND_TIERS
	for t in range(STAND_TIERS):  # the baked pool of their light, one card on each stand top
		r0, r1, z = R_WALK + t * tw + 0.72, R_WALK + (t + 1) * tw, STAND_RISE * (t + 1) + 0.05
		u = lambda r: 0.5 + 0.5 * (R_WALL - r) / (R_WALL - R_WALK)
		p.face([(r1, -19, z), (r1, 19, z), (r0, 19, z), (r0, -19, z)], "poolCool" if G["glass"] == "moon" else "pool", [(u(r1), 0), (u(r1), 1), (u(r0), 1), (u(r0), 0)])
	return p


def banner():
	"""225 degrees: a great tapestry of violet cloth with the motif in pale thread, hung from a bronze pole under the ledge."""
	p = P("Banner")
	wall_bands(p, -HALF, HALF, motif="motifPlain", lesene=True)
	x = R_WALL - 1.3
	p.beam((x, -13.5, 44.0), (x, 13.5, 44.0), 0.7, "bronze")
	for sg in (-1, 1):
		with p.push(T((x, sg * 14.0, 44.0)) @ R(math.pi / 4, "X")):
			p.box((1.2, 1.5, 1.5), (0, 0, 0), "gold")
		p.box((1.3, 0.6, 0.6), (R_WALL - 0.65, sg * 11.0, 44.0), "iron")
	n = 8
	ys = [-11 + 22 * k / n for k in range(n + 1)]
	zb = [13.0 + 5.0 * (1 - abs(y) / 11) for y in ys]  # a swallow-tail foot
	for k in range(n):
		xa, xb = x + 0.35 * (-1) ** k, x + 0.35 * (-1) ** (k + 1)
		p.face([(xa, ys[k], zb[k]), (xb, ys[k + 1], zb[k + 1]), (xb, ys[k + 1], 44.0), (xa, ys[k], 44.0)], "banner", [(k / n, (zb[k] - 8) / 36), ((k + 1) / n, (zb[k + 1] - 8) / 36), ((k + 1) / n, 1), (k / n, 1)])
	for y in (-11, 11):
		p.cyl(0.35, -2.4, (x, y, 13.0), "gold", n=4, r2=0.0, caps=False)
	return p


def dial():
	"""315 degrees: a great bronze star dial on the wall: an engraved plate, a gold rim, two tilted rings, a pointer and a gem."""
	p = P("StarDial")
	wall_bands(p, -HALF, HALF, motif="motifPlain", lesene=True)
	x, cz, rr, n = R_WALL - 0.5, 28.5, 14.2, 28
	pts = [(x, rr * math.cos(k / n * math.tau), cz + rr * math.sin(k / n * math.tau)) for k in range(n)]
	p.face(pts, "dial", [(0.5 + 0.5 * math.cos(k / n * math.tau), 0.5 + 0.5 * math.sin(k / n * math.tau)) for k in range(n)])
	for k in range(n):
		a, b = k / n * math.tau, (k + 1) / n * math.tau
		p.beam((x - 0.3, (rr + 0.5) * math.cos(a), cz + (rr + 0.5) * math.sin(a)), (x - 0.3, (rr + 0.5) * math.cos(b), cz + (rr + 0.5) * math.sin(b)), 1.3, "gold", d=1.0)
	for tilt, sq, m in ((0.5, 0.55, "bronze"), (-0.9, 0.4, "goldHi")):
		for k in range(20):
			a, b = k / 20 * math.tau, (k + 1) / 20 * math.tau
			q = lambda t: (x - 1.3, 11.5 * (math.cos(t) * math.cos(tilt) - sq * math.sin(t) * math.sin(tilt)), cz + 11.5 * (math.cos(t) * math.sin(tilt) + sq * math.sin(t) * math.cos(tilt)))
			p.beam(q(a), q(b), 0.5, m)
	p.beam((x - 1.6, 0, cz), (x - 1.6, 7.5, cz + 9.5), 0.5, "goldHi")
	p.beam((x - 1.6, 0, cz), (x - 1.6, -4.5, cz - 5.5), 0.5, "goldHi")
	with p.push(T((x - 1.2, 0, cz)) @ R(math.pi / 4, "X")):
		p.box((1.6, 2.4, 2.4), (0, 0, 0), "gold")
		p.box((1.9, 1.3, 1.3), (0, 0, 0), "lampGlow")
	for sg in (-1, 1):
		p.box((1.0, 1.0, 5.0), (R_WALL - 0.5, sg * 9.0, cz - rr - 1.5), "iron", skip=(1,))
	return p


# --- The dome ---
def dome():
	"""The broken dome: two dark steps over the cornice, a shell of slate coffers with a faded star map, 8 ribs over the pillars and 8
	lighter ones between, two ring ribs and a pale ring round the open top. Panels are broken away near the top (her entrance) and
	over the breach. Returns the shell, the ribs and the hangings."""
	gap = BREACH_HW / R_WALL + 0.012
	in_gap = lambda a: abs((a - BREACH_A + math.pi) % math.tau - math.pi) < gap
	steps_p = P("DomeSteps")
	n = 96
	for k in range(n):
		a0, a1 = k / n * math.tau, (k + 1) / n * math.tau
		if in_gap((a0 + a1) / 2):
			continue
		band(steps_p, a0, a1, 157.0, WALL_H, 77.0, "dome2", n=1)
		flat(steps_p, a0, a1, 157.0, R_WALL - 2.2, WALL_H, "domeDark", n=1)
		band(steps_p, a0, a1, 156.8, 75.6, 76.6, "rib", n=1)
		band(steps_p, a0, a1, 150.0, 77.0, DOME_BASE, "domeDark", n=1)
		flat(steps_p, a0, a1, 150.0, 157.0, 77.0, "dome2", n=1)
		flat(steps_p, a0, a1, DOME_R - 2.5, 150.0, DOME_BASE, "domeDark", n=1)
	shell = P("DomeShell")
	NA, rows = 48, 6
	rng = random.Random(11)
	gone = {}
	An, En = np.meshgrid((np.arange(NA) + 0.5) / NA, (np.arange(rows) + 0.5) / rows)
	hv = vnoise(An, En * 0.999, 12, 4, 23)
	for j in range(rows):
		for i in range(NA):
			a = (i + 0.5) / NA * math.tau
			thr = G["hole"][0] if j >= 4 else G["hole"][1] if j >= 2 else 9
			gone[i, j] = hv[j, i] > thr or (in_gap(a) and j <= 1) or (abs((a - BREACH_A + math.pi) % math.tau - math.pi) < gap * 0.5 and j == 2)
	for _ in range(2):  # no panel is left hanging alone: one with fewer than 2 standing neighbours falls too
		for j in range(2, rows):
			for i in range(NA):
				nb = [gone[(i - 1) % NA, j], gone[(i + 1) % NA, j], gone[i, j - 1], gone.get((i, j + 1), False)]
				if not gone[i, j] and (sum(1 for g in nb if not g) < 2 or gone[i, j - 1]):
					gone[i, j] = True
	for j in range(rows):
		e0, e1 = OCULUS_EL * j / rows, OCULUS_EL * (j + 1) / rows
		for i in range(NA):
			a0, a1 = i / NA * math.tau, (i + 1) / NA * math.tau
			u0, u1 = (i % 6) / 6, (i % 6 + 1) / 6
			q = [dome_pt(a0, e0), dome_pt(a1, e0), dome_pt(a1, e1), dome_pt(a0, e1)]
			uv = [(u0, j / rows), (u1, j / rows), (u1, (j + 1) / rows), (u0, (j + 1) / rows)]
			if not gone[i, j]:
				shell.face(q, "dome", uv)
			elif j > 0 and not gone[i, j - 1] and rng.random() < 0.32:  # a shard left standing on the row below
				t, f = rng.uniform(0.2, 0.8), rng.uniform(0.3, 0.9)
				tip = q[0].lerp(q[1], t).lerp(q[3].lerp(q[2], t), f)
				shell.face([q[0], q[1], tip], "dome", [uv[0], uv[1], (u0 + (u1 - u0) * t, (j + f) / rows)])
			elif not gone[(i + 1) % NA, j] and rng.random() < 0.3:
				t = rng.uniform(0.3, 0.8)
				shell.face([q[1], q[2], q[1].lerp(q[0], t).lerp(q[2].lerp(q[3], t), 0.5)], "dome", [uv[1], uv[2], (u1 - (u1 - u0) * t, (j + 0.5) / rows)])
	ribs = P("DomeRibs")
	for k, a in enumerate(PILLAR_AS):
		top = 6 if k == 5 else 9  # one rib has lost its upper third
		for s in range(top):
			e0, e1 = OCULUS_EL * s / 9, OCULUS_EL * (s + 1) / 9
			ribs.beam(dome_pt(a, e0, 1.7), dome_pt(a, e1, 1.7), 4.4, "rib", d=3.4)
			ribs.beam(dome_pt(a, e0, 3.6), dome_pt(a, e1, 3.6), 1.2, "gold" if s >= 3 else "ochreLo", d=0.5)
	for k in range(8):
		a = math.radians(45 * k)
		if in_gap(a):
			continue
		for s in range(6):
			e0, e1 = math.radians(45) * s / 6, math.radians(45) * (s + 1) / 6
			ribs.beam(dome_pt(a, e0, 1.0), dome_pt(a, e1, 1.0), 2.2, "rib", d=2.0)
	for el, w in ((math.radians(22.5), 2.2), (math.radians(45), 2.6)):
		for i in range(NA):
			a0, a1 = i / NA * math.tau, (i + 1) / NA * math.tau
			if in_gap((a0 + a1) / 2) and el < 0.5:
				continue
			ribs.beam(dome_pt(a0, el, 1.0), dome_pt(a1, el, 1.0), w, "rib", d=2.0)
	ring = P("OculusRing")
	lost = range(25, 30)  # the ring is broken on one side
	for i in range(NA):
		if i in lost:
			continue
		a0, a1 = i / NA * math.tau, (i + 1) / NA * math.tau
		ring.beam(dome_pt(a0, OCULUS_EL, 1.6), dome_pt(a1, OCULUS_EL, 1.6), 5.0, "pale2", d=4.4)
		ring.beam(dome_pt(a0, OCULUS_EL, 4.0) - Vector((0, 0, 0.4)), dome_pt(a1, OCULUS_EL, 4.0) - Vector((0, 0, 0.4)), 1.6, "gold", d=0.8)
		if i % 6 == 3:
			c = dome_pt((a0 + a1) / 2, OCULUS_EL, 4.4)
			ring.box((2.6, 2.6, 2.6), (c.x, c.y, c.z - 1.6), "goldHi")
	vines = P("DomeVines")
	rng = random.Random(21)
	for k in range(26 if G["flowers"] else 12):
		i = rng.randrange(NA)
		if i in lost:
			continue
		a = (i + rng.random()) / NA * math.tau
		ln = rng.uniform(6, 24)
		c = dome_pt(a, OCULUS_EL, 3.0)
		with vines.push(T((c.x, c.y, c.z - 2.6 - ln / 2)) @ R(a)):
			vines.box((0.3, rng.uniform(0.7, 1.3), ln), (0, 0, 0), "leaf" if k % 2 else "leaf2")
			if G["flowers"]:
				for _ in range(3):
					vines.box((0.6, 0.6, 0.6), (rng.uniform(-0.3, 0.3), rng.uniform(-0.6, 0.6), rng.uniform(-ln / 2, ln / 2)), "petal")
	return steps_p, shell, ribs, ring, vines


# --- Floor, stands, props ---
def floor():
	p = P("Floor")
	n = 96
	for k in range(LANES):  # the game's two lane tones: even lanes the darker
		flat(p, 0, math.tau, R_IN + k * LANE_W, R_IN + (k + 1) * LANE_W, 0.0, "laneB" if k % 2 else "laneA", n=n, uv=16.0)
	for k in range(LANES + 1):
		r = R_IN + k * LANE_W - (0.3 if k else -0.3)
		flat(p, 0, math.tau, r - 0.3, r + 0.3, 0.1, "laneLine", n=n)
	band(p, 0, math.tau, R_OUT, 0.0, 0.5, "kerb", n=n)
	flat(p, 0, math.tau, R_OUT, R_KERB, 0.5, "kerb", n=n)
	flat(p, 0, math.tau, R_KERB, R_WALK, 0.5, "walkRing", n=n, uv=32.0)
	flat(p, 0, math.tau, CENTRE_R, 64.0, 0.0, "checker", n=n, uv=16.0)
	flat(p, 0, math.tau, 64.0, R_IN - 0.6, 0.0, "walk", n=n)
	flat(p, 0, math.tau, 63.6, 64.4, 0.06, "laneLine", n=n)
	m = 48
	p.face([pol(CENTRE_R, k / m * math.tau, 0.0) for k in range(m)], "circle", [(0.5 + 0.5 * math.cos(k / m * math.tau), 0.5 + 0.5 * math.sin(k / m * math.tau)) for k in range(m)])
	return p


def stands():
	p = P("Stands")
	n = 96
	tw = (R_WALL - R_WALK) / STAND_TIERS
	for t in range(STAND_TIERS):
		r0, z0, z1 = R_WALK + t * tw, 0.5 if t == 0 else STAND_RISE * t, STAND_RISE * (t + 1)
		band(p, 0, math.tau, r0, z0, z1, "stoneDark" if t % 2 else "stone", n=n)
		flat(p, 0, math.tau, r0, r0 + 0.7, z1, "kerb", n=n)
		flat(p, 0, math.tau, r0 + 0.7, r0 + tw, z1, "standRing", n=n, uv=32.0)
	return p


def aisle():
	p = P("Aisle")
	tw = (R_WALL - R_WALK) / STAND_TIERS
	for t in range(STAND_TIERS):
		r0 = R_WALK + t * tw
		p.box((1.5, 6.0, STAND_RISE / 2 + (0.25 if t == 0 else 0)), (r0 - 0.75, 0, (0.5 if t == 0 else STAND_RISE * t) + STAND_RISE / 4 - (0.12 if t == 0 else 0)), "pale2", skip=(4,))
		p.box((0.3, 7.0, 0.5), (r0 + 0.5, 0, STAND_RISE * (t + 1) + 0.1), "bronze")
	return p


def balustrade():
	"""A dwarf balustrade between the walkway and the first stand, one 22.5 degree run with a gap for the aisle. Its top is 2.4
	over the deck, under the lane-7 sight line, so it never hides the outer lane from the player running on it."""
	p = P("Balustrade")
	a0, a1 = 4.2 / R_WALK, math.radians(22.5) - 4.2 / R_WALK
	r = R_WALK - 0.9
	ledge(p, a0, a1, r - 0.55, r + 0.55, 0.5, 0.9, "pale2", under=False)
	band(p, a0, a1, r + 0.55, 0.5, 0.9, "pale2")
	ledge(p, a0, a1, r - 0.6, r + 0.6, 2.0, 2.4, "pale")
	band(p, a0, a1, r + 0.6, 2.0, 2.4, "pale")
	n = 15
	for k in range(n + 1):
		a = a0 + (a1 - a0) * k / n
		c = pol(r, a, 0.9)
		if k in (0, n):
			with p.push(T(c) @ R(a)):
				p.box((1.5, 1.5, 1.5), (0, 0, 0.35), "pale2", skip=(4,))
				p.box((1.8, 1.8, 0.4), (0, 0, 1.4), "pale", skip=(4,))
		else:
			p.lathe([(0.3, 0, "pale"), (0.46, 0.35, "pale"), (0.22, 0.8, "pale"), (0.3, 1.1, "pale")], (c.x, c.y, c.z), n=4, a0=a, a1=a + math.tau)
	return p


def votives(kind):
	"""A cluster on the first stand, 2.6 studs high at most: candles (A) or pale glowing lilies (B). Glows only, no lights."""
	p = P("Votives")
	rng = random.Random(3)
	for k in range(9):
		x, y, h = R_WALK + rng.uniform(2.2, 6.4), rng.uniform(-4.5, 4.5), rng.uniform(0.4, 1.0)
		if kind == "candle":
			p.box((0.4, 0.4, h), (x, y, STAND_RISE + h / 2), "candle", skip=(4,))
			p.cyl(0.2, 0.6, (x, y, STAND_RISE + h + 0.05), "candleFlame", n=4, r2=0.0, caps=False)
		else:
			p.box((0.12, 0.12, h), (x, y, STAND_RISE + h / 2), "leaf", skip=(4, 5))
			p.cyl(0.42, 0.5, (x, y, STAND_RISE + h), "candleFlame", n=5, r2=0.12, caps=False)
			p.cyl(0.42, -0.25, (x, y, STAND_RISE + h), "petal", n=5, r2=0.0, caps=False)
	pool_card(p, [(R_WALK - 5, -8, 0.56), (R_WALK + 0.69, -8, 0.56), (R_WALK + 0.69, 8, 0.56), (R_WALK - 5, 8, 0.56)], "poolSmall")
	pool_card(p, [(R_WALK + 0.71, -8, STAND_RISE + 0.06), (R_WALK + 8.5, -8, STAND_RISE + 0.06), (R_WALK + 8.5, 8, STAND_RISE + 0.06), (R_WALK + 0.71, 8, STAND_RISE + 0.06)], "poolSmall")
	return p


def drums():
	"""Two fallen column drums and a broken bench slab on the first two stands, 3.9 studs high at most."""
	p = P("Drums")
	p.cyl(0.95, 3.2, (0, 0, 0), "pale2", n=8, mtx=T((R_WALK + 4.2, -2.5, STAND_RISE + 0.95)) @ R(0.5) @ R(math.pi / 2, "Y"))
	p.cyl(1.0, 1.2, (R_WALK + 5.2, 3.2, STAND_RISE), "pale", n=8)
	p.cyl(1.15, 0.3, (R_WALK + 5.2, 3.2, STAND_RISE + 1.2), "pale2", n=8)
	p.obox((3.6, 1.5, 0.6), T((R_WALK + 2.6, 6.5, STAND_RISE + 0.4)) @ R(0.3) @ R(0.08, "X"), "ochre2")
	p.box((1.0, 1.4, 0.9), (R_WALK + 5.6, -5.6, STAND_RISE + 0.45), "stone")
	return p


def rubble_pile(seed):
	"""Fallen blocks at the wall foot: tall only outside radius 161.6, low ones down the stands."""
	p = P(f"Rubble{seed}")
	rng = random.Random(seed)
	for k in range(13):
		r = rng.uniform(146.0, 163.3)
		tier = min(STAND_TIERS, int((r - R_WALK) / ((R_WALL - R_WALK) / STAND_TIERS)) + 1) * STAND_RISE
		r = min(r, 159.0)
		s = min(rng.uniform(1.4, 3.6), (sight(r - 2.5) - tier) / 0.8)
		if s < 0.5:
			continue
		with p.push(R(rng.uniform(-0.05, 0.05))):
			p.obox((s * rng.uniform(1.0, 1.5), s * rng.uniform(0.8, 1.2), s * 0.66), T((r, 0, tier + s * 0.32)) @ R(rng.uniform(0, 3)) @ R(rng.uniform(-0.2, 0.2), "X"), rng.choice(["stone", "ochre2", "pale2", "dome2"]))
	with p.push(R(0.02)):  # a fallen slab of the dome
		p.obox((9.0, 6.5, 0.8), T((152.0, 0, 2.4 + 0.45)) @ R(0.5) @ R(0.03, "Y"), "dome2")
	return p


def crystals(seed, big=False):
	"""B: a cluster of mana crystals at the wall foot (outside radius 160.6, so they may stand tall)."""
	p = P(f"Crystals{seed}")
	rng = random.Random(seed)
	for k in range(6 if big else 4):
		h = rng.uniform(4, 10 if big else 7)
		r = h * rng.uniform(0.1, 0.14)
		m = T((rng.uniform(162.6, 163.3), rng.uniform(-3.5, 3.5), STAND_RISE * 3)) @ R(rng.uniform(-0.35, 0.35), "X") @ R(rng.uniform(0.0, 0.15), "Y")
		p.cyl(r, h * 0.78, (0, 0, 0), "crystal", n=5, caps=False, mtx=m)
		p.cyl(r, h * 0.22, (0, 0, h * 0.78), "crystalGlow", n=5, r2=0.0, caps=False, mtx=m)
	pool_card(p, [(R_WALL - 0.7, -7, 3.7), (R_WALL - 0.7, 7, 3.7), (R_WALL - 0.7, 7, 17), (R_WALL - 0.7, -7, 17)], "poolCool")
	pool_card(p, [(R_WALL - 0.4, -7, 3.66), (R_WALL - 0.4, 7, 3.66), (R_WALL - 9, 7, 3.66), (R_WALL - 9, -7, 3.66)], "poolCool")
	return p


def flower_beds():
	"""B: the meadow that has taken the room: flat ragged beds on the stand tops and round the centre floor (never on the lanes,
	the kerb or the walkway), with small raised blooms on the stands. Flat inside the ring: the golem stands there. The stands'
	beds and blooms are one 45 degree sector, placed 8 times; the centre's beds are one piece."""
	beds, heads, centre = P("FlowerBeds"), P("FlowerHeads"), P("FlowerBedsCentre")
	rng = random.Random(17)
	tw = (R_WALL - R_WALK) / STAND_TIERS
	sector = math.radians(45)

	def patch(p, r, a, size, z, r_lo, r_hi):
		n = 7
		pts = []
		for k in range(n):
			t = k / n * math.tau
			rr = size * rng.uniform(0.6, 1.1)
			q = pol(r, a) + Vector((rr * math.cos(t + a), rr * math.sin(t + a) * 1.5, 0))
			q = q.normalized() * max(r_lo, min(r_hi, q.length))
			pts.append((q.x, q.y, z))
		p.face(pts, "flowers", [(x / 16, y / 16) for x, y, _ in pts])

	for t in range(STAND_TIERS):
		r_lo, r_hi, z = R_WALK + t * tw + 0.75, R_WALK + (t + 1) * tw - 0.05, STAND_RISE * (t + 1) + 0.04
		for k in range(26):
			a = rng.uniform(0.03, sector - 0.03)
			if vnoise(np.array([a / sector]), np.array([0.5]), 4, 1, 40 + t)[0] < 0.36:
				continue
			r = rng.uniform(r_lo + 1, r_hi - 1)
			patch(beds, r, a, rng.uniform(2.0, 4.2), z, r_lo, r_hi)
			for _ in range(5):
				rr, aa = r + rng.uniform(-2.5, 2.5), a + rng.uniform(-3, 3) / r
				h = min(rng.uniform(0.4, 1.3), sight(rr - 0.3) - z - 0.4) if rr < 161.5 else rng.uniform(0.5, 1.6)
				if r_lo < rr < r_hi and h > 0.15:
					c = pol(rr, aa, z)
					heads.cyl(0.27, 0.3, (c.x, c.y, c.z + h), "bloom", n=4, r2=0.08, caps=False)
					heads.cyl(0.27, -0.22, (c.x, c.y, c.z + h), "petal", n=4, r2=0.0, caps=False)
					heads.face([(c.x - 0.05, c.y, c.z), (c.x + 0.05, c.y, c.z), (c.x + 0.05, c.y, c.z + h), (c.x - 0.05, c.y, c.z + h)], "leaf")
	for k in range(120):  # the centre floor: flat only
		a = rng.uniform(0, math.tau)
		if vnoise(np.array([a / math.tau]), np.array([0.5]), 9, 1, 77)[0] < 0.45:
			continue
		patch(centre, rng.uniform(46, 66), a, rng.uniform(1.8, 4.0), 0.05, 42.0, 68.6)
	return beds, heads, centre


def motes(warm):
	"""Dust or mana motes in the air: particles in game (the colosseum profile already has a particle list). Not meshes."""
	p = P("Motes")
	rng = random.Random(33)
	for k in range(200 if not warm else 160):
		r, a, z = 163 * math.sqrt(rng.random()), rng.uniform(0, math.tau), rng.uniform(1.5, 70)
		s = rng.uniform(0.04, 0.1)
		if r > 100 and z < 30:
			continue
		c = pol(r, a, z)
		p.cyl(s, s * 1.4, (c.x, c.y, c.z), "mote", n=3, r2=0.0, caps=True)
	return p


# --- The boss and the runners ---
class Mage:
	"""Her approved model (tools/blender/build_boss_mage.py, saved by build_mage_arena_v2_model.py) in its approved hover pose, scaled
	to 44 studs from boot soles to hair top, feet 8 over the floor, facing +Y (her fixed rest in game). Nothing of her is changed."""

	def __init__(self):
		assert os.path.exists(MAGE_BLEND), "run tools/blender/arena/build_mage_arena_v2_model.py first"
		self.root = bpy.data.objects.new("MageStandIn", None)
		COLL.objects.link(self.root)
		with bpy.data.libraries.load(MAGE_BLEND, link=False) as (src, dst):
			dst.objects = list(src.objects)
		self.meshes = []
		for o in dst.objects:
			COLL.objects.link(o)
			if o.parent is None:
				o.parent = self.root
			if o.type == "MESH":
				self.meshes.append(o)
		for o in self.meshes:  # a little self-glow so her colours hold in the dim room (her light in game)
			for slot in o.material_slots:
				mt = slot.material
				if not mt or mt.get("_glow"):
					continue
				mt["_glow"] = 1
				b = next((n for n in mt.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
				lk = b and next((lk for lk in mt.node_tree.links if lk.to_socket == b.inputs["Base Color"]), None)
				if lk:
					mt.node_tree.links.new(lk.from_socket, b.inputs["Emission Color"])
					b.inputs["Emission Strength"].default_value = G.get("boss_glow", 0.18)
		self.root.matrix_world = Matrix.Identity(4)
		bpy.context.view_layer.update()
		body = [o for o in self.meshes if not o.name.startswith(("Staff", "Tail"))]
		zs = [(o.matrix_world @ v.co).z for o in body for v in o.data.vertices]
		self.scale, self.z0 = BOSS_H / (max(zs) - min(zs)), min(zs)
		self.feet, self.head = HOVER, HOVER + BOSS_H
		self.tris = sum(len(pl.vertices) - 2 for o in self.meshes for pl in o.data.polygons)
		self.root.matrix_world = R(math.pi) @ T((0, 0, self.feet - self.z0 * self.scale)) @ S(self.scale)  # model front -Y turned to +Y
		bpy.context.view_layer.update()
		print(f"MAGE model: {self.tris} triangles, {BOSS_H:.0f} studs, feet {self.feet:.1f}, head {self.head:.1f}")

	def px(self, scene, cam):
		q = [world_to_camera_view(scene, cam, o.matrix_world @ v.co) for o in self.meshes if not o.name.startswith(("Staff", "Tail")) for v in o.data.vertices]
		ys, xs = [c.y for c in q], [c.x for c in q]
		return (max(ys) - min(ys)) * RES[1], (min(xs) + max(xs)) / 2, 1 - max(ys)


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


def set_spot(runner_obs, th, lane=4):
	"""The followed runner at th, the other two slots of its line behind it (Client/BossLineRun)."""
	for k, ob in enumerate(runner_obs):
		a = th - k * 7 / lane_r(lane)
		ob.matrix_world = T(pol(lane_r(lane), a, 0)) @ R(a + math.pi)
	bpy.context.view_layer.update()


# --- Lights, sky, cameras ---
def setup(scene):
	for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
		try:
			scene.render.engine = eng
			break
		except TypeError:
			pass
	ee = scene.eevee
	ee.taa_render_samples = 16 if FAST else 64
	for k, v in (("use_shadows", True), ("use_raytracing", True), ("use_volumetric_shadows", True), ("volumetric_tile_size", "4"), ("volumetric_samples", 96), ("volumetric_start", 1.0), ("volumetric_end", 420.0), ("volumetric_sample_distribution", 0.7), ("shadow_pool_size", "1024")):
		try:
			setattr(ee, k, v)
		except (AttributeError, TypeError) as e:
			print("EEVEE setting skipped:", k, e)
	scene.render.resolution_x, scene.render.resolution_y = RES
	scene.render.image_settings.file_format = "PNG"
	scene.view_settings.view_transform = "AgX"
	scene.view_settings.look = G["look"]
	scene.view_settings.exposure = G["exposure"]
	world = bpy.data.worlds.new("MageV2World")
	scene.world = world
	nt = world.node_tree
	bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
	env = nt.nodes.new("ShaderNodeTexEnvironment")
	env.image = sky_image(G["sky"])
	# the camera sees the drawn sky through the holes; the room is lit by a flat ambience (Roblox: Ambient)
	mix = nt.nodes.new("ShaderNodeMix")
	mix.data_type = "RGBA"
	nt.links.new(nt.nodes.new("ShaderNodeLightPath").outputs["Is Camera Ray"], mix.inputs["Factor"])
	mix.inputs["A"].default_value = tuple(c * G["amb_s"] for c in rgb(G["amb"])[:3]) + (1,)
	nt.links.new(env.outputs["Color"], mix.inputs["B"])
	nt.links.new(mix.outputs["Result"], bg.inputs["Color"])
	lights = 0
	az, el, energy, col = G["sun"]
	sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
	d = pol(math.cos(math.radians(el)), math.radians(az), math.sin(math.radians(el)))
	sun.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
	sun.data.energy, sun.data.color, sun.data.angle = energy, col, math.radians(2.5)
	scene.collection.objects.link(sun)
	for c in FIRES:  # the 8 pillar torches: the room's standing lights, as in the game
		lt = bpy.data.objects.new("TorchLight", bpy.data.lights.new("TorchLight", "POINT"))
		lt.location = c - c.normalized() * 2.0
		lt.data.color, lt.data.energy, lt.data.shadow_soft_size, lt.data.use_shadow = G["torch"], G["torch_w"], 2.0, False
		scene.collection.objects.link(lt)
		lights += 1
	key = bpy.data.objects.new("MageKey", bpy.data.lights.new("MageKey", "SPOT"))  # her light from the open top
	key.location = (0, 26, 132)
	key.rotation_euler = (Vector((0, 0, 28)) - Vector(key.location)).to_track_quat("-Z", "Y").to_euler()
	key.data.color, key.data.energy, key.data.spot_size, key.data.spot_blend, key.data.shadow_soft_size = G["boss_col"], G["boss_key"] * 6, math.radians(38), 0.6, 4.0
	key.data.volume_factor = 0.0
	scene.collection.objects.link(key)
	lights += 1
	for k in range(3):  # three small lights round her (PointLights on her in game)
		lt = bpy.data.objects.new("MageGlow", bpy.data.lights.new("MageGlow", "POINT"))
		lt.location = pol(19, math.radians(90 + 120 * k), 34 if k else 28)
		lt.data.color, lt.data.energy, lt.data.shadow_soft_size, lt.data.use_shadow = G["boss_col"], G["boss_rim"], 5, False
		lt.data.volume_factor = 0.0
		scene.collection.objects.link(lt)
		lights += 1
	assert lights <= MAX_LIGHTS, lights
	G["real_lights"] = lights
	if G["haze"] > 0:  # dust in the air (Roblox: Atmosphere haze; the shafts would be translucent meshes)
		bm = bmesh.new()
		bmesh.ops.create_cube(bm, size=1)
		me = bpy.data.meshes.new("MageV2Dust")
		bm.to_mesh(me)
		bm.free()
		ob = bpy.data.objects.new("MageV2Dust", me)
		ob.scale, ob.location = (346, 346, 150), (0, 0, 74)
		m = bpy.data.materials.new("MageV2DustMat")
		nt2 = m.node_tree
		out = next(n for n in nt2.nodes if n.type == "OUTPUT_MATERIAL")
		for lk in list(nt2.links):
			nt2.links.remove(lk)
		vs = nt2.nodes.new("ShaderNodeVolumeScatter")
		vs.inputs["Density"].default_value = G["haze"]
		vs.inputs["Anisotropy"].default_value = 0.4
		vs.inputs["Color"].default_value = G["haze_col"]
		nt2.links.new(vs.outputs["Volume"], out.inputs["Volume"])
		me.materials.append(m)
		scene.collection.objects.link(ob)
		G["dust_ob"] = ob
	ng = bpy.data.node_groups.new("MageV2Comp", "CompositorNodeTree")
	ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
	rl, glare, out = ng.nodes.new("CompositorNodeRLayers"), ng.nodes.new("CompositorNodeGlare"), ng.nodes.new("NodeGroupOutput")
	glare.inputs["Type"].default_value = "Bloom"
	glare.inputs["Threshold"].default_value = 1.0
	glare.inputs["Size"].default_value = 0.7
	glare.inputs["Strength"].default_value = 0.25
	glare.name = "Glare"
	ng.links.new(rl.outputs["Image"], glare.inputs["Image"])
	ng.links.new(glare.outputs["Image"], out.inputs["Image"])
	scene.compositing_node_group = ng
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.sensor_fit = "VERTICAL"
	cam.data.clip_start, cam.data.clip_end = 0.3, 5000
	scene.collection.objects.link(cam)
	scene.camera = cam
	return cam


def aim(cam, eye, look, fov):
	eye, look = Vector(eye), Vector(look)
	cam.location = eye
	cam.rotation_euler = (look - eye).to_track_quat("-Z", "Y").to_euler()
	cam.data.angle_y = math.radians(fov)  # Roblox FieldOfView is the vertical angle
	bpy.context.view_layer.update()


def lane_pose(lane, th):
	"""The locked event camera (BossCatalog boss_mage Camera, Client/RunnerView): an orbit round the runner, turned yaw inward of its
	travel and pitched up, 40 studs out, the eye held at least 6 studs over the deck (at pitch 14 it always sits on that floor)."""
	run = pol(lane_r(lane), th, 0)
	y, pt = math.radians(CAM["yaw"]), math.radians(CAM["pitch"])
	d = (Vector((-math.sin(th), math.cos(th), 0)) * math.cos(y) - pol(1, th, 0) * math.sin(y)).normalized()
	eye = run - d * CAM["zoom"] * math.cos(pt)
	eye.z = CAM["eye"]
	assert eye.length < EYE_R, eye.length
	return eye, eye + d * 100 * math.cos(pt) + Vector((0, 0, 100 * math.sin(pt))), CAM["fov"]


def plan_overlay():
	"""For the plan: the lane band tinted, its 7 lanes ruled, the fixed radii ringed and labelled, the golem's spot, the open top."""
	obs = []
	glow_mat("ovLine", "#FFFFFF", 2.0)
	glow_mat("ovGold", "#FFD060", 2.5)
	glow_mat("ovBand", "#30E0FF", 0.9, alpha=0.36)
	z = 150.0
	p = P("PlanOverlay")
	flat(p, 0, math.tau, R_IN, R_OUT, z, "ovBand", n=144)
	for k in range(LANES + 1):
		flat(p, 0, math.tau, R_IN + k * LANE_W - 0.25, R_IN + k * LANE_W + 0.25, z + 0.5, "ovLine", n=144)
	for r in (CENTRE_R, R_WALK, EYE_R, R_WALL):
		flat(p, 0, math.tau, r - 0.4, r + 0.4, z + 0.5, "ovLine", n=144)
	ro = DOME_R * math.cos(OCULUS_EL)
	for k in range(0, 72, 2):  # the open top over her, dashed
		flat(p, k / 72 * math.tau, (k + 1) / 72 * math.tau, ro - 0.5, ro + 0.5, z + 0.5, "ovGold", n=1)
	g = pol(41.8, math.atan2(-12, 40), z + 0.5)
	for k in range(0, 36, 2):
		a, b = k / 36 * math.tau, (k + 1) / 36 * math.tau
		p.face([g + pol(17.5, a), g + pol(18.5, a), g + pol(18.5, b), g + pol(17.5, b)], "ovGold")
	e, _, _ = lane_pose(4, TH0)
	p.box((3, 3, 0.5), (e.x, e.y, z + 0.5), "ovGold")
	obs += place(p, tag="overlay")
	labels = [
		((0, 30, z + 1), "centre disc r 40", "ovLine", 7.5), ((0, -98, z + 1), "lanes r 70 to 126, 7 of 8: kept flat and plain", "ovLine", 8.5),
		((0, -133.5, z + 1), "kerb and walkway to r 141", "ovLine", 6.5), ((0, -151, z + 1), "stands: nothing over 4 inside r 160.5", "ovLine", 6.5),
		((0, -160.5, z + 1), "wall face r 164", "ovLine", 6.5), ((0, 52, z + 1), "open top r 57: her way in", "ovGold", 7.5),
		((g.x, g.y - 2, z + 1), "golem", "ovGold", 7.5), ((e.x + 14, e.y + 2, z + 1), "event eye", "ovGold", 7.0),
	]
	names = {0: "statue", 45: "breach", 90: "great doors", 135: "windows", 180: "statue", 225: "tapestry", 270: "seal door", 315: "star dial"}
	for d, nm in names.items():
		q = pol(R_WALL + 9, math.radians(d), z + 1)
		labels.append(((q.x * 0.985, q.y * 0.985, q.z), nm, "ovGold", 7.0))
	for loc, text, m, size in labels:
		cu = bpy.data.curves.new("PlanLabel", "FONT")
		cu.body, cu.size, cu.align_x, cu.align_y = text, size, "CENTER", "CENTER"
		cu.materials.append(_mats[m])
		t = bpy.data.objects.new("PlanOverlayText", cu)
		t.location = loc
		COLL.objects.link(t)
		obs.append(t)
	return obs


def shots():
	"""(name, eye, look, fov, ortho scale or 0, lane, runner angle)"""
	out = []
	for name, lane, th in (("01_event_cam", 4, TH0), ("02_event_cam_lane1", 1, TH0), ("03_event_cam_lane7", 7, TH0), ("04_event_cam_half_lap", 4, TH0 + math.pi)):
		e, l, fv = lane_pose(lane, th)
		out.append((name, e, l, fv, 0, lane, th))
	out += [
		("05_wide", pol(144, math.radians(112), 66), Vector((6, -34, 20)), 78, 0, 4, TH0),
		("06_her_space", pol(66, math.radians(72), 7), Vector((0, 0, 37)), 64, 0, 4, TH0),
		("07_plan", Vector((0, 0, 600)), Vector((0, 0.01, 0)), 0, 2 * (R_WALL + 18), 4, TH0),
	]
	for name, th in (("08_event_cam_quarter_lap", TH0 + math.pi / 2), ("09_event_cam_three_quarter_lap", TH0 + 1.5 * math.pi)):
		e, l, fv = lane_pose(4, th)
		out.append((name, e, l, fv, 0, 4, th))
	out.append(("10_wall_detail", pol(128, math.radians(-3), 10), pol(R_WALL, math.radians(13), 31), 72, 0, 4, TH0))
	out.append(("11_breach", pol(104, math.radians(64), 12), pol(R_WALL, math.radians(43), 40), 70, 0, 4, TH0))
	return out


def checks():
	"""The envelope: lanes and the air over them empty, the centre floor flat, nothing over CLEAR_H where the camera's eye travels
	(wall furniture may stand out to 157.5 above 12 studs), the open top free for her entrance."""
	bad = []
	for ob, tag in PLACED:
		if tag in ("runner", "overlay", "fx", "boss"):
			continue
		mw = ob.matrix_world
		for v in ob.data.vertices:
			q = mw @ v.co
			r = math.hypot(q.x, q.y)
			if r >= EYE_R:
				continue
			if tag == "dome":
				ok = r >= 52.0 and (math.hypot(r / DOME_R, max(0.0, q.z - DOME_BASE) / DOME_RISE) >= 0.86 if r < DOME_R - 1 else q.z >= WALL_H - 0.01)
			elif tag == "hang":
				ok = r >= 52.0 and q.z >= 105.0
			elif tag in ("floor", "stands"):  # the game's own deck, kerb, walkway and stands
				ok = q.z <= 0.51 and (q.z <= 0.11 or r >= R_OUT - 0.01 or r < R_IN) if tag == "floor" else q.z <= STAND_RISE * STAND_TIERS + 0.01
			elif r <= R_IN - 0.3:
				ok = q.z <= INNER_H
			elif r < R_OUT + 0.3:
				ok = False
			else:
				ok = q.z <= sight(r) + 0.01 or (r >= 157.5 and q.z >= 12.0)
			if not ok:
				bad.append(f"{ob.name} ({tag}) at r {r:.1f} z {q.z:.1f}")
				break
	assert not bad, "\n".join(bad)
	print(f"CHECK lanes and the air over them empty; centre floor flat (under {INNER_H}); r {R_OUT:.0f} to {EYE_R} under {CLEAR_H:.0f} and under the lane-7 sight line (wall furniture to 157.5 above 12); open top free inside r 52")


def report(rend):
	"""Triangles per mesh piece (a module split by material class), instances, totals. Effects (class fx) are counted apart."""
	rows, tris, pieces, uniq, fx_tris, fx_pieces = [], 0, 0, 0, 0, 0
	for name, ob, inst, tag in REG:
		if tag in ("runner", "overlay", "boss"):
			continue
		me = ob.data
		me.calc_loop_triangles()
		by = {}
		for tri in me.loop_triangles:
			cls = CLASS.get(me.materials[tri.material_index].name, "palette")
			by[cls] = by.get(cls, 0) + 1
		for cls, n in sorted(by.items()):
			assert n <= 20000, (name, cls, n)
			rows.append(dict(piece=f"{name}.{cls}", tris=n, instances=inst, total=n * inst, group=tag))
			if cls == "fx":
				fx_tris += n * inst
				fx_pieces += inst
			else:
				tris += n * inst
				pieces += inst
				uniq += 1
	rows.sort(key=lambda r: -r["total"])
	for r in rows:
		print(f"TRIS {r['piece']}: {r['tris']} x {r['instances']} = {r['total']}")
	print(f"PIECES rendition {rend}: {uniq} unique meshes, {pieces} placed mesh pieces, {tris} mesh triangles (budget {BUDGET_TRIS} / {BUDGET_PIECES}); largest mesh {max(r['tris'] for r in rows)}; effect stand-ins {fx_tris} tris in {fx_pieces} pieces; real lights {G['real_lights']} plus the sun or moon; flames {len(FIRES)} torches")
	os.makedirs(BUILD, exist_ok=True)
	with open(os.path.join(BUILD, f"mage_arena_v2{rend.lower()}_report.json"), "w") as f:
		json.dump(dict(rendition=rend, unique_meshes=uniq, placed_pieces=pieces, triangles=tris, fx_triangles=fx_tris, fx_pieces=fx_pieces, real_lights=G["real_lights"], rows=rows), f, indent=1)
	assert tris <= BUDGET_TRIS and pieces <= BUDGET_PIECES, (tris, pieces)


def save_jpeg(png, jpg):
	"""Store the rendered PNG as JPEG quality 88 (image.save_render through a scene with the Standard view, so nothing is graded twice)."""
	sc = bpy.data.scenes.get("MageV2Convert") or bpy.data.scenes.new("MageV2Convert")
	sc.view_settings.view_transform = "Standard"
	sc.view_settings.look = "None"
	sc.render.image_settings.file_format = "JPEG"
	sc.render.image_settings.quality = 88
	img = bpy.data.images.load(png)
	img.save_render(jpg, scene=sc)
	bpy.data.images.remove(img)
	os.remove(png)


def main(rend):
	global COLL
	bpy.ops.wm.read_factory_settings(use_empty=True)
	G.clear()
	G.update(RENDITIONS[rend])
	PAL.update(G.get("pal", {}))
	os.makedirs(OUT, exist_ok=True)
	os.makedirs(BUILD, exist_ok=True)
	scene = bpy.context.scene
	COLL = scene.collection
	stone = tx_stone(PAL["ochre"])
	tex_mat("wallStone", stone, weather=0.16)
	tex_mat("wallDark", stone, tint=(0.60, 0.58, 0.60), weather=0.16)
	tex_mat("stone", stone, 32, weather=0.16)
	tex_mat("stoneDark", stone, 32, tint=(0.72, 0.70, 0.72), weather=0.16)
	tex_mat("stoneTop", stone, 32, tint=(1.12, 1.1, 1.05))
	mi, mm = tx_motif()
	tex_mat("motif", mi, emit=G["motif_glow"], glow=mm if G["motif_glow"] else None, glow_col="#7CC8FF")
	tex_mat("motifPlain", tx_motif(plain=True)[0])
	tex_mat("frieze", tx_frieze())
	tex_mat("laneA", tx_lane(1, "#B89A78"))
	tex_mat("laneB", tx_lane(2, "#AA8C6C"))
	tex_mat("walk", tx_pave("#A88763"), 32, weather=0.12)
	tex_mat("walkRing", tx_ring("#A88763", R_WALK - R_KERB, 3, 61, border=True))
	tex_mat("standRing", tx_ring("#9C7C5C", (R_WALL - R_WALK) / STAND_TIERS - 0.7, 2, 62))
	tex_mat("checker", tx_checker())
	ci, cm = tx_circle()
	tex_mat("circle", ci, emit=G["motif_glow"] * 1.2, glow=cm if G["motif_glow"] else None, glow_col="#7CC8FF")
	di, dm = tx_dome()
	tex_mat("dome", di, emit=G["star_glow"], glow=dm if G["star_glow"] else None, glow_col="#9CC8FF")
	tex_mat("door", tx_door(), rough=0.55, metal=0.6)
	si, sm = tx_seal()
	tex_mat("seal", si, rough=0.5, metal=0.6, emit=max(0.25, G["motif_glow"] * 1.6), glow=sm, glow_col="#7CC8FF" if G["motif_glow"] else "#D8AE5C")
	li, lm = tx_dial()
	tex_mat("dial", li, rough=0.5, metal=0.5, emit=max(0.3, G["motif_glow"] * 1.6), glow=lm, glow_col="#9CD8FF" if G["motif_glow"] else "#C8A050")
	tex_mat("banner", tx_banner(), rough=0.95)
	tex_mat("glass", tx_glass(G["glass"]), emit=3.2)
	if G["flowers"]:
		fi, fg = tx_flowers()
		tex_mat("flowers", fi, emit=0.9, glow=fg, cutout=True)
		glow_mat("bloom", "#BFE4FF", 2.6)
		bsdf_of(mat("petal")).inputs["Emission Color"].default_value = rgb("#DCEBFF")
		bsdf_of(mat("petal")).inputs["Emission Strength"].default_value = 0.5
		bsdf_of(mat("blossom")).inputs["Emission Color"].default_value = rgb("#9CC0FF")
		bsdf_of(mat("blossom")).inputs["Emission Strength"].default_value = 0.35
		bsdf_of(mat("crystal")).inputs["Emission Color"].default_value = rgb("#6A5AE0")
		bsdf_of(mat("crystal")).inputs["Emission Strength"].default_value = 1.0
		bsdf_of(mat("crystal")).inputs["Roughness"].default_value = 0.2
		glow_mat("crystalGlow", "#A8C8FF", 7.0)
	pool = tx_pool()
	glow_mat("flame", G["flame"][0], 16.0)
	glow_mat("flameCore", G["flame"][1], 30.0)
	glow_mat("candleFlame", G["flame"][1] if not G["flowers"] else "#BFE4FF", 9.0)
	glow_mat("glowDoor", G["flame"][0], 5.0)
	glow_mat("lampGlow", G["lamp"], G["lamp_s"])
	glow_mat("mote", "#FFE0B0" if not G["flowers"] else "#BFE0FF", 3.0 if not G["flowers"] else 4.0)
	glow_mat("pool", G["flame"][0], G.get("pool_s", 0.55), image=pool)
	glow_mat("poolCool", "#6CB8FF", G.get("pool_s", 0.55), image=pool)
	glow_mat("poolSmall", G["flame"][0] if not G["flowers"] else "#8CC8FF", G.get("pool_s", 0.55) * 0.6, image=pool)

	place(floor(), tag="floor")
	place(stands(), tag="stands")
	place(aisle(), [math.radians(11.25 + 22.5 * k) for k in range(16)])
	place(balustrade(), [math.radians(11.25 + 22.5 * k) for k in range(16)])
	side = [math.radians(45 * b + s * 15) for b in range(8) for s in (-1, 1)]
	place(wall_panel(0), side[0::2])
	place(wall_panel(1), side[1::2])
	place(pillar(), PILLAR_AS)
	place(great_doors(), [DOOR_A])
	place(seal_door(), [SEAL_A])
	place(alcove(0), [0.0])
	place(alcove(1), [math.pi])
	place(breach(), [BREACH_A])
	place(windows(), [math.radians(135)])
	place(banner(), [math.radians(225)])
	place(dial(), [math.radians(315)])
	steps_p, shell, ribs, ring, vines = dome()
	for q in (steps_p, shell, ribs, ring):
		place(q, tag="dome")
	place(vines, tag="hang")
	place(votives("lily" if G["flowers"] else "candle"), [math.radians(d) for d in (3, 17, 33, 58, 70, 78, 102, 110, 123, 147, 157, 168, 192, 204, 213, 238, 250, 258, 282, 291, 303, 327, 338, 348)])
	place(drums(), [math.radians(d) for d in (27, 87, 152, 233, 276, 342)])
	place(rubble_pile(1), [math.radians(200)])
	place(rubble_pile(2), [math.radians(320), math.radians(120)])
	if G["crystals"]:
		place(crystals(1), [a + math.radians(4) for a in side[0::2]])
		place(crystals(2, big=True), [a - math.radians(3) for a in side[1::2]])
	if G["flowers"]:
		beds, heads, centre = flower_beds()
		sectors = [math.radians(45 * k) for k in range(8)]
		place(beds, sectors)
		place(heads, sectors)
		place(centre)
	place(motes(not G["flowers"]), tag="fx")
	mage = Mage()
	for o in mage.meshes:
		PLACED.append((o, "boss"))
	runner_obs = runners()
	set_spot(runner_obs, TH0)
	bpy.context.view_layer.update()
	checks()
	cam = setup(scene)
	report(rend)
	overlay = plan_overlay()
	bpy.context.preferences.filepaths.save_version = 0
	if "--save" in ARGV:
		bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BUILD, f"mage_arena_v2{rend.lower()}.blend"))
	want = [a for a in ARGV if not a.startswith("--")]
	hide_in_plan = [o for o, tag in PLACED if tag in ("dome", "hang", "fx")]
	for name, eye, look, fov, ortho, lane, th in shots():
		if want and not any(w in name for w in want):
			continue
		set_spot(runner_obs, th, lane)
		for o in overlay:
			o.hide_render = not ortho
		for o in hide_in_plan:
			o.hide_render = bool(ortho)
		if "dust_ob" in G:
			G["dust_ob"].hide_render = bool(ortho)
		cam.data.type = "ORTHO" if ortho else "PERSP"
		scene.compositing_node_group.nodes["Glare"].inputs["Strength"].default_value = 0 if ortho else 0.25
		if ortho:
			cam.data.sensor_fit = "AUTO"  # ortho_scale is then the frame's width
			cam.data.ortho_scale = ortho * RES[0] / RES[1]
			cam.location, cam.rotation_euler = eye, (0, 0, 0)
			bpy.context.view_layer.update()
		else:
			cam.data.sensor_fit = "VERTICAL"
			aim(cam, eye, look, fov)
			if "event_cam" in name:
				h, x, top = mage.px(scene, cam)
				print(f"PX {name}: her body {h:.0f} px of {RES[1]}, centre x {x:.2f}, top {top * 100:.0f}% from the frame top")
		png = os.path.join(BUILD, f"_MageArenaV2{rend}_{name}.png")
		scene.render.filepath = png
		bpy.ops.render.render(write_still=True)
		jpg = os.path.join(OUT, f"MageArenaV2{rend}_{name}.jpg")
		save_jpeg(png, jpg)
		print("SHOT", jpg)
