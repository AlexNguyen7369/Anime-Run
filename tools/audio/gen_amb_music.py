"""Lane amb_music: biome ambience loops + one-shots, in-house music fallbacks + stings (audio rehaul Phase 1).

Run: /home/dev/AnimeRun/audio-venv/bin/python -I gen_amb_music.py [key-substring ...]
Everything is synthesized here from oscillators, noise and filters (shared kit synth.py). Melodies are original,
hand-written below as scale degrees; nothing imitates any show's theme, jingle or voice.

Loops are built periodic: every note/event is placed modulo the loop length, and every effect with memory
(filters, reverb, delay) runs on two copies back to back with the second copy kept ("circ"), so the wrap is
sample-exact. Loops are mastered without the kit's 3 ms edge fade (render_loop) so there is no dip at the wrap.
"""

import json
import math
import os
import sys
import tempfile
from multiprocessing import Pool

sys.path.insert(0, "/home/dev/AnimeRun/agents/audio/tools/audio")
import numpy as np  # noqa: E402
import synth as S  # noqa: E402

SR = S.SR
LANE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(LANE, "out")


# ======================================================================= shared helpers


def n_of(t):
	return int(round(t * SR))


def circ(fn, x):
	"""Run an effect with memory on a periodic signal: steady state of the second copy."""
	L = len(x)
	y = fn(np.concatenate([x, x]))
	return y[L : 2 * L].astype(np.float32)


def chorus2(x, depth=0.003, rate=0.8):
	"""Kit chorus is mono-only: run it per channel, right side phase-offset rate for width."""
	if x.ndim == 1:
		return S.chorus(x, depth, rate)
	return np.stack([S.chorus(x[:, 0], depth, rate), S.chorus(x[:, 1], depth, rate * 1.13)], axis=1)


def glide_hold(f0, f1, tg, d):
	"""Pitch glide over tg seconds, then hold f1 to d seconds."""
	g = S.glide(f0, f1, tg)
	return np.concatenate([g, np.full(max(0, n_of(d) - len(g)), f1)])


def st(x):
	return x if x.ndim == 2 else np.stack([x, x], axis=1)


def add_wrap(buf, sig, i):
	"""Add sig into periodic buf starting at sample i (wraps)."""
	L = len(buf)
	n = len(sig)
	pos = 0
	i %= L
	while pos < n:
		j = (i + pos) % L
		m = min(n - pos, L - j)
		buf[j : j + m] += sig[pos : pos + m]
		pos += m


def smooth(n, rate, r, lo=0.0, hi=1.0, periodic=True):
	"""Smooth random curve (cosine-interpolated points, `rate` points per second). Periodic if asked."""
	k = max(3, int(n / SR * rate))
	pts = r.uniform(lo, hi, k)
	if periodic:
		pts = np.append(pts, pts[0])
	else:
		pts = np.append(pts, r.uniform(lo, hi))
	pos = np.arange(n) / n * k
	i = np.floor(pos).astype(int)
	u = pos - i
	w = (1 - np.cos(np.pi * u)) / 2
	return (pts[i] * (1 - w) + pts[i + 1] * w).astype(np.float32)


def eqp_loop(x, xf):
	"""Equal-power loop for uncorrelated material (noise beds): output len(x) - xf seconds."""
	k = n_of(xf)
	u = np.linspace(0, 1, k, dtype=np.float32)
	a, b = np.cos(u * np.pi / 2), np.sin(u * np.pi / 2)
	if x.ndim == 2:
		a, b = a[:, None], b[:, None]
	joined = x[-k:] * a + x[:k] * b
	return np.concatenate([joined, x[k:-k]]).astype(np.float32)


def render_loop(x, key, family, meta):
	"""S.render without the edge fade (a fade would dip at the loop point)."""
	with tempfile.TemporaryDirectory() as d:
		w = os.path.join(d, "x.wav")
		S.write_wav(w, x)
		ogg = S.master(w, os.path.join(OUT, family, f"{key}.ogg"), family, stereo=True)
	info = S.measure(ogg)
	info.update({"key": key, "family": family, "file": os.path.relpath(ogg, LANE)})
	info.update(meta)
	return info


def render_shot(x, key, family, meta, stereo):
	info = S.render(x, key, family, os.path.join(OUT, family), stereo=stereo, meta=meta)
	info["file"] = os.path.relpath(os.path.join(OUT, family, f"{key}.ogg"), LANE)
	return info


def finish(x, drive=1.6, tilt=0.7):
	"""Master-bus glue: high-pass, presence/air lift (phones), peak to 1, gentle tanh limiting (periodic-safe)."""
	x = circ(lambda y: S.hp(y, 35) + tilt * S.hp(y, 2800), x)
	x = S.norm_peak(x, 1.0)
	return (np.tanh(x * drive) / np.tanh(drive)).astype(np.float32)


# ======================================================================= ambience layers (mono unless noted)


def bands(noise, centers, r, n, rate=0.15, q=1.25, lo=0.15):
	out = np.zeros(n, np.float32)
	for c in centers:
		out += S.bp(noise, c / q, c * q) * smooth(n, rate, r, lo, 1.0)
	return out


def wind(n, r, centers, rate=0.12, q=1.3, gust=(0.25, 1.0), color="pink"):
	"""Stereo wind: decorrelated noise per side, shared gust envelope, moving band gains."""
	g = smooth(n, rate * 0.7, r, *gust) ** 1.6
	sides = []
	for _ in range(2):
		nz = S.noise(n / SR, r, color)[:n]
		sides.append(bands(nz, centers, r, n, rate, q) * g)
	return np.stack(sides, axis=1)


def whistle(n, r, centers, rate=0.1, width=0.03):
	"""Narrow resonant howl/whistle bands (hollow wind)."""
	out = np.zeros(n, np.float32)
	nz = S.noise(n / SR, r, "white")[:n]
	for c in centers:
		drift = 1 + 0.02 * (smooth(n, 0.08, r, -1, 1))
		band = S.bp(nz, c * (1 - width), c * (1 + width), order=2)
		out += band * smooth(n, rate, r, 0, 1) ** 2 * drift
	return S.norm_peak(out, 1.0)


def rumble(n, r, cut=90, rate=0.1, lo=0.3):
	x = S.lp(S.noise(n / SR, r, "brown")[:n], cut, order=4)
	return S.norm_peak(x, 1.0) * smooth(n, rate, r, lo, 1.0)


def sparse(n, r, per_sec, kernel, amp=(0.2, 1.0)):
	"""Random impulses convolved with a kernel (crackles, clicks, drips)."""
	from scipy import signal

	imp = np.zeros(n, np.float32)
	k = r.poisson(per_sec * n / SR)
	pos = r.integers(0, n, k)
	imp[pos] += r.uniform(*amp, k) ** 2 * r.choice([-1, 1], k)
	y = signal.fftconvolve(np.concatenate([imp, imp[: len(kernel)]]), kernel)[: n + len(kernel)]
	out = y[:n].copy()
	out[: len(kernel)] += y[n : n + len(kernel)]  # wrap the last events' tails
	return out.astype(np.float32)


def crack_kernel(r, ms, lo, hi):
	d = ms / 1000
	return (S.bp(S.noise(d, r), lo, hi) * S.env_exp(d, 6 / d)).astype(np.float32)


def crackle(n, r, per_sec=14, bright=1.0):
	k1 = crack_kernel(r, 4, 1800 * bright, 9000)
	k2 = crack_kernel(r, 14, 500 * bright, 4000)
	return S.norm_peak(sparse(n, r, per_sec, k1) + 0.6 * sparse(n, r, per_sec * 0.35, k2), 1.0)


def drone(n, r, freqs, beat=0.13, bright=0.0):
	t = np.arange(n) / SR
	out = np.zeros(n, np.float32)
	for i, f in enumerate(freqs):
		det = f * (1 + 0.0015 * (i + 1))
		x = np.sin(2 * np.pi * f * t) + 0.7 * np.sin(2 * np.pi * det * t + i)
		if bright:
			x += bright * np.sin(2 * np.pi * 2 * f * t + 0.5) + bright * 0.4 * np.sin(2 * np.pi * 3 * f * t)
		out += (x * (0.6 + 0.4 * np.sin(2 * np.pi * beat * (i + 1) * 0.37 * t + i))).astype(np.float32)
	return S.norm_peak(out, 1.0)


def chirp_call(r):
	"""A small songbird phrase: 2-5 fast gliding sine chirps."""
	out = np.zeros(0, np.float32)
	base = r.uniform(2600, 4200)
	at = 0.0
	for _ in range(r.integers(2, 6)):
		d = r.uniform(0.05, 0.13)
		f0, f1 = base * r.uniform(0.8, 1.2), base * r.uniform(0.7, 1.5)
		c = S.sine(S.glide(f0, f1, d), d) * np.sin(np.linspace(0, np.pi, n_of(d))) ** 2
		c = c * (1 + 0.3 * S.sine(r.uniform(40, 90), d))
		out = S.place(out, c.astype(np.float32), at)
		at += d + r.uniform(0.02, 0.12)
	return out


def place_events(n, r, per_min, make, pan_w=0.8, gain=(0.4, 1.0)):
	buf = np.zeros((n, 2), np.float32)
	k = max(1, int(round(per_min * n / SR / 60)))
	for _ in range(k):
		ev = make(r) * r.uniform(*gain)
		add_wrap(buf, S.pan(ev.astype(np.float32), r.uniform(-pan_w, pan_w)), int(r.integers(0, n)))
	return buf


def crickets(n, r, f=4800, rate=38):
	t = np.arange(n) / SR
	nz = S.bp(S.noise(n / SR, r)[:n], f * 0.85, f * 1.15)
	pulse = (np.sin(2 * np.pi * rate * t) > 0.3).astype(np.float32)
	pulse = S.lp(pulse, 300)
	phrase = (smooth(n, 0.5, r, -1, 1) > 0.1).astype(np.float32)
	phrase = S.lp(phrase, 8)
	return S.norm_peak(nz * pulse * phrase, 1.0)


def hum(n, f=60, buzz=0.3):
	t = np.arange(n) / SR
	x = np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * 2 * f * t) + 0.25 * np.sin(2 * np.pi * 3 * f * t)
	sq = np.sign(np.sin(2 * np.pi * 2 * f * t))
	x = x + buzz * S.lp(sq.astype(np.float32), 2500)
	return S.norm_peak(x.astype(np.float32), 1.0)


def swell_waves(n, r, period=(6, 10)):
	"""Surf: pink noise under a wave envelope (built periodic)."""
	nz = S.lp(S.noise(n / SR, r, "pink")[:n], 1400)
	env = np.zeros(n, np.float32)
	at = 0
	while at < n:
		d = n_of(r.uniform(*period))
		seg = np.sin(np.linspace(0, np.pi, d)) ** 3
		add_wrap(env, seg.astype(np.float32), at)
		at += int(d * r.uniform(0.55, 0.8))
	return nz * env


