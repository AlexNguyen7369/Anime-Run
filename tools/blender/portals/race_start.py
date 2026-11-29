"""Race Start motion drafts (goal blender-redo, br-portals): moving shards for the torii and its scanning ring
(build_plaza.hero_torii, Server/PlazaAccents). Renders only: no export, no game data. The torii is the approved mesh.
The runners leave through the gate along local +y (away from the spawn).

Renditions (-- <key>):
  slipstream  Slipstream: arrowheads and streaks pour through the gate along the running direction, today's ring kept
  gyro        Starter Gyro: three nested rings of shards tumble, lock flat into one eye ("ready"), and fire darts ("go")
  launch      Launch Gate (recommended): the gyro's lock-and-fire with the slipstream's floor arrows and streaks on its beat
  today       the gate as it is now: static, with the 14-bar ring turning (for the comparison still)
Headless: blender -b --factory-startup --python tools/blender/portals/race_start.py -- <key>... [--preview] [--smooth]
"""

import math
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import stage  # noqa: E402
from stage import bp  # noqa: E402

PORTAL = "race_start"
CZ = 9.3  # the rings' centre height (today's ring: 8.5, radius 7)
FX = {"fxg1": ("#FFC446", 1.5), "fxg2": ("#FF9638", 1.45), "fxgw": ("#FFF0B8", 1.9)}
BEAT = 4.0  # seconds between two "go"s
HOLD = 0.35  # the share of a beat the rings stay locked


def static(col):
	for n, (c, k) in FX.items():
		stage.fx_mat(n, c, k)
	m = bp.hero_torii()
	m.matrix = Matrix.Identity(4)
	# today's accents (WORLD_REDESIGN_SPEC 4.1): tie-beam and post trims; the start pad
	for s in (-1, 1):
		m.box((26, 0.1, 0.3), (0, s * 0.85, 27), "fxg1")
		m.box((0.2, 0.4, 22), (s * (12 - 1.9), 0, 14), "fxg2")
	m.box((16, 16, 0.4), (0, 0, 0.0), "pad")
	m.build(col)
	bp.add_text(col, "RACE START", Matrix.Translation(Vector((0, -0.4, 21.6))), 2.4, "gold", "Sign_RaceStart")
	stage.figure(col, (-15.5, -9, 0))


VIEWS = {
	"hero": ((-21, -35, 7.5), (0, 3, 17), 62),
	"far": ((-45, -143, 12), (0, 0, 17), 70),
}


def scan_ring():
	"""Today's ring as one rigid piece: 14 bars, radius 7, turning about its vertical diameter."""
	bars = []
	L = 2 * 7 * math.tan(math.pi / 14) + 0.05
	for i in range(14):
		a = i / 14 * 360
		bars.append({"kind": "blade", "size": (0.35, 0.35, L), "mats": ["fxg1"], "at": (7 * math.cos(math.radians(a)), 0, 7 * math.sin(math.radians(a))), "rot": (0, 90 - a + 90, 0)})
	mesh = dict(bars[0], add=bars[1:])
	return {"name": "ScanRing", "mesh": mesh, "path": "fixed", "centre": (0, 0, 8.5), "alpha": 0.75, "spin": {"axis": (0, 0, 1), "period": 8.0}}


def floor_arrows(period=2.0, gains=None, per_lane=3):
	"""Arrowheads lying on the pad and the road, sliding out through the gate and gathering speed."""
	out = []
	for lane, x in enumerate((-5.2, 0.0, 5.2)):
		for j in range(per_lane):
			out.append({
				"name": f"FloorArrow{lane * per_lane + j + 1:02d}", "mesh": {"kind": "chevron", "size": (4.6, 0.22, 4.2), "mats": ["fxgw", "fxg2"]}, "path": "stream", "from": (x, -10, 0.45), "to": (x, 30, 0.45),
				"period": period, "phase": j / per_lane + lane * 0.11, "ease": 1.7, "fade": (0.2, 0.3), "face": "path", "tilt": (0, 0, 90), "gains": gains or {},
			})
	return out


