"""Sakura Dojo Hub remodel draft 3 (owner 2026-12-02): the few dressing pieces the draft's garden uses that the approved kit
(tools/blender/hub/dressing/dressing_kit.py, uploaded 2026-11-30) has no mesh for. Everything else in the draft's dressing reuses
an uploaded kit key (tools/blender/plaza/remodel_sakura_hub.py --export maps its procedural extras onto kit keys).

  HubBench    a stone-legged plank bench with a back rest, about 5 x 1.9 x 2.4 (the draft's X_Bench; it faces -y, local)
  PondBridge  the red arched bridge over the koi pond, 5 wide and 22 long along local y (the draft's W_Bridge; visual only,
              the walkable deck is HubRemodel.Pond.Bridge, built from Parts)
  KoiFish     one koi, about 1.3 long, orange with white patches (the draft's koi blobs), floating at the water line
  LilyPad     a notched lily pad about 1.8 across with a small pink water lily (the draft's pads)

Pieces are build_plaza.M in the kit's frame (1 unit = 1 stud, x right, -y front, z up, foot at z 0), exported like the kit:
tools/blender/plaza/piece_export.run through tools/blender/hub/dressing/hub_export.py into build/hub/pieces/dressing3_w1/,
assets/hub_pieces/dressing3/export_manifest_w1.json; World 2 uses the same meshes and body colours (no Glow parts), so its
manifest points at the World 1 GLBs, as the dressing kit's does. This script does not upload; uploads and ledger rows are a separate step (tools/blender/hub/hub_pieces.json).

Headless: blender -b --factory-startup -P tools/blender/hub/dressing3/export_dressing3.py -- [--check]
"""

import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "dressing"))
sys.dont_write_bytecode = True

from mathutils import Vector  # noqa: E402

import hub_export as hx  # noqa: E402
import hubkit as hk  # noqa: E402

import build_plaza as bp  # noqa: E402  (on the path through hubkit)

EXTRA = {"h_koi": "#F2782A", "h_koi2": "#D85A1E"}  # koi orange (body colours, both worlds)


def use_world(n):
	hk.use_world(n)
	bp.PAL.update(EXTRA)
	bp._mats.clear()


def bench():
	m = hk.M("HubBench")
	for sx in (-1.9, 1.9):
		m.box((0.7, 1.3, 1.1), (sx, 0, 0.55), "h_stone2")
	m.box((5.0, 1.6, 0.3), (0, 0, 1.25), "h_wood")
	m.box((5.0, 0.25, 0.9), (0, 0.75, 1.9), "h_wood2")
	for sx in (-2.2, 2.2):
		m.box((0.3, 0.3, 1.0), (sx, 0.75, 1.5), "h_wood2")
	return m


def bridge(L=22.0):
	"""The draft's arched bridge (remodel_sakura_hub.build_pond), along local y: deck rising 2.2 at the middle."""
	m = hk.M("PondBridge")
	segs = 12
	for k in range(segs):
		s0, s1 = -L / 2 + L * k / segs, -L / 2 + L * (k + 1) / segs
		h0, h1 = 2.2 * math.cos(math.pi * s0 / L), 2.2 * math.cos(math.pi * s1 / L)
		m.face([(-2.5, -s0, h0 + 0.35), (2.5, -s0, h0 + 0.35), (2.5, -s1, h1 + 0.35), (-2.5, -s1, h1 + 0.35)], "h_wood")
		m.face([(-2.5, -s0, h0), (-2.5, -s1, h1), (2.5, -s1, h1), (2.5, -s0, h0)], "h_red2")
		for sx in (-2.5, 2.5):  # the deck's edge boards
			m.face([(sx, -s0, h0), (sx, -s0, h0 + 0.35), (sx, -s1, h1 + 0.35), (sx, -s1, h1)][:: (1 if sx > 0 else -1)], "h_red2")
		for sx in (-2.6, 2.6):
			m.beam((sx, -s0, h0 + 1.6), (sx, -s1, h1 + 1.6), 0.3, "h_red")
			if k % 3 == 0:
				m.box((0.4, 0.4, 1.7), (sx, -s0, h0 + 0.9), "h_red")
	for sx in (-2.6, 2.6):
		for e in (-L / 2, L / 2):
			m.box((0.5, 0.5, 2.2), (sx, -e, 1.1), "h_black")
			m.box((0.7, 0.7, 0.3), (sx, -e, 2.35), "h_gold")
	return m


