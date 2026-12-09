"""Sakura Dojo Hub remodel, draft 4 (owner 2026-12-02). Drafts only (design doc 4.24): nothing here uploads or edits src/.

Owner, verbatim: "remove thesmall trees in between the okayers spawnpoint and thethe right and left merchant stallls so they hard
visible, move the leaderaboards behind the character spawn point. should be to the right of the spawnaltar and along the paving
of the road (closes off one of the roads). Replace Boss Gate location with world gate and then have boss gate shoft alll the way
down to the left of the shop merchant. Remove as much visual clutter and detail, the detail of the roads are good but too muhc
trees, can minimize them and make them smaller", then "only have bigger sakura trees on the very outside of the spawnlocation".

Built on draft 3 (tools/blender/plaza/remodel_sakura_hub.py, imported, never edited, so draft 3 stays reproducible with its own
command). This script swaps in, on the imported module:
  - the layout: the World Portal (terrace and portal) on the Boss terrace's spot facing the spawn and its road; the Boss Gate
    (terrace, stair, gate) in the back-left corner past the Shop (candidates B1 / B2); the Leaderboards behind the spawn, right of
    the Summon altar court, standing across a paved road (candidate L1);
  - the path network: the Boss Gate's old road now leads to the World Portal; the old Leaderboards spur and the draft-3 portal
    roads go; the boss gets its own road; the closed road ends at the boards' front;
  - the dressing: no tree, bush, rock, bed, bench or lantern between the spawn (and the join camera) and any stall ("clear
    zones"), the mounds flattened there; inside the plateau no large sakura, only a few small trees (about 60% of draft 3's
    scale) at path corners, far fewer rocks, lanterns, benches, beds and terraces; big sakura only on the outer rim and hillside.
  - a sightline check from the join camera (CAMERA_SPEC "Join", Head 7.0) and from the player's eye at the spawn to each stall.

Headless:
  blender -b --factory-startup -P tools/blender/plaza/remodel_sakura_hub_d4.py -- --world 1|2 [--boss B1|B2] [--boards L1]
          [--out assets/hub_draft4] [--fast] [--shots top,join,overview,walk_stalls,walk_stalls_right,boards,boss,before_after]
          [--export]
Renders <out>/w<n>_<shot>.jpg for the main candidate (B1, L1) and <out>/w<n>_<boss>_boss.jpg for the others; merges numbers into
<out>/report_w<n>.json. --export writes <out>/remodel_w<n>.json, <out>/dressing_w<n>.json and <out>/lane_stairs.json (main candidate).
Report: <out>/report.md is written by --report (no Blender scene needed).
"""

import json
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import draft_sakura_hub as dsh  # noqa: E402
import remodel_sakura_hub as rs  # noqa: E402  (draft 3; patched here at run time only)
from draft_sakura_hub import CLEAR, F, R, SPAWN_TOP, TOP, bearing, polar, tf  # noqa: E402

ROOT = dsh.ROOT
OUT = os.path.join(ROOT, "assets", "hub_draft4")
D3 = os.path.join(ROOT, "assets", "hub_draft3")
rng = rs.rng


def ra(x, z):
	"""World (x, z) -> (right, ahead)."""
	return (x * R[0] + z * R[1], x * F[0] + z * F[1])


def at_ra(right, ahead):
	return tf(ahead, right)


# ---------------------------------------------------------------------------------------------------------------------------
# Candidates (right, ahead) and yaw (degrees off facing the spawn, + right); found by the search in the report
# ---------------------------------------------------------------------------------------------------------------------------
OLD = {k: tuple(v["pos"]) for k, v in dsh.PIECE.items()}  # draft 2 positions (draft 3's except the portal and boards)
D3_POS = {"world": polar(-67.0, 128.0), "boards": polar(-68.0, 77.0)}  # draft 3 candidate A
BOSS = {
	"B1": {"ra": (-98.0, -95.0), "yaw": 0.0, "label": "behind the Shop, in line with the left row (furthest left that fits)"},
	"B2": {"ra": (-100.0, -89.5), "yaw": 90.0, "label": "nearest fit to 'left of the Shop, toward the rim' (that spot itself does not fit): the same corner, turned 90 degrees so its stairs face the court's side gate 090"},
}
BOARDS = {
	# L1 moved 2026-12-09 (design doc 4.52, owner "A: move ~9 studs (Recommended)"): the four-board row (68 x 8) misses the lane
	# and court ring clearances at (90.0, -94.0), world (7.64, -129.91); it stands at world (0.30, -124.33)
	"L1": {"ra": (90.904, -84.82), "yaw": 0.0, "closes": "items - court gate 270", "label": "between the gate ring and the Items stall, across the Items - court gate 270 path (four boards, moved about 9 studs, owner 2026-12-09)"},
	"L2": {"ra": (85.5, -108.0), "yaw": -10.0, "closes": "items - court gate 270", "label": "the same path, 14 further back and turned 10 left: less of the row stands behind the Items stall seen from the spawn; it also stands across the gate 270 stub"},
}
CFG = {"boss": "B1", "boards": "L1"}
# The Leaderboards row (design doc 4.52, owner 2026-12-09): four boards on one plinth, 68 x 8 with its lower step (draft 2's
# piece was the three-board row's 47 x 8); board centres 16 apart, so the post nearest the row's centre on either side is
# BOARD_POST off it (each board's posts stand 6 from its centre: 8 - 6)
BOARDS_W = 68.0
BOARD_POST = 2.0


def apply_layout4(_portal=None):
	P = dsh.PIECE
	# the World Portal takes the Boss terrace's spot, facing the spawn (its road runs straight up its axis from the spawn)
	P["world"]["pos"] = OLD["boss"]
	P["world"]["yaw"] = 0.0
	b = BOSS[CFG["boss"]]
	P["boss"]["pos"] = at_ra(*b["ra"])
	P["boss"]["yaw"] = b["yaw"]
	lb = BOARDS[CFG["boards"]]
	P["boards"]["pos"] = at_ra(*lb["ra"])
	P["boards"]["yaw"] = lb["yaw"]
	P["boards"]["w"] = BOARDS_W
	P["boss"]["label"], P["world"]["label"] = "Boss Gate terrace", "World Portal terrace"


