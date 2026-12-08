"""Render the seven badge drafts in two style variants, plus contact sheets.

uv run --with pillow --with numpy python tools/badge_art/render_badges.py [--only reborn] [--variant v1]
Output: assets/ui/badges/drafts/{v1_hanko,v2_neon}/<badge>.png (512x512) and sheet_<variant>.png.
Drawn at 4x (2048) and downscaled. Content stays inside radius 236 of 512 (Roblox crops to a circle).
"""

import argparse
import functools
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from art import (  # noqa: E402
	FONT_FREDOKA,
	GOLD_STOPS,
	Layers,
	add_light,
	blur,
	gold_material,
	grid,
	height_normals,
	lambert,
	new_rgba,
	noise,
	over,
	petal,
	ramp,
	rgb,
	specular,
	streak_noise,
	to_image,
)
from emblems import BADGES  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "ui", "badges", "drafts")
FINAL = 512
SS = 4
S = FINAL * SS
R = 236 * SS  # disc radius
R_RIM_IN = 0.93 * R
R_RING_IN = 0.805 * R
R_CENTRE = 0.785 * R
EMBLEM_BOX = 2 * 0.86 * R_CENTRE  # u,v = +-1 spans 86% of the centre radius

# palette (design doc 4.45 / 4.46, UiTheme.Dojo and UiTheme.Scroll)
VERMILION = rgb(200, 48, 44)
SAKURA = rgb(244, 145, 171)
GOLD = rgb(237, 183, 93)
CREAM = rgb(255, 243, 216)
BURGUNDY = rgb(87, 25, 44)
CYAN = rgb(46, 200, 208)
INK = rgb(34, 22, 24)
NEON_PINK = rgb(255, 92, 158)
NEON_AMBER = rgb(255, 170, 64)
RIFT_VIOLET = rgb(96, 64, 210)

DX, DY, RR, ANG = grid(S)


def disc_alpha(r):
	return np.clip(r - RR + 0.5 * SS, 0, SS) / SS


def band(r0, r1, soft=1.0 * SS):
	return np.clip((RR - r0) / soft + 0.5, 0, 1) * np.clip((r1 - RR) / soft + 0.5, 0, 1)


def ring_height(r0, r1, profile=0.6):
	t = np.clip((RR - r0) / (r1 - r0), 0, 1)
	return np.clip(np.sin(np.pi * t), 0, 1) ** profile


def gold_ring(img, r0, r1, strength):
	h = ring_height(r0, r1) * band(r0, r1)
	n = height_normals(h, strength)
	t = 0.15 + lambert(n) * 0.65 + specular(n, 30) * 0.4 + (noise(S, 3, S / 60, 3) - 0.5) * 0.05
	over(img, ramp(t, GOLD_STOPS), band(r0, r1))


# ---------------------------------------------------------------- shared rim


def rim(img, ring_fill, ring_glossy=True):
	"""Gold outer rim, lacquer ring (colour field given), thin inner gold bezel."""
	# lacquer ring
	ring = band(R_RING_IN - 2, R_RIM_IN + 2)
	over(img, ring_fill, ring)
	if ring_glossy:
		# soft gloss: a highlight band on the top-left of the ring
		gl = np.clip(np.cos(ANG - math.radians(-128)), 0, 1) ** 6 * ring_height(R_RING_IN, R_RIM_IN, 1.0)
		add_light(img, rgb(255, 235, 220), gl * 0.22)
		# a darker lower-right
		sh = np.clip(np.cos(ANG - math.radians(52)), 0, 1) ** 2 * ring
		over(img, rgb(0, 0, 0), sh * 0.25)
	gold_ring(img, R_RIM_IN, R, 2.2 * SS * 18)
	gold_ring(img, R_CENTRE, R_RING_IN, 1.4 * SS * 10)
	# fine dark line where rim meets ring, and at the very edge
	over(img, rgb(60, 30, 12), band(R_RIM_IN - 1.0 * SS, R_RIM_IN + 0.6 * SS) * 0.6)
	over(img, rgb(70, 36, 14), band(R - 1.2 * SS, R) * 0.7)


def inner_shadow(img, centre_mask, strength, radius=10 * SS, dx=4 * SS, dy=6 * SS):
	outside = 1 - centre_mask
	sh = blur(np.roll(np.roll(outside, dy, axis=0), dx, axis=1), radius) * centre_mask
	over(img, rgb(20, 8, 6), sh * strength)


# ---------------------------------------------------------------- V1 Hanko Medallion


