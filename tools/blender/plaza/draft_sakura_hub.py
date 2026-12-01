"""Sakura Dojo Hub layout draft (design doc 4.43 "Sakura Dojo Hub", WORLD_REDESIGN_SPEC 4.5). A blockout, not art: simple
coloured primitives at the 4.5 positions (adjusted where they do not fit; every adjustment is listed in ADJUST and in the
report), Track 1's real road rebuilt from the game's track data, and the mountain ring as a terrain heightfield whose
outside obeys the 35-degree rule. Drafts only: nothing here is read by the game, exported or uploaded.

Draft 2 (owner 2026-11-30, "Fill the track loop"): the plateau grows to the left and behind into World 1's Track 1 loop,
pieces re-spaced to the owner's reference, dense dressing (sakura bushes, beds, rocks, banners, ridge torii, lily pads,
crystals), the World Portal terrace at +6, and a view from the reference's camera beside the reference.

Frame (WORLD_REDESIGN_SPEC 4.4): spawn (0, 0), facing F (-0.7328, 0.6805), right R (-0.6805, -0.7328), world (x, z) studs,
1 Blender unit = 1 stud (build_plaza.rb). A position is (angle from straight ahead, + to the right; distance from spawn).

Roads: tools/blender/world2/chain.py (a port of TrackBuilder.Layout and Main.server's chaining from CHAIN_ORIGIN
(-118, 1, 80)) pointed at src/shared/Tracks (World 1) or src/shared/Tracks/World2. Each centre-line segment is a box Width
wide plus TrackBuilder's 2-stud wall each side (WALL_THICKNESS 2, WALL_HEIGHT 5); "clearance to a road" is the plan
distance to the outer face of that wall.

Headless:  blender -b --factory-startup -P tools/blender/plaza/draft_sakura_hub.py -- --world 1|2 --out <dir> [--fast] [--check]
  --world 1: top plan, join view, 3 arrival frames, 8 Track 1 views, overview, reference view and comparison;
  --world 2: top plan, join view, overview. --check: numbers only. Each run writes <out>/report_w<n>.json and rewrites
  <out>/report.md from whichever exist. The reference picture for the comparison: env HUB_REF or REF below.
"""

import json
import math
import os
import random
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "world2"))
sys.dont_write_bytecode = True

import chain  # noqa: E402  (plain Python: the game's road chain)

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
TRACK_DIRS = {1: os.path.join(ROOT, "src", "shared", "Tracks"), 2: os.path.join(ROOT, "src", "shared", "Tracks", "World2")}
REF = "/tmp/claude-1000/-home-dev-Anime-Run/1dbeaf22-0de7-45a4-bcdc-4637a2b9bfe6/scratchpad/ref/sakura_dojo_hub.png"
_L = math.hypot(84, 78)
F = (-84 / _L, 78 / _L)  # spawn -> Race Start pad: the player's facing
R = (-F[1], F[0])  # the player's right
TOP, SPAWN_TOP = 1.0, 3.4  # floor top, spawn terrace top (SpawnArea)
GROUND = -1.0  # TerrainShape / TrackBuilder GROUND_TOP: the ground beside the roads
WALL = 2.0  # TrackBuilder WALL_THICKNESS: walls stand outside the road width
CLEAR = 2.0  # nothing of the hub within 2 studs of a road (design doc 4.43 item 9)
SLOPE_MAX, SLOPE_RISE = 35.0, 20.0  # WORLD_REDESIGN_SPEC 4.5: no visible face steeper than 35 deg over a 20-stud rise
OUT_SLOPE = 30.0  # the outside faces are built at this angle (approved "natural 30-degree hillside", owner 2026-11-30)
PAD = (-84.0, 78.0)
JOIN_BACK, JOIN_UP, JOIN_HEAD = 12.5, 5.0, 7.0  # SpawnArea.JOIN_CAMERA; Head 5.5 -> 7.0 (proposed, CAMERA_SPEC "Join") so the World Portal is whole
ROOT_H = 3.0  # SpawnArea.WALK_ROOT_HEIGHT: root over the floor; the race camera sits JOIN_UP over the runner's root
LANE_OFFSET = 10.0  # TrackBuilder.LANE_OFFSET: the runner runs 10 right of the centre line


def polar(beta, d):
	a = math.radians(beta)
	c, s = math.cos(a), math.sin(a)
	return (d * (c * F[0] + s * R[0]), d * (c * F[1] + s * R[1]))


def tf(t, o):
	"""World (x, z) of t studs ahead and o studs to the right of the spawn."""
	return (t * F[0] + o * R[0], t * F[1] + o * R[1])


def bearing(x, z):
	t, o = x * F[0] + z * F[1], x * R[0] + z * R[1]
	return math.degrees(math.atan2(o, t)), math.hypot(x, z)


def interp(knots, b):
	"""Periodic cosine interpolation of (degrees, value) knots, sorted, first at -180."""
	b = (b + 180) % 360 - 180
	ks = knots + [(knots[0][0] + 360, knots[0][1])]
	for (b0, v0), (b1, v1) in zip(ks, ks[1:]):
		if b0 <= b <= b1:
			u = (b - b0) / (b1 - b0)
			u = (1 - math.cos(math.pi * u)) / 2
			return v0 + (v1 - v0) * u
	return ks[-1][1]


# ---------------------------------------------------------------------------------------------------------------------------
# Roads
# ---------------------------------------------------------------------------------------------------------------------------
class Roads:
	"""Every centre-line segment of the first tracks as a box: Width + 2 walls wide, no end caps."""

	def __init__(self, world, tracks=3):
		chain.TRACKS = TRACK_DIRS[world]
		self.tracks = [t for t in chain.build() if t["Number"] <= tracks]
		a, b, half = [], [], []
		for t in self.tracks:
			w = np.array(t["Waypoints"])
			a.append(w[:-1][:, [0, 2]])
			b.append(w[1:][:, [0, 2]])
			half.append(np.full(len(w) - 1, t["Width"] / 2 + WALL))
		self.a, self.b = np.concatenate(a), np.concatenate(b)
		self.half = np.concatenate(half)
		self.d = self.b - self.a
		self.len = np.maximum(np.hypot(self.d[:, 0], self.d[:, 1]), 1e-9)
		self.u = self.d / self.len[:, None]

	def dist(self, pts, chunk=4096):
		"""Plan distance from world (x, z) points to the nearest road box (wall outer face); negative inside."""
		pts = np.asarray(pts, float).reshape(-1, 2)
		out = np.empty(len(pts))
		for i in range(0, len(pts), chunk):
			q = pts[i : i + chunk, None, :] - self.a[None]
			s = (q * self.u[None]).sum(2)
			p = np.abs(q[..., 0] * self.u[None, :, 1] - q[..., 1] * self.u[None, :, 0])
			ds = np.maximum(np.maximum(-s, s - self.len[None]), 0)
			dp = p - self.half[None]
			inside = (ds == 0) & (dp < 0)
			d = np.where(inside, dp, np.hypot(ds, np.maximum(dp, 0)))
			out[i : i + chunk] = d.min(1)
		return out


# ---------------------------------------------------------------------------------------------------------------------------
# Plateau outline, ridge and bank
# ---------------------------------------------------------------------------------------------------------------------------
# Draft 2 (owner 2026-11-30 "Fill the track loop"): the rim reaches out until it is BAND studs from a road, so the plateau
# fills World 1's Track 1 loop to the left and behind and keeps a band of hillside before each road; the right side and
# the Race Start gap keep the 2-stud cut. RIM_KNOTS caps it where no road is near (ahead-left, beyond the boss terrace).
RIM_KNOTS = [(-180, 260), (-135, 260), (-90, 260), (-60, 220), (-40, 165), (-20, 150), (0, 134), (20, 128), (60, 124), (100, 124), (135, 160), (160, 240)]
BAND_KNOTS = [(-180, 22), (-150, 24), (-120, 26), (-90, 28), (-60, 30), (-35, 30), (-14, 10), (0, 2), (100, 2), (116, 10), (135, 26), (160, 26)]
RIM_KNOTS_DRAFT1 = [(-180, 176), (-165, 166), (-150, 148), (-135, 140), (-120, 140), (-105, 142), (-90, 145), (-75, 140), (-60, 134), (-40, 124), (-20, 128), (0, 134), (20, 128), (60, 124), (100, 124), (135, 132), (160, 160)]
# Desired ridge height over the floor top. The outside cap (road distance x tan OUT_SLOPE) lowers it wherever a road is
# too close for the full height (approved: lower hills near the roads, taller where room is left).
RIDGE_KNOTS = [(-180, 30), (-160, 32), (-140, 34), (-120, 36), (-100, 38), (-80, 40), (-62, 46), (-50, 48), (-40, 30), (-30, 48), (-20, 40), (-9, 14), (0, 0), (12, 0), (22, 5), (100, 6), (118, 16), (140, 24), (160, 28)]
GAP = (-7.0, 11.0)  # the Race Start gap in the railing and the ring (angles)
INNER_W = 7.0  # the inner stepped cliff band, rim to crest (studs)
INNER_STEPS = 3
BANK_H = 5.0  # the mossy bank on the right (4.5: no taller than 6 over the floor)


class Plateau:
	def __init__(self, roads):
		self.roads = roads
		self.betas = np.arange(-180, 180, 1.0)
		self.rim_arr = np.array([self._march(roads, b, interp(RIM_KNOTS, b), max(CLEAR, interp(BAND_KNOTS, b))) for b in self.betas])
		old = np.array([self._march(roads, b, interp(RIM_KNOTS_DRAFT1, b), CLEAR) for b in self.betas])
		area = lambda r: 0.5 * float((r**2).sum()) * math.radians(1.0)
		self.area, self.area_draft1 = area(self.rim_arr), area(old)
		# the mossy bank: where the rim is within 12 studs of a road, fading out by 20
		dr = roads.dist(np.array([polar(b, r) for b, r in zip(self.betas, self.rim_arr)]))
		self.rim_road = dr
		self.bank_arr = np.clip((20 - dr) / 8, 0, 1)
		gap = (self.betas > GAP[0]) & (self.betas < GAP[1])
		self.bank_arr[gap] = 0

	@staticmethod
	def _march(roads, b, r, band):
		"""Out along bearing b to r at most; stop band studs from a road (0.25-stud steps)."""
		rs = np.arange(40, r + 0.01, 0.25)
		d = roads.dist(np.array([polar(b, x) for x in rs]))
		bad = np.nonzero(d < band)[0]
		return rs[bad[0] - 1] if len(bad) else r

	def _lookup(self, arr, b):
		b = (b + 180) % 360 - 180
		i = (b + 180) % 360
		i0 = int(math.floor(i))
		f = i - i0
		return arr[i0 % 360] * (1 - f) + arr[(i0 + 1) % 360] * f

	def rim(self, b):
		return self._lookup(self.rim_arr, b)

	def bank(self, b):
		return self._lookup(self.bank_arr, b)

	def lane_inset(self, b):
		return 6.0 + 4.0 * self.bank(b)  # 5 inside the railing; the railing sits on the bank's crest where there is one

	def inside(self, x, z, margin=0.0):
		b, r = bearing(x, z)
		return r <= self.rim(b) - margin


# ---------------------------------------------------------------------------------------------------------------------------
# Pieces (WORLD_REDESIGN_SPEC 4.5 starting values -> draft values). w: width across the line of sight, d: depth along it.
# ---------------------------------------------------------------------------------------------------------------------------
def P(key, label, side, spec, pos, w, d, shape="rect", note=""):
	return {"key": key, "label": label, "side": side, "spec": spec, "pos": pos, "w": w, "d": d, "shape": shape, "note": note}


SENSEI_TO = (90.0, 29.0)  # (t ahead, o right)
BEST_TO = (88.0, -33.0)
STALL_W, STALL_D = 26, 16  # about 0.08 of the plateau's width each (owner's reference)
TERRACE_TOP = {"boss": 8.0, "world": 6.0}  # the World Portal terrace lowered to 6 (owner 2026-11-30)
WP_PORTAL_BACK = 0.0  # the portal stands on the terrace centre (its 29.6-deep body fills the 30-deep terrace)
WP_YAW = -10.0  # the World Portal and its terrace turn this many degrees off "facing the spawn" (L7 search)
# The approved World Portal mesh (Shared/PlazaPieceAssets WorldGate Body) and its tidal3 motion rings
# (tools/blender/portals/motion/world_portal_tidal3.json): portal-local x right, y back, z up from the gate base.
WP_BODY = (35.544, 36.5, 29.6)
WP_RINGS = (((0, 0, 26.0), (0.22, -0.16, 0.96), 20.3 + 1.4), ((0, 0, 29.5), (-0.26, -0.22, 0.94), 21.0 * 1.06 + 1.4), ((0, -7.8, 13.0), (0, -1, 0), 16.4 + 1.2))
PIECES = [
	P("race", "Race Start gate", "ahead", "0 / 115, about 58 wide", polar(0, 100), 46, 12, note="two-tier pagoda; gyro portal in the opening"),
	P("pad", "Start pad", "ahead", "(-84, 78) unchanged", PAD, 16, 16, note="unchanged; its link to Track 1 is exempt from clearance"),
	P("carpet", "Red carpet", "ahead", "0 / 27 to 107, 14 wide", polar(0, 60.5), 14, 67, note="27 to 94 (the gate's front)"),
	P("isl_l", "Sakura island L", "ahead-left", "-18 / 55, r 12", tf(33, -19), 18, 18, "circle"),
	P("isl_r", "Sakura island R", "ahead-right", "+18 / 55, r 12", tf(33, 19), 18, 18, "circle"),
	P("sensei", "Sensei", "ahead-right", "(-80.0, 57.9) as today", tf(*SENSEI_TO), 9, 9, "circle"),
	P("best", "Best Roll pedestal", "ahead-left", "about -8 / 99", tf(*BEST_TO), 18, 18, "circle"),
	P("boss", "Boss Gate terrace", "ahead-left", "-40 / 95, 40 x 30, top +8", polar(-40, 112), 40, 30, note="stairs toward the spawn"),
	P("world", "World Portal terrace", "ahead-right", "+40 / 75, 34 x 26, top +8", polar(26, 72), 38, 30, note="top +6, 38 x 30 (L6); portal on its centre, both turned -10"),
	P("boards", "Leaderboards", "left", "-62 / 85, 3 boards 14 wide", polar(-63, 128), 47, 8),
	P("peds", "Gamepass pedestals", "right", "+62 / 75, 3 octagons 7 across, 4 apart", polar(79, 66), 29, 11),
	P("index", "Index", "left", "-85 / 90, 22 wide", polar(-80, 100), STALL_W, STALL_D),
	P("market", "Market", "left", "-105 / 95, 22 wide", polar(-98, 142), STALL_W, STALL_D),
	P("shop", "Shop", "left", "-125 / 95, 22 wide", polar(-117, 142), STALL_W, STALL_D),
	P("quests", "Quests board", "right", "+85 / 80, 22 wide", polar(97, 80), 22, 10),
	P("team", "Team stall", "right", "+105 / 85, 22 wide", polar(117, 94), STALL_W, STALL_D),
	P("items", "Items stall", "right", "+125 / 90, 22 wide", polar(135, 112), STALL_W, STALL_D),
	P("court", "Summon altar court", "behind", "180 / 120, about 90 across, sunken 4", polar(180, 128), 112, 112, "circle", "disc 104 + base ring 4; stairs 50 wide"),
]
PIECE = {p["key"]: p for p in PIECES}
PIECE["world"]["yaw"] = WP_YAW
COURT_R = 52.0
COURT_Y = TOP - 4.0
ADJUST = {
	"race": "Moved 15 toward the spawn (t 100) and narrowed 58 -> 46 (approved as drafted, owner 2026-11-30). At the pad a piece may reach at most 9 studs right of the axis before Track 1's wall. The pad stays at (-84, 78) right behind the opening.",
	"carpet": "Ends at the gate's front (t 94) instead of 107, because the gate moved.",
	"isl_l": "-18 / 55, r 12 -> 33 ahead, 19 left (-30 / 38), r 9: at +-18 a radius-12 island overlaps the carpet and its lanterns; the L6 World Portal terrace takes the space at 50 ahead.",
	"isl_r": "+18 / 55, r 12 -> 33 ahead, 19 right (+30 / 38), r 9, 4.0 studs from the World Portal stairs (knock-on of L6/L7); the left one mirrors it. Both trees are small (10 tall): the right one stands in the join view's line to the World Portal and at full size hid 25% of it.",
	"sensei": "(-80.0, 57.9) -> 90 ahead, 29 right, flanking the gate's right end (approved).",
	"best": "About -8 / 99 -> 88 ahead, 33 left, flanking the gate's left end (approved).",
	"world": "+40 / 75, 34 x 26, +8 -> +26 / 72, 38 x 30, top +6 (L6), portal on the terrace centre, terrace and portal turned 10 degrees off facing the spawn (L7 search, 2026-12-01). The footprint is the real portal: the 35.5 x 36.5 x 29.6 body box (PlazaPieceAssets WorldGate) and the tidal3 slab, crystal and leaf rings (radius 20.3, 21 x 1.06, 16.4, piece size added, both handednesses): 3.5 studs from the roads of both worlds, 1+ inside the rim. Whole in the join view needs JOIN_CAMERA Head 7.0 (was 5.5, proposed): no spot on the right keeps road clearance, the plateau and the neighbours clear AND is whole at Head 5.5 (best: 99%, the top edge clips).",
	"boss": "-40 / 95 -> -40 / 112: the bigger plateau lets it stand at the upper-left corner as in the reference; saddle behind it, peaks either side (approved).",
	"boards": "-62 / 85 -> -63 / 128: upper left, under the Boss Gate as in the reference.",
	"peds": "+62 / 75 -> +79 / 66: at +62 / 75 the row overlaps the World Portal terrace; facing the spawn, no bud, no figure. The right side cannot grow.",
	"index": "-85 / 90 -> -80 / 100, 26 wide: the inner left stall, as in the reference.",
	"market": "-105 / 95 -> -98 / 142, 26 wide: the outer ring at about 9 o'clock.",
	"shop": "-125 / 95 -> -117 / 142, 26 wide: the outer ring at about 8 o'clock.",
	"quests": "+85 / 80 -> +97 / 80: clears the pedestal row (the right side is fixed by Track 1).",
	"team": "+105 / 85 -> +117 / 94, 26 wide.",
	"items": "+125 / 90 -> +135 / 112, 26 wide; toward the south-west corner of the loop.",
	"court": "180 / 120, 90 across -> 180 / 128, 104 across + ring (about 0.34 of the plateau's width; reference 0.35-0.40), stairs 36 -> 50 wide.",
}


