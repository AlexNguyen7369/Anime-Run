# Big Raga's sky arena, rendition B "Last light" (owner 2026-11-30: "raga B, pylons, sunset profile yes, budget yes, rail 1.2 yes,
# CastShadow off yes") as Roblox-ready meshes and a placement table. Builds the draft's latest pass unchanged
# (build_raga_arena_v4.py on v3 on v2, rendition B) and writes files only: no upload, no src/.
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v2_model.py                   (once: the approved boss model)
#   blender -b --factory-startup -P tools/blender/arena/export_raga_arena_b.py                         export
#   blender -b --factory-startup -P tools/blender/arena/export_raga_arena_b.py -- --check [--holes]    re-import and render beside the draft
# Export writes build/arena/raga_b/<mesh key>.glb, images/<key>.png, layout.json and the same table as
# tools/blender/arena/raga_b_layout.json (the proposal for the game's table; upload_raga_arena_b.py reads it).
# Pipeline, as the spawn pieces' (tools/blender/plaza/piece_export.py) and the Golden King's A3 export: a mesh holds at most
# TRI_MAX triangles and VERT_MAX corners and is under SIZE_MAX studs; one palette of at most 64 colours, written as vertex
# colours (COLOR_0 holds sRGB numbers); a piece is a module cut by what draws it: the palette, one drawn image (the mesh's UVs),
# one glow (Neon in game) or cloud. Budget (docs/ARENA_REDO_RAGA_DRAFT.md, approved 2026-11-30): 100,000 mesh triangles, 200
# placed pieces, 580 cloud puffs, 12 point lights; the run fails above any of them.
# Lane band (src/shared/BossArenaConfig.luau, read here): no mesh box that stands higher than LANE_SLACK over the deck may cross
# r InnerRadius to InnerRadius + Width. The two kerbs stand ON the band's edges, so their boxes cannot clear it: they are cut in
# 16 sectors, marked BandEdge, proven clear vertex by vertex, and get no stand-in box (see docs/ARENA_RAGA_B_EXPORT.md).
# Frame of the table: studs, Roblox axes (Blender x, z, -y), relative to the arena centre on the deck (the lanes' top).
# A mesh's origin is its box centre, as Roblox makes it on import. Open Cloud's GLB import turns the geometry 180 degrees about
# Y (WORLD2_SPEC "Import turn"): the table's CFrames are the draft's; the builder turns a real mesh (not a stand-in) back.
import hashlib
import json
import math
import os
import re
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ARGV = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
import build_raga_arena_v2 as c  # noqa: E402
import build_raga_arena_v3 as v3  # noqa: E402
import build_raga_arena_v4 as v4  # noqa: E402,F401  (pass 3: registers rendition B's latest values and patches)

OUT = os.path.join(c.BUILD, "raga_b")
IMAGES = os.path.join(OUT, "images")
PROPOSAL = os.path.join(HERE, "raga_b_layout.json")
ORIGINAL = {1: os.path.join(c.OUT, "RagaArenaV4B_01_event_p1.jpg"), 2: os.path.join(c.OUT, "RagaArenaV4B_02_event_p2.jpg")}
CONFIG = os.path.join(c.ROOT, "src", "shared", "BossArenaConfig.luau")
VERT_MAX = 20000  # corners a mesh may hold (piece_export.py)
TRI_MAX = 20000
SIZE_MAX = 2048
PALETTE_MAX = 64
TRIS_BUDGET, PIECES_BUDGET, LIGHTS_MAX, PUFFS_MAX = c.BUDGET["tris"], c.BUDGET["pieces"], c.BUDGET["lights"], c.BUDGET["puffs"]
CLOUD_TRIS_MAX = 60000  # proposed, mine: the doc counts clouds as puffs, not triangles
LANE_SLACK = 0.3  # a mesh box no higher than this over the deck may lie on the band (flat lane sheets, everything under the deck)
EDGE_EPS = 0.01  # as the draft's own lane check: a corner this far over the band's edge is on the edge
RAIL = 1.2  # the outer rail's height (owner 2026-11-30)
SECTORS = 16  # the ring's pieces: 22.5 degrees each, on the detail modules' own grid
IMAGE_MATS = ("laneA", "laneB", "terrace")
RING_MODULES = ("RagaDeck", "RagaDeckDetail", "RagaKerbRelief")  # one ring, cut by zone and sector together
NO_SHADOW = ("RagaLm", "RagaWingPylon", "RagaIsland")  # owner 2026-11-30: CastShadow off on landmarks, pylons and islands
SKIP_TAGS = ("runner", "overlay", "fx", "cloud")
CLOUD_SUB = {"RagaCloudLake": 3, "RagaCloudPeaks": 3, "RagaCloudTowers": 2, "RagaCloudAdrift": 2, "RagaCloudWisps": 2}  # icosphere level: 320 triangles a puff (3, as the draft renders them) near the ring, 80 (2) far out and under the deck
SEEN_FROM_ABOVE = ("RagaCloudLake", "RagaCloudWisps")  # under the deck: faces that look down are never seen
LIGHT_RANGE, LIGHT_BRIGHTNESS = 60, 3.0  # proposed; the draft caps its fire lights at 60 studs, a PointLight's reach
CLOUDS = []  # [name, blobs, material, tag, noise kind] as the draft made them
CTX = {}


def lane_band():
	"""The sky arena's band from the game's own numbers; the draft must build on the same ones."""
	src = open(CONFIG).read()
	inner = float(re.search(r"^BossArenaConfig\.InnerRadius = ([\d.]+)", src, re.M).group(1))
	width = float(re.search(r"^BossArenaConfig\.Width = ([\d.]+)", src, re.M).group(1))
	assert (inner, inner + width) == (c.R_IN, c.R_OUT), (inner, width, c.R_IN, c.R_OUT)
	return inner, inner + width


LANE_IN, LANE_OUT = lane_band()

_cloud_object, _big_puffs = c.cloud_object, v3.big_puffs


def _record_small(name, blobs, sub=2, material="cloud", tag="cloud"):
	CLOUDS.append([name, list(blobs), material, tag, "small"])
	return _cloud_object(name, blobs, sub, material, tag)


def _record_big(name, blobs, material):
	CLOUDS[:] = [r for r in CLOUDS if r[0] != name]  # pass 2 replaces the sea's puffs
	CLOUDS.append([name, list(blobs), material, "cloud", "big"])
	return _big_puffs(name, blobs, material)


c.cloud_object, v3.big_puffs = _record_small, _record_big


def build_draft():
	"""The approved build (pass 3, rendition B) with its own checks and budget assert, no render (no shot name matches)."""
	c.ARGV[:] = ["__no_shot__"]
	del CLOUDS[:]
	CTX.clear()
	os.makedirs(OUT, exist_ok=True)

	def extend(stage, ctx):
		v3.extend(stage, ctx)
		if ctx:
			CTX.update(ctx)

	c.main("B", extend)
	assert c.G["arches"] == "wing" and c.G["sky"] == "sunset", "not rendition B"


