"""Armour plating and surface detail."""
import math
import numpy as np
from .geo import *

LOW = False  # set by the hull script while it makes the far version


def lerp(a, b, t):
    return a + (b - a) * t


def bil(q, u, w):
    return lerp(lerp(q[0], q[1], u), lerp(q[3], q[2], u), w)


def cell(q, u0, u1, w0, w1):
    return np.array([bil(q, u0, w0), bil(q, u1, w0), bil(q, u1, w1), bil(q, u0, w1)])


def sub(q, cu, cw, du, dw, lift=0.0, cut=0.0):
    """Rectangle inside a quad, placed in real units from its centre."""
    c, u, w, n, *_ = frame(q)
    return rect(c + u * cu + w * cw + n * lift, u, w, du, dw, cut)


# ---------------------------------------------------------------- small details; each takes the plate's top quad
def slot(g, q, du=None, dw=None, floor=STRUCT, cls=PAINT, cu=0, cw=0):
    c, u, w, n, DU, DW = frame(q)
    du = du or DU * .5; dw = dw or DW * .35
    p = sub(q, cu, cw, du, dw)
    t = g.slab(p, .022, 0, cls, top=False)
    i = inset(t, .02)
    for a in range(len(t)):
        b = (a + 1) % len(t)
        g.poly([t[a], t[b], i[b], i[a]], cls, 1)
        g.poly([i[a], i[b], i[b] - n * .018, i[a] - n * .018], STRUCT, 0)
    g.poly(i - n * .018, floor, 0, ao=.45)


def vent(g, q, du=None, dw=None, cls=PAINT, n_l=None, cu=0, cw=0):
    c, u, w, n, DU, DW = frame(q)
    du = du or DU * .6; dw = dw or DW * .6
    p = sub(q, cu, cw, du, dw)
    t = g.slab(p, .04, .012, cls, top=False)
    i = inset(t, .03)
    for a in range(4):
        b = (a + 1) % 4
        g.poly([t[a], t[b], i[b], i[a]], cls, .3)
        g.poly([i[a], i[b], i[b] - n * .035, i[a] - n * .035], STRUCT, 0)
    g.poly(i - n * .035, STRUCT, 0, ao=.2)
    k = n_l or max(3, int(du / .09))
    iu = du - .1; iw = dw - .1
    for a in range(k):
        x = (a + .5) / k * iu - iu / 2
        o = c + u * (cu + x) + w * cw + n * .012
        s = iu / k * .75
        g.poly([o - u * s / 2 - w * iw / 2 - n * .01, o + u * s / 2 - w * iw / 2 + n * .022, o + u * s / 2 + w * iw / 2 + n * .022, o - u * s / 2 + w * iw / 2 - n * .01], GUNMETAL, 0)


def hatch(g, q, du=.42, dw=.42, cls=PAINT2, cu=0, cw=0):
    p = sub(q, cu, cw, du, dw, 0, min(du, dw) * .22)
    c, u, w, n, *_ = frame(q)
    t = g.slab(p, .035, .015, cls)
    c = c + u * cu + w * cw + n * .035
    g.beam(c - u * du * .22 + n * .02, c + u * du * .22 + n * .02, .025, .025, GUNMETAL, up=n)


def windows(g, q, k=4, size=(.05, .032), pitch=.1, cu=0, cw=0, cls=WINDOW, rows=1, frame_cls=GUNMETAL):
    c, u, w, n, *_ = frame(q)
    L = k * pitch + .05
    H = rows * (size[1] + .04) + .03
    p = sub(q, cu, cw, L, H)
    t = g.slab(p, .02, .008, frame_cls)
    for r in range(rows):
        for a in range(k):
            if g.rng.random() < .16: continue
            o = c + u * (cu + (a - (k - 1) / 2) * pitch) + w * (cw + (r - (rows - 1) / 2) * (size[1] + .04)) + n * .024
            g.poly(rect(o, u, w, *size), cls, 0)


def lamp(g, q, cu=0, cw=0, du=.12, dw=.05, cls=LAMP):
    p = sub(q, cu, cw, du + .04, dw + .04)
    g.slab(p, .03, .01, GUNMETAL)
    c, u, w, n, *_ = frame(q)
    g.poly(rect(c + u * cu + w * cw + n * .034, u, w, du, dw), cls, 0)


