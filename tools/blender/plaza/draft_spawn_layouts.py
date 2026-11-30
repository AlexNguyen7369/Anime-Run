"""Spawn (plaza) layout drafts, goal blender-redo / br-spawn (owner 2026-11-29): the current plaza to scale as layout 0 and
alternatives beside it, every one with the player spawning facing Race Start, a place for the Saitamo exclusive pedestal
and slots for later game-pass pedestals. Drafts only: nothing here is read by the game, exported or uploaded.

Pieces are the real ones: build_plaza.py (terrace, torii, path, sakura, sky loop, pedestal), draft_gate.py B (world gate),
draft_boss_gate.py (boss gate A), draft_altar.py B (great lotus), draft_markets.py B (stalls, Index, Sensei dais). Each is
built by its own script and only its matrix is changed here. Positions are plaza (x, z) studs with the spawn at (0, 0), as
in WORLD_REDESIGN_SPEC 4 (SpawnArea hub-local = (x + 118, z - 80)).

Per layout, into assets/spawn_draft/: <id>_plan.jpg (top-down, labelled), <id>_join.jpg (the join camera), <id>_pedestals.jpg,
<id>_back.jpg (from Race Start back to the spawn), <id>_arrival.jpg (Client/ArrivalFlow's last reveal frame),
<id>_join_all_sold.jpg (the join camera with every slot filled), and report.json (coordinates, turns, distances, visibility, clearances).

Headless: blender -b --factory-startup -P tools/blender/plaza/draft_spawn_layouts.py -- [ids...] [--fast] [--check]
  ids: L0 L1 ... (default all); --fast: 640x360, 8 samples; --check: report only, no renders.
  With every layout rendered it also writes compare_<shot>.jpg, the six layouts side by side.
"""

import json
import math
import os
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "world2"))
sys.dont_write_bytecode = True

import build_plaza as bp  # noqa: E402
import build_track  # noqa: E402  (bloom)
import draft_boss_gate as db  # noqa: E402  (imports draft_gate, draft_altar, draft_markets and keeps their palettes apart)
import plaza_w2 as pw  # noqa: E402  (reset only)

dg, da, dm = db.dg, db.da, db.dm
OUT = os.path.join(bp.ROOT, "assets", "spawn_draft")
TOP, SPAWN_TOP = bp.TOP, bp.SPAWN_TOP
AX, PERP = bp.AXIS, bp.PERP  # unit (x, z): spawn to Race Start, and the summon-wing side of the path
GATE_BEARING = math.degrees(math.atan2(AX[1], AX[0]))
FLOOR = {"W": -94.0, "E": 131.6, "N": 132.0, "S": -119.0}  # SpawnArea.FLOOR_REACH (WORLD_REDESIGN_SPEC 4 "Plaza size")
PIT = (68.0, 92.0, 110.0)  # x0, x1, z0 of the open ground round the Great Sakura's trunk
# The join camera: Roblox's default third person, 12.5 studs behind the avatar and 5 above its root (root = terrace top + 3),
# looking through the head, vertical field of view 70.
JOIN_BACK, JOIN_UP, HEAD = 12.5, 5.0, 4.5
PED_STEP = bp.TERRACE[1][1]  # the terrace's middle step, y 2.6


def along(t, off=0.0):
	return (AX[0] * t + PERP[0] * off, AX[1] * t + PERP[1] * off)


def polar(bearing, r):
	a = math.radians(bearing)
	return (round(r * math.cos(a), 2), round(r * math.sin(a), 2))


def off_axis(bearing_offset, r):
	"""A point r studs from the spawn, bearing_offset degrees to the player's right of Race Start (negative: left)."""
	return polar(GATE_BEARING + bearing_offset, r)


# ---------------------------------------------------------------------------------------------------------------------------
# Layouts. Keys every layout has: the landmark spots (x, z); `ped`: the pedestal row, first the Saitamo slot, then the empty
# ones in the order they would be filled, each (x, z, floor y); `moves`: what differs from layout 0.
# ---------------------------------------------------------------------------------------------------------------------------
BASE = {
	"pad": bp.PAD,  # Race Start: torii and StartPad
	"sensei": bp.SENSEI,
	"team": (-35.0, 76.4),
	"boss": (2.46, 93.30),  # Shared/BossGateConfig.POS (S4 moved 1.5 toward the spawn)
	"altar": bp.SIDEKICK_ALTAR,
	"best": bp.BEST_ROLL,
	"index": bp.INDEX,
	"world": (76.0, -96.0),
	"market": bp.MARKET_STALL,
	"potions": bp.POTIONS,
	"shop": bp.SHOP,
	"sakura": bp.GREAT_SAKURA,
	"posts": (19, 75, 200, 250, 322),
	"terrace": "steps",
	"paving": [],
	"ped_face": "spawn",
}


def layout(**kw):
	L = dict(BASE)
	L.update(kw)
	return L


