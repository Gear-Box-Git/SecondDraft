"""Every sound effect, as a recipe. Run: python audio/sfx.py [id-prefix ...]   (no argument = all)"""
import sys

import numpy as np

from synth import *
from synth import _sos

DEFS = {}


def sfx(id, loud, use, bus="Effects", n=1, voices=4, prio=5, jitter=0.04, reach=60, cap="", loop=False, rev=False, quiet=False):
    """loud: loudest 400 ms in LUFS (loops: whole-loop LUFS). n: variants. voices: how many at once.
    prio: 0..9, higher wins when the pool is full. reach: distance at which it is at full level.
    rev: also bake a reversed take for rewinding. cap: caption text."""
    def deco(fn):
        DEFS[id] = dict(fn=fn, loud=loud, use=use, bus=bus, n=n, voices=voices, prio=prio, jitter=jitter,
                        reach=reach, cap=cap, loop=loop, rev=rev)
        return fn
    return deco


UI = dict(bus="Interface", reach=0)


# ---- shared pieces ------------------------------------------------------
def clunk(r, w, n=None):
    """Heavy part seating. w = 0 small .. 1 huge."""
    n = n or S(0.35 + 0.9 * w)
    f = 150 * (0.32 ** w)
    return mix(n,
               (thump(n, f * 2.2, f * 0.62, 0.018 + 0.02 * w, 0.20 + 0.45 * w), 1.0),
               (plate(r, n, f * 2.7, 30, 0.22 + 0.5 * w, 0.55, 0.55), 0.20),
               (burst(r, n, 250, 2600 - 900 * w, 0.05 + 0.05 * w), 0.55))


def latch(r, f=1500, t=0.09, n=None):
    """Small steel catch: two quick contacts."""
    n = n or S(0.22)
    a = plate(r, n, f, 16, t, 0.25, 0.4) * 0.16
    b = plate(r, n, f * 1.22, 16, t * 0.8, 0.25, 0.4) * 0.12
    c = burst(r, n, 1800, 7500, 0.012)
    return mix(n, (a, 1), (c, .35), (b, 1, 0.022), (c, .25, 0.022))


def tick(r, f=2400, t=0.03, n=None):
    n = n or S(0.08)
    return mix(n, (plate(r, n, f, 10, t, 0.3, 0.3), .2), (burst(r, n, 1500, 7000, 0.006), .4), (thump(n, 420, 190, .006, .03), .5))


def bar(n, f, t60=1.6, bright=0.5):
    """Struck steel bar, tuned: modes 1, 4, 10 like a workshop vibraphone."""
    return modal(n, [f, f * 1.003, f * 3.99, f * 9.9], [t60, t60 * .9, t60 * .35, t60 * .1], [.7, .3, .28 * bright, .12 * bright])


def debris(r, n, count, spread, f=(300, 2600), t=(0.05, 0.35), start=0.0):
    """Loose metal landing."""
    out = np.zeros(n)
    for _ in range(count):
        at = start + r.exponential(spread)
        m = S(0.45)
        i = S(at)
        if i + 50 >= n:
            continue
        x = plate(r, m, np.exp(r.uniform(np.log(f[0]), np.log(f[1]))), 9, r.uniform(*t), .4, .5)
        x = norm(x) * r.uniform(.15, 1) ** 2 * np.exp(-at / (spread * 3))
        e = min(n, i + m)
        out[i:e] += x[: e - i]
    return out


def crunch(r, n, count, spread, lo, hi, start=0.0):
    """Metal folding: many short tearing grains."""
    out = np.zeros(n)
    for _ in range(count):
        at = start + r.exponential(spread)
        d = r.uniform(.008, .05)
        i, m = S(at), S(d * 1.6)
        if i + m >= n:
            continue
        c = np.exp(r.uniform(np.log(lo), np.log(hi)))
        out[i:i + m] += bp(noise(r, m), c * .75, c * 1.35, 1) * min(4, (12000 / (c * .6)) ** .5) * decay(m, d) * r.uniform(.2, 1) * np.exp(-at / (spread * 2.5))
    return out


def groan(r, n, f0, f1, plate_f, rough=0.25):
    """Stick-slip: a beam under load giving way. Pulse train through steel."""
    k = np.linspace(0, 1, n)
    wob = np.interp(k, np.linspace(0, 1, 14), r.normal(0, 1, 14))
    f = f0 * (f1 / f0) ** k * np.exp(rough * .5 * wob)
    ph = np.cumsum(f) / SR
    saw = 2 * (ph % 1) - 1
    amp = np.clip(np.interp(k, np.linspace(0, 1, 18), r.uniform(.15, 1, 18)), 0, 1) * np.minimum(1, k * 12) * np.minimum(1, (1 - k) * 6)
    body = plate(r, S(.35), plate_f, 28, .35, .35, .3)
    body /= np.sqrt(np.sum(body ** 2))
    x = conv(lp(saw * (1 + .4 * noise(r, n)), 2200, 1) * amp, body)[:n]
    return x / (np.sqrt(np.mean(x ** 2)) * 4 + 1e-9)


def blast(r, w, n):
    """Explosion body, w 0..1."""
    t = T(n)
    nz = noise(r, n)
    cut = 180 + (7000 - 2500 * w) * np.exp(-t / (.035 + .10 * w))
    body = swept_lp(nz, cut) * (9000 / cut) ** .3 * decay(n, .55 + 1.9 * w, .0015)
    tear = burst(r, n, 350, 3200 - 1200 * w, .28 + .5 * w, .002)
    rum = lp(noise(r, n), 90, 3) * decay(n, .9 + 2.4 * w, .03) * 5
    return sat(mix(n, (body, .9), (tear, .55), (rum, .45), (thump(n, 150 - 50 * w, 40 - 15 * w, .05 + .07 * w, .6 + 1.3 * w), 1.3)), 1.6)


def spool(n, f0, f1, tau, partials=(1, 2, 3, 5, 8), fall=1.2, shape="exp"):
    """A machine changing speed."""
    t = T(n)
    k = 1 - np.exp(-t / tau) if shape == "exp" else np.clip(t / tau, 0, 1) ** 1.6
    f = f0 * (f1 / f0) ** k
    ph = 2 * np.pi * np.cumsum(f) / SR
    return sum(np.sin(ph * p + p) / p ** fall for p in partials), f


def fade(x, a=0.002, b=0.02):
    x = np.array(x, float)
    m, k = S(a), S(b)
    x[:m] *= (np.linspace(0, 1, m) if x.ndim == 1 else np.linspace(0, 1, m)[:, None])
    e = .5 + .5 * np.cos(np.linspace(0, np.pi, k))
    x[-k:] *= e if x.ndim == 1 else e[:, None]
    return x


# ---- interface ----------------------------------------------------------
@sfx("hover", -40, "pointer or focus moves onto a control", n=3, voices=2, prio=1, jitter=.03, **UI)
def _(r, v):
    return lp(tick(r, 1900, .018), 4200)


@sfx("click", -32, "any ordinary button", n=3, voices=3, prio=3, jitter=.03, **UI)
def _(r, v):
    n = S(.16)
    return mix(n, (tick(r, 1500, .03, n), 1), (thump(n, 260, 120, .008, .06), .8), (tick(r, 2100, .02), .45, .045))


@sfx("confirm", -27, "accept, save, place an order for a ship", voices=2, prio=5, jitter=0, **UI)
def _(r, v):
    n = S(1.0)
    x = mix(n, (clunk(r, .25), .8), (latch(r, 1300), .5, .05), (bar(n, 293.66, .8, .3), .20, .05), (bar(n, 440, .8, .3), .16, .13))
    return through(x, r, .6, .2)


@sfx("back", -32, "cancel, close, go back", voices=2, prio=3, jitter=.02, **UI)
def _(r, v):
    n = S(.4)
    return through(mix(n, (latch(r, 1150), .5), (clunk(r, .15), .55, .055), (thump(n, 150, 80, .03, .12), .4, .05)), r, .5, .15)


@sfx("error", -27, "that cannot be done; always with a sentence on screen", voices=1, prio=6, jitter=0, **UI)
def _(r, v):
    n = S(.6)
    t = T(n)
    buzz = lp(signal.square(2 * np.pi * 73.4 * t) * (1 + .3 * np.sin(2 * np.pi * 50 * t)), 620, 2) * np.minimum(1, t * 90) * decay(n, .3)
    knock = clunk(r, .3)
    return through(mix(n, (knock, .8), (buzz, .32, .01), (knock, .7, .15), (buzz, .28, .16)), r, .6, .15)


@sfx("tab", -33, "switch tab or page", n=2, voices=2, prio=3, jitter=.02, **UI)
def _(r, v):
    n = S(.3)
    sl = bp(noise(r, S(.09)), 700, 3200) * np.hanning(S(.09))
    return through(mix(n, (sl, .22), (tick(r, 1250, .04), 1, .07), (thump(n, 210, 105, .01, .08), .8, .07)), r, .4, .12)


