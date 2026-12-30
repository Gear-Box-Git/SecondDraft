"""Hull shells for all 12 hulls. Run: /opt/art/bin/python hulls.py [hull id ...]"""
import contextlib, json, os, sys
import numpy as np
import lib.plates as P
from lib.geo import *
from lib.plates import *
from lib.glb import Node, save, ROOT

CAT = json.load(open(os.path.join(ROOT, "data", "catalog.json")))
HULLS = {h["id"]: h for h in CAT["hulls"]}
# Every height in this file is in the rules' units, two a deck, like the catalogue. A deck is drawn only this much of that,
# or hulls of three and four decks stand as tall as they are long. `Models.RISE` in the game says the same.
RISE = .72
DRAWN = v(1, RISE, 1)


class LowGeo(Geo):
    """Takes places in the rules' units and draws them lower. What is round stays round: it is moved, not flattened."""
    rise = DRAWN

    def poly(s, p, *a, **k): super().poly(np.asarray(p, float) * s.rise, *a, **k)

    def lathe(s, o, *a, **k): super().lathe(np.asarray(o, float) * s.rise, *a, **k)

    def pipe(s, pts, *a, **k): super().pipe([np.asarray(p, float) * s.rise for p in pts], *a, **k)

    def cyl(s, a, b, *r, **k):
        a, b = np.asarray(a, float) * s.rise, np.asarray(b, float) * s.rise
        with s.whole(): super().cyl(a, b, *r, **k)

    @contextlib.contextmanager
    def whole(s):
        """Inside this, places are already as drawn."""
        was, s.rise = s.rise, v(1, 1, 1)
        try: yield
        finally: s.rise = was


def prof(top, bot, ws, wt=None, wb=None, yt=None, yb=None, tr=None):
    """Half section: flat top, shoulder, upper belt, service trench, lower belt, bilge, flat bottom."""
    wt = ws * .62 if wt is None else wt
    wb = ws * .62 if wb is None else wb
    yt = top - (ws - wt) * .95 if yt is None else yt
    yb = bot + (ws - wb) * .95 if yb is None else yb
    if tr is None:
        m = (yt + yb) / 2; tr = (m + .02, m - .02, .0)
    a, b, d = tr
    e = min(.12, (a - b) * .2)
    return [(top, wt), (yt, ws), (a, ws), (a - e, ws - d), (b + e, ws - d), (b, ws), (yb, ws), (bot, wb)]


SHO, UP, L1, TR, L2, LO, BIL = range(7)  # facet names


def enclosed(h, bodies):
    """Smallest gap between any deck corner and the skin; must be positive."""
    n = len(h["decks"]); worst = (9, None)
    for d, k in enumerate(h["decks"]):
        for i, w in enumerate(k["widths"]):
            x = i + k["offset"] - h["length"] / 2
            for xx in (x + 1e-3, x + 1 - 1e-3):
                for yy in (d * 2 - n + .01, d * 2 - n + .5, d * 2 - n + 1, d * 2 - n + 1.5, d * 2 - n + 1.99):
                    g = max(b.half(xx, yy) for b in bodies) - w / 2
                    if g < worst[0]: worst = (g, (round(xx, 1), round(yy, 1), k["name"]))
    return worst


def fit(h, st, clear=.07):
    """Push a hand-drawn loft out wherever a deck corner would poke through it."""
    b = Body(st); n = len(h["decks"]); moved = 0
    for _ in range(60):
        bad = False
        for d, k in enumerate(h["decks"]):
            for i, w in enumerate(k["widths"]):
                x = i + k["offset"] - h["length"] / 2
                for xx in (x + 1e-3, x + .5, x + 1 - 1e-3):
                    for yy in (d * 2 - n + .001, d * 2 - n + .5, d * 2 - n + 1, d * 2 - n + 1.5, d * 2 - n + 1.999):
                        gap = b.half(xx, yy) - w / 2 - clear
                        if gap >= -1e-4: continue
                        bad = True
                        j = max(1, min(len(b.st) - 1, next(i for i, z in enumerate(b.st) if z[0] >= xx)))
                        for q in (b.st[j - 1][1], b.st[j][1]):
                            if q[0][0] < yy + .1: q[0][0] = yy + .12
                            if q[-1][0] > yy - .1: q[-1][0] = yy - .12
                            a = int(np.searchsorted(-q[:, 0], -yy))
                            for m in {max(0, a - 1), min(len(q) - 1, a)}:
                                q[m][1] += max(.01, -gap * .6 if gap > -5 else .05); moved = max(moved, -gap)
        if not bad: break
    return [(x, q) for x, q in b.st]


# Four kinds of surface, so a hull has calm places and busy ones: big quiet plates on top, one deep row (two on capital
# ships) of armour blocks down each side, a dark trench of works between the rows, and a dark belly.
CALM = dict(row_h=1.7, lens=(2.4, 4.8), th=(.05, .09), gap=.03, ch=.025, p_split=0, p_slot=.05, p_vent=.07, p_hatch=.09, p_win=0, p_box=.05, p_open=.03, p_recess=.05, p_alt=.14)
SHOULD = {**CALM, 'rows': 1, 'lens': (2.0, 4.2), 'th': (.07, .10), 'p_win': .07}
BLOCK = dict(row_h=1.5, lens=(1.05, 1.5), th=(.24, .36), ch=.05, gap=.13, p_split=0, p_recess=.10, p_slot=.46, p_vent=.09, p_hatch=.05, p_win=.12, p_box=0, p_open=.04, p_alt=.2, slot=(.36, .17), blocks=True)
SMALL = {**BLOCK, 'lens': (.8, 1.15), 'th': (.17, .25), 'gap': .10, 'slot': (.28, .14)}
CIT = {**BLOCK, 'row_h': 1.15, 'lens': (1.2, 1.75), 'th': (.26, .40), 'p_win': .16}
TRENCH = dict(p_open=.16, p_win=.40, p_lamp=.06, p_vent=.10, p_slot=.05, cls=GUNMETAL, alt=PAINT2, p_alt=.35, th=(.03, .08), rows=1, lens=(.6, 1.6), p_split=0)
LIP = dict(rows=1, lens=(2.5, 5), th=(.03, .05), p_open=0, p_split=0, p_recess=0, p_slot=0, p_vent=0, p_hatch=0, p_win=0)
BILGE = {**CALM, 'rows': 1, 'cls': PAINT2, 'alt': GUNMETAL, 'p_alt': .2, 'th': (.06, .12)}
KEEL = {**CALM, 'cls': PAINT2, 'alt': GUNMETAL, 'p_alt': .3, 'row_h': 1.5, 'th': (.06, .12)}
STY = {'top': CALM, SHO: SHOULD, UP: BLOCK, L1: LIP, TR: TRENCH, L2: LIP, LO: BLOCK, BIL: BILGE, 'bot': KEEL}
FINE = {**STY, UP: SMALL, LO: SMALL}
HEAVY = {**STY, UP: CIT, LO: CIT}


