"""Shared look and review stage for the Sakura Dojo Hub gate and dressing pieces (design doc 4.43 "Sakura Dojo Hub",
WORLD_REDESIGN_SPEC 4.5). Owner review round only: renders, no export, no upload.

Meshes are build_plaza.M (hard facets, one flat colour per face; imported, never edited), so a piece can go through
tools/blender/plaza/piece_export.run() later: Body colours from PAL, every GLOW colour becomes a Glow_<name> part.
Local axes of every piece: 1 unit = 1 stud, x right, -y front (toward the spawn), z up, floor top = 0.
World 2 "Rift Shrine" (design doc 4.47): same shapes and body colours, dusk light, the neon trim turns cyan
(tools/blender/world2/plaza_w2.py variant B, src/shared/PlazaLook.luau).
"""

import math
import os
import random
import subprocess
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.abspath(os.path.join(HERE, "..", ".."))
for p in (os.path.join(TOOLS, "plaza"), os.path.join(TOOLS, "portals"), os.path.join(TOOLS, "world2")):
	if p not in sys.path:
		sys.path.insert(0, p)
sys.dont_write_bytecode = True

import build_plaza as bp  # noqa: E402

ROOT = bp.ROOT
M = bp.M

# --- Sakura Dojo palette (reference look; body colours, flat). Names are prefixed h_ so they never collide with the plaza's. ---
PAL = {
	"h_pink": "#F7A8C8", "h_pink2": "#E978A8", "h_pink3": "#F9C6DA", "h_pink4": "#D85A92",
	"h_red": "#C8202A", "h_red2": "#9C1820", "h_gold": "#F2B53A", "h_gold2": "#C98E22",
	"h_stone": "#D9B3A8", "h_stone2": "#BE988E", "h_stone3": "#EBD0C7", "h_stone4": "#A27F77",
	"h_lstone": "#B3A79D", "h_lstone2": "#988B81", "h_lstone3": "#CBC0B5",  # lantern stone: a warmer grey (owner 2026-11-30, D2)
	"h_slate": "#4A4650", "h_slate2": "#5F5A68", "h_wood": "#8A5A2B", "h_wood2": "#68421F",
	"h_bark": "#5C3B2C", "h_bark2": "#76503A", "h_leaf": "#6FAE5A", "h_leaf2": "#548F45", "h_grass": "#86BF62", "h_soil": "#7A5A40",
	"h_water": "#5EC1E4", "h_water2": "#9EDCF2", "h_foam": "#EAF8FF", "h_lily": "#5FA048", "h_lily2": "#4C8A3B",
	"h_white": "#F7F3EF", "h_black": "#2A2628", "h_board": "#3A2630",
	"h_rock": "#A6948E", "h_rock2": "#887571", "h_rock3": "#C2B1AA", "h_moss": "#7FA35A",
	"h_fly": "#FFD860", "h_flw": "#FFF4F0", "h_flv": "#C890E8", "h_flr": "#F05A70",
	"h_lav": "#B99BF0", "h_lav2": "#8E6FD8", "h_ice": "#9FDDF5", "h_ice2": "#6AB4E2",
	"dark": "#4C3022", "black": "#231F20", "verm": "#D2341F", "verm2": "#A92617",  # used by build_plaza.M.roof and the gyro rings
}
# Emissive parts (Glow_<name> in game). World 1 colours; WORLD2_GLOW overrides.
GLOW = {
	"h_lamp": ("#FFD460", 1.6),  # lantern glow
	"h_neon": ("#FFC446", 1.4),  # the thin toned neon line under the eaves (World 1: gold, owner 2026-11-30)
	"h_crest": ("#FF5FAE", 1.15),  # the pagoda's sakura crest
	"h_flame": ("#B45CFF", 2.4), "h_flame2": ("#F0D2FF", 2.6),  # purple braziers (boss)
	"h_cryl": ("#D6BEFF", 1.4), "h_cryi": ("#BFF2FF", 1.4),  # crystal cores
	"h_rune": ("#C07BFF", 1.6),
	# the gyro rings (tools/blender/portals/race_start.py FX)
	"fxg1": ("#FFC446", 1.5), "fxg2": ("#FF9638", 1.45), "fxgw": ("#FFF0B8", 1.9),
}
WORLD2_GLOW = {
	"h_neon": ("#3CE6FF", 2.0),  # World 2 keeps its cyan accents (design doc 4.43 item 7, 4.47)
	"h_lamp": ("#FFC060", 2.4),
	"h_rune": ("#3CE6FF", 1.8),
}
WORLD = {"n": 1}


