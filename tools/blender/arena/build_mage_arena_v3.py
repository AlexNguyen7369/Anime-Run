# The Elf Mage's colosseum remodel, pass 2 (after the blind review of 2026-11-29: "iterate, one short pass"). Built on the unchanged
# pass-1 build (build_mage_arena_v2.py: geometry, textures, checks and the rules it keeps). One thin script per rendition:
#   blender -b --factory-startup -P tools/blender/arena/build_mage_arena_v3a.py -- [--fast] [shot name part ...]   A amber dusk
#   ..._v3b.py   B twilight bloom        ..._v3c.py   C A's light with B's meadow
# Renders: assets/arena_draft/redo_mage/MageArenaV3<A|B|C>_<shot>.jpg. Counts: build/arena/mage_arena_v2_p2<a|b|c>_report.json.
# What changes, by review point:
#   1 no sun or moon through the dome: one shadowless-on-the-lanes spot from the open top whose pool ends at radius 62, inside the lanes
#   2 a cool rim spot from behind and above her, a key from the front; the two torches behind her (247.5 and 292.5) and their cards halved
#   3 lane courses with worn tone variation and soft dark slab edges; the walkway's diamond border at a third of its contrast
#   4 the dome is whole over the breach and the windows are dimmer, so she stands against dark dome from behind too; her hair, tails
#     and staff glow a little and the staff head carries a small light
#   5 A and C: lantern clusters about 2 studs high with a warm pool instead of candle dots. B: no flowers inside radius 70, half the
#     motes, no stars in the lower 42% of the dome, floor 15% lighter
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_mage_arena_v2 as c  # noqa: E402

G = c.G
R_WALK, STAND_RISE, R_WALL = c.R_WALK, c.STAND_RISE, c.R_WALL
DIM_PILLARS = (math.radians(247.5), math.radians(292.5))  # behind her in the hero shot
POOL_R = 62.0  # the light pool's edge on the floor: inside the lane ring (70)

RENDITIONS = {
	"A": dict(c.RENDITIONS["A"], title="Amber dusk, pass 2", warm=True, lantern=True, meadow=False, floor_k=1.0, star_from=0.16, motes=110, amb_s=0.82, pool_w=1050000, glass_s=1.5, exposure=0.3),
	"B": dict(c.RENDITIONS["B"], title="Twilight bloom, pass 2", warm=False, lantern=False, meadow=True, floor_k=1.15, star_from=0.42, motes=100, amb_s=0.74, pool_w=800000, glass_s=1.6, star_glow=0.5, exposure=0.42),
	"C": dict(c.RENDITIONS["A"], title="Amber dusk with the meadow", warm=True, lantern=True, meadow=True, flowers=True, floor_k=1.0, star_from=0.16, motes=110, amb_s=0.82, pool_w=1050000, glass_s=1.5, exposure=0.3),
}
c.CLASS.update({"poolDim": "fx", "poolLantern": "fx", "staffGlow": "fx"})


def lighter(h, k):
	return "#" + "".join(f"{min(255, round(v * 255 * k)):02X}" for v in c.hexc(h))


def tx_lane3(seed, base):
	"""A lane course, 16 by 8: slabs with a worn tone each, soft dark edges, a paler running line, large slow mottling. Still low
	contrast (about 12% end to end): strike marks land here."""
	px = 16
	rng = np.random.default_rng(seed + 100)
	U, V = c.grid(16, 8, px)
	img = np.tile(c.hexc(base), U.shape + (1,)) * (1 + rng.normal(0, 0.018, U.shape))[..., None]
	for row in range(2):
		for col in range(-1, 3):
			x0 = col * 8 + row * 4
			sel = (V >= row * 4) & (V < row * 4 + 4) & (U >= x0) & (U < x0 + 8)
			img[sel] *= rng.uniform(0.89, 1.08) * np.array([1.0, rng.uniform(0.98, 1.01), rng.uniform(0.95, 1.03)])
			dx = np.minimum(np.abs(U - x0), np.abs(U - x0 - 8))
			dy = np.minimum(np.abs(V - row * 4), np.abs(V - row * 4 - 4))
			edge = np.exp(-np.minimum(dx, dy) / 0.45)
			img[sel] *= (1 - 0.13 * edge[sel])[..., None]
	img *= (0.90 + 0.20 * c.fbm(U / 16, V / 8, seed + 40, 3, 2))[..., None]
	img *= (1 + 0.04 * np.exp(-((V - 4) ** 2) / 2.5))[..., None]
	for _ in range(3):
		c.crack(img, rng, px, rng.uniform(0, 16), rng.uniform(0, 8), rng.uniform(2, 5), 0.8)
	return c.np_image(f"MageV3Lane{seed}", img)


