"""Sakura Dojo Hub remodel, draft 3 (owner 2026-12-02; candidate A approved 2026-12-02, design doc 4.43 item 12, WRS 4.5
"Remodel draft 3"). The renders are drafts (design doc 4.24); --export (candidate A) writes the game's inputs, remodel_w<n>.json
and dressing_w<n>.json (tools/blender/hub/write_hub_remodel.py and write_hub_dressing.py turn them into src/shared/HubRemodel.luau
and HubDressing.luau). Nothing here uploads.

Owner, verbatim: "populate the terrain with roads and pavement, it looks too barren and flat. Move the world gate towrads the
gate altar area (but away from it), draft this for me. Spawn altar should ghave gates around it and lobby terrain all over
should just in general be more aesthetic and detailed. Show me a full blender remodel". Answers (2026-12-02): World Portal
"Draft both, I'll pick" (A toward the Boss Gate, B toward the Summon altar court); roads "Stone paths between pieces".

What it does: the draft-2 scene of tools/blender/plaza/draft_sakura_hub.py (imported, never edited: roads from the game's
track data, plateau, mountain ring with the 35-degree rule, railing, runner lane, sky) minus its blockout pieces and dressing,
then:
  - the real hub piece models (build/hub/pieces/<set>_w1|w2 GLBs: gates, stalls, boards, altar court, dressing kit, spawn
    terrace; the WorldGate / BossGate GLBs of the plaza set) at the layout's positions;
  - the altar gate ring (assets/hub_pieces/altar_gates/altar_gates_w<n>.blend, collection AltarGates, court-local);
  - a stone path network (kerbs, tile and flagstone paving, brick bands, a paved plaza at each piece, a paved walk round the
    court inside the gate ring), stone lanterns and benches along it;
  - a planted plateau: gentle mounds between the paths, raised planted terraces with stone retaining walls (and steps),
    grass with colour variation, flower beds, sakura trees of several sizes, bushes, rocks, moss, fallen petals, a koi pond
    with a red bridge on the old World Portal spot;
  - a richer outside: layered hillside colour, tree clusters and rock outcrops, still 2+ studs off every road.
  - the World Portal on candidate A (toward the Boss Gate) or B (toward the Summon altar court): --portal A|B.

Frame: draft_sakura_hub.py's (spawn (0, 0), facing F, right R, world (x, z), Blender (x, -z, y)).

Headless:  blender -b --factory-startup -P tools/blender/plaza/remodel_sakura_hub.py -- --world 1|2 --portal A|B
           [--out assets/hub_draft3] [--fast] [--shots top,overview,join,refview,walk_stalls,walk_altar,track_a,track_b,before_after]
Writes <out>/w<n>_<portal>_<shot>.jpg, merges its numbers into <out>/report_w<n>.json and rewrites <out>/report.md.
Export:    ... -- --world 1|2 --portal A --export   writes <out>/remodel_w<n>.json and <out>/dressing_w<n>.json (the game's inputs:
           tools/blender/hub/write_hub_remodel.py, tools/blender/hub/write_hub_dressing.py); reads assets/hub_draft3/lane_stairs.json
           (lune run tools/blender/hub/hub_lane_stairs.luau assets/hub_draft3/lane_stairs.json) and the dressing / dressing3 /
           altar_gates export manifests. No renders.
"""

import json
import math
import os
import random
import sys
import time

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import draft_sakura_hub as dsh  # noqa: E402  (draft 2: frame, roads, plateau, terrain, cameras; imported, never edited)
from draft_sakura_hub import CLEAR, F, GROUND, R, SPAWN_TOP, TOP, bearing, polar, tf  # noqa: E402

ROOT = dsh.ROOT
HUB = os.path.join(ROOT, "build", "hub", "pieces")
# The WorldGate / BossGate GLBs (plaza set, build/ is not in git): the repo's build folder, else env HUB_PLAZA_PIECES, else a
# sibling checkout that holds them.
PLAZA_DIRS = [os.environ.get("HUB_PLAZA_PIECES", ""), os.path.join(ROOT, "build", "plaza", "pieces"), "/home/dev/AnimeRun/agents/feature-alex-agent-1/build/plaza/pieces"]
GATES_BLEND = os.path.join(ROOT, "assets", "hub_pieces", "altar_gates", "altar_gates_w{}.blend")
OLD_OVERVIEW = os.path.join(ROOT, "assets", "hub_draft", "w1_overview.jpg")
MANIFESTS = os.path.join(ROOT, "assets", "hub_pieces", "{}", "export_manifest_w{}.json")

# ---------------------------------------------------------------------------------------------------------------------------
# World Portal candidates and the nudges each needs (every other position is draft 2's, assets/hub_draft/report.md)
# ---------------------------------------------------------------------------------------------------------------------------
CANDIDATES = {
	"A": {"angle": -67.0, "dist": 128.0, "yaw": -30.0, "neighbour": "boss", "label": "toward the Boss Gate (ahead-left)"},
	"B": {"angle": 118.0, "dist": 57.0, "yaw": -15.0, "neighbour": "court", "label": "toward the Summon altar court (behind-right)"},
}
# key -> (angle, dist, why); filled per candidate
NUDGES = {
	"A": {"boards": (-68.0, 77.0, "-63 / 128 -> -68 / 77: candidate A takes the Leaderboards' spot; moved in front of the Index (still first on the left, front to back), 9.7 from the Boss terrace, 7.9 from the Index, 25 from the portal terrace, out of the join view")},
	"B": {},
}

COURT_WALK = (52.3, 62.4)  # the paved walk between the court's coping and the gate ring's inner face (altar_gates notes.md)
COURT_KEEP = 66.0  # no mound, tree or bush inside this radius of the court centre (lead, 2026-12-02)
POND = {"angle": 30.0, "dist": 64.0, "a": 12.5, "b": 8.0}  # the koi pond on the old World Portal spot (+26 / 72)

rng = random.Random(3)
# ground colours: the plateau's grass (base, light, dark, moss, earth) and the ring's hillside (low, mid, deep, crest, rock, cliff)
GRASS_PAL = {1: ("#6F9A4E", "#86AE5A", "#557F3F", "#7FA556", "#7C6448"), 2: ("#4F7A52", "#5F8C5E", "#3E6346", "#6A8C55", "#6A5650")}
HILL_PAL = {1: ("#6E9A4C", "#4F7C3F", "#3F6B3A", "#86A65A", "#8A8076", "#9E8FA0"), 2: ("#4F7550", "#3D6046", "#30513F", "#6A8458", "#7A7080", "#8A7E9C")}
POND_REC = []  # --export: the pond's pieces as build_pond places them ({kind, x, z, y, face, scale})
STATE = {}  # --export: the last build's fields, ground, dressing and network


def smooth(x, a, b):
	t = np.clip((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)


def apply_layout(portal):
	"""Move the World Portal to the candidate and apply its nudges, in draft_sakura_hub's own PIECE table (so its footprint,
	clearance and view helpers measure the new layout)."""
	c = CANDIDATES[portal]
	W = dsh.PIECE["world"]
	W["pos"] = polar(c["angle"], c["dist"])
	W["yaw"] = c["yaw"]
	for key, (a, d, _why) in NUDGES[portal].items():
		dsh.PIECE[key]["pos"] = polar(a, d)


# ---------------------------------------------------------------------------------------------------------------------------
# Signed distance helpers (numpy, world x z)
# ---------------------------------------------------------------------------------------------------------------------------
def seg_d(PX, PZ, a, b):
	ex, ez = b[0] - a[0], b[1] - a[1]
	L = max(ex * ex + ez * ez, 1e-9)
	t = np.clip(((PX - a[0]) * ex + (PZ - a[1]) * ez) / L, 0, 1)
	return np.hypot(PX - a[0] - t * ex, PZ - a[1] - t * ez)


def poly_sdf(PX, PZ, poly):
	P = np.asarray(poly, float)
	d = np.full(PX.shape, 1e9)
	ins = np.zeros(PX.shape, bool)
	for i in range(len(P)):
		a, b = P[i], P[i - 1]
		d = np.minimum(d, seg_d(PX, PZ, a, b))
		dz = b[1] - a[1]
		ins ^= ((a[1] > PZ) != (b[1] > PZ)) & (PX < (b[0] - a[0]) * (PZ - a[1]) / (dz if dz != 0 else 1e-9) + a[0])
	return np.where(ins, -d, d)


def piece_frame(key):
	"""(origin, local +X, local -Y = front) of a piece in world x z."""
	p = dsh.PIECE[key]
	fr = dsh.front(p)
	return np.array(p["pos"]), np.array((fr[1], -fr[0])), np.array(fr)


def court_frame():
	cx, cz = dsh.PIECE["court"]["pos"]
	n = math.hypot(cx, cz)
	fw = np.array((-cx / n, -cz / n))  # local -Y: toward the spawn
	return np.array((cx, cz)), np.array((fw[1], -fw[0])), -fw  # origin, local +X, local +Y


def court_pt(lx, ly):
	o, X, Y = court_frame()
	return tuple(o + lx * X + ly * Y)


def front_pt(key, extra):
	"""World point extra studs in front of a piece's footprint (toward the spawn), on its axis."""
	p = dsh.PIECE[key]
	o, _X, fr = piece_frame(key)
	d = p["d"] / 2
	if key in ("boss", "world"):
		d += dsh.TERRACE_TOP[key]  # the stairs
	return tuple(o + fr * (d + extra))


# ---------------------------------------------------------------------------------------------------------------------------
# The path network: features (capsule polylines, discs, polygons, rings), each with a paving kind
# ---------------------------------------------------------------------------------------------------------------------------
def network(portal, plateau):
	feats = []

	def path(pts, w, kind="main", lit=True, name=""):
		feats.append({"t": "path", "pts": [tuple(p) for p in pts], "hw": w / 2, "kind": kind, "lit": lit, "name": name})

	def disc(c, r, kind="plaza", name="", band=True):
		feats.append({"t": "disc", "c": tuple(c), "r": r, "kind": kind, "name": name, "band": band})

	def poly(pts, kind="plaza", name=""):
		feats.append({"t": "poly", "pts": [tuple(p) for p in pts], "kind": kind, "name": name})

	# spawn plaza round the spawn terrace (r 26), the carpet avenue and the Race Start plaza
	disc((0, 0), 37, "plaza", "spawn")
	poly([tf(24, -12), tf(96, -12), tf(96, 12), tf(24, 12)], "main", "carpet avenue")
	poly([tf(82, -46), tf(112, -46), tf(112, 40), tf(82, 40)], "plaza", "race plaza")
	# Boss Gate: straight up its axis from the spawn plaza to the stair foot, plaza there
	bf = front_pt("boss", 4)
	path([polar(-40, 34), bf], 10, "main", name="boss")
	disc(bf, 12, "plaza", "boss stair foot")
	path([tf(88, -33), front_pt("boss", 2)], 6, "garden", name="best roll - boss")
	# World Portal (candidate)
	wf = front_pt("world", 4)
	wb, wd = bearing(*wf)
	if portal == "A":  # owner 2026-12-02 "make sure there is a road path to World Gate": a full-width road of its own from the
		# spawn plaza, sharing the Boss Gate's line to -40 / 70 (the Leaderboards stand in the straight line from the spawn),
		# then its own branch to the portal stair foot, plus a link from the Leaderboards' plaza
		path([polar(-40, 34), polar(-40, 70)], 12, "main", name="boss + portal trunk")
		path([polar(-40, 70), wf], 12, "main", name="portal road")
		path([front_pt("boards", 5), wf], 6, "garden", name="boards - portal")
	disc(wf, 11, "plaza", "portal stair foot")
	# Leaderboards
	lf = front_pt("boards", 5)
	path([polar(bearing(*lf)[0], 34), lf], 9, "main", name="boards")
	disc(lf, 13, "plaza", "boards")
	# Left street: Index, Market, Shop
	fi, fm, fs = front_pt("index", 5), front_pt("market", 5), front_pt("shop", 5)
	path([polar(-90, 34), fi, fm, fs], 10, "main", name="left street")
	for c, n in ((fi, "index"), (fm, "market"), (fs, "shop")):
		disc(c, 10, "plaza", n)
	path([lf, fi], 6, "garden", name="boards - index")
	# Right street: Pedestals, Quests, Team, Items
	fp, fq, ft, fit = front_pt("peds", 5), front_pt("quests", 5), front_pt("team", 5), front_pt("items", 5)
	path([polar(88, 34), fp, fq, ft, fit], 10, "main", name="right street")
	for c, n in ((fp, "peds"), (fq, "quests"), (ft, "team"), (fit, "items")):
		disc(c, 9, "plaza", n)
	if portal == "B":
		path([polar(wb, 34), wf], 10, "main", name="portal")
	# Summon court: the main approach through the main gate (court-local (0, -64)) to the stairs, the walk inside the ring
	co, cX, cY = court_frame()
	poly([court_pt(-22, -52), court_pt(22, -52), court_pt(22, -78), polar(196, 30), polar(164, 30), court_pt(-22, -78)], "main", "court approach")
	feats.append({"t": "ring", "c": tuple(co), "r0": COURT_WALK[0], "r1": COURT_WALK[1], "kind": "court", "name": "court walk"})
	# garden links to the side gates (court-local bearings 90 and 270, r 63) from the stall streets
	g090, g270 = court_pt(72, 0), court_pt(-72, 0)
	path([fs, court_pt(78, -40), g090], 6, "garden", name="shop - court gate 090")
	path([g090, court_pt(63, 0)], 8, "garden", name="gate 090")
	path([fit, g270], 6, "garden", name="items - court gate 270")
	path([g270, court_pt(-63, 0)], 8, "garden", name="gate 270")
	# koi garden on the old World Portal spot: a stroll from the carpet avenue over the pond to the pedestals
	pc = polar(POND["angle"], POND["dist"])
	path([tf(52, 12), pc, fp], 6, "garden", name="koi bridge")
	# behind-left garden walk between the Shop and the court
	path([polar(-135, 36), polar(-136, 95), polar(-128, 150)], 6, "garden", name="behind-left garden")
	# the promenade under the runner lane
	feats.append({"t": "lane", "hw": 2.6, "kind": "promenade", "name": "lane promenade"})
	return feats


# ---------------------------------------------------------------------------------------------------------------------------
# Fields on the 1-stud grid over the plateau
# ---------------------------------------------------------------------------------------------------------------------------
class Fields:
	def __init__(self, plateau, roads_both, feats, terrain):
		self.pl, self.terrain = plateau, terrain
		pts = np.array([polar(b, plateau.rim(b)) for b in range(-180, 180)])
		x0, x1 = math.floor(pts[:, 0].min() / 2) * 2 - 6, math.ceil(pts[:, 0].max() / 2) * 2 + 6
		z0, z1 = math.floor(pts[:, 1].min() / 2) * 2 - 6, math.ceil(pts[:, 1].max() / 2) * 2 + 6
		self.xs, self.zs = np.arange(x0, x1 + 0.1, 1.0), np.arange(z0, z1 + 0.1, 1.0)
		X, Z = np.meshgrid(self.xs, self.zs)
		self.X, self.Z = X, Z
		t, o = X * F[0] + Z * F[1], X * R[0] + Z * R[1]
		self.B = np.degrees(np.arctan2(o, t))
		self.Rr = np.hypot(X, Z)
		rim = np.interp(self.B, plateau.betas, plateau.rim_arr, period=360)
		bank = np.interp(self.B, plateau.betas, plateau.bank_arr, period=360)
		self.rim = rim
		self.u = self.Rr - rim  # < 0 inside the plateau
		self.lane_r = rim - (6.0 + 4.0 * bank)
		self.lane = np.abs(self.Rr - self.lane_r)
		self.inside = self.u < 0
		flat = np.stack([X.ravel(), Z.ravel()], 1)
		self.road = roads_both.dist(flat).reshape(X.shape)
		# pieces (footprints as drafted; carpet and pad are paving, not obstacles)
		self.piece = np.full(X.shape, 1e9)
		self.piece_key = {}
		for p in dsh.PIECES:
			if p["key"] in ("carpet", "pad", "court"):
				continue
			s = poly_sdf(X, Z, dsh.piece_poly(p))
			self.piece = np.minimum(self.piece, s)
		self.spawn = self.Rr - 26.0
		co, _X, _Y = court_frame()
		self.dcourt = np.hypot(X - co[0], Z - co[1])
		pc = polar(POND["angle"], POND["dist"])
		self.pond_c = pc
		# pond ellipse: its short axis along the bridge path (carpet side -> pedestals)
		fp = front_pt("peds", 5)
		a0 = tf(52, 12)
		dv = np.array(fp) - np.array(a0)
		dv /= np.linalg.norm(dv)
		self.pond_axis = dv
		lu = (X - pc[0]) * dv[0] + (Z - pc[1]) * dv[1]
		lv = -(X - pc[0]) * dv[1] + (Z - pc[1]) * dv[0]
		k = np.hypot(lu / POND["b"], lv / POND["a"])
		wob = 1 + 0.08 * np.sin(np.arctan2(lv, lu) * 3 + 0.7)
		self.pond = (k - wob) * min(POND["a"], POND["b"])  # ~studs, < 0 in the water
		self.feats = feats
		self.pave_eval()

	def feat_sdf(self, f, X, Z):
		if f["t"] == "path":
			d = np.full(X.shape, 1e9)
			for a, b in zip(f["pts"], f["pts"][1:]):
				d = np.minimum(d, seg_d(X, Z, a, b))
			return d - f["hw"]
		if f["t"] == "disc":
			return np.hypot(X - f["c"][0], Z - f["c"][1]) - f["r"]
		if f["t"] == "poly":
			return poly_sdf(X, Z, f["pts"])
		if f["t"] == "ring":
			d = np.hypot(X - f["c"][0], Z - f["c"][1])
			return np.maximum(f["r0"] - d, d - f["r1"])
		if f["t"] == "lane":
			s = self.lane - f["hw"]
			gap = (self.B > dsh.GAP[0] - 2) & (self.B < dsh.GAP[1] + 2)
			return np.where(gap, 1e9, s)
		raise ValueError(f["t"])

	def pave_eval(self):
		X, Z = self.X, self.Z
		sd = np.full(X.shape, 1e9)
		kind = np.zeros(X.shape, np.int8)
		kinds = ["main", "plaza", "garden", "court", "promenade"]
		for f in self.feats:
			s = self.feat_sdf(f, X, Z)
			k = kinds.index(f["kind"])
			better = s < sd
			kind = np.where(better, k, kind)
			sd = np.minimum(sd, s)
		self.kinds = kinds
		self.kind = kind
		# clip: 1 inside the rim, 2.5 off every road, out of the court's sunken disc, out of the pond (the bridge spans it)
		sd = np.maximum(sd, self.u + 1.0)
		sd = np.maximum(sd, 2.6 - self.road)
		sd = np.maximum(sd, COURT_WALK[0] - self.dcourt)
		sd = np.maximum(sd, -(self.pond - 0.6))
		self.pave = sd

	def at(self, arr, x, z):
		i = int(round(z - self.zs[0]))
		j = int(round(x - self.xs[0]))
		if 0 <= i < arr.shape[0] and 0 <= j < arr.shape[1]:
			return float(arr[i, j])
		return 1e9 if arr is not self.u else 1e9


# ---------------------------------------------------------------------------------------------------------------------------
# Join view projection (the draft's SpawnArea JOIN_CAMERA, Roblox's 70-degree vertical field of view, 16:9)
# ---------------------------------------------------------------------------------------------------------------------------
class JoinView:
	def __init__(self):
		eye, look = dsh.join_cam()
		self.eye = np.array(eye, float)
		fw = np.array(look, float) - self.eye
		self.fw = fw / np.linalg.norm(fw)
		rt = np.cross(self.fw, [0, 1, 0])
		self.rt = rt / np.linalg.norm(rt)
		self.up = np.cross(self.rt, self.fw)
		self.tv = math.tan(math.radians(35))
		self.th = self.tv * 16 / 9

	def proj(self, P):
		v = np.asarray(P, float).reshape(-1, 3) - self.eye
		z = v @ self.fw
		return (v @ self.rt) / np.maximum(z, 1e-6) / self.th, (v @ self.up) / np.maximum(z, 1e-6) / self.tv, z

	def rect(self, P):
		x, y, z = self.proj(P)
		return x.min(), x.max(), y.min(), y.max(), z.min()


# ---------------------------------------------------------------------------------------------------------------------------
# Blender: GLB pieces
# ---------------------------------------------------------------------------------------------------------------------------
_GLB = {}
GLOWS = {}


def load_glows(world):
	for s in ("gates", "stalls", "boards", "dressing"):
		path = MANIFESTS.format(s, world)
		if not os.path.exists(path):
			continue
		for _k, v in json.load(open(path))["Pieces"].items():
			for pn, part in v.get("Parts", {}).items():
				if "Glow" in part:
					GLOWS[pn] = part["Glow"]
	for d in PLAZA_DIRS:
		for f in ("gate_world.json", "gate_boss.json"):
			p = os.path.join(d, f) if d else ""
			if p and os.path.exists(p):
				for _k, v in json.load(open(p)).items():
					for pn, part in v.get("Parts", {}).items():
						if "Glow" in part:
							GLOWS.setdefault(pn, part["Glow"])
	for w in (1, 2):
		p = os.path.join(HUB, f"altar_w{world}", f"altar_w{world}_court.json")
		if os.path.exists(p):
			for _k, v in json.load(open(p)).items():
				for pn, part in v.get("Parts", {}).items():
					if "Glow" in part:
						GLOWS.setdefault(pn, part["Glow"])
	if world == 2:  # export manifests: "Glow_h_neon cyan in game", "trim_gold cyan in game", lamp glow warmer
		for pn in ("Glow_h_neon", "Glow_trim_gold", "Glow_neon"):
			GLOWS[pn] = "#3CE6FF"


def glow_mat(name, hexc, strength=2.0):
	import bpy

	import build_plaza as bp

	key = "glow_" + name
	if key in bpy.data.materials:
		return bpy.data.materials[key]
	m = bpy.data.materials.new(key)
	m.use_nodes = True
	b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	b.inputs["Base Color"].default_value = bp.rgb(hexc)
	b.inputs["Emission Color"].default_value = bp.rgb(hexc)
	b.inputs["Emission Strength"].default_value = strength
	return m


def glb(path):
	"""Import a GLB once; return [(part name, mesh)]: the meshes are kept, the import's objects removed."""
	import bpy

	if path in _GLB:
		return _GLB[path]
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=path)
	new = [o for o in bpy.data.objects if o not in before]
	parts = []
	for o in new:
		if o.type == "MESH":
			o.data.transform(o.matrix_world)
			name = o.name.split(".")[0]
			me = o.data
			if name.startswith("Glow_") and len(me.materials) == 0:
				me.materials.append(glow_mat(name, GLOWS.get(name, "#FFD27A")))
			parts.append((name, me))
	for o in new:
		bpy.data.objects.remove(o)
	_GLB[path] = parts
	return parts


