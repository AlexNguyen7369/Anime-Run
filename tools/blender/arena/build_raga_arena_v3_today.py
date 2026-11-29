# Today's sky arena, for a side-by-side with the remodel drafts: the approved draft tools/blender/arena/build_arena.py
# (unchanged, imported; its main() is not run) set to the numbers the game uses now (src/shared/BossArenaConfig.luau: ring 550,
# boss 0.75 x, dais top 50 under the deck) and seen through today's event camera (yaw 75, pitch 26, 40 back, eye 6, FOV 100).
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v2_model.py      (once: the approved boss model)
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v3_today.py
# Writes assets/arena_draft/redo_raga/Today_<shot>.jpg (quality 88) and nothing else. The game builds this draft from
# primitives with fewer arch and column pieces and its own cloud slabs; the look is the same.
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_arena as a  # noqa: E402
import build_raga_arena_v2 as c  # noqa: E402  (the event camera's maths and the hero spot)

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "arena_draft", "redo_raga")
BUILD = os.path.join(ROOT, "build", "arena")
a.R_IN, a.R_OUT = 550.0, 630.0
Z = a.Z


def main():
	a.build_avatar.reset()
	scene = bpy.context.scene
	coll = scene.collection
	a.track().build(coll)
	d = a.dais().build(coll)
	d.matrix_world = Matrix.Translation((0, 0, -50))
	arch = [math.radians(a.ARCH_START + a.SECTOR * k) for k in range(360 // a.SECTOR)]
	a.clones(a.colonnade_bay(), coll, [x + math.radians(s) for x in arch for s in (20, 40)])
	a.clones(a.track_arch(), coll, arch)
	a.soften(a.clouds().build(coll))
	with bpy.data.libraries.load(c.BOSS_BLEND) as (src, dst):
		dst.objects = list(src.objects)
	for o in dst.objects:
		coll.objects.link(o)
	root = next(o for o in dst.objects if o.parent is None and o.type == "EMPTY")
	root.matrix_world = Matrix.Translation((0, 0, Z - 50)) @ Matrix.Rotation(c.FRONT_A + math.pi / 2, 4, "Z") @ Matrix.Scale(c.UNIT, 4)
	th = c.TH0
	for k in range(3):  # the team: plain stand-ins at a runner's height
		m = a.M("RunnerStandIn")
		m.box((2.0, 1.2, a.RUNNER_H), (0, 0, a.RUNNER_H / 2), "label")
		ob = m.build(coll)
		ang = th - 8 * k / c.lane_r(4)
		ob.matrix_world = Matrix.Translation(c.pol(c.lane_r(4), ang, Z)) @ Matrix.Rotation(ang, 4, "Z")
	cam = a.setup_world(scene)
	scene.render.resolution_x, scene.render.resolution_y = 1280, 720
	scene.cycles.samples = 32
	scene.render.image_settings.color_mode = "RGB"
	conv = bpy.data.scenes.new("Convert")
	conv.view_settings.view_transform = "Standard"
	conv.render.image_settings.file_format, conv.render.image_settings.quality = "JPEG", 88
	up = Vector((0, 0, Z))
	eye, look, fov = c.event_pose(4, th)
	shots = [("01_event_cam", eye + up, look + up, fov, None), ("02_wide", c.pol(2150, th - math.radians(10), Z + 1250), Vector((0, 0, Z + 40)), 46, None), ("03_plan", Vector((0, 0, Z + 3000)), None, 0, 2360.0)]
	os.makedirs(OUT, exist_ok=True)
	os.makedirs(BUILD, exist_ok=True)
	for name, e, l, f, ortho in shots:
		cam.data.type = "ORTHO" if ortho else "PERSP"
		if ortho:
			cam.data.ortho_scale = ortho
			cam.location, cam.rotation_euler = e, (0, 0, 0)
		else:
			a.aim(cam, e, l, f)
		png = os.path.join(BUILD, f"Today_{name}.png")
		scene.render.filepath = png
		bpy.ops.render.render(write_still=True)
		img = bpy.data.images.load(png)
		img.save_render(os.path.join(OUT, f"Today_{name}.jpg"), scene=conv)
		bpy.data.images.remove(img)
		os.remove(png)
		print("SHOT", name)


if __name__ == "__main__":
	main()
