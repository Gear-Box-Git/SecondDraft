"""Inside parts, deck pieces and the lift. Run: /opt/art/bin/python rooms.py [name ...]
Origin: middle of the footprint, at floor height. Footprint w squares along x, d along z."""
import json, os, sys
from lib.geo import *
import lib.plates as P
from lib.plates import *
from lib.glb import Node, save, ROOT
from craft import fighter_geo, bomb_geo
from hulls import container

CAT = json.load(open(os.path.join(ROOT, "data", "catalog.json")))
PART = {p["id"]: p for p in CAT["inside"]}


def pallet(g, w, d, rim=None, floor=CASING):
    """Low plinth with a lit line round the edge, so a room's extent reads at a glance."""
    W, D = w - .10, d - .10
    p = rect(v(0, 0, 0), X, -Z, W, D, .07)
    g.slab(p, .045, .015, PAINT2 if rim is None else GUNMETAL)
    if rim is not None:
        a, b = inset(p, .055) + Y * .05, inset(p, .10) + Y * .05
        for i in range(len(a)):
            j = (i + 1) % len(a); g.poly([a[i], a[j], b[j], b[i]], rim, 0)
    q = rect(v(0, .045, 0), X, -Z, W - .26, D - .26, .05)
    g.slab(q, .02, .006, floor)
    # deck clamps and cable stubs at the edges
    for sx in (-1, 1):
        for sz in (-1, 1): g.block((sx * (W / 2 - .12), .075, sz * (D / 2 - .12)), (.1, .06, .1), STEEL, .01, .02, bottom=False)
    return .065


def cradle(g, x, y0, r, d, cls=CONCRETE, yc=None, w=.16):
    """Heavy saddle under a drum of radius r whose axis is at height yc."""
    yc = r if yc is None else yc
    p = [v(x - w / 2, y0, d / 2), v(x - w / 2, y0, -d / 2), v(x - w / 2, yc * .95, -d / 2), v(x - w / 2, yc * .95, -d / 2 + .07)]
    n = 8
    for i in range(n + 1):
        t = math.pi + math.pi * i / n
        zz = -math.cos(t) * r * .98; yy = yc + math.sin(t) * r * .98
        p.append(v(x - w / 2, max(yy, y0 + .03), -zz * -1 if False else (-r * .98 + 2 * r * .98 * i / n)))
    p += [v(x - w / 2, yc * .95, d / 2 - .07), v(x - w / 2, yc * .95, d / 2)]
    q = np.array(p)
    for i in range(n + 1):
        zz = q[4 + i][2]; q[4 + i][1] = max(y0 + .03, yc - math.sqrt(max(0, (r * .98) ** 2 - zz ** 2)))
    if newell(q)[0] < 0: q = q[::-1]
    g.slab(q, w, .015, cls); g.poly(q[::-1], cls)


def casing(g, c, size, cls=PAINT2, plates=True):
    t = g.block(c, size, cls, .025, .04, taper=.02)
    if plates and min(size[0], size[2]) > .12:
        _, u, w, n, *_ = frame(t if len(t) == 4 else rect(t.mean(0), X, -Z, size[0] - .1, size[2] - .1))
    return t


def dials(g, c, u, w, k=3, cls=CYAN, s=.05):
    for i in range(k):
        g.poly(rect(np.asarray(c) + u * (i - (k - 1) / 2) * s * 1.7, u, w, s, s * .55), cls, 0)


def pipe_run(g, a, b, h, r, cls=BLUE):
    a, b = np.asarray(a, float), np.asarray(b, float)
    g.pipe([a, a + Y * h * .85, a * .85 + b * .15 + Y * h, a * .15 + b * .85 + Y * h, b + Y * h * .85, b], r, 7, cls)


def generator(size, field=False):
    k = {"S": 1, "M": 2, "L": 3}[size]; g = Geo(100 + k); y0 = pallet(g, k, k, CYAN if not field else YELLOW)
    r = {1: .27, 2: .60, 3: .82}[k]; L = {1: .62, 2: 1.36, 3: 2.15}[k]; yc = y0 + r * 1.08 + .02
    # drum along x, hoops, bright end where the coil shows
    n = 22 if k > 1 else 16
    g.lathe((-L / 2, yc, 0), X, [(0, 0), (0, r * .55), (.03 * k, r * .82), (.06 * k, r * .88), (L - .10 * k, r * .88), (L - .06 * k, r * .84), (L - .06 * k, r * .72), (L - .09 * k, r * .66), (L - .09 * k, 0)], n,
            [GUNMETAL, PAINT2, CASING, CASING, CASING, STEEL, GUNMETAL, CYAN], edge=[0, 0, 0, 0, 0, 1, 0, 0])
    h = {1: 4, 2: 5, 3: 6}[k]
    for i in range(h):
        x = -L / 2 + L * (i + .5) / h * .92 + .02
        g.lathe((x - .022 * k ** .7, yc, 0), X, [(0, r * .86), (0, r * .99), (.01, r), (.035 * k ** .7, r), (.045 * k ** .7, r * .99), (.045 * k ** .7, r * .86)], n, STEEL if i % 2 == 0 else COPPER, edge=[0, 1, 0, 1, 0])
        if i < h - 1:
            for a in (35, 145, -10, 190):
                e = rot(X, a) @ Z; g.beam(v(x + .03 * k, yc, 0) + e * r * .9, v(x + L / h * .92 - .03 * k, yc, 0) + e * r * .9, .03 * k, .03 * k, PAINT2, up=e, caps=False)
    for i in range(3):  # rotor vanes in the glow
        e = rot(X, 60 * i) @ Y; g.beam(v(L / 2 - .085 * k, yc, 0) - e * r * .66, v(L / 2 - .085 * k, yc, 0) + e * r * .66, .03 * k, .015, GUNMETAL, up=X)
    g.cyl((L / 2 - .09 * k, yc, 0), (L / 2 - .03 * k, yc, 0), r * .2, 12, STEEL, ch=.01)
    for sx in (-1, 1): cradle(g, sx * L * .30, y0, r, k * .80, CONCRETE, yc, .13 * k ** .8)
    for sz in (-1, 1):
        g.block((0, y0 + .10 * k, sz * k * .40), (L * 1.02, .20 * k, .12 * k), CONCRETE, .02, .03, bottom=False)
        if k > 1:
            for i in range(k + 1):
                x = -L * .36 + i * L * .72 / k
                g.pipe([v(x, y0 + .16 * k, sz * k * .40), v(x, y0 + .28 * k, sz * k * .395), v(x + .04, yc + r * .30, sz * r * .96), v(x + .05, yc + r * .62, sz * r * .72)], .028 * k, 6, BLUE)
            t = rect(v(L * .32, y0 + .205 * k, sz * k * .40), X * sz * -1, Y * 0 + Z * sz, .4, .08)
    g.block((-L / 2 - .02 * k, yc * .7, 0), (.10 * k, yc * 1.0, .30 * k), PAINT2, .015, .03)
    dials(g, (-L * .12, y0 + .10 * k, k * .46 + .003), X, Y, 3, CYAN, .05 * k ** .6)
    if field:  # caged and armoured
        for x in (-.72, -.24, .24, .72):
            pts = [v(x, y0, .86), v(x, 1.0, .86), v(x, 1.42, .48), v(x, 1.42, -.48), v(x, 1.0, -.86), v(x, y0, -.86)]
            for a, b in zip(pts, pts[1:]): g.beam(a, b, .13, .09, PAINT2 if abs(x) < .5 else YELLOW, up=X if False else unit(np.cross(b - a, X)), ch=.02)
        for y, z in ((1.0, .86), (1.42, .48), (1.42, -.48), (1.0, -.86)): g.beam((-.8, y, z), (.8, y, z), .07, .07, STEEL, ch=.012)
        for sz in (1, -1):
            q = rect(v(0, .52, sz * .87), X * sz, Y, 1.5, .72); g.poly(q[::-1], GUNMETAL); plating(g, q, rows=2, lens=(.5, .8), th=(.03, .05), p_open=0, p_win=0, cls=PAINT2)
    return g