LANES = [(-9.5, 30.5), (-6.0, 31.6), (6.0, 31.6), (9.5, 30.5), (-9.0, 41.2), (9.0, 41.2), (-9.2, 16.6), (9.2, 16.6)]  # x, z


def streaks(period=4 / 3, gains=None):
	"""Thin splinters of light through the gate's own windows (between the two beams, over the top beam, in the upper
	corners of the opening), never wider than the posts: the far view's speed lines."""
	out = []
	for k, (x, z) in enumerate(LANES):
		out.append({
			"name": f"Streak{k + 1:02d}", "mesh": {"kind": "shard", "size": (0.75, 0.75, 10.0), "seed": 2, "mats": ["fxgw", "fxg1", "fxg2"], "args": {"n": 4}}, "path": "stream", "from": (x, -13, z), "to": (x, 36, z),
			"period": period, "phase": (k * 0.381) % 1, "ease": 2.0, "fade": (0.25, 0.2), "face": "path", "gains": gains or {},
		})
	return out


def slipstream():
	pieces = [scan_ring()]
	for lane, deg in enumerate((12, 51, 90, 129, 168)):  # an arch of lanes inside the opening, each plate facing the axis
		a = math.radians(deg)
		for j in range(2):
			pieces.append({
				"name": f"Arrow{lane * 2 + j + 1:02d}", "mesh": {"kind": "chevron", "size": (4.4, 0.35, 5.0), "mats": ["fxg1", "fxg2"]}, "path": "stream", "from": (8.6 * math.cos(a), -15, 9.0 + 8.4 * math.sin(a)), "to": (8.6 * math.cos(a), 24, 9.0 + 8.4 * math.sin(a)),
				"period": 2.0, "phase": j / 2 + lane * 0.2, "ease": 1.6, "fade": (0.2, 0.25), "face": "path", "tilt": (0, 0, -deg), "gains": {"surge": {"angle": 0.05, "glow": 0.5}},
			})
	pieces += floor_arrows(gains={"surge": {"angle": 0.05}}) + streaks(gains={"surge": {"angle": 0.04}})
	return {
		"portal": PORTAL, "rendition": "slipstream", "title": "Slipstream", "loop": 8.0, "fields": {"surge": {"shape": "wave", "period": 4.0}}, "states": {},
		"pieces": pieces, "emitters": [pad_sparks()], "beams": [],
		"reduced": {"slow": 4.0, "hide": [f"Streak{k + 1:02d}" for k in range(8)] + [f"Arrow{k + 1:02d}" for k in range(10)]},
	}


def pad_sparks():
	return {"name": "PadSparks", "at": (0, 0, 0.5), "box": (14, 14, 0), "dir": (0, 0.5, 1), "spread": 15, "speed": 3.5, "lifetime": 1.0, "rate": 8, "size": 0.3, "mat": "fxgw", "texture": "soft gold glint", "reduced": "off"}


