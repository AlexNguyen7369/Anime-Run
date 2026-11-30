# The Golden King's arena A3 (BOSS_EVENT_SPEC "The Golden King's arena, A3", owner 2026-11-29) as Roblox-ready meshes and a placement
# table. Builds the approved draft unchanged (build_king_arena_v4.py, rendition A3), writes files only: no upload, no src/.
#   blender -b --factory-startup -P tools/blender/arena/king_model_for_arena.py                       (once: the approved king model)
#   blender -b --factory-startup -P tools/blender/arena/export_king_arena_a3.py                       export
#   blender -b --factory-startup -P tools/blender/arena/export_king_arena_a3.py -- --check [--holes]  re-import and render beside the draft
# Export writes build/arena/king_a3/<mesh key>.glb, images/<key>.png, layout.json and the same table as
# tools/blender/arena/king_a3_layout.json (the proposal for the game's table; upload_king_arena_a3.py reads it).
# The pipeline is the spawn pieces' (tools/blender/plaza/piece_export.py): a mesh holds at most TRI_MAX triangles and VERT_MAX
# corners and is under SIZE_MAX studs, one palette of at most 64 colours for the set; the colours are vertex colours (COLOR_0
# holds sRGB numbers, as tools/blender/world2/export_props.py bake_glb: Roblox reads them as sRGB).
# A piece is one module of the draft cut by what it is drawn with: the palette (vertex colour) or one drawn image (the mesh's
# UVs). Every placed MeshPart is a piece (repeats included); the run fails over 160,000 triangles or 300 pieces.
# Frame of the table: studs, Roblox axes (Blender x, z, -y), relative to the arena centre on the deck (the paving's top).
# A mesh's origin is its box centre, as Roblox makes it on import. Open Cloud's GLB import turns the geometry 180 degrees about
# Y (WORLD2_SPEC "Import turn"): the table's CFrames are the draft's; the builder turns a real mesh (not a stand-in) back.
import hashlib
import json
import math
import os
import sys
from types import SimpleNamespace

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ARGV = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
import build_king_arena_v2 as c  # noqa: E402
import build_king_arena_v3 as v  # noqa: E402
import build_king_arena_v4 as core  # noqa: E402

OUT = os.path.join(c.BUILD, "king_a3")
IMAGES = os.path.join(OUT, "images")
PROPOSAL = os.path.join(HERE, "king_a3_layout.json")
ORIGINAL = os.path.join(c.ROOT, "assets", "arena_draft", "redo", "KingArenaV4A3_01_event_cam.jpg")
VERT_MAX = 20000  # corners a mesh may hold (piece_export.py)
TRI_MAX = 20000
SIZE_MAX = 2048
PALETTE_MAX = 64
TRIS_BUDGET, PIECES_BUDGET = core.BUDGET
LIGHTS_MAX = 12
LANE_IN, LANE_OUT, LANE_SLACK = c.R_IN, c.R_OUT, 0.3  # the lane band; a mesh box over LANE_SLACK high may not cross it
RING_MERGE = {("Bay0", "frieze"): "Bay_Frieze", ("Bay1", "frieze"): "Bay_Frieze"}  # tiny repeats joined into ring sectors (fewer pieces)
TINTS = {"coinsMid": "coins", "coinsDark": "coins"}  # drawn with another material's image under a vertex colour tint
SKIP_TAGS = ("runner", "king", "overlay")
NO_SHADOW_TAGS = ("floor", "backdrop")
LIGHT_RANGE = 60  # proposed: Roblox's largest PointLight range
LIGHT_BRIGHTNESS = {"KingLight": 2.0, "MoundLight": 3.0}  # proposed, tuned in Studio; the draft's watts are kept beside them


def build_draft():
	"""The approved A3 build with its own checks and budget assert, no render (no shot name matches)."""
	c.ARGV[:] = ["__no_shot__"]
	c.OUT = OUT  # the draft's renders folder is not touched
	os.makedirs(OUT, exist_ok=True)
	core.main("A3")


def rb(p):
	"""Blender point or vector -> Roblox axes."""
	return [round(p[0], 4), round(p[2], 4), round(-p[1], 4)]


def srgb(lin):
	return tuple(x * 12.92 if x <= 0.0031308 else 1.055 * x ** (1 / 2.4) - 0.055 for x in lin[:3])