def soft_ring(base, width, rows, seed):
	"""The walkway's courses with its diamond border at a third of the pass-1 contrast (it lies beside lane 7)."""
	keep = c.PAL["pale2"]
	c.PAL["pale2"] = lighter(base, 1.14)
	try:
		return c.tx_ring(base, width, rows, seed, border=True)
	finally:
		c.PAL["pale2"] = keep


def dome_images():
	"""Pass 1's dome; the glowing star mask is cut below star_from of the dome's height (the band behind her head)."""
	di, dm = c.tx_dome()
	w, h = dm.size
	px = np.empty(w * h * 4, np.float32)
	dm.pixels.foreach_get(px)
	px = px.reshape(h, w, 4)
	v = ((np.arange(h) + 0.5) / h)[:, None, None]
	px[..., :3] *= np.clip((v - G["star_from"]) / 0.2, 0, 1)
	dm.pixels.foreach_set(px.ravel())
	dm.pack()
	return di, dm


def lanterns():
	"""A and C: three iron lanterns on the first stand, 1.3 to 1.9 studs high (top 3.3, under the lane-7 sight line), with a warm
	pool on the stand and the walkway (baked light). Glow only, no lights."""
	p = c.P("Lanterns")
	for x, y, h in ((R_WALK + 4.6, -2.4, 1.9), (R_WALK + 5.6, 1.5, 1.5), (R_WALK + 4.4, 3.8, 1.3)):
		z0 = STAND_RISE
		p.box((1.2, 1.2, 0.25), (x, y, z0 + 0.12), "iron", skip=(4,))
		p.box((0.78, 0.78, h - 0.6), (x, y, z0 + 0.25 + (h - 0.6) / 2), "lanternGlow", skip=(4, 5))
		for sx in (-1, 1):
			for sy in (-1, 1):
				p.box((0.14, 0.14, h - 0.6), (x + sx * 0.45, y + sy * 0.45, z0 + 0.25 + (h - 0.6) / 2), "iron", skip=(4, 5))
		p.box((1.15, 1.15, 0.18), (x, y, z0 + h - 0.26), "iron")
		p.cyl(0.62, 0.36, (x, y, z0 + h - 0.17), "bronze", n=4, r2=0.0, caps=False)
	c.pool_card(p, [(R_WALK - 7, -10, 0.56), (R_WALK + 0.69, -10, 0.56), (R_WALK + 0.69, 10, 0.56), (R_WALK - 7, 10, 0.56)], "poolLantern")
	c.pool_card(p, [(R_WALK + 0.71, -10, STAND_RISE + 0.06), (R_WALK + 9.5, -10, STAND_RISE + 0.06), (R_WALK + 9.5, 10, STAND_RISE + 0.06), (R_WALK + 0.71, 10, STAND_RISE + 0.06)], "poolLantern")
	return p


def pillar_dim():
	p = c.pillar()
	p.name = "PillarDim"
	p.mats = ["poolDim" if m == "pool" else m for m in p.mats]
	return p


def breach3():
	"""Pass 1's breach with the frieze and cornice still spanning it, so the dome above is whole and dark."""
	p = c.breach()
	ah = c.BREACH_HW / R_WALL
	c.wall_bands(p, -ah, ah, zmin=57.0)
	return p


def dome3():
	keep = c.BREACH_HW
	c.BREACH_HW = -10.0  # no gap in the dome over the breach
	try:
		return c.dome()
	finally:
		c.BREACH_HW = keep


