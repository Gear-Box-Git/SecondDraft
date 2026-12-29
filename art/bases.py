"""Bases on sculpted asteroids: depot, slip, yard, foundry. Run: /opt/art/bin/python bases.py [name ...]
Platform top is y = 0, the dock opens towards +x. Separate nodes: rock, platform, tower, tanks, turret_n, gantry, crane, stacks."""
import sys
import bpy
from mathutils import Vector, noise
from lib.geo import *
import lib.plates as P
from lib.plates import *
from lib.glb import Node, save
from rocks import ico, nz, cavity, smooth_mesh
from hulls import container
import parts as PT


def island(seed, lx, lz, depth, sub=5):
    """A torn-off mountain with its top planed flat for the platform."""
    r = np.random.default_rng(seed); V, F = ico(sub); off = Vector(r.uniform(-50, 50, 3))
    p = V * (1 + .30 * nz(V, 1.1, off, 3) + .10 * nz(V, 3.0, off, 4))[:, None]
    for _ in range(12):
        n = unit(r.normal(size=3) * [1, .5, 1]); h = np.percentile(p @ n, r.uniform(84, 95)); p -= (np.maximum(p @ n - h, 0) * .85)[:, None] * n
    y = p[:, 1]
    under = np.clip(-y, 0, None)
    k = 1 - .36 * np.clip(under, 0, 1.2) ** 1.3  # narrows below
    p[:, 0] *= lx * .68 * k; p[:, 2] *= lz * .80 * k; p[:, 1] = np.where(y > 0, y * depth * .30, y * depth)
    N = V
    p += N * (nz(p, .16, off, 4) * 1.3 + nz(p, .5, off, 3) * .35)[:, None]
    ridge = np.array([noise.ridged_multi_fractal(Vector(q * .11 + off), 1.0, 2.1, 4, 1.0, 2.0) for q in p]); p[:, 1] += (ridge - ridge.mean()) * 1.1 * (y < .3)
    # nothing may run out past the platform as a thin shelf: far-flung points near the top are drawn back in
    far = np.maximum(np.abs(p[:, 0]) / (lx * .5 + .5), np.abs(p[:, 2]) / (lz * .5 + .5)); most = 1.07 + .05 * nz(p, .25, off, 3)
    back = np.where(far > most, (most + (far - most) * .12) / np.maximum(far, 1e-6), 1.0); near_top = np.clip(1 + (p[:, 1] + 1.3) / 7, 0, 1)
    p[:, [0, 2]] *= (1 + (back - 1) * near_top)[:, None]
    # plane the top, leaving rough shoulders outside the platform
    inside = np.maximum(np.abs(p[:, 0]) / (lx * .5 + .5), np.abs(p[:, 2]) / (lz * .5 + .5))
    lim = np.where(inside < 1.0, -1.3, -1.3 + np.clip(inside - 1.0, 0, .12) * 7 + nz(p, .3, off, 3) * .5)
    p[:, 1] = np.minimum(p[:, 1], lim)
    return p, F


