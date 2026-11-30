# The Golden King's arena, Blender remodel, pass 2 (goal blender-redo, deliverable br-arena; after the art review of pass 1).
# Drafts and renders only. Built on the pass-1 core (build_king_arena_v2.py, unchanged): same fixed gameplay envelope, same
# checks, same event camera. One thin script per rendition calls main():
#   blender -b --factory-startup -P tools/blender/arena/king_model_for_arena.py            (once: the approved king model)
#   blender -b --factory-startup -P tools/blender/arena/build_king_arena_v3a2.py -- [--fast] [--save] [shot name part ...]
#   blender -b --factory-startup -P tools/blender/arena/build_king_arena_v3b2.py -- ...
# Renders: assets/arena_draft/redo/KingArenaV3<A2|B2>_<shot>.jpg (quality 88); counts: build/arena/king_arena_v2<a2|b2>_report.json
# (the pass-1 report writer names the file).
# What pass 2 changes (review points 1 to 6):
#   1 the approved king model (build_boss_king.build(), 2,872 triangles, his scale and hover unchanged) instead of a block
#     figure, a gold halo disc that faces the camera behind him, and one warm light on him;
#   2 the mound's gold: orange albedo, three tones with dark gold in the hollows, far less self-glow and fill;
#   3 landmarks all round the lap: a tall royal tower pair with a sun disc over the royal box, a tower over each side door,
#     four stepped corner towers with giant banners;
#   4 the lanes stay flat but get worn, grimy borders, an inlaid start band, a medallion per lane every 45 degrees, and flat
#     sand drifts at the band's edges; the towers' and banners' long shadows fall across the lanes;
#   5 the stands: seated crowd cards (one textured quad per seat row; the royal box stays empty), dark cloth on every parapet,
#     flag poles on the tiers;
#   6 B2: at most 12 real lights (counted and printed); every other fire is a flame with a baked light pool (a flat glow card on
#     the floor and on the wall behind it: vertex colour or an emissive decal in game).
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_king_arena_v2 as c  # noqa: E402  (main is not run on import)

P, T, R, S, pol, hexc, rgb = c.P, c.T, c.R, c.S, c.pol, c.hexc, c.rgb
G = c.G
R_IN, R_OUT, R_WALL, R_STAND, LANES, LANE_W = c.R_IN, c.R_OUT, c.R_WALL, c.R_STAND, c.LANES, c.LANE_W
POD_H, TIER_D, TIER_H, SEG, SEG_A, GATE_A = c.POD_H, c.TIER_D, c.TIER_H, c.SEG, c.SEG_A, c.GATE_A
KING_BLEND = os.path.join(c.BUILD, "boss_king_for_arena.blend")
START_A = math.radians(278)  # the start band, before the royal box
c.TH0 = math.radians(-72)  # the hero spot: the gate stands just right of the king, the start band in the foreground
MAX_LIGHTS_B = 12

RENDITIONS = {
	"A2": dict(
		c.RENDITIONS["A"], title="Golden hour, pass 2", pylons=True, awn_step=3, sun=(62, 17, 8.5, (1.0, 0.58, 0.30)), amb="#8E7CA8", amb_s=0.6,
		fire_w=0.0, king_glow=0, king_light=14000, mound_light=30000, halo=2.2, pools=False, exposure=0.0,
	),
	"B2": dict(
		c.RENDITIONS["B"], title="Dusk, fire light, pass 2", pylons=True, awn_step=3, sun=(128, 34, 1.3, (0.55, 0.66, 1.0)), amb="#3A3A74", amb_s=0.78,
		fire_w=0.0, king_glow=0, king_light=11000, mound_light=11000, halo=1.8, pools=True, exposure=0.15,
	),
}
c.CLASS.update({"crowd": "cloth", "medal": "glazed", "startBand": "glazed", "coinsMid": "gold", "coinsDark": "gold", "halo": "fx", "pool": "fx", "sandFlat": "paving"})


