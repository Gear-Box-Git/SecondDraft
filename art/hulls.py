"""Hull shells for all 12 hulls. Run: /opt/art/bin/python hulls.py [hull id ...]"""
import json, os, sys
import numpy as np
import lib.plates as P
from lib.geo import *
from lib.plates import *
from lib.glb import Node, save, ROOT

CAT = json.load(open(os.path.join(ROOT, "data", "catalog.json")))
HULLS = {h["id"]: h for h in CAT["hulls"]}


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


TRENCH = dict(p_open=.42, p_win=.22, p_lamp=.08, p_vent=.12, p_slot=.1, cls=PAINT2, alt=GUNMETAL, th=(.03, .08), rows=1, lens=(.5, 1.3), p_split=0)
LIP = dict(rows=1, lens=(1.5, 3), th=(.03, .05), p_open=0, p_split=0)
BELT = dict(row_h=.95, lens=(1.5, 3.6), th=(.12, .24), ch=.03, gap=.045, p_split=.10, p_slot=.16, p_win=.16, p_vent=.05, p_open=.05, p_recess=.10, p_alt=.12)
DECKP = dict(row_h=.95, lens=(1.0, 2.6), th=(.05, .12), p_vent=.13, p_hatch=.14, p_win=0, p_open=.07)
SHOULD = dict(row_h=.85, lens=(1.6, 3.6), ch=.025, th=(.08, .15), p_win=.12, p_slot=.1)
KEEL = dict(row_h=1.0, lens=(1.2, 2.8), th=(.06, .14), cls=PAINT2, alt=PAINT, p_win=0)
STY = {'top': DECKP, SHO: SHOULD, UP: BELT, L1: LIP, TR: TRENCH, L2: LIP, LO: BELT, BIL: {**SHOULD, 'cls': PAINT2, 'alt': PAINT}, 'bot': KEEL}


class Ship:
    capture = None

    def __init__(s, hid, low=False):
        s.h = HULLS[hid]; s.id = hid; s.low = low
        P.LOW = low
        s.g = Geo(sum(map(ord, hid)))
        s.engines = []; s.bodies = []; s.nodes = []
        s.pads = [(np.array(m["pos"]), m["face"], m["size"]) for m in s.h["mounts"]]
        s.H = float(len(s.h["decks"]))

    def clear(s, c, extra=.1):
        """True where a mount plinth or its part will sit, so plating is left out."""
        for p, f, z in s.pads:
            r = MOUNT_R[z] + extra
            d = c - p; n = FACE_N[f]
            if abs(d @ n) < 1.2:
                d = d - n * (d @ n)
                if abs(d[0]) < r * .75 and np.abs(d[1:]).max() < r * .75: return True
        return False

    def body(s, st, sty=None, main=True, caps=(True, True), cap_plates=(True, True), steps=True, ribs=True, segs=None, lips=.055):
        b = Body(fit(s.h, st) if main else st); g = s.g
        if main: s.bodies.append(b)
        b.shell(g, caps=caps)
        S = {**STY, **(sty or {})}
        S = {k: (None if o is None else {'skip': s.clear, **o}) for k, o in S.items()}
        b.clad(g, S, segs)
        if main and lips: b.chines(g, (2, 5), lips, lift=.09)
        if steps:
            for i in range(len(b.st) - 1):
                if b.st[i + 1][0] - b.st[i][0] < 1e-4:
                    for q in b.step(i):
                        plating(g, q, rows=1, lens=(.6, 1.3), th=(.06, .12), p_open=.0, p_win=0, cls=PAINT)
        if not s.low and ribs and main:
            n = s.h["length"]
            b.ribs(g, [x - n / 2 for x in range(0, n + 1)])
        return b

    def mounts(s):
        for p, f, z in s.pads: mount_pad(s.g, p, f, z, depth=.55, n=10 if s.low else None)

    def frames(s, b, xs, w=.34, t=.30, cls=PAINT):
        """Heavy external frames on the flanks, standing between the mounts."""
        for x in xs: b.collar(s.g, x - w / 2, w, t, cls, only=(SHO, UP, LO, BIL))

    def bells(s, pts):
        """pts: (x of exit plane, y, z, radius)."""
        for x, y, z, r in pts:
            bell(s.g, (x, y, z), r, n=10 if s.low else 20)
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
        g.bake_ao(rays=rays if not s.low else 10, dist=1.5)
        kids = [Node(f"engine_{i + 1}", pos=e[:3], scale=e[3]) for i, e in enumerate(s.engines)]
        kids += [Node("mount_" + m["id"], pos=m["pos"]) for m in s.h["mounts"]]
        save(f"hulls/{s.id}" + ("_low" if s.low else ""), Node("shell", g, kids=kids))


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
            if not s.low: plating(g, r, row_h=.7, lens=(.7, 1.6), th=(.025, .05), p_open=0, p_win=0, p_box=0, p_recess=.05, cls=cls)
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
            g.block(c + v(sx * (lx / 2 - .035), 0, sz * (lz / 2 - .035)), (.07, ly, .07), GUNMETAL, .01)
        for sy in (1,) if light else (-1, 1):
            g.beam(c + v(sx * (lx / 2 - .035), sy * (ly / 2 - .035), -lz / 2), c + v(sx * (lx / 2 - .035), sy * (ly / 2 - .035), lz / 2), .06, cls=GUNMETAL, caps=False)
    for sz in (-1, 1):
        for sy in (1,) if light else (-1, 1):
            g.beam(c + v(-lx / 2, sy * (ly / 2 - .035), sz * (lz / 2 - .035)), c + v(lx / 2, sy * (ly / 2 - .035), sz * (lz / 2 - .035)), .06, cls=GUNMETAL, caps=False)
        k = max(3, int(lx / (.22 if light else .14)))
        if light and sz * c[2] < 0 and abs(c[2]) > .3: continue  # that side faces the ship
        for i in range(k):
            x = -lx / 2 + .1 + (lx - .2) * (i + .5) / k
            g.slab(rect(c + v(x, 0, sz * (lz / 2 - .03)), X * sz, Y, (lx - .2) / k * .5, ly - .16), .025, .008, cls)
    for i in range(max(2, int(lx / .3))):
        k = max(2, int(lx / .3)); x = -lx / 2 + .1 + (lx - .2) * (i + .5) / k
        g.slab(rect(c + v(x, ly / 2 - .03, 0), X, -Z, .1, lz - .16), .025, .008, cls)


