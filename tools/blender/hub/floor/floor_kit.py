# Sakura Dojo Hub: plateau FLOOR kit (design doc 4.43 "Sakura Dojo Hub" item 7 "Floor", WORLD_REDESIGN_SPEC 4.5; tile
# size, texture and band layout are proposed). Owner, 2026-11-30: "are you able to change the flooring of the lobby into
# brick tiles like what it shows in the reference photo with evident divider".
#
# What it gives (imported by build_floor.py for the review renders, and by tools/blender/plaza/draft_sakura_hub.py to pave
# the layout draft's plateau):
#   - make_textures(): the seamless tile textures (1024 x 1024, 16 x 16 studs, running-bond 4 x 2 bricks, dark grout
#     0.2 stud) and the band (kerb) textures (1024 x 256, 8 x 2 studs, 2 x 2 kerb blocks), World 1 warm and World 2 dusk;
#     generated with numpy and written through Blender's image API (no PIL).
#   - texture_floor(ob, world, ...): concentric UVs on a floor mesh's up-facing faces + the tile material. U runs round the
#     centre (bricks laid end to end along the ring), V runs outward (one brick row = 2 studs). Each 8-stud ring gets a
#     whole number of 16-stud tiles round the circle, so it wraps without a seam; the ring change falls on a grout line.
#   - Strip: raised stone bands (0.2 high, 2 wide, bevelled both sides) with their own UVs (arc length / 8 studs).
#   - draft_bands(col, world, g): the band layout on the layout draft's plateau (g = the draft's globals()).
# Frame: Blender units = studs, Z up; Roblox (x, y, z) -> Blender (x, -z, y) (build_plaza.rb).
import math
import os

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
OUT = os.path.join(REPO, "assets", "hub_pieces", "floor")

# --- Proposed sizes (studs) -------------------------------------------------------------------------------------------------
TILE_STUDS = 16.0  # one texture repeat = 16 x 16 studs -> Roblox Texture StudsPerTileU = StudsPerTileV = 16
TILE_PX = 1024  # 64 px per stud
BRICK_L, BRICK_W = 4.0, 2.0  # running bond: 4 bricks per row, 8 rows per texture
GROUT = 0.2  # joint width
BEVEL = 0.16  # rounded edge inside each brick
BAND_STUDS = 8.0  # band texture: 8 studs along x 2 across (1024 x 256)
BAND_BLOCK = 2.0  # kerb block length
BAND_W, BAND_H, BAND_CH = 2.0, 0.2, 0.25  # band width, height over the floor, chamfer width each side
RING_W = 8.0  # concentric rings: one ring of tiles every 8 studs (4 brick rows)

PAL = {
	1: {"a": "#D9B3A8", "b": "#C79A92", "accent": "#E4C6BB", "grout": "#86605C",
		"band_a": "#ECD6C9", "band_b": "#DCC0B2", "band_grout": "#8E6A64"},
	2: {"a": "#C8B2C4", "b": "#B09BB2", "accent": "#D6C4D4", "grout": "#4A5A6C",  # dusk mauve stone, faint cyan-blue grout
		"band_a": "#DCCDDB", "band_b": "#C8B6CA", "band_grout": "#4A5A6C"},
}


def _hex(h):
	return np.array([int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)])


def _vnoise(n, cells, rng):
	"""Tileable value noise, n x n px, `cells` lattice cells per side (bilinear, wraps)."""
	g = rng.random((cells, cells))
	t = (np.arange(n) + 0.5) / n * cells
	i0 = np.floor(t).astype(int)
	f = t - i0
	f = f * f * (3 - 2 * f)
	i1 = (i0 + 1) % cells
	i0 %= cells
	a = g[np.ix_(i0, i0)] * (1 - f)[None, :] + g[np.ix_(i0, i1)] * f[None, :]
	b = g[np.ix_(i1, i0)] * (1 - f)[None, :] + g[np.ix_(i1, i1)] * f[None, :]
	return a * (1 - f)[:, None] + b * f[:, None]