def bubbles(n, r, per_sec=6):
	buf = np.zeros(n, np.float32)
	for _ in range(r.poisson(per_sec * n / SR)):
		d = r.uniform(0.025, 0.07)
		f0 = r.uniform(90, 220)
		b = S.sine(S.glide(f0, f0 * r.uniform(1.8, 3), d), d) * S.env_exp(d, 50)
		add_wrap(buf, (b * r.uniform(0.2, 1)).astype(np.float32), int(r.integers(0, n)))
	return S.lp(buf, 1200)


def drip(r):
	d = 0.09
	f = r.uniform(900, 1700)
	x = S.sine(S.glide(f, f * 1.9, d, 0.6), d) * S.env_exp(d, 45)
	return S.reverb(x.astype(np.float32), r, size=1.8, mix=0.45, damp=5000)


# ======================================================================= one-shot makers (mono, 1-4 s)


def os_drake(r):
	d = 2.2
	f = S.glide(r.uniform(170, 210), r.uniform(95, 120), d, 0.7)
	x = S.saw(f, d) * (1 + 0.6 * S.sine(r.uniform(26, 34), d))
	x = S.bp(x, 300, 1400) + 0.4 * S.bp(S.noise(d, r), 600, 2500)
	x = x * S.env_adsr(d, 0.25, 0.4, 0.7, 1.0)
	return S.reverb(S.lp(x, 1800), r, size=2.6, mix=0.55, damp=2500)


def os_chime(r, base=1568, count=(3, 6), decay=2.2):
	out = np.zeros(0, np.float32)
	penta = [0, 2, 4, 7, 9, 12, 14]
	for _ in range(r.integers(*count)):
		f = base * 2 ** (r.choice(penta) / 12)
		out = S.place(out, S.bell(f, 1.6, decay=decay, bright=0.7) * r.uniform(0.4, 1), r.uniform(0, 0.9))
	return S.reverb(out, r, size=2.2, mix=0.35, damp=7000)


def os_bell_toll(r, f=110.0, dur=4.0, bright=0.8):
	x = S.bell(f, dur, decay=0.55, bright=bright) + 0.5 * S.bell(f * 2.01, dur, decay=0.9, bright=0.5)
	x = x * (1 + 0.15 * S.sine(1.7, dur))
	return S.reverb(S.norm_peak(x, 1.0), r, size=3.0, mix=0.4, damp=4000)


def os_crumble(r, low=False):
	d = 2.6
	out = np.zeros(n_of(d), np.float32)
	k = r.integers(14, 26)
	for i in range(k):
		at = r.uniform(0, 1.4) * (i / k) ** 0.5 * 1.3
		cd = r.uniform(0.02, 0.09)
		lo_f = r.uniform(250, 900) * (0.4 if low else 1)
		c = S.bp(S.noise(cd, r), lo_f, lo_f * 4) * S.env_exp(cd, 50) * r.uniform(0.3, 1)
		out = S.place(out, c.astype(np.float32), at)
	out += 0.6 * S.norm_peak(S.lp(S.noise(d, r, "brown"), 160), 1.0) * S.env_adsr(d, 0.05, 0.5, 0.4, 1.4)
	return S.reverb(out, r, size=2.0, mix=0.35, damp=3000)


def os_metal_creak(r, low=False):
	d = 2.4 if not low else 3.5
	base = r.uniform(55, 75) * (0.6 if low else 1)
	f = base * (1 + 0.12 * smooth(n_of(d), 2.5, r, -1, 1, periodic=False))
	x = S.saw(f, d) * (0.6 + 0.4 * np.abs(smooth(n_of(d), 9, r, -1, 1, periodic=False)))
	y = S.bp(x, 300, 600) + 0.8 * S.bp(x, 1100, 1500) + 0.5 * S.bp(x, 2300, 2700)
	y = y * S.env_adsr(d, 0.2, 0.3, 0.8, 0.8)
	return S.reverb(y.astype(np.float32), r, size=2.4, mix=0.45, damp=3000)


def os_zap(r):
	d = 1.1
	n = n_of(d)
	t = np.arange(n) / SR
	gate = (smooth(n, 40, r, 0, 1, periodic=False) > 0.45).astype(np.float32)
	x = np.sign(np.sin(2 * np.pi * 120 * t)) * 0.5 + S.hp(S.noise(d, r), 2500)
	x = S.lp(x.astype(np.float32), 6000) * S.lp(gate, 400) * S.env_adsr(d, 0.005, 0.2, 0.7, 0.4)
	return S.reverb(x.astype(np.float32), r, size=1.0, mix=0.2)


def os_ghost_whoosh(r):
	d = 2.4
	nz = S.noise(d, r)
	f = np.concatenate([S.glide(400, 2400, d * 0.55, 0.8), S.glide(2400, 500, d * 0.45 + 0.01)])
	x = S.sweep_filter(nz, f, q=4.0) * np.sin(np.linspace(0, np.pi, n_of(d))) ** 2
	tone = S.sine(f[: n_of(d)] * 0.5, d) * 0.15 * np.sin(np.linspace(0, np.pi, n_of(d)))
	return S.reverb((x + tone).astype(np.float32), r, size=2.6, mix=0.5, damp=6000)


def os_steam(r):
	d = 2.0
	x = S.hp(S.noise(d, r), 2500) * S.env_adsr(d, 0.01, 0.25, 0.55, 1.2)
	x += 0.3 * S.bp(S.noise(d, r), 400, 1200) * S.env_exp(d, 3)
	return S.reverb(x.astype(np.float32), r, size=1.2, mix=0.2)


def os_klaxon(r):
	d = 3.6
	out = np.zeros(n_of(d), np.float32)
	for i in range(4):
		f = 392 if i % 2 == 0 else 330
		seg = S.lp(S.square(f, 0.8) + 0.5 * S.square(f * 1.5, 0.8), 1400) * S.env_adsr(0.8, 0.03, 0.1, 0.8, 0.1)
		out = S.place(out, seg.astype(np.float32), i * 0.85)
	out = S.bp(out, 250, 1600)
	return S.reverb(out, r, size=3.2, mix=0.65, damp=2000)


def os_train_pass(r):
	d = 4.0
	n = n_of(d)
	env = np.sin(np.linspace(0, np.pi, n)) ** 2
	x = S.lp(S.noise(d, r, "brown"), 250) * 0.7 + 0.3 * S.bp(S.noise(d, r, "pink"), 300, 1500)
	clack = np.zeros(n, np.float32)
	for k in range(int(d / 0.19)):
		at = k * 0.19 + (0.06 if k % 2 else 0)
		cd = 0.05
		c = S.bp(S.noise(cd, r), 150, 700) * S.env_exp(cd, 60)
		i = n_of(at)
		clack[i : i + len(c)] += c[: max(0, n - i)]
	return S.reverb(((x + 0.6 * clack) * env).astype(np.float32), r, size=2.0, mix=0.3, damp=2500)


def os_chitter(r):
	d = 1.2
	out = np.zeros(n_of(d), np.float32)
	at = 0
	while at < d - 0.1:
		burst = r.uniform(0.08, 0.25)
		rate = r.uniform(35, 60)
		for k in range(int(burst * rate)):
			cd = 0.006
			c = S.bp(S.noise(cd, r), 2500, 6500) * S.env_exp(cd, 900)
			out = S.place(out, c.astype(np.float32), at + k / rate)
		at += burst + r.uniform(0.05, 0.2)
	return S.reverb(out[: n_of(d)], r, size=0.8, mix=0.2)


def os_boom(r, f=42, d=3.5):
	x = S.sine(glide_hold(f * 1.6, f, 0.4, d), d) * S.env_exp(d, 1.6)
	x += 0.8 * S.norm_peak(S.lp(S.noise(d, r, "brown"), 200), 1.0) * S.env_adsr(d, 0.02, 0.6, 0.4, 2.0)
	return S.reverb(x.astype(np.float32), r, size=3.0, mix=0.35, damp=1500)


def os_thunder(r):
	d = 4.0
	n = n_of(d)
	crack = S.hp(S.noise(0.25, r), 1500) * S.env_exp(0.25, 14)
	roll = S.lp(S.noise(d, r, "brown"), 320)
	env = np.zeros(n, np.float32)
	for _ in range(5):
		at = n_of(r.uniform(0.05, 1.8))
		seg = S.env_adsr(r.uniform(0.8, 2.0), 0.05, 0.3, 0.5, 0.8) * r.uniform(0.4, 1.0)
		env[at : at + len(seg)] += seg[: max(0, n - at)]
	x = S.norm_peak(roll, 1.0) * env + S.place(np.zeros(n, np.float32), crack * 0.5, 0.0)[:n]
	return S.reverb(x.astype(np.float32), r, size=2.8, mix=0.4, damp=2000)


def os_shimmer(r):
	out = os_chime(r, base=2093, count=(5, 9), decay=1.6)
	d = 2.4
	sp = S.hp(S.noise(d, r), 7000) * S.env_adsr(d, 0.3, 0.6, 0.3, 1.2) * 0.25
	return S.place(out, sp.astype(np.float32), 0.0)


def os_ping(r):
	f = r.uniform(1100, 1500)
	x = S.bell(f, 2.0, decay=1.4, bright=1.3) * 0.8 + 0.4 * S.bell(f * 1.414, 2.0, decay=2.2)
	return S.reverb(x.astype(np.float32), r, size=2.5, mix=0.45, damp=8000)


def os_lava_glorp(r):
	d = 1.6
	out = np.zeros(n_of(d), np.float32)
	for _ in range(r.integers(4, 8)):
		bd = r.uniform(0.08, 0.2)
		f0 = r.uniform(60, 130)
		b = S.sine(S.glide(f0, f0 * 2.6, bd), bd) * S.env_exp(bd, 18)
		out = S.place(out, b.astype(np.float32) * r.uniform(0.4, 1), r.uniform(0, d - 0.25))
	out += 0.4 * S.lp(S.noise(d, r, "brown"), 150) * S.env_adsr(d, 0.1, 0.4, 0.5, 0.8)
	return S.reverb(S.lp(out, 900), r, size=1.6, mix=0.3)


def os_gate_groan(r):
	return os_metal_creak(r, low=True)


# ======================================================================= ambience specs


def amb_bed(key, seed, layers, dur=36.0, xf=3.0):
	"""layers(n, r) -> stereo array. Rendered dur+xf, equal-power looped to dur."""
	r = S.rng(seed)
	n = n_of(dur + xf)
	x = layers(n, r)
	x = eqp_loop(x.astype(np.float32), xf)
	return S.norm_peak(x, 0.9)


