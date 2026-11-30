# Big Raga's sky arena, Blender remodel drafts (goal blender-redo, deliverable br-arena-raga). Drafts and renders only: nothing here
# ships, no rule, test or src/ file changes. One thin script per rendition calls main():
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v2_model.py      (once: the approved boss model)
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v2a.py -- [--fast] [--save] [shot name part ...]
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v2b.py -- ...
# Renders: assets/arena_draft/redo_raga/RagaArenaV2<A|B>_<shot>.jpg (rendered PNG, stored JPEG quality 88).
# Counts: printed as BUDGET / TRIS lines and written to build/arena/raga_arena_v2<a|b>_report.json (not tracked).
#
# 1 Blender unit = 1 stud. Ring centre at the origin, deck top at z = 0 (BossArenaConfig.Y), runs counter-clockwise from above.
# Fixed, from docs/BOSS_EVENT_SPEC.md "Arena" and src/shared/BossArenaConfig.luau, asserted on every run (checks()):
#   ring inner radius 550, width 80, 7 lanes; dais radius 190, its top 50 under the deck, flat; boss 561 x 0.75 to the head top,
#   wheel on top (603 in all), 1.25 x in Phase 2, feet on the dais, rising through it from under;
#   event camera yaw 75 inward, pitch 26 up, 40 from the runner, eye at least 6 over the deck, FOV 100 (vertical).
# Limits that are mine, not rules (see docs/ARENA_REDO_RAGA_DRAFT.md):
#   no solid between 0.25 and 60 over the lane band; no solid between 1.5 and 60 over r 630 to 668 (the eye's path reaches r 659
#   on lane 7; the present 5-stud rail and 3-stud plinth there hide the outer lanes' runners from their own camera); no solid inside r 536 above the dais top (his sweep at the Phase 2 size reaches about r 531). Clouds and mist
#   are effects (non-solid) and may fill the hole below the deck's level.
import contextlib
import json
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

ARGV = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "arena_draft", "redo_raga")
BUILD = os.path.join(ROOT, "build", "arena")
BOSS_BLEND = os.path.join(BUILD, "boss_raga_for_arena.blend")
FAST = "--fast" in ARGV
RES = (1280, 720)

# --- Fixed by the rules ---
R_IN, WIDTH, LANES = 550.0, 80.0, 7
R_OUT = R_IN + WIDTH
LANE_W = WIDTH / LANES
DAIS_R, DAIS_TOP, DAIS_THICK = 190.0, -50.0, 14.0
BOSS_SCALE = 0.75
UNIT = 87.1 * BOSS_SCALE  # studs per model unit (bake_boss_raga.SCALE x BossScale)
BOSS_HEAD, BOSS_WHEEL = 561 * BOSS_SCALE, 243 * BOSS_SCALE
BOSS_TOTAL = BOSS_HEAD + BOSS_WHEEL
GROWTH = 1.25
CAM = dict(yaw=75, pitch=26, zoom=40.0, eye=6.0, fov=100)
RUNNER_H = 5.75
# --- Mine ---
CAM_ZONE_R, CAM_ZONE_H = 668.0, 1.5
SWEEP_R = 536.0
R_TERRACE = 740.0  # the outer terrace's edge
R_COL = 694.0  # colonnade line
BUDGET = dict(tris=100000, pieces=200, lights=12, puffs=580)
FRONT_A = math.radians(-102)  # the boss's front (the model's own -Y)
TH0 = math.radians(-138.5)  # the hero spot on the lap: a three-quarter view of his front, a lane threshold just ahead

G = {}  # the rendition's settings, filled by main()
RENDITIONS = {
	"A": dict(
		title="Olympus noon: intact marble crown, arches over the lanes",
		sky="noon", sun=(-152, 52, 4.8, (1.0, 0.95, 0.86)), amb="#9DB8E8", amb_s=0.62, exposure=-0.25, look="AgX - Medium High Contrast",
		arches="full", haze=0.00003, haze_col=(0.5, 0.72, 1.0, 1), cloud_emit=("#B8D0FA", 0.5), fire=5.0, window=0.0, orb=4.0,
		real_lights=0, seal=0.6, stars=False, deep="#A9C6EE", far="#CFE4FA",
	),
	"B": dict(
		title="Last light: sunset over the cloud sea, open sky over the lanes, fires lit",
		sky="sunset", sun=(70, 8.5, 3.8, (1.0, 0.5, 0.22)), amb="#9484CC", amb_s=0.74, exposure=-0.1, look="AgX - Medium High Contrast",
		arches="wing", haze=0.00004, haze_col=(1.0, 0.6, 0.5, 1), cloud_emit=("#9A78C0", 0.42), fire=16.0, window=9.0, orb=14.0,
		real_lights=12, seal=2.2, stars=True, deep="#8A6CA8", far="#F5A070",
	),
}
PAL = {
	"marble": "#F1EDE4", "marble2": "#E2DACA", "marble3": "#CFC6B6", "marbleLo": "#B7AE9F", "shade": "#8F8A86", "recess": "#3A3640",
	"laneGold": "#D9A63A", "gold": "#E9B23C", "gold2": "#C48A26", "goldRoof": "#D9A032", "bronze": "#8A6A3A",
	"inlay": "#D3CAB9", "inlay2": "#E9E3D6", "rock": "#A39A93", "rock2": "#7F7773", "rock3": "#5F5A5C", "leaf": "#5E9A4C", "leaf2": "#3F7A44", "leafGold": "#E0B040", "trunk": "#6B4A32",
	"roofBlue": "#3E6FB0", "cloth": "#27408F", "runDark": "#2B2B33", "run1": "#E2572B", "run2": "#2F7DD1", "run3": "#3DA860", "runSkin": "#F0C8A0",
}
METAL = {"gold": (0.85, 0.3), "gold2": (0.85, 0.38), "goldRoof": (0.8, 0.34), "bronze": (0.7, 0.45)}
CLASS = {"laneA": "lane", "laneB": "lane", "terrace": "lane", "laneGold": "lane", "gold": "gold", "gold2": "gold", "goldRoof": "gold", "window": "neon", "sunGlow": "neon", "sealGlow": "neon"}
FX_MATS = ("flame", "flameCore", "fall", "mist", "beam", "aureole")

_mats = {}
COLL = None
REG = []  # (name, object, instances, tag, sectors)
FIRES = []  # world positions of standing fires
PUFFS = [0]


def T(v):
	return Matrix.Translation(Vector(v))


def Rm(a, axis="Z"):
	return Matrix.Rotation(a, 4, axis)


def S(s):
	return Matrix.Scale(s, 4) if isinstance(s, (int, float)) else Matrix.Diagonal((s[0], s[1], s[2], 1))


def pol(r, a, z=0.0):
	return Vector((r * math.cos(a), r * math.sin(a), z))


def lane_r(i):
	return R_IN + (i - 0.5) * LANE_W


def hexc(h):
	return np.array([int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)])


