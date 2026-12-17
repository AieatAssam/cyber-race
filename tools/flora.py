"""Natural-world library for THE PRESERVE. Run from the project root:
    python3 tools/polyhaven.py                              (once: fills nature/polyhaven/ with the pinned CC0 scans)
    blender -b --factory-startup --python tools/flora.py
Writes nature/flora.glb and surfaces/nature/*.png. Bark, rock, ground and leaves are Poly Haven scans (see
nature/CREDITS.md), graded to one temperate palette; rocks, boulders and ferns are decimated scan meshes; trees, cliffs
and the other understory keep grown geometry because no scan fits them. Authored in Blender Z-up metres; the exporter
converts to glTF Y-up, so Blender -Y (cliff fronts) becomes glTF +Z."""
import bpy, bmesh, glob, os, random, sys
import numpy as np
from math import *
from mathutils import Matrix, Vector, noise

bpy.ops.wm.read_factory_settings(use_empty=True)
ROOT = os.getcwd()
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import polyhaven
PH = polyhaven.CACHE
if not os.path.isdir(PH): raise SystemExit('nature/polyhaven is missing: run  python3 tools/polyhaven.py  first')
TMP = os.path.join(bpy.app.tempdir, 'flora_tex'); os.makedirs(TMP, exist_ok=True)
NAT = os.path.join(ROOT, 'surfaces', 'nature'); os.makedirs(NAT, exist_ok=True)
Z = Vector((0, 0, 1)); N = 1024
A3 = lambda *c: np.array(c, np.float32)

# ---------------------------------------------------------------- numpy texture kit
def fnoise(n, beta, seed, ax=1.0, ay=1.0, lo=0.0, hi=1e9):
    """Tileable spectral noise 0..1. Larger ax/ay stretches features along that axis."""
    f = np.fft.fft2(np.random.default_rng(seed).standard_normal((n, n)))
    fy = np.fft.fftfreq(n)[:, None] * n; fx = np.fft.fftfreq(n)[None, :] * n
    k = np.sqrt((fx * ax) ** 2 + (fy * ay) ** 2); k[0, 0] = 1
    amp = k ** (-beta / 2) * (np.hypot(fx, fy) >= lo) * (np.hypot(fx, fy) <= hi); amp[0, 0] = 0
    a = np.fft.ifft2(f * amp).real
    a0, a1 = np.percentile(a, (0.5, 99.5))
    return np.clip((a - a0) / (a1 - a0), 0, 1).astype(np.float32)


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def colmap(t, stops):
    xs = [s[0] for s in stops]
    return np.stack([np.interp(t, xs, [s[1][i] for s in stops]) for i in range(3)], -1).astype(np.float32)

def normal_map(h, depth):
    """h in 0..1 (or pixels with depth=1); depth = relief height in pixels. OpenGL +Y."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * .5 * depth; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * .5 * depth
    nz = 1 / np.sqrt(dx * dx + dy * dy + 1)
    return np.stack([-dx * nz * .5 + .5, -dy * nz * .5 + .5, nz * .5 + .5], -1)

def save(arr, path, alpha=None, data=False):
    """Row 0 of arr is the bottom of the image (v=0). Values are written as-is (sRGB bytes)."""
    h, w = arr.shape[:2]; px = np.ones((h, w, 4), np.float32); px[..., :3] = np.clip(arr, 0, 1)
    if alpha is not None: px[..., 3] = np.clip(alpha, 0, 1)
    img = bpy.data.images.new('tmp', w, h, alpha=alpha is not None)
    img.pixels.foreach_set(px.ravel()); img.filepath_raw = path
    img.file_format = 'JPEG' if path.endswith('.jpg') else 'PNG'
    img.save(quality=93); bpy.data.images.remove(img)
    img = bpy.data.images.load(path)
    if data: img.colorspace_settings.name = 'Non-Color'
    return img

# ---------------------------------------------------------------- Poly Haven scans
def load(path, w=None, h=None):
    """Image file -> float RGBA, row 0 at the bottom, sRGB bytes as stored."""
    img = bpy.data.images.load(path)
    if w: img.scale(w, h or w)
    W, H = img.size; a = np.empty(W * H * 4, np.float32); img.pixels.foreach_get(a); bpy.data.images.remove(img)
    return a.reshape(H, W, 4)

def resize(a, n):
    k = a.shape[0] // n
    if k >= 1 and a.shape[0] == n * k: return a.reshape(n, k, n, k, -1).mean((1, 3)).reshape((n, n) + a.shape[2:])
    return np.repeat(np.repeat(a, n // a.shape[0], 0), n // a.shape[0], 1)

def scan(aid, n=N, rx=1, ry=None, rot=False):
    """Seamless scan -> (albedo, GL normal map, height) at n px, repeated rx by ry times inside the tile."""
    ry = ry or rx
    def m(kind, flat=None):
        try: p = polyhaven.find(aid, kind)
        except FileNotFoundError:
            if flat is None: raise
            return np.full((n, n, 3), flat, np.float32)
        a = load(p, n // rx, n // ry)[..., :3]
        a = np.tile(np.rot90(a) if rot else a, (ry, rx, 1))
        if a.shape[0] == n and a.shape[1] == n: return a
        img = bpy.data.images.new('fit', a.shape[1], a.shape[0], float_buffer=True); px = np.ones(a.shape[:2] + (4,), np.float32); px[..., :3] = a
        img.pixels.foreach_set(px.ravel()); img.scale(n, n); px = np.empty(n * n * 4, np.float32); img.pixels.foreach_get(px); bpy.data.images.remove(img)
        return px.reshape(n, n, 4)[..., :3]                  # repeat counts that do not divide n
    alb = m('diff'); nrm = m('nor_gl'); h = m('disp', .5)[..., 0]
    if rot: nrm = np.stack([1 - nrm[..., 1], nrm[..., 0], nrm[..., 2]], -1)
    return alb, nrm, h

def grade(a, to=None, k=1.0, sat=1.0, con=1.0):
    """One palette for every source: saturation, contrast, then pull the mean colour a fraction k of the way to `to`."""
    g = a.mean(-1, keepdims=True); a = g + (a - g) * sat
    if con != 1: m = a.mean((0, 1)); a = m + (a - m) * con
    if to is not None: a = a * (A3(*to) / np.maximum(a.reshape(-1, 3).mean(0), 1e-3)) ** k
    return np.clip(a, 0, 1)

def rgba(aid, diff='diff', alpha='alpha'):
    """Foliage scan with its cut-out. Sets published without an alpha map sit on black and are keyed."""
    d = load(polyhaven.find(aid, diff))
    try: d[..., 3] = load(polyhaven.find(aid, alpha), d.shape[1], d.shape[0])[..., 0]
    except FileNotFoundError: d[..., 3] = sstep(.07, .16, d[..., :3].max(-1))
    return d

def mips(sp):
    """Premultiplied box mips, so a sprite stamped small neither aliases nor drags its dark surround in."""
    out = [sp]
    while min(sp.shape[:2]) >= 8:
        h, w = sp.shape[0] // 2 * 2, sp.shape[1] // 2 * 2; p = sp[:h, :w].copy(); p[..., :3] *= p[..., 3:]
        p = p.reshape(h // 2, 2, w // 2, 2, 4).mean((1, 3)); p[..., :3] /= np.maximum(p[..., 3:], 1e-4); sp = p; out.append(sp)
    return out

def trim(sp):
    r = np.where(sp[..., 3].max(1) > .5)[0]; c = np.where(sp[..., 3].max(0) > .5)[0]
    return sp[r[0]:r[-1] + 1, c[0]:c[-1] + 1]

def crop(img, x0, y0, x1, y1, turn=0):
    """One sprite from a rectangle given in 2048 px image coordinates, y down. turn rotates it so its base is at the bottom."""
    H = img.shape[0]; k = H / 2048
    return mips(np.rot90(trim(img[int(H - y1 * k):int(H - y0 * k), int(x0 * k):int(x1 * k)]), turn).copy())

def islands(img, minpx=40):
    """Every separate sprite on a sheet: connected components of the cut-out, found at reduced scale."""
    k = max(1, img.shape[0] // 256); h, w = img.shape[0] // k, img.shape[1] // k
    m = img[:h * k, :w * k, 3].reshape(h, k, w, k).max((1, 3)) > .5; lab = np.zeros((h, w), np.int32); out = []; n = 0
    for sy, sx in zip(*np.nonzero(m)):
        if lab[sy, sx]: continue
        n += 1; lab[sy, sx] = n; st = [(sy, sx)]; y0 = y1 = sy; x0 = x1 = sx
        while st:
            y, x = st.pop(); y0 = min(y0, y); y1 = max(y1, y); x0 = min(x0, x); x1 = max(x1, x)
            for yy in range(max(y - 1, 0), min(y + 2, h)):
                for xx in range(max(x - 1, 0), min(x + 2, w)):
                    if m[yy, xx] and not lab[yy, xx]: lab[yy, xx] = n; st.append((yy, xx))
        if (y1 - y0) * k < minpx and (x1 - x0) * k < minpx: continue
        sp = img[y0 * k:(y1 + 1) * k, x0 * k:(x1 + 1) * k].copy()
        sp[..., 3] *= np.repeat(np.repeat(lab[y0:y1 + 1, x0:x1 + 1] == n, k, 0), k, 1); out.append(mips(sp))
    return out

def flatten(a, keep=.25, cut=5):
    """Takes out a tile's broad light and dark patches: the part of a scan the eye catches when it repeats."""
    l = a.mean(-1); fy = np.fft.fftfreq(a.shape[0])[:, None] * a.shape[0]; fx = np.fft.fftfreq(a.shape[1])[None, :] * a.shape[1]
    low = np.fft.ifft2(np.fft.fft2(l) * (np.hypot(fx, fy) <= cut)).real
    return a * ((l.mean() / np.maximum(low, .02)) ** (1 - keep))[..., None]

def smean(m):
    p = m[min(3, len(m) - 1)]; return (p[..., :3] * p[..., 3:]).sum((0, 1)) / max(p[..., 3].sum(), 1e-4)

def plant_sprites(aid, px=640):
    """Side view of every plant in a scanned set under a white sky (albedo times ambient occlusion, straight alpha),
    framed so the stem base is at the bottom centre. Rendered once into the cache. Resets the Blender scene."""
    cdir = os.path.join(PH, '_render'); os.makedirs(cdir, exist_ok=True); paths = sorted(glob.glob(os.path.join(cdir, aid + '__*.png')))
    if not paths:
        bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=polyhaven.find(aid))
        sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = 48; sc.cycles.use_denoising = False
        sc.render.film_transparent = True; sc.render.resolution_x = sc.render.resolution_y = px; sc.render.resolution_percentage = 100
        sc.view_settings.view_transform = 'Standard'; sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'
        w = bpy.data.worlds.new('w'); sc.world = w
        if not w.node_tree: w.use_nodes = True
        next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND').inputs[0].default_value = (1, 1, 1, 1)
        cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = 'ORTHO'
        obs = sorted((o for o in sc.objects if o.type == 'MESH'), key=lambda o: o.name)
        for o in obs:
            for q in obs: q.hide_render = q is not o
            c = [o.matrix_world @ Vector(b) for b in o.bound_box]; og = o.matrix_world.translation
            sz = max(max(p.z for p in c) - og.z, 2 * max(abs(p.x - og.x) for p in c)) * 1.02
            cam.data.ortho_scale = sz; cam.location = (og.x, og.y - 20, og.z + sz / 2); cam.rotation_euler = (pi / 2, 0, 0)
            sc.render.filepath = os.path.join(cdir, f'{aid}__{o.name}.png'); bpy.ops.render.render(write_still=True)
        bpy.ops.wm.read_factory_settings(use_empty=True); paths = sorted(glob.glob(os.path.join(cdir, aid + '__*.png')))
    return [mips(load(p)) for p in paths]

def normal_variant(m):
    """Copy of material m that emits its camera-space shading normal as colour (OpenGL: +X image right, +Y image up),
    cut by the same alpha: a normal-map render pass that needs no compositor."""
    a = m.copy(); a.name = m.name + '|n'; nt = a.node_tree
    b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'); out = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')
    al = b.inputs['Alpha'].links[0].from_socket if b.inputs['Alpha'].links else None
    g = nt.nodes.new('ShaderNodeNewGeometry'); nn = b.inputs['Normal'].links[0].from_socket if b.inputs['Normal'].links else g.outputs['Normal']
    fl = nt.nodes.new('ShaderNodeMath'); fl.operation = 'MULTIPLY_ADD'; nt.links.new(g.outputs['Backfacing'], fl.inputs[0]); fl.inputs[1].default_value = -2; fl.inputs[2].default_value = 1
    sv = nt.nodes.new('ShaderNodeVectorMath'); sv.operation = 'SCALE'; nt.links.new(nn, sv.inputs[0]); nt.links.new(fl.outputs[0], sv.inputs['Scale'])
    vt = nt.nodes.new('ShaderNodeVectorTransform'); vt.vector_type = 'NORMAL'; vt.convert_from = 'WORLD'; vt.convert_to = 'CAMERA'; nt.links.new(sv.outputs[0], vt.inputs[0])
    mp = nt.nodes.new('ShaderNodeVectorMath'); mp.operation = 'MULTIPLY_ADD'; nt.links.new(vt.outputs[0], mp.inputs[0]); mp.inputs[1].default_value = (.5, .5, -.5); mp.inputs[2].default_value = (.5, .5, .5)
    em = nt.nodes.new('ShaderNodeEmission'); nt.links.new(mp.outputs[0], em.inputs[0])
    tr = nt.nodes.new('ShaderNodeBsdfTransparent'); mx = nt.nodes.new('ShaderNodeMixShader')
    if al: nt.links.new(al, mx.inputs[0])
    else: mx.inputs[0].default_value = 1
    nt.links.new(tr.outputs[0], mx.inputs[1]); nt.links.new(em.outputs[0], mx.inputs[2]); nt.links.new(mx.outputs[0], out.inputs['Surface'])
    return a

def two_pass(sc, path, obs):
    """Renders the current camera twice: albedo x sky occlusion under a white sky (8-bit sRGB PNG) and camera-space normals (8-bit, raw values)."""
    w = sc.world; bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND'); keep = {}
    for o in obs:
        keep[o] = list(o.data.materials)
    sc.render.image_settings.color_depth = '8'; bg.inputs[0].default_value = (1, 1, 1, 1); sc.view_settings.view_transform = 'Standard'
    sc.render.filepath = path + '_alb.png'; bpy.ops.render.render(write_still=True)
    alt = {}
    for o in obs:
        for k, m in enumerate(o.data.materials):
            if m.name not in alt: alt[m.name] = normal_variant(m)
            o.data.materials[k] = alt[m.name]
    bg.inputs[0].default_value = (0, 0, 0, 1); sc.view_settings.view_transform = 'Raw'
    sc.render.filepath = path + '_nrm.png'; bpy.ops.render.render(write_still=True)
    for o, ms in keep.items():
        for k, m in enumerate(ms): o.data.materials[k] = m
    for a in alt.values(): bpy.data.materials.remove(a)

