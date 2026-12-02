#!/usr/bin/env python3
"""Writes src/shared/HubRemodel.luau, the Sakura Dojo Hub's ground plan of remodel draft 4 (owner 2026-12-02, "B1, L1, keep in
view, approved"; design doc 4.43 "Sakura Dojo Hub" item 13, WORLD_REDESIGN_SPEC 4.5 "Remodel draft 4"; build brief data contract),
from the layout's per-world exports assets/hub_draft4/remodel_w1.json and remodel_w2.json
(tools/blender/plaza/remodel_sakura_hub_d4.py --world <n> --export, B1 / L1). Draft 3's were assets/hub_draft3 (remodel_sakura_hub.py
--portal A --export). No upload, no network. The server builds from it (paths, plazas and kerbs as textured Parts, grass and mounds as Terrain); the client only
displays.

Frame: world (x, z) studs, the spawn at (0, 0) (= SpawnArea hub-local minus SpawnArea.CENTRE); y = world height, the floor top
FloorTop (1.0). Table, per world ([1], [2]):
  Paths     { { Name, Kind = "main" | "garden", Width, Lit, Points = { Vector2 ... } } }   capsule polylines (Width across)
  Plazas    { { Name, Kind = "plaza", Centre = Vector2, Radius, Band } }                    discs (Band: a brick band ring)
  Polys     { { Name, Kind, Points = { Vector2 ... } } }                                    carpet avenue, race plaza (clipped
                                                                                            1 inside the rim), court approach
  Rings     { { Name, Kind = "court", Centre = Vector2, R0, R1 } }                          the court walk
  Kerb      { Height, Width }                                                               one kerb on every paved edge
  Terraces  { { Name, Points = { Vector2 polygon }, Top, Steps = { { From, To, Width, Count } } } }  raised planted beds
  Mounds    { { Centre = Vector2, Radius, Height } }   Terrain bumps over the floor: Height * (1 + cos(pi d / Radius)) / 2
                                                       inside Radius, combined by max (MoundProfile = "cosine-max")
  Pond      { Centre, Radius, Depth, WaterY, Axes = Vector2 (half axes: along the bridge, across), Along = Vector2 (unit),
              Bridge = { From, To, Width } }        the walkable deck; the PondBridge dressing mesh is its look
  Ground    { Grass = { Color3 x5: base, light, dark, moss, earth }, Hill = { Color3 x6: low, mid, deep, crest, rock, cliff } }
  Paving    { main, garden, plaza, band, court } = HubPieceAssets keys: this world's floor row ("HubFloor", "HubFloor_W2")
  PavingPart { main, garden, plaza, band, court } = the part of that row whose Texture the kind takes ("Paving" tile, "Bands")
  PavingTint { garden = Color3 }   the garden flagstone: the tile tinted (no new texture)
  Images    { main, garden, plaza, band, court } = the texture's asset id (the ledger's reviewed id; 0 if none)
  Draft     the remodel draft the export is (4)
  Pieces    { [HubLayout key] = { Pos = Vector2, Yaw, Front = Vector2 } }   the pieces the draft moved (draft 4: WorldPortalTerrace,
                                                       BossTerrace, Leaderboards); Shared/HubLayout must hold the same (hub_layout)

  python3 tools/blender/hub/write_hub_remodel.py           writes the table
  python3 tools/blender/hub/write_hub_remodel.py --check   exits 1 if the table on disk differs (or an input is missing or
                                                           lacks a field)
"""
import json
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
INPUTS = {w: os.path.join(REPO, "assets", "hub_draft4", "remodel_w%d.json" % w) for w in (1, 2)}
TABLE = os.path.join(REPO, "src", "shared", "HubRemodel.luau")
REQUIRED = ("Paths", "Plazas", "Polys", "Rings", "Kerb", "Terraces", "Mounds", "Pond", "Ground", "Paving", "PavingPart", "Images")
PAVING = ("main", "garden", "plaza", "band", "court")


def num(v):
	return ("%.3f" % float(v)).rstrip("0").rstrip(".") if float(v) != int(float(v)) else "%d" % int(float(v))


def vec2(p):
	return "Vector2.new(%s, %s)" % (num(p[0]), num(p[1]))


