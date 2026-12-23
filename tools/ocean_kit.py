"""THE DROWNED COAST asset kit -> ocean/ocean_kit.glb (metres, Y-up, road along -Z, origin at road level or the foot).

Run from the project root:  blender -b --factory-startup --python tools/ocean_kit.py
Dev knobs (env): ONLY=Name1,Name2 builds a subset (set OUT too), OUT=path redirects the GLB, RENDER=dir writes a review still per object.

Original designs: sea-wall highway sections, tidal turbines, wave buoys, the dive tunnel and its portal, seabed glass tube,
saddles and launch-shaft rings, kelp, corals and reef rock, drowned old-world towers, sheared-open blocks, a buried street and a broken overpass,
hydrothermal chimneys, a whale and fish, and the Halcyon floating arcology (terraces, spire, solar sails, garden
pontoons, crown ring, ring-road pylons and rails).
Concrete, rust, rock and leaves are baked down from the CC0 Poly Haven scans in nature/polyhaven (tools/polyhaven.py fetches
them, nature/CREDITS.md lists them); the other textures are synthesised with numpy.
emit() welds each part, bevels its hard edges, gives it weighted normals and bakes grime into COLOR_0. Glass goes to
"<id>_glass", which casts no shadow. The GLB import generates the LODs.
Material prefixes drive Godot (ocean.gd _adopt): glass_ (alpha), emit_ (emission), leaf_ (alpha-cut foliage), bio_ (reef life:
COLOR_0 = shade, glow, tint) and kelp_ (alpha-cut, COLOR_0 = shade, sway in units of 3 m), everything else plain PBR.
"""
import bpy, bmesh, json, os, shutil, struct, sys, tempfile
import numpy as np
from math import *
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree

bpy.ops.wm.read_factory_settings(use_empty=True)
ONLY = set(filter(None, os.environ.get('ONLY', '').split(',')))
OUT = os.environ.get('OUT', 'ocean/ocean_kit.glb')
TEX = tempfile.mkdtemp(prefix='ocean_tex_')
PH = 'nature/polyhaven/'
rng = np.random.default_rng(2062)
Y = Vector((0, 1, 0)); X = Vector((1, 0, 0)); Z = Vector((0, 0, 1))

# ---------------------------------------------------------------- textures
def size(n):
    global N, U, Vv
    N = n; U = (np.arange(N) / N)[None, :] * np.ones((N, 1)); Vv = (np.arange(N) / N)[:, None] * np.ones((1, N))
size(512)

def vnoise(n, cx, cy):
    g = rng.random((cy, cx))
    x = np.arange(n) * cx / n; y = np.arange(n) * cy / n
    x0 = x.astype(int); y0 = y.astype(int); fx = x - x0; fy = y - y0
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
    x1 = (x0 + 1) % cx; y1 = (y0 + 1) % cy
    FX = fx[None, :]; FY = fy[:, None]
    return (g[np.ix_(y0, x0)] * (1 - FX) + g[np.ix_(y0, x1)] * FX) * (1 - FY) + \
           (g[np.ix_(y1, x0)] * (1 - FX) + g[np.ix_(y1, x1)] * FX) * FY

def fbm(cx, cy=None, octaves=5, gain=.5):
    cy = cy or cx; s = 0; a = 1; t = 0
    for _ in range(octaves):
        if cx > N or cy > N: break
        s = s + a * vnoise(N, cx, cy); t += a; a *= gain; cx *= 2; cy *= 2
    return s / t

def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def lines(coord, count, width):
    """1 on `count` evenly spaced lines across coord 0..1, falling to 0 over `width` px."""
    d = np.abs(((coord * count + .5) % 1) - .5) / count * N
    return np.clip(1 - d / width, 0, 1)
def cells(n):
    """Tileable Worley noise: distance to the nearest of n x n jittered points, in cell units, and that cell's random."""
    j = rng.random((n, n, 3)); x = U * n; y = Vv * n; ix = x.astype(int); iy = y.astype(int)
    d = np.full((N, N), 9.); c = np.zeros((N, N))
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            p = j[(iy + b) % n, (ix + a) % n]; e = np.hypot(ix + a + .15 + .7 * p[..., 0] - x, iy + b + .15 + .7 * p[..., 1] - y)
            c = np.where(e < d, p[..., 2], c); d = np.minimum(d, e)
    return d, c
def rgb(c): return np.array(c, float)[None, None, :]
def A(m): return m[:, :, None]
def lay(col, c, m):
    """Blend colour c over col by mask m."""
    return col * (1 - A(m)) + (rgb(c) if isinstance(c, tuple) else c) * A(m)

def save_img(name, arr, fmt='JPEG', data=False):
    h, w = arr.shape[:2]
    if arr.ndim == 2: arr = np.repeat(arr[:, :, None], 3, 2)
    if arr.shape[2] == 3: arr = np.dstack([arr, np.ones((h, w))])
    img = bpy.data.images.new(name + '_tmp', w, h, alpha=(fmt == 'PNG'))
    img.pixels.foreach_set(np.clip(arr, 0, 1).astype(np.float32).ravel())
    path = os.path.join(TEX, name + ('.jpg' if fmt == 'JPEG' else '.png'))
    img.filepath_raw = path; img.file_format = fmt; img.save(quality=78)
    bpy.data.images.remove(img)
    img = bpy.data.images.load(path); img.name = name
    if data: img.colorspace_settings.name = 'Non-Color'
    return img

def scan(path, tile=1):
    """A Poly Haven map box-filtered to N px (repeated `tile` times each way), rows from the bottom, stored values."""
    img = bpy.data.images.load(os.path.abspath(PH + path)); w, h = img.size
    a = np.empty(w * h * 4, np.float32); img.pixels.foreach_get(a); bpy.data.images.remove(img)
    a = a.reshape(h, w, 4)[:, :, :3]; k = w * tile // N
    if k > 1: a = a[:h // k * k, :w // k * k].reshape(h // k, k, w // k, k, 3).mean((1, 3))
    return np.tile(a, (tile, tile, 1)).astype(float)

def pbr(name, col, h, rough, metal=0.0, ao=None, s=3.0, nor=None, half=False):
    """col (N,N,3) sRGB, h height 0..1, rough/metal/ao scalars or (N,N), nor an optional scanned normal map under the height."""
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * s; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * s
    if nor is not None: gx = gx - (nor[:, :, 0] * 2 - 1) * 1.3; gy = gy - (nor[:, :, 1] * 2 - 1) * 1.3
    l = np.sqrt(gx * gx + gy * gy + 1)
    nm = np.dstack([-gx / l, -gy / l, 1 / l]) * .5 + .5
    one = np.ones((N, N))
    orm = np.dstack([one if ao is None else ao * one, rough * one, metal * one])[::2, ::2]
    if half: nm = nm[::2, ::2]
    save_img(name + '_a', col); save_img(name + '_n', nm, data=True); save_img(name + '_orm', orm, data=True)

def concrete(tile):
    d = 'concrete_layers_02/concrete_layers_02_'
    return scan(d + 'diff_1k.jpg', tile), scan(d + 'nor_gl_1k.jpg', tile), scan(d + 'rough_1k.jpg', tile)[:, :, 0]

def tex_seawall():
    # Board-marked concrete, tile 12 m: 1.5 m lifts, a construction joint per section, tie holes, salt runs, rust weeps, cracks.
    size(1024); c, n, r = concrete(2)
    lift = lines(Vv, 8, 1.6); joint = lines(U, 1, 5.); half = lines(U, 2, 1.8)
    tie = 1 - np.clip(np.hypot(((U * 8) % 1 - .5) / 8, ((Vv * 8) % 1 - .5) / 8) * N / 3.2 - .3, 0, 1)
    big = fbm(3, 3, 5); runs = ss(.52, .75, fbm(56, 2, 4)) * ss(.35, .6, fbm(6, 6, 3)); salt = ss(.55, .8, fbm(40, 3, 4)) * ss(.5, .7, fbm(5, 7, 3))
    crack = ss(.006, .0, np.abs(fbm(4, 4, 5) - .5)) * ss(.56, .7, fbm(3, 3, 2)); rust = ss(.62, .8, fbm(64, 3, 3)) * ss(.55, .7, fbm(8, 6, 2))
    col = c * A(.72 + .5 * big)
    col = lay(col, (.2, .21, .19), .4 * runs); col = lay(col, (.74, .75, .72), .45 * salt); col = lay(col, (.36, .2, .1), .6 * rust)
    dark = np.clip(.45 * lift + .85 * joint + .4 * half + .8 * tie + .4 * crack, 0, .9)
    pbr('seawall', col * A(1 - dark), .5 - .5 * (joint + tie + .5 * crack + .4 * lift + .3 * half), np.clip(r * .55 + .42 - .25 * runs, .3, 1), 0., 1 - .5 * dark, 3., n)

def tex_ruin():
    # The same concrete after sixty years under water, tile 6 m: algae film, encrusting colonies, barnacles, rust.
    size(1024); c, n, _ = concrete(1); big = fbm(4, 4, 5); alg = ss(.42, .66, fbm(7, 9, 6)); f, k = cells(40)
    bar = ss(.42, .25, f) * (k > .55) * ss(.5, .62, fbm(6, 6, 4)); enc = ss(.58, .64, fbm(11, 11, 5)); rust = ss(.58, .8, fbm(40, 3, 4))
    col = c * A(.55 + .5 * big); col = lay(col, (.17, .22, .12), .62 * alg); col = lay(col, (.36, .2, .11), .5 * rust)
    col = lay(col, (.42, .3, .3), .55 * enc); col = lay(col, (.66, .64, .57), .85 * bar)
    pbr('ruin', col, .5 * bar + .22 * enc + .15 * alg * fbm(48, 48, 3), .8 + .15 * alg, 0., .75 + .25 * big, 5., n)

def tex_rock():
    size(1024); d = 'rock_boulder_dry/rock_boulder_dry_'
    pbr('rock', scan(d + 'diff_2k.jpg') * .82, scan(d + 'disp_2k.jpg')[:, :, 0], scan(d + 'rough_2k.jpg')[:, :, 0], 0., scan(d + 'ao_2k.jpg')[:, :, 0], 2., scan(d + 'nor_gl_2k.jpg'))

def tex_ceramic():
    # White composite cladding, tile 12 m: 3 x 1.5 m panels with open joints and fixings, grime washed down from each joint.
    size(1024); off = .5 * (np.floor(Vv * 8) % 2); u = (U + off / 4) % 1
    pid = (np.floor(u * 4) + 4 * np.floor(Vv * 8)).astype(int) % 32; tone = rng.random(32)[pid]
    seam = np.maximum(lines(u, 4, 2.2), lines(Vv, 8, 2.2)); lip = np.maximum(lines(u, 4, 4.5), lines(Vv, 8, 4.5)) - seam
    fx = np.minimum((u * 4) % 1, 1 - (u * 4) % 1) * 3; fy = np.minimum((Vv * 8) % 1, 1 - (Vv * 8) % 1) * 1.5
    fix = ss(.045, .02, np.hypot(fx - .14, fy - .14))
    wash = ss(.45, .8, fbm(90, 2, 3)) * ((Vv * 8) % 1) ** 2; m = fbm(5, 5, 5); fine = fbm(70, 70, 3)
    col = rgb((.86, .87, .86)) * A(.93 + .05 * tone + .07 * (m - .5) + .03 * fine)
    col = lay(col, (.46, .46, .42), .4 * wash + .14 * ss(.5, .75, m)); col = col * A(1 - .72 * seam - .4 * fix)
    pbr('ceramic', col, .5 - .6 * seam - .25 * fix + .1 * lip + .02 * fine, np.clip(.3 + .25 * m + .35 * wash + .3 * seam, 0, 1), 0., 1 - .5 * seam, 4., None, True)

def tex_stucco():
    # Painted render, tile 6 m: soft blotches, hairline cracks, rain streaks from the top edge.
    size(512); m = fbm(4, 4, 5); f = fbm(80, 80, 3); st = ss(.55, .85, fbm(60, 2, 3)); cr_ = ss(.006, 0., np.abs(fbm(6, 6, 4) - .5)) * ss(.55, .65, fbm(3, 3, 2))
    col = rgb((.9, .89, .86)) * A(.9 + .1 * m + .03 * f); col = lay(col, (.5, .49, .44), .3 * st * ss(.4, .7, m) + .35 * cr_)
    pbr('stucco', col, .06 * f + .08 * m - .1 * cr_, .72 + .15 * m, 0., 1., 3., None, True)

def tex_mirror():
    # Curtain wall, tile 8 m: panes of slightly different tilt and tint between mullions, floors lit or shaded behind, slab bands every 4 m.
    size(512); mull = np.maximum(lines(U, 6, 2.6), lines(Vv, 4, 2.)); slab = ss(.86, .9, (Vv * 2) % 1)
    pid = (np.floor(U * 6) + 6 * np.floor(Vv * 4)).astype(int) % 24; tone = rng.random(24)[pid]
    blind = (rng.random(24)[pid] < .22) * ss(.35, .4, (Vv * 4) % 1)
    pane = rgb((.34, .46, .54)) * A(.75 + .5 * tone); pane = lay(pane, (.7, .69, .64), .6 * blind)
    col = lay(pane, (.66, .68, .68), np.maximum(slab, mull))
    tilt = (rng.random(24)[pid] - .5) * U * 6 * .5 + (rng.random(24)[pid] - .5) * Vv * 4 * .5
    f = np.maximum(slab, mull); pbr('mirror', col, .5 + .35 * f + .04 * tilt, .05 + .4 * f + .2 * blind, (.92 - .5 * blind) * (1 - f), 1 - .3 * mull)

def tex_metal():
    # Galvanised steel, tile 2 m: spangle, brushed scratches, water marks.
    size(512); f, k = cells(22); m = fbm(6, 6, 5); br = fbm(3, 180, 2); run = ss(.55, .8, fbm(50, 2, 3))
    col = rgb((.8, .81, .82)) * A(.8 + .1 * k + .18 * (m - .5) + .08 * br); col = lay(col, (.42, .36, .3), .35 * run + .25 * ss(.6, .75, m))
    pbr('metal', col, .02 * k + .05 * br, .34 + .16 * k + .2 * m + .15 * run, .85 - .4 * run, 1., 3., None, True)

def tex_paint():
    # Marine paint, tile 2 m: orange peel, chips down to rust with runs below them. Tinted per material.
    size(512); m = fbm(5, 5, 6); f0 = fbm(40, 40, 3); chip = ss(.7, .76, m) * ss(.4, .6, f0); f = fbm(90, 90, 2); run = ss(.55, .8, fbm(44, 2, 3)) * ss(.5, .68, fbm(5, 4, 3))
    col = rgb((.86, .86, .86)) * A(.86 + .2 * fbm(4, 4, 4)); col = lay(col, (.5, .3, .18), .4 * run); col = lay(col, (.34, .19, .12), .9 * chip)
    pbr('paint', col, .5 - .2 * chip + .03 * f, np.clip(.4 + .2 * m + .4 * chip, 0, 1), 0., 1 - .3 * chip, 3., None, True)

def tex_rust():
    size(512); d = 'rust_coarse_01/rust_coarse_01_'; f, k = cells(30); bar = ss(.4, .2, f) * (k > .72); alg = ss(.5, .7, fbm(6, 6, 5))
    col = lay(scan(d + 'diff_1k.jpg') * .75, (.13, .16, .09), .6 * alg); col = lay(col, (.6, .58, .5), .8 * bar)
    pbr('rust', col, .5 * bar + .2 * fbm(40, 40, 3), .85, .1, 1., 4., scan(d + 'nor_gl_1k.jpg'), True)

def tex_sail():
    # Photovoltaic cloth, tile 10 m: cells with busbars, seams, a little dust.
    size(512); cell = np.maximum(lines(U, 24, 1.1), lines(Vv, 24, 1.1)); bus = lines(U + 1 / 144, 72, .7); seam = np.maximum(lines(U, 4, 2.4), lines(Vv, 4, 2.4))
    tone = rng.random(576)[(np.floor(U * 24) + 24 * np.floor(Vv * 24)).astype(int) % 576]; dust = fbm(5, 5, 4)
    col = rgb((.07, .13, .27)) * A(.8 + .5 * tone); col = lay(col, (.62, .66, .7), np.clip(.5 * cell + .16 * bus, 0, 1)); col = lay(col, (.8, .82, .82), .85 * seam)
    pbr('sail', lay(col, (.6, .6, .56), .14 * dust), .5 + .2 * seam - .1 * cell + .04 * fbm(4, 4, 3), .16 + .25 * dust + .3 * seam, .3 * (1 - seam), 1.)

def tex_whale():
    size(512); m = fbm(5, 9, 6); sc = ss(.012, .0, np.abs(fbm(9, 3, 3) - .5)) * ss(.5, .7, fbm(6, 6, 2)); f, k = cells(26); bar = ss(.36, .2, f) * (k > .8) * ss(.55, .7, fbm(3, 3, 3))
    col = rgb((.42, .46, .5)) * A(.62 + .7 * m); col = lay(col, (.74, .76, .75), .55 * sc); col = lay(col, (.7, .69, .63), .7 * bar)
    pbr('whale', col, .15 * m + .5 * bar - .1 * sc, .34 + .25 * m + .3 * bar, 0., 1., 3., None, True)

def tex_fish():
    size(256); off = .5 * (np.floor(Vv * 16) % 2); u = (U * 16 + off) % 1; v = (Vv * 16) % 1; sc = ss(.5, .42, np.hypot(u - .5, (v - .3) * .8))
    col = rgb((.72, .77, .8)) * A(.7 + .3 * sc + .2 * (fbm(6, 3, 4) - .5)); pbr('fish', col, .3 * sc, .22 + .2 * (1 - sc), .55, 1., 2.)
    weave = .5 + .5 * np.sin(U * N * pi / 1.5) * np.sin(Vv * N * pi / 1.5); fade = fbm(4, 4, 4)
    pbr('cloth_w', rgb((.9, .89, .86)) * A(.82 + .1 * weave + .14 * fade), .05 * weave, .85)
    # Festival flag, U from the mast to the free edge, V up: deep teal running to sea green, swells, a low sun, stitched hems.
    size(512); y = Vv * 4; col = rgb((.03, .2, .29)) * A(1 - Vv) + rgb((.1, .55, .56)) * A(Vv); col = lay(col, (.96, .5, .12), ss(1., .975, np.hypot((U - .52) * 3.8, (y - 2.75) * 2.8)))
    for i, c in enumerate(((.93, .91, .84), (.12, .52, .55), (.93, .91, .84), (.05, .3, .4))):
        e = 2.45 - i * .42 + .13 * np.sin(U * (5.5 + i) + i * 1.9); col = lay(col, c, ss(e, e - .012, y) * (ss(e - .16, e - .148, y) if i % 2 == 0 else 1))
    hem = np.maximum(ss(.955, .96, U), np.maximum(ss(.075, .07, U), ss(.02, .016, Vv))); stitch = np.maximum(lines(U - .952, 1, 1.2), lines(U - .08, 1, 1.2)) * (np.sin(Vv * 900) > -.2)
    weave = .5 + .5 * np.sin(U * N * pi / 1.5) * np.sin(Vv * N * pi / 1.5); col = lay(col, (.03, .13, .18), .55 * hem); col = lay(col, (.85, .85, .8), .5 * stitch)
    pbr('cloth', col * A(.88 + .12 * weave), .05 * weave + .3 * hem, .75)

def tex_polyp():
    # Living coral, tile .9 m: crowded corallites with pale raised rims and dark mouths. Bright = lit polyp (bio.gdshader).
    size(512); f, k = cells(26); g, _ = cells(60); bump = ss(.62, .12, f); mouth = ss(.16, .06, f)
    lum = .6 + .3 * bump - .3 * mouth + .1 * k + .1 * (ss(.6, .1, g) - .5)
    pbr('polyp', rgb((1, .97, .92)) * A(np.clip(lum, .1, 1)), .8 * bump - .6 * mouth + .15 * ss(.6, .1, g), .75, 0., 1., 5.)
    # Brain coral, tile .9 m: a labyrinth grown by repeated band-passing of noise.
    k = np.fft.fftfreq(N) * N; R = np.hypot(k[None, :], k[:, None]); band = np.exp(-((R - 15) / 4.) ** 2); a = rng.random((N, N)) - .5
    for _ in range(14): a = np.tanh(np.real(np.fft.ifft2(np.fft.fft2(a) * band)) * 2.6); a = a / (a.std() + 1e-6)
    r = ss(-1., .7, a); septa = .5 + .5 * np.sin(fbm(60, 60, 2) * 40)
    pbr('brain', rgb((1, .95, .82)) * A(.42 + .46 * r + .08 * septa), r + .06 * septa, .7, 0., .6 + .4 * r, 5.)

LEAVES = []
def tex_silt():
    # Fine sediment with worm casts and faint current ripples, from the scanned mud; tile 3.2 m.
    size(512); d = 'brown_mud_03/brown_mud_03_'; c = scan(d + 'diff_2k.jpg'); g = c.mean(2, keepdims=True); q = .5 + .5 * np.sin(tau * (Vv * 9 + 1.6 * fbm(3, 3, 3)))
    col = (g * .55 + c * .45) * rgb((.98, .93, .8)) * A(.95 + .5 * fbm(4, 4, 4) + .12 * q); h = scan(d + 'disp_2k.jpg')[:, :, 0]
    pbr('silt', col * .95, h + .12 * q, .93, 0., .8 + .2 * scan(d + 'ao_2k.jpg')[:, :, 0], 3., scan(d + 'nor_gl_2k.jpg'))

def paste(img, leaf, x, y, ang, L, tone=1.0):
    """Draw an RGBA leaf (stalk at the bottom centre) with its base at pixel (x, y), pointing along ang, L px long, wrapping."""
    h, w = leaf.shape[:2]; H, W = img.shape[:2]; R = int(L) + 2; gx, gy = np.meshgrid(np.arange(-R, R + 1), np.arange(-R, R + 1))
    t = (gx * cos(ang) + gy * sin(ang)) / L; s = (-gx * sin(ang) + gy * cos(ang)) / L * h / w + .5
    ok = (t >= 0) & (t < 1) & (s >= 0) & (s < 1); px = leaf[(t[ok] * h).astype(int), (s[ok] * w).astype(int)]; q = px[:, 3] > .5
    yy = (int(y) + gy[ok][q]) % H; xx = (int(x) + gx[ok][q]) % W; img[yy, xx, :3] = px[q, :3] * tone; img[yy, xx, 3] = 1.

def tex_leaf():
    # Scanned island-tree leaves laid out as a spray on a twig (card) and as a dense hedge (tile 1.6 m).
    size(1024); d = scan('island_tree_02/textures/island_tree_02_leaves_diff_2k.jpg'); a = scan('island_tree_02/island_tree_02_leaves_alpha_2k.jpg')[:, :, :1]
    at = np.dstack([d, a])[::-1]
    for x0, y0, x1, y1 in ((12, 15, 118, 322), (132, 15, 272, 314), (414, 38, 520, 290), (555, 15, 654, 332), (12, 503, 146, 780), (172, 460, 286, 785), (338, 482, 450, 782)):
        LEAVES.append(at[int(y0 * 1.28):int(y1 * 1.28), int(x0 * 1.28):int(x1 * 1.28)][::-1])
    size(512); r = np.random.default_rng(4); img = np.zeros((N, N, 4)); img[:, :, :3] = (.2, .28, .07)
    twigs = [((256, 6), 1.57, 420)] + [((256, 60 + 31 * k), 1.57 + (1 if k % 2 else -1) * (1.02 - .055 * k), 205 - 13 * k) for k in range(11)]
    y, x = np.mgrid[0:N, 0:N]
    for (bx, by), an, L in twigs:
        t = (x - bx) * cos(an) + (y - by) * sin(an); e = np.abs(-(x - bx) * sin(an) + (y - by) * cos(an)); m = (t > 0) & (t < L) & (e < 3.2 * (1 - t / L) + .8)
        img[m] = (.27, .2, .11, 1)
    todo = [(i, t) for i, (_, _, L) in enumerate(twigs) for t in np.arange(L * (.3 if i == 0 else .14), L + 1, 8.5)]; r.shuffle(todo)
    for i, t in todo:
        (bx, by), an, L = twigs[int(i)]; px, py = bx + t * cos(an), by + t * sin(an)
        if 44 < px < 468 and py < 462: paste(img, LEAVES[r.integers(7)], px, py, an + r.choice((-1, 1)) * r.uniform(.3, 1.2) * (1 - .6 * t / L), r.uniform(30, 48), r.uniform(.6, 1.15))
    img[:4] = img[-4:] = 0; img[:, :4] = img[:, -4:] = 0; img[:, :, :3] = np.where(A(img[:, :, 3]) > 0, img[:, :, :3], rgb((.2, .28, .07)))
    save_img('leaf_a', img, 'PNG')
    hedge = np.zeros((N, N, 4)); hedge[:, :, :3] = (.045, .06, .02); H = np.zeros((N, N))
    for i in range(1100):
        x0, y0 = r.integers(N, size=2); t = i / 1100; hedge[:, :, 3] = 0
        paste(hedge, LEAVES[r.integers(7)], x0, y0, r.uniform(0, tau), r.uniform(38, 66), .3 + .55 * t); H = np.where(hedge[:, :, 3] > 0, t, H)
    pbr('hedge', hedge[:, :, :3], H, .55, 0., .4 + .6 * H, 2.5)

def tex_kelp():
    # Atlas: left half a length of stipe with alternating blades on gas bladders, right a single blade, top right corner plain stipe.
    H, W = 1024, 512; img = np.zeros((H, W, 4)); img[:, :, :3] = (.2, .17, .04); y, x = np.mgrid[0:H, 0:W].astype(float); r = np.random.default_rng(8)
    def blade(bx, by, an, L, w, bend, tone):
        t = ((x - bx) * cos(an) + (y - by) * sin(an)) / L; e = (-(x - bx) * sin(an) + (y - by) * cos(an)) / L - bend * t * t
        hw = w * np.clip(t, 0, 1) ** .45 * np.clip(1 - t, 0, 1) ** .7 * (1 + .1 * np.sin(t * 60 + bend * 30) + .06 * np.sin(t * 131)); m = (t > 0) & (t < 1) & (np.abs(e) < hw)
        rib = np.exp(-(e / (w * .07)) ** 2); cr = .5 + .5 * np.sin(t * 95 + 14 * np.abs(e) / w + 3 * np.sin(t * 22)); c = tone * (.72 + .3 * cr + .25 * rib) * (.85 + .3 * t)
        img[m] = np.dstack([.4 * c, .39 * c, .13 * c, np.ones_like(c)])[m]
        b = np.hypot(t * L / 15 - .9, e * L / 7) < 1
        if bx < 256: img[b] = np.dstack([.52 * (.8 + .3 * rib), .5 * (.8 + .3 * rib), .18 * np.ones_like(c), np.ones_like(c)])[b]
    stem = lambda v: 128 + 9 * np.sin(v / H * tau) + 5 * np.sin(v / H * tau * 3)
    for k in range(17):
        by = 8 + k * 57; s = 1 if k % 2 else -1; an = pi / 2 - s * r.uniform(.45, 1.15)
        for q in (0, 1): blade(stem(by), by + q * 22, an + s * .35 * q, r.uniform(116, 150), .2, -s * r.uniform(.1, .45), r.uniform(.6, 1.05) * (1 - .25 * q))
    m = np.abs(x - stem(y)) < 3.6; img[m] = (.3, .24, .07, 1); m = (x > 250) & (x < 262); img[m] = 0; img[:, 0:3] = 0
    blade(384, 6, pi / 2, 930, .12, 0., 1.); img[960:, 440:] = (.27, .21, .06, 1)
    img[:, :, :3] = np.where(img[:, :, 3:] > 0, img[:, :, :3], rgb((.2, .19, .06))); save_img('kelp_a', img, 'PNG')

MAT = {}; TS = {}
def _gltf_out():
    g = bpy.data.node_groups.get('glTF Material Output')
    if not g:
        g = bpy.data.node_groups.new('glTF Material Output', 'ShaderNodeTree')
        g.interface.new_socket('Occlusion', in_out='INPUT', socket_type='NodeSocketFloat')
    return g

def material(name, tex=None, color=None, rough=.5, metal=0.0, emit=None, estr=1.0, ts=2.0, alpha=1.0, atex=None, two=False):
    """tex names a pbr() set, `color` then tints it; atex an alpha-cut card."""
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = (*(color or (.8, .8, .8)), 1); b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal; b.inputs['Alpha'].default_value = alpha
    m.use_backface_culling = not two
    def img(n, x, y):
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images[n]; t.location = (x, y); return t
    if tex:
        t = img(tex + '_a', -700, 300).outputs['Color']
        if color:
            mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1
            nt.links.new(t, mx.inputs[6]); mx.inputs[7].default_value = (*color, 1); t = mx.outputs[2]
        nt.links.new(t, b.inputs['Base Color'])
        nm = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(img(tex + '_n', -900, -300).outputs['Color'], nm.inputs['Color'])
        nt.links.new(nm.outputs['Normal'], b.inputs['Normal'])
        sep = nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(img(tex + '_orm', -900, 0).outputs['Color'], sep.inputs['Color'])
        nt.links.new(sep.outputs['Green'], b.inputs['Roughness']); nt.links.new(sep.outputs['Blue'], b.inputs['Metallic'])
        go = nt.nodes.new('ShaderNodeGroup'); go.node_tree = _gltf_out(); nt.links.new(sep.outputs['Red'], go.inputs['Occlusion'])
    if atex:
        t = img(atex, -700, 300); nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
        r = nt.nodes.new('ShaderNodeMath'); r.operation = 'ROUND'; nt.links.new(t.outputs['Alpha'], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs['Alpha'])
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1); b.inputs['Emission Strength'].default_value = estr
    if alpha < 1 or atex: m.surface_render_method = 'BLENDED'
    MAT[name] = m; TS[name] = ts