VIEWS = {'top': ((1, 0, 0), (0, 0, 1)), 'side': ((1, 0, 0), (0, -1, 0)), 'tq': ((1, 0, 0), (0, -.6, .8))}   # (image up, toward camera) in the bough frame
def bough_sprites(aid, objn, picks, px=1024, reach=.025):
    """Whole real branches of a scanned sapling as card sprites. Each pick (z0, z1, phi) takes the loose parts of the
    sapling that start at the trunk inside that height band and azimuth, plus the twigs and needle tufts hanging on them;
    the branch is turned to point +X from its attachment and rendered orthographically top / side / three-quarter (two_pass).
    Cached in nature/polyhaven/_render. Returns [{view: (rgba, normal rgb, metres per tile, attach u, attach v)}]."""
    import json
    from mathutils.kdtree import KDTree
    cdir = os.path.join(PH, '_render'); os.makedirs(cdir, exist_ok=True); meta = os.path.join(cdir, f'{aid}__{objn}__boughs.json')
    key = repr((picks, px, reach, 5))
    if not (os.path.exists(meta) and json.load(open(meta)).get('key') == key):
        bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=polyhaven.find(aid))
        for o in list(bpy.data.objects):
            if o.type == 'MESH' and o.name != objn: bpy.data.objects.remove(o)
        src = bpy.data.objects[objn]; src.data.transform(src.matrix_world); src.matrix_world = Matrix(); src.hide_render = True
        sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = 48; sc.cycles.use_denoising = False; sc.cycles.transparent_max_bounces = 64
        sc.render.film_transparent = True; sc.render.resolution_x = sc.render.resolution_y = px; sc.render.resolution_percentage = 100
        sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'
        w = bpy.data.worlds.new('w'); sc.world = w
        if not w.node_tree: w.use_nodes = True
        cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = 'ORTHO'; cam.data.clip_end = 200
        me0 = src.data; co = np.empty(len(me0.vertices) * 3, np.float32); me0.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
        axy = np.median(co[co[:, 2] < co[:, 2].min() + .3][:, :2], 0)
        C = np.empty(len(me0.polygons) * 3, np.float32); me0.polygons.foreach_get('center', C); C = C.reshape(-1, 3)
        r = np.hypot(C[:, 0] - axy[0], C[:, 1] - axy[1]); az = np.arctan2(C[:, 1] - axy[1], C[:, 0] - axy[0]); out = {}
        for i, (z0, z1, phi) in enumerate(picks):
            keep = (np.abs((az - phi + pi) % tau - pi) < .9) & (C[:, 2] > z0 - 1.2) & (C[:, 2] < z1 + .5) & (r > .16)
            ob = src.copy(); ob.data = me0.copy(); sc.collection.objects.link(ob); ob.hide_render = False
            bm = bmesh.new(); bm.from_mesh(ob.data); bm.faces.ensure_lookup_table()
            bmesh.ops.delete(bm, geom=[f for f, k in zip(bm.faces, keep) if not k], context='FACES'); bm.faces.ensure_lookup_table(); bm.verts.ensure_lookup_table()
            lab = {}; parts = []
            for f in bm.faces:                                                       # loose parts by flood fill
                if f.index in lab: continue
                st = [f]; lab[f.index] = len(parts); vs = set()
                while st:
                    g = st.pop(); vs.update(v.index for v in g.verts)
                    for e in g.edges:
                        for h in e.link_faces:
                            if h.index not in lab: lab[h.index] = len(parts); st.append(h)
                parts.append(np.array(sorted(vs)))
            V = np.array([v.co[:] for v in bm.verts], np.float32); pr = np.hypot(V[:, 0] - axy[0], V[:, 1] - axy[1])
            paz = np.arctan2(V[:, 1] - axy[1], V[:, 0] - axy[0])
            # the scan is a soup of small pieces: seed with the pieces at the trunk in the band, then grow through touching pieces
            mins = [p[np.argmin(pr[p])] for p in parts]
            sel = [k for k, j in enumerate(mins) if pr[j] < .42 and z0 < V[j, 2] < z1 and abs((paz[j] - phi + pi) % tau - pi) < .4]
            if not sel: raise SystemExit(f'bough pick {picks[i]} of {objn} meets no branch at the trunk')
            ss = set(sel); new = list(sel)
            for it in range(40):
                kd = KDTree(sum(len(parts[k]) for k in new))
                for k in new:
                    for vi in parts[k]: kd.insert(V[vi], vi)
                kd.balance(); new = []
                for k, p in enumerate(parts):
                    if k in ss: continue
                    if any(kd.find(V[vi])[2] < reach for vi in p[:: max(1, len(p) // 12)]): new.append(k); ss.add(k)
                if not new: break
            sel = sorted(ss)
            if os.environ.get('FLORA_DBG'): print('GROW', i, len(sel), 'of', len(parts), 'iters', it)
            keepv = np.zeros(len(V), bool)
            for k in sel: keepv[parts[k]] = True
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keepv[v.index]], context='VERTS'); bm.to_mesh(ob.data); bm.free()
            me = ob.data; vv = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get('co', vv); vv = vv.reshape(-1, 3)
            at = vv[np.argmin(np.hypot(vv[:, 0] - axy[0], vv[:, 1] - axy[1]))]
            me.transform(Matrix.Rotation(-phi, 4, 'Z') @ Matrix.Translation((-axy[0], -axy[1], -float(at[2]))))
            me.vertices.foreach_get('co', vv.ravel()); out[i] = {}
            for view, (yc, zc) in VIEWS.items():
                yc = Vector(yc); zc = Vector(zc).normalized(); xc = yc.cross(zc).normalized(); yc = zc.cross(xc)
                q = vv @ np.array([xc, yc], np.float32).T; lo = np.minimum(q.min(0), 0); hi = np.maximum(q.max(0), 0)
                L = float(max(hi - lo)) * 1.03; c = (lo + hi) / 2                     # square frame on the projected bounds
                cam.data.ortho_scale = L; cam.matrix_world = Matrix.Translation(xc * float(c[0]) + yc * float(c[1]) + zc * 50) @ Matrix((xc, yc, zc)).transposed().to_4x4()
                two_pass(sc, os.path.join(cdir, f'{aid}__{objn}__{i}_{view}'), [ob])
                out[i][view] = (L, .5 - float(c[0]) / L, .5 - float(c[1]) / L)        # attachment point in tile uv
            print('bough', aid, objn, i, len(me.polygons), 'faces', [round(out[i][v][0], 2) for v in VIEWS])
            bpy.data.objects.remove(ob)
        json.dump({'key': key, 'boughs': out}, open(meta, 'w'))
        bpy.ops.wm.read_factory_settings(use_empty=True)
    res = []
    for i, d in sorted(json.load(open(meta))['boughs'].items(), key=lambda t: int(t[0])):
        e = {}
        for view, (L, au, av) in d.items():
            p = os.path.join(cdir, f'{aid}__{objn}__{i}_{view}')
            e[view] = (load(p + '_alb.png'), load(p + '_nrm.png')[..., :3], L, au, av)
        res.append(e)
    return res

def bough_atlas(name, boughs, layout, tgt, tip, px=1024, seed=1):
    """2 x 2 atlas of real-branch tiles with matching normal maps. layout[i] lists the stamps for tile i:
    (bough, view, x, y, angle, size) puts that render's attachment at (x, y) (tile fractions), turned by angle and
    scaled so the bough's frame spans `size` tiles. Colour is graded to tgt (sRGB mean); the outer third lifts toward
    tip; the inner part darkens (interior occlusion). Returns (albedo, normal) images and per tile (metres per tile,
    attach u, attach v) of the first stamp."""
    W = 2 * px; rgb = np.zeros((W, W, 3), np.float32); nrm = np.zeros((W, W, 3), np.float32); nrm[:] = (.5, .5, 1); al = np.zeros((W, W), np.float32)
    meta = []; rnd = random.Random(seed); g = (np.arange(px) + .5) / px
    for ti, stamps in enumerate(layout):
        x0 = (ti % 2) * px; y0 = (ti // 2) * px; T = rgb[y0:y0 + px, x0:x0 + px]; Tn = nrm[y0:y0 + px, x0:x0 + px]; Ta = al[y0:y0 + px, x0:x0 + px]
        for si, (bi, view, x, y, ang, size) in enumerate(stamps):
            sa, sn_, L, au, av = boughs[bi][view]; sh = sa.shape[0]
            if x is None: x, y = au, av                                                     # the render's own framing
            if si == 0: meta.append((L / size, x, y))
            ca, sa_ = cos(ang), sin(ang); X = g[None, :] - x; Y = g[:, None] - y
            u = (X * ca + Y * sa_) / size + au; v = (-X * sa_ + Y * ca) / size + av          # tile -> source uv
            inside = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
            iu = np.clip((u * sh).astype(int), 0, sh - 1); iv = np.clip((v * sh).astype(int), 0, sh - 1)
            a = sa[iv, iu, 3] * inside; c = sa[iv, iu, :3].copy(); n = sn_[iv, iu] * 2 - 1
            n = np.stack([n[..., 0] * ca - n[..., 1] * sa_, n[..., 0] * sa_ + n[..., 1] * ca, n[..., 2]], -1)
            d = np.clip(np.hypot(u - au, v - av) / max(1e-3, np.hypot(.5, 1 - av)), 0, 1)                   # 0 at the attachment, 1 at the tip
            k = (.55 + .45 * sstep(0, .55, d))[..., None] * (1 + sstep(.5, 1, d)[..., None] * (A3(*tip) - 1))
            c = c * k * rnd.uniform(.92, 1.08); a = a[..., None]
            T[:] = T * (1 - a) + c * a; Tn[:] = Tn * (1 - a) + (n * .5 + .5) * a; Ta[:] = np.maximum(Ta, a[..., 0])
    lit = al > .5; mean = rgb[lit].mean(0); rgb = rgb * (A3(*tgt) / np.maximum(mean, 1e-3)); rgb = np.clip(rgb, 0, 1)
    fill = rgb[lit].mean(0); rgb[~lit] = fill; nrm[al < .02] = (.5, .5, 1)
    for i in range(len(layout), 4): meta.append((1, .5, 0))
    return save(rgb, os.path.join(TMP, name + '_albedo.png'), alpha=al), save(nrm, os.path.join(TMP, name + '_normal.jpg'), data=True), meta

class Canvas:
    """Painter with colour, coverage and height (pixels) layers; y is up."""
    def __init__(s, w, h, bg, wrap=False):
        s.w, s.hh, s.wrap = w, h, wrap
        s.rgb = np.empty((h, w, 3), np.float32); s.rgb[:] = bg
        s.a = np.zeros((h, w), np.float32); s.h = np.zeros((h, w), np.float32)
    def win(s, x0, x1, y0, y1):
        xs = np.arange(int(floor(x0)), int(ceil(x1)) + 1); ys = np.arange(int(floor(y0)), int(ceil(y1)) + 1)
        if s.wrap: return xs, ys, xs % s.w, ys % s.hh
        xs = xs[(xs >= 0) & (xs < s.w)]; ys = ys[(ys >= 0) & (ys < s.hh)]
        return xs, ys, xs, ys
    def blend(s, yi, xi, cov, col, hh):
        ix = np.ix_(yi, xi); c = cov[..., None]
        s.rgb[ix] = s.rgb[ix] * (1 - c) + col * c
        s.a[ix] = np.maximum(s.a[ix], cov); s.h[ix] = s.h[ix] * (1 - cov) + hh * cov
    def seg(s, x0, y0, x1, y1, w0, w1, col, h=0.0, col2=None):
        pad = max(w0, w1) + 1.5
        xs, ys, xi, yi = s.win(min(x0, x1) - pad, max(x0, x1) + pad, min(y0, y1) - pad, max(y0, y1) + pad)
        if not len(xs) or not len(ys): return
        X = xs[None, :] - x0; Y = ys[:, None] - y0; dx = x1 - x0; dy = y1 - y0
        t = np.clip((X * dx + Y * dy) / (dx * dx + dy * dy + 1e-9), 0, 1)
        d = np.hypot(X - t * dx, Y - t * dy); w = w0 + (w1 - w0) * t
        cov = np.clip(w - d + .5, 0, 1)
        prof = np.sqrt(np.clip(1 - (d / np.maximum(w, .3)) ** 2, 0, 1))
        c = col if col2 is None else col + (col2 - col) * t[..., None]
        s.blend(yi, xi, cov, c * (.7 + .3 * prof[..., None]), h + prof * w)
    def stroke(s, pts, col, h=0.0, col2=None):
        n = len(pts) - 1
        for i in range(n):
            a, b = pts[i], pts[i + 1]
            c = col if col2 is None else col + (col2 - col) * (i / n)
            s.seg(a[0], a[1], b[0], b[1], a[2], b[2], c, h)
    def sprite(s, m, x, y, ang, L, W=None, tint=1.0, h=0.0, mirror=False):
        """Stamps scanned sprite mips m with the base centre at (x, y) and the up axis along ang; L is its height in pixels."""
        sp = m[min(len(m) - 1, max(0, int(log2(max(m[0].shape[0] / max(L, 1), 1)))))]; sh, sw = sp.shape[:2]
        W = W or L * sw / sh; ca, sa = cos(ang), sin(ang); r = hypot(L, W / 2) + 2
        xs, ys, xi, yi = s.win(x + ca * L / 2 - r, x + ca * L / 2 + r, y + sa * L / 2 - r, y + sa * L / 2 + r)
        if not len(xs) or not len(ys): return
        X = xs[None, :] - x; Y = ys[:, None] - y
        u = (X * ca + Y * sa) / L; v = (X * sa - Y * ca) / W * (-1 if mirror else 1) + .5
        px = sp[np.clip((u * sh).astype(int), 0, sh - 1), np.clip((v * sw).astype(int), 0, sw - 1)]
        s.blend(yi, xi, px[..., 3] * ((u >= 0) & (u < 1) & (v >= 0) & (v < 1)), px[..., :3] * tint, h + px[..., :3].mean(-1) * 5)
    def leaf(s, x, y, ang, L, W, col, shape=0, h=0.0):
        """0 ovate, 1 lance, 2 lobed oak, 3 serrate birch, 4 round, 5 petal."""
        ca, sa = cos(ang), sin(ang); r = max(L, W) + 2
        xs, ys, xi, yi = s.win(x + ca * L / 2 - r, x + ca * L / 2 + r, y + sa * L / 2 - r, y + sa * L / 2 + r)
        if not len(xs) or not len(ys): return
        X = xs[None, :] - x; Y = ys[:, None] - y
        u = (X * ca + Y * sa) / L; v = np.abs(-X * sa + Y * ca); uc = np.clip(u, 0, 1)
        if shape == 0: wf = np.sin(pi * uc ** .8) ** .9
        elif shape == 1: wf = np.sin(pi * uc ** .7)
        elif shape == 2: wf = np.sin(pi * uc ** .85) ** .5 * (.68 + .32 * np.cos(uc * tau * 3.3 + .6))
        elif shape == 3: wf = np.clip(2.6 * uc ** .5 * (1 - uc) ** .9, 0, 1) * (1 + .1 * np.sin(uc * 50))
        elif shape == 4: wf = np.sqrt(np.clip(1 - (2 * uc - 1) ** 2, 0, 1))
        else: wf = np.sin(pi * uc ** 1.6) ** .8
        hw = W * .5 * wf
        cov = np.clip(hw - v + .5, 0, 1) * (u >= 0) * (u <= 1)
        rel = np.clip(v / np.maximum(hw, .5), 0, 1)
        shade = .78 + .22 * (1 - rel) + .1 * (uc - .5)
        if shape != 4 or W > 30:
            shade = shade + .22 * np.clip(1.1 - v, 0, 1) * (W > 5)                         # midrib
            if W > 13: shade = shade - .1 * (np.sin(u * L * .6 - v * .9) > .9) * (rel < .9)  # lateral veins
        s.blend(yi, xi, cov, col * shade[..., None], h + v * .3 - rel * rel * W * .1)

# ---------------------------------------------------------------- tileable surfaces
def moss_layer(seed):
    m = fnoise(N, 1.3, seed, lo=10)
    return colmap(m, [(0, (.05, .08, .03)), (.45, (.13, .19, .06)), (.8, (.22, .28, .09)), (1, (.33, .36, .14))]), m


def skirt(seed):
    """Moss cover for bark: one patch per tile, thick near v=0, ragged fade upward, gone at every tile edge."""
    v, u = np.mgrid[0:N, 0:N] / N; a = fnoise(N, 2.5, seed, hi=5); b = fnoise(N, 2.5, seed + 1, hi=5)
    return sstep(0, .05, v) * (1 - sstep(.12, .68, v * (.7 + .6 * a))) * sstep(0, .03, 1 - v) * (1 - sstep(.2, .74, np.abs(2 * u - 1) * (.75 + .5 * b)))

def mossy(alb, h, seed, cover):
    """Moss wherever noise falls under cover; cover 0 stays bare, so a material seam placed there is invisible."""
    n = alb.shape[0]; up = (lambda x: resize(x, n)) if n != N else (lambda x: x)   # masks are made at N and enlarged for 2k bark
    ma, mh = moss_layer(seed + 1); ma = up(ma) * (.6 + .4 * h[..., None]); mh = up(mh)
    nz = .6 * fnoise(N, 2.2, seed, lo=3, hi=30) + .4 * fnoise(N, 1.4, seed + 2, lo=20) + .15 * (resize(h, N) - .5)
    m = sstep(-.06, .1, cover * 1.3 - nz - .14)
    lich = up((sstep(.72, .8, fnoise(N, 2.0, seed + 3, lo=12, hi=70)) * sstep(0, .1, cover) * (1 - m) * .3))[..., None]; m = up(m)
    alb = alb * (1 - lich) + A3(.52, .57, .44) * lich
    rim = (sstep(0, .5, m) * (1 - m))[..., None]                                  # damp shadow line under the cushion edge
    return (alb * (1 - .45 * rim)) * (1 - m[..., None]) + ma * m[..., None], h * (1 - m) + (h * .4 + .4 + .3 * mh) * m, m

def tex_bark_sequoia(N=N):
    """Fibrous, deeply furrowed red bark: wandering V furrows between rounded ridges, stringy fibre, furrow shadow baked into the albedo."""
    x = np.arange(N)[None, :] / N; w1 = fnoise(N, 2.6, 1, ay=4, lo=1, hi=4) - .5; w2 = fnoise(N, 2.4, 5, ay=5, lo=2, hi=10) - .5
    fib = fnoise(N, 1.5, 2, ay=26, lo=20, hi=140); fine = fnoise(N, .9, 3, ay=45, lo=90)
    s1 = np.abs(np.sin(pi * (7 * x + .8 * w1))); s2 = np.abs(np.sin(pi * (19 * x + 1.1 * w2 + .8 * w1)))
    r2 = 1 - (1 - s2 ** .6) * sstep(.35, .65, fnoise(N, 2.2, 8, ay=3, lo=2, hi=12))     # minor furrows come and go, so plates interweave
    brk = sstep(.8, .9, fnoise(N, 2, 6, ax=5, lo=10, hi=60))                            # fibres peeling across the grain
    h = np.clip(s1 ** .55 * (.5 + .3 * r2) + .16 * fib + .08 * (fine - .5) - .08 * brk, 0, 1)
    t = np.clip(.5 * h + .3 * fib + .2 * fine, 0, 1)
    alb = colmap(t, [(0, (.16, .07, .05)), (.35, (.33, .15, .09)), (.65, (.47, .24, .14)), (1, (.60, .36, .24))])
    alb = alb * ((.38 + .62 * sstep(0, .35, s1)) * (.6 + .4 * sstep(.2, .8, r2)) * (.8 + .4 * fnoise(N, 2, 4, lo=1, hi=6)))[..., None]
    grey = (sstep(.6, .85, fnoise(N, 2.2, 7, lo=2, hi=10)) * sstep(.5, .9, h) * .45)[..., None]   # weathered ridge tops
    alb = alb * (1 - grey) + alb.mean(-1, keepdims=True) * A3(1.25, 1.1, 1.0) * grey
    return alb * .86 + alb.mean(-1, keepdims=True) * .14, h


def tex_bark_birch():
    band = fnoise(N, 2.0, 9, ax=14, lo=3); fine = fnoise(N, 1.0, 10, ax=20, lo=30)
    c = Canvas(N, N, 0, wrap=True)
    c.rgb = colmap(band * .7 + fine * .3, [(0, (.66, .63, .57)), (.5, (.84, .82, .76)), (1, (.93, .92, .88))]); c.h[:] = band * 2
    rnd = random.Random(11)
    for i in range(700):                                   # lenticels
        x, y = rnd.random() * N, rnd.random() * N; L = rnd.uniform(6, 46)
        c.seg(x, y, x + L, y + rnd.uniform(-1, 1), rnd.uniform(.7, 2), .5, A3(.16, .13, .11) * rnd.uniform(.6, 1.4), h=-1.5)
    scar = sstep(.74, .82, fnoise(N, 2.4, 12, ax=2.2, lo=2, hi=24)); rough = fnoise(N, 1.2, 13, lo=20)
    alb = c.rgb * (1 - scar[..., None]) + colmap(rough, [(0, (.04, .04, .04)), (1, (.22, .19, .16))]) * scar[..., None]
    return alb, c.h / 4 + .35 - scar * (.3 * rough + .1)


def tex_endgrain():
    y, x = (np.mgrid[0:512, 0:512].astype(np.float32) - 256) / 256
    w = fnoise(512, 2.4, 18, lo=1, hi=12) - .5
    r = np.hypot(x, y) + w * .08; ang = np.arctan2(y, x)
    ring = .5 + .5 * np.sin(r * 150 + 6 * fnoise(512, 2, 19, hi=6)); ray = fnoise(512, 1.5, 20, lo=30)
    crack = np.clip(1 - np.abs(np.sin(ang * 3.5 + w * 3)) * 40 * (1.15 - np.clip(r, 0, 1)), 0, 1) * sstep(.1, .5, r)
    t = np.clip(.55 * ring + .2 * ray + .25 * sstep(.9, .2, r), 0, 1)
    alb = colmap(t, [(0, (.30, .17, .10)), (.5, (.50, .31, .19)), (1, (.66, .46, .30))]) * (1 - .8 * crack[..., None])
    alb *= (.75 + .25 * fnoise(512, 2, 21, hi=10))[..., None]
    return alb, np.clip(.5 + .2 * ring - .5 * crack, 0, 1)






def tex_snow():
    h = np.clip(.8 * fnoise(N, 3.0, 80, lo=1, hi=14) + .16 * fnoise(N, 2.5, 81, ax=4, lo=6, hi=50) + .06 * fnoise(N, .8, 82, lo=60), 0, 1)
    alb = colmap(h, [(0, (.76, .82, .92)), (.5, (.90, .93, .97)), (1, (.98, .99, 1.0))])
    alb += (np.random.default_rng(83).random((N, N)) > .997)[..., None] * .06
    return alb, h

# ---------------------------------------------------------------- leaf atlases
def draw_spray(c, x, y, a, S, rnd, P):
    """Recursive branchlet with leaves or needle fans. All sizes are fractions of S."""
    stems = []; leaves = []; gap = P['gap'] * S
    def twig(x, y, a, L, w, d):
        n = max(3, int(L / min(S * .035, gap))); step = L / n; pts = [(x, y, w)]
        acc = rnd.random() * gap; side = rnd.choice((-1, 1)); bend = rnd.uniform(-1, 1) * P['bend']
        ns = P['nsub'][len(P['nsub']) - d] if d > 0 else 0; s0, s1 = P.get('sr', (.15, .9))
        subs = {int(n * (s0 + (s1 - s0) * (k + rnd.random() * .6) / ns)) for k in range(ns)}
        for i in range(n):
            t = (i + 1) / n; a += bend / n + rnd.uniform(-1, 1) * P['wob']
            x += cos(a) * step; y += sin(a) * step; pts.append((x, y, max(w * (1 - .8 * t), .6)))
            if d == 0 or P.get('leafall'):
                acc += step
                while acc >= gap:
                    acc -= gap
                    for sd in ((-1, 1) if P['per'] == 2 else (side,)):
                        leaves.append((x, y, a + sd * P['la'] * rnd.uniform(.7, 1.3), 1 - .35 * t))
                    side = -side
            if i in subs:
                if P.get('oneside') and d == len(P['nsub']): side = P['oneside']
                sl = P['slf'](t) if 'slf' in P else P['sl'] * (1 - .5 * t)
                for sd in ((-1, 1) if P.get('pairs') else (side,)):
                    twig(x, y, a + sd * P['sa'] * rnd.uniform(.8, 1.2), L * sl * rnd.uniform(.85, 1.1), max(w * .55, .7), d - 1)
                side = -side
        stems.append(pts); leaves.append((x, y, a, .9))
    twig(x, y, a, P.get('len', .86) * S, P['tw'] * S, len(P['nsub']))
    for pts in stems: c.stroke(pts, A3(*P['twc']), h=0)
    rnd.shuffle(leaves); cols = [A3(*k) for k in P['cols']]
    for x, y, la, sz in leaves:
        col = rnd.choice(cols) * rnd.uniform(.82, 1.15)
        if P.get('needles'):
            for k in range(P['needles']):
                an = la + rnd.uniform(-.55, .55); L = P['ll'] * S * sz * rnd.uniform(.7, 1.1)
                c.seg(x, y, x + cos(an) * L, y + sin(an) * L, P.get('nw', 1.1), .5, col * rnd.uniform(.8, 1.1), h=rnd.uniform(0, 3), col2=col * 1.35)
        elif P.get('spr'):                                   # scanned leaves take the palette colour and keep their own veins and blemishes
            m = rnd.choice(P['spr']); c.sprite(m, x, y, la, P['ll'] * S * sz * rnd.uniform(.8, 1.15), P['lw'] * S * sz * rnd.uniform(.85, 1.15),
                                               col / smean(m), h=rnd.uniform(0, 2.5), mirror=rnd.random() < .5)
        else:
            c.leaf(x, y, la, P['ll'] * S * sz * rnd.uniform(.8, 1.15), P['lw'] * S * sz * rnd.uniform(.85, 1.15), col, P['shape'], h=rnd.uniform(0, 2.5))

def spray_tile(P): return lambda c, rnd: draw_spray(c, c.w / 2, 3, pi / 2 + rnd.uniform(-.06, .06), c.hh, rnd, P)
def fan_tile(P, k=3, spread=.42, sc=.82):
    def f(c, rnd):
        for i in range(k):
            draw_spray(c, c.w / 2, 3, pi / 2 + spread * (i - (k - 1) / 2) + rnd.uniform(-.08, .08), c.hh * sc * (1 if i == k // 2 else .82), rnd, P)
    return f
def clump_tile(P, k=9, sc=.56):
    def f(c, rnd):
        for i in range(k):
            a = tau * i / k + rnd.uniform(-.3, .3)
            draw_spray(c, c.w / 2 + cos(a) * c.w * .04, c.hh / 2 + sin(a) * c.hh * .04, a, c.hh * sc, rnd, P)
    return f

P_OAK = dict(nsub=[5, 2], sa=.85, sl=.5, bend=.5, wob=.07, gap=.05, per=1, la=.9, ll=.105, lw=.062, shape=2, tw=.011, twc=(.20, .16, .12),
             cols=[(.20, .31, .09), (.25, .37, .11), (.31, .43, .14), (.36, .45, .16)])
P_BIRCH = dict(nsub=[6, 2], sa=.7, sl=.55, bend=.9, wob=.08, gap=.042, per=1, la=1.0, ll=.07, lw=.055, shape=3, tw=.006, twc=(.16, .11, .09),
               cols=[(.33, .46, .13), (.40, .52, .16), (.47, .56, .19), (.55, .58, .20)])
P_PINE = dict(nsub=[14, 3], sa=.9, sl=.34, bend=.3, wob=.04, gap=.014, per=2, la=.75, ll=.075, needles=4, leafall=1, shape=1, lw=0, tw=.012, twc=(.22, .16, .12),
              cols=[(.06, .14, .10), (.09, .18, .12), (.12, .22, .14), (.08, .17, .14)])
P_PINE_SIDE = dict(P_PINE, nsub=[11, 3], oneside=1, sa=1.0, sl=.5)             # bough seen from the side: branchlets hang below the stem
P_SEQ = dict(nsub=[14, 8, 3], sa=.7, sl=.42, bend=.5, wob=.05, gap=.0095, per=2, la=.5, ll=.026, lw=.016, shape=0, leafall=1, tw=.008, twc=(.25, .17, .11),
             cols=[(.16, .27, .13), (.20, .32, .15), (.25, .37, .17), (.19, .31, .20)])
P_WILLOW = dict(nsub=[], sa=0, sl=0, bend=.12, wob=.012, gap=.011, per=1, la=.38, ll=.03, lw=.0062, shape=1, tw=.0022, twc=(.42, .40, .18), len=.95,
                cols=[(.34, .44, .16), (.41, .50, .20), (.48, .55, .24), (.30, .41, .15)])
P_FERN = dict(nsub=[22], pairs=1, sr=(.1, .97), sa=1.25, slf=lambda t: .5 * (1 - t) ** .8 * min(1, .35 + t * 4), bend=.25, wob=.015, gap=.017, per=2, la=1.05,
              ll=.03, lw=.013, shape=1, tw=.008, twc=(.25, .30, .10), len=.95, cols=[(.14, .26, .08), (.18, .31, .10), (.23, .35, .12)])
P_BUSH = dict(nsub=[8, 4], sa=.8, sl=.55, bend=.4, wob=.06, gap=.026, per=2, la=.85, ll=.085, lw=.05, shape=0, tw=.006, twc=(.21, .16, .11),
              cols=[(.13, .25, .08), (.17, .31, .10), (.22, .36, .12)])


def blade(c, x, y, a, L, w, curv, col, rnd):
    pts = [(x, y, w)]
    for i in range(9):
        t = (i + 1) / 9; a += curv / 9; x += cos(a) * L / 9; y += sin(a) * L / 9; pts.append((x, y, max(w * (1 - t ** 1.6), .6)))
    c.stroke(pts, col, h=rnd.uniform(0, 3), col2=col * 1.25)
    return x, y, a
GRASS = [A3(.19, .31, .09), A3(.25, .38, .11), A3(.32, .44, .14), A3(.40, .49, .18), A3(.52, .52, .27)]


def reed_tile(plume):
    def f(c, rnd):
        S = c.hh
        for i in range(6):
            x0 = c.w * (.2 + .6 * (i + rnd.random() * .6) / 6); a = pi / 2 + rnd.uniform(-.07, .07); H = S * rnd.uniform(.6, .86)
            for k in range(3):
                t = rnd.uniform(.05, .5); sd = rnd.choice((-1, 1))
                blade(c, x0 + cos(a) * H * t, H * t, a + sd * .25, S * rnd.uniform(.3, .5), rnd.uniform(4, 7), sd * rnd.uniform(.4, 1.3), rnd.choice(GRASS[1:4]) * rnd.uniform(.8, 1.1), rnd)
            x, y, a = blade(c, x0, 0, a, H, 4.5, rnd.uniform(-.1, .1), A3(.42, .47, .22), rnd)
            if plume:
                for k in range(60):
                    t = rnd.random(); an = a + rnd.uniform(.2, 1.3) * (1 if i % 2 else -1)
                    px = x + cos(a) * t * S * .11; py = y + sin(a) * t * S * .11; L = S * .05 * (1.2 - t)
                    c.seg(px, py, px + cos(an) * L, py + sin(an) * L - L * .5, 1.2, .5, A3(.58, .47, .40) * rnd.uniform(.8, 1.2), h=3)
            else:
                c.seg(x, y, x + cos(a) * S * .11, y + sin(a) * S * .11, 7.5, 6.5, A3(.27, .15, .08) * rnd.uniform(.85, 1.15), h=3)
                c.seg(x + cos(a) * S * .11, y + sin(a) * S * .11, x + cos(a) * S * .16, y + sin(a) * S * .16, 1.5, .6, A3(.45, .42, .25))
    return f

def daisy(c, x, y, R, rnd, pet, ctr, n=13, shape=1, pw=.34):
    a0 = rnd.random() * tau
    for i in range(n):
        a = a0 + tau * i / n + rnd.uniform(-.08, .08)
        c.leaf(x + cos(a) * R * .12, y + sin(a) * R * .12, a, R * .9 * rnd.uniform(.88, 1.05), R * pw, A3(*pet) * rnd.uniform(.88, 1), shape, h=1 + (i % 2))
    c.leaf(x - R * .24, y, 0, R * .48, R * .48, A3(*ctr), 4, h=4)


def lilypad_tile(c, rnd):
    S = c.hh; m = S / 2
    c.leaf(m * .04, m, 0, S * .96, S * .96, A3(.15, .33, .11), 4)
    for i in range(22):
        a = tau * i / 22 + rnd.uniform(-.05, .05)
        c.seg(m, m, m + cos(a) * m * .9, m + sin(a) * m * .9, 1.6, .5, A3(.26, .44, .16), h=c.h[int(m), int(m)] * .0 + 6)
    y, x = np.mgrid[0:S, 0:S] - m; r = np.hypot(x, y) / m
    c.rgb *= (1 - .35 * sstep(.82, .96, r))[..., None] * (.85 + .3 * fnoise(S, 2, 90, hi=10))[..., None]
    c.a *= (np.abs(np.arctan2(y, x)) > .16 * np.clip(r * 1.5, .2, 1)) | (r < .08)      # the notch

def lilyflower_tile(c, rnd):
    m = c.hh / 2
    daisy(c, m, m, m * .95, rnd, (.96, .88, .91), (.9, .7, .1), n=11, pw=.36)
    daisy(c, m, m, m * .62, rnd, (.98, .95, .95), (.92, .72, .1), n=9, pw=.4)

def atlas(name, cols, rows, tw, th, bg, fns, seed, flip=False):
    """Paints one tile per fn; returns {albedo, normal} Blender images. Tile i sits at column i%cols, row i//cols.
    flip stores the sheet upside down (painted y=0 lands on the image's top row)."""
    W, H = cols * tw, rows * th; rgb = np.empty((H, W, 3), np.float32); rgb[:] = bg
    al = np.zeros((H, W), np.float32); hh = np.zeros((H, W), np.float32)
    for i, fn in enumerate(fns):
        c = Canvas(tw, th, A3(*bg)); fn(c, random.Random(seed * 100 + i))
        c.a[:2] = 0; c.a[-2:] = 0; c.a[:, :2] = 0; c.a[:, -2:] = 0                         # gutter so tiles never bleed
        x0 = (i % cols) * tw; y0 = (i // cols) * th
        rgb[y0:y0 + th, x0:x0 + tw] = c.rgb; al[y0:y0 + th, x0:x0 + tw] = c.a; hh[y0:y0 + th, x0:x0 + tw] = c.h
    if flip: rgb, al, hh = rgb[::-1], al[::-1], hh[::-1]
    nm = normal_map(hh, .22) * al[..., None] + A3(.5, .5, 1) * (1 - al[..., None])
    return save(rgb, os.path.join(TMP, name + '_albedo.png'), alpha=al), save(nm, os.path.join(TMP, name + '_normal.jpg'), data=True)

# ---------------------------------------------------------------- materials
MAT = {}
def material(name, alb, nrm, rough, cut=False):
    m = bpy.data.materials.new(name); nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial'); b = nt.nodes.new('ShaderNodeBsdfPrincipled')
    nt.links.new(b.outputs[0], out.inputs[0]); b.inputs['Roughness'].default_value = rough
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = alb; vc = nt.nodes.new('ShaderNodeVertexColor'); vc.layer_name = 'Col'
    mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1          # albedo x COLOR_0, as the game shaders do
    nt.links.new(t.outputs['Color'], mx.inputs[6]); nt.links.new(vc.outputs['Color'], mx.inputs[7]); nt.links.new(mx.outputs[2], b.inputs['Base Color'])
    if nrm:
        tn = nt.nodes.new('ShaderNodeTexImage'); tn.image = nrm; nn = nt.nodes.new('ShaderNodeNormalMap')
        nt.links.new(tn.outputs['Color'], nn.inputs['Color']); nt.links.new(nn.outputs[0], b.inputs['Normal'])
    if cut:                                                  # Round node => glTF alphaMode MASK, cutoff 0.5
        r = nt.nodes.new('ShaderNodeMath'); r.operation = 'ROUND'
        nt.links.new(t.outputs['Alpha'], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs['Alpha'])
    m.use_backface_culling = not cut; MAT[name] = m

def needle_fan(sprs, tgt, k=5, spread=.3, sc=.82):
    """Scanned sapling views fanned from the bottom centre: a conifer spray."""
    def f(c, rnd):
        for i in sorted(range(k), key=lambda i: -abs(i - (k - 1) / 2)):
            m = rnd.choice(sprs); a = pi / 2 + spread * (i - (k - 1) / 2) + rnd.uniform(-.08, .08)
            c.sprite(m, c.w / 2, 2, a, c.hh * sc * (1.15 if i == k // 2 else .9), tint=A3(*tgt) / smean(m) * rnd.uniform(.85, 1.12), mirror=rnd.random() < .5)
    return f
def needle_bough(sprs, tgt):
    """Bough seen from above: a leader with branchlets raked forward on both sides, shortening to the tip."""
    def f(c, rnd):
        S = c.hh; t = lambda m: A3(*tgt) / smean(m) * rnd.uniform(.85, 1.12)
        for i in range(12):
            m = rnd.choice(sprs); u = (i + rnd.random() * .5) / 12
            c.sprite(m, c.w / 2, S * (.04 + .78 * u), pi / 2 + (1 if i % 2 else -1) * rnd.uniform(.75, 1.05), S * (.46 * (1 - .65 * u) + .06), tint=t(m), mirror=rnd.random() < .5)
        m = rnd.choice(sprs); c.sprite(m, c.w / 2, 2, pi / 2, S * .98, S * .5, tint=t(m))
    return f
def needle_clump(sprs, tgt, k=11, sc=.5):
    def f(c, rnd):
        for i in range(k):
            m = rnd.choice(sprs); a = tau * i / k + rnd.uniform(-.3, .3)
            c.sprite(m, c.w / 2, c.hh / 2, a, c.hh * sc * rnd.uniform(.8, 1), tint=A3(*tgt) / smean(m) * rnd.uniform(.85, 1.12), mirror=rnd.random() < .5)
    return f
def needle_side(sprs, tgt):
    """Bough seen from the side: the stem runs up the tile at u = .68 and the branchlets hang to its left."""
    def f(c, rnd):
        S = c.hh; t = lambda m: A3(*tgt) / smean(m) * rnd.uniform(.85, 1.12)
        for i in range(8):
            m = rnd.choice(sprs); c.sprite(m, c.w * .68, S * (.06 + .8 * (i + rnd.random() * .5) / 8), pi - rnd.uniform(.15, .7), S * rnd.uniform(.34, .52), tint=t(m), mirror=rnd.random() < .5)
        m = rnd.choice(sprs); c.sprite(m, c.w * .68, 2, pi / 2, S * .98, S * .62, tint=t(m))
    return f
def grass_scan(tufts, blades, tall, nb, dry=0.0):
    def f(c, rnd):
        S = c.hh
        for i in range(nb):
            m = rnd.choice(blades); t = 1.0 if rnd.random() < dry else GRASS[rnd.randrange(1, 4)] / smean(m)
            c.sprite(m, c.w / 2 + rnd.uniform(-.22, .22) * S, 0, pi / 2 + rnd.uniform(-.4, .4), S * rnd.uniform(.5, tall), tint=t * rnd.uniform(.85, 1.1), mirror=rnd.random() < .5)
        for i in range(3):
            m = rnd.choice(tufts); c.sprite(m, c.w / 2 + rnd.uniform(-.1, .1) * S, 0, pi / 2 + rnd.uniform(-.12, .12), S * rnd.uniform(.4, .55),
                                            tint=GRASS[2] / smean(m) * rnd.uniform(.85, 1.1), mirror=rnd.random() < .5)
    return f
def flower_scan(leaves, heads, n, hs, squash=.62, basal=8):
    """Side view of a flowering plant: scanned basal leaves, drawn stems, scanned flower heads foreshortened."""
    def f(c, rnd):
        S = c.hh
        for i in range(basal):
            c.sprite(rnd.choice(leaves), c.w / 2 + rnd.uniform(-.05, .05) * S, 1, pi / 2 + rnd.uniform(-1.1, 1.1), S * rnd.uniform(.25, .42), tint=rnd.uniform(.8, 1.1), mirror=rnd.random() < .5)
        for i in range(n):
            a = pi / 2 + rnd.uniform(-.45, .45)
            x, y, a = blade(c, c.w / 2 + rnd.uniform(-.05, .05) * S, 0, a, S * rnd.uniform(.45, .8), 2.4, (a - pi / 2) * rnd.uniform(-.3, .8), A3(.30, .40, .14), rnd)
            R = S * hs * rnd.uniform(.85, 1.1); c.sprite(rnd.choice(heads), x, y - R * squash / 2, pi / 2, R * squash, R, h=6)
    return f

DISP = {}                                                    # material -> coarse height field, read by cliff()
def build_textures():
    def terrain(name, alb, nrm):
        save(alb, os.path.join(NAT, name + '_albedo.png')); save(nrm, os.path.join(NAT, name + '_normal.png'), data=True)
    def mat(name, alb, nrm, rough):
        material(name, save(alb, os.path.join(TMP, name + '_albedo.jpg')), save(nrm, os.path.join(TMP, name + '_normal.jpg'), data=True), rough)
    def blob(n, seed, lo=.42, hi=.58): return sstep(lo, hi, fnoise(n, 2.4, seed, lo=1, hi=7))[..., None]
    def dbg(name, sprs):
        if os.environ.get('FLORA_DEBUG'):
            for i, m in enumerate(sprs): save(m[0][..., :3], os.path.join(os.environ['FLORA_DEBUG'], f'{name}_{i}.png'), alpha=m[0][..., 3])
    # --- terrain tiles: two scans per tile, laid at their true scale and swapped by a soft mask so neither repeats visibly
    a1, n1, _ = scan('forest_leaves_02', 2048, 2); a2, n2, _ = scan('forest_leaves_04', 2048, 4); m = blob(2048, 50)   # 6 m tile
    a1 = flatten(a1); a2 = grade(flatten(a2), a1.reshape(-1, 3).mean(0), .7)
    terrain('forest_floor', grade(a1 * (1 - m) + a2 * m, (.27, .20, .11), sat=.85), n1 * (1 - m) + n2 * m)
    a1, n1, _ = scan('forrest_ground_01', 2048, 3); a2, n2, _ = scan('sparse_grass', 2048, 3); m = blob(2048, 60, .35, .65)
    a2 = np.roll(a2, 341, (0, 1)); n2 = np.roll(n2, 341, (0, 1))
    a1 = flatten(a1); a2 = grade(flatten(a2), a1.reshape(-1, 3).mean(0))
    terrain('meadow', grade(a1 * (1 - m) + a2 * m, (.25, .34, .12), .85), n1 * (1 - m) + n2 * m)
    a1, n1, _ = scan('ganges_river_pebbles', N, 4); a2, n2, _ = scan('river_small_rocks', N, 3); m = blob(N, 70)                # 9 m tile
    a1 = flatten(a1); a2 = grade(flatten(a2), a1.reshape(-1, 3).mean(0))
    terrain('gravel', grade(a1 * (1 - m) + a2 * m, (.42, .38, .35), sat=.8), n1 * (1 - m) + n2 * m)
    a1, n1, _ = scan('marble_cliff_04', 2048, 1, rot=True)                                                                  # 22 m tile, beds horizontal
    terrain('rock', grade(flatten(a1, .5), (.42, .42, .40), sat=.35), n1)
    a1, n1, _ = scan('brown_mud_03', N, 2); terrain('mud', grade(a1, (.22, .19, .15)), n1)                                   # new: wet ground, 3 m tile
    alb, h = tex_snow(); terrain('snow', alb, normal_map(h, 12))                                                            # no clean scanned snow exists
    # --- rock
    a, n, h = scan('cliff_side', 2048); mat('rock_cliff', grade(flatten(a, .5), sat=.9), n, .88); DISP['rock_cliff'] = resize(h, 64)   # one tile spans a 40 m cliff
    a, n, h = scan('marble_cliff_01', 2048); mat('rock_cliff_alpine', grade(flatten(a, .5), (.42, .42, .41), sat=.3), n, .88); DISP['rock_cliff_alpine'] = resize(h, 64)
    a, n, h = scan('mossy_rock', N); mat('rock_mossy', grade(a, (.36, .38, .30)), n, .9)
    for name, aid, lum in (('rock_moss_a', 'rock_moss_set_01', .36), ('rock_moss_b', 'rock_moss_set_02', .36), ('rock_boulder_a', 'namaqualand_boulder_04', .38), ('rock_boulder_b', 'namaqualand_boulder_03', .38)):
        a = load(polyhaven.find(aid, 'diff'))[..., :3]; to = (.41, .40, .37) if 'boulder' in name else a.reshape(-1, 3).mean(0) * lum / a.mean()                           # the arid orange goes: grey granite
        mat(name, grade(a, to, sat=.35 if 'boulder' in name else .85), load(polyhaven.find(aid, 'nor_gl'))[..., :3], .9)
    # --- bark
    ba, bn, bh = scan('metasequoia_bark', 2048); _, fh = tex_bark_sequoia(2048)       # scanned fibre, grown furrows at the scale of a 6 m trunk
    ba = grade(ba, (.41, .25, .17), sat=.9) * (.55 + .45 * sstep(.08, .6, fh))[..., None]; bn = np.clip(bn + (normal_map(fh, 70) - A3(.5, .5, 1)), 0, 1)
    mat('bark_sequoia', ba, bn, .92)
    ma, mh, mm = mossy(ba, bh, 33, skirt(37) * .9); mm = mm[..., None]; mat('bark_sequoia_moss', ma, bn * (1 - .7 * mm) + A3(.5, .5, 1) * .7 * mm, .95)
    a, n, _ = scan('pine_bark', N); mat('bark_pine', grade(a, (.33, .25, .18)), n, .9)
    a, n, _ = scan('jolcham_oak_bark_01', N, 2, 1); mat('bark_oak', grade(a, (.26, .23, .17)), n, .9)
    a, n, _ = scan('bark_brown_02', N); mat('bark_willow', grade(a, (.29, .26, .19)), n, .9)
    a, n, _ = scan('japanese_sycamore', N); pa, ph = tex_bark_birch(); dark = (1 - sstep(.3, .6, pa.mean(-1)))[..., None]     # scanned white bark, grown lenticels and scars
    mat('bark_birch', grade(a, (.78, .76, .71), sat=.5, con=.8) * (1 - dark) + pa * dark, n, .7)
    al, h = tex_endgrain(); material('bark_endgrain', save(al, os.path.join(TMP, 'bark_endgrain_albedo.jpg')), save(normal_map(h, 5), os.path.join(TMP, 'bark_endgrain_normal.jpg'), data=True), .9)
    # --- leaves: scanned sprites arranged by the spray grower
    LV = islands(rgba('island_tree_02', 'leaves_diff', 'leaves_alpha')); dbg('leaf', LV)
    SEQ = (.20, .31, .16); PIN = (.11, .21, .14)
    N_ = None
    SEQ_L = [[(0, 'top', N_, N_, 0, 1.0), (4, 'top', N_, N_, .45, .8), (1, 'top', N_, N_, -.4, .75)],
             [(0, 'side', N_, N_, 0, 1.0), (1, 'side', N_, N_, .15, .85)],
             [(0, 'tq', N_, N_, 0, 1.0), (4, 'tq', N_, N_, -.3, .85)],
             [(i % 5, 'top', .5, .5, tau * i / 6, .5) for i in range(6)]]
    a, n, META['leaf_sequoia'] = bough_atlas('leaf_sequoia', FB, SEQ_L, (.20, .27, .22), (1.15, 1.25, 1.18)); material('leaf_sequoia', a, n, .9, cut=True)
    PIN_L = [[(0, 'top', N_, N_, 0, 1.0), (1, 'top', N_, N_, .35, .8)],
             [(0, 'side', N_, N_, 0, 1.0), (4, 'side', N_, N_, .12, .85)],
             [(0, 'tq', N_, N_, 0, 1.0), (1, 'tq', N_, N_, .3, .8)],
             [(3, 'top', N_, N_, 0, 1.0), (4, 'top', N_, N_, -.3, .8)]]
    a, n, META['leaf_pine'] = bough_atlas('leaf_pine', PB, PIN_L, (.13, .21, .11), (1.15, 1.22, 1.0)); material('leaf_pine', a, n, .9, cut=True)
    for name, P, bg in (('leaf_birch', P_BIRCH, (.42, .52, .16)), ('leaf_oak', P_OAK, (.27, .39, .12))):
        P = dict(P, spr=LV); a, n = atlas(name, 2, 2, 512, 512, bg, [spray_tile(P)] * 3 + [clump_tile(P)], len(name)); material(name, a, n, .9, cut=True)
    PW = dict(P_WILLOW, spr=LV)
    def wt(dense):
        def f(c, rnd):
            for k in range(9 if dense else 3):
                draw_spray(c, c.w * ((k + .5) / (9 if dense else 3) + rnd.uniform(-.06, .06)), 3, pi / 2 + rnd.uniform(-.03, .03), c.hh * rnd.uniform(.8, 1.0), rnd, PW)
        return f
    a, n = atlas('leaf_willow', 4, 1, 256, 1024, (.40, .50, .20), [wt(0)] * 3 + [wt(1)], 7); material('leaf_willow', a, n, .9, cut=True)
    f2 = rgba('fern_02'); f2[..., :3] = grade(f2[..., :3], sat=.9)
    material('leaf_fern', save(resize(f2[..., :3], N), os.path.join(TMP, 'leaf_fern_albedo.png'), alpha=resize(f2[..., 3], N)),
             save(load(polyhaven.find('fern_02', 'nor_gl'), N)[..., :3], os.path.join(TMP, 'leaf_fern_normal.jpg'), data=True), .9, cut=True)
    GB = [m for m in islands(rgba('grass_medium_02')) if m[0].shape[0] > 500 and m[0][..., 3].mean() < .6]; g1 = rgba('grass_medium_01'); GT = [m for m in islands(g1[:int(g1.shape[0] * .27)], 60) if m[0].shape[1] > 150 and m[0][..., 3].mean() < .6][1:5]   # ponytail: the sheet's four clean tufts picked by position; re-pick if the pinned asset changes; dbg('blade', GB); dbg('tuft', GT)
    dn = rgba('dandelion_01'); DH = [crop(dn, 1180, 20, 1630, 480), crop(dn, 1640, 20, 2046, 480)]; DL = [crop(dn, 40, 440, 360, 2000), crop(dn, 380, 500, 760, 1560)]
    pw = rgba('periwinkle_plant'); PF = [crop(pw, 560, 490, 1090, 1010)]; PL = [crop(pw, 664, 1640, 1250, 1980, 1), crop(pw, 1290, 1660, 1790, 1980, 1)]
    ce = rgba('celandine_01'); CF = [crop(ce, 560, 1490, 850, 1790)]; dbg('dh', DH); dbg('dl', DL); dbg('pf', PF); dbg('pl', PL); dbg('cf', CF)
    Pb = dict(P_BUSH, spr=LV); Pr = dict(P_BUSH, spr=LV, cols=[(.16, .27, .10), (.21, .33, .11), (.30, .36, .12)])
    def berries(c, rnd):
        fan_tile(Pr)(c, rnd)
        for i in range(40):
            a = rnd.uniform(.5, 2.6); r = rnd.uniform(.25, .8) * c.w
            c.leaf(c.w / 2 + cos(a) * r, sin(a) * r, 0, 9, 9, A3(.62, .08, .06) * rnd.uniform(.7, 1.2), 4, h=5)
    tiles = [spray_tile(P_FERN), spray_tile(P_FERN), fan_tile(Pb), berries,
             grass_scan(GT, GB, .7, 14), grass_scan(GT, GB, .95, 22), grass_scan(GT, GB, .8, 18, .35), grass_scan(GT, GB, .98, 20, .5),
             reed_tile(0), reed_tile(1), flower_scan(DL, DH, 6, .2), flower_scan(PL, PF, 5, .2, .75),
             flower_scan(PL, CF, 7, .14, .7), lambda c, rnd: c.sprite(DH[0], c.w / 2, c.hh * .03, pi / 2, c.hh * .94), lilypad_tile, lilyflower_tile]
    a, n = atlas('leaf_understory', 4, 4, 512, 512, (.25, .38, .12), tiles, 5)
    material('leaf_understory', a, n, .9, cut=True); material('flower_petals', a, n, .9, cut=True)
    def meadow_col(nb, tall, dry, heads, lush=True):
        """One full-height column of scanned blades rooted along the bottom edge: dense, lush or straw, some seed heads."""
        def f(c, rnd):
            S = c.hh
            for i in range(nb):
                m = rnd.choice(GB); d = rnd.random() < dry
                t = A3(.60, .54, .32) * rnd.uniform(.8, 1.15) if d else GRASS[rnd.randrange(1, 4) if lush else rnd.randrange(2, 5)] * rnd.uniform(.82, 1.12)
                c.sprite(m, c.w / 2 + rnd.uniform(-.45, .45) * c.w, 0, pi / 2 + rnd.uniform(-.22, .22), S * rnd.uniform(.3, tall) ** .8, tint=t / smean(m), mirror=rnd.random() < .5)
            for i in range(heads):                              # flowering culms: a thin stem and a nodding panicle
                x0 = c.w * rnd.uniform(.15, .85); a = pi / 2 + rnd.uniform(-.12, .12); col = A3(.55, .52, .30) * rnd.uniform(.85, 1.1)
                x, y, a = blade(c, x0, 0, a, S * rnd.uniform(.72, .9), 3.2, rnd.uniform(-.25, .25), A3(.42, .45, .22) * rnd.uniform(.85, 1.1), rnd)
                for k in range(70):
                    t = rnd.random(); px = x + cos(a) * t * S * .09; py = y + sin(a) * t * S * .09; an = a + rnd.uniform(-1.1, 1.1); L = S * .028 * (1.2 - .8 * t)
                    c.seg(px, py, px + cos(an) * L, py + sin(an) * L - L * .35, 2.4, 1.0, col * rnd.uniform(.8, 1.2), h=3)
        return f
    a, n = atlas('leaf_grass', 4, 1, 512, 2048, (.30, .40, .14), [meadow_col(46, .95, .08, 0), meadow_col(34, 1.0, .25, 5), meadow_col(36, .98, .85, 4, False), meadow_col(60, .62, .05, 0)], 17, flip=True)
    material('leaf_grass', a, n, .9, cut=True)

# ---------------------------------------------------------------- mesh builder
class Mesh:
    def __init__(s): s.v = []; s.uv = []; s.col = []; s.nrm = []; s.f = []; s.fm = []; s.luv = {}; s.leaf = []
    def vert(s, p, uv, col=(1, 1, 1), n=None):
        s.v.append((p[0], p[1], p[2])); s.uv.append(uv); s.col.append(col); s.nrm.append(n); return len(s.v) - 1
    def face(s, idx, mat, luv=None):
        if luv: s.luv[len(s.f)] = luv
        s.f.append(idx); s.fm.append(mat)
    def tris(s): return sum(len(f) - 2 for f in s.f)
    def tube(s, pts, rads, mat, sides, urep=1, vscale=1.0, col=(1, 1, 1), radf=None, u0=0.0):
        """Generalised cylinder with a parallel-transport frame. col/mat/radf may be callables."""
        rings = []; nrm = None; vlen = 0.0
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if nrm is None: nrm = Vector((1, 0, 0)) if abs(t.x) < .9 else Vector((0, 1, 0))
            nrm = (nrm - t * nrm.dot(t)).normalized(); b = t.cross(nrm); ring = []
            if i: vlen += (p - pts[i - 1]).length
            for k in range(sides + 1):
                a = tau * k / sides; r = rads[i] * (radf(i, a) if radf else 1)
                pos = p + (nrm * cos(a) + b * sin(a)) * r
                ring.append(s.vert(pos, (u0 + urep * k / sides, vlen / vscale), col(pos, i, a) if callable(col) else col))
            rings.append(ring)
        for i in range(len(rings) - 1):
            for k in range(sides):
                s.face((rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k]), mat(i, k) if callable(mat) else mat)
        return rings
    def strip(s, pts, sd, W, rect, mat, col=(1, 1, 1), fold=0.0, nup=None, leaf=False):
        """Textured card following pts, width W along sd; rect=(u0,v0,u1,v1). fold lifts the midline (V section)."""
        n = sd.cross(pts[-1] - pts[0]); n = n.normalized() if n.length > 1e-6 else Z.copy()
        if nup is not None:
            if n.z < 0: n = -n
            n = (n * (1 - nup) + Z * nup).normalized()
        cols = (0, .5, 1) if fold else (0, 1); rows = []
        for j, p in enumerate(pts):
            t = j / (len(pts) - 1); row = []
            for c in cols:
                q = p + sd * W * (c - .5) + (n * fold * W if c == .5 else Vector((0, 0, 0)))
                row.append(s.vert(q, (rect[0] + (rect[2] - rect[0]) * c, rect[1] + (rect[3] - rect[1]) * t), col, tuple(n)))
                if leaf: s.leaf.append(row[-1])
            rows.append(row)
        for j in range(len(rows) - 1):
            for c in range(len(cols) - 1): s.face((rows[j][c], rows[j][c + 1], rows[j + 1][c + 1], rows[j + 1][c]), mat)
    def fan(s, pts, sd, W, rect, mat, col, nrm, shift=0.0):
        """Foliage card along pts. col(t, p) and nrm(p) are callables: AO and puffed normals are set per vertex."""
        rows = []
        for j, p in enumerate(pts):
            t = j / (len(pts) - 1); row = []
            for u in (0, 1):
                q = p + sd * (W * (u - .5 - shift))
                row.append(s.vert(q, (rect[0] + (rect[2] - rect[0]) * u, rect[1] + (rect[3] - rect[1]) * t), col(t, q), nrm(q)))
            rows.append(row)
        for a, b in zip(rows, rows[1:]): s.face((a[0], a[1], b[1], b[0]), mat)
    def build(s, name, sharp=None, mats=None):
        for fi, f in enumerate(s.f):                         # winding must agree with custom normals or back-face flipping inverts them
            if s.nrm[f[0]] is not None:
                a, b, c = (Vector(s.v[i]) for i in f[:3])
                if (b - a).cross(c - a).dot(Vector(s.nrm[f[0]])) < 0:
                    s.f[fi] = tuple(reversed(f))
                    if fi in s.luv: s.luv[fi] = list(reversed(s.luv[fi]))
        me = bpy.data.meshes.new(name); me.from_pydata(s.v, [], s.f)
        mats = mats or list(dict.fromkeys(s.fm))
        for m in mats: me.materials.append(MAT[m])
        me.polygons.foreach_set('material_index', [mats.index(m) for m in s.fm]); me.polygons.foreach_set('use_smooth', [True] * len(s.f))
        uv = []; col = []
        for fi, f in enumerate(s.f):
            l = s.luv.get(fi)
            for k, vi in enumerate(f): uv.extend(l[k] if l else s.uv[vi]); col.extend(s.col[vi]); col.append(1.0)
        me.uv_layers.new(name='UVMap').data.foreach_set('uv', uv)
        me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER').data.foreach_set('color', col)
        me.update()
        if any(n is not None for n in s.nrm):
            me.normals_split_custom_set_from_vertices([n if n is not None else tuple(me.vertex_normals[i].vector) for i, n in enumerate(s.nrm)])
        elif sharp: me.set_sharp_from_angle(angle=radians(sharp))
        ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
        return ob

def tile_rect(i, cols, rows): return ((i % cols) / cols, (i // cols) / rows, (i % cols + 1) / cols, (i // cols + 1) / rows)
def perp(d):
    s = d.cross(Z)
    s = s.normalized() if s.length > 1e-3 else Vector((1, 0, 0))
    return s, s.cross(d).normalized()

# ---------------------------------------------------------------- trees
class Tree:
    """Recursive limbs with taper, wobble and a droop->upturn curve; terminal limbs carry leaf cards.
    far=k keeps the trunk plus every k-th card (enlarged, clump tile): same seed, same silhouette."""
    def __init__(s, S, seed, far=0): s.S = S; s.rnd = random.Random(seed); s.far = far; s.M = Mesh(); s.ncard = 0; s.wood = 0
    def card(s, base, axis, sd, L, W, tile, droop, segs=2):
        rnd = s.rnd; b = rnd.uniform(.74, 1.06); hue = rnd.uniform(-.07, .07); col = (b * (1 + hue), b, b * (1 - 1.5 * hue))
        s.ncard += 1
        if s.far:
            if s.ncard % s.far: return
            k = min(sqrt(s.far) * .55, s.S.get('farmax', 9)); L *= k; W *= k * s.S.get('farw', 1); segs = 1; tile = s.S['fartile']
            if s.S.get('farw'): L = min(L, base.z - .3)
        pts = [base + axis * (L * j / segs) - Z * (droop * L * (j / segs) ** 2) for j in range(segs + 1)]
        for q in pts: q.z = max(q.z, .25)
        s.M.strip(pts, sd, W, tile_rect(tile, *s.S['atlas']), s.S['leafm'], col, leaf=True)
    def limb(s, p, d, L, r0, lvl):
        S = s.S; P = S['lv'][lvl]; rnd = s.rnd; n = P['segs']; pts = [p.copy()]; ca, cb = P.get('curve', (0, 0))
        ts = [(i / n) ** P.get('tpow', 1) for i in range(n + 1)]
        for i in range(n):
            t = ts[i + 1]
            d = (d + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * P['wob'] + Z * ((ca * (1 - t) + cb * t) / n)).normalized()
            if lvl and p.z + d.z * L / n < .9: d.z = abs(d.z) * .3
            p = p + d * (L * (ts[i + 1] - ts[i])); pts.append(p.copy())
        rads = [max(r0 * (1 - t) ** P.get('tp', .9), S.get('rmin', .012)) for t in ts]
        def at(t):
            x = min(max(t, 0), .9999) * n
            i = next((k for k in range(n) if ts[k + 1] >= t), n - 1); f = (t - ts[i]) / (ts[i + 1] - ts[i])
            return pts[i].lerp(pts[i + 1], f), (pts[i + 1] - pts[i]).normalized(), rads[i] + (rads[i + 1] - rads[i]) * f
        if not s.far or lvl <= S.get('farlv', 0):
            sides = P['sides']; tp = pts; tr = rads
            if s.far:
                keep = sorted(set([0, n] + ([1, 2, 4, 7, 12] if lvl == 0 else [n // 3, 2 * n // 3]))); keep = [k for k in keep if k <= n]
                tp = [pts[k] for k in keep]; tr = [rads[k] for k in keep]; sides = 6 if lvl == 0 else 3
            dark = S.get('twigcol') if lvl >= S.get('twiglv', 9) else None
            def col(pos, i, a):
                if dark: return dark
                g = min(1, max(0, (pos.z - .3) / S.get('mossz', 2.5) + .35 * sin(a * 2 + pos.z)))
                sh = .72 if lvl else 1
                return (sh * (.62 + .38 * g), sh * (.74 + .26 * g), sh * (.50 + .5 * g))
            radf = (lambda i, a: S['flare'](tp[i].z, a)) if lvl == 0 and 'flare' in S else None
            mat = S['bark']
            if lvl == 0 and 'mossbark' in S:
                mat = lambda i, k: S['mossbark'] if tp[i].z < 2.6 and sin(k * 1.7 + i * 2.3) > -.35 else S['bark']
            before = s.M.tris()
            s.M.tube(tp, tr, mat, sides, urep=P.get('urep', 1), vscale=P.get('vscale', 1), col=col, radf=radf, u0=rnd.random() if lvl else 0)
            s.wood += s.M.tris() - before
        else: rnd.random() if lvl else 0                    # keep the random stream identical to the full tree
        if lvl + 1 < len(S['lv']):
            C = S['lv'][lvl + 1]; cn = C['n']
            for j in range(cn):
                w = C.get('whorl', 1); t = C['t0'] + (C['t1'] - C['t0']) * ((j // w + (rnd.random() if w == 1 else .3 * rnd.random())) / ((cn + w - 1) // w))
                pos, dp, rp = at(t); side, upv = perp(dp)
                phi = (j % 2) * pi + rnd.uniform(-.5, .5) if C.get('flat') else j * 2.39996 + rnd.uniform(-.5, .5)
                ang = radians(C['ang'] + rnd.uniform(-1, 1) * C.get('dang', 10))
                cd = dp * cos(ang) + (side * cos(phi) + upv * sin(phi)) * sin(ang)
                cl = C['len'](t, L) * rnd.uniform(.8, 1.2)
                s.limb(pos, cd, cl, min(rp * .7, cl * C['thick']), lvl + 1)
        F = P.get('leaf')
        if F:
            for j in range(F['n']):
                t = F['t0'] + (1 - F['t0']) * (j + rnd.random()) / F['n'] if j else 1.0
                pos, dp, rp = at(t); side, upv = perp(dp); size = F['size'] * rnd.uniform(.75, 1.25); tile = rnd.randrange(S['tiles'])
                hang = F.get('hang', 0) > rnd.random()
                if hang:
                    axis = Vector((rnd.uniform(-.2, .2), rnd.uniform(-.2, .2), -1)).normalized(); a = rnd.random() * tau; sd = Vector((cos(a), sin(a), 0))
                    size = min(size * F.get('hlen', 1), pos.z - .4)
                else:
                    phi = (j % 2) * pi + rnd.uniform(-.7, .7) if F.get('flat') else rnd.random() * tau
                    ang = radians(F['ang']) * rnd.uniform(.4, 1.2) if j else rnd.uniform(0, .3)
                    axis = dp * cos(ang) + (side * cos(phi) + upv * sin(phi)) * sin(ang)
                    sd, _ = perp(axis); roll = rnd.uniform(-1, 1) * F['roll']; sd = sd * cos(roll) + axis.cross(sd) * sin(roll)
                cross = rnd.random() < F.get('cross', 0)
                if size < .8: continue
                W = size * F.get('asp', 1) if not hang else size * F.get('hasp', F.get('asp', 1))
                s.card(pos, axis, sd, size, W, tile, 0 if hang else F['droop'], 3 if hang else 2)
                if cross: s.card(pos, axis, axis.cross(sd), size, W, tile, 0 if hang else F['droop'], 3 if hang else 2)
    def finish(s, name):
        M = s.M
        if M.leaf:
            P = np.array([M.v[i] for i in M.leaf]); c = P.mean(0); ext = P.std(0) * 2 + 1e-6
            for i, p in zip(M.leaf, P):
                o = (p - c) / ext; d = float(np.linalg.norm(o)); out = Vector(o / ext).normalized(); n = Vector(M.nrm[i])
                if n.dot(out) < 0: n = -n
                M.nrm[i] = tuple((out * .7 + Z * .35 + n * (0 if s.far else .25)).normalized())
                ao = .5 + .5 * float(sstep(.4, 1.05, d)); cc = M.col[i]; M.col[i] = (cc[0] * ao, cc[1] * ao, cc[2] * ao)
        return M.build(name)

MIDK = {'Birch_A': 6, 'Birch_B': 6, 'Oak_A': 6, 'Willow_A': 6}           # _mid keeps every k-th leaf card, enlarged
def grow(name, S, seed, far=0):
    """far=k: the mid LOD (same seed, trunk and first limbs at low side counts, every k-th card enlarged)."""
    t = Tree(S, seed, far); L = S['H'] * S.get('trunk', 1)
    lean = S.get('lean', 0); d = Vector((lean * cos(seed), lean * sin(seed), 1)).normalized()
    t.limb(Vector((0, 0, -.4)), d, L + .4, S['r0'], 0); t.finish(name); return t.M.tris()

def fluted(ph, k=1.0):
    """Sequoia trunk section: buttress lobes that splay into the ground and bark flutes that fade with height.
    Returns (radius factor, furrow shade for COLOR_0)."""
    def f(z, a):
        zz = max(z, 0); but = (.5 + .5 * cos(5 * a + 1.3 * sin(2 * a + ph) + ph)) ** 1.6
        ridge = (.5 + .5 * cos(13 * a + sin(3 * a + ph) + .35 * sin(7 * a + 2 * ph) + .05 * zz)) ** .4
        amp = k * (.085 * exp(-zz / 16) + .015)
        r = 1 + (.5 * but + .05) * exp(-zz / 1.9) + .45 * but * but * exp(-zz / .45) + .1 * but * exp(-zz / 8) - amp * (1 - ridge)
        return r, 1 - (1 - ridge) * min(1, amp / .06) * .55
    return f
def base_flare(k, lobes, ph):
    return lambda z, a: 1 + k * (.35 + .65 * (.5 + .5 * cos(lobes * a + ph + sin(a * 2)))) * exp(-max(z, 0) / .7)

def tint(rnd, lo=.8, hi=1.05):
    b = rnd.uniform(lo, hi); h = rnd.uniform(-.06, .06); return (b * (1 + h), b, b * (1 - h))

def clump(M, rnd, c, R, n, rects, mat, out, ao=1.0, zmin=-.35, segs=2, inner=(.05, .3), ln=(.75, 1.1)):
    """Pom-pom of spray cards radiating from c: dark core, lit tips, normals puffed so the mass shades as one rounded volume."""
    for i in range(n):
        d = Vector((0, 0, -1))
        while d.z < zmin: d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
        d = (d + out * .35).normalized(); L = R * rnd.uniform(*ln); base = c + d * (R * rnd.uniform(*inner))
        sd, up = perp(d); a = rnd.random() * tau; sd = sd * cos(a) + up * sin(a)
        b = tint(rnd, .78, 1.08); sh = ao * (.62 + .38 * (d.z * .5 + .5))
        pts = [base + d * (L * j / segs) - Z * (.12 * L * (j / segs) ** 2) for j in range(segs + 1)]
        M.fan(pts, sd, L * .85, rnd.choice(rects), mat,
              lambda t, p: (b[0] * sh * (.4 + .6 * t ** .7) * (1 + .16 * t), b[1] * sh * (.4 + .6 * t ** .7) * (1 + .18 * t), b[2] * sh * (.4 + .6 * t ** .7) * (1 - .08 * t)),
              lambda p: tuple(((p - c).normalized() * .7 + Z * .45 + out * .25).normalized()))

META = {}                                                    # bough atlas -> per tile (metres per tile, attach u, attach v)
def spray(M, rnd, mat, ti, base, axis, sd, S, droop, col, nrm, segs=2):
    """One real-branch card: the tile's attachment point sits on base, the branch runs along axis for about S metres and
    sags by droop x S at the tip. sd is the world direction of the tile's +u."""
    m, au, av = META[mat][ti]; axis = axis.normalized(); sd = (sd - axis * sd.dot(axis)).normalized()
    pts = [base + axis * (S * (j / segs - av)) - Z * (droop * S * (j / segs) ** 2) for j in range(segs + 1)]
    M.fan(pts, sd, S, tile_rect(ti, 2, 2), mat, col, nrm, au - .5)

def sequoia(name, H, r0, ph, seed, lean=0.0, mid=False):
    """Giant sequoia: fluted columnar trunk bare for the first third, short heavy upswept limbs; each limb carries real
    drooping branch sprays along its outer two thirds and a rounded spray cluster at its tip, so sky shows between limbs.
    mid=True: the 110-300 m LOD, same limbs and seeds, a few large cards per limb."""
    def one():
        rnd = random.Random(seed); fr = random.Random(seed + 50); ur = random.Random(seed + 9); M = Mesh(); TL = H + .4; base = Vector((0, 0, -.4))
        ax = Vector((lean * cos(seed), lean * sin(seed), 1)).normalized(); fl = fluted(ph, .5 if mid else 1)
        ss = [0, .6, 1.5, 4, 14, TL * .45, TL * .75, TL] if mid else [0, .5, 1, 1.6, 2.4, 3.2, 4] + [4 + (TL - 4) * (i / 20) ** 1.25 for i in range(1, 21)]
        pts = [base + ax * q for q in ss]
        rad = lambda q: max(r0 * (1 - .3 * q / TL) * (1 - (q / TL) ** 3) ** .6, .2)
        def tcol(pos, i, a):
            g = float(sstep(0, 1.4, pos.z)); c = fl(pos.z, a)[1] * (.5 + .5 * g) * (1 - .3 * float(sstep(.38 * H, .6 * H, pos.z)))
            return (c * (.86 + .14 * g), c * (.9 + .1 * g), c * (.78 + .22 * g))
        M.tube(pts, [rad(q) for q in ss], lambda i, k: 'bark_sequoia_moss' if ss[i + 1] <= 4 else 'bark_sequoia', 12 if mid else 64,
               urep=4, vscale=4, col=tcol, radf=lambda i, a: fl(pts[i].z, a)[0])
        nl = round(H * .36); t0 = .36; Rmax = H * .14
        for j in range(nl + 1):
            u = ((j + rnd.random()) / nl) ** .9 if j < nl else 1.0; t = t0 + (.975 - t0) * u
            phi = j * 2.39996 + rnd.uniform(-.5, .5); hd = Vector((cos(phi), sin(phi), 0)); side = Z.cross(hd)
            Rc = Rmax * (1 - u) ** .55 * (.62 + .38 * float(sstep(0, .25, u)))
            L = max(Rc * rnd.uniform(.7, 1.1), 2.5); p0 = base + ax * (TL * t); rt = rad(TL * t); s0 = rnd.uniform(-.05, .3); s1 = rnd.uniform(.6, 1.1)
            if j == nl: hd = Vector((0, 0, 0)); L = 1.5; s0 = -1; s1 = 1                                  # the crown tip
            curve = lambda q: p0 + hd * (rt * .6 + L * q) + Z * (L * (-s0 * q + (s0 + s1) * q ** 3 / 3))
            lp = [curve(q) for q in (0, .2, .4, .6, .8, 1)]
            lr = min(rt * .5, .15 + .04 * L); k = 1 - .3 * u; sub = (2, 4) if L > 6 else (3,) if L > 4 else ()
            ao = lambda q: .5 + .5 * float(sstep(.2, .95, hypot(q.x - p0.x, q.y - p0.y) / (Rc + 2.5)))
            def col(tc, q, b=tint(fr, .82, 1.08)):
                a = ao(q) * (.62 + .38 * tc); return (b[0] * a, b[1] * a * 1.02, b[2] * a)
            nrm = lambda q: tuple((Vector((q.x - p0.x, q.y - p0.y, 0)).normalized() * .6 + Z * .55 + hd * .2).normalized())
            def droopy(b, out, S, droop=.3):                                                              # a hanging spray seen from above and from the side
                axis = (out.normalized() * .82 - Z * .45).normalized(); lat = Z.cross(axis).normalized()
                spray(M, fr, 'leaf_sequoia', fr.choice((0, 0, 2)), b, axis, -lat if fr.random() < .5 else lat, S, droop, col, nrm)
                if not mid: spray(M, fr, 'leaf_sequoia', 1, b, axis, -Z, S * .95, droop * .6, col, nrm)
            if mid:
                if j < nl:
                    M.tube([lp[0], lp[3], lp[5]], [lr, lr * .55, lr * .2], 'bark_sequoia', 3, vscale=2, col=(.55,) * 3, u0=ur.random())
                    for q in (.45, .85):
                        droopy(curve(q), hd + side * fr.uniform(-.6, .6), max(L * .8, 5.0) * k, .25)
                c = lp[-1]; S = (L * .55 + 2.6) * k * 1.4
                spray(M, fr, 'leaf_sequoia', 3, c, Z if j == nl else hd, side, S, 0, col, nrm, 1)
                spray(M, fr, 'leaf_sequoia', 3, c, Z if j == nl else hd, Z if j < nl else hd + side, S, 0, col, nrm, 1)
                continue
            if j < nl: M.tube(lp, [lr * (1 - .75 * q) for q in (0, .2, .4, .6, .8, 1)], 'bark_sequoia', 6, vscale=2, col=lambda pos, i, a: (.62 - .05 * i,) * 3, u0=ur.random())
            ends = [(lp[-1], hd)]
            for q in sub:
                dd = (side * rnd.choice((-1, 1)) * rnd.uniform(.5, 1) + Z * rnd.uniform(.4, .9) + hd * .3).normalized(); ln = rnd.uniform(2.5, 4.5)
                M.tube([lp[q], lp[q] + dd * ln * .5 - Z * .15, lp[q] + dd * ln], [lr * .5, lr * .35, .05], 'bark_sequoia', 4, vscale=2, col=(.5, .46, .44), u0=ur.random())
                ends.append((lp[q] + dd * ln, Vector((dd.x, dd.y, 0))))
                for m in range(3): droopy(lp[q] + dd * ln * (.3 + .3 * m), Vector((dd.x, dd.y, 0)) + side * fr.uniform(-.7, .7), fr.uniform(2.6, 3.6) * k)
            if j < nl:
                ns = max(3, int(L * (1 - .3) / .8))
                for m in range(ns):                                                                       # sprays hang off both flanks of the outer limb
                    q = .35 + .65 * (m + fr.random() * .7) / ns; sd_ = 1 if m % 2 else -1
                    droopy(curve(q), hd * .5 + side * sd_ * fr.uniform(.5, 1), fr.uniform(3.2, 4.6) * k)
            for c, out in ends:                                                                           # tip cluster: rounded but open
                o = out.normalized() if out.length > .01 else Vector((1, 0, 0)); S = fr.uniform(4.2, 5.4) * k
                spray(M, fr, 'leaf_sequoia', 3, c, o if j < nl else Z, Z.cross(o) if j < nl else Vector((1, 0, 0)), S, 0, col, nrm, 1)
                spray(M, fr, 'leaf_sequoia', 3, c, o if j < nl else Z, Z if j < nl else Vector((0, 1, 0)), S * .9, 0, col, nrm, 1)
                for m in range(3 if j < nl else 4):
                    a = tau * m / 3 + fr.uniform(-.4, .4); droopy(c - o * .3, o * .7 + Vector((cos(a), sin(a), 0)) * .8, fr.uniform(3.0, 4.0) * k, .35)
        M.build(name); return M.tris()
    return one()

def pine(name, H, r0, t0, reach, seed, lean=0.0, mid=False):
    """Spire conifer: straight leader, whorls of real pine boughs that shorten upward, sag then lift at the tip. Each bough
    is its limb plus the same scanned branch seen from above, from the side and three-quarter, so it reads as a layered
    plate from the road and from below. mid=True: the 110-300 m LOD (two large cards per bough, no limbs)."""
    def one():
        rnd = random.Random(seed); M = Mesh(); TL = H + .4; base = Vector((0, 0, -.4))
        ax = Vector((lean * cos(seed), lean * sin(seed), 1)).normalized(); fl = base_flare(.35, 5, seed)
        n = 5 if mid else 16; ts = [(i / n) ** 1.3 for i in range(n + 1)]; pts = [base + ax * (TL * t) for t in ts]
        def tcol(pos, i, a):
            g = float(sstep(0, 1.2, pos.z)); return (.6 + .4 * g, .66 + .34 * g, .55 + .45 * g)
        M.tube(pts, [max(r0 * (1 - t) ** .85, .025) for t in ts], 'bark_pine', 6 if mid else 10, urep=2, vscale=1.6, col=tcol, radf=lambda i, a: fl(pts[i].z, a))
        nw = 16 if mid else 30
        # Whorls bunch into ~10 tiers with open gaps between them showing the trunk; each tier has its own reach and
        # a thin side, so the silhouette is ragged rather than a clean cone. Same rnd stream for hero and mid.
        trnd = random.Random(seed * 7 + 1); nt = 10
        tier_len = [trnd.uniform(.68, 1.3) for _ in range(nt)]; tier_gap = [trnd.random() * tau for _ in range(nt)]
        for k in range(nw):
            minor = not mid and k % 2 == 1; nb = 4 if mid or minor else 6                                     # full whorls alternate with lighter internodal ones
            ti = min(int(k * nt / nw), nt - 1); fk = (k * nt / nw) - ti
            u = min(((ti + fk * .45) / (nt - .55)), 1.) ** .92; t = t0 + (.985 - t0) * u + rnd.uniform(-.004, .004); p0 = base + ax * (TL * t); rt = r0 * (1 - t) ** .85
            for j in range(nb):
                phi = k * 2.39996 + tau * j / nb + rnd.uniform(-.3, .3); hd = Vector((cos(phi), sin(phi), 0)); side = Z.cross(hd)
                thin = cos(phi - tier_gap[ti]) > .55
                if thin and u < .85 and rnd.random() < .6: continue
                L = (reach * 1.3 * (1 - u) ** .8 + .6) * (.7 + .3 * float(sstep(0, .12, u))) * rnd.uniform(.78, 1.12) * (.6 if minor else 1) * tier_len[ti] * (.65 if thin else 1)
                s0 = .55 - .75 * u + rnd.uniform(-.15, .15); s1 = rnd.uniform(.35, .65)
                if not mid and u < .15 and rnd.random() < .25: continue                                    # storm gaps low in the crown
                cv = lambda q: p0 + hd * (rt * .5 + L * q) + Z * (L * (-s0 * q + (s0 + s1) * q ** 3 / 3))
                b = tint(rnd, .8, 1.06)
                def col(tc, p, b=b, p0=p0, L=L, u=u):
                    d = p - p0; kk = (.5 + .5 * float(sstep(.1, .95, hypot(d.x, d.y) / L))) * (.8 + .2 * u); return (b[0] * kk, b[1] * kk, b[2] * kk * 1.04)
                nrm = lambda p, p0=p0: tuple((Vector((p.x - p0.x, p.y - p0.y, 0)).normalized() * .55 + Z * .75).normalized())
                axis = cv(1) - cv(0)
                S = L * 1.08 * (1.25 if mid else 1)
                if mid:
                    spray(M, rnd, 'leaf_pine', rnd.choice((0, 3)), cv(.05), axis, -side, S, 0, col, nrm, 1)
                    spray(M, rnd, 'leaf_pine', 1, cv(.05), axis, -Z, S, 0, col, nrm, 1)
                    continue
                M.tube([cv(q) for q in (0, .22, .44, .66, .88)], [max(.015 * L * (1 - q), .01) for q in (0, .22, .44, .66, .88)], 'bark_pine', 4, vscale=1, col=(.27, .25, .24), u0=rnd.random())
                lat = -side if rnd.random() < .5 else side
                spray(M, rnd, 'leaf_pine', rnd.choice((0, 3)), cv(.02), axis, lat, S, -.06, col, nrm, 3)
                spray(M, rnd, 'leaf_pine', 1, cv(.02), axis, -Z, S, -.04, col, nrm, 3)
                spray(M, rnd, 'leaf_pine', 2, cv(.02), axis, -side * .8 - Z * .6, S * .95, -.05, col, nrm, 2)
                if L > 2.2:                                                                                # a second, smaller plate fills the bough
                    a = rnd.uniform(.35, .7) * rnd.choice((-1, 1)); o = hd * cos(a) + side * sin(a)
                    spray(M, rnd, 'leaf_pine', rnd.choice((0, 3)), cv(.4), o + Z * (axis.z / max(axis.length, .1)), Z.cross(o), S * .55, .05, col, nrm, 2)
        tip = base + ax * TL; m_ = lambda tc, p: (1, 1, 1); n_ = lambda p: (0, 0, 1)
        for sd in (Vector((1, 0, 0)), Vector((0, 1, 0))): spray(M, rnd, 'leaf_pine', 1, tip - Z * 1.6, Z, sd, 2.6, 0, m_, lambda p: tuple((Vector((p.x, p.y, 0)) * .5 + Z).normalized()), 2)
        if not mid:
            for i in range(9):                                                                            # dead stubs under the crown
                t = t0 * rnd.uniform(.4, .98); a = rnd.random() * tau; hd = Vector((cos(a), sin(a), 0)); l = rnd.uniform(.5, 2.2); p = base + ax * (TL * t)
                M.tube([p, p + hd * l * .5 - Z * l * .06, p + hd * l - Z * l * .28], [.05, .035, .012], 'bark_pine', 3, col=(.72, .7, .68), u0=rnd.random())
        M.build(name); return M.tris()
    return one()

def birch(H, lean, ph):
    return dict(H=H, r0=.19, lean=lean, bark='bark_birch', leafm='leaf_birch', atlas=(2, 2), tiles=4, fartile=3, flare=base_flare(.3, 4, ph), mossz=.6,
                twiglv=2, twigcol=(.30, .22, .19), rmin=.008, lv=[
        dict(segs=12, sides=8, wob=.035, tp=.8, urep=1, vscale=1.0),
        dict(n=15, t0=.3, t1=.96, ang=38, dang=10, len=lambda t, L: 1.6 + 3.6 * (1 - t), thick=.014, segs=5, sides=4, wob=.08, curve=(.25, -.55), vscale=1),
        dict(n=5, t0=.25, t1=.95, ang=48, dang=14, len=lambda t, L: L * .5 * (1 - .4 * t), thick=.012, segs=3, sides=3, wob=.12, curve=(-.2, -.7), vscale=1,
             leaf=dict(n=2, t0=.5, ang=50, roll=1.3, size=1.25, droop=.35, cross=.3, hang=.3)),
        dict(n=3, t0=.3, t1=.95, ang=45, dang=15, len=lambda t, L: L * .55, thick=.01, segs=2, sides=3, wob=.15, curve=(-.5, -.9), vscale=1,
             leaf=dict(n=4, t0=.15, ang=55, roll=1.4, size=1.25, droop=.4, cross=.35, hang=.45))])

OAK = dict(H=18, trunk=.62, r0=.68, bark='bark_oak', leafm='leaf_oak', atlas=(2, 2), tiles=4, fartile=3, flare=base_flare(.5, 5, 1.0), mossz=2, farlv=1, lv=[
    dict(segs=9, sides=10, wob=.07, tp=.55, urep=2, vscale=1.5),
    dict(n=7, t0=.28, t1=1.0, ang=58, dang=14, len=lambda t, L: 9.5 - 2.5 * t, thick=.034, segs=7, sides=6, wob=.2, curve=(.1, .55), vscale=1.2),
    dict(n=5, t0=.3, t1=.97, ang=52, dang=18, len=lambda t, L: L * .52 * (1 - .3 * t), thick=.03, segs=4, sides=4, wob=.24, curve=(0, .3), vscale=1,
         leaf=dict(n=4, t0=.4, ang=60, roll=1.4, size=1.8, droop=.25, cross=.4)),
    dict(n=5, t0=.2, t1=.97, ang=50, dang=20, len=lambda t, L: L * .5, thick=.025, segs=2, sides=3, wob=.22, curve=(0, .2), vscale=1,
         leaf=dict(n=6, t0=.1, ang=65, roll=1.5, size=1.8, droop=.28, cross=.45))])

WILLOW = dict(H=12, trunk=.42, r0=.5, lean=.12, bark='bark_willow', leafm='leaf_willow', atlas=(4, 1), tiles=4, fartile=3, flare=base_flare(.45, 4, 2.0), mossz=2, farlv=1,
              farw=.8, farmax=2.4, lv=[
    dict(segs=6, sides=9, wob=.07, tp=.4, urep=2, vscale=1.5),
    dict(n=7, t0=.45, t1=1.0, ang=42, dang=12, len=lambda t, L: 7.5, thick=.032, segs=7, sides=5, wob=.1, curve=(.55, -.5), vscale=1.2),
    dict(n=6, t0=.3, t1=.97, ang=50, dang=15, len=lambda t, L: L * .55 * (1 - .3 * t), thick=.022, segs=4, sides=3, wob=.1, curve=(.1, -.8), vscale=1,
         leaf=dict(n=3, t0=.3, ang=50, roll=1.5, size=4.2, asp=.3, droop=.5, hang=1, hlen=1.5, hasp=.26)),
    dict(n=3, t0=.3, t1=.95, ang=45, dang=15, len=lambda t, L: L * .6, thick=.02, segs=3, sides=3, wob=.1, curve=(0, -1.1), vscale=1,
         leaf=dict(n=5, t0=.1, ang=50, roll=1.5, size=4.2, asp=.3, droop=.5, hang=1, hlen=1.5, hasp=.26))])

def impostors():
    """<Tree>_far: three crossed cards that show the hero tree itself, rendered under a white sky (albedo x occlusion) into
    one shared atlas. Vertex normals are bent outward and up so a card shades like the crown it stands for."""
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = 32; sc.cycles.use_denoising = False; sc.cycles.transparent_max_bounces = 48
    sc.render.film_transparent = True; sc.view_settings.view_transform = 'Standard'; sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'
    w = bpy.data.worlds.new('w'); sc.world = w
    if not w.node_tree: w.use_nodes = True
    next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND').inputs[0].default_value = (1, 1, 1, 1)
    cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = 'ORTHO'; cam.data.clip_end = 1000
    cols = [[['Sequoia_A']], [['Sequoia_B']], [['Pine_A', 'Pine_B'], ['Oak_A'], ['Willow_A', 'Birch_A', 'Birch_B']]]; A = 4096; dim = {}
    for col in cols:
        for row in col:
            for nm in row:
                co = np.array([v.co for v in bpy.data.objects[nm].data.vertices]); dim[nm] = (float(np.abs(co[:, 0]).max()) + .3, float(co[:, 2].max()) + .3)
    for s in range(60, 17, -1):                              # the densest pixels-per-metre whose shelves fit the atlas
        px = lambda nm: (int(2 * dim[nm][0] * s), int(dim[nm][1] * s)); slot = {}; x = 0; fits = True
        for col in cols:
            y = 0; cw = 0
            for row in col:
                rx = x
                for nm in row: slot[nm] = (rx, y); rx += px(nm)[0] + 4
                cw = max(cw, rx - x); y += max(px(nm)[1] for nm in row) + 4
            fits &= y <= A; x += cw
        if fits and x <= A: break
    at = np.zeros((A, A, 4), np.float32); an = np.zeros((A, A, 3), np.float32); an[:] = (.5, .5, 1)
    for nm, (x0, y0) in slot.items():
        for o in sc.objects: o.hide_render = o.name != nm
        R, H = dim[nm]; pw, ph = px(nm); sc.render.resolution_x = pw; sc.render.resolution_y = ph
        cam.data.ortho_scale = max(2 * R, H); cam.location = (0, -300, H / 2); cam.rotation_euler = (pi / 2, 0, 0)
        two_pass(sc, os.path.join(TMP, 'impostor'), [bpy.data.objects[nm]])                     # albedo x sky occlusion, and the crown's own normals
        at[y0:y0 + ph, x0:x0 + pw] = load(os.path.join(TMP, 'impostor_alb.png')); an[y0:y0 + ph, x0:x0 + pw] = load(os.path.join(TMP, 'impostor_nrm.png'))[..., :3]
        M = Mesh(); u0, v0, u1, v1 = x0 / A, y0 / A, (x0 + pw) / A, (y0 + ph) / A
        for k in range(3):
            a = pi * k / 3; d = Vector((cos(a), sin(a), 0)); nf = Vector((-sin(a), cos(a), 0)); cs = []
            for t in (-1, 0, 1):
                u = u0 + (u1 - u0) * (.5 + .5 * t); n0 = (nf * .8 + Z * .25 + d * t * .2).normalized(); n1 = (nf * .7 + Z * .5 + d * t * .2).normalized()   # the normal map carries the crown's form
                cs.append((M.vert(d * R * t, (u, v0), (.8, .8, .8), tuple(n0)), M.vert(d * R * t + Z * H, (u, v1), (1, 1, 1), tuple(n1))))
            for i in (0, 1): M.face((cs[i][0], cs[i + 1][0], cs[i + 1][1], cs[i][1]), 'leaf_far')
        T[nm + '_far'] = M.tris(); slot[nm] = M
    for o in sc.objects: o.hide_render = False
    al = at[..., 3]; mean = (at[..., :3] * al[..., None]).sum((0, 1)) / al.sum(); at[..., :3] = np.where(al[..., None] > .03, at[..., :3], mean)   # no dark fringe in the mips
    at[..., :3] = 1 - (1 - at[..., :3]) ** 1.8                                                # sky-only light is dim: lift it to the hero trees' sunlit level
    an[al < .03] = (.5, .5, 1)
    material('leaf_far', save(at[..., :3], os.path.join(TMP, 'leaf_far_albedo.png'), alpha=al), save(an, os.path.join(TMP, 'leaf_far_normal.jpg'), data=True), .9, cut=True)
    for nm, M in slot.items(): M.build(nm + '_far')

# ---------------------------------------------------------------- understory
UND = lambda i: tile_rect(i, 4, 4)

def bush(name, seed, H, R, tile):
    """Arching stems, each carrying two separate leaf clusters, so the outline is broken and wood shows in the gaps."""
    rnd = random.Random(seed); M = Mesh(); cr = .38 * min(R, H)
    for i in range(6):
        a = tau * i / 6 + rnd.uniform(-.4, .4); rr = R * rnd.uniform(.25, .65); hh = H * rnd.uniform(.38, .68); o = Vector((cos(a), sin(a), 0))
        p = [Vector((0, 0, -.1)) + o * .05, o * rr * .3 + Z * hh * .45, o * rr * .7 + Z * hh * .85, o * rr + Z * hh]
        M.tube(p, [.035, .028, .018, .008], 'bark_oak', 3, col=(.5, .48, .42))
        clump(M, rnd, p[3], cr * rnd.uniform(.85, 1.1), 14, [UND(tile)], 'leaf_understory', o, 1, -.5, 1)
        clump(M, rnd, p[2] + Z.cross(o) * rnd.choice((-1, 1)) * cr * .6 - Z * cr * .3, cr * rnd.uniform(.65, .9), 14, [UND(tile)], 'leaf_understory', o, .8, -.5, 1)
    M.build(name); return M.tris()

def tuft(M, rnd, n, H, W, tiles, mat='leaf_understory', spread=.1, lean=.35, segs=3, col=None):
    for i in range(n):
        phi = tau * i / n + rnd.uniform(-.4, .4); o = Vector((cos(phi), sin(phi), 0)); h = H * rnd.uniform(.8, 1.0)
        base = o * rnd.uniform(0, spread) + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) * spread * .5; ln = lean * rnd.uniform(.2, 1)
        pts = [base + Z * (h * j / segs) + o * (h * ln * (j / segs) ** 2) for j in range(segs + 1)]
        M.strip(pts, Z.cross(o), W * rnd.uniform(.85, 1.1), UND(rnd.choice(tiles)), mat, col or tint(rnd, .85, 1.1), nup=.75)

def grass(name, seed, H, W, tiles, n=10):
    M = Mesh(); tuft(M, random.Random(seed), n, H, W, tiles); M.build(name); return M.tris()

def meadow_cards(M, rnd, n, h0, h1, tiles, dry, seed, R=1.0):
    """Vertical blade cards over a 2R x 2R plot. Each card is one leaf_grass column (sub-window in u); Blender v runs 1 at
    the root to 0 at the tip, so glTF / Godot UV.y = 0 at the root. COLOR_0: root shade times a dry-to-lush field."""
    for i in range(n):
        a_ = rnd.random() * tau; rr = R * 1.15 * sqrt(rnd.random()); x, y = cos(a_) * rr, sin(a_) * rr      # round plot, thinning and shortening at the rim so copies blend
        h = (h0 + (h1 - h0) * rnd.random() ** 1.4) * (1 - .55 * float(sstep(.55, 1.15, rr / R)))
        phi = rnd.random() * tau; o = Vector((cos(phi), sin(phi), 0)); sd = Z.cross(o); lean = rnd.uniform(.05, .3)
        d = min(1, max(0, .35 + .9 * noise.noise(Vector((x * .9, y * .9, seed))) + dry)) * .8
        tn = (1 + .14 * d, 1 + .02 * d, 1 - .38 * d); ti = rnd.choice(tiles); a0 = rnd.uniform(0, .35)
        b = Vector((x, y, -.03)); pts = [b + Z * (h * j / 2) + o * (h * lean * (j / 2) ** 2) for j in range(3)]
        nv = (o * .25 + Z * .9).normalized(); jit = Vector((rnd.uniform(-.15, .15), rnd.uniform(-.15, .15), 0))
        M.fan(pts, sd, h * rnd.uniform(.55, .85), ((ti + a0) / 4, 1, (ti + a0 + .65) / 4, 0), 'leaf_grass',
              lambda t, q, tn=tn: tuple(c * (.42 + .58 * t ** .55) for c in tn), lambda q, nv=nv, jit=jit: tuple((nv + jit).normalized()))

def grass_patch(name, seed, n, h0, h1, tiles, dry):
    M = Mesh(); meadow_cards(M, random.Random(seed), n, h0, h1, tiles, dry, seed); M.build(name); return M.tris()

def flower_patch(name, seed):
    """Meadow plot with dandelion, celandine and periwinkle in flower among the grass."""
    rnd = random.Random(seed); M = Mesh(); meadow_cards(M, rnd, 56, .2, .6, (0, 3), -.2, seed)
    for i in range(26):
        tile, top = rnd.choice(((10, True), (12, True), (11, False), (10, True)))
        x, y = rnd.uniform(-.95, .95), rnd.uniform(-.95, .95); h = rnd.uniform(.22, .42) * (1.4 if tile == 11 else 1)
        phi = rnd.random() * tau
        for k in (0, 1):                                      # crossed pair
            o = Vector((cos(phi + k * pi / 2), sin(phi + k * pi / 2), 0)); b = Vector((x, y, -.02))
            M.fan([b, b + Z * h + o * .03], Z.cross(o), h * .9, UND(tile), 'flower_petals', lambda t, q: (.6 + .4 * t,) * 3, lambda q, o=o: tuple((o * .3 + Z * .9).normalized()))
        if top:                                               # open head seen from above
            p = Vector((x + rnd.uniform(-.05, .05), y + rnd.uniform(-.05, .05), h * rnd.uniform(.7, .95))); r = rnd.uniform(.03, .05); a = rnd.random() * tau
            ax = Vector((cos(a), sin(a), rnd.uniform(-.2, .2))).normalized()
            M.strip([p - ax * r, p + ax * r], Z.cross(ax).normalized(), 2 * r, UND(13), 'flower_petals', (1, 1, 1) if tile == 10 else (1.05, .95, .55), nup=.85)
    M.build(name); return M.tris()

def flower(name, seed, kinds, H):
    rnd = random.Random(seed); M = Mesh()
    tuft(M, rnd, 4, H * .6, H * .8, (4, 5), spread=.12)
    for i in range(8):
        tile, top = rnd.choice(kinds)
        tuft(M, rnd, 1, H * rnd.uniform(.7, 1.15) * (1.5 if tile == 11 else 1), H, (tile,), 'flower_petals', spread=.3, segs=2, col=(1, 1, 1))
        if top:
            p = Vector((rnd.uniform(-.3, .3), rnd.uniform(-.3, .3), H * rnd.uniform(.5, .95))); r = rnd.uniform(.035, .06); a = rnd.random() * tau
            ax = Vector((cos(a), sin(a), rnd.uniform(-.3, .3))).normalized()
            M.strip([p - ax * r, p + ax * r], Z.cross(ax).normalized(), 2 * r, UND(13), 'flower_petals', top, nup=.8)
    M.build(name); return M.tris()

def lily(name, seed):
    rnd = random.Random(seed); M = Mesh(); pads = []
    while len(pads) < 11:
        a = rnd.random() * tau; d = rnd.random() ** .6 * .85; r = rnd.uniform(.16, .3); x, y = cos(a) * d, sin(a) * d
        if all(hypot(x - px, y - py) > (r + pr) * .8 for px, py, pr in pads): pads.append((x, y, r))
    r0, c0 = UND(14), tint(rnd)
    for x, y, r in pads:
        rot = rnd.random() * tau; z = rnd.uniform(.012, .03); c = tint(rnd, .8, 1.1)
        ctr = M.vert((x, y, z), ((r0[0] + r0[2]) / 2, (r0[1] + r0[3]) / 2), c, (0, 0, 1)); ring = []
        for k in range(8):
            a = tau * k / 8; ca, sa = cos(a) * 1.08, sin(a) * 1.08
            ring.append(M.vert((x + cos(a + rot) * r * 1.08, y + sin(a + rot) * r * 1.08, z + rnd.uniform(-.006, .012)),
                               (r0[0] + (r0[2] - r0[0]) * min(1, max(0, .5 + ca * .5)), r0[1] + (r0[3] - r0[1]) * min(1, max(0, .5 + sa * .5))), c, (0, 0, 1)))
        for k in range(8): M.face((ctr, ring[k], ring[(k + 1) % 8]), 'leaf_understory')
    r5 = UND(15); cu, cv, hw = (r5[0] + r5[2]) / 2, (r5[1] + r5[3]) / 2, (r5[2] - r5[0]) / 2
    for x, y, r in pads[:3]:                                 # blossoms: two rings of petal wedges cut from the top-down flower tile
        p = Vector((x + r * 1.1, y + r * .4, .05)); s = .15
        for ring, (n, tilt, sc) in enumerate(((7, .3, 1.0), (5, .95, .7))):
            for k in range(n):
                a = tau * k / n + ring * .4; o = Vector((cos(a), sin(a), 0)); t = Vector((-sin(a), cos(a), 0)); w = .42
                tip = p + o * (s * sc * cos(tilt)) + Z * (s * sc * sin(tilt))
                uvf = lambda rr, ss: (cu + hw * (rr * cos(a) - ss * sin(a)), cv + hw * (rr * sin(a) + ss * cos(a)))
                q = [(p - t * (s * sc * w * .3), uvf(.05, -w * .3)), (p + t * (s * sc * w * .3), uvf(.05, w * .3)), (tip + t * (s * sc * w), uvf(.95, w)), (tip - t * (s * sc * w), uvf(.95, -w))]
                M.face([M.vert(pp, uu, (1, 1, 1), (0, 0, 1)) for pp, uu in q], 'flower_petals')
    M.build(name); return M.tris()

# ---------------------------------------------------------------- scanned meshes
GLTF = {}
def scans(aid):
    if aid not in GLTF:
        before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=polyhaven.find(aid))
        GLTF[aid] = {o.name: o for o in set(bpy.data.objects) - before}
    return GLTF[aid]

def scan_mesh(name, aid, src, mat, size, tris, rotz=0.0, sink=.04):
    """One object of a scanned set, decimated to budget with its UVs kept, scaled to about `size`, origin at the base centre.
    COLOR_0 carries contact shading: darker where the object meets the ground."""
    o = scans(aid).pop(src); me = o.data; me.transform(o.matrix_world); o.matrix_world = Matrix()
    me.calc_loop_triangles(); n = len(me.loop_triangles)
    if n > tris:
        d = o.modifiers.new('d', 'DECIMATE'); d.ratio = tris / n; d.use_collapse_triangulate = True
        with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]): bpy.ops.object.modifier_apply(modifier='d')
        me = o.data
    co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
    if rotz: c, sn = cos(rotz), sin(rotz); co[:, :2] = co[:, :2] @ np.array([[c, sn], [-sn, c]], np.float32)
    lo, hi = co.min(0), co.max(0); k = float(np.mean(np.array(size) / (hi - lo)))
    co = (co - A3((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2] + sink * (hi[2] - lo[2]))) * k
    me.vertices.foreach_set('co', co.ravel())
    for a in list(me.color_attributes): me.color_attributes.remove(a)
    if 'custom_normal' in me.attributes: me.attributes.remove(me.attributes['custom_normal'])
    g = .62 + .38 * np.clip(co[:, 2] / (.3 * co[:, 2].max()) + .1, 0, 1)
    li = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', li)
    col = np.ones((len(li), 4), np.float32); col[:, :3] = g[li, None]
    ca = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER'); ca.data.foreach_set('color', col.ravel()); me.color_attributes.active_color = ca
    me.materials.clear(); me.materials.append(MAT[mat]); me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.update()
    o.name = name; me.name = name; me.calc_loop_triangles(); return len(me.loop_triangles)

# ---------------------------------------------------------------- geology
def box_uv(co, n, scale):
    a = (abs(n.x), abs(n.y), abs(n.z)); k = a.index(max(a))
    return ((co.y, co.z) if k == 0 else (co.x, co.z) if k == 1 else (co.x, co.y))[0] / scale, ((co.y, co.z) if k == 0 else (co.x, co.z) if k == 1 else (co.x, co.y))[1] / scale

def rock(name, size, seed, sub, moss, cuts, tile=3.0, sink=.1):
    """Noise-shaped lump cut by fracture planes with a rounded arris, a weathered joint or two, smooth-shaded throughout.
    Moss: rock_mossy on up-facing faces only; its cushion sits mid-tile and fades to bare granite, so the material seam never shows."""
    rnd = random.Random(seed); off = Vector((seed * 7.3, seed * 3.1, seed * 5.7)); bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
    planes = [(Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, .7))).normalized(), rnd.uniform(.4, .75)) for i in range(cuts)]
    planes.append((Vector((rnd.gauss(0, .25), rnd.gauss(0, .25), 1)).normalized(), rnd.uniform(.5, .7)))   # a tilted flat top
    joints = [(Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, .5))).normalized(), rnd.uniform(-.35, .35)) for i in range(sub - 3)]
    cav = {}; jw = .55 / 2 ** (sub - 2); kb = .025
    for v in bm.verts:
        p = v.co.normalized(); n1 = noise.fractal(p * 1.2 + off, 1.0, 2.0, 5); n2 = abs(noise.noise(p * 2.6 + off)); n3 = noise.fractal(p * 6 + off, .9, 2.1, 3)
        q = p * (1 + .2 * n1 - .14 * n2); c = .26 * n1 - .22 * n2 + .1 * n3
        for pn, pd in planes: q -= pn * (kb * log1p(exp(min((q.dot(pn) - pd) / kb, 30))))
        for jn, jd in joints:
            g = exp(-((q.dot(jn) - jd + .08 * n1) / jw) ** 2); q -= p * (.07 * g); c -= .22 * g
        v.co = q * (1 + .03 * n3); cav[v.index] = c
    for k in range(3):                                       # cuts eat into the lump, so stretch it back to the requested size
        lo = min(v.co[k] for v in bm.verts); hi = max(v.co[k] for v in bm.verts)
        for v in bm.verts: v.co[k] = ((v.co[k] - lo) / (hi - lo) - .5) * size[k]
    zmin = min(v.co.z for v in bm.verts); h = max(v.co.z for v in bm.verts) - zmin
    for v in bm.verts: v.co.z -= zmin + h * sink
    bm.normal_update(); M = Mesh(); idx = {}
    isup = lambda n: n.z > max(abs(n.x), abs(n.y))
    top = [v.co for v in bm.verts if v.co.z > .7 * h * (1 - sink)]; mx = sum(c.x for c in top) / len(top); my = sum(c.y for c in top) / len(top)
    if moss:                                                 # size the tile so the cushion fits the top plateau: moss stops short of the steep sides
        rin = min(hypot(f.calc_center_median().x - mx, f.calc_center_median().y - my) for f in bm.faces if f.normal.z > 0 and not isup(f.normal))
        tile = min(max(2.6 * rin, tile * .6), tile * 1.8)
    ox = .5 - mx / tile; oy = .5 - my / tile
    for v in bm.verts:
        g = .5 + .5 * min(1, max(0, v.co.z / h * 1.6 + .1)); c = min(1.08, max(.5, 1 + 1.6 * cav[v.index])) * g
        idx[v] = M.vert(v.co, (0, 0), (c, c, c * (.97 + .03 * g)))
    for f in bm.faces:
        n = f.normal; c = f.calc_center_median(); m = moss and isup(n) and hypot(c.x - mx, c.y - my) < tile * .5
        M.face([idx[v] for v in f.verts], 'rock_mossy' if m else 'rock_granite', [(a + ox, b + oy) for a, b in (box_uv(v.co, n, tile) for v in f.verts)])
    bm.free(); M.build(name, sharp=42, mats=['rock_granite'] + ['rock_mossy'] * moss); return M.tris()

def cliff(name, seed, layers, columns, tintf, mat):
    """40 m wide x 35 m tall x 12 m deep. Front faces Blender -Y (glTF +Z). Left/right edges match, so copies tile along X."""
    W, H, D, nx, nz = 40.0, 35.0, 12.0, 76, 58; rnd = random.Random(seed); off = Vector((seed * 3.7, seed * 1.3, seed * 9.1)); R = W / tau
    def steps(n, lo, hi):
        out = []
        while len(out) < n: out += [rnd.random()] * rnd.randint(lo, hi)
        return out[:n]
    def soften(a, k=5):                                       # ledges keep their rhythm but lose the stair-step risers
        a = np.array(a); w = np.hanning(k + 2)[1:-1]; w /= w.sum()
        return list(np.convolve(np.concatenate([a[-k:], a, a[:k]]), w, 'same')[k:-k])
    lay = soften(steps(400, 6, 22)); colv = soften(steps(nx * 4, 5, 20), 7); M = Mesh(); grid = []; ys = []; DM = DISP[mat]; dn = DM.shape[0]
    for j in range(nz + 1):
        z = H * j / nz - .5; row = []; yr = []
        for i in range(nx + 1):
            th = tau * (i % nx) / nx; P = Vector((cos(th) * R, sin(th) * R, z))
            big = noise.fractal(P * .07 + off, 1.0, 2.0, 4); med = noise.fractal(P * .3 + off, 1.0, 2.0, 3)
            L = lay[int((z + 4 + 1.6 * noise.noise(P * .1 + off)) * 4) % 400]
            C = colv[int((i % nx) * 4 + 9 * noise.noise(Vector((P.x * .15, P.y * .15, z * .22)) + off)) % (nx * 4)]
            y = -D / 2 + 1.0 + 3.0 * (max(z, 0) / H) ** 1.15 + layers * 1.7 * L + columns * 1.5 * C + 2.0 * big + .35 * med - 1.4 * exp(-max(z, 0) / 2.5)
            fv = z / W * dn; fu = i / nx * dn; v0 = int(floor(fv)); u0 = int(floor(fu)); fv -= v0; fu -= u0; g = lambda a, b: float(DM[(v0 + a) % dn, (u0 + b) % dn])
            y -= 2.6 * ((g(0, 0) * (1 - fu) + g(0, 1) * fu) * (1 - fv) + (g(1, 0) * (1 - fu) + g(1, 1) * fu) * fv - .5)      # the scan's own ledges, in step with its texture
            e = min(1, min(i, nx - i) / 4); e = e * e * (3 - 2 * e)     # every cliff shares one edge profile, so A and B also abut
            y = (-D / 2 + 2.6 + 3.0 * (max(z, 0) / H) ** 1.15) * (1 - e) + y * e
            y = min(max(y, -D / 2), D / 2 - 1.5); yr.append(y)
            row.append((Vector((-W / 2 + W * i / nx, y, z)), L, C))
        grid.append(row); ys.append(yr)
    vid = []
    for j, row in enumerate(grid):
        r = []
        for i, (p, L, C) in enumerate(row):
            nb = [ys[min(nz, max(0, j + dj))][(i + di) % nx] for dj in (-2, 0, 2) for di in (-2, 0, 2)]
            ao = min(1.08, max(.75, 1 - .12 * (p.y - sum(nb) / 9))) * (.72 if ys[min(nz, j + 2)][i % nx] < p.y - .3 else 1)                           # recesses darker
            streak = 1 - .25 * max(0, noise.noise(Vector((p.x * .5, 0, p.z * .04)) + off)) * (p.z / H)
            t = tintf(L, C, p.z / H); k = ao * streak
            en = None
            if i in (0, nx):                                  # both ends carry the shared edge profile's own normal, so abutting copies shade as one
                en = tuple(Vector((0, -1, 3.0 * 1.15 * (max(p.z, 1e-3) / H) ** .15 / H)).normalized())
            r.append(M.vert(p, (p.x / W + .5, p.z / W), (t[0] * k, t[1] * k, t[2] * k), en))
        vid.append(r)
    for j in range(nz):
        for i in range(nx): M.face((vid[j][i], vid[j][i + 1], vid[j + 1][i + 1], vid[j + 1][i]), mat)
    cap = []
    for i in range(nx + 1):                                   # mossy top shelf back to y=+D/2
        p = grid[nz][i][0]; x = p.x
        a = M.vert(p, (x / 4, p.y / 4), (.8, .85, .75)); b = M.vert((x, D / 2, p.z + .6 * noise.noise(Vector((cos(tau * (i % nx) / nx) * R, sin(tau * (i % nx) / nx) * R, 50)) * .3)), (x / 4, D / 8), (.8, .85, .75))
        cap.append((a, b))
    for i in range(nx): M.face((cap[i][0], cap[i + 1][0], cap[i + 1][1], cap[i][1]), 'rock_mossy')
    M.build(name, sharp=48); return M.tris()

def endcap(M, ring, centre, R):
    c = M.vert(centre, (.5, .5), (.8, .8, .8)); new = []
    for k, vi in enumerate(ring[:-1]):
        a = tau * k / (len(ring) - 1); new.append(M.vert(M.v[vi], (.5 + .48 * cos(a), .5 + .48 * sin(a)), (.75, .72, .7)))
    for k in range(len(new)): M.face((c, new[k], new[(k + 1) % len(new)]), 'bark_endgrain')

def log(name, L=18.0, r0=1.55, seed=5, decay=0.0, root=True):
    """Fallen trunk lying along X: sags into the ground between its ends (about a fifth of the girth buried), the section
    flattened and ridged where it has split, moss across the top. root=True gives the base a torn-up root plate;
    decay softens the whole log (sunk, slumped section, bark sloughed to grey heartwood, heavier moss, hollow end)."""
    rnd = random.Random(seed); M = Mesh(); n = 30; sides = 26; pts = []; rads = []; off = Vector((seed * 2.1, seed * 5.3, 1.7))
    fl = fluted(.7 + seed)
    for i in range(n + 1):
        t = i / n; r = r0 * (1 - .36 * t + .3 * exp(-t * 9) * root) * (1 - .25 * decay * t)
        sag = .3 * r0 * sin(pi * t) * (1 + decay)                                      # the middle has settled into the soil
        pts.append(Vector((-L / 2 + L * t, .22 * L / 18 * sin(t * 2.2 + seed), r * (.78 - .25 * decay) - sag + .08 * r0 * sin(t * 5 + seed)))); rads.append(r)
    squash = 1 - .28 * decay
    def radf(i, a):
        t = i / n; c, sn = cos(a), sin(a)
        k = 1 + (fl(1.2 + t * 18, a)[0] - 1) * (.9 - .6 * decay) + .06 * noise.noise(Vector((t * 7, c * 2, sn * 2)) + off)
        k -= .12 * max(0, cos(a - 1.9 - .6 * t)) ** 12 * sstep(.15, .3, t) * sstep(.95, .75, t)     # a long split down one flank
        return k * (1 - (1 - squash) * sn * sn)
    def col(pos, i, a):
        g = (.45 + .55 * min(1, max(0, (pos.z + r0 * .3) / (1.6 * r0)))) * fl(1.2 + i * .8, a)[1]   # ground-contact shade
        m = float(sstep(.2, .7, sin(a) + .25 * noise.noise(Vector((i * .4, a, seed))) + .3 * decay))        # moss creeps over the top
        return (g * (.95 - .5 * m), g * (1 - .15 * m), g * (.9 - .55 * m))
    def mat(i, k):
        up = False
        if decay and noise.noise(Vector((i * .35, k * .4, seed))) > .25 and not up: return 'bark_pine'      # sloughed bark: grey wood
        return 'bark_sequoia_moss' if up and 0 < i < n else 'bark_sequoia'
    rings = M.tube(pts, rads, mat, sides, urep=4, vscale=3 * r0 / 1.55, col=col, radf=radf, u0=.5)
    head = rings[-1]                                                               # broken end: jagged splinters, hollow if decayed
    for vi in head[:-1]:
        v = M.v[vi]; M.v[vi] = (v[0] + rnd.uniform(-.3, .9) * r0 * .6 * (1 if rnd.random() < .6 else .3), v[1], v[2])
    M.v[head[-1]] = M.v[head[0]]
    endcap(M, head, pts[-1] - Vector((.3 * r0, 0, 0)), 1)
    if decay:                                                                       # rot: the heart of the cap is gone dark
        for vi in range(len(M.v) - sides - 1, len(M.v)): c = M.col[vi]; M.col[vi] = (c[0] * .35, c[1] * .33, c[2] * .3)
    if root:                                                                        # root plate: a disc of torn soil and roots standing on edge
        b = pts[0]; R = rads[0] * 1.6; ring = []
        cen = M.vert(b + Vector((-.35, 0, .1)), (.5, .5), (.42, .4, .36))
        for k in range(19):
            a = tau * k / 18; rr = R * (.8 + .35 * noise.noise(Vector((cos(a) * 1.7, sin(a) * 1.7, seed)))) if k < 18 else None
            if k == 18: ring.append(ring[0]); break
            q = b + Vector((-.1 * rnd.random(), cos(a) * rr, max(sin(a) * rr * .85, -rads[0] * .9)))
            ring.append(M.vert(q, (.5 + .5 * cos(a), .5 + .5 * sin(a)), (.5, .46, .4)))
        for k in range(18): M.face((cen, ring[k + 1], ring[k]), 'rock_mossy')
        back = [M.vert(Vector(M.v[vi]) + Vector((.35, 0, 0)), M.uv[vi], (.4, .37, .33)) for vi in ring]      # the plate's soil face, toward the trunk
        cb = M.vert(Vector(M.v[cen]) + Vector((.5, 0, 0)), (.5, .5), (.35, .33, .3))
        for k in range(18): M.face((cb, back[k], back[k + 1]), 'rock_mossy')
        for k in range(18): M.face((ring[k], ring[k + 1], back[k + 1], back[k]), 'rock_mossy')
        for k in range(11):                                                         # roots torn out of the plate
            a = tau * (k + rnd.random() * .5) / 11; d = Vector((-.45, cos(a), sin(a) * .85)).normalized(); l = R * rnd.uniform(.25, .65)
            p0 = b + Vector((0, cos(a), sin(a) * .85)) * R * .6
            if p0.z < -.2: continue
            M.tube([p0, p0 + d * l * .5 + Vector((0, 0, -.1)), p0 + d * l], [.16 * r0 / 1.55 + .05, .1 * r0 / 1.55 + .03, .015], 'bark_sequoia', 5, vscale=2, col=(.42, .38, .34), u0=rnd.random())
    for t, a in ((.3, 1.2), (.55, 2.0), (.75, .9)):                                 # branch stubs
        if decay and t > .5: continue
        p = pts[int(t * n)]; d = Vector((.2, cos(a), sin(a))).normalized(); rr = rads[int(t * n)]
        M.tube([p, p + d * rr * 1.25, p + d * (rr + 1.2 * r0 / 1.55)], [.3 * r0 / 1.55, .26 * r0 / 1.55, .1], 'bark_sequoia', 6, vscale=2, col=(.8, .8, .8))
    M.build(name); return M.tris()

def stump(name):
    rnd = random.Random(9); M = Mesh(); sides = 28; fl = fluted(2.2)
    zs = [-.4, .15, .5, 1.0, 1.6, 2.2, 2.8]; pts = [Vector((0, 0, z)) for z in zs]
    def col(pos, i, a):
        g = min(1, max(0, pos.z / 1.4)); c = fl(pos.z, a)[1] * (.5 + .5 * g); return (c * (.86 + .14 * g), c * (.9 + .1 * g), c * (.78 + .22 * g))
    rings = M.tube(pts, [1.7 - .06 * z for z in zs], lambda i, k: 'bark_sequoia_moss' if i < 5 else 'bark_sequoia', sides,
                   urep=4, vscale=3, col=col, radf=lambda i, a: fl(zs[i] * .8, a)[0])
    for k, vi in enumerate(rings[-1][:-1]):
        v = M.v[vi]; M.v[vi] = (v[0], v[1], v[2] + .5 * noise.noise(Vector((k * .45, 0, 3))) + (.4 if k % 9 == 4 else 0) * rnd.random())
    M.v[rings[-1][-1]] = M.v[rings[-1][0]]
    endcap(M, rings[-1], Vector((0, 0, 2.45)), 1)
    M.build(name); return M.tris()

# ---------------------------------------------------------------- build everything
# real branches for the conifers (rendering resets the scene, so these come first too)
FB = bough_sprites('fir_sapling_medium', 'fir_sapling_medium_a_LOD0', [(5.55, 5.95, 0.0), (3.8, 4.2, 3.93), (5.9, 6.3, 5.5), (6.6, 7.0, 3.14), (4.5, 4.9, 0.0)])
PB = bough_sprites('pine_sapling_medium', 'pine_sapling_medium_a_LOD0', [(6.6, 7.0, 5.5), (7.7, 8.1, .79), (9.45, 9.85, 2.36), (3.85, 4.25, .79), (8.4, 8.8, 3.14)], reach=.04)
if os.environ.get('FLORA_ONLY') == 'boughs': raise SystemExit
build_textures()
T = {}
T['Sequoia_A'] = sequoia('Sequoia_A', 78, 3.0, .4, 1); T['Sequoia_B'] = sequoia('Sequoia_B', 68, 2.6, 2.1, 2, .02)
T['Sequoia_A_mid'] = sequoia('Sequoia_A_mid', 78, 3.0, .4, 1, mid=True); T['Sequoia_B_mid'] = sequoia('Sequoia_B_mid', 68, 2.6, 2.1, 2, .02, mid=True)
T['Pine_A'] = pine('Pine_A', 32, .46, .32, 5.6, 3); T['Pine_B'] = pine('Pine_B', 26, .4, .5, 4.6, 4, .03)
T['Pine_A_mid'] = pine('Pine_A_mid', 32, .46, .32, 5.6, 3, mid=True); T['Pine_B_mid'] = pine('Pine_B_mid', 26, .4, .5, 4.6, 4, .03, mid=True)
for nm, S, seed in (('Birch_A', birch(17, .05, 0), 5), ('Birch_B', birch(14.5, .1, 2), 6), ('Oak_A', OAK, 7), ('Willow_A', WILLOW, 8)):
    T[nm] = grow(nm, S, seed)
    T[nm + '_mid'] = grow(nm + '_mid', S, seed, MIDK[nm])
impostors()
T['Fern_A'] = scan_mesh('Fern_A', 'fern_02', 'fern_02_a', 'leaf_fern', (1.7, 1.7, .8), 560, sink=.02)
T['Fern_B'] = scan_mesh('Fern_B', 'fern_02', 'fern_02_d', 'leaf_fern', (1.5, 1.4, .6), 560, sink=.02)
T['Bush_A'] = bush('Bush_A', 1, 1.6, 1.1, 2); T['Bush_B'] = bush('Bush_B', 2, 2.4, 1.3, 3)
T['Grass_A'] = grass('Grass_A', 1, .5, .55, (4, 5)); T['Grass_B'] = grass('Grass_B', 2, 1.0, .9, (6, 7))
T['Reed_A'] = grass('Reed_A', 3, 2.0, 1.5, (8, 9))
T['Flower_A'] = flower('Flower_A', 1, [(10, (1, 1, 1))], .45)
T['Flower_B'] = flower('Flower_B', 2, [(11, None), (12, (1, 1, 1))], .5)
T['Lily_A'] = lily('Lily_A', 1)
T['GrassPatch_A'] = grass_patch('GrassPatch_A', 21, 110, .25, .75, (0, 1, 3), -.25)
T['GrassPatch_B'] = grass_patch('GrassPatch_B', 22, 100, .35, .9, (1, 1, 0, 2), 0)
T['FlowerPatch_A'] = flower_patch('FlowerPatch_A', 23)
T['Rock_A'] = scan_mesh('Rock_A', 'rock_moss_set_02', 'rock_moss_set_02_rock08', 'rock_moss_b', (1.6, 1.3, 1.0), 1200)
T['Rock_B'] = scan_mesh('Rock_B', 'rock_moss_set_01', 'rock_moss_set_01_rock03', 'rock_moss_a', (2.6, 2.0, 1.5), 1400)
T['Rock_C'] = scan_mesh('Rock_C', 'rock_moss_set_02', 'rock_moss_set_02_rock10', 'rock_moss_b', (4.0, 3.0, 1.3), 1400)
T['Rock_D'] = scan_mesh('Rock_D', 'rock_moss_set_01', 'rock_moss_set_01_rock04', 'rock_moss_a', (2.4, 2.2, 3.4), 1500)
T['Boulder_A'] = scan_mesh('Boulder_A', 'namaqualand_boulder_04', 'boulder_04', 'rock_boulder_a', (10, 8, 7), 5600, sink=.08)
T['Boulder_B'] = scan_mesh('Boulder_B', 'namaqualand_boulder_03', 'boulder_03_LOD0', 'rock_boulder_b', (12, 9, 8.5), 5600, sink=.08)
for d in GLTF.values():                                      # the rest of each scanned set is not shipped
    for o in d.values(): bpy.data.objects.remove(o)
T['Cliff_A'] = cliff('Cliff_A', 1, 1.9, .5, lambda L, C, z: (1.0 - .06 * L, .94 + .04 * L, .88 + .08 * L), 'rock_cliff')            # canyon sandstone
T['Cliff_B'] = cliff('Cliff_B', 2, .55, 1.9, lambda L, C, z: (.92 + .08 * C, .93 + .07 * C, .95 + .05 * C), 'rock_cliff_alpine')     # alpine granite
T['Log_A'] = log('Log_A'); T['Log_B'] = log('Log_B', 8.0, .62, 11, 1.0, False); T['Stump_A'] = stump('Stump_A')

for k, v in T.items(): print(f'{k:14s} {v:6d} tris')
# Self-check: the contract other agents build against.
for k, v in T.items():
    if k.endswith('_far'): assert v <= 24, (k, v)
    elif k.endswith('_mid'): assert v <= 1500, (k, v)
    elif k.split('_')[0] in ('Sequoia', 'Pine', 'Birch', 'Oak', 'Willow'): assert 5000 <= v <= 22000, (k, v)
    elif k.startswith(('GrassPatch', 'FlowerPatch')): assert 250 <= v <= 500, (k, v)
    elif k.split('_')[0] in ('Fern', 'Bush', 'Grass', 'Reed', 'Flower', 'Lily'): assert 60 <= v <= 600, (k, v)
    elif k.startswith('Rock'): assert v <= 1500, (k, v)
    elif k.startswith('Boulder'): assert v <= 6000, (k, v)
    elif k.startswith('Cliff'): assert v <= 10000, (k, v)
    elif k.startswith('Log'): assert v <= 6000, (k, v)
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, 'nature', 'flora.glb'), export_format='GLB', export_apply=False, export_yup=True,
                          export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_image_format='AUTO')
print('flora.glb', round(os.path.getsize(os.path.join(ROOT, 'nature', 'flora.glb')) / 1e6, 1), 'MB')
assert os.path.getsize(os.path.join(ROOT, 'nature', 'flora.glb')) <= 90e6