def battery(w, d, size):
    g = Geo(110 + w * d); y0 = pallet(g, w, d, CYAN)
    nx, nz = {("S"): (2, 1), "M": (4, 3), "L": (6, 4), "long": (6, 3)}[size]
    W, D = w - .26, d - .26; cw, cd = W / nx, D / nz
    H = {"S": .62, "M": .74, "L": .86, "long": .74}[size]
    for i in range(nx):
        for j in range(nz):
            x, z = -W / 2 + (i + .5) * cw, -D / 2 + (j + .5) * cd
            lx, lz = cw * .84, cd * .80; h = H * (1 + .05 * ((i * 7 + j * 3) % 3 - 1))
            t = g.block((x, y0 + h / 2, z), (lx, h, lz), PAINT2 if (i + j) % 5 else PAINT, .02, .03, bottom=False)
            g.slab(rect(v(x, y0 + h, z), X, -Z, lx * .70, lz * .70, .02), .018, .006, GUNMETAL)
            g.poly(rect(v(x, y0 + h + .02, z), X, -Z, lx * .54, lz * .54), CYAN, 0)
            for sz, k in ((1, j == nz - 1), (-1, j == 0)):
                if k or size == "S":
                    for m in range(4): g.poly(rect(v(x, y0 + h * (.22 + .17 * m), z + sz * (lz / 2 + .004)), X * sz, Y, lx * .62, .035), CYAN, 0)
            for sx, k in ((1, i == nx - 1), (-1, i == 0)):
                if k:
                    for m in range(4): g.poly(rect(v(x + sx * (lx / 2 + .004), y0 + h * (.22 + .17 * m), z), -Z * sx, Y, lz * .62, .035), CYAN, 0)
            if i < nx - 1: g.beam((x + lx * .3, y0 + h * .93, z - lz * .32), (x + cw - lx * .3, y0 + h * .93, z - lz * .32), .025, .05, COPPER, caps=False)
    for z in ([-D / 2 + cd * (j + 1) for j in range(nz - 1)]):
        g.beam((-W / 2, y0 + .06, z), (W / 2, y0 + .06, z), .05, .1, COPPER)
    return g