# ---------------------------------------------------------------- mesh builder
# Faces carry material, uv (None = box mapping), orientation part, weld group, bevel width and, for foliage, the crown centre.
V = []; F = []; FM = []; FU = []; FP = []; FG = []; FB = []; FC = []; FT = []; _pid = [0]; STATS = {}; BW = [.03]; CEN = [None]; TINT = [None]
def newpid(): _pid[0] += 1; return _pid[0]
def bev(w): BW[0] = w
UPRIGHT = ('stucco', 'concrete_wall', 'concrete_pad', 'metal_white', 'metal_mirror', 'metal_dark', 'paint_hazard', 'metal_steel', 'metal_rust')
SOFT = ('glass_', 'emit_', 'leaf_', 'kelp_', 'bio_')
def face(pts, m, uv=None, pid=None, gid=0, bw=0.):
    k = len(V); V.extend(Vector(p) for p in pts)
    F.append(tuple(range(k, k + len(pts)))); FM.append(m); FU.append(uv); FP.append(pid); FG.append(gid); FC.append(CEN[0]); FT.append(TINT[0])
    FB.append(0. if bw < .004 or m.startswith(SOFT) else round(bw, 3))

def grid(rows, m, close=True, caps=(1, 1), orient=True, flip=False, swap=None, uvk=(1, 1), bw=None, capbw=None, uv01=None):
    """Quads between consecutive rows (rings). UV: U along the rows axis, V around, in metres / tile size.
    orient=True fixes winding to face away from the part centroid; otherwise winding is as authored."""
    ts = TS.get(m, 2.0); rows = [[Vector(p) for p in r] for r in rows]; n = len(rows[0])
    pid = newpid() if orient else None; gid = newpid()
    c0, c1 = (sum(q, Vector()) / n for q in (rows[0], rows[-1])); rise = (c1 - c0).y if close and m in UPRIGHT and abs((c1 - c0).y) > .8 * (c1 - c0).length else 0. # stains must run down
    if swap is None: swap = rise != 0.
    al = [0.0]
    for j in range(1, len(rows)):
        al.append(al[-1] + sum((rows[j][i] - rows[j - 1][i]).length for i in range(n)) / n)
    pe = []
    for r in rows:
        p = [0.0]
        for i in range(n): p.append(p[-1] + (r[(i + 1) % n] - r[i]).length)
        pe.append(p)
    if close and min(p[-1] for p in pe) > .55 * max(p[-1] for p in pe): # gentle tapers: joints run straight up, not round a spiral
        k = sum(p[-1] for p in pe) / len(pe); k = round(k / ts) * ts or k; pe = [[q / p[-1] * k for q in p] for p in pe]
    if bw is None:
        r = rows[len(rows) // 2]; ed = [(r[(i + 1) % n] - r[i]).length for i in range(n if close else n - 1)]
        thin = min(ed) if n <= 12 else pe[len(rows) // 2][-1] / pi
        bw = min(BW[0], .22 * thin, .3 * al[-1])
    capbw = bw if capbw is None else capbw
    def uv(j, i):
        if uv01: return (uv01[0] + (uv01[2] - uv01[0]) * i / (n - 1 + close), uv01[1] + (uv01[3] - uv01[1]) * j / (len(rows) - 1))
        a, b = al[j] / ts * uvk[0], pe[j][i] / ts * uvk[1]
        return (b, -a if rise < 0 else a) if swap else (a, b)
    for j in range(len(rows) - 1):
        for i in range(n if close else n - 1):
            i2 = (i + 1) % n
            pts = [rows[j][i], rows[j][i2], rows[j + 1][i2], rows[j + 1][i]]
            uvs = [uv(j, i), uv(j, i + 1), uv(j + 1, i + 1), uv(j + 1, i)]
            if flip: pts.reverse(); uvs.reverse()
            face(pts, m, uvs, pid, gid, bw)
    if close:
        for k, r in ((0, rows[0]), (1, rows[-1])):
            if caps[k] and max((p - r[0]).length for p in r) > 1e-3: face(r, m, None, pid, gid, capbw)

def frames(path, up=Y, closed=False):
    P = [Vector(p) for p in path]; n = len(P); fr = []
    for i in range(n):
        a = P[(i - 1) % n] if (closed or i > 0) else P[i]; b = P[(i + 1) % n] if (closed or i < n - 1) else P[i]
        t = (b - a).normalized(); s = t.cross(up)
        if s.length < 1e-3: s = t.cross(X if abs(t.x) < .9 else Z)
        s.normalize()
        if fr and s.dot(fr[-1][1]) < 0 and not closed: s = -s
        fr.append((P[i], s, s.cross(t)))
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
def rrect(w, h, r, k=4):
    """Rounded rectangle section, k points per corner, counter-clockwise from the bottom right."""
    w = w / 2 - r; h = h / 2 - r
    return [(sx * w + r * cos(a0 + pi / 2 * i / (k - 1)), sy * h + r * sin(a0 + pi / 2 * i / (k - 1)))
            for sx, sy, a0 in ((1, -1, -pi / 2), (1, 1, 0), (-1, 1, pi / 2), (-1, -1, pi)) for i in range(k)]
def tube(a, b, r, m, n=10, r2=None, up=Y, caps=(1, 1), **kw):
    sweep([a, b], circ(1, n), m, up, scale=[r, r if r2 is None else r2], caps=caps, **kw)
def pipe(path, r, m, n=8, **kw): sweep(path, circ(1, n), m, scale=r if isinstance(r, list) else [r] * len(path), **kw)
def beam(a, b, w, h, m, up=Y, c=0, caps=(1, 1), **kw): sweep([a, b], rect(w, h, c), m, up, caps=caps, **kw)
def box(cx, cy, cz, w, h, d, m, ry=0.0, bw=None):
    c, s = cos(ry), sin(ry); pid = newpid(); bw = min(BW[0], .22 * min(w, h, d)) if bw is None else bw
    P = [Vector((cx + a * w / 2 * c + b * d / 2 * s, cy + e * h / 2, cz - a * w / 2 * s + b * d / 2 * c))
         for e in (-1, 1) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for q in ((0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
        face([P[i] for i in q], m, None, pid, pid, bw)
def lathe(prof, m, n=32, cx=0.0, cz=0.0, caps=(1, 1), a0=0.0, a1=tau, **kw):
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
def bolt(p, d, r=.03, h=.03, m='metal_steel'):
    p = Vector(p); tube(p, p + Vector(d) * h, r, m, 6, caps=(0, 1), up=X if abs(Vector(d).y) > .9 else Y, bw=0.)

ALL = (V, F, FM, FU, FP, FG, FB, FC, FT)
def mark(): return (len(V), len(F))
def copy(mk, M, end=None):
    v0, f0 = mk; v1, f1 = end or (len(V), len(F)); off = len(V) - v0; flip = M.determinant() < 0; remap = {}
    V.extend(M @ V[i] for i in range(v0, v1))
    for j in range(f0, f1):
        f = tuple(i + off for i in F[j]); uv = FU[j]
        if flip: f = f[::-1]; uv = uv[::-1] if uv else None
        p, g = (remap.setdefault((k, q), newpid()) if q else q for k, q in enumerate((FP[j], FG[j])))
        F.append(f); FM.append(FM[j]); FU.append(uv); FP.append(p); FG.append(g); FB.append(FB[j]); FC.append(FC[j]); FT.append(FT[j])
def xform(mk, M):
    for i in range(mk[0], len(V)): V[i] = M @ V[i]
    if M.determinant() < 0:
        for j in range(mk[1], len(F)): F[j] = F[j][::-1]; FU[j] = FU[j][::-1] if FU[j] else None
def spin(mk, n, c=(0, 0, 0), axis='Y', a=tau):
    end = (len(V), len(F)); T = Matrix.Translation(c)
    for k in range(1, n): copy(mk, T @ Matrix.Rotation(a * k / n, 4, axis) @ T.inverted(), end)
def TR(x=0, y=0, z=0): return Matrix.Translation((x, y, z))
def RX(a): return Matrix.Rotation(a, 4, 'X')
def RY(a): return Matrix.Rotation(a, 4, 'Y')
def RZ(a): return Matrix.Rotation(a, 4, 'Z')
def clear():
    for l in ALL: l.clear()
    BW[0] = .03

def organic(mk, m, voxel, tris, bumps=((1., .2),), smooth=4, seed=0):
    """Fuse everything built since mk into one skin, roughen it with noise and thin it to `tris`."""
    me = bpy.data.meshes.new('o'); me.from_pydata([tuple(v) for v in V[mk[0]:]], [], [[i - mk[0] for i in f] for f in F[mk[1]:]])
    for l in ALL[1:]: del l[mk[1]:]
    del V[mk[0]:]
    ob = bpy.data.objects.new('o', me); bpy.context.collection.objects.link(ob); bpy.context.view_layer.objects.active = ob
    def bake(kind, **kw):
        md = ob.modifiers.new('m', kind)
        for k, v in kw.items(): setattr(md, k, v)
        bpy.ops.object.modifier_apply(modifier='m')
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-3); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    bake('REMESH', mode='VOXEL', voxel_size=voxel); bake('SMOOTH', factor=.5, iterations=smooth)
    o = Vector((seed * 7.3, seed * 3.1, seed * 1.7)); d = [sum(a * noise.fractal(v.co * f + o, 1., 2., 3) for f, a in bumps) for v in ob.data.vertices]
    nr = [v.normal.copy() for v in ob.data.vertices]
    for v, n, k in zip(ob.data.vertices, nr, d): v.co += n * k
    n = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    if n > tris: bake('DECIMATE', ratio=tris / n)
    g = newpid(); co = [v.co.copy() for v in ob.data.vertices]
    for p in ob.data.polygons: face([co[i] for i in p.vertices], m, None, None, g)
    me = ob.data; bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)

def grime(p, n, m): return (1 - .3 * max(0., -n.y),) * 3
def emit(name, angle=52, shade=grime, ao=0., wn=True):
    """shade(position, normal, material) -> rgb goes to COLOR_0; ao > 0 multiplies it by occlusion within that distance."""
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
    glass = [j for j in range(len(F)) if FM[j].startswith('glass_')]; solid = [j for j in range(len(F)) if not FM[j].startswith('glass_')]
    todo = [(name, solid)] + ([(name + '_glass', glass)] if glass else [])
    for nm, js in todo: _mesh(nm, js, angle, shade, ao, wn)
    clear()

def _mesh(name, js, angle, shade, ao, wn):
    bm = bmesh.new(); uvl = bm.loops.layers.uv.new('UVMap'); auto = bm.faces.layers.int.new('auto'); cen = bm.faces.layers.int.new('cen'); tin = bm.faces.layers.int.new('tin'); hues = {}; slots = list(dict.fromkeys(FM[j] for j in js)); seen = {}; wide = {}; crown = {}
    for j in js:
        vs = []; us = []
        for k, i in enumerate(F[j]):
            v = V[i]; key = (FG[j], round(v.x, 3), round(v.y, 3), round(v.z, 3)); b = seen.get(key)
            if b is None: b = seen[key] = bm.verts.new((v.x, -v.z, v.y))
            if b not in vs: vs.append(b); us.append(FU[j][k] if FU[j] else (0, 0))
        if len(vs) < 3: continue
        try: f = bm.faces.new(vs)
        except ValueError: continue
        f.material_index = slots.index(FM[j]); f[auto] = FU[j] is None
        for l, u in zip(f.loops, us): l[uvl].uv = u
        if FB[j]: wide[f] = FB[j]
        if FC[j]: q = crown.setdefault(tuple(FC[j]), len(crown) + 1); f[cen] = q
        if FT[j]: f[tin] = hues.setdefault(FT[j], len(hues) + 1)
    bm.normal_update(); buckets = {}
    for e in bm.edges:
        if len(e.link_faces) == 2 and e.link_faces[0] in wide and e.link_faces[1] in wide and e.is_convex and e.calc_face_angle() > .5:
            buckets.setdefault(min(wide[f] for f in e.link_faces), []).append(e)
    for w, es in buckets.items():
        bmesh.ops.bevel(bm, geom=es, offset=w, offset_type='OFFSET', segments=1, profile=.5, affect='EDGES', clamp_overlap=False, material=-1)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4); bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4]); bm.normal_update()
    for f in bm.faces:
        f.smooth = True
        if f[auto]:
            ts = TS.get(slots[f.material_index], 2.0); n = f.normal; ax, ay, az = abs(n.x), abs(n.z), abs(n.y)
            for l in f.loops:
                x, y, z = l.vert.co.x, l.vert.co.z, -l.vert.co.y
                l[uvl].uv = (x / ts, z / ts) if ay >= ax and ay >= az else (z / ts, y / ts) if ax >= az else (x / ts, y / ts)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); tree = BVHTree.FromBMesh(bm) if ao else None; bm.free()
    for m in slots: me.materials.append(MAT[m])
    me.set_sharp_from_angle(angle=radians(angle)); me.update()
    occ = [1.] * len(me.vertices)
    if ao:
        dirs = []
        for i in range(14):
            z = 1 - (i + .5) / 14; a = i * 2.39996; r = sqrt(1 - z * z); dirs.append(Vector((r * cos(a), r * sin(a), z)))
        for v in me.vertices:
            q = v.normal.to_track_quat('Z', 'Y'); hit = 0.
            for d in dirs:
                h = tree.ray_cast(v.co + v.normal * ao * .01, q @ d, ao)
                if h[3] is not None: hit += 1 - .6 * h[3] / ao
            occ[v.index] = 1 - .85 * hit / len(dirs)
    ca = me.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER').data; nr = me.corner_normals
    hues = [(1, 1, 1)] + list(hues); tins = me.attributes['tin'].data
    for p in me.polygons:
        mn = slots[p.material_index]; tn = hues[tins[p.index].value]
        for li in p.loop_indices:
            vi = me.loops[li].vertex_index; c = me.vertices[vi].co; n = nr[li].vector
            r, g, b = shade(Vector((c.x, c.z, -c.y)), Vector((n.x, n.z, -n.y)), mn); o = occ[vi]
            ca[li].color = (r * o, g, b, 1) if mn.startswith(('bio_', 'kelp_')) else (r * o * tn[0], g * o * tn[1], b * o * tn[2], 1)
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    if wn: md = ob.modifiers.new('wn', 'WEIGHTED_NORMAL'); md.keep_sharp = True
    if crown:       # foliage cards take the rounded normals of their crown
        bpy.context.view_layer.objects.active = ob; bpy.ops.object.modifier_apply(modifier='wn'); me = ob.data
        ln = [tuple(n.vector) for n in me.corner_normals]; lay_ = me.attributes['cen'].data; cs = list(crown)
        for p in me.polygons:
            k = lay_[p.index].value
            if k:
                x, y, z = cs[k - 1]
                for li in p.loop_indices: ln[li] = tuple(((me.vertices[me.loops[li].vertex_index].co - Vector((x, -z, y))).normalized() + Vector((0, 0, .35))).normalized())
        me.normals_split_custom_set(ln)
    STATS[name] = sum(len(p.vertices) - 2 for p in me.polygons)

OBJECTS = []
def obj(fn):
    OBJECTS.append(fn); return fn

def disc(c, r, m, n=20, axis='Y', h=.1, caps=(1, 1)):
    c = Vector(c); d = {'Y': Y, 'X': X, 'Z': Z}[axis] * h / 2
    tube(c - d, c + d, r, m, n, up=Z if axis == 'Y' else Y, caps=caps)
def sphere(c, r, m, n=18, k=10, flat=1.):
    lathe([(r * sin(pi * i / k), c[1] - r * flat * cos(pi * i / k)) for i in range(k + 1)], m, n, cx=c[0], cz=c[2], caps=(0, 0), bw=0.)
def collar(y, r0, r1, h, m, n=32, cx=0.0, cz=0.0):
    """A flat ring (annulus with thickness) around a vertical axis."""
    lathe([(r0, y), (r1, y), (r1, y + h), (r0, y + h), (r0, y)], m, n, cx=cx, cz=cz, caps=(0, 0), bw=min(BW[0], .22 * h))
def beacon(p, r=.4):
    """Obstruction light: base, red lens, cap."""
    x, y, z = p; lathe([(r * .7, y - r * 1.5), (r * .8, y - r * .7), (r * .55, y - r * .6)], FR, 16, x, z); lathe([(r * .55, y - r * .6), (r * .62, y), (r * .58, y + r * .4), (r * .42, y + r * .7), (r * .2, y + r * .86), (0, y + r * .9)], EB, 16, x, z, (0, 0))
def slab(sec, z0, z1, m, caps=(0, 0), **kw):
    """Extrude a closed (x, y) section between z0 and z1 (a straight wall segment). Its ends are never bevelled: sections butt."""
    grid([[(x, y, z0) for x, y in sec], [(x, y, z1) for x, y in sec]], m, True, caps, capbw=0., **kw)
def ladder(x, z, y0, y1, w=.5, m='metal_steel', step=.4, ry=0., n=6):
    d = Vector((cos(ry), 0, -sin(ry))) * w / 2; p = Vector((x, 0, z))
    for s in (-1, 1): tube(p + d * s + Y * y0, p + d * s + Y * y1, .035, m, n)
    y = y0 + step * .5
    while y < y1: tube(p - d + Y * y, p + d + Y * y, .02, m, 5, caps=(0, 0)); y += step
def rail(path, h=1.1, m='metal_steel', post=1.5, r=.028, mid=1):
    """Tubular handrail along a path at deck level."""
    P = [Vector(p) for p in path]
    for k in range(mid + 1): pipe([p + Y * h * (1 - k * .5) for p in P], r, m, 6)
    for a, b in zip(P, P[1:]):
        n = max(1, round((b - a).length / post))
        for i in range(n + (b is P[-1])): q = a.lerp(b, i / n); tube(q, q + Y * h, r, m, 6, caps=(0, 0))
def ellipse(rx, ry, n, cy=0.0, a0=0.0, a1=tau):
    full = abs(a1 - a0 - tau) < 1e-6; k = n if full else n + 1
    return [(rx * cos(a0 + (a1 - a0) * i / n), cy + ry * sin(a0 + (a1 - a0) * i / n)) for i in range(k)]