def bomb_drum(g, c, r=.36, L=.8, n=14):
    c = np.asarray(c, float)
    g.lathe(c - X * L / 2, X, [(0, 0), (0, r * .8), (.05, r), (L * .3, r), (L * .3, r * 1.06), (L * .38, r * 1.06), (L * .38, r), (L * .72, r), (L * .72, r * 1.06), (L * .8, r * 1.06), (L * .8, r), (L - .06, r), (L, r * .7), (L, 0)], n, YELLOW,
            edge=[0, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0, 1, 0])


def corvette_wren(low):
    s = Ship("corvette_wren", low); g = s.g
    T = (.62, -.62, .2)
    b = s.body([
        (-4.5, prof(1.5, -1.5, 1.8, 1.1, 1.1, tr=(.5, -.5, .1))),
        (-3.6, prof(2.5, -2.5, 2.5, 1.75, 1.75, tr=T)),
        (1.55, prof(2.55, -2.55, 2.55, 1.6, 1.6, tr=T)),
        (2.1, prof(2.4, -2.45, 1.75, 1.0, 1.0, 1.7, -1.7, tr=(.5, -.5, .15))),
        (3.6, prof(2.2, -2.35, 1.35, .7, .8, 1.3, -1.6, tr=(.3, -.5, .1))),
        (6.6, prof(.35, -1.5, .3, .15, .2, .1, -1.2, tr=(-.4, -.7, .04))),
    ], {UP: {**BELT, 'lens': (.9, 1.8), 'row_h': .8}, LO: {**BELT, 'lens': (.9, 1.8), 'row_h': .8}})
    b.chines(g, (1, 6), .06); b.collar(g, 1.2, .35, .15)
    s.stripe(b, 1, UP, .3, .9, .05, .1); s.stripe(b, 4, UP, 0, 1, .1, .2)
    g.block((6.55, -.62, 0), (.35, 1.35, .55), PAINT2, .04, .1, taper=.08)
    s.mounts()
    tower(g, (-1.35, 2.58, 0), (1.5, 1.05, 1.5), rake=.45, tiers=1, mast_h=1.5)
    fin(s, ((-4.6, -2.4), 1.7, 2.2), ((-6.5, -5.2), 3.5, 4.3), .2)
    fin(s, ((-4.6, -2.6), -1.8, 2.1), ((-6.0, -5.0), -3.2, 3.5), .18)
    for sd in (1, -1):
        g.cyl((2.4, -.9, sd * 1.75), (4.4, -1.0, sd * 1.25), .1, 8, GUNMETAL, ch=.02); g.cyl((4.4, -1.0, sd * 1.25), (5.1, -1.03, sd * 1.08), .05, 6, STEEL)
        whip(g, (2.9, 2.2, sd * .6), v(-.3, 1, sd * .2), 1.0)
    s.bells([(-5.75, .0, .95, .85), (-5.75, .0, -.95, .85)])
    s.done()


def corvette_dart(low):
    s = Ship("corvette_dart", low); g = s.g
    T = (.6, -.6, .18)
    b = s.body([
        (-5.4, prof(1.7, -1.1, 1.7, 1.0, 1.0, tr=(.5, -.4, .1))),
        (-4.6, prof(2.5, -1.7, 2.5, 1.75, 1.7, tr=T)),
        (-3.6, prof(2.55, -2.5, 2.55, 1.75, 1.75, tr=T)),
        (-.4, prof(2.55, -2.55, 2.5, 1.6, 1.75, tr=T)),
        (.62, prof(2.4, -2.5, 2.2, 1.0, 1.6, 1.4, -1.8, tr=(.45, -.45, .1))),
        (1.1, prof(2.35, -2.45, 1.5, .9, 1.0, 1.7, -1.8, tr=(.45, -.45, .1))),
        (3.6, prof(1.6, -2.35, 1.3, .7, .8, .9, -1.7, tr=(.2, -.5, .1))),
        (4.7, prof(1.1, -2.1, 1.1, .6, .7, .5, -1.5, tr=(.0, -.5, .08))),
        (9.2, prof(-.2, -.95, .22, .12, .15, -.35, -.85, tr=(-.5, -.62, .02))),
    ], {UP: {**BELT, 'lens': (.9, 1.8), 'row_h': .8}, LO: {**BELT, 'lens': (.9, 1.8), 'row_h': .8}})
    b.chines(g, (1, 6), .055); b.collar(g, -.6, .3, .12)
    s.stripe(b, 2, UP, .3, .9, .05, .12); s.stripe(b, 7, UP, 0, 1, .06, .12)
    s.mounts()
    tower(g, (.55, 2.5, 0), (1.3, .75, 1.3), rake=.6, tiers=1, mast_h=0)
    mast(g, (-3.6, 2.5, .9), 1.7, .04); 
    fin(s, ((-5.2, -2.4), -1.5, 2.2), ((-7.2, -5.8), -2.6, 4.9), .18)
    fin(s, ((-5.6, -3.9), 2.2, 1.0), ((-7.3, -6.3), 4.3, 1.5), .16)
    for sd in (1, -1):
        g.cyl((1.6, -.6, sd * 1.5), (5.6, -.7, sd * .95), .09, 8, GUNMETAL, ch=.02); g.cyl((5.6, -.7, sd * .95), (6.6, -.73, sd * .8), .045, 6, STEEL)
    s.bells([(-6.9, .35, 0, 1.0), (-6.1, .25, 1.45, .42), (-6.1, .25, -1.45, .42)])
    s.done()