# --- Textures new in pass 2 ---
def tx_lane3(seed, base):
	"""A lane course: 16 studs along, 8 across. Stronger slab tones, scuffs, and grime and wear toward both borders."""
	px, n, m = 16, 16, 8
	rng = np.random.default_rng(seed)
	U, V = np.meshgrid((np.arange(n * px) + 0.5) / px, (np.arange(m * px) + 0.5) / px)
	img = np.tile(hexc(base), (m * px, n * px, 1))
	img *= (1 + rng.normal(0, 0.03, (m * px, n * px)))[..., None]
	for row in range(2):
		for col in range(-1, 3):
			x0 = col * 8 + row * 4
			sel = (V >= row * 4) & (V < row * 4 + 4) & (U >= x0) & (U < x0 + 8)
			img[sel] *= rng.uniform(0.84, 1.1) * np.array([1.0, rng.uniform(0.96, 1.02), rng.uniform(0.9, 1.04)])
			img[(np.abs(U - x0) < 0.11) & (V >= row * 4) & (V < row * 4 + 4)] *= 0.6
		img[np.abs(V - row * 4) < 0.11] *= 0.6
	edge = np.minimum(V, m - V)  # 0 at the lane's borders
	grime = np.clip(1 - edge / 1.6, 0, 1) * (0.55 + 0.45 * c.vnoise(U / n, V / m, 9, 4, seed + 5))
	img *= (1 - 0.42 * grime)[..., None]
	img *= (1 + 0.09 * np.exp(-((V - 4) ** 2) / 2.5))[..., None]  # the worn running line
	for _ in range(5):
		c.crack(img, rng, px, n, m, rng.uniform(0, n), rng.uniform(0, m), rng.uniform(2, 7), 0.6)
	for _ in range(26):  # chips along the borders
		x, y, r = rng.uniform(0, n), rng.choice([rng.uniform(0, 0.8), rng.uniform(m - 0.8, m)]), rng.uniform(0.15, 0.4)
		img[(U - x) ** 2 + (V - y) ** 2 < r * r] *= 0.55
	return c.np_image(f"KingV3Lane{seed}", img)


def tx_medal():
	"""A lane medallion, 1 x 1 on UVs: a gold ring, a blue field, a sixteen-ray sun, worn."""
	w = 160
	U, V = np.meshgrid((np.arange(w) + 0.5) / w * 2 - 1, (np.arange(w) + 0.5) / w * 2 - 1)
	d, a = np.hypot(U, V), np.arctan2(V, U)
	img = np.tile(hexc("#CDAA7C"), (w, w, 1))
	img[d < 0.96] = hexc("#B8862A")
	img[d < 0.86] = hexc("#27379A")
	img[(d < 0.80) & (d > 0.30) & (np.cos(16 * a) > 0.35 + 0.9 * (d - 0.3))] = hexc("#EAB840")
	img[(d < 0.30)] = hexc("#F2C244")
	img[(d < 0.72) & (d > 0.66)] = hexc("#E8E0C8")
	rng = np.random.default_rng(4)
	img *= (0.86 + 0.2 * c.vnoise((U + 1) / 2, (V + 1) / 2, 7, 7, 3))[..., None]
	img *= (1 + rng.normal(0, 0.03, (w, w)))[..., None]
	return c.np_image("KingV3Medal", img)


def tx_start():
	"""The start band across the lanes: 8 studs along (one lane), v across 5 studs: blue and gold triangles between gold lines."""
	px = 16
	w, h = 8 * px, 5 * px
	U, V = np.meshgrid((np.arange(w) + 0.5) / px, (np.arange(h) + 0.5) / px)
	img = np.tile(hexc("#27379A"), (h, w, 1))
	tri = (np.abs((U % 2) - 1) * 3.4 < (V - 0.8)) & (V < 4.2)
	img[tri] = hexc("#EAB840")
	img[(V < 0.6) | (V > 4.4)] = hexc("#B8862A")
	img[(np.abs(V - 0.8) < 0.08) | (np.abs(V - 4.2) < 0.08)] = hexc("#E8E0C8")
	img *= (0.85 + 0.22 * c.vnoise(U / 8, V / 5, 6, 4, 8))[..., None]
	return c.np_image("KingV3Start", img)


def tx_crowd():
	"""A seated row of spectators, 32 studs along, 3.6 high, on the shaded riser behind them: robes in the arena's colours,
	heads, head cloths; gaps in the row. No faces, no real people."""
	px = 16
	w, h = 32 * px, int(3.6 * px)
	rng = np.random.default_rng(31)
	U, V = np.meshgrid((np.arange(w) + 0.5) / px, (np.arange(h) + 0.5) / px)
	img = np.tile(hexc("#9C774E"), (h, w, 1))
	img *= (0.9 + 0.1 * V / 3.6)[..., None]
	robes = ["#E9D8B4", "#A41E2A", "#2C3C9C", "#1F7A8C", "#C98A2A", "#7A1220", "#D8C8A8", "#5C3A26", "#E8B23C", "#B9B2C8"]
	skins = ["#C98E62", "#A8683E", "#E0B088", "#8A5230"]
	x = 0.3
	while x < 31.2:
		wd = rng.uniform(1.25, 1.6)
		if rng.random() < 0.8:
			cx, ht = x + wd / 2, rng.uniform(1.9, 2.4)
			robe = hexc(robes[rng.integers(len(robes))]) * rng.uniform(0.8, 1.05)
			body = (np.abs(U - cx) < wd / 2 * (1 - 0.25 * V / ht)) & (V < ht)
			img[body] = robe
			img[body & (np.abs(U - cx) < 0.12)] *= 0.8
			head = (U - cx) ** 2 + (V - ht - 0.42) ** 2 < 0.46**2
			img[head] = hexc(skins[rng.integers(len(skins))])
			if rng.random() < 0.6:  # a head cloth or dark hair
				img[head & (V > ht + 0.5)] = hexc(robes[rng.integers(len(robes))]) if rng.random() < 0.5 else hexc("#2A1A18")
			if rng.random() < 0.15:  # a raised arm
				img[(np.abs(U - cx - 0.75) < 0.16) & (V > ht - 0.4) & (V < ht + 1.1)] = robe
		x += wd + rng.uniform(0.05, 0.5)
	return c.np_image("KingV3Crowd", img)


