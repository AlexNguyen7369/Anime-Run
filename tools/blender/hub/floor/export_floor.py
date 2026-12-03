"""Export of the Sakura Dojo Hub plateau floor (design doc 4.43 item 7 "Floor", WORLD_REDESIGN_SPEC 4.5; owner approved
2026-11-30; tile size, texture and band layout proposed). Builds the layout draft (tools/blender/plaza/draft_sakura_hub.py,
imported, never edited) exactly as its renders do, then takes:
  Paving   H_Floor's up-facing faces with floor_kit's concentric UVs (U round the spawn, one unit = one 16-stud tile; V = r / 16),
           cut into parts of at most VERT_MAX corners by bearing (Paving, Paving2, ...). TextureID: floor_tile_w<n>.png.
  Bands    the five raised stone kerbs (Floor_Band_*) joined, with their own UVs (U = arc length / 8, V across).
           TextureID: floor_band_w<n>.png.
H_Floor's rim skirt (the plateau edge down to the ground, flat stone colour, no tile UVs) is not exported: the terrain /
plateau stand-ins already draw that edge.

HubTerrace (owner 2026-11-30, F5: the spawn terrace steps get the same paving): floor_kit.terrace_faces(), parts
  Paving   the three step tops (SpawnArea.TERRACE 26 / 20 / 14, step 0.8, tops y 1.8 / 2.6 / 3.4) each 0.05 over its stand-in
           step's top, ring UVs with a whole number of 16-stud tiles per step; the top step is paved from the kept spawn
           disc (r 9.5) out. TextureID: floor_tile_w<n>.png.
  Risers   the three step faces, 0.05 outside the stand-in steps' sides, from the level below (floor 1.05 or the lower
           step's paving) up to the step's paving, kerb UVs. TextureID: floor_band_w<n>.png.
  Same frame as HubFloor (Pos (0, 0, 0), identity), its own GLB HubTerrace.glb.

One GLB per piece, build/hub/pieces/floor_w<n>/HubFloor.glb and HubTerrace.glb, no material or image inside (the textures are uploaded as images and set
as each MeshPart's TextureID per world), plus the two textures copied beside it. Frame: the GLB's frame is the plaza frame
(x, y up, z; spawn at (0, 0), floor top y 1.0), so the piece stands at Pos (0, 0, 0), Face (0, 1) (identity CFrame).
If World 2's geometry is the same as World 1's, World 2 keeps only its two textures.

Headless: blender -b --factory-startup -P tools/blender/hub/floor/export_floor.py -- --world 1|2
World 1 must run before World 2.
"""

import hashlib
import json
import math
import os
import shutil
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "dressing"))
sys.path.insert(0, os.path.join(HERE, "..", "..", "plaza"))
sys.dont_write_bytecode = True

import floor_kit as fk  # noqa: E402
import hub_export as hx  # noqa: E402
import piece_export  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
WORLD = int(ARGV[ARGV.index("--world") + 1]) if "--world" in ARGV else 1
HUB = (118.0, -80.0)  # SpawnArea.CENTRE: hub-local (x, z) = plaza (x, z) + HUB
BUDGET_BANDS = 1500  # WORLD_REDESIGN_SPEC 4.5, about (proposed)


def build_draft(world):
	import draft_sakura_hub as ds
	import numpy as np

	roads1, roads2 = ds.Roads(1), ds.Roads(2)

	class Both:
		def dist(self, pts):
			return np.minimum(roads1.dist(pts), roads2.dist(pts))

	both = Both()
	plateau = ds.Plateau(both)
	terrain = ds.Terrain(plateau, both)
	terrain.slopes()
	ds.place_w2_islands(plateau, terrain)
	ds.blender_build(world, roads1 if world == 1 else roads2, both, plateau, terrain, True)
	bpy.context.view_layer.update()


def faces_of(ob, keep):
	"""[(corners [(x, y, z)], uvs [(u, v)])] of ob's faces that keep(poly) accepts, in world space."""
	me, mw = ob.data, ob.matrix_world
	uv = me.uv_layers[0].data
	out = []
	for poly in me.polygons:
		if keep(poly):
			out.append(([tuple(mw @ me.vertices[v].co) for v in poly.vertices], [tuple(uv[li].uv) for li in poly.loop_indices]))
	return out


def _normal_z(pts):
	"""z of the (unnormalised) face normal, Newell's method."""
	return sum((a[0] - b[0]) * (a[1] + b[1]) for a, b in zip(pts, pts[1:] + pts[:1]))


