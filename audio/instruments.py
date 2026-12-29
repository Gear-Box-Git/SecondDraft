"""The orchestra: bowed strings, horns, voices, felt piano, steel bars, drums and shop-floor metal.
Every player is (frequency, seconds held, strength 0..1, rng) -> stereo float32."""
import numpy as np

from synth import *

TAB = 4096
_tabs = {}


def pan(x, p):
    a = (np.clip(p, -1, 1) + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)], 1).astype(np.float32) * 1.2


def table(kind, f, bright):
    """One cycle whose harmonics follow the body of the instrument at this pitch."""
    key = (kind, round(12 * np.log2(f / 55)), round(bright, 2))
    if key in _tabs:
        return _tabs[key]
    k = np.arange(1, max(2, min(90, int(15000 / f))) + 1)
    q = k * f
    peak = lambda c, w, g: g * np.exp(-((np.log2(q / c)) / w) ** 2)
    if kind == "strings":
        a = k ** -1.05 * (.5 + peak(290, .35, .8) + peak(520, .35, .7) + peak(1100, .5, .8) + peak(2600, .5, .5))
        cut = 900 + 4200 * bright
    elif kind == "brass":
        a = k ** -.45 * (.6 + peak(480, .7, .8) + peak(1300, .6, .4))
        cut = 260 + f * .8 + 3400 * bright ** 1.6
    elif kind == "choir":
        a = k ** -.9 * (.12 + peak(430, .30, 1.2) + peak(860, .28, .7) + peak(2700, .25, .16))
        cut = 1500 + 2500 * bright
    elif kind == "organ":
        a = np.zeros(len(k))
        for h, g in ((1, 1), (2, .8), (3, .35), (4, .5), (6, .22), (8, .25), (12, .08), (16, .06)):
            if h <= len(k):
                a[h - 1] = g
        cut = 1200 + 5000 * bright
    elif kind == "reed":
        a = k ** -.8 * np.where(k % 2 == 1, 1, .28) * (.5 + peak(1400, .6, .6))
        cut = 900 + 2600 * bright
    a = a / np.sqrt(1 + (q / cut) ** 5)
    ph = np.random.default_rng(int(key[1]) + 99).uniform(0, 2 * np.pi, len(k)) if kind != "brass" else k * .6
    x = np.arange(TAB + 1) / TAB
    t = sum(ai * np.sin(2 * np.pi * ki * x + p) for ai, ki, p in zip(a, k, ph))
    t = (t / np.sqrt(np.mean(t ** 2)) * .25).astype(np.float32)
    _tabs[key] = t
    return t


def read(tab, ph):
    p = (ph % 1.0) * TAB
    i = p.astype(np.int32)
    fr = (p - i).astype(np.float32)
    return tab[i] * (1 - fr) + tab[i + 1] * fr


def adsr(n, hold, att, rel, sus=1.0, dec=.2):
    t = T(n)
    a = np.clip(t / att, 0, 1)
    a = a * a * (3 - 2 * a)
    s = sus + (1 - sus) * np.exp(-np.maximum(t - att, 0) / dec)
    r = np.clip(1 - (t - hold) / rel, 0, 1)
    return a * s * r * r


def section(kind, f, d, v, r, att, rel, players, cents, vib, spread, bright, swell=0.0, trem=0.0):
    n = S(d + rel)
    t = T(n)
    e = adsr(n, d, min(att, d * .8), rel)
    if swell:
        e *= 1 - swell + swell * np.sin(np.pi * np.clip(t / d, 0, 1)) ** 1.2
    lo, hi = table(kind, f, bright * .35), table(kind, f, bright)
    morph = np.clip(e * (.35 + .65 * v), 0, 1).astype(np.float32)
    out = np.zeros((n, 2), np.float32)
    for i in range(players):
        side = 0 if players == 1 else (i / (players - 1) * 2 - 1)
        late = r.uniform(0, .02)
        rate = r.uniform(4.6, 5.8)
        depth = vib * np.clip((t - .25) / .6, 0, 1) * r.uniform(.7, 1.2)
        det = r.normal(0, cents) if players > 1 else 0
        # slow drift: no player holds a note dead still
        dr = np.interp(t, np.linspace(0, d + rel, 6), r.normal(0, cents * .35, 6))
        ff = f * 2 ** ((det + dr + depth * np.sin(2 * np.pi * rate * t + r.uniform(0, 6))) / 1200)
        ph = np.cumsum(ff) / SR + r.uniform()
        x = read(lo, ph) * (1 - morph) + read(hi, ph) * morph
        if trem:
            x = x * (1 - trem + trem * np.abs(np.sin(np.pi * (r.uniform(6.5, 8) * t + r.uniform()))))
        out += pan(x * np.interp(t - late, t, e, left=0), side * spread)
    if kind == "strings":
        bow = bp(noise(r, n), 1800, 6000, 1) * e * .012 * (.4 + v)
        out += pan(bow, 0) * players ** .5
    return out * (.25 + .75 * v) / players ** .5


