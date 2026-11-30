# The Golden King's arena, Blender remodel, pass 3 (goal blender-redo, deliverable br-arena; after the second art review).
# Drafts and renders only. Built on pass 2 (build_king_arena_v3.py) and pass 1 (build_king_arena_v2.py), both unchanged.
#   blender -b --factory-startup -P tools/blender/arena/king_model_for_arena.py            (once: the approved king model)
#   blender -b --factory-startup -P tools/blender/arena/build_king_arena_v4a3.py -- [--fast] [--save] [shot name part ...]
#   blender -b --factory-startup -P tools/blender/arena/build_king_arena_v4b3.py -- ...
# Renders: assets/arena_draft/redo/KingArenaV4<A3|B3>_<shot>.jpg (quality 88); counts: build/arena/king_arena_v2<a3|b3>_report.json.
# What pass 3 changes:
#   1 the start band and the lane medallions stay on the lanes but as low-contrast inlays: 30% of their drawn colour over the
#     lane's own stone colour, so strike marks stay the loudest thing on the band;
#   2 the king's halo is his idle look only: 30 studs in radius (inside the 40 to 60 stud portal dome), no rays, about a third of
#     pass 2's strength; shot 09 shows the faded state for his portal and beam moves (a fifth of the idle strength);
#   3 the royal tower's gold sun disc is gone: a stepped crest with a tall red canopy and three long banners instead, and the
#     empty throne carries glints;
#   4 budget: bay meshes carry 4 material classes instead of 6, half the seat cushions and the floor wear piece are dropped.
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_king_arena_v2 as c  # noqa: E402
import build_king_arena_v3 as v  # noqa: E402

P, T, R, pol, G = c.P, c.T, c.R, c.pol, c.G
R_WALL, SEG, SEG_A, GATE_A = c.R_WALL, c.SEG, c.SEG_A, c.GATE_A
INLAY_KEEP = 0.3  # how much of the drawn inlay shows over the lane's stone
HALO_R, HALO_IDLE, HALO_FADED = 30.0, 0.8, 0.16
BUDGET = (160000, 300)  # mesh triangles, placed pieces

RENDITIONS = {"A3": dict(v.RENDITIONS["A2"], title="Golden hour, pass 3"), "B3": dict(v.RENDITIONS["B2"], title="Dusk, fire light, pass 3")}


def soften(name, base, keep):
	"""Lay a drawn inlay into the stone: keep of its colour, the rest the lane's stone colour."""
	m = c._mats[name]
	nt = m.node_tree
	b = c.bsdf_of(m)
	lk = next(lk for lk in nt.links if lk.to_socket == b.inputs["Base Color"])
	src = lk.from_socket
	mix = nt.nodes.new("ShaderNodeMix")
	mix.data_type = "RGBA"
	mix.inputs["Factor"].default_value = keep
	mix.inputs["A"].default_value = c.rgb(base)
	nt.links.new(src, mix.inputs["B"])
	nt.links.new(mix.outputs["Result"], b.inputs["Base Color"])
	b.inputs["Roughness"].default_value = 0.85


def slim(p, drop=(), remap=None):
	"""Drop the faces of some materials and merge others, so a piece carries fewer triangles and fewer material classes."""
	remap = remap or {}
	nv, nf, nfm, nuv, mats = [], [], [], [], []
	for f, mi, uv in zip(p.f, p.fm, p.uv):
		name = p.mats[mi]
		if name in drop:
			continue
		name = remap.get(name, name)
		if name not in mats:
			mats.append(name)
		i = len(nv)
		nv.extend(p.v[k] for k in f)
		nf.append(tuple(range(i, i + len(f))))
		nfm.append(mats.index(name))
		nuv.append(uv if name not in remap.values() or uv is None or p.mats[mi] == name else None)
	p.v, p.f, p.fm, p.uv, p.mats = nv, nf, nfm, nuv, mats
	return p