def put(path, matrix, coll, prefix):
	import bpy

	obs = []
	for name, me in glb(path):
		ob = bpy.data.objects.new(f"{prefix}_{name}", me)
		ob.matrix_world = matrix
		coll.objects.link(ob)
		obs.append(ob)
	return obs


def rbx_local(p):
	"""A Roblox piece-frame offset (x, y up, z; front -z... as piece_export writes it) -> Blender local (x, -z, y)."""
	from mathutils import Matrix, Vector

	return Matrix.Translation(Vector((p[0], -p[2], p[1])))


def plaza_glb(name):
	for d in PLAZA_DIRS:
		if d and os.path.exists(os.path.join(d, name + ".glb")):
			return os.path.join(d, name + ".glb")
	return None


def place_pieces(world, cols, notes):
	import bpy
	from mathutils import Matrix

	import build_plaza as bp

	P = dsh.PIECE
	g = lambda s, n: os.path.join(HUB, f"{s}_w1", n + ".glb")  # noqa: E731  gates, stalls, dressing: one GLB set for both worlds
	gb = lambda n: os.path.join(HUB, f"boards_w{world}", n + ".glb") if os.path.exists(os.path.join(HUB, f"boards_w{world}", n + ".glb")) else os.path.join(HUB, "boards_w1", n + ".glb")  # noqa: E731
	col = cols["pieces"]

	def at(key, y=TOP):
		x, z = P[key]["pos"]
		return bp.place(x, z, y, dsh.front(P[key]))

	put(g("gates", "RaceStartPagoda"), at("race"), col, "P_race_pagoda")
	put(g("gates", "BossTerrace"), at("boss"), col, "P_boss_terrace")
	put(g("gates", "WorldPortalTerrace"), at("world"), col, "P_world_terrace")
	bg, wg = plaza_glb("BossGateOpen"), plaza_glb("WorldGateOpen" if world == 1 else "WorldGateOpen")
	if bg:
		put(bg, at("boss", TOP + dsh.TERRACE_TOP["boss"]), col, "P_boss_gate")
	else:
		notes.append("BossGateOpen.glb not found: Boss Gate missing from the renders")
	if wg:
		put(wg, at("world", TOP + dsh.TERRACE_TOP["world"]), col, "P_world_gate")
	else:
		notes.append("WorldGateOpen.glb not found: World Portal missing from the renders")
	# leaderboards and gamepasses (rows with their manifest placements)
	man = json.load(open(MANIFESTS.format("boards", world)))["Pieces"]
	for key, row in (("boards", "LeaderboardRow"), ("peds", "GamepassRow")):
		M0 = at(key)
		for n, v in man.items():
			pl = v.get("Placement", {})
			if pl.get("Row") != row:
				continue
			put(gb(n), M0 @ rbx_local(pl["At"]), col, f"P_{key}_{n}")
	stalls = {"index": "IndexBoard", "market": "MarketStall", "shop": "ShopStall", "quests": "QuestsBoard", "team": "TeamStall", "items": "ItemsStall"}
	for key, n in stalls.items():
		put(g("stalls", n), at(key), col, f"P_{key}")
	put(g("stalls", "MarketStall_Move_AuraRing"), at("market") @ rbx_local((0.0, 6.0, -1.4)), col, "P_market_ring")
	put(g("stalls", "ShopStall_Move_FloatGem"), at("shop") @ rbx_local((3.6, 5.5, 4.2)), col, "P_shop_gem")
	# spawn terrace paving (HubTerrace, plaza frame)
	ter = os.path.join(HUB, "floor_w1", "HubTerrace.glb")
	if os.path.exists(ter):
		sys.path.insert(0, os.path.join(HERE, "..", "hub", "floor"))
		import floor_kit

		for ob in put(ter, Matrix.Identity(4), col, "H_SpawnTerrace"):
			ob.data.materials.clear()
			ob.data.materials.append(floor_kit.material("tile" if "Paving" in ob.name else "band", world))
	# altar court (court-local, origin at plaza level, -Y toward the spawn)
	cc = cols["court"]
	cx, cz = P["court"]["pos"]
	MC = bp.place(cx, cz, TOP, (-cx, -cz))
	ad = os.path.join(HUB, f"altar_w{world}")
	put(os.path.join(ad, "CourtBody.glb"), MC, cc, "P_court_body")
	put(os.path.join(ad, "CourtDressing.glb"), MC, cc, "P_court_dressing")
	if world == 1:
		ra = Matrix.Translation((0, 2, 28)) @ Matrix.Rotation(math.radians(9), 4, "X")
		rb_ = Matrix.Translation((0, 2, 34.5)) @ Matrix.Rotation(math.radians(-13), 4, "Y")
	else:
		ra = Matrix.Translation((0, 3, 41)) @ Matrix.Rotation(math.radians(7), 4, "X")
		rb_ = Matrix.Translation((0, 3, 48)) @ Matrix.Rotation(math.radians(-10), 4, "Y")
	put(os.path.join(ad, "CourtRingA.glb"), MC @ ra, cc, "P_court_ringA")
	put(os.path.join(ad, "CourtRingB.glb"), MC @ rb_, cc, "P_court_ringB")
	for f, p in (("CourtRuneR6", (0.0, -3.94, 26.5)), ("CourtRuneR4_5", (-26.0, -3.94, 22.0)), ("CourtRuneR4_5", (26.0, -3.94, 22.0)), ("CourtRuneFlat", (0, -3.88, 0)), ("CourtRuneHalo", (0, -3.94, 0))):
		if os.path.exists(os.path.join(ad, f + ".glb")):
			put(os.path.join(ad, f + ".glb"), MC @ rbx_local(p), cc, "P_court_" + f)
	split = json.load(open(os.path.join(ad, f"altar_w{world}_split.json")))
	for n, v in split.items():
		if os.path.exists(os.path.join(ad, n + ".glb")):
			put(os.path.join(ad, n + ".glb"), MC @ rbx_local(v["Pos"]), cc, "P_court_" + n)
	# headers
	M = bp.M
	for key, title, h in (("index", "INDEX", 22), ("market", "MARKET", 22), ("shop", "SHOP", 22), ("quests", "QUESTS", 22), ("team", "TEAM", 22), ("items", "ITEMS", 22), ("boards", "LEADERBOARDS", 30.5), ("peds", "GAMEPASSES", 14)):
		x, z = P[key]["pos"]
		dsh.header(col, bp, M, title, x, z, h, f"P_{key}_hdr")
	return MC


def altar_gates(world, cols, MC, notes):
	"""Append the gate ring (collection AltarGates, court-local) and place it like the court; else a labelled stand-in."""
	import bpy

	import build_plaza as bp

	path = GATES_BLEND.format(world)
	col = cols["gates"]
	if os.path.exists(path):
		with bpy.data.libraries.load(path, link=False) as (src, dst):
			dst.collections = [c for c in src.collections if c == "AltarGates"]
		gc = dst.collections[0]
		for ob in list(gc.all_objects):
			col.objects.link(ob)
		root = bpy.data.objects.get("AltarGates_Root")
		if root is not None:
			root.matrix_world = MC
		else:
			for ob in col.objects:
				ob.matrix_world = MC @ ob.matrix_world
		return "final"
	notes.append("altar_gates_w%d.blend missing: a simple STAND-IN ring is drawn" % world)
	m = bp.M("AltarGates_STANDIN", MC)
	for k in range(36):
		a0, a1 = k / 36 * math.tau, (k + 1) / 36 * math.tau
		if abs(math.degrees(a0) - 270) < 20:
			continue
		m.beam((63 * math.cos(a0), 63 * math.sin(a0), 1.4), (63 * math.cos(a1), 63 * math.sin(a1), 1.4), 1.4, "stone3")
	m.build(col)
	return "stand-in"


# ---------------------------------------------------------------------------------------------------------------------------
# Blender: ground, paving, kerbs, walls
# ---------------------------------------------------------------------------------------------------------------------------
def hexrgb(h):
	return np.array([int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)])


def vc_material(name, rough=0.9):
	import bpy

	m = bpy.data.materials.new(name)
	m.use_nodes = True
	nt = m.node_tree
	b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	a = nt.nodes.new("ShaderNodeAttribute")
	a.attribute_name = "Col"
	nt.links.new(a.outputs["Color"], b.inputs["Base Color"])
	b.inputs["Roughness"].default_value = rough
	return m


def solid_mat(name, hexc, rough=0.85, emit=0.0):
	import bpy

	import build_plaza as bp

	if name in bpy.data.materials:
		return bpy.data.materials[name]
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	b.inputs["Base Color"].default_value = bp.rgb(hexc)
	b.inputs["Roughness"].default_value = rough
	if emit:
		b.inputs["Emission Color"].default_value = bp.rgb(hexc)
		b.inputs["Emission Strength"].default_value = emit
	return m


def mesh_obj(name, verts, faces, coll, mats=(), fmat=None, uvs=None, cols=None):
	import bpy

	me = bpy.data.meshes.new(name)
	me.from_pydata([tuple(map(float, v)) for v in verts], [], [tuple(int(i) for i in f) for f in faces])
	for m in mats:
		me.materials.append(m)
	if fmat is not None:
		me.polygons.foreach_set("material_index", np.asarray(fmat, np.int32))
	if uvs is not None:
		uv = me.uv_layers.new(name="UVMap")
		uv.data.foreach_set("uv", np.asarray(uvs, np.float32).ravel())
	if cols is not None:
		ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
		c4 = np.concatenate([np.asarray(cols, np.float32), np.ones((len(cols), 1), np.float32)], 1)
		ca.data.foreach_set("color", c4.ravel())
	me.update()
	ob = bpy.data.objects.new(name, me)
	coll.objects.link(ob)
	return ob


