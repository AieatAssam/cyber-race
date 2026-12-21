"""THE DROWNED COAST asset kit -> ocean/ocean_kit.glb (metres, Y-up, road along -Z, origin at road level or the foot).

Run from the project root:  blender -b --factory-startup --python tools/ocean_kit.py
Dev knobs (env): ONLY=Name1,Name2 builds a subset, OUT=path redirects the GLB, RENDER=dir writes a review still per object.

Original designs: sea-wall highway sections, tidal turbines, wave buoys, the dive tunnel and its portal, seabed glass tube,
saddles and launch-shaft rings, kelp cards, corals and reef rock, drowned old-world towers and a broken overpass,
hydrothermal chimneys, a whale and fish, and the Halcyon floating arcology (terraces, spire, solar sails, garden
pontoons, crown ring, ring-road pylons and rails). All textures are synthesised with numpy (512 px).
Geometry helpers are copied from tools/preserve_tech.py (house style of tools/moon_kit.py).
Material prefixes drive Godot (ocean.gd _adopt): glass_ (alpha), emit_ (emission), bio_ (pulsing bioluminescence,
bio.gdshader), kelp_ (alpha-cut swaying cards), everything else plain PBR.
"""
import bpy, bmesh, os, shutil, sys, tempfile
import numpy as np
from math import *
from mathutils import Vector, Matrix

bpy.ops.wm.read_factory_settings(use_empty=True)
ONLY = set(filter(None, os.environ.get('ONLY', '').split(',')))
OUT = os.environ.get('OUT', 'ocean/ocean_kit.glb')
TEX = tempfile.mkdtemp(prefix='ocean_tex_')
rng = np.random.default_rng(2062)
N = 512
Y = Vector((0, 1, 0)); X = Vector((1, 0, 0)); Z = Vector((0, 0, 1))

# ---------------------------------------------------------------- textures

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

U = (np.arange(N) / N)[None, :] * np.ones((N, 1))
Vv = (np.arange(N) / N)[:, None] * np.ones((1, N))

def tex_ceramic():
    # Large white ceramic panels, staggered seams, faint weathering streaks.
    pid = (np.floor(U * 4) + 4 * np.floor(Vv * 8 + .5 * (np.floor(U * 4) % 2))).astype(int) % 64
    tone = rng.random(64)[pid]; m = fbm(6, 6, 4) - .5
    seam = np.maximum(lines(U, 4, 1.2), lines((Vv * 8 + .5 * (np.floor(U * 4) % 2)) / 8, 8, 1.2))
    streak = np.clip(fbm(64, 2, 3) - .55, 0, 1) * 1.2
    col = rgb((.88, .89, .88)) * (.94 + .06 * tone + .05 * m - .35 * seam - .12 * streak)[:, :, None]
    pbr('ceramic', col, .5 - seam * .6, .38 + .15 * streak, 0.0, 1 - .4 * seam)

def tex_mirror():
    # Curtain wall: mirrored glazing between dark mullions, floor slabs every 4 m (tile 8 m).
    mull = np.maximum(lines(U, 6, 1.8), lines(Vv, 2, 2.4))
    slab = lines(Vv, 2, 7) * (1 - lines(Vv, 2, 2.4))
    tone = rng.random(12)[(np.floor(U * 6) + 6 * np.floor(Vv * 2)).astype(int) % 12]
    col = rgb((.62, .70, .78)) * (.9 + .12 * tone)[:, :, None] * (1 - .75 * mull)[:, :, None] * (1 - .35 * slab)[:, :, None]
    pbr('mirror', col, .5 + .3 * mull, .06 + .5 * mull + .3 * slab, 1.0 - .8 * mull - .5 * slab, 1 - .3 * mull)

def tex_garden():
    # Vertical gardens: planted bays on terrace ledges, dark mullions every 4 m (tile 8 m).
    leaf = fbm(48, 48, 4); clump = fbm(10, 10, 3)
    ledge = lines(Vv, 2, 6); post = lines(U, 2, 3)
    g = rgb((.16, .30, .10)) * (.55 + .9 * leaf)[:, :, None] + rgb((.18, .12, .02)) * np.clip(clump - .6, 0, 1)[:, :, None] * 2
    col = g * (1 - ledge - post)[:, :, None].clip(0, 1) + rgb((.75, .76, .74)) * np.maximum(ledge, post)[:, :, None]
    pbr('garden', col, leaf * (1 - ledge), .8 - .4 * ledge, 0.0, .7 + .3 * leaf)

def tex_steel():
    # Stainless rocket skin: brushed rings, weld seams every 1.8 m, heat tint low down.
    brush = fbm(2, 160, 3); ring = lines(Vv, 4, 1.0); seam = lines(U, 3, .8)
    col = rgb((.74, .75, .77)) * (.92 + .1 * brush - .2 * ring - .12 * seam)[:, :, None]
    pbr('steel', col, .5 - .3 * ring, .22 + .1 * brush + .2 * ring, .95, 1 - .3 * ring)

def tex_concrete():
    m = fbm(8, 8, 5); joint = np.maximum(lines(U, 4, 1.5), lines(Vv, 4, 1.5))
    col = rgb((.60, .60, .58)) * (.85 + .25 * m - .3 * joint)[:, :, None]
    pbr('concrete', col, m - joint, .85, 0.0, 1 - .3 * joint)

def tex_tiles():
    # Black hexagon-ish heat tiles (staggered squares at this range).
    off = .5 * (np.floor(Vv * 24) % 2)
    t = np.maximum(lines(U + off / 24, 24, .9), lines(Vv, 24, .9))
    col = rgb((.06, .065, .07)) * (1 + .3 * fbm(16, 16, 3) - .5 * t)[:, :, None]
    pbr('tiles', col, .5 - t, .6, .1, 1 - .4 * t)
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


dust = None

def disc(c, r, m, n=16, axis='Y', h=.1, caps=(1, 1)):
    c = Vector(c); d = {'Y': Y, 'X': X, 'Z': Z}[axis] * h / 2
    tube(c - d, c + d, r, m, n, up=Z if axis == 'Y' else Y, caps=caps)

def sphere(c, r, m, n=16, k=8):
    lathe([(r * sin(pi * i / k) + 1e-4 * (i in (0, k)), c[1] - r * cos(pi * i / k)) for i in range(k + 1)], m, n, cx=c[0], cz=c[2])

def collar(y, r0, r1, h, m, n=24, cx=0.0, cz=0.0):
    """A flat ring (annulus with thickness) around a vertical axis."""
    lathe([(r0, y), (r1, y), (r1, y + h), (r0, y + h), (r0, y)], m, n, cx=cx, cz=cz, caps=(0, 0))

def beacon(p, r=2.5):
    sphere(p, r, EB, 8, 4)


# ---------------------------------------------------------------- ocean textures
def tex_seawall():
    # Wet poured concrete: lift lines every 1.5 m, rust weeps, a weed and barnacle band low down (tile 12 m).
    m = fbm(8, 8, 5); lift = lines(Vv, 8, 1.4); weep = np.clip(fbm(48, 2, 3) - .5, 0, 1) * 2
    col = rgb((.40, .42, .42)) * (.8 + .35 * m - .25 * lift)[:, :, None] - rgb((.05, .08, .1)) * weep[:, :, None]
    pbr('seawall', col, m - lift * .5, .55 + .3 * m, 0.0, 1 - .3 * lift)

def tex_ruin():
    # Drowned tower facade: window grid, broken panes, algae creeping from below (tile 12 m, 4 x 3 bays).
    wx = lines(U, 4, 6); wy = lines(Vv, 3, 9)
    frame = np.maximum(wx, wy); cell = (np.floor(U * 4) + 4 * np.floor(Vv * 3)).astype(int)
    broken = (rng.random(12)[cell % 12] < .35)
    pane = np.where(broken, .02, .1 + .1 * fbm(16, 16, 3))
    alg = fbm(10, 10, 4)
    col = rgb((.30, .33, .30)) * frame[:, :, None] + rgb((.08, .14, .15)) * (pane * (1 - frame))[:, :, None] * 4
    col = col * (1 - .4 * alg)[:, :, None] + rgb((.08, .16, .08)) * (alg * .6)[:, :, None]
    pbr('ruin', col, frame * .6 + alg * .2, .7 - .4 * (1 - frame) * (1 - broken), 0.0, .6 + .4 * frame)