def use_world(n):
	"""Registers this set's colours in build_plaza for world n (1 or 2). Call after every factory reset."""
	WORLD["n"] = n
	bp.PAL.update(PAL)
	bp.GLOW.update(GLOW)
	if n == 2:
		bp.GLOW.update(WORLD2_GLOW)
	bp._mats.clear()


def body_colours(m):
	return sorted({m.mats[i] for i in m.fm if m.mats[i] not in bp.GLOW})


def glow_parts(m):
	return sorted({"Glow_" + m.mats[i] for i in m.fm if m.mats[i] in bp.GLOW})


def tris(m):
	return sum(len(f) - 2 for f in m.f)


def bounds(m):
	xs, ys, zs = zip(*m.v)
	return Vector((min(xs), min(ys), min(zs))), Vector((max(xs), max(ys), max(zs)))


# --- mesh helpers (all on build_plaza.M) ---
def puff(m, r, c, material, squash=0.8, seed=1, sub=2, jit=0.06, smooth=False):
	"""A round, slightly lumpy ball (icosphere: 80 tris at sub 2, 20 at sub 1): canopies, bushes.
	smooth: the faces carry smooth corner normals (the ellipsoid's), kept in m.cn {face index: [normal per corner]};
	build() and the export patch (assets/hub_pieces/dressing/piece_export_smooth.patch) use them (owner 2026-11-30, D1)."""
	rng = random.Random(seed)
	bm = bmesh.new()
	bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
	cv = Vector(c)
	pts = {}
	for v in bm.verts:
		k = 1 + rng.uniform(-jit, jit)
		pts[v.index] = cv + Vector((v.co.x * r * k, v.co.y * r * k, v.co.z * r * squash * k))
	mats = material if isinstance(material, (list, tuple)) else [material]
	for f in bm.faces:
		z = sum(v.co.z for v in f.verts) / 3
		pick = mats[0] if len(mats) == 1 else mats[min(len(mats) - 1, int((1 - z) / 2 * len(mats) * 1.15))]
		if smooth:
			if not hasattr(m, "cn"):
				m.cn = {}
			m.cn[len(m.f)] = [Vector((v.co.x / r, v.co.y / r, v.co.z / (r * squash))).normalized() for v in f.verts]
		m.face([pts[v.index] for v in f.verts], pick)
	bm.free()


def build(m, col):
	"""m.build(col), then the smooth corner normals of smooth puffs (m.cn); every other face keeps its flat normal."""
	ob = m.build(col)
	cn = getattr(m, "cn", None)
	if cn:
		me = ob.data
		normals = []
		for i, poly in enumerate(me.polygons):
			normals.extend(cn[i] if i in cn else [tuple(poly.normal)] * poly.loop_total)
		me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
		me.normals_split_custom_set([tuple(n) for n in normals])
	return ob


def rock(m, size, c, seed=1, mats=("h_rock", "h_rock2", "h_rock3"), rot=0.0, flat=0.7):
	"""A chunky low-poly stone: a squashed, jittered icosphere (80 tris)."""
	rng = random.Random(seed)
	bm = bmesh.new()
	bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1)
	cv = Vector(c)
	R = Matrix.Rotation(rot, 3, "Z")
	pts = {}
	for v in bm.verts:
		k = 1 + rng.uniform(-0.18, 0.18)
		z = v.co.z if v.co.z > -0.4 else -0.4  # a flat bottom
		pts[v.index] = cv + R @ Vector((v.co.x * size[0] / 2 * k, v.co.y * size[1] / 2 * k, (z + 0.4) / 1.4 * size[2] * k))
	for f in bm.faces:
		n = f.normal
		pick = mats[2] if n.z > 0.55 else (mats[0] if (n.x + n.y) > -0.3 else mats[1])
		m.face([pts[v.index] for v in f.verts], pick)
	bm.free()


