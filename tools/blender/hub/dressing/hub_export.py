"""Shared export step for the Sakura Dojo Hub sets (design doc 4.43 "Sakura Dojo Hub", WORLD_REDESIGN_SPEC 4.5; owner approved
every model 2026-11-30). Each set's export_<set>.py builds its pieces with the set's own builder and hands them here.

- Meshes go through tools/blender/plaza/piece_export.run (one 64-colour palette per set, Body/Body2 split at VERT_MAX corners,
  Glow_<name> parts, TRI_MAX / VERT_MAX / SIZE_MAX asserts, reversed copies of faces whose back shows, the smooth corner
  normals of piece_export_smooth.patch) into build/hub/pieces/<set>_w<n>/, never build/plaza/pieces: upload_pieces.py
  rewrites Shared/PlazaPieceAssets from every set in build/plaza/pieces, so hub GLBs must never land there.
- `--check` also runs piece_export's per-piece re-import render (draft mesh beside the re-imported GLB, back faces).
- Every GLB is read back (glb_info): mesh names, triangles, NORMAL / TEXCOORD_0, and how many corners carry a normal that is
  not their face's (smooth shading present).
- manifest() writes assets/hub_pieces/<set>/export_manifest_w<n>.json.
No upload, no ledger, no registry here.
"""

import json
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PLAZA = os.path.abspath(os.path.join(HERE, "..", "..", "plaza"))
if PLAZA not in sys.path:
	sys.path.insert(0, PLAZA)
sys.dont_write_bytecode = True

import build_plaza as bp  # noqa: E402

ROOT = bp.ROOT
ARGV = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []


def out_dir(name, world):
	d = os.path.join(ROOT, "build", "hub", "pieces", "%s_w%d" % (name, world))
	assert os.sep + os.path.join("build", "plaza") not in d, d
	os.makedirs(d, exist_ok=True)
	return d


def export(name, world, pieces):
	"""piece_export.run into build/hub/pieces/<name>_w<world>/ as set hub_<name>. pieces: [(key, M)] in their own frames."""
	import piece_export

	keep = piece_export.OUT
	piece_export.OUT = out_dir(name, world)
	try:
		return piece_export.run("hub_" + name, pieces)
	finally:
		piece_export.OUT = keep


# --- reading a GLB back (no Blender needed) ------------------------------------------------------------------------------
_CT = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
_N = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def _read(gl, binary, i):
	a = gl["accessors"][i]
	v = gl["bufferViews"][a["bufferView"]]
	n, k = a["count"], _N[a["type"]]
	fmt = "<%d%s" % (n * k, _CT[a["componentType"]])
	off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
	flat = struct.unpack_from(fmt, binary, off)
	return [flat[j * k : (j + 1) * k] for j in range(n)] if k > 1 else list(flat)


def glb_info(path):
	"""{mesh name: {Tris, Corners, Normal, UV, SmoothCorners}}; SmoothCorners: corners whose normal is off their face's."""
	data = open(path, "rb").read()
	jl = int.from_bytes(data[12:16], "little")
	gl = json.loads(data[20 : 20 + jl])
	binary = data[20 + jl + 8 :]
	out = {}
	for me in gl["meshes"]:
		tris = corners = smooth = 0
		normal = uv = True
		for p in me["primitives"]:
			at = p["attributes"]
			normal &= "NORMAL" in at
			uv &= "TEXCOORD_0" in at
			pos = _read(gl, binary, at["POSITION"])
			idx = _read(gl, binary, p["indices"]) if "indices" in p else list(range(len(pos)))
			corners += len(pos)
			tris += len(idx) // 3
			if "NORMAL" in at:
				nrm = _read(gl, binary, at["NORMAL"])
				for t in range(0, len(idx), 3):
					a, b, c = (pos[idx[t + j]] for j in range(3))
					u = [b[j] - a[j] for j in range(3)]
					w = [c[j] - a[j] for j in range(3)]
					fn = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]]
					ln = sum(x * x for x in fn) ** 0.5
					if ln < 1e-9:
						continue
					fn = [x / ln for x in fn]
					smooth += sum(1 for j in range(3) if sum(fn[q] * nrm[idx[t + j]][q] for q in range(3)) < 0.999)
		out[me["name"]] = {"Tris": tris, "Corners": corners, "Normal": normal, "UV": uv, "SmoothCorners": smooth}
	return out