def tex_kelp():
    # Two kelp fronds per card: wavy stipe and blades, alpha cut-out, PNG.
    W = N; img = np.zeros((W, W, 4))
    y = np.arange(W)[:, None] / W; x = np.arange(W)[None, :] / W
    for cx, ph in ((.3, 0.), (.7, 2.)):
        stem = cx + .04 * np.sin(y * 14 + ph)
        blade = .09 * (.6 + .4 * np.sin(y * 31 + ph * 3)) * (1 - y * .3)
        d = np.abs(x - stem)
        a = np.clip((blade - d) / .01, 0, 1) * (y < .98)
        vein = np.clip(1 - d / .006, 0, 1)
        tone = .7 + .3 * fbm(8, 32, 3)
        c = np.dstack([.30 * tone + .2 * vein, .32 * tone + .15 * vein, .08 * tone + .02 * vein])
        img[:, :, :3] = np.where(a[:, :, None] > img[:, :, 3:4], c, img[:, :, :3]); img[:, :, 3] = np.maximum(img[:, :, 3], a)
    save_img('kelp_a', img, fmt='PNG')

def tex_sail():
    cells = np.maximum(lines(U, 16, 1.), lines(Vv, 16, 1.))
    col = rgb((.10, .22, .45)) * (1 - .6 * cells)[:, :, None] + rgb((.8, .85, .9)) * cells[:, :, None] * .5
    pbr('sail', col, .5 - cells * .3, .2 + .3 * cells, .6, 1.)

def tex_whale():
    m = fbm(6, 18, 5); sc = np.clip(fbm(40, 40, 3) - .62, 0, 1) * 3
    col = rgb((.17, .21, .25)) * (.8 + .4 * m)[:, :, None] + rgb((.5, .5, .48)) * sc[:, :, None]
    pbr('whale', col, m, .6, 0.0, 1.)

def make_materials():
    for f in (tex_ceramic, tex_mirror, tex_garden, tex_steel, tex_concrete, tex_seawall, tex_ruin, tex_kelp, tex_sail, tex_whale): f()
    material('concrete_wall', 'seawall', ts=12.0)
    material('metal_white', 'ceramic', ts=12.0)
    material('metal_mirror', 'mirror', ts=8.0)
    material('garden_wall', 'garden', ts=8.0)
    material('metal_steel', 'steel', ts=6.0)
    material('concrete_pad', 'concrete', ts=16.0)
    material('ruin_facade', 'ruin', ts=12.0)
    material('solar_sail', 'sail', ts=10.0)
    material('whale_skin', 'whale', ts=8.0)
    material('metal_dark', color=(.06, .07, .08), rough=.4, metal=.8)
    material('metal_frame', color=(.55, .58, .6), rough=.45, metal=.7)
    material('paint_hazard', color=(.9, .55, .05), rough=.5)
    material('rock_reef', color=(.32, .28, .24), rough=.9)
    material('fish_silver', color=(.7, .75, .8), rough=.25, metal=.8)
    material('foliage', color=(.12, .35, .1), rough=.8)
    material('glass_tube', color=(.55, .85, .9), rough=.03, alpha=.1)
    material('glass_band', color=(.4, .6, .7), rough=.05, alpha=.4)
    material('emit_cyan', color=(.3, 1, .95), emit=(.3, 1, .95), estr=12)
    material('emit_white', color=(1, .97, .9), emit=(1, .96, .9), estr=10)
    material('emit_dive', color=(.3, 1, .95), emit=(.3, 1, .95), estr=8)
    material('emit_blink', color=(1, .2, .1), emit=(1, .1, .04), estr=30)
    material('emit_lava', color=(1, .4, .1), emit=(1, .35, .08), estr=18)
    material('emit_amber', color=(1, .7, .3), emit=(1, .65, .25), estr=8)
    material('bio_coral', color=(.9, .35, .3), rough=.7)
    material('bio_fan', color=(.55, .2, .7), rough=.7)
    material('bio_glow', color=(.2, .9, .9), rough=.5)
    material('bio_moss', color=(.1, .3, .25), rough=.8)
    material('kelp_stipe', color=(.16, .15, .04), rough=.7)
    material('kelp_frond', atex='kelp_a', mask=True, two=True, rough=.7)

CW, MW, MM, GW, MS, CP, RF = 'concrete_wall', 'metal_white', 'metal_mirror', 'garden_wall', 'metal_steel', 'concrete_pad', 'ruin_facade'
MD, FR, HZ, RR, GT, GB = 'metal_dark', 'metal_frame', 'paint_hazard', 'rock_reef', 'glass_tube', 'glass_band'
EC, EW, EB, EL, EA = 'emit_cyan', 'emit_white', 'emit_blink', 'emit_lava', 'emit_amber'
BC, BF, BG, BM, KF, KS = 'bio_coral', 'bio_fan', 'bio_glow', 'bio_moss', 'kelp_frond', 'kelp_stipe'

def slab(sec, z0, z1, m, caps=(0, 0)):
    """Extrude a closed (x, y) section between z0 and z1 (a straight wall segment)."""
    grid([[(x, y, z0) for x, y in sec], [(x, y, z1) for x, y in sec]], m, True, caps)

def blob(c, r, m, n=10, k=6, seed=0, rough=.3, flat=1.0):
    """A lumpy rock: a sphere with value-noise radius."""
    r_ = np.random.default_rng(seed); amp = r_.random((k + 1, n)) * rough
    rows = []
    for i in range(k + 1):
        th = pi * i / k; row = []
        for j in range(n):
            ph = tau * j / n; rr = r * (1 + amp[i, j] - rough * .5) * (1 if 0 < i < k else .02)
            row.append((c[0] + rr * sin(th) * cos(ph), c[1] - r * cos(th) * flat, c[2] + rr * sin(th) * sin(ph)))
        rows.append(row)
    grid(rows, m, True, (0, 0))

def ellipse(rx, ry, n, cy=0.0, a0=0.0, a1=tau):
    full = abs(a1 - a0 - tau) < 1e-6; k = n if full else n + 1
    return [(rx * cos(a0 + (a1 - a0) * i / n), cy + ry * sin(a0 + (a1 - a0) * i / n)) for i in range(k)]

# ---------------------------------------------------------------- storm surface
@obj
def SeaWall():
    # 12 m of the colossal wall: deck at 0, parapets, a recurved wave-return face to seaward (+x),
    # terraced landward face, both falling 46 m to the sea floor.
    sec = [(-13.6, -.05), (13.6, -.05), (13.6, -1.6), (15.5, -2.2), (17.2, -4.5), (17.0, -8.), (15.6, -12.), (16.6, -20.),
           (19.5, -30.), (24., -46.), (-24., -46.), (-21., -34.), (-18., -34.), (-18., -22.), (-15.5, -22.), (-15.5, -10.), (-13.6, -10.)]
    slab(sec, 6, -6, CW)
    for sx in (-1, 1):
        # Low kerb and a glass storm screen, so the sea shows past the deck edge.
        slab([(sx * 12.1, 0), (sx * 13.6, 0), (sx * 13.6, .35), (sx * 12.3, .35)], 6, -6, CW)
        slab([(sx * 12.75, .35), (sx * 12.95, .35), (sx * 12.95, 1.3), (sx * 12.75, 1.3)], 6, -6, GB)
        slab([(sx * 12.7, 1.3), (sx * 13.0, 1.3), (sx * 13.0, 1.4), (sx * 12.7, 1.4)], 6, -6, EC)
    # Seaward pilaster and gauge light on every section.
    slab([(15.9, -2.4), (17.6, -4.4), (17.4, -26.), (15.7, -26.)], .9, -.9, CW)
    tube((17.8, -3.6, 0), (18.4, -3.6, 0), .25, EA, 6)
    # Drain slot lights in the deck edge.
    box(0, -.02, 0, 22.6, .02, .2, MD)
    return emit('SeaWall', 30)