def part(name, faces):
	verts, polys, uvs = [], [], []
	flipped = 0
	for pts, uv in faces:
		if _normal_z(pts) < 0:  # Roblox draws one side: every face must look up (the draft's floor quads wind downward)
			pts, uv = pts[::-1], uv[::-1]
			flipped += 1
		i = len(verts)
		verts.extend(pts)
		polys.append(tuple(range(i, i + len(pts))))
		uvs.extend(uv)
	me = bpy.data.meshes.new(name)
	me.from_pydata(verts, [], polys)
	layer = me.uv_layers.new(name="UVMap")
	for k, u in enumerate(uvs):
		layer.data[k].uv = u
	me.update()
	ob = bpy.data.objects.new(name, me)
	assert ob.name == name, ob.name
	bpy.context.scene.collection.objects.link(ob)
	xs, ys, zs = zip(*verts)
	lo, hi = (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))
	size = [hi[j] - lo[j] for j in range(3)]
	ntris = sum(len(p) - 2 for p in polys)
	up = sum(1 for p in me.polygons if p.normal.z > 0.05)
	assert ntris <= piece_export.TRI_MAX and len(verts) <= piece_export.VERT_MAX and max(size) < piece_export.SIZE_MAX, (name, ntris, len(verts), size)
	c = [(lo[j] + hi[j]) / 2 for j in range(3)]
	geo = hashlib.sha1(repr([tuple(round(x, 4) for x in v) for v in verts] + [tuple(round(x, 5) for x in u) for u in uvs]).encode()).hexdigest()[:16]
	row = {"Tris": ntris, "Corners": len(verts), "Size": [round(size[0], 3), round(size[2], 3), round(size[1], 3)], "Center": [round(c[0], 3), round(c[2], 3), round(-c[1], 3)], "UpFaces": up, "Faces": len(polys), "FlippedToFaceUp": flipped, "Hash": geo}
	row["CenterHubLocal"] = [round(row["Center"][0] + HUB[0], 3), row["Center"][1], round(row["Center"][2] + HUB[1], 3)]
	return ob, row


def export_terrace():
	"""HubTerrace.glb: parts Paving (up) and Risers (outward), read back and checked. Returns (parts, path)."""
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	for me in list(bpy.data.meshes):
		bpy.data.meshes.remove(me)
	f = fk.terrace_faces()
	obs, parts = [], {}
	for name, kind in (("Paving", "tile"), ("Risers", "band")):
		ob, row = part(name, f[name])
		row["TextureID"] = "floor_%s_w%d.png" % (kind, WORLD)
		obs.append(ob)
		parts[name] = row
	bad = []
	if parts["Paving"]["UpFaces"] != parts["Paving"]["Faces"]:
		bad.append(("Paving", "faces not facing up"))
	ris = bpy.data.objects["Risers"].data
	outward = sum(1 for p in ris.polygons if p.normal.x * p.center.x + p.normal.y * p.center.y > 0 and abs(p.normal.z) < 1e-4)
	parts["Risers"]["OutwardFaces"] = outward
	if outward != len(ris.polygons):
		bad.append(("Risers", "faces not facing outward", len(ris.polygons) - outward))
	path = os.path.join(hx.out_dir("floor", WORLD), "HubTerrace.glb")
	bpy.ops.object.select_all(action="DESELECT")
	for ob in obs:
		ob.select_set(True)
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, use_selection=True, export_apply=True, export_animations=False, export_materials="NONE", export_texcoords=True, export_normals=True)
	info = hx.glb_info(path)
	if sorted(info) != sorted(parts):
		bad.append(("parts", sorted(info), sorted(parts)))
	for k, r in parts.items():
		if k in info and (info[k]["Tris"] != r["Tris"] or not info[k]["UV"] or not info[k]["Normal"]):
			bad.append((k, info[k], r["Tris"]))
	print("REIMPORT terrace w%d:" % WORLD, "ok" if not bad else bad, flush=True)
	assert not bad, bad
	return parts, path


