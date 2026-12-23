"""Anime Run audio rehaul, Phase 1 proposal samples: lane race_boss_world (racing, boss, world).

Run: /home/dev/AnimeRun/audio-venv/bin/python -I gen_race_boss_world.py [key-prefix ...]
Everything is synthesized from oscillators, noise and filters (shared kit synth.py). No samples, no voices,
no show melodies; all motifs are original. Every key has its own seed, so renders are reproducible.
"""

import json
import os
import sys
import tempfile

sys.path.insert(0, "/home/dev/AnimeRun/agents/audio/tools/audio")
import numpy as np  # noqa: E402
import synth as S  # noqa: E402
from scipy import signal  # noqa: E402

SR = S.SR
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
os.chdir(HERE)

PENTA = [m for m in range(48, 110) if m % 12 in (2, 4, 6, 9, 11)]  # D major pentatonic


# ---------------- helpers (lane-local; synth.py is read-only) ----------------


def f32(x):
	return np.asarray(x, dtype=np.float32)


def nz(x):
	m = float(np.max(np.abs(x))) if len(x) else 0.0
	return f32(x / m) if m > 0 else f32(x)


def st(x):
	return S.to_stereo(f32(x))


def mix(dst, src, at=0.0, gain=1.0, p=None):
	"""Place src into dst at time `at`; pans mono src when dst is stereo."""
	src = f32(src) * gain
	if dst.ndim == 2 and src.ndim == 1:
		src = S.pan(src, 0.0 if p is None else p)
	return S.place(dst, src, at)


def tsweep(x, fc, kind="bp", width=1.5, block=256):
	"""Block-wise time-varying Butterworth filter (vectorised). fc: per-sample Hz."""
	if x.ndim == 2:
		return np.stack([tsweep(x[:, c], fc, kind, width, block) for c in range(2)], axis=1)
	out = np.zeros_like(x)
	zi = np.zeros((1, 2))
	for i in range(0, len(x), block):
		f = float(fc[min(i, len(fc) - 1)])
		if kind == "bp":
			f = min(max(f, 40.0), SR * 0.44 / width)
			sos = signal.butter(1, [f / width, f * width], "band", fs=SR, output="sos")
		elif kind == "lp":
			sos = signal.butter(2, min(max(f, 30.0), SR * 0.44), "low", fs=SR, output="sos")
		else:
			sos = signal.butter(2, min(max(f, 30.0), SR * 0.44), "high", fs=SR, output="sos")
		y, zi = signal.sosfilt(sos, x[i : i + block], zi=zi)
		out[i : i + block] = y
	return f32(out)


def tone(f, dur, kind="saw", det=0.006, cut=5000, a=0.004, d=0.08, s=0.5, rel=0.1):
	if kind == "saw":
		x = S.saw(f, dur) + 0.8 * S.saw(f * (1 + det), dur) + 0.8 * S.saw(f * (1 - det), dur)
	elif kind == "square":
		x = S.square(f, dur) + 0.7 * S.square(f * (1 + det), dur)
	elif kind == "tri":
		x = S.tri(f, dur)
	else:
		x = S.sine(f, dur) + 0.3 * S.sine(f * 2, dur)
	x = S.lp(nz(x), cut)
	return f32(x * S.env_adsr(dur, a, d, s, rel))


def chord(notes, dur, **kw):
	out = np.zeros(S.n_of(dur), dtype=np.float32)
	for m in notes:
		out += tone(S.midi(m), dur, **kw)
	return nz(out)


def ping(m, dur=0.5, decay=7.0, bright=0.7):
	return S.bell(S.midi(m), dur, decay=decay, bright=bright)


def sparkle(r, dur, n, lo=84, hi=100, gain=0.35, tail=0.5):
	out = S.silence(dur + tail, stereo=True)
	pool = [m for m in PENTA if lo <= m <= hi]
	for _ in range(n):
		b = S.bell(S.midi(int(r.choice(pool))), 0.4, decay=10, bright=0.5) * r.uniform(0.4, 1.0) * gain
		out = mix(out, b, r.uniform(0, dur), p=r.uniform(-0.85, 0.85))
	return out


def env_swell(dur, peak=0.6, rise=2.0, fall=0.7):
	a = S.env_ramp(dur * peak, 0, 1, rise)
	b = S.env_ramp(dur - len(a) / SR, 1, 0, fall)
	return S.pad_to(f32(np.concatenate([a, b])), S.n_of(dur))


def whoosh(r, dur, f0, f1, peak=0.6, width=1.5, color="pink", fc=None):
	n = S.noise(dur, r, color)
	fc = S.glide(f0, f1, dur) if fc is None else fc
	return nz(tsweep(n, fc, "bp", width) * env_swell(dur, peak))


def impact(r, size=1.0, dur=1.0, crack=0.6):
	out = np.zeros(S.n_of(dur), dtype=np.float32)
	c = S.hp(S.noise(0.05, r), 1800) * S.env_exp(0.05, 80)
	th = S.sine(S.glide(150, 36, 0.6, curve=0.45), 0.6) * S.env_exp(0.6, 6.5 / size)
	body = nz(S.lp(S.noise(0.7, r, "brown"), 420)) * S.env_exp(0.7, 7 / size)
	out = mix(out, c, 0, crack)
	out = mix(out, th, 0.004, 1.0)
	out = mix(out, body, 0, 0.55)
	return nz(S.distort(nz(out), 1.6))


def growl(r, dur, f0, f1, rough=0.8, form=(320, 1100), drive=3.0, curve=1.0):
	f = S.glide(f0, f1, dur, curve)
	jit = nz(S.lp(S.noise(dur, r), 9))
	f = f * (1 + 0.035 * jit)
	v = S.saw(f, dur) + 0.7 * S.saw(f * 1.013, dur) + 0.6 * S.saw(f * 0.497, dur)
	am = nz(S.lp(S.noise(dur, r), 70)) * rough
	v = S.distort(nz(v) * (1 + am) * 0.6, drive)
	body = S.bp(v, form[0], form[1]) + 0.5 * S.lp(v, 260)
	breath = S.bp(S.noise(dur, r, "pink"), 350, 2600) * (0.6 + 0.4 * np.abs(am))
	return nz(nz(body) + 0.45 * nz(breath))


def riser(r, dur, f0=250, f1=5000, tonal=None):
	n = S.noise(dur, r, "pink")
	x = nz(tsweep(n, S.glide(f0, f1, dur, 1.3), "bp", 1.4))
	if tonal:
		g = S.glide(tonal[0], tonal[1], dur, 1.4)
		x = x + 0.6 * nz(S.lp(S.saw(g, dur) + S.saw(g * 1.5, dur) * 0.5, 3500))
	return nz(x) * S.env_ramp(dur, 0.02, 1.0, 2.2)


def thunk(r, f0=150, dur=0.3):
	t = S.sine(S.glide(f0, 55, dur, 0.5), dur) * S.env_exp(dur, 14)
	n = S.lp(S.noise(dur, r, "pink"), 1100) * S.env_exp(dur, 30)
	return nz(t + 0.4 * nz(n))


