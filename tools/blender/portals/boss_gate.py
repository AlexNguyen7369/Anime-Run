"""Boss Gate motion drafts (goal blender-redo, br-portals): moving stones for the stone ring (draft_boss_gate.py gate A),
closed, open, and the change from one to the other. Renders only: no export, no game data. The gate is the approved mesh,
built by draft_boss_gate and not edited; for the change its door leaves and fire are built as their own objects from the
same functions, so they can swing and grow.

Renditions (-- <key>):
  halo   Broken Halo: seven heavy slabs in a fan over and beside the ring, the horns standing in its gaps
  gyre   Thorn Gyre (recommended): a tilted ring of stone thorns turning round the horns about the vertical axis, and a
         second ring of small quick shrapnel
Each renders three clips: closed (loop), open (loop), transition (the event "open", 6 s).
Headless: blender -b --factory-startup --python tools/blender/portals/boss_gate.py -- <key>... [closed|open|transition] [--preview] [--smooth] [--static]
"""

import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import motion  # noqa: E402
import stage  # noqa: E402
from stage import bp, dg  # noqa: E402

import draft_boss_gate as db  # noqa: E402

PORTAL = "boss_gate"
C, RI = db.C, db.RI
FX = {"fxe1": ("#FFD35A", 1.5), "fxe2": ("#FF7A1E", 1.45), "fxe3": ("#DE2A16", 1.3)}
STONE = ["r1", "r2", "r3", "r4"]
COAL = ["c1", "c2", "c3", "c4"]
HINGE = lambda s: (s * (RI + 0.1), 2.9, 0.0)
BURST = 1.2  # seconds into the event "open" at which the seal breaks


# --- the gate split for the change: body, two leaves, the fire ---
def _without(fn, *names):
	kept = {n: getattr(db, n) for n in names}
	for n in names:
		setattr(db, n, lambda *a, **k: None)
	try:
		return fn()
	finally:
		for n, f in kept.items():
			setattr(db, n, f)


def _leaf(m, size, rng, mats, side=1):
	"""One door leaf as the open draft builds it (with its half of the broken seal), turned back to shut, hinge at the origin."""
	k = bp.M("leaf")
	dg.RNG = random.Random(3)
	db.leaf(k, side, True)
	back = Matrix.Rotation(-side * math.radians(-98), 4, "Z") @ Matrix.Translation(-Vector(HINGE(side)))
	n0 = len(m.v)
	for f, fm in zip(k.f, k.fm):
		m.face([back @ k.v[i] for i in f], k.mats[fm])
	return n0


def _fire(m, size, rng, mats):
	"""The open draft's fire, its foot (the bottom of the opening) at the origin."""
	k = bp.M("fire")
	db.fire(k, True)
	foot = Vector((0, 0.2, C - RI))
	for f, fm in zip(k.f, k.fm):
		m.face([k.v[i] - foot for i in f], k.mats[fm])


def _chain(m, size, rng, mats, a=(0, 0, 0), b=(0, 0, -3)):
	dg.chain(m, Vector(a), Vector(b), 1.5, 0.22)


stage.KINDS.update({"boss_leaf": _leaf, "boss_fire": _fire, "chain": _chain})


SEAL_AT = (0.0, -4.0, C)


def _closed_split():
	"""The approved closed gate cut in two by what built it: (body, seal and chains). draft_boss_gate builds the chains
	with chain() and the seal last, so the faces are found by their place in the build, not by guessing at geometry."""
	spans, real = [], db.chain

	def rec(m, *a, **k):
		n0 = len(m.f)
		real(m, *a, **k)
		spans.append((n0, len(m.f)))

	db.chain = rec
	try:
		m = db.gate(True, Matrix.Identity(4), 1.0, "BossGateClosed")
	finally:
		db.chain = real
	last = spans[-1][1]
	moving = {i for a, b in spans for i in range(a, b)} | set(range(last, len(m.f)))
	body, seal = bp.M("BossGateClosedBody"), bp.M("seal")
	for i, (f, fm) in enumerate(zip(m.f, m.fm)):
		(seal if i in moving else body).face([m.v[j] for j in f], m.mats[fm])
	return body, seal


def _seal(m, size, rng, mats):
	"""The closed gate's seal and chains, the seal's middle at the origin."""
	k = _closed_split()[1]
	for f, fm in zip(k.f, k.fm):
		m.face([k.v[i] - Vector(SEAL_AT) for i in f], k.mats[fm])


