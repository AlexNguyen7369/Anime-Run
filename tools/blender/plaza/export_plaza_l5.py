"""Spawn layout L5, the balcony prow (WORLD_REDESIGN_SPEC 4.3, owner 2026-11-29; docs/SPAWN_LAYOUT_DRAFT.md L5): exports the
pieces L5 adds or changes, and writes where every L5 piece stands. Geometry is the approved draft's own (draft_spawn_layouts.py,
build_plaza.py: imported, never edited); the export is piece_export.run's (20,000 corner split, one 64-colour palette, Glow parts).

Set "l5" (build/plaza/pieces/l5.json, <key>.glb; upload_pieces.py reads them, nothing is uploaded here):
  TerraceDeck  the deck, its balustrade, the four bastions, the four steps and the four stair lanterns (draft prow()); new
  PedestalBud  a pedestal slot with no statue: the Saitamo plinth, a sleeping white glow, a sealed lotus bud on a gold collar
               (draft plinth(filled=False)); one mesh, placed four times
  MainPath     the path with its stones starting at 56 studs (was 27): build_plaza.path() cut at the stair foot; changed
Moved, same mesh (placement only): the World Portal (WorldGateLocked / WorldGateOpen) to plaza (-40, 110). The filled plinth
of slot 1 is today's LegendPedestal at slot 1's place; it stays hidden (PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE).
Hub layout H1 (owner 2026-11-30, WORLD_REDESIGN_SPEC 4.4; build_plaza.HUB_*): the World Portal moves on to plaza
(-70.51, 2.70) (first (-71.4, 18.6), moved after the Studio check so its shards stay over the floor), SHOPStall and
IndexBoard to their H1 spots (same meshes, "Moved"); POTIONSStall and SkyLoop are removed ("Removed": the
writers leave them out of the tables, their ids stay in the ledgers).

Also writes tools/blender/plaza/plaza_l5_layout.json (placements as plaza Pos / Face, hub-local position and CFrame; the
slots; collision stand-in boxes for SpawnArea) and build/plaza/l5/piece_rows.luau (the rows upload_pieces.py would generate).

Headless: blender -b --factory-startup -P tools/blender/plaza/export_plaza_l5.py -- [--check] [--reimport]
  --check     piece_export's per-piece render of the draft mesh beside its re-imported GLB (build/plaza/pieces/check/)
  --reimport  builds the L5 scene with the three GLBs re-imported at the table's places, renders the join view and puts it
              beside assets/spawn_draft/L5_join.jpg as build/plaza/l5/reimport_check.jpg
"""

import json
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import build_plaza as bp  # noqa: E402
import draft_spawn_layouts as ds  # noqa: E402
import piece_export  # noqa: E402
import upload_pieces  # noqa: E402

SET = "l5"
LAYOUT = os.path.join(HERE, "plaza_l5_layout.json")
OUT = os.path.join(bp.ROOT, "build", "plaza", "l5")
HUB = (118.0, -80.0)  # SpawnArea.CENTRE: hub-local (x, z) = plaza (x, z) + HUB
L5 = dict(ds.LAYOUTS["L5"], id="L5")
P = ds.PROW
AX, PERP = bp.AXIS, bp.PERP
PATH_START = P["t1"] + P["stair"]  # 56: the stair foot
STEP_LIFT = 0.05  # the last step's top is the floor's top (y 1.0) in the draft: lifted so it does not flicker (proposed)
# WORLD_REDESIGN_SPEC 4.3's tables, to one decimal: the export stops if the draft and the rule ever part
SPEC_SLOTS = ((-23.7, 0.9), (-31.1, 7.7), (-38.4, 14.5), (-45.7, 21.3))
SPEC_SLOTS_HUB = ((94.3, -79.1), (86.9, -72.3), (79.6, -65.5), (72.3, -58.7))
SPEC_PORTAL, SPEC_PORTAL_HUB = (-40.0, 110.0), (78.0, 30.0)
SPEC_H1_PORTAL_HUB = (47.49, -77.30)  # WORLD_REDESIGN_SPEC 4.4: SpawnArea.WORLD_GATE_POS (was (46.6, -61.4))


