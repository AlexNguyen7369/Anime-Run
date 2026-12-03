"""Sakura Dojo Hub: the six merchant stalls with their keepers, owner review renders (design doc 4.43 "Sakura Dojo Hub"
item 6, WORLD_REDESIGN_SPEC 4.5 "Stalls"; sizes proposed). Nothing here ships yet: no export, no upload.

  Left wing (front to back):  Index, Market, Shop  restyled to the Sakura Dojo look (keep the approved counter heights and
                                                   keeper spots of draft_merchants.py / Shared/PlazaMerchants)
  Right wing (front to back): Quests, Team, Items  new (Items opens the Market's Potions tab; Team keeps its "Team" prompt and
                                                   is built on the Team altar's sakura-emblem slab, design doc 4.45)

Every stall: about 22 wide x 14 deep, front -Y (faces the spawn), floor top at z 0 (game y 1), a blank flat sign board on
the stall (the game writes its text; the floating header is game UI, not here), thin neon trim on the roof edge only (no
wall screens). Glow faces go to Glow_<material> parts on export (piece_export.export_mesh). Moving parts are their own
meshes named Move_<what>; particle spots are empties named Fx_<what> (a note in their "fx" property); the renders draw a
stand-in for each. Keepers are our own roster rigs placed and posed exactly as draft_merchants.py does (imported, never
edited); they are not in the stall meshes.

Headless: blender -b --factory-startup -P tools/blender/hub/stalls/build_stalls.py -- W1|W2 [--tris] [shot-prefix ...]
  W1  golden hour: per stall hero 3/4, front, side, scale (5-stud capsule), turntable sheet; the six-stall lineup
  W2  World 2 "Rift Shrine" palette (dusk, roof trim in cyan): per stall hero 3/4 and the lineup
Writes assets/hub_pieces/stalls/<W1|W2>/*.jpg. pieces() returns [(key, M)] for piece_export.run("stalls", ...) later.
"""

import math
import os
import subprocess
import sys

sys.dont_write_bytecode = True
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PLAZA = os.path.join(HERE, "..", "..", "plaza")
sys.path.insert(0, PLAZA)

import draft_markets as dm  # noqa: E402
import draft_merchants as dr  # noqa: E402

bp, K = dm.bp, dm.K
OUT = os.path.join(bp.ROOT, "assets", "hub_pieces", "stalls")
R3 = dm.R3
TAU = math.tau

# --- Palette (one set, <= 64 body colours; reference colours from the common brief) -----------------------------------
PAL = {
	"wstone": "#D9B3A8", "wstone2": "#E6C6BC", "wstone3": "#BF978C", "sgold": "#F2B53A", "shrine": "#C8202A", "shrine2": "#9E1820",
	"roof": "#4A4650", "roof2": "#3A3640", "swood": "#8A5A2B", "swood2": "#6B4220", "dkwood": "#462A20", "cream": "#F3E3BC",
	"white": "#F2F0EA", "ink": "#25212B", "plum": "#6A35A6", "plum2": "#4E2580", "lilac": "#B48AE0", "awn_w": "#F7F2F5",
	"awn_p": "#8A4CC8", "awn_r": "#D8302A", "awn_y": "#FFC83A", "blue": "#2F6FE0", "sky": "#6FB4F2", "navy2": "#1F3F8A",
	"cork": "#C89A64", "scroll": "#F3E1B5", "green": "#2F9E5B", "ice": "#A8E6FF", "ice2": "#5CBFEA", "ice3": "#2E86C8",
	"shopw": "#3B3852", "shopw2": "#2B2940", "bust": "#D8DDE6", "bust2": "#AEB6C6", "petal": "#FFD6E6", "heart": "#FFE296",
	"slabtop": "#EC689C", "sk_pink": "#F7A8C8", "r_common": "#8E9AA8", "r_rare": "#3C8BE0", "r_epic": "#9A4BE0",
	"r_leg": "#F0B020", "r_myth": "#E8384F", "stone": "#CDBB9E", "stone2": "#BFAB8E",
	# render context only (never in a stall mesh)
	"bd_ground": "#D9D0D2", "bd_ground2": "#4E4868", "dummy": "#4C8FD0", "dummy2": "#2F5F92",
}
GLOW = {
	"trim_gold": ("#FFC24A", 2.2), "trim_pink": ("#FF7FB8", 2.2), "rim": ("#2EC8D0", 2.0), "lamp": ("#FFD460", 1.6),
	"ice_g": ("#7FE8FF", 1.8), "pot_v": ("#B05CFF", 1.6), "pot_p": ("#FF5FB0", 1.6), "pot_g": ("#46E08A", 1.5),
	"pot_b": ("#3CA0FF", 1.6), "pot_o": ("#FFA040", 1.6), "aura_w": ("#FFF0D0", 1.4), "aura_v": ("#9A63FF", 1.6),
	"aura_a": ("#FFB040", 1.5),
	"fx_pink": ("#FFB0D8", 3.0), "fx_ice": ("#B8F4FF", 3.0), "fx_gold": ("#FFE08A", 3.0),  # render stand-ins only
}
# World 2 "Rift Shrine" (design doc 4.47; Shared/PlazaLook WORLD2 Glow): the same meshes; the roof trim turns cyan
W2_GLOW = {"trim_gold": ("#3CE6FF", 2.4), "trim_pink": ("#7A9CFF", 2.4)}
RAR = ("r_common", "r_rare", "r_epic", "r_leg", "r_myth")
POTS = ("pot_v", "pot_p", "pot_g", "pot_b", "pot_o")

W, D = 22.0, 14.0  # footprint (proposed, WORLD_REDESIGN_SPEC 4.5)
COUNTER_TOP = 3.8  # draft_markets set B, approved: counter top over the floor
STEP_TOP = 1.5  # the step the keeper stands on (approved Shop and Market)


# --- Shared parts ------------------------------------------------------------------------------------------------------
def plinth(m, h=0.6):
	m.box((W, D, h), (0, 0, h / 2), "wstone")
	m.box((W + 0.08, D + 0.08, 0.12), (0, 0, h - 0.16), "sgold")
	m.box((W - 0.6, D - 0.6, 0.04), (0, 0, h + 0.02), "wstone2")


def step(m, x, y, base=0.6, top=STEP_TOP, w=4.4, d=2.0, mt="swood2"):
	m.box((w, d, top - base), (x, y + 0.3, (top + base) / 2), mt)


