"""STRATA 2062 orbit launch complex -> orbit/orbit_kit.glb (metres, Y-up, origin on the apron at y = 0).

Run from the project root:  blender -b --factory-startup --python tools/orbit_kit.py
Mesh helpers, vertex-colour and part-flag conventions are those of tools/moon_farm.py, whose head is executed here;
moon_crop.gdshader draws both kits. Env OUT and RENDER work the same way.
"""
import os, sys
os.environ.setdefault('OUT', 'orbit/orbit_kit.glb')
src = open('tools/moon_farm.py').read()
helpers, rest = src.split("LEAF = [", 1)
exec(helpers)
CONC = hexc('85827c'); CONC_D = hexc('5a5a5a'); WHITE = hexc('c9cac8'); STEEL = hexc('7d868e'); GUN = hexc('343a42'); RED = hexc('b0402a'); BLACK = hexc('16181c'); YEL = hexc('c8962a')
LAMP = hexc('ffe0b0'); FROST = hexc('dfe6ea')

def lattice(m, x, z, w, y0, y1, bay, col, r=.32, rb=.16):
    P = [(x + sx * w / 2, z + sz * w / 2) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for px, pz in P: cyl(m, (px, y0, pz), (px, y1, pz), r, r, col, 2, 6, 0, False)
    n = round((y1 - y0) / bay)
    for i in range(n):
        a = y0 + (y1 - y0) * i / n; b = y0 + (y1 - y0) * (i + 1) / n
        for k in range(4):
            p, q = P[k], P[(k + 1) % 4]
            cyl(m, (p[0], b, p[1]), (q[0], b, q[1]), rb, rb, col, 2, 4, 0, False)
            s, e = (p, q) if (i + k) % 2 else (q, p); cyl(m, (s[0], a, s[1]), (e[0], b, e[1]), rb * .8, rb * .8, col, 2, 4, 0, False)

def lathe(m, x, z, prof, n=28):
    """Surface of revolution from (y, radius, colour) stations; each band keeps the colour of its lower station."""
    for (y0, r0, c), (y1, r1, _) in zip(prof, prof[1:]): cyl(m, (x, y0, z), (x, y1, z), r0, r1, c, 2, n, 0, False)

def bells(m, x, z, y, r, n, R0):
    for k in range(n):
        a = tau * k / n; c = Vector((x + cos(a) * R0, y, z + sin(a) * R0)) if n > 1 else Vector((x, y, z))
        cyl(m, c, c - Vector((0, r * 1.5, 0)), r * .45, r, BLACK, 2, 12, 0, False); cyl(m, c - Vector((0, r * .2, 0)), c - Vector((0, r * .5, 0)), r * .62, r * .66, STEEL, 2, 12, 0, False)

def rocket():
    """112 m heavy lifter, base of the bells at y = 0: tiled windward side, scorched skirts, two strap-on boosters."""
    m = Mesh()
    lathe(m, 0, 0, [(4, 6.4, BLACK), (9, 6., hexc('55534f')), (14, 6., hexc('a09c94')), (22, 6., WHITE), (44, 6., GUN), (47, 6., WHITE), (61, 6., BLACK), (66, 6., WHITE), (88, 6., STEEL), (89, 6., WHITE), (94, 5.7, WHITE), (100, 4.6, WHITE), (105, 3.1, WHITE), (109, 1.6, GUN), (112, .3, GUN), (113, .05, GUN)], 36)
    bells(m, 0, 0, 4.2, 1.7, 6, 3.7); bells(m, 0, 0, 4.2, 1.7, 1, 0)
    for z in (-9.4, 9.4):
        lathe(m, 0, z, [(3, 3.4, BLACK), (8, 3.2, hexc('6d6962')), (13, 3.2, WHITE), (30, 3.2, RED), (33, 3.2, WHITE), (54, 3.2, GUN), (56, 3.2, WHITE), (59, 2.7, WHITE), (63, 1.7, WHITE), (66, .4, RED)], 24)
        bells(m, 0, z, 3.2, 1.3, 3, 1.5)
        for y in (12, 50): box(m, (0, y, z * .68), (1., 1.2, 2.4), GUN)
        for x in (-3.4, 3.4): box(m, (x, 7, z), (1.6, 8, .3), GUN)
        cyl(m, (3.3, 10, z), (3.3, 52, z), .22, .22, STEEL, 2, 5, 0, False)
    for y in range(18, 88, 5): cyl(m, (0, y, 0), (0, y + .18, 0), 6.05, 6.05, STEEL, 2, 36, 0, False)
    for a in (.5, 2.1, 3.7, 5.3): cyl(m, (cos(a) * 6.15, 10, sin(a) * 6.15), (cos(a) * 6.15, 86, sin(a) * 6.15), .28, .28, STEEL, 2, 5, 0, False)
    for k in range(4):
        a = pi / 4 + tau * k / 4; box(m, (cos(a) * 7.4, 84, sin(a) * 7.4), (2.8, 3.4, .5), GUN, 2, 0, -a)
        box(m, (cos(a) * 5.5, 97, sin(a) * 5.5), (2.2, 6, .4), WHITE, 2, 0, -a)
    return m

def launch_tower():
    """Service tower for a rocket standing at x = 0: 138 m lattice at x = 24 with floors, lift, cable arms and floodlights,
    over a raised pad with a flame trench, deluge towers and lightning masts."""
    m = Mesh(); x = 24.
    for z in (-26, 26): box(m, (4, 5., z), (72, 12, 30), CONC)
    for s in (-1, 1): quad(m, (-32, -1, s * 11), (40, -1, s * 11), (40, 11, s * 11), (-32, 11, s * 11), hexc('3b332d'), 2)
    box(m, (0, .2, 0), (70, .5, 21), hexc('2a2522')); box(m, (0, 11.1, 0), (15, .5, 24), GUN)
    for z in (-41, 41):
        for i in range(12): box(m, (-26 + i * 5.4, 11.06, z), (2.7, .1, .9), YEL)
    for sx, sz in ((-7, -15), (-7, 15), (7, -15), (7, 15)): box(m, (sx, 12.2, sz), (3., 3., 4.), GUN)
    lattice(m, x, 0, 11., 11, 132, 8.5, RED, .55, .24)
    lattice(m, x + 9.5, 0, 5., 11, 128, 6., STEEL, .24, .12)
    for i in range(14):
        y = 19.5 + i * 8.5; box(m, (x, y, 0), (13.6, .35, 13.6), GUN); box(m, (x - 6.7, y + 1.1, 0), (.1, .1, 13.4), YEL); box(m, (x, y - .3, 6.4), (10, .1, .3), LAMP, 3)
        for z in (-6.7, 6.7): box(m, (x, y + 1.1, z), (13.4, .1, .1), YEL)
        if i % 3 == 1: box(m, (x + 2, y + 1.7, -2), (6, 3, 5), WHITE); box(m, (x - 1.05, y + 1.8, -2), (.1, 1.2, 4), LAMP, 4)
    for y in (46, 72, 88):                                                    # cable arms, tip short of the hull
        for z in (-1.1, 1.1):
            cyl(m, (x - 5, y, z), (7, y, z), .22, .22, WHITE, 2, 5); cyl(m, (x - 5, y + 2.6, z), (7, y + 1.6, z), .18, .18, WHITE, 2, 5)
            for i in range(5): cyl(m, (x - 5 - i * 2.3, y, z), (x - 7.3 - i * 2.3, y + 2.2, z), .1, .1, WHITE, 2, 4, 0, False)
        for k in range(3): tube_sag(m, Vector((x - 5, y - .6, (k - 1) * .6)), Vector((6.6, y - 2.5, (k - 1) * .6)), 2.6, .17, BLACK)
        box(m, (7.3, y + .6, 0), (1.3, 3.4, 3.2), GUN)
    box(m, (x - 12, 102.5, 0), (15, .5, 2.8), WHITE); box(m, (x - 12, 105.4, 0), (15, .3, 2.8), WHITE)      # crew arm
    for z in (-1.4, 1.4): box(m, (x - 12, 104, z), (15, 1.2, .08), LAMP, 4)
    box(m, (8.2, 104, 0), (3.6, 4, 4), WHITE)
    lattice(m, x, 0, 4., 132, 146, 4.6, RED, .24, .12); cyl(m, (x, 146, 0), (x, 164, 0), .3, .06, STEEL, 2, 6); ball(m, (x, 164, 0), .8, hexc('ff4030'), 3, 8, 5)
    box(m, (x - 6, 134, 0), (30, 2., 2.4), RED); box(m, (x + 9, 134, 0), (5, 4, 4), CONC_D); cyl(m, (x - 19, 133, 0), (x - 19, 124, 0), .06, .06, BLACK, 2, 4)
    for sx, sz in ((-46, -46), (-46, 46), (52, -46), (52, 46)):              # lightning masts with floodlight heads
        lattice(m, sx, sz, 3.4, 0, 74, 6., STEEL, .2, .1); cyl(m, (sx, 74, sz), (sx, 96, sz), .35, .08, WHITE, 2, 6)
        d = Vector((-sx, 0, -sz)).normalized()
        for k in range(6): box(m, Vector((sx, 60 + (k // 3) * 3, sz)) + d * 2.2 + Vector((d.z, 0, -d.x)) * ((k % 3) - 1) * 2.4, (2., 2., .5), LAMP, 3, 0, atan2(d.x, d.z))
    for z in (-34, 34):                                                       # deluge tanks
        for a in range(6): cyl(m, (40 + cos(tau * a / 6) * 5, 0, z + sin(tau * a / 6) * 5), (40 + cos(tau * a / 6) * 4, 34, z + sin(tau * a / 6) * 4), .45, .4, STEEL, 2, 6)
        ball(m, (40, 41, z), 8.4, WHITE, 2, 20, 12, 0, .95); cyl(m, (40, 34, z), (40, 1, z), 1.1, 1.1, STEEL, 2, 10); tube_run(m, [(40, 3, z), (20, 3, z * .8), (9, 9, z * .45)], .9, STEEL)
    return m

def tube_run(m, pts, r, col, n=8):
    for a, b in zip(pts, pts[1:]): cyl(m, a, b, r, r, col, 2, n, 0, False); ball(m, b, r * 1.02, col, 2, n, 4)

def tube_sag(m, a, b, sag, r, col):
    p = [a.lerp(b, i / 6) - Vector((0, sag * 4 * (i / 6) * (1 - i / 6), 0)) for i in range(7)]
    for q, s in zip(p, p[1:]): cyl(m, q, s, r, r, col, 2, 5, 0, False)

def tank_farm():
    """Cryogenic farm, 96 x 60 m: two spheres, three vertical vessels, one horizontal bullet row, pipe racks and a flare."""
    m = Mesh(); box(m, (0, .3, 0), (96, .6, 60), CONC_D)
    for x in (-34, -8):
        for a in range(10): b = tau * a / 10; cyl(m, (x + cos(b) * 9.6, 0, 10 + sin(b) * 9.6), (x + cos(b) * 9.6, 17, 10 + sin(b) * 9.6), .5, .5, WHITE, 2, 6)
        ball(m, (x, 19, 10), 11, WHITE, 2, 28, 18); cyl(m, (x, 18.6, 10), (x, 19.4, 10), 11.1, 11.1, RED, 2, 28, 0, False); cyl(m, (x, 29.6, 10), (x, 31, 10), 3., 3., STEEL, 2, 14)
    for i, (x, h, r) in enumerate(((16, 46, 6), (31, 38, 6), (43, 52, 4))):
        lathe(m, x, 12, [(0, r + .5, CONC), (2, r, WHITE), (h * .3, r, FROST), (h * .42, r, WHITE), (h - 6, r, RED), (h - 4.4, r, WHITE), (h, r, WHITE), (h + r * .4, r * .8, WHITE), (h + r * .62, r * .1, STEEL)], 26)
        for y in range(6, int(h), 6): cyl(m, (x, y, 12), (x, y + .25, 12), r + .12, r + .12, STEEL, 2, 26, 0, False)
        for s in (-.5, .5): cyl(m, (x + s, 1, 11.6 - r), (x + s, h + 1, 11.6 - r), .07, .07, YEL, 2, 4, 0, False)
        for y in range(2, int(h), 1): box(m, (x, y, 11.6 - r), (1., .06, .06), YEL)
        cyl(m, (x, h, 12), (x, h + .3, 12), r + 1.3, r + 1.3, GUN, 2, 26); cyl(m, (x, h + 1.4, 12), (x, h + 1.5, 12), r + 1.3, r + 1.3, YEL, 2, 26, 0, False)
        cyl(m, (x + r + .5, 1, 14), (x + r + .5, h + 3, 14), .4, .4, STEEL, 2, 7)
    for k in range(5):
        x = -40 + k * 9; cyl(m, (x, 4, -26), (x, 4, -8), 3., 3., WHITE, 2, 18); ball(m, (x, 4, -26), 3., WHITE, 2, 18, 8); ball(m, (x, 4, -8), 3., WHITE, 2, 18, 8)
        for zz in (-22, -12): box(m, (x, 1.2, zz), (4, 2.4, 1.2), CONC)
    for x in range(-44, 48, 11):                                              # pipe rack along the front
        for z in (-3, 0): box(m, (x, 4, z), (.5, 8, .5), RED)
        for y in (5, 8): box(m, (x, y, -1.5), (.5, .5, 4), RED)
    for k, c in enumerate((WHITE, STEEL, hexc('3d6a86'), YEL, WHITE, STEEL)): cyl(m, (-46, 5.7 + 3 * (k // 3), -2.7 + (k % 3) * 1.2), (46, 5.7 + 3 * (k // 3), -2.7 + (k % 3) * 1.2), .42, .42, c, 2, 8)
    for x, z in ((-34, 0), (-8, 0), (16, 6), (31, 6), (43, 8)): tube_run(m, [(x, 8.7, -1.5), (x, 8.7, z), (x, 2, z + 1)], .5, STEEL)
    lattice(m, 6, -20, 3, 0, 58, 5.8, RED, .22, .1); cyl(m, (6, 0, -20), (6, 62, -20), .6, .5, STEEL, 2, 8)
    for x, z in ((-46, 28), (46, 28), (-46, -28), (46, -28)): cyl(m, (x, 0, z), (x, 24, z), .3, .2, STEEL, 2, 6); box(m, (x, 24, z), (3.4, 1., .6), LAMP, 3)
    return m

def assembly_hall():
    """Vehicle assembly hall, 130 m along z, 84 m deep, 108 m tall; x = -42 faces the road with two tall doors open on lit bays."""
    m = Mesh(); H = 108.; F = -42.
    for z in (-61, 0, 61): box(m, (F + 3, H / 2, z), (6, H, 8 if z else 12), WHITE)
    for z in (-64, 64): box(m, (3, H / 2, z), (84, H, 3), WHITE)
    box(m, (43, H / 2, 0), (4, H, 130), WHITE); box(m, (0, H + 1.5, 0), (90, 3, 134), CONC_D); box(m, (F + 2, 99, 0), (5, 18, 122), WHITE)
    for z in range(-60, 61, 8):
        for s in (-1, 1): box(m, (F - .3, 99, z), (.7, 17, .7), STEEL)
    for sz in (-1, 1):
        for x in range(-36, 42, 9): box(m, (x, H / 2, sz * 66), (1.6, H, 1.4), STEEL)
        z = sz * 31.
        box(m, (12, 45, z), (1, 90, 50), hexc('c8ab84'), 4); box(m, (-14, .5, z), (54, .6, 50), CONC)            # lit back wall, bay floor
        for s in (-1, 1):
            zz = z + s * 25.4; quad(m, (F + 6, 0, zz), (12, 0, zz), (12, 90, zz), (F + 6, 90, zz), hexc('8b7a62'), 4)
        for y in range(12, 90, 13):                                           # work platforms, open in the middle
            for s in (-1, 1):
                box(m, (-10, y, z + s * 17), (36, 1., 15), RED if (y // 13) % 2 else YEL); box(m, (-28.2, y - .8, z + s * 17), (.3, .3, 14), LAMP, 3)
        for k in range(5): box(m, (F - 1.2 - k * .5, 45, z + 25 * sz - k * 1. * sz), (.5, 90 - k, 1.6), STEEL)
        lathe(m, -14, z, [(1, 6, BLACK), (8, 6, WHITE), (30, 6, GUN), (33, 6, WHITE), (52, 6, STEEL), (54, 6, WHITE), (66, 5.4, WHITE)], 28)
        box(m, (-14, 84, z), (4, 3, 48), YEL); cyl(m, (-14, 83, z), (-14, 68, z), .2, .2, BLACK, 2, 4)
        for y in (30, 60): box(m, (F - .2, y, sz * 60.8), (.3, 12, 1.4), hexc('8fd8ff'), 3)
    box(m, (F - .8, 99, 0), (.4, 9, 26), hexc('1d3f78')); box(m, (F - 1.1, 99, 0), (.2, 1.2, 22), WHITE, 3); box(m, (F - 1.1, 96, 0), (.2, .6, 14), hexc('8fd8ff'), 3)
    for k in range(9): box(m, (R.uniform(-30, 34), H + 5, -56 + k * 14), (R.uniform(5, 11), R.uniform(3, 7), 7), jit(STEEL, .1))
    for z in (-60, 60): cyl(m, (-36, H, z), (-36, H + 26, z), .35, .1, RED, 2, 6); ball(m, (-36, H + 26, z), .8, hexc('ff4030'), 3, 8, 5)
    for z in range(-60, 61, 20): box(m, (F - 1, 2.5, z), (.4, 5, 5), GUN); box(m, (F - 1.3, 5.6, z), (.2, .3, 5), LAMP, 3)
    return m

def control():
    """Launch control: a stepped, glazed block 74 m long facing the pads, with dishes on its roof."""
    m = Mesh()
    for f in range(7):
        w = 74 - f * 3.; d = 40 - f * 4.; y = f * 5.4; box(m, (0, y + .5, 0), (d + 3, 1., w + 3), WHITE); box(m, (0, y + 3, 0), (d - 1, 4.6, w - 1), GUN)
        n = int(w / 3)
        for i in range(n):
            z = -w / 2 + (i + .5) * w / n
            for s in (-1, 1):
                if R.random() < .7: box(m, (s * (d / 2 - .4), y + 3.1, z), (.1, 3.6, w / n - .3), jit(LAMP, .25), 4)
                box(m, (s * (d / 2 - .1), y + 3.1, z - w / n / 2), (1., 4.4, .25), STEEL)
    top = 38.
    for z, r in ((-16, 8), (6, 5), (20, 6)):
        cyl(m, (0, top, z), (0, top + r, z), 1.6, 1., STEEL, 2, 10); n = 20; ax = Vector((-.6, .75, .2)).normalized(); x_, y_ = frame(ax); c = Vector((0, top + r + 1, z)); prev = None
        for q in range(6):
            rr = r * q / 5; ring = [m.v(c + ax * (rr * rr / (r * 2.2)) + (x_ * cos(tau * i / n) + y_ * sin(tau * i / n)) * rr, WHITE, 2, 0) for i in range(n)]
            if prev:
                for i in range(n): m.f(prev[i], prev[(i + 1) % n], ring[(i + 1) % n], ring[i])
            prev = ring
        cyl(m, c, c + ax * r * .9, .15, .15, STEEL, 2, 5); ball(m, c + ax * r * .9, .6, RED, 2, 8, 5)
    cyl(m, (0, top, 32), (0, top + 34, 32), .6, .1, RED, 2, 8); ball(m, (0, top + 34, 32), .7, hexc('ff4030'), 3, 8, 5)
    return m

def apron():
    """100 m of quay beside the road, local x 0..190 away from it: sea wall, service roads, stores, trucks, pipes, light masts."""
    m = Mesh(); box(m, (95, -5, 0), (190, 10, 100), CONC); box(m, (-.4, .4, 0), (1.6, 1.8, 100), CONC_D); box(m, (-.5, -1.2, 0), (.3, .5, 100), LAMP, 3)
    for k in range(12): box(m, (-.6, -5, -46 + k * 8.4), (1.2, 10, .9), GUN); box(m, (-1.3, -6.5, -46 + k * 8.4), (.7, 3, 1.6), BLACK)
    flat = lambda x, z, w, d, c: quad(m, (x - w / 2, .06, z - d / 2), (x - w / 2, .06, z + d / 2), (x + w / 2, .06, z + d / 2), (x + w / 2, .06, z - d / 2), c, 2)
    flat(12, 0, 11, 100, hexc('2c2d30')); flat(96, 0, 9, 100, hexc('2c2d30')); flat(54, -40, 74, 8, hexc('2c2d30'))
    for k in range(12):
        z = -46 + k * 8.4; box(m, (12, .1, z), (.25, .04, 3.6), WHITE); box(m, (96, .1, z), (.2, .04, 3.6), YEL)
    for s in (-1, 1): box(m, (12 + s * 5.1, .1, 0), (.18, .04, 100), YEL)
    pal = [hexc(h) for h in ('8a3a28', '2f5570', 'a9a59a', '51684f', 'b0802a', '4a4f55')]
    for g_ in range(5):                                                       # container and spares stacks
        x = R.uniform(24, 84); z = R.uniform(-28, 44)
        for i in range(R.randint(3, 7)):
            c = jit(R.choice(pal), .1); h = 1.35 + 2.65 * (i % 3); px = x + (i // 3) * 2.7; box(m, (px, h, z), (2.44, 2.6, 12.2), c)
            for r_ in range(9): box(m, (px + 1.24, h, z - 5.4 + r_ * 1.35), (.06, 2.3, .2), tuple(v * .7 for v in c))
    for k in range(3):                                                        # workshops
        x = 118 + k * 24; z = R.uniform(-26, 26); h = R.uniform(7, 13); box(m, (x, h / 2, z), (17, h, 28), jit(STEEL, .15)); box(m, (x, h + .3, z), (18, .6, 29), GUN)
        for i in range(6): box(m, (x - 8.6, h * .72, z - 11 + i * 4.4), (.1, 1.2, 3.2), LAMP, 4)
        for i in range(3): box(m, (x + R.uniform(-5, 5), h + 1.4, z - 9 + i * 8), (3, 1.8, 3), WHITE)
    for k in range(4): cyl(m, (20.5 + k * .9, 1.4, -50), (20.5 + k * .9, 1.4, 50), .34, .34, (WHITE, STEEL, hexc('3d6a86'), YEL)[k], 2, 7, 0, False)
    for z in range(-45, 50, 10): box(m, (21.8, .7, z), (4., 1.3, .5), GUN)
    for z in (-30, 20): cyl(m, (18.5, 0, z), (18.5, 17, z), .3, .16, STEEL, 2, 6); box(m, (17.6, 17, z), (2.8, .3, 1.), GUN); box(m, (17.6, 16.8, z), (2.4, .1, .8), LAMP, 3)
    return m

def truck():
    """Tanker, 14 m along z, cab at -z."""
    m = Mesh(); box(m, (0, 1.1, 0), (2.3, .4, 13.6), GUN); box(m, (0, 2., -5.7), (2.5, 2.4, 2.6), YEL); box(m, (0, 2.5, -7.02), (2.2, 1., .08), hexc('16202a')); box(m, (0, 1.2, -7.05), (2., .25, .08), LAMP, 3)
    cyl(m, (0, 2.6, -4), (0, 2.6, 6.6), 1.35, 1.35, WHITE, 2, 16); box(m, (0, 2.6, 2), (2.76, .5, 6), RED); box(m, (0, 1.2, 6.9), (2., .2, .08), hexc('ff3020'), 3)
    for z in (-5.6, -2.8, 3, 4.4, 5.8):
        for x in (-1.1, 1.1): cyl(m, (x - .2, .55, z), (x + .2, .55, z), .55, .55, BLACK, 2, 10)
    box(m, (0, 3.35, -5.7), (1.6, .18, .4), hexc('ffb030'), 3)
    return m

def crawler():
    """Tracked transporter, 42 x 36 m, carrying an upper stage on its mount."""
    m = Mesh(); box(m, (0, 6., 0), (36, 3.4, 40), STEEL); box(m, (0, 8., 0), (38, .5, 42), GUN); box(m, (0, 4., 0), (22, 1.4, 30), RED)
    for x in (-15, 15):
        for z in (-15, 15):
            for s in (-2.2, 2.2):
                box(m, (x + s, 1.7, z), (2.6, 3.2, 12), BLACK)
                for k in range(9): box(m, (x + s, 1.7, z - 5.6 + k * 1.4), (2.8, 3.5, .5), GUN)
            cyl(m, (x, 3, z), (x, 5, z), 2., 2., WHITE, 2, 12)
    for z in (-20.9, 20.9): box(m, (0, 6, z), (30, .4, .2), LAMP, 3)
    lathe(m, 0, 0, [(8.2, 7, GUN), (11, 6, BLACK), (15, 6, WHITE), (34, 6, GUN), (37, 6, WHITE), (50, 5.4, WHITE), (56, 3.6, WHITE), (61, 1.4, RED), (63, .1, RED)], 32)
    for a in range(4): b = tau * a / 4 + .78; cyl(m, (cos(b) * 13, 8, sin(b) * 13), (cos(b) * 6, 24, sin(b) * 6), .4, .4, YEL, 2, 6)
    return m

ORBIT = material('orbit_kit')
objs = {'Rocket': rocket, 'LaunchTower': launch_tower, 'TankFarm': tank_farm, 'AssemblyHall': assembly_hall, 'Control': control,
        'Apron_A': apron, 'Apron_B': apron, 'Truck': truck, 'Crawler': crawler}
for name, fn in objs.items(): emit(name, fn(), ORBIT)
exec(rest[rest.index("os.makedirs(os.path.dirname("):])
