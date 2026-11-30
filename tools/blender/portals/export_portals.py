"""Plaza portal motion (docs/PORTAL_MOTION_SPEC.md, owner 2026-11-29): exports the moving pieces of the owner's picks, each
unique mesh once, and the Boss Gate's open mesh cut into the parts that move. Nothing is uploaded here.

Picks: World Portal tidal3, Race Start gyro, Boss Gate gyre3 (open and the change) and gyre2 (closed). The meshes are the
sheets' own (tools/blender/portals/motion/<sheet>.json "mesh" specs, built by stage.mesh_of as the approved renders were);
the gate parts are the approved open gate's own faces (tools/blender/plaza/draft_boss_gate.py gate A, asset BossGateOpen),
found by what built them, never edited.

Sets, into build/portals/pieces/ (<set>.json and <key>.glb, the shape tools/blender/plaza/upload_pieces.py reads):
  world_portal     WorldPortalLeaf (the seven leaves are one mesh), WorldPortalSlab, WorldPortalCrystal, WorldPortalRippleIn, WorldPortalRippleOut
  race_start       RaceStartOuter, RaceStartMiddle, RaceStartInner, RaceStartDart, RaceStartGoRing
  boss_gate        BossGateThorn, BossGateShrapnel, BossGateFlame01..09, BossGateSeamGlow, BossGateShockRing
  boss_gate_split  BossGateOpenBody (the static frame), BossGateLeafL, BossGateLeafR (hinge at the mesh origin, shut),
                   BossGateFireSheet (its foot at the mesh origin)
A moving piece is at most two meshes, one material each (PORTAL_MOTION_SPEC "Budget"): Body (the unlit faces, the set's
64-colour palette texture) and Glow (every neon face: no material, the game makes it Neon; its two or three shades are in
the vertex colours, the main one in the row's Glow). The gate parts keep the plaza convention (Body, Glow_<name>), exported
by piece_export.run. A piece's frame is the sheet's: x right, y back, z up, long axis +z; the GLB is y-up, so Roblox =
(x, z, -y), and the Open Cloud import then turns it 180 degrees about Y (WORLD2_SPEC "Import turn").

Also writes tools/blender/portals/portal_pieces_export.json: sheet piece name -> key, per key hash, triangles and parts,
the hinges, and the emitter textures (portal_textures.py draws those).

Headless: blender -b --factory-startup -P tools/blender/portals/export_portals.py -- [--check] [--reimport]
  --check      piece_export's draft-against-GLB render of each gate part (build/portals/pieces/check/)
  --reimport   one frame of each pick with every exported GLB re-imported in place of the draft mesh, beside the pick's
               approved still: build/portals/reimport_check_<pick>.jpg
"""

import collections
import json
import math
import os
import re
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import stage  # noqa: E402  (puts tools/blender/plaza on the path)
from stage import bp, dg  # noqa: E402

import boss_gate as bg  # noqa: E402
import build_gate_boss  # noqa: E402  (the gate's place: Shared/BossGateConfig)
import draft_boss_gate as db  # noqa: E402
import piece_export  # noqa: E402
import race_start as rs  # noqa: E402
import world_portal as wp  # noqa: E402

BUILD = os.path.join(bp.ROOT, "build", "portals")
OUT = os.path.join(BUILD, "pieces")
MANIFEST = os.path.join(HERE, "portal_pieces_export.json")
DRAFT = os.path.join(bp.ROOT, "assets", "portal_draft")
I4 = Matrix.Identity(4)
SETS = (  # set, key prefix, sheets (the first is where a shared mesh is read from), unlit colours
	("world_portal", "WorldPortal", ("world_portal_tidal3",), wp.CRYSTAL),
	("race_start", "RaceStart", ("race_start_gyro",), {}),
	("boss_gate", "BossGate", ("boss_gate_gyre3", "boss_gate_gyre2"), db.PAL),
)
TEXTURES = {"PortalFx_Glint": "soft four-point glint", "PortalFx_Ember": "ember square", "PortalFx_Shard": "iron shard glint"}
OPEN_DEG = -98  # draft_boss_gate.leaf: degrees about z, times the side, from shut to open


def sheet(name):
	with open(os.path.join(stage.SHEETS, name + ".json")) as f:
		return json.load(f)


