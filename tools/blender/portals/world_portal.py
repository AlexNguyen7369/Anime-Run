"""World Portal motion drafts (goal blender-redo, br-portals): moving shards for the shrine gatehouse (draft_gate.py B).
Renders only: no export, no game data. The gatehouse is the approved mesh, built by draft_gate and not edited.

Renditions (-- <key>):
  iris    Iris Arch: a horseshoe of stone petals round the arch that closes and opens like an iris
  stream  Tidal Stream: shards spiral out of the rift down the approach, hang, and are drawn back in
  crown   Crown Orrery: three tilted counter-turning rings of slabs, crystals and debris round the whole gatehouse
  tidal   Tidal Crown (recommended): the crown's rings and the iris's petals on one tide
Headless: blender -b --factory-startup --python tools/blender/portals/world_portal.py -- <key>... [--preview] [--smooth] [--static]
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import stage  # noqa: E402
from mathutils import Vector  # noqa: E402
from stage import bp, dg  # noqa: E402

PORTAL = "world_portal"
CZ = 12.6  # the rift's centre height (draft_gate concept_b)
K = ["k1", "k2", "k3", "k4"]
FX = {"fxv1": ("#C98BFF", 1.25), "fxv2": ("#9646FF", 1.3), "fxw": ("#F0DCFF", 1.7)}
FX_CYAN = {"fxv1": ("#7FE4FF", 1.15), "fxv2": ("#22A8EE", 1.2), "fxw": ("#EAFBFF", 1.5)}
NEON = ["fxv1", "fxv2", "fxw"]


def arch(t):
	"""The doorway's outline as a radius round (0, CZ), studs (as draft_gate concept_b's outline)."""
	c, s = math.cos(t), math.sin(t)
	best = 1e9
	if abs(c) > 1e-6:
		best = min(best, (dg.AR - 0.1) / abs(c))
	if s < -1e-6:
		best = min(best, (CZ - dg.SILL) / -s)
	if s > 0:
		e = dg.SPRING - CZ
		disc = (e * s) ** 2 - e * e + (dg.AR - 0.1) ** 2
		if disc > 0 and best * s > e:
			best = min(best, e * s + math.sqrt(disc))
	return best


stage.OUTLINES["arch"] = arch


def static(locked=False, cyan=False):
	def fn(col):
		bp.GLOW.update(dg.COLOURS["cyan" if cyan else "violet"])
		bp.PAL.update({n: RETURN_GATE[n] for n in CRYSTAL} if cyan else CRYSTAL)
		for n, (c, k) in (FX_CYAN if cyan else FX).items():
			stage.fx_mat(n, c, k)
		m = bp.M("WorldGate")
		dg.RNG = random.Random(3)
		dg.CONCEPTS["B"](m, locked)
		m.build(col)
		stage.light(col, (0, -7, dg.CY), "#46D2FF" if cyan else "#9646FF", 2500)
		stage.figure(col, (-13, -17.5, 0))

	return fn


VIEWS = {
	"hero": ((-12, -41, 7), (0, 0, 17.5), 58),
	"wide": ((-14, -47, 7), (0, 0, 19.5), 60),
	"far": ((-34, -148, 12), (0, 0, 17), 70),
}
STATES = {"near": {"kind": "reaction", "seconds": 0.9, "ease": "smooth", "distance": 34, "note": "1 while a player stands within distance studs of the doorway, eased over seconds; the petals swing open and every ring widens"}, "dormant": {"kind": "mode", "note": "1 while the gate is locked: the petals turned shut, every glow low, no ripples; the client plays the Reduced sheet"}}
TIDE = {"shape": "inhale", "period": 8, "rise": 0.5, "full": 0.62, "release": 0.7, "damp": 3.0, "freq": 2.0}


def ripples():
	"""The rift's surface: two faint outlines of the doorway drawn inward all the time, and one bright wave thrown outward
	over the stone frame when the tide lets go."""
	fields = {
		"rip": {"shape": "saw", "period": 4},
		"riph": {"shape": "hump", "period": 4},
		"rip2": {"shape": "saw", "period": 4, "phase": 0.5},
		"riph2": {"shape": "hump", "period": 4, "phase": 0.5},
		"wave": {"shape": "ramp", "period": 8, "a": 0.7, "b": 0.93},
		"wavew": {"shape": "window", "period": 8, "a": 0.7, "b": 0.95, "e": 0.07},
	}
	band = lambda w, mat: {"kind": "band", "size": (1.0, w, 0), "mats": [mat], "args": {"outline": "arch", "n": 22}}
	pieces = [
		{"name": "RippleIn1", "mesh": band(0.07, "fxv1"), "path": "fixed", "centre": (0, -0.4, CZ), "alpha": 0.0, "glow": 1.2, "gains": {"rip": {"scale": -0.8}, "riph": {"alpha": 0.75}, "dormant": {"alpha": -1}}},
		{"name": "RippleIn2", "mesh": band(0.07, "fxv1"), "path": "fixed", "centre": (0, -0.45, CZ), "alpha": 0.0, "glow": 1.2, "gains": {"rip2": {"scale": -0.8}, "riph2": {"alpha": 0.75}, "dormant": {"alpha": -1}}},
		{"name": "RippleOut", "mesh": band(0.1, "fxw"), "path": "fixed", "centre": (0, -2.75, CZ), "scale": 0.45, "alpha": 0.0, "glow": 1.6, "gains": {"wave": {"scale": 2.1}, "wavew": {"alpha": 0.9}, "dormant": {"alpha": -1}}},
	]
	return fields, pieces


def motes(rate=7):
	return {"name": "RiftMotes", "at": (0, -1.4, CZ), "box": (14, 0.5, 19), "dir": (0, -1, 0), "spread": 35, "speed": 2.4, "lifetime": 2.0, "rate": rate, "size": 0.42, "mat": "fxw", "texture": "soft four-point glint, white to violet", "reduced": "off"}


def glints():
	"""A short trail of sparkles behind every other crown crystal, so the turning reads in a still and from afar."""
	return [{"name": f"CrownGlint{k}", "at": f"Crystal{k:02d}", "dir": (0, 0, -1), "spread": 50, "speed": 1.2, "lifetime": 1.0, "rate": 4, "size": 0.36, "mat": "fxw", "texture": "soft four-point glint", "reduced": "off"} for k in (1, 3, 5, 7)]


def petals(n=11, radius=13.4, y=-4.8, near=True):
	"""A horseshoe of stone blades round the arch, tips to the rift. They never go round: a slow sway runs along the row,
	and on the tide each blade turns in its own plane and slides inward, like the leaves of an iris."""
	out = []
	for k in range(n):
		deg = -25 + 230 * k / (n - 1)
		mesh = {"kind": "blade", "size": (3.6, 1.3, 8.4), "seed": k, "mats": ["k3", "k1"], "add": [{"kind": "blade", "size": (0.8, 1.7, 4.6), "mats": ["fxv1", "fxv2"], "at": (0, 0, 0.6)}]}
		p = {
			"name": f"Petal{k + 1:02d}", "mesh": mesh, "parts": 2, "path": "orbit", "centre": (0, y, 13.0), "axis": (0, -1, 0), "ref": (1, 0, 0),
			"radius": radius, "phase": deg / 360, "swing": {"amp": 0.02, "period": 8, "phase": k / n}, "breathe": {"amp": 0.045, "period": 4, "phase": k / n},
			"face": "centre", "tilt_gains": [{"by": "tide", "axis": (0, 1, 0), "deg": 40}, {"by": "dormant", "axis": (0, 1, 0), "deg": 52}], "gains": {"tide": {"radius": -0.2, "glow": 0.8}, "dormant": {"glow": -0.8}},
		}
		if near:
			p["tilt_gains"].append({"by": "near", "axis": (0, 1, 0), "deg": -62})
			p["gains"]["near"] = {"radius": 0.2, "glow": 0.6}
		out.append(p)
	return out


def iris():
	fields, rip = ripples()
	fields["tide"] = TIDE
	pieces = petals()
	n = 10
	for k in range(n):  # a second, outer row of small crystals, swaying the other way round and pulled harder by the tide
		deg = -13.5 + 207 * k / (n - 1)
		pieces.append({
			"name": f"Splinter{k + 1:02d}", "mesh": {"kind": "shard", "size": (1.2, 1.2, 3.8), "seed": 20 + k, "mats": NEON}, "path": "orbit", "centre": (0, -6.0, 13.0), "axis": (0, -1, 0), "ref": (1, 0, 0),
			"radius": 18.0, "phase": deg / 360, "swing": {"amp": 0.02, "period": 8, "phase": -k / n}, "bob": {"amp": 0.5, "period": 4, "phase": k * 0.37},
			"face": "centre", "spin": {"axis": (0, 0, 1), "period": 4 if k % 2 else -4, "phase": k * 0.21}, "gains": {"tide": {"radius": -0.27, "glow": 1.0}, "near": {"radius": 0.12}},
		})
	return {
		"portal": PORTAL, "rendition": "iris", "title": "Iris Arch", "loop": 8.0, "fields": fields, "states": STATES,
		"pieces": pieces + rip, "emitters": [motes()], "beams": [], "reduced": {"slow": 4.0, "hide": ["RippleIn1", "RippleIn2", "RippleOut"]},
	}


def stream():
	fields, rip = ripples()
	fields["tide"] = TIDE
	pieces = []
	a, b = (0, 0.2, CZ), (0, -17, 13.0)
	for k in range(14):  # out of the rift on a widening cone, a hang at the far end, and back
		pieces.append({
			"name": f"Crystal{k + 1:02d}", "mesh": {"kind": "shard", "size": (1.5, 1.5, 5.4), "seed": 40 + k % 3, "mats": NEON if k % 2 else ["k3", "k1", "fxv1"]}, "path": "stream", "from": a, "to": b, "period": 8, "phase": k / 14, "back": 2.6,
			"helix": {"r0": 0.8, "r1": 8.6, "turns": 1.0, "phase": k * 0.381}, "fade": (0.14, 0.14), "face": "path",
			"spin": {"axis": (0, 0, 1), "period": 4, "phase": k * 0.3}, "gains": {"tide": {"axial": -0.2, "radius": -0.3, "glow": 0.8}},
		})
	for k in range(10):  # small fast debris on a wider, shorter cone
		pieces.append({
			"name": f"Chip{k + 1:02d}", "mesh": {"kind": "shard", "size": (0.7, 0.7, 2.2), "seed": 70 + k % 2, "mats": ["k1", "k3", "fxv1"]}, "path": "stream", "from": a, "to": (0, -12, 12.8), "period": 4, "phase": k / 10,
			"back": 2.0, "helix": {"r0": 1.0, "r1": 11.0, "turns": -1.0, "phase": k * 0.618}, "fade": (0.14, 0.14), "face": "path", "spin": {"axis": (1, 0, 0), "period": 2, "phase": k * 0.2},
			"gains": {"tide": {"axial": -0.25, "radius": -0.35}},
		})
	return {
		"portal": PORTAL, "rendition": "stream", "title": "Tidal Stream", "loop": 8.0, "fields": fields, "states": {},
		"pieces": pieces + rip, "emitters": [motes()], "beams": [], "reduced": {"slow": 4.0, "hide": ["RippleIn1", "RippleIn2", "RippleOut"] + [f"Chip{k + 1:02d}" for k in range(10)]},
	}


def rings(slabs=6, crystals=8, chips=12):
	"""Rings about the gatehouse's vertical axis, each tilted its own way so they cross: slow slabs round the eaves, upright
	crystals turning the other way just above them, and (chips > 0) quick chips low and wide."""
	out = []
	ax1, ax2, ax3 = (0.22, -0.16, 0.96), (-0.26, -0.22, 0.94), (0.05, -0.12, 0.99)
	for k in range(slabs):
		out.append({
			"name": f"Slab{k + 1:02d}", "mesh": {"kind": "shard", "size": (3.8, 3.2, 7.6), "seed": 3, "mats": ["k1", "k2", "k3"], "args": {"n": 6}, "add": [{"kind": "shard", "size": (1.5, 1.5, 9.4), "seed": 3, "mats": NEON}]}, "parts": 2,
			"path": "orbit", "centre": (0, 0, 26.0), "axis": ax1, "ref": (1, 0, 0), "radius": 22.5, "period": 8.0 * slabs, "phase": (k + 0.5) / slabs,
			"bob": {"amp": 0.7, "period": 8, "phase": 0.0}, "face": "path", "tilt": (0, 0, 20), "wobble": {"axis": (1, 0, 0), "amp": 7, "period": 8, "phase": 0.0},
			"gains": {"tide": {"radius": -0.13, "glow": 0.9, "angle": 0.012}, "near": {"radius": 0.1}, "dormant": {"radius": -0.05, "glow": -0.8}},
		})
	for k in range(crystals):
		out.append({
			"name": f"Crystal{k + 1:02d}", "mesh": {"kind": "shard", "size": (2.1, 2.1, 7.6), "seed": 5, "mats": NEON}, "path": "orbit", "centre": (0, 0, 29.5), "axis": ax2, "ref": (1, 0, 0),
			"radius": 21.0, "ecc": 0.06, "period": -4.0 * crystals, "phase": k / crystals, "bob": {"amp": 0.9, "period": 4, "phase": 0.0}, "face": "axis", "tilt": (9, 0, 0),
			"spin": {"axis": (0, 0, 1), "period": 8, "phase": 0.0}, "gains": {"tide": {"radius": -0.15, "glow": 0.8, "axial": -1.2}, "near": {"radius": 0.08}, "dormant": {"radius": -0.05, "glow": -0.8}},
		})
	for k in range(chips):
		out.append({
			"name": f"Chip{k + 1:02d}", "mesh": {"kind": "shard", "size": (1.3, 1.3, 3.8), "seed": 9, "mats": ["k3", "k1", "fxv1"]}, "path": "orbit", "centre": (0, 0, 16.5), "axis": ax3, "ref": (1, 0, 0),
			"radius": 25.0, "period": 4.0 * chips, "phase": k / chips, "bob": {"amp": 1.2, "period": 4, "phase": (k % 2) * 0.5}, "face": "path",
			"spin": {"axis": (0, 0, 1), "period": 2, "phase": 0.0}, "gains": {"tide": {"radius": -0.22, "angle": 0.02}},
		})
	return out


def crown():
	fields, rip = ripples()
	fields["tide"] = TIDE
	return {
		"portal": PORTAL, "rendition": "crown", "title": "Crown Orrery", "loop": 8.0, "fields": fields, "states": STATES,
		"pieces": rings() + rip, "emitters": [motes()], "beams": [], "reduced": {"slow": 4.0, "hide": ["RippleIn1", "RippleIn2", "RippleOut"]},
	}


def tidal():
	"""The recommendation: the iris's petals for the close view and the near reaction, the crown's two crossing rings for
	the far view, all on one tide (no chips, no outer splinters)."""
	fields, rip = ripples()
	fields["tide"] = TIDE
	return {
		"portal": PORTAL, "rendition": "tidal", "title": "Tidal Crown", "loop": 8.0, "fields": fields, "states": STATES,
		"pieces": petals() + rings(chips=0) + rip, "emitters": [motes()] + glints(), "beams": [], "reduced": {"slow": 4.0, "hide": ["RippleIn1", "RippleIn2", "RippleOut"]},
	}


# --- pass 2 (review 2026-11-29): crystal leaves, a 5 s tide, a sway that never stops ---
LOOP2 = 5.0
TIDE2 = {"shape": "inhale", "period": LOOP2, "rise": 0.42, "full": 0.56, "release": 0.66, "damp": 3.0, "freq": 2.0}
CRYSTAL = {"cv1": "#9B6BF2", "cv2": "#7444D8", "cv3": "#C4A2FF"}  # the leaves' unlit violet body (not stone: stone and ember are the boss gate's)


def _leaf(m, s, rng, mats):
	"""A crystal leaf: a broad blade with a rounded tip (+z) and a ridge on both faces. 20 triangles."""
	w, d, h = s
	a, b = (mats * 2)[:2]
	half = [(0.0, -0.5), (0.3, -0.27), (0.5, 0.04), (0.44, 0.28), (0.26, 0.44), (0.0, 0.5)]
	o = half + [(-x, z) for x, z in half[-2:0:-1]]
	P = lambda q, y: Vector((q[0] * w, y, q[1] * h))
	for y, flip in ((-d / 2, False), (d / 2, True)):
		r = Vector((0, y, 0.02 * h))
		for k in range(len(o)):
			p, q = P(o[k], 0), P(o[(k + 1) % len(o)], 0)
			m.face([p, r, q] if flip else [p, q, r], a if (k < 5) == (k % 2 == 0) else b)


stage.KINDS["leaf"] = _leaf


def ripples2():
	fields, pieces = ripples()
	for k in ("rip", "riph", "rip2", "riph2"):
		fields[k]["period"] = LOOP2 / 2
	fields["wave"].update(period=LOOP2, a=0.66, b=0.9)
	fields["wavew"].update(period=LOOP2, a=0.66, b=0.93)
	return fields, pieces


def leaves(n=9, radius=13.6, y=-5.2):
	"""Nine violet crystal leaves round the arch, rounded tips to the rift, most of each face a lit ridge. They sway all
	the time (a 6 degree turn in their own plane and a slide along the row, as a wave that runs round the arch every
	2.5 s) and every 5 s the tide draws them in by 35% as each turns like an iris leaf."""
	out = []
	for k in range(n):
		deg = -24 + 228 * k / (n - 1)
		mesh = {"kind": "leaf", "size": (5.8, 1.6, 9.0), "seed": k, "mats": ["cv1", "cv2"], "add": [{"kind": "leaf", "size": (4.5, 2.2, 7.0), "mats": ["fxv1", "fxv2"], "at": (0, 0, 0.1)}]}
		out.append({
			"name": f"Leaf{k + 1:02d}", "mesh": mesh, "path": "orbit", "centre": (0, y, 13.0), "axis": (0, -1, 0), "ref": (1, 0, 0),
			"radius": radius, "phase": deg / 360, "swing": {"amp": 0.012, "period": LOOP2 / 2, "phase": k / n + 0.25}, "breathe": {"amp": 0.04, "period": LOOP2 / 2, "phase": k / n},
			"wobble": {"axis": (0, 1, 0), "amp": 6, "period": LOOP2 / 2, "phase": k / n}, "face": "centre", "glow": 1.3,
			"tilt_gains": [{"by": "tide", "axis": (0, 1, 0), "deg": 42}, {"by": "dormant", "axis": (0, 1, 0), "deg": 52}, {"by": "near", "axis": (0, 1, 0), "deg": -62}],
			"gains": {"tide": {"radius": -0.35, "glow": 0.7}, "dormant": {"glow": -0.9}, "near": {"radius": 0.18, "glow": 0.5}},
		})
	return out


def rings2(slabs=6, crystals=8):
	"""Pass 1's two crossing rings on the 5 s loop (a slab turn in 30 s, a crystal turn in 20 s); the slabs are crystal
	too now, violet with a lit heart, so nothing on this gate is stone."""
	out = rings(slabs, crystals, 0)
	for p in out:
		slab = p["name"].startswith("Slab")
		p["period"] = LOOP2 * slabs if slab else -LOOP2 / 2 * crystals
		p["bob"]["period"] = LOOP2 if slab else LOOP2 / 2
		if slab:
			p["wobble"]["period"] = LOOP2
			p["mesh"]["mats"] = ["cv2", "cv1", "cv3"]
		else:
			p["spin"]["period"] = LOOP2
	return out


def tidal2():
	fields, rip = ripples2()
	fields["tide"] = TIDE2
	glint = [dict(g, lifetime=1.25, rate=4) for g in glints()]
	return {
		"portal": PORTAL, "rendition": "tidal2", "title": "Tidal Crown, pass 2", "loop": LOOP2, "fields": fields, "states": STATES,
		"pieces": leaves() + rings2() + rip, "emitters": [dict(motes(), lifetime=2.5, rate=6)] + glint, "beams": [], "reduced": {"slow": 4.0, "hide": ["RippleIn1", "RippleIn2", "RippleOut"]},
	}


def tidal3():
	"""Pass 3 (review 2026-11-29): seven leaves, not nine, set further out and in front of the eave so the doors, pillars
	and lanterns show between them; each ridge one solid glow; the tide capped (8% inward, with the iris turn and a
	12% shrink doing the rest) so no leaf ever crosses the rift's outline."""
	out = tidal2()
	out.update(rendition="tidal3", title="Tidal Crown, pass 3")
	fresh = leaves(7, 16.4, -7.8)
	for p in fresh:
		p["mesh"]["size"] = (5.8, 1.6, 8.0)
		p["mesh"]["add"][0].update(size=(4.4, 2.2, 6.1), mats=["fxv1"])
		p["tilt_gains"][0]["deg"] = 50
		p["glow"] = 1.0
		p["gains"]["tide"] = {"radius": -0.08, "scale": -0.12, "glow": 0.9}
	out["pieces"] = fresh + [p for p in out["pieces"] if not p["name"].startswith("Leaf")]
	# Owner 2026-11-30 ("Downsize HEAVILY, make the shards small shards that float like little particles", "75% downsize"):
	# the 21 shards at 0.25 of their drawn size about their own place (orbits, radii and counts kept), their bob cut with
	# the size (proposed), the particles about half (proposed); the gate back to World 1 in World 2 is blue (the return
	# gate's palette below, proposed)
	for p in out["pieces"]:
		if p["name"].startswith(("Leaf", "Slab", "Crystal")):
			p["scale"] = SHARD_SCALE
			if "bob" in p:
				p["bob"]["amp"] = round(p["bob"]["amp"] * SHARD_SCALE, 6)
	# The slab ring drawn in to SLAB_RADIUS so the World Portal's shards stay over the plaza floor at its hub spot
	# (WORLD_REDESIGN_SPEC 4.4 "Shards inside the floor", PORTAL_MOTION_SPEC "tidal3", 2026-11-30, proposed; was 22.5)
	for p in out["pieces"]:
		if p["name"].startswith("Slab"):
			p["radius"] = SLAB_RADIUS
	for e in out["emitters"]:
		e["size"] = round(e["size"] * PARTICLE_SCALE, 6)
	out["palettes"] = {"return_gate": RETURN_GATE}
	return out