def building(g, c, size, cls=WINWALL, tiers=1, shrink=.8, cap=True, band=2.0):
    """Block with window walls, corner piers, floor bands and a cluttered roof. c is the middle of its foot."""
    x, y, z = c; lx, ly, lz = size; r = g.rng
    hs = {1: [1.0], 2: [.62, .38], 3: [.46, .32, .22]}[tiers]
    for i, f in enumerate(hs):
        h = ly * f
        p = rect(v(x, y, z), X, -Z, lx, lz)
        for a in range(4):
            b = (a + 1) % 4; q = np.array([p[a], p[b], p[b] + Y * h, p[a] + Y * h])
            n = newell(q); L = np.linalg.norm(q[1] - q[0])
            if P.LOW:  # fewer pieces, but still a building: lit storeys between piers and floors
                g.poly(q, cls, 0, uv=np.array([(0, 0), (L, 0), (L, h), (0, h)]) + v(int(r.random() * 4), .25 * int(r.random() * 16)))
                for k in range(3): g.slab(rect(lerp(q[0], q[1], k / 2) + Y * h / 2, unit(q[1] - q[0]), Y, .38 if k != 1 else .22, h), .12, 0, PAINT)
                for k in range(1, int(h / band / 1.5) + 1): g.slab(rect(lerp(q[0], q[1], .5) + Y * k * band * 1.5, unit(q[1] - q[0]), Y, L, .28), .09, 0, PAINT2 if k % 2 else PAINT)
                continue
            g.poly(q, cls, 0, uv=np.array([(0, 0), (L, 0), (L, h), (0, h)]) + v(int(r.random() * 4), .25 * int(r.random() * 16)))
            # piers and armoured spandrels standing proud of the glass wall
            m = max(1, round(L / 2.2))
            for k in range(m + 1):
                o = lerp(q[0], q[1], k / m); w = .34 if k in (0, m) else .16
                g.slab(rect(o + Y * h / 2 + n * -.02, unit(q[1] - q[0]), Y, w, h), .12 if k in (0, m) else .07, .02, PAINT)
            for k in range(1, int(h / band) + 1):
                if k * band > h - .3: break
                g.slab(rect(lerp(q[0], q[1], .5) + Y * k * band, unit(q[1] - q[0]), Y, L, .22), .09, .02, PAINT if r.random() < .75 else PAINT2)
            if L > 2.5 and r.random() < .7:
                u = r.uniform(.25, .75); o = lerp(q[0], q[1], u); hh = h * r.uniform(.3, .8)
                g.slab(rect(o + Y * hh / 2, unit(q[1] - q[0]), Y, r.uniform(.6, 1.1), hh), r.uniform(.15, .4), .04, PAINT2)
        t = g.slab(rect(v(x, y + h - .02, z), X, -Z, lx + .24, lz + .24, .15), .26, .05, PAINT)
        y += h + .2
        if P.LOW: g.block((x - lx * .15, y + .3, z), (lx * .4, .6, lz * .45), PAINT2, 0); g.block((x + lx * .28, y + .2, z - lz * .2), (lx * .2, .4, lz * .2), GUNMETAL, 0)
        if not P.LOW: greeble(g, rect(v(x, y + .04, z), X, -Z, lx * .85, lz * .85), .5, .9 if lx * lz > 8 else 2, cls=(PAINT2, GUNMETAL, PAINT))
        lx *= shrink; lz *= shrink
        if i < len(hs) - 1: x += r.uniform(-.1, .1) * lx
    return y


def deck_platform(g, x0, x1, z0, z1, th=1.6):
    """Armoured slab with worked edges, tracks, hatches and lamps."""
    c = v((x0 + x1) / 2, 0, (z0 + z1) / 2); lx, lz = x1 - x0, z1 - z0
    p = rect(c - Y * th, X, -Z, lx, lz, 1.6); g.poly(p[::-1], STRUCT)
    g.slab(p, th - .12, .05, STRUCT); k = len(p)
    for i in range(k):
        a, b = p[i], p[(i + 1) % k]; q = np.array([a, b, b + Y * th * .9, a + Y * th * .9])
        plating(g, q, rows=[0, .30, .62, 1], lens=(1.6, 4.2), th=(.08, .3), p_open=.10, p_win=.22, p_vent=.12, p_lamp=.05)
    t = rect(c - Y * .13, X, -Z, lx - .3, lz - .3)
    plating(g, t, row_h=2.1, lens=(2.0, 5.0), th=(.07, .12), p_win=0, p_open=.03, p_split=.2, p_recess=.05, p_box=.03, cls=PAINT2, alt=GUNMETAL, p_alt=.18, ch=.02)
    if P.LOW:
        bare = dict(p_open=0, p_split=0, p_recess=0, p_slot=0, p_vent=0, p_hatch=0, p_win=0, p_box=0, p_lamp=0, ch=0)
        P.LOW = False
        for i in range(k):
            a, b = p[i], p[(i + 1) % k]; plating(g, np.array([a, b, b + Y * th * .9, a + Y * th * .9]), rows=[0, .5, 1], lens=(2.2, 4.2), th=(.10, .34), **bare)
        plating(g, t, row_h=3.6, lens=(3.0, 6.5), th=(.07, .16), cls=PAINT2, alt=GUNMETAL, p_alt=.26, **{**bare, 'p_hatch': .2})
        P.LOW = True
        for i in range(int(lx / 4.8)):
            for z in (z0 + .5, z1 - .5): g.block((x0 + 2.4 + i * 4.8, .12, z), (.6, .24, .3), LAMP, 0)
    # painted ground: an edge line all round and hazard bars at the open end
    for z in (z0 + 1.1, z1 - 1.1): g.block((c[0], .0, z), (lx - 3.4, .1, .16), YELLOW, 0)
    for i in range(int(lz / 1.6)): g.block((x1 - 1.0, .0, z0 + 1.6 + i * 1.6), (1.0, .1, .5), YELLOW if i % 2 else PAINT, 0)
    if not P.LOW:
        for i in range(int(lx / 2.4)):
            for z in (z0 + .5, z1 - .5): g.block((x0 + 1.8 + i * 2.4, .08, z), (.35, .14, .12), LAMP, .01)
        rail_line(g, [v(x0 + 1.8, 0, z1 - .15), v(x1 - 1.8, 0, z1 - .15)], .5); rail_line(g, [v(x0 + 1.8, 0, z0 + .15), v(x1 - 1.8, 0, z0 + .15)], .5)
    # legs and roots into the rock
    for i in range(int(lx / 6)):
        x = x0 + 3 + i * (lx - 6) / max(1, int(lx / 6) - 1)
        for z in (z0 + 1.2, z1 - 1.2): g.beam((x, -th, z), (x * .94, -th - 2.6, z * .72), .8, 1.0, PAINT2, ch=.1)


