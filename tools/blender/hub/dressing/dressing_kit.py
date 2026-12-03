"""Sakura Dojo Hub dressing kit (design doc 4.43 "Sakura Dojo Hub" items 7 and 9, WORLD_REDESIGN_SPEC 4.5): reusable pieces,
each one mesh in its own local frame (x right, -y front, z up, foot at z 0), placed later as copies by the hub layout.
Owner review round: renders only (render_dressing.py), no export, no upload.

Every piece is a build_plaza.M of flat-colour faces (hubkit.PAL) plus Glow_ parts (hubkit.GLOW), so piece_export.run()
can export it later unchanged. Effects are game-side: a piece lists its Fx_ locators (name, local position, what goes
there); the renders draw a stand-in only.
"""

import math
import random

from mathutils import Matrix, Vector

import hubkit as hk

M = hk.M


# --- sakura trees: puffy rounded canopies on a short, leaning trunk ---
def _trunk(m, h, r, lean, branches, seed):
	rng = random.Random(seed)
	m.cyl(r * 1.5, 0.6, (0, 0, 0), "h_bark", n=7, r2=r * 1.1)  # root flare
	top = Vector((lean[0], lean[1], h))
	m.beam((0, 0, 0.4), top, r * 2, "h_bark", 7)
	tips = []
	for k in range(branches):
		a = k / branches * math.tau + rng.uniform(-0.4, 0.4)
		d = rng.uniform(0.45, 0.7) * h
		tip = top + Vector((math.cos(a) * d * 0.75, math.sin(a) * d * 0.75, rng.uniform(0.25, 0.45) * h))
		m.beam(top - Vector((0, 0, 0.6)), tip, r * rng.uniform(0.9, 1.15), "h_bark2" if k % 2 else "h_bark", 5)
		tips.append(tip)
	return top, tips


def sakura_tree(variant):
	"""A: the classic (about 15 across, 15 tall); B: small and round (about 11 x 11); C: big and broad (about 19 x 18).
	A short leaning trunk; the canopy is a lower ring of puffs, an upper ring and a crown puff (80 tris each)."""
	spec = {
		"A": dict(h=6.0, r=0.75, lean=(0.6, 0.3), ring=6, up=3, R=4.6, seed=11),
		"B": dict(h=4.4, r=0.6, lean=(-0.4, 0.2), ring=5, up=2, R=3.6, seed=23),
		"C": dict(h=7.0, r=0.95, lean=(0.0, -0.6), ring=7, up=3, R=5.8, seed=37),
	}[variant]
	rng = random.Random(spec["seed"])
	m = M("SakuraTree" + variant)
	R, h = spec["R"], spec["h"]
	top, _ = _trunk(m, h, spec["r"], spec["lean"], 0, spec["seed"])
	light, mid, deep = ("h_pink3", "h_pink", "h_pink2"), ("h_pink", "h_pink", "h_pink2"), ("h_pink", "h_pink2", "h_pink4")
	for k in range(spec["ring"]):  # the lower ring, with a branch to each puff
		a = (k + rng.uniform(-0.15, 0.15)) / spec["ring"] * math.tau
		d = R * rng.uniform(0.85, 1.0)
		c = top + Vector((math.cos(a) * d, math.sin(a) * d, R * rng.uniform(0.15, 0.35)))
		if k % 2 == 0:
			m.beam(top - Vector((0, 0, 0.8)), c - Vector((0, 0, R * 0.2)), spec["r"] * 1.1, "h_bark2", 5)
		hk.puff(m, R * rng.uniform(0.56, 0.64), c, deep if k % 2 else mid, squash=0.8, smooth=True, seed=spec["seed"] + k)
	for k in range(spec["up"]):  # the upper ring
		a = (k + 0.5) / spec["up"] * math.tau + rng.uniform(-0.2, 0.2)
		c = top + Vector((math.cos(a) * R * 0.5, math.sin(a) * R * 0.5, R * 0.85))
		hk.puff(m, R * rng.uniform(0.58, 0.66), c, light, squash=0.82, smooth=True, seed=spec["seed"] + 40 + k)
	hk.puff(m, R * 0.66, top + Vector((0, 0, R * 1.25)), light, squash=0.8, smooth=True, seed=spec["seed"] + 99)  # the crown
	return m, []