def prism(m, poly, y0, y1, front, side=None, back=None):
	"""An extruded flat outline: poly = [(x, z)] in the xz plane, from y0 (front) to y1 (back)."""
	side = side or front
	back = back or front
	F = [(x, y0, z) for x, z in poly]
	B = [(x, y1, z) for x, z in poly]
	m.face(F, front)
	m.face(B[::-1], back)
	n = len(poly)
	for k in range(n):
		m.face([F[k], B[k], B[(k + 1) % n], F[(k + 1) % n]], side)


def flat_prism(m, poly, z0, z1, top, side=None):
	"""An extruded outline lying flat: poly = [(x, y)], from z0 up to z1."""
	side = side or top
	lo = [(x, y, z0) for x, y in poly]
	hi = [(x, y, z1) for x, y in poly]
	m.face(hi, top)
	m.face(lo[::-1], side)
	n = len(poly)
	for k in range(n):
		m.face([lo[k], lo[(k + 1) % n], hi[(k + 1) % n], hi[k]], side)


def ngon(r, n, rot=0.0, cx=0.0, cy=0.0):
	return [(cx + r * math.cos(rot + k / n * math.tau), cy + r * math.sin(rot + k / n * math.tau)) for k in range(n)]


def sakura_crest(m, c, r, y, petal="h_crest", centre="h_gold", depth=0.3, ring=None):
	"""The five-petal sakura crest, standing in the xz plane facing -y, centre c = (x, z). Petals are notched ovals."""
	cx, cz = c
	for k in range(5):
		a = math.pi / 2 + k / 5 * math.tau
		ca, sa = math.cos(a), math.sin(a)
		pts = []
		for u, w in ((0.18, 0.0), (0.35, 0.2), (0.62, 0.3), (0.88, 0.24), (1.0, 0.1), (0.9, 0.0), (1.0, -0.1), (0.88, -0.24), (0.62, -0.3), (0.35, -0.2)):
			px, pz = u * r, w * r
			pts.append((cx + px * ca - pz * sa, cz + px * sa + pz * ca))
		prism(m, pts[::-1], y, y + depth, petal)
	prism(m, ngon(r * 0.22, 10, 0, cx, cz)[::-1], y - 0.08, y + depth, centre)
	if ring:
		m.hoop(r * 1.12, (cx, y + depth / 2, cz), r * 0.1, ring, n=24)


def checker(m, origin, u, v, nu, nv, cell, mats=("h_black", "h_white")):
	"""A flat checkered flag: nu x nv cells from origin along unit vectors u and v, both faces."""
	o, u, v = Vector(origin), Vector(u), Vector(v)
	for i in range(nu):
		for j in range(nv):
			p = [o + u * (i * cell) + v * (j * cell), o + u * ((i + 1) * cell) + v * (j * cell), o + u * ((i + 1) * cell) + v * ((j + 1) * cell), o + u * (i * cell) + v * ((j + 1) * cell)]
			k = mats[(i + j) % 2]
			m.face(p, k)
			m.face(p[::-1], k)


def hang_lantern(m, x, y, z_top, s=1.0, body="h_red", glow="h_lamp"):
	"""A small hanging paper lantern: cord, cap, glowing body, cap."""
	m.box((0.12 * s, 0.12 * s, 0.8 * s), (x, y, z_top - 0.4 * s), "h_black")
	m.cyl(0.45 * s, 0.25 * s, (x, y, z_top - 1.05 * s), body, n=6)
	m.cyl(0.62 * s, 1.5 * s, (x, y, z_top - 2.55 * s), glow, n=6, r2=0.62 * s)
	m.cyl(0.45 * s, 0.25 * s, (x, y, z_top - 2.8 * s), body, n=6)


