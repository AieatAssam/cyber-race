"""STRATA 2062 moon colony and farm life -> moon/moon_farm.glb (metres, Y-up, road along -Z).

Run from the project root:  blender -b --factory-startup --python tools/moon_farm.py
Env: OUT=path redirects the GLB, RENDER=dir writes one Eevee still per object for review.

No textures: every object is vertex coloured (sRGB) and carries a flag channel in UV for the Godot shaders.
  Crops, racks, buildings, stands (moon_crop.gdshader):
    U = 0 foliage (translucent, sways), 1 fruit/flower (glossy), 2 structure (matte), 3 emissive (COLOR x energy),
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
    P = [Vector(c) + rot @ Vector((sx * w, sy * h, sz * d)) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    ids = [m.v(p, col, u, sway_of(p, top)) for p in P]
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        m.f(*[ids[i] for i in f])

def frame(d):
    d = Vector(d).normalized(); a = Vector((0, 0, 1)) if abs(d.y) > .9 else Vector((0, 1, 0))
    x = d.cross(a).normalized(); return x, d.cross(x).normalized()

def cyl(m, a, b, r0, r1, col, u=2, n=6, top=0., cap=True):
    a = Vector(a); b = Vector(b); x, y = frame(b - a)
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

def emit(name, m, mat):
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
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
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
                ball(m, q, R.uniform(.065, .085), jit(hue, .05), 1, 6, 3, top)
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

def strawberry_bed():
    m = Mesh(); top = .7; bed(m)
    for x in (-.35, .35):
        for i in range(8):
            c = Vector((x, .47, -2.62 + i * .75 + R.uniform(-.05, .05)))
            for k in range(5):
                ang = tau * k / 5 + R.uniform(-.3, .3); d = Vector((cos(ang), .7, sin(ang)))
                tip = c + d.normalized() * .18
                for t in (-.6, 0, .6):
                    dd = Vector((cos(ang + t), .25, sin(ang + t))); leaf(m, tip, dd, .14, .11, jit(hexc('2f7a22'), .07), top, .1)
            for k in range(R.randint(2, 4)):                    # berries hang over the bed edge
                ang = R.uniform(-.8, .8) + (0 if x > 0 else pi)
                p = c + Vector((cos(ang) * .3, -.04 - R.uniform(0, .1), sin(ang) * .3))
                ball(m, p, .04, jit(hexc('d01024') if R.random() > .2 else hexc('f4f0d0'), .04), 1, 5, 3, top, 1.3)
            if R.random() < .4: petals(m, c + Vector((R.uniform(-.1, .1), .12, R.uniform(-.1, .1))), .025, hexc('fbfbf4'), 5, top)
    return m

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

def citrus(fruit_hex, name):
    m = Mesh(); top = 2.6
    cyl(m, (0, 0, 0), (0, .55, 0), .38, .45, hexc('b8805a'), 2, 10)    # terracotta tub
    box(m, (0, .53, 0), (.6, .02, .6), SOIL)
    cyl(m, (0, .55, 0), (0, 1.3, 0), .05, .04, hexc('5c4632'), 2, 6)
    clumps = []
    for k in range(9):
        ang = tau * k / 9 + R.uniform(-.3, .3); r = R.uniform(.35, .7)
        clumps.append(Vector((cos(ang) * r, R.uniform(1.4, 2.3), sin(ang) * r)))
    clumps.append(Vector((0, 2.45, 0)))
    for c in clumps:
        cyl(m, (0, 1.3, 0), c, .03, .015, hexc('5c4632'), 2, 4, 0, False)
        for k in range(22):
            d = Vector((R.uniform(-1, 1), R.uniform(-.4, 1), R.uniform(-1, 1)))
            leaf(m, c + d.normalized() * R.uniform(.05, .25), d, .26, .13, jit(hexc('25561a'), .08), top, .2)
    for k in range(26):
        c = R.choice(clumps); d = Vector((R.uniform(-1, 1), R.uniform(-.8, .3), R.uniform(-1, 1))).normalized()
        ball(m, c + d * .3, .1, jit(hexc(fruit_hex), .05), 1, 6, 4, top)
    return m

FLOWERS = ('ff4fa3', 'ffffff', 'b05cff', 'ffd400', 'ff6b35', 'e8204e', 'ffa6c9')

def flower_bed():
    """4 m kerb border: low foliage and about 50 blooms on stems."""
    m = Mesh(); top = .6
    box(m, (0, .08, 0), (1.4, .16, 4.), hexc('3a2a1e'))
    for i in range(26):
        c = Vector((R.uniform(-.6, .6), .16, R.uniform(-1.9, 1.9)))
        for k in range(4):
            ang = R.uniform(0, tau); leaf(m, c, Vector((cos(ang), .5, sin(ang))), .24, .1, g(), top, .2)
    for i in range(70):
        c = Vector((R.uniform(-.62, .62), .16, R.uniform(-1.95, 1.95))); h = R.uniform(.3, .7)
        tip = c + Vector((R.uniform(-.05, .05), h, R.uniform(-.05, .05)))
        cyl(m, c, tip, .006, .005, hexc('3f7a25'), 0, 3, top, False)
        petals(m, tip, R.uniform(.1, .15), jit(hexc(R.choice(FLOWERS)), .05), R.choice((5, 6)), top)
    return m

def hydro_rack():
    """4.4 m vertical farm rack, 6 m tall: four shelves of NFT channels with lettuce, LED bars under each shelf."""
    m = Mesh()
    for x in (-.6, .6):
        for z in (-2.2, 0, 2.2): box(m, (x, 3, z), (.08, 6, .08), STEEL)
    for i in range(4):
        y = .6 + i * 1.45
        box(m, (0, y, 0), (1.3, .06, 4.5), hexc('f2f2f0'))
        box(m, (0, y + 1.1, 0), (1.1, .04, 4.3), hexc('2a2d33'))
        box(m, (0, y + 1.07, 0), (.9, .02, 4.2), hexc('ff4fd8') if i % 2 == 0 else hexc('fff3e6'), 3)   # LED bar
        for x in (-.4, 0, .4):
            box(m, (x, y + .08, 0), (.14, .08, 4.4), hexc('e6e6e6'))
            for k in range(8):
                c = Vector((x, y + .12, -1.9 + k * .54))
                base = hexc(R.choice(('7cc040', '5aa032', '8a2f4a', '9ccf55')))
                for a in range(6):
                    ang = tau * a / 6 + R.uniform(-.3, .3)
                    leaf(m, c, Vector((cos(ang), .7, sin(ang))), .13, .1, jit(base, .06), 0, .4)
    cyl(m, (.66, .3, -2.3), (.66, 5.8, -2.3), .04, .04, hexc('3a9ad9'), 2, 6)            # supply riser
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
        part(box, 4, 0., (x, .04, .04), (.11, .08, .26), SKIN, 4)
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

# ---------------------------------------------------------------- colony architecture
WARM = [hexc(h) for h in ('ffd9a0', 'ffe8c2', 'fff4e0', 'bfe6ff')]

def hab_tower(floors, w, d, setback, accent='7fd8ff'):
    """Hab tower: floor slabs that run out into balconies, window bands of lit and dark panes, glass rails,
    setback roof gardens and a lit crown."""
    m = Mesh(); fh = 3.4; W, D = w, d
    for f in range(floors):
        if setback and f and f % setback == 0: W *= .8; D *= .8
        y = f * fh
        box(m, (0, y + .2, 0), (W + 2.4, .4, D + 2.4), hexc('e9e7e2'))                    # slab + balcony
        for (ax, length, off) in (('x', W, D / 2), ('x', W, -D / 2), ('z', D, W / 2), ('z', D, -W / 2)):
            n = max(2, int(length / 2.2)); seg = length / n
            for i in range(n):
                c = -length / 2 + seg * (i + .5); lit = R.random() < .7
                col = (R.choice(WARM) if R.random() < .8 else hexc(R.choice(('bfe6ff', 'e8f4ff')))) if lit else hexc(R.choice(('283240', '1d2633', '3a4656')))
                # Panes sit .45 m back behind mullion fins and a head band, so each window reads recessed.
                inset = off - (.45 if off > 0 else -.45)
                e = -length / 2 + seg * i
                if ax == 'x':
                    box(m, (c, y + 1.9, inset), (seg - .25, 2.6, .12), col, 4 if lit else 2)
                    box(m, (e, y + 1.9, off - (.22 if off > 0 else -.22)), (.22, 3.0, .5), hexc('eeede9'))
                else:
                    box(m, (inset, y + 1.9, c), (.12, 2.6, seg - .25), col, 4 if lit else 2)
                    box(m, (off - (.22 if off > 0 else -.22), y + 1.9, e), (.5, 3.0, .22), hexc('eeede9'))
            if ax == 'x': box(m, (0, y + 3.25, off - (.22 if off > 0 else -.22)), (length, .3, .5), hexc('e3e2de'))
            else: box(m, (off - (.22 if off > 0 else -.22), y + 3.25, 0), (.5, .3, length), hexc('e3e2de'))
            # balcony rail (thin glass-white band) and a planter on every third floor
            if ax == 'x':
                box(m, (0, y + 1.0, off + (1.15 if off > 0 else -1.15)), (W + 2.3, .08, .06), hexc('dfe9ef'))
                if f % 3 == 1: box(m, (0, y + .6, off + (.95 if off > 0 else -.95)), (W * .8, .4, .35), jit(hexc('3d7d24')), 0)
            else:
                box(m, (off + (1.15 if off > 0 else -1.15), y + 1.0, 0), (.06, .08, D + 2.3), hexc('dfe9ef'))
        box(m, (0, y + 1.9, 0), (W - .4, 3.0, D - .4), hexc('cfd2d6'))                    # core behind the glass
        if setback and (f + 1) % setback == 0 and f + 1 < floors:
            for k in range(6):
                box(m, (R.uniform(-W / 2, W / 2), y + fh + .9, R.uniform(-D / 2, D / 2)), (1.6, 1.2, 1.6), jit(R.choice(LEAF)), 0)
    y = floors * fh
    box(m, (0, y + .3, 0), (W + 1, .6, D + 1), hexc('e9e7e2'))
    box(m, (0, y + .7, 0), (W * .9, .25, D * .9), jit(hexc('4a8f2a')), 0)                # roof garden
    for k in range(5):
        ball(m, (R.uniform(-W / 3, W / 3), y + 1.6, R.uniform(-D / 3, D / 3)), R.uniform(.9, 1.4), jit(R.choice(LEAF)), 0, 7, 4)
    ac = hexc(accent)
    for zz in (D / 2 + .5, -D / 2 - .5): box(m, (0, y + .65, zz), (W + 1, .35, .15), ac, 3)          # crown strip
    for xx in (W / 2 + .5, -W / 2 - .5): box(m, (xx, y + .65, 0), (.15, .35, D + 1), ac, 3)
    # Vertical sign fin on the front and accent bands on every fourth slab
    box(m, (w / 2 + 1.4, min(y, 30) / 2 + 3, d / 2 - 1), (.4, min(y, 30) * .6, 1.6), ac, 3)
    for f in range(0, floors, 4): box(m, (0, f * 3.4 + .42, d / 2 + 1.22), (w * .6, .12, .05), ac, 3)
    # Corner fins running the full height, rooftop plant room, antennas with beacons and a lit name board.
    H = floors * fh
    # Bevelled corners: a chamfer panel set at 45 degrees on each corner, full height.
    for sx in (-1, 1):
        for sz in (-1, 1):
            box(m, (sx * (w / 2 + .5), H / 2, sz * (d / 2 + .5)), (2.6, H, .5), hexc('f2f1ee'), 2, 0., sx * sz * pi / 4)
    # Rooftop dome: a glazed garden dome on a lit ring.
    rd = min(W, D) * .32
    cyl(m, (W * .15, y + .5, D * .15), (W * .15, y + 1.1, D * .15), rd + .3, rd + .3, hexc('e9e7e2'), 2, 16)
    cyl(m, (W * .15, y + 1.1, D * .15), (W * .15, y + 1.3, D * .15), rd + .35, rd + .35, ac, 3, 16)
    ball(m, (W * .15, y + 1.2, D * .15), rd, hexc('bfe6ff'), 4, 16, 8, 0., .75)
    box(m, (-W * .2, y + 2.2, -D * .2), (W * .35, 2.6, D * .3), hexc('d8d9db'))
    for k in range(3):
        ax_, az_ = R.uniform(-W / 3, W / 3), R.uniform(-D / 3, D / 3); hh = R.uniform(4, 9)
        cyl(m, (ax_, y + .6, az_), (ax_, y + hh, az_), .09, .05, STEEL, 2, 5)
        ball(m, (ax_, y + hh, az_), .3, hexc('ff5040'), 3, 6, 3)
    box(m, (0, y + 3.0, d * .5 * .9 + .6), (W * .7, 1.6, .2), ac, 3)
    return m

def grandstand():
    """24 m stand segment, local x away from the road: five 1.6 m tiers rising .6 m, seats, glass front rail,
    back wall and a canopy on four columns. Tier r is centred at x = r*1.6 with its top at y = .3 + r*.6."""
    m = Mesh(); L = 24.
    for r in range(5):
        top = .3 + r * .6
        box(m, (r * 1.6, (top - .3) / 2 - .15, 0), (1.6, top + .3, L), hexc('d9d6cf'))
        box(m, (r * 1.6 + .45, top + .22, 0), (.5, .44, L - .4), hexc(('2f6fd0', '2f6fd0', 'e8e6e0', '2f6fd0', '2f6fd0')[r]))
    box(m, (-.85, .55, 0), (.06, 1.1, L), hexc('cfe6f0'))                                     # front glass rail
    box(m, (-.85, 1.1, 0), (.1, .06, L), STEEL)
    box(m, (7.4, 2.5, 0), (.4, 5.6, L), hexc('cfcbc3'))                                       # back wall
    for z in (-11, -3.7, 3.7, 11): cyl(m, (7.3, 0, z), (7.3, 8.2, z), .18, .15, STEEL, 2, 8)
    box(m, (3.4, 8.3, 0), (9.6, .25, L), hexc('eef0f2'))                                      # canopy
    box(m, (-1.4, 8.18, 0), (.15, .12, L), hexc('7fd8ff'), 3)
    return m

def gallery_bridge():
    """56 m spectator bridge over the road, deck top at y = 17.6 (people stand on it), local x across the road:
    a box-girder deck with a Warren truss under it, glass rails, lit fascia strips and two tapered pylons."""
    m = Mesh(); L = 56.; y = 17.6
    box(m, (0, y - .3, 0), (L, .6, 7.), hexc('eceae6'))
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
        cyl(m, (x, -.5, 0), (x, y - .6, 0), 1.6, 1.0, hexc('dedbd4'), 2, 10)
        box(m, (x, y - .9, 0), (3.4, .8, 7.4), hexc('dedbd4'))
    return m

# ---------------------------------------------------------------- build
objs = {
    'TomatoRow': tomato_row, 'PepperRow': pepper_row, 'StrawberryBed': strawberry_bed, 'GreensBed': greens_bed,
    'Citrus_Orange': lambda: citrus('f28a12', 'o'), 'Citrus_Lemon': lambda: citrus('f2d81c', 'l'),
    'FlowerBed': flower_bed, 'HydroRack': hydro_rack, 'Grandstand': grandstand, 'GalleryBridge': gallery_bridge,
    'HabTower_A': lambda: hab_tower(14, 16, 12, 5, '46e3ff'), 'HabTower_B': lambda: hab_tower(8, 22, 14, 3, 'ff4fa3'),
    'HabTower_C': lambda: hab_tower(5, 26, 16, 0, 'ffb21f'),
}
for name, fn in objs.items(): emit(name, fn(), CROP)
for pose in ('stand', 'cheer', 'wave'): emit('Person_' + pose.capitalize(), person(pose), PERSON)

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
