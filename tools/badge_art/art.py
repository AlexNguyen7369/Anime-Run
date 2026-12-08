"""Raster helpers for the badge drafts: masks, noise, bevels, glows.

Everything is drawn at SS x the final size (supersampled) on float32 RGBA arrays in 0..1,
then downscaled with LANCZOS. Run through `uv run --with pillow --with numpy python ...`.
"""

import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONT_LUCKIEST = os.path.join(HERE, "fonts", "LuckiestGuy-Regular.ttf")
FONT_FREDOKA = os.path.join(HERE, "fonts", "Fredoka.ttf")

LIGHT = np.array([-0.55, -0.75, 0.62])  # top-left key light, same for every badge
LIGHT = LIGHT / np.linalg.norm(LIGHT)


def rgb(*c):
	return np.array(c, dtype=np.float32) / 255.0


# ---------------------------------------------------------------- canvas


def new_rgba(size):
	return np.zeros((size, size, 4), dtype=np.float32)


def grid(size):
	y, x = np.mgrid[0:size, 0:size].astype(np.float32)
	c = (size - 1) / 2.0
	dx, dy = x - c, y - c
	return dx, dy, np.hypot(dx, dy), np.arctan2(dy, dx)


def over(dst, color, alpha):
	"""Paint colour (array HxWx3 or 3) with alpha (HxW) over dst, straight alpha."""
	a = np.clip(alpha, 0, 1)[..., None]
	col = np.broadcast_to(color, dst[..., :3].shape) if np.ndim(color) == 1 else color
	da = dst[..., 3:4]
	out_a = a + da * (1 - a)
	safe = np.where(out_a > 1e-6, out_a, 1)
	dst[..., :3] = (col * a + dst[..., :3] * da * (1 - a)) / safe
	dst[..., 3:4] = out_a
	return dst


def add_light(dst, color, alpha, clip_alpha=None):
	"""Additive light (screen-like) inside the existing alpha (or clip_alpha)."""
	a = np.clip(alpha, 0, 1)[..., None]
	col = np.broadcast_to(color, dst[..., :3].shape) if np.ndim(color) == 1 else color
	dst[..., :3] = 1 - (1 - dst[..., :3]) * (1 - col * a)
	if clip_alpha is not None:
		dst[..., 3] = np.maximum(dst[..., 3], np.clip(alpha, 0, 1) * clip_alpha)
	return dst


