"""A wave bursting against the sea wall, simulated drop by drop -> ocean/spray.png. Synthesised with numpy.

Run from the project root:  python3 tools/ocean_spray.py
2 bursts of 32 frames each, 8 x 8 cells of 256 px. A cell is 32 m wide and high: the wall top is 24 m from its
left edge and 2 m above its foot; the wind blows to the left. G light, R and B drift in cells a frame (.5 = still), A cover.
"""
import numpy as np, struct, zlib
N, F, SPAN, LIFE, WALL, FOOT, G = 256, 32, 32., 2.9, 24., 2., 9.8
SHEETS, DROPS = 5200, 150

def png(path, a):
    a = (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8); h, w = a.shape[:2]; raw = np.hstack([np.zeros((h, 1), np.uint8), a.reshape(h, w * 4)]).tobytes()
    k = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + k(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) + k(b'IDAT', zlib.compress(raw, 9)) + k(b'IEND', b''))
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def blur(a, s):
    """Gaussian blur of the last two axes, padded so nothing wraps round."""
    if s <= 0: return a
    p = int(4 * s) + 1; b = np.pad(a, [(0, 0)] * (a.ndim - 2) + [(p, p), (p, p)]); y = np.fft.fftfreq(b.shape[-2])[:, None]; x = np.fft.rfftfreq(b.shape[-1])[None]
    return np.maximum(np.fft.irfft2(np.fft.rfft2(b) * np.exp(-2 * (np.pi * s) ** 2 * (x * x + y * y)), b.shape[-2:])[..., p:-p, p:-p], 0)
def splat(x, y, z, w, n, d):
    """Sum w into d slices of n x n, shared between the four nearest pixels."""
    x = x * n - .5; y = y * n - .5; i = np.floor(x).astype(int); j = np.floor(y).astype(int); u = x - i; v = y - j; out = np.zeros(d * n * n)
    for a, b, q in ((0, 0, (1 - u) * (1 - v)), (1, 0, u * (1 - v)), (0, 1, (1 - u) * v), (1, 1, u * v)):
        I = i + a; J = j + b; ok = (I >= 0) & (I < n) & (J >= 0) & (J < n); out += np.bincount((z * n * n + J * n + I)[ok], (w * q)[ok], d * n * n)
    return out.reshape(d, n, n)

def burst(rng):
    # Jets: narrow fans leaving the wall at different moments, each made of torn sheets that hold together as they stretch.
    jets = 17; ang = rng.normal(.08, .24, jets); sp = 9 + 18 * rng.random(jets) ** .8 * np.exp(-(ang - .08) ** 2 * 6); at = rng.uniform(0, .6, jets) ** 1.4; zj = rng.uniform(-3, 3, jets); mass = rng.uniform(.3, 1.6, jets) * sp / 20
    M = SHEETS; j = rng.choice(jets, M, p=mass / mass.sum()); lag = rng.random(M) ** .8
    a = ang[j] + rng.normal(0, .05, M); s = sp[j] * (1 - .72 * lag) * rng.normal(1, .04, M)
    cv = np.stack([-np.sin(a) * s, np.cos(a) * s, zj[j] * .25 + rng.normal(0, .8, M)]); ct = at[j] + lag * .32 + rng.random(M) * .05
    per = DROPS; c = np.repeat(np.arange(M), per); n = len(c)
    # The drops of one sheet leave along a line, so it opens into a thread and then into beads.
    line = rng.normal(0, 1, (3, M)); line /= np.linalg.norm(line, axis=0); u = rng.normal(0, 1, n)
    kind = rng.choice(3, n, p=[.16, .34, .5]); wide = np.array([.3, .5, .9])[kind]
    v = cv[:, c] + line[:, c] * u * 1.1 + rng.normal(0, 1, (3, n)) * wide; t0 = ct[c] + rng.random(n) * .04
    p = np.stack([rng.uniform(-.3, 1.6, M)[c] + rng.normal(0, .12, n), np.full(n, -.6), zj[j][c] + rng.normal(0, .5, n)])
    drag = np.array([.012, .045, .14])[kind] * np.exp(rng.normal(0, .5, n))
    area = np.array([1.2, 1., .9])[kind] * rng.uniform(.5, 1.5, n)
    # Turbulence: a few dozen drifting swirls, divergence-free in the plane of the picture.
    K = 44; kx = rng.normal(0, .75, (K, 3)); ph = rng.uniform(0, 6.28, K); am = 7. / np.sqrt(K) / (.4 + np.linalg.norm(kx, axis=1)); om = rng.normal(0, 1.5, K)
    ax = [np.arange(48) - WALL, np.arange(48) - 4., np.arange(16) - 8.]; at3 = np.stack(np.meshgrid(*ax, indexing='ij'), -1).reshape(-1, 3) @ kx.T + ph
    v, p, t0, drag, area = (a.astype(np.float32) for a in (v, p, t0, drag, area))
    out = []; steps = 4; dt = LIFE / (F - 1) / steps; live = np.ones(n, bool); t = 0.
    for f in range(F):
        out.append(shot(p, v, live & (t > t0), kind, area, t))
        for _ in range(steps):
            on = live & (t > t0); q = p[:, on]; w = np.cos(at3 + om * t) * am * 4; field = np.stack([w @ kx[:, 1], -w @ kx[:, 0]]).astype(np.float32)
            I = [np.clip((q[k] - ax[k][0] + rng.random(q.shape[1], np.float32)).astype(int), 0, len(ax[k]) - 1) for k in range(3)]; swirl = field[:, (I[0] * 48 + I[1]) * 16 + I[2]]
            # The gale meets the wall and climbs over it.
            up = np.exp(-((q[0] + 2) / 10) ** 2) * np.clip(1 - q[1] / 24, 0, 1); air = np.stack([-15. * (1 - .5 * up) * np.clip(.4 + q[1] / 16, 0, 1), 7. * up, np.zeros(q.shape[1])]); air[:2] += swirl + rng.normal(0, 7, swirl.shape)
            rel = air - v[:, on]; young = np.clip((t - t0[on]) / .55, .08, 1); r = np.linalg.norm(rel, axis=0) * drag[on] * young * dt
            v[:, on] += rel * (r / (1 + r)); v[1, on] -= G * dt; p[:, on] += v[:, on] * dt; t += dt / 1.
            live &= ~((p[1] < 0) & (v[1] < 0))
    return out

