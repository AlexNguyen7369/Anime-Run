"""Export of the Sakura Dojo Hub gates set (design doc 4.43 items 1, 8, 9 and 11, WORLD_REDESIGN_SPEC 4.5; owner approved
2026-11-30, G1: the 26,000 budget counts new geometry only). New geometry only: RaceStartPagoda, BossTerrace,
WorldPortalTerrace. The approved gates standing on the terraces (BossGate*, WorldGate*) and the gyro rings are already
uploaded pieces and are not exported again.

Meshes and body colours are the same in both worlds (only the Glow colours change, set in game: Glow_h_neon cyan in World 2),
so one export serves both: build/hub/pieces/gates_w1/; export_manifest_w2.json points at those GLBs.

Headless: blender -b --factory-startup -P tools/blender/hub/gates/export_gates.py -- [--check]
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "dressing"))
sys.dont_write_bytecode = True

import hub_export as hx  # noqa: E402
import hubkit as hk  # noqa: E402
import pagoda  # noqa: E402
import terraces  # noqa: E402


def main():
	hk.use_world(1)
	pieces, extra = [], {}
	p, fx = pagoda.build()
	p.name = "RaceStartPagoda"
	pieces.append(("RaceStartPagoda", p))
	extra["RaceStartPagoda"] = {
		"Fx": [{"Name": n, "At": hx.roblox(a), "Note": t} for n, a, t in fx],
		"Moving": [],
		"Sign": {"Text": pagoda.SIGN["Text"], "At": hx.roblox(pagoda.SIGN["At"]), "Note": "game text (SurfaceGui or the existing sign) on the board's front; not in the mesh"},
		"Context": "the approved gyro rings (race_start portal motion) stand in the opening; not part of this mesh",
	}
	for key, make in (("BossTerrace", terraces.boss_terrace), ("WorldPortalTerrace", terraces.world_terrace)):
		m, fx, place, foot = make()
		m.name = key
		pieces.append((key, m))
		gate = {"BossTerrace": "BossGateClosed / BossGateOpen", "WorldPortalTerrace": "WorldGateLocked / WorldGateOpen"}[key]
		top = (terraces.BOSS if key == "BossTerrace" else terraces.WORLD)["TOP"]
		extra[key] = {
			"Fx": [{"Name": n, "At": hx.roblox(a), "Note": t} for n, a, t in fx],
			"Moving": [],
			"StairFoot": hx.roblox((0, foot, 0)),
			"Gate": {"Keys": gate, "At": hx.roblox((0, 0, top)), "Note": "the approved gate mesh stands whole on the top, unchanged (already uploaded)"},
			"KitCopies": [{"Key": k, "At": hx.roblox((x, y, z)), "YawDegAboutY": round(yaw * 57.29578, 1)} for k, x, y, z, yaw in place],
		}
	rows = hx.export("gates", 1, pieces)
	folder = hx.out_dir("gates", 1)
	info = hx.readback(folder, rows)
	hx.manifest("gates", 1, folder, rows, info, extra, None, dict(pieces))
	hx.shared_world("gates", folder, rows, info, extra, lambda: hk.use_world(2), dict(pieces))


if __name__ == "__main__":
	main()