def engine(size, sprint=False):
    k = {"S": 1, "M": 2, "L": 3}[size]; g = Geo(120 + k + 7 * sprint); y0 = pallet(g, k, k, YELLOW if not sprint else ORANGE)
    n = 22 if k > 1 else 16
    def chamber(z, r, L, yc, ribs, body=PAINT2):
        # black throat astern (-x), ribbed drum, hot face forward
        g.lathe((-L / 2, yc, z), X, [(L * .10, 0), (L * .06, r * .70), (0, r * .96), (0, r * 1.02), (L * .16, r * .78), (L * .20, r * .88), (L * .70, r * .92), (L * .86, r * .66), (L * .90, r * .56), (L * .97, r * .56), (L * .97, r * .44), (L * .93, r * .42), (L * .93, 0)], n,
                [SOOT, RUBBER, GUNMETAL, GUNMETAL, GUNMETAL, body, body, body, STEEL, STEEL, GUNMETAL, ENGINE], edge=[0, 0, 1, 0, 0, 0, 0, 0, 1, 1, 0, 0], crease=20)
        for i in range(ribs):
            x = -L / 2 + L * (.25 + .43 * i / (ribs - 1))
            g.lathe((x - .02 * k ** .7, yc, z), X, [(0, r * .85), (0, r * .99), (.01, r * 1.01), (.04 * k ** .7, r * 1.01), (.05 * k ** .7, r * .99), (.05 * k ** .7, r * .85)], n, BONE if not sprint else COPPER, edge=[0, 1, 0, 1, 0])
        for a in range(6):
            e = rot(X, 60 * a + 30) @ Y
            g.beam(v(L * .20, yc, z) + e * r * .93, v(L * .36, yc, z) + e * r * .70, .05 * k ** .8, .04 * k ** .8, GUNMETAL, up=e, caps=False)
    if not sprint:
        r = {1: .28, 2: .60, 3: .78}[k]; L = {1: .84, 2: 1.76, 3: 2.70}[k]; yc = y0 + r + .05
        chamber(0, r, L, yc, {1: 4, 2: 6, 3: 7}[k])
        for x in (-L * .16, L * .16): cradle(g, x, y0, r * .97, k * .78, GUNMETAL, yc, .10 * k ** .8)
        for sz in (1, -1):
            g.block((-.02 * k, y0 + .09 * k, sz * k * .40), (L * .62, .18 * k, .13 * k), CONCRETE, .02, .03, bottom=False)
            g.pipe([v(-L * .34, y0 + .1 * k, sz * k * .33), v(-L * .30, yc * .9, sz * r * 1.02), v(L * .06, yc + r * .28, sz * r * 1.06), v(L * .30, yc + r * .10, sz * r * .86)], .032 * k ** .9, 7, BLUE)
            g.cyl((L * .22, y0 + .12 * k, sz * k * .36), (L * .40, y0 + .12 * k, sz * k * .36), .075 * k, 10, STEEL, ch=.012)
        g.block((-L * .04, yc + r * 1.02, 0), (L * .22, .09 * k, .22 * k), PAINT2, .015, .03); g.block((-L * .04, yc + r * 1.02 + .05 * k, 0), (L * .1, .03, .1 * k), HOT, .005)
    else:
        r, L = .40, 1.80; yc = y0 + r + .10
        for z in (.43, -.43):
            chamber(z, r, L, yc, 9, PAINT2)
            cradle(g, -.25, y0, r * .97, .82, GUNMETAL, yc, .10) if False else g.block((-.2, y0 + .1, z), (1.0, .2, .5), CONCRETE, .02, .04, bottom=False)
            g.pipe([v(-.5, yc + r * .9, z * .9), v(-.3, yc + r * 1.25, z * .5), v(.35, yc + r * 1.25, z * .4), v(.55, yc + r * .6, z * .8)], .045, 7, ORANGE)
        for i in range(3): g.sphere((-.35 + i * .36, yc + r * .9, 0), .16, 12, 7, ORANGE); 
        g.beam((-.6, yc + r * .72, 0), (.6, yc + r * .72, 0), .16, .08, GUNMETAL, ch=.02)
    return g


def tank(g, c, r, L, body=STEEL, n=20, straps=2, strap=BLUE, valve=True):
    c = np.asarray(c, float)
    e = r * .30
    g.lathe(c - X * L / 2, X, [(0, 0), (.0, r * .50), (e * .35, r * .82), (e, r), (L - e, r), (L - e * .35, r * .82), (L, r * .50), (L, 0)], n, body, crease=50)
    for i in range(straps):
        x = -L / 2 + L * ((i + .5) / straps * .7 + .15)
        g.lathe(c + X * (x - .03), X, [(0, r * .98), (0, r * 1.035), (.06, r * 1.035), (.06, r * .98)], n, strap, edge=[0, .6, 0])
    if valve:
        g.cyl(c + X * L * .49, c + X * (L * .5 + .04), r * .22, 10, GUNMETAL, ch=.01)
        g.cyl(c + Y * r * .95 - X * L * .12, c + Y * (r + .05) - X * L * .12, r * .16, 10, GUNMETAL, ch=.01)


def fuel(w, d, size):
    g = Geo(130 + w * d); y0 = pallet(g, w, d, None)
    k = {"S": 1, "M": 2, "L": 3, "long": 2}[size]
    D = d - .22; r = min(D / k / 2 * .93, .44); L = w - .22
    if size == "S": r, L = .345, .74
    for i in range(k):
        z = -D / 2 + D * (i + .5) / k; y = y0 + .09 + r
        tank(g, (0, y, z), r, L - .06, straps=2 if L < 2 else 3)
        for x in (-L * .30, L * .30): cradle(g, x, y0, r, min(D / k * .9, r * 1.8), GUNMETAL, y, .07)
        g.beam((-L * .42, y0 + .05, z + r * .55), (L * .42, y0 + .05, z + r * .55), .05, .05, BONE); g.beam((-L * .42, y0 + .05, z - r * .55), (L * .42, y0 + .05, z - r * .55), .05, .05, BONE)
        if i < k - 1:
            for x in (L * .25,): g.pipe([v(x, y + r * .9, z), v(x, y + r * 1.12, z + .1), v(x, y + r * 1.12, z + D / k - .1), v(x, y + r * .9, z + D / k)], .035, 6, COPPER)
        g.block((L * .1, y0 + .16, z + D / k * .46 if i == k - 1 else z + D / k * .5), (.16, .2, .06), YELLOW, .01)
    return g


def fuel_foam():
    g = Geo(140); y0 = pallet(g, 2, 2, None)
    for i, z in enumerate((-.44, .44)):
        for x in (-.44, .44):
            r = .40; c = v(x, y0 + r + .06, z)
            g.sphere(c, r, 16, 10, BONE)
            for a in (0, 90): 
                e = rot(Y, a) @ X; g.torus(c, e, r * 1.0, .025, 20, 5, ORANGE)
            g.torus(c, Y, r * 1.0, .03, 20, 5, GUNMETAL); g.cyl(c + Y * r * .95, c + Y * (r + .07), .07, 10, GUNMETAL, ch=.01)
    # foam blocks packed between, in a retaining frame
    r = g.rng
    for x in (-.8, -.4, 0, .4, .8):
        for z in (-.84, 0, .84):
            if abs(z) < .1 or True: g.block((x, y0 + .14 + r.uniform(0, .05), z), (.37, .30, .16 if abs(z) > .1 else .3), BONE, .04, .05, bottom=False)
    for z in (-.86, .86): g.beam((-.9, y0 + .42, z), (.9, y0 + .42, z), .05, .06, ORANGE, ch=.01)
    for x in (-.88, .88):
        for z in (-.86, .86): g.beam((x, y0, z), (x, y0 + .5, z), .08, .08, GUNMETAL, ch=.015)
        g.beam((x, y0 + .42, -.86), (x, y0 + .42, .86), .05, .06, ORANGE, ch=.01)
    g.pipe([v(-.44, y0 + .92, -.44), v(-.2, y0 + 1.02, -.2), v(.2, y0 + 1.02, .2), v(.44, y0 + .92, .44)], .04, 6, COPPER)
    return g