def box(g, q, du, dw, h, cls=PAINT2, cu=0, cw=0, ch=.02, taper=0.0):
    return g.slab(sub(q, cu, cw, du, dw, 0, min(du, dw) * .12), h, ch, cls, taper=taper)


def pipes(g, q, k=2, r=.03, cls=STEEL, cw=0, span=1.0):
    if LOW: return
    c, u, w, n, du, dw = frame(q)
    for a in range(k):
        o = c + w * (cw + (a - (k - 1) / 2) * r * 2.6) + n * r * 1.1
        L = du * span / 2 * g.rng.uniform(.8, 1)
        g.pipe([o - u * L - n * r * 2, o - u * (L - r), o + u * (L - r), o + u * L - n * r * 2], r, 5, cls)
    for x in (-.5, .3):
        o = c + u * du * x * .7 * span + w * cw
        g.slab(rect(o, u, w, .05, r * 2.6 * k + .04), r * 2.4, .01, GUNMETAL)


def greeble(g, q, h=.1, dens=3.6, cls=(GUNMETAL, STRUCT, STEEL, PAINT2)):
    "Machinery in an open bay."
    if LOW: return
    c, u, w, n, du, dw = frame(q)
    r = g.rng
    k = int(min(6, max(2, du * dw * dens)))
    for a in range(k):
        x = r.uniform(.08, .5) * min(du, 1.0); y = r.uniform(.15, .55) * dw
        cu = r.uniform(-1, 1) * (du - x) / 2; cw = r.uniform(-1, 1) * (dw - y) / 2
        g.slab(rect(c + u * cu + w * cw, u, w, x, y), h * r.uniform(.3, 1), .01, r.choice(cls))
    if dw > .15:
        pipes(g, q, r.choice((1, 2)), min(.03, dw * .08), r.choice((STEEL, COPPER, GUNMETAL)), cw=r.uniform(-.3, .3) * dw, span=.95)


DEFAULT = dict(rows=None, row_h=.62, lens=(.8, 2.1), th=(.07, .17), gap=.035, ch=.018, cls=PAINT, alt=PAINT2, p_alt=.16, p_open=.07,
               p_slot=.16, p_vent=.07, p_hatch=.09, p_win=.09, p_box=.06, p_split=.16, p_lamp=.03, p_recess=.12, accent=0.0, margin=0.0, taper=0.0,
               skip=None, belt=None, slot=(.34, .13), blocks=False)


def plate(g, q, st, th=None, plain=False):
    """One armour plate with whatever sits on it."""
    r = g.rng
    _, _, _, _, du, dw = frame(q)
    if min(du, dw) < .06: return
    st = {**DEFAULT, **st}
    th = r.uniform(*st['th']) if th is None else th
    cls = st['alt'] if r.random() < st['p_alt'] else st['cls']
    x = r.random()
    big = du > .55 and dw > .33 and not plain
    if big and x < st['p_open']:
        g.poly(q, STRUCT, 0, ao=.5)
        greeble(g, inset(q, .05), th * .9)
        return
    x -= st['p_open']
    if big and x < st['p_split']:
        a = r.uniform(.35, .65)
        for z in (cell(q, 0, 1, 0, a), cell(q, 0, 1, a, 1)):
            g.slab(inset(z, st['gap'] / 2), th * r.uniform(.8, 1.15), st['ch'], cls)
        return
    x -= st['p_split']
    p = inset(q, st['gap'] / 2)
    if big and x < st['p_recess']:
        f = g.slab(p, th, st['ch'], cls, recess=(min(du, dw) * .16, th * .55, cls))
        if r.random() < .6: (vent if r.random() < .4 else slot)(g, f, cls=cls)
        return
    x -= st['p_recess']
    t = g.slab(p, th, st['ch'], cls, taper=st['taper'])
    if not big: return
    ox = r.choice((-1, 0, 1)) * du * .2
    for k, fn in (('p_slot', lambda: slot(g, t, min(st['slot'][0], du * .45), min(st['slot'][1], dw * .3), cls=cls, cu=ox if not st['blocks'] else 0, cw=dw * .16 if st['blocks'] else 0)),
                  ('p_vent', lambda: vent(g, t, min(.7, du * .55), min(.34, dw * .6), cls=cls, cu=ox)),
                  ('p_hatch', lambda: hatch(g, t, min(.4, du * .4), min(.36, dw * .62), cu=ox)),
                  ('p_win', lambda: windows(g, t, max(3, min(12, int(du * .7 / .1))), rows=2 if dw > .45 and r.random() < .5 else 1)),
                  ('p_box', lambda: box(g, t, du * .45, dw * .5, .08, cu=ox)),
                  ('p_lamp', lambda: lamp(g, t, cu=ox))):
        if x < st[k]:
            fn(); return
        x -= st[k]