# --- review stage ---
BACKDROP = {1: "#EADCDF", 2: "#5A4A70"}
GROUND = {1: "#E2CFD0", 2: "#4E4260"}


def scene(world=1, samples=24, size=(1600, 900), ground=True):
	"""A fresh scene: soft golden-hour light (World 1) or dusk (World 2) over a light grey-pink (or dusk) backdrop."""
	bpy.ops.wm.read_factory_settings(use_empty=True)
	use_world(world)
	sc = bpy.context.scene
	sc.render.engine = "BLENDER_EEVEE"
	sc.render.resolution_x, sc.render.resolution_y = size
	sc.render.image_settings.file_format = "JPEG"
	sc.render.image_settings.quality = 90
	sc.view_settings.view_transform = "Standard"
	sc.view_settings.look = "None"
	try:
		sc.eevee.taa_render_samples = samples
	except AttributeError:
		pass
	for attr, val in (("use_shadows", True), ("use_raytracing", False)):
		try:
			setattr(sc.eevee, attr, val)
		except AttributeError:
			pass
	w = bpy.data.worlds.new("Backdrop")
	w.use_nodes = True
	nt = w.node_tree
	bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
	tc = nt.nodes.new("ShaderNodeTexCoord")
	sep = nt.nodes.new("ShaderNodeSeparateXYZ")
	ramp = nt.nodes.new("ShaderNodeValToRGB")
	nt.links.new(tc.outputs["Generated"], sep.inputs[0])
	nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
	cr = ramp.color_ramp
	if world == 1:
		cr.elements[0].color, cr.elements[1].color = bp.rgb("#F3E3DC"), bp.rgb("#E2D6E0")
		bg.inputs["Strength"].default_value = 1.0
	else:
		cr.elements[0].position, cr.elements[0].color = 0.0, bp.rgb("#E08A8E")
		cr.elements[1].position, cr.elements[1].color = 0.7, bp.rgb("#3A3068")
		mid = cr.elements.new(0.25)
		mid.color = bp.rgb("#8A62A8")
		bg.inputs["Strength"].default_value = 0.8
	nt.links.new(ramp.outputs[0], bg.inputs["Color"])
	sc.world = w
	sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
	sun.data.angle = math.radians(6)
	if world == 1:
		sun.data.energy, sun.data.color = 2.7, (1.0, 0.86, 0.68)
		sun.rotation_euler = (math.radians(58), 0, math.radians(-38))
	else:
		sun.data.energy, sun.data.color = 1.8, bp.rgb("#FFB08A")[:3]
		sun.rotation_euler = (math.radians(70), 0, math.radians(-50))
	sc.collection.objects.link(sun)
	fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "SUN"))
	fill.data.energy = 0.9 if world == 1 else 0.6
	fill.data.color = (0.85, 0.88, 1.0) if world == 1 else (0.6, 0.75, 1.0)
	fill.data.use_shadow = False
	fill.rotation_euler = (math.radians(60), 0, math.radians(150))
	sc.collection.objects.link(fill)
	if ground:
		g = M("Ctx_Ground")
		bp.PAL["ctx_ground"] = GROUND[world]
		g.face([(-2000, -2000, -0.02), (2000, -2000, -0.02), (2000, 2000, -0.02), (-2000, 2000, -0.02)], "ctx_ground")
		g.build(sc.collection)
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.sensor_fit = "VERTICAL"
	cam.data.clip_end = 5000
	cam.data.clip_start = 0.1
	sc.collection.objects.link(cam)
	sc.camera = cam
	return sc, cam


def point_light(at, colour, watts, radius=1.0, name="Lamp"):
	lo = bpy.data.objects.new(name, bpy.data.lights.new(name, "POINT"))
	lo.data.energy, lo.data.shadow_soft_size, lo.data.color = watts, radius, bp.rgb(colour)[:3]
	lo.location = at
	bpy.context.scene.collection.objects.link(lo)
	return lo


