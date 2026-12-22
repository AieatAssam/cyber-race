"""STRATA 2062 orbital hardware -> orbit/orbit_ship.glb: lane beacons, relay gates, the great collars and the terminal's wheels,
the space telescope, the mass driver's coils, and at the launch site the assembly hall, the road's lamps and its barrier.

Run from the project root:  blender -b --factory-startup --python tools/orbit_ship.py
Metres, Y-up, road along -Z. Ring parts are built round the Z axis with their middle at the top (+Y).
Vertex colour (sRGB), UV.x = finish, UV.y = a random number per part, UV2 = metres over the surface; orbit_ship.gdshader draws them:
  0 concrete, 1 ribbed siding, 2 painted shield panels, 3 light, 4 lit window, 5 foil blanket, 6 bare metal, 7 solar cells, 8 rubber and carbon, 9 lens.
Env OUT redirects the GLB, RENDER=dir writes stills, ONLY=name,name limits both.
"""
import bpy, os, random
from math import *
from mathutils import Vector, Matrix

bpy.ops.wm.read_factory_settings(use_empty=True)
OUT = os.environ.get('OUT', 'orbit/orbit_ship.glb')
R = random.Random(2062)
hexc = lambda h: tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
WHITE = hexc('d2d3cf'); GREY = hexc('8d9499'); DARK = hexc('2b2f35'); STEEL = hexc('9aa0a5'); GOLD = hexc('c98d35'); SILVER = hexc('b9bcc0'); BLACK = hexc('15171b')
CYAN = hexc('50eaff'); AMBER = hexc('ff803f'); LAMP = hexc('ffe6c4'); ICE = hexc('eaffff'); RED = hexc('b03a28'); YEL = hexc('d09a28'); BLUE = hexc('27457e'); TI = hexc('77706a')
CONC, SIDE = 0, 1
PAINT, GLOW, PANE, FOIL, METAL, CELL, RUBBER, LENS = 2, 3, 4, 5, 6, 7, 8, 9
I3 = Matrix.Identity(3)

class Ship:
    def __init__(s): s.V = []; s.C = []; s.U = []; s.T = []; s.F = []; s.k = 0.; s.wrap = {}
    def v(s, p, c, f, t=(0, 0)): s.V.append(Vector(p)); s.C.append(c); s.U.append((f, s.k)); s.T.append(t); return len(s.V) - 1
    def f(s, *ids, wrap=0.): s.F.append(ids); s.wrap[len(s.F) - 1] = wrap
    def part(s): s.k = R.random()
    def paste(s, o, M):
        """Copy another mesh in, moved by a 4x4 matrix."""
        n = len(s.V); nf = len(s.F); s.V += [M @ v for v in o.V]; s.C += o.C; s.U += o.U; s.T += o.T
        s.F += [tuple(i + n for i in f) for f in o.F]; s.wrap.update({k + nf: w for k, w in o.wrap.items()})