LAYOUTS = {
	"L0": layout(
		name="Baseline (today's plaza)",
		idea="The plaza as built and approved (WORLD_REDESIGN_SPEC 4 and 4.2). One pedestal, the Saitamo one, on the terrace's middle step; no place planned for more.",
		ped=[(-16.5, 4.4, PED_STEP)],
		ped_shot=((-2, -12, 9.5), (15.1, -8.0, 8.5)),  # eye and look as (studs along the path, studs to the left of it, height)
	),
	"L1": layout(
		name="Terrace Crown",
		idea="Nothing moves. The terrace's middle step becomes a crown of plinths: the Saitamo pedestal keeps its approved spot, a second mirrors it across the way down to the path, and two more stand at the sides of the step, toward the wings.",
		ped=[(-16.5, 4.4, PED_STEP)] + [off_axis(a, 17.05) + (PED_STEP,) for a in (-28, 100, -100)],
		ped_shot=((6, 34, 12.0), (12, -4, 5.0)),  # eye and look as (studs along the path, studs to the left of it, height)
	),
	"L2": layout(
		name="Gate Row and Honour Avenue",
		idea="One landmark moves: the World Portal comes round to the north edge, beside the Boss Gate, so all three ways out stand in a row ahead and to the right. The pedestals line the path as an avenue of honour between the terrace and Race Start.",
		world=(-40.0, 110.0),
		ped=[along(t, o) + (TOP,) for t, o in ((40, -17), (40, 17), (52, -17), (52, 17), (74, -17), (74, 17))],
		ped_face="path",
		ped_shot=((20, 8, 12.0), (62, -6, 5.0)),  # eye and look as (studs along the path, studs to the left of it, height)
	),
	"L3": layout(
		name="Three Gates Fan",
		idea="Adventure ahead, services behind. The World Portal takes the Shop's place on the right and the Boss Gate comes 5 degrees toward the path, so Race Start stands in the middle of a fan of three gates, all inside the join frame. The Shop joins the other stalls behind the spawn. The pedestals stand on an arc of radius 44 inside the fan, under the sky loop.",
		world=off_axis(38, 76),
		boss=off_axis(-43, 96),
		shop=polar(305, 84),
		ped=[off_axis(a, 44) + (TOP,) for a in (18, -18, 32, -32, 58, -58)],
		ped_shot=((8, 0, 14.0), (46, 0, 3.0)),  # eye and look as (studs along the path, studs to the left of it, height)
	),
	"L4": layout(
		name="Crossroads",
		idea="A paved cross street meets the path 56 studs out from the spawn: right to the World Portal, which takes the Shop's place, left to the Boss Gate, which stays where it is, ahead to Race Start. The four corners of the crossing carry the pedestals, so every runner walks between them.",
		world=along(54, -49),
		shop=polar(305, 84),
		ped=[along(43.5, 15.5) + (TOP,), along(43.5, -15.5) + (TOP,), along(68.5, 15.5) + (TOP,), along(68.5, -15.5) + (TOP,)],
		ped_face="path",
		paving=[(along(56, 0), "world", 10.0), (along(56, 0), "boss", 10.0), ("disc", along(56, 0), 10.0)],
		ped_shot=((22, -8, 12.0), (58, 6, 4.0)),  # eye and look as (studs along the path, studs to the left of it, height)
	),
	"L5": layout(
		name="Balcony Prow",
		idea="The terrace grows a raised prow toward Race Start: a deck at the spawn's own height with a balustrade, ending in broad stairs down to the path. The pedestals stand on four bastions of the right-hand balustrade, above the plaza and out of the walkway; the left side stays open to the gates. The World Portal stands on the north edge as in L2.",
		world=(-40.0, 110.0),
		terrace="prow",
		ped=[along(t, -15.5) + (SPAWN_TOP,) for t in (18, 28, 38, 48)],
		ped_face="path",
		ped_shot=((2, 9, 11.5), (34, -12, 6.0)),  # eye and look as (studs along the path, studs to the left of it, height)
	),
}
PROW = {"t0": 13.5, "t1": 48.0, "half": 12.0, "stair": 8.0, "steps": 4, "bastions": (18, 28, 38, 48)}  # bastions on the right-hand side only  # the deck of layout L5, along the path axis


# ---------------------------------------------------------------------------------------------------------------------------
# Footprints and measures
# ---------------------------------------------------------------------------------------------------------------------------
SIZES = {  # width x depth at the floor, studs (PlazaPieceAssets / PlazaAssets part sizes; discs as their square)
	"pad": (31.0, 5.4), "world": (35.6, 29.6), "boss": (35.3, 29.6), "altar": (66.2, 43.2), "shop": (21.2, 12.7), "potions": (25.5, 16.3),
	"market": (33.5, 12.0), "index": (27.5, 9.7), "sensei": (7.7, 7.7), "best": (18.0, 18.0), "team": (12.0, 12.0), "sakura": (7.0, 7.0),
}
NAMES = {
	"pad": "Race Start", "world": "World Portal", "boss": "Boss Gate", "altar": "Summon altar", "team": "Team altar", "best": "Best Roll",
	"market": "Market", "shop": "Shop", "potions": "Potions", "index": "Index", "sensei": "Sensei", "sakura": "Great Sakura",
}
ORDER = ("pad", "world", "boss", "market", "sensei", "sakura", "altar", "team", "best", "shop", "potions", "index")


def face_of(L, key):
	x, z = L[key]
	if key == "sensei":
		return bp.SENSEI_FACE
	if key == "pad":
		return (-AX[0], -AX[1])
	if key == "sakura":
		return (0.0, 1.0)
	return bp.to_spawn(x, z)


def ped_face(L, x, z):
	if L["ped_face"] == "spawn":
		return bp.to_spawn(x, z)
	side = x * PERP[0] + z * PERP[1]  # which side of the path
	s = -1 if side > 0 else 1
	# "path": turned to the path and a little toward the walker coming from the spawn
	v = Vector((PERP[0] * s - AX[0] * 0.55, PERP[1] * s - AX[1] * 0.55)).normalized()
	return (v.x, v.y)


def rect(c, face, w, d):
	f = Vector(face).normalized()
	r = Vector((f.y, -f.x))
	c = Vector(c)
	return [c + r * (sx * w / 2) + f * (sy * d / 2) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]


def disc(c, r, n=12):
	return [Vector((c[0] + r * math.cos(k / n * math.tau), c[1] + r * math.sin(k / n * math.tau))) for k in range(n)]


