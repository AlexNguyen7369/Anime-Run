"""Closed-form portal motion (goal blender-redo, deliverable br-portals). DRAFT: nothing here is in the game.

Pure math, no bpy: this file is the reference a Roblox client would port. Every moving piece's pose comes from the time t
(seconds) and a few named scalars (the fields, states and event curves); there is no simulation and no stored state.
stage.py keys Blender from pose() and writes the same sheet to tools/blender/portals/motion/*.json, so the two cannot differ.

Frame: portal-local studs, x right, y back (the front, where the player stands, is -y), z up. Roblox = (x, z, -y).
A mesh's long axis is its local +z.

Sheet:
  loop      seconds after which every piece is back where it began (every period divides it, or the piece has a twin)
  fields    name -> periodic scalar of t (see field())
  states    name -> a 0..1 scalar the client eases itself (near: a player is close; reduced is a separate sheet)
  events    name -> curves of the time since the event began (see curve()); the boss gate's "open"
  pieces    the moving rigid pieces (see pose())
  emitters  particle emitters; beams  lines between two pieces or points
"""

import math

TAU = math.tau


def frac(x):
	return x - math.floor(x)


def smooth(x):
	x = min(max(x, 0.0), 1.0)
	return x * x * (3 - 2 * x)


def field(f, t):
	"""A periodic scalar. u = frac(t / period + phase).
	sine    0.5 - 0.5 cos(2 pi u)                                   0..1, a breath
	wave    sin(2 pi u)                                              -1..1
	inhale  0 until rise, smooth to 1 at full, held to release, then exp(-damp v) cos(2 pi freq v) (1 - v)^2 with
	        v = (u - release) / (1 - release): tighten, hold, let go with overshoot
	beat    sum over hits (u0, k) of k * (d / width) * exp(1 - d / width), d = frac(u - u0): a thump, fast in, slow out
	step    0 until hold, then smooth to 1: used as turns, so 1 = one whole turn (dwell, then a turn)
	window  smooth up over (a, a + e), 1, smooth down over (b - e, b), else 0
	saw     u                                                        0..1, then jumps back (pair it with hump)
	hump    sin(pi u)                                                0 at both ends of the period
	ramp    0 until a, smooth to 1 at b, 1 after (jumps back at the period's end: pair it with a window)
	"""
	u = frac(t / f["period"] + f.get("phase", 0.0))
	s = f["shape"]
	if s == "sine":
		return 0.5 - 0.5 * math.cos(TAU * u)
	if s == "wave":
		return math.sin(TAU * u)
	if s == "inhale":
		a, b, c = f["rise"], f["full"], f["release"]
		if u < a:
			return 0.0
		if u < b:
			return smooth((u - a) / (b - a))
		if u < c:
			return 1.0
		v = (u - c) / (1 - c)
		return math.exp(-f["damp"] * v) * math.cos(TAU * f["freq"] * v) * (1 - v) ** 2
	if s == "beat":
		w, out = f["width"], 0.0
		for u0, k in f["hits"]:
			d = frac(u - u0)
			out += k * (d / w) * math.exp(1 - d / w)
		return out
	if s == "step":
		h = f["hold"]
		return 0.0 if u < h else smooth((u - h) / (1 - h))
	if s == "window":
		a, b, e = f["a"], f["b"], f["e"]
		return smooth((u - a) / e) * smooth((b - u) / e)
	if s == "saw":
		return u
	if s == "hump":
		return math.sin(math.pi * u)
	if s == "ramp":
		return smooth((u - f["a"]) / (f["b"] - f["a"]))
	raise ValueError(s)