def plating(g, q, **st):
    """Cover a quad (first edge along the ship) with staggered strakes of plate."""
    s = {**DEFAULT, **st}
    r = g.rng
    if s['margin']: q = inset(q, s['margin'])
    _, u, w, n, du, dw = frame(q)
    lu = max(np.linalg.norm(q[1] - q[0]), np.linalg.norm(q[2] - q[3])); lw = max(np.linalg.norm(q[3] - q[0]), np.linalg.norm(q[2] - q[1]))
    if lu < .08 or lw < .06: return
    if LOW and s['blocks'] and lu > 2.2:  # the far model keeps the deep row: it is what makes the side read
        rows = s['rows'] or max(1, round(lw / s['row_h'])); k = max(1, round(lu / 1.35))
        for i in range(rows):
            for j in range(k):
                z = inset(cell(q, j / k, (j + 1) / k, i / rows, (i + 1) / rows), s['gap'] / 2)
                if not (s['skip'] and s['skip'](z.mean(0))): g.slab(z, sum(s['th']) / 2, 0, s['alt'] if (i * 3 + j * 5) % 7 == 0 else s['cls'])
        return
    if LOW:
        if lu * lw > .5: g.slab(inset(q, .02), sum(s['th']) / 2, 0, s['cls'])
        return
    rows = s['rows'] or max(1, round(lw / s['row_h']))
    if isinstance(rows, int):
        cuts = [i / rows for i in range(rows + 1)]
        if rows > 2:  # uneven strakes look built, not tiled
            cuts = [0] + [c + r.uniform(-.13, .13) / rows for c in cuts[1:-1]] + [1]
    else:
        cuts = list(rows)
    for i in range(len(cuts) - 1):
        x = 0.0; a, b = s['lens']
        first = True
        while x < 1 - 1e-6:
            L = r.uniform(a, b) / lu
            if first: L *= r.uniform(.4, 1); first = False
            if x + L > 1 - .45 * a / lu: L = 1 - x
            z = cell(q, x, x + L, cuts[i], cuts[i + 1])
            if not (s['skip'] and s['skip'](z.mean(0))):
                plate(g, z, s)
            x += L


def skin(g, q, cls=STRUCT, nu=1):
    g.poly(q, cls, 0)


# ---------------------------------------------------------------- lofted bodies
def octo(top, bot, ws, wt=None, wb=None, yt=None, yb=None):
    """Half profile, top to bottom: flat top, shoulder, side, bilge, flat bottom. Returns [(y, z)]."""
    h = top - bot
    wt = ws * .6 if wt is None else wt
    wb = ws * .6 if wb is None else wb
    yt = top - (ws - wt) if yt is None else yt
    yb = bot + (ws - wb) if yb is None else yb
    return [(top, wt), (yt, ws), (yb, ws), (bot, wb)]