def keys_of(prefix, sheets):
	"""piece name -> key, key -> (name, mesh spec, sheet piece), for the pieces a sheet builds itself (not from_mesh)."""
	groups = collections.OrderedDict()
	for s in sheets:
		for p in s["pieces"]:
			if not p.get("from_mesh"):  # one mesh per geometry: a kind that ignores its seed gives the same mesh for every seed
				groups.setdefault(piece_export.piece_hash(stage.mesh_of(p["name"], p["mesh"])), []).append(p)
	base = lambda n: re.sub(r"\d+$", "", n)
	bases = collections.Counter(base(g[0]["name"]) for g in groups.values())
	names, meshes = {}, collections.OrderedDict()
	for g in groups.values():
		b = base(g[0]["name"])
		assert len({base(p["name"]) for p in g}) == 1, [p["name"] for p in g]
		key = prefix + (b if bases[b] == 1 else g[0]["name"])
		assert key not in meshes, key
		meshes[key] = g[0]
		for p in g:
			names[p["name"]] = key
	return names, meshes


def palette(names):
	full, bp.PAL = bp.PAL, {n: bp.PAL[n] for n in names}
	try:
		return bp.palette()
	finally:
		bp.PAL = full


def export_piece(m, key, pal_mat, cells, neon):
	"""One moving piece: Body (unlit faces, palette UVs) and Glow (neon faces, vertex colours). As piece_export.export_mesh."""
	groups = {}
	for face, fm in zip(m.f, m.fm):
		groups.setdefault("Glow" if m.mats[fm] in neon else "Body", []).append((face, m.mats[fm]))
	obs, parts = [], {}
	for part, faces in sorted(groups.items()):
		verts, polys, cols = [], [], []
		area = collections.Counter()
		for face, name in faces:
			i = len(verts)
			pts = [m.v[k] for k in face]
			verts.extend(tuple(p) for p in pts)
			polys.append(tuple(range(i, i + len(face))))
			cols.extend([name] * len(face))
			area[name] += sum((pts[k] - pts[0]).cross(pts[k + 1] - pts[0]).length / 2 for k in range(1, len(pts) - 1))
		for data in (bpy.data.meshes, bpy.data.objects):
			if part in data:
				data[part].name = "_used_" + part
		me = bpy.data.meshes.new(part)
		me.from_pydata(verts, [], polys)
		if part == "Body":
			layer = me.uv_layers.new(name="UVMap")
			for k, name in enumerate(cols):
				layer.data[k].uv = cells[name]
			me.materials.append(pal_mat)
		else:
			layer = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
			for k, name in enumerate(cols):
				layer.data[k].color = bp.rgb(neon[name])  # linear, as glTF's COLOR_0 is
			me.color_attributes.active_color = layer
		me.update()
		ob = bpy.data.objects.new(part, me)
		assert ob.name == me.name == part, (ob.name, me.name)
		bpy.context.scene.collection.objects.link(ob)
		obs.append(ob)
		xs, ys, zs = zip(*verts)
		lo, hi = Vector((min(xs), min(ys), min(zs))), Vector((max(xs), max(ys), max(zs)))
		size, c = hi - lo, (hi + lo) / 2
		ntris = sum(len(p) - 2 for p in polys)
		assert ntris <= piece_export.TRI_MAX and len(verts) <= piece_export.VERT_MAX, (key, part, ntris)
		parts[part] = {"Size": [max(size.x, 0.05), max(size.z, 0.05), max(size.y, 0.05)], "Center": [c.x, c.z, -c.y], "Tris": ntris, "Verts": len(verts)}
		if part == "Glow":
			parts[part]["Glow"] = neon[area.most_common(1)[0][0]]
			parts[part]["Colours"] = {n: neon[n] for n in sorted(area)}
		else:
			parts[part]["Colours"] = {n: bp.PAL[n] for n in sorted(area)}
	bpy.ops.object.select_all(action="DESELECT")
	for ob in obs:
		ob.select_set(True)
	path = os.path.join(OUT, key + ".glb")
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, use_selection=True, export_apply=True, export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True)
	data = open(path, "rb").read()
	gl = json.loads(data[20 : 20 + int.from_bytes(data[12:16], "little")])
	assert sorted(n["name"] for n in gl["nodes"] if "mesh" in n) == sorted(parts), (key, gl["nodes"])
	for me in gl["meshes"]:
		has = any("COLOR_0" in pr["attributes"] for pr in me["primitives"])
		assert has == (me["name"] == "Glow"), (key, me["name"], "vertex colours", has)
	for ob in obs:
		me = ob.data
		bpy.data.objects.remove(ob)
		bpy.data.meshes.remove(me)
	return parts, os.path.getsize(path)