def storage(g, pts, r=1.5, h=4.2, cls=STEEL):
    n = 14 if P.LOW else 28
    for x, z in pts:
        g.lathe((x, .0, z), Y, [(0, r * 1.08), (.25, r * 1.08), (.3, r), (h * .32, r), (h * .32, r * 1.04), (h * .36, r * 1.04), (h * .36, r), (h * .68, r), (h * .68, r * 1.04), (h * .72, r * 1.04), (h * .72, r), (h * .95, r), (h, r * .9), (h * 1.03, r * .3), (h * 1.03, 0)], n,
                [GUNMETAL, GUNMETAL, cls, ACCENT, ACCENT, ACCENT, cls, GUNMETAL, GUNMETAL, GUNMETAL, cls, PAINT2, PAINT2, PAINT2], edge=[0, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0, 1, 0, 0])
        if P.LOW: continue
        g.beam((x + r * 1.05, 0, z), (x + r * 1.05, h * 1.05, z), .08, .3, STEEL)
        for i in range(int(h / .4)): g.beam((x + r * 1.1, .2 + i * .4, z - .14), (x + r * 1.1, .2 + i * .4, z + .14), .04, cls=STEEL, caps=False)
        g.torus((x, h * 1.02, z), Y, r * .8, .03, 20, 4, STEEL)
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]): g.pipe([v(x0, h * .9, z0), v(x0, h * 1.2, z0), v(x1, h * 1.2, z1), v(x1, h * .9, z1)], .13, 6, COPPER); g.pipe([v(x0, .35, z0), v(x1, .35, z1)], .16, 6, STEEL)