class Body:
    """Loft through stations [(x, half profile)], every profile with the same number of points."""

    def __init__(s, stations):
        s.st = [(float(x), np.array(p, float)) for x, p in stations]
        s.k = len(s.st[0][1])

    def pt(s, i, j, side):
        x, p = s.st[i]
        return v(x, p[j][0], p[j][1] * side)

    def section(s, x):
        for (x0, p0), (x1, p1) in zip(s.st, s.st[1:]):
            if x0 <= x <= x1 and x1 > x0:
                return lerp(p0, p1, (x - x0) / (x1 - x0))
        return s.st[0][1] if x < s.st[0][0] else s.st[-1][1]

    def half(s, x, y):
        """Half width at (x, y)."""
        p = s.section(x)
        if y > p[0][0] or y < p[-1][0]: return -1.0
        return float(np.interp(-y, -p[:, 0], p[:, 1]))

    def facet(s, i, name, side=1):
        """name: 'top', 'bot' or 0..k-2 (from the top down). First edge runs aft to fore, wound to face out."""
        if name == 'top':
            q = [s.pt(i, 0, 1), s.pt(i + 1, 0, 1), s.pt(i + 1, 0, -1), s.pt(i, 0, -1)]; out = Y
        elif name == 'bot':
            j = s.k - 1
            q = [s.pt(i, j, -1), s.pt(i + 1, j, -1), s.pt(i + 1, j, 1), s.pt(i, j, 1)]; out = -Y
        else:
            j = name
            q = [s.pt(i, j + 1, side), s.pt(i + 1, j + 1, side), s.pt(i + 1, j, side), s.pt(i, j, side)]
            if side < 0: q = [q[3], q[2], q[1], q[0]]
        return np.array(q)

    def segs(s):
        return [i for i in range(len(s.st) - 1) if s.st[i + 1][0] - s.st[i][0] > 1e-4]

    def names(s):
        return [('top', 1)] + [(j, sd) for j in range(s.k - 1) for sd in (1, -1)] + [('bot', 1)]

    def ring(s, i):
        p = s.st[i][1]; x = s.st[i][0]
        a = [v(x, y, z) for y, z in p]
        b = [v(x, y, -z) for y, z in p[::-1]]
        out = a + b
        return np.array([q for k, q in enumerate(out) if np.linalg.norm(q - out[k - 1]) > 1e-6])

    def shell(s, g, cls=STRUCT, caps=(True, True)):
        for i in range(len(s.st) - 1):
            if s.st[i + 1][0] - s.st[i][0] > 1e-4:
                for n, sd in s.names():
                    g.poly(s.facet(i, n, sd), cls, 0)
            else:
                a, b = s.st[i][1], s.st[i + 1][1]
                for q in s.step(i):
                    g.poly(q, cls, 0)
        if caps[0]: s._cap(g, 0, -1, cls)
        if caps[1]: s._cap(g, len(s.st) - 1, 1, cls)

    def step(s, i):
        """Quads of the flat ring where the section changes at one x."""
        out = []
        x = s.st[i][0]
        a, b = s.st[i][1], s.st[i + 1][1]
        fw = 1 if np.abs(a).sum() > np.abs(b).sum() else -1
        A = [v(x, y, z) for y, z in a] + [v(x, y, -z) for y, z in a[::-1]]
        B = [v(x, y, z) for y, z in b] + [v(x, y, -z) for y, z in b[::-1]]
        k = len(A)
        for j in range(k):
            h = (j + 1) % k
            q = np.array([A[j], A[h], B[h], B[j]])
            ar = np.linalg.norm(np.cross(q[2] - q[0], q[3] - q[1])) / 2
            if ar < 1e-3: continue
            if newell(q)[0] * fw < 0: q = q[::-1]
            out.append(q)
        return out

    def _cap(s, g, i, sgn, cls):
        r = s.ring(i)
        if len(r) < 3: return
        if newell(r)[0] * sgn < 0: r = r[::-1]
        g.poly(r, cls, 0)
        if LOW: return
        # a heavy closing plate with a framed recess of machinery
        w = min(np.ptp(r[:, 1]), np.ptp(r[:, 2]))
        if w < .5:
            g.slab(inset(r, .02), .10, .03, PAINT2); return
        if sgn > 0:  # the stem is solid: a tapering block with slots
            t = g.slab(inset(r, .02), w * .22, .05, PAINT2, taper=w * .10)
            q = rect(t.mean(0), -Z, Y, np.ptp(t[:, 2]) * .7, np.ptp(t[:, 1]) * .7); d = frame(q)
            for k in (-.27, .27): slot(g, q, d[4] * .6, d[5] * .16, cw=d[5] * k, cls=PAINT2)
            return
        t = g.slab(inset(r, .03), .16, .04, PAINT, recess=(w * .13, .14, STRUCT))
        c = t.mean(0); hy, hz = np.ptp(t[:, 1]) * .62, np.ptp(t[:, 2]) * .62
        greeble(g, rect(c, -Z * sgn, Y, hz, hy), .16, 3.5)

    def clad(s, g, styles, segs=None):
        """styles: {facet name: plating options, or None to leave bare}; '*' is the default."""
        for i in (segs if segs is not None else s.segs()):
            for n, sd in s.names():
                st = styles.get((i, n), styles.get(n, styles.get('*')))
                if st is None: continue
                plating(g, s.facet(i, n, sd), **st)

    def chines(s, g, edges, r=.07, cls=PAINT, h=None, lift=.05):
        """Rails along the long edges. edges: profile point indices."""
        for j in edges:
            for sd in (1, -1):
                for i in s.segs():
                    a, b = s.pt(i, j, sd), s.pt(i + 1, j, sd)
                    y0 = (s.st[i][1][0][0] + s.st[i][1][-1][0]) / 2
                    o = unit(v(0, a[1] - y0, a[2]))
                    g.beam(a + o * lift, b + o * lift, r * 2, h or r * 1.3, cls, up=o, ch=r * .5)

    def ribs(s, g, xs, inset_=.06, depth=.2, t=.1, cls=STEEL):
        """Frames on the inside, seen through holes and cutaways."""
        for x in xs:
            p = s.section(x)
            pr = [v(0, y, z) for y, z in p] + [v(0, y, -z) for y, z in p[::-1]]
            pr = [q for k, q in enumerate(pr) if np.linalg.norm(q - pr[k - 1]) > .05]
            if len(pr) < 4: continue
            r = np.array(pr)
            if newell(r)[0] < 0: r = r[::-1]
            a, b = inset(r, inset_), inset(r, inset_ + depth)
            k = len(a)
            for i in range(k):
                j = (i + 1) % k
                f = X * (x + t / 2); e = X * (x - t / 2)
                g.poly([a[i] + f, a[j] + f, b[j] + f, b[i] + f], cls, 0)
                g.poly([a[j] + e, a[i] + e, b[i] + e, b[j] + e], cls, 0)
                g.poly([b[i] + f, b[j] + f, b[j] + e, b[i] + e], cls, 1)

    def collar(s, g, x, w=.3, t=.12, cls=PAINT, off=.0, only=None):
        """A band of armour right round the body."""
        p = s.section(x); p2 = s.section(x + w)
        for j in range(-1, s.k):
            if only is not None and j not in only: continue
            for sd in (1, -1):
                if j == -1 or j == s.k - 1:
                    if sd < 0: continue
                    jj = 0 if j == -1 else s.k - 1
                    q = [v(x, p[jj][0], p[jj][1]), v(x + w, p2[jj][0], p2[jj][1]), v(x + w, p2[jj][0], -p2[jj][1]), v(x, p[jj][0], -p[jj][1])]
                else:
                    q = [v(x, p[j + 1][0], p[j + 1][1] * sd), v(x + w, p2[j + 1][0], p2[j + 1][1] * sd), v(x + w, p2[j][0], p2[j][1] * sd), v(x, p[j][0], p[j][1] * sd)]
                q = np.array(q)
                if newell(q) @ (q.mean(0) - v(q[0][0], (p[0][0] + p[-1][0]) / 2, 0)) < 0: q = q[::-1]
                if frame(q)[4] < .02 or frame(q)[5] < .02: continue
                g.slab(q, t + off, .03, cls)