@sfx("part_pick", -29, "pick a part up from the shelf or the ship", n=3, voices=2, prio=4, jitter=.04, **UI)
def _(r, v):
    n = S(.5)
    sc = bp(noise(r, S(.16)), 500, 2600) * np.hanning(S(.16)) ** .7
    hum = np.sin(2 * np.pi * np.cumsum(np.linspace(70, 118, S(.32))) / SR) * np.hanning(S(.32))
    return through(mix(n, (latch(r, 1000), .55), (sc, .25, .03), (hum, .4, .05), (plate(r, n, 320, 14, .16, .5), .1, .02)), r, .6, .2)


def _seat(size, loud, words):
    w = {"s": .12, "m": .45, "l": .85}[size]

    @sfx(f"part_seat_{size}", loud, f"{words} part drops into its squares: metal seat, then the latch", n=3, voices=3, prio=6, jitter=.03, **UI)
    def _(r, v):
        n = S(.7 + .8 * w)
        gap = .10 + .10 * w
        x = mix(n, (clunk(r, w), 1.0), (clunk(r, w * .6), .30, .045 + .03 * w), (latch(r, 1500 - 650 * w, .1), .55 + .1 * w, gap),
                (thump(n, 120 - 40 * w, 60 - 18 * w, .02, .1 + .1 * w), .55, gap))
        if size == "l":
            x = mix(n, (x, 1), (latch(r, 760, .12), .5, gap + .11), (clunk(r, .5), .28, gap + .11))
        return through(x, r, .6 + .9 * w, .22 + .1 * w)


_seat("s", -25, "small (1x1)")
_seat("m", -22.5, "medium (2x2, 2x3)")
_seat("l", -20, "large (3x3)")


@sfx("part_remove", -26, "take a part out", n=3, voices=2, prio=5, **UI)
def _(r, v):
    n = S(.7)
    sc = bp(noise(r, S(.22)), 350, 2100) * np.hanning(S(.22)) ** .6 * (1 + .6 * np.sin(2 * np.pi * 62 * T(S(.22))))
    return through(mix(n, (latch(r, 1250), .7), (sc, .35, .04), (plate(r, n, 210, 18, .3, .5), .14, .06), (thump(n, 80, 150, .06, .16), .5, .1)), r, .8, .25)


@sfx("mount_bolt", -23.5, "bolt a part on outside: driver runs down, then bites", n=2, voices=2, prio=6, **UI)
def _(r, v):
    n = S(1.0)
    m = S(.30)
    t = T(m)
    f = np.linspace(150, 88, m)
    ph = np.cumsum(f) / SR
    ratchet = (np.exp(-((ph * 1) % 1) * 9)) * bp(noise(r, m), 900, 5000) * .6
    motor = np.sin(2 * np.pi * ph * 3) * .25 + np.sin(2 * np.pi * ph) * .3
    drv = (ratchet + motor) * np.minimum(1, t * 60) * np.minimum(1, (.30 - t) * 60)
    return through(mix(n, (clunk(r, .4), .8), (drv, .55, .13), (clunk(r, .2), .8, .43), (latch(r, 1050), .4, .435)), r, .9, .25)


@sfx("undo", -31, "undo or redo one step", n=2, voices=2, prio=3, **UI)
def _(r, v):
    n = S(.45)
    rat = [(tick(r, 1300 - 120 * i, .03), .7 - .12 * i, .035 * i ** 1.15) for i in range(4)]
    return through(mix(n, *rat, (thump(n, 170, 90, .02, .1), .7, .13)), r, .5, .15)


@sfx("launch", -17, "send the fleet out: clamps, doors, engines take the load", voices=1, prio=9, jitter=0, cap="[docking clamps release, engines rise]", **UI)
def _(r, v):
    n = S(4.2)
    eng, f = spool(n, 24, 58, 1.0, (1, 2, 3, 4, 6), .9)
    roar = swept_lp(noise(r, n), 120 + 900 * np.clip(T(n) / 1.8, 0, 1) ** 2, 2)
    sw = np.clip((T(n) - .5) / 1.3, 0, 1) ** 1.5 * np.clip((4.2 - T(n)) / 2.0, 0, 1) ** 1.3
    air = bp(noise(r, S(1.1)), 900, 5200) * decay(S(1.1), .9, .01)
    x = mix(n, (clunk(r, .8), 1), (clunk(r, .7), .8, .22), (air, .16, .25), (latch(r, 700), .5, .42), (clunk(r, 1.0), .9, .62),
            (eng * sw, .42), (roar * sw, 1.1))
    return wide(through(x, r, 1.6, .4)[:S(5.2)], r)


@sfx("notice", -28, "a line of news on the map or in the yard", voices=1, prio=5, jitter=0, **UI)
def _(r, v):
    n = S(1.2)
    return through(mix(n, (tick(r, 1100, .05), .5), (bar(n, 440, 1.0, .35), .4, .01), (bar(n, 293.66, 1.0, .3), .3, .13)), r, .8, .3)


@sfx("objective", -23, "an objective is done", voices=1, prio=7, jitter=0, cap="[objective done]", **UI)
def _(r, v):
    n = S(2.4)
    return through(mix(n, (clunk(r, .55), .9), (latch(r, 900), .4, .1), *[(bar(n, f, 1.8, .4), .26, .1 + .13 * i) for i, f in enumerate((293.66, 440, 587.33))]), r, 1.2, .35)


@sfx("medal", -20, "a medal is stamped", n=1, voices=1, prio=8, jitter=0, cap="[medal struck]", **UI)
def _(r, v):
    n = S(3.4)
    press = bp(noise(r, S(.5)), 500, 3800) * np.linspace(0, 1, S(.5)) ** 2
    notes = (293.66, 369.99, 440, 587.33, 739.99)
    x = mix(n, (press, .10), (clunk(r, .9), 1.1, .5), (plate(r, S(1.5), 240, 26, 1.1, .45), .12, .5), *[(bar(S(2.6), f, 2.3, .5), .22, .62 + .085 * i) for i, f in enumerate(notes)])
    return wide(through(x, r, 1.4, .4), r, .3)


@sfx("crane_loop", -34, "yard crane carrying a part; raise the pitch a little with speed", loop=True, voices=1, prio=4, jitter=0, **UI)
def _(r, v):
    n = S(4)
    load = cslow(r, n, 4, .75, 1)
    x = sum(ctone(n, 49 * k, k * .13) / k ** .9 for k in (1, 2, 3, 4, 6)) * .5 * load
    mesh = ctone(n, 49 * 11) + .5 * ctone(n, 49 * 22, .3) + .4 * ctone(n, 49 * 11 - 6.25, .1)
    x += mesh * .10 * cslow(r, n, 6, .4, 1)
    x += cnoise(r, n, band(300, 1800, -.4)) * .10 * (1 + .6 * ctone(n, 12.25))
    for i in range(16):
        cadd(x, tick(r, 900 + 60 * (i % 4), .04), S(i * .25) + int(r.integers(0, 700)), .20)
    return cconv(x, hull_ir(r, .8))


# ---- weapons ------------------------------------------------------------
def _gun(size, loud, w, reach, n):
    @sfx(f"gun_{size}", loud, f"{dict(s='small', m='medium', l='large')[size]} gun fires", n=n, voices=dict(s=5, m=5, l=4)[size],
         prio=dict(s=3, m=5, l=7)[size], jitter=.06, reach=reach, rev=True)
    def _(r, v):
        n = S(.55 + 1.5 * w)
        t = T(n)
        f = 210 * (.36 ** w)
        crack = hp(noise(r, n), 1100) * decay(n, .035 + .045 * w, .0003)
        bark = burst(r, n, 420 - 180 * w, 2400 - 900 * w, .10 + .16 * w)
        gas = swept_lp(noise(r, n), 160 + (4200 - 1500 * w) * np.exp(-t / (.02 + .05 * w))) * decay(n, .16 + .75 * w, .001)
        push = thump(n, f * 2.1, f * .5, .016 + .03 * w, .2 + .75 * w)
        ring = plate(r, n, f * 2.4, 24, .16 + .35 * w, .5, .5)
        x = sat(mix(n, (crack, .8 - .1 * w), (bark, .9), (gas, 1.0), (push, 1.1), (ring, .22)), 1.8)
        # recoil: the breech runs back, then home
        x = mix(n, (x, 1), (clunk(r, w * .5), .16 + .10 * w, .09 + .16 * w), (latch(r, 1500 - 700 * w), .10 + .06 * w, .15 + .30 * w))
        return through(x, r, .6 + w, .22 + .18 * w, top=9000 - 3500 * w)


_gun("s", -21, .1, 45, 4)
_gun("m", -17.5, .5, 70, 4)
_gun("l", -14, 1.0, 110, 3)