def seg_dist(p, a, b):
	ab = b - a
	t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
	return (p - (a + ab * t)).length


def inside(p, poly):
	sign = 0
	for i in range(len(poly)):
		a, b = poly[i], poly[(i + 1) % len(poly)]
		c = (b - a).x * (p - a).y - (b - a).y * (p - a).x
		if abs(c) < 1e-9:
			continue
		if sign == 0:
			sign = 1 if c > 0 else -1
		elif (c > 0) != (sign > 0):
			return False
	return True


def gap(A, B):
	"""Studs between two convex footprints; negative when they overlap."""
	if any(inside(p, B) for p in A) or any(inside(p, A) for p in B):
		return -1.0
	best = 1e9
	for P, Q in ((A, B), (B, A)):
		for p in P:
			for i in range(len(Q)):
				best = min(best, seg_dist(p, Q[i], Q[(i + 1) % len(Q)]))
	return best


def footprints(L):
	out = {}
	for key in ORDER:
		out[NAMES[key]] = rect(L[key], face_of(L, key), *SIZES[key])
	out["Start pad"] = rect(L["pad"], face_of(L, "pad"), 16, 16)
	out["Terrace"] = disc((0, 0), bp.TERRACE[0][0], 24)
	for deg in L["posts"]:
		out[f"Loop post {deg}"] = disc(polar(deg, 62), 1.7, 8)
	for s in (-1, 1):
		out[f"Loop arch post {'L' if s > 0 else 'R'}"] = disc(along(62, s * 10.5), 1.7, 8)
	for i, (x, z, _) in enumerate(L["ped"]):
		out[f"Pedestal {i + 1}"] = disc((x, z), 3.8, 8)
	return out


def streets(L):
	"""The extra paving as (a, b, width) or ("disc", centre, radius); an end named by a landmark key stops at its front."""
	out = []
	for p in L["paving"]:
		if p[0] == "disc":
			out.append(p)
			continue
		a, b = Vector(p[0]), p[1]
		if isinstance(b, str):
			g = Vector(L[b])
			b = g + (a - g).normalized() * (SIZES[b][1] / 2 + 1.0)
		out.append((a, Vector(b), p[2]))
	return out


def walkways(L):
	w = {"Main path": rect(along((27 + bp.AXIS_LEN - 7) / 2), AX, 14.4, bp.AXIS_LEN - 34)}
	for i, p in enumerate(streets(L)):
		if p[0] != "disc":
			a, b, width = Vector(p[0]), Vector(p[1]), p[2]
			w[f"Paving {i + 1}"] = rect((a + b) / 2, (b - a).normalized(), width, (b - a).length)
	return w


def turn(x, z):
	"""Degrees the player turns from the spawn facing to look at (x, z): positive to the right."""
	d = (math.degrees(math.atan2(z, x)) - GATE_BEARING + 180) % 360 - 180
	return d


def measure(L):
	rows = []
	for key in ORDER:
		x, z = L[key]
		rows.append({"key": key, "name": NAMES[key], "x": round(x, 1), "z": round(z, 1), "dist": round(math.hypot(x, z), 1), "turn": round(turn(x, z), 1), "moved": tuple(L[key]) != tuple(BASE[key])})
	peds = []
	for i, (x, z, y) in enumerate(L["ped"]):
		t, off = x * AX[0] + z * AX[1], x * PERP[0] + z * PERP[1]
		peds.append({"slot": i + 1, "x": round(x, 1), "z": round(z, 1), "y": round(y, 1), "dist": round(math.hypot(x, z), 1), "turn": round(turn(x, z), 1), "along_path": round(t, 1), "off_path": round(off, 1), "filled": i == 0})
	fp = footprints(L)
	names = list(fp)
	clear = []
	for i, a in enumerate(names):
		for b in names[i + 1 :]:
			if a.startswith("Loop") and b.startswith("Loop"):
				continue
			if "Terrace" in (a, b) and (a.startswith("Pedestal") or b.startswith("Pedestal")):
				continue  # a pedestal may stand on the terrace
			g = gap(fp[a], fp[b])
			if g < 3.0 and not ({a, b} == {"Race Start", "Start pad"}):
				clear.append({"a": a, "b": b, "gap": round(g, 1)})
	for wn, wp in walkways(L).items():
		for a in names:
			if a in ("Race Start", "Start pad", "Terrace") or a.startswith("Loop arch"):
				continue
			if wn.startswith("Paving") and a in ("World Portal", "Boss Gate"):
				continue  # a street ends at its gate
			if L["terrace"] == "prow" and a.startswith("Pedestal"):
				continue  # on the balustrade, beside the deck
			g = gap(fp[a], wp)
			if g < 2.0:
				clear.append({"a": a, "b": wn, "gap": round(g, 1)})
	edge = []
	for a in names:
		if a in ("Great Sakura", "Race Start", "Start pad"):  # the tree stands past the edge; the torii is where it is
			continue
		m = min(min(p.x - FLOOR["W"], FLOOR["E"] - p.x, p.y - FLOOR["S"], FLOOR["N"] - p.y) for p in fp[a])
		if m < 2.0:
			edge.append({"a": a, "inside_floor_by": round(m, 1)})
	return {"landmarks": rows, "pedestals": peds, "tight": sorted(clear, key=lambda r: r["gap"]), "floor_edge": edge}


# ---------------------------------------------------------------------------------------------------------------------------
# Pieces
# ---------------------------------------------------------------------------------------------------------------------------
def floor():
	m = bp.M("PlazaFloor", bp.place(0, 0, TOP))
	size = 4.0
	x = FLOOR["W"]
	while x < FLOOR["E"]:
		x1 = min(x + size, FLOOR["E"])
		z = FLOOR["S"]
		while z < FLOOR["N"]:
			z1 = min(z + size, FLOOR["N"])
			if not (PIT[0] <= x and x1 <= PIT[1] and z >= PIT[2]):
				m.face([(x, -z1, 0), (x1, -z1, 0), (x1, -z, 0), (x, -z, 0)], bp.rng.choice(("stone", "stone", "stone2", "stone3")))
			z = z1
		x = x1
	return m


