"""Outside parts. Run: /opt/art/bin/python parts.py [part id ...]
Top/bottom parts: +y outward, barrels along +x. Side parts (racks, boosters, emitters): +z outward, +x to the bow.
Turrets: base > turret (turn about y) > elev (turn about z) > barrel_n (slide along -x to recoil) > muzzle_n (fires along its +x)."""
import sys
from lib.geo import *
from lib.plates import *
from lib.glb import Node, save

R = MOUNT_R
OUTZ = np.array([[0, 0, 1], [0, 1, 0], [-1, 0, 0.0]])  # turns +x into... see muzzle(): columns are images of x,y,z
TO_Z = np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0.0]])  # local +x points along ship +z


def base_ring(g, r, h=.10, cls=PAINT2):
    k = 14 if r < .6 else (22 if r < 1.1 else 30)
    g.lathe((0, 0, 0), Y, [(0, r), (h * .55, r), (h * .8, r * .96), (h * .8, r * .88), (h * 1.5, r * .86), (h * 1.5, 0)], k, [cls, cls, cls, GUNMETAL, GUNMETAL], edge=[0, 1, 0, 0, 0])
    b = 8 if r < .6 else 14
    for i in range(b):
        t = 2 * math.pi * i / b
        g.slab(ngon(v(math.cos(t) * r * .92, h * .8, math.sin(t) * r * .92), X, -Z, r * .035, 6), h * .25, .005, STEEL)
    return h * 1.5


def turret_house(g, y, L, W, H, nose=.34, back=.2, slope=.22, cls=PAINT, det=True, panel=True):
    """Faceted armoured gunhouse, open for the cradle at the front."""
    x0, x1, z = -L * .52, L * .48, W / 2
    bot = [v(x0, y, z - back * W), v(x0 + back * L, y, z), v(x1 - nose * L, y, z), v(x1, y, z - nose * W * .62), v(x1, y, -z + nose * W * .62), v(x1 - nose * L, y, -z), v(x0 + back * L, y, -z), v(x0, y, -z + back * W)]
    c = v(-L * .06, 0, 0)
    mid = [p + Y * H * .34 + (p - c) * [.03, 0, .06] for p in bot]
    top = [v(c[0] + (p[0] - c[0]) * (.52 if p[0] > 0 else .90), p[1] + H, p[2] * .74) for p in bot]
    top = [p - v(0, .08 * H if p[0] > 0 else 0, 0) for p in top]
    g.poly(np.array(bot) if newell(np.array(bot))[1] < 0 else np.array(bot)[::-1], GUNMETAL)
    ch = .014 * max(1, L)
    for a in range(8):
        b = (a + 1) % 8
        for p, q, lo in ((bot, mid, 1), (mid, top, 0)):
            f = np.array([p[a], p[b], q[b], q[a]])
            if newell(f) @ (f.mean(0) - v(0, y + H * .5, 0)) < 0: f = f[::-1]
            g.poly(f, STRUCT)
            if frame(f)[4] < .05 or frame(f)[5] < .04: continue
            t = g.slab(inset(f, .008), .035 * max(.8, L), ch, cls if not (a in (2, 4) and lo == 0 and 0) else PAINT2)
            if det and L > 1 and a in (1, 5) and lo == 0: vent(g, t, frame(t)[4] * .35, frame(t)[5] * .5, cu=-frame(t)[4] * .2)
            if det and L > 1 and a in (7,) and lo == 0: slot(g, t, frame(t)[4] * .4, frame(t)[5] * .35)
    tp = np.array(top)
    if newell(tp)[1] < 0: tp = tp[::-1]
    g.poly(tp, STRUCT)
    t = g.slab(inset(tp, .008), .03 * max(.8, L), ch, cls)
    if panel:
        q = rect(v(-L * .02, y + H - .03 * H + .03 * max(.8, L), 0), X, -Z, L * .24, W * .26, L * .03)
        g.slab(q, .03 * L + .02, .01, ACCENT)
    yy = y + H + .02
    g.block((-L * .34, yy + .02 * L, W * .16), (L * .16, .1 * L, W * .16), PAINT2, .01, .02 * L)
    g.cyl((-L * .30, yy, -W * .18), (-L * .30, yy + .10 * L, -W * .18), .05 * L, 10, GUNMETAL, ch=.012 * L)
    if L > 1:
        for sd in (1, -1):  # rangefinder ears, grab rails
            g.beam((-L * .14, y + H * .72, sd * W * .42), (-L * .14, y + H * .72, sd * W * .64), .15 * L * .7, .11 * L, PAINT2, ch=.015)
            g.poly(rect(v(-L * .14 + .053 * L + .004, y + H * .72, sd * W * .58), Z * -1, Y, .06 * L, .05 * L), GLASS)
    return x1