@obj
def WallLamp():
    tube((0, 1.2, 0), (0, 9.5, 0), .16, FR, 8)
    beam((0, 9.5, 0), (-1.7, 9.9, 0), .18, .22, FR)
    box(-1.6, 9.75, 0, 1.2, .18, .5, EW)
    return emit('WallLamp', 30)

@obj
def TidalTurbine():
    # Stands in the sea at y = -2: wave-cut base, white tower, nacelle with a red beacon. Rotor separate.
    lathe([(9, -30), (9, 0), (6.5, 3), (4.2, 6)], CP, 20, caps=(0, 1))
    collar(1.5, 6.5, 9.2, .6, HZ, 20)
    lathe([(4.2, 6), (2.6, 56)], MW, 16, caps=(0, 0))
    box(0, 58, -1.2, 4.4, 4.4, 9, MW)
    sphere((0, 58, 2.4), 2.4, MW, 12, 6)
    beacon((0, 61, -3), .7)
    for k in range(4): tube((0, 8 + k * 12, 2.5), (0, 8 + k * 12 + .4, 2.5), 2.7, EA, 12)
    return emit('TidalTurbine', 30)

@obj
def TurbineRotor():
    # Three 30 m blades in the XY plane, rotating about Z at the hub.
    sphere((0, 0, .6), 2.0, MW, 12, 6)
    for k in range(3):
        a = tau * k / 3; d = Vector((cos(a), sin(a), 0)); s = Vector((-sin(a), cos(a), 0))
        root = d * 1.6; tip = d * 30
        P = [root - s * 1.4, root + s * 1.4, tip + s * .35, tip - s * .35]
        face([p + Vector((0, 0, .25)) for p in P], MW); face([p - Vector((0, 0, .25)) for p in P[::-1]], MW)
        tube(tip - d * .8, tip, .3, EB, 6)
    return emit('TurbineRotor', 40)

@obj
def WaveBuoy():
    lathe([(0, -1.2), (1.4, -.8), (1.6, .3), (1.1, .8)], HZ, 14, caps=(0, 1))
    tube((0, .8, 0), (0, 4.2, 0), .12, FR, 6)
    box(0, 3.2, 0, 1.4, .9, .08, 'solar_sail')
    sphere((0, 4.5, 0), .3, EB, 8, 4)
    return emit('WaveBuoy', 30)

def vault(w, wall, h, n=14):
    """Half-outline of a bore: upright walls to `wall`, then an elliptical crown to `h` (right to left)."""
    return [(w, -.6)] + ellipse(w, h - wall, n, wall, 0, pi) + [(-w, -.6)]

def liner(sec, z0, z1, m, inward=True):
    """Open strip between z0 and z1, facing into the bore (or out of it)."""
    s = sec if inward else sec[::-1]
    grid([[(x, y, z1) for x, y in s], [(x, y, z0) for x, y in s]], m, False, orient=False)

def rib(outer, inner, z, d, m, face_m=None):
    """A solid frame between two outlines, d deep, centred on z."""
    liner(inner, z - d / 2, z + d / 2, face_m or m)
    for zz, k in ((z + d / 2, 1), (z - d / 2, -1)):
        for i in range(len(outer) - 1):
            q = [(*outer[i], zz), (*outer[i + 1], zz), (*inner[i + 1], zz), (*inner[i], zz)]
            face(q if k > 0 else q[::-1], m)

def bore_floor():
    slab([(-14.2, -.05), (14.2, -.05), (14.2, -3.2), (-14.2, -3.2)], 6, -6, MD)
    for sx in (-1, 1):
        slab([(sx * 11.9, 0), (sx * 13.3, 0), (sx * 13.3, .9), (sx * 12.5, .9)], 6, -6, CP)
        slab([(sx * 12.32, .62), (sx * 12.46, .62), (sx * 12.56, .78), (sx * 12.42, .78)], 6, -6, 'emit_dive')

@obj
def DivePortal():
    # Mouth of the dive tunnel on the crest of the sea wall. Origin at road level, the bore runs
    # towards -z. A raked ceramic hood, splayed cheeks and two breakwater towers.
    inner = vault(13.3, 3.4, 11.)
    for k, (grow, z, m) in enumerate(((0, 0, MW), (1.5, 3.2, MD), (2.4, 6.4, MW), (4.2, 9.6, MD))):
        i_ = vault(13.3 + grow, 3.4, 11. + grow * .8); o = vault(17.2 + grow * 1.25, 3.4, 15. + grow)
        rib(o, i_, z - .1, 3.2, m, 'emit_dive' if k in (0, 2) else MD)
        liner(o, z - 1.7, z + 1.5, m, False)
    # Headwall behind the hood, stepped down to the wave line either side.
    top = vault(17.2, 3.4, 15.)
    for sx in (-1, 1):
        slab([(sx * 16.6, -24), (sx * 30, -24), (sx * 28.5, 4), (sx * 24, 9.5), (sx * 16.6, 12.5)], -1.5, -9, CW, (1, 1))
        mk = mark()
        box(29, -6, -4, 7, 44, 9, CW); box(29, 17.4, -4, 5.4, 3, 7, MW); box(29, 19.2, -4, 7, .6, 9, MD)
        for k in range(5): box(29, 1.2 + k * 3., .62, 4.6, .22, .3, 'emit_dive')
        tube((29, 19.4, -4), (29, 26, -4), .16, FR, 6); sphere((29, 26.2, -4), .35, EB, 8, 4)
        # Storm shutter arm folded back against the tower.
        beam((25.2, 1, 1.2), (21.6, 13, 3.4), .8, 1.1, HZ, c=.2); tube((25.2, 1, 0), (25.2, 1, 2.4), .9, MS, 12)
        if sx < 0: xform(mk, Matrix.Diagonal((-1, 1, 1, 1)))
    slab([(-16.6, 12.), (16.6, 12.), (14, 17.2), (-14, 17.2)], -1.5, -9, CW, (1, 1))
    box(0, 14.6, -1.35, 20, 2.6, .4, MD)
    return emit('DivePortal', 30)

@obj
def DiveTunnel():
    # 12 m of enclosed bore through the wall and under the waves: ribbed ceramic lining, service
    # pipes, a chasing light rail at shoulder height and a pair of crown lights.
    sec = vault(13.3, 3.4, 11.)
    liner(sec, -6, 6, CP)
    out = vault(16., 3.4, 13.6)
    liner(out[1:-1], -6, 6, CW, False)
    slab([(-16., 3.4), (16., 3.4), (18.5, -10), (21., -30), (-21., -30), (-18.5, -10)], 6, -6, CW)
    for z in (-3, 3): rib(vault(13.32, 3.4, 11.02), vault(12.75, 3.4, 10.4), z, .9, MW)
    rib(vault(13.32, 3.4, 11.02), vault(12.95, 3.4, 10.6), 0, .36, MD, 'emit_dive')
    for sx in (-1, 1):
        for y, r in ((4.7, .26), (5.35, .16), (5.75, .16)):
            x = 13.3 * sqrt(max(0, 1 - ((y - 3.4) / 7.6) ** 2)) - .45
            tube((sx * x, y, 6), (sx * x, y, -6), r, MS if r > .2 else HZ, 8, caps=(0, 0))
        slab([(sx * 13.32, 1.5), (sx * 13.05, 1.5), (sx * 13.05, 2.9), (sx * 13.32, 2.9)], 2.4, -2.4, MD, (1, 1))
        slab([(sx * 13.06, 2.02), (sx * 12.96, 2.02), (sx * 12.96, 2.38), (sx * 13.06, 2.38)], 6, -6, 'emit_dive')
        slab([(sx * 3.1, 10.72), (sx * 3.7, 10.68), (sx * 3.66, 10.5), (sx * 3.14, 10.54)], 1.9, -1.9, EW, (1, 1))
    bore_floor()
    return emit('DiveTunnel', 30)