def _rail(size, loud, w, reach):
    word = dict(m="medium", l="large")[size]
    dur = .55 + .35 * w

    @sfx(f"rail_{size}_charge", loud - 10, f"{word} rail gun charging: start it {dur:.2f} s before the shot", voices=3, prio=4, jitter=.02, reach=reach * .7)
    def _(r, v):
        n = S(dur)
        k = np.linspace(0, 1, n)
        f = (62 - 18 * w) * (9 - 2 * w) ** (k ** 1.4)
        ph = 2 * np.pi * np.cumsum(f) / SR
        coil = np.sin(ph) + .5 * np.sin(2 * ph) + .35 * np.sin(3 * ph) + .22 * np.sin(5 * ph) + .12 * np.sin(9 * ph)
        arc = bp(noise(r, n), 1500, 5500) * (np.sin(2 * np.pi * 50 * T(n)) > .5) * k ** 3
        x = coil * (.15 + .85 * k ** 1.8) + .5 * arc
        return fade(through(mix(n, (x, .8), (latch(r, 1000), .5)), r, .8 + .5 * w, .15)[:n + S(.05)], .003, .06)

    @sfx(f"rail_{size}", loud, f"{word} rail gun fires: the crack and the rails ringing", n=3, voices=3, prio=7, jitter=.04, reach=reach, rev=True)
    def _(r, v):
        n = S(1.1 + 1.0 * w)
        t = T(n)
        crack = noise(r, n) * decay(n, .030, .0001)
        whip = np.sin(2 * np.pi * np.cumsum(110 + (3600 - 1300 * w) * np.exp(-t / .022)) / SR) * decay(n, .12)
        rails = modal(n, (310 - 120 * w) * np.array([1, 2.76, 5.40, 8.93, 13.3]), np.array([1.0, .75, .45, .25, .15]) * (.8 + .7 * w), [.8, .6, .45, .3, .2], r)
        sub = thump(n, 130, 42 - 12 * w, .03, .35 + .5 * w)
        fizz = bp(noise(r, n), 2200, 7500) * decay(n, .35, .004) * (.5 + .5 * np.sign(np.sin(2 * np.pi * 100 * t)))
        x = sat(mix(n, (crack, 1.0), (whip, .8), (sub, .7), (rails, .55), (fizz, .30)), 1.7)
        return through(mix(n, (x, 1), (clunk(r, .4 * w + .2), .18, .22)), r, .8 + .7 * w, .3, top=10500 - 2500 * w)


_rail("m", -16, 0, 90)
_rail("l", -13, 1, 130)


def _beam(size, loud, w, reach):
    word = dict(s="small", m="medium", l="large")[size]
    f0 = round(110 * (.5 ** w) * 2) / 2
    parts = [(1, 1.0), (2, .8), (3, .62), (4, .3), (5, .34), (7, .2), (9, .12), (12, .07)]
    kw = dict(voices=4, prio=4 + int(2 * w), jitter=0, reach=reach)

    def tone(ph):
        return sum(a * np.sin(2 * np.pi * (p * ph + p * p * .07)) for p, a in parts)

    @sfx(f"beam_{size}_rise", loud - 1, f"{word} beam lance lights: play as the beam starts, then the loop", **kw)
    def _(r, v):
        n = S(.38 + .2 * w)
        k = np.linspace(0, 1, n)
        ph = np.cumsum(f0 * (.35 + .65 * np.minimum(1, k * 1.25) ** .6)) / SR
        hiss = bp(noise(r, n), 1200, 6500) * k ** 1.5 * .35
        x = tone(ph) * np.minimum(1, k * 1.5) + hiss
        x = mix(n, (x, .55), (clunk(r, .3 + .5 * w), .8), (burst(r, n, 900, 5200, .05), .6))
        return fade(conv(x, hull_ir(r, .7 + .6 * w))[:n], .001, .09)

    @sfx(f"beam_{size}_loop", loud, f"{word} beam lance burning", loop=True, **kw)
    def _(r, v):
        n = S(2)
        k = np.arange(n) / SR
        wob = .010 * np.sin(2 * np.pi * 6 * k) + .006 * np.sin(2 * np.pi * 11 * k)
        x = tone(f0 * k + wob * 1.5) * (1 + .16 * np.sin(2 * np.pi * 25 * k) + .10 * np.sin(2 * np.pi * 9 * k))
        x += tone((f0 + .5) * k) * .5
        x += cnoise(r, n, band(1300, 6000, -.3)) * .35 * (1 + .7 * np.sin(2 * np.pi * f0 * k))
        x += cnoise(r, n, band(40, 160)) * .5
        return cconv(sat(x, 1.3), hull_ir(r, .7 + .6 * w))

    @sfx(f"beam_{size}_fall", loud - 2, f"{word} beam lance shuts off", **kw)
    def _(r, v):
        n = S(.55 + .5 * w)
        t = T(n)
        ph = np.cumsum(f0 * (.28 + .72 * np.exp(-t / (.13 + .1 * w)))) / SR
        x = tone(ph) * decay(n, .5 + .4 * w, .002)
        tickle = debris(r, n, 7, .16, (1600, 4200), (.02, .08), .05)
        return fade(through(mix(n, (x, .6), (burst(r, n, 700, 4500, .10), .4), (tickle, .10)), r, .7 + .5 * w, .25), .001)


_beam("s", -25, 0, 45)
_beam("m", -21.5, .5, 70)
_beam("l", -18, 1, 110)


def _shots(r, n, times, w, spread=.004):
    x = np.zeros(n)
    for at in times:
        m = S(.14 + .1 * w)
        f = (240 - 90 * w) * r.uniform(.94, 1.06)
        one = mix(m, (hp(noise(r, m), 1100) * decay(m, .016), .6), (thump(m, f * 2, f * .7, .008, .07 + .05 * w), 1.1), (bp(noise(r, m), 300, 2400) * decay(m, .05 + .03 * w), .8), (plate(r, m, 620 - 200 * w, 10, .05, .4), .12))
        i = S(at + r.uniform(0, spread))
        e = min(n, i + m)
        x[i:e] += one[:e - i] * r.uniform(.8, 1)
    return x


@sfx("pd_burst", -24, "small point defence: one burst of quick rounds", n=4, voices=4, prio=2, jitter=.05, reach=35, rev=True)
def _(r, v):
    n = S(.62)
    x = _shots(r, n, np.arange(9) / 27.0, 0)
    whirr, _f = spool(n, 90, 150, .06, (1, 3, 7), 1.0)
    return through(mix(n, (sat(x, 1.3), 1), (whirr * decay(n, .55, .01), .08), (debris(r, n, 6, .12, (2200, 5000), (.02, .06), .2), .10)), r, .5, .2)


@sfx("flak", -20, "medium point defence: two thuds and a shell bursting into fragments", n=3, voices=4, prio=3, jitter=.05, reach=55, rev=True)
def _(r, v):
    n = S(1.1)
    x = _shots(r, n, (0, .085), .9)
    pop = mix(S(.8), (blast(r, .05, S(.8)), .9), (debris(r, S(.8), 26, .10, (1200, 4800), (.02, .10), .01), .35))
    return through(mix(n, (sat(x, 1.4), 1), (pop, .75, .24)), r, .8, .25)


def _missile(size, loud, w, reach):
    @sfx(f"missile_{size}", loud, f"{dict(s='small', m='medium', l='large')[size]} missile leaves its rack: clamp, then burn", n=3, voices=5, prio=4, jitter=.05, reach=reach, rev=True)
    def _(r, v):
        n = S(1.1 + .7 * w)
        t = T(n)
        on = np.clip((t - .05) / .035, 0, 1)
        cut = 300 + (4200 - 1600 * w) * np.exp(-np.maximum(t - .05, 0) / (.28 + .2 * w))
        burn = swept_lp(noise(r, n), cut) * on * decay(n, 1.0 + .6 * w)
        rough = 1 + .5 * lp(noise(r, n), 70, 1) * 6
        low = bp(noise(r, n), 55 - 15 * w, 190 - 70 * w) * on * decay(n, .7 + .5 * w) * 3
        x = mix(n, (latch(r, 1100 - 400 * w), .6), (clunk(r, .15 + .4 * w), .7), (burn * np.clip(rough, .2, 2), 1), (bp(burn, 900 - 300 * w, 6500 - 1500 * w), 1.6), (low, .5), (thump(n, 180, 60 - 20 * w, .03, .2 + .2 * w), .5, .05))
        return through(sat(x, 1.2), r, .7 + .5 * w, .25)


_missile("s", -22, 0, 45)
_missile("m", -19.5, .5, 60)
_missile("l", -17, 1, 80)


@sfx("torpedo", -17, "torpedo leaves its tube: a hollow shove, then a slow heavy motor", n=2, voices=3, prio=6, jitter=.03, reach=90, rev=True)
def _(r, v):
    n = S(2.2)
    t = T(n)
    tube = modal(n, [58, 116, 176, 291, 408], [.5, .4, .3, .2, .15], [1, .7, .45, .3, .2], r)
    air = swept_lp(noise(r, n), 250 + 3200 * np.exp(-t / .09)) * decay(n, .4, .004)
    mot, _f = spool(n, 30, 74, .5, (1, 2, 3, 5, 7), .8)
    mot = mot * np.clip((t - .22) / .4, 0, 1) * np.clip((2.2 - t) / 1.6, 0, 1) ** 1.5 * (1 + .3 * np.sin(2 * np.pi * 17 * t))
    return through(mix(n, (clunk(r, .7), .9), (tube, .8, .03), (air, .7, .03), (mot, .28), (lp(noise(r, n), 500) * np.clip((t - .25) / .3, 0, 1) * np.clip((2.2 - t) / 1.8, 0, 1) ** 2, .5)), r, 1.3, .35)