def main_tower(g, c, h=17, w=5.0):
    """The keep: the thing you must hold to take the base."""
    x, _, z = c; y = building(g, (x, 0, z), (w * 1.35, h * .5, w * 1.2), tiers=1)
    y = building(g, (x, y, z), (w, h * .42, w * .95), tiers=2, shrink=.86) if False else y
    y = building(g, (x - w * .05, y, z), (w * .95, h * .40, w * .88))
    # control ring, overhanging
    n = 8; R = w * .66
    g.lathe((x, y - .1, z), Y, [(0, R * .7), (.5, R * .98), (.62, R), (1.0, R)], n, [PAINT2, PAINT, PAINT], edge=[0, 1, 0], phase=math.pi / 8, flat=True)
    g.lathe((x, y + .9, z), Y, [(0, R * .98), (.75, R * .94)], n * 4, GLASS, phase=math.pi / 8, flat=True)
    for i in range(16):
        t = 2 * math.pi * i / 16; d = v(math.cos(t), 0, math.sin(t)); g.beam(v(x, y + .9, z) + d * R * .985, v(x, y + 1.65, z) + d * R * .955, .10, .12, PAINT, up=d)
    g.lathe((x, y + 1.6, z), Y, [(0, R * .8), (.02, R * 1.08), (.4, R * 1.08), (.6, R * .9), (.6, 0)], n, [PAINT, PAINT, PAINT, PAINT2], edge=[0, 0, 1, 0], phase=math.pi / 8, flat=True)
    y += 2.2
    g.lathe((x, y, z), Y, [(0, R * .5), (.6, R * .45), (.8, R * .3), (.8, 0)], 12, [PAINT2, PAINT, PAINT2], edge=[0, 1, 0])
    mast(g, (x, y + .7, z), h * .36, .14, arms=((.4, 2.4), (.58, 1.6), (.75, .9)), dish=.7)
    if not P.LOW:
        whip(g, (x + 1.2, y, z + 1.2), Y, 2.6, .03); whip(g, (x - 1.3, y, z - 1.0), Y, 3.2, .03)
        t = Geo(3); 
        g.lathe((x + 1.4, y + .5, z - 1.2), unit(v(1, .5, -.6)), [(0, .1), (.1, .3), (.35, .8), (.3, .8), (.1, .1)], 18, [PAINT2, PAINT, STEEL, STEEL], crease=60); g.cyl((x + 1.4, y, z - 1.2), (x + 1.4, y + .6, z - 1.2), .12, 8, GUNMETAL)
    return y


def gantry(g, x0, x1, z, half=8.5, h=13.0, bays=3):
    """Truss dock: legs either side of the slip, rails overhead."""
    d = not P.LOW
    for sd in (1, -1):
        zz = z + sd * half
        g.truss((x0, h, zz), (x1, h, zz), 1.3, max(4, int((x1 - x0) / 1.7)), .12, STEEL, detail=d)
        for i in range(bays):
            x = lerp(x0 + 1.5, x1 - 1.5, i / (bays - 1))
            g.truss((x, 0, zz), (x, h - .6, zz), 1.2, 6, .12, STEEL, up=X, detail=d)
            g.block((x, .3, zz), (2.0, .6, 2.0), PAINT2, .06, .2)
            if d: g.block((x, h - 1.0, zz - sd * .8), (.9, .18, .5), LIGHT, .02)
        g.truss((x0 + .5, 1.6, zz), (x1 + 3.5, 1.6, zz), .9, max(4, int((x1 - x0) / 2)), .09, STEEL, detail=d)
    for i in range(bays):
        x = lerp(x0 + 1.5, x1 - 1.5, i / (bays - 1)); g.truss((x, h + .1, z - half), (x, h + .1, z + half), 1.2, 9, .11, STEEL, detail=d)
    # the slip itself: a dark well with a painted centre line and lamps down both sides
    g.block(((x0 + x1) / 2, .02, z), (x1 - x0 - 1.0, .1, half * 1.25), GUNMETAL, 0); g.block(((x0 + x1) / 2, .08, z), (x1 - x0 - 1.6, .06, .18), PAINT, 0)
    for sd in (1, -1):
        g.block(((x0 + x1) / 2, .08, z + sd * half * .6), (x1 - x0 - 1.6, .08, .22), ACCENT, 0)
        for i in range(6): g.block((lerp(x0 + 1.2, x1 - 1.2, i / 5), .14, z + sd * half * .7), (.5, .16, .3), LAMP, 0)
    if d:  # keel blocks
        for i in range(5):
            x = lerp(x0 + 1.5, x1 - 1.5, i / 4); g.block((x, .5, z), (.9, 1.0, 2.4), PAINT2, .06, .15, taper=.1); g.block((x, 1.05, z), (.7, .12, 1.8), RUBBER, .02)


def crane(z=0, half=8.5):
    g = Geo(77); g.beam((0, 0, -half), (0, 0, half), .7, .5, YELLOW, ch=.05)
    g.block((0, -.25, 0), (1.8, .9, 1.6), PAINT, .06, .2); g.block((0, .5, 0), (1.2, .7, 1.1), PAINT2, .05, .15); windows(g, rect(v(.91, -.2, 0), -Z, Y, 1.4, .5), 9, cls=WINDOW) if not P.LOW else None
    for z_ in (-.4, .4): g.cyl((0, -.6, z_), (0, -3.2, z_), .035, 5, GUNMETAL)
    g.block((0, -3.3, 0), (.5, .35, 1.1), YELLOW, .04, .1); g.cyl((0, -3.4, 0), (0, -3.8, 0), .1, 8, GUNMETAL)
    return g


