# Builds the approved Golden King model (tools/blender/build_boss_king.py build(), unchanged) and saves it, textures packed,
# to build/arena/boss_king_for_arena.blend for the arena drafts (build_king_arena_v3*.py). Writes nothing else.
#   blender -b --factory-startup -P tools/blender/arena/king_model_for_arena.py
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import build_boss_king as bk  # noqa: E402

root, objs, tris = bk.build()
for img in bpy.data.images:
	if img.source == "FILE" and not img.packed_file:
		img.pack()
out = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(HERE))), "build", "arena")
os.makedirs(out, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "boss_king_for_arena.blend"))
print("KING MODEL", sum(tris.values()), "tris;", {n: o.type for n, o in objs.items()})