def royal_tower():
	"""Over the royal box, placed at GATE_A + pi: two tall towers, a glazed screen wall with a stepped crest (no disc: it sat
	under the king's halo at half lap), a tall red canopy thrown forward from it and three long banners."""
	p = P("KingV4RoyalTower")
	x = R_WALL + 52.0
	for s in (-1, 1):
		v.tower(p, x, s * 33.0, 22.0, 26.0, 170.0)
		p.box((0.7, 0.7, 26), (x, s * 33.0, 183), "gold2")
		p.face([(x, s * 33.0 + 0.4, 196), (x, s * 33.0 + 0.4, 186), (x - 1, s * 33.0 + 17, 189.5)], "banner")
		c.fire_bowl(p, (x - 16.5, s * 33.0, 60.0), 1.6)
		p.box((5, 5, 60), (x - 16.5, s * 33.0, 30), "sand")
	p.box((10.0, 44.0, 132.0), (x + 4, 0, 66.0), "masonry")
	p.box((10.6, 44.0, 30.0), (x + 4, 0, 112.0), "glazed")
	for k, wd in enumerate((44.0, 33.0, 22.0, 11.0)):  # the stepped crest
		p.box((10.0, wd, 7.0), (x + 4, 0, 135.5 + k * 7.0), "sandHi" if k % 2 == 0 else "sand")
		p.box((10.6, wd, 0.8), (x + 4, 0, 138.6 + k * 7.0), "gold")
	# the canopy: red and dark red cloth from the screen wall out over the box, sagging, gold fringe, on two gold poles
	x0, x1, z0, z1, hw, n = x - 1.2, x - 34.0, 96.0, 84.0, 21.0, 6
	for k in range(6):
		ya, yb = -hw + k * 2 * hw / 6, -hw + (k + 1) * 2 * hw / 6
		for j in range(n):
			f0, f1 = j / n, (j + 1) / n
			xa, xb = x0 + (x1 - x0) * f0, x0 + (x1 - x0) * f1
			za, zb = z0 + (z1 - z0) * f0 - 4.0 * math.sin(math.pi * f0), z0 + (z1 - z0) * f1 - 4.0 * math.sin(math.pi * f1)
			p.face([(xa, ya, za), (xb, ya, zb), (xb, yb, zb), (xa, yb, za)], "banner" if k % 2 == 0 else "banner2")
	for k in range(7):
		y = -hw + k * 2 * hw / 6
		p.face([(x1, y - 3.4, z1), (x1, y + 3.4, z1), (x1 - 0.3, y, z1 - 5.0)], "gold")
	for s in (-1, 1):
		p.box((0.8, 0.8, 26.0), (x1, s * hw, z1 - 13.0), "gold2")
		p.box((1.5, 1.5, 1.5), (x1, s * hw, z1 + 0.6), "goldHi")
	for yb, bw, ln in ((0.0, 6.0, 40.0), (-14.5, 4.0, 30.0), (14.5, 4.0, 30.0)):  # three banners on the screen wall, under the canopy
		xb0, zt = x - 1.5, 80.0
		p.beam((xb0, yb - bw - 0.8, zt), (xb0, yb + bw + 0.8, zt), 0.8, "gold")
		for j in range(5):
			f0, f1 = j / 5, (j + 1) / 5
			p.face([(xb0 - 0.5 * math.sin(f0 * 4) * f0, yb - bw, zt - ln * f0), (xb0 - 0.5 * math.sin(f0 * 4) * f0, yb + bw, zt - ln * f0), (xb0 - 0.5 * math.sin(f1 * 4) * f1, yb + bw, zt - ln * f1), (xb0 - 0.5 * math.sin(f1 * 4) * f1, yb - bw, zt - ln * f1)],
				"bannerTex", [(0, 1 - f0), (1, 1 - f0), (1, 1 - f1), (0, 1 - f1)])
	# glints on the empty throne (one ParticleEmitter in game); the throne's seat is at about r 263, z 32, its sun at z 43.6
	tx, zb = R_WALL - 13.0 + 26.0, 26.0
	for dx, dy, dz, s in ((4.4, 0.0, 17.6, 1.2), (4.6, -3.4, 12.0, 0.7), (2.4, 3.6, 7.6, 0.6), (4.6, 2.6, 15.0, 0.5)):
		for m in (R(0), R(math.pi / 2), R(math.pi / 2, "X")):
			p.obox((s * 3.4, s * 0.25, s * 0.25), T((tx + dx, dy, zb + dz)) @ m, "sparkle")
	return p