def stack(g, x, z, h, r):
    """Foundry chimney with a throat of fire."""
    n = 12 if P.LOW else 24
    g.lathe((x, 0, z), Y, [(0, r * 1.5), (.8, r * 1.4), (1.0, r * 1.1), (h * .5, r), (h * .5, r * 1.08), (h * .56, r * 1.08), (h * .56, r * .96), (h * .92, r * .88), (h * .93, r * 1.05), (h, r * 1.05), (h, r * .8), (h * .9, r * .75), (h * .88, 0)], n,
            [PAINT2, PAINT, PAINT, PAINT2, ACCENT, PAINT2, PAINT, GUNMETAL, GUNMETAL, STEEL, SOOT, HOT], edge=[0, 1, 0, 0, 0, 1, 0, 0, 1, 0, 1, 0])
    for i in range(0 if P.LOW else 5): g.torus((x, 1.6 + i * h * .16, z), Y, r * 1.06, .06, n, 5, GUNMETAL)


def crucible(g, x, z, r=2.6):
    n = 14 if P.LOW else 28
    g.lathe((x, 1.6, z), Y, [(0, r * .5), (.4, r * .8), (1.4, r), (2.6, r), (2.8, r * 1.08), (3.1, r * 1.08), (3.1, r * .9), (2.5, r * .88), (2.4, 0)], n, [GUNMETAL, PAINT2, PAINT, GUNMETAL, PAINT, STEEL, SOOT, HOT], edge=[0, 0, 0, 0, 1, 0, 1, 0])
    for sd in (1, -1):
        g.block((x, 1.6, z + sd * (r + .7)), (1.8, 3.2, .9), PAINT2, .08, .25); g.cyl((x, 3.1, z + sd * (r - .1)), (x, 3.1, z + sd * (r + 1.4)), .45, 14, STEEL, ch=.05)
    for i in range(8):
        t = 2 * math.pi * i / 8; d = v(math.cos(t), 0, math.sin(t)); g.beam(v(x, 2.2, z) + d * r * .95, v(x, 4.4, z) + d * r * 1.03, .3, .16, PAINT2, up=d, ch=.03)
    g.block((x + r + 1.6, 1.0, z), (2.4, .4, 1.0), GUNMETAL, .04); g.poly(rect(v(x + r + 1.6, 1.21, z), X, -Z, 2.3, .5), HOT); g.poly(rect(v(x + r + 3.2, .16, z), X, -Z, 3.0, .6), HOT); g.block((x + r + 3.2, .08, z), (3.3, .14, 1.0), GUNMETAL, .02)


def radiator(g, x, z, n=5, h=8, w=4.5):
    for i in range(n):
        xx = x + i * .9; q = rect(v(xx, h / 2 + .6, z), Z, Y, w, h, .3)
        if newell(q)[0] < 0: q = q[::-1]
        g.poly(q[::-1], GUNMETAL); g.slab(q, .16, .03, GUNMETAL)
        for k in range(0 if P.LOW else 4): g.beam((xx + .2, 1.2 + k * h * .22, z - w * .46), (xx + .2, 1.2 + k * h * .22, z + w * .46), .06, cls=COPPER)
    g.beam((x - .5, .8, z - w * .3), (x + n * .9 - .2, .8, z - w * .3), .4, .4, PAINT2); g.beam((x - .5, .8, z + w * .3), (x + n * .9 - .2, .8, z + w * .3), .4, .4, PAINT2)


def gun_node(i, pos, kind, scale=1.5, yaw=0):
    n = PT.ALL[kind]()
    bake(n); b = Geo(88); r = MOUNT_R[kind[-1].upper()] * 1.0
    b.lathe((0, -.9, 0), Y, [(0, r * 1.25), (.55, r * 1.2), (.85, r * 1.04), (.9, r * 1.0), (.9, 0)], 12, [PAINT2, PAINT, PAINT, PAINT2], edge=[0, 1, 0, 0]); b.bake_ao(8, .6)
    n.name = f"gun_{i}"; return Node(f"turret_{i}", b, pos=(pos[0], .9 * scale, pos[1]), scale=scale, kids=[n], rot=rot(Y, yaw) if yaw else None)