def bomber_anvil(low):
    s = Ship("bomber_anvil", low); g = s.g
    T = (.7, -.7, .25)
    b = s.body([
        (-5.4, prof(1.7, -1.7, 2.1, 1.3, 1.3, tr=(.5, -.5, .1))),
        (-4.5, prof(2.4, -2.45, 2.6, 1.8, 1.8, tr=(.6, -.6, .15))),
        (-3.5, prof(2.56, -2.62, 3.06, 2.2, 2.3, tr=T)),
        (1.6, prof(2.56, -2.62, 3.06, 2.1, 2.3, tr=T)),
        (1.95, prof(2.5, -2.6, 2.5, 1.5, 1.8, 1.6, -1.9, tr=(.5, -.6, .15))),
        (3.6, prof(2.2, -2.5, 2.05, 1.1, 1.4, 1.2, -1.7, tr=(.3, -.6, .1))),
        (4.7, prof(1.9, -2.35, 1.7, .9, 1.1, .8, -1.6, tr=(.1, -.7, .1))),
        (5.9, prof(.5, -1.9, 1.35, .8, .9, .0, -1.4, tr=(-.3, -.8, .06))),
    ])
    b.chines(g, (1, 6), .07); b.collar(g, 1.25, .38, .17); b.collar(g, -3.6, .3, .14, PAINT2)
    s.stripe(b, 2, UP, .35, .75, .04, .28); s.stripe(b, 5, UP, .1, .9, .2, .32)
    # the anvil: a broad blunt beak
    g.hexa([v(4.9, -1.75, 2.1), v(7.0, -1.65, 1.35), v(7.0, -1.65, -1.35), v(4.9, -1.75, -2.1)], [v(4.9, -.35, 2.0), v(6.85, -.75, 1.25), v(6.85, -.75, -1.25), v(4.9, -.35, -2.0)], PAINT, .06)
    g.block((7.0, -1.2, 0), (.35, 1.05, 2.9), PAINT2, .05, .1, taper=.05)
    if not low: windows(g, rect(v(5.7, -.52, 0), X, -Z, 1, 1), 5, cw=0)
    s.mounts()
    tower(g, (-1.7, 2.62, 0), (1.9, 1.05, 2.1), rake=.4, tiers=1, mast_h=1.7)
    # bomb cradle under the belly
    for sd in (1, -1):
        g.beam((-4.1, -2.85, sd * 1.75), (.6, -2.85, sd * 1.75), .16, .5, PAINT, ch=.03)
        for i in range(4):
            x = -3.45 + i * 1.12
            bomb_drum(g, (x, -3.12, sd * .78), .46, .98, 8 if low else 16)
            if not low:
                for dx in (-.25, .25): g.torus((x + dx, -3.12, sd * .78), X, .5, .035, 12, 4, GUNMETAL, arc=(.5, 1))
    for i in range(5): g.beam((-4.0 + i * 1.12, -2.75, 1.75), (-4.0 + i * 1.12, -2.75, -1.75), .12, .3, GUNMETAL)
    for sd in (1, -1):
        g.hexa([v(-5.6, -.9, sd * 2.3), v(-3.4, -.9, sd * 3.0), v(-3.4, -.4, sd * 3.0), v(-5.6, -.4, sd * 2.3)][::sd], [v(-6.4, -.8, sd * 3.6), v(-4.8, -.8, sd * 4.1), v(-4.8, -.55, sd * 4.1), v(-6.4, -.55, sd * 3.6)][::sd], PAINT, .03)
        whip(g, (-4.4, 2.4, sd * 1.2), v(-.3, 1, sd * .2), 1.2)
    s.bells([(-6.9, .75, 1.0, .72), (-6.9, .75, -1.0, .72), (-6.9, -.85, 1.0, .72), (-6.9, -.85, -1.0, .72)])
    s.done()


def bomber_kestrel(low):
    s = Ship("bomber_kestrel", low); g = s.g
    T = (.7, -.7, .25)
    b = s.body([
        (-5.9, prof(1.5, -1.9, 2.4, 1.5, 1.5, tr=(.4, -.6, .1))),
        (-5.0, prof(2.3, -2.55, 3.0, 1.9, 2.2, 1.3, tr=(.6, -.6, .15))),
        (-3.0, prof(2.56, -2.6, 3.06, 2.1, 2.3, tr=T)),
        (1.1, prof(2.56, -2.6, 3.06, 2.1, 2.2, tr=T)),
        (2.2, prof(2.45, -2.5, 2.4, 1.2, 1.4, 1.4, -1.6, tr=(.5, -.6, .15))),
        (4.1, prof(2.0, -2.3, 1.6, .8, .9, .9, -1.5, tr=(.2, -.6, .1))),
        (5.1, prof(1.4, -2.2, 1.2, .6, .7, .5, -1.4, tr=(.0, -.7, .08))),
        (8.6, prof(-.45, -1.35, .3, .15, .2, -.6, -1.2, tr=(-.8, -1., .03))),
    ])
    b.chines(g, (1, 6), .065); b.collar(g, .75, .35, .16)
    s.stripe(b, 2, UP, .35, .75, .04, .2); s.stripe(b, 6, UP, .1, .95, .1, .16)
    s.mounts()
    tower(g, (1.15, 2.5, 0), (1.6, .8, 1.7), rake=.7, tiers=1, mast_h=0)
    mast(g, (-3.4, 2.6, 0), 1.7, .045, dish=.2)
    fin(s, ((-5.9, -3.0), -1.3, 2.8), ((-8.0, -6.3), -2.3, 6.1), .24)
    fin(s, ((-6.0, -4.2), 1.6, 2.1), ((-7.8, -6.7), 3.6, 2.9), .18)
    for i in range(3):
        for sd in (1, -1):
            bomb_drum(g, (-3.0 + i * 1.2, -2.85, sd * .6), .42, 1.0, 8 if low else 16)
    for sd in (1, -1):
        g.beam((-3.9, -2.75, sd * 1.35), (.3, -2.75, sd * 1.35), .3, .5, PAINT, ch=.05)
        g.beam((-3.9, -2.75, sd * .06), (.3, -2.75, sd * .06), .1, .4, GUNMETAL)
    s.bells([(-7.5, -.2, 1.35, 1.0), (-7.5, -.2, -1.35, 1.0)])
    s.done()

