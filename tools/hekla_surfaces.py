"""HEKLA DEEP baked surfaces -> surfaces/hekla_range.png, surfaces/hekla_ice.png (original, numpy only).

Run from the project root:  blender -b --factory-startup --python tools/hekla_surfaces.py
hekla_range  8192x160, the ranges round the horizon: an eroded heightfield 52 km across seen from its middle.
             X is bearing atan(d.x,-d.z)/tau+.5, Y is the ray's slope 0 (bottom) to SLOPE (top).
             R moonlit brightness, G snow cover with sky occlusion, B haze by distance, A coverage.
hekla_ice    1024 px tile of melt scallops: RG normal, B height, A white fracture planes and bubbles.
"""
import bpy, numpy as np
from math import tau
SLOPE = .1
F = np.float32

def save(path, a):
    h, w = a.shape[:2]; im = bpy.data.images.new('o', w, h, alpha=True); im.alpha_mode = 'CHANNEL_PACKED'
    im.colorspace_settings.name = 'Non-Color'
    im.pixels.foreach_set(np.clip(a, 0, 1).astype(F).ravel()); im.filepath_raw = path; im.file_format = 'PNG'; im.save()

def h2(x, y, k=0):
    v = np.sin(x * 127.1 + y * 311.7 + k * 74.7) * 43758.5453; return (v - np.floor(v)).astype(F)
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def noised(x, y, k):
    """Value noise in 0..1 with its gradient."""
    i, j = np.floor(x), np.floor(y); f, g = x - i, y - j
    u, v = f ** 3 * (f * (f * 6 - 15) + 10), g ** 3 * (g * (g * 6 - 15) + 10)
    du, dv = 30 * f * f * (f - 1) ** 2, 30 * g * g * (g - 1) ** 2
    a, b, c, d = h2(i, j, k), h2(i + 1, j, k), h2(i, j + 1, k), h2(i + 1, j + 1, k); e = a - b - c + d
    return a + (b - a) * u + (c - a) * v + e * u * v, du * (b - a + e * v), dv * (c - a + e * u)

def gully(x, y, sx, sy, k):
    """Furrows running along the slope whose sideways vector is (sx, sy), with their gradient."""
    i, j = np.floor(x), np.floor(y); f, g = x - i, y - j; n = gx = gy = wt = 0
    for a in range(-2, 2):
        for b in range(-2, 2):
            px = f + a - .5 * h2(i - a, j - b, k); py = g + b - .5 * h2(i - a, j - b, k + 5)
            w = np.exp(-2 * (px * px + py * py)); m = (px * sx + py * sy) * F(tau)
            n = n + np.cos(m) * w; s = -np.sin(m) * w; gx = gx + s * sx; gy = gy + s * sy; wt = wt + w
    return n / wt, gx / wt, gy / wt

def ranges():
    N, L = 4096, 26000.
    c = np.linspace(-L, L, N, dtype=F); x, y = np.meshgrid(c, c); r = np.hypot(x, y); cell = 2 * L / N
    h = gx = gy = 0; amp, k = F(1), F(1 / 7200)
    for o in range(5):                                                    # the massifs, damped on steep ground
        n, a, b = noised(x * k + 7.3 * o, y * k + 3.1 * o, o); d = 1 + .16 * (gx * gx + gy * gy)
        h = h + amp * n / d; gx = gx + amp * a * k * 7200 / d * .5; gy = gy + amp * b * k * 7200 / d * .5; amp *= F(.5); k *= F(2.07)
    ring = ss(11000, 15500, r) * (1 - .35 * ss(21000, 26000, r))
    body = ss(.68, 1.5, h)
    base = 90 + 1400 * body ** 1.15
    flat = 760 + 260 * noised(x / 5200, y / 5200, 31)[0]                    # table mountains: lava caps planed by ice
    table = ss(.42, .6, noised(x / 8800 + 3, y / 8800, 41)[0])
    base = np.where(base > flat, base * (1 - table) + (flat + (base - flat) * .12) * table, base)
    base = base * ring
    gx, gy = np.gradient(base, cell, axis=(1, 0)); steep = np.hypot(gx, gy)
    e = ex = ey = 0; a, f = F(.5), F(1 / 620)                                # gullies, each octave fed by the last
    for o in range(5):
        sx, sy = -(gy * 1.7 + ey * .45), gx * 1.7 + ex * .45
        n, a1, b1 = gully(x * f, y * f, sx, sy, 60 + o * 9); e = e + a * n; ex = ex + a * a1; ey = ey + a * b1; a *= F(.52); f *= F(1.93)
    z = base + (e - .15) * 290 * ss(.03, .34, steep) * ring
    beds = z / 74 + .8 * noised(x / 2600, y / 2600, 77)[0]                  # flood-basalt beds stand out as cliff bands
    z = z + 9 * np.sin(tau * beds) / tau * ss(.25, .7, steep)
    gx, gy = np.gradient(z, cell, axis=(1, 0)); nz = 1 / np.sqrt(1 + gx * gx + gy * gy)
    blur = z
    for s in (2, 4, 8): blur = (np.roll(blur, s, 0) + np.roll(blur, -s, 0) + np.roll(blur, s, 1) + np.roll(blur, -s, 1) + blur * 2) / 6
    hollow = (blur - z) / 26
    cliff = np.abs(((beds + .25) % 1) - .5) * 2
    snow = ss(.56, .86, nz + .28 * hollow + .05 * (cliff - .5) + .1 * (noised(x / 310, y / 310, 88)[0] - .5) + .03 * ss(300, 900, z))
    m = np.array((.62, .55, -.56)); m = m / np.linalg.norm(m)              # x east, y north: the sky's MOON has z south
    lam = np.clip((-gx * m[0] - gy * m[1] + m[2] * 0 + .55 / np.linalg.norm((.62, .55, .56))) * nz, 0, 1)
    ao = np.clip(1 - .5 * hollow, .35, 1.15)
    stone = .20 + .10 * (cliff - .5) + .10 * (noised(x / 90, y / 90, 91)[0] - .5)
    lit = lam * (stone * (1 - snow) + .72 * snow) * ao; sky = (stone * (1 - snow) + .8 * snow) * ao * (.35 + .65 * nz * nz)

    W, H, Q = 8192 * 2, 160 * 3, 1000                                       # supersampled, then averaged
    rr = np.linspace(10000, 25500, Q, dtype=F)[:, None]; out = np.zeros((H, W, 4), F); rows = (np.arange(H) + .5) / H * SLOPE
    for k in range(0, W, 1024):
        az = ((np.arange(k, k + 1024) + .5) / W - .5) * tau; u, v = (np.sin(az)[None] * rr + L) / cell, (np.cos(az)[None] * rr + L) / cell
        i, j = u.astype(int), v.astype(int); fu, fv = u - i, v - j; i2, j2 = np.minimum(i + 1, N - 1), np.minimum(j + 1, N - 1)
        def pick(q): return (q[j, i] * (1 - fu) + q[j, i2] * fu) * (1 - fv) + (q[j2, i] * (1 - fu) + q[j2, i2] * fu) * fv
        slope = np.maximum.accumulate((pick(z) - 60 - rr * rr / 1.5e7) / rr, 0); A, B = pick(lit), pick(sky)
        for q in range(1024):
            at = np.searchsorted(slope[:, q], rows); ok = at < Q; at = np.minimum(at, Q - 1)
            out[:, k + q, 0] = A[at, q] * ok; out[:, k + q, 1] = B[at, q] * ok; out[:, k + q, 2] = (rr[at, 0] - 10000) / 15500 * ok; out[:, k + q, 3] = ok
    t = out.reshape(160, 3, 8192, 2, 4); cov = t[..., 3].sum((1, 3)); a = t.sum((1, 3)); a[..., :3] /= np.maximum(cov, 1e-3)[..., None]; a[..., 3] = cov / 6
    for _ in range(12):                                                     # bleed colour upward so mips have no dark fringe
        up = np.vstack([a[:1, :, :3], a[:-1, :, :3]]); a[..., :3] = np.where((cov < .5)[..., None], up, a[..., :3])
    save('surfaces/hekla_range.png', a)

