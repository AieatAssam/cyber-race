"""Tileable maps for the Drowned Coast's water -> ocean/chop.png, ocean/foam.png, ocean/blue.png. Synthesised with numpy.

Run from the project root:  python3 tools/ocean_water.py
chop: RG surface slope of a wind sea (wind along +U), B its height. Slopes are stored as slope * .5 + .5.
foam: R lace, equalised so that thresholding at 1 - c covers a fraction c of the water; G bubbles; B broad patches, equalised.
blue: void-and-cluster blue noise, to dither the marched spray without a visible pattern.
"""
import numpy as np, struct, zlib
rng = np.random.default_rng(2062)

def png(path, a):
    a = (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8); h, w = a.shape[:2]; c = 1 if a.ndim == 2 else a.shape[2]
    raw = np.hstack([np.zeros((h, 1), np.uint8), a.reshape(h, w * c)]).tobytes()
    k = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + k(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, {1: 0, 3: 2}[c], 0, 0, 0)) + k(b'IDAT', zlib.compress(raw, 9)) + k(b'IEND', b''))
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def freqs(n): f = np.fft.fftfreq(n, 1 / n); return np.meshgrid(f, f)
def field(n, amp): return np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * amp))
def norm(a): return (a - a.mean()) / a.std()
def fractal(n, lo, hi, p, sx=1.):
    """Gaussian noise with a power-law spectrum between lo and hi cycles a tile, stretched sx times along U."""
    x, y = freqs(n); k = np.hypot(x * sx, y); k[0, 0] = 1; return norm(field(n, (k ** -p) * (k >= lo) * (k <= hi)))
def rank(a): o = np.empty(a.size); o[np.argsort(a.ravel())] = np.linspace(0, 1, a.size); return o.reshape(a.shape)
def warp(a, dx, dy):
    n = len(a); y, x = np.mgrid[:n, :n]; x = x + dx; y = y + dy; i = np.floor(x).astype(int); j = np.floor(y).astype(int); u = x - i; v = y - j; g = lambda p, q: a[q % n, p % n]
    return (g(i, j) * (1 - u) + g(i + 1, j) * u) * (1 - v) + (g(i, j + 1) * (1 - u) + g(i + 1, j + 1) * u) * v

# ---- chop: directional spectrum, steep short crests across the wind
n = 512; x, y = freqs(n); k = np.hypot(x, y); k[0, 0] = 1
amp = k ** -2. * np.exp(-(3.5 / k) ** 4) * np.exp(-(k / 110) ** 2) * (.12 + np.abs(x / k) ** 3); H = np.fft.fft2(rng.standard_normal((n, n))) * amp
h = np.real(np.fft.ifft2(H)); sx = np.real(np.fft.ifft2(1j * x * H)); sy = np.real(np.fft.ifft2(1j * y * H)); q = 1 / (3.2 * sx.std())
png('ocean/chop.png', np.dstack([sx * q * .5 + .5, sy * q * .5 + .5, norm(h) * .16 + .5]))

# ---- foam: long strands drawn out by the wind with a web of torn cells between them
n = 1024; bx, by = fractal(n, 2, 14, 1.6), fractal(n, 2, 14, 1.6)
def web(m, wob):
    """Bright cell walls: 1 on the edges between jittered points, 0 in the middle of a cell."""
    p = rng.random((m, m, 2)) * .8 + .1; yy, xx = np.mgrid[:n, :n] / n * m; ix, iy = xx.astype(int), yy.astype(int); d1 = np.full((n, n), 9.); d2 = d1.copy()
    for a in (-2, -1, 0, 1, 2):
        for b in (-2, -1, 0, 1, 2):
            e = np.hypot(ix + a + p[(iy + b) % m, (ix + a) % m, 0] - xx, iy + b + p[(iy + b) % m, (ix + a) % m, 1] - yy); d2 = np.where(e < d1, d1, np.minimum(d2, e)); d1 = np.minimum(d1, e)
    return warp(1 - ss(0, .42, d2 - d1), bx * wob, by * wob)
ridge = lambda lo, hi, p: np.exp(-np.abs(fractal(n, lo, hi, p)) * 2.6)
strand = warp(ridge(3, 40, 1.9), bx * 14, by * 14); thin = warp(ridge(9, 90, 1.7), bx * 7, by * 7); fine = web(46, 9.); mid = web(19, 16.); fray = fractal(n, 30, 400, .9)
patch = fractal(n, 1, 7, 1.5)
lace = 1.15 * strand + .75 * thin + .55 * mid * (.4 + strand) + .4 * fine * (.3 + strand) + .13 * fray + .16 * patch
bub = web(110, 4.); png('ocean/foam.png', np.dstack([rank(lace), np.clip(.55 * bub + .35 + .16 * fractal(n, 60, 500, .5), 0, 1), rank(fractal(n, 1, 10, 1.4))]))

# ---- blue noise, 64 x 64
n = 64; x, y = freqs(n); G = np.exp(-(x * x + y * y) / (n * n) * 2 * np.pi ** 2 * 1.5 ** 2); blur = lambda a: np.real(np.fft.ifft2(np.fft.fft2(a) * G))
on = np.zeros(n * n, bool); on[rng.permutation(n * n)[:n * n // 10]] = True
while True:
    a = np.argmax(np.where(on, blur(on.reshape(n, n).astype(float)).ravel(), -9)); on[a] = False; b = np.argmin(np.where(on, 9, blur(on.reshape(n, n).astype(float)).ravel())); on[b] = True
    if a == b: break
r = np.zeros(n * n); s = on.copy(); c = s.sum()
while s.any(): a = np.argmax(np.where(s, blur(s.reshape(n, n).astype(float)).ravel(), -9)); s[a] = False; r[a] = s.sum()
s = on.copy()
for i in range(c, n * n): b = np.argmin(np.where(s, 9, blur(s.reshape(n, n).astype(float)).ravel())); s[b] = True; r[b] = i
png('ocean/blue.png', (r / (n * n)).reshape(n, n))