@sfx("bomb_release", -21, "a bomb drops off its rack: shackles, slide, hollow bay", n=3, voices=4, prio=5, jitter=.04, reach=55, rev=True)
def _(r, v):
    n = S(1.1)
    sl = bp(noise(r, S(.3)), 220, 1500) * np.hanning(S(.3)) * (1 + .5 * np.sin(2 * np.pi * 38 * T(S(.3))))
    return through(mix(n, (latch(r, 700, .12), .9), (latch(r, 780, .12), .7, .07), (sl, .5, .09), (clunk(r, .6), .8, .30), (modal(n, [82, 165, 240], [.6, .4, .3], [1, .5, .3], r), .35, .3)), r, 1.2, .35)


@sfx("fighter_gun", -28, "a fighter's light gun: three quick taps", n=4, voices=4, prio=1, jitter=.07, reach=25)
def _(r, v):
    n = S(.36)
    return through(lp(_shots(r, n, (0, .055, .112), -.5), 7000), r, .4, .12)


@sfx("base_gun", -13, "a base's fixed gun: the biggest gun in the belt", n=2, voices=3, prio=8, jitter=.04, reach=140, rev=True)
def _(r, v):
    n = S(2.8)
    x = blast(r, .62, n)
    crack = hp(noise(r, n), 900) * decay(n, .04, .0004)
    x = sat(mix(n, (x, 1), (crack, .5), (thump(n, 110, 27, .06, 1.2), 1.2), (plate(r, n, 62, 30, 1.2, .5), .12)), 1.6)
    return through(mix(n, (x, 1), (clunk(r, .9), .30, .42), (clunk(r, .7), .22, .78), (latch(r, 620), .12, .8)), r, 1.8, .4, top=6500)


# ---- impacts ------------------------------------------------------------
@sfx("hit_shield", -21, "a shot stops on a shield: a dull bow of force and static crawling off", n=4, voices=5, prio=3, jitter=.07, reach=55, rev=True)
def _(r, v):
    n = S(.9)
    t = T(n)
    f = r.uniform(118, 140)
    bow = np.sin(2 * np.pi * np.cumsum(f * (.55 + .9 * np.exp(-t / .05))) / SR + 2.2 * np.exp(-t / .12) * np.sin(2 * np.pi * f * 1.51 * t)) * decay(n, .55, .002)
    glass = modal(n, f * np.array([5.1, 7.7, 9.3, 13.2, 17.9]), [.42, .3, .26, .16, .1], [.5, .45, .35, .25, .2], r) * (1 + .5 * np.sin(2 * np.pi * 31 * t))
    crk = np.zeros(n)
    for at in r.exponential(.11, 34):
        i = S(at)
        if i < n - 200:
            crk[i:i + 160] += r.normal(0, 1, 160) * np.linspace(1, 0, 160) ** 2 * np.exp(-at / .2)
    return through(mix(n, (bow, .8), (glass, .42), (bp(crk, 1300, 7000), 1.0), (burst(r, n, 200, 1500, .06), .3)), r, .7, .25)


@sfx("hit_armour", -19, "a shot stops on armour plate: hard, bright, short", n=4, voices=5, prio=4, jitter=.06, reach=60, rev=True)
def _(r, v):
    n = S(1.1)
    f = r.uniform(230, 330)
    x = mix(n, (burst(r, n, 1200, 9000, .018, .0002), .8), (plate(r, n, f * 1.5, 34, .95, .15, .4, 1.4), .34), (thump(n, 210, 78, .014, .16), .7), (burst(r, n, 300, 2200, .07), .6))
    return through(mix(n, (sat(x, 1.6), 1), (debris(r, n, 5, .12, (1800, 4600), (.03, .12), .05), .15)), r, .8, .25)


@sfx("hit_hull", -17.5, "a shot bites the hull: deep, with metal folding", n=4, voices=5, prio=5, jitter=.06, reach=65, rev=True)
def _(r, v):
    n = S(1.2)
    x = mix(n, (thump(n, 150, 46, .025, .38), 1.4), (burst(r, n, 150, 1900, .13), 1.0), (plate(r, n, r.uniform(100, 135), 30, .5, .5, .5), .16), (crunch(r, n, 34, .055, 300, 3200), .9))
    return through(sat(x, 1.8), r, 1.1, .3, top=6500)


@sfx("breach", -14.5, "a shot gets inside: the wall tears and the air goes", n=3, voices=3, prio=7, jitter=.04, reach=80, cap="[hull torn open{at}]", rev=True)
def _(r, v):
    n = S(2.7)
    t = T(n)
    f = np.interp(t, [0, .25, 2.7], [900, 2100, 520])
    air = noise(r, n)
    rush = (swept_lp(air, f * 1.8) - swept_lp(air, f * .5)) * np.clip((t - .06) / .12, 0, 1) * decay(n, 3.2)
    whis = np.sin(2 * np.pi * np.cumsum(f * .62 + 25 * lp(noise(r, n), 9, 1) * 40) / SR) * np.clip((t - .15) / .3, 0, 1) * decay(n, 2.4)
    x = mix(n, (blast(r, .3, n), .9), (crunch(r, n, 90, .11, 250, 4200), 1.1), (groan(r, S(.8), 95, 48, 130), .6, .08), (debris(r, n, 16, .30, (500, 3200), (.05, .3), .15), .22))
    return through(mix(n, (sat(x, 1.7), 1), (rush, .60), (whis, .06)), r, 1.3, .3)


@sfx("miss", -28, "a shot goes past", n=4, voices=3, prio=1, jitter=.10, reach=30)
def _(r, v):
    n = S(.7)
    k = np.linspace(-1, 1, n)
    pas = 1 / (1 + (k * 5.5) ** 2)
    f = 620 - 320 * np.tanh(k * 5)
    z = noise(r, n)
    x = (swept_lp(z, f * 2.2) - swept_lp(z, f * .55)) * pas
    hum = np.sin(2 * np.pi * np.cumsum(f * .32) / SR) * pas ** 1.4
    return fade(through(x + .35 * hum, r, .5, .12), .02, .05)


@sfx("hit_missile", -16, "a missile or torpedo bursts on a ship", n=3, voices=4, prio=6, jitter=.05, reach=80, rev=True)
def _(r, v):
    n = S(1.8)
    return through(mix(n, (blast(r, .4, n), 1), (crunch(r, n, 50, .09, 300, 3600, .01), .7), (plate(r, n, 88, 28, .6, .5), .10), (debris(r, n, 12, .22, (700, 3400), (.04, .2), .1), .2)), r, 1.1, .3)


@sfx("hit_bomb", -13, "a bomb goes off against a ship or base", n=2, voices=3, prio=7, jitter=.04, reach=110, rev=True)
def _(r, v):
    n = S(2.6)
    return through(mix(n, (blast(r, .7, n), 1), (crunch(r, n, 70, .14, 200, 2600, .02), .6), (groan(r, S(1.0), 70, 38, 90), .4, .25), (debris(r, n, 14, .4, (400, 2400), (.05, .3), .2), .18)), r, 1.5, .35)


@sfx("intercept", -23, "a missile is shot down short of its target", n=3, voices=3, prio=2, jitter=.06, reach=45)
def _(r, v):
    n = S(.9)
    return through(mix(n, (blast(r, .1, n), 1), (debris(r, n, 18, .12, (1500, 5000), (.02, .1), .02), .3)), r, .6, .2)


@sfx("hit_rock", -22, "a shot or a ship meets rock or ice", n=3, voices=3, prio=2, jitter=.08, reach=50)
def _(r, v):
    n = S(1.0)
    chips = crunch(r, n, 60, .10, 700, 4500, .01)
    return through(mix(n, (thump(n, 130, 62, .02, .18), 1.2), (burst(r, n, 180, 1300, .16), 1.1), (chips, .55)), r, .9, .15, bright=1500)


# ---- failures and repairs -----------------------------------------------
@sfx("shield_down", -17, "a shield side fails: breaker, then the field runs down", voices=2, prio=8, jitter=.02, reach=90, cap="[shield fails{at}]", rev=True)
def _(r, v):
    n = S(2.0)
    t = T(n)
    run, f = spool(n, 262, 41, .42, (1, 2, 3, 4, 6, 9), .75)
    flut = 1 + .7 * np.sin(2 * np.pi * np.cumsum(26 * np.exp(-t / .8) + 4) / SR)
    x = mix(n, (clunk(r, .55), 1), (burst(r, n, 900, 6500, .09), .6), (run * flut * decay(n, 1.7, .004), .42),
            (bp(noise(r, n), 1200, 5200) * decay(n, .8) * (flut > 1.25), .22))
    return through(x, r, 1.1, .35)


@sfx("shield_up", -22, "a shield side comes back", voices=2, prio=5, jitter=.02, reach=70, cap="[shield restored{at}]", rev=True)
def _(r, v):
    n = S(1.5)
    t = T(n)
    run, f = spool(n, 48, 196, .38, (1, 2, 3, 4, 6), 1.0)
    e = np.clip(t / .55, 0, 1) ** 1.3 * np.clip((1.5 - t) / .75, 0, 1) ** 1.2
    return through(mix(n, (clunk(r, .3), .6), (run * e, .5), (bp(noise(r, n), 900, 3800) * e ** 2, .12), (latch(r, 1000), .45, .62), (thump(n, 130, 65, .02, .2), .7, .62)), r, .9, .3)