def rb(p):
	"""Blender point or vector -> Roblox axes."""
	return [round(p[0], 4), round(p[2], 4), round(-p[1], 4)]


def srgb(lin):
	return tuple(x * 12.92 if x <= 0.0031308 else 1.055 * x ** (1 / 2.4) - 0.055 for x in lin[:3])


def to_hex(col):
	return "#%02X%02X%02X" % tuple(int(round(max(0.0, min(1.0, x)) * 255)) for x in col[:3])


def pixels_of(img):
	w, h = img.size
	a = np.empty(w * h * 4, np.float32)
	img.pixels.foreach_get(a)
	return a.reshape(h, w, 4)


def save_images():
	"""The three drawn images (two lane courses, the terrace paving). They repeat along the ring: the UVs run past 0..1."""
	os.makedirs(IMAGES, exist_ok=True)
	rows = {}
	for name in IMAGE_MATS:
		img = next(n for n in c._mats[name].node_tree.nodes if n.type == "TEX_IMAGE").image
		px8 = np.round(np.clip(pixels_of(img), 0, 1) * 255) / 255
		px8[..., 3] = 1
		out = bpy.data.images.new("RagaB_" + name, img.size[0], img.size[1], alpha=False)
		out.pixels.foreach_set(px8.astype(np.float32).ravel())
		out.filepath_raw, out.file_format = os.path.join(IMAGES, name + ".png"), "PNG"
		out.save()
		rows[name] = {"File": "images/%s.png" % name, "Width": img.size[0], "Height": img.size[1], "Hash": hashlib.sha1(px8.tobytes()).hexdigest()[:16], "Asset": 0, "Repeats": True}
		assert max(img.size) <= 1024, (name, tuple(img.size))
	return rows


def glows():
	"""The draft's glowing materials that stay meshes (Neon in game): name -> colour and strength."""
	out = {}
	for name in ("window", "sunGlow", "sealGlow"):
		b = c.bsdf_of(c._mats[name])
		out[name] = {"Color": to_hex(srgb(b.inputs["Emission Color"].default_value)), "Strength": round(b.inputs["Emission Strength"].default_value, 3)}
	return out


def faces_of(ob, mw=None):
	"""group -> [(points, colour or None, uvs or None, material)] of one module. A group is "Palette", an image key or "Glow_<name>";
	effect faces (flames, cloud falls) are left out."""
	me = ob.data
	uvl = me.uv_layers.active
	out = {}
	for poly in me.polygons:
		name = me.materials[poly.material_index].name
		if name in c.FX_MATS:
			continue
		pts = [(mw @ me.vertices[i].co) if mw else me.vertices[i].co.copy() for i in poly.vertices]
		if name in IMAGE_MATS:
			out.setdefault(name, []).append((pts, None, [tuple(uvl.data[li].uv) for li in poly.loop_indices], name))
		elif c.CLASS.get(name) == "neon":
			out.setdefault("Glow_" + name, []).append((pts, None, None, name))
		else:
			out.setdefault("Palette", []).append((pts, tuple(c.hexc(c.PAL[name])), None, name))
	return out


def cut(faces):
	"""Faces -> parts of at most TRI_MAX triangles and VERT_MAX corners, in face order."""
	parts, cur, corners, tris = [], [], 0, 0
	for f in faces:
		k = len(f[0])
		if cur and (corners + k > VERT_MAX or tris + k - 2 > TRI_MAX):
			parts.append(cur)
			cur, corners, tris = [], 0, 0
		cur.append(f)
		corners, tris = corners + k, tris + k - 2
	parts.append(cur)
	return parts


def turned(faces, turn):
	if not turn:
		return faces
	m = c.Rm(-turn)
	return [([m @ p for p in f[0]],) + tuple(f[1:]) for f in faces]


def box_of(faces, turn=0.0):
	cs, sn = math.cos(turn), math.sin(turn)
	xs, ys, zs = [], [], []
	for f in faces:
		for p in f[0]:
			xs.append(p.x * cs + p.y * sn)
			ys.append(p.y * cs - p.x * sn)
			zs.append(p.z)
	return (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))


def band_reach(faces, turn=0.0):
	"""How far the mesh's box, in a frame turned by `turn` about the centre, reaches into the lane band (0: clear): exact, from the box's
	nearest point to the centre and its farthest corner (the Golden King's test takes the centre's radius less half the diagonal
	instead, a looser bound that a 22.5 degree terrace sector cannot meet). A box no higher than LANE_SLACK over the deck may lie
	on the band: 0."""
	lo, hi = box_of(faces, turn)
	if hi[2] <= LANE_SLACK:
		return 0.0
	rs = [math.hypot(x, y) for x in (lo[0], hi[0]) for y in (lo[1], hi[1])]
	r_min = math.hypot(max(lo[0], -hi[0], 0.0), max(lo[1], -hi[1], 0.0))  # the box's point nearest the centre
	if max(rs) <= LANE_IN - 0.1 or r_min >= LANE_OUT + 0.1:
		return 0.0
	return max(0.0, min(max(rs), LANE_OUT) - max(r_min, LANE_IN))


def fits(faces, turn=0.0):
	lo, hi = box_of(faces, turn)
	return max(hi[i] - lo[i] for i in range(3)) < SIZE_MAX and band_reach(faces, turn) == 0.0


def open_mesh(faces):
	"""True when some edge belongs to one face only: a sheet (cloth, a card, a floor) whose back Roblox would not draw."""
	edges = {}
	for f in faces:
		ks = [(round(p.x, 2), round(p.y, 2), round(p.z, 2)) for p in f[0]]
		for a, b in zip(ks, ks[1:] + ks[:1]):
			e = (a, b) if a < b else (b, a)
			edges[e] = edges.get(e, 0) + 1
	return any(n == 1 for n in edges.values())


def flat(faces):
	"""True when the mesh lies in one level plane (lane sheets, inlays): nothing to shadow, never seen from below."""
	zs = [p.z for f in faces for p in f[0]]
	return max(zs) - min(zs) < 0.2


def face_up(faces):
	"""A level sheet is only ever seen from above: its faces wound downward are turned over. Returns the faces and how many."""
	out, n = [], 0
	for pts, col, uv, name in faces:
		nz = sum((pts[k] - pts[0]).cross(pts[k + 1] - pts[0]).z for k in range(1, len(pts) - 1))
		if nz < 0:
			pts, uv, n = pts[::-1], uv[::-1] if uv else uv, n + 1
		out.append((pts, col, uv, name))
	return out, n


def glb_info(path):
	data = open(path, "rb").read()
	gl = json.loads(data[20 : 20 + int.from_bytes(data[12:16], "little")])
	nodes = [n for n in gl["nodes"] if "mesh" in n]
	prims = [p for m in gl["meshes"] for p in m["primitives"]]
	return [n["name"] for n in nodes], sum(gl["accessors"][p["indices"]]["count"] for p in prims) // 3, sorted({a for p in prims for a in p["attributes"]})


