#!/usr/bin/env python3
"""Plaza portal emitters (docs/PORTAL_MOTION_SPEC.md, owner 2026-11-29): the three particle textures the motion sheets name,
drawn in-house with numpy (the roblox-vfx skill's vfxtex helpers, as tools/blender/world2/track_fx_textures.py). White on
transparency: each emitter's Color (the sheet's "mat" colour, or the range its "texture" line names) tints them. Crisp
drawn shapes with a small halo, not grey smudges. Nothing is uploaded here.

  PortalFx_Glint   "soft four-point glint" (white to violet: RiftMotes, CrownGlint 1/3/5/7; gold: PadSparks)
  PortalFx_Ember   "ember square" (yellow to red: Embers; BrazierL/R, ThornEmbers 1/4/7/10)
  PortalFx_Shard   "iron shard glint" (SealBurst)

Run from the repo root:
    uv run --with numpy --with pillow python tools/blender/portals/portal_textures.py
Writes build/portals/textures/<name>.png (the only files that would ever be uploaded) and textures_review.png beside them.
"""
import os
import sys

import numpy

SKILL = os.path.expanduser("~/.claude/skills/roblox-vfx/scripts")
sys.path.insert(0, SKILL)
import vfxtex as vt  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "build", "portals", "textures")
NAMES = ("PortalFx_Glint", "PortalFx_Ember", "PortalFx_Shard")
SIZE = 128


def _rgba(alpha):
	out = numpy.zeros(alpha.shape + (4,))
	out[..., :3] = 1.0
	out[..., 3] = numpy.clip(alpha, 0, 1)
	return out


def glint(size):
	"""A four-point star: two long thin rays and two shorter ones, a hard core, a faint round halo."""
	x, y = vt.tex_coords(size)
	ax, ay = numpy.abs(x), numpy.abs(y)
	star = 0.92 - (ax**0.55 + ay**0.55) ** (1 / 0.55)  # an astroid: inside is positive
	small = 0.5 - (numpy.abs(x + y) ** 0.6 + numpy.abs(x - y) ** 0.6) ** (1 / 0.6) / 1.414
	r, _ = vt.tex_polar(x, y)
	halo = numpy.clip(1 - r / 0.9, 0, 1) ** 3 * 0.35
	return _rgba(numpy.maximum(vt.tex_edge(star, soft=0.02), vt.tex_edge(small, soft=0.02) * 0.85) + halo)


def ember(size):
	"""A small square of hot matter, a little turned, with a notch burnt out of one corner and a faint halo."""
	x, y = vt.tex_coords(size)
	c, s = numpy.cos(0.2), numpy.sin(0.2)
	u, v = x * c - y * s, x * s + y * c
	body = 0.5 - numpy.maximum(numpy.abs(u), numpy.abs(v))
	notch = numpy.maximum(numpy.abs(u - 0.5), numpy.abs(v - 0.5)) - 0.24
	halo = numpy.clip(1 - numpy.maximum(numpy.abs(u), numpy.abs(v)) / 0.95, 0, 1) ** 3 * 0.3
	return _rgba(vt.tex_edge(numpy.minimum(body, notch), soft=0.02) + halo)


def shard(size):
	"""A long uneven splinter of metal: a four-sided sliver with one bright cut edge."""
	x, y = vt.tex_coords(size)
	pts = [(-0.16, -0.82), (0.2, -0.3), (0.08, 0.84), (-0.22, 0.2)]
	a, b = numpy.full(x.shape, 1e9), numpy.full(x.shape, 1e9)
	for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]):
		ex, ey = x1 - x0, y1 - y0
		d = ((x - x0) * ey - (y - y0) * ex) / (ex * ex + ey * ey) ** 0.5  # signed distance from the edge's line
		a, b = numpy.minimum(a, d), numpy.minimum(b, -d)
	inside = a if a.max() > 0 else b  # whichever way round the corners run
	body = vt.tex_edge(inside, soft=0.015)
	cut = vt.tex_edge(inside - 0.07, soft=0.015)  # the inner facet is a touch dimmer, so the rim reads as a cut edge
	return _rgba(body * (1 - 0.3 * cut))


def main():
	os.makedirs(OUT, exist_ok=True)
	vt.OUTPUT_DIR = OUT
	for name, fn in zip(NAMES, (glint, ember, shard)):
		vt.draw_texture(name, fn, size=SIZE)
	vt.review([os.path.join(OUT, n + ".png") for n in NAMES], out=os.path.join(OUT, "textures_review.png"))


if __name__ == "__main__":
	main()
