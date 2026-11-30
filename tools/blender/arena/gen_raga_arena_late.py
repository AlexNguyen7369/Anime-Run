#!/usr/bin/env python3
# Writes Big Raga's sky arena B late table, src/late/BossRagaArena/init.luau, from tools/blender/arena/raga_b_layout.json
# (export_raga_arena_b.py; docs/ARENA_RAGA_B_EXPORT.md; design doc 4.37 "Big Raga's sky arena, B", BOSS_EVENT_SPEC "Sky arena B",
# owner 2026-11-30). His per-boss late data (design doc 7 "Join size"): ServerStorage.LateData.BossRagaArena, delivered with his
# event, never at join. The pattern of gen_king_arena_late.py.
#   python3 tools/blender/arena/gen_raga_arena_late.py            # write the table (then stylua formats it, if on PATH)
#   python3 tools/blender/arena/gen_raga_arena_late.py --check    # exit 1 if the written table is not this layout's
#   python3 tools/blender/arena/gen_raga_arena_late.py --measure  # re-measure raga_b_measured.json from build/arena/raga_b/*.glb
# Every Asset is 0 here. The upload (upload_raga_arena_b.py --registry) writes the ids, reviewed rows only, to the child module
# src/late/BossRagaArena/BossRagaArenaAssets.luau; the table reads them from there when it is present, so an upload needs no edit
# and no new run of this script. The ids stay late data: the child is cloned with the table, never in Shared.
# No hashes are written into the table, and no string in it holds a run of 6 or more digits: tests read such runs as asset ids.
# Two numbers the layout does not carry come from raga_b_measured.json (tracked, written by --measure from the untracked GLBs):
# the BandEdge rows' vertex Extents per placement, and the puffs merged into each cloud mesh.
import json
import math
import os
import re
import shutil
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
LAYOUT = os.path.join(HERE, "raga_b_layout.json")
MEASURED = os.path.join(HERE, "raga_b_measured.json")
GLB_DIR = os.path.join(REPO, "build", "arena", "raga_b")
OUT = os.path.join(REPO, "src", "late", "BossRagaArena", "init.luau")
# Owner 2026-11-30, fixed
TRIS_MAX, PIECES_MAX, PUFFS_MAX, LIGHTS_MAX = 100000, 200, 580, 12
CLOUD_TRIS_MAX = 60000  # owner 2026-11-30 follow-up: the merged cloud meshes' own cap
RAIL_HEIGHT = 1.2  # owner 2026-11-30, "rail 1.2 yes"
# A stand-in colour for the rows the export gives none: a textured row takes its image's mean colour (build/arena/raga_b/images,
# measured 2026-11-30, so the table does not depend on the untracked build folder); a BandEdge row the palette's marble.
TEXTURE_STANDIN = {"laneA": "#ECE8DF", "laneB": "#E0D9CA", "terrace": "#DAD2C1"}
BAND_EDGE_STANDIN = "#F1EDE4"
# A cloud mesh's puffs are its connected pieces (--measure), except where buried faces split a puff in two: CloudLake has 91 pieces
# for the export's 90 puffs (docs/ARENA_RAGA_B_EXPORT.md "Clouds"). The total is asserted against the layout's Budget.Puffs.
PUFFS_OVERRIDE = {"CloudLake": 90}
# Roblox ClockTime of the sunset (proposed): the draft's sun stands 9.5 degrees up; 17.7 is the Golden King's Studio-tuned low
# sunset sun, whose elevation lies in 0 to 20 degrees whatever date Roblox's sun model takes (the test's range).
SUNSET_CLOCK = 17.7
SUNSET_BRIGHTNESS = 2.2  # proposed
DIGITS = re.compile(r"\d{6,}")


def num(x):
	if isinstance(x, bool):
		raise TypeError("bool")
	if isinstance(x, int) or float(x).is_integer():
		return "%d" % int(x)
	s = ("%.4f" % x).rstrip("0").rstrip(".")
	return "0" if s in ("-0", "") else s


def v3(v):
	return "Vector3.new(%s)" % ", ".join(num(x) for x in v)


def hexc(h):
	return 'Color3.fromHex("%s")' % h.lstrip("#").upper()


def cframe(c):
	return "CFrame.new(%s)" % ", ".join(num(x) for x in c)


def lua_str(s):
	if DIGITS.search(s):
		raise SystemExit("a string with a run of 6+ digits would read as an asset id: %r" % s)
	return json.dumps(s)


