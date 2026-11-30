# The Elf Mage's arena, rendition C (owner 2026-11-30: "mage C, budget yes, landmarks yes; glow dims with strike: yes; arena glow
# follows REDUCED EFFECTS: yes") as Roblox-ready meshes and a placement table. Builds the draft unchanged (build_mage_arena_v3.py,
# rendition C, pass 2 of docs/ARENA_REDO_MAGE_DRAFT.md) and writes files only: no upload, no src/.
#   blender -b --factory-startup -P tools/blender/arena/build_mage_arena_v2_model.py              (once: her approved model)
#   blender -b --factory-startup -P tools/blender/arena/export_mage_arena_c.py                    export
#   blender -b --factory-startup -P tools/blender/arena/export_mage_arena_c.py -- --check         re-import and render beside the draft
# Export writes build/arena/mage_c/<mesh key>.glb, images/<key>.png, layout.json and the same table as
# tools/blender/arena/mage_c_layout.json (the proposal for the game's table; upload_mage_arena_c.py reads it).
# The pipeline is the spawn pieces' (tools/blender/plaza/piece_export.py) and the Golden King's arena A3 export's: a mesh holds at
# most TRI_MAX triangles and VERT_MAX corners and is under SIZE_MAX studs, one palette of at most 64 colours; the colours are
# vertex colours (COLOR_0 holds sRGB numbers). A piece is a module of the draft cut by what draws it: the palette (vertex
# colour), one drawn image (the mesh's UVs, with a vertex colour tint where the draft tints it) or one glow colour.
# Budget (the draft's, approved 2026-11-30): 90,000 triangles, 220 placed mesh pieces, 12 lights; the run fails above them.
# Glow: every glowing face is cut out of its module into Glow_* meshes, and every baked light pool is a row of Effects.Pools;
# both carry the tag in "Glow" so the client can dim them with her strike dim and switch them off under REDUCED EFFECTS.
# Lane band: no mesh box may enter it (inner and outer radius read from src/shared/BossArenaConfig.luau, from LANE_SLACK over
# the deck up to the dome's spring). Ring-shaped meshes are cut into sectors until their boxes stay out.
# Frame of the table: studs, Roblox axes (Blender x, z, -y), relative to the arena centre on the deck. A mesh's origin is its
# box centre, as Roblox makes it on import. Open Cloud's GLB import turns the geometry 180 degrees about Y (WORLD2_SPEC "Import
# turn"): the table's CFrames are the draft's; the builder turns a real mesh (not a stand-in) back.
import hashlib
import json
import math
import os
import re
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ARGV = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
import build_mage_arena_v2 as c  # noqa: E402
import build_mage_arena_v3 as core  # noqa: E402

REND = "C"
OUT = os.path.join(c.BUILD, "mage_c")
IMAGES = os.path.join(OUT, "images")
PROPOSAL = os.path.join(HERE, "mage_c_layout.json")
ORIGINAL = os.path.join(c.ROOT, "assets", "arena_draft", "redo_mage", "MageArenaV3C_01_event_cam.jpg")
CONFIG = os.path.join(c.ROOT, "src", "shared", "BossArenaConfig.luau")
VERT_MAX = 20000  # corners a mesh may hold (piece_export.py)
TRI_MAX = 20000
SIZE_MAX = 2048
PALETTE_MAX = 64
TRIS_BUDGET, PIECES_BUDGET, LIGHTS_MAX = c.BUDGET_TRIS, c.BUDGET_PIECES, c.MAX_LIGHTS
LANE_SLACK = 0.3  # a sheet whose top is no higher over the deck may lie on the band (paving, lane lines), as in the King's arena
LANE_CEIL = c.DOME_BASE  # the dome springs here (83): a box wholly above it is the dome over the lanes, not on them
EPS = 0.005  # the table's rounding
CEIL_EPS = 0.001  # at the spring the game's checks (BossMageTests c_meshes, UiBossMage) allow only this
PAD = 0.025  # half the 0.05 studs a level sheet's box is given in the table (a stand-in Part is never thinner)
GLOW_TAG = "MageArenaGlow"
STRIKE_DIM = 0.2  # proposed: as "the arena's own torches dimmed to about 20%" (BOSS_EVENT_SPEC, Elf Mage strike lighting)
SKIP_TAGS = ("runner", "boss", "overlay", "fx")
# Modules joined in the arena's frame and cut into ring sectors (their boxes as modules, or as full rings, would cross the lanes,
# or they are many small repeats): ring name per module. The walkway sheet is the Floor's walkRing image and goes the same way.
RINGS = {"Stands": "Stands", "Aisle": "Stands", "Balustrade": "Stands", "Lanterns": "Stands", "Drums": "Stands", "RubblePile": "Stands"}
# The wall's small drawn repeats (stone courses, frieze strips, motif panels: 4 to 100 triangles, on every panel and landmark) are
# joined across modules into ring sectors of the wall, which stands far enough out (r 157 and more) for wide sectors: fewer pieces.
WALL_GROUPS = ("stone", "frieze", "motif", "motifPlain")
WALL_MIN_R = 150.0  # a group joins the wall ring only when all its faces lie this far out
LIGHT_RANGE = 60  # proposed: Roblox's largest light range
LIGHT_BRIGHTNESS = {"TorchLight": 2.0, "PoolSpot": 3.0, "MageKey": 3.0, "MageRim": 2.0, "StaffLight": 1.5}  # proposed, tuned in Studio
LIGHT_ROLE = {"TorchLight": "Arena", "PoolSpot": "Arena", "MageKey": "Boss", "MageRim": "Boss", "StaffLight": "Boss"}


