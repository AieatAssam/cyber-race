"""STRATA 2062 moon stage asset kit -> moon/moon_kit.glb (metres, Y-up, road along -Z), plus surfaces/moon/*.png.

Run from the project root:  blender -b --factory-startup --python tools/moon_kit.py
Dev knobs (env): ONLY=Name1,Name2 builds a subset, OUT=path redirects the GLB, NOTEX=1 skips the 2k terrain/sky maps.

Everything is authored in game coordinates (x, y up, z); emit() converts to Blender. The geometry helpers are the
same as tools/preserve_kit.py (house style). Lunar regolith and the rock scans are Poly Haven CC0 (see the Moon section
of nature/CREDITS.md), read from nature/polyhaven/ -- run `/opt/homebrew/bin/python3 tools/polyhaven.py` once.
Scans are re-graded to lunar albedo (grey, ~0.12 linear); everything else is synthesised with numpy.
Material prefixes drive Godot: glass_ (alpha blend), emit_ (emission), metal_, ceramic_, regolith_, rock_, solar_, foil_.
"""
import bpy, bmesh, os, shutil, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); sys.dont_write_bytecode = True
import polyhaven
import numpy as np
from math import *
from mathutils import Vector, Matrix

bpy.ops.wm.read_factory_settings(use_empty=True)
ONLY = set(filter(None, os.environ.get('ONLY', '').split(',')))
OUT = os.environ.get('OUT', 'moon/moon_kit.glb')
SURF = 'surfaces/moon'
TEX = tempfile.mkdtemp(prefix='moon_tex_')
rng = np.random.default_rng(2062)
N = 1024
Y = Vector((0, 1, 0)); X = Vector((1, 0, 0)); Z = Vector((0, 0, 1))

# ---------------------------------------------------------------- textures
def vnoise(n, cx, cy):
    g = rng.random((cy, cx))
    x = np.arange(n) * cx / n; y = np.arange(n) * cy / n
    x0 = x.astype(int); y0 = y.astype(int); fx = x - x0; fy = y - y0
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
    x1 = (x0 + 1) % cx; y1 = (y0 + 1) % cy
    FX = fx[None, :]; FY = fy[:, None]
    return (g[np.ix_(y0, x0)] * (1 - FX) + g[np.ix_(y0, x1)] * FX) * (1 - FY) + \
           (g[np.ix_(y1, x0)] * (1 - FX) + g[np.ix_(y1, x1)] * FX) * FY

def fbm(cx, cy=None, octaves=5, gain=.5, n=N):
    cy = cy or cx; s = 0; a = 1; t = 0
    for _ in range(octaves):
        if cx > n or cy > n: break
        s = s + a * vnoise(n, cx, cy); t += a; a *= gain; cx *= 2; cy *= 2
    return s / t

U = (np.arange(N) / N)[None, :] * np.ones((N, 1))
Vv = (np.arange(N) / N)[:, None] * np.ones((1, N))

def lines(coord, count, width):
    """1 on `count` evenly spaced lines across coord 0..1, falling to 0 over `width` px."""
    d = np.abs(((coord * count + .5) % 1) - .5) / count * N
    return np.clip(1 - d / width, 0, 1)

def save_img(name, arr, fmt='JPEG', data=False):
    h, w = arr.shape[:2]
    if arr.ndim == 2: arr = np.repeat(arr[:, :, None], 3, 2)
    if arr.shape[2] == 3: arr = np.dstack([arr, np.ones((h, w))])
    img = bpy.data.images.new(name + '_tmp', w, h, alpha=(fmt == 'PNG'))
    img.pixels.foreach_set(np.clip(arr, 0, 1).astype(np.float32).ravel())
    path = os.path.join(TEX, name + ('.jpg' if fmt == 'JPEG' else '.png'))
    img.filepath_raw = path; img.file_format = fmt; img.save(quality=86)
    bpy.data.images.remove(img)
    img = bpy.data.images.load(path); img.name = name
    if data: img.colorspace_settings.name = 'Non-Color'
    return img

def pbr(name, col, h, rough, metal=0.0, ao=None, s=3.0):
    """col (N,N,3) sRGB, h height 0..1, rough/metal/ao scalars or (N,N)."""
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * s; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * s
    l = np.sqrt(gx * gx + gy * gy + 1)
    nm = np.dstack([-gx / l, -gy / l, 1 / l]) * .5 + .5
    one = np.ones((N, N))
    orm = np.dstack([one if ao is None else ao * one, rough * one, metal * one])[::2, ::2]
    save_img(name + '_a', col); save_img(name + '_n', nm, data=True); save_img(name + '_orm', orm, data=True)

def rgb(c): return np.array(c, float)[None, None, :]

def scan(aid, kind, turn=False):
    """A cached Poly Haven map as (N, N, 3), row 0 at the bottom. turn swaps U and V so grain or courses run along U."""
    img = bpy.data.images.load(polyhaven.find(aid, kind))
    if tuple(img.size) != (N, N): img.scale(N, N)
    a = np.empty(N * N * 4, np.float32); img.pixels.foreach_get(a); bpy.data.images.remove(img)
    a = a.reshape(N, N, 4)[:, :, :3].astype(float)
    if turn: a = a.transpose(1, 0, 2); a = a[:, :, [1, 0, 2]] if 'nor' in kind else a
    return a

def low(a, px):
    """Periodic Gaussian blur (the maps tile)."""
    f = np.fft.fftfreq(N); g = np.exp(-2 * (pi * px) ** 2 * (f[:, None] ** 2 + f[None, :] ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a, axes=(0, 1)) * (g if a.ndim == 2 else g[:, :, None]), axes=(0, 1)))

