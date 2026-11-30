#!/usr/bin/env python3
# Uploads the Elf Mage's arena C meshes of build/arena/mage_c (export_mage_arena_c.py) as Model assets under the owner's account,
# on the pattern of upload_king_arena_a3.py: its own ledger (mage_c_assets.json) and a generated table,
# src/late/BossMageArena/BossMageArenaAssets.luau, a child of her late table (design doc 7 "Join size": ids never in Shared).
#   python3 tools/blender/arena/upload_mage_arena_c.py [key ...] [--dry | --registry | --upload [--images]]
# Default is --dry: it lists what would be sent and writes nothing. --registry writes the table without uploading.
# --upload sends the meshes; the drawn images only with --images as well.
# The owner's approval covers uploads only after the Studio check with stand-ins is green: do not pass --upload before.
# Keys: only those (default: all). A key whose hash is in the ledger is not sent again. An id enters the table only once its
# ledger row is Reviewed (BIOME_ENVIRONMENT_SPEC 4.1 step 3): sign mage_c_assets.json, then --registry.
# Everything is read and checked (budget, lane band read again from src/shared/BossArenaConfig.luau), and the table rendered to
# text, before the first upload. ROBLOX_OPEN_CLOUD_KEY + ROBLOX_CREATOR_ID required to upload. Self-check (no network): --self-test
import json
import math
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "plaza"))
import upload_plaza as up  # noqa: E402

NAME = "MageArena"
LAYOUT = os.path.join(HERE, "mage_c_layout.json")
LEDGER = os.path.join(HERE, "mage_c_assets.json")
FOLDER = os.path.join(up.REPO, "build", "arena", "mage_c")
TABLE = os.path.join(up.REPO, "src", "late", "BossMageArena", "BossMageArenaAssets.luau")  # a child of her late table: ids stay late data
CONFIG = os.path.join(up.REPO, "src", "shared", "BossArenaConfig.luau")
CONFIG_ROW = "colosseum"  # her row of BossArenaConfig
TRIS_MAX, PIECES_MAX, MESH_TRIS_MAX, LIGHTS_MAX = 90000, 220, 20000, 12  # owner 2026-11-30, "budget yes"
PAD = 0.025  # half the 0.05 studs a level sheet's box is given in the table: allowed on the deck, never at the Ceiling
CEIL_EPS = 0.001  # at the Ceiling (the dome's spring) a box's bottom may dip only this under it, as the game's checks allow


def lane_band(src=None, row=CONFIG_ROW):
	src = src if src is not None else open(CONFIG).read()
	pre = r"^%s\." % row if row else r"^BossArenaConfig\."
	inner = float(re.search(pre + r"InnerRadius\s*=\s*([\d.]+)", src, re.M).group(1))
	width = float(re.search(pre + r"Width\s*=\s*([\d.]+)", src, re.M).group(1))
	return inner, inner + width


def crossing(t, band):
	"""Placed rows whose box enters the lane band: not a sheet on the deck (Slack), not wholly over the Ceiling, not wholly inside
	or outside the band's radii. The box is turned by the CFrame's rotation about Y only (every row is yaw only)."""
	lb = t["LaneBand"]
	lo, hi = band
	slack, ceil = lb["Slack"], lb.get("Ceiling", 1e9)
	out = []
	for p in t["Placed"]:
		cf, (sx, sy, sz) = p["CFrame"], p["Size"]
		x, y, z = cf[0:3]
		r = cf[3:]
		assert abs(r[4] - 1) < 1e-4 and abs(r[1]) < 1e-4 and abs(r[3]) < 1e-4, p["Name"]  # yaw only
		ax, az = (r[0], r[6]), (r[2], r[8])  # the box's X and Z axes in the world's X and Z
		corners = [(x + a * sx / 2 * ax[0] + b * sz / 2 * az[0], z + a * sx / 2 * ax[1] + b * sz / 2 * az[1]) for a in (-1, 1) for b in (-1, 1)]
		far = max(math.hypot(*c) for c in corners)
		lx = -(x * ax[0] + z * ax[1])  # the axis in the box's frame
		lz = -(x * az[0] + z * az[1])
		near = math.hypot(max(abs(lx) - sx / 2, 0.0), max(abs(lz) - sz / 2, 0.0))
		pad = PAD if sy <= 0.05 else 0.0
		y0, y1 = y - sy / 2, y + sy / 2
		if not (y1 <= slack + 0.005 + pad or y0 >= ceil - CEIL_EPS or far <= lo + 0.005 or near >= hi - 0.005):
			out.append((p["Name"], round(y0, 2), round(y1, 2), round(near, 2), round(far, 2)))
	return out