def L_wasteland(n, r):
	w = wind(n, r, [350, 700, 1300, 2400], rate=0.18, q=1.4, gust=(0.15, 1.0))
	ru = st(rumble(n, r, cut=70, rate=0.08, lo=0.2))
	grit = st(S.hp(crackle(n, r, per_sec=3, bright=1.5), 3000)) * 0.08
	return w * 1.0 + ru * 0.12 + grit * 2


def L_burning(n, r):
	cr = np.stack([crackle(n, r, 18), crackle(n, r, 18)], axis=1)
	roar = rumble(n, r, cut=260, rate=0.25, lo=0.45)
	roar2 = S.bp(S.noise(n / SR, r, "pink")[:n], 180, 700) * smooth(n, 0.3, r, 0.3, 1)
	body = st(S.norm_peak(roar + 0.6 * roar2, 1.0))
	far = st(rumble(n, r, cut=60, rate=0.06, lo=0.3))
	return cr * 0.7 + body * 0.45 + far * 0.1


def L_skypeia(n, r):
	w = wind(n, r, [900, 1800, 3200], rate=0.22, q=1.3, gust=(0.2, 1.0))
	wh = st(whistle(n, r, [1450, 2150], rate=0.12, width=0.02)) * 0.18
	birds = place_events(n, r, 9, chirp_call, gain=(0.3, 0.8))
	birds = circ(lambda y: S.reverb(y, r, size=1.4, mix=0.3, damp=7000), birds)
	return w * 0.8 + wh + birds * 0.45


def L_spirit(n, r):
	w = wind(n, r, [260, 520, 900], rate=0.1, q=1.25, gust=(0.3, 1.0), color="brown")
	hol = st(whistle(n, r, [310, 465, 620], rate=0.08, width=0.025)) * 0.35
	dr = drone(n, r, [55.0, 82.4], beat=0.11)
	sand = st(S.hp(S.noise(n / SR, r, "pink")[:n], 3500) * smooth(n, 0.15, r, 0, 1) ** 2) * 0.05
	return w * 0.9 + hol * 1.4 + st(S.hp(S.lp(dr, 300), 50)) * 0.12 + sand


def L_elven(n, r):
	w = wind(n, r, [500, 1100, 2200], rate=0.12, q=1.35, gust=(0.2, 0.8))
	birds = place_events(n, r, 7, chirp_call, gain=(0.25, 0.7))
	birds = circ(lambda y: S.reverb(y, r, size=1.2, mix=0.25, damp=7000), birds)
	leaves = st(S.hp(crackle(n, r, per_sec=6, bright=2.0), 4000)) * smooth(n, 0.2, r, 0, 1)[:, None] * 0.06
	ins = st(crickets(n, r, f=5600, rate=30)) * 0.05
	return w * 0.6 + birds * 0.5 + leaves + ins


def L_demon(n, r):
	dr = st(S.hp(S.lp(drone(n, r, [82.4, 123.5, 164.8], beat=0.09, bright=0.4), 700), 60)) * 0.2
	w = wind(n, r, [350, 700, 1300], rate=0.09, q=1.3, gust=(0.35, 1.0), color="pink") * 0.8
	howl = st(whistle(n, r, [410, 545], rate=0.07)) * 0.15
	br = np.stack([crackle(n, r, 9), crackle(n, r, 9)], axis=1) * 0.25
	return dr + w + howl + br


def L_ruined(n, r):
	w = wind(n, r, [420, 900, 1800], rate=0.15, q=1.4, gust=(0.2, 0.9))
	ru = st(rumble(n, r, cut=80, rate=0.07, lo=0.2)) * 0.1
	grit = place_events(n, r, 5, lambda rr: os_crumble(rr)[: n_of(1.2)] * 0.5, gain=(0.15, 0.4))
	return w * 0.8 + ru + grit


def L_haunted(n, r):
	cold = wind(n, r, [300, 600, 1000], rate=0.08, q=1.2, gust=(0.3, 0.9), color="pink") * 0.6
	t = np.arange(n) / SR
	whine = (np.sin(2 * np.pi * 1760 * t + 3 * np.sin(2 * np.pi * 0.2 * t)) * smooth(n, 0.1, r, 0, 1) ** 3).astype(np.float32)
	lamp = hum(n, 60, 0.4) * (smooth(n, 6, r, 0, 1) > 0.2).astype(np.float32)
	lamp = S.lp(lamp, 3000) * smooth(n, 0.15, r, 0.2, 1)
	drips = place_events(n, r, 6, drip, gain=(0.2, 0.6))
	return cold * 0.6 + st(whine) * 0.06 + st(lamp) * 0.12 + drips * 0.5


def L_kaiju(n, r):
	hm = st(S.hp(S.lp(hum(n, 100, 0.3), 1500), 80)) * 0.12
	hiss = st(S.hp(S.noise(n / SR, r)[:n], 3000) * smooth(n, 0.25, r, 0, 1) ** 3) * 0.25
	mach = st(S.bp(S.noise(n / SR, r, "pink")[:n], 80, 400) * (0.6 + 0.4 * np.sin(2 * np.pi * 1.6 * np.arange(n) / SR))) * 0.35
	ru = st(rumble(n, r, cut=70, rate=0.08)) * 0.08
	w = wind(n, r, [500, 1200], rate=0.1, gust=(0.1, 0.6)) * 0.5
	return hm + hiss + mach + ru + w


def L_devil(n, r):
	traffic = wind(n, r, [150, 400, 900], rate=0.07, q=1.5, gust=(0.5, 1.0), color="pink") * 0.55
	buzz = st(S.lp(hum(n, 60, 0.7), 4000) * smooth(n, 0.2, r, 0.3, 1)) * 0.12
	ru = st(rumble(n, r, cut=90, rate=0.1)) * 0.08
	ticks = place_events(n, r, 4, lambda rr: os_zap(rr)[: n_of(0.4)] * 0.4, gain=(0.1, 0.3))
	return traffic + buzz + ru + ticks


def L_ant(n, r):
	surf = np.stack([swell_waves(n, r), swell_waves(n, r)], axis=1) * 0.6
	ins = np.stack([crickets(n, r, 4300, 42), crickets(n, r, 5100, 36)], axis=1) * 0.15
	ru = st(rumble(n, r, cut=55, rate=0.05, lo=0.3)) * 0.1
	bugs = place_events(n, r, 4, os_chitter, gain=(0.1, 0.35))
	return surf + ins + ru + bugs


def L_monster(n, r):
	ru = st(rumble(n, r, cut=75, rate=0.07, lo=0.4)) * 0.12
	lava = np.stack([bubbles(n, r, 5), bubbles(n, r, 5)], axis=1) * 0.5
	cave = st(S.bp(S.noise(n / SR, r, "brown")[:n], 120, 500) * smooth(n, 0.1, r, 0.3, 1)) * 0.3
	drips = place_events(n, r, 8, drip, gain=(0.2, 0.7))
	drips = circ(lambda y: S.reverb(y, r, size=2.5, mix=0.4, damp=4000), drips)
	return ru + lava * 1.2 + cave + drips * 0.9


def L_golden(n, r):
	w = wind(n, r, [700, 1500, 3000], rate=0.08, q=1.3, gust=(0.1, 0.6)) * 0.45
	t = np.arange(n) / SR
	shim = np.zeros(n, np.float32)
	for f in [2637, 3136, 3951, 4699]:
		shim += (np.sin(2 * np.pi * f * t) * smooth(n, 0.3, r, 0, 1) ** 4).astype(np.float32)
	sparks = place_events(n, r, 5, lambda rr: os_chime(rr, base=2637, count=(1, 3), decay=3.0), gain=(0.1, 0.4))
	still = st(S.lp(drone(n, r, [220.0, 329.6], beat=0.05), 800)) * 0.06
	return w + st(shim) * 0.04 + sparks * 0.5 + still


def L_hellgate(n, r):
	dr = st(S.hp(S.lp(drone(n, r, [73.4, 110.0, 146.8], beat=0.07, bright=0.5), 900), 55)) * 0.25
	hot = wind(n, r, [300, 650, 1300, 2400], rate=0.14, q=1.4, gust=(0.3, 1.0), color="pink") * 0.8
	far = place_events(n, r, 2, lambda rr: os_thunder(rr) * 0.5, gain=(0.15, 0.3))
	far = circ(lambda y: S.lp(y, 400), far)
	return dr + hot + far


def L_rift(n, r):
	w = wind(n, r, [600, 1300], rate=0.08, q=1.3, gust=(0.1, 0.5)) * 0.35
	t = np.arange(n) / SR
	pad = np.zeros(n, np.float32)
	for f, a in [(220.0, 1), (329.6, 0.7), (440.0, 0.5), (659.3, 0.25)]:
		pad += a * np.sin(2 * np.pi * f * t + 2 * np.sin(2 * np.pi * 0.13 * t)).astype(np.float32)
	pad = S.chorus(pad * (0.7 + 0.3 * np.sin(2 * np.pi * 0.21 * t)).astype(np.float32), depth=0.006, rate=0.3)
	chimes = place_events(n, r, 4, lambda rr: os_chime(rr, base=1318, count=(2, 4), decay=1.8), gain=(0.1, 0.35))
	ins = st(crickets(n, r, 5200, 34)) * 0.04
	return w + st(pad) * 0.12 + chimes * 0.45 + ins


AMB_LOOPS = [
	# key, seed, layers, replaces, area, purpose
	("AmbW1Wasteland", 101, L_wasteland, "AmbWastelandWind", "World 1 T2 Tournament Wasteland", "dry gusting wind, distant rumble"),
	("AmbW1BurningCity", 102, L_burning, "AmbFireRoar", "World 1 T5 Burning Cursed City", "crackling fire, roaring blaze, far rumble"),
	("AmbW1Skypeia", 103, L_skypeia, "AmbSkyJungle", "World 1 T8 Skypeia", "high wind with whistle, songbirds"),
	("AmbW1SpiritDesert", 104, L_spirit, "AmbDesertWind", "World 1 T9 Spirit Realm Desert", "hollow howling wind, low drone"),
	("AmbW2ElvenPlains", 201, L_elven, "new", "World 2 T1 Elven Ruin Plains", "soft breeze, birds, leaves, faint insects"),
	("AmbW2DemonCastle", 202, L_demon, "new", "World 2 T2 Demon King's Castle", "dark drone, howling wind, braziers"),
	("AmbW2RuinedCityZ", 203, L_ruined, "new", "World 2 T3 Ruined City Zed", "dusty wind, rumble, settling debris"),
	("AmbW2HauntedTunnel", 204, L_haunted, "new", "World 2 T4 Haunted Tunnel Road", "cold air, eerie whine, stuttering lamp buzz, drips"),
	("AmbW2KaijuBase", 205, L_kaiju, "new", "World 2 T5 Wrecked Kaiju Base", "industrial hum, steam hiss, machinery, rumble"),
	("AmbW2DevilTokyo", 206, L_devil, "new", "World 2 T6 Devil Hunter City", "night city wash, lamp buzz, power-line ticks"),
	("AmbW2AntIsland", 207, L_ant, "new", "World 2 T7 Ant Island", "surf, jungle insects, volcano rumble"),
	("AmbW2MonsterDen", 208, L_monster, "new", "World 2 T8 Monster Den", "cave rumble, lava bubbling, echoing drips"),
	("AmbW2GoldenCity", 209, L_golden, "new", "World 2 T9 Golden City", "eerie stillness, golden shimmer, sparkle motes"),
	("AmbW2HellGate", 210, L_hellgate, "new", "World 2 T10 Hell's Gate", "ominous drone, hot wind, far thunder"),
	("AmbW2RiftShrine", 211, L_rift, "new", "World 2 plaza (Rift Shrine, dusk)", "calm dusk breeze, cyan rift hum, soft chimes"),
]