def foil(k=7, t=.14):
    """Airfoil section, leading edge at x = +.3, trailing at -.7, chord 1."""
    x = [(1 - cos(pi * i / k)) / 2 for i in range(k + 1)]; f = lambda q: 5 * t * (.2969 * sqrt(q) - .126 * q - .3516 * q * q + .2843 * q ** 3 - .1036 * q ** 4)
    return [(.3 - q, f(q) + .03 * sin(pi * q)) for q in x] + [(.3 - q, -f(q) + .03 * sin(pi * q)) for q in x[-2:0:-1]]
def nz(p, f=1., s=0.): return noise.noise(Vector(p) * f + Vector((s * 5.1, s * 3.7, s)))
def spray_card(p, d, L, w, r_, m='leaf_spray', c=None):
    """A foliage card: base p, growing along d, bent once."""
    p = Vector(p); d = Vector(d).normalized(); s = d.cross(Vector(r_.normal(size=3))).normalized() * w / 2; o = s.cross(d).normalized() * L * r_.uniform(-.12, .12)
    grid([[p - s, p + s], [p + d * L * .5 - s + o, p + d * L * .5 + s + o], [p + d * L - s, p + d * L + s]], m, False, orient=False, uv01=(0, 0, 1, 1))
def tree(x, y, z, h, seed, cards=46):
    """A broadleaf: tapering trunk that forks into limbs, foliage sprays filling a lobed crown."""
    r_ = np.random.default_rng(seed); base = Vector((x, y, z)); lean = Vector((r_.normal(0, .06), 0, r_.normal(0, .06))) * h; fork = base + lean * .5 + Y * h * .34
    pipe([base - Y * .1, base + Y * h * .04, base + lean * .25 + Y * h * .18, fork], [h * .05, h * .032, h * .026, h * .023], 'bark', 6, caps=(0, 0)); tips = []; n = 5 + int(r_.integers(2))
    for k in range(n):
        a = tau * k / n + r_.uniform(-.3, .3); up = r_.uniform(.18, .5) if k else .62; R = h * (.3 + .1 * r_.random()) * (1 if k else .15)
        t = fork + Vector((cos(a) * R, h * up, sin(a) * R)); mid = fork.lerp(t, .5) + Vector((cos(a), 0, sin(a))) * R * .14 - Y * h * .03
        pipe([fork, mid, t], [h * .019, h * .011, h * .004], 'bark', 4, caps=(0, 0)); tips += [mid, t, t]
    c = CEN[0] = fork + Y * h * .18
    for k in range(cards):
        t = tips[k % len(tips)]; q = t + Vector(r_.normal(0, h * .05, 3)); d = (q - c).normalized() + Vector(r_.normal(0, .45, 3)) + Y * .15; spray_card(q, d, h * r_.uniform(.25, .35), h * r_.uniform(.24, .33), r_)
    CEN[0] = None

def make_materials():
    for f in (tex_seawall, tex_ruin, tex_rock, tex_ceramic, tex_stucco, tex_mirror, tex_metal, tex_paint, tex_rust, tex_sail, tex_whale, tex_fish, tex_polyp, tex_leaf, tex_kelp, tex_silt): f()
    material('concrete_wall', 'seawall', ts=12.0)
    material('concrete_pad', 'seawall', (.98, .98, .95), ts=12.0)
    material('ruin_facade', 'ruin', ts=6.0, two=True)
    material('rock_reef', 'rock', ts=5.5)
    material('concrete_broken', 'rock', (.86, .88, .9), ts=5.5)
    material('bark', 'rock', (.42, .34, .27), ts=1.2)
    material('metal_white', 'ceramic', ts=12.0)
    material('stucco', 'stucco', ts=6.0)
    material('metal_mirror', 'mirror', ts=8.0)
    material('metal_steel', 'metal', ts=2.0)
    material('metal_dark', 'paint', (.075, .085, .095), ts=5.3)
    material('paint_hazard', 'paint', (.95, .5, .05), ts=3.7)
    material('metal_rust', 'rust', ts=3.0)
    material('hedge_wall', 'hedge', ts=1.6)
    material('solar_sail', 'sail', ts=10.0)
    material('whale_skin', 'whale', ts=7.0)
    material('fish_silver', 'fish', ts=.32)
    material('cloth_banner', 'cloth', ts=2.0)
    material('awning', 'cloth_w', ts=1.5, two=True)
    material('pane_dark', color=(.012, .02, .024), rough=.12)
    material('glass_tube', color=(.55, .85, .9), rough=.03, alpha=.1)
    material('glass_band', color=(.4, .6, .7), rough=.05, alpha=.4)
    material('emit_cyan', color=(.3, 1, .95), emit=(.3, 1, .95), estr=12)
    material('emit_white', color=(1, .97, .9), emit=(1, .96, .9), estr=10)
    material('emit_dive', color=(.3, 1, .95), emit=(.3, 1, .95), estr=8)
    material('emit_blink', color=(1, .2, .1), emit=(1, .1, .04), estr=30)
    material('emit_lava', color=(1, .4, .1), emit=(1, .35, .08), estr=18)
    material('emit_amber', color=(1, .7, .3), emit=(1, .65, .25), estr=8)
    material('emit_flood', color=(1, .9, .72), emit=(1, .88, .66), estr=5)
    material('ruin_silt', 'silt', ts=3.2)
    material('bio_coral', 'polyp', ts=.7)
    material('bio_brain', 'brain', ts=.9)
    material('kelp_frond', atex='kelp_a', two=True, rough=.7)
    material('leaf_spray', atex='leaf_a', two=True, rough=.6)

CW, CP, CB, RF, RR, MW, MM, GW = 'concrete_wall', 'concrete_pad', 'concrete_broken', 'ruin_facade', 'rock_reef', 'metal_white', 'metal_mirror', 'hedge_wall'
MD, FR, HZ, RU, GT, GB, PD = 'metal_dark', 'metal_steel', 'paint_hazard', 'metal_rust', 'glass_tube', 'glass_band', 'pane_dark'
EC, EW, EB, EL, EA, ED, EF = 'emit_cyan', 'emit_white', 'emit_blink', 'emit_lava', 'emit_amber', 'emit_dive', 'emit_flood'
BC, BN, KF, SI = 'bio_coral', 'bio_brain', 'kelp_frond', 'ruin_silt'

def tide(y0, y1, c=(.34, .4, .27)):
    """Shade: weed and wet staining below y0, clean above y1."""
    def f(p, n, m):
        k = min(1., max(0., (y1 - p.y) / (y1 - y0) + .25 * nz(p, .4))); g = 1 - .3 * max(0., -n.y); return tuple(g * (1 - k + k * q) for q in c)
    return f

# ---------------------------------------------------------------- storm surface
WALL = [(-13.6, -.05), (13.6, -.05), (13.6, -1.4)] + [tuple(p) for p in cr([(14.6, -1.75), (16.3, -2.8), (17.2, -4.9), (16.9, -8.), (15.8, -12.), (16.6, -20.), (19.5, -30.), (24., -46.)], 3)] + \
       [(-24., -46.), (-21., -34.), (-18., -34.), (-18., -22.), (-15.5, -22.), (-15.5, -10.), (-13.6, -10.)]

def parapet(sx, open_rail):
    """Kerb with drain slots and either storm glass on posts or open rails, 12 m, at side sx (+1 seaward)."""
    mk = mark(); bev(.035)
    top = .24 if open_rail else .38
    slab([(12.1, -.02), (12.13, .1), (12.24, top - .07), (12.36, top), (13.52, top), (13.6, top - .08), (13.6, -.4), (12.1, -.4)], 6, -6, CW)
    for z in (-4.5, 1.5): box(12.16, .06, z, .1, .1, .9, MD, bw=0.)
    # Conduit on the outer face, clipped every 3 m.
    pipe([(13.68, .02, 6), (13.68, .02, -6)], .055, FR, 8, caps=(0, 0)); pipe([(13.67, -.14, 6), (13.67, -.14, -6)], .035, MD, 6, caps=(0, 0))
    for z in (-4.5, -1.5, 1.5, 4.5):
        box(13.67, -.04, z, .16, .3, .05, FR)
        box(12.95, top + .012, z, .34, .024, .26, FR, bw=0.)
        for dx, dz in ((-.12, -.09), (.12, -.09), (-.12, .09), (.12, .09)): bolt((12.95 + dx, top + .024, z + dz), Y, .022, .022)
        if open_rail:
            pipe([(12.95, top, z), (12.95, .95, z), (12.86, 1.27, z)], .05, FR, 10, caps=(0, 0))
        else:
            grid([[(12.95 + a * k, y, z + b * k) for a, b in rect(.12, .07, .015)] for y, k in ((top, 1.15), (1.28, .8))], FR)
            for y in (.52, 1.08):
                for q in (-1, 1): box(12.93, y, z + q * .06, .05, .09, .07, MD)
    if open_rail:
        for y, r in ((.5, .03), (.75, .03), (1.0, .03)): pipe([(12.95, y, 6), (12.95, y, -6)], r, FR, 8, caps=(0, 0))
        pipe([(12.86, 1.3, 6), (12.86, 1.3, -6)], .055, FR, 12, caps=(0, 0)); slab([(12.79, 1.255), (12.86, 1.235), (12.86, 1.215), (12.77, 1.235)], 6, -6, EC)
    else:
        for z in (-6, -3, 0, 3): slab([(12.935, .45), (12.965, .45), (12.965, 1.26), (12.935, 1.26)], z + 1.56 + 1.38, z + 1.56 - 1.38 + .06 - .12, GB, (1, 1))
        slab([(12.86, 1.27), (13.04, 1.27), (13.06, 1.3), (13.03, 1.35), (12.87, 1.35), (12.84, 1.3)], 6, -6, FR); slab([(12.80, 1.285), (12.845, 1.275), (12.845, 1.335), (12.81, 1.335)], 6, -6, EC)
    if sx < 0: xform(mk, Matrix.Diagonal((-1, 1, 1, 1)))

def wall(open_rail):
    # 12 m of the colossal wall: deck at 0, parapets, a recurved wave-return face to seaward (+x), terraced landward face,
    # both falling 46 m to the sea floor.
    bev(.09); slab(WALL, 6, -6, CW); parapet(1, open_rail); parapet(-1, False); bev(.1)
    slab([(15.4, -2.3), (17.25, -4.1), (17.85, -5.4), (17.6, -9.), (17.3, -26.), (15.7, -26.), (15.4, -6.)], .9, -.9, CW, (1, 1))
    # Gauge lamp in a guard, ladder and tide board on the pilaster.
    bev(.02); mk = mark(); lathe([(.2, -.05), (.2, .06), (.15, .08)], FR, 14); lathe([(.14, 0), (.15, .1), (.1, .2), (0, .23)], EA, 12, caps=(0, 0)); collar(-.05, .1, .22, .06, FR, 14)
    for a in range(4): pipe([(.2 * cos(a * pi / 2), 0, .2 * sin(a * pi / 2)), (.19 * cos(a * pi / 2), .2, .19 * sin(a * pi / 2)), (0, .3, 0)], .014, FR, 5, caps=(0, 0))
    xform(mk, TR(17.72, -4.9, 0) @ RZ(-pi / 2 + .35)); ladder(17.05, 2.2, -14., -5., .5, step=.45, ry=pi / 2)
    for y in (-13, -10, -7): beam((16.3, y, 2.0), (17.05, y, 2.0), .05, .05, FR); beam((16.3, y, 2.4), (17.05, y, 2.4), .05, .05, FR)
    box(0, -.03, 0, 22.6, .02, .2, MD, bw=0.)
@obj
def SeaWall(): wall(False); emit('SeaWall', shade=tide(-15., -9.))
@obj
def SeaWallRail(): wall(True); emit('SeaWallRail', shade=tide(-15., -9.))

@obj
def WallLamp():
    bev(.012); box(0, 1.27, 0, .44, .04, .44, FR, bw=.01)
    for a, b in ((-.16, -.16), (.16, -.16), (.16, .16), (-.16, .16)): bolt((a, 1.29, b), Y, .028, .05)
    lathe([(.15, 1.28), (.145, 1.5), (.125, 1.56), (.12, 5.), (.095, 8.6)], FR, 16, caps=(0, 0), bw=0.); box(.0, 2.2, .125, .15, .5, .06, MD)
    pipe(cr([(0, 8.6, 0), (0, 9.25, 0), (-.25, 9.66, 0), (-.8, 9.8, 0), (-1.25, 9.83, 0)], 4), [.095] * 6 + [.08] * 6 + [.065] * 5, FR, 14)
    # Shoe-shaped luminaire with cooling fins over a recessed lens.
    rows = [[(x, 9.8 + b * h, a * w) for a, b in rrect(1, 1, .3, 4)] for x, w, h in ((-1.05, .12, .11), (-1.12, .26, .14), (-1.35, .44, .17), (-1.8, .48, .15), (-2.1, .4, .1), (-2.19, .22, .06))]
    grid(rows, MW, True)
    for k in range(7): box(-1.35 - k * .09, 9.885, 0, .018, .05, .3, FR, bw=0.)
    grid([[(x, y, z) for x, z in ((-1.3, -w), (-1.98, -w), (-1.98, w), (-1.3, w))] for y, w in ((9.73, .17), (9.70, .15))], EW)
    emit('WallLamp')

@obj
def TidalTurbine():
    # Stands in the sea at y = -2: monopile and boat landing, transition piece, white tower, nacelle with a red beacon. Rotor separate.
    bev(.12); lathe([(9, -30), (9, -1), (8.6, 0), (6.4, 2.6), (4.9, 4.6), (4.6, 6)], CP, 40, caps=(0, 1)); lathe([(4.35, 6), (4.35, 8.4), (4.25, 8.5)], HZ, 40, caps=(0, 0))
    collar(8.5, 4.1, 6.4, .3, FR, 40); rail([(6.2 * cos(a), 8.8, 6.2 * sin(a)) for a in np.linspace(0, tau, 21)], 1.2, post=4.)
    lathe([(4.15, 8.6)] + [(4.15 - 1.5 * t, 8.6 + 47.2 * t) for t in (.2, .4, .6, .8, 1)], MW, 40, caps=(0, 0))
    for y in (8.8, 24, 40, 55.4): r = 4.15 - 1.5 * (y - 8.6) / 47.2; collar(y, r - .1, r + .09, .22, MW, 40)
    for y in (12, 22, 32, 42): r = 4.15 - 1.5 * (y - 8.6) / 47.2; collar(y + .6, r - .05, r + .05, .14, EA, 40)
    bev(.03); ladder(0, 9.1, -3., 9.4, .7, step=.5); [tube((x, -4, 9.3), (x, 8.6, 7.2), .16, HZ, 10) for x in (-.8, .8)]; box(0, 10.1, 4.12, 1.1, 2.3, .16, MD)
    # Nacelle: rounded pod tapering aft, radiator, hatch, anemometer mast, hoist rail.
    pod = [(3.2, 1.7, 0), (2.9, 2.5, 0), (1.6, 4.3, 0), (0, 4.6, .1), (-2.5, 4.6, .15), (-4.6, 4.2, .3), (-5.5, 3.3, .5), (-5.75, 2.4, .6)]
    grid([[(a * w, 58 + b * w * .98 + y, z) for a, b in rrect(1, 1, .3, 6)] for z, w, y in pod], MW); collar(55.6, 2.0, 2.85, .5, MD, 32)
    for k in range(7): box(-1.5 + k * .5, 60.75, -4.4, .06, .9, 1.4, FR, bw=0.)
    box(0, 61.2, -4.4, 3.3, .08, 1.6, MW); tube((1.2, 60.2, -2), (1.2, 62.2, -2), .05, FR, 8); beam((.8, 62.1, -2), (1.6, 62.1, -2), .05, .05, FR); beacon((-1, 61.2, -2.6), .55)
    rail([(-1.9, 60.3, -3.4), (-1.9, 60.3, 1.2), (1.9, 60.3, 1.2), (1.9, 60.3, -3.4)], .9, post=1.6)
    emit('TidalTurbine', shade=tide(0., 5.))

@obj
def TurbineRotor():
    # Three 30 m blades in the XY plane turning towards +angle about Z: root cylinder into a twisted, tapered airfoil, red tip lights.
    lathe([(1.95, -1.5), (2.05, -1.2), (2.05, .7), (1.85, 1.5), (1.3, 2.25), (.6, 2.6), (0, 2.7)], MW, 36, caps=(1, 0)); xform((0, 0), RX(pi / 2))
    mk = mark(); sec = foil(8, .2); n = len(sec); st = [(1.5, 1.9, 1., 0), (2.6, 1.9, .95, .1), (4.2, 2.4, .5, .42), (6.4, 3.1, .12, .34), (9., 3.0, 0, .25), (13., 2.5, 0, .16), (18., 1.9, 0, .09), (23, 1.35, 0, .04), (27, .95, 0, .01), (29.2, .55, 0, 0), (30., .12, 0, 0)]
    rows = []
    for r, c, round_, tw in st:
        row = []
        for i, (a, b) in enumerate(sec):
            q = tau * i / n; x = (.5 * cos(q)) * round_ + a * (1 - round_); y = (.5 * sin(q)) * round_ + b * (1 - round_); x *= c; y *= c
            row.append((r, x * cos(tw) - y * sin(tw), .6 + x * sin(tw) + y * cos(tw) + .0012 * r * r))
        rows.append(row)
    grid(rows, MW, True, (0, 1)); tube((1.2, 0, .6), (1.75, 0, .6), 1.12, FR, 28, up=Z); box(28.4, .1, 1.75, .8, .16, .12, EB)
    spin(mk, 3, axis='Z'); emit('TurbineRotor', 60)

@obj
def WaveBuoy():
    # Point-absorber: ribbed float with a weed line, tripod, panels, lifting eyes, lamp.
    bev(.03); lathe([(.0, -1.2), (.9, -1.1), (1.35, -.75), (1.58, -.3), (1.6, .2), (1.45, .55), (1.1, .74), (.5, .8)], HZ, 36, caps=(0, 1)); collar(-.12, 1.5, 1.6, .22, MD, 36)
    collar(.8, .3, .72, .1, FR, 24)
    for k in range(4):
        a = tau * k / 4 + .4; c, s = cos(a), sin(a); tube((c * .62, .85, s * .62), (c * .16, 4.05, s * .16), .035, FR, 8)
        pipe([(c * 1.12 + .1 * cos(q) * c, .74 + .16 * sin(q), s * 1.12 + .1 * cos(q) * s) for q in np.linspace(0, pi, 6)], .025, FR, 6)
    for y, r in ((2., .47), (3.2, .3)): pipe([(r * cos(a), y, r * sin(a)) for a in np.linspace(0, tau, 13)], .025, FR, 6)
    for k in range(3):
        mk = mark(); box(0, 0, 0, .85, .62, .03, 'solar_sail', bw=0.); box(0, 0, -.03, .9, .67, .03, FR); xform(mk, RY(tau * k / 3) @ TR(0, 2.6, .52) @ RX(-.5))
    lathe([(.2, 4.05), (.2, 4.2), (.13, 4.25)], MD, 14); lathe([(.12, 4.25), (.13, 4.45), (.08, 4.6), (0, 4.64)], EB, 14, caps=(0, 0)); emit('WaveBuoy', shade=tide(-.3, .3))

def vault(w, wall, h, n=40):
    """Half-outline of a bore: upright walls to `wall`, then an elliptical crown to `h` (right to left)."""
    return [(w, -.6)] + ellipse(w, h - wall, n, wall, 0, pi) + [(-w, -.6)]
def liner(sec, z0, z1, m, inward=True, gid=None):
    """Open strip between z0 and z1, facing into the bore (or out of it)."""
    s = sec if inward else sec[::-1]
    grid([[(x, y, z1) for x, y in s], [(x, y, z0) for x, y in s]], m, False, orient=False)
def rib(outer, inner, z, d, m, face_m=None, back=False, bw=.06):
    """A solid frame between two outlines, d deep, centred on z. face_m lights the inner face; back closes the outside."""
    g = newpid(); fm = face_m or m; t = 0.; ts = TS[m]
    for i in range(len(outer) - 1):
        a, b, c, e = outer[i], outer[i + 1], inner[i + 1], inner[i]; z0, z1 = z - d / 2, z + d / 2
        q = [(*a, z1), (*b, z1), (*c, z1), (*e, z1)]; L = hypot(b[0] - a[0], b[1] - a[1]); w = hypot(a[0] - e[0], a[1] - e[1]) / ts; uv = [(t / ts, w), ((t + L) / ts, w), ((t + L) / ts, 0), (t / ts, 0)]; t += L
        face(q, m, uv, None, g, bw); face([(x, y, z0) for x, y, _ in q[::-1]], m, uv[::-1], None, g, bw)
        face([(*e, z1), (*c, z1), (*c, z0), (*e, z0)], fm, None, None, g, bw)
        if back: face([(*b, z1), (*a, z1), (*a, z0), (*b, z0)], m, None, None, g, bw)

def bore_floor():
    slab([(-14.2, -.05), (14.2, -.05), (14.2, -3.2), (-14.2, -3.2)], 6, -6, MD)
    for sx in (-1, 1):
        mk = mark(); slab([(11.9, 0), (11.95, .12), (12.3, .78), (12.42, .9), (13.3, .9), (13.3, 0)], 6, -6, CP)
        slab([(12.17, .56), (12.29, .78), (12.24, .8), (12.12, .58)], 6, -6, ED)
        for z in (-4.5, 1.5): box(11.99, .1, z, .12, .12, 1., MD, bw=0.)
        if sx < 0: xform(mk, Matrix.Diagonal((-1, 1, 1, 1)))

@obj
def DivePortal():
    # Mouth of the dive tunnel on the crest of the sea wall. Origin at road level, the bore runs towards -z.
    # A raked ceramic hood, splayed cheeks and two breakwater towers.
    bev(.12)
    for k, (grow, z, m) in enumerate(((0, 0, MW), (1.5, 3.2, MD), (2.4, 6.4, MW), (4.2, 9.6, MD))):
        i_ = vault(13.3 + grow, 3.4, 11. + grow * .8); o = vault(17.2 + grow * 1.25, 3.4, 15. + grow); f = vault(13.3 + grow + .05, 3.4, 11.05 + grow * .8)
        rib(o, i_, z - .1, 3.2, m, MD, True, .14)
        if k in (0, 2): rib(vault(13.7 + grow, 3.4, 11.4 + grow * .8), vault(13.22 + grow, 3.4, 10.92 + grow * .8), z + .4, .5, ED)
    for sx in (-1, 1):
        mk = mark(); bev(.12); slab([(16.6, -24), (30, -24), (28.5, 4), (24, 9.5), (16.6, 12.5)], -1.5, -9, CW, (1, 1))
        # Tower: battered shaft, recessed gallery, parapet deck, louvres, lights in hoods.
        grid([[(29 + a * w, y, -4 + b * d) for a, b in rrect(1, 1, .06, 3)] for y, w, d in ((-28, 7.4, 9.4), (15.2, 6.9, 8.9), (15.7, 5.7, 7.7), (18.3, 5.5, 7.5), (18.8, 7.2, 9.2), (19.5, 7.2, 9.2))], CW, True)
        bev(.05)
        for k in range(6): box(29 - 2.35 + k * .94, 17, -4, .16, 2.5, 7.95, MW)
        for k in range(5): box(29, 1.2 + k * 3., .62, 4.9, .5, .5, MD); box(29, 1.06 + k * 3., .84, 4.4, .16, .12, ED)
        for k in range(5): box(29, 2.4 + k * 3., .56, 3.4, .06, .22, FR, bw=0.); box(29, 2.7 + k * 3., .56, 3.4, .06, .22, FR, bw=0.)
        rail([(25.7, 19.5, .3), (32.3, 19.5, .3), (32.3, 19.5, -8.3), (25.7, 19.5, -8.3), (25.7, 19.5, .3)], 1.1); ladder(32.3, .75, 2, 20.4, .6)
        box(30.5, 20.2, -5.5, 1.8, 1.4, 2.4, MW); tube((29, 19.4, -4), (29, 26, -4), .16, FR, 12, .07); beacon((29, 26.2, -4), .5); tube((28.4, 23.6, -4), (29.6, 23.6, -4), .04, FR, 6)
        # Storm shutter arm folded back against the tower: box girder on a trunnion with a ram.
        beam((25.2, 1, 1.2), (21.6, 13, 3.4), .8, 1.1, HZ, c=.15); tube((25.2, 1, 0), (25.2, 1, 2.4), .9, FR, 28); tube((25.2, 1, 2.4), (25.2, 1, 2.6), .55, MD, 20)
        for a in range(8): bolt((25.2 + .72 * cos(a * pi / 4), 1 + .72 * sin(a * pi / 4), 2.4), Z, .06, .07)
        tube((26.6, -1, 1.3), (24.6, 5.4, 2.2), .26, MD, 16); tube((24.6, 5.4, 2.2), (23.4, 8.6, 2.7), .13, FR, 14)
        if sx < 0: xform(mk, Matrix.Diagonal((-1, 1, 1, 1)))
    bev(.12); slab([(-16.6, 12.), (16.6, 12.), (14, 17.2), (-14, 17.2)], -1.5, -9, CW, (1, 1)); rail([(-13.8, 17.2, -1.8), (13.8, 17.2, -1.8)], 1.1, post=2.)
    box(0, 14.6, -1.35, 20, 2.6, .4, MD); box(0, 14.6, -1.14, 19.4, 2.0, .1, MD); [box(x, 14.6, -1.2, .3, 2.9, .6, FR) for x in (-10, 10)]
    emit('DivePortal', shade=tide(-16., -9.))