def v1_base(name):
	img = new_rgba(S)
	centre = band(-10, R_CENTRE + 2)
	# parchment: cream, fibres, tea mottling, edge burn
	n1 = noise(S, 11, S / 6, 4)
	n2 = noise(S, 12, S / 30, 4)
	fib = streak_noise(S, 13, S / 3, S / 260, 8)
	base = ramp(0.5 + (n1 - 0.5) * 0.9, [(0, rgb(232, 210, 168)), (0.5, rgb(246, 232, 200)), (1, rgb(252, 243, 222))])
	base = base * (0.975 + 0.035 * fib[..., None]) - (n2[..., None] - 0.5) * 0.04
	edge = np.clip((RR / R_CENTRE - 0.72) / 0.28, 0, 1) ** 2
	base = base * (1 - edge[..., None] * 0.20) + rgb(150, 100, 50) * edge[..., None] * 0.10
	img[..., :3] = np.clip(base, 0, 1)
	img[..., 3] = centre
	# lacquer ring: burgundy lacquer, deep, with sparse gold maki-e petals
	ln = noise(S, 21, S / 10, 3)
	ring_col = ramp(ln * 0.6 + 0.2, [(0, rgb(52, 12, 24)), (0.5, rgb(80, 20, 38)), (1, rgb(104, 30, 48))])
	rim(img, ring_col)
	# maki-e petals on the ring (same on every badge)
	pl = Layers(S, (S / 2, S / 2), 2 * R)
	pl.layer("gold")
	rmid = (R_RING_IN + R_RIM_IN) / 2 / R
	for k in range(6):
		deg = -90 + k * 60 + 30
		if k == 2:
			continue  # the seal sits at the bottom
		a = math.radians(deg)
		c = (rmid * math.cos(a), rmid * math.sin(a))
		for i in range(5):
			pa = deg + i * 72
			pr = math.radians(pa)
			pl.poly(petal((c[0] + 0.004 * math.cos(pr), c[1] + 0.004 * math.sin(pr)), pa, 0.036, 0.032, notch=0.22))
	m = pl.masks()[0][1] * band(R_RING_IN, R_RIM_IN)
	over(img, gold_material(m, S, 1.5 * SS), m * 0.9)
	inner_shadow(img, centre, 0.55)
	return img


def v1_paint(img, masks, name):
	ink_var = noise(S, 31, S / 20, 4)
	rough = noise(S, 32, S / 260, 2)
	dry = streak_noise(S, 33, S / 5, S / 400, -18)
	grain = noise(S, 34, S / 500, 2)
	for kind, m in masks:
		if m.max() <= 0:
			continue
		if kind == "main":
			e = blur(m, 2.0 * SS)
			a = np.clip((e - 0.5 + (rough - 0.5) * 0.45) * 3.0 + 0.5, 0, 1) * np.clip(m * 1.5, 0, 1)
			a = np.maximum(a, erode_soft(m)) * (1 - np.clip((dry - 0.84) * 5, 0, 0.25))
			bleed = blur(m, 4 * SS) * 0.14
			over(img, rgb(90, 60, 50), bleed)
			col = ramp(ink_var, [(0, rgb(20, 14, 16)), (0.6, rgb(36, 24, 26)), (1, rgb(62, 40, 40))])
			over(img, col, a)
		elif kind == "accent":
			e = blur(m, 1.5 * SS)
			a = np.clip((e - 0.5 + (rough - 0.5) * 0.3) * 3 + 0.5, 0, 1) * np.clip(m * 1.5, 0, 1)
			speck = np.clip((grain - 0.72) * 5, 0, 0.6)  # hanko stamp grain
			a = a * (1 - speck)
			col = ramp(ink_var, [(0, rgb(176, 36, 34)), (0.5, VERMILION * 255 / 255), (1, rgb(214, 66, 52))])
			edge = np.clip(m - blur(m, 3 * SS), 0, 1)
			col = col * (1 - edge[..., None] * 0.5)
			over(img, col, a)
		elif kind in ("gold", "crack"):
			over(img, rgb(70, 40, 20), blur(m, 2 * SS) * 0.35)
			over(img, gold_material(m, S, 3 * SS), m)
		elif kind == "paper":
			col = ramp(noise(S, 35, S / 12, 3), [(0, rgb(250, 236, 206)), (1, rgb(255, 248, 232))])
			over(img, col, m)
		elif kind == "rift":
			paint_rift(img, m, glow=0.35)
		elif kind == "cyan":
			add_light(img, CYAN, blur(m, 6 * SS) * 0.5)
			over(img, rgb(150, 245, 248), m)
	return img