def curve(c, tau):
	"""An event curve of tau = seconds since the event began (before it: tau < 0 gives the start value).
	ramp    smooth from 0 at t0 to 1 at t1, 1 after
	bump    smooth 0 -> 1 over (t0, t1), then smooth 1 -> 0 over (t1, t2)
	spring  0 before t0; after: exp(-damp d) sin(2 pi freq d), d = tau - t0: a kick that rings down
	shake   0 outside (t0, t1); inside: sin(2 pi freq tau) * smooth rise over the window: a tremble that builds
	"""
	s = c["shape"]
	if s == "ramp":
		return smooth((tau - c["t0"]) / (c["t1"] - c["t0"]))
	if s == "bump":
		if tau < c["t1"]:
			return smooth((tau - c["t0"]) / (c["t1"] - c["t0"]))
		return 1 - smooth((tau - c["t1"]) / (c["t2"] - c["t1"]))
	if s == "spring":
		d = tau - c["t0"]
		return 0.0 if d < 0 else math.exp(-c["damp"] * d) * math.sin(TAU * c["freq"] * d)
	if s == "shake":
		if tau < c["t0"] or tau > c["t1"]:
			return 0.0
		return math.sin(TAU * c["freq"] * tau) * smooth((tau - c["t0"]) / (c["t1"] - c["t0"]))
	raise ValueError(s)


def env(sheet, t, states=None, event_at=None):
	"""Every named scalar at time t. states: {name: 0..1}. event_at: {event: start time} for events that have begun."""
	e = {k: field(f, t) for k, f in sheet.get("fields", {}).items()}
	for k in sheet.get("states", {}):
		e[k] = 0.0
	for name, ev in sheet.get("events", {}).items():
		tau = t - event_at[name] if event_at and name in event_at else -1e9
		for k, c in ev["curves"].items():
			e[k] = curve(c, tau)
	e.update(states or {})
	return e


# --- small vector and quaternion helpers (w, x, y, z) ---
def add(a, b):
	return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def sub(a, b):
	return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def mul(a, k):
	return (a[0] * k, a[1] * k, a[2] * k)


def dot(a, b):
	return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
	return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def norm(a):
	n = math.sqrt(dot(a, a))
	return mul(a, 1 / n) if n > 1e-9 else (0.0, 0.0, 1.0)


def lerp(a, b, k):
	return tuple(x + (y - x) * k for x, y in zip(a, b))


def qmul(a, b):
	aw, ax, ay, az = a
	bw, bx, by, bz = b
	return (aw * bw - ax * bx - ay * by - az * bz, aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw)


def qaxis(axis, angle):
	a = norm(axis)
	s = math.sin(angle / 2)
	return (math.cos(angle / 2), a[0] * s, a[1] * s, a[2] * s)


