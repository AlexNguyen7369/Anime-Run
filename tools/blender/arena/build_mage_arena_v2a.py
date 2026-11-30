# The Elf Mage's colosseum remodel, rendition A (see build_mage_arena_v2.py for the build, the rules it keeps and the usage).
#   blender -b --factory-startup -P tools/blender/arena/build_mage_arena_v2a.py -- [--fast] [--save] [shot name part ...]
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_mage_arena_v2 as core  # noqa: E402

if __name__ == "__main__":
	print("RENDITION A:", core.RENDITIONS["A"]["title"])
	core.main("A")