def erode_soft(m):
	b = blur(m, 2 * SS)
	return np.clip((b - 0.85) * 8, 0, 1)


def paint_rift(img, m, glow):
	d = blur(m, 14 * SS)
	d = d / max(d.max(), 1e-6)
	col = ramp(d, [(0, rgb(40, 18, 96)), (0.35, rgb(78, 46, 190)), (0.65, rgb(130, 110, 255)), (0.88, rgb(120, 220, 240)), (1, rgb(235, 255, 255))])
	swirl = streak_noise(S, 41, S / 30, S / 400, 80)
	col = col * (0.85 + 0.3 * swirl[..., None])
	add_light(img, rgb(110, 80, 240), blur(m, 30 * SS) * glow)
	add_light(img, CYAN, blur(m, 10 * SS) * glow * 0.8)
	over(img, np.clip(col, 0, 1), m)


def v1_seal(img):
	"""Round vermilion hanko seal on the ring at the bottom, a cream blossom mark in it."""
	sl = Layers(S, (S / 2, S / 2 + 0.835 * R), 2 * 0.095 * R)
	sl.layer("accent")
	sl.circle((0, 0), 1.0)
	sl.layer("cut")
	sl.ellipse((0, 0), 0.80, 0.80, width=0.09)
	for i in range(5):
		a = math.radians(-90 + i * 72)
		sl.poly(petal((0.06 * math.cos(a), 0.06 * math.sin(a)), math.degrees(a), 0.52, 0.42, notch=0.2))
	sl.layer("accent")
	sl.circle((0, 0), 0.12)
	masks = sl.masks()
	m = np.clip(sum(mm for _, mm in masks), 0, 1)
	over(img, rgb(30, 10, 8), blur(m, 4 * SS) * 0.5)
	grain = noise(S, 51, S / 500, 2)
	a = m * (1 - np.clip((grain - 0.75) * 5, 0, 0.5))
	over(img, VERMILION, a)


# ---------------------------------------------------------------- V2 Neon Dojo


def v2_base(name, trim):
	img = new_rgba(S)
	centre = band(-10, R_CENTRE + 2)
	t = np.clip(RR / R_CENTRE, 0, 1)
	base = ramp(t, [(0, rgb(70, 28, 50)), (0.55, rgb(40, 16, 32)), (1, rgb(14, 8, 16))])
	img[..., :3] = base
	img[..., 3] = centre
	# seigaiha (wave scale) pattern, faint
	sp = seigaiha(S, 0.11 * R)
	over(img, rgb(255, 160, 140), sp * centre * 0.07)
	ring_col = ramp(noise(S, 22, S / 10, 3) * 0.5 + 0.25, [(0, rgb(10, 6, 12)), (1, rgb(34, 18, 30))])
	rim(img, ring_col)
	# neon trim: a thin line in the middle of the ring broken into arcs, with tick marks
	rmid = (R_RING_IN + R_RIM_IN) / 2
	line = band(rmid - 1.2 * SS, rmid + 1.2 * SS)
	deg = (np.degrees(ANG) + 360) % 360
	gaps = np.ones_like(line)
	for g in (0, 90, 180, 270):
		d = np.abs(((deg - g + 180) % 360) - 180)
		gaps *= np.clip((d - 9) / 1.0, 0, 1)
	trim_m = line * gaps
	ticks = np.zeros_like(line)
	for g in (45, 135, 225, 315):
		d = np.abs(((deg - g + 180) % 360) - 180)
		ticks = np.maximum(ticks, np.clip((2.2 - d) / 0.6, 0, 1) * band(rmid - 12 * SS, rmid + 12 * SS))
	neon(img, trim_m + ticks * 0.9, trim, 1.0)
	# bezel glow on the inner gold line
	add_light(img, trim, blur(band(R_CENTRE - 2 * SS, R_CENTRE), 6 * SS) * centre * 0.6)
	inner_shadow(img, centre, 0.6)
	return img