@obj
def DiveWindow():
    # Last stretch of the bore: the lining opens into tall bays, so the sea arrives in flashes.
    sec = vault(13.6, 3.4, 11.); n = len(sec)
    glass = [p for p in sec if p[1] >= 1.]
    liner(glass, -6, 6, GT); liner(glass, -6, 6, GT, False)
    for z in (-6, 0, 6): rib(vault(14.6, 3.4, 12.), vault(12.9, 3.4, 10.3), z * .87, 1.5, MW, 'emit_dive' if z == 0 else MD)
    for z in (-6, 0, 6): liner(vault(14.6, 3.4, 12.), z * .87 - .75, z * .87 + .75, MW, False)
    for sx in (-1, 1):
        slab([(sx * 13.0, -.6), (sx * 14.4, -.6), (sx * 14.4, 1.6), (sx * 13.0, 1.6)], 6, -6, CP)
        slab([(sx * 12.97, 1.0), (sx * 13.05, 1.0), (sx * 13.05, 1.3), (sx * 12.97, 1.3)], 6, -6, 'emit_dive')
        beam((sx * 7.4, 10.0, 6), (sx * 7.4, 10.0, -6), .5, .5, MW)
    bore_floor()
    return emit('DiveWindow', 30)

# ---------------------------------------------------------------- the deep
@obj
def Tube():
    # 12 m of seabed tube: glass vault over a dark hull, a lit rib, floor light lines.
    up = ellipse(13.6, 10., 20, 1.0, 0, pi)
    grid([[(x, y, 6) for x, y in up], [(x, y, -6) for x, y in up]], GT, False, orient=False)
    grid([[(x, y, -6) for x, y in up[::-1]], [(x, y, 6) for x, y in up[::-1]]], GT, False, orient=False)
    hull = [(-13.6, 1.0), (-12.6, -.6), (-11.6, -1.2), (11.6, -1.2), (12.6, -.6), (13.6, 1.0), (13.9, 1.0), (12.4, -3.2), (-12.4, -3.2), (-13.9, 1.0)]
    slab(hull, 6, -6, MD)
    rib = ellipse(13.9, 10.3, 20, 1.0, 0, pi); rib_i = ellipse(13.4, 9.8, 20, 1.0, 0, pi)
    for z0, z1 in ((.5, -.5),):
        for i in range(len(rib) - 1):
            face([(rib[i][0], rib[i][1], z0), (rib[i + 1][0], rib[i + 1][1], z0), (rib[i + 1][0], rib[i + 1][1], z1), (rib[i][0], rib[i][1], z1)], FR)
            face([(rib_i[i + 1][0], rib_i[i + 1][1], z0), (rib_i[i][0], rib_i[i][1], z0), (rib_i[i][0], rib_i[i][1], z1), (rib_i[i + 1][0], rib_i[i + 1][1], z1)], EC if i in (9, 10) else FR)
    for sx in (-1, 1):
        slab([(sx * 12.2, .05), (sx * 12.5, .05), (sx * 12.5, .25), (sx * 12.2, .25)], 6, -6, EC)
    return emit('Tube', 30)

@obj
def TubeSaddle():
    # Origin at the foot; 10 m tall (scaled to reach the tube).
    lathe([(3.4, 0), (2.6, 1.2), (1.4, 2.5), (1.2, 10)], MD, 10, caps=(0, 1))
    box(0, 10, 0, 18, .8, 2.4, MD)
    tube((0, 4, 1.3), (0, 8, 1.3), .2, EC, 6)
    return emit('TubeSaddle', 30)

@obj
def LiftRing():
    # Launch-shaft accelerator ring round the tube: dark frame, white-hot inner band.
    o = ellipse(18, 14, 28, 1.0); i_ = ellipse(15, 11.6, 28, 1.0)
    for z0, z1, m0, m1 in ((1.2, -1.2, MD, EW),):
        for k in range(len(o)):
            k2 = (k + 1) % len(o)
            face([(o[k][0], o[k][1], z0), (o[k2][0], o[k2][1], z0), (o[k2][0], o[k2][1], z1), (o[k][0], o[k][1], z1)], m0)
            face([(i_[k2][0], i_[k2][1], z0), (i_[k][0], i_[k][1], z0), (i_[k][0], i_[k][1], z1), (i_[k2][0], i_[k2][1], z1)], m1)
            face([(o[k][0], o[k][1], z0), (i_[k][0], i_[k][1], z0), (i_[k2][0], i_[k2][1], z0), (o[k2][0], o[k2][1], z0)], m0)
            face([(o[k2][0], o[k2][1], z1), (i_[k2][0], i_[k2][1], z1), (i_[k][0], i_[k][1], z1), (o[k][0], o[k][1], z1)], m0)
    return emit('LiftRing', 20)

def kelp(name, h, n):
    # Giant kelp: thin wavy stipes hung with long drooping blades, a gas bladder at the root of each
    # third one, thickest in the canopy.
    r_ = np.random.default_rng(len(name) + n)
    for k in range(n):
        a0 = tau * k / n; base = Vector((cos(a0) * 1.2, 0, sin(a0) * 1.2))
        ph = r_.random() * tau; top = h * (.75 + .25 * r_.random())
        at = lambda y: base + Vector((sin(y * .18 + ph) * .5, y, cos(y * .13 + ph) * .4))
        pts = [at(y) for y in np.linspace(0, top, 10)]
        sweep(pts, circ(1, 3), KS, scale=[.07] * 10, caps=(0, 0))
        y, i = 1.5, 0
        while y < top:
            t = y / top; c = at(y); a = ph + i * 2.4 + r_.random() * .7
            out = Vector((cos(a), 0, sin(a))); L = (2.2 + 2.4 * r_.random()) * (.7 + .5 * t); w = L * .17
            s = Vector((-sin(a), 0, cos(a))) * w
            mid = c + out * L * .5 + Y * L * .22; tip = c + out * L * .95 - Y * L * .12
            face([c - s * .5, c + s * .5, mid + s, mid - s], KF, [(0, 0), (1, 0), (1, .5), (0, .5)])
            face([mid - s, mid + s, tip + s * .5, tip - s * .5], KF, [(0, .5), (1, .5), (1, 1), (0, 1)])
            if i % 3 == 0: sphere(c + out * .22, .13, BG, 5, 3)
            y += 1.35 - .6 * t; i += 1
    return emit(name, 80)

@obj
def Kelp_A(): return kelp('Kelp_A', 30, 3)
@obj
def Kelp_B(): return kelp('Kelp_B', 42, 2)

@obj
def Coral_Branch():
    r_ = np.random.default_rng(5)
    def branch(p, d, l, r, depth):
        q = p + d * l; tube(p, q, r, BC, 6, r * .7, caps=(0, 1))
        if depth:
            for _ in range(2):
                nd = (d + Vector(r_.normal(0, .6, 3))).normalized(); nd.y = abs(nd.y) + .3; nd.normalize()
                branch(q, nd, l * .72, r * .7, depth - 1)
        else: sphere(q, r * 1.4, BG, 6, 3)
    for k in range(4): branch(Vector((0, 0, 0)), Vector((cos(k * 1.7) * .4, 1, sin(k * 1.7) * .4)).normalized(), 1.4, .18, 2)
    return emit('Coral_Branch', 50)

@obj
def Coral_Table():
    # Table coral: a stalk under a wide plate with a frilled rim and polyp bumps.
    tube((0, 0, 0), (0, 1.4, 0), .35, BC, 8, .25)
    lathe([(.3, 1.4), (1.6, 1.7), (3.0, 1.85), (3.3, 2.05), (2.9, 2.0), (1.5, 1.9), (0, 1.95)], BC, 20)
    for k in range(18): sphere((cos(k * .35) * (1 + k * .12), 2.0, sin(k * .35) * (1 + k * .12)), .16, BG, 5, 3)
    return emit('Coral_Table', 50)