# ---------------------------------------------------------------- larger fittings
MOUNT_R = {"S": .5, "M": .95, "L": 1.42}
FACE_N = {"top": Y, "bottom": -Y, "port": -Z, "starboard": Z}


def mount_pad(g, pos, face, size, depth=.7, n=None):
    """Socket whose outer face lies at the catalogue position."""
    o = np.asarray(pos, float); d = FACE_N[face]; r = MOUNT_R[size]
    u = X; w = np.cross(d, u)
    k = n or {"S": 12, "M": 18, "L": 22}[size]
    # armoured plinth
    s = r * 2 + .16
    p = rect(o - d * depth, u, w, s, s, r * .55)
    g.slab(p, depth - .07, .05, PAINT, taper=.0)
    g.lathe(o - d * .1, d, [(0, r + .02), (.075, r + .02), (.1, r - .015), (.1, r - .09), (.02, r - .11), (.02, r * .42), (.05, r * .40), (.05, 0)], k,
            [STEEL, STEEL, STEEL, GUNMETAL, STRUCT, GUNMETAL, GUNMETAL], edge=[0, 1, 0, 0, 0, 1, 0])
    b = 0 if LOW else (8 if size != "S" else 6)
    for i in range(b):
        t = 2 * math.pi * (i + .5) / b
        c = o + (u * math.cos(t) + w * math.sin(t)) * r * .68 - d * .08
        g.slab(ngon(c, u, w, r * .07, 5), .045, 0, STEEL)


