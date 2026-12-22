"""STRATA 2062 mountains round the orbit launch site -> orbit/orbit_range.glb, surfaces/orbit_range.png (original, numpy only).

Run from the project root:  blender -b --factory-startup --python tools/orbit_range.py
A 10 km heightfield is raised and cut by rivers at once (stream power law, coarse to fine) with slopes held under the angle
of repose, so ridges, side valleys and spurs come out of the drainage. Metres, Y-up, race world coordinates, sea level near 0.
The mesh and the map share a grid that is fine near the road and coarse in the distance; x < 0 takes the left half of the map.
  RG slope of the ground dh/dx, dh/dz (as normal x, z), B sunlight reaching it past the other mountains, A openness to the sky.
Env PREVIEW=file.png also writes a shaded relief.
"""
import bpy, os, numpy as np
from math import tau
F = np.float32
SUN = np.array((-.48, .52, -.78)); SUN = SUN / np.linalg.norm(SUN)          # orbit.gd's morning sun
L, X0, Z0 = 10400., -5200., -6000.                                          # domain
FOOT, REACH = 390., 4700.
MU, MV, CHUNK = 112, 240, 40                                                # mesh cells a side, and rows to a culling chunk
TW, TH = 1024, 1024                                                         # map a side

def h2(x, y, k=0): v = np.sin(x * 127.1 + y * 311.7 + k * 74.7) * 43758.5453; return v - np.floor(v)
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def noise(x, y, k=0):
    i, j = np.floor(x), np.floor(y); f, g = x - i, y - j; u, v = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
    return (h2(i, j, k) * (1 - u) + h2(i + 1, j, k) * u) * (1 - v) + (h2(i, j + 1, k) * (1 - u) + h2(i + 1, j + 1, k) * u) * v
def fbm(x, y, k, o=5):
    s = t = 0; a = .5
    for i in range(o): s = s + a * noise(x * 2.03 ** i + 17.3 * i, y * 2.03 ** i + 9.1 * i, k + i); t += a; a *= .5
    return s / t

def gully(x, y, sx, sy, k):
    """Furrows running along the slope whose sideways vector is (sx, sy), with their gradient."""
    i, j = np.floor(x), np.floor(y); f, g = x - i, y - j; n = gx = gy = wt = 0
    for a in range(-2, 2):
        for b in range(-2, 2):
            px = f + a - .5 * h2(i - a, j - b, k); py = g + b - .5 * h2(i - a, j - b, k + 5)
            w = np.exp(-2 * (px * px + py * py)); m = (px * sx + py * sy) * tau
            n = n + np.cos(m) * w; s = -np.sin(m) * w; gx = gx + s * sx; gy = gy + s * sy; wt = wt + w
    return n / wt, gx / wt, gy / wt

def lift(n):
    """Uplift: none along the road's inlet, hills beside it, the high range 2 km back."""
    c = X0 + (np.arange(n) + .5) * L / n; d = Z0 + (np.arange(n) + .5) * L / n; x, z = np.meshgrid(c, d)
    a = np.abs(x) - FOOT + 30 - 230 * fbm(x / 900 + 5, z / 900, 3, 3)
    big = fbm(x / 2300 + 2, z / 2300 + 7, 11, 3)
    return np.clip(ss(0, 380, a) * (.55 + .65 * ss(900, 2200, np.abs(x))) * ss(.18, .72, big) * 1.5, 0, None)

def rivers(h, U, cell, K, steps):
    n = h.shape[0]; ids = np.arange(n * n).reshape(n, n); q, p_ = np.meshgrid(np.arange(n), np.arange(n))
    ways = [(dy, dx, cell * np.hypot(dx, dy), .55 + .9 * h2(q, p_, 3 * dy + dx)) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dx or dy]    # uneven ground: no eight compass courses
    hold = .55 + .75 * fbm(q * cell / 420, p_ * cell / 420, 55, 4)           # what slope the rock will bear
    for _ in range(steps):
        p = np.pad(h, 1, constant_values=1e9); best = np.zeros((n, n)); rec = ids.copy(); dist = np.full((n, n), cell)
        for dy, dx, g, luck in ways:
            s = (h - p[1 + dy:n + 1 + dy, 1 + dx:n + 1 + dx]) / g * luck; m = s > best
            best = np.where(m, s, best); rec = np.where(m, ids + dy * n + dx, rec); dist = np.where(m, g, dist)
        up = np.argsort(h, axis=None).tolist(); rl = rec.ravel().tolist(); area = [cell * cell] * (n * n)
        for i in reversed(up):
            r = rl[i]
            if r != i: area[r] += area[i]
        f = (K * np.array(area) ** .45 / dist.ravel()).tolist(); H = (h + U).ravel().tolist(); fixed = (U < 1e-3).ravel().tolist()
        for i in up:
            r = rl[i]
            if fixed[i]: H[i] = 0.
            elif r != i: H[i] = (H[i] + f[i] * H[r]) / (1 + f[i])
        h = np.array(H).reshape(n, n)
        for _ in range(2):                                                  # over-steep ground slumps, and all of it creeps
            p = np.pad(h, 1, mode='edge'); low = h; mean = 0
            for dy, dx, g, luck in ways: v = p[1 + dy:n + 1 + dy, 1 + dx:n + 1 + dx]; low = np.minimum(low, v + g * hold); mean = mean + v / 8
            h = h + (low - h) * .7; h = h + (mean - h) * .035
    return h