def box(m, c, size, col, f=PAINT, rot=I3, bev=None):
    m.part(); w, h, d = (x / 2 for x in size); b = min(w, h, d); b = min(b * .5, bev if bev is not None else .05); c = Vector(c); ids = {}
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                for k in range(3):
                    p = Vector((sx * (w - b * (k != 0)), sy * (h - b * (k != 1)), sz * (d - b * (k != 2))))
                    ids[sx, sy, sz, k] = m.v(c + rot @ p, col, f, ((p.z, p.y), (p.x, p.z), (p.x, p.y))[k])
    def q(*k):
        a, b_, d_ = (m.V[ids[i]] for i in k[:3])
        if (b_ - a).cross(d_ - a).dot(sum((m.V[ids[i]] for i in k), Vector()) / len(k) - c) < 0: k = k[::-1]
        m.f(*[ids[i] for i in k])
    for s in (-1, 1):
        q(*[(s, y, z, 0) for y, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]); q(*[(x, s, z, 1) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]); q(*[(x, y, s, 2) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        for r in (-1, 1):
            q((s, r, -1, 0), (s, r, 1, 0), (s, r, 1, 1), (s, r, -1, 1)); q((s, -1, r, 0), (s, 1, r, 0), (s, 1, r, 2), (s, -1, r, 2)); q((-1, s, r, 1), (1, s, r, 1), (1, s, r, 2), (-1, s, r, 2))
            for z in (-1, 1): q((s, r, z, 0), (s, r, z, 1), (s, r, z, 2))

def frame(d):
    d = Vector(d).normalized(); a = Vector((0, 0, 1)) if abs(d.y) > .9 else Vector((0, 1, 0)); x = d.cross(a).normalized(); return x, d.cross(x).normalized()

def turn(m, o, axis, prof, n=20):
    """Revolve (height, radius, colour, finish) stations about an axis; a band keeps the look of its lower station. Zero radius closes an end."""
    m.part(); o = Vector(o); axis = Vector(axis).normalized(); x, y = frame(axis); run = 0.
    for (h0, r0, c, f), nx in zip(prof, prof[1:]):
        h1, r1 = nx[0], nx[1]; ln = hypot(h1 - h0, r1 - r0); rm = max(r0, r1, .01)
        ring = lambda h, r, t: [m.v(o + axis * h + (x * cos(tau * i / n) + y * sin(tau * i / n)) * r, c, f, (tau * rm * i / n, t)) for i in range(n)]
        A = ring(h0, r0, run) if r0 > 1e-4 else [m.v(o + axis * h0, c, f, (0, run))]; B = ring(h1, r1, run + ln) if r1 > 1e-4 else [m.v(o + axis * h1, c, f, (0, run + ln))]
        for i in range(n):
            j = (i + 1) % n
            if len(A) == 1 and len(B) == 1: continue
            if len(A) == 1: m.f(A[0], B[j], B[i], wrap=tau * rm)
            elif len(B) == 1: m.f(A[i], A[j], B[0], wrap=tau * rm)
            else: m.f(A[i], A[j], B[j], B[i], wrap=tau * rm)
        run += ln

def tube(m, a, b, r, col, f=METAL, n=8, r1=None, cap=False):
    a = Vector(a); d = Vector(b) - a; L = d.length; r1 = r if r1 is None else r1; p = [(0, r, col, f), (L, r1, col, f)]
    if cap: e = min(r, r1) * .18; p = [(0, 0, col, f), (0, r - e, col, f), (e, r, col, f), (L - e, r1, col, f), (L, r1 - e, col, f), (L, 0, col, f)]
    turn(m, a, d, p, n)

def pipe(m, pts, r, col, f=METAL, n=6, fine=4):
    """A bent tube through the points, rounded at the bends."""
    P = [Vector(p) for p in pts]; Q = []; m.part()
    for i in range(len(P) - 1):
        a, b, c, d = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
        for k in range(fine):
            t = k / fine; Q.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    Q.append(P[-1]); prev = None; run = 0.; x = frame(Q[1] - Q[0])[0]
    for i, q in enumerate(Q):
        t = (Q[min(i + 1, len(Q) - 1)] - Q[max(i - 1, 0)]).normalized(); x = (x - t * x.dot(t)).normalized(); y = t.cross(x); run += (q - Q[i - 1]).length if i else 0
        ring = [m.v(q + (x * cos(tau * j / n) + y * sin(tau * j / n)) * r, col, f, (tau * r * j / n, run)) for j in range(n)]
        if prev:
            for j in range(n): m.f(prev[j], prev[(j + 1) % n], ring[(j + 1) % n], ring[j], wrap=tau * r)
        prev = ring

def at(a, r, z=0.): return Vector((-sin(a) * r, cos(a) * r, z))
def spin(a): return Matrix.Rotation(a, 3, 'Z')

def arc(m, sec, a0, a1, steps, col, f=PAINT, caps=True):
    """Sweep a closed (radius, z) section, listed clockwise seen with radius up and z right, round the Z axis."""
    m.part(); n = len(sec); prev = None; per = [0.]
    for p, q in zip(sec, sec[1:] + sec[:1]): per.append(per[-1] + hypot(q[0] - p[0], q[1] - p[1]))
    for i in range(steps + 1):
        a = a0 + (a1 - a0) * i / steps
        ring = [[m.v(at(a, r, z), col, f, (a * r, per[j + e])) for e in (0, 1)] for j, (r, z) in ((j, sec[j]) for j in range(n))]   # doubled: hard edges, continuous metres
        if prev:
            for j in range(n):
                k = (j + 1) % n; A, B = prev[j][0], ring[j][0]; C, D = prev[k][0], ring[k][0]
                if k == 0:
                    C, D = (m.v(m.V[q], col, f, (m.T[q][0], per[n])) for q in (C, D))
                m.f(A, C, D, B)
        prev = ring
        if caps and i in (0, steps):
            ids = [m.v(at(a, r, z), col, f, (r, z)) for r, z in sec]; m.f(*(ids if i == 0 else ids[::-1]))

def rect(r0, r1, z0, z1, b=.05):
    b = min(b, abs(r1 - r0) * .4, abs(z1 - z0) * .4)
    return [(r0, z0 + b), (r0 + b, z0), (r1 - b, z0), (r1, z0 + b), (r1, z1 - b), (r1 - b, z1), (r0 + b, z1), (r0, z1 - b)]

def rail(m, a, b, up, h=.12, r=.022, col=YEL):
    """A crew handrail standing off the hull."""
    a, b, up = Vector(a), Vector(b), Vector(up).normalized() * h; d = (b - a).normalized() * min(h, (b - a).length * .2); pipe(m, [a, a + d * .3 + up * .8, a + d + up, b - d + up, b - d * .3 + up * .8, b], r, col, METAL, 5, 2)

def thruster(m, p, d, s=1.):
    """Nozzle with a throat, on a small block."""
    p = Vector(p); d = Vector(d).normalized(); turn(m, p, d, [(-.06 * s, .05 * s, TI, METAL), (0, .05 * s, TI, METAL), (.04 * s, .035 * s, TI, METAL), (.09 * s, .055 * s, TI, METAL), (.2 * s, .1 * s, TI, METAL), (.215 * s, .1 * s, BLACK, METAL), (.2 * s, .09 * s, BLACK, METAL), (.08 * s, .035 * s, BLACK, METAL), (.08 * s, 0, BLACK, METAL)], 14)

def quad_pod(m, p, out, along, s=1.):
    """Four attitude thrusters on a bevelled foil block."""
    p = Vector(p); out = Vector(out).normalized(); along = Vector(along).normalized(); side = out.cross(along); M = Matrix((side, out, along)).transposed()
    box(m, p + out * .1 * s, (.3 * s, .2 * s, .3 * s), GOLD, FOIL, M, .05 * s); box(m, p, (.38 * s, .06 * s, .38 * s), GREY, METAL, M, .015)
    for d in (side, -side, along, -along): thruster(m, p + out * .12 * s + d * .16 * s, d + out * .25, s)

def light_bar(m, c, L, ax, up, col, w=.16, n=6):
    """A run of diffuser lenses in an extruded aluminium channel with clamps."""
    c = Vector(c); ax = Vector(ax).normalized(); up = Vector(up).normalized(); side = up.cross(ax); M = Matrix((side, up, ax)).transposed(); g = L / n
    for s in (-1, 1): box(m, c + side * s * (w / 2 + .03), (.045, .13, L), SILVER, METAL, M, .012)
    box(m, c - up * .06, (w + .02, .03, L), DARK, RUBBER, M, .008)
    for i in range(n):
        q = c + ax * (g * (i + .5) - L / 2); box(m, q, (w - .012, .085, g * .86), col, GLOW, M, .035)
        box(m, q + ax * g * .5, (w + .15, .07, .06), GREY, METAL, M, .012) if i < n - 1 else None
    for s in (-1, 1): box(m, c + ax * s * (L / 2 + .04), (w + .14, .17, .09), DARK, PAINT, M, .025)

def beacon():
    """Lane beacon, 5.4 m along the lane and 0.8 m across: a thruster-held keel carrying tanks, a light bar and a lantern mast."""
    m = Ship()
    for x in (-.21, .21):                                                     # keel longerons with lacing
        tube(m, (x, -.34, -2.45), (x, -.34, 2.45), .035, STEEL, METAL, 8); tube(m, (x, .12, -2.45), (x, .12, 2.45), .035, STEEL, METAL, 8)
        for i in range(8):
            z = -2.4 + i * .6; tube(m, (x, -.34 if i % 2 else .12, z), (x, .12 if i % 2 else -.34, z + .6), .018, GREY, METAL, 5)
    for z in (-2.4, -1.2, 1.2, 2.4): box(m, (0, -.11, z), (.5, .56, .05), GREY, METAL, I3, .012)
    box(m, (0, -.12, 0), (.62, .56, 1.5), GOLD, FOIL, I3, .1)                  # avionics bay under foil
    for s in (-1, 1):
        box(m, (s * .33, -.1, 0), (.035, .4, 1.1), WHITE, PAINT, I3, .012)
        for i in range(7): box(m, (s * .355, -.1, -.45 + i * .15), (.02, .34, .05), SILVER, METAL, I3, .006)       # radiator fins
        rail(m, (s * .33, .17, -.62), (s * .33, .17, .62), (s, .5, 0), .07, .014)
        for z in (-1.75, 1.75): box(m, (s * .27, -.11, z), (.02, .28, .5), YEL if z * s > 0 else BLACK, PAINT, I3, .006)
    for z in (-1.8, 1.8):                                                      # tanks in straps
        turn(m, (0, -.11, z - .52), (0, 0, 1), [(0, 0, WHITE, PAINT), (.03, .1, WHITE, PAINT), (.1, .17, WHITE, PAINT), (.2, .2, WHITE, PAINT), (.84, .2, WHITE, PAINT), (.94, .17, WHITE, PAINT), (1.01, .1, WHITE, PAINT), (1.04, 0, WHITE, PAINT)], 20)
        for d in (-.28, .28): tube(m, (0, -.11, z + d - .025), (0, -.11, z + d + .025), .212, STEEL, METAL, 20, None, True)
        pipe(m, [(.05, -.02, z - .5 * (1 if z > 0 else -1)), (.12, .05, z - .75 * (1 if z > 0 else -1)), (.1, .04, .8 if z > 0 else -.8)], .016, STEEL, METAL, 5, 3)
    for s in (-1, 1): light_bar(m, (0, .25, s * 1.42), 2.1, (0, 0, 1), (0, 1, 0), CYAN, .2, 6)
    for z in (-2.56, 2.56):
        s = 1 if z > 0 else -1; box(m, (0, -.11, z), (.58, .62, .22), WHITE, PAINT, I3, .06); quad_pod(m, (0, -.44, z), (0, -1, 0), (0, 0, 1), 1.1)
        turn(m, (.12, -.02, z + s * .1), (0, 0, s), [(0, .11, DARK, METAL), (.08, .11, DARK, METAL), (.1, .095, BLACK, METAL), (.06, .085, BLUE, LENS), (.085, 0, BLUE, LENS)], 16)
        turn(m, (-.14, -.02, z + s * .1), (0, 0, s), [(0, .05, DARK, METAL), (.05, .05, DARK, METAL), (.055, .04, AMBER, GLOW), (.075, 0, AMBER, GLOW)], 12)
    # The mast: a collar, a tapered tube, and a lantern of stacked lenses in a cage.
    turn(m, (0, .16, 0), (0, 1, 0), [(0, .23, GREY, METAL), (.05, .23, GREY, METAL), (.07, .2, DARK, METAL), (.16, .16, WHITE, PAINT), (.62, .1, WHITE, PAINT), (.64, .15, GREY, METAL), (.7, .15, GREY, METAL), (.72, .1, GREY, METAL), (.72, 0, GREY, METAL)], 20)
    for i in range(6): a = tau * i / 6; box(m, (cos(a) * .2, .22, sin(a) * .2), (.04, .04, .04), STEEL, METAL, I3, .01)
    y = .89
    for i in range(5): turn(m, (0, y + i * .135, 0), (0, 1, 0), [(0, .075, AMBER, GLOW), (.02, .115, AMBER, GLOW), (.065, .125, AMBER, GLOW), (.11, .115, AMBER, GLOW), (.13, .075, AMBER, GLOW)], 18)
    for i in range(4): a = tau * (i + .5) / 4; tube(m, (cos(a) * .142, y - .04, sin(a) * .142), (cos(a) * .142, y + .72, sin(a) * .142), .011, STEEL, METAL, 5)
    for h in (.0, .34, .68): turn(m, (0, y + h - .012, 0), (0, 1, 0), [(0, .136, STEEL, METAL), (0, .15, STEEL, METAL), (.022, .15, STEEL, METAL), (.022, .136, STEEL, METAL)], 18)
    turn(m, (0, y + .7, 0), (0, 1, 0), [(0, .15, DARK, METAL), (.05, .16, DARK, METAL), (.1, .1, DARK, METAL), (.12, .03, DARK, METAL), (.45, .008, STEEL, METAL), (.45, 0, STEEL, METAL)], 16)
    pipe(m, [(.2, .1, .5), (.25, .24, .3), (.16, .34, .12), (.11, .6, .03)], .018, BLACK, RUBBER, 5, 4)
    return m

def lock():
    """Relay node, straddling the hoop at its top: a shielded drum with radiators, thruster pods and recessed lamps on both faces."""
    m = Ship(); P = [(-2.35, 0, DARK, METAL), (-2.35, .62, DARK, METAL), (-2.3, .7, STEEL, METAL), (-2.12, .7, STEEL, METAL), (-2.08, .98, GOLD, FOIL), (-1.72, 1.12, GOLD, FOIL), (-1.68, 1.18, WHITE, PAINT), (1.68, 1.18, GOLD, FOIL), (1.72, 1.12, GOLD, FOIL), (2.08, .98, STEEL, METAL), (2.12, .7, STEEL, METAL), (2.3, .7, DARK, METAL), (2.35, .62, DARK, METAL), (2.35, 0, DARK, METAL)]
    turn(m, (0, 0, 0), (1, 0, 0), P, 40)
    for x in (-1.2, -.4, .4, 1.2):                                             # stand-off shield bands
        turn(m, (x - .33, 0, 0), (1, 0, 0), [(0, 1.18, GREY, METAL), (0, 1.235, GREY, METAL), (.02, 1.25, WHITE, PAINT), (.64, 1.25, WHITE, PAINT), (.66, 1.235, GREY, METAL), (.66, 1.18, GREY, METAL)], 40)
    for s in (-1, 1):
        box(m, (0, .1, s * 1.27), (2.9, .62, .22), DARK, PAINT, I3, .07); light_bar(m, (0, .1, s * 1.42), 2.5, (1, 0, 0), (0, 0, s), AMBER, .26, 5)
        for x in (-1.62, 1.62): box(m, (x, .1, s * 1.25), (.26, .8, .3), GREY, METAL, I3, .05)
        rail(m, (-1.3, .72, s * 1.02), (1.3, .72, s * 1.02), (0, .6, s), .16, .024); rail(m, (-1.3, -.55, s * 1.12), (1.3, -.55, s * 1.12), (0, -.5, s), .16, .024)
        for x in (-.55, .55):                                                  # radiator leaves standing outward
            box(m, (x * 1.5, 1.95, s * .5), (1.35, 1.35, .05), WHITE, PAINT, I3, .015); box(m, (x * 1.5, 1.95, s * .47), (1.42, 1.42, .025), SILVER, METAL, I3, .01)
            for k in range(6): tube(m, (x * 1.5 - .55 + k * .22, 1.3, s * .535), (x * 1.5 - .55 + k * .22, 2.6, s * .535), .014, STEEL, METAL, 5)
            tube(m, (x * 1.5 - .3, 1.05, s * .45), (x * 1.5 - .3, 1.35, s * .48), .05, STEEL, METAL, 8); tube(m, (x * 1.5 + .3, 1.05, s * .45), (x * 1.5 + .3, 1.35, s * .48), .05, STEEL, METAL, 8)
        quad_pod(m, (s * 1.9, .72, .72), (0, 1, 1), (1, 0, 0), 1.7); quad_pod(m, (s * 1.9, .72, -.72), (0, 1, -1), (1, 0, 0), 1.7)
        for z in (-.5, .5):                                                    # clamps on to the hoop
            box(m, (s * 2.6, -.42, z), (.55, .24, .24), STEEL, METAL, spin(-s * .16), .04); turn(m, (s * 2.75, -.46, z - .16), (0, 0, 1), [(0, 0, DARK, METAL), (0, .13, DARK, METAL), (.32, .13, DARK, METAL), (.32, 0, DARK, METAL)], 14)
    x_, y_ = frame((0, 1, .0)); tube(m, (0, 1.1, 0), (0, 1.7, 0), .07, STEEL, METAL, 10); c = Vector((0, 1.7, 0)); ax = Vector((0, .9, .45)).normalized()    # relay dish
    turn(m, c, ax, [(0, 0, WHITE, PAINT), (.02, .12, WHITE, PAINT), (.09, .28, WHITE, PAINT), (.2, .42, WHITE, PAINT), (.215, .42, GREY, METAL), (.09, .24, GREY, METAL), (.04, 0, GREY, METAL)], 24); tube(m, c, c + ax * .42, .02, STEEL, METAL, 6); tube(m, c + ax * .38, c + ax * .46, .045, GOLD, FOIL, 10, None, True)
    pipe(m, [(-2.2, -.7, .2), (-1.4, -1.32, .3), (0, -1.36, .15), (1.4, -1.32, .3), (2.2, -.7, .2)], .05, BLACK, RUBBER, 7, 5)
    return m

def hoop():
    """A quarter of a relay gate, 15.5 m in radius: a triangular lattice carrying lit lenses on its inner chord, with a lock at each end."""
    m = Ship(); N = 12; q = pi / 4; H = (15.5, .52), (15.5, -.52), (16.25, 0)
    for r, z in H:
        m.part(); arc(m, [(r + cos(tau * k / 8) * .085, z - sin(tau * k / 8) * .085) for k in range(8)], -q, q, 40, WHITE, PAINT, False)
    for i in range(N):
        a, b = -q + 2 * q * i / N, -q + 2 * q * (i + 1) / N; c = (a + b) / 2
        if i in (0, N - 1): continue
        for z in (-.52, .52): tube(m, at(a, 15.5, z), at(c, 16.25), .04, GREY, METAL, 6); tube(m, at(c, 16.25), at(b, 15.5, z), .04, GREY, METAL, 6)
        tube(m, at(a, 15.5, -.52), at(a, 15.5, .52), .04, GREY, METAL, 6); tube(m, at(a, 15.5, -.52), at(b, 15.5, .52), .028, GREY, METAL, 5)
        arc(m, rect(15.18, 15.36, -.27, .27, .04), a + .012, b - .012, 3, SILVER, METAL); arc(m, rect(15.09, 15.2, -.17, .17, .045), a + .02, b - .02, 3, CYAN, GLOW)
        for t in (a + .006, b - .006): box(m, at(t, 15.24), (.14, .34, .66), DARK, PAINT, spin(t), .04)
        for z in (-.36, .36): box(m, at(c, 15.4, z), (.5, .1, .1), GREY, METAL, spin(c), .02)
        if i % 3 == 1: box(m, at(c, 15.86), (1.15, .5, .62), GOLD if i % 2 else SILVER, FOIL, spin(c), .07); box(m, at(c, 16.13), (.8, .04, .5), WHITE, PAINT, spin(c), .012)
        if i % 3 == 2:
            for s in (-1, 1): turn(m, at(c + s * .022, 15.86, -.3), (0, 0, 1), [(0, 0, WHITE, PAINT), (.03, .13, WHITE, PAINT), (.1, .19, WHITE, PAINT), (.5, .19, WHITE, PAINT), (.57, .13, WHITE, PAINT), (.6, 0, WHITE, PAINT)], 16)
    for z, r, col in ((.2, 15.66, BLACK), (.05, 15.64, RED), (-.16, 15.67, BLACK)): pipe(m, [at(-q + 2 * q * i / 24, r + .035 * sin(i * 2.3 + z * 9), z) for i in range(25)], .032, col, RUBBER, 5, 2)
    M = Matrix.Translation(at(q, 15.9)) @ Matrix.Rotation(q, 4, 'Z'); m.paste(lock(), M)
    return m

def collar():
    """15 degrees of a great collar: a bevelled duct 19 to 23 m from the axis and 8 m deep, power units round it and a lit rim at 29 m."""
    m = Ship(); h = pi / 24; e = .004
    arc(m, [(19.35, -3.4), (20, -4), (22.4, -4), (23, -3.4), (23, 3.4), (22.4, 4), (20, 4), (19.35, 3.4)], -h, h, 3, DARK, PAINT, False)
    for z0, z1 in ((-3.3, -1.25), (1.25, 3.3)):                                # inner liner tiles either side of the light channel
        for i in range(2): a = -h + i * h; arc(m, rect(19.1, 19.4, z0, z1, .06), a + e, a + h - e, 2, WHITE if (i + (z0 > 0)) % 2 else GREY, PAINT)
    for s in (-1, 1): arc(m, rect(18.95, 19.4, s * 1.1 - .1, s * 1.1 + .1, .03), -h, h, 3, SILVER, METAL, False)
    for i in range(3): a = -h + i * 2 * h / 3; arc(m, rect(19.02, 19.3, -.82, .82, .1), a + .007, a + 2 * h / 3 - .007, 2, ICE, GLOW); box(m, at(a, 19.15), (.12, .5, 2.1), GREY, METAL, spin(a), .03)
    for s in (-1, 1):                                                          # face rails and vents
        arc(m, rect(20.2, 20.55, s * 4.08 - .12, s * 4.08 + .12), -h, h, 3, SILVER, METAL, False); arc(m, rect(21.9, 22.2, s * 4.08 - .12, s * 4.08 + .12), -h, h, 3, SILVER, METAL, False)
        for i in range(5): a = -h * .8 + i * h * .4; box(m, at(a, 21.2, s * 4.05), (.55, 1.05, .16), GREY if i % 2 else DARK, METAL if i % 2 else PAINT, spin(a), .04)
    W = 6.
    # Power unit: a shaped housing over a finned coil, on four legs.
    for x in (-1, 1):
        for z in (-3, 3): tube(m, at(x * .085, 22.9, z), at(x * .075, 24.4, z), .16, STEEL, METAL, 10); turn(m, at(x * .085, 22.95, z), (0, 1, 0), [(0, .32, GREY, METAL), (.12, .32, GREY, METAL), (.16, .24, GREY, METAL), (.16, 0, GREY, METAL)], 14)
    for i in range(8): box(m, (0, 24.05, -3.15 + i * .9), (4.6, .9, .34), TI, METAL, I3, .05)
    sec = [(24.3, -4.4), (24.9, -5), (26.6, -5), (27.4, -4.1), (27.4, 4.1), (26.6, 5), (24.9, 5), (24.3, 4.4)]
    arc(m, sec, -.098, .098, 3, WHITE, PAINT)
    for s in (-1, 1): arc(m, [(r + (.06 if r > 25.5 else -.06), z * 1.012) for r, z in sec], s * .098 - .006, s * .098 + .006, 1, STEEL, METAL)
    for z in (-2.8, 0, 2.8): arc(m, rect(27.36, 27.5, z - .95, z + .95, .05), -.07, .07, 3, GREY if z else GOLD, PAINT if z else FOIL)
    for s in (-1, 1):
        box(m, (0, 25.75, s * 5.05), (3.1, 1.15, .18), DARK, PAINT, I3, .05)
        for k in range(6): box(m, (0, 25.3 + k * .18, s * 5.13), (2.8, .07, .16), SILVER, METAL, Matrix.Rotation(s * .5, 3, 'X'), .015)
        box(m, (1.95, 25.75, s * 5.08), (.3, .8, .12), AMBER, GLOW, I3, .05); box(m, (-1.95, 25.75, s * 5.06), (.42, .9, .08), YEL, PAINT, I3, .02)
        rail(m, (-1.6, 26.75, s * 4.86), (1.6, 26.75, s * 4.86), (0, .6, s), .2, .03)
    pipe(m, [at(.1, 24.7, 2.6), at(h * .85, 24.9, 2.4), at(h, 25., 2.2)], .11, BLACK, RUBBER, 7, 4); pipe(m, [at(-.1, 24.7, 2.6), at(-h * .85, 24.9, 2.4), at(-h, 25., 2.2)], .11, BLACK, RUBBER, 7, 4)
    pipe(m, [at(.1, 25.6, -2.2), at(h * .9, 25.4, -2.3), at(h, 25.4, -2.3)], .07, RED, RUBBER, 6, 4); pipe(m, [at(-.1, 25.6, -2.2), at(-h * .9, 25.4, -2.3), at(-h, 25.4, -2.3)], .07, RED, RUBBER, 6, 4)
    # The outer rim: a lattice with a running light.
    for z in (-1.3, 1.3): arc(m, [(28.7 + cos(tau * k / 8) * .12, z - sin(tau * k / 8) * .12) for k in range(8)], -h, h, 3, WHITE, PAINT, False)
    arc(m, rect(28.85, 29.05, -.6, .6), -h, h, 3, SILVER, METAL, False); arc(m, rect(28.98, 29.18, -.34, .34, .06), -h + .01, h - .01, 3, AMBER, GLOW)
    for i in range(4):
        a, b = -h + i * h / 2, -h + (i + 1) * h / 2; tube(m, at(a, 28.7, -1.3), at(b, 28.7, 1.3), .05, GREY, METAL, 6); tube(m, at(a, 28.7, -1.3), at(a, 28.7, 1.3), .06, GREY, METAL, 6)
    for x in (-.07, .07):
        for z in (-1.3, 1.3): tube(m, at(x, 27.4, z * 1.6), at(x, 28.7, z), .08, STEEL, METAL, 8)
    return m

def hab():
    """Pressurised module, 10 m across and 21 m along Z, its berthing port facing the traffic; stands on the rim with its axis at y = 5.6."""
    m = Ship(); y = 5.6; o = (0, y, -10.5)
    turn(m, o, (0, 0, 1), [(-.6, 0, DARK, METAL), (-.6, 1.6, GREY, METAL), (0, 1.7, GOLD, FOIL), (1.8, 4.2, GOLD, FOIL), (2.3, 4.75, GREY, METAL), (2.6, 4.75, GREY, METAL), (2.65, 4.6, DARK, METAL), (18.3, 4.6, GREY, METAL), (18.35, 4.75, GREY, METAL), (18.7, 4.75, GOLD, FOIL), (19.2, 4.2, GOLD, FOIL), (20.6, 2.15, GREY, METAL), (20.7, 2.15, GREY, METAL), (21.05, 2.15, SILVER, METAL), (21.1, 1.75, DARK, METAL), (20.9, 1.7, WHITE, PAINT), (20.9, .95, SILVER, METAL), (21.0, .9, SILVER, METAL), (21.0, .72, BLUE, LENS), (21.06, 0, BLUE, LENS)], 40)
    for k in range(4):                                                         # stand-off shields in four courses of ten plates, windows between them
        z0 = -7.55 + k * 3.9
        for i in range(10):
            a0 = tau * i / 10 + .02; a1 = tau * (i + 1) / 10 - .02; c = Vector((0, y, 0)); n = 4; m.part(); col = WHITE if (i * 3 + k) % 7 else GREY; prev = None
            if k in (1, 2) and i in (0, 1, 4, 5, 6, 9): continue
            for j in range(n + 1):
                a = a0 + (a1 - a0) * j / n; d = Vector((cos(a), sin(a), 0)); L = 3.7
                ring = [m.v(c + d * r + Vector((0, 0, z)), col, PAINT, (a * 4.95, z)) for r, z in ((4.7, z0), (4.95, z0 + .06), (5., z0 + .14), (5., z0 + L - .14), (4.95, z0 + L - .06), (4.7, z0 + L))]
                if prev:
                    for q in range(5): m.f(prev[q], ring[q], ring[q + 1], prev[q + 1])
                if j in (0, n): m.f(*(ring[::-1] if j == 0 else ring))
                prev = ring
        turn(m, (0, y, z0 - .1), (0, 0, 1), [(-.09, 4.62, STEEL, METAL), (-.07, 4.86, STEEL, METAL), (.07, 4.86, STEEL, METAL), (.09, 4.62, STEEL, METAL)], 40)
    for i in (0, 1, 4, 5, 6, 9):                                               # window bays
        for k in (1, 2):
            z0 = -7.55 + k * 3.9; a = tau * (i + .5) / 10; M = Matrix.Rotation(a, 3, 'Z'); c = Vector((cos(a) * 4.62, y + sin(a) * 4.62, z0 + 1.85))
            box(m, c, (.5, 2.75, 3.6), GREY, PAINT, M, .1); box(m, c + M @ Vector((.24, 0, 0)), (.16, 2.1, 3.), DARK, METAL, M, .05)
            for w in range(3): box(m, c + M @ Vector((.27, 0, -.98 + w * .98)), (.16, 1.75, .82), LAMP, PANE, M, .06)
    for a in (.62, 2.5, -.65, 3.8):
        d = Vector((cos(a), sin(a), 0)); rail(m, Vector((0, y, -6.6)) + d * 5., Vector((0, y, -3.4)) + d * 5., d, .3, .045); rail(m, Vector((0, y, 4.6)) + d * 5., Vector((0, y, 7.6)) + d * 5., d, .3, .045)
    for i in range(16): a = tau * i / 16; box(m, (cos(a) * 1.93, y + sin(a) * 1.93, 10.62), (.3, .16, .14), DARK, METAL, Matrix.Rotation(a, 3, 'Z'), .03)
    for i in range(4): a = tau * (i + .5) / 4; box(m, (cos(a) * 2.6, y + sin(a) * 2.6, 9.7), (.5, .34, .5), ICE, GLOW, Matrix.Rotation(a, 3, 'Z'), .08); quad_pod(m, (cos(a) * 4.7, y + sin(a) * 4.7, 8.05), (cos(a), sin(a), .2), (0, 0, 1), 3.2)
    for z in (-6.4, 0, 6.4):                                                   # cradle down to the rim
        for s in (-1, 1): tube(m, (s * 3.1, y - 3.6, z), (s * 3.7, -.2, z), .24, STEEL, METAL, 10); tube(m, (s * 3.3, y - 3.3, z), (-s * 2.4, 0, z), .12, GREY, METAL, 8); box(m, (s * 3.7, 0, z), (1.1, .4, 1.1), GREY, METAL, I3, .1)
    for s in (-1, 1): pipe(m, [(s * 1.2, y - 4.75, 6), (s * 1.5, .9, 6.6), (s * 1.7, .1, 6.6)], .16, BLACK, RUBBER, 7, 5)
    return m

def rim(r, bays, glow, z):
    """One bay of a wheel's rim about its own radius: a box girder with a walkway deck, lit inner face, pipes, and a tunnel that links the modules."""
    m = Ship(); h = pi / bays; n = 3; w = r * h; e = .12 / r
    for zz in (-z, z):
        for rr in (r - 2.6, r + .2, r + 3.4): arc(m, [(rr + cos(tau * k / 8) * .24, zz - sin(tau * k / 8) * .24) for k in range(8)], -h, h, n, WHITE, PAINT, False)
    for i in range(4):
        a, b = -h + i * h / 2, -h + (i + 1) * h / 2
        for zz in (-z, z): tube(m, at(a, r - 2.6, zz), at(b, r + .2, zz), .13, GREY, METAL, 7); tube(m, at(b, r - 2.6, zz), at(a, r + 3.4 if i % 2 else r + .2, zz), .11, GREY, METAL, 7); tube(m, at(a, r - 2.6, zz), at(a, r + 3.4, zz), .14, STEEL, METAL, 7)
        tube(m, at(a, r - 2.6, -z), at(b, r - 2.6, z), .1, GREY, METAL, 7); tube(m, at(a, r - 2.6, -z), at(a, r - 2.6, z), .14, STEEL, METAL, 7)
    for i in range(3):                                                         # inner face: panels either side of the lamps
        a, b = -h + i * 2 * h / 3, -h + (i + 1) * 2 * h / 3
        for s in (-1, 1): arc(m, rect(r - 3.05, r - 2.75, min(s * 1.2, s * (z - .4)), max(s * 1.2, s * (z - .4)), .08), a + e, b - e, 1, WHITE if (i + (s > 0)) % 3 else GREY, PAINT); box(m, at((a + b) / 2, r - 3.12, s * z * .55), (w * .18, .22, z * .34), GOLD if i == 1 else DARK, FOIL if i == 1 else PAINT, spin((a + b) / 2), .07)
        for s in (-1, 1): arc(m, rect(r - 3.2, r - 2.8, s * 1.02 - .09, s * 1.02 + .09, .03), a, b, 1, SILVER, METAL, False)
        for k in range(2): a2 = a + (b - a) * k / 2; arc(m, rect(r - 3.12, r - 2.85, -.78, .78, .1), a2 + .22 / r, a2 + (b - a) / 2 - .22 / r, 1, glow, GLOW); box(m, at(a2, r - 3.02), (.2, .4, 1.9), GREY, METAL, spin(a2), .05)
    arc(m, rect(r + .3, r + .5, -z + .3, z - .3, .05), -h, h, n, DARK, PAINT, False)
    for s in (-1, 1):
        arc(m, rect(r + 3.3, r + 3.7, s * z - .3, s * z + .3, .08), -h, h, n, SILVER, METAL, False)
        for k, (dr, rad, col) in enumerate(((1.2, .2, STEEL), (1.75, .15, YEL), (2.2, .17, WHITE))): arc(m, [(r + dr + cos(tau * j / 7) * rad, s * (z + .45) - sin(tau * j / 7) * rad) for j in range(7)], -h, h, n, col, METAL if k < 2 else PAINT, False)
        for i in range(3): a = -h + (i + .5) * 2 * h / 3; box(m, at(a, r + 1.7, s * (z + .4)), (.3, 1.7, .5), GREY, METAL, spin(a), .06)
    g = [(r + 6.3 + cos(tau * k / 14) * 1.7, 2.6 - sin(tau * k / 14) * 1.7) for k in range(14)]
    for s in (-1, 1): a, b = sorted((s * h, s * (4.6 / r))); arc(m, g, a, b, 2, WHITE, PAINT, False); [arc(m, [(r + 6.3 + (q - r - 6.3) * 1.08, 2.6 + (zz - 2.6) * 1.08) for q, zz in g], a + (b - a) * t - .16 / r, a + (b - a) * t + .16 / r, 1, STEEL, METAL) for t in (.06, .5, .94)]
    box(m, at(h, r + 4.2, z - 1.5), (1.6, 1.3, 1.7), GOLD, FOIL, spin(h), .16); box(m, at(-h, r + 4.2, -z + 1.6), (2., 1.2, 1.6), SILVER, FOIL, spin(-h), .16)
    return m

def mast(r0, r1):
    """A wheel spoke from its hub to its rim: a square lattice round a lift shaft, with a cab part way and cables."""
    m = Ship(); w = 1.9; L = r1 - r0; n = max(4, round(L / 4.2)); P = [(-w, -w), (w, -w), (w, w), (-w, w)]
    for x, z in P: tube(m, (x, r0, z), (x, r1, z), .2, WHITE, PAINT, 8)
    for i in range(n):
        a = r0 + L * i / n; b = r0 + L * (i + 1) / n
        for k in range(4):
            p, q = P[k], P[(k + 1) % 4]; tube(m, (p[0], a, p[1]), (q[0], a, q[1]), .1, GREY, METAL, 6); s, e = (p, q) if (i + k) % 2 else (q, p); tube(m, (s[0], a, s[1]), (e[0], b, e[1]), .085, GREY, METAL, 6)
    turn(m, (0, r0, 0), (0, 1, 0), [(0, .95, SILVER, METAL), (L * .3, .95, WHITE, PAINT), (L * .3 + .1, 1., STEEL, METAL), (L * .3 + .6, 1., STEEL, METAL), (L * .3 + .7, .95, WHITE, PAINT), (L * .72, .95, WHITE, PAINT), (L * .72 + .1, 1., STEEL, METAL), (L * .72 + .6, 1., STEEL, METAL), (L * .72 + .7, .95, WHITE, PAINT), (L, .95, WHITE, PAINT)], 20)
    c = r0 + L * .55; box(m, (0, c, 0), (3., 4.2, 3.), WHITE, PAINT, I3, .4)
    for s in (-1, 1): box(m, (0, c + .4, s * 1.52), (2., 1.5, .12), LAMP, PANE, I3, .05); box(m, (0, c - 1.4, s * 1.5), (2.2, .3, .16), AMBER, GLOW, I3, .05)
    for y, d in ((r0, 1), (r1, -1)):                                           # feet
        box(m, (0, y + d * .35, 0), (5.4, .7, 5.4), GREY, METAL, I3, .16)
        for x, z in P: tube(m, (x, y + d * 2.6, z), (x * 1.32, y + d * .6, z * 1.32), .16, STEEL, METAL, 8)
    for x in (-.5, 0, .5): pipe(m, [(x, r0 + .5, w + .16), (x * 1.1, r0 + L * .5, w + .24), (x, r1 - .5, w + .16)], .075, (BLACK, RED, BLACK)[int(x * 2 + 1)], RUBBER, 6, 6)
    return m

def bearing(r, bays, z):
    """One bay of the race a wheel turns on: a fixed inner shoe and the wheel's own hub ring, with rollers between."""
    m = Ship(); h = pi / bays
    arc(m, [(r - 1.6, -z * .7), (r - 1.2, -z), (r - .5, -z), (r - .3, -z * .8), (r - .3, z * .8), (r - .5, z), (r - 1.2, z), (r - 1.6, z * .7)], -h, h, 2, DARK, PAINT, False)
    arc(m, rect(r + .3, r + 1.5, -z, z, .2), -h, h, 2, WHITE, PAINT, False)
    for s in (-1, 1): arc(m, rect(r + .2, r + 1.7, s * z - .16, s * z + .16, .05), -h, h, 2, STEEL, METAL, False); arc(m, rect(r - 1.05, r - .75, s * z - .12, s * z + .12, .04), -h + .01, h - .01, 2, ICE, GLOW)
    for i in range(4):
        a = -h + (i + .5) * h / 2
        for s in (-1, 1): turn(m, at(a, r, s * z * .55 - .5), (0, 0, 1), [(0, 0, STEEL, METAL), (0, .3, STEEL, METAL), (.06, .36, STEEL, METAL), (.94, .36, STEEL, METAL), (1., .3, STEEL, METAL), (1., 0, STEEL, METAL)], 12)
        box(m, at(a, r - 1.7, 0), (.9, .3, z * 1.1), GOLD if i % 2 else GREY, FOIL if i % 2 else PAINT, spin(a), .08)
    return m

def wing():
    """Solar wing for the outer wheel, standing on +Y: 17 x 27 m of blankets on a mast, cells towards +Z."""
    m = Ship(); lat = .42
    for x, z in ((-lat, -lat), (lat, -lat), (lat, lat), (-lat, lat)): tube(m, (x, 0, z), (x, 36, z), .07, STEEL, METAL, 6)
    for i in range(24):
        for (x, z), (u, v) in (((-lat, lat), (lat, lat)), ((lat, -lat), (-lat, -lat)), ((lat, lat), (lat, -lat)), ((-lat, -lat), (-lat, lat))): a, b = i * 1.5, i * 1.5 + 1.5; tube(m, (x, a, z), (u, b, v), .035, GREY, METAL, 5)
    turn(m, (0, 4, 0), (0, 1, 0), [(0, .7, GREY, METAL), (.1, .85, GREY, METAL), (1.6, .85, GREY, METAL), (1.7, .7, GREY, METAL), (1.7, 0, GREY, METAL)], 18)
    for s in (-1, 1):
        box(m, (s * 4.7, 8.6, 0), (7.8, .5, .8), SILVER, FOIL, I3, .1); box(m, (s * 4.7, 35.8, 0), (7.8, .3, .5), STEEL, METAL, I3, .06)
        for k in range(9): y = 10.3 + k * 2.98; box(m, (s * 4.7, y, .02 * (-1) ** k), (7.6, 2.92, .05), BLUE, CELL, Matrix.Rotation(.03 * (-1) ** k, 3, 'X'), .01); box(m, (s * 4.7, y, -.06), (7.5, 2.86, .03), GOLD, FOIL, I3, .01)
        for x in (.8, 8.6): tube(m, (s * x, 8.7, .1), (s * x, 35.8, .1), .035, STEEL, METAL, 5)
    return m

def person(m, p, coat=None):
    x, y, z = p; c = coat or R.choice((hexc('d8602a'), hexc('d9d9d4'), hexc('3a5a86'), YEL)); a = R.uniform(0, tau); s = Vector((cos(a), 0, sin(a))) * .1
    for k in (-1, 1): turn(m, Vector((x, y, z)) + s * k, (0, 1, 0), [(0, .075, DARK, RUBBER), (.85, .095, DARK, RUBBER), (.85, 0, DARK, RUBBER)], 6)
    turn(m, (x, y + .8, z), (0, 1, 0), [(0, .17, c, RUBBER), (.35, .2, c, RUBBER), (.62, .2, c, RUBBER), (.7, .08, hexc('b98a6c'), RUBBER), (.78, .1, WHITE, PAINT), (.92, .13, WHITE, PAINT), (1.02, .07, WHITE, PAINT), (1.04, 0, WHITE, PAINT)], 8)

def fence(m, a, b, gap=1.6):
    """Guard rail, 1.1 m high, with a kick plate."""
    a, b = Vector(a), Vector(b); L = (b - a).length; n = max(1, round(L / gap)); d = (b - a).normalized(); up = Vector((0, 1, 0))
    for h in (.55, 1.1): tube(m, a + up * h, b + up * h, .035, YEL, METAL, 4)
    for i in range(n + 1): tube(m, a + d * L * i / n, a + d * L * i / n + up * 1.1, .035, YEL, METAL, 4)
    M = Matrix((d.cross(up) * -1, up, d)).transposed(); box(m, (a + b) / 2 + up * .08, (.03, .16, L), YEL, PAINT, M, .005)

def sign(m, text, M, size, col, f=PAINT):
    """Raised lettering: built in the XY plane, centred, and placed by a 4x4 matrix."""
    cu = bpy.data.curves.new('t', 'FONT'); cu.body = text; cu.size = size; cu.extrude = .12; cu.align_x = 'CENTER'; cu.align_y = 'CENTER'; cu.resolution_u = 4
    ob = bpy.data.objects.new('t', cu); bpy.context.collection.objects.link(ob); me = ob.to_mesh(); m.part(); n = len(m.V)
    for v in me.vertices: m.v(M @ v.co, col, f, (v.co.x, v.co.y))
    for q in me.polygons: m.f(*(n + i for i in q.vertices))
    ob.to_mesh_clear(); bpy.data.objects.remove(ob)

def vehicle(m, x, z, y):
    """The rocket being stacked, 72 m so far, with its boosters."""
    HAZE = hexc('a8a49b')
    turn(m, (x, y, z), (0, 1, 0), [(0, 6.3, BLACK, RUBBER), (4, 6., HAZE, PAINT), (9, 6., WHITE, PAINT), (25, 6., DARK, PAINT), (25.4, 6.1, STEEL, METAL), (26., 6.1, DARK, PAINT), (28.5, 6., WHITE, PAINT), (45, 6., DARK, PAINT), (45.3, 6.1, STEEL, METAL), (46, 6.1, DARK, PAINT), (49, 6., WHITE, PAINT), (62, 6., GOLD, FOIL), (64, 5.2, GREY, METAL), (64.4, 5.2, GREY, METAL), (64.4, 0, GREY, METAL)], 44)
    for s in (-1, 1):
        turn(m, (x, y - 1, z + s * 9.3), (0, 1, 0), [(0, 3.4, BLACK, RUBBER), (5, 3.1, WHITE, PAINT), (14, 3.1, RED, PAINT), (16, 3.1, WHITE, PAINT), (32, 3.1, STEEL, METAL), (32.4, 3.1, WHITE, PAINT), (46, 3.1, WHITE, PAINT), (52, 2., WHITE, PAINT), (55.5, .7, RED, PAINT), (56.6, 0, RED, PAINT)], 30)
        for h in (9, 43): box(m, (x, y + h, z + s * 6.2), (1.2, 1.4, 1.4), GREY, METAL, I3, .15)
        for k in (-1, 1): tube(m, (x + k * 1.4, y + 3, z + s * 6.2), (x + k * 1.4, y + 60, z + s * 6.), .16, GREY, METAL, 8)
    for a in (2.3, 3.1, 3.9): tube(m, (x + cos(a) * 6.08, y + 6, z + sin(a) * 6.08), (x + cos(a) * 6.08, y + 61, z + sin(a) * 6.08), .22, GREY if a > 3.5 else WHITE, METAL, 8)
    sign(m, 'S-06', Matrix.Translation((x - 6.1, y + 37, z)) @ Matrix.Rotation(-pi / 2, 4, 'Y') @ Matrix.Rotation(-pi / 2, 4, 'Z'), 4.6, RED)

def hall():
    """Vehicle assembly hall, 130 m along z, 84 m deep and 108 m tall. x = -42 faces the road: two doors 90 m high open on lit bays
    with braced walls, railed platforms closing round a rocket, stairs, a lift and a travelling crane."""
    m = Ship(); H = 108.; F = -42.; CLAD = hexc('b9bbb8'); CLAD2 = hexc('8f979c'); INNER = hexc('8a8378'); BONE = hexc('c4c1b8')
    # Shell: siding in 13.5 m lifts with a flashing between, corner piers in concrete.
    for s in (-1, 1):
        for k in range(8): box(m, (3, 6.75 + k * 13.5, s * 64), (84, 13.3, 2.6), CLAD if k % 3 else CLAD2, SIDE, I3, .06); box(m, (3, 13.5 * (k + 1), s * 64), (84.4, .4, 3.), GREY, METAL, I3, .08)
        for x in range(-36, 46, 9): box(m, (x, H / 2, s * 65.7), (1., H, .9), GREY, METAL, I3, .1)
        for z, w in ((s * 60.8, 8.), (s * 5., 5.5)):
            for k in range(8): box(m, (F + 3, 6.75 + k * 13.5, z), (6, 13.4, w), BONE, SIDE if k else CONC, I3, .1)
        for x in (-20, 14): box(m, (x, 52, s * 65.4), (3.2, 82, .5), DARK, METAL, I3, .1); [box(m, (x, 14 + j * 2.6, s * 65.7), (2.8, 1.9, .2), LAMP if R.random() < .55 else DARK, PANE if R.random() < .7 else METAL, I3, .04) for j in range(30)]
    box(m, (44, H / 2, 0), (2.6, H, 130), CLAD2, SIDE, I3, .06); box(m, (F + 2.6, 99, 0), (5, 18, 113), CLAD, SIDE, I3, .1); box(m, (0, H + 1., 0), (90, 2, 134), GREY, PAINT, I3, .3)
    for y in (90.2, 107.4): box(m, (F - .2, y, 0), (1., .7, 122), GREY, METAL, I3, .12)
    for z in range(-54, 55, 9): box(m, (F - .1, 99, z), (.7, 17, .5), GREY, METAL, I3, .08)
    box(m, (F - .5, 99, 0), (.5, 11.5, 40), hexc('174a9a'), RUBBER, I3, .1); sign(m, 'STRATA 06', Matrix.Translation((F - .85, 99, 0)) @ Matrix.Rotation(-pi / 2, 4, 'Y'), 7.6, WHITE, RUBBER)
    sign(m, '06', Matrix.Translation((F - .1, 74, 0)) @ Matrix.Rotation(-pi / 2, 4, 'Y'), 9., RED); box(m, (F - .08, 40, 0), (.3, 50, 1.6), RED, PAINT, I3, .05)
    for z in (-45, -15, 15, 45): box(m, (F - 1.6, 107.2, z), (2.4, .5, .9), GREY, METAL, I3, .08); box(m, (F - 2.4, 106.9, z), (.9, .16, .7), LAMP, GLOW, I3, .04)
    fence(m, (F - 1, H + 2, -65), (F - 1, H + 2, 65), 5)
    for k in range(9):
        z = -56 + k * 14; x = R.uniform(-28, 30); w = R.uniform(5, 10); h = R.uniform(2.5, 5.5); box(m, (x, H + 2 + h / 2, z), (w, h, 7), GREY, SIDE, I3, .2); turn(m, (x, H + 2 + h, z), (0, 1, 0), [(0, 1.6, GREY, METAL), (.9, 1.6, DARK, METAL), (.9, 0, DARK, METAL)], 16)
    for z in (-60, 60): tube(m, (-36, H, z), (-36, H + 26, z), .3, RED, PAINT, 8, .08); turn(m, (-36, H + 25.6, z), (0, 1, 0), [(0, .5, hexc('ff4030'), GLOW), (.7, .5, hexc('ff4030'), GLOW), (.9, 0, hexc('ff4030'), GLOW)], 10)
    for sz in (-1, 1):
        z0 = sz * 31.; VX = -13.
        box(m, (-14, .3, z0), (56, .6, 51), hexc('77756f'), CONC, I3, .04); box(m, (14.6, 46, z0), (1., 92, 51), INNER, SIDE, I3, .05); box(m, (-13, 90.6, z0), (56, .8, 51), DARK, PAINT, I3, .1)
        for s in (-1, 1): box(m, (-12, 45.5, z0 + s * 25.4), (53, 91, .5), INNER, SIDE, I3, .05)
        for x in range(-34, 15, 8):                                            # columns, girts and bracing of the side walls and roof trusses
            for s in (-1, 1): box(m, (x, 45, z0 + s * 24.6), (.7, 90, .9), BONE, METAL, I3, .1)
            for s in (-1, 1): tube(m, (x, 88, z0 + s * 24), (x, 86, z0), .22, GREY, METAL, 6)
            tube(m, (x, 89.6, z0 - 24.5), (x, 89.6, z0 + 24.5), .26, GREY, METAL, 6)
        for y in range(9, 90, 9):
            for s in (-1, 1):
                box(m, (-10, y, z0 + s * 24.4), (49, .5, .5), BONE, METAL, I3, .06)
                if y < 85: [tube(m, (x, y, z0 + s * 24.3), (x + 8, y + 9, z0 + s * 24.3), .15, GREY, METAL, 5) for x in range(-34 + 8 * ((y // 9) % 2), 7, 16)]
            box(m, (13.9, y, z0), (.5, .5, 49), BONE, METAL, I3, .06)
        for q in range(-20, 21, 8): box(m, (13.8, 45, z0 + q), (.9, 90, .7), BONE, METAL, I3, .1)
        for lv, y in enumerate(range(13, 80, 11)):                             # work platforms, one pair a level, cut round the vehicle
            deck = (GREY, hexc('9a9c98'))[lv % 2]
            for s in (-1, 1):
                far, near = z0 + s * 24, z0 + s * 10.6; mid = (far + near) / 2; box(m, (-11.5, y, mid), (43, .35, 13.4), deck, METAL, I3, .05)
                for x in (-32.6, -22, -11.5, -1, 9.6): box(m, (x, y - .75, mid), (.35, 1.2, 13.4), YEL if lv % 2 else RED, PAINT, I3, .06)
                for zz in (far - s * .4, near): box(m, (-11.5, y - .75, zz), (43, 1.2, .35), YEL if lv % 2 else RED, PAINT, I3, .06)
                for k in range(4):                                             # leaves that close on the hull
                    a = (k + .5) * pi / 4; d = Vector((cos(a), 0, s * sin(a))); r0 = 7. if y > 56 else (7. if k in (0, 3) else 13.1); c = Vector((VX, y, z0))
                    if r0 < 9: box(m, c + d * (r0 + 1.9), (3.8, .25, 5.2), deck, METAL, Matrix.Rotation(-atan2(d.z, d.x), 3, 'Y'), .04)
                fence(m, (-33, y + .17, far - s), (-33, y + .17, near), 2.2); fence(m, (-33, y + .17, near), (VX - 9.5, y + .17, near), 2.2); fence(m, (VX + 9.5, y + .17, near), (9, y + .17, near), 2.2)
                for x in range(-29, 10, 6): box(m, (x, y - 1.42, mid - s * 4.4), (1.8, .12, .5), LAMP, GLOW, I3, .04); box(m, (x + 3, y - 1.42, mid + s * 4), (1.8, .12, .5), LAMP, GLOW, I3, .04)
                for _ in range(3): x = R.uniform(-31, 7); w, h = R.uniform(.8, 2.4), R.uniform(1.1, 2.3); box(m, (x, y + .17 + h / 2, far - s * R.uniform(2.4, 5)), (w, h, 1.1), R.choice((WHITE, BLUE, GREY, RED)), PAINT, I3, .06)
                for _ in range(2): person(m, (R.uniform(-32, 6), y + .17, near + s * R.uniform(.8, 4)))
        # Stair tower and lift in the near corner of the back wall.
        for x in (3., 12.4):
            for q in (13.5, 19.5): box(m, (x, 41, z0 - q), (.35, 82, .35), GREY, METAL, I3, .05)
        for k in range(20):
            y = 2 + k * 4; e = k % 2; A, B = (3.6, 11.8) if e else (11.8, 3.6); L = hypot(8.2, 4); M = Matrix.Rotation(atan2(4, B - A), 3, 'Z'); box(m, (7.7, y + 2, z0 - (15 if e else 18)), (L, .3, 1.6), GREY, METAL, M, .04); box(m, (B, y + 4, z0 - 16.5), (1.8, .2, 6), GREY, METAL, I3, .04); tube(m, (A, y + 1.1, z0 - (14.2 if e else 18.8)), (B, y + 5.1, z0 - (14.2 if e else 18.8)), .05, YEL, METAL, 5)
        box(m, (10.4, 41, z0 + 17), (4.6, 82, 4.6), hexc('6d7377'), SIDE, I3, .1); [box(m, (8., y + 1.8, z0 + 17), (.2, 2.6, 2.2), LAMP, PANE, I3, .05) for y in range(13, 80, 11)]
        # Travelling crane with a spreader over the stack.
        cy = 83.; [box(m, (x, cy, z0), (1.3, 2.3, 48), YEL, PAINT, I3, .12) for x in (VX - 3, VX + 3)]; box(m, (VX, cy + 1.6, z0 + sz * 1.), (8.4, 1.6, 5), GREY, METAL, I3, .2); box(m, (VX - 5.2, cy - 2.6, z0 + 17), (2.6, 2.6, 3.4), WHITE, PAINT, I3, .2); box(m, (VX - 6.55, cy - 2.3, z0 + 17), (.12, 1.4, 2.8), LAMP, PANE, I3, .04)
        for x in (-.5, .5): [tube(m, (VX + x, cy, z0 + q), (VX + x, 75.5, z0 + q), .06, BLACK, RUBBER, 5) for q in (-.6, .6)]
        box(m, (VX, 75.2, z0), (2., 1.2, 2.2), YEL, PAINT, I3, .2); tube(m, (VX, 74.8, z0 - 6), (VX, 74.8, z0 + 6), .4, RED, PAINT, 12, None, True); [tube(m, (VX, 74.8, z0 + q), (VX, 71, z0 + q * .8), .07, BLACK, RUBBER, 5) for q in (-5.6, 5.6)]
        # Mobile launcher under the vehicle.
        box(m, (VX, 4.2, z0), (24, 3.4, 34), hexc('6f777c'), SIDE, I3, .3); [tube(m, (VX + x, .6, z0 + q), (VX + x, 2.8, z0 + q), .9, STEEL, METAL, 14) for x in (-9, 9) for q in (-13, 13)]; fence(m, (VX - 11.7, 5.9, z0 - 16.6), (VX - 11.7, 5.9, z0 + 16.6), 2.4)
        for q in (-11.5, 11.5): box(m, (VX + 6.6, 10.6, z0 + q * .55), (1.8, 9.4, 1.8), GREY, METAL, I3, .25)
        vehicle(m, VX, z0, 7.)
        # Lifting doors: five leaves stacked behind the lintel; the far bay's hang part way down.
        for k in range(5):
            low = 86 - k * 1.2 if sz < 0 else 88 - k * 5.2; x = F + 6.6 + k * .75; box(m, (x, low + 7, z0), (.6, 14, 50.4), CLAD if k % 2 else BONE, SIDE, I3, .05); box(m, (x - .1, low + .4, z0), (.8, .8, 50.4), YEL, PAINT, I3, .08); [box(m, (x - .32, low + 9, z0 + q), (.12, 1.5, 3.4), LAMP, PANE, I3, .03) for q in range(-21, 22, 6)] if sz > 0 else None
        for s in (-1, 1): box(m, (F + 8, 45, z0 + s * 25.6), (4.4, 90, .7), GREY, METAL, I3, .1); [box(m, (F + 5.2, y, z0 + s * 25.), (.4, 4, .35), hexc('8fd8ff'), GLOW, I3, .06) for y in (10, 30, 50, 70)]
        for s in (-1, 1): box(m, (F - .2, .9, z0 + s * 24.6), (1.2, 1.8, 1.2), YEL, PAINT, I3, .15)
        for k in range(5): person(m, (R.uniform(-52, -34), .6, z0 + R.uniform(-20, 20)))
        box(m, (-44, 1.6, z0 + 14), (5.2, 2.2, 2.3), YEL, PAINT, I3, .3); box(m, (-46., 2.2, z0 + 14), (1.3, 1., 2.1), BLUE, LENS, I3, .15); [turn(m, (-44 + x, .55, z0 + 14 + q - .2), (0, 0, 1), [(0, 0, BLACK, RUBBER), (0, .5, BLACK, RUBBER), (.05, .55, BLACK, RUBBER), (.35, .55, BLACK, RUBBER), (.4, .5, BLACK, RUBBER), (.4, 0, BLACK, RUBBER)], 14) for x in (-1.6, 1.6) for q in (-1.05, 1.05)]
    # Street level: doors, canopies, pipes, bollards.
    for z in (-62, 0, 62): box(m, (F - .3, 3., z), (.5, 6, 4.6), GREY, SIDE, I3, .06); box(m, (F - 1.5, 6.4, z), (3, .3, 6), WHITE, PAINT, I3, .08); box(m, (F - 1.5, 6.2, z), (.4, .1, 4.4), LAMP, GLOW, I3, .03)
    for z in (-57.6, -3.4, 3.4, 57.6): tube(m, (F - .35, 0, z), (F - .35, 90, z), .22, GREY, METAL, 8)
    for z in range(-64, 65, 8): turn(m, (F - 5, 0, z), (0, 1, 0), [(0, .16, YEL, PAINT), (1., .16, YEL, PAINT), (1.05, 0, YEL, PAINT)], 10)
    return m

def skin(m, prof, y=0.):
    turn(m, (0, y, 0), (0, 1, 0), prof, 40)

def bell(m, x, z, y, r):
    """Regeneratively cooled engine bell hanging from y."""
    skin_ = [(0, r * .5, STEEL, METAL), (-r * .5, r * .42, STEEL, METAL), (-r * .7, r * .3, TI, METAL), (-r * 1.1, r * .55, TI, METAL), (-r * 1.7, r * .82, TI, METAL), (-r * 2.5, r, TI, METAL), (-r * 2.55, r, BLACK, METAL), (-r * 2.45, r * .93, BLACK, METAL), (-r * 1.2, r * .5, BLACK, METAL), (-r * .8, 0, hexc('ffd9a8'), GLOW)]
    turn(m, (x, y, z), (0, 1, 0), skin_, 24)

def riser():
    """Core and second stage of the heavy lifter, 96 m, base at y = 0."""
    m = Ship(); HAZE = hexc('a8a49b')
    skin(m, [(4, 0, DARK, METAL), (4, 5.6, DARK, METAL), (4.2, 6.2, BLACK, RUBBER), (8, 6., HAZE, PAINT), (12, 6., WHITE, PAINT), (26, 6., DARK, PAINT), (26.4, 6.1, STEEL, METAL), (27., 6.1, DARK, PAINT), (30, 6., WHITE, PAINT), (47, 6., STEEL, METAL), (47.6, 6., DARK, PAINT), (53, 6., STEEL, METAL), (53.6, 6., WHITE, PAINT), (72, 6., STEEL, METAL), (72.6, 6.3, WHITE, PAINT), (84, 6.3, WHITE, PAINT), (89, 5.5, WHITE, PAINT), (93, 3.7, WHITE, PAINT), (95.3, 1.6, DARK, PAINT), (96, .5, DARK, PAINT), (96.1, 0, DARK, PAINT)])
    bell(m, 0, 0, 4.2, 1.7); [bell(m, cos(tau * k / 6) * 3.9, sin(tau * k / 6) * 3.9, 4.2, 1.7) for k in range(6)]
    for a in (.4, 1.2, 3.5, 4.4): tube(m, (cos(a) * 6.1, 8, sin(a) * 6.1), (cos(a) * 6.1, 71, sin(a) * 6.1), .24, GREY if a > 3 else WHITE, METAL, 8)
    for k in range(4): a = tau * (k + .5) / 4; box(m, (cos(a) * 7.3, 69.6, sin(a) * 7.3), (2.6, 3., .3), GREY, METAL, Matrix.Rotation(-a, 3, 'Y'), .08); box(m, (cos(a) * 6.3, 83, sin(a) * 6.3), (.5, 3, 1.4), DARK, PAINT, Matrix.Rotation(-a, 3, 'Y'), .1)
    sign(m, 'STRATA', Matrix.Translation((0, 62.8, 6.02)) @ Matrix.Rotation(pi / 2, 4, 'Z'), 4., RED); sign(m, 'STRATA', Matrix.Translation((0, 62.8, -6.02)) @ Matrix.Rotation(pi, 4, 'Y') @ Matrix.Rotation(pi / 2, 4, 'Z'), 4., RED)
    return m

def strap():
    """Strap-on booster, 58 m, its attachments towards +Z."""
    m = Ship()
    skin(m, [(3, 0, DARK, METAL), (3, 3., DARK, METAL), (3.2, 3.5, BLACK, RUBBER), (7, 3.2, hexc('8d897f'), PAINT), (11, 3.2, WHITE, PAINT), (16, 3.2, RED, PAINT), (18, 3.2, WHITE, PAINT), (34, 3.2, STEEL, METAL), (34.4, 3.2, WHITE, PAINT), (48, 3.2, WHITE, PAINT), (54, 2.1, WHITE, PAINT), (57.2, .8, RED, PAINT), (58, 0, RED, PAINT)])
    [bell(m, cos(tau * k / 3) * 1.6, sin(tau * k / 3) * 1.6, 3.2, 1.25) for k in range(3)]
    for y in (10, 46): box(m, (0, y, 3.3), (1.2, 1.4, .8), GREY, METAL, I3, .12)
    for x in (-3.3, 3.3): box(m, (x, 7, 0), (.4, 6, 1.8), GREY, METAL, I3, .1)
    return m

def hubble():
    """The space telescope in its own metres: 13.2 m of silver-blanketed tube, aperture towards +Y, 4.3 m across the aft shroud
    and 3.1 m across the forward shell, with the two flat arrays of its last refit along X."""
    m = Ship(); SHEET = hexc('d6d8da'); F, A = 1.55, 2.14; SUNNY = hexc('a5834e')
    skin(m, [(-6.6, 0, SHEET, FOIL), (-6.6, 2.02, SILVER, METAL), (-6.55, A, SHEET, FOIL), (-5.2, A, SHEET, FOIL), (-4.1, A, SHEET, FOIL), (-3.05, A, SILVER, METAL), (-3., A + .05, SILVER, METAL), (-2.94, A + .05, SHEET, FOIL),
        (-1.62, A + .05, SILVER, METAL), (-1.56, A, SHEET, FOIL), (-1.35, F + .06, SHEET, FOIL), (.4, F, SHEET, FOIL), (2.05, F, SILVER, METAL), (2.12, F + .03, SILVER, METAL), (2.2, F, SHEET, FOIL), (4.2, F, SHEET, FOIL), (6.42, F, SILVER, METAL), (6.5, F + .04, SILVER, METAL),
        (6.6, F + .03, SILVER, METAL), (6.6, F - .05, BLACK, RUBBER), (1.6, F - .08, BLACK, RUBBER), (1.6, 0, BLACK, RUBBER)])
    for i in range(8): turn(m, (0, 2.4 + i * .52, 0), (0, 1, 0), [(0, F - .08, BLACK, RUBBER), (.01, F - .2, DARK, RUBBER), (.03, F - .2, BLACK, RUBBER), (.04, F - .08, BLACK, RUBBER)], 40)       # baffles down the tube
    for y in (-5.9, -4.65, -3.6, .9, 3.3, 5.2):                                # joints between blankets, taped
        r = A if y < -2 else F; turn(m, (0, y, 0), (0, 1, 0), [(-.03, r, SILVER, METAL), (-.02, r + .012, SILVER, METAL), (.02, r + .012, SILVER, METAL), (.03, r, SILVER, METAL)], 40)
    # Equipment bays: ten doors round the waist, each with its frame and latches.
    for k in range(10):
        a = tau * (k + .5) / 10; M = Matrix.Rotation(-a + pi / 2, 3, 'Y'); o = Vector((cos(a), 0, sin(a))); q = Vector((-sin(a), 0, cos(a))); c = o * (A + .075) + Vector((0, -2.28, 0))
        box(m, c, (1.16, 1.14, .06), SHEET, FOIL if k % 3 else PAINT, M, .02)
        for s in (-1, 1):
            box(m, c + q * s * .62, (.05, 1.2, .1), SILVER, METAL, M, .012); box(m, c + Vector((0, s * .6, 0)), (1.2, .05, .1), SILVER, METAL, M, .012)
            box(m, c + q * s * .45 + o * .04 + Vector((0, .3, 0)), (.07, .12, .04), DARK, METAL, M, .01)
        if k % 2: rail(m, c + q * -.35 + o * .04 + Vector((0, -.35, 0)), c + q * .35 + o * .04 + Vector((0, -.35, 0)), o, .09, .016)
    # Aft shroud: tall instrument doors, dark vents and crew rails.
    for k in range(8):
        a = tau * (k + .25) / 8; M = Matrix.Rotation(-a + pi / 2, 3, 'Y'); o = Vector((cos(a), 0, sin(a))); q = Vector((-sin(a), 0, cos(a))); c = o * (A + .02) + Vector((0, -4.8, 0))
        for s in (-1, 1): box(m, c + q * s * .5, (.035, 2.5, .07), SILVER, METAL, M, .01)
        if k % 2 == 0: box(m, c + o * .03 + Vector((0, .1, 0)), (.86, 1.5, .05), SHEET, FOIL, M, .02); box(m, c + o * .06 + Vector((0, -.95, 0)), (.6, .22, .05), BLACK, RUBBER, M, .015)
        rail(m, c + q * .66 + o * .03 + Vector((0, -.9, 0)), c + q * .66 + o * .03 + Vector((0, .9, 0)), o, .1, .018)
    for k in range(4):                                                         # rails and magnetic torquer bars up the forward shell
        a = tau * (k + .5) / 4 + .12; o = Vector((cos(a), 0, sin(a))); q = Vector((-sin(a), 0, cos(a)))
        for y in (-.7, 1.1, 2.9, 4.6): rail(m, o * F + Vector((0, y, 0)), o * F + Vector((0, y + 1.3, 0)), o, .1, .018)
        e = o * (F + .11) + q * .5; tube(m, e + Vector((0, -.6, 0)), e + Vector((0, 1.8, 0)), .055, BLACK, RUBBER, 8, None, True)
        for y in (-.4, .6, 1.6): box(m, e - o * .06 + Vector((0, y, 0)), (.1, .06, .1), SILVER, METAL, Matrix.Rotation(-a, 3, 'Y'), .012)
    for s in (-1, 1): tube(m, (s * A, -2.3, .2), (s * (A + .34), -2.3, .2), .09, STEEL, METAL, 12, None, True); tube(m, (0, -5.6, s * A), (0, -5.6, s * (A + .22)), .08, STEEL, METAL, 12, None, True)       # berthing trunnions
    # Aperture door, open past a right angle on its hinge, dull inside.
    d = Vector((0, .985, -.17)); c = Vector((0, 6.72, -F - .1)); x_ = Vector((1, 0, 0)); nrm = x_.cross(d); mid = c + d * 1.62
    turn(m, mid, nrm, [(-.05, 0, SHEET, FOIL), (-.05, 1.52, SILVER, METAL), (-.03, 1.57, SILVER, METAL), (.03, 1.57, SILVER, METAL), (.05, 1.52, DARK, PAINT), (.05, 0, DARK, PAINT)], 40)
    for i in range(3): e = (i - 1) * .75; w = sqrt(1.45 ** 2 - e * e); D = Matrix((x_, d, nrm)).transposed(); box(m, mid + x_ * e + nrm * .07, (.05, 2 * w, .06), GREY, METAL, D, .01); box(m, mid + d * e + nrm * .07, (2 * w, .05, .06), GREY, METAL, D, .01)
    for s in (-1, 1): box(m, (s * .5, 6.62, -F - .06), (.22, .3, .2), SILVER, METAL, I3, .03); tube(m, (s * .5, 6.45, -F - .02), Vector((s * .5, 0, 0)) + c + d * .5, .03, STEEL, METAL, 6)
    tube(m, mid + d * 1.55, mid + d * 1.95, .045, WHITE, PAINT, 8); turn(m, mid + d * 1.95, d, [(0, .11, WHITE, PAINT), (.03, .13, WHITE, PAINT), (.16, .03, WHITE, PAINT), (.17, 0, WHITE, PAINT)], 14)
    # High-gain dishes on long booms, fore and aft of the tube.
    for s in (-1, 1):
        a, b = Vector((0, .1, s * (F + .02))), Vector((s * .25, 1.3, s * 5.)); tube(m, a, b, .045, GREY, METAL, 8); box(m, a, (.3, .34, .22), SILVER, METAL, I3, .04); box(m, b, (.24, .24, .24), GOLD, FOIL, I3, .04)
        ax = Vector((.45 * s, .75, .5 * s)).normalized(); turn(m, b + ax * .16, ax, [(0, .05, GREY, METAL), (.03, .16, SHEET, PAINT), (.1, .42, SHEET, PAINT), (.24, .66, SHEET, PAINT), (.255, .66, GREY, METAL), (.12, .38, WHITE, PAINT), (.06, .02, WHITE, PAINT)], 28)
        for k in range(3): u, w = frame(ax); g = u * cos(tau * k / 3) + w * sin(tau * k / 3); tube(m, b + ax * .38 + g * .55, b + ax * .78, .012, STEEL, METAL, 5)
        turn(m, b + ax * .74, ax, [(0, .06, DARK, METAL), (.12, .06, DARK, METAL), (.12, 0, DARK, METAL)], 10)
    # Rigid solar arrays: 7.1 x 2.6 m each side, two hinged leaves in a frame on a short mast.
    for s in (-1, 1):
        T = Matrix.Rotation(.42, 3, 'X'); o = Vector((0, .2, 0)); P = lambda x, y, z: o + T @ Vector((s * x, y, z))
        tube(m, P(F - .05, 0, 0), P(2.7, 0, 0), .11, SILVER, FOIL, 14); turn(m, P(F, 0, 0), (s, 0, 0), [(0, .26, GREY, METAL), (.2, .26, GREY, METAL), (.26, .16, GREY, METAL), (.26, 0, GREY, METAL)], 18)
        tube(m, P(2.7, 0, 0), P(5.45, 0, 0), .06, SILVER, METAL, 10)
        for g in (-1, 1):
            for j in range(2):                                                 # two leaves, each of two strings of cells, gold sheet behind
                c = P(3.42 + j * 1.34, g * 1.8, 0); box(m, c + T @ Vector((0, 0, .03)), (1.28, 3.42, .025), SUNNY, CELL, T, .006); box(m, c - T @ Vector((0, 0, .01)), (1.3, 3.46, .03), GOLD, FOIL, T, .008)
            for x in (2.74, 4.09, 5.44): tube(m, P(x, g * .06, 0), P(x, g * 3.56, 0), .035, SILVER, METAL, 6)
            for y in (.05, 1.8, 3.55): tube(m, P(2.72, g * y, -.03), P(5.46, g * y, -.03), .03, SILVER, METAL, 6)
        rail(m, P(2.85, -.5, .08), P(2.85, .5, .08), T @ Vector((0, 0, 1)), .1, .016)
    # Aft bulkhead: foil, access plates, the grapple ring and loops of harness.
    turn(m, (0, -6.62, 0), (0, -1, 0), [(0, .62, SILVER, METAL), (.12, .66, SILVER, METAL), (.2, .6, SILVER, METAL), (.2, .48, BLACK, RUBBER), (.02, .42, BLACK, RUBBER), (.02, 0, BLACK, RUBBER)], 32)
    for k in range(10):
        a = tau * k / 10; r = 1.35 + .2 * (k % 2); c = Vector((cos(a) * r, -6.63, sin(a) * r)); turn(m, c, (0, -1, 0), [(0, .24, SILVER, METAL), (.05, .24, SHEET, FOIL if k % 3 else METAL), (.06, .2, BLACK if k % 4 == 0 else SHEET, METAL), (.06, 0, SHEET, METAL)], 16)
        b = tau * (k + .6) / 10; pipe(m, [(cos(b) * .75, -6.68, sin(b) * .75), (cos(b + .1) * 1.1, -6.82, sin(b + .1) * 1.1), (cos(b + .3) * 1.6, -6.75, sin(b + .3) * 1.6), (cos(b + .35) * 1.95, -6.63, sin(b + .35) * 1.95)], .022, GOLD if k % 2 else WHITE, RUBBER, 5, 3)
    return m

COPPER = hexc('74503c')
def coil():
    """30 degrees of a launch coil, 14.8 m to the light ring and 5 m deep: a laminated yoke round copper windings, clamped every segment."""
    m = Ship(); h = pi / 12; e = .003
    arc(m, [(15.2, -2.2), (15.5, -2.5), (16.9, -2.5), (17.25, -2.1), (17.25, 2.1), (16.9, 2.5), (15.5, 2.5), (15.2, 2.2)], -h, h, 4, GREY, PAINT, False)
    for s in (-1, 1):
        for i in range(2): a = -h + i * h; arc(m, rect(14.95, 15.25, s * 1.45 - .85, s * 1.45 + .85, .06), a + e, a + h - e, 2, WHITE, PAINT)
        turns = [(15.62 + k * .125, s * (2.66 if k % 2 else 2.54)) for k in range(11)] + [(16.87, s * 2.45), (15.62, s * 2.45)]                                  # windings
        arc(m, turns if s < 0 else turns[::-1], -h, h, 4, COPPER, METAL, False)
        for i in range(4): a = -h * .75 + i * h * .5; box(m, at(a, 16.25, s * 2.6), (.34, 1.5, .3), DARK, PAINT, spin(a), .05)
    for i in range(2): a = -h + i * h; arc(m, rect(14.84, 15.1, -.42, .42, .1), a + .012, a + h - .012, 2, CYAN, GLOW)
    box(m, at(-h, 16.15), (.5, 2.7, 5.5), STEEL, METAL, spin(-h), .1)                 # clamp on the joint
    for z in (-1.9, 0, 1.9): tube(m, at(-h, 17.4, z), at(-h, 17.72, z), .2, STEEL, METAL, 6, None, True)
    for i in range(3): a = -h * .5 + i * h * .5; box(m, at(a, 17.45), (.9, .6, 4.), TI if i % 2 else DARK, METAL if i % 2 else PAINT, spin(a), .1)       # yoke iron
    box(m, at(0, 18.35), (2.9, 1.3, 3.), WHITE, PAINT, I3, .18)                       # capacitor bank
    for k in range(5): box(m, (0, 19.05, -1.1 + k * .55), (2.5, .28, .1), SILVER, METAL, I3, .02)
    for s in (-1, 1): box(m, at(0, 18.35, s * 1.53), (1.7, .7, .08), DARK, PAINT, I3, .02)
    return m

def girder():
    """24 m of the beam that ties the coils together, 15.6 m from the axis on +Y, with the service light on its inner face."""
    m = Ship()
    for x in (-.85, .85):
        for y in (15.55, 17.): box(m, (x, y, 0), (.3, .3, 24), WHITE, PAINT, I3, .05)
        for i in range(8): z = -12 + i * 3; tube(m, (x, 15.6 if i % 2 else 16.9, z), (x, 16.9 if i % 2 else 15.6, z + 3), .09, GREY, METAL, 5)
    for i in range(9): box(m, (0, 15.6, -11.8 + i * 2.95), (1.6, .16, .16), GREY, METAL, I3, .03)
    box(m, (0, 15.42, 0), (.62, .1, 23.6), DARK, PAINT, I3, .03)
    for i in range(6): box(m, (0, 15.35, -9.8 + i * 3.92), (.4, .1, 3.7), ICE, GLOW, I3, .03)
    for x, c, r in ((-.4, BLACK, .13), (0, COPPER, .1), (.4, STEEL, .12)): tube(m, (x, 16.95, -12), (x, 16.95, 12), r, c, RUBBER if c == BLACK else METAL, 6)
    return m

def lamp():
    """Road lamp on the barrier, 8 m high: tapered mast, swept arm towards -X, a pair of finned lamp heads."""
    m = Ship(); turn(m, (0, .0, 0), (0, 1, 0), [(0, .26, GREY, METAL), (.05, .26, GREY, METAL), (.07, .19, GREY, METAL), (.4, .17, WHITE, PAINT), (6.4, .10, WHITE, PAINT), (6.45, .13, DARK, METAL), (6.6, .13, DARK, METAL), (6.65, .09, WHITE, PAINT), (7.2, .08, WHITE, PAINT), (7.2, 0, WHITE, PAINT)], 20)
    for i in range(6): a = tau * i / 6; box(m, (cos(a) * .22, .08, sin(a) * .22), (.05, .07, .05), STEEL, METAL, I3, .01)
    box(m, (.17, 1.2, 0), (.06, .5, .16), GREY, METAL, I3, .02)
    pipe(m, [(0, 6.9, 0), (-.1, 7.6, 0), (-.7, 8.05, 0), (-1.7, 8.2, 0), (-2.9, 8.2, 0)], .06, WHITE, PAINT, 8, 5); pipe(m, [(0, 6.5, 0), (-.5, 7.4, 0), (-1.3, 8.12, 0)], .03, GREY, METAL, 6, 4)
    for x in (-1.75, -2.7):
        box(m, (x, 8.12, 0), (.8, .1, .42), GREY, METAL, I3, .04); box(m, (x, 8.05, 0), (.7, .05, .34), ICE, GLOW, I3, .02)
        for i in range(7): box(m, (x - .3 + i * .1, 8.2, 0), (.025, .09, .36), GREY, METAL, I3, .008)
    turn(m, (0, 7.15, 0), (0, 1, 0), [(0, .05, hexc('ff4030'), GLOW), (.1, .05, hexc('ff4030'), GLOW), (.14, 0, hexc('ff4030'), GLOW)], 10)
    return m

def barrier():
    """8 m of road barrier; -X is the road side. Profiled concrete with a steel rub rail, a light line under a hood, and a cable tray behind."""
    m = Ship(); L = 3.99; m.part(); S = [(-.42, -.55), (-.42, -.28), (-.3, -.12), (-.2, .62), (-.12, .72), (.14, .72), (.22, .62), (.3, -.55)]
    per = [0.]; [per.append(per[-1] + hypot(b[0] - a[0], b[1] - a[1])) for a, b in zip(S, S[1:])]
    for i in range(len(S) - 1): a, b = S[i], S[i + 1]; m.f(*(m.v(p, hexc('8b8984'), CONC, t) for p, t in (((*a, -L), (-L, per[i])), ((*a, L), (L, per[i])), ((*b, L), (L, per[i + 1])), ((*b, -L), (-L, per[i + 1])))))
    for s in (-1, 1): ids = [m.v((x, y, s * L), hexc('6f6d69'), CONC, (x, y)) for x, y in S]; m.f(*(ids if s > 0 else ids[::-1]))
    box(m, (-.31, .28, 0), (.1, .2, 7.9), STEEL, METAL, I3, .035); box(m, (0, .9, 0), (.5, .07, 7.96), DARK, METAL, I3, .025); box(m, (-.02, .815, 0), (.3, .1, 7.7), CYAN, GLOW, I3, .03)
    for z in (-3, -1, 1, 3): box(m, (-.26, .28, z), (.1, .3, .16), GREY, METAL, I3, .02); box(m, (.06, .8, z), (.36, .17, .1), GREY, METAL, I3, .02)
    box(m, (.42, .2, 0), (.24, .06, 7.96), GREY, METAL, I3, .02); [tube(m, (.36 + k * .07, .28, -L), (.36 + k * .07, .28, L), .035, c, RUBBER, 5) for k, c in enumerate((BLACK, RED, BLACK))]
    for z in (-3.6, 3.6): box(m, (-.3, .5, z), (.03, .12, .3), AMBER, GLOW, I3, .01)
    return m

def emit(name, m):
    me = bpy.data.meshes.new(name); me.from_pydata([(p.x, -p.z, p.y) for p in m.V], [], m.F)
    me.validate(clean_customdata=False)
    col = me.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER'); uv = me.uv_layers.new(name='UVMap'); u2 = me.uv_layers.new(name='Metres')
    assert len(me.polygons) == len(m.F), (name, len(me.polygons), len(m.F))
    for i, poly in enumerate(me.polygons):
        ids = [me.loops[l].vertex_index for l in poly.loop_indices]; w = m.wrap.get(i, 0.); top = max(m.T[v][0] for v in ids)
        for l, v in zip(poly.loop_indices, ids):
            t = m.T[v]; col.data[l].color_srgb = (*m.C[v], 1.); uv.data[l].uv = m.U[v]; u2.data[l].uv = (t[0] + (w if w and top - t[0] > w * .5 else 0.), t[1])
        poly.use_smooth = True
    me.materials.append(MAT); me.set_sharp_from_angle(angle=.7)
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    wn = ob.modifiers.new('wn', 'WEIGHTED_NORMAL'); wn.keep_sharp = True; wn.weight = 90
    print('TRIS %-10s %d' % (name, sum(len(p.vertices) - 2 for p in me.polygons)))
    return ob

MAT = bpy.data.materials.new('orbit_ship'); MAT.use_nodes = True; nt = MAT.node_tree; bs = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
vc = nt.nodes.new('ShaderNodeVertexColor'); vc.layer_name = 'Col'; nt.links.new(vc.outputs['Color'], bs.inputs['Base Color']); bs.inputs['Roughness'].default_value = .5; MAT.use_backface_culling = True
ALL = {'Beacon': beacon, 'Hoop': hoop, 'Collar': collar, 'Hab': hab, 'RimA': lambda: rim(68., 24, CYAN, 6.4), 'RimB': lambda: rim(133., 40, AMBER, 6.4), 'MastA': lambda: mast(32.2, 64.6), 'MastB': lambda: mast(75.8, 129.6),
       'RaceA': lambda: bearing(30.8, 24, 3.4), 'RaceB': lambda: bearing(74.2, 48, 3.4), 'Pylon': lambda: mast(0., 62.), 'Wing': wing, 'Hall': hall, 'Riser': riser, 'Strap': strap, 'Lamp': lamp, 'Barrier': barrier, 'Hubble': hubble, 'Coil': coil, 'Girder': girder}
only = os.environ.get('ONLY', '').split(',') if os.environ.get('ONLY') else ALL
for name, fn in ALL.items():
    R.seed(name)
    if name in only: emit(name, fn())
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format='GLB', export_yup=True, export_apply=True, export_vertex_color='ACTIVE', export_cameras=False, export_lights=False, export_animations=False)
print('GLB', OUT, os.path.getsize(OUT) // 1024, 'KiB')

if os.environ.get('RENDER'):
    out = os.environ['RENDER']; os.makedirs(out, exist_ok=True); sc = bpy.context.scene
    try: sc.render.engine = 'BLENDER_EEVEE_NEXT'
    except TypeError: sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 1100, 800; sc.world = bpy.data.worlds.new('w'); sc.world.use_nodes = True; sc.world.node_tree.nodes['Background'].inputs[0].default_value = (.25, .3, .4, 1)
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sc.collection.objects.link(sun); sun.rotation_euler = (.9, .2, .8); sun.data.energy = 4
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam; cam.data.clip_end = 2000
    obs = [o for o in sc.objects if o.type == 'MESH']
    for o in obs: o.hide_render = True
    for o in obs:
        o.hide_render = False; bb = [o.matrix_world @ Vector(c) for c in o.bound_box]; c = sum(bb, Vector()) / 8; rr = max((p - c).length for p in bb)
        cam.location = c + Vector((-1.5, -1.2, .35) if o.name in ('Hall', 'Lamp', 'Barrier') else (1.1, -1.5, .7)).normalized() * rr * 2.; cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out, o.name + '.png'); bpy.ops.render.render(write_still=True); o.hide_render = True
