#!/usr/bin/env python3
# Uploads Big Raga's arena B meshes of build/arena/raga_b (export_raga_arena_b.py) as Model assets under the owner's account,
# on the pattern of tools/blender/plaza/upload_pieces.py and the Golden King's A3 uploader: its own ledger (raga_b_assets.json)
# and a generated table, src/late/BossRagaArena/BossRagaArenaAssets.luau, a child of his arena's late table (design doc 7 "Join
# size": asset ids never in Shared, so they do not reach a client at join). Asset 0: not uploaded, the builder draws a stand-in.
#   python3 tools/blender/arena/upload_raga_arena_b.py [key ...] [--dry | --registry | --upload [--images]]
# Default is --dry: it lists what would be sent and writes nothing. --registry writes the table without uploading.
# --upload sends the meshes; the 3 drawn images only with --images as well (assetType "Image": not tried yet from this repo).
# The owner's approval (2026-11-29) covers uploads only after the Studio check with stand-ins is green: do not pass --upload before.
# Keys: only those (default: all). A key whose hash is in the ledger is not sent again. An id enters the table only once its
# ledger row is Reviewed (BIOME_ENVIRONMENT_SPEC 4.1 step 3): sign raga_b_assets.json, then --registry.
# Everything is read and checked, and the table rendered to text, before the first upload.
# ROBLOX_OPEN_CLOUD_KEY + ROBLOX_CREATOR_ID required to upload. Self-check (no network): --self-test
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "plaza"))
import upload_plaza as up  # noqa: E402

LAYOUT = os.path.join(HERE, "raga_b_layout.json")
LEDGER = os.path.join(HERE, "raga_b_assets.json")
FOLDER = os.path.join(up.REPO, "build", "arena", "raga_b")
TABLE = os.path.join(up.REPO, "src", "late", "BossRagaArena", "BossRagaArenaAssets.luau")  # a child of his late table: ids stay late data
TRIS_MAX, PIECES_MAX, MESH_TRIS_MAX, LIGHTS_MAX, PUFFS_MAX, CLOUD_TRIS_MAX = 100000, 200, 20000, 12, 580, 60000


def load(layout_path=LAYOUT, folder=FOLDER):
	"""The table, checked: budgets, every placed mesh known, the build folder's table the same one, every file there."""
	t = json.load(open(layout_path))
	built = os.path.join(folder, "layout.json")
	if not os.path.exists(built) or json.load(open(built)) != t:
		raise SystemExit("build/arena/raga_b is not this table's export: run export_raga_arena_b.py")
	check(t)
	for key in t["Meshes"]:
		path = os.path.join(folder, key + ".glb")
		if not os.path.exists(path) or os.path.getsize(path) == 0:
			raise SystemExit("%s: no GLB" % key)
	for key, row in t["Images"].items():
		if not os.path.exists(os.path.join(folder, row["File"])):
			raise SystemExit("%s: no image" % key)
	return t


def check(t):
	"""Returns (mesh triangles, cloud triangles) placed."""
	meshes, placed = t["Meshes"], t["Placed"]
	for key, m in meshes.items():
		if not (m.get("Hash") and len(m.get("Size", ())) == 3 and len(m.get("Center", ())) == 3 and 0 < m.get("Tris", 0) <= MESH_TRIS_MAX and m.get("Kind") in ("mesh", "glow", "cloud")):
			raise SystemExit("%s: incomplete row or over %d triangles" % (key, MESH_TRIS_MAX))
		if max(m["Size"]) >= 2048:
			raise SystemExit("%s: wider than a MeshPart may be" % key)
		if m.get("Texture") and m["Texture"] not in t["Images"]:
			raise SystemExit("%s: unknown image %s" % (key, m["Texture"]))
		if m["Kind"] != "mesh" and not m.get("Glow"):
			raise SystemExit("%s: a glow or cloud mesh without its Glow row" % key)
	for p in placed:
		if p["Mesh"] not in meshes or len(p["CFrame"]) != 12:
			raise SystemExit("%s: bad placement" % p["Name"])
		if p["CanCollide"] or p["CanTouch"] or p["CanQuery"]:
			raise SystemExit("%s: a mesh piece collides" % p["Name"])
		if p["CastShadow"] and meshes[p["Mesh"]]["Module"].startswith(("Lm", "WingPylon", "Island")):
			raise SystemExit("%s: a landmark, pylon or island casts a shadow" % p["Name"])
	tris = sum(meshes[p["Mesh"]]["Tris"] for p in placed if meshes[p["Mesh"]]["Kind"] != "cloud")
	cloud = sum(meshes[p["Mesh"]]["Tris"] for p in placed if meshes[p["Mesh"]]["Kind"] == "cloud")
	b = t["Budget"]
	if tris > TRIS_MAX or len(placed) > PIECES_MAX or len(t["Lights"]) > LIGHTS_MAX or b["Puffs"] > PUFFS_MAX or cloud > CLOUD_TRIS_MAX:
		raise SystemExit("over budget: %d triangles, %d cloud triangles, %d pieces, %d lights, %d puffs" % (tris, cloud, len(placed), len(t["Lights"]), b["Puffs"]))
	if len({p["Name"] for p in placed}) != len(placed):
		raise SystemExit("a piece name is used twice")
	if abs(t["Rail"]["OuterHeight"] - 1.2) > 1e-6:
		raise SystemExit("the outer rail is not 1.2 studs")
	p2 = t["Lighting"]["Phase2"]["SkyTint"]
	if not p2[0] <= p2[1] <= p2[2]:
		raise SystemExit("Phase 2's grade carries a red tint")
	return tris, cloud


