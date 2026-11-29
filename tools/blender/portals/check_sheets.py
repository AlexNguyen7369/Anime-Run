"""Replays every motion sheet in tools/blender/portals/motion with motion.py alone (no Blender): proof that the JSON holds
all a client needs. Prints counts against the yardstick budget, the loop seam, the space the pieces sweep and their top speed.
Run: python3 tools/blender/portals/check_sheets.py
"""

import glob
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import motion  # noqa: E402

BUDGET = {"pieces": 40, "emitters": 14, "particles": 400}  # WORLD2_SPEC "Budget" per track, borrowed as a yardstick


def seam(sheet, event_at=None):
	"""Distance between the picture at t = loop and at t = 0 (a ring of twin pieces may have turned one place)."""
	L = sheet["loop"]
	e0, e1 = motion.env(sheet, 0.0, None, event_at), motion.env(sheet, L, None, event_at)
	key = lambda p: json.dumps(p["mesh"], sort_keys=True)
	start = [(key(p), motion.pose(p, 0.0, e0)) for p in sheet["pieces"]]
	worst = 0.0
	for p in sheet["pieces"]:
		b = motion.pose(p, L, e1)
		worst = max(worst, min(math.dist(a[0], b[0]) + abs(a[2][0] - b[2][0]) for k, a in start if k == key(p)))
	return worst


def main():
	ok = True
	for path in sorted(glob.glob(os.path.join(HERE, "motion", "*.json"))):
		with open(path) as f:
			sheet = json.load(f)
		c = sheet["counts"]
		modes = [("", None)]
		if "events" in sheet:
			modes = [(" closed", None), (" open", {n: -100.0 for n in sheet["events"]})]
		for label, at in modes:
			lo, hi, fast = motion.extent(sheet, None, at)
			s = seam(sheet, at)
			over = [k for k, v in BUDGET.items() if c[k] > v]
			ok = ok and s < 1e-6 and not over
			print(f"{os.path.basename(path)}{label}: pieces {c['pieces']} parts {c.get('mesh_parts', '?')} tris {c['triangles']} emitters {c['emitters']} particles {c['particles']} | seam {s:.4f} | x {lo[0]}..{hi[0]} y {lo[1]}..{hi[1]} z {lo[2]}..{hi[2]} | top speed {fast} studs/s" + (f" | OVER {over}" if over else ""))
		slow = motion.reduced(sheet)
		lo, hi, fast = motion.extent(slow, None, modes[-1][1], step=0.4)
		print(f"    reduced: pieces {len([p for p in slow['pieces'] if not p.get('from_mesh')])}, emitters 0, top speed {fast} studs/s")
	sys.exit(0 if ok else 1)


if __name__ == "__main__":
	main()
