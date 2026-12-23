# Helper for new Sidekick builds: every block a Sidekick builds through m.block is a checked convex solid.
# Model.block lofts its rings with Model._block_loft (tools/blender/build_boss_event.py), which walks each ring in order,
# so every face points out by construction. This helper used to re-wind each block's faces with its own outward(): over
# the old crossed-ring loft that turned the chord faces outward and let them through (docs/BUGS.md
# w2-sidekick-block-chords). It no longer touches the faces: it keeps Model.block's winding and asks Model.add for the
# convex check, so a block with a face pointing inward or cutting through the solid fails the build (InwardFaces).


def solid_blocks(m):
	block, add, live = m.block, m.add, [False]

	def new_add(part, ramp, verts, faces, **kw):
		if live[0]:
			kw["keep"], kw["convex"] = True, True
		add(part, ramp, verts, faces, **kw)

	def new_block(*args, **kw):
		live[0] = True
		try:
			block(*args, **kw)
		finally:
			live[0] = False

	m.add, m.block = new_add, new_block
	return m
