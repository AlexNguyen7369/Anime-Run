"""Blender side of the portal motion drafts (goal blender-redo, deliverable br-portals). Renders only: no export, no game data.

Builds the moving pieces a sheet lists, keys them from motion.pose() (one key per frame, so Blender shows exactly the
closed-form motion), renders the loop, and writes the frame strip, the mp4 and the motion sheet. The static gates come
from the approved scripts (tools/blender/plaza: draft_gate, draft_boss_gate, build_plaza), imported and never edited.
"""

import json
import math
import os
import random
import shutil
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
for p in (HERE, os.path.join(HERE, "..", "plaza"), os.path.join(HERE, "..", "world2")):
	sys.path.insert(0, p)

import build_plaza as bp  # noqa: E402
import draft_gate as dg  # noqa: E402
import motion  # noqa: E402

ROOT = bp.ROOT
OUT = os.path.join(ROOT, "assets", "portal_draft")
SHEETS = os.path.join(HERE, "motion")
TMP = os.environ.get("PORTAL_TMP", os.path.join(ROOT, "build", "portal_draft"))
W, H = 960, 540
FAR_CROP = (0.3, 0.2, 0.7, 0.6)  # the far strip shows the middle of the 150-stud frame enlarged 2.5 times (far.png is the whole frame)


# --- scene ---
def scene(dusk=False, samples=12, size=(W, H)):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bp._mats.clear()
	sc = bpy.context.scene
	cam = bp.setup_world(sc)
	sc.render.resolution_x, sc.render.resolution_y = size
	sc.render.resolution_percentage = 100
	sc.render.image_settings.file_format = "PNG"
	sc.render.threads_mode, sc.render.threads = "FIXED", 2
	sc.eevee.taa_render_samples = samples
	sc.render.fps = 24
	cam.data.clip_start, cam.data.clip_end = 0.5, 4000
	if dusk:  # World 2's plaza hour: the glow has less daylight to beat
		ramp = next(n for n in sc.world.node_tree.nodes if n.type == "VALTORGB").color_ramp
		for el, c in zip(sorted(ramp.elements, key=lambda e: e.position), ("#F29A7A", "#D97C8E", "#8B5FA8", "#3B3470")):
			el.color = bp.rgb(c)
		sun = bpy.data.objects["Sun"]
		sun.data.energy, sun.data.color = 1.5, (1.0, 0.62, 0.55)
	bloom(sc)
	bp.PAL.update(dg.PAL)
	bp.PAL.setdefault("skin", "#F2C89B")
	col = bpy.data.collections.new("Portal")
	sc.collection.children.link(col)
	g = bp.M("Ground")
	g.cyl(210, 0.4, (0, 0, -0.4), "pave", n=40)
	rng = random.Random(5)
	for k in range(90):  # a few paving slabs so the floor has scale
		a, r = rng.uniform(0, math.tau), rng.uniform(18, 190) if k % 2 else rng.uniform(18, 60)
		g.box((rng.uniform(5, 9), rng.uniform(5, 9), 0.06), (r * math.cos(a), r * math.sin(a), 0.0), "pave2", Matrix.Rotation(a, 3, "Z"))
	g.box((3000, 3000, 0.2), (0, 0, -0.5), "grass")
	for k in range(46):  # pines and far hills: depth behind the moving pieces
		a = rng.uniform(0.06, 0.94) * math.pi
		r = rng.uniform(225, 420)
		x, y, h = r * math.cos(a), r * math.sin(a), rng.uniform(26, 44)
		g.cyl(1.6, h * 0.25, (x, y, 0), "bark", n=6)
		for j in range(3):
			g.cyl(h * (0.3 - 0.07 * j), h * 0.36, (x, y, h * (0.2 + 0.24 * j)), "pine" if (k + j) % 2 else "pine2", n=7, r2=0)
	for k in range(9):
		a = (0.08 + 0.105 * k) * math.pi
		r, h = rng.uniform(700, 950), rng.uniform(150, 300)
		g.cyl(h * 1.3, h, (r * math.cos(a), r * math.sin(a), 0), "mtn" if k % 2 else "mtn2", n=6, r2=0)
	g.build(col)
	return sc, cam, col