def roof_lip(cx, cy, z, w, d, lift, per=4, grow=0.06):
	"""The bottom edge of bp.M.roof's eave (its ring at t = 0, dropped by the lip), a little outside it."""
	pts = []
	hw, hd = w / 2 + grow, d / 2 + grow
	for side in range(4):
		for k in range(per):
			s = k / per
			x, y = ((-hw + 2 * hw * s, -hd), (hw, -hd + 2 * hd * s), (hw - 2 * hw * s, hd), (-hw, hd - 2 * hd * s))[side]
			corner = abs(s * 2 - 1) ** 2.5
			pts.append((cx + x, cy + y, z + corner * lift - 0.35 * (1 - corner) - 0.52))
	return pts


def neon(m, pts, mt, closed=True, w=0.16, keep=lambda a, b: True):
	n = len(pts)
	for i in range(n if closed else n - 1):
		a, b = pts[i], pts[(i + 1) % n]
		if keep(a, b):
			m.beam(a, b, w, mt, 3)


def tile_roof(m, cx, cy, z, w, d, h, mt, trim_mt, ridge=0.55, lift=1.1):
	"""bp.M.roof with the toned neon line under its eave on the front and both sides (not the back)."""
	m.roof(cx, cy, z, w, d, h, mt, ridge=ridge, lift=lift, trim="sgold", hip_rings=2)
	back = cy + d / 2
	neon(m, roof_lip(cx, cy, z, w, d, lift), trim_mt, keep=lambda a, b: not (a[1] > back - 0.01 and b[1] > back - 0.01))


def awning(m, x0, x1, yb, zb, yf, zf, n, ca, cb, trim_mt, drop=0.75):
	"""A striped cloth awning from (yb, zb) at the back down to (yf, zf) at the front, a scalloped valance, neon on its edge."""
	ym, zm = (yb + yf) / 2, (zb + zf) / 2 - 0.15
	for i in range(n):
		xa, xb = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
		mt = ca if i % 2 == 0 else cb
		m.strip([[(xa, yb, zb), (xb, yb, zb)], [(xa, ym, zm), (xb, ym, zm)], [(xa, yf, zf), (xb, yf, zf)]], mt)
		xm = (xa + xb) / 2
		flap = [(xa, yf, zf), (xb, yf, zf), (xb, yf, zf - drop), (xm, yf, zf - drop - 0.4), (xa, yf, zf - drop)]
		m.face(flap, mt)
		m.face(flap[::-1], mt)
	e = 0.1
	neon(m, [(x0 - e, yb, zb + e), (x0 - e, ym, zm + e), (x0 - e, yf - e, zf + e), (x1 + e, yf - e, zf + e), (x1 + e, ym, zm + e), (x1 + e, yb, zb + e)], trim_mt, closed=False, w=0.14)


def sign(m, x, y, z, w, h, face="ink"):
	"""The stall's flat sign: blank, the game writes the name on it."""
	m.board(x, y, z, w, h, face, "sgold")


def bottle(m, x, y, z, glow, s=1.0):
	m.cyl(0.3 * s, 0.75 * s, (x, y, z), glow, n=6)
	m.cyl(0.12 * s, 0.35 * s, (x, y, z + 0.75 * s), "ice", n=4)


def ellipse(m, c, a, b, ang, z, mt, n=8):
	cx, cy = c
	ca, sa = math.cos(ang), math.sin(ang)
	pts = []
	for k in range(n):
		t = k / n * TAU
		u, v = a * math.cos(t), b * math.sin(t)
		pts.append((cx + u * ca - v * sa, cy + u * sa + v * ca, z))
	m.face(pts, mt)


def emblem(m, c, z, r):
	"""The Team altar's five-petal sakura emblem (Shared/SpawnArea.SakuraAltar: petals r*0.9 x r*1.5 at r*0.85, a heart)."""
	for k in range(5):
		a = k * TAU / 5 + math.pi / 2
		p = (c[0] + math.cos(a) * r * 0.85, c[1] + math.sin(a) * r * 0.85)
		ellipse(m, p, r * 0.75, r * 0.45, a, z, "petal", 10)
	ellipse(m, c, r * 0.28, r * 0.28, 0, z + 0.02, "heart", 8)


def octagon_slab(m, w, d, c, h, mt):
	"""An elongated octagon slab, corners cut by c."""
	hw, hd = w / 2, d / 2
	ring = [(-hw + c, -hd), (hw - c, -hd), (hw, -hd + c), (hw, hd - c), (hw - c, hd), (-hw + c, hd), (-hw, hd - c), (-hw, -hd + c)]
	n = len(ring)
	for i in range(n):
		(xa, ya), (xb, yb) = ring[i], ring[(i + 1) % n]
		m.face([(xa, ya, h[0]), (xb, yb, h[0]), (xb, yb, h[1]), (xa, ya, h[1])], mt)
	m.face([(x, y, h[1]) for x, y in ring], mt)


def gable(m, cx, cy, z, w, d, h, material, trim, lift=0.9, ribs=10, segx=6, segt=3, end="plaster"):
	"""draft_markets K.gable's shape with every face wound outward on both slopes (its front slope, s = -1, was wound
	inward: in Roblox, one-sided, the tiles vanished from above and the dark underside showed through)."""
	def p(x, t, s, dz=0.0):
		e = (abs(x) / (w / 2)) ** 3
		return (cx + x, cy + s * d / 2 * t, z + h * (1 - t) ** 1.35 + lift * e * t * t + dz)
	xs = [-w / 2 + w * i / segx for i in range(segx + 1)]
	ts = [i / segt for i in range(segt + 1)]
	rib = "tile2" if material != "tile2" else "tile"
	for s in (-1, 1):
		out = (lambda q: q) if s > 0 else (lambda q: q[::-1])
		for i in range(segx):
			for j in range(segt):
				q = [p(xs[i], ts[j], s), p(xs[i + 1], ts[j], s), p(xs[i + 1], ts[j + 1], s), p(xs[i], ts[j + 1], s)]
				m.face(out(q), material)
				m.face(out([(a, b, c - 0.45) for a, b, c in q][::-1]), "dark")
			a, b = p(xs[i], 1, s), p(xs[i + 1], 1, s)
			m.face(out([a, b, (b[0], b[1], b[2] - 0.45), (a[0], a[1], a[2] - 0.45)]), trim)
		for sx in (-1, 1):  # close the slab's ends, so the tile layer and its underside make one solid
			for j in range(segt):
				a, b = p(sx * w / 2, ts[j], s), p(sx * w / 2, ts[j + 1], s)
				q = [a, b, (b[0], b[1], b[2] - 0.45), (a[0], a[1], a[2] - 0.45)]
				m.face(q if sx * s < 0 else q[::-1], trim)
		for k in range(ribs):
			x = -w / 2 + 0.7 + (w - 1.4) * k / (ribs - 1)
			for j in range(segt):
				a, b = p(x, ts[j], s, 0.02), p(x, ts[j + 1], s, 0.02)
				sh = lambda o, q_: (q_[0] + o, q_[1], q_[2])
				ta, tb = (a[0], a[1], a[2] + 0.24), (b[0], b[1], b[2] + 0.24)
				m.face(out([sh(-0.17, a), ta, tb, sh(-0.17, b)]), rib)
				m.face(out([ta, sh(0.17, a), sh(0.17, b), tb]), rib)
		for sx in (-1, 1):  # bargeboards
			for j in range(segt):
				m.beam(p(sx * w / 2, ts[j], s, 0.05), p(sx * w / 2, ts[j + 1], s, 0.05), 0.7, trim)
	for sx in (-1, 1):
		x = sx * (w / 2 - 1.3)
		pts = [p(x, t, -1, -0.4) for t in ts[::-1]] + [p(x, t, 1, -0.4) for t in ts[1:]]
		m.face(pts if sx > 0 else pts[::-1], end)
		m.box((0.4, 0.5, h * 0.7), (cx + x + sx * 0.1, cy, z + h * 0.45), "dark")
	m.box((w + 0.4, 1.0, 0.7), (cx, cy, z + h + 0.1), trim)
	for sx in (-1, 1):
		m.box((0.8, 1.3, 1.1), (cx + sx * (w / 2 + 0.1), cy, z + h + 0.2), trim)