def strings(f, d, v, r, att=.35, rel=.5, bright=.5, players=6, swell=.25):
    return section("strings", f, d, v, r, att, rel, players, 6, 9, .75, bright, swell)


def tremolo(f, d, v, r, bright=.45):
    return section("strings", f, d, v, r, .5, .4, 6, 8, 3, .8, bright, .5, .75)


def spicc(f, d, v, r, bright=.6):
    """Short bow strokes: the engine-room rhythm."""
    n = S(.32)
    t = T(n)
    out = np.zeros((n, 2), np.float32)
    tab = table("strings", f, bright * (.5 + .5 * v))
    e = np.clip(t / .006, 0, 1) * np.exp(-t / (.055 + .02 * min(1, 110 / f))) * np.clip((.32 - t) / .05, 0, 1)
    for i in range(4):
        x = read(tab, f * 2 ** (r.normal(0, 6) / 1200) * t + r.uniform())
        out += pan(x * np.interp(t - r.uniform(0, .008), t, e, left=0), (i / 1.5 - 1) * .5)
    dig = bp(noise(r, n), 700, 5000, 1) * np.exp(-t / .012) * .10
    return (out * .5 + pan(dig, 0)) * (.2 + .8 * v)


def horn(f, d, v, r, att=.09, rel=.28, bright=None, players=3, swell=.15):
    n = S(.05)
    x = section("brass", f, d, v, r, att, rel, players, 4, 5, .45, .25 + .55 * v if bright is None else bright, swell)
    return x


def low_brass(f, d, v, r):
    x = section("brass", f, d, v, r, .06, .22, 3, 5, 2, .5, .35 + .6 * v, .1)
    return np.tanh(x * 1.8) / 1.5


def voices(f, d, v, r):
    return section("choir", f, d, v, r, .7, .9, 7, 9, 16, .85, .3 + .3 * v, .3)


def organ(f, d, v, r, att=.03):
    return section("organ", f, d, v, r, att, .16, 2, 2, 0, .4, .2 + .5 * v)


def reed(f, d, v, r):
    return section("reed", f, d, v, r, .07, .18, 1, 1, 11, 0, .4 + .4 * v, .2)


def felt(f, d, v, r, soft=.6):
    """Piano with cloth on the hammers."""
    t60 = np.clip(9 * (110 / f) ** .55, 1.2, 12)
    n = S(min(t60 * .75, d + 1.1))
    t = T(n)
    x = np.zeros(n)
    B = 2.5e-4 * (f / 220) ** 1.2
    for k in range(1, 22):
        q = k * f * np.sqrt(1 + B * k * k)
        if q > 9000:
            break
        a = np.abs(np.sin(np.pi * k * .13)) / k * np.exp(-q / (650 + 2600 * v * (1.2 - soft)))
        env = .75 * np.exp(-6.908 * t / (t60 * .32 / k ** .45)) + .25 * np.exp(-6.908 * t / (t60 / k ** .5))
        x += a * env * (np.sin(2 * np.pi * q * t) + .7 * np.sin(2 * np.pi * q * 1.0006 * t + .4))
    x *= np.clip(t / .003, 0, 1) * np.where(t > d, np.exp(-(t - d) / .22), 1) * np.clip((n / SR - t) / .05, 0, 1)
    knock = lp(noise(r, n), 480) * np.exp(-t / .018) * .10 + lp(noise(r, n), 1500) * np.exp(-t / .006) * .03
    x = x / 1.6 + knock * v
    return pan(x * (.15 + .85 * v), np.clip(np.log2(f / 262) * .28, -.6, .6))


def bars(f, d, v, r, t60=2.6):
    """Struck steel bars, tuned."""
    n = S(t60)
    t = T(n)
    x = modal(n, [f, f * 3.99, f * 9.6], [t60, t60 * .35, t60 * .09], [1, .22 * v, .10 * v])
    x *= np.clip(t / .002, 0, 1) * np.clip((t60 - t) / .1, 0, 1)
    x += bp(noise(r, n), 900, 3500, 1) * np.exp(-t / .004) * .15 * v
    return pan(x * .45 * (.2 + .8 * v), r.uniform(-.45, .45))


def pluck(f, d, v, r):
    """Damped wire: a muted string under tension."""
    n = S(.7)
    t = T(n)
    x = sum(np.sin(2 * np.pi * k * f * t * (1 + 4e-5 * k * k)) / k ** 1.1 * np.abs(np.sin(np.pi * k * .21)) * np.exp(-t * (7 + 3.2 * k * (f / 220) ** .4)) for k in range(1, int(min(16, 9000 / f)) + 1))
    return pan((x * np.clip(t / .002, 0, 1) + bp(noise(r, n), 1200, 5000, 1) * np.exp(-t / .004) * .12) * np.clip((.7 - t) / .05, 0, 1) * .55 * (.2 + .8 * v), np.clip(np.log2(f / 200) * .3 + r.uniform(-.1, .1), -.6, .6))