def load(layout_path=LAYOUT, folder=FOLDER):
	"""The table, checked: budgets, the lane band, every placed mesh known, the build folder's table the same one, every file there."""
	t = json.load(open(layout_path))
	built = os.path.join(folder, "layout.json")
	if not os.path.exists(built) or json.load(open(built)) != t:
		raise SystemExit("%s is not this table's export: run the export" % os.path.relpath(folder, up.REPO))
	check(t)
	band = lane_band()
	if [t["LaneBand"]["InnerRadius"], t["LaneBand"]["OuterRadius"]] != list(band):
		raise SystemExit("the table's lane band %s is not BossArenaConfig's %s" % ([t["LaneBand"]["InnerRadius"], t["LaneBand"]["OuterRadius"]], band))
	bad = crossing(t, band)
	if bad:
		raise SystemExit("boxes cross the lane band: %s" % bad)
	for key in t["Meshes"]:
		path = os.path.join(folder, key + ".glb")
		if not os.path.exists(path) or os.path.getsize(path) == 0:
			raise SystemExit("%s: no GLB" % key)
	for key, row in t["Images"].items():
		if not os.path.exists(os.path.join(folder, row["File"])):
			raise SystemExit("%s: no image" % key)
	return t, band


def check(t):
	meshes, placed = t["Meshes"], t["Placed"]
	for key, m in meshes.items():
		if not (m.get("Hash") and len(m.get("Size", ())) == 3 and len(m.get("Center", ())) == 3 and 0 < m.get("Tris", 0) <= MESH_TRIS_MAX):
			raise SystemExit("%s: incomplete row or over %d triangles" % (key, MESH_TRIS_MAX))
		if m.get("Texture") and m["Texture"] not in t["Images"]:
			raise SystemExit("%s: unknown image %s" % (key, m["Texture"]))
	for p in placed:
		if p["Mesh"] not in meshes or len(p["CFrame"]) != 12:
			raise SystemExit("%s: bad placement" % p["Name"])
		if p["CanCollide"] or p["CanTouch"] or p["CanQuery"]:
			raise SystemExit("%s: a mesh piece collides" % p["Name"])
	tris = sum(meshes[p["Mesh"]]["Tris"] for p in placed)
	if tris > TRIS_MAX or len(placed) > PIECES_MAX or len(t["Lights"]) > LIGHTS_MAX:
		raise SystemExit("over budget: %d triangles, %d pieces, %d lights" % (tris, len(placed), len(t["Lights"])))
	if len({p["Name"] for p in placed}) != len(placed):
		raise SystemExit("a piece name is used twice")
	return tris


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
	return "{ %s }" % ", ".join("%s = %s" % (k if re.match(r"^[A-Za-z_]\w*$", k) else "[%s]" % json.dumps(k), lua(x)) for k, x in v.items() if x is not None and k != "Note")


def asset(ledger, key, row):
	got = ledger.get(key, {})
	return got["Asset"] if got.get("Hash") == row["Hash"] and got.get("Reviewed") else 0