def bust(m, x, y, z, base_mt):
	"""A generic display bust (no likeness): a round plinth in a slot colour, shoulders, neck and a plain egg head."""
	m.cyl(0.85, 0.35, (x, y, z), base_mt, n=8)
	m.cyl(0.7, 0.12, (x, y, z + 0.35), "sgold", n=8)
	m.taper((x, y, z + 0.47), (x, y, z + 1.15), 1.9, 1.3, "bust")
	m.cyl(0.28, 0.3, (x, y, z + 1.1), "bust2", n=6)
	m.lathe([(0, 0), (0.48, 0.12), (0.58, 0.5), (0.5, 0.88), (0, 1.08)], (x, y, z + 1.32), "bust", 8)


def crystal_cluster(m, base, lean, sizes):
	"""Ice-blue shards from one root: sizes [(dx, dy, radius, length, material, tilt)]."""
	bx, by, bz = base
	for dx, dy, r, ln, mt, tilt in sizes:
		d = Vector((lean * tilt + dx * 0.15, -0.12 + dy * 0.1, 1)).normalized()
		m.crystal((bx + dx, by + dy, bz), d, r, ln, mt, 5)


# --- The six stalls (local frame: x right as seen from the spawn, -Y the front, z up, floor top 0) ---------------------
def index_stall():
	"""Index (restyled): a red lacquer card house; framed card posters on both front piers, a lit card wall inside, a blue
	scalloped awning, dark tiled roof. Keeper at the left with the lectern under her left hand (approved spot)."""
	m = K("IndexStall")
	plinth(m)
	m.box((20.4, 0.6, 9.0), (0, 6.2, 5.1), "shrine")
	for s in (-1, 1):
		m.box((0.6, 9.4, 9.0), (s * 10.2, 1.8, 5.1), "shrine")
		m.box((4.6, 0.8, 9.0), (s * 8.3, -2.6, 5.1), "shrine")
		m.box((3.9, 0.2, 5.6), (s * 8.3, -3.05, 4.9), "sgold")
		m.box((3.5, 0.24, 5.2), (s * 8.3, -3.07, 4.9), "navy2")
		for i in (0, 1):
			for j in (0, 1):
				cx, cz = s * 8.3 - 0.8 + 1.6 * i, 3.65 + 2.5 * j
				m.box((1.35, 0.26, 2.15), (cx, -3.1, cz), "white")
				m.box((1.1, 0.3, 1.55), (cx, -3.13, cz + 0.17), RAR[(i + 2 * j + (2 if s > 0 else 0)) % 5])
		for x in (6.0, 10.6):
			m.box((0.8, 0.8, 9.4), (s * x, -3.0, 5.3), "dkwood")
		m.box((1.2, 1.2, 0.5), (s * 10.6, -3.0, 0.85), "sgold")
	for i in range(4):  # the card wall inside, rarity cards in white and gold borders
		for j in range(3):
			cx, cz = -4.8 + 3.2 * i, 2.7 + 2.4 * j
			m.box((2.5, 0.12, 2.0), (cx, 5.84, cz), "sgold" if (i + j) % 3 == 0 else "white")
			m.box((2.1, 0.16, 1.6), (cx, 5.82, cz), RAR[(i * 3 + j * 2) % 5])
	m.box((22.0, 1.0, 1.0), (0, -3.0, 9.9), "dkwood")
	awning(m, -10.9, 10.9, -2.5, 9.3, -5.0, 8.1, 11, "blue", "sky", "trim_gold", drop=0.6)
	tile_roof(m, 0, 1.6, 10.4, 23.4, 11.6, 3.3, "roof", "trim_gold")
	sign(m, 0, -4.35, 11.3, 9.0, 2.2, "navy2")
	for s in (-1, 1):  # sign braces back to the roof
		m.beam((s * 3.2, -4.1, 11.0), (s * 3.2, -2.6, 11.4), 0.3, "dkwood", 4)
	# keeper's dais and the lectern under her left hand (+x), the approved offset (draft_merchants Index)
	m.box((5.2, 3.6, 0.15), (-3.0, -1.9, 0.675), "swood2")
	m.cyl(0.85, 0.4, (-1.35, -3.65, 0.6), "dkwood", n=6)
	m.cyl(0.35, 1.75, (-1.35, -3.65, 1.0), "swood", n=6)
	m.box((2.0, 1.4, 0.22), (-1.35, -3.65, 2.8), "shrine", R3(18, "X"))
	for sx in (-1, 1):
		m.box((0.85, 1.0, 0.12), (-1.35 + sx * 0.44, -3.72, 2.97), "white", R3(18, "X"))
	# a low table of card fans on the right
	m.box((3.8, 1.8, 2.4), (3.6, -3.9, 1.8), "swood")
	m.box((4.2, 2.2, 0.3), (3.6, -3.9, 3.15), "sgold")
	for k, mt in enumerate(RAR):
		m.box((0.7, 0.08, 1.0), (2.4 + 0.6 * k, -3.9, 3.8), mt, R3(-20 + 10 * k, "Y") @ R3(-12, "X"))
	for s in (-1, 1):
		m.lantern((s * 9.6, -5.4, 7.7), 0.5, "shrine", "lamp")
	return m, [], [("Fx_CardGlint", (0, 5.4, 5.2), "slow gold glints drifting off the card wall")]