@obj
def DiveTunnel():
    # 12 m of enclosed bore through the wall and under the waves: ribbed ceramic lining, service
    # pipes, a chasing light rail at shoulder height and a pair of crown lights.
    bev(.05); liner(vault(13.3, 3.4, 11.), -6, 6, CP); liner(vault(16., 3.4, 13.6)[1:-1], -6, 6, CW, False)
    slab([(-16., 3.4), (16., 3.4), (18.5, -10), (21., -30), (-21., -30), (-18.5, -10)], 6, -6, CW)
    for z in (-3, 3): rib(vault(13.32, 3.4, 11.02), vault(12.75, 3.4, 10.4), z, .9, MW, None, False, .08); rib(vault(13.32, 3.4, 11.02), vault(12.98, 3.4, 10.68), z, 1.3, MD)
    rib(vault(13.32, 3.4, 11.02), vault(12.95, 3.4, 10.6), 0, .5, MD); rib(vault(13.0, 3.4, 10.68), vault(12.92, 3.4, 10.57), 0, .22, ED)
    for sx in (-1, 1):
        mk = mark()
        for y, r in ((4.7, .26), (5.35, .16), (5.75, .16)):
            x = 13.3 * sqrt(max(0, 1 - ((y - 3.4) / 7.6) ** 2)) - .45; tube((x, y, 6), (x, y, -6), r, FR if r > .2 else HZ, 14, caps=(0, 0), bw=0.)
            for z in (-5.2, -1.4, 1.4, 5.2): tube((x, y, z - .05), (x, y, z + .05), r + .035, MD, 14); box(x + .2, y - .02, z, .5, .06, .08, FR)
        slab([(13.32, 1.35), (13.05, 1.5), (13.05, 2.9), (13.32, 3.05)], 2.4, -2.4, MD, (1, 1)); slab([(13.06, 2.08), (12.97, 2.08), (12.97, 2.32), (13.06, 2.32)], 6, -6, ED)
        slab([(13.06, 1.9), (12.93, 1.94), (12.93, 2.02), (13.06, 2.06)], 6, -6, FR); slab([(13.06, 2.34), (12.93, 2.38), (12.93, 2.46), (13.06, 2.5)], 6, -6, FR)
        for z in (-4.6, 4.6): box(13.2, 1.8, z, .26, 1.2, .8, FR); box(13.06, 1.95, z, .04, .1, .3, MD, bw=0.)
        slab([(3.0, 10.78), (3.8, 10.72), (3.74, 10.44), (3.06, 10.5)], 2.05, -2.05, MD, (1, 1)); slab([(3.12, 10.52), (3.68, 10.48), (3.66, 10.42), (3.14, 10.46)], 1.9, -1.9, EW, (1, 1))
        if sx < 0: xform(mk, Matrix.Diagonal((-1, 1, 1, 1)))
    bore_floor(); emit('DiveTunnel', shade=tide(-16., -9.))

@obj
def DiveWindow():
    # Last stretch of the bore: the lining opens into tall bays, so the sea arrives in flashes.
    bev(.06); liner([p for p in vault(13.6, 3.4, 11.) if p[1] >= 1.], -6, 6, GT)
    for z in (-5.22, 0, 5.22):
        rib(vault(14.6, 3.4, 12.), vault(12.9, 3.4, 10.3), z, 1.5, MW, MD, True, .12)
        if z == 0: rib(vault(12.95, 3.4, 10.35), vault(12.84, 3.4, 10.24), 0, .3, ED)
    for sx in (-1, 1):
        mk = mark(); slab([(12.85, -.6), (13.0, 1.5), (13.1, 1.6), (14.4, 1.6), (14.4, -.6)], 6, -6, CP); slab([(12.87, 1.0), (12.96, 1.0), (13.0, 1.26), (12.9, 1.26)], 6, -6, ED)
        for a in (.45, .8, 1.15):
            x, y = 13.35 * cos(a), 3.4 + 7.4 * sin(a); pipe([(x, y, 6), (x, y, -6)], .13, MW, 12, caps=(0, 0)); pipe([(x * .985, y - .1, 6), (x * .985, y - .1, -6)], .05, MD, 8, caps=(0, 0))
        if sx < 0: xform(mk, Matrix.Diagonal((-1, 1, 1, 1)))
    bore_floor(); emit('DiveWindow')

# ---------------------------------------------------------------- the deep
def hoop(rx, ry, cy, m=FR, n=56, a0=0., a1=tau, d=1., bolts=True):
    """Steel I-section hoop whose inner flange face lies on the ellipse rx, ry; d wide."""
    sec = [(0, -d / 2), (0, d / 2), (.07, d / 2), (.1, d / 2 - .05), (.1, .11), (.4, .09), (.4, d * .36), (.52, d * .36), (.52, -d * .36), (.4, -d * .36), (.4, -.09), (.1, -.11), (.1, -d / 2 + .05), (.07, -d / 2)]
    full = a1 - a0 > 6.28; A_ = [a0 + (a1 - a0) * i / n for i in range(n + (not full))]
    at = lambda a, o, z: ((rx + o) * cos(a), cy + (ry + o) * sin(a), z)
    rows = [[at(a, o, z) for o, z in sec] for a in A_]
    grid(rows + ([rows[0]] if full else []), m, True, (0, 0), bw=0.)
    if bolts:
        for i in range(0, len(A_) - (not full)):
            a = A_[i] + (a1 - a0) / n * .5; q = Vector((-cos(a), -sin(a), 0))
            for z in (-d * .36, d * .36): p = Vector(at(a, 0, z)); tube(p, p + q * .035, .045, m, 6, caps=(0, 1), up=Z, bw=0.)
def mullion(rx, ry, cy, a, r=.07, m=MD):
    p = lambda k, z: ((rx - k) * cos(a), cy + (ry - k) * sin(a), z); pipe([p(0, 6), p(0, -6)], r, m, 8, caps=(0, 0))

@obj
def Tube():
    # 12 m of seabed tube: glass vault in a steel hoop with jointed panels over a dark hull, kerb, cable tray, floor light lines.
    up = ellipse(13.6, 10., 48, 1.0, 0, pi); grid([[(x, y, 6) for x, y in up], [(x, y, -6) for x, y in up]], GT, False, orient=False)
    bev(.05); slab([(-13.6, 1.0), (-12.75, -.5), (-11.6, -1.2), (11.6, -1.2), (12.75, -.5), (13.6, 1.0), (13.98, 1.0), (13.7, -.4), (12.4, -3.2), (-12.4, -3.2), (-13.7, -.4), (-13.98, 1.0)], 6, -6, MD)
    mk = mark(); hoop(13.42, 9.82, 1., a0=-.06, a1=pi + .06, n=44); xform(mk, TR(z=6))     # the hoop stands on the joint, where the road's curve would show
    for a in (.42, .82, pi / 2, pi - .82, pi - .42): mullion(13.57, 9.97, 1., a)
    for sx in (-1, 1):
        mk = mark(); bev(.03); slab([(11.75, -1.0), (11.8, .06), (11.9, .2), (12.62, .2), (12.72, .12), (12.72, -1.)], 6, -6, CW); slab([(12.24, .2), (12.28, .27), (12.38, .27), (12.42, .2)], 6, -6, EC)
        slab([(12.8, .3), (12.8, .38), (13.2, .5), (13.22, .42)], 6, -6, FR); [pipe([(x, y, 6), (x, y, -6)], r, m, 8, caps=(0, 0)) for x, y, r, m in ((12.88, .42, .05, MD), (13.0, .47, .06, MD), (13.12, .5, .04, HZ))]
        slab([(13.34, .92), (13.3, 1.06), (13.62, 1.12), (13.98, 1.06), (13.98, .9)], 6, -6, FR)
        for z in (-5.5, 5.5): box(12.98, .2, z, .4, .4, .06, FR)
        for z in (-3, 3): box(12.98, .62, z, .3, .28, .42, MW); box(11.86, .1, z, .16, .1, 1., MD, bw=0.)
        if sx < 0: xform(mk, Matrix.Diagonal((-1, 1, 1, 1)))
    emit('Tube')

@obj
def TubeSaddle():
    # Origin at the foot; 10 m tall (scaled to reach the tube): grown-over footing, twin legs, bracing, a cradle on bearings.
    mk = mark(); lathe([(3.0, 0), (2.9, .7), (2.2, 1.2)], RF, 16); blob((1.6, .3, 1.2), 1.3, RF); blob((-1.8, .3, -.9), 1.2, RF); organic(mk, RF, .28, 700, ((.9, .22), (2.5, .1)), 2); bev(.06)
    for s in (-1, 1):
        grid([[(s * x + a * w, y, b * w * 1.3) for a, b in rrect(1, 1, .18, 3)] for y, x, w in ((.8, .8, 1.), (5, 2.6, .8), (9.2, 5.2, .75))], MD); tube((s * 3.4, 6.2, 0), (s * 1.0, 9.4, 0), .16, RU, 12)
        for q in (3.0, 7.6): box(s * q, 9.98, 0, 1.5, .3, 1.7, RU); tube((s * q, 9.4, 0), (s * q, 9.9, 0), .4, FR, 18)
    tube((-2.2, 4.2, 0), (2.2, 4.2, 0), .2, RU, 12); grid([[(x, 9.45 + b * .7 + .02 * x * x * .1, a * 2.2) for a, b in rrect(1, 1, .12, 3)] for x in np.linspace(-9, 9, 13)], MD)
    for x in (-8.4, 8.4): box(x, 10.05, 0, 1.2, .5, 2.3, MD)
    tube((0, 4.4, .5), (0, 8.8, .5), .09, EC, 10); emit('TubeSaddle', shade=tide(.5, 5.))

@obj
def LiftRing():
    # Launch-shaft accelerator ring round the tube: dark coil housings on a steel hoop, white-hot inner band.
    bev(.08); n = 72
    def lp(pts, m, **kw):
        rows = [[(r * cos(a), 1. + (r - 3.4 - (r - 15.) * .2) * sin(a), z) for r, z in pts] for a in (tau * i / n for i in range(n))]; grid(rows + [rows[0]], m, True, (0, 0), **kw)
    lp([(15.0, .75), (15.0, .42), (15.18, .36), (15.18, -.36), (15.0, -.42), (15.0, -.75), (15.3, -1.1), (17., -1.1), (17.3, -.8), (17.3, .8), (17., 1.1), (15.3, 1.1)], MD, bw=.06)
    lp([(15.08, .12), (15.08, -.12), (15.2, -.12), (15.2, .12)], EW)
    for k in range(24):
        mk = mark(); a = tau * (k + .5) / 24; grid([[(r, b * w, a_ * d) for a_, b in rrect(1, 1, .14, 2)] for r, w, d in ((15.25, 1.9, 2.28), (16.9, 2.2, 2.4), (17.75, 1.5, 2.0))], MD); box(16.3, 0, 1.2, 1.1, .12, .06, FR); box(16.3, 0, -1.2, 1.1, .12, .06, FR)
        c, s = cos(a), sin(a); M = Matrix(((c, -s, 0, 0), (s, c, 0, 1. - 3.4 * s), (0, 0, 1, 0), (0, 0, 0, 1))); xform(mk, M)
    for z in (-.95, .95): pipe([(17.55 * cos(a), 1 + 13.7 * sin(a), z) for a in np.linspace(0, tau, 73)], .13, FR, 8, caps=(0, 0))
    for k in range(4): a = tau * (k + .5) / 4; mk = mark(); lathe([(.9, 0), (.8, .5), (.35, .7)], FR, 18); xform(mk, TR(17.1 * cos(a), 1 + 13.3 * sin(a), 0) @ RZ(a - pi / 2))
    emit('LiftRing')

def blob(c, r, m, n=14, k=8, flat=1.0):
    sphere(c, r, m, n, k, flat)

def kelp(name, h, n):
    # Giant kelp: wavy stipes sheathed in crossed cards of blades, with single long blades trailing out of the column.
    r_ = np.random.default_rng(len(name) + n)
    for k in range(n):
        a0 = tau * k / n + .4; base = Vector((cos(a0) * 1.1, 0, sin(a0) * 1.1)); ph = r_.random() * tau; top = h * (.52 + .46 * r_.random())
        at = lambda y: base + Vector((sin(y * .18 + ph) * .6, y, cos(y * .13 + ph) * .5))
        step = 3.6; y = .2
        while y < top - .2:
            y1 = min(y + step, top); a = r_.random() * pi; w = (1.6 + .8 * y / top) * r_.uniform(.75, 1.2) * (.75 if y < 4 else 1.); f = (y1 - y) / step
            for q in (0, 1):
                d = Vector((cos(a + q * pi / 2), 0, sin(a + q * pi / 2))) * w * (1 if r_.random() < .5 else -1)
                rows = [[at(v) - d * k, at(v) + d * k] for v, k in ((v, min(1., .03 + (top - v) / 6.5)) for v in (y, (y + y1) / 2, y1))]; grid(rows, KF, False, orient=False, uv01=(.004, .01, .484, .01 + .97 * f))
            y = y1 - .15
        for i in range(int(top * .8)):
            y = 2 + (top - 2) * (i + r_.random()) / (top * .8); a = ph + i * 2.4 + r_.normal(0, .3); out = Vector((cos(a), 0, sin(a))); L = r_.uniform(1.8, 3.2); s = Vector((-sin(a), r_.uniform(-.5, .5), cos(a))) * L * .17
            c = at(y); g = r_.uniform(.1, .5); P = [c + out * L * t + Y * L * (g * t - .75 * t * t) for t in (0, .35, .7, 1)]
            grid([[p - s, p + s] for p in P], KF, False, orient=False, uv01=(.512, .0, .99, .925))
    emit(name, 180, lambda p, n, m: (.62 + .38 * min(1, p.y / h), min(1., p.y * .05 / 3), 0), wn=False)
@obj
def Kelp_A(): kelp('Kelp_A', 28, 3)
@obj
def Kelp_B(): kelp('Kelp_B', 42, 2)

def reef(tip, tint=0., floor=.35):
    """COLOR_0 for reef life: shade, glow (from tip(p, n)), hue shift."""
    return lambda p, n, m: (min(1., floor + .65 * min(1., max(0., p.y / .8)) * (.75 + .25 * n.y)), max(0., min(1., tip(p, n))), min(1., max(0., tint + .5 + .5 * nz(p, .9))))
def twig(p, d, l, r, m, k=8, n=4, curl=.2, r_=None, tipf=.55):
    """One curved, round-ended coral finger; returns its end and direction."""
    P = [Vector(p)]; d = Vector(d).normalized(); w = Vector(r_.normal(0, curl, 3))
    for i in range(n): d = (d + w / n + Y * .06).normalized(); P.append(P[-1] + d * l / n)
    e = r * tipf; R = [r + (e - r) * i / n for i in range(n + 1)]; P += [P[-1] + d * e * .6, P[-1] + d * e * .95]; R += [e * .75, e * .15]
    pipe(P, R, m, k, caps=(0, 0), bw=0.); return P[n], d
@obj
def Coral_Branch():
    # Staghorn: forking antlers from one encrusted base, fused where they meet.
    r_ = np.random.default_rng(5); mk = mark(); blob((0, .1, 0), .5, BC, 12, 6, .6); tips = []
    def grow(p, d, l, r, depth):
        q, e = twig(p, d, l, r, BC, 8, 3, .35, r_, .72)
        if depth:
            for s in (-1, 1):
                nd = (e + Vector(r_.normal(0, .5, 3)) + Vector((s * .4, .15, r_.normal(0, .4)))).normalized(); nd.y = max(nd.y, .12); grow(q, nd, l * r_.uniform(.66, .86), r * .76, depth - 1)
        else: tips.append(q)
    for k in range(5): a = k * 1.257 + r_.uniform(-.3, .3); grow(Vector((.15 * cos(a), .1, .15 * sin(a))), Vector((cos(a) * .75, .9, sin(a) * .75)), .85, .135, 3)
    V[:] = [Vector((max(-1.65, min(1.65, v.x)), min(v.y, 3.1), max(-1.3, min(1.3, v.z)))) for v in V]
    organic(mk, BC, .05, 3000, ((5., .012),), 2); emit('Coral_Branch', 90, reef(lambda p, n: 1 - min((p - q).length for q in tips) / .3), wn=False)

@obj
def Coral_Table():
    # Table coral: a stalk under stacked, lobed plates bristling with short fingers, pale at the growing rim.
    r_ = np.random.default_rng(3); mk = mark(); lathe([(.75, 0), (.45, .4), (.4, 1.0), (.9, 1.5), (1.7, 1.75)], BC, 16); plates = ((0, 1.78, 0, 3.0, 1), (-1.3, 1.15, .7, 1.5, 7))
    def edge(a, R, s): return R * (1 + .13 * sin(3 * a + s) + .08 * sin(7 * a + s * 2) + .04 * sin(13 * a + s * 3))
    for cx, cy, cz, R, s in plates:
        grid([[(cx + edge(a, R, s) * f * cos(a), cy + h + .06 * sin(5 * a + s) * f, cz + edge(a, R, s) * f * sin(a)) for a in (tau * i / 48 for i in range(48))] for f, h in ((.05, -.12), (.6, -.06), (.97, .06), (1., .14), (.94, .19), (.6, .11), (.05, .08))], BC)
    organic(mk, BC, .05, 3000, ((2.5, .05), (7., .02)), 2)
    for cx, cy, cz, R, s in plates:
        for i in range(int(R * R * 13)):
            a = i * 2.39996; f = sqrt((i + .5) / (R * R * 13)) * .97; r = edge(a, R, s) * f; p = (cx + r * cos(a), cy + .1 + .08 * f, cz + r * sin(a)); h = r_.uniform(.1, .2)
            tube(p, (p[0] + r_.normal(0, .03) + .06 * cos(a) * f, p[1] + h, p[2] + r_.normal(0, .03) + .06 * sin(a) * f), .07, BC, 5, .035, caps=(0, 1), bw=0.)
    emit('Coral_Table', 90, reef(lambda p, n: max(0., (hypot(p.x, p.z) - 2.5) / .8) * .8 + max(0., (p.y - 2.02) / .12) * .5, .3), wn=False)

@obj
def Coral_Tube():
    # Tube sponges: leaning barrels with flared, rounded lips and dark throats.
    r_ = np.random.default_rng(14); lips = []
    for k in range(9):
        a = k * 2.4; d = .28 + .3 * sqrt(k); x, z = cos(a) * d * .9, sin(a) * d * .72; h = r_.uniform(1.3, 2.9) * (1.1 - .1 * d); lx, lz = x * .22, z * .22; w = r_.uniform(.8, 1.1)
        rows = []
        for f, r in ((0, .3), (.08, .24), (.3, .23), (.55, .27), (.8, .31), (.93, .34), (.985, .35), (1., .31), (.985, .265), (.9, .23), (.6, .17)):
            c = Vector((x + lx * f * f * 1.4, h * f, z + lz * f * f * 1.4)); rows.append([c + Vector((cos(q), 0, sin(q))) * r * w * (1 + .045 * sin(q * 7 + k) + .1 * nz((q, f * 5, k), 1.3)) for q in (tau * i / 16 for i in range(16))])
        grid(rows, BC, True, (0, 0), orient=False, flip=True, bw=0.); lips.append((Vector((x + lx * 1.4, h, z + lz * 1.4)), .34 * w))
    def glow(p, n): return max(1 - abs((p - c).length - r) / .12 for c, r in lips)
    def sh(p, n, m):
        s, g, t = reef(glow, .5)(p, n, m); inside = any((Vector((p.x, 0, p.z)) - Vector((c.x, 0, c.z))).length < r * .8 and p.y < c.y - .03 and n.y < .2 and (p.y > c.y * .5) and Vector((n.x, 0, n.z)).dot(Vector((p.x - c.x, 0, p.z - c.z))) < 0 for c, r in lips); return (s * (.25 if inside else 1), g * (not inside), t)
    emit('Coral_Tube', 90, sh, wn=False)

@obj
def Coral_Fan():
    # Gorgonian: stems spread from one holdfast and fork again and again in a single, slightly cupped plane.
    r_ = np.random.default_rng(21); blob((0, .05, 0), .2, BC, 10, 6, .6)
    def grow(x, y, a, l, r, g):
        P = [(x, y)]; b = a
        for i in range(3): b += r_.normal(0, .07) + (pi / 2 - b) * .03; P.append((P[-1][0] + cos(b) * l / 3, P[-1][1] + sin(b) * l / 3))
        q = [Vector((u, v, .1 * u * u + .05 * sin(v * 3 + u * 2))) for u, v in P]; R = [r + (r * .78 - r) * i / 3 for i in range(4)]; k = 1 if g < 4 else 3; pipe(q[::k], R[::k], BC, 4 if g < 3 else 3, caps=(0, 0), bw=0., up=Z)
        x, y = P[-1]
        if g < 6 and hypot(x / 2.1, y / 2.3) < .93:
            sp = r_.uniform(.2, .34); grow(x, y, b + sp, l * r_.uniform(.8, 1.), r * .76, g + 1); grow(x, y, b - sp * r_.uniform(.8, 1.2), l * r_.uniform(.8, 1.), r * .76, g + 1)
            if g in (1, 2, 3) and r_.random() < .55: grow((P[1][0]), P[1][1], a + r_.choice((-1, 1)) * .75, l * .75, r * .6, g + 2)
    for a in (.55, .98, 1.42, 1.85, 2.3, 2.62): grow(0, .08, a, .52, .052, 0)
    V[:] = [Vector((max(-2.2, min(2.2, v.x)), max(-.1, min(v.y, 2.38)), v.z * .45)) for v in V]
    emit('Coral_Fan', 180, reef(lambda p, n: (hypot(p.x, p.y) - 1.5) / .9, .85), wn=False)

@obj
def Coral_Brain():
    # A boulder brain coral with two young heads, on a skirt of rock.
    mk = mark()
    for c, r, f in (((0, .35, 0), 1.18, .78), ((1.05, .12, .55), .5, .8), ((-.8, .1, -.95), .55, .7)): blob(c, r, BN, 32, 18, f)
    organic(mk, BN, .06, 2200, ((.9, .1), (2.2, .03)), 6); emit('Coral_Brain', 90, reef(lambda p, n: .22 + .2 * nz(p, 1.6), .15), wn=False)