def deck():
	m = ds.prow()
	m.name = "TerraceDeck"
	lifted = 0
	for v in m.v:  # deck frame: -Y runs along the path
		if P["t1"] + P["stair"] * (P["steps"] - 1) / P["steps"] - 0.01 <= -v.y <= PATH_START + 0.01 and abs(v.x) <= P["half"] + 0.01 and abs(v.z - bp.TOP) < 1e-6:
			v.z += STEP_LIFT
			lifted += 1
	assert lifted == 12, lifted  # 4 corners, each on 3 faces
	return m


def bud(x, z, y):
	bp.rng.seed(7)  # the bud's facets: one mesh for the four slots
	return ds.plinth(x, z, y, ds.ped_face(L5, x, z), False, "PedestalBud")


def path():
	"""build_plaza.path() from the stair foot on: stones wholly under the deck go, the one the foot crosses is cut there."""
	src = bp.path()
	m = bp.M("MainPath", src.matrix.copy())
	cut = PATH_START + 0.2  # the gap the stones keep between them
	for f, fm in zip(src.f, src.fm):
		pts = []
		for k in f:
			v = src.v[k]
			t, off = v.x * AX[0] - v.y * AX[1], v.x * PERP[0] - v.y * PERP[1]
			t = max(t, cut)
			pts.append((AX[0] * t + PERP[0] * off, -(AX[1] * t + PERP[1] * off), v.z))
		if max(p[0] * AX[0] - p[1] * AX[1] for p in pts) - cut > 0.05:
			m.face(pts, src.mats[fm])
	return m


def frame(pos, face):
	"""Hub-local position and CFrame components of a piece at plaza `pos` (x, y, z) whose front looks along `face` (x, z):
	Server/PlazaDressing's frameOf, CFrame.lookAt(pos, pos - face) (an asset's front is its local +Z)."""
	n = math.hypot(*face)
	fx, fz = face[0] / n, face[1] / n
	hub = [round(pos[0] + HUB[0], 3), round(pos[1], 3), round(pos[2] + HUB[1], 3)]
	return hub, hub + [round(c, 5) for c in (fz, 0, fx, 0, 1, 0, -fx, 0, fz)]


def row(key, pos, face, **more):
	hub, cf = frame(pos, face)
	n = math.hypot(*face)
	return {"Key": key, "Pos": [round(c, 3) for c in pos], "Face": [round(face[0] / n, 4), round(face[1] / n, 4)], "HubLocal": hub, "CFrame": cf, **more}


def box(name, size, t, off, y):
	"""A collision stand-in: size (across the path, tall, along it), centre t studs along the path, off to the summon-wing
	side (the player's left; negative: the right), y its centre. Its -Z looks along the path toward Race Start."""
	x, z = bp.along(t, off)
	hub, cf = frame((x, y, z), (-AX[0], -AX[1]))
	return {"Name": name, "Size": [round(c, 3) for c in size], "Pos": [round(x, 3), round(y, 3), round(z, 3)], "HubLocal": hub, "CFrame": cf}


