"""Asteroids, ice, wreckage and debris. Run: /opt/art/bin/python rocks.py [name ...]"""
import sys
import bpy
from mathutils import Vector, noise
from lib.geo import *
import lib.plates as P
from lib.plates import *
from lib.glb import Node, save


def ico(n):
    import bmesh
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=n, radius=1.0)
    bm.verts.ensure_lookup_table()
    V = np.array([v_.co[:] for v_ in bm.verts]); F = np.array([[v_.index for v_ in f.verts] for f in bm.faces]); bm.free()
    return V, F


def nz(p, scale, off, octs=4, h=.9):
    return np.array([noise.fractal(Vector(q * scale + off), h, 2.0, octs) for q in p])


def smooth_mesh(g, V, F, ao=None, cls=ROCK, sharp=None):
    """Add an indexed mesh with smooth normals, splitting edges sharper than `sharp` degrees."""
    P0 = V[F]; fn = np.cross(P0[:, 1] - P0[:, 0], P0[:, 2] - P0[:, 0]); a = np.linalg.norm(fn, axis=1, keepdims=True)
    N = np.zeros_like(V)
    for k in range(3): np.add.at(N, F[:, k], fn)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9); fu = fn / np.maximum(a, 1e-12)
    adj = None
    if sharp:
        adj = [[] for _ in V]
        for i, f in enumerate(F):
            for q in f: adj[q].append(i)
        cs = math.cos(math.radians(sharp))
    A = np.ones(len(V)) if ao is None else ao
    for i, f in enumerate(F):
        if sharp:
            nr = []
            for q in f:
                w = [j for j in adj[q] if fu[j] @ fu[i] > cs]; nr.append(unit(fn[w].sum(0)))
            nr = np.array(nr)
        else: nr = N[f]
        g.f.append((V[f], nr, V[f][:, [0, 2]], cls, .5, .5, A[f]))


def cavity(V, F, k=3, gain=1.2):
    """Vertex light from how far each point sits below its neighbourhood."""
    from scipy.sparse import coo_matrix
    n = len(V); e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]); e = np.concatenate([e, e[:, ::-1]])
    M = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)).tocsr(); M.data[:] = 1; d = np.asarray(M.sum(1)).ravel()
    S = V.copy()
    out = np.zeros(n)
    N = V / np.linalg.norm(V, axis=1, keepdims=True)
    for i in range(k * 3):
        S = (M @ S) / d[:, None]
        if i % 3 == 2: out += ((V - S) * N).sum(1)
    out /= np.std(out) + 1e-9
    return np.clip(.72 + out * .13 * gain, .15, 1)


def boulder(seed, sub=4, axes=(1, .8, .75), cuts=9, rough=.22, craters=7, r0=1.0):
    r = np.random.default_rng(seed); V, F = ico(sub)
    off = Vector(r.uniform(-50, 50, 3))
    d = 1 + .34 * nz(V, .9, off, 3) + .10 * nz(V, 2.6, off, 4)
    p = V * d[:, None] * np.array(axes)
    for _ in range(cuts):  # broken faces
        n = unit(r.normal(size=3)); h = np.percentile(p @ n, r.uniform(84, 96))
        over = np.maximum(p @ n - h, 0); p -= (over * .88)[:, None] * n
    for _ in range(craters):
        c = p[r.integers(len(p))]; R = r.uniform(.12, .42); q = np.linalg.norm(p - c, axis=1) / R; n = unit(c)
        prof = np.where(q < 1, (q ** 2 - 1) * .34, 0) + .10 * np.exp(-((q - 1.08) / .22) ** 2)
        p += (prof * R)[:, None] * n
    N = p / np.linalg.norm(p, axis=1, keepdims=True)
    ridge = np.array([noise.ridged_multi_fractal(Vector(q * 1.9 + off), 1.0, 2.1, 5, 1.0, 2.0) for q in p])
    p += N * ((ridge - ridge.mean()) * rough * .22 + nz(p, 6, off, 3) * .018)[:, None]
    return p * r0, F


