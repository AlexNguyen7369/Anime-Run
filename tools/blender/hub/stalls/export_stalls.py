"""Export of the Sakura Dojo Hub merchant stalls (design doc 4.43 item 6, WORLD_REDESIGN_SPEC 4.5 "Stalls"; owner approved
2026-11-30). build_stalls.pieces(): each stall body, and its moving parts as their own keys (<Stall>_Move_<what>) in the
stall's frame. Keepers are roster rigs and are not exported.

Meshes and body colours are the same in both worlds (only the Glow colours change, set in game: trim_gold cyan in World 2),
so one export serves both: build/hub/pieces/stalls_w1/; export_manifest_w2.json points at those GLBs.

Headless: blender -b --factory-startup -P tools/blender/hub/stalls/export_stalls.py -- [--check]
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "dressing"))
sys.dont_write_bytecode = True

import build_stalls as bs  # noqa: E402
import hub_export as hx  # noqa: E402

MOTION = {  # build_stalls' notes (owner decision 4: both stop under REDUCED EFFECTS / Reduced Motion, client)
	"Move_AuraRing": "turns slowly behind the keeper",
	"Move_FloatGem": "bobs and turns over its stand at the counter's right end",
}


def centre(row):
	ps = row["Parts"].values()
	return [round((min(p["Center"][j] - p["Size"][j] / 2 for p in ps) + max(p["Center"][j] + p["Size"][j] / 2 for p in ps)) / 2, 3) for j in range(3)]


def colours(world):
	bs.bp.PAL.update(bs.dm.PAL)
	bs.bp.PAL.update(bs.PAL)
	bs.bp.GLOW.update(bs.dm.GLOW)
	bs.bp.GLOW.update(bs.GLOW)
	if world == 2:
		bs.bp.GLOW.update(bs.W2_GLOW)


def main():
	colours(1)
	pieces = bs.pieces()
	fx = {bs.KEYS[n]: bs.make(n)[2] for n in bs.ORDER}
	rows = hx.export("stalls", 1, pieces)
	folder = hx.out_dir("stalls", 1)
	info = hx.readback(folder, rows)
	extra = {}
	for name in bs.ORDER:
		key = bs.KEYS[name]
		moving = [k for k in rows if k.startswith(key + "_Move_")]
		extra[key] = {
			"Fx": [{"Name": n, "At": hx.roblox(p), "Note": note} for n, p, note in fx[key]],
			"Moving": [{"Key": k, "Pivot": centre(rows[k]), "Motion": MOTION[k[len(key) + 1 :]]} for k in moving],
			"Keeper": bs.KEEP[name][0],
		}
		for k in moving:
			extra[k] = {"MovingPartOf": key, "Pivot": centre(rows[k]), "Note": "its own mesh in the stall's frame; the client moves it (off under REDUCED EFFECTS / Reduced Motion)"}
	hx.manifest("stalls", 1, folder, rows, info, extra, None, dict(pieces))
	hx.shared_world("stalls", folder, rows, info, extra, lambda: colours(2), dict(pieces))


if __name__ == "__main__":
	main()