def bloom(sc, threshold=1.0, strength=0.75, size=0.55):
	"""Roblox's Bloom post effect stands in for this in the game (Blender 5 compositor API, as world2/build_track.bloom)."""
	try:
		tree = bpy.data.node_groups.new("Bloom", "CompositorNodeTree")
		tree.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
		layers = tree.nodes.new("CompositorNodeRLayers")
		glare = tree.nodes.new("CompositorNodeGlare")
		glare.inputs["Type"].default_value = "Bloom"
		glare.inputs["Threshold"].default_value = threshold
		glare.inputs["Strength"].default_value = strength
		try:
			glare.inputs["Size"].default_value = size
		except KeyError:
			pass
		out = tree.nodes.new("NodeGroupOutput")
		tree.links.new(layers.outputs["Image"], glare.inputs["Image"])
		tree.links.new(glare.outputs["Image"], out.inputs[0])
		sc.compositing_node_group = tree
	except (AttributeError, KeyError, TypeError) as err:
		print("BLOOM skipped:", err)


def figure(col, at, name="Scale"):
	"""The 5.5-stud scale figure of the gate drafts."""
	return dg.figure(name, Matrix.Translation(Vector(at))).build(col)


def light(col, at, colour, energy, name="FxLight", radius=4):
	lo = bpy.data.objects.new(name, bpy.data.lights.new(name, "POINT"))
	lo.data.energy, lo.data.shadow_soft_size, lo.data.color = energy, radius, bp.rgb(colour)[:3]
	lo.location = at
	col.objects.link(lo)
	return lo


def aim(cam, eye, look, fov):
	e, l = Vector(eye), Vector(look)
	cam.location = e
	cam.rotation_euler = (l - e).to_track_quat("-Z", "Y").to_euler()
	cam.data.angle_y = math.radians(fov)


# --- materials: neon whose strength and opacity follow the object's "glow" and "alpha" properties ---
FX_COLOURS = {}  # neon material name -> colour, for the sheet


def fx_mat(name, colour, strength, base=None):
	FX_COLOURS[name] = colour
	if name in bp._mats:
		return bp._mats[name]
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	nt = m.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
	bsdf.inputs["Base Color"].default_value = bp.rgb(base or colour)
	bsdf.inputs["Emission Color"].default_value = bp.rgb(colour)
	bsdf.inputs["Roughness"].default_value = 0.6
	glow = nt.nodes.new("ShaderNodeAttribute")
	glow.attribute_type, glow.attribute_name = "OBJECT", "glow"
	mul = nt.nodes.new("ShaderNodeMath")
	mul.operation = "MULTIPLY"
	mul.inputs[1].default_value = strength
	nt.links.new(glow.outputs["Fac"], mul.inputs[0])
	nt.links.new(mul.outputs[0], bsdf.inputs["Emission Strength"])
	alpha = nt.nodes.new("ShaderNodeAttribute")
	alpha.attribute_type, alpha.attribute_name = "OBJECT", "alpha"
	clear = nt.nodes.new("ShaderNodeBsdfTransparent")
	mix = nt.nodes.new("ShaderNodeMixShader")
	nt.links.new(alpha.outputs["Fac"], mix.inputs[0])
	nt.links.new(clear.outputs[0], mix.inputs[1])
	nt.links.new(bsdf.outputs[0], mix.inputs[2])
	nt.links.new(mix.outputs[0], out.inputs["Surface"])
	try:
		m.surface_render_method = "BLENDED"
	except (AttributeError, TypeError):
		pass
	bp._mats[name] = m
	return m


# --- the moving pieces' meshes: long axis local +z, centred, hard facets, one flat colour per face ---
def _shard(m, s, rng, mats, n=5):
	"""A crystal splinter: two tips and two uneven rings. 4n triangles."""
	w, d, h = s
	a, b, c = (mats + mats[-1:] * 2)[:3]
	off = rng.uniform(0, math.tau)
	ring = lambda z, k: [Vector((w / 2 * k * rng.uniform(0.75, 1.1) * math.cos(off + i / n * math.tau), d / 2 * k * rng.uniform(0.75, 1.1) * math.sin(off + i / n * math.tau), z)) for i in range(n)]
	lo, hi = ring(-h * 0.2, 1.0), ring(h * 0.16, 0.8)
	t0, t1 = Vector((rng.uniform(-0.1, 0.1) * w, 0, -h / 2)), Vector((rng.uniform(-0.12, 0.12) * w, 0, h / 2))
	for i in range(n):
		j = (i + 1) % n
		m.face([t0, lo[j], lo[i]], b if i % 2 else c)
		m.face([lo[i], lo[j], hi[j], hi[i]], a if i % 2 else b)
		m.face([hi[i], hi[j], t1], a if i % 2 == 0 else c)