def tx_coins3(name, base, face, rim, seed):
	"""Gold coins, 8 studs a repeat, pushed toward orange; dark gaps between the coins."""
	px, n = 24, 8
	w = n * px
	rng = np.random.default_rng(seed)
	U, V = np.meshgrid((np.arange(w) + 0.5) / px, (np.arange(w) + 0.5) / px)
	img = np.tile(hexc(base), (w, w, 1))
	for _ in range(260):
		cx, cy, r = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(0.5, 0.95)
		dx, dy = (U - cx + n / 2) % n - n / 2, (V - cy + n / 2) % n - n / 2
		d = np.hypot(dx, dy)
		tone = rng.uniform(0.8, 1.12)
		img[d < r] = hexc(face) * tone
		img[(d < r) & (d > r * 0.74)] = hexc(rim) * tone
		img[(d < r) & (dy < -r * 0.5)] *= 0.62
	return c.np_image(name, img)


def radial_image(name, color, ring=False, rays=0):
	"""A soft round glow with alpha: for the king's halo (a ring and rays) and the baked light pools."""
	w = 256
	U, V = np.meshgrid((np.arange(w) + 0.5) / w * 2 - 1, (np.arange(w) + 0.5) / w * 2 - 1)
	d, a = np.hypot(U, V), np.arctan2(V, U)
	al = np.exp(-((d / 0.42) ** 2)) * (0.75 if ring else 1.0)
	if ring:
		al += 0.55 * np.exp(-(((d - 0.62) / 0.035) ** 2)) + 0.25 * np.exp(-(((d - 0.74) / 0.02) ** 2))
	if rays:
		al += 0.35 * (np.cos(rays * a) > 0.82) * np.clip((0.98 - d) / 0.4, 0, 1) * (d > 0.66)
	al = np.clip(al * (d < 0.99), 0, 1)
	img = bpy.data.images.new(name, w, w, alpha=True)
	px = np.concatenate([np.tile(hexc(color), (w, w, 1)), al[..., None]], axis=2).astype(np.float32)
	img.pixels.foreach_set(px.ravel())
	img.pack()
	return img


def glow_tex_mat(name, image, strength):
	m = bpy.data.materials.new(name)
	nt = m.node_tree
	b = c.bsdf_of(m)
	tex = nt.nodes.new("ShaderNodeTexImage")
	tex.image = image
	b.inputs["Base Color"].default_value = (0, 0, 0, 1)
	nt.links.new(tex.outputs["Color"], b.inputs["Emission Color"])
	nt.links.new(tex.outputs["Alpha"], b.inputs["Alpha"])
	b.inputs["Emission Strength"].default_value = strength
	b.inputs["Roughness"].default_value = 1.0
	m.surface_render_method = "BLENDED"
	m.use_backface_culling = False
	c._mats[name] = m


# --- Pass 2 pieces ---
def bay3(variant):
	"""The pass-1 bay plus the stands' dressing: a seated crowd card on every seat row, dark cloth with a gold sun on every
	parapet, two flag poles."""
	p = c.bay(variant)
	t = math.tan(SEG_A / 2)
	d = (TIER_D - 5.0) / 4
	rng = random.Random(70 + variant)
	for i in range(G["tiers"]):
		r0, z0 = R_STAND + i * TIER_D, POD_H + i * TIER_H
		door = (i + variant) % 2 == 1
		for j in range(4):
			xb = r0 + 5.0 + (j + 1) * d - 0.3  # just before the next riser (or the next parapet)
			zb = z0 + (j + 1) * 4
			hw = xb * t * 0.97
			u0 = rng.uniform(0, 1)
			for y0, y1 in ((-hw, -3.9), (3.9, hw)) if (door and j == 0) else ((-hw, hw),):
				ua, ub = u0 + (y0 + hw) / 32.0, u0 + (y1 + hw) / 32.0
				p.face([(xb, y0, zb), (xb, y1, zb), (xb, y1, zb + 3.6), (xb, y0, zb + 3.6)], "crowd", [(ua, 0), (ub, 0), (ub, 1), (ua, 1)])
		cloth = ("banner2", "blue2", "banner2", "blue2")[i]
		hw = r0 * t * 0.66
		p.face([(r0 - 0.36, -hw, z0 + 0.5), (r0 - 0.36, hw, z0 + 0.5), (r0 - 0.36, hw, z0 + 4.5), (r0 - 0.36, -hw, z0 + 4.5)], cloth)
		for z in (z0 + 0.7, z0 + 4.1):
			p.face([(r0 - 0.4, -hw, z), (r0 - 0.4, hw, z), (r0 - 0.4, hw, z + 0.3), (r0 - 0.4, -hw, z + 0.3)], "gold")
		p.cyl(1.25, 0.2, None, "goldHi", n=8, mtx=T((r0 - 0.4, 0, z0 + 2.5)) @ R(-math.pi / 2, "Y"))
		if i > 0:  # a flag pole on the bay line
			y = r0 * t
			p.box((0.45, 0.45, 15), (r0 + 0.7, y, z0 + 7.5), "gold2")
			fl = "banner" if (i + variant) % 2 else "blue"
			p.face([(r0 + 0.7, y - 0.3, z0 + 14.6), (r0 + 0.7, y - 0.3, z0 + 9.4), (r0 + 0.3, y - 8.5, z0 + 10.2), (r0 + 0.3, y - 8.5, z0 + 13.8)], fl)
	return p


