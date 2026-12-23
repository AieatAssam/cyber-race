"""THE PRESERVE man-made asset kit -> preserve_kit.glb (metres, Y-up, road along -Z).

Run from the project root:  blender -b --factory-startup --python tools/preserve_kit.py
Dev knobs (env): ONLY=Name1,Name2 builds a subset, OUT=path redirects the GLB.

Everything is authored in game coordinates (x, y up, z); emit() converts to Blender.
Timber, corten, concrete, soil, dry-stone and slate are Poly Haven scans (CC0, see nature/CREDITS.md) read from
nature/polyhaven/ -- run `python3 tools/polyhaven.py` once to fill that cache. The rest is synthesised with numpy.
All maps are embedded as 1k JPEG albedo / OpenGL normal / half-size ORM.
"""
import bpy, bmesh, os, shutil, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); sys.dont_write_bytecode = True
import polyhaven
import numpy as np
from math import *
from mathutils import Vector, Matrix

bpy.ops.wm.read_factory_settings(use_empty=True)
ONLY = set(filter(None, os.environ.get('ONLY', '').split(',')))
OUT = os.environ.get('OUT', 'nature/preserve_kit.glb')
TEX = tempfile.mkdtemp(prefix='preserve_tex_')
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
    col = scan(aid, 'diff', turn); nm = scan(aid, 'nor_gl', turn) * 2 - 1; r = scan(aid, 'rough', turn)[:, :, 0]
    try: ao = scan(aid, 'ao', turn)[:, :, 0]
    except FileNotFoundError: ao = np.ones((N, N))
    if pick: col, nm, r, ao = (a[pick] for a in (col, nm, r, ao))
    if even: col = col - even * (low(col, N / 10) - col.mean((0, 1)))
    lum = col.mean(2, keepdims=True); col = (lum + (col - lum) * sat) * gain
    if mark: col, nm, r, ao = mark(col, nm, r, ao)
    nm = nm / np.linalg.norm(nm, axis=2, keepdims=True)
    orm = np.dstack([ao, r, metal * np.ones((N, N))]).reshape(N // 2, 2, N // 2, 2, 3).mean((1, 3))
    save_img(name + '_a', col); save_img(name + '_n', nm * .5 + .5, data=True); save_img(name + '_orm', orm, data=True)

def tex_glulam():
    # Planed oak, re-cut into 47 mm lamellae (each from a different part of the scan) with glue lines and finger joints.
    L = 32; h = N // L; rows = np.arange(N); lam = rows // h
    pick = np.ix_(rng.permutation(L)[lam] * h + rows % h, np.arange(N))
    pick = (pick[0], (pick[1] + rng.integers(0, N, L)[lam][:, None]) % N)
    tone = rng.random(L)[lam][:, None]; joint = lines(Vv, L, 1.2)
    fj = rng.random(L)[lam][:, None]; fjm = np.clip(1 - np.abs(((U - fj + .5) % 1) - .5) * N / 1.6, 0, 1) * (rng.random(L)[lam][:, None] > .35)
    def mark(col, nm, r, ao):
        col = col * (.88 + .2 * tone - .4 * joint - .22 * fjm)[:, :, None]
        return col, bump(nm, -joint - .4 * fjm, 1.5), r + .15 * joint, ao * (1 - .4 * joint)
    scanned('glulam', 'oak_veneer_01', turn=True, pick=pick, mark=mark)

def tex_concrete():
    # Board-marked pour with formwork tie holes on a 1 m grid.
    d = np.hypot(((U * 2 + .5) % 1 - .5) * N / 2, ((Vv * 2 + .5) % 1 - .5) * N / 2)
    cone = np.clip(1 - d / 13, 0, 1); weep = np.clip(1 - np.abs(((U * 2 + .5) % 1 - .5) * N / 2) / 7, 0, 1) * np.clip(((Vv * 2 + .5) % 1 - .5) * -8, 0, 1) ** .6 * np.clip(1 + ((Vv * 2 + .5) % 1 - .5) * 5, 0, 1)
    def mark(col, nm, r, ao):
        return col * (1 - .62 * cone ** .5 - .1 * weep)[:, :, None], bump(nm, -cone, 5), r, ao * (1 - .7 * cone)
    scanned('concrete', 'concrete_layers_02', even=.65, mark=mark)

def tex_alloy():
    b = fbm(2, 256, 3) - .5; m = fbm(5, 5, 4) - .5
    seam = np.maximum(lines(U, 2, 1.3), lines(Vv, 2, 1.3))
    riv = np.clip(1 - np.hypot(np.abs((U * 16 + .5) % 1 - .5) * N / 16, np.abs((Vv * 2 + .5) % 1 - .5) * N / 2 - 9) / 3, 0, 1)
    col = rgb((.74, .75, .76)) * (1 + .12 * b + .08 * m - .5 * seam)[:, :, None]
    pbr('alloy', col, .5 + .1 * b - seam + .6 * riv, .30 + .18 * b + .1 * m + .2 * seam, 1 - .5 * seam, 1 - .5 * seam, 2.5)

def tex_ceramic():
    PX, PY = 2, 4
    pid = (np.floor(U * PX) + PX * np.floor(Vv * PY)).astype(int)
    tone = rng.random(PX * PY)[pid]; m = fbm(4, 4, 5) - .5
    seam = np.maximum(lines(U, PX, 1.6), lines(Vv, PY, 1.6))
    streak = fbm(96, 2, 3); below = (1 - (Vv * PY % 1)) ** 3
    dirt = np.clip(streak - .55, 0, 1) * below * 1.6
    fix = np.clip(1 - np.hypot(np.abs((U * PX + .5) % 1 - .5) * N / PX - 14, np.abs((Vv * PY + .5) % 1 - .5) * N / PY - 14) / 3.5, 0, 1)
    col = rgb((.90, .90, .87)) * (.95 + .05 * tone + .06 * m - .55 * seam - .35 * dirt - .3 * fix)[:, :, None]
    col[:, :, 2] *= 1 - .25 * dirt
    pbr('ceramic', col, .5 - seam + .5 * fix + .04 * m, .28 + .25 * dirt + .1 * (m + .5), 0, 1 - .5 * seam, 2.5)

def tex_pv():
    C = 6
    gap = np.maximum(lines(U, C, 2.2), lines(Vv, C, 2.2)); bus = lines(Vv, C * 3, .8) * (1 - gap)
    finger = lines(U, C * 16, .7) * .25
    tone = rng.random((C, C))[np.floor(Vv * C).astype(int) % C, np.floor(U * C).astype(int) % C]
    col = rgb((.05, .08, .2)) * (.8 + .5 * tone)[:, :, None] * (1 - gap)[:, :, None]
    col = col + rgb((.62, .64, .66)) * (.75 * bus + .2 * finger * (1 - gap) + .5 * gap)[:, :, None]
    pbr('pv', col, .5 - .4 * gap + .2 * bus, .22 + .3 * gap, .15 * (1 - gap) + .9 * gap, None, 2)

def tex_masks():
    n = 64; a = (np.arange(n) + .5) / n - .5
    d = np.hypot(a[None, :], a[:, None])
    dot = np.clip((.13 - d) * n / 1.5, 0, 1)
    save_img('frit', np.dstack([np.ones((n, n, 3)) * .96, dot]), 'PNG')
    # Dark knitted mesh, 1 m tile: 6 mm threads at 62 mm, a rope every 0.5 m. Clear between threads, so it works blended, hashed or cut.
    n = 256; t = np.arange(n); th = (t % 16 < 2) * 1.0; rope = ((t + 3) % 128 < 6) * 1.0
    a = np.maximum(np.maximum(th[None, :], th[:, None]), np.maximum(rope[None, :], rope[:, None]))
    save_img('net', np.dstack([np.ones((n, n, 3)) * np.array([.13, .17, .16]), a]), 'PNG')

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

def make_materials():
    for f in (tex_glulam, tex_alloy, tex_ceramic, tex_concrete, tex_pv, tex_masks, tex_fauna): f()
    # Tile sizes (ts, metres) are the scans' real sizes, so a stone is stone-sized.
    scanned('boards', 'wood_planks_grey', turn=True, even=.5, gain=1.3)
    scanned('corten', 'rust_coarse_01', even=.7, gain=.92)
    scanned('soil', 'forest_leaves_03', gain=.85)
    scanned('drystone', 'rustic_stone_wall_02', even=.6, sat=.75, gain=.84)
    scanned('slate', 'grey_roof_tiles_02', gain=.72)
    material('timber_glulam', 'glulam', ts=1.5)
    material('timber_weathered', 'boards', ts=1.5)
    material('steel_corten', 'corten', ts=2.2)
    material('steel_alloy', 'alloy', ts=2.0)
    material('steel_dark', color=(.045, .05, .055), rough=.45, metal=.85)
    material('ceramic_white', 'ceramic', ts=4.0)
    material('concrete_board', 'concrete', ts=2.0)
    material('concrete_vault', 'concrete', ts=2.0, vcol=True)
    material('soil_top', 'soil', ts=2.3)
    material('stone_drystone', 'drystone', ts=1.5)
    material('stone_slate', 'slate', ts=2.0, two=True)
    material('solar_pv', 'pv', ts=1.0, two=True)
    for g, c, a in (('glass_clear', (.80, .90, .88), .16), ('glass_baffle', (.82, .92, .90), .13),
                    ('glass_dome', (.74, .88, .92), .20), ('glass_vitrine', (.86, .93, .92), .07)):
        material(g, color=c, rough=.04, alpha=a, two=True)
    material('frit_dots', atex='frit', mask=True, rough=.6, ts=.1, two=True)
    material('fabric_net', atex='net', rough=.8, ts=1.0, two=True)
    material('fabric_blanket', color=(.93, .94, .95), rough=.32, metal=.55, two=True)
    for f in ('fur_deer', 'fur_bison', 'feather_crane'): material(f, 'fauna')
    material('emit_status', color=(.2, .5, .35), emit=(.45, 1, .7), estr=4)
    material('emit_warm', color=(.6, .45, .25), emit=(1, .72, .38), estr=4)
    material('emit_banner', color=(.02, .06, .045), rough=.35, emit=(.05, .16, .11), estr=.5)      # preserve.gd letters it
    material('emit_slit', color=(.7, .8, .8), emit=(.75, .95, 1), estr=6)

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

def circ(r=1, n=8, r2=None):
    n = n if n < 8 else max(n, 18)                             # thin rods stay cheap, everything else reads as round
    return [(r * cos(tau * i / n), (r2 or r) * sin(tau * i / n)) for i in range(n)]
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

TILED = {"Subdeck": 2, "Baffle": 2, "StoneWall": 2, "ViaductDeck": 50}         # half length of the pieces that repeat along Z
def bevel(me, cap):
    """Round every hard edge of the solid parts: the bevel follows the local size, so small parts keep their shape.
    The ends of repeating pieces stay square, or every joint would show a notch."""
    bm = bmesh.new(); bm.from_mesh(me); bm.normal_update(); lay = bm.edges.layers.float.new('bevel_weight_edge')
    solid = [not m.name.startswith(('glass_', 'frit', 'fabric', 'emit_', 'garden', 'fur', 'feather')) for m in me.materials]
    end = TILED.get(me.name.split('.')[0], 1e9)
    for e in bm.edges:
        if all(abs(abs(v.co.y) - end) < .06 for v in e.verts): continue
        if len(e.link_faces) != 2 or e.calc_face_angle(0) < radians(40): continue
        if not all(solid[f.material_index] for f in e.link_faces): continue
        near = [o.calc_length() for f in e.link_faces for v in e.verts for o in v.link_edges if o in f.edges and o is not e]
        e[lay] = min(1, .14 * min(near, default=0) / cap)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new('tmp', me); bpy.context.collection.objects.link(ob); bpy.context.view_layer.objects.active = ob
    b = ob.modifiers.new('b', 'BEVEL'); b.limit_method = 'WEIGHT'; b.width = cap; b.segments = 1; b.use_clamp_overlap = True
    bpy.ops.object.modifier_apply(modifier='b')
    a = me.attributes.get('bevel_weight_edge')
    if a: me.attributes.remove(a)
    bpy.data.objects.remove(ob)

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
    if angle < 90: bevel(me, .06); angle = max(angle, 50)
    me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    me.set_sharp_from_angle(angle=radians(angle)); me.update()
    if angle < 90:                                              # flat faces stay flat and the bevels carry the highlight
        ob = bpy.data.objects.new('tmp', me); bpy.context.collection.objects.link(ob); bpy.context.view_layer.objects.active = ob
        w = ob.modifiers.new('w', 'WEIGHTED_NORMAL'); w.keep_sharp = True; bpy.ops.object.modifier_apply(modifier='w'); bpy.data.objects.remove(ob)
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

# ---------------------------------------------------------------- road furniture
CER, COR, ALU, DRK, GLU, BRD, CON = 'ceramic_white', 'steel_corten', 'steel_alloy', 'steel_dark', 'timber_glulam', 'timber_weathered', 'concrete_board'
def soffit_y(x): return -.25 - 1.15 * (1 - (abs(x) / 11.4) ** 2.2)

@obj
def Subdeck():
    # Aerofoil soffit shell, open on top (the game's deck surface closes it).
    xs = [11.25 * cos(pi * i / 18) for i in range(19)]
    sec = [(11.4, 0), (11.4, -.13)] + [(x, soffit_y(x)) for x in xs] + [(-11.4, -.13), (-11.4, 0)]
    grid([[(x, y, z) for x, y in sec] for z in (-2, 2)], CER, close=False, swap=True)
    # Weathering-steel spine box.
    sp = [(-1.75, -1.2), (-1.35, -1.52), (-1.15, -1.6), (1.15, -1.6), (1.35, -1.52), (1.75, -1.2)]
    grid([[(x, y, z) for x, y in sp] for z in (-2, 2)], COR, close=False)
    mk = mark()
    # Tapering glulam rib from spine to deck tip, node plate, service conduit.
    px = [1.72 + 9.4 * i / 9 for i in range(10)]
    sweep([(x, soffit_y(x) + .03, 0) for x in px], [(0, -.17), (1, -.17), (1, .17), (0, .17)], GLU, up=Z,
          scale=[(.15 + .25 * sin(pi * min(1, i / 4.5) / 2) - .3 * max(0, i - 4.5) / 4.5, 1) for i in range(10)])
    box(1.62, -1.36, 0, .1, .44, .5, ALU)
    tube((2.7, soffit_y(2.7) - .09, -2), (2.7, soffit_y(2.7) - .09, 2), .07, ALU, 6, caps=(0, 0))
    box(11.2, -.21, 0, .22, .1, .42, ALU)
    mirror(mk, 0)
    return emit('Subdeck')

@obj
def Baffle():
    # +X deck edge: origin on the edge line, road is towards -X.
    kerb = [(0, 0), (0, .28), (-.06, .34), (-.30, .34), (-.36, .26), (-.36, 0)]
    grid([[(x, y, z) for x, y in kerb] for z in (-2, 2)], CER)
    prof = [(-.16 - .55 * t ** 2.2, .34 + 1.4 * t) for t in (i / 6 for i in range(7))]
    grid([[(x, y, z) for x, y in prof] for z in (-2, 2)], 'glass_baffle', close=False, orient=False, swap=True)
    grid([[(x - .008, y, z) for x, y in prof[1:]] for z in (-2, 2)], 'frit_dots', close=False, orient=False, swap=True)
    for z in (-1, 1):
        sweep([(x + .055, y, z) for x, y in prof], rect(.09, .045), ALU, up=Z, scale=[(1 - .5 * i / 6, 1) for i in range(7)])
        box(-.10, .37, z, .2, .06, .12, DRK)
    tube((prof[-1][0], prof[-1][1], -2), (prof[-1][0], prof[-1][1], 2), .028, ALU, 6, caps=(0, 0))
    beam((-.16, .355, -2), (-.16, .355, 2), .05, .03, DRK, caps=(0, 0))
    face([(-.331, .32, -.25), (-.359, .283, -.25), (-.359, .283, .25), (-.331, .32, .25)], 'emit_status')
    return emit('Baffle')

@obj
def PylonCap():
    # Wishbone: two ceramic arms from a 2.2 m round socket at y=-8 up to bearing pads under the soffit.
    arm = cr([(0, -8, 1.1, 1.1), (.12, -7, 1.02, 1.1), (.85, -5.8, .86, 1.04), (2.3, -4.45, .7, .94),
              (4.2, -3.05, .56, .84), (5.7, -1.98, .47, .76), (6.5, -1.3, .4, .7)], 3)
    mk = mark()
    sweep([(p[0], p[1], 0) for p in arm], circ(1, 14), CER, up=Z, scale=[(p[2], p[3]) for p in arm])
    box(6.6, -1.06, 0, 1.3, .12, 1.5, ALU)
    box(6.6, -1.2, 0, .9, .18, 1.1, DRK)
    tube((6.1, -1.55, 0), (.2, -2.05, 0), .04, DRK, 6)
    mirror(mk, 0)
    tube((0, -5.5, 0), (0, -1.78, 0), .3, COR, 10, r2=.2)
    box(0, -1.69, 0, 3.0, .18, 1.5, ALU)
    lathe([(1.1, -8), (1.19, -8), (1.19, -7.45), (1.14, -7.38), (1.1, -7.38)], COR, 28, caps=(0, 0))
    lathe([(1.1, -7.36), (1.135, -7.36), (1.135, -7.29), (1.1, -7.29)], 'emit_status', 28, caps=(0, 0))
    for i in range(12):
        a = tau * i / 12; d = Vector((cos(a), 0, sin(a)))
        tube(d * 1.18 + Vector((0, -7.72, 0)), d * 1.23 + Vector((0, -7.72, 0)), .045, ALU, 6, caps=(0, 1))
    return emit('PylonCap', 50)

@obj
def PylonShaft():
    # Unit segment: top at y=0 (r 1.1, meets the cap socket), bottom at y=-1 (r 0.8). Scale in Y.
    lathe([(1.1, 0), (.8, -1)], CER, 40, caps=(0, 0), uvk=(36, 1))
    return emit('PylonShaft')

@obj
def PylonFoot():
    # Origin on the ground; the shaft (r 0.8) plugs into the collar, its bottom anywhere in y 0..1.2.
    lathe([(.8, 1.3), (.9, 1.3), (.93, 1.22), (.9, .55), (1.0, .34), (1.32, .26), (1.36, .2), (1.36, .1), (1.2, .04), (.5, .04)], COR, 24, caps=(0, 0))
    lathe([(.94, 1.0), (.965, 1.0), (.965, .93), (.94, .93)], 'emit_status', 24, caps=(0, 0))
    bolts((0, .26, 0), 1.2, 12, ALU, .04, .05)
    mk = mark()
    tube((.95, .75, 0), (2.3, -3, 0), .085, ALU, 6)
    tube((.9, .82, 0), (1.12, .52, 0), .14, DRK, 6)
    spin(mk, 5)
    mk = mark()
    tube((1.95, -.3, 0), (1.95, .34, 0), .022, DRK, 5)
    tube((1.95, .34, 0), (1.95, .40, 0), .034, 'emit_status', 5)
    xform(mk, RY(.26)); spin(mk, 12)
    return emit('PylonFoot')

@obj
def Gate():
    mk = mark()
    for z in (-1, 1):
        # Twin tapered glulam legs leaning together, on a weathering-steel outrigger off the deck edge.
        sweep([(13.25, .1, 1.7 * z), (13.05, 6.5, 1.15 * z), (12.9, 12.9, .62 * z)], rect(.55, .95, .04), GLU, up=X,
              scale=[(1, 1), (.9, .85), (.75, .7)])
        box(13.25, .55, 1.7 * z, .68, 1.0, 1.08, ALU)
        sweep([(11.3, -.75, 1.7 * z), (12.6, -.62, 1.7 * z), (13.95, -.38, 1.7 * z)], rect(1.3, .9, .08), COR, up=Z,
              scale=[(1, 1), (.85, 1), (.55, 1)])
        box(13.25, .02, 1.7 * z, 1.5, .08, 1.5, ALU)
        bolts((13.25, .06, 1.7 * z), .62, 6, DRK, .04, .05)
        # Curved haunch.
        sweep([(9.45 + 3.3 * cos(a), 9.5 + 3.3 * sin(a), .9 * z - .28 * z * sin(a)) for a in (pi / 2 * i / 8 for i in range(9))],
              rect(.3, .42, .03), GLU, up=Z, scale=[(1 + .5 * abs(i - 4) / 4, 1) for i in range(9)])
        tube((12.98, 3.2, 1.5 * z + .5 * z), (12.98, 3.6, 1.42 * z + .5 * z), .05, 'emit_status', 6)
    for a, b in (((13.2, 1.2, -1.55), (13.0, 6.3, 1.1)), ((13.2, 1.2, 1.55), (13.0, 6.3, -1.1)),
                 ((13.02, 6.7, -1.1), (12.92, 12.0, .7)), ((13.02, 6.7, 1.1), (12.92, 12.0, -.7))):
        tube(a, b, .028, DRK, 5)
    box(12.9, 12.75, 0, .7, 1.3, 1.9, ALU)
    for y in (12.35, 13.15):
        for z in (-.75, .75): tube((12.52, y, z), (12.5, y, z), .05, DRK, 6)
    tube((13.6, -.2, 1.7), (13.6, -.2, -1.7), .12, COR, 8)
    mirror(mk, 0)
    # Twin cambered beams with spacer blocks and alloy flashing.
    xs = [-12.9 + 25.8 * i / 16 for i in range(17)]
    def by(x): return 12.75 + 1.1 * (1 - (x / 12.9) ** 2)
    for z in (-.62, .62):
        sweep([(x, by(x), z) for x in xs], rect(1.05, .42, .03), GLU, up=Z)
        sweep([(x, by(x) + .545, z) for x in xs], rect(.03, .5), ALU, up=Z)
    for x in (-9, -6, -3, 0, 3, 6, 9): box(x, by(x), 0, .5, .8, .84, GLU)
    # Banner in an alloy frame, hung on rods; timing bar below.
    box(0, 10.85, 0, 16.4, 2.5, .1, ALU)
    for s in (-1, 1): face([(-8 * s, 9.75, .055 * s), (8 * s, 9.75, .055 * s), (8 * s, 11.95, .055 * s), (-8 * s, 11.95, .055 * s)], 'emit_banner')
    for x in (-7.5, -2.5, 2.5, 7.5): tube((x, 12.1, 0), (x, by(x) - .5, 0), .03, DRK, 5)
    beam((-8.2, 9.45, 0), (8.2, 9.45, 0), .12, .1, DRK)
    for i in range(9): box(-8 + 2 * i, 9.39, 0, .3, .03, .08, 'emit_status')
    return emit('Gate')

@obj
def SensorMast():
    lathe([(.34, 0), (.34, .05), (.2, .08), (.17, .5), (.15, 3.3), (.17, 3.32), (.17, 3.45), (.12, 3.5), (.085, 7.2), (.055, 9.55)], COR, 12, caps=(1, 0))
    lathe([(.171, 3.3), (.18, 3.3), (.18, 3.47), (.171, 3.47)], ALU, 12, caps=(0, 0))
    bolts((0, .05, 0), .27, 6, DRK, .03, .04)
    lathe([(.055, 9.55), (.1, 9.6), (.11, 9.7), (.1, 9.72)], ALU, 10, caps=(0, 0))
    lathe([(.095, 9.72), (.095, 9.9), (.06, 9.98), (0, 10.0)], 'emit_status', 10, caps=(0, 0))
    # Solar leaf on a curved stalk.
    st = cr([(.1, 6.2, 0), (.5, 6.7, 0), (1.0, 6.95, 0)], 3)
    sweep(st, circ(.035, 6), ALU, up=Z)
    M = TR(.95, 6.97, 0) @ RZ(radians(28)) @ RY(0)
    leaf(M, 1.9, .95, ALU, 'solar_pv', .035, 8, cup=.08)
    # Camera pod, anemometer, antenna.
    tube((0, 4.4, 0), (-.5, 4.55, 0), .03, ALU, 6)
    lathe([(0, 4.41), (.09, 4.43), (.11, 4.55), (.09, 4.65), (0, 4.67)], CER, 10, cx=-.55, cz=0)
    tube((-.6, 4.5, 0), (-.68, 4.44, 0), .05, DRK, 8)
    tube((0, 8.5, 0), (0, 8.5, .55), .018, ALU, 5); tube((0, 8.5, .55), (0, 8.72, .55), .014, ALU, 5)
    mk = mark()
    tube((0, 8.72, .55), (.16, 8.72, .55), .008, DRK, 4)
    lathe([(0, 8.68), (.045, 8.7), (.05, 8.74), (0, 8.76)], DRK, 6, cx=.17, cz=.55)
    spin(mk, 3, (0, 0, .55))
    tube((.03, 7.6, -.04), (.05, 9.2, -.3), .008, DRK, 4)
    box(0, 2.0, .19, .22, .34, .1, ALU); box(0, 2.0, .245, .12, .05, .01, 'emit_status')
    return emit('SensorMast')

def leaf(M, L, W, m, top=None, th=.03, n=8, cup=0.0, curl=0.0, tip=.75, inset=.86):
    """Pointed-oval plate: root at origin, length along +X, width along Z, face +Y; cup raises the rims, curl bends the tip."""
    mk = mark(); rows = []; trows = []
    for i in range(n + 1):
        s = i / n; w = W / 2 * sin(pi * min(1, s * .98 + .01)) ** tip * (1 - .25 * s)
        x = L * s; y = curl * s * s * L
        rows.append([(x, y + cup * w * 2 / W * w, -w), (x, y, 0), (x, y + cup * w * 2 / W * w, w), (x, y - th + cup * w * 2 / W * w, w), (x, y - th * 1.6, 0), (x, y - th + cup * w * 2 / W * w, -w)])
        wi = w * inset if 0 < i < n else 0; xi = L * (.5 + (s - .5) * (inset + .06))
        yi = curl * (xi / L) ** 2 * L + .006
        trows.append([(xi, yi + cup * wi * 2 / W * wi * 1.0 + .004, -wi), (xi, yi, 0), (xi, yi + cup * wi * 2 / W * wi + .004, wi)])
    grid(rows, m, caps=(0, 0))
    if top: grid(trows, top, close=False, orient=False)
    xform(mk, M)

@obj
def TunnelRib():
    # Superellipse glulam arch (clear 26 x 13 m, >= 24 x 9 m rectangle) closed by a steel U-girder under the deck.
    def se(a, r): return (r * copysign(abs(cos(a)) ** .5, cos(a)), r * abs(sin(a)) ** .5)
    arch = [(*se(pi * i / 40, 13.5), 0) for i in range(41)]
    sweep(arch, rect(1.0, .5, .04), GLU, up=Z)
    sweep([(*se(pi * i / 40, 12.985), 0) for i in range(1, 40)], rect(.03, .14), 'emit_warm', up=Z)
    for i in (7, 14, 20, 26, 33):
        seg = arch[i - 1:i + 2]; mid = [(Vector(seg[0]) + Vector(seg[1])) / 2, Vector(seg[1]), (Vector(seg[1]) + Vector(seg[2])) / 2]
        sweep([mid[0].lerp(mid[1], .45), mid[1], mid[1].lerp(mid[2], .55)], rect(1.06, .58), ALU, up=Z)
    low = [(13.5, 0, 0), (13.5, -1.2, 0), (13.2, -2.2, 0), (12.3, -2.85, 0), (10.5, -3.1, 0), (-10.5, -3.1, 0), (-12.3, -2.85, 0), (-13.2, -2.2, 0), (-13.5, -1.2, 0), (-13.5, 0, 0)]
    sweep(low, rect(.8, .6, .06), COR, up=Z)
    for s in (-1, 1):
        box(13.5 * s, .1, 0, 1.3, .9, .8, ALU)
        box(12.3 * s, -.35, 0, 1.9, .5, .7, COR)
        for z in (-.3, .3): tube((13.5 * s, .1, z * 1.0), (13.5 * s + .68 * s, .1, z), .05, DRK, 6)
        tube((13.9 * s, .6, .32), (13.9 * s, 8.5, .32), .05, DRK, 6)
    return emit('TunnelRib')

# ---------------------------------------------------------------- landmarks
SOIL, GLS, STN = 'soil_top', 'glass_clear', 'stone_drystone'
def lin(n, a=0.0, b=1.0): return [a + (b - a) * i / n for i in range(n + 1)]
def ball(c, r, m, n=10, k=6, ry=None):
    lathe([(r * sin(pi * j / k), c[1] - (ry or r) * cos(pi * j / k)) for j in range(k + 1)], m, n, cx=c[0], cz=c[2], caps=(0, 0))
def extr_x(poly_zy, x0, x1, m, **kw):
    grid([[(x, y, z) for z, y in poly_zy] for x in (x0, x1)], m, **kw)

@obj
def EcoBridge():
    # Spans X over the road; origin on the deck centreline. Ends (|x| = 35) are meant to be buried in hillside.
    def hw(x): return 11 + 9 * (abs(x) / 35) ** 1.6
    def yu(x): return 11.2 - 17.2 * abs(x / 35) ** 3
    def yt(x): return 13.8 - 3.2 * (x / 35) ** 2
    def yb(x, t): return yu(x) + (yt(x) - .3 - yu(x)) * abs(t) ** 4 * .92
    xs = lin(28, -35, 35); ts = lin(12, -1, 1)
    grid([[(x, yb(x, t), hw(x) * t) for t in ts] for x in xs], CER, close=False, orient=False, flip=True)
    grid([[(x, yt(x) - .55 + .4 * sin(x * .31 + 1) * cos(t * 2.3) * (1 - t * t) + .25 * sin(x * .13 + t * 5) * (1 - t * t), (hw(x) - .2) * t) for t in ts] for x in xs],
         SOIL, close=False, orient=False)
    for s in (-1, 1):
        sweep([(x, yt(x) - .2, s * hw(x)) for x in xs], rect(.5, 1.2, .06), COR, up=Y)
        sweep([(x, yt(x) + 1.15, s * (hw(x) + .12)) for x in xs], rect(.07, 1.5), BRD, up=Y)
        for x in xs[1:-1:2]:
            beam((x, yt(x) + .3, s * (hw(x) + .22)), (x, yt(x) + 2.0, s * (hw(x) + .22)), .1, .1, ALU)
            box(x, yt(x) + 2.03, s * (hw(x) + .22), .12, .05, .12, 'emit_status')
        e = [(35 * s, yb(35, t), hw(35) * t) for t in ts] + [(35 * s, yt(35) - .55, hw(35) * t) for t in reversed(ts)]
        face(e[::-1] if s > 0 else e, CON)
    # Fan of glulam ribs following the hourglass, plus lighter cross ribs.
    for k in range(9):
        t = -.86 + 1.72 * k / 8
        sweep([(x, yb(x, t) + .12, hw(x) * t) for x in xs], [(0, -.24), (1, -.2), (1, .2), (0, .24)], GLU, up=Z,
              scale=[(.75 + .9 * (abs(x) / 35) ** 2, 1) for x in xs])
    for x in xs[2:-2:2]:
        sweep([(x, yb(x, t) + .05, hw(x) * t) for t in lin(12, -.9, .9)], rect(.3, .4), GLU, up=X)
    return emit('EcoBridge')

def airlock(r0, r1, w, h):
    """Vaulted airlock along +Z from z=r0 to z=r1: ceramic skin, glulam portal ribs, glazed door wall."""
    def arch(k, n=12): return [(k * w / 2 * copysign(abs(cos(a)) ** .6, cos(a)), k * h * abs(sin(a)) ** .6) for a in lin(n, 0, pi)]
    grid([[(x, y, z) for x, y in arch(1)] for z in (r0, r1)], CER, caps=(0, 0))
    for z in lin(3, r0 + (r1 - r0) * .35, r1 - .25):
        sweep([(x, y, z) for x, y in arch(1.03)], rect(.5 * w / 12 + .15, .4), GLU, up=Z)
    face([(x, y, r1 - .15) for x, y in arch(.97)], GLS)
    beam((0, 0, r1 - .1), (0, h * .96, r1 - .1), .1, .1, ALU, up=Z)
    beam((-w * .43, h * .62, r1 - .1), (w * .43, h * .62, r1 - .1), .1, .1, ALU)
    for s in (-1, 1): beam((s * w * .25, 0, r1 - .1), (s * w * .25, h * .62, r1 - .1), .08, .08, ALU, up=Z)
    box(0, h * .7, r1 - .02, w * .3, .1, .05, 'emit_status')
    box(0, 0, (r0 + r1) / 2 + 1, w * 1.1, .3, r1 - r0 + 2, CON)

@obj
def Dome_A():
    R, CY, YB = 60.0, 8.0, 3.0
    rb = sqrt(R * R - (YB - CY) ** 2)
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=3, radius=R)
    def P(v):
        p = Vector((v.co.x, v.co.z + CY, v.co.y))
        if p.y < YB: h = rb / max(1e-6, hypot(p.x, p.z)); p = Vector((p.x * h, YB, p.z * h))
        return p
    edges = {}
    for f in bm.faces:
        if f.calc_center_median().z + CY <= YB + 1.5: continue
        face([P(v) for v in f.verts], 'glass_dome')
        for e in f.edges: edges[e.index] = [P(v) for v in e.verts]
    bm.free()
    for a, b in edges.values():
        if (b - a).length < .5: continue
        mid = (a + b) / 2 - Vector((0, CY, 0))
        sweep([a, b], rect(.7, .34), CER, up=mid.normalized().cross(b - a).normalized(), caps=(0, 0))
    lathe([(rb - .9, 3.6), (rb + .5, 3.6), (rb + .9, 3.1), (rb + .9, 2.5), (rb + .55, 2.3), (rb + .75, -1), (rb - .9, -1)], CON, 80, caps=(0, 0))
    lathe([(rb + .92, 3.12), (rb + .98, 3.12), (rb + .98, 2.48), (rb + .92, 2.48)], COR, 80, caps=(0, 0))
    lathe([(rb + .2, 3.62), (rb + .3, 3.78), (rb - .5, 3.78), (rb - .6, 3.62)], ALU, 80, caps=(0, 0))
    grid([[(r * cos(a), .4 + .6 * cos(r * .12 + a * 3) * (r < 50) * (r > 0), r * sin(a)) for a in lin(40, 0, tau)[:-1]] for r in (0, 14, 28, 42, 52, rb - .9)],
         SOIL, caps=(0, 0), orient=False)
    mk = mark()
    # Glulam buttress fin on a concrete shoe, repeated round the ring.
    sweep([(rb + 4.6, -1, 0), (rb + 2.9, 2.6, 0), (rb + 1.0, 6.2, 0), (rb - 1.5, 10.4, 0)], rect(.9, .3, .03), GLU, up=Z, scale=[(1.5, 1), (1.15, 1), (.8, 1), (.4, 1)])
    box(rb + 4.6, -.5, 0, 1.8, 1.2, .9, CON)
    xform(mk, RY(tau / 80)); spin(mk, 40)
    mk = mark()
    box(rb + .85, 1.0, 0, .5, 1.5, 3.2, ALU)
    for i in range(5): box(rb + 1.12, .4 + .3 * i, 0, .1, .06, 3.0, DRK)
    box(rb + 1.0, 2.8, 2.4, .12, .18, .3, 'emit_status')
    xform(mk, RY(tau / 20 + tau / 80)); spin(mk, 10)
    T = CY + R
    lathe([(5.2, T - .5), (5.6, T - .1), (5.2, T + .9), (3.4, T + 1.6), (0, T + 1.9)], ALU, 24, caps=(0, 0))
    lathe([(5.42, T + .2), (5.55, T + .2), (5.55, T + .5), (5.3, T + .5)], DRK, 24, caps=(0, 0))
    tube((0, T + 1.8, 0), (0, T + 5, 0), .12, ALU, 6, r2=.04); ball((0, T + 5.1, 0), .22, 'emit_status', 8, 4)
    airlock(rb - 3, rb + 14, 12, 8.5)
    return emit('Dome_A')