def lane_band():
	"""The colosseum row of BossArenaConfig: (inner radius, outer radius). The draft must use the same numbers."""
	src = open(CONFIG).read()
	inner = float(re.search(r"^colosseum\.InnerRadius\s*=\s*([\d.]+)", src, re.M).group(1))
	width = float(re.search(r"^colosseum\.Width\s*=\s*([\d.]+)", src, re.M).group(1))
	assert (inner, inner + width) == (c.R_IN, c.R_OUT), (inner, width, c.R_IN, c.R_OUT)
	return inner, inner + width


LANE_IN, LANE_OUT = lane_band()


def build_draft():
	"""The rendition's own build with its checks and budget assert, no render (no shot name matches)."""
	c.ARGV[:] = ["__no_shot__"]
	os.makedirs(OUT, exist_ok=True)
	core.main(REND)
	for o in bpy.context.scene.objects:  # main() hides the plan's overlay per shot; no shot ran
		if o.name.startswith("PlanOverlay"):
			o.hide_render = True


def rb(p):
	"""Blender point or vector -> Roblox axes."""
	return [round(p[0], 4), round(p[2], 4), round(-p[1], 4)]


def srgb(lin):
	return tuple(float(x * 12.92 if x <= 0.0031308 else 1.055 * x ** (1 / 2.4) - 0.055) for x in lin[:3])


def to_hex(col):
	return "#%02X%02X%02X" % tuple(int(round(max(0.0, min(1.0, x)) * 255)) for x in col[:3])


def image_of(mat):
	"""(image, studs a repeat or None, tint or None) of a drawn material, None for a flat one. Box-projected images repeat; the
	others use the UVs. tint: the constant colour the draft multiplies in (linear), a vertex colour in game."""
	b = c.bsdf_of(mat)
	lk = next((lk for lk in mat.node_tree.links if lk.to_socket == b.inputs["Base Color"]), None)
	if not lk:
		return None
	seen, todo, tint = set(), [lk.from_node], None
	while todo:
		n = todo.pop()
		if n in seen:
			continue
		seen.add(n)
		if n.type == "VECT_MATH" and n.operation == "MULTIPLY":
			tint = tuple(n.inputs[1].default_value[:3])
		if n.type == "TEX_IMAGE":
			mp = next((lk.from_node for lk in mat.node_tree.links if lk.to_node == n and lk.from_node.type == "MAPPING"), None)
			return n.image, (1 / mp.inputs["Scale"].default_value[0] if mp and n.projection == "BOX" else None), tint
		todo.extend(lk.from_node for lk in mat.node_tree.links if lk.to_node == n and lk.to_socket.name not in ("Scale",))
	return None


def pixels_of(img):
	w, h = img.size
	a = np.empty(w * h * 4, np.float32)
	img.pixels.foreach_get(a)
	return a.reshape(h, w, 4)


def materials():
	"""What draws each material of the arena's meshes: name -> ("image", key, tile, tint) | ("glow", colour, strength) |
	("pool", colour, strength) | ("palette", colour). Image keys: the shortest name among the materials sharing one image."""
	drawn, by_image = {}, {}
	for name, mat in sorted(c._mats.items()):
		got = image_of(mat) if mat.node_tree else None
		b = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
		if c.CLASS.get(name, "palette") == "fx":
			em = next((n for n in mat.node_tree.nodes if n.type == "EMISSION"), None)
			mul = next((n for n in mat.node_tree.nodes if n.type == "MATH"), None)
			if em and mul:  # a baked light pool: an additive card shaped by the pool image's alpha
				drawn[name] = ("pool", srgb(em.inputs["Color"].default_value), round(mul.inputs[1].default_value, 3))
			continue
		if got:
			by_image.setdefault(got[0].name, []).append(name)
			drawn[name] = ["image", got[0], got[1], got[2], round(b.inputs["Emission Strength"].default_value, 3)]
		elif name not in c.PAL:
			drawn[name] = ("glow", srgb(b.inputs["Emission Color"].default_value), round(b.inputs["Emission Strength"].default_value, 3))
	keys = {}
	for img, names in by_image.items():
		key = min(names, key=lambda n: (len(n), n))
		for n in names:
			keys[n] = key
	return drawn, keys