def barrel(g, x0, L, r, jacket=.42, brake=True, cls=STEEL, n=12):
    pr = [(0, r * 1.75), (L * jacket * .75, r * 1.7), (L * jacket * .8, r * 1.3), (L * jacket, r * 1.3), (L * jacket, r)]
    c = [PAINT, PAINT, PAINT2, PAINT2]
    if brake:
        pr += [(L * .84, r * .82), (L * .84, r * 1.35), (L * .985, r * 1.35), (L, r * 1.2), (L, r * .6), (L * .93, r * .6), (L * .93, 0)]
        c += [cls, GUNMETAL, GUNMETAL, GUNMETAL, GUNMETAL, SOOT, SOOT]
    else:
        pr += [(L, r * .85), (L, r * .5), (L * .95, r * .5), (L * .95, 0)]; c += [cls, GUNMETAL, SOOT, SOOT]
    g.lathe((x0, 0, 0), X, pr, n, c)
    if brake:
        for k in (.87, .915, .96):
            g.torus((x0 + L * k, 0, 0), X, r * 1.35, r * .1, n, 4, STEEL)


def gun(size, k):
    r = R[size]; g = Geo(21); h = base_ring(g, r)
    L = {"S": .86, "M": 1.66, "L": 2.5}[size]; W = {"S": .66, "M": 1.3, "L": 2.15}[size]; H = {"S": .32, "M": .52, "L": .74}[size]
    t = Geo(22); x1 = turret_house(t, h, L, W, H)
    ty = h + H * .52; tx = x1 - L * .20
    e = Geo(23)
    br = {"S": .046, "M": .070, "L": .084}[size]; bl = {"S": 1.0, "M": 1.75, "L": 2.6}[size]
    # mantlet
    e.lathe(v(0, 0, -W * .27), Z, [(0, 0), (0, H * .27), (W * .54, H * .27), (W * .54, 0)], 14, PAINT2, crease=40)
    e.block((L * .12, 0, 0), (L * .16, H * .46, W * .5), PAINT2, .015, .03)
    sp = W * .52 / k; el = Node("elev", e, pos=(tx, ty, 0)); kids = []
    for i in range(k):
        z = (i - (k - 1) / 2) * sp
        b = Geo(24 + i); barrel(b, 0, bl, br if k < 4 else br * .95)
        kids.append(Node(f"barrel_{i + 1}", b, pos=(L * .19, 0, z), kids=[Node(f"muzzle_{i + 1}", pos=(bl, 0, 0))]))
    el.kids = kids
    return Node("base", g, kids=[Node("turret", t, kids=[el])])