def shield_core(size):
    k = {"S": 1, "M": 2, "L": 3}[size]; g = Geo(150 + k); y0 = pallet(g, k, k, SHIELD)
    R0 = {1: .27, 2: .62, 3: .98}[k]; t = {1: .038, 2: .075, 3: .10}[k]; n = 24 if k == 1 else 40
    g.lathe((0, y0, 0), Y, [(0, R0 * 1.18), (.05 * k, R0 * 1.18), (.08 * k, R0 * 1.02), (.08 * k, R0 * .5), (.05 * k, R0 * .4), (.05 * k, 0)], 8, [CASING, PAINT2, CASING, GUNMETAL, SHIELD], edge=[0, 1, 0, 0, 0], phase=math.pi / 8, flat=True)
    y = y0 + .08 * k + t; rings = {1: 4, 2: 5, 3: 6}[k]
    for i in range(rings):
        r = R0 * (1 - .115 * i)
        g.torus((0, y, 0), Y, r * .93, t, n, 8, SHIELD if i % 2 == 0 else BLUE)
        y += t * 1.72
    top = y
    g.cyl((0, y0 + .05 * k, 0), (0, top - t * 1.6, 0), R0 * .20, 12, CASING); g.sphere((0, top - t * 1.4, 0), R0 * .22, 12, 6, SHIELD)
    for sx in (-1, 1):
        for sz in (-1, 1):
            c = v(sx * k * .385, 0, sz * k * .385); h = .30 * k ** .85
            g.block(c + Y * (y0 + h / 2), (.16 * k ** .9, h, .16 * k ** .9), CONCRETE, .02, .03, bottom=False)
            g.block(c + Y * (y0 + h + .01), (.08 * k, .03, .08 * k), SHIELD, .005)
            q = unit(-c); g.pipe([c + Y * (y0 + h * .7), c + q * .12 * k + Y * (y0 + h * .55), c * .55 + Y * (y0 + .10 * k)], .022 * k, 6, COPPER)
    return g


def shell(g, c, r, h, n=7):
    g.lathe(c, Y, [(0, r), (h * .60, r), (h * .62, r * .92), (h * .66, r * .92), (h, r * .10), (h, 0)], n, [BRASS, BRASS, BLUE, BLUE, BLUE], crease=30)


def ammo(w, d, size):
    g = Geo(160 + w * d); y0 = pallet(g, w, d, YELLOW)
    nx, nz = {"S": (3, 3), "M": (6, 5), "L": (9, 8), "long": (9, 5)}[size]
    W, D = w - .30, d - .30; r = min(W / nx, D / nz) * .42
    h = {"S": .62, "M": .82, "L": .92, "long": .82}[size]
    g.block((0, y0 + .04, 0), (W, .08, D), GUNMETAL, .01, bottom=False)
    for i in range(nx):
        for j in range(nz):
            x, z = -W / 2 + W * (i + .5) / nx, -D / 2 + D * (j + .5) / nz
            shell(g, (x, y0 + .08, z), r, h, 8 if w * d == 1 else 7)
    for y in (y0 + h * .36,):  # retaining rails
        for sz in (1, -1): g.beam((-W / 2 - .02, y, sz * (D / 2 + .02)), (W / 2 + .02, y, sz * (D / 2 + .02)), .035, .06, STEEL)
        for sx in (1, -1): g.beam((sx * (W / 2 + .02), y, -D / 2 - .02), (sx * (W / 2 + .02), y, D / 2 + .02), .035, .06, STEEL)
    for sx in (1, -1):
        for sz in (1, -1): g.beam((sx * (W / 2 + .02), y0, sz * (D / 2 + .02)), (sx * (W / 2 + .02), y0 + h * .55, sz * (D / 2 + .02)), .06, .06, YELLOW, ch=.01)
    return g


def ammo_vault(size):
    k = {"M": 2, "L": 3}[size]; g = Geo(170 + k); y0 = pallet(g, k, k, YELLOW, RUBBER)
    W = k - .24; h = .95; t = .17
    for sx in (1, -1):
        g.block((sx * (W / 2 - t / 2), y0 + h / 2, 0), (t, h, W), PAINT2, .035, .03, bottom=False)
        g.block((0, y0 + h / 2, sx * (W / 2 - t / 2)), (W - 2 * t, h, t), PAINT2, .035, bottom=False)
        for i in range(k * 2):
            a = -W / 2 + W * (i + .5) / (k * 2)
            g.block((sx * (W / 2 + .02), y0 + h * .48, a), (.06, h * .92, .09), GUNMETAL, .015, bottom=False); g.block((a, y0 + h * .48, sx * (W / 2 + .02)), (.09, h * .92, .06), GUNMETAL, .015, bottom=False)
        g.block((sx * W * .25, y0 + h + .02, W / 2 - t / 2), (W * .3, .05, t * .8), YELLOW, .01); g.block((sx * W * .25, y0 + h + .02, -W / 2 + t / 2), (W * .3, .05, t * .8), YELLOW, .01)
    m = {"M": 4, "L": 7}[size]; I = W - 2 * t - .06
    for i in range(m):
        for j in range(m): shell(g, (-I / 2 + I * (i + .5) / m, y0, -I / 2 + I * (j + .5) / m), I / m * .40, .84)
    # half-open lid and the chimney that vents a blast outward
    g.hexa([v(-W / 2, y0 + h + .03, W / 2 - .02), v(W / 2, y0 + h + .03, W / 2 - .02), v(W / 2, y0 + h + .03, W / 2 - .02 - .12), v(-W / 2, y0 + h + .03, W / 2 - .14)], [v(-W / 2, y0 + h + .34, W / 2 - .10 - k * .0), v(W / 2, y0 + h + .34, W / 2 - .10), v(W / 2, y0 + h + .34, W / 2 - .20), v(-W / 2, y0 + h + .34, W / 2 - .20)], PAINT2, .02)
    g.lathe((W * .28, y0 + h * .2, -W / 2 + .13 * k * .62), Y, [(0, .13 * k * .5), (h * 1.15, .13 * k * .5), (h * 1.2, .16 * k * .5), (h * 1.32, .16 * k * .5), (h * 1.32, .12 * k * .5), (h * 1.1, 0)], 12, [GUNMETAL, GUNMETAL, YELLOW, STEEL, SOOT], edge=[0, 1, 0, 1, 0])
    return g