def market_stall():
	"""Market (restyled): purple and white striped awning over the counter, a plaster storehouse with a dark tiled roof
	behind, the approved aura goods (halos on stands, gems, a trail ribbon) on the counter, the aura ring behind the keeper."""
	m = K("MarketStall")
	plinth(m)
	m.box((19.0, 4.8, 8.6), (0, 4.4, 4.9), "cream")
	for x in (-9.5, -3.2, 3.2, 9.5):
		m.box((0.7, 0.7, 8.8), (x, 1.95, 5.0), "dkwood")
	m.box((19.4, 0.7, 0.5), (0, 1.95, 5.0), "dkwood")
	tile_roof(m, 0, 4.0, 9.4, 21.4, 6.8, 2.9, "roof", "trim_gold", ridge=0.6, lift=1.0)
	for s in (-1, 1):
		m.box((0.8, 0.8, 8.2), (s * 10.2, -6.3, 4.7), "dkwood")
		m.box((1.2, 1.2, 0.5), (s * 10.2, -6.3, 0.85), "sgold")
		m.beam((s * 10.2, -6.3, 8.6), (s * 9.5, 1.95, 9.4), 0.5, "dkwood", 4)
	awning(m, -10.9, 10.9, 1.6, 9.4, -7.0, 8.2, 11, "awn_p", "awn_w", "trim_gold")
	sign(m, 0, 0.3, 11.0, 12.0, 2.5, "plum2")
	# counter (approved height): purple cloth front, gold band
	cy = -4.2
	m.box((13.0, 2.0, 3.2), (0, cy, 2.2), "swood")
	m.box((13.6, 2.6, 0.4), (0, cy, 3.6), "swood2")
	m.box((12.4, 0.14, 2.2), (0, cy - 1.05, 2.3), "awn_p")
	m.box((12.4, 0.16, 0.3), (0, cy - 1.06, 1.3), "sgold")
	for x, r, glow in ((-5.0, 0.95, "aura_w"), (-3.1, 0.7, "aura_a"), (4.9, 0.95, "aura_v")):
		m.cyl(0.6, 0.3, (x, cy, 3.8), "ink", n=8)
		m.box((0.3, 0.4, 0.4), (x, cy, 4.2), "sgold")
		m.hoop(r, (x, cy, 4.35 + r), 0.2, glow, n=14)
	for x, glow in ((2.7, "aura_v"), (-2.2, "aura_a")):  # gem bowls, in front of the keeper's hands
		m.cyl(0.5, 0.35, (x, cy - 0.5, 3.8), "plum", n=8, r2=0.65)
		m.gem((x, cy - 0.5, 4.4), 0.34, 0.42, 0.28, glow, 6)
	m.box((0.2, 0.2, 3.0), (6.3, cy + 0.3, 5.3), "sgold")  # trail ribbon on its rail
	m.box((1.3, 0.2, 0.2), (5.8, cy + 0.3, 6.7), "sgold")
	rows = [[(5.3 + 0.3 * math.sin(t * TAU) - (0.4 - 0.32 * t), cy + 0.3, 6.6 - 2.6 * t), (5.3 + 0.3 * math.sin(t * TAU) + (0.4 - 0.32 * t), cy + 0.3, 6.6 - 2.6 * t)] for t in (k / 6 for k in range(7))]
	m.strip(rows, "aura_w", alt=None)
	# side display tables of gem goods outside the counter
	for s in (-1, 1):
		x = s * 8.6
		m.box((2.6, 2.2, 2.4), (x, -4.6, 1.8), "swood2")
		m.box((3.0, 2.6, 0.25), (x, -4.6, 3.1), "awn_p")
		for k, mt in enumerate(("aura_a", "aura_v", "aura_w") if s < 0 else ("aura_v", "pot_p", "aura_a")):
			m.gem((x - 0.8 + 0.8 * k, -4.7 + 0.2 * (k % 2), 3.55), 0.34, 0.4, 0.25, mt, 6)
	mv = K("Move_AuraRing")  # turns slowly behind the keeper (client, off under Reduced Motion)
	mv.hoop(3.1, (0, 1.4, 6.0), 0.45, "aura_v", n=24)
	mv.hoop(2.35, (0, 1.35, 6.0), 0.16, "aura_w", n=20)
	return m, [mv], [("Fx_AuraShimmer", (0, 1.2, 6.0), "soft violet sparkles drifting round the aura ring")]