def write_glb(key, faces, texture=None, smooth=False):
	"""One mesh named key, its origin at its box centre. Flat faces own their corners; a smooth one (cloud: faces carry their
	corner normals at [4]) shares them. Returns the mesh's row."""
	lo, hi = (Vector(v) for v in box_of(faces))
	ctr, size = (lo + hi) / 2, hi - lo
	verts, polys, cols, uvs, normals, index = [], [], [], [], [], {}
	h = hashlib.sha1(repr(texture).encode())
	for f in faces:
		pts, col, uv = f[0], f[1], f[2]
		if smooth:
			poly = []
			for p, n in zip(pts, f[4]):
				k = (round(p.x, 3), round(p.y, 3), round(p.z, 3))
				if k not in index:
					index[k] = len(verts)
					verts.append(tuple(p - ctr))
					normals.append(tuple(n))
				poly.append(index[k])
			polys.append(tuple(poly))
		else:
			i = len(verts)
			verts.extend(tuple(p - ctr) for p in pts)
			polys.append(tuple(range(i, i + len(pts))))
			cols.extend([col or (1.0, 1.0, 1.0)] * len(pts))
			uvs.extend(uv or [(0.5, 0.5)] * len(pts))
		for p, q in zip(pts, uv or [()] * len(pts)):
			h.update(b"%.3f,%.3f,%.3f;" % tuple(p))
			h.update(repr([round(x, 4) for x in q]).encode())
		h.update(repr([round(x, 4) for x in col] if col else None).encode())
	tris = sum(len(p) - 2 for p in polys)
	assert tris <= TRI_MAX and len(verts) <= VERT_MAX and max(size) < SIZE_MAX, (key, tris, len(verts), tuple(size))
	me = bpy.data.meshes.new(key)
	me.from_pydata(verts, [], polys)
	has_col = any(f[1] for f in faces)
	if has_col:
		attr = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
		attr.data.foreach_set("color", np.array([(*col, 1.0) for col in cols], np.float32).ravel())
	if texture:
		layer = me.uv_layers.new(name="UVMap")
		layer.data.foreach_set("uv", np.array(uvs, np.float32).ravel())
	me.update()
	if smooth:
		me.shade_smooth()
		me.normals_split_custom_set_from_vertices(normals)
	ob = bpy.data.objects.new(key, me)
	assert ob.name == me.name == key, (ob.name, me.name, key)
	bpy.context.scene.collection.objects.link(ob)
	for o in bpy.context.scene.objects:
		o.select_set(o == ob)
	bpy.context.view_layer.objects.active = ob
	path, new = os.path.join(OUT, key + ".glb"), os.path.join(OUT, key + "_new.glb")
	bpy.ops.export_scene.gltf(filepath=new, export_format="GLB", export_yup=True, use_selection=True, export_apply=True, export_animations=False, export_materials="NONE", export_vertex_color="ACTIVE" if has_col else "NONE", export_texcoords=bool(texture))
	names, got, attrs = glb_info(new)
	want = ["POSITION", "NORMAL"] + (["COLOR_0"] if has_col else []) + (["TEXCOORD_0"] if texture else [])
	if names != [key] or got != tris or attrs != sorted(want):
		os.remove(new)  # the last good GLB stays
		raise AssertionError((key, names, got, tris, attrs))
	os.replace(new, path)
	bpy.data.objects.remove(ob)
	bpy.data.meshes.remove(me)
	area, mix = 0.0, Vector((0, 0, 0))
	for f in faces:
		pts = f[0]
		a = sum(((pts[k] - pts[0]).cross(pts[k + 1] - pts[0])).length for k in range(1, len(pts) - 1)) / 2
		area, mix = area + a, mix + Vector(f[1] or (1, 1, 1)) * a
	row = {"Asset": 0, "Hash": h.hexdigest()[:16], "Tris": tris, "Verts": len(verts), "Size": [round(max(s, 0.05), 3) for s in (size.x, size.z, size.y)], "Center": rb(ctr)}
	if texture:
		row["Texture"] = texture
	elif has_col:
		row["Colors"] = sorted({f[3] for f in faces})
	row["StandIn"] = to_hex(mix / max(area, 1e-9)) if has_col and not texture else None
	row["DoubleSided"] = (not smooth) and open_mesh(faces) and not flat(faces)
	row["KB"] = os.path.getsize(path) // 1024 + 1
	return row


# --- Clouds: the draft's puffs again at a game's detail, buried faces dropped, joined into few meshes ---
def puff(cv, r, squash, kind, sub):
	"""One puff as the draft shapes it (cloud_object, or build_raga_arena_v3.big_puffs for kind "big"), at icosphere level sub.
	Returns its faces: (points, None, None, "cloud", corner normals)."""
	bm = bmesh.new()
	bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
	cv = Vector(cv)
	off = Vector((cv.x * 0.0031, cv.y * 0.0027, 0.5)) if kind == "big" else Vector((cv.x * 0.013, cv.y * 0.017, cv.z * 0.011))
	for v in bm.verts:
		d = v.co.copy()
		if kind == "big":
			k = 1 + 0.32 * noise.noise(d * 1.3 + off) + 0.14 * noise.noise(d * 3.4 + off) + 0.05 * noise.noise(d * 8.0 + off)
		else:
			k = 1 + 0.2 * noise.noise(d * 1.7 + off) + 0.08 * noise.noise(d * 4.1 + off)
		v.co = cv + Vector((d.x * r * k, d.y * r * k, d.z * r * squash * k))
	bm.normal_update()
	faces = [([v.co.copy() for v in f.verts], None, None, "cloud", [v.normal.copy() for v in f.verts]) for f in bm.faces]
	bm.free()
	return faces


def unburied(name, blobs, puffs):
	"""Drops the faces no eye can reach: every corner well inside another puff (0.7 of its size: the noise moves a surface by a
	quarter at most), and under the deck those that look down. Returns the puffs' faces and how many were dropped."""
	ctr = np.array([tuple(b[0]) for b in blobs])
	rad = np.array([[b[1] * 0.7, b[1] * 0.7, b[1] * b[2] * 0.7] for b in blobs])
	out, dropped = [], 0
	for i, faces in enumerate(puffs):
		pts = np.array([tuple(p) for f in faces for p in f[0]]).reshape(len(faces), 3, 3)
		inside = np.zeros(len(faces), bool)
		for j in range(len(blobs)):
			if j != i and np.linalg.norm(ctr[i] - ctr[j]) < blobs[i][1] * 1.4 + blobs[j][1]:
				inside |= ((((pts - ctr[j]) / rad[j]) ** 2).sum(2) < 1).all(1)
		if name in SEEN_FROM_ABOVE:
			inside |= np.array([sum(f[4], Vector()).z < -1.2 for f in faces])  # mean corner normal under -0.4
		keep = [f for f, gone in zip(faces, inside) if not gone]
		dropped += len(faces) - len(keep)
		if keep:
			out.append(keep)
	return out, dropped