def to_hex(col):
	return "#%02X%02X%02X" % tuple(int(round(max(0.0, min(1.0, x)) * 255)) for x in col[:3])


def image_of(mat):
	"""(image, studs a repeat or None) of a drawn material, None for a flat one. Box-projected images repeat; the others use the UVs."""
	b = c.bsdf_of(mat)
	lk = next((lk for lk in mat.node_tree.links if lk.to_socket == b.inputs["Base Color"]), None)
	if not lk:
		return None
	seen, todo = set(), [lk.from_node]
	while todo:
		n = todo.pop()
		if n in seen:
			continue
		seen.add(n)
		if n.type == "TEX_IMAGE":
			mp = next((lk.from_node for lk in mat.node_tree.links if lk.to_node == n and lk.from_node.type == "MAPPING"), None)
			return n.image, (1 / mp.inputs["Scale"].default_value[0] if mp and n.projection == "BOX" else None)
		todo.extend(lk.from_node for lk in mat.node_tree.links if lk.to_node == n and lk.to_socket.name not in ("Scale",))
	return None


def pixels_of(img):
	w, h = img.size
	a = np.empty(w * h * 4, np.float32)
	img.pixels.foreach_get(a)
	return a.reshape(h, w, 4)


def save_images():
	"""Every drawn image the arena's meshes use, as the game draws it: the two lane inlays with the stone mixed in
	(build_king_arena_v4.soften). Returns key -> row and key -> mean colour."""
	os.makedirs(IMAGES, exist_ok=True)
	rows, mean, tile = {}, {}, {}
	for name, mat in sorted(c._mats.items()):
		got = image_of(mat) if c.CLASS.get(name, "palette") != "fx" else None
		if not got:
			continue
		img, tile[name] = got
		px = pixels_of(img)
		mix = next((n for n in mat.node_tree.nodes if n.type == "MIX" and n.data_type == "RGBA"), None)
		if mix:  # an inlay: keep of the drawing over the stone colour, mixed in linear light as the draft does
			keep, base = mix.inputs["Factor"].default_value, np.array(mix.inputs["A"].default_value[:3])
			lin = np.where(px[..., :3] <= 0.04045, px[..., :3] / 12.92, ((px[..., :3] + 0.055) / 1.055) ** 2.4)
			lin = lin * keep + base * (1 - keep)
			px = px.copy()
			px[..., :3] = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055)
		mean[name] = px[..., :3].reshape(-1, 3).mean(0)
		if name in TINTS:
			continue
		out = bpy.data.images.new("KingA3_" + name, img.size[0], img.size[1], alpha=False)
		px8 = np.round(np.clip(px, 0, 1) * 255) / 255
		px8[..., 3] = 1
		out.pixels.foreach_set(px8.astype(np.float32).ravel())
		out.filepath_raw, out.file_format = os.path.join(IMAGES, name + ".png"), "PNG"
		out.save()
		rows[name] = {"File": "images/%s.png" % name, "Width": img.size[0], "Height": img.size[1], "Hash": hashlib.sha1(px8.tobytes()).hexdigest()[:16], "Asset": 0}
		if tile[name]:
			rows[name]["TileStuds"] = round(tile[name], 3)
		assert max(img.size) <= 1024, (name, tuple(img.size))
	return rows, mean, tile


def box_uv(co, n, scale):
	"""Blender's box projection (blend 0) of an object-space point on a face with normal n, one repeat per scale studs."""
	ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
	x, y, z = co.x / scale, co.y / scale, co.z / scale
	if ax >= ay and ax >= az:
		return ((1 - y) if n.x < 0 else y, z)
	if ay >= az:
		return ((1 - x) if n.y > 0 else x, z)
	return ((1 - y) if n.z > 0 else y, x)


