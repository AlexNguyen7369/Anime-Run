# Big Raga's sky arena, Blender remodel, pass 2 (goal blender-redo, deliverable br-arena-raga; after the blind art review of pass 1).
# Drafts and renders only. Built on the pass-1 core (build_raga_arena_v2.py, unchanged): same fixed envelope, same checks, same
# event camera. One thin script per rendition calls main():
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v2_model.py      (once: the approved boss model)
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v3a.py -- [--fast] [--save] [shot name part ...]
#   blender -b --factory-startup -P tools/blender/arena/build_raga_arena_v3b.py -- ...
# Renders: assets/arena_draft/redo_raga/RagaArenaV3<A|B>_<shot>.jpg (quality 88).
# What pass 2 changes (review points 1 to 5):
#   1 the Great Rings and the Hanging Garden swap places (rings 225, garden 270), so the hero spot has the low garden at its
#     right edge; every orb's glow is cut below the seal's;
#   2 separation: colonnade bays lower (50, was 74) and a tone darker, more air between him and the far side; B's sun swung
#     48 degrees so it lights the flank the camera sees;
#   3 Phase 2 as the rule (darkish, no red): A about 35% darker with a navy zenith; B's horizon cooled to violet; the wheel
#     keeps its gold with a little self-glow. The blood-red variant is gone;
#   4 lower frame: a gold key relief on the inner kerb's face and gold studs on its top (inside r 550, off the lane band),
#     lane courses with slabs of varied length, a soft contact shadow under every runner;
#   also: landmarks, arches and islands cast no shadow, so no hard shape crosses the lanes (pass 1 let them);
#   5 clouds: the sea's puffs are fewer, larger, flatter and more displaced, the sea takes no shadows and fades to the horizon.
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_raga_arena_v2 as c  # noqa: E402  (main is not run on import)

P, T, Rm, pol, rgb, hexc, G = c.P, c.T, c.Rm, c.pol, c.rgb, c.hexc, c.G
R_IN, R_OUT, R_COL = c.R_IN, c.R_OUT, c.R_COL

RENDITIONS = {
	"A": dict(
		c.RENDITIONS["A"], title="Olympus noon, pass 2", prefix="RagaArenaV3A", haze=0.000055, orb=0.5,
		p2=((0.3, 0.36, 0.6), 0.85, (0.9, 0.92, 1.0), -0.6), p2_wheel=0.9, sea=("#FFFFFF", "#B9CEF2"), deep="#7FA8E6", far="#BBD6F6",
	),
	"B": dict(
		c.RENDITIONS["B"], title="Last light, pass 2", prefix="RagaArenaV3B", sun=(118, 9.5, 4.2, (1.0, 0.52, 0.24)), orb=1.8, window=5.0, fire=11.0,
		p2=((0.3, 0.3, 0.86), 0.5, (0.72, 0.6, 1.0), -0.1), p2_wheel=1.4, sea=("#E8C0D8", "#8E70B4"),
	),
}
c.RENDITIONS.update(RENDITIONS)
c.LANDMARKS[5], c.LANDMARKS[6] = ("Great Rings", c.lm_armillary), ("Hanging Garden", c.lm_garden)
c.CLASS.update({"contact": "fx"})
c.FX_MATS = c.FX_MATS + ("contact",)


def bay(fx):
	"""The pass-1 bay, lower and a tone darker, so his legs are not lost in a white wall of columns."""
	p = P("RagaColonnade")
	half, h, count, z0 = math.radians(6.2), 50.0, 9, 3.0
	p.arc_box(R_COL - 9, R_COL + 9, z0, z0 + 3, -half - 0.012, half + 0.012, "marble3", 8)
	for k in range(count):
		q = pol(R_COL, -half + 2 * half * k / (count - 1))
		c.column(p, q.x, q.y, z0 + 3, h, 4.2, shaft="marble2", base="marbleLo")
	top = z0 + 3 + h
	p.arc_box(R_COL - 7, R_COL + 7, top, top + 7, -half - 0.012, half + 0.012, "marble3", 8)
	p.arc_box(R_COL - 9, R_COL + 9, top + 7, top + 10, -half - 0.016, half + 0.016, "gold2", 8)
	p.arc_box(R_COL - 6, R_COL + 6, top + 10, top + 14, -half - 0.004, half + 0.004, "marble2", 8)
	for s in (-1, 1):
		q = pol(R_COL - 2, s * (half + math.radians(1.9)))
		c.brazier(p, fx, (q.x, q.y, z0), 1.7)
	return p


c.bay = bay