def layout(pieces):
	h, ln = bp.SPAWN_TOP, P["t1"] - P["t0"]
	slots = []
	for i, (x, z, y) in enumerate(L5["ped"]):
		assert (round(x, 1), round(z, 1)) == SPEC_SLOTS[i] and abs(y - 3.4) < 1e-6, (i, x, z, y)
		assert (round(x + HUB[0], 1), round(z + HUB[1], 1)) == SPEC_SLOTS_HUB[i], (i, x, z)
		t, off = x * AX[0] + z * AX[1], x * PERP[0] + z * PERP[1]
		r = row("PedestalBud", (x, y, z), ds.ped_face(L5, x, z), Slot=i + 1, Along=round(t, 2), Beside=round(off, 2))
		r["StatueFeetY"] = round(y + 2.6, 3)  # where a rig stands on the plinth (build_plaza: pedestal top)
		r["Pass"] = "Saitamo (hidden: PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE false, so the bud shows)" if i == 0 else None
		slots.append(r)
	assert tuple(L5["world"]) == SPEC_PORTAL and (L5["world"][0] + HUB[0], L5["world"][1] + HUB[1]) == SPEC_PORTAL_HUB
	assert (round(bp.HUB_PORTAL[0] + HUB[0], 2), round(bp.HUB_PORTAL[1] + HUB[1], 2)) == SPEC_H1_PORTAL_HUB
	wx, wz = bp.HUB_PORTAL
	lx, lz = L5["world"]
	placed = [
		row("TerraceDeck", (0, 0, 0), AX),
		row("MainPath", (0, bp.TOP + 0.08, 0), (0, 1)),
	] + slots
	moved = [
		row("WorldGateLocked", (wx, bp.TOP, wz), bp.to_spawn(wx, wz), Was=[lx, bp.TOP, lz], WasHubLocal=[lx + HUB[0], bp.TOP, lz + HUB[1]]),
		row("WorldGateOpen", (wx, bp.TOP, wz), bp.to_spawn(wx, wz), Was=[lx, bp.TOP, lz], WasHubLocal=[lx + HUB[0], bp.TOP, lz + HUB[1]]),
		row("LegendPedestal", slots[0]["Pos"], ds.ped_face(L5, *L5["ped"][0][:2]), Was=[-16.5, 2.6, 4.4], Note="slot 1 once EXCLUSIVE_PEDESTAL_LIVE is on: it takes the bud's place"),
		row("SHOPStall", (bp.HUB_SHOP[0], bp.TOP, bp.HUB_SHOP[1]), bp.HUB_SHOP_FACE, Was=[bp.SHOP[0], bp.TOP, bp.SHOP[1]]),
		row("IndexBoard", (bp.HUB_INDEX[0], bp.TOP, bp.HUB_INDEX[1]), bp.HUB_INDEX_FACE, Was=[bp.INDEX[0], bp.TOP, bp.INDEX[1]]),
	]
	rise, run = (h - bp.TOP) / P["steps"], P["stair"] / P["steps"]
	collision = [box("Deck", (P["half"] * 2, h, ln), P["t0"] + ln / 2, 0, h / 2)]
	for i in range(P["steps"]):
		top = h - (i + 1) * rise
		collision.append(box("DeckStep%d" % (i + 1), (P["half"] * 2, top, run), P["t1"] + (i + 0.5) * run, 0, top / 2))
	for s, side in ((1, "Left"), (-1, "Right")):  # the deck frame's +X is the player's left (the summon-wing side)
		collision.append(box("DeckRail" + side, (1.2, 1.6, ln), P["t0"] + ln / 2, s * (P["half"] - 0.4), h + 0.8))
	for i, t in enumerate(P["bastions"]):
		collision.append(box("DeckBastion%d" % (i + 1), (8.4, h, 8.4), t, -15.5, h / 2))
	return {
		"Source": "tools/blender/plaza/export_plaza_l5.py (generated; WORLD_REDESIGN_SPEC 4.3, owner 2026-11-29). Do not edit by hand.",
		"Frames": {
			"Pos": "plaza studs (x, y, z), the spawn at (0, 0), y 1.0 the floor top; the frame PlazaPieceAssets and PlazaAssets use",
			"Face": "the piece's front as plaza (x, z), unit",
			"HubLocal": "SpawnArea's frame: (x + 118, y, z - 80)",
			"CFrame": "hub-local, 12 numbers as CFrame.new takes them: CFrame.lookAt(pos, pos - face), Server/PlazaDressing's frameOf (an asset's front is its local +Z; the Open Cloud GLB import's 180 degree turn about Y is PlazaDressing's IMPORT_TURN, as for every plaza piece)",
		},
		"Pieces": {k: {"Set": SET, "Hash": a["Hash"], "Tris": sum(p["Tris"] for p in a["Parts"].values()), "Parts": sorted(a["Parts"])} for k, a in pieces.items()},
		"Placed": placed,
		"Moved": moved,
		"Removed": list(bp.HUB_REMOVED),
		"Deck": {"Along": [P["t0"], P["t1"]], "Width": P["half"] * 2, "Top": h, "Steps": P["steps"], "StairFoot": PATH_START, "PathStonesFrom": PATH_START, "Axis": [round(AX[0], 5), round(AX[1], 5)], "BastionSize": 8.4, "BastionBeside": -15.5},
		"Collision": collision,
	}