def destroyer_lark(low):
    s = Ship("destroyer_lark", low); g = s.g
    T = (.85, -.85, .32)
    b = s.body([
        (-8.1, prof(1.9, -1.8, 2.3, 1.4, 1.4, tr=(.6, -.6, .15))),
        (-6.75, prof(2.4, -2.3, 2.7, 1.7, 1.7, tr=(.6, -.6, .15))),
        (-6.75, prof(3.3, -3.1, 3.4, 2.2, 2.2, tr=(.85, -.85, .3))),
        (-5.5, prof(3.62, -3.55, 3.62, 2.5, 2.45, tr=T)),
        (-4.7, prof(3.62, -3.65, 3.62, 2.5, 2.55, tr=T)),
        (-.4, prof(3.62, -3.65, 3.62, 2.5, 2.55, tr=T)),
        (2.65, prof(3.5, -3.6, 3.6, 2.0, 2.35, 2.2, -2.35, tr=T)),
        (2.65, prof(3.25, -3.25, 2.5, 1.3, 2.1, 1.9, -2.5, tr=(.6, -.6, .2))),
        (3.7, prof(3.1, -3.25, 2.45, 1.15, 2.05, 1.7, -2.5, tr=(.6, -.6, .2))),
        (5.7, prof(1.95, -3.1, 1.75, .9, 1.05, 1.1, -2.0, tr=(.35, -.55, .15))),
        (7.0, prof(1.35, -2.3, 1.35, .7, .8, .75, -1.5, tr=(.2, -.5, .12))),
        (10.2, prof(.45, -1.0, .42, .22, .25, .25, -.7, tr=(-.15, -.35, .05))),
    ])
    b.chines(g, (1, 6), .07)
    b.collar(g, 2.2, .42, .20)
    b.collar(g, -6.6, .34, .2, PAINT)
    s.stripe(b, 4, UP, .55, .85, .02, .24); s.stripe(b, 9, UP, 0, 1, .1, .2); s.frames(b, (-3.5, -.5))
    # armoured prow cap and hawse
    g.block((10.25, -.28, 0), (.5, 1.6, .95), PAINT2, .05, .14, taper=.1)
    for sd in (1, -1):
        g.cyl((6.9, -.9, sd * 1.2), (8.9, -.55, sd * .95), .13, 10, GUNMETAL, ch=.03)
        g.cyl((8.9, -.55, sd * .95), (9.25, -.49, sd * .92), .07, 8, STEEL)
        whip(g, (4.6, 2.35, sd * .6), v(.4, .8, sd * .25), 1.3)
    s.mounts()
    tower(g, (-1.05, 3.66, 0), (1.95, 2.3, 2.9), rake=.28, wing=.7)
    # stern house, exhaust trunks
    for sd in (1, -1):
        g.block((-5.75, 3.95, sd * 1.15), (1.3, .9, .8), PAINT, .05, .18, taper=.12); g.block((-5.75, 4.45, sd * 1.15), (.8, .25, .45), GUNMETAL, .03, .08)
        g.block((-1.05, 3.9, sd * 2.05), (3.0, .5, .55), PAINT, .04, .12, taper=.06)
        pipes(g, rect(v(.9, 3.66, sd * 2.0), X, -Z, 2.2, .4), 3, .04)
        whip(g, (-6.3, 3.8, sd * 1.2), v(-.25, 1, sd * .2), 1.5)
    s.bells([(-9.4, y, z, .82) for y in (.95, -.85) for z in (1.15, -1.15)])
    # keel fin
    g.hexa([v(-5.6, -3.4, .3), v(-4.0, -3.4, .3), v(-4.0, -3.4, -.3), v(-5.6, -3.4, -.3)][::-1],
           [v(-6.4, -5.0, .1), v(-5.2, -5.0, .1), v(-5.2, -5.0, -.1), v(-6.4, -5.0, -.1)][::-1], PAINT, .03)
    s.done()


def destroyer_shrike(low):
    s = Ship("destroyer_shrike", low); g = s.g
    T = (.85, -.85, .32)
    b = s.body([
        (-8.4, prof(1.7, -1.8, 1.8, 1.1, 1.1, tr=(.6, -.6, .15))),
        (-7.15, prof(1.9, -2.0, 2.0, 1.2, 1.2, tr=(.6, -.6, .15))),
        (-7.15, prof(2.7, -3.3, 2.6, 1.6, 1.9, tr=(.8, -.8, .2))),
        (-5.2, prof(3.6, -3.6, 2.6, 1.9, 1.9, tr=(.8, -.8, .2))),
        (-5.05, prof(3.62, -3.64, 3.6, 2.5, 2.5, tr=T)),
        (.05, prof(3.62, -3.64, 3.6, 2.4, 2.4, tr=T)),
        (1.05, prof(3.6, -3.5, 3.3, 1.8, 1.8, 2.2, -2.2, tr=(.8, -.8, .2))),
        (1.05, prof(3.5, -3.4, 2.5, 1.5, 1.6, 2.4, -2.3, tr=(.6, -.6, .2))),
        (4.2, prof(3.0, -3.1, 2.4, 1.0, 1.1, 1.4, -1.7, tr=(.5, -.6, .2))),
        (5.2, prof(1.7, -2.2, 2.1, 1.0, 1.0, 1.0, -1.4, tr=(.4, -.5, .15))),
        (7.2, prof(1.4, -1.5, 1.3, .7, .7, .8, -.95, tr=(.2, -.4, .1))),
        (11.8, prof(.35, -.45, .3, .15, .15, .2, -.3, tr=(.05, -.12, .03))),
    ])
    b.chines(g, (1, 6), .065); b.collar(g, .6, .4, .18)
    s.stripe(b, 4, UP, .5, .8, .02, .3); s.stripe(b, 10, UP, 0, 1, .08, .16); s.stripe(b, 7, UP, .1, .95, .1, .15); s.frames(b, (-3.75, -1.2))
    # lower jaw, two long prongs under the nose
    for sd in (1, -1):
        g.hexa([v(4.0, -3.3, sd * 1.5), v(4.0, -2.2, sd * 1.9), v(4.0, -2.2, sd * .9), v(4.0, -3.3, sd * .7)][::-sd], [v(9.8, -2.15, sd * .75), v(9.8, -1.85, sd * .8), v(9.8, -1.85, sd * .55), v(9.8, -2.15, sd * .5)][::-sd], PAINT, .04)
        g.cyl((9.6, -2.0, sd * .65), (11.0, -1.85, sd * .6), .05, 6, STEEL)
        whip(g, (-6.4, 3.0, sd * .8), v(-.3, 1, sd * .25), 1.6)
        g.block((-2.5, 3.85, sd * 2.0), (3.2, .5, .5), PAINT, .04, .12, taper=.06)
        g.block((3.0, -.1, sd * 2.55), (1.6, .5, .3), PAINT2, .04, .06)
    s.mounts()
    tower(g, (-2.45, 3.66, 0), (2.2, 1.9, 2.3), rake=.55, wing=.6, mast_h=2.1)
    fin(s, ((-7.6, -4.9), -2.2, 2.2), ((-9.6, -8.0), -3.6, 5.6), .24)
    fin(s, ((-7.6, -5.6), 2.8, 1.2), ((-9.3, -8.2), 5.3, 1.9), .2)
    s.bells([(-10.2, 0, 0, 1.25), (-9.2, .95, 1.4, .5), (-9.2, .95, -1.4, .5), (-9.2, -1.0, 1.4, .5), (-9.2, -1.0, -1.4, .5)])
    s.done()


CIT = dict(row_h=1.15, lens=(1.7, 4.2), th=(.14, .27), ch=.04, gap=.055, p_split=.14, p_slot=.16, p_win=.22, p_vent=.06, p_recess=.12, p_open=.05, p_alt=.12)