@obj
def Coral_Tube():
    # Tube sponges: a cluster of open barrels in two colours.
    r_ = np.random.default_rng(14)
    for k in range(9):
        a = r_.random() * tau; d = r_.random() * 1.4; x, z = cos(a) * d, sin(a) * d; h = 1.2 + r_.random() * 2.6
        lathe([(.35, 0), (.45, h * .6), (.55, h), (.42, h), (.3, h * .3)], BF if k % 3 else BC, 9, cx=x, cz=z, caps=(0, 0))
    return emit('Coral_Tube', 50)

@obj
def Coral_Fan():
    pts = [(0, 0)] + [(2.2 * cos(a), 2.2 * sin(a) + .2) for a in np.linspace(.15, pi - .15, 12)]
    face([(x, y, 0) for x, y in pts], BF); face([(x, y, -.04) for x, y in pts[::-1]], BF)
    tube((0, 0, 0), (0, .5, 0), .08, BF, 5)
    return emit('Coral_Fan', 60)

@obj
def Coral_Brain():
    blob((0, .4, 0), 1.2, BC, 12, 6, seed=3, rough=.15, flat=.6)
    for k in range(5): sphere((cos(k * 1.26) * 1.4, .2, sin(k * 1.26) * 1.4), .35, BG, 6, 3)
    return emit('Coral_Brain', 50)

@obj
def Anemone():
    lathe([(.7, 0), (.6, .5), (.75, .7)], BM, 10, caps=(0, 1))
    for k in range(14):
        a = tau * k / 14; d = Vector((cos(a) * .55, 1, sin(a) * .55)).normalized()
        tube(Vector((cos(a) * .5, .7, sin(a) * .5)), Vector((cos(a) * .5, .7, sin(a) * .5)) + d * 1.3, .06, BG, 4, .02)
    return emit('Anemone', 60)

@obj
def ReefRock():
    blob((0, .8, 0), 2.6, RR, 12, 7, seed=11, rough=.45, flat=.55)
    blob((1.8, .5, 1.), 1.3, RR, 8, 5, seed=12, rough=.4, flat=.6)
    for k in range(6): sphere((cos(k) * 2.2, 1.6 + .3 * sin(k * 3), sin(k) * 1.9), .3, BM, 6, 3)
    return emit('ReefRock', 50)

def tower(name, w, d, h, broken, seed, lean_floors=False):
    r_ = np.random.default_rng(seed)
    P = [(-1, -1), (1, -1), (1, 1), (-1, 1)]

    def shell(w, d, y0, top, broken, off=(0, 0), gap=None):
        # Four walls from y0 with a jagged broken crown (each corner stops at its own height).
        # `gap` = (face, y_lo, y_hi): a torn-away stretch of facade showing the floors inside.
        tops = [top - r_.random() * broken for _ in range(4)]
        Q = [(off[0] + x * w / 2, off[1] + z * d / 2) for x, z in P]
        for i in range(4):
            a, b = Q[i], Q[(i + 1) % 4]
            if gap and gap[0] == i:
                face([(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], gap[1], b[1]), (a[0], gap[1], a[1])], RF)
                face([(a[0], gap[2], a[1]), (b[0], gap[2], b[1]), (b[0], tops[(i + 1) % 4], b[1]), (a[0], tops[i], a[1])], RF)
            else:
                face([(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], tops[(i + 1) % 4], b[1]), (a[0], tops[i], a[1])], RF)
        lo = int(y0 / 4) + 1 if gap else int(min(tops) / 4)
        for k in range(lo, int(max(tops) / 4) + 1):
            if gap and k * 4 < gap[1] and k * 4 < min(tops) - 4: continue
            box(off[0], k * 4., off[1], w - .4, .4, d - .4, CP)
        return min(tops)

    # Base shaft with a torn-open stretch of floors, then a setback upper block, broken.
    h0 = h * (.55 + .15 * r_.random())
    g = int(r_.integers(4)); gl = h0 * (.3 + .3 * r_.random())
    top0 = shell(w, d, 0, h0, 3, gap=(g, gl, gl + 12 + 8 * r_.random()))
    ws, ds = w * .62, d * .62
    off = ((r_.random() - .5) * (w - ws) * .8, (r_.random() - .5) * (d - ds) * .8)
    box(0, top0 + .5, 0, w + 1.2, 1., d + 1.2, CP)
    top1 = shell(ws, ds, top0, h, broken, off)
    # A leaning broken spire and a snapped mast.
    sx, sz = off[0], off[1]
    lean = Vector(((r_.random() - .5) * 14, 18 + 10 * r_.random(), (r_.random() - .5) * 10))
    beam((sx, top1, sz), (sx + lean.x, top1 + lean.y, sz + lean.z), 1.1, 1.1, FR)
    tube((sx + lean.x, top1 + lean.y, sz + lean.z), (sx + lean.x * 1.4, top1 + lean.y * 1.25, sz + lean.z * 1.3), .35, FR, 6)
    # Hanging cables and streamers of kelp off the ledges.
    for k in range(9):
        f = int(r_.integers(4)); u = (r_.random() - .5) * .9
        ww, dd, yt, o = (w, d, top0, (0, 0)) if k < 5 else (ws, ds, top1, off)
        x, z = [(ww / 2 + .4, u * dd), (-ww / 2 - .4, u * dd), (u * ww, dd / 2 + .4), (u * ww, -dd / 2 - .4)][f]
        x += o[0]; z += o[1]
        drop = 8 + r_.random() * 18
        if k % 2: tube((x, yt, z), (x * 1.03, yt - drop, z * 1.03), .12, MD, 4)
        else: tube((x, yt, z), (x * 1.02, yt - drop, z * 1.02), .3, KF, 4, .05)
    for k in range(int(h0 / 12)):
        if r_.random() < .4: box(w / 2 + .1, k * 12 + 2, (r_.random() - .5) * d * .6, .2, 2.5, 3, BG)
    # A few windows still lit amber, as if someone never left.
    for k in range(26):
        f = r_.integers(4); y = 2 + r_.integers(max(1, int(top0 / 4) - 1)) * 4.
        u = (r_.random() - .5) * .8
        if f == 0: box(w / 2 + .05, y, u * d, .1, 1.6, 2.2, EA)
        elif f == 1: box(-w / 2 - .05, y, u * d, .1, 1.6, 2.2, EA)
        elif f == 2: box(u * w, y, d / 2 + .05, 2.2, 1.6, .1, EA)
        else: box(u * w, y, -d / 2 - .05, 2.2, 1.6, .1, EA)
    blob((0, 0, 0), max(w, d) * .9, BM, 10, 4, seed=seed, rough=.3, flat=.25)
    return emit(name, 30)

@obj
def Ruin_A(): return tower('Ruin_A', 22, 22, 62, 14, 1)
@obj
def Ruin_B(): return tower('Ruin_B', 16, 30, 46, 10, 2)
@obj
def Ruin_C():
    # A slim office tower with its antenna mast, snapped near the top.
    lathe([(9, 0), (9, 70), (7, 74)], RF, 8, caps=(0, 0))
    for k in range(17): collar(k * 4.2 + 1, 8.6, 9.3, .4, CP, 8)
    tube((0, 74, 0), (2.5, 88, 1.5), .3, FR, 6)
    blob((0, 0, 0), 12, BM, 10, 4, seed=7, rough=.3, flat=.25)
    for k in range(5): sphere((9.2 * cos(k * 1.3), 10 + k * 11, 9.2 * sin(k * 1.3)), .9, BG, 6, 3)
    return emit('Ruin_C', 30)