def color(hexc):
	h = hexc.lstrip("#")
	return "Color3.fromRGB(%d, %d, %d)" % tuple(int(h[i : i + 2], 16) for i in (0, 2, 4))


def text(s):
	return '"%s"' % str(s).replace("\\", "\\\\").replace('"', '\\"')


def points(ps):
	return "{ " + ", ".join(vec2(p) for p in ps) + " }"


def problems_of(doc, w):
	out = ["w%d: no %s" % (w, k) for k in REQUIRED if k not in doc]
	out += ["w%d: Paving.%s missing" % (w, k) for k in PAVING if k not in doc.get("Paving", {})]
	for p in doc.get("Paths", []):
		if p.get("Kind") not in ("main", "garden") or len(p.get("Points", [])) < 2:
			out.append("w%d: path %s: Kind %r, %d points" % (w, p.get("Name"), p.get("Kind"), len(p.get("Points", []))))
	return out


def world_lines(doc):
	L = []
	L.append("\t\tPortal = %s," % text(doc.get("Portal", "A")))
	L.append("\t\tFloorTop = %s," % num(doc.get("FloorTop", 1.0)))
	L.append("\t\tPaths = {")
	for p in doc["Paths"]:
		L.append("\t\t\t{ Name = %s, Kind = %s, Width = %s, Lit = %s, Points = %s }," % (text(p["Name"]), text(p["Kind"]), num(p["Width"]), "true" if p["Lit"] else "false", points(p["Points"])))
	L.append("\t\t},")
	L.append("\t\tPlazas = {")
	for p in doc["Plazas"]:
		L.append("\t\t\t{ Name = %s, Kind = %s, Centre = %s, Radius = %s, Band = %s }," % (text(p["Name"]), text(p["Kind"]), vec2(p["Centre"]), num(p["Radius"]), "true" if p["Band"] else "false"))
	L.append("\t\t},")
	L.append("\t\tPolys = {")
	for p in doc["Polys"]:
		L.append("\t\t\t{ Name = %s, Kind = %s, Points = %s }," % (text(p["Name"]), text(p["Kind"]), points(p["Points"])))
	L.append("\t\t},")
	L.append("\t\tRings = {")
	for p in doc["Rings"]:
		L.append("\t\t\t{ Name = %s, Kind = %s, Centre = %s, R0 = %s, R1 = %s }," % (text(p["Name"]), text(p["Kind"]), vec2(p["Centre"]), num(p["R0"]), num(p["R1"])))
	L.append("\t\t},")
	L.append("\t\tKerb = { Height = %s, Width = %s }," % (num(doc["Kerb"]["Height"]), num(doc["Kerb"]["Width"])))
	L.append("\t\tTerraces = {")
	for t in doc["Terraces"]:
		steps = ", ".join("{ From = %s, To = %s, Width = %s, Count = %d }" % (vec2(s["From"]), vec2(s["To"]), num(s["Width"]), int(s["Count"])) for s in t["Steps"])
		L.append("\t\t\t{ Name = %s, Top = %s, Steps = { %s }, Points = %s }," % (text(t["Name"]), num(t["Top"]), steps, points(t["Points"])))
	L.append("\t\t},")
	L.append('\t\tMoundProfile = "cosine-max",')
	L.append("\t\tMounds = {")
	for m in doc["Mounds"]:
		L.append("\t\t\t{ Centre = %s, Radius = %s, Height = %s }," % (vec2(m["Centre"]), num(m["Radius"]), num(m["Height"])))
	L.append("\t\t},")
	p = doc["Pond"]
	if p:
		b = p["Bridge"]
		L.append(
			"\t\tPond = { Centre = %s, Radius = %s, Depth = %s, WaterY = %s, Axes = %s, Along = %s, Bridge = { From = %s, To = %s, Width = %s } },"
			% (vec2(p["Centre"]), num(p["Radius"]), num(p["Depth"]), num(p["WaterY"]), vec2(p["Axes"]), vec2(p["Along"]), vec2(b["From"]), vec2(b["To"]), num(b["Width"]))
		)
	L.append("\t\tGround = {")
	L.append("\t\t\tGrass = { %s }," % ", ".join(color(c) for c in doc["Ground"]["Grass"]))
	L.append("\t\t\tHill = { %s }," % ", ".join(color(c) for c in doc["Ground"]["Hill"]))
	L.append("\t\t},")
	L.append("\t\tPaving = { %s }," % ", ".join("%s = %s" % (k, text(doc["Paving"][k])) for k in PAVING))
	L.append("\t\tPavingPart = { %s }," % ", ".join("%s = %s" % (k, text(doc["PavingPart"][k])) for k in PAVING))
	L.append("\t\tPavingTint = { %s }," % ", ".join("%s = %s" % (k, color(v)) for k, v in sorted(doc.get("PavingTint", {}).items())))
	L.append("\t\tImages = { %s }," % ", ".join("%s = %d" % (k, int(doc["Images"][k])) for k in PAVING))
	if "Draft" in doc:
		L.append("\t\tDraft = %d," % int(doc["Draft"]))
	if doc.get("Pieces"):
		L.append("\t\tPieces = {")
		for k in sorted(doc["Pieces"]):
			v = doc["Pieces"][k]
			L.append("\t\t\t%s = { Pos = %s, Yaw = %s, Front = %s }," % (k, vec2(v["Pos"]), num(v.get("Yaw", 0)), vec2(v["Front"])))
		L.append("\t\t},")
	return L


