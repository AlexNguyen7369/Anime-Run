"""The seven badge emblems, drawn as mask layers in emblem units (u, v in -1..1, v down).

One drawing per badge, shared by both style variants: the variant only decides how each layer kind is
painted (ink or lit gold, vermilion or neon pink ...), so line weights match across the set.
Kinds: main, accent, gold, crack, paper, rift, cyan; 'cut' erases earlier layers (keeps gaps between shapes).
No real character, series symbol, logo or name (design doc section 5).
"""

import math

from art import arc_pts, petal, rot, sparkle, star_pts

W_LINE = 0.075  # the set's main stroke weight (emblem units)
GAP = 0.035  # the gap kept round a shape drawn over another


def smooth(pts, closed=True, n=8):
	"""Catmull-Rom through pts."""
	out = []
	m = len(pts)
	rng = range(m) if closed else range(m - 1)
	for i in rng:
		p0 = pts[(i - 1) % m] if closed or i > 0 else pts[0]
		p1 = pts[i]
		p2 = pts[(i + 1) % m]
		p3 = pts[(i + 2) % m] if closed or i + 2 < m else pts[-1]
		for k in range(n):
			t = k / n
			t2, t3 = t * t, t * t * t
			out.append(
				tuple(
					0.5
					* (
						2 * p1[j]
						+ (-p0[j] + p2[j]) * t
						+ (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
						+ (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3
					)
					for j in range(2)
				)
			)
	if not closed:
		out.append(pts[-1])
	return out


def mirror(pts):
	return [(-u, v) for u, v in pts]


def ribbon(L, centre, w0, w1, twist=2.0):
	"""A fluttering band along a centre line: width varies like a twisting ribbon."""
	pts = smooth(centre, closed=False, n=10)
	n = len(pts)
	left, right = [], []
	for i, (u, v) in enumerate(pts):
		a = pts[min(i + 1, n - 1)]
		b = pts[max(i - 1, 0)]
		dx, dy = a[0] - b[0], a[1] - b[1]
		ln = math.hypot(dx, dy) or 1e-6
		nx, ny = -dy / ln, dx / ln
		t = i / (n - 1)
		w = (w0 + (w1 - w0) * t) * (0.35 + 0.65 * abs(math.cos(t * math.pi * twist)))
		left.append((u + nx * w / 2, v + ny * w / 2))
		right.append((u - nx * w / 2, v - ny * w / 2))
	L.poly(left + list(reversed(right)))


# ---------------------------------------------------------------- 1 First Victory


RUN_S, RUN_O = 1.22, (-0.02, 0.02)


def _rp(u, v):
	return (RUN_O[0] + u * RUN_S, RUN_O[1] + v * RUN_S)


def _runner(L, grow=0.0):
	"""A sprinter leaning into the tape, arms pumping (generic, side view, facing right)."""
	g = grow
	k = RUN_S
	L.circle(_rp(0.15, -0.39), 0.085 * k + g)
	# hair: swept spikes behind the head (generic)
	for tip, b0, b1 in (
		((-0.04, -0.50), (0.10, -0.47), (0.13, -0.43)),
		((-0.07, -0.40), (0.08, -0.43), (0.08, -0.35)),
		((-0.03, -0.30), (0.08, -0.36), (0.11, -0.31)),
	):
		t = (tip[0] - g / k, tip[1])
		L.poly([_rp(*b0), _rp(*t), _rp(*b1)])
	L.capsule(_rp(0.11, -0.26), _rp(0.0, 0.04), 0.17 * k + 2 * g, w2=0.13 * k + 2 * g)
	w = lambda a, b: (a * k + 2 * g, b * k + 2 * g)
	# arms: front punching forward-up, back swung behind
	L.polyline([_rp(0.10, -0.23), _rp(0.25, -0.15), _rp(0.33, -0.30)], 0, taper=w(0.07, 0.055))
	L.circle(_rp(0.335, -0.32), 0.048 * k + g)
	L.polyline([_rp(0.06, -0.22), _rp(-0.09, -0.11), _rp(-0.22, -0.20)], 0, taper=w(0.07, 0.055))
	L.circle(_rp(-0.23, -0.21), 0.048 * k + g)
	# legs: front thigh high, back leg pushing off the ground
	L.polyline([_rp(0.02, 0.03), _rp(0.22, 0.10), _rp(0.19, 0.33)], 0, taper=w(0.11, 0.065))
	L.capsule(_rp(0.19, 0.33), _rp(0.29, 0.35), 0.055 * k + 2 * g)
	L.polyline([_rp(-0.01, 0.05), _rp(-0.11, 0.28), _rp(-0.27, 0.44)], 0, taper=w(0.11, 0.065))
	L.capsule(_rp(-0.27, 0.44), _rp(-0.24, 0.50), 0.055 * k + 2 * g)


def first_victory(L):
	# torii gate (accent): kasagi with upturned ends, shimaki, gakuzuka, nuki, two leaning pillars
	L.layer("accent")
	top, bot = [], []
	for i in range(41):
		u = -0.94 + 1.88 * i / 40
		k = (abs(u) / 0.94) ** 3
		top.append((u, -0.70 - 0.10 * k))
		bot.append((u, -0.61 - 0.075 * k))
	L.poly(top + list(reversed(bot)))
	L.poly([(-0.80, -0.585), (0.80, -0.585), (0.80, -0.52), (-0.80, -0.52)])
	L.poly([(-0.86, -0.40), (0.86, -0.40), (0.86, -0.315), (-0.86, -0.315)])
	for s in (-1, 1):
		L.poly([(s * 0.555, -0.53), (s * 0.665, -0.53), (s * 0.715, 0.62), (s * 0.585, 0.62)])
	L.layer("cut")
	L.polyline([(-0.80, -0.60), (0.80, -0.60)], 0.018)  # line between kasagi and shimaki
	L.layer("main")  # black pillar feet (kamaki)
	for s in (-1, 1):
		L.poly([(s * 0.578, 0.52), (s * 0.722, 0.52), (s * 0.728, 0.64), (s * 0.572, 0.64)])
	# ground: one brush stroke
	L.layer("main")
	L.polyline(smooth([(-0.86, 0.615), (-0.3, 0.595), (0.3, 0.6), (0.82, 0.585)], closed=False, n=6), 0.05, taper=(0.02, 0.055))
	# speed lines
	for v, u0, u1 in ((0.06, -0.54, -0.22), (0.22, -0.56, -0.24), (-0.28, -0.52, -0.36)):
		L.polyline([(u0, v), (u1, v)], 0.03, taper=(0.006, 0.034))
	# finish tape (gold), snapping at the chest and streaming back
	L.layer("gold")
	ribbon(L, [_rp(0.17, -0.14), (-0.05, -0.08), (-0.25, -0.16), (-0.42, -0.06), (-0.585, -0.13)], 0.13, 0.10, 1.6)
	ribbon(L, [_rp(0.17, -0.12), (0.36, -0.04), (0.47, -0.13), (0.585, -0.05)], 0.13, 0.08, 1.2)
	# runner, with a gap round it
	L.layer("cut")
	_runner(L, GAP / 2 + 0.01)
	L.layer("main")
	_runner(L)


# ---------------------------------------------------------------- 2 Track Ten Champion


def leaf(c, ang, length, width):
	pts = []
	for i in range(13):
		t = i / 12
		pts.append((length * t, width / 2 * math.sin(math.pi * t) ** 0.85))
	pts += [(length * t, -w) for t, w in [(p[0] / length, p[1]) for p in reversed(pts[1:-1])]]
	return rot([(c[0] + x, c[1] + y) for x, y in pts], ang, c)


def track_ten(L):
	# laurel wreath (main): two branches up the sides
	L.layer("main")
	c, r = (0.0, 0.0), 0.74
	for s in (-1, 1):
		a0, a1 = 96, 222  # screen angles: 90 = bottom
		stem = [(c[0] + s * r * math.cos(math.radians(a)) * -1 * -1, c[1] + r * math.sin(math.radians(a))) for a in range(a0, a1 + 1, 6)]
		stem = [(s * abs(u), v) for u, v in stem]
		L.polyline(stem, 0.03, taper=(0.04, 0.018))
		n = 9
		for k in range(n):
			t = (k + 0.5) / n
			a = math.radians(a0 + (a1 - a0) * t)
			p = (s * abs(r * math.cos(a)), r * math.sin(a))
			tang = math.degrees(math.atan2(math.cos(a), -math.sin(a)))  # direction of travel up the stem
			if s > 0:
				tang = 180 - tang
			size = 1.0 - 0.35 * t
			L.poly(leaf(p, tang - s * 38 + 180 * 0, 0.21 * size, 0.085 * size))
			L.poly(leaf(p, tang + s * 38, 0.19 * size, 0.08 * size))
		L.circle((s * 0.70, -0.40), 0.035)
	# bottom tie (accent)
	L.layer("accent")
	L.circle((0, 0.74), 0.06)
	ribbon(L, [(0, 0.74), (-0.10, 0.80), (-0.20, 0.86)], 0.07, 0.05, 0.5)
	ribbon(L, [(0, 0.74), (0.10, 0.80), (0.20, 0.86)], 0.07, 0.05, 0.5)
	# crown (gold)
	L.layer("gold")
	base_y, top_y = -0.43, -0.74
	crown = [(-0.27, base_y), (-0.30, -0.62), (-0.16, -0.53), (-0.13, top_y + 0.04), (0.0, -0.56), (0.13, top_y + 0.04), (0.16, -0.53), (0.30, -0.62), (0.27, base_y)]
	L.poly(crown)
	for u, v in ((-0.30, -0.65), (-0.13, -0.73), (0.13, -0.73), (0.30, -0.65), (0.0, -0.60)):
		pass
	L.circle((-0.30, -0.645), 0.035)
	L.circle((0.30, -0.645), 0.035)
	L.circle((-0.13, -0.725), 0.035)
	L.circle((0.13, -0.725), 0.035)
	L.circle((0.0, -0.80), 0.045)
	L.poly([(0.0, -0.56), (-0.04, -0.62), (0.0, -0.76), (0.04, -0.62)])
	L.layer("cut")
	L.polyline([(-0.25, -0.475), (0.25, -0.475)], 0.02)
	L.circle((0, -0.515), 0.028)
	L.circle((-0.16, -0.51), 0.02)
	L.circle((0.16, -0.51), 0.02)
	# the 10 with a gap round it
	L.layer("cut")
	L.text("10", (0.0, 0.10), 0.66, tracking=-0.02)
	L.layer("accent")
	L.text("10", (0.0, 0.10), 0.62, tracking=0.0)


# ---------------------------------------------------------------- 3 Reborn


def reborn(L):
	# circular arrows (main), brush tapered, clockwise
	L.layer("main")
	r = 0.74
	for a0, a1 in ((200, 330), (20, 150)):
		pts = arc_pts((0, 0), r, a0, a1, 40)
		L.polyline(pts, W_LINE, taper=(0.02, 0.085))
		a = math.radians(a1)
		tip_dir = (-math.sin(a), math.cos(a))  # clockwise tangent in screen space
		end = (r * math.cos(a), r * math.sin(a))
		out = (math.cos(a), math.sin(a))
		head = [
			(end[0] + tip_dir[0] * 0.20, end[1] + tip_dir[1] * 0.20),
			(end[0] + out[0] * 0.13 - tip_dir[0] * 0.02, end[1] + out[1] * 0.13 - tip_dir[1] * 0.02),
			(end[0] - out[0] * 0.13 - tip_dir[0] * 0.02, end[1] - out[1] * 0.13 - tip_dir[1] * 0.02),
		]
		L.poly(head)
	# rising petals (accent), drifting up off the bloom
	L.layer("accent")
	L.poly(petal((0.42, -0.40), -50, 0.15, 0.13))
	# blossom (accent)
	L.layer("accent")
	for i in range(5):
		ang = -90 + i * 72
		a = math.radians(ang)
		L.poly(petal((0.05 * math.cos(a), 0.05 * math.sin(a)), ang, 0.47, 0.42, notch=0.16))
	# gaps between the petals
	L.layer("cut")
	for i in range(5):
		a = math.radians(-90 + 36 + i * 72)
		L.polyline([(0.0, 0.0), (0.30 * math.cos(a), 0.30 * math.sin(a))], 0.022)
	# stamens (gold)
	L.layer("gold")
	L.circle((0, 0), 0.075)
	for i in range(10):
		a = math.radians(-90 + 18 + i * 36)
		rr = 0.20 if i % 2 == 0 else 0.165
		L.polyline([(0.06 * math.cos(a), 0.06 * math.sin(a)), (rr * math.cos(a), rr * math.sin(a))], 0.014)
		L.circle((rr * math.cos(a), rr * math.sin(a)), 0.026)


# ---------------------------------------------------------------- 4 Boss Breaker


FACE = [
	(0.0, -0.58),
	(0.30, -0.56),
	(0.48, -0.40),
	(0.56, -0.12),
	(0.52, 0.18),
	(0.40, 0.44),
	(0.20, 0.60),
	(0.0, 0.64),
]


def _face_outline():
	half = FACE
	full = half + mirror(list(reversed(half[1:-1])))
	return smooth(full, closed=True, n=8)


CRACK = [(0.17, -0.80), (0.10, -0.56), (0.15, -0.44), (0.04, -0.30), (0.07, -0.16), (-0.03, 0.02), (0.02, 0.16), (-0.06, 0.36), (-0.02, 0.48), (-0.08, 0.70)]


def boss_breaker(L):
	# horns (gold) behind the face
	L.layer("gold")
	for s in (-1, 1):
		horn = [(s * 0.22, -0.40), (s * 0.34, -0.62), (s * 0.40, -0.76), (s * 0.48, -0.88)]
		L.polyline(smooth(horn, closed=False, n=6), 0.2, taper=(0.22, 0.03))
	L.layer("cut")
	for s in (-1, 1):
		for t, w in ((0.0, 0.19), (0.28, 0.15), (0.5, 0.11)):
			y = -0.56 - 0.18 * t
			x = s * (0.27 + 0.13 * t)
			L.polyline([(x - 0.11, y + s * 0.03 * 0), (x + 0.11, y - 0.0)], 0.018)
	# face (main) with a gap round it
	L.layer("cut")
	pts = _face_outline()
	L.poly([(u * 1.07, v * 1.06 + 0.005) for u, v in pts])
	L.layer("main")
	L.poly(pts)
	# carved features (cut out of the face)
	L.layer("cut")
	for s in (-1, 1):
		eye = [(s * 0.07, -0.19), (s * 0.20, -0.28), (s * 0.40, -0.26), (s * 0.35, -0.14), (s * 0.17, -0.10)]
		L.poly(smooth(eye, n=6))
		# heavy brow: a gap line above the eye, then forehead wrinkles
		L.polyline([(s * 0.04, -0.30), (s * 0.22, -0.40), (s * 0.44, -0.38)], 0.04, taper=(0.03, 0.05))
		L.polyline(smooth([(s * 0.10, -0.47), (s * 0.20, -0.51), (s * 0.30, -0.50)], closed=False), 0.022)
		# nostril
		L.poly(smooth([(s * 0.03, 0.06), (s * 0.12, 0.02), (s * 0.13, 0.08), (s * 0.06, 0.10)], n=5))
		# cheek line
		L.polyline(smooth([(s * 0.16, -0.02), (s * 0.24, 0.10), (s * 0.30, 0.20)], closed=False), 0.025, taper=(0.03, 0.01))
	mouth = [(-0.36, 0.18), (-0.18, 0.22), (0.0, 0.215), (0.18, 0.22), (0.36, 0.18), (0.30, 0.38), (0.0, 0.44), (-0.30, 0.38)]
	L.poly(smooth(mouth, n=6))
	# glowing eyes (accent)
	L.layer("accent")
	for s in (-1, 1):
		L.circle((s * 0.25, -0.195), 0.05)
	# fangs and teeth (gold)
	L.layer("gold")
	for s in (-1, 1):
		L.poly([(s * 0.29, 0.19), (s * 0.18, 0.21), (s * 0.24, 0.36)])
		L.poly([(s * 0.30, 0.38), (s * 0.20, 0.405), (s * 0.27, 0.24)])
	for u in (-0.09, 0.0, 0.09):
		L.poly([(u - 0.04, 0.214), (u + 0.04, 0.214), (u + 0.035, 0.26), (u - 0.035, 0.26)])
	# the crack: a gap through the whole mask, lit gold inside, with chips flying off
	L.layer("cut")
	L.polyline(CRACK, 0.055, taper=(0.075, 0.03))
	L.layer("crack")  # V1 paints it as gold (kintsugi), V2 as a pink neon line
	L.polyline(CRACK[:-1], 0.016, taper=(0.022, 0.008))
	L.layer("main")
	L.poly([(0.27, -0.78), (0.35, -0.73), (0.29, -0.70)])
	L.poly([(0.38, -0.86), (0.43, -0.83), (0.39, -0.80)])
	L.layer("accent")
	L.poly(sparkle((0.02, -0.78), 0.10))
	L.poly(sparkle((-0.20, 0.74), 0.06))


# ---------------------------------------------------------------- 5 Mythic Pull

SCROLL_TILT = -14


def _scroll_parts(L, kind_paper, grow=0.0):
	g = grow
	paper = [(-0.52 - g, -0.24 - g), (0.52 + g, -0.24 - g), (0.52 + g, 0.24 + g), (-0.52 - g, 0.24 + g)]
	return rot(paper, SCROLL_TILT)


def mythic_pull(L):
	# star burst (gold): alternating long and short rays
	L.layer("gold")
	n = 16
	for i in range(n):
		a = math.radians(-90 + i * 360 / n)
		long = i % 2 == 0
		r = 0.98 if long else 0.74
		hw = math.radians(4.2 if long else 3.0)
		L.poly([(0.22 * math.cos(a - hw * 3), 0.22 * math.sin(a - hw * 3)), (r * math.cos(a), r * math.sin(a)), (0.22 * math.cos(a + hw * 3), 0.22 * math.sin(a + hw * 3))])
	L.poly(sparkle((0.74, -0.52), 0.11))
	L.poly(sparkle((-0.70, 0.50), 0.08))
	L.poly(sparkle((0.60, 0.64), 0.06))
	L.poly(sparkle((-0.62, -0.62), 0.05))
	# a gap round the whole scroll
	L.layer("cut")
	L.poly(rot([(-0.74, -0.36), (0.74, -0.36), (0.74, 0.36), (-0.74, 0.36)], SCROLL_TILT))
	# paper edge (main) then the paper
	L.layer("main")
	L.poly(rot([(-0.55, -0.27), (0.55, -0.27), (0.55, 0.27), (-0.55, 0.27)], SCROLL_TILT))
	L.layer("paper")
	L.poly(rot([(-0.55, -0.205), (0.55, -0.205), (0.55, 0.205), (-0.55, 0.205)], SCROLL_TILT))
	# the summon star on the paper (accent), with two small sparkles
	L.layer("accent")
	L.poly(rot(star_pts((0.0, 0.0), 0.19, 0.08, 5), SCROLL_TILT))
	L.poly(rot(sparkle((0.28, -0.08), 0.07), SCROLL_TILT))
	L.poly(rot(sparkle((-0.30, 0.07), 0.055), SCROLL_TILT))
	L.layer("main")  # brush lines on the paper
	L.polyline(rot([(-0.42, -0.12), (-0.24, -0.12)], SCROLL_TILT), 0.02, taper=(0.025, 0.008))
	L.polyline(rot([(0.22, 0.12), (0.42, 0.12)], SCROLL_TILT), 0.02, taper=(0.008, 0.025))
	# rollers (main) and their caps (gold)
	for s in (-1, 1):
		L.layer("main")
		L.poly(rot([(s * 0.53, -0.33), (s * 0.66, -0.33), (s * 0.66, 0.33), (s * 0.53, 0.33)], SCROLL_TILT))
		L.layer("gold")
		for e in (-1, 1):
			L.poly(rot([(s * 0.545, e * 0.33), (s * 0.645, e * 0.33), (s * 0.635, e * 0.42), (s * 0.555, e * 0.42)], SCROLL_TILT))
		L.layer("cut")
		L.polyline(rot([(s * 0.595, -0.30), (s * 0.595, 0.30)], SCROLL_TILT), 0.014)


# ---------------------------------------------------------------- 6 Rift Walker

RING_C, RING_RX, RING_RY = (0.0, 0.40), 0.82, 0.24


def _stone(L, theta, h, w, lean=0.0, grow=0.0, seed=0):
	a = math.radians(theta)
	bx = RING_C[0] + RING_RX * math.cos(a)
	by = RING_C[1] + RING_RY * math.sin(a)
	g = grow
	j = [((seed * 37 + k * 13) % 7 - 3) * 0.006 for k in range(4)]
	# an angular menhir: flat base, faceted shoulders, a slanted top
	pts = [
		(bx - w / 2 - g, by + g),
		(bx - w / 2 - 0.01 + j[0] - g + lean * 0.5, by - h * 0.70),
		(bx - w * 0.28 + j[1] + lean - g, by - h - g),
		(bx + w * 0.18 + j[2] + lean + g, by - h + 0.05 - g),
		(bx + w / 2 + 0.01 + j[3] + g + lean * 0.5, by - h * 0.62),
		(bx + w / 2 + g, by + g),
	]
	L.poly(pts)
	return bx, by


def _rift_outline(width, top=-0.84, bottom=0.34, jitter=0.028):
	left, right = [], []
	n = 24
	for i in range(n + 1):
		t = i / n
		v = top + (bottom - top) * t
		hw = width / 2 * math.sin(math.pi * t) ** 0.75
		jl = jitter * (((i * 7) % 5) - 2) / 2 * math.sin(math.pi * t)
		jr = jitter * (((i * 11) % 5) - 2) / 2 * math.sin(math.pi * t)
		bend = 0.05 * math.sin(t * math.pi * 2)
		left.append((bend - hw + jl, v))
		right.append((bend + hw + jr, v))
	return left + list(reversed(right))


BACK = [(200, 0.40, 0.16), (235, 0.36, 0.15), (305, 0.36, 0.15), (340, 0.40, 0.16)]
FRONT = [(172, 0.52, 0.20), (8, 0.52, 0.20), (128, 0.62, 0.25), (52, 0.62, 0.25)]


def rift_walker(L):
	# ground ring (main, thin)
	L.layer("main")
	L.ellipse(RING_C, RING_RX + 0.02, RING_RY + 0.01, width=0.022)
	for i, (th, h, w) in enumerate(BACK):
		_stone(L, th, h, w, seed=i)
	# the rift with a gap round it
	L.layer("cut")
	L.poly(_rift_outline(0.42 + 0.06, -0.88, 0.37))
	L.layer("rift")
	L.poly(_rift_outline(0.42))
	L.layer("cyan")
	L.poly(_rift_outline(0.07, -0.74, 0.25, 0.008))
	for c, r in (((0.36, -0.52), 0.06), ((-0.34, -0.34), 0.045), ((0.30, -0.18), 0.035), ((-0.26, -0.66), 0.035)):
		L.poly([(c[0], c[1] - r * 1.5), (c[0] + r * 0.7, c[1]), (c[0], c[1] + r * 1.5), (c[0] - r * 0.7, c[1])])
	# side and front stones with gaps
	for i, (th, h, w) in enumerate(FRONT):
		lean = 0.02 if th in (0, 40) else -0.02
		L.layer("cut")
		_stone(L, th, h, w, lean, grow=GAP / 2 + 0.005, seed=i + 5)
		L.layer("main")
		_stone(L, th, h, w, lean, seed=i + 5)
	# chisel marks on the big stones
	L.layer("cut")
	for th, h, w in FRONT[2:]:
		a = math.radians(th)
		bx = RING_C[0] + RING_RX * math.cos(a)
		by = RING_C[1] + RING_RY * math.sin(a)
		L.polyline([(bx - w * 0.30, by - h * 0.55), (bx + w * 0.05, by - h * 0.62)], 0.018)


# ---------------------------------------------------------------- 7 Squad Up


def _bust(L, c, head_r, sh_w, sh_h, grow=0.0):
	g = grow
	L.circle((c[0], c[1]), head_r + g)
	top = c[1] + head_r + 0.05
	L.poly(smooth([(c[0] - sh_w - g, 0.62 + g), (c[0] - sh_w * 0.92 - g, top + sh_h * 0.25), (c[0] - sh_w * 0.55, top - g), (c[0], top - 0.015 - g), (c[0] + sh_w * 0.55, top - g), (c[0] + sh_w * 0.92 + g, top + sh_h * 0.25), (c[0] + sh_w + g, 0.62 + g)], closed=False, n=6) + [(c[0], 0.62 + g)])


def squad_up(L):
	# three petals in a ring (accent)
	L.layer("accent")
	for ang, ln in ((-90, 0.46), (-150, 0.40), (-30, 0.40)):
		a = math.radians(ang)
		L.poly(petal((0.17 * math.cos(a), -0.20 + 0.17 * math.sin(a)), ang, ln, ln * 0.78, notch=0.15))
	L.layer("gold")
	L.ellipse((0, -0.04), 0.84, 0.84, width=0.03)
	L.layer("cut")  # break the ring under the busts
	L.poly([(-0.9, 0.18), (0.9, 0.18), (0.9, 1.0), (-0.9, 1.0)])
	# busts (main): two at the sides, one in front, gaps between
	for s in (-1, 1):
		L.layer("cut")
		_bust(L, (s * 0.42, 0.06), 0.15, 0.27, 0.30, grow=GAP / 2 + 0.005)
		L.layer("main")
		_bust(L, (s * 0.42, 0.06), 0.15, 0.27, 0.30)
	L.layer("cut")
	_bust(L, (0.0, -0.02), 0.19, 0.34, 0.34, grow=GAP / 2 + 0.01)
	L.layer("main")
	_bust(L, (0.0, -0.02), 0.19, 0.34, 0.34)
	# flat base line
	L.layer("cut")
	L.poly([(-1, 0.62), (1, 0.62), (1, 1.2), (-1, 1.2)])
	L.layer("main")
	L.polyline([(-0.72, 0.665), (0.72, 0.665)], 0.035, taper=(0.012, 0.04))


BADGES = [
	("first_victory", "First Victory", first_victory),
	("track_ten_champion", "Track Ten Champion", track_ten),
	("reborn", "Reborn", reborn),
	("boss_breaker", "Boss Breaker", boss_breaker),
	("mythic_pull", "Mythic Pull", mythic_pull),
	("rift_walker", "Rift Walker", rift_walker),
	("squad_up", "Squad Up", squad_up),
]