def table(t, ledger):
	out = [
		"--!nonstrict",
		"-- Generated by tools/blender/arena/%s from tools/blender/arena/%s. Do not edit by hand." % (os.path.basename(__file__), os.path.basename(LAYOUT)),
		"-- Asset 0: not uploaded, the builder draws a stand-in box. Studs, relative to the arena centre on the deck; a mesh's origin is",
		"-- its box centre. ImportTurn: a real mesh's CFrame is multiplied by CFrame.Angles(0, math.pi, 0), a stand-in's not. Late data.",
		"return {",
	]
	for k in ("ImportTurn", "Budget", "LaneBand", "Glow", "Lighting", "Palette"):
		if k in t:
			out.append("\t%s = %s," % (k, lua(t[k])))
	out.append("\tImages = {")
	for key, row in sorted(t["Images"].items()):
		out.append("\t\t%s = { Asset = %s, Hash = %s, TileStuds = %s, Alpha = %s }," % (key, asset(ledger, "Image_" + key, row), lua(row["Hash"]), lua(row.get("TileStuds")), lua(row.get("Alpha"))))
	out.extend(["\t},", "\tMeshes = {"])
	for key, m in sorted(t["Meshes"].items()):
		row = {"Asset": asset(ledger, key, m), "Hash": m["Hash"], "Tris": m["Tris"], "Texture": m.get("Texture"), "Tint": m.get("Tint"), "StandIn": m.get("StandIn"), "DoubleSided": m["DoubleSided"], "Glow": m.get("Glow")}
		out.append("\t\t%s = { %s, Size = %s, Center = %s }," % (key, lua(row)[2:-2], up.v3(m["Size"]), up.v3(m["Center"])))
	out.extend(["\t},", "\tPlaced = {"])
	for p in t["Placed"]:
		extra = "".join(", %s = %s" % (k, lua(p[k])) for k in ("Glow",) if k in p)
		out.append("\t\t{ Name = %s, Mesh = %s, CFrame = CFrame.new(%s), CastShadow = %s%s }," % (lua(p["Name"]), lua(p["Mesh"]), ", ".join("%g" % x for x in p["CFrame"]), lua(p["CastShadow"]), extra))
	out.append("\t},")
	for name in ("Primitives", "Colliders", "Lights"):
		out.append("\t%s = {" % name)
		out.extend("\t\t%s," % lua({k: x for k, x in row.items() if k not in ("Note", "Draft")}) for row in t.get(name, []))
		out.append("\t},")
	out.append("\tEffects = {")
	for name, val in t["Effects"].items():
		if isinstance(val, list):
			out.append("\t\t%s = {" % name)
			out.extend("\t\t\t%s," % lua(row) for row in val)
			out.append("\t\t},")
		else:
			out.append("\t\t%s = %s," % (name, lua(val)))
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
		"displayName": "AnimeRun_%s_%s" % (NAME, key),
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
	mesh = {"Hash": "h", "Tris": 10, "Size": [1, 2, 3], "Center": [0, 1, 0], "Colors": ["sand"], "StandIn": "#FFFFFF", "DoubleSided": False}
	place = {"Name": "A", "Mesh": "A", "CFrame": [0, 1, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1], "Size": [1, 2, 3], "CastShadow": True, "CanCollide": False, "CanTouch": False, "CanQuery": False}
	t = {"ImportTurn": True, "Budget": {}, "Palette": {}, "LaneBand": {"InnerRadius": 10, "OuterRadius": 20, "Slack": 0.3, "Ceiling": 50}, "Images": {"stone": {"File": "images/stone.png", "Hash": "i"}},
		"Meshes": {"A": mesh, "B": dict(mesh, Hash="b", Texture="stone", Glow={"Kind": "Neon", "Color": "#FFAA00", "Strength": 5})},
		"Placed": [place, dict(place, Name="B", Mesh="B", Glow="Tag")], "Primitives": [], "Colliders": [], "Lights": [], "Effects": {"Flames": [], "Pools": [{"Name": "P", "Size": [1, 2]}]}}
	assert check(t) == 20
	assert crossing(t, (10, 20)) == []
	on = lambda **kw: dict(t, Placed=[dict(place, **kw)])
	assert crossing(on(CFrame=[15, 1, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]), (10, 20)), "a box on the band passed"
	assert crossing(on(CFrame=[30, 1, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]), (10, 20)) == []
	assert crossing(on(CFrame=[15, 60, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]), (10, 20)) == [], "a box over the ceiling"
	assert crossing(on(CFrame=[15, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1], Size=[2, 0.05, 2]), (10, 20)) == [], "a sheet on the deck"
	assert crossing(on(CFrame=[0, 50, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1], Size=[60, 0.05, 60]), (10, 20)), "a sheet on the ceiling over the band passed"
	assert crossing(on(CFrame=[0, 50.025, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1], Size=[60, 0.05, 60]), (10, 20)) == [], "a sheet over the ceiling"
	assert crossing(on(CFrame=[45, 50, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1], Size=[4, 0.05, 4]), (10, 20)) == [], "a sheet on the ceiling outside the band"
	assert crossing(on(CFrame=[0, 1, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1], Size=[60, 2, 2]), (10, 20)), "a box round the centre passed"
	c, s = math.cos(1), math.sin(1)  # turned boxes: radial at r 25 (clear), and a long tangent one at r 21 reaching to 20.4 (clear) or 19.5
	assert crossing(on(CFrame=[25 * c, 1, -25 * s, c, 0, s, 0, 1, 0, -s, 0, c], Size=[4, 2, 1]), (10, 20)) == []
	assert crossing(on(CFrame=[21 * c, 1, -21 * s, c, 0, s, 0, 1, 0, -s, 0, c], Size=[1.2, 2, 30]), (10, 20)) == []
	assert crossing(on(CFrame=[21 * c, 1, -21 * s, c, 0, s, 0, 1, 0, -s, 0, c], Size=[3, 2, 30]), (10, 20)), "a turned box over the band passed"
	assert crossing(on(CFrame=[21 * c, 1, -21 * s, s, 0, -c, 0, 1, 0, c, 0, s], Size=[30, 2, 3]), (10, 20)), "the same box with its axes swapped passed"
	assert lane_band("colosseum.InnerRadius = 70\ncolosseum.Width = 56\n") == (70.0, 126.0)
	assert lane_band("BossArenaConfig.InnerRadius = 550\nBossArenaConfig.Width = 80\n", None) == (550.0, 630.0)
	assert [r[0] for r in wanted(t, {}, [], False)] == ["A", "B"]
	assert [r[0] for r in wanted(t, {}, [], True)] == ["A", "B", "Image_stone"]
	assert [r[0] for r in wanted(t, {"A": {"Hash": "h", "Asset": 7}}, [], False)] == ["B"]
	text = table(t, {"A": {"Hash": "h", "Asset": 7, "Reviewed": "x"}})
	assert "Asset = 7," in text and 'Glow = "Tag"' in text and "Pools = {" in text
	assert "Asset = 114582233960896," in table(t, {"A": {"Hash": "h", "Asset": 114582233960896, "Reviewed": "x"}}), "an id keeps every digit"
	assert "Asset = 7," not in table(t, {"A": {"Hash": "h", "Asset": 7}}), "an unreviewed id is never used"
	assert "Asset = 7," not in table(t, {"A": {"Hash": "old", "Asset": 7, "Reviewed": "x"}}), "a stale id is never used"
	for bad in (dict(t, Placed=[dict(place, CanCollide=True)]), dict(t, Placed=[place] * (PIECES_MAX + 1)), dict(t, Meshes={"A": dict(mesh, Tris=20001)}), dict(t, Placed=[dict(place, Mesh="X")])):
		try:
			check(bad)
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
	t, band = load()
	ledger = json.load(open(LEDGER)) if os.path.exists(LEDGER) else {}
	todo = wanted(t, ledger, [a for a in argv if not a.startswith("--")], "--images" in argv or mode == "--dry")
	text = table(t, ledger)  # fails here, not after an upload
	size = 0
	for key, kind, name, row in todo:
		n = os.path.getsize(os.path.join(FOLDER, name))
		size += n
		print("WOULD UPLOAD" if mode == "--dry" else "UPLOAD", kind, key, n, "bytes", ("%d tris" % row["Tris"]) if kind == "Mesh" else "%dx%d" % (row["Width"], row["Height"]), row["Hash"])
	b = t["Budget"]
	print("LANE BAND r %g to %g (BossArenaConfig): %d placed boxes, none crosses" % (band[0], band[1], len(t["Placed"])))
	print("%s: %d meshes and %d images to send, %d bytes; table: %d placed pieces, %d triangles, %d lights; generated table %d bytes -> %s" % (
		mode[2:].upper(), sum(1 for r in todo if r[1] == "Mesh"), sum(1 for r in todo if r[1] == "Image"), size, b["Pieces"], b["Triangles"], b["Lights"], len(text), os.path.relpath(TABLE, up.REPO)))
	if mode == "--dry":
		return print("DRY: nothing sent, nothing written")
	if mode == "--upload":
		for name in ("ROBLOX_OPEN_CLOUD_KEY", "ROBLOX_CREATOR_ID"):
			if not os.environ.get(name):
				raise SystemExit(name + " is not set")
		for key, kind, name, row in todo:
			ledger[key] = {"Hash": row["Hash"], "Asset": send(key, kind, os.path.join(FOLDER, name)), "Kind": kind}
			if kind == "Mesh":
				ledger[key]["Tris"] = row["Tris"]
			with open(LEDGER, "w") as f:
				json.dump(ledger, f, indent=1, sort_keys=True)
			print("UPLOADED", key, ledger[key]["Asset"], flush=True)
		text = table(t, ledger)
	os.makedirs(os.path.dirname(TABLE), exist_ok=True)
	with open(TABLE, "w") as f:
		f.write(text)
	print("TABLE", len(t["Meshes"]), "meshes; NOT REVIEWED:", [k for k in ledger if "Reviewed" not in ledger[k]])


if __name__ == "__main__":
	main()
