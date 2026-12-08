"""Squad Bonus chip art (design doc 4.50, proposed): a light emblem and a 2x mock of the HUD pill.

uv run --with pillow --with numpy python tools/badge_art/render_chip.py
Output in assets/ui/badges/drafts/squad_chip/:
  squad_icon_128.png   128x128 transparent, cream emblem with a dark outline (reads at 24-32 px)
  squad_chip_mock_2x.png  "SQUAD +20%" on the old HUD's dark round pill, at 2x
  squad_chip_preview.png  the icon at 24 / 32 / 64 px and the mock at 1x and 2x on dark and light grounds
Font: Fredoka (OFL) at weight 700 (Bold), the closest open copy of Roblox's Enum.Font.FredokaOne, the HUD's font.
"""

import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "ui", "badges", "drafts", "squad_chip")
FONT = os.path.join(HERE, "fonts", "Fredoka.ttf")

CREAM = (255, 243, 216)
OUTLINE = (18, 22, 43)  # UiTheme.Outline
PILL = (32, 43, 71)  # UiTheme.Colors.Panel
GOLD = (255, 214, 90)  # UiTheme.Colors.Gold
SAKURA = (244, 145, 171)
SS = 4


def icon(n=128):
	N = n * SS
	base = n * 0.86 * SS

	def shapes(grow, which):
		m = Image.new("L", (N, N), 0)
		d = ImageDraw.Draw(m)
		g = grow

		def bust(cx, head_y, hr, sw):
			d.ellipse([cx - hr - g, head_y - hr - g, cx + hr + g, head_y + hr + g], fill=255)
			top = head_y + hr + N * 0.035
			d.rounded_rectangle([cx - sw - g, top - g, cx + sw + g, base + sw * 1.2 + g], radius=sw * 0.9 + g, fill=255)

		if which == "side":
			for s in (-1, 1):
				bust(N / 2 + s * N * 0.275, N * 0.34, N * 0.105, N * 0.165)
		else:
			bust(N / 2, N * 0.30, N * 0.135, N * 0.215)
		# clip at the base line
		d.rectangle([0, base + g, N, N], fill=0)
		return m

	ow = N * 0.045  # outline width (about 1.5 px at 32)
	cut = N * 0.03
	side = shapes(0, "side")
	front = shapes(0, "front")
	front_gap = shapes(cut, "front")
	side_vis = Image.composite(Image.new("L", (N, N), 0), side, front_gap)
	fill = Image.composite(Image.new("L", (N, N), 255), side_vis, front)
	# outline: dilate the fill
	outline = fill.filter(ImageFilter.GaussianBlur(ow * 0.55)).point(lambda v: 255 if v > 18 else int(v * 255 / 18))
	img = Image.new("RGBA", (N, N), OUTLINE + (0,))
	img.putalpha(outline)
	# fill: cream with a soft sakura blush at the bottom, a light top highlight
	grad = Image.new("RGB", (1, N))
	for y in range(N):
		t = y / N
		c = tuple(int(CREAM[i] * (1 - t * 0.35) + SAKURA[i] * (t * 0.35)) for i in range(3))
		grad.putpixel((0, y), c)
	grad = grad.resize((N, N))
	img.paste(grad, (0, 0), fill)
	return img.resize((n, n), Image.LANCZOS)


def font(px, weight=700):
	f = ImageFont.truetype(FONT, px)
	f.set_variation_by_axes([weight, 100])
	return f


def chip(scale=2, pct="+20%"):
	h = 30 * scale
	S = SS
	f = font(int(h * 0.62 * S))
	label1, label2 = "SQUAD ", pct
	w1, w2 = f.getlength(label1), f.getlength(label2)
	ic = int(h * 0.80)
	pad = int(h * 0.30)
	W = pad + ic + int(h * 0.15) + int((w1 + w2) / S) + pad + int(h * 0.1)
	img = Image.new("RGBA", (W * S, h * S), (0, 0, 0, 0))
	d = ImageDraw.Draw(img)
	stroke = max(2, int(1.5 * scale)) * S
	d.rounded_rectangle([0, 0, W * S - 1, h * S - 1], radius=h * S // 2, fill=OUTLINE)
	d.rounded_rectangle([stroke, stroke, W * S - 1 - stroke, h * S - 1 - stroke], radius=h * S // 2 - stroke, fill=PILL)
	# a faint top sheen like the old HUD pills
	sheen = Image.new("L", img.size, 0)
	ImageDraw.Draw(sheen).rounded_rectangle([stroke * 2, stroke * 2, W * S - stroke * 2, h * S * 0.48], radius=h * S // 3, fill=34)
	img.paste((255, 255, 255, 255), (0, 0), sheen.filter(ImageFilter.GaussianBlur(S * 2)))
	ico = icon(ic * S)
	img.alpha_composite(ico, (pad * S, (h * S - ic * S) // 2))
	tx = (pad + ic + int(h * 0.15)) * S
	ty = h * S // 2 + int(1 * scale * S)
	tstroke = int(1.5 * scale * S)
	d.text((tx, ty), label1, font=f, fill=(255, 255, 255), anchor="lm", stroke_width=tstroke, stroke_fill=OUTLINE)
	d.text((tx + w1, ty), label2, font=f, fill=GOLD, anchor="lm", stroke_width=tstroke, stroke_fill=OUTLINE)
	return img.resize((W, h), Image.LANCZOS)


def preview(ic128, mock2x, mock1x):
	W, H = 1060, 444
	sheet = Image.new("RGB", (W, H), (40, 36, 42))
	d = ImageDraw.Draw(sheet)
	f = font(20, 500)
	d.text((20, 14), "Squad chip drafts (design doc 4.50, proposed). Font: Fredoka Bold (700), the open copy of Roblox FredokaOne", font=f, fill=CREAM)
	grounds = [((22, 26, 40), "HUD dark"), ((120, 170, 210), "sky"), ((230, 230, 232), "light")]
	for row, (bg, name) in enumerate(grounds):
		y = 60 + row * 120
		sheet.paste(Image.new("RGB", (W - 40, 108), bg), (20, y))
		x = 40
		for size in (24, 32, 64):
			im = ic128.resize((size, size), Image.LANCZOS)
			sheet.paste(im, (x, y + 54 - size // 2), im)
			x += size + 28
		sheet.paste(mock1x, (x + 10, y + 54 - mock1x.height // 2), mock1x)
		x += mock1x.width + 40
		sheet.paste(mock2x, (x, y + 54 - mock2x.height // 2), mock2x)
		d.text((W - 120, y + 6), name, font=font(16, 500), fill=(255, 255, 255) if row < 2 else (40, 40, 40))
	d.text((40, H - 30), "icon at 24 / 32 / 64 px, then the pill at 1x and 2x", font=font(16, 500), fill=(200, 196, 200))
	return sheet


def main():
	os.makedirs(OUT, exist_ok=True)
	ic = icon(128)
	ic.save(os.path.join(OUT, "squad_icon_128.png"))
	m2 = chip(2)
	m2.save(os.path.join(OUT, "squad_chip_mock_2x.png"))
	m1 = chip(1)
	preview(ic, m2, m1).save(os.path.join(OUT, "squad_chip_preview.png"))
	for n in ("squad_icon_128.png", "squad_chip_mock_2x.png", "squad_chip_preview.png"):
		print("wrote", os.path.join(OUT, n))


if __name__ == "__main__":
	main()
