"""Tileable textures, drawn with numpy only. Run: /opt/art/bin/python textures.py [name ...]"""
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd

OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "game", "assets", "textures"))
os.makedirs(OUT, exist_ok=True)


def fft_noise(n, beta, seed, lo=1, hi=1e9, aniso=(1, 1)):
    """Tileable noise with a power-law spectrum, scaled 0..1."""
    r = np.random.default_rng(seed)
    fx = np.fft.fftfreq(n, 1 / n)[None] * aniso[0]; fy = np.fft.fftfreq(n, 1 / n)[:, None] * aniso[1]
    f = np.hypot(fx, fy); f[0, 0] = 1
    a = np.where((f >= lo) & (f <= hi), f ** -beta, 0); a[0, 0] = 0
    s = np.fft.ifft2(np.fft.fft2(r.normal(size=(n, n))) * a).real
    a, b = np.percentile(s, (.5, 99.5))
    return np.clip((s - a) / (b - a), 0, 1)


def blur(a, s):
    return nd.gaussian_filter(a, s, mode="wrap")


def normal(h, px):
    """h in the same length unit as px pixels per unit."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * px / 2
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * px / 2
    n = np.dstack([-dx, dy, np.ones_like(h)])  # +v runs up the image
    return n / np.linalg.norm(n, axis=2, keepdims=True)


def save(name, a, mode=None):
    Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8), mode).save(os.path.join(OUT, name + ".png"), optimize=True)
    print(name, a.shape, os.path.getsize(os.path.join(OUT, name + ".png")) // 1024, "KB", flush=True)


def plate():
    """Ship plating: 8 units across, 2048 px. Fine seams, rivets, access panels, dents, streaks."""
    N = 2048; px = N / 8
    r = np.random.default_rng(11)
    h = np.zeros((N, N)); tone = np.full((N, N), .5); seam = np.zeros((N, N)); rough = np.zeros((N, N)); emit = np.zeros((N, N))

    def R(a, x0, y0, x1, y1, val, op="set"):
        ys = np.arange(y0, y1) % N; xs = np.arange(x0, x1) % N
        ix = np.ix_(ys, xs)
        if op == "set": a[ix] = val
        elif op == "add": a[ix] += val
        elif op == "max": a[ix] = np.maximum(a[ix], val)

    def line(x0, y0, x1, y1, w, d):
        if x0 == x1: R(seam, x0 - w // 2, y0, x0 - w // 2 + w, y1, d, "max")
        else: R(seam, x0, y0 - w // 2, x1, y0 - w // 2 + w, d, "max")

    def rivets(x0, y0, x1, y1, step, rad=2):
        L = max(abs(x1 - x0), abs(y1 - y0)); k = max(1, int(L / step))
        for i in range(k + 1):
            x = int(x0 + (x1 - x0) * i / k); y = int(y0 + (y1 - y0) * i / k)
            riv.append((x, y, rad))
    riv = []

    # big strakes, each cut into plates, some cut again
    ys = [0]
    while ys[-1] < N - 150: ys.append(ys[-1] + int(r.choice([128, 160, 192, 224, 256])))
    ys[-1] = N
    for a, b in zip(ys, ys[1:]):
        line(0, a, N, a, 4, 1)
        x = int(r.integers(0, 200)); x00 = x
        while x < x00 + N - 10:
            L = int(r.choice([180, 256, 320, 420, 520]))
            if x + L > x00 + N - 160: L = x00 + N - x
            line(x % N if x % N else 0, a, x % N if x % N else 0, b, 4, 1)
            t = r.normal(0, .5)
            R(tone, x, a, x + L, b, .5 + .075 * t)
            R(rough, x, a, x + L, b, r.normal(0, .06))
            R(h, x, a, x + L, b, r.uniform(-.0012, .0012))
            m = 11
            if r.random() < .65:
                rivets(x + m, a + m, x + L - m, a + m, 26); rivets(x + m, b - m, x + L - m, b - m, 26)
            if r.random() < .35:
                rivets(x + m, a + m, x + m, b - m, 26); rivets(x + L - m, a + m, x + L - m, b - m, 26)
            q = r.random()
            H = b - a
            if q < .28:  # finer cut
                y = a + int(H * r.uniform(.35, .65)); line(x, y, x + L, y, 2, .7)
                if r.random() < .5:
                    xx = x + int(L * r.uniform(.3, .7)); [line(xx % N, a, xx % N, y, 2, .7)]
            elif q < .52:  # access panel
                w = int(min(L * .5, r.integers(50, 130))); k = int(min(H * .5, r.integers(36, 90)))
                xx = x + int((L - w) * r.uniform(.2, .8)); yy = a + int((H - k) * r.uniform(.3, .7))
                for e in ((xx, yy, xx + w, yy), (xx, yy + k, xx + w, yy + k)): line(*e, 2, .8)
                line(xx % N, yy, xx % N, yy + k, 2, .8); line((xx + w) % N, yy, (xx + w) % N, yy + k, 2, .8)
                R(tone, xx, yy, xx + w, yy + k, .5 + r.normal(0, .06)); R(h, xx, yy, xx + w, yy + k, .002, "add")
                for c in ((6, 6), (w - 6, 6), (6, k - 6), (w - 6, k - 6)): riv.append((xx + c[0], yy + c[1], 3))
            elif q < .62:  # stencil bars
                xx = x + int(L * .2); yy = a + int(H * .3)
                for i in range(int(r.integers(2, 5))):
                    R(tone, xx + i * 14, yy, xx + i * 14 + 8, yy + 22, .28)
            elif q < .7:  # row of small slots
                yy = a + H // 2
                for i in range(int(L * .6 / 24)):
                    xx = x + int(L * .2) + i * 24
                    R(seam, xx, yy - 8, xx + 8, yy + 8, .9, "max")
            x += L
    seam_s = blur(seam, .8)
    yy, xx = np.mgrid[-5:6, -5:6]; d = np.hypot(xx, yy)
    rv = np.zeros((N, N))
    for x, y, rad in riv:
        k = np.clip(rad + .8 - d, 0, 1)
        ix = np.ix_((np.arange(-5, 6) + y) % N, (np.arange(-5, 6) + x) % N)
        rv[ix] = np.maximum(rv[ix], k)
    dents = fft_noise(N, 1.6, 2, 2, 60)
    fine = fft_noise(N, .5, 3, 100)
    h = h - seam_s * .010 + rv * .0035 + (dents - .5) * .012 + (fine - .5) * .0007
    nm = normal(h, px)
    # dirt gathers under seams and runs down
    src = seam * (fft_noise(N, 1.2, 5, 4) > .52)
    run = np.zeros_like(src); acc = np.zeros(N)
    for _ in range(2):
        for y in range(N):
            acc = np.maximum(acc * .985, src[y]); run[y] = acc
    run = blur(run, (1, 2.0)) * fft_noise(N, .9, 6, 20, aniso=(1, .08))
    cloud = fft_noise(N, 1.5, 7)
    scr = np.clip((fft_noise(N, .3, 8, 120, aniso=(.12, 1)) - .78) * 5, 0, 1) * (fft_noise(N, 1.3, 9) > .6)
    dirt = np.clip(run * .75 + blur(seam, 5) * .9 + (cloud - .55) * .5, 0, 1)
    ton = tone + (cloud - .5) * .10 + (fine - .5) * .035 - seam_s * .22 - dirt * .16 + scr * .05 - rv * .03
    save("plate_tone", np.clip(ton, 0, 1))
    save("plate_normal", nm * .5 + .5)
    ao = np.clip(1 - blur(seam, 2.5) * .9, 0, 1)
    rg = np.clip(.5 + rough + (cloud - .5) * .22 + dirt * .25 - scr * .25 + (fine - .5) * .08, 0, 1)
    # r: cavity  g: roughness  b: metal showing through (chips and scratches)  a: dirt
    chip = fft_noise(N, 1.1, 10, 8)
    chip = np.clip((chip - .80) * 14, 0, 1) * (fft_noise(N, 1.5, 12, 1, 12) > .56)
    save("plate_orm", np.dstack([ao, rg, np.clip(chip + scr * .5, 0, 1), dirt]))


def windows():
    """Window wall for towers and bases, 4 units across, 1024 px. r: lit pane  g: random per pane  b: frame height."""
    N = 1024; r = np.random.default_rng(4)
    lit = np.zeros((N, N)); rnd = np.zeros((N, N)); fr = np.ones((N, N))
    for j in range(16):
        y = j * 64
        dens = r.choice([.0, .1, .3, .55, .75], p=[.2, .25, .25, .2, .1])
        x = 0
        while x < N:
            w = int(r.choice([14, 20, 32]))
            gap = 32 if w < 32 else 48
            if x + w + 6 < N:
                on = r.random() < dens
                q = np.s_[y + 22:y + 40, x + 6:x + 6 + w]
                fr[q] = 0; rnd[q] = r.uniform(.35, 1) if on else 0; lit[q] = 1.0 if on else 0
            x += gap
        fr[y:y + 4] = .4
    save("window_wall", np.dstack([blur(lit, .7), rnd, blur(fr, .8)]))


def noise():
    """General noise, 512 px. r: soft clouds g: medium b: fine a: cells."""
    N = 512; r = np.random.default_rng(9)
    pts = r.random((180, 2)) * N
    pts = np.concatenate([pts + [a, b] for a in (-N, 0, N) for b in (-N, 0, N)])
    from scipy.spatial import cKDTree
    g = np.stack(np.mgrid[0:N, 0:N], -1).reshape(-1, 2)
    d, _ = cKDTree(pts).query(g, k=2)
    cell = (d[:, 1] - d[:, 0]).reshape(N, N); cell = np.clip(cell / np.percentile(cell, 99), 0, 1)
    save("noise", np.dstack([fft_noise(N, 1.9, 1), fft_noise(N, 1.4, 2, 3), fft_noise(N, .8, 3, 8), cell]))


def rock():
    """Asteroid surface: craters, grit. 1024 px."""
    N = 1024; r = np.random.default_rng(21)
    h = (fft_noise(N, 1.9, 22) - .5) * .9 + (fft_noise(N, 1.2, 23, 6) - .5) * .25
    ridge = 1 - np.abs(fft_noise(N, 1.7, 24, 2) * 2 - 1); h += ridge ** 3 * .22
    Yy, Xx = np.mgrid[0:N, 0:N]
    for _ in range(260):
        R = 5 + 70 * r.random() ** 5; cx, cy = r.random(2) * N
        k = int(R * 1.8) + 1
        ys = (np.arange(-k, k + 1) + int(cy)); xs = (np.arange(-k, k + 1) + int(cx))
        d = np.hypot(*np.meshgrid(np.arange(-k, k + 1), np.arange(-k, k + 1))) / R
        prof = np.where(d < 1, d ** 2.4 - 1, 0) * .9 + np.exp(-((d - 1.05) / .2) ** 2) * .38
        h[np.ix_(ys % N, xs % N)] += prof * R / 260
    fine = fft_noise(N, .7, 25, 40)
    h += (fine - .5) * .035
    save("rock_normal", normal(h * .11, N / 4) * .5 + .5)
    c = np.clip(.5 + (blur(h, 1) - blur(h, 14)) * 1.6 + (fft_noise(N, 1.4, 26) - .5) * .28 + (fine - .5) * .16, 0, 1)
    ao = np.clip(1 + (blur(h, 1) - blur(h, 20)) * 1.6, .25, 1)
    save("rock_detail", np.dstack([c, ao, fft_noise(N, 1.5, 27)]))


# ---------------------------------------------------------------- skies
def _gn(p, lat):
    """Gradient noise in 3D, scaled to the spread of value noise. Value noise showed its square lattice when a camera zoomed in."""
    n = 64; i = np.floor(p).astype(np.int32); f = (p - i).astype(np.float32); w = f * f * f * (f * (f * 6 - 15) + 10); i %= n
    out = 0
    for c in range(8):
        o = np.array([c & 1, c >> 1 & 1, c >> 2 & 1]); j = (i + o) % n
        g = _GRAD[j[..., 0], j[..., 1], j[..., 2]]
        k = np.where(o, w, 1 - w)
        out = out + (g * (f - o.astype(np.float32))).sum(-1) * k[..., 0] * k[..., 1] * k[..., 2]
    return .5 + out * 1.05


def _vn(p, lat):
    """Smooth value noise in 3D over a random lattice."""
    n = lat.shape[0]
    i = np.floor(p).astype(np.int32); f = p - i; f = f * f * f * (f * (f * 6 - 15) + 10)
    a, b = i % n, (i + 1) % n
    X0, Y0, Z0, X1, Y1, Z1 = a[..., 0], a[..., 1], a[..., 2], b[..., 0], b[..., 1], b[..., 2]
    fx, fy, fz = f[..., 0], f[..., 1], f[..., 2]
    l = lambda u, w, t: u + (w - u) * t
    return l(l(l(lat[X0, Y0, Z0], lat[X1, Y0, Z0], fx), l(lat[X0, Y1, Z0], lat[X1, Y1, Z0], fx), fy),
             l(l(lat[X0, Y0, Z1], lat[X1, Y0, Z1], fx), l(lat[X0, Y1, Z1], lat[X1, Y1, Z1], fx), fy), fz)


_GRAD = np.random.default_rng(78).normal(size=(64, 64, 64, 3)).astype(np.float32)
_GRAD /= np.linalg.norm(_GRAD, axis=-1, keepdims=True)
_LAT = np.random.default_rng(77).random((64, 64, 64), dtype=np.float32)
_M = np.array([[0, 1.6, 1.2], [-1.6, .72, -.96], [-1.2, -.96, 1.28]], np.float32)


def _fbm(p, o, gain=.52, billow=False):
    a, s, n = .5, 0, 0
    p = p.astype(np.float32)
    for _ in range(o):
        q = _gn(p, _LAT)
        if billow: q = 1 - np.abs(q * 2 - 1)
        s = s + a * q; n += a; a *= gain; p = p @ _M + 7.1
    return s / n


def _ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


DUST = dict(
    front=dict(front=(1, .08, -.15), off=.05, seed=(3.1, 7.7, 1.3)),
    clear=dict(front=(.8, .1, -1), off=.62, seed=(9.3, 2.2, 4.1), dens=.6, energy=.75),
    dust=dict(front=(1, .1, 0), off=-1.2, seed=(5.0, 1.7, 8.8), energy=1.1),
    rocks=dict(front=(1, -.2, .4), off=.45, seed=(1.3, 6.1, 3.7), dens=.6, energy=.6),
    ice=dict(front=(.3, .5, -1), off=-.1, seed=(2.6, 9.4, 5.2), dens=.6, energy=.55, hot=(.42, .70, .82), mid=(.09, .21, .32), dark=(.012, .03, .06)),
    giant=dict(front=(1, .3, -.4), off=.5, seed=(8.1, 3.3, 7.4), dens=.7, energy=.8),
    wrecks=dict(front=(-.6, .35, -1), off=.15, seed=(4.4, 4.9, 2.0), dens=.8, energy=.6, hot=(.80, .30, .08), mid=(.26, .065, .012)))


def dust(names=None):
    """Panoramas of burning dust, 3072 x 1536, colour in rgb (half strength) and cover in alpha."""
    H, W = 1536, 3072
    v_, u_ = np.mgrid[0:H, 0:W].astype(np.float32)
    th = (u_ + .5) / W * 2 * np.pi; ph = (v_ + .5) / H * np.pi
    # matches the lookup in space_sky.gdshader: u = atan(x, -z) / tau + 0.5, v = acos(y) / pi
    a = th - np.pi
    D = np.stack([np.sin(a) * np.sin(ph), np.cos(ph), -np.cos(a) * np.sin(ph)], -1).astype(np.float32)
    for name, k in DUST.items():
        if names and name not in names: continue
        hot, mid_, dark = (np.array(k.get(n, d)) for n, d in (("hot", (1.0, .30, .030)), ("mid", (.42, .055, .004)), ("dark", (.040, .0045, .001))))
        f = np.array(k["front"], float); f /= np.linalg.norm(f)
        P = D * 1.7 + np.array(k["seed"], np.float32)
        w = np.stack([_fbm(P * 1.3 + c, 3) for c in (11, 23, 37)], -1) - .5
        side = D @ f.astype(np.float32) - k["off"]
        edge = _fbm(P * 2.4 + w * 1.2 + 5, 6) - .5
        m = _ss(-.30, .34, side + w[..., 0] * .8 + edge * .75)
        # three depths: glowing banks, torn cloud lit by them, dark lanes in front
        far = _fbm(P * 1.05 + w * 1.0, 5)
        def cloud(q): return .55 * _fbm(q, 7, .56) + .45 * _fbm(q * .9 + 3, 6, .5, True)
        Pm = P * 2.0 + w * 1.5 + 40
        mid = cloud(Pm)
        g = np.stack([_fbm(P * 1.05 + w * 1.0 + np.eye(3, dtype=np.float32)[c] * .12, 3) - _fbm(P * 1.05 + w * 1.0 - np.eye(3, dtype=np.float32)[c] * .12, 3) for c in range(3)], -1)
        g /= np.linalg.norm(g, axis=-1, keepdims=True) + 1e-4      # towards the glow
        lit = np.clip((mid - cloud(Pm + g * .16)) * 5.5 + .42, 0, 1)
        near = .6 * _fbm(P * 1.45 + w * .9 + 80, 7, .55) + .4 * _fbm(P * 2.2 + w + 60, 5, .5, True)
        glow = _ss(.44, .78, far); body = _ss(.40, .66, mid)
        lane = _ss(.50, .62, near)
        c = dark + (mid_ - dark) * (body * .65 + glow * .4)[..., None]
        c = c + (hot - c) * (glow * (.12 + .88 * lit) * (.40 + .60 * body))[..., None]
        c = c + hot * (glow ** 3 * (1 - body) * .55)[..., None]
        rim = np.exp(-((near - .505) / .018) ** 2) * glow * lit
        c = c * (1 - (lane * (.88 - .22 * glow)))[..., None] + dark * (lane * .6)[..., None] + hot * (rim * .30)[..., None]
        c = c * (.62 + .62 * _fbm(P * 9 + w * 5, 4))[..., None] * 1.25 * k.get("energy", 1)
        al = m * np.clip(.25 + body * .7 + glow * .5 + lane * .25, 0, 1) * k.get("dens", 1)
        im = np.dstack([np.clip(c * .5, 0, 1) ** (1 / 2.2), np.clip(al, 0, 1)])
        im[..., :3] += np.random.default_rng(1).normal(0, .004, (H, W, 1))
        fn = os.path.join(OUT, f"dust_{name}.webp")
        Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(fn, quality=88, method=6, exact=True)
        print("dust", name, os.path.getsize(fn) // 1024, "KB", flush=True)


ALL = dict(plate=plate, windows=windows, noise=noise, rock=rock, dust=dust)
if __name__ == "__main__":
    for k in sys.argv[1:] or ALL:
        if k.startswith("dust_"): dust([k[5:]])
        else: ALL[k]()