stage.KINDS["boss_seal"] = _seal


def static_split(col):
	"""As static, but the closed body stands without its seal and chains: they are a piece of the sheet (gyre3)."""
	return static(col, split=True)


def static(col, split=False):
	"""Both bodies stand in the scene; post() keys which one shows, and the fire's light, from the event curves."""
	bp.PAL.update(db.PAL)
	bp.GLOW.update(db.GLOW)
	for n, (c, k) in FX.items():
		stage.fx_mat(n, c, k, base="#3A1512")
	I = Matrix.Identity(4)
	closed = (_closed_split()[0] if split else db.gate(True, I, 1.0, "BossGateClosed")).build(col)
	opened = _without(lambda: db.gate(False, I, 1.0, "BossGateOpenBody"), "leaf", "fire").build(col)
	lights = [stage.light(col, (0, y, C - 2), "#FF6A22", en, "BossLight") for y, en in ((-8, 4200), (8, 1500))]
	stage.figure(col, (-13.4, -15.5, 0))

	def post(frames, fps, event_at):
		for f in range(frames):
			t = f / fps
			tau = t - event_at["open"] if event_at and "open" in event_at else -1e9
			lit = tau >= BURST
			closed.hide_render = closed.hide_viewport = lit
			opened.hide_render = opened.hide_viewport = not lit
			for ob in (closed, opened):
				ob.keyframe_insert("hide_render", frame=f + 1)
				ob.keyframe_insert("hide_viewport", frame=f + 1)
			k = motion.curve(EVENT["curves"]["ignite"], tau) + 0.5 * max(motion.curve(EVENT["curves"]["kick"], tau), 0)
			for lo, en in zip(lights, (4200, 1500)):
				lo.data.energy = en * k
				lo.data.keyframe_insert("energy", frame=f + 1)

	return post


def static_open(col):
	"""The approved open mesh whole, as the game shows it today (fire and leaves baked in)."""
	bp.PAL.update(db.PAL)
	bp.GLOW.update(db.GLOW)
	db.gate(False, Matrix.Identity(4), 1.0, "BossGateOpen").build(col)
	for y, en in ((-8, 4200), (8, 1500)):
		stage.light(col, (0, y, C - 2), "#FF6A22", en, "BossLight")
	stage.figure(col, (-13.4, -15.5, 0))


VIEWS = {
	"hero": ((-12, -46, 7), (0, 0, 19.5), 60),
	"far": ((-34, -148, 12), (0, 0, 17), 70),
}
EVENT = {
	"note": "begins when the boss gate's open attribute turns true; seconds since then. Before it every curve is 0; long after, open, swap, doors and ignite are 1 and the rest 0.",
	"curves": {
		"charge": {"shape": "bump", "t0": 0.0, "t1": 1.05, "t2": BURST},  # everything is drawn in against the doors
		"tremble": {"shape": "shake", "t0": 0.15, "t1": BURST, "freq": 9.0},
		"swap": {"shape": "ramp", "t0": BURST, "t1": BURST + 0.001},  # the closed mesh gives way to the open one
		"open": {"shape": "ramp", "t0": BURST, "t1": BURST + 0.55},  # closed motion -> open motion
		"kick": {"shape": "spring", "t0": BURST, "freq": 1.15, "damp": 2.4},  # the blast: out past the open rest, ringing down
		"doors": {"shape": "ramp", "t0": BURST, "t1": BURST + 0.8},
		"ignite": {"shape": "ramp", "t0": BURST, "t1": BURST + 0.45},
		"shock": {"shape": "ramp", "t0": BURST, "t1": BURST + 0.75},
		"shockw": {"shape": "bump", "t0": BURST, "t1": BURST + 0.08, "t2": BURST + 0.75},
	},
}
FIELDS = {
	"pulse": {"shape": "beat", "period": 4, "width": 0.025, "hits": [[0.1, 1.0], [0.19, 0.7]]},  # a heartbeat behind the doors
	"lickA": {"shape": "wave", "period": 1.0},
	"lickB": {"shape": "wave", "period": 4 / 3, "phase": 0.3},
	"lickC": {"shape": "wave", "period": 2.0, "phase": 0.6},
	"heat": {"shape": "sine", "period": 2.0},
}