def coin(m, dur=0.35):
	out = np.zeros(S.n_of(dur), dtype=np.float32)
	out = mix(out, ping(m, dur, 9, 0.9), 0, 0.8)
	out = mix(out, ping(m + 7, dur - 0.04, 10, 0.9), 0.04, 1.0)
	return out


def verb(x, r, size=1.2, mix_=0.22):
	return S.reverb(st(x), r, size=size, mix=mix_)


def mono(dur):
	return np.zeros(S.n_of(dur), dtype=np.float32)


def stereo(dur):
	return S.silence(dur, stereo=True)


# ---------------- A) Racing ----------------


def race_vs(r):
	o = stereo(1.6)
	o = mix(o, whoosh(r, 0.38, 300, 4000, peak=0.85, color="white"), 0, 0.45)
	o = mix(o, impact(r, 1.2, 1.2), 0.3, 0.9)
	shing = S.fm(1900, 1.41, 3.5, 0.9, S.env_exp(0.9, 5)) * S.env_exp(0.9, 4)
	o = mix(o, shing, 0.3, 0.35, p=0.3)
	o = mix(o, S.distort(chord([40, 47, 52], 0.9, s=0.4, rel=0.4, cut=2600), 2.0), 0.3, 0.6, p=-0.15)
	o = mix(o, S.distort(chord([43, 50, 55, 62], 0.8, s=0.35, rel=0.45, cut=3200), 2.0), 0.62, 0.55, p=0.15)
	o = mix(o, sparkle(r, 0.5, 8, 88, 100, 0.25), 0.62)
	return verb(o, r, 1.3, 0.2)


def race_count(r, m):
	x = tone(S.midi(m), 0.2, "square", cut=4200, s=0.6, rel=0.08) * 0.6 + 0.6 * ping(m + 12, 0.2, 14, 0.4)
	return nz(x)


def race_go(r):
	o = stereo(0.9)
	o = mix(o, chord([86, 90, 93], 0.7, kind="saw", cut=6000, s=0.55, rel=0.3), 0, 0.7)
	o = mix(o, ping(98, 0.6, 7), 0, 0.4)
	o = mix(o, whoosh(r, 0.5, 600, 6000, peak=0.25, color="white"), 0, 0.4)
	o = mix(o, impact(r, 0.7, 0.6, crack=0.8), 0, 0.5)
	return verb(o, r, 0.9, 0.18)


def race_run_wind(r):
	dur = 4.75
	t = S.t_axis(dur)
	chans = []
	for c in range(2):
		fc = 1100 * (1 + 0.28 * np.sin(2 * np.pi * t / 2.0 + c * 1.3)) * (1 + 0.08 * np.sin(2 * np.pi * t * 3 / 4.0))
		x = nz(tsweep(S.noise(dur, r, "pink"), fc, "bp", 1.9))
		flutter = 1 + 0.12 * nz(S.lp(S.noise(dur, r), 14))
		chans.append(x * flutter + 0.35 * nz(S.hp(S.noise(dur, r, "pink"), 3500)))
	return S.make_loop(np.stack(chans, axis=1), 0.75)


def race_step(r, i):
	d = 0.12
	o = mono(d)
	f0 = r.uniform(95, 130)
	th = S.sine(S.glide(f0, 50, 0.06), 0.06) * S.env_exp(0.06, 55)
	sc = S.bp(S.noise(0.05, r), r.uniform(700, 1100), r.uniform(2800, 4200)) * S.env_exp(0.05, r.uniform(70, 110))
	o = mix(o, sc, 0, r.uniform(0.35, 0.55))
	o = mix(o, th, r.uniform(0.004, 0.012), 1.0)
	return nz(o)


def race_power_speed(r):
	o = stereo(0.9)
	g = S.glide(260, 2600, 0.26, 1.2)
	zip_ = S.lp(S.saw(g, 0.26) + 0.5 * S.square(g * 0.5, 0.26), 5000) * S.env_ramp(0.26, 0.3, 1.0)
	o = mix(o, nz(zip_), 0, 0.5)
	o = mix(o, whoosh(r, 0.3, 500, 7000, peak=0.9, color="white"), 0, 0.35)
	for k, m in enumerate([88, 92, 95, 100]):  # E major: warm "orange" brightness
		o = mix(o, ping(m, 0.5, 8, 0.9), 0.24 + 0.045 * k, 0.45, p=-0.4 + 0.27 * k)
	o = mix(o, sparkle(r, 0.35, 10, 90, 104, 0.3), 0.26)
	return verb(o, r, 0.9, 0.16)


def race_power_stamina(r):
	o = stereo(1.0)
	for k, m in enumerate([74, 78, 81, 86, 90]):
		b = tone(S.midi(m), 0.3, "sine", cut=7000, a=0.01, d=0.1, s=0.3, rel=0.15)
		o = mix(o, b, 0.06 * k, 0.4, p=-0.3 + 0.15 * k)
	air = S.hp(S.noise(0.8, r, "pink"), 2800) * env_swell(0.8, 0.45)
	o = mix(o, nz(air), 0.05, 0.25)
	o = mix(o, chord([74, 78, 81], 0.8, kind="tri", a=0.08, s=0.5, rel=0.35, cut=3000), 0.1, 0.3)
	return verb(o, r, 1.2, 0.25)


def race_stamina_low(r):
	o = mono(0.7)
	for k, m in enumerate([79, 74]):
		n = tone(S.midi(m), 0.26, "tri", cut=2400, a=0.02, d=0.1, s=0.4, rel=0.12)
		n = n * (1 + 0.25 * np.sin(2 * np.pi * 9 * S.t_axis(0.26)))
		o = mix(o, n, 0.2 * k, 0.8)
	return nz(o)


def race_tag_in(r):
	o = stereo(0.6)
	w = whoosh(r, 0.26, 400, 3500, peak=0.85)
	o = mix(o, S.pan(w, S.env_ramp(0.26, -0.7, 0.3)), 0)
	clap = mono(0.15)
	for k in range(3):
		clap = mix(clap, S.bp(S.noise(0.012, r), 900, 2600) * S.env_exp(0.012, 200), 0.009 * k, 0.8)
	clap = mix(clap, S.bp(S.noise(0.12, r), 900, 2600) * S.env_exp(0.12, 28), 0.027, 1.0)
	o = mix(o, nz(clap), 0.22, 0.8)
	o = mix(o, chord([62, 69, 74], 0.22, kind="saw", cut=3500, s=0.3, rel=0.1), 0.22, 0.4)
	return verb(o, r, 0.6, 0.12)


def race_lead_gain(r):
	o = mono(0.45)
	for k, m in enumerate([79, 83, 86]):
		o = mix(o, tone(S.midi(m), 0.16, "square", cut=4500, s=0.4, rel=0.08), 0.06 * k, 0.6)
		o = mix(o, ping(m + 12, 0.2, 14, 0.4), 0.06 * k, 0.25)
	return nz(o)


def race_lead_lose(r):
	o = mono(0.4)
	for k, m in enumerate([76, 71]):
		o = mix(o, tone(S.midi(m), 0.17, "tri", cut=1600, s=0.4, rel=0.08), 0.09 * k, 0.6)
	return nz(o)


