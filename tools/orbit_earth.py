"""Build the two equirectangular orbit maps with python3 tools/orbit_earth.py.

The surface and the weather / ocean / settlement masks are separate to allow
cloud shadows, ocean glint and night-side illumination in the sky shader.
"""
from pathlib import Path
import struct
import zlib

import numpy as np
from continents import LAND

OUT = Path(__file__).resolve().parents[1] / 'surfaces'
W, H = 4096, 2048
rng = np.random.default_rng(2062)


def png(name, rgb):
    def chunk(kind, data):
        return (struct.pack('>I', len(data)) + kind + data +
                struct.pack('>I', zlib.crc32(kind + data)))

    header = struct.pack('>IIBBBBB', W, H, 8, 2, 0, 0, 0)
    rows = b''.join(b'\0' + row.tobytes() for row in rgb)
    (OUT / name).write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', header)
                             + chunk(b'IDAT', zlib.compress(rows)) + chunk(b'IEND', b''))


def clamp(a):
    return np.clip(a, 0, 1)


def mix(a, b, t):
    return a + (b - a) * t


def field(x, y, first, count, seed, gain=.58):
    # Periodic lattice with a different phase for each octave.
    result = 0
    for i in range(count):
        scale = first << i
        ran = np.random.default_rng(seed + i)
        grid = ran.random((min(scale, 512), min(scale, 512)), dtype=np.float32)
        xx, yy = x * scale, y * scale
        ix, iy = np.floor(xx).astype('i'), np.floor(yy).astype('i')
        a, b = xx - ix, yy - iy
        a, b = a*a*(3-2*a), b*b*(3-2*b)
        m = len(grid) - 1
        lo = mix(grid[iy&m, ix&m], grid[iy&m, (ix+1)&m], a)
        hi = mix(grid[(iy+1)&m, ix&m], grid[(iy+1)&m, (ix+1)&m], a)
        result += (mix(lo, hi, b) - .5) * gain**i
    return result


def weather(x, y):
    # Shear the high cirrus along latitude bands before winding the storm arms.
    dx = field(x, y, 16, 5, 120)
    dy = field(x, y, 32, 5, 140)
    u, v = x + .017*dx, y + .009*dy + .009*np.sin(32*x+12*y)
    eye, cyclone = 1., 0.
    for i, (cx, cy) in enumerate([(0.12,.17),(.29,.29),(.415,.22),(.49,.34),
                                   (.60,.13),(.725,.21),(.87,.32),(.95,.17)]):
        rx, ry = u-cx, v-cy
        d = np.hypot(rx, ry)
        angle = (1 if i%2 else -1)*5.8*np.exp(-d/.033)
        u, v = (cx+rx*np.cos(angle)-ry*np.sin(angle),
                cy+ry*np.cos(angle)+rx*np.sin(angle))
        cyclone += .36*np.exp(-d/.024)+.29*np.exp(-((d-.009)/.005)**2)
        eye *= clamp((d-.002)/.005)
    base = field(u, v*1.5, 32, 7, 190, .69)
    fibres = field(u, v*4, 64, 5, 240, .67)
    return clamp(.24 + base*.72 + fibres*.34 + cyclone - .25*dx)**1.45 * eye


def surface(x, y):
    n = field(x, y, 32, 7, 8, .66)
    lon = (x-.5)*360 + n*4.
    lat = 90-y*360 + field(x, y, 32, 7, 23, .68)*3.
    land = lat < -69
    for poly in LAND:
        if max(p[1] for p in poly)<lat.min() or min(p[1] for p in poly)>lat.max():
            continue
        inside = np.zeros_like(land)
        for (x1,y1), (x2,y2) in zip(poly, poly[1:]+poly[:1]):
            if y1 != y2:
                inside ^= ((y1>lat)!=(y2>lat)) & (lon < x1+(lat-y1)*(x2-x1)/(y2-y1))
        land |= inside
    for radius in (2, 5, 12, 25):
        if radius == 2:
            coast = land.astype('f')
        coast = sum(np.roll(coast, i, axis=a) for i in (-radius,0,radius) for a in (0,1))/6
    ridges = 1-abs(field(x+.009*n, y, 64, 6, 50, .67))
    slope = np.gradient(ridges, axis=0)+np.gradient(ridges, axis=1)
    dry = clamp(1.16-abs(abs(lat)-24)/11 + n*.64)
    ice = clamp((abs(lat)-65)/10 + ridges*.52)
    green = mix(np.array([.12,.2,.085]), np.array([.34,.3,.17]), clamp(.5+field(x, y, 48, 7, 61, .7)*1.6)[...,None])
    earth = mix(green, np.array([.7,.53,.34]), dry[...,None])
    earth = mix(earth, np.array([.9,.95,.99]), ice[...,None])
    earth *= (.8+.28*n+.16*ridges+.65*slope)[...,None]
    ocean = np.array([.012,.06,.17]) + coast[...,None]**1.6*np.array([.03,.24,.24])
    surface = np.where(land[...,None],earth,ocean)
    # Dense coastal strings and small clusters connected by branching lights.
    density = field(x,y,64,5,80,.66)
    roads = clamp(1-abs(field(x,y,128,4,92)) * 15)
    hubs = clamp((density+.25-coast*.36)*2.7)
    lights = hubs*(roads*.62+rng.random(x.shape)**5+.12)*land*(1-ice)
    return surface, np.stack([weather(x,y), ~land, clamp(lights)],axis=-1)


if __name__ == '__main__':
    albedo = np.empty((H,W,3), np.uint8)
    layers = np.empty_like(albedo)
    for start in range(0,H,128):
        yy, xx = np.mgrid[start-48:start+176, :W]
        colour, masks = surface((xx+.5)/W, (yy+.5)/W)
        albedo[start:start+128] = clamp(colour[48:-48])*255
        layers[start:start+128] = clamp(masks[48:-48])*255
    png('orbit_earth.png', albedo)
    png('orbit_weather.png', layers)
