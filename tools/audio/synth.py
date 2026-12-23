"""Shared in-house synthesis kit for Anime Run audio (docs/AUDIO_SPEC.md).

Every generator imports this module. All randomness goes through rng(seed) so a render is reproducible;
the ledger records script + seed as provenance. Output is float32 numpy arrays at SR, mono (N,) or stereo (N, 2).
No samples from any show or library are used: everything here is oscillators, noise and filters.
"""

import json
import math
import os
import subprocess
import tempfile

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100


def rng(seed):
	return np.random.default_rng(seed)


def t_axis(dur):
	return np.arange(int(round(dur * SR))) / SR


def n_of(dur):
	return int(round(dur * SR))


# ---------- oscillators ----------


def _phase(freq, dur):
	"""freq may be a scalar or an array (per-sample Hz) for glides."""
	n = n_of(dur)
	f = np.broadcast_to(np.asarray(freq, dtype=np.float64), (n,)) if np.ndim(freq) == 0 else np.asarray(freq)[:n]
	return 2 * np.pi * np.cumsum(f) / SR


def sine(freq, dur, phase=0.0):
	return np.sin(_phase(freq, dur) + phase).astype(np.float32)


def saw(freq, dur, harmonics=None):
	"""Band-limited-ish saw via PolyBLEP."""
	n = n_of(dur)
	f = np.full(n, float(freq)) if np.ndim(freq) == 0 else np.asarray(freq, dtype=np.float64)[:n]
	dt = f / SR
	ph = np.cumsum(dt) % 1.0
	out = 2 * ph - 1
	# PolyBLEP correction
	m1 = ph < dt
	x = ph[m1] / dt[m1]
	out[m1] -= x + x - x * x - 1
	m2 = ph > 1 - dt
	x = (ph[m2] - 1) / dt[m2]
	out[m2] -= x * x + x + x + 1
	return out.astype(np.float32)


def square(freq, dur, duty=0.5):
	a = saw(freq, dur)
	n = len(a)
	f = np.full(n, float(freq)) if np.ndim(freq) == 0 else np.asarray(freq, dtype=np.float64)[:n]
	ph = (np.cumsum(f / SR) + duty) % 1.0
	b = (2 * ph - 1).astype(np.float32)
	return (a - b) * 0.5


def tri(freq, dur):
	s = square(freq, dur)
	out = np.cumsum(s) * (4 * (freq if np.ndim(freq) == 0 else np.mean(freq)) / SR)
	out -= np.mean(out)
	m = np.max(np.abs(out)) or 1
	return (out / m).astype(np.float32)


def fm(carrier, mod_ratio, index, dur, index_env=None):
	t = t_axis(dur)
	mod = np.sin(2 * np.pi * carrier * mod_ratio * t)
	idx = index if index_env is None else index * index_env[: len(t)]
	return np.sin(2 * np.pi * carrier * t + idx * mod).astype(np.float32)


def noise(dur, r, color="white"):
	n = n_of(dur)
	w = r.standard_normal(n).astype(np.float32)
	if color == "pink":
		b, a = [0.049922035, -0.095993537, 0.050612699, -0.004408786], [1, -2.494956002, 2.017265875, -0.522189400]
		w = signal.lfilter(b, a, w).astype(np.float32)
	elif color == "brown":
		w = np.cumsum(w)
		w = signal.lfilter([1, -1], [1, -0.995], w).astype(np.float32)
	m = np.max(np.abs(w)) or 1
	return w / m


def bell(freq, dur, decay=1.2, bright=1.0):
	"""Additive inharmonic bell / glock."""
	t = t_axis(dur)
	partials = [(1.0, 1.0), (2.0, 0.6 * bright), (2.76, 0.35 * bright), (5.4, 0.2 * bright), (8.93, 0.08 * bright)]
	out = np.zeros_like(t)
	for ratio, amp in partials:
		out += amp * np.sin(2 * np.pi * freq * ratio * t) * np.exp(-t * (decay * (1 + ratio * 0.6)))
	return norm_peak(out.astype(np.float32), 1.0)


def pluck(freq, dur, r, damp=0.996):
	"""Karplus-Strong pluck."""
	n = n_of(dur)
	period = max(2, int(SR / freq))
	buf = r.uniform(-1, 1, period)
	out = np.zeros(n, dtype=np.float32)
	for i in range(n):
		out[i] = buf[i % period]
		buf[i % period] = damp * 0.5 * (buf[i % period] + buf[(i + 1) % period])
	return norm_peak(out, 1.0)


# ---------- envelopes ----------


def env_exp(dur, decay):
	return np.exp(-t_axis(dur) * decay).astype(np.float32)


def env_adsr(dur, a=0.005, d=0.05, s=0.6, r=0.1):
	n = n_of(dur)
	na, nd, nr = n_of(a), n_of(d), n_of(r)
	ns = max(0, n - na - nd - nr)
	e = np.concatenate(
		[np.linspace(0, 1, na, endpoint=False), np.linspace(1, s, nd, endpoint=False), np.full(ns, s), np.linspace(s, 0, nr)]
	)
	return pad_to(e.astype(np.float32), n)