# ---------------------------------------------------------------------------------------------------------------------------
# Path network (draft 3's, changed where the pieces moved)
# ---------------------------------------------------------------------------------------------------------------------------
def network4(_portal, plateau):
	feats = []
	front_pt, court_pt, court_frame = rs.front_pt, rs.court_pt, rs.court_frame

	def path(pts, w, kind="main", lit=True, name=""):
		feats.append({"t": "path", "pts": [tuple(p) for p in pts], "hw": w / 2, "kind": kind, "lit": lit, "name": name})

	def disc(c, r, kind="plaza", name="", band=True):
		feats.append({"t": "disc", "c": tuple(c), "r": r, "kind": kind, "name": name, "band": band})

	def poly(pts, kind="plaza", name=""):
		feats.append({"t": "poly", "pts": [tuple(p) for p in pts], "kind": kind, "name": name})

	disc((0, 0), 37, "plaza", "spawn")
	poly([tf(24, -12), tf(96, -12), tf(96, 12), tf(24, 12)], "main", "carpet avenue")
	poly([tf(82, -46), tf(112, -46), tf(112, 40), tf(82, 40)], "plaza", "race plaza")
	# World Portal on the Boss Gate's old spot: the Boss Gate's road (straight up its axis), plaza at its stair foot
	wf = front_pt("world", 4)
	path([polar(-40, 34), wf], 10, "main", name="portal (the Boss Gate's road)")
	disc(wf, 12, "plaza", "portal stair foot")
	path([tf(88, -33), front_pt("world", 2)], 6, "garden", name="best roll - portal")
	# Left street: Index, Market, Shop (the old Leaderboards spur and its plaza are gone: lawn)
	fi, fm, fs = front_pt("index", 5), front_pt("market", 5), front_pt("shop", 5)
	path([polar(-90, 34), fi, fm, fs], 10, "main", name="left street")
	for c, n in ((fi, "index"), (fm, "market"), (fs, "shop")):
		disc(c, 10, "plaza", n)
	# Right street: Pedestals, Quests, Team, Items
	fp, fq, ft, fit = front_pt("peds", 5), front_pt("quests", 5), front_pt("team", 5), front_pt("items", 5)
	path([polar(88, 34), fp, fq, ft, fit], 10, "main", name="right street")
	for c, n in ((fp, "peds"), (fq, "quests"), (ft, "team"), (fit, "items")):
		disc(c, 9, "plaza", n)
	# Summon court
	co, _cX, _cY = court_frame()
	poly([court_pt(-22, -52), court_pt(22, -52), court_pt(22, -78), polar(196, 30), polar(164, 30), court_pt(-22, -78)], "main", "court approach")
	feats.append({"t": "ring", "c": tuple(co), "r0": rs.COURT_WALK[0], "r1": rs.COURT_WALK[1], "kind": "court", "name": "court walk"})
	g090, g270 = court_pt(72, 0), court_pt(-72, 0)
	# the court walk's two side arcs onto the approach (fix 2026-12-02): HubPaths leaves out the walk's segments over the court
	# stairs' corners (side 25-31 of the axis), so each side arc stood 5+ off the approach and the side gates were reached only
	# through other paths; a 4-wide link along the walk at r 60 (58-62: clear of the stairs, r 42-52 and 50 wide; inside the wall, 62.35) joins them
	for sgn, nm in ((1, "gate 090 side"), (-1, "gate 270 side")):
		arc = [court_pt(sgn * 60.0 * math.sin(math.radians(f)), -60.0 * math.cos(math.radians(f))) for f in range(16, 47, 6)]
		path(arc, 4, "garden", lit=False, name=f"court walk link ({nm})")
	# Boss Gate: its own road from the spawn plaza (draft 3's behind-left garden walk, widened), a plaza at its stair foot, a link
	# from the Shop's plaza and on to the court's side gate 090
	bf = front_pt("boss", 4)
	bb = bearing(*bf)[0]
	path([polar(bb, 34), bf], 10, "main", name="boss road")
	disc(bf, 12, "plaza", "boss stair foot")
	path([fs, bf], 6, "garden", name="shop - boss")
	path([bf, g090], 6, "garden", name="boss - court gate 090")
	path([g090, court_pt(60, 0)], 8, "garden", name="gate 090")  # through the gate onto the court walk (r 52.3-62.4)
	# Leaderboards across the Items - court gate 270 path. Fix 2026-12-02 (lead, contract paths_items_gate270_closed): draft 3's
	# straight line only clipped the row's far corner, so its paving ran round the end to gate 270. The path is bent so its last
	# leg meets the row square on, through the middle board's post 6 off the row's centre on the Items side, and it ends 1 behind
	# the row's line: no paving goes on past the boards toward gate 270 (lawn); the side gate 270 keeps its short link onto the
	# court walk only
	lb = BOARDS[CFG["boards"]]
	lf = front_pt("boards", 5)
	if lb["closes"] == "items - court gate 270":
		# The built row (SpawnArea.Leaderboards: 1-high bases, panels from 5 up, a post 0.8 square each side of every panel at
		# PanelSize.X / 2 + 1 = 6 from its board's centre, RowBack 0.4 behind the row's line) is solid at walking height only at
		# its posts, so the last leg runs square on through the post nearest the middle on the Items side (BOARD_POST off it;
		# the three-board row's was 6) and stops 1.0 behind the row's line: its round end (radius 3) reaches the footprint's
		# back face (4) and no further.
		bo, bX, bfr = rs.piece_frame("boards")
		s_ = min((-1, 1), key=lambda k: float(np.linalg.norm(bo + bX * k * BOARD_POST - np.array(fit))))
		axis = bo + bX * s_ * BOARD_POST
		bend = tuple(axis + bfr * (dsh.PIECE["boards"]["d"] / 2 + 6.0))  # 6 in front of the row's front face
		path([fit, bend, tuple(axis - bfr * 1.0)], 6, "garden", name="items - court gate 270 (closed by the Leaderboards)")
		disc(lf, 9, "plaza", "boards")
		path([fit, lf], 6, "garden", name="items - boards")
		# through side gate 270 onto the court walk (r 52.3-62.4): draft 3's stub stopped at r 63, 0.6 off the walk, and was reached
		# only through the path the boards now close
		path([g270, court_pt(-60, 0)], 8, "garden", name="gate 270")
	# koi garden (unchanged)
	pc = polar(rs.POND["angle"], rs.POND["dist"])
	path([tf(52, 12), pc, fp], 6, "garden", name="koi bridge")
	feats.append({"t": "lane", "hw": 2.6, "kind": "promenade", "name": "lane promenade"})
	return feats


# ---------------------------------------------------------------------------------------------------------------------------
# Clear zones: from the spawn and the join camera to every stall (and the new boards and the Boss Gate): nothing stands there
# ---------------------------------------------------------------------------------------------------------------------------
LEFT = ("index", "market", "shop")
RIGHT = ("peds", "quests", "team", "items")
STALLS = LEFT + RIGHT + ("boards",)
CLEAR_GROW = 4.0


def hull(pts):
	pts = sorted(set((round(p[0], 3), round(p[1], 3)) for p in pts))

	def cross(o, a, b):
		return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

	lo, hi = [], []
	for p in pts:
		while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0:
			lo.pop()
		lo.append(p)
	for p in reversed(pts):
		while len(hi) >= 2 and cross(hi[-2], hi[-1], p) <= 0:
			hi.pop()
		hi.append(p)
	return lo[:-1] + hi[:-1]


def clear_zones():
	je = dsh.join_cam()[0]
	eyes = [(je[0], je[2]), (0.0, 0.0)]
	zones = {}
	old_boards = dict(dsh.PIECE["boards"], pos=OLD["boards"], yaw=0.0)
	old_boards = dict(old_boards, pos=D3_POS["boards"], w=47)  # draft 3's three-board row
	for k in STALLS:
		zones[k] = hull(eyes + dsh.piece_poly(dsh.PIECE[k]))
	zones["boards (draft 3 spot)"] = hull(eyes + dsh.piece_poly(old_boards))
	zones["left row"] = hull(eyes + sum((dsh.piece_poly(dsh.PIECE[k]) for k in LEFT), []) + dsh.piece_poly(old_boards))
	zones["right row"] = hull(eyes + sum((dsh.piece_poly(dsh.PIECE[k]) for k in RIGHT), []))
	zones["boss"] = hull(eyes + dsh.piece_poly(dsh.PIECE["boss"]))
	zones["world"] = hull(eyes + dsh.piece_poly(dsh.PIECE["world"]))  # contract "Stall sightlines": the World Portal too
	return zones


ZONES = {}
ZSDF = {}


def zone_fields(fl):
	ZONES.clear()
	ZONES.update(clear_zones())
	sd = np.full(fl.X.shape, 1e9)
	for pts in ZONES.values():
		sd = np.minimum(sd, rs.poly_sdf(fl.X, fl.Z, pts))
	ZSDF["sd"] = sd - CLEAR_GROW
	return ZSDF["sd"]


def in_zone(fl, x, z, r=0.0):
	return fl.at(ZSDF["sd"], x, z) < r


# ---------------------------------------------------------------------------------------------------------------------------
# Ground: flat lawn in the clear zones; four planted terraces at most
# ---------------------------------------------------------------------------------------------------------------------------
_ground_init = rs.Ground.__init__
_add_terraces = rs.Ground.add_terraces
N_TERRACES = 4


def ground_init4(self, fl, jv):
	_ground_init(self, fl, jv)
	sd = zone_fields(fl)
	f = rs.smooth(sd, 0.0, 10.0)
	new = self.mound * f
	self.h = self.h - (self.mound - new)
	self.mound = new
	self.free = np.minimum(self.free, sd)


def add_terraces4(self, jv, maxn=12):
	return _add_terraces(self, jv, N_TERRACES)


# ---------------------------------------------------------------------------------------------------------------------------
# Dressing: little inside, big trees only outside
# ---------------------------------------------------------------------------------------------------------------------------
SMALL = 0.6  # interior trees at about 60% of draft 3's scale (draft 3: 0.75-1.45)
N_CORNER_TREES = 7


_KIT_BOXES = {}


def kit_boxes(key):
	"""The kit part boxes ((size, centre) in the kit frame, both glTF import turns) the export and the contract measure."""
	if not _KIT_BOXES:
		for st in ("dressing", "dressing3"):
			for k, v in json.load(open(rs.KIT_MANIFEST.format(st, 1)))["Pieces"].items():
				b = [(pt["Size"], pt["Center"]) for pt in v["Parts"].values()]
				_KIT_BOXES[k] = b + [(sz, [-c[0], c[1], -c[2]]) for sz, c in b]
	return _KIT_BOXES.get(key)


ZONE_MARGIN = 1.0  # the zone field is on a 1-stud grid: keep part boxes this much further off