def gyro_rings():
	"""Three rings of arc shards about (0, 0, CZ) in the gate's plane. Each ring's shards run round it, and the ring as a
	whole tumbles on a diameter: the field "turn" holds 0 for HOLD of each beat (all three flat, one eye), then eases
	through one whole turn; the rings take 1, -1 and 2 turns, so they are flat again together."""
	out = []
	rows = (
		("Outer", 8, 8.6, 16.0, (0, 0, 1), 1, (0.9, 0.75), ["black", "verm", "black"], 0.42),
		("Middle", 6, 6.6, -12.0, (1, 0, 0), -1, (0.8, 0.65), ["verm", "verm2", "verm"], 0.36),
		("Inner", 5, 4.7, 10.0, (0.7071, 0, 0.7071), 2, (0.6, 0.6), ["fxg1", "fxg2", "fxgw"], 0.0),
	)
	for name, n, R, period, axis, turns, (w, d), mats, inlay in rows:
		for k in range(n):
			mesh = {"kind": "arc", "size": (w, d, 0), "seed": 1, "mats": mats, "args": {"R": R, "deg": 360 / n - 11, "k": 3}}
			if inlay:
				mesh["add"] = [{"kind": "arc", "size": (inlay, d + 0.3, 0), "seed": 1, "mats": ["fxg1", "fxgw"], "args": {"R": R, "deg": 360 / n - 17, "k": 3}}]
			out.append({
				"name": f"{name}{k + 1:02d}", "mesh": mesh, "parts": 2 if inlay else 1, "path": "orbit", "centre": (0, 0, CZ), "axis": (0, -1, 0), "ref": (1, 0, 0), "radius": R, "period": period, "phase": k / n,
				"face": "centre", "gimbal": {"axis": axis}, "gains": {"turn": {"gimbal": turns}, "set": {"glow": 0.9, "radius": -0.04}, "go": {"radius": 0.1}},
			})
	return out


def darts(n=6):
	"""Fired through the eye the moment the rings let go, fanning up and out over the road: fast out, slowing, fading."""
	out = []
	for k in range(n):
		out.append({
			"name": f"Dart{k + 1:02d}", "mesh": {"kind": "shard", "size": (1.3, 1.3, 7.0), "seed": 6, "mats": ["fxgw", "fxg1", "fxg2"], "args": {"n": 4}}, "path": "stream", "from": (0, -1.0, CZ), "to": (0, 24, CZ + 3.0),
			"period": BEAT, "phase": 1 - HOLD - 0.012 * k, "ease": 0.6, "helix": {"r0": 2.0, "r1": 17.0, "turns": 0.0, "phase": -(40 + 100 * k / (n - 1)) / 360}, "fade": (0.03, 0.6), "face": "path", "spin": {"axis": (0, 0, 1), "period": 1.0, "phase": k / n},
		})
	return out


def dart_trails():
	return [{"name": f"DartTrail{k}", "at": f"Dart{k:02d}", "dir": (0, -1, 0), "spread": 25, "speed": 2.0, "lifetime": 0.5, "rate": 8, "size": 0.4, "mat": "fxgw", "texture": "soft gold glint", "reduced": "off"} for k in (1, 3, 5)]


def go_ring():
	return {"name": "GoRing", "mesh": {"kind": "band", "size": (8.6, 0.05, 0), "mats": ["fxgw"], "args": {"n": 28}}, "path": "fixed", "centre": (0, 0.6, CZ), "alpha": 0.0, "glow": 1.5, "gains": {"gor": {"scale": 0.22}, "gow": {"alpha": 0.8}}}


def beat_fields():
	return {
		"turn": {"shape": "step", "period": BEAT, "hold": HOLD},
		"set": {"shape": "window", "period": BEAT, "a": 0.05, "b": HOLD + 0.02, "e": 0.12},  # the glow that builds while locked
		"go": {"shape": "inhale", "period": BEAT, "rise": HOLD - 0.01, "full": HOLD, "release": HOLD + 0.01, "damp": 6.0, "freq": 3.0},  # the snap at release
		"gor": {"shape": "ramp", "period": BEAT, "a": HOLD, "b": HOLD + 0.2},
		"gow": {"shape": "window", "period": BEAT, "a": HOLD, "b": HOLD + 0.22, "e": 0.05},
		"surge": {"shape": "inhale", "period": BEAT, "rise": 0.02, "full": HOLD - 0.03, "release": HOLD, "damp": 3.0, "freq": 1.0},  # held back, then let go
	}


def gyro():
	return {
		"portal": PORTAL, "rendition": "gyro", "title": "Starter Gyro", "loop": 8.0, "fields": beat_fields(), "states": {},
		"pieces": gyro_rings() + darts() + [go_ring()], "emitters": [pad_sparks()], "beams": [],
		"reduced": {"slow": 4.0, "hide": ["GoRing"] + [f"Dart{k + 1:02d}" for k in range(6)], "note": "the three rings stay flat in the gate's plane and turn slowly in it; no tumble, lock or darts"},
	}