def main():
	build_draft(WORLD)
	floor = bpy.data.objects["H_Floor"]
	tile_mats = {i for i, mt in enumerate(floor.data.materials) if mt and mt.name.startswith("floor_tile")}
	paving = faces_of(floor, lambda p: p.material_index in tile_mats)
	skirt = sum(len(p.vertices) - 2 for p in floor.data.polygons if p.material_index not in tile_mats)
	bands = []
	band_tris = {}
	for ob in sorted((o for o in bpy.data.objects if o.name.startswith("Floor_Band_")), key=lambda o: o.name):
		f = faces_of(ob, lambda p: True)
		band_tris[ob.name] = sum(len(p) - 2 for p, _ in f)
		bands += f
	# cut the paving by bearing round the spawn into parts under VERT_MAX corners
	paving.sort(key=lambda f: math.atan2(sum(p[1] for p in f[0]), sum(p[0] for p in f[0])))
	chunks, cur, n = [], [], 0
	for f in paving:
		if n + len(f[0]) > piece_export.VERT_MAX:
			chunks.append(cur)
			cur, n = [], 0
		cur.append(f)
		n += len(f[0])
	chunks.append(cur)
	# a clean scene: only the parts go in the GLB
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	for me in list(bpy.data.meshes):
		bpy.data.meshes.remove(me)
	obs, parts = [], {}
	for i, ch in enumerate(chunks):
		ob, row = part("Paving" if i == 0 else "Paving%d" % (i + 1), ch)
		row["TextureID"] = "floor_tile_w%d.png" % WORLD
		obs.append(ob)
		parts[ob.name] = row
	ob, row = part("Bands", bands)
	row["TextureID"] = "floor_band_w%d.png" % WORLD
	row["Bands"] = band_tris
	obs.append(ob)
	parts["Bands"] = row
	folder = hx.out_dir("floor", WORLD)
	path = os.path.join(folder, "HubFloor.glb")
	bpy.ops.object.select_all(action="DESELECT")
	for ob in obs:
		ob.select_set(True)
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, use_selection=True, export_apply=True, export_animations=False, export_materials="NONE", export_texcoords=True, export_normals=True)
	# read back: names, triangles, UVs, and the UVs against the source
	info = hx.glb_info(path)
	bad = []
	if sorted(info) != sorted(parts):
		bad.append(("parts", sorted(info), sorted(parts)))
	for k, r in parts.items():
		if k in info and (info[k]["Tris"] != r["Tris"] or not info[k]["UV"] or not info[k]["Normal"]):
			bad.append((k, info[k], r["Tris"]))
		if r["UpFaces"] != r["Faces"]:
			bad.append((k, "faces not facing up", r["Faces"] - r["UpFaces"]))
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=path)
	for ob in set(bpy.data.objects) - before:
		if ob.type != "MESH":
			continue
		name = ob.data.name.split(".")[0]
		src = bpy.data.objects[name].data
		a = sorted((u.uv[0], u.uv[1]) for u in ob.data.uv_layers[0].data)
		b = sorted((u.uv[0], u.uv[1]) for u in src.uv_layers[0].data)
		a, b = sorted(set((round(x, 3), round(y, 3)) for x, y in a)), sorted(set((round(x, 3), round(y, 3)) for x, y in b))
		diff = len(set(a) ^ set(b))
		if diff > len(b) * 0.01:  # rounding at the 3rd decimal may split a few; more is a real change
			bad.append((name, "UVs differ after re-import", diff, len(b)))
		lo = [min(v.co[j] for v in ob.data.vertices) for j in range(3)]
		lo2 = [min(v.co[j] for v in src.vertices) for j in range(3)]
		if max(abs(lo[j] - lo2[j]) for j in range(3)) > 1e-3:
			bad.append((name, "box moved after re-import", lo, lo2))
	print("REIMPORT floor_w%d:" % WORLD, "ok" if not bad else bad, flush=True)
	assert not bad, bad
	terrace_parts, terrace_path = export_terrace()
	for kind in ("tile", "band"):
		shutil.copy2(os.path.join(hx.ROOT, "assets", "hub_pieces", "floor", "floor_%s_w%d.png" % (kind, WORLD)), folder)
	images = {}
	for kind in ("tile", "band"):
		p = os.path.join(folder, "floor_%s_w%d.png" % (kind, WORLD))
		im = bpy.data.images.load(p)
		images["floor_%s_w%d.png" % (kind, WORLD)] = {"File": os.path.relpath(p, hx.ROOT), "Pixels": list(im.size), "Bytes": os.path.getsize(p), "StudsPerTile": [16, 16] if kind == "tile" else [8, 2]}
	shared = False
	if WORLD == 2:
		m1 = json.load(open(os.path.join(hx.ROOT, "assets", "hub_pieces", "floor", "export_manifest_w1.json")))
		p1 = m1["Pieces"]["HubFloor"]["Parts"]
		shared = sorted(p1) == sorted(parts) and all(p1[k]["Hash"] == parts[k]["Hash"] for k in parts)
		if shared:
			os.remove(path)
	t_shared = False
	if WORLD == 2:
		t1 = m1["Pieces"].get("HubTerrace", {}).get("Parts", {})
		t_shared = sorted(t1) == sorted(terrace_parts) and all(t1[k]["Hash"] == terrace_parts[k]["Hash"] for k in terrace_parts)
		if t_shared:
			os.remove(terrace_path)
	tris = sum(r["Tris"] for r in parts.values())
	doc = {
		"Set": "floor",
		"World": WORLD,
		"Source": "tools/blender/hub/floor/export_floor.py (draft_sakura_hub.py's H_Floor and floor_kit bands; generated, do not edit)",
		"Frame": "Center / Size: studs in the plaza frame (x, y up, z; spawn (0, 0), floor top y 1.0); CenterHubLocal = SpawnArea's frame (x + 118, y, z - 80). The piece stands at Pos (0, 0, 0), Face (0, 1): identity, before the Open Cloud import's 180 degree turn (PlazaDressing IMPORT_TURN). Each MeshPart is recentred on its own box by the import: put it at its Center.",
		"Folder": os.path.relpath(folder, hx.ROOT),
		"Tris": tris,
		"TrisBands": parts["Bands"]["Tris"],
		"BudgetBands": BUDGET_BANDS,
		"NotExported": {"RimSkirtTris": skirt, "Why": "H_Floor's plateau edge down to the ground (flat stone colour, no tile UVs); the plateau / terrain stand-ins draw it"},
		"Upload": ([] if shared else ["HubFloor"]) + ([] if t_shared else ["HubTerrace"]),
		"YOffsets": {
			"HubFloor": "place 0.05 higher than its mesh (paving top y 1.05 in game; the mesh's own top is y 1.0) so it does not flicker with the floor stand-in Parts' top (y 1.0)",
			"HubTerrace": "built in place: each step's paving is already 0.05 over its stand-in step's top (y 1.85 / 2.65 / 3.45 over 1.8 / 2.6 / 3.4) and each riser 0.05 outside its stand-in step's side (r 26.05 / 20.05 / 14.05); the first riser starts at y 1.05 (HubFloor's lifted top). Place at Pos (0, 0, 0) with no extra offset.",
		},
		"Images": images,
		"Pieces": {
			"HubFloor": {
				"File": m1["Pieces"]["HubFloor"]["File"] if shared else os.path.relpath(path, hx.ROOT),
				"Upload": not shared,
				"Tris": tris,
				"Pos": [0, 0, 0],
				"Face": [0, 1],
				"Collision": "none: CanCollide off; the plain floor stand-in Parts underneath keep collision (WRS 4.5)",
				"Fx": [],
				"Moving": [],
				"Parts": parts,
			},
			"HubTerrace": {
				"File": m1["Pieces"]["HubTerrace"]["File"] if t_shared else os.path.relpath(terrace_path, hx.ROOT),
				"Upload": not t_shared,
				"Tris": sum(r["Tris"] for r in terrace_parts.values()),
				"Pos": [0, 0, 0],
				"Face": [0, 1],
				"Steps": [{"Radius": r, "StandInTop": t, "PavingY": round(t + fk.TERRACE_LIFT, 3), "RiserRadius": r + fk.TERRACE_OUT} for r, t in fk.TERRACE],
				"PavingInnerRadius": fk.TERRACE_DISC_R,
				"Keeps": "the spawn disc (r 9.5) and its neon rim (r 9.0-9.5) as they are; the top step is paved from r 9.5 out",
				"Collision": "none: CanCollide off; SpawnArea's plain terrace steps underneath keep collision",
				"Fx": [],
				"Moving": [],
				"Parts": terrace_parts,
			},
		},
	}
	if not shared:
		doc["Pieces"]["HubFloor"]["Bytes"] = os.path.getsize(path)
	if not t_shared:
		doc["Pieces"]["HubTerrace"]["Bytes"] = os.path.getsize(terrace_path)
	doc["Tris"] = tris + doc["Pieces"]["HubTerrace"]["Tris"]
	out = os.path.join(hx.ROOT, "assets", "hub_pieces", "floor", "export_manifest_w%d.json" % WORLD)
	with open(out, "w") as f:
		json.dump(doc, f, indent=1)
		f.write("\n")
	print("FLOOR w%d: parts %s, %d tris (bands %d of ~%d), rim skirt left out %d tris, GLB %s" % (WORLD, {k: (r["Tris"], r["Corners"]) for k, r in parts.items()}, tris, parts["Bands"]["Tris"], BUDGET_BANDS, skirt, "shared with World 1" if shared else "%d KB" % (os.path.getsize(path) // 1024)), flush=True)
	print("TERRACE w%d: parts %s, GLB %s" % (WORLD, {k: (r["Tris"], r["Corners"]) for k, r in terrace_parts.items()}, "shared with World 1" if t_shared else "%d KB" % (os.path.getsize(terrace_path) // 1024)), flush=True)
	print("MANIFEST", os.path.relpath(out, hx.ROOT), flush=True)


if __name__ == "__main__":
	main()