def reimport(lay):
	"""The L5 draft scene with the draft's deck, path, plinths, statue and header taken out and the exported GLBs stood at the
	table's places; the join view, beside the approved L5_join.jpg."""
	import numpy as np

	os.makedirs(OUT, exist_ok=True)
	scene, cam, col = ds.build(L5, False)
	for ob in list(bpy.data.objects):
		if ob.name in ("N_Prow", "MainPath", "N_Statue_Saitamo") or ob.name.startswith(("N_Pedestal_", "Hdr_")):
			bpy.data.objects.remove(ob)
	for r in lay["Placed"]:
		before = set(bpy.data.objects)
		bpy.ops.import_scene.gltf(filepath=os.path.join(piece_export.OUT, r["Key"] + ".glb"))
		x, y, z = r["Pos"]
		for ob in set(bpy.data.objects) - before:
			if ob.type != "MESH":
				continue
			ob.matrix_world = bp.place(x, z, y, r["Face"]) @ ob.matrix_world
			name = ob.data.name.split(".")[0]
			if name.startswith("Glow_"):
				ob.data.materials.clear()
				ob.data.materials.append(bp.mat(name[5:]))
			else:
				for mt in ob.data.materials:
					next(n for n in mt.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Roughness"].default_value = 0.85
	ds.aim(cam, *ds.join_eye())
	shot = os.path.join(OUT, "reimport_join.jpg")
	scene.render.filepath = shot
	bpy.ops.render.render(write_still=True)
	cells = []
	for p in (os.path.join(ds.OUT, "L5_join.jpg"), shot):  # left: the approved draft; right: the exported pieces
		img = bpy.data.images.load(p)
		img.scale(1280, 720)
		px = np.empty(1280 * 720 * 4, np.float32)
		img.pixels.foreach_get(px)
		cells.append(px.reshape(720, 1280, 4))
	full = np.concatenate(cells, 1)
	o = bpy.data.images.new("reimport_check", full.shape[1], full.shape[0])
	o.pixels.foreach_set(full.ravel())
	o.filepath_raw, o.file_format = os.path.join(OUT, "reimport_check.jpg"), "JPEG"
	o.save()
	print("REIMPORT", o.filepath_raw, "mean difference %.2f of 255" % float(np.abs(cells[0] - cells[1])[:, :, :3].mean() * 255))


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	x, z, y = L5["ped"][0]
	pieces = piece_export.run(SET, [("TerraceDeck", deck()), ("PedestalBud", bud(x, z, y)), ("MainPath", path())])
	lay = layout(pieces)
	with open(LAYOUT, "w") as f:
		json.dump(lay, f, indent=1)
		f.write("\n")
	os.makedirs(OUT, exist_ok=True)
	with open(os.path.join(OUT, "piece_rows.luau"), "w") as f:
		f.write(upload_pieces.table(pieces, {}))  # Asset 0 on every row: nothing is uploaded
	print("LAYOUT", LAYOUT, len(lay["Placed"]), "placed,", len(lay["Moved"]), "moved,", len(lay["Collision"]), "collision boxes")
	if "--reimport" in argv:
		reimport(lay)


if __name__ == "__main__":
	main()
