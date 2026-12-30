"""Small sound toolkit: numpy in, numpy out. Everything the game plays is made from these pieces."""
import json
import os
import subprocess
import zlib

import numpy as np
from scipy import fft as sfft
from scipy import signal

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "game", "assets", "audio")


def rng_for(name):
    """The same name always gives the same sound."""
    return np.random.default_rng(zlib.crc32(name.encode()))


def T(n):
    return np.arange(n) / SR


def S(sec):
    return int(round(sec * SR))


def db(x):
    return 10.0 ** (x / 20.0)


# ---- filters ------------------------------------------------------------
def _sos(kind, f, order):
    f = np.clip(np.asarray(f, float), 10, SR * 0.49)
    return signal.butter(order, f, kind, fs=SR, output="sos")


def lp(x, f, order=2):
    return signal.sosfilt(_sos("low", f, order), x, axis=0)


def hp(x, f, order=2):
    return signal.sosfilt(_sos("high", f, order), x, axis=0)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(_sos("band", [lo, hi], order), x, axis=0)


def swept_lp(x, cut, order=2, steps=14, lo=60, hi=16000):
    """Low-pass whose cutoff follows `cut` (Hz per sample): blend between a ladder of fixed filters."""
    f = np.geomspace(lo, hi, steps)
    pos = np.clip(np.interp(np.log(np.maximum(cut, 1)), np.log(f), np.arange(steps)), 0, steps - 1.0001)
    i = pos.astype(int)
    frac = pos - i
    out = np.zeros_like(x)
    for k in range(i.min(), min(i.max() + 2, steps)):
        w = np.where(i == k, 1 - frac, 0) + np.where(i + 1 == k, frac, 0)
        out += w * lp(x, f[k], order)
    return out


# ---- sources ------------------------------------------------------------
def noise(r, n):
    return r.standard_normal(n)


def decay(n, t60, attack=0.0008):
    t = T(n)
    return np.exp(-6.908 * t / t60) * np.minimum(1, t / max(attack, 1e-5))


def modal(n, f, t60, a, r=None, glide=None):
    """Sum of ringing modes. This is what a struck lump of metal does."""
    t = T(n)
    out = np.zeros(n)
    for fi, d, ai in zip(f, t60, a):
        if fi > SR * 0.45 or fi < 15:
            continue
        m = min(n, S(d * 1.3) + 1)
        ph = r.uniform(0, 0.6) if r is not None else 0
        arg = 2 * np.pi * fi * (t[:m] if glide is None else glide[:m])
        out[:m] += ai * np.sin(arg + ph) * np.exp(-6.908 * t[:m] / d)
    return out


def plate(r, n, f1, count=26, t60=0.6, tilt=0.8, damp=0.6, aspect=1.6, jitter=0.02):
    """A rectangular steel plate: modes at (m/a)^2 + (n/b)^2, high ones die sooner."""
    fs = sorted((m * m + (k / aspect) ** 2) for m in range(1, 9) for k in range(1, 9))
    fs = np.array(fs[:count]) / fs[0] * f1
    fs = fs * (1 + r.normal(0, jitter, len(fs)))
    d = t60 * (f1 / fs) ** damp
    a = r.uniform(0.35, 1, len(fs)) * (f1 / fs) ** tilt
    return modal(n, fs, d, a, r)


def thump(n, f0, f1, tp, t60, attack=0.001):
    """Falling low tone: the push of a heavy thing."""
    t = T(n)
    f = f1 + (f0 - f1) * np.exp(-t / tp)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * decay(n, t60, attack)


def burst(r, n, lo, hi, t60, attack=0.0005):
    # narrow bands carry less energy; level them so a gain means the same thing everywhere
    return bp(noise(r, n), lo, hi) * min(3.0, (12000 / (hi - lo)) ** 0.5) * decay(n, t60, attack)


def sat(x, drive=1.0):
    """Soft squash, measured from the sound's own peak so big mixes keep their shape. Comes out at peak 1."""
    return np.tanh(x * (drive / (np.max(np.abs(x)) + 1e-9))) / np.tanh(drive)


def norm(x, peak=1.0):
    m = np.max(np.abs(x))
    return x * (peak / m) if m > 0 else x