@obj
def Ruin_D():
    # Old-world setback skyscraper, 118 m: three tiers with mullions and floor bands, a snapped
    # crown with its spire bent over, kelp streaming off the ledges and a few amber windows.
    r_ = np.random.default_rng(9)
    for w, y0, y1 in ((30, 0, 60), (22, 60, 95), (14, 95, 116)):
        box(0, (y0 + y1) / 2, 0, w, y1 - y0, w, RF)
        for k in range(int(y0 / 6) + 1, int(y1 / 6)): box(0, k * 6, 0, w + .5, .5, w + .5, CP)
        for i in range(-int(w / 6), int(w / 6) + 1):
            for sx in (-1, 1):
                box(i * 3, (y0 + y1) / 2, sx * (w / 2 + .25), .45, y1 - y0, .45, CP)
                box(sx * (w / 2 + .25), (y0 + y1) / 2, i * 3, .45, y1 - y0, .45, CP)
        box(0, y1 + .6, 0, w + 1.6, 1.2, w + 1.6, CP)
        for k in range(10):
            a = r_.integers(4); u = (r_.random() - .5) * w * .9
            x, z = [(w / 2 + .6, u), (-w / 2 - .6, u), (u, w / 2 + .6), (u, -w / 2 - .6)][a]
            tube((x, y1, z), (x * 1.02, y1 - 6 - r_.random() * 14, z * 1.02), .25, KF, 4, .05)
        for k in range(14):
            a = r_.integers(4); u = (r_.random() - .5) * w * .8; y = y0 + 3 + r_.integers(int((y1 - y0) / 6) - 1) * 6
            x, z = [(w / 2 + .3, u), (-w / 2 - .3, u), (u, w / 2 + .3), (u, -w / 2 - .3)][a]
            box(x, y, z, 2.4 if a > 1 else .2, 2.2, .2 if a > 1 else 2.4, EA)
    beam((0, 117, 0), (3, 128, 2), .8, .8, FR)
    beam((3, 128, 2), (12, 126, 5), .5, .5, FR)
    blob((0, 0, 0), 26, BM, 12, 4, seed=9, rough=.3, flat=.2)
    for k in range(8): sphere((15.5 * cos(k * .8), 4 + k * 6, 15.5 * sin(k * .8)), 1.4, BG, 6, 3)
    return emit('Ruin_D', 30)

@obj
def Ruin_E():
    # A slim glass-curtain tower snapped at 70 m: steel columns poke out of the break.
    box(0, 34, 0, 16, 68, 16, RF)
    for k in range(17): box(0, k * 4 + 2, 0, 16.6, .4, 16.6, CP)
    for x in (-7.6, -2.5, 2.5, 7.6):
        for z in (-7.6, 7.6):
            beam((x, 68, z), (x + (x * .05), 72 + abs(x) * .6, z), .5, .5, FR)
    face([(-8, 68, -8), (8, 68, -8), (8, 73, -8), (-8, 70, -8)], RF)
    for k in range(6): tube((8.3, 66 - k * 9, -6 + k * 2.4), (8.4, 55 - k * 9, -6 + k * 2.4), .2, KF, 4, .04)
    blob((0, 0, 0), 14, BM, 10, 4, seed=5, rough=.3, flat=.25)
    return emit('Ruin_E', 30)

@obj
def RuinHighway():
    # 80 m of the old coast overpass, snapped at one end, lane paint gone to silt, two piers and a lost car.
    box(0, 9, 0, 24, 1.6, 80, CP)
    box(0, 10.5, -0, .5, 1.2, 80, CP)
    for sx in (-1, 1): box(sx * 11.6, 10.6, 0, .5, 1.4, 80, CP)
    for z in (-24, 24):
        box(0, 4, z, 3, 9, 3, CP)
    box(3, 10.7, 8, 2, 1.4, 4.5, HZ)
    box(-4, 10.6, -12, 2, 1.3, 4.4, 'metal_steel')
    for k in range(8): sphere((-11 + k * 3, 10, 39), .8, BM, 6, 3)
    return emit('RuinHighway', 30)

@obj
def VentChimney():
    blob((0, 1.5, 0), 3.2, RR, 10, 5, seed=21, rough=.4, flat=.5)
    lathe([(2.2, 0), (1.8, 4), (1.4, 6), (1.0, 7), (.6, 7.2)], 'metal_dark', 10, caps=(0, 0))
    lathe([(.6, 7.2), (.9, 6.9), (0, 7.0)], EL, 10, caps=(0, 0))
    for k in range(5): sphere((cos(k * 1.2) * 2, 2 + k * .9, sin(k * 1.2) * 2), .35, EL, 6, 3)
    return emit('VentChimney', 30)

@obj
def Whale():
    # 28 m great whale along -Z: lofted body, flukes, long pectoral fins, pale throat grooves.
    prof = [(0, .2), (1.5, 1.6), (5, 2.6), (10, 2.8), (15, 2.4), (20, 1.5), (24, .7), (27, .35)]
    rows = []
    for z, r in cr(prof, 3):
        rows.append([(r * 1.0 * cos(a), r * .8 * sin(a) - (.25 * r if sin(a) < 0 else 0), -z + 13) for a in np.linspace(0, tau, 14, endpoint=False)])
    grid(rows, 'whale_skin', True)
    for sx in (-1, 1):
        face([(sx * 2.4, -1.2, 5), (sx * 9, -3.5, 1), (sx * 8.5, -3.6, 0), (sx * 2.4, -1.4, 2.5)], 'whale_skin')
        face([(sx * .3, 0, -13.5), (sx * 5.5, .2, -16.5), (sx * 5, .3, -15), (sx * .3, .2, -12.5)], 'whale_skin')
    return emit('Whale', 60)

@obj
def Fish():
    lathe([(0, -.3), (.08, -.15), (.1, .05), (.06, .2), (0, .3)], 'fish_silver', 6)
    xform((0, 0), RX(pi / 2))
    face([(0, 0, .28), (0, .12, .42), (0, -.12, .42)], 'fish_silver')
    return emit('Fish', 60)

# ---------------------------------------------------------------- Halcyon
@obj
def RingPylon():
    # Origin at -12 m (under water); 30 m tall, scaled to the deck. White blade with a cyan seam.
    box(0, 15, 0, 3, 30, 6, MW)
    box(0, 29.6, 0, 22, 1.2, 4, MW)
    box(1.55, 15, 0, .1, 26, .4, EC)
    lathe([(5, -2), (5, 12), (3, 13)], CP, 16, caps=(1, 1))
    return emit('RingPylon', 30)

@obj
def RingRail():
    for sx in (-1, 1):
        slab([(sx * 12.5, 0), (sx * 13.1, 0), (sx * 13.1, .7), (sx * 12.5, .7)], 6, -6, MW)
        slab([(sx * 12.6, .7), (sx * 12.9, .7), (sx * 12.9, 1.5), (sx * 12.6, 1.5)], 6, -6, GB)
        slab([(sx * 12.55, .7), (sx * 13.05, .7), (sx * 13.05, .78), (sx * 12.55, .78)], 6, -6, EC)
    box(0, -1.1, 0, 27, 2, 12, MW)
    return emit('RingRail', 30)

def bough(x, y, z, r, drop=0.):
    """A clump of planting spilling over an edge; `drop` hangs a trailing curtain below it."""
    sphere((x, y, z), r, 'foliage', 7, 4)
    if drop:
        a = atan2(z, x); t = Vector((-sin(a), 0, cos(a))) * r * .8; o = Vector((cos(a), 0, sin(a)))
        c = Vector((x, y, z)) + o * r * .55
        face([c - t, c + t, c + t * .5 - Y * drop, c - t * .6 - Y * drop * .8], 'foliage')

