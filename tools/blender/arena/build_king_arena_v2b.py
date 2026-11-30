# The Golden King's arena remodel, rendition B (see build_king_arena_v2.py for the shared build, the rules it keeps and the usage).
#   blender -b --factory-startup -P tools/blender/arena/build_king_arena_v2b.py -- [--fast] [--extra] [--save] [shot name part ...]
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_king_arena_v2 as core  # noqa: E402

if __name__ == "__main__":
	print("RENDITION B:", core.RENDITIONS["B"]["title"])
	core.main("B")