def terrain(top=1024):
    n = 128; h = 60 * fbm(*np.meshgrid(np.arange(n) / 9., np.arange(n) / 9.), 1) * (lift(n) > 0)
    for steps in (190, 70, 32, 11):
        h = rivers(h, lift(n) * 13, L / n, .21, steps)
        g = np.hypot(*np.gradient(h, L / n)); print('N', n, 'top', h.max(), 'slope', np.percentile(g[lift(n) > .1], (50, 80, 95)), flush=True)
        if n == top: return h
        p = np.pad(h, 1, mode='edge'); n *= 2; q = np.arange(n) / 2 - .25 + 1; i = np.floor(q).astype(int); f = q - i
        r = p[:, i] * (1 - f) + p[:, i + 1] * f; h = r[i] * (1 - f)[:, None] + r[i + 1] * f[:, None]
        h = h + (h2(*np.meshgrid(np.arange(n), np.arange(n)), n) - .5) * L / n * .3 * (h > 1)

def cubic(g, x, z):
    """Catmull-Rom sample of the domain grid at world positions."""
    n = g.shape[0]; a = (x - X0) / L * n - .5; b = (z - Z0) / L * n - .5; i, j = np.floor(a).astype(int), np.floor(b).astype(int); f, e = a - i, b - j
    w = lambda t: (-.5 * t + t * t - .5 * t ** 3, 1 - 2.5 * t * t + 1.5 * t ** 3, .5 * t + 2 * t * t - 1.5 * t ** 3, -.5 * t * t + .5 * t ** 3)
    A, B = w(f), w(e); r = 0
    for q in range(4):
        for p in range(4): r = r + B[q] * A[p] * g[np.clip(j + q - 1, 0, n - 1), np.clip(i + p - 1, 0, n - 1)]
    return r
def linear(g, x, z):
    n = g.shape[0]; a = np.clip((x - X0) / L * n - .5, 0, n - 1.001); b = np.clip((z - Z0) / L * n - .5, 0, n - 1.001); i, j = a.astype(int), b.astype(int); f, e = a - i, b - j
    return (g[j, i] * (1 - f) + g[j, i + 1] * f) * (1 - e) + (g[j + 1, i] * (1 - f) + g[j + 1, i + 1] * f) * e

def place(u, v, side):
    """Shared grid of the mesh and the map: u runs away from the road, v along it."""
    x = FOOT - 60 + REACH * (.2 * u + .8 * u ** 2.2); return x * side, -1000 + (v * 2 - 1) * (1950 + .6 * (x - FOOT))

def blur(a, r):
    for ax in (0, 1):
        c = np.cumsum(np.pad(a, [(r + 1, r) if k == ax else (0, 0) for k in (0, 1)], mode='edge'), axis=ax); n = a.shape[ax]
        a = (np.take(c, range(2 * r + 1, n + 2 * r + 1), ax) - np.take(c, range(n), ax)) / (2 * r + 1)
    return a

def crags(x, z, base, gx, gz):
    """What the 10 m rivers leave out: furrows down every slope, and hard beds standing out as broken cliff bands."""
    steep = np.hypot(gx, gz); on = ss(.18, .6, steep); e = ex = ez = 0; a, f = .5, 1 / 95.; g = 1 / (steep + .35)
    for o in range(4):
        n, a1, b1 = gully(x * f, z * f, -(gz * g * 1.5 + ez * .5), gx * g * 1.5 + ex * .5, 60 + o * 9); e = e + a * n; ex = ex + a * a1; ez = ez + a * b1; a *= .5; f *= 2.05
    bed = (base + .07 * x - .05 * z) / 46 + 1.1 * fbm(x / 700, z / 700, 77, 3); saw = bed - np.floor(bed); hard = ss(.35, .75, noise(x / 260, z / 260, 81))
    return on * (e * 21 + (ss(0, .22, saw) - saw) * 15 * hard + 5 * (fbm(x / 26, z / 26, 91, 3) - .5))