def env_ramp(dur, start, end, curve=1.0):
	x = np.linspace(0, 1, n_of(dur)) ** curve
	return (start + (end - start) * x).astype(np.float32)


def glide(f0, f1, dur, curve=1.0):
	"""Exponential pitch glide f0->f1 (per-sample Hz)."""
	x = np.linspace(0, 1, n_of(dur)) ** curve
	return f0 * (f1 / f0) ** x


# ---------- filters ----------


def lp(x, fc, order=2):
	sos = signal.butter(order, min(fc, SR * 0.45), "low", fs=SR, output="sos")
	return signal.sosfilt(sos, x, axis=0).astype(np.float32)


def hp(x, fc, order=2):
	sos = signal.butter(order, max(fc, 10), "high", fs=SR, output="sos")
	return signal.sosfilt(sos, x, axis=0).astype(np.float32)


def bp(x, lo, hi, order=2):
	sos = signal.butter(order, [max(lo, 10), min(hi, SR * 0.45)], "band", fs=SR, output="sos")
	return signal.sosfilt(sos, x, axis=0).astype(np.float32)


def sweep_filter(x, f_curve, q=0.9, kind="bp", block=256):
	"""Time-varying state-variable filter. f_curve: per-sample cutoff Hz (len >= len(x))."""
	out = np.zeros_like(x)
	low = band = 0.0
	damp = 1.0 / q
	for i in range(0, len(x), block):
		fc = float(f_curve[min(i, len(f_curve) - 1)])
		f = 2 * math.sin(math.pi * min(fc, SR * 0.2) / SR)
		seg = x[i : i + block]
		o = np.empty_like(seg)
		for j, s in enumerate(seg):
			low += f * band
			high = s - low - damp * band
			band += f * high
			o[j] = band if kind == "bp" else (low if kind == "lp" else high)
		out[i : i + block] = o
	return out


# ---------- effects ----------


def delay(x, time, feedback=0.35, mix=0.3):
	d = n_of(time)
	out = np.concatenate([x, np.zeros(d * 6, dtype=np.float32)])
	wet = np.zeros_like(out)
	for k in range(1, 7):
		g = feedback ** (k - 1)
		if g < 0.01:
			break
		wet[d * k : d * k + len(x)] += x * g
	return (out * (1 - mix) + wet * mix).astype(np.float32)


def reverb(x, r, size=1.6, mix=0.25, damp=4000.0, predelay=0.012):
	"""Convolution with a generated exponential-decay noise IR (stereo if x is stereo)."""
	ir_len = size
	t = t_axis(ir_len)
	stereo = x.ndim == 2
	chans = 2 if stereo else 1
	irs = []
	for _ in range(chans):
		ir = r.standard_normal(len(t)) * np.exp(-t * (6.9 / size))
		ir = lp(ir.astype(np.float32), damp)
		ir = np.concatenate([np.zeros(n_of(predelay)), ir])
		irs.append(ir / (np.sqrt(np.sum(ir**2)) or 1))
	if stereo:
		wet = np.stack([signal.fftconvolve(x[:, c], irs[c])[: len(x) + len(irs[c])] for c in range(2)], axis=1)
		dry = np.concatenate([x, np.zeros((wet.shape[0] - len(x), 2), dtype=np.float32)])
	else:
		wet = signal.fftconvolve(x, irs[0])
		dry = np.concatenate([x, np.zeros(len(wet) - len(x), dtype=np.float32)])
	return (dry * (1 - mix) + wet * mix * 0.6).astype(np.float32)


def distort(x, drive=2.0):
	return (np.tanh(x * drive) / np.tanh(drive)).astype(np.float32)


def bitcrush(x, bits=8):
	q = 2 ** (bits - 1)
	return (np.round(x * q) / q).astype(np.float32)


def chorus(x, depth=0.003, rate=0.8):
	n = len(x)
	t = np.arange(n) / SR
	d = (depth * SR) * (1 + np.sin(2 * np.pi * rate * t)) / 2 + 1
	idx = np.clip(np.arange(n) - d, 0, n - 1)
	return (0.5 * x + 0.5 * np.interp(idx, np.arange(n), x)).astype(np.float32)


# ---------- assembly ----------


def pad_to(x, n):
	if len(x) >= n:
		return x[:n]
	pad = np.zeros((n - len(x),) + x.shape[1:], dtype=np.float32)
	return np.concatenate([x, pad])


def place(dst, src, at):
	"""Add src into dst starting at time `at` seconds; grows dst if needed. Mono or stereo (must match)."""
	i = n_of(at)
	need = i + len(src)
	if need > len(dst):
		dst = pad_to(dst, need)
	dst[i : i + len(src)] += src
	return dst


def silence(dur, stereo=False):
	return np.zeros((n_of(dur), 2) if stereo else n_of(dur), dtype=np.float32)


def pan(x, p):
	"""p in [-1, 1] -> stereo (equal power)."""
	a = (p + 1) * np.pi / 4
	return np.stack([x * np.cos(a), x * np.sin(a)], axis=1).astype(np.float32)


def to_stereo(x):
	return x if x.ndim == 2 else np.stack([x, x], axis=1)