def kerb_relief():
	"""One 22.5 degree sector: a gold key band standing 0.15 proud of the inner kerb's face (its outer face at r 550, the lane
	band's edge, never past it) and gold studs on the kerb's top."""
	p = P("RagaKerbRelief")
	half, n = math.radians(11.25), 30
	for k in range(n):
		a = -half + (k + 0.5) / n * 2 * half
		with p.push(Rm(a)):
			if k % 2:
				p.box((0.3, 3.4, 0.7), (R_IN - 0.15, 0, 1.95), "gold")
			else:
				p.box((0.3, 3.4, 0.55), (R_IN - 0.15, 0, 0.55), "gold")
			if k % 3 == 0:
				p.box((2.0, 2.0, 0.2), (R_IN - 4, 0, 2.6), "gold2")
	return p


def tx_courses(seed, base, w=512, h=64):
	"""A lane course with slabs of varied length: quiet tones, thin joints, a faint worn line down the middle."""
	rng = np.random.default_rng(seed)
	img = np.ones((h, w, 3)) * hexc(base)
	for row in range(2):
		x = 0
		while x < w:
			ln = int(rng.choice([28, 44, 64, 92]))
			img[row * h // 2 : (row + 1) * h // 2, x : x + ln] += rng.uniform(-0.03, 0.03)
			img[row * h // 2 : (row + 1) * h // 2, x : x + 1] -= 0.07
			x += ln
		img[row * h // 2] -= 0.07
	V = np.arange(h)[:, None]
	img -= (np.exp(-(((V - h / 2) / (h * 0.16)) ** 2)) * 0.012)[..., None]
	return c.np_image("TxCourse" + str(seed), img)


def emission_cloud(name, top, side, far):
	"""Shadeless cloud for the sea: bright on top, a cooler tone on its sides, fading to the horizon colour with distance."""
	m = bpy.data.materials.new(name)
	nt = m.node_tree
	out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
	for lk in list(nt.links):
		nt.links.remove(lk)
	geo, sep, up, mx, ln, mr, fog, em = (nt.nodes.new(k) for k in ("ShaderNodeNewGeometry", "ShaderNodeSeparateXYZ", "ShaderNodeMapRange", "ShaderNodeMix", "ShaderNodeVectorMath", "ShaderNodeMapRange", "ShaderNodeMix", "ShaderNodeEmission"))
	up.inputs["From Min"].default_value, up.inputs["From Max"].default_value = -0.1, 0.9
	mx.data_type = fog.data_type = "RGBA"
	ln.operation = "LENGTH"
	mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = 1400.0, 9000.0
	nt.links.new(geo.outputs["Normal"], sep.inputs[0])
	nt.links.new(sep.outputs["Z"], up.inputs["Value"])
	nt.links.new(up.outputs["Result"], mx.inputs["Factor"])
	nt.links.new(geo.outputs["Position"], ln.inputs[0])
	nt.links.new(ln.outputs["Value"], mr.inputs["Value"])
	nt.links.new(mr.outputs["Result"], fog.inputs["Factor"])
	nt.links.new(mx.outputs["Result"], fog.inputs["A"])
	nt.links.new(fog.outputs["Result"], em.inputs["Color"])
	nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
	for sock, col in ((mx.inputs["A"], side), (mx.inputs["B"], top), (fog.inputs["B"], far)):
		sock.default_value = rgb(col)
		G["graded"].append((sock, rgb(col)))
	c._mats[name] = m
	return m


def big_puffs(name, blobs, material):
	bm = bmesh.new()
	for cv, r, squash in blobs:
		ret = bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
		off = Vector((cv.x * 0.0031, cv.y * 0.0027, 0.5))
		for v in ret["verts"]:
			d = v.co.copy()
			k = 1 + 0.32 * noise.noise(d * 1.3 + off) + 0.14 * noise.noise(d * 3.4 + off) + 0.05 * noise.noise(d * 8.0 + off)
			v.co = cv + Vector((d.x * r * k, d.y * r * k, d.z * r * squash * k))
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	me.materials.append(c._mats[material])
	me.shade_smooth()
	ob = bpy.data.objects.new(name, me)
	c.COLL.objects.link(ob)
	c.REG.append((name, ob, 1, "cloud", 1))
	c.PUFFS[0] += len(blobs)


def set_phase(scene, boss, phase, below=0.0):
	"""1: the profile as drawn. 2: the rule, darkish with no red tint, boss 1.25 x, the wheel's gold kept bright."""
	az, el, energy, col = G["sun"]
	tint, k, scol, ev = ((1, 1, 1), 1.0, col, 0.0) if phase == 1 else G["p2"]
	G["tint"].default_value = tuple(tint) + (1,)
	G["sun_ob"].data.energy, G["sun_ob"].data.color = energy * k, scol
	scene.view_settings.exposure = G["exposure"] + ev
	ec = rgb(G["cloud_emit"][0])
	c.bsdf_of(c._mats["cloud"]).inputs["Emission Color"].default_value = tuple(ec[i] * tint[i] for i in range(3)) + (1,)
	for sock, base in G["graded"]:
		sock.default_value = tuple(base[i] * tint[i] for i in range(3)) + (1,)
	if "air" in G:
		vs = next(n for n in G["air"].data.materials[0].node_tree.nodes if n.type == "VOLUME_SCATTER")
		vs.inputs["Color"].default_value = tuple(G["haze_col"][i] * tint[i] ** 0.5 for i in range(3)) + (1,)
	c.bsdf_of(c._mats["sealGlow"]).inputs["Emission Strength"].default_value = G["seal"] * (1 if phase == 1 and not below else 4)
	G["wheel_emit"].default_value = 0.0 if phase == 1 else G["p2_wheel"]
	boss.pose(1.0 if phase == 1 else c.GROWTH, below)


c.set_phase = set_phase
_shots = c.shots
c.shots = lambda: [s for s in _shots() if "02b" not in s["name"]]


def extend(stage, ctx):
	if stage == "materials":
		G["graded"] = []
		for name, seed, base in (("laneA", 21, "#EFEBE2"), ("laneB", 22, "#E3DCCD")):
			tex = next(n for n in c._mats[name].node_tree.nodes if n.type == "TEX_IMAGE")
			tex.image = tx_courses(seed, base)
		emission_cloud("cloudSea", G["sea"][0], G["sea"][1], G["far"])
		c.glow_mat("contact", "#000000", 0.0, 0.42)
		deep = c._mats["cloudDeep"]  # the sheet: no shadows on it, and the horizon fog starts sooner
		db = c.bsdf_of(deep)
		for lk in list(deep.node_tree.links):
			if lk.to_socket == db.inputs["Base Color"]:
				deep.node_tree.links.remove(lk)
		db.inputs["Base Color"].default_value = (0, 0, 0, 1)
		db.inputs["Emission Strength"].default_value = 1.0
		mr = next(n for n in deep.node_tree.nodes if n.type == "MAP_RANGE")
		mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = 1400.0, 9000.0
		mx = next(n for n in deep.node_tree.nodes if n.type == "MIX")
		for key in ("A", "B"):
			G["graded"].append((mx.inputs[key], tuple(mx.inputs[key].default_value)))
	elif stage == "built":
		c.place(kerb_relief(), [math.radians(22.5 * k + 11.25) for k in range(16)])
		# the sea's puffs again: fewer, larger, flatter
		for i, row in enumerate(c.REG):
			if row[0] == "RagaCloudSeaPuffs":
				c.PUFFS[0] -= len(row[1].data.vertices) // 162  # 162 vertices a pass-1 puff
				bpy.data.objects.remove(row[1])
				del c.REG[i]
				break
		rng = random.Random(31)
		sea = []
		for k in range(46):
			a, r = rng.uniform(0, math.tau), 500 + 8500 * rng.random() ** 1.5
			s = rng.uniform(420, 760) * (1 + r / 5000)
			sea.append((pol(r, a, -720 + s * 0.05), s, 0.2))
		big_puffs("RagaCloudSeaPuffs", sea, "cloudSea")
		for name in ("RagaCloudBank",):  # the horizon bank joins the fog
			ob = bpy.data.objects.get(name)
			ob.data.materials[0] = c._mats["cloudSea"]
		for o in bpy.data.objects:  # landmarks and arches cast no shadow (CastShadow off in game), so none falls across the lanes
			if o.name.startswith(("RagaLm", "RagaArch", "RagaWingPylon", "RagaIsland")):
				o.visible_shadow = False
		wheel = next(o for o in ctx["boss"].meshes if o.name.startswith("Wheel"))
		wm = wheel.data.materials[0].copy()
		wheel.data.materials[0] = wm
		wb = c.bsdf_of(wm)
		tex = next(n for n in wm.node_tree.nodes if n.type == "TEX_IMAGE")
		wm.node_tree.links.new(tex.outputs["Color"], wb.inputs["Emission Color"])
		G["wheel_emit"] = wb.inputs["Emission Strength"]
		G["contacts"] = []
		for _ in ctx["runners"]:  # a soft dark patch under each runner (a decal or the engine's own shadow in game)
			p = P("RunnerContact")
			p.cyl(1.7, 0.0, (0, 0, 0.07), "contact", n=14, caps=False, r2=0.0)
			p.cyl(2.5, 0.0, (0, 0, 0.06), "contact", n=14, caps=False, r2=0.0)
			G["contacts"].append(c.place(p, tag="fx")[0])
	elif stage == "shot":
		for ob, run in zip(G["contacts"], ctx["runners"]):
			ob.matrix_world = run.matrix_world
			ob.hide_render = bool(ctx["shot"].get("ortho"))


def main(rend):
	c.main(rend, extend)