def cruiser_bastion(low):
    s = Ship("cruiser_bastion", low); g = s.g
    T = (1.0, -1.0, .38)
    b = s.body([
        (-8.2, prof(2.7, -2.4, 3.3, 2.3, 2.2, tr=(.8, -.8, .2))),
        (-7.0, prof(3.0, -2.7, 3.5, 2.4, 2.3, tr=(.8, -.8, .2))),
        (-7.0, prof(4.3, -4.0, 4.4, 3.1, 3.0, tr=T)),
        (-5.6, prof(4.6, -4.5, 4.6, 3.4, 3.3, tr=T)),
        (1.6, prof(4.6, -4.62, 4.6, 3.3, 3.4, tr=T)),
        (2.6, prof(4.55, -4.55, 4.6, 2.5, 2.7, 2.4, -2.6, tr=T)),
        (2.6, prof(4.5, -4.4, 3.7, 2.2, 2.5, 3.0, -3.0, tr=(.9, -.9, .3))),
        (3.55, prof(4.45, -4.3, 3.1, 1.8, 2.0, 2.8, -2.8, tr=(.8, -.8, .2))),
        (3.55, prof(4.4, -4.2, 2.62, 1.6, 1.8, 3.0, -2.9, tr=(.7, -.7, .2))),
        (6.7, prof(4.3, -2.7, 2.4, 1.2, 1.3, 3.0, -1.6, tr=(.7, -.6, .2))),
        (8.6, prof(2.6, -2.2, 1.9, .9, 1.0, 1.6, -1.3, tr=(.4, -.5, .15))),
        (10.8, prof(.6, -1.8, 1.25, .7, .8, .2, -1.2, tr=(-.1, -.7, .1))),
    ], {UP: CIT, LO: CIT})
    b.chines(g, (1, 6), .09); b.collar(g, 2.1, .45, .24); b.collar(g, -6.85, .4, .24); b.collar(g, 6.3, .35, .14)
    s.stripe(b, 3, UP, .62, .84, .02, .2); s.stripe(b, 9, UP, .1, .9, .12, .2); s.frames(b, (-3.72, -.28), .4, .34)
    # ram
    g.hexa([v(9.9, -1.8, 1.25), v(9.9, .2, 1.3), v(9.9, .2, -1.3), v(9.9, -1.8, -1.25)][::-1], [v(12.6, -1.7, .3), v(12.6, -.8, .3), v(12.6, -.8, -.3), v(12.6, -1.7, -.3)][::-1], PAINT2, .06)
    s.mounts()
    # citadel astern: a broad keep with two shoulder towers
    tower(g, (-5.75, 4.66, 0), (2.3, 3.5, 3.2), rake=.18, tiers=3, wing=.8, mast_h=2.2)
    for sd in (1, -1):
        tower(g, (-5.5, 4.5, sd * 2.55), (2.0, 1.7, 1.5), rake=.2, tiers=2, band=False, mast_h=0, side_rake=.1)
        g.block((-1.2, 4.85, sd * 2.75), (5.4, .55, .8), PAINT, .05, .16, taper=.08)
        g.block((3.7, 4.55, sd * 1.35), (2.4, .4, .5), PAINT2, .04, .1, taper=.05)
        whip(g, (5.9, 4.3, sd * .8), v(.3, 1, sd * .2), 1.6)
        g.cyl((6.2, .9, sd * 2.5), (8.4, .6, sd * 2.05), .13, 10, GUNMETAL, ch=.03)
        # lower casemates
        g.block((-1.5, -3.3, sd * 4.35), (6.2, .9, .6), PAINT, .06, .2, taper=.0)
        if not low:
            for k in range(6): slot(g, rect(v(-4 + k * 1.0, -3.3, sd * 4.65), X * sd, Y, .8, .6), .45, .22)
    s.bells([(-9.7, y, z, .95) for y in (1.25, -1.0) for z in (2.05, 0, -2.05)])
    s.done()


def cruiser_halberd(low):
    s = Ship("cruiser_halberd", low); g = s.g
    T = (1.0, -1.0, .38)
    b = s.body([
        (-8.6, prof(2.5, -2.2, 2.7, 1.8, 1.7, tr=(.8, -.8, .2))),
        (-6.9, prof(2.9, -2.6, 3.0, 2.0, 1.9, tr=(.8, -.8, .2))),
        (-6.9, prof(3.9, -3.6, 3.9, 2.4, 2.2, tr=(1.0, -1.0, .34))),
        (-5.4, prof(4.4, -4.4, 4.58, 3.0, 2.9, 2.6, -2.7, tr=T)),
        (-3.6, prof(4.6, -4.6, 4.6, 3.4, 3.3, tr=T)),
        (.6, prof(4.6, -4.6, 4.6, 3.4, 3.3, tr=T)),
        (2.6, prof(4.55, -4.4, 4.5, 3.2, 2.4, 3.0, -2.0, tr=T)),
        (3.2, prof(4.5, -4.3, 3.5, 2.2, 2.0, 3.0, -2.2, tr=(.8, -.8, .25))),
        (4.6, prof(4.4, -4.2, 2.5, 1.4, 1.2, 2.6, -2.6, tr=(.7, -.7, .2))),
        (6.6, prof(4.3, -3.2, 1.7, 1.0, .8, 3.0, -2.0, tr=(.5, -.5, .15))),
        (9.4, prof(3.6, -4.2, .55, .28, .28, 3.0, -3.4, tr=(.2, -.6, .06))),
    ], {UP: CIT, LO: CIT})
    b.chines(g, (1, 6), .085); b.collar(g, 2.75, .4, .2); b.collar(g, -6.75, .4, .22)
    s.stripe(b, 4, UP, .62, .84, .02, .3); s.stripe(b, 9, UP, .05, .95, .2, .3); s.stripe(b, 9, LO, .05, .95, .2, .3)
    # the axe: a tall blade that carries the bow
    bl = [v(8.4, 5.0, 0), v(8.0, -5.6, 0), v(10.6, -4.6, 0), v(11.5, -1.6, 0), v(11.4, 1.4, 0), v(10.4, 4.0, 0)]
    for sd in (1, -1):
        A = np.array([p + v(0, 0, sd * .34) for p in bl[:2]] + [p + v(0, 0, sd * .05) for p in bl[2:]])
        if newell(A)[2] * sd < 0: A = A[::-1]
        g.poly(A, PAINT2)
        c = A.mean(0)
        for i in range(6):
            pass
        q = [v(8.5, 1.2, sd * .33), v(11.2, 1.1, sd * .08), v(10.2, 3.7, sd * .08), v(8.5, 4.6, sd * .33)]
        q2 = [v(8.4, -5.1, sd * .33), v(10.4, -4.3, sd * .08), v(11.2, -1.7, sd * .08), v(8.45, -1.6, sd * .33)]
        q3 = [v(8.45, -1.4, sd * .33), v(11.25, -1.5, sd * .08), v(11.2, .9, sd * .08), v(8.5, 1.0, sd * .33)]
        for k, r in enumerate((q, q2, q3)):
            r = np.array(r)
            if sd < 0: r = r[::-1]; r = np.roll(r, 1, 0) if abs(unit(r[1] - r[0])[0]) < .5 else r
            if newell(r)[2] * sd < 0: r = r[::-1]
            plating(g, r, rows=2, lens=(1., 2.), th=(.06, .1), p_open=0, p_win=0, cls=PAINT)
    for a, c in zip(bl[2:], bl[3:]): g.beam(a, c, .16, .2, STEEL, up=Z, ch=.05)
    g.beam(bl[1], bl[2], .3, .2, PAINT, up=Z, ch=.05); g.beam(bl[0], bl[5], .3, .2, PAINT, up=Z, ch=.05)
    s.mounts()
    tower(g, (-4.75, 4.62, 0), (2.9, 3.7, 2.6), rake=.42, tiers=3, wing=1.0, mast_h=2.4)
    for sd in (1, -1):
        # broadside casemate over and under the big mounts
        g.block((-1.4, 2.05, sd * 4.55), (8.4, .75, .75), PAINT, .07, .22, taper=.0)
        g.block((-1.4, -2.05, sd * 4.55), (8.4, .75, .75), PAINT, .07, .22, taper=.0)
        if not low:
            for k in range(8):
                for y in (2.05, -2.05): slot(g, rect(v(-5 + k * 1.04, y, sd * 4.925), X * sd, Y, .8, .6), .4, .16)
        whip(g, (4.6, 4.4, sd * .9), v(.3, 1, sd * .2), 1.7); whip(g, (-6.3, 3.9, sd * 1.4), v(-.3, 1, sd * .2), 1.7)
        g.block((.3, 4.85, sd * 2.6), (4.6, .5, .7), PAINT, .05, .15, taper=.08)
    s.bells([(-10.6, .15, 1.35, 1.25), (-10.6, .15, -1.35, 1.25), (-9.6, 1.9, 0, .6), (-9.6, -1.65, 0, .6)])
    s.done()