@sfx("power_short", -19, "not enough power: contactor drops, hum sags, fans run down", voices=2, prio=7, jitter=.02, reach=80, cap="[power sags, lights dim]", rev=True)
def _(r, v):
    n = S(2.3)
    t = T(n)
    f = 100 * (1 - .52 * (1 - np.exp(-t / .5)))
    ph = 2 * np.pi * np.cumsum(f) / SR
    hum = (np.sin(ph) + .7 * np.sin(2 * ph) + .5 * np.sin(3 * ph) + .25 * np.sin(5 * ph)) * (1 + .35 * np.sin(2 * np.pi * 7.5 * t) * np.exp(-t / 1.2)) * decay(n, 3.4, .03)
    fan = bp(noise(r, n), 250, 1100) * np.exp(-t / .7)
    return through(mix(n, (clunk(r, .7), 1.1), (latch(r, 800), .4, .02), (hum, .34, .03), (fan, .4, .03), (clunk(r, .3), .4, .33)), r, 1.2, .35)


@sfx("power_back", -21, "power is restored: contactor in, hum climbs", voices=2, prio=6, jitter=.02, reach=70, cap="[power restored]", rev=True)
def _(r, v):
    n = S(1.8)
    t = T(n)
    f = 100 * (.5 + .5 * (1 - np.exp(-t / .25)))
    ph = 2 * np.pi * np.cumsum(f) / SR
    hum = (np.sin(ph) + .7 * np.sin(2 * ph) + .4 * np.sin(3 * ph) + .2 * np.sin(5 * ph)) * np.clip(t / .3, 0, 1) * np.clip((1.8 - t) / 1.2, 0, 1) ** 1.4
    fan = bp(noise(r, n), 300, 1500) * np.clip(t / .9, 0, 1) ** 1.5 * np.clip((1.8 - t) / .8, 0, 1)
    return through(mix(n, (clunk(r, .6), 1), (clunk(r, .45), .8, .14), (hum, .32, .14), (fan, .25, .1)), r, 1.1, .3)


def _ammo(size, loud, w, reach):
    word = dict(s="small", m="medium", l="large")[size]

    @sfx(f"ammo_explosion_{size}", loud, f"{word} ammo store goes up: blast, then rounds cooking off", n=2, voices=2, prio=9, jitter=.03, reach=reach, cap="[ammo store explodes{at}]", rev=True)
    def _(r, v):
        n = S(1.8 + 2.4 * w)
        x = [(blast(r, .35 + .65 * w, n), 1.2), (crunch(r, n, 60 + int(60 * w), .12 + .12 * w, 200, 3400, .02), .7)]
        at = .16
        for i in range(int(5 + 12 * w)):
            at += r.exponential(.075 + .05 * w) + .02
            m = S(.6)
            x.append((blast(r, r.uniform(0, .18), m), r.uniform(.2, .55) * np.exp(-at / (1.0 + w)), at))
        if w > .3:
            x.append((blast(r, .3 + .5 * w, n), .75, .30 + .2 * w))
        x += [(groan(r, S(1.0 + w), 74, 34, 84), .4, .4 + .3 * w), (debris(r, n, 14 + int(20 * w), .35 + .3 * w, (350, 3000), (.05, .35), .2), .2)]
        return through(sat(mix(n, *x), 1.5), r, 1.1 + .8 * w, .33)


_ammo("s", -14, 0, 90)
_ammo("m", -12.5, .5, 130)
_ammo("l", -11.5, 1, 180)


@sfx("fire_loop", -28, "a room is burning; one loop per ship is enough", loop=True, voices=4, prio=3, jitter=.03, reach=35, cap="[fire aboard]")
def _(r, v):
    n = S(6)
    x = cnoise(r, n, band(70, 420, -.4)) * cslow(r, n, 14, .35, 1) * .8
    x += cnoise(r, n, band(500, 2400, -.6)) * cslow(r, n, 22, .1, .6) * .4
    for _i in range(130):
        m = S(.03)
        cadd(x, bp(noise(r, m), 900, 6000, 1) * decay(m, r.uniform(.004, .02)), int(r.integers(0, n)), r.uniform(.1, 1) ** 2 * 3.2)
    for _i in range(9):
        cadd(x, thump(S(.2), 160, 70, .02, .12), int(r.integers(0, n)), r.uniform(.3, .8))
    return cconv(x, hull_ir(r, .9))


@sfx("fire_out", -27, "a fire is put out", voices=2, prio=2, reach=40, cap="[fire out]")
def _(r, v):
    n = S(1.2)
    z = noise(r, n)
    x = (swept_lp(z, 5200 * np.exp(-T(n) / .35) + 300) - .8 * lp(z, 300)) * decay(n, 1.1, .03)
    return through(x, r, .9, .25)


@sfx("computer_lost", -18, "the main computer dies: relays stutter, tone falls, silence", voices=2, prio=9, jitter=0, reach=100, cap="[main computer lost]", rev=True)
def _(r, v):
    n = S(2.3)
    t = T(n)
    run, f = spool(n, 392, 55, .55, (1, 2, 3), 1.3)
    hold = np.where(t < .16, 1, 0) + np.where((t > .21) & (t < .30), 1, 0) + np.where(t > .36, 1, 0)
    hold = lp(hold.astype(float), 200, 1)
    x = [(clunk(r, .5), 1), (burst(r, n, 1000, 7000, .07), .5), (run * hold * decay(n, 1.6), .40)]
    at = .05
    for i in range(15):
        at += .028 + .009 * i * r.uniform(.6, 1.4)
        x.append((tick(r, r.uniform(1100, 1900), .03), .75 - .03 * i, at))
    x.append((clunk(r, .6), .7, 1.42))
    return through(mix(n, *x), r, 1.1, .35)


@sfx("backup_on", -21, "the backup computer takes over: two relays, a smaller steady tone", voices=2, prio=8, jitter=0, reach=90, cap="[backup computer takes over]", rev=True)
def _(r, v):
    n = S(1.7)
    t = T(n)
    tone_, f = spool(n, 98, 146.83, .12, (1, 2, 3, 4), 1.2)
    e = np.clip((t - .2) / .12, 0, 1) * np.clip((1.7 - t) / .9, 0, 1) ** 1.3
    tk = [(tick(r, 1500, .03), .5, .34 + .09 * i) for i in range(5)]
    return through(mix(n, (clunk(r, .45), 1), (clunk(r, .35), .9, .17), (tone_ * e, .40), *tk), r, .9, .3)


@sfx("drifting", -20, "nothing is flying the ship: engines run down and the frame settles", voices=2, prio=8, jitter=.02, reach=100, cap="[ship is drifting]", rev=True)
def _(r, v):
    n = S(3.6)
    t = T(n)
    run, f = spool(n, 88, 19, 1.0, (1, 2, 3, 4, 6), .8)
    air = lp(noise(r, n), 420) * np.exp(-t / .9)
    return through(mix(n, (run * np.exp(-t / 1.5), .5), (air, .9), (groan(r, S(1.7), 62, 36, 105, .4), .55, 1.2), (clunk(r, .5), .4, 2.7)), r, 1.6, .45)


@sfx("weapon_silent", -23, "a weapon stops: dry click, click, servo sinks", voices=3, prio=6, jitter=.03, reach=60, cap="[weapon falls silent{at}]", rev=True)
def _(r, v):
    n = S(1.1)
    sv, f = spool(n, 180, 62, .22, (1, 2, 3, 7), 1.0)
    return through(mix(n, (latch(r, 900, .1), 1), (clunk(r, .1), .6), (latch(r, 860, .1), .9, .19), (clunk(r, .1), .5, .19), (sv * decay(n, .7, .02), .22, .32), (clunk(r, .35), .5, .74)), r, .8, .25)


@sfx("weapon_back", -26, "a weapon is working again", voices=2, prio=3, jitter=.03, reach=50, cap="[weapon back in action{at}]")
def _(r, v):
    n = S(.9)
    sv, f = spool(n, 70, 170, .15, (1, 2, 3, 7), 1.0)
    return through(mix(n, (sv * np.hanning(n), .3), (clunk(r, .3), .8, .4), (latch(r, 1050), .7, .45)), r, .7, .2)


@sfx("room_lost", -17, "a room is destroyed", n=3, voices=3, prio=6, jitter=.05, reach=70, cap="[room wrecked{at}]", rev=True)
def _(r, v):
    n = S(1.7)
    return through(sat(mix(n, (blast(r, .22, n), 1), (crunch(r, n, 80, .16, 220, 3000), 1), (plate(r, n, 118, 28, .5, .5), .14, .05), (debris(r, n, 18, .28, (500, 3600), (.04, .25), .1), .25)), 1.5), r, 1.1, .32)


@sfx("room_repaired", -28, "a room is mended", voices=2, prio=2, reach=40)
def _(r, v):
    n = S(.9)
    weld = bp(noise(r, S(.35)), 1500, 6000) * (np.sin(2 * np.pi * 50 * T(S(.35))) > 0) * np.hanning(S(.35))
    return through(mix(n, (weld, .3), (clunk(r, .25), .8, .38), (latch(r, 1200), .6, .47)), r, .7, .2)


