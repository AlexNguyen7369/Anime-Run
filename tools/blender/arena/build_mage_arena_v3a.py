# The Elf Mage's colosseum remodel, pass 2, rendition A (see build_mage_arena_v3.py for the build and the usage).
#   blender -b --factory-startup -P tools/blender/arena/build_mage_arena_v3a.py -- [--fast] [shot name part ...]
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_mage_arena_v3 as core  # noqa: E402

if __name__ == "__main__":
	print("RENDITION A:", core.RENDITIONS["A"]["title"])
	core.main("A")