@obj
def Anemone():
    # Ribbed column, oral disc and three rings of curling tentacles.
    r_ = np.random.default_rng(2); rows = [[(r * (1 + .04 * cos(12 * q)) * cos(q), y, r * (1 + .04 * cos(12 * q)) * sin(q)) for q in (tau * i / 24 for i in range(24))] for r, y in ((.8, -.02), (.62, .1), (.55, .35), (.6, .56), (.74, .68), (.7, .74), (.35, .68), (.1, .66))]; grid(rows, BC, True, (0, 1), bw=0.)
    for R, n, L, up in ((.68, 22, .95, .55), (.52, 16, .9, 1.1), (.34, 10, .75, 2.2)):
        for k in range(n):
            a = tau * k / n + R * 5; o = Vector((cos(a), 0, sin(a))); p = o * R + Y * .7; d = (o + Y * up).normalized(); P = [p]; w = r_.normal(0, .16)
            for i in range(5): d = (d + o * (.1 if i < 2 else -.12) + Y * .13 + Vector((-sin(a), 0, cos(a))) * w).normalized(); P.append(P[-1] + d * L / 5 * r_.uniform(.85, 1.05))
            pipe(P, [.06, .055, .048, .04, .036, .012], BC, 5, caps=(0, 0), bw=0.)
    emit('Anemone', 180, reef(lambda p, n: (p.y - 1.15) / .45, .6, .3), wn=False)

def silt(p, n, m):
    """Sediment and weed on upward faces, dark undersides and foot."""
    k = max(0., n.y) ** 2 * (.6 + .5 * nz(p, .8)); d = .45 + .55 * min(1., max(0., p.y + .4)); return (d * (.82 - .14 * k), d * (.84 - .02 * k), d * (.75 - .24 * k))
@obj
def ReefRock():
    # Weathered outcrop: ledges and overhangs fused from boulders, skinned with the scanned rock.
    mk = mark()
    for x, y, z, r, f in ((0, .5, 0, 1.9, .75), (1.5, .3, 1., 1.15, .8), (-1.35, .4, .8, 1.1, 1.05), (.4, .3, -1.5, 1.05, .8), (-.5, 1.35, -.3, 1.0, .6), (.9, 1.2, .3, .75, .7), (-1.8, .1, -.9, .8, .7)): blob((x, y, z), r, RR, 10, 6, f)
    organic(mk, RR, .1, 2600, ((.55, .5), (1.3, .22), (3., .05)), 2, 3); clip((-2.9, -.6, -2.7), (2.9, 2.25, 2.7)); emit('ReefRock', 70, silt, 1.4, False)
def clip(lo, hi):
    for v in V:
        for i in range(3): v[i] = max(lo[i], min(hi[i], v[i]))

@obj
def VentChimney():
    # Black smoker field: a talus mound and a cluster of knobbly sulphide spires, crusted pale, glowing only at their mouths.
    r_ = np.random.default_rng(21); mk = mark(); blob((0, .6, 0), 2.6, RR, 12, 6, .55); mouths = []
    for x, z, h, r in ((0, 0, 7.0, .95), (1.3, .5, 4.6, .6), (-1.1, .8, 5.4, .62), (.4, -1.25, 3.8, .55), (-1.3, -.9, 2.9, .5), (1.6, -.7, 2.6, .42)):
        lx, lz = x * .12, z * .12
        pipe([(x + lx * t * 3, h * t * .985, z + lz * t * 3) for t in (0, .2, .4, .6, .8, 1)], [r * k for k in (1.5, 1.05, .9, .72, .6, .42)], RR, 10, bw=0.); mouths.append((x + lx * 3, h, z + lz * 3, r * .4))
        for i in range(int(h * 3.4)):
            t = r_.random() ** .7; a = r_.random() * tau; q = r * (1.35 - .8 * t); o = Vector((cos(a), 0, sin(a))); p = Vector((x + lx * t * 3, h * t * .93, z + lz * t * 3)) + o * q * .6; tube(p, p + o * q * .55 + Y * r_.uniform(.25, .7), r * .26, RR, 6, r * .1)
    organic(mk, RR, .1, 3600, ((1.3, .16), (3.5, .1), (8., .05)), 1, 5); clip((-3.2, -.3, -3.1), (3.2, 7.02, 3.1))
    for x, y, z, r in mouths[:4]: lathe([(r * 1.05, y - .1), (r * .95, y + .03), (r * .6, y + .02), (r * .45, y - .15)], RR, 12, x, z, caps=(0, 0), bw=0.); lathe([(r * .62, y - .03), (0, y - .06)], EL, 12, x, z, (0, 0))
    def crust(p, n, m): k = .5 + .5 * nz(p, 1.1); t = min(1., max(0., p.y / 5)); g = .24 + .3 * k + .32 * t * k; return (g * (1 + .2 * k), g, g * (.92 - .2 * k))
    emit('VentChimney', 80, crust, 1., False)

# ---------------------------------------------------------------- the drowned city
def quad(P, m, out, g, bw=0.):
    P = [Vector(p) for p in P]; n = (P[1] - P[0]).cross(P[2] - P[0]); face(P if n.dot(out) > 0 else P[::-1], m, None, None, g, bw)
def facade(a, b, c, y0, top, fl, bay, r_, hole=.14, depth=.55, seed=0):
    """A concrete frame wall from a to b (x, z; c = plan centre) with recessed windows; bays above top(u) and torn patches are gone."""
    a = Vector((a[0], 0, a[1])); b = Vector((b[0], 0, b[1])); t = (b - a).normalized(); L = (b - a).length; n = Vector((-t.z, 0, t.x)); n = n if n.dot((a + b) / 2 - Vector((c[0], 0, c[1]))) > 0 else -n
    nb = max(1, round(L / bay)); w = L / nb; g = newpid(); P = lambda u, y, d: a + t * u - n * d + Y * y
    for i in range(nb):
        roof = top((i + .5) / nb)
        for j in range(400):
            yb = y0 + j * fl; yt = yb + fl
            if yt > roof + .3 * fl: break
            if .5 + .5 * nz((i * .55, j * .42, seed), 1.) + r_.uniform(-.12, .12) > 1 - hole and j: continue
            u0, u1 = i * w, i * w + w; v0, v1 = u0 + w * .12, u1 - w * .12; s0, s1 = yb + fl * .27, yt - fl * .13
            O = [P(u0, yb, 0), P(u1, yb, 0), P(u1, yt, 0), P(u0, yt, 0)]; I = [P(v0, s0, 0), P(v1, s0, 0), P(v1, s1, 0), P(v0, s1, 0)]; B = [q - n * depth for q in I]
            for k in range(4):
                k2 = (k + 1) % 4; quad([O[k], O[k2], I[k2], I[k]], RF, n, g); quad([I[k], I[k2], B[k2], B[k]], RF, (B[(k + 2) % 4] - I[k]), g)
            if r_.random() < .8: quad(B, PD, n, g)
def rebar(p, d, r_, n=3, L=1.6, r=.045):
    for _ in range(n):
        q = Vector(p) + Vector(r_.normal(0, .3, 3)) * Vector((1, .25, 1)).length * .5; e = (Vector(d) + Vector(r_.normal(0, .25, 3))).normalized(); l = L * r_.uniform(.5, 1.2); s = r_.normal(0, .3)
        pipe([q - e * .2, q + e * l * .5, q + e * l * .8 - Y * l * (.12 + .1 * abs(s)), q + e * l - Y * l * (.3 + .2 * abs(s))], r, RU, 3, caps=(0, 0), bw=0.)
def torn(cx, cz, w, d, y, r_, th=.42, bite=.35, m=RF, bars=8):
    """A floor slab whose outline has been broken away, reinforcement hanging from the breaks."""
    n = 22; rows = [[], []]; ph = r_.random() * 9
    for i in range(n):
        a = tau * i / n; k = 1 / max(abs(cos(a)), abs(sin(a))); f = 1 - bite * max(0., .15 + nz((cos(a) * 1.3, sin(a) * 1.3, ph), 1.4)) * 1.7 - r_.uniform(0, .05); f = max(f, .3)
        x, z = cx + cos(a) * k * w / 2 * f, cz + sin(a) * k * d / 2 * f; q = r_.uniform(.0, .3); rows[0].append((x - cos(a) * q, y - th, z - sin(a) * q)); rows[1].append((x, y, z))
        if f < .93 and bars > 0 and r_.random() < .6: rebar((x, y - th * .5, z), (cos(a), 0, sin(a)), r_, 2); bars -= 1
    grid(rows, m, True, bw=.04)
def streamers(pts, r_, L=(5, 14), w=.8):
    """Kelp hanging in cards from ledges."""
    for p in pts:
        p = Vector(p); l = r_.uniform(*L); a = r_.random() * pi; d = Vector((cos(a), 0, sin(a))) * w; o = Vector(r_.normal(0, .5, 3)); grid([[p - d, p + d], [p - d + o - Y * l * .5, p + d + o - Y * l * .5], [p - d * .6 - Y * l, p + d * .6 - Y * l]], KF, False, orient=False, uv01=(.004, .99, .484, .99 - .97 * min(1, l / 9)))
def mound(R, seed, tris=1700, flat=.2):
    """Silt and fallen masonry banked round the foot of a ruin."""
    r_ = np.random.default_rng(seed); mk = mark(); blob((0, -.6, 0), R, RR, 20, 8, flat)
    for k in range(9): a = r_.random() * tau; q = R * r_.uniform(.45, .85); box(q * cos(a), R * flat * (1 - q / R) + .3, q * sin(a), r_.uniform(2, 6), r_.uniform(1.6, 3.4), r_.uniform(1.5, 4), RR, r_.random() * 3, 0.)
    organic(mk, RR, R / 30, tris, ((.12, 1.1), (.45, .55)), 1, seed)
def drowned(p, n, m):
    """Ruin shade: silt and weed on ledges, darker undersides, a slow drift of tone with height."""
    if m == KF: return (.7, .03, 0)
    if m == PD: k = max(.15, 1. + 2.2 * nz(p, .23)); return (k, k, k * .9)
    k = max(0., n.y); g = (.62 + .3 * nz(p, .07) + .16 * nz(p, .5)) * (1 - .5 * max(0., -n.y)); return (g * (1 - .1 * k), g * (1 + .02 * k), g * (.96 - .22 * k))
def frame_tower(name, tiers, seed, fl=4., bay=3.7, sides=None, hole=.24, spire=True):
    """tiers: (w, d, y0, y1, ox, oz, broken). Frame walls with torn patches, floors behind them, a shattered crown, a bent mast."""
    r_ = np.random.default_rng(seed); led = []
    for ti, (w, d, y0, y1, ox, oz, br) in enumerate(tiers):
        Q = sides(w) if sides else [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)]; Q = [(ox + x, oz + z) for x, z in Q]; n = len(Q); bev(.08)
        for i in range(n):
            a, b = Q[i], Q[(i + 1) % n]; ph = seed * 3.7 + i * 1.9 + ti
            f = lambda u, a=a, b=b: y1 - br * max(0., .45 + .9 * nz((a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u, ph), .09)) - (br > 0) * fl * int(r_.integers(0, 2))
            facade(a, b, (ox, oz), y0, f, fl, bay, r_, hole, .5, ph)
        floors = int((y1 - y0 - br * .75) / fl + .01)
        for k in range(1, floors + 1):     # floors: a lip outside the wall and the slab seen through the holes
            y = y0 + k * fl
            if sides: lathe([(w / 2 * cos(pi / n) - 1., y - .4), (w / 2 + .12, y - .4), (w / 2 + .12, y), (w / 2 * cos(pi / n) - 1., y)], RF, n, ox, oz, a0=pi / n, a1=pi / n + tau, caps=(1, 1), bw=0.)
            else: box(ox, y - .2, oz, w + .34, .4, d + .34, RF, bw=0.)
        box(ox, (y0 + y1 - br) / 2, oz, w * .34, y1 - br - y0, d * .3, RF, bw=0.)
        y = y0 + floors * fl
        while br and y + fl < y1 + 1:     # broken crown: columns still carrying torn slabs
            y += fl; torn(ox + r_.uniform(-.08, .08) * w, oz + r_.uniform(-.08, .08) * d, w * r_.uniform(.62, .95), d * r_.uniform(.62, .95), y, r_)
            for k in range(6): u, v = r_.uniform(-.42, .42, 2); h = fl * (1 if r_.random() < .6 else r_.uniform(.3, .8)); box(ox + u * w, y - fl + h / 2, oz + v * d, .55, h, .55, RF, bw=.05); rebar((ox + u * w, y - fl + h, oz + v * d), Y, r_, 2, 1.2)
        for k in range(5): a = r_.integers(n); u = r_.random(); led.append((Q[a][0] + (Q[(a + 1) % n][0] - Q[a][0]) * u, y0 + floors * fl * r_.uniform(.5, 1.), Q[a][1] + (Q[(a + 1) % n][1] - Q[a][1]) * u))
    if spire:
        w, d, y0, y1, ox, oz, br = tiers[-1]; y = y1 - br * .6; lean = Vector((r_.uniform(-6, 6), 15 + 5 * r_.random(), r_.uniform(-5, 5))); p = Vector((ox, y, oz))
        for s in ((-.7, -.7), (.7, -.7), (.7, .7), (-.7, .7)): tube(p + Vector((s[0], 0, s[1])), p + lean + Vector((s[0] * .3, 0, s[1] * .3)), .13, RU, 6)
        for k in range(9): t = k / 9; e = 1 - .7 * t; o = p + lean * t; o2 = p + lean * (t + 1 / 9); c = [(-.7, -.7), (.7, -.7), (.7, .7), (-.7, .7)]; [tube(o + Vector((c[q][0] * e, 0, c[q][1] * e)), o2 + Vector((c[(q + 1) % 4][0] * (e - .08), 0, c[(q + 1) % 4][1] * (e - .08))), .06, RU, 5, caps=(0, 0)) for q in range(4)]
        q = p + lean; pipe([q, q + lean * .25, q + lean * .38 + Vector((2.2, -.6, 1.4))], [.16, .12, .08], RU, 7)
    streamers(led, r_); R = max(tiers[0][0], tiers[0][1]); mound(R * .92, seed); emit(name, 50, drowned)

@obj
def Ruin_A(): frame_tower('Ruin_A', [(22, 22, 0, 40, 0, 0, 0), (14, 14, 40, 62, 2.2, -1.8, 13)], 1)
@obj
def Ruin_B(): frame_tower('Ruin_B', [(16, 30, 0, 28, 0, 0, 0), (11, 20, 28, 47, -1.2, 2.5, 11)], 2)
@obj
def Ruin_C(): frame_tower('Ruin_C', [(18, 18, 0, 73, 0, 0, 12)], 7, 4.2, 3.5, lambda w: [(w / 2 * cos(tau * i / 8 + pi / 8), w / 2 * sin(tau * i / 8 + pi / 8)) for i in range(8)], .22)
@obj
def Ruin_D(): frame_tower('Ruin_D', [(30, 30, 0, 60, 0, 0, 0), (22, 22, 60, 95, 0, 0, 0), (14, 14, 95, 117, 0, 0, 12)], 9, 5., 5.)
@obj
def Ruin_E(): frame_tower('Ruin_E', [(16, 16, 0, 70, 0, 0, 14)], 5, 4., 4., None, .36, False)

def wreck(x, y, z, ry, m=RU):
    """A drowned saloon car: lofted body, dark glasshouse, flat wheels."""
    mk = mark(); st = [(-2.2, .72, .5, .62), (-2.05, .84, .34, .8), (-1.2, .9, .3, .92), (0, .92, .28, .94), (1.2, .9, .3, .96), (1.95, .84, .36, .9), (2.15, .74, .5, .78)]
    grid([[(a * w * 2, (lo + hi) / 2 + b * (hi - lo), zz) for a, b in rrect(1, 1, .2, 3)] for zz, w, lo, hi in st], m, True, bw=0.)
    grid([[(a * w * 2, h, zc + b * l * 2) for a, b in rrect(1, 1, .16, 3)] for h, w, l, zc in ((.9, .82, 1.25, .1), (1.38, .62, .72, .15), (1.44, .56, .62, .15))], PD, True, (0, 0)); box(0, 1.45, .15, 1.16, .05, 1.3, m)
    for sx in (-1, 1):
        for zz in (-1.35, 1.35): disc((sx * .82, .3, zz), .33, MD, 14, 'X', .22)
        for zz in (-.75, .95): beam((sx * .8, .88, zz + (.45 if zz > 0 else -.45)), (sx * .6, 1.42, zz), .07, .07, m, bw=0.)
    xform(mk, TR(x, y, z) @ RY(ry) @ RZ(.06))
@obj
def RuinHighway():
    # 80 m of the old coast overpass: cellular deck on hammerhead piers, both ends snapped, parapets gapped, wrecks and a felled lamp left on it.
    r_ = np.random.default_rng(6); bev(.05); xs = np.linspace(-12, 12, 13)
    jag = lambda x, s: s * (40 - 2.4 * abs(nz((x * .35, s * 4, 1), 1.)) - 1.2 * abs(nz((x, s * 9, 2), 1.3)))
    P = [(x, jag(x, -1)) for x in xs] + [(x, jag(x, 1)) for x in xs[::-1]]
    grid([[(x, 9.3, z * .985) for x, z in P], [(x, 9.8, z) for x, z in P]], RF, True, bw=.04)
    for x in (-9.6, -4.8, 0, 4.8, 9.6): slab([(x - .3, 8.2), (x - .5, 8.45), (x - .2, 8.7), (x - .2, 9.32), (x + .2, 9.32), (x + .2, 8.7), (x + .5, 8.45), (x + .3, 8.2)], jag(x, 1) - 1.5, jag(x, -1) + 1.5, RF, (1, 1)); [rebar((x, 8.6, s * 38.4), (0, 0, s), r_, 3, 1.8) for s in (-1, 1)]
    for z in np.linspace(-36, 36, 7): box(0, 8.95, z, 19, .7, .3, RF, bw=0.)
    for sx in (-1, 1):
        z = -39.
        while z < 38:
            l = min(r_.uniform(5, 11), 38.5 - z)
            if r_.random() < .8: slab([(sx * 11.25, 9.8), (sx * 11.4, 10.1), (sx * 11.55, 10.9), (sx * 11.85, 10.9), (sx * 11.95, 9.8)], z, z + l - .12, RF, (1, 1))
            elif l > 2: rebar((sx * 11.6, 9.9, z + l / 2), Y, r_, 6, 1.1)
            z += l
    slab([(-.32, 9.8), (-.12, 10.2), (-.1, 10.8), (.1, 10.8), (.12, 10.2), (.32, 9.8)], 26, -39, RF, (1, 1)); rebar((0, 10.3, 26), Z, r_, 4, 1.4)
    for z in (-24, 24): grid([[(a * w, y, z + b * d) for a, b in rrect(1, 1, .16, 4)] for y, w, d in ((-2, 5.2, 3.2), (4.2, 5., 3.), (6.4, 9.5, 2.9), (7.2, 18.5, 2.8), (8.25, 20.5, 2.8))], RF)
    for i in range(26): z = -36 + i * 3; box(6., 9.812, z, .16, .012, 1.6, CP, bw=0.)
    wreck(3, 9.8, 8, .3); wreck(-4.4, 9.8, -12, 2.7); wreck(7.8, 9.8, -27, .1); pipe([(-10.6, 9.8, 12), (-9.6, 10.6, 13), (-3.6, 10.1, 19), (-2.6, 10.15, 20.2)], [.11, .1, .07, .06], RU, 8)
    mk = mark(); [blob((r_.uniform(-11, 11), 9.75, r_.uniform(30, 38) * r_.choice((-1, 1))), r_.uniform(.8, 1.8), RR, 8, 5, .35) for _ in range(12)]; organic(mk, RR, .3, 700, ((.6, .3),), 1)
    for z, a in ((-31, .05), (-6, -.12), (20, .2)): lamppost(0, 9.8, z, a, r_)
    wreck(-7.2, 9.8, 22, .5); wreck(5.2, 9.8, -4, 3.3)
    streamers([(sx * 11.9, 9.6, z) for sx in (-1, 1) for z in (-30, -17, -4, 9, 18, 33)], r_, (3, 7)); emit('RuinHighway', 50, drowned)

def lamppost(x, y, z, lean, r_):
    """A twin-armed street lamp, heads dead, weed on the arms."""
    mk = mark(); lathe([(.26, 0), (.24, .9), (.13, 1.), (.09, 7.6)], RU, 12, bw=0.)
    for s in (-1, 1): pipe([(0, 7.4, 0), (s * .3, 8.1, 0), (s * 1.1, 8.45, 0), (s * 1.9, 8.4, 0)], [.08, .07, .06, .05], RU, 8); grid([[(s * u, 8.38 + b * h, a * w) for a, b in rrect(1, 1, .3, 3)] for u, w, h in ((1.7, .16, .1), (1.95, .4, .2), (2.6, .36, .16), (2.75, .12, .08))], RU, bw=0.)
    xform(mk, TR(x, y, z) @ RY(r_.uniform(-.3, .3)) @ RX(lean))
def growth(P, r_, k=1.):
    """Encrusting lumps and small tube sponges on ledges; k scales them."""
    mk = mark()
    for p in P: q = r_.uniform(.18, .5) * k; blob(p, q, BC, 8, 5, r_.uniform(.45, .8)); blob(Vector(p) + Vector(r_.normal(0, .35, 3)) * k, q * .7, BC, 7, 4, .6)
    organic(mk, BC, .13 * k, 60 * len(P), ((2.2, .09 * k),), 1, int(r_.integers(99)))
    for p in P:
        for _ in range(r_.integers(1, 6)):
            c = Vector(p) + Vector(r_.normal(0, .3, 3)) * k; h = r_.uniform(.22, .6) * k; l = Vector(r_.normal(0, .25, 3)) * h; w = r_.uniform(.07, .12) * k
            grid([[c + l * f + Y * h * f + Vector((cos(a), 0, sin(a))) * w * q for a in (tau * i / 9 for i in range(9))] for f, q in ((-.2, .9), (.4, .8), (.85, 1.15), (1., 1.1), (.97, .75), (.6, .5))], BC, True, (0, 0), bw=0.)
def drift(P, r_, tris=260):
    """Soft silt banked on floors and against walls: (x, y, z, radius)."""
    mk = mark(); [blob((x, y, z), q, SI, 14, 6, .22) for x, y, z, q in P]; organic(mk, SI, .3, tris, ((.35, .22),), 3, int(r_.integers(99)))
def near_ruin(p, n, m):
    if m == BC: return (min(1., .55 + .45 * max(0., n.y)), .1 + .22 * max(0., nz(p, .6)), min(1., max(0., .5 + .5 * nz(p, .9))))
    if m == SI: k = .86 + .14 * nz(p, .7); return (k, k * .97, k * .86)
    return drowned(p, n, m)
def stairs(x, y, z, w, rise, run, m=RF):
    """One flight climbing along +x."""
    n = 11; T = []; [T.extend([(x + run * i / n, y + rise * i / n), (x + run * i / n, y + rise * (i + 1) / n)]) for i in range(n)]
    T.append((x + run, y + rise)); mk = mark(); q = [(x + run, y + rise - .32), (x + .3, y - .12)]
    for a, b in zip(T, T[1:]): face([(a[0], a[1], z), (b[0], b[1], z), (b[0], b[1], z + w), (a[0], a[1], z + w)][::-1], m)
    under = [T[-1], q[0], q[1], T[0]]
    for a, b in zip(under, under[1:]): face([(a[0], a[1], z), (b[0], b[1], z), (b[0], b[1], z + w), (a[0], a[1], z + w)][::-1], m)
    for zz, f in ((z, 1), (z + w, -1)):
        for i in range(n): a, b = T[2 * i], T[2 * i + 1]; c = T[2 * i + 2]; lo = lambda X: q[1][1] + (q[0][1] - q[1][1]) * (X - q[1][0]) / (q[0][0] - q[1][0]); face([(a[0], min(a[1], lo(a[0])), zz), (b[0], b[1], zz), (c[0], c[1], zz), (c[0], lo(c[0]), zz)][::f], m)