def halo_object():
	me = bpy.data.meshes.new("KingHalo")
	s = HALO_R
	me.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
	uv = me.uv_layers.new()
	for li, q in zip(me.polygons[0].loop_indices, [(0, 0), (1, 0), (1, 1), (0, 1)]):
		uv.data[li].uv = q
	me.materials.append(c._mats["halo"])
	ob = bpy.data.objects.new("KingHalo", me)
	ob.visible_shadow = False
	c.COLL.objects.link(ob)
	return ob


def main(rend):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	G.clear()
	G.update(RENDITIONS[rend])
	c.geo()
	c.PAL.update({"sandFlat": "#D9B684"})
	os.makedirs(c.OUT, exist_ok=True)
	scene = bpy.context.scene
	c.COLL = scene.collection
	for lst in (c.REG, c.FIRES, c.PLACED):
		lst.clear()
	c._mats.clear()
	c.tex_mat("masonry", c.tx_masonry(), 32, weather=0.16)
	c.tex_mat("pave", c.tx_pave(), 32, weather=0.12)
	c.tex_mat("laneA", v.tx_lane3(1, "#DCBC90"))
	c.tex_mat("laneB", v.tx_lane3(2, "#C9A476"))
	c.tex_mat("glazed", c.tx_glazed(), 16, rough=0.35)
	c.tex_mat("frieze", c.tx_frieze(), rough=0.35)
	c.tex_mat("meander", c.tx_meander(), rough=0.5)
	c.tex_mat("bannerTex", c.tx_banner(), rough=0.8)
	c.tex_mat("medal", v.tx_medal(), rough=0.5)
	c.tex_mat("startBand", v.tx_start(), rough=0.5)
	soften("medal", "#C4A47A", INLAY_KEEP)
	soften("startBand", "#C4A47A", INLAY_KEEP)
	c.tex_mat("crowd", v.tx_crowd(), rough=0.9)
	c.tex_mat("coins", v.tx_coins3("KingV3Coins", "#9A5A0C", "#F2A616", "#FFD050", 8), 8, rough=0.3, metal=0.55, emit=0.16, weather=0.25)
	c.tex_mat("coinsMid", v.tx_coins3("KingV3CoinsMid", "#7A4408", "#D98A10", "#F2B438", 9), 8, rough=0.36, metal=0.5, emit=0.08, weather=0.25)
	c.tex_mat("coinsDark", v.tx_coins3("KingV3CoinsDark", "#4A2806", "#A8640C", "#CC8A20", 10), 8, rough=0.45, metal=0.45, emit=0.02, weather=0.25)
	c.glow_mat("flame", "#FF7A1E", G["fire"])
	c.glow_mat("flameCore", "#FFD860", G["fire"] * 1.8)
	c.glow_mat("ember", "#FF5A14", G["fire"] * 0.6)
	c.glow_mat("lampGlow", "#FFB040", G["lamp"])
	c.glow_mat("sparkle", "#FFF0B0", 5)
	v.glow_tex_mat("halo", v.radial_image("KingV4Halo", "#FFD470", ring=True, rays=0), HALO_IDLE)
	v.glow_tex_mat("pool", v.radial_image("KingV3Pool", "#FF8A3A"), 1.5)

	c.floor()
	v.lane_detail()
	near = lambda a, ctr, half: abs((a - ctr + math.pi) % math.tau - math.pi) < half - 1e-6
	keep = [k for k in range(SEG) if not near((k + 0.5) * SEG_A, GATE_A, SEG_A)]
	for var in (0, 1):  # bays: no teal or cream cushions; the walk's paving and the niche gold join the palette class
		c.place(slim(v.bay3(var), drop=("teal", "cream"), remap={"pave": "sandHi", "coins": "gold"}), [(k + 0.5) * SEG_A for k in keep if k % 2 == var])
	c.place(c.gate(), [GATE_A])
	for p in c.statues():
		c.place(p, [GATE_A])
	c.place(c.royal_box(), [GATE_A + math.pi])
	c.place(royal_tower(), [GATE_A + math.pi])
	c.place(c.side_portal(), [0.0, math.pi])
	c.place(v.side_tower(), [0.0, math.pi])
	c.place(c.banner_set(), [GATE_A + s * math.radians(d) for d in (27, 63, 99, 135, 165) for s in (-1, 1)])
	c.place(c.stairway(), [GATE_A + math.radians(d) for d in (-18, 18)])
	c.place(c.awning(), [(k + 0.5) * SEG_A for k in keep if k % G["awn_step"] == 1 and not near((k + 0.5) * SEG_A, GATE_A + math.pi, 2 * SEG_A) and min(abs((k + 0.5) * SEG_A - x) for x in (0.0, math.pi, math.tau)) > SEG_A])
	c.place(c.pylon(), [math.radians(45 + 90 * k) for k in range(4)])
	c.inner_court()
	c.outer_court()
	c.backdrop()
	top, foot = c.mound()
	v.shade_gold()
	king = v.King3(top)
	runner_obs = c.runners()
	c.set_spot(king, runner_obs, c.TH0)
	bpy.context.view_layer.update()
	c.checks(top, foot)

	cam = c.setup(scene, king)
	for o in list(scene.collection.objects):
		if o.type == "LIGHT" and o.name.startswith(("KingGlow", "MoundGlint", "FireLight")):
			bpy.data.objects.remove(o)
	n_lights = v.lights(scene, king)
	if G["pools"]:
		bpy.data.objects["Sun"].data.shadow_maximum_resolution = 0.25
		bpy.data.objects["Sun"].data.specular_factor = 0.12
	c.report(rend)
	tris = pieces = 0
	for name, ob, inst, tag in c.REG:
		if tag in ("runner", "king", "overlay"):
			continue
		by = {}
		for tri in ob.data.loop_triangles:
			cls = c.CLASS.get(ob.data.materials[tri.material_index].name, "palette")
			by[cls] = by.get(cls, 0) + 1
		tris += sum(n for k, n in by.items() if k != "fx") * inst
		pieces += sum(1 for k in by if k != "fx") * inst
	print(f"BUDGET rendition {rend}: {tris} mesh triangles (limit {BUDGET[0]}), {pieces} placed mesh pieces (limit {BUDGET[1]}); real point lights {n_lights} plus the sun or moon; halo radius {HALO_R:.0f}, idle {HALO_IDLE}, faded {HALO_FADED}")
	assert tris <= BUDGET[0] and pieces <= BUDGET[1], (tris, pieces)
	halo = halo_object()
	halo_emit = c.bsdf_of(c._mats["halo"]).inputs["Emission Strength"]
	overlay = c.plan_overlay()
	scene.render.image_settings.file_format = "JPEG"
	scene.render.image_settings.quality = 88
	bpy.context.preferences.filepaths.save_version = 0
	if "--save" in c.ARGV:
		bpy.ops.wm.save_as_mainfile(filepath=os.path.join(c.BUILD, f"king_arena_v4{rend.lower()}.blend"))
	want = [a for a in c.ARGV if not a.startswith("--")]
	shots = [(nm, pol(G["R_TOP"] - 30, math.radians(213), G["Z_TOP"] - 4), Vector((30, 46, 14)), fv, o, ln) if nm == "02_wide" else (nm, e, l, fv, o, ln) for nm, e, l, fv, o, ln in c.shots()]
	shots.append(("09_event_cam_halo_faded",) + shots[0][1:])  # the same event shot with the halo in its faded state (portal and beam moves)
	for name, eye, look, fov, ortho, lane in shots:
		if want and not any(w in name for w in want):
			continue
		c.set_spot(king, runner_obs, c.TH0 + (math.pi if "half_lap" in name else 0), lane)
		for o in overlay:
			o.hide_render = not ortho
		halo.hide_render = bool(ortho)
		halo_emit.default_value = HALO_FADED if "faded" in name else HALO_IDLE
		if "dust_ob" in G:
			G["dust_ob"].hide_render = bool(ortho)
		cam.data.type = "ORTHO" if ortho else "PERSP"
		scene.compositing_node_group.nodes["Glare"].inputs["Strength"].default_value = 0 if ortho else 0.4
		if ortho:
			cam.data.ortho_scale = ortho
			cam.location, cam.rotation_euler = eye, (0, 0, 0)
		else:
			c.aim(cam, eye, look, fov)
			v.aim_halo(halo, cam, king)
		scene.render.filepath = os.path.join(c.OUT, f"KingArenaV4{rend}_{name}.jpg")
		bpy.ops.render.render(write_still=True)
		print("SHOT", scene.render.filepath)