def srgb_to_lin(c):
	c = np.asarray(c, float)
	return np.where(c < 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


class Ground:
	"""Heights over the plateau: flat paving at the floor, gentle mounds between the paths, raised planted terraces."""

	def __init__(self, fl, jv):
		self.fl = fl
		X, Z = fl.X, fl.Z
		# free distance: how far a point is from anything that must stay flat
		free = np.minimum.reduce([fl.pave, fl.piece - 3.0, fl.lane - 4.5, -fl.u - 3.0, fl.dcourt - (COURT_KEEP + 2), fl.pond - 2.0, fl.spawn - 10.0, fl.road - 6.0])
		self.free = free
		# low mounds only (1.2) in the join view's near corridor (bearings -64 to +44 within 112 of the spawn): the
		# camera at 11.4 must keep Race Start and the portal clear
		corridor = (fl.B > -64) & (fl.B < 44) & (fl.Rr < 112)
		amp = np.where(corridor, 1.2, 5.0)
		n1 = dsh.fbm(X, Z, 41, 90.0, 3)
		n2 = dsh.fbm(X, Z, 43, 34.0, 2)
		m = np.clip(0.55 * n1 + 0.35 * n2 + 0.25, 0, None) ** 1.3
		self.mound = amp * m * smooth(free, 1.0, 14.0)
		self.h = TOP + 0.3 + self.mound
		# under the paving: hidden just under the paving top; the kerb covers the step
		self.h = np.where(fl.pave < 0.7, TOP - 0.15, self.h)
		self.h = np.where((fl.lane < 3.2) & (fl.pave >= 0.7), TOP + 0.12, self.h)
		self.h = np.where(fl.u > -1.5, TOP + 0.1, self.h)
		# the pond: bed 1.7 under the floor
		inpond = fl.pond < 0
		self.h = np.where(inpond, TOP - 0.3 - 1.4 * smooth(-fl.pond, 0, 3), self.h)
		self.terraces = []

	def add_terraces(self, jv, maxn=12):
		"""Raised planted terraces with stone retaining walls (2.0 to 3.2 high) where the ground is free."""
		fl = self.fl
		r0 = rng
		order = np.argsort(-self.free.ravel())
		cand = []
		for idx in order[:20000:7]:
			i, j = divmod(int(idx), fl.X.shape[1])
			cand.append((float(fl.X[i, j]), float(fl.Z[i, j]), float(self.free[i, j])))
		r0.shuffle(cand)
		cand.sort(key=lambda c: -c[2])
		for x, z, fr in cand:
			if len(self.terraces) >= maxn:
				break
			r = min(13.0, fr - 3.0)
			if r < 6.5:
				continue
			if any(math.hypot(x - t["x"], z - t["z"]) < r + t["r"] + 14 for t in self.terraces):
				continue
			b, d = bearing(x, z)
			if -64 < b < 44 and d < 120:
				continue  # keep the join corridor open
			i, j = int(round(z - fl.zs[0])), int(round(x - fl.xs[0]))
			k = int(r) + 1
			sub = self.h[max(0, i - k) : i + k + 1, max(0, j - k) : j + k + 1]
			top = float(sub.max()) + r0.uniform(1.8, 2.8)
			self.terraces.append({"x": x, "z": z, "r": r, "top": top, "base": float(sub.min())})
		X, Z = fl.X, fl.Z
		for t in self.terraces:
			d = np.hypot(X - t["x"], Z - t["z"])
			self.h = np.where(d < t["r"] - 0.2, t["top"], self.h)
		return self.terraces


def build_ground(fl, gd, world, coll):
	"""The plateau's grass: a 2-stud heightfield, vertices on the rim snapped to it, coloured per vertex."""
	X, Z, H = fl.X[::2, ::2], fl.Z[::2, ::2], gd.h[::2, ::2]
	U, Dc = fl.u[::2, ::2], fl.dcourt[::2, ::2]
	ny, nx = X.shape
	keep = (U < 0) & (Dc > COURT_WALK[0] - 1.5) & (fl.road[::2, ::2] > CLEAR + 0.3)
	cell = keep[:-1, :-1] | keep[1:, :-1] | keep[:-1, 1:] | keep[1:, 1:]
	rd = fl.road[::2, ::2] > CLEAR + 0.3
	cell &= rd[:-1, :-1] & rd[1:, :-1] & rd[:-1, 1:] & rd[1:, 1:]
	inner = (Dc[:-1, :-1] < COURT_WALK[0] - 1.0) & (Dc[1:, 1:] < COURT_WALK[0] - 1.0) & (Dc[:-1, 1:] < COURT_WALK[0] - 1.0) & (Dc[1:, :-1] < COURT_WALK[0] - 1.0)
	cell &= ~inner
	ii, jj = np.nonzero(cell)
	used = np.zeros(X.shape, bool)
	for a, b in ((0, 0), (0, 1), (1, 1), (1, 0)):
		used[ii + a, jj + b] = True
	idx = -np.ones(X.shape, int)
	idx[used] = np.arange(used.sum())
	vx, vz, vy = X[used].copy(), Z[used].copy(), H[used].copy()
	# snap outside vertices onto the rim (radially)
	b = np.degrees(np.arctan2(vx * R[0] + vz * R[1], vx * F[0] + vz * F[1]))
	rr = np.hypot(vx, vz)
	rim = np.interp(b, fl.pl.betas, fl.pl.rim_arr, period=360)
	s = np.where(rr > rim, rim / np.maximum(rr, 1e-6), 1.0)
	vx, vz = vx * s, vz * s
	vy = np.where(rr > rim - 1.0, TOP + 0.1, vy)
	faces = np.stack([idx[ii, jj], idx[ii, jj + 1], idx[ii + 1, jj + 1], idx[ii + 1, jj]], 1)
	# vertex colours: greens mixed by noise, darker in hollows, mossy toward the ring, earth at the pond's edge
	pal = GRASS_PAL[world]
	c_base, c_light, c_dark, c_moss, c_earth = (hexrgb(h) for h in pal)
	n = dsh.fbm(vx, vz, 77, 26.0, 2)
	n2 = dsh.fbm(vx, vz, 78, 9.0, 1)
	col = c_base[None] * np.ones((len(vx), 1))
	col = col + (c_light - c_base)[None] * np.clip(n * 1.2 + 0.2, 0, 1)[:, None] * 0.8
	col = col + (c_dark - col) * np.clip(-n * 1.3, 0, 1)[:, None] * 0.7
	col = col + (c_moss - col) * np.clip(n2 * 1.5, 0, 1)[:, None] * 0.35
	pondd = np.array([fl.at(fl.pond, x, z) for x, z in zip(vx, vz)])
	col = np.where((pondd < 1.2)[:, None], c_earth[None] * 0.8, col)
	gd.vcol_xyz = (vx, vz)
	gd.vcol = col
	verts = np.stack([vx, -vz, vy], 1)
	ob = mesh_obj("G_Ground", verts, faces, coll, [vc_material(f"ground_w{world}")], cols=srgb_to_lin(np.clip(col, 0, 1)))
	# skirt: the plateau's edge down to the road ground, all round (hidden where the ring's terrain stands)
	sk_v, sk_f = [], []
	for k in range(360):
		b0, b1 = k - 180, k - 179
		p0, p1 = polar(b0, fl.pl.rim(b0)), polar(b1, fl.pl.rim(b1))
		i = len(sk_v)
		sk_v += [(p0[0], -p0[1], TOP + 0.1), (p1[0], -p1[1], TOP + 0.1), (p1[0], -p1[1], GROUND - 1), (p0[0], -p0[1], GROUND - 1)]
		sk_f.append((i, i + 1, i + 2, i + 3))
	mesh_obj("G_GroundSkirt", sk_v, sk_f, coll, [solid_mat("skirt", "#8C7E92" if world == 1 else "#7A6E8C")])
	return ob


def paving_mats(world):
	import bpy

	sys.path.insert(0, os.path.join(HERE, "..", "hub", "floor"))
	import floor_kit

	tile = floor_kit.material("tile", world)
	flag = tile.copy()
	flag.name = f"pave_flag_w{world}"
	nt = flag.node_tree
	tex = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	hs = nt.nodes.new("ShaderNodeHueSaturation")
	hs.inputs["Saturation"].default_value = 0.55
	hs.inputs["Value"].default_value = 0.92
	nt.links.new(tex.outputs["Color"], hs.inputs["Color"])
	nt.links.new(hs.outputs["Color"], bsdf.inputs["Base Color"])
	band = floor_kit.material("band", world)
	return tile, flag, band


def build_paving(fl, world, coll):
	"""Paving on the 2-stud grid: cells touching the paved region, outside vertices snapped onto its edge."""
	S = fl.pave
	gz, gx = np.gradient(S)
	X, Z, Sd = fl.X[::2, ::2], fl.Z[::2, ::2], S[::2, ::2]
	Gx, Gz, Kd = gx[::2, ::2], gz[::2, ::2], fl.kind[::2, ::2]
	neg = Sd < 0
	cell = neg[:-1, :-1] | neg[1:, :-1] | neg[:-1, 1:] | neg[1:, 1:]
	ii, jj = np.nonzero(cell)
	used = np.zeros(X.shape, bool)
	for a, b in ((0, 0), (0, 1), (1, 1), (1, 0)):
		used[ii + a, jj + b] = True
	idx = -np.ones(X.shape, int)
	idx[used] = np.arange(used.sum())
	vx, vz, sv = X[used].copy(), Z[used].copy(), Sd[used]
	g = np.stack([Gx[used], Gz[used]], 1)
	gn = np.maximum(np.linalg.norm(g, axis=1), 1e-6)
	mv = np.clip(sv, 0, 2.0)
	vx -= mv * g[:, 0] / gn
	vz -= mv * g[:, 1] / gn
	faces = np.stack([idx[ii, jj], idx[ii, jj + 1], idx[ii + 1, jj + 1], idx[ii + 1, jj]], 1)
	k = Kd[ii, jj]
	flag = np.isin(k, [fl.kinds.index("garden"), fl.kinds.index("promenade")])
	fmat = flag.astype(int)
	uvs = []
	for f, fg in zip(faces, flag):
		sc = 1 / 28.0 if fg else 1 / 16.0
		for v in f:
			uvs.append((vx[v] * sc, -vz[v] * sc))
	verts = np.stack([vx, -vz, np.full(len(vx), TOP + 0.05)], 1)
	tile, flagm, band = paving_mats(world)
	return mesh_obj("G_Paving", verts, faces, coll, [tile, flagm], fmat=fmat, uvs=uvs), band


def marching(fl, step=2):
	"""Edge segments of the paved region (marching squares on the step-stud grid): [(a, b, outward normal)]."""
	S = fl.pave[::step, ::step]
	X, Z = fl.X[::step, ::step], fl.Z[::step, ::step]
	gz, gx = np.gradient(fl.pave)
	gx, gz = gx[::step, ::step], gz[::step, ::step]
	segs = []
	ny, nx = S.shape
	sgn = S < 0
	diff = (sgn[:-1, :-1] != sgn[:-1, 1:]) | (sgn[:-1, :-1] != sgn[1:, :-1]) | (sgn[1:, 1:] != sgn[:-1, 1:]) | (sgn[1:, 1:] != sgn[1:, :-1])
	for i, j in zip(*np.nonzero(diff)):
		c = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
		pts = []
		for a in range(4):
			p, q = c[a], c[(a + 1) % 4]
			sp, sq = S[p], S[q]
			if (sp < 0) != (sq < 0):
				t = sp / (sp - sq)
				pts.append((X[p] + t * (X[q] - X[p]), Z[p] + t * (Z[q] - Z[p])))
		if len(pts) >= 2:
			n = np.array((gx[i, j] + gx[i + 1, j + 1], gz[i, j] + gz[i + 1, j + 1]))
			n /= max(np.linalg.norm(n), 1e-6)
			segs.append((pts[0], pts[1], n))
			if len(pts) == 4:
				segs.append((pts[2], pts[3], n))
	return segs


def build_kerbs(fl, segs, world, coll):
	v, f = [], []
	kept = []
	co, _X, _Y = court_frame()
	terr = [dsh.piece_poly(dsh.PIECE[k]) for k in ("boss", "world")]
	for a, b, n in segs:
		m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
		if math.hypot(m[0] - co[0], m[1] - co[1]) < COURT_WALK[0] + 1.2:
			continue
		if fl.at(fl.u, *m) > -2.0 or fl.at(fl.road, *m) < 3.4 or fl.at(fl.spawn, *m) < 1.0:
			continue
		if fl.at(fl.pond, *m) < 1.5:
			continue
		if any(dsh._inside(m, p) for p in terr):
			continue
		kept.append((a, b, n))
		o = (n[0] * 0.6, n[1] * 0.6)
		a2, b2 = (a[0] + o[0], a[1] + o[1]), (b[0] + o[0], b[1] + o[1])
		yt, yb, yg = TOP + 0.42, TOP + 0.04, TOP + 0.2
		i = len(v)
		v += [(a[0], -a[1], yt), (b[0], -b[1], yt), (b2[0], -b2[1], yt), (a2[0], -a2[1], yt), (a[0], -a[1], yb), (b[0], -b[1], yb), (a2[0], -a2[1], yg), (b2[0], -b2[1], yg)]
		f += [(i, i + 1, i + 2, i + 3), (i + 4, i + 5, i + 1, i), (i + 3, i + 2, i + 7, i + 6)]
	mesh_obj("G_Kerbs", v, f, coll, [solid_mat(f"kerb_w{world}", "#B9A497" if world == 1 else "#9A8C98")])
	return kept


def build_bands(fl, feats, band_mat, coll):
	"""Brick bands across the paths every 18 studs and round the plazas (the floor set's band texture)."""
	v, f, uv = [], [], []
	y = TOP + 0.075

	def quad(p0, p1, p2, p3, L):
		i = len(v)
		for p in (p0, p1, p2, p3):
			v.append((p[0], -p[1], y))
		f.append((i, i + 1, i + 2, i + 3))
		uv.extend([(0, 0), (L / 8, 0), (L / 8, 1), (0, 1)])

	for ft in feats:
		if ft["t"] == "path":
			for a, b in zip(ft["pts"], ft["pts"][1:]):
				d = np.array(b) - np.array(a)
				L = np.linalg.norm(d)
				if L < 20:
					continue
				d /= L
				nrm = np.array((-d[1], d[0]))
				for s in np.arange(14, L - 10, 18.0):
					c = np.array(a) + d * s
					if fl.at(fl.pave, *c) > -1.0 or fl.at(fl.piece, *c) < 2 or fl.at(fl.pond, *c) < 2:
						continue
					hw = ft["hw"] - 0.3
					p0, p1 = c - nrm * hw - d, c + nrm * hw - d
					quad(p0, p1, p1 + 2 * d, p0 + 2 * d, 2 * hw)
		elif ft["t"] == "disc" and ft.get("band", True) and ft["r"] >= 9:
			c, r = np.array(ft["c"]), ft["r"] - 3.0
			n = 36
			for k in range(n):
				a0, a1 = k / n * math.tau, (k + 1) / n * math.tau
				q = [c + rr * np.array((math.cos(a), math.sin(a))) for rr, a in ((r - 1, a0), (r - 1, a1), (r + 1, a1), (r + 1, a0))]
				m = (q[0] + q[2]) / 2
				if fl.at(fl.pave, *m) > -0.5 or fl.at(fl.piece, *m) < 1.5:
					continue
				quad(q[0], q[1], q[2], q[3], r * (a1 - a0))
	if f:
		mesh_obj("G_Bands", v, f, coll, [band_mat], uvs=uv)


def build_walls(gd, world, coll):
	"""Retaining walls round the raised terraces (stone face, mossy coping) and steps where a terrace meets a path."""
	fl = gd.fl
	v, f, fm = [], [], []
	steps = []

	def box(c, size, yaw, mi):
		cx, cz, cy = c
		sx, sz, sy = size[0] / 2, size[1] / 2, size[2] / 2
		ca, sa = math.cos(yaw), math.sin(yaw)
		pts = []
		for a in (-1, 1):
			for b in (-1, 1):
				for d in (-1, 1):
					lx, lz = a * sx, b * sz
					pts.append((cx + lx * ca - lz * sa, -(cz + lx * sa + lz * ca), cy + d * sy))
		i = len(v)
		v.extend(pts)
		for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
			f.append(tuple(i + k for k in q))
			fm.append(mi)

	for t in gd.terraces:
		n = max(16, int(t["r"] * 2.4))
		for k in range(n):
			a0, a1 = k / n * math.tau, (k + 1) / n * math.tau
			r0, r1 = t["r"] - 0.4, t["r"] + 0.5
			ps = [(t["x"] + r * math.cos(a), t["z"] + r * math.sin(a)) for r, a in ((r0, a0), (r0, a1), (r1, a1), (r1, a0))]
			yb = min(fl.at(gd.h, *ps[2]), fl.at(gd.h, *ps[3])) - 0.3
			yt = t["top"] + 0.15
			i = len(v)
			for p in ps:
				v.append((p[0], -p[1], yt))
			for p in ps[2:4]:
				v.append((p[0], -p[1], yb))
			f.append((i, i + 1, i + 2, i + 3))
			fm.append(1)
			f.append((i + 3, i + 2, i + 4, i + 5))
			fm.append(0)
		# steps toward the nearest paving, when it is close
		best = None
		for k in range(48):
			a = k / 48 * math.tau
			for dd in np.arange(t["r"] + 1, t["r"] + 12, 1.0):
				p = (t["x"] + dd * math.cos(a), t["z"] + dd * math.sin(a))
				if fl.at(fl.pave, *p) < 0:
					if best is None or dd < best[0]:
						best = (dd, a)
					break
		if best and t["r"] >= 8:
			dd, a = best
			rise = t["top"] - TOP
			ns = max(2, int(math.ceil(rise / 0.6)))
			yaw = a + math.pi / 2
			for s in range(ns):
				top = TOP + rise * (ns - s) / ns
				rr = t["r"] + 0.5 + s * 1.1
				c = (t["x"] + rr * math.cos(a), t["z"] + rr * math.sin(a), (TOP - 0.2 + top) / 2)
				box(c, (5.0, 1.2, top - TOP + 0.2), yaw, 2)
			steps.append({"terrace": (round(t["x"], 1), round(t["z"], 1)), "steps": ns, "toward": round(math.degrees(a))})
	mats = [solid_mat("wall_stone_w%d" % world, "#A99A92" if world == 1 else "#8A7E90"), solid_mat("wall_moss_w%d" % world, "#7FA556" if world == 1 else "#5E7E58"), solid_mat(f"kerb_w{world}", "#B9A497" if world == 1 else "#9A8C98")]
	if f:
		mesh_obj("G_Walls", v, f, coll, mats, fmat=fm)
	return steps


# ---------------------------------------------------------------------------------------------------------------------------
# Water: pond, bridge, koi
# ---------------------------------------------------------------------------------------------------------------------------
def build_pond(fl, world, coll):
	import bpy

	import build_plaza as bp

	c = np.array(fl.pond_c)
	du = fl.pond_axis
	dv = np.array((-du[1], du[0]))
	n = 40
	ring = []
	for k in range(n):
		a = k / n * math.tau
		w = 1 + 0.08 * math.sin(a * 3 + 0.7)
		ring.append(c + du * POND["b"] * w * math.cos(a) * 1.0 + dv * POND["a"] * w * math.sin(a))
	y = TOP - 0.35
	v = [(c[0], -c[1], y)] + [(p[0], -p[1], y) for p in ring]
	f = [(0, 1 + k, 1 + (k + 1) % n) for k in range(n)]
	wm = solid_mat(f"water_w{world}", "#4FA9C2" if world == 1 else "#3F7FB0", rough=0.08)
	mesh_obj("W_Pond", v, f, coll, [wm])
	# rim stones
	m = bp.M("W_PondRim")
	for k in range(0, n, 1):
		p = c + (ring[k] - c) * 1.06
		br_ = rng.uniform(0.8, 1.3)
		m.blob(br_, tuple(bp.rb(p[0], TOP - 0.1, p[1])), "rock", squash=0.5, jitter=0.2)
		POND_REC.append({"kind": "rim", "x": float(p[0]), "z": float(p[1]), "y": TOP - 0.1, "face": tuple(c - p), "scale": round(br_, 2)})
	# the red arched bridge over the short axis (along du), 5 wide
	L = POND["b"] * 2 + 6
	yaw = math.atan2(du[0], du[1])
	from mathutils import Matrix

	br = bp.M("W_Bridge", Matrix.Translation(bp.rb(c[0], TOP, c[1])) @ Matrix.Rotation(yaw, 4, "Z"))
	segs = 12
	for k in range(segs):
		s0, s1 = -L / 2 + L * k / segs, -L / 2 + L * (k + 1) / segs
		h0, h1 = 2.2 * math.cos(math.pi * s0 / L), 2.2 * math.cos(math.pi * s1 / L)
		br.face([(-2.5, -s0, h0 + 0.35), (2.5, -s0, h0 + 0.35), (2.5, -s1, h1 + 0.35), (-2.5, -s1, h1 + 0.35)], "plank")
		br.face([(-2.5, -s0, h0), (-2.5, -s1, h1), (2.5, -s1, h1), (2.5, -s0, h0)], "verm2")
		for sx in (-2.6, 2.6):
			br.beam((sx, -s0, h0 + 1.6), (sx, -s1, h1 + 1.6), 0.3, "verm")
			if k % 3 == 0:
				br.box((0.4, 0.4, 1.7), (sx, -s0, h0 + 0.9), "verm")
	for sx in (-2.6, 2.6):
		for e in (-L / 2, L / 2):
			br.box((0.5, 0.5, 2.2), (sx, -e, 1.1), "black")
	br.build(coll)
	POND_REC.append({"kind": "bridge", "x": float(c[0]), "z": float(c[1]), "y": TOP, "face": (float(du[0]), float(du[1])), "scale": 1.0, "length": L})
	# koi and lily pads
	for k in range(9):
		a = rng.uniform(0, math.tau)
		rr = rng.uniform(0.2, 0.75)
		p = c + du * POND["b"] * rr * math.cos(a) + dv * POND["a"] * rr * math.sin(a)
		col = "orange" if k % 3 else "paper"
		m.blob(0.55, tuple(bp.rb(p[0], y + 0.05, p[1])), col, squash=0.25, jitter=0.05)
		POND_REC.append({"kind": "koi", "x": float(p[0]), "z": float(p[1]), "y": y - 0.12, "face": (math.cos(a + 1.6), math.sin(a + 1.6)), "scale": 1.0})
	for k in range(8):
		a = rng.uniform(0, math.tau)
		rr = rng.uniform(0.45, 0.85)
		p = c + du * POND["b"] * rr * math.cos(a) + dv * POND["a"] * rr * math.sin(a)
		lr = rng.uniform(0.7, 1.1)
		m.cyl(lr, 0.06, tuple(bp.rb(p[0], y + 0.02, p[1])), "grass", n=7)
		POND_REC.append({"kind": "lily", "x": float(p[0]), "z": float(p[1]), "y": y, "face": (math.cos(a), math.sin(a)), "scale": round(lr / 0.9, 2)})
		if k % 2 == 0:
			m.blob(0.25, tuple(bp.rb(p[0], y + 0.2, p[1])), "bloom3", squash=0.7, jitter=0.05)
	m.build(coll)


# ---------------------------------------------------------------------------------------------------------------------------
# Dressing (kit GLBs as linked copies, a few procedural extras)
# ---------------------------------------------------------------------------------------------------------------------------
class Dresser:
	def __init__(self, fl, gd, jv, roads_both, cols, world):
		self.fl, self.gd, self.jv, self.roads = fl, gd, jv, roads_both
		self.cols, self.world = cols, world
		self.placed = []  # (x, z, r)
		self.count = {}
		self.dropped = {}
		self.kit = {}
		self.rec = []  # --export: every copy placed ({key, x, z, y, face, scale, cat, tag})
		self.tag = ""
		for n in ("SakuraTreeA", "SakuraTreeB", "SakuraTreeC", "SakuraBushA", "SakuraBushB", "SakuraBushC", "SakuraBushFar", "StoneLanternA", "StoneLanternB", "LampPost", "FlowerBed", "RockSetA", "RockSetB", "RockSetC", "RidgeTorii", "CrestBanner", "KomainuL", "KomainuR"):
			self.kit[n] = glb(os.path.join(HUB, "dressing_w1", n + ".glb"))
		self.size = {n: v["Size"] for n, v in json.load(open(MANIFESTS.format("dressing", 1)))["Pieces"].items()}
		# targets in the join view (Race Start and the World Portal): tall dressing in front of them is dropped
		gx, gz = dsh.PIECE["race"]["pos"]
		lat = np.array((gz, -gx)) / math.hypot(gx, gz)
		race = [(gx + lat[0] * s * 23, y, gz + lat[1] * s * 23) for s in (-1, 1) for y in (TOP, TOP + 40)]
		self.targets = [jv.rect(race), jv.rect(dsh.wp_extent(dsh.PIECE["world"]))]
		self.extra = self._templates()

	def _templates(self):
		import bpy

		import build_plaza as bp

		tmpl = bpy.data.collections.new("RemodelTemplates")
		out = {}

		def make(name, fill):
			m = bp.M(name)
			fill(m)
			ob = m.build(tmpl)
			out[name] = ob.data

		def bench(m):
			for sx in (-1.9, 1.9):
				m.box((0.7, 1.3, 1.1), (sx, 0, 0.55), "stone2")
			m.box((5.0, 1.6, 0.3), (0, 0, 1.25), "plank")
			m.box((5.0, 0.25, 0.9), (0, 0.75, 1.9), "wood")

		def shrub(m):
			bp.rng.seed(5)
			m.blob(1.2, (0, 0, 0.8), "pine", squash=0.8, jitter=0.15)
			m.blob(0.8, (0.8, 0.3, 0.6), "bush", squash=0.8, jitter=0.15)

		def moss(m):
			m.cyl(1.6, 0.12, (0, 0, 0), "grass", n=7)

		make("X_Bench", bench)
		make("X_Shrub", shrub)
		make("X_Moss", moss)
		return out

	def ok(self, x, z, r, tall=0.0, pave_min=None, allow_piece=False, court_ok=False, lane=True):
		fl = self.fl
		if fl.at(fl.u, x, z) > -(r + 1.0):
			return False
		if fl.at(fl.road, x, z) < r + CLEAR + 0.8:
			return False
		if not allow_piece and fl.at(fl.piece, x, z) < r + 1.0:
			return False
		if lane and fl.at(fl.lane, x, z) < r + 1.4:
			return False
		if fl.at(fl.spawn, x, z) < r + 1.0:
			return False
		if not court_ok and fl.at(fl.dcourt, x, z) < COURT_KEEP + r:
			return False
		if fl.at(fl.pond, x, z) < r + 0.5:
			return False
		pm = r * 0.9 if pave_min is None else pave_min
		if fl.at(fl.pave, x, z) < pm:
			return False
		if any((x - a) ** 2 + (z - b) ** 2 < (r + c) ** 2 for a, b, c in self.placed):
			return False
		if tall > 3.0 and self.occludes(x, z, r, tall):
			return False
		return True

	def occludes(self, x, z, r, tall):
		y = self.fl.at(self.gd.h, x, z)
		pts = [(x + dx, yy, z + dz) for dx in (-r, r) for dz in (-r, r) for yy in (y, y + tall)]
		x0, x1, y0, y1, zmin = self.jv.rect(pts)
		for tx0, tx1, ty0, ty1, tz in self.targets:
			if zmin > 0 and zmin < tz + 30 and x1 > tx0 and x0 < tx1 and y1 > ty0 and y0 < ty1:
				return True
		return False

	def put_kit(self, n, x, z, y, face, scale, cat, r=0.0):
		import bpy
		from mathutils import Matrix

		import build_plaza as bp

		mtx = bp.place(x, z, y, face) @ Matrix.Scale(scale, 4)
		for pn, me in self.kit[n]:
			ob = bpy.data.objects.new(f"K_{n}_{pn}", me)
			ob.matrix_world = mtx
			self.cols[cat].objects.link(ob)
		self.count[n] = self.count.get(n, 0) + 1
		self.rec.append({"key": n, "x": float(x), "z": float(z), "y": float(y), "face": (float(face[0]), float(face[1])), "scale": float(scale), "cat": cat, "tag": self.tag})
		if r:
			self.placed.append((x, z, r))

	def put_extra(self, n, x, z, y, face, scale, cat, r=0.0):
		import bpy
		from mathutils import Matrix

		import build_plaza as bp

		ob = bpy.data.objects.new(f"K_{n}", self.extra[n])
		ob.matrix_world = bp.place(x, z, y, face) @ Matrix.Scale(scale, 4)
		self.cols[cat].objects.link(ob)
		self.count[n] = self.count.get(n, 0) + 1
		self.rec.append({"key": n, "x": float(x), "z": float(z), "y": float(y), "face": (float(face[0]), float(face[1])), "scale": float(scale), "cat": cat, "tag": self.tag})
		if r:
			self.placed.append((x, z, r))

	def h(self, x, z):
		return self.fl.at(self.gd.h, x, z)

	# --- along the paths ---------------------------------------------------------------------------------------------------
	def path_lanterns(self, feats):
		self.tag = "Path"
		for ft in feats:
			if ft["t"] != "path" or not ft["lit"]:
				continue
			main = ft["kind"] == "main"
			step = 15.0 if main else 22.0
			side = 1
			for a, b in zip(ft["pts"], ft["pts"][1:]):
				d = np.array(b) - np.array(a)
				L = np.linalg.norm(d)
				if L < 6:
					continue
				d /= L
				nrm = np.array((-d[1], d[0]))
				for s in np.arange(8, L - 4, step):
					side = -side
					p = np.array(a) + d * s + nrm * side * (ft["hw"] + 1.9)
					if self.ok(p[0], p[1], 1.6, tall=7.4, pave_min=0.6):
						n = "StoneLanternA" if main else "StoneLanternB"
						self.put_kit(n, p[0], p[1], self.h(*p) - 0.1, tuple(-nrm * side), 1.0, "lanterns", 2.2)
				# benches here and there, facing the path
				if L > 30:
					for s in np.arange(L * 0.5, L - 8, 60.0):
						for sd in (1, -1):
							p = np.array(a) + d * s + nrm * sd * (ft["hw"] + 2.2)
							if self.ok(p[0], p[1], 2.4, pave_min=0.8):
								self.put_extra("X_Bench", p[0], p[1], self.h(*p) - 0.05, tuple(-nrm * sd), 1.0, "benches", 3.0)
								break
		# carpet lanterns (design doc 4.43 item 1)
		self.tag = "Carpet"
		for t in (46.0, 60.0, 74.0, 88.0):
			for s in (-1, 1):
				x, z = tf(t, s * 9.8)
				self.put_kit("StoneLanternA", x, z, TOP + 0.05, (-R[0] * s, -R[1] * s), 1.0, "lanterns", 2.0)
		# plaza benches: two on each piece plaza, facing its centre
		self.tag = "Plaza"
		for ft in feats:
			if ft["t"] == "disc" and ft["name"] not in ("spawn",):
				c = np.array(ft["c"])
				for a in (0.6, 3.7):
					dd = ft["r"] + 2.6
					p = c + dd * np.array((math.cos(a + len(ft["name"])), math.sin(a + len(ft["name"]))))
					if self.ok(p[0], p[1], 2.4, pave_min=0.8):
						self.put_extra("X_Bench", p[0], p[1], self.h(*p) - 0.05, tuple(c - p), 1.0, "benches", 3.0)
		# the spawn plaza: benches and beds on its rim
		self.tag = "Spawn"
		for k in range(10):
			a = k / 10 * math.tau + 0.2
			p = np.array((math.cos(a), math.sin(a))) * 39.5
			b, _ = bearing(*p)
			if -16 < b < 16:
				continue
			if k % 2 and self.ok(p[0], p[1], 2.4, pave_min=0.8):
				self.put_extra("X_Bench", p[0], p[1], self.h(*p) - 0.05, tuple(-p), 1.0, "benches", 3.0)
			elif self.ok(p[0], p[1], 4.4, pave_min=0.6):
				self.put_kit("FlowerBed", p[0], p[1], self.h(*p) - 0.05, tuple(-p), 1.0, "beds", 4.6)

	def edge_planting(self, segs):
		"""Bushes, shrubs and flower beds along the kerbs, in clusters."""
		self.tag = "Edge"
		k = 0
		for a, b, n in segs:
			k += 1
			if k % 3:
				continue
			m = np.array(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)) + n * rng.uniform(1.6, 2.6)
			cl = dsh.fbm(np.array([m[0]]), np.array([m[1]]), 91, 30.0, 2)[0]
			if cl < -0.05:
				continue
			roll = rng.random()
			if roll < 0.12:
				p = m + n * 1.5
				if self.ok(p[0], p[1], 4.4, pave_min=1.2):
					self.put_kit("FlowerBed", p[0], p[1], self.h(*p) - 0.05, tuple(-n), 1.0, "beds", 4.6)
				continue
			if roll < 0.55:
				name = rng.choice(("SakuraBushA", "SakuraBushB", "SakuraBushFar", "SakuraBushFar"))
			else:
				name = "X_Shrub"
			r = 1.6
			if self.ok(m[0], m[1], r, pave_min=1.0):
				if name == "X_Shrub":
					self.put_extra(name, m[0], m[1], self.h(*m) - 0.1, tuple(-n), rng.uniform(0.8, 1.3), "bushes", r)
				else:
					self.put_kit(name, m[0], m[1], self.h(*m) - 0.1, tuple(-n), rng.uniform(0.9, 1.3), "bushes", r)

	# --- gardens ------------------------------------------------------------------------------------------------------------
	def trees(self, target=56):
		fl, gd = self.fl, self.gd
		# terraces first: one tree on each, beds and bushes round it
		self.tag = "Terrace"
		for t in gd.terraces:
			sc = min(1.5, 0.75 + t["r"] / 16)
			n = "SakuraTreeC" if t["r"] > 10 else "SakuraTreeA"
			if self.ok(t["x"], t["z"], 2.0, tall=17 * sc, pave_min=0):
				self.put_kit(n, t["x"], t["z"], t["top"] - 0.1, (-t["x"], -t["z"]), sc, "trees", t["r"] * 0.6)
			for k in range(int(t["r"] / 2) + 2):
				a = k / (int(t["r"] / 2) + 2) * math.tau + rng.uniform(-0.2, 0.2)
				rr = t["r"] - rng.uniform(1.6, 2.6)
				x, z = t["x"] + rr * math.cos(a), t["z"] + rr * math.sin(a)
				name = rng.choice(("SakuraBushA", "SakuraBushB", "SakuraBushC", "X_Shrub"))
				if name == "X_Shrub":
					self.put_extra(name, x, z, t["top"] - 0.1, (-x, -z), rng.uniform(0.8, 1.2), "bushes")
				else:
					self.put_kit(name, x, z, t["top"] - 0.1, (-x, -z), rng.uniform(0.9, 1.3), "bushes")
		# then the open garden: more on mounds, several sizes
		self.tag = "Garden"
		tries = 0
		placed = 0
		ys, xs = np.nonzero(fl.inside & (gd.free > 3.0))
		while placed < target and tries < 6000:
			tries += 1
			i = rng.randrange(len(ys))
			x, z = float(fl.X[ys[i], xs[i]]) + rng.uniform(-0.5, 0.5), float(fl.Z[ys[i], xs[i]]) + rng.uniform(-0.5, 0.5)
			mnd = gd.mound[ys[i], xs[i]]
			if rng.random() > 0.35 + 0.25 * mnd:
				continue
			n = rng.choice(("SakuraTreeA", "SakuraTreeA", "SakuraTreeB", "SakuraTreeC"))
			sc = rng.uniform(0.75, 1.45)
			r = self.size[n][0] / 2 * sc * 0.7
			hgt = self.size[n][1] * sc
			if not self.ok(x, z, r, tall=hgt, pave_min=r * 0.55):
				continue
			self.put_kit(n, x, z, self.h(x, z) - 0.3, (rng.uniform(-1, 1), rng.uniform(-1, 1)), sc, "trees", r)
			placed += 1
			# a few bushes and rocks round its foot
			for _ in range(3):
				a, rr = rng.uniform(0, math.tau), rng.uniform(r * 0.6, r * 1.1)
				bx, bz = x + rr * math.cos(a), z + rr * math.sin(a)
				if self.ok(bx, bz, 1.2, pave_min=1.2):
					if rng.random() < 0.7:
						self.put_kit(rng.choice(("SakuraBushA", "SakuraBushFar", "SakuraBushB")), bx, bz, self.h(bx, bz) - 0.1, (bx - x, bz - z), rng.uniform(0.9, 1.3), "bushes")
					else:
						self.put_kit(rng.choice(("RockSetA", "RockSetB")), bx, bz, self.h(bx, bz) - 0.4, (bx - x, bz - z), rng.uniform(0.6, 1.0), "rocks")
		# island trees (BlossomIsland, kept small for the join view)
		self.tag = "Island"
		for key in ("isl_l", "isl_r"):
			x, z = dsh.PIECE[key]["pos"]
			self.put_kit("SakuraTreeB", x, z, TOP + 0.9, (-x, -z), 0.92, "trees")
		return placed

	def rocks_and_moss(self, n=40):
		fl, gd = self.fl, self.gd
		self.tag = "Garden"
		ys, xs = np.nonzero(fl.inside & (gd.free > 1.5))
		k = 0
		tries = 0
		while k < n and tries < 4000:
			tries += 1
			i = rng.randrange(len(ys))
			x, z = float(fl.X[ys[i], xs[i]]), float(fl.Z[ys[i], xs[i]])
			name = rng.choice(("RockSetA", "RockSetB", "RockSetC"))
			sc = rng.uniform(0.7, 1.4)
			r = self.size[name][0] / 2 * sc
			if not self.ok(x, z, r, pave_min=1.0):
				continue
			self.put_kit(name, x, z, self.h(x, z) - 0.5 * sc, (rng.uniform(-1, 1), rng.uniform(-1, 1)), sc, "rocks", r)
			for _ in range(2):
				a = rng.uniform(0, math.tau)
				mx, mz = x + (r + 0.8) * math.cos(a), z + (r + 0.8) * math.sin(a)
				self.put_extra("X_Moss", mx, mz, self.h(mx, mz) + 0.02, (1, 0), rng.uniform(0.7, 1.3), "rocks")
			k += 1
		# rocks round the pond
		self.tag = "Pond"
		c = np.array(fl.pond_c)
		for kk in range(7):
			a = kk / 7 * math.tau + 0.3
			p = c + np.array((math.cos(a), math.sin(a))) * (POND["a"] + 2.2)
			if self.ok(p[0], p[1], 1.0, pave_min=0.8):
				self.put_kit(rng.choice(("RockSetA", "RockSetB")), p[0], p[1], self.h(*p) - 0.3, tuple(c - p), rng.uniform(0.7, 1.1), "rocks")
		return k

	def beds(self, n=18):
		fl, gd = self.fl, self.gd
		self.tag = "Bed"
		ys, xs = np.nonzero(fl.inside & (gd.free > 0.5) & (gd.free < 5) & (gd.mound < 0.6))
		k, tries = 0, 0
		while k < n and tries < 3000:
			tries += 1
			i = rng.randrange(len(ys))
			x, z = float(fl.X[ys[i], xs[i]]), float(fl.Z[ys[i], xs[i]])
			if not self.ok(x, z, 4.5, pave_min=2.0):
				continue
			gz_, gx_ = np.gradient(fl.pave)
			gi, gj = ys[i], xs[i]
			face = (-gx_[gi, gj], -gz_[gi, gj])
			self.put_kit("FlowerBed", x, z, self.h(x, z) - 0.05, face, 1.0, "beds", 4.6)
			k += 1
		return k

	# --- the outside ring --------------------------------------------------------------------------------------------------
	def ring(self, terrain, plateau):
		"""Tree clusters and rock outcrops on the ring and the outer hillside; each crown 2+ off every road."""
		trees = rocks = 0
		self.tag = "Ring"
		for b in np.arange(-180, 180, 1.5):
			if dsh.GAP[0] - 3 < b < dsh.GAP[1] + 3:
				continue
			cl = dsh.fbm(np.array([b * 3.0]), np.array([7.0]), 61, 40.0, 2)[0]
			if cl < -0.15:
				continue
			rim = plateau.rim(b)
			for u in (rng.uniform(4, 10), rng.uniform(12, 24), rng.uniform(26, 48)):
				if rng.random() < 0.45:
					continue
				x, z = polar(b + rng.uniform(-0.7, 0.7), rim + u)
				y = terrain.sample(x, z)
				if y < GROUND + 0.6 and u > 12:
					continue
				n = rng.choice(("SakuraTreeA", "SakuraTreeC", "SakuraTreeB", "SakuraTreeA"))
				sc = rng.uniform(0.85, 1.5)
				r = self.size[n][0] / 2 * sc
				if self.roads.dist([(x, z)])[0] < r + CLEAR + 1.0:
					continue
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
				u = rng.uniform(INNER_W_OUT, 30)
				x, z = polar(b, rim + u)
				sc = rng.uniform(1.8, 3.2)
				r = self.size["RockSetC"][0] / 2 * sc
				if self.roads.dist([(x, z)])[0] > r + CLEAR + 1 and not any((x - a) ** 2 + (z - c) ** 2 < (r + cc) ** 2 for a, c, cc in self.placed):
					self.put_kit(rng.choice(("RockSetC", "RockSetB")), x, z, terrain.sample(x, z) - 0.3 * sc, (rng.uniform(-1, 1), 1), sc, "ring", r)
					rocks += 1
		# small torii on the ridge, as draft 2
		self.tag = "Ridge"
		for b in (-150, -118, -86, -58, 140, 165):
			rim = plateau.rim(b)
			best = max(((terrain.sample(*polar(b, rim + u)), u) for u in np.arange(4, 30, 2.0)))
			x, z = polar(b, rim + best[1])
			if self.roads.dist([(x, z)])[0] > 12:
				self.put_kit("RidgeTorii", x, z, best[0] - 0.2, (-x, -z), 1.2, "ring")
		return trees, rocks

	def petals(self, n=4200):
		"""Fallen petals: small pink triangles on the grass and paths, denser under the trees."""
		fl = self.fl
		v, f = [], []
		trees = [(x, z, r) for x, z, r in self.placed if r > 3]
		for k in range(n):
			if trees and rng.random() < 0.7:
				x0, z0, r = trees[rng.randrange(len(trees))]
				a, rr = rng.uniform(0, math.tau), r * math.sqrt(rng.random()) * 1.3
				x, z = x0 + rr * math.cos(a), z0 + rr * math.sin(a)
			else:
				x, z = rng.uniform(fl.xs[0], fl.xs[-1]), rng.uniform(fl.zs[0], fl.zs[-1])
			if fl.at(fl.u, x, z) > -1 or fl.at(fl.dcourt, x, z) < COURT_WALK[0] or fl.at(fl.pond, x, z) < 0.3:
				continue
			y = (TOP + 0.08 if fl.at(fl.pave, x, z) < 0 else self.h(x, z) + 0.05) + 0.02
			a = rng.uniform(0, math.tau)
			s = rng.uniform(0.25, 0.45)
			i = len(v)
			v += [(x + s * math.cos(a), -(z + s * math.sin(a)), y), (x + s * math.cos(a + 2.4), -(z + s * math.sin(a + 2.4)), y), (x + s * 0.6 * math.cos(a + 3.9), -(z + s * 0.6 * math.sin(a + 3.9)), y)]
			f.append((i, i + 1, i + 2))
		mesh_obj("D_Petals", v, f, self.cols["petals"], [solid_mat("petal", "#F7B8CF", emit=0.15)])
		return len(f)