def faces_of(ob, images, mean, tile):
	"""group -> [(points, colour or None, uvs or None)] of one module. A group is "Palette" or an image key; effect faces are left out."""
	me = ob.data
	uvl = me.uv_layers.active
	out = {}
	for poly in me.polygons:
		name = me.materials[poly.material_index].name
		if c.CLASS.get(name, "palette") == "fx":
			continue
		pts = [me.vertices[i].co.copy() for i in poly.vertices]
		key = TINTS.get(name, name)
		if key in images:
			if tile[name]:
				uvs = [box_uv(p, poly.normal, tile[name]) for p in pts]
			else:
				uvs = [tuple(uvl.data[li].uv) for li in poly.loop_indices] if uvl else [(0.0, 0.0)] * len(pts)
			tint = tuple(float(min(1.0, a / b)) for a, b in zip(mean[name], mean[key])) if name in TINTS else None
			out.setdefault(key, []).append((pts, tint, uvs, name))
		else:
			out.setdefault("Palette", []).append((pts, tuple(c.hexc(c.PAL[name])), None, name))
	return out


def cut(faces):
	"""Faces -> parts under SIZE_MAX studs (a grid on the face centres), TRI_MAX triangles and VERT_MAX corners (in face order)."""
	lo = Vector([min(p[i] for f in faces for p in f[0]) for i in range(3)])
	hi = Vector([max(p[i] for f in faces for p in f[0]) for i in range(3)])
	n = [int(math.ceil((hi[i] - lo[i]) / (SIZE_MAX * 0.7))) if hi[i] - lo[i] >= SIZE_MAX else 1 for i in range(3)]
	cells = {}
	for f in faces:
		ctr = sum(f[0], Vector()) / len(f[0])
		cell = tuple(min(n[i] - 1, int((ctr[i] - lo[i]) / max(hi[i] - lo[i], 1e-6) * n[i])) for i in range(3))
		cells.setdefault(cell, []).append(f)
	parts = []
	for cell in sorted(cells):
		cur, corners, tris = [], 0, 0
		for f in cells[cell]:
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
	m = c.R(-turn)
	return [([m @ p for p in pts], col, uv, name) for pts, col, uv, name in faces]


def fits(faces, turn=0.0):
	"""True when the mesh's box, in a frame turned by `turn` about the centre, is under SIZE_MAX and does not cross the lane band
	as the game's test measures it (BossKingTests a3_lanes_clear: the box corners' radii, and the box centre's radius less half
	the box's diagonal); a sheet no higher than LANE_SLACK may lie on the band."""
	cs, sn = math.cos(turn), math.sin(turn)
	xs, ys, zs = [], [], []
	for pts, _, _, _ in faces:
		for p in pts:
			xs.append(p.x * cs + p.y * sn)
			ys.append(p.y * cs - p.x * sn)
			zs.append(p.z)
	sx, sy = max(xs) - min(xs), max(ys) - min(ys)
	if max(sx, sy, max(zs) - min(zs)) >= SIZE_MAX:
		return False
	if max(zs) <= LANE_SLACK:
		return True
	cx, cy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
	rs = [math.hypot(cx + a * sx / 2, cy + b * sy / 2) for a in (-1, 1) for b in (-1, 1)]
	r_min = min(min(rs), max(0.0, math.hypot(cx, cy) - math.hypot(sx, sy) / 2))
	return max(rs) <= LANE_IN - 0.1 or r_min >= LANE_OUT + 0.1


def sweep(faces):
	"""Faces -> [(faces, turn)]: ring sectors in the order of the face centres' angles, each as wide as still fits() in a frame
	turned to the sector's middle. Tried from the widest gaps; the fewest sectors win."""
	ang = sorted(((math.atan2(ctr.y, ctr.x), k) for k, ctr in enumerate(sum(f[0], Vector()) / len(f[0]) for f in faces)))
	n = len(ang)
	gaps = sorted(range(n), key=lambda i: -((ang[i][0] - ang[i - 1][0]) % math.tau if n > 1 else 0))[:10]
	best = None
	for start in gaps:
		order = [(ang[(start + i) % n][0] - ang[start][0]) % math.tau + ang[start][0] for i in range(n)]
		idx = [ang[(start + i) % n][1] for i in range(n)]
		out, i = [], 0
		while i < n:
			grab = lambda k: ([faces[j] for j in idx[i : i + k]], (order[i] + order[i + k - 1]) / 2)
			lo, hi = 1, n - i
			assert fits(*grab(1)), "a face alone crosses the lane band"
			if fits(*grab(hi)):
				lo = hi
			while hi - lo > 1:
				mid = (lo + hi) // 2
				lo, hi = (mid, hi) if fits(*grab(mid)) else (lo, mid)
			out.append(grab(lo))
			i += lo
		if best is None or len(out) < len(best):
			best = out
	return best


