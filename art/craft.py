"""Small craft and munitions. All fly along +x. Run: /opt/art/bin/python craft.py [name ...]"""
import sys
from lib.geo import *
from lib.plates import *
from lib.glb import Node, save


def fighter_geo(seed=3):
    """1.35 long, 1.1 across."""
    g = Geo(seed)
    def sec(x, w, h, y=0): return [v(x, y - h * .5, w * .30), v(x, y - h * .1, w * .5), v(x, y + h * .28, w * .36), v(x, y + h * .5, w * .16), v(x, y + h * .5, -w * .16), v(x, y + h * .28, -w * .36), v(x, y - h * .1, -w * .5), v(x, y - h * .5, -w * .30)]
    S = [sec(-.52, .26, .2), sec(-.38, .34, .27), sec(.05, .32, .27), sec(.42, .19, .17, -.02), sec(.74, .05, .05, -.05)]
    for i, (a, b) in enumerate(zip(S, S[1:])):
        for j in range(8):
            k = (j + 1) % 8
            q = np.array([a[j], b[j], b[k], a[k]])
            if newell(q) @ (q.mean(0) * [0, 1, 1]) < 0: q = q[::-1]
            g.poly(q, PAINT if j != 3 else PAINT2, 0)
    c = np.array(S[0]); g.poly(c if newell(c)[0] < 0 else c[::-1], GUNMETAL)
    c = np.array(S[-1]); g.poly(c if newell(c)[0] > 0 else c[::-1], GUNMETAL)
    # canopy
    g.hexa([v(.02, .12, .055), v(.34, .075, .045), v(.34, .075, -.045), v(.02, .12, -.055)], [v(.08, .185, .03), v(.24, .135, .025), v(.24, .135, -.025), v(.08, .185, -.03)], GLASS, .008)
    g.block((-.14, .155, 0), (.34, .07, .12), PAINT2, .012, .03, taper=.02)
    for sd in (1, -1):
        # forward-canted wings with slab tips and guns
        w = [v(-.45, -.02, sd * .13), v(.10, -.02, sd * .13), v(-.12, -.10, sd * .5), v(-.45, -.10, sd * .5)]
        for k in (1, -1):
            f = np.array([p + v(0, .018 * k, 0) for p in w])
            if newell(f)[1] * k < 0: f = f[::-1]
            g.poly(f, PAINT)
        g.beam(w[1], w[2], .042, .042, PAINT, ch=.008); g.beam(w[0], w[3], .04, .04, PAINT2, ch=.008)
        q = np.array([v(-.40, .0, sd * .2), v(-.05, .0, sd * .2), v(-.16, -.025, sd * .3), v(-.40, -.025, sd * .3)])
        g.poly((q if newell(q)[1] > 0 else q[::-1]) + v(0, .008, 0), ACCENT)
        g.block((-.24, -.10, sd * .53), (.62, .11, .07), PAINT, .015, .02)
        g.cyl((.05, -.11, sd * .53), (.46, -.11, sd * .53), .014, 6, GUNMETAL)
        g.block((-.24, -.045, sd * .572), (.2, .02, .01), LAMP, 0)
        g.hexa([v(-.55, .06, sd * .13), v(-.25, .06, sd * .13), v(-.25, .06, sd * .10), v(-.55, .06, sd * .10)][::sd], [v(-.66, .32, sd * .235), v(-.52, .32, sd * .235), v(-.52, .32, sd * .215), v(-.66, .32, sd * .215)][::sd], PAINT, 0)
        g.block((-.2, -.02, sd * .19), (.42, .13, .09), PAINT2, .015, .03); g.block((.02, -.02, sd * .19), (.02, .09, .06), STRUCT, 0)
        bell(g, (-.66, .0, sd * .085), .072, .13, 10, shroud=False)
    return g


def missile_geo(L=.62, r=.045, fins=.09, cls=PAINT):
    g = Geo(4)
    h = L / 2
    g.lathe((-h, 0, 0), X, [(0, r * .5), (.02, r * .75), (.02, r), (L * .14, r), (L * .14, r * 1.05), (L * .17, r * 1.05), (L * .17, r), (L * .62, r), (L * .62, r * 1.04), (L * .66, r * 1.04), (L * .66, r), (L * .78, r), (L * .93, r * .55), (L, 0)], 10,
            [GUNMETAL, GUNMETAL, cls, ACCENT, ACCENT, ACCENT, cls, ACCENT, ACCENT, ACCENT, cls, GUNMETAL, GLASS])
    g.poly(ngon(v(-h + .004, 0, 0), Z, Y, r * .62, 8), ENGINE)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        d = v(0, math.cos(a), math.sin(a)); t = v(0, -math.sin(a), math.cos(a))
        for x0, x1, k in ((-h + .01, -h + .13, 1.0), (.02, .1, .6)):
            q = np.array([v(x0, 0, 0) + d * r * .9, v(x1, 0, 0) + d * r * .9, v(x1 - .05 * k, 0, 0) + d * (r + fins * k), v(x0 - .01, 0, 0) + d * (r + fins * k)])
            for s in (1, -1):
                f = q + t * .004 * s
                g.poly(f if newell(f) @ (t * s) > 0 else f[::-1], PAINT2)
    return g