def quad(m, pts, y, material):
	q = [tuple(bp.rb(x, y, z)) for x, z in pts]
	n = (Vector(q[1]) - Vector(q[0])).cross(Vector(q[2]) - Vector(q[1]))
	m.face(q if n.z > 0 else q[::-1], material)


def paving(L):
	m = bp.M("N_Paving")
	y = TOP + 0.07
	for p in streets(L):
		if p[0] == "disc":
			c, r = p[1], p[2]
			m.cyl(r, 0.1, tuple(bp.rb(c[0], y - 0.02, c[1])), "pave2", n=24)
			m.cyl(r - 1.5, 0.12, tuple(bp.rb(c[0], y - 0.02, c[1])), "pave", n=24)
			m.cyl(3.0, 0.14, tuple(bp.rb(c[0], y - 0.02, c[1])), "gold", n=8)
			continue
		a, b, width = Vector(p[0]), Vector(p[1]), p[2]
		d = (b - a).normalized()
		r = Vector((d.y, -d.x))
		n = max(1, int((b - a).length / 4))
		for i in range(n):
			p0, p1 = a + d * ((b - a).length * i / n + 0.2), a + d * ((b - a).length * (i + 1) / n - 0.2)
			quad(m, [p0 - r * width / 2, p0 + r * width / 2, p1 + r * width / 2, p1 - r * width / 2], y, "pave" if i % 2 == 0 else "pave2")
			for s in (-1, 1):
				quad(m, [p0 + r * s * width / 2, p0 + r * s * (width / 2 + 1.2), p1 + r * s * (width / 2 + 1.2), p1 + r * s * width / 2], y, "slab")
	return m


def prow():
	"""Layout L5's deck: the terrace top carried toward Race Start, a balustrade, four bastions on its right, stairs down to the path."""
	P = PROW
	m = bp.M("N_Prow", bp.place(0, 0, 0, AX))  # local -Y runs along the path toward Race Start; the deck is symmetric about it
	h = SPAWN_TOP
	ln = P["t1"] - P["t0"]
	m.box((P["half"] * 2, ln, h), (0, -(P["t0"] + ln / 2), h / 2), "stone")
	m.box((P["half"] * 2 - 1.2, ln - 0.6, 0.12), (0, -(P["t0"] + ln / 2), h + 0.02), "pave")
	m.box((6, ln - 0.6, 0.14), (0, -(P["t0"] + ln / 2), h + 0.03), "pave2")
	rise = (h - TOP) / P["steps"]
	run = P["stair"] / P["steps"]
	for i in range(P["steps"]):
		top = h - (i + 1) * rise
		m.box((P["half"] * 2, run, top), (0, -(P["t1"] + (i + 0.5) * run), top / 2), ("stone3", "stone")[i % 2])
	for s in (-1, 1):
		x = s * (P["half"] - 0.4)
		m.box((0.8, ln, 1.3), (x, -(P["t0"] + ln / 2), h + 0.65), "stone2")
		m.box((1.2, ln, 0.3), (x, -(P["t0"] + ln / 2), h + 1.45), "slab")
		m.box((0.3, ln, 0.12), (x - s * 0.5, -(P["t0"] + ln / 2), h + 1.0), "neonb")
		for t in P["bastions"] if s < 0 else ():  # bastions that carry the pedestals (local -X is the player's right)
			m.box((8.4, 8.4, h), (s * 15.5, -t, h / 2), "stone")
			m.box((8.8, 8.8, 0.3), (s * 15.5, -t, h - 0.15), "slab")
		for t in (P["t1"], P["t1"] + P["stair"]):
			bp.lantern_geo(m, s * (P["half"] + 1.6), -t, TOP, 0.8)
	return m


def plinth(x, z, y, face, filled, name):
	"""A pedestal slot. Filled: build_plaza's pedestal with the Mythic glow. Empty: the same plinth, a sleeping glow and a sealed
	lotus bud on a gold collar, so a slot with nothing sold yet reads as a finished ornament."""
	m = bp.pedestal(x, z, y, "myth" if filled else "lampw", face)
	m.name = name
	if not filled:
		m.cyl(1.5, 0.5, (0, 0, 2.6), "gold", n=8, r2=1.1)
		m.cyl(0.35, 1.3, (0, 0, 3.1), "dark", n=6)
		m.blob(1.25, (0, 0, 5.3), "bloom2", squash=1.45, jitter=0.08)
		m.cyl(0.9, 0.5, (0, 0, 4.1), "pine", n=6, r2=1.3)
	return m


STATUE_COLOURS = (("st_red", "st_gold"), ("blue", "paper"), ("green", "black"), ("purple", "gold"), ("teal", "orange"), ("black", "red"))


def statue(name, x, z, y, face, height=bp.LEGEND_H, slot=0):
	"""A plain figure the size of the pedestal's rig (9 studs): a stand-in, not a likeness. Slot 0 is the Saitamo one."""
	m = bp.M(name, bp.place(x, z, y, face))
	s = height / 5.6
	legs, top = STATUE_COLOURS[slot % len(STATUE_COLOURS)]
	for q in (-1, 1):
		m.box((0.95 * s, 1 * s, 2 * s), (q * 0.5 * s, 0, 1 * s), legs)
		m.box((0.9 * s, 0.9 * s, 2 * s), (q * 1.48 * s, 0, 3 * s), top)
	m.box((2 * s, 1.1 * s, 2 * s), (0, 0, 3 * s), top)
	m.box((1.4 * s, 1.4 * s, 1.4 * s), (0, 0, 4.7 * s), "skin")
	m.box((2.4 * s, 0.25 * s, 2.6 * s), (0, 0.7 * s, 2.9 * s), "paper")  # a cape
	for q in (-1, 1):  # eyes, so the front reads
		m.box((0.22 * s, 0.1 * s, 0.3 * s), (q * 0.32 * s, -0.72 * s, 4.85 * s), "ink")
	return m