def gate_parts():
	"""The pieces every rendition shares: the leaves and the fire (in the open mesh today), flame tongues, the seam's glow,
	the shock ring."""
	out = []
	for s, n in ((-1, "L"), (1, "R")):
		out.append({
			"name": f"Leaf{n}", "mesh": {"kind": "boss_leaf", "size": (8.8, 1.3, 17.6), "mats": [], "args": {"side": s}}, "from_mesh": "BossGateOpen", "path": "fixed", "centre": HINGE(s),
			"scale": 0.0001, "gains": {"swap": {"scale": 9999}}, "tilt_gains": [{"by": "doors", "axis": (0, 0, 1), "deg": -98 * s}, {"by": "kick", "axis": (0, 0, 1), "deg": -9 * s}],
		})
	out.append({
		"name": "FireSheet", "mesh": {"kind": "boss_fire", "size": (17.6, 1.8, 17.6), "mats": []}, "from_mesh": "BossGateOpen", "path": "fixed", "centre": (0, 0.2, C - RI),
		"scale": 0.0001, "gains": {"ignite": {"scale": 9999}, "kick": {"stretch": 0.3}, "heat": {"stretch": 0.03}},
	})
	rng = random.Random(6)
	for k in range(9):  # tongues of flame in front of the fire, each licking on its own beat
		x = -7.2 + 1.8 * k
		half = math.sqrt(RI * RI - x * x)
		h = min(2 * half * 0.82, rng.uniform(7.5, 12.5))
		lick = ("lickA", "lickB", "lickC")[k % 3]
		out.append({
			"name": f"Flame{k + 1:02d}", "mesh": {"kind": "flame", "size": (2.6, 0.3, h), "seed": k, "mats": ["fxe2", "fxe1"]}, "path": "fixed", "centre": (x, -1.0 - 0.25 * (k % 3), max(C - half + 0.3, db.SILL)),
			"scale": 0.0001, "gains": {"ignite": {"scale": 9999}, lick: {"stretch": 0.3}, "kick": {"stretch": 0.5}}, "wobble": {"axis": (0, 1, 0), "amp": 5, "period": (1.0, 4 / 3, 2.0)[k % 3], "phase": k * 0.37},
		})
	out.append({  # a line of dull red down the doors' meeting edge, flaring on each beat; gone once the doors open
		"name": "SeamGlow", "mesh": {"kind": "blade", "size": (0.5, 0.3, 16.4), "mats": ["fxe3"]}, "path": "fixed", "centre": (0, 1.2, C),
		"glow": 0.12, "gains": {"pulse": {"glow": 1.1}, "charge": {"glow": 1.6}, "swap": {"scale": -1}},
	})
	out.append({  # one ring thrown out from the opening when the seal breaks; it never fills the screen (to 2.9 x the opening)
		"name": "ShockRing", "mesh": {"kind": "band", "size": (RI, 0.09, 0), "mats": ["fxe1"], "args": {"n": 28}}, "path": "fixed", "centre": (0, -5.6, C),
		"alpha": 0.0, "glow": 1.6, "gains": {"shock": {"scale": 1.9}, "shockw": {"alpha": 0.9}},
	})
	return out


def emitters(extra=()):
	live = {"by": "open", "min": 0.5, "soft": 0.2}
	return [
		{"name": "Embers", "at": (0, -1.6, C - 3), "box": (13, 1, 8), "dir": (0, 0, 1), "spread": 22, "speed": 5.5, "lifetime": 2.0, "rate": 12, "size": 0.38, "mat": "fxe1", "gate": live, "texture": "ember square, yellow to red", "reduced": "off"},
		{"name": "BrazierL", "at": (-9.6, -8.6, 7.2), "dir": (0, 0, 1), "spread": 28, "speed": 3.2, "lifetime": 1.0, "rate": 4, "size": 0.3, "mat": "fxe2", "gate": live, "texture": "ember square", "reduced": "off"},
		{"name": "BrazierR", "at": (9.6, -8.6, 7.2), "dir": (0, 0, 1), "spread": 28, "speed": 3.2, "lifetime": 1.0, "rate": 4, "size": 0.3, "mat": "fxe2", "gate": live, "texture": "ember square", "reduced": "off"},
		{"name": "SealBurst", "at": (0, -6, C), "box": (5, 1, 5), "dir": (0, -1, 0.35), "spread": 75, "speed": 13, "accel": (0, 0, -9), "lifetime": 1.0, "rate": 26, "size": 0.5, "mat": "fxe1", "gate": {"by": "shockw", "min": 0.25, "soft": 0.2}, "texture": "iron shard glint", "reduced": "off", "note": "one burst at the break (Emit(26)), not a steady rate"},
	] + list(extra)


