# Builds The Elf Mage's approved model (tools/blender/build_boss_mage.py build() and its "hover" pose, both unchanged) and saves
# it, textures packed, to build/arena/boss_mage_for_arena.blend for the arena drafts (build_mage_arena_v2*.py). Writes nothing
# else. The 6-part build is used because build_boss_mage.pose() poses that one; it looks the same as the jointed model at rest.
#   blender -b --factory-startup -P tools/blender/arena/build_mage_arena_v2_model.py
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import build_boss_mage as bm  # noqa: E402

root, objs, tris = bm.build()
rest = {n: o.matrix_world.copy() for n, o in objs.items()}
bm.pose(objs, rest, "hover")
for img in bpy.data.images:
	if img.source == "FILE" and not img.packed_file:
		img.pack()
out = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(HERE))), "build", "arena")
os.makedirs(out, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "boss_mage_for_arena.blend"))
print("MAGE MODEL", sum(tris.values()), "tris;", {n: o.type for n, o in objs.items()})
