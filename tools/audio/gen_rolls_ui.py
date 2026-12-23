"""Anime Run audio rehaul, Phase 1, lane `rolls_ui`: roll ladder, UI chrome, meta/economy proposal samples.

Run:  /home/dev/AnimeRun/audio-venv/bin/python -I gen_rolls_ui.py [Key ...]
Everything is synthesized from scratch with original melodies (design doc section 5). Seeded per key, re-runnable.
"""

import json
import os
import sys
import zlib

import numpy as np

sys.path.insert(0, "/home/dev/AnimeRun/agents/audio/tools/audio")
import synth as S  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
SR = S.SR
M = S.midi

# ---------------------------------------------------------------- helpers


def seed_of(key):
	return zlib.crc32(key.encode()) & 0x7FFFFFFF


def st(x, p=0.0):
	return x if x.ndim == 2 else S.pan(x, p)


def mix(*parts, dur=None):
	"""parts: (signal, at_seconds, gain, pan). Returns stereo."""
	n = max(S.n_of(at) + len(sig) for sig, at, *_ in parts)
	if dur:
		n = max(n, S.n_of(dur))
	out = np.zeros((n, 2), dtype=np.float32)
	for part in parts:
		sig, at, g = part[0], part[1], part[2]
		p = part[3] if len(part) > 3 else 0.0
		s = st(sig, p) * g
		i = S.n_of(at)
		out[i : i + len(s)] += s
	return out


def fit(x, dur, fout=0.06):
	"""Hard-cap length with a fade-out so the sting fits its hold."""
	n = S.n_of(dur)
	x = x[:n].copy()
	k = min(S.n_of(fout), len(x))
	ramp = np.linspace(1, 0, k, dtype=np.float32)
	x[-k:] *= ramp[:, None] if x.ndim == 2 else ramp
	return x


def gate(x, end, fout=0.03):
	"""Silence everything after `end` seconds (with a short fade) — used for the Legendary 'held breath'."""
	x = x.copy()
	i, k = S.n_of(end), S.n_of(fout)
	if i < len(x):
		seg = slice(max(0, i - k), i)
		ramp = np.linspace(1, 0, seg.stop - seg.start, dtype=np.float32)
		x[seg] *= ramp[:, None] if x.ndim == 2 else ramp
		x[i:] = 0
	return x


def env_ad(dur, a=0.002, decay=8.0):
	e = S.env_exp(dur, decay)
	na = max(1, S.n_of(a))
	e[:na] *= np.linspace(0, 1, na, dtype=np.float32)
	return e


def chime(f, dur=0.5, decay=7.0, bright=0.6):
	"""Clean glassy chime: sine + octave + soft inharmonic partial."""
	t = S.t_axis(dur)
	x = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t * 6) + bright * 0.18 * np.sin(2 * np.pi * 4.07 * f * t) * np.exp(-t * 14)
	return (x * env_ad(dur, 0.002, decay)).astype(np.float32)


def bellv(f, dur=0.8, decay=1.6, bright=1.0):
	x = S.bell(f, dur, decay=decay, bright=bright)
	na = S.n_of(0.0015)
	x[:na] *= np.linspace(0, 1, na)
	return x


def pluckv(f, dur, r, damp=0.995):
	return S.lp(S.pluck(f, dur, r, damp), 7000)