def lane_detail():
	"""Flat inlays on and beside the lane band (nothing here is over 0.05 high): a start band, a sun medallion per lane every
	45 degrees, sand blown over the band's edges."""
	p = P("KingV3LaneInlay")
	for k in range(LANES):  # the start band: one textured quad per lane, bent to the ring
		r1, r2 = R_IN + k * LANE_W, R_IN + (k + 1) * LANE_W
		da = 2.5 / ((r1 + r2) / 2)
		p.face([pol(r1, START_A - da, 0.035), pol(r2, START_A - da, 0.035), pol(r2, START_A + da, 0.035), pol(r1, START_A + da, 0.035)], "startBand", [(0, 0), (1, 0), (1, 1), (0, 1)])
	for s in range(8):
		a0 = START_A + math.radians(45 * s + (9 if s == 0 else 0))
		for k in range(LANES):
			rm = c.lane_r(k + 1)
			da = 2.9 / rm
			p.face([pol(rm - 2.9, a0 - da, 0.04), pol(rm + 2.9, a0 - da, 0.04), pol(rm + 2.9, a0 + da, 0.04), pol(rm - 2.9, a0 + da, 0.04)], "medal", [(0, 0), (1, 0), (1, 1), (0, 1)])
	rng = random.Random(8)
	for k in range(70):  # sand drifts lying over both edges of the band: flat fans
		r, a = (R_IN + rng.uniform(-3, 3.5) if k % 2 else R_OUT + rng.uniform(-3.5, 3)), rng.uniform(0, math.tau)
		ln, wd, n = rng.uniform(7, 20), rng.uniform(1.6, 4.0), 7
		ctr = pol(r, a, 0.045)
		rim = [pol(r + wd * math.sin(q / n * math.tau) * rng.uniform(0.6, 1.0), a + (ln / r) * math.cos(q / n * math.tau) * rng.uniform(0.6, 1.0), 0.045) for q in range(n)]
		for q in range(n):
			p.face([ctr, rim[q], rim[(q + 1) % n]], "sandFlat")
	c.place(p, tag="floor")


def tower(p, xc, yc, w, dpt, h, banner=None):
	"""A square tower with a plinth, two tile bands, a gold cornice and stepped merlons; banner: the length of a cloth hung on
	the face toward the centre."""
	p.box((dpt, w, h), (xc, yc, h / 2), "masonry")
	for z in (h * 0.55, h - 16.0):
		p.box((dpt + 1.0, w + 1.0, 3.0), (xc, yc, z + 1.5), "blue2")
		c.uv_strip(p, xc - dpt / 2 - 0.54, yc - w / 2, yc + w / 2, z, z + 3.0, "frieze")
		p.box((dpt + 1.4, w + 1.4, 0.5), (xc, yc, z - 0.25), "gold")
		p.box((dpt + 1.4, w + 1.4, 0.5), (xc, yc, z + 3.25), "gold")
	p.box((dpt + 3, w + 3, 2.2), (xc, yc, h - 7.0), "sandHi")
	p.box((dpt + 1, w + 1, 6.0), (xc, yc, h - 3.0), "glazed")
	p.box((dpt + 3.4, w + 3.4, 1.2), (xc, yc, h + 0.6), "gold")
	n = max(2, int(w / 7.5))
	for k in range(n):
		c.merlon(p, (xc - dpt / 2 - 0.4, yc + (k - (n - 1) / 2) * w / n, h + 1.2), w / n * 0.8, 2.6, 7.0, "sandHi")
		c.merlon(p, (xc + dpt / 2 + 0.4, yc + (k - (n - 1) / 2) * w / n, h + 1.2), w / n * 0.8, 2.6, 7.0, "sandHi")
	if banner:
		nb, bw, x = 6, w * 0.3, xc - dpt / 2 - 0.7
		zt = h - 20.0
		p.beam((x, yc - bw - 1, zt), (x, yc + bw + 1, zt), 0.8, "gold")
		for j in range(nb):
			f0, f1 = j / nb, (j + 1) / nb
			xa, xb = x - 0.8 * math.sin(f0 * 4) * f0, x - 0.8 * math.sin(f1 * 4) * f1
			p.face([(xa, yc - bw, zt - banner * f0), (xa, yc + bw, zt - banner * f0), (xb, yc + bw, zt - banner * f1), (xb, yc - bw, zt - banner * f1)], "bannerTex", [(0, 1 - f0), (1, 1 - f0), (1, 1 - f1), (0, 1 - f1)])