def bisect(items):
	"""Puffs (each a list of faces) -> meshes: halved along the longest spread of their centres until a mesh is under SIZE_MAX,
	TRI_MAX and clear of the lane band; what lies wholly under the deck is split off first when the band is what fails."""
	faces = [f for it in items for f in it]
	lo, hi = box_of(faces)
	small = max(hi[i] - lo[i] for i in range(3)) < SIZE_MAX - 2 and len(faces) <= TRI_MAX and len({(round(p.x, 3), round(p.y, 3), round(p.z, 3)) for f in faces for p in f[0]}) <= VERT_MAX
	if small and band_reach(faces) == 0.0:
		return [faces]
	if len(items) == 1:
		items = [[f] for f in items[0]]
		assert len(items) > 1, "a face alone does not fit"
	if small:
		low = [it for it in items if max(p.z for f in it for p in f[0]) <= LANE_SLACK]
		if low and len(low) < len(items):
			return bisect(low) + bisect([it for it in items if max(p.z for f in it for p in f[0]) > LANE_SLACK])
	ctr = [sum((p for f in it for p in f[0]), Vector()) / sum(len(f[0]) for f in it) for it in items]
	axis = max(range(3), key=lambda i: max(q[i] for q in ctr) - min(q[i] for q in ctr))
	order = sorted(range(len(items)), key=lambda i: ctr[i][axis])
	half = len(order) // 2
	return bisect([items[i] for i in order[:half]]) + bisect([items[i] for i in order[half:]])


# --- Effects, lights and the lighting profile: descriptors, not meshes ---
def flames():
	"""Every standing fire: the base centre of its core (a 5-sided cone of 3.4 x its size) and that size."""
	out = []
	for o in bpy.data.objects:
		if o.type != "MESH" or not any(m and m.name == "flameCore" for m in o.data.materials):
			continue
		polys = [p for p in o.data.polygons if o.data.materials[p.material_index].name == "flameCore"]
		assert len(polys) % 5 == 0, o.name
		for k in range(0, len(polys), 5):
			vs = [[o.matrix_world @ o.data.vertices[i].co for i in p.vertices] for p in polys[k : k + 5]]
			base = sum((v[0] for v in vs), Vector()) / 5
			out.append({"Pos": rb(base), "Size": round((vs[0][2].z - base.z) / 3.4, 3)})
	return out


def falls():
	out = []
	for o in bpy.data.objects:
		if o.type == "MESH" and any(m and m.name == "fall" for m in o.data.materials):
			for p in o.data.polygons:
				if o.data.materials[p.material_index].name == "fall":
					out.append({"Points": [rb(o.matrix_world @ o.data.vertices[i].co) for i in p.vertices]})
	return out


def lights(fires):
	"""The 12 pooled fire lights, standing at the fires nearest the hero spot's eye; the client moves them to the 12 fires nearest
	the camera, as the draft does before each shot."""
	eye = c.event_pose(4, c.TH0)[0]
	near = sorted(fires, key=lambda f: (Vector((f["Pos"][0], -f["Pos"][2], f["Pos"][1])) - eye).length)[: c.G["real_lights"]]
	lt = c.G["lights"][0].data if c.G.get("lights") else None
	rows = [{"Name": "FireLight%02d" % (k + 1), "Pos": [f["Pos"][0], round(f["Pos"][1] + 3.4 * f["Size"] + 4, 4), f["Pos"][2]], "Color": to_hex(srgb((1.0, 0.55, 0.22))), "Range": LIGHT_RANGE, "Brightness": LIGHT_BRIGHTNESS, "Shadows": False, "Watts": lt.energy if lt else 60000, "Soft": 4, "Pooled": True} for k, f in enumerate(near)]
	assert 0 < len(rows) <= LIGHTS_MAX, len(rows)
	return rows


# Phase 2 ambient (proposed): #303188 from 5370a164. Ambient x (0.45, 0.5, 0.9) gave #313188, whose R equal to G read a
# fraction above G in Studio and failed raga_phase2_ambient_no_red, so red stays strictly under green.
P2_AMBIENT = "#303188"


def lighting():
	"""The sunset profile as the draft sets it (sky, sun, ambient, air, grade), and Phase 2's darkish grade with no red in it.
	Draft numbers are kept as they are; every Roblox value under "Proposed" is mine and to be tuned in Studio."""
	G = c.G
	az, el, energy, col = G["sun"]
	d = c.pol(math.cos(math.radians(el)), math.radians(az), math.sin(math.radians(el)))
	sk = c.SKIES[G["sky"]]
	amb = tuple(float(x) * G["amb_s"] for x in c.hexc(G["amb"]))
	tint, k, scol, ev = G["p2"]
	assert int(P2_AMBIENT[1:3], 16) < int(P2_AMBIENT[3:5], 16) <= int(P2_AMBIENT[5:7], 16), "Phase 2 ambient carries a red tint"
	assert tint[0] <= tint[1] <= tint[2] and scol[0] <= scol[2] and G["p2_air"][0] <= G["p2_air"][2], "Phase 2 carries a red tint"
	return {
		"Note": "Draft numbers from build_raga_arena_v2/v3/v4.py, rendition B. 'Proposed' rows are Roblox values to tune in Studio. Azimuth: counter-clockwise from +X seen from above, in the draft's frame; Direction: the unit vector toward the sun in the table's frame.",
		"Phase1": {
			"Name": "Sunset (Last light)",
			"Sky": {"Stops": [[deg, hx] for deg, hx in sk["stops"]], "StopsNote": "colour by elevation in degrees; the warm band climbs toward the sun and sinks away from it (sky_image)", "SunDisc": sk["sun"], "CirrusDark": sk["cloud"][0], "CirrusLit": sk["cloud"][1], "CirrusCover": sk["cover"], "CirrusStrength": sk["cirrus"], "Stars": bool(G["stars"]), "StarsAboveDeg": 22},
			"Sun": {"AzimuthDeg": az, "ElevationDeg": el, "Direction": rb(d), "Color": to_hex(srgb(col)), "Strength": energy, "AngleDeg": 2.5},
			"Ambient": {"Color": G["amb"], "Strength": G["amb_s"], "SkyShare": 0.35, "Proposed": {"Ambient": to_hex(amb), "OutdoorAmbient": to_hex(amb)}},
			"Fog": {"Density": G["haze"], "Color": to_hex(srgb(G["haze_col"])), "Anisotropy": 0.4, "HorizonColor": G["far"], "CloudFadeStart": 1400, "CloudFadeEnd": 9000, "Proposed": {"Atmosphere": {"Density": 0.25, "Offset": 0.1, "Color": to_hex(srgb(G["haze_col"])), "Decay": G["far"], "Glare": 0.3, "Haze": 1.2}}},
			"ColorCorrection": {"Exposure": G["exposure"], "Look": G["look"], "Bloom": {"Threshold": 1.2, "Size": 0.6, "Strength": 0.35}, "Proposed": {"ExposureCompensation": G["exposure"], "Brightness": 0, "Contrast": 0.1, "Saturation": 0.05, "TintColor": "#FFFFFF"}},
		},
		"Phase2": {
			"Rule": "darkish for the rest of Phase 2, no red tint (owner 2026-11-06; BOSS_EVENT_SPEC 'Phase 2'). Asserted here: red <= green <= blue in the sky tint, red <= blue in the sun and the air.",
			"SkyTint": list(tint), "SunStrengthScale": k, "SunColor": to_hex(srgb(scol)), "ExposureDelta": ev, "AirColor": to_hex(srgb(G["p2_air"])),
			"WheelGlow": G["p2_wheel"], "SealGlowScale": 4, "BossScale": c.GROWTH,
			"Proposed": {"ColorCorrection": {"TintColor": to_hex(srgb(scol)), "Brightness": -0.08, "Contrast": 0.1, "Saturation": -0.1}, "Ambient": P2_AMBIENT, "SunBrightnessScale": k},
		},
	}


