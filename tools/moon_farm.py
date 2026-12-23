"""STRATA 2062 moon colony and farm life -> moon/moon_farm.glb (metres, Y-up, road along -Z).

Run from the project root:  blender -b --factory-startup --python tools/moon_farm.py
Env: OUT=path redirects the GLB, RENDER=dir writes one Eevee still per object for review.

No textures: every object is vertex coloured (sRGB) and carries a flag channel in UV for the Godot shaders.
  Crops, racks, buildings, stands (moon_crop.gdshader):
    U = 0 foliage (translucent, sways; .25 = under grow lights), 1 fruit/flower (glossy), 2 structure (matte), 3 emissive (COLOR x energy),
        4 window (emissive at night, glass by day)
    V = sway weight 0..1 (0 at the root)
  People (people.gdshader): U = 0 top (instance colour), 1 skin, 2 hair, 3 trousers (darkened instance colour),
    4 shoes; V = arm weight 0..1 for the cheer and wave.
Each object is one mesh with one material; moon.gd replaces the material.
"""
import bpy, os, random
from math import *
from mathutils import Vector, Matrix

bpy.ops.wm.read_factory_settings(use_empty=True)
OUT = os.environ.get('OUT', 'moon/moon_farm.glb')
R = random.Random(2062)
STATS = {}

def hexc(h):
    h = h.lstrip('#'); return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))

def jit(c, k=.08):
    f = 1 + R.uniform(-k, k); return tuple(min(1, max(0, x * f + R.uniform(-k, k) * .3)) for x in c)

class Mesh:
    def __init__(s): s.V = []; s.C = []; s.U = []; s.F = []
    def v(s, p, c, u, w):
        s.V.append(Vector(p)); s.C.append(c); s.U.append((u, w)); return len(s.V) - 1
    def f(s, *ids): s.F.append(ids)

def sway_of(p, top):
    return max(0., min(1., p[1] / top)) if top else 0.

def quad(m, a, b, c, d, col, u, top=0.):
    ids = [m.v(p, col, u, sway_of(p, top)) for p in (a, b, c, d)]; m.f(*ids)