def bump(nm, h, s):
    """Tilt a -1..1 normal field by the slope of height h."""
    nm = nm.copy(); nm[:, :, 0] -= (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * s; nm[:, :, 1] -= (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * s
    return nm

def scanned(name, aid, turn=False, even=0.0, gain=1.0, sat=1.0, metal=0.0, pick=None, mark=None):
    """Scan -> name_a / _n / _orm. even flattens the broad blotches that give a repeat away at a distance;
    pick re-indexes every map (rows, cols); mark(col, nm, rough, ao) adds what the scan lacks."""
    col = scan(aid, 'diff', turn); nm = scan(aid, 'nor_gl', turn) * 2 - 1
    try: r = scan(aid, 'rough', turn)[:, :, 0]
    except FileNotFoundError: arm = scan(aid, 'arm', turn); r = arm[:, :, 1]; ao = arm[:, :, 0]
    else:
        try: ao = scan(aid, 'ao', turn)[:, :, 0]
        except FileNotFoundError: ao = np.ones((N, N))
    if pick: col, nm, r, ao = (a[pick] for a in (col, nm, r, ao))
    if even: col = col - even * (low(col, N / 10) - col.mean((0, 1)))
    lum = col.mean(2, keepdims=True); col = (lum + (col - lum) * sat) * gain
    if mark: col, nm, r, ao = mark(col, nm, r, ao)
    nm = nm / np.linalg.norm(nm, axis=2, keepdims=True)
    orm = np.dstack([ao, r, metal * np.ones((N, N))]).reshape(N // 2, 2, N // 2, 2, 3).mean((1, 3))
    save_img(name + '_a', col); save_img(name + '_n', nm * .5 + .5, data=True); save_img(name + '_orm', orm, data=True)



# ---------------------------------------------------------------- lunar textures
def lunar(col, target=.38, warm=(1.0, .985, .96), contrast=1.0):
    """Re-grade a scan to lunar regolith: neutral grey, mean sRGB `target` (.38 sRGB = .12 linear albedo)."""
    lum = col.mean(2); lum = lum / lum.mean(); lum = 1 + (lum - 1) * contrast
    return np.clip(lum, 0, 3)[:, :, None] * target * rgb(warm)

def tex_panel(name, base, seams=(2, 4), rough=.35, metal=0.0, streak=.3):
    PX, PY = seams
    pid = (np.floor(U * PX) + PX * np.floor(Vv * PY)).astype(int)
    tone = rng.random(PX * PY)[pid]; m = fbm(4, 4, 5) - .5
    seam = np.maximum(lines(U, PX, 1.5), lines(Vv, PY, 1.5))
    st = np.clip(fbm(96, 2, 3) - .55, 0, 1) * (1 - (Vv * PY % 1)) ** 3 * 1.6 * streak
    fix = np.clip(1 - np.hypot(np.abs((U * PX + .5) % 1 - .5) * N / PX - 14, np.abs((Vv * PY + .5) % 1 - .5) * N / PY - 14) / 3.5, 0, 1)
    col = rgb(base) * (.93 + .10 * tone + .06 * m - .3 * seam - .3 * st - .3 * fix)[:, :, None]
    pbr(name, col, .5 - seam + .5 * fix + .04 * m, rough + .2 * st + .1 * (m + .5), metal * (1 - .5 * seam), 1 - .5 * seam, 2.5)

def tex_decal():
    # 2 x 4 atlas of stencil labels: ID plates, hazard, radiation, agency patch, caution stripes, data plate.
    W = 1024; img = np.ones((W, W, 3)) * .88; r = np.random.default_rng(31); G = r.random((64, 7, 5)) < .52
    dk, wh = (.05, .05, .055), (.92, .92, .9)
    def cell(k): return img[(k // 2) * 256:(k // 2) * 256 + 256, (k % 2) * 512:(k % 2) * 512 + 512]
    def text(c, x, y, s, n, col):
        for i in range(n):
            g = G[r.integers(64)]
            for gy in range(7):
                for gx in range(5):
                    if g[gy, gx]: c[y + (6 - gy) * s:y + (7 - gy) * s, x + i * 6 * s + gx * s:x + i * 6 * s + (gx + 1) * s] = col
    yy, xx = np.mgrid[0:256, 0:512]
    c = cell(0); c[:] = (.88, .88, .86); c[:, :40] = (.85, .45, .1); text(c, 60, 150, 9, 7, dk); text(c, 60, 60, 6, 12, dk)
    c = cell(1); c[:] = (.85, .65, .1); bd = (xx < 24) | (xx > 487) | (yy < 24) | (yy > 231); c[bd & (((xx + yy) // 24) % 2 == 0)] = dk; text(c, 50, 90, 10, 6, dk)
    c = cell(2); c[:] = (.85, .65, .1); rr = np.hypot(xx - 128, yy - 128); th = (np.degrees(np.arctan2(yy - 128, xx - 128)) + 360 + 30) % 120
    c[((rr > 25) & (rr < 100) & (th < 60)) | (rr < 18)] = dk; text(c, 260, 140, 7, 6, dk); text(c, 260, 60, 5, 10, dk)
    c = cell(3); c[:] = (.08, .085, .09); text(c, 30, 70, 18, 4, wh)
    c = cell(4); c[:] = (.1, .18, .42); rr = np.hypot(xx - 128, yy - 128); c[rr < 95] = wh; c[rr < 80] = (.1, .18, .42)
    c[(np.abs((yy - 128) - .6 * (xx - 128)) < 10) & (rr < 100)] = (.8, .2, .15); text(c, 250, 110, 8, 6, wh)
    c = cell(5); c[:] = wh; text(c, 40, 70, 22, 3, dk); c[20:40, 20:490] = (.8, .2, .15)
    c = cell(6); c[:] = wh; c[((xx + yy) // 40) % 2 == 0] = (.75, .12, .1); c[80:176, 100:412] = wh; text(c, 120, 100, 8, 6, dk)
    c = cell(7); c[:] = (.6, .62, .64)
    for j in range(6): text(c, 30, 30 + 35 * j, 3, 24, dk)
    img = img * (1 - .08 * (fbm(24, 24, 4) - .5))[:, :, None]
    pbr('decal', img, np.full((N, N), .5), .5, 0, None, 1)

def tex_frame():
    b = fbm(2, 256, 3) - .5; m = fbm(5, 5, 4) - .5
    seam = lines(U, 2, 1.3)
    col = rgb((.52, .53, .55)) * (1 + .15 * b + .1 * m - .5 * seam)[:, :, None]
    pbr('frame', col, .5 + .1 * b - seam, .38 + .15 * b + .1 * m, .9, 1 - .4 * seam, 2.0)

def tex_foil(name, base, metal=1.0):
    # MLI blanket: crinkled film, stitched quilting every 0.25 m, tape seams every 1 m.
    cr1 = fbm(24, 24, 5, .6); cr2 = fbm(70, 9, 3)
    h = cr1 * .7 + cr2 * .3
    quilt = np.maximum(lines(U, 8, 1.2), lines(Vv, 8, 1.2)) * (((U * N / 6).astype(int) + (Vv * N / 6).astype(int)) % 2)
    tape = np.maximum(lines(U, 2, 9), lines(Vv, 2, 9))
    col = rgb(base) * (.75 + .5 * (h - .5) + .2 * (fbm(3, 3, 3) - .5))[:, :, None]
    col = col * (1 - .35 * quilt)[:, :, None] * (1 - .1 * tape)[:, :, None] + rgb((.7, .7, .72)) * .25 * tape[:, :, None]
    pbr(name, col, h - .6 * quilt + .3 * tape, .22 + .35 * (cr2 - .5) + .2 * tape, metal, 1 - .3 * quilt, 9.0)

def tex_radiator():
    # Pumped-loop radiator panel: white silvered louvres at 25 mm, fluid riser every 0.25 m, header bars.
    lv = (Vv * 80 % 1); lou = np.clip(np.abs(lv - .5) * 2, 0, 1) ** 2
    riser = lines(U, 8, 3.5); hdr = np.maximum(lines(Vv, 1, 10), lines(U, 1, 6))
    col = rgb((.86, .87, .88)) * (.9 - .25 * lou - .35 * riser - .5 * hdr + .05 * (fbm(6, 6, 4) - .5))[:, :, None]
    pbr('radiator', col, .5 - .4 * lou + .5 * riser + .4 * hdr, .25 + .2 * lou, .3 + .5 * hdr, 1 - .3 * lou, 3.0)

def tex_hazard():
    d = (U + Vv) * 6 % 1; stripe = (d < .5) * 1.0
    wear = np.clip(fbm(40, 40, 5) - .62, 0, 1) * 3
    col = rgb((.85, .62, .08)) * stripe[:, :, None] + rgb((.06, .06, .065)) * (1 - stripe)[:, :, None]
    col = col * (1 - wear[:, :, None]) + rgb((.45, .45, .46)) * wear[:, :, None]
    pbr('hazard', col, .5 + .1 * wear, .45 + .2 * wear, .5 * wear, None, 1.5)

def tex_grate():
    g = np.maximum(lines(U, 32, 2.2), lines(Vv, 64, 1.5))
    col = rgb((.18, .185, .19)) * (.25 + .9 * g)[:, :, None]
    pbr('grate', col, g, .5 - .15 * g, .85 * g, .4 + .6 * g, 3.0)

def tex_coil():
    w = lines(Vv, 128, 2.5); m = fbm(4, 4, 4) - .5
    col = rgb((.72, .40, .24)) * (.9 + .2 * m - .4 * w)[:, :, None]
    pbr('coil', col, .5 - w, .3 + .1 * m, 1.0, 1 - .4 * w, 2.0)

def tex_pv():
    C = 6
    gap = np.maximum(lines(U, C, 2.2), lines(Vv, C, 2.2)); bus = lines(Vv, C * 3, .8) * (1 - gap)
    finger = lines(U, C * 16, .7) * .25
    tone = rng.random((C, C))[np.floor(Vv * C).astype(int) % C, np.floor(U * C).astype(int) % C]
    col = rgb((.03, .05, .13)) * (.8 + .5 * tone)[:, :, None] * (1 - gap)[:, :, None]
    col = col + rgb((.62, .64, .66)) * (.75 * bus + .2 * finger * (1 - gap) + .5 * gap)[:, :, None]
    pbr('pv', col, .5 - .4 * gap + .2 * bus, .18 + .3 * gap, .15 * (1 - gap) + .9 * gap, None, 2)

def tex_flag():
    # Sun-bleached 1969 flag: 13 stripes, canton with 50 star dots, faded almost to white.
    st = (np.floor(Vv * 13) % 2 == 0) * 1.0
    col = rgb((.72, .30, .30)) * st[:, :, None] + rgb((.86, .85, .82)) * (1 - st)[:, :, None]
    can = (U < .4) & (Vv > 6 / 13)
    sx = np.abs((U / .4 * 6 + .5) % 1 - .5); sy = np.abs(((Vv - 6 / 13) / (7 / 13) * 5 + .5) % 1 - .5)
    star = (np.hypot(sx, sy) < .18) & can
    col[can] = (.30, .34, .48); col[star] = (.85, .85, .83)
    col = col * .55 + .45 * rgb((.82, .81, .78))
    pbr('flag', col, fbm(6, 3, 3), .8, 0, None, 1)

def tex_sinter():
    # 3D-printed regolith: 12 mm bead layers (UV V runs up), lunar grey, faint tool-path banding.
    lay = (Vv * 160 % 1); bead = np.sin(lay * pi) ** .6
    def mark(col, nm, r, ao):
        col = lunar(col, .46, contrast=.6) * (.88 + .12 * bead - .05 * lines(Vv, 8, 2))[:, :, None]
        return col, bump(nm, bead * .6, 1.2), r, ao * (.85 + .15 * bead)
    scanned('sinter', 'moon_dusted_03', mark=mark)

def tex_regolith_kit():
    scanned('regolith', 'moon_01', mark=lambda c, n, r, a: (lunar(c, .37), n, r, a))
    scanned('cliff', 'rock_boulder_dry', even=.5, mark=lambda c, n, r, a: (lunar(c, .36, contrast=1.3), n, r, a))
    for i in range(1, 8):
        scanned(f'rock{i}', f'moon_rock_0{i}', mark=lambda c, n, r, a: (lunar(c, .36, contrast=1.25), n, r, a))

# ---------------------------------------------------------------- terrain + sky maps (2048, written to surfaces/moon)
def scan_n(aid, kind, n):
    img = bpy.data.images.load(polyhaven.find(aid, kind))
    if tuple(img.size) != (n, n): img.scale(n, n)
    a = np.empty(n * n * 4, np.float32); img.pixels.foreach_get(a); bpy.data.images.remove(img)
    return a.reshape(n, n, 4)[:, :, :3].astype(float)

def save_png(path, arr):
    h, w = arr.shape[:2]
    if arr.ndim == 2: arr = np.repeat(arr[:, :, None], 3, 2)
    arr = np.dstack([arr, np.ones((h, w))])
    img = bpy.data.images.new('png_tmp', w, h); img.pixels.foreach_set(np.clip(arr, 0, 1).astype(np.float32).ravel())
    img.filepath_raw = os.path.abspath(path); img.file_format = 'PNG'; img.save(); bpy.data.images.remove(img)

def fold(a, k):
    """Shrink a tileable map k times and repeat it k x k (a 2.5 m scan becomes a k*2.5 m tile)."""
    n = a.shape[0]; s = a.reshape(n // k, k, n // k, k, -1).mean((1, 3)); return np.tile(s, (k, k, 1))

def pfbm(n, c, oct=5, gain=.5):
    s = 0; a = 1; t = 0
    for _ in range(oct):
        if c > n: break
        s = s + a * vnoise(n, c, c); t += a; a *= gain; c *= 2
    return s / t

def craters(n, count, rmin, rmax, seed):
    """Periodic crater height field: bowls with raised rims and a bright ejecta halo mask."""
    r = np.random.default_rng(seed); h = np.zeros((n, n)); ej = np.zeros((n, n))
    for _ in range(count):
        R = rmin * (rmax / rmin) ** (r.random() ** 2.2); cx, cy = r.random(2) * n; W = int(R * 2.6) + 2
        xs = (np.arange(int(cx) - W, int(cx) + W)) ; ys = (np.arange(int(cy) - W, int(cy) + W))
        th = r.random() * pi; el = 1 + .45 * r.random() ** 2; dx = xs[None, :] - cx; dy = ys[:, None] - cy
        u = dx * cos(th) + dy * sin(th); v = (-dx * sin(th) + dy * cos(th)) * el
        d = np.hypot(u, v) / R * (1 + .06 * np.sin(np.arctan2(v, u) * r.integers(3, 9) + r.random() * 6))
        fresh = r.random(); sh = .12 + .3 * fresh; rimw = .12 + .25 * (1 - fresh)
        bowl = np.where(d < 1, (np.abs(d) ** (1.6 + 2 * fresh) - 1) * sh, 0) + (.06 + .16 * fresh) * np.exp(-((d - 1) / rimw) ** 2)
        if R > rmax * .5 and fresh > .5: bowl += np.where(d < .3, .08 * (1 - d / .3), 0)
        h[np.ix_(ys % n, xs % n)] += bowl * R * (.6 + .6 * r.random())
        ej[np.ix_(ys % n, xs % n)] += np.exp(-np.maximum(d - .9, 0) * 2.2) * (d > .85) * (r.random() < .5)
    return h, np.clip(ej, 0, 1)

def terrain(name, aid, k=1, target=.38, cr=None, macro=.12, contrast=1.0, extra=None):
    n = 2048
    col = fold(scan_n(aid, 'diff', n), k); nm = fold(scan_n(aid, 'nor_gl', n), k) * 2 - 1
    ro = fold(scan_n(aid, 'rough', n), k)[:, :, 0]; ao = fold(scan_n(aid, 'ao', n), k)[:, :, 0]
    col = lunar(col, target, contrast=contrast)
    mac = pfbm(n, 3, 5) - .5; col = col * (1 + macro * 2 * mac)[:, :, None]
    if cr:
        h, ej = craters(n, *cr)
        col = col * (1 - .05 * np.clip(-h / 8, 0, 1) + .06 * ej)[:, :, None]
        nm = bump(nm, h / 6, .5); ao = ao * (1 - .25 * np.clip(-h / 10, 0, 1))
    if extra: col, nm, ro, ao = extra(col, nm, ro, ao)
    nm = nm / np.linalg.norm(nm, axis=2, keepdims=True)
    save_png(f'{SURF}/{name}_albedo.png', col); save_png(f'{SURF}/{name}_normal.png', nm * .5 + .5)
    save_png(f'{SURF}/{name}_orm.png', np.dstack([ao, np.clip(ro * .3 + .68, 0, 1), np.zeros((n, n))]))
    print('TEX', name, 'mean albedo (sRGB)', round(float(col.mean()), 3))

def crater_stamp():
    n = 1024; a = (np.arange(n) + .5) / n * 2 - 1; x, y = np.meshgrid(a, a)
    th = np.arctan2(y, x); d = np.hypot(x, y) / .62 * (1 + .03 * np.sin(th * 7) + .02 * np.sin(th * 13 + 1))
    rough = pfbm(n, 16, 5) - .5
    bowl = np.where(d < 1, .22 * (d ** 2.4) - .22, 0)
    rim = .1 * np.exp(-((d - 1) / .12) ** 2) * (1 + .4 * rough)
    eject = np.where(d > 1, .06 * np.exp(-(d - 1) * 3.5) * (1 + 1.5 * rough), 0)
    floor = np.where(d < .35, .02 * (pfbm(n, 32, 4) - .5), 0)
    h = .5 + bowl + rim + eject + floor + .015 * rough
    edge = np.clip((1.55 - np.hypot(x, y)) / .4, 0, 1); h = .5 + (h - .5) * edge
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 60; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 60
    l = np.sqrt(gx * gx + gy * gy + 1)
    save_png(f'{SURF}/crater_detail_height.png', h); save_png(f'{SURF}/crater_detail_normal.png', np.dstack([-gx / l, -gy / l, 1 / l]) * .5 + .5)

def vnoise2(w, h, cx, cy, r):
    g = r.random((cy, cx)); x = np.arange(w) * cx / w; y = np.arange(h) * cy / h
    x0 = x.astype(int); y0 = y.astype(int); fx = x - x0; fy = y - y0
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy); x1 = (x0 + 1) % cx; y1 = np.minimum(y0 + 1, cy - 1)
    FX = fx[None, :]; FY = fy[:, None]
    return (g[np.ix_(y0, x0)] * (1 - FX) + g[np.ix_(y0, x1)] * FX) * (1 - FY) + (g[np.ix_(y1, x0)] * (1 - FX) + g[np.ix_(y1, x1)] * FX) * FY

def fbm2(w, h, c, oct, r):
    s = 0; a = 1; t = 0
    for _ in range(oct): s = s + a * vnoise2(w, h, c, max(2, c // 2), r); t += a; a *= .5; c *= 2
    return s / t

LAND = [  # rough continent outlines, (lon, lat)
    [(-168,66),(-162,70),(-140,70),(-125,72),(-95,72),(-80,73),(-62,66),(-56,52),(-66,45),(-70,42),(-76,35),(-81,31),(-80,25),(-83,29),(-90,30),(-97,27),(-97,22),(-92,18),(-88,21),(-87,16),(-83,10),(-79,9),(-84,9),(-86,12),(-92,15),(-105,20),(-110,24),(-112,30),(-115,30),(-118,34),(-124,40),(-124,48),(-130,55),(-140,60),(-150,60),(-158,57),(-165,60)],
    [(-120,74),(-80,82),(-65,82),(-75,74),(-95,70),(-120,72)],
    [(-73,78),(-60,82),(-30,83),(-20,75),(-22,70),(-42,60),(-50,64),(-55,70)],
    [(-80,9),(-72,12),(-62,10),(-52,5),(-50,0),(-35,-5),(-35,-10),(-39,-15),(-41,-22),(-48,-26),(-53,-34),(-58,-38),(-63,-41),(-65,-46),(-68,-52),(-72,-54),(-75,-50),(-73,-40),(-71,-30),(-70,-18),(-76,-14),(-81,-5),(-80,0),(-78,4)],
    [(-10,36),(-9,43),(-2,44),(-5,48),(2,51),(8,54),(8,57),(5,62),(14,68),(25,71),(40,68),(60,70),(70,73),(80,73),(100,77),(115,74),(140,72),(160,70),(180,68),(180,65),(170,60),(160,58),(156,51),(142,54),(140,47),(132,43),(128,39),(126,35),(122,40),(119,35),(122,30),(118,24),(110,21),(108,16),(109,12),(105,9),(100,13),(99,8),(104,1),(101,3),(98,9),(97,17),(94,16),(92,22),(87,22),(80,15),(77,8),(73,17),(70,22),(66,25),(57,25),(56,27),(50,30),(48,29),(51,24),(56,25),(59,22),(52,16),(44,12),(42,16),(35,28),(34,31),(36,36),(30,36),(27,37),(26,40),(23,40),(23,36),(20,40),(16,39),(18,40),(13,44),(12,42),(16,38),(10,44),(3,43),(0,38),(-6,36)],
    [(-180,68),(-170,66),(-180,64)],
    [(-17,21),(-17,15),(-12,8),(-8,4),(0,5),(8,4),(9,0),(13,-6),(12,-17),(15,-27),(18,-34),(26,-34),(33,-28),(35,-22),(40,-15),(40,-5),(43,0),(51,11),(43,12),(38,18),(33,28),(32,31),(20,32),(10,37),(0,36),(-6,36),(-10,30)],
    [(114,-22),(122,-18),(130,-12),(137,-12),(137,-16),(142,-11),(146,-19),(153,-26),(151,-34),(146,-39),(140,-38),(135,-34),(131,-31),(124,-33),(115,-34)],
    [(-5,50),(1,51),(-2,56),(-5,58),(-6,55)], [(-10,52),(-6,52),(-6,55),(-10,54)],
    [(130,31),(140,35),(142,40),(141,45),(139,40),(130,33)], [(44,-25),(47,-25),(50,-15),(49,-12),(44,-16)],
    [(109,1),(117,7),(119,1),(116,-4),(110,-3)], [(95,5),(106,-6),(102,-4),(95,3)], [(106,-6),(115,-8),(106,-7.5)],
    [(131,-1),(141,-3),(150,-10),(141,-9),(132,-3)], [(172,-34),(178,-38),(174,-41),(167,-46),(170,-46),(174,-41)],
    [(-24,64),(-14,64),(-15,66),(-22,66)], [(-85,22),(-74,20),(-78,22)], [(10,78),(25,80),(20,77)], [(120,18),(125,12),(122,7),(120,12)],
    [(80,10),(82,7),(80,6)], [(141,46),(143,54),(142,52)],
]

def earth_map():
    w, h = 2048, 1024; r = np.random.default_rng(7)
    lon = (np.arange(w) + .5) / w * 360 - 180; lat = 90 - (np.arange(h) + .5) / h * 180
    LO, LA = np.meshgrid(lon, lat)
    # fractal coast warp: broad bends plus fine fjord/peninsula detail
    wl = LO + 8 * (fbm2(w, h, 10, 8, r) - .5) + 4.0 * (fbm2(w, h, 48, 5, r) - .5) + 1.6 * (fbm2(w, h, 192, 3, r) - .5)
    wa = LA + 6 * (fbm2(w, h, 10, 8, r) - .5) + 3.2 * (fbm2(w, h, 48, 5, r) - .5) + 1.3 * (fbm2(w, h, 192, 3, r) - .5)
    land = np.zeros((h, w), bool)
    for P in LAND:
        P = np.array(P, float); inside = np.zeros((h, w), bool)
        for i in range(len(P)):
            x1, y1 = P[i]; x2, y2 = P[(i + 1) % len(P)]
            if y1 == y2: continue
            c = ((y1 > wa) != (y2 > wa)) & (wl < (x2 - x1) * (wa - y1) / (y2 - y1) + x1)
            inside ^= c
        land |= inside
    ant = wa < -69 + 3 * np.sin(np.radians(LO) * 3) + 2 * np.sin(np.radians(LO) * 7) + 8 * np.exp(-((LO + 62) / 8) ** 2) * (LA > -75)
    land |= ant
    landf = land.astype(float); near = low_rect(landf, 6)
    n1 = fbm2(w, h, 16, 5, r); n2 = fbm2(w, h, 48, 4, r); al = np.abs(LA)
    col = np.zeros((h, w, 3)) + rgb((.015, .055, .14)) * (.85 + .3 * n2[:, :, None])
    col = col + rgb((.03, .12, .18)) * (near * (1 - landf))[:, :, None] * .9
    green = rgb((.10, .19, .07)) * (.8 + .4 * n2[:, :, None]); boreal = rgb((.07, .11, .07)); tundra = rgb((.33, .31, .27))
    desert = rgb((.66, .52, .33)) * (.85 + .3 * n2[:, :, None])
    dz = np.clip(1 - np.abs(al - 23 + 10 * (n1 - .5)) / 13 + (n1 - .5) * 2.4, 0, 1) ** 1.5
    dz = dz * (1 - .7 * ((LO > 85) & (LO < 125) & (LA > 0)))     # monsoon Asia stays green
    lc = green * (1 - dz[:, :, None]) + desert * dz[:, :, None]
    b = np.clip((al - 50) / 8, 0, 1)[:, :, None]; lc = lc * (1 - b) + boreal * b
    t = np.clip((al - 63) / 6, 0, 1)[:, :, None]; lc = lc * (1 - t) + tundra * t
    ice = np.clip((al - 72 + 4 * (n1 - .5)) / 9, 0, 1) ** 1.5 + ant * np.clip((-wa - 66) / 6, .3, 1) + ((LO > -60) & (LO < -18) & (LA > 60)) * np.clip(.25 + 1.8 * (n2 - .5) + (wa - 64) / 14, 0, .9)
    ice = np.clip(ice, 0, 1)[:, :, None]; lc = lc * (1 - ice) + rgb((.86, .89, .92)) * ice
    col = col * (1 - landf[:, :, None]) + lc * landf[:, :, None]
    sea_ice = .8 * np.clip((al - 74) / 10 + (n1 - .5), 0, 1)[:, :, None] ** 2 * (1 - landf[:, :, None]); col = col * (1 - sea_ice) + rgb((.85, .88, .92)) * sea_ice
    # Clouds: dense ITCZ and storm tracks, clear subtropics, swirled by a warp.
    cw = fbm2(w, h, 10, 3, r) - .5
    # cyclone swirls: rotate the cloud lookup about storm centres in the mid-latitude tracks (sense flips by hemisphere)
    X0, Y0 = np.meshgrid(np.arange(w, dtype=float), np.arange(h, dtype=float)); SX, SY = X0.copy(), Y0.copy()
    for k in range(16):
        la = (r.random() * 25 + 38) * (1 if k % 2 else -1); cx = r.random() * w; cy = (90 - la) / 180 * h; rad = 40 + 50 * r.random()
        ddx = (X0 - cx + w / 2) % w - w / 2; ddy = Y0 - cy; dd = np.hypot(ddx, ddy)
        ang = 1.7 * np.exp(-(dd / rad) ** 2) * (dd / rad) ** .2 * (1 if la > 0 else -1)
        ca, sa = np.cos(ang), np.sin(ang); SX += ddx * ca - ddy * sa - ddx; SY += ddx * sa + ddy * ca - ddy
    base = fbm2(w, h, 12, 7, r)
    def samp(a): return a[np.clip(SY.astype(int), 0, h - 1), SX.astype(int) % w]
    cl = samp(base); cl2 = samp(np.roll(base, int(w * .07), 1))
    belt = .32 + .28 * np.exp(-((LA - 6) / 8) ** 2) + .32 * np.exp(-((al - 52) / 12) ** 2) - .25 * np.exp(-((al - 24) / 8) ** 2) + .1 * np.clip((al - 60) / 15, 0, 1)
    cloud = np.clip((cl * .6 + cl2 * .4 + belt * .8 + .35 * cw - .9) * 2.4, 0, 1) ** 1.2
    wisp = np.clip((fbm2(w, h, 64, 4, r) - .5) * 3, 0, 1) * np.clip(belt, 0, 1)
    cloud = np.clip(cloud + .35 * samp(wisp), 0, 1)[:, :, None] * .92
    col = col * (1 - cloud) + rgb((.93, .94, .96)) * cloud
    save_png(f'{SURF}/earth_albedo.png', col[::-1])

def low_rect(a, px):
    k = np.exp(-(np.fft.fftfreq(a.shape[1])[None, :] ** 2 + np.fft.fftfreq(a.shape[0])[:, None] ** 2 * 4) * 2 * (pi * px) ** 2)
    return np.real(np.fft.ifft2(np.fft.fft2(a) * k))

def star_map():
    n = 2048; r = np.random.default_rng(11); img = np.zeros((n, n, 3))
    u = (np.arange(n) + .5) / n; UU, VV = np.meshgrid(u, u)
    c = .5 + .07 * np.sin(UU * tau) + .03 * np.sin(UU * 2 * tau + 1)
    band = np.exp(-((VV - c) / .09) ** 2)
    neb = pfbm(n, 6, 6) ; dust = np.clip((pfbm(n, 12, 5) - .48) * 4, 0, 1)
    mw = band * (.4 + .9 * neb) * (1 - .8 * dust * np.exp(-((VV - c) / .03) ** 2))
    img += mw[:, :, None] * rgb((.050, .047, .044))
    # Stars: density follows the band; power-law brightness, black-body tints.
    cnt = 26000; xs = r.random(cnt * 2) * n; ys = r.random(cnt * 2) * n
    keep = r.random(cnt * 2) < .35 + .65 * band[ys.astype(int), xs.astype(int)]; xs, ys = xs[keep][:cnt], ys[keep][:cnt]
    mag = r.random(len(xs)) ** 7 * 1.0 + .03
    tint = np.array([(1, .78, .58), (1, .9, .78), (1, 1, 1), (.82, .88, 1), (.7, .8, 1)])[r.integers(0, 5, len(xs))]
    for x, y, m, t in zip(xs, ys, mag, tint):
        ix, iy = int(x), int(y)
        if m > .25:
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    img[(iy + dy) % n, (ix + dx) % n] += t * m * (.35 if dx or dy else 1) * (.5 if dx and dy else 1)
        else: img[iy, ix] += t * m
    save_png(f'{SURF}/stars.png', np.clip(img, 0, 1))

def make_maps():
    os.makedirs(SURF, exist_ok=True)
    terrain('regolith_fine', 'moon_01', 1, .38, (9, 5, 40, 1))
    terrain('regolith_tracks', 'moon_track_01', 1, .37)
    terrain('regolith_rocky', 'moon_meteor_02', 1, .36, (30, 6, 60, 2), contrast=1.2)
    terrain('mare_basalt', 'moon_04', 1, .32, (40, 5, 90, 3), macro=.08)
    terrain('highland', 'moon_dusted_03', 4, .42, (160, 4, 200, 4), macro=.15, contrast=1.1)
    crater_stamp(); earth_map(); star_map()

# ---------------------------------------------------------------- materials
DUSTY = {'ceramic_white', 'metal_white', 'foil_gold', 'foil_silver', 'ceramic_radiator'}
def make_materials():
    for f in (tex_decal, tex_frame, tex_radiator, tex_hazard, tex_grate, tex_coil, tex_pv, tex_flag, tex_sinter, tex_regolith_kit): f()
    tex_panel('white', (.86, .86, .84)); tex_panel('mwhite', (.82, .83, .84), (4, 4), .32, .12, .15); tex_panel('dark', (.07, .075, .08), (2, 2), .4, .8, .1)
    tex_foil('gold', (.86, .60, .22), .55); tex_foil('silver', (.80, .80, .82), .45)
    material('metal_frame', 'frame', ts=2.0)
    material('metal_white', 'mwhite', ts=3.0, vcol=True)
    material('metal_dark', 'dark', ts=2.0)
    material('metal_grate', 'grate', ts=1.0)
    material('metal_hazard', 'hazard', ts=1.5)
    material('metal_coil', 'coil', ts=1.0)
    material('ceramic_white', 'white', ts=6.0, vcol=True)
    material('ceramic_sinter', 'sinter', ts=2.0)
    material('ceramic_radiator', 'radiator', ts=3.0, vcol=True, two=True)
    material('ceramic_flag', 'flag', ts=1.0, two=True)
    material('regolith_cover', 'regolith', ts=2.5)
    material('rock_crater', 'cliff', ts=6.0)
    for i in range(1, 8): material(f'rock_moon_{i}', f'rock{i}')
    material('solar_pv', 'pv', ts=1.0, two=True)
    material('metal_reflector', color=(.80, .81, .82), rough=.3, metal=.35, two=True)
    material('foliage_crop', color=(.12, .32, .08), rough=.7)
    material('ceramic_decal', 'decal', ts=1.0)
    material('foil_gold', 'gold', ts=1.0, vcol=True, two=True)
    material('foil_silver', 'silver', ts=1.0, vcol=True, two=True)
    for g, c, a in (('glass_tube', (.86, .92, .95), .10), ('glass_dome', (.80, .90, .95), .22),
                    ('glass_grow', (.88, .86, .95), .26), ('glass_vitrine', (.90, .94, .96), .07)):
        material(g, color=c, rough=.03, alpha=a, two=True)
    material('emit_strip', color=(.8, .9, 1), emit=(.80, .92, 1), estr=6)
    material('emit_kerb', color=(.8, .9, 1), emit=(.6, .85, 1), estr=4)
    material('emit_airlock', color=(.9, .6, .2), emit=(1, .55, .12), estr=8)
    material('emit_banner', color=(.9, .9, .9), emit=(1, 1, 1), estr=1.5)
    material('emit_grow', color=(.8, .5, .8), emit=(1, .42, .78), estr=4)
    material('emit_window', color=(.8, .7, .5), emit=(1, .82, .58), estr=3)
    material('emit_beacon', color=(.9, .2, .1), emit=(1, .12, .05), estr=10)

# ---------------------------------------------------------------- materials
MAT = {}; TS = {}
def _gltf_out():
    g = bpy.data.node_groups.get('glTF Material Output')
    if not g:
        g = bpy.data.node_groups.new('glTF Material Output', 'ShaderNodeTree')
        g.interface.new_socket('Occlusion', in_out='INPUT', socket_type='NodeSocketFloat')
    return g

def material(name, tex=None, color=(.8, .8, .8), rough=.5, metal=0.0, emit=None, estr=1.0, ts=2.0,
             two=False, alpha=1.0, atex=None, mask=False, albedo_only=False, vcol=False):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = (*color, 1); b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal; b.inputs['Alpha'].default_value = alpha
    m.use_backface_culling = not two
    def img(n, x, y):
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images[n]; t.location = (x, y); return t
    if tex:
        t = img(tex + '_a', -700, 300); nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
        if vcol:    # albedo times the mesh's 'Col' attribute (exported as COLOR_0)
            mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1
            ca = nt.nodes.new('ShaderNodeVertexColor'); ca.layer_name = 'Col'
            nt.links.new(t.outputs['Color'], mx.inputs[6]); nt.links.new(ca.outputs['Color'], mx.inputs[7]); nt.links.new(mx.outputs[2], b.inputs['Base Color'])
        if not albedo_only:
            nm = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(img(tex + '_n', -900, -300).outputs['Color'], nm.inputs['Color'])
            nt.links.new(nm.outputs['Normal'], b.inputs['Normal'])
            sep = nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(img(tex + '_orm', -900, 0).outputs['Color'], sep.inputs['Color'])
            nt.links.new(sep.outputs['Green'], b.inputs['Roughness']); nt.links.new(sep.outputs['Blue'], b.inputs['Metallic'])
            go = nt.nodes.new('ShaderNodeGroup'); go.node_tree = _gltf_out(); nt.links.new(sep.outputs['Red'], go.inputs['Occlusion'])
    if atex:
        t = img(atex, -700, 300); nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
        if mask:
            r = nt.nodes.new('ShaderNodeMath'); r.operation = 'ROUND'
            nt.links.new(t.outputs['Alpha'], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs['Alpha'])
        else:
            nt.links.new(t.outputs['Alpha'], b.inputs['Alpha'])
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1); b.inputs['Emission Strength'].default_value = estr
    if alpha < 1 or atex:
        try: m.surface_render_method = 'BLENDED'
        except Exception: pass
    MAT[name] = m; TS[name] = ts


# ---------------------------------------------------------------- mesh builder
V = []; F = []; FM = []; FU = []; FP = []; _pid = [0]; STATS = {}
def newpid(): _pid[0] += 1; return _pid[0]
def face(pts, m, uv=None, pid=None):
    k = len(V); V.extend(Vector(p) for p in pts)
    F.append(tuple(range(k, k + len(pts)))); FM.append(m); FU.append(uv); FP.append(pid)

def poly(pts, m, out):
    """A planar-mapped face wound to look along `out`."""
    P = [Vector(p) for p in pts]; n = Vector()
    for i in range(1, len(P) - 1): n += (P[i] - P[0]).cross(P[i + 1] - P[0])
    face(P if n.dot(Vector(out)) > 0 else P[::-1], m)

def grid(rows, m, close=True, caps=(1, 1), orient=True, flip=False, swap=False, uvk=(1, 1)):
    """Quads between consecutive rows (rings). UV: U along the rows axis, V around, in metres / tile size.
    orient=True fixes winding to face away from the part centroid; otherwise winding is as authored."""
    ts = TS.get(m, 2.0); rows = [[Vector(p) for p in r] for r in rows]; n = len(rows[0])
    pid = newpid() if orient else None
    al = [0.0]
    for j in range(1, len(rows)):
        al.append(al[-1] + sum((rows[j][i] - rows[j - 1][i]).length for i in range(n)) / n)
    pe = []
    for r in rows:
        p = [0.0]
        for i in range(n): p.append(p[-1] + (r[(i + 1) % n] - r[i]).length)
        pe.append(p)
    def uv(j, i):
        a, b = al[j] / ts * uvk[0], pe[j][i] / ts * uvk[1]
        return (b, a) if swap else (a, b)
    for j in range(len(rows) - 1):
        for i in range(n if close else n - 1):
            i2 = (i + 1) % n
            pts = [rows[j][i], rows[j][i2], rows[j + 1][i2], rows[j + 1][i]]
            uvs = [uv(j, i), uv(j, i + 1), uv(j + 1, i + 1), uv(j + 1, i)]
            if flip: pts.reverse(); uvs.reverse()
            face(pts, m, uvs, pid)
    if close:
        for k, r in ((0, rows[0]), (1, rows[-1])):
            if caps[k] and max((p - r[0]).length for p in r) > 1e-5: face(r, m, None, pid)

def frames(path, up=Y, closed=False):
    P = [Vector(p) for p in path]; n = len(P); fr = []
    for i in range(n):
        a = P[(i - 1) % n] if (closed or i > 0) else P[i]; b = P[(i + 1) % n] if (closed or i < n - 1) else P[i]
        t = (b - a).normalized(); s = t.cross(up)
        if s.length < 1e-4: s = t.cross(X if abs(t.x) < .9 else Z)
        s.normalize(); fr.append((P[i], s, s.cross(t)))
    return fr

def sweep(path, sec, m, up=Y, scale=None, caps=(1, 1), closed=False, **kw):
    """Loft section sec [(a,b)] along path; a runs along side = tangent x up, b along side x tangent."""
    rows = []
    for i, (p, s, u) in enumerate(frames(path, up, closed)):
        k = scale[i] if scale else 1; kx, ky = k if isinstance(k, tuple) else (k, k)
        rows.append([p + s * a * kx + u * b * ky for a, b in sec])
    if closed: rows.append(rows[0])
    grid(rows, m, True, (0, 0) if closed else caps, **kw)

def circ(r=1, n=8, r2=None): return [(r * cos(tau * i / n), (r2 or r) * sin(tau * i / n)) for i in range(n)]
def rect(w, h, c=0):
    w /= 2; h /= 2
    if not c: return [(-w, -h), (w, -h), (w, h), (-w, h)]
    return [(-w + c, -h), (w - c, -h), (w, -h + c), (w, h - c), (w - c, h), (-w + c, h), (-w, h - c), (-w, -h + c)]
def tube(a, b, r, m, n=8, r2=None, up=Y, caps=(1, 1), **kw):
    sweep([a, b], circ(1, n), m, up, scale=[r, r if r2 is None else r2], caps=caps, **kw)
def beam(a, b, w, h, m, up=Y, c=0, caps=(1, 1), **kw): sweep([a, b], rect(w, h, c), m, up, caps=caps, **kw)
def box(cx, cy, cz, w, h, d, m, ry=0.0):
    c, s = cos(ry), sin(ry); pid = newpid()
    P = [Vector((cx + a * w / 2 * c + b * d / 2 * s, cy + e * h / 2, cz - a * w / 2 * s + b * d / 2 * c))
         for e in (-1, 1) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for q in ((0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
        face([P[i] for i in q], m, None, pid)
def lathe(prof, m, n=24, cx=0.0, cz=0.0, caps=(1, 1), a0=0.0, a1=tau, **kw):
    full = abs(a1 - a0 - tau) < 1e-6; k = n if full else n + 1
    grid([[(cx + r * cos(a0 + (a1 - a0) * i / n), y, cz + r * sin(a0 + (a1 - a0) * i / n)) for i in range(k)] for r, y in prof], m, full, caps, **kw)
def cr(pts, k=4):
    """Catmull-Rom resample of tuples of any dimension."""
    P = [np.array(p, float) for p in pts]; P = [2 * P[0] - P[1]] + P + [2 * P[-1] - P[-2]]; out = []
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1:i + 3]
        for j in range(k):
            t = j / k
            out.append(.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    out.append(P[-2]); return out
def bolts(c, r, n, m='steel_alloy', size=.035, h=.04, a0=0.0):
    """Ring of hex bolt heads around a vertical axis at c, heads pointing up."""
    for i in range(n):
        a = a0 + tau * i / n; p = Vector(c) + Vector((r * cos(a), 0, r * sin(a)))
        tube(p, p + Vector((0, h, 0)), size, m, 6, caps=(0, 1))

def mark(): return (len(V), len(F))
def copy(mk, M, flip=None, end=None):
    v0, f0 = mk; v1, f1 = end or (len(V), len(F)); off = len(V) - v0
    flip = M.determinant() < 0 if flip is None else flip; remap = {}
    V.extend(M @ V[i] for i in range(v0, v1))
    for j in range(f0, f1):
        f = tuple(i + off for i in F[j]); uv = FU[j]
        if flip: f = f[::-1]; uv = uv[::-1] if uv else None
        p = FP[j]
        if p is not None: p = remap.setdefault(p, newpid())
        F.append(f); FM.append(FM[j]); FU.append(uv); FP.append(p)
def xform(mk, M):
    for i in range(mk[0], len(V)): V[i] = M @ V[i]
    if M.determinant() < 0:
        for j in range(mk[1], len(F)): F[j] = F[j][::-1]; FU[j] = FU[j][::-1] if FU[j] else None
def spin(mk, n, c=(0, 0, 0), axis='Y', a=tau):
    end = (len(V), len(F)); T = Matrix.Translation(c)
    for k in range(1, n): copy(mk, T @ Matrix.Rotation(a * k / n, 4, axis) @ T.inverted(), end=end)
def mirror(mk, axis=0):
    d = [1, 1, 1, 1]; d[axis] = -1; copy(mk, Matrix.Diagonal(d))
def TR(x=0, y=0, z=0): return Matrix.Translation((x, y, z))
def RX(a): return Matrix.Rotation(a, 4, 'X')
def RY(a): return Matrix.Rotation(a, 4, 'Y')
def RZ(a): return Matrix.Rotation(a, 4, 'Z')

def clear(): V.clear(); F.clear(); FM.clear(); FU.clear(); FP.clear()

def emit(name, angle=38, shade=None):
    """shade(position, normal, material name) -> rgb bakes a 'Col' corner attribute that multiplies the albedo."""
    # Orient each part outward from its centroid.
    parts = {}
    for j, p in enumerate(FP):
        if p is not None: parts.setdefault(p, []).append(j)
    for js in parts.values():
        ids = [i for j in js for i in F[j]]; c = sum((V[i] for i in ids), Vector()) / len(ids); vol = 0.0
        for j in js:
            f = F[j]; a = V[f[0]] - c
            for k in range(1, len(f) - 1): vol += a.dot((V[f[k]] - c).cross(V[f[k + 1]] - c))
        if vol < 0:
            for j in js: F[j] = F[j][::-1]; FU[j] = FU[j][::-1] if FU[j] else None
    me = bpy.data.meshes.new(name); me.from_pydata([(v.x, -v.z, v.y) for v in V], [], F); me.update()
    slots = list(dict.fromkeys(FM))
    for m in slots: me.materials.append(MAT[m])
    uvl = me.uv_layers.new(name='UVMap').data
    for p, m, uv, f in zip(me.polygons, FM, FU, F):
        p.material_index = slots.index(m)
        if uv is None:
            ts = TS.get(m, 2.0); nx, nz, ny = p.normal; ax, ay, az = abs(nx), abs(ny), abs(nz)
            if ay >= ax and ay >= az: uv = [(V[i].x / ts, V[i].z / ts) for i in f]
            elif ax >= az: uv = [(V[i].z / ts, V[i].y / ts) for i in f]
            else: uv = [(V[i].x / ts, V[i].y / ts) for i in f]
        for li, u in zip(p.loop_indices, uv): uvl[li].uv = u
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-4)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    bm.to_mesh(me); bm.free()
    me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    me.set_sharp_from_angle(angle=radians(angle)); me.update()
    shade = shade or dust
    if shade:
        ca = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER').data
        for p in me.polygons:
            n = Vector((p.normal.x, p.normal.z, -p.normal.y)); mn = me.materials[p.material_index].name
            for li in p.loop_indices:
                c = me.vertices[me.loops[li].vertex_index].co; ca[li].color = (*shade(Vector((c.x, c.z, -c.y)), n, mn), 1)
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    STATS[name] = sum(len(p.vertices) - 2 for p in me.polygons)
    clear(); return ob

OBJECTS = []
def obj(fn):
    OBJECTS.append(fn); return fn


# ---------------------------------------------------------------- shared shapes
FR, MW, MD, MG, HZ, MC = 'metal_frame', 'metal_white', 'metal_dark', 'metal_grate', 'metal_hazard', 'metal_coil'
CW, CS, CRD, RG, PV, FG, FS = 'ceramic_white', 'ceramic_sinter', 'ceramic_radiator', 'regolith_cover', 'solar_pv', 'foil_gold', 'foil_silver'
GT, GD, GG, GV = 'glass_tube', 'glass_dome', 'glass_grow', 'glass_vitrine'
ES, EK, EA, EW, EB, EG = 'emit_strip', 'emit_kerb', 'emit_airlock', 'emit_window', 'emit_beacon', 'emit_grow'

def dust(p, n, m):
    """Regolith dust low and on undersides, broad grime gradient, per-panel tone (multiplies albedo via COLOR_0)."""
    if m not in DUSTY: return (1, 1, 1)
    k = min(1, max(0, 1 - p.y / 2.6)) ** 1.6 * .55 + max(0, -n.y) * .15 + max(0, n.y) * .12 + .12 * max(0, 1 - p.y / 14)
    k += .06 * (sin(p.x * 1.7 + p.z * .9) * sin(p.z * 2.3 - p.x * .4))
    k = min(.7, max(0, k)); d = (.56, .55, .53)
    h = ((int(floor(p.x / 1.4)) * 73856093) ^ (int(floor(p.y / 1.4)) * 19349663) ^ (int(floor(p.z / 1.4)) * 83492791)) & 1023
    t = .94 + .08 * h / 1023
    return tuple(t * (1 - k * (1 - c)) for c in d)

def lin(n, a=0.0, b=1.0): return [a + (b - a) * i / n for i in range(n + 1)]

def resample(P, M, closed=True):
    P = np.asarray(P, float)
    if closed:
        lo = P[:, 1].min(); idx = np.argmin(np.abs(P[:, 0]) + 50 * (P[:, 1] > lo + .5)); P = np.roll(P, -idx, 0)
        Q = np.vstack([P, P[:1]])
    else: Q = P
    d = np.r_[0, np.cumsum(np.hypot(*np.diff(Q, axis=0).T))]
    t = np.linspace(0, d[-1], M + (0 if closed else 1), endpoint=not closed)
    return [(float(np.interp(s, d, Q[:, 0])), float(np.interp(s, d, Q[:, 1]))) for s in t]

TA, TB = 16.5, 16.0          # tube superellipse half-width / height (exponent 3): clear 26 x 12 m box fits with margin
def se(th):
    c, s = np.cos(th), np.sin(th)
    return TA * np.sign(c) * np.abs(c) ** (2 / 3), TB * np.sign(s) * np.abs(s) ** (2 / 3)

def offset(x, y, off, closed):
    if closed: tx = np.roll(x, -1) - np.roll(x, 1); ty = np.roll(y, -1) - np.roll(y, 1)
    else: tx = np.gradient(x); ty = np.gradient(y)
    l = np.hypot(tx, ty) + 1e-9
    return x + ty / l * off, y - tx / l * off

def arc(y0, k, off=0.0):
    """Tube arc from the right wall (y=y0) over the crown to the left wall; k segments of equal length."""
    th0 = asin(min(1, (y0 / TB) ** 1.5)) if y0 >= 0 else -asin(min(1, (-y0 / TB) ** 1.5))
    x, y = se(np.linspace(th0, pi - th0, 900)); x, y = offset(x, y, off, False)
    return resample(np.c_[x, y], k, closed=False)

def belly_pts(n=60, xl=None, y0=-1.4, depth=2.2):
    xl = xl or float(se(-asin((1.4 / TB) ** 1.5))[0])
    ph = np.linspace(pi, tau, n)[1:-1]; return np.c_[xl * np.cos(ph), y0 + depth * np.sin(ph)]

def ring(off, M):
    """Closed tube outline (arc + under-deck belly), offset outward by off, M points from bottom centre, CCW."""
    th0 = -asin((1.4 / TB) ** 1.5); x, y = se(np.linspace(th0, pi - th0, 900))
    P = np.vstack([np.c_[x, y], belly_pts()]); x, y = offset(P[:, 0], P[:, 1], off, True)
    return resample(np.c_[x, y], M)

def opening(M, off=-.5, floor=-.3):
    x, y = se(np.linspace(0, pi, 900)); x, y = offset(x, y, off, False)
    keep = y >= floor; x, y = x[keep], y[keep]
    bx = np.linspace(x[-1], x[0], 40)[1:-1]
    return resample(np.vstack([np.c_[x, y], np.c_[bx, np.full_like(bx, floor)]]), M)

def shell(rows, m, out=True, c=(0, 6), closed=True):
    """Quads between rings, each wound to face away from (out) or towards the axis through c along Z."""
    n = len(rows[0])
    for j in range(len(rows) - 1):
        for i in range(n if closed else n - 1):
            q = [Vector(rows[j][i]), Vector(rows[j][(i + 1) % n]), Vector(rows[j + 1][(i + 1) % n]), Vector(rows[j + 1][i])]
            nn = (q[1] - q[0]).cross(q[3] - q[0]); mid = sum(q, Vector()) / 4; rad = Vector((mid.x - c[0], mid.y - c[1], 0))
            if (nn.dot(rad) > 0) != out: q.reverse()
            face(q, m)

def annulus(o, i, m, nz):
    n = len(o)
    for k in range(n):
        q = [Vector(o[k]), Vector(o[(k + 1) % n]), Vector(i[(k + 1) % n]), Vector(i[k])]
        if ((q[1] - q[0]).cross(q[3] - q[0])).z * nz < 0: q.reverse()
        face(q, m)

def at(pts, z, s=1.0, cy=0.0): return [(x * s, cy + (y - cy) * s, z) for x, y in pts]

def disc(c, r, m, n=16, axis='Y', h=.1, caps=(1, 1)):
    c = Vector(c); d = {'Y': Y, 'X': X, 'Z': Z}[axis] * h / 2
    tube(c - d, c + d, r, m, n, up=Z if axis == 'Y' else Y, caps=caps)

def sphere(c, r, m, n=16, k=8):
    lathe([(r * sin(pi * i / k) + 1e-4 * (i in (0, k)), c[1] - r * cos(pi * i / k)) for i in range(k + 1)], m, n, cx=c[0], cz=c[2])

def wheel(c, r, w, m=MD, n=16, tread=True):
    c = Vector(c)
    tube(c - X * w / 2, c + X * w / 2, r, m, n, up=Y)
    tube(c - X * (w / 2 + .05), c + X * (w / 2 + .05), r * .55, FR, 8, up=Y)
    if tread:
        for i in range(n):
            a = tau * (i + .5) / n; p = c + Vector((0, r * cos(a), r * sin(a)))
            box(p.x, p.y, p.z, w * .9, .08, .08, MD)

def radiator_wing(p0, along, up, L, H, m=CRD, t=.08, ribs=6):
    """Flat louvred radiator panel from p0, L along `along`, H along `up`, with header and riser pipes."""
    p0 = Vector(p0); a = Vector(along).normalized(); u = Vector(up).normalized(); nrm = a.cross(u)
    P = [p0, p0 + a * L, p0 + a * L + u * H, p0 + u * H]
    for s in (1, -1): poly([p + nrm * t / 2 * s for p in P], m, nrm * s)
    for e in ((0, 1), (2, 3)): tube(P[e[0]], P[e[1]], .09, MD, 6)
    for k in lin(ribs): tube(p0 + a * L * k, p0 + a * L * k + u * H, .045, FR, 4, caps=(0, 0))

# ---------------------------------------------------------------- pressurised tunnel set
SILL = 1.3
@obj
def Tube():
    # 12 m glass pressure tunnel. Diagrid of slim titanium members over a single glass skin, ceramic sills with a
    # floor-edge light line, an under-deck ceramic belly and a cradle that the pylon saddle grips.
    K = 16; A0 = arc(SILL, K); G = arc(SILL, K, .2); zs = [-6, -3, 0, 3, 6]
    grid([[(x, y, z) for x, y in G] for z in (-6, 6)], GT, close=False, orient=False)
    def node(i, z):
        x, y = A0[i]; return Vector((x, y, z))
    def nrm(i):
        x, y = A0[min(i + 1, K)]; x2, y2 = A0[max(i - 1, 0)]; return Vector((y - y2, x2 - x, 0)).normalized()
    for k in range(4):
        for i in range(k % 2, K + 1, 2):
            for j in (i - 1, i + 1):
                if 0 <= j <= K:
                    sweep([node(i, zs[k]), node(j, zs[k + 1])], rect(.11, .26), FR, up=(nrm(i) + nrm(j)).normalized(), caps=(0, 0))
        for i in range(k % 2, K + 1, 2):
            p = node(i, zs[k]); n = nrm(i); tube(p - n * .18, p + n * .24, .15, FR, 4, up=Z, caps=(0, 1))
    for s in (1, -1):
        x0 = s * A0[0][0] if s > 0 else A0[-1][0]
        beam((x0, SILL, -6), (x0, SILL, 6), .3, .3, FR, caps=(0, 0))
        box(x0 + s * .05, -.1, 0, .7, 2.8, 12, CW)
        box(x0 - s * .37, .75, 0, .05, .12, 12, ES)
        box(x0 - s * .36, .95, 0, .06, .05, 12, MD)
    B = [(float(x), float(y)) for x, y in belly_pts(14)]
    xl = abs(B[0][0]); B = [(xl, -1.4)] + B + [(-xl, -1.4)]
    shell([at(B, -6), at(B, 6)], CW, out=True, c=(0, -1), closed=False)
    for s in (1, -1):
        beam((s * 5.5, -3.55, -6), (s * 5.5, -3.55, 6), .5, .7, MD, caps=(0, 0))
        beam((s * 9.5, -2.9, -6), (s * 9.5, -2.9, 6), .12, .12, MG, caps=(0, 0))      # cable tray
    sweep([(x, y - .35, 0) for x, y in B[2:-2]], rect(.4, .6), MW, up=Z)
    return emit('Tube')

@obj
def TubeRib():
    # Heavier pressure ring every 48 m: box-section titanium hoop, inner light ring, flange plates and bolts.
    R = ring(.35, 40)
    sweep([(x, y, 0) for x, y in R], rect(1.0, 1.4), MW, up=Z, closed=True)
    sweep([(x, y, 0) for x, y in ring(-.3, 40)], rect(.35, .7), MD, up=Z, closed=True)
    A1 = arc(SILL + .4, 24, -.52)
    sweep([(x, y, 0) for x, y in A1], rect(.06, .22), ES, up=Z, caps=(0, 0))
    for x, y in R[::4]:
        p = Vector((x, y, 0)); n = Vector((x, y - 6, 0)).normalized()
        box(p.x + n.x * .55, p.y + n.y * .55, 0, .5, .5, 1.9, FR)
    for s in (1, -1): box(s * 5.5, -4.2, 0, 2.2, .7, 2.2, MD)
    return emit('TubeRib', 50)

@obj
def TubeFloor():
    # Inside the tube: deck slab underside, kerbs with light lines, service walkways on grating, cable trays, rails.
    box(0, -.55, 0, 22.8, 1.06, 12, CS)
    for s in (1, -1):
        box(s * 11.8, .19, 0, .8, .38, 12, CW)
        box(s * 11.41, .22, 0, .02, .06, 12, EK)
        box(s * 14.1, .14, 0, 3.8, .08, 12, MG)
        box(s * 14.1, -.6, 0, 3.8, 1.4, 12, MD)
        for z in (-4, 0, 4): box(s * 14.1, .05, z, 3.6, .1, .12, FR)
        beam((s * 13.0, -.15, -6), (s * 13.0, -.15, 6), .5, .18, MG, caps=(0, 0))
        tube((s * 15.6, 1.05, -6), (s * 15.6, 1.05, 6), .04, FR, 6, caps=(0, 0))
        for z in (-6, -3, 0, 3): tube((s * 15.6, .18, z), (s * 15.6, 1.05, z), .03, FR, 4, caps=(0, 0))
        for k, y in enumerate((-.25, -.55, -.85)): tube((s * 15.2, y, -6), (s * 15.2, y, 6), .07 + .02 * k, (MC, MW, MD)[k], 6, caps=(0, 0))
    return emit('TubeFloor')

@obj
def Airlock():
    # Tube end facing -Z: tapering ceramic cowl from the tube (z=+6) to a heavy titanium collar (z=-4..-6.5)
    # holding a 16-leaf iris door retracted into the frame. Hazard chevrons on the reveal, amber beacons.
    M = 48; O0 = ring(.2, M); OP = opening(M)
    cow = [at(O0, 6), at(O0, 2, 1.06, 6), at(O0, -2, 1.14, 6), at(O0, -4, 1.18, 6)]
    shell(cow, CW, out=True)
    O1 = ring(.2, 28)
    for z, k in ((5.6, 1.0), (1.6, 1.065), (-2.2, 1.145)):
        sweep([(x, y, z) for x, y, _ in at(O1, z, k + .012, 6)], rect(.25, .5), FR, up=Z, closed=True)
    shell([at(O0, -4, 1.18, 6), at(O0, -4, 1.24, 6), at(O0, -6.5, 1.24, 6)], MW, out=True)
    annulus(at(O0, -6.5, 1.24, 6), at(OP, -6.5), MW, -1)
    shell([at(OP, -6.5), at(OP, -5.6)], HZ, out=False)
    shell([at(OP, -5.6), at(OP, -5.5, 1.0)], EA, out=False)
    shell([at(OP, -5.5), at(OP, -4)], MD, out=False)
    IN = ring(-.4, M)
    shell([at(OP, -4), at(IN, 0), at(IN, 6)], MW, out=False)
    # iris leaves: 16 overlapping blades parked in the collar, edges proud of the reveal
    for i in range(16):
        a = OP[i * M // 16]; b = OP[((i + 1) * M // 16) % M]
        pa = Vector((a[0], a[1], -5.0)); pb = Vector((b[0], b[1], -5.0)); c = Vector((0, 6, -5.0))
        oa = pa + (pa - c).normalized() * .35; ob = pb + (pb - c).normalized() * .35
        if a[1] < 0 and b[1] < 0: continue
        poly([oa, ob, ob + Vector((0, 0, .5)), oa + Vector((0, 0, .5))], MD, (0, 0, -1))
        mid = (pa + pb) / 2; tip = mid + (c - mid).normalized() * 1.1
        poly([pa + Vector((0, 0, -.05)), pb + Vector((0, 0, -.05)), tip + Vector((0, 0, -.05))], MW if i % 2 else FR, (0, 0, -1))
    # hazard chevron band framing the mouth, amber seal line, beacons
    annulus([(x, y, -6.53) for x, y, _ in at(opening(M, .7, -.3), 0)], [(x, y, -6.53) for x, y, _ in at(OP, 0)], HZ, -1)
    for s in (1, -1):
        box(s * 15.4, .6, -6.6, .5, 1.2, .2, EA)
        box(s * 19.2, 4.0, -6.0, 1.2, 8, 1.6, MD)
        tube((s * 19.2, 8, -6), (s * 19.2, 9.2, -6), .25, EB, 8)
    box(0, 19.6, -6.0, 3.0, .6, 1.4, MD); tube((0, 19.9, -6), (0, 21, -6), .25, EB, 8)
    beam((-20, -4.2, -5), (20, -4.2, -5), 1.0, 1.0, MD)
    # pressure seal ring proud of the collar, bolted; hazard bands on the towers; floods and stencils
    O2 = ring(.2, 32)
    sweep([(x, y, -6.75) for x, y, _ in at(O2, 0, 1.2, 6)], rect(.5, .35), FR, up=Z, closed=True)
    for x, y, _ in at(O2, 0, 1.2, 6)[::2]: tube((x, y, -6.9), (x, y, -7.05), .09, MD, 6, up=Y)
    for s in (1, -1):
        box(s * 19.2, 1.2, -6.0, 1.3, 1.6, 1.7, HZ); box(s * 19.2, 7.2, -6.0, 1.3, .5, 1.7, HZ)
        flood((s * 19.2, 9.6, -6.6), (-s * .3, 0, -1), .45, 1.4); flood((s * 12, 17.5, -6.9), (0, 0, -1), .7, 1.4)
        label((s * 17.2, 3.5, -6.98), (0, 0, -1), 3.2, 1.6, 1 if s > 0 else 5)
    label((0, 18.6, -6.95), (0, 0, -1), 4.0, 2.0, 3)
    return emit('Airlock', 50)

@obj
def TubePylon():
    # Saddle that grips the tube cradle rails (y=-3.9) and drops to a 1.8 m socket at y=-8.5, where TubePylonShaft starts.
    for s in (1, -1):
        arm = [(s * 5.5, -3.9, 0), (s * 4.2, -5.4, 0), (s * 1.6, -7.4, 0), (s * .5, -8.2, 0)]
        sweep(arm, circ(1, 10), CW, up=Z, scale=[(.55, .7), (.5, .65), (.55, .62), (.7, .7)])
        box(s * 5.5, -3.95, 0, 1.8, .3, 2.0, FR)
    lathe([(.9, -8.5), (.98, -8.5), (.98, -7.9), (.7, -7.4), (.0, -7.3)], MW, 20)
    lathe([(.99, -8.3), (1.0, -8.3), (1.0, -8.18), (.99, -8.18)], ES, 20, caps=(0, 0))
    beam((-5.5, -3.9, 0), (5.5, -3.9, 0), .5, .4, MD)
    return emit('TubePylon', 45)

@obj
def TubePylonShaft():
    # 1 m unit (top y=0, bottom y=-1): fluted sintered-regolith column r 0.9; stack or scale in Y.
    n = 24
    rows = [[(r * (1 - .04 * (i % 2)) * cos(tau * i / n), y, r * (1 - .04 * (i % 2)) * sin(tau * i / n)) for i in range(n)] for r, y in ((.9, 0), (.9, -1))]
    grid(rows, CS, caps=(0, 0))
    return emit('TubePylonShaft', 20)

@obj
def TubeFoot():
    # Origin at ground centre: sintered spread footing sunk 0.4 m, conical collar up to the shaft (r 0.9 at y=1.5).
    box(0, .1, 0, 5, 1.0, 5, CS)
    lathe([(2.0, .6), (1.5, 1.1), (.92, 1.5), (.0, 1.5)], CS, 24)
    for sx in (1, -1):
        for sz in (1, -1): tube((sx * 2.0, .6, sz * 2.0), (sx * 2.0, .78, sz * 2.0), .12, FR, 6, caps=(0, 1))
    return emit('TubeFoot')

# ---------------------------------------------------------------- open-surface furniture
@obj
def Kerb():
    # Origin on the +X deck edge; 4 m sintered kerb (x -0.3..0.7), inset light line on the road-facing side.
    sec = [(-.3, 0), (-.3, .22), (-.18, .32), (.55, .34), (.7, .2), (.7, -.1)]
    grid([[(x, y, z) for x, y in sec] for z in (-2, 2)], CS, caps=(1, 1))
    box(-.31, .13, 0, .02, .05, 3.6, EK)
    box(.2, .345, 0, .5, .02, 3.9, HZ)
    return emit('Kerb')

@obj
def LightMast():
    # 8 m: sintered base, tapered white mast, arm reaching over the road (-X) with a down-facing light bar.
    lathe([(.45, 0), (.45, .6), (.2, .8), (0, .8)], CS, 12)
    tube((0, .8, 0), (0, 8, 0), .14, MW, 10, r2=.09)
    beam((0, 7.8, 0), (-2.6, 8.05, 0), .12, .18, MW)
    box(-2.6, 7.95, 0, 1.6, .12, .3, MD); box(-2.6, 7.88, 0, 1.4, .02, .2, ES)
    box(.0, 3, .14, .25, .6, .12, MD); radiator_wing((-.02, 6.4, -.1), (0, 0, -1), (0, 1, 0), .7, 1.0, PV, t=.03, ribs=1)
    return emit('LightMast')

@obj
def JumpRamp():
    # Spans the 22.8 m deck; runs 30 m from z=+15 (y=0) to the lip at z=-15 (y=4). Sintered traction top, hazard lip.
    n = 16; prof = [(15 - 30 * t, 4 * t ** 1.7) for t in lin(n)]
    top = [[(x, y, z) for x in (-11.4, 11.4)] for z, y in prof]
    grid(top, CS, close=False, orient=False)
    box(0, 3.96, -14.6, 22.8, .1, .8, HZ)
    for s in (1, -1):
        poly([(s * 11.4, 0, 15)] + [(s * 11.4, y, z) for z, y in prof] + [(s * 11.4, 0, -15)], MW, (s, 0, 0))
        for z, y in prof[1::2]: tube((s * 11.45, .1, z), (s * 11.45, y - .05, z), .06, FR, 4, caps=(0, 0))
        sweep([(s * 11.5, y + .12, z) for z, y in prof], rect(.18, .24), EK, up=Y)
    poly([(-11.4, 0, -15), (11.4, 0, -15), (11.4, 4, -15), (-11.4, 4, -15)], MD, (0, 0, -1))
    for x in lin(6, -10, 10): beam((x, 0, -15.05), (x, 3.9, -15.05), .3, .2, FR)
    return emit('JumpRamp', 30)

@obj
def Gate():
    # 28 m x 13.5 m clear: tapered ceramic towers, light-truss crossbeam with a banner facing oncoming cars (+Z).
    for s in (1, -1):
        mk = mark()
        sweep([(s * 15.5, 0, 0), (s * 15.5, 16.5, 0)], rect(3.0, 2.4, .4), CW, scale=[1, (.6, .75)])
        box(s * 15.5, .6, 0, 3.6, 1.2, 3.0, HZ)
        box(s * 14.05, 8, 0, .1, 9, .3, EK)
        tube((s * 15.5, 16.5, 0), (s * 15.5, 17.6, 0), .3, EB, 8)
    for y in (13.8, 16.2):
        for zz in (-.7, .7): beam((-15, y, zz), (15, y, zz), .25, .25, FR)
    for x in lin(14, -14, 14):
        beam((x, 13.8, -.7), (x, 16.2, .7), .12, .12, FR); beam((x, 13.8, .7), (x, 16.2, -.7), .12, .12, FR)
    box(0, 15, .85, 18, 2.2, .1, 'emit_banner')
    box(0, 15, .78, 18.4, 2.5, .08, MD)
    return emit('Gate', 40)

# ---------------------------------------------------------------- geology (Poly Haven moon_rock scans, decimated)
_RS = {}
def rock_mesh(i):
    if i not in _RS:
        before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=polyhaven.find(f'moon_rock_0{i}'))
        bpy.context.view_layer.update()
        o = next(o for o in bpy.data.objects if o not in before and o.type == 'MESH')
        me = o.data.copy(); me.transform(o.matrix_world)
        for x in set(bpy.data.objects) - before: bpy.data.objects.remove(x)
        bm = bmesh.new(); bm.from_mesh(me); _RS[i] = (me, sum(1 for e in bm.edges if not e.is_manifold)); bm.free()
        print(f'ROCKSCAN moon_rock_0{i}: {len(me.polygons)} faces, {_RS[i][1]} open edges')
    return _RS[i][0]

def place_rock(name, i, size, tris, rot=0.0, flat=1.0, embed=.12, link=True):
    me = rock_mesh(i).copy(); me.transform(Matrix.Rotation(rot, 4, 'Z'))
    co = np.array([v.co[:] for v in me.vertices]); d = co.max(0) - co.min(0); s = size / max(d[0], d[1])
    me.transform(Matrix.Diagonal((s, s, s * flat, 1)))
    co = np.array([v.co[:] for v in me.vertices]); lo, hi = co.min(0), co.max(0)
    me.transform(Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2] - embed * (hi[2] - lo[2]))))
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    nt = sum(len(p.vertices) - 2 for p in me.polygons)
    if tris < nt:
        md = ob.modifiers.new('d', 'DECIMATE'); md.ratio = tris / nt
        me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get())); ob.modifiers.clear(); ob.data = me2; me = me2
    me.materials.clear(); me.materials.append(MAT[f'rock_moon_{i}'])
    for p in me.polygons: p.use_smooth = True; p.material_index = 0
    STATS[name] = sum(len(p.vertices) - 2 for p in me.polygons)
    return ob

def ROCKS():
    for name, i, size, tris, flat in (('MoonRock_A', 1, .6, 600, .8), ('MoonRock_B', 2, 1.0, 800, .9), ('MoonRock_C', 3, 1.6, 1000, 1.0),
                                      ('MoonRock_D', 4, 2.2, 1200, .85), ('MoonRock_E', 5, 3.0, 1400, .7), ('MoonRock_F', 7, 4.0, 1500, .9),
                                      ('MoonBoulder_A', 6, 9.0, 5500, .8), ('MoonBoulder_B', 2, 13.0, 6000, .75)):
        place_rock(name, i, size, tris, flat=flat)
    # Ejecta_A: a 10 m spray of angular blocks, biggest at the impact side.
    r = np.random.default_rng(5); bm = bmesh.new(); mats = []
    for k, (i, size, x, z) in enumerate(((3, 4.2, 0, 0), (6, 3.0, 3.4, 1.2), (1, 2.2, -3.0, 1.8), (4, 1.6, 1.2, -3.2), (5, 1.4, -1.8, -2.6),
                                         (7, 1.1, 4.4, -1.6), (2, .9, -4.3, -.6), (3, .7, 2.6, 3.6), (6, .6, -1.0, 3.9), (1, .5, 4.6, 2.9))):
        ob = place_rock('_ej', i, size, int(1250 * (size / 4.2) ** 1.2) + 100, rot=r.random() * tau, flat=.6 + .3 * r.random(), embed=.2)
        me = ob.data; me.transform(Matrix.Translation((x, -z, 0))); m = MAT[f'rock_moon_{i}']
        if m not in mats: mats.append(m)
        for p in me.polygons: p.material_index = mats.index(m)
        bm.from_mesh(me); bpy.data.objects.remove(ob); STATS.pop('_ej')
    me = bpy.data.meshes.new('Ejecta_A'); bm.to_mesh(me); bm.free()
    for m in mats: me.materials.append(m)
    ob = bpy.data.objects.new('Ejecta_A', me); bpy.context.collection.objects.link(ob)
    STATS['Ejecta_A'] = sum(len(p.vertices) - 2 for p in me.polygons)

@obj
def CraterRim_A():
    # Modular 40 m rim outcrop, front scarp facing +Z, tiles along X (relief is periodic in X over 40 m).
    r = np.random.default_rng(9); K = [(k, r.random() * tau, r.random() * tau, (r.random() - .5) * .5) for k in range(1, 12)]
    def h(x, z):
        base = 9.0 * exp(-((z + 3) / (6.5 if z > -3 else 9.0)) ** 2) - .7
        n = sum(1.0 / k ** 1.6 * sin(tau * k * x / 40 + p) * cos(z * (.12 + .03 * k) + q + w * z) for k, p, q, w in K)
        y = base * (1 + .22 * n) + .25 * n * min(1, base / 3 + .2)
        y += 1.6 * exp(-((z - 2.5) / 2.2) ** 2) * max(0, sin(tau * x / 40 + 1.1)) ** 3 - .9 * exp(-((z + 1) / 3) ** 2) * max(0, sin(tau * 2 * x / 40 + 2.4)) ** 6
        st = floor(y / 1.7) * 1.7 + 1.7 * (((y / 1.7) % 1) ** 3)            # regolith layer ledges on the scarp
        return y + (st - y) * .55 * min(1, max(0, (z + 2) / 6)) * min(1, y / 2)
    xs = lin(44, -20, 20); zs = lin(28, 13, -17)
    rows = [[(x, h(x, z), z) for x in xs] for z in zs]
    grid(rows, 'rock_crater', close=False, orient=False)
    # skirt: front/back/side walls down to y=-3 and a closed underside, so the outcrop seats into any terrain
    D = -3.0
    for z, row, nz in ((zs[0], rows[0], 1), (zs[-1], rows[-1], -1)):
        for i in range(len(xs) - 1): poly([row[i], row[i + 1], (xs[i + 1], D, z), (xs[i], D, z)], 'rock_crater', (0, 0, nz))
    for j, nx in ((0, -1), (-1, 1)):
        col = [r[j] for r in rows]
        for i in range(len(zs) - 1): poly([col[i], col[i + 1], (col[i + 1][0], D, zs[i + 1]), (col[i][0], D, zs[i])], 'rock_crater', (nx, 0, 0))
    poly([(-20, D, zs[0]), (20, D, zs[0]), (20, D, zs[-1]), (-20, D, zs[-1])], 'rock_crater', (0, -1, 0))
    return emit('CraterRim_A', 70)

# ---------------------------------------------------------------- detail helpers (landmarks)
def frame_of(a, b, up=Y):
    a = Vector(a); b = Vector(b); t = b - a; L = t.length; t = t / L
    s = t.cross(up)
    if s.length < 1e-3: s = t.cross(X if abs(t.x) < .9 else Z)
    s.normalize(); return a, b, t, s, s.cross(t), L

def cbox(cx, cy, cz, w, h, d, m, c=.06, ry=0.0, rx=0.0, rz=0.0):
    """Box with its four Z-running edges chamfered by c, rotated rz, then rx, then ry about its centre."""
    mk = mark(); c = min(c, w / 3, h / 3)
    sweep([(0, 0, -d / 2), (0, 0, d / 2)], rect(w, h, c), m, up=Y)
    xform(mk, TR(cx, cy, cz) @ RY(ry) @ RX(rx) @ RZ(rz))

def truss(a, b, w, m=FR, sides=3, bays=None, r=None, up=Y, nodes=True):
    """Space truss: chords, battens, alternating diagonals and node collars."""
    a, b, t, s, u, L = frame_of(a, b, up)
    bays = bays or max(1, round(L / w)); r = r or max(.03, w * .06)
    if sides == 3: offs = [(s * cos(th) + u * sin(th)) * w * .577 for th in (pi / 2, pi / 2 + tau / 3, pi / 2 + 2 * tau / 3)]
    else: offs = [(s * sx + u * sy) * w / 2 for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
    for o in offs: tube(a + o, b + o, r, m, 6, up=u)
    for j in range(bays + 1):
        p = a + t * L * j / bays; q = a + t * L * (j + 1) / bays
        for k in range(sides):
            o1, o2 = offs[k], offs[(k + 1) % sides]
            tube(p + o1, p + o2, r * .7, m, 4, up=t, caps=(0, 0))
            if j < bays:
                e = (j + k) % 2; tube(p + (o1 if e else o2), q + (o2 if e else o1), r * .55, m, 4, up=t, caps=(0, 0))
            if nodes: tube(p + o1 - t * r * 1.6, p + o1 + t * r * 1.6, r * 1.55, MD, 6, up=u)

def cable(a, b, sag, r=.04, m=MD, n=10, sides=5):
    a = Vector(a); b = Vector(b)
    sweep([a.lerp(b, i / n) - Y * sag * 4 * (i / n) * (1 - i / n) for i in range(n + 1)], circ(r, sides), m, caps=(0, 0))

def run(pts, r=.05, m=MD, sides=5, k=3, clamps=0):
    P = [Vector(tuple(p)) for p in cr(pts, k)]
    sweep(P, circ(r, sides), m, caps=(0, 0))
    for p in P[1:-1:max(1, clamps)] if clamps else (): tube(p - Y * r * 1.6, p + Y * r * 1.6, r * 1.7, FR, 6)

def face_dir(d): return atan2(-d[0], -d[2])          # RY angle that turns a -Z-facing part to face d (horizontal)

def flood(p, d=(0, 0, -1), tilt=.35, s=1.0):
    """Floodlight head facing horizontal direction d, tilted down by tilt: dark housing, fins, lit lens, yoke."""
    mk = mark()
    cbox(0, 0, 0, .8 * s, .5 * s, .4 * s, MD, .06 * s)
    box(0, 0, -.205 * s, .68 * s, .38 * s, .02 * s, ES)
    for x in lin(3, -.3 * s, .3 * s): box(x, 0, .26 * s, .04 * s, .44 * s, .14 * s, FR)
    tube((-.45 * s, 0, 0), (.45 * s, 0, 0), .05 * s, FR, 6, up=Y)
    xform(mk, TR(*p) @ RY(face_dir(d)) @ RX(-tilt))

def strobe(p, r=.12, m=EB):
    p = Vector(p); disc(p, r * 1.3, MD, 8, 'Y', r * .5); lathe([(r, p.y + r * .25), (r * .9, p.y + r * 1.4), (0, p.y + r * 1.6)], m, 8, cx=p.x, cz=p.z)

def label(c, n, w, h, k=0, up=Y):
    """Decal quad (cell k of the 2 x 4 ceramic_decal atlas) floating 12 mm off a surface with normal n."""
    c = Vector(c); n = Vector(n).normalized(); u = Vector(up); r = u.cross(n).normalized(); u = n.cross(r); c = c + n * .012
    u0 = (k % 2) * .5; v0 = (k // 2 % 4) * .25
    face([c - r * w / 2 - u * h / 2, c + r * w / 2 - u * h / 2, c + r * w / 2 + u * h / 2, c - r * w / 2 + u * h / 2], 'ceramic_decal',
         [(u0 + .01, v0 + .01), (u0 + .49, v0 + .01), (u0 + .49, v0 + .24), (u0 + .01, v0 + .24)])

def rail(pts, h=1.1, m=FR, r=.03, post=1.5):
    """Handrail along a polyline at height h with posts and a knee rail."""
    P = [Vector(p) for p in pts]
    for y in (h, h * .5): sweep([p + Y * y for p in P], circ(r, 5), m, caps=(0, 0))
    for i in range(len(P) - 1):
        L = (P[i + 1] - P[i]).length; n = max(1, round(L / post))
        for k in range(n + (i == len(P) - 2)): p = P[i].lerp(P[i + 1], k / n); tube(p, p + Y * h, r, m, 5, caps=(0, 0))

def ladder(a, b, w=.5, m=FR, r=.03, step=.32, cage=False):
    a = Vector(a); b = Vector(b); t = b - a; L = t.length; s = Vector((t.z, 0, -t.x)).normalized() if abs(t.x) + abs(t.z) > .01 else X
    for k in (-1, 1): tube(a + s * w / 2 * k, b + s * w / 2 * k, r, m, 5, caps=(0, 0))
    for i in range(1, int(L / step)): p = a.lerp(b, i * step / L); tube(p - s * w / 2, p + s * w / 2, r * .7, m, 4, caps=(0, 0))

def mesh_wheel(c, r, w, n=20, ax=1):
    """Wire-mesh tyre (metal_grate) with titanium chevron treads, spring spokes and a dark hub. Axle along X."""
    c = Vector(c); mk = mark()
    lathe([(r * .6, -w / 2), (r * .88, -w / 2), (r * .98, -w * .38), (r, 0), (r * .98, w * .38), (r * .88, w / 2), (r * .6, w / 2)], MG, n, caps=(0, 0))
    lathe([(r * .6, -w * .46), (r * .6, w * .46)], MD, n, caps=(0, 0))
    lathe([(r * .25, -w * .55), (r * .32, -w * .45), (r * .32, w * .45), (r * .25, w * .55), (0, w * .56)], MD, 12)
    for i in range(8):
        a = tau * i / 8; d = Vector((cos(a), 0, sin(a)))
        for k in (-1, 1): tube(d * r * .32 + Y * w * .32 * k, d * r * .6 + Y * w * .3 * k, .02 + r * .012, MW, 4, caps=(0, 0))
    for i in range(n):
        a = tau * (i + .5) / n
        for k in (-1, 1):
            off = (.22 if i % 2 else -.22) * w * k
            cbox(r * 1.005 * cos(a), off + k * w * .02, r * 1.005 * sin(a), .05, w * .42, .07, FR, 0, ry=-a, rx=k * .45)
    xform(mk, TR(*c) @ RZ(-pi / 2 * ax))

def rcs(p, out, s=1.0):
    """RCS thruster quad facing out: pod, four nozzles (fore, aft, up, down)."""
    mk = mark()
    cbox(0, 0, 0, .5 * s, .6 * s, .4 * s, MW, .07 * s); box(0, 0, .22 * s, .6 * s, .7 * s, .06 * s, MD)
    for d in (X, -X, Y, -Y, -Z * .9):
        if d.z: continue
        b = d * .27 * s; tube(b, b + d * .2 * s, .04 * s, MD, 8, r2=.085 * s, caps=(1, 0))
    tube(-Z * .2 * s, -Z * .38 * s, .04 * s, MD, 8, r2=.08 * s, caps=(1, 0))
    o = Vector(out).normalized(); xform(mk, TR(*p) @ RY(face_dir(o)))

def footpad(c, r, m=MW):
    c = Vector(c); lathe([(0, c.y - .02), (r * .92, c.y - .02), (r, c.y + .08), (r * .95, c.y + .16), (r * .35, c.y + .3), (r * .22, c.y + .4)], m, 18, cx=c.x, cz=c.z)

def strut(a, b, r, m1=MW, m2=FR, k=.55):
    """Telescoping strut: outer sleeve to k, polished inner rod beyond, collar at the gland."""
    a = Vector(a); b = Vector(b); g = a.lerp(b, k)
    tube(a, g, r, m1, 10); tube(g, b, r * .62, m2, 8); tube(g - (b - a).normalized() * .08, g + (b - a).normalized() * .1, r * 1.18, MD, 10)

def dish_ant(c, r, d=(0, 1, 0), m='metal_reflector'):
    mk = mark(); lathe([(rr, rr * rr / (4 * r)) for rr in lin(4, .05, r)], m, 16, caps=(1, 0))
    for i in range(3): a = tau * i / 3; tube((r * cos(a), r / 4, r * sin(a)), (0, r * .7, 0), .012 + r * .02, FR, 4, caps=(0, 0))
    tube((0, -.05, 0), (0, -r * .3, 0), r * .12, MD, 6)
    dv = Vector(d).normalized(); q = Y.rotation_difference(dv); xform(mk, TR(*c) @ q.to_matrix().to_4x4())

def segs(c, r, y0, y1, a0, a1, n, m, out=.0):
    """Curved panel strip (portion of a cylinder about Y) -- for stand-off shields and closeouts."""
    lathe([(r + out, y0), (r + out, y1)], m, n, cx=c[0], cz=c[2], caps=(0, 0), a0=a0, a1=a1)


# ---------------------------------------------------------------- landmarks
def circle(c, r, n, plane='XZ'):
    c = Vector(c)
    return [c + (Vector((r * cos(tau * i / n), 0, r * sin(tau * i / n))) if plane == 'XZ' else Vector((0, r * cos(tau * i / n), r * sin(tau * i / n))) if plane == 'YZ'
                 else Vector((r * cos(tau * i / n), r * sin(tau * i / n), 0))) for i in range(n)]

def hoop(c, r, n, sec, m, plane='XZ'):
    up = {'XZ': Y, 'YZ': X, 'XY': Z}[plane]
    sweep(circle(c, r, n, plane), sec, m, up=up, closed=True)

def bumpy_lathe(prof, m, n, amp, seed=0):
    rows = []
    for j, (r, y) in enumerate(prof):
        rows.append([(r * (1 + amp * (sin(5 * a + j + seed) * .6 + sin(11 * a + 2.3 * j) * .4 + .5 * sin(23 * a + 4.1 * j + seed) * .4)) * cos(a), y,
                      r * (1 + amp * (sin(5 * a + j + seed) * .6 + sin(11 * a + 2.3 * j) * .4 + .5 * sin(23 * a + 4.1 * j + seed) * .4)) * sin(a))
                     for a in (tau * i / n for i in range(n))])
    grid(rows, m, caps=(0, 0))

@obj
def HabDome():
    # 60 m regolith-shielded habitat: bermed shield over a pressure shell, glazed agricultural oculus, 8 glowing
    # viewport bays, three docking tunnels with lit outer hatches, sintered block ring, comms mast, cable runs, floods.
    bumpy_lathe([(30.4, -.6), (30.3, .6), (30.0, 2.2), (29.4, 5), (28.6, 7.3), (27.6, 9.4), (26.2, 11.5), (24.6, 13.4), (22.6, 15.2),
                 (20.4, 16.8), (18.0, 18.2), (15.6, 19.3), (11.6, 20.4)], RG, 128, .014)
    lathe([(11.6, 20.4), (11.9, 20.5), (11.9, 21.1), (11.2, 21.2)], MW, 64, caps=(0, 0))
    bolts((0, 21.1, 0), 11.55, 48, FR, .06, .08)
    prof = [(11.2, 21.2), (10.2, 22.6), (8.2, 24.0), (5.4, 25.0), (2.4, 25.5), (0, 25.6)]
    lathe(prof, GD, 48, caps=(0, 0))
    lathe([(10.9, 20.7), (0, 20.7)], EG, 32, caps=(0, 0))
    for i in range(18):
        a = tau * i / 18; sweep([(r * cos(a), y + .06, r * sin(a)) for r, y in prof[:-1]], rect(.16, .26), FR, up=Y, caps=(0, 0))
    for y, r in ((22.6, 10.2), (24.0, 8.2), (25.0, 5.4)): hoop((0, y + .05, 0), r, 36, rect(.1, .14), FR)
    disc((0, 25.7, 0), 1.4, MW, 16, 'Y', .3); strobe((0, 25.85, 0), .15)
    mk = mark()
    cbox(29.0, 3.4, 0, 3.6, 5.0, 7.6, CS, .3)
    cbox(30.75, 3.3, 0, .3, 4.0, 6.6, MD, .1)
    poly([(30.92, 1.6, -2.9), (30.92, 1.6, 2.9), (30.92, 5.0, 2.9), (30.92, 5.0, -2.9)], EW, (1, 0, 0))
    for z in (-1.45, 0, 1.45): beam((30.97, 1.6, z), (30.97, 5.0, z), .12, .12, FR)
    beam((31.0, 5.15, -3.1), (31.0, 5.15, 3.1), .3, .3, MW); beam((31.0, 1.45, -3.1), (31.0, 1.45, 3.1), .3, .3, MW)
    cbox(31.0, 5.7, 0, .8, .22, 7.2, MW, .05, rz=.35)
    spin(mk, 8)
    mk = mark()
    tube((28.5, 2.8, 0), (38.5, 2.8, 0), 2.5, MW, 24, caps=(0, 0))
    for x in (30.5, 33.0, 35.5): tube((x - .15, 2.8, 0), (x + .15, 2.8, 0), 2.62, FR, 24, up=Y, caps=(0, 0))
    for a in lin(5, radians(35), radians(145)):
        beam((29, 2.8 + 2.56 * sin(a), 2.56 * cos(a)), (38.3, 2.8 + 2.56 * sin(a), 2.56 * cos(a)), .07, .05, FR, caps=(0, 0))
    tube((38.5, 2.8, 0), (39.4, 2.8, 0), 2.7, MD, 24, up=Y)
    hoop((39.42, 2.8, 0), 1.75, 24, rect(.22, .14), HZ, 'YZ')
    disc((39.42, 2.8, 0), 1.6, MW, 24, 'X', .06)
    box(39.47, 2.8, 0, .04, 1.9, 1.1, EW)
    for z in (-1.6, 1.6): cbox(34, 1.0, z, .5, 2.0, 9, MD, .08, ry=pi / 2)
    flood((39.5, 5.9, 1.2), (1, 0, 0), .5, .8); flood((39.5, 5.9, -1.2), (1, 0, 0), .5, .8)
    label((34, 2.8, 2.62), (0, 0, 1), 2.2, 1.1, 5); label((34, 2.8, -2.62), (0, 0, -1), 2.2, 1.1, 0)
    run([(37, .3, 2.2), (34, .3, 2.6), (31, .35, 2.4), (29.5, 2.4, 2.5), (27.5, 8.4, 2.6)], .09, MD, 6, 3)
    xform(mk, RY(tau / 16))
    copy(mk, RY(tau / 3)); copy(mk, RY(2 * tau / 3))
    r = np.random.default_rng(4)
    for i in range(64):
        a = tau * i / 64
        if min(abs(((a - t + pi) % tau) - pi) for t in (-tau / 16, -tau / 16 + tau / 3, -tau / 16 + 2 * tau / 3)) < .12: continue
        hh = 1.0 + .7 * r.random(); cbox(31.6 * cos(a), hh / 2 - .05, 31.6 * sin(a), 2.8, hh, 1.4 + .3 * r.random(), CS, .12, ry=-(a + pi / 2))
    truss((-14, 18, -9), (-14, 33, -9), .9, FR, 3, 12)
    cbox(-14, 18.3, -9, 2.0, .8, 2.0, CS, .2)
    dish_ant((-13.3, 30.5, -9), 1.2, (1, .5, .3)); dish_ant((-14.6, 27.5, -9), .8, (-1, .4, -.5))
    strobe((-14, 33.2, -9), .18)
    for i, a in enumerate((.6, 2.6, 4.7)):
        p = Vector((36 * cos(a), 0, 36 * sin(a)))
        truss(p, p + Y * 14, .7, FR, 3, 10); cbox(p.x, .4, p.z, 1.6, .8, 1.6, CS, .2)
        for k in (-1, 1): flood(p + Y * 14.3 + Vector((-sin(a), 0, cos(a))) * .5 * k, (-cos(a), 0, -sin(a)), .55, 1.2)
    return emit('HabDome', 40)

@obj
def HabModule():
    # 18 m pressurised module: panelled shell with stringers and rib rings, MLI blanket strapped on top, IDSS docking
    # port with guide petals (-Z), CBM berthing ring (+Z), recessed windows, EVA hatch, saddle cradles on jack legs,
    # deployable radiator wings, handrails, cable runs, floods, antenna, decals.
    cy, R = 3.4, 2.4
    tube((0, cy, -7), (0, cy, 7), R, MW, 40, caps=(0, 0))
    for sgn in (1, -1):
        mk = mark(); lathe([(R, 0), (2.36, .45), (2.2, .95), (1.92, 1.35), (1.45, 1.66), (.9, 1.84), (0, 1.92)], MW, 40); xform(mk, TR(0, cy, 7 * sgn) @ RX(sgn * pi / 2))
        mk = mark(); hoop((0, 0, 0), 2.1, 32, rect(.12, .1), FR); xform(mk, TR(0, cy, 7 * sgn) @ RX(sgn * pi / 2) @ TR(0, .95, 0))
    for z in lin(7, -7, 7): tube((0, cy, z - .16), (0, cy, z + .16), 2.47, FR, 40, up=Y, caps=(0, 0))
    for a in [radians(d) for d in (-170, -150, -130, -110, -90, -70, -50, -30, -10, 10, 170)]:
        beam((2.43 * cos(a), cy + 2.43 * sin(a), -6.9), (2.43 * cos(a), cy + 2.43 * sin(a), 6.9), .07, .05, FR, up=Vector((cos(a), sin(a), 0)), caps=(0, 0))
    grid([[(2.53 * cos(a), cy + 2.53 * sin(a), z) for a in lin(16, radians(24), radians(156))] for z in lin(4, -6.7, 6.7)], FS, close=False, orient=False)
    for z in lin(6, -6.2, 6.2): sweep([(2.57 * cos(a), cy + 2.57 * sin(a), z) for a in lin(16, radians(22), radians(158))], rect(.14, .025), FR, up=Z, caps=(0, 0))
    # windows (recessed, lit), EVA hatch on +X
    for s in (1, -1):
        for z in ((-4.5, -1.5, 4.5) if s > 0 else (-4.5, -1.5, 1.5, 4.5)):
            cbox(s * 2.36, cy + .35, z, .2, .9, 1.5, MD, .12); box(s * 2.47, cy + .35, z, .02, .55, 1.15, EW)
        label((s * 2.43, cy - 1.0, -3.0), (s, 0, 0), 2.0, 1.0, 4 if s > 0 else 0); label((s * 2.43, cy - 1.0, 3.2), (s, 0, 0), 1.6, .8, 5)
    cbox(2.38, cy + .1, 1.5, .3, 2.0, 1.4, MD, .2); cbox(2.52, cy + .1, 1.5, .06, 1.7, 1.1, MW, .2)
    for z in (.65, 2.35): beam((2.56, cy - .9, z), (2.56, cy + 1.1, z), .08, .08, HZ)
    tube((2.6, cy + .2, 1.2), (2.6, cy + .2, 1.8), .03, FR, 5)
    # IDSS docking port (-Z)
    tube((0, cy, -8.5), (0, cy, -9.3), 1.2, MW, 28, up=Y); hoop((0, cy, -8.9), 1.24, 28, rect(.1, .14), FR, 'XY')
    hoop((0, cy, -9.38), 1.02, 28, rect(.18, .2), MD, 'XY'); disc((0, cy, -9.33), .8, MW, 24, 'Z', .06)
    for i in range(3):
        a = tau * i / 3 + pi / 2; cbox(.98 * cos(a), cy + .98 * sin(a), -9.62, .14, .5, .42, MD, .04, rz=a)
    for i in range(12): a = tau * i / 12; tube((1.1 * cos(a), cy + 1.1 * sin(a), -9.45), (1.1 * cos(a), cy + 1.1 * sin(a), -9.52), .04, FR, 6, up=Y)
    label((0, cy - .1, -9.37), (0, 0, -1), .8, .4, 1)
    flood((1.7, cy + 1.9, -8.4), (0, 0, -1), .45, .7); flood((-1.7, cy + 1.9, -8.4), (0, 0, -1), .45, .7)
    # CBM berthing ring (+Z)
    hoop((0, cy, 8.75), 1.0, 28, rect(.24, .2), MD, 'XY'); disc((0, cy, 8.78), .82, MW, 24, 'Z', .05)
    for i in range(16): a = tau * i / 16; tube((1.12 * cos(a), cy + 1.12 * sin(a), 8.6), (1.12 * cos(a), cy + 1.12 * sin(a), 8.88), .05, FR, 6, up=Y)
    # saddles on jack legs
    for z in (-5, 5):
        sweep([(2.5 * cos(a), cy + 2.5 * sin(a), z) for a in lin(10, radians(200), radians(340))], rect(.5, .3), MD, up=Z, caps=(1, 1))
        cbox(0, 1.1, z, 4.6, .35, .6, MD, .06)
        for s in (1, -1):
            strut((s * 2.0, 1.2, z), (s * 2.7, .25, z + s * .4), .13, MW, FR)
            footpad((s * 2.72, .02, z + s * .4), .42)
            tube((s * 1.9, 1.15, z - .3), (s * 2.6, .4, z - .9 * (1 if z > 0 else -1)), .05, FR, 5)
        tube((-1.9, 1.0, z), (1.9, .3, z), .05, FR, 5); tube((1.9, 1.0, z), (-1.9, .3, z), .05, FR, 5)
    # radiator wings on a spine
    cbox(0, cy + 2.75, 0, .35, .3, 11, MD, .06)
    for s in (1, -1):
        radiator_wing((s * .15, cy + 2.85, -5.0), (0, 0, 1), (s * .55, 1, 0), 10, 2.2, ribs=8)
        for z in (-3.5, 0, 3.5): tube((s * .1, cy + 2.6, z), (s * .95, cy + 4.0, z), .04, FR, 5)
    # handrails, cable runs, antenna, beacon
    for s in (1, -1):
        a = radians(90 - s * 52); p0 = Vector((2.66 * cos(a), cy + 2.66 * sin(a), 0))
        tube(p0 - Z * 6.4, p0 + Z * 6.4, .028, HZ, 6, caps=(1, 1), up=Y)
        for z in lin(6, -6.2, 6.2): tube(p0 + Z * z, Vector((2.5 * cos(a), cy + 2.5 * sin(a), z)), .02, FR, 4, caps=(0, 0))
        a = radians(180 + 90 - s * 70)
        for k, rr in enumerate((.05, .035, .035)):
            ak = a + k * .03 * s; p = Vector((2.52 * cos(ak), cy + 2.52 * sin(ak), 0)); tube(p - Z * 6.95, p + Z * 6.95, rr, (MD, MC, MW)[k], 5, caps=(0, 0))
        for z in lin(5, -6, 6): p = Vector((2.55 * cos(a), cy + 2.55 * sin(a), z)); box(p.x, p.y, p.z, .14, .14, .1, FR)
    tube((1.4, cy + 2.0, 5.6), (1.4, cy + 3.8, 5.6), .05, FR, 5); dish_ant((1.4, cy + 3.9, 5.6), .55, (.3, 1, .5))
    strobe((-1.3, cy + 2.05, 5.4), .1)
    return emit('HabModule', 40)

@obj
def Greenhouse():
    # 30 m glazed agri-vault: glass barrel on titanium ribs and purlins, sintered sills and end walls, three tiers of
    # grow racks with leafy crop rows, airlock vestibule, water tanks, louvred radiator, floods.
    R = 6.2; A = lin(24, 0, pi)
    grid([[(R * cos(a), .9 + R * sin(a), z) for a in A] for z in lin(12, -15, 15)], GG, close=False, orient=False)
    for z in lin(12, -15, 15): sweep([(R * cos(a) * 1.01, .9 + R * sin(a) * 1.01, z) for a in A], rect(.16, .3), FR, up=Z, caps=(0, 0))
    for a in A[2:-2:2]: beam((R * 1.012 * cos(a), .9 + R * 1.012 * sin(a), -15), (R * 1.012 * cos(a), .9 + R * 1.012 * sin(a), 15), .07, .07, FR, up=Vector((cos(a), sin(a), 0)), caps=(0, 0))
    for s in (1, -1):
        beam((s * R, .45, -15.3), (s * R, .45, 15.3), .7, .9, CS)
        poly([(R * cos(a), .9 + R * sin(a), s * 15.05) for a in A], CS, (0, 0, s))
        for x in (-3.5, 3.5): beam((x, .9, s * 15.12), (x, .9 + sqrt(R * R - x * x), s * 15.12), .25, .2, CS)
        cbox(0, 1.9, s * 15.6, 3.0, 2.8, 1.4, MW, .3); cbox(0, 1.75, s * 16.33, 1.8, 2.2, .1, MD, .1)
        box(0, 1.75, s * 16.39, 1.4, 1.9, .02, EW); hoop((0, 1.9, s * 16.33), 1.35, 4, rect(.12, .12), HZ, 'XY')
        label((0, 3.6, s * 16.31), (0, 0, s), 1.4, .7, 0); flood((1.0, 3.8, s * 16.4), (0, 0, s), .6, .7)
    for x in (-3.4, 0, 3.4):
        for y in (1.3, 2.5, 3.7):
            box(x, y, 0, 1.8, .1, 28.5, MW); box(x, y + .07, 0, 1.6, .06, 28.2, MD)
            top = [((-.8 if j % 2 else .8) * (.7 + .3 * sin(j * 1.7)), y + .25 + .14 * abs(sin(j * 2.3)), -14.1 + 28.2 * j / 48) for j in range(49)]
            grid([[(x - .8, y + .1, z) for _, _, z in top], [(x + px * .3, yy, z) for px, yy, z in top], [(x + .8, y + .1, z) for _, _, z in top]],
                 'foliage_crop', close=False, orient=False, swap=True)
            box(x, y + .95, 0, 1.3, .05, 28.2, EG)
        for z in lin(6, -14, 14): beam((x - .85, .9, z), (x - .85, 4.8, z), .08, .08, FR); beam((x + .85, .9, z), (x + .85, 4.8, z), .08, .08, FR)
    for z in (6, 10.5):
        lathe([(1.0, .9), (1.0, 3.4), (.7, 3.75), (0, 3.8)], MW, 16, cx=8.0, cz=z); label((8.0, 2.4, z + 1.0), (0, 0, 1), .9, .45, 3)
    run([(8.0, 3.6, 6), (7.4, 3.9, 8), (8.0, 3.6, 10.5)], .07, MC, 5)
    run([(7.2, 1.2, 8), (6.8, 1.0, 9), (6.5, .7, 12)], .1, MD, 6)
    radiator_wing((-8.6, .9, 4), (0, 0, 1), (0, 1, 0), 8, 3.2, ribs=6)
    for z in (4, 8, 12): tube((-8.6, 0, z), (-8.6, .9, z), .08, FR, 6)
    return emit('Greenhouse', 40)

@obj
def MassDriver():
    # 120 m segment of the electromagnetic launch rail (tiles along Z): copper drive coils every 3 m round a twin
    # guideway, each coil fed from a capacitor bus, spine truss, A-frame trestles every 20 m with switchgear cabinets.
    for s in (1, -1):
        beam((s * .7, 8.1, -60), (s * .7, 8.1, 60), .3, .5, MD, caps=(0, 0))
        beam((s * 1.6, 6.3, -60), (s * 1.6, 6.3, 60), .35, .35, FR, caps=(0, 0))
        beam((s * .7, 8.4, -60), (s * .7, 8.4, 60), .12, .1, MC, caps=(0, 0))
    box(0, 7.55, 0, 2.6, .3, 120, MW); beam((0, 5.4, -60), (0, 5.4, 60), .4, .4, FR, caps=(0, 0))
    tube((2.5, 7.0, -60), (2.5, 7.0, 60), .16, MC, 6, caps=(0, 0)); tube((-2.5, 7.0, -60), (-2.5, 7.0, 60), .12, MD, 6, caps=(0, 0))
    for k in range(40):
        z = -58.5 + 3 * k
        hoop((0, 8.3, z), 1.55, 12, rect(.32, .55), MC, 'XY')
        hoop((0, 8.3, z), 1.85, 8, rect(.12, .7), MD, 'XY')
        tube((1.75, 7.6, z), (2.45, 7.05, z), .05, MC, 4, caps=(0, 0))
        for s in (1, -1): beam((s * 1.6, 6.3, z - 1.5), (0, 5.4, z), .12, .12, FR); beam((0, 5.4, z), (s * 1.6, 6.3, z + 1.5), .12, .12, FR)
    for z in lin(5, -50, 50):
        for s in (1, -1):
            beam((s * 4.6, 0, z), (s * 1.5, 5.2, z), .55, .7, MW); box(s * 4.8, .1, z, 1.8, .8, 1.8, CS)
        box(0, 5.15, z, 3.8, .55, 1.1, MW)
        beam((-4.1, .9, z), (3.0, 3.8, z), .15, .15, FR); beam((4.1, .9, z), (-3.0, 3.8, z), .15, .15, FR)
        strobe((0, 9.9, z), .12)
        cbox(3.2, 1.0, z + 2.2, 1.2, 2.0, 2.4, MD, .1); label((3.81, 1.4, z + 2.2), (1, 0, 0), 1.2, .6, 1)
        for i in range(5): box(3.2, 2.05, z + 1.2 + .5 * i, 1.0, .1, .06, FR)
        run([(3.2, 2.0, z + 2.2), (2.9, 4.5, z + 1.4), (2.5, 7.0, z + 1.0)], .07, MD, 5, 2)
    return emit('MassDriver', 40)

@obj
def Lander():
    # 22 m cargo lander (HLS-class): octagonal descent stage frame with MLI-wrapped propellant tanks in open bays,
    # quilted closeouts, four regeneratively cooled engines with thrust cones, telescoping crushable primary struts,
    # secondary struts with dampers, dust-covered footpads, crew/cargo cylinder with stringers and MLI band, hatch
    # porch and elevator, RCS quads, ogive nose with docking port, solar wings, radiators, crane, floods, decals.
    oct8 = [(4.6 * cos(tau * i / 8 + tau / 16), 4.6 * sin(tau * i / 8 + tau / 16)) for i in range(8)]
    lathe([(4.75, 8.2), (4.75, 8.45), (0, 8.5)], MW, 8, a0=tau / 16)
    lathe([(4.45, 4.25), (4.45, 4.05), (0, 3.95)], MD, 8, a0=tau / 16)
    for i in range(8):
        (x0, z0), (x1, z1) = oct8[i], oct8[(i + 1) % 8]; mx, mz = (x0 + x1) / 2, (z0 + z1) / 2; nrm = Vector((mx, 0, mz)).normalized()
        if i % 2 == 0:
            for y0, y1 in ((4.3, 6.2), (6.2, 8.15)):
                for k in range(3):
                    t0, t1 = k / 3, (k + 1) / 3; pa = Vector((x0 + (x1 - x0) * t0, 0, z0 + (z1 - z0) * t0)); pb = Vector((x0 + (x1 - x0) * t1, 0, z0 + (z1 - z0) * t1))
                    pf = .06 + .05 * ((k + int(y0)) % 2)
                    rows = [[pa + Y * y + nrm * (pf * sin(pi * (y - y0) / (y1 - y0))) for y in lin(3, y0, y1)], [pb + Y * y + nrm * (pf * sin(pi * (y - y0) / (y1 - y0))) for y in lin(3, y0, y1)]]
                    grid([[ (rows[0][j] * (1 - u) + rows[1][j] * u) + nrm * pf * .8 * sin(pi * u) for j in range(4)] for u in lin(2)], FG, close=False, orient=False)
        else:
            c = Vector((mx, 0, mz)) * .78 + Y * 6.2
            mk = mark(); lathe([(0, -1.75), (1.25, -1.35), (1.6, -.6), (1.6, .6), (1.25, 1.35), (0, 1.75)], FG, 18); xform(mk, TR(*c))
            tube(c + Y * 1.75, c + Y * 2.0, .25, MD, 8); run([tuple(c + Y * 1.95), tuple(c * .6 + Y * 8.0), (0, 8.1, 0)], .08, MC, 5, 2)
            for y0, y1 in ((4.3, 8.1), (8.1, 4.3)): tube(Vector((x0, y0, z0)), Vector((x1, y1, z1)), .07, FR, 5)
            label(Vector((mx, 7.6, mz)) * 1.0 + nrm * .2, nrm, 1.4, .7, 4 if i == 1 else 1 if i == 3 else 0)
        tube((x0, 4.2, z0), (x0, 8.3, z0), .14, FR, 6)
    for y in (4.3, 6.2, 8.1): sweep([(x * 1.01, y, z * 1.01) for x, z in oct8], rect(.2, .18), FR, up=Y, closed=True)
    # engines
    bell = [(.5, 4.0), (.38, 3.72), (.45, 3.4), (.7, 2.7), (.92, 2.0), (1.06, 1.5)]
    for sx in (1, -1):
        for sz in (1, -1):
            cx, cz = sx * 1.5, sz * 1.5
            lathe(bell, MD, 20, cx=cx, cz=cz, caps=(0, 0))
            lathe([(r * .95, y) for r, y in bell[2:]], MD, 20, cx=cx, cz=cz, caps=(0, 0), orient=False, flip=True)
            lathe([(1.07, 1.62), (1.11, 1.55), (1.11, 1.45), (1.06, 1.45)], FR, 20, cx=cx, cz=cz, caps=(0, 0))
            for i in range(4):
                a = tau * i / 4 + pi / 4; tube((cx + .5 * cos(a), 4.0, cz + .5 * sin(a)), (cx * .4 + 1.2 * cos(a), 4.1, cz * .4 + 1.2 * sin(a)), .06, FR, 5)
            run([(cx + .45, 3.5, cz), (cx + .8, 3.6, cz * .7), (cx * .6, 4.05, cz * .6)], .06, MC, 5, 2)
    # legs
    for i in range(4):
        a = tau * i / 4 + tau / 8; d = Vector((cos(a), 0, sin(a))); side = Vector((-d.z, 0, d.x))
        foot = d * 8.3 + Y * .55; knee = d * 7.4 + Y * 1.9
        strut(d * 4.45 + Y * 7.6, foot, .26, MW, FR, .5)
        for s in (1, -1):
            strut(d * 4.5 + side * 1.8 * s + Y * 4.4, knee, .1, MW, FR, .55)
            tube(d * 4.5 + side * 1.6 * s + Y * 6.0, d * 6.2 + Y * 3.9, .07, FR, 6)
        cbox(*(knee), .5, .5, .5, MD, .08, ry=face_dir(d))
        tube(foot, foot - Y * .35, .3, MD, 10); footpad(d * 8.3 + Y * .0, 1.05)
        run([tuple(d * 4.6 + Y * 7.2), tuple(d * 6.4 + Y * 4.3 + side * .3), tuple(d * 8.0 + Y * 1.0 + side * .3)], .035, MD, 4, 3)
    # crew / cargo cylinder
    tube((0, 8.5, 0), (0, 16, 0), 3.4, MW, 40, caps=(0, 0))
    for y in (8.7, 10.6, 13.8, 15.8): tube((0, y - .1, 0), (0, y + .1, 0), 3.47, FR, 40, caps=(0, 0))
    for i in range(16): a = tau * i / 16 + .1; beam((3.44 * cos(a), 8.6, 3.44 * sin(a)), (3.44 * cos(a), 15.9, 3.44 * sin(a)), .06, .05, FR, up=Vector((cos(a), 0, sin(a))), caps=(0, 0))
    tube((0, 10.8, 0), (0, 13.6, 0), 3.5, FS, 40, caps=(0, 0))
    for y in (11.5, 12.9): tube((0, y - .04, 0), (0, y + .04, 0), 3.53, FR, 40, caps=(0, 0))
    cbox(0, 9.9, 3.42, 2.2, 2.6, .3, MD, .3); cbox(0, 9.9, 3.56, 1.7, 2.2, .06, MW, .25); box(0, 10.2, 3.6, .4, .1, .06, FR)
    for x in (-1.2, 1.2): beam((x, 8.5, 3.6), (x, 11.3, 3.6), .1, .1, HZ)
    box(0, 8.55, 4.4, 3.0, .12, 1.8, MG); rail([(-1.5, 8.6, 5.3), (1.5, 8.6, 5.3)], 1.0)
    for x in (-1.7, 1.7): beam((x, .2, 5.4), (x, 8.6, 5.4), .16, .22, FR)
    cbox(0, 1.35, 5.5, 2.6, .12, 1.6, MG, .03); rail([(-1.3, 1.4, 6.3), (1.3, 1.4, 6.3)], 1.1)
    for x in (-1.3, 1.3): tube((x, 1.4, 6.3), (x, 1.4, 4.7), .03, FR, 5)
    cable((1.7, 8.9, 5.4), (1.3, 2.6, 5.4), 0, .025, MD, 2)
    for z in (-1.0, 1.0):
        a = atan2(z, 3.4); cbox(3.36, 15.0, z, .25, .7, .7, MD, .12, ry=0); box(3.49, 15.0, z, .02, .45, .45, EW)
    label((0, 14.9, 3.45), (0, 0, 1), 2.4, 1.2, 4); label((-3.47, 12.2, 0), (-1, 0, 0), 2.6, 1.3, 5); label((0, 9.4, -3.47), (0, 0, -1), 2.0, 1.0, 0)
    # nose + docking port
    lathe([(3.4, 16), (3.28, 17.0), (2.95, 18.2), (2.4, 19.3), (1.6, 20.3), (1.0, 20.9)], MW, 40, caps=(0, 0))
    tube((0, 20.85, 0), (0, 21.45, 0), .95, MD, 24); hoop((0, 21.5, 0), .82, 24, rect(.16, .14), HZ); disc((0, 21.5, 0), .7, MW, 20, 'Y', .05)
    for i in range(3): a = tau * i / 3; cbox(.8 * cos(a), 21.7, .8 * sin(a), .14, .4, .36, MD, .04, ry=-a)
    for i in range(4):
        a = tau * i / 4 + tau / 8; d = Vector((cos(a), 0, sin(a))); rcs(d * 3.6 + Y * 17.4, d, 1.2)
        tube(d * 3.3 + Y * 17.4, d * 3.5 + Y * 17.4, .2, MD, 6)
    # solar wings, radiators, crane, antennas, lights
    for s in (1, -1):
        cbox(s * 3.7, 13.0, 0, .6, .5, .5, MD, .08); tube((s * 3.9, 13.0, 0), (s * 4.4, 13.0, 0), .1, FR, 6, up=Y)
        for k in range(3):
            x0 = s * (4.4 + k * 1.72); x1 = x0 + s * 1.62; tz = radians(18)
            P = [(x0, 13 - 2 * sin(tz), -2 * cos(tz)), (x1, 13 - 2 * sin(tz), -2 * cos(tz)), (x1, 13 + 2 * sin(tz), 2 * cos(tz)), (x0, 13 + 2 * sin(tz), 2 * cos(tz))]
            poly(P, PV, (0, cos(tz), -sin(tz))); poly([Vector(p) - Vector((0, .04, 0)) for p in P], MD, (0, -cos(tz), sin(tz)))
            sweep(P + [P[0]], rect(.06, .06), FR, up=Vector((0, cos(tz), -sin(tz))), caps=(0, 0))
        radiator_wing((s * 1.4, 8.6, -3.6), (s, 0, 0), (0, 1, -.2), 2.0, 5.5, ribs=4)
    truss((-2.6, 8.6, -3.4), (-2.6, 12.8, -7.2), .55, MW, 3, 7)
    cable((-2.6, 12.6, -7.4), (-2.6, 6.6, -7.4), 0, .02, FR, 2); cbox(-2.6, 6.4, -7.4, .4, .5, .3, HZ, .05)
    tube((2.2, 15.9, -1.8), (2.2, 17.5, -1.8), .06, FR, 5); dish_ant((2.2, 17.6, -1.8), .7, (.2, 1, -.6))
    for i in range(4): a = tau * i / 4 + pi / 4; d = Vector((cos(a), 0, sin(a))); flood(d * 4.8 + Y * 8.1, d, .9, .8)
    strobe((1.5, 20.4, 0), .12); strobe((-1.5, 20.4, 0), .12, ES)
    return emit('Lander', 40)

@obj
def Rover():
    # 8 m six-wheel pressurised rover: chamfered cabin on a ladder chassis, faceted wrap-round windscreen with
    # mullions, side ports, twin suitports with docked suit backpacks at the rear, radiator + PV roof, wire-mesh wheels
    # on double wishbones with dampers and fenders, light bar, floods, camera mast, antenna, handrails, decals.
    cbox(0, 1.05, 0, 2.3, .35, 7.0, MD, .08)
    for s in (1, -1): cbox(s * 1.12, .98, 0, .16, .3, 7.4, FR, .04)
    path = [(0, 2.45, 3.45), (0, 2.45, 3.0), (0, 2.45, -2.2), (0, 2.42, -2.85), (0, 2.33, -3.3), (0, 2.15, -3.62)]
    sweep(path, rect(2.9, 2.2, .6), MW, scale=[(.92, .9), (1, 1), (1, 1), (.97, .95), (.88, .8), (.7, .55)])
    sweep([(0, 2.42, 3.0), (0, 2.42, 2.7)], rect(2.96, 2.26, .62), FR, caps=(0, 0)); sweep([(0, 2.42, -1.2), (0, 2.42, -1.5)], rect(2.96, 2.26, .62), FR, caps=(0, 0))
    sweep([(0, 2.82, -2.6), (0, 2.72, -3.1), (0, 2.5, -3.52)], rect(2.66, .9, .3), GD, scale=[1, (.95, .9), (.78, .7)])
    for x in (-.45, .45): sweep([(x * 1.0, 3.3, -2.6), (x * .95, 3.18, -3.12), (x * .8, 2.92, -3.55)], rect(.07, .07), FR, caps=(0, 0))
    sweep([(0, 2.85, -2.62), (0, 2.85, -2.48)], rect(2.6, .95, .3), FR, caps=(0, 0))
    box(0, 2.64, -3.05, 2.2, .45, .6, EW)
    for s in (1, -1):
        for z in (-1.9, -.7):
            cbox(s * 1.43, 2.75, z, .1, .55, .9, MD, .1); box(s * 1.49, 2.75, z, .02, .38, .7, EW)
        label((s * 1.46, 2.0, .9), (s, 0, 0), 1.6, .8, 0 if s > 0 else 5); label((s * 1.46, 2.85, 1.3), (s, 0, 0), .9, .45, 4)
        tube((s * 1.5, 3.25, -1.0), (s * 1.5, 3.25, 2.6), .025, HZ, 5)
        for z in (-1.0, .8, 2.6): tube((s * 1.5, 3.25, z), (s * 1.4, 3.25, z), .02, FR, 4, caps=(0, 0))
        for z in (-2.5, 0, 2.5):
            mesh_wheel((s * 1.78, .78, z), .78, .52, 20, s)
            for y, w in ((.62, .1), (1.0, .12)): beam((s * 1.05, y + .1, z - .25), (s * 1.5, y + .02, z), w, w, FR); beam((s * 1.05, y + .1, z + .25), (s * 1.5, y + .02, z), w, w, FR)
            tube((s * 1.15, 1.35, z + .15), (s * 1.45, .9, z + .1), .06, MD, 6)
            sweep([(s * 1.78, .78 + .95 * sin(a), z + .95 * cos(a)) for a in lin(6, radians(25), radians(155))], rect(.66, .04), MW, up=X, caps=(0, 0))
    # rear: suitports + PLSS backpacks
    for x in (-.62, .62):
        hoop((x, 2.35, 3.47), .48, 16, rect(.1, .12), HZ, 'XY'); disc((x, 2.35, 3.5), .44, MD, 16, 'Z', .06)
        cbox(x, 2.35, 3.72, .72, 1.0, .36, MW, .12); cbox(x, 2.7, 3.92, .5, .18, .06, MD, .03); box(x, 2.1, 3.91, .2, .1, .04, ES)
        for k in (-1, 1): tube((x + .3 * k, 1.75, 3.6), (x + .3 * k, 1.75, 3.9), .04, FR, 5)
    label((0, 3.1, 3.47), (0, 0, 1), .9, .45, 1)
    ladder((.0, .45, 3.75), (.0, 1.3, 3.65), .5)
    for s in (1, -1): box(s * .95, 1.45, 3.55, .35, .12, .06, EB)
    # roof: radiators gull-winged either side of a PV strip, rails, mast, antenna, floods
    for s in (1, -1):
        P = [(s * .55, 3.58, -1.9), (s * 1.3, 3.42, -1.9), (s * 1.3, 3.42, 2.6), (s * .55, 3.58, 2.6)]
        poly(P, CRD, (s * .2, 1, 0)); sweep(P + [P[0]], rect(.05, .05), FR, up=Y, caps=(0, 0))
        tube((s * .9, 3.62, -2.3), (s * .9, 3.62, 2.9), .03, FR, 5)
    box(0, 3.6, .35, 1.0, .06, 4.4, PV)
    tube((.85, 3.55, -2.25), (.85, 4.45, -2.25), .05, FR, 5); cbox(.85, 4.55, -2.25, .36, .22, .26, MD, .05)
    for x in (.76, .94): disc((x, 4.55, -2.39), .05, ES, 8, 'Z', .02)
    tube((-.8, 3.55, 1.8), (-.8, 3.95, 1.8), .04, FR, 5); dish_ant((-.8, 4.0, 1.8), .45, (.2, 1, .4))
    for s in (1, -1): flood((s * 1.05, 3.62, -2.4), (0, 0, -1), .45, .55)
    box(0, 1.5, -3.68, 2.0, .14, .1, MD); box(0, 1.5, -3.735, 1.8, .07, .02, ES)
    run([(-.6, 3.6, 1.6), (-.3, 3.62, .2), (.7, 3.62, -2.0), (.85, 3.6, -2.25)], .025, MD, 4)
    return emit('Rover', 40)

@obj
def Hauler():
    # 12 m autonomous regolith hauler: ladder chassis, finned battery pods, ribbed tipping bed heaped with regolith on
    # twin rams, four 2.6 m wire-mesh wheels, sensor head with lidar masts and cameras, radiator, lights, decals.
    cbox(0, 1.7, 0, 2.6, .7, 10, MD, .12)
    for s in (1, -1): cbox(s * 1.25, 1.35, 0, .2, .4, 10.4, FR, .05)
    for s in (1, -1):
        for z in (-3.6, 3.6):
            mesh_wheel((s * 2.25, 1.3, z), 1.3, .9, 24, s)
            sweep([(s * 2.25, 1.3 + 1.48 * sin(a), z + 1.48 * cos(a)) for a in lin(6, radians(30), radians(150))], rect(1.05, .05), MW, up=X, caps=(0, 0))
            cbox(s * 1.45, 1.3, z, .5, .45, .9, MD, .08)
        cbox(s * 1.72, 2.35, -1.0, .5, 1.1, 3.4, MW, .1)
        for z in lin(9, -2.5, .5): box(s * 1.99, 2.35, z, .06, .9, .05, FR)
        label((s * 1.98, 2.55, .45), (s, 0, 0), .7, .35, 1)
        run([(s * 1.72, 2.95, -2.6), (s * 1.5, 2.6, -3.4), (s * 1.0, 2.2, -4.4)], .05, MD, 5)
    bed = [(-2.7, 4.6), (-2.2, 2.3), (2.2, 2.3), (2.7, 4.6)]
    grid([[(x, y, z) for x, y in bed] for z in (-4.4, 4.6)], MW, close=False, orient=False)
    grid([[(x * .96, y + .06, z) for x, y in bed] for z in (-4.32, 4.52)], MD, close=False, orient=False, flip=True)
    for z, nz in ((-4.4, -1), (4.6, 1)): poly([(x, y, z) for x, y in bed], MW, (0, 0, nz))
    for z in lin(7, -4.2, 4.4):
        sweep([(x * 1.02 + (.04 if x > 0 else -.04), y, z) for x, y in bed], rect(.12, .14), MW, up=Z, caps=(1, 1))
    for s in (1, -1): tube((s * 2.74, 4.62, -4.4), (s * 2.74, 4.62, 4.6), .08, FR, 6)
    r = np.random.default_rng(12); rows = []
    for z in lin(10, -4.2, 4.4):
        rows.append([(x, 3.6 + .55 * (1 - (x / 2.5) ** 2) * (1 - ((z - .1) / 4.6) ** 4) + .12 * r.random(), z) for x in lin(8, -2.45, 2.45)])
    grid(rows, RG, close=False, orient=False, swap=True, flip=True)
    box(0, 4.65, -4.5, 5.5, .2, .4, HZ)
    for s in (1, -1): strut((s * 1.0, 1.95, 2.2), (s * 1.0, 2.45, 3.9), .14, MW, FR, .5)
    cbox(0, 2.6, -5.25, 2.8, 1.6, 1.5, MW, .25); cbox(0, 3.0, -6.0, 2.2, .5, .12, MD, .1); box(0, 3.0, -6.07, 2.0, .18, .02, ES)
    for s in (1, -1):
        box(s * 1.2, 2.2, -6.04, .35, .12, .04, ES); flood((s * .9, 3.6, -5.6), (0, 0, -1), .4, .55)
        tube((s * 1.15, 3.4, -5.3), (s * 1.15, 4.55, -5.3), .06, FR, 5)
        lathe([(.18, 4.55), (.2, 4.65), (.2, 4.8), (.12, 4.86), (0, 4.87)], MD, 12, cx=s * 1.15, cz=-5.3)
        hoop((s * 1.15, 4.72, -5.3), .205, 12, rect(.02, .05), ES)
    cbox(0, 3.55, -5.6, .9, .3, .3, MD, .06)
    for x in (-.25, .25): disc((x, 3.55, -5.76), .06, ES, 8, 'Z', .02)
    radiator_wing((-1.1, 3.4, -4.6), (1, 0, 0), (0, 1, 0), 2.2, 1.0, ribs=4)
    label((0, 2.3, -6.01), (0, 0, -1), 1.0, .5, 5); strobe((0, 3.42, -4.9), .1)
    return emit('Hauler', 40)

@obj
def He3Harvester():
    # 40 m helium-3 bucket-wheel harvester: crawler tracks with shoes and road wheels, panelled process body with
    # sieve drums and solar-thermal concentrator, box-truss conveyor boom with belt and idlers, 10 m bucket wheel with
    # toothed buckets, radiator wings on struts, spoil chute, catwalks, ladders, floods, decals.
    for s in (1, -1):
        cbox(s * 5, 1.3, 0, 1.4, 1.6, 15, MD, .2)
        for z in (-7.5, 7.5):
            tube((s * 4.2, 1.3, z), (s * 5.8, 1.3, z), 1.1, MD, 16, up=Y)
            for i in range(8): a = tau * i / 8; box(s * 5.0, 1.3 + 1.12 * cos(a), z + 1.12 * sin(a), 1.7, .16, .16, FR)
        for z in lin(6, -6, 6): disc((s * 5.85, .6, z), .45, FR, 10, 'X', .1); disc((s * 4.15, .6, z), .45, FR, 10, 'X', .1)
        L = 15.0; P = 2 * L + 2 * pi * 1.3; n = 60
        for i in range(n):
            u = P * i / n
            if u < L: z, y, a = 7.5 - u, 2.6 + .05, 0.0
            elif u < L + pi * 1.3: t = (u - L) / 1.3; z, y, a = -7.5 - 1.3 * sin(t), 1.3 + 1.3 * cos(t), t
            elif u < 2 * L + pi * 1.3: z, y, a = -7.5 + (u - L - pi * 1.3), -.05, pi
            else: t = (u - 2 * L - pi * 1.3) / 1.3; z, y, a = 7.5 + 1.3 * sin(t), 1.3 - 1.3 * cos(t), pi + t
            cbox(s * 5.0, y, z, 2.3, .14, .62, MD, 0, rx=-a)
            box(s * 5.0, y + .1 * cos(a), z - .1 * sin(a), 2.2, .04, .08, FR) if i % 2 else None
    cbox(0, 4.6, 1, 9, 4, 15, MW, .5)
    for z in lin(4, -5, 7): beam((-4.52, 2.7, z), (-4.52, 6.5, z), .12, .1, FR); beam((4.52, 2.7, z), (4.52, 6.5, z), .12, .1, FR)
    for s in (1, -1):
        for z in (-3.0, .5, 4.0): cbox(s * 4.5, 4.2, z, .08, 2.2, 1.6, MD, .03); box(s * 4.55, 5.1, z + .5, .03, .12, .3, ES)
        label((s * 4.53, 3.0, 6.0), (s, 0, 0), 2.4, 1.2, 1 if s > 0 else 5); label((s * 4.53, 5.6, -4.6), (s, 0, 0), 1.6, .8, 0)
        box(s * 5.3, 6.7, 1, 1.4, .1, 14, MG)
        for z in lin(5, -6, 8): tube((s * 4.6, 6.75, z), (s * 6.0, 6.75, z), .05, FR, 4)
        rail([(s * 6.0, 6.75, -6), (s * 6.0, 6.75, 8)], 1.1)
        ladder((s * 6.05, .2, 8.2), (s * 6.05, 6.7, 8.2), .55, cage=True)
    cbox(0, 8.2, 3, 7, 3.2, 9, MW, .4)
    for x in (-2.2, 2.2):
        tube((x - 1.6, 10.6, -3.5), (x + 1.6, 10.6, -3.5), 1.0, MG, 16, up=Y)
        for xx in (x - 1.6, x + 1.6): tube((xx - .1, 10.6, -3.5), (xx + .1, 10.6, -3.5), 1.1, FR, 16, up=Y)
        cbox(x, 9.6, -3.5, 3.6, .3, 1.8, MD, .08)
    lathe([(.6, 7.5), (2.2, 9.4), (2.5, 9.9)], FS, 16, cx=0, cz=4.5, caps=(1, 0))
    lathe([(r, 12.2 + r * r / 10) for r in lin(5, .2, 3.4)], 'metal_reflector', 24, cx=0, cz=4.5, caps=(1, 0))
    tube((0, 9.8, 4.5), (0, 12.2, 4.5), .2, FR, 6); tube((0, 12.2, 4.5), (0, 14.6, 4.5), .12, FR, 6); disc((0, 14.6, 4.5), .35, MD, 10, 'Y', .3)
    for i in range(3): a = tau * i / 3; tube((3.3 * cos(a), 13.3, 4.5 + 3.3 * sin(a)), (0, 14.5, 4.5), .05, FR, 4)
    truss((0, 6.4, -6.3), (0, 5.4, -16.6), 1.6, FR, 4, 7)
    box(0, 7.3, -11.4, 1.1, .08, 10.6, MD)
    for z in lin(7, -16, -6.8): tube((-.6, 7.22, z), (.6, 7.22, z), .07, FR, 6, up=Y)
    c = Vector((0, 5.5, -20))
    for x in (-.75, .75): hoop(c + X * x, 5.0, 28, rect(.25, .7), MD, 'YZ')
    hoop(c, 1.0, 12, rect(1.6, .5), MD, 'YZ')
    for i in range(12):
        a = tau * i / 12; d = Vector((0, cos(a), sin(a)))
        for x in (-.6, .6): beam(c + d + X * x, c + d * 4.7 + X * x, .22, .22, FR, up=X)
        mk = mark()
        cbox(0, 5.45, 0, 1.6, 1.0, 1.1, MW, .25); cbox(0, 5.95, -.55, 1.7, .14, .3, HZ, .04)
        for x in (-.55, 0, .55): tube((x, 5.95, -.7), (x, 6.25, -.95), .07, MD, 5, r2=.02)
        xform(mk, TR(*c) @ RX(a))
    tube(c - X * 1.3, c + X * 1.3, .55, MD, 12, up=Y); cbox(1.6, c.y, c.z, .8, 1.4, 1.4, MD, .2)
    for s in (1, -1):
        radiator_wing((s * 3.6, 9.8, 7.5), (0, 0, -1), (s * .25, 1, 0), 10, 8, ribs=8)
        for z in (6.5, 2.5, -1.5): truss((s * 3.5, 6.6, z), (s * 4.9, 13.5, z), .35, FR, 3, 5, nodes=False)
    sweep([(0, 7, 8.5), (0, 5.4, 10.6), (0, 3, 13)], [(-.9, -.4), (.9, -.4), (.9, .4), (.7, .4), (.7, -.2), (-.7, -.2), (-.7, .4), (-.9, .4)], MW, up=X)
    run([(0, 2.9, 13.1), (0, 2.0, 13.25)], .5, MD, 8, 1)
    run([(3.0, 6.7, -6.4), (1.0, 7.0, -9), (.9, 6.4, -14), (1.4, 5.5, -18.6)], .08, MD, 5, 3)
    flood((3.8, 10.0, -1.3), (0, 0, -1), .6, 1.1); flood((-3.8, 10.0, -1.3), (0, 0, -1), .6, 1.1); flood((0, 7.6, -16.2), (0, 0, -1), .9, .9)
    tube((2.5, 9.8, 6.6), (2.5, 12.5, 6.6), .1, FR, 6); strobe((2.5, 12.6, 6.6), .15)
    for s in (1, -1): box(s * 3, 6.0, -6.55, .8, .2, .1, ES)
    return emit('He3Harvester', 40)

@obj
def Refinery():
    # 50 m volatiles refinery: four cryo tanks with cage ladders and top catwalks, two spherical stores, distillation
    # column with platforms, pipe rack with valves, radiator bank, floods, decals.
    box(0, .25, 0, 50, .5, 40, CS)
    for x in (-19, -11):
        for z in (-11, 11):
            lathe([(4, .5), (4, 13), (3.4, 15), (2.0, 16.2), (0, 16.6)], MW, 32, cx=x, cz=z)
            for y in (4, 9): lathe([(4.06, y), (4.06, y + .5)], FS, 32, cx=x, cz=z, caps=(0, 0))
            for y in (.9, 12.6): lathe([(4.08, y), (4.08, y + .25)], FR, 32, cx=x, cz=z, caps=(0, 0))
            cbox(x, 1.6, z + 3.9, 1.2, 2.2, .3, MD, .1)
            label((x, 6.6, z + (4.03 if z > 0 else -4.03)), (0, 0, 1 if z > 0 else -1), 3.0, 1.5, 3 if x < -15 else 0)
            ladder((x + 4.15, .5, z), (x + 4.15, 13.2, z), .55)
            hoop((x, 13.3, z), 3.6, 24, rect(.9, .08), MG); rail([(x + 3.9 * cos(a), 13.3, z + 3.9 * sin(a)) for a in lin(12, 0, tau)], 1.0, post=2.5)
            for k in range(4): a = tau * k / 4 + .4; tube((x + 4.0 * cos(a), .5, z + 4.0 * sin(a)), (x + 4.3 * cos(a), .5, z + 4.3 * sin(a)), .4, CS, 8)
    for z in (-10, 10):
        sphere((4, 7.5, z), 5.2, MW, 32, 16)
        hoop((4, 7.5, z), 5.25, 32, rect(.12, .35), FR)
        for i in range(8):
            a = tau * i / 8; tube((4 + 4.6 * cos(a), .5, z + 4.6 * sin(a)), (4 + 4.2 * cos(a), 7.4, z + 4.2 * sin(a)), .22, FR, 6)
        label((4, 8.8, z + (5.0 if z > 0 else -5.0)), (0, 0, 1 if z > 0 else -1), 2.4, 1.2, 1)
    lathe([(1.7, .5), (1.7, 28), (1.2, 29), (0, 29.2)], MW, 24, cx=14, cz=-6)
    for y in (8, 16, 24):
        lathe([(1.7, y), (3.0, y), (3.0, y + .15), (1.7, y + .15)], MG, 18, cx=14, cz=-6, caps=(0, 0))
        rail([(14 + 3.0 * cos(a), y + .15, -6 + 3.0 * sin(a)) for a in lin(10, 0, tau)], 1.0, post=2.2)
    ladder((15.75, .5, -6), (15.75, 28, -6), .55)
    strobe((14, 29.4, -6), .2)
    for x in lin(6, -14, 16):
        for s in (1, -1): beam((x, .5, s * 2.2), (x, 7, s * 2.2), .35, .35, FR)
        beam((x, 7, -2.4), (x, 7, 2.4), .3, .3, FR); beam((x, 4.5, -2.4), (x, 4.5, 2.4), .25, .25, FR)
        beam((x, .6, -2.2), (x, 4.4, 2.2), .12, .12, FR)
    for k, (z, y, r, m) in enumerate(((-1.4, 7.5, .35, MW), (-.5, 7.5, .3, FS), (.4, 7.45, .25, MC), (1.3, 7.5, .35, MW), (-1, 5.0, .4, FS), (1, 5.0, .3, MW))):
        tube((-14, y, z), (16, y, z), r, m, 10, caps=(0, 0))
        for x in (-6, 4, 11): tube((x - .25, y, z), (x + .25, y, z), r * 1.35, FR, 10, up=Y)
    for x in (-3, 9):
        disc((x, 8.25, -1.4), .3, HZ, 10, 'Y', .08); tube((x, 7.85, -1.4), (x, 8.2, -1.4), .05, FR, 5)
    run([(-14, 7.5, -1.4), (-15.5, 7.6, -3), (-15, 6, -7), (-15, 1.5, -7.1)], .35, MW, 8, 3)
    for z in lin(5, -15, 15): radiator_wing((19, 1.5, z), (1, 0, 0), (0, 1, 0), 5.5, 9, ribs=7)
    for p, d in (((-24, 6, 0), (1, 0, 0)), ((24, 6, -18), (-1, 0, .5)), ((0, 6, 19), (0, 0, -1))):
        truss((p[0], .5, p[2]), (p[0], p[1], p[2]), .5, FR, 3, 5, nodes=False); flood((p[0], p[1] + .3, p[2]), d, .5, 1.0)
    return emit('Refinery', 40)

@obj
def Printer():
    # 30 m regolith-sintering gantry printing a barrel vault course by course: finished courses with V-grooved bead
    # seams, the current course part-laid and glowing behind the nozzle, box-truss legs on bogies running on rails,
    # truss bridge with drag chain, telescoping print mast, feed hopper with regolith heap and hose, control cabin.
    ro, ri, dth = 8.9, 8.0, radians(3.2)
    def course(t0, t1, z0, z1, m=CS):
        e = radians(.35)
        sec = [(ri * cos(t0), ri * sin(t0)), (ro * .995 * cos(t0), ro * .995 * sin(t0)), (ro * cos(t0 + e), ro * sin(t0 + e)),
               (ro * cos(t1 - e), ro * sin(t1 - e)), (ro * .995 * cos(t1), ro * .995 * sin(t1)), (ri * cos(t1), ri * sin(t1))]
        sweep([(0, 0, z0), (0, 0, z1)], sec, m)
    nfull = 19
    for k in range(nfull):
        course(k * dth, (k + 1) * dth, 10, -10); course(pi - (k + 1) * dth, pi - k * dth, 10, -10)
    tc = nfull * dth
    course(tc, tc + dth, 10, -4.0); course(pi - tc - dth, pi - tc, 10, 3.0)
    tm = tc + dth * .5; rm = (ro + ri) / 2; nx, ny = rm * cos(tm), rm * sin(tm); pz = -4.3
    sweep([(0, 0, -1.6), (0, 0, -4.05)], [((rm + .02) * cos(a) + .5 * (ro - ri) * .6 * cos(a) * k, (rm + .02) * sin(a) + .5 * (ro - ri) * .6 * sin(a) * k)
          for a, k in ((tc + dth * .2, -1), (tc + dth * .2, 1), (tc + dth * .8, 1), (tc + dth * .8, -1))], EA, caps=(0, 1))
    ny = (ro + .1) * sin(tm) + .3
    for x in (-10.2, 10.2): cbox(x, .35, 0, 2.4, .7, 22, CS, .25)
    box(0, .15, 0, 20, .3, 22, CS)
    for sx in (1, -1):
        cbox(sx * 12, .15, 0, .9, .3, 29, CS, .1)
        for z in lin(14, -14, 14): box(sx * 12, .33, z, 1.6, .12, .3, CS)
        for k in (-1, 1): beam((sx * 12 + k * .35, .45, -14.5), (sx * 12 + k * .35, .45, 14.5), .12, .2, FR, caps=(1, 1))
        for sz in (1, -1):
            truss((sx * 12, 1.4, sz * 13), (sx * 12, 16, sz * 13), 1.1, MW, 4, 12)
            cbox(sx * 12, .95, sz * 13, 1.6, .9, 2.4, MD, .15)
            for z in (-.7, .7): disc((sx * 12.85, .7, sz * 13 + z), .35, FR, 10, 'X', .15)
            flood((sx * 12.0, 15.6, sz * 12.2), (-sx * .7, 0, -sz * .7), .8, 1.0)
        cbox(sx * 12, 16.6, 0, 1.0, 1.4, 28.4, FR, .15); beam((sx * 12, 17.35, -14), (sx * 12, 17.35, 14), .3, .15, MD)
    truss((-12.6, 17.7, -1.5), (12.6, 17.7, -1.5), 1.5, MW, 4, 16)
    box(0, 17.7, -.73, 24, .5, .04, HZ); box(0, 17.7, -2.27, 24, .5, .04, HZ)
    for i in range(30): x = -11 + i * .55; cbox(x, 18.55, -1.0, .45, .22, .3, MD, .04)
    px = nx
    cbox(px, 16.7, pz, 2.2, 1.8, 2.4, MD, .25); cbox(px, 17.9, pz, 1.0, .6, .8, MW, .1); label((px, 16.7, pz - 1.21), (0, 0, -1), 1.4, .7, 1)
    for k, (w, y0, y1) in enumerate(((.7, 15.8, 13.0), (.55, 13.2, 10.8), (.42, 11.0, ny + 1.3))):
        cbox(px, (y0 + y1) / 2, pz, w, w, y0 - y1, (FR, MW, FR)[k], .06, rx=pi / 2)
    lathe([(.5, ny + 1.3), (.42, ny + .9), (.18, ny + .55), (.07, ny + .02)], MD, 12, cx=px, cz=pz)
    disc((px, ny, pz), .09, EA, 8, 'Y', .05)
    cbox(-12, 3, 15.5, 3, 4, 3, MW, .3); lathe([(.3, 5), (1.8, 7.5), (1.8, 8)], MW, 16, cx=-12, cz=15.5, caps=(1, 0))
    mk = mark(); bumpy_lathe([(3.4, -.1), (2.7, .8), (1.6, 1.7), (.4, 2.3), (.05, 2.35)], RG, 24, .07, 2); xform(mk, TR(-8.5, 0, 15.5))
    truss((-9.0, 1.0, 15.5), (-11.8, 7.8, 15.5), .6, FR, 3, 5, nodes=False)
    sweep(cr([(-12, 5, 14), (-12, 15, 12), (-6, 17.8, 4), (2, 18.6, -1.0), (px, 18.2, pz + .6)], 4), circ(.18, 6), MD)
    cbox(10.8, 1.8, 15.2, 3.4, 3.0, 2.8, MW, .3); box(10.8, 2.2, 13.79, 2.6, 1.0, .02, EW); label((12.51, 2.0, 15.2), (1, 0, 0), 1.6, .8, 0)
    for sx in (1, -1): strobe((sx * 12, 17.3, 14.3), .2)
    return emit('Printer', 40)

@obj
def ReactorCap():
    # 25 m buried fission reactor: conical regolith shield berm in a sintered gabion ring, ribbed ceramic shield cap with
    # hatch and instrument mast, four booms carrying accordion-folded radiator panels fed by coolant loops, exclusion
    # fence with chain, radiation signage, control kiosk.
    bumpy_lathe([(12.6, -.4), (12.4, .3), (11.0, 1.2), (9.4, 2.3), (7.9, 3.5), (6.7, 4.6), (6.3, 4.95)], RG, 72, .025, 3)
    for i in range(36):
        a = tau * (i + .5) / 36; cbox(12.75 * cos(a), .45, 12.75 * sin(a), 2.15, .9 + .2 * (i % 3 == 0), 1.0, CS, .12, ry=-(a + pi / 2))
    lathe([(6.3, 4.95), (6.45, 5.1), (6.45, 5.5), (6.0, 5.65), (5.85, 5.7), (0, 5.75)], CW, 48)
    for i in range(16): a = tau * i / 16; cbox(5.4 * cos(a), 5.82, 5.4 * sin(a), 1.0, .22, .3, CW, .06, ry=-a)
    disc((0, 5.78, 0), 2.4, HZ, 32, 'Y', .06); disc((0, 5.86, 0), 1.6, MD, 24, 'Y', .1); bolts((0, 5.9, 0), 1.45, 16, FR, .05, .06)
    truss((-2.6, 5.8, -2.6), (-2.6, 10.8, -2.6), .45, FR, 3, 6); dish_ant((-2.6, 10.9, -2.6), .6, (.4, 1, .2)); strobe((-2.6, 11.4, -2.6), .12)
    label((0, 5.95, 2.0), (0, 1, 0), 1.6, .8, 2, up=Z)
    for i in range(4):
        a = tau * i / 4 + tau / 8; d = Vector((cos(a), 0, sin(a))); sd = Vector((-d.z, 0, d.x))
        truss(d * 6.2 + Y * 5.6, d * 12.4 + Y * 3.4, .6, FR, 3, 6)
        tube(d * 12.4 + Y * .2, d * 12.4 + Y * 3.4, .18, MW, 8)
        tube(d * 9.3 + Y * 2.6, d * 9.3 + Y * 4.6, .14, MW, 8)
        for k in range(3):
            if k == 0: p0 = d * 6.9 + Y * 4.8 - sd * .4
            ang = (.45 if k % 2 == 0 else -.45); along = (d * cos(ang) + sd * sin(ang)).normalized()
            radiator_wing(p0, along, (0, 1, 0), 2.0, 5.8, ribs=3); p0 = p0 + along * 2.0
        for s in (1, -1): run([tuple(d * 5.7 + Y * 5.6 + sd * .3 * s), tuple(d * 6.4 + Y * 6.4 + sd * .3 * s), tuple(d * 6.8 + Y * 10.6 + sd * .3 * s)], .1, MC, 6, 2)
    posts = [Vector((13.5 * cos(tau * i / 12), 0, 13.5 * sin(tau * i / 12))) for i in range(12)]
    for i, p in enumerate(posts):
        tube(p, p + Y * 2.2, .08, MW, 6); strobe(p + Y * 2.25, .1)
        q = posts[(i + 1) % 12]; cable(p + Y * 1.5, q + Y * 1.5, .35, .02, HZ, 6, 4)
        if i % 3 == 0: d = Vector((p.x, 0, p.z)).normalized(); label(p + Y * 1.2 + d * .09, d, .7, .35, 2)
    cbox(10.0, .9, -10.0, 2.0, 1.8, 1.4, MW, .2, ry=-pi / 4); label((10.7, 1.2, -9.3), (1, 0, 1), 1.0, .5, 2)
    return emit('ReactorCap', 40)

@obj
def PowerPylon():
    # 30 m lattice transmission tower: tapering L-section legs with gusset plates, ties, X-bracing, triangular-truss
    # cross-arms, 8-disc insulator strings with yokes and conductor stubs, climbing ladder, footings, signage.
    def leg(y, sx, sz): k = 3.2 - 2.5 * y / 27; return Vector((sx * k, y, sz * k))
    L = lin(9, 0, 27); C = ((1, 1), (1, -1), (-1, -1), (-1, 1))
    for sx, sz in C:
        beam(leg(0, sx, sz), leg(27, sx, sz), .32, .08, MW, up=Vector((sx, 0, -sz))); beam(leg(0, sx, sz), leg(27, sx, sz), .32, .08, MW, up=Vector((sx, 0, sz)))
    for j in range(9):
        for k in range(4):
            a, b = C[k], C[(k + 1) % 4]
            beam(leg(L[j + 1], *a), leg(L[j + 1], *b), .14, .14, FR, caps=(0, 0))
            beam(leg(L[j], *a), leg(L[j + 1], *b), .1, .1, FR, caps=(0, 0)); beam(leg(L[j], *b), leg(L[j + 1], *a), .1, .1, FR, caps=(0, 0))
            m = (leg(L[j], *a) + leg(L[j + 1], *b)) / 2 * .5 + (leg(L[j], *b) + leg(L[j + 1], *a)) / 4
            box(m.x, m.y, m.z, .22, .22, .22, MD)
        for sx, sz in C: p = leg(L[j + 1], sx, sz); cbox(p.x, p.y, p.z, .5, .5, .06, MD, .1, ry=pi / 4 * sx * sz)
    for y, w in ((24, 8.5), (26.5, 6)):
        for s in (1, -1): truss((s * .9, y, 0), (s * w, y, 0), .7, MW, 3, int(w / .9))
    for x in (-8, 8, -5.5, 5.5):
        y0 = 24 if abs(x) > 7 else 26.5
        tube((x, y0 - .35, 0), (x, y0 - .6, 0), .05, FR, 5)
        for k in range(8): disc((x, y0 - .75 - .28 * k, 0), .2, CW, 10, 'Y', .07)
        tube((x, y0 - .65, 0), (x, y0 - 3.0, 0), .05, MD, 5, caps=(0, 0)); cbox(x, y0 - 3.1, 0, .5, .14, .2, FR, .04)
        for s in (1, -1): cable((x, y0 - 3.15, 0), (x, y0 - 3.6, s * 3.9), .25, .06, MD, 6, 6)
    tube((0, 27, 0), (0, 30, 0), .12, MW, 6); strobe((0, 30.05, 0), .16)
    ladder(leg(.5, 1, 1) + Vector((.25, 0, -.25)), leg(26.5, 1, 1) + Vector((.25, 0, -.25)), .45)
    for sx, sz in C:
        cbox(sx * 3.2, .3, sz * 3.2, 1.6, .6, 1.6, CS, .15)
        for k in range(4): a = tau * k / 4 + pi / 4; tube((sx * 3.2 + .55 * cos(a), .6, sz * 3.2 + .55 * sin(a)), (sx * 3.2 + .55 * cos(a), .7, sz * 3.2 + .55 * sin(a)), .05, FR, 6)
    label(leg(2.5, 1, -1) * .985 + Vector((0, 0, 0)), (1, 0, -1), .7, .35, 6); label(leg(2.5, -1, 1) * .985, (-1, 0, 1), .7, .35, 1)
    return emit('PowerPylon', 40)

@obj
def Dish():
    # 20 m deep-space comms antenna: sintered pedestal with door and stair, azimuth bearing ring and turntable, box-truss
    # yoke with elevation bearings and gear sector, ribbed reflector in panel rings, backing truss (ribs, hoops,
    # diagonals), quadripod feed legs, feed horn and subreflector, counterweight, cable runs, decals.
    lathe([(2.8, 0), (2.6, .5), (2.4, 1.2), (1.9, 6.0), (2.2, 6.2), (2.2, 6.5), (0, 6.5)], CS, 24)
    cbox(0, 1.3, 2.45, 1.0, 2.2, .3, MD, .1, rx=-.06); label((0, 2.9, 2.28), (0, -.06, 1), .9, .45, 0)
    for i in range(6): cbox(1.6, .15 + .3 * i, 4.6 - .4 * i, 1.0, .1, .38, MG, .02)
    rail([(2.15, .15, 4.6), (2.15, 1.65, 2.6)], 1.0)
    hoop((0, 6.55, 0), 2.15, 32, rect(.3, .2), MD); bolts((0, 6.65, 0), 2.0, 24, FR, .05, .06)
    cbox(0, 7.0, 0, 3.8, 1.0, 3.8, MW, .4)
    for s in (1, -1):
        truss((s * 1.6, 7.4, 0), (s * 1.6, 10.3, 0), 1.0, MW, 4, 3)
        tube((s * 1.2, 10.5, 0), (s * 2.1, 10.5, 0), .55, MD, 14, up=Y); disc((s * 2.15, 10.5, 0), .35, FR, 12, 'X', .1)
    cbox(0, 7.9, 1.6, 2.2, .8, .7, MD, .1); label((0, 7.9, 1.96), (0, 0, 1), 1.0, .5, 1)
    run([(1.0, .3, 2.3), (1.6, 3.5, 1.8), (1.7, 6.6, 1.7), (1.2, 7.6, 1.4)], .07, MD, 5, 3)
    mk = mark()
    for k, (r0, r1) in enumerate(((.6, 3.0), (3.0, 5.6), (5.6, 8.0), (8.0, 10.0))):
        lathe([(r, r * r / 36) for r in lin(4, r0, r1)], 'metal_reflector', 48, caps=(0, 0))
        hoop((0, r1 * r1 / 36 + .02, 0), r1, 48, rect(.06, .05), FR)
    for i in range(24): a = tau * i / 24; sweep([(r * cos(a), r * r / 36 + .025, r * sin(a)) for r in lin(4, .6, 10)], rect(.04, .03), FR, caps=(0, 0))
    for i in range(16):
        a = tau * i / 16; sweep([(r * cos(a), r * r / 36 - .1 - .5 * (1 - r / 10), r * sin(a)) for r in lin(5, 1.0, 9.8)], rect(.12, .5), FR, up=Y, caps=(0, 0))
        b = a + tau / 16
        for r0, r1 in ((3.5, 6.0), (6.0, 8.6)): tube((r0 * cos(a), r0 * r0 / 36 - .6, r0 * sin(a)), (r1 * cos(b), r1 * r1 / 36 - .4, r1 * sin(b)), .05, FR, 4, caps=(0, 0))
    for r in (3.5, 6.0, 8.6): hoop((0, r * r / 36 - .55 * (1 - r / 12), 0), r, 32, rect(.14, .14), FR)
    lathe([(1.4, -1.6), (1.4, -.1), (0, -.1)], MW, 16)
    cbox(0, -2.2, 0, 2.6, 1.2, 1.6, MD, .15)
    for i in range(4):
        a = tau * i / 4 + tau / 8; tube((9.6 * cos(a), 2.55, 9.6 * sin(a)), (.5 * cos(a), 8.4, .5 * sin(a)), .1, FR, 6)
    lathe([(.25, 7.4), (.55, 8.4), (.6, 8.5)], FR, 12); lathe([(.9, 8.75), (.9, 8.95), (0, 8.85)], MW, 20); disc((0, 8.6, 0), .6, MD, 12, 'Y', .1)
    xform(mk, TR(0, 10.5, 0) @ RX(-radians(38)))
    return emit('Dish', 50)

@obj
def Telescope():
    # 25 m far-side optical telescope: sintered pier with door, fork mount with bearings and drive, open Serrurier truss
    # with node collars and middle ring, hex-segmented primary in a ribbed cell, spider vanes, secondary housing,
    # baffle, cable wraps, floods, decals.
    lathe([(3.2, 0), (3.0, .6), (2.8, 1.0), (2.6, 5.5), (0, 5.5)], CS, 32)
    cbox(0, 1.2, 2.72, 1.0, 2.0, .3, MD, .1); label((0, 2.7, 2.62), (0, 0, 1), .9, .45, 0)
    lathe([(3.4, 5.5), (3.5, 5.6), (3.5, 6.2), (3.4, 6.3), (0, 6.3)], MW, 32); bolts((0, 6.3, 0), 3.2, 24, FR, .05, .06)
    for s in (1, -1):
        cbox(s * 3.6, 9.35, 0, .9, 6.3, 2.0, MW, .3); cbox(s * 3.6, 7.0, 0, 1.0, 1.0, 2.2, MD, .2)
        label((s * 4.06, 9.0, 0), (s, 0, 0), 1.4, .7, 4 if s > 0 else 5)
        run([(s * 3.2, 6.4, 1.0), (s * 3.2, 9.0, 1.05), (s * 3.2, 12.0, .6)], .06, MD, 5, 2)
    mk = mark()
    hoop((0, 0, 0), 3.4, 32, rect(.6, 1.2), MD); lathe([(3.2, -.6), (0, -.6)], MD, 24)
    for i in range(12): a = tau * i / 12; beam((.5 * cos(a), -.8, .5 * sin(a)), (3.2 * cos(a), -.8, 3.2 * sin(a)), .12, .3, FR, caps=(0, 0))
    hx = .56
    for q in range(-4, 5):
        for rr in range(-4, 5):
            x = hx * 1.732 * (q + rr / 2); z = hx * 1.5 * rr
            if .4 < hypot(x, z) < 3.0: disc((x, .1 + (x * x + z * z) / 60, z), hx * .96, 'metal_reflector', 6, 'Y', .12)
    for y in (7.5, 15): hoop((0, y, 0), 3.4, 32, rect(.4, .8), FR)
    for i in range(8):
        a = tau * i / 8; b = a + tau / 8
        for y0, y1 in ((.4, 7.3), (7.7, 14.6)):
            for p, q in ((a, b), (b, a)): tube((3.4 * cos(p), y0, 3.4 * sin(p)), (3.4 * cos(q), y1, 3.4 * sin(q)), .09, FR, 6)
        for y in (.4, 7.5, 14.6): tube((3.4 * cos(a), y - .15, 3.4 * sin(a)), (3.4 * cos(a), y + .15, 3.4 * sin(a)), .16, MD, 6)
    for i in range(4): a = tau * i / 4; beam((3.3 * cos(a), 15, 3.3 * sin(a)), (0, 15, 0), .04, .35, FR)
    tube((0, 14.2, 0), (0, 15.4, 0), .7, MD, 16); disc((0, 14.15, 0), .62, 'metal_reflector', 16, 'Y', .04)
    for s in (1, -1): tube((s * 3.0, 0, 0), (s * 3.95, 0, 0), .65, MD, 16, up=Y); disc((s * 3.98, 0, 0), .45, FR, 12, 'X', .06)
    run([(2.6, -.6, 1.2), (2.9, 4.0, 1.4), (3.0, 9.0, 1.5), (.7, 14.4, .2)], .04, MD, 4, 3)
    xform(mk, TR(0, 12, 0) @ RX(-radians(35)) @ TR(0, -4, 0))
    for s in (1, -1): flood((s * 3.2, 1.0, 4.2), (0, 0, -1), -.35, .6)
    return emit('Telescope', 50)

@obj
def Monument():
    # Preserved Apollo-era LM descent stage on a patch of original regolith inside a mullioned glass vitrine on a
    # stepped sintered plinth: crinkled gold-Kapton sides with black/silver bays, descent engine, foil-wrapped primary
    # struts, secondary struts, footpads with contact probes, front-leg ladder and porch, faded flag, plaques.
    box(0, .15, 0, 13, .3, 13, CS); cbox(0, .75, 0, 12, .9, 12, CS, .2, ry=0)
    for s in (1, -1): cbox(0, .35, s * 6.35, 4.0, .3, .5, CS, .05)
    label((0, .8, 6.015), (0, 0, 1), 2.6, .65, 7); box(0, 1.17, 6.02, 3.2, .06, .04, 'emit_banner')
    y0 = 1.2; W, H = 5.0, 7.0
    mk = mark(); bumpy_lathe([(4.9, -.02), (4.0, .05), (2.0, .08), (0, .06)], RG, 32, .02, 1); xform(mk, TR(0, y0, 0))
    for nx, nz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        if nx: face([(nx * W, y0, -W), (nx * W, y0, W), (nx * W, y0 + H, W), (nx * W, y0 + H, -W)], GV)
        else: face([(-W, y0, nz * W), (W, y0, nz * W), (W, y0 + H, nz * W), (-W, y0 + H, nz * W)], GV)
    face([(-W, y0 + H, -W), (W, y0 + H, -W), (W, y0 + H, W), (-W, y0 + H, W)], GV)
    for sx in (1, -1):
        for sz in (1, -1): cbox(sx * W, y0 + H / 2, sz * W, .16, .16, H, FR, .04, rx=pi / 2)
        beam((sx * W, y0 + H, -W), (sx * W, y0 + H, W), .12, .12, FR); beam((-W, y0 + H, sx * W), (W, y0 + H, sx * W), .12, .12, FR)
        for t in (-W / 3, W / 3):
            beam((sx * W, y0, t), (sx * W, y0 + H, t), .05, .05, FR, caps=(0, 0)); beam((t, y0, sx * W), (t, y0 + H, sx * W), .05, .05, FR, caps=(0, 0))
            beam((sx * W, y0 + H, t), (-sx * W, y0 + H, t), .05, .05, FR, caps=(0, 0))
        beam((sx * W, y0 + .05, -W), (sx * W, y0 + .05, W), .08, .06, ES); beam((-W, y0 + .05, sx * W), (W, y0 + .05, sx * W), .08, .06, ES)
        cbox(sx * W, y0 + .12, 0, .3, .24, 10.2, MD, .05); cbox(0, y0 + .12, sx * W, 10.2, .24, .3, MD, .05)
    # descent stage: crinkled octagon, gold Kapton with black and silver bays
    mk_ls = mark()
    r = np.random.default_rng(69); cy0, cy1, R8 = y0 + .95, y0 + 2.55, 2.0
    for i in range(8):
        a0 = tau * i / 8 + tau / 16; a1 = a0 + tau / 8; m = FG if i % 2 == 0 else (FS if i in (1, 5) else MD)
        rows = []
        for y in lin(4, cy0, cy1):
            rows.append([(R8 * (1 + .025 * (r.random() - .5) * (0 < j < 4) * (cy0 < y < cy1)) * cos(a0 + (a1 - a0) * j / 4), y + .03 * (r.random() - .5) * (cy0 < y < cy1),
                          R8 * (1 + .025 * (r.random() - .5) * (0 < j < 4) * (cy0 < y < cy1)) * sin(a0 + (a1 - a0) * j / 4)) for j in range(5)])
        grid(rows, m, close=False, orient=False, flip=True)
    lathe([(R8 * 1.02, cy1), (R8 * .98, cy1 + .06), (0, cy1 + .08)], FG, 8, a0=tau / 16); lathe([(R8 * 1.0, cy0), (0, cy0 - .05)], FS, 8, a0=tau / 16)
    for i in range(4):
        a = tau * i / 4 + tau / 8; box(1.3 * cos(a), cy1 + .2, 1.3 * sin(a), .5, .3, .5, MD)
    lathe([(.42, cy0 - .02), (.38, cy0 - .2), (.55, cy0 - .55), (.68, cy0 - .78)], MD, 16, caps=(0, 0))
    lathe([(.4, cy0 - .2), (.52, cy0 - .55), (.64, cy0 - .76)], MD, 16, caps=(0, 0), orient=False, flip=True)
    for i in range(4):
        a = tau * i / 4; d = Vector((cos(a), 0, sin(a))); b = Vector((0, y0, 0)); side = Vector((-d.z, 0, d.x))
        foot = b + d * 3.55 + Y * .32
        tube(b + d * 1.95 + Y * 2.3, foot, .09, FG, 8)
        tube(b + d * 2.9 + Y * 1.0, foot, .06, FR, 8)
        for s in (1, -1): tube(b + d * 1.95 + side * .95 * s + Y * 1.05, b + d * 3.25 + Y * .72, .04, FS, 6)
        tube(b + d * 1.95 + Y * 1.0, b + d * 3.25 + Y * .72, .035, FS, 6)
        footpad(b + d * 3.6 + Y * .02, .46, FS)
        if i != 1: tube(b + d * 3.7 + Y * .06, b + d * 4.1 + Y * .02, .012, FR, 4, caps=(0, 0))
    for k in lin(8, y0 + .45, y0 + 2.05):
        t = (k - y0 - .3) / 1.85; p = Vector((0, k, 2.0 + 1.55 * (1 - t)))
        beam(p + X * .3, p - X * .3, .035, .03, FS)
    for x in (-.32, .32): tube((x, y0 + .4, 3.65), (x, y0 + 2.1, 2.05), .025, FS, 5)
    box(0, y0 + 2.12, 2.25, .9, .05, .6, FS)
    tube((2.6, y0, 2.8), (2.6, y0 + 2.6, 2.8), .025, FS, 6); tube((2.6, y0 + 2.55, 2.8), (3.8, y0 + 2.55, 2.8), .015, FS, 4)
    face([(2.62, y0 + 1.75, 2.8), (3.8, y0 + 1.75, 2.8), (3.8, y0 + 2.53, 2.8), (2.62, y0 + 2.53, 2.8)], 'ceramic_flag', [(0, 0), (1, 0), (1, 1), (0, 1)])
    label((0, y0 + 2.0, 1.97), (0, 0, 1), .8, .4, 7)
    xform(mk_ls, TR(0, y0, 0) @ Matrix.Diagonal((1.22, 1.22, 1.22, 1)) @ TR(0, -y0, 0))
    for sx in (1, -1):
        for sz in (1, -1): tube((sx * 6.2, 1.2, sz * 6.2), (sx * 6.2, 2.0, sz * 6.2), .14, MD, 10); disc((sx * 6.2, 2.02, sz * 6.2), .12, ES, 10, 'Y', .04)
    return emit('Monument', 40)

@obj
def SolarField():
    # One 20 x 10 m single-axis tracking panel on a post (instanced by the hundred): keep it light.
    tube((0, 0, 0), (0, 4.3, 0), .22, MW, 8, caps=(0, 0)); disc((0, .1, 0), .6, CS, 8, 'Y', .2)
    box(0, 4.45, 0, .7, .6, .8, MD)
    tube((-10, 4.75, 0), (10, 4.75, 0), .14, FR, 6, up=Y)
    t = radians(30)
    def P(x, z): return Vector((x, 4.95 - z * sin(t), z * cos(t)))
    face([P(-10, -5), P(10, -5), P(10, 5), P(-10, 5)], PV, [(0, 0), (20, 0), (20, 10), (0, 10)])
    for z in (-4.9, 4.9): beam(P(-10, z) - Vector((0, .08, 0)), P(10, z) - Vector((0, .08, 0)), .08, .12, FR, caps=(0, 0))
    for x in lin(4, -9.5, 9.5): beam(P(x, -5) - Vector((0, .1, 0)), P(x, 5) - Vector((0, .1, 0)), .06, .1, FR, caps=(0, 0))
    return emit('SolarField', 40)

@obj
def Radiator():
    # 15 m two-wing pumped-loop radiator on a mast with pump skid.
    box(0, .6, 0, 2.6, 1.2, 2.0, MW); tube((0, 1.2, 0), (0, 15, 0), .22, FR, 8)
    for s in (1, -1): radiator_wing((s * .35, 2.6, 0), (s, 0, 0), (0, 1, 0), 6.5, 12)
    disc((0, 15.1, 0), .15, EB, 6, 'Y', .2)
    for s in (1, -1): tube((s * .3, 1.0, .6), (s * 1.2, 2.6, .0), .1, MC, 6)
    return emit('Radiator', 40)

@obj
def Beacon():
    # 3 m surface beacon: sintered base, white post, red strobe, solar tab.
    disc((0, .15, 0), .45, CS, 8, 'Y', .3); tube((0, .3, 0), (0, 2.65, 0), .07, MW, 8)
    lathe([(.16, 2.65), (.16, 2.95), (0, 3.0)], EB, 10); box(.25, 1.9, 0, .02, .5, .35, PV)
    return emit('Beacon', 40)

@obj
def Drone_Hopper():
    # 2 m propulsive survey hopper, origin at its centre: body, propellant spheres, legs, four thrusters, sensor dome.
    lathe([(.0, -.25), (.55, -.22), (.62, .08), (.38, .28), (0, .3)], MW, 12)
    for s in (1, -1): sphere((s * .45, -.05, 0), .25, FS, 10, 5)
    lathe([(.18, .28), (.1, .42), (0, .44)], 'glass_dome', 10)
    for i in range(4):
        a = tau * i / 4 + tau / 8; d = Vector((cos(a), 0, sin(a)))
        tube(d * .5 + Vector((0, -.1, 0)), d * .85 + Vector((0, -.95, 0)), .03, FR, 4); disc(d * .85 + Vector((0, -.97, 0)), .1, MD, 6, 'Y', .04)
        c = d * .62
        lathe([(.12, .0), (.08, -.15)], MD, 8, cx=c.x, cz=c.z, caps=(0, 0)); disc(c + Vector((0, -.16, 0)), .07, EA, 8, 'Y', .02)
    disc((0, .0, .62), .04, ES, 6, 'Z', .02); disc((0, .0, -.62), .04, EB, 6, 'Z', .02)
    return emit('Drone_Hopper', 40)

# ---------------------------------------------------------------- EXPORT
make_materials()
for fn in OBJECTS:
    if not ONLY or fn.__name__ in ONLY: fn()
if not ONLY or 'ROCKS' in ONLY: ROCKS()
if not os.environ.get('NOTEX'): make_maps()
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format='GLB', export_yup=True, export_apply=True,
                          export_image_format='AUTO', export_vertex_color='MATERIAL', export_cameras=False, export_lights=False, export_animations=False)
def strip_colors(path, keep):
    """Keep COLOR_0 only on primitives whose material multiplies by it (the dusty light materials)."""
    import json, struct
    d = open(path, 'rb').read(); n = struct.unpack_from('<I', d, 12)[0]; j = json.loads(d[20:20 + n]); rest = d[20 + n:]
    for m in j['meshes']:
        for p in m['primitives']:
            if j['materials'][p['material']]['name'] not in keep: p['attributes'].pop('COLOR_0', None)
    js = json.dumps(j, separators=(',', ':')).encode(); js += b' ' * (-len(js) % 4)
    open(path, 'wb').write(struct.pack('<4sII', b'glTF', 2, 20 + len(js) + len(rest)) + struct.pack('<I4s', len(js), b'JSON') + js + rest)
strip_colors(os.path.abspath(OUT), DUSTY)
shutil.rmtree(TEX, ignore_errors=True)
for k, v in STATS.items(): print(f'TRIS {k:16s} {v}')
print('GLB', os.path.abspath(OUT), os.path.getsize(os.path.abspath(OUT)) // 1024, 'KiB')