def asteroid(i):
    shapes = [((1.25, .85, .9), 10, .2), ((1, .95, .9), 6, .25), ((1.5, .7, .75), 9, .2), ((.95, 1.15, .8), 14, .14), ((1.1, .9, 1.1), 7, .3), ((1.7, .8, .9), 8, .22), ((1, .6, 1.05), 12, .18), ((1.15, 1, .8), 16, .12)]
    a, c, q = shapes[i - 1]
    V, F = boulder(100 + i * 7, 5, a, c, q, 4 + i % 4 * 2)
    g = Geo(i); smooth_mesh(g, V, F, cavity(V, F)); save(f"rocks/asteroid_{i}", Node("rock", g, mat="rock"))
    # the far one takes its light from the near one, so it keeps craters and cracks it has no triangles for
    from scipy.spatial import cKDTree
    hi, cav = V, cavity(V, F, 4, 1.5); V, F = boulder(100 + i * 7, 4, a, c, q, 4 + i % 4 * 2)
    near = cKDTree(hi).query(V, k=4)[1]; g = Geo(i); smooth_mesh(g, V, F, cav[near].mean(1)); save(f"rocks/asteroid_{i}_low", Node("rock", g, mat="rock"))


def ice(i):
    r = np.random.default_rng(300 + i); V, F = ico(4)
    ax = np.array([(1.5, .55, .7), (.8, 1.2, .7), (1.2, .9, .8), (1.8, .45, .5)][i - 1])
    p = V * ax; off = Vector(r.uniform(-50, 50, 3))
    p *= (1 + .18 * nz(V, 1.0, off, 2))[:, None]
    for _ in range(26):
        n = unit(r.normal(size=3) / ax); h = np.percentile(p @ n, r.uniform(82, 97)); p -= np.maximum(p @ n - h, 0)[:, None] * n * .985
    p += (p / np.linalg.norm(p, axis=1, keepdims=True)) * (nz(p, 3.5, off, 3) * .016)[:, None]
    g = Geo(i); smooth_mesh(g, p, F, cavity(p, F, 3, .8), ICE, sharp=24); save(f"rocks/ice_{i}", Node("ice", g, mat="ice"))