def koi():
	"""A koi about 1.3 long along local -y (its head at -y), the body a squashed puff, a forked tail and two side fins."""
	m = hk.M("KoiFish")
	hk.puff(m, 0.62, (0, 0, 0.12), ("h_koi", "h_koi", "h_white"), squash=0.32, seed=3, sub=1, jit=0.02)
	# stretch the body along y (the puff is round): scale its verts in place
	for i, v in enumerate(m.v):
		m.v[i] = Vector((v.x * 0.55, v.y * 1.1, v.z))
	tail = (0, 0.7, 0.14)
	for s in (-1, 1):
		m.face([Vector(tail), Vector((s * 0.42, 1.25, 0.16)), Vector((s * 0.1, 1.05, 0.14))], "h_koi2")
		m.face([Vector((s * 0.1, 1.05, 0.14)), Vector((s * 0.42, 1.25, 0.16)), Vector(tail)], "h_koi2")
		m.face([Vector((s * 0.3, -0.1, 0.1)), Vector((s * 0.62, 0.15, 0.08)), Vector((s * 0.3, 0.2, 0.1))], "h_white")
		m.face([Vector((s * 0.3, 0.2, 0.1)), Vector((s * 0.62, 0.15, 0.08)), Vector((s * 0.3, -0.1, 0.1))], "h_white")
	m.box((0.3, 0.25, 0.06), (0.05, -0.2, 0.31), "h_white")  # a white patch on the back
	return m


def lily_pad():
	m = hk.M("LilyPad")
	r, cut = 0.9, 0.5
	pts = [(0, 0)] + [(math.cos(cut / 2 + j / 9 * (math.tau - cut)) * r, math.sin(cut / 2 + j / 9 * (math.tau - cut)) * r) for j in range(10)]
	hk.flat_prism(m, pts, 0.0, 0.06, "h_lily", "h_lily2")
	cx, cy = -0.15, 0.05
	for j in range(6):
		a = j / 6 * math.tau
		tip = Vector((cx + math.cos(a) * 0.38, cy + math.sin(a) * 0.38, 0.42))
		b0 = Vector((cx + math.cos(a - 0.5) * 0.14, cy + math.sin(a - 0.5) * 0.14, 0.08))
		b1 = Vector((cx + math.cos(a + 0.5) * 0.14, cy + math.sin(a + 0.5) * 0.14, 0.08))
		m.face([b0, b1, tip], "h_pink3" if j % 2 else "h_pink")
		m.face([b1, b0, tip], "h_pink")
	m.cyl(0.1, 0.22, (cx, cy, 0.08), "h_fly", n=5)
	return m


PIECES = [("HubBench", bench), ("PondBridge", bridge), ("KoiFish", koi), ("LilyPad", lily_pad)]


def main():
	random.seed(1)
	use_world(1)
	pieces = []
	extra = {}
	for key, build in PIECES:
		m = build()
		m.name = key
		pieces.append((key, m))
		extra[key] = {"Kit": True, "Fx": [], "Moving": []}
	os.makedirs(os.path.join(hx.ROOT, "assets", "hub_pieces", "dressing3"), exist_ok=True)
	rows = hx.export("dressing3", 1, pieces)
	folder = hx.out_dir("dressing3", 1)
	info = hx.readback(folder, rows)
	hx.manifest("dressing3", 1, folder, rows, info, extra, None, dict(pieces))
	hx.shared_world("dressing3", folder, rows, info, extra, lambda: use_world(2), dict(pieces))


if __name__ == "__main__":
	main()