def supersaw(f, dur, r, voices=5, detune=0.012, cutoff=5000):
	x = np.zeros(S.n_of(dur), dtype=np.float32)
	for v in range(voices):
		d = 1 + detune * (v - (voices - 1) / 2) / ((voices - 1) / 2 or 1)
		x += S.saw(f * d, dur) * (1.0 if v == voices // 2 else 0.7)
	return S.lp(x / voices, cutoff)


def stab(fs, dur, r, cutoff=4500, a=0.004, decay=3.5, voices=5):
	x = sum(supersaw(f, dur, r, voices=voices, cutoff=cutoff) for f in fs) / len(fs)
	return (x * env_ad(dur, a, decay)).astype(np.float32)


def brass(f, dur, r, cutoff_peak=3200):
	"""Synth-brass note: saw pair with a filter blip."""
	x = 0.5 * (S.saw(f, dur) + S.saw(f * 1.006, dur))
	fc = 400 + cutoff_peak * np.exp(-S.t_axis(dur) * 6)
	y = S.sweep_filter(x, fc, q=1.2, kind="lp")
	return (y * S.env_adsr(dur, a=0.012, d=0.08, s=0.75, r=min(0.08, dur * 0.4))).astype(np.float32)


def pad(fs, dur, r, cutoff=2200, a=0.2, rel=0.3, detune=0.008):
	x = sum(supersaw(f, dur, r, voices=4, detune=detune, cutoff=cutoff) for f in fs) / len(fs)
	x = S.chorus(x, 0.004, 0.6)
	return (x * S.env_adsr(dur, a=a, d=0.1, s=0.85, r=rel)).astype(np.float32)


def sub_drop(dur=0.5, f0=140, f1=38):
	f = S.glide(f0, f1, dur, 0.6)
	return (S.sine(f, dur) * env_ad(dur, 0.001, 5.0)).astype(np.float32)


def impact(r, dur=0.7, f0=150, body=1.0):
	n = S.noise(0.25, r, "white")
	crack = S.hp(n, 1500) * env_ad(0.25, 0.0005, 30)
	thump = S.lp(S.noise(0.4, r, "brown"), 300) * env_ad(0.4, 0.001, 10)
	x = S.place(np.zeros(S.n_of(dur), np.float32), sub_drop(dur, f0, 36), 0)
	x = S.place(x, crack * 0.6, 0)
	x = S.place(x, thump * 0.8 * body, 0)
	return S.distort(x * 1.2, 1.6)


def riser(r, dur, f0=300, f1=3000, tone=True):
	t_env = S.env_ramp(dur, 0.0, 1.0, 2.0)
	nz = S.noise(dur, r, "white")
	sw = S.sweep_filter(nz, S.glide(f0, f1 * 2, dur, 1.2), q=2.0, kind="bp") * t_env
	x = sw * 0.9
	if tone:
		g = S.glide(f0 / 2, f1 / 2, dur, 1.5)
		x = x + 0.25 * S.lp(S.saw(g, dur), 4000) * t_env
	return x.astype(np.float32)


def sparkle(r, dur=0.8, density=22, lo=2400, hi=6400, decay=14):
	out = np.zeros((S.n_of(dur), 2), np.float32)
	k = int(density * dur)
	for _ in range(k):
		at = r.uniform(0, dur * 0.8)
		f = r.uniform(lo, hi)
		d = 0.18
		s = chime(f, d, decay=decay * r.uniform(0.8, 1.3), bright=0.2) * r.uniform(0.25, 1.0) * np.exp(-at * 2.5)
		out = S.place(out, S.pan(s, r.uniform(-0.8, 0.8)), at)
	return out[: S.n_of(dur)]


def shatter(r, dur=0.9):
	out = np.zeros((S.n_of(dur), 2), np.float32)
	burst = S.hp(S.noise(0.5, r, "white"), 3500) * env_ad(0.5, 0.0005, 9)
	out = S.place(out, S.pan(burst * 0.7, -0.3), 0)
	out = S.place(out, S.pan(S.hp(S.noise(0.5, r), 3000) * env_ad(0.5, 0.0005, 11) * 0.6, 0.3), 0.004)
	for _ in range(46):
		at = abs(r.normal(0, 0.12))
		f = r.uniform(2500, 9000)
		s = S.bell(f, 0.25, decay=r.uniform(8, 18), bright=1.4) * r.uniform(0.15, 0.6)
		out = S.place(out, S.pan(s, r.uniform(-0.9, 0.9)), min(at, dur - 0.3))
	return out[: S.n_of(dur)]


def whoosh(r, dur=0.25, f0=500, f1=3500, color="pink"):
	nz = S.noise(dur, r, color)
	e = np.sin(np.pi * np.linspace(0, 1, S.n_of(dur))) ** 1.5
	return (S.sweep_filter(nz, S.glide(f0, f1, dur), q=1.4, kind="bp") * e).astype(np.float32)


def blip(f, dur=0.06, kind="tri", decay=40.0, a=0.001):
	osc = {"tri": S.tri, "sine": S.sine, "square": S.square}[kind]
	return (osc(f, dur) * env_ad(dur, a, decay)).astype(np.float32)


def click(r, dur=0.012, fc=3500, decay=320.0):
	return (S.bp(S.noise(dur, r), fc * 0.6, fc * 1.6) * env_ad(dur, 0.0003, decay)).astype(np.float32)


def verb(x, r, size=1.2, mix_=0.22, damp=6500):
	return S.reverb(st(x), r, size=size, mix=mix_, damp=damp)


def arp(notes, step, maker, start=0.0, gain=1.0, pans=None):
	parts = []
	for i, n in enumerate(notes):
		p = pans[i] if pans else (i - (len(notes) - 1) / 2) * 0.25
		parts.append((maker(M(n)), start + i * step, gain, p))
	return parts


# ---------------------------------------------------------------- registry

REG = []  # (key, family, area, purpose, replaces, notes, builder)


def sound(key, family, area, purpose, replaces, notes=""):
	def deco(fn):
		REG.append((key, family, area, purpose, replaces, notes, fn))
		return fn

	return deco


# Brand key: A major. The Secret "audio logo" motif is reused (head only) by RollAnnounce and MetaAscension.
LOGO_MEL = [  # (midi, start_beat, len_beats) at 150 BPM, 2 bars of 4/4 — original melody
	(76, 0.0, 0.5), (81, 0.5, 0.5), (83, 1.0, 0.5), (85, 1.5, 1.0), (81, 2.5, 0.5), (78, 3.0, 1.0),
	(81, 4.0, 0.5), (83, 4.5, 0.5), (86, 5.0, 1.0), (88, 6.0, 1.0), (93, 7.0, 1.0),
]
LOGO_CHORDS = [((57, 64, 69, 73), 0.0, 2.0), ((54, 61, 66, 69), 2.0, 2.0), ((50, 57, 62, 66), 4.0, 2.0), ((52, 59, 64, 68), 6.0, 1.0), ((57, 64, 69, 73), 7.0, 1.0)]
BEAT = 60 / 150

# ---------------------------------------------------------------- A) roll ladder


def tick_variant(i):
	def build(r):
		f = [2600, 2900, 2450, 3200][i]
		body = blip(f, 0.025, "tri", decay=120) * 0.7 + blip(f * 1.5, 0.025, "sine", decay=180) * 0.25
		return mix((click(r, 0.01, 5000, 500), 0, 0.5), (body, 0.0005, 1.0))

	return build


for _i in range(4):
	sound(
		f"RollTick_{_i + 1}", "ui", "Roll", "Spin reel tick; code raises pitch per reel step", "RollTick",
		"Round-robin set; ~25 ms. Pitch up ~+1 semitone per slot (PlaybackSpeed 1.0 -> 1.6 across the 16-slot reel).",
	)(tick_variant(_i))


@sound("RollCommon", "sfx", "Roll", "Land: Common", "RollLand1", "Soft pop. Fits 0.36 s (hold at fastest roll speed).")
def roll_common(r):
	pop = S.sine(S.glide(380, 900, 0.07, 0.5), 0.07) * env_ad(0.07, 0.001, 45)
	tone = chime(M(81), 0.3, decay=16, bright=0.2) * 0.35
	return fit(verb(mix((pop, 0, 0.9), (tone, 0.01, 1.0)), r, 0.6, 0.12), 0.36)


@sound("RollUncommon", "sfx", "Roll", "Land: Uncommon", "RollLand1", "Two-note rising chime (E5->A5). Old game shared RollLand1 with Common.")
def roll_uncommon(r):
	return fit(verb(mix(*arp([76, 81], 0.09, lambda f: chime(f, 0.35, 11), gain=0.8)), r, 0.7, 0.16), 0.36)


@sound("RollRare", "sfx", "Roll", "Land: Rare", "RollLand2", "Bell + 3-note arpeggio (A5 C#6 E6) + sparkle. Fits 0.43 s scaled hold, rings to 0.6 s.")
def roll_rare(r):
	parts = [(bellv(M(81), 0.6, 4.0, 0.8), 0, 0.55)] + arp([81, 85, 88], 0.06, lambda f: chime(f, 0.35, 10), start=0.04, gain=0.55)
	parts.append((sparkle(r, 0.45, 26, 3500, 7000), 0.12, 0.35))
	return fit(verb(mix(*parts), r, 0.9, 0.2), 0.6, 0.12)


@sound("RollEpic", "sting", "Roll", "Land: Epic", "RollLand3", "Short riser -> detuned purple pad swell -> impact + 4-note major arp (A C# E A). Impact at 0.22 s. Fits 0.75 s.")
def roll_epic(r):
	parts = [
		(riser(r, 0.22, 600, 4000), 0, 0.5),
		(pad([M(57), M(64), M(68.3), M(73)], 0.55, r, cutoff=1800, a=0.06, rel=0.25, detune=0.02), 0.05, 0.55),
		(impact(r, 0.45, 160, 0.6), 0.22, 0.6),
	]
	parts += arp([81, 85, 88, 93], 0.05, lambda f: chime(f, 0.35, 9), start=0.22, gain=0.55)
	return fit(verb(mix(*parts), r, 1.1, 0.22), 0.75, 0.15)


def legendary_build(r):
	"""Shared first 0.8 s of Legendary / Mythic: gold bell tell (t=0), riser, then 400 ms of full silence."""
	bells = mix((bellv(M(81), 0.45, 2.5, 1.2), 0, 0.7), (bellv(M(88), 0.45, 3.0, 1.0), 0.0, 0.4, 0.2), (bellv(M(69), 0.45, 2.0, 0.6), 0, 0.35, -0.2))
	rise = st(riser(r, 0.3, 500, 5000)) * 0.6
	x = mix((bells, 0, 1.0), (rise, 0.1, 1.0), dur=0.8)
	return gate(verb(x, r, 0.6, 0.15), 0.4, 0.04)[: S.n_of(0.8)]


def fanfare(r, root, start, big=1.0):
	"""Original 3-hit fanfare: stab, stab, held chord + brass line, in key `root` (midi)."""
	chord = [root - 12, root - 5, root, root + 4, root + 7]
	parts = [
		(stab([M(n) for n in chord], 0.12, r, 5000, decay=12), start, 0.5 * big),
		(stab([M(n) for n in chord], 0.12, r, 5000, decay=12), start + 0.12, 0.45 * big),
		(pad([M(n) for n in chord], 0.6, r, cutoff=4500, a=0.01, rel=0.35, detune=0.012), start + 0.24, 0.55 * big),
		(brass(M(root + 12), 0.12, r), start, 0.3 * big),
		(brass(M(root + 16), 0.12, r), start + 0.12, 0.3 * big),
		(brass(M(root + 19), 0.55, r), start + 0.24, 0.35 * big),
	]
	return parts


@sound(
	"RollLegendary", "sting", "Roll", "Land: Legendary", "RollLand4",
	"Gold bell tell at 0 s, riser, 0.4-0.8 s full silence, impact frame + fanfare at 0.8 s, sparkle tail to 1.5 s. Impact lands inside the 1.07 s scaled hold.",
)
def roll_legendary(r):
	build = legendary_build(r)
	parts = [(impact(r, 0.6, 170, 1.0), 0.0, 0.75)] + fanfare(r, 81, 0.0)
	parts.append((sparkle(r, 0.65, 30, 3000, 7500), 0.05, 0.45))
	post = verb(mix(*parts), r, 1.4, 0.2)  # reverb only after the silence, so 0.4-0.8 s stays truly silent
	return fit(mix((build, 0, 1.0), (post, 0.8, 1.0)), 1.5, 0.25)


@sound(
	"RollMythic", "sting", "Roll", "Land: Mythic", "RollLand5",
	"Legendary build + fanfare in A, then at 1.05 s a glass-shatter 'promotion' and a key change up a minor third (C). Mythic tell = shatter at 1.05 s, "
	"just past the 1 s target by design (it is a Legendary fake-down). Tail to 2.5 s.",
)
def roll_mythic(r):
	build = legendary_build(r)
	parts = [(impact(r, 0.5, 170, 0.8), 0.8, 0.6)]
	parts += [(stab([M(n) for n in (69, 76, 81, 85)], 0.12, r, 5000, decay=12), 0.8, 0.45), (brass(M(93), 0.2, r), 0.8, 0.25)]
	parts.append((riser(r, 0.2, 1500, 7000, tone=False), 0.85, 0.35))
	parts.append((shatter(r, 0.9), 1.05, 0.8))
	parts.append((impact(r, 0.7, 120, 1.3), 1.05, 0.85))
	parts += fanfare(r, 84, 1.1, big=1.15)
	parts += arp([96, 100, 103, 108], 0.06, lambda f: chime(f, 0.5, 6), start=1.45, gain=0.4)
	parts.append((sparkle(r, 1.0, 34, 3500, 9000), 1.2, 0.5))
	post = verb(mix(*[(sig, at - 0.8, *rest) for sig, at, *rest in parts]), r, 1.8, 0.24)
	return fit(mix((build, 0, 1.0), (post, 0.8, 1.0)), 2.5, 0.4)


def logo(r, minor=False, octave=0, bpm_beat=BEAT):
	parts = []
	shift = 12 * octave

	def fix(n):
		if not minor:
			return n
		pc = n % 12
		return n - 1 if pc in (1, 6, 8) else n  # C# -> C, F# -> F, G# -> G : A natural minor

	for notes, b0, bl in LOGO_CHORDS:
		chord = [M(fix(n) + shift) for n in notes]
		parts.append((pad(chord, bl * bpm_beat + 0.15, r, cutoff=2600 if not minor else 1500, a=0.01, rel=0.15, detune=0.012), b0 * bpm_beat, 0.32))
		parts.append((sub_drop(bl * bpm_beat, M(fix(notes[0]) + shift - 12) * 1.02, M(fix(notes[0]) + shift - 12)), b0 * bpm_beat, 0.45))
	for n, b0, bl in LOGO_MEL:
		f = M(fix(n) + shift)
		d = bl * bpm_beat
		lead = (supersaw(f, d + 0.05, r, voices=5, detune=0.009, cutoff=6000) * S.env_adsr(d + 0.05, 0.005, 0.06, 0.7, 0.05)) * 0.55
		lead = lead + bellv(f, d + 0.3, 3.0, 0.7)[: len(lead)] * 0.45
		parts.append((lead, b0 * bpm_beat, 0.5, 0.1))
		parts.append((bellv(f * 2, 0.4, 5.0, 0.5), b0 * bpm_beat + 0.003, 0.12, -0.3))
	# drums: kick on beats, clap on 2/4, open hat on 8ths of bar 2
	for b in range(8):
		parts.append((impact(r, 0.25, 130, 0.3), b * bpm_beat, 0.28))
		if b % 2 == 1:
			parts.append((S.bp(S.noise(0.15, r), 900, 4000) * env_ad(0.15, 0.001, 22), b * bpm_beat, 0.35))
	for e in range(8, 16):
		parts.append((S.hp(S.noise(0.06, r), 7000) * env_ad(0.06, 0.001, 50), e * bpm_beat / 2, 0.18, 0.4 if e % 2 else -0.4))
	return parts


@sound(
	"RollSecret", "sting", "Roll", "Land: Secret (audio logo)", "RollSecret",
	"Unique 2-bar signature sting (original melody, A major, 150 BPM): reverse-swell tell at 0 s, motif E-A-B-C# ... D-E-A. "
	"Bars end at 3.2 s, tail to 4.0 s. Duck music to 0 while playing.",
)
def roll_secret(r):
	pre = st(riser(r, 0.35, 800, 8000)) * 0.6
	tell = mix((bellv(M(93), 1.2, 1.5, 1.3), 0, 0.6), (bellv(M(100), 1.2, 1.8, 1.0), 0, 0.3, 0.3), (impact(r, 0.6, 180, 1.0), 0, 0.6))
	body = mix(*logo(r))
	x = mix((pre, 0, 1.0), (tell, 0.3, 1.0), (body, 0.35, 1.0), (sparkle(r, 1.2, 30, 3500, 9000), 3.0, 0.5))
	return fit(verb(x, r, 1.8, 0.2), 4.0, 0.5)


@sound(
	"RollEternal", "sting", "Roll", "Land: Eternal", "new",
	"Secret variant: same motif in A minor, an octave lower, with a sub drone, slow shimmer and cosmic reverb. Old game had no Eternal cue (Sidekick Eternal fell back to silent RollLand1).",
)
def roll_eternal(r):
	drone = pad([M(33), M(40), M(45)], 4.0, r, cutoff=700, a=0.4, rel=0.8, detune=0.004) * 0.9
	pre = st(riser(r, 0.45, 200, 3000)) * 0.5
	tell = mix((bellv(M(69), 1.8, 0.9, 1.4), 0, 0.7), (bellv(M(57), 1.8, 0.7, 1.0), 0, 0.4, -0.3), (impact(r, 0.9, 120, 1.4), 0, 0.8))
	body = mix(*logo(r, minor=True, octave=-1))
	shimmer = sparkle(r, 3.2, 14, 1800, 5000, decay=6)
	x = mix((drone, 0, 1.0), (pre, 0, 1.0), (tell, 0.35, 1.0), (body, 0.4, 1.0), (shimmer, 0.5, 0.35))
	return fit(verb(x, r, 3.0, 0.32, damp=4500), 4.0, 0.6)


@sound("RollAnnounce", "sting", "Roll", "Server-wide 'someone rolled big' chime", "new", "Logo head (E-A-B) on bells + shimmer, ~1 s. Plays for other players; quieter than the roller's sting.")
def roll_announce(r):
	parts = arp([76, 81, 83], 0.11, lambda f: bellv(f, 0.8, 3.0, 1.0), gain=0.6) + arp([88, 93, 95], 0.11, lambda f: chime(f, 0.5, 8), gain=0.25)
	parts.append((sparkle(r, 0.6, 20, 3000, 8000), 0.3, 0.3))
	return fit(verb(mix(*parts), r, 1.4, 0.28), 1.1, 0.25)


@sound("Turbo", "sfx", "Roll", "Every-10th-roll x30 luck charge", "Turbo", "Charged electric zap: FM glide up + crackle + snap. ~0.6 s.")
def turbo(r):
	d = 0.45
	g = S.glide(200, 1600, d, 1.3)
	t = S.t_axis(d)
	ph = 2 * np.pi * np.cumsum(g) / SR
	fmz = np.sin(ph + 3.0 * np.sin(ph * 2.01)) * S.env_ramp(d, 0.2, 1.0, 1.5)
	crack = np.zeros(S.n_of(d), np.float32)
	for _ in range(30):
		at = r.uniform(0, d - 0.02)
		crack = S.place(crack, S.hp(S.noise(0.008, r), 4000) * r.uniform(0.3, 1.0) * (at / d), at)
	snap = mix((S.hp(S.noise(0.15, r), 2500) * env_ad(0.15, 0.0005, 25), 0, 0.7), (chime(M(93), 0.3, 9), 0, 0.5), (chime(M(100), 0.3, 9), 0.0, 0.3, 0.3))
	x = mix((S.lp(fmz.astype(np.float32), 6000) * 0.5, 0, 1.0), (crack, 0, 0.6, 0.2), (snap, d, 1.0))
	return fit(verb(x, r, 0.8, 0.15), 0.75, 0.15)


@sound("StarterPick", "sfx", "Roll", "Starter character picked", "StarterPick", "Warm welcoming major arp + pluck bass, ~0.7 s.")
def starter_pick(r):
	parts = arp([69, 73, 76, 81], 0.07, lambda f: chime(f, 0.45, 7), gain=0.55) + [(pluckv(M(45), 0.5, r), 0, 0.5)]
	parts.append((sparkle(r, 0.4, 18, 3000, 7000), 0.25, 0.25))
	return fit(verb(mix(*parts), r, 1.0, 0.2), 0.8, 0.2)


@sound("AutoOn", "sfx", "Roll", "Auto-roll switched on", "AutoOn", "Two-blip power-up + short whir, ~0.3 s.")
def auto_on(r):
	whir = S.lp(S.saw(S.glide(180, 520, 0.22, 0.7), 0.22), 2500) * S.env_ramp(0.22, 0.6, 0.0)
	x = mix((blip(M(76), 0.07, "square", 30) * 0.3, 0, 1.0), (blip(M(83), 0.09, "square", 25) * 0.3, 0.07, 1.0), (whir, 0.02, 0.25))
	return fit(verb(x, r, 0.4, 0.1), 0.35, 0.06)


# ---------------------------------------------------------------- B) UI chrome


def press_variant(i):
	def build(r):
		f = [1900, 2150, 1750][i]
		x = mix((click(r, 0.012, 3000, 400), 0, 0.5), (blip(f, 0.03, "sine", 140), 0, 0.35))
		return S.lp(x, 6000)

	return build


for _i in range(3):
	sound(
		f"UiPress_{_i + 1}", "ui", "Ui", "Generic button press (very soft tick)", "new",
		"Replaces the engine button tick (volume_slider.ogg). Skip when the press already fires its own cue.",
	)(press_variant(_i))


@sound("UiPanelOpen", "ui", "Ui", "Panel / menu opens", "PanelOpen", "Upward airy swoosh + soft pluck, ~0.18 s.")
def panel_open(r):
	return mix((whoosh(r, 0.16, 600, 3200), 0, 0.5), (chime(M(84), 0.16, 22), 0.07, 0.35))


@sound("UiPanelClose", "ui", "Ui", "Panel / menu closes", "PanelClose", "Mirror of PanelOpen: downward swoosh + lower pluck, ~0.15 s.")
def panel_close(r):
	return mix((whoosh(r, 0.14, 3000, 600), 0, 0.5), (chime(M(77), 0.12, 26), 0.05, 0.3))


@sound("UiTab", "ui", "Ui", "Tab switch", "TabSwitch", "Tiny two-tone tick, ~60 ms.")
def ui_tab(r):
	return mix((blip(M(88), 0.03, "tri", 90), 0, 0.5), (blip(M(93), 0.04, "tri", 90), 0.025, 0.5), (click(r, 0.008, 4000), 0, 0.2))


@sound("UiToggleOn", "ui", "Ui", "Toggle switched on", "Toggle", "Rising two blips. Old game used one Toggle cue for both directions.")
def toggle_on(r):
	return mix((blip(M(79), 0.05, "tri", 60), 0, 0.5), (blip(M(86), 0.07, "tri", 45), 0.045, 0.55))


@sound("UiToggleOff", "ui", "Ui", "Toggle switched off", "Toggle", "Falling two blips, slightly duller.")
def toggle_off(r):
	return S.lp(mix((blip(M(84), 0.05, "tri", 60), 0, 0.5), (blip(M(77), 0.07, "tri", 45), 0.045, 0.5)), 4000)


@sound("UiEquip", "ui", "Ui", "Character equipped into team", "Equip", "Snap/clack + bright 2-note chime, ~0.25 s.")
def ui_equip(r):
	clack = S.bp(S.noise(0.04, r), 1200, 5000) * env_ad(0.04, 0.0003, 120)
	return verb(mix((clack, 0, 0.6), (chime(M(81), 0.25, 14), 0.015, 0.4), (chime(M(88), 0.25, 14), 0.06, 0.4)), r, 0.5, 0.12)


@sound("UiDenied", "ui", "Ui", "Action not allowed", "Denied", "Two soft low notes falling (E4 -> C4), rounded triangle tone; no buzzer. ~0.25 s.")
def ui_denied(r):
	n1 = S.lp(S.tri(M(64), 0.11), 1800) * S.env_adsr(0.11, 0.004, 0.03, 0.7, 0.04)
	n2 = S.lp(S.tri(M(60), 0.16), 1500) * S.env_adsr(0.16, 0.004, 0.04, 0.6, 0.08)
	return mix((n1, 0, 0.6), (n2, 0.1, 0.6))


@sound("UiToastLow", "ui", "Ui", "Toast: low importance", "ToastLow", "Single soft chime. Old ToastLow was silent: keep at volume ~0.3 or leave unwired.")
def toast_low(r):
	return verb(chime(M(84), 0.3, 14, 0.2), r, 0.5, 0.12)


@sound("UiToastMid", "ui", "Ui", "Toast: medium importance", "ToastMid", "Two-note chime.")
def toast_mid(r):
	return verb(mix(*arp([81, 88], 0.07, lambda f: chime(f, 0.35, 11))), r, 0.6, 0.15)


@sound("UiToastHigh", "ui", "Ui", "Toast: high importance", "ToastHigh", "Three-note bright chime + little thump.")
def toast_high(r):
	parts = arp([81, 85, 93], 0.06, lambda f: chime(f, 0.4, 9)) + [(sub_drop(0.15, 160, 70), 0, 0.4)]
	return verb(mix(*parts), r, 0.7, 0.16)


@sound("UiBadgeNew", "ui", "Ui", "New-item badge appears", "BadgeNew", "Sparkly ping, ~0.3 s.")
def badge_new(r):
	return verb(mix((chime(M(96), 0.3, 12), 0, 0.5), (sparkle(r, 0.25, 30, 5000, 9000), 0.01, 0.35)), r, 0.5, 0.15)


# ---------------------------------------------------------------- C) meta / economy


@sound("MetaUpgrade", "sfx", "Meta", "Upgrade bought", "UpgradeBought", "Rising 3-note pluck arp + chime cap, ~0.4 s.")
def meta_upgrade(r):
	parts = arp([69, 76, 81], 0.05, lambda f: pluckv(f, 0.3, r), gain=0.5) + [(chime(M(88), 0.3, 10), 0.15, 0.4)]
	return fit(verb(mix(*parts), r, 0.6, 0.15), 0.5, 0.1)


def coin_variant(i):
	def build(r):
		f = [2093.0, 2217.5, 1975.5, 2349.3][i]  # metallic ping; deliberately NOT the classic two-tone coin interval
		ping = S.bell(f, 0.25, decay=7, bright=1.3)
		ping2 = S.bell(f * 1.335, 0.2, decay=9, bright=1.0)
		jingle = sum(S.bell(r.uniform(3500, 6500), 0.08, decay=30, bright=0.8) * r.uniform(0.1, 0.25) for _ in range(3))
		return verb(mix((ping, 0, 0.55), (ping2, 0.035 + 0.005 * i, 0.35, 0.2), (jingle, 0.01, 0.5, -0.2), (click(r, 0.006, 5000), 0, 0.3)), r, 0.4, 0.1)

	return build


for _i in range(4):
	sound(f"MetaCoin_{_i + 1}", "sfx", "Meta", "Coins / cash gained", "MoneyBig", "Round-robin metallic coin ping with small jingle. Pitch-jitter +-3%.")(coin_variant(_i))


@sound("MetaMarketBuy", "sfx", "Meta", "In-game market purchase (soft currency)", "MarketBought", "Coin cluster + register-ish 'ka-ching' chime, ~0.5 s.")
def market_buy(r):
	parts = [(coin_variant(k)(r), 0.03 * k, 0.4, (k - 1.5) * 0.3) for k in range(4)]
	parts += [(chime(M(88), 0.4, 8), 0.12, 0.5), (chime(M(93), 0.4, 8), 0.16, 0.4)]
	return fit(mix(*parts), 0.65, 0.12)


@sound("MetaShopBuy", "sting", "Meta", "Robux shop purchase", "ShopBought", "Bigger than MarketBuy: coin shower + bright chord stab + sparkle, ~1.0 s.")
def shop_buy(r):
	parts = [(coin_variant(k % 4)(r), r.uniform(0, 0.35), 0.3, r.uniform(-0.7, 0.7)) for k in range(10)]
	parts += [(stab([M(n) for n in (69, 76, 81, 85, 88)], 0.6, r, 6000, decay=4), 0.05, 0.4), (sub_drop(0.3, 150, 50), 0.05, 0.4)]
	parts += arp([88, 93, 97, 100], 0.05, lambda f: chime(f, 0.4, 8), start=0.08, gain=0.35)
	parts.append((sparkle(r, 0.7, 30), 0.15, 0.4))
	return fit(verb(mix(*parts), r, 1.2, 0.2), 1.1, 0.25)


@sound("MetaDailyClaim", "sfx", "Meta", "Daily reward claimed", "DailyClaim", "Gift-box pop + happy 5-note arp, ~0.8 s.")
def daily_claim(r):
	pop = S.sine(S.glide(300, 1200, 0.06, 0.5), 0.06) * env_ad(0.06, 0.001, 40)
	parts = [(pop, 0, 0.6)] + arp([76, 81, 85, 88, 93], 0.06, lambda f: chime(f, 0.45, 8), start=0.04, gain=0.45)
	parts.append((sparkle(r, 0.5, 22), 0.25, 0.3))
	return fit(verb(mix(*parts), r, 1.0, 0.2), 0.9, 0.2)


@sound("MetaQuestClaim", "sfx", "Meta", "Quest reward claimed", "QuestClaim", "Check 'tick' + 2-note confirm chime, ~0.5 s.")
def quest_claim(r):
	parts = [(click(r, 0.015, 3000, 250), 0, 0.5), (chime(M(81), 0.4, 9), 0.02, 0.45), (chime(M(86), 0.45, 8), 0.1, 0.5)]
	return fit(verb(mix(*parts), r, 0.7, 0.15), 0.6, 0.12)


@sound("MetaRebirth", "sting", "Meta", "Rebirth", "Rebirth", "1.2 s riser then burst (impact + bright A-major chord + sparkle), ~2.1 s total.")
def rebirth(r):
	parts = [(riser(r, 1.2, 250, 5000), 0, 0.6), (pad([M(57), M(64), M(69)], 1.2, r, cutoff=1500, a=0.9, rel=0.05), 0, 0.3)]
	parts += [(impact(r, 0.7, 180, 1.2), 1.2, 0.8), (stab([M(n) for n in (57, 64, 69, 73, 76, 81)], 0.8, r, 6000, decay=3.0), 1.2, 0.5)]
	parts += arp([81, 85, 88, 93, 97], 0.04, lambda f: chime(f, 0.5, 6), start=1.22, gain=0.35)
	parts.append((sparkle(r, 0.8, 30), 1.25, 0.45))
	return fit(verb(mix(*parts), r, 1.6, 0.22), 2.2, 0.35)


@sound(
	"MetaAscension", "sting", "Meta", "Ascension", "new",
	"Grand ~3 s sting, bigger than Rebirth: deep riser + slow synth-choir-like pad (detuned saws, no voice), impact, logo head as brass, "
	"key change A -> C, bells. Old game reused Rebirth.",
)
def ascension(r):
	parts = [(riser(r, 1.3, 120, 4000), 0, 0.55), (pad([M(45), M(52), M(57), M(61)], 1.4, r, cutoff=1200, a=1.0, rel=0.1, detune=0.015), 0, 0.4)]
	parts += [(impact(r, 0.9, 140, 1.6), 1.3, 0.9), (shatter(r, 0.8), 1.3, 0.35)]
	# logo head (E A B) in brass over A, then lift to C major
	for k, (n, b) in enumerate([(76, 0.0), (81, 0.5), (83, 1.0)]):
		parts.append((brass(M(n), 0.22, r), 1.3 + b * BEAT, 0.4))
	parts.append((pad([M(n) for n in (48, 55, 60, 64, 67, 72)], 1.5, r, cutoff=4000, a=0.02, rel=0.6, detune=0.012), 1.3 + 1.5 * BEAT, 0.55))
	parts.append((brass(M(84), 1.0, r), 1.3 + 1.5 * BEAT, 0.4))
	parts += [(bellv(M(n), 1.3, 1.6, 1.0), 1.3 + 1.5 * BEAT + 0.05 * k, 0.3, (k - 1) * 0.4) for k, n in enumerate((84, 88, 91))]
	parts.append((sparkle(r, 1.2, 26, 3000, 9000), 1.9, 0.45))
	return fit(verb(mix(*parts), r, 2.4, 0.26), 3.2, 0.5)


@sound("MetaStarUp", "sfx", "Meta", "Character star-up", "new", "Ascending twinkle (4 quick high chimes) + soft whoosh, ~0.55 s.")
def star_up(r):
	parts = arp([88, 92, 95, 100], 0.055, lambda f: chime(f, 0.35, 10), gain=0.45) + [(whoosh(r, 0.3, 800, 6000, "white"), 0, 0.25)]
	return fit(verb(mix(*parts), r, 0.8, 0.2), 0.7, 0.15)


@sound("MetaBadge", "sfx", "Meta", "Badge / achievement earned", "new", "Medal 'ding': bright bell + fifth + shimmer, ~0.7 s.")
def meta_badge(r):
	parts = [(bellv(M(88), 0.9, 2.2, 1.2), 0, 0.55), (bellv(M(95), 0.9, 2.6, 0.9), 0.04, 0.3, 0.3), (sparkle(r, 0.5, 20), 0.05, 0.3)]
	return fit(verb(mix(*parts), r, 1.0, 0.2), 0.85, 0.2)


@sound("MetaSquadJoin", "sfx", "Meta", "Player joined squad", "new", "Friendly 3-note pluck 'hey there' figure (A C# E with a bounce), ~0.4 s.")
def squad_join(r):
	parts = arp([69, 73, 76], 0.07, lambda f: pluckv(f, 0.3, r), gain=0.5) + [(chime(M(81), 0.3, 12), 0.2, 0.3)]
	return fit(verb(mix(*parts), r, 0.6, 0.15), 0.5, 0.1)


# ---------------------------------------------------------------- main

# Suggested in-game Volume (files are normalized per family, so the rarity ladder escalates through these, not the files).
# Ladder target loudest-100ms: Common ~-20, Uncommon ~-18, Rare ~-15, Epic ~-13, Legendary/Mythic ~-10, Secret/Eternal ~-7 dBFS.
SUGGESTED_VOLUME = {
	"RollTick": 0.35, "RollCommon": 0.35, "RollUncommon": 0.45, "RollRare": 0.6, "RollEpic": 0.85, "RollLegendary": 1.0,
	"RollMythic": 1.0, "RollSecret": 1.0, "RollEternal": 1.0, "RollAnnounce": 0.5, "Turbo": 0.7, "StarterPick": 0.8, "AutoOn": 0.45,
	"UiPress": 0.3, "UiPanelOpen": 0.5, "UiPanelClose": 0.45, "UiTab": 0.45, "UiToggleOn": 0.5, "UiToggleOff": 0.5, "UiEquip": 0.6,
	"UiDenied": 0.4, "UiToastLow": 0.3, "UiToastMid": 0.45, "UiToastHigh": 0.6, "UiBadgeNew": 0.45,
	"MetaUpgrade": 0.6, "MetaCoin": 0.5, "MetaMarketBuy": 0.65, "MetaShopBuy": 0.9, "MetaDailyClaim": 0.75, "MetaQuestClaim": 0.65,
	"MetaRebirth": 1.0, "MetaAscension": 1.0, "MetaStarUp": 0.7, "MetaBadge": 0.7, "MetaSquadJoin": 0.6,
}

VARIANT_GROUPS = {"RollTick": [f"RollTick_{i}" for i in range(1, 5)], "UiPress": [f"UiPress_{i}" for i in range(1, 4)], "MetaCoin": [f"MetaCoin_{i}" for i in range(1, 5)]}


def rms_max_db(path, win=0.1):
	"""Loudest 100 ms RMS (dBFS, mono fold). EBU integrated LUFS reads -70 for files under 0.4 s, so use this to balance short cues."""
	import subprocess

	raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True).stdout
	x = np.frombuffer(raw, np.float32)
	n = S.n_of(win)
	if len(x) < n:
		x = np.pad(x, (0, n - len(x)))
	c = np.cumsum(np.concatenate([[0.0], x.astype(np.float64) ** 2]))
	r = np.sqrt(np.max((c[n:] - c[:-n]) / n))
	return round(float(20 * np.log10(r + 1e-9)), 1)