def front(p):
	"""Unit (x, z) a piece's front points along: toward the spawn, turned by its "yaw" degrees (if any)."""
	x, z = p["pos"]
	n = math.hypot(x, z)
	fs = (-x / n, -z / n)
	a = math.radians(p.get("yaw", 0.0))
	return (fs[0] * math.cos(a) - fs[1] * math.sin(a), fs[0] * math.sin(a) + fs[1] * math.cos(a))


def wp_extent(p):
	"""World (x, y, z) points of the World Portal's full extent: the body box corners and the tidal3 rings (sampled, both
	handednesses, piece half-size and bob added), standing on the terrace top."""
	pts = [(x, y, z) for x in (-WP_BODY[0] / 2, WP_BODY[0] / 2) for y in (-WP_BODY[2] / 2, WP_BODY[2] / 2) for z in (0, WP_BODY[1])]
	for c, n, rr in WP_RINGS:
		n = np.array(n, float) / np.linalg.norm(n)
		a = np.cross(n, [0, 1, 0] if abs(n[1]) < 0.9 else [1, 0, 0])
		a /= np.linalg.norm(a)
		b = np.cross(n, a)
		for k in range(72):
			t = k / 72 * math.tau
			q = np.array(c) + rr * (math.cos(t) * a + math.sin(t) * b)
			if c[1] != -7.8 or q[2] > 5:  # the leaves only on their upper arch
				pts.append(tuple(q))
	pts += [(-x, y, z) for x, y, z in pts]
	fr = front(p)
	lat, back = (fr[1], -fr[0]), (-fr[0], -fr[1])
	cx, cz = p["pos"]
	return [(cx + lat[0] * x + back[0] * y, TOP + TERRACE_TOP["world"] + z, cz + lat[1] * x + back[1] * y) for x, y, z in pts]


def piece_poly(p):
	"""Footprint polygon (world x, z) of a piece facing the spawn (turned by its yaw)."""
	x, z = p["pos"]
	if p["shape"] == "circle":
		r = p["w"] / 2
		return [(x + r * math.cos(k / 24 * math.tau), z + r * math.sin(k / 24 * math.tau)) for k in range(24)]
	f = front(p)  # toward the spawn, turned by the piece's yaw
	lat = (f[1], -f[0])
	hw, hd = p["w"] / 2, p["d"] / 2
	if p["key"] in ("boss", "world"):  # stairs in front
		sw = 20 if p["key"] == "boss" else 14
		sd = TERRACE_TOP[p["key"]]
		pts = [(-hw, hd), (hw, hd), (hw, -hd), (sw / 2, -hd), (sw / 2, -hd - sd), (-sw / 2, -hd - sd), (-sw / 2, -hd)]
		return [(x + lat[0] * a + f[0] * -b, z + lat[1] * a + f[1] * -b) for a, b in pts]
	return [(x + lat[0] * a - f[0] * b, z + lat[1] * a - f[1] * b) for a in (-hw, hw) for b in ((-hd, hd) if a < 0 else (hd, -hd))]


def _seg_dist(p, a, b):
	ax, az = b[0] - a[0], b[1] - a[1]
	L = ax * ax + az * az
	t = 0 if L == 0 else max(0, min(1, ((p[0] - a[0]) * ax + (p[1] - a[1]) * az) / L))
	return math.hypot(p[0] - a[0] - t * ax, p[1] - a[1] - t * az)


def _inside(p, poly):
	c = False
	for i in range(len(poly)):
		a, b = poly[i], poly[i - 1]
		if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]:
			c = not c
	return c


def poly_gap(P1, P2):
	if any(_inside(p, P2) for p in P1) or any(_inside(p, P1) for p in P2):
		return -1.0
	d = min(_seg_dist(p, P2[i], P2[i - 1]) for p in P1 for i in range(len(P2)))
	return min(d, min(_seg_dist(p, P1[i], P1[i - 1]) for p in P2 for i in range(len(P1))))


# ---------------------------------------------------------------------------------------------------------------------------
# Terrain heightfield
# ---------------------------------------------------------------------------------------------------------------------------
GRID = 2.0
XR, ZR = (-170.0, 260.0), (-250.0, 260.0)


def smin(a, b, k):
	h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
	return b * (1 - h) + a * h - k * h * (1 - h)


def fbm(x, z, seed, scale, octaves=3):
	rng = np.random.default_rng(seed)
	out = np.zeros_like(x)
	amp, tot = 1.0, 0.0
	for o in range(octaves):
		f = (2**o) / scale
		ph = rng.uniform(0, math.tau, 4)
		ang = rng.uniform(0, math.pi, 2)
		u1 = x * math.cos(ang[0]) + z * math.sin(ang[0])
		u2 = x * math.cos(ang[1]) + z * math.sin(ang[1])
		out += amp * (np.sin(u1 * f * math.tau + ph[0]) * np.cos(u2 * f * math.tau * 0.9 + ph[1]))
		tot += amp
		amp *= 0.5
	return out / tot


class Terrain:
	def __init__(self, plateau, roads_all):
		self.pl = plateau
		xs = np.arange(XR[0], XR[1] + 0.01, GRID)
		zs = np.arange(ZR[0], ZR[1] + 0.01, GRID)
		X, Z = np.meshgrid(xs, zs)
		self.xs, self.zs, self.X, self.Z = xs, zs, X, Z
		t, o = X * F[0] + Z * F[1], X * R[0] + Z * R[1]
		B = np.degrees(np.arctan2(o, t))
		Rr = np.hypot(X, Z)
		rim = np.interp((B + 180) % 360 - 180, plateau.betas, plateau.rim_arr, period=360)
		ridge = np.array([interp(RIDGE_KNOTS, b) for b in np.arange(-180, 180, 1.0)])
		H = np.interp((B + 180) % 360 - 180, np.arange(-180, 180, 1.0), ridge, period=360)
		H = H * (1 + 0.12 * fbm(X, Z, 11, 140))  # peaks and saddles along the ring
		u = Rr - rim
		self.u, self.B, self.rim = u, B, rim
		s = np.clip(u / INNER_W, 0, 1)
		i = np.minimum(np.floor(s * INNER_STEPS), INNER_STEPS - 1)
		f = np.clip((s * INNER_STEPS - i) / 0.45, 0, 1)
		g = (i + f * f * (3 - 2 * f)) / INNER_STEPS
		g = np.where(s >= 1, 1.0, g)
		inner = TOP + H * g
		k = math.tan(math.radians(OUT_SLOPE - 2))
		outer = TOP + H - k * np.maximum(u - INNER_W, 0)
		desired = np.minimum(inner, outer)
		d = roads_all.dist(np.stack([X.ravel(), Z.ravel()], 1)).reshape(X.shape)
		self.road_d = d
		cap = GROUND + math.tan(math.radians(OUT_SLOPE)) * np.maximum(d - CLEAR - 1.0, 0)
		y = smin(desired, cap, 3.0)
		y += 1.0 * fbm(X, Z, 5, 46) * np.clip((d - CLEAR - 6) / 12, 0, 1) * np.clip((u - 2) / 6, 0, 1)
		y = np.maximum(y, GROUND)
		y = np.where(d < CLEAR, GROUND, y)
		# slope clamp on every face that does not fall toward the hub (outside and sideways): no cell stands more than
		# tan(OUT_SLOPE) x distance above a neighbour that is not further in. The inner cliffs (falling toward the hub) keep.
		kk = math.tan(math.radians(OUT_SLOPE))
		out_m = u > 0.5
		for _ in range(90):
			prev = y
			for di in (-1, 0, 1):
				for dj in (-1, 0, 1):
					if di == 0 and dj == 0:
						continue
					dd = GRID * math.hypot(di, dj)
					yn = np.roll(np.roll(y, di, 0), dj, 1)
					un = np.roll(np.roll(u, di, 0), dj, 1)
					m = out_m & (un > u - 0.7 * dd) & (un > 0.5)
					y = np.where(m, np.minimum(y, yn + kk * dd), y)
			if np.array_equal(prev, y):
				break
		y = np.where(u < 0, TOP - 0.3, y)  # under the floor
		self.Y = y
		self.patch = fbm(X, Z, 23, 60)

	def sample(self, x, z):
		fx = (x - XR[0]) / GRID
		fz = (z - ZR[0]) / GRID
		i, j = int(math.floor(fz)), int(math.floor(fx))
		i = max(0, min(len(self.zs) - 2, i))
		j = max(0, min(len(self.xs) - 2, j))
		a, b = fz - i, fx - j
		Y = self.Y
		return Y[i, j] * (1 - a) * (1 - b) + Y[i, j + 1] * (1 - a) * b + Y[i + 1, j] * a * (1 - b) + Y[i + 1, j + 1] * a * b

	def slopes(self):
		"""Local slope (degrees), the 20-rise window slope along the steepest outward descent (degrees, nan where the drop to
		the ground is under 20) and whether the cell's descent points away from the spawn (an outside face)."""
		Y = self.Y
		gz, gx = np.gradient(Y, GRID)
		self.local = np.degrees(np.arctan(np.hypot(gx, gz)))
		self.outward = ((-gx) * self.X + (-gz) * self.Z) > 0
		win = np.full(Y.shape, np.nan)
		nb = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]
		dist = [GRID * math.hypot(a, b) for a, b in nb]
		ny, nx = Y.shape
		cand = np.argwhere((Y > GROUND + SLOPE_RISE - 0.01) & (self.u > 0) & self.outward)
		for i0, j0 in cand:
			i, j, run, h0 = i0, j0, 0.0, Y[i0, j0]
			while h0 - Y[i, j] < SLOPE_RISE:
				best, bi = 0.0, None
				for (a, b), dd in zip(nb, dist):
					ii, jj = i + a, j + b
					# the outside face only: every step moves away from the spawn
					if 0 <= ii < ny and 0 <= jj < nx and (self.X[i, j] * b + self.Z[i, j] * a) >= 0:
						g = (Y[i, j] - Y[ii, jj]) / dd
						if g > best:
							best, bi = g, (ii, jj, dd)
				if bi is None:
					break
				i, j, run = bi[0], bi[1], run + bi[2]
			drop = h0 - Y[i, j]
			if drop >= SLOPE_RISE and run > 0:
				win[i0, j0] = math.degrees(math.atan(drop / run))
		self.window = win