def motes3():
	p = c.P("Motes")
	rng = random.Random(33)
	for _ in range(G["motes"]):
		r, a, z = 163 * math.sqrt(rng.random()), rng.uniform(0, math.tau), rng.uniform(1.5, 70)
		s = rng.uniform(0.04, 0.1)
		if r > 100 and z < 30:
			continue
		q = c.pol(r, a, z)
		p.cyl(s, s * 1.4, (q.x, q.y, q.z), "mote", n=3, r2=0.0)
	return p


def outline(mage):
	"""Her hair, tails and staff glow a little more than her body (their own material copy), and the staff head carries a small glow
	and light, so her outline holds from behind. An effect on the boss: rule item."""
	head = None
	for o in mage.meshes:
		if o.name.startswith(("Head", "Tail", "Staff")):
			for slot in o.material_slots:
				m = slot.material.copy()
				c.bsdf_of(m).inputs["Emission Strength"].default_value = 0.5
				slot.material = m
		if o.name.startswith("Staff"):
			pts = [o.matrix_world @ v.co for v in o.data.vertices]
			top = max(pts, key=lambda q: q.z)
			near = [q for q in pts if (q - top).length < 6]
			head = sum(near, Vector()) / len(near)
	p = c.P("StaffGlow")
	p.blob(1.5, tuple(head), "staffGlow", squash=1.0, jitter=0.0, sub=1, flat=False)
	c.place(p, tag="fx")
	return head


