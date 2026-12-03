# Sakura Dojo Hub: plateau FLOOR review renders (design doc 4.43 "Sakura Dojo Hub" item 7 "Floor"; WORLD_REDESIGN_SPEC 4.5;
# every size here is proposed). Owner review only: no export, no upload.
#
# Builds a patch of the plateau round the spawn (concentric tile paving to r 96, the spawn terrace stand-in, the carpet
# stand-in, the stone bands: spawn ring, inner ring, carpet edges, a rim arc), writes the textures and renders:
#   floor_closeup_w1  player height (5-stud capsule) on the paving, joints and the inner-ring band
#   floor_mid_w1      mid shot by the spawn ring and its band
#   floor_top_w1      top-down patch (orthographic, 40 x 22.5 studs) across the spawn band and a carpet edge
#   floor_closeup_w2  World 2 dusk variant, same view as the W1 close-up
#   floor_textures    the four PNGs side by side
#   floor_terrace_w1/w2  the paved spawn terrace (floor_kit.terrace_faces, exported as HubTerrace) at player height
# Headless, from the repo root:
#   blender -b --factory-startup -P tools/blender/hub/floor/build_floor.py -- [--force-textures] [shots...]
import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(REPO, "tools", "blender", "plaza"))
sys.dont_write_bytecode = True
import build_plaza as bp  # noqa: E402
import floor_kit as fk  # noqa: E402

OUT = fk.OUT
TOP = 1.0
F = (0.0, 1.0)  # demo frame: Blender +Y is "ahead" (the carpet runs this way)


def build(world, terrace=False):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bp._mats.clear()
	fk._MATS.clear()
	bp.PAL.update(stone3="#CDB3AA", stone2="#B89A92", carpet="#B5142F", gold="#F2B53A", capsule="#3A6FD8", lst="#D2C0A8")
	if world == 2:
		bp.PAL.update(stone3="#B3A2B8", stone2="#9C8CA6", lst="#B9AABF")
	scene = bpy.context.scene
	cam = bp.setup_world(scene)
	sun = scene.objects["Sun"]
	sun.rotation_euler = (math.radians(58), 0, math.radians(-40))
	if world == 2:
		scene.world.node_tree.nodes  # dusk: cooler sky, lower warm sun (as draft_sakura_hub._w2_sky)
		bg = next(n for n in scene.world.node_tree.nodes if n.type == "BACKGROUND")
		bg.inputs["Strength"].default_value = 0.55
		sun.data.energy, sun.data.color = 2.6, bp.rgb("#FFB08A")[:3]
		sun.rotation_euler = (math.radians(72), 0, math.radians(120))
	scene.render.resolution_x, scene.render.resolution_y = 1600, 900
	scene.eevee.taa_render_samples = 32
	col = bpy.data.collections.new("Floor")
	scene.collection.children.link(col)

	# paving: 2-degree wedges in 8-stud rings out to r 96 (the draft plateau's floor is built the same way)
	fl = bp.M("Floor_Paving")
	for k in range(180):
		a0, a1 = math.radians(k * 2), math.radians(k * 2 + 2)
		for i in range(12):
			r0, r1 = i * 8.0, i * 8.0 + 8.0
			fl.face([(r0 * math.cos(a0), r0 * math.sin(a0), TOP), (r1 * math.cos(a0), r1 * math.sin(a0), TOP),
				(r1 * math.cos(a1), r1 * math.sin(a1), TOP), (r0 * math.cos(a1), r0 * math.sin(a1), TOP)], "stone3")
	ob = fl.build(col)
	fk.texture_floor(ob, world)

	# spawn terrace stand-in (r 26 / 20 / 14 steps as the draft), carpet stand-in with gold trims
	sp = bp.M("Ctx_Spawn")
	for r, top in ((26, TOP + 0.8), (20, TOP + 1.6), (14, TOP + 2.4)):
		sp.cyl(r, top - TOP + 0.2, (0, 0, TOP - 0.2), "stone3" if r != 20 else "stone2", n=40)
	sp.build(col)
	if terrace:  # the paved terrace over the stand-in steps, and the kept spawn disc with its neon rim (Showpiece)
		bp.GLOW.update(neonb=("#39C8FF" if world == 1 else "#3CE6FF", 2.0))
		bp.PAL.update(pave2="#EBDBD2" if world == 1 else "#D6C8D6")
		fk.build_terrace(col, world)
		dk = bp.M("Ctx_SpawnDisc")
		dk.cyl(fk.TERRACE_DISC_R, 0.15, (0, 0, 3.4), "pave2", n=48)
		bp.ring_band(dk, 9.0, 9.5, 3.4, 3.6, "neonb", n=48)
		dk.build(col)
	cp = bp.M("Ctx_Carpet")
	cp.box((14, 67, 0.12), (0, (27 + 94) / 2, TOP + 0.06), "carpet")
	for s in (-1, 1):
		cp.box((0.8, 67, 0.14), (s * 6.6, (27 + 94) / 2, TOP + 0.07), "gold")
	cp.build(col)

	# bands
	def on_carpet(x, y, pad=9.2, t0=20.0):
		return y > t0 and abs(x) < pad

	counts = {}
	for name, r, n, skip in (("Spawn", 27.0, 36, lambda x, y: on_carpet(x, y, 8.0)), ("Inner", 64.0, 56, on_carpet)):
		st = fk.Strip(f"Floor_Band_{name}")
		st.ring((0, 0), r, n, TOP, skip=skip)
		counts[name] = fk.tris(st.build(col, world))
	st = fk.Strip("Floor_Band_Carpet")
	for s in (-1, 1):
		st.path([(s * 8.0, 27.0), (s * 8.0, 94.0)], TOP)
	counts["Carpet"] = fk.tris(st.build(col, world))
	st = fk.Strip("Floor_Band_Rim")
	st.path([(94.8 * math.cos(math.radians(a)), 94.8 * math.sin(math.radians(a))) for a in range(-150, -29, 4)], TOP)
	counts["Rim arc"] = fk.tris(st.build(col, world))

	# a 5-stud player capsule and two stone lanterns for scale
	pl = bp.M("Ctx_Player")
	pl.cyl(0.9, 3.2, (0, 0, TOP + 0.9), "capsule", n=16)
	pl.cyl(0.9, 0.9, (0, 0, TOP + 4.1), "capsule", n=16, r2=0.25)
	pl.cyl(0.25, 0.9, (0, 0, TOP), "capsule", n=16, r2=0.9)
	pl.matrix = bp.Matrix.Translation((6.0, -23.0, 0.85) if terrace else (17.0, 45.0, 0))
	pl.build(col)
	for x, y in ((-13.5, 36.0), (13.5, 36.0)):
		ln = bp.M(f"Ctx_Lantern{x}", bp.Matrix.Translation((x, y, TOP)))
		ln.box((1.6, 1.6, 0.6), (0, 0, 0.3), "lst")
		ln.box((0.8, 0.8, 2.6), (0, 0, 1.9), "lst")
		ln.box((1.8, 1.8, 1.6), (0, 0, 4.0), "lst")
		ln.box((2.6, 2.6, 0.4), (0, 0, 5.0), "stone2")
		ln.build(col)
	return scene, cam, counts