def cabinet(g, c, w, d, h, face, slots=6, tall=0.0):
    """Black computer stack with lit slots, its front turned to `face` (unit vector in x,z)."""
    f = np.asarray(face, float); s = np.cross(Y, f); c = np.asarray(c, float)
    R = np.column_stack([s, Y, np.cross(s, Y)])
    g.block(c + Y * h / 2, (w, h, d), CASING, .025, .03, R=R, bottom=False)
    o = c + np.cross(s, Y) * (d / 2 + .004)
    n = np.cross(s, Y)
    for i in range(slots):
        y = h * (.16 + .70 * i / (slots - 1))
        L = w * (.70 if (i * 5 + int(c[0] * 9)) % 4 else .46)
        g.poly(rect(o + Y * y - s * (w * .70 - L) / 2, s, Y, L, h * .045), MINT, 0)
    g.poly(rect(c + Y * (h + .004), s, -n, w * .5, d * .4), MINT if tall else GUNMETAL, 0)


def computer(size, kind=None):
    k = {"S": 1, "M": 2, "L": 3}[size]; g = Geo(180 + k + (0 if not kind else len(kind))); y0 = pallet(g, k, k, MINT)
    if k == 1:
        g.block((0, y0 + .34, 0), (.46, .68, .42), CASING, .03, .05, bottom=False)
        for sd in (1, -1):
            for i in range(5):
                y = y0 + .14 + i * .105
                g.poly(rect(v(0, y, sd * .214), X * sd, Y, .30 if i % 3 else .22, .034), MINT, 0); g.poly(rect(v(sd * .234, y, 0), -Z * sd, Y, .26 if i % 2 else .18, .034), MINT, 0)
        g.slab(rect(v(0, y0 + .68, 0), X, -Z, .30, .28, .04), .05, .012, GUNMETAL); g.poly(rect(v(0, y0 + .733, 0), X, -Z, .20, .18), MINT)
        for sx in (1, -1): g.pipe([v(sx * .23, y0 + .5, .1), v(sx * .34, y0 + .42, .12), v(sx * .36, y0 + .02, .14)], .022, 6, GUNMETAL)
        return g
    H = {2: 1.18, 3: 1.52}[k]; rc = {2: .28, 3: .47}[k]
    # the core: a banded glowing column under a dark cap
    g.lathe((0, y0, 0), Y, [(0, rc * 1.55), (.06 * k, rc * 1.55), (.09 * k, rc * 1.3), (.09 * k, rc * .9)], 8, [CASING, GUNMETAL, CASING], edge=[0, 1, 0], phase=math.pi / 8, flat=True)
    a, b = y0 + .09 * k, y0 + H * .78
    bands = {2: 5, 3: 7}[k]
    for i in range(bands):
        z0, z1 = lerp(a, b, i / bands), lerp(a, b, (i + 1) / bands); m = lerp(z0, z1, .48)
        g.lathe((0, z0, 0), Y, [(0, rc * .90), (m - z0, rc * .90)], 20, MINT); g.lathe((0, m, 0), Y, [(0, rc * .88), (0, rc), (z1 - m, rc), (z1 - m, rc * .88)], 20, BONE if kind != "gunner" else GUNMETAL, edge=[0, .4, 0])
    if kind is None:
        g.lathe((0, b, 0), Y, [(0, rc * .9), (.02, rc * 1.12), (H * .16, rc * 1.12), (H * .20, rc * 1.0), (H * .20, 0)], 8, [CASING, CASING, GUNMETAL, CASING], edge=[0, 0, 1, 0], phase=math.pi / 8, flat=True)
    n = {2: 6, 3: 8}[k] if kind is None else 4
    for i in range(n):
        t = 2 * math.pi * (i + .5) / n; f = v(math.cos(t), 0, math.sin(t)); Rr = {2: .70, 3: 1.10}[k]
        if kind is not None: Rr = .80
        w = {2: .40, 3: .56}[k]; h = {2: .60, 3: .86}[k]
        cabinet(g, f * Rr + Y * y0, w, .24 if k == 2 else .34, h, f, 6 if k == 2 else 8)
        p = f * (Rr - .05)
        g.pipe([p + Y * (y0 + h * .96), p * .92 + Y * (y0 + h + .16 * k), f * rc * 1.35 + Y * (b + .06), f * rc * .95 + Y * (b + .04)], .022 * k, 6, BONE if i % 2 else GUNMETAL)
    if kind == "gunner":  # a ranging sight: three lenses and a reticle ring on a yoke
        y = b + .16
        g.lathe((0, b, 0), Y, [(0, rc * .9), (.05, rc * 1.1), (.10, rc * 1.1), (.10, 0)], 16, [CASING, GUNMETAL, GUNMETAL], edge=[0, 1, 0])
        for z, rr, L in ((0, .15, 1.0), (.27, .085, .72), (-.27, .085, .72)):
            g.lathe((-L / 2, y + .13, z), X, [(0, 0), (0, rr * .8), (L * .3, rr * .8), (L * .34, rr), (L, rr), (L, rr * .84), (L * .95, rr * .8), (L * .95, 0)], 14, [GUNMETAL, PAINT2, PAINT2, PAINT, GUNMETAL, GUNMETAL, MINT], edge=[0, 0, 0, 0, 1, 0, 0])
        g.torus((.56, y + .13, 0), X, .36, .024, 28, 6, ORANGE)
        for a_ in range(4):
            e = rot(X, 90 * a_) @ Y; g.beam(v(.56, y + .13, 0) + e * .24, v(.56, y + .13, 0) + e * .36, .025, cls=ORANGE)
    if kind == "pilot":  # a gyroscope: nested rings round a bright ball
        y = b + .30
        g.lathe((0, b, 0), Y, [(0, rc * .9), (.04, rc * 1.0), (.06, rc * .4), (.06, 0)], 16, CASING)
        for ax, rr, c_ in ((unit(v(.3, 1, .2)), .46, BLUE), (unit(v(1, .3, -.4)), .37, BONE), (unit(v(-.4, .2, 1)), .28, BLUE)): g.torus((0, y, 0), ax, rr, .028, 32, 6, c_)
        g.sphere((0, y, 0), .15, 14, 8, MINT)
        g.beam((0, b, .47), (0, y, .49), .05, .05, GUNMETAL); g.beam((0, b, -.47), (0, y, -.49), .05, .05, GUNMETAL); g.beam((0, b + .02, -.47), (0, b + .02, .47), .06, .05, GUNMETAL)
    return g