def lua(v):
	if v is None:
		return "nil"
	if isinstance(v, bool):
		return "true" if v else "false"
	if isinstance(v, str):
		return json.dumps(v)
	if isinstance(v, (int, float)):
		return "%d" % v if isinstance(v, int) else ("%.4f" % v).rstrip("0").rstrip(".")  # %d: a 15-digit asset id, never 1.2e+14
	if isinstance(v, list):
		return "{ %s }" % ", ".join(lua(x) for x in v) if v else "{}"
	return "{ %s }" % ", ".join("%s = %s" % (k if k.isidentifier() else "[%s]" % json.dumps(k), lua(x)) for k, x in v.items() if x is not None and not k.endswith("Note"))


def asset(ledger, key, row):
	got = ledger.get(key, {})
	return got["Asset"] if got.get("Hash") == row["Hash"] and got.get("Reviewed") else 0


def table(t, ledger):
	out = [
		"--!nonstrict",
		"-- Generated by tools/blender/arena/upload_raga_arena_b.py from tools/blender/arena/raga_b_layout.json (Big Raga's sky arena,",
		"-- rendition B, owner 2026-11-30). Do not edit by hand. Asset 0: not uploaded, the builder draws a stand-in box (none for a",
		"-- BandEdge mesh). Studs, relative to the arena centre on the deck; a mesh's origin is its box centre. ImportTurn: a real",
		"-- mesh's CFrame is multiplied by CFrame.Angles(0, math.pi, 0) (Open Cloud's GLB import turns the geometry), a stand-in's",
		"-- not. Kind: mesh (vertex colour or one image), glow (Neon, its Glow row) or cloud. Big Raga's late data.",
		"return {",
		"\tImportTurn = %s," % lua(t["ImportTurn"]),
		"\tBudget = %s," % lua(t["Budget"]),
		"\tLaneBand = %s," % lua({k: v for k, v in t["LaneBand"].items() if k not in ("EdgeReach", "Source")}),
		"\tRail = %s," % lua(t["Rail"]),
		"\tPalette = %s," % lua(t["Palette"]),
		"\tImages = {",
	]
	for key, row in sorted(t["Images"].items()):
		out.append("\t\t%s = { Asset = %s, Hash = %s, Repeats = %s }," % (key, asset(ledger, "Image_" + key, row), lua(row["Hash"]), lua(row.get("Repeats"))))
	out.extend(["\t},", "\tMeshes = {"])
	for key, m in sorted(t["Meshes"].items()):
		row = {"Asset": asset(ledger, key, m), "Hash": m["Hash"], "Tris": m["Tris"], "Kind": m["Kind"], "Texture": m.get("Texture"), "Glow": m.get("Glow"), "StandIn": m.get("StandIn"), "BandEdge": m.get("BandEdge"), "DoubleSided": m["DoubleSided"]}
		out.append("\t\t%s = { %s, Size = %s, Center = %s }," % (key, lua(row)[2:-2], up.v3(m["Size"]), up.v3(m["Center"])))
	out.extend(["\t},", "\tPlaced = {"])
	for p in t["Placed"]:
		out.append("\t\t{ Name = %s, Mesh = %s, CFrame = CFrame.new(%s), CastShadow = %s }," % (lua(p["Name"]), lua(p["Mesh"]), ", ".join("%g" % x for x in p["CFrame"]), lua(p["CastShadow"])))
	out.append("\t},")
	for name in ("Primitives", "FarPuffs", "Colliders", "Lights"):
		out.append("\t%s = {" % name)
		out.extend("\t\t%s," % lua(row) for row in t[name])
		out.append("\t},")
	out.append("\tLightPool = %s," % lua(t["LightPool"]))
	out.append("\tLighting = {")
	for phase in ("Phase1", "Phase2"):
		out.append("\t\t%s = {" % phase)
		out.extend("\t\t\t%s = %s," % (k, lua(v)) for k, v in t["Lighting"][phase].items())
		out.append("\t\t},")
	out.extend(["\t},", "\tEffects = {"])
	fx = t["Effects"]
	for name in ("Flames", "Falls", "Mist"):
		out.append("\t\t%s = {" % name)
		out.extend("\t\t\t%s," % lua(row) for row in fx[name])
		out.append("\t\t},")
	out.append("\t\tRiseBeam = %s," % lua(fx["RiseBeam"]))
	out.append("\t\tSeal = %s," % lua(fx["Seal"]))
	out.extend(["\t},", "}\n"])
	return "\n".join(out)