AMB_SHOTS = [
	# key, seed, maker, area, purpose
	("AmbW1SkypeiaBell", 150, lambda r: os_bell_toll(r, f=174.6, dur=4.0, bright=1.0), "World 1 T8 Skypeia", "giant golden bell toll (in-house)"),
	("AmbW2ElvenPlains_A", 251, os_drake, "World 2 T1", "distant drake call (synth growl)"),
	("AmbW2ElvenPlains_B", 252, lambda r: os_chime(r, 1568), "World 2 T1", "ruin wind chime"),
	("AmbW2DemonCastle_A", 253, lambda r: os_bell_toll(r, f=73.4, dur=4.0, bright=0.6), "World 2 T2", "low castle bell toll"),
	("AmbW2DemonCastle_B", 254, lambda r: os_drake(r) * 1.0, "World 2 T2", "distant drake screech"),
	("AmbW2RuinedCityZ_A", 255, os_crumble, "World 2 T3", "concrete crumble"),
	("AmbW2RuinedCityZ_B", 256, os_metal_creak, "World 2 T3", "distant girder creak"),
	("AmbW2HauntedTunnel_A", 257, os_zap, "World 2 T4", "lamp flicker zap"),
	("AmbW2HauntedTunnel_B", 258, os_ghost_whoosh, "World 2 T4", "spirit eel whoosh"),
	("AmbW2KaijuBase_A", 259, os_steam, "World 2 T5", "steam burst"),
	("AmbW2KaijuBase_B", 260, os_klaxon, "World 2 T5", "distant base alarm"),
	("AmbW2DevilTokyo_A", 261, os_zap, "World 2 T6", "power-line zap"),
	("AmbW2DevilTokyo_B", 262, os_train_pass, "World 2 T6", "distant rail rumble passing"),
	("AmbW2AntIsland_A", 263, os_chitter, "World 2 T7", "insect chitter"),
	("AmbW2AntIsland_B", 264, lambda r: os_boom(r, 38, 3.8), "World 2 T7", "distant volcano boom"),
	("AmbW2MonsterDen_A", 265, os_lava_glorp, "World 2 T8", "lava glorp"),
	("AmbW2MonsterDen_B", 266, lambda r: os_crumble(r, low=True), "World 2 T8", "rock fall"),
	("AmbW2GoldenCity_A", 267, os_shimmer, "World 2 T9", "gold shimmer"),
	("AmbW2GoldenCity_B", 268, os_ping, "World 2 T9", "metallic ping of a gold statue"),
	("AmbW2HellGate_A", 269, os_thunder, "World 2 T10", "thunder roll"),
	("AmbW2HellGate_B", 270, os_gate_groan, "World 2 T10", "heavy gate groan"),
]


# ======================================================================= music: theory


NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}
QUAL = {
	"": [0, 4, 7], "m": [0, 3, 7], "maj7": [0, 4, 7, 11], "m7": [0, 3, 7, 10], "7": [0, 4, 7, 10], "m9": [0, 3, 7, 10, 14],
	"maj9": [0, 4, 7, 11, 14], "sus4": [0, 5, 7], "sus2": [0, 2, 7], "5": [0, 7, 12], "dim": [0, 3, 6], "7sus4": [0, 5, 7, 10], "add9": [0, 4, 7, 14],
}
SCALES = {
	"major": [0, 2, 4, 5, 7, 9, 11], "minor": [0, 2, 3, 5, 7, 8, 10], "harm": [0, 2, 3, 5, 7, 8, 11],
	"dorian": [0, 2, 3, 5, 7, 9, 10], "phryg": [0, 1, 3, 5, 7, 8, 10],
}


def chord(name):
	root = name[:2] if len(name) > 1 and name[1] in "#b" else name[:1]
	q = name[len(root) :]
	pc = NOTE[root]
	return pc, QUAL[q]


def pad_notes(name, low=50):
	pc, iv = chord(name)
	root = low + ((pc - low) % 12)
	return [root + i for i in iv]


def bass_root(name, low=36):
	pc, _ = chord(name)
	return low + ((pc - low) % 12)


def deg(tonic, scale, d):
	o, k = divmod(d - 1, 7)
	return tonic + 12 * o + SCALES[scale][k]


# ======================================================================= music: instruments (mono unless noted)


def kick(r, punch=150, dur=0.42, drive=1.6, click=0.35):
	f = S.glide(punch, 45, dur, curve=0.18)
	body = S.sine(f, dur) * S.env_exp(dur, 7.5)
	cl = np.zeros(n_of(dur), np.float32)
	c = S.hp(S.noise(0.008, r), 1800) * click
	cl[: len(c)] = c
	return S.distort(body + cl * 1.6, drive) * 0.8


def snare(r, tone=190, dur=0.26, bright=1.0, body=0.55):
	nz = S.bp(S.noise(dur, r), 1200 * bright, 9500) * S.env_exp(dur, 15)
	b = (S.sine(tone, dur) + 0.5 * S.sine(tone * 1.52, dur)) * S.env_exp(dur, 26)
	return S.distort(nz * 0.85 + b * body, 1.3)


def clap(r, dur=0.3):
	out = np.zeros(n_of(dur), np.float32)
	for k, g in enumerate([0.7, 0.8, 1.0]):
		b = S.bp(S.noise(dur, r), 900, 4000) * S.env_exp(dur, 30 if k < 2 else 13) * g
		out = S.place(out, b[: n_of(dur) - n_of(0.011 * k)], 0.011 * k)
	return out[: n_of(dur)]


def hat(r, open_=False, bright=1.0):
	d = 0.32 if open_ else 0.055
	x = S.hp(S.noise(d, r), 7000 * bright) * S.env_exp(d, 11 if open_ else 75)
	t = np.arange(n_of(d)) / SR
	metal = sum(np.sign(np.sin(2 * np.pi * f * t)) for f in (3400, 4730, 5910)) * 0.08
	return (x + S.hp(metal.astype(np.float32), 6000) * S.env_exp(d, 11 if open_ else 75)).astype(np.float32)


def shaker(r):
	d = 0.07
	return (S.bp(S.noise(d, r), 5000, 12000) * np.sin(np.linspace(0, np.pi, n_of(d))) ** 2).astype(np.float32)


def crash(r, d=2.2):
	x = S.hp(S.noise(d, r), 3500) * S.env_exp(d, 2.2)
	return S.chorus(x, 0.002, 0.6)


def tom(r, f=95, d=0.55):
	x = S.sine(glide_hold(f * 1.5, f, 0.08, d), d) * S.env_exp(d, 6)
	x += 0.25 * S.lp(S.noise(d, r), 900) * S.env_exp(d, 18)
	return S.distort(x, 1.4)


def bass_synth(f, d, kind="saw", cut=900, drive=1.2):
	if kind == "sub":
		x = S.sine(f, d) + 0.25 * S.sine(f * 2, d)
	elif kind == "reese":
		x = 0.5 * (S.saw(f * 0.995, d) + S.saw(f * 1.005, d))
		x = S.lp(x, cut) + 0.6 * S.sine(f, d)
	else:
		raw = S.saw(f, d)
		env = S.env_exp(d, 9)
		x = S.lp(raw, cut) * (1 - env) + S.lp(raw, cut * 3) * env + 0.5 * S.sine(f, d)
	return S.distort(x, drive) * S.env_adsr(d, 0.004, 0.08, 0.8, min(0.05, d * 0.3))


def supersaw(f, d, r, voices=5, det=0.011, cut=3200, attack=0.01, release=0.1, sustain=0.8):
	out = np.zeros((n_of(d), 2), np.float32)
	for v in range(voices):
		k = (v - (voices - 1) / 2) / max(1, (voices - 1) / 2)
		x = S.saw(f * (1 + det * k), d)
		x = np.roll(x, int(r.integers(0, 400)))
		out += S.pan(x, k * 0.7)
	out = S.lp(out / voices, cut)
	e = S.env_adsr(d, attack, 0.1, sustain, min(release, d * 0.5))
	return out * e[:, None]


def pad(notes, d, r, cut=1800, attack=0.35, voices=3, det=0.008):
	out = np.zeros((n_of(d), 2), np.float32)
	for nn in notes:
		out += supersaw(S.midi(nn), d, r, voices, det, cut, attack, min(0.6, d * 0.4), 0.9)
	return chorus2(out / max(1, len(notes)) ** 0.7, 0.004, 0.4)


def epiano(f, d, r, wobble=0.0):
	t = np.arange(n_of(d)) / SR
	ff = f * (1 + wobble * np.sin(2 * np.pi * 0.6 * t))
	ie = S.env_exp(d, 3.5)
	ph = 2 * np.pi * np.cumsum(ff) / SR
	x = np.sin(ph + 1.8 * ie * np.sin(ph)) + 0.25 * np.sin(14 * ph) * S.env_exp(d, 40)
	return (x * S.env_adsr(d, 0.003, 0.6, 0.45, min(0.25, d * 0.4)) * (1 + 0.1 * np.sin(2 * np.pi * 4.5 * t))).astype(np.float32)


def pluck_syn(f, d, cut=2600, decay=10):
	raw = S.saw(f, d) * 0.6 + S.square(f * 1.002, d) * 0.4
	e = S.env_exp(d, decay)
	return (S.lp(raw, cut * 0.4) * (1 - e) + S.lp(raw, cut) * e) * e


def lead(f, d, kind="saw", cut=4200, vib=0.006):
	t = np.arange(n_of(d)) / SR
	ramp = np.clip((t - 0.12) / 0.25, 0, 1)
	ff = f * (1 + vib * ramp * np.sin(2 * np.pi * 5.6 * t))
	if kind == "square":
		x = S.square(ff, d)
	elif kind == "bell":
		return S.bell(f, d + 0.6, decay=2.5, bright=0.8)[: n_of(d + 0.6)]
	elif kind == "soft":
		x = S.tri(f, d) * 0.6 + 0.4 * S.sine(ff, d)
	else:
		x = 0.5 * (S.saw(ff, d) + S.saw(ff * 1.004, d))
	return S.lp(x, cut) * S.env_adsr(d, 0.008, 0.12, 0.75, min(0.08, d * 0.3))