def drone(g, c, s=1.0, yaw=0):
    """Repair drone: a blue beetle with a lamp and two arms."""
    t = Geo(7)
    t.block((0, .10, 0), (.26, .12, .18), BLUE, .02, .04, taper=.02); t.block((-.02, .175, 0), (.14, .05, .12), PAINT, .012, .02)
    t.poly(rect(v(.132, .10, 0), -Z, Y, .09, .05), LIGHT)
    for sx in (-1, 1):
        for sz in (-1, 1): t.pipe([v(sx * .08, .08, sz * .08), v(sx * .13, .11, sz * .15), v(sx * .15, 0, sz * .17)], .013, 5, GUNMETAL)
    for sz in (-1, 1): t.pipe([v(.12, .09, sz * .05), v(.20, .15, sz * .07), v(.26, .07, sz * .04)], .012, 5, STEEL)
    g.add(t, rot(Y, yaw), c, s)


def repair(size):
    k = {"S": 1, "M": 2}[size]; g = Geo(190 + k); y0 = pallet(g, k, k, LIGHT)
    # charging rack with drones, a bench and an overhead arm
    if k == 1:
        g.block((-.02, y0 + .20, -.24), (.74, .40, .26), PAINT2, .02, .03, bottom=False); g.block((-.02, y0 + .42, -.24), (.78, .04, .30), STEEL, .01)
        drone(g, (-.16, y0 + .44, -.24), .95, -90); drone(g, (.20, y0 + .44, -.24), .95, -70); drone(g, (.05, y0, .20), 1.25, -40)
        for i in range(4): g.poly(rect(v(-.26 + i * .16, y0 + .26, -.105), X, Y, .11, .05), YELLOW if i % 2 else LIGHT)
        g.pipe([v(-.34, y0 + .4, -.32), v(-.34, y0 + .85, -.32), v(-.1, y0 + .98, -.1), v(.08, y0 + .75, .1)], .03, 7, YELLOW); g.block((.08, y0 + .70, .1), (.07, .1, .07), GUNMETAL, .01)
    else:
        for x in (-.52, .10, .62):
            g.block((x, y0 + .22, -.64), (.52, .44, .42), PAINT2, .025, .03, bottom=False); g.block((x, y0 + .46, -.64), (.54, .04, .44), STEEL, .01)
            for i in range(3): g.poly(rect(v(x - .14 + i * .14, y0 + .28, -.427), X, Y, .10, .05), LIGHT if i else YELLOW)
            drone(g, (x, y0 + .48, -.64), 1.15, -90)
        g.block((-.62, y0 + .19, .50), (.46, .38, .66), PAINT2, .02, .04, bottom=False); g.block((-.62, y0 + .40, .50), (.50, .05, .70), STEEL, .012)
        g.cyl((-.62, y0 + .48, .30), (-.62, y0 + .48, .55), .06, 10, COPPER, ch=.01); g.block((-.55, y0 + .46, .70), (.14, .08, .12), BLUE, .01)
        drone(g, (.25, y0, .42), 1.9, 25)
        g.lathe((-.05, y0, .02), Y, [(0, .2), (.08, .2), (.12, .12), (.5, .10), (.5, 0)], 14, [GUNMETAL, YELLOW, YELLOW, GUNMETAL], edge=[0, 1, 0, 0])
        g.pipe([v(-.05, y0 + .45, .02), v(-.05, y0 + 1.0, .02), v(.05, y0 + 1.16, .08), v(.46, y0 + 1.05, .3), v(.54, y0 + .78, .36)], .055, 8, YELLOW); g.sphere((-.05, y0 + 1.02, .02), .09, 10, 6, GUNMETAL); g.block((.54, y0 + .72, .36), (.1, .12, .1), GUNMETAL, .015)
        g.block((.78, y0 + .30, .72), (.24, .6, .24), CASING, .02, .03, bottom=False); 
        for i in range(4): g.poly(rect(v(.655, y0 + .16 + i * .1, .72), Z, Y, .15, .03), MINT)
    return g


def hangar(w, d, size):
    g = Geo(200 + w * d); y0 = pallet(g, w, d, LAMP, FLOOR)
    f = fighter_geo()
    slots = {"M": [(-.05, 0, 0)], "L": [(-.55, .72, 0), (-.55, -.72, 0), (.72, 0, 0)], "long": [(-.72, 0, 0), (.72, 0, 0)]}[size]
    for x, z, a in slots:
        s = {"M": 1.12, "L": .98, "long": .98}[size]
        g.add(f, None, (x + .05, y0 + .32, z), s)
        g.block((x, y0 + .06, z), (.7, .10, .2), GUNMETAL, .015, .03, bottom=False); g.block((x - .1, y0 + .16, z), (.14, .16, .1), STEEL, .01)
        g.beam((x - .65, y0 + .02, z), (x + .75, y0 + .02, z), .07, .03, YELLOW)
        for sx in (-.62, .62):
            for sz in (-.52, .52): g.block((x + sx, y0 + .015, z + sz), (.10, .03, .10), LAMP, 0, bottom=False)
    # gantry frames with a lifting rail
    H = 1.30
    for x in (-w / 2 + .14, w / 2 - .14):
        for sz in (1, -1): g.beam((x, y0, sz * (d / 2 - .14)), (x, H, sz * (d / 2 - .14)), .10, .12, PAINT2, ch=.018); g.beam((x, H - .22, sz * (d / 2 - .14)), (x, H, sz * (d / 2 - .4)), .06, .06, PAINT2)
        g.beam((x, H, -d / 2 + .09), (x, H, d / 2 - .09), .12, .14, YELLOW, ch=.02)
    for sz in (1, -1): g.beam((-w / 2 + .14, H, sz * (d / 2 - .14)), (w / 2 - .14, H, sz * (d / 2 - .14)), .07, .10, PAINT2, ch=.015)
    for i in range(w * 2): g.block((-w / 2 + .4 + i * (w - .8) / (w * 2 - 1), H - .06, d / 2 - .14), (.16, .03, .05), LIGHT, 0)
    g.block((w / 2 - .30, y0 + .16, d / 2 - .28), (.2, .32, .2), ORANGE, .02, .03, bottom=False); g.cyl((-w / 2 + .3, y0, d / 2 - .3), (-w / 2 + .3, y0 + .34, d / 2 - .3), .10, 12, YELLOW, ch=.015)
    return g


