"""STRATA 2062 roadside landmarks -> landmarks.glb (metres, Y-up): radio dish, spinning station and flower tower.

Run from the project root:  blender -b --factory-startup --python tools/landmarks.py
Mesh helpers are those of tools/moon_farm.py, whose head is executed here; living_world.gd places the meshes and
landmark.gdshader draws them. UV.x flags: 0 petal membrane (UV.y runs root to tip), 2 painted steel, 2.2 dish reflector,
2.4 solar cells, 3 lamp, 4 window, 5 lamp in the instance's tint. Env OUT and RENDER work as in moon_farm.py.
"""
import os, sys
os.environ.setdefault('OUT', 'landmarks.glb')
src = open('tools/moon_farm.py').read()
helpers, rest = src.split("LEAF = [", 1)
exec(helpers)
WHITE = hexc('d3d6d6'); PALE = hexc('b4babd'); STEEL = hexc('7c868e'); GUN = hexc('363d45'); CONC = hexc('8b8881'); BLACK = hexc('17191d'); GOLD = hexc('9c7a45'); BRONZE = hexc('5b5a4c')
LAMP = hexc('ffe2b8'); RED = hexc('ff3a28'); CELL = hexc('131d3c'); ORANGE = hexc('b8572a')

def rod(m, a, b, r, col, r2=None, n=8, u=2): cyl(m, a, b, r, r if r2 is None else r2, col, u, n)
def path(m, pts, r, col, n=8, u=2):
    """A round member swept through points; one skin, so bends do not show joints."""
    pts = [Vector(p) for p in pts]; rad = r if isinstance(r, list) else [r] * len(pts); rows = []; x = None
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        x = frame(d)[0] if x is None else (x - d * x.dot(d)).normalized(); y = d.cross(x)
        rows.append([m.v(p + (x * cos(tau * k / n) + y * sin(tau * k / n)) * rad[i], col, u, 0) for k in range(n)])
    for a, b in zip(rows, rows[1:]):
        for k in range(n): m.f(a[k], a[(k + 1) % n], b[(k + 1) % n], b[k])
    m.f(*rows[0][::-1]); m.f(*rows[-1])
def hoop(m, c, ax, R0, r, col, n=48, k=8, u=2):
    """Torus of radius R0 about axis ax."""
    c = Vector(c); ax = Vector(ax).normalized(); x, y = frame(ax); rows = []
    for i in range(n):
        o = x * cos(tau * i / n) + y * sin(tau * i / n)
        rows.append([m.v(c + o * (R0 + r * cos(tau * j / k)) + ax * r * sin(tau * j / k), col, u, 0) for j in range(k)])
    for i in range(n):
        for j in range(k): m.f(rows[i][j], rows[(i + 1) % n][j], rows[(i + 1) % n][(j + 1) % k], rows[i][(j + 1) % k])
def move(m, first, M):
    for i in range(first, len(m.V)): m.V[i] = M @ m.V[i]