def race_track_won(r):
	o = stereo(2.2)
	o = mix(o, impact(r, 0.9, 0.8), 0, 0.5)
	for k, m in enumerate([74, 78, 81]):
		o = mix(o, tone(S.midi(m), 0.14, "saw", cut=4200, s=0.6, rel=0.06), 0.1 * k, 0.45)
	o = mix(o, chord([62, 69, 74, 78, 86], 1.5, kind="saw", cut=4800, s=0.6, rel=0.6), 0.3, 0.65)
	o = mix(o, ping(93, 1.0, 4, 0.8), 0.3, 0.3)
	o = mix(o, sparkle(r, 0.9, 16, 88, 104, 0.3), 0.3)
	return verb(o, r, 1.6, 0.22)


def race_cash_out(r, tier):
	base = 81 + 2 * (tier - 1)
	coins = tier + 1
	o = stereo(0.35 + 0.065 * coins + 0.5)
	for k in range(coins):
		m = base + [0, 2, 4, 7, 9, 12][k % 6]
		o = mix(o, coin(m), 0.065 * k, 0.6, p=r.uniform(-0.5, 0.5))
	if tier >= 3:
		o = mix(o, sparkle(r, 0.065 * coins + 0.1, 4 * tier, 90, 104, 0.25), 0.05)
	if tier == 5:
		o = mix(o, chord([base, base + 4, base + 7, base + 12], 0.7, kind="saw", cut=5000, s=0.4, rel=0.4), 0.065 * coins, 0.35)
	return verb(o, r, 0.8, 0.14)


def race_checkpoint(r):
	o = stereo(0.9)
	o = mix(o, whoosh(r, 0.25, 1500, 6000, peak=0.8, color="white"), 0, 0.2)
	o = mix(o, ping(88, 0.6, 6, 0.9), 0.05, 0.6, p=-0.2)
	o = mix(o, ping(95, 0.6, 6, 0.9), 0.12, 0.6, p=0.2)
	o = mix(o, coin(93), 0.2, 0.35)
	o = mix(o, sparkle(r, 0.3, 8, 90, 104, 0.25), 0.12)
	return verb(o, r, 0.9, 0.18)


def race_lose(r):
	o = stereo(1.5)
	for k, m in enumerate([79, 76, 72]):  # light, cartoon descending: G E C
		o = mix(o, tone(S.midi(m), 0.16, "square", cut=2600, s=0.5, rel=0.08), 0.15 * k, 0.5)
		o = mix(o, ping(m + 12, 0.25, 12, 0.3), 0.15 * k, 0.15)
	g = S.glide(330, 150, 0.45, 0.7)
	bwomp = S.lp(S.tri(220, 0.45) * 0 + S.sine(g, 0.45) + 0.4 * S.saw(g, 0.45), 1400) * S.env_adsr(0.45, 0.01, 0.1, 0.6, 0.2)
	o = mix(o, nz(bwomp), 0.47, 0.55)
	o = mix(o, thunk(r, 120, 0.3), 0.85, 0.35)
	return verb(o, r, 1.0, 0.16)


def race_exhausted(r):
	o = mono(0.95)
	g = S.glide(520, 140, 0.7, 0.8) * (1 + 0.02 * np.sin(2 * np.pi * 7 * S.t_axis(0.7)))
	d = S.lp(S.tri(1, 0.7) * 0 + S.saw(g, 0.7) * 0.5 + S.sine(g, 0.7), 1800) * S.env_adsr(0.7, 0.01, 0.1, 0.7, 0.3)
	o = mix(o, nz(d), 0, 0.6)
	br = tsweep(S.noise(0.6, r, "pink"), S.glide(1600, 500, 0.6), "bp", 1.5) * S.env_exp(0.6, 4)
	o = mix(o, nz(br), 0, 0.35)
	o = mix(o, thunk(r, 130, 0.25), 0.62, 0.45)
	return nz(o)


def race_new_best(r):
	o = stereo(2.0)
	t = S.t_axis(1.4)
	pad = (S.sine(S.midi(74), 1.4) + S.sine(S.midi(74) * 1.004, 1.4) + 0.6 * S.sine(S.midi(81) * 0.997, 1.4)) * env_swell(1.4, 0.35)
	pad = S.chorus(nz(pad) * (1 + 0.15 * np.sin(2 * np.pi * 5 * t)), 0.004, 0.6)
	o = mix(o, pad, 0, 0.35)
	for k, m in enumerate([81, 85, 88, 93]):
		o = mix(o, ping(m, 0.8, 5, 0.8), 0.15 + 0.09 * k, 0.5, p=-0.45 + 0.3 * k)
	o = mix(o, sparkle(r, 0.8, 14, 90, 106, 0.25), 0.3)
	return verb(o, r, 2.2, 0.35)


def race_hand_off(r):
	o = stereo(0.5)
	w = whoosh(r, 0.2, 700, 4000, peak=0.7)
	o = mix(o, S.pan(w, S.env_ramp(0.2, -0.5, 0.5)), 0, 0.5)
	o = mix(o, S.pluck(392, 0.25, r, 0.99), 0.15, 0.55)
	o = mix(o, ping(88, 0.3, 10, 0.6), 0.16, 0.35)
	return verb(o, r, 0.5, 0.1)


def race_duel_tick(r):
	o = mono(0.09)
	o = mix(o, S.sine(1400, 0.09) * S.env_exp(0.09, 55), 0, 0.8)
	o = mix(o, S.sine(2800, 0.09) * S.env_exp(0.09, 90), 0, 0.2)
	o = mix(o, S.hp(S.noise(0.005, r), 3000), 0, 0.3)
	return nz(o)


def race_duel_invite(r):
	o = stereo(0.8)
	o = mix(o, ping(86, 0.6, 6, 0.8), 0, 0.6, p=-0.2)
	o = mix(o, ping(93, 0.6, 6, 0.8), 0.13, 0.6, p=0.2)
	o = mix(o, S.distort(chord([50, 57], 0.3, kind="saw", cut=1800, s=0.3, rel=0.1), 1.5), 0, 0.25)
	o = mix(o, sparkle(r, 0.25, 6, 90, 102, 0.2), 0.13)
	return verb(o, r, 0.8, 0.15)


def race_duel_win(r):
	o = stereo(1.5)
	o = mix(o, impact(r, 1.0, 0.9), 0, 0.55)
	o = mix(o, chord([62, 69, 74, 78], 0.22, kind="saw", cut=4500, s=0.5, rel=0.08), 0, 0.5)
	o = mix(o, chord([67, 74, 79, 83], 0.9, kind="saw", cut=5000, s=0.5, rel=0.45), 0.2, 0.55)
	o = mix(o, sparkle(r, 0.6, 12, 88, 104, 0.3), 0.2)
	return verb(o, r, 1.3, 0.2)