# --- small sakura bushes: low round pink shrubs, 2 to 5 studs ---
def sakura_bush(variant):
	"""A: a single round bush (about 2.6 x 2); B: a double (about 4 x 2.6); C: a low long clump (about 5 x 3)."""
	puffs = {
		"A": [(0, 0, 1.0, 1.3), (0.5, -0.4, 0.9, 0.7)],
		"B": [(-0.7, 0, 1.15, 1.35), (0.9, 0.2, 1.0, 1.15), (0.1, -0.6, 0.75, 0.85)],
		"C": [(-1.5, 0.1, 0.95, 1.2), (0.0, 0.0, 1.25, 1.45), (1.6, -0.1, 0.9, 1.15), (0.6, -0.8, 0.7, 0.8), (-0.8, -0.8, 0.65, 0.7)],
	}[variant]
	m = M("SakuraBush" + variant)
	shades = ("h_pink3", "h_pink", "h_pink2")
	for k, (x, y, z, r) in enumerate(puffs):
		hk.puff(m, r, (x, y, z), shades, squash=0.82, smooth=True, seed=100 + k + ord(variant))
	for k, (x, y, z, r) in enumerate(puffs[:2]):  # a green skirt where the bush meets the ground
		hk.puff(m, r * 0.85, (x * 0.9, y + 0.2, 0.45), ("h_leaf", "h_leaf2"), squash=0.55, smooth=True, seed=140 + k + ord(variant))
	return m, []


def bush_far():
	"""BushFar: one cheap round bush for the outer ring and mountain woods (about 3 x 3 x 2, 100 tris; owner 2026-11-30, D3).
	The detailed bushes A to C stay for the paths and stalls."""
	m = M("SakuraBushFar")
	hk.puff(m, 1.5, (0, 0, 1.05), ("h_pink3", "h_pink", "h_pink2"), squash=0.8, seed=171, smooth=True)
	hk.puff(m, 1.25, (0, 0.15, 0.4), ("h_leaf", "h_leaf2"), squash=0.45, seed=172, sub=1, smooth=True)
	return m, []


# --- flower bed: a low stone kerb with soil and small flowers ---
def flower_bed():
	m = M("FlowerBed")
	W, D = 8.0, 4.0
	ring = []
	n = 14
	for k in range(n):  # a stadium-shaped kerb of 14 stones
		a = k / n * math.tau
		ring.append((math.cos(a) * W / 2, math.sin(a) * D / 2))
	for k in range(n):
		(x0, y0), (x1, y1) = ring[k], ring[(k + 1) % n]
		c = ((x0 + x1) / 2, (y0 + y1) / 2)
		L = math.hypot(x1 - x0, y1 - y0) + 0.25
		rot = Matrix.Rotation(math.atan2(y1 - y0, x1 - x0), 3, "Z")
		m.box((L, 0.55, 0.55), (c[0], c[1], 0.27), "h_stone" if k % 2 else "h_stone3", rot)
	hk.flat_prism(m, [(x * 0.93, y * 0.88) for x, y in ring], 0, 0.42, "h_soil")
	rng = random.Random(5)
	cols = ("h_fly", "h_flw", "h_flv", "h_flr", "h_pink", "h_flw")
	for k in range(16):  # flower heads: little faceted stars on leafy tufts
		a = rng.uniform(0, math.tau)
		rr = math.sqrt(rng.uniform(0.02, 1))
		x, y = math.cos(a) * rr * W * 0.38, math.sin(a) * rr * D * 0.33
		h = rng.uniform(0.75, 1.05)
		if k % 2 == 0:
			m.cyl(0.32, 0.45, (x, y, 0.4), "h_leaf", n=4, r2=0.0)
		r = rng.uniform(0.22, 0.3)
		p = [Vector((x, y, 0.4 + h)) + Vector((math.cos(j / 5 * math.tau) * r, math.sin(j / 5 * math.tau) * r, 0)) for j in range(5)]
		c = rng.choice(cols)
		for j in range(5):
			m.face([p[j], p[(j + 1) % 5], Vector((x, y, 0.4 + h + 0.18))], c)
			m.face([p[(j + 1) % 5], p[j], Vector((x, y, 0.4 + h - 0.12))], c)
	return m, []