@sfx("mount_lost", -17.5, "an outside part is torn off", n=2, voices=3, prio=6, jitter=.05, reach=75, cap="[outside part torn off{at}]", rev=True)
def _(r, v):
    n = S(1.9)
    return through(sat(mix(n, (blast(r, .18, n), .8), (groan(r, S(.6), 140, 70, 190), .8, .02), (crunch(r, n, 50, .1, 400, 4200), .8), (plate(r, n, 175, 30, .9, .35), .16, .42), (debris(r, n, 10, .3, (600, 2800), (.08, .4), .4), .3)), 1.4), r, 1.1, .3)


@sfx("plate_gone", -20, "an armour plate is knocked away", n=2, voices=3, prio=5, jitter=.06, reach=65, cap="[armour plate gone{at}]", rev=True)
def _(r, v):
    n = S(1.6)
    return through(mix(n, (thump(n, 170, 60, .02, .2), .6), (burst(r, n, 400, 5000, .05), .7), (plate(r, n, 260, 36, 1.5, .15, .4, 1.3), .42), (plate(r, n, 268, 30, .9, .15), .24, .23), (plate(r, n, 252, 30, .8, .15), .17, .39)), r, 1, .3)


def _breakup(size, loud, w, reach):
    word = dict(s="small", m="medium", l="large")[size]

    @sfx(f"breakup_{size}", loud, f"a {word} ship breaks up: frame groans, tears, goes", n=2 if size == "s" else 1, voices=2, prio=9, jitter=.03, reach=reach, cap="[ship breaks up]", rev=True)
    def _(r, v):
        n = S(2.9 + 3.6 * w)
        go = .35 + .85 * w
        f = 105 * (.45 ** w)
        x = [(groan(r, S(go + .5), f, f * .55, f * 1.5, .5), .9), (crunch(r, n, 60, go * .5, 250, 3000), .5),
             (blast(r, .4 + .6 * w, n), 1.4, go), (crunch(r, n, 120 + int(90 * w), .25 + .3 * w, 180, 3200, go), .9),
             (debris(r, n, 26 + int(30 * w), .5 + .6 * w, (260, 2800), (.06, .5), go + .1), .26),
             (groan(r, S(1.2 + 1.4 * w), f * .8, f * .35, f * 1.2, .5), .55, go + .45)]
        if w > .3:
            x += [(blast(r, .5, n), .9, go + .55), (groan(r, S(1.8), 50, 24, 60, .5), .6, go + 1.3)]
        if w > .8:
            x += [(blast(r, .85, n), 1.0, go + 1.25), (clunk(r, 1.0), .7, go + 2.4), (clunk(r, 1.0), .5, go + 3.1)]
        return through(sat(mix(n, *x), 1.5), r, 1.2 + .8 * w, .36)


_breakup("s", -14, 0, 100)
_breakup("m", -12.5, .5, 150)
_breakup("l", -11.5, 1, 210)


@sfx("base_walls_down", -11.5, "a base's walls give way", voices=1, prio=9, jitter=0, reach=220, cap="[base walls collapse]", rev=True)
def _(r, v):
    n = S(7)
    x = [(groan(r, S(1.8), 42, 24, 48, .5), 1.0), (blast(r, 1, n), 1.3, .9), (crunch(r, n, 260, .9, 140, 2200, .8), 1.0), (debris(r, n, 60, 1.1, (150, 1500), (.1, .7), 1.0), .3)]
    for i, at in enumerate((1.6, 2.15, 2.9, 3.35, 4.2)):
        x += [(clunk(r, 1.0), .95 - .12 * i, at), (blast(r, .5, S(2)), .6 - .08 * i, at)]
    return through(sat(mix(n, *x), 1.5), r, 2.1, .42, t60=2.4, bright=1800)


@sfx("base_gun_lost", -14, "a base gun is destroyed", voices=2, prio=7, reach=130, cap="[base gun destroyed]", rev=True)
def _(r, v):
    n = S(2.6)
    return through(sat(mix(n, (blast(r, .55, n), 1), (groan(r, S(.9), 80, 40, 85), .6, .1), (clunk(r, 1), .8, .7), (debris(r, n, 18, .4, (300, 2000), (.08, .4), .2), .25)), 1.4), r, 1.7, .36)


@sfx("capture_tick", -31, "once a second while a hauler holds a base", n=2, voices=1, prio=4, jitter=.01, reach=0, bus="Interface")
def _(r, v):
    n = S(.45)
    return through(mix(n, (clunk(r, .3), .7), (tick(r, 1000, .05), .6, .05)), r, .8, .25)


@sfx("capture_done", -19, "a base changes hands", voices=1, prio=8, jitter=0, reach=0, bus="Interface", cap="[base captured]")
def _(r, v):
    n = S(3)
    return wide(through(mix(n, (clunk(r, .9), 1), (clunk(r, .8), .8, .28), (latch(r, 700), .5, .42), *[(bar(S(2.3), f, 2.2, .35), .22, .5 + .11 * i) for i, f in enumerate((146.83, 220, 293.66, 440))]), r, 1.6, .42), r, .3)


@sfx("fighters_out", -22, "a hangar lets its fighters go", n=2, voices=2, prio=4, reach=65, cap="[fighters away]", rev=True)
def _(r, v):
    n = S(1.7)
    x = [(clunk(r, .5), .8)]
    for i in range(3):
        m = S(.7)
        z = noise(r, m)
        x.append(((swept_lp(z, 3600 * np.exp(-T(m) / .25) + 350) - .7 * lp(z, 250)) * decay(m, .7, .02), .7, .18 + .23 * i))
        x.append((clunk(r, .2), .5, .16 + .23 * i))
    return through(mix(n, *x), r, 1.2, .32)


@sfx("fighter_lost", -25, "a fighter is shot down", n=2, voices=3, prio=2, reach=40)
def _(r, v):
    n = S(.9)
    return through(mix(n, (blast(r, .02, n), 1), (crunch(r, n, 24, .06, 700, 4500), .8)), r, .5, .15)


@sfx("withdraw", -20, "a side breaks off and leaves", voices=1, prio=6, jitter=0, reach=110, cap="[squad withdraws]")
def _(r, v):
    n = S(2.4)
    t = T(n)
    run, f = spool(n, 40, 96, .7, (1, 2, 3, 4, 6), .8)
    e = np.clip(t / .8, 0, 1) ** 1.4 * np.clip((2.4 - t) / 1.4, 0, 1) ** 1.5
    return through(mix(n, (clunk(r, .4), .5), (run * e, .5), (lp(noise(r, n), 900) * e, .9)), r, 1.3, .35)


# ---- engines and places -------------------------------------------------
def _engine(size, loud, f0, w, reach):
    @sfx(f"engine_{size}_loop", loud, f"{dict(s='corvette and bomber', m='destroyer and hauler', l='cruiser and carrier')[size]} engine hum; pitch 0.8 to 1.15 with thrust", loop=True, voices=6, prio=2, jitter=.02, reach=reach)
    def _(r, v):
        n = S(4)
        x = sum(ctone(n, f0 * k + (.25 if k % 2 else 0), k * .21) / k ** (.85 + .1 * w) for k in (1, 2, 3, 4, 5, 6, 8, 10))
        x += .4 * sum(ctone(n, (f0 + .75) * k, k * .4) / k for k in (1, 2, 3))
        x *= 1 + .12 * ctone(n, 3.0) * cslow(r, n, 3, .3, 1)
        x += cnoise(r, n, band(f0 * 1.2, 380 - 120 * w, -.5)) * .8 * cslow(r, n, 10, .7, 1)
        x += cnoise(r, n, band(900, 3000, -.6)) * (.16 - .07 * w)
        x += .05 * ctone(n, f0 * 17.25) * cslow(r, n, 5, .2, 1)
        return cconv(x, hull_ir(r, 1 + .6 * w))


_engine("s", -30, 66, 0, 30)
_engine("m", -28, 47, .5, 45)
_engine("l", -26, 32.5, 1, 65)


@sfx("booster_loop", -24, "booster burning: harder and rougher than an engine", loop=True, voices=4, prio=3, jitter=.03, reach=50)
def _(r, v):
    n = S(4)
    x = cnoise(r, n, band(45, 700, -.5)) * (1 + .4 * cslow(r, n, 60, -1, 1)) + .3 * cnoise(r, n, band(900, 4200, -.5)) * cslow(r, n, 40, .5, 1)
    x += .4 * ctone(n, 58) + .2 * ctone(n, 87.25)
    return cconv(sat(x, 1.6), hull_ir(r, 1))


@sfx("rewind_loop", -31, "under the battle while it runs backwards", loop=True, voices=1, prio=5, jitter=0, reach=0, bus="Interface")
def _(r, v):
    n = S(2)
    x = np.zeros(n)
    for i in range(16):
        k = tick(r, 1250 if i % 4 else 900, .05)[::-1]
        cadd(x, k, S(i * .125), .7 if i % 4 else 1)
    x += .22 * (ctone(n, 73.5) + .6 * ctone(n, 147) + .3 * ctone(n, 220.5)) * (1 + .5 * ctone(n, 8))
    x += .14 * cnoise(r, n, band(400, 1800, -.4)) * (1 + .8 * ctone(n, 8, .25))
    return cconv(x, hull_ir(r, .8))