def shop_stall():
	"""Shop (restyled): a dark shop house under a dark tiled roof, framed by ice-blue crystal clusters on both sides and the
	roof corners; caskets on the back ledges (approved), a crystal-trimmed counter, a floating gem over its right end."""
	m = K("ShopStall")
	plinth(m)
	m.box((15.6, 0.6, 8.6), (0, 6.2, 4.9), "shopw")
	for s in (-1, 1):
		m.box((0.6, 9.4, 8.6), (s * 7.5, 1.8, 4.9), "shopw")
		m.box((2.6, 0.8, 8.6), (s * 6.4, -2.6, 4.9), "shopw2")
		m.box((0.8, 0.8, 9.0), (s * 7.6, -3.0, 5.1), "dkwood")
		m.box((0.12, 0.1, 7.6), (s * 5.15, -3.05, 4.6), "ice_g")
	m.box((15.6, 1.0, 1.0), (0, -3.0, 9.6), "dkwood")
	tile_roof(m, 0, 1.6, 10.0, 18.0, 12.0, 3.4, "roof2", "trim_gold", lift=1.3)
	sign(m, 0, -4.6, 11.2, 9.0, 2.2, "navy2")
	for s in (-1, 1):
		m.beam((s * 3.2, -4.35, 10.9), (s * 3.2, -2.8, 11.3), 0.3, "dkwood", 4)
	# back ledges with caskets (approved goods)
	for x, z, mt in ((-4.4, 4.6, "r_epic"), (-2.3, 6.8, "r_leg"), (2.3, 6.8, "r_myth"), (4.4, 4.6, "r_rare")):
		m.box((2.4, 2.2, 0.35), (x, 4.9, z), "shopw2")
		m.chest((x, 4.6, z + 0.18), 1.8, mt, "sgold")
	# counter
	cy = -4.2
	m.box((10.0, 2.0, 3.2), (0, cy, 2.2), "shopw2")
	m.box((10.6, 2.6, 0.4), (0, cy, 3.6), "shrine")
	m.box((10.06, 2.06, 0.14), (0, cy, 2.9), "ice_g")
	for k in range(5):
		m.box((0.5, 0.2, 2.0), (-4 + 2 * k, cy - 1.02, 1.7), "roof")
	for x in (-3.6,):
		m.box((1.8, 1.4, 0.3), (x, cy, 3.95), "sgold")
		m.crystal((x, cy, 4.05), (0.1, 0, 1), 0.4, 1.8, "ice2")
		m.crystal((x - 0.5, cy + 0.1, 4.05), (-0.5, 0, 1), 0.28, 1.1, "ice")
		m.crystal((x + 0.5, cy - 0.1, 4.05), (0.6, -0.2, 1), 0.25, 1.0, "ice_g")
	m.box((1.8, 1.4, 0.3), (3.6, cy, 3.95), "sgold")  # the floating gem's stand
	m.cyl(0.4, 0.3, (3.6, cy, 4.1), "ice3", n=6)
	# crystal clusters framing the house (the reference's look)
	for s in (-1, 1):
		x = s * 9.0
		m.cyl(1.9, 0.5, (x, 0.5, 0.6), "roof2", n=6)
		crystal_cluster(m, (x, 0.5, 0.7), s, [
			(0, 0, 1.0, 12.5, "ice2", 0.05), (s * 0.7, -1.3, 0.75, 8.5, "ice", 0.2), (s * 0.5, 1.4, 0.8, 9.6, "ice_g", 0.12),
			(-s * 0.7, -0.6, 0.55, 6.2, "ice", -0.15), (s * 0.9, 0.3, 0.6, 6.8, "ice3", 0.3), (0.2, -2.6, 0.5, 4.4, "ice_g", 0.1),
		])
		crystal_cluster(m, (s * 8.9, -5.2, 0.6), s, [(0, 0, 0.55, 4.2, "ice2", 0.15), (s * 0.5, -0.4, 0.4, 2.6, "ice", 0.35), (-s * 0.4, 0.3, 0.35, 2.2, "ice_g", -0.1)])
		crystal_cluster(m, (s * 7.6, 6.6, 11.0), s, [(0, 0, 0.5, 3.4, "ice_g", 0.4), (s * 0.4, -0.4, 0.4, 2.4, "ice2", 0.8)])
	mv = K("Move_FloatGem")  # bobs and turns over its stand (client, off under Reduced Motion)
	mv.gem((3.6, cy, 5.4), 0.55, 0.9, 0.7, "ice_g", 6)
	return m, [mv], [("Fx_CrystalSparkle_L", (-9.3, 0.0, 8.0), "ice-blue sparkles off the left cluster"), ("Fx_CrystalSparkle_R", (9.3, 0.0, 8.0), "ice-blue sparkles off the right cluster")]


def quests_board():
	"""Quests (new): a gold-framed noticeboard under a small tiled gable roof with pinned quest scrolls; the keeper stands at a
	writing desk on its right. Its prompt (game) opens the Quests panel."""
	m = K("QuestsBoard")
	plinth(m)
	bx, by = -2.2, 1.0
	for s in (-1, 1):
		x = bx + s * 8.0
		m.box((1.0, 1.0, 10.0), (x, by, 5.6), "shrine")
		m.box((1.4, 1.4, 0.8), (x, by, 1.0), "ink")
		m.box((1.3, 1.3, 0.3), (x, by, 6.0), "sgold")
	m.box((15.0, 0.6, 6.4), (bx, by, 4.9), "cork")
	for dz, h in ((1.7, 0.5), (8.1, 0.5)):
		m.box((15.8, 0.9, h), (bx, by, dz), "sgold")
	for s in (-1, 1):
		m.box((0.5, 0.9, 6.9), (bx + s * 7.65, by, 4.9), "sgold")
	m.box((12.5, 0.5, 1.9), (bx, by - 0.2, 9.2), "sgold")  # the flat sign: a 12 x 1.5 plaque between board and eave (owner 2026-11-30)
	m.box((12.0, 0.6, 1.5), (bx, by - 0.2, 9.2), "ink")
	# pinned scrolls (no text: ticks and lines only)
	spots = [(-5.6, 6.1, -4), (-1.9, 6.3, 3), (1.8, 6.0, -2), (-5.0, 3.3, 3), (-1.4, 3.4, -3), (2.3, 3.2, 4)]
	for i, (x, z, rot) in enumerate(spots):
		x += bx + 2.2
		old = m.local
		m.local = Matrix.Translation((x, by - 0.35, z)) @ Matrix.Rotation(math.radians(rot), 4, "Y")
		m.box((2.4, 0.08, 2.3), (0, 0, 0), "scroll")
		for q in (-1, 1):
			m.beam((-1.35, -0.05, q * 1.2), (1.35, -0.05, q * 1.2), 0.32, "cream", 6)
		m.box((0.3, 0.2, 0.3), (0, -0.12, 1.05), "shrine" if i % 2 else "awn_p")
		for k in range(3):
			zz = 0.55 - 0.55 * k
			done = (i + k) % 3 != 2
			m.face([(-0.9, -0.06, zz - 0.14), (-0.6, -0.06, zz - 0.14), (-0.6, -0.06, zz + 0.14), (-0.9, -0.06, zz + 0.14)], "green" if done else "ink")
			m.face([(-0.4, -0.06, zz - 0.06), (0.9, -0.06, zz - 0.06), (0.9, -0.06, zz + 0.06), (-0.4, -0.06, zz + 0.06)], "ink")
		m.local = old
	gable(m, bx, by, 10.1, 19.0, 4.6, 2.3, "roof", "sgold", lift=0.8, ribs=7, segx=6, segt=3, end="shrine")
	ex = [-9.5 + 19.0 * i / 6 for i in range(7)]
	for s in (-1, 1):  # neon under both eaves
		pts = [(bx + x, by + s * (2.3 + 0.06), 10.1 + 0.8 * (abs(x) / 9.5) ** 3 - 0.52) for x in ex]
		neon(m, pts, "trim_gold", closed=False)
	# writing desk and keeper on the right
	dx, dy = 7.4, -4.0
	m.box((4.8, 2.0, 3.2), (dx, dy, 2.2), "swood")
	m.box((5.2, 2.4, 0.4), (dx, dy, 3.6), "swood2")
	m.box((4.4, 0.14, 0.3), (dx, dy - 1.05, 3.0), "sgold")
	for k in range(3):
		m.beam((dx - 1.2 + 0.2 * k, dy - 0.85, 3.95 + 0.3 * k), (dx + 0.6 + 0.2 * k, dy - 0.75, 3.95 + 0.3 * k), 0.3, "scroll", 6)
	m.cyl(0.25, 0.4, (dx + 1.6, dy - 0.4, 3.8), "ink", n=6)
	m.beam((dx + 1.6, dy - 0.4, 4.0), (dx + 1.9, dy - 0.2, 5.0), 0.1, "white", 4)
	bp.lantern_geo(m, -10.0, -5.2, 0.6, 0.62)
	return m, [], [("Fx_NewQuestGlint", (bx - 3.4, by - 0.6, 6.1), "a gold glint on the newest scroll")]