# --- stone lanterns (toro) ---
def _firebox(m, z, w, h, depth=None):
	"""A stone firebox: four corner posts round a glowing core (Glow_h_lamp windows on all four sides)."""
	d = depth or w
	m.box((w * 0.78, d * 0.78, h), (0, 0, z + h / 2), "h_lamp")
	for sx in (-1, 1):
		for sy in (-1, 1):
			m.box((w * 0.24, d * 0.24, h), (sx * w * 0.38, sy * d * 0.38, z + h / 2), "h_lstone")


def stone_lantern(variant):
	"""A: the tall kasuga lantern (about 3.2 across, 7 tall); B: the low, wide snow-viewing lantern (about 4.4 across, 4.2 tall)."""
	m = M("StoneLantern" + variant)
	if variant == "A":
		m.cyl(1.5, 0.6, (0, 0, 0), "h_lstone2", n=6)
		m.cyl(1.15, 0.4, (0, 0, 0.6), "h_lstone", n=6, r2=0.8)
		m.cyl(0.5, 2.6, (0, 0, 1.0), "h_lstone3", n=8, r2=0.42)
		m.cyl(1.2, 0.5, (0, 0, 3.6), "h_lstone", n=6, r2=1.0)
		_firebox(m, 4.1, 1.7, 1.4)
		m.cyl(2.0, 0.25, (0, 0, 5.5), "h_lstone2", n=6)
		m.cyl(1.95, 0.85, (0, 0, 5.75), "h_lstone", n=6, r2=0.35)
		for k in range(6):  # curled corners
			a = k / 6 * math.tau
			m.box((0.35, 0.35, 0.4), (math.cos(a) * 1.95, math.sin(a) * 1.95, 5.85), "h_lstone3")
		m.cyl(0.32, 0.35, (0, 0, 6.6), "h_lstone3", n=6)
		m.cyl(0.25, 0.45, (0, 0, 6.95), "h_gold", n=6, r2=0.0)
	else:
		for k in range(3):  # three splayed legs
			a = k / 3 * math.tau + math.pi / 2
			m.beam((math.cos(a) * 1.7, math.sin(a) * 1.7, 0), (math.cos(a) * 0.7, math.sin(a) * 0.7, 1.7), 0.55, "h_lstone2", 5)
		m.cyl(1.0, 0.35, (0, 0, 1.55), "h_lstone", n=6)
		_firebox(m, 1.9, 1.5, 1.1)
		m.cyl(2.3, 0.2, (0, 0, 3.0), "h_lstone2", n=8)
		m.cyl(2.2, 0.75, (0, 0, 3.2), "h_lstone", n=8, r2=0.4)
		m.cyl(0.4, 0.3, (0, 0, 3.95), "h_lstone3", n=6, r2=0.15)
	return m, []


def lamp_post():
	"""A red lamp post with a glowing lantern box under a small slate roof (about 2 across, 9 tall), for the rim and paths."""
	m = M("LampPost")
	m.box((1.6, 1.6, 0.7), (0, 0, 0.35), "h_stone2")
	m.box((0.6, 0.6, 7.0), (0, 0, 4.2), "h_red")
	for z in (1.2, 6.9):
		m.box((0.75, 0.75, 0.25), (0, 0, z), "h_gold")
	m.box((1.5, 1.5, 0.25), (0, 0, 7.7), "h_red2")
	m.box((1.15, 1.15, 1.2), (0, 0, 8.4), "h_lamp")
	for sx in (-1, 1):
		for sy in (-1, 1):
			m.box((0.18, 0.18, 1.2), (sx * 0.62, sy * 0.62, 8.4), "h_red")
	m.local = Matrix.Rotation(math.pi / 4, 4, "Z")  # the roof's four-sided cone, square to the box
	m.cyl(1.25, 0.6, (0, 0, 9.0), "h_slate", n=4, r2=0.15)
	m.local = Matrix.Identity(4)
	m.box((0.2, 0.2, 0.35), (0, 0, 9.7), "h_gold")
	return m, []


# --- low red railing: a segment (8 long) and a post, placed alternately along the rim ---
RAIL_LEN = 8.0