def bass(f, d, v, r, att=.05):
    n = S(d + .25)
    t = T(n)
    e = adsr(n, d, att, .25, .75, .5)
    ph = f * t
    x = np.sin(2 * np.pi * ph) + (.55 * np.sin(4 * np.pi * ph + .3) + .32 * np.sin(6 * np.pi * ph + .8) + .16 * np.sin(8 * np.pi * ph) + .08 * np.sin(10 * np.pi * ph)) * (.4 + .6 * v)
    return pan(x * e * .42 * (.25 + .75 * v), 0)


def reverse(player):
    """The same note, arriving instead of leaving."""
    def go(f, d, v, r):
        x = player(f, d, v, r)
        n = min(len(x), S(d))
        x = x[:n][::-1].copy()
        k = min(S(.03), n)
        x[-k:] *= np.linspace(1, 0, k)[:, None]
        return x
    return go


# ---- struck things. "Pitch" is ignored or used as a tuning. --------------
def big_drum(f, d, v, r):
    n = S(1.6)
    t = T(n)
    q = f * (1 + .9 * np.exp(-t / .022))
    x = np.sin(2 * np.pi * np.cumsum(q) / SR) * np.exp(-t / .26) + .4 * np.sin(2 * np.pi * np.cumsum(q * 1.59) / SR) * np.exp(-t / .13) + .25 * np.sin(2 * np.pi * np.cumsum(q * 2.3) / SR) * np.exp(-t / .08)
    skin = bp(noise(r, n), 120, 1800, 1) * np.exp(-t / .03) * (.3 + .7 * v) + bp(noise(r, n), 1500, 6000, 1) * np.exp(-t / .006) * .35 * v
    return pan(np.tanh((x + skin) * 1.1) * .8 * (.1 + .9 * v), r.uniform(-.12, .12))


def tom(f, d, v, r):
    n = S(.7)
    t = T(n)
    q = f * (1 + .5 * np.exp(-t / .015))
    x = np.sin(2 * np.pi * np.cumsum(q) / SR) * np.exp(-t / .12) + .35 * np.sin(2 * np.pi * np.cumsum(q * 1.6) / SR) * np.exp(-t / .06) + bp(noise(r, n), 250, 3000, 1) * np.exp(-t / .018) * .7 * (.3 + v)
    return pan(np.tanh(x) * .6 * (.1 + .9 * v), np.clip((f - 130) / 120, -.6, .6))


def anvil(f, d, v, r):
    n = S(1.0)
    x = modal(n, f * np.array([1, 1.51, 2.31, 2.87, 3.94, 5.3, 6.7]), np.array([.8, .7, .5, .45, .3, .2, .15]), [.5, .45, .6, .4, .35, .3, .2], r)
    x += hp(noise(r, n), 2500) * np.exp(-T(n) / .004) * .7
    return pan(x * .30 * (.1 + .9 * v), .35)


def sheet(f, d, v, r):
    """Heavy plate dropped flat: a backbeat with rust on it."""
    n = S(.6)
    x = norm(plate(r, n, f, 30, .35, .3, .4)) * .5 + burst(r, n, 300, 4500, .16) * .32 + thump(n, 190, 95, .015, .12) * .5
    return pan(x * .6 * (.1 + .9 * v), -.1)


def ratchet(f, d, v, r):
    n = S(.10)
    x = modal(n, [f, f * 1.7, f * 2.6], [.05, .035, .02], [.5, .4, .3]) + bp(noise(r, n), 2000, 8000, 1) * np.exp(-T(n) / .005) * .6
    return pan(x * .30 * (.05 + .95 * v), r.uniform(-.55, .55))


def shaker(f, d, v, r):
    n = S(.12)
    t = T(n)
    return pan(bp(noise(r, n), 3800, 9500, 1) * np.clip(t / .02, 0, 1) * np.exp(-t / .03) * .28 * (.05 + .95 * v), .4)


def press(f, d, v, r):
    """Steam let go: a soft off-beat breath."""
    n = S(.5)
    t = T(n)
    return pan(bp(noise(r, n), 900, 4800, 1) * np.clip(t / .04, 0, 1) * np.exp(-t / .12) * .25 * v, -.45)


def swell(f, d, v, r):
    """Bowed plate rising into the downbeat."""
    n = S(d)
    t = T(n)
    k = np.clip(t / d, 0, 1)
    out = []
    for _i in range(2):
        x = swept_lp(noise(r, n), 500 + 7500 * k ** 2) * .28 + norm(modal(n, r.uniform(250, 3600, 24), np.full(24, 30.), r.uniform(.2, 1, 24), r)) * .5
        out.append(x * k ** 2.6 * np.clip((d - t) / .04, 0, 1))
    return np.stack(out, 1).astype(np.float32) * .55 * v


def crash(f, d, v, r):
    n = S(3)
    t = T(n)
    out = []
    for _i in range(2):
        x = hp(noise(r, n), 2200) * np.exp(-t / .5) * .35 + hp(noise(r, n), 6000) * np.exp(-t / .12) * .3 + norm(modal(n, r.uniform(320, 5200, 40), r.uniform(.8, 2.8, 40), r.uniform(.2, 1, 40), r)) * .4
        out.append(x * np.clip((3 - t) / .3, 0, 1))
    return np.stack(out, 1).astype(np.float32) * .5 * v