def dust(at, n):
	return {"name": f"Dust{n}", "at": at, "box": (3, 2, 1), "dir": (0, 0, -1), "spread": 12, "speed": 2.2, "accel": (0, 0, -5), "lifetime": 1.0, "rate": 5, "size": 0.3, "mat": "c3", "gate": {"by": "pulse", "min": 0.45, "soft": 0.3}, "texture": "grey dust puff", "reduced": "off", "note": "only while closed"}


def halo_pieces():
	"""Seven slabs in a fan in the ring's own plane, the horns in its two gaps. Closed: held close, each on a slow sway, all
	dropping together on the heartbeat. Open: thrown out a quarter further, leaning, shivering in the heat, cores lit."""
	out = []
	shut = [(8, 22.6), (25, 23.0), (72, 21.4), (90, 22.4), (108, 21.4), (155, 23.0), (172, 22.6)]
	wide = [(1, 29.5), (21, 30.5), (69, 27.5), (90, 29.5), (111, 27.5), (159, 30.5), (179, 29.5)]
	for k, ((a0, r0), (a1, r1)) in enumerate(zip(shut, wide)):
		big = 1.2 if k == 3 else 1.0
		crack = {"kind": "arc", "size": (0.55, 4.9 * big, 0), "seed": k, "mats": ["fxe2", "fxe3"], "args": {"R": 22.0, "deg": 11.0 * big, "k": 2}}
		mesh = {"kind": "arc", "size": (4.4 * big, 4.4 * big, 0), "seed": 10 + k, "mats": ["r1", "r2", "r3"], "args": {"R": 22.0, "deg": 17.0 * big, "k": 2, "jag": 0.45}, "add": [crack]}
		p = {
			"name": f"Slab{k + 1:02d}", "mesh": mesh, "parts": 2, "path": "orbit", "centre": (0, 0, C), "axis": (0, -1, 0), "ref": (1, 0, 0), "face": "centre", "drift": (0, 0, -1),
			"blend": {
				"by": "open",
				"from": {"radius": r0, "phase": a0 / 360, "glow": 0.08, "swing": {"amp": 0.009, "period": 8, "phase": k / 7}, "breathe": {"amp": 0.03, "period": 8, "phase": 0.0},
					"gains": {"pulse": {"drift": 1.3, "glow": 0.7}, "charge": {"radius": -0.13, "glow": 1.0}, "tremble": {"angle": 0.0035}}},
				"to": {"radius": r1, "phase": a1 / 360, "glow": 1.0, "tilt": (14 if k % 2 else -14, 0, 0), "swing": {"amp": 0.012, "period": 4, "phase": k / 7}, "breathe": {"amp": 0.035, "period": 2, "phase": k * 0.29},
					"wobble": {"axis": (0, 1, 0), "amp": 9, "period": 2, "phase": k * 0.41}, "gains": {"kick": {"radius": 0.3}, "heat": {"glow": 0.5}}},
			},
		}
		out.append(p)
	return out


def hang_chains(pieces):
	"""A broken shackle under each slab: three links hanging straight down in the closed rest pose (rigid with the slab)."""
	sheet = {"fields": FIELDS, "events": {"open": EVENT}}
	e = {k: 0.0 for k in motion.env(sheet, 0.0)}
	for p in pieces:
		_, q, _, _, _ = motion.pose(p, 0.0, e)
		inv = (q[0], -q[1], -q[2], -q[3])
		down = motion.qmul(motion.qmul(inv, (0, 0, 0, -1)), q)[1:]
		a = motion.mul(down, 1.9)
		p["mesh"]["add"].append({"kind": "chain", "size": (0.9, 0.9, 4.2), "mats": ["ir1", "ir2"], "args": {"a": a, "b": motion.mul(down, 6.4)}})
		p["parts"] = 3
	return pieces