INNER_W_OUT = dsh.INNER_W + 4


def recolour_terrain(ob, terrain, world):
	"""Layered colour on the ring's terrain: lush grass at the foot, darker woods mid-slope, mossy crests, rock where steep,
	the stepped inner cliffs kept stone."""
	me = ob.data
	nv = len(me.vertices)
	co = np.empty(nv * 3)
	me.vertices.foreach_get("co", co)
	co = co.reshape(-1, 3)
	x, z, y = co[:, 0], -co[:, 1], co[:, 2]
	pal = HILL_PAL[world]
	low, mid, deep, crest, rock, cliff = (hexrgb(h) for h in pal)
	hgt = np.clip((y - GROUND) / 40.0, 0, 1)
	n = dsh.fbm(x, z, 101, 40.0, 3)
	col = low[None] + (mid - low)[None] * smooth(hgt + 0.15 * n, 0.08, 0.35)[:, None]
	col = col + (deep - col) * (np.clip(n, 0, 1) * smooth(hgt, 0.1, 0.5))[:, None] * 0.8
	col = col + (crest - col) * smooth(hgt + 0.1 * n, 0.55, 0.85)[:, None]
	# per face: cliff / rock faces keep stone colours
	nf = len(me.polygons)
	mi = np.empty(nf, np.int32)
	me.polygons.foreach_get("material_index", mi)
	ls = np.empty(nf, np.int32)
	me.polygons.foreach_get("loop_start", ls)
	lt = np.empty(nf, np.int32)
	me.polygons.foreach_get("loop_total", lt)
	lv = np.empty(len(me.loops), np.int32)
	me.loops.foreach_get("vertex_index", lv)
	lc = col[lv]
	face_of_loop = np.repeat(np.arange(nf), lt)
	fm = mi[face_of_loop]
	lc = np.where((fm == 3)[:, None] | (fm == 4)[:, None], cliff[None] * (0.92 + 0.08 * (fm == 4))[:, None], lc)
	lc = np.where((fm == 5)[:, None], rock[None], lc)
	ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
	c4 = np.concatenate([srgb_to_lin(np.clip(lc, 0, 1)), np.ones((len(lc), 1))], 1).astype(np.float32)
	ca.data.foreach_set("color", c4.ravel())
	m = vc_material(f"terrain_w{world}")
	for i in range(len(me.materials)):
		me.materials[i] = m