def write(docs):
	lines = [
		"--!nonstrict",
		"-- Generated by tools/blender/hub/write_hub_remodel.py from assets/hub_draft4/remodel_w{1,2}.json (tools/blender/plaza/",
		'-- remodel_sakura_hub_d4.py --export, B1 / L1; design doc 4.43 "Sakura Dojo Hub" item 13, WORLD_REDESIGN_SPEC 4.5). Generated, do',
		"-- not edit by hand. The Sakura Dojo Hub's ground plan (remodel draft 4, owner 2026-12-02), per world. Pieces: the moved pieces'",
		"-- spots (Shared/HubLayout holds the same). Frame: world",
		"-- (x, z) studs, the spawn at (0, 0); y = world height (FloorTop 1.0). Field meanings: the writer's docstring. Mounds: Height *",
		"-- (1 + cos(pi d / Radius)) / 2 within Radius, combined by max. Paving: HubPieceAssets keys; PavingPart: the part whose",
		"-- Texture each kind takes; Images: those textures' ids.",
		"return {",
		"\tVersion = 1,",
	]
	for w in (1, 2):
		lines.append("\t[%d] = {" % w)
		lines += world_lines(docs[w])
		lines.append("\t},")
	lines.append("}")
	return formatted("\n".join(lines) + "\n")


def formatted(src):
	"""The table as `stylua src` leaves it, so the check and the repo's format check agree."""
	stylua = shutil.which("stylua") or os.path.expanduser("~/.local/bin/stylua")
	out = subprocess.run([stylua, "--search-parent-directories", "--stdin-filepath", TABLE, "-"], input=src, capture_output=True, text=True, cwd=REPO)
	if out.returncode != 0:
		raise RuntimeError("stylua failed: " + out.stderr)
	return out.stdout


def main():
	missing = [p for p in INPUTS.values() if not os.path.exists(p)]
	if missing:
		print("missing input: " + ", ".join(missing))
		return 1
	docs = {w: json.load(open(INPUTS[w])) for w in (1, 2)}
	problems = [p for w in (1, 2) for p in problems_of(docs[w], w)]
	for p in problems:
		print("FAIL " + p)
	if problems:
		return 1
	text_ = write(docs)
	if "--check" in sys.argv:
		on_disk = open(TABLE).read() if os.path.exists(TABLE) else ""
		if on_disk != text_:
			print("FAIL src/shared/HubRemodel.luau differs from assets/hub_draft4/remodel_w{1,2}.json")
			return 1
		print("HubRemodel.luau is current")
		return 0
	with open(TABLE, "w") as f:
		f.write(text_)
	print("wrote %s (w1: %d paths, %d plazas, %d terraces, %d mounds; w2: %d paths, %d plazas, %d terraces, %d mounds)" % (
		os.path.relpath(TABLE, REPO), *(len(docs[w][k]) for w in (1, 2) for k in ("Paths", "Plazas", "Terraces", "Mounds"))))
	return 0


if __name__ == "__main__":
	sys.exit(main())
