"""Neon dojo trim: the HUD Tab tilt icons on a gold plinth instead of the slanted cyan tab (design doc 4.40, 4.46,
docs/UI_NEON_TRIM_SPEC.md). Drafts for the owner; nothing is uploaded.

uv run --with pillow --with numpy python tools/hud_plinth_art/render_plinths.py

How: the object art is kept pixel for pixel. Only the tab's cyan pixels change. They are found by colour inside the tab
band at the bottom of each icon, including the blends with the dark outline. Each one is repainted gold from the same
cyan structure (the light top stripe becomes the highlight, the body gradient becomes the gold gradient), so the
plinth has exactly the tab's shape, slant and outline. A soft diagonal sheen is laid on the gold. There is no frame or
tile.
Output: assets/ui/hud_neon_plinth/drafts/<Icon>.png (512x512) and sheet_neon_plinth.png.
"""

import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(ROOT, "assets", "ui", "hud_tabtilt")
OUT = os.path.join(ROOT, "assets", "ui", "hud_neon_plinth", "drafts")
FONT = os.path.join(ROOT, "tools", "badge_art", "fonts", "Fredoka.ttf")

# The Tab tilt icons that stand on a tab in the HUD (Client/RollToast/Ui/HudIcons): HUD key -> source file.
# Summon uses the Gem art, and Auto uses AutoPlay (AutoArrows has no tab). Daily, Market and Settings sit in the pills
# with their small icons, which are not redrawn (spec 1).
ICONS = [
	("Index", "Index"),
	("Items", "Items"),
	("Rebirth", "Rebirth"),
	("Quests", "Quests"),
	("Shop", "Shop"),
	("Boss", "Boss"),
	("Team", "Team_N3"),
	("Auto", "AutoPlay"),
	("Upgrade", "Upgrade"),
	("Stats", "Stats"),
	("Gem / Summon", "Gem"),
]

TRIM_GOLD = np.array([232, 190, 96], np.float32)  # UiTheme.Trim.Gold
GOLD_DEEP = np.array([178, 124, 40], np.float32)
GOLD_HI = np.array([255, 238, 176], np.float32)
BAND_TOP = 290  # the tab band: every tab lies below this row (512 px art)


def tab_weight(px):
	"""How much of each pixel is the cyan tab (0..1), counting blends with the dark outline."""
	r, g, b, a = (px[..., i] for i in range(4))
	k = np.clip((b - 15) / (255 - 15), 0, 1)  # cyan has B = 255; the outline (4, 6, 15)
	safe = np.maximum(k, 1e-3)
	rn, gn = r / safe, g / safe  # the cyan colour before the blend
	cyan = (b > 40) & (g >= 0.48 * b) & (r <= 0.62 * b) & (g <= 0.92 * b) & (a > 0)
	return np.where(cyan, k, 0.0), rn, gn


def template_region():
	"""Where today's tab paints cyan (AutoPlay's tab, which every icon but Team shares), widened 3 px for blends."""
	px = np.asarray(Image.open(os.path.join(SRC, "AutoPlay.png")).convert("RGBA")).astype(np.float32)
	k, _, _ = tab_weight(px)
	k[:BAND_TOP] = 0
	m = Image.fromarray(((k > 0) * 255).astype(np.uint8), "L").filter(ImageFilter.MaxFilter(7))
	return np.asarray(m) > 0


def recolour(src, region=None):
	"""region limits the repaint to the shared tab's pixels (keeps blue objects such as Index's cards untouched)."""
	px = np.asarray(src.convert("RGBA")).astype(np.float32)
	h, w = px.shape[:2]
	k, rn, gn = tab_weight(px)
	k[:BAND_TOP] = 0
	if region is not None:
		k[~region] = 0
	# stripe: the light top line (R about 132); body: G runs 196 (top) to 160 (bottom)
	stripe = np.clip((rn - 40) / (132 - 40), 0, 1)
	body_t = np.clip((gn - 130) / (198 - 130), 0, 1)
	body = GOLD_DEEP + (TRIM_GOLD + 14 - GOLD_DEEP) * body_t[..., None] ** 0.8
	col = body * (1 - stripe[..., None]) + GOLD_HI * stripe[..., None]
	# a soft diagonal sheen across the plinth (polished metal), the same on every icon
	y, x = np.mgrid[0:h, 0:w].astype(np.float32)
	band = np.exp(-(((x - y * 0.55) - 205) / 34) ** 2) * 0.22 + np.exp(-(((x - y * 0.55) - 262) / 12) ** 2) * 0.18
	col = col + (255 - col) * band[..., None]
	out = px.copy()
	outline = np.array([18, 12, 6], np.float32)  # warm the dark mix so the gold edge does not go blue
	rgb = col * k[..., None] + outline * (1 - k[..., None])
	m = k > 0
	out[..., :3][m] = rgb[m]
	return Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8), "RGBA")