def race_duel_lose(r):
	o = stereo(1.2)
	o = mix(o, thunk(r, 140, 0.35), 0, 0.6)
	for k, m in enumerate([74, 70]):
		o = mix(o, tone(S.midi(m), 0.3, "tri", cut=1700, s=0.5, rel=0.15), 0.08 + 0.2 * k, 0.5)
	return verb(o, r, 0.9, 0.15)


# ---------------- B) Boss ----------------


def debris(r, dur, n, lo=1200, hi=5000):
	o = mono(dur + 0.05)
	for _ in range(n):
		d = S.bp(S.noise(0.02, r), lo, hi) * S.env_exp(0.02, r.uniform(120, 260))
		o = mix(o, d, r.uniform(0, dur) ** 1.0, r.uniform(0.1, 0.5))
	return o


def boss_rise_rumble(r):
	d = 3.0
	o = stereo(d)
	rum = nz(S.lp(S.noise(d, r, "brown"), 180)) * S.env_ramp(d, 0.1, 1.0, 1.5)
	sub = S.sine(38 * (1 + 0.04 * np.sin(2 * np.pi * 3 * S.t_axis(d))), d) * S.env_ramp(d, 0.0, 1.0, 1.2)
	o = mix(o, rum, 0, 0.8)
	o = mix(o, sub, 0, 0.6)
	for _ in range(40):  # debris gets denser toward the end
		at = d * (1 - r.uniform(0, 1) ** 2)
		db = S.bp(S.noise(0.03, r), 900, 4500) * S.env_exp(0.03, 140)
		o = mix(o, db, min(at, d - 0.05), r.uniform(0.05, 0.25), p=r.uniform(-0.8, 0.8))
	return verb(o, r, 1.4, 0.15)


def boss_roar(r):
	d = 1.6
	g = growl(r, d, 115, 78, rough=0.9, form=(300, 1200))
	g = g * S.env_adsr(d, 0.12, 0.3, 0.75, 0.6)
	o = stereo(d)
	o = mix(o, S.chorus(g, 0.006, 0.7), 0, 0.9)
	o = mix(o, nz(S.lp(S.noise(d, r, "brown"), 150)) * S.env_adsr(d, 0.15, 0.3, 0.6, 0.6), 0, 0.4)
	return verb(o, r, 1.6, 0.25)


def boss_slash(r):
	o = stereo(0.6)
	w = nz(tsweep(S.noise(0.18, r), S.glide(1200, 7000, 0.18), "bp", 1.8)) * env_swell(0.18, 0.75)
	o = mix(o, S.pan(w, S.env_ramp(0.18, -0.8, 0.8)), 0, 0.7)
	shing = S.fm(2100, 1.41, 3.0, 0.5, S.env_exp(0.5, 6)) * S.env_exp(0.5, 7)
	o = mix(o, shing, 0.12, 0.35, p=0.4)
	o = mix(o, ping(100, 0.4, 12, 0.6), 0.12, 0.2, p=0.4)
	return verb(o, r, 0.7, 0.12)


def boss_impact(r):
	o = stereo(1.4)
	o = mix(o, impact(r, 1.4, 1.3), 0, 1.0)
	o = mix(o, debris(r, 0.5, 18), 0.05, 0.4)
	return verb(o, r, 1.2, 0.18)


def boss_charge(r):
	d = 1.6
	o = stereo(d + 0.3)
	o = mix(o, riser(r, d, 200, 5000, tonal=(110, 440)), 0, 0.7)
	g = growl(r, d, 55, 110, rough=0.5, form=(150, 700), drive=2.0) * S.env_ramp(d, 0.2, 1.0, 1.5)
	o = mix(o, g, 0, 0.45)
	o = mix(o, S.hp(S.noise(0.15, r), 3000) * S.env_exp(0.15, 25), d - 0.02, 0.5)
	return verb(o, r, 1.0, 0.15)


def boss_wheel_click(r):
	o = mono(0.07)
	o = mix(o, S.hp(S.noise(0.004, r), 2500), 0, 0.6)
	o = mix(o, S.sine(2300, 0.06) * S.env_exp(0.06, 110), 0.001, 0.7)
	o = mix(o, S.sine(900, 0.05) * S.env_exp(0.05, 140), 0.001, 0.4)
	return nz(o)


def boss_enraged(r):
	d = 2.0
	o = stereo(d)
	o = mix(o, impact(r, 1.5, 1.2), 0, 0.8)
	cl = S.distort(chord([38, 39, 45, 50, 51], 1.6, kind="saw", cut=2200, a=0.02, s=0.7, rel=0.5), 3.0)
	o = mix(o, cl, 0.05, 0.55)
	g = growl(r, 1.4, 70, 120, rough=1.0) * env_swell(1.4, 0.7)
	o = mix(o, g, 0.2, 0.55)
	o = mix(o, riser(r, 0.7, 400, 4000), 0.9, 0.4)
	return verb(o, r, 1.4, 0.2)


def boss_scream(r):
	d = 6.0
	build = 5.3
	o = stereo(d + 0.4)
	g = growl(r, build + 0.6, 68, 185, rough=1.1, form=(380, 1600), drive=2.5, curve=1.6)
	e = np.concatenate([S.env_ramp(build, 0.05, 1.0, 1.8), S.env_ramp(0.6, 1.0, 0.0, 0.5)])
	g = S.pad_to(g, len(e)) * S.pad_to(e, len(g))
	g2 = growl(r, build + 0.6, 136, 370, rough=1.2, form=(900, 2800), drive=3.5, curve=1.6)
	g2 = g2 * S.pad_to(np.concatenate([S.env_ramp(build, 0.0, 0.7, 2.6), S.env_ramp(0.6, 0.7, 0.0, 0.5)]), len(g2))
	o = mix(o, S.chorus(g, 0.007, 0.5), 0, 0.85, p=-0.1)
	o = mix(o, S.chorus(g2, 0.005, 0.9), 0, 0.5, p=0.1)
	rum = nz(S.lp(S.noise(d, r, "brown"), 160)) * S.env_ramp(d, 0.1, 1.0, 1.4) * S.pad_to(env_swell(d, 0.92), S.n_of(d))
	o = mix(o, rum, 0, 0.45)
	return verb(o, r, 2.0, 0.25)


def mage_lightning(r, i):
	d = 1.3
	o = stereo(d)
	cr = mono(0.12)
	for _ in range(int(r.integers(5, 9))):
		ln = r.uniform(0.004, 0.02)
		cr = mix(cr, S.hp(S.noise(ln, r), 2000), r.uniform(0, 0.08), r.uniform(0.5, 1.0))
	o = mix(o, nz(cr), 0, 0.8, p=r.uniform(-0.3, 0.3))
	walk = 2600 * np.exp(np.cumsum(r.standard_normal(S.n_of(0.18))) * 0.004)
	zap = S.lp(S.saw(np.clip(walk, 800, 6000), 0.18), 7000) * S.env_exp(0.18, 18)
	o = mix(o, zap, 0, 0.35)
	th = nz(S.lp(S.noise(1.1, r, "brown"), 260)) * S.env_adsr(1.1, 0.03, 0.2, 0.5, 0.8)
	o = mix(o, th, 0.06, 0.8)
	return verb(o, r, 1.3, 0.2)