def moved_loop(posts):
	loop = bp.sky_loop()
	wood = {i for f, fm in zip(loop.f, loop.fm) if loop.mats[fm] in ("verm", "verm2", "black") for i in f}
	for old, new in zip(db.OLD_POSTS, posts):
		c = bp.rb(62 * math.cos(math.radians(old)), 0, 62 * math.sin(math.radians(old)))
		t = Matrix.Rotation(math.radians(old - new), 4, "Z")
		loop.v = [t @ v if i in wood and math.hypot(v.x - c.x, v.y - c.y) < 2.75 else v for i, v in enumerate(loop.v)]
	loop.name = "N_SkyLoop"
	return loop


def build(L, fast, sold=1):
	"""The layout's scene with the first `sold` pedestal slots filled (1: only the Saitamo one, as it would open)."""
	pw.reset({"pal": {}, "glow": {}})
	bp.PAL.update(dg.PAL)
	bp.GLOW.update(dg.COLOURS["violet"])
	bp.GLOW["gswirl"] = ("#9646FF", 2.5)
	bp.PAL.update(db.PAL)
	bp.GLOW.update(db.GLOW)
	bp.PAL.update(st_red="#D8263C", st_gold="#F2C22E", ink="#15131A", hdr="#FFE9A8", hdr2="#FF466E")
	bp.GLOW.update(myth=("#FF466E", 1.6), hdr=("#FFE9A8", 1.2), hdr2=("#FF466E", 1.4))  # the Mythic glow (build_plaza GLOW_OVERRIDE)
	scene = bpy.context.scene
	cam = bp.setup_world(scene)
	scene.render.resolution_x, scene.render.resolution_y = (640, 360) if fast else (1280, 720)
	scene.render.threads_mode, scene.render.threads = "FIXED", 2
	scene.eevee.taa_render_samples = 8 if fast else 20
	build_track.bloom(scene)
	col, ctx = bpy.data.collections.new("Plaza"), bpy.data.collections.new("Context")
	for c in (col, ctx):
		scene.collection.children.link(c)
	bp.context(ctx)
	for n in ("Ctx_Kept", "Sensei_Dais"):
		bpy.data.objects.remove(bpy.data.objects[n])
	bp.rng.seed(7)
	floor().build(col)
	bp.path().build(col)
	sp = bp.showpiece()
	sp.name = "N_Terrace"
	sp.build(col)
	if L["terrace"] == "prow":
		prow().build(col)
	if L["paving"]:
		paving(L).build(col)
	t = bp.hero_torii()
	t.name = "N_Torii"
	t.build(col)
	for i, tt in enumerate((87, 100)):
		for s in (-1, 1):
			bp.stone_lantern(*bp.along(tt, s * 8.6), f"Lantern_{i}_{s}").build(col)
	mx = bp.place(bp.PAD[0], bp.PAD[1], TOP, (-AX[0], -AX[1])) @ Matrix.Translation((0, -0.45, 21.6))
	bp.add_text(col, "RACE START", mx, 2.4, "gold", "Sign_RaceStart")
	p = bp.M("N_StartPad")
	p.box((16, 16, 0.4), tuple(bp.rb(bp.PAD[0], TOP + 0.2, bp.PAD[1])), "pad")
	p.build(col)
	bp.sakura(*L["sakura"], 20, 44, "N_GreatSakura").build(col)
	moved_loop(L["posts"]).build(col)
	# world gate B, locked (World 1), and boss gate A, closed
	w = dg.gate("B", True)
	w.name, w.matrix = "N_WorldGate", bp.place(*L["world"], TOP, face_of(L, "world"))
	w.build(col)
	lo = bpy.data.objects.new("WorldGateLight", bpy.data.lights.new("WorldGateLight", "POINT"))
	lo.data.energy, lo.data.shadow_soft_size, lo.data.color = 2500, 4, bp.rgb("#9646FF")[:3]
	lo.location = w.matrix @ Vector((0, -7, dg.CY))
	col.objects.link(lo)
	db.gate(True, bp.place(*L["boss"], TOP, face_of(L, "boss")), 1.0, "N_BossGate").build(col)
	base_p, base_g = dict(bp.PAL), dict(bp.GLOW)
	mp, mg = {**base_p, **dm.PAL}, {**base_g, **dm.GLOW}
	keys = {"Shop": "shop", "Potions": "potions", "Market": "market", "Index": "index", "Sensei": "sensei"}
	for name, (_pos, _face, _fa, fb, _top) in dm.PIECES.items():
		m = list(fb())[0]
		k = keys[name]
		m.name, m.matrix = "N_" + name, bp.place(*L[k], TOP, face_of(L, k))
		db.namespaced(m, "mk_", mp, mg).build(col)
	db.standin("N_SenseiFigure", L["sensei"][0], L["sensei"][1], TOP + 0.6, 4.1).build(col)
	ap, ag = {**base_p, **db.ALTAR_PAL}, {**base_g, **db.ALTAR_GLOW}
	for m in da.CONCEPTS["B"](False)[0]:
		if m.f:
			m.name, m.matrix = "N_Altar_" + m.name, bp.place(*L["altar"], TOP, face_of(L, "altar"))
			db.namespaced(m, "al_", ap, ag).build(col)
	k = bp.M("N_BestRoll", bp.place(*L["best"], TOP, face_of(L, "best")))
	for r, z0, h, mt in ((9, 0, 0.8, "slab"), (8.8, 0.8, 0.4, "gold"), (9, 1.2, 0.8, "stone")):
		k.cyl(r, h, (0, 0, z0), mt, n=24)
	k.build(col)
	db.standin("N_BestRollFigure", *L["best"], TOP + 2, 19.2).build(col)
	tm = bp.M("N_TeamAltar", bp.place(*L["team"], TOP, face_of(L, "team")))
	tm.cyl(6 / math.cos(math.pi / 8), 1.6, (0, 0, 0), "dark", n=8)
	tm.cyl(5.8, 0.1, (0, 0, 1.6), "bloom2", n=8)
	tm.build(col)
	for i, (x, z, y) in enumerate(L["ped"]):
		f = ped_face(L, x, z)
		plinth(x, z, y, f, i < sold, f"N_Pedestal_{i + 1}").build(col)
		if 0 < i < sold:
			statue(f"N_Statue_Slot_{i + 1}", x, z, y + 2.6, f, slot=i).build(col)
		if i == 0:
			statue("N_Statue_Saitamo", x, z, y + 2.6, f).build(col)
			# the floating header the game draws over it (Shared/PlazaHeader): hero name over rarity
			for body, dy, size, mt in (("SAITAMO", 14.6, 1.9, "hdr"), ("MYTHIC", 12.9, 1.1, "hdr2")):
				bp.add_text(col, body, bp.place(x, z, y, f) @ Matrix.Translation((0, 0, dy)), size, mt, "Hdr_" + body)
				bpy.data.objects["Hdr_" + body].visible_shadow = False
	# the avatar at the spawn, facing Race Start
	dg.figure("Ctx_Player", bp.place(0, 0, SPAWN_TOP, AX)).build(col)
	return scene, cam, col