def chug(notes, d, r, cut=2600, drive=3.0):
	x = sum(S.saw(S.midi(nn) * (1 + 0.003 * i), d) for i, nn in enumerate(notes))
	x = S.distort(S.lp(x / len(notes), cut), drive)
	return S.lp(x, cut) * S.env_adsr(d, 0.003, 0.05, 0.7, min(0.03, d * 0.3))


def brass(notes, d, r, cut=2600):
	out = np.zeros((n_of(d), 2), np.float32)
	e = S.env_adsr(d, 0.04, 0.15, 0.8, min(0.12, d * 0.3))
	for nn in notes:
		s = supersaw(S.midi(nn), d, r, 3, 0.006, cut * 0.35, 0.04, 0.1)
		b = supersaw(S.midi(nn), d, r, 3, 0.006, cut, 0.02, 0.1)
		out += s * (1 - e[:, None]) + b * e[:, None]
	return out / len(notes) ** 0.7


def string_stab(f, d, r):
	return S.lp(0.5 * (S.saw(f, d) + S.saw(f * 1.006, d)), 2600) * S.env_adsr(d, 0.005, 0.07, 0.4, min(0.05, d * 0.4))


# ======================================================================= music: song engine


class Song:
	def __init__(self, bpm, bars, seed):
		self.bpm = bpm
		self.beat = 60.0 / bpm
		self.bars = bars
		self.L = n_of(bars * 4 * self.beat)
		self.r = S.rng(seed)
		self.bus = {k: np.zeros((self.L, 2), np.float32) for k in ("drums", "bass", "pad", "arp", "lead", "fx", "keys")}
		self.kicks = []

	def t(self, bar, beat=0.0):
		return (bar * 4 + beat) * self.beat

	def add(self, bus, sig, bar, beat=0.0, gain=1.0, p=0.0):
		sig = sig if sig.ndim == 2 else S.pan(sig.astype(np.float32), p)
		add_wrap(self.bus[bus], (sig * gain).astype(np.float32), n_of(self.t(bar, beat)))

	def kick(self, bar, beat, gain=1.0, **kw):
		self.add("drums", kick(self.r, **kw), bar, beat, gain)
		self.kicks.append(n_of(self.t(bar, beat)))

	def sidechain(self, depth=0.5, release=0.16):
		g = np.ones(self.L, np.float32)
		k = n_of(release * 3)
		shape = 1 - depth * np.exp(-np.arange(k) / (release * SR)).astype(np.float32)
		for i in self.kicks:
			for j0 in (i,):
				j = j0 % self.L
				m = min(k, self.L - j)
				g[j : j + m] = np.minimum(g[j : j + m], shape[:m])
				if m < k:
					g[: k - m] = np.minimum(g[: k - m], shape[m:])
		return g[:, None]

	def mix(self, gains, sc=0.45, verb=None, delay=None, drive=1.5):
		r = self.r
		g = self.sidechain(sc) if self.kicks and sc else 1.0
		buses = dict(self.bus)
		for k in ("bass", "pad", "arp", "keys"):
			buses[k] = buses[k] * g
		send = np.zeros((self.L, 2), np.float32)
		verb = verb or {}
		for k, amt in verb.items():
			send += buses[k] * amt
		dry = sum(buses[k] * gains.get(k, 1.0) for k in buses)
		if delay:
			dk, dt, fb, amt = delay
			dsend = buses[dk] * amt
			dly = np.zeros_like(dsend)
			step = n_of(dt * self.beat)
			for i in range(1, 6):
				dly += np.roll(dsend, step * i, axis=0) * fb ** (i - 1) * (1 if i % 2 else 0.85)
			dly[:, 0] = np.roll(dly[:, 0], n_of(0.012))  # ping-pong-ish width
			dry = dry + circ(lambda y: S.lp(y, 4500), dly)
		if verb:
			wet = circ(lambda y: S.reverb(y, r, size=2.4, mix=1.0, damp=5000, predelay=0.02), send)
			dry = dry + wet * 0.9
		return finish(dry, drive)


# ---- drum styles: return per-bar pattern writers


def drums_bar(s, bar, style, sec, rel, length):
	r = s.r
	fill = rel == length - 1 and length >= 4
	if style == "lofi":
		sw = 0.09
		for b in (0, 2.5) if rel % 2 == 0 else (0, 1.75, 2.5):
			s.kick(bar, b, 0.8, punch=110, drive=1.2, click=0.1)
		for b in (1, 3):
			s.add("drums", S.lp(snare(r, 180, 0.3, 0.8, 0.5), 5000), bar, b, 0.55)
		for k in range(8):
			b = k * 0.5 + (sw if k % 2 else 0)
			s.add("drums", S.lp(hat(r), 7000), bar, b, 0.18 * (1.0 if k % 2 == 0 else 0.7), p=0.25)
		return
	if style == "dusk":
		s.kick(bar, 0, 0.85, punch=120, drive=1.3, click=0.15)
		s.kick(bar, 2.5 if rel % 2 else 2.0, 0.7, punch=120, drive=1.3, click=0.15)
		s.add("drums", snare(r, 200, 0.3, 0.9, 0.6), bar, 1, 0.45)
		s.add("drums", snare(r, 200, 0.3, 0.9, 0.6), bar, 3, 0.5)
		for k in range(16):
			s.add("drums", shaker(r), bar, k * 0.25, 0.12 if k % 2 else 0.2, p=-0.3)
		return
	half = sec.get("half")
	if style in ("rock", "epic", "boss", "boss2"):
		if style == "rock":
			kb = (0, 1.5, 2, 3.5) if not half else (0,)
		elif style == "epic":
			kb = (0, 2, 2.5) if not half else (0,)
		elif style == "boss":
			kb = (0, 0.75, 1.5, 2, 2.75, 3.5) if not half else (0, 2)
		else:
			kb = tuple(k * 0.5 for k in range(8)) if not half else (0, 2)
		for b in kb:
			s.kick(bar, b, 0.9, punch=155 if style != "epic" else 120)
		sn = (1, 3) if not half else (2,)
		for b in sn:
			s.add("drums", snare(r, 185, 0.28, 1.0, 0.6), bar, b, 0.7)
		hstep = 0.25 if style in ("boss", "boss2") else 0.5
		for k in range(int(4 / hstep)):
			b = k * hstep
			acc = 0.22 if (b % 1) == 0 else 0.14
			s.add("drums", hat(r, open_=(style == "rock" and b % 1 == 0.5 and k % 4 == 3)), bar, b, acc, p=0.3)
		if style == "epic" or (style == "boss2" and not half):
			for b, f in ((0.5, 110), (1.5, 95), (2.75, 82), (3.25, 82)):
				s.add("drums", tom(r, f), bar, b, 0.45, p=-0.2 + 0.1 * b)
		if rel == 0:
			s.add("drums", crash(r), bar, 0, 0.35, p=0.2)
		if fill:
			for k in range(4):
				s.add("drums", snare(r, 200 + 15 * k, 0.2), bar, 3 + k * 0.25, 0.35 + 0.1 * k)
		return
	if style == "electro":
		for b in range(4) if not half else (0,):
			s.kick(bar, b, 0.95, punch=150)
		for b in (1, 3):
			s.add("drums", clap(r), bar, b, 0.6)
		for k in range(16):
			s.add("drums", hat(r, bright=1.1), bar, k * 0.25, 0.1 + (0.08 if k % 4 == 2 else 0), p=-0.25)
		for b in (0.5, 1.5, 2.5, 3.5):
			s.add("drums", hat(r, open_=True), bar, b, 0.18, p=0.25)
		if rel == 0:
			s.add("drums", crash(r), bar, 0, 0.3)
		if fill:
			for k in range(8):
				s.add("drums", clap(r, 0.15), bar, 2 + k * 0.25, 0.2 + 0.05 * k)


def bass_bar(s, bar, style, name, sec):
	f = S.midi(bass_root(name, 33 if style in ("boss", "boss2") else 36))
	q = s.beat
	if style == "lofi":
		pts = [(0, 1.4, 1), (1.5, 0.45, 1), (2.5, 1.0, 1.5 if chord(name)[1][2] == 7 else 1)]
		for b, d, m in pts:
			s.add("bass", bass_synth(f * m, d * q, "sub"), bar, b, 0.9)
	elif style == "dusk":
		for b, d in ((0, 1.5), (1.5, 0.5), (2, 1.5), (3.5, 0.5)):
			s.add("bass", bass_synth(f, d * q, "saw", 600, 1.1), bar, b, 0.8)
	elif style == "electro":
		for k in range(4):
			s.add("bass", bass_synth(f, 0.45 * q, "reese", 700), bar, k + 0.5, 0.85)
		s.add("bass", bass_synth(f / 2, 0.45 * q, "sub"), bar, 0, 0.6)
	elif style == "epic":
		for k in range(8):
			s.add("bass", bass_synth(f * (2 if k % 4 == 3 else 1), 0.45 * q, "saw", 800, 1.4), bar, k * 0.5, 0.8)
	elif style in ("boss", "boss2"):
		for k in range(16 if style == "boss2" else 8):
			step = 0.25 if style == "boss2" else 0.5
			if style == "boss" and k in (3, 6):
				continue
			s.add("bass", bass_synth(f * (2 if k % 8 == 7 else 1), (step - 0.03) * q, "saw", 1100, 2.0), bar, k * step, 0.8)
	else:  # rock eighths
		for k in range(8):
			s.add("bass", bass_synth(f, 0.45 * q, "saw", 900, 1.5), bar, k * 0.5, 0.85)


