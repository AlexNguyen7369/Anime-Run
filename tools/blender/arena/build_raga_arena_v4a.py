# Big Raga's sky arena remodel, pass 3, rendition A (see build_raga_arena_v4.py for the build, the rules it keeps and the usage).
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v4a.py -- [--fast] [--save] [shot name part ...]
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_raga_arena_v4 as v4  # noqa: E402

if __name__ == "__main__":
	print("RENDITION A:", v4.RENDITIONS["A"]["title"])
	v4.main("A")