def launch():
	pull = {"surge": {"angle": -0.07}}
	return {
		"portal": PORTAL, "rendition": "launch", "title": "Launch Gate", "loop": 8.0, "fields": beat_fields(), "states": {},
		"pieces": gyro_rings() + darts() + [go_ring()] + floor_arrows(2.0, pull, 2) + streaks(4 / 3, pull), "emitters": [pad_sparks()] + dart_trails(), "beams": [],
		"reduced": {"slow": 4.0, "hide": ["GoRing"] + [f"Dart{k + 1:02d}" for k in range(6)] + [f"Streak{k + 1:02d}" for k in range(8)], "note": "rings flat and slowly turning, floor arrows at a quarter speed; no tumble, lock, darts or streaks"},
	}


def streaks2(n=6, period=4 / 3, gains=None):
	"""Pass 2 (review 2026-11-29): the streaks start at the eye of the rings and come out toward the plaza, 15 degrees
	above level, in a fan 40 degrees wide, twice as thick: they grow as they near a viewer on the spawn side instead of
	shrinking away up the road. NOTE: this is against the running direction (the darts and floor arrows still go with it)."""
	out = []
	for k in range(n):
		a = math.radians(-20 + 40 * k / (n - 1))
		up = math.radians(15 + 4 * (k % 2))
		L = 34.0
		to = (L * math.cos(up) * math.sin(a), -L * math.cos(up) * math.cos(a), CZ + L * math.sin(up))
		out.append({
			"name": f"Streak{k + 1:02d}", "mesh": {"kind": "shard", "size": (1.5, 1.5, 9.0), "seed": 2, "mats": ["fxg1", "fxgw", "fxg2"], "args": {"n": 4}}, "path": "stream", "from": (0, -0.8, CZ), "to": to,
			"period": period, "phase": (k * 0.381) % 1, "ease": 0.8, "fade": (0.12, 0.3), "face": "path", "gains": gains or {},
		})
	return out


def launch2():
	pull = {"surge": {"angle": -0.07}}
	return {
		"portal": PORTAL, "rendition": "launch2", "title": "Launch Gate, pass 2", "loop": 8.0, "fields": beat_fields(), "states": {},
		"pieces": gyro_rings() + darts() + [go_ring()] + floor_arrows(2.0, pull, 2) + streaks2(6, 4 / 3, pull), "emitters": [pad_sparks()] + dart_trails(), "beams": [],
		"reduced": {"slow": 4.0, "hide": ["GoRing"] + [f"Dart{k + 1:02d}" for k in range(6)] + [f"Streak{k + 1:02d}" for k in range(6)], "note": "rings flat and slowly turning, floor arrows at a quarter speed; no tumble, lock, darts or streaks"},
	}


def today():
	return {"portal": PORTAL, "rendition": "today", "title": "Today", "loop": 8.0, "fields": {}, "states": {}, "pieces": [scan_ring()], "emitters": [], "beams": [], "reduced": {"slow": 4.0}}


RENDITIONS = {"slipstream": slipstream, "gyro": gyro, "launch": launch, "launch2": launch2, "today": today}


def main():
	keys, flags = stage.args()
	if "sheets" in flags:
		for make in RENDITIONS.values():
			stage.sheet_only(make(), static)
		return
	for key in keys or [k for k in RENDITIONS if k != "today"]:
		if "smooth" in flags:  # the same loop at 24 frames a second, mp4 only
			stage.produce(PORTAL, key, RENDITIONS[key](), static, VIEWS, frames=192, fps=24, tag="_24fps", video_only=True)
			continue
		stage.produce(PORTAL, key, RENDITIONS[key](), static, VIEWS, preview="preview" in flags, strip_span=0.5)


if __name__ == "__main__":
	main()
