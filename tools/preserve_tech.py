"""THE PRESERVE far-future technology beyond the reserve -> nature/preserve_tech.glb (metres, Y-up, origin at the foot).

Run from the project root:  blender -b --factory-startup --python tools/preserve_tech.py
Dev knobs (env): ONLY=Name1,Name2 builds a subset, OUT=path redirects the GLB, RENDER=dir writes a review still per object.

Original designs: space elevator ground station, spaceport (launch tower with catch arms, stainless heavy rocket,
tank farm, landing pad), arcology towers, atmosphere pylons and weather masts, maglev viaduct and pod train, ranger
outposts. Seen from 0.4-8 km, so the shapes are bold, the textures small (512 px) and the detail in silhouette.
Geometry helpers are the house style of tools/moon_kit.py. Material prefixes drive Godot: metal_, emit_ (emit_blink
blinks, emit_tether glows unshaded), glass_ only on small parts.
"""
import bpy, bmesh, os, shutil, sys, tempfile
import numpy as np
from math import *
from mathutils import Vector, Matrix

bpy.ops.wm.read_factory_settings(use_empty=True)
ONLY = set(filter(None, os.environ.get('ONLY', '').split(',')))
OUT = os.environ.get('OUT', 'nature/preserve_tech.glb')
TEX = tempfile.mkdtemp(prefix='tech_tex_')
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

def tex_pier():
    # Slip-formed pier concrete, U up the shaft: a crisp lift joint every 3 m, each pour a shade different, rain staining.
    lift = np.floor(U * 4).astype(int) % 4; joint = lines(U, 4, 3.5)
    tone = np.array([.0, .05, -.03, .02])[lift]; m = fbm(8, 8, 5) - .5; pores = np.clip(fbm(160, 160, 2) - .72, 0, 1)
    stain = np.clip(fbm(2, 40, 4) - .5, 0, 1)
    col = rgb((.70, .69, .66)) * (1 + tone + .10 * m - .16 * joint - .28 * stain - .5 * pores)[:, :, None]
    pbr('pier', col, .5 - .12 * joint - .3 * pores + .05 * m, .84, 0.0, 1 - .25 * joint)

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
    n = n if n < 8 else max(n, 28 if max(r for r, _ in prof) > 6 else 16)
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
    if angle < 90: bevel(me, .9); angle = max(angle, 50)
    me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    me.set_sharp_from_angle(angle=radians(angle)); me.update()
    if angle < 90:                                              # flat faces stay flat and the bevels carry the highlight
        ob = bpy.data.objects.new('tmp', me); bpy.context.collection.objects.link(ob); bpy.context.view_layer.objects.active = ob
        w = ob.modifiers.new('w', 'WEIGHTED_NORMAL'); w.keep_sharp = True; bpy.ops.object.modifier_apply(modifier='w'); bpy.data.objects.remove(ob)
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

# ---------------------------------------------------------------- materials
def make_materials():
    for f in (tex_ceramic, tex_mirror, tex_garden, tex_steel, tex_concrete, tex_pier, tex_tiles): f()
    material('metal_white', 'ceramic', ts=12.0)
    material('metal_mirror', 'mirror', ts=8.0)
    material('garden_wall', 'garden', ts=8.0)
    material('metal_steel', 'steel', ts=6.0)
    material('concrete_pad', 'concrete', ts=20.0)
    material('concrete_pier', 'pier', ts=12.0)
    material('tile_black', 'tiles', ts=6.0)
    material('metal_dark', color=(.08, .085, .09), rough=.45, metal=.8)
    material('metal_frame', color=(.55, .57, .58), rough=.5, metal=.7)
    material('glass_band', color=(.35, .5, .6), rough=.05, alpha=.55)
    material('emit_strip', color=(.6, .9, 1), emit=(.55, .9, 1), estr=16)
    material('emit_tether', color=(.7, .95, 1), emit=(.7, .95, 1), estr=14)
    material('emit_window', color=(.9, .8, .6), emit=(1, .82, .58), estr=4)
    material('emit_blink', color=(1, .2, .1), emit=(1, .1, .04), estr=30)
    material('emit_plume', color=(1, .7, .4), emit=(1, .62, .3), estr=40)