def _slab(m, s, rng, mats):
	"""A hewn floating stone, as the gate drafts' boulders (draft_gate.rock)."""
	dg.rock(m, s, (0, 0, 0), rng, (mats * 4)[:4], sub=0, jit=0.12, flat=0.78)


def _blade(m, s, rng, mats):
	"""A flat kite with a ridge on both faces: 8 triangles. Tip at +z."""
	w, d, h = s
	a, b = (mats * 2)[:2]
	tip, tail, lf, rt = Vector((0, 0, h / 2)), Vector((0, 0, -h / 2)), Vector((-w / 2, 0, -h * 0.12)), Vector((w / 2, 0, -h * 0.12))
	for y, flip in ((-d / 2, False), (d / 2, True)):
		r = Vector((0, y, -h * 0.05))
		for k, (p, q) in enumerate(((tip, lf), (lf, tail), (tail, rt), (rt, tip))):
			m.face([p, r, q] if flip else [p, q, r], a if k in (0, 3) else b)


def _chevron(m, s, rng, mats):
	"""An arrowhead pointing +z, cut from a plate: 20 triangles."""
	w, d, h = s
	a, b = (mats * 2)[:2]
	o = [(0, h / 2), (w / 2, -h * 0.15), (w / 2, -h / 2), (0, -h * 0.08), (-w / 2, -h / 2), (-w / 2, -h * 0.15)]
	P = lambda q, y: Vector((q[0], y, q[1]))
	for y, flip in ((-d / 2, False), (d / 2, True)):
		for quad in ((0, 1, 2, 3), (0, 3, 4, 5)):
			pts = [P(o[k], y) for k in quad]
			m.face(pts[::-1] if not flip else pts, a)
	for k in range(6):
		j = (k + 1) % 6
		m.face([P(o[k], -d / 2), P(o[j], -d / 2), P(o[j], d / 2), P(o[k], d / 2)], b)


def _arc(m, s, rng, mats, R=8.0, deg=40.0, k=3, jag=0.0):
	"""A segment of a ring of radius R whose centre is at local (0, 0, R): the piece sits on the ring facing its centre.
	s = (radial width, depth along the ring's axis, unused). jag > 0 breaks the two ends unevenly (a fragment of a
	shattered ring). 8k + 4 triangles."""
	w, d, _ = s
	a, b = (mats * 2)[:2]
	c = (mats * 3)[2]
	half = math.radians(deg) / 2
	sec = lambda f, rr, y: Vector(((rr) * math.sin(f), y, R - rr * math.cos(f)))
	ends = {i: [rng.uniform(-jag, jag) * half for _ in range(4)] for i in (0, k)}

	def q(i):
		f = -half + 2 * half * i / k
		o = ends.get(i, [0, 0, 0, 0])
		return [sec(f + o[0], R + w / 2, -d / 2), sec(f + o[1], R + w / 2, d / 2), sec(f + o[2], R - w / 2, d / 2), sec(f + o[3], R - w / 2, -d / 2)]

	for i in range(k):
		A, B = q(i), q(i + 1)
		for e in range(4):
			m.face([A[e], A[(e + 1) % 4], B[(e + 1) % 4], B[e]], (c if e == 0 else a) if e in (0, 2) else b)
		if i == 0:
			m.face(A[::-1], b)
		if i == k - 1:
			m.face(B, b)


def _band(m, s, rng, mats, outline=None, n=24):
	"""A thin flat loop in the local xz plane, both faces: a ripple or a shock ring. outline(angle) -> radius (default 1);
	s = (radius scale, band width as a fraction of the radius, unused). 4n triangles."""
	R, wf, _ = s
	a = mats[0]
	f = outline or (lambda t: 1.0)
	P = lambda t, k: Vector((math.cos(t) * f(t) * R * k, 0, math.sin(t) * f(t) * R * k))
	for i in range(n):
		t0, t1 = i / n * math.tau, (i + 1) / n * math.tau
		q = [P(t0, 1 - wf), P(t1, 1 - wf), P(t1, 1), P(t0, 1)]
		m.face(q, a)
		m.face(q[::-1], a)