def no_red(label, h):
	h = h.lstrip("#")
	r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
	if r > g or r > b:
		raise SystemExit("Phase 2 %s %s has red over green or blue (no red tint, owner 2026-11-06)" % (label, h))


# --- measuring (GLB) ------------------------------------------------------------------------------------------------------------
def glb_mesh(path):
	b = open(path, "rb").read()
	_, _, length = struct.unpack_from("<III", b, 0)
	off, js, binc = 12, None, None
	while off < length:
		clen, ctype = struct.unpack_from("<II", b, off)
		off += 8
		chunk = b[off : off + clen]
		off += clen
		if ctype == 0x4E4F534A:
			js = json.loads(chunk)
		else:
			binc = chunk

	def accessor(i):
		a = js["accessors"][i]
		bv = js["bufferViews"][a["bufferView"]]
		n = {"SCALAR": 1, "VEC3": 3}[a["type"]]
		fmt = {5126: "f", 5125: "I", 5123: "H", 5121: "B"}[a["componentType"]]
		size = struct.calcsize(fmt)
		start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
		stride = bv.get("byteStride", n * size)
		return [struct.unpack_from("<" + fmt * n, binc, start + k * stride) for k in range(a["count"])]

	verts, tris = [], []
	for node in js["nodes"]:
		if "mesh" not in node:
			continue
		if any(node.get(k) for k in ("matrix", "rotation", "scale", "translation")):
			raise SystemExit("%s: node transform not expected (the export bakes it)" % path)
		for prim in js["meshes"][node["mesh"]]["primitives"]:
			base = len(verts)
			verts += [tuple(p) for p in accessor(prim["attributes"]["POSITION"])]
			idx = [i[0] for i in accessor(prim["indices"])]
			tris += [(base + idx[k], base + idx[k + 1], base + idx[k + 2]) for k in range(0, len(idx), 3)]
	return verts, tris


def pieces(verts, tris):
	parent = list(range(len(verts)))

	def find(a):
		while parent[a] != a:
			parent[a] = parent[parent[a]]
			a = parent[a]
		return a

	seen = {}
	for i, p in enumerate(verts):
		key = tuple(round(q, 4) for q in p)
		if key in seen:
			parent[find(i)] = find(seen[key])
		else:
			seen[key] = i
	for a, b, c in tris:
		parent[find(a)] = find(b)
		parent[find(b)] = find(c)
	return len({find(a) for t in tris for a in t})


def measure(t):
	out = {"Note": "Written by gen_raga_arena_late.py --measure from build/arena/raga_b/*.glb. Do not edit by hand.", "Extents": {}, "Puffs": {}}
	for key, m in sorted(t["Meshes"].items()):
		verts, tris = glb_mesh(os.path.join(GLB_DIR, key + ".glb"))
		if len(tris) != m["Tris"]:
			raise SystemExit("%s: %d triangles in the GLB, %d in the layout" % (key, len(tris), m["Tris"]))
		if m.get("BandEdge"):
			rows = []
			for p in t["Placed"]:
				if p["Mesh"] != key:
					continue
				c = p["CFrame"]
				x, y, z, R = c[0], c[1], c[2], c[3:]
				rs, ys = [], []
				for a, b, cc in verts:
					wx = x + R[0] * a + R[1] * b + R[2] * cc
					wy = y + R[3] * a + R[4] * b + R[5] * cc
					wz = z + R[6] * a + R[7] * b + R[8] * cc
					rs.append(math.hypot(wx, wz))
					ys.append(wy)
				rows.append({"Name": p["Name"], "RMin": round(min(rs), 3), "RMax": round(max(rs), 3), "YMin": round(min(ys), 3), "YMax": round(max(ys), 3)})
			out["Extents"][key] = rows
		if m["Kind"] == "cloud":
			out["Puffs"][key] = pieces(verts, tris)
	with open(MEASURED, "w") as f:
		json.dump(out, f, indent=1, sort_keys=True)
		f.write("\n")
	print("wrote %s" % os.path.relpath(MEASURED, REPO))