def rail(size):
    r = R[size]; g = Geo(31); h = base_ring(g, r); s = r / .95
    t = Geo(32)
    # open yoke: two cheeks with the gun slung between
    t.lathe((0, h, 0), Y, [(0, r * .8), (.1 * s, r * .8), (.16 * s, r * .7), (.16 * s, 0)], 24, [PAINT, PAINT, PAINT2], edge=[0, 1, 0])
    for sd in (1, -1):
        p = [v(-.72 * s, h + .14 * s, sd * .50 * s), v(.42 * s, h + .14 * s, sd * .50 * s), v(.30 * s, h + .72 * s, sd * .50 * s), v(-.12 * s, h + .92 * s, sd * .50 * s), v(-.52 * s, h + .72 * s, sd * .50 * s)]
        q = np.array(p)
        if newell(q)[2] * sd < 0: q = q[::-1]
        t.poly(q[::-1] - Z * sd * .02, PAINT2); f = t.slab(q - Z * sd * .02, .18 * s, .03 * s, PAINT)
        t.lathe(v(-.12 * s, h + .55 * s, sd * .64 * s), Z * sd, [(0, .17 * s), (.05 * s, .17 * s), (.07 * s, .14 * s), (.07 * s, 0)], 14, [ACCENT, ACCENT, GUNMETAL], edge=[0, 1, 0])
        t.block((-.55 * s, h + .3 * s, sd * .72 * s), (.4 * s, .28 * s, .12 * s), PAINT2, .02, .03)
    y = h + .55 * s
    e = Geo(33)
    e.block((-.30 * s, 0, 0), (1.05 * s, .52 * s, .72 * s), PAINT, .03 * s, .1 * s)
    e.block((-.95 * s, 0, 0), (.35 * s, .40 * s, .52 * s), GUNMETAL, .02 * s, .06 * s)
    for i in range(3): e.torus((-.98 * s + i * .1 * s, 0, 0), X, .24 * s, .03 * s, 14, 6, COPPER)
    bl = 2.9 * s; b = Geo(34)
    for sd in (1, -1):
        b.beam((0, 0, sd * .11 * s), (bl, 0, sd * .085 * s), .09 * s, .20 * s, GUNMETAL, ch=.015 * s)
        b.beam((.1 * s, 0, sd * .058 * s), (bl * .985, 0, sd * .035 * s), .012 * s, .09 * s, LAMP, caps=False)
    for i in range(7):
        x = .25 * s + i * .37 * s; w = .40 * s - i * .018 * s
        b.block((x, 0, 0), (.10 * s, w, w), PAINT if i % 2 == 0 else PAINT2, .015 * s, .06 * s)
        b.block((x, w / 2, 0), (.05 * s, .02 * s, w * .4), LAMP, 0)
    b.beam((.1 * s, .17 * s, 0), (bl * .72, .13 * s, 0), .05 * s, .04 * s, COPPER)
    return Node("base", g, kids=[Node("turret", t, kids=[Node("elev", e, pos=(-.12 * s, y, 0), kids=[Node("barrel_1", b, pos=(.2 * s, 0, 0), kids=[Node("muzzle_1", pos=(bl, 0, 0))])])])])


def beam(size):
    r = R[size]; s = r / .95; g = Geo(41); h = base_ring(g, r)
    t = Geo(42)
    t.lathe((0, h, 0), Y, [(0, r * .78), (.12 * s, r * .78), (.2 * s, r * .6), (.2 * s, 0)], 20, [PAINT, PAINT, PAINT2], edge=[0, 1, 0])
    for sd in (1, -1):
        t.hexa([v(-.4 * s, h + .1 * s, sd * .36 * s), v(.3 * s, h + .1 * s, sd * .36 * s), v(.3 * s, h + .1 * s, sd * .54 * s), v(-.4 * s, h + .1 * s, sd * .54 * s)][::-sd],
               [v(-.22 * s, h + .72 * s, sd * .36 * s), v(.12 * s, h + .72 * s, sd * .36 * s), v(.12 * s, h + .72 * s, sd * .48 * s), v(-.22 * s, h + .72 * s, sd * .48 * s)][::-sd], PAINT, .025 * s)
        t.pipe([v(-.5 * s, h + .12 * s, sd * .3 * s), v(-.62 * s, h + .35 * s, sd * .3 * s), v(-.55 * s, h + .55 * s, sd * .22 * s)], .04 * s, 6, COPPER)
    e = Geo(43)
    e.lathe((-.85 * s, 0, 0), X, [(0, 0), (0, .2 * s), (.06 * s, .27 * s), (.55 * s, .30 * s), (.60 * s, .34 * s), (1.0 * s, .34 * s), (1.05 * s, .28 * s), (1.05 * s, 0)], 16, [GUNMETAL, PAINT2, PAINT2, PAINT, PAINT, PAINT, GUNMETAL], edge=[0, 1, 0, 1, 0, 1, 0])
    for i in range(3): e.torus((-.7 * s + i * .13 * s, 0, 0), X, .29 * s, .028 * s, 16, 6, LAMP if i == 1 else COPPER)
    b = Geo(44); bl = 1.55 * s
    b.lathe((0, 0, 0), X, [(0, .2 * s), (.35 * s, .17 * s), (bl * .75, .13 * s), (bl * .75, .2 * s), (bl * .9, .23 * s), (bl, .23 * s), (bl, .17 * s), (bl * .86, .11 * s), (bl * .86, 0)], 16, [STEEL, STEEL, GUNMETAL, PAINT2, PAINT, GUNMETAL, GUNMETAL, LAMP], edge=[0, 0, 0, 0, 1, 0, 0, 0])
    for i in range(4): b.torus((.42 * s + i * .17 * s, 0, 0), X, .165 * s, .018 * s, 14, 5, GUNMETAL)
    for i in range(3):
        d = rot(X, 120 * i + 60) @ Y
        b.beam(v(.05 * s, 0, 0) + d * .22 * s, v(bl * .95, 0, 0) + d * .235 * s, .05 * s, .05 * s, PAINT2, up=d, ch=.01 * s)
    return Node("base", g, kids=[Node("turret", t, kids=[Node("elev", e, pos=(-.05 * s, h + .55 * s, 0), kids=[Node("barrel_1", b, pos=(.15 * s, 0, 0), kids=[Node("muzzle_1", pos=(bl, 0, 0))])])])])