def railing_segment():
	m = M("RailingSegment")
	L = RAIL_LEN
	m.box((L, 0.5, 0.35), (0, 0, 2.55), "h_red")  # top rail
	m.box((L, 0.3, 0.25), (0, 0, 1.3), "h_red2")  # mid rail
	for k in (-1, 1):
		m.box((0.3, 0.3, 2.4), (k * L / 4, 0, 1.2), "h_red")
	m.box((L, 0.6, 0.2), (0, 0, 0.1), "h_stone2")  # kerb
	return m, []


def railing_post():
	m = M("RailingPost")
	m.box((0.75, 0.75, 2.9), (0, 0, 1.45), "h_red")
	m.box((0.95, 0.95, 0.2), (0, 0, 2.95), "h_gold")
	m.cyl(0.38, 0.45, (0, 0, 3.05), "h_gold2", n=4, r2=0.0)
	m.box((1.0, 1.0, 0.35), (0, 0, 0.17), "h_stone2")
	return m, []


# --- crystal clusters ---
def _crystal(m, base, h, r, lean, mats, glow=None):
	"""A hexagonal crystal: prism plus a pointed cap, leaning by (lx, ly) per stud of height."""
	b = Vector(base)
	up = Vector((lean[0], lean[1], 1)).normalized()
	u = up.orthogonal().normalized()
	v = up.cross(u)
	ring = lambda c, rr: [c + (u * math.cos(k / 6 * math.tau) + v * math.sin(k / 6 * math.tau)) * rr for k in range(6)]
	lo, hi = ring(b, r), ring(b + up * h * 0.72, r * 0.92)
	tip = b + up * h
	for k in range(6):
		m.face([lo[k], lo[(k + 1) % 6], hi[(k + 1) % 6], hi[k]], mats[k % 2])
		m.face([hi[k], hi[(k + 1) % 6], tip], mats[2] if k % 2 else (glow or mats[0]))
	m.face(lo[::-1], mats[1])


def crystal_cluster(variant):
	"""L: lavender (about 4 across, 5 tall); I: ice blue (about 4.5 across, 6 tall). A rock foot and five to seven crystals;
	alternate cap facets glow (Glow_h_cryl / Glow_h_cryi)."""
	key = {"L": ("h_lav", "h_lav2", "h_pink3", "h_cryl", 3), "I": ("h_ice", "h_ice2", "h_foam", "h_cryi", 9)}[variant]
	a, b, c, glow, seed = key
	m = M("CrystalCluster" + variant)
	hk.rock(m, (3.6, 3.0, 1.0), (0, 0, 0), seed=seed)
	rng = random.Random(seed)
	big = 4.6 if variant == "L" else 5.6
	_crystal(m, (0, 0, 0.3), big, 0.75, (0.05, 0.02), (a, b, c), glow)
	for k in range(5 if variant == "L" else 6):
		ang = k / (5 if variant == "L" else 6) * math.tau + rng.uniform(-0.3, 0.3)
		d = rng.uniform(0.8, 1.3)
		h = big * rng.uniform(0.35, 0.65)
		_crystal(m, (math.cos(ang) * d, math.sin(ang) * d, 0.2), h, rng.uniform(0.35, 0.5), (math.cos(ang) * 0.45, math.sin(ang) * 0.45), (a, b, c), glow)
	return m, []