class Ship:
    capture = None

    def __init__(s, hid, low=False):
        s.h = HULLS[hid]; s.id = hid; s.low = low
        P.LOW = low
        s.g = LowGeo(sum(map(ord, hid)))
        s.engines = []; s.bodies = []; s.nodes = []
        s.pads = [(np.array(m["pos"]), m["face"], m["size"]) for m in s.h["mounts"]]
        s.H = float(len(s.h["decks"]))

    def clear(s, c, extra=.1):
        """True where a mount plinth or its part will sit, so plating is left out."""
        for p, f, z in s.pads:
            r = MOUNT_R[z] + extra
            d = (c - p) * DRAWN; n = FACE_N[f]
            if abs(d @ n) < 1.2:
                d = d - n * (d @ n)
                if abs(d[0]) < r * .75 and np.abs(d[1:]).max() < r * .75: return True
        return False

    def body(s, st, sty=None, main=True, caps=(True, True), steps=True, ribs=True, segs=None, lips=.055, base=None):
        b = Body(fit(s.h, st) if main else st); g = s.g
        if main: s.bodies.append(b)
        b.shell(g, caps=caps)
        S = {**(base or STY), **(sty or {})}
        S = {k: (None if o is None else {'skip': s.clear, **o}) for k, o in S.items()}
        b.clad(g, S, segs)
        if main and lips: b.chines(g, (2, 5), lips, lift=.09)
        if steps:
            for i in range(len(b.st) - 1):
                if b.st[i + 1][0] - b.st[i][0] < 1e-4:
                    for q in b.step(i):
                        plating(g, q, rows=1, lens=(.9, 1.8), th=(.06, .12), p_open=.0, p_win=0, p_split=0, cls=PAINT2, alt=GUNMETAL)
        if not s.low and ribs and main:
            n = s.h["length"]
            b.ribs(g, [x - n / 2 for x in range(0, n + 1)])
        return b

    def mounts(s):
        with s.g.whole():
            for p, f, z in s.pads: mount_pad(s.g, p * DRAWN, f, z, depth=.55, n=10 if s.low else None)

    def frames(s, b, xs, w=.34, t=.30, cls=PAINT):
        """Heavy external frames on the flanks, standing between the mounts."""
        for x in xs: b.collar(s.g, x - w / 2, w, t, cls, only=(SHO, UP, LO, BIL))

    def bells(s, pts):
        """pts: (x of exit plane, y, z, radius)."""
        for x, y, z, r in pts:
            y *= RISE
            with s.g.whole(): bell(s.g, (x, y, z), r, n=10 if s.low else 16)
            s.engines.append((x, y, z, r))

    def stripe(s, b, i, facet, w0=.0, w1=1.0, u0=0, u1=1, th=.23, sides=(1, -1), cls=ACCENT):
        """Livery flash: one long coloured plate on a facet."""
        for sd in sides:
            q = b.facet(i, facet, sd)
            if sd < 0: a, c = 1 - w1, 1 - w0
            else: a, c = w0, w1
            s.g.slab(cell(q, u0, u1, a, c), th, .02, cls)

    def done(s, rays=14):
        g = s.g
        if Ship.capture is not None:  # another script wants the bare geometry
            Ship.capture.append(s); return
        gap, where = enclosed(s.h, s.bodies)
        if not s.low: print(f"{s.id}: tightest deck corner {gap:.2f} at {where}")
        assert gap > 0, (s.id, gap, where)
        P = np.concatenate([f[0] for f in g.f]); lo, hi = P.min(0), P.max(0); box = s.h["body"]
        # The rules steer ships round this box, so nothing may be drawn outside it.
        assert (lo > np.array(box["low"]) - .15).all() and (hi < np.array(box["high"]) + .15).all(), (s.id, "leaves the room it has to fly in", lo, hi, box)
        if not s.low: print(f"{s.id}: {hi[0] - lo[0]:.1f} long, {hi[1] - lo[1]:.1f} high with masts, {hi[2] - lo[2]:.1f} wide")
        g.bake_ao(rays=rays if not s.low else 10, dist=1.5)
        kids = [Node(f"engine_{i + 1}", pos=e[:3], scale=e[3]) for i, e in enumerate(s.engines)]
        kids += [Node("mount_" + m["id"], pos=np.array(m["pos"]) * DRAWN) for m in s.h["mounts"]]
        n = save(f"hulls/{s.id}" + ("_low" if s.low else ""), Node("shell", g, kids=kids))
        assert n <= (13000 if s.low else 40000), (s.id, n, "over the triangle budget")


def fin(s, root, tip, th=.22, cls=PAINT, sides=(1, -1), edge=True):
    """Flat armoured fin between two chords, each ((x aft, x fore), y, z)."""
    g = s.g
    (a0, a1), ay, az = root; (b0, b1), by, bz = tip
    for sd in sides:
        A0, A1, B0, B1 = v(a0, ay, az * sd), v(a1, ay, az * sd), v(b0, by, bz * sd), v(b1, by, bz * sd)
        n = unit(np.cross(A1 - A0, B0 - A0)) * th / 2
        q = np.array([A0, A1, B1, B0])
        m = q.mean(0)
        core = [q * 1.0]
        for k in (1, -1):
            f = np.array([A0 + n * k, A1 + n * k, B1 + n * k * .45, B0 + n * k * .45])
            if newell(f) @ (n * k) < 0: f = f[::-1]
            g.poly(f, STRUCT)
            r = f if abs(unit(f[1] - f[0])[0]) > .5 else np.roll(f, -1, 0)
            if not s.low: plating(g, r, row_h=1.3, lens=(1.3, 2.6), th=(.03, .06), p_open=0, p_win=0, p_box=0, p_split=0, p_recess=.05, cls=cls)
            else: g.slab(r, .03, 0, cls)
        for a, b, w in ((A0, B0, .0), (A1, B1, .07), (B0, B1, .05)):
            g.beam(a, b, th * (1.15 if w == .07 else .8) , th * .8, PAINT2 if w != .05 else ACCENT, up=unit(n), ch=.03)