# ---------------------------------------------------------------------------------------------------------------------------
# Scene
# ---------------------------------------------------------------------------------------------------------------------------
DROP_PREFIX = ("D_", "Floor_Band_", "H_Floor", "P_boards", "P_boss", "P_court", "P_index", "P_items", "P_market", "P_shop", "P_quests", "P_team", "P_peds", "P_race_gate", "P_world_terrace", "P_lanterns", "T_Tree", "T_Outcrops", "P_isl_l_tree", "P_isl_r_tree")


def strip_draft(col):
	import bpy

	for ob in list(col.objects):
		n = ob.name
		if n == "P_world_gate_extent":
			continue
		if n.startswith(DROP_PREFIX) or n.startswith("P_world_gate") or n.endswith("_hdr") or n.endswith("_hdr_emblem"):
			bpy.data.objects.remove(ob)


def tri_count(ob):
	if ob.type != "MESH":
		return 0
	return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def build(world, portal, fast, notes):
	import bpy

	t0 = time.time()
	roads1, roads2 = dsh.Roads(1), dsh.Roads(2)

	class Both:
		def dist(self, pts):
			return np.minimum(roads1.dist(pts), roads2.dist(pts))

	both = Both()
	apply_layout(portal)
	plateau = dsh.Plateau(both)
	terrain = dsh.Terrain(plateau, both)
	terrain.slopes()
	dsh.place_w2_islands(plateau, terrain)
	print("TIME terrain", round(time.time() - t0), flush=True)
	scene, cam, col, _counts = dsh.blender_build(world, roads1 if world == 1 else roads2, both, plateau, terrain, fast)
	strip_draft(col)
	scene.render.image_settings.quality = 88
	if not fast:
		scene.eevee.taa_render_samples = 32
	load_glows(world)
	cats = ["pieces", "court", "gates", "ground", "paving", "kerbs", "walls", "water", "trees", "bushes", "rocks", "lanterns", "benches", "beds", "petals", "ring"]
	cols = {}
	for c in cats:
		cc = bpy.data.collections.new("R_" + c)
		scene.collection.children.link(cc)
		cols[c] = cc
	MC = place_pieces(world, cols, notes)
	gates_state = altar_gates(world, cols, MC, notes)
	print("TIME pieces", round(time.time() - t0), flush=True)
	feats = network(portal, plateau)
	fl = Fields(plateau, both, feats, terrain)
	jv = JoinView()
	gd = Ground(fl, jv)
	gd.add_terraces(jv)
	fl.pave_eval()
	build_ground(fl, gd, world, cols["ground"])
	_pav, band = build_paving(fl, world, cols["paving"])
	segs = marching(fl, 2)
	kept = build_kerbs(fl, segs, world, cols["kerbs"])
	build_bands(fl, feats, band, cols["paving"])
	steps = build_walls(gd, world, cols["walls"])
	build_pond(fl, world, cols["water"])
	print("TIME ground", round(time.time() - t0), flush=True)
	dr = Dresser(fl, gd, jv, both, cols, world)
	dr.path_lanterns(feats)
	n_trees = dr.trees(56)
	n_beds = dr.beds(16)
	dr.edge_planting(kept)
	n_rocks = dr.rocks_and_moss(36)
	ring_trees, ring_rocks = dr.ring(terrain, plateau)
	n_pet = dr.petals()
	tob = bpy.data.objects.get("T_Terrain")
	if tob:
		recolour_terrain(tob, terrain, world)
	print("TIME dressing", round(time.time() - t0), flush=True)
	STATE.update(fl=fl, gd=gd, dr=dr, feats=feats, plateau=plateau, terrain=terrain, both=both, roads1=roads1, roads2=roads2, steps=steps)
	info = {"terraces": [{k: round(v, 1) for k, v in t.items()} for t in gd.terraces], "steps": steps, "gates": gates_state,
		"dressing": dr.count, "garden_trees": n_trees, "ring_trees": ring_trees, "ring_rocks": ring_rocks, "beds_extra": n_beds, "rocks": n_rocks, "petals": n_pet}
	return scene, cam, col, cols, fl, gd, plateau, terrain, both, roads1, roads2, info, feats


# ---------------------------------------------------------------------------------------------------------------------------
# Measurements
# ---------------------------------------------------------------------------------------------------------------------------
def gap_robust(P1, P2, step=1.0):
	"""Plan gap between two polygons (-1 if they overlap), sampling their edges (catches crossings)."""

	def dense(poly):
		out = []
		for i in range(len(poly)):
			a, c = np.array(poly[i - 1], float), np.array(poly[i], float)
			n = max(1, int(np.linalg.norm(c - a) / step))
			out += [tuple(a + (c - a) * k / n) for k in range(n)]
		return out

	A, B = dense(P1), dense(P2)
	if any(dsh._inside(p, P2) for p in A) or any(dsh._inside(p, P1) for p in B):
		return -1.0
	A, B = np.array(A), np.array(B)
	return float(np.min(np.hypot(A[:, None, 0] - B[None, :, 0], A[:, None, 1] - B[None, :, 1])))


def candidate_numbers(portal, fl, both, roads1, roads2, plateau, cols):
	import bpy

	W = dsh.PIECE["world"]
	x, z = W["pos"]
	b, d = bearing(x, z)
	poly = dsh.piece_poly(W)
	ext = dsh.wp_extent(W)
	pts = np.array([(px, pz) for px, _py, pz in ext] + list(poly))
	# the placed meshes too (terrace and portal)
	mv = []
	for ob in cols["pieces"].objects:
		if ob.name.startswith(("P_world_gate", "P_world_terrace")) and ob.type == "MESH":
			mw = ob.matrix_world
			mv += [(w.x, -w.y) for w in (mw @ v.co for v in list(ob.data.vertices)[::2])]
	mv = np.array(mv) if mv else pts
	out = {"pos": [round(x, 1), round(z, 1)], "angle": round(b, 1), "dist": round(d, 1), "yaw": W.get("yaw", 0.0), "label": CANDIDATES[portal]["label"]}
	out["road_w1"] = round(float(min(roads1.dist(pts).min(), roads1.dist(mv).min())), 1)
	out["road_w2"] = round(float(min(roads2.dist(pts).min(), roads2.dist(mv).min())), 1)
	out["lane_gap"] = round(min(plateau.rim(bearing(px, pz)[0]) - plateau.lane_inset(bearing(px, pz)[0]) - 0.6 - bearing(px, pz)[1] for px, pz in pts), 1)
	gaps = {}
	for p in dsh.PIECES:
		if p["key"] in ("world",):
			continue
		gaps[p["key"]] = round(gap_robust(poly, dsh.piece_poly(p)), 1)
	out["gaps"] = dict(sorted(gaps.items(), key=lambda kv: kv[1])[:6])
	if CANDIDATES[portal]["neighbour"] == "boss":
		out["neighbour"] = "Boss Gate terrace"
		out["neighbour_gap"] = gaps["boss"]
	else:
		gp = []
		for ob in cols["gates"].all_objects:
			if ob.type == "MESH":
				mw = ob.matrix_world
				gp += [(w.x, -w.y) for w in (mw @ v.co for v in list(ob.data.vertices)[::2])]
		gp = np.array(gp)
		P = np.array(poly)
		dmin = min(float(np.min(np.hypot(gp[:, 0] - px, gp[:, 1] - pz))) for px, pz in P)
		edge = min(float(seg_d(gp[:, 0], gp[:, 1], P[i], P[i - 1]).min()) for i in range(len(P)))
		inside = any(dsh._inside((gx, gz), list(map(tuple, P))) for gx, gz in gp[::5])
		co, _X, _Y = court_frame()
		out["neighbour"] = "altar gate ring (" + ("final" if bpy.data.objects.get("AltarGates_Root") else "stand-in") + ")"
		out["neighbour_gap"] = -1.0 if inside else round(min(dmin, edge), 1)
		out["court_centre_dist"] = round(float(min(math.hypot(px - co[0], pz - co[1]) for px, pz in P)), 1)
	return out