def open_mesh(faces):
	"""True when some edge belongs to one face only: a sheet (cloth, a card, a floor) whose back Roblox would not draw."""
	edges = {}
	for pts, _, _, _ in faces:
		ks = [(round(p.x, 2), round(p.y, 2), round(p.z, 2)) for p in pts]
		for a, b in zip(ks, ks[1:] + ks[:1]):
			e = (a, b) if a < b else (b, a)
			edges[e] = edges.get(e, 0) + 1
	return any(n == 1 for n in edges.values())


def flat(faces):
	"""True when the mesh lies in one level plane (floor inlays): nothing to shadow, never seen from below."""
	zs = [p.z for f in faces for p in f[0]]
	return max(zs) - min(zs) < 0.2


def face_up(faces):
	"""A level sheet on the floor is only ever seen from above: its faces wound downward (Blender draws both sides, Roblox one)
	are turned over. Returns the faces and how many were turned."""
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


def write_glb(key, faces, texture):
	"""One mesh named key, its origin at its box centre. Returns the mesh's row."""
	lo = Vector([min(p[i] for f in faces for p in f[0]) for i in range(3)])
	hi = Vector([max(p[i] for f in faces for p in f[0]) for i in range(3)])
	ctr, size = (lo + hi) / 2, hi - lo
	verts, polys, cols, uvs = [], [], [], []
	h = hashlib.sha1(repr(texture).encode())
	for pts, col, uv, _ in faces:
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
	for pts, col, _, _ in faces:
		a = sum(((pts[k] - pts[0]).cross(pts[k + 1] - pts[0])).length for k in range(1, len(pts) - 1)) / 2
		area, mix = area + a, mix + Vector(col or (1, 1, 1)) * a
	row = {"Asset": 0, "Hash": h.hexdigest()[:16], "Tris": tris, "Verts": len(verts), "Size": [round(max(s, 0.05), 3) for s in (size.x, size.z, size.y)], "Center": rb(ctr)}
	row["Texture" if texture else "Colors"] = texture or sorted({f[3] for f in faces})
	if has_col and texture:
		row["Tint"] = True
	row["StandIn"] = to_hex(mix / max(area, 1e-9)) if not texture else None
	row["DoubleSided"] = open_mesh(faces) and not flat(faces)
	row["KB"] = os.path.getsize(path) // 1024 + 1
	return row


def short(name):
	for pre in ("KingV2", "KingV3", "KingV4"):
		if name.startswith(pre):
			return name[len(pre) :]
	return name


def effects():
	"""What the draft draws as glowing stand-ins: flames, lamp glows and glints (particles and lights in game), and his halo."""
	flames, lamps = [], []
	for pos, size, shadow in c.FIRES:
		(flames if size >= 0.9 else lamps).append({"Pos": rb(pos), "Size": round(size, 3)})
	glints = []
	for name, ob, _, _ in c.REG:
		me = ob.data
		quads = [p for p in me.polygons if me.materials[p.material_index].name == "sparkle"]
		for inst in (o for o, _ in c.PLACED if o.data is me):
			for k in range(0, len(quads), 18):  # a glint is three crossed bars of 6 faces
				pts = [inst.matrix_world @ me.vertices[i].co for q in quads[k : k + 18] for i in q.vertices]
				ctr = sum(pts, Vector()) / len(pts)
				glints.append({"Pos": rb(ctr), "Size": round(2 * max((p - ctr).length for p in pts), 2), "On": short(name)})
	feet = c.MOUND_TOP + c.HOVER
	halo = {
		"Radius": core.HALO_R, "Idle": core.HALO_IDLE, "Faded": core.HALO_FADED, "Color": "#FFD470", "Rays": 0,
		"Center": rb((0, 0, feet + c.KING_H / 2 + 3.0)), "Behind": 14.0,
		"Note": "a camera-facing glow card 14 studs behind his centre along the view; a boss effect (off under the Effects toggle and Reduced Motion)",
	}
	return {"Halo": halo, "Flames": flames, "Lamps": lamps, "Glints": glints}