def box(m, c, size, col, u=2, top=0., yaw=0.):
    cx, cy, cz = c; w, h, d = (x / 2 for x in size)
    rot = Matrix.Rotation(yaw, 3, 'Y')
    b = min(w, h, d) * .5
    if u == 2 and b > .06:                                                    # chamfered: no razor edges on anything solid
        b = min(b, .14); ids = {}
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    for k in range(3):
                        p = Vector(c) + rot @ Vector((sx * (w - b * (k != 0)), sy * (h - b * (k != 1)), sz * (d - b * (k != 2))))
                        ids[sx, sy, sz, k] = m.v(p, col, u, sway_of(p, top))
        def q(*k):
            a, b_, d_ = (m.V[ids[i]] for i in k[:3])
            if (b_ - a).cross(d_ - a).dot(sum((m.V[ids[i]] for i in k), Vector()) / len(k) - Vector(c)) < 0: k = k[::-1]
            m.f(*[ids[i] for i in k])
        for s in (-1, 1):
            q(*[(s, y, z, 0) for y, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
            q(*[(x, s, z, 1) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
            q(*[(x, y, s, 2) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
            for r in (-1, 1):
                q((s, r, -1, 0), (s, r, 1, 0), (s, r, 1, 1), (s, r, -1, 1))
                q((s, -1, r, 0), (s, 1, r, 0), (s, 1, r, 2), (s, -1, r, 2))
                q((-1, s, r, 1), (1, s, r, 1), (1, s, r, 2), (-1, s, r, 2))
                for z in (-1, 1): q((s, r, z, 0), (s, r, z, 1), (s, r, z, 2))
        return
    P = [Vector(c) + rot @ Vector((sx * w, sy * h, sz * d)) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    ids = [m.v(p, col, u, sway_of(p, top)) for p in P]
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        m.f(*[ids[i] for i in f])

def frame(d):
    d = Vector(d).normalized(); a = Vector((0, 0, 1)) if abs(d.y) > .9 else Vector((0, 1, 0))
    x = d.cross(a).normalized(); return x, d.cross(x).normalized()

def cyl(m, a, b, r0, r1, col, u=2, n=6, top=0., cap=True):
    a = Vector(a); b = Vector(b); x, y = frame(b - a)
    if u == 2: r = max(r0, r1); n = max(n, 8 if r > .1 else 5, 20 if r > .3 else 0, 32 if r > 1 else 0, 40 if r > 5 else 0)
    ring = lambda c, r: [m.v(c + (x * cos(tau * i / n) + y * sin(tau * i / n)) * r, col, u, sway_of(c, top)) for i in range(n)]
    A = ring(a, r0); B = ring(b, r1)
    for i in range(n):
        j = (i + 1) % n; m.f(A[i], A[j], B[j], B[i])
    if cap and r1 > 0: m.f(*B)

def ball(m, c, r, col, u=1, n=6, k=4, top=0., sy=1.):
    c = Vector(c); rows = []
    for j in range(1, k):
        t = pi * j / k
        rows.append([m.v(c + Vector((sin(t) * cos(tau * i / n) * r, cos(t) * r * sy, sin(t) * sin(tau * i / n) * r)), col, u, sway_of(c, top)) for i in range(n)])
    tp = m.v(c + Vector((0, r * sy, 0)), col, u, sway_of(c, top)); bt = m.v(c - Vector((0, r * sy, 0)), col, u, sway_of(c, top))
    for i in range(n):
        j = (i + 1) % n; m.f(tp, rows[0][j], rows[0][i]); m.f(bt, rows[-1][i], rows[-1][j])
        for q in range(len(rows) - 1): m.f(rows[q][i], rows[q][j], rows[q + 1][j], rows[q + 1][i])

def leaf(m, base, d, L, W, col, top, curl=.25, u=0):
    """A folded leaf blade: base, tip, two edge points lifted by curl. 4 triangles."""
    base = Vector(base); d = Vector(d).normalized()
    side = d.cross(Vector((0, 1, 0)));
    if side.length < .1: side = Vector((1, 0, 0))
    side.normalize(); up = side.cross(d).normalized()
    if up.y < 0: up = -up
    tip = base + d * L - up * L * .18
    mid = base + d * L * .45
    l = mid + side * W * .5 + up * W * curl; r = mid - side * W * .5 + up * W * curl
    c2 = jit(col, .06)
    ids = [m.v(p, c, u, sway_of(p, top)) for p, c in ((base, col), (l, c2), (tip, c2), (r, c2), (mid - up * W * .05, col))]
    b, li, t, ri, mi = ids
    m.f(b, li, mi); m.f(li, t, mi); m.f(b, mi, ri); m.f(mi, t, ri)

def petals(m, c, r, col, n=5, top=0., tilt=.35, centre='ffd23f'):
    c = Vector(c); cc = m.v(c + Vector((0, r * .15, 0)), hexc(centre), 1, sway_of(c, top))
    ring = [m.v(c + Vector((cos(tau * i / (2 * n)) * r * (1 if i % 2 == 0 else .45), r * tilt * (1 if i % 2 == 0 else 0),
                            sin(tau * i / (2 * n)) * r * (1 if i % 2 == 0 else .45))), col, 1, sway_of(c, top)) for i in range(2 * n)]
    for i in range(2 * n): m.f(cc, ring[(i + 1) % (2 * n)], ring[i])

def emit(name, m, mat, sharp=.84):
    me = bpy.data.meshes.new(name)
    # game (x, y, z) -> Blender (x, -z, y); the exporter's +Y up turns it back.
    me.from_pydata([(p.x, -p.z, p.y) for p in m.V], [], [tuple(f) for f in m.F])
    me.validate(clean_customdata=False)
    col = me.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER')
    uv = me.uv_layers.new(name='UVMap')
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            col.data[li].color_srgb = (*m.C[vi], 1.)
            uv.data[li].uv = m.U[vi]
    me.materials.append(mat)
    for poly in me.polygons: poly.use_smooth = True
    me.set_sharp_from_angle(angle=sharp)
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    wn = ob.modifiers.new('wn', 'WEIGHTED_NORMAL'); wn.keep_sharp = True; wn.weight = 90      # flat faces stay flat, chamfers round over
    STATS[name] = sum(len(p.vertices) - 2 for p in me.polygons)
    return ob

def material(name):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    a = nt.nodes.new('ShaderNodeVertexColor'); a.layer_name = 'Col'
    nt.links.new(a.outputs['Color'], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .6
    return m

CROP = material('farm_crop'); PERSON = material('person_cloth')

LEAF = [hexc(h) for h in ('2f6b1f', '3d7d24', '4a8f2a', '2a5c1c', '5a9a32')]
SOIL = hexc('4a3526'); TROUGH = hexc('e8e6e0'); STEEL = hexc('c9ccd1'); DARK = hexc('3a3f47')

def g(): return jit(R.choice(LEAF), .07)

# ---------------------------------------------------------------- crops (6 m row segments along z)
def tomato_row():
    m = Mesh(); top = 2.3
    box(m, (0, .18, 0), (.5, .36, 6.), TROUGH)                     # grow trough
    box(m, (0, .37, 0), (.42, .02, 5.9), SOIL)
    cyl(m, (0, 2.25, -3), (0, 2.25, 3), .012, .012, STEEL, n=4)    # top wire
    for z in (-2., 0., 2.):
        cyl(m, (0, .37, z), (0, 2.25, z), .006, .006, hexc('f0efe8'), n=3, cap=False)   # string
        pts = [Vector((R.uniform(-.05, .05), .37 + i * .32, z + R.uniform(-.06, .06))) for i in range(7)]
        for a, b in zip(pts, pts[1:]): cyl(m, a, b, .018, .015, hexc('3f6e22'), 0, 5, top, False)
        for p in pts[1:]:
            for k in range(3):
                ang = R.uniform(0, tau); d = Vector((cos(ang), R.uniform(-.3, .1), sin(ang)))
                c = g(); leaf(m, p, d, .5, .3, c, top)
                leaf(m, p + d.normalized() * .2, d + Vector((0, .35, 0)), .32, .2, c, top)
        for t in pts[1:6:1]:                                             # trusses of 4-6 fruit
            ang = R.uniform(0, tau); hang = t + Vector((cos(ang) * .12, -.12, sin(ang) * .12))
            ripe = R.random()
            for f in range(R.randint(4, 6)):
                q = hang + Vector((R.uniform(-.07, .07), -f * .035 + R.uniform(-.03, .03), R.uniform(-.07, .07)))
                hue = hexc('e0140c') if ripe > .2 else hexc('f05a10')
                ball(m, q, R.uniform(.04, .055), jit(hue, .05), 1, 6, 3, top)
    return m

def pepper_row():
    m = Mesh(); top = 1.0
    box(m, (0, .1, 0), (1.0, .2, 6.), SOIL)
    for z in (-2.25, -.75, .75, 2.25):
        for x in (-.25, .25):
            c0 = Vector((x, .2, z + R.uniform(-.1, .1)))
            cyl(m, c0, c0 + Vector((0, .45, 0)), .02, .014, hexc('3f6e22'), 0, 4, top, False)
            for k in range(11):
                ang = R.uniform(0, tau); h = R.uniform(.25, .8)
                leaf(m, c0 + Vector((cos(ang) * .05, h, sin(ang) * .05)), Vector((cos(ang), R.uniform(-.1, .4), sin(ang))),
                     .3, .15, jit(hexc('2c6418'), .08), top)
            hue = hexc(R.choice(('d42a1c', 'f2b705', 'f07a12', '3f8f22', 'b3141c')))
            for k in range(5):
                ang = R.uniform(0, tau)
                ball(m, c0 + Vector((cos(ang) * .17, R.uniform(.3, .6), sin(ang) * .17)), .045, jit(hue, .04), 1, 6, 3, top, 1.7)
    return m

def bed(m, w=1.3, L=6., h=.45):
    box(m, (0, h / 2, 0), (w, h, L), hexc('d7d3c8'))
    box(m, (0, h + .01, 0), (w - .12, .02, L - .12), hexc('2e2a26'))

def greens_bed():
    m = Mesh(); top = .5; bed(m)
    for x in (-.4, 0., .4):
        for i in range(12):
            c = Vector((x, .47, -2.75 + i * .5 + R.uniform(-.04, .04)))
            base = hexc(R.choice(('6fb43a', '7cc040', '8a2f4a', '5aa032', '9ccf55')))
            for k in range(9):
                ang = tau * k / 9 + R.uniform(-.2, .2); up = .9 if k % 3 == 0 else .45
                leaf(m, c, Vector((cos(ang), up, sin(ang))), .16, .13, jit(base, .06), top, .4)
    return m

# ---------------------------------------------------------------- people (about 1.72 m)
SKIN = (1., 1., 1.)   # white: COLOR is then the instance colour; the shader picks skin and hair tones

def person(pose):
    m = Mesh()
    def part(fn, u, w=0., *a, **k):
        n0 = len(m.V); fn(m, *a, **k)
        for i in range(n0, len(m.V)): m.U[i] = (u, w if not callable(w) else w(m.V[i]))
    # legs, shoes
    for x in (-.1, .1):
        part(cyl, 3, 0., (x, .08, 0), (x * 1.05, .5, 0), .07, .075, SKIN, 3, 6)
        part(cyl, 3, 0., (x * 1.05, .5, 0), (x * 1.1, .92, 0), .075, .095, SKIN, 3, 6)
        part(cyl, 4, 0., (x, .045, -.07), (x * 1.1, .035, .18), .06, .04, SKIN, 4, 6)
    # torso and hips
    part(cyl, 3, 0., (0, .88, 0), (0, 1.0, 0), .17, .18, SKIN, 3, 8)
    part(cyl, 0, 0., (0, 1.0, 0), (0, 1.38, 0), .17, .21, SKIN, 0, 8)
    part(cyl, 0, 0., (0, 1.38, 0), (0, 1.46, 0), .21, .08, SKIN, 0, 8)
    part(cyl, 1, 0., (0, 1.44, 0), (0, 1.52, 0), .05, .05, SKIN, 1, 5)
    part(ball, 1, 0., (0, 1.62, 0), .11, SKIN, 1, 8, 5, 0., 1.15)
    part(ball, 2, 0., (0, 1.67, -.015), .115, SKIN, 2, 8, 3, 0., .9)      # hair cap
    # arms: shoulder at (+-.24, 1.4); pose picks the hand position
    hands = {'stand': [(.27, .82, .03), (-.27, .82, .03)],
             'cheer': [(.42, 2.05, .05), (-.42, 2.05, .05)],
             'wave': [(.36, 2.0, .1), (-.27, .84, .05)]}[pose]
    for sx, hand in zip((1, -1), hands):
        sh = Vector((sx * .24, 1.4, 0)); hand = Vector(hand)
        el = sh.lerp(hand, .5) + Vector((sx * .06, 0, -.04))
        wt = lambda p: min(1., (p - sh).length / .7)
        part(cyl, 0, wt, sh, el, .055, .05, SKIN, 0, 6)
        part(cyl, 1, wt, el, hand, .045, .04, SKIN, 1, 5)
        part(ball, 1, wt, hand, .045, SKIN, 1, 5, 3)
    return m


# ---------------------------------------------------------------- dome architecture
# Built for a 250 m dome, origin on its axis at floor level; moon.gd scales by R / 250.
R0 = 250.; H0 = 150.
WARM = [hexc(h) for h in ('ffc27a', 'ffb561', 'ffd9a0', 'ffe8c2')]
CONC = hexc('8e8f92'); CONC_D = hexc('5f6369'); FRAME = hexc('aeb4ba'); GUN = hexc('3b424b')

def shell(r, inset=0.):
    """Height of the glass at radius r, less an inset."""
    return H0 * sqrt(max(0., 1 - (r / R0) ** 2)) - inset

def bend(m, ref):
    """Wrap a straight module (x along the wall, z = radius) round the dome axis."""
    for p in m.V:
        a = p.x / ref; r = p.z; p.x, p.z = r * sin(a), r * cos(a)
    return m

def dim(c):
    f = R.uniform(.45, 1.); return tuple(v * f for v in c)

def tube(m, pts, r, col, u=2, n=6):
    for a, b in zip(pts, pts[1:]): cyl(m, a, b, r, r, col, u, n, 0, False)

def dome_rib():
    """Main arch from the footing to the oculus ring: a 3-chord truss 3.4 m wide and 5 m deep, lit along its soffit."""
    m = Mesh(); n = 30; P = []
    for i in range(n + 1):
        a = (pi / 2 - .12) * i / n; c = Vector((0, sin(a) * H0, cos(a) * R0))
        nrm = Vector((0, sin(a) / H0, cos(a) / R0)).normalized()
        P.append([c - nrm * .8 + Vector((x, 0, 0)) for x in (-1.7, 1.7)] + [c - nrm * 5.4])
    for k in range(3): tube(m, [q[k] for q in P], .42 if k < 2 else .55, FRAME, 2, 8)
    for i in range(n):
        A, B = P[i], P[i + 1]
        for k in (0, 1): cyl(m, A[k], B[2], .17, .17, FRAME, 2, 5, 0, False); cyl(m, A[2], B[k], .17, .17, FRAME, 2, 5, 0, False)
        cyl(m, A[0], A[1], .2, .2, FRAME, 2, 5, 0, False); cyl(m, A[0], B[1], .13, .13, FRAME, 2, 4, 0, False)
        for x in (-.62, .62): cyl(m, A[2] + Vector((x, 0, 0)), A[2].lerp(B[2], .72) + Vector((x, 0, 0)), .07, .07, hexc('ffe2b0'), 3, 4, 0, False)
    box(m, (0, 2.2, R0 - 3.5), (8, 5.5, 8), CONC_D); box(m, (0, 5.4, R0 - 3.5), (6, 1.2, 6), CONC)
    return m

def dome_net():
    """Hoops, geodesic diagonals and the oculus ring between the ribs."""
    m = Mesh(); N = 72
    at = lambda a, el, d=.6: Vector((sin(a) * cos(el) * (R0 - d), sin(el) * (H0 - d), cos(a) * cos(el) * (R0 - d)))
    els = [.2, .42, .64, .86, 1.08, 1.27]
    for j, el in enumerate(els):
        for i in range(N): cyl(m, at(tau * i / N, el), at(tau * (i + 1) / N, el), .34, .34, FRAME, 2, 5, 0, False)
    for j in range(len(els) - 1):
        k = 36 if j < 3 else 18
        for i in range(k):
            a0, am, a1 = (tau * (i + f) / k for f in (0, .5, 1))
            for q in (a0, a1): cyl(m, at(q, els[j]), at(am, els[j + 1]), .16, .16, FRAME, 2, 4, 0, False)
    y = shell(30.)
    for i in range(N):
        a, b = tau * i / N, tau * (i + 1) / N
        c = lambda q, r, h: Vector((sin(q) * r, h, cos(q) * r))
        for r, h in ((30., y - 1), (30., y - 5.5), (26.5, y - 3)): cyl(m, c(a, r, h), c(b, r, h), .5, .5, FRAME, 2, 6, 0, False)
        cyl(m, c(a, 26.5, y - 3), c(b, 30., y - 5.5 if i % 2 else y - 1), .16, .16, FRAME, 2, 4, 0, False)
        cyl(m, c(a, 28.4, y - 5.6), c(b, 28.4, y - 5.6), .28, .28, hexc('ffe2b0'), 3, 5, 0, False)
    return m

def hedge(m, x0, x1, y, z, n, w=.6, hang=.5):
    """Clipped planting seen from 60 m and beyond: small jittered blades, some trailing over the edge."""
    for k in range(n):
        c = Vector((R.uniform(x0, x1), y + R.uniform(-hang, .5), z + R.uniform(-w, w) * .5))
        d = Vector((R.uniform(-1, 1), R.uniform(-.2, 1.2), R.uniform(-1.4, .5)))
        leaf(m, c, d, R.uniform(.7, 1.3), R.uniform(.4, .7), jit(hexc(R.choice(('2c5220', '37632a', '4a6b2c', '5a7d33'))), .1), 0, .25)

def terrace(kind):
    """One 7.2 degree bay of the habitat cliff: ten 4 m storeys, each set back 5.5 m, with glazed rooms behind
    fins, planted parapets, balcony lights and a public level at the foot. Kind 1 has a lift shaft, kind 2 a garden cleft."""
    m = Mesh(); ref = 178.; W = ref * tau / 50
    for f in range(10):
        z = ref + f * 5.5; y = f * 4.; w = W * z / ref; k = z / ref
        X = lambda v: v / k                                         # keep window and fin sizes true after the bend
        cleft = kind == 2 and f > 0
        box(m, (0, y - .3, z + 4.2), (W, .6, 9.6), CONC)             # deck
        box(m, (0, y - .72, z - .35), (W, .24, .5), GUN)             # drip edge and its strip light
        box(m, (0, y - .62, z + .5), (W, .08, .7), hexc('ffb870'), 3)
        box(m, (0, y + .4, z - .4), (W, .9, .3), jit(CONC, .1)); box(m, (0, y + .4, z + 1.), (W, .9, .14), CONC_D)
        box(m, (0, y + .75, z + .3), (W, .1, 1.2), SOIL)
        hedge(m, -W / 2, W / 2, y + .8, z - .1, 64, .9, .9)
        n = 10 if f else 6; s = W / n
        for i in range(n):
            x = -W / 2 + s * (i + .5)
            if cleft and abs(x) < W * .2:
                if i % 2: hedge(m, x - s, x + s, y + 1.6, z + 2.4, 16, 1.6, 1.4)
                continue
            lit = R.random() < (.62 if f else .95); h = 3. if f else 3.3
            col = dim(R.choice(WARM) if R.random() < .9 else hexc('9fd0ff')) if lit else hexc('12181f')
            a, b = x - s / 2 + X(.12), x + s / 2 - X(.12); zz = z + 3.9
            ids = [m.v(q, col, 4, v) for q, v in (((a, y + .1, zz), .15), ((b, y + .1, zz), .15), ((b, y + h, zz), 1.), ((a, y + h, zz), 1.))]; m.f(*ids[::-1])
            if R.random() < .35: box(m, (x + X(R.uniform(-.4, .4)), y + .9, zz - .1), (X(R.uniform(.5, 1.2)), 1.5, .1), hexc('1b2026'))   # furniture and blinds
            box(m, (x - s / 2, y + 1.75, z + 3.4), (X(.24), 3.5, 1.3), jit(CONC_D, .12))
        box(m, (0, y + 3.35, z + 4.1), (W, .6, .7), jit(CONC_D, .08))
    if kind == 1:
        for x in (-1.9, 1.9): cyl(m, (x, 0, ref + 2), (x, 45, ref + 50), .35, .35, FRAME, 2, 6)
        for i in range(24):
            q = i / 24; c = Vector((0, 45 * q + 1.6, ref + 2 + 48 * q)); box(m, c, (3.4, .16, .16), hexc('8fd8ff'), 3)
    top = ref + 55.
    box(m, (0, 40.5, top + 2.), (W, 5., .6), CONC_D); hedge(m, -W / 2, W / 2, 41., top - 2., 60, 4., .3)
    return bend(m, ref)

def garden_disc(m, y, r0, r1, t, plants):
    """Ring gallery: tapered concrete tray, planted rim, soffit lights."""
    n = 48; c = lambda a, r, h: Vector((sin(a) * r, h, cos(a) * r))
    prof = [(r0, y - t), (r1 - 4, y - t), (r1, y - .5), (r1, y + 1.), (r1 - .5, y + 1.), (r1 - .5, y + .4), (r0, y + .4)]
    rows = [[m.v(c(tau * i / n, r, h), CONC if j > 1 else CONC_D, 2, 0) for i in range(n)] for j, (r, h) in enumerate(prof)]
    for A, B in zip(rows, rows[1:]):
        for i in range(n): m.f(A[i], A[(i + 1) % n], B[(i + 1) % n], B[i])
    for i in range(n):
        a, b = tau * i / n, tau * (i + 1) / n
        cyl(m, c(a, r1 - 3.2, y - t * .8), c(b, r1 - 3.2, y - t * .8), .14, .14, hexc('ffcf90'), 3, 4, 0, False)
        for k in range(plants):
            q = c(R.uniform(a, b), r1 - R.uniform(-.3, 3.), y + R.uniform(-1.4, 1.2)); d = Vector((q.x, 0, q.z)).normalized() + Vector((R.uniform(-1, 1), R.uniform(-.6, 1), R.uniform(-1, 1)))
            leaf(m, q, d, R.uniform(.8, 1.7), R.uniform(.5, .9), jit(hexc(R.choice(('2c5220', '37632a', '4a6b2c', '5a7d33'))), .1), 0, .25)

def spire():
    """The Arbor, Tranquility's atrium tower: four buttresses 60 m apart straddle the road (local z along it) and
    join a glazed trunk that opens into branches under the oculus. Ring gardens at 46, 74 and 98 m."""
    m = Mesh()
    for sx in (-1, 1):
        for sz in (-1, 1):
            foot = Vector((sx * 31, -1, sz * 25)); pts = []
            for i in range(13):
                q = i / 12; pts.append(Vector((foot.x * (1 - q ** 1.7) + sx * 6 * q ** 1.7, -1 + 49 * q, foot.z * (1 - q ** 1.7) + sz * 6 * q ** 1.7)))
            for i, (a, b) in enumerate(zip(pts, pts[1:])):
                cyl(m, a, b, 2.9 - i * .1, 2.8 - i * .1, CONC, 2, 10, 0, False)
                s = Vector((-sx, 0, 0)) * (3. - i * .1); cyl(m, a + s, b + s, .16, .16, hexc('ffcf90'), 3, 4, 0, False)
            box(m, (foot.x, .6, foot.z), (9, 2.4, 9), CONC_D)
    for y0, y1, r0, r1 in ((44, 50, 7, 9), (50, 112, 8.6, 6.4)): cyl(m, (0, y0, 0), (0, y1, 0), r0, r1, hexc('20262d'), 2, 24, 0, False)
    c = lambda a, r, h: Vector((sin(a) * r, h, cos(a) * r))
    for f in range(15):                                                        # storeys of the trunk
        y = 50 + f * 4.1; r = 9.1 - f * .15; cyl(m, (0, y, 0), (0, y + .5, 0), r + .5, r + .5, CONC, 2, 24)
        for i in range(24):
            a, b = tau * (i + .06) / 24, tau * (i + .94) / 24; lit = R.random() < .7
            col = dim(R.choice(WARM)) if lit else hexc('12181f')
            ids = [m.v(p, col, 4, v) for p, v in ((c(a, r, y + .5), .15), (c(b, r, y + .5), .15), (c(b, r - .1, y + 3.8), 1.), (c(a, r - .1, y + 3.8), 1.))]; m.f(*ids)
    for i in range(12):                                                        # mullions run up and branch to the oculus
        a = tau * i / 12
        pts = [c(a, 9.7, 49), c(a, 7.6, 112)] + [c(a, 7.6 + 20.6 * q ** 2.2, 112 + 31 * q) for q in (.25, .5, .75, 1.)]
        tube(m, pts, .5, FRAME, 2, 7)
        for s in (-1, 1): tube(m, [pts[3], c(a + s * .13, 19, 138), c(a + s * .2, 28.2, 143)], .26, FRAME, 2, 5)
    garden_disc(m, 46., 8., 33., 3.4, 22); garden_disc(m, 74., 8., 20., 2.4, 12); garden_disc(m, 98., 7., 15.5, 2., 9)
    for i in range(120):                                                       # ramp winding up the trunk
        a0, a1 = i * .105, (i + 1) * .105; y0, y1 = 47 + i * .43, 47 + (i + 1) * .43
        P = [c(a0, 11., y0), c(a0, 13.6, y0), c(a1, 13.6, y1), c(a1, 11., y1)]
        quad(m, *P, CONC, 2); quad(m, *[p - Vector((0, .6, 0)) for p in P[::-1]], CONC_D, 2); quad(m, P[1], P[1] - Vector((0, .6, 0)), P[2] - Vector((0, .6, 0)), P[2], hexc('ffcf90'), 3)
        for k in range(3): leaf(m, P[1].lerp(P[2], R.random()), Vector((P[1].x, R.uniform(-3, 9), P[1].z)), 1.2, .6, jit(hexc('2c5220'), .1), 0, .25)
    return m

def grow_tower(kind):
    """Hydroponic tower, 46 m: a braced mast carrying twelve ring trays, LED rings under each and crops spilling over."""
    m = Mesh(); led = hexc(('ff8ad8', 'fff0dc', 'f4e6ff')[kind]); crop = (('4a8f2a', '6fa03a'), ('3d7d24', '8a2f4a'), ('5a9a32', '2f6b1f'))[kind]
    c = lambda a, r, h: Vector((sin(a) * r, h, cos(a) * r))
    cyl(m, (0, -.5, 0), (0, 1.6, 0), 3.6, 3., CONC_D, 2, 16)
    for i in range(4): tube(m, [c(tau * i / 4 + .4, 1.1, 1), c(tau * i / 4 + .4, 1.1, 46)], .16, FRAME, 2, 6)
    cyl(m, (0, 1, 0), (0, 47.5, 0), .55, .55, hexc('2c5a78'), 2, 8)
    for f in range(12):
        y = 3.4 + f * 3.6; r = 3.9 - .7 * (f % 2); N = 14
        for i in range(N):
            a, b = tau * i / N, tau * (i + 1) / N
            quad(m, c(a, r - 1.3, y), c(b, r - 1.3, y), c(b, r, y), c(a, r, y), SOIL, 2); quad(m, c(a, r, y - .5), c(b, r, y - .5), c(b, r, y + .1), c(a, r, y + .1), hexc('c9cdd0'), 2)
            quad(m, c(a, r - 1.3, y - .5), c(a, r, y - .5), c(b, r, y - .5), c(b, r - 1.3, y - .5), GUN, 2)
            e = b - (b - a) * .3; quad(m, c(a, r - .85, y - .56), c(a, r - .6, y - .56), c(e, r - .6, y - .56), c(e, r - .85, y - .56), led, 3)
            for k in range(12):
                q = c(R.uniform(a, b), r - R.uniform(-.1, .9), y + .1); d = Vector((q.x, 0, q.z)).normalized() * R.uniform(-.2, 1.2) + Vector((R.uniform(-.7, .7), R.uniform(-.3, 1.1), R.uniform(-.7, .7)))
                leaf(m, q, d, R.uniform(.55, 1.1), R.uniform(.25, .42), jit(hexc(R.choice(crop)), .12), 0, .25, .25)
            if kind == 1 and R.random() < .6:
                ball(m, c(R.uniform(a, b), r + .12, y - R.uniform(-.1, .5)), .13, jit(hexc('c81810'), .08), 1, 5, 3)
        if f % 3 == 0:
            for i in range(4): cyl(m, c(tau * i / 4 + .4, 1.1, y), c(tau * i / 4 + .4, r, y - .3), .09, .09, FRAME, 2, 4, 0, False)
    return m

def helix_tray():
    """4.6 m length of the helix farm, local x along the spiral, y towards its axis."""
    m = Mesh(); L = 4.6
    box(m, (0, -.45, 0), (L, .35, 3.4), GUN); box(m, (0, .1, 0), (L, .1, 2.7), SOIL)
    for z in (-1.6, 1.6): box(m, (0, .05, z), (L, .75, .18), hexc('c9cdd0')); box(m, (0, .5, z * .84), (L, .07, .16), hexc('ff3fc4'), 3)
    cyl(m, (-L / 2, -1.5, 0), (L / 2, -1.5, 0), .38, .38, FRAME, 2, 8, 0, False)
    for z in (-1.4, 1.4): cyl(m, (-L / 2, -1.5, 0), (0, -.5, z), .11, .11, FRAME, 2, 4, 0, False); cyl(m, (0, -.5, z), (L / 2, -1.5, 0), .11, .11, FRAME, 2, 4, 0, False)
    for k in range(80):
        p = Vector((R.uniform(-L / 2, L / 2), .15, R.uniform(-1.4, 1.4)))
        leaf(m, p, Vector((R.uniform(-1, 1), R.uniform(.3, 1.3), R.uniform(-1, 1))), R.uniform(.5, .95), R.uniform(.24, .4), jit(hexc(R.choice(('4a8f2a', '37632a', '6fa03a'))), .1), 0, .25, .25)
    return m

def gantry():
    """Harvest crane, 72 m span at 24 m: twin box girders on legs outside the first tower row, trolley with a jointed arm."""
    m = Mesh(); y = 24.
    for z in (-1.8, 1.8):
        box(m, (0, y, z), (72, 1.5, .8), hexc('c98a1e')); box(m, (0, y - .82, z), (70, .08, .3), hexc('fff0dc'), 3)
        for i in range(18): box(m, (-34 + i * 4, y, z * 1.24), (1.6, 1.5, .04), hexc('1c1e21'), 2, 0, 0)
    for x in (-35, 35):
        for z in (-4, 4): cyl(m, (x, .6, z), (x, y, z * .45), .55, .4, hexc('c98a1e'), 2, 8)
        box(m, (x, .7, 0), (1.6, 1.4, 11), GUN)
    box(m, (15, y - 1.4, 0), (5, 1.8, 4.6), hexc('d5d8da')); cyl(m, (15, y - 2, 0), (15, y - 3.6, 0), 1.2, .9, GUN, 2, 12)
    a, b, c = Vector((15, y - 3.6, 0)), Vector((19.5, y - 6.5, 1)), Vector((23, y - 3.6, 2))
    for p, q in ((a, b), (b, c)): cyl(m, p, q, .5, .34, hexc('d5d8da'), 2, 8); ball(m, q, .6, GUN, 2, 8, 5)
    for k in range(4): cyl(m, c, c + Vector((1.1, cos(tau * k / 4) * .7, sin(tau * k / 4) * .7)), .1, .05, GUN, 2, 4)
    return m

def guideway():
    """Tram beam round the terraces, radius 164 m, deck at y = 0."""
    m = Mesh(); N = 120; c = lambda i, r, h: Vector((sin(tau * i / N) * r, h, cos(tau * i / N) * r))
    prof = [(162.4, 0), (165.6, 0), (165.6, -.5), (164.7, -2.1), (163.3, -2.1), (162.4, -.5)]
    rows = [[m.v(c(i, r, h), CONC if j < 2 else CONC_D, 2, 0) for i in range(N)] for j, (r, h) in enumerate(prof)]
    for j in range(6):
        for i in range(N): m.f(rows[j][i], rows[j][(i + 1) % N], rows[(j + 1) % 6][(i + 1) % N], rows[(j + 1) % 6][i])
    for i in range(N): cyl(m, c(i, 162.35, -.3), c(i + 1, 162.35, -.3), .07, .07, hexc('8fd8ff'), 3, 4, 0, False)
    return m

def tram():
    """Two-car tram, 24 m along z, floor at y = 0."""
    m = Mesh()
    for z in (-6.2, 6.2):
        box(m, (0, .7, z), (2.7, 1.2, 11.6), hexc('d9dcde')); box(m, (0, 2.9, z), (2.5, .5, 11.2), hexc('b9bec2')); box(m, (0, 1.05, z), (2.76, .16, 11.6), hexc('b3402e'))
        for i in range(5):
            for x in (-1.32, 1.32): box(m, (x, 2., z - 4.5 + i * 2.25), (.06, 1.3, 1.9), hexc('ffd9a0'), 4)
            for x in (-1.3, 1.3): box(m, (x, 2., z - 5.6 + i * 2.25), (.1, 1.4, .3), GUN)
    for s in (-1, 1): box(m, (0, 1.9, s * 12.05), (2.2, 1.5, .1), hexc('1a222b')); box(m, (0, .6, s * 12.06), (2., .12, .1), hexc('fff4e0') if s > 0 else hexc('ff3020'), 3)
    return m

def lamp():
    """9 m street lamp, arm along +x."""
    m = Mesh(); cyl(m, (0, 0, 0), (0, .8, 0), .22, .2, GUN, 2, 8); cyl(m, (0, .8, 0), (0, 8, 0), .11, .07, GUN, 2, 7)
    tube(m, [(0, 8, 0), (.35, 8.7, 0), (1.2, 9., 0), (2.4, 9., 0)], .06, GUN, 2, 6); box(m, (2.1, 8.94, 0), (1.3, .1, .34), GUN); box(m, (2.1, 8.88, 0), (1.15, .03, .26), hexc('ffd9a0'), 3)
    return m

def planter():
    """8 m of verge edging, local x away from the road: precast kerb with a recessed light, drip line behind it."""
    m = Mesh()
    for z in (-3, -1, 1, 3): box(m, (0, .28, z), (.5, .56, 1.97), jit(CONC, .07)); box(m, (-.02, .6, z), (.62, .09, 1.98), jit(FRAME, .05))
    box(m, (-.27, .42, 0), (.04, .07, 7.9), hexc('ffcf90'), 3); cyl(m, (.6, .34, -4), (.6, .34, 4), .03, .03, GUN, 2, 4, 0, False)
    return m

def grandstand():
    """24 m stand segment, local x away from the road: five 1.6 m tiers rising .6 m, seats, glass front rail,
    back wall and a canopy on four columns. Tier r is centred at x = r*1.6 with its top at y = .3 + r*.6."""
    m = Mesh(); L = 24.
    for r in range(5):
        top = .3 + r * .6
        box(m, (r * 1.6, (top - .3) / 2 - .15, 0), (1.6, top + .3, L), hexc('8f8d89'))
        box(m, (r * 1.6 + .45, top + .22, 0), (.5, .44, L - .4), hexc(('27405f', '27405f', '6d7277', '27405f', '27405f')[r]))
    box(m, (-.85, .55, 0), (.06, 1.1, L), hexc('cfe6f0'))                                     # front glass rail
    box(m, (-.85, 1.1, 0), (.1, .06, L), STEEL)
    box(m, (7.4, 2.5, 0), (.4, 5.6, L), hexc('7c7b79'))                                       # back wall
    for z in (-11, -3.7, 3.7, 11): cyl(m, (7.3, 0, z), (7.3, 8.2, z), .18, .15, STEEL, 2, 8)
    # Canopy: steel ribs under tinted panels, downlights between them and a team-colour fascia.
    box(m, (3.4, 8.42, 0), (9.6, .1, L), hexc('5d6a76'))
    for i in range(9):
        z = -L / 2 + 1.5 + i * 2.625
        box(m, (3.4, 8.2, z), (9.6, .34, .16), hexc('aab2b9'))
        if i % 2: box(m, (2.2, 8.3, z + 1.3), (3.2, .06, .22), hexc('fff0dc'), 3)
    for x in (.6, 3.6, 6.4): box(m, (x, 8.3, 0), (.14, .16, L), hexc('8d979f'))
    for i in range(8): box(m, (-1.45, 8.32, -10.5 + i * 3.), (.12, .55, 2.9), hexc('1d3f78') if i % 2 else hexc('dfe5ea'))
    box(m, (-1.4, 8.0, 0), (.15, .08, L), hexc('7fd8ff'), 3)
    for z in (-8, 0, 8):                                                                      # aisles and hoardings
        for r in range(5): box(m, (r * 1.6, .3 + r * .6 + .03, z), (1.62, .06, 1.1), hexc('77736b'))
    for i in range(6): box(m, (-.93, .5, -10 + i * 4.), (.05, .75, 3.8), hexc(('8c2f28', '16202e', '274a7a')[i % 3]))
    return m

def gallery_bridge():
    """56 m spectator bridge over the road, deck top at y = 17.6 (people stand on it), local x across the road:
    a box-girder deck with a Warren truss under it, glass rails, lit fascia strips and two tapered pylons."""
    m = Mesh(); L = 56.; y = 17.6
    box(m, (0, y - .3, 0), (L, .6, 7.), hexc('8d9196'))
    for z in (-3.1, 3.1):
        box(m, (0, y - 1.9, z), (L, .35, .35), STEEL)                                          # bottom chord
        n = 14
        for i in range(n):
            x0 = -L / 2 + L * i / n; x1 = x0 + L / n
            cyl(m, (x0, y - 1.9, z), ((x0 + x1) / 2, y - .6, z), .12, .12, STEEL, 2, 4)
            cyl(m, ((x0 + x1) / 2, y - .6, z), (x1, y - 1.9, z), .12, .12, STEEL, 2, 4)
        box(m, (0, y + .55, z * 1.08), (L, 1.1, .06), hexc('cfe6f0'), 4)                        # glass rail
        box(m, (0, y + 1.12, z * 1.08), (L, .08, .14), STEEL)
        box(m, (0, y - .5, z * 1.13), (L, .14, .1), hexc('7fd8ff'), 3)                          # fascia strip
    for x in (-26., 26.):
        cyl(m, (x, -.5, 0), (x, y - .6, 0), 1.6, 1.0, hexc('85878a'), 2, 10)
        box(m, (x, y - .9, 0), (3.4, .8, 7.4), hexc('85878a'))
    return m

# ---------------------------------------------------------------- build
objs = {
    'TomatoRow': tomato_row, 'PepperRow': pepper_row, 'GreensBed': greens_bed, 'Planter': planter, 'Lamp': lamp,
    'GrowTower_A': lambda: grow_tower(0), 'GrowTower_B': lambda: grow_tower(1), 'GrowTower_C': lambda: grow_tower(2),
    'HelixTray': helix_tray, 'Gantry': gantry, 'Grandstand': grandstand, 'GalleryBridge': gallery_bridge,
    'DomeRib': dome_rib, 'DomeNet': dome_net, 'Spire': spire, 'Guideway': guideway, 'Tram': tram,
    'Habitat_A': lambda: terrace(0), 'Habitat_B': lambda: terrace(1), 'Habitat_C': lambda: terrace(2),
}
for name, fn in objs.items(): emit(name, fn(), CROP)
for pose in ('stand', 'cheer', 'wave'): emit('Person_' + pose.capitalize(), person(pose), PERSON, 1.45)

os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format='GLB', export_yup=True, export_apply=True,
                          export_vertex_color='ACTIVE', export_cameras=False, export_lights=False, export_animations=False)
for k, v in STATS.items(): print(f'TRIS {k:16s} {v}')
print('TRIS total', sum(STATS.values()))
print('GLB', os.path.abspath(OUT), os.path.getsize(os.path.abspath(OUT)) // 1024, 'KiB')

if os.environ.get('RENDER'):
    out = os.environ['RENDER']; os.makedirs(out, exist_ok=True)
    sc = bpy.context.scene
    try: sc.render.engine = 'BLENDER_EEVEE_NEXT'
    except TypeError: sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x = sc.render.resolution_y = 640
    sc.world = bpy.data.worlds.new('w'); sc.world.use_nodes = True
    sc.world.node_tree.nodes['Background'].inputs[0].default_value = (.6, .65, .75, 1)
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sc.collection.objects.link(sun)
    sun.rotation_euler = (.9, .2, .8); sun.data.energy = 4
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam
    obs = [o for o in sc.objects if o.type == 'MESH']
    for o in obs: o.hide_render = True
    for o in obs:
        o.hide_render = False
        bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
        c = sum(bb, Vector()) / 8; r = max((p - c).length for p in bb)
        cam.location = c + Vector((1.2, -1.6, .9)).normalized() * r * 2.4
        cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out, o.name + '.png'); bpy.ops.render.render(write_still=True)
        o.hide_render = True