def _bricks(w, h, pps, bl, bw, bond, pal, keys, seed, edge_rows=False):
	"""One seamless brick image (h rows x w cols, RGB 0-1, row 0 = top). bond: offset of odd rows (fraction of bl)."""
	rng = np.random.default_rng(seed)
	y, x = np.mgrid[0:h, 0:w].astype(float) + 0.5
	blp, bwp = bl * pps, bw * pps
	row = np.floor(y / bwp).astype(int)
	xs = (x + (row % 2) * bond * blp) % w
	colm = np.floor(xs / blp).astype(int)
	lx, ly = xs - colm * blp, y - row * bwp
	dx = np.minimum(lx, blp - lx)
	dy = np.minimum(ly, bwp - ly)
	if edge_rows:  # band: no joint along the long edges (those are the band's own bevelled edges), a thin line only
		dy = np.minimum(ly, bwp - ly) + 0.35 * bwp
	g = GROUT * pps / 2
	rc = g + BEVEL * pps  # rounded corners
	cx_, cy_ = np.maximum(rc - dx, 0), np.maximum(rc - dy, 0)
	e = np.where((cx_ > 0) & (cy_ > 0), rc - np.hypot(cx_, cy_), np.minimum(dx, dy))  # inset from the brick outline
	bv = BEVEL * pps
	hgt = np.clip((e - g) / bv, 0, 1)
	hgt = hgt * hgt * (3 - 2 * hgt)  # bevel profile
	gy, gx = np.gradient(hgt)
	light = np.array([-0.6, -0.8])  # light from the top-left of the image
	shade = 1 + np.clip(0.55 * (gx * light[0] + gy * light[1]) * bv / 2.5, -0.22, 0.12)  # soft roll-off, darker on the far edges
	nrows, ncols = int(round(h / bwp)), int(round(w / blp))
	ids = (row % nrows) * ncols + colm % ncols
	nb = nrows * ncols
	t = rng.random(nb)
	bright = 1 + rng.normal(0, 0.035, nb)
	accent = rng.random(nb) < 0.12
	ca, cb, cc = _hex(pal[keys[0]]), _hex(pal[keys[1]]), _hex(pal["accent"] if keys[0] == "a" else pal[keys[0]])
	base = ca[None, :] * (1 - t[:, None]) + cb[None, :] * t[:, None]
	base = np.where(accent[:, None], cc[None, :], base) * bright[:, None]
	hue = rng.normal(0, 0.012, (nb, 3))  # a touch of per-brick hue drift
	base = base + hue
	img = base[ids]
	# stone surface: two octaves of tileable noise + speckle (the noise must tile in both directions)
	n = max(w, h)
	nz = 0.6 * _vnoise(n, 32, rng) + 0.4 * _vnoise(n, 128, rng)
	nz = nz[:h, :w] if (h == n and w == n) else np.tile(_vnoise(min(w, h), 16, rng), (h // min(w, h), w // min(w, h)))
	speck = rng.normal(0, 0.018, (h, w))
	img = img * (1 + 0.07 * (nz - 0.5) + speck)[..., None]
	img = img * shade[..., None]
	img = img * (0.9 + 0.1 * hgt)[..., None]  # slight darkening as the edge rolls down
	gcol = _hex(pal[keys[2]]) * (1 + 0.06 * (rng.random((h, w)) - 0.5))[..., None]
	m = np.clip((g + 0.8 - e) / 1.6, 0, 1)[..., None]  # antialiased grout edge
	img = img * (1 - m) + gcol * m
	return np.clip(img, 0, 1)


def _save_png(img, path):
	h, w, _ = img.shape
	name = os.path.basename(path)
	if name in bpy.data.images:
		bpy.data.images.remove(bpy.data.images[name])
	im = bpy.data.images.new(name, w, h, alpha=False)
	rgba = np.ones((h, w, 4), dtype=np.float32)
	rgba[..., :3] = img[::-1]  # Blender pixels start at the bottom row
	im.pixels.foreach_set(rgba.ravel())
	im.filepath_raw = path
	im.file_format = "PNG"
	im.save()
	bpy.data.images.remove(im)


def tex_path(kind, world):
	return os.path.join(OUT, f"floor_{kind}_w{world}.png")


def make_textures(force=False):
	os.makedirs(OUT, exist_ok=True)
	pps = TILE_PX / TILE_STUDS
	for w in (1, 2):
		p = tex_path("tile", w)
		if force or not os.path.exists(p):
			_save_png(_bricks(TILE_PX, TILE_PX, pps, BRICK_L, BRICK_W, 0.5, PAL[w], ("a", "b", "grout"), 11 + w), p)
		p = tex_path("band", w)
		if force or not os.path.exists(p):
			bpx = TILE_PX / BAND_STUDS  # 128 px per stud, 256 px across = 2 studs
			_save_png(_bricks(TILE_PX, int(BAND_W * bpx), bpx, BAND_BLOCK, BAND_W, 0.0, PAL[w], ("band_a", "band_b", "band_grout"), 31 + w, edge_rows=True), p)


_MATS = {}


def material(kind, world):
	key = (kind, world)
	if key in _MATS:
		return _MATS[key]
	make_textures()
	m = bpy.data.materials.new(f"floor_{kind}_w{world}")
	m.use_nodes = True
	nt = m.node_tree
	bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
	tex = nt.nodes.new("ShaderNodeTexImage")
	tex.image = bpy.data.images.load(tex_path(kind, world), check_existing=True)
	tex.interpolation = "Cubic"
	nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
	bsdf.inputs["Roughness"].default_value = 0.85
	_MATS[key] = m
	return m


# --- Concentric UVs on a floor mesh ------------------------------------------------------------------------------------------
def texture_floor(ob, world, ring_w=RING_W, center=(0.0, 0.0), z_min=-1e9):
	"""Up-facing faces of ob get the tile material and concentric UVs round `center` (Blender XY, world space)."""
	me = ob.data
	mw = ob.matrix_world
	mi = len(me.materials)
	me.materials.append(material("tile", world))
	uv = me.uv_layers.new(name="UVMap") if not me.uv_layers else me.uv_layers[0]
	cx, cy = center
	n_tex = 0
	for poly in me.polygons:
		nrm = (mw.to_3x3() @ poly.normal).normalized()
		if abs(nrm.z) < 0.9:
			continue
		pts = [mw @ me.vertices[v].co for v in poly.vertices]
		if pts[0].z < z_min:
			continue
		mx = sum(p.x for p in pts) / len(pts) - cx
		my = sum(p.y for p in pts) / len(pts) - cy
		rc, ac = math.hypot(mx, my), math.atan2(my, mx)
		k = int(rc // ring_w)
		nt = max(1, round(math.tau * (k + 0.5) * ring_w / TILE_STUDS))  # whole tiles round the ring: no seam at the wrap
		for li, p in zip(poly.loop_indices, pts):
			a = math.atan2(p.y - cy, p.x - cx)
			a = ac + (a - ac + math.pi) % math.tau - math.pi  # unwrap next to the face's own angle
			r = math.hypot(p.x - cx, p.y - cy)
			uv.data[li].uv = (a / math.tau * nt, r / TILE_STUDS)
		poly.material_index = mi
		n_tex += 1
	me.update()
	return n_tex


# --- Raised stone bands ---------------------------------------------------------------------------------------------------
class Strip:
	"""Collects band segments with UVs; build() makes one mesh with the band material."""

	def __init__(self, name):
		self.name, self.v, self.f, self.uv = name, [], [], []

	def _quad(self, pts, uvs):
		i = len(self.v)
		self.v.extend(pts)
		self.f.append((i, i + 1, i + 2, i + 3))
		self.uv.extend(uvs)

	def path(self, centre, z, closed=False, skip=None, w=BAND_W, h=BAND_H, ch=BAND_CH):
		"""A band along a polyline of Blender (x, y) points; skip(x, y) -> True drops a segment (its midpoint).
		Cross-section: chamfer up, flat top, chamfer down (3 quads = 6 tris per segment)."""
		pts = list(centre) + ([centre[0]] if closed else [])
		s = 0.0
		for i in range(len(pts) - 1):
			a, b = pts[i], pts[i + 1]
			L = math.hypot(b[0] - a[0], b[1] - a[1])
			if L < 1e-6:
				continue
			def nrm(j):  # averaged normal at point j (mitred joins)
				p0 = pts[j - 1] if j > 0 else (pts[-2] if closed else pts[j])
				p1 = pts[j + 1] if j < len(pts) - 1 else (pts[1] if closed else pts[j])
				dx, dy = p1[0] - p0[0], p1[1] - p0[1]
				d = math.hypot(dx, dy) or 1
				return (-dy / d, dx / d)
			na, nb = nrm(i), nrm(i + 1)
			mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
			u0, u1 = s / BAND_STUDS, (s + L) / BAND_STUDS
			s += L
			if skip and skip(*mid):
				continue
			offs = (-w / 2, -w / 2 + ch, w / 2 - ch, w / 2)
			hs = (0.0, h, h, 0.0)
			vs = (0.0, 0.08, 0.92, 1.0)
			for j in range(3):
				o0, o1 = offs[j], offs[j + 1]
				q = [(a[0] + na[0] * o0, a[1] + na[1] * o0, z + hs[j]), (b[0] + nb[0] * o0, b[1] + nb[1] * o0, z + hs[j]),
					(b[0] + nb[0] * o1, b[1] + nb[1] * o1, z + hs[j + 1]), (a[0] + na[0] * o1, a[1] + na[1] * o1, z + hs[j + 1])]
				uvq = [(u0, vs[j]), (u1, vs[j]), (u1, vs[j + 1]), (u0, vs[j + 1])]
				self._quad(q, uvq)

	def ring(self, c, r, n, z, skip=None, a0=0.0):
		pts = [(c[0] + r * math.cos(a0 + k / n * math.tau), c[1] + r * math.sin(a0 + k / n * math.tau)) for k in range(n)]
		self.path(pts, z, closed=True, skip=skip)

	def build(self, col, world):
		me = bpy.data.meshes.new(self.name)
		me.from_pydata(self.v, [], self.f)
		me.update()
		uvl = me.uv_layers.new(name="UVMap")
		for li, l in enumerate(me.loops):
			uvl.data[li].uv = self.uv[l.vertex_index]
		me.materials.append(material("band", world))
		import bmesh

		bm = bmesh.new()  # faces wind either way depending on the path's direction: make every normal point up
		bm.from_mesh(me)
		for f in bm.faces:
			if f.normal.z < 0:
				f.normal_flip()
		bm.to_mesh(me)
		bm.free()
		ob = bpy.data.objects.new(self.name, me)
		col.objects.link(ob)
		return ob


def tris(ob):
	return sum(len(p.vertices) - 2 for p in ob.data.polygons)


# --- The layout draft's plateau (tools/blender/plaza/draft_sakura_hub.py) ---------------------------------------------------
def draft_bands(col, world, g, plateau):
	"""Bands on the draft plateau. g: the draft module's globals (polar, plateau, PIECE, piece_poly, _inside, F, ...).
	Roblox (x, z) -> Blender (x, -z). Returns {band: tris}."""
	polar, PIECE, piece_poly, inside, F, R, TOP = g["polar"], g["PIECE"], g["piece_poly"], g["_inside"], g["F"], g["R"], g["TOP"]
	COURT_R, GAP = g["COURT_R"], g["GAP"]
	z = TOP
	blocking = [piece_poly(PIECE[k]) for k in PIECE if k not in ("carpet", "court", "pad")]

	def rbx(x, zr):
		return (x, -zr)

	def roblox(xb, yb):
		return (xb, -yb)

	def on_carpet(x, zr, pad=9.2, t0=26.0, t1=95.0):
		t = x * F[0] + zr * F[1]
		o = x * R[0] + zr * R[1]
		return t0 < t < t1 and abs(o) < pad

	def in_piece(x, zr):
		return any(inside((x, zr), pp) for pp in blocking)

	counts = {}
	# 1) spawn ring: just outside the spawn terrace's lowest step (r 26), 36 segments
	s = Strip("Floor_Band_Spawn")
	s.ring((0, 0), 27.0, 36, z, skip=lambda xb, yb: on_carpet(*roblox(xb, yb), pad=8.0, t0=20.0))
	counts["spawn ring r 27"] = s
	# 2) inner plaza ring (the reference's inner ring, through the sakura islands' outer side): r 64, 56 segments
	s2 = Strip("Floor_Band_Inner")
	s2.ring((0, 0), 64.0, 56, z, skip=lambda xb, yb: on_carpet(*roblox(xb, yb)) or in_piece(*roblox(xb, yb)))
	counts["inner ring r 64"] = s2
	# 3) altar court rim: outside the court's gold coping (r 56 round the court centre), except the stairs' 50-wide notch
	cx, cz = PIECE["court"]["pos"]
	fx, fz = -cx / math.hypot(cx, cz), -cz / math.hypot(cx, cz)  # court front: toward the spawn

	def court_skip(xb, yb):
		x, zr = roblox(xb, yb)
		dx, dz = x - cx, zr - cz
		ahead, lat = dx * fx + dz * fz, abs(dx * fz - dz * fx)
		return (ahead > 0 and lat < 27.0) or not plateau.inside(x, zr, 2.5)

	s3 = Strip("Floor_Band_Court")
	s3.ring(rbx(cx, cz), COURT_R + 5.0, 48, z, skip=court_skip)
	counts["court rim r 57"] = s3
	# 4) both carpet edges: straight bands 7 to 9 off the carpet's centre line, 27 to 94 ahead (one segment each side)
	s4 = Strip("Floor_Band_Carpet")
	for sd in (-1, 1):
		o = sd * 8.0
		a = (F[0] * 27.0 + R[0] * o, F[1] * 27.0 + R[1] * o)
		b = (F[0] * 94.0 + R[0] * o, F[1] * 94.0 + R[1] * o)
		s4.path([rbx(*a), rbx(*b)], z)
	counts["carpet edges"] = s4
	# 5) plateau rim: 2 wide just inside the edge, under the railing; not in the Race Start gap or on the mossy bank
	s5 = Strip("Floor_Band_Rim")
	bs = list(np.arange(-180, 180, 4.0))
	pts = [rbx(*polar(b, plateau.rim(b) - 1.2)) for b in bs]

	def rim_skip(xb, yb):
		x, zr = roblox(xb, yb)
		b = g["bearing"](x, zr)[0]
		return (GAP[0] - 2 < b < GAP[1] + 2) or plateau.bank(b) > 0.02 or in_piece(x, zr)

	s5.path(pts, z, closed=True, skip=rim_skip)
	counts["plateau rim"] = s5
	out = {}
	for k, st in counts.items():
		ob = st.build(col, world)
		out[k] = tris(ob)
	return out


# --- Paved spawn terrace (owner 2026-11-30, F5: "the spawn terrace steps get the same paving") ------------------------------
# SpawnArea.TERRACE = {26, 20, 14}, TERRACE_STEP 0.8, TOP_Y 1 -> step tops y 1.8, 2.6, 3.4 (SPAWN_TOP). The plain stand-in
# steps (SpawnArea) keep collision; this mesh is drawn over them, so every face sits a little off the stand-in's faces.
TERRACE = ((26.0, 1.8), (20.0, 2.6), (14.0, 3.4))  # (radius, top y) bottom up
TERRACE_LIFT = 0.05  # paving 0.05 over each step top (as HubFloor at y 1.05)
TERRACE_OUT = 0.05  # risers 0.05 outside each stand-in step's side
TERRACE_DISC_R = 9.5  # the spawn disc (Showpiece: r 9.5, neon rim 9.0-9.5) is kept: the top step is paved from here out
TERRACE_SEG = 64  # quads round each ring
FLOOR_LIFT = 0.05  # HubFloor's paving at y 1.05


def terrace_faces():
	"""{"Paving": [(corners, uvs)], "Risers": [...]} in Blender coordinates (x, -z, y), spawn at the origin.
	Paving: up-facing annuli, U round the spawn with a whole number of 16-stud tiles per step, V = r / 16 (step edges at even
	radii fall on a grout line). Risers: outward-facing walls from the level below (floor or step, + lift) to the step's
	paving, kerb texture, U = arc / 8 studs with whole blocks, V across the middle 0.8 of the 2-stud kerb texture."""
	out = {"Paving": [], "Risers": []}
	n = TERRACE_SEG
	below = 1.0 + FLOOR_LIFT
	for i, (r, top) in enumerate(TERRACE):
		y = top + TERRACE_LIFT
		ro = r + TERRACE_OUT
		ri = TERRACE[i + 1][0] + TERRACE_OUT if i + 1 < len(TERRACE) else TERRACE_DISC_R
		nt = max(1, round(math.tau * (ri + ro) / 2 / TILE_STUDS))
		nb = max(1, round(math.tau * ro / BAND_STUDS))
		v0 = 0.5 - (y - below) / BAND_W / 2
		v1 = 0.5 + (y - below) / BAND_W / 2
		for k in range(n):
			a0, a1 = k / n * math.tau, (k + 1) / n * math.tau
			c0, s0, c1, s1 = math.cos(a0), math.sin(a0), math.cos(a1), math.sin(a1)
			u0, u1 = k / n * nt, (k + 1) / n * nt
			pts = [(ri * c0, ri * s0, y), (ro * c0, ro * s0, y), (ro * c1, ro * s1, y), (ri * c1, ri * s1, y)]
			uvs = [(u0, ri / TILE_STUDS), (u0, ro / TILE_STUDS), (u1, ro / TILE_STUDS), (u1, ri / TILE_STUDS)]
			out["Paving"].append((pts, uvs))  # counter-clockwise seen from above: faces up
			b0, b1 = k / n * nb, (k + 1) / n * nb
			pts = [(ro * c0, ro * s0, below), (ro * c1, ro * s1, below), (ro * c1, ro * s1, y), (ro * c0, ro * s0, y)]
			uvs = [(b0, v0), (b1, v0), (b1, v1), (b0, v1)]
			out["Risers"].append((pts, uvs))  # faces outward
		below = y
	return out


def mesh_from_faces(name, faces, mat=None):
	verts, polys, uvs = [], [], []
	for pts, uv in faces:
		i = len(verts)
		verts.extend(pts)
		polys.append(tuple(range(i, i + len(pts))))
		uvs.extend(uv)
	me = bpy.data.meshes.new(name)
	me.from_pydata(verts, [], polys)
	layer = me.uv_layers.new(name="UVMap")
	for k, u in enumerate(uvs):
		layer.data[k].uv = u
	if mat:
		me.materials.append(mat)
	me.update()
	return me


def build_terrace(col, world):
	"""The paved terrace as objects HubTerrace_Paving / HubTerrace_Risers (renders)."""
	f = terrace_faces()
	obs = []
	for part, kind in (("Paving", "tile"), ("Risers", "band")):
		ob = bpy.data.objects.new("HubTerrace_" + part, mesh_from_faces("HubTerrace_" + part, f[part], material(kind, world)))
		col.objects.link(ob)
		obs.append(ob)
	return obs