def lights():
	out = []
	for o in sorted(bpy.context.scene.objects, key=lambda o: o.name):
		if o.type != "LIGHT" or o.data.type != "POINT":
			continue
		kind = o.name.split(".")[0]
		out.append({"Name": o.name.replace(".00", ""), "Pos": rb(o.location), "Color": to_hex(srgb(o.data.color)), "Range": LIGHT_RANGE, "Brightness": LIGHT_BRIGHTNESS[kind], "Shadows": False, "Watts": o.data.energy, "Soft": o.data.shadow_soft_size})
	assert 0 < len(out) <= LIGHTS_MAX, len(out)
	az, el, energy, col = c.G["sun"]
	return out, {"AzimuthDeg": az, "ElevationDeg": el, "Color": to_hex(srgb(col)), "Strength": energy, "Note": "the draft's sun, for the lighting profile; azimuth in the draft's frame, counter-clockwise from +X seen from above"}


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


def export():
	build_draft()
	images, mean, tile = save_images()
	meshes, placed, prims, by_shape, used, rings = {}, [], [], {}, set(), {}
	names = {}

	def emit(key, faces, group, turn, insts, tag, module):
		"""One mesh (its frame turned by `turn` about the centre) and its placements; insts [None]: placed once, as built."""
		faces = turned(faces, turn)
		if flat(faces):
			faces, n = face_up(faces)
			if n:
				print("TURNED UP %s: %d of %d faces" % (key, n, len(faces)))
		own = key
		spot = lambda f: tuple(round(x, 1) for x in sum(f[0], Vector()) / len(f[0]))
		sig = np.array([x for pts, col, uv, _ in sorted(faces, key=spot) for p, q in zip(pts, uv or [(0, 0)] * len(pts)) for x in (*p, *q, *(col or (1, 1, 1)))])
		same = next((k for k, other in by_shape.get((group, len(sig)), ()) if np.abs(sig - other).max() < 5e-3), None)
		if same:  # the same mesh under another name (to 0.005 studs): one upload
			key = same
		else:
			meshes[key] = dict(write_glb(key, faces, None if group == "Palette" else group), Module=module, Tag=tag)
			by_shape.setdefault((group, len(sig)), []).append((key, sig))
		row = meshes[key]
		used.update(row.get("Colors", ()))
		for k, o in enumerate(insts):
			base = o.matrix_world if o else Matrix.Identity(4)
			yaw0 = math.atan2(base[1][0], base[0][0])
			assert (base - c.R(yaw0)).to_3x3().to_scale().length < 1e-4 and base.translation.length < 1e-6, key  # the draft only turns modules about the centre
			yaw = (yaw0 + turn + math.pi) % math.tau - math.pi
			pos = c.R(yaw) @ Vector((row["Center"][0], -row["Center"][2], row["Center"][1]))
			cs, sn = math.cos(yaw), math.sin(yaw)
			placed.append({
				"Name": "%s_%02d" % (own, k + 1) if len(insts) > 1 else own, "Mesh": key, "Pos": rb(pos), "YawDeg": round(math.degrees(yaw), 4),
				"CFrame": rb(pos) + [round(x, 6) for x in (cs, 0, sn, 0, 1, 0, -sn, 0, cs)],
				"Size": row["Size"], "Color": "#FFFFFF",
				"CastShadow": tag not in NO_SHADOW_TAGS and row["Size"][1] > 0.2, "CanCollide": False, "CanTouch": False, "CanQuery": False,
			})

	for name, ob, inst, tag in c.REG:
		if tag in SKIP_TAGS:
			continue
		groups = faces_of(ob, images, mean, tile)
		if not groups:
			continue  # an effects-only module
		insts = [o for o, _ in c.PLACED if o.data is ob.data]
		assert len(insts) == inst, (name, len(insts), inst)
		module = short(name)
		names[module] = names.get(module, 0) + 1
		if names[module] > 1:
			module += str(names[module])
		lo = [min(p[i] for g in groups.values() for f in g for p in f[0]) for i in range(3)]
		hi = [max(p[i] for g in groups.values() for f in g for p in f[0]) for i in range(3)]
		if any(max(abs(q[i][j] - q[0][j]) for i in range(len(q))) > SIZE_MAX for g in groups.values() for f in g for q in [f[0]] for j in range(3)):
			# a face longer than a MeshPart may be (the plain ground to the horizon): the builder lays it from Parts
			assert set(groups) == {"Palette"} and hi[2] - lo[2] < 0.01, name
			r = [math.hypot(p.x, p.y) for f in groups["Palette"] for p in f[0]]
			prims.append({"Name": module, "Shape": "FlatRing", "InnerRadius": round(min(r), 2), "OuterRadius": round(max(r), 2), "Y": round(lo[2], 3), "Color": to_hex(groups["Palette"][0][1]), "CanCollide": False, "CastShadow": False, "Note": "wider than a MeshPart or a Part may be (2,048): laid from Parts by the builder; not a mesh piece"})
			continue
		for group in sorted(groups):
			if (module, group) in RING_MERGE:  # every instance's faces, in the arena's frame, cut into ring sectors after the loop
				rings.setdefault((RING_MERGE[module, group], group, tag), []).extend(([o.matrix_world @ p for p in pts], col, uv, nm) for o in insts for pts, col, uv, nm in groups[group])
				continue
			for n, faces in enumerate(cut(groups[group])):
				key = "%s_%s%s" % (module, group[0].upper() + group[1:], "" if n == 0 else str(n + 1))
				if fits(faces):
					emit(key, faces, group, 0.0, insts, tag, module)
					continue
				for k, (part, turn) in enumerate(sweep(faces)):  # its box crossed the lane band though no face does
					emit("%s_%s" % (key, chr(65 + k) if k < 26 else "Z%d" % k), part, group, turn, insts, tag, module)
	for (name, group, tag), faces in sorted(rings.items()):
		for k, (part, turn) in enumerate(sweep(faces)):
			emit("%s_%02d" % (name, k + 1), part, group, turn, [None], tag, name.split("_")[0])
	palette = {n: c.PAL[n] for n in sorted(used)}
	assert len(palette) <= PALETTE_MAX, len(palette)
	tris = sum(meshes[p["Mesh"]]["Tris"] for p in placed)
	largest = max(meshes, key=lambda k: meshes[k]["Tris"])
	assert tris <= TRIS_BUDGET and len(placed) <= PIECES_BUDGET, (tris, len(placed))
	lts, sun = lights()
	fx = effects()
	table = {
		"Generated": "tools/blender/arena/export_king_arena_a3.py from build_king_arena_v4.py rendition A3. Do not edit by hand.",
		"Frame": "studs, Roblox axes, relative to the arena centre on the deck (the paving's top). CFrame: x y z then the 9 rotation numbers, as CFrame.new takes them. A mesh's origin is its box centre.",
		"ImportTurn": True,
		"ImportTurnNote": "Open Cloud's GLB import turns the geometry 180 degrees about Y (WORLD2_SPEC 'Import turn'). The CFrames are the draft's: the builder multiplies a real mesh's CFrame by CFrame.Angles(0, math.pi, 0), a stand-in's not.",
		"Budget": {"Triangles": tris, "TrianglesMax": TRIS_BUDGET, "Pieces": len(placed), "PiecesMax": PIECES_BUDGET, "UniqueMeshes": len(meshes), "LargestMesh": largest, "LargestMeshTris": meshes[largest]["Tris"], "MeshTrisMax": TRI_MAX, "Lights": len(lts), "LightsMax": LIGHTS_MAX},
		"Palette": palette,
		"Images": images,
		"Meshes": meshes,
		"Placed": placed,
		"Primitives": prims,
		"Colliders": [{"Name": "FloorCollider", "Shape": "Cylinder", "Radius": c.R_WALL + 6, "TopY": 0, "Thickness": 4, "CanCollide": True, "Note": "proposed: the one collider (BOSS_EVENT_SPEC 'Collision: the floor only'); the builder's own deck may stand for it. Every mesh piece is CanCollide, CanTouch and CanQuery off."}],
		"Lights": lts,
		"Sun": sun,
		"Effects": fx,
	}
	dump(table, os.path.join(OUT, "layout.json"))
	dump(table, PROPOSAL)
	for f in os.listdir(OUT):
		if f.endswith(".glb") and f[:-4] not in meshes:
			os.remove(os.path.join(OUT, f))  # a mesh of an older run
	for key, m in sorted(meshes.items(), key=lambda kv: -kv[1]["Tris"]):
		n = sum(1 for p in placed if p["Mesh"] == key)
		print("MESH %s: %d tris, %d corners, x %d = %d, size %s, %s%s" % (key, m["Tris"], m["Verts"], n, m["Tris"] * n, m["Size"], m.get("Texture") or "palette", ", double sided" if m["DoubleSided"] else ""))
	print("EXPORT A3: %d unique meshes, %d placed pieces (limit %d), %d triangles (limit %d); largest mesh %s %d; palette %d of %d; images %d; lights %d (limit %d); flames %d, lamps %d, glints %d; primitives %s" % (
		len(meshes), len(placed), PIECES_BUDGET, tris, TRIS_BUDGET, largest, meshes[largest]["Tris"], len(palette), PALETTE_MAX, len(images), len(lts), LIGHTS_MAX,
		len(fx["Flames"]), len(fx["Lamps"]), len(fx["Glints"]), [p["Name"] for p in prims]))