def royal_tower():
	"""Over the royal box, placed at GATE_A + pi: two tall towers on the stands, a screen wall between them carrying a great
	gold sun disc with rays, a stepped crest and a long banner: the lap's second landmark, well above the wall line."""
	p = P("KingV3RoyalTower")
	x = R_WALL + 52.0
	for s in (-1, 1):
		tower(p, x, s * 33.0, 22.0, 26.0, 170.0)
		p.box((0.7, 0.7, 26), (x, s * 33.0, 183), "gold2")
		p.face([(x, s * 33.0 + 0.4, 196), (x, s * 33.0 + 0.4, 186), (x - 1, s * 33.0 + 17, 189.5)], "banner")
		c.fire_bowl(p, (x - 16.5, s * 33.0, 60.0), 1.6)
		p.box((5, 5, 60), (x - 16.5, s * 33.0, 30), "sand")
	p.box((10.0, 44.0, 132.0), (x + 4, 0, 66.0), "masonry")  # the screen wall
	p.box((10.6, 44.0, 26.0), (x + 4, 0, 96.0), "glazed")
	for k, wd in enumerate((44.0, 33.0, 22.0, 11.0)):  # the stepped crest
		p.box((10.0, wd, 7.0), (x + 4, 0, 135.5 + k * 7.0), "sandHi" if k % 2 == 0 else "sand")
		p.box((10.6, wd, 0.8), (x + 4, 0, 138.6 + k * 7.0), "gold")
	zc = 108.0
	mt = T((x - 1.4, 0, zc)) @ R(-math.pi / 2, "Y")
	p.cyl(15.0, 1.0, None, "gold", n=20, mtx=mt)
	p.cyl(11.5, 0.8, None, "goldHi", n=20, mtx=mt @ T((0, 0, 1.0)))
	p.cyl(5.0, 0.8, None, "blue", n=12, mtx=mt @ T((0, 0, 1.8)))
	for k in range(16):
		a = k / 16 * math.tau
		r2 = 21.0 if k % 2 == 0 else 18.0
		q = lambda r, aa: (x - 1.8, r * math.cos(aa), zc + r * math.sin(aa))
		p.face([q(15.2, a - 0.09), q(r2, a), q(15.2, a + 0.09)], "goldHi")
	nb, bw, xb0, zt, ln = 6, 7.5, x - 1.6, 84.0, 44.0
	p.beam((xb0, -bw - 1, zt), (xb0, bw + 1, zt), 0.9, "gold")
	for j in range(nb):
		f0, f1 = j / nb, (j + 1) / nb
		p.face([(xb0 - 0.6 * math.sin(f0 * 4) * f0, -bw, zt - ln * f0), (xb0 - 0.6 * math.sin(f0 * 4) * f0, bw, zt - ln * f0), (xb0 - 0.6 * math.sin(f1 * 4) * f1, bw, zt - ln * f1), (xb0 - 0.6 * math.sin(f1 * 4) * f1, -bw, zt - ln * f1)],
			"bannerTex", [(0, 1 - f0), (1, 1 - f0), (1, 1 - f1), (0, 1 - f1)])
	return p


def side_tower():
	"""Over each side door (east and west): one tower on the stands with a long banner and a fire bowl."""
	p = P("KingV3SideTower")
	tower(p, R_WALL + 40.0, 0, 30.0, 26.0, 138.0, banner=62.0)
	p.box((0.7, 0.7, 24), (R_WALL + 40.0, 0, 150), "gold2")
	p.face([(R_WALL + 40.0, 0.4, 162), (R_WALL + 40.0, 0.4, 152), (R_WALL + 39.0, 17, 155.5)], "banner")
	return p