def debris(i):
    """A torn piece of ship's side: staggered plates on a skin, ragged where it ripped, frames bent out behind, the lot curled by the blast."""
    g = Geo(400 + i); r = g.rng; L = [1.5, .9, 1.15, .7, 1.3, .6, 1.0, .8][i - 1]
    W = L * r.uniform(.55, .8); nx, nz = (6, 5) if L > .95 else (5, 4); cx, cz = L / nx, W / nz; th = .045
    acc = r.randrange(nz); R0 = W * r.uniform(.7, 1.3); cx0, cz0 = r.choice((-1, 1)), r.choice((-1, 1)); curl = r.uniform(.25, .5) * L
    # how far the piece reaches in each direction: one straight side where a seam let go, the rest ragged
    reach = [r.uniform(.62, 1.05) for _ in range(9)]
    def edge(a):
        t = (a / (2 * math.pi) % 1) * 9; k = min(int(t), 8); f = t - k; return reach[k] * (1 - f) + reach[(k + 1) % 9] * f
    def inside(x, z, k=1.0):
        q = max(abs(x) / (L / 2), abs(z) / (W / 2)) if z < 0 else math.hypot(x / (L / 2), z / (W / 2))
        return q < k * (1.0 if z < 0 and abs(x) < L * .35 else edge(math.atan2(z, x)))
    def tear(x, z):  # pull a corner that hangs outside back to the ragged line, with a jag
        q = 1.0
        while not inside(x * q, z * q) and q > .3: q -= .04
        return (x, z) if q == 1.0 else (x * q * r.uniform(.86, 1.06), z * q * r.uniform(.86, 1.06))
    for b in range(nz):
        z0, z1 = -W / 2 + b * cz, -W / 2 + (b + 1) * cz; off = (b % 2) * cx * .5
        for a in range(-1, nx + 1):
            x0, x1 = -L / 2 + a * cx + off, -L / 2 + (a + 1) * cx + off
            if not inside((x0 + x1) / 2, (z0 + z1) / 2, 1.05): continue
            ring = [(x0, z1), ((x0 + x1) / 2, z1), (x1, z1), (x1, z0), ((x0 + x1) / 2, z0), (x0, z0)]
            q = np.array([v(*(lambda t: (t[0], 0, t[1]))(tear(*c))) for c in ring])
            if np.linalg.norm(np.cross(q[2] - q[0], q[4] - q[0])) < cx * cz * .35: continue
            g.poly(q, GUNMETAL); g.poly(q[::-1] - Y * .012, STRUCT)           # skin, both faces
            for m in range(6): g.poly([q[m] - Y * .012, q[(m + 1) % 6] - Y * .012, q[(m + 1) % 6], q[m]], STEEL, .6)
            if r.random() < .16: continue                                        # plate gone, skin bare
            c = q.mean(0); h = th * r.uniform(.7, 1.25)
            top = g.slab(c + (q - c) * .955, h, .009, ACCENT if b == acc and i % 2 else (PAINT, PAINT, PAINT2)[r.randrange(3)], side=STEEL)
            e = r.random()
            if e < .22 and all(inside(*x) for x in ring): vent(g, rect(c + Y * h, X, -Z, cx * .7, cz * .6), cx * .5, cz * .4)
    n = 7
    for k in range(nx // 2 + 1):  # frames behind, some longer than the skin they held
        x = -L * .36 + k * L * .72 / max(nx // 2, 1); zs = [z for z in np.linspace(-W / 2, W / 2, 25) if inside(x, z)]
        if len(zs) < 4: continue
        a, b = zs[0], zs[-1] + r.uniform(-.05, .22) * W; dx = r.uniform(-.12, .12) * L
        P = [v(x + dx * max(t - .75, 0) * 3, -.055 - max(t - .8, 0) * r.uniform(.2, .8) * L * .5, a + (b - a) * t) for t in np.linspace(0, 1, n)]
        for u, w in zip(P, P[1:]): g.beam(u, w, .026, .085, STRUCT, up=X); g.beam(u - Y * .04, w - Y * .04, .055, .012, STEEL, up=X)
    for z in (-W * .22, W * .16):
        P = [v(x, -.06, z) for x in np.linspace(-L * .33, L * .33, 6)]
        for u, w in zip(P, P[1:]): g.beam(u, w, .022, .05, GUNMETAL)
    for k in range(2 + i % 2):  # torn pipes
        z = r.uniform(-.3, .3) * W; g.pipe([v(-L * .38, -.09, z), v(0, -.09, z), v(L * .34, -.10, z), v(L * r.uniform(.46, .56), -.02 - r.uniform(0, .14), z + r.uniform(-.1, .1))], .012, 5, COPPER if k else BLUE)
    def bend(p):
        p = np.array(p, float); a = p[:, 2] / R0; y = p[:, 1].copy()
        p[:, 1] = (R0 + y) * np.cos(a) - R0; p[:, 2] = (R0 + y) * np.sin(a)
        d = np.maximum(p[:, 0] * cx0 / (L / 2) + p[:, 2] * cz0 / (W / 2) - .55, 0); p[:, 1] += curl * d ** 2; return p
    f2 = []
    for p, nrm, uv, c, e, rn, ao in g.f: f2.append((bend(p), None, uv, c, e, rn, ao))
    g.f = f2; g.bake_ao(12, .5); save(f"debris/plate_{i}", Node("plate", g))


HULKS = {1: ("destroyer_lark", 1, -.6, 11), 2: ("destroyer_lark", -1, -.2, 12), 3: ("cruiser_bastion", 1, -1.0, 13), 4: ("hauler_mule", -1, .3, 14)}


def hulk(i):
    """Half a warship: torn off along a ragged line, dark, burnt, with decks and ribs hanging out."""
    import hulls as H
    hid, side, x0, seed = HULKS[i]
    H.Ship.capture = []; getattr(H, hid)(False); s = H.Ship.capture[0]; H.Ship.capture = None
    r = np.random.default_rng(seed); g = Geo(seed); off = Vector(r.uniform(-9, 9, 3))
    hh = s.h; n = len(hh["decks"])
    # decks and bulkheads inside
    for d, k in enumerate(hh["decks"]):
        for j, w in enumerate(k["widths"]):
            x = j + k["offset"] - hh["length"] / 2 + .5
            if (x - x0) * side < -1.2 or (x - x0) * side > 7: continue
            y = d * 2 - n
            for q in range(w):
                z = q - w / 2 + .5
                if (x - x0) * side < .6 and r.random() < .4: continue
                s.g.block((x, y, z), (.98, .10, .98), FLOOR if r.random() < .8 else GUNMETAL, .01, side=GUNMETAL)
            if j % 3 == 0 and (x - x0) * side > .5:
                for sd in (1, -1): s.g.block((x + .5, y + 1, sd * w / 4), (.08, 1.9, w / 2 * .8), WALL, .01)
    dark = {WINDOW: STRUCT, LAMP: GUNMETAL, ENGINE: SOOT, NAVRED: GUNMETAL, LIGHT: GUNMETAL}
    for p, nrm, uv, c, e, rn, ao in s.g.f:
        q = p.mean(0); t = (q[0] - x0) * side
        lim = .9 * noise.noise(Vector(q * .55 + off)) + .8 * noise.noise(Vector(q * 1.6 + off))
        if t < lim or (rn < .10 and t < 5): continue
        c = dark.get(c, c)
        burn = t < 1.6 + 2.5 * noise.noise(Vector(q * .4 - off)) + 1.2
        if burn and c in (PAINT, PAINT2, ACCENT, STEEL): c = SOOT if rn < .45 else GUNMETAL
        if t < 1.3 and uv is None:  # plates near the tear are peeled back
            p = p + unit(v(0, q[1], q[2])) * (1.3 - t) * .25 * rn
        g.f.append((p, nrm, uv, c, e, rn, ao))
    for k in range(26):  # bent frames and pipes
        a = r.uniform(0, 2 * math.pi); b = s.bodies[0]; y = math.sin(a) * n * .85; z = np.sign(math.cos(a)) * max(.3, b.half(x0 + side * .8, y) - .3)
        o = v(x0 + side * 1.6, y * H.RISE, z); m = o - X * side * r.uniform(.8, 1.6) + r.normal(0, .15, 3); e = m - X * side * r.uniform(.3, 1.0) + r.normal(0, .35, 3)
        g.pipe([o, m, e], r.uniform(.03, .07), 5, r.choice([STEEL, GUNMETAL, COPPER]))
    for f in range(len(g.f)):
        p, nrm, uv, c, e, rn, ao = g.f[f]; g.f[f] = (p - X * (x0 + side * 4), nrm, uv, c, e, rn, ao)
    g.bake_ao(10, 1.5); save(f"debris/hulk_{i}", Node("hulk", g))


ALL = {**{f"asteroid_{i}": (lambda i=i: asteroid(i)) for i in range(1, 9)}, **{f"ice_{i}": (lambda i=i: ice(i)) for i in range(1, 5)},
       **{f"plate_{i}": (lambda i=i: debris(i)) for i in range(1, 9)}, **{f"hulk_{i}": (lambda i=i: hulk(i)) for i in range(1, 5)}}
if __name__ == "__main__":
    for k in sys.argv[1:] or ALL: ALL[k]()