def save_images(drawn, keys):
	"""Every drawn image the arena's meshes use. An image a material brightens (a tint over 1) is saved that much brighter and
	every tint on it divided by the same number, so a vertex colour never needs to pass 1. Returns key -> row, key -> gain."""
	os.makedirs(IMAGES, exist_ok=True)
	rows, gain = {}, {}
	for name, d in drawn.items():
		if d[0] == "image" and d[3]:
			gain[keys[name]] = max(gain.get(keys[name], 1.0), *d[3])
	for name, d in sorted(drawn.items()):
		key = keys.get(name)
		if d[0] != "image" or name != key:
			continue
		img, tile = d[1], d[2]
		px = pixels_of(img).copy()
		k = gain.get(key, 1.0)
		if k > 1:  # in linear light, as the draft multiplies
			lin = np.where(px[..., :3] <= 0.04045, px[..., :3] / 12.92, ((px[..., :3] + 0.055) / 1.055) ** 2.4) * k
			px[..., :3] = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.clip(lin, 0, None) ** (1 / 2.4) - 0.055)
		alpha = bool(px[..., 3].min() < 0.999)
		out = bpy.data.images.new("MageC_" + key, img.size[0], img.size[1], alpha=alpha)
		px8 = np.round(np.clip(px, 0, 1) * 255) / 255
		if not alpha:
			px8[..., 3] = 1
		out.alpha_mode = "STRAIGHT"
		out.pixels.foreach_set(px8.astype(np.float32).ravel())
		out.filepath_raw, out.file_format = os.path.join(IMAGES, key + ".png"), "PNG"
		out.save()
		rows[key] = {"File": "images/%s.png" % key, "Width": img.size[0], "Height": img.size[1], "Hash": hashlib.sha1(px8.tobytes()).hexdigest()[:16], "Asset": 0}
		if tile:
			rows[key]["TileStuds"] = round(tile, 3)
		if alpha:
			rows[key]["Alpha"] = True
		if k > 1:
			rows[key]["Gain"] = round(k, 4)
		assert max(img.size) <= 1024, (key, tuple(img.size))
	tiles = {keys[n]: d[2] for n, d in drawn.items() if d[0] == "image"}
	return rows, gain, tiles


def box_uv(co, n, scale):
	"""Blender's box projection (blend 0) of an object-space point on a face with normal n, one repeat per scale studs."""
	ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
	x, y, z = co.x / scale, co.y / scale, co.z / scale
	if ax >= ay and ax >= az:
		return ((1 - y) if n.x < 0 else y, z)
	if ay >= az:
		return ((1 - x) if n.y > 0 else x, z)
	return ((1 - y) if n.z > 0 else y, x)


def faces_of(ob, drawn, keys, gain):
	"""group -> [(points, colour or None, uvs or None, material)] of one module, and its pool cards [(points, material)].
	A group is "Palette", an image key or "Glow<Material>"; flames and motes are left out (effects)."""
	me = ob.data
	uvl = me.uv_layers.active
	out, pools = {}, []
	for poly in me.polygons:
		name = me.materials[poly.material_index].name
		pts = [me.vertices[i].co.copy() for i in poly.vertices]
		d = drawn.get(name)
		if c.CLASS.get(name, "palette") == "fx":
			if d and d[0] == "pool":
				pools.append((pts, name))
			continue
		if d and d[0] == "image":
			key = keys[name]
			if d[2]:
				uvs = [box_uv(p, poly.normal, d[2]) for p in pts]
			else:
				uvs = [tuple(uvl.data[li].uv) for li in poly.loop_indices] if uvl else [(0.0, 0.0)] * len(pts)
			tint = None
			if d[3] or gain.get(key, 1.0) > 1:
				tint = srgb([x / gain.get(key, 1.0) for x in (d[3] or (1.0, 1.0, 1.0))])
			out.setdefault(key, []).append((pts, tint, uvs, name))
		elif d and d[0] == "glow":
			out.setdefault("Glow" + name[0].upper() + name[1:], []).append((pts, d[1], None, name))
		else:
			out.setdefault("Palette", []).append((pts, tuple(float(x) for x in c.hexc(c.PAL[name])), None, name))
	return out, pools


def cut(faces):
	"""Faces -> parts under TRI_MAX triangles and VERT_MAX corners (in face order)."""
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
	m = c.R(-turn)
	return [([m @ p for p in pts], col, uv, name) for pts, col, uv, name in faces]


def box_radii(faces, turn=0.0):
	"""The box of the faces in a frame turned by `turn` about the centre: (size x, size y, lowest, highest, nearest radius,
	farthest radius). The nearest radius is the true distance from the arena's axis to the box, 0 when the axis is inside."""
	cs, sn = math.cos(turn), math.sin(turn)
	xs, ys, zs = [], [], []
	for pts, _, _, _ in faces:
		for p in pts:
			xs.append(p.x * cs + p.y * sn)
			ys.append(p.y * cs - p.x * sn)
			zs.append(p.z)
	x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
	near = math.hypot(max(x0, -x1, 0.0), max(y0, -y1, 0.0))
	far = max(math.hypot(a, b) for a in (x0, x1) for b in (y0, y1))
	return x1 - x0, y1 - y0, min(zs), max(zs), near, far


def band_clear(z0, z1, near, far, pad=0.0):
	"""True when a box stays out of the lane band: a sheet on the deck, a box over the dome's spring, or wholly inside or outside
	the band's radii. pad: how much a level sheet's box in the table was thickened (each side); allowed on the deck only. At the
	spring a box's bottom, as placed, may not dip under it: a level sheet lying exactly on the spring is drawn from 0.025 below
	and stands in the band, so it must be clear by its radii (cut into ring sectors)."""
	return z1 <= LANE_SLACK + EPS + pad or z0 >= LANE_CEIL - CEIL_EPS or far <= LANE_IN + EPS or near >= LANE_OUT - EPS


def fits(faces, turn=0.0):
	"""True when the faces make one piece: under the mesh size limit and its box, as the table places it (a level sheet given
	0.05 studs), out of the lane band."""
	sx, sy, z0, z1, near, far = box_radii(faces, turn)
	pad = 0.0
	if z1 - z0 < 2 * PAD:
		mid = (z0 + z1) / 2
		z0, z1, pad = mid - PAD, mid + PAD, PAD
	return max(sx, sy, z1 - z0) < SIZE_MAX and band_clear(z0, z1, near, far, pad)