def dump(table, path):
	"""JSON with one row per line in the long lists."""
	lines = ["{"]
	keys = list(table)
	for k in keys:
		val, end = table[k], "" if k == keys[-1] else ","
		if isinstance(val, dict) and val and all(isinstance(x, dict) for x in val.values()):
			lines.append(' "%s": {' % k)
			rows = list(val.items())
			lines.extend('  "%s": %s%s' % (n, json.dumps(r), "" if i == len(rows) - 1 else ",") for i, (n, r) in enumerate(rows))
			lines.append(" }" + end)
		elif isinstance(val, list) and val and all(isinstance(x, dict) for x in val):
			lines.append(' "%s": [' % k)
			lines.extend("  %s%s" % (json.dumps(r), "" if i == len(val) - 1 else ",") for i, r in enumerate(val))
			lines.append(" ]" + end)
		else:
			lines.append(' "%s": %s%s' % (k, json.dumps(val), end))
	lines.append("}")
	with open(path, "w") as f:
		f.write("\n".join(lines) + "\n")
	json.load(open(path))


def short(name):
	return name[4:] if name.startswith("Raga") else name


def zone_of(f):
	"""Where a face of the ring stands: under the band's slack (lane sheets, the hull), on the inner kerb, on the outer rail, or
	on the terrace past the camera zone."""
	zs, rs = [p.z for p in f[0]], [math.hypot(p.x, p.y) for p in f[0]]
	if max(zs) <= LANE_SLACK:
		return "Low"
	if max(rs) <= LANE_IN + EDGE_EPS:
		return "KerbIn"
	assert min(rs) >= LANE_OUT - EDGE_EPS, ("a face over the lane band", min(rs), max(rs), max(zs))
	return "RailOut" if max(rs) <= LANE_OUT + 10 else "Terrace"


