"""Tileable map for the waterfalls -> surfaces/fall.png. Synthesised with numpy.

Run from the project root:  python3 tools/fall_water.py
U runs across the fall, V down it. R fine threads of falling water; G clumps, each a dense head with a veil torn off
above it, as they show in photographs of tall falls; B soft mist. R and B are equalised, G is not.
"""
import numpy as np, struct, zlib
rng = np.random.default_rng(1961); n = 1024

def png(path, a):
    a = (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8); h, w, c = a.shape
    raw = np.hstack([np.zeros((h, 1), np.uint8), a.reshape(h, w * c)]).tobytes()
    k = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + k(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + k(b'IDAT', zlib.compress(raw, 9)) + k(b'IEND', b''))
def norm(a): return (a - a.mean()) / a.std()
def rank(a): o = np.empty(a.size); o[np.argsort(a.ravel())] = np.linspace(0, 1, a.size); return o.reshape(a.shape)
f = np.fft.fftfreq(n); fx, fy = np.meshgrid(f, f)
def smear(sx, sy): return norm(np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * np.exp(-2 * np.pi ** 2 * ((fx * sx) ** 2 + (fy * sy) ** 2)))))
def shear(a, d):
    """Slide every texel sideways by d, so that threads waver instead of hanging like rulers."""
    y, x = np.mgrid[:n, :n]; x = x + d; i = np.floor(x).astype(int); u = x - i
    return a[y, i % n] * (1 - u) + a[y, (i + 1) % n] * u
waver = smear(40, 90) * 7
threads = shear(.5 * smear(1.3, 34) + .6 * smear(3, 60) + .6 * smear(7, 110) + .35 * smear(1.2, 5), waver)

clump = np.zeros((n, n)); yy, xx = np.mgrid[:n, :n]
for _ in range(420):
    x0, y0 = rng.random(2) * n; long = rng.uniform(60, 240); wide = rng.uniform(5, 17)
    up = (y0 - yy) % n; near = up < long * 2.6; q = up[near] / long
    w = wide * (.25 + np.sqrt(q + .02)); d = np.abs((xx[near] - x0 + n / 2) % n - n / 2) / w
    clump[near] += rng.uniform(.5, 1.) * np.exp(-d * d * 1.6) * np.exp(-q * 1.7) * np.minimum(1, up[near] / 7)
clump = shear(clump, waver) * (.62 + .30 * norm(threads) + .22 * smear(2.2, 9))
mist = smear(38, 120) + .6 * smear(16, 46) + .3 * smear(8, 20)
png('surfaces/fall.png', np.dstack([rank(threads), np.clip(clump * .62, 0, 1), rank(mist)]))
print('clumps', clump.mean(), (clump * .62 > 1).mean())