def team_stall():
	"""Team (new, design doc 4.45 look): a purple merchant stall on the Team altar's slab (dark wood, cyan edge light, pink
	top, the five-petal sakura emblem on its front apron); three generic display busts on slot-coloured plinths (gold,
	purple, green as Team Setup), no likeness; the keeper between them. Keeps the "Team" prompt (game)."""
	m = K("TeamStall")
	octagon_slab(m, W, D, 3.0, (0, 1.0), "dkwood")
	octagon_slab(m, W + 0.3, D + 0.3, 3.15, (0.72, 0.9), "rim")
	octagon_slab(m, W - 1.0, D - 1.0, 2.6, (0.99, 1.04), "slabtop")
	emblem(m, (0, -5.15), 1.06, 1.1)
	f = 1.04
	m.box((19.2, 0.6, 7.8), (0, 5.4, f + 3.9), "plum")
	for s in (-1, 1):
		m.box((0.6, 6.8, 7.8), (s * 9.3, 2.3, f + 3.9), "plum")
		m.box((0.8, 0.8, 8.0), (s * 9.6, -1.4, f + 4.0), "dkwood")
		m.box((1.1, 1.1, 0.4), (s * 9.6, -1.4, f + 0.2), "sgold")
	m.box((19.2, 0.7, 0.4), (0, 5.0, f + 2.6), "lilac")
	m.box((20.0, 0.9, 0.9), (0, -1.4, f + 7.6), "dkwood")
	tile_roof(m, 0, 2.0, f + 8.0, 21.6, 10.4, 3.1, "plum2", "trim_gold", lift=1.1)
	sign(m, 0, -3.65, f + 9.3, 9.0, 2.2, "plum2")
	for s in (-1, 1):
		m.beam((s * 3.2, -3.4, f + 9.0), (s * 3.2, -2.0, f + 9.4), 0.3, "dkwood", 4)
	cy = -2.3
	m.box((16.0, 2.0, 2.8 - 0.04), (0, cy, f + 1.36), "dkwood")
	m.box((16.6, 2.6, 0.4), (0, cy, 3.6), "plum2")
	m.box((15.4, 0.14, 1.9), (0, cy - 1.05, 2.05), "awn_p")
	m.box((15.4, 0.16, 0.25), (0, cy - 1.06, 1.25), "sgold")
	for x, mt in ((-6.2, "sgold"), (-1.2, "awn_p"), (6.4, "green")):
		bust(m, x, cy - 0.1, COUNTER_TOP, mt)
	for s in (-1, 1):
		m.lantern((s * 9.6, -1.4, f + 7.1), 0.5, "plum", "lamp")
	return m, [], [("Fx_PetalSwirl", (0, -5.15, 1.4), "a slow ring of sakura petals rising off the emblem")]


def items_stall():
	"""Items (new): a potion stall with a red and yellow striped awning, bottles on three back shelves and big potions on the
	counter, a gold chest at its left. Its prompt (game) opens the Market on the Potions tab."""
	m = K("ItemsStall")
	plinth(m)
	m.box((20.4, 0.6, 4.2), (0, 6.2, 2.7), "swood")
	m.box((20.4, 0.5, 4.2), (0, 6.25, 6.9), "cream")
	m.box((20.6, 0.7, 0.4), (0, 6.2, 4.8), "swood2")
	for s in (-1, 1):
		m.box((0.6, 5.4, 8.4), (s * 10.2, 3.8, 4.8), "swood")
		m.box((0.8, 0.8, 8.6), (s * 10.3, -6.3, 4.9), "swood2")
		for z in (2.0, 5.6):
			m.box((1.0, 1.0, 0.3), (s * 10.3, -6.3, z), "awn_r")
		m.box((1.2, 1.2, 0.5), (s * 10.3, -6.3, 0.85), "sgold")
		m.beam((s * 10.3, -6.3, 9.0), (s * 10.2, 5.9, 10.2), 0.45, "swood2", 4)
	for z in (3.0, 4.9, 6.8):  # shelves with bottles
		m.box((17.0, 1.4, 0.25), (0, 5.3, z), "swood2")
		for k in range(5):
			x = -6.8 + 3.4 * k + (0.6 if z == 4.9 else 0)
			bottle(m, x, 5.3, z + 0.125, POTS[(k + int(z)) % 5], 1.0 if k % 2 else 0.85)
	awning(m, -11.0, 11.0, 5.9, 10.2, -7.0, 9.0, 11, "awn_r", "awn_y", "trim_gold")
	sign(m, 0, 6.0, 11.7, 11.0, 2.6, "shrine2")
	for s in (-1, 1):
		m.box((0.4, 0.4, 1.6), (s * 4.0, 6.2, 9.8), "swood2")
	cy = -4.2
	m.box((14.0, 2.0, 3.2), (0, cy, 2.2), "swood")
	m.box((14.6, 2.6, 0.4), (0, cy, 3.6), "swood2")
	m.box((13.4, 0.14, 2.2), (0, cy - 1.05, 2.3), "awn_r")
	for z in (1.3, 3.2):
		m.box((13.4, 0.16, 0.25), (0, cy - 1.06, z), "sgold")
	for x, s, glow, kind in ((-5.0, 1.2, "pot_v", 0), (-2.7, 0.85, "pot_p", 2), (2.8, 0.85, "pot_g", 1), (5.1, 1.2, "pot_v", 0)):
		m.flask((x, cy - 0.1, COUNTER_TOP), s, glow, kind)
	m.chest((-8.6, -5.0, 0.6), 2.2, "awn_y", "pot_o")
	for s in (-1, 1):
		m.lantern((s * 9.0, -6.6, 8.4), 0.5, "awn_r", "lamp")
	return m, [], [("Fx_PotionBubbles", (-5.0, cy - 0.1, 5.4), "small rising bubbles over the big counter potions (one spot each end)")]