def _flame(m, s, rng, mats):
	"""A tongue of flame: an outer and an inner kite, flat, both faces. Base at z = 0 (it stretches upward). 8 triangles."""
	w, d, h = s
	a, b = (mats * 2)[:2]
	lean = rng.uniform(-0.18, 0.18) * w
	for k, (kk, colour, y) in enumerate(((1.0, a, 0.0), (0.55, b, -0.12))):
		q = [Vector((0, y, 0)), Vector((w / 2 * kk, y, h * 0.3 * kk)), Vector((lean, y, h * kk)), Vector((-w / 2 * kk, y, h * 0.3 * kk))]
		m.face(q, colour)
		m.face([p + Vector((0, 0.24 - 2 * y, 0)) for p in q][::-1], colour)


def _spark(m, s, rng, mats):
	r = s[0] / 2
	p = [Vector(v) * r for v in ((1, 0, 0), (0, 1, 0), (-1, 0, 0), (0, -1, 0))]
	for z in (1.6 * r, -1.6 * r):
		for i in range(4):
			q = [p[i], p[(i + 1) % 4], Vector((0, 0, z))]
			m.face(q if z > 0 else q[::-1], mats[0])


def _rod(m, s, rng, mats):
	"""A unit rod from the origin to +z (a beam between two points: scaled along z)."""
	m.beam((0, 0, 0), (0, 0, 1), 1.0, mats[0], 4)


KINDS = {"shard": _shard, "slab": _slab, "blade": _blade, "chevron": _chevron, "arc": _arc, "band": _band, "flame": _flame, "spark": _spark, "rod": _rod}
OUTLINES = {}  # name -> outline(angle), registered by a portal file for its ripple


def mesh_of(name, spec):
	"""spec: {kind, size, seed, mats, args, add: [more specs with an offset "at" and Euler "rot" in degrees]}."""
	m = bp.M(name)

	def put(sp):
		rng = random.Random(sp.get("seed", 1))
		args = dict(sp.get("args", {}))
		if "outline" in args:
			args["outline"] = OUTLINES[args["outline"]]
		xf = Matrix.Translation(Vector(sp.get("at", (0, 0, 0))))
		for ax, deg in zip("XYZ", sp.get("rot", (0, 0, 0))):
			xf = xf @ Matrix.Rotation(math.radians(deg), 4, ax)
		n0 = len(m.v)
		KINDS[sp["kind"]](m, sp["size"], rng, list(sp["mats"]), **args)
		m.v[n0:] = [xf @ v for v in m.v[n0:]]

	put(spec)
	for sp in spec.get("add", []):
		put(sp)
	return m


def tris(m):
	return sum(len(f) - 2 for f in m.f)


# --- keys ---
def _curves(idb):
	ad = idb.animation_data_create()
	act = bpy.data.actions.new(idb.name + "_motion")
	ad.action = act
	slot = act.slots.new(id_type=idb.id_type, name=idb.name)
	ad.action_slot = slot
	strip = act.layers.new("Layer").strips.new(type="KEYFRAME")
	return strip.channelbag(slot, ensure=True).fcurves


def _key(fcs, path, index, values, first=1):
	fc = fcs.new(path, index=index)
	n = len(values)
	fc.keyframe_points.add(n)
	co = np.empty(n * 2, dtype=np.float32)
	co[0::2] = np.arange(first, first + n)
	co[1::2] = values
	fc.keyframe_points.foreach_set("co", co)
	for kp in fc.keyframe_points:
		kp.interpolation = "LINEAR"
	fc.update()