def lamp_lights(m, matrix=None, watts=None):
	"""A soft point light at the middle of each separate lantern glow (render only: the game adds its own PointLights)."""
	watts = watts if watts is not None else (60 if WORLD["n"] == 1 else 140)
	matrix = matrix or m.matrix
	cells = {}
	for f, k in zip(m.f, m.fm):
		if m.mats[k] != "h_lamp":
			continue
		c = sum((m.v[i] for i in f), Vector()) / len(f)
		key = (round(c.x / 3), round(c.y / 3), round(c.z / 3))
		cells.setdefault(key, []).append(c)
	for pts in cells.values():
		c = sum(pts, Vector()) / len(pts)
		point_light(matrix @ c, GLOW["h_lamp"][0], watts, 0.6)


def capsule(at, name="Player", height=5.0, colour="#5B7BD6"):
	"""The 5-stud placeholder player: a plain capsule standing at `at`."""
	bp.PAL["ctx_player"] = colour
	r = 0.9
	bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=r, depth=height - 2 * r, location=(at[0], at[1], at[2] + height / 2))
	body = bpy.context.object
	bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=r, location=(at[0], at[1], at[2] + height - r))
	top = bpy.context.object
	bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=r, location=(at[0], at[1], at[2] + r))
	bot = bpy.context.object
	for ob in (body, top, bot):
		ob.data.materials.append(bp.mat("ctx_player"))
		for p in ob.data.polygons:
			p.use_smooth = True
	bpy.ops.object.select_all(action="DESELECT")
	for ob in (body, top, bot):
		ob.select_set(True)
	bpy.context.view_layer.objects.active = body
	bpy.ops.object.join()
	body.name = name
	return body


def label(text, at, size=1.2, colour="#3A2630", rot=(math.radians(70), 0, 0), name="Label"):
	key = "ctx_label_" + colour.strip("#").lower()
	bp.PAL[key] = colour
	cu = bpy.data.curves.new(name, "FONT")
	cu.body = text
	cu.size = size
	cu.align_x = "CENTER"
	cu.align_y = "CENTER"
	cu.extrude = 0.02
	cu.materials.append(bp.mat(key))
	ob = bpy.data.objects.new(name, cu)
	ob.location = at
	ob.rotation_euler = rot
	bpy.context.scene.collection.objects.link(ob)
	return ob


def aim(cam, eye, look, fov=40, ortho=None):
	e, l = Vector(eye), Vector(look)
	cam.location = e
	cam.rotation_euler = (l - e).to_track_quat("-Z", "Y").to_euler()
	if ortho:
		cam.data.type = "ORTHO"
		cam.data.ortho_scale = ortho
	else:
		cam.data.type = "PERSP"
		cam.data.angle_y = math.radians(fov)


def shoot(path):
	os.makedirs(os.path.dirname(path), exist_ok=True)
	bpy.context.scene.render.filepath = path
	bpy.ops.render.render(write_still=True)
	print("SHOT", os.path.relpath(path, ROOT), flush=True)


def frame(lo, hi, view, fov=35, pad=1.0):
	"""Eye and look point that fit the box (lo, hi) from direction `view` (a vector from the target toward the camera)."""
	c = (lo + hi) / 2
	r = (hi - lo).length / 2 * pad
	d = r / math.tan(math.radians(fov) / 2)
	v = Vector(view).normalized()
	return c + v * d, c


def tile(paths, out, cols=2):
	"""A contact sheet of equal images (ffmpeg xstack). Removes nothing."""
	n = len(paths)
	rows = math.ceil(n / cols)
	w, h = 800, 450
	layout = "|".join("%d_%d" % ((k % cols) * w, (k // cols) * h) for k in range(n))
	args = ["ffmpeg", "-v", "error", "-y"]
	for p in paths:
		args += ["-i", p]
	filt = "".join("[%d:v]scale=%d:%d[s%d];" % (k, w, h, k) for k in range(n))
	filt += "".join("[s%d]" % k for k in range(n)) + "xstack=inputs=%d:layout=%s:fill=white" % (n, layout)
	args += ["-filter_complex", filt, "-q:v", "3", out]
	subprocess.run(args, check=True)
	print("SHEET", os.path.relpath(out, ROOT), flush=True)