def bell(g, pos, r, L=None, n=20, shroud=True, d=-X):
    """Engine bell opening aft; pos is the middle of the exit plane."""
    o = np.asarray(pos, float); L = L or r * 1.7
    a = d
    base = o - a * L
    pr = [(0, r * .55), (L * .12, r * .62), (L * .3, r * .78), (L * .6, r * .93), (L * .92, r * 1.0), (L, r * 1.0), (L, r * .92), (L * .55, r * .80), (L * .15, r * .5), (L * .12, 0)]
    g.lathe(base, a, pr, n, [BELL, BELL, BELL, BELL, STEEL, STEEL, SOOT, SOOT, ENGINE], edge=[0, 0, 0, 0, 1, 1, .15, .7, 0], up=Y)
    for t, q in () if LOW else ((.34, .82), (.62, .96)):
        g.torus(base + a * L * t, a, r * q, r * .045, n, 3, GUNMETAL)
    k = 0 if LOW else max(6, int(n / 2.5))
    for i in range(k):
        x = 2 * math.pi * i / k
        e = Y * math.cos(x) + np.cross(a, Y) * math.sin(x)
        g.beam(base + e * r * .66 + a * L * .05, base + e * r * .99 + a * L * .64, r * .06, r * .1, GUNMETAL, up=e, caps=False)
    if shroud and not LOW:
        g.lathe(base - a * L * .25, a, [(0, r * 1.05), (L * .3, r * 1.05), (L * .42, r * .98), (L * .42, r * .8), (L * .3, r * .6)], n, [PAINT2, PAINT2, GUNMETAL, STRUCT], edge=[0, 1, 0, 0], up=Y)


def mast(g, base, h, r=.035, arms=((.55, .7), (.75, .45)), cls=GUNMETAL, lamp_=True, along=Z, dish=None):
    o = np.asarray(base, float)
    g.cyl(o, o + Y * h * .6, r, 6, cls, r1=r * .75)
    g.cyl(o + Y * h * .6, o + Y * h, r * .55, 5, cls, r1=r * .25)
    for t, w in arms:
        c = o + Y * h * t
        g.beam(c - along * w / 2, c + along * w / 2, r * .8, cls=cls)
        for sd in (-1, 1):
            g.beam(c + along * w * sd / 2 - Y * .06, c + along * w * sd / 2 + Y * .14, r * .5, cls=cls)
            g.beam(c + along * w * sd * .4, o + Y * h * (t - .14), r * .4, cls=cls, caps=False)
    if lamp_:
        g.block(o + Y * (h + .02), (.05, .05, .05), NAVRED, 0)
    if dish:
        g.lathe(o + Y * h * .42 + X * .1, X, [(0, .02), (.03, dish * .5), (.1, dish), (.085, dish), (.03, .0)], 12, [PAINT2, PAINT2, STEEL, STEEL], crease=60)