@obj
def Dome_B():
    R, n, K, sy = 20.0, 20, 7, 1.12
    ph = [radians(4 + 74 * j / K) for j in range(K + 1)]
    v = [[Vector((R * cos(p) * cos(tau * (i + .5 * (j % 2)) / n), R * sin(p) * sy, R * cos(p) * sin(tau * (i + .5 * (j % 2)) / n))) for i in range(n)] for j, p in enumerate(ph)]
    def strut(a, b):
        mid = (a + b) / 2; sweep([a, b], rect(.42, .16), GLU, up=mid.normalized().cross(b - a).normalized(), caps=(0, 0))
    for j in range(K):
        for i in range(n):
            a, b = v[j][i], v[j][(i + 1) % n]
            c = v[j + 1][i if j % 2 == 0 else (i + 1) % n]; d = v[j + 1][(i - 1) % n if j % 2 == 0 else i]
            face([a, b, c], 'glass_dome'); face([a, c, d], 'glass_dome')
            strut(a, c); strut(b, c)
            if j in (0, 3): strut(a, b)
    for i in range(n): strut(v[K][i], v[K][(i + 1) % n])
    for j in range(1, K):
        for i in range(n): p = v[j][i]; d = p.normalized(); tube(p - d * .12, p + d * .3, .2, ALU, 6, caps=(0, 1))
    rt = R * cos(ph[K]); yt = R * sin(ph[K]) * sy
    lathe([(rt + .25, yt - .3), (rt + .4, yt + .1), (rt + .1, yt + .9), (rt * .5, yt + 1.5), (0, yt + 1.7)], ALU, n, caps=(0, 0))
    lathe([(rt + .33, yt + .25), (rt + .42, yt + .25), (rt + .36, yt + .5), (rt + .25, yt + .5)], DRK, n, caps=(0, 0))
    ball((0, yt + 1.9, 0), .18, 'emit_status', 8, 4)
    rb = R * cos(ph[0]); y0 = R * sin(ph[0]) * sy
    lathe([(rb - .5, y0 + .25), (rb + .35, y0 + .25), (rb + .5, y0 - .1), (rb + .4, -.6), (rb - .5, -.6)], COR, 40, caps=(0, 0))
    lathe([(rb + .3, y0 + .26), (rb + .3, y0 + .36), (rb - .3, y0 + .36), (rb - .3, y0 + .26)], ALU, 40, caps=(0, 0))
    grid([[(r * cos(a), .3, r * sin(a)) for a in lin(20, 0, tau)[:-1]] for r in (0, rb - .5)], SOIL, caps=(0, 0), orient=False)
    airlock(rb - 1.5, rb + 5, 4.4, 3.4)
    return emit('Dome_B')