@functools.lru_cache(maxsize=1)
def seigaiha(size, r):
	y, x = np.mgrid[0:size, 0:size].astype(np.float32)
	out = np.zeros((size, size), np.float32)
	row_h = r * 0.5
	# vectorised: nearest circle centre per row, top-most wins (scales overlap downward)
	vals = np.zeros((size, size), np.float32)
	best = np.full((size, size), -1e9, np.float32)
	for row in range(int(size / row_h) + 3):
		cy = row * row_h
		off = (row % 2) * r
		cx = np.round((x - off) / (2 * r)) * 2 * r + off
		d = np.hypot(x - cx, y - cy)
		inside = (d < r) & (y <= cy)
		ringv = np.zeros_like(d)
		for k in (0.92, 0.70, 0.48):
			ringv = np.maximum(ringv, np.clip(1 - np.abs(d - r * k) / (0.035 * r), 0, 1))
		take = inside & (cy > best)
		vals = np.where(take, ringv, vals)
		best = np.where(take, cy, best)
	return vals


def neon(img, m, colour, strength):
	add_light(img, colour, blur(m, 22 * SS) * 0.55 * strength)
	add_light(img, colour, blur(m, 7 * SS) * 0.8 * strength)
	core = np.clip(colour * 0.35 + 0.72, 0, 1)
	over(img, colour, np.clip(blur(m, 1.2 * SS) * 1.4, 0, 1))
	over(img, core, np.clip(m - 0.25, 0, 1) * 0.9)


def v2_paint(img, masks, name, trim):
	union = np.clip(sum(m for _, m in masks), 0, 1)
	# soft drop shadow under the whole emblem
	over(img, rgb(4, 2, 6), blur(np.roll(np.roll(union, 5 * SS, 0), 3 * SS, 1), 6 * SS) * 0.75)
	for kind, m in masks:
		if m.max() <= 0:
			continue
		if kind == "main":
			add_light(img, NEON_AMBER, blur(m, 18 * SS) * 0.30)
			over(img, gold_material(m, S, 4 * SS, 1.3), m)
		elif kind == "gold":
			add_light(img, rgb(255, 196, 90), blur(m, 14 * SS) * 0.45)
			col = ramp(gold_light(m), [(0, rgb(232, 168, 70)), (0.6, rgb(255, 222, 140)), (1, rgb(255, 248, 214))])
			over(img, col, m)
		elif kind in ("accent", "crack"):
			neon_fill(img, m, NEON_PINK)
		elif kind == "paper":
			add_light(img, rgb(255, 220, 170), blur(m, 16 * SS) * 0.35)
			col = ramp(noise(S, 35, S / 12, 3), [(0, rgb(246, 228, 196)), (1, rgb(255, 246, 226))])
			over(img, col, m)
		elif kind == "rift":
			paint_rift(img, m, glow=0.9)
		elif kind == "cyan":
			neon_fill(img, m, CYAN)
	return img


def gold_light(m):
	h = blur(m, 3 * SS)
	n = height_normals(np.minimum(h, m), 3 * SS * 1.6)
	return 0.35 + lambert(n) * 0.45 + specular(n, 20) * 0.4


def neon_fill(img, m, colour):
	add_light(img, colour, blur(m, 24 * SS) * 0.55)
	add_light(img, colour, blur(m, 8 * SS) * 0.6)
	inner = blur(m, 5 * SS)
	col = ramp(np.clip((inner - 0.3) / 0.7, 0, 1), [(0, colour), (0.6, np.clip(colour * 0.5 + 0.55, 0, 1)), (1, np.clip(colour * 0.2 + 0.85, 0, 1))])
	over(img, col, m)


def v2_gem(img, trim):
	gl = Layers(S, (S / 2, S / 2 + 0.835 * R), 2 * 0.075 * R)
	gl.layer("gold")
	gl.poly([(0, -1.0), (0.78, 0), (0, 1.0), (-0.78, 0)])
	gl.layer("accent")
	gl.poly([(0, -0.66), (0.48, 0), (0, 0.66), (-0.48, 0)])
	(_, gm), (_, am) = gl.masks()
	over(img, rgb(4, 2, 6), blur(gm, 3 * SS) * 0.7)
	over(img, gold_material(gm, S, 1.5 * SS), gm)
	neon_fill(img, am, trim)


# ---------------------------------------------------------------- render


def render(variant, key, fn):
	L = Layers(S, (S / 2, S / 2), EMBLEM_BOX)
	fn(L)
	masks = L.masks()
	if variant == "v1":
		img = v1_base(key)
		v1_paint(img, masks, key)
		v1_seal(img)
	else:
		trim = CYAN if key == "rift_walker" else NEON_AMBER
		img = v2_base(key, trim)
		accent = CYAN if key == "rift_walker" else NEON_PINK
		v2_paint(img, masks, key, trim)
		v2_gem(img, CYAN if key == "rift_walker" else NEON_PINK)
	img[..., 3] *= disc_alpha(R)
	return to_image(img, FINAL)