def bomb_bay(w, d, size):
    g = Geo(210 + w * d); y0 = pallet(g, w, d, YELLOW, STRUCT); b = bomb_geo()
    nx = {"M": 3, "long": 5}[size]
    H = 1.28; W = w - .28
    for sz in (1, -1):
        g.beam((-W / 2, H, sz * .62), (W / 2, H, sz * .62), .10, .12, PAINT2, ch=.015); g.beam((-W / 2, H, sz * .18), (W / 2, H, sz * .18), .06, .10, GUNMETAL)
        for x in (-W / 2, 0, W / 2) if w > 2 else (-W / 2, W / 2): g.beam((x, y0, sz * .82), (x, H, sz * .62), .10, .10, PAINT2, ch=.015)
    for x in (-W / 2, W / 2): g.beam((x, H, -.66), (x, H, .66), .10, .10, YELLOW, ch=.015)
    # bombs hang nose down over the doors
    R = rot(Z, -90)
    for i in range(nx):
        x = -W / 2 + W * (i + .5) / nx
        for sz in ((1, -1) if size == "long" and i % 2 == 0 else (0,)) if size == "long" else ((1, -1) if i != 1 else (0,)):
            z = sz * .42; g.add(b, R, (x, y0 + .56, z), 1.05)
            g.beam((x, y0 + 1.02, z), (x, H, z), .05, .05, STEEL); g.block((x, y0 + 1.02, z), (.16, .05, .16), GUNMETAL, .01)
    for sz in (1, -1):  # door leaves with hazard bars
        q = rect(v(0, y0 + .012, sz * .40), X, -Z, W, .74)
        g.slab(q, .02, .006, PAINT2)
        for i in range(int(W / .24)): g.slab(rect(v(-W / 2 + .12 + i * .24, y0 + .03, sz * .06), X, -Z, .11, .06), .006, .002, YELLOW)
    return g


def cargo(w, d, size):
    g = Geo(220 + w * d); y0 = pallet(g, w, d, None, FLOOR); r = g.rng
    W, D = w - .30, d - .30
    pal = [BLUE, PAINT2, ORANGE, PAINT, YELLOW, BLUE]
    nx, nz = {"M": (2, 2), "L": (3, 3), "long": (3, 2)}[size]; cw, cd = W / nx, D / nz
    skip = {"M": [(1, 1)], "L": [(1, 1), (2, 2)], "long": [(1, 1)]}[size]
    for i in range(nx):
        for j in range(nz):
            x, z = -W / 2 + cw * (i + .5), -D / 2 + cd * (j + .5)
            if (i, j) in skip:  # loose salvage: broken plate, pipe, a drum
                for m in range(9):
                    R = rot(unit(v(r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-1, 1))), r.uniform(0, 80))
                    g.block((x + r.uniform(-.25, .25), y0 + .08 + m * .035, z + r.uniform(-.25, .25)), (r.uniform(.15, .42), r.uniform(.03, .08), r.uniform(.12, .3)), r.choice([PAINT, GUNMETAL, STEEL, PAINT2, COPPER]), .01, R=R)
                g.cyl((x - .2, y0 + .2, z + .1), (x + .25, y0 + .32, z - .12), .07, 10, COPPER, ch=.01)
                continue
            h = r.choice((.52, .60, .66)); container(g, (x, y0 + h / 2, z), (cw * .92, h, cd * .92), pal[(i * 2 + j * 3) % 6])
            if (i + j) % 2 == 0: container(g, (x, y0 + h + .24, z), (cw * .92, .46, cd * .92), pal[(i + j * 2 + 3) % 6])
    for sx in (1, -1):
        for sz in (1, -1): g.beam((sx * (W / 2 + .05), y0, sz * (D / 2 + .05)), (sx * (W / 2 + .05), y0 + .9, sz * (D / 2 + .05)), .06, .06, YELLOW, ch=.01)
    return g


# ---------------------------------------------------------------- deck pieces
def floor_tile(var=0):
    """One square, top at y = 0, 0.14 thick."""
    g = Geo(230 + var)
    p = rect(v(0, -.14, 0), X, -Z, .985, .985); t = g.slab(p, .13, .012, FLOOR if var != 2 else GUNMETAL, side=GUNMETAL, top=False); g.poly(p[::-1], GUNMETAL)
    g.poly(t, STRUCT)
    q = rect(v(0, -.01, 0), X, -Z, .96, .96)
    if var == 0: g.slab(q, .012, .006, FLOOR)
    elif var == 1:
        for a, b in ((0, .5), (.5, 1)): g.slab(inset(cell(q, a, b, 0, 1), .006), .012, .005, FLOOR)
    else:  # grating over pipes
        for i in range(9): g.beam((-.46, .0, -.44 + i * .11), (.46, .0, -.44 + i * .11), .03, .02, STEEL)
        for x in (-.46, 0, .46): g.beam((x, .0, -.47), (x, .0, .47), .04, .024, STEEL)
    return g