def export_set(name, prefix, sheets, unlit):
	bp.PAL.update(unlit)
	neon = {}
	for s in sheets:
		neon.update({n: v["colour"] for n, v in s["materials"].items() if v["neon"]})
	bp.GLOW.update({n: (c, 1.0) for n, c in neon.items()})  # piece_export.piece_hash reads the colours here
	names, meshes = keys_of(prefix, sheets)
	built = {key: stage.mesh_of(key, p["mesh"]) for key, p in meshes.items()}
	body = sorted({m.mats[i] for m in built.values() for i in m.fm} - set(neon))
	pal_mat, cells = palette(body)
	print("SET %s palette %d of %d, neon %s" % (name, len(body), bp.CELLS**2, sorted(neon)))
	out = {}
	for key, m in built.items():
		p = meshes[key]
		parts, size = export_piece(m, key, pal_mat, cells, neon)
		tris = sum(q["Tris"] for q in parts.values())
		assert tris == p["tris"] and len(parts) == p["parts"], (key, tris, p["tris"], sorted(parts), p["parts"])
		out[key] = {"Hash": piece_export.piece_hash(m), "Parts": parts, "Pos": [0.0, 0.0, 0.0], "Face": [0.0, 1.0]}
		print("PIECE %s tris %d parts %s %d bytes hash %s" % (key, tris, {k: q["Tris"] for k, q in parts.items()}, size, out[key]["Hash"]), flush=True)
	with open(os.path.join(OUT, name + ".json"), "w") as f:
		json.dump(out, f, indent=1)
	return names, out


# --- the Boss Gate's open mesh, cut by what built it ---
def gate_split():
	"""The approved open gate (draft_boss_gate.gate(False), the mesh uploaded as BossGateOpen) as body, LeafL, LeafR and
	FireSheet. draft_boss_gate builds each leaf with leaf() and the fire with fire(), so their faces are found by their
	place in the build. Each leaf is turned back to shut about its hinge, the hinge at its origin; the fire's foot is at its."""
	spans, real_leaf, real_fire = [], db.leaf, db.fire

	def leaf(m, s, open_):
		n0 = len(m.f)
		real_leaf(m, s, open_)
		spans.append(("LeafL" if s < 0 else "LeafR", n0, len(m.f)))

	def fire(m, lit):
		n0 = len(m.f)
		real_fire(m, lit)
		spans.append(("FireSheet", n0, len(m.f)))

	db.leaf, db.fire = leaf, fire
	try:
		full = db.gate(False, I4, 1.0, "BossGateOpen")
	finally:
		db.leaf, db.fire = real_leaf, real_fire
	assert sorted(s[0] for s in spans) == ["FireSheet", "LeafL", "LeafR"], spans
	whole = db.gate(False, I4, 1.0, "BossGateOpen")
	assert bp.geometry_hash(whole) == bp.geometry_hash(full), "recording the build changed the mesh"
	origin = {"LeafL": Vector(bg.HINGE(-1)), "LeafR": Vector(bg.HINGE(1)), "FireSheet": Vector((0, 0.2, db.C - db.RI))}
	back = {
		"LeafL": Matrix.Rotation(-(-1) * math.radians(OPEN_DEG), 4, "Z") @ Matrix.Translation(-origin["LeafL"]),
		"LeafR": Matrix.Rotation(-(1) * math.radians(OPEN_DEG), 4, "Z") @ Matrix.Translation(-origin["LeafR"]),
		"FireSheet": Matrix.Translation(-origin["FireSheet"]),
	}
	owner = {}
	for name, a, b in spans:
		owner.update({i: name for i in range(a, b)})
	out = {n: bp.M(n) for n in ("BossGateOpenBody", "LeafL", "LeafR", "FireSheet")}
	for i, (f, fm) in enumerate(zip(full.f, full.fm)):
		name = owner.get(i, "BossGateOpenBody")
		xf = back.get(name, I4)
		out[name].face([xf @ full.v[k] for k in f], full.mats[fm])
	# the sheet's own stand-ins for the same parts (what the approved renders moved) must be these meshes
	for name, spec in (("LeafL", {"kind": "boss_leaf", "size": (0, 0, 0), "mats": [], "args": {"side": -1}}), ("LeafR", {"kind": "boss_leaf", "size": (0, 0, 0), "mats": [], "args": {"side": 1}}), ("FireSheet", {"kind": "boss_fire", "size": (0, 0, 0), "mats": []})):
		same = bp.geometry_hash(stage.mesh_of(name, spec)) == bp.geometry_hash(out[name])
		print("SPLIT %s: %d faces, %s the sheet's stand-in" % (name, len(out[name].f), "equals" if same else "DIFFERS FROM"))
	print("SPLIT body %d of %d faces" % (len(out["BossGateOpenBody"].f), len(full.f)))
	return out, origin, full


