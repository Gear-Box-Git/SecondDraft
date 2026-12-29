"""Look at the sound, since a machine cannot listen: pictures and numbers for every file.
   python audio/check.py sheets DIR      spectrogram sheets (PNG) into DIR
   python audio/check.py seams           loop joins, in the decoded files
   python audio/check.py alike           pairs of effects that might be mistaken for each other
   python audio/check.py loud            ffmpeg's own loudness and peak figures, as a second opinion
   python audio/check.py bands           balance of low, middle and high
   python audio/check.py size            total size
"""
import glob
import re
import sys

import numpy as np
from PIL import Image, ImageDraw

from synth import *

SFX = os.path.join(OUT, "sfx")
MUS = os.path.join(OUT, "music")


def mono(x):
    return x if x.ndim == 1 else x.mean(1)


def spec(x, bands=96, hop=256, win=2048, lo=30, hi=16000):
    """Log-frequency power, dB."""
    x = np.concatenate([np.zeros(win // 2), mono(x), np.zeros(win)])
    nf = max(1, (len(x) - win) // hop)
    w = np.hanning(win)
    ed = np.geomspace(lo, hi, bands + 1)
    k = np.clip((ed * win / SR), 0, win // 2 - 1)
    out = np.empty((bands, nf), np.float32)
    for s in range(0, nf, 4000):
        idx = np.arange(s, min(nf, s + 4000))
        fr = np.stack([x[i * hop : i * hop + win] for i in idx]) * w
        P = np.abs(np.fft.rfft(fr, axis=1)) ** 2
        c = np.concatenate([np.zeros((len(idx), 1)), np.cumsum(P, 1)], 1)
        a, b = k[:-1].astype(int), np.maximum(k[1:].astype(int), k[:-1].astype(int) + 1)
        out[:, idx] = ((c[:, b] - c[:, a]) / (b - a)).T
    return 10 * np.log10(out + 1e-9)


def colour(S_, top=None, rng=66):
    top = S_.max() if top is None else top
    v = np.clip((S_ - top + rng) / rng, 0, 1)[::-1]
    stops = np.array([[8, 10, 15], [40, 30, 90], [150, 40, 100], [250, 140, 50], [255, 245, 200]], float)
    p = v * 4
    i = np.minimum(p.astype(int), 3)
    f = (p - i)[..., None]
    return (stops[i] * (1 - f) + stops[i + 1] * f).astype(np.uint8)


def tile(path, w=300, h=150, sec=None):
    x = read_ogg(path)
    m = mono(x)
    L = len(m) / SR
    sp = spec(x, h - 44, max(128, int(len(m) / w)))
    im = Image.new("RGB", (w, h), (8, 10, 15))
    im.paste(Image.fromarray(colour(sp)).resize((w - 2, h - 44)), (0, 14))
    d = ImageDraw.Draw(im)
    e = np.array_split(m, w - 2)
    for i, c in enumerate(e):
        a = min(1, float(np.abs(c).max()) if len(c) else 0) * 14
        d.line([(i, h - 15 - a), (i, h - 15 + a)], fill=(200, 225, 255))
    d.text((2, 1), f"{os.path.basename(path)[:-4]}  {L:.2f}s", fill=(244, 238, 228))
    return im


def sheets(out):
    os.makedirs(out, exist_ok=True)
    fs = [f for f in sorted(glob.glob(SFX + "/*.ogg")) if not re.search(r"_([2-9]|rev)\.ogg$", f)]
    fs = [("s", f) for f in fs] + [("m", f) for f in sorted(glob.glob(MUS + "/*.ogg"))]
    for kind, w, cols, per in (("s", 300, 5, 30), ("m", 740, 2, 12)):
        g = [f for k, f in fs if k == kind]
        for p in range(0, len(g), per):
            part = g[p : p + per]
            sh = Image.new("RGB", (cols * (w + 6), ((len(part) + cols - 1) // cols) * 156))
            for i, f in enumerate(part):
                sh.paste(tile(f, w), ((i % cols) * (w + 6), i // cols * 156))
            sh.save(os.path.join(out, f"{kind}{p // per}.png"))


def tick_at_join(m):
    """A bad join is a click: a burst above 9 kHz within a few milliseconds. How does the join rank in the piece?"""
    y = hp(np.concatenate([m[-S(.5):], m]), 9000, 4)
    w = S(.004)
    e = np.sqrt(np.convolve(y ** 2, np.ones(w) / w, "same"))
    j = S(.5)
    return float((e[S(.6):] < e[j - w : j + w].max()).mean() * 100), float(e[j - w : j + w].max())


def seams():
    """The step across the join against the steps the sound makes anyway, and how unusual the join sounds."""
    bad = 0
    tab = json.load(open(os.path.join(HERE, "sfx_table.json")))
    mt = os.path.join(HERE, "music_table.json")
    fs = [os.path.join(SFX, d["files"][0] + ".ogg") for d in tab.values() if d["loop"]]
    want = {}
    if os.path.exists(mt):
        for c in json.load(open(mt)).values():
            if c["loop"]:
                for s in c["stems"]:
                    f = os.path.join(MUS, s + ".ogg")
                    fs.append(f)
                    want[f] = c["samples"]
    for f in fs:
        x = read_ogg(f)
        m = mono(x)
        step = abs(m[0] - m[-1])
        usual = np.percentile(np.abs(np.diff(m)), 99.9)
        j = np.concatenate([m[-8192:], m[:8192]])
        s = spec(j, 40, 256, 1024)[:, 8:-8]
        flux = np.maximum(np.diff(s, axis=1), 0).mean(0)
        here = flux[len(flux) // 2 - 3 : len(flux) // 2 + 3].max()
        alls = spec(m[: S(60)], 40, 256, 1024)[:, 8:-8]
        typical = np.percentile(np.maximum(np.diff(alls, axis=1), 0).mean(0), 99.5)
        n_ok = f not in want or len(x) == want[f]
        rank, e = tick_at_join(m)
        # Tunes start notes on the join, so an onset there is right; a click is not.
        musical = f in want and e < 2 * np.abs(m).max() * .1
        ok = step <= max(usual * 1.5, 1e-3) and (musical or here <= typical * 1.6) and n_ok
        bad += not ok
        print(f"{'ok ' if ok else 'BAD'} {os.path.basename(f):26s} step {step:.4f} (usual top {usual:.4f})  onset {here:.2f} (usual top {typical:.2f})  hiss above 9 kHz {e:.4f}, louder than {rank:.1f}% of the piece  samples {len(x)}{'' if n_ok else ' WANTED ' + str(want[f])}")
    print("bad joins:", bad)
    return bad


def alike(show=25):
    tab = json.load(open(os.path.join(HERE, "sfx_table.json")))
    ids = [i for i in tab if not i.startswith("amb_")]
    V = {}
    for i in ids:
        best = []
        for f in tab[i]["files"][:3]:
            s = spec(read_ogg(os.path.join(SFX, f + ".ogg")), 24, 441, 2048)
            s = np.maximum(s, s.max() - 45)
            t = np.concatenate([s, np.full((24, 200), s.max() - 45)], 1)[:, :200]
            t = t.reshape(24, 40, 5).mean(2)
            best.append(t - t.max())
        V[i] = best

    def gap(p, q):
        # only where at least one of the two is sounding
        w = np.maximum(p, q) > -38
        return np.sqrt(np.mean((p - q)[w] ** 2))
    within = [gap(V[i][a], V[i][b]) for i in ids for a in range(len(V[i])) for b in range(a)]
    print(f"takes of the same sound differ by {np.median(within):.1f} dB (middle), {np.max(within):.1f} most")
    out = [(min(gap(p, q) for p in V[a] for q in V[b]), a, b) for k, a in enumerate(ids) for b in ids[:k]]
    for d, a, b in sorted(out)[:show]:
        print(f"{d:5.1f} dB  {a}  {b}")


def loud():
    for f in sorted(glob.glob(SFX + "/*loop*.ogg") + glob.glob(SFX + "/amb*.ogg") + glob.glob(MUS + "/*.ogg")):
        e = subprocess.run(["ffmpeg", "-nostats", "-i", f, "-af", "ebur128=peak=true", "-f", "null", "-"], capture_output=True, text=True).stderr
        t = e[e.rfind("Summary"):]
        print(f"{os.path.basename(f):28s} {re.search(r'I: +(\S+)', t)[1]:>7s} LUFS  range {re.search(r'LRA: +(\S+)', t)[1]:>5s}  peak {re.search(r'Peak: +(\S+)', t)[1]:>6s} dBTP")


def bands():
    """Where the energy sits, as the ear weighs it: per cent below 150 Hz, 150-600, 600-2500, above."""
    from synth import _kweight
    for f in sorted(glob.glob(SFX + "/*.ogg") + glob.glob(MUS + "/*.ogg")):
        if re.search(r"_([2-9]|rev)\.ogg$", f):
            continue
        x = _kweight(mono(read_ogg(f)))
        P = np.abs(np.fft.rfft(x)) ** 2
        q = np.fft.rfftfreq(len(x), 1 / 48000)
        v = [P[(q >= a) & (q < b)].sum() / P.sum() * 100 for a, b in ((0, 150), (150, 600), (600, 2500), (2500, 24000))]
        print(f"{os.path.basename(f)[:-4]:24s}" + "".join(f"{k:6.0f}" for k in v))


def size():
    t = 0
    for k in (SFX, MUS):
        b = sum(os.path.getsize(f) for f in glob.glob(k + "/*.ogg"))
        t += b
        print(f"{os.path.basename(k)}: {len(glob.glob(k + '/*.ogg'))} files, {b / 1e6:.1f} MB")
    print(f"total {t / 1e6:.1f} MB")


if __name__ == "__main__":
    a = sys.argv[1:] or ["size"]
    r = {"sheets": sheets, "seams": seams, "alike": alike, "loud": loud, "size": size, "bands": bands}[a[0]](*a[1:])
    sys.exit(1 if r else 0)