# --- komainu: a generic guardian lion-dog statue on a plinth (no likeness of anything but the folk motif) ---
def komainu(side=1):
	"""side 1: the left guardian (mouth open, paw on a ball); side -1: its mirror (mouth shut, both paws down).
	About 3.2 x 4.2 x 6.4 with the plinth."""
	m = M("Komainu" + ("L" if side > 0 else "R"))
	s, st, st2, st3 = side, "h_rock", "h_rock2", "h_rock3"
	m.box((3.2, 4.2, 1.2), (0, 0.2, 0.6), "h_stone4")
	m.box((3.4, 4.4, 0.25), (0, 0.2, 1.3), "h_gold2")
	z0 = 1.42
	m.box((2.2, 2.6, 1.3), (0, 0.8, z0 + 0.65), st)  # haunches
	for sx in (-1, 1):
		m.box((0.7, 1.6, 0.9), (sx * 0.95, 0.9, z0 + 0.45), st2)  # hind legs
		m.box((0.55, 0.55, 1.8), (sx * 0.65, -0.75, z0 + 0.9), st2)  # forelegs
		m.box((0.7, 0.8, 0.35), (sx * 0.65, -0.95, z0 + 0.17), st3)  # paws
	m.box((1.8, 1.6, 2.0), (0, -0.2, z0 + 2.0), st)  # chest
	hk.puff(m, 1.4, (0, -0.45, z0 + 3.35), (st3, st, st2), squash=0.95, seed=7, jit=0.18)  # the curly mane round the head
	for sx in (-1, 1):
		hk.puff(m, 0.5, (sx * 0.95, -1.0, z0 + 2.95), (st3, st), squash=1.0, seed=12 + sx, sub=1, jit=0.1)  # cheek curls
	m.box((1.3, 1.0, 1.15), (0, -1.1, z0 + 3.45), st)  # face
	m.box((0.85, 0.55, 0.5), (0, -1.75, z0 + 3.1), st2)  # snout
	m.box((0.35, 0.2, 0.25), (0, -2.05, z0 + 3.3), "h_black")  # nose
	if s > 0:
		m.box((0.8, 0.4, 0.22), (0, -1.75, z0 + 2.72), "h_red2")  # open mouth
		m.box((0.75, 0.5, 0.25), (0, -1.7, z0 + 2.5), st2)  # jaw
		hk.puff(m, 0.55, (s * 0.65, -1.35, z0 + 0.55), ("h_gold", "h_gold2"), squash=1.0, seed=3, jit=0.0)  # the ball
	else:
		m.box((0.8, 0.45, 0.3), (0, -1.7, z0 + 2.7), st2)  # shut jaw
	for sx in (-1, 1):
		m.box((0.32, 0.15, 0.3), (sx * 0.38, -1.62, z0 + 3.62), "h_gold")  # eyes
		m.box((0.18, 0.1, 0.2), (sx * 0.38, -1.7, z0 + 3.62), "h_black")
		m.box((0.5, 0.3, 0.2), (sx * 0.4, -1.62, z0 + 3.92), st3)  # brows
		m.box((0.35, 0.3, 0.5), (sx * 0.8, -0.75, z0 + 4.05), st2)  # ears
	m.box((1.4, 0.25, 0.4), (0, -0.98, z0 + 2.65), "h_red")  # collar
	m.box((0.35, 0.3, 0.35), (0, -1.15, z0 + 2.5), "h_gold")  # bell
	hk.puff(m, 0.75, (0, 2.0, z0 + 2.0), (st3, st), squash=1.3, seed=9, sub=1, jit=0.2)  # tail flame
	if s < 0:  # a mirror image: flip x and turn every face round
		m.v = [Vector((-p.x, p.y, p.z)) for p in m.v]
		m.f = [tuple(reversed(f)) for f in m.f]
	return m, []


# --- sakura-crest banner on a pole ---
def crest_banner():
	"""A red vertical banner with the sakura crest, hung from a red-and-gold pole (about 3 across, 11 tall)."""
	m = M("CrestBanner")
	m.box((1.2, 1.2, 0.6), (0, 0.6, 0.3), "h_stone2")
	m.box((0.36, 0.36, 10.4), (0, 0.6, 5.2), "h_red2")
	m.cyl(0.32, 0.6, (0, 0.6, 10.4), "h_gold", n=6, r2=0.0)
	m.box((3.2, 0.24, 0.24), (0, 0.35, 9.7), "h_gold")
	for sx in (-1, 1):
		m.box((0.3, 0.3, 0.3), (sx * 1.65, 0.35, 9.7), "h_gold2")
	cloth = [(-1.35, 9.55), (1.35, 9.55), (1.35, 3.4), (0, 2.6), (-1.35, 3.4)]
	hk.prism(m, cloth, 0.2, 0.36, "h_red")
	for z in (9.1, 3.95):
		m.box((2.7, 0.06, 0.18), (0, 0.17, z), "h_gold")
	hk.sakura_crest(m, (0, 6.7), 1.0, 0.1, petal="h_pink3", centre="h_gold", depth=0.12)
	return m, []