# ---------------------------------------------------------------------------------------------------------------------------
# Cameras, visibility, labels
# ---------------------------------------------------------------------------------------------------------------------------
def join_eye():
	return (-AX[0] * JOIN_BACK, SPAWN_TOP + 3 + JOIN_UP, -AX[1] * JOIN_BACK), (0, SPAWN_TOP + HEAD, 0)


# Client/ArrivalFlow FINAL_POS, FINAL_FOCUS: the last frame of the first join's camera reveal
ARRIVAL = ((8.8, 8.5, -8.2), (-84, 15, 78))


def aim(cam, eye, look, fov=70):
	e, l = bp.rb(*eye), bp.rb(*look)
	cam.data.type = "PERSP"
	cam.location = e
	cam.rotation_euler = (l - e).to_track_quat("-Z", "Y").to_euler()
	cam.data.angle_y = math.radians(fov)


def render(name):
	bpy.context.scene.render.filepath = os.path.join(OUT, name + ".jpg")
	bpy.ops.render.render(write_still=True)
	print("SHOT", name)


def targets(L):
	px, pz = L["pad"]
	sx, sz, sy = L["ped"][0]
	return {
		"RACE START sign": ((px, pz), 19.5, TOP + 18.6, TOP + 24.6, ("N_Torii", "Sign_RaceStart")),
		"Race Start torii": ((px, pz), 31.0, TOP, TOP + 39.6, ("N_Torii", "Sign_RaceStart", "N_StartPad")),
		"World Portal": (L["world"], 35.5, TOP, TOP + 36.5, ("N_WorldGate",)),
		"Boss Gate": (L["boss"], 35.3, TOP, TOP + 34.7, ("N_BossGate",)),
		"Saitamo statue": ((sx, sz), 4.6, sy + 2.6, sy + 11.6, ("N_Statue_Saitamo", "N_Pedestal_1")),
	}


def visibility(scene, cam, L, eye, look):
	"""Per target, from the join camera: percent of an 11 x 11 grid on its front that is inside the 16:9 frame, and percent
	that is in the frame and reached by a straight line (the avatar and every piece count as cover)."""
	aim(cam, eye, look)
	bpy.context.view_layer.update()
	deps = bpy.context.evaluated_depsgraph_get()
	e = bp.rb(*eye)
	out = {}
	for name, ((x, z), w, y0, y1, own) in targets(L).items():
		d = Vector((x - eye[0], z - eye[2])).normalized()
		r = Vector((d.y, -d.x))
		n, framed, seen, cover = 11, 0, 0, {}
		for i in range(n):
			for j in range(n):
				u, v = (i + 0.5) / n - 0.5, (j + 0.5) / n
				p = bp.rb(x + r.x * u * w, y0 + (y1 - y0) * v, z + r.y * u * w)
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
		c0 = world_to_camera_view(scene, cam, bp.rb(x, (y0 + y1) / 2, z))
		out[name] = {
			"in_frame_pct": round(100 * framed / n / n), "seen_pct": round(100 * seen / n / n),
			"screen_x": round(c0.x, 2), "screen_y": round(1 - c0.y, 2),
			"cover": dict(sorted(cover.items(), key=lambda kv: -kv[1])[:3]),
		}
	return out


CAT = {  # label plate colours by kind of landmark
	"pad": "lab_gold", "world": "lab_violet", "boss": "lab_red", "market": "lab_blue", "shop": "lab_blue", "potions": "lab_blue", "index": "lab_blue",
	"sensei": "lab_blue", "altar": "lab_pink", "team": "lab_pink", "best": "lab_pink", "sakura": "lab_green",
}
PLAN_Y = 150.0