def sweep(faces):
	"""Faces -> [(faces, turn)]: ring sectors in the order of the face centres' angles, each as wide as still fits() in a frame
	turned to the sector's middle and within the mesh limits. Tried from the widest gaps; the fewest sectors win."""
	ang = sorted(((math.atan2(ctr.y, ctr.x), k) for k, ctr in enumerate(sum(f[0], Vector()) / len(f[0]) for f in faces)))
	n = len(ang)
	gaps = sorted(range(n), key=lambda i: -((ang[i][0] - ang[i - 1][0]) % math.tau if n > 1 else 0))[:6]
	best = None
	for start in gaps:
		order = [(ang[(start + i) % n][0] - ang[start][0]) % math.tau + ang[start][0] for i in range(n)]
		idx = [ang[(start + i) % n][1] for i in range(n)]
		out, i = [], 0
		while i < n:
			def grab(k):
				return [faces[j] for j in idx[i : i + k]], (order[i] + order[i + k - 1]) / 2

			def ok(k):
				part, turn = grab(k)
				return sum(len(f[0]) for f in part) <= VERT_MAX and fits(part, turn)

			lo, hi = 1, n - i
			assert ok(1), "a face alone crosses the lane band"
			if ok(hi):
				lo = hi
			while hi - lo > 1:
				mid = (lo + hi) // 2
				lo, hi = (mid, hi) if ok(mid) else (lo, mid)
			out.append(grab(lo))
			i += lo
		if best is None or len(out) < len(best):
			best = out
	return best


def pieces_of(faces):
	"""Faces of one group -> [(faces, turn)] whose boxes stay out of the lane band: as they are, or the sheet on the deck apart
	and what
	lies wholly over the dome's spring apart from the rest, the rest in ring sectors."""
	out = []
	for part in cut(faces):
		if fits(part):
			out.append((part, 0.0))
			continue
		low = [f for f in part if max(p.z for p in f[0]) <= LANE_SLACK + EPS]
		sky = [f for f in part if min(p.z for p in f[0]) >= LANE_CEIL - EPS]
		mid = [f for f in part if not (max(p.z for p in f[0]) <= LANE_SLACK + EPS or min(p.z for p in f[0]) >= LANE_CEIL - EPS)]
		for some in (low, sky, mid):
			if some:
				out.extend([(some, 0.0)] if fits(some) else sweep(some))
	return out


def open_mesh(faces):
	"""True when some edge belongs to one face only: a sheet (cloth, a card, a floor) whose back Roblox would not draw."""
	edges = {}
	for pts, _, _, _ in faces:
		ks = [(round(p.x, 2), round(p.y, 2), round(p.z, 2)) for p in pts]
		for a, b in zip(ks, ks[1:] + ks[:1]):
			e = (a, b) if a < b else (b, a)
			edges[e] = edges.get(e, 0) + 1
	return any(n == 1 for n in edges.values())


def level(faces):
	"""True when the mesh lies in one level plane (floor sheets): nothing to shadow, never seen from below."""
	zs = [p.z for f in faces for p in f[0]]
	return max(zs) - min(zs) < 0.2


def face_up(faces):
	"""A level sheet on the floor is only ever seen from above: its faces wound downward are turned over. A level sheet over the
	camera's head (the dome's step at its spring) is only ever seen from below: its faces wound upward are turned over."""
	out, n = [], 0
	down = min(p.z for f in faces for p in f[0]) > 20.0
	for pts, col, uv, name in faces:
		nz = sum((pts[k] - pts[0]).cross(pts[k + 1] - pts[0]).z for k in range(1, len(pts) - 1))
		if (nz > 0) if down else (nz < 0):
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
	row["DoubleSided"] = open_mesh(faces) and not level(faces)
	row["KB"] = os.path.getsize(path) // 1024 + 1
	return row


def card(pts, base):
	"""A flat four-corner card -> (centre, CFrame numbers, [width, depth]) in the arena's frame: the Part's X runs along the
	card's first edge, its Y is the card's normal (the face that glows), in Roblox axes."""
	q = [base @ p for p in pts]
	assert len(q) == 4, len(q)
	ctr = sum(q, Vector()) / 4
	x, along = q[1] - q[0], q[3] - q[0]
	w, d = x.length, along.length
	x.normalize()
	y = x.cross(along).normalized()
	z = x.cross(y)
	assert abs(x.dot(along)) < 0.02 * d and max((p - ctr).dot(y) for p in q) < 0.02, "a pool card is not a level rectangle"
	ax = [rb(v) for v in (x, y, z)]
	return ctr, rb(ctr) + [round(ax[k][i], 6) for i in range(3) for k in range(3)], [round(w, 3), round(d, 3)]