# --- small ridge torii (on the mountain ring and ridges) ---
def ridge_torii():
	"""About 11 wide, 9.5 tall: a small red torii with a black top beam and a little name plaque (blank)."""
	m = M("RidgeTorii")
	for sx in (-1, 1):
		m.cyl(0.85, 0.7, (sx * 3.6, 0, 0), "h_black", n=8, r2=0.7)
		m.cyl(0.55, 8.2, (sx * 3.6, 0, 0.6), "h_red", n=8, r2=0.48)
	m.box((9.0, 0.6, 0.55), (0, 0, 6.6), "h_red")  # nuki
	m.box((10.0, 1.0, 0.7), (0, 0, 8.3), "h_red")  # shimaki
	pts = [(-5.6, 9.3), (-4.9, 8.75), (4.9, 8.75), (5.6, 9.3), (4.8, 9.6), (-4.8, 9.6)]  # kasagi with upswept ends
	hk.prism(m, pts, -0.65, 0.65, "h_black")
	m.box((1.2, 0.3, 1.5), (0, -0.2, 7.5), "h_black")  # plaque
	m.box((0.9, 0.08, 1.2), (0, -0.4, 7.5), "h_gold")
	return m, []


# --- rocks ---
def rock_set(variant):
	"""A: one mossy boulder (about 4 x 3.4 x 2.6); B: a pair (about 5.5 x 3.5); C: a cluster of three (about 7 x 5)."""
	m = M("RockSet" + variant)
	stones = {
		"A": [((4.0, 3.4, 2.6), (0, 0, 0), 0.3)],
		"B": [((3.6, 3.0, 2.4), (-0.9, 0, 0), 0.5), ((2.2, 2.0, 1.4), (1.7, -0.4, 0), 1.2)],
		"C": [((3.8, 3.4, 3.2), (0, 0.4, 0), 0.2), ((2.6, 2.4, 1.8), (-2.4, -0.6, 0), 1.0), ((1.6, 1.5, 1.0), (2.2, -1.2, 0), 2.1)],
	}[variant]
	for k, (size, c, rot) in enumerate(stones):
		hk.rock(m, size, c, seed=50 + k + ord(variant), rot=rot, mats=("h_rock", "h_rock2", "h_moss" if k == 0 else "h_rock3"))
	return m, []


# --- lily-pad pool ---
def lily_pool():
	"""A round pool piece about 10 across: a stone rim, still water, four lily pads and two water lilies."""
	m = M("LilyPool")
	n, R = 16, 5.0
	for k in range(n):
		a0, a1 = k / n * math.tau, (k + 1) / n * math.tau
		o = [(math.cos(a) * R, math.sin(a) * R) for a in (a0, a1)]
		i = [(math.cos(a) * (R - 0.9), math.sin(a) * (R - 0.9)) for a in (a0, a1)]
		hk.flat_prism(m, [i[0], o[0], o[1], i[1]], 0, 0.55, "h_stone3" if k % 2 else "h_stone", "h_stone2")
	hk.flat_prism(m, hk.ngon(R - 0.85, n), 0, 0.25, "h_water", "h_water2")
	rng = random.Random(4)
	for k, (x, y, r) in enumerate(((-1.6, -0.8, 0.9), (1.2, 1.3, 1.1), (1.8, -1.4, 0.75), (-1.0, 1.9, 0.7))):
		cut = rng.uniform(0, math.tau)
		pts = [(x, y)] + [(x + math.cos(cut + 0.35 + j / 8 * (math.tau - 0.7)) * r, y + math.sin(cut + 0.35 + j / 8 * (math.tau - 0.7)) * r) for j in range(9)]
		hk.flat_prism(m, pts, 0.25, 0.33, "h_lily", "h_lily2")
		if k in (0, 1):  # a water lily
			cx, cy = x + 0.15, y + 0.1
			for j in range(6):
				a = j / 6 * math.tau
				tip = Vector((cx + math.cos(a) * 0.55, cy + math.sin(a) * 0.55, 0.75))
				b0 = Vector((cx + math.cos(a - 0.5) * 0.2, cy + math.sin(a - 0.5) * 0.2, 0.36))
				b1 = Vector((cx + math.cos(a + 0.5) * 0.2, cy + math.sin(a + 0.5) * 0.2, 0.36))
				m.face([b0, b1, tip], "h_pink3" if j % 2 else "h_pink")
				m.face([b1, b0, tip], "h_pink")
			m.cyl(0.14, 0.35, (cx, cy, 0.36), "h_fly", n=5)
	return m, [("Fx_Ripple", (0.0, 0.0, 0.3), "slow water ripples and a few drifting petals on the surface (client)")]