def h1(x): return (sin(x * 127.1 + 3.7) * 43758.5453) % 1
def vn(x):
    """Smooth 1-D value noise, 0..1."""
    i = floor(x); f = x - i; f = f * f * (3 - 2 * f); return h1(i) * (1 - f) + h1(i + 1) * f

@obj
def SeedVault():
    # Monolithic board-marked wedge; cars enter the +Z face and drive -Z through a 24.6 x 9.6 m bore. Back, sides and base get buried.
    # A leaning screen wall poured in 4 m lifts (V-grooved pour lines), chamfered arrises, a splayed portal funnel
    # with a weathering-steel throat, and a splayed light slit above it. Weather stains are vertex colour.
    ZB, Y0, HT, CV = -34.0, -14.0, 36.0, 'concrete_vault'
    TH, SH, C = 1.8, 13.6, .4                 # screen thickness, shoulder where the flanks stop, arris chamfer
    FD, FW, FT = 2.5, 14.8, 12.4              # funnel depth, half width and top at the face
    SW, SB, SD, S0, S1, SS = 2.0, .8, 2.4, 15.0, 33.0, 1.4      # slit: face / back half widths, depth, sill, head, splay of sill and head
    LIFT = [-2.4 + 4 * i for i in range(10)]
    def zf(y): return 12 - (y - Y0) * .06
    def xo(y): return 19 - (y - Y0) * .07
    def gd(y): return max(0, .1 - min(abs(y - g) for g in LIFT) * .1 / .12)      # V-groove at every pour line
    def gz(y): return zf(y) - gd(y)
    def ys(y0, y1): return sorted({y0, y1} | {round(g + d, 3) for g in LIFT for d in (-2.3, -1.0, -.12, 0, .12) if y0 < g + d < y1})
    def field(xa, xb, y0, y1, n, stop=False):
        """Tessellated piece of the face; with stop the grooves die out at the xa edge (an opening)."""
        Yr = ys(y0, y1)
        for ya, yb in zip(Yr, Yr[1:]):
            for k in range(n):
                poly([(xa(y) + (xb(y) - xa(y)) * (k + j) / n, y, zf(y) - gd(y) * (not stop or k + j > 0)) for y, j in ((ya, 0), (ya, 1), (yb, 1), (yb, 0))], CV, Z)
    def splay(xf, xb, f0, f1, b0, b1, depth, out):
        """Reveal from the face edge x=xf, y f0..f1 back to x=xb, y b0..b1, following the pour-line grooves at the face."""
        Yr = ys(f0, f1); back = lambda y: b0 + (y - f0) * (b1 - b0) / (f1 - f0)
        for ya, yb in zip(Yr, Yr[1:]):
            poly([(xf, ya, zf(ya)), (xb, back(ya), zf(back(ya)) - depth), (xb, back(yb), zf(back(yb)) - depth), (xf, yb, zf(yb))], CV, out)
    top = HT - .3
    for s in (-1, 1):
        field(lambda y: s * FW, lambda y: s * (xo(y) - C), Y0, FT, 8, True)
        field(lambda y: s * SW, lambda y: s * (xo(y) - C), FT, S0, 22); field(lambda y: s * SW, lambda y: s * (xo(y) - C), S0, S1, 22, True)
        field(lambda y: s * SW, lambda y: s * (xo(y) - C), S1, top, 22)
        Yr = ys(Y0, FT)[:-1] + ys(FT, S0)[:-1] + ys(S0, S1)[:-1] + ys(S1, top)
        xg = lambda y: s * (xo(y) - gd(y))
        for ya, yb in zip(Yr, Yr[1:]):      # arris between face and flank, then the grooved flank: screen end, and the full depth below the shoulder
            poly([(s * (xo(ya) - C), ya, gz(ya)), (xg(ya), ya, zf(ya) - C), (xg(yb), yb, zf(yb) - C), (s * (xo(yb) - C), yb, gz(yb))], CV, (s, 0, 1))
            for u0, u1 in ((0, 1), (1, 2), (2, 3), (3, 4)) if yb <= SH + .01 else ((0, 1),):
                fz = lambda y, u: (zf(y) - C, zf(y) - TH, -4, -19, ZB)[u]
                poly([(xg(ya), ya, fz(ya, u0)), (xg(ya), ya, fz(ya, u1)), (xg(yb), yb, fz(yb, u1)), (xg(yb), yb, fz(yb, u0))], CV, (s, 0, 0))
        splay(s * FW, s * 12.3, Y0, FT, Y0, 9.6, FD, (-s, 0, 1))
        splay(s * SW, s * SB, S0, S1, S0 + SS, S1 - SS, SD, (-s, 0, 1))
        # Flank below the shoulder, shoulder, screen end and its back, body side.
        poly([(s * 15.5, SH, zf(SH) - TH), (s * xo(SH), SH, zf(SH) - TH), (s * xo(SH), SH, ZB), (s * 15.5, SH, ZB)], CV, Y)
        poly([(s * xo(top), top, zf(top) - C), (s * xo(HT), HT, zf(HT) - C), (s * xo(HT), HT, zf(HT) - TH), (s * xo(top), top, zf(top) - TH)], CV, (s, 0, 0))
        poly([(s * 15.5, SH, zf(SH) - TH), (s * xo(SH), SH, zf(SH) - TH), (s * xo(HT), HT, zf(HT) - TH), (s * 15.5, HT, zf(HT) - TH)], CV, -Z)
    field(lambda y: -SW, lambda y: SW, FT, S0, 4); field(lambda y: -SW, lambda y: SW, S1, top, 4)
    xt = xo(HT)
    poly([(-xt + C, top, zf(top)), (xt - C, top, zf(top)), (xt - C, HT, zf(HT) - .3), (-xt + C, HT, zf(HT) - .3)], CV, (0, 1, 1))
    poly([(-xt, HT, zf(HT) - .3), (xt, HT, zf(HT) - .3), (xt, HT, zf(HT) - TH), (-xt, HT, zf(HT) - TH)], CV, Y)
    for s in (-1, 1): poly([(s * (xt - C), top, zf(top)), (s * xt, top, zf(top) - C), (s * xt, HT, zf(HT) - C), (s * (xt - C), HT, zf(HT) - .3)], CV, (s, 1, 1))
    # Body behind the screen: roof falling to the back, sides, back.
    k = (HT - 15) / (zf(HT) - ZB); yr = HT
    for _ in range(8): yr = 15 + (zf(yr) - TH - ZB) * k
    zr = zf(yr) - TH
    poly([(-15.5, yr, zr), (15.5, yr, zr), (15.5, 15, ZB), (-15.5, 15, ZB)], CV, Y)
    poly([(-15.5, yr, zr), (15.5, yr, zr), (15.5, HT, zf(HT) - TH), (-15.5, HT, zf(HT) - TH)], CV, -Z)
    for s in (-1, 1): poly([(s * 15.5, SH, zf(SH) - TH), (s * 15.5, yr, zr), (s * 15.5, 15, ZB), (s * 15.5, SH, ZB)], CV, (s, 0, 0))
    # The back is the bulkhead you see from inside the tunnel, so it stays open where the road runs out.
    for s in (-1, 1): poly([(s * 12.3, Y0, ZB), (s * xo(Y0), Y0, ZB), (s * xo(SH), SH, ZB), (s * 12.3, SH, ZB)], CV, -Z)
    poly([(-12.3, 9.6, ZB), (12.3, 9.6, ZB), (12.3, SH, ZB), (-12.3, SH, ZB)], CV, -Z)
    poly([(-15.5, SH, ZB), (15.5, SH, ZB), (15.5, 15, ZB), (-15.5, 15, ZB)], CV, -Z)
    # Portal: lintel splay, bore walls and ceiling, weathering-steel throat frame, light slots in the reveal.
    zt = lambda y: zf(y) - FD
    poly([(-FW, FT, zf(FT)), (FW, FT, zf(FT)), (12.3, 9.6, zt(9.6)), (-12.3, 9.6, zt(9.6))], CV, (0, -1, 1))
    poly([(-12.3, 9.6, zt(9.6)), (12.3, 9.6, zt(9.6)), (12.3, 9.6, ZB), (-12.3, 9.6, ZB)], CV, -Y)
    for s in (-1, 1):
        poly([(s * 12.3, Y0, zt(Y0)), (s * 12.3, 9.6, zt(9.6)), (s * 12.3, 9.6, ZB), (s * 12.3, Y0, ZB)], CV, (-s, 0, 0))
        beam((s * 12.62, -2.4, zt(-2.4) + .3), (s * 12.62, 9.92, zt(9.92) + .3), .64, .6, COR, up=Z)
        a, b, d = Vector((s * 12.3, 9.6, zt(9.6))), Vector((s * FW, FT, zf(FT))), Vector((0, 1, -.06))
        for t0, t1, m in ((.34, .37, 'emit_warm'), (.37, .40, DRK)):       # a warm slot up the reveal, hooded on the outside
            p0, p1 = a.lerp(b, t0) + Vector((-s * .03, 0, .03)), a.lerp(b, t1) + Vector((-s * .03, 0, .03))
            poly([p0 - d * 9.2, p1 - d * 9.2, p1 - d * (1 - t1) * 0, p0 - d * (1 - t0) * 0], m, (-s, 0, 1))
        for z in range(4, -34, -8): box(s * 12.12, 3.9, z, .36, 11.4, .7, CV)
        box(s * 11.6, 9.5, (ZB + 8) / 2, .3, .08, 8 - ZB, 'emit_warm')
        box(s * 12.2, 1.1, (ZB + 8) / 2, .06, .12, 8 - ZB, 'emit_status')
        # Splayed wing wall stepping down to the terrain, with a chamfered coping.
        f0 = len(F)
        sweep([(s * 19.4, Y0, 10.2), (s * 31, Y0, 15), (s * 42, Y0, 19.5)], [(-.9, 0), (.9, 0), (.62, .985), (.4, 1), (-.4, 1), (-.62, .985)], CV, up=Y, scale=[(1, 25), (1, 20), (1, 15.5)])
        for j in range(f0, len(F)): FU[j] = None       # planar mapping keeps the board marks level
        box(s * (xo(33.6) - .4), HT + .2, zf(33.6) - .4, .4, .4, .4, 'emit_status')
    beam((-12.94, 9.92, zt(9.92) + .3), (12.94, 9.92, zt(9.92) + .3), .6, .64, COR)
    a, b = Vector((0, 9.6, zt(9.6))), Vector((0, FT, zf(FT)))
    for t0, t1, m in ((.34, .37, 'emit_warm'), (.37, .40, DRK)):
        p0, p1 = a.lerp(b, t0) + Vector((0, -.03, .03)), a.lerp(b, t1) + Vector((0, -.03, .03))
        w0, w1 = 12.3 + (FW - 12.3) * t0, 12.3 + (FW - 12.3) * t1
        poly([p0 - X * w0, p0 + X * w0, p1 + X * w1, p1 - X * w1], m, (0, -1, 1))
    for z in range(4, -34, -8): box(0, 9.43, z, 24.6, .36, .7, CV)
    # Light slit: sloped sill and head, glowing back wall crossed by a concrete fin at every pour line.
    zs = lambda y: zf(y) - SD
    poly([(-SW, S0, zf(S0)), (SW, S0, zf(S0)), (SB, S0 + SS, zs(S0 + SS)), (-SB, S0 + SS, zs(S0 + SS))], CV, (0, 1, 1))
    poly([(-SW, S1, zf(S1)), (SW, S1, zf(S1)), (SB, S1 - SS, zs(S1 - SS)), (-SB, S1 - SS, zs(S1 - SS))], CV, (0, -1, 1))
    poly([(-SB, S0 + SS, zs(S0 + SS)), (SB, S0 + SS, zs(S0 + SS)), (SB, S1 - SS, zs(S1 - SS)), (-SB, S1 - SS, zs(S1 - SS))], 'emit_slit', Z)
    for g in LIFT:
        if S0 + SS + 1 < g < S1 - SS - 1: box(0, g, zs(g) + .55, 2.4, .2, 1.1, CV)
    def shade(p, n, m):
        if m != CV: return (1, 1, 1)
        v = .9 + .16 * vn(p.x * .11 + 5) * vn(p.y * .19 + p.z * .07 + 2)          # pour-to-pour tone
        if n.y < -.5: v *= .86
        if n.z < .4 and abs(n.x) < .7: return (v, v, v)
        # Weather faces: dirt hangs in streaks from each pour line and from the parapet, damp creeps up from the ground.
        d = min(g - p.y for g in LIFT + [HT] if g >= p.y - .01); u = p.x if n.z >= .4 else p.z + 40
        st = min(1, max(0, vn(u * 1.3 + 17 * (p.y // 4)) * 2.4 - .75)) * (.5 + .5 * vn(u * .23 + 9))
        k = min(1, (.12 + .88 * st) * .8 * exp(-d / 2.0) + .22 * exp(-d / .25))
        w = min(1, max(0, (2 - p.y) / 9)) * .45
        c = Vector((1, 1, 1)).lerp(Vector((.50, .45, .38)), k); c = c.lerp(Vector((.62, .70, .56)), w)
        return tuple(c * v)
    return emit('SeedVault', 30, shade)

@obj
def Scrubber():
    lathe([(7.2, -1), (7.2, 1.0), (7.0, 1.2), (5.4, 1.2)], CON, 32, caps=(0, 0))
    lathe([(5.4, 1.2), (5.4, 4.6), (5.1, 5.0), (3.3, 5.4)], COR, 32, caps=(0, 0))
    for y in (1.9, 2.8, 3.7): lathe([(5.4, y), (5.54, y + .1), (5.54, y + .4), (5.4, y + .5)], DRK, 32, caps=(0, 0))
    sh = cr([(3.3, 5.2), (2.6, 14), (2.1, 28), (1.75, 45), (1.6, 60), (1.7, 68), (2.5, 73.5), (3.4, 76)], 4)
    lathe([tuple(p) for p in sh], CER, 24, caps=(0, 0))
    def rad(y): return float(np.interp(y, [p[1] for p in sh], [p[0] for p in sh]))
    for y in (16, 28, 40, 52, 64):
        r = rad(y); lathe([(r, y), (r + .08, y + .05), (r + .08, y + .5), (rad(y + .55), y + .55)], ALU, 24, caps=(0, 0))
    for y in (22, 46, 70):
        r = rad(y) + .005; lathe([(r, y), (r + .05, y), (r + .05, y + .12), (r, y + .12)], 'emit_status', 24, caps=(0, 0))
    mk = mark()
    sweep([(6.6, 1.2, 0), (5.2, 6, 0), (3.6, 11, 0), (2.7, 16, 0)], rect(1.0, .35, .04), CER, up=Z, scale=[(1.7, 1), (1.2, 1), (.8, 1), (.35, 1)])
    spin(mk, 6)
    mk = mark()
    sweep(cr([(5.3, 3.4, 0), (7.6, 3.6, 0), (8.7, 2.4, 0), (8.8, -1, 0)], 3), circ(.42, 8), ALU, up=Z)
    lathe([(.43, 3.3), (.52, 3.3), (.52, 3.5), (.43, 3.5)], DRK, 8, cx=0, cz=0, caps=(0, 0))
    xform(mk, RY(tau / 12)); spin(mk, 3)
    # Contactor drum: sixteen louvred air-capture bays between two hoops, propped off the shaft, with a roof up to the exhaust stack.
    for y in (75, 84): lathe([(5.9, y), (6.45, y), (6.45, y + .5), (5.9, y + .5), (5.9, y)], CER, 48, caps=(0, 0))
    lathe([(5.55, 75.2), (5.55, 84.3)], DRK, 48, caps=(0, 0)); lathe([(6.4, 84.5), (5.6, 84.9), (1.6, 85.5)], CER, 48, caps=(0, 0)); lathe([(3.2, 75.4), (5.95, 75.05)], CER, 48, caps=(0, 0))
    mk = mark()
    for j in range(11):
        y = 75.75 + j * .76; poly([(6.3, y, -1.13), (6.3, y, 1.13), (5.75, y + .52, 1.03), (5.75, y + .52, -1.03)], ALU, (1, 1, 0)); poly([(6.3, y, -1.13), (6.3, y, 1.13), (5.75, y + .52, 1.03), (5.75, y + .52, -1.03)], DRK, (-1, -1, 0))
    box(6.1, 79.75, 1.22, .5, 8.5, .12, CER); xform(mk, RY(tau / 32)); spin(mk, 16)
    mk = mark(); tube((rad(68) - .1, 68, 0), (5.95, 75.1, 0), .2, ALU, 10); spin(mk, 8)
    # Service gallery below it, railed.
    lathe([(rad(57) - .1, 56.4), (3.3, 57), (3.3, 57.2), (rad(57) - .1, 57.2)], ALU, 32, caps=(0, 0))
    for y in (57.75, 58.3): lathe([(3.2, y), (3.26, y), (3.26, y + .06), (3.2, y + .06), (3.2, y)], ALU, 32, caps=(0, 0))
    mk = mark(); tube((3.23, 57.2, 0), (3.23, 58.33, 0), .03, ALU, 6); spin(mk, 16)
    lathe([(3.4, 76), (2.2, 75.2), (1.5, 76), (1.4, 84), (1.9, 85.4), (1.9, 86.1), (1.2, 86.8), (0, 86.9)], ALU, 20, caps=(0, 0))
    for y in (78, 80, 82): lathe([(1.46, y), (1.6, y + .1), (1.6, y + .5), (1.44, y + .6)], DRK, 20, caps=(0, 0))
    tube((0, 86.8, 0), (0, 89.6, 0), .16, ALU, 6, r2=.04); ball((0, 89.75, 0), .25, 'emit_status', 8, 4)
    # Service rail and inspection pod.
    mk = mark()
    for dz in (-.25, .25): sweep([(rad(y) + .14, y, dz) for y in range(6, 73, 6)], circ(.05, 5), ALU, up=Z)
    box(rad(34) + .55, 34, 0, .8, 1.7, 1.0, CER); box(rad(34) + .96, 34.2, 0, .02, .7, .7, GLS); box(rad(34) + .55, 34.95, 0, .3, .1, .3, 'emit_status')
    xform(mk, RY(-.9))
    return emit('Scrubber')

@obj
def MistHarvester():
    lathe([(2.3, -.5), (2.3, 1.9), (2.1, 2.4), (1.2, 2.8), (.42, 2.9)], CER, 20, caps=(0, 0))
    lathe([(2.31, .9), (2.37, .9), (2.37, 1.3), (2.31, 1.3)], COR, 20, caps=(0, 0))
    lathe([(.42, 2.8), (.34, 3.2), (.3, 12), (.2, 24), (.12, 29.3)], ALU, 10, caps=(0, 1))
    ball((0, 29.5, 0), .2, 'emit_status', 8, 4); tube((0, 29.6, 0), (0, 30, 0), .03, DRK, 4, r2=.005)
    box(.34, 4.2, 0, .2, .5, .3, CER); box(.45, 4.3, 0, .01, .08, .12, 'emit_status')
    def yt(x): return 27 + .6 * x / 9
    def yb(x): return 6 - .8 * x / 9
    mk = mark()
    tube((.2, 27, 0), (9, yt(9), 0), .13, ALU, 6, r2=.08); tube((.3, 6, 0), (9, yb(9), 0), .14, ALU, 6, r2=.09)
    # Knitted fog net, bellied by the wind, laced to the booms and stiffened by sewn-in battens.
    def net(s, t): x = .7 + 8.2 * s; return (x, yb(x) + .2 + (yt(x) - yb(x) - .3) * t, .7 * sin(pi * s) * sin(pi * t))
    grid([[net(s, t) for t in lin(8)] for s in lin(8)], 'fabric_net', close=False, orient=False)
    for s in (.25, .5, .75): sweep([net(s, t) for t in lin(8)], circ(.035, 4), DRK, up=X)
    for s in (0, 1): sweep([net(s, t) for t in lin(4)], circ(.045, 5), DRK, up=X)
    sweep([(x, yb(x) + .02, 0) for x in (.9, 9)], [(-.2, .1), (-.14, -.06), (0, -.12), (.14, -.06), (.2, .1)], CER, up=Y, caps=(0, 0), orient=False)   # collecting trough
    tube((9, yb(9) - .25, 0), (.5, 4.3, 0), .11, ALU, 6); tube((.5, 4.3, 0), (1.0, 2.75, 0), .06, ALU, 5)
    tube((9, yt(9), 0), (13.5, 0, 0), .04, DRK, 5); box(13.5, .1, 0, .6, .3, .6, CON)
    tube((0, 29.2, 0), (9, yt(9), 0), .03, DRK, 5); tube((0, 11, 0), (9, yb(9), 0), .03, DRK, 5)
    spin(mk, 3)
    return emit('MistHarvester')

@obj
def WindKite():
    # Rigid-wing energy kite, nose towards -Z. Origin at the wing centre.
    sec = [(-.42, 0), (-.36, .05), (-.2, .085), (.05, .08), (.35, .035), (.58, 0), (.3, -.02), (-.1, -.035), (-.36, -.03)]
    xs = lin(16, -6, 6)
    sweep([(x, .25 * (x / 6) ** 2 + .9 * max(0, abs(x) - 5.2) ** 1.5, .3 * (abs(x) / 6) ** 2) for x in xs], sec, CER, up=Y,
          scale=[1.4 - .65 * (abs(x) / 6) ** 1.5 for x in xs])
    fz = [(-1.75, .02), (-1.45, .15), (-.6, .23), (.5, .2), (2.0, .11), (4.7, .05)]
    sweep([(0, -.06, z) for z, r in fz], circ(1, 8), CER, up=Y, scale=[r for z, r in fz])
    sweep([(x, .78, 4.45 + .1 * abs(x)) for x in lin(4, -1.4, 1.4)], sec, CER, up=Y, scale=[.5] * 5)
    sweep([(0, -.05, 4.3), (0, .8, 4.5)], sec, CER, up=X, scale=[.75, .5])
    face([(-2.6, .23, -.3), (-.4, .12, -.34), (-.4, .12, .3), (-2.6, .2, .25)], 'solar_pv'); face([(2.6, .23, -.3), (.4, .12, -.34), (.4, .12, .3), (2.6, .2, .25)], 'solar_pv')
    for x in (-4.4, -2.2, 2.2, 4.4):
        y0 = .25 * (x / 6) ** 2
        box(x, y0, -.1, .05, 1.3, .45, ALU)
        for y in (y0 - .68, y0 + .68):
            sweep([(x, y, -.85), (x, y, -.7), (x, y, .1), (x, y, .35)], circ(1, 8), DRK, up=Y, scale=[.03, .1, .1, .04])
            for b in range(3):
                a = tau * b / 3 + x + y
                beam((x, y, -.76), (x + .58 * cos(a), y + .58 * sin(a), -.76), .1, .014, DRK, up=Z)
    for s in (-1, 1):
        tube((s * 3.2, .02, 0), (0, -2.4, .2), .012, DRK, 4)
        ball((s * 6.0, .93, .3), .06, 'emit_status', 6, 3)
    ball((0, -2.4, .2), .07, ALU, 6, 3); ball((0, .85, 4.75), .05, 'emit_warm', 6, 3)
    return emit('WindKite')

@obj
def SolarPetal():
    lathe([(1.5, -.3), (1.5, .25), (1.35, .4), (.6, .4)], CON, 20, caps=(0, 0))
    lathe([(.6, .4), (.6, 1.3), (.5, 1.5), (.3, 1.6)], COR, 12, caps=(0, 0)); box(0, 1.0, .62, .3, .4, .06, ALU); box(0, 1.0, .655, .14, .05, .01, 'emit_status')
    lathe([(.3, 1.6), (.24, 2.2), (.2, 4.4)], ALU, 10, caps=(0, 0))
    bolts((0, .4, 0), .95, 8, DRK, .04, .05)
    mk = mark()
    for k in range(12):
        leaf(RY(tau * k / 12) @ TR(.5, .03 + .04 * (k % 3), 0) @ RZ(radians(7)), 4.05, 2.5, ALU, 'solar_pv', .05, 7, cup=.03, curl=.012)
    lathe([(0, -.5), (.45, -.42), (.62, -.1), (.6, .12), (.3, .3), (0, .34)], CER, 14, caps=(0, 0))
    lathe([(.62, -.14), (.76, -.12), (.76, .02), (.62, .04)], ALU, 14, caps=(0, 0))
    ball((0, .38, 0), .1, 'emit_status', 8, 4)
    xform(mk, TR(0, 4.85, 0) @ RX(radians(-38)))
    for s in (-1, 1): box(s * .3, 4.45, .05, .08, .7, .4, ALU)
    return emit('SolarPetal')

@obj
def GlacierArray():
    xs = [-10, -6, -2, 2, 6, 10]
    for x in xs:
        tube((x, .15, 3.2), (x, 1.1, 3.0), .07, ALU, 6); tube((x, .15, -3.4), (x, 4.3, -3.0), .07, ALU, 6); tube((x, 1.1, 3.0), (x, 4.3, -3.0), .06, ALU, 6)
        tube((x, .5, 3.1), (x, 2.2, -3.2), .025, DRK, 4); tube((x, 4.3, -3.0), (x, .12, -5.0), .02, DRK, 4); box(x, .1, -5.0, .34, .3, .34, CON)
        for z in (3.2, -3.4): lathe([(.62, -.02), (.66, .05), (.5, .12), (.12, .2), (.1, .32)], CER, 10, cx=x, cz=z, caps=(0, 0))
    for y, z, r in ((1.1, 3.0, .08), (4.3, -3.0, .08), (2.7, 0, .05)): tube((-10.3, y, z), (10.3, y, z), r, ALU, 6)
    for i in range(5):
        x0, x1 = xs[i] + .22, xs[i + 1] - .22
        grid([[(x0 + (x1 - x0) * u, 1.14 + 3.2 * s - .32 * sin(pi * s) - .14 * sin(pi * u) * sin(pi * s), 3.0 - 6 * s) for u in lin(4)] for s in lin(6)],
             'fabric_blanket', close=False, orient=False)
        for s in (.02, .98):
            for u in (.03, .5, .97): tube((x0 + (x1 - x0) * u, 1.12 + 3.2 * s, 3.0 - 6 * s), (x0 + (x1 - x0) * u, 1.16 + 3.2 * s, 3.0 - 6 * s), .06, DRK, 5)
    box(-10.7, 1.0, -3.3, .5, .9, .4, CER); box(-10.7, 1.2, -3.09, .2, .06, .01, 'emit_status'); tube((-10.7, .1, -3.3), (-10.7, .6, -3.3), .04, ALU, 5)
    return emit('GlacierArray')

@obj
def TreeRing():
    # Halo collar: inner radius 3.31 (trunk r 3.0); padded stand-offs stop at r 3.03.
    sweep([(3.56 * cos(a), 0, 3.56 * sin(a)) for a in lin(48, 0, tau)[:-1]], rect(.5, .3, .07), CER, up=Y, closed=True)
    lathe([(3.811, -.05), (3.83, -.05), (3.83, .05), (3.811, .05)], ALU, 48, caps=(0, 0))
    mk = mark()
    tube((3.33, 0, 0), (3.1, 0, 0), .035, ALU, 6); sweep([(3.07, -.22, 0), (3.07, .22, 0)], rect(.3, .07, .02), DRK, up=X)
    box(3.82, 0, .3, .03, .05, .12, 'emit_status')
    spin(mk, 8)
    mk = mark()
    lathe([(0, .14), (.13, .16), (.17, .26), (.13, .38), (0, .42)], CER, 10, cx=3.56, cz=0, caps=(0, 0))
    tube((3.4, .28, 0), (3.34, .27, 0), .05, DRK, 8)
    xform(mk, RY(tau / 16)); spin(mk, 4)
    box(0, 0, 3.58, .36, .36, .58, ALU); box(0, 0, -3.58, .2, .34, .56, ALU); tube((0, -.2, -3.86), (0, .2, -3.86), .03, DRK, 6)
    for a in (2.2, 5.0): leaf(RY(a) @ TR(3.78, .12, 0) @ RZ(radians(22)), .95, .5, ALU, 'solar_pv', .02, 5, cup=.05)
    tube((3.56 * cos(1), .15, 3.56 * sin(1)), (3.6 * cos(1), .85, 3.6 * sin(1)), .012, DRK, 4)
    return emit('TreeRing')

@obj
def CanopyWalk():
    # 20 m span along Z, origin at deck centre. Main cables peak (y 3.55) at z = +-10 where spans meet at a trunk or mast.
    def cab(z): return 1.25 + 2.3 * (z / 10) ** 2
    box(0, -.03, 0, 1.56, .06, 20, BRD)
    for s in (-1, 1):
        beam((s * .8, -.14, -10), (s * .8, -.14, 10), .1, .28, GLU)
        tube((s * .86, 1.1, -10), (s * .86, 1.1, 10), .038, GLU, 6)
        grid([[(s * .86, .02, z), (s * .86, 1.07, z)] for z in (-10, 10)], 'fabric_net', close=False, orient=False)
        sweep([(s * 1.0, cab(z), z) for z in lin(10, -10, 10)], circ(.03, 5), DRK, up=X)
        for z in range(-10, 11, 2):
            beam((s * .86, -.2, z), (s * .86, 1.08, z), .04, .06, ALU, up=Z)
            if cab(z) > 1.3: tube((s * .9, 1.1, z), (s * 1.0, cab(z), z), .012, DRK, 4)
        for z in (-8, -4, 0, 4, 8): box(s * .76, .012, z, .03, .025, .3, 'emit_warm')
    for z in range(-10, 11, 2): beam((-1.02, -.24, z), (1.02, -.24, z), .08, .1, ALU)
    return emit('CanopyWalk')

@obj
def RangerPod():
    CY, n = 7.6, 20
    zs = lin(13, -4, 3.4)
    def ring(z, k=1.0):
        f = max(0, 1 - (abs(z) / 4) ** 2.4); w = 2.1 * f ** .5; h = 1.6 * f ** .55
        return [Vector((k * w * copysign(abs(cos(a)) ** .8, cos(a)), CY + k * h * copysign(abs(sin(a)) ** .8, sin(a)), z)) for a in (tau * i / n for i in range(n))]
    rows = [ring(z) for z in zs]; pid = newpid()
    for j in range(len(rows) - 1):
        for i in range(n):
            sm = sin(tau * (i + .5) / n)
            m = GLS if (-.2 < sm < .55 and (2 <= j < 11)) or (j < 2 and sm > -.2) else 'solar_pv' if (sm > .9 and 4 <= j < 10) else CER if sm >= .55 else BRD
            face([rows[j][i], rows[j][(i + 1) % n], rows[j + 1][(i + 1) % n], rows[j + 1][i]], m, None, pid)
    face(rows[-1], CER, None, pid)
    for z in (zs[2], zs[11]): sweep(ring(z, 1.012), rect(.09, .1), ALU, up=Z, closed=True)
    for z in zs[3:11]: sweep([p for p in ring(z, 1.006)[:4]] , rect(.05, .05), ALU, up=Z); sweep([p for p in ring(z, 1.006)[7:11]], rect(.05, .05), ALU, up=Z)
    box(0, CY - .05, 3.42, .95, 1.5, .08, DRK); box(0, CY + .85, 3.44, .3, .05, .05, 'emit_status')
    # Rear balcony, ladder, stilts.
    box(0, CY - .86, 4.05, 2.4, .08, 1.3, BRD)
    rail = [(-1.2, CY + .2, 3.45), (-1.2, CY + .2, 4.7), (1.2, CY + .2, 4.7), (1.2, CY + .2, 3.45)]
    sweep(rail, circ(.03, 5), ALU, up=Y)
    for p in rail[1:3] + [(-1.2, CY + .2, 4.05), (1.2, CY + .2, 4.05)]: tube((p[0], CY - .82, p[2]), p, .022, ALU, 5)
    for s in (-1, 1): tube((s * .28, 0, 6.2), (s * .28, CY - .8, 4.72), .03, ALU, 5)
    for k in range(1, 18): t = k / 18; beam((-.28, (CY - .8) * t, 6.2 - 1.48 * t), (.28, (CY - .8) * t, 6.2 - 1.48 * t), .03, .03, ALU)
    lathe([(1.15, CY - 1.62), (1.5, CY - 1.5), (1.55, CY - 1.3), (1.2, CY - 1.2)], COR, 16, caps=(0, 0))
    lathe([(1.0, CY - 1.66), (1.15, CY - 1.63), (1.15, CY - 1.6), (1.0, CY - 1.6)], 'emit_status', 16, caps=(0, 0))
    feet = []
    for k in range(3):
        a = tau * k / 3 - pi / 2; top = Vector((1.3 * cos(a), CY - 1.4, 1.3 * sin(a))); ft = Vector((4.4 * cos(a), 0, 4.4 * sin(a)))
        sweep([top, top.lerp(ft, .5), ft], circ(1, 8), COR, up=X, scale=[.16, .21, .11])
        lathe([(.6, -.3), (.6, .08), (.3, .16), (.12, .3)], CON, 10, cx=ft.x, cz=ft.z, caps=(0, 0)); feet.append(top.lerp(ft, .55))
    for k in range(3): tube(feet[k], feet[(k + 1) % 3], .02, DRK, 4)
    tube((0, CY + 1.55, 1.2), (0, CY + 3.0, 1.2), .03, ALU, 5, r2=.012); ball((0, CY + 3.05, 1.2), .06, 'emit_status', 6, 3)
    lathe([(0, CY + 1.5), (.35, CY + 1.56), (.4, CY + 1.7), (0, CY + 1.78)], CER, 10, cx=0, cz=-1.5, caps=(0, 0))
    return emit('RangerPod')

@obj
def ClocheBarn():
    sweep([(0, 0, 0), (0, 1.2, 0)], rect(22, 14, .3), CON, up=Z)
    for i in range(3): box(0, .2 + .4 * i, 7.75 - .3 * i, 5, .4, 1.5 - .6 * i, CON)
    for x in (-8, 8):
        box(x, .6, 7.02, 2.4, .5, .06, COR)
        for k in range(3): box(x, .46 + .14 * k, 7.06, 2.2, .04, .03, DRK)
    box(-4.6, .78, 7.03, 1.3, .5, .04, ALU); box(-4.6, .45, 7.03, .3, .04, .03, 'emit_status')
    W, D, y0, y1, yr = 10.3, 6.3, 1.2, 10.6, 11.9
    c = [(-W, -D), (W, -D), (W, D), (-W, D)]; G = 'glass_vitrine'
    for i in range(4):
        (xa, za), (xb, zb) = c[i], c[(i + 1) % 4]
        face([(xa, y0, za), (xb, y0, zb), (xb, y1, zb), (xa, y1, za)], G)
        beam((xa, y0 + .07, za), (xb, y0 + .07, zb), .14, .14, ALU); beam((xa, y1, za), (xb, y1, zb), .09, .09, ALU)
        beam((xa, y0, za), (xa, y1, za), .1, .1, ALU, up=Z)
    for s in (-1, 1):
        face([(-W, y1, s * D), (W, y1, s * D), (W, yr, 0), (-W, yr, 0)], G)
        face([(s * W, y1, -D), (s * W, y1, D), (s * W, yr, 0)], G)
        for i in range(1, 5):
            x = -W + 2 * W * i / 5
            beam((x, y0, s * D), (x, y1, s * D), .05, .05, ALU, up=Z); beam((x, y1, s * D), (x, yr, 0), .05, .05, ALU, up=X)
            box(x, y1 - .5, s * (D - .1), .08, .08, .08, 'emit_status')
        for j in range(1, 3): z = -D + 2 * D * j / 3; beam((s * W, y0, z), (s * W, y1 + (yr - y1) * (1 - abs(z) / D), z), .05, .05, ALU, up=X)
        beam((s * W, y1, -D), (s * W, yr, 0), .07, .07, ALU, up=X); beam((s * W, y1, D), (s * W, yr, 0), .07, .07, ALU, up=X)
    beam((-W, yr, 0), (W, yr, 0), .1, .18, ALU)
    # The relic: turf slab and a slate-roofed stone barn with lean-to, sagging ridge and chimney.
    sweep([(0, 1.2, 0), (0, 1.46, 0)], rect(17.6, 10.4, .8), SOIL, up=Z)
    B = 1.42
    def wring(y, e): return [(-6 + e, y, -3 + e), (6 - e, y, -3 + e), (6 - e, y, 3 - e), (-6 + e, y, 3 - e)]
    grid([wring(B, 0), wring(3.2, .02), wring(4.9, .08)], STN, caps=(0, 0), swap=True)
    face([(5.92, 4.9, 2.92), (5.92, 4.9, -2.92), (5.92, 7.6, 0)], STN); face([(-5.92, 4.9, -2.92), (-5.92, 4.9, 2.92), (-5.92, 7.6, 0)], STN)
    xr = lin(6, -6.3, 6.3)
    def sag(x): return .14 * sin(pi * (x + 6.3) / 12.6)
    for s in (-1, 1):
        grid([[(x, 4.68 - .3 * sag(x), s * 3.35), (x, 6.2 - .9 * sag(x), s * 1.66), (x, 7.72 - sag(x), 0)] for x in xr], 'stone_slate', close=False, orient=False)
        sweep([(x, 4.6 - .3 * sag(x), s * 3.2) for x in xr], rect(.07, .16), BRD, up=Y)
        for gx in (-6.22, 6.22): beam((gx, 4.74, s * 3.36), (gx, 7.76, 0), .28, .12, STN, up=X)
    sweep([(x, 7.76 - sag(x), 0) for x in xr], rect(.34, .14, .04), STN, up=Y)
    box(5.3, 7.5, 0, .9, 2.6, .8, STN); box(5.3, 8.85, 0, 1.1, .12, 1.0, STN); tube((5.3, 8.9, 0), (5.3, 9.4, 0), .17, COR, 8, r2=.14)
    box(-1.5, B + 1.05, 2.97, 1.2, 2.1, .14, BRD); box(-1.5, B + 2.25, 2.98, 1.8, .28, .2, STN); box(-1.5, B + .04, 3.1, 1.6, .1, .4, STN)
    for x, z, r in ((2.0, 2.95, 0), (4.2, 2.95, 0), (-3.6, -2.95, 0), (1.5, -2.95, 0)):
        box(x, 3.25, z, .8, 1.0, .14, 'emit_warm'); box(x, 3.25, z + .03 * (1 if z > 0 else -1), .05, 1.0, .12, BRD); box(x, 3.25, z + .03 * (1 if z > 0 else -1), .8, .05, .12, BRD)
        box(x, 3.86, z, 1.2, .22, .2, STN); box(x, 2.7, z + .05 * (1 if z > 0 else -1), 1.0, .1, .26, STN)
    box(-5.97, 6.2, 0, .1, .7, .22, DRK)
    grid([[(-8.6, y, -2.1), (-5.95, y, -2.1), (-5.95, y, 2.1), (-8.6, y, 2.1)] for y in (B, 2.75)], STN, caps=(0, 0), swap=True)
    grid([[(-8.85, 2.62, z), (-5.9, 4.0, z)] for z in (-2.35, 2.35)], 'stone_slate', close=False, orient=False, swap=True)
    box(-8.62, B + .9, .6, .12, 1.8, .9, BRD)
    grid([[(2.2, y, 4.2 + e), (7.4, y, 4.2 + e), (7.4, y, 4.75 - e), (2.2, y, 4.75 - e)] for y, e in ((1.44, 0), (2.4, .05))], STN, caps=(0, 1), swap=True)
    lathe([(.0, 1.46), (.3, 1.46), (.34, 1.75), (.3, 2.1), (.18, 2.16), (.16, 2.3), (0, 2.3)], ALU, 10, cx=-3.2, cz=3.9, caps=(0, 0))
    return emit('ClocheBarn')

@obj
def StoneWall():
    # 4 m run along Z; dry-stone body with batter (buried 0.3 m) and upright cope stones. Tiles end to end.
    r = np.random.default_rng(7); J = r.uniform(-.03, .03, (8, 6, 2))
    sec = [(-.38, -.3), (-.36, .05), (-.3, .55), (-.24, 1.0), (.24, 1.0), (.3, .55), (.36, .05), (.38, -.3)]
    rows = []
    for j in range(9):
        jj = J[j % 8]; rows.append([(x + (jj[i - 1][0] if 0 < i < 7 else 0), y + (jj[i - 1][1] if 0 < i < 7 else 0), -2 + .5 * j) for i, (x, y) in enumerate(sec)])
    grid(rows, STN, close=False)
    z = -2.0; k = 0
    while z < 1.99:
        t = float(r.uniform(.2, .32)); t = min(t, 2 - z); h = float(r.uniform(.2, .32)); a = float(r.uniform(-.22, .22)); mk = mark()
        sweep([(0, 0, -t / 2 + .01), (0, 0, t / 2 - .01)], rect(.5 + float(r.uniform(-.06, .04)), h, .07), STN, up=Y)
        xform(mk, TR(0, .98 + h / 2, z + t / 2) @ RX(a) @ RZ(float(r.uniform(-.06, .06)))); z += t; k += 1
    for zz, y, s in ((-1.3, .5, 1), (.4, .62, -1), (1.5, .4, 1)): box(s * .31, y, zz, .1, .07, .22, STN)
    return emit('StoneWall', 50)

@obj
def Drone_Seeder():
    lathe([(0, -.16), (.2, -.14), (.33, -.03), (.34, .05), (.25, .15), (.1, .19), (0, .2)], CER, 14, caps=(0, 0))
    lathe([(.335, .0), (.352, .0), (.352, .04), (.335, .04)], ALU, 14, caps=(0, 0))
    ball((0, -.3, 0), .21, GLS, 12, 6); ball((0, -.37, 0), .15, SOIL, 8, 4)
    lathe([(.1, -.48), (.09, -.56), (.05, -.62), (.03, -.62)], ALU, 8, caps=(0, 1))
    tube((0, .03, -.3), (0, .03, -.36), .06, DRK, 8); tube((0, .03, -.36), (0, .03, -.366), .035, 'emit_status', 8)
    mk = mark()
    tube((.25, .05, 0), (.72, .1, 0), .035, ALU, 6, r2=.025)
    lathe([(.24, .03), (.275, .05), (.285, .11), (.265, .17), (.245, .16), (.25, .1), (.24, .03)], CER, 16, cx=.72, cz=0, caps=(0, 0))
    tube((.72, .06, 0), (.72, .15, 0), .04, DRK, 6); beam((.48, .08, 0), (.96, .08, 0), .02, .012, DRK)
    for b in range(3):
        a = tau * b / 3 + .3; beam((.72, .13, 0), (.72 + .23 * cos(a), .13, .23 * sin(a)), .05, .008, DRK)
    sweep(cr([(.2, -.1, 0), (.42, -.3, 0), (.5, -.62, 0)], 3), circ(.014, 4), DRK, up=Z); ball((.5, -.63, 0), .03, DRK, 6, 3)
    xform(mk, RY(pi / 4)); spin(mk, 4)
    tube((.05, .19, .1), (.07, .42, .14), .006, DRK, 4); ball((0, .21, 0), .03, 'emit_status', 6, 3)
    face([(-.12, .185, -.02), (.12, .185, -.02), (.1, .17, .16), (-.1, .17, .16)][::-1], 'solar_pv')
    return emit('Drone_Seeder')

# ---------------------------------------------------------------- fauna
# Animals are authored in a sagittal frame (a = forward, y = up, x = side) and face -Z in the file.
# Colour is a side-projected bake into one shared 1k atlas (quadrant per animal + a palette strip).
REG = {'Deer_A': (0, 0, -.95, 1.25, 0, 1.8), 'Deer_B': (1, 0, -.85, 1.1, 0, 1.3), 'Bison_A': (0, 1, -1.5, 1.85, 0, 2.0), 'Crane_A': (1, 1, -.6, .6, 0, 1.3)}
PALC = [(.74, .66, .52), (.07, .06, .05), (.02, .02, .02), (.9, .9, .88), (.7, .1, .08), (.72, .64, .42), (.16, .16, .17), (.42, .28, .17)]
BONE, HOOF, EYE, WHITE, RED, BEAK, SLATE, EAR = range(8)
def uvp(name, p):
    qx, qy, a0, a1, y0, y1 = REG[name]; return (qx * .5 + .01 + .48 * (-p.z - a0) / (a1 - a0), qy * .5 + .01 + .41 * (p.y - y0) / (y1 - y0))
def pal(name, i): return (REG[name][0] * .5 + (i + .5) / 16, REG[name][1] * .5 + .47)
def S(x, a, b): return np.clip((x - a) / (b - a), 0, 1)
def mix(c, d, t): return c * (1 - t[:, :, None]) + rgb(d) * t[:, :, None]

def paint_deer(a, y, doe):
    c = np.ones(a.shape + (3,)) * rgb((.50, .33, .19) if doe else (.44, .27, .15))
    front = S(a, .5 + .25 * S(-y, -.6, -.3), .58 + .25 * S(-y, -.6, -.3)) if doe else 0 * a
    body = S(a, -.66, -.5) * S(-a, -.6, -.45) * (1 - front)
    c = mix(c, (.27, .17, .10), S(y, 1.1, 1.24) * body * .75)
    c = mix(c, (.72, .63, .49), S(-y, -.84, -.72) * S(y, .6, .7) * body)
    c = mix(c, (.45, .35, .25), S(-y, -.68, -.5) * (1 - front))
    c = mix(c, (.80, .73, .58), S(-a, .58, .68) * S(y, .84, .94) * S(-y, -1.16, -1.06) * .9)
    if doe:
        c = mix(c, (.46, .31, .18), front * .6); c = mix(c, (.07, .06, .05), S(a, 1.06, 1.1) * S(-y, -.2, -.1))
    else:
        c = mix(c, (.30, .20, .12), S(a, .3, .44) * S(y, .92, 1.06) * S(-y, -1.6, -1.5))
        c = mix(c, (.50, .37, .25), S(y, 1.5, 1.56) * S(a, .86, .96) * .7)
        c = mix(c, (.07, .06, .05), S(a, 1.075, 1.105) * S(y, 1.3, 1.4))
    return mix(c, (.07, .06, .05), S(-y, -.075, -.055))

def paint_bison(a, y):
    c = np.ones(a.shape + (3,)) * rgb((.30, .20, .12))
    c = mix(c, (.10, .07, .05), S(a, -.1, .3))
    c = mix(c, (.40, .29, .18), S(y, 1.45, 1.8) * S(a, .1, .4) * S(-a, -1.05, -.85) * .9)
    c = mix(c, (.36, .25, .15), S(y, 1.15, 1.45) * S(-a, .1, .5) * .7)
    c = mix(c, (.09, .065, .05), S(-y, -.62, -.45))
    c = mix(c, (.04, .035, .035), S(a, 1.6, 1.7))
    return mix(c, (.05, .045, .04), S(-y, -.085, -.06))

def paint_crane(a, y):
    c = np.ones(a.shape + (3,)) * rgb((.50, .51, .54))
    c = mix(c, (.60, .61, .63), S(-y, -.68, -.6) * S(y, .5, .58))
    c = mix(c, (.22, .22, .24), S(-a, .16, .26))
    ac = np.interp(y, [.84, .9, 1.0, 1.08, 1.13], [.22, .3, .32, .27, .27])
    neck = S(y, .86, .92)
    c = mix(c, (.06, .06, .07), neck); c = mix(c, (.92, .92, .9), neck * S(-(a - ac), -.004, .012) * S(y, .96, 1.0))
    c = mix(c, (.72, .1, .08), S(y, 1.158, 1.168) * S(-a, -.31, -.29))
    c = mix(c, (.72, .64, .42), S(a, .345, .36) * S(y, 1.05, 1.08))
    return mix(c, (.13, .13, .13), S(-y, -.6, -.56))

PAINT = {'Deer_A': lambda a, y: paint_deer(a, y, False), 'Deer_B': lambda a, y: paint_deer(a / .86, y / .86, True), 'Bison_A': paint_bison, 'Crane_A': paint_crane}
def tex_fauna():
    h = N // 2; img = np.zeros((N, N, 3)); fur = .55 * fbm(200, 200, 2) + .45 * fbm(40, 220, 3); clump = fbm(14, 14, 4)   # fine speckle plus hair lying along the body
    l = (np.arange(h) + .5) / N
    for name, (qx, qy, a0, a1, y0, y1) in REG.items():
        a = (a0 + (l - .01) / .48 * (a1 - a0))[None, :] * np.ones((h, 1)); y = (y0 + (l - .01) / .41 * (y1 - y0))[:, None] * np.ones((1, h))
        sl = (slice(qy * h, (qy + 1) * h), slice(qx * h, (qx + 1) * h))
        img[sl] = PAINT[name](a, y) * (.84 + .32 * fur[sl][:, :, None]) * (.9 + .2 * clump[sl][:, :, None])
        for i, cc in enumerate(PALC): img[qy * h + int(.44 * N):(qy + 1) * h, qx * h + i * N // 16:qx * h + (i + 1) * N // 16] = cc
    # Coat relief: short strands lying back along the body, in clumps; swatches stay smooth.
    pile = .55 * fbm(130, 420, 2) + .45 * fbm(70, 90, 3); pile[(Vv % .5) > .43] = .5
    pbr('fauna', img * (.88 + .24 * pile)[:, :, None], pile, .92, 0.0, .8 + .2 * pile, 1.3)

def a3(a, y, x=0.0): return Vector((x, y, -a))
def limb(st, m='x', n=10, side=0.0, k=3):
    """Elliptical loft through stations (a, y, r_sagittal[, r_side]) in the sagittal plane at x=side."""
    P = cr(st, k) if k > 1 else [np.array(p, float) for p in st]
    sweep([a3(p[0], p[1], side) for p in P], circ(1, n), m, up=X, scale=[(p[2], p[3] if len(p) > 3 else p[2]) for p in P])
def branch(pts, r0, r1, n=5):
    P = cr(pts, 3); k = len(P) - 1
    for s in (-1, 1): sweep([a3(p[0], p[1], s * p[2]) for p in P], circ(1, n), 'x', up=Vector((.3, .2, 1)), scale=[r0 + (r1 - r0) * i / k for i in range(k + 1)])
def basis(o, xd, yd):
    x = Vector(xd).normalized(); z = x.cross(Vector(yd)).normalized(); y = z.cross(x)
    M = Matrix((x, y, z)).transposed().to_4x4(); M.translation = Vector(o); return M
def organic(voxel, tris):
    """Fuse the builder's overlapping lofts into one smooth skin (voxel remesh, relax, decimate)."""
    me = bpy.data.meshes.new('tmp'); me.from_pydata([(v.x, -v.z, v.y) for v in V], [], F); clear()
    ob = bpy.data.objects.new('tmp', me); bpy.context.collection.objects.link(ob); bpy.context.view_layer.objects.active = ob
    r = ob.modifiers.new('r', 'REMESH'); r.mode = 'VOXEL'; r.voxel_size = voxel
    s = ob.modifiers.new('s', 'SMOOTH'); s.factor = .5; s.iterations = 6
    for md in list(ob.modifiers): bpy.ops.object.modifier_apply(modifier=md.name)
    d = ob.modifiers.new('d', 'DECIMATE'); d.ratio = min(1, tris / max(1, sum(len(p.vertices) - 2 for p in ob.data.polygons)))
    bpy.ops.object.modifier_apply(modifier='d')
    mv = ob.data.vertices
    for p in ob.data.polygons: face([(mv[i].co.x, mv[i].co.z, -mv[i].co.y) for i in p.vertices], 'x')
    bpy.data.objects.remove(ob)
def finish(name, m, scale, pals):
    """Scale, side-project UVs, then point palette-coloured ranges (f0, f1, index) at their swatch."""
    xform((0, 0), Matrix.Scale(scale, 4))
    for j in range(len(F)): FM[j] = m; FU[j] = [uvp(name, V[i]) for i in F[j]]
    for f0, f1, i in pals:
        for j in range(f0, f1): FU[j] = [pal(name, i)] * len(F[j])
    return emit(name, 180)
def leg(st, side, off=0.0, n=8):
    top = st[0][1]; limb([(a + off * (1 - y / top), y, *r) for a, y, *r in st], 'x', n, side, 1)

def deer(name, doe):
    limb([(-.74, 1.04, .06, .05), (-.66, 1.02, .21, .16), (-.45, 1.0, .27, .21), (-.1, .96, .255, .21), (.22, .94, .30, .215), (.45, .97, .29, .19), (.62, 1.03, .19, .13), (.7, 1.05, .08, .06)], n=12)
    offs = {(1, 1): .1, (1, -1): -.06, (-1, 1): -.05, (-1, -1): .07} if doe else {(1, 1): .03, (1, -1): -.02, (-1, 1): .05, (-1, -1): -.04}
    for s in (-1, 1):
        limb([(.43, 1.0, .13, .07), (.41 + offs[1, s] * .2, .84, .1, .06), (.4 + offs[1, s] * .3, .7, .06, .045)], side=s * .12, n=8)
        limb([(-.4, 1.02, .2, .09), (-.46 + offs[-1, s] * .2, .86, .15, .08), (-.51 + offs[-1, s] * .3, .7, .075, .05)], side=s * .13, n=8)
    limb([(-.7, 1.12, .045, .035), (-.78, 1.02, .035, .03), (-.81, .92, .014, .014)], n=6)
    if doe:
        limb([(.37, .97, .22, .15), (.65, .82, .125, .095), (.84, .54, .09, .075), (.91, .32, .082, .068)])
        limb([(.87, .4, .085, .07), (.93, .3, .09, .074), (1.0, .19, .066, .055), (1.06, .11, .045, .04), (1.09, .07, .03, .03)])
    else:
        limb([(.36, .98, .24, .17), (.56, 1.2, .18, .125), (.70, 1.4, .135, .10), (.79, 1.57, .11, .09)])
        limb([(.74, 1.62, .095, .08), (.84, 1.64, .105, .085), (.96, 1.60, .078, .066), (1.06, 1.55, .052, .046), (1.12, 1.525, .034, .034)])
    organic(.014, 3200)
    for s in (-1, 1):
        leg([(.41, .86, .085, .048), (.4, .72, .068, .05), (.41, .44, .04), (.41, .39, .036), (.41, .14, .023), (.415, .085, .03), (.44, .0, .036)], s * .12, offs[1, s])
        leg([(-.47, .87, .12, .062), (-.5, .74, .1, .062), (-.66, .52, .044), (-.68, .47, .039), (-.63, .14, .024), (-.62, .085, .03), (-.59, .0, .036)], s * .13, offs[-1, s])
    pals = []; f0 = len(F)
    if doe: eye, er, ed = (.94, .33), (.87, .43), (-.75, .5)
    else:
        eye, er, ed = (.88, 1.67), (.76, 1.7), (-.4, .65)
        for pts, r0, r1 in (([(.80, 1.72, .06), (.72, 1.9, .2), (.60, 2.12, .31), (.60, 2.32, .33), (.70, 2.48, .27)], .028, .011),
                            ([(.79, 1.76, .08), (.92, 1.8, .13), (1.0, 1.9, .15)], .02, .005), ([(.76, 1.84, .15), (.86, 1.9, .22), (.91, 2.02, .25)], .018, .005),
                            ([(.62, 2.08, .3), (.76, 2.14, .36), (.82, 2.27, .37)], .018, .005), ([(.61, 2.3, .33), (.54, 2.42, .38), (.52, 2.54, .37)], .016, .005),
                            ([(.66, 2.42, .3), (.76, 2.5, .2), (.80, 2.6, .16)], .015, .005)):
            branch(pts, r0, r1)
        pals.append((f0, len(F), BONE))
    f0 = len(F)
    for s in (-1, 1): ball(a3(eye[0], eye[1], s * .076), .017, 'x', 6, 4)
    pals.append((f0, len(F), EYE)); f0 = len(F)
    for s in (-1, 1): leaf(basis(a3(er[0], er[1], s * .08), (s * .75, ed[1], -ed[0]), (0, .3, -1)), .2, .11, 'x', None, .012, 4, cup=.25 * s)
    pals.append((f0, len(F), EAR))
    return finish(name, 'fur_deer', .86 if doe else 1.0, pals)
@obj
def Deer_A(): return deer('Deer_A', False)
@obj
def Deer_B(): return deer('Deer_B', True)

@obj
def Bison_A():
    limb([(-1.25, 1.2, .1, .08), (-1.12, 1.15, .33, .27), (-.75, 1.12, .40, .33), (-.2, 1.08, .45, .39), (.3, 1.14, .57, .43), (.68, 1.25, .66, .42), (.95, 1.2, .58, .38), (1.15, 1.05, .42, .33), (1.25, .98, .2, .18)], n=14)
    limb([(1.05, 1.02, .38, .3), (1.32, .9, .36, .29), (1.52, .74, .27, .22), (1.66, .6, .17, .16), (1.72, .54, .1, .1)], n=12)
    limb([(1.2, 1.22, .2, .24), (1.4, 1.1, .2, .25), (1.52, .94, .12, .18)], n=10)
    limb([(1.3, .7, .15, .11), (1.42, .5, .12, .09), (1.45, .36, .04, .04)], n=8)
    for s in (-1, 1):
        limb([(.72, .95, .24, .14), (.74, .65, .19, .13), (.75, .42, .12, .1)], side=s * .25, n=8)
        limb([(-.75, 1.0, .26, .14), (-.84, .78, .19, .11), (-.9, .6, .1, .08)], side=s * .23, n=8)
    organic(.02, 4600)
    for i, p in enumerate(V):   # woolly forequarters: displace along a rough body normal
        a = -p.z
        if a > -.1 and p.y > .45:
            nrm = Vector((p.x, p.y - 1.1, 0)); k = min(1, (a + .1) / .4)
            if nrm.length > 1e-3: V[i] = p + nrm.normalized() * .017 * k * (sin(29 * a + 2 * sin(31 * p.y)) * cos(33 * p.y + 27 * p.x) + .6 * sin(61 * a + 47 * p.x))
    for s in (-1, 1):
        leg([(.745, .64, .15, .105), (.75, .45, .128, .106), (.75, .32, .062), (.75, .27, .058), (.75, .11, .048), (.755, .08, .06), (.78, 0, .072)], s * .25, .04 * s)
        leg([(-.85, .76, .15, .09), (-.9, .62, .115, .088), (-1.02, .46, .06), (-1.03, .41, .055), (-.98, .12, .045), (-.975, .08, .058), (-.95, 0, .068)], s * .23, -.05 * s)
    r = np.random.default_rng(5)                                # hanging locks: cape, beard, chaps
    for i in range(420):
        s = 1 if i % 2 else -1; a, y = float(r.uniform(.2, 1.3)), float(r.uniform(.72, 1.55)); x = .43 * sqrt(max(.05, 1 - ((y - 1.12) / .68) ** 2)) * (1 - .25 * S(a, .9, 1.3))
        if i >= 340: a, y, x = float(r.uniform(1.22, 1.5)), float(r.uniform(.5, .75)), float(r.uniform(0, .12))
        l = float(r.uniform(.1, .26)); w = float(r.uniform(.014, .03))
        sweep([a3(a, y, s * (x - .03)), a3(a - .02, y - l * .5, s * (x + .02)), a3(a - .05, y - l, s * (x + .01))], circ(1, 4), 'x', up=X, scale=[(w, w * .6), (w * .8, w * .5), (.004, .004)], caps=(0, 0))
    limb([(-1.24, 1.32, .04), (-1.34, 1.15, .03), (-1.36, .85, .024), (-1.35, .72, .05), (-1.34, .6, .01)], n=6)
    pals = []; f0 = len(F)
    branch([(1.3, 1.16, .22), (1.32, 1.2, .38), (1.34, 1.34, .45), (1.33, 1.47, .41)], .055, .01, 6)
    pals.append((f0, len(F), HOOF)); f0 = len(F)
    for s in (-1, 1): ball(a3(1.5, .95, s * .235), .022, 'x', 6, 4)
    pals.append((f0, len(F), EYE))
    return finish('Bison_A', 'fur_bison', 1.0, pals)

@obj
def Crane_A():
    limb([(-.34, .69, .025, .025), (-.25, .71, .10, .08), (-.05, .73, .15, .115), (.12, .76, .13, .10), (.22, .80, .08, .07), (.27, .83, .04, .04)], n=14, k=4)
    limb([(.2, .8, .05), (.3, .9, .035), (.32, 1.0, .028), (.27, 1.08, .026), (.27, 1.13, .03)], n=10, k=4)
    limb([(.25, 1.14, .03), (.3, 1.152, .034), (.36, 1.14, .02)], n=10, k=4)
    for s in (-1, 1):
        leg([(-.02, .64, .022), (-.05, .5, .013), (-.07, .33, .012), (-.072, .31, .016), (-.03, .04, .009), (-.02, .012, .011)], s * .05, .04 * s, 6)
    pals = []; f0 = len(F)
    for s in (-1, 1):
        fx = -.02 + .04 * s
        for d in ((.1, 0), (.085, .05), (.085, -.05), (-.035, 0)): tube(a3(fx, .012, s * .05), a3(fx + d[0], .006, s * .05 + d[1]), .007, 'x', 4, r2=.003)
    for i in range(7):
        sx = (i - 3) * .03
        leaf(basis(a3(-.16, .8 - .01 * abs(i - 3), sx), (sx * .8, -.5 - .1 * abs(i - 3), .8), (1 if i >= 3 else -1, .25, 0)), .36 - .03 * abs(i - 3), .2, 'x', None, .012, 4, cup=.25, curl=-.3)
    pals.append((f0, len(F), SLATE)); f0 = len(F)
    tube(a3(.35, 1.142), a3(.5, 1.118), .014, 'x', 6, r2=.003); pals.append((f0, len(F), BEAK)); f0 = len(F)
    for s in (-1, 1): ball(a3(.305, 1.156, s * .03), .007, 'x', 5, 3)
    pals.append((f0, len(F), EYE))
    return finish('Crane_A', 'feather_crane', 1.0, pals)


# --- EXPORT ---
make_materials()
for fn in OBJECTS:
    if not ONLY or fn.__name__ in ONLY: fn()
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format='GLB', export_yup=True, export_apply=True,
                          export_image_format='AUTO', export_vertex_color='MATERIAL', export_cameras=False, export_lights=False, export_animations=False)
def strip_colors(path, keep):
    """The exporter writes COLOR_0 on every primitive of a coloured mesh; keep it only where the material uses it,
    so Godot does not flag the shared materials (corten, emitters) as vertex-coloured."""
    import json, struct
    d = open(path, 'rb').read(); n = struct.unpack_from('<I', d, 12)[0]; j = json.loads(d[20:20 + n]); rest = d[20 + n:]
    for m in j['meshes']:
        for p in m['primitives']:
            if j['materials'][p['material']]['name'] not in keep: p['attributes'].pop('COLOR_0', None)
    js = json.dumps(j, separators=(',', ':')).encode(); js += b' ' * (-len(js) % 4)
    open(path, 'wb').write(struct.pack('<4sII', b'glTF', 2, 20 + len(js) + len(rest)) + struct.pack('<I4s', len(js), b'JSON') + js + rest)
strip_colors(os.path.abspath(OUT), {'concrete_vault'})
shutil.rmtree(TEX, ignore_errors=True)
for k, v in STATS.items(): print(f'TRIS {k:16s} {v}')
print('GLB', os.path.abspath(OUT), os.path.getsize(os.path.abspath(OUT)) // 1024, 'KiB')
