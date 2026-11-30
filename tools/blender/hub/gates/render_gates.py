"""Review renders of the Sakura Dojo Hub gates (pagoda.py, terraces.py). Owner review round: no export, no upload.
Headless: blender -b --factory-startup -P tools/blender/hub/gates/render_gates.py -- [pagoda] [boss] [world] [stats]
  pagoda  hero 3/4 from the carpet side, front, side, scale (5-stud capsules), turntable, World 2 hero and front;
          every view with the gyro rings in the opening (read-only, from tools/blender/portals/race_start.py)
  boss    the Boss Gate terrace with the approved gate: hero closed and open, front, side, scale, turntable, World 2
  world   the World Portal terrace with the approved gate: hero locked and open, front, side, scale, turntable, World 2
          (the cyan return gate)
  stats   numbers only (also printed by every other mode)
Writes assets/hub_pieces/gates/<piece>/*.jpg and assets/hub_pieces/gates/stats.json.
Context (Ctx_*: ground, carpet, start pad, road stand-in) and the dressing-kit copies are not part of any gate mesh.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "dressing"))
import hubkit as hk  # noqa: E402
import render_dressing as rd  # noqa: E402
import pagoda  # noqa: E402
import terraces  # noqa: E402

bp = hk.bp
OUT = os.path.join(hk.ROOT, "assets", "hub_pieces", "gates")
TMP = os.path.join(hk.ROOT, "build", "hub_pieces")
BUDGET = 26000  # gates, proposed


def row(m, label):
	lo, hi = hk.bounds(m)
	s = hi - lo
	print("PIECE %-22s %5.1f x %5.1f x %5.1f  z %.1f..%.1f  tris %6d  colours %2d  glow %s" % (label, s.x, s.y, s.z, lo.z, hi.z, hk.tris(m), len(hk.body_colours(m)), hk.glow_parts(m)))
	return {"Size": [round(s.x, 1), round(s.y, 1), round(s.z, 1)], "Box": [[round(v, 1) for v in lo], [round(v, 1) for v in hi]], "Tris": hk.tris(m), "Colours": hk.body_colours(m), "Glow": hk.glow_parts(m)}


def stats():
	hk.use_world(1)
	out = {}
	p, fx = pagoda.build()
	out["RaceStartPagoda"] = dict(row(p, "RaceStartPagoda"), Fx=[{"Name": n, "At": list(a), "Note": t} for n, a, t in fx])
	g = sum(hk.tris(x) for x in pagoda.gyro_meshes())
	print("CONTEXT gyro rings (approved portal motion pieces, not this set): %d tris" % g)
	for key, make in (("BossTerrace", terraces.boss_terrace), ("WorldPortalTerrace", terraces.world_terrace)):
		m, fx, place, foot = make()
		out[key] = dict(row(m, key), Fx=[{"Name": n, "At": list(a), "Note": t} for n, a, t in fx], Placements=[list(q) for q in place], StairFoot=round(foot, 1))
	ours = sum(v["Tris"] for v in out.values())
	appr = {}
	for key, m in (("BossGateClosed", terraces.boss_gate(True)), ("BossGateOpen", terraces.boss_gate(False)), ("WorldGateLocked", terraces.world_gate(True)), ("WorldGateOpen", terraces.world_gate(False))):
		appr[key] = row(m, key + " (approved)")
	print("TOTAL this set %d tris of %d (proposed); with the approved gates on the terraces (closed/locked meshes) %d" % (ours, BUDGET, ours + appr["BossGateClosed"]["Tris"] + appr["WorldGateLocked"]["Tris"]))
	pal = sorted({c for v in out.values() for c in v["Colours"]})
	print("PALETTE this set %d colours" % len(pal))
	os.makedirs(OUT, exist_ok=True)
	with open(os.path.join(OUT, "stats.json"), "w") as f:
		json.dump({"Pieces": out, "Approved": {k: {"Tris": v["Tris"], "Size": v["Size"]} for k, v in appr.items()}, "GyroTris": g, "TotalTris": ours, "Budget": BUDGET, "Palette": pal}, f, indent=1)


def kit_copy(key, x, y, z=0.0, yaw=0.0):
	return rd.place(key, Matrix.Translation(Vector((x, y, z))) @ Matrix.Rotation(yaw, 4, "Z"), with_fx=False)


def ctx_paving(r=70, y0=0.0):
	bp.PAL["ctx_pave"], bp.PAL["ctx_pave2"] = "#E6CFC4", "#D9C0B5"
	c = hk.M("Ctx_Paving")
	n = int(r / 6)
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			if math.hypot(i * 6, j * 6) < r:
				c.box((5.9, 5.9, 0.1), (i * 6, y0 + j * 6, 0.05), "ctx_pave" if (i + j) % 2 else "ctx_pave2")
	c.build(bpy.context.scene.collection)


def gyro(col):
	for g in pagoda.gyro_meshes():
		g.build(col)


def sign(world):
	s = pagoda.SIGN
	hk.label(s["Text"], s["At"], size=s["Size"], colour="#F2C14A", rot=(math.radians(90), 0, 0), name="Sign_RaceStart")


def pagoda_scene(world, context="full"):
	"""context: full (carpet, pad, road, lanterns, trees, bushes), carpet (no kit copies) or none."""
	sc, cam = hk.scene(world)
	m, fx = pagoda.build()
	m.build(sc.collection)
	hk.lamp_lights(m, Matrix.Identity(4))
	gyro(sc.collection)
	sign(world)
	if context in ("full", "carpet"):
		ctx_paving(64, -30)
		bp.PAL["ctx_road"], bp.PAL["ctx_padgold"] = "#8E8A92", "#E8B23C"
		c = hk.M("Ctx_CarpetPadRoad")
		c.box((14, 54, 0.14), (0, -33, 0.07), "h_red")  # the red carpet (another set's piece) up to the gate's front
		for s in (-1, 1):
			c.box((0.5, 54, 0.16), (s * 6.1, -33, 0.08), "h_gold")
		c.box((16, 16, 0.3), (0, 15, 0.15), "ctx_padgold")  # the start pad, 15 studs behind the gate (hub draft)
		c.box((22, 60, 0.2), (0, 52, 0.1), "ctx_road")  # Track 1 beyond the pad (stand-in)
		c.local = Matrix.Translation((0, 0, 0.17)) @ Matrix.Rotation(math.pi / 2, 4, "X")
		for y in (-50, -34, -18):
			c.local = Matrix.Translation((0, y, 0.17)) @ Matrix.Rotation(math.pi / 2, 4, "X")
			hk.sakura_crest(c, (0, 0), 2.2, 0.0, petal="h_pink3", centre="h_gold", depth=0.06)
		c.local = Matrix.Identity(4)
		c.build(sc.collection)
	if context == "full":
		for y in (-14, -30, -46):
			for s in (-1, 1):
				kit_copy("StoneLanternA", s * 9.5, y)
		for s in (-1, 1):
			kit_copy("SakuraTreeA" if s < 0 else "SakuraTreeC", s * 32, -14, 0, 0.7 * s)
			kit_copy("SakuraBushB", s * 13.5, -10, 0, 0.3)
			kit_copy("SakuraBushA", s * 14.5, -20.5, 0, 1.2)
			kit_copy("SakuraBushC", s * 26.5, -4.0, 0, 0.2)
			kit_copy("FlowerBed", s * 17.5, -27, 0, 0.0)
	return sc, cam, m


def capsules(spots):
	for k, p in enumerate(spots):
		hk.capsule(p, name="Player%d" % k)


def turntable(sc, cam, lo, hi, path):
	sc.render.resolution_x, sc.render.resolution_y = 800, 450
	shots = []
	for k, deg in enumerate((-35, 55, 145, 235)):
		a = math.radians(deg)
		eye, look = hk.frame(lo, hi, (math.sin(a), -math.cos(a), 0.35), fov=35, pad=1.0)
		hk.aim(cam, eye, look, 35)
		p = os.path.join(TMP, "turn_%s_%d.jpg" % (os.path.basename(path), k))
		hk.shoot(p)
		shots.append(p)
	hk.tile(shots, path)
	sc.render.resolution_x, sc.render.resolution_y = 1600, 900


def do_pagoda():
	d = os.path.join(OUT, "RaceStartPagoda")
	for world in (1, 2):
		sc, cam, m = pagoda_scene(world)
		w = "" if world == 1 else "_w2"
		hk.aim(cam, (-36, -66, 14), (0, -2, 17), 42)
		hk.shoot(os.path.join(d, "pagoda%s_hero.jpg" % w))
		hk.aim(cam, (0, -74, 13), (0, 0, 18), 38)
		hk.shoot(os.path.join(d, "pagoda%s_front.jpg" % w))
		if world == 2:
			continue
		sc, cam, m = pagoda_scene(1, "carpet")
		hk.aim(cam, (74, -6, 13), (0, 0, 17), 38)
		hk.shoot(os.path.join(d, "pagoda_side.jpg"))
		hk.aim(cam, (20, 64, 22), (0, 0, 15), 40)
		hk.shoot(os.path.join(d, "pagoda_back.jpg"))
		capsules([(-3.5, -1.0, 0), (2.0, 1.5, 0), (-7.5, -9.0, 0), (5.0, -12.0, 0)])
		hk.label("5-stud players", (8.5, -13.5, 0.1), size=1.0, rot=(math.radians(60), 0, 0))
		hk.aim(cam, (-17, -36, 6.5), (0, 0, 11), 50)
		hk.shoot(os.path.join(d, "pagoda_scale.jpg"))
	sc, cam, m = pagoda_scene(1, "none")
	lo, hi = hk.bounds(m)
	turntable(sc, cam, lo, hi, os.path.join(d, "pagoda_turntable.jpg"))


def terrace_scene(kind, world, gate_state):
	sc, cam = hk.scene(world)
	if kind == "boss":
		m, fx, place, foot = terraces.boss_terrace()
		top = terraces.BOSS["TOP"]
		g = terraces.boss_gate(gate_state)
	else:
		m, fx, place, foot = terraces.world_terrace()
		top = terraces.WORLD["TOP"]
		g = terraces.world_gate(gate_state, world)
	ctx_paving(52, -18)
	m.build(sc.collection)
	g.matrix = Matrix.Translation((0, 0, top))
	g.build(sc.collection)
	for n, a, _ in fx:
		rd.fx_standin(n, a)
		hk.point_light(a, "#B45CFF", 120 if world == 1 else 220, 0.5)
	for key, x, y, z, yaw in place:
		kit_copy(key, x, y, z, yaw)
	return sc, cam, m, g, foot, top


def do_terrace(kind):
	name = {"boss": "BossTerrace", "world": "WorldPortalTerrace"}[kind]
	d = os.path.join(OUT, name)
	states = (("closed", True), ("open", False)) if kind == "boss" else (("locked", True), ("open", False))
	def box(m, g, top):
		lo, hi = hk.bounds(m)
		glo, ghi = hk.bounds(g)
		return Vector((min(lo.x, glo.x), min(lo.y, glo.y), 0)), Vector((max(hi.x, ghi.x), max(hi.y, ghi.y), ghi.z + top))

	hero = (-0.5, -0.85, 0.36)
	for tag, state in states:
		sc, cam, m, g, foot, top = terrace_scene(kind, 1, state)
		lo, hi = box(m, g, top)
		hk.aim(cam, *hk.frame(lo, hi, hero, fov=40, pad=0.82), 40)
		hk.shoot(os.path.join(d, "%s_hero_%s.jpg" % (kind, tag)))
		if tag != states[0][0]:
			continue
		hk.aim(cam, *hk.frame(lo, hi, (0, -1, 0.1), fov=40, pad=0.9), 40)
		hk.shoot(os.path.join(d, "%s_front.jpg" % kind))
		hk.aim(cam, *hk.frame(lo, hi, (1, -0.15, 0.12), fov=40, pad=0.9), 40)
		hk.shoot(os.path.join(d, "%s_side.jpg" % kind))
		turntable(sc, cam, lo, hi, os.path.join(d, "%s_turntable.jpg" % kind))
		c = terraces.BOSS if kind == "boss" else terraces.WORLD
		y_on = -c["D"] / 2 - 4.0  # a player on the stairs
		z_on = c["TOP"] / c["STEPS"] * (c["STEPS"] - math.floor(4.0 / terraces.RUN))
		capsules([(-2.0, foot - 3.0, 0), (1.5, y_on, z_on), (-4.0, -c["D"] / 2 + 1.2, top), (8.0, foot - 2.0, 0)])
		hk.label("5-stud players", (8.0, foot - 4.5, 0.1), size=1.0, rot=(math.radians(60), 0, 0))
		hk.aim(cam, (-30, foot - 38, 15), (0, -10, 10), 50)
		hk.shoot(os.path.join(d, "%s_scale.jpg" % kind))
	sc, cam, m, g, foot, top = terrace_scene(kind, 2, states[0][1] if kind == "boss" else False)
	lo, hi = box(m, g, top)
	hk.aim(cam, *hk.frame(lo, hi, hero, fov=40, pad=0.82), 40)
	hk.shoot(os.path.join(d, "%s_w2_hero.jpg" % kind))


def main():
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	os.makedirs(TMP, exist_ok=True)
	stats()
	if "pagoda" in argv:
		do_pagoda()
	if "boss" in argv:
		do_terrace("boss")
	if "world" in argv:
		do_terrace("world")


if __name__ == "__main__":
	main()