def main(only=None):
	man_path = os.path.join(HERE, "manifest.json")
	existing = {}
	if only and os.path.exists(man_path):
		existing = {e["key"]: e for e in json.load(open(man_path))}
	ledger = []
	for key, family, area, purpose, replaces, notes, fn in REG:
		if only and key not in only:
			if key in existing:
				ledger.append(existing[key])
			continue
		seed = seed_of(key)
		x = fn(S.rng(seed))
		x = S.norm_peak(x, 0.95)
		info = S.render(x, key, family, os.path.join(OUT, family.capitalize()))
		base = key.split("_")[0]
		entry = {
			"key": key, "family": family, "area": area, "purpose": purpose, "replaces": replaces,
			"variants": VARIANT_GROUPS.get(base, []) if "_" in key else [], "seed": seed,
			"lufs": info.get("lufs"), "true_peak": info.get("true_peak"), "seconds": info.get("seconds"),
			"suggested_volume": SUGGESTED_VOLUME.get(base),
			"rms100_max_db": rms_max_db(os.path.join(OUT, family.capitalize(), key + ".ogg")),
			"file": os.path.relpath(os.path.join(OUT, family.capitalize(), key + ".ogg"), HERE), "notes": notes,
		}
		ledger.append(entry)
		print(f"{key:16s} {family:6s} {entry['seconds']!s:>6} s  LUFS {entry['lufs']!s:>6}  TP {entry['true_peak']!s:>6}  RMS100 {entry['rms100_max_db']}")
	with open(man_path, "w") as f:
		json.dump(ledger, f, indent=1)


if __name__ == "__main__":
	main(set(sys.argv[1:]) or None)
