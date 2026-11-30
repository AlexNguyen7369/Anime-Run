"""Expected poses for the in-game portal motion tests (design doc 4.48, docs/PORTAL_MOTION_SPEC.md), from motion.py alone.

Writes tools/lune/portal_motion_fixture.json, read by tools/lune/portal_motion_test.luau (Client/PortalMotion against the
reference). A pose row is [sheet, mode ("play" or "reduced"), piece, t, near (or -1: no state given), open's start time
(or false: not begun), px, py, pz, qw, qx, qy, qz, sx, sy, sz, glow, alpha], already in Roblox's frame: position
(x, z, -y), quaternion (w, x, z, -y) (the sheet's turn conjugated by the frame change, so a mesh's long axis, sheet-local
+z, is the CFrame's UpVector), scale in the CFrame's local axes (sheet-local x, z, y). Rows name their piece, so a Reduced
sheet (hidden pieces removed) is looked up by name.
Run: python3 tools/blender/portals/portal_motion_fixture.py
"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import motion  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "tools", "lune", "portal_motion_fixture.json")
PICKS = ["world_portal_tidal3", "race_start_gyro", "boss_gate_gyre3", "boss_gate_gyre2"]

# Sample times away from every jump (saw, ramp ends, the swap at 1.2 s)
TIMES = [0.37, 2.113]
CHANGE = [0.5, 0.95, 1.33, 1.61, 2.27]  # seconds since the Boss Gate's open turned true (the charge-in, the burst)
LONG_OPEN = -100.0  # the open event began long ago: the open loop


def r(x):
	return round(x, 5)


def row(sheet_name, mode, p, t, states, event_at, e):
	pos, q, sc, glow, alpha = motion.pose(p, t, e)
	w, x, y, z = q
	near = (states or {}).get("near", -1)
	opened = (event_at or {}).get("open", False)
	return [sheet_name, mode, p["name"], t, near, opened, r(pos[0]), r(pos[2]), r(-pos[1]), r(w), r(x), r(z), r(-y), r(sc[0]), r(sc[2]), r(sc[1]), r(glow), r(alpha)]


def poses(out, name, mode, sheet, times, states=None, event_at=None):
	for t in times:
		e = motion.env(sheet, t, states, event_at)
		for p in sheet["pieces"]:
			out.append(row(name, mode, p, t, states, event_at, e))


def emission(sheet, em, t, event_at):
	"""Client/PortalMotion.Emission: the emitter's rate multiplier, the gate of stage.py (1 without a gate)."""
	g = em.get("gate")
	if not g:
		return 1.0
	v = motion.env(sheet, t, None, event_at).get(g["by"], 0.0)
	if "min" in g:
		return motion.smooth((v - g["min"]) / g.get("soft", 0.1))
	return motion.smooth((g["max"] - v) / g.get("soft", 0.1))


def main():
	rows, emits = [], []
	for name in PICKS:
		with open(os.path.join(HERE, "motion", name + ".json")) as f:
			sheet = json.load(f)
		events = "events" in sheet
		poses(rows, name, "play", sheet, TIMES)
		if "near" in sheet.get("states", {}):
			poses(rows, name, "play", sheet, [1.234], {"near": 1.0})
		if events:
			poses(rows, name, "play", sheet, [3.71], None, {"open": LONG_OPEN})
			poses(rows, name, "play", sheet, CHANGE, None, {"open": 0.0})
		slow = motion.reduced(sheet)
		poses(rows, name, "reduced", slow, [9.3])
		if events:
			poses(rows, name, "reduced", slow, [9.3], None, {"open": LONG_OPEN})
			poses(rows, name, "reduced", slow, [0.5, 1.5], None, {"open": 0.0})
		# An emission row is [sheet, emitter index (1-based), emitter name, t, open's start time (or false), rate multiplier]
		for i, em in enumerate(sheet.get("emitters", [])):
			for t, at in [(0.37, None), (2.113, None)] + ([(0.37, {"open": LONG_OPEN})] + [(tau, {"open": 0.0}) for tau in CHANGE] if events else []):
				emits.append([name, i + 1, em["name"], t, (at or {}).get("open", False), r(emission(sheet, em, t, at))])
	with open(OUT, "w") as f:
		json.dump({"source": "tools/blender/portals/motion.py", "poses": rows, "emission": emits}, f, separators=(",", ":"))
		f.write("\n")
	print(f"{OUT}: {len(rows)} poses, {len(emits)} emission rows")


if __name__ == "__main__":
	main()