def shoot(cam, name, eye, look, fov=60, ortho=None):
	from mathutils import Vector

	e, l = Vector(eye), Vector(look)
	cam.location = e
	cam.rotation_euler = (l - e).to_track_quat("-Z", "Y").to_euler()
	if ortho:
		cam.data.type = "ORTHO"
		cam.data.ortho_scale = ortho
	else:
		cam.data.type = "PERSP"
		cam.data.angle_y = math.radians(fov)
	cam.data.clip_start = 0.1
	bpy.context.scene.render.filepath = os.path.join(OUT, name + ".jpg")
	bpy.ops.render.render(write_still=True)
	print("SHOT", name, flush=True)


CLOSE = ((26.0, 30.0, TOP + 4.6), (12.0, 54.0, TOP + 0.5))  # eye at a 5-stud player's head height, looking ahead-left


def texture_sheet():
	"""The four PNGs side by side (World 1 left, World 2 right; band above its tile), 1600 x 900."""
	import numpy as np

	W, H = 1600, 900
	sheet = np.full((H, W, 4), 0.93, dtype=np.float32)
	sheet[..., 3] = 1

	def load(p):
		im = bpy.data.images.load(p)
		a = np.empty(im.size[0] * im.size[1] * 4, dtype=np.float32)
		im.pixels.foreach_get(a)
		a = a.reshape(im.size[1], im.size[0], 4)
		bpy.data.images.remove(im)
		return a

	for i, w in enumerate((1, 2)):
		t = load(fk.tex_path("tile", w))[::2, ::2]  # 512 px
		b = load(fk.tex_path("band", w))[::2, ::2]  # 512 x 128
		x0 = 160 + i * 720
		sheet[H - 40 - 128 : H - 40, x0 : x0 + 512] = b
		sheet[H - 40 - 128 - 40 - 512 : H - 40 - 128 - 40, x0 : x0 + 512] = t
	im = bpy.data.images.new("sheet", W, H, alpha=False)
	im.pixels.foreach_set(sheet.ravel())  # both in Blender order (bottom row first)
	im.filepath_raw = os.path.join(OUT, "floor_textures.jpg")
	im.file_format = "JPEG"
	im.save()


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	shots = [a for a in argv if not a.startswith("--")] or ["closeup", "mid", "top", "w2", "sheet", "terrace"]
	fk.make_textures(force="--force-textures" in argv)
	if "sheet" in shots:
		texture_sheet()
	if any(s in shots for s in ("closeup", "mid", "top")):
		scene, cam, counts = build(1)
		print("BAND_TRIS", counts, "total", sum(counts.values()), flush=True)
		if "closeup" in shots:
			shoot(cam, "floor_closeup_w1", *CLOSE)
		if "mid" in shots:
			shoot(cam, "floor_mid_w1", (30.0, 8.0, TOP + 18.0), (2.0, 30.0, TOP), fov=55)
		if "top" in shots:
			shoot(cam, "floor_top_w1", (12.0, 32.0, TOP + 60.0), (12.0, 32.0, TOP), ortho=40.0)
	for w in (1, 2):
		if f"terrace{w}" in shots or "terrace" in shots:
			scene, cam, counts = build(w, terrace=True)
			shoot(cam, f"floor_terrace_w{w}", (14.0, -36.0, TOP + 4.6), (0.0, -10.0, 2.4), fov=60)
	if "w2" in shots:
		scene, cam, counts = build(2)
		shoot(cam, "floor_closeup_w2", *CLOSE)


if __name__ == "__main__":
	main()
