"""Review renders of the Sakura Dojo Hub dressing kit (dressing_kit.py). Owner review round: no export, no upload.
Headless: blender -b --factory-startup -P tools/blender/hub/dressing/render_dressing.py -- [pieces] [catalogue] [vignette] [stats] [<Key>...]
  pieces     per piece: hero 3/4, side, scale (5-stud capsule), World 2 hero, a 4-angle turntable sheet
  catalogue  every piece in rows with its label and size, World 1 and World 2
  vignette   a carpet edge dressed with bushes, lanterns, a flower bed and a tree (density), World 1 and World 2
  stats      numbers only: size, tris, colours, Glow parts, Fx locators (also printed by every other mode)
Writes assets/hub_pieces/dressing/<Key>/*.jpg, catalogue_w1.jpg, catalogue_w2.jpg, vignette_w1.jpg, vignette_w2.jpg, stats.json.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hubkit as hk  # noqa: E402
import dressing_kit as kit  # noqa: E402

bp = hk.bp
OUT = os.path.join(hk.ROOT, "assets", "hub_pieces", "dressing")
BUDGET = 9000  # dressing kit triangles, proposed (WORLD_REDESIGN_SPEC 4.5 via the brief)


def stats():
	hk.use_world(1)
	rows, colours, total = {}, set(), 0
	for key, build, _ in kit.KIT:
		m, fx = build()
		lo, hi = hk.bounds(m)
		size = hi - lo
		t = hk.tris(m)
		total += t
		colours |= set(hk.body_colours(m))
		rows[key] = {"Size": [round(size.x, 1), round(size.y, 1), round(size.z, 1)], "Tris": t, "Colours": len(hk.body_colours(m)), "Glow": hk.glow_parts(m), "Fx": [{"Name": n, "At": list(p), "Note": note} for n, p, note in fx]}
		print("PIECE %-16s %5.1f x %5.1f x %5.1f  tris %5d  colours %2d  glow %s  fx %s" % (key, size.x, size.y, size.z, t, len(hk.body_colours(m)), hk.glow_parts(m), [n for n, _, _ in fx]))
	print("TOTAL tris %d of %d (proposed); palette %d colours (<= 64)" % (total, BUDGET, len(colours)))
	os.makedirs(OUT, exist_ok=True)
	with open(os.path.join(OUT, "stats.json"), "w") as f:
		json.dump({"Pieces": rows, "TotalTris": total, "Budget": BUDGET, "Palette": sorted(colours)}, f, indent=1)
	return rows


def fx_standin(name, at, matrix=Matrix.Identity(4)):
	"""The Fx locator (an empty, as exported later) and a stand-in of the effect for the render: a few soft white motes."""
	e = bpy.data.objects.new(name, None)
	e.empty_display_type = "SPHERE"
	e.empty_display_size = 0.6
	e.matrix_world = matrix @ Matrix.Translation(Vector(at))
	bpy.context.scene.collection.objects.link(e)
	mt = bpy.data.materials.get("FxStandin") or bpy.data.materials.new("FxStandin")
	mt.use_nodes = True
	b = next(n for n in mt.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
	b.inputs["Base Color"].default_value = (1, 1, 1, 1)
	b.inputs["Emission Color"].default_value = (1, 1, 1, 1)
	b.inputs["Emission Strength"].default_value = 0.6
	b.inputs["Alpha"].default_value = 0.45
	try:
		mt.surface_render_method = "BLENDED"
	except AttributeError:
		pass
	import random

	rng = random.Random(hash(name) % 1000)
	for k in range(9):
		p = Vector(at) + Vector((rng.uniform(-2, 2), rng.uniform(-1.2, 0.6), rng.uniform(-0.3, 2.2)))
		bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=rng.uniform(0.25, 0.6), location=matrix @ p)
		bpy.context.object.data.materials.append(mt)
		bpy.context.object.name = name + "_standin"


def place(key, matrix=Matrix.Identity(4), with_fx=True):
	m, fx = kit.BUILD[key]()
	m.matrix = matrix
	hk.build(m, bpy.context.scene.collection)
	hk.lamp_lights(m, matrix)
	if with_fx:
		for n, p, _ in fx:
			fx_standin(n, p, matrix)
	return m


def piece_renders(key):
	folder = os.path.join(OUT, key)
	for world in (1, 2):
		sc, cam = hk.scene(world)
		m = place(key)
		lo, hi = hk.bounds(m)
		hero = Vector((0.7, -1.0, 0.42))
		if world == 2:
			cam_eye, look = hk.frame(lo, hi, hero)
			hk.aim(cam, cam_eye, look, 35)
			hk.shoot(os.path.join(folder, key + "_w2_hero.jpg"))
			continue
		eye, look = hk.frame(lo, hi, hero)
		hk.aim(cam, eye, look, 35)
		hk.shoot(os.path.join(folder, key + "_hero.jpg"))
		eye, look = hk.frame(lo, hi, (1.0, 0.0, 0.12))
		hk.aim(cam, eye, look, 35)
		hk.shoot(os.path.join(folder, key + "_side.jpg"))
		sc.render.resolution_x, sc.render.resolution_y = 800, 450
		turn = []
		for k, deg in enumerate((-35, 55, 145, 235)):
			a = math.radians(deg)
			eye, look = hk.frame(lo, hi, (math.sin(a), -math.cos(a), 0.45))
			hk.aim(cam, eye, look, 35)
			p = os.path.join(hk.ROOT, "build", "hub_pieces", "turn_%s_%d.jpg" % (key, k))
			hk.shoot(p)
			turn.append(p)
		hk.tile(turn, os.path.join(folder, key + "_turntable.jpg"))
		sc.render.resolution_x, sc.render.resolution_y = 1600, 900
		cx = hi.x + 2.0
		hk.capsule((cx, (lo.y + hi.y) / 2, 0))
		lo2 = Vector((min(lo.x, cx - 1), lo.y, 0))
		hi2 = Vector((cx + 1, hi.y, max(hi.z, 5)))
		eye, look = hk.frame(lo2, hi2, (0.35, -1.0, 0.3))
		hk.aim(cam, eye, look, 35)
		hk.label("5-stud player", (cx, lo.y - 1.5, 0.05), size=0.5 if hi.z < 8 else 0.9, rot=(math.radians(40), 0, 0))
		hk.shoot(os.path.join(folder, key + "_scale.jpg"))


ROWS = [  # back to front: tall pieces behind, small ones in front
	["SakuraTreeA", "SakuraTreeB", "SakuraTreeC", "RidgeTorii", "WaterfallStrip", "CrestBanner", "LampPost"],
	["StoneLanternA", "StoneLanternB", "KomainuL", "KomainuR", "CrystalClusterL", "CrystalClusterI", "RailingSegment", "RailingPost", "LilyPool"],
	["SakuraBushA", "SakuraBushB", "SakuraBushC", "SakuraBushFar", "FlowerBed", "RockSetA", "RockSetB", "RockSetC"],
]


def catalogue(world):
	"""Every piece at one common scale (orthographic), in three rows, each with its name and size (studs) in front."""
	sc, cam = hk.scene(world, size=(1600, 900))
	el = math.radians(28)
	labels = dict((k, lbl) for k, _, lbl in kit.KIT)
	built = {k: kit.BUILD[k]() for r in ROWS for k in r}
	size = {k: hk.bounds(m)[1] - hk.bounds(m)[0] for k, (m, _) in built.items()}
	gap = 3.5
	widths = [sum(size[k].x for k in r) + gap * (len(r) - 1) for r in ROWS]
	W = max(widths)
	y, pts = 0.0, []
	ink, ink2 = ("#3A2630", "#8A5A64") if world == 1 else ("#F6ECF6", "#CDBEDD")
	for i, r in enumerate(ROWS):
		depth = max(size[k].y for k in r)
		if i:  # far enough in front that the row behind shows over this row's tallest piece and labels
			tall = max(size[k].z for k in r)
			y -= (tall * math.cos(el) + 4.5) / math.sin(el) * 0.62 + depth / 2
		x = -W / 2 + (W - widths[i]) / 2
		for key in r:
			m, fx = built[key]
			lo, hi = hk.bounds(m)
			mat = Matrix.Translation(Vector((x - lo.x, y - (lo.y + hi.y) / 2, 0)))
			m.matrix = mat
			hk.build(m, sc.collection)
			hk.lamp_lights(m, mat, 25 if world == 1 else 60)
			for n, p, _ in fx:
				fx_standin(n, p, mat)
			pts += [mat @ v for v in m.v]
			cx, fy = x + size[key].x / 2, y - depth / 2 - 2.5
			hk.label(labels[key], (cx, fy, 1.9), size=1.1, rot=(math.radians(90) - el, 0, 0), colour=ink)
			hk.label("%.0f x %.0f x %.0f" % tuple(size[key]), (cx, fy, 0.7), size=0.85, rot=(math.radians(90) - el, 0, 0), colour=ink2)
			pts += [Vector((cx - 4, fy, 0)), Vector((cx + 4, fy, 0))]
			x += size[key].x + gap
		y -= depth / 2
	view = Vector((0, -math.cos(el), math.sin(el)))
	c = sum(pts, Vector()) / len(pts)
	hk.aim(cam, c + view * 600, c, ortho=1)
	bpy.context.view_layer.update()
	R = cam.matrix_world.to_3x3()
	right, up = R @ Vector((1, 0, 0)), R @ Vector((0, 1, 0))
	us = [(p - c).dot(right) for p in pts]
	vs = [(p - c).dot(up) for p in pts]
	cu, cv = (max(us) + min(us)) / 2, (max(vs) + min(vs)) / 2
	cam.data.ortho_scale = max((max(us) - min(us)) * 1.08 * 9 / 16, (max(vs) - min(vs)) * 1.2)  # sensor fit is vertical
	cv -= cam.data.ortho_scale * 0.05  # room for the title under the rows
	title = "Sakura Dojo Hub dressing kit, %s. Common scale; sizes in studs, width x depth x height" % ("World 1" if world == 1 else "World 2 Rift Shrine")
	bottom = c + right * cu + up * (cv - cam.data.ortho_scale / 2 * 0.9) + view * 50
	cam.location = c + view * 600 + right * cu + up * cv
	hk.label(title, bottom, size=cam.data.ortho_scale / 40, rot=cam.rotation_euler, colour=ink)
	hk.shoot(os.path.join(OUT, "catalogue_w%d.jpg" % world))


def vignette(world):
	sc, cam = hk.scene(world)
	ctx = hk.M("Ctx_Plaza")
	bp.PAL["ctx_pave"] = "#E6CFC4"
	bp.PAL["ctx_pave2"] = "#D8BDB2"
	for i in range(-6, 7):  # paving
		for j in range(-3, 6):
			ctx.box((5.9, 5.9, 0.1), (i * 6, j * 6, 0.05), "ctx_pave" if (i + j) % 2 else "ctx_pave2")
	ctx.build(sc.collection)
	cp = hk.M("Ctx_Carpet")
	# the carpet runs along x (toward the gate on +x), 14 wide, its near edge at y -7
	cp.box((80, 14, 0.14), (0, -14, 0.07), "h_red")
	for s in (-1, 1):
		cp.box((80, 0.5, 0.16), (0, -14 + s * 6.1, 0.08), "h_gold")
	for x in (-24, -8, 8, 24):  # crests lie flat on the carpet
		cp.local = Matrix.Translation((0, -14, 0.17)) @ Matrix.Rotation(math.pi / 2, 4, "X")
		hk.sakura_crest(cp, (x, 0), 2.2, 0.0, petal="h_pink3", centre="h_gold", depth=0.06)
	cp.local = Matrix.Identity(4)
	cp.build(sc.collection)

	def put(key, x, y, rot=0.0):
		place(key, Matrix.Translation(Vector((x, y, 0.1))) @ Matrix.Rotation(rot, 4, "Z"), with_fx=False)

	for x in (-24, -8, 8, 24):  # lanterns every 16 along the carpet's edge, a bush at each foot
		put("StoneLanternA", x, -4.8)
		put("SakuraBushA", x + 2.4, -4.2, x)
	put("SakuraTreeA", 2, 15, 0.4)
	put("SakuraTreeB", -24, 19, 1.0)
	put("FlowerBed", -15, 1.5)
	put("FlowerBed", 16, 1.2, 0.1)
	put("RockSetB", -6, 6.0, 0.8)
	put("RockSetA", 26, 11, 2.2)
	put("LampPost", -31, -3.0)
	put("CrestBanner", 31, -4.0)
	bushes = [  # the owner's "a lot more small bushes of sakura": clusters of two to four
		("SakuraBushB", -3, -2.0, 0.2), ("SakuraBushA", 0.5, -1.2, 1.0), ("SakuraBushC", 4.5, 2.2, 0.6),
		("SakuraBushA", -20, 7.0, 0.3), ("SakuraBushC", -16.5, 8.5, 2.9), ("SakuraBushA", -12.5, 7.0, 1.3),
		("SakuraBushB", -27.5, 3.0, 1.2), ("SakuraBushA", -29.5, 6.5, 0.1),
		("SakuraBushB", 12.5, 8.5, 2.0), ("SakuraBushA", 15.5, 7.0, 0.5), ("SakuraBushC", 21, 6.0, 0.4),
		("SakuraBushA", 28.5, 2.5, 1.6), ("SakuraBushB", 29.5, 6.0, 0.7),
		("SakuraBushA", -2.5, 11.0, 2.5), ("SakuraBushB", 6.5, 10.5, 1.4), ("SakuraBushA", -1, 17.5, 0.9),
		("SakuraBushC", -21, 14.5, 0.4), ("SakuraBushA", -9.5, 13.5, 1.9), ("SakuraBushB", 11.5, -2.4, 1.0),
		("SakuraBushA", -20, -2.4, 0.3), ("SakuraBushB", 20.5, -2.0, 2.2), ("SakuraBushA", 18, 15.0, 0.8),
	]
	for k, x, y, rot in bushes:
		put(k, x, y, rot)
	hk.capsule((0, -12, 0.15))
	hk.aim(cam, (-12, -42, 16), (1, 5, 3.5), 45)
	hk.shoot(os.path.join(OUT, "vignette_w%d.jpg" % world))


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	os.makedirs(os.path.join(hk.ROOT, "build", "hub_pieces"), exist_ok=True)
	stats()
	keys = [a for a in argv if a in kit.BUILD]
	if "pieces" in argv or keys:
		for key in keys or list(kit.BUILD):
			piece_renders(key)
	if "catalogue" in argv:
		for w in (1, 2):
			catalogue(w)
	if "vignette" in argv:
		for w in (1, 2):
			vignette(w)


if __name__ == "__main__":
	main()