# ---------------------------------------------------------------- shapes
MW, MM, GW, MS, CP, TB = 'metal_white', 'metal_mirror', 'garden_wall', 'metal_steel', 'concrete_pad', 'tile_black'
CC = 'concrete_pier'
MD, FR, GB = 'metal_dark', 'metal_frame', 'glass_band'
ES, ET, EW, EB, EP = 'emit_strip', 'emit_tether', 'emit_window', 'emit_blink', 'emit_plume'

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

def shaft(H, R, twist, lobes, n=24, step=10., taper=.55, cx=0.0, cz=0.0, mirror_half=True, spin0=0.0):
    """Tapering, twisting tower skin; half the facets mirrored glazing, half planted terraces."""
    K = int(H / step)
    def ring(k):
        t = k * step / H; r = R * (1 - taper * t ** 1.4); a0 = spin0 + twist * t
        return [Vector((cx + r * (1 + .22 * cos(lobes * tau * i / n)) * cos(a0 + tau * i / n), k * step,
                        cz + r * (1 + .22 * cos(lobes * tau * i / n)) * sin(a0 + tau * i / n))) for i in range(n)]
    rows = [ring(k) for k in range(K + 1)]
    for k in range(K):
        for i in range(n):
            i2 = (i + 1) % n
            m = MM if (not mirror_half or (i * 2 // n) == 0) else GW
            face([rows[k][i], rows[k + 1][i], rows[k + 1][i2], rows[k][i2]], m)
    # Lit spines where glazing meets garden: they carry the silhouette through dawn haze.
    for i in (0, n // 2):
        for k in range(K):
            a, b = rows[k][i], rows[k + 1][i]
            c = Vector((cx, a.y, cz)); o = (a - c); o.y = 0; o = o.normalized() * .6
            t = (b - a).cross(o).normalized() * .9
            face([a + o - t, b + o - t, b + o + t, a + o + t], ES)
    return rows[-1]

def arcology(H, R, twist, lobes, x=0.0, z=0.0, spin0=0.0):
    lathe([(R * 1.9, -60), (R * 1.9, 0), (R * 1.55, 8), (R * 1.15, 22), (R * 1.02, 26)], CP, 24, cx=x, cz=z, caps=(0, 0))
    top = shaft(H, R, twist, lobes, cx=x, cz=z, spin0=spin0)
    rt = max((p - Vector((x, H, z))).length for p in top)
    # Sky gardens: terraces every ~70 m with a lit soffit.
    for k in range(1, int(H / 70)):
        y = k * 70.; t = y / H; r = R * (1 - .55 * t ** 1.4) * 1.22
        collar(y, r * .7, r + 4, 2.2, MW, 24, x, z); collar(y - .6, r + 3.4, r + 4.1, .6, ES, 24, x, z)
    lathe([(rt, H), (rt * .8, H + 14), (rt * .25, H + 40), (1.2, H + 70), (0, H + 95)], MW, 12, cx=x, cz=z)
    beacon((x, H + 97, z), 3.2)
    for k in range(3): beacon((x + rt * cos(k * tau / 3), H + 4, z + rt * sin(k * tau / 3)), 2.0)

# ---------------------------------------------------------------- arcologies
@obj
def Arcology_A():
    # 460 m twisted lens tower.
    arcology(460, 36, 1.3, 2)
    return emit('Arcology_A', 30)

@obj
def Arcology_B():
    # 380 m trefoil tower, counter-twisted.
    arcology(380, 40, -.7, 3)
    return emit('Arcology_B', 30)

@obj
def Arcology_C():
    # Twin 330 m blades joined by sky bridges.
    for s in (1, -1): arcology(330 - 40 * (s < 0), 19, .25 * s, 2, x=s * 34, spin0=pi / 2)
    for y in (120, 205, 262):
        box(0, y, 0, 52, 8, 14, MW); box(0, y - 4.2, 0, 52, .6, 14.4, ES)
        box(0, y + .6, 0, 50, 6, 12.6, GW)
    return emit('Arcology_C', 30)

# ---------------------------------------------------------------- space elevator
@obj
def ElevatorAnchor():
    # Ground station: stepped hexagonal platform, six buttresses converging on the tether spire.
    lathe([(210, -90), (210, 0), (196, 6), (190, 16), (150, 18), (146, 30), (100, 32)], CP, 6, caps=(0, 1))
    collar(15.5, 188, 192, 1.2, ES, 6)
    for i in range(6):
        a = tau * i / 6 + tau / 12; d = Vector((cos(a), 0, sin(a)))
        beam(d * 182 + Vector((0, 10, 0)), d * 30 + Vector((0, 230, 0)), 16, 11, MW)
        beam(d * 182 + Vector((0, 10, 0)), d * 120 + Vector((0, 70, 0)), 10, 16, MW)
        beacon(d * 150 + Vector((0, 72, 0)), 3.5)
        box(d.x * 170, 24, d.z * 170, 26, 16, 26, MM, -a)
    lathe([(60, 30), (52, 70), (34, 180), (26, 250), (30, 262), (30, 272), (18, 280), (10, 300)], MW, 18)
    for y in (110, 170, 230): collar(y, 38 - (y - 110) * .07, 58 - (y - 110) * .1, 6, MD, 24); collar(y + 6, 42 - (y - 110) * .07, 57 - (y - 110) * .1, 1, ES, 24)
    # Docking cradle for the climbers.
    for i in range(4):
        a = tau * i / 4; d = Vector((cos(a), 0, sin(a)))
        beam(d * 14 + Vector((0, 290, 0)), d * 22 + Vector((0, 345, 0)), 3, 3, FR)
    collar(343, 8, 24, 3, MW, 16)
    beacon((0, 350, 0), 4)
    return emit('ElevatorAnchor', 30)

@obj
def Tether3D():
    # The ribbon above the cradle: a lit core in a dark sheath, 2.4 km.
    tube((0, 300, 0), (0, 2700, 0), 2.2, ET, 6, caps=(0, 0))
    for y in range(400, 2700, 300): disc((0, y, 0), 3.4, MD, 6, 'Y', 6)
    return emit('Tether3D', 50)

@obj
def Climber():
    # 42 m climber, origin at its foot, around the tether.
    lathe([(3, 0), (6, 5), (7, 12), (7, 34), (5.5, 40), (3, 42)], MW, 12, caps=(0, 0))
    collar(22, 7.05, 7.3, 4, EW, 12)
    for i in range(3):
        a = tau * i / 3; disc((cos(a) * 7.6, 9, sin(a) * 7.6), 1.6, MD, 8, 'Y', 10)
    beacon((0, 43, 0), 1.6)
    return emit('Climber', 30)

# ---------------------------------------------------------------- spaceport
@obj
def LaunchTower():
    # 150 m lattice tower with a carriage of catch arms reaching over the mount (+X).
    s = 7.0; H = 150
    for cx, cz in ((s, s), (-s, s), (-s, -s), (s, -s)): beam((cx, 0, cz), (cx, H, cz), 2.0, 2.0, FR)
    for y in range(0, H, 15):
        for (ax, az), (bx, bz) in (((s, s), (-s, s)), ((-s, s), (-s, -s)), ((-s, -s), (s, -s)), ((s, -s), (s, s))):
            beam((ax, y, az), (bx, y + 15, bz), .9, .9, FR); beam((bx, y, bz), (ax, y + 15, az), .9, .9, FR)
        box(0, y, 0, 2 * s + 2, 1.2, 2 * s + 2, MD)
    box(0, H + 3, 0, 2 * s + 4, 6, 2 * s + 4, MW)
    tube((0, H + 6, 0), (0, H + 30, 0), .6, FR, 6); beacon((0, H + 31, 0), 2.6)
    # Carriage and chopstick arms.
    box(0, 112, 0, 18, 10, 18, MW)
    for zz in (6, -6):
        beam((8, 112, zz), (40, 112, zz * 1.9), 3.5, 6, MW)
        box(40, 112, zz * 1.9, 4, 6.5, 4, MD)
    beam((8, 96, 0), (24, 98, 0), 3, 3, MW)
    box(0, 4, 0, 26, 8, 26, CP)
    return emit('LaunchTower', 30)

@obj
def LaunchMount():
    # Orbital launch mount: ring table on six legs; the rocket stands on top at y=24.
    for i in range(6):
        a = tau * i / 6; tube((cos(a) * 9, 0, sin(a) * 9), (cos(a) * 7, 20, sin(a) * 7), 1.6, MW, 8)
    collar(20, 5.5, 11, 4, MS, 24)
    disc((0, .5, 0), 22, CP, 24, 'Y', 1.0)
    collar(.9, 21, 22.5, .3, ES, 24)
    return emit('LaunchMount', 30)

@obj
def Rocket():
    # 124 m stainless two-stage heavy lifter, origin at the engine plane.
    r = 4.5
    lathe([(3.6, -1.5), (4.3, 0), (r, 2)], MD, 24, caps=(1, 0))
    lathe([(r, 2), (r, 68)], MS, 24, caps=(0, 0))
    lathe([(r, 68), (r, 71)], MD, 24, caps=(0, 0))
    for i in range(4):
        a = tau * i / 4 + tau / 8; box(cos(a) * (r + 2.8), 64, sin(a) * (r + 2.8), 5.5, .5, 4.5, MD, -a)
    # Ship: windward half in black tiles.
    n = 24
    for j, (y0, y1) in enumerate(((71, 116),)):
        for i in range(n):
            a0 = tau * i / n; a1 = tau * (i + 1) / n
            m = TB if 3 <= i < 15 else MS
            P = lambda a, y: Vector((r * cos(a), y, r * sin(a)))
            face([P(a0, y0), P(a0, y1), P(a1, y1), P(a1, y0)], m)
    lathe([(r, 116), (4.0, 120), (2.8, 123), (1.2, 125.5), (0, 126.5)], MS, 24, caps=(0, 0))
    for y, w in ((112, 2.6), (76, 4.2)):
        for sgn in (1, -1): box(0, y, sgn * (r + w * .5), .5, 7 if y > 100 else 9, w, TB)
    return emit('Rocket', 30)

@obj
def Plume():
    # Lift-off flame below the engine plane, origin at the engines.
    lathe([(3.8, 0), (6.5, -10), (7.5, -30), (5, -55), (0, -75)], EP, 16, caps=(1, 0))
    return emit('Plume', 60)

@obj
def TankFarm():
    # Propellant farm: vertical tanks, spheres and pipe racks over an 80 x 60 m apron.
    disc((0, .4, 0), 52, CP, 24, 'Y', .8)
    for i in range(6):
        x = -30 + (i % 3) * 14; z = -12 + (i // 3) * 16
        lathe([(6, 0), (6, 38), (4.5, 42), (0, 43.5)], MW, 16, cx=x, cz=z, caps=(0, 0))
        collar(30, 6.02, 6.2, 1, ES, 16, x, z)
    for i in range(4):
        x = 18 + (i % 2) * 18; z = -10 + (i // 2) * 20
        sphere((x, 10, z), 8.5, MW, 16, 8)
        for k in range(4): tube((x + cos(k * tau / 4) * 6, 0, z + sin(k * tau / 4) * 6), (x + cos(k * tau / 4) * 6, 6, z + sin(k * tau / 4) * 6), .5, FR, 6)
    for z in (-24, 24): beam((-40, 6, z), (40, 6, z), 1.2, 1.2, MS)
    for x in range(-40, 41, 10): tube((x, 0, -24), (x, 6, -24), .4, FR, 4); tube((x, 0, 24), (x, 6, 24), .4, FR, 4)
    return emit('TankFarm', 30)

@obj
def LandingPad():
    # 90 m landing pad with a lit ring and target cross.
    disc((0, .6, 0), 45, CP, 32, 'Y', 1.2)
    collar(1.1, 40, 42, .25, ES, 32)
    for a in (0, pi / 2): box(0, 1.25, 0, 30, .2, 2.4, ES, a)
    for i in range(8): a = tau * i / 8; beacon((cos(a) * 44, 2, sin(a) * 44), .9)
    return emit('LandingPad', 30)

# ---------------------------------------------------------------- ridge pylons
@obj
def AtmoPylon():
    # 140 m atmosphere processor: three raked legs, scrubber collars, blinking crown.
    for i in range(3):
        a = tau * i / 3; tube((cos(a) * 16, -8, sin(a) * 16), (cos(a) * 3, 130, sin(a) * 3), 1.5, MW, 8, r2=.8)
    for y in (26, 52, 78, 104): rr = 16 - 13 * (y + 8) / 138; collar(y, rr - .6, rr + .6, 1.2, FR, 12)
    for y, rr in ((55, 9), (85, 7.5), (112, 6)):
        lathe([(rr * .6, y), (rr, y + 1.5), (rr, y + 7), (rr * .6, y + 8.5)], MW, 16, caps=(0, 0))
        collar(y + 3.5, rr + .05, rr + .25, 1.6, ES, 16)
    tube((0, 125, 0), (0, 150, 0), .5, FR, 6)
    beacon((0, 151, 0), 3)
    for i in range(3): a = tau * i / 3; disc((cos(a) * 16, -3, sin(a) * 16), 4, CP, 8, 'Y', 6)
    return emit('AtmoPylon', 30)

@obj
def WeatherMast():
    # 110 m weather mast with a phased-array disc and mid beacons.
    tube((0, -8, 0), (0, 100, 0), 2.2, MW, 10, r2=1.0)
    lathe([(0, 98), (16, 101), (16, 103), (3, 106), (0, 106.5)], MD, 24)
    collar(101, 16, 16.4, 2, ES, 24)
    for y in (40, 70): collar(y, 1.8, 4.5, 2, MW, 10); beacon((4.6, y + 1, 0), 1.8); beacon((-4.6, y + 1, 0), 1.8)
    beacon((0, 108.5, 0), 2.6)
    disc((0, -3, 0), 7, CP, 8, 'Y', 6)
    return emit('WeatherMast', 30)

# ---------------------------------------------------------------- maglev viaduct
@obj
def ViaductDeck():
    # 100 m box-girder span along Z, origin at the deck top centre; guideway and lit edges on top.
    side = cr([(0, -7), (2.6, -6.9), (3.6, -6), (4.3, -3), (5.2, -1.7), (6.5, -1.1)], 3) + [(6.5, 0)]
    sec = [(x, y) for x, y in side[1:]] + [(-x, y) for x, y in side[:0:-1]]
    sweep([(0, 0, 50), (0, 0, -50)], [(x, y) for x, y in sec], MW, caps=(1, 1))
    for x in (-2.2, 2.2): beam((x, .6, 50), (x, .6, -50), 1.4, 1.2, MD, caps=(0, 0))
    for x in (-6.45, 6.45): beam((x, -.5, 50), (x, -.5, -50), .2, .5, ES, caps=(0, 0))
    return emit('ViaductDeck', 30)

@obj
def ViaductPier():
    # Y pier hung from the deck origin: one straight tapered shaft, two arms, a crosshead and the deck's bearings.
    # The shaft runs 220 m down so it always reaches the valley floor.
    lathe([(5.2, -220), (3.4, -29)], CC, 40)
    for s in (1, -1):
        arm = cr([(0, -31, 3.3), (s * 1.3, -23, 2.6), (s * 3.2, -15, 2.0), (s * 4.7, -8, 1.8)], 5)
        sweep([(x, y, 0) for x, y, _ in arm], circ(1, 28), CC, up=Z, scale=[(w * .8, w) for _, _, w in arm])
    box(0, -7.9, 0, 13, 1.3, 5, CC)
    for x in (-2, 2):
        for z in (-1.4, 1.4): box(x, -7.1, z, 1.1, .4, 1.1, MD)
    beacon((0, -24, 3.6), .5)
    return emit('ViaductPier', 30)

@obj
def ViaductFoot():
    # Round pile cap at ground level, deep enough to close on a slope.
    lathe([(6.2, -48), (6.2, .5), (5.9, .8), (3, 1.0)], CC, 40)
    return emit('ViaductFoot', 30)

@obj
def PodTrain():
    # Four-car freight pod train, 84 m along -Z, origin at the bottom centre of the lead nose.
    for k in range(4):
        z0 = -k * 21.0
        prof = cr([(z0, .55), (z0 - 1, .82), (z0 - 3, .94), (z0 - 17, .94), (z0 - 19, .84), (z0 - 20, .6)] if k else [(z0, .1), (z0 - .8, .42), (z0 - 2.6, .7), (z0 - 6, .92), (z0 - 17, .94), (z0 - 19, .84), (z0 - 20, .6)], 3)
        path = [(0, 2 - .5 * (1 - s), z) for z, s in prof]
        sec = [(2.1 * copysign(abs(cos(a)) ** .55, cos(a)), 1.9 * copysign(abs(sin(a)) ** .55, sin(a))) for a in (tau * i / 28 for i in range(28))]
        sweep(path, sec, MW, scale=[s for _, s in prof], caps=(1, 1))
        if k: beam((0, 2, z0 + 1.4), (0, 2, z0 - .4), 2.2, 2.4, MD, c=.4)            # gangway bellows
        beam((0, 2.4, z0 - 4), (0, 2.4, z0 - 16), 4.3, .5, EW, caps=(0, 0))
        beam((0, .1, z0 - 2), (0, .1, z0 - 18), 3.2, .3, ES, caps=(0, 0))
    return emit('PodTrain', 30)

# ---------------------------------------------------------------- outposts
@obj
def Outpost():
    # Ranger / research outpost cantilevered over a cliff edge toward -Z; origin at the rock anchor.
    beam((0, -12, 7), (0, .8, 5), 7, 6, CP, up=X, c=1.2)                               # raked rock anchor under the root of the cabin
    box(0, 1.0, 4.5, 8.4, .5, 8, 'metal_dark')
    for x in (-3, 3): tube((x, -9, 9), (x * .8, 2, 2), .45, FR, 8)
    hull = cr([(4, .5, .5), (2.6, 2.1, 1.8), (0, 3.2, 2.65), (-3, 3.4, 2.8), (-14, 3.4, 2.8), (-17.5, 2.7, 2.2), (-20, 1.2, 1.0)], 3)
    sweep([(0, 4, z) for z, _, _ in hull], circ(1, 28), MW, scale=[(a, b) for _, a, b in hull], caps=(1, 1))
    sweep([(0, 4.4, -1), (0, 4.4, -16)], circ(1, 28), GB, scale=[(3.45, 1.0), (3.45, 1.0)], caps=(0, 0))
    beam((0, -6, 2), (0, 1.5, -12), 1.2, 1.2, FR)
    for z in (-3, -8.5, -14): sweep([(0, 4, z + .12), (0, 4, z - .12)], circ(1, 28), 'metal_dark', scale=[(3.5, 2.9)] * 2, caps=(1, 1))
    for x in (-3.4, 3.4):
        beam((x, 8.6, -2.6), (x, 8.6, -11.4), .1, .1, FR)
        for z in range(-11, -2, 2): beam((x, 7.5, z), (x, 8.6, z), .08, .08, FR)
    box(0, 7.4, -7, 7, .25, 9, 'metal_dark')
    beam((0, 1.1, -19.6), (0, 1.1, -2), .15, .3, ES, caps=(0, 0))
    tube((0, 7, 2), (0, 13, 2), .2, FR, 4); beacon((0, 13.4, 2), .7)
    return emit('Outpost', 30)

# ---------------------------------------------------------------- export and review
make_materials()
for fn in OBJECTS:
    if not ONLY or fn.__name__ in ONLY: fn()
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format='GLB', export_yup=True, export_apply=True,
                          export_image_format='JPEG', export_vertex_color='NONE', export_cameras=False, export_lights=False, export_animations=False)
for k, v in STATS.items(): print(f'TRIS {k:16s} {v}')
print('TRIS total', sum(STATS.values()))
print('GLB', os.path.abspath(OUT), os.path.getsize(os.path.abspath(OUT)) // 1024, 'KiB')
if os.environ.get('RENDER'):
    # One Eevee still per object for review: hazy daylight from the dawn side, three-quarter view.
    out = os.environ['RENDER']; os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    try: sc.render.engine = 'BLENDER_EEVEE_NEXT'
    except TypeError: sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 960, 960
    sc.world = bpy.data.worlds.new('w'); sc.world.use_nodes = True
    bg = next(n for n in sc.world.node_tree.nodes if n.type == 'BACKGROUND'); bg.inputs[0].default_value = (.55, .68, .85, 1); bg.inputs[1].default_value = .9
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 4; sun.rotation_euler = (radians(50), 0, radians(40)); sc.collection.objects.link(sun)
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam
    obs = [o for o in sc.objects if o.type == 'MESH']
    for o in obs:
        for p in obs: p.hide_render = p is not o
        bb = [o.matrix_world @ Vector(c) for c in o.bound_box]; lo = Vector([min(v[i] for v in bb) for i in range(3)]); hi = Vector([max(v[i] for v in bb) for i in range(3)])
        if o.name == 'Tether3D': lo.z, hi.z = 0, 600
        c = (lo + hi) / 2; r = (hi - lo).length / 2
        d = Vector((1, -1.3, .45)).normalized(); cam.location = c + d * r * 2.3; cam.data.clip_end = r * 10
        cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out, o.name + '.png'); bpy.ops.render.render(write_still=True)
shutil.rmtree(TEX, ignore_errors=True)