def shot(p, v, on, kind, area, t):
    D = 10; x = (p[0, on] + WALL) / SPAN; y = 1 - (p[1, on] + FOOT) / SPAN; z = np.clip((p[2, on] + 7) / 14 * D, 0, D - 1).astype(int); k = kind[on]; w = area[on]; vx, vy = v[0, on], v[1, on]
    if not len(x): return np.zeros((N, N, 4)) + [.5, 1, .5, 0]
    # Light: the grey sky overhead and to seaward, dimmed by the water it has come through.
    # Foam scatters light on and on, so even its depths are grey, and it is the folds that show: bright where it bulges upward.
    L = 128; g = splat(x, y, z, w, L, D) * 6e5 / (SHEETS * DROPS); g = g + .5 * np.roll(g, 1, 0) + .5 * np.roll(g, -1, 0); near = blur(g, 1.2); far = blur(g, 3.)
    over = np.cumsum(near, 1); front = np.cumsum(near, 0) - near; fold = lambda a, k: (np.roll(a, (-k, k), (1, 2)) - np.roll(a, (k, -k), (1, 2))) / (np.roll(a, (-k, k), (1, 2)) + np.roll(a, (k, -k), (1, 2)) + 1.5)
    lit = (.17 + .27 / (1 + over * .009) + .16 / (1 + front * .02)) * np.exp(.45 * fold(near, 2) + .62 * fold(far, 6))
    ix = np.clip((x * L).astype(int), 0, L - 1); iy = np.clip((y * L).astype(int), 0, L - 1); lw = np.clip(lit, .02, 1)[z, iy, ix]; thin = 6e5 / (SHEETS * DROPS) * np.exp(-max(t - 1.1, 0) * .8)
    cover = np.zeros((D, N, N)); glow = np.zeros((D, N, N))
    for kk, (soft, gain) in enumerate(((0, .42), (.6 + .3 * t, .16), (1.4 + 1.6 * t, .11))):
        m = k == kk; tr = [0.] if kk == 2 else [-.012, -.004, .004, .012] # the shutter
        for e in tr:
            X = x[m] + vx[m] * e / SPAN; Y = y[m] - vy[m] * e / SPAN; ww = w[m] * gain * thin / len(tr)
            cover += blur(splat(X, Y, z[m], ww, N, D), soft); glow += blur(splat(X, Y, z[m], ww * lw[m], N, D), soft)
    through = np.ones((N, N)); light = np.zeros((N, N))
    for d in range(D):
        a = 1 - np.exp(-cover[d]); light += through * a * glow[d] / np.maximum(cover[d], 1e-6); through *= 1 - a
    A = 1 - through; light /= np.maximum(A, 1e-4)
    # Drift: smooth, and carried a little past the edge of the water.
    s = blur(splat(x, y, z * 0, w, N, 1), 5)[0] + 1e-5; st = LIFE / (F - 1) / SPAN; mx = blur(splat(x, y, z * 0, w * vx, N, 1), 5)[0] / s * st; my = blur(splat(x, y, z * 0, w * vy, N, 1), 5)[0] / s * -st
    b = blur(np.stack([light * A, A]), 6); light = np.where(A > .02, light, b[0] / np.maximum(b[1], 1e-4)) # no dark fringe where the cover ends
    # Cells never touch.
    i = np.arange(N); e = ss(0, 12, np.minimum(i, N - 1 - i))[:, None] * (ss(0, 40, i) * ss(0, 22, N - 1 - i))[None]; foot = np.clip((N - 1 - np.arange(N)) / 14., 0, 1)[:, None]
    return np.dstack([mx * 5 + .5, light, my * 5 + .5, A * e * foot])

if __name__ == '__main__':
    from multiprocessing import Pool
    with Pool(2) as pool: cells = sum(pool.map(burst, [np.random.default_rng(s) for s in (11, 47)]), [])
    print('light', np.mean([c[..., 1][c[..., 3] > .3].mean() for c in cells if (c[..., 3] > .3).any()]), 'drift', max(np.abs(c[..., [0, 2]] - .5).max() for c in cells))
    png('ocean/spray.png', np.vstack([np.hstack(cells[r * 8:r * 8 + 8]) for r in range(8)]))