def rgb(h):
	c = hexc(h)
	return tuple(float(x / 12.92 if x < 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c) + (1.0,)


def bsdf_of(m):
	return next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def mat(name):
	if name not in _mats:
		m = bpy.data.materials.new(name)
		b = bsdf_of(m)
		b.inputs["Base Color"].default_value = rgb(PAL[name])
		metal, rough = METAL.get(name, (0.0, 0.82))
		b.inputs["Metallic"].default_value, b.inputs["Roughness"].default_value = metal, rough
		if name in METAL:  # gold must read without mirror reflections (Roblox has none worth the name on phones)
			b.inputs["Emission Color"].default_value = rgb(PAL[name])
			b.inputs["Emission Strength"].default_value = 0.22
		_mats[name] = m
	return _mats[name]


def glow_mat(name, color, strength, alpha=1.0):
	m = bpy.data.materials.new(name)
	b = bsdf_of(m)
	b.inputs["Base Color"].default_value = (0, 0, 0, 1)
	b.inputs["Emission Color"].default_value = rgb(color)
	b.inputs["Emission Strength"].default_value = strength
	b.inputs["Roughness"].default_value = 1.0
	if alpha < 1:
		b.inputs["Alpha"].default_value = alpha
		m.surface_render_method = "BLENDED"
	_mats[name] = m
	return m


def np_image(name, img, linear=False):
	h, w, _ = img.shape
	bimg = bpy.data.images.new(name, w, h, alpha=False, float_buffer=linear)
	if linear:
		for cs in ("Linear Rec.709", "Linear"):
			try:
				bimg.colorspace_settings.name = cs
				break
			except TypeError:
				pass
	px = img if linear else np.clip(img, 0, 1)
	bimg.pixels.foreach_set(np.concatenate([px, np.ones((h, w, 1))], axis=2).astype(np.float32).ravel())
	bimg.pack()
	return bimg


def tex_mat(name, image, rough=0.7):
	m = bpy.data.materials.new(name)
	b = bsdf_of(m)
	tex = m.node_tree.nodes.new("ShaderNodeTexImage")
	tex.image = image
	m.node_tree.links.new(tex.outputs["Color"], b.inputs["Base Color"])
	b.inputs["Roughness"].default_value = rough
	_mats[name] = m
	return m


def tx_slabs(seed, base, n, m, px=32, tone=0.022, joint=0.07, veins=10):
	"""Marble slabs, n along by m across: quiet on purpose (no decor on the lanes): small slab tones, thin joints, faint veins."""
	rng = np.random.default_rng(seed)
	w, h = n * px, m * px
	img = np.ones((h, w, 3)) * hexc(base)
	tones = rng.uniform(-tone, tone, (m, n))
	img += np.kron(tones, np.ones((px, px)))[..., None]
	U, V = np.meshgrid(np.arange(w), np.arange(h))
	for _ in range(veins):
		x0, y0, ang = rng.uniform(0, w), rng.uniform(0, h), rng.uniform(-0.6, 0.6)
		d = np.abs((U - x0) * math.sin(ang) - (V - y0) * math.cos(ang) + 3 * np.sin((U + V) / 9.0 + x0))
		img -= (np.exp(-d / 1.2) * 0.02 * (np.abs(U - x0) < w * 0.3))[..., None]
	img[(V % px == 0) | (U % px == 0)] -= joint
	return np_image("Tx" + str(seed), img)


def fbm(U, V, seed, sx, sy, octaves=4):
	out, amp, tot = 0, 1.0, 0
	for o in range(octaves):
		rng = np.random.default_rng(seed + o)
		gx, gy = sx * 2**o, sy * 2**o
		g = rng.random((gy + 1, gx + 1))
		g[:, -1] = g[:, 0]
		x, y = U * gx, V * gy
		xi, yi = np.minimum(x.astype(int), gx - 1), np.minimum(y.astype(int), gy - 1)
		fx, fy = x - xi, y - yi
		fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
		out = out + amp * ((g[yi, xi] * (1 - fx) + g[yi, xi + 1] * fx) * (1 - fy) + (g[yi + 1, xi] * (1 - fx) + g[yi + 1, xi + 1] * fx) * fy)
		tot += amp
		amp *= 0.5
	return out / tot


SKIES = {
	"noon": dict(stops=[(-90, "#BFD8F4"), (-4, "#D6E8FA"), (0, "#CFE4FA"), (7, "#8FBFF0"), (20, "#3F86DC"), (45, "#1F5CBE"), (90, "#143F96")], sun="#FFF6DC", cloud=("#E9F1FC", "#FFFFFF"), cover=0.6, cirrus=0.5),
	"sunset": dict(stops=[(-90, "#E8A078"), (-4, "#F2B07C"), (0, "#FFC878"), (5, "#F58A62"), (14, "#B8588A"), (30, "#6A4490"), (55, "#33286A"), (90, "#1A1844")], sun="#FFD890", cloud=("#7A4E86", "#FFB07A"), cover=0.56, cirrus=0.75),
}


def sky_image(kind, sun):
	"""Equirectangular drawn sky (Blender's mapping), linear float: gradient by elevation, a warm lift toward the sun, cirrus, stars."""
	sk = SKIES[kind]
	w, h = 2048, 1024
	U, V = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
	az, el = (0.5 - U) * math.tau, (V - 0.5) * math.pi
	sa, es = math.radians(sun[0]), math.radians(sun[1])
	cos_t = np.cos(el) * math.cos(es) * np.cos(az - sa) + np.sin(el) * math.sin(es)
	th = np.degrees(np.arccos(np.clip(cos_t, -1, 1)))
	ed = np.degrees(el)
	xs = [s[0] for s in sk["stops"]]
	if kind == "sunset":  # the warm band climbs toward the sun and sinks away from it
		daz = np.degrees((az - sa + math.pi) % math.tau - math.pi)
		ee = np.where(ed > 0, ed / (0.75 + 1.1 * np.exp(-((daz / 100) ** 2))), ed)
	else:
		ee = ed
	img = np.stack([np.interp(ee, xs, [hexc(s[1])[c] for s in sk["stops"]]) for c in range(3)], axis=2)
	n = fbm(U, V, 5, 12, 26) * 0.7 + fbm(U, V, 9, 40, 60) * 0.3
	band = np.clip((ed - 6) / 10, 0, 1) * np.clip((52 - ed) / 22, 0, 1)
	c = np.clip((n - sk["cover"]) / 0.2, 0, 1) ** 1.5 * band * sk["cirrus"]
	lit = np.clip(np.exp(-th / 50), 0, 1)[..., None]
	cloud = hexc(sk["cloud"][0]) * (1 - lit) + hexc(sk["cloud"][1]) * lit
	img = img * (1 - c[..., None]) + cloud * c[..., None]
	img = np.clip(img, 0, 1) ** 2.2
	if G["stars"]:
		rng = np.random.default_rng(2)
		st = (rng.random((h, w)) > 0.9995) * rng.uniform(0.3, 1.5, (h, w)) * np.clip((ed - 22) / 25, 0, 1) * (1 - c) * np.clip(1 - img.mean(axis=2) * 9, 0, 1)
		img += st[..., None] * np.array([1.0, 0.95, 0.85])
	glow = np.exp(-th / 9) * 0.5 + np.exp(-th / 2.5) * 1.6 + (th < 1.5) * 9.0
	if kind == "noon":
		glow = glow + np.exp(-(((th - 22) / 1.1) ** 2)) * 0.1
	img += (hexc(sk["sun"]) ** 2.2) * glow[..., None]
	return np_image("RagaSky" + kind, img, linear=True)


# --- Mesh builder: hard faceted, a matrix stack, optional UVs ---
class P:
	def __init__(self, name):
		self.name = name
		self.v, self.f, self.fm, self.uv, self.mats = [], [], [], [], []
		self.stack = [Matrix.Identity(4)]

	@contextlib.contextmanager
	def push(self, m):
		self.stack.append(self.stack[-1] @ m)
		yield
		self.stack.pop()

	def face(self, pts, material, uv=None):
		if material not in self.mats:
			self.mats.append(material)
		m = self.stack[-1]
		i = len(self.v)
		self.v.extend(m @ Vector(p) for p in pts)
		self.f.append(tuple(range(i, i + len(pts))))
		self.fm.append(self.mats.index(material))
		self.uv.append(uv)

	def obox(self, size, m, material):
		sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
		p = [m @ Vector((a * sx, b * sy, d * sz)) for a in (-1, 1) for b in (-1, 1) for d in (-1, 1)]
		for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
			self.face([p[k] for k in q], material)

	def box(self, size, c, material):
		self.obox(size, T(c), material)

	def slab(self, x0, x1, y0, y1, z0, z1, material):
		self.box((x1 - x0, y1 - y0, z1 - z0), ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), material)

	def cyl(self, r, h, c, material, n=10, r2=None, caps=True, rot=0.0):
		cx, cy, cz = c
		r2 = r if r2 is None else r2
		lo = [(cx + r * math.cos(k / n * math.tau + rot), cy + r * math.sin(k / n * math.tau + rot), cz) for k in range(n)]
		hi = [(cx + r2 * math.cos(k / n * math.tau + rot), cy + r2 * math.sin(k / n * math.tau + rot), cz + h) for k in range(n)]
		for k in range(n):
			if r2 > 1e-6:
				self.face([lo[k], lo[(k + 1) % n], hi[(k + 1) % n], hi[k]], material)
			else:
				self.face([lo[k], lo[(k + 1) % n], hi[k]], material)
		if caps:
			self.face(lo[::-1], material)
			if r2 > 1e-6:
				self.face(hi, material)

	def lathe(self, prof, material, n=48, a1=0.0, a2=math.tau, c=(0.0, 0.0)):
		"""A surface of revolution through (r, z) points about the vertical through c. material: one name or one per band."""
		for i, ((r1, z1), (r2, z2)) in enumerate(zip(prof, prof[1:])):
			m = material if isinstance(material, str) else material[i]
			for k in range(n):
				a, b = a1 + (a2 - a1) * k / n, a1 + (a2 - a1) * (k + 1) / n
				q = [(c[0] + r * math.cos(t), c[1] + r * math.sin(t), z) for r, t, z in ((r1, a, z1), (r2, a, z2), (r2, b, z2), (r1, b, z1))]
				if r1 < 1e-6:
					q = q[1:]
				elif r2 < 1e-6:
					q = [q[0], q[1], q[3]]
				self.face(q, m)

	def arc_box(self, r1, r2, z1, z2, a1, a2, material, segs):
		"""A curved solid block about the ring centre."""
		self.lathe([(r2, z1), (r2, z2), (r1, z2), (r1, z1), (r2, z1)], material, n=segs, a1=a1, a2=a2)
		for a in (a1, a2):
			self.face([pol(r1, a, z1), pol(r2, a, z1), pol(r2, a, z2), pol(r1, a, z2)], material)

	def ring_uv(self, r1, r2, z, material, n=144, u_len=40.0, v_rep=1.0):
		rm = (r1 + r2) / 2
		for k in range(n):
			a, b = k / n * math.tau, (k + 1) / n * math.tau
			u0, u1 = a * rm / u_len, b * rm / u_len
			self.face([pol(r1, a, z), pol(r2, a, z), pol(r2, b, z), pol(r1, b, z)], material, uv=[(u0, 0), (u0, v_rep), (u1, v_rep), (u1, 0)])

	def beam(self, a, b, w, material, n=4, w2=None):
		a, b = Vector(a), Vector(b)
		d = (b - a).normalized()
		u = d.orthogonal().normalized()
		v = d.cross(u)
		w2 = w if w2 is None else w2
		ring = lambda c, ww: [c + (u * math.cos((k + 0.5) / n * math.tau) + v * math.sin((k + 0.5) / n * math.tau)) * ww / 2 for k in range(n)]
		ra, rb = ring(a, w), ring(b, w2)
		for k in range(n):
			self.face([ra[k], ra[(k + 1) % n], rb[(k + 1) % n], rb[k]], material)
		self.face(ra[::-1], material)
		self.face(rb, material)

	def gable(self, x0, x1, hw, z0, h, material, axis="x"):
		"""A triangular prism roof: ridge along x (or y) at z0 + h."""
		if axis == "x":
			a, b, c, d, e, f = (x0, -hw, z0), (x0, hw, z0), (x0, 0, z0 + h), (x1, -hw, z0), (x1, hw, z0), (x1, 0, z0 + h)
		else:
			a, b, c, d, e, f = (-hw, x0, z0), (hw, x0, z0), (0, x0, z0 + h), (-hw, x1, z0), (hw, x1, z0), (0, x1, z0 + h)
		for q in ((a, b, c), (d, f, e), (a, c, f, d), (b, e, f, c), (a, d, e, b)):
			self.face(list(q), material)

	def torus(self, R, r, m, material, n=28, k=6):
		for i in range(n):
			a, b = i / n * math.tau, (i + 1) / n * math.tau
			for j in range(k):
				c, d = j / k * math.tau, (j + 1) / k * math.tau
				q = [((R + r * math.cos(t)) * math.cos(s), (R + r * math.cos(t)) * math.sin(s), r * math.sin(t)) for s, t in ((a, c), (b, c), (b, d), (a, d))]
				self.face([m @ Vector(p) for p in q], material)

	def blob(self, r, c, material, squash=1.0, sub=1, jit=0.0, seed=0):
		bm = bmesh.new()
		bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
		rng = random.Random(seed)
		pos = {v.index: Vector(c) + Vector((v.co.x * r, v.co.y * r, v.co.z * r * squash)) * (1 + rng.uniform(-jit, jit)) for v in bm.verts}
		for fa in bm.faces:
			self.face([pos[v.index] for v in fa.verts], material)
		bm.free()

	def build(self):
		me = bpy.data.meshes.new(self.name)
		me.from_pydata([tuple(p) for p in self.v], [], self.f)
		for n in self.mats:
			me.materials.append(_mats[n] if n in _mats else mat(n))
		me.polygons.foreach_set("material_index", self.fm)
		if any(u is not None for u in self.uv):
			layer = me.uv_layers.new(name="UVMap")
			i = 0
			for face, uv in zip(self.f, self.uv):
				for k in range(len(face)):
					layer.data[i].uv = uv[k] if uv else (0, 0)
					i += 1
		me.update()
		return bpy.data.objects.new(self.name, me)


def place(p, angles=(0.0,), tag="mesh", sectors=1):
	"""Build p once, one object per angle sharing its mesh (rotated about the ring centre). sectors: pieces a full-circle module
	would be cut into in game, for the piece count."""
	ob = p.build()
	obs = []
	for i, a in enumerate(angles):
		o = ob if i == 0 else ob.copy()
		o.matrix_world = Rm(a)
		COLL.objects.link(o)
		obs.append(o)
	REG.append((p.name, ob, len(angles), tag, sectors))
	return obs


# --- Parts kit ---
def column(p, x, y, z0, h, r, n=12, cap="gold", base="marble3", shaft="marble"):
	p.box((r * 2.9, r * 2.9, r * 0.5), (x, y, z0 + r * 0.25), base)
	p.cyl(r * 1.2, r * 0.4, (x, y, z0 + r * 0.5), base, n=n)
	p.cyl(r, h - r * 2.0, (x, y, z0 + r * 0.9), shaft, n=n, r2=r * 0.84, caps=False)
	p.cyl(r * 0.9, r * 0.5, (x, y, z0 + h - r * 1.1), cap, n=n, r2=r * 1.3)
	p.box((r * 2.8, r * 2.8, r * 0.6), (x, y, z0 + h - r * 0.3), cap)