def rubble(n=8):
	"""Small stones tucked between the slabs; open they are flung furthest and turn on themselves."""
	out = []
	shut = [16.5, 33, 63, 81, 99, 117, 147, 163.5]
	for k in range(n):
		a = shut[k]
		wide = 90 + (a - 90) * 1.13
		out.append({
			"name": f"Rubble{k + 1:02d}", "mesh": {"kind": "shard", "size": (1.5, 1.5, 3.4), "seed": 30 + k, "mats": ["r3", "r1", "fxe2"]}, "path": "orbit", "centre": (0, 0.6 if k % 2 else -0.6, C), "axis": (0, -1, 0), "ref": (1, 0, 0), "drift": (0, 0, -1),
			"blend": {
				"by": "open",
				"from": {"radius": 25.2 + (k % 3) * 0.7, "phase": a / 360, "face": "centre", "bob": {"amp": 0.3, "period": 4, "phase": k * 0.37}, "gains": {"pulse": {"drift": 0.5}, "charge": {"radius": -0.2}, "tremble": {"angle": 0.005}}},
				"to": {"radius": 34 + (k % 3) * 1.6, "phase": wide / 360, "face": "out", "swing": {"amp": 0.02, "period": 4, "phase": k / n}, "breathe": {"amp": 0.05, "period": 2, "phase": k * 0.37},
					"spin": {"axis": (1, 0, 0), "period": 2 if k % 2 else -2, "phase": k * 0.2}, "gains": {"kick": {"radius": 0.42}}},
			},
		})
	return out


def gyre_pieces(n=12, small=False):
	"""A ring of stone thorns round the horns, about the vertical axis. Closed: one turn in 96 s, every thorn aimed down at
	the seal, the ring tightening on the heartbeat. Open: a quarter wider, a turn in 8 s, thorns flung to point outward. The open radius is 24 (28.3 at the
	blast's peak) for the sky loop's sake: it passes about 31 studs from the gate's centre, 30 up (computed, unseen)."""
	out = []
	k_ = 0.8 if small else 1.0
	for k in range(n):
		mesh = {"kind": "shard", "size": (1.9 * k_, 1.9 * k_, 8.6 * k_), "seed": 4, "mats": COAL[:3], "add": [{"kind": "blade", "size": (0.7 * k_, 2.3 * k_, 5.6 * k_), "mats": ["fxe2", "fxe3"], "at": (0, 0, 0.6)}]}
		out.append({
			"name": f"Thorn{k + 1:02d}", "mesh": mesh, "parts": 2, "path": "orbit", "centre": (0, 0, 31.5), "ref": (1, 0, 0), "drift": (0, 0, -1),
			"blend": {
				"by": "open",
				"from": {"axis": (0.1, -0.2, 0.97), "radius": 19.5, "period": 8.0 * n, "phase": k / n, "glow": 0.06, "face": "centre", "look_lift": 1.0, "tilt": (-62, 0, 0), "bob": {"amp": 0.5, "period": 8, "phase": 0.0},
					"gains": {"pulse": {"radius": -0.05, "drift": 0.4, "glow": 0.5}, "charge": {"radius": -0.2, "drift": 6.0, "glow": 1.0}, "tremble": {"angle": 0.003}}},
				"to": {"axis": (0.16, -0.26, 0.95), "radius": 24.0, "period": 8.0 * n / 12, "phase": k / n, "glow": 1.0, "face": "out", "tilt": (-18, 0, 0), "bob": {"amp": 1.4, "period": 2, "phase": (k % 2) * 0.5},
					"spin": {"axis": (0, 0, 1), "period": 2, "phase": 0.0}, "gains": {"kick": {"radius": 0.18, "drift": -5.0}, "heat": {"glow": 0.4}}},
			},
		})
	return out


def shrapnel(n=8):
	"""Small quick stones against the big slow thorns. Closed: a tight, dark ring low round the crown of the ring gate,
	creeping the other way. Open: thrown low and wide, two and a half times as far out, a turn in 5.3 s, lit."""
	out = []
	for k in range(n):
		out.append({
			"name": f"Shrapnel{k + 1:02d}", "mesh": {"kind": "shard", "size": (1.2, 1.2, 3.0), "seed": 12, "mats": ["r3", "r1", "fxe2"]}, "path": "orbit", "centre": (0, 0, 27.0), "ref": (1, 0, 0), "drift": (0, 0, -1),
			"blend": {
				"by": "open",
				"from": {"axis": (0, 0, 1), "radius": 10.5, "period": -8.0 * n, "phase": (k + 0.5) / n, "glow": 0.05, "face": "path", "bob": {"amp": 0.3, "period": 4, "phase": (k % 2) * 0.5},
					"gains": {"pulse": {"drift": 0.3}, "charge": {"radius": -0.3, "drift": 3.0}, "tremble": {"angle": 0.006}}},
				"to": {"axis": (-0.12, -0.1, 0.99), "radius": 27.0, "period": -8.0 * n / 12, "phase": (k + 0.5) / n, "glow": 1.0, "face": "path", "bob": {"amp": 1.6, "period": 2, "phase": (k % 2) * 0.5},
					"spin": {"axis": (0, 0, 1), "period": 1, "phase": 0.0}, "gains": {"kick": {"radius": 0.25, "drift": 4.0}, "open": {"drift": 10.0}}},
			},
		})
	return out