def export():
	build_draft()
	images, glow = save_images(), glows()
	meshes, placed, by_shape, used, edge = {}, [], {}, set(), {}

	def emit(key, faces, group, turn, yaws, module, band_edge=False, smooth=False, pos0=None):
		"""One mesh (its frame turned by `turn` about the centre) and its placements, one per yaw about the centre."""
		faces = turned(faces, turn)
		if not smooth and flat(faces):
			faces, n = face_up(faces)
			if n:
				print("TURNED UP %s: %d of %d faces" % (key, n, len(faces)))
		own = key
		same = None
		if not smooth:
			sig = np.array([x for pts, col, uv, _ in faces for p, q in zip(pts, uv or [(0, 0)] * len(pts)) for x in (*p, *q, *(col or (1, 1, 1)))])
			same = next((k for k, other in by_shape.get((group, len(sig)), ()) if np.abs(sig - other).max() < 5e-3), None)
		if same:  # the same mesh under another name (to 0.005 studs): one upload
			key = same
		else:
			row = write_glb(key, faces, group if group in IMAGE_MATS else None, smooth)
			row.update(Module=module, Kind="cloud" if smooth else "glow" if group.startswith("Glow_") else "mesh")
			if group.startswith("Glow_"):
				row.update(Glow=dict(glow[group[5:]], Name=group[5:]), StandIn=glow[group[5:]]["Color"])
			if smooth:
				row.update(StandIn=to_hex(srgb((0.94, 0.95, 0.98))), Glow={"Color": c.G["cloud_emit"][0], "Strength": c.G["cloud_emit"][1], "Name": "cloud"})
			if band_edge:
				row.update(BandEdge=True, StandIn=None)
			meshes[key] = row
			if not smooth:
				by_shape.setdefault((group, len(sig)), []).append((key, sig))
		row = meshes[key]
		used.update(row.get("Colors", ()))
		reach = band_reach(faces)
		assert band_edge or reach == 0.0, (key, reach)
		if band_edge:
			edge[key] = max(edge.get(key, 0.0), reach)
		shadow = not (module.startswith(tuple(short(n) for n in NO_SHADOW)) or group.startswith("Glow_") or row["Size"][1] <= 0.2)  # clouds cast, as the draft's do
		for k, yaw0 in enumerate(yaws):
			yaw = (yaw0 + turn + math.pi) % math.tau - math.pi
			pos = c.Rm(yaw) @ Vector((row["Center"][0], -row["Center"][2], row["Center"][1]))
			cs, sn = math.cos(yaw), math.sin(yaw)
			placed.append({
				"Name": "%s_%02d" % (own, k + 1) if len(yaws) > 1 else own, "Mesh": key, "Pos": rb(pos), "YawDeg": round(math.degrees(yaw), 4),
				"CFrame": rb(pos) + [round(x, 6) for x in (cs, 0, sn, 0, 1, 0, -sn, 0, cs)],
				"Size": row["Size"], "Color": "#FFFFFF", "CastShadow": shadow, "CanCollide": False, "CanTouch": False, "CanQuery": False,
			})

	def name_of(module, group, n=0):
		g = group[5].upper() + group[6:] if group.startswith("Glow_") else group[0].upper() + group[1:]
		return "%s_%s%s" % (module, g, "" if n == 0 else str(n + 1))

	# the ring: the deck, its detail sectors and the kerb relief, in the arena's frame
	ring = {}
	for name, ob, inst, tag, _ in c.REG:
		if name not in RING_MODULES:
			continue
		insts = [o for o in bpy.data.objects if o.data is ob.data]
		assert len(insts) == inst, (name, len(insts), inst)
		if name == "RagaDeck":  # the outer rail's height (owner 2026-11-30: 1.2)
			rail = [p.z for f in faces_of(ob)["Palette"] for p in f[0] if all(LANE_OUT - EDGE_EPS <= math.hypot(q.x, q.y) <= LANE_OUT + 10 for q in f[0])]
			assert abs(max(rail) - RAIL) < 1e-4, max(rail)
		for o in insts:
			for group, faces in faces_of(ob, o.matrix_world).items():
				for f in faces:
					ring.setdefault((zone_of(f), group), []).append(f)
	for (zone, group), faces in sorted(ring.items()):
		if zone == "Low":  # whole rings: under the slack nothing can stand in a runner's way
			for n, part in enumerate(cut(faces)):
				emit(name_of("RingLow", group, n), part, group, 0.0, [0.0], "Ring")
			continue
		step = math.tau / SECTORS
		sectors = {}
		for f in faces:
			ctr = sum(f[0], Vector()) / len(f[0])
			sectors.setdefault(int((math.atan2(ctr.y, ctr.x) % math.tau) / step), []).append(f)
		assert len(sectors) == SECTORS, (zone, group, sorted(sectors))
		for k in sorted(sectors):
			turn = (k + 0.5) * step
			band_edge = zone in ("KerbIn", "RailOut")
			if band_edge:  # on the band's edge: proven by its corners, since its box cannot be
				for f in sectors[k]:
					for p in f[0]:
						r = math.hypot(p.x, p.y)
						assert (r <= LANE_IN + EDGE_EPS or r >= LANE_OUT - EDGE_EPS) and p.z <= 3.0, (zone, r, p.z)
			emit("%s_%02d" % (name_of("Ring" + zone, group), k + 1), sectors[k], group, turn, [0.0], "Ring", band_edge)

	# the other modules, each in its own frame, placed by its instances' turns about the centre
	seen = {}
	for name, ob, inst, tag, _ in c.REG:
		if tag in SKIP_TAGS or name in RING_MODULES:
			continue
		insts = [o for o in bpy.data.objects if o.data is ob.data]
		assert len(insts) == inst, (name, len(insts), inst)
		module = short(name)
		seen[module] = seen.get(module, 0) + 1
		assert seen[module] == 1, module
		yaws, mw = [], None
		for o in insts:
			m = o.matrix_world
			yaw = math.atan2(m[1][0], m[0][0])
			if (m - c.Rm(yaw)).to_3x3().to_scale().length > 1e-4 or m.translation.length > 1e-6:
				assert len(insts) == 1, name  # moved off the centre (an island): its mesh is cut in the arena's frame
				mw = m.copy()
			yaws.append(yaw)
		for group, faces in sorted(faces_of(ob, mw).items()):
			for n, part in enumerate(cut(faces)):
				key = name_of(module, group, n)
				if fits(part):
					emit(key, part, group, 0.0, [0.0] if mw else yaws, module)
					continue
				low = [f for f in part if max(p.z for p in f[0]) <= LANE_SLACK]  # its box crossed the band: what is under the deck apart
				high = [f for f in part if max(p.z for p in f[0]) > LANE_SLACK]
				assert low and fits(high), (key, band_reach(part), band_reach(high))
				emit(key + "_Low", low, group, 0.0, [0.0] if mw else yaws, module)
				emit(key, high, group, 0.0, [0.0] if mw else yaws, module)
	mesh_tris = sum(meshes[p["Mesh"]]["Tris"] for p in placed)
	mesh_pieces = len(placed)

	# clouds: the puffs that fit a MeshPart, merged; the sea's and the horizon bank's are each wider than one may be
	far, puffs_total, mist, dropped = [], 0, [], 0
	for name, blobs, material, tag, kind in CLOUDS:
		if tag != "cloud":
			mist = [{"Pos": rb(b[0]), "Radius": round(b[1], 2), "Squash": b[2]} for b in blobs]
			continue
		puffs_total += len(blobs)
		if max(b[1] for b in blobs) * 2.6 >= SIZE_MAX:
			sea = material == "cloudSea" and kind == "big"
			far.extend({"Name": "%s_%02d" % (short(name), k + 1), "Group": short(name), "Shape": "big" if kind == "big" else "small", "Pos": rb(b[0]), "Radius": round(b[1], 2), "Squash": b[2], "Top": c.G["sea"][0], "Side": c.G["sea"][1], "Far": c.G["far"], "CastShadow": False, "CanCollide": False} for k, b in enumerate(blobs))
			assert sea or name == "RagaCloudBank", name
			continue
		items, n = unburied(name, blobs, [puff(b[0], b[1], b[2], kind, CLOUD_SUB[name]) for b in blobs])
		dropped += n
		parts = bisect(items)
		for k, part in enumerate(parts):
			emit("%s_%02d" % (short(name), k + 1) if len(parts) > 1 else short(name), part, "Cloud", 0.0, [0.0], short(name), smooth=True)
	assert puffs_total == c.PUFFS[0] <= PUFFS_MAX, (puffs_total, c.PUFFS[0])
	cloud_tris = sum(meshes[p["Mesh"]]["Tris"] for p in placed) - mesh_tris
	palette = {n: c.PAL[n] for n in sorted(used)}
	assert len(palette) <= PALETTE_MAX, len(palette)
	largest = max(meshes, key=lambda k: meshes[k]["Tris"])
	assert mesh_tris <= TRIS_BUDGET and len(placed) <= PIECES_BUDGET and cloud_tris <= CLOUD_TRIS_MAX, (mesh_tris, len(placed), cloud_tris)
	for p in placed:  # the lane band again, on what was written: every placed box, by its own numbers
		m = meshes[p["Mesh"]]
		assert m.get("BandEdge") or box_reach(p) == 0.0, (p["Name"], box_reach(p))
	fires = flames()
	lts = lights(fires)
	sea_ob = bpy.data.objects["RagaCloudSea"]
	rings = sorted({round(math.hypot(v.co.x, v.co.y)) for v in sea_ob.data.vertices})
	table = {
		"Generated": "tools/blender/arena/export_raga_arena_b.py from build_raga_arena_v4.py rendition B (pass 3). Do not edit by hand.",
		"Frame": "studs, Roblox axes, relative to the arena centre on the deck (the lanes' top). CFrame: x y z then the 9 rotation numbers, as CFrame.new takes them. A mesh's origin is its box centre.",
		"ImportTurn": True,
		"ImportTurnNote": "Open Cloud's GLB import turns the geometry 180 degrees about Y (WORLD2_SPEC 'Import turn'). The CFrames are the draft's: the builder multiplies a real mesh's CFrame by CFrame.Angles(0, math.pi, 0), a stand-in's not.",
		"LaneBand": {"InnerRadius": LANE_IN, "OuterRadius": LANE_OUT, "Slack": LANE_SLACK, "Source": "src/shared/BossArenaConfig.luau InnerRadius, Width", "EdgePieces": len([p for p in placed if meshes[p["Mesh"]].get("BandEdge")]), "EdgeReach": {k: round(v, 2) for k, v in sorted(edge.items())},
			"Note": "No placed box higher than Slack over the deck crosses the band, except the BandEdge meshes: the inner kerb (to 2.6 studs high) and the outer rail (1.2, studs to 1.45) stand on the band's two edges, so a box round a sector of them reaches EdgeReach studs into it at its corners though no corner of the mesh does. They get no stand-in box."},
		"Budget": {"Triangles": mesh_tris, "TrianglesMax": TRIS_BUDGET, "Pieces": len(placed), "PiecesMax": PIECES_BUDGET, "MeshPieces": mesh_pieces, "CloudPieces": len(placed) - mesh_pieces, "CloudTriangles": cloud_tris, "CloudTrianglesMax": CLOUD_TRIS_MAX, "CloudFacesDropped": dropped,
			"Puffs": puffs_total, "PuffsMax": PUFFS_MAX, "FarPuffs": len(far), "UniqueMeshes": len(meshes), "LargestMesh": largest, "LargestMeshTris": meshes[largest]["Tris"], "MeshTrisMax": TRI_MAX, "Lights": len(lts), "LightsMax": LIGHTS_MAX},
		"Rail": {"OuterHeight": RAIL, "Note": "owner 2026-11-30; the draft builds it at 1.2 (asserted), gold studs on it reach 1.45. Camera zone to r %g level with the deck." % c.CAM_ZONE_R},
		"Palette": palette,
		"Images": images,
		"Meshes": meshes,
		"Placed": placed,
		"Primitives": [{"Name": "CloudSea", "Shape": "WavySheet", "Y": -720.0, "Wave": 60.0, "RingRadii": rings, "Color": c.G["deep"], "FarColor": c.G["far"], "FadeStart": 1400, "FadeEnd": 9000, "CastShadow": False, "CanCollide": False, "Note": "the cloud sea to the horizon (r 60,000): wider than a MeshPart may be; laid by the builder. Not a mesh piece."}],
		"FarPuffs": far,
		"FarPuffsNote": "The sea's 46 puffs and the horizon bank's 30: 980 to 3,830 studs wide before their noise, most wider than a MeshPart may be (2,048); a group with such a puff is listed whole and none of it is exported. Position, radius and squash (height over width) as the draft has them; they count as puffs, not as pieces. How the game draws them is open.",
		"Colliders": [{"Name": "DeckCollider", "Shape": "Ring", "InnerRadius": LANE_IN, "OuterRadius": c.CAM_ZONE_R, "TopY": 0, "Thickness": 4, "CanCollide": True, "Note": "proposed: the one collider; the builder's own deck may stand for it. Every mesh piece is CanCollide, CanTouch and CanQuery off."}],
		"Lights": lts,
		"LightPool": {"Count": len(lts), "Rule": "the client moves the lights to the fires nearest the camera (4 studs over the flame), as the draft does before each shot; the other fires only glow", "Fires": len(fires)},
		"Lighting": lighting(),
		"Effects": {
			"Flames": fires,
			"Falls": falls(),
			"FallsNote": "cloud falls (dais spouts, islands, landmarks): translucent strips in the draft, #F4F8FF at 0.5; Beams vanish past about 500 studs, so meshes or particles in game",
			"Mist": mist,
			"RiseBeam": {"Cones": [[150, 205], [96, 120], [125, 160], [60, 80]], "Height": 900, "BaseY": c.DAIS_TOP, "Color": "#FFE9B0", "Alpha": 0.035, "Note": "shown only while he rises; a boss effect"},
			"Seal": {"Strength": c.G["seal"], "Phase2Scale": 4},
		},
	}
	dump(table, os.path.join(OUT, "layout.json"))
	dump(table, PROPOSAL)
	for f in os.listdir(OUT):
		if f.endswith(".glb") and f[:-4] not in meshes:
			os.remove(os.path.join(OUT, f))  # a mesh of an older run
	for key, m in sorted(meshes.items(), key=lambda kv: -kv[1]["Tris"]):
		n = sum(1 for p in placed if p["Mesh"] == key)
		print("MESH %s: %d tris, %d corners, x %d = %d, size %s, %s%s%s" % (key, m["Tris"], m["Verts"], n, m["Tris"] * n, m["Size"], m.get("Texture") or m["Kind"], ", double sided" if m["DoubleSided"] else "", ", band edge" if m.get("BandEdge") else ""))
	print("LANE BAND r %g to %g: %d placed boxes clear; %d kerb and rail sectors on its edges, their boxes reaching %s studs in, no corner inside" % (LANE_IN, LANE_OUT, len(placed) - table["LaneBand"]["EdgePieces"], table["LaneBand"]["EdgePieces"], sorted({round(v, 2) for v in edge.values()})))
	print("EXPORT B: %d unique meshes, %d placed pieces (limit %d; %d cloud), %d mesh triangles (limit %d), %d cloud triangles (limit %d, %d buried faces dropped); largest mesh %s %d; palette %d of %d; images %d; lights %d (limit %d); puffs %d (limit %d; %d far, not meshes); flames %d, falls %d" % (
		len(meshes), len(placed), PIECES_BUDGET, len(placed) - mesh_pieces, mesh_tris, TRIS_BUDGET, cloud_tris, CLOUD_TRIS_MAX, dropped, largest, meshes[largest]["Tris"], len(palette), PALETTE_MAX, len(images), len(lts), LIGHTS_MAX,
		puffs_total, PUFFS_MAX, len(far), len(fires), len(table["Effects"]["Falls"])))