def container(g, c, size, cls, low=False, light=False):
    """Freight box with ribbed sides."""
    c = np.asarray(c, float); lx, ly, lz = size
    if low:
        g.block(c, size, cls, 0); return
    g.block(c, (lx - .06, ly - .06, lz - .06), cls, 0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            g.block(c + v(sx * (lx / 2 - .035), 0, sz * (lz / 2 - .035)), (.07, ly, .07), GUNMETAL, 0)
        for sy in (1,) if light else (-1, 1):
            g.beam(c + v(sx * (lx / 2 - .035), sy * (ly / 2 - .035), -lz / 2), c + v(sx * (lx / 2 - .035), sy * (ly / 2 - .035), lz / 2), .06, cls=GUNMETAL, caps=False)
    for sz in (-1, 1):
        for sy in (1,) if light else (-1, 1):
            g.beam(c + v(-lx / 2, sy * (ly / 2 - .035), sz * (lz / 2 - .035)), c + v(lx / 2, sy * (ly / 2 - .035), sz * (lz / 2 - .035)), .06, cls=GUNMETAL, caps=False)
        k = max(3, int(lx / .22))
        if light and sz * c[2] < 0 and abs(c[2]) > .3: continue  # that side faces the ship
        for i in range(k):
            x = -lx / 2 + .1 + (lx - .2) * (i + .5) / k
            g.slab(rect(c + v(x, 0, sz * (lz / 2 - .03)), X * sz, Y, (lx - .2) / k * .5, ly - .16), .03, 0, cls)
    for i in range(max(2, int(lx / .3))):
        k = max(2, int(lx / .3)); x = -lx / 2 + .1 + (lx - .2) * (i + .5) / k
        g.slab(rect(c + v(x, ly / 2 - .03, 0), X, -Z, .1, lz - .16), .03, 0, cls)


def bomb_drum(g, c, r=.36, L=.8, n=14):
    c = np.asarray(c, float)
    g.lathe(c - X * L / 2, X, [(0, 0), (0, r * .8), (.05, r), (L * .3, r), (L * .3, r * 1.06), (L * .38, r * 1.06), (L * .38, r), (L * .72, r), (L * .72, r * 1.06), (L * .8, r * 1.06), (L * .8, r), (L - .06, r), (L, r * .7), (L, 0)], n, YELLOW,
            edge=[0, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0, 1, 0])


def runway(g, x0, x1, z0, z1, y, th=.4, low=False, overhang=.35):
    """Flight deck: armoured slab with plank plating, centre marks, edge lamps and trusses beneath."""
    sg = 1 if z1 > 0 else -1
    p = np.array([v(x0, y - th, max(z0, z1)), v(x1 - 1.2, y - th, max(z0, z1)), v(x1, y - th, max(z0, z1) - .9), v(x1, y - th, min(z0, z1) + .9), v(x1 - 1.2, y - th, min(z0, z1)), v(x0, y - th, min(z0, z1))])
    t = g.slab(p, th, .06, PAINT2); g.poly(p[::-1], STRUCT)
    zc = (z0 + z1) / 2; w = abs(z1 - z0)
    q = np.array([v(x0 + .15, y, zc + w * .42), v(x1 - 1.3, y, zc + w * .42), v(x1 - 1.3, y, zc - w * .42), v(x0 + .15, y, zc - w * .42)])
    plating(g, q, row_h=1.2, lens=(1.8, 3.6), th=(.02, .035), p_open=0, p_split=0, p_win=0, p_box=0, p_vent=0, p_slot=.04, p_hatch=0, p_recess=0, cls=PAINT2, alt=GUNMETAL)
    n = int((x1 - x0) / .9)
    for i in range(n):
        x = x0 + .6 + i * .9
        g.slab(rect(v(x, y + .03, zc), X, -Z, .5, .09), .015, .004, PAINT)
        for sd in (1, -1):
            g.block((x, y + .03, zc + sd * w * .46), (.12, .05, .06), LAMP, 0)
    for sd in (1, -1):
        g.beam(v(x0 + .2, y + .035, zc + sd * w * .30), v(x1 - 1.6, y + .035, zc + sd * w * .30), .07, .02, ACCENT)
    return t


def bay(g, c, sd, w, h, low=False, depth=.45):
    """Launch bay: a lit slot in the ship's side with a heavy frame. c lies on the skin."""
    c = np.asarray(c, float)
    p = rect(c, X * sd, Y, w, h, .1)
    t = g.slab(p, .24, .04, PAINT, top=False)
    i = inset(t, .13); n = Z * sd
    for a in range(len(t)):
        b = (a + 1) % len(t)
        g.poly([t[a], t[b], i[b], i[a]], PAINT, 0)
        g.poly([i[a], i[b], i[b] - n * .2, i[a] - n * .2], PAINT2, 0, ao=.7)
    g.poly(i - n * .2, WINWALL if False else GUNMETAL, 0, ao=.7)
    # inside: light panels overhead, a bright back wall broken by frames, a sill lamp
    k = max(2, int(w / .3)); iw = w - .32
    for a in range(k):
        x = (a - (k - 1) / 2) * iw / k
        g.poly(rect(c + X * sd * x + Y * h * .10 + n * .07, X * sd, Y, iw / k * .78, h * .40), WINDOW, 0, rnd=.75 + .2 * (a % 2))
        g.slab(rect(c + X * sd * x - Y * h * .25 + n * .05, X * sd, Y, iw / k * .86, h * .20), .03, .01, PAINT2)
    g.poly(rect(c - Y * (h * .5 - .17) + n * .1, X * sd, Y, iw, .03), LAMP, 0)


def deckhouse(s, x0, x1, y0, y1, w0, w1, ra=.3, rf=.8, z=0.0, cls=PAINT, side=None, top=None, both=True):
    """A long low house with raked ends. w0, w1: half widths at foot and roof. With z it stands off the middle, on both sides."""
    g = s.g
    side = {**CALM, 'rows': 1, 'lens': (1.0, 2.2), 'p_win': .3, 'p_open': 0, **(side or {})}
    top = {**CALM, 'p_open': 0, **(top or {})}
    for c in ((z, -z) if z and both else (z,)):
        A = [v(x0, y0, c + w0), v(x1, y0, c + w0), v(x1, y0, c - w0), v(x0, y0, c - w0)]
        B = [v(x0 + ra, y1, c + w1), v(x1 - rf, y1, c + w1), v(x1 - rf, y1, c - w1), v(x0 + ra, y1, c - w1)]
        for q, st in (([A[0], A[1], B[1], B[0]], side), ([A[2], A[3], B[3], B[2]], side), ([A[1], A[2], B[2], B[1]], side), ([A[3], A[0], B[0], B[3]], side), (B, top)):
            q = np.array(q)
            if min(np.linalg.norm(q[1] - q[0]), np.linalg.norm(q[2] - q[3])) < .02: continue
            g.poly(q, STRUCT)
            plating(g, q, **{**st, 'cls': cls})


def ridge(s, a, b, w=.5, h=.3, cls=PAINT, z=0.0):
    """A straight raised rib, for the long lines on a prow or a back."""
    for sd in ((1, -1) if z else (1,)):
        m = v(0, 0, z * sd); s.g.beam(np.array(a, float) + m, np.array(b, float) + m, w, h, cls, ch=min(w, h) * .22)


def nacelle(s, x0, x1, y, z, r, bell_r=None, nose=.35, cls=PAINT):
    """An engine in its own casing. x1 is the nose, x0 the skirt; the bell goes behind."""
    g = s.g; n = 10 if s.low else 16; L = x1 - x0; bell_r = bell_r or r * .8
    y0, y = y, y * RISE
    with g.whole():
        g.lathe((x0, y, z), X, [(0, r * .55), (0, r * .9), (L * .06, r), (L * .30, r), (L * .30, r * 1.07), (L * .38, r * 1.07), (L * .38, r), (L * (1 - nose), r), (L * .93, r * .62), (L, r * .5), (L, 0)], n,
                [GUNMETAL, cls, cls, cls, PAINT2, cls, cls, cls, GUNMETAL, GUNMETAL], edge=[0, 1, 0, 0, 1, 0, 0, 0, 1, 0], crease=20)
        if not s.low:
            for t in (.5, .62): g.torus((x0 + L * t, y, z), X, r * 1.0, .03, n, 4, GUNMETAL)
            for a in (.12, .38, .62, .88):
                e = Y * math.cos(a * math.tau) + Z * math.sin(a * math.tau)
                g.beam(v(x0 + L * .4, y, z) + e * r * 1.0, v(x0 + L * .62, y, z) + e * r * 1.0, r * .3, .06, PAINT2, up=e, ch=.02)
    s.bells([(x0 - bell_r * 1.25, y0, z, bell_r)])


def bowcap(s, x, y, w, h, L=.7, cls=PAINT2, taper=.12):
    """The solid block that ends a prow."""
    g = s.g
    p = rect(v(x, y, 0), -Z, Y, w, h, min(w, h) * .14)
    t = g.slab(p, L, .05, cls, taper=taper)
    if not s.low: slot(g, rect(t.mean(0), -Z, Y, w * .7, h * .7), w * .42, h * .12, cls=cls)


def corvette_wren(low):
    """The small one: a stub of a hull slung between two big engines, and a chisel nose."""
    s = Ship("corvette_wren", low); g = s.g
    T = (.62, -.62, .2)
    b = s.body([
        (-5.6, prof(1.5, -1.0, 1.0, .6, .6, tr=(.4, -.3, .06))),
        (-3.75, prof(2.45, -2.3, 2.1, 1.4, 1.4, tr=T)),
        (-3.2, prof(2.52, -2.5, 2.5, 1.75, 1.7, tr=T)),
        (1.7, prof(2.5, -2.5, 2.5, 1.7, 1.7, tr=T)),
        (1.7, prof(2.3, -2.4, 1.6, 1.0, 1.1, 1.7, -1.8, tr=(.5, -.5, .12))),
        (3.58, prof(2.15, -2.25, 1.5, .85, .9, 1.5, -1.6, tr=(.4, -.5, .1))),
        (3.58, prof(1.0, -1.5, 1.35, .9, .9, .65, -1.1, tr=(.15, -.5, .1))),
        (8.6, prof(.35, -.95, .6, .4, .4, .1, -.75, tr=(-.1, -.45, .06))),
    ], base=FINE)
    b.chines(g, (1, 6), .05); b.collar(g, 1.35, .35, .14)
    bowcap(s, 8.55, -.3, 1.25, 1.35, .6)
    s.stripe(b, 2, SHO, .25, .75, .08, .34, th=.13); b.collar(g, 5.7, .22, .10, ACCENT)
    ridge(s, (3.4, 1.12, 0), (8.0, .55, 0), .5, .26)
    s.mounts()
    tower(g, (-1.45, 2.55, 0), (1.9, .85, 1.7), rake=.7, tiers=1, mast_h=1.3)
    for sd in (1, -1):
        nacelle(s, -8.4, -3.1, .25, sd * 2.35, .95)
        g.beam((-5.6, .25, sd * .6), (-5.6, .25, sd * 1.7), 1.5, .5, PAINT2, ch=.08)
        # small swept keel fins under each engine
        g.hexa([v(-7.6, -.5, sd * 2.6), v(-5.2, -.5, sd * 2.6), v(-5.2, -.5, sd * 2.4), v(-7.6, -.5, sd * 2.4)][::-sd], [v(-8.6, -2.1, sd * 3.5), v(-7.5, -2.1, sd * 3.5), v(-7.5, -2.1, sd * 3.4), v(-8.6, -2.1, sd * 3.4)][::-sd], PAINT, .02)
        g.cyl((2.2, -1.0, sd * 1.55), (4.8, -1.0, sd * 1.25), .13, 8, GUNMETAL, ch=.02); g.cyl((4.8, -1.0, sd * 1.25), (6.2, -.9, sd * 1.12), .06, 6, STEEL)
        whip(g, (-3.4, 2.4, sd * .9), v(-.3, 1, sd * .2), 1.1)
    s.done()


def corvette_dart(low):
    """All needle: one great engine, a lance of a nose, broad swept tail planes."""
    s = Ship("corvette_dart", low); g = s.g
    T = (.6, -.6, .18)
    b = s.body([
        (-6.8, prof(1.6, -1.2, 1.5, .9, .9, tr=(.5, -.4, .1))),
        (-4.7, prof(2.45, -2.0, 2.3, 1.6, 1.5, tr=T)),
        (-3.6, prof(2.52, -2.45, 2.5, 1.75, 1.7, tr=T)),
        (-.4, prof(2.52, -2.5, 2.5, 1.7, 1.7, tr=T)),
        (.62, prof(2.3, -2.4, 2.1, 1.1, 1.5, 1.5, -1.8, tr=(.45, -.45, .1))),
        (2.6, prof(2.0, -2.3, 1.45, .75, .9, 1.4, -1.7, tr=(.35, -.5, .1))),
        (4.7, prof(1.4, -2.1, 1.15, .6, .7, .8, -1.5, tr=(.1, -.5, .08))),
        (12.6, prof(.05, -.75, .22, .13, .13, -.1, -.6, tr=(-.25, -.42, .02))),
    ], base=FINE)
    b.chines(g, (1, 6), .05); b.collar(g, -.7, .3, .12)
    s.stripe(b, 2, SHO, .25, .75, .1, .6, th=.13); b.collar(g, 7.6, .22, .08, ACCENT); b.collar(g, 8.2, .10, .08, ACCENT)
    g.cyl((12.5, -.35, 0), (15.2, -.35, 0), .07, 6, STEEL, r1=.03)
    s.mounts()
    tower(g, (.75, 2.42, 0), (1.7, .75, 1.3), rake=.9, tiers=1, mast_h=0)
    mast(g, (-3.4, 2.5, .9), 1.5, .04)
    fin(s, ((-6.4, -2.6), -.9, 2.1), ((-9.6, -7.9), -1.5, 6.4), .2)
    fin(s, ((-6.6, -4.4), 1.9, .7), ((-9.2, -8.0), 4.3, 1.1), .16)
    ridge(s, (2.0, -1.0, 0), (7.4, -.62, 0), .22, .3, PAINT2, z=1.25)
    for sd in (1, -1): whip(g, (4.2, 1.5, sd * .3), v(.2, 1, sd * .3), .8)
    s.bells([(-9.0, .2, 0, 1.25), (-7.6, .2, 1.45, .42), (-7.6, .2, -1.45, .42)])
    s.done()


def bomber_anvil(low):
    """A hammerhead: short neck, a wide flat anvil of a bow, bombs hung in the open below."""
    s = Ship("bomber_anvil", low); g = s.g
    T = (.7, -.7, .25)
    b = s.body([
        (-7.4, prof(1.7, -1.5, 2.0, 1.3, 1.3, tr=(.5, -.5, .1))),
        (-5.6, prof(2.2, -2.2, 2.5, 1.7, 1.7, tr=(.6, -.6, .15))),
        (-5.6, prof(2.5, -2.5, 2.95, 2.1, 2.1, tr=T)),
        (1.65, prof(2.52, -2.58, 3.06, 2.1, 2.3, tr=T)),
        (1.65, prof(2.35, -2.45, 2.1, 1.3, 1.5, 1.7, -1.8, tr=(.5, -.6, .15))),
        (4.6, prof(2.1, -2.3, 1.8, 1.0, 1.1, 1.4, -1.6, tr=(.4, -.6, .1))),
        (6.4, prof(1.1, -1.7, 1.5, .9, .9, .6, -1.2, tr=(.1, -.6, .06))),
    ])
    b.chines(g, (1, 6), .06); b.collar(g, 1.25, .38, .17)
    s.stripe(b, 2, SHO, .25, .75, .06, .4, th=.14)
    # the anvil
    K = {**STY, UP: {**SMALL, 'rows': 1}, LO: {**SMALL, 'rows': 1}, 'top': {**CALM, 'rows': 2, 'lens': (1.0, 1.9)}}
    h = Body([(4.7, prof(.75, -1.35, 2.9, 2.4, 2.4, tr=(-.1, -.5, .1))), (5.4, prof(1.0, -1.65, 5.0, 4.5, 4.5, tr=(-.1, -.5, .1))), (7.6, prof(.75, -1.55, 5.0, 4.6, 4.6, tr=(-.15, -.55, .1))), (9.3, prof(.15, -1.2, 3.4, 3.1, 3.1, tr=(-.35, -.65, .06)))])
    h.shell(g); h.clad(g, K); h.collar(g, 7.0, .3, .08, ACCENT, only=(-1, 0, 1, 5))
    if not low:
        windows(g, rect(v(8.55, .52, 0), -Z, X, 4, 1), 14, cw=0)
        for z in (-1.7, -.6, .6, 1.7): slot(g, rect(v(9.42, -.55, z), -Z, Y, .9, .7), .5, .2)
    s.mounts()
    tower(g, (-2.4, 2.58, 0), (2.4, .95, 2.0), rake=.7, tiers=1, mast_h=1.4)
    for sd in (1, -1):
        # bomb cradle: an armoured rail with the bombs in the open
        g.beam((-5.2, -2.85, sd * 1.75), (.4, -2.85, sd * 1.75), .2, .5, PAINT, ch=.04)
        for i in range(4):
            x = -4.5 + i * 1.22
            bomb_drum(g, (x, -3.18, sd * .82), .5, 1.06, 8 if low else 14)
        g.beam((2.1, -.3, sd * 2.1), (5.2, -.4, sd * 3.4), .5, .5, PAINT2, ch=.08)
        whip(g, (-5.0, 2.4, sd * 1.2), v(-.3, 1, sd * .2), 1.2)
        nacelle(s, -8.2, -4.4, 1.35, sd * 3.05, .85)
        nacelle(s, -8.2, -4.4, -1.35, sd * 3.05, .85)
    for i in range(5): g.beam((-5.1 + i * 1.22, -2.75, 1.75), (-5.1 + i * 1.22, -2.75, -1.75), .12, .3, GUNMETAL)
    s.done()


def bomber_kestrel(low):
    """A hawk: long hooked nose and great swept wings with the bombs under their roots."""
    s = Ship("bomber_kestrel", low); g = s.g
    T = (.7, -.7, .25)
    b = s.body([
        (-7.2, prof(1.3, -1.5, 2.0, 1.2, 1.2, tr=(.4, -.5, .1))),
        (-5.0, prof(2.3, -2.55, 3.0, 1.9, 2.2, 1.3, tr=(.6, -.6, .15))),
        (-3.0, prof(2.52, -2.58, 3.06, 2.1, 2.3, tr=T)),
        (1.1, prof(2.52, -2.58, 3.06, 2.1, 2.2, tr=T)),
        (2.2, prof(2.4, -2.5, 2.3, 1.2, 1.4, 1.5, -1.7, tr=(.5, -.6, .15))),
        (4.1, prof(1.95, -2.3, 1.5, .8, .9, 1.1, -1.6, tr=(.2, -.6, .1))),
        (6.2, prof(1.2, -2.0, 1.15, .6, .7, .5, -1.4, tr=(.0, -.7, .08))),
        (10.0, prof(.0, -1.75, .6, .3, .35, -.3, -1.3, tr=(-.6, -.95, .05))),
        (11.6, prof(-.75, -2.2, .28, .15, .15, -.95, -1.95, tr=(-1.3, -1.6, .02))),
    ])
    b.chines(g, (1, 6), .06); b.collar(g, .75, .35, .16); b.collar(g, 7.4, .24, .10, ACCENT)
    s.stripe(b, 2, SHO, .25, .75, .1, .55, th=.14)
    s.mounts()
    tower(g, (1.75, 2.42, 0), (2.0, .8, 1.6), rake=1.0, tiers=1, mast_h=0)
    mast(g, (-3.4, 2.6, 0), 1.6, .045, dish=.2)
    fin(s, ((-6.2, -1.6), -1.5, 2.7), ((-9.8, -7.4), -2.9, 9.0), .34)
    fin(s, ((-6.6, -4.6), 1.6, 1.5), ((-9.0, -7.8), 4.2, 2.3), .2)
    for sd in (1, -1):
        for i in range(3): bomb_drum(g, (-3.4 + i * 1.2, -3.0, sd * .62), .46, 1.05, 8 if low else 14)
        for t in (.30, .55):
            p = v(-3.9, -1.5, 2.7) * (1 - t) + v(-8.6, -2.9, 9.0) * t
            bomb_drum(g, (p[0] + .3, p[1] - .62, sd * p[2]), .42, 1.7, 8 if low else 14)
        g.beam((-4.2, -2.75, sd * 1.35), (.3, -2.75, sd * 1.35), .3, .5, PAINT, ch=.05)
    s.bells([(-9.0, -.1, 1.25, 1.05), (-9.0, -.1, -1.25, 1.05)])
    s.done()


def destroyer_lark(low):
    """The working warship: a long low armoured box, a hard step, and a straight prow with its own row of blocks."""
    s = Ship("destroyer_lark", low); g = s.g
    T = (1.1, -1.1, .32)
    b = s.body([
        (-10.9, prof(2.5, -2.1, 2.7, 1.7, 1.6, tr=(.7, -.6, .15))),
        (-9.5, prof(3.0, -2.6, 3.0, 2.0, 1.9, tr=(.8, -.7, .2))),
        (-9.5, prof(3.4, -3.2, 3.45, 2.4, 2.3, tr=(.85, -.85, .3))),
        (-7.6, prof(3.6, -3.55, 3.62, 2.55, 2.5, tr=T)),
        (5.0, prof(3.6, -3.55, 3.62, 2.55, 2.5, tr=T)),
        (6.4, prof(3.2, -3.3, 3.2, 2.1, 2.1, tr=T)),
        (6.4, prof(2.35, -2.75, 2.35, 1.6, 1.6, 1.75, -2.1, tr=(.5, -.8, .2))),
        (14.0, prof(.95, -1.65, 1.2, .8, .8, .6, -1.35, tr=(.0, -.7, .1))),
    ])
    b.chines(g, (1, 6), .06); b.collar(g, 4.5, .46, .20)
    bowcap(s, 13.95, -.35, 2.3, 2.4, .9)
    s.stripe(b, 3, SHO, .2, .5, .05, .22, th=.14); b.collar(g, 12.5, .3, .34, ACCENT, only=(UP, LO)); b.collar(g, 12.5, .3, .13, ACCENT, only=(-1, SHO, BIL))
    # long low back: two side strakes the length of the box with pipes along them, a raked bridge between the guns
    deckhouse(s, -9.0, 4.8, 3.2, 4.12, .42, .26, 1.0, 1.6, z=2.14, side={'p_win': .1}, top={'rows': 1})
    deckhouse(s, -9.2, -5.1, 3.3, 4.35, 1.5, 1.05, .9, .5)
    deckhouse(s, 2.5, 6.2, 3.5, 4.0, 1.2, .8, .5, 1.6)
    ridge(s, (6.3, 2.5, 0), (13.6, 1.12, 0), .42, .34, PAINT, z=.7)
    s.mounts()
    tower(g, (-1.0, 3.62, 0), (1.95, 1.55, 2.5), rake=.45, wing=.55, tiers=2, mast_h=2.2)
    for sd in (1, -1):
        pipes(g, rect(v(-2.2, 3.55, sd * 2.62), X, Y, 12.5, .3), 2, .05)
        g.cyl((5.8, -2.6, sd * 1.9), (9.4, -2.5, sd * 1.7), .2, 10, GUNMETAL, ch=.03); g.cyl((9.4, -2.5, sd * 1.7), (12.0, -2.4, sd * 1.5), .10, 8, STEEL)
        whip(g, (-8.4, 4.1, sd * 1.9), v(-.25, 1, sd * .2), 1.4); whip(g, (7.6, 2.3, sd * 1.4), v(.4, .8, sd * .25), 1.2)
        rail_line(g, [v(-8.6, 4.35, sd * 1.0), v(-5.7, 4.35, sd * 1.0)])
    deckhouse_keel(s, -9.0, -3.8, -3.5, -4.2, 1.1, .5)
    deckhouse_keel(s, 2.1, 6.3, -3.5, -4.0, .9, .5, rf=1.6)
    s.bells([(-11.7, y, z, .74) for y in (1.25, -.95) for z in (1.35, -1.35)])
    s.done()


def deckhouse_keel(s, x0, x1, y0, y1, w0, w1, ra=.4, rf=1.2, cls=PAINT2):
    """The same house upside down, under the keel."""
    g = s.g
    A = [v(x0, y0, w0), v(x1, y0, w0), v(x1, y0, -w0), v(x0, y0, -w0)]; B = [v(x0 + ra, y1, w1), v(x1 - rf, y1, w1), v(x1 - rf, y1, -w1), v(x0 + ra, y1, -w1)]
    for q in ([A[1], A[0], B[0], B[1]], [A[3], A[2], B[2], B[3]], [A[2], A[1], B[1], B[2]], [A[0], A[3], B[3], B[0]], B[::-1]):
        q = np.array(q); g.poly(q, STRUCT)
        plating(g, q if abs(unit(q[1] - q[0])[0]) > .5 or abs(newell(q)[0]) > .5 else np.roll(q, -1, 0), **{**CALM, 'rows': 1, 'lens': (1.2, 2.4), 'p_open': 0, 'cls': cls})


def destroyer_shrike(low):
    """An open beak: two long mandibles with a dark gap between them, raked fins, one great engine."""
    s = Ship("destroyer_shrike", low); g = s.g
    T = (.85, -.85, .32)
    b = s.body([
        (-9.6, prof(1.8, -1.9, 1.9, 1.2, 1.2, tr=(.6, -.6, .15))),
        (-7.15, prof(2.4, -2.6, 2.3, 1.4, 1.5, tr=(.7, -.7, .2))),
        (-7.15, prof(2.7, -3.3, 2.6, 1.6, 1.9, tr=(.8, -.8, .2))),
        (-5.0, prof(3.55, -3.55, 2.65, 1.9, 1.9, tr=(.8, -.8, .2))),
        (-4.9, prof(3.6, -3.55, 3.6, 2.4, 2.4, tr=T)),
        (.05, prof(3.6, -3.55, 3.6, 2.4, 2.4, tr=T)),
        (.6, prof(3.55, -3.5, 2.6, 1.6, 1.7, 2.6, -2.5, tr=(.7, -.7, .2))),
        (4.2, prof(3.1, -3.1, 2.4, 1.1, 1.2, 1.7, -1.9, tr=(.5, -.6, .2))),
        (5.2, prof(1.7, -2.0, 2.1, 1.0, 1.0, 1.0, -1.4, tr=(.4, -.5, .15))),
        (7.2, prof(1.15, -1.25, 1.2, .7, .7, .75, -.85, tr=(.2, -.4, .1))),
    ])
    b.chines(g, (1, 6), .06); s.stripe(b, 4, SHO, .25, .75, .05, .5, th=.14)
    J = {**STY, UP: {**SMALL, 'rows': 1}, LO: {**SMALL, 'rows': 1}, 'top': {**CALM, 'rows': 1}, 'bot': {**KEEL, 'rows': 1}, TR: None}
    up = Body([(3.6, prof(3.3, 1.3, 1.9, 1.1, 1.5, tr=(2.35, 2.25, .05))), (7.0, prof(2.9, 1.1, 1.6, .9, 1.2, tr=(2.0, 1.9, .05))), (12.0, prof(1.75, .55, 1.05, .6, .8, tr=(1.15, 1.08, .04))), (16.0, prof(.35, -.2, .38, .2, .25, tr=(.1, .05, .02)))])
    dn = Body([(3.4, prof(-1.5, -3.2, 1.7, 1.4, .9, tr=(-2.2, -2.3, .05))), (7.0, prof(-1.35, -2.8, 1.35, 1.0, .7, tr=(-2.0, -2.1, .05))), (12.6, prof(-.75, -1.45, .5, .35, .3, tr=(-1.05, -1.1, .02)))])
    for m, q in ((up, J), (dn, {**J, 'top': {**CALM, 'rows': 1, 'cls': GUNMETAL}})):
        m.shell(g); m.clad(g, q)
    up.collar(g, 10.4, .26, .12, ACCENT); up.collar(g, 11.0, .12, .12, ACCENT)
    ridge(s, (3.8, 3.4, 0), (15.4, .5, 0), .5, .3)
    # what the beak holds
    g.cyl((6.8, -.1, 0), (10.6, -.1, 0), .34, 8 if low else 14, GUNMETAL, ch=.05); g.cyl((10.6, -.1, 0), (12.2, -.1, 0), .16, 8, STEEL, ch=.03)
    if not low:
        for x in (7.6, 8.4, 9.2, 10.0): g.torus((x, -.1, 0), X, .38, .06, 12, 4, COPPER)
    for sd in (1, -1):
        deckhouse(s, -4.6, 2.4, 3.6, 4.05, .34, .2, .5, 1.4, z=2.05 * sd, both=False, side={'p_win': .1}, top={'rows': 1})
        whip(g, (-6.6, 3.0, sd * .8), v(-.3, 1, sd * .25), 1.6)
    s.mounts()
    tower(g, (-2.55, 3.62, 0), (2.5, 1.5, 2.1), rake=.8, wing=.5, mast_h=1.8)
    fin(s, ((-8.6, -4.9), -1.9, 2.0), ((-12.0, -9.8), -3.2, 6.6), .28)
    fin(s, ((-8.6, -5.8), 2.4, 1.0), ((-11.6, -10.0), 5.6, 1.9), .22)
    s.bells([(-12.0, -.05, 0, 1.45), (-10.6, .95, 1.55, .55), (-10.6, .95, -1.55, .55), (-10.6, -1.05, 1.55, .55), (-10.6, -1.05, -1.55, .55)])
    s.done()


def cruiser_bastion(low):
    """A fortress laid on its side: slab flanks four blocks high and most of the ship long, a stern castle, and a blunt ram."""
    s = Ship("cruiser_bastion", low); g = s.g
    T = (1.0, -1.0, .38)
    b = s.body([
        (-11.6, prof(3.2, -2.9, 3.6, 2.6, 2.5, tr=(.8, -.8, .2))),
        (-10.3, prof(3.7, -3.4, 3.9, 2.8, 2.7, tr=(.9, -.9, .3))),
        (-10.3, prof(4.3, -4.0, 4.4, 3.2, 3.1, tr=T)),
        (-8.4, prof(4.6, -4.5, 4.62, 3.5, 3.4, tr=T)),
        (2.7, prof(4.6, -4.55, 4.62, 3.4, 3.4, tr=T)),
        (3.3, prof(4.5, -4.5, 2.62, 1.7, 1.8, 3.1, -3.0, tr=(.9, -.9, .3))),
        (4.95, prof(4.5, -4.5, 2.62, 1.7, 1.8, 3.1, -3.0, tr=(.9, -.9, .3))),
        (5.3, prof(4.5, -4.5, 3.7, 2.5, 2.5, 3.1, -3.1, tr=(.9, -.9, .3))),
        (8.6, prof(4.2, -4.2, 3.4, 2.2, 2.2, 2.9, -2.9, tr=(.9, -.9, .3))),
        (8.6, prof(3.0, -3.4, 2.5, 1.6, 1.6, 2.2, -2.5, tr=(.6, -.8, .2))),
        (13.6, prof(1.6, -2.8, 1.6, 1.0, 1.0, 1.1, -2.2, tr=(.1, -1.0, .15))),
    ], base=HEAVY)
    b.chines(g, (1, 6), .08); b.collar(g, 2.15, .5, .26); b.collar(g, 8.1, .45, .2)
    s.stripe(b, 3, SHO, .2, .5, .04, .22, th=.15); b.collar(g, 12.0, .3, .40, ACCENT, only=(UP, LO)); b.collar(g, 12.0, .3, .14, ACCENT, only=(-1, SHO))
    s.frames(b, (-6.7, -3.72, -.28), .4, .36)
    # ram: a solid wedge carried low
    g.hexa([v(12.8, -2.95, 1.5), v(12.8, .2, 1.6), v(12.8, .2, -1.6), v(12.8, -2.95, -1.5)][::-1], [v(15.2, -2.6, .6), v(15.2, -1.0, .6), v(15.2, -1.0, -.6), v(15.2, -2.6, -.6)][::-1], PAINT2, .07)
    s.mounts()
    # the castle, two long steps up towards the stern
    deckhouse(s, -11.0, -4.5, 4.3, 5.4, 3.1, 2.7, .7, 1.0, side={'p_win': .45})
    deckhouse(s, -10.2, -5.3, 5.4, 6.3, 2.2, 1.8, .7, 1.1, side={'p_win': .55})
    tower(g, (-7.4, 6.3, 0), (2.7, 1.6, 2.7), rake=.45, tiers=1, wing=.9, mast_h=2.4)
    deckhouse(s, 3.8, 8.4, 4.35, 5.0, 1.1, .8, .5, 1.6)
    for sd in (1, -1):
        rail_line(g, [v(-10.2, 5.48, sd * 2.6), v(-5.6, 5.48, sd * 2.6)]); rail_line(g, [v(-9.4, 6.38, sd * 1.7), v(-6.6, 6.38, sd * 1.7)])
        g.cyl((-9.8, 6.0, sd * 1.4), (-10.2, 7.6, sd * 1.4), .3, 8 if low else 12, GUNMETAL, ch=.05)
        deckhouse(s, -4.3, 2.6, 4.6, 5.05, .55, .35, .5, 1.2, z=2.75 * sd, both=False, side={'p_win': .15}, top={'rows': 1})
        whip(g, (7.9, 4.3, sd * 1.4), v(.3, 1, sd * .2), 1.6)
        g.cyl((8.4, .8, sd * 2.45), (11.2, .5, sd * 2.2), .16, 10, GUNMETAL, ch=.03); g.cyl((11.2, .5, sd * 2.2), (13.4, .3, sd * 1.85), .09, 8, STEEL)
    deckhouse_keel(s, -9.6, -4.2, -4.5, -5.2, 2.0, 1.3)
    deckhouse_keel(s, 3.6, 8.0, -4.4, -5.0, 1.3, .8, rf=1.8)
    s.bells([(-12.5, y, z, .92) for y in (1.4, -1.3) for z in (2.3, 0, -2.3)])
    s.done()


def cruiser_halberd(low):
    """An axe: a narrow neck behind a blade taller than the hull, broadside decks, the bridge far aft on a long house."""
    s = Ship("cruiser_halberd", low); g = s.g
    T = (1.0, -1.0, .38)
    b = s.body([
        (-11.0, prof(2.5, -2.2, 2.6, 1.7, 1.6, tr=(.8, -.8, .2))),
        (-6.9, prof(3.2, -2.9, 3.2, 2.1, 2.0, tr=(.9, -.9, .3))),
        (-6.9, prof(3.9, -3.6, 3.9, 2.4, 2.2, tr=(1.0, -1.0, .34))),
        (-5.4, prof(4.4, -4.4, 4.58, 3.0, 2.9, 2.6, -2.7, tr=T)),
        (-3.6, prof(4.6, -4.55, 4.62, 3.4, 3.3, tr=T)),
        (3.1, prof(4.55, -4.5, 4.6, 3.2, 3.0, 3.1, -2.8, tr=T)),
        (3.1, prof(4.4, -4.2, 3.4, 2.2, 2.1, 3.1, -2.9, tr=(.8, -.8, .25))),
        (4.6, prof(4.35, -4.1, 2.5, 1.5, 1.4, 2.9, -2.8, tr=(.7, -.7, .2))),
        (6.6, prof(4.25, -3.2, 1.75, 1.0, .8, 3.2, -2.2, tr=(.5, -.5, .15))),
        (11.0, prof(2.8, -2.6, .8, .4, .4, 2.2, -2.1, tr=(.3, -.5, .06))),
    ], base=HEAVY)
    b.chines(g, (1, 6), .075); b.collar(g, 2.6, .46, .24)
    s.stripe(b, 4, SHO, .2, .5, .06, .36, th=.15); s.frames(b, (-3.2, -.2), .36, .34)
    # the blade
    prof_ = [(9.2, 5.9), (8.4, 3.0), (8.4, -3.0), (9.0, -6.6), (12.0, -5.2), (13.6, -2.4), (13.9, .2), (13.4, 2.8), (12.0, 5.0)]
    for sd in (1, -1):
        A = np.array([v(x, y, sd * (.62 if i < 4 else .10)) for i, (x, y) in enumerate(prof_)])
        g.poly(A if newell(A)[2] * sd > 0 else A[::-1], PAINT2)
        ys = [-6.0, -3.3, -.75, 1.6, 4.0, 5.6]
        ex = lambda y: float(np.interp(y, [-6.6, -5.2, -2.4, .2, 2.8, 5.0, 5.9], [9.0, 12.0, 13.6, 13.9, 13.4, 12.0, 9.2])) - .55
        ax = lambda y: float(np.interp(y, [-6.6, -3, 3, 5.9], [9.2, 8.6, 8.6, 9.4]))
        zt = lambda x: .62 - .52 * max(0, min(1, (x - 9) / 4.6)) + .03
        for y0, y1 in zip(ys, ys[1:]):
            q = np.array([v(ax(y0), y0 + .06, sd * zt(ax(y0))), v(ex(y0), y0 + .06, sd * zt(ex(y0))), v(ex(y1), y1 - .06, sd * zt(ex(y1))), v(ax(y1), y1 - .06, sd * zt(ax(y1)))])
            if newell(q)[2] * sd < 0: q = q[[1, 0, 3, 2]]
            plating(g, q, **{**CALM, 'rows': 1, 'lens': (1.2, 2.2), 'th': (.10, .16), 'gap': .07, 'p_open': 0, 'cls': ACCENT if abs(y0 + .75) < .01 else PAINT})
    R = [v(x, y, 0) for x, y in prof_]
    for i in range(3, 8): g.beam(R[i], R[i + 1], .22, .34, STEEL, up=Z, ch=.07)
    for i in (8, 0, 1, 2): g.beam(R[i], R[(i + 1) % 9], 1.25, .3, PAINT2, up=Z, ch=.06)
    for sd in (1, -1):  # struts from the neck to the blade
        g.beam((4.6, 3.6, sd * 1.7), (9.0, 4.4, sd * .4), .45, .55, PAINT, ch=.08); g.beam((4.6, -3.3, sd * 1.6), (9.0, -4.9, sd * .4), .45, .55, PAINT2, ch=.08)
    s.mounts()
    deckhouse(s, -10.6, -3.2, 3.2, 5.3, 1.9, 1.5, 1.2, 1.3, side={'rows': 2, 'p_win': .4})
    tower(g, (-6.6, 5.32, 0), (3.0, 1.7, 2.4), rake=.6, tiers=2, wing=.9, mast_h=2.2)
    for sd in (1, -1):
        # broadside casemates over and under the big mounts
        for y in (2.15, -2.15):
            g.block((-1.5, y, sd * 4.62), (8.8, .7, .8), PAINT, .07, .22)
            if not low:
                for k in range(8): slot(g, rect(v(-5.2 + k * 1.06, y, sd * 5.02), X * sd, Y, .8, .6), .46, .2)
        rail_line(g, [v(-9.3, 5.3, sd * 1.4), v(-4.6, 5.3, sd * 1.4)])
        whip(g, (4.6, 4.4, sd * .9), v(.3, 1, sd * .2), 1.7); whip(g, (-9.6, 3.4, sd * 1.4), v(-.3, 1, sd * .2), 1.7)
        deckhouse(s, -2.6, 3.0, 4.6, 5.05, .5, .3, .5, .9, z=2.65 * sd, both=False, side={'p_win': .15}, top={'rows': 1})
    s.bells([(-13.0, .15, 1.35, 1.35), (-13.0, .15, -1.35, 1.35), (-12.0, 1.95, 0, .65), (-12.0, -1.65, 0, .65)])
    s.done()


def carrier_rookery(low):
    """A flat top: one flight deck longer than the ship along the port side, an island to starboard, lit bays below."""
    s = Ship("carrier_rookery", low); g = s.g
    T = (1.0, -1.0, .38)
    b = s.body([
        (-9.4, prof(2.4, -2.4, 4.0, 3.1, 2.9, tr=(.8, -.8, .2))),
        (-7.4, prof(2.9, -3.0, 4.6, 3.6, 3.4, tr=(.9, -.9, .3))),
        (-7.4, prof(3.6, -3.7, 5.1, 4.1, 3.9, tr=T)),
        (-4.6, prof(4.3, -4.5, 5.6, 4.5, 4.3, tr=T)),
        (2.7, prof(4.5, -4.55, 5.6, 4.4, 4.3, tr=T)),
        (2.7, prof(4.4, -4.3, 4.5, 3.3, 3.2, 3.3, -3.2, tr=(.9, -.9, .3))),
        (4.6, prof(4.3, -3.4, 4.0, 2.6, 2.0, 2.8, -2.0, tr=(.8, -.8, .25))),
        (6.0, prof(4.1, -2.8, 2.9, 1.8, 1.5, 2.6, -1.7, tr=(.7, -.7, .2))),
        (13.6, prof(2.2, -1.2, 1.1, .7, .7, 1.7, -.8, tr=(.6, -.2, .1))),
    ], {'top': {**CALM, 'p_box': .1}}, base=HEAVY)
    b.chines(g, (1, 6), .075); b.collar(g, 2.15, .5, .24); bowcap(s, 13.55, .5, 2.1, 3.2, .8)
    s.stripe(b, 4, SHO, .2, .6, .5, .8, th=.15); b.collar(g, 11.6, .3, .36, ACCENT, only=(UP, LO))
    runway(g, -13.2, 15.6, -7.4, -2.1, 4.95, .5, low=low)
    runway(g, -10.4, 8.4, 2.05, 3.0, 4.8, .3, low=low)
    for x in (-11.4, -9, -6.6, -4.4, -2.2, 0, 2.2, 4.6, 7.2, 9.8, 12.4):
        w = b.section(max(-9.4, min(13.5, x)))[1][1]
        g.beam((x, 4.5, -7.0), (x, 2.2, -w + .1), .2, .3, PAINT2, up=X)
        if not low: g.beam((x, 4.45, -7.1), (x, 4.45, -2.1), .16, .24, GUNMETAL)
    s.mounts()
    deckhouse(s, -8.2, 2.0, 4.5, 5.5, 1.0, .8, .5, .8, z=4.1, both=False, side={'p_win': .5}, top={'rows': 1})
    tower(g, (-.9, 5.5, 4.1), (3.2, 2.7, 1.6), rake=.35, tiers=2, wing=.5, mast_h=2.2, side_rake=.05)
    g.cyl((-4.6, 5.4, 4.1), (-5.0, 7.0, 4.1), .55, 10 if low else 16, PAINT2, ch=.08); g.cyl((-6.4, 5.4, 4.1), (-6.8, 6.6, 4.1), .45, 10 if low else 16, PAINT2, ch=.08)
    rail_line(g, [v(-7.6, 5.55, 4.8), v(-2.8, 5.55, 4.8)])
    for sd in (1, -1):
        for x in (-3.75, -1.85, -.05, 1.75): bay(g, (x, -2.35, sd * 5.70), sd, 1.55, 1.3)
        whip(g, (7.5, 3.4, sd * .9), v(.3, 1, sd * .2), 1.6)
        g.cyl((6.6, .6, sd * 2.9), (9.6, .5, sd * 2.2), .14, 10, GUNMETAL, ch=.03)
    deckhouse_keel(s, -7.0, -2.0, -4.5, -5.3, 2.6, 1.7)
    s.bells([(-11.2, .6, z, 1.12) for z in (3.3, 1.1, -1.1, -3.3)] + [(-10.4, -1.65, 2.2, .6), (-10.4, -1.65, -2.2, .6)])
    s.done()


def carrier_gantry(low):
    """A dock that flies: two long arms past a stub bow, cranes over the open slip between them."""
    s = Ship("carrier_gantry", low); g = s.g
    T = (1.0, -1.0, .38)
    b = s.body([
        (-10.2, prof(2.5, -2.6, 4.0, 3.1, 3.0, tr=(.8, -.8, .2))),
        (-8.0, prof(3.0, -3.2, 4.5, 3.5, 3.4, tr=(.9, -.9, .3))),
        (-8.0, prof(3.9, -4.4, 4.9, 3.6, 3.7, tr=T)),
        (-4.9, prof(4.5, -4.55, 5.6, 4.0, 4.3, 2.9, tr=T)),
        (2.08, prof(4.5, -4.5, 5.6, 4.0, 4.0, 2.9, -3.2, tr=T)),
        (2.08, prof(4.35, -4.35, 3.65, 2.4, 2.6, 3.2, -3.4, tr=(.9, -.9, .3))),
        (4.1, prof(4.3, -4.3, 3.4, 1.8, 2.3, 2.8, -3.1, tr=(.8, -.8, .2))),
        (5.1, prof(4.2, -2.9, 2.6, 1.4, 1.6, 2.8, -1.8, tr=(.6, -.7, .2))),
        (6.2, prof(4.1, -2.6, 2.4, 1.3, 1.4, 2.8, -1.7, tr=(.6, -.7, .2))),
        (7.6, prof(2.6, -2.2, 1.9, 1.2, 1.2, 1.8, -1.5, tr=(.4, -.5, .15))),
    ], {TR: {**TRENCH, 'p_open': .04, 'lens': (1.0, 2.2)}, UP: {**CIT, 'lens': (1.5, 2.1)}, LO: {**CIT, 'lens': (1.5, 2.1)}}, base=HEAVY)
    b.chines(g, (1, 6), .075); b.collar(g, 1.55, .5, .24)
    s.stripe(b, 3, SHO, .2, .6, .1, .3, th=.15)
    if not low: windows(g, rect(v(7.72, .6, 0), -Z, Y, 2.4, 1), 11, cw=.5, rows=2)
    for sd in (1, -1):
        a = Body([(-2.4, prof(2.9, .4, .5, .3, .3, tr=(1.9, 1.5, .06))), (3.0, prof(3.2, .1, .95, .65, .65, tr=(2.1, 1.3, .15))), (14.0, prof(2.9, .3, .8, .5, .5, tr=(1.9, 1.3, .12))), (16.4, prof(2.0, .6, .4, .25, .25, tr=(1.5, 1.2, .03)))])
        t = LowGeo(5 + sd); a.shell(t, STRUCT)
        a.clad(t, {**STY, UP: {**SMALL, 'rows': 1, 'lens': (1.6, 2.4), 'p_win': .3, 'p_slot': .3}, LO: {**CALM, 'rows': 1, 'cls': PAINT2}, 'top': {**CALM, 'rows': 1}, SHO: {**CALM, 'rows': 1}, TR: None, 'bot': {**KEEL, 'rows': 1}}); a.collar(t, 13.2, .3, .3, ACCENT, only=(UP, LO)); a.collar(t, 13.2, .3, .12, ACCENT, only=(-1, SHO))
        g.add(t, t=(0, 0, sd * 5.75))
        for x in (3.8, 5.8, 7.8, 9.8, 11.8, 13.4): g.block((x, 1.6, sd * 4.85), (.36, .2, .12), LAMP if x != 9.8 else YELLOW, .01)
        for x in (3.2, 5.0): g.beam((x, 1.7, sd * 5.2), (x, 1.7, sd * 2.4), .5, .8, PAINT2, ch=.07)
        whip(g, (-7.4, 3.8, sd * 2.0), v(-.3, 1, sd * .2), 1.7)
        for x in (-3.4, -1.6, .2): bay(g, (x, -2.45, sd * 5.70), sd, 1.5, 1.25)
        deckhouse(s, -7.4, 1.6, 4.5, 5.1, .7, .45, .6, .9, z=3.05 * sd, both=False, side={'p_win': .3}, top={'rows': 1})
    # travelling cranes over the slip
    for x in (6.2, 12.0):
        for sd in (1, -1): g.truss((x, 2.9, sd * 5.75), (x, 6.6, sd * 5.75), .7, 3, .08, STEEL, detail=not low)
        g.truss((x, 6.9, 6.3), (x, 6.9, -6.3), .9, 8, .08, PAINT if x > 7 else STEEL, detail=not low)
        zc = 1.4 if x < 7 else -1.8
        g.block((x, 6.3, zc), (1.2, .55, 1.2), YELLOW, .05, .12)
        g.cyl((x, 6.0, zc), (x, 4.6, zc), .05, 5, GUNMETAL); g.block((x, 4.5, zc), (.4, .3, .4), GUNMETAL, .04)
    s.mounts()
    tower(g, (-6.2, 4.4, 1.9), (2.4, 3.2, 2.2), rake=.25, tiers=2, wing=.6, mast_h=2.0)
    deckhouse_keel(s, -7.0, -2.8, -4.5, -5.3, 2.6, 1.7)
    s.bells([(-12.0, .7, z, 1.12) for z in (3.3, 1.1, -1.1, -3.3)] + [(-11.2, -1.65, 0, .8)])
    s.done()


def hauler_mule(low):
    """A goods train: a little cab, an open spine stacked with freight, and the engines a long way behind."""
    s = Ship("hauler_mule", low); g = s.g
    T = (.7, -.7, .2)
    BARE = {**BLOCK, 'p_open': .2, 'cls': PAINT2, 'alt': GUNMETAL, 'th': (.05, .1), 'blocks': False}
    b = s.body([
        (-5.6, prof(2.3, -2.3, 2.3, 1.7, 1.7, tr=(.6, -.6, .15))),
        (-4.9, prof(2.5, -2.5, 3.0, 2.2, 2.2, tr=T)),
        (-2.9, prof(2.5, -2.5, 3.0, 2.2, 2.2, tr=T)),
        (-2.9, prof(2.35, -2.35, 2.75, 2.3, 2.3, tr=T)),
        (1.75, prof(2.35, -2.35, 2.75, 2.3, 2.3, tr=T)),
        (1.75, prof(2.5, -2.5, 3.0, 2.2, 2.2, tr=T)),
        (2.6, prof(2.5, -2.5, 2.95, 1.9, 1.9, tr=T)),
        (3.0, prof(2.45, -2.45, 2.2, 1.4, 1.5, 1.7, -1.8, tr=(.5, -.5, .1))),
        (4.6, prof(2.2, -2.35, 1.9, 1.1, 1.2, 1.5, -1.7, tr=(.4, -.5, .1))),
        (6.2, prof(1.7, -2.2, 1.6, .9, 1.0, 1.0, -1.5, tr=(.2, -.5, .1))),
        (7.8, prof(.3, -1.9, 1.2, .7, .7, -.1, -1.4, tr=(-.5, -.9, .06))),
    ], {(k, f): BARE for k in (3,) for f in (UP, LO, 'top', SHO, BIL)}, base=FINE)
    b.chines(g, (1, 6), .055); b.collar(g, 1.78, .3, .14)
    s.stripe(b, 1, SHO, .2, .8, .2, .8, th=.14); b.collar(g, 5.6, .26, .14, ACCENT)
    r = Geo(9).rng; pal = [BLUE, BLUE, PAINT, PAINT2, BLUE, GUNMETAL]
    # the spine runs on aft behind the decks
    g.truss((-5.4, 0, 0), (-13.2, 0, 0), 1.7, 7, .15, STEEL, detail=not low)
    for x in (-6.35, -8.85, -9.75, -12.25):
        g.block((x, 0, 0), (.2, 4.7, 5.3), PAINT2, .05, .8)
    xs = [-2.3 + i * 1.12 for i in range(4)]
    for i, x in enumerate(xs):
        for z in (-1.45, -.48, .48, 1.45): container(g, (x, 2.9, z), (1.06, .92, .92), r.choice(pal), low, True)
        for z in (-.98, 0, .98): container(g, (x, -2.9, z), (1.06, .92, .92), r.choice(pal), low, True)
    for x in (-7.6, -11.0):  # big boxes round the spine, the bare girder showing between the two stations
        for y in (-1.55, 1.55):
            for z in (-1.3, 1.3): container(g, (x, y, z), (2.24, 1.4, 2.4), r.choice(pal), low, False)
        for z in (-1.75, 1.75): container(g, (x, 0, z), (2.24, 1.5, 1.5), r.choice(pal), low, False)
    e = Body([(-15.4, prof(1.5, -1.5, 2.5, 1.9, 1.9, tr=(.4, -.4, .1))), (-14.8, prof(2.2, -2.2, 3.0, 2.2, 2.2, tr=T)), (-12.9, prof(2.2, -2.2, 3.0, 2.2, 2.2, tr=T))])
    e.shell(g); e.clad(g, FINE); s.stripe(e, 1, SHO, .1, .9, .4, .8, th=.14)
    for x in (-2.95, 1.75):
        for sd in (1, -1): g.beam((x, 3.7, sd * 2.1), (x, -3.5, sd * 2.1), .16, .24, PAINT, up=X)
        g.beam((x, 3.7, 2.1), (x, 3.7, -2.1), .18, .24, PAINT, up=X)
    s.mounts()
    tower(g, (4.3, 2.3, 0), (2.0, 1.05, 2.0), rake=.7, tiers=1, mast_h=1.3)
    bowcap(s, 7.7, -.8, 2.5, 2.0, .5)
    for sd in (1, -1): whip(g, (-13.6, 2.2, sd * 1.4), v(-.3, 1, sd * .2), 1.4)
    s.bells([(-16.9, 0, 1.35, 1.05), (-16.9, 0, -1.35, 1.05)])
    s.done()


def hauler_drover(low):
    """An armoured tug: a plough wider than the ship, a humped back over the freight, two fat engines."""
    s = Ship("hauler_drover", low); g = s.g
    T = (.7, -.7, .25)
    b = s.body([
        (-7.6, prof(1.7, -2.0, 2.5, 1.7, 1.7, tr=(.5, -.6, .1))),
        (-5.6, prof(2.4, -2.5, 3.0, 2.0, 2.2, 1.5, tr=(.6, -.6, .15))),
        (-4.5, prof(2.52, -2.58, 3.06, 2.2, 2.3, tr=T)),
        (2.7, prof(2.52, -2.58, 3.06, 2.2, 2.3, tr=T)),
        (2.7, prof(2.4, -2.45, 2.3, 1.5, 1.6, 1.7, -1.8, tr=(.6, -.6, .2))),
        (4.6, prof(2.3, -2.4, 2.2, 1.3, 1.4, 1.5, -1.7, tr=(.5, -.6, .15))),
        (7.6, prof(1.5, -2.0, 1.8, 1.0, 1.1, .9, -1.4, tr=(.3, -.6, .1))),
    ])
    b.chines(g, (1, 6), .065); b.collar(g, 2.25, .42, .2)
    s.stripe(b, 2, SHO, .2, .5, .7, .95, th=.14)
    # the plough: two broad mouldboards meeting at a stem
    for sd in (1, -1):
        F = [v(6.6, -3.3, sd * 4.0), v(10.6, -3.0, 0), v(9.4, 1.3, 0), v(6.6, 2.0, sd * 3.7)]
        K = [p - v(.55, 0, 0) for p in F]
        f = np.array(F); f = f if newell(f) @ v(1, 0, sd) > 0 else f[::-1]
        g.poly(f, STRUCT); k = np.array(K); g.poly(k if newell(k) @ v(1, 0, sd) < 0 else k[::-1], GUNMETAL)
        q = np.array(F); q = q if newell(q) @ v(1, 0, sd) > 0 else q[[1, 0, 3, 2]]
        plating(g, q, rows=[0, .22, .62, 1], lens=(1.2, 1.9), th=(.12, .18), gap=.07, p_open=0, p_split=0, p_win=0, p_recess=0, cls=PAINT, alt=YELLOW, p_alt=.16)
        for a, c in ((0, 1), (2, 3), (3, 0)): g.beam(F[a] - v(.25, 0, 0), F[c] - v(.25, 0, 0), .62, .3, PAINT2, ch=.07)
        for y in (-1.6, .6): g.beam((3.6, y, sd * 2.2), (7.0, y, sd * 2.9), .4, .5, STEEL, ch=.06)
    r = Geo(12).rng; pal = [ORANGE, PAINT, PAINT2, BLUE, GUNMETAL]
    for i in range(3):
        for z in (-1.45, -.48, .48, 1.45): container(g, (-4.0 + i * 1.12, 3.0, z), (1.06, .92, .92), r.choice([PAINT, PAINT2, BLUE, GUNMETAL]), low, True)
    for sd in (1, -1):
        # armoured blinds over the freight
        q = np.array([v(-6.6, 2.35, sd * 2.75), v(-.75, 2.35, sd * 2.75), v(-1.2, 3.95, sd * 2.0), v(-5.8, 3.95, sd * 2.0)])
        if newell(q)[1] < 0: q = q[[1, 0, 3, 2]]
        g.poly(q, STRUCT); plating(g, q, rows=1, lens=(1.2, 1.8), th=(.10, .14), gap=.08, p_open=0, p_split=0, p_win=.1, p_slot=.3)
        nacelle(s, -9.6, -4.9, -.2, sd * 3.2, 1.2, 1.0)
        whip(g, (4.6, 2.3, sd * .7), v(.2, 1, sd * .2), 1.2)
    for i in range(3): g.beam((-5.9 + i * 2.3, 3.95, 2.0), (-5.9 + i * 2.3, 3.95, -2.0), .3, .22, PAINT2, ch=.04)
    for i in range(4): container(g, (-4.4 + i * 1.0, -3.0, 0), (.94, .8, 2.6), GUNMETAL if i % 2 else PAINT2, low)
    s.mounts()
    tower(g, (3.7, 2.4, 0), (1.9, 1.35, 2.0), rake=.45, tiers=2, mast_h=1.5)
    s.bells([(-9.0, -.2, 0, .75)])
    s.done()


ALL = {k: globals()[k] for k in HULLS if k in globals()}
if __name__ == "__main__":
    for k in sys.argv[1:] or ALL:
        ALL[k](False); ALL[k](True)