def sheet(key, title, pieces, extra_emitters=()):
	return {
		"portal": PORTAL, "rendition": key, "title": title, "loop": 8.0, "fields": FIELDS, "states": {}, "events": {"open": EVENT},
		"pieces": pieces + gate_parts(), "emitters": emitters(extra_emitters), "beams": [],
		"reduced": {"slow": 4.0, "zero": ["charge", "tremble", "kick", "shock", "shockw"], "hide": ["ShockRing", "SeamGlow"] + [f"Flame{k + 1:02d}" for k in range(9)], "note": "closed and open keep their rest shapes and drift; the change is a plain 0.55 s cross-move with no charge, kick, tremble or ring"},
	}


def halo():
	return sheet("halo", "Broken Halo", hang_chains(halo_pieces()) + rubble(), [dust("Slab03", 1), dust("Slab05", 2)])


def gyre():
	live = {"by": "open", "min": 0.5, "soft": 0.2}
	trails = [{"name": f"ThornEmbers{k}", "at": f"Thorn{k:02d}", "dir": (0, 0, 1), "spread": 40, "speed": 1.6, "lifetime": 0.8, "rate": 5, "size": 0.34, "mat": "fxe2", "gate": live, "texture": "ember square", "reduced": "off"} for k in (1, 4, 7, 10)]
	return sheet("gyre", "Thorn Gyre", gyre_pieces() + shrapnel(), trails)


def gyre2():
	"""Pass 2 (review 2026-11-29): the closed gate is BARE, the approved draft as it was, with only the seam's glow
	beating on the doors. The thorns and the small stones do not exist until the change: at the break they are thrown
	out of the opening, growing as they fly, to the same open ring as gyre. (gyre keeps the floating-thorn closed look
	as the owner's alternative.) Reduced Motion turns the open rings 16 times slower: 2 studs a second at most."""
	pieces = gyre_pieces() + shrapnel()
	for p in pieces:
		to = p["blend"]["to"]
		p["blend"]["from"] = {"centre": (0, -2.5, C), "axis": to["axis"], "radius": 2.5, "period": to["period"], "phase": to["phase"], "scale": 0.0001, "glow": 1.4, "face": "out", "gains": {}}
	live = {"by": "open", "min": 0.5, "soft": 0.2}
	trails = [{"name": f"ThornEmbers{k}", "at": f"Thorn{k:02d}", "dir": (0, 0, 1), "spread": 40, "speed": 1.6, "lifetime": 0.8, "rate": 5, "size": 0.34, "mat": "fxe2", "gate": live, "texture": "ember square", "reduced": "off"} for k in (1, 4, 7, 10)]
	out = sheet("gyre2", "Thorn Gyre, pass 2 (bare closed gate)", pieces, trails)
	out["reduced"]["slow"] = 16.0
	return out