def mage_barrage(r):
	o = stereo(1.6)
	for k in range(8):
		pw = S.sine(S.glide(r.uniform(2000, 2600), 450, 0.13), 0.13) * S.env_exp(0.13, 18)
		pw = pw + 0.3 * S.hp(S.noise(0.13, r), 4000) * S.env_exp(0.13, 30)
		o = mix(o, nz(pw), 0.14 * k, 0.6, p=(-0.6 if k % 2 else 0.6))
		o = mix(o, thunk(r, 110, 0.15), 0.14 * k + 0.1, 0.3, p=(-0.3 if k % 2 else 0.3))
	return verb(o, r, 1.0, 0.15)


def golem_slam(r):
	o = stereo(1.8)
	o = mix(o, impact(r, 2.0, 1.6, crack=0.4), 0, 1.0)
	o = mix(o, nz(S.lp(S.noise(0.4, r, "brown"), 900)) * S.env_exp(0.4, 9), 0, 0.5)
	o = mix(o, debris(r, 0.7, 30, 600, 3200), 0.06, 0.45)
	return verb(o, r, 1.4, 0.18)


def golem_sweep(r):
	d = 1.2
	o = stereo(d)
	fc = np.concatenate([S.glide(150, 650, d * 0.55), S.glide(650, 180, d - d * 0.55)])
	w = whoosh(r, d, 0, 0, peak=0.55, width=1.8, color="brown", fc=fc)
	o = mix(o, S.pan(w, S.env_ramp(d, -0.8, 0.8)), 0, 0.85)
	grain = (r.uniform(0, 1, S.n_of(d)) > 0.995).astype(np.float32)
	scrape = S.bp(S.noise(d, r) * 0.3 + grain, 700, 2200) * env_swell(d, 0.5)
	o = mix(o, nz(scrape), 0, 0.3)
	return verb(o, r, 1.0, 0.15)


def king_gates(r):
	o = stereo(2.2)
	pad = chord([62, 69, 74, 81], 2.0, kind="sine", a=0.3, s=0.7, rel=0.6)
	o = mix(o, pad, 0, 0.2)
	for k in range(5):
		at = 0.08 + 0.25 * k
		p = -0.8 + 0.4 * k
		sw = nz(S.hp(S.noise(0.18, r, "pink"), 2500)) * S.env_ramp(0.18, 0, 1, 2.5)
		o = mix(o, sw, max(0.0, at - 0.1), 0.25, p=p)
		for j, m in enumerate(r.choice([81, 85, 88, 93, 97], 2, replace=False)):
			o = mix(o, ping(int(m), 0.8, 5, 0.9), at + 0.02 * j, 0.35, p=p)
		o = mix(o, S.fm(S.midi(57), 2.0, 2.0, 0.4, S.env_exp(0.4, 8)) * S.env_exp(0.4, 8), at, 0.25, p=p)
	return verb(o, r, 1.8, 0.28)


def king_charge(r):
	d = 3.0
	t = S.t_axis(d)
	o = stereo(d + 0.3)
	g = S.glide(1.0, 1.5, d, 1.6)
	pad = np.zeros(S.n_of(d), dtype=np.float32)
	for m in [50, 57, 62, 66]:
		pad += S.saw(S.midi(m) * g, d)
	rate = 4 + 14 * (t / d) ** 1.5
	trem = 0.75 + 0.25 * np.sin(2 * np.pi * np.cumsum(rate) / SR)
	pad = tsweep(nz(pad), S.glide(500, 6000, d, 1.5), "lp") * trem * S.env_ramp(d, 0.1, 1.0, 1.5)
	o = mix(o, S.chorus(nz(pad), 0.004, 0.8), 0, 0.55)
	o = mix(o, riser(r, d, 300, 7000), 0, 0.5)
	for _ in range(40):
		at = d * (1 - r.uniform(0, 1) ** 2.2)
		o = mix(o, ping(int(r.choice([88, 93, 97, 100, 105])), 0.3, 12, 0.5), at, r.uniform(0.08, 0.2), p=r.uniform(-0.8, 0.8))
	return verb(o, r, 1.6, 0.22)


def king_enuma(r):
	d = 2.0
	t = S.t_axis(d)
	o = stereo(d + 0.4)
	o = mix(o, impact(r, 1.3, 0.9), 0, 0.7)
	cl = np.zeros(S.n_of(d), dtype=np.float32)
	for m, dt in [(38, 1.0), (45, 1.004), (50, 0.997), (57, 1.006), (62, 1.0)]:
		cl += S.saw(S.midi(m) * dt * (1 + 0.003 * np.sin(2 * np.pi * 6 * t)), d)
	cl = S.distort(nz(cl), 2.5) * (0.8 + 0.2 * np.sin(2 * np.pi * 11 * t))
	env = np.concatenate([S.env_ramp(0.08, 0, 1), np.ones(S.n_of(d - 0.48)), S.env_ramp(0.4, 1, 0, 0.6)])
	env = S.pad_to(f32(env), S.n_of(d))
	beam = tsweep(cl, 2500 + 1500 * np.sin(2 * np.pi * 1.5 * t), "lp") * env
	roar = tsweep(S.noise(d, r, "pink"), 3000 + 2000 * np.sin(2 * np.pi * 2.0 * t + 1), "bp", 2.0) * env
	o = mix(o, S.chorus(nz(beam), 0.006, 0.9), 0.02, 0.7)
	o = mix(o, nz(roar), 0.02, 0.5)
	return verb(o, r, 1.6, 0.2)


def king_shields(r):
	o = stereo(1.1)
	w = nz(tsweep(S.noise(0.3, r), S.glide(1500, 8000, 0.3), "bp", 1.6)) * env_swell(0.3, 0.85)
	o = mix(o, w, 0, 0.35)
	for k, m in enumerate([93, 97, 100, 105]):
		o = mix(o, ping(m, 0.7, 6, 1.0), 0.22 + 0.035 * k, 0.4, p=-0.5 + 0.33 * k)
	hum = S.sine(110, 0.8) * (0.6 + 0.4 * np.sin(2 * np.pi * 8 * S.t_axis(0.8))) * env_swell(0.8, 0.2)
	o = mix(o, hum, 0.22, 0.35)
	return verb(o, r, 1.2, 0.25)


def boss_telegraph(r):
	o = mono(0.13)
	o = mix(o, tone(1760, 0.1, "square", cut=5000, s=0.8, rel=0.03), 0, 0.6)
	o = mix(o, tone(880, 0.1, "square", cut=3000, s=0.8, rel=0.03), 0, 0.4)
	return nz(o)


def boss_nice_dodge(r):
	o = stereo(0.7)
	for k, m in enumerate([83, 90]):
		o = mix(o, tone(S.midi(m), 0.16, "square", cut=5500, s=0.5, rel=0.08), 0.07 * k, 0.5)
		o = mix(o, ping(m + 12, 0.35, 9, 0.6), 0.07 * k, 0.3)
	o = mix(o, sparkle(r, 0.25, 8, 92, 104, 0.25), 0.1)
	return verb(o, r, 0.6, 0.12)