def _track(ob, poses, first=1):
	ob.rotation_mode = "QUATERNION"
	ob["glow"], ob["alpha"] = 1.0, 1.0
	fcs = _curves(ob)
	for i in range(3):
		_key(fcs, "location", i, [p[0][i] for p in poses], first)
		_key(fcs, "scale", i, [max(p[2][i], 1e-4) for p in poses], first)
	prev, quats = None, []
	for p in poses:
		q = p[1]
		if prev and sum(a * b for a, b in zip(prev, q)) < 0:
			q = tuple(-a for a in q)
		quats.append(q)
		prev = q
	for i in range(4):
		_key(fcs, "rotation_quaternion", i, [q[i] for q in quats], first)
	_key(fcs, '["glow"]', 0, [p[3] for p in poses], first)
	_key(fcs, '["alpha"]', 0, [p[4] for p in poses], first)


def build(col, sheet):
	"""The sheet's pieces, emitters' stand-in sparks and beams as objects. Fills each piece's "tris" and returns the objects."""
	obs = {"pieces": [], "sparks": [], "beams": []}
	for p in sheet["pieces"]:
		m = mesh_of(p["name"], p["mesh"])
		p["tris"] = tris(m)
		p["parts"] = len({n.startswith("fx") for n in m.mats})  # a MeshPart has one material: neon faces are a second part
		obs["pieces"].append(m.build(col))
	for em in sheet.get("emitters", []):
		n = max(1, round(em["rate"] * em["lifetime"]))
		em["particles"] = n
		row = []
		for i in range(n):
			m = mesh_of(f"{em['name']}_{i}", {"kind": "spark", "size": (1, 1, 1), "mats": [em["mat"]]})
			row.append(m.build(col))
		obs["sparks"].append(row)
	for b in sheet.get("beams", []):
		obs["beams"].append(mesh_of(b["name"], {"kind": "rod", "size": (1, 1, 1), "mats": [b["mat"]]}).build(col))
	return obs


def bake(sheet, obs, frames, fps, states=None, event_at=None, t0=0.0, first=1):
	"""Key every object from the sheet alone (round-tripped through JSON: what the file does not hold cannot move anything)."""
	sheet = json.loads(json.dumps(sheet))
	states = states or (lambda t: {})
	E = lambda t: motion.env(sheet, t, states(t), event_at)
	times = [t0 + f / fps for f in range(frames)]
	envs = [E(t) for t in times]
	by_name = {p["name"]: p for p in sheet["pieces"]}
	where = lambda ref, t: motion.pose(by_name[ref], t, E(t))[0] if isinstance(ref, str) else tuple(ref)
	for p, ob in zip(sheet["pieces"], obs["pieces"]):
		_track(ob, [motion.pose(p, t, e) for t, e in zip(times, envs)], first)
	for em, row in zip(sheet.get("emitters", []), obs["sparks"]):
		n = len(row)
		gate = em.get("gate")
		for i, ob in enumerate(row):
			poses = []
			for t in times:
				u, off, born, h = motion.particle(em, i, n, t)
				o = where(em["at"], born)
				jit = em.get("box", (0, 0, 0))
				o = motion.add(o, ((h[0] - 0.5) * jit[0], (h[1] - 0.5) * jit[1], (h[2] - 0.5) * jit[2]))
				k = em["size"] * (0.6 + 0.8 * h[0]) * motion.smooth(u / 0.12) * (1 - u) ** 0.7
				if gate:
					v = E(born).get(gate["by"], 0.0)  # "min": on above it; "max": on below it
					k *= motion.smooth((v - gate["min"]) / gate.get("soft", 0.1)) if "min" in gate else motion.smooth((gate["max"] - v) / gate.get("soft", 0.1))
				spin = motion.qaxis((h[0] - 0.5, h[1] - 0.5, h[2] + 0.1), 5 * u + h[1] * 6)
				poses.append((motion.add(o, off), spin, (k, k, k), 1.0, 1.0))
			_track(ob, poses, first)
	for b, ob in zip(sheet.get("beams", []), obs["beams"]):
		poses = []
		for t, e in zip(times, envs):
			a, c = where(b["a"], t), where(b["b"], t)
			d = motion.sub(c, a)
			L = math.sqrt(motion.dot(d, d))
			q = Vector(d).to_track_quat("Z", "Y")
			g = b.get("glow", 1.0) + sum(e.get(k, 0.0) * v for k, v in b.get("glow_gains", {}).items())
			w = b["width"] * max(b.get("show", 1.0) + sum(e.get(k, 0.0) * v for k, v in b.get("width_gains", {}).items()), 0.0)
			poses.append((a, tuple(q), (w, w, L), max(g, 0.0), 1.0))
		_track(ob, poses, first)
	return sheet