def tower(g, c, size, rake=.35, tiers=2, wins=True, cls=PAINT, band=True, side_rake=.18, mast_h=1.6, wing=0.0, seed_decor=True):
    """Bridge tower: stepped, raked blocks with a dark bridge band looking over the bow. c is the middle of its foot."""
    lx, ly, lz = size
    o = np.asarray(c, float); r = g.rng
    y = 0.0
    hs = [ly * .52, ly * .48] if tiers == 2 else ([ly] if tiers == 1 else [ly * .4, ly * .33, ly * .27])
    x0, x1, z = -lx / 2, lx / 2, lz / 2
    for i, h in enumerate(hs):
        nx0, nx1, nz = x0 + rake * h * .35, x1 - rake * h, z - side_rake * h
        top = i == len(hs) - 1
        cu = min(z, nz) * .35
        bot = [v(x0, y, z - cu * .5), v(x0 + cu * .5, y, z), v(x1 - cu, y, z), v(x1, y, z - cu), v(x1, y, -z + cu), v(x1 - cu, y, -z), v(x0 + cu * .5, y, -z), v(x0, y, -z + cu * .5)]
        tp = [v(nx0, y + h, nz - cu * .5), v(nx0 + cu * .5, y + h, nz), v(nx1 - cu, y + h, nz), v(nx1, y + h, nz - cu), v(nx1, y + h, -nz + cu), v(nx1 - cu, y + h, -nz), v(nx0 + cu * .5, y + h, -nz), v(nx0, y + h, -nz + cu * .5)]
        bot = [o + p for p in bot]; tp = [o + p for p in tp]
        # core
        g.hexa(bot, tp, STRUCT, caps=(False, True))
        for a in range(8):
            b = (a + 1) % 8
            q = np.array([bot[a], bot[b], tp[b], tp[a]])
            if frame(q)[4] < .08: continue
            if top and band and a in (1, 2, 3, 4, 5):
                # lower plate, bridge glass, brow
                plating(g, cell(q, 0, 1, 0, .42), rows=1, lens=(.5, 1.1), th=(.05, .08), p_open=0, cls=cls, p_win=.3)
                gq = cell(q, 0.02, .98, .44, .72)
                g.poly(gq + frame(q)[3] * .015, GUNMETAL, 0)
                k = max(1, int(frame(gq)[4] / .16))
                for m in range(k):
                    g.poly(inset(cell(gq, m / k, (m + 1) / k, .12, .88), .012) + frame(q)[3] * .025, GLASS, 0, rnd=r.random())
                g.slab(cell(q, 0, 1, .74, 1), .11, .025, cls)
            else:
                plating(g, q, row_h=.42, lens=(.45, 1.0), th=(.05, .1), p_open=.04, p_win=.32 if wins else 0, cls=cls)
        # roof plate with an overhang
        rf = g.slab(np.array(inset(np.array(tp[::-1] if newell(np.array(tp)) @ Y < 0 else tp), -.05)), .07, .025, cls)
        y += h
        if not top:
            x0, x1, z = nx0 + .06, nx1 - lx * .1, nz * .8
            o2 = o + Y * y
            greeble(g, rect(o + v((nx0 + nx1) / 2, y + .07, 0), X, -Z, (nx1 - nx0) * .8, nz * 1.5), .09, 7, cls=(PAINT2, GUNMETAL, PAINT))
            y += .03
    topc = o + v((nx0 + nx1) / 2, y + .07, 0)
    if wing:
        for sd in (1, -1):
            q = rect(topc + v(.05, -hs[-1] * .32, sd * (nz + wing / 2)), X, -Z, lx * .32, wing, .06)
            g.slab(q, .1, .02, cls)
            g.poly(q[::-1], cls)
    g.block(topc + v(-.1 * lx, .08, 0), ((nx1 - nx0) * .5, .16, nz * 1.1), PAINT2, .025, .06, bottom=False)
    if mast_h:
        mast(g, topc + v(-(nx1 - nx0) * .22, .1, 0), mast_h, .04, dish=.16)
    # range-finder
    g.cyl(topc + v((nx1 - nx0) * .22, .16, -nz * .8), topc + v((nx1 - nx0) * .22, .16, nz * .8), .05, 8, GUNMETAL, ch=.012)
    g.block(topc + v((nx1 - nx0) * .22, .13, 0), (.16, .2, .2), PAINT, .02, .03, bottom=False)
    return topc


def rail_line(g, pts, h=.12, cls=GUNMETAL):
    if LOW: return
    for a, b in zip(pts, pts[1:]):
        a, b = np.asarray(a, float), np.asarray(b, float)
        L = np.linalg.norm(b - a); k = max(1, int(L / .35))
        g.beam(a + Y * h, b + Y * h, .014, cls=cls, caps=False)
        for i in range(k + 1):
            p = lerp(a, b, i / k)
            g.beam(p, p + Y * h, .012, cls=cls, caps=False)


def whip(g, p, d, L, r=.012, cls=GUNMETAL):
    if LOW: return
    p = np.asarray(p, float)
    g.block(p + unit(d) * .04, (.08, .1, .08), PAINT2, .01)
    g.cyl(p, p + unit(d) * L, r, 4, cls, r1=r * .4)