def boss_hit(r):
	o = mono(0.4)
	o = mix(o, S.sine(S.glide(170, 55, 0.3, 0.5), 0.3) * S.env_exp(0.3, 13), 0, 1.0)
	o = mix(o, S.lp(S.noise(0.12, r), 1300) * S.env_exp(0.12, 35), 0, 0.5)
	o = mix(o, S.hp(S.noise(0.02, r), 2500) * S.env_exp(0.02, 150), 0, 0.3)
	return nz(S.distort(nz(o), 1.8))


def boss_victory(r):
	o = stereo(3.0)
	o = mix(o, impact(r, 1.1, 1.0), 0, 0.55)
	for k, m in enumerate([74, 78, 81, 86]):
		o = mix(o, tone(S.midi(m), 0.16, "saw", cut=4500, s=0.6, rel=0.06), 0.12 * k, 0.45)
	o = mix(o, chord([62, 69, 74, 76, 78, 86], 1.8, kind="saw", cut=5200, a=0.01, s=0.65, rel=0.8), 0.5, 0.65)
	o = mix(o, chord([38, 50], 1.8, kind="saw", cut=900, s=0.6, rel=0.8), 0.5, 0.4)
	o = mix(o, ping(98, 1.4, 3, 0.8), 0.5, 0.3)
	o = mix(o, sparkle(r, 1.4, 26, 88, 106, 0.3), 0.5)
	return verb(o, r, 2.0, 0.24)


def boss_defeat(r):
	d = 2.2
	o = stereo(d)
	o = mix(o, impact(r, 1.4, 1.4, crack=0.2), 0, 0.5)
	sag = S.glide(1.0, 0.94, 1.8, 0.8)
	pad = np.zeros(S.n_of(1.8), dtype=np.float32)
	for m in [50, 53, 57, 62]:
		pad += S.tri(1, 1.8) * 0 + S.saw(S.midi(m) * sag, 1.8)
	pad = S.lp(nz(pad), 1400) * S.env_adsr(1.8, 0.05, 0.3, 0.6, 1.0)
	o = mix(o, pad, 0.1, 0.55)
	return verb(o, r, 1.8, 0.25)


def boss_invite(r):
	o = stereo(1.0)
	o = mix(o, ping(74, 0.8, 5, 0.9), 0, 0.55, p=-0.2)
	o = mix(o, ping(81, 0.8, 5, 0.9), 0.15, 0.55, p=0.2)
	o = mix(o, ping(80, 0.6, 6, 0.6), 0.3, 0.3)
	o = mix(o, S.sine(55, 0.7) * env_swell(0.7, 0.3), 0, 0.5)
	return verb(o, r, 1.2, 0.2)


# ---------------- C) World ----------------


def loop_len(base, xf=0.75):
	return base + xf


def world_rain(r):
	d = loop_len(8.0)
	chans = []
	for c in range(2):
		bed = nz(S.lp(S.hp(S.noise(d, r, "pink"), 350), 5200))
		drops = np.zeros(S.n_of(d), dtype=np.float32)
		for _ in range(420):
			dl = r.uniform(0.003, 0.009)
			f = r.uniform(1800, 6000)
			dr = S.bp(S.noise(dl, r), f / 1.3, f * 1.3) * S.env_exp(dl, 400)
			drops = S.place(drops, dr * r.uniform(0.2, 1.0), r.uniform(0, d - 0.01))
		rum = nz(S.lp(S.noise(d, r, "brown"), 140))
		chans.append(bed * 0.8 + nz(drops) * 0.35 + rum * 0.25)
	return S.make_loop(np.stack(chans, axis=1), 0.75)


def world_night(r):
	d = loop_len(8.0)
	o = stereo(d)
	for f, per, p in [(4300, 0.62, -0.6), (4750, 0.8, 0.5), (5200, 1.0, 0.05)]:
		ch = mono(0.13)
		for k in range(3):
			ch = mix(ch, S.sine(f, 0.025) * np.sin(np.pi * S.t_axis(0.025) / 0.025), 0.042 * k, 1.0)
		t0 = r.uniform(0, per)
		while t0 < d - 0.15:
			o = mix(o, ch, t0, r.uniform(0.15, 0.25), p=p)
			t0 += per * r.uniform(0.95, 1.05)
	t = S.t_axis(d)
	wind = nz(S.lp(S.noise(d, r, "brown"), 380)) * (0.7 + 0.3 * np.sin(2 * np.pi * t / 8.0))
	o = mix(o, st(wind), 0, 0.5)
	return S.make_loop(o, 0.75)


def world_gold_rush(r):
	d = loop_len(8.0)
	t = S.t_axis(d)
	o = stereo(d)
	pad = chord([62, 66, 69, 74], d, kind="saw", cut=1100, a=0.01, d=0.01, s=1.0, rel=0.01)
	pad = S.chorus(pad * (0.8 + 0.2 * np.sin(2 * np.pi * t / 4.0)), 0.004, 0.25)
	o = mix(o, pad, 0, 0.35)
	for _ in range(int(6 * d)):
		m = int(r.choice([86, 88, 90, 93, 95, 98, 100]))
		o = mix(o, ping(m, 0.5, 9, 0.6), r.uniform(0, d - 0.5), r.uniform(0.1, 0.3), p=r.uniform(-0.9, 0.9))
	jingle = nz(S.hp(S.noise(d, r), 6000)) * (0.5 + 0.5 * nz(S.lp(S.noise(d, r), 6)))
	o = mix(o, st(jingle), 0, 0.08)
	return S.make_loop(o, 0.75)


def world_aurora(r):
	d = loop_len(8.0)
	t = S.t_axis(d)
	o = stereo(d)
	pad = np.zeros(S.n_of(d), dtype=np.float32)
	for m in [62, 69, 74, 76, 81]:
		pad += S.sine(S.midi(m), d) + 0.5 * S.tri(S.midi(m) * 1.003, d)
	cut = 1500 + 1100 * np.sin(2 * np.pi * t / 8.0)
	pad = tsweep(nz(pad), cut, "lp")
	o = mix(o, S.chorus(nz(pad), 0.006, 0.25), 0, 0.6)
	air = nz(S.hp(S.noise(d, r, "pink"), 4000)) * (0.5 + 0.5 * np.sin(2 * np.pi * t / 4.0))
	o = mix(o, st(air), 0, 0.12)
	o = S.reverb(o, r, size=2.5, mix=0.35)[: len(o)]
	return S.make_loop(o, 0.75)


def world_weather_start(r):
	o = stereo(1.8)
	o = mix(o, whoosh(r, 0.9, 300, 3000, peak=0.7), 0, 0.4)
	for k, m in enumerate([74, 78, 81, 86, 90]):
		o = mix(o, ping(m, 0.8, 5, 0.8), 0.45 + 0.07 * k, 0.4, p=-0.5 + 0.25 * k)
	o = mix(o, sparkle(r, 0.6, 10, 88, 102, 0.2), 0.6)
	return verb(o, r, 1.6, 0.28)