def mix(n, *parts):
    """parts: (signal, gain[, start seconds])"""
    out = np.zeros(n)
    for p in parts:
        x, g = p[0], p[1]
        i = S(p[2]) if len(p) > 2 else 0
        m = min(len(x), n - i)
        if m > 0:
            out[i : i + m] += g * x[:m]
    return out


def conv(x, ir):
    return signal.fftconvolve(x, ir)


def hull_ir(r, size=1.0):
    """Sound carried by structure: dull, short, with a few plate resonances."""
    n = S(0.30 * size)
    ir = lp(noise(r, n), 2600 / size**0.3) * decay(n, 0.22 * size) * 0.10
    ir += 0.035 * plate(r, n, r.uniform(70, 150) / size, 18, 0.28 * size, 0.3, 0.35)
    ir *= 0.42 / np.sqrt(np.sum(ir**2))  # the blow itself must stay in front
    ir[0] += 1.0
    return ir


def room_ir(r, t60=1.2, bright=3500, pre=0.012, n=None):
    n = n or S(t60 * 1.1)
    w = noise(r, n)
    ir = lp(w, bright) * decay(n, t60, 0.01) + 0.8 * lp(w, bright * 0.22) * decay(n, t60 * 1.4, 0.01)
    ir = hp(ir, 60)
    ir /= np.sqrt(np.sum(ir**2))
    return np.concatenate([np.zeros(S(pre)), ir])


def through(x, r, size=1.0, wet=0.35, t60=None, bright=2600, top=None):
    """Put a dry sound inside a ship: structure first, then the space behind it."""
    y = conv(x, hull_ir(r, size))
    if wet:
        w = conv(y, room_ir(r, t60 or 0.7 + 0.5 * size, bright))
        w[: len(y)] += y / max(wet, 1e-6)
        y = w * wet
    if top:
        y = lp(y, top)
    return y


def wide(x, r, amount=0.35):
    """Mono to stereo that still sums back to mono cleanly."""
    d = np.zeros(S(0.02))
    d[r.integers(200, len(d), 9)] = r.normal(0, 0.4, 9)
    s = hp(conv(x, d)[: len(x)], 180) * amount
    return np.stack([x + s, x - s], 1)


# ---- circular sounds: loops with no seam, by construction ---------------
def cnoise(r, n, shape):
    """Endless noise: random phases under a spectrum. `shape(f)` gives amplitude at frequency f."""
    f = sfft.rfftfreq(n, 1 / SR)
    a = shape(np.maximum(f, 1.0)) * r.normal(0, 1, len(f))
    x = sfft.irfft(a * np.exp(2j * np.pi * r.uniform(0, 1, len(f))), n)
    return x / np.sqrt(np.mean(x**2))


def band(lo, hi, slope=0.0, order=3):
    def f(q):
        return q**slope / np.sqrt(1 + (lo / q) ** (2 * order)) / np.sqrt(1 + (q / hi) ** (2 * order))
    return f


def ctone(n, f, phase=0.0):
    """Sine that fits a whole number of cycles in the loop."""
    k = max(1, round(f * n / SR))
    return np.sin(2 * np.pi * (k * np.arange(n) / n + phase))


def cslow(r, n, cycles=3, lo=0.0, hi=1.0):
    """Slow wandering control between lo and hi which meets itself at the loop point."""
    p = np.arange(n) / n
    x = sum(r.normal() / k**0.5 * np.sin(2 * np.pi * (k * p + r.uniform())) for k in range(1, cycles + 1))
    x = (x - x.min()) / (x.max() - x.min())
    return lo + (hi - lo) * x


def cadd(buf, x, at, gain=1.0):
    """Add an event into a loop, wrapping its tail to the front."""
    n = len(buf)
    i = at % n
    while len(x):
        m = min(len(x), n - i)
        buf[i : i + m] += x[:m] * gain
        x, i = x[m:], 0


def cconv(x, ir):
    """Circular reverb."""
    n = len(x)
    if len(ir) > n:
        full = np.zeros((n,) + ir.shape[1:])
        cadd(full, ir, 0)
        ir = full
    X = sfft.rfft(x, axis=0)
    H = sfft.rfft(ir, n, axis=0)
    return sfft.irfft(X * H, n, axis=0)