def checker(size, a=(58, 54, 60), b=(48, 44, 50), cell=16):
	im = Image.new("RGB", (size, size), a)
	d = ImageDraw.Draw(im)
	for j in range(0, size, cell):
		for i in range(0, size, cell):
			if ((i + j) // cell) % 2:
				d.rectangle([i, j, i + cell - 1, j + cell - 1], fill=b)
	return im


def font(px, weight=600):
	f = ImageFont.truetype(FONT, px)
	f.set_variation_by_axes([weight, 100])
	return f


def hud_strip(pairs, which, size, bg_top, bg_bottom, width):
	"""Icons at real HUD size with their white outlined labels, over a sky-like ground."""
	h = size + 30
	strip = Image.new("RGB", (width, h + 16))
	d = ImageDraw.Draw(strip)
	for y in range(h + 16):
		t = y / (h + 16)
		d.line([(0, y), (width, y)], fill=tuple(int(bg_top[i] * (1 - t) + bg_bottom[i] * t) for i in range(3)))
	f = font(max(11, int(size * 0.26)), 700)
	x = 14
	for label, cyan, gold in pairs:
		im = (gold if which == "gold" else cyan).resize((size, size), Image.LANCZOS)
		strip.paste(im, (x, 6), im)
		d.text((x + size / 2, 6 + size + 10), label.split(" ")[0], font=f, fill=(255, 255, 255), anchor="mm", stroke_width=2, stroke_fill=(18, 22, 43))
		x += size + 18
	return strip


def sheet(pairs):
	n = len(pairs)
	col_w = 2 * 256 + 36
	cols = 3
	rows = (n + cols - 1) // cols
	W = cols * col_w + 40
	grid_h = rows * (256 + 40) + 20
	hud_rows = []
	for size in (72, 50):
		for which in ("cyan", "gold"):
			for bg in (((92, 168, 232), (150, 205, 245)), ((24, 22, 34), (40, 34, 52))):
				hud_rows.append((size, which, bg))
	strips = [hud_strip(pairs, w, s, bg[0], bg[1], W - 40) for s, w, bg in hud_rows]
	H = 90 + grid_h + 40 + sum(s.height + 34 for s in strips) + 20
	out = Image.new("RGB", (W, H), (38, 34, 40))
	d = ImageDraw.Draw(out)
	d.text((20, 18), "HUD icons: cyan tab (today) vs gold plinth (Neon dojo trim draft, design doc 4.40 / 4.46)", font=font(30), fill=(255, 243, 216))
	d.text((20, 58), "Objects unchanged; only the tab becomes gold, UiTheme.Trim.Gold (232, 190, 96). Left: today. Right: draft.", font=font(19, 500), fill=(220, 212, 205))
	f = font(20, 500)
	for i, (label, cyan, gold) in enumerate(pairs):
		cx = 20 + (i % cols) * col_w
		cy = 90 + (i // cols) * (256 + 40)
		for j, im in enumerate((cyan, gold)):
			bg = checker(256)
			sm = im.resize((256, 256), Image.LANCZOS)
			bg.paste(sm, (0, 0), sm)
			out.paste(bg, (cx + j * 266, cy))
		d.text((cx, cy + 260), f"{label}: today | gold plinth", font=f, fill=(230, 220, 210))
	y = 90 + grid_h + 20
	for (size, which, bg), s in zip(hud_rows, strips):
		ground = "sky" if bg[0][0] > 60 else "dark"
		d.text((20, y), f"At {size} px ({'desktop' if size == 72 else 'phone scale'}), {'today, cyan tab' if which == 'cyan' else 'draft, gold plinth'}, over {ground}:", font=f, fill=(230, 220, 210))
		out.paste(s, (20, y + 28))
		y += s.height + 34
	return out


def main():
	os.makedirs(OUT, exist_ok=True)
	pairs = []
	region = template_region()
	for label, name in ICONS:
		src = Image.open(os.path.join(SRC, f"{name}.png")).convert("RGBA")
		# Team_N3 has its own tab (tools/blender/portrait/draw_team_ui.py) and no blue in its object
		gold = recolour(src, None if name == "Team_N3" else region)
		gold.save(os.path.join(OUT, f"{name}.png"))
		pairs.append((label, src, gold))
		print("wrote", os.path.join(OUT, f"{name}.png"))
	path = os.path.join(OUT, "sheet_neon_plinth.png")
	sheet(pairs).save(path)
	print("wrote", path)


if __name__ == "__main__":
	main()