def qbasis(x, y, z):
	"""Quaternion of the rotation whose columns are x, y, z (orthonormal, right-handed)."""
	m00, m01, m02 = x[0], y[0], z[0]
	m10, m11, m12 = x[1], y[1], z[1]
	m20, m21, m22 = x[2], y[2], z[2]
	tr = m00 + m11 + m22
	if tr > 0:
		s = math.sqrt(tr + 1) * 2
		return (0.25 * s, (m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s)
	if m00 > m11 and m00 > m22:
		s = math.sqrt(1 + m00 - m11 - m22) * 2
		return ((m21 - m12) / s, 0.25 * s, (m01 + m10) / s, (m02 + m20) / s)
	if m11 > m22:
		s = math.sqrt(1 + m11 - m00 - m22) * 2
		return ((m02 - m20) / s, (m01 + m10) / s, 0.25 * s, (m12 + m21) / s)
	s = math.sqrt(1 + m22 - m00 - m11) * 2
	return ((m10 - m01) / s, (m02 + m20) / s, (m12 + m21) / s, 0.25 * s)


def qrot(q, v):
	"""v turned by q."""
	return qmul(qmul(q, (0.0, v[0], v[1], v[2])), (q[0], -q[1], -q[2], -q[3]))[1:]


def qnlerp(a, b, k):
	if sum(x * y for x, y in zip(a, b)) < 0:
		b = tuple(-x for x in b)
	q = tuple(x + (y - x) * k for x, y in zip(a, b))
	n = math.sqrt(sum(x * x for x in q)) or 1.0
	return tuple(x / n for x in q)


def osc(o, t):
	"""{amp, period, phase} -> amp * sin(2 pi (t / period + phase)); None -> 0."""
	return o["amp"] * math.sin(TAU * (t / o["period"] + o.get("phase", 0.0))) if o else 0.0


def _pose(p, t, e):
	def g(ch):
		return sum(e.get(k, 0.0) * v.get(ch, 0.0) for k, v in p.get("gains", {}).items())

	axis = norm(p.get("axis", (0, 0, 1)))
	fade = 1.0
	if p["path"] == "orbit":
		# an ellipse about centre in the plane of ref and axis x ref; phase and swing in turns
		ref = norm(p["ref"])
		side = cross(axis, ref)
		turn = p.get("phase", 0.0) + (t / p["period"] if p.get("period") else 0.0) + osc(p.get("swing"), t) + g("angle")
		ang = TAU * turn
		r = p["radius"] * (1 + osc(p.get("breathe"), t) + g("radius"))
		ra, rb = r, r * (1 - p.get("ecc", 0.0))
		lift = osc(p.get("bob"), t) + g("axial")
		centre = add(p["centre"], mul(p.get("drift", (0, 0, 0)), g("drift")))
		pos = add(add(centre, add(mul(ref, ra * math.cos(ang)), mul(side, rb * math.sin(ang)))), mul(axis, lift))
		sign = -1.0 if p.get("period", 0) < 0 else 1.0
		tangent = norm(mul(add(mul(ref, -ra * math.sin(ang)), mul(side, rb * math.cos(ang))), sign))
		look = add(centre, mul(axis, lift * p.get("look_lift", 1.0)))
	elif p["path"] == "stream":
		# from -> to once per period, s = u^ease (ease > 1 speeds up, < 1 slows down), on a helix about the line;
		# the piece is scaled to nothing at both ends (fade in, out: fractions of the period) so the wrap is unseen
		a, b = p["from"], p["to"]
		u = frac(t / p["period"] + p.get("phase", 0.0) + g("angle"))
		s = u ** p.get("ease", 1.0)
		if p.get("back"):  # out and back: s runs 0 -> 1 -> 0, hanging at the far end
			s = 1 - abs(2 * u - 1) ** p["back"]
		d = norm(sub(b, a))
		e1 = norm(cross(d, (0, 0, 1) if abs(d[2]) < 0.9 else (1, 0, 0)))
		e2 = cross(d, e1)
		h = p.get("helix") or {"r0": 0.0, "r1": 0.0, "turns": 0.0}
		rad = (h["r0"] + (h["r1"] - h["r0"]) * s) * (1 + g("radius"))
		ha = TAU * (h.get("phase", 0.0) + h["turns"] * (u if p.get("back") else s) + (t / h["period"] if h.get("period") else 0.0))
		pos = add(lerp(a, b, s + g("axial")), add(mul(e1, rad * math.cos(ha)), mul(e2, rad * math.sin(ha))))
		tangent = d if not p.get("back") or u < 0.5 else mul(d, -1)
		fi, fo = p.get("fade", (0.15, 0.15))
		fade = smooth(u / fi) * smooth((1 - u) / fo)
		axis = d
		look = lerp(a, b, s)
	else:  # fixed
		pos = add(p["centre"], mul(axis, osc(p.get("bob"), t) + g("axial")))
		tangent = norm(p.get("ref", (1, 0, 0)))
		look = add(pos, axis)
	face = p.get("face", "fixed")
	if face == "centre":
		z = norm(sub(look, pos))
	elif face == "out":
		z = norm(sub(pos, look))
	elif face == "path":
		z = tangent
	elif face == "axis":
		z = axis
	else:
		z = None
	if z is None:
		q = (1.0, 0.0, 0.0, 0.0)
	else:
		up = axis if abs(dot(axis, z)) < 0.98 else tangent
		if abs(dot(up, z)) > 0.98:
			up = (1.0, 0.0, 0.0)
		x = norm(cross(up, z))
		q = qbasis(x, cross(z, x), z)
	gim = p.get("gimbal")
	if gim:  # the whole orbit turned about a line through its centre (a ring tumbling on a diameter); turns
		qa = qaxis(gim["axis"], TAU * ((t / gim["period"] if gim.get("period") else 0.0) + gim.get("phase", 0.0) + g("gimbal")))
		pos = add(p["centre"], qrot(qa, sub(pos, p["centre"])))
		q = qmul(qa, q)
	for ax, deg in zip(((1, 0, 0), (0, 1, 0), (0, 0, 1)), p.get("tilt", (0, 0, 0))):
		if deg:
			q = qmul(q, qaxis(ax, math.radians(deg)))
	for tg in p.get("tilt_gains", []):  # an extra lean, degrees per unit of a named scalar, about a local axis
		q = qmul(q, qaxis(tg["axis"], math.radians(tg["deg"] * e.get(tg["by"], 0.0))))
	wob = p.get("wobble")
	if wob:
		q = qmul(q, qaxis(wob["axis"], math.radians(osc(wob, t))))
	sp = p.get("spin")
	if sp:
		q = qmul(q, qaxis(sp["axis"], TAU * ((t / sp["period"] if sp.get("period") else 0.0) + sp.get("phase", 0.0) + g("spin"))))
	k = max(p.get("scale", 1.0) * (1 + g("scale")) * fade, 0.0)
	scale = (k, k, k * max(1 + g("stretch"), 0.0))
	glow = max(p.get("glow", 1.0) + g("glow"), 0.0)
	alpha = min(max(p.get("alpha", 1.0) + g("alpha"), 0.0), 1.0)
	return pos, q, scale, glow, alpha


def pose(p, t, e):
	"""(position, quaternion wxyz, scale xyz, glow, alpha) of piece p at time t with the scalars e (from env()).
	A piece with "blend": {"by": name, "from": {...}, "to": {...}} is two motions mixed by the scalar: position, scale, glow
	and alpha linear, rotation normalised-linear. Shared keys sit on the piece itself.

	Keys of a piece (every angle-like number is in turns unless it says degrees; every period in seconds, negative = backwards):
	  path "orbit"   centre, axis (the orbit plane's normal), ref (the direction of turn 0), radius, ecc (the second
	                 semi-axis is radius * (1 - ecc)), period (0 or absent: it does not go round), phase,
	                 swing {amp, period, phase} (a to-and-fro along the orbit), breathe {amp, period, phase} (radius,
	                 as a fraction), bob {amp, period, phase} (studs along the axis), drift (a vector the centre moves
	                 along, by the gains' "drift"), gimbal {axis, period, phase} (the whole orbit turned about a line
	                 through its centre)
	  path "stream"  from, to, period, phase, ease (s = u^ease) or back (out and back), helix {r0, r1, turns, phase,
	                 period}, fade (in, out: fractions of the period over which the piece grows from and shrinks to nothing)
	  path "fixed"   centre, axis, bob
	  facing         face: "centre" (local +z at the orbit's centre), "out", "path" (along the motion), "axis", or
	                 absent (the portal's own axes); then tilt (degrees about local x, y, z), tilt_gains [{by, axis,
	                 deg}], wobble {axis, amp (degrees), period, phase}, spin {axis, period, phase}
	  look           scale (1), glow (1), alpha (1)
	  gains          {scalar name: {channel: amount}}: each channel adds amount * scalar. Channels: angle (turns; a
	                 stream's phase), radius (fraction), axial (studs along the axis; a stream: fraction of its run),
	                 drift, gimbal, spin (turns), scale (fraction), stretch (fraction, local z only), glow, alpha
	  bookkeeping    name, mesh (what stage.py builds: kind, size, seed, mats, args, add), tris, parts, from_mesh
	"""
	b = p.get("blend")
	if not b:
		return _pose(p, t, e)
	base = {k: v for k, v in p.items() if k != "blend"}
	A, B = _pose({**base, **b["from"]}, t, e), _pose({**base, **b["to"]}, t, e)
	k = min(max(e.get(b["by"], 0.0), 0.0), 1.0)
	return lerp(A[0], B[0], k), qnlerp(A[1], B[1], k), lerp(A[2], B[2], k), A[3] + (B[3] - A[3]) * k, A[4] + (B[4] - A[4]) * k


def particle(em, i, n, t):
	"""Stand-in for one of an emitter's n = rate * lifetime live particles, so a draft can show them: (age 0..1, offset from
	its birth point). Deterministic; the game uses a real ParticleEmitter with the same rate, lifetime, speed and spread."""
	life = em["lifetime"]
	h1, h2, h3 = frac(math.sin(i * 12.9898 + 4.1) * 43758.5453), frac(math.sin(i * 78.233 + 1.7) * 24634.6345), frac(math.sin(i * 39.425 + 9.2) * 12414.1337)
	u = frac(t / life + (i + h3) / n)
	age = u * life
	d = norm(em.get("dir", (0, 0, 1)))
	e1 = norm(cross(d, (0, 0, 1) if abs(d[2]) < 0.9 else (1, 0, 0)))
	e2 = cross(d, e1)
	sp = math.radians(em.get("spread", 20)) * math.sqrt(h1)
	v = add(mul(d, math.cos(sp)), mul(add(mul(e1, math.cos(TAU * h2)), mul(e2, math.sin(TAU * h2))), math.sin(sp)))
	speed = em["speed"] * (0.7 + 0.6 * h3)
	acc = em.get("accel", (0, 0, 0))
	off = add(mul(v, speed * age), mul(acc, 0.5 * age * age))
	return u, off, t - age, (h1, h2, h3)


def reduced(sheet):
	"""The Reduced Motion sheet (the player's ReduceEffects): slow drift only. From the sheet's own "reduced" block:
	every period times "slow"; no field and no reaction state moves anything (a state of kind "mode", such as a locked gate, still applies) (their gains and leans are dropped; swing, breathing and
	wobble too); the event curves named in "zero" stay 0, the others still run, so a gate still changes state; the pieces
	named in "hide" are absent; no emitters and no beams."""
	r = sheet.get("reduced", {})
	k = r.get("slow", 4.0)
	live = {c for ev in sheet.get("events", {}).values() for c in ev["curves"]} | {n for n, st in sheet.get("states", {}).items() if st.get("kind") == "mode"}

	def slow(p):
		q = {}
		for key, v in p.items():
			if key in ("swing", "breathe", "wobble"):
				continue
			if key == "gains":
				q[key] = {name: g for name, g in v.items() if name in live}
			elif key == "tilt_gains":
				q[key] = [g for g in v if g["by"] in live]
			elif key == "blend":
				q[key] = {"by": v["by"], "from": slow(v["from"]), "to": slow(v["to"])}
			elif isinstance(v, dict) and "period" in v:
				q[key] = {**v, "period": v["period"] * k}
			elif key == "period":
				q[key] = v * k
			else:
				q[key] = v
		return q

	out = {key: v for key, v in sheet.items() if key not in ("pieces", "emitters", "beams", "fields", "counts", "events")}
	out["loop"] = sheet["loop"] * k
	out["fields"] = {}
	flat = {"shape": "ramp", "t0": 1e9, "t1": 2e9}
	out["events"] = {n: {**ev, "curves": {c: (flat if c in r.get("zero", []) else v) for c, v in ev["curves"].items()}} for n, ev in sheet.get("events", {}).items()}
	out["pieces"] = [slow(p) for p in sheet["pieces"] if p["name"] not in r.get("hide", [])]
	out["emitters"], out["beams"] = [], []
	return out


def extent(sheet, states=None, event_at=None, step=0.1):
	"""Where the pieces go over one loop: ((min x, y, z), (max x, y, z)) of their centres, and the fastest centre speed in
	studs per second (pieces scaled under a third of their rest size, as a stream's are at its two ends, are left out of
	the speed; a piece's rest size is its own "scale" when that is 0.1 or more, as the World Portal's small shards, else 1).
	For checking a footprint and a budget without Blender."""
	lo, hi, fast = [1e9] * 3, [-1e9] * 3, 0.0
	n = round(sheet["loop"] / step)
	dt = 0.004
	for p in sheet["pieces"]:
		rest = p.get("scale", 1.0) if p.get("scale", 1.0) >= 0.1 else 1.0
		for i in range(n + 1):
			t = i * step
			pos, _, sc, _, _ = pose(p, t, env(sheet, t, states, event_at))
			if sc[0] > 0.05 * rest:
				lo = [min(a, b) for a, b in zip(lo, pos)]
				hi = [max(a, b) for a, b in zip(hi, pos)]
			if sc[0] > 0.33 * rest:
				nxt = pose(p, t + dt, env(sheet, t + dt, states, event_at))
				if nxt[2][0] > 0.33 * rest:
					fast = max(fast, math.dist(pos, nxt[0]) / dt)
	return tuple(round(x, 1) for x in lo), tuple(round(x, 1) for x in hi), round(fast, 1)