def box_reach(p):
	"""A placed row's box against the lane band, from the table's own numbers (Pos, Size, YawDeg)."""
	(x, y, z), (sx, sy, sz), yaw = p["Pos"], p["Size"], math.radians(p["YawDeg"])
	bx, by = c.Rm(-yaw) @ Vector((x, -z, 0)), None
	pts = [Vector((bx.x + a * sx / 2, bx.y + b * sz / 2, y + d * sy / 2)) for a in (-1, 1) for b in (-1, 1) for d in (-1, 1)]
	return band_reach([(pts, None, None, "")])


# --- The check: the exports alone, placed from the table, under the draft's sky, sun, boss, runners and camera ---
def game_material(key, row, images):
	"""How the game draws a mesh: its vertex colours (sRGB numbers) or its image, matt; one side unless DoubleSided."""
	m = bpy.data.materials.new("Game_" + key)
	nt = m.node_tree
	b = c.bsdf_of(m)
	b.inputs["Roughness"].default_value = 0.85
	if row.get("Texture"):
		tex = nt.nodes.new("ShaderNodeTexImage")
		tex.image = images[row["Texture"]]
		nt.links.new(tex.outputs["Color"], b.inputs["Base Color"])
	else:
		at = nt.nodes.new("ShaderNodeVertexColor")
		at.layer_name = "Col"
		nt.links.new(at.outputs["Color"], b.inputs["Base Color"])
	m.use_backface_culling = not row["DoubleSided"]
	return m