def export_split():
	bp.PAL.update(dg.PAL)
	bp.PAL.update(db.PAL)
	bp.GLOW.update(db.GLOW)
	parts, origin, full = gate_split()
	at = bp.place(*build_gate_boss.POS, bp.TOP, bp.to_spawn(*build_gate_boss.POS))  # BossGateOpen's own place
	pieces = []
	for name, m in parts.items():
		m.matrix = at @ Matrix.Translation(origin.get(name, Vector()))
		m.name = name if name.startswith("BossGate") else "BossGate" + name
		pieces.append((m.name, m))
	keep, piece_export.OUT = piece_export.OUT, OUT
	try:
		rows = piece_export.run("boss_gate_split", pieces)
	finally:
		piece_export.OUT = keep
	hinges = {}
	for name, o in origin.items():
		row = {"Key": "BossGate" + name, "Sheet": [round(c, 4) for c in o], "GateLocal": [round(o.x, 4), round(o.z, 4), round(-o.y, 4)]}
		if name.startswith("Leaf"):
			s = -1 if name.endswith("L") else 1
			row.update(Axis=[0, 1, 0], OpenDegrees=OPEN_DEG * s, Pose="shut (the exported mesh); open is OpenDegrees about Axis through the origin")
		hinges[name] = row
	return rows, hinges, len(full.f)


# --- re-import check ---
def glow_mat(strength=1.5):
	"""Neon from the vertex colours, its strength and opacity following the object's glow and alpha (as stage.fx_mat)."""
	m = bpy.data.materials.new("PortalGlow")
	m.use_nodes = True
	nt = m.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
	col = nt.nodes.new("ShaderNodeVertexColor")
	col.layer_name = "Color"
	nt.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])
	nt.links.new(col.outputs["Color"], bsdf.inputs["Emission Color"])
	bsdf.inputs["Roughness"].default_value = 0.6
	glow = nt.nodes.new("ShaderNodeAttribute")
	glow.attribute_type, glow.attribute_name = "OBJECT", "glow"
	mul = nt.nodes.new("ShaderNodeMath")
	mul.operation = "MULTIPLY"
	mul.inputs[1].default_value = strength
	nt.links.new(glow.outputs["Fac"], mul.inputs[0])
	nt.links.new(mul.outputs[0], bsdf.inputs["Emission Strength"])
	alpha = nt.nodes.new("ShaderNodeAttribute")
	alpha.attribute_type, alpha.attribute_name = "OBJECT", "alpha"
	clear = nt.nodes.new("ShaderNodeBsdfTransparent")
	mix = nt.nodes.new("ShaderNodeMixShader")
	nt.links.new(alpha.outputs["Fac"], mix.inputs[0])
	nt.links.new(clear.outputs[0], mix.inputs[1])
	nt.links.new(bsdf.outputs[0], mix.inputs[2])
	nt.links.new(mix.outputs[0], out.inputs["Surface"])
	try:
		m.surface_render_method = "BLENDED"
	except (AttributeError, TypeError):
		pass
	return m


