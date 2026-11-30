# Today's colosseum for a side-by-side with the remodel drafts: the approved shell of tools/blender/arena/build_colosseum.py with the
# in-game wall at 164, walkway and stands, exactly as tools/blender/arena/build_vault.py builds its "plain shell" (both unchanged, only
# imported). Her stand-in is that draft's block figure at 8 x a character. Shots use the game's event camera (yaw 75, pitch 14, 40 out,
# eye 6, FOV 100) at that draft's own hero spot. Writes Today_01_event_cam.jpg, Today_wide.jpg, Today_plan.jpg to
# assets/arena_draft/redo_mage/ and nothing else.
#   blender -b --factory-startup -P tools/blender/arena/build_mage_arena_v3_today.py
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_vault as bv  # noqa: E402  (sets the shell's wall to the in-game 164)

bc = bv.bc
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "assets", "arena_draft", "redo_mage"))


def main():
	os.makedirs(OUT, exist_ok=True)
	bpy.context.preferences.filepaths.save_version = 0
	scene, cam = bv.build(plain=True)
	bc.set_boss([o for o, _ in bc.PLACED if o.name.startswith("MageStandIn")], 8)
	th, y, pt = bc.TH0, math.radians(75), math.radians(14)
	run = bc.pol(bc.lane_r(4), th, 0)
	d = (bc.tangent(th) * math.cos(y) - bc.pol(1, th, 0) * math.sin(y)).normalized()
	eye = run - d * 40 * math.cos(pt)
	eye.z = 6.0
	look = eye + d * 100 * math.cos(pt) + Vector((0, 0, 100 * math.sin(pt)))
	scene.render.resolution_x, scene.render.resolution_y = 1280, 720
	scene.render.image_settings.file_format = "JPEG"
	scene.render.image_settings.quality = 88
	cam.data.sensor_fit = "VERTICAL"
	for name, e, l, fov, ortho in (
		("Today_01_event_cam", eye, look, 100, 0),
		("Today_wide", bc.pol(144, th + math.radians(18), 66), Vector((0, 0, 20)) - bc.pol(34, th, 0), 78, 0),
		("Today_plan", Vector((0, 0, 600)), None, 0, 2 * (bc.R_WALL + 18)),
	):
		bv.hide_dome(bool(ortho))
		cam.data.type = "ORTHO" if ortho else "PERSP"
		if ortho:
			cam.data.sensor_fit = "AUTO"
			cam.data.ortho_scale = ortho * 1280 / 720
			cam.location, cam.rotation_euler = e, (0, 0, 0)
		else:
			cam.location = e
			cam.rotation_euler = (Vector(l) - Vector(e)).to_track_quat("-Z", "Y").to_euler()
			cam.data.angle_y = math.radians(fov)
		scene.render.filepath = os.path.join(OUT, name + ".jpg")
		bpy.ops.render.render(write_still=True)
		print("SHOT", scene.render.filepath)


if __name__ == "__main__":
	main()