h = terrain(); n = h.shape[0]; cell = L / n
h = h * .92 - 6
print('road side heights', np.percentile(h[:, (np.abs(X0 + (np.arange(n) + .5) * cell) < 1500)], (50, 90, 99, 100)))
dz, dx = np.gradient(h, cell)
hollow = np.clip((blur(h, 5) - h) / 26, -1, 1) * .5 + np.clip((blur(h, 22) - h) / 90, -1, 1) * .5
maps = []; bpy.ops.wm.read_factory_settings(use_empty=True)
mat = bpy.data.materials.new('range'); os.makedirs('orbit', exist_ok=True); tris = 0
for side in (-1, 1):
    U, V = np.meshgrid((np.arange(TW) + .5) / TW, (np.arange(TH) + .5) / TH)
    def ground(U, V):
        x, z = place(U, V, side); b = cubic(h, x, z); return x, z, b + crags(x, z, b, linear(dx, x, z), linear(dz, x, z))
    x, z, y = ground(U, V)
    yu, yv = np.gradient(y, axis=1), np.gradient(y, axis=0); xu = np.gradient(x, axis=1); zu, zv = np.gradient(z, axis=1), np.gradient(z, axis=0)
    gz = yv / zv; gx = (yu - gz * zu) / xu; l = 1 / np.sqrt(1 + gx * gx + gz * gz)
    dark = np.zeros_like(y)
    for t in 14 * 1.115 ** np.arange(48):                                   # march to the sun; the edge softens with distance from what blocks it
        dark = np.maximum(dark, (linear(h, x + SUN[0] * t, z + SUN[2] * t) - y - SUN[1] * t + 3) / (4 + t * .035))
    sky = np.clip(1 - 1.15 * linear(hollow, x, z) - .012 * np.clip(blur(y, 3) - y, -9, 14), .12, 1)
    maps.append(np.dstack([-gx * l * .5 + .5, -gz * l * .5 + .5, 1 - np.clip(dark, 0, 1), sky]))
    for a in range(0, MV, CHUNK):
        u, v = np.meshgrid(np.arange(MU + 1) / MU, np.arange(a, a + CHUNK + 1) / MV); x, z, y = ground(u, v); w = MU + 1; y[:, 0] = -12
        me = bpy.data.meshes.new('r'); q = np.arange(CHUNK)[:, None] * w + np.arange(MU)[None]; q = q.ravel(); f = np.stack([q, q + 1, q + w + 1, q + w], 1)
        low = np.max(y.ravel()[f], 1) > -5; f = f[low]; tris += len(f) * 2
        if side > 0: f = f[:, ::-1]
        me.from_pydata(np.stack([x.ravel(), -z.ravel(), y.ravel()], 1).tolist(), [], f.tolist()); uv = me.uv_layers.new(name='UVMap')
        ids = np.array([p.vertex_index for p in me.loops]); uu = (u.ravel()[ids] * .5 + (.5 if side > 0 else 0)); vv = 1 - v.ravel()[ids]
        uv.data.foreach_set('uv', np.stack([uu, vv], 1).ravel().astype(F)); me.shade_smooth(); me.materials.append(mat)
        ob = bpy.data.objects.new('Range_%s%d' % ('L' if side < 0 else 'R', a // CHUNK), me); bpy.context.collection.objects.link(ob)
print('TRIS', tris)
m = np.concatenate(maps, 1)
im = bpy.data.images.new('o', m.shape[1], m.shape[0], alpha=True); im.alpha_mode = 'CHANNEL_PACKED'; im.colorspace_settings.name = 'Non-Color'
im.pixels.foreach_set(np.clip(m[::-1], 0, 1).astype(F).ravel()); im.filepath_raw = 'surfaces/orbit_range.png'; im.file_format = 'PNG'; im.save()
bpy.ops.export_scene.gltf(filepath=os.path.abspath('orbit/orbit_range.glb'), export_format='GLB', export_yup=True, export_normals=False, export_cameras=False, export_lights=False, export_animations=False)
if os.environ.get('PREVIEW'):
    nx, nz = m[..., 0] * 2 - 1, m[..., 1] * 2 - 1; ny = np.sqrt(np.clip(1 - nx * nx - nz * nz, 0, 1)); s = np.clip(nx * SUN[0] + ny * SUN[1] + nz * SUN[2], 0, 1) * m[..., 2] + .25 * m[..., 3]
    im = bpy.data.images.new('p', m.shape[1], m.shape[0]); im.colorspace_settings.name = 'Non-Color'; im.pixels.foreach_set(np.dstack([s, s, s, s * 0 + 1])[::-1].astype(F).ravel()); im.filepath_raw = os.environ['PREVIEW']; im.file_format = 'PNG'; im.save()
print('SIZES', os.path.getsize('orbit/orbit_range.glb') // 1024, os.path.getsize('surfaces/orbit_range.png') // 1024, 'KiB')