def wanted(t, ledger, names, images):
	"""[(ledger key, kind, file, row)] still to send."""
	rows = [(k, "Mesh", k + ".glb", m) for k, m in sorted(t["Meshes"].items())]
	rows += [("Image_" + k, "Image", r["File"], r) for k, r in sorted(t["Images"].items())]
	unknown = [n for n in names if n not in {r[0] for r in rows}]
	if unknown:
		raise SystemExit("unknown: %s" % ", ".join(unknown))
	return [r for r in rows if (r[0] in names if names else images or r[1] == "Mesh") and ledger.get(r[0], {}).get("Hash") != r[3]["Hash"]]


def send(key, kind, path):
	req = {
		"assetType": "Model" if kind == "Mesh" else "Image",
		"displayName": "AnimeRun_RagaArena_" + key,
		"description": "Anime Run arena " + kind.lower(),
		"creationContext": {"creator": {"userId": os.environ["ROBLOX_CREATOR_ID"]}},
	}
	op = up.curl("-X", "POST", up.API + "assets", "--form-string", "request=" + json.dumps(req), "-F", "fileContent=@%s;type=%s" % (path, "model/gltf-binary" if kind == "Mesh" else "image/png"))
	if "path" not in op:
		raise RuntimeError("%s: %s" % (key, op))
	for _ in range(60):
		time.sleep(3)
		st = up.curl(up.API + op["path"])
		if st.get("done"):
			if "response" not in st:
				raise RuntimeError("%s: %s" % (key, st))
			return st["response"]["assetId"]
	raise RuntimeError("%s: timed out %s" % (key, op["path"]))