def text(col, body, x, z, size, name, align="CENTER", material="lab_white", y=PLAN_Y, valign="CENTER"):
	cu = bpy.data.curves.new(name, "FONT")
	cu.body, cu.size, cu.align_x, cu.align_y = body, size, align, valign
	cu.materials.append(bp.mat(material))
	ob = bpy.data.objects.new(name, cu)
	ob.location = bp.rb(x, y, z)
	ob.rotation_euler = (0, 0, math.pi)  # the plan camera has north (+z) up, so east (+x) is on the left
	ob.visible_shadow = False
	col.objects.link(ob)
	return ob


def plan_marks(col, L, M, vis):
	bp.GLOW.update(
		lab_white=("#FFFFFF", 1.0), lab_gold=("#B8860B", 1.0), lab_violet=("#7A3FD8", 1.0), lab_red=("#C4281C", 1.0), lab_blue=("#1F5FB8", 1.0),
		lab_pink=("#C2478C", 1.0), lab_green=("#2E7D46", 1.0), lab_myth=("#E8384F", 1.0), lab_ink=("#15131A", 1.0), lab_cyan=("#22E0FF", 1.0),
		lab_grey=("#6E6A78", 1.0), lab_yellow=("#FFE14A", 1.0),
	)
	out = []
	g = bp.M("TOP_marks")
	g.name = "TOP_marks"

	def plate(x, z, w, h, material, y=PLAN_Y - 1):
		g.box((w, h, 0.2), tuple(bp.rb(x, y, z)), material)

	for key in ORDER:
		x, z = L[key]
		name = {"team": "TEAM", "altar": "SUMMON"}.get(key, NAMES[key].upper()) + (" *" if tuple(L[key]) != tuple(BASE[key]) else "")
		size = 7.5 if key in ("pad", "world", "boss") else 6.0
		hw = (len(name) * size * 0.6 + 3) / 2
		if key in ("world", "boss"):  # past the piece, so the pedestal dots and the sight line's label stay clear
			r = math.hypot(x, z)
			x, z = x * (r + 9) / r, z * (r + 9) / r
		x = max(FLOOR["W"] + hw + 1, min(FLOOR["E"] - hw - 1, x))
		z = max(FLOOR["S"] + 6, min(FLOOR["N"] - 6, z))
		plate(x, z, hw * 2, size * 1.45, CAT[key])
		out.append(text(col, name, x, z, size, "TOP_" + key))
	for i, (x, z, _y) in enumerate(L["ped"]):
		g.cyl(4.6, 0.3, tuple(bp.rb(x, PLAN_Y - 3, z)), "lab_myth" if i == 0 else "lab_yellow", n=16)
		g.cyl(3.4, 0.3, tuple(bp.rb(x, PLAN_Y - 2.6, z)), "lab_ink", n=16)
		out.append(text(col, str(i + 1), x, z, 5.0, f"TOP_ped{i}", material="lab_myth" if i == 0 else "lab_yellow"))
	# the spawn, its facing arrow, the join frame's edges, and the sight lines to the two gates
	y = PLAN_Y - 6
	g.cyl(5.0, 0.3, tuple(bp.rb(0, y, 0)), "lab_cyan", n=20)
	tip = along(46)
	g.beam(bp.rb(0, y, 0), bp.rb(*along(38)[:1], y, along(38)[1]), 2.6, "lab_cyan")
	a, b = along(38, 5.5), along(38, -5.5)
	g.face([tuple(bp.rb(tip[0], y, tip[1])), tuple(bp.rb(a[0], y, a[1])), tuple(bp.rb(b[0], y, b[1]))], "lab_cyan")
	g.face([tuple(bp.rb(tip[0], y, tip[1])), tuple(bp.rb(b[0], y, b[1])), tuple(bp.rb(a[0], y, a[1]))], "lab_cyan")
	hf = math.degrees(math.atan(math.tan(math.radians(35)) * 16 / 9))
	ex, ez = -AX[0] * JOIN_BACK, -AX[1] * JOIN_BACK
	for s in (-1, 1):
		p = polar(GATE_BEARING + s * hf, 175)
		g.beam(bp.rb(ex, y, ez), bp.rb(ex + p[0], y, ez + p[1]), 0.7, "lab_white")
	for key, mt in (("world", "lab_violet"), ("boss", "lab_red")):
		x, z = L[key]
		g.beam(bp.rb(0, y, 0), bp.rb(x, y, z), 1.1, mt)
		r = next(r for r in M["landmarks"] if r["key"] == key)
		side = "R" if r["turn"] > 0 else "L"
		k = 0.7 if r["dist"] < 110 else 0.62
		mx, mz = x * k, z * k
		lab = f"{abs(r['turn']):.0f} deg {side}, {r['dist']:.0f}"
		plate(mx, mz, len(lab) * 5.0 * 0.58 + 2, 7, "lab_ink", y=PLAN_Y - 4)
		out.append(text(col, lab, mx, mz, 5.0, "TOP_ray_" + key, y=PLAN_Y - 3))
	out.append(text(col, "SPAWN", -8, -9, 6.0, "TOP_spawn", material="lab_cyan"))
	plate(-8, -9, 26, 8.6, "lab_ink")
	# scale bar and north
	plate(100, -108, 50, 2.0, "lab_white")
	out.append(text(col, "50 studs", 100, -113.5, 5.0, "TOP_scale"))
	# legends in the side margins
	plate(193, 6.5, 118, 262, "lab_ink", y=PLAN_Y - 8)
	plate(-155, 6.5, 118, 262, "lab_ink", y=PLAN_Y - 8)
	rows = [f"{L['id']}  {L['name'].upper()}", "", "LANDMARK (x, z) dist turn", ""]
	for r in M["landmarks"]:
		side = "ahead" if abs(r["turn"]) < 0.5 else f"{abs(r['turn']):.0f}{'R' if r['turn'] > 0 else 'L'}"
		rows.append(f"{r['name']}{' *' if r['moved'] else ''}")
		rows.append(f"   ({r['x']:.0f}, {r['z']:.0f})  {r['dist']:.0f}  {side}")
	out.append(text(col, "\n".join(rows), 248, 132, 5.3, "TOP_legend_l", align="LEFT", valign="TOP"))
	rows = ["PEDESTAL SLOTS (x, z) dist", ""]
	for p in M["pedestals"]:
		rows.append(f"{p['slot']}  {'Saitamo' if p['filled'] else 'empty'}  ({p['x']:.0f}, {p['z']:.0f})  {p['dist']:.0f}")
	rows += ["", "JOIN VIEW in frame / seen", ""]
	for n, v in vis.items():
		rows.append(n)
		rows.append(f"   {v['in_frame_pct']}% / {v['seen_pct']}%")
	rows += ["", "* moved from layout 0", "cyan: spawn facing", "white: join frame edges", "red dot: Saitamo slot", "yellow dots: empty slots", "north (+z) up, +x left"]
	out.append(text(col, "\n".join(rows), -100, 132, 5.3, "TOP_legend_r", align="LEFT", valign="TOP"))
	out.append(g.build(col))
	out[-1].visible_shadow = False
	return out


