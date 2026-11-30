# Builds the approved Big Raga model (tools/blender/build_boss_event.py boss_raga(), unchanged) and saves it, atlas packed,
# to build/arena/boss_raga_for_arena.blend for the sky arena drafts (build_raga_arena_v2*.py). Run once before them:
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v2_model.py
# Writes nothing else: the model builder's atlas output is redirected to build/arena/, so no tracked asset is rewritten.
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import build_avatar  # noqa: E402
import build_boss_event as be  # noqa: E402  (its main() only runs as a script)

out = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(HERE))), "build", "arena")
os.makedirs(out, exist_ok=True)
be.OUT = os.path.join(out, "model_tmp")  # where Model.atlas() saves its strip
build_avatar.reset()
root, tris = be.boss_raga().finish()
for img in bpy.data.images:
	if img.source == "FILE" and not img.packed_file:
		img.pack()
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "boss_raga_for_arena.blend"))
print("RAGA MODEL", sum(tris.values()), "tris in", len(tris), "parts")