def worley(n, cx, cy, seed, x, y):
    g = np.random.default_rng(seed); P = g.random((cy, cx, 2)); d1 = np.full(x.shape, 9., F); d2 = d1.copy(); u, v = x * cx, y * cy; i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            p = P[(j + b) % cy, (i + a) % cx]; d = np.hypot(i + a + p[..., 0] - u, j + b + p[..., 1] - v); d2 = np.where(d < d1, d1, np.minimum(d2, d)); d1 = np.minimum(d1, d)
    return d1, d2

def ice():
    N = 1024; c = (np.arange(N) + .5) / N; x, y = np.meshgrid(c, c)
    def fb(cx, cy, seed, oct=4):
        s = 0; a = 1; t = 0
        for o in range(oct):
            g = np.random.default_rng(seed + o).random((cy, cx)); u, v = x * cx, y * cy; i, j = np.floor(u).astype(int), np.floor(v).astype(int); f, q = u - i, v - j; f = f * f * (3 - 2 * f); q = q * q * (3 - 2 * q)
            s = s + a * ((g[j % cy, i % cx] * (1 - f) + g[j % cy, (i + 1) % cx] * f) * (1 - q) + (g[(j + 1) % cy, i % cx] * (1 - f) + g[(j + 1) % cy, (i + 1) % cx] * f) * q); t += a; a *= .5; cx *= 2; cy *= 2
        return s / t
    wx = x + .05 * (fb(3, 3, 1) - .5); wy = y + .05 * (fb(3, 3, 9) - .5)
    a, _ = worley(N, 5, 8, 2, wx, wy); b, _ = worley(N, 13, 19, 3, wx, wy)
    h = np.minimum(a * a, .9) * .75 + np.minimum(b * b, .9) * .15 * (.4 + fb(4, 4, 21)) + .10 * fb(6, 6, 31)      # cups with sharp cusps between
    crack = 0                                                             # fracture planes: long, nearly straight, crisp on one side and milky on the other
    for i, (a, b) in enumerate(((1, 2), (3, 1), (2, -3), (1, -1), (4, 1), (1, 4), (3, -4), (5, 2), (2, 5), (5, -1))):
        d = a * x + b * y + .13 * i * i + .17 * (fb(3, 3, 41 + i) - .5) + .02 * (fb(24, 24, 61 + i) - .5); d = (d - np.round(d)) / np.hypot(a, b)
        on = ss(.53, .74, fb(3, 4, 81 + 7 * i)) * (.45 + .55 * fb(9, 9, 200 + i))
        crack = np.maximum(crack, on * (.62 * ss(.003, .0006, np.abs(d)) + .55 * np.exp(-np.abs(d) / .045) * (d > 0)))
    veil = ss(.55, .8, fb(5, 12, 101, 5)) * .28; q1, _ = worley(N, 90, 90, 7, x, y); bub = ss(.13, .05, q1) * ss(.5, .62, fb(6, 6, 111)) * .7
    s = 14.; nx = (np.roll(h, 1, 1) - np.roll(h, -1, 1)) * s; ny = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * s; l = np.sqrt(nx * nx + ny * ny + 1)
    save('surfaces/hekla_ice.png', np.dstack([nx / l * .5 + .5, ny / l * .5 + .5, h, np.clip(crack + veil + bub, 0, 1)]))

ice(); ranges()