class Dresser4(rs.Dresser):
	def ok(self, x, z, r, tall=0.0, pave_min=None, allow_piece=False, court_ok=False, lane=True):
		if in_zone(self.fl, x, z, r + 1.0):
			return False
		return super().ok(x, z, r, tall, pave_min, allow_piece, court_ok, lane)

	def boxes_clear(self, key, x, z, face, scale):
		"""Contract "Stall sightlines": every kit part box (scaled, at its yaw) stays Grow (4) + margin off every clear zone."""
		if key in rs.EXTRA_KEY:
			m = rs.EXTRA_KEY[key]
			if m is None:
				return True  # not exported (moss: the terrain's colour carries it)
			key, scale = m[0], scale * m[1]
		boxes = kit_boxes(key)
		if not boxes or self.tag == "Island":  # the BlossomIslands' own trees: SpawnArea builds them, the export drops them
			return True
		yaw = rs.yaw_of(face)
		c, s_ = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
		for size, cen in boxes:
			for ax in (-0.5, -0.25, 0.0, 0.25, 0.5):
				for az in (-0.5, -0.25, 0.0, 0.25, 0.5):
					if abs(ax) != 0.5 and abs(az) != 0.5:
						continue
					lx, lz = (cen[0] + ax * size[0]) * scale, (cen[2] + az * size[2]) * scale
					if in_zone(self.fl, x + lx * c + lz * s_, z - lx * s_ + lz * c, ZONE_MARGIN):
						return False
		return True

	def put_kit(self, n, x, z, y, face, scale, cat, r=0.0):
		if not self.boxes_clear(n, x, z, face, scale):
			self.dropped[n] = self.dropped.get(n, 0) + 1
			return
		return super().put_kit(n, x, z, y, face, scale, cat, r)

	def put_extra(self, n, x, z, y, face, scale, cat, r=0.0):
		if not self.boxes_clear(n, x, z, face, scale):
			self.dropped[n] = self.dropped.get(n, 0) + 1
			return
		return super().put_extra(n, x, z, y, face, scale, cat, r)

	def path_lanterns(self, feats):
		self.tag = "Path"
		for ft in feats:
			if ft["t"] != "path" or not ft["lit"] or ft["kind"] != "main":
				continue
			for a, b in zip(ft["pts"], ft["pts"][1:]):
				d = np.array(b) - np.array(a)
				L = np.linalg.norm(d)
				if L < 20:
					continue
				d /= L
				nrm = np.array((-d[1], d[0]))
				side = 1
				for s in np.arange(14, L - 6, 34.0):
					side = -side
					p = np.array(a) + d * s + nrm * side * (ft["hw"] + 1.9)
					if self.ok(p[0], p[1], 1.6, tall=7.4, pave_min=0.6):
						self.put_kit("StoneLanternA", p[0], p[1], self.h(*p) - 0.1, tuple(-nrm * side), 1.0, "lanterns", 2.2)
		self.tag = "Carpet"  # design doc 4.43 item 1: lanterns along the carpet (kept)
		for t in (46.0, 60.0, 74.0, 88.0):
			for s in (-1, 1):
				x, z = tf(t, s * 9.8)
				self.put_kit("StoneLanternA", x, z, TOP + 0.05, (-R[0] * s, -R[1] * s), 1.0, "lanterns", 2.0)
		# one bench on the larger plazas only
		self.tag = "Plaza"
		for ft in feats:
			if ft["t"] == "disc" and ft["r"] >= 12 and ft["name"] != "spawn":
				c = np.array(ft["c"])
				for a in (0.6, 2.1, 3.7, 5.2):
					p = c + (ft["r"] + 2.6) * np.array((math.cos(a), math.sin(a)))
					if self.ok(p[0], p[1], 2.4, pave_min=0.8):
						self.put_extra("X_Bench", p[0], p[1], self.h(*p) - 0.05, tuple(c - p), 1.0, "benches", 3.0)
						break

	def edge_planting(self, segs):
		"""A few low bushes along the kerbs, well away from the clear zones."""
		self.tag = "Edge"
		k = 0
		for a, b, n in segs:
			k += 1
			if k % 11:
				continue
			m = np.array(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)) + n * rng.uniform(1.6, 2.6)
			if dsh.fbm(np.array([m[0]]), np.array([m[1]]), 91, 30.0, 2)[0] < 0.0:
				continue
			if self.ok(m[0], m[1], 1.6, pave_min=1.0):
				self.put_kit(rng.choice(("SakuraBushA", "SakuraBushFar")), m[0], m[1], self.h(*m) - 0.1, tuple(-n), rng.uniform(0.8, 1.0), "bushes", 3.0)

	def trees(self, target=0):
		gd = self.gd
		self.tag = "Terrace"
		for t in gd.terraces:  # one small tree and two bushes each
			sc = SMALL * min(1.5, 0.75 + t["r"] / 16)
			if self.ok(t["x"], t["z"], 2.0, tall=17 * sc, pave_min=0):
				self.put_kit("SakuraTreeA", t["x"], t["z"], t["top"] - 0.1, (-t["x"], -t["z"]), sc, "trees", t["r"] * 0.6)
			for k in range(2):
				a = k * math.pi + rng.uniform(-0.3, 0.3)
				rr = t["r"] - 2.0
				x, z = t["x"] + rr * math.cos(a), t["z"] + rr * math.sin(a)
				self.put_kit("SakuraBushFar", x, z, t["top"] - 0.1, (-x, -z), 1.0, "bushes")
		# a few small trees at path corners, away from the clear zones and the join corridor
		self.tag = "Garden"
		corners = []
		for ft in self.fl.feats:
			if ft["t"] != "path":
				continue
			pts = ft["pts"]
			for i, c in enumerate(pts):
				if 0 < i < len(pts) - 1 or i == len(pts) - 1:
					corners.append((np.array(c), ft["hw"]))
		rng.shuffle(corners)
		placed = 0
		for c, hw in corners:
			if placed >= N_CORNER_TREES:
				break
			b, d = bearing(*c)
			if -64 < b < 44 and d < 125:
				continue  # the join corridor
			for k in range(12):
				a = k / 12 * math.tau + 0.4
				p = c + (hw + 7.0) * np.array((math.cos(a), math.sin(a)))
				n = rng.choice(("SakuraTreeA", "SakuraTreeB"))
				sc = SMALL * rng.uniform(0.75, 1.45)
				r = self.size[n][0] / 2 * sc * 0.7
				if self.ok(p[0], p[1], r, tall=self.size[n][1] * sc, pave_min=r * 0.6) and not any(math.hypot(p[0] - x, p[1] - z) < 30 for x, z, rr_ in self.placed if rr_ > 3):
					self.put_kit(n, p[0], p[1], self.h(*p) - 0.3, (rng.uniform(-1, 1), rng.uniform(-1, 1)), sc, "trees", r)
					placed += 1
					break
		self.tag = "Island"  # the BlossomIslands' own small trees (SpawnArea; design doc 4.43 item 7 "two by the carpet")
		for key in ("isl_l", "isl_r"):
			x, z = dsh.PIECE[key]["pos"]
			self.put_kit("SakuraTreeB", x, z, TOP + 0.9, (-x, -z), 0.92, "trees")
		return placed

	def beds(self, n=4):
		return super().beds(4)

	def rocks_and_moss(self, n=10):
		fl, gd = self.fl, self.gd
		self.tag = "Garden"
		ys, xs = np.nonzero(fl.inside & (gd.free > 1.5))
		k = tries = 0
		while k < 8 and tries < 3000:
			tries += 1
			i = rng.randrange(len(ys))
			x, z = float(fl.X[ys[i], xs[i]]), float(fl.Z[ys[i], xs[i]])
			name = rng.choice(("RockSetA", "RockSetB"))
			sc = rng.uniform(0.7, 1.1)
			r = self.size[name][0] / 2 * sc
			if not self.ok(x, z, r + 6.0, pave_min=1.0):
				continue
			self.put_kit(name, x, z, self.h(x, z) - 0.5 * sc, (rng.uniform(-1, 1), rng.uniform(-1, 1)), sc, "rocks", r + 6.0)
			k += 1
		self.tag = "Pond"
		c = np.array(fl.pond_c)
		for kk in range(4):
			a = kk / 4 * math.tau + 0.3
			p = c + np.array((math.cos(a), math.sin(a))) * (rs.POND["a"] + 2.2)
			if self.ok(p[0], p[1], 1.0, pave_min=0.8):
				self.put_kit("RockSetA", p[0], p[1], self.h(*p) - 0.3, tuple(c - p), rng.uniform(0.7, 1.0), "rocks")
		return k

	def ring(self, terrain, plateau):
		"""Draft 3's outer ring (same bearings, clusters and undergrowth) with bigger trees (owner: "only have bigger sakura trees
		on the very outside"): scale 1.15-1.85 where the canopy stays 1.6 off the runner lane and 3 off every road, shrunk toward
		1.0 where it would not, skipped below that."""
		trees = rocks = 0
		self.tag = "Ring"
		rng.seed(4)  # the ring's own draws: it no longer shifts whenever the interior's dressing or paths change
		for b in np.arange(-180, 180, 1.5):
			if dsh.GAP[0] - 3 < b < dsh.GAP[1] + 3:
				continue
			cl = dsh.fbm(np.array([b * 3.0]), np.array([7.0]), 61, 40.0, 2)[0]
			if cl < -0.15:
				continue
			rim = plateau.rim(b)
			lane_r = rim - plateau.lane_inset(b)
			for u in (rng.uniform(4, 10), rng.uniform(12, 24), rng.uniform(26, 48)):
				if rng.random() < 0.3:  # draft 3: 0.45; more candidates, as the bigger canopies leave fewer that fit
					continue
				x, z = polar(b + rng.uniform(-0.7, 0.7), rim + u)
				y = terrain.sample(x, z)
				if y < dsh.GROUND + 0.6 and u > 12:
					continue
				n = rng.choice(("SakuraTreeA", "SakuraTreeC", "SakuraTreeB", "SakuraTreeA"))
				sc = rng.uniform(1.15, 1.85)
				road = self.roads.dist([(x, z)])[0]
				half = max(self.size[n][0], self.size[n][2]) / 2 * 1.25  # the kit part boxes reach past the bounding half-width at the corners
				fit = min((rim + u - lane_r - 1.6 - 0.6) / half, (road - CLEAR - 1.0) / half)
				sc = min(sc, fit)
				if sc < 1.0:
					continue
				r = half * sc
				if any((x - a) ** 2 + (z - c) ** 2 < (r * 0.8 + cc) ** 2 for a, c, cc in self.placed):
					continue
				if self.occludes(x, z, r, self.size[n][1] * sc):
					continue
				self.put_kit(n, x, z, y - 0.6, (rng.uniform(-1, 1), rng.uniform(-1, 1)), sc, "ring", r * 0.8)
				trees += 1
				for _ in range(2):  # undergrowth
					a, rr = rng.uniform(0, math.tau), rng.uniform(r * 0.7, r * 1.3)
					sx, sz = x + rr * math.cos(a), z + rr * math.sin(a)
					if self.roads.dist([(sx, sz)])[0] > CLEAR + 3 and math.hypot(sx, sz) > plateau.rim(bearing(sx, sz)[0]) + 2:
						self.put_extra("X_Shrub", sx, sz, terrain.sample(sx, sz) - 0.3, (1, 0), rng.uniform(1.0, 1.8), "ring")
			if rng.random() < 0.22:
				u = rng.uniform(rs.INNER_W_OUT, 30)
				x, z = polar(b, rim + u)
				sc = rng.uniform(1.8, 3.2)
				r = self.size["RockSetC"][0] / 2 * sc
				if self.roads.dist([(x, z)])[0] > r + CLEAR + 1 and not any((x - a) ** 2 + (z - c) ** 2 < (r + cc) ** 2 for a, c, cc in self.placed):
					self.put_kit(rng.choice(("RockSetC", "RockSetB")), x, z, terrain.sample(x, z) - 0.3 * sc, (rng.uniform(-1, 1), 1), sc, "ring", r)
					rocks += 1
		self.tag = "Ridge"
		for b in (-150, -118, -86, -58, 140, 165):
			rim = plateau.rim(b)
			best = max(((terrain.sample(*polar(b, rim + u)), u) for u in np.arange(4, 30, 2.0)))
			x, z = polar(b, rim + best[1])
			if self.roads.dist([(x, z)])[0] > 12:
				self.put_kit("RidgeTorii", x, z, best[0] - 0.2, (-x, -z), 1.2, "ring")
		return trees, rocks

	def petals(self, n=1400):
		return super().petals(1400)


