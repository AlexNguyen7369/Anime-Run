"""Export of the Summon altar court's gate ring (Sakura Dojo Hub remodel draft 3, owner 2026-12-02; notes
assets/hub_pieces/altar_gates/notes.md). The meshes are build_altar_gates.py's own (imported, never edited), per world (World 2
"Rift Shrine" has its own body colours, so both worlds upload):

  AltarGate_Main     the roofed main gate, in its own frame (centre (0, 0), -y out toward the spawn)
  AltarGate_Side     one sakura torii mesh, in its own frame (centre (0, 0), -y out); 3 copies at bearings 90, 180, 270
  AltarGates_Wall    the wall ring with its lantern piers, court-local (origin = the court centre at plaza level)
  AltarGates_Sakura  the 4 sakura trees by the gates, court-local

Each manifest row carries "Court": [{ At, Yaw }], its copies in the court's frame (At in the frame piece_export writes Parts
Center: x right, y up, z = Blender -y, so the spawn side is +z; Yaw = degrees about +y, CFrame.Angles(0, rad(Yaw), 0)). The game
places the court frame like the altar court itself (remodel draft: build_plaza.place(93.8, -87.1, TOP, (-93.8, 87.1))).
Out: build/hub/pieces/altar_gates_w<n>/, assets/hub_pieces/altar_gates/export_manifest_w<n>.json. This script does not upload; uploads and ledger rows are a separate step (tools/blender/hub/hub_pieces.json).

Headless: blender -b --factory-startup -P tools/blender/hub/altar_gates/export_altar_gates.py -- --world 1|2 [--check]
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "dressing"))
sys.dont_write_bytecode = True

from mathutils import Matrix, Vector  # noqa: E402

import build_altar_gates as bag  # noqa: E402
import hub_export as hx  # noqa: E402


def court_at(matrix):
	"""{At, Yaw} of a court-local matrix (Blender, Z up) in the piece frame."""
	p = matrix.translation
	d = matrix.to_3x3() @ Vector((1, 0, 0))
	return {"At": hx.roblox(p), "Yaw": round(math.degrees(math.atan2(d.y, d.x)), 3)}


EYE = 3.0  # studs over the floor: a downward ray counts as seen once it reaches this height unblocked


def _open(tree, at, d, reach=400.0):
	"""True when a ray from `at` along `d` meets nothing of the mesh before open sky, or (going down) before eye height."""
	if d.z < 0:
		if at.z <= EYE:
			return False
		reach = min(reach, (at.z - EYE) / -d.z)
	return tree.ray_cast(at, d, reach)[0] is None


def cull_hidden(m):
	"""Drops the faces whose front no player can see (WRS 4.5 "Remodel draft 3": the ring under 12,000 triangles per world): boxes'
	bottoms on the ground, ends buried in the next segment, the inner faces of overlapping parts. A face goes only when no ray
	from its centre or from 8 points near its corners and edges, in any of 400 directions on its front side, reaches open sky or
	(downward) a player's eye height above the floor unblocked. Returns the triangles dropped."""
	from mathutils.bvhtree import BVHTree

	dirs = []
	for k in range(400):
		z = 1 - 2 * (k + 0.5) / 400
		a = k * math.pi * (3 - math.sqrt(5))
		dirs.append(Vector((math.sqrt(1 - z * z) * math.cos(a), math.sqrt(1 - z * z) * math.sin(a), z)))
	tree = BVHTree.FromPolygons(m.v, m.f)
	keep, dropped = [], 0
	for i, f in enumerate(m.f):
		pts = [m.v[k] for k in f]
		n = Vector()
		for a, b in zip(pts, pts[1:] + pts[:1]):
			n += a.cross(b)
		if n.length < 1e-6:
			keep.append(i)
			continue
		n.normalize()
		c = sum(pts, Vector()) / len(pts)
		spots = [c] + [c.lerp(p, 0.9) for p in pts] + [c.lerp((p + q) / 2, 0.9) for p, q in zip(pts, pts[1:] + pts[:1])]
		if any(d.dot(n) > 0.05 and _open(tree, p + n * 0.01, d) for p in spots for d in dirs):
			keep.append(i)
		else:
			dropped += len(f) - 2
	cn = getattr(m, "cn", None)
	if cn:
		m.cn = {j: cn[i] for j, i in enumerate(keep) if i in cn}
	m.f = [m.f[i] for i in keep]
	m.fm = [m.fm[i] for i in keep]
	return dropped


def pieces(world):
	bag.use_world(world)
	ms, _recs = bag.pieces()
	by = {m.name: m for m in ms}
	out, extra = [], {}
	main = by["AltarGate_Main"]
	extra["AltarGate_Main"] = {"Court": [court_at(main.matrix)]}
	main.matrix = Matrix.Identity(4)
	out.append(("AltarGate_Main", main))
	side = bag.side_gate("AltarGate_Side")  # the same mesh as each AltarGate_Side<bearing>
	extra["AltarGate_Side"] = {"Court": [court_at(by["AltarGate_Side%03d" % b].matrix) for b in bag.SIDE_BEARINGS]}
	out.append(("AltarGate_Side", side))
	for key in ("AltarGates_Wall", "AltarGates_Sakura"):
		extra[key] = {"Court": [{"At": [0.0, 0.0, 0.0], "Yaw": 0.0}]}
		out.append((key, by[key]))
	for key, m in out:
		before = sum(len(f) - 2 for f in m.f)
		gone = cull_hidden(m)
		print("CULL %s: %d of %d triangles never seen" % (key, gone, before), flush=True)
	return out, extra


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	world = int(argv[argv.index("--world") + 1]) if "--world" in argv else 1
	os.makedirs(os.path.join(hx.ROOT, "assets", "hub_pieces", "altar_gates"), exist_ok=True)
	ps, extra = pieces(world)
	rows = hx.export("altar_gates", world, ps)
	folder = hx.out_dir("altar_gates", world)
	info = hx.readback(folder, rows)
	doc = hx.manifest("altar_gates", world, folder, rows, info, extra, None, dict(ps))
	copies = sum(r["Tris"] * len(r["Court"]) for r in doc["Pieces"].values())
	print("RING w%d: %d tris to upload, %d tris placed (every copy)" % (world, doc["TrisToUpload"], copies), flush=True)


if __name__ == "__main__":
	main()