def lights():
	"""The draft's 12 lights. Range and Brightness are proposed; the draft's own numbers are kept under Draft (the check rebuilds
	the lights from them)."""
	out = []
	for o in sorted(bpy.context.scene.objects, key=lambda o: o.name):
		if o.type != "LIGHT" or o.data.type not in ("POINT", "SPOT"):
			continue
		kind = o.name.split(".")[0]
		d = o.matrix_world.to_3x3() @ Vector((0, 0, -1))
		row = {"Name": o.name.replace(".00", ""), "Type": "SpotLight" if o.data.type == "SPOT" else "PointLight", "Role": LIGHT_ROLE[kind], "Pos": rb(o.location), "Color": to_hex(srgb(o.data.color)), "Range": LIGHT_RANGE, "Brightness": LIGHT_BRIGHTNESS[kind], "Shadows": False}
		if o.data.type == "SPOT":
			row["Dir"] = rb(d)
			row["AngleDeg"] = round(math.degrees(o.data.spot_size), 2)
		if kind == "TorchLight":
			row["StrikeDim"] = STRIKE_DIM
		row["Draft"] = {"Watts": round(o.data.energy, 1), "Soft": o.data.shadow_soft_size, "Shadow": bool(o.data.use_shadow), "Blend": round(o.data.spot_blend, 3) if o.data.type == "SPOT" else None, "Color": [round(x, 4) for x in o.data.color]}
		out.append(row)
	assert 0 < len(out) <= LIGHTS_MAX, len(out)
	return out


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
	drawn, keys = materials()
	images, gain, tiles = save_images(drawn, keys)
	meshes, placed, prims, by_shape, used, rings = {}, [], [], {}, set(), {}
	pools, flames, names, ring_tags = [], [], {}, {}

	def emit(key, faces, group, turn, insts, tag, module):
		"""One mesh (its frame turned by `turn` about the centre) and its placements; insts [None]: placed once, as built."""
		faces = turned(faces, turn)
		if level(faces):
			faces, n = face_up(faces)
			if n:
				print("TURNED UP %s: %d of %d faces" % (key, n, len(faces)))
		own = key
		glow = drawn[faces[0][3]] if group.startswith("Glow") else None
		sig = np.array([x for pts, col, uv, _ in faces for p, q in zip(pts, uv or [(0, 0)] * len(pts)) for x in (*p, *q, *(col or (1, 1, 1)))])
		same = next((k for k, other in by_shape.get((group, len(sig)), ()) if np.abs(sig - other).max() < 5e-3), None)
		if same:  # the same mesh under another name (to 0.005 studs): one upload
			key = same
		else:
			assert key not in meshes, "two meshes named %s" % key
			meshes[key] = dict(write_glb(key, faces, group if group in images else None), Module=module, Tag=tag)
			if glow:
				meshes[key]["Glow"] = {"Kind": "Neon", "Color": to_hex(glow[1]), "Strength": glow[2]}
			elif group in images:
				s = max(drawn[f[3]][4] for f in faces)
				if s > 0:
					meshes[key]["Glow"] = {"Kind": "Image", "Strength": s}
			by_shape.setdefault((group, len(sig)), []).append((key, sig))
		row = meshes[key]
		used.update(row.get("Colors", ()) if not glow else ())
		for k, o in enumerate(insts):
			base = o.matrix_world if o else Matrix.Identity(4)
			yaw0 = math.atan2(base[1][0], base[0][0])
			assert (base - c.R(yaw0)).to_3x3().to_scale().length < 1e-4 and base.translation.length < 1e-6, key  # the draft only turns modules about the centre
			yaw = (yaw0 + turn + math.pi) % math.tau - math.pi
			pos = c.R(yaw) @ Vector((row["Center"][0], -row["Center"][2], row["Center"][1]))
			cs, sn = math.cos(yaw), math.sin(yaw)
			p = {
				"Name": "%s_%02d" % (own, k + 1) if len(insts) > 1 else own, "Mesh": key, "Pos": rb(pos), "YawDeg": round(math.degrees(yaw), 4),
				"CFrame": rb(pos) + [round(x, 6) for x in (cs, 0, sn, 0, 1, 0, -sn, 0, cs)],
				"Size": row["Size"], "Color": "#FFFFFF",
				"CastShadow": tag != "floor" and not glow and row["Size"][1] > 0.2, "CanCollide": False, "CanTouch": False, "CanQuery": False,
			}
			if "Glow" in row:
				p["Glow"] = GLOW_TAG
			placed.append(p)

	for name, ob, inst, tag in c.REG:
		if tag in SKIP_TAGS:
			continue
		groups, cards = faces_of(ob, drawn, keys, gain)
		insts = [o for o, _ in c.PLACED if o.data is ob.data]
		assert len(insts) == inst, (name, len(insts), inst)
		module = name
		names[module] = names.get(module, 0) + 1
		if names[module] > 1:
			module += str(names[module])
		for o in insts:
			for pts, mname in cards:
				_, cf, size = card(pts, o.matrix_world)
				pools.append({"Name": "Pool_%03d" % (len(pools) + 1), "On": module, "CFrame": cf, "Size": size, "Color": to_hex(drawn[mname][1]), "Strength": drawn[mname][2], "Image": "pool"})
			fl = [poly for poly in ob.data.polygons if ob.data.materials[poly.material_index].name == "flameCore"]
			for k in range(0, len(fl), 5):  # a flame's core is one 5-sided cone (build_mage_arena_v2.flame)
				pts = [o.matrix_world @ ob.data.vertices[i].co for poly in fl[k : k + 5] for i in poly.vertices]
				top = max(pts, key=lambda q: q.z)
				foot = Vector((top.x, top.y, min(q.z for q in pts)))
				flames.append({"Pos": rb(foot), "Size": round((top.z - foot.z) / 1.5, 3), "On": module})
		if name == "Floor" and "Palette" in groups:  # the kerb stands on the band's outer edge: the builder's own ring, not a mesh
			kerb = [f for f in groups["Palette"] if f[3] == "kerb"]
			groups["Palette"] = [f for f in groups["Palette"] if f[3] != "kerb"]
			r = [math.hypot(p.x, p.y) for f in kerb for p in f[0]]
			z = [p.z for f in kerb for p in f[0]]
			prims.append({"Name": "Kerb", "Shape": "Ring", "InnerRadius": round(min(r), 2), "OuterRadius": round(max(r), 2), "Y0": round(min(z), 3), "Y1": round(max(z), 3), "Color": c.PAL["kerb"], "Triangles": sum(len(f[0]) - 2 for f in kerb), "CanCollide": False, "CastShadow": False, "Note": "its inner face is the lane band's outer edge, so any box round a part of it reaches into lane 7: laid from the deck's own segments by the builder; not a mesh piece"})
		for group in sorted(groups):
			if not groups[group]:
				continue
			ring = "Glow" if group.startswith("Glow") else RINGS.get(name) or ("Walkway" if (name, group) == ("Floor", "walkRing") else None)
			if not ring and tag == "scenery" and group in WALL_GROUPS and all(math.hypot(q.x, q.y) >= WALL_MIN_R for o in insts for f in groups[group] for q in (o.matrix_world @ p for p in f[0])):
				ring = "Wall"
			if ring:  # every instance's faces, in the arena's frame, cut into ring sectors after the loop
				ring_tags.setdefault((ring, group), set()).add("glow" if ring == "Glow" else tag)
				rings.setdefault((ring, group), []).extend(([o.matrix_world @ p for p in pts], col, uv, nm) for o in insts for pts, col, uv, nm in groups[group])
				continue
			parts = pieces_of(groups[group])
			for n, (part, turn) in enumerate(parts):
				key = "%s_%s%s" % (module, group[0].upper() + group[1:], "" if len(parts) == 1 else "_%02d" % (n + 1))
				emit(key, part, group, turn, insts, tag, module)
	for (ring, group), faces in sorted(rings.items()):
		tag = min(ring_tags[ring, group])  # one ring of several modules: "floor" only when all its faces are the floor's
		if len(ring_tags[ring, group]) > 1:
			tag = sorted(ring_tags[ring, group] - {"floor"})[0]
		name = group if ring == "Glow" else "%s_%s" % (ring, group[0].upper() + group[1:])
		parts = [x for part in cut(faces) for x in ([(part, 0.0)] if fits(part) else sweep(part))]
		for k, (part, turn) in enumerate(parts):
			emit("%s_%02d" % (name, k + 1) if len(parts) > 1 else name, part, group, turn, [None], tag, ring)
	palette = {n: c.PAL[n] for n in sorted(used)}
	assert len(palette) <= PALETTE_MAX, len(palette)
	if pools:
		pool_img = next(n.image for n in c._mats["pool"].node_tree.nodes if n.type == "TEX_IMAGE")
		px = pixels_of(pool_img)
		px8 = np.round(np.clip(px, 0, 1) * 255) / 255
		out = bpy.data.images.new("MageC_pool", pool_img.size[0], pool_img.size[1], alpha=True)
		out.alpha_mode = "STRAIGHT"
		out.pixels.foreach_set(px8.astype(np.float32).ravel())
		out.filepath_raw, out.file_format = os.path.join(IMAGES, "pool.png"), "PNG"
		out.save()
		images["pool"] = {"File": "images/pool.png", "Width": pool_img.size[0], "Height": pool_img.size[1], "Hash": hashlib.sha1(px8.tobytes()).hexdigest()[:16], "Asset": 0, "Alpha": True}
	# the lane band, box by box, as placed
	crossing = []
	for p in placed:
		sx, sy, sz = p["Size"]
		yaw = math.radians(p["YawDeg"])
		x, y, z = p["Pos"]
		lx, ly = x * math.cos(yaw) + (-z) * math.sin(yaw), (-z) * math.cos(yaw) - x * math.sin(yaw)
		near = math.hypot(max(lx - sx / 2, -(lx + sx / 2), 0.0), max(ly - sz / 2, -(ly + sz / 2), 0.0))
		far = max(math.hypot(lx + a * sx / 2, ly + b * sz / 2) for a in (-1, 1) for b in (-1, 1))
		p["Radii"] = [round(near, 2), round(far, 2)]
		if not band_clear(y - sy / 2, y + sy / 2, near, far, PAD if sy <= 0.05 else 0.0):
			crossing.append((p["Name"], round(y - sy / 2, 2), round(y + sy / 2, 2), p["Radii"]))
	assert not crossing, "boxes cross the lane band: %s" % crossing
	tris = sum(meshes[p["Mesh"]]["Tris"] for p in placed)
	largest = max(meshes, key=lambda k: meshes[k]["Tris"])
	lts = lights()
	print("COUNT %d unique meshes, %d placed pieces (limit %d), %d triangles (limit %d), %d lights" % (len(meshes), len(placed), PIECES_BUDGET, tris, TRIS_BUDGET, len(lts)))
	for key, m in sorted(meshes.items(), key=lambda kv: -kv[1]["Tris"]):
		n = sum(1 for p in placed if p["Mesh"] == key)
		print("MESH %s: %d tris, %d corners, x %d = %d, size %s, %s%s%s" % (key, m["Tris"], m["Verts"], n, m["Tris"] * n, m["Size"], m.get("Texture") or "palette", ", double sided" if m["DoubleSided"] else "", ", glow" if "Glow" in m else ""))
	assert tris <= TRIS_BUDGET and len(placed) <= PIECES_BUDGET, (tris, len(placed))
	glow_pieces = sum(1 for p in placed if "Glow" in p)
	motes = next((sum(1 for _ in ob.data.polygons) // 4 for name, ob, _, _ in c.REG if name == "Motes"), 0)
	table = {
		"Generated": "tools/blender/arena/export_mage_arena_c.py from build_mage_arena_v3.py rendition C. Do not edit by hand.",
		"Frame": "studs, Roblox axes, relative to the arena centre on the deck (the lanes' top). CFrame: x y z then the 9 rotation numbers, as CFrame.new takes them. A mesh's origin is its box centre.",
		"ImportTurn": True,
		"ImportTurnNote": "Open Cloud's GLB import turns the geometry 180 degrees about Y (WORLD2_SPEC 'Import turn'). The CFrames are the draft's: the builder multiplies a real mesh's CFrame by CFrame.Angles(0, math.pi, 0), a stand-in's not.",
		"Budget": {"Triangles": tris, "TrianglesMax": TRIS_BUDGET, "Pieces": len(placed), "PiecesMax": PIECES_BUDGET, "UniqueMeshes": len(meshes), "LargestMesh": largest, "LargestMeshTris": meshes[largest]["Tris"], "MeshTrisMax": TRI_MAX, "Lights": len(lts), "LightsMax": LIGHTS_MAX},
		"LaneBand": {"InnerRadius": LANE_IN, "OuterRadius": LANE_OUT, "Slack": LANE_SLACK, "Ceiling": LANE_CEIL, "Note": "read from BossArenaConfig's colosseum row. No placed box enters it: each is a sheet no higher than Slack over the deck, wholly over Ceiling (the dome's spring), or wholly inside InnerRadius or outside OuterRadius (Radii on each row: the nearest and farthest distance from the arena's axis to the box)."},
		"Glow": {"Tag": GLOW_TAG, "Pieces": glow_pieces, "Pools": len(pools), "StrikeDim": STRIKE_DIM, "ReducedEffects": "Off",
			"Note": "owner 2026-11-30: the arena's glow dims with her strike dim and follows REDUCED EFFECTS. Tagged: every Placed row with Glow (a Neon mesh, or a mesh whose image glows), every row of Effects.Pools, and the Arena lights. Under the strike dim they go to StrikeDim of their strength with the torches (proposed number); under REDUCED EFFECTS (and Roblox Reduced Motion) the pools are hidden and the glow meshes are drawn matt in their colour, not removed (proposed)."},
		"Palette": palette,
		"Images": images,
		"Meshes": meshes,
		"Placed": placed,
		"Primitives": prims,
		"Colliders": [{"Name": "FloorCollider", "Shape": "Cylinder", "Radius": c.R_WALL, "TopY": 0, "Thickness": 4, "CanCollide": True, "Note": "proposed: the one collider; the builder's own deck may stand for it. Every mesh piece is CanCollide, CanTouch and CanQuery off."}],
		"Lights": lts,
		"Effects": {
			"Flames": flames,
			"Pools": pools,
			"Motes": {"Count": motes, "Color": to_hex(drawn["mote"][1]) if "mote" in drawn else "#FFE0B0", "Note": "the draft's dust motes: particles of the arena's zone profile, not meshes"},
		},
	}
	dump(table, os.path.join(OUT, "layout.json"))
	dump(table, PROPOSAL)
	for f in os.listdir(OUT):
		if f.endswith(".glb") and f[:-4] not in meshes:
			os.remove(os.path.join(OUT, f))  # a mesh of an older run
	print("EXPORT C: %d unique meshes, %d placed pieces (limit %d), %d triangles (limit %d); largest mesh %s %d; palette %d of %d; images %d; lights %d (limit %d); glow pieces %d, pools %d, flames %d, motes %d; primitives %s; lane band r %g to %g clear" % (
		len(meshes), len(placed), PIECES_BUDGET, tris, TRIS_BUDGET, largest, meshes[largest]["Tris"], len(palette), PALETTE_MAX, len(images), len(lts), LIGHTS_MAX,
		glow_pieces, len(pools), len(flames), motes, [p["Name"] for p in prims], LANE_IN, LANE_OUT))


# --- The check: the exports alone, placed from the table, under the draft's sky, dust, camera, runners and her ---
def game_material(key, row, images):
	"""How the game draws a mesh: its vertex colours (sRGB numbers) times its image, matt; a Neon mesh glows in its colour; one
	side unless DoubleSided."""
	m = bpy.data.materials.new("Game_" + key)
	nt = m.node_tree
	b = c.bsdf_of(m)
	b.inputs["Roughness"].default_value = 0.85
	glow = row.get("Glow")
	if glow and glow["Kind"] == "Neon":
		b.inputs["Base Color"].default_value = (0, 0, 0, 1)
		b.inputs["Emission Color"].default_value = c.rgb(glow["Color"])
		b.inputs["Emission Strength"].default_value = glow["Strength"]
		b.inputs["Specular IOR Level"].default_value = 0
		m.use_backface_culling = not row["DoubleSided"]
		return m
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
		if tex.image.channels == 4 and tex.image.depth == 32:  # a cut-out image (the flowers)
			nt.links.new(tex.outputs["Alpha"], b.inputs["Alpha"])
			m.surface_render_method = "DITHERED"
	nt.links.new(col, b.inputs["Base Color"])
	if glow:  # the image glows as it is drawn (the windows)
		nt.links.new(col, b.inputs["Emission Color"])
		b.inputs["Emission Strength"].default_value = glow["Strength"]
	m.use_backface_culling = not row["DoubleSided"]
	return m


def reimport(table):
	"""Removes every arena mesh and light of the draft and stands the exported GLBs in from the table, with the table's
	primitives, pools, flames and lights."""
	scene = bpy.context.scene
	for o, tag in c.PLACED:
		if tag not in ("runner", "boss", "overlay") and not o.name.startswith(("Motes", "StaffGlow")):
			me = o.data
			bpy.data.objects.remove(o)
			if me.users == 0:
				bpy.data.meshes.remove(me)
	for o in list(scene.objects):
		if o.type == "LIGHT":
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
		for col in list(ob.users_collection):
			col.objects.unlink(ob)
		source[key] = ob
	for p in table["Placed"]:
		o = source[p["Mesh"]].copy()
		x, y, z = p["Pos"]
		o.matrix_world = c.T((x, -z, y)) @ c.R(math.radians(p["YawDeg"]))
		o.visible_shadow = p["CastShadow"]
		scene.collection.objects.link(o)
	c.COLL = scene.collection
	fx = c.P("MageCFxStandIns")  # the primitives and effects of the table, drawn as the draft's stand-ins
	for prim in table["Primitives"]:
		c.PAL["_prim"] = prim["Color"]
		c.band(fx, 0, math.tau, prim["InnerRadius"], prim["Y0"], prim["Y1"], "_prim", n=96)
		c.flat(fx, 0, math.tau, prim["InnerRadius"], prim["OuterRadius"], prim["Y1"], "_prim", n=96)
	for f in table["Effects"]["Flames"]:
		x, y, z = f["Pos"]
		c.flame(fx, (x, -z, y), f["Size"])
	fx.build().visible_shadow = False
	pool_img = images.get("pool")
	for k, f in enumerate(table["Effects"]["Pools"]):
		name = "GamePool_%s_%s" % (f["Color"][1:], f["Strength"])
		if name not in c._mats:
			c.glow_mat(name, f["Color"], f["Strength"], image=pool_img)
			c._mats[name].name = name
		cf, (w, d) = f["CFrame"], f["Size"]
		at = Vector((cf[0], -cf[2], cf[1]))
		ax = Vector((cf[3], -cf[9], cf[6]))  # the Part's X axis, back in Blender's axes
		az = Vector((cf[5], -cf[11], cf[8]))
		pts = [at - ax * w / 2 + az * d / 2, at + ax * w / 2 + az * d / 2, at + ax * w / 2 - az * d / 2, at - ax * w / 2 - az * d / 2]
		q = c.P("GamePool%03d" % k)
		q.face(pts, name, [(0, 0), (1, 0), (1, 1), (0, 1)])
		q.build().visible_shadow = False
	for lt in table["Lights"]:
		d = lt["Draft"]
		o = bpy.data.objects.new(lt["Name"], bpy.data.lights.new(lt["Name"], "SPOT" if lt["Type"] == "SpotLight" else "POINT"))
		x, y, z = lt["Pos"]
		o.location = (x, -z, y)
		o.data.color, o.data.energy, o.data.shadow_soft_size, o.data.use_shadow, o.data.volume_factor = d["Color"], d["Watts"], d["Soft"], d["Shadow"], 0.0
		if lt["Type"] == "SpotLight":
			dx, dy, dz = lt["Dir"]
			o.rotation_euler = Vector((dx, -dz, dy)).to_track_quat("-Z", "Y").to_euler()
			o.data.spot_size, o.data.spot_blend = math.radians(lt["AngleDeg"]), d["Blend"]
		scene.collection.objects.link(o)
	return mats


def check():
	table = json.load(open(os.path.join(OUT, "layout.json")))
	assert json.load(open(PROPOSAL)) == table, "mage_c_layout.json is not this export's table"
	build_draft()
	scene = bpy.context.scene
	scene.render.image_settings.file_format = "JPEG"
	scene.render.image_settings.quality = 88
	reimport(table)
	name, eye, look, fov, _, lane, th = c.shots()[0]
	assert name == "01_event_cam"
	c.set_spot([o for o, tag in c.PLACED if tag == "runner"], th, lane)
	c.aim(scene.camera, eye, look, fov)
	path = os.path.join(OUT, "reimport_event_cam.jpg")
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)
	im = bpy.data.images.load(path)
	got = pixels_of(im)[..., :3].copy()
	src = bpy.data.images.load(ORIGINAL)
	want = pixels_of(src)[..., :3]
	assert want.shape == got.shape, (want.shape, got.shape)
	h, w, _ = got.shape
	both = np.ones((h, w * 2 + 8, 4), np.float32)
	both[:, :w, :3], both[:, w + 8 :, :3] = want, got
	out = bpy.data.images.new("MageCCheck", w * 2 + 8, h, alpha=False)
	out.pixels.foreach_set(both.ravel())
	scene.view_settings.view_transform = "Standard"  # the two pictures are saved as they are
	scene.view_settings.look = "None"
	scene.view_settings.exposure = 0.0
	out.save_render(os.path.join(OUT, "reimport_check.jpg"), scene=scene)
	diff = np.abs(want - got) * 255
	print("CHECK event camera: mean difference %.2f of 255, pixels over 24 apart %.1f%% (left: the draft's render of C, right: the exports placed from the table) -> %s" % (diff.mean(), (diff.max(2) > 24).mean() * 100, os.path.join(OUT, "reimport_check.jpg")))


if __name__ == "__main__":
	check() if "--check" in ARGV else export()