def to_image(arr, size=None):
	a = np.clip(arr, 0, 1)
	# premultiply for a clean resample, then un-premultiply
	pm = a.copy()
	pm[..., :3] *= pm[..., 3:4]
	im = Image.fromarray((pm * 255 + 0.5).astype(np.uint8), "RGBA")
	if size:
		im = im.resize((size, size), Image.LANCZOS)
	p = np.asarray(im).astype(np.float32) / 255
	al = p[..., 3:4]
	p[..., :3] = np.where(al > 1e-4, p[..., :3] / np.maximum(al, 1e-4), 0)
	return Image.fromarray((np.clip(p, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


# ---------------------------------------------------------------- masks


def blur(mask, radius):
	if radius <= 0:
		return mask
	im = Image.fromarray(np.clip(mask * 255, 0, 255).astype(np.uint8), "L")
	# blur at a reduced size for speed when the radius is big
	if radius > 24:
		f = 4
		small = im.resize((im.width // f, im.height // f), Image.BILINEAR)
		small = small.filter(ImageFilter.GaussianBlur(radius / f))
		im = small.resize(im.size, Image.BILINEAR)
	else:
		im = im.filter(ImageFilter.GaussianBlur(radius))
	return np.asarray(im).astype(np.float32) / 255


def blurf(arr, radius):
	"""Blur a float field that may leave 0..1 (keeps precision via 16-bit trick)."""
	lo, hi = float(arr.min()), float(arr.max())
	if hi - lo < 1e-6:
		return arr.copy()
	n = (arr - lo) / (hi - lo)
	return blur(n, radius) * (hi - lo) + lo


def dilate(mask, px):
	im = Image.fromarray((np.clip(mask, 0, 1) * 255).astype(np.uint8), "L")
	k = int(px) * 2 + 1
	if k > 3:
		# MaxFilter is slow for large kernels: blur + threshold instead
		b = blur(mask, px * 0.5)
		return np.clip((b - 0.08) * 6, 0, 1)
	return np.asarray(im.filter(ImageFilter.MaxFilter(k))).astype(np.float32) / 255


def erode(mask, px):
	return 1 - dilate(1 - mask, px)


def shift(mask, dx, dy):
	out = np.zeros_like(mask)
	h, w = mask.shape
	xs, xd = (slice(0, w - dx), slice(dx, w)) if dx >= 0 else (slice(-dx, w), slice(0, w + dx))
	ys, yd = (slice(0, h - dy), slice(dy, h)) if dy >= 0 else (slice(-dy, h), slice(0, h + dy))
	out[yd, xd] = mask[ys, xs]
	return out


def noise(size, seed, cell, octaves=4, persistence=0.55):
	rng = np.random.default_rng(seed)
	total = np.zeros((size, size), np.float32)
	amp, norm = 1.0, 0.0
	for o in range(octaves):
		n = max(2, int(size / cell) + 2)
		low = rng.random((n, n)).astype(np.float32)
		im = Image.fromarray((low * 255).astype(np.uint8), "L").resize((size, size), Image.BICUBIC)
		total += amp * (np.asarray(im).astype(np.float32) / 255)
		norm += amp
		amp *= persistence
		cell /= 2.0
	return total / norm


def streak_noise(size, seed, cell_x, cell_y, angle_deg=0):
	"""Anisotropic noise (brush fibres): long along x before rotation."""
	rng = np.random.default_rng(seed)
	nx, ny = max(2, int(size / cell_x) + 2), max(2, int(size / cell_y) + 2)
	low = rng.random((ny, nx)).astype(np.float32)
	big = int(size * 1.5)
	im = Image.fromarray((low * 255).astype(np.uint8), "L").resize((big, big), Image.BICUBIC)
	im = im.rotate(angle_deg, Image.BICUBIC)
	o = (big - size) // 2
	im = im.crop((o, o, o + size, o + size))
	return np.asarray(im).astype(np.float32) / 255


def height_normals(height, strength):
	gy, gx = np.gradient(height * strength)
	n = np.dstack([-gx, -gy, np.ones_like(height)])
	n /= np.linalg.norm(n, axis=2, keepdims=True)
	return n


def lambert(normals):
	return np.clip((normals * LIGHT).sum(axis=2), 0, 1)


def specular(normals, power):
	h = LIGHT + np.array([0, 0, 1.0])
	h = h / np.linalg.norm(h)
	return np.clip((normals * h).sum(axis=2), 0, 1) ** power


def ramp(t, stops):
	"""stops: list of (pos, rgb array). t: HxW -> HxWx3."""
	pos = np.array([s[0] for s in stops], np.float32)
	cols = np.stack([s[1] for s in stops])
	t = np.clip(t, 0, 1)
	out = np.empty(t.shape + (3,), np.float32)
	for ch in range(3):
		out[..., ch] = np.interp(t, pos, cols[:, ch])
	return out


GOLD_STOPS = [
	(0.00, rgb(74, 38, 16)),
	(0.30, rgb(150, 92, 34)),
	(0.55, rgb(222, 165, 80)),
	(0.75, rgb(244, 200, 112)),
	(0.90, rgb(255, 232, 170)),
	(1.00, rgb(255, 250, 225)),
]


def gold_material(mask, size, bevel_px, strength=1.0, seed=7):
	"""Bevelled gold leaf for a mask: returns HxWx3 colour."""
	h = blur(mask, bevel_px)
	h = np.minimum(h, mask)  # flat top inside, rounded at the edges
	n = height_normals(h, strength * bevel_px * 1.6)
	diff = lambert(n)
	spec = specular(n, 24)
	grain = noise(size, seed, size / 40, 3) - 0.5
	t = 0.18 + diff * 0.62 + spec * 0.35 + grain * 0.06
	return ramp(t, GOLD_STOPS)


# ---------------------------------------------------------------- vector drawing on masks


class Layers:
	"""Ordered mask layers in emblem space: u, v in -1..1 map to a square box of `box` px at `center`.

	kind is a material name the style resolves ('main', 'accent', 'gold', 'paper', 'rift', 'cyan', 'wood').
	A 'cut' layer erases every earlier layer where it is drawn (keeps gaps between overlapping shapes).
	"""

	def __init__(self, size, center, box):
		self.size = size
		self.cx, self.cy = center
		self.half = box / 2.0
		self.layers = []  # (kind, PIL.Image L)
		self.cur = None

	def P(self, u, v):
		return (self.cx + u * self.half, self.cy + v * self.half)

	def L(self, d):
		return d * self.half

	def layer(self, kind):
		im = Image.new("L", (self.size, self.size), 0)
		self.layers.append((kind, im))
		self.cur = ImageDraw.Draw(im)
		return self

	# shapes (fill 255 draws, fill 0 erases within the current layer)
	def poly(self, pts, fill=255):
		self.cur.polygon([self.P(u, v) for u, v in pts], fill=fill)

	def circle(self, c, r, fill=255):
		x, y = self.P(*c)
		rr = self.L(r)
		self.cur.ellipse([x - rr, y - rr, x + rr, y + rr], fill=fill)

	def ellipse(self, c, rx, ry, fill=255, width=0):
		x, y = self.P(*c)
		box = [x - self.L(rx), y - self.L(ry), x + self.L(rx), y + self.L(ry)]
		if width:
			self.cur.ellipse(box, outline=fill, width=int(self.L(width)))
		else:
			self.cur.ellipse(box, fill=fill)

	def capsule(self, a, b, w, fill=255, w2=None):
		"""A limb: round-ended stroke from a to b, width w (tapering to w2)."""
		w2 = w if w2 is None else w2
		ax, ay = a
		bx, by = b
		dx, dy = bx - ax, by - ay
		ln = math.hypot(dx, dy) or 1e-6
		nx, ny = -dy / ln, dx / ln
		pts = [
			(ax + nx * w / 2, ay + ny * w / 2),
			(bx + nx * w2 / 2, by + ny * w2 / 2),
			(bx - nx * w2 / 2, by - ny * w2 / 2),
			(ax - nx * w / 2, ay - ny * w / 2),
		]
		self.poly(pts, fill)
		self.circle(a, w / 2, fill)
		self.circle(b, w2 / 2, fill)

	def polyline(self, pts, w, fill=255, taper=None):
		"""Round-joined stroke; taper=(w_start, w_end) varies the width along it (brush stroke)."""
		n = len(pts) - 1
		for i in range(n):
			if taper:
				w0 = taper[0] + (taper[1] - taper[0]) * (i / n)
				w1 = taper[0] + (taper[1] - taper[0]) * ((i + 1) / n)
			else:
				w0 = w1 = w
			self.capsule(pts[i], pts[i + 1], w0, fill, w1)

	def text(self, s, c, height, font_path=FONT_LUCKIEST, fill=255, tracking=0.0):
		px = int(self.L(height) * 1.35)
		font = ImageFont.truetype(font_path, px)
		x, y = self.P(*c)
		if tracking == 0:
			self.cur.text((x, y), s, font=font, fill=fill, anchor="mm")
			return
		widths = [font.getlength(ch) for ch in s]
		total = sum(widths) + self.L(tracking) * (len(s) - 1)
		cx = x - total / 2
		for ch, wdt in zip(s, widths):
			self.cur.text((cx + wdt / 2, y), ch, font=font, fill=fill, anchor="mm")
			cx += wdt + self.L(tracking)

	def masks(self):
		"""Resolve cut layers: returns [(kind, float mask)] without the cut layers."""
		out = []
		for kind, im in self.layers:
			m = np.asarray(im).astype(np.float32) / 255
			if kind == "cut":
				for item in out:
					item[1][...] = item[1] * (1 - m)
				continue
			out.append([kind, m])
		return [(k, m) for k, m in out]


# ---------------------------------------------------------------- shape helpers (emblem units)


def rot(pts, ang_deg, c=(0, 0)):
	a = math.radians(ang_deg)
	ca, sa = math.cos(a), math.sin(a)
	return [(c[0] + (u - c[0]) * ca - (v - c[1]) * sa, c[1] + (u - c[0]) * sa + (v - c[1]) * ca) for u, v in pts]


def arc_pts(c, r, a0, a1, n=48, ry=None):
	ry = r if ry is None else ry
	return [
		(c[0] + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), c[1] + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n)))
		for i in range(n + 1)
	]


def petal(c, ang_deg, length, width, notch=0.18, n=40):
	"""A sakura petal from its base at c, pointing along ang, with a notch at the tip."""
	pts = []
	for i in range(n + 1):
		t = i / n  # 0..1 along the outline from base round one side to the tip
		# egg profile: width peaks at 60% of the length
		s = t
		x = length * s
		half = width / 2 * math.sin(math.pi * min(1, s ** 0.8)) ** 0.9
		pts.append((x, half))
	right = pts
	left = [(x, -y) for x, y in reversed(pts)]
	tip_notch = [(length * (1 - notch), 0.0)]
	outline = [(0, 0)] + right[1:-1] + [(length * 0.97, width * 0.16), tip_notch[0], (length * 0.97, -width * 0.16)] + left[1:-1]
	return rot([(c[0] + x, c[1] + y) for x, y in outline], ang_deg, c)


def star_pts(c, r_out, r_in, points, ang0=-90):
	pts = []
	for i in range(points * 2):
		r = r_out if i % 2 == 0 else r_in
		a = math.radians(ang0 + i * 180 / points)
		pts.append((c[0] + r * math.cos(a), c[1] + r * math.sin(a)))
	return pts


def sparkle(c, r, thin=0.22):
	return star_pts(c, r, r * thin, 4)