def bake(n):
    if n.geo: n.geo.bake_ao(8, .7)
    for k in n.kids: bake(k)


def freight(g, x, z, nx, nz, seed=4):
    r = Geo(seed).rng; pal = [BLUE, PAINT2, ORANGE, PAINT, GUNMETAL, BLUE]
    for i in range(nx):
        for j in range(nz):
            for k in range(r.choice((1, 1, 2, 3))): container(g, (x + i * 2.7, .75 + k * 1.42, z + j * 1.6), (2.5, 1.38, 1.4), r.choice(pal), P.LOW)


def base(name, low):
    P.LOW = low; r = np.random.default_rng(5)
    spec = dict(depot=((-13, 13, -8, 8), 14, 31), slip=((-20, 21, -11, 11), 20, 32), yard=((-29, 30, -13, 13), 24, 33), foundry=((-27, 25, -13, 13), 25, 34))[name]
    (x0, x1, z0, z1), dep, seed = spec
    V, F = island(seed, x1 - x0, z1 - z0, dep, 4 if low else 5); V[:, 0] += (x0 + x1) / 2
    rk = Geo(1); smooth_mesh(rk, V, F, cavity(V, F))
    pl = Geo(seed); deck_platform(pl, x0, x1, z0, z1); tw = Geo(seed + 1); tk = Geo(seed + 2); nodes = []; ga = Geo(seed + 3); extra = []
    if name == "depot":
        cap = main_tower(tw, (0, 0, -2.5), 11, 3.6); building(tw, (4.6, 0, -4.2), (3.6, 4.2, 3.4)); building(tw, (-4.4, 0, -4.6), (3.0, 3.0, 3.0))
        storage(tk, [(-10, -4.6), (-10, -.8), (-10, 3.0)], 1.5, 4.4); storage(tk, [(-6.4, 4.6), (-3.0, 4.6)], 1.3, 3.2)
        freight(pl, 3.2, 2.6, 3, 3); radiator(pl, 8.6, -4.4, 3, 6, 3.6)
        guns = [((10.6, 6.0), "gun_m", 1.5, 0), ((-10.8, 6.4), "pd_m", 1.5, 0), ((10.8, -6.6), "pd_m", 1.4, 0)]; dock = (0, 9, 0); crane_n = None
    else:
        dk = {"slip": (4.5, 21, 0), "yard": (6, 30, 0), "foundry": (7, 25, 0)}[name]
        half = 7.6; h = 13.6
        gantry(ga, dk[0], dk[1], 1.5, half, h, 3 if name != "yard" else 4)
        dock = ((dk[0] + dk[1]) / 2 + .8, 6.6, 1.5); crane_n = (dock[0] - 3.4, h + 1.0, 1.5, half)
        tx = {"slip": -3.0, "yard": -5.5, "foundry": -5.0}[name]; th = {"slip": 15, "yard": 19, "foundry": 17}[name]
        cap = main_tower(tw, (tx, 0, -2.0), th, {"slip": 4.6, "yard": 5.4, "foundry": 5.0}[name])
        building(tw, (tx + 5.2, 0, -5.8), (4.0, th * .52, 4.2), tiers=2); building(tw, (tx - 5.4, 0, -5.4), (4.4, th * .36, 4.6)); building(tw, (tx + 1.2, 0, 4.6), (3.4, th * .24, 3.4)); building(tw, (tx - 3.4, 0, 3.2), (2.8, th * .34, 2.8))
        if name == "slip":
            storage(tk, [(-16.4, -3.4), (-16.4, .4), (-16.4, 4.2)], 1.6, 4.8); freight(pl, -12.6, 5.4, 3, 2); radiator(pl, -17.4, -8.2, 5, 7, 4)
            guns = [((-18, 8.6), "gun_m", 1.6, 0), ((2.2, 9.2), "gun_m", 1.6, 0), ((-9.6, 9.4), "pd_m", 1.5, 0), ((2.0, -9.4), "pd_m", 1.5, 0)]
        if name == "yard":
            storage(tk, [(-25, -8), (-25, -3.8), (-25, .4), (-25, 4.6)], 1.8, 5.6); storage(tk, [(-20.6, -8.6), (-17.0, -8.6)], 1.5, 4.0); freight(pl, -21.4, 2.6, 4, 4); building(tw, (-13.6, 0, -8.0), (4.4, 7.0, 4.4), tiers=2); building(tw, (-12.6, 0, 8.6), (6.0, 3.0, 3.6))
            radiator(pl, -21.0, -4.4, 5, 8, 4)
            guns = [((-26, 10), "gun_l", 1.5, 0), ((3.6, 10.8), "gun_l", 1.5, 0), ((-7, 11), "gun_m", 1.6, 0), ((3.4, -11), "pd_m", 1.6, 0), ((-27, -11.4), "pd_m", 1.6, 0), ((-15.5, 11.6), "pd_m", 1.6, 0)]
        if name == "foundry":
            st = Geo(9)
            for x, z, hh in ((-14.5, -8.6, 13), (-11.0, -9.6, 11), (-18.0, -9.2, 15)): stack(st, x, z, hh, 1.25)
            crucible(st, -14.0, -1.6); crucible(st, -14.0, 6.2, 2.2); building(st, (-19.4, 0, -2.4), (3.6, 6.0, 6.6), tiers=2)
            if not low:
                for z in (-1.6, 6.2): st.truss((-19, 7.6, z), (-8.4, 7.6, z), .8, 8, .08, STEEL)
                for x in (-18.6, -9.0): st.truss((x, 0, -4.8), (x, 8, -4.8), .8, 5, .08, STEEL, up=X); st.truss((x, 0, 9.0), (x, 8, 9.0), .8, 5, .08, STEEL, up=X); st.truss((x, 8.0, -4.8), (x, 8.0, 9.0), .8, 8, .08, STEEL)
            extra.append(("stacks", st)); storage(tk, [(-23.6, 1.6), (-23.6, 5.4), (-23.6, 9.2)], 1.6, 5.0); freight(pl, -21.6, -9.6, 1, 2)
            guns = [((-24, -10.4), "gun_l", 1.5, 0), ((4.4, 10.8), "gun_l", 1.5, 0), ((-9.4, 11.2), "gun_m", 1.6, 0), ((4.4, -10.8), "gun_m", 1.6, 0), ((-1.0, 11.2), "pd_m", 1.6, 0), ((-4, -11.4), "pd_m", 1.6, 0)]
    for gg in [pl, tw, tk, ga] + [e[1] for e in extra]:
        if gg.f: gg.bake_ao(8 if not low else 6, 3.0)
    kids = [Node("rock", rk, mat="rock"), Node("platform", pl), Node("tower", tw), Node("tanks", tk)] + [Node(n, q) for n, q in extra]
    if ga.f: kids.append(Node("gantry", ga))
    if crane_n:
        c = crane(half=crane_n[3]); c.bake_ao(8, .6); kids.append(Node("crane", c, pos=crane_n[:3]))
    if not low: kids += [gun_node(i + 1, p, k, s, a) for i, (p, k, s, a) in enumerate(guns)]
    else:
        gg = Geo(1)
        for p, k, s, a in guns: gg.block((p[0], 1.2, p[1]), (2.2 * s / 1.5, 1.4, 2.0), PAINT, .1, .4, taper=.2); gg.beam((p[0], 1.6, p[1]), (p[0] + 3, 1.6, p[1]), .3, .3, STEEL)
        kids.append(Node("guns", gg))
    tx = {"depot": 0, "slip": -3.0, "yard": -5.5, "foundry": -5.0}[name]
    kids += [Node("dock", pos=dock), Node("capture", pos=(tx, cap, -2.0))]
    save(f"bases/{name}" + ("_low" if low else ""), Node("base", kids=kids))


ALL = ["depot", "slip", "yard", "foundry"]
if __name__ == "__main__":
    for k in sys.argv[1:] or ALL: base(k, False); base(k, True)