# --- the table ------------------------------------------------------------------------------------------------------------------
def lighting(L):
	p1, p2 = L["Phase1"], L["Phase2"]
	amb = p1["Ambient"]["Proposed"]
	atm = p1["Fog"]["Proposed"]["Atmosphere"]
	cc = p1["ColorCorrection"]["Proposed"]
	bloom = p1["ColorCorrection"]["Bloom"]
	g2 = p2["Proposed"]["ColorCorrection"]
	for label, h in (("grade", g2["TintColor"]), ("ambient", p2["Proposed"]["Ambient"]), ("air", p2["AirColor"]), ("sun", p2["SunColor"])):
		no_red(label, h)
	sky = p2["SkyTint"]
	if not (sky[0] <= sky[1] <= sky[2]):
		raise SystemExit("Phase 2 sky tint is not red <= green <= blue")
	if g2["Brightness"] >= 0:
		raise SystemExit("Phase 2 grade is not darkish")
	if p1["Fog"]["Color"].lstrip("#")[0:2] <= p1["Fog"]["Color"].lstrip("#")[4:6]:
		raise SystemExit("the sunset air is not warm")
	return [
		"\tLighting = {",
		"\t\t-- Phase 1, the sunset (owner 2026-11-30 \"sunset profile yes\"). Shared/BiomeEnvironment's arena profile for him holds the",
		"\t\t-- same values (the client reads a profile at join, before this table arrives); BossArenaTests boss_raga_arena_b compares them.",
		"\t\tPhase1 = {",
		"\t\t\tClockTime = %s," % num(SUNSET_CLOCK),
		"\t\t\tBrightness = %s," % num(SUNSET_BRIGHTNESS),
		"\t\t\tAmbient = %s," % hexc(amb["Ambient"]),
		"\t\t\tOutdoorAmbient = %s," % hexc(amb["OutdoorAmbient"]),
		"\t\t\tColorShift_Top = %s," % hexc(p1["Sun"]["Color"]),
		"\t\t\tExposureCompensation = %s," % num(cc["ExposureCompensation"]),
		"\t\t\tSunElevationDeg = %s," % num(p1["Sun"]["ElevationDeg"]),
		"\t\t\tAtmosphere = { Density = %s, Offset = %s, Color = %s, Decay = %s, Glare = %s, Haze = %s },"
		% (num(atm["Density"]), num(atm["Offset"]), hexc(atm["Color"]), hexc(atm["Decay"]), num(atm["Glare"]), num(atm["Haze"])),
		"\t\t\tGrade = { TintColor = %s, Brightness = %s, Contrast = %s, Saturation = %s },"
		% (hexc(cc["TintColor"]), num(cc["Brightness"]), num(cc["Contrast"]), num(cc["Saturation"])),
		"\t\t\tBloom = { Intensity = %s, Threshold = %s }," % (num(bloom["Strength"]), num(bloom["Threshold"])),
		"\t\t},",
		"\t\t-- Phase 2, darkish with no red tint (owner 2026-11-06; pass 3's blue-violet grade, proposed): Client/BossVfx's",
		"\t\t-- BossPhase2Tone takes Grade (the scream's dimmer brightness apart); Client/BiomeEnvironment the ambient, air and sun.",
		"\t\tPhase2 = {",
		"\t\t\tGrade = { TintColor = %s, Brightness = %s, Contrast = %s, Saturation = %s },"
		% (hexc(g2["TintColor"]), num(g2["Brightness"]), num(g2["Contrast"]), num(g2["Saturation"])),
		"\t\t\tAmbient = %s," % hexc(p2["Proposed"]["Ambient"]),
		"\t\t\tAirColor = %s," % hexc(p2["AirColor"]),
		"\t\t\tSunColor = %s," % hexc(p2["SunColor"]),
		"\t\t\tSunBrightnessScale = %s," % num(p2["Proposed"]["SunBrightnessScale"]),
		"\t\t\tSkyTint = { %s }," % ", ".join(num(x) for x in sky),
		"\t\t\tSealGlowScale = %s," % num(p2["SealGlowScale"]),
		"\t\t},",
		"\t},",
	]


