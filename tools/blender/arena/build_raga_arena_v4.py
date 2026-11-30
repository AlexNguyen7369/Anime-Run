# Big Raga's sky arena, Blender remodel, pass 3 (goal blender-redo, deliverable br-arena-raga; after the second blind review: "show").
# Drafts and renders only. Built on pass 2 (build_raga_arena_v3.py, unchanged) with three small edits:
#   1 B's Phase 2 is cooled further (grade and air), so no magenta band is left at the horizon: darkish, no red tint;
#   2 the inner kerb's key band and studs are a matt, pale gold close to the marble's tone, not bright metal at lane 1's edge;
#   3 A's cloud sea gets its blue back (deeper sheet, bluer puff sides).
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v4a.py -- [--fast] [--save] [shot name part ...]
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v4b.py -- ...
# Renders: assets/arena_draft/redo_raga/RagaArenaV4<A|B>_<shot>.jpg (quality 88).
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_raga_arena_v3 as v3  # noqa: E402

c, G = v3.c, v3.G
RENDITIONS = {
	"A": dict(v3.RENDITIONS["A"], title="Olympus noon, pass 3", prefix="RagaArenaV4A", sea=("#FFFFFF", "#8FB2EC"), deep="#5F90DC", far="#B4D2F6"),
	"B": dict(v3.RENDITIONS["B"], title="Last light, pass 3", prefix="RagaArenaV4B", p2=((0.13, 0.22, 0.9), 0.5, (0.6, 0.62, 1.0), 0.0), p2_air=(0.3, 0.34, 0.8, 1)),
}
c.RENDITIONS.update(RENDITIONS)
c.PAL["kerbGold"] = "#D9C596"  # matt, about a tenth darker than the kerb's marble

_relief = v3.kerb_relief


def kerb_relief():
	p = _relief()
	p.mats = ["kerbGold" if m in ("gold", "gold2") else m for m in p.mats]
	return p


v3.kerb_relief = kerb_relief
_phase = c.set_phase


def set_phase(scene, boss, phase, below=0.0):
	_phase(scene, boss, phase, below)
	if phase != 1 and "p2_air" in G and "air" in G:
		vs = next(n for n in G["air"].data.materials[0].node_tree.nodes if n.type == "VOLUME_SCATTER")
		vs.inputs["Color"].default_value = G["p2_air"]


c.set_phase = set_phase


def main(rend):
	c.main(rend, v3.extend)