def pd(size):
    r = R[size]; g = Geo(51); h = base_ring(g, r); t = Geo(52); e = Geo(53)
    if size == "S":
        t.lathe((0, h, 0), Y, [(0, .34), (.07, .34), (.1, .28), (.1, 0)], 16, [PAINT, PAINT, PAINT2], edge=[0, 1, 0])
        for sd in (1, -1): t.block((-.02, h + .25, sd * .2), (.26, .34, .07), PAINT, .015, .06)
        t.sphere((-.26, h + .1, 0), .13, 12, 5, PAINT, half=True); t.cyl((-.26, h, 0), (-.26, h + .11, 0), .13, 12, PAINT2)
        e.block((-.04, 0, 0), (.34, .2, .28), PAINT2, .02, .05); e.block((-.02, .13, 0), (.16, .06, .12), ACCENT, .01, .02)
        b = Geo(54); n = 6
        for i in range(n):
            d = rot(X, 360 * i / n) @ Y * .035; b.cyl(v(0, 0, 0) + d, v(.52, 0, 0) + d, .0125, 6, GUNMETAL)
        for x in (.12, .30, .47): b.cyl((x, 0, 0), (x + .03, 0, 0), .058, 10, STEEL)
        bs = [Node("barrel_1", b, pos=(.13, 0, 0), kids=[Node("muzzle_1", pos=(.53, 0, 0))])]; y = h + .27; x = 0
    else:
        x1 = turret_house(t, h, 1.25, 1.15, .5, panel=True); y = h + .32; x = .2
        t.lathe((-.36, h + .5, 0), Y, [(0, .04), (.14, .04), (.14, .0)], 8, GUNMETAL)
        t.lathe((-.33, h + .66, 0), unit(v(1, .35, 0)), [(-.02, .03), (0, .1), (.07, .22), (.055, .22), (0, .03)], 14, [PAINT2, PAINT2, STEEL, STEEL], crease=60)
        e.lathe(v(0, 0, -.34), Z, [(0, 0), (0, .16), (.68, .16), (.68, 0)], 12, PAINT2, crease=40)
        bs = []
        for i, (yy, z) in enumerate(((.075, .2), (.075, -.2), (-.075, .2), (-.075, -.2))):
            b = Geo(55 + i); b.lathe((0, 0, 0), X, [(0, .062), (.35, .058), (.35, .036), (.78, .034), (.78, .055), (.95, .06), (.95, .03), (.9, 0)], 10, [PAINT2, GUNMETAL, STEEL, GUNMETAL, GUNMETAL, GUNMETAL, SOOT])
            bs.append(Node(f"barrel_{i + 1}", b, pos=(.12, yy, z), kids=[Node(f"muzzle_{i + 1}", pos=(.95, 0, 0))]))
    return Node("base", g, kids=[Node("turret", t, kids=[Node("elev", e, pos=(x, y, 0), kids=bs)])])


