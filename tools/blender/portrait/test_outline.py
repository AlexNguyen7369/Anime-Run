"""docs/BUGS.md portrait-outline-blobs: render_portrait.finish() must leave a gap between close parts transparent when
it is open to the outside, even if outline lies on all four sides of it along its row and column; only a hole truly
closed off from the image border goes ink ("as if behind the figure").

Run: blender -b --python tools/blender/portrait/test_outline.py   (Blender's Python has numpy; exits 1 on a failure)
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import numpy as np  # noqa: E402
import render_portrait as rp  # noqa: E402

INK_R, DIE_R, SLIVER_R = 6, 5, 2  # small radii for a small synthetic mask (the real ones are in render px x SS)
H = W = 420


def figure():
	solid = np.zeros((H, W), bool)
	# Two close parts: a left bar with a foot running under the gap, a right bar joined by a top bridge. The gap
	# between the bars (x 160-190) has outline left, right, above (bridge) and below (foot), yet it opens to the
	# outside through the 40 px gap between the right bar's end (y 260) and the foot (y 300).
	solid[80:320, 100:160] = True  # left bar
	solid[80:260, 190:250] = True  # right bar
	solid[80:110, 100:250] = True  # top bridge
	solid[300:330, 100:230] = True  # foot under the gap
	# Control: a ring whose hole is closed off from the border on every side
	solid[100:220, 290:400] = True
	solid[130:190, 320:370] = False
	return solid


def main():
	solid = figure()
	out = np.zeros((H, W, 3))
	rgba = rp.finish(out, solid, H, ink_r=INK_R, die_r=DIE_R, sliver_r=SLIVER_R)
	alpha = rgba[..., 3]
	failures = []

	gap = alpha[160:240, 172:178]  # the middle of the open gap, beyond the ink and the die of both bars
	if gap.max() > 0:
		failures.append(f"open gap between close parts is opaque: {int((gap > 0).sum())} of {gap.size} px")
	hole = rgba[155:165, 340:350]  # the middle of the ring's closed hole
	if hole[..., 3].min() < 1 or np.abs(hole[..., :3] - np.array(rp.INK)).max() > 1e-6:
		failures.append("closed hole in the ring is not ink (the behaviour kept for true pockets)")
	outside = alpha[0:40, 0:40]
	if outside.max() > 0:
		failures.append("background corner is not transparent")

	for f in failures:
		print("FAIL " + f, flush=True)
	print(f"[OUTLINE_TEST] {'PASS' if not failures else 'FAIL'} checks=3 failed={len(failures)}", flush=True)
	sys.exit(1 if failures else 0)


main()