# --- The check: the exports alone, placed from the table, under the draft's sky, lights, camera and king ---
def game_material(key, row, images):
	"""How the game draws a mesh: its vertex colours (sRGB numbers) times its image, matt; one side unless DoubleSided."""
	m = bpy.data.materials.new("Game_" + key)
	nt = m.node_tree
	b = c.bsdf_of(m)
	b.inputs["Roughness"].default_value = 0.85
	col = None
	if row.get("Colors") or row.get("Tint"):
		at = nt.nodes.new("ShaderNodeVertexColor")
		at.layer_name = "Col"
		col = at.outputs["Color"]
	if row.get("Texture"):
		tex = nt.nodes.new("ShaderNodeTexImage")
		tex.image = images[row["Texture"]]
		if col:
			mul = nt.nodes.new("ShaderNodeMix")
			mul.data_type, mul.blend_type = "RGBA", "MULTIPLY"
			mul.inputs["Factor"].default_value = 1.0
			nt.links.new(tex.outputs["Color"], mul.inputs["A"])
			nt.links.new(col, mul.inputs["B"])
			col = mul.outputs["Result"]
		else:
			col = tex.outputs["Color"]
	nt.links.new(col, b.inputs["Base Color"])
	m.use_backface_culling = not row["DoubleSided"]
	return m