def self_test():
	mesh = {"Hash": "h", "Tris": 10, "Size": [1, 2, 3], "Center": [0, 1, 0], "Colors": ["marble"], "StandIn": "#FFFFFF", "DoubleSided": False, "Kind": "mesh", "Module": "Ring"}
	place = {"Name": "A", "Mesh": "A", "CFrame": [0] * 12, "CastShadow": True, "CanCollide": False, "CanTouch": False, "CanQuery": False}
	light = {"Phase1": {"Name": "Sunset"}, "Phase2": {"SkyTint": [0.13, 0.22, 0.9]}}
	t = {"ImportTurn": True, "Budget": {"Puffs": 455}, "LaneBand": {"InnerRadius": 550}, "Rail": {"OuterHeight": 1.2}, "Palette": {}, "Images": {"laneA": {"File": "images/laneA.png", "Hash": "i"}},
		"Meshes": {"A": mesh, "B": dict(mesh, Hash="b", Texture="laneA"), "C": dict(mesh, Hash="c", Kind="cloud", Glow={"Color": "#9A78C0"})},
		"Placed": [place, dict(place, Name="B", Mesh="B"), dict(place, Name="C", Mesh="C")], "Primitives": [], "FarPuffs": [], "Colliders": [], "Lights": [], "LightPool": {}, "Lighting": light,
		"Effects": {"Flames": [], "Falls": [], "Mist": [], "RiseBeam": {}, "Seal": {}}}
	assert check(t) == (20, 10)
	assert [r[0] for r in wanted(t, {}, [], False)] == ["A", "B", "C"]
	assert [r[0] for r in wanted(t, {}, [], True)] == ["A", "B", "C", "Image_laneA"]
	assert [r[0] for r in wanted(t, {"A": {"Hash": "h", "Asset": 7}}, [], False)] == ["B", "C"]
	assert [r[0] for r in wanted(t, {}, ["Image_laneA"], False)] == ["Image_laneA"]
	assert "Asset = 7," in table(t, {"A": {"Hash": "h", "Asset": 7, "Reviewed": "x"}})
	assert "Asset = 114582233960896," in table(t, {"A": {"Hash": "h", "Asset": 114582233960896, "Reviewed": "x"}}), "an id keeps every digit"
	assert "Asset = 7," not in table(t, {"A": {"Hash": "h", "Asset": 7}}), "an unreviewed id is never used"
	assert "Asset = 7," not in table(t, {"A": {"Hash": "old", "Asset": 7, "Reviewed": "x"}}), "a stale id is never used"
	bad = (
		dict(t, Placed=[dict(place, CanCollide=True)]), dict(t, Placed=[place] * 201), dict(t, Meshes=dict(t["Meshes"], A=dict(mesh, Tris=20001))), dict(t, Placed=[dict(place, Mesh="X")]),
		dict(t, Meshes=dict(t["Meshes"], A=dict(mesh, Module="LmTemple"))), dict(t, Rail={"OuterHeight": 5}), dict(t, Lighting=dict(light, Phase2={"SkyTint": [0.6, 0.2, 0.1]})),
		dict(t, Budget={"Puffs": 581}), dict(t, Lights=[{}] * 13), dict(t, Meshes=dict(t["Meshes"], A=dict(mesh, Size=[2048, 1, 1]))),
	)
	for b in bad:
		try:
			check(b)
		except SystemExit:
			continue
		raise AssertionError("a bad table passed")
	try:
		wanted(t, {}, ["X"], False)
	except SystemExit:
		return print("self-test ok")
	raise AssertionError("an unknown key passed")


def main():
	argv = sys.argv[1:]
	if "--self-test" in argv:
		return self_test()
	modes = [a for a in ("--dry", "--registry", "--upload") if a in argv]
	if len(modes) > 1:
		raise SystemExit("one of --dry, --registry, --upload")
	mode = modes[0] if modes else "--dry"
	t = load()
	ledger = json.load(open(LEDGER)) if os.path.exists(LEDGER) else {}
	todo = wanted(t, ledger, [a for a in argv if not a.startswith("--")], "--images" in argv or mode == "--dry")
	text = table(t, ledger)  # fails here, not after an upload
	size = 0
	for key, kind, name, row in todo:
		n = os.path.getsize(os.path.join(FOLDER, name))
		size += n
		print("WOULD UPLOAD" if mode == "--dry" else "UPLOAD", kind, key, n, "bytes", ("%d tris" % row["Tris"]) if kind == "Mesh" else "%dx%d" % (row["Width"], row["Height"]), row["Hash"])
	b = t["Budget"]
	print("%s: %d meshes and %d images to send, %d bytes; table: %d placed pieces, %d mesh and %d cloud triangles, %d lights, %d puffs; generated table %d bytes -> %s" % (
		mode[2:].upper(), sum(1 for r in todo if r[1] == "Mesh"), sum(1 for r in todo if r[1] == "Image"), size, b["Pieces"], b["Triangles"], b["CloudTriangles"], b["Lights"], b["Puffs"], len(text), os.path.relpath(TABLE, up.REPO)))
	if mode == "--dry":
		return print("DRY: nothing sent, nothing written")
	if mode == "--upload":
		for name in ("ROBLOX_OPEN_CLOUD_KEY", "ROBLOX_CREATOR_ID"):
			if not os.environ.get(name):
				raise SystemExit(name + " is not set")
	os.makedirs(os.path.dirname(TABLE), exist_ok=True)
	if mode == "--upload":
		for key, kind, name, row in todo:
			ledger[key] = {"Hash": row["Hash"], "Asset": send(key, kind, os.path.join(FOLDER, name)), "Lane": "B", "Kind": kind}
			if kind == "Mesh":
				ledger[key]["Tris"] = row["Tris"]
			with open(LEDGER, "w") as f:
				json.dump(ledger, f, indent=1, sort_keys=True)
			print("UPLOADED", key, ledger[key]["Asset"], flush=True)
		text = table(t, ledger)
	with open(TABLE, "w") as f:
		f.write(text)
	print("TABLE", len(t["Meshes"]), "meshes; NOT REVIEWED:", [k for k in ledger if "Reviewed" not in ledger[k]])


if __name__ == "__main__":
	main()