# --- waterfall strip ---
def waterfall_strip():
	"""A strip of falling water for a cliff face: about 6 wide and 16 tall, with a lip at the top and a foam pool at the foot.
	Built to lean on a cliff whose face is at local y 0 (the water stands just in front, on -y)."""
	m = M("WaterfallStrip")
	H, W = 16.0, 6.0
	rows, ncol = 8, 6
	stripe = ("h_water2", "h_water", "h_water2", "h_water", "h_water2", "h_water")
	foam = {(1, 3), (2, 0), (3, 4), (4, 2), (5, 5), (6, 1), (7, 3)}  # a few white streaks
	prev = None
	for j in range(rows + 1):
		t = j / rows
		z = H * (1 - t)
		y = -0.6 - 1.6 * t ** 2  # the water arcs out from the lip
		w = W * (0.9 + 0.15 * t)
		row = [Vector((-w / 2 + w * i / ncol, y - 0.2 * math.sin(i / ncol * math.pi), z)) for i in range(ncol + 1)]
		if prev:
			for i in range(ncol):
				c = "h_foam" if (j, i) in foam or j == rows else ("h_water2" if j == 1 else stripe[i])
				m.face([prev[i], prev[i + 1], row[i + 1], row[i]], c)
		prev = row
	m.box((W + 1.0, 1.6, 0.6), (0, -0.4, H + 0.1), "h_rock2")  # the lip stone
	m.box((W * 0.9, 0.5, 0.25), (0, -1.0, H - 0.2), "h_foam")
	for k, (x, r) in enumerate(((-2.2, 1.4), (0, 1.8), (2.2, 1.3), (-1.0, 1.1), (1.2, 1.2))):  # the foam at the foot
		hk.puff(m, r, (x, -2.4 - 0.4 * (k % 2), 0.2), ("h_foam", "h_water2"), squash=0.5, seed=60 + k)
	fx = [
		("Fx_Mist", (0.0, -2.6, 1.0), "soft white mist puffs rising from the foot (client, off under REDUCED EFFECTS)"),
		("Fx_Spray", (0.0, -1.0, H - 0.3), "a thin sparkle spray where the water leaves the lip (client)"),
		("Fx_Flow", (0.0, -1.2, H * 0.5), "the strip's flow: scrolling texture or alternating stripe tint (client; the mesh is static)"),
	]
	return m, fx


# --- the kit, in catalogue order: key, builder, short label ---
KIT = [
	("SakuraTreeA", lambda: sakura_tree("A"), "Sakura tree A"),
	("SakuraTreeB", lambda: sakura_tree("B"), "Sakura tree B"),
	("SakuraTreeC", lambda: sakura_tree("C"), "Sakura tree C"),
	("SakuraBushA", lambda: sakura_bush("A"), "Sakura bush A"),
	("SakuraBushB", lambda: sakura_bush("B"), "Sakura bush B"),
	("SakuraBushC", lambda: sakura_bush("C"), "Sakura bush C"),
	("SakuraBushFar", bush_far, "Sakura bush far"),
	("FlowerBed", flower_bed, "Flower bed"),
	("StoneLanternA", lambda: stone_lantern("A"), "Stone lantern A"),
	("StoneLanternB", lambda: stone_lantern("B"), "Stone lantern B"),
	("LampPost", lamp_post, "Lamp post"),
	("RailingSegment", railing_segment, "Railing segment"),
	("RailingPost", railing_post, "Railing post"),
	("CrystalClusterL", lambda: crystal_cluster("L"), "Crystal lavender"),
	("CrystalClusterI", lambda: crystal_cluster("I"), "Crystal ice"),
	("KomainuL", lambda: komainu(1), "Komainu L"),
	("KomainuR", lambda: komainu(-1), "Komainu R"),
	("CrestBanner", crest_banner, "Crest banner"),
	("RidgeTorii", ridge_torii, "Ridge torii"),
	("RockSetA", lambda: rock_set("A"), "Rock set A"),
	("RockSetB", lambda: rock_set("B"), "Rock set B"),
	("RockSetC", lambda: rock_set("C"), "Rock set C"),
	("LilyPool", lily_pool, "Lily-pad pool"),
	("WaterfallStrip", waterfall_strip, "Waterfall strip"),
]
BUILD = {k: f for k, f, _ in KIT}