def loop_error(sheet, states=None, event_at=None):
	"""How far the picture at t = loop is from the picture at t = 0: for each piece the distance to the nearest piece with
	the same mesh at t = 0 (so a ring of twins may turn by one place). Studs; 0 means a seamless loop."""
	L = sheet["loop"]
	e0, e1 = motion.env(sheet, 0.0, states, event_at), motion.env(sheet, L, states, event_at)
	start = [(json.dumps(p["mesh"], sort_keys=True), motion.pose(p, 0.0, e0)) for p in sheet["pieces"]]
	worst = 0.0
	for p in sheet["pieces"]:
		key, b = json.dumps(p["mesh"], sort_keys=True), motion.pose(p, L, e1)
		best = min(math.dist(a[0], b[0]) + abs(a[2][0] - b[2][0]) + 2 * (1 - abs(sum(x * y for x, y in zip(a[1], b[1])))) for k, a in start if k == key)
		worst = max(worst, best)
	return worst


# --- output ---
def render_still(sc, path, frame=None):
	if frame is not None:
		sc.frame_set(frame)
	im = sc.render.image_settings
	im.file_format, im.quality = "JPEG", 92
	sc.render.filepath = path
	bpy.ops.render.render(write_still=True)
	im.file_format = "PNG"
	print("SHOT", path, flush=True)


def render_frames(sc, name, frames, first=1):
	d = os.path.join(TMP, name)
	shutil.rmtree(d, ignore_errors=True)
	os.makedirs(d)
	files = []
	for f in range(first, first + frames):
		sc.frame_set(f)
		sc.render.filepath = os.path.join(d, f"{f:04d}.png")
		bpy.ops.render.render(write_still=True)
		files.append(sc.render.filepath)
	print("FRAMES", name, len(files), flush=True)
	return files


def _pixels(path):
	img = bpy.data.images.load(path)
	w, h = img.size
	a = np.empty(w * h * 4, dtype=np.float32)
	img.pixels.foreach_get(a)
	bpy.data.images.remove(img)
	return a.reshape(h, w, 4)[::-1]


def strip(files, out, cols=4, tile=(480, 270), crop=None):
	"""A contact sheet: the picked frames left to right, top to bottom, with a tick along the top that grows with time.
	crop = (x0, y0, x1, y1) fractions of the frame (top-left origin) to enlarge the part that matters."""
	rows = math.ceil(len(files) / cols)
	tw, th = tile
	sheet = np.zeros((rows * th + (rows - 1) * 4, cols * tw + (cols - 1) * 4, 4), dtype=np.float32)
	sheet[..., 3] = 1
	for i, f in enumerate(files):
		a = _pixels(f)
		if crop:
			h, w = a.shape[:2]
			a = a[int(crop[1] * h) : int(crop[3] * h), int(crop[0] * w) : int(crop[2] * w)]
		h, w = a.shape[:2]
		ys, xs = (np.arange(th) * h / th).astype(int), (np.arange(tw) * w / tw).astype(int)
		t = a[ys][:, xs].copy()
		t[0:5, : max(4, int(tw * (i + 1) / len(files)))] = (1, 1, 1, 1)
		r, c = divmod(i, cols)
		sheet[r * (th + 4) : r * (th + 4) + th, c * (tw + 4) : c * (tw + 4) + tw] = t
	img = bpy.data.images.new("strip", sheet.shape[1], sheet.shape[0], alpha=False)
	img.pixels.foreach_set(sheet[::-1].ravel())
	img.filepath_raw, img.file_format = out, "PNG" if out.endswith(".png") else "JPEG"
	bpy.context.scene.render.image_settings.quality = 90
	os.makedirs(os.path.dirname(out), exist_ok=True)
	img.save()
	bpy.data.images.remove(img)
	print("STRIP", out, flush=True)


