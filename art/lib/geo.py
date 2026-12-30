"""Small hard-surface mesh kit. Works in game axes: +x bow, +y up, +z starboard, 1 unit = 1 deck square.

A Geo is a bag of flat polygons. Every polygon carries a material class, an edge-wear flag, a random tone and
ambient light; these are written to the vertex colour and read by game/shaders/classes.gdshaderinc:
  R = (class + 0.5) / 32    G = edge wear    B = ambient occlusion    A = random tone per plate
UVs are in ship units (the shader divides by the size of the texture tile).
"""
import math, random
import bpy  # makes mathutils importable
import numpy as np

# material classes (keep in step with game/shaders/classes.gdshaderinc)
PAINT, PAINT2, ACCENT, STRUCT, STEEL, GUNMETAL, BELL, WINDOW, LAMP, ENGINE, GLASS, YELLOW, CYAN, MINT, SHIELD, HOT = range(16)
BRASS, CASING, BLUE, FLOOR, WALL, NAVRED, COPPER, WINWALL, ROCK, ORANGE, BONE, RUBBER, CONCRETE, ICE, SOOT, LIGHT = range(16, 32)

X, Y, Z = np.eye(3)


def v(*a):
    return np.array(a, float)


def unit(a):
    a = np.asarray(a, float)
    n = np.linalg.norm(a)
    return a / n if n > 1e-12 else a


def newell(p):
    q = np.roll(p, -1, 0)
    return unit(np.cross(p, q).sum(0))


def inset(p, d):
    """Move every edge of a planar polygon inwards by d (d may be one number or one per edge)."""
    n = newell(p)
    k = len(p)
    d = np.broadcast_to(np.asarray(d, float), (k,))
    e = [unit(p[(i + 1) % k] - p[i]) for i in range(k)]
    m = [np.cross(n, x) for x in e]  # inward normals
    out = np.empty_like(p)
    for i in range(k):
        a, b = m[i - 1], m[i]
        c = float(a @ b)
        da, db = d[i - 1], d[i]
        if c > 0.9999:
            out[i] = p[i] + b * max(da, db)
        else:
            s = max(1 - c * c, 1e-3)
            out[i] = p[i] + a * (da - c * db) / s + b * (db - c * da) / s
    return out


def frame(q):
    """Centre, u, v, n, width, height of a quad whose first edge runs along u."""
    n = newell(q)
    c = q.mean(0)
    u = unit((q[1] - q[0]) + (q[2] - q[3]))
    w = np.cross(n, u)
    du = min(abs((q[1] - q[0]) @ u), abs((q[2] - q[3]) @ u))
    dv = min(abs((q[3] - q[0]) @ w), abs((q[2] - q[1]) @ w))
    return c, u, w, n, du, dv


def rect(c, u, w, du, dv, cut=0.0):
    """Rectangle (corners cut off when cut > 0), counter-clockwise about u x w."""
    a, b = du / 2, dv / 2
    if cut <= 0:
        t = [(-a, -b), (a, -b), (a, b), (-a, b)]
    else:
        k = min(cut, a * .95, b * .95)
        t = [(-a + k, -b), (a - k, -b), (a, -b + k), (a, b - k), (a - k, b), (-a + k, b), (-a, b - k), (-a, -b + k)]
    return np.array([c + u * s + w * r for s, r in t])


def ngon(c, u, w, r, n, phase=0.5):
    return np.array([c + (u * math.cos(2 * math.pi * (i + phase) / n) + w * math.sin(2 * math.pi * (i + phase) / n)) * r for i in range(n)])


def rot(axis, deg):
    a = unit(axis)
    t = math.radians(deg)
    K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + math.sin(t) * K + (1 - math.cos(t)) * K @ K