def wall(h=.55, var=0):
    """One unit of outer wall along x. Origin on the deck edge at floor height; the wall stands outboard, from z = 0 to 0.12."""
    g = Geo(240 + var); t = .12
    g.block((0, h / 2 - .07, t / 2 + .0), (1.0, h + .14, t * .72), STRUCT, 0)
    for sd in (1, -1):
        z = t / 2 + sd * t * .36
        q = rect(v(0, h * .5 - .07, z), X * sd, Y, .90, h + .06)
        plating(g, q, rows=[0, .30, 1] if h < 1 else 3, lens=(.9, 1.0) if var == 0 else (.4, .5), th=(.018, .026), ch=.006, p_open=0, p_win=0, p_split=0, p_box=0, p_slot=0, p_vent=0, p_hatch=0, p_recess=0, gap=.016, cls=WALL, alt=WALL)
    for sx in (-1, 1): g.block((sx * .485, h / 2 - .07, t / 2), (.03, h + .14, t * 1.05), RUBBER, .004)
    if var == 1:
        for zz, u in ((-.012, -X), ): g.slab(rect(v(0, h * .72, .002), -X, Y, .30, .09, .01), .012, .004, GUNMETAL); g.poly(rect(v(0, h * .72, -.0125), -X, Y, .26, .055), LIGHT)
    if h < 1: g.block((0, h + .025, t / 2), (1.0, .05, t * 1.25), YELLOW, .012)
    else: g.block((0, h - .03, t / 2), (1.0, .06, t * 1.2), PAINT2, .012)
    return g


def corner(h=.55):
    """Post for an outer corner. Origin on the corner; fills x 0..0.12, z 0..0.12."""
    g = Geo(250); g.block((.06, h / 2 - .07, .06), (.13, h + .14, .13), WALL, .012); g.block((.06, h + .025, .06), (.15, .05, .15), YELLOW, .012); return g


def doorway():
    """Two posts and a lintel across a square's edge, along x, centred on the edge."""
    g = Geo(260)
    for sx in (-1, 1):
        g.block((sx * .44, .60, 0), (.10, 1.2, .12), PAINT2, .015, .02, bottom=False); g.block((sx * .385, .62, 0), (.012, .8, .05), LIGHT, 0); g.block((sx * .44, .04, 0), (.13, .08, .16), YELLOW, .012, bottom=False)
    g.block((0, 1.24, 0), (.98, .09, .13), PAINT2, .015); g.block((0, 1.24, .068), (.24, .04, .01), YELLOW, .004); g.block((0, 1.24, -.068), (.24, .04, .01), YELLOW, .004)
    return g


def lift():
    """Shaft for one deck: one square, two units tall."""
    g = Geo(270)
    g.slab(rect(v(0, 0, 0), X, -Z, .92, .92, .06), .03, .01, GUNMETAL)
    a = rect(v(0, .033, 0), X, -Z, .84, .84, .05); b = inset(a, .06)
    for i in range(len(a)): j = (i + 1) % len(a); g.poly([a[i], a[j], b[j], b[i]], YELLOW, 0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            g.beam((sx * .42, -.14, sz * .42), (sx * .42, 2.0 - .14, sz * .42), .07, .07, BRASS if False else STEEL, ch=.012)
            g.beam((sx * .42, .0, sz * .37), (sx * .42, 1.86, sz * .37), .02, .02, LAMP if False else YELLOW, caps=False)
        for y in (.62, 1.24, 1.82):
            g.beam((sx * .42, y, -.42), (sx * .42, y, .42), .045, .045, STEEL, caps=False); g.beam((-.42, y, sx * .42), (.42, y, sx * .42), .045, .045, STEEL, caps=False)
        g.beam((sx * .42, .62, -.42), (sx * .42, 1.24, .42), .028, .028, STEEL, caps=False)
    return g


def lift_car():
    """The hoist platform, runs from y = 0 to 2 in the shaft."""
    g = Geo(271)
    g.block((0, .06, 0), (.72, .08, .72), PAINT2, .015, .05); g.slab(rect(v(0, .10, 0), X, -Z, .58, .58, .05), .012, .004, YELLOW); g.poly(rect(v(0, .1135, 0), X, -Z, .34, .34), HOT)
    for sx in (-1, 1): g.block((sx * .36, .22, 0), (.05, .30, .26), GUNMETAL, .01); g.block((sx * .36, .36, 0), (.06, .04, .12), LIGHT, .004)
    for i in range(3): shell(g, (-.18 + i * .18, .11, .0), .06, .42, 8)
    return g


def make(pid):
    p = PART[pid]; kd, sz, w, d = p["kind"], p["size"], p["w"], p["d"]
    if "field" in pid: return generator(sz, True)
    if "sprint" in pid: return engine(sz, True)
    if "foam" in pid: return fuel_foam()
    if "vault" in pid: return ammo_vault(sz)
    if "gunner" in pid: return computer(sz, "gunner")
    if "pilot" in pid: return computer(sz, "pilot")
    return {"generator": lambda: generator(sz), "battery": lambda: battery(w, d, sz), "engine": lambda: engine(sz), "fuel": lambda: fuel(w, d, sz), "shield_core": lambda: shield_core(sz),
            "ammo": lambda: ammo(w, d, sz), "computer": lambda: computer(sz), "repair": lambda: repair(sz), "hangar": lambda: hangar(w, d, sz), "bomb_bay": lambda: bomb_bay(w, d, sz), "cargo": lambda: cargo(w, d, sz)}[kd]()


DECK = {"floor_a": lambda: floor_tile(0), "floor_b": lambda: floor_tile(1), "floor_grate": lambda: floor_tile(2), "wall_low_a": lambda: wall(.55, 0), "wall_low_b": lambda: wall(.55, 1),
        "wall_tall": lambda: wall(1.84, 0), "wall_corner": corner, "doorway": doorway, "lift_shaft": lift, "lift_car": lift_car}

if __name__ == "__main__":
    for k in sys.argv[1:] or list(PART) + list(DECK):
        g = make(k) if k in PART else DECK[k]()
        a = np.concatenate([f[0] for f in g.f])
        if k in PART:
            over = max(np.abs(a[:, 0]).max() - PART[k]["w"] / 2, np.abs(a[:, 2]).max() - PART[k]["d"] / 2)
            assert over < 0 and a[:, 1].max() < 1.86, (k, "leaves its footprint by", over, a[:, 1].max())
        g.bake_ao(14, .8)
        save(("rooms/" if k in PART else "deck/") + k, Node("room" if k in PART else "deck", g, mat="room"))