def bastion(p, x0, x1, hw, z=3.0, round_r=None):
	"""A platform thrown out from the terrace, with its own hanging keel."""
	if round_r:
		cx = (x0 + x1) / 2
		p.cyl(round_r, 12, (cx, 0, z - 12), "marble2", n=24)
		p.cyl(round_r + 3, 4, (cx, 0, z - 16), "gold", n=24)
		p.lathe([(round_r, z - 16), (round_r * 0.7, z - 60), (round_r * 0.25, z - 130), (0, z - 170)], ["marble3", "rock", "rock2"], n=12, c=(cx, 0))
		p.slab(R_TERRACE - 12, cx, -round_r * 0.55, round_r * 0.55, z - 12, z, "marble2")
		return
	p.slab(x0 - 12, x1, -hw, hw, z - 12, z, "marble2")
	p.slab(x0 - 12, x1 + 3, -hw - 3, hw + 3, z - 16, z - 12, "gold")
	cx, w = (x0 + x1) / 2, (x1 - x0) / 2
	lo = [(cx + a * w, b * hw, z - 16) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
	mid = [(cx + a * w * 0.6, b * hw * 0.6, z - 70) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
	tip = (cx, 0, z - 170)
	for k in range(4):
		p.face([lo[k], lo[(k + 1) % 4], mid[(k + 1) % 4], mid[k]], "marble3" if k % 2 else "rock")
		p.face([mid[k], mid[(k + 1) % 4], tip], "rock2" if k % 2 else "rock")


def steps(p, cx, hx, hy, z0, n, rise, run, material="marble"):
	for k in range(n):
		p.box(((hx - k * run) * 2, (hy - k * run) * 2, rise), (cx, 0, z0 + rise * (k + 0.5)), material if k % 2 == 0 else "marble2")
	return z0 + n * rise


def flame(p, c, s=1.0):
	x, y, z = c
	p.cyl(2.2 * s, 5.5 * s, (x, y, z), "flame", n=6, r2=0.0, caps=False)
	p.cyl(1.2 * s, 3.4 * s, (x, y, z), "flameCore", n=5, r2=0.0, caps=False)


def brazier(p, fx, c, s=1.0):
	"""A gold bowl on a marble stem; the flame goes to the effects module."""
	x, y, z = c
	p.cyl(1.6 * s, 6 * s, (x, y, z), "marble3", n=8, r2=1.1 * s)
	p.cyl(1.4 * s, 2.4 * s, (x, y, z + 6 * s), "gold", n=8, r2=3.6 * s)
	flame(fx, (x, y, z + 8.0 * s), s)
	FIRES.append((x, y, z + 9.0 * s))


def banner(p, x, z_top, length, w=16.0):
	"""A cloth hanging on a face that looks at the ring centre (toward -x), with a gold rod and disc."""
	p.box((2, w + 4, 2), (x - 1, 0, z_top + 1), "gold")
	p.box((0.6, w, length), (x - 1, 0, z_top - length / 2), "cloth")
	p.face([(x - 1.3, -w / 2, z_top - length), (x - 1.3, w / 2, z_top - length), (x - 1.3, 0, z_top - length - w * 0.6)], "cloth")
	with p.push(T((x - 1.6, 0, z_top - length * 0.42)) @ Rm(math.pi / 2, "Y")):
		p.cyl(w * 0.3, 0.5, (0, 0, 0), "gold", n=10)


def tree(p, c, s, seed, gold=False):
	x, y, z = c
	p.cyl(2.2 * s, 14 * s, (x, y, z), "trunk", n=6, r2=1.4 * s)
	rng = random.Random(seed)
	for k in range(4):
		a = rng.uniform(0, math.tau)
		m = ("leafGold" if gold and k % 2 else "leaf") if k % 3 else "leaf2"
		p.blob(rng.uniform(8, 11) * s, (x + math.cos(a) * 6 * s, y + math.sin(a) * 6 * s, z + (15 + k * 4) * s), m, squash=0.8, jit=0.12, seed=seed + k)


def cypress(p, c, h, r):
	x, y, z = c
	p.cyl(r * 0.25, h * 0.12, (x, y, z), "trunk", n=6)
	p.cyl(r, h * 0.38, (x, y, z + h * 0.1), "leaf2", n=7, r2=r * 0.8)
	p.cyl(r * 0.8, h * 0.52, (x, y, z + h * 0.48), "leaf2", n=7, r2=0.0, caps=False)


# --- The ring ---
def deck():
	p = P("RagaDeck")
	for i in range(1, LANES + 1):
		r1, r2 = R_IN + (i - 1) * LANE_W, R_IN + i * LANE_W
		p.ring_uv(r1, r2 - (1.0 if i < LANES else 0), 0.0, "laneA" if i % 2 else "laneB", u_len=22.0)
		if i < LANES:
			p.lathe([(r2 - 1.0, 0.02), (r2, 0.02)], "laneGold", n=144)
	# inner kerb (2.5 high, as built) with a gold cap line and a moulded face; outer rail (5 high, as built)
	p.lathe([(R_IN, 0), (R_IN, 0.9), (R_IN - 0.4, 0.9), (R_IN - 0.4, 1.5), (R_IN, 1.5), (R_IN, 2.5), (R_IN - 2, 2.5)], ["marble", "gold", "gold", "gold", "marble", "gold"], n=144)
	p.lathe([(R_IN - 2, 2.5), (R_IN - 6, 2.5), (R_IN - 6, 0.5), (R_IN - 8, -1.5)], ["marble", "marble2", "marble3"], n=144)
	# outer kerb: 1.2 high (the present rail is 5). The camera zone beyond it is level with the deck, so the eye on lanes 5 to 7
	# looks over nothing; two steps at its end lift the terrace to 3
	p.lathe([(R_OUT, 0), (R_OUT, 1.2), (R_OUT + 1, 1.2), (R_OUT + 2, 1.2), (R_OUT + 3, 1.2), (R_OUT + 3, 0)], ["marble", "marble", "laneGold", "marble", "marble2"], n=144)
	p.ring_uv(R_OUT + 3, CAM_ZONE_R, 0.0, "terrace", u_len=32.0, v_rep=1.0)
	p.lathe([(CAM_ZONE_R, 0), (CAM_ZONE_R, 1.5), (CAM_ZONE_R + 2, 1.5), (CAM_ZONE_R + 4, 1.5), (CAM_ZONE_R + 4, 3.0)], ["marble3", "gold", "marble", "marble3"], n=144)
	p.ring_uv(CAM_ZONE_R + 4, R_TERRACE - 8, 3.0, "terrace", u_len=32.0, v_rep=2.0)
	p.lathe([(R_TERRACE - 8, 3), (R_TERRACE - 8, 7), (R_TERRACE - 6, 7)], ["marble3", "gold"], n=144)
	p.lathe([(R_TERRACE - 6, 7), (R_TERRACE, 7), (R_TERRACE, -4)], ["marble", "marble2"], n=144)
	# the floating hull: banded, with a rock keel
	hull = [(R_TERRACE, -4), (R_TERRACE + 3, -4), (R_TERRACE + 3, -10), (R_TERRACE - 8, -24), (700, -58), (655, -96), (612, -118), (586, -112), (562, -78), (546, -32), (R_IN - 8, -8), (R_IN - 8, -1.5)]
	p.lathe(hull, ["marble2", "gold", "marble3", "marble2", "rock", "rock2", "rock3", "rock2", "rock", "marble3", "marble2"], n=144)
	# thresholds: a flat, low-contrast inlaid band across the lanes on each landmark's axis (a darker marble, never gold)
	for k in range(8):
		with p.push(Rm(k * math.pi / 4)):
			for y, w in ((-7.5, 1.6), (7.5, 1.6), (-4.6, 0.6), (4.6, 0.6)):
				p.face([(R_IN + 0.3, y - w / 2, 0.03), (R_OUT - 0.3, y - w / 2, 0.03), (R_OUT - 0.3, y + w / 2, 0.03), (R_IN + 0.3, y + w / 2, 0.03)], "inlay")
			for i in range(LANES):
				x = lane_r(i + 1)
				p.face([(x - 3.6, 0, 0.03), (x, -3.6, 0.03), (x + 3.6, 0, 0.03), (x, 3.6, 0.03)], "inlay")
				p.face([(x - 1.6, 0, 0.04), (x, -1.6, 0.04), (x + 1.6, 0, 0.04), (x, 1.6, 0.04)], "inlay2")
	return p


def deck_detail():
	"""One 22.5 degree sector of rail posts, kerb studs and hull ribs (instanced 16 times)."""
	p = P("RagaDeckDetail")
	half = math.radians(11.25)
	for k in range(9):
		a = -half + (k + 0.5) / 9 * 2 * half
		with p.push(Rm(a)):
			p.box((2.2, 2.2, 0.3), (R_OUT + 1.5, 0, 1.3), "gold")  # kerb stud
			p.box((3.0, 3.0, 0.5), (R_IN - 4, 0, 2.3), "gold")  # kerb stud, under the kerb's top
			p.box((6, 6, 4.0), (R_TERRACE - 4, 0, 5.0), "marble")  # parapet block
	for k in range(3):  # hull ribs and hanging lanterns under the terrace
		a = -half + (k + 0.5) / 3 * 2 * half
		with p.push(Rm(a)):
			p.beam((R_TERRACE - 2, 0, -8), (640, 0, -104), 9, "marble3")
			p.beam((640, 0, -104), (590, 0, -116), 7, "gold2")
			p.beam((548, 0, -30), (566, 0, -84), 6, "marble3")
	return p


def bay(fx):
	"""A colonnade bay on the terrace, around +X: 9 columns, entablature, gold cornice, a brazier at each end."""
	p = P("RagaColonnade")
	half, h, count, z0 = math.radians(6.2), 74.0, 9, 3.0
	p.arc_box(R_COL - 9, R_COL + 9, z0, z0 + 3, -half - 0.012, half + 0.012, "marble2", 8)
	for k in range(count):
		c = pol(R_COL, -half + 2 * half * k / (count - 1))
		column(p, c.x, c.y, z0 + 3, h, 4.4)
	top = z0 + 3 + h
	p.arc_box(R_COL - 7, R_COL + 7, top, top + 8, -half - 0.012, half + 0.012, "marble2", 8)
	p.arc_box(R_COL - 9, R_COL + 9, top + 8, top + 11, -half - 0.016, half + 0.016, "gold", 8)
	p.arc_box(R_COL - 6, R_COL + 6, top + 11, top + 17, -half - 0.004, half + 0.004, "marble", 8)
	for k in range(count - 1):  # dentil blocks and gold antefixes
		c = pol(R_COL, -half + 2 * half * (k + 0.5) / (count - 1))
		with p.push(T(c) @ Rm(math.atan2(c.y, c.x))):
			p.box((3, 6, 5), (-7.5, 0, top + 4), "gold2")
			p.cyl(2.2, 6, (0, 0, top + 17), "gold", n=4, r2=0.0, caps=False, rot=math.pi / 4)
	for s in (-1, 1):
		c = pol(R_COL - 2, s * (half + math.radians(1.9)))
		brazier(p, fx, (c.x, c.y, z0), 1.7)
	return p


def arch_full():
	"""Rendition A: the triumphal arch over all 7 lanes, kept, re-footed. The outer pylon stands past the camera zone; the inner
	foot is a slim pier in the kerb line instead of a 16 x 26 pylon, so it crosses the boss as a thin bar."""
	p = P("RagaArch")
	xi, xo, spring = 544.5, 690.0, 84.0
	p.box((26, 36, 4), (xo, 0, 5), "gold")
	p.box((22, 32, spring), (xo, 0, 3 + spring / 2), "marble")
	p.box((18, 36, spring - 20), (xo, 0, 3 + (spring - 20) / 2), "marble2")
	p.box((26, 36, 5), (xo, 0, spring + 3 + 2.5), "gold")
	p.box((16, 26, 34), (xo, 0, spring + 25), "marble")
	p.cyl(9, 16, (xo, 0, spring + 42), "gold", n=4, r2=0.0, caps=False, rot=math.pi / 4)
	banner(p, xo - 11.2, spring - 6, 54)
	p.box((4, 5, spring + 24), (xi, 0, (spring - 24) / 2), "marble")
	p.box((5, 6.5, 3), (xi, 0, spring), "gold")
	cr, span, n = (xi + xo) / 2, (xo - xi) / 2, 16
	pts = [Vector((cr - span * math.cos(k / n * math.pi), 0, spring + 2 + span * math.sin(k / n * math.pi) * 0.82)) for k in range(n + 1)]
	for a, b in zip(pts, pts[1:]):
		p.beam(a, b, 8, "marble2")
		p.beam(a + Vector((0, 0, 5.4)), b + Vector((0, 0, 5.4)), 3.4, "gold")
	p.box((10, 13, 16), (cr, 0, pts[n // 2].z + 3), "gold")
	return p


def arch_wing(fx):
	"""Rendition B: nothing crosses the lanes. A beacon pylon on the terrace with a gold crescent leaning in over the rail."""
	p = P("RagaWingPylon")
	xo, h = 690.0, 120.0
	p.box((28, 38, 4), (xo, 0, 5), "gold")
	p.box((22, 32, h), (xo, 0, 3 + h / 2), "marble")
	p.box((18, 36, h - 26), (xo, 0, 3 + (h - 26) / 2), "marble2")
	p.box((26, 36, 5), (xo, 0, h + 5.5), "gold")
	banner(p, xo - 11.2, h - 30, 60)
	n = 10
	pts = [Vector((xo - 4 - 44 * math.sin(k / n * 1.25), 0, h + 8 + 70 * (1 - math.cos(k / n * 1.25)) + 30 * k / n)) for k in range(n + 1)]
	for k, (a, b) in enumerate(zip(pts, pts[1:])):
		p.beam(a, b, 9 - k * 0.6, "gold", w2=9 - (k + 1) * 0.6)
	p.cyl(7, 4, (xo + 2, 0, h + 8), "gold", n=8, r2=11)
	flame(fx, (xo + 2, 0, h + 12), 3.2)
	FIRES.append((xo + 2, 0, h + 16))
	return p


def dais(fx):
	p = P("RagaDais")
	z = DAIS_TOP
	p.cyl(DAIS_R, DAIS_THICK, (0, 0, z - DAIS_THICK), "marble", n=64)
	# the seal: flat inlay, at most 0.15 over the top, so his feet stand on a flat floor
	for r1, r2, m in ((34, 40, "sealGlow"), (96, 102, "gold"), (150, 156, "sealGlow"), (182, 188, "gold")):
		p.lathe([(r1, z + 0.12), (r2, z + 0.12)], m, n=64)
	for k in range(16):
		a = k / 16 * math.tau
		with p.push(Rm(a)):
			p.face([(42, -1.5, z + 0.1), (94, -5 if k % 2 == 0 else -2, z + 0.1), (94, 5 if k % 2 == 0 else 2, z + 0.1), (42, 1.5, z + 0.1)], "sealGlow" if k % 2 == 0 else "gold")
			p.face([(104, -14, z + 0.06), (148, -20, z + 0.06), (148, 20, z + 0.06), (104, 14, z + 0.06)], "marble2" if k % 2 else "marble3")
	p.cyl(DAIS_R + 15, 6, (0, 0, z - 20), "gold", n=64)
	p.cyl(DAIS_R + 15, 40, (0, 0, z - 60), "marble2", n=64)
	for k in range(16):
		a = (k + 0.5) / 16 * math.tau
		with p.push(Rm(a)):
			p.box((8, 16, 40), (DAIS_R + 16, 0, z - 40), "marble")
			p.box((10, 18, 4), (DAIS_R + 16, 0, z - 22), "gold")
			if k % 2 == 0:  # a spout: cloud pours from the drum into the sea
				p.box((16, 10, 6), (DAIS_R + 22, 0, z - 52), "gold2")
				fx.face([(DAIS_R + 30, -5, z - 50), (DAIS_R + 30, 5, z - 50), (DAIS_R + 44, 9, -690), (DAIS_R + 44, -9, -690)], "fall")
	p.cyl(DAIS_R + 19, 5, (0, 0, z - 65), "gold", n=64)
	p.lathe([(DAIS_R + 15, z - 65), (150, z - 120), (84, z - 230), (40, z - 330), (0, z - 400)], ["marble3", "rock", "rock2", "rock3"], n=20)
	p.cyl(52, 14, (0, 0, z - 200), "gold2", n=20, r2=60)
	for k in range(8):
		a = (k + 0.25) / 8 * math.tau
		c = pol(120 - 9 * (k % 3), a, z - 150 - 22 * (k % 3))
		p.cyl(13, 70, (c.x, c.y, c.z - 70), "rock2", n=5, r2=0.0, caps=False)
		p.cyl(13, 16, (c.x, c.y, c.z), "rock", n=5, r2=5)
	return p


# --- Landmarks: one every 45 degrees, each built around +X on its own bastion, all past the camera zone ---
def lm_temple(fx):
	p = P("RagaLmTemple")
	bastion(p, 742, 968, 150)
	z = steps(p, 852, 108, 126, 3, 4, 6, 5)
	ys = [-98 + 28 * k for k in range(8)]
	h = 190.0
	for y in ys:
		column(p, 762, y, z, h, 9.5)
		column(p, 942, y, z, h, 9.5)
	for x in (792, 822, 852, 882, 912):
		for y in (-98, 98):
			column(p, x, y, z, h, 9.5)
	p.slab(790, 916, -74, 74, z, z + h, "marble3")
	p.slab(786, 791, -22, 22, z, z + 120, "gold2")
	p.slab(784, 787, -18, 18, z, z + 114, "recess")
	p.slab(752, 952, -110, 110, z + h, z + h + 20, "marble2")
	p.slab(749, 955, -113, 113, z + h + 20, z + h + 26, "gold")
	p.gable(751, 953, 112, z + h + 26, 62, "marble")
	p.gable(748, 752, 96, z + h + 30, 50, "roofBlue")
	p.cyl(20, 3, (746, 0, z + h + 48), "gold", n=16)
	with p.push(T((747, 0, z + h + 48)) @ Rm(math.pi / 2, "Y")):
		p.cyl(21, 3, (0, 0, 0), "gold", n=16)
	for x in (751, 953):
		p.cyl(8, 26, (x, 0, z + h + 88), "gold", n=6, r2=0.0, caps=False)
		for y in (-112, 112):
			p.cyl(6, 18, (x, y, z + h + 26), "gold", n=6, r2=0.0, caps=False)
	for s in (-1, 1):
		brazier(p, fx, (748, s * 134, 3), 3.0)
	return p


def lm_sun_gate(fx):
	p = P("RagaLmSunGate")
	bastion(p, 742, 872, 132)
	for s in (-1, 1):
		y = s * 88
		steps(p, 802, 30, 30, 3, 3, 5, 4)
		with p.push(T((0, y, 0))):
			p.box((44, 44, 14), (802, 0, 10), "marble2")
			p.box((48, 48, 4), (802, 0, 19), "gold")
			p.cyl(24, 290, (802, 0, 21), "marble", n=4, r2=13, rot=math.pi / 4)
			p.cyl(13.5, 34, (802, 0, 311), "gold", n=4, r2=0.0, caps=False, rot=math.pi / 4)
			for zz in (90, 170, 250):
				p.cyl(24 - (zz - 21) * 11 / 290 + 1.2, 5, (802, 0, zz), "gold", n=4, rot=math.pi / 4)
		p.beam((802, s * 80, 300), (802, s * 52, 262), 3.2, "gold2")
	m = T((802, 0, 222)) @ Rm(math.pi / 2, "Y")
	p.torus(60, 6.5, m, "gold", n=32)
	p.torus(44, 3, m, "gold2", n=28)
	for k in range(8):
		a = k / 8 * math.tau
		p.beam((802, 44 * math.cos(a), 222 + 44 * math.sin(a)), (802, 16 * math.cos(a), 222 + 16 * math.sin(a)), 3.4, "gold")
	p.blob(17, (802, 0, 222), "sunGlow", sub=2)
	for s in (-1, 1):
		brazier(p, fx, (750, s * 40, 3), 2.6)
	return p


def lm_gate(fx):
	p = P("RagaLmHeavenGate")
	bastion(p, 742, 902, 172)
	x0, x1, top = 772, 862, 236.0
	for s in (-1, 1):
		p.slab(x0, x1, s * 72 if s > 0 else -142, s * 142 if s > 0 else -72, 3, top, "marble")
		p.slab(x0 - 4, x1 + 4, (s * 70 if s > 0 else -146), (s * 146 if s > 0 else -70), 3, 21, "marble2")
		for y in (s * 86, s * 128):
			column(p, x0 - 9, y, 21, 170, 8.5)
		p.slab(x0 - 3, x0, s * 107 - 14, s * 107 + 14, 60, 150, "recess" if not G["window"] else "window")
	n = 12
	for k in range(n):  # the arch ring, in the y-z plane
		a, b = k / n * math.pi, (k + 1) / n * math.pi
		q = lambda r, t: ((x0 + x1) / 2, -r * math.cos(t), 150 + r * math.sin(t))
		for xa, xb in ((x0, x1),):
			p.face([(xa, q(72, a)[1], q(72, a)[2]), (xb, q(72, a)[1], q(72, a)[2]), (xb, q(72, b)[1], q(72, b)[2]), (xa, q(72, b)[1], q(72, b)[2])], "marble3")
		for xf in (x0 - 2, x1 + 2):
			p.face([(xf, q(72, a)[1], q(72, a)[2]), (xf, q(84, a)[1], q(84, a)[2]), (xf, q(84, b)[1], q(84, b)[2]), (xf, q(72, b)[1], q(72, b)[2])], "gold")
			top_a, top_b = (xf + (2 if xf < x1 else -2), q(72, a)[1], top), (xf + (2 if xf < x1 else -2), q(72, b)[1], top)
			p.face([(xf + (2 if xf < x1 else -2), q(72, a)[1], q(72, a)[2]), top_a, top_b, (xf + (2 if xf < x1 else -2), q(72, b)[1], q(72, b)[2])], "marble")
	p.slab(x0 - 6, x1 + 6, -148, 148, top, top + 8, "gold")
	p.slab(x0, x1, -140, 140, top + 8, top + 62, "marble")
	p.slab(x0 - 2, x0, -110, 110, top + 20, top + 50, "roofBlue")
	for k in range(7):
		p.cyl(8, 2, (x0 - 3, -90 + 30 * k, top + 35), "gold", n=4, rot=0)
	p.slab(x0 - 6, x1 + 6, -148, 148, top + 62, top + 70, "gold")
	for y in (-126, 0, 126):
		p.cyl(13, 30, ((x0 + x1) / 2, y, top + 70), "gold", n=6, r2=0.0, caps=False)
		p.blob(8, ((x0 + x1) / 2, y, top + 102), "sunGlow", sub=1)
	steps(p, 892, 30, 60, -15, 3, 6, 8)
	for s in (-1, 1):
		brazier(p, fx, (752, s * 58, 3), 3.0)
	return p


def lm_tholos(fx):
	p = P("RagaLmTholos")
	cx = 856.0
	bastion(p, 742, 970, 0, round_r=118)
	for k, r in enumerate((110, 102, 94)):
		p.cyl(r, 8, (cx, 0, 3 + 8 * k), "marble" if k % 2 == 0 else "marble2", n=24)
	z, h = 27.0, 150.0
	for k in range(16):
		c = pol(80, (k + 0.5) / 16 * math.tau)
		column(p, cx + c.x, c.y, z, h, 7.5)
	p.cyl(52, h, (cx, 0, z), "marble3", n=16)
	for k in range(8):
		c = pol(53, k / 8 * math.tau)
		p.box((6, 6, 70), (cx + c.x, c.y, z + 60), "window" if G["window"] else "recess")
	p.cyl(90, 16, (cx, 0, z + h), "marble2", n=24)
	p.cyl(95, 6, (cx, 0, z + h + 16), "gold", n=24)
	p.lathe([(92, z + h + 22), (80, z + h + 52), (56, z + h + 78), (26, z + h + 94), (0, z + h + 100)], "goldRoof", n=24, c=(cx, 0))
	p.cyl(6, 26, (cx, 0, z + h + 98), "gold", n=6)
	p.blob(11, (cx, 0, z + h + 132), "sunGlow", sub=1)
	for k in range(4):
		a = math.pi / 4 + k * math.pi / 2
		fx.face([(cx + 116 * math.cos(a) - 6 * math.sin(a), 116 * math.sin(a) + 6 * math.cos(a), -8), (cx + 116 * math.cos(a) + 6 * math.sin(a), 116 * math.sin(a) - 6 * math.cos(a), -8), (cx + 130 * math.cos(a) + 12 * math.sin(a), 130 * math.sin(a) - 12 * math.cos(a), -700), (cx + 130 * math.cos(a) - 12 * math.sin(a), 130 * math.sin(a) + 12 * math.cos(a), -700)], "fall")
	for s in (-1, 1):
		brazier(p, fx, (748, s * 44, 3), 2.6)
	return p


def lm_beacon(fx):
	p = P("RagaLmBeacon")
	bastion(p, 742, 902, 96)
	cx, z = 822.0, 3.0
	z = steps(p, cx, 74, 74, z, 3, 6, 6)
	for w, h in ((112, 100), (92, 92), (74, 88), (58, 80)):
		p.box((w, w, h), (cx, 0, z + h / 2), "marble" if w in (112, 74) else "marble2")
		for a in range(4):
			with p.push(T((cx, 0, 0)) @ Rm(a * math.pi / 2)):
				p.box((2, w * 0.24, h * 0.5), (w / 2 + 0.6, 0, z + h * 0.5), "window" if G["window"] else "recess")
				p.cyl(w * 0.12, 2, (w / 2 - 0.4, 0, z + h * 0.75), "window" if G["window"] else "recess", n=8)
				for s in (-1, 1):
					p.box((5, 7, h), (w / 2, s * (w / 2 - 3.5), z + h / 2), "marble3")
		p.box((w + 8, w + 8, 6), (cx, 0, z + h + 3), "gold")
		z += h + 6
	for a in range(4):
		c = pol(22, math.pi / 4 + a * math.pi / 2)
		column(p, cx + c.x, c.y, z, 44, 4.2)
	p.box((60, 60, 6), (cx, 0, z + 47), "gold")
	p.cyl(30, 34, (cx, 0, z + 50), "goldRoof", n=4, r2=0.0, caps=False, rot=math.pi / 4)
	p.blob(15, (cx, 0, z + 22), "sunGlow", sub=2)
	FIRES.append((cx, 0, z + 22))
	for s in (-1, 1):
		brazier(p, fx, (750, s * 60, 3), 2.6)
	return p


def lm_garden(fx):
	p = P("RagaLmGarden")
	bastion(p, 742, 942, 150)
	cx = 846.0
	for k, (hx, hy) in enumerate(((92, 136), (66, 104), (40, 70))):
		p.box((hx * 2, hy * 2, 34), (cx, 0, 3 + 34 * k + 17), "marble" if k % 2 == 0 else "marble2")
		p.box((hx * 2 + 6, hy * 2 + 6, 4), (cx, 0, 3 + 34 * (k + 1) - 2), "gold")
		p.box((hx * 2 - 14, hy * 2 - 14, 2), (cx, 0, 3 + 34 * (k + 1) + 1), "leaf")
		for j in range(-2, 3):  # blind arches on the retaining walls
			p.box((2, hy * 0.2, 22), (cx - hx - 0.6, j * hy * 0.36, 3 + 34 * k + 14), "recess")
		for s in (-1, 1):
			fx.face([(cx - hx - 2, s * hy * 0.72 - 7, 3 + 34 * (k + 1) - 4), (cx - hx - 2, s * hy * 0.72 + 7, 3 + 34 * (k + 1) - 4), (cx - hx - 5, s * hy * 0.72 + 8, 3 + 34 * k), (cx - hx - 5, s * hy * 0.72 - 8, 3 + 34 * k)], "fall")
	rng = random.Random(5)
	for k, (hx, hy) in enumerate(((92, 136), (66, 104))):
		zt = 3 + 34 * (k + 1) + 2
		for j in range(7 if k == 0 else 5):
			s = 1 if j % 2 else -1
			y = s * (hy - 14) if j < 4 else rng.uniform(-hy + 16, hy - 16)
			x = cx + rng.uniform(-hx + 12, hx - 12) if j < 4 else cx + s * (hx - 12)
			tree(p, (x, y, zt), rng.uniform(1.5, 2.3), 20 + j + 10 * k, gold=True)
	zt = 3 + 34 * 3 + 2
	for sx in (-1, 1):
		for sy in (-1, 0, 1):
			column(p, cx + sx * 26, sy * 50, zt, 62, 5)
	p.box((66, 124, 8), (cx, 0, zt + 66), "marble2")
	p.box((72, 130, 4), (cx, 0, zt + 72), "gold")
	for y in (-112, 112):
		cypress(p, (cx - 60, y, 37), 150, 15)
	cypress(p, (cx + 50, 0, 71), 130, 13)
	for s in (-1, 1):
		brazier(p, fx, (750, s * 60, 3), 2.6)
	return p


def lm_armillary(fx):
	p = P("RagaLmArmillary")
	cx = 856.0
	bastion(p, 742, 970, 0, round_r=112)
	for k, r in enumerate((98, 88, 78)):
		p.cyl(r, 7, (cx, 0, 3 + 7 * k), "marble" if k % 2 == 0 else "marble2", n=24)
	p.cyl(52, 50, (cx, 0, 24), "marble", n=12, r2=40)
	p.cyl(44, 6, (cx, 0, 74), "gold", n=12)
	for k in range(4):  # the cradle
		a = math.pi / 4 + k * math.pi / 2
		pts = [Vector((cx + (36 + 100 * math.sin(t / 6 * 1.2)) * math.cos(a), (36 + 100 * math.sin(t / 6 * 1.2)) * math.sin(a), 80 + 150 * (1 - math.cos(t / 6 * 1.2)))) for t in range(7)]
		for u, v in zip(pts, pts[1:]):
			p.beam(u, v, 8, "gold2")
	zc = 260.0
	for R, r, m in ((138, 7.5, Rm(math.radians(90), "Y")), (116, 6.5, Rm(math.radians(58), "X") @ Rm(math.radians(20), "Y")), (94, 5.5, Rm(math.radians(-50), "X") @ Rm(math.radians(-24), "Y")), (72, 4.5, Rm(math.radians(12), "X"))):
		p.torus(R, r, T((cx, 0, zc)) @ m, "gold", n=36)
	p.beam((cx, 0, zc - 150), (cx, 0, zc + 150), 5, "gold2", n=6)
	p.blob(24, (cx, 0, zc), "sunGlow", sub=2)
	FIRES.append((cx, 0, zc))
	for s in (-1, 1):
		brazier(p, fx, (748, s * 44, 3), 2.6)
	return p


def lm_colossi(fx):
	p = P("RagaLmColossalColumns")
	bastion(p, 742, 912, 156)
	z = steps(p, 826, 76, 144, 3, 2, 6, 6)

	def drum_col(x, y, h, r=24.0, cap=True):
		p.box((r * 2.7, r * 2.7, 10), (x, y, z + 5), "marble3")
		k, zz = 0, z + 10
		while zz < z + h - 1:
			hh = min(42.0, z + h - zz)
			p.cyl(r - 0.6 * (k % 2), hh, (x, y, zz), "marble" if k % 2 == 0 else "marble2", n=14)
			zz += hh
			k += 1
		if cap:
			p.cyl(r * 0.95, 12, (x, y, z + h), "gold", n=14, r2=r * 1.35)
			p.box((r * 2.9, r * 2.9, 10), (x, y, z + h + 17), "gold")

	drum_col(796, -104, 318)
	drum_col(796, -34, 318)
	p.slab(770, 822, -134, -4, z + 340, z + 372, "marble2")
	p.slab(766, 826, -138, 0, z + 372, z + 380, "gold")
	drum_col(796, 44, 214, cap=False)
	drum_col(868, 104, 128, cap=False)
	drum_col(868, -70, 86, cap=False)
	with p.push(T((800, 50, z + 262)) @ Rm(0.3, "X") @ Rm(0.2, "Y")):  # the broken top hangs in the air
		p.cyl(24, 40, (0, 0, 0), "marble", n=14)
		p.cyl(23, 12, (0, 0, 40), "gold", n=14, r2=32)
		p.box((70, 70, 10), (0, 0, 57), "gold")
	with p.push(T((862, 116, z + 172)) @ Rm(-0.5, "Y")):
		p.cyl(23, 36, (0, 0, 0), "marble2", n=14)
	with p.push(T((846, 30, z + 22)) @ Rm(math.pi / 2, "X")):
		p.cyl(23, 44, (0, 0, -22), "marble2", n=14)
	for k, (x, y, zz, s) in enumerate(((880, -20, 250, 12), (760, 120, 300, 9), (900, 60, 330, 7))):
		p.blob(s, (x, y, zz), "marble3", jit=0.25, seed=k)
	for s in (-1, 1):
		brazier(p, fx, (750, s * 150, 3), 2.6)
	return p


LANDMARKS = [("Great Temple", lm_temple), ("Sun Gate", lm_sun_gate), ("Heaven's Gate", lm_gate), ("Round Temple", lm_tholos), ("Beacon Tower", lm_beacon), ("Hanging Garden", lm_garden), ("Great Rings", lm_armillary), ("Colossal Columns", lm_colossi)]


def island(seed):
	"""A far floating island: rock keel, grass top, a small temple or trees. Scenery only, 1,300 to 2,600 studs out."""
	p = P(f"RagaIsland{seed}")
	rng = random.Random(seed)
	r = rng.uniform(150, 260)
	p.lathe([(r, 0), (r * 1.04, -14), (r * 0.8, -70), (r * 0.42, -190), (r * 0.12, -330), (0, -380)], ["marble3", "rock", "rock2", "rock3", "rock3"], n=11)
	p.cyl(r, 5, (0, 0, 0), "leaf", n=11, r2=r * 0.96)
	if seed % 2 == 0:
		z = steps(p, 0, r * 0.5, r * 0.36, 5, 3, 6, 6)
		for x in np.linspace(-r * 0.4, r * 0.4, 6):
			for y in (-r * 0.27, r * 0.27):
				column(p, float(x), y, z, r * 0.42, r * 0.03, n=8)
		p.slab(-r * 0.46, r * 0.46, -r * 0.33, r * 0.33, z + r * 0.42, z + r * 0.48, "marble2")
		p.gable(-r * 0.46, r * 0.46, r * 0.34, z + r * 0.48, r * 0.16, "marble")
		p.slab(-r * 0.48, r * 0.48, -r * 0.35, r * 0.35, z + r * 0.46, z + r * 0.49, "gold")
	else:
		for k in range(4):
			a = rng.uniform(0, math.tau)
			tree(p, (math.cos(a) * r * 0.5, math.sin(a) * r * 0.5, 5), rng.uniform(3, 4.5), seed * 7 + k, gold=True)
		for k in range(3):
			c = pol(r * 0.25, k * 2.1)
			column(p, c.x, c.y, 5, rng.uniform(60, 130), 9, n=8, cap="marble2" if k else "gold")
	return p


# --- Clouds: soft, welded, smooth. In game: sphere-mesh puffs, as the present arena's, and particles ---
def cloud_object(name, blobs, sub=2, material="cloud", tag="cloud"):
	bm = bmesh.new()
	for c, r, squash in blobs:
		ret = bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
		cv = Vector(c)
		off = Vector((cv.x * 0.013, cv.y * 0.017, cv.z * 0.011))
		for v in ret["verts"]:
			d = v.co.copy()
			k = 1 + 0.2 * noise.noise(d * 1.7 + off) + 0.08 * noise.noise(d * 4.1 + off)
			v.co = cv + Vector((d.x * r * k, d.y * r * k, d.z * r * squash * k))
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	me.materials.append(_mats[material])
	me.shade_smooth()
	ob = bpy.data.objects.new(name, me)
	COLL.objects.link(ob)
	REG.append((name, ob, 1, tag, 1))
	if tag == "cloud":
		PUFFS[0] += len(blobs)
	return ob


def clouds():
	rng = random.Random(11)
	base = -720.0
	# the sea: a wavy sheet out to the horizon
	bm = bmesh.new()
	rings = [0, 400, 900, 1500, 2300, 3400, 5000, 7500, 11000, 17000, 30000, 60000]
	n = 64
	vs = [[bm.verts.new(pol(r, k / n * math.tau, base + (60 * noise.noise(Vector((r * math.cos(k / n * math.tau), r * math.sin(k / n * math.tau), 0)) / 700) * (1 + i / 4) if i else 0))) for k in range(n)] for i, r in enumerate(rings)]
	for i in range(len(rings) - 1):
		for k in range(n):
			bm.faces.new([vs[i][k], vs[i + 1][k], vs[i + 1][(k + 1) % n], vs[i][(k + 1) % n]])
	me = bpy.data.meshes.new("RagaCloudSea")
	bm.to_mesh(me)
	bm.free()
	me.materials.append(_mats["cloudDeep"])
	me.shade_smooth()
	ob = bpy.data.objects.new("RagaCloudSea", me)
	COLL.objects.link(ob)
	REG.append(("RagaCloudSea", ob, 1, "cloud", 1))
	sea = []
	for _ in range(92):
		a, r = rng.uniform(0, math.tau), 250 + 9000 * rng.random() ** 1.6
		s = rng.uniform(170, 380) * (1 + r / 4000)
		sea.append((pol(r, a, base + s * 0.06), s, 0.3))
		if rng.random() < 0.5:
			sea.append((pol(r + s * 0.5, a + 0.4 * s / r, base + s * 0.2), s * 0.6, 0.45))
	cloud_object("RagaCloudSeaPuffs", sea, sub=3)
	# the lake: cloud fills the hole round the dais, always under the deck's level, so he stands knee-deep in it
	lake = []
	for k in range(90):
		a = rng.uniform(0, math.tau)
		r = rng.uniform(232, 500)
		s = rng.uniform(34, 62)
		s = min(s, 536 - r - 2, r - 200)
		top = rng.uniform(-40, -9) if r > 330 else rng.uniform(-60, -40)
		lake.append((pol(r, a, top - 0.5 * s), s, 0.5))
	cloud_object("RagaCloudLake", lake, sub=3)
	wisps = []
	for _ in range(30):
		a, r = rng.uniform(0, math.tau), rng.uniform(600, 1050)
		s = rng.uniform(50, 120)
		wisps.append((pol(r, a, -rng.uniform(150, 330)), s, 0.42))
	cloud_object("RagaCloudWisps", wisps)
	# the towers: cumulus piles on the horizon, the backdrop behind him on every part of the lap
	towers = []
	peaks = []
	for k in range(8):  # cloud peaks close behind the terrace, between the landmark axes so no landmark loses its sky
		for j in range(2):
			a = math.radians(45 * k + 22.5 + rng.uniform(-9, 9))
			c = pol(rng.uniform(1180, 1650), a)
			top = rng.uniform(140, 400)
			w = rng.uniform(170, 260)
			for i in range(6):
				t = i / 5
				off = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * w * (1.5 - 1.2 * t)
				peaks.append((c + off + Vector((0, 0, -330 + (top + 330 - w * 0.4) * t)), w * (1.15 - 0.5 * t), 0.62))
	cloud_object("RagaCloudPeaks", peaks, sub=3)
	for k in range(10):
		a = (k + rng.uniform(-0.3, 0.3)) / 10 * math.tau
		r = rng.uniform(2500, 3900)
		top = rng.uniform(380, 820) if k % 4 else rng.uniform(1050, 1500)
		w = rng.uniform(520, 820)
		c = pol(r, a)
		levels = 5
		for j in range(levels):
			t = j / (levels - 1)
			zc = base + 120 + (top - base - 120) * t
			spread = w * (1.2 - 0.85 * t**1.3)
			for i in range(3 if j < levels - 1 else 1):
				off = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * spread * (0.75 if j < levels - 1 else 0.1)
				towers.append((c + off + Vector((0, 0, zc)), spread * rng.uniform(0.45, 0.62), 0.6 if j else 0.4))
	cloud_object("RagaCloudTowers", towers, sub=3)
	sky_puffs = []
	for k in range(22):  # small clouds adrift in the air round the arena
		a, r = rng.uniform(0, math.tau), rng.uniform(1500, 3400)
		s = rng.uniform(110, 200)
		c = pol(r, a, rng.uniform(250, 1050))
		sky_puffs.append((c, s, 0.42))
		if k % 2:
			sky_puffs.append((c + Vector((s * 0.9, s * 0.3, -s * 0.1)), s * 0.7, 0.42))
	cloud_object("RagaCloudAdrift", sky_puffs, sub=3)
	bank = []
	for k in range(30):  # the horizon bank, as the present arena's ring of big puffs
		a = (k + rng.uniform(-0.2, 0.2)) / 30 * math.tau
		bank.append((pol(rng.uniform(5200, 6200), a, base + rng.uniform(250, 650)), rng.uniform(1300, 1700), 0.5))
	cloud_object("RagaCloudBank", bank, sub=3)


def mist():
	"""Effects only: a low ring of mist on the dais where he stands and rises (particles in game), hidden in the plan."""
	rng = random.Random(3)
	blobs = []
	for k in range(26):
		a = k / 26 * math.tau + rng.uniform(-0.1, 0.1)
		r = rng.uniform(150, 196)
		blobs.append((pol(r, a, DAIS_TOP + rng.uniform(0, 4)), rng.uniform(16, 30), 0.35))
	return cloud_object("RagaDaisMist", blobs, sub=2, tag="fx")


# --- Boss and runners ---
class Boss:
	def __init__(self):
		assert os.path.exists(BOSS_BLEND), "run build_raga_arena_v2_model.py first"
		with bpy.data.libraries.load(BOSS_BLEND) as (src, dst):
			dst.objects = list(src.objects)
		for o in dst.objects:
			COLL.objects.link(o)
		self.root = next(o for o in dst.objects if o.parent is None and o.type == "EMPTY")
		self.meshes = [o for o in dst.objects if o.type == "MESH"]
		self.tris = sum(len(o.data.polygons) for o in self.meshes)
		self.pose(1.0, 0.0)
		bpy.context.view_layer.update()
		zs = [(o.matrix_world @ v.co).z for o in self.meshes for v in o.data.vertices]
		head = [(o.matrix_world @ v.co).z for o in self.meshes if o.name.startswith("Head") for v in o.data.vertices]
		self.reach = max(math.hypot(*(o.matrix_world @ v.co).xy) for o in self.meshes for v in o.data.vertices)
		self.low, self.top, self.head = min(zs) - DAIS_TOP, max(zs) - DAIS_TOP, max(head) - DAIS_TOP

	def pose(self, growth, below):
		self.root.matrix_world = T((0, 0, DAIS_TOP - below)) @ Rm(FRONT_A + math.pi / 2) @ S(UNIT * growth)


def runners():
	obs = []
	for col in ("run1", "run2", "run3", "run2", "run3", "run1", "run1", "run2", "run3"):
		p = P("RunnerStandIn")
		u = RUNNER_H / 5.6
		with p.push(S(u)):
			for s in (-1, 1):
				p.box((0.9, 0.9, 2.5), (s * 0.5, 0, 1.25), "runDark")
				p.box((0.8, 0.8, 2.0), (s * 1.4, 0, 3.4), col)
			p.box((2.0, 1.0, 2.0), (0, 0, 3.5), col)
			p.box((1.2, 1.2, 1.2), (0, 0, 5.0), "runSkin")
			p.box((1.3, 1.3, 0.4), (0, 0.05, 5.4), "runDark")
		obs.append(place(p, tag="runner")[0])
	return obs


def set_spot(runner_obs, th, lane):
	"""The local team of 3 in a line (the camera follows its front runner), and two other teams ahead on other lanes."""
	others = [l for l in (2, 6, 4, 1) if l != lane][:2]
	spots = [(lane, 0), (lane, -8), (lane, -16)] + [(others[0], 130 - 8 * k) for k in range(3)] + [(others[1], 330 - 8 * k) for k in range(3)]
	for ob, (ln, off) in zip(runner_obs, spots):
		a = th + off / lane_r(ln)
		ob.matrix_world = T(pol(lane_r(ln), a, 0)) @ Rm(a + math.pi)


# --- World, lights, camera ---
def setup(scene):
	for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
		try:
			scene.render.engine = eng
			break
		except TypeError:
			pass
	ee = scene.eevee
	ee.taa_render_samples = 16 if FAST else 48
	for k, v in (("use_shadows", True), ("shadow_pool_size", "1024"), ("shadow_resolution_scale", 0.5), ("use_raytracing", True), ("use_volumetric_shadows", False), ("volumetric_tile_size", "4"), ("volumetric_samples", 96), ("volumetric_start", 2.0), ("volumetric_end", 26000.0), ("volumetric_sample_distribution", 0.9), ("fast_gi_method", "AMBIENT_OCCLUSION_ONLY"), ("fast_gi_distance", 80.0)):
		try:
			setattr(ee, k, v)
		except (AttributeError, TypeError) as e:
			print("EEVEE setting skipped:", k, e)
	scene.render.resolution_x, scene.render.resolution_y = RES
	scene.render.image_settings.file_format = "PNG"
	scene.view_settings.view_transform = "AgX"
	try:
		scene.view_settings.look = G["look"]
	except TypeError:
		pass
	scene.view_settings.exposure = G["exposure"]
	world = bpy.data.worlds.new("RagaWorld")
	scene.world = world
	nt = world.node_tree
	bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
	env = nt.nodes.new("ShaderNodeTexEnvironment")
	env.image = sky_image(G["sky"], G["sun"])
	# the camera sees the drawn sky; the scene is lit by a flat ambience with some of the sky in it (Roblox: Ambient + sky)
	amb = nt.nodes.new("ShaderNodeMix")
	amb.data_type = "RGBA"
	amb.inputs["Factor"].default_value = 0.35
	amb.inputs["A"].default_value = tuple(c * G["amb_s"] for c in rgb(G["amb"])[:3]) + (1,)
	nt.links.new(env.outputs["Color"], amb.inputs["B"])
	mix = nt.nodes.new("ShaderNodeMix")
	mix.data_type = "RGBA"
	nt.links.new(nt.nodes.new("ShaderNodeLightPath").outputs["Is Camera Ray"], mix.inputs["Factor"])
	nt.links.new(amb.outputs["Result"], mix.inputs["A"])
	nt.links.new(env.outputs["Color"], mix.inputs["B"])
	tint = nt.nodes.new("ShaderNodeMix")  # the phase grade of the world
	tint.data_type, tint.blend_type = "RGBA", "MULTIPLY"
	tint.inputs["Factor"].default_value = 1.0
	tint.inputs["B"].default_value = (1, 1, 1, 1)
	nt.links.new(mix.outputs["Result"], tint.inputs["A"])
	nt.links.new(tint.outputs["Result"], bg.inputs["Color"])
	G["tint"] = tint.inputs["B"]
	az, el, energy, col = G["sun"]
	sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
	d = pol(math.cos(math.radians(el)), math.radians(az), math.sin(math.radians(el)))
	sun.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
	sun.data.energy, sun.data.color, sun.data.angle = energy, col, math.radians(2.5)
	for k, v in (("shadow_maximum_resolution", 0.5), ("shadow_filter_radius", 1.5)):  # studs: the default 1 mm limit overflows the shadow pool
		try:
			setattr(sun.data, k, v)
		except (AttributeError, TypeError) as e:
			print("sun setting skipped:", k, e)
	scene.collection.objects.link(sun)
	G["sun_ob"] = sun
	G["lights"] = []
	for k in range(G["real_lights"]):  # pooled: moved to the fires nearest the camera before each shot, as a client would
		lt = bpy.data.objects.new("FireLight", bpy.data.lights.new("FireLight", "POINT"))
		lt.data.color, lt.data.energy, lt.data.shadow_soft_size, lt.data.use_shadow = (1.0, 0.55, 0.22), 60000, 4, False
		lt.data.use_custom_distance, lt.data.cutoff_distance = True, 60.0  # a PointLight reaches 60 studs at most
		scene.collection.objects.link(lt)
		G["lights"].append(lt)
	assert len(G["lights"]) <= BUDGET["lights"]
	if G["haze"] > 0:  # air: distance fades to the sky's colour
		bm = bmesh.new()
		bmesh.ops.create_cube(bm, size=1)
		me = bpy.data.meshes.new("RagaAir")
		bm.to_mesh(me)
		bm.free()
		ob = bpy.data.objects.new("RagaAir", me)
		ob.scale, ob.location = (52000, 52000, 3400), (0, 0, 900)
		m = bpy.data.materials.new("RagaAirMat")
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
		G["air"] = ob
	ng = bpy.data.node_groups.new("RagaComp", "CompositorNodeTree")
	ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
	rl, glare, out = ng.nodes.new("CompositorNodeRLayers"), ng.nodes.new("CompositorNodeGlare"), ng.nodes.new("NodeGroupOutput")
	glare.inputs["Type"].default_value = "Bloom"
	glare.inputs["Threshold"].default_value = 1.2
	glare.inputs["Size"].default_value = 0.6
	glare.inputs["Strength"].default_value = 0.35
	glare.name = "Glare"
	ng.links.new(rl.outputs["Image"], glare.inputs["Image"])
	ng.links.new(glare.outputs["Image"], out.inputs["Image"])
	scene.compositing_node_group = ng
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.sensor_fit = "VERTICAL"
	cam.data.clip_start, cam.data.clip_end = 0.5, 90000
	scene.collection.objects.link(cam)
	scene.camera = cam
	return cam


def set_phase(scene, boss, phase, below=0.0):
	"""1: the profile as drawn. 2: the rule (darkish, no red tint), boss 1.25 x. '2red': NOT the rule, the retired blood-red tone."""
	az, el, energy, col = G["sun"]
	grade = {1: ((1, 1, 1), 1.0, col, 0.0), 2: ((0.5, 0.51, 0.62), 0.5, tuple(0.6 * c + 0.4 * 0.8 for c in col), -0.3), "2red": ((0.62, 0.16, 0.14), 0.5, (1.0, 0.3, 0.22), -0.1)}[phase]
	G["tint"].default_value = grade[0] + (1,)
	G["sun_ob"].data.energy, G["sun_ob"].data.color = energy * grade[1], grade[2]
	scene.view_settings.exposure = G["exposure"] + grade[3]
	emit = bsdf_of(_mats["cloud"]).inputs
	ec = rgb(G["cloud_emit"][0])
	emit["Emission Color"].default_value = tuple(ec[i] * grade[0][i] for i in range(3)) + (1,)
	if "air" in G:
		vs = next(n for n in G["air"].data.materials[0].node_tree.nodes if n.type == "VOLUME_SCATTER")
		vs.inputs["Color"].default_value = tuple(G["haze_col"][i] * (grade[0][i] if phase != 1 else 1) ** 0.5 for i in range(3)) + (1,)
	bsdf_of(_mats["sealGlow"]).inputs["Emission Strength"].default_value = G["seal"] * (1 if phase == 1 and not below else 4)
	boss.pose(1.0 if phase == 1 else GROWTH, below)


def pool_lights(eye):
	if not G["lights"]:
		return
	near = sorted(FIRES_WORLD, key=lambda f: (Vector(f) - Vector(eye)).length)
	for lt, f in zip(G["lights"], near):
		lt.location = Vector(f) + Vector((0, 0, 4))


def aim(cam, eye, look, fov):
	eye, look = Vector(eye), Vector(look)
	cam.location = eye
	cam.rotation_euler = (look - eye).to_track_quat("-Z", "Y").to_euler()
	cam.data.angle_y = math.radians(fov)
	bpy.context.view_layer.update()


def event_pose(lane, th):
	"""The locked event camera (Client/RunnerView): the eye is zoom studs back along the view line from the runner's torso, lifted
	to at least eye studs over the deck; yaw degrees inward of the running direction, pitch degrees up; vertical FOV."""
	focus = pol(lane_r(lane), th, 3.0)
	y, pt = math.radians(CAM["yaw"]), math.radians(CAM["pitch"])
	tan = Vector((-math.sin(th), math.cos(th), 0))
	flat = tan * math.cos(y) - pol(1, th, 0) * math.sin(y)
	look = flat * math.cos(pt) + Vector((0, 0, math.sin(pt)))
	eye = focus - look * CAM["zoom"]
	eye.z = max(eye.z, CAM["eye"])
	assert math.hypot(eye.x, eye.y) < CAM_ZONE_R - 4, "the eye leaves the camera zone"
	return eye, eye + look * 100, CAM["fov"]


def plan_overlay():
	"""For the plan: the lane band tinted and ruled, the fixed radii and my limits ringed and labelled, the landmarks named."""
	obs = []
	glow_mat("ovBand", "#30B0FF", 1.2, 0.42)
	glow_mat("ovLine", "#103A8C", 1.5)
	glow_mat("ovRed", "#C00010", 1.0)
	glow_mat("ovText", "#101020", 1.0)
	p = P("OverlayPlan")
	p.lathe([(R_IN, 9.0), (R_OUT, 9.0)], "ovBand", n=144)
	for i in range(LANES + 1):
		r = R_IN + i * LANE_W
		p.lathe([(r - 1.2, 9.2), (r + 1.2, 9.2)], "ovLine", n=144)
	for r in (DAIS_R, SWEEP_R, CAM_ZONE_R):
		for k in range(72):  # dashed
			a = k / 72 * math.tau
			p.arc_box(r - 2.5, r + 2.5, 400, 401, a, a + math.tau / 144, "ovRed", 2)
	obs += place(p, tag="overlay")

	def label(text, pos, size=30, mat_name="ovText", rot=0.0):
		size *= 1.9
		cu = bpy.data.curves.new("OverlayText", "FONT")
		cu.body, cu.size, cu.align_x, cu.align_y = text, size, "CENTER", "CENTER"
		cu.materials.append(_mats[mat_name])
		t = bpy.data.objects.new("OverlayText", cu)
		t.matrix_world = T(pos) @ Rm(rot)
		COLL.objects.link(t)
		obs.append(t)

	label("DAIS r 190, flat, 50 under the deck", (0, -240, 420), 27, "ovRed")
	label("his sweep (Phase 2): clear inside r 536", (0, -480, 420), 27, "ovRed")
	label("LANE BAND r 550 to 630, 7 lanes: nothing on it", (0, 480, 420), 27)
	label("camera zone to r 668: nothing over 1.5", (-560, -800, 420), 27, "ovRed")
	for k, (name, _) in enumerate(LANDMARKS):
		a = k * math.pi / 4
		c = pol(1040 if abs(math.sin(a)) > 0.5 else 1300, a, 420)
		label(f"{k * 45}: {name}", (c.x, c.y, 420), 24)
	return obs


def shots():
	th = TH0
	wide_a = th - math.radians(10)
	ev = lambda lane, t: event_pose(lane, t)
	return [
		dict(name="01_event_p1", cam=ev(4, th), lane=4, th=th, phase=1),
		dict(name="02_event_p2", cam=ev(4, th), lane=4, th=th, phase=2),
		dict(name="02b_event_p2_blood_red_NOT_THE_RULE", cam=ev(4, th), lane=4, th=th, phase="2red"),
		dict(name="03_event_lane1", cam=ev(1, th), lane=1, th=th, phase=1),
		dict(name="04_event_lane7", cam=ev(7, th), lane=7, th=th, phase=1),
		dict(name="05_event_half_lap", cam=ev(4, th + math.pi), lane=4, th=th + math.pi, phase=1),
		dict(name="06_wide", cam=(pol(2150, wide_a, 1250), Vector((0, 0, 40)), 46), lane=4, th=th, phase=1),
		dict(name="07_dais_rise", cam=(pol(470, th + math.radians(10), 95), Vector((0, 0, 40)), 62), lane=4, th=th, phase=1, below=0.52 * (BOSS_TOTAL + DAIS_THICK)),
		dict(name="09_event_arch_passing", cam=ev(4, math.radians(-112.5 - 3.0)), lane=4, th=math.radians(-112.5 - 3.0), phase=1, only="full"),
		dict(name="08_plan", cam=(Vector((0, 0, 3000)), None, 0), lane=4, th=th, phase=1, ortho=2360.0),
	]


# --- Checks and counts ---
def checks(boss):
	bad = []
	for name, ob, inst, tag, _ in REG:
		if tag != "mesh":
			continue
		for o in [x for x in bpy.data.objects if x.data is ob.data]:
			mw = o.matrix_world
			for v in ob.data.vertices:
				w = mw @ v.co
				r = math.hypot(w.x, w.y)
				if R_IN + 0.01 < r < R_OUT - 0.01 and 0.25 < w.z < 60:
					bad.append((name, "lane band", round(r), round(w.z, 1)))
				elif R_OUT <= r < CAM_ZONE_R and CAM_ZONE_H + 0.01 < w.z < 60:
					bad.append((name, "camera zone", round(r), round(w.z, 1)))
				elif r < SWEEP_R and w.z > DAIS_TOP + 0.2:
					bad.append((name, "boss sweep", round(r), round(w.z, 1)))
	assert not bad, bad[:8]
	assert abs(boss.top - BOSS_TOTAL) < 4 and abs(boss.low) < 0.5, (boss.head, boss.low, boss.top)
	print(f"CHECKS ok: lane band, camera zone and boss sweep clear; boss feet {boss.low:.1f}, Head part top (with its wings) {boss.head:.1f}, wheel top {boss.top:.1f} (rule {BOSS_TOTAL:.1f}), rest reach {boss.reach:.0f}")


def report(rend, boss):
	rows, tris, pieces, fx_tris, fx_pieces = [], 0, 0, 0, 0
	for name, ob, inst, tag, sectors in REG:
		if tag in ("runner", "overlay", "cloud"):
			continue
		ob.data.calc_loop_triangles()
		by = {}
		for tri in ob.data.loop_triangles:
			mn = ob.data.materials[tri.material_index].name
			cls = "fx" if (mn in FX_MATS or tag == "fx") else CLASS.get(mn, "palette")
			by[cls] = by.get(cls, 0) + 1
		t = sum(n for k, n in by.items() if k != "fx") * inst
		pc = sum(1 for k in by if k != "fx") * inst * sectors
		fx_tris += by.get("fx", 0) * inst
		fx_pieces += (1 if "fx" in by else 0) * inst
		tris += t
		pieces += pc
		if t:
			rows.append((name, t // inst, inst, pc))
			print(f"TRIS {name}: {t // inst} x {inst} = {t}; pieces {pc}")
	big = max(r[1] for r in rows)
	print(f"BUDGET rendition {rend}: {tris} mesh triangles (limit {BUDGET['tris']}), {pieces} placed pieces (limit {BUDGET['pieces']}), {len(rows)} unique meshes, largest {big}; effects {fx_tris} tris in {fx_pieces} pieces; cloud puffs {PUFFS[0]} (limit {BUDGET['puffs']}); real point lights {G['real_lights']} (limit {BUDGET['lights']}) plus the sun; standing fires {len(FIRES_WORLD)}; boss {boss.tris} tris")
	assert tris <= BUDGET["tris"] and pieces <= BUDGET["pieces"] and PUFFS[0] <= BUDGET["puffs"], (tris, pieces, PUFFS[0])
	os.makedirs(BUILD, exist_ok=True)
	with open(os.path.join(BUILD, f"raga_arena_v2{rend.lower()}_report.json"), "w") as f:
		json.dump(dict(rendition=rend, tris=tris, pieces=pieces, unique=len(rows), largest=big, fx_tris=fx_tris, fx_pieces=fx_pieces, puffs=PUFFS[0], lights=G["real_lights"], fires=len(FIRES_WORLD), rows=rows), f, indent=1)


FIRES_WORLD = []


def main(rend, extend=None):
	"""extend(stage, ctx): a later pass's hook, called at 'materials', 'built' and before each shot ('shot')."""
	global COLL
	bpy.ops.wm.read_factory_settings(use_empty=True)
	G.clear()
	G.update(RENDITIONS[rend])
	os.makedirs(OUT, exist_ok=True)
	os.makedirs(BUILD, exist_ok=True)
	scene = bpy.context.scene
	COLL = scene.collection
	tex_mat("laneA", tx_slabs(1, "#EFEBE2", 8, 2), rough=0.85)
	tex_mat("laneB", tx_slabs(2, "#E3DCCD", 8, 2), rough=0.85)
	tex_mat("terrace", tx_slabs(3, "#DDD5C4", 8, 4, tone=0.05, joint=0.1), rough=0.75)
	glow_mat("flame", "#FF7A1E", G["fire"])
	glow_mat("flameCore", "#FFD860", G["fire"] * 1.8)
	glow_mat("window", "#FFB850", max(G["window"], 0.01))
	glow_mat("sunGlow", "#FFE9A0", G["orb"])
	glow_mat("sealGlow", "#FFD070", G["seal"])
	glow_mat("fall", "#F4F8FF", 0.9, 0.5)
	cm = bpy.data.materials.new("cloud")
	cb = bsdf_of(cm)
	cb.inputs["Base Color"].default_value = (0.94, 0.95, 0.98, 1)
	cb.inputs["Roughness"].default_value = 1.0
	cb.inputs["Emission Color"].default_value = rgb(G["cloud_emit"][0])
	lw = cm.node_tree.nodes.new("ShaderNodeLayerWeight")  # brighter toward the silhouette: a soft, lit-through edge
	lw.inputs["Blend"].default_value = 0.35
	mul = cm.node_tree.nodes.new("ShaderNodeMath")
	mul.operation = "MULTIPLY_ADD"
	mul.inputs[1].default_value, mul.inputs[2].default_value = G["cloud_emit"][1] * 1.1, G["cloud_emit"][1] * 0.75
	cm.node_tree.links.new(lw.outputs["Facing"], mul.inputs[0])
	cm.node_tree.links.new(mul.outputs[0], cb.inputs["Emission Strength"])
	_mats["cloud"] = cm
	cd = bpy.data.materials.new("cloudDeep")
	db = bsdf_of(cd)
	db.inputs["Base Color"].default_value = rgb(G["deep"])
	db.inputs["Roughness"].default_value = 1.0
	nt = cd.node_tree
	geo, ln, mr, mx = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeVectorMath"), nt.nodes.new("ShaderNodeMapRange"), nt.nodes.new("ShaderNodeMix")
	ln.operation = "LENGTH"
	mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = 2500.0, 16000.0
	mx.data_type = "RGBA"
	mx.inputs["A"].default_value, mx.inputs["B"].default_value = rgb(G["deep"]), rgb(G["far"])
	nt.links.new(geo.outputs["Position"], ln.inputs[0])
	nt.links.new(ln.outputs["Value"], mr.inputs["Value"])
	nt.links.new(mr.outputs["Result"], mx.inputs["Factor"])
	nt.links.new(mx.outputs["Result"], db.inputs["Emission Color"])
	nt.links.new(mx.outputs["Result"], db.inputs["Base Color"])
	db.inputs["Emission Strength"].default_value = 0.6
	_mats["cloudDeep"] = cd
	if extend:
		extend("materials", None)

	fx = P("RagaFx")
	place(deck(), sectors=8)
	place(deck_detail(), [math.radians(22.5 * k + 11.25) for k in range(16)])
	place(dais(fx))
	bay_fx = P("RagaBayFx")
	bay_angles = [math.radians(45 * k + off) for k in range(8) for off in (11.5, 33.5)]
	place(bay(bay_fx), bay_angles)
	place(bay_fx, bay_angles, tag="fx")
	arch_angles = [math.radians(22.5 + 45 * k) for k in range(8)]
	if G["arches"] == "full":
		place(arch_full(), arch_angles)
	else:
		wing_fx = P("RagaWingFx")
		place(arch_wing(wing_fx), arch_angles)
		place(wing_fx, arch_angles, tag="fx")
	for k, (_, fn) in enumerate(LANDMARKS):
		lfx = P(f"RagaLmFx{k}")
		place(fn(lfx), [k * math.pi / 4])
		if lfx.f:
			place(lfx, [k * math.pi / 4], tag="fx")
	rng = random.Random(4)
	for k in range(9):
		a = (k + 0.37) / 9 * math.tau
		m = T(pol(rng.uniform(1150, 1900), a, rng.uniform(120, 640))) @ Rm(rng.uniform(0, 6))
		ob = place(island(k), tag="mesh")[0]
		ob.matrix_world = m
		with fx.push(m):
			fx.face([(60, -14, -8), (60, 14, -8), (74, 22, -900), (74, -22, -900)], "fall")
	place(fx, tag="fx")
	clouds()
	mist_ob = mist()
	glow_mat("beam", "#FFE9B0", 1.2, 0.035)
	bp = P("RagaRiseBeam")
	bp.cyl(150, 900, (0, 0, DAIS_TOP), "beam", n=32, r2=205, caps=False)
	bp.cyl(96, 900, (0, 0, DAIS_TOP), "beam", n=24, r2=120, caps=False)
	bp.cyl(125, 900, (0, 0, DAIS_TOP), "beam", n=24, r2=160, caps=False)
	bp.cyl(60, 900, (0, 0, DAIS_TOP), "beam", n=24, r2=80, caps=False)
	beam_ob = place(bp, tag="fx")[0]
	boss = Boss()
	runner_obs = runners()
	bpy.context.view_layer.update()
	# every standing fire in world space (bay and pylon fires are instanced; landmark fires once each)
	FIRES_WORLD.clear()
	seen = set()
	for o in bpy.data.objects:
		if o.type == "MESH" and o.data.materials and any(m and m.name == "flame" for m in o.data.materials):
			for poly in o.data.polygons:
				if o.data.materials[poly.material_index].name == "flameCore":
					c = o.matrix_world @ poly.center
					key = (round(c.x / 6), round(c.y / 6))
					if key not in seen:
						seen.add(key)
						FIRES_WORLD.append((c.x, c.y, c.z))
	ctx = dict(scene=scene, boss=boss, runners=runner_obs, mist=mist_ob, rend=rend)
	if extend:
		extend("built", ctx)
	checks(boss)
	report(rend, boss)

	cam = setup(scene)
	ctx["cam"] = cam
	overlay = plan_overlay()
	bpy.context.preferences.filepaths.save_version = 0
	if "--save" in ARGV:
		bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BUILD, f"raga_arena_v2{rend.lower()}.blend"))
	conv = bpy.data.scenes.new("Convert")  # a plain scene to store the PNG as JPEG without a second view transform
	conv.view_settings.view_transform = "Standard"
	conv.render.image_settings.file_format = "JPEG"
	conv.render.image_settings.quality = 88
	want = [a for a in ARGV if not a.startswith("--")]
	prefix = G.get("prefix", f"RagaArenaV2{rend}")
	for sh in shots() + G.get("extra_shots", []):
		name = sh["name"]
		if want and not any(w in name for w in want):
			continue
		if sh.get("only") and sh["only"] != G["arches"]:
			continue
		ortho = sh.get("ortho")
		set_spot(runner_obs, sh["th"], sh["lane"])
		set_phase(scene, boss, sh["phase"], sh.get("below", 0.0))
		for o in overlay:
			o.hide_render = not ortho
		for o in bpy.data.objects:
			if o.name.startswith(("RagaCloudLake", "RagaDaisMist")):
				o.hide_render = bool(ortho)
		if "air" in G:
			G["air"].hide_render = bool(ortho)
		beam_ob.hide_render = not sh.get("below")
		cam.data.type = "ORTHO" if ortho else "PERSP"
		scene.compositing_node_group.nodes["Glare"].inputs["Strength"].default_value = 0 if ortho else 0.35
		eye, look, fov = sh["cam"]
		if ortho:
			cam.data.ortho_scale = ortho
			cam.location, cam.rotation_euler = eye, (0, 0, 0)
		else:
			aim(cam, eye, look, fov)
		pool_lights(eye)
		if extend:
			extend("shot", dict(ctx, shot=sh))
		png = os.path.join(BUILD, f"{prefix}_{name}.png")
		scene.render.filepath = png
		bpy.ops.render.render(write_still=True)
		img = bpy.data.images.load(png)
		jpg = os.path.join(OUT, f"{prefix}_{name}.jpg")
		img.save_render(jpg, scene=conv)
		bpy.data.images.remove(img)
		os.remove(png)
		print("SHOT", jpg)