def gyre3():
	"""Pass 3 (review 2026-11-29). Closed: no added structure; the gate's own seal and chains shudder on the heartbeat
	(cut out of the approved closed mesh: the owner's ruling on "as it was" and a split upload are needed), and a small
	ember wisp rises from each horn tip. The change: for the first second the thorns and stones push out of the doors'
	seam in a tight upright cluster, growing and trembling, and are then blown out to the open ring. Reduced Motion: no
	shudder, no wisps, no emerging (the thorns grow on the way out), open rings 2 studs a second at most."""
	pieces = gyre_pieces() + shrapnel()
	for p in pieces:
		to, thorn = p["blend"]["to"], p["name"].startswith("Thorn")
		p["blend"]["from"] = {
			"centre": (0, -7.2 if thorn else -6.4, C), "axis": (0, -1, 0), "ref": (0, 0, 1), "radius": 1.2, "ecc": 0.7, "phase": to["phase"], "scale": 0.0001, "glow": 1.3, "face": "out",
			"gains": {"emerge": {"scale": 5200 if thorn else 7000, "radius": 3.6 if thorn else 5.5}, "tremble": {"angle": 0.012}, "charge": {"glow": 0.8}},
		}
	live = {"by": "open", "min": 0.5, "soft": 0.2}
	shut = {"by": "swap", "max": 0.5, "soft": 0.2}
	trails = [{"name": f"ThornEmbers{k}", "at": f"Thorn{k:02d}", "dir": (0, 0, 1), "spread": 40, "speed": 1.6, "lifetime": 0.8, "rate": 5, "size": 0.34, "mat": "fxe2", "gate": live, "texture": "ember square", "reduced": "off"} for k in (1, 4, 7, 10)]
	wisps = [{"name": f"HornWisp{n}", "at": (x, -0.4, 34.9), "dir": (0, 0, 1), "spread": 22, "speed": 2.0, "lifetime": 2.0, "rate": 4, "size": 0.55, "mat": "fxe2", "gate": shut, "texture": "ember square, dull red", "reduced": "off", "note": "only while closed"} for n, x in (("L", -12.5), ("R", 12.5))]
	seal = {
		"name": "SealChains", "mesh": {"kind": "boss_seal", "size": (26.5, 12.0, 17.0), "mats": []}, "from_mesh": "BossGateClosed", "path": "fixed", "centre": SEAL_AT, "axis": (0, -1, 0),
		"tilt_gains": [{"by": "thud", "axis": (0, 1, 0), "deg": 0.8}, {"by": "tremble", "axis": (0, 1, 0), "deg": 1.6}],
		"gains": {"thud": {"axial": 0.14}, "charge": {"axial": 0.45}, "swap": {"scale": -1}},
	}
	out = sheet("gyre3", "Thorn Gyre, pass 3 (shuddering seal, thorns emerge from the seam)", pieces + [seal], trails + wisps)
	out["events"] = {"open": {**EVENT, "curves": {**EVENT["curves"], "emerge": {"shape": "ramp", "t0": 0.1, "t1": 1.0}}}}
	# the seal's own, softer heartbeat (0.4 s in, not 0.1): its chain ends stay near 2 studs a second
	out["fields"] = {**FIELDS, "thud": {"shape": "beat", "period": 4, "width": 0.1, "hits": [[0.08, 1.0], [0.3, 0.6]]}}
	out["reduced"]["slow"] = 16.0
	out["reduced"]["zero"] = out["reduced"]["zero"] + ["emerge"]
	return out


RENDITIONS = {"halo": halo, "gyre": gyre, "gyre2": gyre2, "gyre3": gyre3}
STATICS = {"gyre3": static_split}
CLIPS = {  # tag -> (event_at, frames, loop)
	"closed": (None, 96, True),
	"open": ({"open": -100.0}, 96, True),
	"transition": ({"open": 1.0}, 72, False),
}


def main():
	keys, flags = stage.args()
	if "sheets" in flags:
		for key, make in RENDITIONS.items():
			stage.sheet_only(make(), STATICS.get(key, static))
		return
	if "static" in flags:
		stage.static_still(PORTAL, "closed", static, VIEWS["hero"])
		stage.static_still(PORTAL, "open", static_open, VIEWS["hero"])
		stage.static_still(PORTAL, "closed_far", static, VIEWS["far"])
		return
	only = [k for k in keys if k in CLIPS]
	for key in [k for k in keys if k in RENDITIONS] or list(RENDITIONS):
		for tag in only or list(CLIPS):
			at, frames, loop = CLIPS[tag]
			if "smooth" in flags:  # the same clip at 24 frames a second, mp4 only
				stage.produce(PORTAL, key, RENDITIONS[key](), STATICS.get(key, static), VIEWS, frames=frames * 2, fps=24, event_at=at, tag=f"_{tag}_24fps", loop=loop, video_only=True)
				continue
			stage.produce(PORTAL, key, RENDITIONS[key](), STATICS.get(key, static), VIEWS, frames=frames, preview="preview" in flags, event_at=at, tag="_" + tag, loop=loop, write=tag == "open", n_strip=8 if loop else 12, strip_span=0.5 if tag == "open" else 1.0)


if __name__ == "__main__":
	main()