@obj
def Ruin_F():
    # The corner of a five-storey block whose front fell away: open floors, partitions, a stair, silt lying where it settled. Open side +z.
    r_ = np.random.default_rng(31); W, D, fl, n = 21.6, 11., 3.5, 5; hw, hd = W / 2, D / 2; bev(.05); led = []
    top = lambda u, ph=0.: fl * n + 1. - 6.5 * max(0., .1 + nz((u * 2.6, ph, 1), 1.) * 1.3) - 5.5 * ss_(.55, 1., u)
    facade((-hw, -hd), (hw, -hd), (0, 0), -fl, lambda u: top(u), fl, 3.6, r_, .26, .4, 1.)
    facade((-hw, -hd), (-hw, hd - 1.6), (0, 0), -fl, lambda u: fl * n + .6 - 9 * u * u, fl, 3.2, r_, .3, .4, 2.)
    facade((hw, -hd), (hw, hd - 4.), (0, 0), -fl, lambda u: fl * (n - 1.9) - 7 * u * u, fl, 3.2, r_, .3, .4, 3.)
    def reach(k, x): return hd - .35 * k - (1.2 + .55 * k) * max(0., .35 + nz((x * .16, k * 1.7, 5), 1.) * 1.5) - .35 * abs(nz((x * 1.3, k, 2), 1.)) - (k / n) ** 2 * 5.2 * ss_(2., hw, x)
    for k in range(0, n + 1):
        y = k * fl; e = hw if k < n - 1 else (5.4 if k == n - 1 else -1.5); xs = np.linspace(e - .1, -hw + .1, 26)
        P = [(-hw + .1, -hd + .1), (e - .1, -hd + .1)] + [(x, max(-hd + 1.2, reach(k, x))) for x in xs]
        grid([[(x, y - .34, z - (.12 if i > 1 else 0)) for i, (x, z) in enumerate(P)], [(x, y, z) for x, z in P]], RF, True, bw=.03)
        for x, z in P[3::2]:
            if r_.random() < .75: rebar((x, y - .17, z - .1), (r_.normal(0, .2), -.1, 1), r_, 2, 1.1, .03)
            if r_.random() < .3: led.append((x, y - .1, z - .15))
        for x in np.arange(-hw + 3.6, e - 1, 3.6):     # columns stand where the slab above still does
            for z in (-.6, 3.7):
                if k < n and x < (5 if k == n - 2 else -2 if k == n - 1 else 99) and min(reach(k, x), reach(k + 1, x)) > z + .4: box(x, y + (fl - .34) / 2, z, .42, fl - .34, .42, RF, bw=.04)
        for z in (-.6, 3.7):
            if k and reach(k, 0) > z + .3: box((e - hw) / 2, y - .55, z, e + hw - .4, .45, .3, RF, bw=.03)
        if k == n: break
        for x in r_.choice(np.arange(-hw + 3.6, e - 2, 3.6), 2 if k < n - 1 else 1, replace=False):      # partitions, plaster still tinted
            TINT[0] = ((1., .96, .82), (.8, .95, .93), (1., .82, .72), (.86, .92, .8))[int(r_.integers(4))]; z1 = min(reach(k, x), reach(k + 1, x) if k < n - 1 else 9) - r_.uniform(.3, 1.4); h = fl - .34; dz = -hd + r_.uniform(1.4, 2.4)
            box(x, y + h / 2, (-hd + dz) / 2 + .1, .14, h, dz + hd - .2, RF, bw=0.); box(x, y + 2.1 + (h - 2.1) / 2, dz + .45, .14, h - 2.1, .9, RF, bw=0.)
            z0 = dz + .9; zs = np.linspace(z0, max(z0 + .6, z1), 6); hs = [h] * 3 + [h * r_.uniform(.6, 1), h * r_.uniform(.35, .8), h * r_.uniform(.1, .5)]
            grid([[(x - .07, y, z), (x - .07, y + q, z), (x + .07, y + q, z), (x + .07, y, z)] for z, q in zip(zs, hs)], RF, True, bw=0.); TINT[0] = None
        for _ in range(4):      # what was left in the rooms
            x = r_.uniform(-hw + 1.5, e - 1.5); z = r_.uniform(-hd + 1, max(-hd + 1.2, reach(k, x) - 1.5)); q = r_.integers(3); a = r_.random() * 3
            if q == 0: box(x, y + .38, z, 1.5, .07, .8, RU, a, 0.); [box(x + sx * .6 * cos(a) + sz * .3 * sin(a), y + .18, z - sx * .6 * sin(a) + sz * .3 * cos(a), .06, .36, .06, RU, a, 0.) for sx in (-1, 1) for sz in (-1, 1)]
            elif q == 1: box(x, y + .9, z, .9, 1.8, .5, RU, a, .03)
            else: box(x, y + .25, z, r_.uniform(.6, 1.6), .5, r_.uniform(.5, 1.1), RF, a, .04)
    stairs(-hw + .8, 0, -hd + .5, 1.5, fl, 4.6); stairs(-hw + .8, 2 * fl, -hd + .5, 1.5, fl, 4.6); stairs(3.2, fl, 1.2, 1.4, fl, 4.4)
    mk = mark(); torn(0, 0, 7., 4.6, 0, r_, .32, .3, RF, 9); xform(mk, TR(4.5, 2 * fl - 2.6, hd - 1.2) @ RZ(.12) @ RX(1.05))      # a floor hanging by its bars
    mk = mark(); torn(0, 0, 6., 5., 0, r_, .32, .3, RF, 6); xform(mk, TR(-5.5, .7, hd + 1.6) @ RZ(-.15) @ RX(.42))
    for x, z in ((-hw + 2.2, 2.), (1.5, 3.2)): pipe([(x, fl * 3 - .5, z - 3), (x, fl * 3 - .6, z), (x + .2, fl * 3 - 1.4, z + 1.1)], .07, RU, 6)
    drift([(r_.uniform(-hw + 2, hw - 3), k * fl - .1, r_.uniform(-hd + 1.5, 1.), r_.uniform(1.3, 2.6)) for k in (0, 0, 1, 1, 2, 2, 3, 3, 4)], r_, 1000)
    drift([(x, -.7, hd + 1.5 + r_.uniform(-1, 1), r_.uniform(3.5, 5.5)) for x in (-9, -4, 1.5, 7, 11)] + [(-hw - 2, -.8, 0, 4.5), (hw + 1.5, -.8, -1, 4.8)], r_, 900)
    for _ in range(16): x = r_.uniform(-hw, hw); box(x, r_.uniform(-.1, .5), hd + r_.uniform(-.5, 4), r_.uniform(.5, 2.2), r_.uniform(.3, .8), r_.uniform(.5, 1.6), RF, r_.random() * 3, .05)
    growth([led[i] for i in r_.choice(len(led), min(20, len(led)), replace=False)] + [(-hw - .1, fl * k + .2, r_.uniform(-3, 3)) for k in (1, 2, 3, 4)], r_)
    streamers([led[i] for i in r_.choice(len(led), min(13, len(led)), replace=False)], r_, (2, 6.5), .55); emit('Ruin_F', 48, near_ruin, 3.2)
def ss_(a, b, x): t = min(1., max(0., (x - a) / (b - a))); return t * t * (3 - 2 * t)

@obj
def Ruin_G():
    # A pancaked block: floors fanned down off the lift core that kept standing, columns snapped between them. Open side +z.
    r_ = np.random.default_rng(44); bev(.05); fl = 3.4; led = []
    for k in range(5):
        y = k * fl - 1.
        for x, z, w, d in ((-9.6, -1., .35, 5.2), (-6.2, -1., .35, 5.2), (-7.9, -3.45, 3.1, .35)):
            if k == 4 and w > 1: continue
            box(x, y + fl / 2, z, w, fl - (1.1 if k == 4 else 0), d, RF, bw=.04)
        box(-9.1, y + 1.2, 1.42, .75, 2.4, .35, RF, bw=.03); box(-6.7, y + 1.2, 1.42, .75, 2.4, .35, RF, bw=.03); box(-7.9, y + 2.9, 1.42, 3.1, 1., .35, RF, bw=.03); box(-7.9, y, -1, 3.2, .2, 4.8, RF, bw=0.)
        if k: rebar((-6., y, 1.4), (1, .1, .2), r_, 4, 1.8)
    stairs(-9.3, 2 * fl - .9, -1.4, 1.3, fl, 2.9)
    for x in (-8.6, -7.2): pipe([(x, 14.6, -.5), (x + .1, 8, -.4), (x - .1, 1, -.6)], .04, RU, 5)
    for k in range(5):
        w = 15 - k * .7; mk = mark(); torn(w / 2, 0, w, 10.5 - k * .5, 0, r_, .36, .3, RF, 14)
        for x in np.arange(2.5, w - 1, 3.6):
            for z in (-3, 2.6):
                h = r_.uniform(.35, .95) if k else .4; box(x + r_.uniform(-.4, .4), .5 * h, z, .45, h, .45, RF, r_.uniform(-.4, .4), .04)
        for z in (-3, 2.6): box(w / 2, -.55, z, w * .8, .4, .3, RF, bw=.03)
        a = -(.1 + .085 * k); M = TR(-6. + .2 * k, .9 + k * 2.15, -.6 + .3 * k) @ RZ(a) @ RX(.05 * r_.normal()); xform(mk, M)
        for _ in range(7): led.append(tuple(M @ Vector((r_.uniform(1, w * .9), -.05, 4.2 - .25 * k))))
    for _ in range(26): a = r_.uniform(-.4, 3.5); q = r_.uniform(5, 9.5); box(1 + q * cos(a), r_.uniform(-.2, .6), q * sin(a) * .75, r_.uniform(.5, 2.4), r_.uniform(.35, 1.), r_.uniform(.5, 1.8), RF, r_.random() * 3, .05)
    drift([(x, y, z, q) for x, y, z, q in ((1, -.8, 5.4, 5), (7.5, -.8, 4, 5), (10.5, -.8, -1, 5), (-6, -.8, 4, 4.2), (-10.5, -.8, -1, 4), (3, 1.4, 1, 2.6), (6.5, 1., 1.6, 2.4), (-7.9, -.6, 1, 2))], r_, 1300)
    growth([led[i] for i in r_.choice(len(led), 20, replace=False)] + [(-6., 6., 1.5), (-9.6, 9., 1.6), (-6.2, 13, -1)], r_)
    streamers([led[i] for i in r_.choice(len(led), 8, replace=False)] + [(-6.1, 12, 1.4), (-9.7, 14, 1)], r_, (2, 6), .55); emit('Ruin_G', 48, near_ruin, 3.2)

def bus(r_):
    """A single-deck city bus lying on its axles: shell with empty window bays, seats inside, a door hanging open."""
    L, W = 10.8, 2.5; TINT[0] = (.78, .92, .86); mk = mark(); bev(.05)
    grid([[(x, .42 + (b + .5) * 1.25, a * W * w) for a, b in rrect(1, 1, .09, 3)] for x, w in ((-L / 2, .9), (-L / 2 + .15, .98), (-L / 2 + .5, 1), (L / 2 - .5, 1), (L / 2 - .15, .98), (L / 2, .9))], RU, bw=0.)
    grid([[(x, 2.72 + (b + .5) * .34, a * W * w) for a, b in rrect(1, 1, .3, 4)] for x, w in ((-L / 2 + .05, .9), (-L / 2 + .3, .99), (L / 2 - .3, .99), (L / 2 - .05, .9))], RU, bw=0.)
    for s in (-1, 1):
        for i in range(8): x = -L / 2 + .12 + i * (L - .24) / 7; box(x, 2.2, s * (W / 2 - .06), .13, 1.15, .1, RU, bw=.02)
        for i in range(7):
            if r_.random() < .35: x = -L / 2 + .12 + (i + .5) * (L - .24) / 7; box(x, 2.2, s * (W / 2 - .07), 1.35, 1.05, .03, PD, bw=0.)
        for x in (-3.4, 3.1): disc((x, .45, s * (W / 2 - .12)), .48, MD, 18, 'Z', .3); disc((x, .45, s * (W / 2 + .02)), .22, RU, 12, 'Z', .1)
    for z in (-.9, 0, .9): box(L / 2 - .08, 2.2, z * 1.25, .08, 1.15, .08, RU, bw=0.)
    for i in range(6):
        for z in (-.7, .7): box(-3.8 + i * 1.35, 1.95, z, .1, .75, .85, RU, bw=.02)
    TINT[0] = None; return mk

@obj
def Ruin_H():
    # A stretch of the old high street, 30 m along x: buckled paving, a bus, cars, lamps, signals and a shop front, half drowned in silt.
    r_ = np.random.default_rng(52); bev(.05)
    for i in range(4): mk = mark(); torn(0, 0, 8.6, 8.4, 0, r_, .4, .16, RF, 4); xform(mk, TR(-11.6 + i * 7.8, .55 + r_.uniform(-.3, .3), -.5) @ RZ(r_.uniform(-.07, .07)) @ RX(r_.uniform(-.06, .06)))
    for i in range(14): box(-14 + i * 2.1, .85 + r_.uniform(-.15, .12), -5.2, 2., .3, .4, RF, r_.uniform(-.06, .06), .05)
    mk = bus(r_); xform(mk, TR(-5.2, .55, .6) @ RY(.12) @ RX(-.1) @ RZ(.05)); wreck(5.6, .7, 1.6, 1.35); wreck(11.2, .6, -1.4, 1.9)
    for x, a in ((-13.6, .1), (1.6, -.24), (13.4, .06)): lamppost(x, .4, -4.4, a, r_)
    mk = mark(); lathe([(.16, 0), (.14, .3), (.09, .4), (.08, 5.6)], RU, 10); pipe([(0, 5.4, 0), (0, 5.7, .4), (0, 5.8, 3.4)], .07, RU, 8)      # signal mast
    for z in (0, 3.2): box(.12, 4.6 if z == 0 else 5.2, z, .34, 1.05, .36, MD, bw=.05); [disc((.33, (4.6 if z == 0 else 5.2) + q, z), .11, PD, 12, 'X', .06) for q in (-.32, 0, .32)]
    xform(mk, TR(8.6, .5, -4.2) @ RZ(.09) @ RY(-.4))
    facade((-15, -7.2), (15, -7.2), (0, -12), -3., lambda u: 5.6 + 5.5 * nz((u * 3, 1, 4), 1.) + 2.2 * ss_(.5, 0, u), 3.8, 4.3, r_, .2, .6, 6.); led = []
    for k, x0, x1 in ((0, -15, 15), (1, -15, 4)):
        P = [(x, -7.1 - q) for x, q in zip(np.linspace(x0, x1, 14), r_.uniform(2.6, 5., 14))]; y = 4.6 + 3.8 * k - 3.8
        grid([[(x, y - .3, z) for x, z in [(x1, -7.3), (x0, -7.3)] + P], [(x, y, z) for x, z in [(x1, -7.3), (x0, -7.3)] + P]], RF, True, bw=0.); led += [(x, y + .1, -7.0) for x in np.linspace(x0, x1, 9)]
    for x in (-10.7, -2.1, 6.5): box(x, 4.35, -6.6, 3.6, .1, 1.5, RU, bw=.02)     # shop canopies
    drift([(x, -.6 + .25 * q, z, 3.6 + q) for x, z, q in ((-13, 2.6, 1.), (-7, 3.4, .8), (-1, 3.8, 1.2), (5, 4.2, 1.), (11, 3, 1.4), (15, -2, .8), (-16, -3, 1.), (0, -4.5, .3), (8.5, -4.8, .6), (-8.5, -5, .5))], r_, 1700)
    drift([(-6.6, 1.55, .5, 1.5), (-2.5, 1.5, .8, 1.3), (5.6, 1.5, 1.6, .9)], r_, 260)
    growth([led[i] for i in r_.choice(len(led), 12, replace=False)] + [(-9.6, 3.6, .2), (-7, 3.7, -.3), (-3., 3.8, .6), (-.4, 2, 1.2), (5.4, 2.2, 1.7), (11.4, 2., -1.2), (-13.6, 5, -4.4), (13.4, 3, -4.4)], r_)
    streamers([led[i] for i in r_.choice(len(led), 7, replace=False)] + [(-13.4, 8.6, -4.), (1.2, 8.3, -5.5), (-7, 3.5, 1.9), (8.6, 6, -3)], r_, (1.5, 5), .5); emit('Ruin_H', 48, near_ruin, 2.6)

@obj
def SiteLamp():
    # A survey floodlight on a squat tripod standing in the silt; the lit glass faces +z.
    bev(.03); lathe([(.55, -.4), (.5, .1), (.3, .18), (.16, .22), (.14, 1.7)], MD, 18)
    for k in range(3): a = tau * k / 3 + .5; pipe([(0, 1.1, 0), (cos(a) * .9, .2, sin(a) * .9), (cos(a) * 1.05, -.4, sin(a) * 1.05)], .05, FR, 8)
    mk = mark(); lathe([(.3, -.3), (.42, -.26), (.44, .16), (.5, .22), (.5, .3), (.42, .3), (.4, .24)], MD, 28); lathe([(.4, .235), (.0, .25)], EF, 28, caps=(0, 0)); [box(cos(a) * .47, -.05, sin(a) * .47, .03, .34, .1, FR, -a, 0.) for a in (tau * i / 16 for i in range(16))]
    xform(mk, TR(0, 2., 0) @ RX(pi / 2 - .3)); beam((-.5, 1.7, 0), (.5, 1.7, 0), .1, .08, FR); [beam((s * .52, 1.7, 0), (s * .52, 2.05, 0), .06, .12, FR) for s in (-1, 1)]; emit('SiteLamp')

# ---------------------------------------------------------------- Halcyon
@obj
def RingPylon():
    # Origin at -12 m (under water); 30 m tall, scaled to the deck. A white flared pier on a fendered pile cap, cyan seams.
    bev(.12); st = [(9., 2.9, 5.6, .45), (13, 2.8, 5.4, .45), (19., 2.7, 5.0, .45), (23, 3.2, 4.7, .42), (25.6, 5.6, 4.4, .36), (27.6, 11., 4.2, .28), (28.9, 18.2, 4.1, .2), (29.5, 21.4, 4.0, .16), (30.2, 21.8, 4.0, .14)]
    st = cr(st, 3); grid([[(a * w, y, b * d) for a, b in rrect(1, 1, min(.49, r), 6)] for y, w, d, r in st], MW)
    lathe([(5.2, -2), (5.2, 11.2), (4.9, 11.7), (3.2, 12.)], CP, 44, caps=(1, 1)); collar(12.05, 4.6, 4.9, .3, FR, 44)
    for k in range(10): a = tau * k / 10; grid([[(5.35 * cos(a) + p * cos(a) - q * sin(a), y, 5.35 * sin(a) + p * sin(a) + q * cos(a)) for p, q in rrect(.45, .7, .15, 3)] for y in (7.5, 11.3)], MD)
    for s in (-1, 1): box(s * 1.36, 17., 0, .14, 9.4, .22, EC); box(s * 1.36, 17, 0, .1, 9.9, .5, MD); box(s * 8.6, 30.0, 0, 1.6, .5, 2.6, MD)
    ladder(0, 2.75, 12, 18, .6); emit('RingPylon', shade=tide(10.5, 13.5))

@obj
def RingRail():
    # 12 m of the Halcyon ring road: aerofoil box deck with ribs beneath, sculpted kerbs, posted wind glass, lit handrail.
    bev(.05); slab([(-13.5, -.35), (-12.9, -.1), (12.9, -.1), (13.5, -.35), (13.42, -.6), (9.6, -1.75), (8.2, -2.1), (-8.2, -2.1), (-9.6, -1.75), (-13.42, -.6)], 6, -6, MW, (1, 1))
    for z in (-3, 3): grid([[(x, y + o, z + dz) for dz, o in ((-.16, .1), (.16, .1), (.16, -.0), (-.16, -.0))] for x, y in ((-13.3, -.66), (-9.6, -1.85), (-8.2, -2.1), (8.2, -2.1), (9.6, -1.85), (13.3, -.66))], MW, True, bw=0.)
    for x in (-3.2, 3.2): pipe([(x, -2.06, 6), (x, -2.06, -6)], .05, MD, 8, caps=(0, 0))
    for sx in (-1, 1):
        mk = mark(); slab([(12.42, -.1), (12.46, .16), (12.56, .56), (12.66, .68), (12.98, .7), (13.12, .58), (13.22, .1), (13.3, -.14)], 6, -6, MW, (1, 1)); slab([(12.476, .44), (12.515, .56), (12.485, .565), (12.446, .44)], 6, -6, EC)
        for z in (-4.5, 1.5): box(12.44, .02, z, .1, .1, .9, MD, bw=0.)
        for z in (-4.5, -1.5, 1.5, 4.5):
            grid([[(12.84 + a * k + (.1 * t), .68 + .74 * t, z + b * k) for a, b in rrect(.11, .06, .02, 2)] for t, k in ((0, 1.2), (.5, .95), (1, .75))], FR); box(12.84, .7, z, .24, .025, .2, FR, bw=0.); [bolt((12.84 + dx, .712, z + dz), Y, .018, .02) for dx in (-.09, .09) for dz in (-.07, .07)]
        for z in (-6, -3, 0, 3): grid([[(12.84 + o + .1 * t, .72 + .7 * t, z + q) for o, q in ((-.012, .1), (.012, .1), (.012, 2.9), (-.012, 2.9))] for t in (0, 1)], GB)
        pipe([(12.95, 1.45, 6), (12.95, 1.45, -6)], .048, FR, 12, caps=(0, 0)); slab([(12.895, 1.43), (12.915, 1.405), (12.93, 1.415), (12.905, 1.44)], 6, -6, EC)
        if sx < 0: xform(mk, Matrix.Diagonal((-1, 1, 1, 1)))
    emit('RingRail')

def bough(x, y, z, r, r_, drop=0., cx=0., cz=0.):
    """Planting spilling over an edge: sprays fanning outward and up, trailing ones hung `drop` below."""
    o = Vector((x - cx, 0, z - cz)).normalized(); p = Vector((x, y, z)); CEN[0] = p - o * r - Y * r
    for k in range(4): spray_card(p + Vector(r_.normal(0, r * .35, 3)) * .7, o * r_.uniform(.1, .9) + Vector(r_.normal(0, .55, 3)) + Y * r_.uniform(.2, 1.1), r * r_.uniform(1.5, 2.2), r * r_.uniform(1.5, 2.1), r_)
    if drop:
        t = Vector((-o.z, 0, o.x))
        for k in (-1, 0, 1): spray_card(p + o * r * .5 + t * r * .7 * k, -Y + o * .12 + t * r_.normal(0, .15), drop * r_.uniform(.6, 1.1), r * 1.3, r_)
    CEN[0] = None

def pane(a, b, y0, y1, n, m, v0=0., k=1.):
    """An upright quad from a to b facing n, its UV starting afresh at the left edge (so window grids fit each bay)."""
    P = [(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])]; w = hypot(b[0] - a[0], b[1] - a[1]) / TS[m] * k; h = (y1 - y0) / TS[m]; uv = [(0, v0), (w, v0), (w, v0 + h), (0, v0 + h)]
    if (Vector(P[1]) - Vector(P[0])).cross(Vector(P[3]) - Vector(P[0])).dot(Vector((n[0], 0, n[1]))) < 0: P.reverse(); uv.reverse()
    face(P, m, uv, None, newpid())