def clearance(cols, roads1, roads2):
	"""Min plan distance of each category's geometry to the roads of both worlds (the pad's link is exempt)."""
	out = {}
	for cat, cc in cols.items():
		pts = []
		for ob in cc.all_objects:
			if ob.type != "MESH" or ob.name.startswith("P_pad"):
				continue
			mw = ob.matrix_world
			if len(ob.data.vertices) > 64:
				step = max(1, len(ob.data.vertices) // 6000)
				pts += [(w.x, -w.y) for w in (mw @ v.co for v in list(ob.data.vertices)[::step])]
			else:
				pts += [(w.x, -w.y) for w in (mw @ __import__("mathutils").Vector(c) for c in ob.bound_box)]
		if not pts:
			continue
		P = np.array(pts)
		d1, d2 = roads1.dist(P), roads2.dist(P)
		i = int(np.argmin(np.minimum(d1, d2)))
		out[cat] = {"w1": round(float(d1.min()), 1), "w2": round(float(d2.min()), 1), "at": [round(float(P[i, 0]), 1), round(float(P[i, 1]), 1)]}
	return out


def tri_report(col, cols):
	import bpy

	out = {}
	for cat, cc in cols.items():
		out[cat] = sum(tri_count(o) for o in cc.all_objects)
	kept = {}
	for ob in col.objects:
		k = ob.name.split("_")[0] + "_" + ob.name.split("_")[1] if "_" in ob.name else ob.name
		kept[k] = kept.get(k, 0) + tri_count(ob)
	out["draft2_kept"] = {k: v for k, v in kept.items() if v}
	total = sum(tri_count(o) for o in bpy.context.scene.objects if o.visible_get() and not o.hide_render)
	out["scene_total"] = total
	ctx = sum(v for k, v in out["draft2_kept"].items() if k.startswith("Ctx"))
	out["scene_total_without_roads"] = total - ctx
	return out


def ground_slope(gd):
	gz, gx = np.gradient(gd.h)
	sl = np.degrees(np.arctan(np.hypot(gx, gz)))
	m = gd.fl.inside & (gd.fl.pave > 1.5) & (gd.fl.pond > 1)
	for t in gd.terraces:  # the terrace walls are walls, not slopes
		d = np.hypot(gd.fl.X - t["x"], gd.fl.Z - t["z"])
		m &= np.abs(d - t["r"]) > 1.5
	return round(float(sl[m].max()), 1), round(float(gd.mound.max()), 1)


# ---------------------------------------------------------------------------------------------------------------------------
# Shots
# ---------------------------------------------------------------------------------------------------------------------------
def plan_shot(out, name, cam, col, world, portal, gates_state):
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
	for p in dsh.PIECES:
		if p["key"] in ("carpet",):
			continue
		x, z = p["pos"]
		b, d = bearing(x, z)
		short = p["label"].replace(" terrace", "").replace("Gamepass pedestals", "Pedestals").replace("Summon altar court", "Summon court").replace("Sakura island", "Island")
		if p["key"] == "world":
			short = f"WORLD PORTAL {portal}"
		nud = " (nudged)" if p["key"] in NUDGES[portal] else ""
		label(f"{short}{nud}\n{b:+.0f} / {d:.0f}", *moved.get(p["key"], (x, z)), 4.4, "lab_yellow" if p["key"] == "world" or nud else "lab_white")
	label("SPAWN", *tf(-14, 0), 4.4, "lab_cyan")
	label("koi garden\n(old portal spot)", *polar(POND["angle"] + 22, POND["dist"] + 6), 3.6, "lab_pink")
	cx, cz = court_pt(0, -76)
	label("altar gate ring: " + ("lead's final model" if gates_state == "final" else "STAND-IN"), cx, cz, 3.6, "lab_pink")
	label(f"WORLD {world}  SAKURA DOJO HUB  draft 3 remodel, World Portal {portal}\nahead (Race Start) up; right = player's right\nangle (+ right) / distance from spawn", *tf(185, -150), 4.6)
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


def side_by_side(left, right, path, labels=None):
	import bpy

	cells = []
	for p in (left, right):
		img = bpy.data.images.load(p)
		img.scale(960, 540)
		px = np.empty(960 * 540 * 4, np.float32)
		img.pixels.foreach_get(px)
		cells.append(px.reshape(540, 960, 4))
	gap = np.ones((540, 12, 4), np.float32)
	full = np.concatenate([cells[0], gap, cells[1]], 1)
	o = bpy.data.images.new("sbs", full.shape[1], full.shape[0])
	o.pixels.foreach_set(full.ravel())
	o.filepath_raw, o.file_format = path, "JPEG"
	o.save()
	print("SHOT", os.path.basename(path), flush=True)


def shots(out, pre, scene, cam, col, world, portal, roads1, gates_state, which):
	views = dsh.track_views(roads1)
	if "join" in which:
		dsh.aim(cam, *dsh.join_cam())
		dsh.render(out, pre + "join")
	if "overview" in which:
		e, l = polar(165, 250), polar(0, 30)
		dsh.aim(cam, (e[0], 175.0, e[1]), (l[0], 0.0, l[1]), fov=50)
		dsh.render(out, pre + "overview")
	if "refview" in which:
		dsh.aim(cam, *dsh.ref_cam(), fov=50)
		dsh.render(out, pre + "refview")
	if "walk_stalls" in which:
		e, l = polar(70, 12), polar(-96, 112)
		dsh.aim(cam, (e[0], SPAWN_TOP + 7.5, e[1]), (l[0], TOP + 5, l[1]), fov=70)
		dsh.render(out, pre + "walk_stalls")
	if "walk_altar" in which:
		e, l = polar(0, 12), polar(180, 100)
		dsh.aim(cam, (e[0], SPAWN_TOP + 7.5, e[1]), (l[0], TOP + 9, l[1]), fov=70)
		dsh.render(out, pre + "walk_altar")
	if "track_a" in which:
		v = views[5]
		dsh.aim(cam, v["eye"], v["look"])
		dsh.render(out, pre + "track_a")
	if "track_b" in which:
		v = views[7]
		dsh.aim(cam, v["eye"], v["look"])
		dsh.render(out, pre + "track_b")
	if "top" in which:
		plan_shot(out, pre + "top", cam, col, world, portal, gates_state)
	if "before_after" in which and world == 1 and os.path.exists(OLD_OVERVIEW) and os.path.exists(os.path.join(out, pre + "overview.jpg")):
		side_by_side(OLD_OVERVIEW, os.path.join(out, pre + "overview.jpg"), os.path.join(out, pre + "before_after.jpg"))
	return [{"at": v["at"], "eye": [round(c, 1) for c in v["eye"]]} for v in (views[5], views[7])]


# ---------------------------------------------------------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------------------------------------------------------
def write_md(out):
	reps = {}
	for w in (1, 2):
		p = os.path.join(out, f"report_w{w}.json")
		if os.path.exists(p):
			reps[w] = json.load(open(p))
	L = ["# Sakura Dojo Hub: remodel draft 3 (World Portal candidates A and B)", ""]
	L.append("DRAFT ONLY (design doc 4.24). Owner request 2026-12-02 (\"populate the terrain with roads and pavement ... Move the world gate towrads the gate altar area (but away from it) ... Spawn altar should ghave gates around it ... Show me a full blender remodel\"); answers: World Portal \"Draft both, I'll pick\", roads \"Stone paths between pieces\".")
	L.append("Script: `tools/blender/plaza/remodel_sakura_hub.py` (`blender -b --factory-startup -P tools/blender/plaza/remodel_sakura_hub.py -- --world 1|2 --portal A|B`). Generated; do not hand-edit.")
	L.append("Built on draft 2 (`draft_sakura_hub.py`, imported, not edited): its roads, plateau, mountain ring (35-degree rule), railing, runner lane and sky are kept; its blockout pieces and dressing are replaced by the real hub models (`build/hub/pieces/*`), the altar gate ring (`assets/hub_pieces/altar_gates/altar_gates_w<n>.blend`) and the new ground.")
	L.append("")
	for w, rep in sorted(reps.items()):
		L.append(f"## World {w}")
		L.append("")
		for c, r in sorted(rep.get("candidates", {}).items()):
			n = r["portal"]
			L.append(f"### Candidate {c}: {n['label']}")
			L.append("")
			L.append(f"- Position: world ({n['pos'][0]}, {n['pos'][1]}), {n['angle']:+.1f} deg / {n['dist']:.1f} from the spawn, turned {n['yaw']:+.0f} deg off facing the spawn.")
			L.append(f"- Gap to its neighbour ({n['neighbour']}): **{n['neighbour_gap']}** studs" + (f"; nearest point {n['court_centre_dist']} from the court centre" if "court_centre_dist" in n else "") + ".")
			L.append(f"- Road clearance (terrace, portal mesh and tidal3 rings): World 1 roads {n['road_w1']}, World 2 roads {n['road_w2']} (rule 2). Runner lane: {n['lane_gap']} inside it.")
			L.append(f"- Nearest pieces: " + ", ".join(f"{k} {v}" for k, v in n["gaps"].items()))
			jv = r["join_view"]
			wp = jv.get("World Portal", {})
			rs = jv.get("Race Start gate", {})
			L.append(f"- Join view (JOIN_CAMERA Head 7): Race Start {rs.get('mesh_vertices_in_frame_pct')}% of its mesh in frame, {rs.get('seen_pct')}% seen (cover {rs.get('cover')}); World Portal {wp.get('mesh_vertices_in_frame_pct')}% in frame (margin {wp.get('mesh_margin_px')} px), {wp.get('seen_pct')}% seen -> **{r['portal_join']}**.")
			if r.get("nudges"):
				L.append("- Nudges: " + "; ".join(f"{k} {v['from']} -> {v['to']} ({v['why']})" for k, v in r["nudges"].items()))
			else:
				L.append("- Nudges: none.")
			L.append(f"- Renders: " + ", ".join(f"`{s}`" for s in r.get("shots", [])))
			L.append("")
		r0 = next(iter(rep.get("candidates", {}).values()), None)
		if not r0:
			continue
		L.append(f"### Ground and dressing (World {w}, candidate {r0['candidate']})")
		L.append("")
		inf = r0["info"]
		L.append(f"- Altar gate ring: {inf['gates']} (lead's AltarGates collection, placed like the court)." if inf["gates"] == "final" else "- Altar gate ring: STAND-IN (the gates file was missing).")
		L.append(f"- Interior: mounds up to {r0['ground']['mound_max']} studs (max ground slope {r0['ground']['max_slope']} deg, rule 35); {len(inf['terraces'])} raised planted terraces with stone retaining walls (tops " + ", ".join(f"{t['top'] - TOP:.1f}" for t in inf["terraces"]) + " over the floor), steps on " + str(len(inf["steps"])) + " of them.")
		L.append(f"- Dressing (kit GLBs as linked copies): " + ", ".join(f"{k} {v}" for k, v in sorted(inf["dressing"].items())) + f"; petals {inf['petals']}.")
		L.append(f"- Outside: {inf['ring_trees']} trees and {inf['ring_rocks']} outcrops on the ring and hillside, layered colour on the terrain (foot grass, darker woods, mossy crests, rock where steep).")
		L.append("")
		L.append("Triangles (this scene; every copy counted):")
		L.append("")
		L.append("| Category | Tris | New in draft 3 |")
		L.append("|---|---|---|")
		tr = r0["tris"]
		for k in ("pieces", "court", "gates", "ground", "paving", "kerbs", "walls", "water", "trees", "bushes", "rocks", "lanterns", "benches", "beds", "petals", "ring"):
			L.append(f"| {k} | {tr.get(k, 0):,} | yes |")
		for k, v in sorted(tr["draft2_kept"].items(), key=lambda kv: -kv[1]):
			L.append(f"| {k} (draft 2, kept) | {v:,} | no |")
		L.append(f"| **whole scene** | **{tr['scene_total']:,}** | |")
		L.append(f"| whole scene without Track roads (context) | {tr['scene_total_without_roads']:,} | |")
		L.append("")
		L.append("Clearance to roads (plan, studs to the wall's outer face; rule 2, the pad's link exempt):")
		L.append("")
		L.append("| Category | World 1 roads | World 2 roads |")
		L.append("|---|---|---|")
		for k, v in sorted(r0["clearance"].items(), key=lambda kv: kv[1]["w1"]):
			L.append(f"| {k} | {v['w1']} | {v['w2']} |")
		L.append("")
		if r0.get("track_views"):
			L.append("Outside slope from Track 1 (race camera, the two rendered views): " + "; ".join(f"at {t['at']} max window {t['slopes']['window_out']} deg" for t in r0["track_views"]) + " (rule 35 over a 20-stud rise).")
			L.append("")
	probs = []
	for w, rep in sorted(reps.items()):
		for c, r in sorted(rep.get("candidates", {}).items()):
			for p in r.get("problems", []):
				probs.append(f"- World {w}, {c}: {p}")
	L.append("## Not met / open")
	L.append("")
	L += probs or ["- none found by the checks."]
	L += [
		"- Design doc 4.43 item 1 (\"Ahead-right on a matching terrace: the World Portal\") and item 11 (\"the World Portal on the ahead-right terrace\") are fixed rules: adopting either candidate changes them, so the owner's pick has to be written into the design doc and WORLD_REDESIGN_SPEC 4.5 (with its date) before any build.",
		"- Candidate A gap 16.0 instead of 8-15: at 8-15 studs from the Boss terrace (left of it, about -64 / 66) the portal is 35-60% inside the join frame, which breaks the fixed rule (whole if in view); no spot is whole there. A therefore stands at the closest spot fully outside the join frame (its nearest point about 7 px past the frame's left edge at 1600 wide; a JOIN_CAMERA change would bring its edge in). The Leaderboards had to move for it (listed above).",
		"- Candidate B needs no nudge: it stands between the right street and the spawn plaza, 10.5 from the gate ring's main-gate corner (91.7 from the court centre, outside the lead's r 85), 4.9 from the Quests board, 10.2 from the Team stall; its stairs land on the spawn plaza.",
		"- Ring outcrops: few rock outcrops fit on the outside (most spots are within a crown plus 2 studs of a road); the hillside reads through layered colour, trees and undergrowth instead.",
		"- Sensei and Best Roll stay draft-2 blockouts (no hub GLB exists for them); the railing, runner lane, mossy bank, waterfalls and the Race Start sign are draft 2's.",
		"- The ground, paving, kerbs and walls are draft meshes: in Studio the grass and mounds would be Terrain, the paths textured Parts or MeshParts; the triangle counts above are for budgeting only.",
	]
	open(os.path.join(out, "report.md"), "w").write("\n".join(L) + "\n")


# ---------------------------------------------------------------------------------------------------------------------------
# --export: the game's inputs (owner 2026-12-02 "build it in Studio", candidate A): remodel_w<n>.json (paths, plazas, polys,
# rings, kerb, terraces, mounds, pond, ground colours, paving keys; tools/blender/hub/write_hub_remodel.py makes
# src/shared/HubRemodel.luau of it) and dressing_w<n>.json (the HubDressing placements; tools/blender/hub/write_hub_dressing.py),
# trimmed to the Studio budget. No render, no report.md.
# ---------------------------------------------------------------------------------------------------------------------------
KIT_MANIFEST = os.path.join(ROOT, "assets", "hub_pieces", "{}", "export_manifest_w{}.json")
LEDGER = os.path.join(ROOT, "tools", "blender", "hub", "hub_pieces.json")
LANE_STAIRS = os.path.join(ROOT, "assets", "hub_draft3", "lane_stairs.json")  # tools/blender/hub/hub_lane_stairs.luau (candidate A)
OLD_DRESSING = os.path.join(ROOT, "assets", "hub_draft", "dressing_w{}.json")  # draft 2's export: the railing and waterfalls draft 3 keeps
KERB = {"Height": 0.42, "Width": 0.6}  # build_kerbs: top TOP + 0.42, 0.6 deep, on every paved edge
# the draft's procedural extras -> uploaded kit keys where the look allows (fewest new uploads); None: not exported
EXTRA_KEY = {"X_Shrub": ("SakuraBushFar", 0.85), "X_Moss": None, "X_Bench": ("HubBench", 1.0)}
POND_KEY = {"bridge": "PondBridge", "koi": "KoiFish", "lily": "LilyPad", "rim": "RockSetA"}
GROUP = {"Path": "Path", "Carpet": "Carpet", "Plaza": "Plaza", "Spawn": "Spawn", "Edge": "Edge", "Terrace": "Terrace", "Garden": "Garden", "Bed": "Garden", "Pond": "Pond", "Ring": "Ring", "Ridge": "Ridge"}
# Studio budget (WRS 4.5 "Remodel draft 3", "Studio budget", proposed): per world the gate ring 12,000 and the new dressing (keys
# matching DRESS_KEYS, every copy counted) 40,000; the railing, waterfalls and pond pieces are outside it (HubDraft D.Budget)
DRESS_BUDGET = 90000  # WRS 4.5 raised 2026-12-02 from 40,000 (lead: the garden must not read "too barren"), proposed
DRESS_KEYS = ("SakuraTree", "SakuraBush", "RockSet", "FlowerBed", "StoneLantern", "Bench", "RidgeTorii", "Shrub", "Moss")
COURT_C, COURT_R = (93.8, -87.1), 66.0  # "no mound, tree or bush within r 66 of the court centre"
MAY_PAVE = ("Lantern", "LampPost", "Bench", "Railing", "Banner", "Komainu", "PondBridge")  # may stand on paving or kerbs
# the lead's allocation of the 40,000 (proposed): fixed pieces first, then each group's share, the trees the rest
QUOTA = {"ring": 20000, "trees": 40000, "lanterns": 6500, "bushes": 9000, "beds": 4600, "rocks": 3000}
SPACING = {"trees": 11.0, "ring": 9.0, "bushes": 3.5, "beds": 16.0, "rocks": 7.0, "lanterns": 0.0}
DRESS_AIM = 87500  # stop the last (leftover) fill here, under DRESS_BUDGET
PART_TRIS = {"Block": 12, "Cylinder": 96, "Wedge": 8}  # rendered triangles per Roblox Part shape (estimate)


def v2(p):
	return [round(float(p[0]), 2), round(float(p[1]), 2)]


def fit_mounds(fl, gd, n_max=80):
	"""The draft's noise mounds as discrete Terrain bumps: { Centre, Radius, Height } with the profile
	Height * (1 + cos(pi d / Radius)) / 2 (d < Radius), combined by max. Each stays inside its free ground (off the paving,
	pieces, lane, court, pond, spawn and roads, as the draft's mounds) and under 35 degrees (Radius >= 2.3 Height)."""
	res = gd.mound.copy()
	X, Z = fl.X, fl.Z
	for t in gd.terraces:
		res[np.hypot(X - t["x"], Z - t["z"]) < t["r"] + 2.0] = 0
	out = []
	dirs = [(math.cos(k / 16 * math.tau), math.sin(k / 16 * math.tau)) for k in range(16)]
	for _ in range(n_max):
		i = int(np.argmax(res))
		iy, ix = divmod(i, res.shape[1])
		H = float(res[iy, ix])
		if H < 0.5:
			break
		cx, cz = float(X[iy, ix]), float(Z[iy, ix])
		reach = []
		for dx, dz in dirs:
			d = 1.0
			while d < 40 and fl.at(gd.mound, cx + dx * d, cz + dz * d) > 0.2 * H:
				d += 1.0
			reach.append(d)
		R = min(float(np.mean(reach)) * 1.1, float(fl.at(gd.free, cx, cz)) - 1.0)
		D = np.hypot(X - cx, Z - cz)
		if R < 4.0:
			res[D < 3.0] = 0
			continue
		H = min(H, R / 2.3)
		prof = np.where(D < R, H * (1 + np.cos(np.pi * np.minimum(D / R, 1))) / 2, 0)
		res = np.maximum(res - prof, 0)
		res[D < R * 0.5] = 0
		out.append({"Centre": v2((cx, cz)), "Radius": round(R, 2), "Height": round(H, 2)})
	return out


def clear_mounds_for(mounds, st):
	"""Shrinks every mound the flight (From -> To, Width, a stud's margin) would sit on, so its edge stops short of it (Height kept
	under 35 degrees); a mound left under 4 across is dropped (Radius set 0, filtered out). Returns a note."""
	hit = 0
	for m in mounds:
		g = dsh._seg_dist(tuple(m["Centre"]), tuple(st["From"]), tuple(st["To"])) - st["Width"] / 2 - 1.0
		if g < m["Radius"]:
			hit += 1
			m["Radius"] = round(max(0.0, g), 2)
			m["Height"] = round(min(m["Height"], m["Radius"] / 2.3), 2)
	return "%d mound(s) shrunk back from the flight" % hit


def mound_height(mounds, x, z):
	h = 0.0
	for m in mounds:
		d = math.hypot(x - m["Centre"][0], z - m["Centre"][1])
		if d < m["Radius"]:
			h = max(h, m["Height"] * (1 + math.cos(math.pi * d / m["Radius"])) / 2)
	return h


def terrace_steps(fl, t, gd, mounds, width=5.0, run=1.1, rise=1.0, over_mounds=False):
	"""A flight from the terrace's edge down to the floor: Count = ceil(top - floor), each step at most `rise` high and `run`
	deep, { From (foot), To (top edge), Width, Count, Lands = "paving" | "grass" }, or (None, why). Every direction round the
	terrace is tried; the flight (its full width, a stud past its foot) must keep 3 off the lane, 2 inside the rim, 2.5 off the
	roads, out of r 66 of the court, 1 off the pond, 1 off the pieces, the hub's stairs, the other terraces and the mounds. Of the
	directions that fit, the one landing on (or nearest) paving that is not the lane promenade wins, then the shortest walk to
	it. Every terrace taller than 1.5 over the floor gets one when any direction fits (lead, 2026-12-02: design doc item 12
	"most with steps")."""
	h = t["top"] - TOP
	if h <= 1.5:
		return None, "%.1f over the floor (1.5 or less: no steps needed)" % h
	n = int(math.ceil(h / rise - 1e-6))
	foot = t["r"] + 0.5 + n * run
	promenade = fl.kinds.index("promenade")
	stairs = [[tuple(q) for q in b] for b in json.load(open(LANE_STAIRS))["StairBoxes"]]
	best, why = None, {}
	for k in range(144):
		a = k / 144 * math.tau
		d = (math.cos(a), math.sin(a))
		bad = None
		for s_ in np.arange(t["r"] + 0.5, foot + 1.01, 0.5):
			for o in (-width / 2 - 0.3, -width / 4, 0, width / 4, width / 2 + 0.3):
				q = (t["x"] + d[0] * s_ - d[1] * o, t["z"] + d[1] * s_ + d[0] * o)
				if fl.at(fl.lane, *q) < 3.0:
					bad = "the lane"
				elif fl.at(fl.u, *q) > -2.0:
					bad = "the rim"
				elif fl.at(fl.road, *q) < CLEAR + 0.5:
					bad = "a road"
				elif math.hypot(q[0] - COURT_C[0], q[1] - COURT_C[1]) < COURT_R:
					bad = "the court's r 66"
				elif fl.at(fl.pond, *q) < 1.0:
					bad = "the pond"
				elif fl.at(fl.piece, *q) < 1.0:
					bad = "a piece"
				elif any(math.hypot(q[0] - u["x"], q[1] - u["z"]) < u["r"] + 1.0 for u in gd.terraces if u is not t):
					bad = "another terrace"
				elif not over_mounds and s_ > t["r"] + 1.0 and mound_height(mounds, *q) > 0.4:
					bad = "a mound"
				elif any(dsh._inside(q, st) for st in stairs):
					bad = "a stair"
				if bad:
					break
			if bad:
				break
		if bad:
			why[bad] = why.get(bad, 0) + 1
			continue
		fp = (t["x"] + d[0] * (foot + 0.5), t["z"] + d[1] * (foot + 0.5))
		pv = float(fl.at(fl.pave, *fp))
		onpave = pv < 0.5 and fl.at(fl.kind, *fp) != promenade
		score = (0 if onpave else 1, max(pv, 0.0))
		if best is None or score < best[0]:
			best = (score, a, onpave)
	if best is None:
		return None, "no direction fits (%s)" % ", ".join("%s %d" % kv for kv in sorted(why.items(), key=lambda kv: -kv[1]))
	_, a, onpave = best
	d = (math.cos(a), math.sin(a))
	return {"From": v2((t["x"] + d[0] * foot, t["z"] + d[1] * foot)), "To": v2((t["x"] + d[0] * (t["r"] - 0.1), t["z"] + d[1] * (t["r"] - 0.1))),
		"Width": width, "Count": n, "Lands": "paving" if onpave else "grass"}, None


def clip_convex(subject, clip):
	"""Sutherland-Hodgman: the part of polygon `subject` inside the convex polygon `clip` (both [(x, z)], any winding)."""
	def area(P):
		return sum(P[i - 1][0] * P[i][1] - P[i][0] * P[i - 1][1] for i in range(len(P))) / 2

	if area(clip) < 0:
		clip = clip[::-1]
	out = list(subject)
	for i in range(len(clip)):
		a, b = clip[i - 1], clip[i]
		inside = lambda p: (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]) >= 0  # noqa: E731
		src, out = out, []
		for j in range(len(src)):
			p, q = src[j - 1], src[j]
			if inside(q):
				if not inside(p):
					out.append(_cross(p, q, a, b))
				out.append(q)
			elif inside(p):
				out.append(_cross(p, q, a, b))
		if not out:
			break
	return out