def reimport(table):
	"""Removes every arena and cloud mesh of the draft and stands the exported GLBs in from the table. The draft's own flame,
	fall and mist objects stay (effects), and its cloud sea sheet stays for the CloudSea primitive."""
	scene = bpy.context.scene
	gone = 0
	for name, ob, inst, tag, _ in list(c.REG):
		if tag == "mesh" or (tag == "cloud" and name != "RagaCloudSea"):
			me = ob.data
			for o in [o for o in bpy.data.objects if o.data is me]:
				bpy.data.objects.remove(o)
				gone += 1
			bpy.data.meshes.remove(me)
	images = {k: bpy.data.images.load(os.path.join(OUT, r["File"])) for k, r in table["Images"].items()}
	mats, source = {}, {}
	for key, row in table["Meshes"].items():
		before = set(scene.objects)
		bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, key + ".glb"))
		new = [o for o in set(scene.objects) - before if o.type == "MESH"]
		assert len(new) == 1, (key, new)
		ob = new[0]
		me = ob.data
		assert sum(len(p.vertices) - 2 for p in me.polygons) == row["Tris"], key
		size = [max(v.co[i] for v in me.vertices) - min(v.co[i] for v in me.vertices) for i in range(3)]
		assert all(abs(a - b) < 0.06 for a, b in zip((size[0], size[2], size[1]), row["Size"])), (key, size, row["Size"])
		if me.color_attributes:
			attr = me.color_attributes[0]
			attr.name = "Col"
			a = np.empty(len(attr.data) * 4, np.float32)
			attr.data.foreach_get("color", a)
			a = a.reshape(-1, 4)
			a[:, :3] = np.where(a[:, :3] <= 0.04045, a[:, :3] / 12.92, ((a[:, :3] + 0.055) / 1.055) ** 2.4)  # the file holds sRGB numbers
			attr.data.foreach_set("color", a.ravel())
		if row["Kind"] == "mesh":
			mats[key] = game_material(key, row, images)
		me.materials.clear()
		me.materials.append(mats[key] if row["Kind"] == "mesh" else c._mats[row["Glow"]["Name"]])
		for col in list(ob.users_collection):
			col.objects.unlink(ob)
		source[key] = ob
	for p in table["Placed"]:
		o = source[p["Mesh"]].copy()
		x, y, z = p["Pos"]
		o.matrix_world = c.T((x, -z, y)) @ c.Rm(math.radians(p["YawDeg"]))
		o.visible_shadow = p["CastShadow"]
		scene.collection.objects.link(o)
	for group, kind in (("CloudSeaPuffs", "big"), ("CloudBank", "small")):  # the far puffs, drawn from the table as the draft shapes them
		blobs = [(Vector((r["Pos"][0], -r["Pos"][2], r["Pos"][1])), r["Radius"], r["Squash"]) for r in table["FarPuffs"] if r["Group"] == group]
		ob = _big_puffs("Chk" + group, blobs, "cloudSea") if kind == "big" else _cloud_object("Chk" + group, blobs, 3, "cloudSea", "fx")
	for lt, row in zip(c.G["lights"], table["Lights"]):
		x, y, z = row["Pos"]
		lt.location = (x, -z, y)
	print("REIMPORT: %d draft objects removed, %d meshes read, %d pieces placed" % (gone, len(source), len(table["Placed"])))
	return mats


def shot(sh, path):
	scene = bpy.context.scene
	c.set_spot(CTX["runners"], sh["th"], sh["lane"])
	c.set_phase(scene, CTX["boss"], sh["phase"], sh.get("below", 0.0))
	for o in bpy.data.objects:
		if o.name.startswith(("Overlay", "RagaRiseBeam")):
			o.hide_render = True
	eye, look, fov = sh["cam"]
	c.aim(scene.camera, eye, look, fov)
	v3.extend("shot", dict(CTX, shot=sh))
	png = path[:-4] + ".png"
	scene.render.filepath = png
	bpy.ops.render.render(write_still=True)
	img = bpy.data.images.load(png)
	img.save_render(path, scene=bpy.data.scenes["Convert"])
	bpy.data.images.remove(img)
	os.remove(png)
	im = bpy.data.images.load(path)
	a = pixels_of(im)[..., :3].copy()
	bpy.data.images.remove(im)
	return a


def check():
	table = json.load(open(os.path.join(OUT, "layout.json")))
	assert json.load(open(PROPOSAL)) == table, "raga_b_layout.json is not this export's table"
	build_draft()
	scene = bpy.context.scene
	mats = reimport(table)
	shots = {s["name"]: s for s in c.shots()}
	rows = []
	for phase, name in ((1, "01_event_p1"), (2, "02_event_p2")):
		got = shot(shots[name], os.path.join(OUT, "reimport_%s.jpg" % name))
		src = bpy.data.images.load(ORIGINAL[phase])
		want = pixels_of(src)[..., :3]
		assert want.shape == got.shape, (want.shape, got.shape)
		diff = np.abs(want - got) * 255
		print("CHECK %s: mean difference %.2f of 255, pixels over 24 apart %.1f%% (left: the draft's render, right: the exports placed from the table)" % (name, diff.mean(), (diff.max(2) > 24).mean() * 100))
		rows.append(np.concatenate([want, np.ones((want.shape[0], 8, 3), np.float32), got], axis=1))
	both = np.concatenate([rows[1], np.ones((8, rows[0].shape[1], 3), np.float32), rows[0]], axis=0)  # pixel rows run bottom up: Phase 1 on top
	h, w, _ = both.shape
	out = bpy.data.images.new("RagaBCheck", w, h, alpha=False)
	out.pixels.foreach_set(np.concatenate([both, np.ones((h, w, 1), np.float32)], axis=2).ravel())
	out.save_render(os.path.join(OUT, "reimport_check.jpg"), scene=bpy.data.scenes["Convert"])
	print("CHECK ->", os.path.join(OUT, "reimport_check.jpg"), "(top: Phase 1, bottom: Phase 2)")
	if "--holes" in ARGV:  # one-sided as Roblox draws against both sides drawn: what changes is a face seen from behind
		flags = {k: m.use_backface_culling for k, m in mats.items()}
		for name in ("01_event_p1", "04_event_lane7", "05_event_half_lap", "06_wide"):
			frames = []
			for tag in ("game", "both"):
				for k, m in mats.items():
					m.use_backface_culling = flags[k] if tag == "game" else False
				c._mats["cloud"].use_backface_culling = tag == "game"  # the clouds' dropped faces must not open a view inside
				frames.append(shot(shots[name], os.path.join(OUT, "holes_%s_%s.jpg" % (name, tag))))
			d = np.abs(frames[0] - frames[1]) * 255
			print("HOLES %s: pixels over 24 apart %.2f%%, mean %.2f" % (name, (d.max(2) > 24).mean() * 100, d.mean()))


if __name__ == "__main__":
	check() if "--check" in ARGV else export()
