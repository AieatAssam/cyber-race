"""HEKLA DEEP asset kit -> hekla/hekla_kit.glb (metres, Y-up, road along -Z, origin at road level or the foot).

Run from the project root:  blender -b --factory-startup --python tools/hekla_kit.py
Dev knobs (env): ONLY=Name1,Name2 builds a subset, OUT=path redirects the GLB, RENDER=dir writes a review still per object.

Original designs for the fire-and-ice stage: tundra road furniture, the collider beamline gate, a geothermal
station, pressure-ridge ice, glacier-cave ice (bridge, icicles, crystals, frozen fall), research pods, the
breakthrough gate, heat-shielded viaduct and piers, crucibles, a robotic gantry, plasma conduits, smelters,
a fusion core, magma-tube ribs and stalactites, launch-rail hoops, and the summit observatory.
All textures are synthesised with numpy (512 px). Geometry helpers are copied from tools/ocean_kit.py.
Material prefixes drive Godot (hekla.gd _adopt): glass_ (alpha), emit_ (emission), ice_clear (refracting
hekla_clear.gdshader), lava_ (hekla_lava.gdshader, UV in metres, flow along +V), everything else plain PBR.
"""
import bpy, bmesh, os, shutil, sys, tempfile
import numpy as np
from math import *
from mathutils import Vector, Matrix

bpy.ops.wm.read_factory_settings(use_empty=True)
ONLY = set(filter(None, os.environ.get('ONLY', '').split(',')))
OUT = os.environ.get('OUT', 'hekla/hekla_kit.glb')
TEX = tempfile.mkdtemp(prefix='hekla_tex_')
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
def rounds(r): return 28 if r > 1.2 else 20 if r > .5 else 14 if r > .2 else 0    # fewest segments that still look round
def tube(a, b, r, m, n=8, r2=None, up=Y, caps=(1, 1), **kw):
    n = max(n, rounds(max(r, r2 or 0)))
    sweep([a, b], circ(1, n), m, up, scale=[r, r if r2 is None else r2], caps=caps, **kw)
def beam(a, b, w, h, m, up=Y, c=0, caps=(1, 1), **kw):
    if not c and min(w, h) > .45: c = min(.3, min(w, h) * .16)
    sweep([a, b], rect(w, h, c), m, up, caps=caps, **kw)