def world_portal_hum(r):
	d = loop_len(4.0)
	t = S.t_axis(d)
	x = S.sine(55, d) + 0.7 * S.sine(110.5, d) + 0.35 * S.sine(165, d) + 0.25 * S.sine(220.5, d)
	sw = tsweep(S.noise(d, r, "pink"), 650 + 250 * np.sin(2 * np.pi * t / 4.0), "bp", 1.4)
	x = nz(x) * 0.8 + nz(sw) * 0.3 * (0.7 + 0.3 * np.sin(2 * np.pi * t / 2.0))
	return S.make_loop(nz(x), 0.75)


def world_race_gate_hum(r):
	d = loop_len(4.0)
	t = S.t_axis(d)
	x = S.lp(S.saw(110, d) + 0.6 * S.saw(220.3, d), 900) * (0.75 + 0.25 * np.sin(2 * np.pi * 4 * t))
	fizz = nz(S.hp(S.noise(d, r), 5000)) * (0.5 + 0.5 * np.sin(2 * np.pi * 8 * t)) ** 2
	return S.make_loop(nz(nz(x) + 0.15 * fizz), 0.75)


def world_boss_gate_charge(r):
	d = 2.0
	o = stereo(d + 0.2)
	o = mix(o, riser(r, d, 150, 3000, tonal=(45, 90)), 0, 0.7)
	o = mix(o, nz(S.lp(S.noise(d, r, "brown"), 160)) * S.env_ramp(d, 0.2, 1.0, 1.4), 0, 0.5)
	return verb(o, r, 1.2, 0.15)


def world_boss_gate_burst(r):
	o = stereo(1.8)
	o = mix(o, impact(r, 1.5, 1.4), 0, 0.9)
	w = whoosh(r, 0.7, 4000, 300, peak=0.08, color="white")
	o = mix(o, w, 0, 0.45)
	for _ in range(10):
		o = mix(o, ping(int(r.choice([62, 65, 69, 74, 77])), 0.9, 4, 0.8), r.uniform(0.02, 0.3), 0.15, p=r.uniform(-0.8, 0.8))
	return verb(o, r, 1.8, 0.25)


def world_travel(r):
	d = 1.3
	o = stereo(d + 0.4)
	fc = np.concatenate([S.glide(300, 5000, d * 0.6), S.glide(5000, 800, d - d * 0.6)])
	w = whoosh(r, d, 0, 0, peak=0.6, width=1.6, fc=fc)
	o = mix(o, S.pan(w, S.env_ramp(d, -0.8, 0.8)), 0, 0.8)
	o = mix(o, sparkle(r, 0.9, 14, 88, 104, 0.22), 0.4)
	return verb(o, r, 1.2, 0.2)


def world_gate_locked(r):
	o = mono(0.4)
	for k in range(2):
		o = mix(o, tone(196, 0.09, "square", cut=900, s=0.7, rel=0.03), 0.13 * k, 0.6)
	o = mix(o, thunk(r, 110, 0.2), 0, 0.3)
	return nz(o)


# ---------------- catalogue ----------------
# (key, family, area, purpose, replaces, fn, stereo, loop, notes)

R, B, W = "Race", "Boss", "World"
CAT = [
	("RaceVs", "sting", R, "VS banner sting (1.6 s banner)", "EnemyVs", race_vs, True, False, "whoosh into impact, metal shing, two power-chord stabs"),
	*[
		(f"RaceCount_{n}", "ui", R, f"countdown {n}", "new", (lambda m: lambda r: race_count(r, m))(m), False, False, "steps up a tone per count")
		for n, m in [(3, 74), (2, 76), (1, 78)]
	],
	("RaceGo", "sfx", R, "countdown GO", "new", race_go, True, False, "bright D-major stab with whoosh"),
	("RaceRunWind", "sfx", R, "speed layer loop, code pitches/volumes it by speed", "new", race_run_wind, True, True, "seamless 4.0 s loop; peak-normalised, set level in code"),
	*[
		(f"RaceStep_{i}", "sfx", R, "light footstep (local runner only)", "new", (lambda i: lambda r: race_step(r, i))(i), False, False, "round-robin; peak -3, play quiet (~0.2) in code")
		for i in range(1, 6)
	],
	("RacePowerSpeed", "sfx", R, "orange speed ring, x1.2 burst", "new", race_power_speed, True, False, "zip up plus warm E-major ping run"),
	("RacePowerStamina", "sfx", R, "blue stamina ring, refresh", "new", race_power_stamina, True, False, "soft bubbly rising arpeggio and air swell"),
	("RaceStaminaLow", "ui", R, "stamina-red warning (once per runner)", "new", race_stamina_low, False, False, "gentle two-note fall with tremolo"),
	("RaceTagIn", "sfx", R, "tag-in swoosh plus clap hit", "TagIn", race_tag_in, True, False, "synth clap = 3 noise bursts plus decay"),
	("RaceLeadGain", "ui", R, "you took the lead", "new", race_lead_gain, False, False, ""),
	("RaceLeadLose", "ui", R, "rival passed you", "EnemyPass", race_lead_lose, False, False, "muted; keep OptIn like the old cue"),
	("RaceTrackWon", "sting", R, "track won", "EnemyDefeated", race_track_won, True, False, "original 3-note pickup into D-major chord"),
	*[
		(f"RaceCashOut_{t}", "sfx", R, f"cash-out coin ladder, payout tier {t}", "new", (lambda t: lambda r: race_cash_out(r, t))(t), True, False, "tiers, not round-robin: more coins and higher pitch per tier")
		for t in range(1, 6)
	],
	("RaceCheckpointBonus", "sfx", R, "checkpoint bonus", "CheckpointBonus", race_checkpoint, True, False, ""),
	("RaceLose", "sting", R, "YOU LOST sting (light, not sad)", "LoseRibbon", race_lose, True, False, "cartoon G-E-C fall into a soft bwomp; LoseRow left unmapped (suggest no sound)"),
	("RaceExhausted", "sfx", R, "team exhausted", "Exhausted", race_exhausted, False, False, "deflating synth glide plus breathy noise (no voice)"),
	("RaceNewBest", "sting", R, "ghost NEW BEST", "new", race_new_best, True, False, "ethereal chorus pad and rising bells"),
	("RaceHandOff", "sfx", R, "relay hand-off", "new", race_hand_off, True, False, ""),
	("RaceDuelTick", "ui", R, "duel countdown tick", "DuelTick", race_duel_tick, False, False, ""),
	("RaceDuelInvite", "ui", R, "duel invite", "DuelInvite", race_duel_invite, True, False, ""),
	("RaceDuelWin", "sting", R, "duel won", "DuelWin", race_duel_win, True, False, ""),
	("RaceDuelLose", "sting", R, "duel lost", "DuelLose", race_duel_lose, True, False, ""),
	("BossRiseRumble", "sfx", B, "boss rises", "new", boss_rise_rumble, True, False, "3 s rumble, debris thickens"),
	("BossRoar", "sfx", B, "boss roar", "new", boss_roar, True, False, "synthesized growl (saws, AM noise, formant band); no voice"),
	("BossSlash", "sfx", B, "boss slash", "new", boss_slash, True, False, ""),
	("BossImpact", "sfx", B, "boss impact", "new", boss_impact, True, False, ""),
	("BossCharge", "sfx", B, "boss charge-up", "new", boss_charge, True, False, ""),
	("BossWheelClick", "ui", B, "move-wheel click", "new", boss_wheel_click, False, False, "single file; give it PitchJitter in code"),
	("BossEnraged", "sting", B, "boss enraged", "new", boss_enraged, True, False, "dissonant cluster plus growl swell"),
	("BossScream", "sfx", B, "Phase 2 scream, ~6 s build", "BossScream", boss_scream, True, False, "two growl layers rising 68->185 Hz, peak at 5.3 s; no voice"),
	*[
		(f"MageLightning_{i}", "sfx", B, "mage lightning strike", "new", (lambda i: lambda r: mage_lightning(r, i))(i), True, False, "round-robin")
		for i in range(1, 4)
	],
	("MageBarrage", "sfx", B, "mage barrage (8 bolts)", "new", mage_barrage, True, False, "bolts every 0.14 s; retime if the VFX differs"),
	("GolemSlam", "sfx", B, "golem slam", "new", golem_slam, True, False, ""),
	("GolemSweep", "sfx", B, "golem sweep", "new", golem_sweep, True, False, ""),
	("KingGates", "sfx", B, "King opens gates", "new", king_gates, True, False, "5 staggered shimmering openings"),
	("KingCharge", "sfx", B, "King 3 s charge", "new", king_charge, True, False, "rising pad, tremolo speeds up, sparkles thicken"),
	("KingEnuma", "sfx", B, "King 2 s beam", "new", king_enuma, True, False, "generic roaring beam; not modelled on any show sound"),
	("KingShields", "sfx", B, "King shields up", "new", king_shields, True, False, ""),
	("BossTelegraph", "ui", B, "dodge-bar warning tick", "new", boss_telegraph, False, False, ""),
	("BossNiceDodge", "ui", B, "Nice Dodge!", "new", boss_nice_dodge, True, False, ""),
	("BossHit", "sfx", B, "player hit thud", "new", boss_hit, False, False, ""),
	("BossVictory", "sting", B, "boss victory", "new", boss_victory, True, False, ""),
	("BossDefeat", "sting", B, "boss defeat", "new", boss_defeat, True, False, ""),
	("BossInvite", "ui", B, "boss event invite", "new", boss_invite, True, False, ""),
	("WorldRainLoop", "ambience", W, "rain weather layer", "new", world_rain, True, True, "seamless 8.0 s"),
	("WorldNightLoop", "ambience", W, "night weather layer (insects)", "new", world_night, True, True, "seamless 8.0 s; synthesized chirps"),
	("WorldGoldRushLoop", "ambience", W, "gold-rush weather layer", "new", world_gold_rush, True, True, "seamless 8.0 s"),
	("WorldAuroraLoop", "ambience", W, "aurora weather layer", "new", world_aurora, True, True, "seamless 8.0 s"),
	("WorldWeatherStart", "sting", W, "weather shift sting", "new", world_weather_start, True, False, ""),
	("WorldPortalHum", "ambience", W, "world portal hum (3D)", "new", world_portal_hum, False, True, "mono for 3D; seamless 4.0 s"),
	("WorldRaceGateHum", "ambience", W, "race start gate hum (3D)", "new", world_race_gate_hum, False, True, "mono for 3D; seamless 4.0 s"),
	("WorldBossGateCharge", "sfx", W, "boss gate charge", "new", world_boss_gate_charge, True, False, ""),
	("WorldBossGateBurst", "sfx", W, "boss gate burst", "new", world_boss_gate_burst, True, False, ""),
	("WorldTravel", "sfx", W, "world-travel whoosh", "new", world_travel, True, False, ""),
	("WorldGateLocked", "ui", W, "locked gate denied", "new", world_gate_locked, False, False, ""),
]