def relight(scene, staff):
	"""Pass 1's lights without the sun, the two torches behind her halved, and four lights for her: pool, key, rim, staff. 12 in all."""
	bpy.data.objects.remove(bpy.data.objects["Sun"])
	for o in [o for o in bpy.data.objects if o.name.startswith("MageGlow")]:
		bpy.data.objects.remove(o)
	n = 0
	for o in bpy.data.objects:
		if o.name.startswith("TorchLight"):
			n += 1
			a = math.atan2(o.location.y, o.location.x) % math.tau
			if any(abs(a - d) < 0.05 for d in DIM_PILLARS):
				o.data.energy *= 0.5

	def spot(name, loc, at, col, w, size, blend, vol, shadow=True):
		lt = bpy.data.objects.new(name, bpy.data.lights.new(name, "SPOT"))
		lt.location = loc
		lt.rotation_euler = (Vector(at) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
		lt.data.color, lt.data.energy, lt.data.spot_size, lt.data.spot_blend, lt.data.shadow_soft_size = col, w, size, blend, 5.0
		lt.data.volume_factor, lt.data.use_shadow = vol, shadow
		scene.collection.objects.link(lt)

	sun_col = G["sun"][3]
	spot("PoolSpot", (0, 0, 150), (0, 0, 0), sun_col, G["pool_w"], 2 * math.atan(POOL_R / 150), 0.45, 0.0)
	key = bpy.data.objects["MageKey"]
	key.data.energy *= 0.8
	spot("MageRim", (0, -40, 118), (0, 0, 40), (0.72, 0.84, 1.0), G["boss_key"] * 9, math.radians(34), 0.5, 0.0)
	lt = bpy.data.objects.new("StaffLight", bpy.data.lights.new("StaffLight", "POINT"))
	lt.location = staff
	lt.data.color, lt.data.energy, lt.data.shadow_soft_size, lt.data.use_shadow, lt.data.volume_factor = (0.8, 0.9, 1.0), 9000, 2.0, False, 0.0
	scene.collection.objects.link(lt)
	G["real_lights"] = n + 4
	assert G["real_lights"] <= c.MAX_LIGHTS, G["real_lights"]


def main(rend):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	G.clear()
	G.update(RENDITIONS[rend])
	c.PAL.update(G.get("pal", {}))
	os.makedirs(c.OUT, exist_ok=True)
	os.makedirs(c.BUILD, exist_ok=True)
	scene = bpy.context.scene
	c.COLL = scene.collection
	tex_mat, glow_mat, k = c.tex_mat, c.glow_mat, G["floor_k"]
	stone = c.tx_stone(c.PAL["ochre"])
	tex_mat("wallStone", stone, weather=0.16)
	tex_mat("wallDark", stone, tint=(0.60, 0.58, 0.60), weather=0.16)
	tex_mat("stone", stone, 32, weather=0.16)
	tex_mat("stoneDark", stone, 32, tint=(0.72, 0.70, 0.72), weather=0.16)
	tex_mat("stoneTop", stone, 32, tint=(1.12, 1.1, 1.05))
	mi, mm = c.tx_motif()
	tex_mat("motif", mi, emit=G["motif_glow"], glow=mm if G["motif_glow"] else None, glow_col="#7CC8FF")
	tex_mat("motifPlain", c.tx_motif(plain=True)[0])
	tex_mat("frieze", c.tx_frieze())
	tex_mat("laneA", tx_lane3(1, lighter("#B89A78", k)))
	tex_mat("laneB", tx_lane3(2, lighter("#AA8C6C", k)))
	tex_mat("walk", c.tx_pave(lighter("#A88763", k)), 32, weather=0.12)
	tex_mat("walkRing", soft_ring(lighter("#A88763", k), c.R_WALK - c.R_KERB, 3, 61))
	tex_mat("standRing", c.tx_ring("#9C7C5C", (R_WALL - R_WALK) / c.STAND_TIERS - 0.7, 2, 62))
	tex_mat("checker", c.tx_checker())
	ci, cm = c.tx_circle()
	tex_mat("circle", ci, emit=G["motif_glow"] * 1.2, glow=cm if G["motif_glow"] else None, glow_col="#7CC8FF")
	di, dm = dome_images()
	tex_mat("dome", di, emit=G["star_glow"], glow=dm if G["star_glow"] else None, glow_col="#9CC8FF")
	tex_mat("door", c.tx_door(), rough=0.55, metal=0.6)
	si, sm = c.tx_seal()
	tex_mat("seal", si, rough=0.5, metal=0.6, emit=max(0.25, G["motif_glow"] * 1.6), glow=sm, glow_col="#7CC8FF" if G["motif_glow"] else "#D8AE5C")
	li, lm = c.tx_dial()
	tex_mat("dial", li, rough=0.5, metal=0.5, emit=max(0.3, G["motif_glow"] * 1.6), glow=lm, glow_col="#9CD8FF" if G["motif_glow"] else "#C8A050")
	tex_mat("banner", c.tx_banner(), rough=0.95)
	tex_mat("glass", c.tx_glass(G["glass"]), emit=G["glass_s"])
	if G["meadow"]:
		fi, fg = c.tx_flowers()
		tex_mat("flowers", fi, emit=0.9 if not G["warm"] else 0.45, glow=fg, cutout=True)
		glow_mat("bloom", "#BFE4FF" if not G["warm"] else "#FFF0DC", 2.6 if not G["warm"] else 1.6)
		for nm, col, s in (("petal", "#DCEBFF", 0.5), ("blossom", "#9CC0FF", 0.35)):
			b = c.bsdf_of(c.mat(nm))
			b.inputs["Emission Color"].default_value, b.inputs["Emission Strength"].default_value = c.rgb(col), s if not G["warm"] else s * 0.5
	if G["crystals"]:
		b = c.bsdf_of(c.mat("crystal"))
		b.inputs["Emission Color"].default_value, b.inputs["Emission Strength"].default_value, b.inputs["Roughness"].default_value = c.rgb("#6A5AE0"), 1.0, 0.2
		glow_mat("crystalGlow", "#A8C8FF", 7.0)
	pool = c.tx_pool()
	glow_mat("flame", G["flame"][0], 16.0)
	glow_mat("flameCore", G["flame"][1], 30.0)
	glow_mat("candleFlame", "#BFE4FF", 9.0)
	glow_mat("lanternGlow", "#FFB45A", 11.0)
	glow_mat("glowDoor", G["flame"][0], 5.0)
	glow_mat("lampGlow", G["lamp"], G["lamp_s"])
	glow_mat("staffGlow", "#CFE8FF", 9.0)
	glow_mat("mote", "#FFE0B0" if G["warm"] else "#BFE0FF", 3.0 if G["warm"] else 4.0)
	glow_mat("pool", G["flame"][0], 0.55, image=pool)
	glow_mat("poolDim", G["flame"][0], 0.27, image=pool)
	glow_mat("poolCool", "#6CB8FF", 0.55, image=pool)
	glow_mat("poolSmall", "#8CC8FF", 0.33, image=pool)
	glow_mat("poolLantern", "#FFA24A", 1.4, image=pool)

	place = c.place
	place(c.floor(), tag="floor")
	place(c.stands(), tag="stands")
	place(c.aisle(), [math.radians(11.25 + 22.5 * i) for i in range(16)])
	place(c.balustrade(), [math.radians(11.25 + 22.5 * i) for i in range(16)])
	side = [math.radians(45 * b + s * 15) for b in range(8) for s in (-1, 1)]
	place(c.wall_panel(0), side[0::2])
	place(c.wall_panel(1), side[1::2])
	place(c.pillar(), [a for a in c.PILLAR_AS if not any(abs(a - d) < 0.01 for d in DIM_PILLARS)])
	place(pillar_dim(), list(DIM_PILLARS))
	place(c.great_doors(), [c.DOOR_A])
	place(c.seal_door(), [c.SEAL_A])
	place(c.alcove(0), [0.0])
	place(c.alcove(1), [math.pi])
	place(breach3(), [c.BREACH_A])
	place(c.windows(), [math.radians(135)])
	place(c.banner(), [math.radians(225)])
	place(c.dial(), [math.radians(315)])
	steps_p, shell, ribs, ring, vines = dome3()
	for q in (steps_p, shell, ribs, ring):
		place(q, tag="dome")
	place(vines, tag="hang")
	spots = [math.radians(d) for d in (3, 17, 33, 58, 70, 78, 102, 110, 123, 147, 157, 168, 192, 204, 213, 238, 250, 258, 282, 291, 303, 327, 338, 348)]
	place(lanterns() if G["lantern"] else c.votives("lily"), spots)
	place(c.drums(), [math.radians(d) for d in (27, 87, 152, 233, 276, 342)])
	place(c.rubble_pile(1), [math.radians(200)])
	place(c.rubble_pile(2), [math.radians(320), math.radians(120)])
	if G["crystals"]:
		place(c.crystals(1), [a + math.radians(4) for a in side[0::2]])
		place(c.crystals(2, big=True), [a - math.radians(3) for a in side[1::2]])
	if G["meadow"]:  # stands only: nothing grows inside radius 70 (the golem's and the strikes' floor)
		beds, heads, _ = c.flower_beds()
		sectors = [math.radians(45 * i) for i in range(8)]
		place(beds, sectors)
		place(heads, sectors)
	place(motes3(), tag="fx")
	mage = c.Mage()
	for o in mage.meshes:
		c.PLACED.append((o, "boss"))
	staff = outline(mage)
	runner_obs = c.runners()
	c.set_spot(runner_obs, c.TH0)
	bpy.context.view_layer.update()
	c.checks()
	cam = c.setup(scene)
	relight(scene, staff)
	c.report("_p2" + rend)
	overlay = c.plan_overlay()
	want = [a for a in c.ARGV if not a.startswith("--")]
	hide_in_plan = [o for o, tag in c.PLACED if tag in ("dome", "hang", "fx")]
	for name, eye, look, fov, ortho, lane, th in c.shots():
		if want and not any(w in name for w in want):
			continue
		c.set_spot(runner_obs, th, lane)
		for o in overlay:
			o.hide_render = not ortho
		for o in hide_in_plan:
			o.hide_render = bool(ortho)
		if "dust_ob" in G:
			G["dust_ob"].hide_render = bool(ortho)
		cam.data.type = "ORTHO" if ortho else "PERSP"
		scene.compositing_node_group.nodes["Glare"].inputs["Strength"].default_value = 0 if ortho else 0.25
		if ortho:
			cam.data.sensor_fit = "AUTO"
			cam.data.ortho_scale = ortho * c.RES[0] / c.RES[1]
			cam.location, cam.rotation_euler = eye, (0, 0, 0)
			bpy.context.view_layer.update()
		else:
			cam.data.sensor_fit = "VERTICAL"
			c.aim(cam, eye, look, fov)
		png = os.path.join(c.BUILD, f"_MageArenaV3{rend}_{name}.png")
		scene.render.filepath = png
		bpy.ops.render.render(write_still=True)
		jpg = os.path.join(c.OUT, f"MageArenaV3{rend}_{name}.jpg")
		c.save_jpeg(png, jpg)
		print("SHOT", jpg)