def _cross(p, q, a, b):
	x1, y1, x2, y2, x3, y3, x4, y4 = p[0], p[1], q[0], q[1], a[0], a[1], b[0], b[1]
	den = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
	t = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / den
	return (x1 + t * (x2 - x1), y1 + t * (y2 - y1))


def ledger_images(world):
	led = json.load(open(LEDGER))
	return {k: int(v["Asset"]) for k, v in led.items() if v.get("Kind") == "Image" and v.get("World") == world and v.get("Asset") and v.get("Reviewed")}


def parts_estimate(doc):
	"""Rendered triangles of the paving, kerbs and terraces as Parts (estimate, PART_TRIS)."""
	B, C, W = PART_TRIS["Block"], PART_TRIS["Cylinder"], PART_TRIS["Wedge"]
	t = 0
	for p in doc["Paths"]:
		t += (len(p["Points"]) - 1) * 3 * B + len(p["Points"]) * C  # a slab and two kerbs per leg, a disc at each joint and end
	t += len(doc["Plazas"]) * (2 * C + 24 * B)  # paving disc, band ring, 24 kerb stones
	t += sum((len(q["Points"]) - 2) * 2 * W + len(q["Points"]) * B for q in doc["Polys"])  # wedge pairs, a kerb per edge
	t += sum(48 * B for _ in doc["Rings"])
	for tr in doc["Terraces"]:
		t += 2 * C + sum(s.get("Count", 4) * B for s in tr["Steps"])  # wall and top cylinders, the steps
	return t


def export_remodel(world, portal, out):
	fl, gd, feats = STATE["fl"], STATE["gd"], STATE["feats"]
	doc = {"Version": 1, "World": world, "Portal": portal, "FloorTop": TOP,
		"Source": "tools/blender/plaza/remodel_sakura_hub.py --export --portal %s (generated; do not edit)" % portal,
		"Frame": "world (x, z) studs, the spawn at (0, 0) (= SpawnArea hub-local minus SpawnArea.CENTRE); y = world height, floor top FloorTop",
		"Paths": [], "Plazas": [], "Polys": [], "Rings": [], "Kerb": dict(KERB), "Terraces": [], "Mounds": [], "Pond": None}
	clear = {}
	for f in feats:
		if f["t"] == "lane":
			continue  # the lane promenade: the game's OutlineTrack strips stand there (HubLayout.LanePath); not paved here
		s = fl.feat_sdf(f, fl.X, fl.Z) < 0
		clear[f["name"]] = {"road": round(float(fl.road[s].min()), 1), "rim": round(float(-fl.u[s].max()), 1)} if s.any() else None
		if f["t"] == "path" and f["name"] == "koi bridge":
			# split at the pond: each half stops 10 from its centre along the bridge (the water reaches about 8.6; the bridge,
			# 22 long, laps over both ends), so no paving lies in the water
			c, du = fl.pond_c, fl.pond_axis
			ends = [(c[0] - du[0] * 10, c[1] - du[1] * 10), (c[0] + du[0] * 10, c[1] + du[1] * 10)]
			for nm, pts in (("koi bridge (carpet side)", [f["pts"][0], ends[0]]), ("koi bridge (pedestal side)", [ends[1], f["pts"][-1]])):
				doc["Paths"].append({"Name": nm, "Kind": f["kind"], "Width": round(2 * f["hw"], 2), "Lit": bool(f["lit"]), "Points": [v2(p) for p in pts]})
		elif f["t"] == "path":
			doc["Paths"].append({"Name": f["name"], "Kind": f["kind"], "Width": round(2 * f["hw"], 2), "Lit": bool(f["lit"]), "Points": [v2(p) for p in f["pts"]]})
		elif f["t"] == "disc":
			doc["Plazas"].append({"Name": f["name"], "Kind": "plaza", "Centre": v2(f["c"]), "Radius": round(f["r"], 2), "Band": bool(f.get("band", True) and f["r"] >= 9)})
		elif f["t"] == "poly":
			# clipped 1.5 inside the game's runner lane (HubLayout.LanePath, lane_stairs.json): the race plaza runs past the rim
			# by the Race Start gap and over the right-side bank in the draft
			lane = json.load(open(LANE_STAIRS))["LanePath"]
			inner = [(x * (1 - 1.5 / math.hypot(x, z)), z * (1 - 1.5 / math.hypot(x, z))) for x, z in lane]
			pts = f["pts"]
			if not all(dsh._inside(tuple(q), inner) for q in pts):
				pts = clip_convex(inner, list(pts))
			doc["Polys"].append({"Name": f["name"], "Kind": f["kind"], "Points": [v2(p) for p in pts]})
		elif f["t"] == "ring":
			doc["Rings"].append({"Name": f["name"], "Kind": "court", "Centre": v2(f["c"]), "R0": round(f["r0"], 2), "R1": round(f["r1"], 2)})
	mounds = fit_mounds(fl, gd)
	for k, t in enumerate(gd.terraces):
		n = max(16, int(t["r"] * 2.4))
		ro = t["r"] + 0.5  # the retaining wall's outer face
		tr = {"Name": "Terrace%d" % (k + 1), "Points": [v2((t["x"] + ro * math.cos(j / n * math.tau), t["z"] + ro * math.sin(j / n * math.tau))) for j in range(n)],
			"Top": round(t["top"], 2), "Steps": []}
		st, why = terrace_steps(fl, t, gd, mounds)
		if st is None and why.startswith("no direction fits (a mound"):
			# hemmed in by mounds only: the flight goes its best way and the mounds it crosses shrink back from it
			st, why = terrace_steps(fl, t, gd, mounds, over_mounds=True)
			if st:
				st["Note"] = clear_mounds_for(mounds, st)
		if st:
			tr["Steps"].append(st)
		else:
			doc.setdefault("NoSteps", {})[tr["Name"]] = why
		doc["Terraces"].append(tr)
	doc["Mounds"] = [m for m in mounds if m["Radius"] >= 4.0]
	br = next(r for r in POND_REC if r["kind"] == "bridge")
	du = br["face"]
	c = fl.pond_c
	half = br["length"] / 2
	doc["Pond"] = {"Centre": v2(c), "Radius": round(math.sqrt(POND["a"] * POND["b"]), 2), "Depth": 1.7, "WaterY": round(TOP - 0.35, 2),
		"Axes": [POND["b"], POND["a"]], "Along": [round(du[0], 4), round(du[1], 4)],
		"Bridge": {"From": v2((c[0] - du[0] * half, c[1] - du[1] * half)), "To": v2((c[0] + du[0] * half, c[1] + du[1] * half)), "Width": 5.0}}
	doc["Ground"] = {"Grass": list(GRASS_PAL[world]), "Hill": list(HILL_PAL[world])}
	# Paving: HubPieceAssets keys (the floor row of this world) and the part whose Texture each kind takes; Images: the ids
	floor = "HubFloor" if world == 1 else "HubFloor_W2"
	doc["Paving"] = {k: floor for k in ("main", "garden", "plaza", "band", "court")}
	doc["PavingPart"] = {"main": "Paving", "garden": "Paving", "plaza": "Paving", "band": "Bands", "court": "Paving"}
	doc["PavingTint"] = {"garden": "#D9D2CB"}  # the draft's flagstone: the tile, greyer (no new texture to upload)
	ids = ledger_images(world)
	img = {"Paving": ids.get("floor_tile_w%d" % world, 0), "Bands": ids.get("floor_band_w%d" % world, 0)}
	doc["Images"] = {k: img[v] for k, v in doc["PavingPart"].items()}
	doc["Clearance"] = clear  # per feature (unclipped): min studs to a road's wall face (either world), to the rim
	doc["PartsTrisEstimate"] = parts_estimate(doc)
	path = os.path.join(out, "remodel_w%d.json" % world)
	with open(path, "w") as f:
		json.dump(doc, f, indent="\t")
		f.write("\n")
	print("REMODEL", path, {k: len(doc[k]) for k in ("Paths", "Plazas", "Polys", "Rings", "Terraces", "Mounds")}, "parts tris ~", doc["PartsTrisEstimate"], flush=True)
	return doc


def _hull(pts):
	return dsh._hull(pts) if hasattr(dsh, "_hull") else pts


def yaw_of(face):
	"""Degrees about +Y (CFrame.Angles(0, rad(Yaw), 0)) that turn a piece whose front faces -Z to face the (x, z) direction."""
	return round(math.degrees(math.atan2(-face[0], -face[1])), 1)


def _footprint(boxes, x, z, yaw, sc):
	c, s_ = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
	pts = []
	for size, cen in boxes:
		for ax in (-0.5, 0.5):
			for az in (-0.5, 0.5):
				lx, lz = (cen[0] + ax * size[0]) * sc, (cen[2] + az * size[2]) * sc
				pts.append((x + lx * c + lz * s_, z - lx * s_ + lz * c))
	return pts


def _hash01(*vals):
	import hashlib

	h = hashlib.sha1(repr(tuple(round(v, 2) if isinstance(v, float) else v for v in vals)).encode()).hexdigest()
	return int(h[:8], 16) / 0xFFFFFFFF


def budget_key(k):
	return any(p in k for p in DRESS_KEYS)