def video(files, out, fps, repeat=1):
	"""The frames as an H.264 mp4 through Blender's own encoder (no ffmpeg on this machine), the loop played repeat times."""
	sc = bpy.data.scenes.new("Video")
	se = sc.sequence_editor_create()
	n = len(files)
	for r in range(repeat):
		st = se.strips.new_image(f"loop{r}", files[0], 1, 1 + r * n)
		for f in files[1:]:
			st.elements.append(os.path.basename(f))
	a = _pixels(files[0])
	sc.render.resolution_x, sc.render.resolution_y = a.shape[1], a.shape[0]
	sc.render.resolution_percentage = 100
	sc.frame_start, sc.frame_end = 1, n * repeat
	sc.render.fps = fps
	sc.view_settings.view_transform = "Standard"
	im = sc.render.image_settings
	try:
		im.media_type = "VIDEO"
	except (AttributeError, TypeError):
		pass
	im.file_format = "FFMPEG"
	sc.render.ffmpeg.format, sc.render.ffmpeg.codec = "MPEG4", "H264"
	sc.render.ffmpeg.constant_rate_factor = "HIGH"
	sc.render.ffmpeg.gopsize = 12
	sc.render.use_file_extension = False
	sc.render.filepath = out
	os.makedirs(os.path.dirname(out), exist_ok=True)
	bpy.ops.render.render(animation=True, scene=sc.name)
	bpy.data.scenes.remove(sc)
	print("VIDEO", out, flush=True)


def counts(sheet):
	new = [p for p in sheet["pieces"] if not p.get("from_mesh")]  # from_mesh: cut out of a mesh the game already has
	return {
		"pieces": len(new),
		"mesh_parts": sum(p["parts"] for p in new),
		"triangles": sum(p["tris"] for p in new),
		"pieces_from_existing_meshes": len(sheet["pieces"]) - len(new),
		"emitters": len(sheet.get("emitters", [])),
		"particles": sum(e["particles"] for e in sheet.get("emitters", [])),
		"beams": len(sheet.get("beams", [])),
	}


def write_sheet(sheet, key):
	os.makedirs(SHEETS, exist_ok=True)
	path = os.path.join(SHEETS, key + ".json")
	out = dict(sheet)
	out["counts"] = counts(sheet)
	used = set()

	def walk(spec):
		used.update(spec.get("mats", []))
		for sub in spec.get("add", []):
			walk(sub)

	for p in sheet["pieces"]:
		walk(p["mesh"])
	used.update(e["mat"] for e in sheet.get("emitters", []))
	glow = {n: c for n, (c, _) in bp.GLOW.items()}
	out["materials"] = {n: {"colour": FX_COLOURS.get(n) or glow.get(n) or bp.PAL.get(n), "neon": n in FX_COLOURS or n in glow} for n in sorted(used)}
	out["frame"] = "portal-local studs: x right, y back (front -y), z up. Roblox = (x, z, -y). Mesh long axis = local +z."
	out["formulas"] = "tools/blender/portals/motion.py: field(), curve(), pose(), particle()"
	with open(path, "w") as f:
		json.dump(out, f, indent="\t")
		f.write("\n")
	print("SHEET", path, out["counts"], flush=True)
	return path


# --- one rendition, start to finish ---
def clear(obs):
	for ob in obs["pieces"] + obs["beams"] + [o for row in obs["sparks"] for o in row]:
		bpy.data.objects.remove(ob)


def picks(files, n):
	return [files[round(i * len(files) / n)] for i in range(n)]