def runway(g, x0, x1, z0, z1, y, th=.4, low=False, overhang=.35):
    """Flight deck: armoured slab with plank plating, centre marks, edge lamps and trusses beneath."""
    sg = 1 if z1 > 0 else -1
    p = np.array([v(x0, y - th, max(z0, z1)), v(x1 - 1.2, y - th, max(z0, z1)), v(x1, y - th, max(z0, z1) - .9), v(x1, y - th, min(z0, z1) + .9), v(x1 - 1.2, y - th, min(z0, z1)), v(x0, y - th, min(z0, z1))])
    t = g.slab(p, th, .06, PAINT2); g.poly(p[::-1], STRUCT)
    zc = (z0 + z1) / 2; w = abs(z1 - z0)
    q = np.array([v(x0 + .15, y, zc + w * .42), v(x1 - 1.3, y, zc + w * .42), v(x1 - 1.3, y, zc - w * .42), v(x0 + .15, y, zc - w * .42)])
    plating(g, q, row_h=.62, lens=(1.2, 2.6), th=(.02, .035), p_open=0, p_split=0, p_win=0, p_box=0, p_vent=0, p_slot=.04, p_hatch=0, p_recess=0, cls=PAINT2, alt=GUNMETAL)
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


def carrier_rookery(low):
    s = Ship("carrier_rookery", low); g = s.g
    T = (1.0, -1.0, .38)
    FL = {**DECKP, 'p_box': .1}
    b = s.body([
        (-7.3, prof(2.2, -2.3, 4.2, 3.3, 3.1, tr=(.8, -.8, .2))),
        (-6.0, prof(2.5, -2.6, 4.4, 3.4, 3.2, tr=(.8, -.8, .2))),
        (-6.0, prof(3.5, -3.7, 5.1, 4.1, 3.9, tr=T)),
        (-4.6, prof(4.1, -4.5, 5.58, 4.5, 4.3, tr=T)),
        (-3.6, prof(4.5, -4.6, 5.6, 4.6, 4.5, tr=T)),
        (.6, prof(4.5, -4.6, 5.6, 4.5, 4.4, tr=T)),
        (2.6, prof(4.5, -4.5, 5.55, 3.5, 3.4, 2.6, -2.7, tr=T)),
        (2.6, prof(4.5, -4.4, 4.5, 3.3, 3.2, 3.3, -3.2, tr=(.9, -.9, .3))),
        (3.6, prof(4.4, -4.2, 4.4, 2.6, 2.5, 2.4, -2.4, tr=(.8, -.8, .3))),
        (4.6, prof(4.3, -3.4, 3.4, 2.4, 1.8, 2.6, -1.9, tr=(.7, -.7, .2))),
        (5.7, prof(4.2, -2.6, 2.5, 1.5, 1.3, 2.4, -1.5, tr=(.6, -.6, .2))),
        (10.6, prof(1.4, -1.3, .7, .4, .4, .9, -.8, tr=(.3, -.4, .08))),
    ], {UP: CIT, LO: CIT, 'top': FL})
    b.chines(g, (1, 6), .08); b.collar(g, 2.1, .45, .2); b.collar(g, -5.85, .4, .22)
    s.stripe(b, 10, UP, .05, .95, .1, .16); s.stripe(b, 4, UP, .6, .84, .05, .3); s.frames(b, (-2.8, .62), .4, .32)
    # twin flight decks either side of the gun line, the port one far longer
    runway(g, -8.6, 8.4, -6.9, -2.0, 4.95, low=low)
    runway(g, -7.4, 3.0, 2.05, 3.1, 4.8, .3, low=low)
    for x in (-6.6, -4.4, -2.2, 0, 2.2, 4.4, 6.4):
        g.beam((x, 4.5, -6.6), (x, 2.2, -5.45 if x < 2.6 else -3.6), .18, .24, PAINT2, up=X)
        if not low: g.beam((x, 4.5, -6.7), (x, 4.5, -2.0), .14, .2, GUNMETAL)
    s.mounts()
    tower(g, (-.4, 4.55, 4.1), (3.0, 3.6, 1.8), rake=.3, tiers=3, wing=.4, mast_h=2.4, side_rake=.06)
    tower(g, (-3.4, 4.55, 4.2), (1.8, 1.7, 1.6), rake=.25, tiers=2, band=False, mast_h=1.4, side_rake=.05)
    for sd in (1, -1):
        for x in (-3.75, -1.85, -.2, 1.45): bay(g, (x, -2.35, sd * 5.62), sd, 1.5, 1.25)
        whip(g, (6.5, 3.6, sd * .8), v(.3, 1, sd * .2), 1.6)
        g.cyl((6.2, .6, sd * 2.3), (8.6, .4, sd * 1.55), .12, 10, GUNMETAL, ch=.03)
    s.bells([(-8.9, .5, z, .98) for z in (3.1, 1.05, -1.05, -3.1)] + [(-8.4, -1.45, 1.9, .55), (-8.4, -1.45, -1.9, .55)])
    s.done()