# ---------------------------------------------------------------------------------------------------------------------------
# Measurements
# ---------------------------------------------------------------------------------------------------------------------------
def poly_dense(poly, step=0.5):
	out = []
	for k in range(len(poly)):
		a, b = np.array(poly[k - 1], float), np.array(poly[k], float)
		n = max(1, int(np.linalg.norm(b - a) / step))
		out += [a + (b - a) * t / n for t in range(n)]
	return np.array(out)


def hub_rim():
	src = open(os.path.join(ROOT, "src", "shared", "HubLayout.luau")).read()
	i = src.index("local RIM = {")
	j = src.index("}", i)
	v = [float(s) for s in src[i + 13 : j].replace("\n", "").replace("\t", "").split(",") if s.strip()]
	assert len(v) == 360
	return v


def hub_rim_at(RIM, a):
	a = (a + 180) % 360 - 180
	i0 = math.floor(a)
	t = a - i0
	return RIM[int(i0) + 180] + (RIM[(int(i0) + 1 + 180) % 360] - RIM[int(i0) + 180]) * t


def lane_path():
	return np.array(json.load(open(os.path.join(D3, "lane_stairs.json")))["LanePath"], float)


def lane_gap(poly, lane):
	q = poly_dense(poly)
	A, B = lane, np.roll(lane, -1, 0)
	ab = B - A
	t = np.clip(((q[:, None, :] - A[None]) * ab[None]).sum(2) / np.maximum((ab**2).sum(1), 1e-9)[None], 0, 1)
	d = np.hypot(*(q[:, None, :] - A[None] - t[..., None] * ab[None]).transpose(2, 0, 1)).min()
	if any(dsh._inside(tuple(v), poly) for v in lane):
		return -1.0
	return float(d) - 0.6


def court_gap(poly):
	"""Studs from a footprint to the court's enclosure: the gate ring's wall (r 63, 1.3 thick) and the main gate's platform
	(court-local |x| <= 37.5, y -76.1..-57, its lanterns included)."""
	o, X, Y = rs.court_frame()
	m = 1e9
	for p in poly_dense(poly):
		v = p - o
		lx, ly = float(v @ X), float(v @ Y)
		r = math.hypot(lx, ly)
		m = min(m, r - 63.65 if r > 63 else -1.0)
		dx, dy = max(abs(lx) - 37.5, 0.0), max(-76.1 - ly, ly + 57.0, 0.0)
		m = min(m, math.hypot(dx, dy) if (dx or dy) else -1.0)
	return round(m, 1)


def space_check(key, both, plateau, feats):
	P = dsh.PIECE
	poly = dsh.piece_poly(P[key])
	RIM = hub_rim()
	q = poly_dense(poly, 1.0)
	rim = min(min(hub_rim_at(RIM, bearing(*p)[0]), plateau.rim(bearing(*p)[0])) - math.hypot(*p) for p in q)
	out = {"rim": round(float(rim), 1), "lane": round(lane_gap(poly, lane_path()), 1), "road": round(float(both.dist(q).min()), 1), "court": court_gap(poly)}
	for k in ("shop", "market", "index", "items", "team", "quests", "peds", "world", "boss", "boards"):
		if k != key:
			out[k] = round(dsh.poly_gap(poly, dsh.piece_poly(P[k])), 1)
	# paving it stands on (the boards close a road; the terraces must not)
	cross = []
	for f in feats:
		if f["t"] == "path":
			d = min(min(dsh._seg_dist(tuple(v), f["pts"][i], f["pts"][i + 1]) for i in range(len(f["pts"]) - 1)) for v in poly_dense(poly, 1.0))
			inside = any(dsh._inside(tuple(p), poly) for p in f["pts"])
			if d < f["hw"] or inside:
				cross.append(f["name"])
	out["on_paths"] = cross
	return out


def reach(feats):
	"""Paving graph: features that touch or overlap are linked; returns which piece plazas the spawn reaches."""
	fs = []
	bpoly = dsh.piece_poly(dsh.PIECE["boards"])
	for f in feats:
		if f["t"] not in ("path", "disc", "poly", "ring"):
			continue
		if "closed" not in f["name"]:
			fs.append(f)
			continue
		# split the closed path where the boards stand (samples inside their footprint grown by the path's half width are gone)
		run, k = [], 0
		pts = []
		for a, b in zip(f["pts"], f["pts"][1:]):
			n = max(2, int(math.dist(a, b)))
			pts += [(a[0] + (b[0] - a[0]) * t / n, a[1] + (b[1] - a[1]) * t / n) for t in range(n + 1)]
		gpoly = poly_dense(bpoly, 0.5)
		for p in pts:
			blocked = dsh._inside(p, bpoly) or float(np.hypot(gpoly[:, 0] - p[0], gpoly[:, 1] - p[1]).min()) < f["hw"] + 0.5
			if blocked:
				if len(run) > 1:
					k += 1
					fs.append(dict(f, pts=run, name=f"{f['name']} part {k}"))
				run = []
			else:
				run.append(p)
		if len(run) > 1:
			k += 1
			fs.append(dict(f, pts=run, name=f"{f['name']} part {k}"))

	def sample(f):
		if f["t"] == "path":
			pts = []
			for a, b in zip(f["pts"], f["pts"][1:]):
				n = max(2, int(math.dist(a, b) / 2))
				pts += [(a[0] + (b[0] - a[0]) * t / n, a[1] + (b[1] - a[1]) * t / n) for t in range(n + 1)]
			return pts, f["hw"]
		if f["t"] == "disc":
			return [(f["c"][0] + f["r"] * math.cos(t / 32 * math.tau), f["c"][1] + f["r"] * math.sin(t / 32 * math.tau)) for t in range(32)] + [f["c"]], 0.0
		if f["t"] == "poly":
			return poly_dense(f["pts"], 2.0).tolist(), 0.0
		return [(f["c"][0] + r * math.cos(t / 90 * math.tau), f["c"][1] + r * math.sin(t / 90 * math.tau)) for r in (f["r0"], f["r1"]) for t in range(90)], 0.0

	def sdf(f, p):
		if f["t"] == "path":
			return min(dsh._seg_dist(p, a, b) for a, b in zip(f["pts"], f["pts"][1:])) - f["hw"]
		if f["t"] == "disc":
			return math.dist(p, f["c"]) - f["r"]
		if f["t"] == "poly":
			g = min(dsh._seg_dist(p, f["pts"][i - 1], f["pts"][i]) for i in range(len(f["pts"])))
			return -g if dsh._inside(p, f["pts"]) else g
		d = math.dist(p, f["c"])
		return max(f["r0"] - d, d - f["r1"])

	S = [sample(f) for f in fs]
	n = len(fs)
	adj = {i: set() for i in range(n)}
	for i in range(n):
		for j in range(n):
			if i != j and any(sdf(fs[j], p) < 0.6 + S[i][1] for p in S[i][0]):
				adj[i].add(j)
				adj[j].add(i)
	start = next(i for i, f in enumerate(fs) if f["name"] == "spawn")
	seen, todo = {start}, [start]
	while todo:
		i = todo.pop()
		for j in adj[i]:
			if j not in seen:
				seen.add(j)
				todo.append(j)
	return {f["name"]: (i in seen) for i, f in enumerate(fs)}