def torpedo_geo():
    g = missile_geo(1.25, .125, .11)
    g2 = Geo(6)
    for x in (-.28, .16): g2.torus((x, 0, 0), X, .128, .018, 14, 6, GUNMETAL)
    g2.torus((.36, 0, 0), X, .128, .012, 14, 6, LAMP)
    for sd in (1, -1): g2.block((-.05, 0, sd * .135), (.5, .05, .04), PAINT2, .01)
    return g.add(g2)


def bomb_geo():
    g = Geo(5)
    g.lathe((-.4, 0, 0), X, [(0, .10), (0, .13), (.16, .2), (.18, .235), (.52, .235), (.52, .25), (.57, .25), (.57, .235), (.66, .2), (.76, .1), (.79, 0)], 14, [GUNMETAL, GUNMETAL, YELLOW, YELLOW, GUNMETAL, GUNMETAL, GUNMETAL, YELLOW, YELLOW, GUNMETAL])
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2; d = v(0, math.cos(a), math.sin(a))
        g.beam(v(-.47, 0, 0) + d * .2, v(-.22, 0, 0) + d * .2, .02, .13, GUNMETAL, up=d)
    g.torus((-.44, 0, 0), X, .225, .016, 14, 5, GUNMETAL)
    return g


def mine_geo():
    g = Geo(6)
    g.sphere((0, 0, 0), .27, 12, 8, PAINT2)
    g.torus((0, 0, 0), Y, .275, .035, 20, 6, GUNMETAL)
    for a in range(8):
        t = 2 * math.pi * a / 8; d = v(math.cos(t), 0, math.sin(t)); g.block(d * .315, (.04, .04, .04), LAMP, 0)
    ds = [v(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)] + [Y, -Y]
    for d in ds:
        d = unit(d)
        g.cyl(d * .25, d * .40, .035, 8, GUNMETAL, ch=.008); g.cyl(d * .40, d * .47, .018, 6, STEEL); g.sphere(d * .48, .026, 6, 4, NAVRED)
    return g


def scout_geo():
    g = Geo(7)
    g.lathe((-.3, 0, 0), X, [(0, 0), (0, .12), (.06, .17), (.34, .17), (.42, .13), (.46, .13), (.46, 0)], 8, [GUNMETAL, PAINT2, PAINT, PAINT, GUNMETAL, GLASS], edge=[0, 1, 0, 1, 0, 0], phase=math.pi / 8)
    g.sphere((.17, 0, 0), .085, 10, 6, LAMP)
    for sd in (1, -1):
        g.beam((-.1, 0, sd * .15), (-.1, 0, sd * .62), .04, .05, GUNMETAL)
        q = rect(v(-.1, .0, sd * .5), X, -Z, .34, .42)
        g.slab(q, .02, .005, STEEL); g.poly(q[::-1], GUNMETAL)
        for i in range(2):
            for j in range(3): g.slab(rect(v(-.18 + i * .16, .02, sd * .5 + (j - 1) * .13), X, -Z, .14, .115), .006, .002, ACCENT)
        whip(g, (.05, .15, sd * .05), v(.2, 1, sd * .5), .3, .007)
    for a in (0, 90, 180, 270):
        d = rot(X, a) @ unit(v(0, 1, 1)); g.cyl(v(-.26, 0, 0) + d * .2, v(-.12, 0, 0) + d * .2, .04, 8, PAINT2, ch=.008); g.beam(v(-.19, 0, 0) + d * .12, v(-.19, 0, 0) + d * .2, .03, cls=GUNMETAL)
        g.poly(ngon(v(-.263, 0, 0) + d * .2, Z, Y, .03, 8), ENGINE)
    g.lathe((-.02, .17, 0), unit(v(.5, 1, 0)), [(0, .02), (.06, .02), (.07, .06), (.13, .16), (.12, .16), (.07, .02)], 14, [GUNMETAL, PAINT2, PAINT2, STEEL, STEEL], crease=60)
    return g


PROPS = dict(fighter=(fighter_geo, [(-.66, 0, .085, .072), (-.66, 0, -.085, .072)]), missile=(missile_geo, [(-.31, 0, 0, .04)]), torpedo=(torpedo_geo, [(-.625, 0, 0, .1)]),
             bomb=(bomb_geo, []), mine=(mine_geo, []), scout_drone=(scout_geo, [(-.3, 0, 0, .1)]))
if __name__ == "__main__":
    for k in sys.argv[1:] or PROPS:
        f, e = PROPS[k]
        g = f().bake_ao(16, .5)
        save("craft/" + k, Node("body", g, kids=[Node(f"engine_{i + 1}", pos=p[:3], scale=p[3]) for i, p in enumerate(e)]))