def carrier_gantry(low):
    s = Ship("carrier_gantry", low); g = s.g
    T = (1.0, -1.0, .38)
    b = s.body([
        (-7.8, prof(2.3, -2.5, 4.1, 3.2, 3.1, tr=(.8, -.8, .2))),
        (-6.4, prof(2.6, -2.8, 4.3, 3.3, 3.2, tr=(.8, -.8, .2))),
        (-6.4, prof(3.9, -4.5, 4.8, 3.6, 3.6, tr=T)),
        (-4.9, prof(4.5, -4.6, 5.6, 4.0, 4.4, 2.8, tr=T)),
        (1.1, prof(4.55, -4.6, 5.6, 4.0, 4.0, 2.9, -3.2, tr=T)),
        (2.08, prof(4.5, -4.5, 5.55, 3.3, 3.0, 2.4, -2.6, tr=T)),
        (2.08, prof(4.4, -4.4, 3.65, 2.4, 2.6, 3.2, -3.4, tr=(.9, -.9, .3))),
        (4.1, prof(4.3, -4.3, 3.4, 1.7, 2.3, 2.6, -3.0, tr=(.8, -.8, .2))),
        (5.1, prof(4.3, -2.8, 2.6, 1.3, 1.6, 2.4, -1.6, tr=(.6, -.7, .2))),
        (6.2, prof(4.2, -2.5, 2.4, 1.2, 1.4, 2.3, -1.5, tr=(.6, -.7, .2))),
        (7.6, prof(2.2, -2.0, 1.7, 1.0, 1.0, 1.4, -1.3, tr=(.4, -.5, .15))),
    ], {UP: CIT, LO: CIT})
    b.chines(g, (1, 6), .08); b.collar(g, 1.6, .45, .2); b.collar(g, -6.25, .4, .22)
    s.stripe(b, 3, UP, .6, .84, .02, .14); s.frames(b, (-5.4, -2.5, .5), .4, .32)
    if not low: windows(g, rect(v(7.62, .3, 0), -Z, Y, 2.4, 1), 9, cw=.5)
    # dock arms reaching past the bow, with a slip between them
    for sd in (1, -1):
        a = Body([(-1.4, prof(2.9, 1.2, .5, .35, .35, tr=(2.2, 1.9, .06))), (3.0, prof(3.0, 1.0, .62, .4, .4, tr=(2.2, 1.8, .1))), (10.2, prof(2.8, 1.0, .55, .35, .35, tr=(2.2, 1.7, .1))), (11.4, prof(2.2, 1.0, .3, .2, .2, tr=(1.7, 1.5, .02)))])
        t = Geo(5 + sd); a.shell(t, STRUCT)
        a.clad(t, {**STY, UP: {**BELT, 'rows': 1}, LO: {**BELT, 'rows': 1}, 'top': {**DECKP, 'rows': 1}, SHO: {**SHOULD, 'rows': 1}, BIL: {**SHOULD, 'rows': 1}, 'bot': {**KEEL, 'rows': 1}})
        g.add(t, t=(0, 0, sd * 5.35))
        for x in (3.6, 5.2, 6.8, 8.4, 9.8): g.block((x, 1.95, sd * 4.72), (.3, .16, .1), LAMP if x != 6.8 else YELLOW, .01)
        g.beam((-1.0, 1.6, sd * 5.4), (-1.0, .2, sd * 5.4), .7, .5, PAINT2)
        for x in (3.0, 4.4): g.beam((x, 2.0, sd * 5.0), (x, 2.0, sd * 3.2), .4, .6, PAINT2, ch=.05)
        whip(g, (-6.6, 3.7, sd * 2.0), v(-.3, 1, sd * .2), 1.7)
        for x in (-3.4, -1.7, 0.): bay(g, (x, -2.45, sd * 5.62), sd, 1.5, 1.2)
    # travelling cranes over the slip
    for x in (4.2, 9.0):
        for sd in (1, -1): g.truss((x, 2.7, sd * 5.35), (x, 6.3, sd * 5.35), .55, 4, .06, STEEL, detail=not low)
        g.truss((x, 6.4, 5.8), (x, 6.4, -5.8), .7, 11, .06, STEEL, detail=not low)
        g.block((x, 6.0, 1.2), (.9, .45, .9), YELLOW, .04, .1)
        g.cyl((x, 5.8, 1.2), (x, 4.9, 1.2), .03, 5, GUNMETAL); g.block((x, 4.8, 1.2), (.3, .2, .3), GUNMETAL, .03)
    s.mounts()
    tower(g, (-5.5, 4.4, 2.5), (1.8, 2.9, 2.0), rake=.25, tiers=2, wing=.5, mast_h=2.2)
    g.block((-.9, 4.8, 3.2), (4.6, .6, .8), PAINT, .05, .16, taper=.08); g.block((-1.6, 4.8, -3.2), (6.0, .6, .8), PAINT, .05, .16, taper=.08)
    s.bells([(-9.4, .6, z, .97) for z in (3.0, 1.0, -1.0, -3.0)] + [(-8.9, -1.55, 0, .7)])
    s.done()