BLIND = [(.95, .92, .84), (.72, .7, .66), (.9, .86, .76)]; AWN = [(.92, .86, .72), (.75, .3, .16), (.16, .42, .44), (.9, .62, .24)]
def storey(R, y, h, n, D, r_, up=None, awn=.16, lite=False):
    """One floor of a terraced seafront block, n bays round the outline R(a): a rounded slab edge, party walls with a cut-away
    front, glazing D metres back with its own tint, blinds and awnings, and glass or solid balustrades bay by bay.
    `up` is the outline of the floor above; the terrace between the two is paved and planted."""
    A_ = [tau * i / n for i in range(n)]; at = lambda a, d: ((R(a) + d) * cos(a), (R(a) + d) * sin(a)); ring = lambda d, v: [(at(a, d)[0], v, at(a, d)[1]) for a in A_]; t = y + h
    TINT[0] = (.5, .5, .52); grid([ring(-D - .2, t - .42), ring(-.05, t - .42)], 'stucco', True, (0, 0), orient=False, flip=True); TINT[0] = None # soffit
    grid([ring(-.05, t - .42), ring(0, t - .4)] + ([ring(0, t)] if lite else [ring(0, t - .06), ring(-.1, t + .03), ring(-.35, t + .03)]), 'stucco', True, (0, 0))
    grid([ring(-.35, t), [(max(min(R(a) - D - .3, up(a) - D - .3 if up else R(a) - D - .3), 0.) * cos(a), t, max(min(R(a) - D - .3, up(a) - D - .3 if up else R(a) - D - .3), 0.) * sin(a)) for a in A_]], CP, True, (0, 0), orient=False, flip=True)
    style = r_.random(); awcol = AWN[int(r_.integers(4))]
    for i in range(n):
        a, b = A_[i], A_[i] + tau / n; c = (a + b) / 2; nrm = (cos(c), sin(c)); tn = Vector((-sin(a), 0, cos(a))) * .13; back = -D
        s0, s1 = at(a, back), at(b, back); mid = lambda f: (s0[0] + (s1[0] - s0[0]) * f, s0[1] + (s1[1] - s0[1]) * f); q = r_.random()
        g = .55 + .65 * r_.random(); TINT[0] = (g, g * (.96 + .08 * r_.random()), g)
        pane(s0, s1, y, t - .4, nrm, MM, .02); TINT[0] = None
        if q < .07: f = r_.choice((.3, .62)); pane([v + k * .06 for v, k in zip(mid(0), nrm)], [v + k * .06 for v, k in zip(mid(f), nrm)], y, t - .4, nrm, 'stucco')
        elif q < .36: # roller blinds, each let down by its own amount
            TINT[0] = BLIND[int(r_.integers(3))]; f0 = r_.choice((0., .5)); f1 = min(1., f0 + r_.choice((.5, 1.))); pane([v + k * .08 for v, k in zip(mid(f0), nrm)], [v + k * .08 for v, k in zip(mid(f1), nrm)], t - .42 - (h - .5) * r_.choice((.3, .55, .8, 1.)), t - .4, nrm, 'awning'); TINT[0] = None
        P = lambda d, v, o: Vector((at(a, d)[0], v, at(a, d)[1])) + tn * o
        prof = [(y + .02, -.45), (t - .42, -.2)] if lite else [(y + .02, -.4), (y + h * .5, -1.15), (t - .42, -.2)]
        TINT[0] = (.66, .67, .7)
        for o in (-1, 1): grid([[P(-D, v, o), P(e, v, o)] for v, e in prof], 'stucco', False, orient=False, flip=o > 0, bw=0.)
        TINT[0] = None; grid([[P(e, v, -1), P(e, v, 1)] for v, e in prof], 'stucco', False, orient=False, bw=0., flip=True)
        e0, e1 = at(a, -.16), at(b, -.16); solid = (r_.random() < .8) == (style < .3)
        if solid and lite: pane(e0, e1, t + .12, t + .98, nrm, 'stucco')
        elif solid: i0, i1 = at(a, -.3), at(b, -.3); pane(e0, e1, t + .12, t + .98, nrm, 'stucco'); pane(i0, i1, t, t + .98, (-nrm[0], -nrm[1]), 'stucco'); face([(e0[0], t + .98, e0[1]), (i0[0], t + .98, i0[1]), (i1[0], t + .98, i1[1]), (e1[0], t + .98, e1[1])], 'stucco', None, newpid())
        else: pane(e0, e1, t + .06, t + 1.02, nrm, GB); lite or beam((e0[0], t + 1.06, e0[1]), (e1[0], t + 1.06, e1[1]), .07, .06, FR, caps=(0, 0), bw=0.)
        if r_.random() < awn: # a drop-arm awning over the balcony, with a valance
            TINT[0] = awcol; o = [at(a, d) for d in (-1.2, .55)] + [at(b, d) for d in (-1.2, .55)]; k = .06; L = lambda u, v, f: (u[0] + (v[0] - u[0]) * f, u[1] + (v[1] - u[1]) * f)
            i0, i1 = L(o[0], o[2], k), L(o[0], o[2], 1 - k); u0, u1 = L(o[1], o[3], k), L(o[1], o[3], 1 - k); yt, yb = t - .5, t - 1.45
            grid([[(i0[0], yt, i0[1]), (i1[0], yt, i1[1])], [(u0[0], yb, u0[1]), (u1[0], yb, u1[1])], [(u0[0], yb - .3, u0[1]), (u1[0], yb - .3, u1[1])]], 'awning', False, orient=False, flip=True); TINT[0] = None
        if up:
            gap = R(c) - up(c)
            if gap > 1.6 and r_.random() < min(.8, gap * .2): # planter behind the balustrade, spilling where the rail is glass
                x0, x1 = at(a + .1 * (b - a), -1.1), at(b - .1 * (b - a), -1.1); X0, X1 = at(a + .1 * (b - a), -1.9), at(b - .1 * (b - a), -1.9); hh = .5 + .8 * r_.random()
                for m, y0, y1 in ((CP, t, t + .55), (GW, t + .55, t + .55 + hh)): grid([[(q[0], v, q[1]) for q in (x0, x1, X1, X0)] for v in (y0, y1)], m, True, (0, int(m == GW)), bw=0.)
                f = r_.random(); bough(x0[0] + (x1[0] - x0[0]) * f, t + .5 + hh, x0[1] + (x1[1] - x0[1]) * f, .7 + .6 * r_.random(), r_, 1.2 + 1.6 * r_.random() if r_.random() < .4 else 0.)

@obj
def Arcology_T():
    # A stepped seafront block on its own quay: fourteen floors that cascade on the sunny side and stand steep behind,
    # two leaning lift spines, a glass winter garden and mast on top. Origin at sea level.
    r_ = np.random.default_rng(31); bev(0.); lathe([(48, -6), (48, 1.2), (47.8, 1.45), (47.2, 1.5), (47.1, 2.1), (44, 2.2), (30, 2.2)], CP, 72, caps=(0, 0)); collar(-.9, 47.9, 48.35, .5, MD, 72); collar(.35, 47.9, 48.35, .4, MD, 72)
    for k in range(24): a = tau * (k + .5) / 24; tube((48.25 * cos(a), -3, 48.25 * sin(a)), (48.25 * cos(a), 1.3, 48.25 * sin(a)), .34, MD, 8)
    H = 4.5; N = 14; jog = [r_.uniform(-.7, .7) for _ in range(N + 1)]
    def plan(k): return lambda a: 44 - k * 2.3 * (.84 + .29 * cos(a)) + (jog[k] if k else 0.) * (.5 + .5 * cos(3 * a + k * 2.1)) - 1.1 * max(0., cos(4 * a + .9)) ** 3
    for k in range(N): storey(plan(k), 2.2 + k * H, H, int(round(tau * plan(k)(1.) / 6.4)), 2.3, r_, plan(k + 1) if k < N - 1 else None)
    top = 2.2 + N * H; q = plan(N - 1); grid([[((q(a) * f) * cos(a), top + .02, (q(a) * f) * sin(a)) for a in (tau * i / 40 for i in range(40))] for f in (.95, .4, .02)], CP, True, (0, 0), orient=False, flip=True)
    for a0, w in ((pi, 7.4), (pi * .42, 6.2)): # lift and stair spines leaning back with the floors, slit windows up the face
        d = Vector((cos(a0), 0, sin(a0))); sd = Vector((-d.z, 0, d.x)); pr = [(plan(min(13, max(0, (y - 2.2) / H)).__int__())(a0) + 1.3, y) for y in np.arange(2.2, top + 7.6, H)]; pr[-1] = (pr[-2][0] - .6, top + 6.4)
        grid([[d * (rr - 3.2 + u * 6.4) + sd * v * w + Y * y for u, v in rrect(1, 1, .2, 4)] for rr, y in pr], MW, True, (0, 1)); [grid([[d * (rr + .04) + sd * o + Y * (y + e) for o in (-.35, .35)] for (rr, y), e in ((pr[i], .7), (pr[i + 1], -.7))], PD, False, orient=False, flip=True) for i in range(len(pr) - 1)]
    prof = [(8, top), (7.4, top + 9), (5.6, top + 18), (3, top + 23), (.1, top + 25)]; lathe([tuple(p) for p in cr(prof, 3)], GB, 40, caps=(0, 0)); bev(.05); F_ = lambda y: float(np.interp(y, [0, 9, 18, 23], [8, 7.4, 5.6, 3]))
    for y in (3.5, 8, 12.5, 17, 21): collar(top + y, F_(y) - .05, F_(y) + .14, .2, MW, 40)
    for k in range(12): a = tau * k / 12; pipe([((F_(t * 25) if t < .92 else 2.) * 1.01 * cos(a + .5 * t), top + 25 * t, (F_(t * 25) if t < .92 else 2.) * 1.01 * sin(a + .5 * t)) for t in np.linspace(0, .95, 7)], .17, MW, 6)
    pipe([(0, top, 0), (0, top + 26, 0), (0, top + 38, 0), (0, top + 46, 0)], [.45, .36, .2, .08], FR, 12); beacon((0, top + 46.4, 0), 1.2)
    for k in range(9): a = -1.3 + 2.6 * k / 8; tree(45.4 * cos(a), 2.1, 45.4 * sin(a), 5 + r_.random() * 2, k + 40, 26)
    for k in (3, 6, 9): [tree((plan(k)(a) - 1.9) * cos(a), 2.2 + k * H, (plan(k)(a) - 1.9) * sin(a), 3.4 + r_.random(), int(k * 7 + a * 9), 20) for a in (-.7, .1, .8)]
    emit('Arcology_T', shade=tide(-.6, 2.4))

@obj
def Arcology_Spire():
    # 230 m needle: mirrored glass between white ribs that lean into the taper, sky gardens on ring decks.
    bev(0.); lathe([(30, -6), (30, 1.4), (29.4, 2), (26, 4), (21, 4.2)], CP, 64, caps=(0, 0)); collar(-.4, 29.9, 30.4, .9, MD, 64)
    prof = [tuple(p) for p in cr([(22, 0), (16, 40), (13, 90), (10, 140), (5, 190), (.6, 230)], 4)]; R = lambda y: float(np.interp(y, [p[1] for p in prof], [p[0] for p in prof])); f0 = len(F); lathe(prof, MM, 48, caps=(0, 0))
    for q in range(f0, len(F)): i = (q - f0) % 48; FU[q] = [((i + (k in (1, 2))) / 8, (V[v].y + .3) / 8) for k, v in enumerate(F[q])] # panes stay upright on the taper
    for k in range(16):
        a0 = tau * k / 16; rows = []
        for y in np.linspace(0, 226, 15): a = a0 + y * .0022; r = R(y); w = .08 + .011 * r; d = .25 + .04 * r; rows.append([(q * cos(a) - s * sin(a), y, q * sin(a) + s * cos(a)) for q, s in ((r - .2, -w), (r + d, -w * .5), (r + d, w * .5), (r - .2, w))])
        grid(rows, MW, True, bw=0.)
    r_ = np.random.default_rng(17)
    for k in range(1, 9):
        y = k * 23.; r = R(y); lathe([(r - .3, y - 1.4), (r + 3.6, y - .3), (r + 5.8, y), (r + 6.1, y + .3), (r + 6.05, y + 1.1), (r + 5.8, y + 1.1), (r + 5.7, y + .6)], MW, 56, caps=(0, 0)); lathe([(r + 5.75, y + .8), (r + 3.4, y + .9), (r - .3, y + .7)], GW, 56, caps=(0, 0)); collar(y - .12, r + 5.3, r + 5.62, .12, EW, 56)
        for i in range(int(r * .9 + 4)): a = r_.random() * tau; bough((r + 5.5) * cos(a), y + 1., (r + 5.5) * sin(a), 1 + r_.random(), r_, r_.uniform(2, 5) if r_.random() < .5 else 0)
        if k < 7: [tree((r + 3.6) * cos(a), y + .8, (r + 3.6) * sin(a), 5 + r_.random() * 2.5, k * 9 + i, 22) for i, a in enumerate(r_.random() * 2 + tau * np.arange(5) / 5)]
    pipe([(0, 226, 0), (0, 236, 0)], [.5, .1], FR, 10); beacon((0, 236.3, 0), 1.5); emit('Arcology_Spire', shade=tide(-1., 1.6))

@obj
def SolarSail():
    # A crewless trimaran under two cambered photovoltaic wings with battens, boom, stays and spreaders.
    bev(.06); hull = lambda x0, L, b, h, zc: grid([[(x0 + s * b * w * (1 - .25 * t) * .5, y0 + h * t * (1 + .25 * max(0, -z) ** 3), zc + z * L / 2) for s, t in [(-1, 1), (-1.08, .7), (-.95, .4), (-.6, .14), (0, 0), (.6, .14), (.95, .4), (1.08, .7), (1, 1)]] for z, w, y0 in ((1, .55, -1.2), (.75, .8, -1.9), (.2, 1, -2.4), (-.35, .92, -2.3), (-.7, .6, -1.9), (-.9, .28, -1.2), (-1, .03, -.4))], MW, True)
    hull(0, 20, 5.4, 4.6, 0); [hull(s * 8, 13, 1.9, 3.2, 1.2) for s in (-1, 1)]
    for z in (-2.2, 3.6): grid([[(x, 1.5 + .55 * cos(x / 8 * 1.45) + b * .5, z + a * 1.2) for a, b in rrect(1, 1, .3, 3)] for x in np.linspace(-8, 8, 11)], MW)
    grid([[(a * w, y, b * d + .8) for a, b in rrect(1, 1, .3, 5)] for y, w, d in ((2.1, 3.4, 7.4), (3.0, 3.2, 7.), (3.5, 2.6, 6.))], MW); grid([[(a * w, y, b * d + .8) for a, b in rrect(1, 1, .3, 5)] for y, w, d in ((2.45, 3.44, 7.44), (2.9, 3.3, 7.2))], PD, True, (0, 0))
    grid([[(a * w, y, b * d) for a, b in rrect(1, 1, .4, 5)] for y, w, d in ((2, 1.3, 2.2), (30, 1.1, 1.8), (55, .75, 1.2), (74, .35, .5))], MW)
    for sx in (-1, 1):
        def at(u, v):
            w = (32 - 22 * v ** 1.6) * u; return Vector((sx * (1.0 + w), 9 + 60 * v - 5 * u * v, -7 * sin(u * pi * .62) - w * .22 - .5 * sin(v * 6 * pi) ** 2 * sin(u * pi)))
        g = [[at(u, v) for u in np.linspace(0, 1, 13)] for v in np.linspace(0, 1, 25)]
        grid(g, 'solar_sail', False, orient=False); grid([[p + Vector((0, 0, .02)) for p in row[::-1]] for row in g], 'solar_sail', False, orient=False)
        for v in np.linspace(0, 1, 7): pipe([at(u, v) for u in np.linspace(0, 1, 9)], [.2 - .012 * i for i in range(9)], MW, 8)
        pipe([at(1, v) for v in np.linspace(0, 1, 13)], .11, MW, 8); pipe([(0, 8, 0), at(.5, 0) - Y * .5, at(1, 0)], [.5, .42, .24], MD, 12); pipe([(0, 73, 0), at(1, .45)], .035, FR, 4); pipe([(0, 40, .4), at(1, 0)], .03, FR, 4); pipe([(sx * 8, 1.2, 4), (0, 50, .5)], .035, FR, 4)
    beacon((0, 74.4, 0), .8); emit('SolarSail', shade=tide(-1., .4))

@obj
def FloatGarden():
    # A planted pontoon: fendered white rim, lawns, winding paths, a real grove, glasshouse with ribs, jetty.
    bev(0.)
    def hexa(r, y): return [(r * f * cos(a), y, r * f * sin(a)) for a, f in ((a, min(1., .874 / cos(a % (tau / 6) - pi / 6))) for a in (tau * i / 60 for i in range(60)))]
    grid([hexa(33.4, -3), hexa(34., -.6), hexa(34., 1.1), hexa(33.8, 1.5), hexa(32.8, 1.62), hexa(32.4, 1.5)], MW, True, (0, 0)); grid([hexa(32.5, 1.5), hexa(29.6, 1.58)], CP, True, (0, 0)); grid([hexa(29.6, 1.58), hexa(29.5, 1.95), hexa(29.1, 1.98), hexa(29., 1.85)], MW, True, (0, 0))
    r_ = np.random.default_rng(9); ground = lambda x, z: 1.86 + .9 * max(0., 1 - hypot(x - 14, z - 6) / 15) + .7 * max(0., 1 - hypot(x + 15, z + 5) / 14)
    grid([[(p[0] * f, max(1.86, ground(p[0] * f, p[2] * f)) if f < 1 else 1.86, p[2] * f) for p in hexa(29.1, 0)] for f in (1, .85, .7, .55, .4, .2, .02)], GW, True, (0, 0)); [tube(Vector(p) * .995 + Y * .5, Vector(p) * 1.012 + Y * .5, .5, MD, 12, up=Y) for p in hexa(34., 0)[::3]]
    grid([hexa(34.02, .98), hexa(34.08, .98), hexa(34.08, 1.06), hexa(34.02, 1.06)], EC, True, (0, 0)); rail([hexa(32.2, 1.6)[i] for i in range(0, 60, 2)] + [hexa(32.2, 1.6)[0]], 1.05, post=9.)
    grid([[(10.2 * f * cos(a), 1.95 + .12 * (f < 1), 10.2 * f * sin(a)) for a in np.linspace(0, tau, 41)[:-1]] for f in (1.0, .98, .01)], CP, True, (0, 0)); grid([[(x, 2.02, 1.4 * sin(x * .2) + s) for s in (-1.1, 1.1)] for x in np.linspace(9, 29, 12)], CP, False, orient=False, flip=True); grid([[(x, 2.02, 1.4 * sin(x * .2) + s) for s in (-1.1, 1.1)] for x in np.linspace(-29, -9, 12)], CP, False, orient=False, flip=True)
    dome = [(9 * cos(t), 2.6 + 6.6 * sin(t)) for t in np.linspace(0, pi / 2, 9)]; lathe(dome, GB, 32, caps=(0, 0)); lathe([(9.3, 2), (9.3, 2.5), (9., 2.62), (8.8, 2.62)], MW, 40, caps=(0, 0))
    for k in range(16): a = tau * k / 16; pipe([(r * 1.004 * cos(a), y, r * 1.004 * sin(a)) for r, y in dome[:-1]], .07, MW, 6, caps=(0, 0))
    for i in (2, 4, 6): r, y = dome[i]; pipe([(r * cos(a), y, r * sin(a)) for a in np.linspace(0, tau, 33)], .055, MW, 6, caps=(0, 0))
    collar(9.1, .2, 1.1, .2, MW, 20); n = 0
    while n < 19:
        a = r_.random() * tau; r = 11.8 + r_.random() * 14.5; x, z = r * cos(a), r * sin(a); path = abs(z - 1.4 * sin(x * .2)) < 2.6 and abs(x) > 8
        if path: continue
        tree(x, ground(x, z) - .1, z, 4.6 + r_.random() * 5.6, n + 70, 60); n += 1
    for k in range(46): a = r_.random() * tau; r = r_.uniform(10.8, 28.4); x, z = r * cos(a), r * sin(a); bough(x, ground(x, z) + .1, z, r_.uniform(.5, 1.1), r_, 0., x * .98, z * .98)
    for k in range(6): a = tau * k / 6 + .3; x, z = 31 * cos(a), 31 * sin(a); box(x, 1.95, z, 2.2, .1, .6, MW, -a + pi / 2); box(x, 1.75, z, 1.6, .35, .3, MD, -a + pi / 2)
    emit('FloatGarden', shade=tide(-.6, .7))

@obj
def Arcology_Crown():
    # A 260 m ring city on the water: twelve terraced floors stepping up to a crown of masts, planted edges.
    n = 56; r_ = np.random.default_rng(23); bev(0.); lathe([(132, -4), (132, .7), (131.8, 1.3), (131.2, 1.4), (131, 1.9), (120, 1.9)], CP, 72, caps=(0, 0)); collar(-.9, 131.9, 132.5, .6, MD, 72)
    plan = lambda k: lambda a: 130 - k * 2.2 + 1.6 * cos(5 * a + k * .35) - 1.6
    for k in range(12):
        storey(plan(k), 1.9 + k * 4.85, 4.85, 60, 3., r_, plan(k + 1) if k < 11 else None, .1, True)
        if k % 2 == 0: lathe([(96, k * 5.), (96, k * 5. + 9.3), (95, k * 5. + 9.4), (95, k * 5. + 10)], MM, n, caps=(0, 0), orient=False, flip=True)
    lathe([(102.5, 60.15), (95, 60.2)], CP, n, caps=(0, 0))
    for k in range(12): a = tau * k / 12; x, z = 96 * cos(a), 96 * sin(a); pipe([(x, 58, z), (x * .99, 75, z * .99), (x * .96, 95, z * .96), (x * .92, 111, z * .92)], [1.5, 1.1, .6, .15], MW, 12); beacon((x * .92, 111.4, z * .92), 1.2)
    for k in range(14): a = tau * (k + .5) / 14; tree(97 * cos(a), 60.2, 97 * sin(a), 7, k + 90, 24)
    emit('Arcology_Crown', shade=tide(-1., 1.6))

@obj
def FinishArch():
    # Timing arch: one sculpted portal, cyan edge light inside a shadow gap, sign band, floods, base plates.
    bev(.08); half = cr([(15.1, 0, 2.2, 3.), (15.0, 4, 1.9, 2.7), (14.95, 9, 1.7, 2.4), (14.75, 12.6, 1.8, 2.3), (13.6, 15.2, 2., 2.3), (11., 16.4, 2., 2.4), (5, 16.75, 1.9, 2.6), (0, 16.8, 1.9, 2.7)], 4)
    path = [tuple(p) for p in half] + [(-x, y, w, d) for x, y, w, d in half[-2::-1]]; rows = []; inner = []
    for i, (x, y, w, d) in enumerate(path):
        a, b = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]; t = Vector((b[0] - a[0], b[1] - a[1], 0)).normalized(); s = Vector((t.y, -t.x, 0)); p = Vector((x, y, 0)); rows.append([p + s * u * w + Z * v * d for u, v in rrect(1, 1, .22, 5)]); inner.append((p - s * (w / 2), -s, d))
    grid(rows, MW)
    for z in (-.42, .42): grid([[p + s * o + Z * (z * d + q) for o, q in ((-.05, -.13), (.05, -.13), (.05, .13), (-.05, .13))] for p, s, d in inner[1:-1]], EC)
    grid([[p + s * o + Z * q * d for o, q in ((-.05, -.28), (.03, -.28), (.03, .28), (-.05, .28))] for p, s, d in inner[1:-1]], MD); bev(.03)
    for sx in (-1, 1):
        box(sx * 15.1, .06, 0, 3.0, .12, 3.7, FR); [bolt((sx * 15.1 + u, .12, v), Y, .07, .07) for u in (-1.3, 1.3) for v in (-1.6, -.6, .6, 1.6)]; box(sx * 15.05, 2.2, 1.42, 1.1, 1.9, .1, MD); box(sx * 9.5, 15.35, 0, 1.1, .5, .9, MD); box(sx * 9.5, 15.08, 0, .9, .06, .7, EW)
    for s in (-1, 1): box(0, 16.75, s * 1.42, 13., 1.5, .16, MD); box(0, 16.75, s * 1.51, 12.6, 1.1, .03, PD, bw=0.); [box(x, 17.45, s * .8, .5, .1, .3, FR) for x in (-5, 0, 5)]
    emit('FinishArch')