def render(t, measured):
	meshes, placed = t["Meshes"], t["Placed"]
	by_mesh = {}
	for p in placed:
		if p["Mesh"] not in meshes:
			raise SystemExit("placed piece %s: unknown mesh %s" % (p["Name"], p["Mesh"]))
		if p["CanCollide"] or p["CanTouch"] or p["CanQuery"]:
			raise SystemExit("placed piece %s: collision flags on" % p["Name"])
		by_mesh.setdefault(p["Mesh"], []).append(p)
	unplaced = sorted(k for k in meshes if k not in by_mesh)
	if unplaced:
		raise SystemExit("meshes never placed: " + ", ".join(unplaced))
	cloud = {k for k, m in meshes.items() if m["Kind"] == "cloud"}
	tris = sum(meshes[p["Mesh"]]["Tris"] for p in placed if p["Mesh"] not in cloud)
	cloud_tris = sum(meshes[p["Mesh"]]["Tris"] for p in placed if p["Mesh"] in cloud)
	puffs = {k: PUFFS_OVERRIDE.get(k, measured["Puffs"][k]) for k in cloud}
	puff_total = sum(puffs[p["Mesh"]] for p in placed if p["Mesh"] in cloud) + len(t["FarPuffs"])
	if puff_total != t["Budget"]["Puffs"]:
		raise SystemExit("puffs %d, the export counts %d" % (puff_total, t["Budget"]["Puffs"]))
	if tris > TRIS_MAX or cloud_tris > CLOUD_TRIS_MAX or len(placed) > PIECES_MAX or puff_total > PUFFS_MAX or len(t["Lights"]) > LIGHTS_MAX:
		raise SystemExit("over budget: %d triangles, %d cloud, %d pieces, %d puffs, %d lights" % (tris, cloud_tris, len(placed), puff_total, len(t["Lights"])))
	if abs(t["Rail"]["OuterHeight"] - RAIL_HEIGHT) > 1e-6:
		raise SystemExit("outer rail %s, the owner's is %s" % (t["Rail"]["OuterHeight"], RAIL_HEIGHT))
	for key, m in meshes.items():
		mod = m["Module"]
		if (mod.startswith("Lm") or mod == "WingPylon" or re.match(r"^Island\d*$", mod)) and any(p["CastShadow"] for p in by_mesh[key]):
			raise SystemExit("%s casts a shadow (owner 2026-11-30: CastShadow off)" % key)
		if "arch" in mod.lower() or "arch" in key.lower():
			raise SystemExit("%s: no arches over the lanes (owner 2026-11-30, pylons)" % key)

	band = t["LaneBand"]
	out = [
		"--!nonstrict",
		"-- Generated by tools/blender/arena/gen_raga_arena_late.py from tools/blender/arena/raga_b_layout.json. Do not edit by hand.",
		"-- Big Raga's sky arena B \"Last light\" (design doc 4.37 \"Big Raga's sky arena, B\", 7 \"Join size\"; BOSS_EVENT_SPEC \"Sky arena B\";",
		"-- docs/ARENA_RAGA_B_EXPORT.md; owner 2026-11-30): his per-boss late data, in ServerStorage.LateData, delivered to",
		"-- ReplicatedStorage.LateData with his event and removed after it; never loaded at join. Client/BossRagaArenaView places it.",
		"-- Studs, Roblox axes, relative to the arena centre on the deck. Meshes[key]: Asset (0 = not uploaded: the builder lays a stand-in",
		"-- Part of Size in StandIn), Triangles, Size (the mesh's box), Placed (one CFrame a piece: the box centre, so no Center), CastShadow,",
		"-- Module (the export's), Kind (mesh, glow, cloud), Texture (an Images key), Glow (Neon), Puffs (cloud rows), BandEdge and Extents",
		"-- (the inner kerb and outer rail sectors on the lane band's edges: { RMin, RMax, YMin, YMax } of the placed mesh's vertices, one a",
		"-- Placed entry; their boxes reach into the band though no vertex does, so they get no box stand-in). A real mesh's CFrame is",
		"-- Placed * CFrame.Angles(0, math.pi, 0) (ImportTurn), a stand-in's has no turn. Every piece has CanCollide, CanTouch and CanQuery",
		"-- off; Colliders is the deck ring (proposed). FarPuffs and Primitives (the cloud sea) are drawn by the builder, not meshes.",
		"-- Lights, lighting values and effect sizes are proposed. Pieces %d of %d, triangles %d of %d (clouds %d of %d),"
		% (len(placed), PIECES_MAX, tris, TRIS_MAX, cloud_tris, CLOUD_TRIS_MAX),
		"-- puffs %d of %d, unique meshes %d, lights %d of %d. No integer of 6+ digits in the data: tests read those as asset ids."
		% (puff_total, PUFFS_MAX, len(meshes), len(t["Lights"]), LIGHTS_MAX),
		"local Data = {",
		"\tImportTurn = %s," % ("true" if t["ImportTurn"] else "false"),
		"\tBudget = { Pieces = %d, PiecesMax = %d, Triangles = %d, CloudTriangles = %d, CloudTrianglesMax = %d, Puffs = %d, PuffsMax = %d, Lights = %d, LightsMax = %d },"
		% (len(placed), PIECES_MAX, tris, cloud_tris, CLOUD_TRIS_MAX, puff_total, PUFFS_MAX, len(t["Lights"]), LIGHTS_MAX),
		"\tLaneBand = { InnerRadius = %s, OuterRadius = %s, Slack = %s }," % (num(band["InnerRadius"]), num(band["OuterRadius"]), num(band["Slack"])),
		"\tRail = { OuterHeight = %s }," % num(t["Rail"]["OuterHeight"]),
		"\tImages = {",
	]
	for key, row in sorted(t["Images"].items()):
		out.append("\t\t%s = { Asset = 0, StandIn = %s }," % (key, hexc(TEXTURE_STANDIN[key])))
	out.extend(["\t},", "\tMeshes = {"])
	for key, m in sorted(meshes.items()):
		ps = by_mesh[key]
		shadows = {p["CastShadow"] for p in ps}
		if len(shadows) != 1:
			raise SystemExit("%s: CastShadow differs between its pieces" % key)
		if any(abs(a - b) > 1e-3 for p in ps for a, b in zip(p["Size"], m["Size"])):
			raise SystemExit("%s: a piece's Size is not its mesh's" % key)
		standin = m.get("StandIn") or (TEXTURE_STANDIN[m["Texture"]] if m.get("Texture") else BAND_EDGE_STANDIN)
		out.append("\t\t%s = {" % key)
		out.append("\t\t\tAsset = 0,")
		out.append("\t\t\tTriangles = %d," % m["Tris"])
		out.append("\t\t\tSize = %s," % v3(m["Size"]))
		out.append("\t\t\tStandIn = %s," % hexc(standin))
		out.append("\t\t\tCastShadow = %s," % ("true" if shadows.pop() else "false"))
		out.append("\t\t\tModule = %s," % lua_str(m["Module"]))
		out.append("\t\t\tKind = %s," % lua_str(m["Kind"]))
		if m.get("Texture"):
			out.append("\t\t\tTexture = %s," % lua_str(m["Texture"]))
		if m.get("Glow"):
			out.append("\t\t\tGlow = { Color = %s, Strength = %s }," % (hexc(m["Glow"]["Color"]), num(m["Glow"]["Strength"])))
		if m.get("DoubleSided"):
			out.append("\t\t\tDoubleSided = true,")
		if key in cloud:
			out.append("\t\t\tPuffs = %d," % puffs[key])
		if m.get("BandEdge"):
			ext = {e["Name"]: e for e in measured["Extents"][key]}
			out.append("\t\t\tBandEdge = true,")
			out.append("\t\t\tExtents = {")
			for p in ps:
				e = ext[p["Name"]]
				if e["YMax"] > band["Slack"] and e["RMax"] > band["InnerRadius"] + 0.05 and e["RMin"] < band["OuterRadius"] - 0.05:
					raise SystemExit("%s: a vertex enters the lane band" % p["Name"])
				out.append("\t\t\t\t{ RMin = %s, RMax = %s, YMin = %s, YMax = %s }," % (num(e["RMin"]), num(e["RMax"]), num(e["YMin"]), num(e["YMax"])))
			out.append("\t\t\t},")
		out.append("\t\t\tPlaced = {")
		for p in ps:
			out.append("\t\t\t\t%s," % cframe(p["CFrame"]))
		out.append("\t\t\t},")
		out.append("\t\t},")
	out.extend(["\t},", "\tPrimitives = {"])
	for row in t["Primitives"]:
		out.append(
			"\t\t{ Name = %s, Shape = %s, Y = %s, Wave = %s, RingRadii = { %s }, Color = %s, FarColor = %s, FadeStart = %s, FadeEnd = %s, CastShadow = %s },"
			% (
				lua_str(row["Name"]),
				lua_str(row["Shape"]),
				num(row["Y"]),
				num(row["Wave"]),
				", ".join(num(x) for x in row["RingRadii"]),
				hexc(row["Color"]),
				hexc(row["FarColor"]),
				num(row["FadeStart"]),
				num(row["FadeEnd"]),
				"true" if row.get("CastShadow") else "false",
			)
		)
	out.extend(["\t},", "\tFarPuffs = {"])
	for row in t["FarPuffs"]:
		out.append(
			"\t\t{ Name = %s, Group = %s, Pos = %s, Radius = %s, Squash = %s, Top = %s, Side = %s },"
			% (lua_str(row["Name"]), lua_str(row["Group"]), v3(row["Pos"]), num(row["Radius"]), num(row["Squash"]), hexc(row["Top"]), hexc(row["Side"]))
		)
	out.extend(["\t},", "\tColliders = {"])
	for row in t["Colliders"]:
		out.append(
			"\t\t{ Name = %s, Shape = %s, InnerRadius = %s, OuterRadius = %s, TopY = %s, Thickness = %s },"
			% (lua_str(row["Name"]), lua_str(row["Shape"]), num(row["InnerRadius"]), num(row["OuterRadius"]), num(row["TopY"]), num(row["Thickness"]))
		)
	out.extend(["\t},", "\tLights = {"])
	for row in t["Lights"]:
		out.append(
			"\t\t{ Name = %s, Pos = %s, Color = %s, Range = %s, Brightness = %s, Shadows = %s },"
			% (lua_str(row["Name"]), v3(row["Pos"]), hexc(row["Color"]), num(row["Range"]), num(row["Brightness"]), "true" if row.get("Shadows") else "false")
		)
	out.append("\t},")
	out.append("\tLightPool = { Count = %d, Above = 4 }, -- the client moves the lights to the fires nearest the camera" % t["LightPool"]["Count"])
	out.extend(lighting(t["Lighting"]))
	fx = t["Effects"]
	out.extend(["\tEffects = {", "\t\tFlames = {"])
	for row in fx["Flames"]:
		out.append("\t\t\t{ Pos = %s, Size = %s }," % (v3(row["Pos"]), num(row["Size"])))
	out.extend(["\t\t},", "\t\tFalls = { -- strips, 4 corner points each (top two, then bottom two); repeated rows written once"])
	seen = set()
	for row in fx["Falls"]:
		key = json.dumps(row["Points"])
		if key in seen:
			continue
		seen.add(key)
		out.append("\t\t\t{ %s }," % ", ".join(v3(p) for p in row["Points"]))
	out.extend(["\t\t},", "\t\tMist = {"])
	for row in fx["Mist"]:
		out.append("\t\t\t{ Pos = %s, Radius = %s, Squash = %s }," % (v3(row["Pos"]), num(row["Radius"]), num(row["Squash"])))
	out.extend(["\t\t},", "\t\tSeal = { Strength = %s, Phase2Scale = %s }," % (num(fx["Seal"]["Strength"]), num(fx["Seal"]["Phase2Scale"])), "\t},", "}", ""])
	out.extend(
		[
			"-- The uploaded ids (upload_raga_arena_b.py --registry), reviewed rows only; Asset 0 stays a stand-in.",
			'local child = script:FindFirstChild("BossRagaArenaAssets")',
			"local okAssets, Assets = false, nil",
			"if child then",
			"\tokAssets, Assets = pcall(require, child)",
			"end",
			'if okAssets and type(Assets) == "table" then',
			'\tfor _, list in { "Meshes", "Images" } do',
			"\t\tfor key, row in Data[list] do",
			'\t\t\tlocal got = type(Assets[list]) == "table" and Assets[list][key]',
			'\t\t\tlocal id = type(got) == "table" and got.Asset',
			'\t\t\tif type(id) == "number" and id > 0 and id % 1 == 0 then',
			"\t\t\t\trow.Asset = id",
			"\t\t\tend",
			"\t\tend",
			"\tend",
			"end",
			"",
			"return Data",
			"",
		]
	)
	return "\n".join(out)


def format_lua(text):
	exe = shutil.which("stylua")
	if not exe:
		return text
	run = subprocess.run([exe, "--config-path", os.path.join(REPO, "stylua.toml"), "-"], input=text, capture_output=True, text=True)
	if run.returncode != 0:
		raise SystemExit("stylua: " + run.stderr)
	return run.stdout


def main():
	t = json.load(open(LAYOUT))
	if "--measure" in sys.argv[1:]:
		measure(t)
		return
	text = format_lua(render(t, json.load(open(MEASURED))))
	if "--check" in sys.argv[1:]:
		same = os.path.exists(OUT) and open(OUT).read() == text
		print("up to date" if same else "STALE: run gen_raga_arena_late.py")
		raise SystemExit(0 if same else 1)
	os.makedirs(os.path.dirname(OUT), exist_ok=True)
	with open(OUT, "w") as f:
		f.write(text)
	print("wrote %s (%d bytes)" % (os.path.relpath(OUT, REPO), len(text)))


if __name__ == "__main__":
	main()