def plan_shot(cam, col, L, M, vis, name):
	extra = plan_marks(col, L, M, vis)
	cam.data.type, cam.data.ortho_scale = "ORTHO", 268  # the vertical extent (sensor fit); 476 studs wide
	cam.location, cam.rotation_euler = bp.rb(18.8, 600, 6.5), (0, 0, math.pi)
	hide = [o for o in bpy.data.objects if o.name.startswith(("Ctx_Petals", "N_SkyLoop", "Ctx_Player"))]
	for o in hide:
		o.hide_render = True
	sun = bpy.data.objects["Sun"]
	sun.data.use_shadow = False
	render(name)
	sun.data.use_shadow = True
	for o in hide:
		o.hide_render = False
	for o in extra:
		bpy.data.objects.remove(o)


def sheets():
	"""compare_<shot>.jpg: every layout's render of one shot side by side, 3 across at 640 x 360, L0 top left."""
	import numpy as np

	ids = list(LAYOUTS)
	for kind in ("join", "join_all_sold", "arrival", "pedestals", "back", "plan"):
		cells = []
		for lid in ids:
			img = bpy.data.images.load(os.path.join(OUT, f"{lid}_{kind}.jpg"))
			img.scale(640, 360)
			px = np.empty(640 * 360 * 4, np.float32)
			img.pixels.foreach_get(px)
			cells.append(px.reshape(360, 640, 4))
		rows = [np.concatenate(cells[i : i + 3], 1) for i in range(0, len(cells), 3)]
		full = np.concatenate(rows[::-1], 0)  # image rows run bottom up
		o = bpy.data.images.new("compare_" + kind, full.shape[1], full.shape[0])
		o.pixels.foreach_set(full.ravel())
		o.filepath_raw, o.file_format = os.path.join(OUT, f"compare_{kind}.jpg"), "JPEG"
		o.save()
		print("SHEET", kind)


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	fast, check = "--fast" in argv, "--check" in argv
	ids = [a for a in argv if not a.startswith("--")] or list(LAYOUTS)
	os.makedirs(OUT, exist_ok=True)
	path = os.path.join(OUT, "report.json")
	report = json.load(open(path)) if os.path.exists(path) else {}
	for lid in ids:
		L = dict(LAYOUTS[lid], id=lid)
		M = measure(L)
		scene, cam, col = build(L, fast)
		vis = visibility(scene, cam, L, *join_eye())
		arr = visibility(scene, cam, L, *ARRIVAL)
		report[lid] = {"name": L["name"], "idea": L["idea"], **M, "join_view": vis, "arrival_view": arr}
		print("REPORT", lid, json.dumps({"tight": M["tight"], "floor_edge": M["floor_edge"]}))
		for n in vis:
			print(f"  {n}: join {vis[n]['in_frame_pct']}/{vis[n]['seen_pct']} {vis[n]['cover']}  arrival {arr[n]['in_frame_pct']}/{arr[n]['seen_pct']} {arr[n]['cover']}")
		if check:
			continue
		eye, look = join_eye()
		aim(cam, eye, look)
		render(f"{lid}_join")
		aim(cam, *ARRIVAL)
		render(f"{lid}_arrival")
		aim(cam, *[along(t, off)[:1] + (y,) + along(t, off)[1:] for t, off, y in L["ped_shot"]])
		render(f"{lid}_pedestals")
		b = along(bp.AXIS_LEN - 10)
		aim(cam, (b[0], TOP + 11, b[1]), (0, 6, 0))
		render(f"{lid}_back")
		plan_shot(cam, col, L, M, vis, f"{lid}_plan")
	for lid in ids:  # the same join view with every slot sold: what the row grows into
		L = dict(LAYOUTS[lid], id=lid)
		scene, cam, col = build(L, fast, sold=len(L["ped"]))
		full = visibility(scene, cam, L, *join_eye())
		report[lid]["join_view_all_sold"] = full
		print("ALL SOLD", lid, {n: (v["seen_pct"], v["cover"]) for n, v in full.items()})
		if not check:
			aim(cam, *join_eye())
			render(f"{lid}_join_all_sold")
	if not check and len(ids) == len(LAYOUTS):
		sheets()
	if not fast:
		with open(path, "w") as f:
			json.dump(report, f, indent="\t")
			f.write("\n")


if __name__ == "__main__":
	main()