def hauler_mule(low):
    s = Ship("hauler_mule", low); g = s.g
    T = (.7, -.7, .2)
    BARE = {**BELT, 'p_open': .2, 'cls': PAINT2, 'alt': GUNMETAL}
    b = s.body([
        (-6.6, prof(1.6, -1.6, 2.0, 1.3, 1.3, tr=(.5, -.5, .1))),
        (-5.5, prof(2.45, -2.45, 2.5, 1.8, 1.8, tr=(.6, -.6, .15))),
        (-4.5, prof(2.5, -2.5, 3.0, 2.2, 2.2, tr=T)),
        (-2.9, prof(2.5, -2.5, 3.0, 2.2, 2.2, tr=T)),
        (-2.9, prof(2.35, -2.35, 2.75, 2.3, 2.3, tr=T)),
        (1.7, prof(2.35, -2.35, 2.75, 2.3, 2.3, tr=T)),
        (1.7, prof(2.5, -2.5, 3.0, 2.2, 2.2, tr=T)),
        (2.6, prof(2.5, -2.5, 2.95, 1.9, 1.9, tr=T)),
        (3.0, prof(2.45, -2.45, 2.2, 1.3, 1.4, 1.6, -1.7, tr=(.5, -.5, .1))),
        (4.6, prof(2.2, -2.35, 1.8, 1.0, 1.1, 1.3, -1.5, tr=(.4, -.5, .1))),
        (5.7, prof(1.9, -2.2, 1.45, .8, .9, 1.0, -1.4, tr=(.2, -.5, .1))),
        (7.4, prof(.1, -1.6, .9, .5, .5, -.2, -1.1, tr=(-.5, -.8, .06))),
    ], {(4, UP): BARE, (4, LO): BARE, (4, 'top'): BARE, (4, SHO): BARE, (4, BIL): BARE})
    b.chines(g, (1, 6), .06); b.collar(g, 1.72, .3, .14); b.collar(g, -3.3, .3, .14)
    s.stripe(b, 1, UP, .3, .8, .15, .4); s.stripe(b, 7, UP, .1, .95, .3, .45)
    r = Geo(9).rng
    pal = [BLUE, BLUE, PAINT, PAINT2, BLUE, GUNMETAL]
    # freight: two tiers on the back, one row slung each side and under the keel
    for i in range(4):
        x = -2.3 + i * 1.12
        for z in (-1.45, -.48, .48, 1.45): container(g, (x, 2.9, z), (1.06, .92, .92), r.choice(pal), low, True)
        if i < 3:
            for z in (-.96, 0, .96): container(g, (x + .56, 3.84, z), (1.06, .92, .92), r.choice(pal), low, True)
        for z in (-.98, 0, .98): container(g, (x, -2.9, z), (1.06, .92, .92), r.choice(pal), low, True)
        if abs(x - .5) > .9:
            for sd in (1, -1):
                for y in (-1.0, 0, 1.0): container(g, (x, y, sd * 3.2), (1.06, .92, .86), r.choice(pal), low, True)
    for x in (-2.95, 1.75):
        for sd in (1, -1):
            g.beam((x, 4.4, sd * 2.1), (x, -3.4, sd * 2.1), .14, .2, PAINT, up=X); g.beam((x, 4.4, sd * 2.1), (x, 2.0, sd * 3.0), .1, .14, STEEL, up=X)
        g.beam((x, 4.4, 2.1), (x, 4.4, -2.1), .16, .2, PAINT, up=X)
    s.mounts()
    tower(g, (4.05, 2.35, 0), (1.5, 1.0, 1.8), rake=.5, tiers=1, mast_h=1.4)
    g.block((7.4, -.75, 0), (.4, 1.3, 1.7), PAINT2, .05, .14, taper=.06)
    for sd in (1, -1): whip(g, (-5.0, 2.4, sd * 1.2), v(-.3, 1, sd * .2), 1.4)
    s.bells([(-8.0, 0, 1.05, .85), (-8.0, 0, -1.05, .85)])
    s.done()


def hauler_drover(low):
    s = Ship("hauler_drover", low); g = s.g
    T = (.7, -.7, .25)
    b = s.body([
        (-6.8, prof(1.4, -1.9, 2.3, 1.5, 1.5, tr=(.5, -.6, .1))),
        (-5.6, prof(2.4, -2.55, 3.0, 1.9, 2.2, 1.3, tr=(.6, -.6, .15))),
        (-4.5, prof(2.55, -2.6, 3.06, 2.2, 2.3, tr=T)),
        (2.6, prof(2.55, -2.6, 3.06, 2.2, 2.3, tr=T)),
        (3.6, prof(2.45, -2.5, 2.6, 1.5, 1.6, 1.4, -1.7, tr=(.6, -.6, .2))),
        (4.6, prof(2.3, -2.4, 2.2, 1.2, 1.3, 1.2, -1.6, tr=(.5, -.6, .15))),
        (6.0, prof(1.8, -2.3, 1.8, 1.0, 1.1, .9, -1.5, tr=(.3, -.6, .1))),
    ], {UP: CIT, LO: CIT})
    b.chines(g, (1, 6), .075); b.collar(g, 2.2, .4, .2); b.collar(g, -4.6, .35, .18, PAINT2)
    s.stripe(b, 2, UP, .4, .75, .04, .2)
    # plough bow
    for sd in (1, -1):
        g.hexa([v(5.6, -2.7, sd * 2.7), v(7.7, -2.5, 0), v(7.5, -2.5, 0), v(5.3, -2.7, sd * 2.6)][::sd], [v(5.6, .6, sd * 2.5), v(7.0, .3, 0), v(6.8, .3, 0), v(5.3, .6, sd * 2.4)][::sd], PAINT, .04)
        q = np.array([v(5.65, -2.4, sd * 2.62), v(7.6, -2.25, sd * .08), v(6.98, .1, sd * .08), v(5.66, .35, sd * 2.46)])
        if newell(q)[2] * sd < 0: q = q[::-1]
        plating(g, q, rows=2, lens=(.8, 1.4), th=(.08, .12), p_open=0, p_win=0, cls=PAINT2, alt=YELLOW, p_alt=.25)
        g.beam((4.5, -1, sd * 1.9), (5.9, -1, sd * 1.7), .3, .4, STEEL)
    r = Geo(12).rng; pal = [ORANGE, PAINT, PAINT2, BLUE, GUNMETAL]
    for i in range(3):
        for z in (-1.45, -.48, .48, 1.45):
            container(g, (-3.9 + i * 1.12, 3.0, z), (1.06, .92, .92), r.choice(pal), low, True)
    for sd in (1, -1):
        # armoured blinds over the freight
        q = [v(-4.9, 2.4, sd * 2.75), v(-.75, 2.4, sd * 2.75), v(-1.0, 3.75, sd * 2.05), v(-4.6, 3.75, sd * 2.05)]
        q = np.array(q)
        if newell(q)[1] < 0: q = q[::-1]
        g.poly(q, STRUCT); plating(g, q if abs(unit(q[1] - q[0])[0]) > .9 else np.roll(q, 1, 0), rows=2, lens=(1., 1.8), th=(.08, .12), p_open=0, p_win=.1)
        fin(s, ((-6.4, -4.4), -.9, 2.8), ((-7.7, -6.7), -1.2, 4.2), .3)  if sd > 0 else None
        whip(g, (4.6, 2.3, sd * .7), v(.2, 1, sd * .2), 1.2)
    for i in range(4): container(g, (-3.9 + i * 1.0, -3.0, 0), (.94, .8, 2.6), GUNMETAL if i % 2 else PAINT2, low)
    s.mounts()
    tower(g, (3.55, 2.4, 0), (1.7, 1.35, 2.0), rake=.35, tiers=2, mast_h=1.5)
    s.bells([(-8.3, -.25, 1.3, .95), (-8.3, -.25, -1.3, .95), (-7.9, 1.0, 0, .45)])
    s.done()


ALL = {k: globals()[k] for k in HULLS if k in globals()}
if __name__ == "__main__":
    for k in sys.argv[1:] or ALL:
        ALL[k](False); ALL[k](True)