GROUPS = {}
for row in CAT:
	k = row[0]
	if "_" in k:
		GROUPS.setdefault(k.split("_")[0], []).append(k)


def trim_db(x, db=-55.0, fade_s=0.08):
	"""Cut the reverb tail where it falls below `db` re peak, with a short fade (S.render's trim is at -80 dB)."""
	m = np.max(np.abs(x), axis=1) if x.ndim == 2 else np.abs(x)
	env = signal.convolve(m, np.ones(441) / 441, mode="same")
	idx = np.nonzero(env > np.max(m) * 10 ** (db / 20))[0]
	end = min(len(x), (idx[-1] + 1) if len(idx) else len(x))
	x = x[:end].copy()
	k = min(S.n_of(fade_s), end // 4)
	ramp = np.linspace(1, 0, k, dtype=np.float32)
	x[end - k :] *= ramp[:, None] if x.ndim == 2 else ramp
	return x


def render_loop(x, key, family, out_root, stereo_):
	"""Like S.render but without trim/fade: S.render's 3 ms edge fades would put a dip at the loop seam."""
	with tempfile.TemporaryDirectory() as d:
		w = os.path.join(d, "x.wav")
		S.write_wav(w, x)
		ogg = S.master(w, os.path.join(out_root, f"{key}.ogg"), family, stereo=stereo_)
	info = S.measure(ogg)
	info.update({"key": key, "family": family, "file": os.path.relpath(ogg)})
	return info


def main():
	only = sys.argv[1:]
	man_path = os.path.join(HERE, "manifest.json")
	old = {}
	if only and os.path.exists(man_path):
		old = {e["key"]: e for e in json.load(open(man_path))}
	manifest = []
	for idx, (key, fam, area, purpose, repl, fn, stereo_, loop, notes) in enumerate(CAT):
		if only and not any(key.startswith(p) for p in only):
			if key in old:
				manifest.append(old[key])
			continue
		seed = 7300 + idx
		r = S.rng(seed)
		x = f32(fn(r))
		assert np.all(np.isfinite(x)), key
		x = S.norm_peak(x, 0.89)
		if not loop:
			x = trim_db(f32(S.hp(x, 25)))
		out_root = os.path.join(OUT, fam.capitalize())
		if loop:
			info = render_loop(x, key, fam, out_root, stereo_)
		else:
			info = S.render(x, key, fam, out_root, stereo=stereo_)
		grp = key.split("_")[0] if "_" in key else None
		manifest.append(
			{
				"key": key,
				"family": fam,
				"area": area,
				"purpose": purpose,
				"replaces": repl,
				"variants": GROUPS.get(grp, []) if grp else [],
				"seed": seed,
				"lufs": info["lufs"],
				"true_peak": info["true_peak"],
				"seconds": info["seconds"],
				"loop": loop,
				"file": info["file"],
				"notes": notes,
			}
		)
		print(f"{key:22s} {fam:8s} {info['seconds']:6.2f}s  I={info['lufs']}  TP={info['true_peak']}", flush=True)
	with open(man_path, "w") as f:
		json.dump(manifest, f, indent=1)
	print(f"{len(manifest)} entries -> {man_path}")


if __name__ == "__main__":
	main()