def terraces(levels, r0, step, h, x=0.0, z=0.0, n=24):
    # Every storey: a thin white deck flying out over set-back glazing, slim fins between the
    # bays, a parapet planter and gardens hanging over it.
    r_ = np.random.default_rng(levels * 31 + int(r0)); y = 0.
    for k in range(levels):
        r = r0 - k * step
        lathe([(r - 3.2, y), (r - 3.2, y + h - 1.)], MM, n, cx=x, cz=z, caps=(0, 0))
        lathe([(r - 3.2, y + h - 1.), (r + .9, y + h - .7), (r + 1.1, y + h + .5), (r + .5, y + h + .5), (r - .1, y + h - .1)], MW, n, cx=x, cz=z, caps=(0, 0))
        lathe([(r - .1, y + h - .1), (r - 1.9, y + h + .25)], GW, n, cx=x, cz=z, caps=(0, 0))
        lathe([(r - 1.9, y + h + .25), (r - step - 3.2, y + h)], CP, n, cx=x, cz=z, caps=(0, 0))
        m = int(r * .9)
        for i in range(m):
            a = tau * i / m; c = Vector((x + (r - 2.2) * cos(a), 0, z + (r - 2.2) * sin(a))); o = Vector((cos(a), 0, sin(a))) * .95; t = Vector((-sin(a), 0, cos(a))) * .12
            for q in (t, -t): face([c - o + q + Y * y, c + o + q + Y * y, c + o + q + Y * (y + h - .9), c - o + q + Y * (y + h - .9)][::1 if q is t else -1], MW)
        for i in range(int(r * .55)):
            a = r_.random() * tau; q = r - .3
            bough(x + q * cos(a), y + h + .3, z + q * sin(a), .7 + r_.random() * 1.1, 1.5 + r_.random() * 3. if r_.random() < .6 else 0.)
        y += h
    lathe([(r0 - levels * step + 1, y), (0, y + .8)], CP, n, cx=x, cz=z, caps=(0, 0))
    return y

@obj
def Arcology_T():
    # Stepped white terraces with hanging gardens, a glass core and a sail mast. Origin at sea level.
    lathe([(48, -6), (48, 2), (46, 3)], CP, 24, caps=(0, 0))
    top = terraces(7, 44, 5.4, 9)
    lathe([(8, top), (6, top + 30), (0, top + 34)], GB, 12)
    for k in range(8): beam((8.2 * cos(tau * k / 8), top, 8.2 * sin(tau * k / 8)), (1.2 * cos(tau * k / 8 + .8), top + 36, 1.2 * sin(tau * k / 8 + .8)), .5, .5, MW)
    tube((0, top, 0), (0, top + 60, 0), .5, FR, 6); beacon((0, top + 61, 0), 1.2)
    for k in range(10):
        a = tau * k / 10; sphere((40 * cos(a), 11, 40 * sin(a)), 2.4, 'foliage', 8, 4)
    return emit('Arcology_T', 30)

@obj
def Arcology_Spire():
    lathe([(30, -6), (30, 2), (26, 4)], CP, 20, caps=(0, 0))
    prof = [(22, 0), (16, 40), (13, 90), (10, 140), (5, 190), (0, 230)]
    lathe(prof, MW, 18)
    for k in range(1, 8):
        y = k * 25; r = np.interp(y, [p[1] for p in prof], [p[0] for p in prof])
        collar(y, r, r + 6, 1.6, GW, 18); collar(y - .5, r + 5.5, r + 6.2, .4, EW, 18)
    beacon((0, 232, 0), 2)
    return emit('Arcology_Spire', 30)

@obj
def SolarSail():
    lathe([(10, -3), (10, 1.5), (8, 2)], MW, 14, caps=(0, 1))
    tube((0, 2, 0), (0, 74, 0), .8, MW, 8)
    # Two cambered wing sails of framed cells, raked back from the mast, with a boom and stays.
    for sx in (-1, 1):
        def at(u, v):
            w = (32 - 22 * v ** 1.6) * u
            return Vector((sx * (1.4 + w), 9 + 60 * v - 5 * u * v, -7 * sin(u * pi * .62) - w * .22))
        g = [[at(u, v) for u in np.linspace(0, 1, 7)] for v in np.linspace(0, 1, 11)]
        grid(g, 'solar_sail', False, orient=False); grid([row[::-1] for row in g], 'solar_sail', False, orient=False)
        for v in np.linspace(0, 1, 6):
            for u in (0, .33, .66): beam(at(u, v), at(min(u + .34, 1), v), .28, .5, MW)
        for v in np.linspace(0, .9, 10): beam(at(1, v), at(1, v + .1), .3, .4, MW)
        beam((0, 8, 0), at(1, 0), .7, .9, MD); tube((0, 73, 0), at(1, .45), .07, FR, 3)
    beacon((0, 71, 0), .8)
    return emit('SolarSail', 30)

@obj
def FloatGarden():
    lathe([(34, -3), (34, 1.5), (32, 2)], MW, 6, caps=(1, 1))
    collar(1.2, 33.8, 34.3, .4, EC, 6)
    r_ = np.random.default_rng(9)
    for k in range(22):
        a = r_.random() * tau; r = r_.random() * 26
        x, z = r * cos(a), r * sin(a); hgt = 4 + r_.random() * 6
        tube((x, 2, z), (x, 2 + hgt * .6, z), .25, 'rock_reef', 5)
        sphere((x, 2 + hgt * .75, z), hgt * .35, 'foliage', 8, 4)
    lathe([(9, 2), (9, 7), (0, 10)], GB, 12)
    return emit('FloatGarden', 30)

@obj
def Arcology_Crown():
    # A 260 m ring city on the water: outward-stepping terraces and a lit crown.
    n = 48
    for k in range(6):
        y = k * 10.; ro = 130 - k * 6; ri = 96 + k * 3
        lathe([(ri, y), (ro, y), (ro, y + 10), (ri, y + 10)], MW if k % 2 == 0 else MM, n, caps=(0, 0))
        lathe([(ro, y + 10), (ro - 6, y + 10.8), (ri, y + 10.8)], GW, n, caps=(0, 0))
        collar(y + 8.6, ro - .1, ro + .2, .5, EW, n)
    for k in range(12):
        a = tau * k / 12; tube((110 * cos(a), 60, 110 * sin(a)), (110 * cos(a), 110, 110 * sin(a)), 1.2, MW, 8)
        beacon((110 * cos(a), 111, 110 * sin(a)), 1.2)
    lathe([(132, -4), (132, 1), (128, 1.5)], CP, n, caps=(0, 0))
    return emit('Arcology_Crown', 30)

@obj
def FinishArch():
    for sx in (-1, 1): box(sx * 15, 8, 0, 2.4, 16, 3, MW)
    box(0, 16.5, 0, 32.4, 2, 3, MW)
    box(0, 15.35, 0, 27, .3, 2.2, EC)
    return emit('FinishArch', 30)

@obj
def Hydrofoil():
    # A 14 m Halcyon water taxi riding up on its foils: white hull, glass canopy, cyan strip.
    beam((0, 1.6, 7), (0, 1.6, -7), 3.2, 1.4, MW, c=.4)
    beam((0, 1.6, -7), (0, 1.4, -8.5), 1.6, .8, MW)
    sphere((0, 2.6, .5), 1.5, GB, 12, 6)
    box(0, 1.0, 0, 3.3, .12, 13, EC)
    for z in (-4.5, 4.5):
        for sx in (-1, 1): beam((sx * 1.3, 1., z), (sx * 1.9, -.6, z), .2, .5, MD)
        box(0, -.65, z, 4.4, .1, .8, MD)
    return emit('Hydrofoil', 30)

@obj
def SkyCraft():
    # A small air taxi: pod body, four ducted fans, a white running light.
    sphere((0, 0, 0), 1.6, MW, 14, 7)
    beam((0, 0, -1.4), (0, .1, -3.2), 1.2, .8, MW)
    for sx in (-1, 1):
        for z in (-1.8, 1.8):
            collar(-.2, 1.0, 1.25, .5, MW, 14, cx=sx * 2.6, cz=z)
            beam((sx * 1.2, 0, z * .5), (sx * 2.6, 0, z), .3, .2, MD)
    box(0, -.5, 0, 1.2, .1, 2.6, EC)
    sphere((0, .2, -3.3), .25, EW, 6, 3)
    return emit('SkyCraft', 30)

@obj
def Banner():
    # A tall festival banner on a mast for the Halcyon terraces: amber and cyan cloth.
    tube((0, 0, 0), (0, 14, 0), .12, FR, 6)
    box(0, 13.9, -.9, .1, .1, 1.8, FR)
    face([(0, 13.8, -.1), (0, 13.8, -1.8), (0, 6, -1.6), (0, 6.6, -.1)], HZ)
    face([(0, 13.8, -1.8), (0, 13.8, -.1), (0, 6.6, -.1), (0, 6, -1.6)], HZ)
    box(0, 13.5, -.95, .05, .12, 1.5, EC)
    return emit('Banner', 30)