def sightlines(scene, cam):
	"""Rays from the join camera's eye and from the player's eye on the spawn terrace to points on each stall's front (3 across
	x 3 heights): clear if nothing but the stall itself is hit first. In frame: the stall's centre in the join camera's frame."""
	import bpy
	from bpy_extras.object_utils import world_to_camera_view
	from mathutils import Vector

	je, jl = dsh.join_cam()
	dsh.aim(cam, je, jl)
	bpy.context.view_layer.update()
	deps = bpy.context.evaluated_depsgraph_get()
	eyes = {"join": je, "spawn": (0.0, SPAWN_TOP + dsh.ROOT_H + 1.5, 0.0)}
	out = {}
	for key in LEFT + RIGHT + ("boards", "boss", "world"):
		p = dsh.PIECE[key]
		o, Xl, fr = rs.piece_frame(key)
		w, d = p["w"], p["d"]
		base = TOP + (dsh.TERRACE_TOP[key] if key in ("boss", "world") else 0.0)
		own = (f"P_{key}", "P_boss_" if key == "boss" else "~", "P_world_" if key == "world" else "~", "P_market_ring" if key == "market" else "~", "P_shop_gem" if key == "shop" else "~")
		pts = []
		for u in (-0.3, 0.0, 0.3):
			for hgt in (3.0, 7.0, 11.0):
				c = o + Xl * (u * w) + fr * (d / 2 - 1.0)
				pts.append((float(c[0]), base + hgt, float(c[1])))
		rec = {}
		for en, e3 in eyes.items():
			e = Vector((e3[0], -e3[2], e3[1]))
			clear, blockers = 0, {}
			for x, y, z in pts:
				tgt = Vector((x, -z, y))
				dist = (tgt - e).length
				dv = (tgt - e).normalized()
				o_, ob, loc = e.copy(), None, None
				while True:  # pass through the player figure standing at the spawn (the eye is inside it)
					hit, loc, _n, _i, ob, _m = scene.ray_cast(deps, o_, dv, distance=max(0.01, dist - 0.5 - (o_ - e).length))
					if hit and ob.name.startswith("Ctx_Player"):
						o_ = loc + dv * 0.05
						continue
					break
				if hit and not ob.name.startswith(own) and (loc - e).length < dist - 2.0:
					blockers[ob.name] = blockers.get(ob.name, 0) + 1
				else:
					clear += 1
			rec[en] = {"clear": f"{clear}/{len(pts)}", "blockers": blockers}
		c = world_to_camera_view(scene, cam, Vector((o[0], -o[1], base + 7.0)))
		rec["join_in_frame"] = bool(0 <= c.x <= 1 and 0 <= c.y <= 1 and c.z > 0)
		rec["join_frame_x"] = round(c.x, 2)
		out[key] = rec
	return out


def interior_split(rec, plateau):
	inside, outside = {}, {}
	for r in rec:
		b, d = bearing(r["x"], r["z"])
		tgt = inside if d < plateau.rim(b) - 0.5 else outside
		tgt[r["key"]] = tgt.get(r["key"], 0) + 1
	return inside, outside


# ---------------------------------------------------------------------------------------------------------------------------
# Renders
# ---------------------------------------------------------------------------------------------------------------------------
def plan_shot4(out, name, cam, col, world, title):
	import bpy
	from mathutils import Matrix, Vector

	import build_plaza as bp

	bp.GLOW.update(lab_white=("#FFFFFF", 1.0), lab_ink=("#15131A", 1.0), lab_cyan=("#22E0FF", 1.0), lab_yellow=("#FFE14A", 1.0), lab_pink=("#FF7AC8", 1.0))
	theta = math.atan2(-F[0], -F[1])
	extra = []
	g = bp.M("TOP_marks")
	Y = 160.0

	def label(body, x, z, size=4.6, mat_="lab_white"):
		cu = bpy.data.curves.new("lab", "FONT")
		cu.body, cu.size, cu.align_x, cu.align_y = body, size, "CENTER", "CENTER"
		cu.materials.append(bp.mat(mat_))
		ob = bpy.data.objects.new("TOP_lab", cu)
		ob.location = Vector((x, -z, Y))
		ob.rotation_euler = (0, 0, theta)
		ob.visible_shadow = False
		col.objects.link(ob)
		extra.append(ob)
		lines = body.split("\n")
		wid = max(len(s) for s in lines) * size * 0.62 + 2
		hei = len(lines) * size * 1.25 + 1.2
		g.box((wid, hei, 0.2), (x, -z, Y - 1), "lab_ink", rot=Matrix.Rotation(theta, 3, "Z"))

	moved = {"pad": tf(124, 14), "sensei": tf(80, 38), "best": tf(70, -46), "race": tf(104, 0), "isl_l": tf(33, -19), "isl_r": tf(33, 19)}
	new = {"world", "boss", "boards"}
	for p in dsh.PIECES:
		if p["key"] in ("carpet",):
			continue
		x, z = p["pos"]
		b, d = bearing(x, z)
		short = p["label"].replace(" terrace", "").replace("Gamepass pedestals", "Pedestals").replace("Summon altar court", "Summon court").replace("Sakura island", "Island")
		if p["key"] == "boss":
			short = f"BOSS GATE {CFG['boss']}"
		if p["key"] == "boards":
			short = f"LEADERBOARDS {CFG['boards']}"
		if p["key"] == "world":
			short = "WORLD PORTAL"
		label(f"{short}\n{b:+.0f} / {d:.0f}", *moved.get(p["key"], (x, z)), 4.4, "lab_yellow" if p["key"] in new else "lab_white")
	label("SPAWN", *tf(-14, 0), 4.4, "lab_cyan")
	label("koi garden", *polar(rs.POND["angle"] + 22, rs.POND["dist"] + 6), 3.6, "lab_pink")
	label("lawn (draft 3 portal)", *D3_POS["world"], 3.6, "lab_pink")
	label("lawn (draft 3 boards)", *D3_POS["boards"], 3.6, "lab_pink")
	label(title, *tf(185, -150), 4.6)
	sx, sz = tf(-200, 60)
	g.local = Matrix.Translation((sx, -sz, Y)) @ Matrix.Rotation(theta, 4, "Z")
	g.box((50, 1.6, 0.2), (0, 0, 0), "lab_white")
	g.local = Matrix.Identity(4)
	label("50 studs", *tf(-206, 60), 4.0)
	extra.append(g.build(col))
	extra[-1].visible_shadow = False
	cam.data.type, cam.data.ortho_scale = "ORTHO", 500.0
	cx, cz = tf(-38, -45)
	cam.location = Vector((cx, -cz, 600))
	cam.rotation_euler = (0, 0, theta)
	cam.data.clip_end = 2000
	sun = bpy.data.objects["Sun"]
	sun.data.use_shadow = False
	hide = [o for o in bpy.data.objects if o.name.startswith(("Ctx_Player", "W2_Island", "W2_Rift"))]
	for o in hide:
		o.hide_render = True
	dsh.render(out, name)
	sun.data.use_shadow = True
	for o in hide:
		o.hide_render = False
	for o in extra:
		bpy.data.objects.remove(o)
	cam.data.type = "PERSP"


def shots4(out, pre, cam, col, world, which):
	E = SPAWN_TOP + 7.5
	if "join" in which:
		dsh.aim(cam, *dsh.join_cam())
		dsh.render(out, pre + "join")
	if "overview" in which:
		e, l_ = polar(165, 250), polar(0, 30)
		dsh.aim(cam, (e[0], 175.0, e[1]), (l_[0], 0.0, l_[1]), fov=50)
		dsh.render(out, pre + "overview")
	if "walk_stalls" in which:
		e, l_ = polar(70, 12), polar(-96, 112)
		dsh.aim(cam, (e[0], E, e[1]), (l_[0], TOP + 5, l_[1]), fov=70)
		dsh.render(out, pre + "walk_stalls")
	if "walk_stalls_right" in which:
		e, l_ = polar(-70, 12), polar(104, 90)
		dsh.aim(cam, (e[0], E, e[1]), (l_[0], TOP + 5, l_[1]), fov=70)
		dsh.render(out, pre + "walk_stalls_right")
	if "boards" in which:
		x, z = dsh.PIECE["boards"]["pos"]
		b, d = bearing(x, z)
		e = polar(b, 40)  # from the spawn plaza's edge toward the boards, a player's eye height
		dsh.aim(cam, (e[0], SPAWN_TOP + 7.5, e[1]), (x, TOP + 9, z), fov=55)
		dsh.render(out, pre + "boards")
	if "boss" in which:
		x, z = dsh.PIECE["boss"]["pos"]
		b, d = bearing(x, z)
		e = polar(b + 8, d - 78)
		dsh.aim(cam, (e[0], 30.0, e[1]), (x, TOP + 14, z), fov=60)
		dsh.render(out, pre + "boss")
	if "top" in which:
		plan_shot4(out, pre + "top", cam, col, world, f"WORLD {world}  SAKURA DOJO HUB  draft 4 remodel ({CFG['boss']}, {CFG['boards']})\nahead (Race Start) up; right = player's right\nangle (+ right) / distance from spawn")
	if "before_after" in which and world == 1:
		old = os.path.join(D3, "w1_A_top.jpg")
		if os.path.exists(old) and os.path.exists(os.path.join(out, pre + "top.jpg")):
			rs.side_by_side(old, os.path.join(out, pre + "top.jpg"), os.path.join(out, pre + "before_after.jpg"))