def trim_to_budget(rows, man, fl):
	"""The copies kept under DRESS_BUDGET (filled to DRESS_AIM). Always: the carpet lanterns, the ridge torii, the benches and the
	terraces' own trees (a terrace's landmark). Then per group, nearest the paving first (a hash breaks ties so no side is
	favoured), never two of a group closer than SPACING, each up to its QUOTA, in this order: plateau trees, outer-hillside
	(Ring) trees, bushes (detailed bushes off the path edges become SakuraBushFar first), flower beds, rocks, path lanterns; what
	is left to DRESS_AIM goes to more trees, Ring trees and bushes. Pieces outside the budget (railing, waterfalls, pond) are all
	kept. Returns (rows, allocation)."""
	tri = lambda r: man[r["Key"]]["Tris"]  # noqa: E731
	for r in rows:  # bushes away from the path edges: the cheap far bush (owner D3)
		if r["Key"] in ("SakuraBushA", "SakuraBushB", "SakuraBushC") and (r["_tag"] not in ("Edge", "Path", "Plaza", "Spawn") or fl.at(fl.pave, r["Pos"][0], r["Pos"][2]) > 4.0):
			r["Key"] = "SakuraBushFar"

	def group(r):
		k = r["Key"]
		if not budget_key(k):
			return "outside"
		if r["_tag"] in ("Carpet", "Island") or k in ("RidgeTorii", "HubBench") or (r["_tag"] == "Terrace" and k.startswith("SakuraTree")):
			return "fixed"
		if "Lantern" in k:
			return "lanterns"
		if k == "FlowerBed":
			return "beds"
		if k.startswith("RockSet"):
			return "rocks"
		if k.startswith("SakuraBush"):
			return "bushes"
		return "ring" if r["_tag"] == "Ring" else "trees"

	def rank(r):
		x, z = r["Pos"][0], r["Pos"][2]
		d = max(0.0, fl.at(fl.pave, x, z)) if fl.at(fl.u, x, z) < 0 else 40.0 + math.hypot(x, z) / 10
		return d + 3.0 * _hash01(r["Key"], x, z)

	by = {}
	for r in rows:
		by.setdefault(group(r), []).append(r)
	keep = list(by.get("outside", [])) + list(by.get("fixed", []))
	used = sum(tri(r) for r in by.get("fixed", []))
	alloc = {"Budget": DRESS_BUDGET, "Fixed": used}

	placed_pts = {}

	def take(g, cap, every=1):
		nonlocal used
		got, spent = [], 0
		pts = placed_pts.setdefault(g, [])
		cand = sorted(by.get(g, []), key=rank)
		if every > 1:  # path lanterns alternate sides: every other one
			cand = [r for i, r in enumerate(cand) if i % every == 0 or r["_tag"] not in ("Path",)]
		for r in cand:
			x, z = r["Pos"][0], r["Pos"][2]
			if spent + tri(r) > cap or used + tri(r) > min(DRESS_BUDGET, DRESS_AIM):
				continue
			if any((x - a) ** 2 + (z - b) ** 2 < SPACING[g] ** 2 for a, b in pts):
				continue
			got.append(r)
			pts.append((x, z))
			spent += tri(r)
			used += tri(r)
		alloc[g.capitalize()] = spent
		return got

	# trees first (the plateau, then the outer hillside), then bushes, beds and rocks near the paths, then the lanterns;
	# whatever is left (to DRESS_AIM) goes to more plateau trees and bushes
	keep += take("trees", QUOTA["trees"])
	keep += take("ring", QUOTA["ring"])
	keep += take("bushes", QUOTA["bushes"])
	keep += take("beds", QUOTA["beds"])
	keep += take("rocks", QUOTA["rocks"])
	keep += take("lanterns", QUOTA["lanterns"])
	taken = {id(r) for r in keep}
	for g in ("trees", "ring", "bushes"):
		by[g] = [r for r in by.get(g, []) if id(r) not in taken]
		spent = alloc.get(g.capitalize(), 0)
		keep += take(g, max(0, DRESS_AIM - used))
		alloc[g.capitalize()] += spent
	alloc["Rule"] = trim_to_budget.__doc__.split("Returns")[0].strip().replace("\n\t", " ").replace("\n", " ")
	alloc["Quota"] = dict(QUOTA)
	alloc["Spacing"] = dict(SPACING)
	return keep, alloc


def export_dressing3(world, out, remodel):
	fl, gd, dr, both = STATE["fl"], STATE["gd"], STATE["dr"], STATE["both"]
	man = {}
	for s in ("dressing", "dressing3"):
		man.update(json.load(open(KIT_MANIFEST.format(s, world)))["Pieces"])
	ls = json.load(open(LANE_STAIRS))
	lane = np.array(ls["LanePath"], float)
	lane_a, lane_b = lane, np.roll(lane, -1, 0)
	lane_half = ls["LaneWidth"] / 2
	stairs = [[tuple(q) for q in b] for b in ls["StairBoxes"]]  # the game's Stair parts (Boss and World Portal terraces, court)
	tsteps = []  # the new terraces' steps (Server/HubPaths' Stair parts)
	for tr in remodel["Terraces"]:
		for st in tr["Steps"]:
			a, b = np.array(st["From"]), np.array(st["To"])
			d = (b - a) / max(np.linalg.norm(b - a), 1e-6)
			nrm = np.array((-d[1], d[0])) * st["Width"] / 2
			tsteps.append([tuple(a - nrm), tuple(a + nrm), tuple(b + nrm), tuple(b - nrm)])
	carpet = [tf(27, -7), tf(27, 7), tf(94, 7), tf(94, -7)]
	portal_poly = dsh.piece_poly(dsh.PIECE["world"])

	def lane_gap(poly):
		q = []
		for i in range(len(poly)):
			a, b = poly[i - 1], poly[i]
			n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 0.5))
			q += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(n)]
		q = np.array(q)
		ab = lane_b - lane_a
		t = np.clip((((q[:, None, :] - lane_a[None]) * ab[None]).sum(2)) / np.maximum((ab**2).sum(1), 1e-9)[None], 0, 1)
		d = np.hypot(*(q[:, None, :] - lane_a[None] - t[..., None] * ab[None]).transpose(2, 0, 1)).min()
		if any(dsh._inside(tuple(v), poly) for v in lane):
			return -1.0
		return float(d) - lane_half

	def check(key, x, z, yaw, sc, group):
		boxes = [(pt["Size"], pt["Center"]) for pt in man[key]["Parts"].values()]
		boxes += [(sz, [-c[0], c[1], -c[2]]) for sz, c in boxes]  # the glTF import's 180-degree turn (PlazaDressing IMPORT_TURN)
		poly = _hull(_footprint(boxes, x, z, yaw, max(sc, 1.0)))
		d = float(both.dist(poly).min())
		if d < CLEAR:
			return "%.1f from a road" % d
		if group != "Railing":
			g = lane_gap(poly)
			if g < 0.5:
				return "on the runner lane (%.1f)" % g
		if dsh.poly_gap(poly, carpet) < 0.5:
			return "on the carpet"
		for st in stairs:
			if dsh.poly_gap(poly, st) < 0.5:
				return "on a stair"
		for st in tsteps:  # Server/HubPaths names them "Stair" too, and hub_dressing keeps every part box off them
			if dsh.poly_gap(poly, st) < 0.5:
				return "on a terrace's steps"
		if group in ("Railing", "Cliff") and dsh.poly_gap(poly, portal_poly) < 0.5:
			return "on the World Portal terrace"
		if key.startswith(("SakuraTree", "SakuraBush")) and math.hypot(x - COURT_C[0], z - COURT_C[1]) < COURT_R + 0.5:
			return "within r 66 of the court centre"
		if not any(m in key for m in MAY_PAVE) and paved_gap(x, z) < KERB["Width"] + 0.4:
			return "foot on the paving or a kerb"
		return None

	terr = [(t["x"], t["z"], t["r"]) for t in gd.terraces]

	def paved_gap(x, z):
		"""Studs from (x, z) to the exported paving (paths, plazas, polys, rings); negative inside."""
		m = 1e9
		for q in remodel["Paths"]:
			for a, b in zip(q["Points"], q["Points"][1:]):
				m = min(m, dsh._seg_dist((x, z), a, b) - q["Width"] / 2)
		for q in remodel["Plazas"]:
			m = min(m, math.hypot(x - q["Centre"][0], z - q["Centre"][1]) - q["Radius"])
		for q in remodel["Polys"]:
			P = [tuple(p) for p in q["Points"]]
			g = min(dsh._seg_dist((x, z), P[i - 1], P[i]) for i in range(len(P)))
			m = min(m, -g if dsh._inside((x, z), P) else g)
		for q in remodel["Rings"]:
			d = math.hypot(x - q["Centre"][0], z - q["Centre"][1])
			m = min(m, max(q["R0"] - d, d - q["R1"]))
		return m

	def on_terrace(x, z):
		return any(math.hypot(x - a, z - b) < r for a, b, r in terr)

	rows, dropped = [], []
	mounds = remodel["Mounds"]
	for rec in dr.rec:
		n = rec["key"]
		sc = rec["scale"]
		if rec["tag"] == "Island":  # SpawnArea builds the BlossomIslands' own tree (HubLayout.IslandTree); the spawn plaza's paving surrounds them
			dropped.append({"Key": n, "Pos": [round(rec["x"], 2), round(rec["y"], 2), round(rec["z"], 2)], "Why": "the island's own tree (SpawnArea)"})
			continue
		if n in EXTRA_KEY:
			m = EXTRA_KEY[n]
			if m is None:
				dropped.append({"Key": n, "Pos": [round(rec["x"], 2), round(rec["y"], 2), round(rec["z"], 2)], "Why": "not exported (the terrain's colour carries it)"})
				continue
			n, sc = m[0], round(sc * m[1], 2)
		x, z, y = rec["x"], rec["z"], rec["y"]
		inside = fl.at(fl.u, x, z) < 0
		if inside and rec["tag"] not in ("Carpet", "Island", "Terrace") and not on_terrace(x, z):
			# the ground the game builds: the paving at the floor top, else the grass with the fitted mounds
			new = TOP if fl.at(fl.pave, x, z) < 0.7 else TOP + mound_height(mounds, x, z)
			y = y - fl.at(gd.h, x, z) + new
		grp = GROUP.get(rec["tag"], "Garden")
		if rec["tag"] == "Island":
			grp = "BlossomIslandL" if bearing(x, z)[0] < 0 else "BlossomIslandR"
		rows.append({"Key": n, "Pos": [round(x, 2), round(y, 2), round(z, 2)], "Yaw": yaw_of(rec["face"]), "Scale": round(sc, 2), "Group": grp, "_tag": rec["tag"]})
	for rec in POND_REC:
		n = POND_KEY[rec["kind"]]
		sc = rec["scale"]
		if rec["kind"] == "rim":
			sc = round(0.38 * sc, 2)  # RockSetA is 4.2 across: about the draft's rim stones
		rows.append({"Key": n, "Pos": [round(rec["x"], 2), round(rec["y"], 2), round(rec["z"], 2)], "Yaw": yaw_of(rec["face"]), "Scale": sc, "Group": "Pond", "_tag": "Pond"})
	# draft 2's railing and waterfalls, which draft 3 keeps
	old = json.load(open(OLD_DRESSING.format(world)))
	for r in old["Instances"]:
		if r["Group"] in ("Railing", "Cliff"):
			rows.append(dict(r, _tag=r["Group"]))
	# the checks (as draft 2's export): drop what fails
	kept = []
	for r in rows:
		why = check(r["Key"], r["Pos"][0], r["Pos"][2], r["Yaw"], r["Scale"], r["Group"])
		if why:
			dropped.append({"Key": r["Key"], "Pos": r["Pos"], "Why": why})
		else:
			kept.append(r)
	before = {}
	for r in kept:
		before[r["Key"]] = before.get(r["Key"], 0) + 1
	final, alloc = trim_to_budget(kept, man, fl)
	for r in final:
		r.pop("_tag", None)
	counts, tris = {}, {}
	for r in final:
		counts[r["Key"]] = counts.get(r["Key"], 0) + 1
	for k, c in counts.items():
		tris[k] = c * man[k]["Tris"]
	doc = {
		"World": world, "Portal": "A",
		"Source": "tools/blender/plaza/remodel_sakura_hub.py --export --portal A (generated; do not edit)",
		"Frame": "Pos = the piece's foot (bottom centre) in world studs (x, y up, z), the spawn at (0, 0); Yaw = degrees about +Y, CFrame.Angles(0, math.rad(Yaw), 0), "
			"turning a piece whose front faces -Z (the kit frame) to its facing; Scale = uniform. Keys = HubPieceAssets / export_manifest_w<n>.json "
			"(dressing, dressing3). Inside the rim y is the ground HubRemodel builds (paving at FloorTop, grass plus the fitted Mounds, terrace tops).",
		"Counts": dict(sorted(counts.items())), "Tris": dict(sorted(tris.items())), "TotalTris": sum(tris.values()),
		"Budget": dict(alloc, Before=dict(sorted(before.items())), BeforeNewTris=sum(n * man[k]["Tris"] for k, n in before.items() if budget_key(k)),
			NewTris=sum(c * man[k]["Tris"] for k, c in counts.items() if budget_key(k))),
		"Instances": final, "Dropped": dropped,
		"Checks": "every copy's kit part boxes at Pos / Yaw / Scale (both import turns): 2+ from every road (both worlds), 0.5+ off the game's runner lane (HubLayout.LanePath with candidate A's positions, 1.2 wide; railing exempt), the carpet and every Stair box (lane_stairs.json plus the terraces' steps); the railing and waterfalls also off the World Portal terrace",
	}
	path = os.path.join(out, "dressing_w%d.json" % world)
	with open(path, "w") as f:
		json.dump(doc, f, indent="\t")
		f.write("\n")
	print("DRESSING3", world, len(final), "copies", doc["TotalTris"], "tris; new dressing", doc["Budget"]["NewTris"], "of", DRESS_BUDGET, "(before", doc["Budget"]["BeforeNewTris"], ") dropped", len(dropped), flush=True)
	return doc


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	world = int(argv[argv.index("--world") + 1]) if "--world" in argv else 1
	portal = argv[argv.index("--portal") + 1] if "--portal" in argv else "A"
	out = os.path.abspath(argv[argv.index("--out") + 1] if "--out" in argv else os.path.join(ROOT, "assets", "hub_draft3"))
	fast = "--fast" in argv
	which = argv[argv.index("--shots") + 1].split(",") if "--shots" in argv else ["join", "overview", "refview", "walk_stalls", "walk_altar", "track_a", "track_b", "top", "before_after"]
	os.makedirs(out, exist_ok=True)
	notes = []
	orig = {k: tuple(v["pos"]) for k, v in dsh.PIECE.items()}
	if "--export" in argv:  # the game's inputs only (candidate A): no measurements, renders or report
		build(world, portal, True, notes)
		doc = export_remodel(world, portal, out)
		export_dressing3(world, out, doc)
		return
	scene, cam, col, cols, fl, gd, plateau, terrain, both, roads1, roads2, info, feats = build(world, portal, fast, notes)
	import bpy

	bpy.context.view_layer.update()
	rep = {"candidate": portal, "info": info}
	rep["portal"] = candidate_numbers(portal, fl, both, roads1, roads2, plateau, cols)
	rep["nudges"] = {k: {"from": [round(c, 1) for c in orig[k]], "to": [round(c, 1) for c in dsh.PIECE[k]["pos"]], "why": why} for k, (_a, _d, why) in NUDGES[portal].items()}
	rep["join_view"] = dsh.visibility(scene, cam, *dsh.join_cam())
	wp = rep["join_view"]["World Portal"]
	if wp["mesh_vertices_in_frame_pct"] >= 100.0 and wp["seen_pct"] >= 90:
		rep["portal_join"] = "whole in the join view"
	elif wp["mesh_vertices_in_frame_pct"] == 0.0:
		rep["portal_join"] = "out of the join view (not in view)"
	else:
		rep["portal_join"] = "PARTLY in the join view (rule: whole if in view)"
	sl, mx = ground_slope(gd)
	rep["ground"] = {"max_slope": sl, "mound_max": mx}
	ov = []
	keys = [p["key"] for p in dsh.PIECES if p["key"] not in ("carpet",)]
	for i, a in enumerate(keys):
		for b_ in keys[i + 1 :]:
			if {a, b_} <= {"race", "pad"}:
				continue
			g_ = gap_robust(dsh.piece_poly(dsh.PIECE[a]), dsh.piece_poly(dsh.PIECE[b_]), 2.0)
			if g_ < 3.0:
				ov.append([a, b_, round(g_, 1)])
	rep["layout_close_pairs"] = ov
	rep["clearance"] = clearance(cols, roads1, roads2)
	rep["tris"] = tri_report(col, cols)
	probs = list(notes)
	for k, v in rep["clearance"].items():
		if min(v["w1"], v["w2"]) < CLEAR:
			probs.append(f"{k} geometry {min(v['w1'], v['w2'])} studs from a road (rule 2)")
	if min(rep["portal"]["road_w1"], rep["portal"]["road_w2"]) < CLEAR:
		probs.append("World Portal within 2 studs of a road")
	if "PARTLY" in rep["portal_join"]:
		probs.append("World Portal partly in the join view")
	rs = rep["join_view"]["Race Start gate"]
	if rs["mesh_vertices_in_frame_pct"] < 100.0:
		probs.append(f"Race Start not whole in the join view ({rs['mesh_vertices_in_frame_pct']}%)")
	ng = rep["portal"]["neighbour_gap"]
	if not (8 <= ng <= 15):
		probs.append(f"gap to the neighbour {ng} (aim 8-15)")
	if world == 1:
		tvs = dsh.track_views(roads1)
		rep["track_views"] = []
		for v in (tvs[5], tvs[7]):
			rep["track_views"].append({"at": v["at"], "slopes": dsh.visible_slopes(scene, terrain, v["eye"])})
	rep["problems"] = probs
	print("CANDIDATE", json.dumps(rep["portal"]), rep["portal_join"], flush=True)
	print("JOIN", json.dumps(rep["join_view"]), flush=True)
	print("TRIS", json.dumps({k: v for k, v in rep["tris"].items() if k != "draft2_kept"}), flush=True)
	print("CLEAR", json.dumps(rep["clearance"]), flush=True)
	print("PROBLEMS", probs, flush=True)
	pre = f"w{world}_{portal}_"
	shots(out, pre, scene, cam, col, world, portal, roads1, info["gates"], which)
	rep["shots"] = sorted(f for f in os.listdir(out) if f.startswith(pre) and f.endswith(".jpg"))
	path = os.path.join(out, f"report_w{world}.json")
	allr = json.load(open(path)) if os.path.exists(path) else {"world": world, "candidates": {}}
	allr["candidates"][portal] = rep
	json.dump(allr, open(path, "w"), indent="\t")
	write_md(out)


if __name__ == "__main__":
	main()