def shade_gold():
	"""Three tones on the gold hill by how deep each face lies in the heap's folds: dark, occluded gold in the hollows (vertex
	colour in game)."""
	ob = next(o for n, o, _, _ in c.REG if n == "KingV2MoundGold")
	me = ob.data
	for nm in ("coinsMid", "coinsDark"):
		me.materials.append(c._mats[nm])
	rng = random.Random(2)
	for poly in me.polygons:
		ctr = poly.center
		r, a = math.hypot(ctr.x, ctr.y), math.atan2(ctr.y, ctr.x)
		lobes = 1 + 0.26 * math.sin(3 * a + 1.0) + 0.16 * math.sin(5 * a + 2.3) + 0.08 * math.sin(11 * a)
		v = lobes + rng.uniform(-0.1, 0.1) - 0.25 * max(0.0, -poly.normal.z + 0.75)
		poly.material_index = 2 if v < 0.78 else 1 if v < 0.98 else 0


class King3:
	"""The approved model (tools/blender/build_boss_king.py, saved by king_model_for_arena.py), Ea and the key hidden as in the
	approved arena draft, scaled to 44 studs, feet 12 over the mound. His scale and hover are the rule's; nothing is changed."""

	def __init__(self, z_top):
		assert os.path.exists(KING_BLEND), "run tools/blender/arena/king_model_for_arena.py first"
		self.feet = z_top + c.HOVER
		self.root = bpy.data.objects.new("KingStandIn", None)
		c.COLL.objects.link(self.root)
		with bpy.data.libraries.load(KING_BLEND, link=False) as (src, dst):
			dst.objects = list(src.objects)
		skip = {o for o in dst.objects if o.name.startswith(("Ea", "Key"))}
		skip |= {o for o in dst.objects if o.parent in skip}
		self.meshes = []
		for o in dst.objects:
			if o in skip:
				continue
			c.COLL.objects.link(o)
			if o.parent is None:
				o.parent = self.root
			if o.type == "MESH":
				self.meshes.append(o)
		for o in self.meshes:  # his soft gold glow: each material emits a little of its own colour
			for slot in o.material_slots:
				mt = slot.material
				if not mt or mt.get("_glow"):
					continue
				mt["_glow"] = 1
				b = next((n for n in mt.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
				lk = b and next((lk for lk in mt.node_tree.links if lk.to_socket == b.inputs["Base Color"]), None)
				if lk:
					mt.node_tree.links.new(lk.from_socket, b.inputs["Emission Color"])
					b.inputs["Emission Strength"].default_value = 0.4
		self.root.matrix_world = Matrix.Identity(4)
		bpy.context.view_layer.update()
		zs = [(o.matrix_world @ v.co).z for o in self.meshes for v in o.data.vertices]
		self.scale, self.z0 = c.KING_H / (max(zs) - min(zs)), min(zs)
		self.head = self.feet + c.KING_H
		self.tris = sum(len(pl.vertices) - 2 for o in self.meshes for pl in o.data.polygons)
		self.face(c.TH0)
		print(f"KING model: {self.tris} triangles shown, {c.KING_H:.0f} studs, feet {self.feet:.1f}, head {self.head:.1f}")

	def face(self, th):
		self.root.matrix_world = R(th + math.pi / 2) @ T((0, 0, self.feet - self.z0 * self.scale)) @ S(self.scale)
		bpy.context.view_layer.update()


def halo_object(king):
	"""His halo: a soft gold disc with a ring and rays, always turned to the camera, behind him (a billboard in game)."""
	me = bpy.data.meshes.new("KingHalo")
	s = 46.0
	me.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
	uv = me.uv_layers.new()
	for li, q in zip(me.polygons[0].loop_indices, [(0, 0), (1, 0), (1, 1), (0, 1)]):
		uv.data[li].uv = q
	me.materials.append(c._mats["halo"])
	ob = bpy.data.objects.new("KingHalo", me)
	ob.visible_shadow = False
	c.COLL.objects.link(ob)
	return ob


def aim_halo(halo, cam, king):
	ctr = Vector((0, 0, (king.feet + king.head) / 2 + 3.0))
	d = (ctr - cam.location).normalized()
	halo.matrix_world = T(ctr + d * 14.0) @ cam.matrix_world.to_quaternion().to_matrix().to_4x4()


def lights(scene, king):
	"""Pass 2's real lights. A2: the sun plus 3. B2: the moon plus at most MAX_LIGHTS_B; every other fire gets a baked pool."""
	n = 0

	def point(name, loc, col, watts, soft, shadow=False):
		nonlocal n
		lt = bpy.data.objects.new(name, bpy.data.lights.new(name, "POINT"))
		lt.location = loc
		lt.data.color, lt.data.energy, lt.data.shadow_soft_size, lt.data.use_shadow = col, watts, soft, shadow
		lt.data.shadow_maximum_resolution = 0.05
		scene.collection.objects.link(lt)
		n += 1

	mid = (king.feet + king.head) / 2
	for k in range(3):  # round him at chest height, so he is lit from every side of the lap
		point("KingLight", pol(26, c.TH0 + k * math.tau / 3, mid), (1.0, 0.86, 0.55), G["king_light"], 8)
	for s in (0, 1):
		point("MoundLight", pol(26, c.TH0 + s * math.pi, 62), (1.0, 0.70, 0.34), G["mound_light"], 10)
	if not G["pools"]:
		return n
	fires = sorted(c.FIRES, key=lambda f: (not f[2], -f[1]))  # shadow-casters first (the 4 inner braziers, 2 by the lions)
	real, baked = fires[: MAX_LIGHTS_B - n], fires[MAX_LIGHTS_B - n :]
	for pos, size, sh in real:
		point("FireLight", pos + Vector((0, 0, 1.0)), (1.0, 0.52, 0.2), 9000 * size * size, 1.5 * size, sh and pos.length < 120)
	p = P("KingV3LightPools")
	for pos, size, _ in baked:
		if size < 0.9:
			continue  # the arcade lamps: glow only
		r = pos.length
		a = math.atan2(pos.y, pos.x)
		with p.push(R(a)):
			if pos.z < 16:  # a pool on the floor under a standing brazier
				s = 17.0 * size
				p.face([(r - s, -s, 0.07), (r + s, -s, 0.07), (r + s, s, 0.07), (r - s, s, 0.07)], "pool", [(0, 0), (1, 0), (1, 1), (0, 1)])
			if r > R_WALL - 30 and pos.z < 16:  # and on the podium wall behind it
				p.face([(R_WALL - 1.45, -15, 0.2), (R_WALL - 1.45, 15, 0.2), (R_WALL - 1.45, 15, 26), (R_WALL - 1.45, -15, 26)], "pool", [(0, 0.5), (1, 0.5), (1, 1), (0, 1)])
	if p.f:
		for ob in c.place(p, tag="fx"):
			ob.visible_shadow = False
	print(f"LIGHTS real point lights {n} (limit {MAX_LIGHTS_B}), baked light pools for {sum(1 for f in baked if f[1] >= 0.9 and f[0].z < 16)} fires, glow-only flames and lamps {sum(1 for f in baked if f[1] < 0.9 or f[0].z >= 16)}")
	assert n <= MAX_LIGHTS_B
	return n


def main(rend):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	G.clear()
	G.update(RENDITIONS[rend])
	c.geo()
	c.PAL.update(G.get("pal", {}))
	c.PAL.update({"sandFlat": "#D9B684"})
	os.makedirs(c.OUT, exist_ok=True)
	scene = bpy.context.scene
	c.COLL = scene.collection
	for lst in (c.REG, c.FIRES, c.PLACED):
		lst.clear()
	c._mats.clear()
	c.tex_mat("masonry", c.tx_masonry(), 32, weather=0.16)
	c.tex_mat("pave", c.tx_pave(), 32, weather=0.12)
	c.tex_mat("laneA", tx_lane3(1, "#DCBC90"))
	c.tex_mat("laneB", tx_lane3(2, "#C9A476"))
	c.tex_mat("glazed", c.tx_glazed(), 16, rough=0.35)
	c.tex_mat("frieze", c.tx_frieze(), rough=0.35)
	c.tex_mat("meander", c.tx_meander(), rough=0.5)
	c.tex_mat("bannerTex", c.tx_banner(), rough=0.8)
	c.tex_mat("medal", tx_medal(), rough=0.5)
	c.tex_mat("startBand", tx_start(), rough=0.5)
	c.tex_mat("crowd", tx_crowd(), rough=0.9)
	c.tex_mat("coins", tx_coins3("KingV3Coins", "#9A5A0C", "#F2A616", "#FFD050", 8), 8, rough=0.3, metal=0.55, emit=0.16, weather=0.25)
	c.tex_mat("coinsMid", tx_coins3("KingV3CoinsMid", "#7A4408", "#D98A10", "#F2B438", 9), 8, rough=0.36, metal=0.5, emit=0.08, weather=0.25)
	c.tex_mat("coinsDark", tx_coins3("KingV3CoinsDark", "#4A2806", "#A8640C", "#CC8A20", 10), 8, rough=0.45, metal=0.45, emit=0.02, weather=0.25)
	c.glow_mat("flame", "#FF7A1E", G["fire"])
	c.glow_mat("flameCore", "#FFD860", G["fire"] * 1.8)
	c.glow_mat("ember", "#FF5A14", G["fire"] * 0.6)
	c.glow_mat("lampGlow", "#FFB040", G["lamp"])
	c.glow_mat("sparkle", "#FFF0B0", 5)
	glow_tex_mat("halo", radial_image("KingV3Halo", "#FFD470", ring=True, rays=24), G["halo"])
	glow_tex_mat("pool", radial_image("KingV3Pool", "#FF8A3A"), 1.5)

	c.floor()
	c.floor_wear()
	lane_detail()
	near = lambda a, ctr, half: abs((a - ctr + math.pi) % math.tau - math.pi) < half - 1e-6
	keep = [k for k in range(SEG) if not near((k + 0.5) * SEG_A, GATE_A, SEG_A)]
	for v in (0, 1):
		c.place(bay3(v), [(k + 0.5) * SEG_A for k in keep if k % 2 == v])
	c.place(c.gate(), [GATE_A])
	for p in c.statues():
		c.place(p, [GATE_A])
	c.place(c.royal_box(), [GATE_A + math.pi])
	c.place(royal_tower(), [GATE_A + math.pi])
	c.place(c.side_portal(), [0.0, math.pi])
	c.place(side_tower(), [0.0, math.pi])
	c.place(c.banner_set(), [GATE_A + s * math.radians(d) for d in (27, 63, 99, 135, 165) for s in (-1, 1)])
	c.place(c.stairway(), [GATE_A + math.radians(d) for d in (-18, 18)])
	c.place(c.awning(), [(k + 0.5) * SEG_A for k in keep if k % G["awn_step"] == 1 and not near((k + 0.5) * SEG_A, GATE_A + math.pi, 2 * SEG_A) and min(abs((k + 0.5) * SEG_A - x) for x in (0.0, math.pi, math.tau)) > SEG_A])
	c.place(c.pylon(), [math.radians(45 + 90 * k) for k in range(4)])
	c.inner_court()
	c.outer_court()
	c.backdrop()
	top, foot = c.mound()
	shade_gold()
	king = King3(top)
	runner_obs = c.runners()
	c.set_spot(king, runner_obs, c.TH0)
	bpy.context.view_layer.update()
	c.checks(top, foot)

	cam = c.setup(scene, king)
	for o in list(scene.collection.objects):  # pass 1's king and mound fill lights are replaced
		if o.type == "LIGHT" and o.name.startswith(("KingGlow", "MoundGlint", "FireLight")):
			bpy.data.objects.remove(o)
	n_lights = lights(scene, king)
	if G["pools"]:
		bpy.data.objects["Sun"].data.shadow_maximum_resolution = 0.25  # the moon: soft, coarse shadows are enough
		bpy.data.objects["Sun"].data.specular_factor = 0.12  # no white moon glare on the gold and the glazed inlays
	G["real_lights"] = n_lights
	c.report(rend)
	print(f"GEOMETRY stands top r {G['R_TOP']:.0f} z {G['Z_TOP']:.0f}, arcade top {G['ARC_TOP']:.0f}, gate towers {G['tower_h']:.0f}, royal towers 170, side towers 138, corner towers {G['tower_h'] + 50:.0f}; mound top {top:.1f}; king feet {king.feet:.1f}, head {king.head:.1f}; real point lights {n_lights} plus the sun or moon")
	halo = halo_object(king)
	overlay = c.plan_overlay()
	scene.render.image_settings.file_format = "JPEG"
	scene.render.image_settings.quality = 88
	bpy.context.preferences.filepaths.save_version = 0
	if "--save" in c.ARGV:
		bpy.ops.wm.save_as_mainfile(filepath=os.path.join(c.BUILD, f"king_arena_v3{rend.lower()}.blend"))
	want = [a for a in c.ARGV if not a.startswith("--")]
	shots = [(nm, pol(G["R_TOP"] - 30, math.radians(213), G["Z_TOP"] - 4), Vector((30, 46, 14)), fv, o, ln) if nm == "02_wide" else (nm, e, l, fv, o, ln) for nm, e, l, fv, o, ln in c.shots()]
	for name, eye, look, fov, ortho, lane in shots:
		if want and not any(w in name for w in want):
			continue
		c.set_spot(king, runner_obs, c.TH0 + (math.pi if "half_lap" in name else 0), lane)
		for o in overlay:
			o.hide_render = not ortho
		halo.hide_render = bool(ortho)
		if "dust_ob" in G:
			G["dust_ob"].hide_render = bool(ortho)
		cam.data.type = "ORTHO" if ortho else "PERSP"
		scene.compositing_node_group.nodes["Glare"].inputs["Strength"].default_value = 0 if ortho else 0.4
		if ortho:
			cam.data.ortho_scale = ortho
			cam.location, cam.rotation_euler = eye, (0, 0, 0)
		else:
			c.aim(cam, eye, look, fov)
			aim_halo(halo, cam, king)
			if "event_cam" in name:
				from bpy_extras.object_utils import world_to_camera_view

				ys = [world_to_camera_view(scene, cam, o.matrix_world @ v.co).y for o in king.meshes for v in o.data.vertices]
				print(f"PX {name}: king {(max(ys) - min(ys)) * c.RES[1]:.0f} px tall of {c.RES[1]}")
		scene.render.filepath = os.path.join(c.OUT, f"KingArenaV3{rend}_{name}.jpg")
		bpy.ops.render.render(write_still=True)
		print("SHOT", scene.render.filepath)