def dish():
    """24 m Cassegrain dish on an elevation yoke and azimuth deck, over a 50 m concrete column. Looks along +Z, tipped up."""
    m = Mesh(); z = lambda r: r * r * .025
    for back in (0, 1):                                                       # reflector skin, front and back
        rows = [[m.v((cos(tau * i / 72) * r, sin(tau * i / 72) * r, z(r) - .16 * back), PALE if back else WHITE, 2 if back else 2.2, 0) for i in range(72)] for r in (1.2, 2.6, 4, 5.4, 6.8, 8.2, 9.6, 11, 12.2)]
        for a, b in zip(rows, rows[1:]):
            for i in range(72): q = (a[i], a[(i + 1) % 72], b[(i + 1) % 72], b[i]); m.f(*(q[::-1] if back else q))
    hoop(m, (0, 0, z(12.2) - .08), (0, 0, 1), 12.22, .13, WHITE, 72)
    for i in range(24):                                                       # ribs behind the skin
        a = tau * i / 24; e = Vector((cos(a), sin(a), 0)); f = Vector((0, 0, 1))
        spine = [e * 2.6 - f * 2.4, e * 5.2 - f * 1.45, e * 8.4 + f * .35, e * 12. + f * 3.3]
        path(m, spine, .085, STEEL, 6)
        for r, zz in ((4., -1.9), (6., -1.05), (8.4, .35), (10.3, 1.8)):
            rod(m, e * r + f * zz, e * r + f * (z(r) - .16), .05, STEEL, n=5); rod(m, e * r + f * zz, e * (r + 1.5) + f * (z(r + 1.5) - .16), .045, STEEL, n=5)
    for r, zz in ((4., -1.9), (6., -1.05), (8.4, .35), (10.3, 1.8)): hoop(m, (0, 0, zz), (0, 0, 1), r, .06, STEEL, 48, 6)
    rod(m, (0, 0, -3.2), (0, 0, .15), 2.7, PALE); hoop(m, (0, 0, -.1), (0, 0, 1), 2.7, .16, GUN)
    rod(m, (0, 0, .1), (0, 0, 3.4), 1.25, WHITE, .8); rod(m, (0, 0, 3.4), (0, 0, 4.4), .8, PALE, .42); rod(m, (0, 0, 4.4), (0, 0, 4.5), .36, BLACK)
    for k in range(4):                                                        # quadrupod and subreflector
        a = tau * k / 4 + pi / 4; e = Vector((cos(a), sin(a), 0)); s = Vector((-sin(a), cos(a), 0)); f = Vector((0, 0, 1)); A = e * 8. + f * z(8.); B = e * .95 + f * 10.1
        for o in (-1, 1): rod(m, A + s * o * .34, B + s * o * .12, .085, WHITE, .06)
        rod(m, A + f * .1 - e * .5, B - f * .5, .07, WHITE, .05)
        for t in (.12, .24, .36, .48, .6, .72, .84):
            p = A.lerp(B, t); w = .34 - .22 * t; rod(m, p - s * w, p + s * w, .035, WHITE, n=5)
    rod(m, (0, 0, 10.), (0, 0, 10.7), .95, PALE, .7); rod(m, (0, 0, 9.75), (0, 0, 10.), 1.05, WHITE, 1.45); ball(m, (0, 0, 9.78), 1.05, WHITE, 2, 28, 8)
    rod(m, (0, 0, 10.7), (0, 0, 11.3), .05, STEEL); ball(m, (0, 0, 11.4), .16, RED, 3, 10, 6)
    for k in (0, 1): ball(m, (cos(pi * k) * 12.3, 0, z(12.2) + .2), .17, RED, 3, 10, 6)
    P = Vector((0, 0, -3.2)); el = -.42                                        # the whole reflector tips about the elevation axis
    move(m, 0, Matrix.Translation(P) @ Matrix.Rotation(el, 4, 'X') @ Matrix.Translation(-P))
    for x in (-1.1, 1.1):                                                     # elevation wheel sectors with counterweights
        arc = [(x, P.y + sin(pi * .62 + pi * .92 * i / 28) * 5.4, P.z + cos(pi * .62 + pi * .92 * i / 28) * 5.4) for i in range(29)]
        path(m, arc, .2, STEEL, 8)
        for i in range(0, 29, 4): rod(m, (x, P.y, P.z), arc[i], .1, STEEL, n=6)
    for i in range(9): t = pi * .74 + pi * .42 * i / 8; box(m, (0, P.y + sin(t) * 5.3, P.z + cos(t) * 5.3), (3.1, .95, 1.5), GUN)
    rod(m, (-4.7, P.y, P.z), (4.7, P.y, P.z), .55, STEEL)
    for s in (-1, 1):                                                         # yoke
        rod(m, (s * 3.5, P.y, P.z), (s * 4.9, P.y, P.z), 1.15, PALE); rod(m, (s * 4.9, P.y, P.z), (s * 5.05, P.y, P.z), .8, GUN)
        for dz in (-1, 1): path(m, [(s * 4.2, P.y - .5, P.z + dz * .4), (s * 4.2, -5.2, P.z + dz * 1.8), (s * 3.9, -11.2, P.z + dz * 3.)], [.5, .55, .7], WHITE, 14)
        for y, w in ((-4., 1.45), (-7., 2.1), (-9.6, 2.6)): rod(m, (s * 4.15, y, P.z - w), (s * 4.15, y, P.z + w), .22, WHITE)
        rod(m, (s * 4.15, -4., P.z - 1.4), (s * 4.1, -7., P.z + 2.1), .16, PALE); rod(m, (s * 4.1, -7., P.z - 2.1), (s * 4., -9.6, P.z + 2.6), .16, PALE)
    c = Vector((0, 0, P.z))                                                    # azimuth deck
    rod(m, c + Vector((0, -11.8, 0)), c + Vector((0, -11., 0)), 5.1, PALE); hoop(m, c + Vector((0, -11.95, 0)), (0, 1, 0), 4.6, .2, GUN, 64)
    rod(m, c + Vector((0, -13.4, 0)), c + Vector((0, -12., 0)), 3.1, CONC, 5.); box(m, c + Vector((0, -9.7, 1.2)), (3.6, 2.5, 3.2), WHITE); box(m, c + Vector((0, -9.5, 2.83)), (2.6, .9, .06), LAMP, 4)
    for x in (-1.9, 1.9): box(m, c + Vector((x, -10.4, -2.2)), (1.3, 1.1, 1.8), GUN)
    for y in (-10.45, -9.95): hoop(m, c + Vector((0, y, 0)), (0, 1, 0), 5., .03, GOLD, 64, 5)
    for i in range(32): a = tau * i / 32; e = Vector((cos(a) * 5., 0, sin(a) * 5.)); rod(m, c + e + Vector((0, -11, 0)), c + e + Vector((0, -9.95, 0)), .03, GOLD, n=5)
    for i in range(8): a = tau * i / 8; box(m, c + Vector((cos(a) * 5.12, -11.4, sin(a) * 5.12)), (.12, .22, 1.2), LAMP, 5, 0, -a)
    rod(m, c + Vector((0, -64, 0)), c + Vector((0, -13.4, 0)), 3.3, CONC, 2.7)
    for y in range(-60, -14, 6): r = 2.7 + (-13.4 - y) / 50.6 * .6; hoop(m, c + Vector((0, y, 0)), (0, 1, 0), r, .07, STEEL, 40, 6)
    for x in (-.3, .3): rod(m, c + Vector((x, -64, 3.55)), c + Vector((x, -12, 3.2)), .05, STEEL, n=5)
    for i in range(86): y = -63.5 + i * .6; rod(m, c + Vector((-.3, y, 3.55 + (y + 64) * -.0067)), c + Vector((.3, y, 3.55 + (y + 64) * -.0067)), .025, STEEL, n=4)
    return m