ORDER = ("Index", "Market", "Shop", "Quests", "Team", "Items")
BUILD = {"Index": index_stall, "Market": market_stall, "Shop": shop_stall, "Quests": quests_board, "Team": team_stall, "Items": items_stall}
KEYS = {"Index": "IndexBoard", "Market": "MarketStall", "Shop": "ShopStall", "Quests": "QuestsBoard", "Team": "TeamStall", "Items": "ItemsStall"}
SIGN_TEXT = {  # render context: where the game writes the name (sign board centre, size)
	"Index": ((0, -4.65, 11.3), 1.3), "Market": ((0, -0.02, 11.0), 1.6), "Shop": ((0, -4.9, 11.2), 1.4),
	"Quests": ((-2.2, 0.48, 9.2), 1.15), "Team": ((0, -3.95, 10.34), 1.4), "Items": ((0, 5.68, 11.7), 1.7),
}
# Keepers: stall -> (character, feet in the stall frame, yaw, limb pose as draft_merchants.CAST). Index, Market and Shop are
# the approved cast (Shared/PlazaMerchants); Items, Quests and Team are proposals (owner questions in the README).
KEEP = {
	"Index": ("fr_mage", (-3.0, -1.9, 0.75), 4, {"LeftArm": ("rest", 4, 3.17), "RightArm": (-8, 4, 0)}),
	"Market": ("ds_flame", (0, -2.1, STEP_TOP), 0, {"RightArm": ("rest", 16, 3.8), "LeftArm": ("rest", 16, 3.8)}),
	"Shop": ("sea_navigator", (0, -2.1, STEP_TOP), 0, {"RightArm": ("rest", 24, 3.8), "LeftArm": ("rest", 10, 3.8)}),
	"Quests": ("fr_hero", (7.4, -1.9, STEP_TOP), 0, {"RightArm": ("rest", 8, 3.8), "LeftArm": ("rest", 8, 3.8)}),
	"Team": ("sea_captain", (2.6, -0.2, STEP_TOP), 0, {"RightArm": ("rest", 4, 3.8), "LeftArm": ("rest", 4, 3.8)}),
	"Items": ("leaf_medic", (0, -2.1, STEP_TOP), 0, {"RightArm": ("rest", 2, 3.8), "LeftArm": ("rest", 2, 3.8)}),
}
STEPS = {"Market": 0.6, "Shop": 0.6, "Quests": 0.6, "Team": 1.04, "Items": 0.6}  # the floor each keeper's step stands on
SLOT = {"Index": -72.0, "Market": -47.0, "Shop": -22.0, "Quests": 22.0, "Team": 47.0, "Items": 72.0}  # lineup x


def make(name, matrix=None):
	m, moving, fx = BUILD[name]()
	if name in STEPS:
		x, y, _z = KEEP[name][1]
		step(m, x, y, STEPS[name], STEP_TOP, w=4.4 if name != "Team" else 3.6, d=2.0)
	for p in [m] + moving:
		p.matrix = matrix or Matrix.Identity(4)
	return m, moving, fx


def pieces():
	"""[(key, M)] for piece_export.run("stalls", ...): each body, its moving parts as their own keys."""
	out = []
	for name in ORDER:
		m, moving, _ = make(name)
		m.name = KEYS[name]
		out.append((KEYS[name], m))
		out += [(f"{KEYS[name]}_{mv.name}", mv) for mv in moving]
	return out


def tris(m):
	return sum(len(f) - 2 for f in m.f)


# --- Render ------------------------------------------------------------------------------------------------------------
def setup(key):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	for k in list(bp._mats):
		bp._mats.pop(k)
	bp.PAL.update(dm.PAL)
	bp.PAL.update(PAL)
	bp.GLOW.update(dm.GLOW)
	bp.GLOW.update(GLOW)
	if key == "W2":
		bp.GLOW.update(W2_GLOW)
	scene = bpy.context.scene
	for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
		try:
			scene.render.engine = eng
			break
		except TypeError:
			pass
	scene.eevee.taa_render_samples = int(os.environ.get("SAMPLES", "48"))
	scene.render.threads_mode = "FIXED"
	scene.render.threads = 6
	scene.render.resolution_x, scene.render.resolution_y = 1600, 900
	scene.render.image_settings.file_format = "JPEG"
	scene.render.image_settings.quality = 90
	scene.view_settings.view_transform = "Standard"
	world = bpy.data.worlds.new("Backdrop")
	world.use_nodes = True
	nt = world.node_tree
	bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
	tc, sep, ramp = nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeSeparateXYZ"), nt.nodes.new("ShaderNodeValToRGB")
	nt.links.new(tc.outputs["Generated"], sep.inputs[0])
	nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
	nt.links.new(ramp.outputs[0], bg.inputs["Color"])
	cr = ramp.color_ramp
	if key == "W2":  # dusk, peach low to violet (plaza_w2 variant B, toned for a studio backdrop)
		stops, strength = (("#E89A8A", 0.0), ("#8A6AA8", 0.35), ("#3A3466", 1.0)), 0.75
		sun_spec = ("#FFB08A", 2.6, 14, -35)
		fill = ("#8C9CFF", 0.8)
	else:  # light grey-pink studio, soft golden hour
		stops, strength = (("#F2E2E2", 0.0), ("#E9D6D8", 0.4), ("#D8C8D2", 1.0)), 0.9
		sun_spec = ("#FFD9A8", 2.8, 34, -38)
		fill = ("#DCE6FF", 0.5)
	cr.elements[0].position, cr.elements[0].color = stops[0][1], bp.rgb(stops[0][0])
	cr.elements[1].position, cr.elements[1].color = stops[-1][1], bp.rgb(stops[-1][0])
	cr.elements.new(stops[1][1]).color = bp.rgb(stops[1][0])
	bg.inputs["Strength"].default_value = strength
	scene.world = world
	col, energy, elev, az = sun_spec
	sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
	sun.data.energy, sun.data.color, sun.data.angle = energy, bp.rgb(col)[:3], math.radians(5)
	sun.rotation_euler = (math.radians(90 - elev), 0, math.radians(az))
	scene.collection.objects.link(sun)
	f = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "SUN"))
	f.data.energy, f.data.color = fill[1], bp.rgb(fill[0])[:3]
	f.data.use_shadow = False
	f.rotation_euler = (math.radians(60), 0, math.radians(150))
	scene.collection.objects.link(f)
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.sensor_fit = "VERTICAL"
	cam.data.clip_end = 3000
	scene.collection.objects.link(cam)
	scene.camera = cam
	g = K("Ctx_Ground")
	g.box((900, 600, 1), (0, 120, -0.5), "bd_ground2" if key == "W2" else "bd_ground")
	g.build(scene.collection)
	return scene, cam