def norm_peak(x, peak=0.89):
	m = np.max(np.abs(x)) or 1
	return (x * (peak / m)).astype(np.float32)


def fade(x, fin=0.003, fout=0.003):
	x = x.copy()
	a, b = n_of(fin), n_of(fout)
	if a:
		ramp = np.linspace(0, 1, a, dtype=np.float32)
		x[:a] *= ramp if x.ndim == 1 else ramp[:, None]
	if b:
		ramp = np.linspace(1, 0, b, dtype=np.float32)
		x[-b:] *= ramp if x.ndim == 1 else ramp[:, None]
	return x


def trim_tail(x, thresh=1e-4):
	mono = np.abs(x) if x.ndim == 1 else np.max(np.abs(x), axis=1)
	idx = np.nonzero(mono > thresh)[0]
	return x[: (idx[-1] + 1) if len(idx) else len(x)]


def make_loop(x, xfade=0.75):
	"""Seamless loop: crossfade the tail into the head; output length = len(x) - xfade."""
	k = n_of(xfade)
	head, body, tail = x[:k], x[k:-k] if k else x, x[-k:]
	ramp = np.linspace(0, 1, k, dtype=np.float32)
	if x.ndim == 2:
		ramp = ramp[:, None]
	joined = tail * (1 - ramp) + head * ramp
	return np.concatenate([joined, body]).astype(np.float32)


def midi(n):
	return 440.0 * 2 ** ((n - 69) / 12)


# ---------- output ----------


def write_wav(path, x):
	os.makedirs(os.path.dirname(path), exist_ok=True)
	x = np.clip(x, -1, 1)
	wavfile.write(path, SR, (x * 32767).astype(np.int16))


FAMILY_TARGETS = {
	# family: (mode, value) -- "lufs" = integrated loudness target, "peak" = peak dBFS (SFX balanced by ear after)
	"music": ("lufs", -17.0),
	"sting": ("lufs", -16.0),
	"ambience": ("lufs", -24.0),
	"sfx": ("peak", -3.0),
	"ui": ("peak", -6.0),
}


def master(wav_in, ogg_out, family, stereo=None, tp=-1.5):
	"""ffmpeg: loudness-normalise (two-pass loudnorm) or peak-normalise, then OGG q6 44.1k."""
	mode, val = FAMILY_TARGETS[family]
	os.makedirs(os.path.dirname(ogg_out), exist_ok=True)
	ch = [] if stereo is None else ["-ac", "2" if stereo else "1"]
	if mode == "lufs":
		p1 = subprocess.run(
			["ffmpeg", "-hide_banner", "-nostats", "-i", wav_in, "-af", f"loudnorm=I={val}:TP={tp}:LRA=11:print_format=json", "-f", "null", "-"],
			capture_output=True,
			text=True,
		)
		js = p1.stderr[p1.stderr.rfind("{") : p1.stderr.rfind("}") + 1]
		m = json.loads(js)
		af = (
			f"loudnorm=I={val}:TP={tp}:LRA=11:measured_I={m['input_i']}:measured_TP={m['input_tp']}:"
			f"measured_LRA={m['input_lra']}:measured_thresh={m['input_thresh']}:offset={m['target_offset']}:linear=true,"
			"aresample=44100"
		)
	else:
		p1 = subprocess.run(
			["ffmpeg", "-hide_banner", "-nostats", "-i", wav_in, "-af", "volumedetect", "-f", "null", "-"], capture_output=True, text=True
		)
		peak = float(p1.stderr.split("max_volume:")[1].split("dB")[0])
		af = f"volume={val - peak:.2f}dB,aresample=44100"
	subprocess.run(
		["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", wav_in, "-af", af, *ch, "-c:a", "libvorbis", "-q:a", "6", ogg_out],
		check=True,
	)
	return ogg_out


def render(x, key, family, out_root, stereo=None, meta=None, loop=None):
	"""Write WAV to a temp dir, master to <out_root>/<key>.ogg, return a ledger dict.
	loop (default: True for music/ambience) skips trim and edge fades so the wrap point stays seamless."""
	if loop is None:
		loop = family in ("music", "ambience")
	if not loop:
		x = fade(trim_tail(x))
	with tempfile.TemporaryDirectory() as d:
		w = os.path.join(d, "x.wav")
		write_wav(w, x)
		ogg = master(w, os.path.join(out_root, f"{key}.ogg"), family, stereo=stereo)
	info = measure(ogg)
	info.update({"key": key, "family": family, "file": os.path.relpath(ogg)})
	if meta:
		info.update(meta)
	return info


def measure(path):
	p = subprocess.run(
		["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af", "ebur128=peak=true", "-f", "null", "-"], capture_output=True, text=True
	)
	s = p.stderr
	summ = s[s.rfind("Summary:") :]

	def grab(label):
		try:
			return float(summ.split(label)[1].split()[0])
		except Exception:
			return None

	dur = subprocess.run(
		["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path], capture_output=True, text=True
	).stdout.strip()
	return {"lufs": grab("I:"), "true_peak": grab("Peak:"), "seconds": round(float(dur or 0), 3)}