VARIANTS = {"v1": ("v1_hanko", "V1 Hanko Medallion"), "v2": ("v2_neon", "V2 Neon Dojo")}


def contact_sheet(variant, images):
	folder, title = VARIANTS[variant]
	pad, lab = 24, 34
	cols = 4
	W = cols * 512 + (cols + 1) * pad
	rows512 = 2
	h512 = rows512 * (512 + lab) + (rows512 + 1) * pad
	h150 = 150 + lab + 2 * pad
	hcrop = 220 + lab + 2 * pad
	H = 80 + h512 + h150 + hcrop + 60
	sheet = Image.new("RGB", (W, H), (38, 34, 40))
	d = ImageDraw.Draw(sheet)
	f_title = ImageFont.truetype(FONT_FREDOKA, 44)
	f_title.set_variation_by_axes([600, 100])
	f_lab = ImageFont.truetype(FONT_FREDOKA, 24)
	f_lab.set_variation_by_axes([500, 100])
	d.text((pad, 22), f"{title}  -  badge drafts (proposed, design doc 4.51)", font=f_title, fill=(255, 243, 216))
	y0 = 80
	for i, (key, label, im) in enumerate(images):
		cx = pad + (i % cols) * (512 + pad)
		cy = y0 + pad + (i // cols) * (512 + lab + pad)
		checker(sheet, cx, cy, 512)
		sheet.paste(im, (cx, cy), im)
		d.text((cx, cy + 512 + 4), f"{label}  (512)", font=f_lab, fill=(230, 220, 210))
	y1 = y0 + h512
	d.text((pad, y1), "At 150 px (the size players see in the badge list):", font=f_lab, fill=(230, 220, 210))
	for i, (key, label, im) in enumerate(images):
		x = pad + i * (150 + 40)
		small = im.resize((150, 150), Image.LANCZOS)
		sheet.paste(small, (x, y1 + lab + 6), small)
	y2 = y1 + h150
	d.text((pad, y2), "Circular-crop preview (Roblox crops badge icons to a circle; light and dark pages):", font=f_lab, fill=(230, 220, 210))
	for i, (key, label, im) in enumerate(images):
		x = pad + i * (150 + 40)
		bg = (235, 237, 240) if i % 2 == 0 else (25, 27, 30)
		tile = Image.new("RGB", (170, 170), bg)
		cropped = circle_crop(im).resize((150, 150), Image.LANCZOS)
		tile.paste(cropped, (10, 10), cropped)
		sheet.paste(tile, (x - 10, y2 + lab + 6))
	path = os.path.join(OUT, f"sheet_{folder}.png")
	sheet.save(path)
	return path


def circle_crop(im):
	m = Image.new("L", (512 * 4, 512 * 4), 0)
	ImageDraw.Draw(m).ellipse([8 * 4, 8 * 4, (512 - 8) * 4, (512 - 8) * 4], fill=255)  # radius 248 visible
	m = m.resize((512, 512), Image.LANCZOS)
	out = im.copy()
	a = np.minimum(np.asarray(out.getchannel("A")), np.asarray(m))
	out.putalpha(Image.fromarray(a))
	return out


def checker(sheet, x, y, n, cell=16):
	d = ImageDraw.Draw(sheet)
	for j in range(0, n, cell):
		for i in range(0, n, cell):
			c = (58, 54, 60) if ((i + j) // cell) % 2 == 0 else (48, 44, 50)
			d.rectangle([x + i, y + j, x + i + cell - 1, y + j + cell - 1], fill=c)


def main():
	ap = argparse.ArgumentParser()
	ap.add_argument("--only")
	ap.add_argument("--variant")
	ap.add_argument("--no-sheet", action="store_true")
	args = ap.parse_args()
	for variant in ("v1", "v2"):
		if args.variant and args.variant != variant:
			continue
		folder, _ = VARIANTS[variant]
		os.makedirs(os.path.join(OUT, folder), exist_ok=True)
		images = []
		for key, label, fn in BADGES:
			path = os.path.join(OUT, folder, f"{key}.png")
			if args.only and args.only != key:
				if os.path.exists(path):
					images.append((key, label, Image.open(path).convert("RGBA")))
				continue
			im = render(variant, key, fn)
			im.save(path)
			images.append((key, label, im))
			print("wrote", path, flush=True)
		if not args.no_sheet and len(images) == len(BADGES):
			print("wrote", contact_sheet(variant, images))


if __name__ == "__main__":
	main()