@obj
def TubeRing():
    # 12 m of the corkscrew tube: a full glass circle (R 14, axis 7.2 m over the road) so the
    # road can roll right round it, one lit rib, longitudinal light lines at 60-degree steps.
    c = ellipse(14., 14., 32, 7.2)
    grid([[(x, y, 6) for x, y in c], [(x, y, -6) for x, y in c]], GT, True, orient=False)
    grid([[(x, y, -6) for x, y in c[::-1]], [(x, y, 6) for x, y in c[::-1]]], GT, True, orient=False)
    ro = ellipse(14.4, 14.4, 32, 7.2); ri = ellipse(13.8, 13.8, 32, 7.2)
    for i in range(32):
        j = (i + 1) % 32
        for z0, z1 in ((.5, -.5),):
            face([(ro[i][0], ro[i][1], z0), (ro[j][0], ro[j][1], z0), (ro[j][0], ro[j][1], z1), (ro[i][0], ro[i][1], z1)], FR)
            face([(ri[j][0], ri[j][1], z0), (ri[i][0], ri[i][1], z0), (ri[i][0], ri[i][1], z1), (ri[j][0], ri[j][1], z1)], EC if i % 16 == 0 else FR)
    for k in range(2):
        a_ = k * pi + .26
        x, y = 13.7 * cos(a_), 7.2 + 13.7 * sin(a_)
        tube((x, y, 6), (x, y, -6), .12, EC, 4)
    return emit('TubeRing', 30)

@obj
def TubeCollar():
    # Pressure bulkhead where the arched tube meets the corkscrew ring: a heavy lit frame that
    # fills everything between the arch (and its hull) and the full circle, so no step shows.
    def inside(x, y):
        return (y >= 1 and (x / 13.6) ** 2 + ((y - 1) / 10.) ** 2 <= 1) or (-3.2 <= y < 1 and abs(x) <= 13.6)
    N = 48; ro = ellipse(15.6, 15.6, N, 7.2); ri = []
    for i in range(N):
        a_ = tau * i / N; r = 0.
        while r < 15.5 and inside(r * cos(a_), 7.2 + r * sin(a_)): r += .05
        r = min(r, 15.5) - .05
        ri.append((r * cos(a_), 7.2 + r * sin(a_)))
    for i in range(N):
        j = (i + 1) % N
        for z in (1.5, -1.5):
            q = [(ro[i][0], ro[i][1], z), (ro[j][0], ro[j][1], z), (ri[j][0], ri[j][1], z), (ri[i][0], ri[i][1], z)]
            face(q if z > 0 else q[::-1], MD)
        face([(ro[i][0], ro[i][1], 1.5), (ro[j][0], ro[j][1], 1.5), (ro[j][0], ro[j][1], -1.5), (ro[i][0], ro[i][1], -1.5)][::-1], MD)
        face([(ri[j][0], ri[j][1], 1.5), (ri[i][0], ri[i][1], 1.5), (ri[i][0], ri[i][1], -1.5), (ri[j][0], ri[j][1], -1.5)][::-1], EC if i % 6 == 0 else MD)
    return emit('TubeCollar', 30)

@obj
def WallBreach():
    # A broken end of the sea wall at the storm gap: jagged deck edge, slumped blocks, rebar.
    # Origin at the break on the road centreline; the intact wall continues toward +z.
    r_ = np.random.default_rng(12)
    for i in range(9):
        x = -13 + i * 3.25; d = 1.5 + r_.random() * 4
        face([(x, -.05, 0), (x + 3.25, -.05, 0), (x + 3.25, -.05 - 2 - r_.random() * 3, d * .3), (x, -.05 - 2.5 - r_.random() * 3, d * .2)], CW)
        blob((x + 1.6, -4 - r_.random() * 6, -2 - r_.random() * 6), 1.5 + r_.random() * 2, CW, 8, 4, seed=i, rough=.4)
        for k in range(2): tube((x + r_.random() * 3, -.3, .2), (x + r_.random() * 3 + (r_.random() - .5), -.5 - r_.random() * 2, -1.5 - r_.random() * 2), .07, MS, 4)
    box(14.5, -6, 1, 3, 10, 2, CW)
    box(-14.5, -8, 1, 3, 12, 2, CW)
    return emit('WallBreach', 30)

@obj
def SeaWallRail():
    # The sea-wall section with the seaward glass screen opened to posts and rails.
    sec = [(-13.6, -.05), (13.6, -.05), (13.6, -1.6), (15.5, -2.2), (17.2, -4.5), (17.0, -8.), (15.6, -12.), (16.6, -20.),
           (19.5, -30.), (24., -46.), (-24., -46.), (-21., -34.), (-18., -34.), (-18., -22.), (-15.5, -22.), (-15.5, -10.), (-13.6, -10.)]
    slab(sec, 6, -6, CW)
    slab([(-12.1, 0), (-13.6, 0), (-13.6, .35), (-12.3, .35)], 6, -6, CW)
    slab([(-12.75, .35), (-12.95, .35), (-12.95, 1.3), (-12.75, 1.3)], 6, -6, GB)
    slab([(-12.7, 1.3), (-13.0, 1.3), (-13.0, 1.4), (-12.7, 1.4)], 6, -6, EC)
    slab([(12.1, 0), (13.6, 0), (13.6, .2), (12.3, .2)], 6, -6, CW)
    for z in (-6, -3, 0, 3):
        box(12.85, .75, z, .14, 1.1, .14, MS)
    for y in (.6, 1.25):
        box(12.85, y, 0, .08, .06, 12, MS)
    slab([(12.75, 1.3), (12.95, 1.3), (12.95, 1.36), (12.75, 1.36)], 6, -6, EC)
    slab([(15.9, -2.4), (17.6, -4.4), (17.4, -26.), (15.7, -26.)], .9, -.9, CW)
    box(0, -.02, 0, 22.6, .02, .2, MD)
    return emit('SeaWallRail', 30)

# ---------------------------------------------------------------- export and review
make_materials()
for fn in OBJECTS:
    if not ONLY or fn.__name__ in ONLY: fn()
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format='GLB', export_yup=True, export_apply=True,
                          export_image_format='AUTO', export_vertex_color='NONE', export_cameras=False, export_lights=False, export_animations=False)
for k, v in STATS.items(): print(f'TRIS {k:16s} {v}')
print('TRIS total', sum(STATS.values()))
print('GLB', os.path.abspath(OUT), os.path.getsize(os.path.abspath(OUT)) // 1024, 'KiB')
if os.environ.get('RENDER'):
    out = os.environ['RENDER']; os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    try: sc.render.engine = 'BLENDER_EEVEE_NEXT'
    except TypeError: sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 640, 640
    sc.world = bpy.data.worlds.new('w'); sc.world.use_nodes = True
    bg = next(n for n in sc.world.node_tree.nodes if n.type == 'BACKGROUND'); bg.inputs[0].default_value = (.55, .68, .85, 1); bg.inputs[1].default_value = .9
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 4; sun.rotation_euler = (radians(50), 0, radians(40)); sc.collection.objects.link(sun)
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam
    obs = [o for o in sc.objects if o.type == 'MESH']
    for o in obs:
        for p in obs: p.hide_render = p is not o
        bb = [o.matrix_world @ Vector(c) for c in o.bound_box]; lo = Vector([min(v[i] for v in bb) for i in range(3)]); hi = Vector([max(v[i] for v in bb) for i in range(3)])
        c = (lo + hi) / 2; r = (hi - lo).length / 2
        d = Vector((1, -1.3, .45)).normalized(); cam.location = c + d * r * 2.3; cam.data.clip_end = r * 10
        cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out, o.name + '.png'); bpy.ops.render.render(write_still=True)
shutil.rmtree(TEX, ignore_errors=True)