def _amb(id, loud, use, cap=""):
    def deco(fn):
        @sfx(f"amb_{id}", loud, use, bus="Ambience", loop=True, voices=1, prio=9, jitter=0, reach=0, cap=cap)
        def _(r, v):
            n = S(28)
            L, R = np.zeros(n), np.zeros(n)
            # what is always there: the ship's own air and frame, felt more than heard
            air = [cnoise(r, n, band(90, 500, -.9)) * cslow(r, n, 5, .7, 1) for _i in range(2)]
            hum = .20 * ctone(n, 36.7, .1) * cslow(r, n, 4, .5, 1) + .10 * ctone(n, 73.4, .3) * cslow(r, n, 6, .3, 1)

            def at(x, gain=1.0, pan=None):
                p = (r.uniform(-.8, .8) if pan is None else pan) * np.pi / 4 + np.pi / 4
                i = int(r.integers(0, n))
                cadd(L, x, i, 4.5 * gain * np.cos(p))
                cadd(R, x, i, 4.5 * gain * np.sin(p))
            pair = fn(r, n, at)
            L += .11 * air[0] + .5 * hum + pair[0]
            R += .11 * air[1] + .5 * hum + pair[1]
            ir = np.stack([room_ir(r, 2.2, 1800), room_ir(r, 2.2, 1800)], 1)
            x = np.stack([L, R], 1)
            return x + .55 * cconv(x, ir)
    return deco


def _two(r, n, b, lo, hi, cyc=5):
    return [cnoise(r, n, b) * cslow(r, n, cyc, lo, hi) for _i in range(2)]


@_amb("clear", -36, "clear space: quiet air, a rare tick of cooling metal")
def _(r, n, at):
    for _i in range(9):
        at(tick(r, r.uniform(900, 1500), .08), r.uniform(.10, .28))
    for _i in range(2):
        at(groan(r, S(1.6), 48, 40, 120, .2), .10)
    return _two(r, n, band(1800, 5000, -.8), 0, .02)


@_amb("dust", -32, "burning dust: hot grit running along the hull")
def _(r, n, at):
    a, b = _two(r, n, band(1100, 6500, -.35), .10, .34, 9), _two(r, n, band(60, 240, -.6), .3, .9, 7)
    for _i in range(170):
        m = S(.05)
        at(plate(r, m, r.uniform(1800, 4200), 6, .02, .2) * .2, r.uniform(.05, .5) ** 2 * 1.6)
    return [a[0] + b[0], a[1] + b[1]]


@_amb("rocks", -34, "dense rocks: slow heavy knocks, near and far")
def _(r, n, at):
    for _i in range(13):
        f = r.uniform(60, 120)
        m = S(1.2)
        at(lp(mix(m, (thump(m, f * 1.7, f, .03, .35), 1), (burst(r, m, 90, 700, .15), .8), (crunch(r, m, 18, .12, 300, 1500), .5)), r.uniform(350, 1300)), r.uniform(.15, .8))
    return _two(r, n, band(35, 130, -.5), .15, .7, 6)


@_amb("ice", -35, "ice ring: thin ringing and long cold creaks")
def _(r, n, at):
    for _i in range(16):
        f = r.uniform(1300, 3100)
        at(modal(S(2.2), [f, f * 1.51, f * 2.32], [1.9, 1.2, .7], [.5, .3, .2], r) * np.minimum(1, T(S(2.2)) / .02), r.uniform(.015, .06))
    for _i in range(7):
        at(hp(groan(r, S(r.uniform(.5, 1.3)), r.uniform(120, 260), r.uniform(80, 160), 900, .6), 400), r.uniform(.06, .18))
    hi = _two(r, n, band(2600, 5200, -.3), .0, .07, 8)
    sh = sum(ctone(n, f, f * .01) * cslow(r, n, 6, 0, 1) for f in (1174.7, 1760, 2349.3)) * .006
    return [hi[0] + sh, hi[1] + sh]


@_amb("giant", -32, "gas giant's edge: slow deep wind and a pull underfoot")
def _(r, n, at):
    out = []
    for _i in range(2):
        z = cnoise(r, n, band(30, 1400, -.7))
        c = cslow(r, n, 5, 0, 1)
        lows, mids = cnoise(r, n, band(28, 110, -.4)), z
        out.append(lows * (.5 + .7 * c) + mids * c ** 2 * .8)
    f = 55.0
    moan = sum(ctone(n, f * k, k * .1) / k * cslow(r, n, 4, 0, 1) for k in (1, 1.5, 2, 3)) * .22
    for _i in range(4):
        at(groan(r, S(2.4), 40, 30, 70, .3), .16)
    return [out[0] + moan, out[1] + moan]


@_amb("wreckfield", -34, "wreckfield: loose metal turning over, a frame creaking")
def _(r, n, at):
    for _i in range(12):
        at(lp(plate(r, S(1.6), r.uniform(120, 420), 24, r.uniform(.5, 1.3), .5), r.uniform(900, 2600)) * .3, r.uniform(.1, .6))
    for _i in range(8):
        at(groan(r, S(r.uniform(1, 2.4)), r.uniform(45, 95), r.uniform(30, 60), r.uniform(90, 240), .6), r.uniform(.10, .32))
    for _i in range(6):
        at(debris(r, S(1.2), 7, .25, (500, 2200), (.05, .3)), r.uniform(.05, .2))
    return _two(r, n, band(60, 260, -.5), .1, .45, 5)


@_amb("yard", -36, "the yard: a big quiet hall with work going on far away")
def _(r, n, at):
    for _i in range(9):
        at(lp(clunk(r, r.uniform(.2, .9)), r.uniform(500, 1600)), r.uniform(.15, .5))
    for _i in range(5):
        at(lp(plate(r, S(1.8), r.uniform(200, 500), 20, 1.4, .5), 1800) * .2, r.uniform(.2, .6))
    for _i in range(3):
        m = S(1.6)
        at(bp(noise(r, m), 1200, 3500) * (np.sin(2 * np.pi * 50 * T(m)) > 0) * np.hanning(m), .035)
    return _two(r, n, band(150, 700, -.8), .15, .4, 5)


# ---- map ----------------------------------------------------------------
MAP = dict(bus="Effects", reach=60)


@sfx("drone_launch", -25, "a scout drone is sent", voices=2, prio=4, **MAP)
def _(r, v):
    n = S(1.5)
    t = T(n)
    run, f = spool(n, 95, 310, .35, (1, 2, 3, 5), 1.1)
    e = np.clip((t - .08) / .15, 0, 1) * np.clip((1.5 - t) / 1.1, 0, 1) ** 1.8
    return through(mix(n, (latch(r, 1100), .7), (clunk(r, .2), .6), (run * e, .25), (bp(noise(r, n), 500, 3000) * e, .5)), r, .7, .25)


@sfx("mine", -14, "a squad runs onto a mine", n=2, voices=2, prio=8, cap="[mine goes off]", **MAP)
def _(r, v):
    n = S(2.4)
    return through(mix(n, (latch(r, 1200, .06), .6), (blast(r, .55, n), 1.2, .11), (plate(r, n, 75, 30, .9, .5), .13, .115), (debris(r, n, 14, .3, (400, 2600), (.05, .3), .25), .2)), r, 1.4, .35)


@sfx("mine_laid", -28, "a mine is laid", voices=2, prio=2, **MAP)
def _(r, v):
    n = S(.9)
    return through(mix(n, (clunk(r, .35), .35), (latch(r, 1000), 1, .16), (latch(r, 1300), 1, .30), (bar(n, 220, .5, .2), .35, .42)), r, .8, .25)


@sfx("contact", -20, "an enemy squad is seen: two strokes of the hull horn", voices=1, prio=8, jitter=0, cap="[contact alarm]", **MAP)
def _(r, v):
    n = S(1.9)
    x = np.zeros(n)
    for at, f, d in ((0, 146.83, .34), (.48, 174.61, .62)):
        m = S(d + .15)
        t = T(m)
        ph = f * t + .012 * np.sin(2 * np.pi * 6 * t)
        e = np.clip(t / .03, 0, 1) * np.clip((d + .15 - t) / .15, 0, 1)
        h = sum(np.sin(2 * np.pi * k * ph) * a for k, a in ((1, .8), (2, .7), (3, .75), (4, .4), (5, .35), (6, .16), (7, .12)))
        x[S(at):S(at) + m] += h * e * .35
        x[S(at):S(at) + S(.2)] += lp(noise(r, S(.2)), 900) * decay(S(.2), .05) * .4
    return through(sat(x, 1.3), r, 1.2, .4)


@sfx("battle_start", -13, "two squads meet: shutters slam, the frame booms", voices=1, prio=9, jitter=0, bus="Interface", reach=0, cap="[battle stations]")
def _(r, v):
    n = S(4.2)
    m = S(2.9)
    t = T(m)
    horn = sum(np.sin(2 * np.pi * k * f * t + k) * np.exp(-k * .32) for f in (73.42, 110.0, 146.83) for k in range(1, 9))
    horn *= np.clip(t / .5, 0, 1) ** 1.5 * np.clip((2.9 - t) / 1.3, 0, 1) ** 1.5
    x = mix(n, (clunk(r, .9), 1), (clunk(r, .95), 1, .24), (clunk(r, 1), 1.1, .48), (blast(r, .75, n), .9, .72), (plate(r, S(3), 55, 34, 2.2, .5), .16, .72), (horn, .17, .72))
    return wide(through(x, r, 1.9, .42), r, .3)