def side_base(g, w, h, d=.1, cut=.12):
    p = rect(v(0, 0, 0), X, Y, w, h, cut)
    g.poly(p[::-1], GUNMETAL)
    t = g.slab(p, d, .02, PAINT2)
    c, u, k, n, *_ = frame(rect(v(0, 0, d), X, Y, w, h))
    for sx in (-1, 1):
        for sy in (-1, 1): g.slab(ngon(v(sx * (w / 2 - cut * .75), sy * (h / 2 - cut * .75), d), X, Y, .035 * w ** .5, 6), .025, .006, STEEL)
    return d


def rack(size):
    cols, rows, w, h, dp = {"S": (2, 1, .92, .62, .42), "M": (3, 2, 1.75, 1.3, .72), "L": (5, 3, 2.8, 1.85, .95)}[size]
    g = Geo(61); z0 = side_base(g, w * 1.03, h * 1.12)
    # armoured box; the face is drawn as a frame round each tube
    p = rect(v(0, 0, z0), X, Y, w * .96, h * .98, .05 * w)
    t = g.slab(p, dp, .03, PAINT, side=PAINT, taper=.03)
    px, py = w * .84 / cols, h * .84 / rows; tr = min(px, py) * .36
    kids = []
    zf = z0 + dp
    k = 0
    for j in range(rows):
        for i in range(cols):
            c = v((i - (cols - 1) / 2) * px, ((rows - 1) / 2 - j) * py, zf)
            g.lathe(c - Z * .02, Z, [(0, tr * 1.22), (.06, tr * 1.22), (.075, tr * 1.12), (.075, tr * .98), (.0, tr * .95)], 16, [GUNMETAL, GUNMETAL, GUNMETAL, SOOT], edge=[0, 1, 0, 0])
            g.lathe(c - Z * .01, Z, [(0, tr * .93), (.03, tr * .84), (.045, tr * .4), (.05, 0)], 16, [BLUE, BLUE, BLUE], crease=50)
            k += 1; kids.append(Node(f"muzzle_{k}", pos=c + Z * .05, rot=TO_Z))
    for sd in (1, -1):  # side ribs, lifting eyes
        for i in range(2 if size == "S" else 4):
            y = (i - (1 if size == "S" else 3) / 2) * h * .22
            g.beam(v(sd * w * .485, y, z0), v(sd * w * .475, y, z0 + dp * .8), .04 * w ** .5, .05, PAINT2, up=X * sd, ch=.008)
        g.block((sd * w * .3, h * .5, z0 + dp * .5), (.1 * w, .06, .3 * dp), GUNMETAL, .01)
        g.block((sd * w * .3, -h * .5, z0 + dp * .5), (.1 * w, .06, .3 * dp), GUNMETAL, .01)
    g.slab(rect(v(0, h * .487, z0 + dp * .55), X, -Z, w * .3, dp * .3, .02), .02, .006, ACCENT)
    return Node("base", g, kids=kids)


def torpedo_rack():
    from craft import torpedo_geo
    g = Geo(66); z0 = side_base(g, 1.8, 1.5)
    kids = []
    for i, y in enumerate((.36, -.36)):
        o = v(-.86, y, z0 + .36)
        g.lathe(o, X, [(0, 0), (0, .24), (.06, .29), (.30, .29), (.30, .32), (.40, .32), (.40, .29), (1.25, .29), (1.25, .33), (1.38, .33), (1.72, .29), (1.72, .22), (1.45, .21), (1.45, 0)], 18,
                [GUNMETAL, PAINT2, PAINT2, ACCENT, ACCENT, ACCENT, PAINT, GUNMETAL, GUNMETAL, PAINT2, GUNMETAL, SOOT, SOOT], edge=[0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 0])
        g.lathe(v(.45, y, z0 + .36), X, [(0, .17), (.22, .15), (.34, .07), (.37, 0)], 12, [YELLOW, GUNMETAL, GLASS], crease=60)
        for x in (-.5, .1): g.block((x, y, z0 + .14), (.16, .5, .3), PAINT2, .02)
        for x in (-.32, .3): g.torus((x, y, z0 + .36), X, .295, .022, 18, 5, GUNMETAL)
        kids.append(Node(f"muzzle_{i + 1}", pos=(.95, y, z0 + .36)))
    g.block((-.1, 0, z0 + .5), (.9, .14, .3), PAINT, .02, .04)
    g.block((-.1, 0, z0 + .66), (.3, .06, .03), LAMP, .005)
    return Node("base", g, kids=kids)