SHARD_SCALE = 0.25  # owner 2026-11-30, "75% downsize" (fixed)
PARTICLE_SCALE = 0.5  # owner 2026-11-30, about half (proposed)
SLAB_RADIUS = 20.3  # tidal3's slab ring, studs (proposed, 2026-11-30; was rings()' 22.5)
# The World 1 return gate's colours (static(cyan=True): the cyan crystal and FX_CYAN), by material (proposed)
RETURN_GATE = {"cv1": "#4FB4EE", "cv2": "#2A86D6", "cv3": "#A6E2FF", **{n: c for n, (c, _) in FX_CYAN.items()}}


RENDITIONS = {"iris": (iris, "hero"), "stream": (stream, "hero"), "crown": (crown, "wide"), "tidal": (tidal, "wide"), "tidal2": (tidal2, "wide"), "tidal3": (tidal3, "wide")}


def near_clip(t):
	"""A player walks up at 2 s and leaves at 5.5 s (the client's own easing, 0.9 s)."""
	from motion import smooth

	return {"near": smooth((t - 2.0) / 0.9) * (1 - smooth((t - 5.5) / 0.9))}


def main():
	import motion

	keys, flags = stage.args()
	if "sheets" in flags:
		for make, _ in RENDITIONS.values():
			stage.sheet_only(make(), static())
		return
	if "static" in flags:
		stage.static_still(PORTAL, "open", static(), VIEWS["wide"])
		stage.static_still(PORTAL, "locked", static(locked=True), VIEWS["wide"])
		stage.static_still(PORTAL, "open_far", static(), VIEWS["far"])
		return
	for key in keys or list(RENDITIONS):
		make, view = RENDITIONS[key]
		views = {"hero": VIEWS[view], "far": VIEWS["far"]}
		pre = "preview" in flags
		n = round(make()["loop"] * 12)
		if "smooth" in flags:  # the same loop at 24 frames a second, mp4 only
			stage.produce(PORTAL, key, make(), static(), views, frames=n * 2, fps=24, tag="_24fps", video_only=True)
			continue
		if "extras" not in flags:
			stage.produce(PORTAL, key, make(), static("locked" in flags, "cyan" in flags), views, frames=n, preview=pre)
		if key.startswith("tidal") and ("extras" in flags or not pre):
			# the reaction to a player, the locked gate (Reduced sheet, dormant), and the World 1 return gate's colours
			stage.produce(PORTAL, key, make(), static(), views, preview=pre, states=near_clip, tag="_near", loop=False, write=False)
			slow = motion.reduced(make())
			stage.produce(PORTAL, key, slow, static(locked=True), views, preview=pre, states=lambda t: {"dormant": 1.0}, tag="_locked", loop=False, write=False, n_strip=4)
			stage.produce(PORTAL, key, make(), static(cyan=True), views, preview=pre, tag="_cyan", loop=False, write=False, n_strip=4, dusk=True)


if __name__ == "__main__":
	main()