def box(cx, cy, cz, w, h, d, m, ry=0.0):
    b = min(w, h, d) * .16
    if b > .075:                                                              # chamfered, so edges catch light
        b = min(b, .3); c, s = cos(ry), sin(ry)
        ring = lambda y, k: [(cx + x * c + z * s, y, cz - x * s + z * c) for x, z in rect(w - 2 * k, d - 2 * k, b - k * .5)]
        return grid([ring(cy - h / 2, b), ring(cy - h / 2 + b, 0), ring(cy + h / 2 - b, 0), ring(cy + h / 2, b)], m)
    c, s = cos(ry), sin(ry); pid = newpid()
    P = [Vector((cx + a * w / 2 * c + b * d / 2 * s, cy + e * h / 2, cz - a * w / 2 * s + b * d / 2 * c))
         for e in (-1, 1) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for q in ((0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
        face([P[i] for i in q], m, None, pid)
def lathe(prof, m, n=24, cx=0.0, cz=0.0, caps=(1, 1), a0=0.0, a1=tau, **kw):
    full = abs(a1 - a0 - tau) < 1e-6
    if full: n = max(n, rounds(max(q[0] for q in prof)))
    k = n if full else n + 1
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
    k = max(k, rounds(r) // 2)
    lathe([(r * sin(pi * i / k) + 1e-4 * (i in (0, k)), c[1] - r * cos(pi * i / k)) for i in range(k + 1)], m, n, cx=c[0], cz=c[2])

def collar(y, r0, r1, h, m, n=24, cx=0.0, cz=0.0):
    """A flat ring (annulus with thickness) around a vertical axis."""
    lathe([(r0, y), (r1, y), (r1, y + h), (r0, y + h), (r0, y)], m, n, cx=cx, cz=cz, caps=(0, 0))

def beacon(p, r=2.5):
    sphere(p, r, EB, 8, 4)



# ---------------------------------------------------------------- hekla textures
def tex_basalt():
    # Black volcanic rock: blocky fracture, glassy patches, grey ash in the hollows (tile 6 m).
    m = fbm(6, 6, 5); f = fbm(24, 24, 3); crack = np.clip(1 - np.abs(fbm(5, 5, 4) - .5) * 28, 0, 1)
    col = rgb((.075, .072, .08)) * (.55 + .9 * m)[:, :, None] + rgb((.16, .15, .14)) * np.clip(f - .62, 0, 1)[:, :, None] * 2
    col = col * (1 - .7 * crack)[:, :, None]
    pbr('basalt', col, m * .7 + f * .3 - crack, .55 + .35 * f - .25 * (m > .6), 0.0, 1 - .5 * crack, s=5.0)

def tex_ice():
    # Compressed glacier ice: pale blue with white fracture planes and air-bubble bands (tile 6 m).
    m = fbm(4, 10, 5); band = lines(Vv + .05 * fbm(3, 3, 3), 7, 5) * .5; fr = np.clip(1 - np.abs(fbm(7, 7, 4) - .5) * 30, 0, 1)
    col = rgb((.42, .68, .82)) * (.7 + .45 * m)[:, :, None] + rgb((.5, .32, .2)) * (band + fr)[:, :, None]
    pbr('ice', col, m + fr * .3, .12 + .3 * band + .3 * fr, 0.0, 1., s=2.0)

def tex_scorch():
    # Heat-stained structural steel: plate seams, rivet rows, blue-brown temper and soot streaks (tile 6 m).
    m = fbm(6, 6, 4); st = np.clip(fbm(40, 3, 3) - .45, 0, 1) * 1.6; seam = np.maximum(lines(U, 3, 1.3), lines(Vv, 6, 1.3))
    riv = lines(U, 24, 1.6) * lines(Vv + .5 / 6 * .2, 6, 5)
    col = rgb((.30, .27, .25)) * (.7 + .5 * m)[:, :, None] - rgb((.2, .19, .18)) * st[:, :, None] + rgb((.05, .07, .14)) * np.clip(m - .55, 0, 1)[:, :, None] * 2
    col = col * (1 - .5 * seam)[:, :, None] + rgb((.2, .2, .2)) * riv[:, :, None]
    pbr('scorch', col, .5 - seam * .6 + riv * .5, .45 + .3 * st, .85 - .3 * st, 1 - .4 * seam)

def make_materials():
    for f in (tex_ceramic, tex_steel, tex_concrete, tex_tiles, tex_basalt, tex_ice, tex_scorch): f()
    material('basalt', 'basalt', ts=6.0)
    material('ice_frost', 'ice', ts=6.0)
    material('metal_white', 'ceramic', ts=12.0)
    material('metal_steel', 'steel', ts=6.0)
    material('metal_scorch', 'scorch', ts=6.0)
    material('heat_tiles', 'tiles', ts=4.0)
    material('concrete_pad', 'concrete', ts=16.0)
    material('metal_dark', color=(.05, .055, .065), rough=.4, metal=.8)
    material('snow_cap', color=(.86, .9, .95), rough=.7)
    material('sulphur', color=(.75, .62, .12), rough=.85)
    material('paint_hazard', color=(.95, .55, .04), rough=.5)
    material('ice_clear', color=(.6, .88, 1.), rough=.03, alpha=.5)
    material('glass_dome', color=(.5, .7, .8), rough=.05, alpha=.3)
    material('glass_pipe', color=(.8, .6, .9), rough=.04, alpha=.25)
    material('lava_flow', color=(1, .35, .05), emit=(1, .3, .04), estr=14, ts=1.0)
    material('emit_lava', color=(1, .4, .1), emit=(1, .32, .06), estr=16)
    material('emit_amber', color=(1, .7, .3), emit=(1, .62, .2), estr=9)
    material('emit_cyan', color=(.3, 1, .95), emit=(.3, 1, .95), estr=12)
    material('emit_white', color=(1, .97, .9), emit=(1, .96, .9), estr=12)
    material('emit_blink', color=(1, .2, .1), emit=(1, .1, .04), estr=30)
    material('emit_plasma', color=(.9, .3, 1), emit=(.85, .25, 1), estr=16)
    material('emit_window', color=(1, .8, .5), emit=(1, .78, .45), estr=5)

BA, IF, MW, MS, SC, HT, CP, MD, SN = 'basalt', 'ice_frost', 'metal_white', 'metal_steel', 'metal_scorch', 'heat_tiles', 'concrete_pad', 'metal_dark', 'snow_cap'
IC, EL, EA, EC, EW, EB, EP, EWN, LV = 'ice_clear', 'emit_lava', 'emit_amber', 'emit_cyan', 'emit_white', 'emit_blink', 'emit_plasma', 'emit_window', 'lava_flow'

def blob(c, r, m, n=10, k=6, jit=.28, seed=1, sq=(1, 1, 1)):
    """An irregular rounded rock: a jittered sphere."""
    g = np.random.default_rng(seed); rows = []
    for j in range(k + 1):
        th = pi * j / k; rr = sin(th); y = -cos(th)
        rows.append([(c[0] + r * sq[0] * (rr + 1e-3) * cos(tau * i / n) * (1 + jit * (g.random() - .5) * (0 < j < k)),
                      c[1] + r * sq[1] * y * (1 + jit * .6 * (g.random() - .5)),
                      c[2] + r * sq[2] * (rr + 1e-3) * sin(tau * i / n) * (1 + jit * (g.random() - .5) * (0 < j < k))) for i in range(n)])
    grid(rows, m)

def shard(base, tip, r, m, n=5, seed=1, cuts=3):
    """A faceted spike from base to tip with uneven flanks."""
    g = np.random.default_rng(seed); b = Vector(base); t = Vector(tip)
    path = [b.lerp(t, i / cuts) for i in range(cuts + 1)]
    sc = [r * (1 - (i / cuts) ** 1.3) * (.8 + .4 * g.random()) + .02 for i in range(cuts + 1)]
    sweep(path, circ(1, n), m, up=X if abs((t - b).normalized().y) > .9 else Y, scale=sc, caps=(1, 1))

def hoop(R, sec, m, cy=0.0, a0=0.0, a1=pi, n=24, z=0.0, **kw):
    sweep([(R * cos(a0 + (a1 - a0) * i / n), cy + R * sin(a0 + (a1 - a0) * i / n), z) for i in range(n + 1)], sec, m, up=Z, **kw)

def torus(R, r, y, m, n=32, k=10, cx=0.0, cz=0.0):
    lathe([(R + r * cos(tau * i / k), y + r * sin(tau * i / k)) for i in range(k + 1)], m, n, cx=cx, cz=cz, caps=(0, 0))

def truss(a, b, w, m=MS, bays=6, t=.18):
    """A box truss between a and b (horizontal), chords plus zig-zag web."""
    a = Vector(a); b = Vector(b); d = (b - a); s = d.normalized().cross(Y).normalized() * w / 2; u = Y * w / 2
    for o in (s + u, s - u, -s + u, -s - u): beam(a + o, b + o, t, t, m)
    for i in range(bays):
        p = a + d * i / bays; q = a + d * (i + 1) / bays
        for o1, o2 in ((s + u, s - u), (-s + u, -s - u), (s + u, -s + u)):
            beam(p + o1, q + o2, t * .7, t * .7, m)

# ---------------------------------------------------------------- road furniture
@obj
def Guard():
    # 12 m of low heated barrier each side: concrete kerb, snow crust on top, amber marker strip.
    for sx in (-1, 1):
        beam((sx * 12.3, .45, 6), (sx * 12.3, .45, -6), .7, .9, CP, c=.12)
        beam((sx * 12.3, .93, 6), (sx * 12.3, .93, -6), .76, .08, SN)
        beam((sx * 11.93, .55, 6), (sx * 11.93, .55, -6), .04, .09, EA)
        box(sx * 12.3, 1.25, 0, .16, .6, .16, MD); box(sx * 12.3, 1.6, 0, .22, .12, .22, EA)
    return emit('Guard')

@obj
def MarkerPole():
    tube((0, 0, 0), (0, 7, 0), .09, MD, 6); box(0, 5.2, 0, .5, 1.4, .06, 'paint_hazard'); beacon((0, 7.2, 0), .22)
    return emit('MarkerPole')

@obj
def ColliderGate():
    # Where the collider beamline crosses the highway: a 72 m ring of magnets on two cradles.
    R = 36; cy = 16
    hoop(R, circ(2.3, 10), MW, cy, 0, tau, 48, closed=True)
    hoop(R - 2.25, rect(.5, 1.2), EC, cy, 0, tau, 48, closed=True)
    mk = mark()
    box(R, cy, 0, 7, 5, 6.5, MS); box(R + 3.6, cy, 0, .5, 3.4, 4.4, EC); box(R, cy, 3.4, 5, 3.4, .3, MD)
    spin(mk, 16, (0, cy, 0), 'Z')
    for sx in (-1, 1):
        box(sx * 30.2, -2, 0, 14, 8, 12, CP); beam((sx * 34, 2, 0), (sx * 27, 2, 0), 9, .5, SN)
        for sz in (-1, 1): beam((sx * 39, -4, sz * 4), (sx * 31.5, 8, sz * 1.5), 1.2, 1.2, MS)
        box(sx * 26, 3, 5.6, 3, 2.2, .2, EWN)
    return emit('ColliderGate', 30)

@obj
def GeoStation():
    # Geothermal plant: turbine hall, three separators, two cooling stacks, wellhead pipes.
    box(0, 7, 0, 46, 14, 20, MW); box(0, 14.6, 0, 47, 1.2, 21, SN)
    for k in range(7): box(-18 + k * 6, 6, 10.1, 3.4, 5, .2, EWN)
    box(0, 11.5, 10.15, 44, .5, .2, EC)
    for i in range(3):
        x = -30 - i * 11
        lathe([(4, 0), (4, 16), (2.6, 19), (.6, 20)], MS, 14, cx=x, cz=2); collar(8, 4.05, 4.3, .5, EA, 14, cx=x, cz=2)
        tube((x, 3, 2), (x + 11, 3, 2), .8, MS, 8)
    for i in range(2):
        x = 34 + i * 26
        lathe([(11, 0), (8.2, 14), (7.4, 22), (8.4, 30), (8.0, 30), (7.0, 22)], CP, 20, cx=x, cz=-4, caps=(0, 0)); collar(29.2, 8.42, 8.6, .5, EB, 20, cx=x, cz=-4)
    for k in range(5):
        z = 16 + k * 9; tube((-20, 1.2, 10), (-20, 1.2, z), .6, MS, 8); tube((-20, 1.2, z), (-20 + (k % 2 * 2 - 1) * 14, 1.2, z + 6), .6, MS, 8)
    tube((14, 14, -6), (14, 40, -6), .5, MD, 6); beacon((14, 40.6, -6), .7)
    return emit('GeoStation', 30)

@obj
def RadioMast():
    for a in range(3):
        c, s = cos(tau * a / 3), sin(tau * a / 3)
        beam((2.2 * c, 0, 2.2 * s), (.3 * c, 80, .3 * s), .22, .22, MS)
        for k in range(10):
            y = k * 8; f = 1 - y / 84; c2, s2 = cos(tau * (a + 1) / 3), sin(tau * (a + 1) / 3)
            beam((2.2 * f * c, y, 2.2 * f * s), (2.2 * (f - .09) * c2, y + 8, 2.2 * (f - .09) * s2), .1, .1, MS)
    for y in (30, 55, 81): beacon((0, y, 0), .6)
    lathe([(2.5, 62), (3.2, 63), (2.5, 64)], MW, 12)
    return emit('RadioMast')

# ---------------------------------------------------------------- ice
from mathutils import noise as mnoise
def pressure_ridge(name, seed, n, length, depth, height, material):
    """A broken slab field. Neighbouring blocks share a fault direction,
    but each shears, tapers and fractures at a different elevation."""
    g = np.random.default_rng(seed)
    for i in range(n):
        u = (i + .5) / n
        x = length * (u - .5)
        z = depth * g.uniform(-.18, .18)
        w = length / n * g.uniform(.55, .92)
        d = depth * g.uniform(.42, .67)
        h = height * (.44 + .56 * sin(pi*u)) * g.uniform(.63, 1.12)
        lean = g.uniform(.05, .23) * h
        # Split faces, chamfered corners and an oblique break across the crown.
        rim = [(-1,-.55),(-.7,-.95),(-.25,-1),(.38,-.95),(.9,-.7),
               (1,-.35),(.92,.53),(.62,.91),(.23,1),(-.61,.86),(-.93,.55)]
        slope = g.uniform(-.24,.24)
        profile = [(a*g.uniform(.9,1.1), b*g.uniform(.9,1.1),
                    .92+slope*a+.09*b+g.uniform(-.07,.07)) for a,b in rim]
        profile = [tuple((1-f)*p+f*q for p,q in zip(profile[k],profile[(k+1)%11])) for k in range(11) for f in (0,.5)]
        off = Vector((seed*3.1, i*7.7, 0)); rows = []
        for t,r in [(-.23,1.12),(-.05,1.06),(.12,1),(.24,.985),(.36,.965),(.46,.95),(.58,.92),(.7,.885),(.8,.86),(.89,.83),(.95,.79),(.985,.71),(1,.6)]:
            ring = []
            for a,b,cap in profile:
                q = r*(1+.16*mnoise.noise(Vector((a*1.3,t*3.2,b*1.3))+off)+.07*mnoise.noise(Vector((a*4,t*9,b*4))+off)+.03*mnoise.noise(Vector((a*9,t*24,b*9))+off))
                ring.append((x+w*a*q+lean*t, h*t*cap, z+d*b*q-.34*lean*t))
            rows.append(ring)
        grid(rows,material)
    for i in range(n*2):
        r = g.uniform(.09,.25)*depth
        blob((length*g.uniform(-.5,.5),.08,depth*g.uniform(-.65,.65)),
             r,material,14,9,.12,seed+i,(1,.78,1.24))
    return emit(name,32)

def crag(name, seed, r, sq, material, n=34, k=22):
    """A fractured boulder: a sphere cut by random planes, then roughened by coherent noise at three scales."""
    g = np.random.default_rng(seed); cuts = [(Vector(g.normal(size=3)).normalized(), g.uniform(.42, .74)) for _ in range(11)]; o = Vector(g.uniform(0, 90, 3)); rows = []
    for j in range(k + 1):
        th = pi * j / k; row = []
        for i in range(n):
            d = Vector((sin(th) * cos(tau * i / n), -cos(th), sin(th) * sin(tau * i / n))) if 0 < j < k else Vector((1e-3 * cos(tau * i / n), -cos(th), 1e-3 * sin(tau * i / n)))
            q = d.normalized(); s = min([1.] + [h / max(q.dot(a), 1e-3) for a, h in cuts if q.dot(a) > h])
            s *= 1 + .13 * mnoise.noise(q * 1.7 + o) + .06 * mnoise.noise(q * 4.6 + o) + .028 * mnoise.noise(q * 11 + o)
            row.append((d.x * s * r * sq[0], d.y * s * r * sq[1] + r * .3, d.z * s * r * sq[2]))
        rows.append(row)
    grid(rows, material); return emit(name, 24)

@obj
def IceSpire_A(): return pressure_ridge('IceSpire_A',3,6,12,6,15,IF)

@obj
def IceSpire_B(): return pressure_ridge('IceSpire_B',8,8,16,6,10,IF)

@obj
def BasaltShelf(): return pressure_ridge('BasaltShelf',37,9,16,8,22,BA)

@obj
def IceBridge():
    # A natural arch of clear ice across the cave: thick at the springings, thin at the crown, hung with icicles.
    g = np.random.default_rng(11); n = 22; path = []; sc = []
    for i in range(n + 1):
        a = pi * i / n; path.append((31 * cos(a), -4 + 25 * sin(a) + g.normal() * .3, g.normal() * .6)); sc.append((2.6 + 3.4 * abs(cos(a)) ** 1.5) * (.85 + .3 * g.random()))
    sweep(path, [(cos(tau * j / 7) * (1 + .25 * sin(j * 2.3)), .7 * sin(tau * j / 7)) for j in range(7)], IC, up=Z, scale=sc)
    for i in range(3, n - 2):
        p = Vector(path[i]); L = 1.5 + g.random() * 5
        if abs(p.x) < 13: L = min(L, 2.2)
        tube(p - Vector((0, sc[i] * .5, 0)), p - Vector((g.normal() * .2, sc[i] * .5 + L, g.normal() * .2)), .28 + .06 * L, IC, 5, r2=.02)
    for sx in (-1, 1): blob((sx * 31, -3, 0), 6, IF, 9, 5, .35, 12 + sx, (1, .8, 1.1))
    return emit('IceBridge', 30)

@obj
def Icicles():
    # A cluster grown out of the roof: roots flare and run 5 m up into the ice, so a sloping ceiling still covers them.
    g = np.random.default_rng(5)
    for k in range(13):
        a, d = g.uniform(0, tau), 3.6 * g.random() ** .7; x, z = d * cos(a), d * sin(a) * .8
        L = 1.4 + 7.6 * g.random() ** 2.2 * (1.15 - d / 5); r0 = .15 + .05 * L; bx, bz = g.normal(size=2) * .03; n = 10; rows = []
        lobe = g.uniform(0, tau, 3)
        for t in [-1, -.35, -.12, -.03, .04, .12, .21, .31, .42, .54, .66, .78, .89, .97, 1]:
            y = 5 * -t if t < 0 else -L * t
            r = r0 * (1 + 2.2 * max(0, -t) ** .6) if t < 0 else r0 * (1 - t) ** .72 * (1 + .10 * sin(t * 31 + k)) + .008
            rows.append([(x + bx * L * max(t, 0) ** 2 * 3 + r * (1 + .16 * sin(2 * u + lobe[0]) + .10 * sin(3 * u + lobe[1] + 2 * t)) * cos(u), y,
                          z + bz * L * max(t, 0) ** 2 * 3 + r * (1 + .16 * sin(2 * u + lobe[0]) + .10 * sin(3 * u + lobe[1] + 2 * t)) * sin(u)) for u in [tau * i / n for i in range(n)]])
        grid(rows, IC)
    return emit('Icicles', 60)

@obj
def Crystal_A(): return pressure_ridge('Crystal_A',21,4,5.8,3.5,8,IF)

@obj
def Crystal_B(): return pressure_ridge('Crystal_B',22,6,6.1,3,4.8,IF)

@obj
def FrozenFall():
    # A waterfall stopped mid-fall: fused columns of clear ice down a 26 m drop onto a frost mound.
    g = np.random.default_rng(31)
    for k in range(26):
        x = -7 + 14 * g.random(); z = g.normal() * .7 - abs(x) * .12; top = 26 - g.random() * 3; bot = g.random() * 6 * (g.random() < .5)
        path = [(x + g.normal() * .25, top - (top - bot) * i / 5, z + .35 * i) for i in range(6)]
        sweep(path, circ(1, 5), IC, up=Z, scale=[(.5 + .9 * g.random()) * (1.15 - .12 * i) for i in range(6)])
    blob((0, 0, 2.5), 9, IF, 11, 5, .3, 32, (1, .34, .6)); blob((0, 26, -1.5), 8, IF, 10, 4, .3, 33, (1, .2, .4))
    return emit('FrozenFall', 30)

@obj
def ResearchPod():
    # A glaciology capsule frozen into the wall: window band, airlock, floodlights, anchor struts. Faces +X.
    path = [(0, 0, -6.5), (0, 0, -5.5), (0, 0, 5.5), (0, 0, 6.5)]
    sweep(path, circ(1, 14), MW, scale=[1.2, 2.6, 2.6, 1.2])
    for z in (-3.6, -1.2, 1.2, 3.6): box(2.52, .5, z, .12, 1.1, 1.7, EWN)
    beam((2.58, -.9, -5.4), (2.58, -.9, 5.4), .05, .12, EC)
    hoop(2.7, rect(.4, .5), 'paint_hazard', 0, 0, tau, 16, z=6.1, closed=True)
    for z in (-4.5, 4.5):
        beam((0, -2.4, z), (2.5, -5, z), .25, .25, MS); beam((0, 2.4, z), (-2.5, 6, z), .25, .25, MS)
    box(2.2, 3.2, 0, .5, .5, 2.4, MD); box(2.5, 3.2, 0, .1, .4, 2.2, EW)
    tube((0, 2.5, -3), (0, 6.5, -3), .06, MD, 5); beacon((0, 6.6, -3), .18)
    # Service catwalk with a tubular guard and paired sampling lines.
    box(2.85, -1.15, 0, 1.65, .2, 10.8, MS)
    for z in range(-5, 6, 2):
        tube((3.58,-1.1,z),(3.58,-.1,z),.05,MS,6)
        beam((1,-2.7,z),(3.5,-1.25,z),.12,.14,MD)
    for y in (-.1,-.6): tube((3.58,y,-5),(3.58,y,5),.05,MW,6)
    for y in (-1,1):
        tube((1.8,y*1.85,-5.6),(1.8,y*1.85,5.6),.18,MS,10)
    return emit('ResearchPod', 30)

@obj
def IceRib():
    hoop(17, rect(.6, .9, .15), MW, -1.5, -.05, pi + .05, 28); hoop(16.65, rect(.08, .5), EC, -1.5, .05, pi - .05, 28)
    for sx in (-1, 1): box(sx * 17, .6, 0, 1.6, 4.4, 1.8, MD); box(sx * 16.15, 1.2, 0, .1, 1.6, 1.2, EC)
    return emit('IceRib', 30)

@obj
def IceWell():
    # Vacuum-jacketed melt bore. The auger and pump sit inside a four-post derrick.
    lathe([(4.5,-2),(4.5,.3),(3.8,1),(3.8,1.5),(2.8,2),(2.8,3)],HT,40)
    for y in (1.6,11.8):
        tube((0,y,0),(0,y+.38,0),3.85,MS,40)
        bolts((0,y+.38,0),3.44,24,MD,.13,.12)
        torus(3.83,.075,y+.22,EC,48,6)
    tube((0,2,0),(0,13,0),1.14,MS,32)
    for phase in (0,pi):
        path=[(1.46*cos(i*pi/16+phase),2+i*.074,1.46*sin(i*pi/16+phase)) for i in range(129)]
        sweep(path,rect(.91,.19,.05),MW,up=Y)
        sweep([(x*1.32,y,z*1.32) for x,y,z in path],circ(.063,6),EC)
    mk=mark()
    beam((2.32,1,2.32),(2.32,13,2.32),.58,.58,MW,c=.1)
    tube((1.9,1,1.9),(1.9,12,1.9),.18,MS,10)
    for y in (3,6,9):
        box(2.32,y,2.32,.85,1,.85,MD)
        box(2.32,y,2.76,.55,.23,.1,EC)
    spin(mk,4)
    lathe([(3,11.4),(3.6,12.5),(3.6,14),(2.6,15),(2.6,16),(1.9,16.4),(1.9,22)],MW,40)
    mk=mark()
    box(3.58,13.2,0,.18,1.2,.38,MD)
    box(3.71,13.2,0,.14,.82,.16,EW)
    spin(mk,24)
    for z in (-1,1):
        sweep([(0,15,z),(1,16,z),(2,17,z),(4,17.6,z),(9,17.6,z)],circ(.56,16),MS)
        for x in (4.5,6,8): tube((x,17.6,z),(x+.28,17.6,z),.73,MD,16)
    return emit('IceWell',34)

@obj
def SteamTurbine():
    # Axial generator facing +Z. Steam risers from lake level feed the annular stator.
    for sx in (-1,1):
        beam((sx*10,-30,0),(sx*6,-5,0),4,6,HT,c=.65)
        for z in (-2,2):
            sweep([(sx*14,-30,z),(sx*14,-6,z),(sx*13,-3,z),(sx*10,0,z)],circ(1.24,16),MS)
            for y in range(-18,-5,3):
                tube((sx*14,y,z),(sx*14,y+.52,z),1.57,SC,16)
                tube((sx*14,y+.52,z),(sx*14,y+.63,z),1.37,EA,16)
    tube((0,0,-8),(0,0,0),10.5,MD,48)
    for z in (-6,-3,0,3):
        hoop(10,rect(1.4,2,.32),MS,0,0,tau,56,z=z,closed=True)
    hoop(9.25,circ(.18,8),EC,0,0,tau,64,z=3.8,closed=True)
    mk=mark()
    beam((0,10.8,-6),(0,10.8,4),2.1,1.5,HT,c=.26)
    box(0,10.8,4.12,1.35,.38,.24,EA)
    for z in (-4,-1,2): box(0,11.6,z,1.75,.2,.47,MS)
    spin(mk,24,axis='Z')
    tube((0,0,0),(0,0,2),2.4,MS,32)
    return emit('SteamTurbine',32)

@obj
def Impeller():
    tube((0,0,-1),(0,0,.6),2.6,MS,40)
    tube((0,0,.6),(0,0,2.3),2.6,MW,40,r2=.7)
    hoop(2.66,circ(.1,8),EC,0,0,tau,48,closed=True)
    mk=mark()
    sweep([(0,2,0),(.3,4,.2),(1,6,.3),(2.2,8.45,0)],rect(1.34,.44,.13),MS,up=Z)
    beam((.5,4,.46),(1.2,6,.56),.15,.12,MW)
    spin(mk,18,axis='Z')
    mk=mark()
    beam((1.6,7.65,.4),(2.1,8.46,.29),.35,.15,EA)
    spin(mk,3,axis='Z')
    return emit('Impeller',35)

@obj
def FluxCapacitor():
    # Ceramic insulator stack with induction windings and high-current bus bars.
    lathe([(3.7,-20),(3.7,-2),(4,0),(4,2),(2.5,3),(2.5,15),(4,16),(4,17),(2,18)],HT,32)
    for y in range(4,15):
        torus(2.85,.4,y,MS,32,8)
        torus(2.68,.14,y+.5,EA,32,6)
    mk=mark()
    beam((3.7,1,0),(3.7,16,0),.75,.92,MW,c=.16)
    box(4.1,9,0,.13,10,.26,EC)
    for y in (4,8,12,15): box(3.6,y,0,1.2,.44,1.4,SC)
    spin(mk,6)
    torus(3.95,.15,16.8,EC,40,8)
    bolts((0,17.5,0),2.95,16,MS,.18,.33)
    return emit('FluxCapacitor',32)

@obj
def Exchanger():
    # One bank of the thermal lock, inner face at -X. Ceramic shroud,
    # exposed pressure vessels, flanged headers and a finned return stack.
    box(1.6, 4, 0, 3.2, 11, 9, MD)
    for z in (-3.9,3.9):
        box(0,4,z,1.8,11,1.1,MW)
        box(-.94,5,z,.1,6,.32,EC)
        beam((0,8,z),(-3.6,12,z),.75,.8,MS)
        beam((-3.6,12,z),(1,15,z),.55,.6,HT)
        box(-.1,1,z,2.1,1.3,1.3,'paint_hazard')
    for z in (-2.15,2.15):
        tube((0,.3,z),(0,8,z),1,MS,16)
        for y in (.5,1,4,7,7.5):
            tube((0,y,z),(0,y+.22,z),1.13,HT,16)
        for y in (1.3,6.7):
            tube((0,y,z),(0,y+.12,z),1.02,EC,16)
        tube((0,8,z),(0,11,z),.48,SC,10)
    for i in range(15): box(-.4,1+i*.42,0,.95,.18,1.85,MS)
    for y in (1.7,8.6):
        tube((-.5,y,-6),(-.5,y,6),.34,MW,12)
        for z in (-5,0,5): tube((-.5,y,z-.14),(-.5,y,z+.14),.45,SC,12)
    return emit('Exchanger', 30)

@obj
def BreachGate():
    # The breakthrough: a heat-shield collar bolted into the last metres of ice.
    hoop(16.5, rect(3.2, 4.2, .5), HT, -2, -.1, pi + .1, 10)
    hoop(14.9, rect(.14, 3.4), EA, -2, .0, pi, 10)
    for k in range(9):
        a = pi * (k + .5) / 9; box(18.2 * cos(a), -2 + 18.2 * sin(a), 0, 1.4, 1.4, 5, 'paint_hazard', 0)
    for sx in (-1, 1): box(sx * 17.2, 1.5, 0, 4.6, 7, 5.6, SC); box(sx * 14.85, 2.4, 2.85, .3, 3, .1, EB)
    for i in range(14):
        a = pi*i/14
        hoop(16.45,rect(.46,2.3,.1),MS,-2,a+.009,a+.212,4,z=1.67)
        hoop(16.1,rect(.12,.22),EW if i%3==0 else EA,-2,a+.04,a+.18,4,z=1.94)
    return emit('BreachGate', 30)

# ---------------------------------------------------------------- foundry
@obj
def Viaduct():
    # 12 m of heat-shielded deck: tiled keel, leaning side shields with amber strips, glowing coolant fins beneath.
    sec = [(-12.6, -.06), (12.6, -.06), (13.6, -.9), (9, -2.6), (-9, -2.6), (-13.6, -.9)]
    grid([[(a, b, 6) for a, b in sec], [(a, b, -6) for a, b in sec]], HT, True, (1, 1), orient=True)
    for sx in (-1, 1):
        grid([[(sx * 12.1, -.05, z), (sx * 12.55, -.05, z), (sx * 13.1, .42, z), (sx * 12.8, .42, z)] for z in (6, -6)], SC)
        beam((sx * 12.3, .2, 6), (sx * 12.3, .2, -6), .05, .1, EA)
        for z in (-4, 0, 4): box(sx * 13.5, -.2, z, .5, 2.6, .5, MS)
        for z in (-3, 3): box(sx * 6, -2.75, z, 4.5, .25, .35, EL)
    return emit('Viaduct', 30)

@obj
def ViaductPier():
    # 10 m unit, scaled in Y to reach the lake: tapered basalt-clad column with a tiled collar.
    lathe([(5.2, 0), (3.4, 2.2), (2.7, 7.6), (4.6, 9.4), (5.6, 10)], HT, 8)
    collar(1.2, 4.45, 4.7, .35, EL, 8)
    return emit('ViaductPier', 30)

@obj
def Crucible():
    # A 60 m pouring crucible: two A-frames, a tilted ladle brim-full of melt, a stream falling to the lake.
    for sz in (-1, 1):
        for sx in (-1, 1): beam((sx * 17, 0, sz * 15), (sx * 3, 58, sz * 13), 2.6, 2.6, SC, c=.4)
        beam((-12, 30, sz * 14), (12, 30, sz * 14), 1.6, 1.6, SC); box(0, 58, sz * 13, 9, 5, 4, MS); box(0, 55.2, sz * 13, 5, .5, 4.2, EA)
        for sx in (-1,1):
            for y in (10,22,34,46):
                x = sx*(17-14*y/58)
                z = sz*(15-2*y/58)
                box(x,y,z,4.6,2.8,4.4,MS)
                box(x,y,z+sz*2.25,3.8,.48,.2,EA)
            beam((sx*15,3,sz*16),(sx*3,54,sz*14.8),.32,.35,EW)
        tube((0,46,sz*13),(0,46,sz*17),4,HT,16)
        tube((0,46,sz*17),(0,46,sz*17.5),3,EA,16)
        tube((0,46,sz*17.5),(0,46,sz*18),2.6,MS,16)
    tube((0, 46, -15), (0, 46, 15), 1.5, MS, 10)
    mk = mark()
    lathe([(4, -11), (9.5, -9), (12, 0), (12.6, 8), (11.8, 8.3), (11.2, 0), (9, -8)], SC, 18, caps=(1, 0))
    collar(2, 12.05, 12.5, 1.2, HT, 18); collar(-4, 11.2, 11.6, .8, HT, 18)
    disc((0, 6.6, 0), 11.5, LV, 18, h=.2)
    box(12.6, 8, 0, 3.4, 1.2, 4.4, SC)
    xform(mk, TR(0, 44, 0) @ RZ(-.42))
    P = [(12 + .25 * i, 46 - 1.2 * i - .11 * i * i, 0) for i in range(19)]
    for i in range(18):
        a, b = Vector(P[i]), Vector(P[i + 1]); w = 1.5 + .05 * i
        for off, flip in ((w, False), (w, True)):
            pts = [a + Vector((0, 0, -w)), a + Vector((0, 0, w)), b + Vector((0, 0, w)), b + Vector((0, 0, -w))]
            uv = [(0, i * 3.), (2 * w, i * 3.), (2 * w, i * 3. + 3), (0, i * 3. + 3)]
            face(pts[::-1] if flip else pts, LV, uv[::-1] if flip else uv)
    return emit('Crucible', 30)

@obj
def Gantry():
    # A robotic gantry across the viaduct: lattice towers, a truss bridge, a trolley and a three-joint arm.
    for sx in (-1, 1):
        for sz in (-1, 1): beam((sx * 44, -30, sz * 5), (sx * 41, 34, sz * 2.5), 1.4, 1.4, SC)
        for k in range(7): beam((sx * 43.8 + sx * -.33 * k * 1.4, -30 + k * 9, -4.8 + k * .32), (sx * 43.4 - sx * .33 * k * 1.4, -21 + k * 9, 4.4 - k * .3), .5, .5, MS)
        box(sx * 41, 35, 0, 6, 3, 8, MS); beacon((sx * 41, 37.4, 0), .7)
    truss((-41, 33, 0), (41, 33, 0), 5, MS, 14, .4)
    beam((-40, 30.2, 2.4), (40, 30.2, 2.4), .12, .3, EA)
    # Inspection lights under the truss and luminous lift rails on the towers.
    for x in range(-36,37,6):
        box(x,30,1,3,.65,2,MD)
        box(x,29.62,1,2.4,.14,1.6,EW)
    for sx in (-1,1):
        for y in (0,10,20):
            x = sx*(42.6-y*.045)
            box(x,y,4.6,2.8,7.6,2.6,HT)
            box(x,y,6,.38,6.6,.24,EC)
    return emit('Gantry', 30)

@obj
def Conduit():
    # 24 m of plasma conduit: armoured pipe, a glazed run showing the plasma, coil rings, two saddles.
    tube((0, 0, 12), (0, 0, 4), 1.7, SC, 14); tube((0, 0, -4), (0, 0, -12), 1.7, SC, 14)
    tube((0, 0, 4), (0, 0, -4), 1.55, 'glass_pipe', 14, caps=(0, 0)); tube((0, 0, 4.2), (0, 0, -4.2), .7, EP, 8, caps=(0, 0))
    for z in (-11, -8, -5, -4, 4, 5, 8, 11): tube((0, 0, z - .3), (0, 0, z + .3), 2.1, MS, 14)
    for z in (-9, 9):
        box(0, -1.9, z, 4.4, .6, 2, MS)
        for sx in (-1, 1): beam((sx * 1.8, -2, z), (sx * 3.2, -12, z), .5, .5, SC)
    beam((1.75, .9, 12), (1.75, .9, 4), .06, .14, EA); beam((1.75, .9, -4), (1.75, .9, -12), .06, .14, EA)
    return emit('Conduit', 30)

@obj
def Smelter():
    # A 90 m smelter block: stepped massing, furnace slots glowing, pipe runs, catwalk lights, twin stacks.
    box(0, 20, 0, 44, 40, 36, SC); box(-6, 52, -2, 28, 24, 26, SC); box(-10, 72, -4, 16, 16, 16, MS)
    for k in range(5):
        box(-16 + k * 8, 9, 18.1, 4.2, 9, .4, EL); box(-16 + k * 8, 14.6, 18.6, 5.4, 1.2, 1.4, HT)
    for y in (26, 40, 52, 64):
        w = 44 if y <= 40 else 28; x = 0 if y <= 40 else -6; z = 18 if y <= 40 else 11
        box(x, y, z + .7, w + 1.4, .3, 1.6, MS); beam((x - w / 2, y + 1.1, z + 1.4), (x + w / 2, y + 1.1, z + 1.4), .08, .08, EA)
    for k in range(4): tube((22.8, 4 + k * 3, -16), (22.8, 4 + k * 3, 16), 1., MS, 8)
    for x in (10, 17):
        lathe([(3.4, 40), (2.6, 78), (3., 90), (2.7, 90), (2.3, 78)], HT, 12, cx=x, cz=-8, caps=(0, 0)); collar(86, 3.02, 3.2, .8, EB, 12, cx=x, cz=-8)
        disc((x, 89, -8), 2.6, EL, 12, h=.2)
    for k in range(6): box(-22.1, 8 + k * 5, -10 + k * 3.5, .2, 1.4, 2.6, EWN)
    return emit('Smelter', 30)

@obj
def FusionCore():
    # The plant's heart: a tokamak torus in a cradle of coils, plasma showing through the ports.
    torus(24, 7.5, 16, MS, 40, 12); torus(24, 7.62, 16, EC, 40, 4)
    mk = mark()
    beam((24, 5, 0), (24, 27, 0), 3.2, 17.5, SC, up=X); box(32.2, 16, 0, 1., 5, 3.4, EC); box(33, 16, 0, 3, 8, 5, MD)
    beam((30, 0, 0), (33, 9, 0), 2, 2, SC)
    spin(mk, 16)
    lathe([(7, 0), (6, 30), (8.5, 33), (8.5, 36), (0.1, 38)], MW, 16); collar(31, 6.3, 6.6, .6, EC, 16)
    lathe([(38, -3), (38, .8), (35, 1.2)], CP, 24, caps=(0, 1))
    return emit('FusionCore', 30)

@obj
def GantryArm():
    # The gantry's trolley and three-joint arm, separate so hekla.gd can run it along the truss.
    box(0, 29.5, 0, 7, 3, 6.5, 'paint_hazard'); box(0, 27.7, 0, 5, .6, 5, MD)
    J = [(0, 27.5, 0), (6, 19, 0), (-2, 13, 0), (1, 8.5, 0)]
    for a, b in zip(J, J[1:]): beam(a, b, 1.3, 1.3, MW, c=.3)
    for j in J[1:3]: tube((j[0], j[1], -1.1), (j[0], j[1], 1.1), 1.3, MD, 10)
    box(1, 7.8, 0, 2.2, .8, 2.2, MD); sphere((1, 7.1, 0), .45, EW, 8, 4)
    return emit('GantryArm', 30)

@obj
def LadleCar():
    # A ladle of melt slung under a bogie: hekla.gd runs these across the cavern above the lake.
    box(0, 15, 0, 8, 1.8, 4.5, SC)
    for sx in (-1, 1):
        beam((sx * 3, 14.2, 0), (sx * 4.3, 6, 0), .45, .45, MS); box(sx * 3.6, 16, 0, .5, .4, 5, EA)
    lathe([(2.4, -.5), (3.8, .4), (4.5, 6), (4.1, 6.2), (3.6, 1)], SC, 14, caps=(1, 0))
    collar(3.4, 4.3, 4.6, .6, HT, 14); disc((0, 5.4, 0), 3.9, LV, 14, h=.15)
    sphere((0, -.4, 0), .5, EL, 8, 4)
    return emit('LadleCar', 30)

@obj
def ViaductBreak():
    # The torn end of the deck: the 12 m span snapped half way, slab sagging, bars bent out of the break.
    sec = [(-12.6, -.06), (12.6, -.06), (13.6, -.9), (9, -2.6), (-9, -2.6), (-13.6, -.9)]
    grid([[(a, b, 6) for a, b in sec], [(a, b - .2 - .25 * abs(a) / 12, 1.5 + 2.2 * sin(a * .9)) for a, b in sec]], HT, True, (1, 1), orient=True)
    g = np.random.default_rng(77)
    for k in range(14):
        x = -11 + k * 1.7; z0 = 1.5 + 2.2 * sin(x * .9)
        beam((x, -1.2, z0 + .3), (x + g.normal() * .6, -1.2 - g.random() * 2.5, z0 - 1.5 - g.random() * 3), .14, .14, MS)
    for x in (-8, -2.5, 4, 9.5): blob((x, -3.2 - abs(x) * .1, -2.5 - (x % 3)), 1.6 + (x % 2) * .6, HT, 6, 4, .4, int(x + 20), (1.3, .5, 1))
    beam((-11.5, -1., 1.2), (11.5, -1., 1.2), .3, .5, EL)
    return emit('ViaductBreak', 30)

# ---------------------------------------------------------------- magma tube and launch
@obj
def TubeRib():
    hoop(15.2, rect(1.4, 1.5, .3), HT, -1, -.08, pi + .08, 20); hoop(14.42, rect(.1, .6), EA, -1, .1, pi - .1, 20)
    for sx in (-1, 1): box(sx * 15.2, .8, 0, 2.2, 4, 2.4, SC)
    for i in range(10):
        a = i*pi/10
        hoop(15.1,rect(.4,1.4,.12),MS,-1,a+.025,a+.29,3,z=.94)
        hoop(15,rect(.12,.25),EA,-1,a+.07,a+.16,3,z=1.2)
    return emit('TubeRib', 30)

@obj
def Stalactite():
    g = np.random.default_rng(41)
    for k in range(9):
        x, z = g.normal() * 2., g.normal() * 2.; L = 1.5 + g.random() ** 2 * 6
        shard((x, .6, z), (x + g.normal() * .2, -L, z + g.normal() * .2), .5 + .12 * L, BA, 5, 50 + k, 3)
        sphere((x, -L + .02, z), .07, EL, 10, 7)
    blob((0, .9, 0), 4, BA, 9, 4, .3, 42, (1, .3, 1))
    return emit('Stalactite', 30)

@obj
def RailRing():
    # Launch stator: a hoop of eight coil pods round the road, the bore lined with light.
    hoop(14.6, rect(1.6, 2., .35), MW, 3.4, 0, tau, 32, closed=True)
    hoop(13.55, rect(.12, 1.2), EC, 3.4, 0, tau, 32, closed=True)
    mk = mark()
    box(15.6, 3.4, 0, 3, 4.2, 3.2, MD); box(17.15, 3.4, 0, .12, 3, 2.2, EW)
    spin(mk, 8, (0, 3.4, 0), 'Z')
    return emit('RailRing', 30)

@obj
def RailGuide():
    for sx in (-1, 1):
        beam((sx * 12.1, .35, 6), (sx * 12.1, .35, -6), .9, .7, MD, c=.15); beam((sx * 11.62, .45, 6), (sx * 11.62, .45, -6), .05, .3, EC)
        for z in (-4, -1.3, 1.3, 4): box(sx * 12.3, .95, z, 1.1, .5, 1.6, MW)
    return emit('RailGuide', 30)

# ---------------------------------------------------------------- summit
@obj
def Observatory():
    # Rim observatory: a slit dome on a drum, a second small dome, an annex with lit windows, a dish.
    lathe([(17, 0), (17, 12), (17.6, 12), (17.6, 13)], MW, 28, caps=(0, 0))
    n = 28; R = 17
    rows = [[(R * cos(pi * .5 * j / 8) * cos(a), 13 + R * sin(pi * .5 * j / 8), R * cos(pi * .5 * j / 8) * sin(a)) for a in [.22 + (tau - .44) * i / n for i in range(n + 1)]] for j in range(9)]
    grid(rows, MW, False, orient=False, flip=True)
    grid([[(x * 1.0, y, z) for x, y, z in r] for r in [[(R * .98 * cos(pi * .5 * j / 8) * cos(a), 13 + R * .98 * sin(pi * .5 * j / 8), R * .98 * cos(pi * .5 * j / 8) * sin(a)) for a in (-.22, .22)] for j in range(9)]], MD, False, orient=False)
    tube((2, 17, 0), (15, 27, 0), 2.6, MS, 12); tube((15, 27, 0), (17.5, 29, 0), 3., MD, 12)
    collar(12.2, 17.62, 17.8, .4, EC, 28)
    box(-26, 5, 6, 22, 10, 16, MW); box(-26, 10.4, 6, 23, .8, 17, SN)
    for k in range(5): box(-34 + k * 4, 5, 14.1, 2.4, 3, .2, EWN)
    lathe([(7, 10.8), (7, 13), (5, 16.5), (0.1, 18)], MW, 16, cx=-28, cz=2)
    tube((-40, 0, -8), (-40, 9, -8), .7, MS, 8)
    lathe([(0.3, 9), (5, 10.2), (8, 12.6)], MW, 18, cx=-40, cz=-8, caps=(0, 0), orient=False)
    tube((-40, 9.4, -8), (-40, 14, -8), .1, MD, 4); beacon((-40, 14.2, -8), .3)
    return emit('Observatory', 30)

@obj
def SteamVent():
    lathe([(4.6, -1), (3.6, .4), (1.9, 1.5), (1.1, 1.9), (.7, 1.2)], BA, 9, caps=(0, 0))
    lathe([(2.2, 1.3), (1.2, 1.95), (.8, 1.3)], 'sulphur', 9, caps=(0, 0))
    return emit('SteamVent', 30)

@obj
def Boulder_A():
    return crag('Boulder_A', 61, 2.7, (1.2, .8, 1), BA)
@obj
def CraterRock():
    return crag('CraterRock', 61, 2.7, (1.2, .8, 1), BA, 18, 12)   # hundreds of them
@obj
def Boulder_B():
    return crag('Boulder_B', 62, 2.4, (.95, 1.05, 1.15), BA)

@obj
def FinishArch():
    for sx in (-1, 1): box(sx * 15, 8, 0, 2.4, 16, 3, MW); box(sx * 13.75, 8, 0, .12, 14, 1.2, EC)
    box(0, 16.5, 0, 32.4, 2, 3, MW); box(0, 15.35, 0, 27, .3, 2.2, EC); box(0, 17.7, 0, 33, .5, 3.4, SN)
    return emit('FinishArch', 30)

# ---------------------------------------------------------------- export and review
make_materials()
if sys.argv[-2:] == ['--', 'fleet']:
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    sys.modules['hekla_kit'] = sys.modules[__name__]
    import fleet
    fleet.build()
    OUT = 'fleet.glb'
else:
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
