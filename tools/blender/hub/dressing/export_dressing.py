"""Export of the Sakura Dojo Hub dressing kit (design doc 4.43 items 7 and 9, WORLD_REDESIGN_SPEC 4.5; owner approved
2026-11-30 with D1 smooth canopies and bushes, D2 lantern stone, D3 SakuraBushFar). Kit pieces: one mesh each in its own
frame, placed as copies by the hub layout, so the manifest holds nothing positional but the Fx locators.

The kit's meshes and body colours are the same in both worlds (only Glow colours change, set in game), so one export serves
both: build/hub/pieces/dressing_w1/; export_manifest_w2.json points at those GLBs with World 2's Glow colours.

Headless: blender -b --factory-startup -P tools/blender/hub/dressing/export_dressing.py -- [--check]
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True

import dressing_kit as kit  # noqa: E402
import hub_export as hx  # noqa: E402
import hubkit as hk  # noqa: E402


def main():
	hk.use_world(1)
	pieces, extra = [], {}
	for key, build, _ in kit.KIT:
		m, fx = build()
		m.name = key
		pieces.append((key, m))
		extra[key] = {"Kit": True, "Fx": [{"Name": n, "At": hx.roblox(p), "Note": note} for n, p, note in fx], "Moving": []}
	rows = hx.export("dressing", 1, pieces)
	folder = hx.out_dir("dressing", 1)
	info = hx.readback(folder, rows)
	for key, m in pieces:
		if getattr(m, "cn", None):
			s = sum(i["SmoothCorners"] for i in info[key].values())
			print("SMOOTH %s: %d of its faces carry corner normals; %d GLB corners off their face normal" % (key, len(m.cn), s), flush=True)
			assert s > 0, key
	hx.manifest("dressing", 1, folder, rows, info, extra, None, dict(pieces))
	hx.shared_world("dressing", folder, rows, info, extra, lambda: hk.use_world(2), dict(pieces))


if __name__ == "__main__":
	main()