def reimported(key, row, glow):
	"""The GLB of `key` as one mesh in the piece's own frame: its parts joined, Body with the GLB's palette material, Glow
	with the vertex colours, Glow_<name> with the plaza glow of that name."""
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, key + ".glb"))
	new = [o for o in set(bpy.data.objects) - before]
	verts, faces, fmat, mats, cols, uvs = [], [], [], [], [], []
	seen = set()
	for ob in sorted((o for o in new if o.type == "MESH"), key=lambda o: o.name):
		me = ob.data
		part = me.name.split(".")[0]
		part = part if part in row["Parts"] else ob.name.split(".")[0]
		seen.add(part)
		if part == "Glow":
			mat = glow
			layer = me.color_attributes[0]
			assert layer.domain in ("CORNER", "POINT"), layer.domain
		elif part.startswith("Glow_"):
			mat, layer = bp.mat(part[5:]), None
		else:
			mat, layer = me.materials[0], None
			next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Roughness"].default_value = 0.85
		if mat not in mats:
			mats.append(mat)
		base = len(verts)
		verts.extend(tuple(ob.matrix_world @ v.co) for v in me.vertices)
		for poly in me.polygons:
			faces.append(tuple(base + i for i in poly.vertices))
			fmat.append(mats.index(mat))
			for li in poly.loop_indices:
				cols.append(tuple(layer.data[li if layer.domain == "CORNER" else me.loops[li].vertex_index].color) if layer else (1, 1, 1, 1))
				uvs.append(tuple(me.uv_layers.active.data[li].uv) if me.uv_layers.active else (0.5, 0.5))
	assert seen == set(row["Parts"]), (key, seen, set(row["Parts"]))
	for ob in new:
		bpy.data.objects.remove(ob)
	me = bpy.data.meshes.new(key + "_glb")
	me.from_pydata(verts, [], faces)
	for mt in mats:
		me.materials.append(mt)
	for i, poly in enumerate(me.polygons):
		poly.material_index = fmat[i]
	layer = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
	for k, c in enumerate(cols):
		layer.data[k].color = c
	uv = me.uv_layers.new(name="UVMap")  # the palette texture needs the Body's
	for k, c in enumerate(uvs):
		uv.data[k].uv = c
	me.update()
	return me


CHECKS = {  # pick -> sheet, static, view, frames, event_at, the approved still, the frame (None: the still's own, 1 + frames // 3)
	"tidal3": ("world_portal_tidal3", lambda: wp.static(), wp.VIEWS["wide"], 60, None, "world_portal/tidal3/still.jpg", None),
	"gyro": ("race_start_gyro", lambda: rs.static, rs.VIEWS["hero"], 96, None, "race_start/gyro/still.jpg", None),
	"gyre3": ("boss_gate_gyre3", lambda: bg.static_split, bg.VIEWS["hero"], 96, {"open": -100.0}, "boss_gate/gyre3/still_open.jpg", None),
	"gyre3_swing": ("boss_gate_gyre3", lambda: bg.static_split, bg.VIEWS["hero"], 72, {"open": 1.0}, "boss_gate/gyre3/still_transition.jpg", 1 + round((1.0 + bg.BURST + 0.4) * 12)),
	"gyre2": ("boss_gate_gyre2", lambda: bg.static, bg.VIEWS["hero"], 96, None, "boss_gate/gyre2/still_closed.jpg", None),
}


