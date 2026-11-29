# The Golden King's arena remodel, pass 3, rendition A3 (see build_king_arena_v4.py for the build, the rules it keeps and the usage).
#   blender -b --factory-startup -P tools/blender/arena/build_king_arena_v4a3.py -- [--fast] [--save] [shot name part ...]
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_king_arena_v4 as core  # noqa: E402

if __name__ == "__main__":
	print("RENDITION A3:", core.RENDITIONS["A3"]["title"])
	core.main("A3")
