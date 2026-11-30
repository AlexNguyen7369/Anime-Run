"""Export of the Sakura Dojo Hub boards set (design doc 4.43 items 2 and 3, WORLD_REDESIGN_SPEC 4.5; owner approved
2026-11-30): the 3 leaderboards, their 3 panels and plinth, the 3 gamepass pedestals, their 3 Move_Aura hoops and the wall.

Runs build_boards.main() with its renders, panel mocks and review stats switched off and its --export step captured, so the
pieces are exactly the builder's. World 2 changes body colours (roof slate, plaque field), so it is exported too; only the
pieces that use a changed colour keep a World 2 GLB (build/hub/pieces/boards_w2/), the rest point at World 1's.

Headless: blender -b --factory-startup -P tools/blender/hub/boards/export_boards.py -- --world 1|2 [--check]
World 1 must run before World 2 (World 2 compares its pieces with World 1's manifest).
"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "dressing"))
sys.dont_write_bytecode = True

import build_boards as bb  # noqa: E402  (reads --world from sys.argv)
import hub_export as hx  # noqa: E402

PX = 90  # build_boards.main: the pedestal set stands 90 studs along x in its scene; the manifest uses the row's own frame


def capture():
	got = {}

	def export(pieces, _folder):
		got["pieces"] = [(key, m, m.matrix.copy()) for key, m, _ in pieces]

	bb.export = export
	bb.shots = lambda *a, **k: None
	bb.mock_panel = lambda *a, **k: None
	bb.dress_panel = lambda *a, **k: None
	bb.OUT = os.path.join(bb.ROOT, "build", "hub", "tmp_boards")  # the review stats_w<n>.json, kept out of assets
	bb.ARGS = [a for a in bb.ARGS if a != "--export"] + ["--export", "-"]
	bb.main()
	return got["pieces"]


def owner(fx):
	"""(piece key, offset of that piece in the set scene) of an Fx locator."""
	for bid, _, _ in bb.BOARDS:
		if fx.endswith("_" + bid):
			return "Board_" + bid
	if fx.startswith(("Fx_LanternGlow", "Fx_PlaqueGlint")):
		return "LeaderboardPlinth"
	if fx.startswith("Fx_AuraShimmer"):
		return "GamepassPedestal" + fx[-1]
	return "GamepassWall"


def main():
	world = bb.WORLD
	captured = capture()
	place = {key: mat.translation.copy() for key, _, mat in captured}
	pieces = []
	for key, m, _ in captured:
		m.matrix = bb.Matrix.Identity(4)
		pieces.append((key, m))
	bb.bpy.context.scene.render.image_settings.file_format = "PNG"  # piece_export --check reads its renders back as PNG
	rows = hx.export("boards", world, pieces)
	folder = hx.out_dir("boards", world)
	extra = {}
	for key, _ in pieces:
		t = place[key]
		row = "GamepassRow" if key.startswith(("Gamepass", "Move_Aura")) else "LeaderboardRow"
		at = (t.x - PX, t.y, t.z) if row == "GamepassRow" else (t.x, t.y, t.z)
		extra[key] = {"Placement": {"Row": row, "At": hx.roblox(at)}, "Fx": [], "Moving": []}
		if key.startswith("Move_Aura"):
			extra[key].update(MovingPartOf="GamepassPedestal" + key[-1], Pivot=[0, 0, 0], Note="origin at the hoop centre, 4.3 above the ground; the client spins it slowly")
			extra["GamepassPedestal" + key[-1]]["Moving"].append({"Key": key, "Pivot": hx.roblox((0, 0, 4.3))})
		if key.startswith("Panel_"):
			extra[key]["Note"] = "flat cream part (#F6ECD2) for the SurfaceGui 'Board' (Face Front); can be a plain Part of the same size"
	for name, (loc, what) in bb.FX.items():
		key = owner(name)
		t = place[key]
		local = (loc[0] - t.x, loc[1] - t.y, loc[2] - t.z)
		extra[key]["Fx"].append({"Name": name, "At": hx.roblox(local), "Note": what})
	shared = None
	if world == 2:
		m1 = json.load(open(os.path.join(hx.ROOT, "assets", "hub_pieces", "boards", "export_manifest_w1.json")))
		shared = {}
		for key, m in pieces:
			if hx.body_hex(m) == m1["Pieces"][key]["BodyColours"]:  # Glow colours are set in game, not in the GLB
				shared[key] = m1["Pieces"][key]["File"]
				os.remove(os.path.join(folder, key + ".glb"))
		path = os.path.join(folder, "hub_boards.json")
		with open(path, "w") as f:
			json.dump({k: v for k, v in rows.items() if k not in shared}, f, indent=1)
		print("WORLD2 own GLBs:", sorted(k for k in rows if k not in shared), "shared with World 1:", len(shared), flush=True)
	own = {k: v for k, v in rows.items() if not shared or k not in shared}
	info = hx.readback(folder, own)
	hx.manifest("boards", world, folder, rows, info, extra, shared, dict(pieces))


if __name__ == "__main__":
	main()