def booster(size):
    g = Geo(71); kids = []
    r, L, ys = {"S": (.27, 1.25, (0,)), "M": (.52, 2.3, (0,)), "L": (.58, 3.0, (.66, -.66))}[size]
    w = {"S": .95, "M": 1.75, "L": 2.6}[size]
    z0 = side_base(g, w, {"S": .6, "M": 1.2, "L": 2.5}[size])
    for i, y in enumerate(ys):
        z = z0 + r * 1.12; o = v(-L * .40, y, z)
        n = 16 if size == "S" else 24
        g.lathe(o, X, [(0, r * .7), (0, r * .92), (L * .04, r), (L * .24, r), (L * .24, r * 1.04), (L * .27, r * 1.04), (L * .27, r), (L * .56, r), (L * .56, r * 1.05), (L * .62, r * 1.05), (L * .62, r), (L * .70, r), (L * .86, r * .55), (L * .90, r * .32), (L * .90, 0)], n,
                [GUNMETAL, PAINT2, PAINT, GUNMETAL, GUNMETAL, GUNMETAL, PAINT, ACCENT, ACCENT, ACCENT, PAINT, PAINT2, GUNMETAL, GUNMETAL], edge=[0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        bell(g, (-L * .40 - r * .95, y, z), r * .86, r * 1.25, n)
        kids.append(Node(f"engine_{i + 1}", pos=(-L * .40 - r * .95, y, z), scale=r * .86))
        for x in (-L * .24, L * .10):  # clamps to the pylon
            g.torus((x, y, z), X, r * 1.02, r * .055, n, 6, GUNMETAL)
            g.block((x, y, z0 + r * .16), (r * .34, r * .9, r * .45), PAINT2, .02)
        for a in (55, -55):
            d = rot(X, a) @ Z; e = lambda x: v(x, y, z) + d * r * 1.05
            g.pipe([e(-L * .30), e(-L * .22), e(L * .08), e(L * .16)], r * .055, 6, COPPER if a > 0 else STEEL)
        d = rot(X, 20) @ Z
        g.slab(rect(v(L * -.05, y, z) + d * r * .985, X, np.cross(d, X), L * .16, r * .42, .02), .03, .008, PAINT2)
    return Node("base", g, kids=kids)


def emitter(size):
    k, r = {"S": (1, .46), "M": (2, .86), "L": (3, 1.3)}[size]
    g = Geo(81); z0 = side_base(g, r * 2.05, r * 2.05, cut=r * .6)
    if size == "L":
        for sd in (1, -1):
            g.block((sd * 1.42, 0, .28), (.3, 1.5, .42), PAINT, .03, .08); windows(g, rect(v(sd * 1.42, 0, .49), Y, -X, 1, .2), 6, cls=LAMP)
    n = 8
    # dished octagonal mirror
    d = r * .42
    g.lathe((0, 0, z0), Z, [(0, r * .96), (d * .5, r * 1.0), (d * .62, r * .94), (d * .62, r * .84), (d * .15, r * .45), (d * .15, 0)], n, [PAINT, PAINT, PAINT, PAINT2, GUNMETAL], edge=[0, 1, 0, 0, 0], phase=math.pi / 8, flat=True)
    g.lathe((0, 0, z0 + d * .1), Z, [(0, r * .3), (d * .9, r * .26), (d * 1.15, r * .19), (d * 1.15, 0)], 16, [GUNMETAL, STEEL, LAMP], edge=[0, 1, 0])
    rings = {1: [.42], 2: [.42, .76], 3: [.40, .66, .92]}[k]
    for i, q in enumerate(rings):
        zz = z0 + d * (.55 + .22 * (i + (2 if k == 1 else 0) * .5))
        g.torus((0, 0, zz), Z, r * q, r * (.04 if k > 1 else .055), 32 if k > 1 else 20, 8, LAMP)
        g.torus((0, 0, zz - r * .055), Z, r * q, r * .05, 24, 6, GUNMETAL)
    for i in range(4 if k < 3 else 8):  # clamps that carry the rings
        a = 2 * math.pi * (i + .5) / (4 if k < 3 else 8); e = X * math.cos(a) + Y * math.sin(a)
        ro = r * rings[-1]
        g.beam(e * ro * 1.10 + Z * (z0 + d * .3), e * ro * .99 + Z * (z0 + d * 1.18), r * .13, r * .09, PAINT2, up=e, ch=.012)
        g.beam(e * r * .28 + Z * (z0 + d * .5), e * ro * 1.05 + Z * (z0 + d * .5), r * .05, r * .07, GUNMETAL, up=Z)
    return Node("base", g, kids=[Node("centre", pos=(0, 0, z0 + d * 1.2))])


def sensor(size):
    r = R[size]; g = Geo(91); h = base_ring(g, r * .9)
    t = Geo(92)
    if size == "S":
        g.block((0, h + .1, 0), (.42, .2, .42), PAINT, .025, .1, taper=.05)
        t.cyl((0, .15, 0), (0, 1.05, 0), .035, 8, GUNMETAL, r1=.02)
        for y, w in ((.55, .62), (.72, .42), (.88, .26)):
            t.beam((0, y, -w / 2), (0, y, w / 2), .028, cls=STEEL)
            for sd in (1, -1): t.beam((0, y - .05, sd * w / 2), (0, y + .09, sd * w / 2), .018, cls=STEEL)
        t.block((0, 1.07, 0), (.05, .05, .05), NAVRED, 0)
        t.lathe((.04, .36, 0), X, [(0, .02), (.02, .1), (.08, .16), (.065, .16), (.02, .02)], 12, [PAINT2, PAINT2, STEEL, STEEL], crease=60)
    else:
        s = r / .95; big = size == "L"
        g.lathe((0, h, 0), Y, [(0, r * .74), (.16 * s, r * .74), (.30 * s, r * .5), (.30 * s, 0)], 8 if big else 12, [PAINT, PAINT, PAINT2], edge=[0, 0, 0], phase=math.pi / 8, flat=True)
        y = .30 * s
        t.cyl((0, y, 0), (0, y + .3 * s, 0), .2 * s, 14, GUNMETAL, ch=.02)
        t.beam((0, y + .3 * s, -.34 * s), (0, y + .3 * s, .34 * s), .2 * s, .16 * s, PAINT2, ch=.02)
        ax = unit(v(1, .35, 0)); D = .72 * s; o = v(.05 * s, y + .62 * s, 0)
        t.lathe(o, ax, [(-.1 * s, .05 * s), (-.1 * s, .18 * s), (0, .24 * s), (.10 * s, D * .62), (.25 * s, D), (.22 * s, D * 1.0), (.08 * s, D * .6), (.03 * s, .06 * s), (.03 * s, 0)], 24, [GUNMETAL, GUNMETAL, PAINT, PAINT, STEEL, PAINT2, PAINT2, GUNMETAL], crease=60, edge=[0, 0, 0, 0, 1, 0, 0, 0])
        for i in range(3):
            e = rot(ax, 120 * i) @ unit(np.cross(ax, Z)); t.beam(o + ax * .22 * s + e * D * .92, o + ax * .62 * s, .025 * s, cls=STEEL, caps=False)
        t.cyl(o + ax * .56 * s, o + ax * .7 * s, .06 * s, 8, GUNMETAL, ch=.01); t.sphere(o + ax * .7 * s, .035 * s, 8, 4, LAMP)
        for i in range(8):
            e = rot(ax, 45 * i) @ unit(np.cross(ax, Z)); t.beam(o + ax * -.02 * s + e * .2 * s, o + ax * .21 * s + e * D * .98, .03 * s, .05 * s, GUNMETAL, up=ax, caps=False)
        t.block(o - ax * .2 * s, (.3 * s, .28 * s, .34 * s), PAINT2, .02, .05)
        if big:
            for sd in (1, -1):
                g.beam((-.2, h + .2, sd * 1.05), (-.2, h + 1.15, sd * 1.12), .2, .3, PAINT, up=X, ch=.03)
                q = rect(v(.02, h + .78, sd * 1.12), Z * -1, Y, .55, .8, .06); g.poly(q[::-1], GUNMETAL); f = g.slab(q, .1, .02, PAINT2)
                plq = rect(v(.125, h + .78, sd * 1.12), Z * -1, Y, .46, .7)
                for a in range(4):
                    for b in range(6): g.slab(inset(cell(plq, a / 4, (a + 1) / 4, b / 6, (b + 1) / 6), .01), .015, .005, GLASS)
        else:
            g.block((-.55, h + .2, .3), (.24, .3, .24), PAINT2, .02, .05); whip(g, (-.55, h + .34, .3), Y, .9)
    return Node("base", g, kids=[Node("spin", t, pos=(0, h, 0))])


def armour(size):
    r = {"S": .56, "M": 1.05, "L": 1.5}[size]; g = Geo(95); th = {"S": .16, "M": .26, "L": .36}[size]
    p = rect(v(0, 0, 0), X, -Z, 2 * r, 2 * r, .35 * r); g.poly(p[::-1], GUNMETAL)
    g.slab(p, th * .5, .02, PAINT2)
    k = {"S": 1, "M": 2, "L": 3}[size]
    q = rect(v(0, th * .5, 0), X, -Z, 1.86 * r, 1.86 * r)
    rr = g.rng
    for i in range(k):
        cuts = [0, .5, 1] if (i % 2 or k == 1) else [0, .33, .67, 1]
        if k == 1: cuts = [0, 1]
        for a, b in zip(cuts, cuts[1:]):
            c = inset(cell(q, a, b, i / k, (i + 1) / k), .02)
            _, u, w, n, du, dw = frame(c)
            f = g.slab(rect(c.mean(0), u, w, du, dw, .12 * min(du, dw)), th * rr.uniform(.6, .9), .035, PAINT)
            _, _, _, _, du, dw = frame(rect(f.mean(0), u, w, du - .07, dw - .07))
            for sx in (-1, 1):
                for sy in (-1, 1): g.slab(ngon(f.mean(0) + u * sx * (du / 2 - .09) + w * sy * (dw / 2 - .09), u, w, .035, 6), .02, .005, STEEL)
            if size != "S" and rr.random() < .5: g.slab(rect(f.mean(0), u, w, du * .5, .05), .012, .004, ACCENT)
    if size == "L":
        for sd in (1, -1): g.beam((-1.3, th * 1.25, sd * .48), (1.3, th * 1.25, sd * .48), .16, .14, PAINT2, ch=.03)
    return Node("base", g)


ALL = {"gun_s": lambda: gun("S", 1), "gun_m": lambda: gun("M", 2), "gun_l": lambda: gun("L", 4), "rail_m": lambda: rail("M"), "rail_l": lambda: rail("L"),
       "beam_s": lambda: beam("S"), "beam_m": lambda: beam("M"), "beam_l": lambda: beam("L"), "pd_s": lambda: pd("S"), "pd_m": lambda: pd("M"),
       "missile_s": lambda: rack("S"), "missile_m": lambda: rack("M"), "missile_l": lambda: rack("L"), "torpedo_m": torpedo_rack,
       "booster_s": lambda: booster("S"), "booster_m": lambda: booster("M"), "booster_l": lambda: booster("L"),
       "emitter_s": lambda: emitter("S"), "emitter_m": lambda: emitter("M"), "emitter_l": lambda: emitter("L"),
       "sensor_s": lambda: sensor("S"), "sensor_m": lambda: sensor("M"), "sensor_l": lambda: sensor("L"),
       "armour_s": lambda: armour("S"), "armour_m": lambda: armour("M"), "armour_l": lambda: armour("L")}


def bake(n):
    if n.geo: n.geo.bake_ao(14, .7)
    for k in n.kids: bake(k)


if __name__ == "__main__":
    for k in sys.argv[1:] or ALL:
        n = ALL[k](); bake(n); save("parts/" + k, n)