@sfx("hauler_load", -24, "stock or salvage goes aboard a hauler", n=2, voices=2, prio=4, **MAP)
def _(r, v):
    n = S(2.0)
    m = S(.8)
    winch = (np.sin(2 * np.pi * 62 * T(m)) + .5 * np.sin(2 * np.pi * 124 * T(m)) + .4 * bp(noise(r, m), 500, 1800) * (np.sin(2 * np.pi * 15.5 * T(m)) > 0)) * np.hanning(m) ** .4
    return through(mix(n, (latch(r, 800), .6), (winch, .28, .08), (clunk(r, .75), 1, .92), (clunk(r, .4), .45, 1.05), (debris(r, n, 6, .15, (500, 1800), (.05, .2), .95), .2)), r, 1.2, .32)


@sfx("order", -31, "an order is given to a squad", n=2, voices=2, prio=4, jitter=.02, **UI)
def _(r, v):
    n = S(.45)
    return through(mix(n, (tick(r, 1300, .04), .8), (clunk(r, .2), .7, .06)), r, .6, .2)


@sfx("ship_built", -21, "a ship leaves the slip", voices=1, prio=6, jitter=0, cap="[ship ready]", **UI)
def _(r, v):
    n = S(2.6)
    air = bp(noise(r, S(.9)), 700, 4200) * decay(S(.9), .8, .01)
    return through(mix(n, (clunk(r, .8), 1), (clunk(r, .6), .7, .2), (air, .16, .22), (bar(S(2), 220, 1.6, .3), .22, .4), (bar(S(2), 329.63, 1.6, .3), .18, .52)), r, 1.4, .38)


# ---- voices are text: a short call sign per speaker ---------------------
def _comm(id, use, fn, cap=""):
    @sfx(f"comm_{id}", -31, use, voices=1, prio=5, jitter=.03, n=3, cap=cap, **UI)
    def _(r, v):
        n = S(.75)
        sq = bp(noise(r, S(.035)), 1200, 4200) * np.hanning(S(.035))
        x = fn(r, v, n)
        e = np.nonzero(np.abs(x) > 1e-3 * np.abs(x).max())[0][-1] / SR
        x = mix(n, (sq, .30), (x, 1, .035), (sq, .22, min(.68, e + .05)))
        return conv(bp(x, 260, 3600), hull_ir(r, .4))[:n]


def _reed(f, d, a, wob=0.0):
    """One soft syllable from a small speaker. a = harmonic weights."""
    m = S(d)
    t = T(m)
    ph = f * t + wob * np.sin(2 * np.pi * 7 * t)
    return sum(w * np.sin(2 * np.pi * (k + 1) * ph) for k, w in enumerate(a)) * np.hanning(m) ** .5


_V = [(0, 1, 2), (1, 0, 2), (2, 0, 1)]
_comm("halyard", "Halyard speaker: clean, level, a fifth apart", lambda r, v, n: mix(n, *[(_reed((440, 659.3, 587.3)[_V[v][i]], .085, (1, .12, .05)), .7, .11 * i) for i in range(2 + v % 2)]))
_comm("ember", "Ember speaker: low, rough, clipped", lambda r, v, n: sat(mix(n, *[(_reed((174.6, 146.8, 196)[_V[v][i]], .10, (1, .8, .7, .5, .5, .4, .3), .02) * (1 + .5 * np.sin(2 * np.pi * 43 * T(S(.10)))), .8, .125 * i) for i in range(2 + (v + 1) % 2)]), 2))
_comm("yard", "your yard crew: warm intercom, a knock first", lambda r, v, n: mix(n, (tick(r, 900, .04), .6), *[(_reed((293.7, 349.2, 329.6)[_V[v][i]], .11, (1, .45, .2, .08)), .7, .05 + .12 * i) for i in range(2)]))
_comm("computer", "a ship's computer: relay ticks and one steady tone", lambda r, v, n: mix(n, *[(tick(r, 1900, .02), .5, .04 * i) for i in range(3)], (_reed((587.3, 523.3, 659.3)[v], .16, (1, .05)), .55, .13)))
_comm("foreman", "the Foreman: one low, unhurried tone over a bad line", lambda r, v, n: mix(n, (_reed((110, 103.8, 98)[v], .42, (1, .7, .6, .45, .3, .25, .15), .01), .7), (bp(noise(r, S(.45)), 500, 2600) * np.hanning(S(.45)), .09)))
_comm("hauler", "hauler crews and neutral folk: small tinny set", lambda r, v, n: mix(n, *[(_reed((392, 440, 349.2)[_V[v][i]] * (1 + .01 * i), .07, (1, .1, .5, .05, .3)), .6, .085 * i) for i in range(3)]))


# ---- render -------------------------------------------------------------
def balance(x, d, id):
    """Small speakers play nothing below 150 Hz. Hold the deep part to a share of what is heard, so weight
    adds to a sound and never is the sound; then lift the middle a little."""
    from synth import _kweight
    big = d["loud"] > -15
    want = .58 if big else .45
    if id.startswith(("amb_giant", "engine", "booster")):
        want = .5
    one = lambda y, f, k: signal.sosfilt(_sos(k, f, 1), np.concatenate([y, y]) if d["loop"] else y, axis=0)[-len(y):]
    if d["bus"] == "Effects" and not d["loop"]:
        x = x + .6 * one(x, 800, "high")
    for _i in range(8):
        y = _kweight(x if x.ndim == 1 else x.mean(1))
        P = np.abs(np.fft.rfft(y)) ** 2
        share = P[np.fft.rfftfreq(len(y), 1 / 48000) < 150].sum() / P.sum()
        if share <= want:
            break
        x = x - .30 * one(x, 170, "low")
    return x


def render(id, v):
    d = DEFS[id]
    r = rng_for(f"{id}/{v}")
    x = np.asarray(d["fn"](r, v), float)
    x = balance(x, d, id)
    if d["loop"]:
        # Filtered as a circle, so the loop still has no seam.
        F = sfft.rfft(x, axis=0)
        f = sfft.rfftfreq(len(x), 1 / SR)
        g = 1 / np.sqrt(1 + (24 / np.maximum(f, .01)) ** 6)
        x = sfft.irfft(F * (g if x.ndim == 1 else g[:, None]), len(x), axis=0)
        # Join at a quiet spot, where the encoder has least to get wrong.
        from scipy.ndimage import uniform_filter1d
        e = uniform_filter1d((x if x.ndim == 1 else x.mean(1)) ** 2, S(.12), mode="wrap")
        x = np.roll(x, -int(np.argmin(e)), axis=0)
    else:
        x = hp(x, 24)
        m = np.abs(x) if x.ndim == 1 else np.abs(x).max(1)
        last = np.nonzero(m > m.max() * db(-56))[0][-1]
        x = fade(x[: min(len(x), last + S(.03))], .0003, min(.06, last / SR * .2))
    meas = (lambda y: loud_int(np.concatenate([y, y]) if len(y) < S(3) else y)) if d["loop"] else loud_max
    ceil = db(min(-1.6, d["loud"] + 19))  # short ticks must not hide a sharp peak behind a low average
    for _i in range(5):
        x = x * db(np.clip(d["loud"] - meas(x), -80, 60))
        g = limit_gain(x, ceil, .0015, .05, d["loop"])
        x = x * (g if x.ndim == 1 else g[:, None])
    return x


def main(want):
    import time
    t0 = time.time()
    path = os.path.join(HERE, "sfx_table.json")
    table = json.load(open(path)) if want and os.path.exists(path) else {}
    for id, d in DEFS.items():
        if want and not any(id.startswith(w) for w in want):
            continue
        row = {k: d[k] for k in ("bus", "voices", "prio", "jitter", "reach", "cap", "loop", "use", "loud")}
        row["files"], row["peak"], row["got"], length = [], -99.0, [], 0
        for v in range(d["n"]):
            x = render(id, v)
            name = id if d["n"] == 1 else f"{id}_{v + 1}"
            p = os.path.join(OUT, "sfx", name + ".ogg")
            write_ogg(p, x, 5)
            y = read_ogg(p)
            tp = true_peak(y)
            if tp > -.8:  # the encoder can push peaks up a little
                write_ogg(p, x * db(-1.0 - tp), 5)
                y = read_ogg(p)
                tp = true_peak(y)
            row["files"].append(name)
            if d["loop"]:
                row["cut"] = round(edge_error(x, y), 1)
            row["peak"] = round(float(max(row["peak"], tp)), 1)
            row["got"].append(round(float(loud_int(np.concatenate([y, y])) if d["loop"] else loud_max(y)), 1))
            length = max(length, len(y) / SR)
            if v == 0 and d["rev"]:
                # Short, swelling into the moment itself.
                z = x[: S(.9)]
                z = fade(z, .0005, .4)[::-1]
                write_ogg(os.path.join(OUT, "sfx", id + "_rev.ogg"), z * db(-3), 4)
                row["rev"] = id + "_rev"
        row["len"] = round(length, 2)
        table[id] = row
        print(f"{id:22s} {row['len']:5.2f}s want {d['loud']:6.1f} got {row['got']} peak {row['peak']}", flush=True)
    save_json(path, {k: table[k] for k in DEFS if k in table})
    print(f"{time.time() - t0:.0f} s")


if __name__ == "__main__":
    main(sys.argv[1:])