# ---------------------------------------------------------------------------------------------------------------------------
# Blender build
# ---------------------------------------------------------------------------------------------------------------------------
def blender_build(world, roads, roads_all, plateau, terrain, fast):
	import bpy
	from mathutils import Matrix, Vector

	import build_plaza as bp
	import build_track

	bpy.ops.wm.read_factory_settings(use_empty=True)
	rng = random.Random(7)
	bp.rng.seed(7)
	bp._mats.clear()
	bp.PAL.update(
		pave_a="#EBCBBB", pave_b="#DDB8A6", pave_c="#F3DCCB", carpet="#B5142F", cliff="#8C7E92", cliff2="#A495A6", moss="#7FA556",
		grass="#6F9A4E", grass2="#5E8B47", tground="#4A7048", troad="#6E7484", twall="#BC2A30", tline="#F5F5F5", rock="#857D78",
		cream="#F4E9CF", silver="#C9CED6", bronze="#B9773A", purple="#7A3FB8", kitsune="#F7F2EA", komainu="#B7AE9E",
		tower="#C8281E", roofdk="#3A2E36", court="#D9C3B4", wood="#8C5A36", sakura_island="#7FA556", banner="#C4281C",
	)
	bp.GLOW.update(
		lane=("#39C8FF", 1.8), water=("#8FDDF2", 0.5), aura_p=("#A64BFF", 2.2), aura_o=("#FF9A2E", 2.2), aura_b=("#3C9BFF", 2.2),
		portal_boss=("#9646FF", 2.2), portal_world=("#3CE6FF", 2.2), gyro=("#FFD86A", 2.0), rune=("#FF3FB4", 2.0), crystal=("#FF8AD8", 1.8),
		ring_gold=("#FFC84A", 1.2), hdr_t=("#FFE9A8", 1.4), hdr_e=("#FF7AC8", 1.6), lamp=("#FFB765", 1.6), spawnrim=("#39C8FF", 1.6),
	)
	if world == 2:  # Rift Shrine (plaza_w2.py B, PlazaLook): dusk, cyan accents
		bp.GLOW.update(lane=("#3CE6FF", 2.0), spawnrim=("#3CE6FF", 2.0), portal_world=("#7FE4FF", 2.4), lamp=("#FFB765", 2.4), water=("#7FE4FF", 0.8),
			rune=("#3CE6FF", 2.0), crystal=("#7FE4FF", 1.8), aura_o=("#4A8CFF", 2.2), rift1=("#1E50FF", 1.6), rift2=("#7A2BFF", 1.6), rift3=("#9FE8FF", 2.5))
		bp.PAL.update(tower="#B0232A", roofdk="#2A2440", cliff="#7A6E8C", cliff2="#8E82A0", court="#C7B4B8", pave_a="#DDBFB9", pave_b="#CDAEA8", pave_c="#E8D2CB")

	scene = bpy.context.scene
	cam = bp.setup_world(scene)
	if world == 2:
		_w2_sky(scene, bp)
	else:
		sun = scene.objects["Sun"]
		sun.rotation_euler = (math.radians(64), 0, math.radians(-75))
	scene.render.resolution_x, scene.render.resolution_y = (800, 450) if fast else (1600, 900)
	scene.eevee.taa_render_samples = 8 if fast else 24
	build_track.bloom(scene)
	col = bpy.data.collections.new("Hub")
	scene.collection.children.link(col)
	M = bp.M
	rb, place = bp.rb, bp.place

	def face_spawn(x, z):
		return (-x, -z)

	# --- roads and ground ---------------------------------------------------------------------------------------------
	g = M("Ctx_Ground")
	gy_ = GROUND - 0.05  # four quads round the terrain grid, which is its own ground (the sunken court shows through)
	x0, x1, z0, z1 = XR[0] + 1, XR[1] - 1, ZR[0] + 1, ZR[1] - 1
	for a, b, c, d in (((-3000, -3000), (3000, -3000), (3000, -z1), (-3000, -z1)), ((-3000, -z0), (3000, -z0), (3000, 3000), (-3000, 3000)),
		((-3000, -z1), (x0, -z1), (x0, -z0), (-3000, -z0)), ((x1, -z1), (3000, -z1), (3000, -z0), (x1, -z0))):
		g.face([(a[0], a[1], gy_), (b[0], b[1], gy_), (c[0], c[1], gy_), (d[0], d[1], gy_)], "tground")
	g.build(col)
	rd = M("Ctx_Roads")
	for t in roads.tracks:
		w = t["Waypoints"]
		for a, b in zip(w, w[1:]):
			if min(math.hypot(a[0], a[2]), math.hypot(b[0], b[2])) > 1400:
				continue
			pa, pb = Vector((a[0], a[2])), Vector((b[0], b[2]))
			L = (pb - pa).length
			if L < 1e-6:
				continue
			mid = (pa + pb) / 2
			yaw = math.atan2(-(pb - pa).y, (pb - pa).x)  # Blender angle of the Roblox direction
			rot = Matrix.Rotation(yaw, 3, "Z")
			y = (a[1] + b[1]) / 2
			rd.box((L + 0.6, t["Width"], 2), tuple(rb(mid.x, y - 1, mid.y)), "troad", rot)
			nrm = Vector((-(pb - pa).y, (pb - pa).x)) / L
			for s in (-1, 1):
				c = mid + nrm * s * (t["Width"] / 2 + 1)
				rd.box((L + 0.6, 2, 5), tuple(rb(c.x, y - 2 + 2.5, c.y)), "twall", rot)
	rd.build(col)
	sl = M("Ctx_StartLine")  # Track 1's start line: the run begins at (-118, 80) heading -Z
	sl.box((40, 2, 0.1), tuple(rb(-118, TOP + 0.05, 78)), "tline")
	sl.build(col)

	# --- terrain ------------------------------------------------------------------------------------------------------
	Y = terrain.Y
	ny, nx = Y.shape
	verts = [(float(terrain.X[i, j]), float(-terrain.Z[i, j]), float(Y[i, j])) for i in range(ny) for j in range(nx)]
	faces, fmat = [], []
	mats = ["grass", "grass2", "moss", "cliff", "cliff2", "rock", "earth"]
	for i in range(ny - 1):
		for j in range(nx - 1):
			ys = (Y[i, j], Y[i, j + 1], Y[i + 1, j + 1], Y[i + 1, j])
			if max(ys) < TOP - 0.25 and terrain.u[i, j] < -2:
				continue  # under the plateau floor (the court's sunken disc shows through the floor's hole)
			faces.append((i * nx + j, i * nx + j + 1, (i + 1) * nx + j + 1, (i + 1) * nx + j))
			sl_ = terrain.local[i, j]
			inner = terrain.u[i, j] < INNER_W + 2 and not terrain.outward[i, j]
			top = max(ys)
			if top < GROUND + 0.6:
				m = 1 if (i + j) % 7 else 0
			elif inner and sl_ > 45:
				m = 3 if int(top / 6) % 2 else 4
			elif inner:
				m = 2
			elif sl_ > 31:
				m = 5
			else:
				m = 0 if terrain.patch[i, j] > -0.25 else 1
			fmat.append(m)
	me = bpy.data.meshes.new("Terrain")
	me.from_pydata(verts, [], faces)
	for n in mats:
		me.materials.append(bp.mat(n))
	me.polygons.foreach_set("material_index", fmat)
	me.update()
	tob = bpy.data.objects.new("T_Terrain", me)
	col.objects.link(tob)

	# --- plateau floor: ring paving, hole for the sunken court ---------------------------------------------------------
	cx, cz = PIECE["court"]["pos"]
	fl = M("H_Floor")
	ring_w = 8.0
	for k in range(0, 360, 2):
		b0, b1 = k - 180, k - 178
		r0max, r1max = plateau.rim(b0), plateau.rim(b1)
		rr = 0.0
		band = 0
		while rr < max(r0max, r1max):
			ra, rbb = rr, rr + ring_w
			q = []
			for b, rm in ((b0, r0max), (b1, r1max)):
				q.append((b, min(ra, rm), min(rbb, rm)))
			pts = [polar(q[0][0], q[0][1]), polar(q[1][0], q[1][1]), polar(q[1][0], q[1][2]), polar(q[0][0], q[0][2])]
			mx = sum(p[0] for p in pts) / 4
			mz = sum(p[1] for p in pts) / 4
			if math.hypot(mx - cx, mz - cz) > COURT_R + 1 and (q[0][2] > q[0][1] or q[1][2] > q[1][1]):
				mat_ = ("pave_a", "pave_b", "pave_c")[band % 3] if rr > 26 else "pave_c"
				fl.face([tuple(rb(p[0], TOP, p[1])) for p in pts[::-1]], mat_)
			rr += ring_w
			band += 1
		pa, pb = polar(b0, r0max), polar(b1, r1max)  # the rim's edge face down to the ground
		fl.face([tuple(rb(pa[0], TOP, pa[1])), tuple(rb(pb[0], TOP, pb[1])), tuple(rb(pb[0], GROUND - 1, pb[1])), tuple(rb(pa[0], GROUND - 1, pa[1]))], "stone2")
	fl_ob = fl.build(col)
	# Stone brick paving (design doc 4.43 item 7 "Floor", owner 2026-11-30; sizes proposed): concentric tile texture on the
	# floor's top and raised stone bands (spawn ring, inner ring, court rim, carpet edges, rim): tools/blender/hub/floor.
	sys.path.insert(0, os.path.join(HERE, "..", "hub", "floor"))
	import floor_kit

	floor_kit.texture_floor(fl_ob, world, ring_w)
	print("FLOOR_BANDS", floor_kit.draft_bands(col, world, globals(), plateau), flush=True)

	# --- spawn terrace, ring -------------------------------------------------------------------------------------------
	sp = M("H_Spawn")
	for r, top in ((26, TOP + 0.8), (20, TOP + 1.6), (14, TOP + 2.4)):
		sp.cyl(r, top - TOP + 0.2, (0, 0, TOP - 0.2), "stone3" if r != 20 else "pave_b", n=40)
	sp.cyl(6, 0.12, (0, 0, SPAWN_TOP), "pave_a", n=32)
	ring = M("H_SpawnRim")
	for k in range(48):
		a0, a1 = k / 48 * math.tau, (k + 1) / 48 * math.tau
		for r0, r1, y in ((13.2, 14, SPAWN_TOP + 0.05), (25.2, 26, TOP + 0.85)):
			ring.face([(r0 * math.cos(a0), r0 * math.sin(a0), y), (r1 * math.cos(a0), r1 * math.sin(a0), y), (r1 * math.cos(a1), r1 * math.sin(a1), y), (r0 * math.cos(a1), r0 * math.sin(a1), y)], "spawnrim")
	sp.build(col)
	ring.build(col)

	# --- carpet and its lanterns ----------------------------------------------------------------------------------------
	cp = M("H_Carpet", place(0, 0, TOP, F))
	t0, t1 = 27.0, 94.0
	cp.box((14, t1 - t0, 0.12), (0, -(t0 + t1) / 2, 0.06), "carpet")
	for s in (-1, 1):
		cp.box((0.8, t1 - t0, 0.14), (s * 6.6, -(t0 + t1) / 2, 0.07), "gold")
	for t in np.arange(t0 + 6, t1, 9.0):  # blossom motifs
		cp.cyl(1.6, 0.16, (0, -t, 0.0), "bloom2", n=5)
	cp.build(col)
	lanterns = []
	for t in (46.0, 60.0, 74.0, 88.0):  # clear of the islands (t 24-42) and, with the kit's 4.25-wide lantern, of the carpet edge
		for s in (-1, 1):
			lanterns.append(tf(t, s * 9.8) + (TOP, "carpet", (-R[0] * s, -R[1] * s)))  # square to the carpet, 0.5+ off its edge

	# --- sakura islands -------------------------------------------------------------------------------------------------
	trees = []
	for key in ("isl_l", "isl_r"):
		x, z = PIECE[key]["pos"]
		m = M("P_" + key, place(x, z, TOP))
		m.cyl(9, 0.8, (0, 0, 0), "stone2", n=28)
		m.cyl(8.2, 0.25, (0, 0, 0.8), "sakura_island", n=28)
		for k in range(18):
			a = k / 18 * math.tau
			m.box((0.5, 0.5, 2.0), (8.6 * math.cos(a), 8.6 * math.sin(a), 1.8), "verm")
		for k in range(18):
			a0, a1 = k / 18 * math.tau, (k + 1) / 18 * math.tau
			m.beam((8.6 * math.cos(a0), 8.6 * math.sin(a0), 2.6), (8.6 * math.cos(a1), 8.6 * math.sin(a1), 2.6), 0.35, "verm")
		m.build(col)
		trees.append((x, z, TOP + 1.0, 5.5, 10, "P_" + key + "_tree"))  # small: the right one stands in the join view's line to the World Portal

	# --- Race Start pagoda gate, pad --------------------------------------------------------------------------------------
	gx, gz = PIECE["race"]["pos"]
	gm = M("P_race_gate", place(gx, gz, TOP, face_spawn(gx, gz)))
	for s in (-1, 1):
		gm.box((3, 3, 21), (s * 10.5, 0, 10.5), "tower")  # the opening's posts
		gm.box((10, 7, 15), (s * 17.5, 0, 7.5), "tower")  # side towers
		gm.box((10.6, 7.6, 1), (s * 17.5, 0, 15.2), "gold")
		gm.box((1.0, 7.4, 13), (s * 12.7, 0, 7.5), "gold")
	gm.box((24, 4, 2.4), (0, 0, 19.4), "gold")
	gm.roof(0, 0, 21.6, 46, 12, 4.5, "roofdk", ridge=0.6, lift=2.4, trim="gold")
	gm.box((24, 7, 7.5), (0, 0, 29.5), "tower")
	gm.box((24.6, 7.6, 0.8), (0, 0, 33.4), "gold")
	gm.roof(0, 0, 33.8, 32, 11, 4.5, "roofdk", ridge=0.45, lift=2.2, trim="gold")
	gm.cyl(2.8, 0.9, (0, -3.7, 30.0), "gold", n=12)  # sakura crest, on the front
	gm.blob(2.0, (0, -4.2, 30.0), "bloom2", squash=1.0, jitter=0.05)
	for z0, w0 in ((21.0, 46), (33.2, 32)):  # cyber accent (owner 2026-11-30): thin neon trim under each eave
		gm.box((w0, 0.25, 0.25), (0, -6.4 if w0 > 40 else -5.9, z0), "lane")
	gm.build(col)
	dr = M("P_drones")  # a few drones (cyber accent hint)
	for t, o, h in ((96, -26, 30), (96, 26, 27), (70, -40, 22), (70, 44, 24)):
		x, z = tf(t, o)
		dr.box((1.6, 1.6, 0.5), tuple(rb(x, TOP + h, z)), "dark")
		for dx, dz in ((-1.1, -1.1), (1.1, -1.1), (-1.1, 1.1), (1.1, 1.1)):
			dr.cyl(0.6, 0.1, tuple(rb(x + dx, TOP + h + 0.3, z + dz)), "lane", n=8)
	dr.build(col)
	gy = M("P_race_gyro", place(gx, gz, TOP, face_spawn(gx, gz)))
	gy.hoop(7.5, (0, 0, 9.5), 0.8, "gyro", n=28)
	gy.local = Matrix.Translation((0, 0, 9.5)) @ Matrix.Rotation(math.radians(60), 4, "Z") @ Matrix.Translation((0, 0, -9.5))
	gy.hoop(6.2, (0, 0, 9.5), 0.7, "portal_world", n=28)
	gy.local = Matrix.Identity(4)
	gy.build(col)
	txt(col, bp, "RACE START", place(gx, gz, TOP, face_spawn(gx, gz)) @ Matrix.Translation((0, -3.9, 26.6)), 3.0, "gold", "P_race_sign")
	pm = M("P_pad", place(PAD[0], PAD[1], TOP, face_spawn(*PAD)))
	pm.box((16, 16, 0.4), (0, 0, 0.2), "pad")
	pm.build(col)

	# --- Sensei, Best Roll ----------------------------------------------------------------------------------------------
	sx, sz = PIECE["sensei"]["pos"]
	sm = M("P_sensei", place(sx, sz, TOP, face_spawn(sx, sz)))
	sm.cyl(4.5, 0.6, (0, 0, 0), "stone2", n=16)
	sm.build(col)
	figure(bp, col, "P_sensei_fig", place(sx, sz, TOP + 0.6, face_spawn(sx, sz)), 5.6, ("dark", "orange"))
	bx, bz = PIECE["best"]["pos"]
	bm = M("P_best", place(bx, bz, TOP, face_spawn(bx, bz)))
	for r, z0, h, mt in ((9, 0, 0.8, "slab"), (8.8, 0.8, 0.4, "gold"), (9, 1.2, 0.8, "stone")):
		bm.cyl(r, h, (0, 0, z0), mt, n=24)
	bm.build(col)
	figure(bp, col, "P_best_fig", place(bx, bz, TOP + 2, face_spawn(bx, bz)), 19.2, ("purple", "gold"))

	# --- terraces: Boss Gate, World Portal --------------------------------------------------------------------------------
	for key, sw, portal, glow in (("boss", 20, "boss", "portal_boss"), ("world", 14, "world", "portal_world")):
		p = PIECE[key]
		x, z = p["pos"]
		w, d = p["w"], p["d"]
		th = TERRACE_TOP[key]
		tm = M("P_" + key + "_terrace", place(x, z, TOP, front(p)))
		tm.box((w, d, th), (0, 0, th / 2), "cliff2")
		tm.box((w + 0.6, d + 0.6, 0.6), (0, 0, th), "stone3")
		for k in range(int(th)):  # stairs toward the spawn: 1 up, 1 deep
			tm.box((sw, 1.0, 1.0 * (k + 1)), (0, -d / 2 - th + k + 0.5, 0.5 * (k + 1)), "stone2")
		for s in (-1, 1):
			tm.beam((s * (sw / 2 + 0.6), -d / 2 - th, 2.0), (s * (sw / 2 + 0.6), -d / 2, th + 1.2), 0.9, "verm")
			bp.lantern_geo(tm, s * (w / 2 - 2), -d / 2 + 2, th + 0.6, 1.0)
		tm.build(col)
		gx_, gz_ = (x, z) if key == "boss" else polar(bearing(x, z)[0], bearing(x, z)[1] + WP_PORTAL_BACK)
		gm = M("P_" + key + "_gate", place(gx_, gz_, TOP + th, front(p)))
		if key == "world":  # the real portal's full extent (body box, tidal3 rings): hidden, counted by the clearance and framing checks
			ext = wp_extent(p)
			me_ = bpy.data.meshes.new("P_world_gate_extent")
			me_.from_pydata([(px, -pz, py) for px, py, pz in ext], [], [])
			ob_ = bpy.data.objects.new("P_world_gate_extent", me_)
			ob_.hide_render = True
			col.objects.link(ob_)
		if portal == "boss":
			for s in (-1, 1):
				gm.box((4, 4, 26), (s * 13, 2, 13), "black")
				gm.box((5, 5, 1.5), (s * 13, 2, 0.75), "gold")
				gm.box((3, 3, 2.4), (s * 8, -d / 2 + 3, 1.2), "stone")  # komainu on plinths at the stair head
				gm.box((2.2, 3.2, 2.6), (s * 8, -d / 2 + 3, 3.7), "komainu")
				gm.box((1.8, 1.8, 1.8), (s * 8, -d / 2 + 1.8, 5.6), "komainu")
			gm.box((36, 4.5, 3), (0, 2, 26.5), "black")
			gm.box((32, 3.6, 1.4), (0, 2, 23.2), "verm")
			gm.box((38, 5, 1.2), (0, 2, 28.6), "gold")
			gm.cyl(10.5, 0.6, (0, 0, 0), "rune", n=24)
			gm.local = Matrix.Translation((0, 2, 12)) @ Matrix.Rotation(math.pi / 2, 4, "X")
			gm.cyl(10, 0.5, (0, 0, -0.25), glow, n=32)
			gm.local = Matrix.Identity(4)
			gm.hoop(10.6, (0, 2, 12), 1.0, "gold", n=32)
		else:
			gm.box((30, 5, 1.6), (0, 0, 0.8), "stone3")
			gm.hoop(14.5, (0, 0, 17), 3.2, "stone", n=36)
			gm.hoop(12.4, (0, -0.6, 17), 0.8, "gold", n=36)
			gm.local = Matrix.Translation((0, 0, 17)) @ Matrix.Rotation(math.pi / 2, 4, "X")
			gm.cyl(12.2, 0.5, (0, 0, -0.25), glow, n=36)
			gm.local = Matrix.Identity(4)
			for k in range(7):  # the floating shards, over the terrace
				a = k / 7 * math.tau
				gm.box((1.6, 1.6, 3.2), (17.0 * math.cos(a), 1.5 * math.sin(3 * a), 17 + 17.0 * math.sin(a)), glow, rot=Matrix.Rotation(a, 3, "Y"))
		gm.build(col)
		lanterns += [None, None]  # the two in the terrace mesh
		fr_ = front(p)
		lat_ = (fr_[1], -fr_[0])
		for s in (-1, 1):  # terrace-local (right, toward the spawn) -> world
			lx_, lz_ = x + lat_[0] * s * (w / 2 - 2) + fr_[0] * (d / 2 - 2), z + lat_[1] * s * (w / 2 - 2) + fr_[1] * (d / 2 - 2)
			DRESS.append({"kind": "lantern", "x": lx_, "y": TOP + th + 0.6, "z": lz_, "face": fr_, "scale": 1.0, "tag": "terrace"})
			if key == "boss":
				kx_, kz_ = x + lat_[0] * s * 8 + fr_[0] * (d / 2 - 3), z + lat_[1] * s * 8 + fr_[1] * (d / 2 - 3)
				DRESS.append({"kind": "komainu", "side": "L" if s < 0 else "R", "x": kx_, "y": TOP + th + 2.4, "z": kz_, "face": fr_, "scale": 1.0, "tag": "terrace"})

	# --- leaderboards -----------------------------------------------------------------------------------------------------
	x, z = PIECE["boards"]["pos"]
	lb = M("P_boards", place(x, z, TOP, face_spawn(x, z)))
	lb.box((47, 8, 1.6), (0, 0, 0.8), "stone")
	lb.box((14, 1.4, 1.2), (0, -4.6, 1.2), "gold")  # the shared plaque
	for off, crown, h in ((-15.5, "silver", 19), (0, "gold", 21), (15.5, "bronze", 18)):
		for s in (-1, 1):
			lb.box((1.4, 1.4, h), (off + s * 6.6, 0.5, 1.6 + h / 2), "wood")
		lb.box((12, 0.6, h - 5), (off, 0.2, 1.6 + (h - 5) / 2 + 2.2), "cream")
		lb.box((14, 1.6, 1.0), (off, 0.5, 1.6 + h - 2.5), "wood")
		ap = (off, 0.5, 1.6 + h + 4.5)
		for dy in (-1.6, 2.6):  # gable ends
			lb.face([(off - 8, dy, 1.6 + h - 2), (off + 8, dy, 1.6 + h - 2), (off, dy, ap[2])], "roofdk")
		lb.face([(off - 8, -1.6, 1.6 + h - 2), (off, -1.6, ap[2]), (off, 2.6, ap[2]), (off - 8, 2.6, 1.6 + h - 2)], "roofdk")
		lb.face([(off, -1.6, ap[2]), (off + 8, -1.6, 1.6 + h - 2), (off + 8, 2.6, 1.6 + h - 2), (off, 2.6, ap[2])], "roofdk")
		lb.cyl(1.5, 1.2, (off, 0.5, ap[2] + 0.2), crown, n=5, r2=1.9)
	lb.build(col)
	header(col, bp, M, "LEADERBOARDS", x, z, 30.5, "P_boards_hdr")

	# --- gamepass pedestals: facing the spawn, no bud, no figure ----------------------------------------------------------
	x, z = PIECE["peds"]["pos"]
	pd = M("P_peds", place(x, z, TOP, face_spawn(x, z)))
	for off, aura in ((-11, "aura_p"), (0, "aura_o"), (11, "aura_b")):
		r8 = 3.5 / math.cos(math.pi / 8)
		pd.cyl(r8 + 0.6, 0.8, (off, 0, 0), "slab", n=8)
		pd.cyl(r8, 3.2, (off, 0, 0.8), "stone3", n=8)
		pd.cyl(r8 + 0.3, 0.6, (off, 0, 4.0), "gold", n=8)
		pd.cyl(r8 - 0.6, 0.4, (off, 0, 4.6), "stone2", n=8)
		for k in range(24):  # the aura ring on the floor
			a0, a1 = k / 24 * math.tau, (k + 1) / 24 * math.tau
			r0, r1 = 4.6, 5.4
			pd.face([(off + r0 * math.cos(a0), r0 * math.sin(a0), 0.06), (off + r1 * math.cos(a0), r1 * math.sin(a0), 0.06), (off + r1 * math.cos(a1), r1 * math.sin(a1), 0.06), (off + r0 * math.cos(a1), r0 * math.sin(a1), 0.06)], aura)
		pd.cyl(3.6, 0.25, (off, 0, 7.5), aura, n=24, r2=3.6)  # hovering halo
	pd.build(col)
	header(col, bp, M, "GAMEPASSES", x, z, 14.0, "P_peds_hdr")

	# --- stalls -------------------------------------------------------------------------------------------------------------
	stall_look = {
		"index": ("gold", "blue", "INDEX"), "market": ("purple", "gold", "MARKET"), "shop": ("blue", "paper", "SHOP"),
		"team": ("purple", "gold", "TEAM"), "items": ("red", "orange", "ITEMS"),
	}
	for key, (a1, a2, title) in stall_look.items():
		x, z = PIECE[key]["pos"]
		st = M("P_" + key, place(x, z, TOP, face_spawn(x, z)) @ Matrix.Scale(STALL_W / 22, 4))
		st.box((22, 14, 0.6), (0, 0, 0.3), "plank")
		st.box((18, 3, 3.4), (0, -4, 2.3), "wood")
		st.box((18.6, 3.6, 0.4), (0, -4, 4.1), a2 if key != "shop" else "gold")
		st.box((20, 1, 9), (0, 6, 5.1), "dark")
		for sx_ in (-9.5, 9.5):
			for sy in (-5.5, 5.5):
				st.box((1, 1, 10), (sx_, sy, 5.6), "verm")
		st.roof(0, 0.5, 10.6, 24, 16, 4, a1, ridge=0.5, lift=1.4, trim="gold")
		st.box((24, 0.25, 0.25), (0, -7.6, 10.2), "lane")  # neon trim on the eave (cyber accent)
		if key == "team":
			for bxo in (-5, 0, 5):
				st.cyl(1.0, 2.2, (bxo, 2, 0.6), "stone3", n=8)
				st.blob(1.3, (bxo, 2, 3.8), "stone", squash=1.2, jitter=0.02)
		if key == "items":
			for k in range(7):
				st.cyl(0.45, 1.4, (-6 + 2 * k, -4, 4.3), ("red", "orange", "teal", "blue")[k % 4], n=6)
		st.build(col)
		header(col, bp, M, title, x, z, 22.0, "P_" + key + "_hdr")
	x, z = PIECE["quests"]["pos"]
	qb = M("P_quests", place(x, z, TOP, face_spawn(x, z)))
	qb.box((22, 10, 0.6), (0, 0, 0.3), "plank")
	for s in (-1, 1):
		qb.box((1.4, 1.4, 14), (s * 9, 1, 7.6), "wood")
	qb.box((17, 0.8, 10), (0, 1, 8.0), "gold")
	qb.box((15.6, 0.9, 8.6), (0, 0.9, 8.0), "cream")
	for k in range(6):  # notices
		qb.box((3.4, 0.3, 2.6), (-4.8 + (k % 3) * 4.8, 0.35, 9.6 - (k // 3) * 3.6), "paper")
	qb.roof(0, 1, 15.0, 22, 6, 2.6, "roofdk", ridge=0.5, lift=1.0, trim="gold")
	qb.box((22, 0.25, 0.25), (0, -2.0, 14.8), "lane")
	qb.build(col)
	header(col, bp, M, "QUESTS", x, z, 22.0, "P_quests_hdr")

	# --- summon altar court -----------------------------------------------------------------------------------------------
	cm = M("P_court", place(cx, cz, COURT_Y, face_spawn(cx, cz)))
	cm.cyl(COURT_R, 0.4, (0, 0, -0.4), "court", n=72)
	notch = math.degrees(math.asin(25 / COURT_R))
	n = 72
	for k in range(n):  # the court wall: stone, inner face, except the stair notch at the front (-Y)
		a0, a1 = k / n * 360, (k + 1) / n * 360
		am = (a0 + a1) / 2
		if abs(((am + 90) + 180) % 360 - 180) < notch:
			continue
		p0 = (COURT_R * math.cos(math.radians(a0)), COURT_R * math.sin(math.radians(a0)))
		p1 = (COURT_R * math.cos(math.radians(a1)), COURT_R * math.sin(math.radians(a1)))
		q0 = (p0[0] * 1.077, p0[1] * 1.077)
		q1 = (p1[0] * 1.077, p1[1] * 1.077)
		cm.face([(p0[0], p0[1], 0), (p1[0], p1[1], 0), (p1[0], p1[1], 4.2), (p0[0], p0[1], 4.2)], "cliff2")
		cm.face([(p0[0], p0[1], 4.2), (p1[0], p1[1], 4.2), (q1[0], q1[1], 4.2), (q0[0], q0[1], 4.2)], "gold")
	for k in range(5):  # 50-wide stairs down from the plateau at the front
		e = COURT_R - 8 + 1.6 * k
		cm.box((50, COURT_R + 4 - e, 0.8 * (k + 1)), (0, -(e + COURT_R + 4) / 2, 0.4 * (k + 1)), "stone2")
	for r0, r1 in ((44, 45.4), (36, 37)):  # rune circles
		for k in range(48):
			a0, a1 = k / 48 * math.tau, (k + 1) / 48 * math.tau
			cm.face([(r0 * math.cos(a0), r0 * math.sin(a0), 0.05), (r1 * math.cos(a0), r1 * math.sin(a0), 0.05), (r1 * math.cos(a1), r1 * math.sin(a1), 0.05), (r0 * math.cos(a1), r0 * math.sin(a1), 0.05)], "rune")
	for a in (45, 135, 225, 315):
		cm.cyl(4.5, 0.1, (40.5 * math.cos(math.radians(a)), 40.5 * math.sin(math.radians(a)), 0.05), "rune", n=16, r2=4.5)
	for s in (-1, 1):  # kitsune statues on short plinths, flanking the stairs
		kx, ky = s * 30, -COURT_R + 13
		cm.box((5, 5, 2.4), (kx, ky, 1.2), "stone")
		cm.box((2.8, 4.4, 3.6), (kx, ky, 4.2), "kitsune")
		cm.box((2.2, 2.2, 2.4), (kx, ky - 1.8, 7.2), "kitsune")
		cm.box((0.6, 0.6, 1.4), (kx - 0.7, ky - 1.8, 9.0), "orange")
		cm.box((0.6, 0.6, 1.4), (kx + 0.7, ky - 1.8, 9.0), "orange")
		cm.beam((kx, ky + 2, 3.5), (kx + s * 1.5, ky + 4.5, 7.5), 1.4, "kitsune")
	# the world's altar at the centre (stand-in for AltarGreatLotus / AltarTwinRoof, about 66 wide), stepped gold and stone base
	cm.cyl(33, 1.2, (0, 0, 0), "stone3", n=8)
	cm.cyl(33.4, 0.5, (0, 0, 1.2), "gold", n=8)
	cm.cyl(26, 1.2, (0, 0, 1.7), "stone2", n=8)
	cm.cyl(19, 1.2, (0, 0, 2.9), "stone3", n=8)
	cm.cyl(19.3, 0.4, (0, 0, 4.1), "gold", n=8)
	if world == 1:
		for k in range(10):  # great lotus petals
			a = k / 10 * math.tau
			cm.beam((7 * math.cos(a), 7 * math.sin(a), 4.5), (15 * math.cos(a), 15 * math.sin(a), 10), 5.0, "bloom2" if k % 2 else "bloom", sides=4)
		cm.cyl(6, 2, (0, 0, 4.5), "bloom3", n=10)
	else:
		for s in (-1, 1):  # twin roofs
			for sx_ in (-4, 4):
				cm.box((1.2, 1.2, 9), (s * 10 + sx_, 0, 9), "verm")
			cm.roof(s * 10, 0, 13.5, 12, 10, 3.5, "roofdk", ridge=0.4, lift=1.2, trim="gold")
	cm.cyl(3.5, 12, (0, 0, 6), "crystal", n=6, r2=0)
	cm.cyl(2.2, 4, (0, 0, 6), "crystal", n=6, r2=3.5)
	cm.build(col)
	orb = M("P_court_rings", place(cx, cz, COURT_Y, face_spawn(cx, cz)))
	for r, h, tilt in ((15, 19, 18), (20, 15, -14)):
		orb.local = Matrix.Translation((0, 0, h)) @ Matrix.Rotation(math.radians(90 + tilt), 4, "X")
		orb.hoop(r, (0, 0, 0), 0.9, "ring_gold", n=40)
	orb.local = Matrix.Identity(4)
	orb.build(col)
	court_face = (-cx / math.hypot(cx, cz), -cz / math.hypot(cx, cz))
	court_lat = (court_face[1], -court_face[0])
	for k in range(6):  # lanterns round the court rim
		a = math.radians(30 + k * 60)
		ox, oy = (COURT_R + 3) * math.cos(a), (COURT_R + 3) * math.sin(a)  # local: -y toward the spawn
		lanterns.append((cx + court_lat[0] * ox - court_face[0] * oy, cz + court_lat[1] * ox - court_face[1] * oy, TOP, "court"))
	for s in (-1, 1):  # two sakura by the altar
		ox, oy = s * (COURT_R + 7), 16
		trees.append((cx + court_lat[0] * ox - court_face[0] * oy, cz + court_lat[1] * ox - court_face[1] * oy, TOP, 9, 20, f"P_court_tree{s}"))

	# --- railing, lane, rim lanterns, bank ----------------------------------------------------------------------------------
	rl = M("P_railing")
	bk = M("T_Bank")
	ln = M("P_lane")
	prev = None
	lane_prev = None
	for k in range(0, 361):
		b = -180 + k * 1.0
		r = plateau.rim(b)
		w = plateau.bank(b)
		in_gap = GAP[0] < b < GAP[1]
		rail_r = r - 1 - 3.0 * w
		ry = TOP + BANK_H * w * 0.95
		pt = polar(b, rail_r)
		if not in_gap and prev is not None and not prev[2]:
			rl.beam(tuple(rb(prev[0][0], prev[1] + 2.2, prev[0][1])), tuple(rb(pt[0], ry + 2.2, pt[1])), 0.4, "verm")
			if k % 3 == 0:
				rl.box((0.6, 0.6, 2.6), tuple(rb(pt[0], ry + 1.3, pt[1])), "verm")
		RAIL.append((pt[0], ry, pt[1], in_gap))
		prev = (pt, ry, in_gap)
		li = plateau.lane_inset(b)
		lp_in, lp_out = polar(b, r - li - 0.6), polar(b, r - li + 0.6)
		if lane_prev is not None:
			ln.face([tuple(rb(lane_prev[0][0], TOP + 0.12, lane_prev[0][1])), tuple(rb(lane_prev[1][0], TOP + 0.12, lane_prev[1][1])), tuple(rb(lp_out[0], TOP + 0.12, lp_out[1])), tuple(rb(lp_in[0], TOP + 0.12, lp_in[1]))], "lane")
		lane_prev = (lp_in, lp_out)
		if w > 0.02 and k < 360:  # the mossy bank: a rounded mound inside the rim, 8 wide
			b1 = b + 1
			w1 = plateau.bank(b1)
			r1 = plateau.rim(b1)
			prof = [0, 1.5, 3, 4.5, 6, 8]
			for v0, v1 in zip(prof, prof[1:]):
				h0 = BANK_H * math.sin(math.pi * v0 / 8) ** 0.7
				h1 = BANK_H * math.sin(math.pi * v1 / 8) ** 0.7
				a0, a1_ = polar(b, r - v0), polar(b, r - v1)
				c0, c1 = polar(b1, r1 - v0), polar(b1, r1 - v1)
				bk.face([tuple(rb(a0[0], TOP + h0 * w, a0[1])), tuple(rb(c0[0], TOP + h0 * w1, c0[1])), tuple(rb(c1[0], TOP + h1 * w1, c1[1])), tuple(rb(a1_[0], TOP + h1 * w, a1_[1]))], "moss")
	rl.build(col)
	ln.build(col)
	if bk.f:
		bk.build(col)
	for b in np.arange(-172.5, 180, 12.0):
		if GAP[0] - 4 < b < GAP[1] + 4:
			continue
		r = plateau.rim(b) - 2.5 - 3.0 * plateau.bank(b)
		x, z = polar(b, r)
		if any(poly_gap([(x, z)], piece_poly(PIECE[k])) < 2 for k in ("boss", "world", "court")):
			continue
		lanterns.append((x, z, TOP + BANK_H * plateau.bank(b) * 0.95, "rim"))
	lm = M("P_lanterns")
	nl = 0
	for L in lanterns:
		if L is None:
			nl += 1
			continue
		y = L[2] if len(L) > 2 else TOP
		DRESS.append({"kind": "lantern", "x": L[0], "y": y, "z": L[1], "face": L[4] if len(L) > 4 else (-L[0], -L[1]), "scale": 1.0, "tag": L[3] if len(L) > 3 else "rim"})
		bp.lantern_geo(lm, L[0], -L[1], y, 1.0)
		nl += 1
	lm.build(col)

	# --- waterfalls and pools -----------------------------------------------------------------------------------------------
	wf = M("P_waterfalls")
	for b in (-100.0, -150.0):
		r = plateau.rim(b)
		pts = []
		for u in np.arange(INNER_W + 3, -0.01, -0.5):
			x, z = polar(b, r + u)
			pts.append((r + u, terrain.sample(x, z) + 0.6))
		for (u0, y0), (u1, y1) in zip(pts, pts[1:]):
			a = polar(b + math.degrees(-3.5 / u0), u0)
			c = polar(b + math.degrees(3.5 / u0), u0)
			a2 = polar(b + math.degrees(-3.5 / u1), u1)
			c2 = polar(b + math.degrees(3.5 / u1), u1)
			wf.face([tuple(rb(a[0], y0, a[1])), tuple(rb(c[0], y0, c[1])), tuple(rb(c2[0], y1, c2[1])), tuple(rb(a2[0], y1, a2[1]))], "water")
		px, pz = polar(b, r - 7)
		fx_, fz_ = polar(b, r + 0.5)
		drop_ = max(y for _u, y in pts) - TOP
		DRESS.append({"kind": "waterfall", "x": fx_, "y": TOP, "z": fz_, "face": (-fx_, -fz_), "scale": round(max(0.6, drop_ / 17.1), 2), "tag": "cliff"})
		DRESS.append({"kind": "pool", "x": px, "y": TOP, "z": pz, "face": (-px, -pz), "scale": 1.0, "tag": "pool"})
		wf.cyl(8, 0.5, tuple(rb(px, TOP - 0.3, pz)), "stone2", n=20)
		wf.cyl(7, 0.1, tuple(rb(px, TOP + 0.22, pz)), "water", n=20)
	wf.build(col)

	# --- outcrops and ring trees --------------------------------------------------------------------------------------------
	oc = M("T_Outcrops")
	outcrops = 0
	for b in np.arange(-176, 180, 9.0):
		if -12 < b < 125:
			continue
		r = plateau.rim(b) + INNER_W + rng.uniform(8, 22)
		x, z = polar(b + rng.uniform(-3, 3), r)
		if roads_all.dist([(x, z)])[0] < 10:
			continue
		y = terrain.sample(x, z)
		h = rng.uniform(4, 9)
		oc.box((rng.uniform(5, 9), rng.uniform(4, 7), h), tuple(rb(x, y + h * 0.1, z)), "rock", rot=Matrix.Rotation(rng.uniform(0, 3), 3, "Z"))
		outcrops += 1
	oc.build(col)
	ring_tree_b = [float(b) for b in np.arange(-176, -10, 6.5)] + [float(b) for b in np.arange(128, 180, 7.0)]
	for i, b in enumerate(ring_tree_b):
		u = INNER_W * (0.45 + 0.5 * ((i * 37) % 10) / 10) + (9 if i % 3 == 0 else 0) + (16 if i % 5 == 2 else 0)
		x, z = polar(b, plateau.rim(b) + u)
		trees.append((x, z, terrain.sample(x, z) - 0.8, rng.uniform(7, 10), rng.uniform(16, 22), f"T_Tree{i}"))
	trees = [tr for tr in trees if roads_all.dist([(tr[0], tr[1])])[0] > tr[3] + 3]  # crowns stay clear of the roads
	for x, z, y, r, h, name in trees:
		grp = {"P_isl_l_tree": "BlossomIslandL", "P_isl_r_tree": "BlossomIslandR"}.get(name, "court" if "court" in name else "ring")
		DRESS.append({"kind": "tree", "x": x, "y": y, "z": z, "face": (-x, -z), "scale": 1.0, "tag": grp, "h": float(h)})
		m = bp.sakura(x, z, r, h, name)
		m.matrix = place(x, z, y)
		m.build(col)

	deco = decorate(col, bp, plateau, terrain, rng, roads_all)
	nl += deco.pop("lanterns", 0)

	# --- avatar at the spawn --------------------------------------------------------------------------------------------------
	figure(bp, col, "Ctx_Player", place(0, 0, SPAWN_TOP, F), 5.5, ("blue", "red"))

	if world == 2:
		_w2_set(col, bp)
	counts = {"lanterns": nl, "trees": len(trees), "outcrops": outcrops, **deco}
	return scene, cam, col, counts


DRESS = []  # every dressing instance the draft places (for --export)
RAIL = []  # the railing's polyline: (x, y, z, in_gap) per degree


def decorate(col, bp, plateau, terrain, rng, roads_all):
	"""Dense dressing as in the owner's reference, every kind one mesh placed as linked copies: sakura bushes, flower beds,
	rocks, banners, small torii on the ridge, lily pads in the waterfall pools, crystals by the altar and the spawn,
	extra lanterns round the spawn ring. Every spot is checked against the pieces, the carpet, the lane and the spawn."""
	import bpy
	from mathutils import Matrix

	M = bp.M
	tmpl = bpy.data.collections.new("Templates")  # not linked to the scene: never rendered

	def template(name, fill):
		m = M(name)
		fill(m)
		return m.build(tmpl).data

	def bush(m):
		m.cyl(0.9, 0.35, (0, 0, 0), "bush", n=8)
		m.blob(1.0, (0, 0, 0.85), "bloom", squash=0.72, jitter=0.12)
		m.blob(0.62, (0.55, 0.3, 0.75), "bloom2", squash=0.8, jitter=0.1)
		m.blob(0.55, (-0.5, -0.35, 0.7), "bloom3", squash=0.8, jitter=0.1)

	def bed(m):
		m.box((6, 3, 0.5), (0, 0, 0.25), "stone2")
		m.box((5.4, 2.4, 0.2), (0, 0, 0.55), "earth")
		for k in range(10):
			m.blob(0.42, (-2.2 + (k % 5) * 1.1, -0.6 + (k // 5) * 1.2, 0.85), ("bloom", "paper", "orange", "bloom2", "gold")[k % 5], squash=0.8, jitter=0.1)

	def rock(m):
		m.blob(1.0, (0, 0, 0.3), "rock", squash=0.65, jitter=0.25)

	def banner(m):
		m.cyl(0.25, 9, (0, 0, 0), "black", n=6)
		m.box((2.6, 0.2, 0.25), (0, 0, 8.6), "gold")
		m.box((2.2, 0.15, 4.2), (0, 0, 6.2), "banner")
		m.cyl(0.5, 0.1, (0, -0.1, 6.6), "paper", n=5)

	def torii(m):
		for sx in (-2.6, 2.6):
			m.cyl(0.45, 7, (sx, 0, 0), "verm", n=8)
		m.box((7.4, 0.8, 0.6), (0, 0, 5.6), "verm")
		m.box((8.6, 1.0, 0.7), (0, 0, 7.1), "black")

	def crystal(m):
		m.cyl(1.6, 0.9, (0, 0, 0), "stone3", n=6)
		for dx, dy, h, r in ((0, 0, 5.0, 0.9), (0.9, 0.4, 3.2, 0.6), (-0.8, 0.5, 2.6, 0.55), (0.2, -0.9, 2.2, 0.5)):
			m.cyl(r, h, (dx, dy, 0.9), "crystal", n=5, r2=0)

	def lily(m):
		m.cyl(0.9, 0.08, (0, 0, 0), "grass", n=7)
		m.blob(0.25, (0.3, 0.2, 0.15), "bloom3", squash=0.7, jitter=0.05)

	meshes = {k: template("Tmpl_" + k, f) for k, f in (("bush", bush), ("bed", bed), ("rock", rock), ("banner", banner), ("torii", torii), ("crystal", crystal), ("lily", lily))}
	meshes["lantern"] = template("Tmpl_lantern", lambda m: bp.lantern_geo(m, 0, 0, 0, 1.0))
	counts = {}

	def put(kind, x, z, y, scale=1.0, face=None, tag=""):
		face = face or (rng.uniform(-1, 1), rng.uniform(-1, 1))
		DRESS.append({"kind": kind, "x": x, "y": y, "z": z, "face": face, "scale": scale, "tag": tag})
		ob = bpy.data.objects.new(f"D_{kind}{counts.get(kind, 0)}", meshes[kind])
		sc = scale * (1.6 if kind == "bush" else 1.0)  # bushes read 3-5 studs across, as in the reference
		ob.matrix_world = bp.place(x, z, y, face) @ Matrix.Scale(sc, 4)
		col.objects.link(ob)
		counts[kind] = counts.get(kind, 0) + 1

	polys = {p["key"]: piece_poly(p) for p in PIECES if p["key"] not in ("carpet",)}
	cx, cz = PIECE["court"]["pos"]

	def free(x, z, m=1.0, allow=()):
		b, r = bearing(x, z)
		t, o = x * F[0] + z * F[1], x * R[0] + z * R[1]
		if r < 28.5 or r > plateau.rim(b) - 2.5 - 3 * plateau.bank(b):
			return False
		if 25 < t < 96 and abs(o) < 8.5 + m:
			return False  # the carpet
		if abs(r - (plateau.rim(b) - plateau.lane_inset(b))) < 1.4 + m:
			return False  # the runner lane
		if "court" not in allow and math.hypot(x - cx, z - cz) < COURT_R + 4 + m:
			return False
		if GAP[0] - 3 < b < GAP[1] + 3 and r > 92:
			return False  # the Race Start approach
		for k, poly in polys.items():
			if k in allow:
				continue
			if _inside((x, z), poly) or poly_gap([(x, z)], poly) < m + 0.5:
				return False
		return True

	# sakura bushes along the rim, between the railing and the lane
	for b in np.arange(-180, 180, 1.0):
		r = plateau.rim(b)
		step = max(1, int(round(math.degrees(8.0 / r))))
		if int(b + 180) % step:
			continue
		rr = r - 3.3 - 3.0 * plateau.bank(b)
		x, z = polar(b, rr)
		if GAP[0] - 3 < b < GAP[1] + 3:
			continue
		if all(not _inside((x, z), pp) and poly_gap([(x, z)], pp) > 1 for pp in polys.values()) and math.hypot(x - cx, z - cz) > COURT_R + 5:
			put("bush", x, z, TOP + BANK_H * plateau.bank(b) * 0.9, rng.uniform(0.7, 0.95), tag="rim")
	# round the stalls, boards, pedestals and terraces: a bush at each side, a bed in front of the stalls
	for key in ("index", "market", "shop", "quests", "team", "items", "boards", "peds", "boss", "world", "best", "sensei"):
		p = PIECE[key]
		x, z = p["pos"]
		n = math.hypot(x, z)
		f = (-x / n, -z / n)
		lat = (f[1], -f[0])
		w, d = p["w"], p["d"]
		if p["shape"] == "circle":
			spots = [(s * (w / 2 + 2.6), 0) for s in (-1, 1)]
		else:
			spots = [(s * (w / 2 + 2.6), dd) for s in (-1, 1) for dd in (-d / 2 + 1.5, d / 2 - 1.5)]
		for a, bb in spots:
			px, pz = x + lat[0] * a - f[0] * bb, z + lat[1] * a - f[1] * bb
			if free(px, pz, 0.8):
				put("bush", px, pz, TOP, rng.uniform(1.1, 1.7), tag="stall")
		if key in ("index", "market", "shop", "team", "items", "quests"):
			for s in (-1, 1):
				px, pz = x + lat[0] * s * (w / 2 - 4.5) + f[0] * (d / 2 + 5.5), z + lat[1] * s * (w / 2 - 4.5) + f[1] * (d / 2 + 5.5)  # the kit bed is 8.6 x 4.5
				if free(px, pz, 2.5):
					put("bed", px, pz, TOP, 1.0, face=f, tag="stall")
	# carpet edges (between its lanterns) and its banners
	isl = [polys["isl_l"], polys["isl_r"]]
	for t in np.arange(36.0, 92.0, 8.0):
		for sgn in (-1, 1):
			x, z = tf(t, sgn * 11.0)
			if min(poly_gap([(x, z)], pp) for pp in isl) > 0.8 and not any(_inside((x, z), pp) for pp in isl):
				put("bush", x, z, TOP, rng.uniform(0.9, 1.3), tag="carpet")
	for t in (36.0, 88.0):
		for sgn in (-1, 1):
			x, z = tf(t, sgn * 12.8)
			if min(poly_gap([(x, z)], pp) for pp in isl) > 0.5:
				put("banner", x, z, TOP, 1.0, face=(-F[0], -F[1]), tag="carpet")
	# on the sakura islands
	for key in ("isl_l", "isl_r"):
		x, z = PIECE[key]["pos"]
		for k in range(7):
			a = k / 7 * math.tau + 0.3
			put("bush", x + 5.6 * math.cos(a), z + 5.6 * math.sin(a), TOP + 1.05, rng.uniform(0.7, 1.0), tag="island")
	# the spawn ring: lanterns, beds, bushes, two crystals (reference: crystals either side of the spawn)
	for k in range(8):
		b = -157.5 + k * 45
		x, z = polar(b, 31)
		if free(x, z, 1.0):
			put("lantern", x, z, TOP, 1.0, tag="spawn")
		x, z = polar(b + 22.5, 34)
		if free(x, z, 2.5):
			put("bed", x, z, TOP, 1.0, face=(-x, -z), tag="spawn")
	for b in np.arange(-170, 180, 20.0):
		x, z = polar(b, 23.5)
		if abs(b) > 18:
			put("bush", x, z, TOP + 0.8, rng.uniform(0.8, 1.1), tag="spawn")
	for sgn in (-1, 1):
		x, z = polar(sgn * 75, 17)
		put("crystal", x, z, TOP + 1.6, 1.0, tag="spawn")
	# the altar court: crystals on its floor, bushes and banners round its rim, bushes inside its wall
	face_c = (-cx / math.hypot(cx, cz), -cz / math.hypot(cx, cz))
	lat_c = (face_c[1], -face_c[0])

	def court_pt(a_deg, r):
		a = math.radians(a_deg)  # 0 = toward the spawn, + to the court's right
		ox, oy = r * math.sin(a), r * math.cos(a)
		return cx + lat_c[0] * ox + face_c[0] * oy, cz + lat_c[1] * ox + face_c[1] * oy

	for a in (-58, 58, -125, 125):
		x, z = court_pt(a, COURT_R - 7)
		put("crystal", x, z, COURT_Y, 1.4, tag="court")
	for a in np.arange(-150, 151, 12.0):
		if abs(a) < 40:
			continue
		x, z = court_pt(a, COURT_R + 6.5)
		b, r = bearing(x, z)
		if r < plateau.rim(b) - plateau.lane_inset(b) - 2.2:
			put("bush", x, z, TOP, rng.uniform(1.1, 1.6), tag="court_rim")
	for a in (-36, 36, -100, 100):
		x, z = court_pt(a, COURT_R + 2.0)
		put("banner", x, z, TOP, 1.2, face=(cx - x, cz - z), tag="court")
	for a in np.arange(-160, 161, 20.0):
		if abs(a) < 45:
			continue
		x, z = court_pt(a, COURT_R - 3)
		put("bush", x, z, COURT_Y, rng.uniform(1.0, 1.4), tag="court_floor")
	# the inner ring round the central plaza (reference): lanterns every 30 degrees, bushes between, gaps at the carpet
	for b in np.arange(-165, 180, 30.0):
		x, z = polar(b, 58)
		if free(x, z, 1.0):
			put("lantern", x, z, TOP, 1.0, tag="inner")
	for b in np.arange(-172.5, 180, 7.5):
		x, z = polar(b, 58)
		if int(round(b / 7.5)) % 4 and free(x, z, 0.6):
			put("bush", x, z, TOP, rng.uniform(0.8, 1.1), tag="inner")
	# planter islands with a small sakura in the open paving
	planters = 0
	for b, r in ((-68, 64), (-100, 72), (-140, 84), (-60, 165), (-125, 120), (-150, 140), (-95, 178), (-160, 105), (145, 92), (160, 120), (-30, 136)):
		x, z = polar(b, r)
		if not free(x, z, 6.5):
			continue
		m = M(f"D_planter{planters}", bp.place(x, z, TOP))
		m.cyl(5.2, 0.9, (0, 0, 0), "stone2", n=16)
		m.cyl(4.7, 0.2, (0, 0, 0.9), "sakura_island", n=16)
		m.build(col)
		DRESS.append({"kind": "tree", "x": x, "y": TOP + 0.9, "z": z, "face": (-x, -z), "scale": 1.0, "tag": "planter", "h": 13.0})
		t = bp.sakura(x, z, 5.5, 13, f"D_planter_tree{planters}")
		t.matrix = bp.place(x, z, TOP + 0.9)
		t.build(col)
		for k in range(4):
			a = k / 4 * math.tau + 0.4
			put("bush", x + 3.4 * math.cos(a), z + 3.4 * math.sin(a), TOP + 1.0, 0.7, tag="planter")
		planters += 1
	counts["planter"] = planters
	# rocks at the cliff foot; small torii on the ridge; lily pads in the waterfall pools
	for b in np.arange(-178, 180, 7.0):
		if -6 < b < 118:
			continue
		x, z = polar(b + rng.uniform(-2, 2), plateau.rim(b) + rng.uniform(1.0, 3.0))
		put("rock", x, z, terrain.sample(x, z) - 0.3, rng.uniform(1.4, 2.6), tag="ring")
	for b in (-160.0, -122.0, -86.0, -56.0, -24.0, 140.0, 168.0):
		best = None
		for u in np.arange(2, 50, 1.0):
			x, z = polar(b, plateau.rim(b) + u)
			y = terrain.sample(x, z)
			if best is None or y > best[2]:
				best = (x, z, y)
		x, z, y = best
		if roads_all.dist([(x, z)])[0] > 8 and y > TOP + 4:
			put("torii", x, z, y - 0.4, 1.0, face=(-x, -z), tag="ridge")
	for b in (-100.0, -150.0):
		px, pz = polar(b, plateau.rim(b) - 7)
		for k in range(6):
			a = k / 6 * math.tau + 0.4
			put("lily", px + 4.2 * math.cos(a), pz + 4.2 * math.sin(a), TOP + 0.3, rng.uniform(0.9, 1.3), tag="pool")
	# lanterns at the terrace stair feet and the court stair head
	for key in ("boss", "world"):
		p = PIECE[key]
		x, z = p["pos"]
		n = math.hypot(x, z)
		f = (-x / n, -z / n)
		lat = (f[1], -f[0])
		for sgn in (-1, 1):
			dd = p["d"] / 2 + TERRACE_TOP[key] + 2
			half = (20 if key == "boss" else 14) / 2 + 3.5  # beside the stairs: the kit lantern is 4.25 wide
			px, pz = x + lat[0] * sgn * half + f[0] * dd, z + lat[1] * sgn * half + f[1] * dd
			if free(px, pz, 0.8, allow=(key,)):
				put("lantern", px, pz, TOP, 1.0, tag="stairfoot")
	for sgn in (-1, 1):
		x, z = court_pt(sgn * 31, COURT_R + 5)
		put("lantern", x, z, TOP, 1.0, tag="court")
	return {"bushes": counts.get("bush", 0), "flower_beds": counts.get("bed", 0), "rocks": counts.get("rock", 0), "banners": counts.get("banner", 0),
		"ridge_torii": counts.get("torii", 0), "crystals": counts.get("crystal", 0), "lily_pads": counts.get("lily", 0), "lanterns": counts.get("lantern", 0),
		"planter_trees": counts.get("planter", 0)}


def txt(col, bp, body, matrix, size, material, name):
	import bpy
	from mathutils import Matrix

	cu = bpy.data.curves.new(name, "FONT")
	cu.body, cu.size, cu.align_x, cu.align_y, cu.extrude = body, size, "CENTER", "CENTER", 0.08
	cu.materials.append(bp.mat(material))
	ob = bpy.data.objects.new(name, cu)
	ob.matrix_world = matrix @ Matrix.Rotation(math.pi / 2, 4, "X")
	col.objects.link(ob)
	return ob


def header(col, bp, M, title, x, z, h, name):
	"""A floating service header (Shared/PlazaHeader stand-in): emblem over the title, facing the spawn."""
	from mathutils import Matrix

	mx = bp.place(x, z, TOP, (-x, -z))
	txt(col, bp, title, mx @ Matrix.Translation((0, 0, h)), 3.0, "hdr_t", name)
	e = M(name + "_emblem", mx)
	e.local = Matrix.Translation((0, 0, h + 3.2)) @ Matrix.Rotation(math.pi / 2, 4, "X") @ Matrix.Rotation(math.pi / 4, 4, "Z")
	e.box((2.0, 2.0, 0.3), (0, 0, 0), "hdr_e")
	e.local = Matrix.Identity(4)
	e.build(col)


def figure(bp, col, name, matrix, height, colours):
	m = bp.M(name, matrix)
	s = height / 5.6
	legs, top = colours
	skin = "skin" if "skin" in bp.PAL else "paper"
	for q in (-1, 1):
		m.box((0.95 * s, 1 * s, 2 * s), (q * 0.5 * s, 0, 1 * s), legs)
		m.box((0.9 * s, 0.9 * s, 2 * s), (q * 1.48 * s, 0, 3 * s), skin)
	m.box((2 * s, 1.1 * s, 2 * s), (0, 0, 3 * s), top)
	m.box((1.4 * s, 1.4 * s, 1.4 * s), (0, 0, 4.7 * s), skin)
	m.build(col)


def _w2_sky(scene, bp):
	import bpy

	world = bpy.data.worlds.new("W2Sky")
	world.use_nodes = True
	nt = world.node_tree
	bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
	tc = nt.nodes.new("ShaderNodeTexCoord")
	sep = nt.nodes.new("ShaderNodeSeparateXYZ")
	nt.links.new(tc.outputs["Generated"], sep.inputs[0])
	ramp = nt.nodes.new("ShaderNodeValToRGB")
	nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
	cr = ramp.color_ramp
	stops = [(0.0, "#FF9E70"), (0.08, "#E07A8A"), (0.3, "#7A5AA8"), (1.0, "#1E2458")]
	cr.elements[0].position, cr.elements[0].color = stops[0][0], bp.rgb(stops[0][1])
	cr.elements[1].position, cr.elements[1].color = stops[-1][0], bp.rgb(stops[-1][1])
	for pos, c in stops[1:-1]:
		cr.elements.new(pos).color = bp.rgb(c)
	nt.links.new(ramp.outputs[0], bg.inputs["Color"])
	bg.inputs["Strength"].default_value = 1.0
	scene.world = world
	sun = scene.objects["Sun"]
	sun.data.energy, sun.data.color = 2.6, bp.rgb("#FFB08A")[:3]
	sun.rotation_euler = (math.radians(78), 0, math.radians(120))


def _w2_set(col, bp):
	"""PlazaLook World 2: the rift on the Race Start axis and the five floating islands, pushed out past the ring where they
	would hang over the plateau or sit in the ridge (adjustments reported)."""
	from mathutils import Matrix

	M = bp.M
	ax = (-84 / _L, 78 / _L)
	c = (ax[0] * (_L + 95), 88, ax[1] * (_L + 95))
	rf = M("W2_Rift", bp.place(c[0], c[2], c[1] - 32, (-ax[0], -ax[1])))
	rf.hoop(32, (0, 0, 32), 4, "rock", n=22)
	rf.local = Matrix.Translation((0, 0, 32)) @ Matrix.Rotation(math.pi / 2, 4, "X")
	rf.cyl(29, 0.6, (0, 0, -0.3), "rift2", n=40)
	rf.cyl(18, 0.4, (0, 0, -0.9), "rift1", n=40)
	rf.local = Matrix.Identity(4)
	rf.hoop(29.5, (0, -0.8, 32), 1.0, "rift3", n=40)
	rf.build(col)
	for i, (x, z, top, r) in enumerate(W2_ISLANDS_DRAFT):
		m = M(f"W2_Island{i}", bp.place(x, z, top))
		m.cyl(r, 1.5, (0, 0, -1.5), "grass", n=10)
		m.cyl(r, r * 1.3, (0, 0, -1.5 - r * 1.3), "rock", n=10, r2=r * 0.15)
		if i % 2 == 0:
			bp.lantern_geo(m, 0, 0, 0, 1.0)
		m.build(col)


W2_ISLANDS = [(-124, -34, 50, 15), (120, 46, 62, 12), (26, 140, 56, 17), (-46, -136, 66, 13), (-150, 30, 78, 10)]  # PlazaLook.Islands
W2_ISLANDS_DRAFT = []
W2_ISLAND_NOTES = []


def place_w2_islands(plateau, terrain):
	W2_ISLANDS_DRAFT.clear()
	W2_ISLAND_NOTES.clear()
	for x, z, top, r in W2_ISLANDS:
		b, d = bearing(x, z)
		rim = plateau.rim(b)
		nx, nz = x, z
		why = []
		if d < rim + r + 6:
			nd = rim + r + 8
			nx, nz = polar(b, nd)
			why.append(f"over the plateau (rim {rim:.0f}): moved out to {nd:.0f}")
		under = max(terrain.sample(nx + dx, nz + dz) for dx in (-r, 0, r) for dz in (-r, 0, r))
		ntop = top
		if top - r * 1.3 - 1.5 < under + 10:
			ntop = under + 10 + r * 1.3 + 1.5
			why.append(f"its underside would sit in the ridge (ground {under:.0f}): top {top} -> {ntop:.0f}")
		W2_ISLANDS_DRAFT.append((round(nx, 1), round(nz, 1), round(ntop, 1), r))
		W2_ISLAND_NOTES.append({"from": [x, z, top], "to": [round(nx, 1), round(nz, 1), round(ntop, 1)], "why": "; ".join(why) or "unchanged"})


# ---------------------------------------------------------------------------------------------------------------------------
# Cameras, measurements
# ---------------------------------------------------------------------------------------------------------------------------
def aim(cam, eye, look, fov=70):
	from mathutils import Vector

	e, l = Vector((eye[0], -eye[2], eye[1])), Vector((look[0], -look[2], look[1]))
	cam.data.type = "PERSP"
	cam.location = e
	cam.rotation_euler = (l - e).to_track_quat("-Z", "Y").to_euler()
	cam.data.angle_y = math.radians(fov)
	cam.data.clip_start = 0.5


def render(out, name):
	import bpy

	bpy.context.scene.render.filepath = os.path.join(out, name + ".jpg")
	bpy.ops.render.render(write_still=True)
	print("SHOT", name, flush=True)


def join_cam():
	return (-F[0] * JOIN_BACK, SPAWN_TOP + ROOT_H + JOIN_UP, -F[1] * JOIN_BACK), (0, SPAWN_TOP + JOIN_HEAD, 0)


ARRIVAL_KEYS = [((-30, 75, -80), (0, 5, 0)), ((-140, 28, 130), (-84, 16, 78)), ((-40, 14, 37), (0, 4, 0))]  # Client/ArrivalFlow keys 1, 3, 5


def ref_cam():
	"""Roughly the reference's camera: high 3/4 from behind the altar court, looking toward Race Start."""
	e, l = tf(-255, -18), tf(8, -18)
	return (e[0], 225.0, e[1]), (l[0], -15.0, l[1])


def targets():
	gx, gz = PIECE["race"]["pos"]
	bx, bz = PIECE["boss"]["pos"]
	wb, wd = bearing(*PIECE["world"]["pos"])
	wx, wz = polar(wb, wd + WP_PORTAL_BACK)
	tb, tw = TERRACE_TOP["boss"], TERRACE_TOP["world"]
	return {
		"Race Start gate": ((gx, gz), 46.0, TOP, TOP + 40.0, ("P_race", "P_pad")),
		"Boss Gate": ((bx, bz), 36.0, TOP + tb, TOP + tb + 30.0, ("P_boss_gate",)),
		"World Portal": ((wx, wz), 35.5, TOP + tw, TOP + tw + 34.0, ("P_world_gate",)),
	}


def visibility(scene, cam, eye, look):
	import bpy
	from bpy_extras.object_utils import world_to_camera_view
	from mathutils import Vector

	aim(cam, eye, look)
	bpy.context.view_layer.update()
	deps = bpy.context.evaluated_depsgraph_get()
	e = Vector((eye[0], -eye[2], eye[1]))
	out = {}
	for name, ((x, z), w, y0, y1, own) in targets().items():
		d = Vector((x - eye[0], z - eye[2])).normalized()
		r = Vector((d.y, -d.x))
		n, framed, seen, cover = 11, 0, 0, {}
		for i in range(n):
			for j in range(n):
				u, v = (i + 0.5) / n - 0.5, (j + 0.5) / n
				p = Vector((x + r.x * u * w, -(z + r.y * u * w), y0 + (y1 - y0) * v))
				c = world_to_camera_view(scene, cam, p)
				if not (0 <= c.x <= 1 and 0 <= c.y <= 1 and c.z > 0):
					continue
				framed += 1
				dist = (p - e).length
				hit, loc, _n, _i, ob, _m = scene.ray_cast(deps, e, (p - e).normalized(), distance=dist - 0.5)
				if hit and not ob.name.startswith(own) and (loc - e).length < dist - 3.0:
					cover[ob.name] = cover.get(ob.name, 0) + 1
				else:
					seen += 1
		out[name] = {"in_frame_pct": round(100 * framed / n / n), "seen_pct": round(100 * seen / n / n), "cover": dict(sorted(cover.items(), key=lambda kv: -kv[1])[:3])}
		# whole in frame: every vertex of the target's own meshes (the grid samples cell centres, so it can miss an edge)
		vs = [ob.matrix_world @ v.co for ob in bpy.data.objects if ob.type == "MESH" and ob.name.startswith(own) for v in ob.data.vertices]
		cs = [world_to_camera_view(scene, cam, v) for v in vs]
		inside = sum(1 for c in cs if 0 <= c.x <= 1 and 0 <= c.y <= 1 and c.z > 0)
		out[name]["mesh_vertices_in_frame_pct"] = round(100 * inside / max(1, len(cs)), 1)
		out[name]["mesh_margin_px"] = round(min(min(min(c.x, 1 - c.x) * scene.render.resolution_x, min(c.y, 1 - c.y) * scene.render.resolution_y) for c in cs), 1) if cs else None
	return out


def track_views(roads):
	"""8 race-camera eyes on Track 1 round the hub: the runner on its lane (10 right of the centre line), the camera 12.5 back
	from the runner's head toward the road side and JOIN_UP over its root, the player having turned it to look at the hub."""
	w = np.array(roads.tracks[0]["Waypoints"])
	picks = [(-118, 40), (-118, -90), (-75, -185), (20, -200), (110, -200), (190, -175), (210, 10), (20, 216)]
	out = []
	for px, pz in picks:
		i = int(np.argmin(np.hypot(w[:, 0] - px, w[:, 2] - pz)))
		a, b = w[max(i - 1, 0)], w[min(i + 1, len(w) - 1)]
		fwd = np.array([b[0] - a[0], b[2] - a[2]])
		fwd /= np.linalg.norm(fwd)
		right = np.array([-fwd[1], fwd[0]])  # Roblox: right of heading (fx, fz) is (-fz, fx)
		root = np.array([w[i][0], w[i][2]]) + right * LANE_OFFSET
		y = w[i][1] + ROOT_H
		to_hub = -root / np.linalg.norm(root)
		eye = root - to_hub * JOIN_BACK
		out.append({"at": [round(float(root[0]), 1), round(float(root[1]), 1)], "eye": (float(eye[0]), y + JOIN_UP, float(eye[1])), "look": (0.0, 18.0, 0.0)})
	return out


def visible_slopes(scene, terrain, eye):
	import bpy
	from mathutils import Vector

	deps = bpy.context.evaluated_depsgraph_get()
	e = Vector((eye[0], -eye[2], eye[1]))
	Y = terrain.Y
	best = {"window_out": 0.0, "window_any": 0.0, "local_out": 0.0, "cells": 0, "visible": 0, "inner_visible": 0, "window_at": None}
	ii, jj = np.nonzero((Y > GROUND + 0.5) & (terrain.u > 0))
	sel = (ii % 2 == 0) & (jj % 2 == 0)
	for i, j in zip(ii[sel], jj[sel]):
		x, z, y = terrain.X[i, j], terrain.Z[i, j], Y[i, j]
		if math.hypot(x - eye[0], z - eye[2]) > 520:
			continue
		best["cells"] += 1
		p = Vector((x, -z, y + 0.4))
		d = (p - e).length
		hit, *_ = scene.ray_cast(deps, e, (p - e).normalized(), distance=d - 1.0)
		if hit:
			continue
		best["visible"] += 1
		wv = terrain.window[i, j]
		if not terrain.outward[i, j]:
			best["inner_visible"] += 1
		if not np.isnan(wv):
			best["window_any"] = max(best["window_any"], float(wv))
			if terrain.outward[i, j] and wv > best["window_out"]:
				best["window_out"] = float(wv)
				best["window_at"] = [round(float(x)), round(float(z)), round(float(y))]
		if terrain.outward[i, j]:
			best["local_out"] = max(best["local_out"], float(terrain.local[i, j]))
	return {k: (round(v, 1) if isinstance(v, float) else v) for k, v in best.items()}


def piece_clearances(col, roads_by_world):
	"""Min plan distance of every built hub object's vertices to each world's roads (outer wall face)."""
	groups = {}
	for ob in col.objects:
		if ob.type != "MESH" or ob.name.startswith(("Ctx_", "T_Terrain")):
			continue
		key = ob.name.split("_")[1] if ob.name.startswith("P_") else ob.name
		if ob.name.startswith("T_Tree"):
			key = "ring trees"
		if ob.name.startswith("W2_"):
			key = "W2 rift and islands"
		if ob.name.startswith("D_"):
			key = "decor: " + ob.name[2:].rstrip("0123456789")
		mw = ob.matrix_world
		pts = np.array([(v[0], -v[1]) for v in (mw @ vv.co for vv in ob.data.vertices)])
		groups.setdefault(key, []).append(pts)
	out = {}
	for key, arrs in groups.items():
		pts = np.concatenate(arrs)
		out[key] = {f"w{w}": round(float(r.dist(pts).min()), 1) for w, r in roads_by_world.items()}
	return out


# ---------------------------------------------------------------------------------------------------------------------------
# Plan render, comparison
# ---------------------------------------------------------------------------------------------------------------------------
PLAN_Y = 140.0


def plan_shot(out, name, cam, col, world):
	import bpy
	from mathutils import Matrix, Vector

	import build_plaza as bp

	bp.GLOW.update(lab_white=("#FFFFFF", 1.0), lab_ink=("#15131A", 1.0), lab_cyan=("#22E0FF", 1.0), lab_yellow=("#FFE14A", 1.0))
	theta = math.atan2(-F[0], -F[1])  # camera up = Blender (F.x, -F.z): the player's ahead points up
	extra = []
	g = bp.M("TOP_marks")

	def label(body, x, z, size=5.0, mat_="lab_white"):
		cu = bpy.data.curves.new("lab", "FONT")
		cu.body, cu.size, cu.align_x, cu.align_y = body, size, "CENTER", "CENTER"
		cu.materials.append(bp.mat(mat_))
		ob = bpy.data.objects.new("TOP_lab", cu)
		ob.location = Vector((x, -z, PLAN_Y))
		ob.rotation_euler = (0, 0, theta)
		ob.visible_shadow = False
		col.objects.link(ob)
		extra.append(ob)
		lines = body.split("\n")
		wid = max(len(s) for s in lines) * size * 0.62 + 2
		hei = len(lines) * size * 1.25 + 1.2
		g.box((wid, hei, 0.2), (x, -z, PLAN_Y - 1), "lab_ink", rot=Matrix.Rotation(theta, 3, "Z"))

	moved = {"pad": tf(124, 14), "sensei": tf(80, 36), "best": tf(70, -44), "boss": tf(84, -76), "race": tf(100, 0)}
	for p in PIECES:
		if p["key"] == "carpet":
			continue
		x, z = p["pos"]
		b, d = bearing(x, z)
		short = p["label"].replace(" terrace", "").replace("Gamepass pedestals", "Pedestals").replace("Summon altar court", "Summon court")
		label(f"{short}\n{b:+.0f} / {d:.0f}", *moved.get(p["key"], (x, z)), 4.6)
	label("SPAWN", *tf(-14, 0), 4.6, "lab_cyan")
	label("TRACK 1 (first straight)", -150, -20, 5, "lab_yellow")
	label("x -94 edge", *tf(30, 82), 3.6, "lab_yellow")
	sx, sz = tf(-200, 60)
	g.local = Matrix.Translation((sx, -sz, PLAN_Y)) @ Matrix.Rotation(theta, 4, "Z")
	g.box((50, 1.6, 0.2), (0, 0, 0), "lab_white")
	g.local = Matrix.Identity(4)
	label("50 studs", *tf(-206, 60), 4.0)
	label(f"WORLD {world}  SAKURA DOJO HUB  layout draft 2 (blockout)\nahead (Race Start) up; right = player's right\nangle (+ right) / distance from spawn", *tf(190, -150), 4.6)
	extra.append(g.build(col))
	extra[-1].visible_shadow = False
	cam.data.type, cam.data.ortho_scale = "ORTHO", 500.0
	cx, cz = tf(-38, -45)
	cam.location = Vector((cx, -cz, 600))
	cam.rotation_euler = (0, 0, theta)
	cam.data.clip_end = 2000
	sun = bpy.data.objects["Sun"]
	sun.data.use_shadow = False
	hide = [o for o in bpy.data.objects if o.name.startswith("Ctx_Player")]
	for o in hide:
		o.hide_render = True
	render(out, name)
	sun.data.use_shadow = True
	for o in hide:
		o.hide_render = False
	for o in extra:
		bpy.data.objects.remove(o)


def compare(out):
	"""w1_vs_reference.jpg: the owner's reference (left) beside w1_refview (right), each 960 x 540."""
	import bpy

	ref = os.environ.get("HUB_REF", REF)
	if not os.path.exists(ref):
		print("COMPARE skipped: no reference at", ref)
		return
	cells = []
	for path in (ref, os.path.join(out, "w1_refview.jpg")):
		img = bpy.data.images.load(path)
		img.scale(960, 540)
		px = np.empty(960 * 540 * 4, np.float32)
		img.pixels.foreach_get(px)
		cells.append(px.reshape(540, 960, 4))
	gap = np.ones((540, 12, 4), np.float32)
	full = np.concatenate([cells[0], gap, cells[1]], 1)
	o = bpy.data.images.new("compare", full.shape[1], full.shape[0])
	o.pixels.foreach_set(full.ravel())
	o.filepath_raw, o.file_format = os.path.join(out, "w1_vs_reference.jpg"), "JPEG"
	o.save()
	print("SHOT w1_vs_reference", flush=True)


# ---------------------------------------------------------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------------------------------------------------------
def layout_numbers(plateau, roads1):
	rows = []
	for p in PIECES:
		x, z = p["pos"]
		b, d = bearing(x, z)
		poly = piece_poly(p)
		gaps = {}
		for q in PIECES:
			if q is p or ({p["key"], q["key"]} & {"carpet"} and {p["key"], q["key"]} & {"race", "pad"}):
				continue
			gaps[q["key"]] = round(poly_gap(poly, piece_poly(q)), 1)
		nearest = min(gaps.items(), key=lambda kv: kv[1])
		worst_lane = min(plateau.rim(bearing(*v)[0]) - plateau.lane_inset(bearing(*v)[0]) - 0.6 - bearing(*v)[1] for v in poly)
		rows.append({
			"key": p["key"], "label": p["label"], "side": p["side"], "x": round(x, 1), "z": round(z, 1), "angle": round(b, 1), "dist": round(d, 1),
			"size": f"{p['w']:.0f} x {p['d']:.0f}" if p["shape"] == "rect" else f"r {p['w'] / 2:.0f}", "spec": p["spec"],
			"nearest": nearest, "lane_gap": round(worst_lane, 1), "road_footprint": round(float(roads1.dist(poly).min()), 1),
		})
	return rows


def write_md(out):
	reps = {}
	for w in (1, 2):
		path = os.path.join(out, f"report_w{w}.json")
		if os.path.exists(path):
			reps[w] = json.load(open(path))
	if 1 not in reps:
		return
	r1 = reps[1]
	L = []
	A = L.append
	A("# Sakura Dojo Hub: Blender layout draft 2 (blockout)")
	A("")
	A("Design doc 4.43 \"Sakura Dojo Hub\"; WORLD_REDESIGN_SPEC 4.5. Draft 2 follows the owner's review of 2026-11-30: \"Fill the track loop\" (the plateau")
	A("grows left and behind into Track 1's loop), pieces re-spaced to the reference, dense dressing, World Portal terrace at +6.")
	A("Script: `tools/blender/plaza/draft_sakura_hub.py` (`blender -b --factory-startup -P tools/blender/plaza/draft_sakura_hub.py -- --world 1|2 --out assets/hub_draft`).")
	A("Generated by the script; do not hand-edit. Frame: spawn (0, 0), facing (-0.7328, 0.6805), right (-0.6805, -0.7328); angle + to the right.")
	A("")
	A("## Renders")
	A("")
	A("- `w1_vs_reference.jpg`: the owner's reference (left) beside `w1_refview.jpg` (right), a high 3/4 view from behind the altar court.")
	A("- `w1_top.jpg` plan (ahead up), `w1_overview.jpg`, `w1_join.jpg` join camera, `w1_arrival_1..3.jpg` (ArrivalFlow keys 1, 3, 5),")
	A("  `w1_track_1..8.jpg` race camera on Track 1 looking at the hub; `w2_top.jpg`, `w2_join.jpg`, `w2_overview.jpg` (Rift Shrine palette).")
	A("")
	A("## Plateau")
	A("")
	pl = r1["plateau"]
	A(f"- Area {pl['area']:,} square studs vs draft 1 {pl['area_draft1']:,}: **x{pl['ratio']}**.")
	A(f"- Rim from the spawn: ahead {pl['ahead']}, behind {pl['behind']}, left {pl['left']}, right {pl['right']} (left-right width {pl['width']}).")
	A("- The rim runs out until it is BAND studs from a road (" + ", ".join(f"{b:+d}: {v}" for b, v in BAND_KNOTS) + "), capped at (" + ", ".join(f"{b:+d}: {v}" for b, v in RIM_KNOTS) + ").")
	A(f"- Proportions vs the reference (fraction of the left-right width): spawn terrace {52 / pl['width']:.2f} (ref ~0.17), altar court {2 * (COURT_R + 4) / pl['width']:.2f} (ref 0.35-0.40), Race Start gate {46 / pl['width']:.2f} (ref ~0.25), stalls {STALL_W / pl['width']:.2f} (ref 0.08-0.10).")
	A("")
	A("## How the road is built")
	A("")
	A("Track geometry is rebuilt from the game's own data: `tools/blender/world2/chain.py` (a Python port of `TrackBuilder.Layout`")
	A("and Main.server's chaining from `CHAIN_ORIGIN` (-118, 1, 80)) pointed at `src/shared/Tracks` (World 1) or `src/shared/Tracks/World2`.")
	A("Each centre-line segment is a box Width (40) wide plus the 2-stud wall on each side; clearance = plan distance to the wall's outer")
	A("face. Tracks 1-3 are built. World 1's Track 1 rings the hub on four sides; World 2's only passes the west side, so World 1 is")
	A("the binding case and the same plateau and ring are used in both worlds.")
	A("")
	A("## Positions (draft 2)")
	A("")
	A("| Piece | Side | World (x, z) | Angle / dist | Size | 4.5 start | Nearest piece (gap) | Lane gap | Road (footprint) |")
	A("|---|---|---|---|---|---|---|---|---|")
	for r in r1["pieces"]:
		A(f"| {r['label']} | {r['side']} | ({r['x']}, {r['z']}) | {r['angle']:+.0f} / {r['dist']:.0f} | {r['size']} | {r['spec']} | {r['nearest'][0]} ({r['nearest'][1]}) | {r['lane_gap']} | {r['road_footprint']} |")
	A("")
	A("No footprints overlap (a gap of -1.0 would mean one). The gate and pad touch by design. Lane gap: footprint to the runner lane's")
	A("near edge; negative = the lane runs under it (the gate, the pad and the Sensei's dais, where the lane crosses the Race Start approach).")
	A("")
	A("## Adjustments from 4.5")
	A("")
	for k, v in ADJUST.items():
		A(f"- **{PIECE[k]['label']}**: {v}")
	A("")
	A("## Ridge heights reached (over the floor top, y 1)")
	A("")
	A("Reached = highest terrain within 60 studs outside the rim. From +15 to +75 the ring is the mossy bank instead: a separate mound")
	A(f"inside the rim, {BANK_H:.0f} studs over the floor, carrying the railing (the terrain outside the rim there is road-side ground).")
	A("")
	A("| Angle | Rim | Desired | Reached | Road from rim |")
	A("|---|---|---|---|---|")
	for row in r1["ridge"]:
		A(f"| {row['angle']:+d} | {row['rim']} | {row['desired']} | {row['reached']} | {row['road']} |")
	A("")
	A("## Clearance to roads (plan, studs to the wall's outer face; rule: 2 or more; the pad's link is exempt)")
	A("")
	A("| Piece | World 1 roads | World 2 roads |")
	A("|---|---|---|")
	for k, v in sorted(r1["clearance"].items(), key=lambda kv: kv[1]["w1"]):
		A(f"| {k} | {v['w1']} | {v['w2']} |")
	A(f"| terrain (any cell over y -0.9) | {r1['terrain']['min_road_w1']} | {r1['terrain']['min_road_w2']} |")
	A("")
	A("## Outside slope seen from Track 1 (race camera)")
	A("")
	A(f"Rule: no visible terrain face steeper than {SLOPE_MAX:.0f} degrees over a rise of more than {SLOPE_RISE:.0f} studs. Window = the slope of the")
	A("steepest outward descent from a visible terrain point until it has dropped 20 studs (none if it reaches the ground first, a rise under 20).")
	A("Local = the steepest single 2-stud cell (information only). Outside = faces whose descent points away from the hub. Eye: runner on its lane")
	A(f"(+{LANE_OFFSET:.0f} right of the centre line), camera {JOIN_BACK} back toward the road side and {ROOT_H + JOIN_UP:.0f} over the road top")
	A("(Roblox default zoom; CAMERA_SPEC 1 leaves distance and pitch to the player), turned to look at the hub centre.")
	A("")
	A("| View | Runner at (x, z) | Terrain points in range / visible | Max window slope, outside | Max window, any face | Max local, outside | Inner-face points visible |")
	A("|---|---|---|---|---|---|---|")
	for i, v in enumerate(r1["track_views"], 1):
		s = v["slopes"]
		A(f"| track_{i} | ({v['at'][0]}, {v['at'][1]}) | {s['cells']} / {s['visible']} | {s['window_out']} | {s['window_any']} | {s['local_out']} | {s['inner_visible']} |")
	tt = r1["terrain"]
	A("")
	A(f"Whole ring (visible or not): max window slope on outside faces {tt['max_window_out']} degrees, max local outside {tt['max_local_out']} degrees.")
	A("")
	A("## Join view (grid method: 11 x 11 points on each target's front; in frame / seen)")
	A("")
	A("Mesh = share of the target's own mesh vertices inside the 16:9 frame, and the closest vertex's distance to the frame edge in pixels")
	A("at 1600 x 900 (negative = outside).")
	A("")
	A("| Target | World 1 grid | World 1 mesh (margin px) | World 2 grid | World 2 mesh (margin px) | Cover (World 1) |")
	A("|---|---|---|---|---|---|")
	j2 = reps.get(2, {}).get("join_view", {})
	for k, v in r1["join_view"].items():
		w2 = j2.get(k)
		g2 = (str(w2['in_frame_pct']) + '% / ' + str(w2['seen_pct']) + '%') if w2 else '-'
		m2 = f"{w2.get('mesh_vertices_in_frame_pct')}% ({w2.get('mesh_margin_px')})" if w2 else '-'
		A(f"| {k} | {v['in_frame_pct']}% / {v['seen_pct']}% | {v.get('mesh_vertices_in_frame_pct')}% ({v.get('mesh_margin_px')}) | {g2} | {m2} | {v['cover']} |")
	A("")
	A("## Arrival sweep")
	A("")
	for i, a in enumerate(r1["arrival"], 1):
		A(f"- arrival_{i}: eye {a['eye']} look {a['look']}; terrain under the eye y {a['ground']} ({a['note']})")
	A("")
	A("## Counts")
	A("")
	c = r1["counts"]
	A(f"- Sakura trees {c['trees']} + {c['planter_trees']} in planters, sakura bushes {c['bushes']}, lanterns {c['lanterns']}, flower beds {c['flower_beds']}, rocks {c['rocks']},")
	A(f"  banners {c['banners']}, ridge torii {c['ridge_torii']}, crystals {c['crystals']}, lily pads {c['lily_pads']}, outcrops {c['outcrops']}; plus 4 drones.")
	A("  Bushes, beds, rocks, banners, torii, crystals, lily pads and the extra lanterns are linked copies of one mesh each.")
	if 2 in reps and reps[2].get("w2_islands"):
		A("")
		A("## World 2 islands (PlazaLook.Islands)")
		A("")
		for n in reps[2]["w2_islands"]:
			A(f"- {n['from']} -> {n['to']}: {n['why']}")
	A("")
	A("## Does not fit / open questions")
	A("")
	for q in r1["problems"]:
		A(f"- {q}")
	A("")
	text = "\n".join(L) + "\n"
	with open(os.path.join(out, "report.md"), "w") as f:
		f.write(text)
	print("WROTE", os.path.join(out, "report.md"))


KIT = os.path.join(ROOT, "assets", "hub_pieces", "dressing", "export_manifest_w{}.json")
FAR_TAGS = ("rim", "court_rim", "inner")  # owner D3: the cheap far bush on the outer and inner rings; the detailed ones near paths and stalls


def kit_key(rec, world, k):
	"""HubPieceAssets key and scale of a recorded draft instance (None: not exported)."""
	kind, tag = rec["kind"], rec["tag"]
	if kind == "tree":
		h = rec["h"]
		key = "SakuraTreeC" if h >= 18 else ("SakuraTreeA" if h >= 13 else "SakuraTreeB")
		return key, round(min(1.4, max(0.7, h / {"SakuraTreeA": 14.27, "SakuraTreeB": 10.79, "SakuraTreeC": 17.2}[key])), 2)
	if kind == "bush":
		if tag in FAR_TAGS:
			return "SakuraBushFar", 1.0
		# detailed bushes sized to the room they have: A by the stalls, islands, planters and spawn; B along the carpet; C on the open court floor
		if tag == "court_floor":
			return "SakuraBushC", 1.0
		if tag == "carpet":
			return "SakuraBushB", 1.0
		if tag == "stall":
			return ("SakuraBushA", "SakuraBushB")[k % 2], 1.0
		return "SakuraBushA", 1.0
	if kind == "lantern":
		if tag in ("spawn", "inner"):
			return "LampPost", 1.0
		return ("StoneLanternB" if tag == "rim" else "StoneLanternA"), 1.0
	if kind == "rock":
		sc = rec["scale"]
		return ("RockSetA" if sc < 1.8 else ("RockSetB" if sc < 2.2 else "RockSetC")), 1.0
	if kind == "crystal":
		return ("CrystalClusterL" if world == 1 else "CrystalClusterI"), 1.0
	if kind == "komainu":
		return "Komainu" + rec["side"], 1.0
	return {"bed": ("FlowerBed", 1.0), "banner": ("CrestBanner", 1.0), "torii": ("RidgeTorii", 1.0), "waterfall": ("WaterfallStrip", rec["scale"]),
		"pool": ("LilyPool", 1.0), "lily": None}.get(kind)


def yaw_of(face):
	"""Degrees about +Y (CFrame.Angles(0, rad(Yaw), 0)) that turn a piece whose front faces -Z to face the (x, z) direction."""
	return round(math.degrees(math.atan2(-face[0], -face[1])), 1)


LANE_STAIRS = "/tmp/claude-1000/-home-dev-Anime-Run/1dbeaf22-0de7-45a4-bcdc-4637a2b9bfe6/scratchpad/hub/hub_lane_stairs_w{}.json"  # env HUB_LANE_STAIRS overrides


def footprint(part_boxes, x, z, yaw, sc):
	"""World (x, z) corners of a kit piece's part boxes at Pos / Yaw / Scale (Roblox: CFrame.Angles(0, yaw, 0))."""
	c, s_ = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
	pts = []
	for size, cen in part_boxes:
		for ax in (-0.5, 0.5):
			for az in (-0.5, 0.5):
				lx, lz = (cen[0] + ax * size[0]) * sc, (cen[2] + az * size[2]) * sc
				pts.append((x + lx * c + lz * s_, z - lx * s_ + lz * c))
	return pts


def _hull(pts):
	pts = sorted(set(pts))
	if len(pts) < 3:
		return pts
	cross = lambda o, a, b: (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
	lo, hi = [], []
	for p_ in pts:
		while len(lo) >= 2 and cross(lo[-2], lo[-1], p_) <= 0:
			lo.pop()
		lo.append(p_)
	for p_ in reversed(pts):
		while len(hi) >= 2 and cross(hi[-2], hi[-1], p_) <= 0:
			hi.pop()
		hi.append(p_)
	return lo[:-1] + hi[:-1]


def export_dressing(world, out, plateau, roads_both, terrain=None):
	"""dressing_w<n>.json: every dressing instance as { Key, Pos = {x, y, z} (foot centre, Roblox world studs), Yaw, Scale, Group },
	checked: 2+ studs from every road (both worlds), off the lane, the carpet and the stairs (floor-level pieces)."""
	man = json.load(open(KIT.format(world)))["Pieces"]
	ls = json.load(open(os.environ.get("HUB_LANE_STAIRS", LANE_STAIRS).format(world)))
	lane = np.array(ls["LanePath"], float)
	lane_a, lane_b = lane, np.roll(lane, -1, 0)  # a closed loop
	lane_half = ls["LaneWidth"] / 2
	stairs = [_hull([tuple(q) for q in box]) for box in ls["StairBoxes"]]
	carpet = [tf(27, -7), tf(27, 7), tf(94, 7), tf(94, -7)]

	def edge_pts(poly, step=0.5):
		out_ = []
		for i in range(len(poly)):
			a, b = poly[i - 1], poly[i]
			n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / step))
			out_ += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(n)]
		return np.array(out_)

	def lane_gap(poly):
		q = edge_pts(poly)
		ab = lane_b - lane_a
		t = np.clip((((q[:, None, :] - lane_a[None]) * ab[None]).sum(2)) / np.maximum((ab**2).sum(1), 1e-9)[None], 0, 1)
		d = np.hypot(*(q[:, None, :] - lane_a[None] - t[..., None] * ab[None]).transpose(2, 0, 1)).min()
		if any(_inside(tuple(v), poly) for v in lane[:: 1]):
			return -1.0
		return float(d) - lane_half

	def check(key, x, z, yaw, sc, tag):
		# both the kit frame and the glTF import's 180-degree turn (PlazaDressing IMPORT_TURN): an off-centre box covers both sides
		boxes = [(pt["Size"], pt["Center"]) for pt in man[key]["Parts"].values()]
		boxes += [(sz, [-c[0], c[1], -c[2]]) for sz, c in boxes]
		poly = _hull(footprint(boxes, x, z, yaw, max(sc, 1.0)))  # never smaller than the unscaled kit box (the game's check may not scale)
		d = float(roads_both.dist(poly).min())
		if d < CLEAR:
			return f"{d:.1f} from a road"
		if key not in ("RailingSegment", "RailingPost"):
			g = lane_gap(poly)
			if g < 0.5:
				return f"on the runner lane ({g:.1f})"
		if poly_gap(poly, carpet) < 0.5:
			return "on the carpet"
		for st in stairs:
			if poly_gap(poly, st) < 0.5:
				return "on a stair"
		return None
	polys = {p["key"]: piece_poly(p) for p in PIECES if p["key"] not in ("carpet",)}
	out_rows, dropped, nudged, k = [], [], [], 0
	recs = list(DRESS)
	# the railing as kit segments (8 long) and posts at the joints, along the drafted rail polyline
	run = []
	for x, y, z, gap in RAIL + [(None, None, None, True)]:
		if gap or x is None:
			if len(run) > 1:
				acc, last = 0.0, run[0]
				recs.append({"kind": "post", "x": last[0], "y": last[1], "z": last[2], "face": (0, 1), "scale": 1.0, "tag": "railing"})
				for q in run[1:]:
					acc += math.hypot(q[0] - last[0], q[2] - last[2])
					if acc >= 8.0 or q is run[-1]:
						a0 = recs[-1]
						mx, mz = (a0["x"] + q[0]) / 2, (a0["z"] + q[2]) / 2
						dx, dz = q[0] - a0["x"], q[2] - a0["z"]
						ln = math.hypot(dx, dz)
						recs.append({"kind": "segment", "x": mx, "y": (a0["y"] + q[1]) / 2, "z": mz, "yaw": round(math.degrees(math.atan2(-dz, dx)), 1), "scale": round(ln / 8.0, 2), "tag": "railing"})
						recs.append({"kind": "post", "x": q[0], "y": q[1], "z": q[2], "face": (0, 1), "scale": 1.0, "tag": "railing"})
						acc = 0.0
					last = q
			run = []
		else:
			run.append((x, y, z))
	for rec in recs:
		if rec["kind"] == "segment":
			key, sc, yaw = "RailingSegment", rec["scale"], rec["yaw"]
		elif rec["kind"] == "post":
			key, sc, yaw = "RailingPost", 1.0, 0.0
		else:
			kk = kit_key(rec, world, k)
			k += 1
			if kk is None:
				continue
			key, sc = kk
			yaw = yaw_of(rec["face"])
		size = man[key]["Size"]
		rad = max(size[0], size[2]) / 2 * sc
		x, z = rec["x"], rec["z"]
		why = check(key, x, z, yaw, sc, rec["tag"])
		if why is None and rec["tag"] in ("rim", "inner", "spawn", "carpet", "stall"):
			for kp in ("boss", "world", "race", "pad", "isl_l", "isl_r", "sensei", "best", "index", "market", "shop", "quests", "team", "items", "boards", "peds"):
				if _inside((x, z), polys[kp]) or poly_gap([(x, z)], polys[kp]) < rad:
					why = f"on the {kp} footprint"
					break
		floor = rec["tag"] in ("rim", "inner", "spawn", "carpet", "stall")

		def clear_of_pieces(nx, nz):
			return not floor or all(not _inside((nx, nz), pp) and poly_gap([(nx, nz)], pp) >= rad for pp in polys.values())

		if why and key not in ("RailingSegment", "RailingPost") and not why.endswith("footprint"):
			# nudge along the bearing (terrace pieces back first, the rest nearest first) until every check clears
			b, r = bearing(x, z)
			steps = [sg * kk * 0.5 for kk in range(1, 21) for sg in ((1,) if rec["tag"] in ("terrace", "cliff") else (-1, 1))]
			for du in steps:
				nx, nz = polar(b, r + du)
				if rec["tag"] == "rim" and not plateau.inside(nx, nz, rad + 1.0):
					continue
				if check(key, nx, nz, yaw, sc, rec["tag"]) is None and clear_of_pieces(nx, nz):
					nudged.append({"Key": key, "From": [round(x, 2), round(z, 2)], "To": [round(nx, 2), round(nz, 2)], "Why": why})
					x, z, why = nx, nz, None
					bb, rr_ = bearing(x, z)
					v = plateau.rim(bb) - rr_
					if rec["tag"] == "rim":  # the ground under it: the bank's profile, or the floor
						rec = dict(rec, y=TOP + (BANK_H * plateau.bank(bb) * math.sin(math.pi * v / 8) ** 0.7 if 0 < v < 8 else 0.0))
					elif terrain is not None and v < 0 and rec["tag"] != "cliff":  # out on the ring's slope (a waterfall keeps its foot at the pool)
						rec = dict(rec, y=terrain.sample(x, z) - (0.8 if rec["kind"] == "tree" else 0.3))
					break
		if why:
			dropped.append({"Key": key, "Pos": [round(x, 2), round(rec["y"], 2), round(z, 2)], "Why": why})
			continue
		grp = {"island": None, "planter": "Planter", "court_rim": "Court", "court_floor": "Court", "court": "Court"}.get(rec["tag"], rec["tag"] if rec["tag"].startswith("Blossom") else rec["tag"].capitalize())
		if rec["tag"] == "island":
			bl, _ = bearing(x, z)
			grp = "BlossomIslandL" if bl < 0 else "BlossomIslandR"
		out_rows.append({"Key": key, "Pos": [round(x, 2), round(rec["y"], 2), round(z, 2)], "Yaw": yaw, "Scale": sc, "Group": grp})
	counts, tris = {}, {}
	for row in out_rows:
		counts[row["Key"]] = counts.get(row["Key"], 0) + 1
	for key, n in counts.items():
		tris[key] = n * man[key]["Tris"]
	doc = {
		"World": world, "Source": "tools/blender/plaza/draft_sakura_hub.py --export (generated; do not edit)",
		"Frame": "Pos = the piece's foot (bottom centre) in Roblox world studs (x, y up, z); Yaw = degrees about +Y, CFrame.Angles(0, math.rad(Yaw), 0), "
			"turning a piece whose front faces -Z (the kit frame) to its facing; Scale = uniform. Keys = HubPieceAssets / export_manifest_w<n>.json.",
		"Counts": dict(sorted(counts.items())), "Tris": dict(sorted(tris.items())), "TotalTris": sum(tris.values()),
		"Instances": out_rows, "Dropped": dropped, "Nudged": nudged,
		"Checks": "every copy's kit part boxes at Pos / Yaw / Scale: 2+ from every road (both worlds), 0.5+ off the game's runner lane (LanePath, 1.2 wide), the carpet and every Stair box (hub_lane_stairs_w<n>.json), off the pieces' footprints",
	}
	path = os.path.join(out, f"dressing_w{world}.json")
	tmp = path + ".tmp"
	with open(tmp, "w") as f:
		json.dump(doc, f, indent="\t")
		f.write("\n")
	os.replace(tmp, path)
	print("DRESSING", world, len(out_rows), "instances", doc["TotalTris"], "tris", len(dropped), "dropped", len(nudged), "nudged", json.dumps(doc["Counts"]), flush=True)
	return doc


def problems(rep):
	q = []
	cl = rep["clearance"]
	pl = rep["plateau"]
	q.append(f"Race Start gate: 46 wide in front of the pad, as approved. The reference's gate reads about 0.25 of the plateau's width; at 46 it is {46 / pl['width']:.2f}. It cannot grow at the pad (Track 1's wall 10 studs to its right).")
	hills = [r for r in rep["ridge"] if r["desired"] > 6]
	q.append("Ridge: with the approved 30-degree hillside and the bigger plateau the hills are as tall as the band to the road allows: "
		+ ", ".join(f"{r['angle']:+d}: {r['reached']:.0f}" for r in hills) + " studs over the floor (rim to road " + ", ".join(f"{r['angle']:+d}: {r['road']:.0f}" for r in hills) + ").")
	for k, v in rep["join_view"].items():
		if v["seen_pct"] < 90:
			q.append(f"Join view: {k} {v['in_frame_pct']}% in frame / {v['seen_pct']}% seen (cover {v['cover']}); the right side cannot move, as in draft 1.")
	for v in rep.get("track_views", []):
		if v["slopes"]["window_out"] > SLOPE_MAX:
			q.append(f"Track view at {v['at']}: a visible outside face is {v['slopes']['window_out']} degrees over a 20-stud rise (rule 35).")
	for a in rep.get("arrival", []):
		if a["note"] != "clear":
			q.append(f"ArrivalFlow key at {a['eye']} is inside the terrain (ground {a['ground']}).")
	for k, v in cl.items():
		if k == "pad":
			continue
		if v["w1"] < CLEAR or v["w2"] < CLEAR:
			q.append(f"{k}: {min(v['w1'], v['w2'])} studs from a road (rule 2).")
	q.append(f"Asymmetry: the plateau can only grow left and behind (Track 1 is 2 studs off the right edge, the pad fixes ahead), so the spawn sits right of the plateau's centre (left {pl['left']:.0f}, right {pl['right']:.0f}); the reference shows it central. The right side keeps draft 1's spacing.")
	wl = next(r for r in rep["pieces"] if r["key"] == "world")["lane_gap"]
	if wl < 0:
		q.append(f"Runner lane vs the L6 World Portal terrace: the lane (rim inset 10 on the bank) runs {-wl:.1f} studs inside the terrace's back corner. Behind the terrace there are only about 3 studs to the rim, so the lane must detour round the terrace's front and stairs (or the terrace must lose depth). Not drawn in this draft.")
	q.append("World Portal (L7, 2026-12-01): searched the whole right side (angles +4 to +140, 40 to 135 out, turned up to 20 degrees either way) with the real footprint (29.6-deep body, tidal3 rings) and the rules: 2 from every road, tidal3 1 inside the rim, portal on its terrace, pedestals, Quests, islands and Sensei clear. No spot is whole at today's JOIN_CAMERA Head 5.5. Options: (A) +26 / 72 turned -10 (drawn) with Head 7.0 (proposed value, CAMERA_SPEC 'Join'): whole, 25 px margin, Race Start 95% seen; at Head 5.5 the same spot is 95-99% in frame (top edge clips). (B) Keep Head 5.5 and accept 99% at +24 / 73 turned -20 (covers 8% of Race Start). (C) Swap sides with the Boss Gate (World Portal ahead-left at -40 / 106): whole at Head 5.5, but the arrangement is fixed by the design doc. (D) Whole at Head 5.5 only on the Race Start approach (+4 to +12, 76-88), on top of the carpet and the Sensei: not usable.")
	q.append("Runner lane: it follows the rim (inset 6, 10 on the bank), round the outer ring behind the stalls and the court; the reference's cyan ring runs round the inner plaza instead.")
	q.append(f"South side: Track 1's first corner passes 2 studs from the rim at the right-behind corner (bank there). Clearance: Items stall {cl.get('items', {}).get('w1')}, Team {cl.get('team', {}).get('w1')}, altar court {cl.get('court', {}).get('w1')} studs.")
	q.append("The floor now reaches well past today's FLOOR_REACH to the left and behind (FloorRects retired per 4.5): SpawnArea's floor, the outline lane, Terrain generation and the spawn tests take their numbers from this draft when it is built.")
	return q


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	world = int(argv[argv.index("--world") + 1]) if "--world" in argv else 1
	out = os.path.abspath(argv[argv.index("--out") + 1] if "--out" in argv else os.path.join(ROOT, "assets", "hub_draft"))
	fast, check, export = "--fast" in argv, "--check" in argv, "--export" in argv
	os.makedirs(out, exist_ok=True)
	roads1, roads2 = Roads(1), Roads(2)
	roads = roads1 if world == 1 else roads2

	class Both:  # the hub must clear both worlds' roads (one plateau for both)
		def dist(self, pts):
			return np.minimum(roads1.dist(pts), roads2.dist(pts))

	both = Both()
	plateau = Plateau(both)
	terrain = Terrain(plateau, both)
	terrain.slopes()
	place_w2_islands(plateau, terrain)
	rows = layout_numbers(plateau, roads1)
	for r in rows:
		print("PIECE", r["key"], (r["x"], r["z"]), f"{r['angle']:+.0f}/{r['dist']:.0f}", "nearest", r["nearest"], "lane", r["lane_gap"], "road", r["road_footprint"], flush=True)
	scene, cam, col, counts = blender_build(world, roads, both, plateau, terrain, fast)
	import bpy

	bpy.context.view_layer.update()
	report = {"world": world, "pieces": rows, "counts": counts}
	if export:
		doc = export_dressing(world, out, plateau, both, terrain)
		report["dressing"] = {"counts": doc["Counts"], "tris": doc["TotalTris"], "dropped": len(doc["Dropped"])}
	report["plateau"] = {"area": round(plateau.area), "area_draft1": round(plateau.area_draft1), "ratio": round(plateau.area / plateau.area_draft1, 2),
		"left": round(plateau.rim(-90), 1), "right": round(plateau.rim(90), 1), "ahead": round(plateau.rim(0), 1), "behind": round(plateau.rim(180), 1),
		"width": round(plateau.rim(-90) + plateau.rim(90), 1)}
	print("PLATEAU", report["plateau"], "COUNTS", counts, flush=True)
	report["clearance"] = piece_clearances(col, {1: roads1, 2: roads2})
	raised = terrain.Y > GROUND + 0.1
	pts = np.stack([terrain.X[raised], terrain.Z[raised]], 1)
	outm = terrain.outward & (terrain.u > 0)
	report["terrain"] = {
		"min_road_w1": round(float(roads1.dist(pts).min()), 1), "min_road_w2": round(float(roads2.dist(pts).min()), 1),
		"max_window_out": round(float(np.nanmax(np.where(outm, terrain.window, np.nan))), 1),
		"max_local_out": round(float(terrain.local[outm & (terrain.Y > GROUND + 0.5)].max()), 1),
	}
	ridge = []
	for b in range(-180, 180, 15):
		rim = plateau.rim(b)
		hs = [terrain.sample(*polar(b, rim + u)) for u in np.arange(0, 60, 1.0)]
		ridge.append({"angle": b, "rim": round(rim), "desired": round(interp(RIDGE_KNOTS, b)), "reached": round(max(hs) - TOP, 1), "road": round(float(roads1.dist([polar(b, rim)])[0]), 1)})
	report["ridge"] = ridge
	report["join_view"] = visibility(scene, cam, *join_cam())
	print("JOIN", report["join_view"], flush=True)
	report["w2_islands"] = W2_ISLAND_NOTES if world == 2 else []
	if world == 1:
		views = track_views(roads1)
		for v in views:
			v["slopes"] = visible_slopes(scene, terrain, v["eye"])
			print("TRACKVIEW", v["at"], v["slopes"], flush=True)
		report["track_views"] = [{"at": v["at"], "eye": [round(c, 1) for c in v["eye"]], "slopes": v["slopes"]} for v in views]
		arr = []
		for eye, look in ARRIVAL_KEYS:
			gy = terrain.sample(eye[0], eye[2]) if not plateau.inside(eye[0], eye[2]) else TOP
			arr.append({"eye": list(eye), "look": list(look), "ground": round(gy, 1), "note": "clear" if eye[1] > gy + 3 else "INSIDE TERRAIN"})
		report["arrival"] = arr
		report["problems"] = problems(report)
	if not check:
		aim(cam, *join_cam())
		render(out, f"w{world}_join")
		e, l = polar(165, 250), polar(0, 30)
		aim(cam, (e[0], 175.0, e[1]), (l[0], 0.0, l[1]), fov=50)
		render(out, f"w{world}_overview")
		if world == 1:
			aim(cam, *ref_cam(), fov=50)
			render(out, "w1_refview")
			compare(out)
			for i, (eye, look) in enumerate(ARRIVAL_KEYS, 1):
				aim(cam, eye, look)
				render(out, f"w1_arrival_{i}")
			for i, v in enumerate(views, 1):
				aim(cam, v["eye"], v["look"])
				render(out, f"w1_track_{i}")
		plan_shot(out, f"w{world}_top", cam, col, world)
	with open(os.path.join(out, f"report_w{world}.json"), "w") as f:
		json.dump(report, f, indent="\t")
	if os.path.exists(os.path.join(out, "report_w1.json")):
		write_md(out)


if __name__ == "__main__":
	main()