def produce(portal, key, sheet, static, views, frames=96, fps=12, preview=False, dusk=False, states=None, event_at=None, tag="", crop=None, loop=True, write=True, n_strip=8, strip_span=1.0, video_only=False):
	"""Render one rendition: loop frames (hero view), strip, mp4, still, the far shot and the Reduced Motion strip, and
	write its motion sheet. preview: 8 small frames into the scratch folder only. views: {"hero", "far"} -> (eye, look, fov)."""
	sc, cam, col = scene(dusk, samples=8 if preview else 12, size=(640, 360) if preview else (W, H))
	post = static(col)  # may return post(frames, fps, event_at) to key its own lights and mesh swaps
	obs = build(col, sheet)
	bake(sheet, obs, frames, fps, states, event_at)
	if post:
		post(frames, fps, event_at)
	sc.frame_start, sc.frame_end = 1, frames
	if loop:
		print("LOOP ERROR", portal, key, tag, round(loop_error(sheet, None, event_at), 4), counts(sheet), flush=True)
	out = os.path.join(OUT, portal, key)
	aim(cam, *views["hero"])
	if preview:
		files = []
		for i in range(n_strip):
			sc.frame_set(1 + round(i * frames * strip_span / n_strip))
			sc.render.filepath = os.path.join(TMP, "preview", f"{portal}_{key}{tag}_{i}.png")
			bpy.ops.render.render(write_still=True)
			files.append(sc.render.filepath)
		strip(files, os.path.join(TMP, "preview", f"{portal}_{key}{tag}_strip.jpg"), 4, (480, 270), crop)
		aim(cam, *views["far"])
		files = []
		for i in range(4):
			sc.frame_set(1 + i * frames // 4)
			sc.render.filepath = os.path.join(TMP, "preview", f"{portal}_{key}{tag}_far{i}.png")
			bpy.ops.render.render(write_still=True)
			files.append(sc.render.filepath)
		strip(files, os.path.join(TMP, "preview", f"{portal}_{key}{tag}_far.jpg"), 4, (480, 270), FAR_CROP)
		return sheet
	os.makedirs(out, exist_ok=True)
	files = render_frames(sc, f"{portal}_{key}{tag}", frames)
	if video_only:  # a smoother copy of a clip already rendered in full: only the mp4
		video(files, os.path.join(out, f"loop{tag}.mp4" if loop else f"clip{tag}.mp4"), fps, 2 if loop else 1)
		return sheet
	strip(picks(files[: round(len(files) * strip_span)], n_strip), os.path.join(out, f"strip{tag}.jpg"), 4, (480, 270), crop)
	video(files, os.path.join(out, f"loop{tag}.mp4" if loop else f"clip{tag}.mp4"), fps, 2 if loop else 1)
	bpy.context.window.scene = sc
	sc.render.resolution_x, sc.render.resolution_y = 1280, 720
	sc.eevee.taa_render_samples = 24
	render_still(sc, os.path.join(out, f"still{tag}.jpg"), 1 + frames // 3)
	aim(cam, *views["far"])
	render_still(sc, os.path.join(out, f"far{tag}.jpg"), 1 + frames // 3)
	sc.render.resolution_x, sc.render.resolution_y = W, H
	sc.eevee.taa_render_samples = 12
	far = []
	for i in range(4):
		sc.frame_set(1 + i * frames // 4)
		sc.render.filepath = os.path.join(TMP, f"{portal}_{key}{tag}", f"far{i}.png")
		bpy.ops.render.render(write_still=True)
		far.append(sc.render.filepath)
	strip(far, os.path.join(out, f"far_strip{tag}.jpg"), 4, (480, 270), FAR_CROP)
	if write:
		write_sheet(sheet, f"{portal}_{key}")
	if loop:
		# Reduced Motion: the same seconds of the slow sheet, so the strip shows how little moves
		clear(obs)
		slow = motion.reduced(sheet)
		obs = build(col, slow)
		bake(slow, obs, frames, fps, None, event_at)
		aim(cam, *views["hero"])
		red = []
		for i in range(4):
			sc.frame_set(1 + i * frames // 4)
			sc.render.filepath = os.path.join(TMP, f"{portal}_{key}{tag}", f"reduced{i}.png")
			bpy.ops.render.render(write_still=True)
			red.append(sc.render.filepath)
		strip(red, os.path.join(out, f"reduced_strip{tag}.jpg"), 4, (480, 270), crop)
	return sheet


def args():
	a = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	return [x for x in a if not x.startswith("--")], {x[2:] for x in a if x.startswith("--")}


def static_still(portal, name, static, view, dusk=False, event_at=None):
	"""The static look alone: the approved mesh with no moving piece."""
	sc, cam, col = scene(dusk, samples=24, size=(1280, 720))
	post = static(col)
	if post:
		post(1, 12, event_at)
	aim(cam, *view)
	render_still(sc, os.path.join(OUT, portal, f"static_{name}.jpg"), 1)


def sheet_only(sheet, static):
	"""Write a rendition's motion sheet without rendering (the pieces are built to count their triangles)."""
	sc, cam, col = scene()
	static(col)
	build(col, sheet)
	write_sheet(sheet, f"{sheet['portal']}_{sheet['rendition']}")