def wheel():
    """Spinning station, 27 m across, axis Z: twelve pressure modules on a rim, spokes, a docking hub and solar petals."""
    m = Mesh(); R0 = 12.; at = lambda a, r, z=0: Vector((cos(a) * r, sin(a) * r, z))
    for i in range(12):
        a = tau * i / 12; h = tau / 24 * .84
        P = [at(a + h * k / 4, R0) for k in range(-4, 5)]
        path(m, P, [1.05, 1.32, 1.36, 1.36, 1.36, 1.36, 1.36, 1.32, 1.05], WHITE if i % 3 else PALE, 24)
        path(m, [at(a + tau / 24 + s * .05, R0) for s in (-1, 0, 1)], .82, GUN, 20)
        for s in (-1, 1):
            q = at(a + s * h * .9, R0); d = Vector((-sin(a + s * h * .9), cos(a + s * h * .9), 0)); hoop(m, q, d, 1.2, .1, GOLD, 24, 6)
        for k in (-2.4, -1.2, 0, 1.2, 2.4):                                   # portholes towards the hub, tanks outside
            for z in (-.45, .45): q = at(a + h * k / 4, R0 - 1.27, z); d = (at(a, 1)); rod(m, q + d * .1, q - d * .06, .21, GUN, n=12); rod(m, q - d * .06, q - d * .08, .15, LAMP, n=12, u=4)
        for z in (-1.38, 1.38): path(m, [at(a + h * k, R0, z) for k in (-.62, -.3, 0, .3, .62)], .1, LAMP, 8, 5)
        box(m, at(a, R0 + 1.45), (.5, .7, .9), GUN) if i % 2 else None
    for i in range(6):
        a = tau * i / 6 + tau / 24; s = Vector((-sin(a), cos(a), 0)); f = Vector((0, 0, 1))
        rod(m, at(a, 1.8), at(a, R0 - .7), .42, WHITE, n=20)
        for r in range(3, 11, 2): hoop(m, at(a, r), at(a, 1), .44, .05, GUN, 20, 6)
        for o in (s * .8, -s * .8, f * .8, -f * .8): rod(m, at(a, 2.) + o, at(a, 10.9) + o, .05, STEEL, n=6)
        for k in range(8):
            r0, r1 = 2. + k * 1.11, 3.11 + k * 1.11; L = (s * .8, f * .8, -s * .8, -f * .8)
            for j in range(4): rod(m, at(a, r0) + L[(j + k) % 4], at(a, r1) + L[(j + k + 1) % 4], .03, STEEL, n=4)
        b = a + tau / 12                                                      # solar petals, framed
        for g in range(4):
            r0, r1 = 3.4 + g * 1.6, 4.92 + g * 1.6; w0, w1 = r0 * .36, r1 * .36; d = at(b, 1); s2 = Vector((-sin(b), cos(b), 0))
            C = [d * r0 - s2 * w0, d * r0 + s2 * w0, d * r1 + s2 * w1, d * r1 - s2 * w1]
            for z in (-.03, .03): q = [m.v(p + f * z, CELL, 2.4, 0) for p in C]; m.f(*(q if z > 0 else q[::-1]))
            for p, q in zip(C, C[1:] + C[:1]): rod(m, p, q, .055, GOLD, n=6)
        rod(m, at(b, 2.), at(b, 9.9), .09, GOLD)
    for s in (-1, 1):                                                         # hub
        rod(m, (0, 0, 0), (0, 0, s * 2.4), 2.15, WHITE); rod(m, (0, 0, s * 2.4), (0, 0, s * 3.4), 2.15, PALE, 1.2); rod(m, (0, 0, s * 3.4), (0, 0, s * 4.6), 1., WHITE); rod(m, (0, 0, s * 4.6), (0, 0, s * 4.9), 1.2, GUN)
        hoop(m, (0, 0, s * 4.95), (0, 0, 1), 1., .1, LAMP, 32, 6, 5); hoop(m, (0, 0, s * 2.3), (0, 0, 1), 2.18, .12, GOLD); hoop(m, (0, 0, s * 1.3), (0, 0, 1), 2.16, .07, GUN)
        for i in range(12): a = tau * i / 12; box(m, at(a, 2.16, s * 1.8), (.1, .42, .5), LAMP, 4) if i % 3 == 0 else None
        rod(m, (.8, .5, s * 4.6), (.8, .5, s * 7.5), .05, STEEL, .02, 6); ball(m, (.8, .5, s * 7.5), .12, RED, 3, 8, 6)
    return m