class Geo:
    def __init__(s, seed=1):
        s.f = []  # (pts, nrm|None, uv|None, cls, edge, rnd, ao)
        s.rng = random.Random(seed)

    # ---- raw
    def poly(s, p, cls, edge=0.0, rnd=None, nrm=None, uv=None, ao=1.0):
        p = np.asarray(p, float)
        s.f.append((p, nrm, uv, cls, edge, s.rng.random() if rnd is None else rnd, ao))

    def add(s, o, R=None, t=(0, 0, 0), scale=1.0):
        R = np.eye(3) if R is None else np.asarray(R, float)
        t = np.asarray(t, float)
        flip = np.linalg.det(R) < 0
        for p, n, uv, c, e, r, ao in o.f:
            q = (p * scale) @ R.T + t
            m = None if n is None else n @ R.T
            u = uv
            if flip:
                q = q[::-1]
                m = None if m is None else m[::-1]
                u = None if u is None else u[::-1]
            s.f.append((q, m, u, c, e, r, ao))
        return s

    def mirror_z(s):
        """Add the mirror image across the keel."""
        c = Geo(); c.f = list(s.f)
        return s.add(c, np.diag([1, 1, -1.0]))

    # ---- solids
    def slab(s, p, h, ch=0.025, cls=PAINT, side=None, rnd=None, taper=0.0, recess=None, top=True, edge=1.0):
        """Raise a planar polygon by h with a worn chamfer. recess=(margin, depth, class) sinks the top. Returns the top (or floor) polygon."""
        rnd = s.rng.random() if rnd is None else rnd
        side = cls if side is None else side
        n = newell(p)
        k = len(p)
        ch = min(ch, h * .8)
        a = p
        b = (inset(p, taper) if taper else p) + n * (h - ch)
        c = inset(b, ch) + n * ch
        for i in range(k):
            j = (i + 1) % k
            s.poly([a[i], a[j], b[j], b[i]], side, 0, rnd)
            if ch > 0:
                s.poly([b[i], b[j], c[j], c[i]], cls, edge, rnd)
        if recess:
            return s.recess(c, *recess, cls=cls, rnd=rnd)
        if top:
            s.poly(c, cls, 0, rnd)
        return c

    def recess(s, p, margin, depth, floor, cls=PAINT, rnd=None):
        rnd = s.rng.random() if rnd is None else rnd
        n = newell(p)
        k = len(p)
        i0 = inset(p, margin)
        i1 = i0 - n * depth
        for i in range(k):
            j = (i + 1) % k
            s.poly([p[i], p[j], i0[j], i0[i]], cls, 0, rnd)
            s.poly([i0[i], i0[j], i1[j], i1[i]], STRUCT if floor == STRUCT else cls, 0, rnd, ao=.55)
        s.poly(i1, floor, 0, rnd, ao=.6)
        return i1

    def block(s, c, size, cls=PAINT, ch=0.025, cut=0.0, R=None, taper=0.0, bottom=True, rnd=None, recess=None, side=None):
        """Box standing on its base: c is the centre, size is x, y, z. Returns the top polygon."""
        R = np.eye(3) if R is None else R
        lx, ly, lz = size
        u, w, n = R @ X, R @ -Z, R @ Y
        p = rect(np.asarray(c, float) - n * ly / 2, u, w, lx, lz, cut)
        rnd = s.rng.random() if rnd is None else rnd
        t = s.slab(p, ly, ch, cls, taper=taper, rnd=rnd, recess=recess, side=side)
        if bottom:
            s.poly(p[::-1], cls, 0, rnd)
        return t

    def hexa(s, bot, top, cls=PAINT, ch=0.0, rnd=None, caps=(True, True)):
        """Solid between two matching polygons (both counter-clockwise seen from the top)."""
        bot, top = np.asarray(bot, float), np.asarray(top, float)
        k = len(bot)
        rnd = s.rng.random() if rnd is None else rnd
        t2 = top
        if ch:
            n = newell(top)
            t2 = inset(top, ch)
            top = top - n * ch
        for i in range(k):
            j = (i + 1) % k
            s.poly([bot[i], bot[j], top[j], top[i]], cls, 0, rnd)
            if ch:
                s.poly([top[i], top[j], t2[j], t2[i]], cls, 1, rnd)
        if caps[1]:
            s.poly(t2, cls, 0, rnd)
        if caps[0]:
            s.poly(bot[::-1], cls, 0, rnd)
        return t2

    def beam(s, a, b, w, h=None, cls=STEEL, up=Y, ch=0.0, rnd=None, caps=True):
        a, b = np.asarray(a, float), np.asarray(b, float)
        h = w if h is None else h
        d = unit(b - a)
        if abs(d @ up) > .98:
            up = X if abs(d @ X) < .9 else Z
        si = unit(np.cross(d, up)); u2 = np.cross(si, d)
        rnd = s.rng.random() if rnd is None else rnd
        L = np.linalg.norm(b - a)
        if ch:
            p = rect(a, si, u2, w, h, ch)
            # rect is ccw about si x u2 = -d or d
            if newell(p) @ d < 0:
                p = p[::-1]
            k = len(p)
            q = p + d * L
            for i in range(k):
                j = (i + 1) % k
                s.poly([p[i], p[j], q[j], q[i]], cls, 1.0 if i % 2 else 0, rnd)
            if caps:
                s.poly(q, cls, 0, rnd); s.poly(p[::-1], cls, 0, rnd)
        else:
            p = rect(a, si, u2, w, h)
            if newell(p) @ d < 0:
                p = p[::-1]
            q = p + d * L
            for i in range(4):
                j = (i + 1) % 4
                s.poly([p[i], p[j], q[j], q[i]], cls, 0, rnd)
            if caps:
                s.poly(q, cls, 0, rnd); s.poly(p[::-1], cls, 0, rnd)

    def lathe(s, o, axis, prof, n=16, cls=STEEL, crease=32, phase=0.0, rnd=None, up=None, arc=(0, 1), flat=False, edge=None):
        """Turn a profile [(t along axis, radius)] round an axis. cls may be a list, one per profile step."""
        o = np.asarray(o, float); a = unit(axis)
        if up is None:
            up = Y if abs(a @ Y) < .9 else X
        u = unit(up - a * (a @ up)); w = np.cross(a, u)
        rnd = s.rng.random() if rnd is None else rnd
        m = len(prof) - 1
        T = np.array(prof, float)
        seg = T[1:] - T[:-1]
        # normals in (t, r): outward is left of travel in +t
        nn = np.array([unit([-b, a_]) for a_, b in seg])
        def nr(i, end):
            j = i + 1 if end else i - 1
            if 0 <= j < m and nn[i] @ nn[j] > math.cos(math.radians(crease)):
                return unit(nn[i] + nn[j])
            return nn[i]
        full = arc == (0, 1)
        ang = [2 * math.pi * (arc[0] + (arc[1] - arc[0]) * k / n) + phase for k in range(n + 1)]
        dirs = [u * math.cos(t) + w * math.sin(t) for t in ang]
        if full:
            dirs[-1] = dirs[0]
        run = 0.0
        for i in range(m):
            L = math.hypot(*seg[i])
            if L < 1e-9:
                continue
            c = cls[i] if isinstance(cls, (list, tuple)) else cls
            e = 0 if edge is None else edge[i]
            n0, n1 = nr(i, 0), nr(i, 1)
            (t0, r0), (t1, r1) = T[i], T[i + 1]
            rm = max(r0, r1)
            for k in range(n):
                d0, d1 = dirs[k], dirs[k + 1]
                p = [o + a * t0 + d0 * r0, o + a * t0 + d1 * r0, o + a * t1 + d1 * r1, o + a * t1 + d0 * r1]
                # orientation: (d1 - d0) x a should face out for growing t: check sign once
                q = [a * n0[0] + d0 * n0[1], a * n0[0] + d1 * n0[1], a * n1[0] + d1 * n1[1], a * n1[0] + d0 * n1[1]]
                uvs = [(run, ang[k] * rm), (run, ang[k + 1] * rm), (run + L, ang[k + 1] * rm), (run + L, ang[k] * rm)]
                keep = [0, 1, 2, 3]
                if r0 < 1e-7:
                    keep = [0, 2, 3]
                elif r1 < 1e-7:
                    keep = [0, 1, 2]
                p = np.array([p[x] for x in keep]); q = np.array([q[x] for x in keep]); uvs = np.array([uvs[x] for x in keep])
                if newell(p) @ q.sum(0) < 0:
                    p, q, uvs = p[::-1], q[::-1], uvs[::-1]
                ao = 1.0
                if c == ENGINE:  # hot heart, dull rim
                    ao = np.array([.25 if r > 1e-7 else 1.0 for r in np.array([r0, r0, r1, r1])[keep if newell(np.array([o + a * t0 + d0 * r0, o + a * t0 + d1 * r0, o + a * t1 + d1 * r1, o + a * t1 + d0 * r1])[keep]) @ np.array(q).sum(0) >= 0 else keep[::-1]]])
                s.f.append((p, None if flat else q, uvs + rnd * 7, c, e, rnd, ao))
            run += L

    def cyl(s, a, b, r, n=12, cls=STEEL, ch=0.0, caps=True, r1=None, **k):
        a, b = np.asarray(a, float), np.asarray(b, float)
        L = np.linalg.norm(b - a); r1 = r if r1 is None else r1
        pr = [(ch, r), (L - ch, r1)]
        if ch:
            pr = [(0, r - ch)] + pr + [(L, r1 - ch)]
        if caps:
            pr = [(0, 0)] + pr + [(L, 0)]
        s.lathe(a, b - a, pr, n, cls, **k)

    def torus(s, o, axis, R, r, n=24, m=8, cls=STEEL, arc=(0, 1), sq=False, **k):
        if sq:
            pr = [(-r, R - r), (-r, R + r), (r, R + r), (r, R - r), (-r, R - r)]
        else:
            pr = [(r * math.sin(2 * math.pi * i / m), R - r * math.cos(2 * math.pi * i / m)) for i in range(m + 1)]
            pr = [(-t, q) for t, q in pr]
        s.lathe(o, axis, pr, n, cls, crease=70, arc=arc, **k)

    def pipe(s, pts, r, n=6, cls=STEEL, rnd=None):
        pts = [np.asarray(p, float) for p in pts]
        rnd = s.rng.random() if rnd is None else rnd
        k = len(pts)
        tan = [unit(pts[min(i + 1, k - 1)] - pts[max(i - 1, 0)]) for i in range(k)]
        ref = Y if abs(tan[0] @ Y) < .9 else X
        rings = []; ns = []
        for i in range(k):
            u = unit(ref - tan[i] * (ref @ tan[i])); ref = u
            w = np.cross(tan[i], u)
            c = 1.0
            if 0 < i < k - 1:
                c = 1 / max(.5, math.sqrt((1 + unit(pts[i] - pts[i - 1]) @ unit(pts[i + 1] - pts[i])) / 2))
            d = np.array([u * math.cos(2 * math.pi * j / n) + w * math.sin(2 * math.pi * j / n) for j in range(n)])
            rings.append(pts[i] + d * r * c); ns.append(d)
        run = 0
        for i in range(k - 1):
            L = np.linalg.norm(pts[i + 1] - pts[i])
            for j in range(n):
                h = (j + 1) % n
                p = np.array([rings[i][j], rings[i][h], rings[i + 1][h], rings[i + 1][j]])
                q = np.array([ns[i][j], ns[i][h], ns[i + 1][h], ns[i + 1][j]])
                uv = np.array([(run, j * r), (run, (j + 1) * r), (run + L, (j + 1) * r), (run + L, j * r)]) + rnd * 7
                if newell(p) @ q.sum(0) < 0:
                    p, q, uv = p[::-1], q[::-1], uv[::-1]
                s.f.append((p, q, uv, cls, 0, rnd, 1.0))
            run += L

    def sphere(s, c, r, n=16, m=8, cls=STEEL, half=False, axis=Y, squash=1.0):
        a1 = 0 if half else -math.pi / 2
        pr = [(r * squash * math.sin(a1 + (math.pi / 2 - a1) * i / m), r * math.cos(a1 + (math.pi / 2 - a1) * i / m)) for i in range(m + 1)]
        s.lathe(c, axis, pr, n, cls, crease=80)

    def truss(s, a, b, w=0.8, bays=6, t=0.06, cls=STEEL, up=Y, detail=True):
        a, b = np.asarray(a, float), np.asarray(b, float)
        d = unit(b - a)
        if abs(d @ up) > .98: up = X
        si = unit(np.cross(d, up)); u2 = np.cross(si, d)
        L = np.linalg.norm(b - a)
        cs = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        P = lambda c, x: a + d * x + (si * c[0] + u2 * c[1]) * w / 2
        for c in cs:
            s.beam(P(c, 0), P(c, L), t * 1.5, cls=cls)
        for i in range(bays + 1):
            x = L * i / bays
            for k in range(4):
                c0, c1 = cs[k], cs[(k + 1) % 4]
                if detail or i in (0, bays):
                    s.beam(P(c0, x), P(c1, x), t, cls=cls, caps=False)
                if i < bays:
                    x2 = L * (i + 1) / bays
                    m = (c0, c1) if i % 2 else (c1, c0)
                    s.beam(P(m[0], x), P(m[1], x2), t * .8, cls=cls, caps=False)

    # ---- output
    def arrays(s):
        """Triangle soup, merged: positions, normals, uvs, colours (u8), indices."""
        by = {}
        from mathutils.geometry import tessellate_polygon
        from mathutils import Vector
        for f in s.f:
            by.setdefault(len(f[0]), []).append(f)
        PP, NN, UU, CC, II = [], [], [], [], []
        base = 0
        for k, fs in sorted(by.items()):
            P = np.array([f[0] for f in fs])  # m,k,3
            fn = np.cross(P, np.roll(P, -1, 1)).sum(1)
            fl = np.linalg.norm(fn, axis=1)
            ok = fl > 1e-9
            if not ok.all():
                fs = [f for f, o in zip(fs, ok) if o]; P = P[ok]; fn = fn[ok]; fl = fl[ok]
            if not len(fs): continue
            fn = fn / fl[:, None]
            m = len(fs)
            N = np.repeat(fn[:, None], k, 1)
            has = [i for i, f in enumerate(fs) if f[1] is not None]
            for i in has:
                q = np.asarray(fs[i][1]); N[i] = q / np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-9)
            r = np.array([f[5] for f in fs])
            # planar uv: u along the ship where possible
            ax = np.where((np.abs(fn[:, 0]) > .8)[:, None], Z[None], X[None])
            u = ax - fn * (ax * fn).sum(1, keepdims=True)
            u /= np.linalg.norm(u, axis=1, keepdims=True)
            w = np.cross(fn, u)
            UV = np.stack([(P * u[:, None]).sum(2), (P * w[:, None]).sum(2)], 2)
            UV += np.stack([(r * 37.0) % 1 * 8, (r * 91.0) % 1 * 8], 1)[:, None]
            for i, f in enumerate(fs):
                if f[2] is not None:
                    UV[i] = f[2]
            C = np.zeros((m, k, 4))
            C[..., 0] = np.array([(f[3] + .5) / 32 for f in fs])[:, None]
            C[..., 1] = np.array([f[4] for f in fs])[:, None]
            for i, f in enumerate(fs):
                C[i, :, 2] = f[6]
            C[..., 3] = r[:, None]
            if k <= 4:
                fan = np.array([[0, i, i + 1] for i in range(1, k - 1)])
                T = (np.arange(m) * k)[:, None, None] + fan[None]
                T = T.reshape(-1)
            else:
                T = []
                for i in range(m):
                    e = np.roll(P[i], -1, 0) - P[i]
                    cr = np.cross(e, np.roll(e, -1, 0)) @ fn[i]
                    if (cr > -1e-9).all():
                        T += [i * k + x for a in range(1, k - 1) for x in (0, a, a + 1)]
                    else:
                        for t in tessellate_polygon([[Vector(x) for x in P[i]]]):
                            a, b, c = t
                            if np.cross(P[i][b] - P[i][a], P[i][c] - P[i][a]) @ fn[i] < 0:
                                b, c = c, b
                            T += [i * k + a, i * k + b, i * k + c]
                T = np.array(T)
            PP.append(P.reshape(-1, 3)); NN.append(N.reshape(-1, 3)); UU.append(UV.reshape(-1, 2)); CC.append(C.reshape(-1, 4))
            II.append(T + base); base += m * k
        P, N, U, C, I = map(np.concatenate, (PP, NN, UU, CC, II))
        return P, N, U, C, I

    def tris(s):
        return sum(len(f[0]) - 2 for f in s.f)

    def bake_ao(s, rays=14, dist=1.6, seed=3, strength=1.0, extra=None):
        """Per-corner ambient occlusion by ray casting."""
        from mathutils.bvhtree import BVHTree
        from mathutils import Vector
        P, N, U, C, I = s.arrays()
        vs = P; tri = I.reshape(-1, 3)
        if extra is not None:
            P2, _, _, _, I2 = extra.arrays()
            tri = np.concatenate([tri, I2.reshape(-1, 3) + len(vs)]); vs = np.concatenate([vs, P2])
        t = BVHTree.FromPolygons([Vector(p) for p in vs], tri.tolist(), all_triangles=True)
        rng = np.random.default_rng(seed)
        d = rng.normal(size=(rays, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True)
        cache = {}
        for i, (p, nrm, uv, c, e, r, ao) in enumerate(s.f):
            if c == ENGINE: continue
            n = newell(p); cen = p.mean(0)
            out = np.empty(len(p))
            for j in range(len(p)):
                q = p[j] * .93 + cen * .07 + n * .008
                key = (*np.round(q, 2), *np.round(n, 1))
                if key not in cache:
                    dd = d * np.sign(d @ n)[:, None]
                    dd = dd + n * .35
                    hit = 0.0
                    o = Vector(q)
                    for x in dd:
                        h = t.ray_cast(o, Vector(x), dist)
                        if h[0] is not None:
                            hit += 1 - .6 * h[3] / dist
                    cache[key] = 1 - strength * hit / rays
                out[j] = cache[key]
            s.f[i] = (p, nrm, uv, c, e, r, np.clip(out * ao, .04, 1))
        return s