# ---- loudness (ITU-R BS.1770) -------------------------------------------
_K1 = np.array([[1.53512485958697, -2.69169618940638, 1.19839281085285, 1, -1.69065929318241, 0.73248077421585]])
_K2 = np.array([[1.0, -2.0, 1.0, 1, -1.99004745483398, 0.99007225036621]])


def _kweight(x):
    # The published filters are for 48 kHz; resample so they are exact.
    y = signal.resample_poly(x, 160, 147, axis=0)
    return signal.sosfilt(_K2, signal.sosfilt(_K1, y, axis=0), axis=0)


def _blocks(x):
    x = np.asarray(x, float)
    if x.ndim == 1:
        x = x[:, None]
    y = _kweight(np.concatenate([x, np.zeros((S(0.4), x.shape[1]))]))
    p = np.concatenate([np.zeros((1, y.shape[1])), np.cumsum(y**2, 0)])
    b, h = 19200, 4800
    st = np.arange(0, max(1, len(y) - b + 1), h)
    return ((p[np.minimum(st + b, len(y))] - p[st]) / b).sum(1)


def loud_max(x):
    """Loudest 400 ms, for one-shots."""
    return -0.691 + 10 * np.log10(_blocks(x).max() + 1e-12)


def loud_int(x):
    """Whole-programme gated loudness, for music and loops."""
    z = _blocks(x)[:-3] if len(x) > S(1) else _blocks(x)
    z = z[z > 10 ** ((-70 + 0.691) / 10)]
    if not len(z):
        return -99.0
    rel = -0.691 + 10 * np.log10(z.mean()) - 10
    g = z[z > 10 ** ((rel + 0.691) / 10)]
    return -0.691 + 10 * np.log10(g.mean())


def true_peak(x):
    return 20 * np.log10(np.max(np.abs(signal.resample_poly(x, 4, 1, axis=0))) + 1e-12)


def limit_gain(x, ceiling, look=0.004, rel=0.12, circular=False):
    """Gain curve that keeps |x| under ceiling, without fast wobble."""
    from scipy.ndimage import minimum_filter1d, uniform_filter1d
    m = np.abs(x) if x.ndim == 1 else np.abs(x).max(1)
    g = np.minimum(1, ceiling / np.maximum(m, 1e-9))
    if g.min() >= 1:
        return np.ones(len(g))
    mode = "wrap" if circular else "nearest"
    w = S(look) * 2 + 1
    g = minimum_filter1d(g, w + S(rel), mode=mode)
    return uniform_filter1d(uniform_filter1d(g, w, mode=mode), S(rel) // 2, mode=mode)


# ---- files --------------------------------------------------------------
def write_ogg(path, x, q=5):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = np.asarray(x, dtype=np.float32)
    ch = 1 if x.ndim == 1 else x.shape[1]
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-",
         "-c:a", "libvorbis", "-q:a", str(q), "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", path],
        input=x.tobytes(), check=True)


def read_ogg(path):
    ch = int(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=channels", "-of", "csv=p=0", path],
                            capture_output=True, text=True, check=True).stdout.strip().split("\n")[0])
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).reshape(-1, ch)
    return x[:, 0] if ch == 1 else x


def edge_error(x, y):
    """The render is a true circle; the file is that circle cut open and squeezed. How far off is the file in the
    5 ms either side of the cut, in dB relative to how far off it is everywhere? Around 0 = the cut left no mark."""
    if len(x) != len(y):
        return 99.0
    d = np.asarray(y, float) - x
    k = S(.005)
    edge = np.concatenate([d[:k], d[-k:]])
    blocks = (d[: len(d) // k * k] ** 2).reshape(-1, k * (1 if d.ndim == 1 else d.shape[1])).mean(1)
    return float(10 * np.log10(np.mean(edge ** 2) / np.percentile(blocks, 95) + 1e-9))


def save_json(path, d):
    with open(path, "w") as f:
        json.dump(d, f, indent=1, sort_keys=True)
        f.write("\n")