def bloom():
    """Flower tower: twelve open and twelve standing petals of ribbed membrane over a basket stem that flares to hold them."""
    m = Mesh(); up = Vector((0, 1, 0))
    def petal(a, L, H, W, z0, curl, rib):
        e = Vector((cos(a), 0, sin(a))); s = Vector((-sin(a), 0, cos(a))); NA, NB = 14, 8
        def at(t, v):                                                         # t root to tip, v -1..1 across: cupped, tip rolling over
            r = 1.5 + L * t; y = z0 + H * sin(t * curl) ; w = W * sin(pi * min(1, .1 + .9 * t) ** .85) ** .7 if t < 1 else 0
            return e * r + up * (y + .28 * w * v * v) + s * w * v
        for lift in (0, -.07):
            rows = [[m.v(at(i / NA, -1 + 2 * j / NB) + up * lift, tuple(x * (.62 + .38 * i / NA) for x in (1, 1, 1)), 0, i / NA) for j in range(NB + 1)] for i in range(NA + 1)]
            for p, q in zip(rows, rows[1:]):
                for j in range(NB): k = (p[j], p[j + 1], q[j + 1], q[j]); m.f(*(k if lift else k[::-1]))
        path(m, [at(i / NA, 0) - up * .1 for i in range(NA + 1)], [.17 * (1 - .75 * i / NA) for i in range(NA + 1)], rib)
        for v in (-1, 1):
            path(m, [at(i / NA, v) for i in range(NA + 1)], .05, rib, 6)
            for i in range(2, NA - 1, 2): path(m, [at(i / NA + .11 * (k / 5) ** 1.5, v * k / 5) - up * .035 for k in range(6)], [.075 - .006 * k for k in range(6)], rib, 4)
    for i in range(12): petal(tau * i / 12, 8.6, 3.1, 1.95, 0., 2.45, BRONZE)
    for i in range(12): petal(tau * (i + .5) / 12, 4.6, 6.2, 1.25, .5, 1.75, GOLD)
    for i in range(18):                                                       # stamens with lamps
        a = i * 2.4; r = .25 + .1 * i ** .5; h = 5.2 + 1.7 * sin(i * 1.9); path(m, [(cos(a) * r * (1 + 3.2 * t * t), .4 + h * t, sin(a) * r * (1 + 3.2 * t * t)) for t in (0, .25, .5, .75, 1.)], [.06, .055, .05, .04, .035], GOLD, 6)
        ball(m, (cos(a) * r * 4.2, .4 + h, sin(a) * r * 4.2), .15, LAMP, 5, 10, 6)
    rad = lambda y: 1.05 + 1.6 * max(0., (y + 13) / 13) ** 2.2 + 1.5 * max(0., (-34 - y) / 44) ** 1.6
    ys = [-78, -70, -62, -54, -46, -38, -30, -22, -16, -12, -9, -6, -4, -2, -.6, .3]
    path(m, [(0, y, 0) for y in ys], [rad(y) * .62 for y in ys], GUN, 28)
    fine = [-78 + 78.4 * i / 36 for i in range(37)]
    for i in range(16):
        for s in (-1, 1): path(m, [(cos(tau * i / 16 + s * y * .021) * rad(y), y, sin(tau * i / 16 + s * y * .021) * rad(y)) for y in fine], .085, BRONZE, 6)
    for y in list(range(-75, -12, 6)) + [-10, -7, -4.4, -2.2]: hoop(m, (0, y, 0), up, rad(y), .07, BRONZE, 36, 6)
    hoop(m, (0, .1, 0), up, 2.5, .2, GOLD, 48); hoop(m, (0, -13.4, 0), up, 1.1, .14, GOLD, 40)
    for i in range(8): a = tau * i / 8; ball(m, (cos(a) * 2.62, -.35, sin(a) * 2.62), .13, LAMP, 5, 10, 6)
    return m

LAND = material('landmark')
for name, fn in {'dish': dish, 'wheel': wheel, 'bloom': bloom}.items(): emit(name, fn(), LAND)
exec(rest[rest.index("os.makedirs(os.path.dirname("):])