# ---------------------------------------------------------------------------------------------------------------------------
# Export helpers
# ---------------------------------------------------------------------------------------------------------------------------
def write_lane_stairs(out):
	"""Draft 3's LanePath (the lane does not move: no terrace reaches it) with the stair boxes of the moved terraces, made as
	tools/blender/hub/hub_lane_stairs.luau makes them (HubLayout.Front, Sizes.Y 30, Terrace.Top / StepRise steps, StepRun 1,
	StairWidth), and draft 3's court steps."""
	d3 = json.load(open(os.path.join(D3, "lane_stairs.json")))
	boxes = []
	for key, top, sw in (("boss", 8, 20), ("world", 6, 14)):
		at = np.array(dsh.PIECE[key]["pos"])
		look = np.array(dsh.front(dsh.PIECE[key]))
		across = np.array((-look[1], look[0]))
		for i in range(1, top + 1):
			c = at + look * (30 / 2 + (i - 0.5) * 1.0)
			boxes.append([[round(float(v), 3) for v in c + look * (s1 * 0.5) + across * (s2 * sw / 2)] for s1, s2 in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
	boxes += d3["StairBoxes"][-5:]
	doc = {"LanePath": d3["LanePath"], "LaneWidth": d3["LaneWidth"], "Portal": {"At": [round(v, 2) for v in dsh.PIECE["world"]["pos"]], "Yaw": 0},
		"Source": "tools/blender/plaza/remodel_sakura_hub_d4.py write_lane_stairs (draft 3's LanePath; stair boxes of draft 4's terraces)", "StairBoxes": boxes}
	path = os.path.join(out, "lane_stairs.json")
	json.dump(doc, open(path, "w"), indent="\t")
	return path


def pieces_doc():
	out = {}
	names = {"world": "WorldPortalTerrace", "boss": "BossTerrace", "boards": "Leaderboards"}
	for k, n in names.items():
		p = dsh.PIECE[k]
		b, d = bearing(*p["pos"])
		r_, a_ = ra(*p["pos"])
		fr = dsh.front(p)
		out[n] = {"Pos": [round(p["pos"][0], 2), round(p["pos"][1], 2)], "RightAhead": [round(r_, 1), round(a_, 1)], "Polar": [round(b, 1), round(d, 1)], "Yaw": p.get("yaw", 0.0),
			"Front": [round(fr[0], 4), round(fr[1], 4)]}
	return out


# ---------------------------------------------------------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------------------------------------------------------
def patch():
	rs.apply_layout = apply_layout4
	rs.network = network4
	rs.Ground.__init__ = ground_init4
	rs.Ground.add_terraces = add_terraces4
	rs.Dresser = Dresser4


def main():
	if "--report" in sys.argv:
		write_report(OUT)
		return
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	world = int(argv[argv.index("--world") + 1]) if "--world" in argv else 1
	CFG["boss"] = argv[argv.index("--boss") + 1] if "--boss" in argv else "B1"
	CFG["boards"] = argv[argv.index("--boards") + 1] if "--boards" in argv else "L1"
	out = os.path.abspath(argv[argv.index("--out") + 1] if "--out" in argv else OUT)
	fast = "--fast" in argv
	main_cfg = CFG["boss"] == "B1" and CFG["boards"] == "L1"
	default = ["top", "join", "overview", "walk_stalls", "walk_stalls_right", "boards", "boss", "before_after"] if main_cfg else (["boss", "top"] if CFG["boss"] != "B1" else ["boards", "top"])
	which = argv[argv.index("--shots") + 1].split(",") if "--shots" in argv else default
	os.makedirs(out, exist_ok=True)
	if "--baseline" in argv:  # draft 3 as built (candidate A, unpatched): its dressing counts and triangles for the comparison
		_s, _c, col, cols, _fl, _gd, plateau, _t, _b, _r1, _r2, info, _f = rs.build(world, "A", True, [])
		dr = rs.STATE["dr"]
		ins, outs = interior_split(dr.rec, plateau)
		path = os.path.join(out, f"report_w{world}.json")
		allr = json.load(open(path)) if os.path.exists(path) else {"world": world, "runs": {}}
		allr["draft3"] = {"dressing_inside": ins, "dressing_outside": outs, "terraces": len(info["terraces"]), "tris": rs.tri_report(col, cols)}
		json.dump(allr, open(path, "w"), indent="\t", default=float)
		return
	patch()
	notes = []
	tag = f"{CFG['boss']}_{CFG['boards']}"
	if "--export" in argv:
		apply_layout4()  # the stair boxes need the moved terraces
		lsp = write_lane_stairs(out)
		rs.LANE_STAIRS = lsp
		rs.build(world, tag, True, notes)
		doc = rs.export_remodel(world, tag, out)
		doc["Draft"] = 4
		doc["Source"] = f"tools/blender/plaza/remodel_sakura_hub_d4.py --world {world} --export (draft 4, {CFG['boss']} / {CFG['boards']}; generated; do not edit)"
		doc["Portal"] = "D4"
		doc["Pieces"] = pieces_doc()
		with open(os.path.join(out, f"remodel_w{world}.json"), "w") as f:
			json.dump(doc, f, indent="\t")
			f.write("\n")
		dd = rs.export_dressing3(world, out, doc)
		dd["Portal"], dd["Draft"] = "D4", 4
		dd["Source"] = doc["Source"]
		dd["Checks"] = dd["Checks"].replace("with candidate A's positions", "with draft 4's positions") + "; lane_stairs.json of draft 4 (moved terrace stairs)"
		with open(os.path.join(out, f"dressing_w{world}.json"), "w") as f:
			json.dump(dd, f, indent="\t")
			f.write("\n")
		return
	scene, cam, col, cols, fl, gd, plateau, terrain, both, roads1, roads2, info, feats = rs.build(world, tag, fast, notes)
	import bpy

	bpy.context.view_layer.update()
	rep = {"boss": CFG["boss"], "boards": CFG["boards"], "positions": pieces_doc()}
	rep["space"] = {k: space_check(k, both, plateau, feats) for k in ("boss", "world", "boards")}
	rep["reach"] = reach(feats)
	rep["join_view"] = dsh.visibility(scene, cam, *dsh.join_cam())
	rep["sightlines"] = sightlines(scene, cam)
	dr = rs.STATE["dr"]
	ins, outs = interior_split(dr.rec, plateau)
	rep["dressing_inside"], rep["dressing_outside"] = ins, outs
	rep["info"] = {k: v for k, v in info.items() if k != "terraces"}
	rep["terraces"] = len(info["terraces"])
	rep["tris"] = rs.tri_report(col, cols)
	rep["clearance"] = rs.clearance(cols, roads1, roads2)
	rep["ground"] = dict(zip(("max_slope", "mound_max"), rs.ground_slope(gd)))
	rep["zones"] = {k: [[round(a, 1), round(b, 1)] for a, b in v] for k, v in ZONES.items()}
	rep["notes"] = notes
	print("D4", json.dumps({k: rep[k] for k in ("space", "sightlines", "dressing_inside")}), flush=True)
	pre = f"w{world}_" if main_cfg else (f"w{world}_{CFG['boss']}_" if CFG["boss"] != "B1" else f"w{world}_{CFG['boards']}_")
	shots4(out, pre, cam, col, world, which)
	path = os.path.join(out, f"report_w{world}.json")
	allr = json.load(open(path)) if os.path.exists(path) else {"world": world, "runs": {}}
	allr["runs"][tag] = rep
	json.dump(allr, open(path, "w"), indent="\t", default=float)



# ---------------------------------------------------------------------------------------------------------------------------
# Report (plain Python: --report reads report_w<n>.json and the exports)
# ---------------------------------------------------------------------------------------------------------------------------
TREE_KEYS = ("SakuraTreeA", "SakuraTreeB", "SakuraTreeC")
INTERIOR_CATS = ("trees", "bushes", "rocks", "lanterns", "benches", "beds", "petals")


def _n(d, keys=None):
	return sum(v for k, v in d.items() if keys is None or k in keys)


def write_report(out):
	L = []
	add = L.append
	add("# Sakura Dojo Hub: remodel draft 4 (less clutter, Leaderboards behind the spawn, World Portal on the Boss spot, Boss Gate back-left)")
	add("")
	add("DRAFT ONLY (design doc 4.24): nothing uploaded, src/ untouched. Owner 2026-12-02, verbatim: \"remove thesmall trees in between the okayers spawnpoint and thethe right and left merchant stallls so they hard visible, move the leaderaboards behind the character spawn point. should be to the right of the spawnaltar and along the paving of the road (closes off one of the roads). Replace Boss Gate location with world gate and then have boss gate shoft alll the way down to the left of the shop merchant. Remove as much visual clutter and detail, the detail of the roads are good but too muhc trees, can minimize them and make them smaller\", then \"only have bigger sakura trees on the very outside of the spawnlocation\".")
	add("")
	add("Script: `tools/blender/plaza/remodel_sakura_hub_d4.py` (imports draft 3's `remodel_sakura_hub.py` and patches it at run time; draft 3 is unchanged and still reproducible with its own command). "
		"`blender -b --factory-startup -P tools/blender/plaza/remodel_sakura_hub_d4.py -- --world 1|2 [--boss B1|B2] [--export] [--baseline]`; this report: `... -- --report` (Blender's Python). Frame: spawn (0, 0), FACING (-0.7328, 0.6805), RIGHT (-0.6805, -0.7328); (right, ahead) in studs; angle / distance from the spawn, + right; yaw = degrees off facing the spawn, + right.")
	add("")
	reps = {}
	for w in (1, 2):
		p = os.path.join(out, f"report_w{w}.json")
		if os.path.exists(p):
			reps[w] = json.load(open(p))
	if 1 not in reps:
		open(os.path.join(out, "report.md"), "w").write("\n".join(L) + "\n")
		return
	r1 = reps[1]
	main = r1["runs"].get("B1_L1", {})
	b2 = r1["runs"].get("B2_L1", {})
	add("## Choices")
	add("")
	add("- **World Portal** (terrace and portal) on the Boss terrace's draft-3 spot, yaw 0: it faces the spawn and its road, which is the Boss Gate's old road straight up its axis (`portal (the Boss Gate's road)`, 10 wide) with the old stair-foot plaza (r 12) and the Best Roll link. The draft-3 portal roads (`boss + portal trunk`, `portal road`, `boards - portal`) are gone.")
	add("- **Its draft-3 spot** (-67 / 128) becomes **plain lawn** (no pond: the koi pond never stood there; it stays at its own spot +30 / 64, draft 2's portal spot, as in draft 3, and only its rim rocks were thinned from 7 to 4).")
	add("- **Leaderboards: L1**, behind the spawn and right of the Summon altar court, between the gate ring and the Items stall, facing the spawn, standing across draft 3's **`items - court gate 270`** path, which is therefore closed there (fix 2026-12-02, contract `paths_items_gate270_closed`: draft 3's straight line only clipped the row's far corner, so the path now bends 6 studs in front of the row and meets it square on through the post 6 studs from the middle (the built row is solid at walking height only at its posts), ending 1 behind the row's line so its round end stops at the back face; no paving continues past the boards toward gate 270, lawn there; the side gate 090 and 270 stubs now run through their gates onto the court walk, r 60, instead of stopping 0.6 short of it, and two 4-wide `court walk link` paths at r 60 join the walk's side arcs to the court approach, as the built walk leaves out its segments over the stairs' corners; the ring's trees draw from their own seed and 30% of candidates are skipped, not 45%). Every piece is still reached on paving: Items by the right street, the side gate 270 from the court walk inside the ring, the court by its approach. A plaza (r 9) is laid at the boards' front where the path from the Items stall now ends. The boards' draft-3 spot (-68 / 77) is lawn; its spur, plaza and `boards - index` link are gone.")
	add("- **Only one road fits.** The search (boards 47 x 8 facing the spawn, every spot behind the spawn and right of the court at 2-stud steps: 2+ from roads, 3+ off the runner lane, 4+ off the court's wall and main gate, 4+ off every stall, outside the spawn plaza) found two roads the boards can stand across: `items - court gate 270` (13 spots) and the right street's first leg at about (+38, -16) (28 spots). The second is **not used**: it stands 0-2 studs off the spawn plaza, and the 47-wide, 20.8-tall row would stand between the spawn and Quests, Team and Items (bearings about 85 to 140), against item 1 of this request, so it is not drafted. **L2** (rendered) is a second spot on the same path: 14 further back and turned 10 degrees left. Seen from the spawn, less of the row stands behind the Items stall (spawn-eye rays 4/9 clear against 3/9). It is only 3.4 from the court's wall and also stands across the short `gate 270` stub.")
	add("- **Seen from the spawn, the Leaderboards stand behind the Items stall** (both lie on bearing about 135 to 136). The 20.8-tall boards show their upper half and crowns over the stall (`w<n>_boards.jpg`), but the Items stall covers their lower panels. This is the price of \"between the court and Team/Items, across a road\". The other way out is to swap the Items stall and the boards (the boards on the Items spot, Items on L1). That needs an owner answer.")
	add("- **Boss Gate: B1** (main), the back-left corner past the Shop, in line with the left row, facing the spawn, with its own road from the spawn plaza (draft 3's behind-left garden walk widened to 10, `boss road`), a stair-foot plaza (r 12), a link from the Shop's plaza (`shop - boss`) and on to the court's side gate 090 (`boss - court gate 090`, replacing draft 3's `shop - court gate 090`).")
	add("- **B2 does not fit as asked** (left of the Shop, toward the rim). Between the Shop's outer face and the runner lane there are about 28 studs, and the terrace with its stairs needs 38 x 40 plus margins. The search over every spot and yaw (-90 to +90) back-left of the Shop found that the nearest fit is 64 studs from that spot, in the same corner as B1. **B2 as rendered** is that nearest fit: the same corner, turned 90 degrees so its stairs face the court's side gate 090.")
	add("")
	add("## Positions (both worlds)")
	add("")
	add("| Piece | World (x, z) | (right, ahead) | angle / dist | Yaw |")
	add("|---|---|---|---|---|")
	nm = {"WorldPortalTerrace": "World Portal terrace and portal", "BossTerrace": "Boss Gate terrace and gate (B1)", "Leaderboards": "Leaderboards (L1)"}
	for k, v in main.get("positions", {}).items():
		add(f"| {nm[k]} | ({v['Pos'][0]}, {v['Pos'][1]}) | ({v['RightAhead'][0]}, {v['RightAhead'][1]}) | {v['Polar'][0]:+.1f} / {v['Polar'][1]} | {v['Yaw']:g} |")
	l2 = r1["runs"].get("B1_L2", {})
	if l2:
		v = l2["positions"]["Leaderboards"]
		add(f"| Leaderboards (L2, alternative) | ({v['Pos'][0]}, {v['Pos'][1]}) | ({v['RightAhead'][0]}, {v['RightAhead'][1]}) | {v['Polar'][0]:+.1f} / {v['Polar'][1]} | {v['Yaw']:g} |")
	if b2:
		v = b2["positions"]["BossTerrace"]
		add(f"| Boss Gate terrace and gate (B2, nearest fit) | ({v['Pos'][0]}, {v['Pos'][1]}) | ({v['RightAhead'][0]}, {v['RightAhead'][1]}) | {v['Polar'][0]:+.1f} / {v['Polar'][1]} | {v['Yaw']:g} |")
	add("")
	add("Unchanged: every other piece (draft 3's positions). Old spots: Boss terrace (-13.9, 111.1) is now the World Portal's; draft 3's World Portal (43.5, 120.4) and Leaderboards (27.4, 71.9) are lawn.")
	add("")
	add("## Space checks (plan studs; negative = overlap)")
	add("")
	add("Rim: inside the smaller of HubLayout's baked rim and the draft's plateau rim. Lane: to the runner lane strip's edge (HubLayout.LanePath, 1.2 wide). Road: to the outer wall face of every track road of both worlds (rule: 2). Court: to the gate ring's wall (r 63, 1.3 thick) or the main gate's platform and lanterns.")
	add("")
	add("| Piece | rim | lane | road | court | Shop | Market | Index | Items | Team | on paths |")
	add("|---|---|---|---|---|---|---|---|---|---|---|")
	rows = [("Boss Gate B1", main.get("space", {}).get("boss")), ("Boss Gate B2", b2.get("space", {}).get("boss") if b2 else None), ("Leaderboards L1", main.get("space", {}).get("boards")), ("Leaderboards L2", r1["runs"].get("B1_L2", {}).get("space", {}).get("boards")), ("World Portal", main.get("space", {}).get("world"))]
	for n, s in rows:
		if s:
			add(f"| {n} | {s['rim']} | {s['lane']} | {s['road']} | {s['court']} | {s.get('shop', '-')} | {s.get('market', '-')} | {s.get('index', '-')} | {s.get('items', '-')} | {s.get('team', '-')} | {', '.join(s['on_paths']) or '-'} |")
	add("")
	add("Reachability on paving from the spawn plaza (paths, plazas and the court walk that touch are linked; the closed path is cut where the boards stand):")
	for tag, run in sorted(r1["runs"].items()):
		bad = [k for k, v in run.get("reach", {}).items() if not v]
		add(f"- {tag}: " + ("every paved feature reached" if not bad else "NOT reached: " + ", ".join(bad)))
	add("")
	add("Runner lane: no terrace, board or new plaza is on it (the lane values above); the lane path is draft 3's (no terrace comes near it, so HubLayout's portal detour stays off).")
	add("")
	for w, r in sorted(reps.items()):
		m = r["runs"].get("B1_L1")
		if not m:
			continue
		add(f"## World {w}")
		add("")
		add("### Sightlines from the join camera (CAMERA_SPEC \"Join\", Head 7.0) and from the player's eye on the spawn terrace")
		add("")
		add("Rays to 9 points on each stall's front (3 across x 3 heights, 3 to 11 over its floor); clear = the first thing hit is the stall itself. \"In join frame\" = the stall's centre inside the join camera's 16:9, 70-degree frame.")
		add("")
		add("| Stall | join camera clear | blockers | spawn eye clear | in join frame |")
		add("|---|---|---|---|---|")
		for k, v in m["sightlines"].items():
			bl = ", ".join(f"{a} {b}" for a, b in v["join"]["blockers"].items()) or "-"
			add(f"| {k} | {v['join']['clear']} | {bl} | {v['spawn']['clear']} | {'yes' if v['join_in_frame'] else 'no'} |")
		add("")
		add("No tree, bush, rock, bed, bench or lantern stands in any clear zone (the hull of the spawn, the join camera and each stall's footprint, grown by 4); the mounds are flattened there. No stall is hidden by dressing. The side stalls are out of the join camera's frame at any planting: they stand 70 to 140 degrees off its axis, and the frame reaches about 51 degrees each side. They are fully seen when the player turns, from the join camera's eye and from the spawn. The only blocked rays are piece against piece: Quests 1/9 by the pedestal row's wall, the Leaderboards by the Items stall in front of them (their upper half shows), and the World Portal 2/9 from the spawn eye by the left BlossomIsland's own small tree.")
		jv = m["join_view"]
		add("")
		add(f"Join view: Race Start {jv['Race Start gate']['mesh_vertices_in_frame_pct']}% of its mesh in frame, {jv['Race Start gate']['seen_pct']}% seen; World Portal (on the Boss spot) {jv['World Portal']['mesh_vertices_in_frame_pct']}% in frame, {jv['World Portal']['seen_pct']}% seen, margin {jv['World Portal']['mesh_margin_px']} px.")
		add("")
		add("### Dressing before (draft 3, candidate A) and after")
		add("")
		d3 = r.get("draft3")
		if d3:
			bi, bo = d3["dressing_inside"], d3["dressing_outside"]
			ai, ao = m["dressing_inside"], m["dressing_outside"]
			add("| Count (copies in the scene) | draft 3 | draft 4 |")
			add("|---|---|---|")
			add(f"| Trees inside the plateau (incl. the 2 BlossomIsland trees) | {_n(bi, TREE_KEYS)} | {_n(ai, TREE_KEYS)} |")
			add(f"| Trees on the rim and hillside (outside) | {_n(bo, TREE_KEYS)} | {_n(ao, TREE_KEYS)} |")
			add(f"| Planted terraces | {d3['terraces']} | {m['terraces']} |")
			for lab, keys in (("Bushes and shrubs inside", ("SakuraBushA", "SakuraBushB", "SakuraBushC", "SakuraBushFar", "X_Shrub")), ("Rocks and moss inside", ("RockSetA", "RockSetB", "RockSetC", "X_Moss")), ("Lanterns inside (8 carpet lanterns kept)", ("StoneLanternA", "StoneLanternB")), ("Benches inside", ("X_Bench",)), ("Flower beds inside", ("FlowerBed",))):
				add(f"| {lab} | {_n(bi, keys)} | {_n(ai, keys)} |")
			tb, ta = _n(bi), _n(ai)
			add(f"| **All interior dressing** | **{tb}** | **{ta}** ({100 * (tb - ta) / max(tb, 1):.0f}% less) |")
			add("")
			sc = "Interior tree scale: draft 3 0.75-1.45 (terraces up to 1.5); draft 4 about 0.45-0.87 (60%); outside: draft 3 0.85-1.5, draft 4 1.15-1.85 where the canopy keeps 1.6 off the runner lane and 3 off the roads, else shrunk to 1.0 or skipped (bigger, owner)."
			add(sc)
			add("")
			add("| Triangles (scene) | draft 3 | draft 4 |")
			add("|---|---|---|")
			ti3 = sum(d3["tris"].get(c, 0) for c in INTERIOR_CATS)
			ti4 = sum(m["tris"].get(c, 0) for c in INTERIOR_CATS)
			for c in INTERIOR_CATS + ("ring", "paving", "kerbs", "pieces", "court", "gates", "ground", "walls", "water"):
				add(f"| {c} | {d3['tris'].get(c, 0):,} | {m['tris'].get(c, 0):,} |")
			add(f"| interior dressing (trees..petals) | {ti3:,} | {ti4:,} ({100 * (ti3 - ti4) / max(ti3, 1):.0f}% less) |")
			add(f"| **whole scene** | **{d3['tris']['scene_total']:,}** | **{m['tris']['scene_total']:,}** |")
			add(f"| whole scene without the track roads | {d3['tris']['scene_total_without_roads']:,} | {m['tris']['scene_total_without_roads']:,} |")
		add("")
		dp4, dp3 = os.path.join(out, f"dressing_w{w}.json"), os.path.join(D3, f"dressing_w{w}.json")
		if os.path.exists(dp4) and os.path.exists(dp3):
			a, b = json.load(open(dp3)), json.load(open(dp4))

			def split(doc):
				ins, outs = {}, {}
				for q in doc["Instances"]:
					tgt = outs if q["Group"] in ("Ring", "Ridge", "Railing", "Cliff") else ins
					tgt[q["Key"]] = tgt.get(q["Key"], 0) + 1
				return ins, outs

			ai_, ao_ = split(a)
			bi_, bo_ = split(b)
			add(f"Game export (`dressing_w{w}.json`, what the build places after the 2-stud, lane, stair and budget checks): interior {_n(ai_)} -> {_n(bi_)} copies (trees {_n(ai_, TREE_KEYS)} -> {_n(bi_, TREE_KEYS)}), outside (ring, ridge torii, railing, waterfalls) {_n(ao_)} -> {_n(bo_)} (ring trees {_n(ao_, TREE_KEYS)} -> {_n(bo_, TREE_KEYS)}); dressing triangles {a['TotalTris']:,} -> {b['TotalTris']:,}; dropped by the checks {len(b['Dropped'])}.")
			add("")
		cl = m["clearance"]
		add("Road clearance by category (min of both worlds' roads, rule 2): " + ", ".join(f"{k} {min(v['w1'], v['w2'])}" for k, v in cl.items()) + ".")
		add("")
		add("Renders: " + ", ".join(f"`{f}`" for f in sorted(os.listdir(out)) if f.startswith(f"w{w}_") and f.endswith(".jpg")))
		add("")
	add("Note: the B2 and L2 runs above were measured before the 2026-12-02 export fixes (closed-path bend, World Portal clear zone, part-box clearing); B1 / L1 and the exports are current.")
	add("")
	add("## Exports (main candidate B1 / L1, both worlds)")
	add("")
	add("- `remodel_w1.json`, `remodel_w2.json`: draft 3's format (paths, plazas, polys, rings, terraces, mounds, pond, paving), plus `Draft` 4 and `Pieces` (the moved pieces' positions, yaw and front; HubLayout must take these at build).")
	add("- `dressing_w1.json`, `dressing_w2.json`: draft 3's format; every copy's kit part boxes (scaled, both import turns) stay 4 + 1 off every clear zone (the stalls, the Leaderboards, the Boss Gate and the World Portal), as the contract's `dressing_sightlines_clear` measures; checked against `lane_stairs.json` of this folder (draft 3's LanePath with the stair boxes of the moved Boss and World Portal terraces and the court's steps).")
	add("")
	add("## Rules to record before any build (not changed here)")
	add("")
	add("- Design doc 4.43 \"Sakura Dojo Hub\" item 1: \"Ahead-left on a raised terrace with stairs: the Boss Gate\" and \"Left, front to back: Leaderboards, Index, Market, Shop\" (and item 12's World Portal beside the Boss Gate). This request moves the World Portal onto the Boss spot, the Boss Gate back-left past the Shop and the Leaderboards behind-right. The owner's words cover it; the lead records it as item 13 and in WRS 4.5 before code.")
	add("- Item 12 says the World Portal is out of the join view. On the Boss spot it is **whole in the join view** (numbers above), which meets the older \"whole if in view\" rule. Please confirm \"whole in the join view\" with the owner (or ask for a nudge).")
	add("- Item 7 (\"many sakura trees (woods on the mountain ring, two by the carpet, two by the altar)\") and item 9's \"many small sakura bushes and more decoration\" are reversed inside the plateau by this request. Kept: the two small BlossomIsland trees by the carpet (SpawnArea's own) and the two trees that are part of the approved altar gate ring model.")
	add("- HubLayout.Positions / Yaw (WorldPortalTerrace, WorldPortal, BossTerrace, Leaderboards) and HubLayout.Lane's portal-detour note need the values above; HubPrompts and tests that use the old spots follow.")
	open(os.path.join(out, "report.md"), "w").write("\n".join(L) + "\n")
	print("REPORT", os.path.join(out, "report.md"))


if __name__ == "__main__":
	main()