def reimport(table):
	"""Removes every arena mesh of the draft and stands the exported GLBs in from the table. Returns the materials by mesh key."""
	scene = bpy.context.scene
	for o, tag in c.PLACED:
		if tag not in ("runner", "king", "overlay"):
			me = o.data
			bpy.data.objects.remove(o)
			if me.users == 0:
				bpy.data.meshes.remove(me)
	for o in list(scene.objects):
		if o.type == "LIGHT" and o.data.type == "POINT":
			bpy.data.objects.remove(o)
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
		mats[key] = game_material(key, row, images)
		me.materials.clear()
		me.materials.append(mats[key])
		scene.collection.objects.unlink(ob) if ob.name in scene.collection.objects else [col.objects.unlink(ob) for col in ob.users_collection]
		source[key] = ob
	shadow = {}
	for p in table["Placed"]:
		o = source[p["Mesh"]].copy()
		x, y, z = p["Pos"]
		o.matrix_world = c.T((x, -z, y)) @ c.R(math.radians(p["YawDeg"]))
		o.visible_shadow = p["CastShadow"]
		scene.collection.objects.link(o)
		shadow[p["Name"]] = o
	c.COLL = scene.collection
	fx = c.P("KingA3FxStandIns")  # the effects of the table, drawn as the draft's stand-ins
	for prim in table["Primitives"]:
		c.PAL["_prim"] = prim["Color"]
		c.ring_flat(fx, prim["InnerRadius"], prim["OuterRadius"], prim["Y"], "_prim", 48)
	for f in table["Effects"]["Flames"]:
		x, y, z = f["Pos"]
		s = f["Size"]
		for k in range(3):
			fx.cyl(0.85 * s, (2.0 + 0.5 * k) * s, None, "flame", n=5, r2=0.04, mtx=c.T((x + 0.55 * s * math.cos(k * 2.1), -z + 0.55 * s * math.sin(k * 2.1), y - 1.4 * s)), caps=False)
		fx.cyl(0.6 * s, 2.0 * s, None, "flameCore", n=5, r2=0.04, mtx=c.T((x, -z, y - 1.4 * s)), caps=False)
	for f in table["Effects"]["Lamps"]:
		x, y, z = f["Pos"]
		fx.lathe([(1.4, -0.3, "lampGlow"), (0.0, 0.8, "lampGlow")], None, 6, c.T((x, -z, y)))
	for f in table["Effects"]["Glints"]:
		x, y, z = f["Pos"]
		for m in (c.R(0), c.R(math.pi / 2), c.R(math.pi / 2, "X")):
			fx.obox((f["Size"], f["Size"] * 0.075, f["Size"] * 0.075), c.T((x, -z, y)) @ m, "sparkle")
	fx.build().visible_shadow = False
	for lt in table["Lights"]:
		o = bpy.data.objects.new(lt["Name"], bpy.data.lights.new(lt["Name"], "POINT"))
		x, y, z = lt["Pos"]
		o.location = (x, -z, y)
		o.data.color = c.rgb(lt["Color"])[:3]
		o.data.energy, o.data.shadow_soft_size, o.data.use_shadow = lt["Watts"], lt["Soft"], lt["Shadows"]
		scene.collection.objects.link(o)
	return mats