def readback(folder, rows):
	"""Every GLB of the set read back against the exporter's own row: same part names, same triangles. Returns {key: info}."""
	got, bad = {}, []
	for key, a in rows.items():
		info = glb_info(os.path.join(folder, key + ".glb"))
		got[key] = info
		if sorted(info) != sorted(a["Parts"]):
			bad.append((key, "parts", sorted(info), sorted(a["Parts"])))
		for part, p in a["Parts"].items():
			if part in info and info[part]["Tris"] != p["Tris"]:
				bad.append((key, part, "tris", info[part]["Tris"], p["Tris"]))
	for b in bad:
		print("READBACK FAIL", b, flush=True)
	print("READBACK %s: %d GLBs, %s" % (os.path.basename(folder), len(rows), "ok" if not bad else "%d problems" % len(bad)), flush=True)
	assert not bad, bad
	return got


def roblox(p):
	"""Blender (x, y, z) in a piece's frame -> the frame piece_export's Parts Center uses (Roblox x, y up, z = -Blender y)."""
	return [round(p[0], 3), round(p[2], 3), round(-p[1], 3)]


def body_hex(m):
	return {n: bp.PAL[n] for n in sorted({m.mats[i] for i in m.fm}) if n not in bp.GLOW}


def manifest(set_name, world, folder, rows, info, extra=None, shared=None, meshes=None):
	"""Writes assets/hub_pieces/<set>/export_manifest_w<world>.json. rows: piece_export.run's output. extra: {key: {...}}
	merged into each piece (Fx, Moving, Placement, Kit). shared: {key: w1 file} for pieces whose World 1 GLB serves this world."""
	pieces = {}
	shared = shared or {}
	for key in sorted(rows):
		a = rows[key]
		parts = {}
		for pn, p in sorted(a["Parts"].items()):
			q = {"Tris": p["Tris"], "Corners": p["Verts"], "Size": [round(c, 3) for c in p["Size"]], "Center": [round(c, 3) for c in p["Center"]]}
			if "Glow" in p:
				q["Glow"] = bp.GLOW[pn[5:]][0]
			if key in info and pn in info[key]:
				q["SmoothCorners"] = info[key][pn]["SmoothCorners"]
			parts[pn] = q
		lo = [min(p["Center"][j] - p["Size"][j] / 2 for p in a["Parts"].values()) for j in range(3)]
		hi = [max(p["Center"][j] + p["Size"][j] / 2 for p in a["Parts"].values()) for j in range(3)]
		row = {
			"File": shared.get(key) or os.path.relpath(os.path.join(folder, key + ".glb"), ROOT),
			"Upload": key not in shared,
			"Tris": sum(p["Tris"] for p in a["Parts"].values()),
			"Size": [round(hi[j] - lo[j], 2) for j in range(3)],
			"Hash": a["Hash"],
			"Parts": parts,
		}
		if meshes and key in meshes:
			row["BodyColours"] = body_hex(meshes[key])
		if key not in shared:
			row["Bytes"] = os.path.getsize(os.path.join(folder, key + ".glb"))
		row.update((extra or {}).get(key, {}))
		pieces[key] = row
	up = [k for k, r in pieces.items() if r["Upload"]]
	doc = {
		"Set": set_name,
		"World": world,
		"Source": "tools/blender/hub/%s/export_%s.py through tools/blender/plaza/piece_export.run (generated; do not edit)" % (set_name, set_name),
		"Frame": "Size / Center / Fx 'At' are studs in the piece's own frame as piece_export writes Parts Center: x right, y up, z = Blender -y (the front faces -z). The Open Cloud GLB import recentres each MeshPart on its box and turns the model 180 degrees about Y (Server/PlazaDressing IMPORT_TURN), as for every plaza piece.",
		"Folder": os.path.relpath(folder, ROOT),
		"Tris": sum(r["Tris"] for r in pieces.values()),
		"TrisToUpload": sum(pieces[k]["Tris"] for k in up),
		"Upload": up,
		"Pieces": pieces,
	}
	path = os.path.join(ROOT, "assets", "hub_pieces", set_name, "export_manifest_w%d.json" % world)
	with open(path, "w") as f:
		json.dump(doc, f, indent=1)
		f.write("\n")
	print("MANIFEST", os.path.relpath(path, ROOT), len(pieces), "pieces,", len(up), "to upload,", doc["Tris"], "tris", flush=True)
	return doc


def shared_world(set_name, folder1, rows1, info1, extra, use_world2, meshes=None):
	"""Sets whose meshes and body colours are the same in both worlds: World 2's manifest points at the World 1 GLBs and
	lists World 2's Glow colours (use_world2() registers them)."""
	use_world2()
	shared = {k: os.path.relpath(os.path.join(folder1, k + ".glb"), ROOT) for k in rows1}
	return manifest(set_name, 2, folder1, rows1, info1, extra, shared, meshes)