@obj
def Hydrofoil():
    # A 14 m Halcyon water taxi riding up on its foils: planing hull, wraparound saloon, bow rail, struts and swept foils.
    bev(.03); st = [(7., 1.42, 1.0, 2.05, .8), (5., 1.6, .9, 2.1, .78), (1., 1.66, .86, 2.15, .74), (-3., 1.5, .9, 2.28, .66), (-5.5, 1.08, 1.05, 2.42, .5), (-7.4, .5, 1.4, 2.55, .3), (-8.3, .06, 2.1, 2.62, .1)]; st = [tuple(p) for p in cr(st, 3)]; P = [(0, 0), (.6, .12), (.8, .3), (.93, .62), (1, .9), (.97, 1.)]
    grid([[(s * u * w, k + (g - k) * v, z) for s, u, v in [(1, u, v) for u, v in P] + [(-1, u, v) for u, v in P[:0:-1]]] for z, w, k, g, c in st], MW, True, bw=.03)
    for s in (-1, 1): pipe([(s * (w + .03), g - .16, z) for z, w, k, g, c in st[:-1]], .05, MD, 8); grid([[(s * (w * .985 + .015) , k + (g - k) * v, z) for v in (.55, .6)] for z, w, k, g, c in st[1:-3]], EC, False, orient=False, flip=s < 0)
    def shell(y, w, z0, z1): return [(w * np.sign(sin(q)) * abs(sin(q)) ** .55, y, (z0 + z1) / 2 - (z1 - z0) / 2 * np.sign(cos(q)) * abs(cos(q)) ** .7) for q in (tau * i / 40 for i in range(40))]
    grid([shell(2.0, 1.36, -4.6, 5.6), shell(2.45, 1.34, -4.4, 5.5)], MW, True, (0, 0)); grid([shell(2.45, 1.33, -4.38, 5.48), shell(3.3, 1.12, -2.9, 5.1)], PD, True, (0, 0)); grid([shell(3.28, 1.16, -3.0, 5.25), shell(3.4, 1.2, -3.15, 5.4), shell(3.55, 1.0, -2.5, 5.), shell(3.6, .5, -1, 4)], MW, True, (0, 1))
    for z in (-1.6, .4, 2.4, 4.4): [beam((s * 1.345, 2.45, z), (s * 1.15, 3.32, z), .05, .12, MW, bw=0.) for s in (-1, 1)]
    rail([(1.3, 2.12, -3.6), (1.0, 2.3, -5.4), (.5, 2.4, -7.0), (0, 2.45, -7.7), (-.5, 2.4, -7.0), (-1.0, 2.3, -5.4), (-1.3, 2.12, -3.6)], .7, post=.9, r=.022); tube((0, 3.55, 1.5), (0, 4.5, 1.8), .05, FR, 8, .025); box(0, 3.95, 1.55, 1.1, .1, .2, MW); beacon((0, 4.6, 1.82), .07); sec = foil(6, .13)
    for z in (-4.5, 4.5):
        for s in (-1, 1): grid([[(s * (1.25 + .65 * t) + b * .5, 1.15 - 1.75 * t, z - a * .55) for a, b in sec] for t in (0, .5, 1)], FR)
        grid([[(x, -.66 + b * c + .05 * abs(x), z - a * c + abs(x) * .16) for a, b in sec] for x, c in ((-2.2, .35), (-1.2, .75), (0, .9), (1.2, .75), (2.2, .35))], FR)
    box(0, 1.55, 7.02, 1.6, .5, .1, MD); disc((0, .75, 6.8), .3, MD, 18, 'Z', .5); emit('Hydrofoil', 55, lambda p, n, m: (1, 1, 1) if p.y > 1.3 or m != MW else (.4, .5, .55))

@obj
def SkyCraft():
    # A small air taxi: teardrop cabin with a wraparound canopy, four ducted fans on faired arms, skids, tail light.
    bev(.02); st = [tuple(p) for p in cr([(-1.75, .05, .05, -.12), (-1.5, .45, .4, -.1), (-.8, .92, .82, 0.), (.1, 1.08, .98, .06), (1.1, .9, .8, .1), (2.2, .48, .44, .2), (3.1, .2, .2, .32), (3.3, .04, .04, .34)], 3)]; n = 32
    ring_ = lambda z, w, h, y, k=1.: [(w * k * np.sign(cos(q)) * abs(cos(q)) ** .8, y + h * k * np.sign(sin(q)) * abs(sin(q)) ** .85, z) for q in (tau * i / n for i in range(n))]
    grid([ring_(*s) for s in st], MW, True, (0, 0))
    sub = [s for s in st if -1.62 < s[0] < 1.3]; grid([[p for p in ring_(*s, 1.014)[1:n // 2]] for s in sub], PD, False, orient=False, flip=False)
    grid([[(a * .06, s[3] + s[2] * 1.03 + b * .05, s[0]) for a, b in rrect(1, 1, .3, 3)] for s in sub], MW)
    for s in (-1, 1): grid([[p + Vector((0, d, 0)) for d in (-.03, .03)] for p in (Vector((s * w * 1.012, y + .01, z)) for z, w, h, y in sub)], MW, False, orient=False, flip=s > 0)
    for sx in (-1, 1):
        for z in (-1.8, 1.8):
            cx = sx * 2.6; lathe([(1.02, .22), (1.1, .3), (1.2, .28), (1.27, .12), (1.24, -.14), (1.12, -.26), (1.03, -.24), (1.0, 0), (1.02, .22)], MW, 36, cx, z, caps=(0, 0), bw=0.); lathe([(.2, -.18), (.24, .0), (.2, .16), (.1, .24), (0, .26)], MD, 18, cx, z, caps=(1, 0)); mk = mark(); sec = foil(4, .1)
            grid([[(r, .03 + a * c * sin(tw) + b * c * cos(tw), a * c * cos(tw) - b * c * sin(tw)) for a, b in sec] for r, c, tw in ((.18, .26, .8), (.55, .3, .45), (.98, .2, .28))], FR, True, bw=0.); spin(mk, 5); xform(mk, TR(cx, 0, z)); [beam((cx + .2 * cos(a), -.1, z + .2 * sin(a)), (cx + 1.05 * cos(a), -.12, z + 1.05 * sin(a)), .05, .1, MD, bw=0.) for a in (.5, .5 + tau / 3, .5 + 2 * tau / 3)]
            grid([[(sx * x, y + b * h, zz + a * c) for a, b in foil(5, .3)] for x, y, zz, c, h in ((.7, .02, z * .42, .95, .8), (1.2, .05, z * .72, .6, .6), (1.72, .02, z * .98, .42, .6))], MW); collar(-.27, 1.02, 1.1, .02, EC, 36, cx, z); box(cx + sx * 1.27, .04, z, .05, .08, .16, EW if z < 0 else EB)
        pipe([(sx * .75, -.86, -1.3), (sx * .8, -1.3, -1.15), (sx * .8, -1.3, 1.1), (sx * .72, -.8, 1.3)], .035, FR, 8)
    box(0, -.93, -.2, .7, .05, 1.6, MD); box(0, -.97, -.2, .12, .04, 1.4, EC); lathe([(.12, 0), (.1, .1), (0, .14)], EB, 12, 0, 0, (0, 0))
    emit('SkyCraft', 55)

@obj
def Banner():
    # A 9 m festival feather flag clamped to the deck edge: a glass-fibre mast that bows over at the top, the printed sail
    # sleeved on it, cut on a slant at the foot. Wind moves the free edge in flag.gdshader. Origin at the deck edge.
    bev(.015); lathe([(.1, -.75), (.17, -.7), (.17, .1), (.12, .16), (.1, .5), (.07, .56)], FR, 20); box(0, -.12, 0, .62, .1, .3, MD); [bolt((x, -.07, z), Y, .025, .03) for x in (-.24, .24) for z in (-.09, .09)]
    def mast(t): return Vector((0, .4 + 8.75 * t - .55 * max(0., (t - .55) / .45) ** 2.4, -.12 * t - 2.1 * max(0., (t - .45) / .55) ** 2.3))
    T = np.concatenate([np.linspace(0, .5, 5), np.linspace(.56, 1, 12)]); pipe([mast(t) for t in T], [.05 - .032 * t for t in T], FR, 10)
    pipe([mast(t) for t in np.linspace(.17, .995, 16)], [.075 - .035 * t for t in np.linspace(.17, 1, 16)], MD, 8, bw=0.)
    def at(u, v):
        a = mast(.18 + .815 * v ** .9); z1 = -1.95 - .32 * sin(pi * v) - .15 * v; y1 = 2.55 + 5.95 * v; w = u ** .9
        sag = .1 * sin(3.1 * u + 9 * v) * u * (1 - v) + .05 * sin(11 * u - 6 * v) * u; return Vector((sag, a.y + (y1 - a.y) * w - .1 * sin(pi * u) * (1 - v), a.z + (z1 - a.z) * w))
    grid([[at(u, v) for u in np.linspace(0, 1, 15)] for v in np.linspace(0, 1, 27)], 'cloth_banner', False, orient=False, uv01=(0, 0, 1, 1))
    pipe([at(.02, 0), mast(.13)], .012, MD, 5); emit('Banner', 60)

# ---------------------------------------------------------------- the corkscrew
@obj
def TubeRing():
    # 12 m of the corkscrew tube: a full glass circle (R 14, axis 7.2 m over the road) so the
    # road can roll right round it, a steel hoop, jointed panels, longitudinal light lines.
    c = ellipse(14., 14., 64, 7.2); grid([[(x, y, 6) for x, y in c], [(x, y, -6) for x, y in c]], GT, True, (0, 0), orient=False); mk = mark(); hoop(13.8, 13.8, 7.2, n=64); xform(mk, TR(z=6))
    for k in range(12): mullion(13.98, 13.98, 7.2, tau * k / 12 + .02)
    for k in range(2):
        a = k * pi + .26; p = lambda r, z: (r * cos(a), 7.2 + r * sin(a), z); pipe([p(13.62, 6), p(13.62, -6)], .07, EC, 8, caps=(0, 0)); pipe([p(13.76, 6), p(13.76, -6)], .13, MD, 8, caps=(0, 0)); q = k * pi; box(13.72 * cos(q), 7.2, 0, .12, .5, .3, EC)
    emit('TubeRing')

@obj
def TubeCollar():
    # Pressure bulkhead where the arched tube meets the corkscrew ring: a heavy lit frame that
    # fills everything between the arch (and its hull) and the full circle, so no step shows.
    def inside(x, y): return (y >= 1 and (x / 13.6) ** 2 + ((y - 1) / 10.) ** 2 <= 1) or (-3.2 <= y < 1 and abs(x) <= 13.6)
    n = 120; bev(.05); ri = []
    for i in range(n):
        a = tau * i / n; r = 0.
        while r < 15.2 and inside(r * cos(a), 7.2 + r * sin(a)): r += .02
        ri.append(min(r, 15.2) - .03)
    P = lambda i, r, z: (r * cos(tau * i / n), 7.2 + r * sin(tau * i / n), z); sec = lambda i: [(ri[i], .9), (ri[i], -.9), (min(ri[i] + .35, 15.25), -1.3), (15.3, -1.3), (15.35, -1.5), (15.6, -1.5), (15.6, 1.5), (15.35, 1.5), (15.3, 1.3), (min(ri[i] + .35, 15.25), 1.3)]
    rows = [[P(i, r, z) for r, z in sec(i)] for i in range(n)]; grid(rows + [rows[0]], MD, True, (0, 0), bw=0.)
    for i in range(0, n, 4):
        a = tau * (i + .5) / n; d = Vector((cos(a), sin(a), 0)); q = (ri[i] + ri[(i + 1) % n]) / 2
        for z in (-1.5, 1.5): bolt(Vector((0, 7.2, 0)) + d * 15.47 + Z * z, Z * (1 if z > 0 else -1), .07, .06)
        if 15.2 - q > .9:
            for z in (-1.42, 1.42): p0 = Vector((0, 7.2, 0)) + d * (q + .5) + Z * z; p1 = Vector((0, 7.2, 0)) + d * 15.25 + Z * z; beam(p0, p1, .1, .26, FR, up=Z)
    for i in range(0, n, 20): grid([[P(k, ri[k % n] - .01, z) for z in (-.16, .16)] for k in range(i, i + 9)], EC, False, orient=False, flip=True)
    emit('TubeCollar')

@obj
def WallBreach():
    # A broken end of the sea wall at the storm gap: a fractured concrete face the full height of the wall, torn deck slabs, rebar,
    # a sagging handrail. Origin at the break on the road centreline; the intact wall continues toward +z.
    r_ = np.random.default_rng(12); sec = [Vector((x, y, 0)) for x, y in WALL]
    def span(y):
        xs = []
        for a, b in zip(sec, sec[1:] + sec[:1]):
            if (a.y - y) * (b.y - y) <= 0 and abs(a.y - b.y) > 1e-6: xs.append(a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y))
        return min(xs), max(xs)
    ys = [-.06, -.35, -.7, -1.1, -1.6] + list(-1.6 - 44.2 * np.linspace(0, 1, 34)[1:] ** 1.25); rows = []
    for j, y in enumerate(ys):
        l, r = span(y); row = []
        for i in range(37):
            u = i / 36; x = l + (r - l) * u; chunk = floor(4 * (nz((x * .16, y * .2, 3)) + .4 * nz((x * .5, y * .55, 7)))) / 4; d = 2.2 + 3.1 * chunk + 1.1 * nz((x * .9, y, 1)) + .35 * nz((x * 2.4, y * 2.4, 5)); d = max(.05, d + .05 * -y) * min(1., 6 * min(u, 1 - u) + .15); row.append((x, y, .3 - min(d, 6.5) - (1.2 * nz((x * .6, 0, 9)) if j < 3 else 0)))
        rows.append(row)
    grid(rows, CB, False, orient=False, flip=True, bw=0.); top = rows[0]; grid([[(x, -.06, .3) for x, y, z in top], top], CB, False, orient=False)
    for i in range(1, 36, 2): x, y, z = top[i]; rebar((x, -.55 - .5 * r_.random(), z + .2), (0, -.25, -1), r_, 2, 1.7, .035)
    bev(.05)
    for x, w, z, t in ((-9.4, 5.2, -2.2, .34), (1.5, 6.4, -2.6, .22), (9.8, 4., -1.8, .4)):
        mk = mark(); torn(0, 0, w, 4.2, 0, r_, .3, .5, CB, 0); xform(mk, TR(x, -.55, z) @ RX(-t) @ RZ(r_.normal(0, .06)))
    mk = mark()
    for k in range(16): x = r_.uniform(-13, 15); box(x, -12 - 5 * r_.random(), -2.2 - 4 * r_.random(), r_.uniform(1.5, 4), r_.uniform(1.2, 3), r_.uniform(1.5, 3.4), CB, r_.random() * 3, 0.)
    organic(mk, CB, .3, 1500, ((.6, .35), (2., .12)), 1); pipe([(12.95, -.1, .6), (12.95, -.15, -.6), (13.3, -.9, -2.), (13.9, -2.6, -2.9)], .05, FR, 8); pipe([(12.95, -.4, .4), (13.1, -.8, -1.1), (13.5, -2.2, -2.0)], .03, FR, 6)
    for x in (-13.66, 13.66): pipe([(x, -.1, .5), (x, -.3, -.7), (x * 1.01, -1.8, -1.6), (x * 1.0, -3.6, -1.5)], .05, RU, 6)
    for j, m in enumerate(FM):     # box mapping: an unwrap would shear along the jagged rows
        if m == CB: FU[j] = None
    emit('WallBreach', 38, tide(-15., -9.))

# ---------------------------------------------------------------- life
@obj
def Whale():
    # 28 m humpback along -Z: arched body with a long jaw, ventral pleats, knuckled pectorals, dorsal hump, notched flukes.
    st = [(-15.0, .12, .1, .3), (-14.6, .62, .5, .2), (-13.2, 1.25, .95, .1), (-11., 1.9, 1.5, 0), (-8., 2.45, 2.15, 0), (-4.5, 2.65, 2.45, .05), (0, 2.4, 2.3, .2), (4., 1.75, 1.75, .35), (7.5, 1.05, 1.15, .4), (10.4, .5, .72, .3), (12.2, .28, .42, .2), (13., .16, .2, .15)]; n = 56; rows = []
    for z, w, h, y in (tuple(p) for p in cr(st, 5)):
        row = []
        for i in range(n):
            a = tau * i / n - pi / 2; c, s = cos(a), sin(a); belly = max(0., -s); f = 1.; jaw = min(1., max(0., (z + 14.6) / 1.5)) * min(1., max(0., (1. - z) / 5))
            f -= .035 * jaw * belly ** .5 * (.5 + .5 * cos(a * 26)) if s < -.12 else 0.; keel = max(0., 1 - abs(z - 5.) / 3.2) * max(0., s) ** 14 * .55; row.append((w * c * f * (1 - .12 * max(0., s) * (z < -8)), y + h * s * f * (1.06 if s < 0 and -13 < z < -5 else 1.) + keel, z))
        rows.append(row)
    grid(rows, 'whale_skin', bw=0.); sec = foil(7, .17)
    def fin(pts):
        """pts: (point, chord, chord direction tilt) along the span."""
        P = [Vector(p) for p, c in pts]; R = []
        for i, (p, c) in enumerate(pts): t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized(); u = (-Z - t * t.dot(-Z)).normalized(); o = u.cross(t).normalized(); R.append([P[i] + u * a * c + o * b * c for a, b in sec])
        grid(R, 'whale_skin', bw=0.)
    for sx in (-1, 1):
        fin([((sx * x, y, z), c * (1 + .08 * sin(i * 2.6))) for i, (x, y, z, c) in enumerate(tuple(q) for q in cr([(1.7, -1.0, -6.6, 2.3), (3.2, -1.7, -6.0, 2.1), (5.0, -2.5, -4.9, 1.9), (6.9, -3.1, -3.3, 1.55), (8.4, -3.4, -1.6, 1.), (9., -3.5, -.8, .25)], 3))])
        fin([((sx * x, y, z), c) for x, y, z, c in (tuple(q) for q in cr([(-.14, .16, 12.45, 1.7), (.5, .17, 12.55, 2.1), (1.2, .2, 12.7, 2.3), (2.8, .3, 13.2, 1.8), (4.4, .36, 14., 1.05), (5.4, .32, 14.9, .2)], 3))])
        sphere((sx * 1.72, -.2, -10.4), .11, PD, 10, 6)
    def skin(p, n, m): d = min(1., max(0., .5 + 1.1 * n.y + .5 * nz(p, .5))); k = .42 + .3 * nz(p, .25); return (k * d + 1.25 * (1 - d),) * 3 if p.z < 6 else (k * .8,) * 3
    emit('Whale', 90, skin, 0., False)

@obj
def Fish():
    # A bass-shaped fish along Z, tail at +z: laterally flattened loft, forked tail, dorsal, anal and pectoral fins.
    st = [(-.3, .008, .012, 0), (-.27, .028, .036, .002), (-.2, .05, .068, .006), (-.08, .062, .094, .008), (.05, .052, .084, .006), (.17, .028, .048, .002), (.25, .013, .024, 0), (.29, .008, .024, 0)]; grid([[(w * cos(a), y + h * sin(a), z) for a in (tau * i / 12 for i in range(12))] for z, w, h, y in st], 'fish_silver', bw=0.)
    def fin(P):
        P = [Vector(p) for p in P]
        for q, s in ((P, 1), (P[::-1], -1)): face([p + X * .0012 * s for p in q], 'fish_silver', None, None, newpid())
    for s in (-1, 1): fin([(0, 0, .27), (0, s * .034, .285), (0, s * .115, .375), (0, s * .125, .42), (0, s * .062, .372), (0, 0, .345)])
    fin([(0, .095, -.1), (0, .15, -.05), (0, .135, .04), (0, .09, .12), (0, .06, .14), (0, .08, .0)]); fin([(0, -.07, .06), (0, -.115, .11), (0, -.05, .17)]); [fin([(s * .055, -.02, -.12), (s * .095, -.05, -.03), (s * .06, -.055, -.05)]) for s in (-1, 1)]; [sphere((s * .036, .014, -.235), .011, PD, 6, 4) for s in (-1, 1)]
    emit('Fish', 80, lambda p, n, m: (lambda k: (k, k * 1.02, k * 1.05))(.3 + .75 * min(1., max(0., .62 - p.y * 7))), 0., False)

# ---------------------------------------------------------------- export and review
make_materials()
for fn in OBJECTS:
    if not ONLY or fn.__name__ in ONLY: fn()
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format='GLB', export_yup=True, export_apply=True,
                          export_image_format='AUTO', export_vertex_color='ACTIVE', export_cameras=False, export_lights=False, export_animations=False)
for k, v in STATS.items(): print(f'TRIS {k:20s} {v}')
def squeeze(path):
    """COLOR_0 from 16 to 8 bits per channel and normals to signed bytes: the exporter has no switch for either."""
    b = open(path, 'rb').read(); n = struct.unpack('<I', b[12:16])[0]; g = json.loads(b[20:20 + n]); bin_ = b[28 + n:]; pr = [p['attributes'] for m in g['meshes'] for p in m['primitives']]; nor = {a['NORMAL'] for a in pr}; col = {p['attributes']['COLOR_0'] for m in g['meshes'] for p in m['primitives'] if 'COLOR_0' in p['attributes']}
    small = {g['accessors'][i]['bufferView'] for i in col}; dirs = {g['accessors'][i]['bufferView'] for i in nor}; out = bytearray()
    for i in col: g['accessors'][i]['componentType'] = 5121
    for i in nor: g['accessors'][i].update(componentType=5120, normalized=True)
    g['extensionsUsed'] = sorted({*g.get('extensionsUsed', []), 'KHR_mesh_quantization'})
    for k, v in enumerate(g['bufferViews']):
        d = bin_[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]
        if k in small: d = d[1::2]
        if k in dirs: a = np.frombuffer(d, '<f4').reshape(-1, 3); d = np.pad(np.round(a * 127), ((0, 0), (0, 1))).astype(np.int8).tobytes(); v['byteStride'] = 4
        out += b'\0' * (-len(out) % 4); v['byteOffset'] = len(out); v['byteLength'] = len(d); out += d
    out += b'\0' * (-len(out) % 4); g['buffers'][0]['byteLength'] = len(out); j = json.dumps(g, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
    open(path, 'wb').write(struct.pack('<4sIIII', b'glTF', 2, 28 + len(j) + len(out), len(j), 0x4E4F534A) + j + struct.pack('<II', len(out), 0x004E4942) + out)
squeeze(os.path.abspath(OUT))
print('TRIS total', sum(STATS.values()))
print('GLB', os.path.abspath(OUT), os.path.getsize(os.path.abspath(OUT)) // 1024, 'KiB')
if os.environ.get('RENDER'):
    out = os.environ['RENDER']; os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    try: sc.render.engine = 'BLENDER_EEVEE_NEXT'
    except TypeError: sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 900, 900
    sc.world = bpy.data.worlds.new('w'); sc.world.use_nodes = True
    bg = next(n for n in sc.world.node_tree.nodes if n.type == 'BACKGROUND'); bg.inputs[0].default_value = (.55, .68, .85, 1); bg.inputs[1].default_value = .9
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 4; sun.rotation_euler = (radians(50), 0, radians(40)); sc.collection.objects.link(sun)
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam
    obs = [o for o in sc.objects if o.type == 'MESH']
    for o in [o for o in obs if not o.name.endswith('_glass')]:
        for p in obs: p.hide_render = p.name.removesuffix('_glass') != o.name
        bb = [o.matrix_world @ Vector(c) for c in o.bound_box]; lo = Vector([min(v[i] for v in bb) for i in range(3)]); hi = Vector([max(v[i] for v in bb) for i in range(3)])
        c = (lo + hi) / 2; r = (hi - lo).length / 2
        d = Vector((1, -1.3, .45)).normalized(); cam.location = c + d * r * 2.3; cam.data.clip_end = r * 10
        cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out, o.name + '.png'); bpy.ops.render.render(write_still=True)
shutil.rmtree(TEX, ignore_errors=True)