def reimport(pick, names, rows):
	import numpy as np

	name, static, view, frames, event_at, still, frame = CHECKS[pick]
	sh = sheet(name)
	sc, cam, col = stage.scene(samples=24, size=(1280, 720))
	post = static()(col)
	obs = stage.build(col, sh)
	glow = glow_mat()
	swapped = 0
	for p, ob in zip(sh["pieces"], obs["pieces"]):
		key = names[name].get(p["name"])
		if key:
			old = ob.data
			ob.data = reimported(key, rows[key], glow)
			bpy.data.meshes.remove(old)
			swapped += 1
	body = bpy.data.objects.get("BossGateOpenBody")
	if body:
		body.data = reimported("BossGateOpenBody", rows["BossGateOpenBody"], glow)
		swapped += 1
	stage.bake(sh, obs, frames, 12, None, event_at)
	if post:
		post(frames, 12, event_at)
	sc.frame_start, sc.frame_end = 1, frames
	stage.aim(cam, *view)
	shot = os.path.join(BUILD, "reimport_%s.jpg" % pick)
	stage.render_still(sc, shot, frame or 1 + frames // 3)
	cells = []
	for path in (os.path.join(DRAFT, still), shot):  # left: the approved still; right: the exported GLBs
		img = bpy.data.images.load(path)
		img.scale(1280, 720)
		px = np.empty(1280 * 720 * 4, np.float32)
		img.pixels.foreach_get(px)
		cells.append(px.reshape(720, 1280, 4))
	full = np.concatenate(cells, 1)
	o = bpy.data.images.new("reimport_check", full.shape[1], full.shape[0])
	o.pixels.foreach_set(full.ravel())
	o.filepath_raw, o.file_format = os.path.join(BUILD, "reimport_check_%s.jpg" % pick), "JPEG"
	o.save()
	print("REIMPORT %s: %d meshes swapped for their GLB, mean difference %.2f of 255 -> %s" % (pick, swapped, float(np.abs(cells[0] - cells[1])[:, :, :3].mean() * 255), o.filepath_raw), flush=True)


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	os.makedirs(OUT, exist_ok=True)
	sheets = {n: sheet(n) for _, _, ns, _ in SETS for n in ns}
	names, rows, where = {}, {}, {}
	for name, prefix, ns, unlit in SETS:
		got, out = export_set(name, prefix, [sheets[n] for n in ns], unlit)
		rows.update(out)
		where.update({k: name for k in out})
		for n in ns:
			names[n] = {p["name"]: got.get(p["name"]) for p in sheets[n]["pieces"]}
	split, hinges, gate_faces = export_split()
	rows.update(split)
	where.update({k: "boss_gate_split" for k in split})
	for n in ("boss_gate_gyre3", "boss_gate_gyre2"):
		for p in sheets[n]["pieces"]:
			if p.get("from_mesh") == "BossGateOpen":
				names[n][p["name"]] = "BossGate" + p["name"]
	emitters = {n: [{"Name": e["name"], "Texture": next(k for k, v in TEXTURES.items() if e["texture"].startswith(v) or (v == "soft four-point glint" and "glint" in e["texture"] and "shard" not in e["texture"])), "Sheet": e["texture"]} for e in s["emitters"]] for n, s in sheets.items()}
	manifest = {
		"Source": "tools/blender/portals/export_portals.py (generated; docs/PORTAL_MOTION_SPEC.md, owner 2026-11-29). Do not edit by hand.",
		"Frames": {
			"Mesh": "a moving piece's mesh is in the sheet's piece frame (x right, y back, z up, long axis +z), origin where motion.pose() puts it; the GLB is y-up: Roblox (x, z, -y)",
			"ImportTurn": "Roblox's Open Cloud GLB import turns the geometry 180 degrees about Y (WORLD2_SPEC 'Import turn'): turn each MeshPart back about its own origin, as Server/PlazaDressing's IMPORT_TURN does",
			"Center": "a part's box centre in the piece frame, Roblox axes, before the import turn: the MeshPart's own origin is its box centre",
			"Glow": "the Glow part of a moving piece has no material: Neon in game; its shades are vertex colours (linear, glTF COLOR_0), Glow the shade with most area",
		},
		"Sheets": names,
		"Pieces": {k: {"Set": where[k], "Hash": a["Hash"], "Tris": sum(p["Tris"] for p in a["Parts"].values()), "Parts": {n: {q: (([round(c, 3) for c in v]) if isinstance(v, list) else v) for q, v in p.items() if q != "Verts"} for n, p in sorted(a["Parts"].items())}} for k, a in rows.items()},
		"BossGateSplit": {"Of": "BossGateOpen", "Faces": gate_faces, "Place": {"Pos": [round(c, 3) for c in split["BossGateOpenBody"]["Pos"]], "Face": [round(c, 4) for c in split["BossGateOpenBody"]["Face"]]}, "Origins": hinges},
		"Emitters": emitters,
		"Textures": {k: {"File": "build/portals/textures/%s.png" % k, "Drawn": "tools/blender/portals/portal_textures.py", "For": v} for k, v in TEXTURES.items()},
	}
	with open(MANIFEST, "w") as f:
		json.dump(manifest, f, indent=1)
		f.write("\n")
	total = sum(p["Tris"] for a in rows.values() for p in a["Parts"].values())
	print("MANIFEST %s: %d pieces, %d triangles" % (MANIFEST, len(rows), total))
	if "--reimport" in argv:
		for pick in CHECKS:
			reimport(pick, names, rows)


if __name__ == "__main__":
	main()