def shot(name, eye, look, fov, path):
	scene = bpy.context.scene
	c.aim(scene.camera, eye, look, fov)
	feet = c.MOUND_TOP + c.HOVER
	v.aim_halo(bpy.data.objects["KingHalo"], scene.camera, SimpleNamespace(feet=feet, head=feet + c.KING_H))
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)
	im = bpy.data.images.load(path)
	a = pixels_of(im)[..., :3].copy()
	bpy.data.images.remove(im)
	return a


def check():
	table = json.load(open(os.path.join(OUT, "layout.json")))
	assert json.load(open(PROPOSAL)) == table, "king_a3_layout.json is not this export's table"
	build_draft()
	scene = bpy.context.scene
	for o in scene.objects:
		if o.name.startswith("PlanOverlay"):
			o.hide_render = True
	scene.render.image_settings.file_format = "JPEG"
	scene.render.image_settings.quality = 88
	mats = reimport(table)
	shots = {s[0]: s for s in c.shots()}
	_, eye, look, fov, _, _ = shots["01_event_cam"]
	got = shot("01_event_cam", eye, look, fov, os.path.join(OUT, "reimport_event_cam.jpg"))
	src = bpy.data.images.load(ORIGINAL)
	want = pixels_of(src)[..., :3]
	assert want.shape == got.shape, (want.shape, got.shape)
	h, w, _ = got.shape
	both = np.ones((h, w * 2 + 8, 4), np.float32)
	both[:, :w, :3], both[:, w + 8 :, :3] = want, got
	out = bpy.data.images.new("KingA3Check", w * 2 + 8, h, alpha=False)
	out.pixels.foreach_set(both.ravel())
	scene.view_settings.view_transform = "Standard"  # the two pictures are saved as they are
	scene.view_settings.look = "None"
	out.save_render(os.path.join(OUT, "reimport_check.jpg"), scene=scene)
	diff = np.abs(want - got) * 255
	print("CHECK event camera: mean difference %.2f of 255, pixels over 24 apart %.1f%% (left: the approved A3 render, right: the exports placed from the table) -> %s" % (diff.mean(), (diff.max(2) > 24).mean() * 100, os.path.join(OUT, "reimport_check.jpg")))
	if "--holes" in ARGV:  # one-sided as Roblox draws against both sides drawn: what changes is a face seen from behind
		scene.view_settings.view_transform, scene.view_settings.look = "AgX", c.G["look"]
		flags = {k: m.use_backface_culling for k, m in mats.items()}
		for name in ("01_event_cam", "02_wide", "03_gate", "05_mound", "08_event_cam_half_lap"):
			_, eye, look, fov, _, _ = shots[name]
			frames = []
			for tag in ("game", "both"):
				for k, m in mats.items():
					m.use_backface_culling = flags[k] if tag == "game" else False
				frames.append(shot(name, eye, look, fov, os.path.join(OUT, "holes_%s_%s.jpg" % (name, tag))))
			d = np.abs(frames[0] - frames[1]) * 255
			print("HOLES %s: pixels over 24 apart %.2f%%, mean %.2f" % (name, (d.max(2) > 24).mean() * 100, d.mean()))


if __name__ == "__main__":
	check() if "--check" in ARGV else export()