def fx_standin(col, name, at, kind, base):
	"""Render stand-in for a particle spot: a few small glowing diamonds."""
	g = K("Ctx_" + name, base)
	mt = {"Shop": "fx_ice", "Index": "fx_gold", "Quests": "fx_gold"}.get(kind, "fx_pink")
	rnd = bp.rng
	for _ in range(9):
		p = (at[0] + rnd.uniform(-1.6, 1.6), at[1] + rnd.uniform(-0.8, 0.8), at[2] + rnd.uniform(-1.0, 2.2))
		g.gem(p, 0.13, 0.22, 0.22, mt, 4)
	g.build(col)


def place(scene, name, x):
	"""One stall with its keeper, moving parts, Fx locators and render context, in its own collection, at lineup x."""
	col = bpy.data.collections.new("Stall_" + name)
	scene.collection.children.link(col)
	base = Matrix.Translation((x, 0, 0))
	m, moving, fx = make(name, base)
	m.build(col)
	for mv in moving:
		mv.build(col)
	for fname, at, note in fx:
		e = bpy.data.objects.new(fname, None)
		e.empty_display_size = 0.6
		e.location = base @ Vector(at)
		e["fx"] = note
		col.objects.link(e)
		fx_standin(col, fname, at, name, base)
	(sx, sy, sz), size = SIGN_TEXT[name]
	bp.add_text(col, name.upper(), base @ Matrix.Translation((sx, sy - 0.04, sz)), size, "white", "Ctx_SignText_" + name)
	cid, at, yaw, pose = KEEP[name]
	local = Matrix.Translation(Vector(at)) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
	obs = dr.stand(col, f"Keeper_{name}_{cid}", cid, base @ local, dr.solve(cid, local, pose))
	bpy.context.view_layer.update()
	ktris, top = dr.collide(f"{name} {cid}", obs, m)
	return col, m, moving, ktris


def capsule(col, at):
	g = K("Ctx_ScaleCapsule")
	x, y = at
	g.cyl(0.9, 3.2, (x, y, 0.9), "dummy", n=12)
	g.lathe([(0.9, 0), (0.78, 0.45), (0.45, 0.78), (0, 0.9)], (x, y, 4.1), "dummy", 12)
	g.lathe([(0, -0.9), (0.45, -0.78), (0.78, -0.45), (0.9, 0)], (x, y, 0.9), "dummy2", 12)
	g.build(col)


def shoot(scene, cam, eye, look, path, fov, res=(1600, 900)):
	e, lk = Vector(eye), Vector(look)
	cam.location = e
	cam.rotation_euler = (lk - e).to_track_quat("-Z", "Y").to_euler()
	cam.data.angle_y = math.radians(fov)
	scene.render.resolution_x, scene.render.resolution_y = res
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)
	print("SHOT", os.path.relpath(path, bp.ROOT), flush=True)


def orbit(cx, az, dist, h, look_z=5.0):
	a = math.radians(az)  # 0: straight in front (-Y), positive: round to the viewer's right
	return (cx + math.sin(a) * dist, -math.cos(a) * dist, h), (cx, 0, look_z)


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	key = "W2" if "W2" in argv else "W1"
	want = [a for a in argv if a not in ("W1", "W2") and not a.startswith("--")]
	scene, cam = setup(key)
	dr.load([KEEP[n][0] for n in ORDER])
	cols, total = {}, 0
	pal = set()
	print(f"TRIS {key}: stall body (incl. glow), moving parts, keeper; size w x d x h studs")
	for name in ORDER:
		col, m, moving, ktris = place(scene, name, SLOT[name])
		cols[name] = col
		w, d, h, _top = dm.size(m)
		t = tris(m) + sum(tris(mv) for mv in moving)
		total += t
		pal |= {mt for mt in m.mats if mt not in bp.GLOW}
		for mv in moving:
			pal |= {mt for mt in mv.mats if mt not in bp.GLOW}
		glow = sorted({mt for p in [m] + moving for mt in p.mats if mt in bp.GLOW})
		print(f"  {KEYS[name]}: {t} tris ({tris(m)} body, {[(mv.name, tris(mv)) for mv in moving]}), {w:.1f} x {d:.1f} x {h:.1f}, glow {glow}, keeper {KEEP[name][0]} {ktris} tris")
	print(f"TOTAL {total} tris for six stalls (budget 14,000, proposed); body palette {len(pal)} colours: {sorted(pal)}")
	if "--tris" in argv:
		return
	out = os.path.join(OUT, key)
	os.makedirs(out, exist_ok=True)
	scol = bpy.data.collections.new("Scale")
	scene.collection.children.link(scol)

	def only(name):
		for n, c in cols.items():
			c.hide_render = name is not None and n != name
		scol.hide_render = True

	def ok(shot):
		return not want or any(shot.startswith(w_) for w_ in want)

	for name in ORDER:
		x = SLOT[name]
		only(name)
		if ok(name + "_1hero"):
			e, lk = orbit(x, -36, 36, 10.5, 5.2)
			shoot(scene, cam, e, lk, os.path.join(out, f"{name}_1hero.jpg"), 33)
		if key == "W2":
			continue
		if ok(name + "_2front"):
			shoot(scene, cam, (x, -36, 6.5), (x, 0, 6.0), os.path.join(out, f"{name}_2front.jpg"), 36)
		if ok(name + "_3side"):
			e, lk = orbit(x, 90, 34, 8, 5.5)
			shoot(scene, cam, e, lk, os.path.join(out, f"{name}_3side.jpg"), 36)
		if ok(name + "_4scale"):
			for o in list(scol.objects):
				bpy.data.objects.remove(o)
			capsule(scol, (x + 13.6, -5.0))
			scol.hide_render = False
			shoot(scene, cam, (x + 3.5, -44, 5.0), (x + 3.5, 0, 5.0), os.path.join(out, f"{name}_4scale.jpg"), 30)
			scol.hide_render = True
		if ok(name + "_5turntable"):
			tiles = []
			for i, az in enumerate((-45, 45, 135, 225)):
				e, lk = orbit(x, az, 36, 14, 5.0)
				p = os.path.join(out, f"_tt_{name}_{i}.jpg")
				shoot(scene, cam, e, lk, p, 40, (800, 450))
				tiles.append(p)
			args = ["ffmpeg", "-v", "error", "-y"] + sum((["-i", p] for p in tiles), []) + ["-filter_complex", "[0][1]hstack[a];[2][3]hstack[b];[a][b]vstack", "-q:v", "3", os.path.join(out, f"{name}_5turntable.jpg")]
			subprocess.run(args, check=True)
			for p in tiles:
				os.remove(p)
	if ok("lineup"):
		only(None)
		shoot(scene, cam, (0, -150, 20), (0, 0, 9.0), os.path.join(out, "lineup.jpg"), 37)


if __name__ == "__main__":
	main()