def arp_bar(s, bar, name, kind, rate=0.25, octave=2, gain=0.3, pattern=(0, 1, 2, 3, 2, 1)):
	notes = pad_notes(name, 60)
	notes = notes + [n + 12 for n in notes][: max(0, 4 - len(notes))] if len(notes) < 4 else notes
	steps = int(4 / rate)
	for k in range(steps):
		nn = notes[pattern[k % len(pattern)] % len(notes)] + (12 if (k // len(pattern)) % 2 and octave > 1 else 0)
		f = S.midi(nn)
		if kind == "bell":
			x = S.bell(f * 2, rate * s.beat * 3, decay=4.0, bright=0.6)
		elif kind == "epiano":
			x = epiano(f, rate * s.beat * 2.5, s.r)
		else:
			x = pluck_syn(f, rate * s.beat * 1.8, 3000)
		s.add("arp", x, bar, k * rate, gain * (1 if k % 2 == 0 else 0.75), p=0.35 if k % 2 else -0.35)


def lead_line(s, bar0, motif, tonic, scale, kind, gain, octave=0, cut=4200, vib=0.006, bars=None):
	for b, d, dg in motif:
		bar = bar0 + int(b // 4)
		if bars is not None and bar - bar0 >= bars:
			continue
		f = S.midi(deg(tonic, scale, dg) + 12 * octave)
		x = lead(f, d * s.beat * 0.95, kind, cut, vib)
		s.add("lead", x, bar, b % 4, gain)


def build(spec):
	s = Song(spec["bpm"], sum(x["bars"] for x in spec["sections"]), spec["seed"])
	prog = spec["prog"]
	tonic, scale = spec["key"]
	bar = 0
	for sec in spec["sections"]:
		for rel in range(sec["bars"]):
			name = prog[(bar) % len(prog)]
			if sec.get("drums", True):
				drums_bar(s, bar, spec["drums"], sec, rel, sec["bars"])
			if sec.get("bass", True):
				bass_bar(s, bar, spec["bass"], name, sec)
			if sec.get("pad", True):
				pk = spec.get("pad_kind", "pad")
				d = 4 * s.beat
				notes = pad_notes(name, spec.get("pad_low", 50))
				if pk == "epiano":
					for b in spec.get("comp", (0, 2.5)):
						for i, nn in enumerate(notes):
							s.add("keys", epiano(S.midi(nn), 1.6 * s.beat, s.r, 0.003), bar, b + 0.012 * i, 0.32, p=-0.2 + 0.13 * i)
				elif pk == "brass":
					for b, dd in spec.get("stabs", ((0, 1.5), (1.5, 1.0), (3, 0.5))):
						s.add("pad", brass(notes, dd * s.beat * 0.9, s.r), bar, b, 0.4)
					s.add("pad", pad(notes, d, s.r, cut=1200, attack=0.4), bar, 0, 0.35)
				else:
					s.add("pad", pad(notes, d * 1.02, s.r, cut=spec.get("pad_cut", 1800), attack=spec.get("pad_attack", 0.35)), bar, 0, 0.5)
			if sec.get("chug"):
				notes = [bass_root(name, 40), bass_root(name, 40) + 7, bass_root(name, 40) + 12]
				for k in range(8):
					s.add("pad", chug(notes, 0.42 * s.beat, s.r), bar, k * 0.5, 0.32, p=-0.4 if k % 2 else 0.4)
			if sec.get("strings"):
				nn = pad_notes(name, 62)
				for k in range(8):
					s.add("arp", string_stab(S.midi(nn[k % 2 * (len(nn) - 1)] if k % 4 != 3 else nn[1]), 0.45 * s.beat, s.r), bar, k * 0.5, 0.3, p=0.3)
			if sec.get("arp"):
				arp_bar(s, bar, name, spec.get("arp_kind", "pluck"), spec.get("arp_rate", 0.25), gain=spec.get("arp_gain", 0.28))
			bar += 1
		if sec.get("lead"):
			start = bar - sec["bars"]
			ml = int(math.ceil(max(b + d for b, d, _ in spec["motif"]) / 16)) * 4
			for k in range(0, sec["bars"], ml):
				motif = spec["motif"] if not sec.get("motif_b") else spec.get("motif_b", spec["motif"])
				lead_line(
					s, start + k, motif, tonic, scale, spec.get("lead_kind", "saw"), spec.get("lead_gain", 0.4),
					octave=sec.get("lead_oct", 0), cut=spec.get("lead_cut", 4200), vib=spec.get("vib", 0.006), bars=sec["bars"] - k,
				)
	extra = spec.get("extra")
	if extra:
		extra(s)
	return s.mix(spec["gains"], sc=spec.get("sc", 0.45), verb=spec.get("verb"), delay=spec.get("delay"), drive=spec.get("drive", 1.5))


# ======================================================================= music: the hooks (original, scale degrees)

M_PLAZA1 = [(0, 1.5, 5), (1.5, 0.5, 6), (2, 2, 3), (4.5, 0.5, 2), (5, 1, 3), (6, 2, 1), (8, 1.5, 5), (9.5, 0.5, 6), (10, 1, 8), (11, 1, 7), (12, 1, 6), (13, 1, 5), (14, 2, 3)]
M_PLAZA2 = [(0, 3, 5), (3, 1, 4), (4, 2, 3), (6, 2, 1), (8, 3, 5), (11, 1, 6), (12, 1.5, 5), (13.5, 0.5, 4), (14, 2, 2)]
M_RACE1 = [
	(0, .5, 5), (.5, .5, 6), (1, 1, 8), (2, .5, 7), (2.5, .5, 6), (3, 1, 5),
	(4, .5, 6), (4.5, .5, 5), (5, .5, 3), (5.5, 1.5, 5), (7, 1, 2),
	(8, .5, 3), (8.5, .5, 5), (9, 1, 7), (10, 1, 6), (11, 1, 5),
	(12, 1.5, 6), (13.5, .5, 5), (14, 1, 6), (15, 1, 8),
	(16, .5, 5), (16.5, .5, 6), (17, 1, 8), (18, .5, 9), (18.5, .5, 8), (19, 1, 7),
	(20, .5, 8), (20.5, .5, 7), (21, .5, 6), (21.5, 1.5, 5), (23, 1, 6),
	(24, 3, 8), (27, 1, 7), (28, 2, 8), (30, 2, 5),
]
M_RACE2 = [
	(0, .75, 1), (.75, .75, 3), (1.5, .5, 5), (2, 1, 4), (3, .5, 3), (3.5, .5, 4),
	(4, .75, 6), (4.75, .75, 5), (5.5, .5, 3), (6, 2, 5),
	(8, .75, 5), (8.75, .75, 7), (9.5, .5, 8), (10, 1, 7), (11, 1, 5),
	(12, .75, 4), (12.75, .75, 5), (13.5, 2.5, 2),
	(16, .75, 1), (16.75, .75, 3), (17.5, .5, 5), (18, 1, 4), (19, .5, 3), (19.5, .5, 4),
	(20, .75, 6), (20.75, .75, 8), (21.5, .5, 10), (22, 2, 8),
	(24, 1, 7), (25, 1, 5), (26, 2, 4), (28, 4, 5),
]
M_FINAL1 = [
	(0, 1, 1), (1, .5, 5), (1.5, .5, 4), (2, 1, 5), (3, 1, 3),
	(4, 1.5, 6), (5.5, .5, 5), (6, 2, 3),
	(8, 1, 4), (9, .5, 3), (9.5, .5, 4), (10, 2, 2),
	(12, 1.5, 5), (13.5, .5, 0), (14, 2, 2),
	(16, 1, 8), (17, .5, 10), (17.5, .5, 9), (18, 1, 8), (19, 1, 5),
	(20, 1.5, 6), (21.5, .5, 5), (22, 2, 3),
	(24, 1, 4), (25, 1, 6), (26, 1, 8), (27, 1, 6),
	(28, 2, 7), (30, 2, 5),
]
M_FINAL2 = [
	(0, 1.5, 5), (1.5, .5, 4), (2, 1, 3), (3, 1, 5),
	(4, 1.5, 8), (5.5, .5, 6), (6, 2, 3),
	(8, 1, 5), (9, .5, 4), (9.5, .5, 5), (10, 1, 2), (11, 1, 1),
	(12, 2, 2), (14, 1, 4), (15, 1, 2),
	(16, 1, 8), (17, 1, 6), (18, 1, 4), (19, 1, 6),
	(20, 1.5, 8), (21.5, .5, 10), (22, 2, 8),
	(24, 1, 9), (25, 1, 11), (26, 2, 9),
	(28, 1, 7), (29, 1, 9), (30, 2, 5),
]
M_RAGA = [
	(0, .5, 8), (.5, .5, 8), (1, .5, 9), (1.5, .5, 8), (2, .5, 12), (2.5, .5, 11), (3, .5, 9), (3.5, .5, 8),
	(4, 1.5, 9), (5.5, .5, 8), (6, 1, 7), (7, 1, 5),
	(8, .5, 9), (8.5, .5, 9), (9, .5, 10), (9.5, .5, 9), (10, .5, 13), (10.5, .5, 12), (11, .5, 10), (11.5, .5, 9),
	(12, 2, 8), (14, .5, 7), (14.5, .5, 6), (15, 1, 5),
	(16, 1, 8), (17, 1, 12), (18, 2, 11),
	(20, 1, 10), (21, 1, 12), (22, 2, 14),
	(24, .5, 13), (24.5, .5, 12), (25, .5, 10), (25.5, .5, 9), (26, 2, 13),
	(28, 1, 14), (29, 1, 12), (30, 2, 11),
]
M_MAGE = [
	(0, 2, 5), (2, 1, 4), (3, 1, 3), (4, 3, 1), (7, 1, 3), (8, 2, 4), (10, 1, 3), (11, 1, 2), (12, 2, 0), (14, 2, 2),
	(16, 2, 8), (18, 1, 7), (19, 1, 8), (20, 2, 9), (22, 2, 4), (24, 2, 8), (26, 1, 10), (27, 1, 9), (28, 2, 7), (30, 2, 5),
]
M_KING = [
	(0, 1.5, 1), (1.5, .5, 1), (2, 1, 3), (3, 1, 5), (4, 2, 6), (6, 1, 5), (7, 1, 3),
	(8, 1.5, 4), (9.5, .5, 3), (10, 1, 4), (11, 1, 2), (12, 2, 7), (14, 2, 5),
	(16, 1, 8), (17, 1, 10), (18, 2, 12), (20, 1.5, 11), (21.5, .5, 10), (22, 2, 8),
	(24, 1, 6), (25, 1, 8), (26, 1, 10), (27, 1, 11), (28, 2, 9), (30, 2, 7),
]
M_PHASE2 = [
	(0, .75, 5), (.75, .75, 6), (1.5, .5, 5), (2, 1, 8), (3, 1, 7),
	(4, .75, 6), (4.75, .75, 8), (5.5, .5, 10), (6, 2, 8),
	(8, .75, 7), (8.75, .75, 9), (9.5, .5, 11), (10, 2, 9),
	(12, 1, 5), (13, 1, 9), (14, 2, 12),
	(16, .5, 12), (16.5, .5, 11), (17, .5, 10), (17.5, .5, 9), (18, 2, 8),
	(20, 1, 10), (21, 1, 12), (22, 2, 10),
	(24, 1, 11), (25, 1, 13), (26, 2, 15),
	(28, 2, 12), (30, 2, 9),
]


def secs(*rows):
	out = []
	for bars, flags in rows:
		d = {"bars": bars}
		d.update(flags)
		out.append(d)
	return out


ALL = dict(drums=True, bass=True, pad=True)
RACE_SECTIONS = secs(
	(8, dict(lead=1)),
	(8, dict(lead=1, lead_oct=1, arp=1, chug=1)),
	(8, dict(half=1, arp=1, lead=1, bass=False)),
	(8, dict(lead=1, arp=1, chug=1)),
)


def extra_vinyl(s):
	r = s.r
	n = s.L
	cr = sparse(n, r, 9, crack_kernel(r, 2, 1500, 8000), amp=(0.1, 1.0))
	hiss = S.bp(S.noise(n / SR, r)[:n], 3000, 9000) * 0.04
	s.bus["fx"] += st(cr * 0.08 + hiss) * 1.0


def extra_sparkle(s):
	r = s.r
	for bar in range(s.bars):
		for k in range(4):
			if r.uniform() < 0.5:
				s.add("fx", S.bell(S.midi(int(r.choice([90, 92, 94, 97, 99]))), 0.8, decay=4), bar, k + 0.5, 0.12, p=r.uniform(-0.8, 0.8))


def extra_riser_every8(s):
	r = s.r
	for bar in range(7, s.bars, 8):
		d = 4 * s.beat
		nz = S.hp(S.noise(d, r), 1500) * S.env_ramp(d, 0, 1, 2.0)
		s.add("fx", nz.astype(np.float32), bar, 0, 0.12)


def extra_night(s):
	extra_riser_every8(s)
	r = s.r
	for bar in range(0, s.bars, 2):
		s.add("fx", S.bell(S.midi(int(r.choice([76, 79, 83, 86]))), 2.0, decay=1.6, bright=0.5), bar, 0, 0.15, p=r.uniform(-0.6, 0.6))


def extra_gold(s):
	extra_riser_every8(s)
	extra_sparkle(s)


MUSIC = [
	dict(
		key="MusW1Plaza", seed=301, area="World 1 plaza", purpose="lo-fi chill city-pop bed", bpm=90, key_=(65, "major"),
		prog=["Bbmaj7", "Am7", "Gm7", "Fmaj7"], drums="lofi", bass="lofi", pad_kind="epiano", comp=(0, 1.5, 2.5),
		sections=secs((4, dict(arp=0)), (8, dict(lead=1)), (4, dict(arp=1))), motif=M_PLAZA1, lead_kind="bell", lead_gain=0.42,
		arp_kind="bell", arp_rate=0.5, arp_gain=0.12, gains=dict(drums=0.8, bass=0.56, keys=0.9, lead=0.8, arp=0.6, fx=1.0),
		verb=dict(keys=0.25, lead=0.45, arp=0.4), delay=("lead", 0.75, 0.35, 0.3), sc=0.25, extra=extra_vinyl, drive=1.2,
	),
	dict(
		key="MusW2Plaza", seed=302, area="World 2 plaza (Rift Shrine)", purpose="dusk synth bed", bpm=85, key_=(62, "dorian"),
		prog=["Dm9", "Bbmaj7", "Gm7", "A7sus4"], drums="dusk", bass="dusk", pad_cut=1500, pad_attack=0.6,
		sections=secs((4, dict(arp=1)), (8, dict(lead=1, arp=1)), (4, dict(arp=1, drums=True))), motif=M_PLAZA2, lead_kind="soft",
		lead_gain=0.45, arp_kind="pluck", arp_rate=0.25, arp_gain=0.16, gains=dict(drums=0.75, bass=0.56, pad=0.75, lead=0.8, arp=0.7),
		verb=dict(pad=0.3, lead=0.5, arp=0.45, drums=0.12), delay=("arp", 0.75, 0.4, 0.4), sc=0.3, drive=1.2,
	),
	dict(
		key="MusW1Race", seed=303, area="World 1 race", purpose="energetic J-rock-ish synth race theme", bpm=150, key_=(64, "major"),
		prog=["A", "B", "G#m", "C#m", "A", "B", "E", "E"], drums="rock", bass="rock", sections=RACE_SECTIONS, motif=M_RACE1,
		lead_kind="saw", lead_gain=0.42, arp_kind="pluck", gains=dict(drums=0.9, bass=0.59, pad=0.55, lead=0.85, arp=0.55),
		verb=dict(pad=0.2, lead=0.3, arp=0.25), delay=("lead", 0.75, 0.3, 0.22), extra=extra_riser_every8,
	),
	dict(
		key="MusW2Race", seed=304, area="World 2 race", purpose="darker electro race theme", bpm=150, key_=(66, "minor"),
		prog=["F#m", "D", "A", "E", "Bm", "D", "E", "Esus4"], drums="electro", bass="electro", sections=RACE_SECTIONS, motif=M_RACE2,
		lead_kind="square", lead_gain=0.36, lead_cut=3600, arp_kind="pluck", arp_gain=0.3,
		gains=dict(drums=0.95, bass=0.63, pad=0.6, lead=0.8, arp=0.6), verb=dict(pad=0.2, lead=0.35, arp=0.3),
		delay=("arp", 0.75, 0.35, 0.25), sc=0.55, extra=extra_riser_every8,
	),
	dict(
		key="MusW1Final", seed=305, area="World 1 final zone (track 10)", purpose="epic final-zone theme", bpm=155, key_=(62, "harm"),
		prog=["Dm", "Bb", "C", "A", "Dm", "F", "Gm", "A"], drums="epic", bass="epic", pad_kind="brass",
		sections=secs((8, dict(lead=1, strings=1)), (8, dict(lead=1, lead_oct=1, strings=1, chug=1)), (8, dict(half=1, strings=1, lead=1)), (8, dict(lead=1, strings=1, arp=1))),
		motif=M_FINAL1, lead_kind="saw", lead_gain=0.4, arp_kind="bell", arp_rate=0.5, gains=dict(drums=0.95, bass=0.56, pad=0.7, lead=0.85, arp=0.55),
		verb=dict(pad=0.35, lead=0.35, arp=0.4, drums=0.08), sc=0.25, extra=extra_riser_every8,
	),
	dict(
		key="MusW2Final", seed=306, area="World 2 final zone (track 10)", purpose="epic final-zone theme, darker", bpm=155, key_=(60, "harm"),
		prog=["Cm", "Ab", "Eb", "Bb", "Fm", "Ab", "Bb", "G"], drums="epic", bass="epic", pad_kind="brass",
		sections=secs((8, dict(lead=1, strings=1)), (8, dict(lead=1, lead_oct=1, strings=1, arp=1)), (8, dict(half=1, strings=1, lead=1)), (8, dict(lead=1, chug=1, strings=1))),
		motif=M_FINAL2, lead_kind="square", lead_gain=0.36, lead_cut=3400, arp_kind="bell", arp_rate=0.5,
		gains=dict(drums=0.95, bass=0.56, pad=0.7, lead=0.85, arp=0.55), verb=dict(pad=0.35, lead=0.35, arp=0.4, drums=0.08), sc=0.25,
		extra=extra_riser_every8,
	),
	dict(
		key="MusBossRaga", seed=307, area="Boss: Raga", purpose="aggressive phrygian metal-synth boss theme", bpm=168, key_=(52, "phryg"),
		prog=["E5", "E5", "F5", "E5", "E5", "G5", "F5", "D5"], drums="boss", bass="boss",
		sections=secs((8, dict(lead=1, chug=1, pad=False)), (8, dict(lead=1, chug=1, arp=1)), (8, dict(half=1, chug=1, lead=1)), (8, dict(lead=1, lead_oct=1, chug=1))),
		motif=M_RAGA, lead_kind="saw", lead_gain=0.4, lead_cut=3800, arp_kind="pluck",
		gains=dict(drums=0.95, bass=0.63, pad=0.75, lead=0.85, arp=0.5), verb=dict(lead=0.25, pad=0.1), sc=0.2, drive=1.8,
	),
	dict(
		key="MusBossMage", seed=308, area="Boss: Mage", purpose="mystical harmonic-minor boss theme with bell arps", bpm=168, key_=(57, "harm"),
		prog=["Am", "F", "Dm", "E", "Am", "G", "F", "E"], drums="boss", bass="boss", pad_cut=2200,
		sections=secs((8, dict(arp=1, lead=1)), (8, dict(arp=1, lead=1, lead_oct=1)), (8, dict(half=1, arp=1, lead=1)), (8, dict(arp=1, lead=1, strings=1))),
		motif=M_MAGE, lead_kind="square", lead_gain=0.34, lead_cut=3200, vib=0.01, arp_kind="bell", arp_rate=0.25, arp_gain=0.2,
		gains=dict(drums=0.9, bass=0.59, pad=0.65, lead=0.85, arp=0.7), verb=dict(pad=0.3, lead=0.4, arp=0.45), delay=("lead", 0.75, 0.35, 0.25), sc=0.3,
	),
	dict(
		key="MusBossKing", seed=309, area="Boss: King", purpose="regal heavy boss theme with brass stabs", bpm=168, key_=(59, "harm"),
		prog=["Bm", "G", "A", "F#", "Bm", "Em", "G", "F#"], drums="epic", bass="boss", pad_kind="brass",
		stabs=((0, 0.75), (0.75, 0.75), (1.5, 1.0), (3, 0.5), (3.5, 0.5)),
		sections=secs((8, dict(lead=1)), (8, dict(lead=1, chug=1, strings=1)), (8, dict(half=1, lead=1, strings=1)), (8, dict(lead=1, lead_oct=1, chug=1))),
		motif=M_KING, lead_kind="saw", lead_gain=0.38, lead_cut=3400, gains=dict(drums=1.0, bass=0.59, pad=0.8, lead=0.8, arp=0.5),
		verb=dict(pad=0.3, lead=0.3, drums=0.1, arp=0.3), sc=0.2, drive=1.7,
	),
	dict(
		key="MusBossPhase2", seed=310, area="Boss: any, phase 2", purpose="shared intense phase-2 variant", bpm=168, key_=(61, "minor"),
		prog=["C#m", "A", "B", "G#", "C#m", "E", "F#m", "G#"], drums="boss2", bass="boss2",
		sections=secs((8, dict(lead=1, arp=1, chug=1)), (8, dict(lead=1, arp=1, chug=1, strings=1)), (8, dict(half=1, arp=1, lead=1)), (8, dict(lead=1, arp=1, chug=1))),
		motif=M_PHASE2, lead_kind="saw", lead_gain=0.38, lead_cut=4600, vib=0.012, arp_kind="pluck", arp_rate=0.25, arp_gain=0.3,
		gains=dict(drums=1.0, bass=0.63, pad=0.6, lead=0.85, arp=0.6), verb=dict(pad=0.2, lead=0.25, arp=0.2), sc=0.4, drive=1.9,
		extra=extra_riser_every8,
	),
	dict(
		key="MusWeatherNight", seed=311, area="Race weather: Night", purpose="night variant of the World 1 race theme (minor, softer)", bpm=150,
		key_=(64, "minor"), prog=["C", "D", "Bm", "Em", "C", "D", "Em", "Em"], drums="rock", bass="dusk", pad_cut=1300,
		sections=secs((8, dict(lead=1, half=1, arp=1)), (8, dict(lead=1, arp=1)), (8, dict(half=1, arp=1, bass=False)), (8, dict(lead=1, lead_oct=1, arp=1))),
		motif=M_RACE1, lead_kind="soft", lead_gain=0.45, arp_kind="bell", arp_rate=0.5, arp_gain=0.16,
		gains=dict(drums=0.75, bass=0.56, pad=0.7, lead=0.8, arp=0.6, fx=1.0), verb=dict(pad=0.3, lead=0.45, arp=0.45), delay=("lead", 0.75, 0.35, 0.3),
		extra=extra_night,
	),
	dict(
		key="MusWeatherGoldRush", seed=312, area="Race weather: Gold Rush", purpose="bright gold-rush variant of the World 1 race theme", bpm=154,
		key_=(66, "major"), prog=["B", "C#", "A#m", "D#m", "B", "C#", "F#", "F#"], drums="electro", bass="rock", sections=RACE_SECTIONS,
		motif=M_RACE1, lead_kind="square", lead_gain=0.36, arp_kind="bell", arp_rate=0.25, arp_gain=0.18,
		gains=dict(drums=0.9, bass=0.59, pad=0.55, lead=0.85, arp=0.6, fx=1.0), verb=dict(pad=0.2, lead=0.3, arp=0.35, fx=0.3),
		delay=("lead", 0.75, 0.3, 0.2), sc=0.5, extra=extra_gold,
	),
]


# ======================================================================= stings (one fixed version each)


def sting_victory(r):
	bpm = 150
	q = 60 / bpm
	d = 3.4
	out = np.zeros((n_of(d), 2), np.float32)
	run = [64, 67, 71, 76]
	for i, nn in enumerate(run):
		out = S.place(out, S.pan(lead(S.midi(nn + 12), 0.24 * q * 2, "square", 5000) * 0.35, -0.3 + 0.2 * i), i * q * 0.5)
	hit = 2 * q
	ch = [60, 64, 67, 72, 76]
	out = S.place(out, pad(ch, d - hit, r, cut=4200, attack=0.01) * 0.9, hit)
	out = S.place(out, brass([60, 64, 67, 72], 1.2, r, 4000) * 0.7, hit)
	out = S.place(out, S.pan(kick(r), 0) * 0.8, hit)
	out = S.place(out, S.pan(crash(r, 2.5), 0.2) * 0.5, hit)
	for i, nn in enumerate([84, 88, 91, 96]):
		out = S.place(out, S.pan(S.bell(S.midi(nn), 1.5, decay=2.5), -0.5 + 0.33 * i) * 0.25, hit + 0.1 + i * 0.08)
	out = S.reverb(out, r, size=1.6, mix=0.3)
	return S.norm_peak(out, 0.95)


def riser(r, d, f0=300, f1=4000):
	nz = S.noise(d, r)
	f = S.glide(f0, f1, d, 1.0)
	x = S.sweep_filter(nz, f, q=2.0) * S.env_ramp(d, 0.05, 1.0, 1.5)
	tone = S.saw(S.glide(f0 / 4, f1 / 8, d), d) * S.env_ramp(d, 0, 0.4, 2.0)
	return S.lp(x + 0.4 * tone, 9000)


def sting_rebirth(r):
	d = 4.3
	rd = 1.4
	out = np.zeros((n_of(d), 2), np.float32)
	out = S.place(out, S.pan(riser(r, rd, 200, 6000) * 0.6, 0), 0)
	hit = rd
	out = S.place(out, S.pan(os_boom(r, 50, 2.5)[: n_of(2.5)] * 0.9, 0), hit)
	out = S.place(out, S.pan(S.hp(S.noise(0.6, r), 2000) * S.env_exp(0.6, 6), 0.1) * 0.5, hit)
	ch = [57, 64, 69, 73, 76, 81]
	out = S.place(out, pad(ch, d - hit, r, cut=5000, attack=0.02, voices=4, det=0.012) * 1.0, hit)
	for i in range(10):
		nn = [81, 85, 88, 93][i % 4] + 12 * (i // 4 % 2)
		out = S.place(out, S.pan(S.bell(S.midi(nn), 1.2, decay=3), -0.7 + 0.15 * i) * 0.18, hit + 0.15 + i * 0.07)
	out = S.reverb(out, r, size=2.6, mix=0.35)
	return S.norm_peak(out, 0.95)


def sting_ascension(r):
	d = 5.0
	out = np.zeros((n_of(d), 2), np.float32)
	scale = [62, 66, 69, 73, 74, 78, 81, 85, 86]
	step = 0.13
	for i, nn in enumerate(scale):
		out = S.place(out, S.pan(S.bell(S.midi(nn + 12), 1.4, decay=2.2) * 0.4, -0.8 + 0.2 * i), i * step)
	hit = len(scale) * step + 0.1
	out = S.place(out, S.pan(riser(r, hit, 400, 7000) * 0.35, 0), 0)
	ch = [50, 57, 62, 66, 69, 74, 78]
	out = S.place(out, pad(ch, d - hit, r, cut=5500, attack=0.05, voices=5, det=0.014) * 1.1, hit)
	out = S.place(out, brass([62, 66, 69, 74], 1.6, r, 4500) * 0.6, hit)
	out = S.place(out, S.pan(kick(r, 120, 0.6) * 0.8 + 0, 0), hit)
	out = S.place(out, S.pan(crash(r, 3.0), -0.1) * 0.45, hit)
	out = S.place(out, S.pan(S.bell(S.midi(98), 3.0, decay=1.0, bright=0.6), 0.3) * 0.25, hit + 0.2)
	out = S.reverb(out, r, size=3.0, mix=0.4)
	return S.norm_peak(out, 0.95)


STINGS = [
	("MusStingVictory", 401, sting_victory, "Race/boss victory", "short triumphant fanfare: run-up + major chord hit + sparkle"),
	("MusStingRebirth", 402, sting_rebirth, "Rebirth", "riser into a bright burst chord with shimmer"),
	("MusStingAscension", 403, sting_ascension, "Ascension", "ascending bell scale into a huge sustained chord"),
]


# ======================================================================= jobs


def seam(x):
	"""Wrap discontinuity: |last->first sample step| over the 99th percentile of all sample steps (<1 = inaudible)."""
	x = st(x)
	d = np.abs(np.diff(x, axis=0)).max(axis=1)
	jump = float(np.abs(x[0] - x[-1]).max())
	return round(jump / (float(np.percentile(d, 99)) + 1e-9), 3)


def seam_ogg(path):
	"""Same check on the decoded OGG (what the game will loop)."""
	import subprocess

	raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-"], capture_output=True).stdout
	return seam(np.frombuffer(raw, np.float32).reshape(-1, 2))


TABLES = {"music": MUSIC, "amb": AMB_LOOPS, "shot": AMB_SHOTS, "sting": STINGS}


def job(item):
	kind, idx = item
	row = TABLES[kind][idx]
	if kind == "amb":
		key, seed, layers, replaces, area, purpose = row
		x = amb_bed(key, seed, layers)
		meta = dict(area=area, purpose=purpose, replaces=replaces, variants=[], seed=seed, notes=f"seamless loop (equal-power wrap); wrap-step ratio {seam(x)} (<1 = smaller than the loudest 1% of sample steps)")
		info = render_loop(x, key, "ambience", meta)
		info["notes"] += f", decoded OGG {seam_ogg(os.path.join(LANE, info['file']))}"
		return info
	if kind == "shot":
		key, seed, maker, area, purpose = row
		x = maker(S.rng(seed))
		if x.ndim == 2:
			x = x.mean(axis=1)
		x = S.trim_tail(S.norm_peak(x.astype(np.float32), 0.9), 3e-4)[: n_of(4.0)]
		meta = dict(area=area, purpose=purpose, replaces="new", variants=[], seed=seed, notes="3D one-shot, mono")
		info = render_shot(x, key, "sfx", meta, stereo=False)
		if info.get("lufs") is not None:
			info["notes"] += f"; suggested in-game Volume x{min(2.5, 10 ** ((-20 - info['lufs']) / 20)):.2f} to sit at about -20 LUFS with the others"
		return info
	if kind == "music":
		spec = dict(row)
		spec["key"] = spec.pop("key_")
		x = build(spec)
		bars = sum(sct["bars"] for sct in spec["sections"])
		meta = dict(
			key=row["key"], area=row["area"], purpose=row["purpose"], replaces="new", variants=[], seed=row["seed"],
			notes=f"in-house fallback; {row['bpm']} BPM, {bars} bars, seamless (exact bar length, built periodic; wrap = the bar-1 downbeat), wrap-step ratio {seam(x)}",
		)
		info = render_loop(x, row["key"], "music", meta)
		info["notes"] += f", decoded OGG {seam_ogg(os.path.join(LANE, info['file']))}"
		return info
	key, seed, fn, area, purpose = row
	x = fn(S.rng(seed))
	cap = n_of(6.0)
	if len(x) > cap - n_of(0.9):
		x = x[:cap].copy()
		x[-n_of(0.9) :] *= np.linspace(1, 0, n_of(0.9), dtype=np.float32)[:, None] ** 2
	meta = dict(area=area, purpose=purpose, replaces="new", variants=[], seed=seed, notes="signature sting, one fixed version")
	return render_shot(x, key, "sting", meta, stereo=True)


def main():
	alljobs = [(k, i) for k in ("music", "amb", "shot", "sting") for i in range(len(TABLES[k]))]
	jobs = list(alljobs)

	def keyof(j):
		row = TABLES[j[0]][j[1]]
		return row["key"] if j[0] == "music" else row[0]

	filt = sys.argv[1:]
	if filt:
		jobs = [j for j in jobs if any(f in keyof(j) for f in filt)]
	with Pool(min(8, max(1, len(jobs)))) as p:
		results = p.map(job, jobs, chunksize=1)
	path = os.path.join(LANE, "manifest.json")
	old = []
	if filt and os.path.exists(path):
		with open(path) as f:
			old = json.load(f)
	byk = {o["key"]: o for o in old}
	for res in results:
		byk[res["key"]] = res
	order = [keyof(j) for j in alljobs]
	rows = [byk[k] for k in order if k in byk]
	fields = ["key", "family", "area", "purpose", "replaces", "variants", "seed", "lufs", "true_peak", "seconds", "notes", "file"]
	rows = [{k: rw.get(k) for k in fields} for rw in rows]
	with open(path, "w") as f:
		json.dump(rows, f, indent=1)
	for rw in results:
		print(f"{rw['key']:24s} {rw['family']:9s} {rw['seconds']:7.2f}s  {rw['lufs']}  LUFS  tp {rw['true_peak']}  {rw.get('notes', '')}")


if __name__ == "__main__":
	main()
