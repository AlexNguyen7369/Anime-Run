# Big Raga's sky arena remodel, pass 2, rendition B (see build_raga_arena_v3.py for the build, the rules it keeps and the usage).
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v3b.py -- [--fast] [--save] [shot name part ...]
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_raga_arena_v3 as v3  # noqa: E402

if __name__ == "__main__":
	print("RENDITION B:", v3.RENDITIONS["B"]["title"])
	v3.main("B")
