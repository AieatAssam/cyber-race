"""Build the maps of the Earth under the Orbital Relay with python3 tools/orbit_earth.py (NumPy, about 15 minutes).

The course flies from the Atlantic to the Philippines and never sees past the band below, so the maps hold
only that band: 8192 x 2048 at 1/32 degree, 3.5 km on the ground. sky_orbit.gdshader has the same four numbers.
  orbit_earth.png    colour of land and sea with its relief lit from the west, where the sun stands all through the flight
  orbit_weather.png  R cloud, G sea (over 0 mountain to .4 plain on land), B settlement lights
  orbit_detail.png   a tile 9 degrees wide for what lies below their grid: R lit relief, G cloud heads, B mottle
Coasts, rivers, ranges and deserts are placed by hand from memory; streams cut the relief between them.
OUT=dir and SMALL=1 (quarter size) are for trial runs.
"""
from pathlib import Path
import heapq
import os
import struct
import zlib

import numpy as np
from continents import LAND

OUT = Path(os.environ.get('OUT', Path(__file__).resolve().parents[1] / 'surfaces'))
SMALL = 4 if os.environ.get('SMALL') else 1
W, H = 8192 // SMALL, 2048 // SMALL
WEST, NORTH, WIDE, TALL = -56., 38., 256., 64.
f4 = np.float32


def png(name, rgb):
    def chunk(kind, data):
        return (struct.pack('>I', len(data)) + kind + data +
                struct.pack('>I', zlib.crc32(kind + data)))
    h, w, _ = rgb.shape
    header = struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)
    up = np.diff(rgb, axis=0, prepend=np.zeros_like(rgb[:1]))                  # PNG filter 2
    rows = b''.join(b'\2' + row.tobytes() for row in up)
    (OUT / name).write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', header)
                             + chunk(b'IDAT', zlib.compress(rows, 9)) + chunk(b'IEND', b''))


def clamp(a):
    return np.clip(a, 0, 1)


def mix(a, b, t):
    return a + (b - a) * t


def step(a, b, x):
    t = clamp((x - a) / (b - a))
    return t * t * (3 - 2 * t)


def grid(w, h):
    lon = (WEST + (np.arange(w, dtype=f4) + .5) * WIDE / w)[None, :]
    lat = (NORTH - (np.arange(h, dtype=f4) + .5) * TALL / h)[:, None]
    return np.broadcast_to(lon, (h, w)).copy(), np.broadcast_to(lat, (h, w)).copy()


def value(x, y, seed):
    """One octave of smooth lattice noise, 0..1."""
    g = np.random.default_rng(seed).random((512, 512), dtype=f4)
    ix, iy = np.floor(x), np.floor(y)
    a, b = x - ix, y - iy
    ix, iy = ix.astype('i4') & 511, iy.astype('i4') & 511
    a, b = a*a*a*(a*(a*6-15)+10), b*b*b*(b*(b*6-15)+10)
    jx, jy = (ix+1) & 511, (iy+1) & 511
    return mix(mix(g[iy, ix], g[iy, jx], a), mix(g[jy, ix], g[jy, jx], a), b)


def noise(x, y, per, count, seed, gain=.5, ridged=False):
    """Octaves of value(), the first `per` cells to the degree; about -1..1. Each octave is turned against the last."""
    total, amp, norm = 0., 1., 0.
    x, y = x * per, y * per
    for i in range(count):
        v = value(x, y, seed*31 + i)*2 - 1
        total = total + amp * (1-2*abs(v) if ridged else v)
        norm += amp
        amp *= gain
        x, y = 1.62*x + 1.18*y + 17.3, 1.62*y - 1.18*x + 5.1
    return total * (1.5 / norm)


def worley(x, y, per, seed, keep=1.):
    """Separate round puffs, one at most to a cell: 1 at a puff's middle, 0 at its rim."""
    rng = np.random.default_rng(seed)
    jx, jy, rad = rng.random((3, 256, 256), dtype=f4)
    rad = np.where(rng.random((256, 256)) < keep, .3 + .6*rad*rad, .01).astype(f4)
    x, y = x * per, y * per
    ix, iy = np.floor(x).astype('i4'), np.floor(y).astype('i4')
    best = np.zeros_like(x)                                                      # never below 0
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            cx, cy = ix+dx, iy+dy
            k = (cy & 255, cx & 255)
            d2 = (cx + jx[k] - x)**2 + (cy + jy[k] - y)**2
            best = np.maximum(best, 1 - d2 / np.maximum(rad[k]**2, 1e-6))
    return best


def window(lon, lat, x0, x1, y0, y1):
    """The part of a grid between two longitudes and two latitudes."""
    h, w = lon.shape
    sx, sy = (lon[0, -1]-lon[0, 0])/(w-1), (lat[0, 0]-lat[-1, 0])/(h-1)
    c0, c1 = (int(np.clip((v-lon[0, 0])/sx, 0, w)) for v in (x0, x1+sx))
    r0, r1 = (int(np.clip((lat[0, 0]-v)/sy, 0, h)) for v in (y1, y0-sy))
    return np.s_[r0:r1, c0:c1]


def segments(lon, lat, points, reach):
    """Distance in degrees to a polyline and the way along it, 0..1; far cells keep 99."""
    dist = np.full_like(lon, 99.)
    along = np.zeros_like(lon)
    n = len(points) - 1
    for i, ((x1, y1), (x2, y2)) in enumerate(zip(points, points[1:])):
        box = window(lon, lat, min(x1, x2)-reach, max(x1, x2)+reach, min(y1, y2)-reach, max(y1, y2)+reach)
        x, y = lon[box], lat[box]
        if not x.size:
            continue
        ex, ey = x2-x1, y2-y1
        t = clamp(((x-x1)*ex + (y-y1)*ey) / (ex*ex + ey*ey + 1e-9))
        d = np.hypot(x-x1-t*ex, y-y1-t*ey)
        near = d < dist[box]
        dist[box] = np.where(near, d, dist[box])
        along[box] = np.where(near, (i+t)/n, along[box])
    return dist, along


def blob(lon, lat, x, y, rx, ry=None):
    return np.exp(-((lon-x)/rx)**2 - ((lat-y)/(ry or rx))**2)


# The coasts in view, finer than the outlines shared with the Moon's sky. (lon, lat)
COASTS = [
    [(-17,21),(-16.2,19),(-16.5,16),(-17.4,14.7),(-16.7,12.5),(-15,10.8),(-13.2,8.9),(-11.4,6.9),(-7.6,4.4),(-4,5.2),(-1.9,4.8),(1.2,6.1),(4.4,6.4),(6,4.3),(8.5,4.7),(9.6,3.8),(9.3,1),(8.9,-.8),(11.5,-4),(12.3,-6),(13.7,-10.7),(12.5,-13.5),(11.8,-17),(14.4,-22.5),(15.2,-27),(33,-27),(35.5,-24),(34.8,-20),(38,-17),(40.6,-14.5),(40.4,-10.5),(38.9,-6.5),(40,-3.3),(43,-.3),(46.5,2.6),(48.9,6.6),(51.2,11.8),(48,11.2),(44.4,10.4),(43,11.6),(43.2,12.6),(41.2,14.7),(39.4,15.6),(37.5,18.7),(37.2,21),(35.6,23.6),(34,26.5),(32.6,29.8),(32.4,31.2),(31.2,31.55),(29,30.9),(25.2,31.6),(23,32.6),(20.1,32.2),(19.8,30.5),(18,30.4),(15.3,32.3),(11,33.5),(10.5,36.5),(9,37.2),(3,36.8),(-2,35.2),(-5.5,35.9),(-6.5,34),(-9.7,31),(-9.9,29.6),(-13,27.7),(-14.8,25.5)],
    [(32.6,29.8),(33.6,28.3),(34.2,27.8),(34.9,29.5),(35.2,28),(37,25.2),(39,21.5),(41,18.5),(42.7,16.5),(43.3,12.8),(45,12.8),(48.5,14),(52.2,15.6),(55,17),(57.8,19),(58.8,20.5),(59.8,22.4),(58.5,23.7),(56.4,24.9),(56.3,26.3),(54.5,24.2),(51.6,24.2),(51.5,25.9),(50.8,25.4),(50.1,26.7),(48.5,28.4),(48,30),(50,30.2),(51.4,27.9),(54.7,26.5),(57,27.1),(57.3,25.7),(61.6,25.2),(66.5,25.4),(67.3,23.9),(69,22.3),(70.4,20.8),(72.5,21.3),(72.8,19),(74,15),(75.8,11.3),(77.5,8.1),(78.2,8.9),(79.8,10.3),(80.2,13.5),(80.2,15.7),(82.3,16.6),(85,19.5),(87,21.3),(89,21.8),(91.8,22.5),(92.3,20.7),(94.3,18.2),(94.5,16),(95.4,15.7),(97.2,17),(97.7,15),(98.6,12),(98.3,8.2),(100.3,6.4),(100.7,3.9),(103.4,1.4),(104.2,1.4),(103.4,4.5),(102,6.3),(100.3,8.4),(99.2,10.5),(100,13.4),(100.9,12.7),(102.5,12),(103.6,10.5),(104.9,8.6),(106.7,10.3),(109.2,11.7),(109.2,13.8),(107.3,16.7),(105.7,18.9),(106.7,20.5),(108.2,21.6),(109.8,21.4),(110.2,20.3),(110.6,21.2),(113.5,22.2),(116.7,23.3),(119.5,25.5),(121.6,28.6),(121.9,30.9),(119.7,34.5),(119.3,35),(120.3,36),(122.5,37),(121,37.8),(119,37.3),(118,39),(125,40),(126.6,37.5),(126.4,34.5),(129,35.3),(129.4,37.5),(127.5,41),(140,50),(20,50),(20,39.5),(21.5,37),(23,36.6),(24,38),(23.5,41),(26.5,40),(27.2,37),(30.5,36.4),(32.5,36.1),(36,36.8),(36,34.5),(34.9,32.5),(34.2,31.3),(32.4,31.15)],
    [(-9,39),(-8.9,37),(-6,36.6),(-5.5,36),(-2,36.8),(-.5,39)], [(12.4,38),(15.6,38.3),(15.1,36.7)], [(23.5,35.6),(26.3,35.3),(26.1,35),(23.6,35.2)], [(32.3,34.9),(34.5,35.6),(33.9,34.9),(32.6,34.6)],
    [(108.7,19.2),(110,20.1),(111,19.7),(109.6,18.2)], [(120.1,23),(121.5,25.2),(121.9,24.9),(120.9,22)],
    [(120.3,16),(120.6,18.5),(122.2,18.5),(121.6,16),(122.6,14.2),(124.1,12.6),(122.4,13.4),(120.7,13.8)], [(122,7),(123.5,8.6),(125.5,9.8),(126.5,7.3),(125.6,5.6),(124,6.5)],
    [(122,11.9),(123.2,11.5),(122.2,10.5)], [(124.3,12.5),(125.3,12.4),(125.2,10.2),(124.5,10.8)], [(123.2,10.9),(124,11),(123.4,9.4),(122.6,9.6)], [(117.2,8.4),(119.5,11.3),(119.4,10.3)], [(120.2,13.5),(121.4,13.3),(121.2,12.2)],
    [(129.7,33.2),(131.5,33.8),(131.4,31.4),(130.2,31.2)], [(132.4,33.9),(134.6,34.2),(134.2,33.3),(132.8,32.8)], [(131,34.3),(135,35.8),(140,41),(142,39),(140.8,35.7),(138.5,34.7),(135.7,33.5),(132,34)],
    [(79.8,8.5),(80.2,9.7),(81.3,8.4),(81.8,7),(80.6,6)], [(109,1.7),(111.3,2.6),(113.9,4.5),(116.9,7),(119.2,5.2),(117.8,1),(116.2,-3.8),(114.5,-4.1),(110.2,-2.9)],
    [(95.3,5.6),(97.5,5.2),(100.4,2.7),(103.7,.2),(106,-3.2),(105.8,-5.8),(102.2,-4),(98.7,1.5)], [(105.2,-6.7),(106.2,-6),(110.8,-6.4),(114.4,-7.8),(114.5,-8.7),(108.5,-7.8)],
    [(119.5,-5.5),(119.8,.8),(120.9,1.2),(125,1.5),(123.3,.6),(120.2,-.4),(121.5,-1),(123,-4.5),(121,-2.8),(120.4,-5.5)], [(131,-1),(134,-1),(135,-3),(137.9,-1.6),(144.5,-3.9),(147.8,-6),(150.7,-10.5),(146,-8.7),(142.5,-9.2),(138.5,-8),(138,-5.5),(133,-4)],
    [(-84.5,22),(-81,23.1),(-77,20.9),(-74.3,20.2),(-77.6,19.9),(-80,21.7)], [(-74.4,19.8),(-70,19.8),(-68.5,18.5),(-71.5,17.8),(-74.4,18.4)], [(-67.2,18.5),(-65.7,18.4),(-66,18)],
    [(-15.8,28.2),(-15.4,28.1),(-15.6,27.8)], [(-16.9,28.3),(-16.2,28.5),(-16.6,28)], [(-14.2,28.6),(-13.9,28.4),(-14.4,28.1)], [(-23.8,15.2),(-23.4,15.1),(-23.6,14.9)], [(-25.2,17.1),(-24.9,17),(-25.2,16.9)], [(53.4,12.6),(54.4,12.5),(53.7,12.3)],
    *(LAND[i] for i in (3, 6, 11)),                                             # South America, Australia, Madagascar
]
RANGES = [  # points, half width in degrees, uplift
    ([(-9,30.5),(-4,32.5),(1,34.5),(8,35.5)],1.2,.7), ([(4.5,24),(5.7,23.2),(7,24.5)],1.7,.55), ([(16.5,21.8),(17.6,21),(18.5,20)],1.2,.85), ([(8.4,20),(8.7,17.5)],.8,.4), ([(21.5,17.5),(23.5,16.8)],1.,.3),
    ([(24,14),(24.3,13)],.6,.6), ([(1.2,20.5),(1.5,18.8)],.9,.22), ([(38.8,14.5),(38,12),(38.5,10),(37.5,7.5)],1.7,1.), ([(40.5,8.5),(41.5,9.2),(43,9.6)],.9,.55), ([(36,1),(36,-3),(35,-8)],1.6,.55), ([(9.8,5),(12.5,7),(14.5,7.5)],1.1,.4), ([(9,9.8),(9.2,10.2)],1.,.25), ([(-12.5,11.5),(-10,9)],1.3,.25),
    ([(33.2,28),(34.3,25.5),(36,21.5),(37.5,17.5)],.9,.6), ([(35.5,28.2),(38,24.5),(41,20.2),(43.2,17.5),(44.2,14.5)],1.1,.85), ([(46,14.3),(49,15.6),(52.5,17)],1.1,.33), ([(56.3,25.6),(57.5,23.5),(59,22.8)],.5,.65), ([(33.6,29.2),(34,28.5)],.5,.6), ([(35.8,33.2),(36.3,34.4)],.4,.5), ([(30.5,37),(33,36.9),(36,37.7)],.8,.8),
    ([(44.5,37),(46.5,35),(48.7,33.2),(51.5,30.8),(54,28.8),(57,27.8)],1.6,.95), ([(48.8,37.2),(51.5,36),(54.5,36.4),(58,37.3)],.7,.9), ([(58.5,26.7),(62,26.6),(66,27)],1.,.5), ([(59.5,33),(60,30),(61,28)],.9,.45), ([(66.6,26),(67.6,29),(70,30.2),(69.8,32.8)],.9,.7), ([(64,34.5),(67.5,34.8),(70.5,35.8),(72.5,36.3)],1.4,1.2),
    ([(73.6,34.4),(76,33),(78.5,31.2),(81,30),(84,28.6),(87,27.9),(90,27.9),(93,28.3),(95.6,29.3)],.95,1.7), ([(73.5,36.2),(76.5,35.7),(79,34.8)],1.3,1.6), ([(80,31.8),(85,30.4),(90,30.3),(94.5,30.5)],1.2,.85), ([(79,35.6),(85,36),(92,35.6),(98,34.5)],1.6,.7),
    ([(97.5,31),(98.6,28),(99.3,25.5),(101,23.5)],1.7,1.), ([(94.4,18.5),(93.4,22),(94.2,25),(96,27)],.7,.55), ([(98,22.5),(98.8,19),(98.6,16),(99,12.5)],1.,.42), ([(103,21.5),(104.5,19.5),(106.3,17.5),(107.8,14.8),(108.4,12.3)],.8,.55), ([(104,25),(108,25.5),(111,24.8)],2.2,.32), ([(110,28.5),(113.5,25.3)],1.4,.3), ([(119.5,28.5),(117,26.3),(115,24.3)],1.1,.42), ([(104.5,33.6),(108,33.8),(111.5,33.6)],.8,.7), ([(103,31.5),(102.8,28.5)],1.,1.), ([(109,31.5),(110,29.8)],.9,.45),
    ([(73.6,20.5),(73.9,16),(75.6,12.5),(77.2,9)],.42,.5), ([(78.6,13.7),(80,15.6),(82.8,18.6)],.7,.27), ([(74,22.4),(78,22.5),(81.5,22.8)],.8,.2), ([(73,24.5),(75.6,27.6)],.35,.2), ([(83.5,21.5),(85.5,22.8)],1.2,.2), ([(80.7,7.2),(80.8,6.9)],.5,.5),
    ([(120.8,22.8),(121.4,24.5)],.35,1.1), ([(120.8,16.2),(121,18)],.5,.75), ([(125,7),(125.4,8.4)],.8,.5), ([(95.8,5),(98.5,2),(101,-1.5),(104.4,-5)],.6,.7), ([(106.8,-7),(110.5,-7.4),(114,-8)],.35,.6), ([(112,1.2),(115,3.6),(116.6,6)],1.,.5), ([(133.5,-3.2),(138,-4.2),(142,-5.4),(147.3,-9)],.9,1.2), ([(120.2,-3),(120.2,0)],.6,.5), ([(131,32.6),(131.2,33)],.6,.4), ([(133,34.6),(137.5,36),(140,39)],.8,.6), ([(127.8,35.5),(128.5,37.5)],.7,.4),
    ([(-76,8),(-77,2),(-79,-3),(-77,-9),(-71,-16),(-67,-22)],1.6,1.3), ([(-67,5),(-61,5),(-58,3)],1.8,.3), ([(-46,-21),(-43,-17)],2.,.3), ([(47,-24),(48,-15)],.8,.4), ([(12.8,1),(14,-6),(14.6,-13)],1.2,.25), ([(29.3,2),(28.8,-3),(30.5,-9)],.9,.6),
]
RIVERS = [  # points, half width in degrees of the green belt, of the water
    ([(32.6,.6),(31.5,3.5),(31.6,6),(30.6,9.4),(32.4,10),(32.6,13),(32.5,15.6)],.22,.022), ([(37.4,11.7),(37.8,10.6),(36.4,10),(35,11.2),(33.8,13.4),(32.5,15.6)],.14,.022), ([(32.5,15.6),(33.6,16.7),(34,18.2),(33.3,19.5),(32.2,18.8),(31,18.1),(30.4,19.6),(30.8,21.2),(31.8,22.4),(32.8,23.9)],.075,.024), ([(32.8,23.9),(32.9,25),(32.7,26.1),(31.8,26.5),(30.9,28.2),(31.2,30.05)],.15,.024),
    ([(-10.6,9.6),(-8,12.6),(-5.2,13.9),(-3.2,16.6),(-.2,16.9),(1,15),(3.3,12),(4.6,10),(6.6,7.8),(6.4,4.8)],.13,.026), ([(14,8.6),(11,8.2),(9,7.8),(6.6,7.8)],.12,.022), ([(-10.8,13),(-12,14.9),(-14.5,16.6),(-16.4,16)],.1,.016), ([(18.6,8.5),(16.7,10.5),(15,12.2),(14.6,13)],.18,.016),
    ([(25.4,-4),(25.2,.5),(22.5,2),(19,1.6),(16.6,-1.8),(15.3,-4.4),(12.6,-6)],.05,.045), ([(27,4.3),(22.5,4.2),(18.6,4.4),(17.8,1),(17.7,-.4)],.05,.03),
    ([(42.2,37.4),(43.3,35.5),(44.4,33.3),(46,32.4),(47.4,31)],.16,.02), ([(38.2,36.6),(40.5,35),(42.8,34.1),(44.3,32.2),(47.4,31),(48.4,30)],.16,.022), ([(77.5,34),(75,35),(72.6,34.3),(71.2,32),(70.6,29.4),(68.9,27.8),(68.2,25.6),(67.7,24.1)],.42,.03), ([(76.5,31.6),(74.5,31),(72.5,29.9),(70.6,29.2)],.5,.018), ([(75,32.8),(73,31.6),(71.5,30.2),(70.7,29.4)],.5,.018),
    ([(78.6,30.4),(78,29),(79.8,27),(82,25.4),(85.3,25.6),(87.8,25),(89.6,23.8),(90.6,22.6)],.8,.034), ([(77.6,30.6),(77.2,28.6),(79,26.6),(82,25.4)],.6,.022), ([(82,29.3),(82.5,27),(85.2,25.7)],.5,.018), ([(82,30.4),(86,29.3),(91,29.3),(94.6,29.5),(95.2,28.2),(93,26.6),(90.3,26.1),(89.7,24.2),(90.6,22.7)],.3,.034),
    ([(74,20),(77,19.2),(79.6,18.8),(81.8,16.6)],.1,.018), ([(74.2,17.6),(77.3,16.3),(79.5,16.6),(80.9,15.9)],.14,.018), ([(81.4,22.7),(77.5,22.6),(74.5,21.9),(72.8,21.6)],.1,.018), ([(82.5,21.2),(84.3,20.7),(86.5,20.3)],.16,.018), ([(76.5,12.3),(78.4,11.3),(79.7,11.1)],.16,.014),
    ([(97.4,27.5),(96.6,25),(96,22),(95,20.4),(95.2,17.8),(95.1,15.9)],.2,.028), ([(98.6,30),(98.8,26),(98.4,22),(97.6,17.8),(97.5,16.5)],.03,.018), ([(97,31.5),(98.8,28),(100.3,22),(101.2,18.2),(103,17.9),(104.7,16.8),(105.8,15),(105.9,12.6),(105,11.4),(106.5,10)],.14,.03), ([(99.6,18),(100.2,15.8),(100.5,13.6)],.55,.016),
    ([(100.8,25.2),(103.5,23),(105.4,21.2),(106.5,20.3)],.16,.018), ([(97,33.5),(99,30),(99.8,27),(102.5,26.3),(104.6,28.8),(106.6,29.6),(109.6,30.9),(111.6,30.2),(114.2,30.5),(116.6,30),(118.5,31.7),(120,32),(121.8,31.4)],.3,.034), ([(103.5,24.5),(107,23.6),(111,23.3),(113.5,22.4)],.12,.02), ([(103.6,36.2),(110.4,35),(113.8,34.9),(116.6,36),(119,37.7)],.35,.022), ([(113.2,27),(112.6,29.2),(114,30.6)],.3,.024),
    ([(-73,-4),(-66,-2.8),(-60,-3.2),(-55,-2.3),(-50.5,-.3)],.04,.07), ([(-65,2.6),(-67.6,5.4),(-65,7.8),(-61.5,8.7)],.05,.04), ([(-62,-8),(-58.6,-3.4)],.04,.04), ([(24,-13),(23.2,-17),(26,-17.9),(30,-15.7),(36,-18.7)],.06,.026),
]
LAKES = [([(33.2,.2),(32.6,-1.2),(33.4,-2.2)],.85), ([(14.2,13.3),(14.6,12.8)],.34), ([(37.2,12.1),(37.35,11.9)],.28), ([(36.1,4.3),(36.6,2.7)],.13), ([(31.4,22),(32.3,22.7),(32.8,23.8)],.07), ([(-.2,6.6),(-.5,7.8),(-1,8.6)],.09), ([(103.6,13.2),(104.6,12.5)],.14), ([(29.3,-3.4),(29.7,-6),(31,-8.6)],.2), ([(34.2,-9.7),(34.9,-14)],.22), ([(50.6,38.4),(53,38.4)],1.5), ([(99.8,37),(100.5,36.8)],.26), ([(35.45,31.7),(35.5,31.2)],.06),
         ([(90.3,30.8),(90.9,30.7)],.13), ([(88.7,31.8),(89.2,31.7)],.14), ([(85.6,31),(86,31.1)],.12), ([(81.3,30.7),(81.6,30.7)],.1), ([(78.6,33.7),(79.4,33.6)],.05), ([(112.5,29),(113.1,29.2)],.13), ([(116,29.1),(116.4,28.9)],.16), ([(119.9,31.2),(120.3,31.2)],.16), ([(98.7,2.7),(98.9,2.5)],.14), ([(44.2,32.7),(43.4,34)],.05), ([(29.9,-1.6),(30.3,1.8)],.12)]
ERGS = [(7.5,31,2.6,1.4),(1.4,30.9,2.2,.7),(12.6,25.2,1.6,1.),(12.6,27.4,2.2,.6),(25.8,27.3,1.5,2.6),(21.8,24.3,2.4,.9),(-3.2,25.6,3.2,1.5),(-7,27,2.,.8),(-7.5,21,4.5,1.6),(12.2,18.6,3.2,2.),(-14.4,18.6,1.6,1.),(-10.6,23.6,1.8,.8),(50,20.3,5.4,1.8),(53.6,22,2.6,1.2),(41,28.4,2.3,.8),(45.6,26.4,.7,1.4),(47.6,23.8,.5,1.8),(58.8,21.9,.4,.8),(71,27.2,2.4,1.8),(65,30.6,2.,.7),(59.2,30.6,.9,1.3),(29.6,15.8,2.6,1.4),(20,18,2.5,1.),(30.5,12.6,1.6,.8)]
BASALT = [(17.6,20.9,1.7,1.3,1.),(17.6,27.4,1.2,.9,1.),(5.7,23.4,2.2,1.4,.8),(8.6,18.4,.7,1.4,.7),(9.4,25.6,2.4,1.,.5),(11.4,26,.6,1.6,.6),(23.,17,1.4,.9,.5),(24.3,13,.8,.9,.7),(25,21.9,.6,.5,.8),(38.2,32,1.5,1.2,1.),(40.2,25.4,1.1,1.,.9),(41.4,22.6,.8,1.,.8),(39.5,27.5,1.2,.8,.4),(31,21.5,2.4,2.,.25),(-8,24.4,2.4,1.,.35),(-12,22.5,1.,1.8,.4),(1.4,20,1.2,1.5,.5),(16.5,29,1.6,.8,.4),(56.8,24.3,.6,.7,.7),(61,28.6,.5,.5,.8),(33.8,27,.8,1.8,.5),(35.8,21.5,1.2,3.,.5),(76,20,3.6,2.2,.35)]


def coast(lon, lat):
    x = lon + noise(lon, lat, .7, 8, 8, .6)*.55
    y = lat + noise(lon, lat, .7, 8, 23, .6)*.5
    land = np.zeros(lon.shape, bool)
    for poly in COASTS:
        px, py = zip(*poly)
        box = window(lon, lat, min(px)-2, max(px)+2, min(py)-2, max(py)+2)
        u, v = x[box], y[box]
        if not u.size:
            continue
        inside = np.zeros_like(u, bool)
        for (x1, y1), (x2, y2) in zip(poly, poly[1:]+poly[:1]):
            if y1 != y2:
                inside ^= ((y1 > v) != (y2 > v)) & (u < x1+(v-y1)*(x2-x1)/(y2-y1))
        land[box] |= inside
    for points, r in LAKES:
        d, _ = segments(x, y, points, r+.5)
        land &= d > r
    return land


def blur(a, r):
    """Three box passes, edges held."""
    for axis in (0, 1):
        for _ in range(3):
            pad = [(0, 0), (0, 0)]
            pad[axis] = (r+1, r)
            c = np.cumsum(np.pad(a, pad, 'edge').astype('f8'), axis=axis)
            n = a.shape[axis]
            a = ((np.take(c, range(2*r+1, n+2*r+1), axis) - np.take(c, range(n), axis)) / (2*r+1)).astype(f4)
    return a


def flow(z, base, edge):
    """Steepest of the eight neighbours for every cell, its distance, and the cells in order down the streams."""
    h, w = z.shape
    here = np.arange(z.size, dtype='i4').reshape(h, w)
    best, to, far = np.zeros_like(z), here.copy(), np.ones_like(z)
    p = np.pad(z, 1, edge)
    ip = np.pad(here, 1, edge)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
        d = 1.414 if dx and dy else 1.
        box = np.s_[1+dy:1+dy+h, 1+dx:1+dx+w]
        s = (z - p[box]) / d
        k = s > best
        best = np.where(k, s, best)
        to = np.where(k, ip[box], to)
        far = np.where(k, d, far)
    to = np.where(base, here, to).ravel()
    depth = (to != here.ravel()).astype('i4')
    jump = to.copy()
    while True:                                                                  # pointer doubling to the mouth
        more = depth[jump]
        if not more.any():
            break
        depth += more
        jump = jump[jump]
    order = np.argsort(depth, kind='stable')
    cuts = np.searchsorted(depth[order], np.arange(1, depth.max()+2))
    return to, far.ravel(), order, cuts


def gather(to, order, cuts, start):
    area = start.ravel().astype(f4).copy()
    for a, b in zip(cuts[-2::-1], cuts[:0:-1]):
        k = order[a:b]
        np.add.at(area, to[k], area[k])
    return area


def drained(base, rough, wrap):
    """A nearly flat start in which every cell already has a way down to the base (priority flood)."""
    h, w = base.shape
    rough = (rough + .03*np.random.default_rng(5).random(rough.shape)).ravel().tolist()
    z = [0.]*(h*w)
    seen = bytearray(base.astype('u1').tobytes())
    heap = [(0., int(i)) for i in np.flatnonzero(base)]
    while heap:
        level, i = heapq.heappop(heap)
        z[i] = level
        y, x = divmod(i, w)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            v, u = y+dy, x+dx
            if wrap:
                v, u = v % h, u % w
            elif not (0 <= v < h and 0 <= u < w):
                continue
            j = v*w + u
            if not seen[j]:
                seen[j] = 1
                heapq.heappush(heap, (max(level, rough[j]) + 1e-5, j))
    return np.array(z, f4).reshape(h, w)


def erode(z, uplift, base, soft, rounds, cell, edge='edge'):
    """Implicit stream-power erosion against uplift: valleys branch and join down to the sea and the great rivers."""
    for _ in range(rounds):
        for _ in range(4):                                                       # let hollows fill and spill
            p = np.pad(z, 1, edge)
            low = np.minimum.reduce([p[1+dy:1+dy+z.shape[0], 1+dx:1+dx+z.shape[1]] for dy, dx in ((0,1),(0,-1),(1,0),(-1,0),(1,1),(1,-1),(-1,1),(-1,-1))])
            z = np.where(base, z, np.maximum(z, low + 1e-5))
        to, far, order, cuts = flow(z, base, edge)
        area = gather(to, order, cuts, np.full(z.shape, cell*cell, f4))
        cut = (soft.ravel() * area**.45 / (far*cell)).astype(f4)
        new = (z + uplift*(~base)).ravel()
        for a, b in zip(cuts[:-1], cuts[1:]):
            k = order[a:b]
            new[k] = (new[k] + cut[k]*new[to[k]]) / (1 + cut[k])
        z = new.reshape(z.shape)
    return z, area.reshape(z.shape)


def terrain():
    """Relief for the whole band, cut coarse first and then finer."""
    z = None
    for level, rounds in ((8, 45), (4, 16), (2, 7), (1, 4)):
        if level < SMALL:
            break
        w, h = 8192//level, 2048//level
        lon, lat = grid(w, h)
        land = coast(lon, lat)
        x = lon + noise(lon, lat, .5, 5, 61)*.5
        y = lat + noise(lon, lat, .5, 5, 62)*.5
        up = .004 + .045*step(.05, .9, noise(lon, lat, .16, 4, 63)) + .16*blob(x, y, 88, 33, 11, 4)
        for points, r, height in RANGES:
            d, _ = segments(x, y, points, 3.2*r)
            up += height*np.exp(-(d/r)**2)
        belt, water = rivers(lon, lat)
        base = ~land | (water > .5)
        up *= 1 - .9*step(.2, .9, blur(belt, max(1, 8//level)))
        up *= .7 + .6*value(lon*1.3, lat*1.3, 64)
        soft = (.55 + .9*value(lon*2.1, lat*2.1, 65)) * .16
        if z is None:
            z = drained(base, .02*value(lon*2, lat*2, 66) + .01*value(lon*8, lat*8, 68), False)
        else:
            z = np.repeat(np.repeat(z, 2, 0), 2, 1)
            z = blur(z, 1)*(1 + .05*(value(lon*w/WIDE*.5, lat*w/WIDE*.5, 67+level)-.5))
            z = np.where(base, 0., np.maximum(z, 1e-4)).astype(f4)
        z, area = erode(z, up.astype(f4)*(.16 if level == 8 else .05), base, soft.astype(f4), rounds, level*WIDE/8192*32)
        print('relief', w, h, np.percentile(z[land], (50, 90, 99, 100)).round(2), flush=True)
    return lon, lat, land, z*(6/z.max()), area, up


def rivers(lon, lat):
    """The great rivers: the green belt around each and the water itself, 0..1, winding more as they near the sea."""
    x = lon + noise(lon, lat, 1.2, 6, 71, .55)*.22
    y = lat + noise(lon, lat, 1.2, 6, 72, .55)*.22
    belt, water = np.zeros_like(lon), np.zeros_like(lon)
    pixel = WIDE / lon.shape[1]
    for points, green, wide in RIVERS:
        d, t = segments(x, y, points, 3*green+.3)
        r = np.maximum(wide*(.45+.65*t), pixel*.75)
        water = np.maximum(water, step(r+pixel*.6, r-pixel*.4, d))
        belt = np.maximum(belt, np.exp(-(d/(green*(.55+.5*t)))**2))
    # Two deltas fan out below their heads.
    for (hx, hy), a, b in (((31.2, 30.05), (30.2, 31.6), (32.3, 31.4)), ((90.2, 23.9), (88.2, 21.4), (91.2, 22.2))):
        for k in range(5):
            m = (mix(a[0], b[0], k/4), mix(a[1], b[1], k/4))
            d, t = segments(x, y, [(hx, hy), m], .8)
            belt = np.maximum(belt, step(.42, .2, d)*step(-.02, .15, t))
            water = np.maximum(water, .8*step(.03, .008, d))
    return belt, water


def rain(lon, lat):
    """How green the land is, 0 desert to 1 forest."""
    x = lon + noise(lon, lat, .3, 6, 81, .6)*1.8
    y = lat + noise(lon, lat, .3, 6, 82, .6)*1.5
    africa = np.where(lon < 60, 1., 0.)
    g = africa*step(17., 5.5, y + .8*step(20, 38, x))
    g = np.maximum(g, africa*step(33.2, 36.2, y)*step(14, 9, x)*.75)               # the Maghreb coast
    g *= 1 - .8*africa*step(39.5, 43.5, x)*step(12, 10.5, y)                       # the Horn
    g *= 1 - .45*blob(x, y, 38, 2, 4)
    g = np.maximum(g, .8*blob(x, y, 37.6, 9.5, 3.2, 3.6))
    g *= 1 - .75*africa*step(-14, -21, y)*step(30, 24, x)                         # the Kalahari
    g = np.maximum(g, .32*blob(x, y, 44, 14.8, 1., 2.2) + .7*step(35.5, 36.8, y)*blob(x, 0*y, 36, 0, 6))
    asia = step(66.5, 77.5, x - .55*np.maximum(0., y-24))
    india = .36 + .3*noise(lon, lat, .35, 5, 83) + .5*blob(x, y, 74.6, 13.5, 1.1, 6) + .45*step(80, 87, x) + .12*step(14, 9, y)
    g = np.where(lon >= 60, asia*india, g)
    g = np.maximum(g, step(89, 94, x)*(.86 - .3*blob(x, y, 102.8, 15.8, 2.6, 1.8) - .28*blob(x, y, 95.6, 21, 1., 1.8)))
    g *= 1 - .92*step(28.6, 30.6, y + .28*np.maximum(0, x-94))*step(76, 78.5, x)*step(103.5, 99, x)      # Tibet
    g = np.where((lat < -10) & (lon > 112), .22 + .5*step(-15, -11, y), g)
    g = np.where(lon < -30, .95, g)
    return clamp(g)


def wind_grain(lon, lat, seed):
    """Streaks drawn out along the trade wind, which swings from north to north-east over the Sahara and Arabia."""
    x = lon + noise(lon, lat, .25, 3, seed+5)*.9
    out = 0.
    for k, turn in enumerate((1.25, .75, .4)):
        c, s = np.cos(turn), np.sin(turn)
        u, v = x*c + lat*s, lat*c - x*s
        a = value(u*.55, v*5.5, seed+k) + .6*value(u*1.1, v*12, seed+k+9) - .8
        out = out + a*[step(23, 28, lat), step(18, 22, lat)*step(28, 23, lat), step(22, 18, lat)][k]
    return out


def rgb(a, b, c):
    return np.array([a, b, c], f4)


def paint(lon, lat, land, z, area, up):
    px = W / WIDE                                                                  # cells to the degree
    belt, water = rivers(lon, lat)
    # Light from the west and a little south, 35 degrees up; big forms and small valleys weighted alike.
    gy, gx = np.gradient(z)
    broad = blur(z, max(1, 5//SMALL))
    by, bx = np.gradient(broad)
    steep = np.hypot(gx, gy)*px
    lean = (.94*gx - .34*gy)*px
    lean_b = (.94*bx - .34*by)*px
    shade = np.tanh(1.5*lean/(.9 + .55*steep) + 1.1*lean_b/(.8+abs(lean_b)))
    hollow = np.tanh((broad - z)*14)

    n0 = noise(lon, lat, .22, 6, 101, .55)
    n1 = noise(lon, lat, 1.1, 6, 102, .6)
    n2 = noise(lon, lat, 6., 4, 103, .6)
    fine = noise(lon, lat, 14., 2, 104, .6)
    green = rain(lon, lat)
    green = clamp(green*(1+.35*n0) + .10*n1*step(.05, .4, green) + .25*belt*step(.02, .2, green))
    streaks = wind_grain(lon, lat, 110)

    # Desert: pale gravel plains and sand seas, with older rock standing out of the sand in ragged fingers.
    plain = mix(rgb(.75, .62, .48), rgb(.64, .50, .38), clamp(.5+.9*n0)[..., None])
    plain = mix(plain, rgb(.82, .73, .60), (step(.35, .9, n1+.5*n0)*.7)[..., None])
    plain = mix(plain, rgb(.60, .40, .28), (step(.1, .9, noise(lon, lat, .13, 4, 105))*.45)[..., None])
    erg = np.zeros_like(lon)
    ex, ey = lon + n1*.5 + n0*.6, lat + noise(lon, lat, 1.1, 5, 106)*.45
    for x, y, rx, ry in ERGS:
        erg = np.maximum(erg, step(1.35, .85, np.hypot((ex-x)/rx, (ey-y)/ry)))
    dunes = clamp(.5 + 1.1*streaks + .25*fine)
    sand = mix(rgb(.70, .47, .29), rgb(.87, .68, .47), dunes[..., None])
    desert = mix(plain*(1+.16*streaks+.05*fine)[..., None], sand, (erg*.92)[..., None])
    rock = .30*step(.25, .8, up) + .10
    for x, y, rx, ry, k in BASALT:
        rock = np.maximum(rock, k*blob(ex, ey, x, y, rx, ry)*1.25)
    # Sand lies in the hollows and drifts over the lee: the rock shows on slopes and tops.
    bare = step(.42, .62, rock + .22*n1 + .16*n2 - .30*hollow + .5*step(.05, .4, steep) - .35*erg - .18)
    dark = mix(rgb(.37, .29, .25), rgb(.21, .18, .18), step(.5, 1., rock)[..., None])
    desert = mix(desert, dark*(1+.22*n2+.2*n1)[..., None], (bare*(.55+.4*rock))[..., None])
    # Dry river beds are pale threads; salt pans are paler still.
    size = np.log2(np.maximum(area, 1.))
    wadi = step(8.5, 12.5, size)*step(.0, .06, z)*(1-erg)
    desert = mix(desert, rgb(.84, .74, .60), (wadi*.5)[..., None])
    pan = step(.62, .8, noise(lon, lat, .5, 5, 107, .5))*step(.05, .012, z)
    desert = mix(desert, rgb(.86, .82, .76), (pan*.6)[..., None])

    # Greener country: tan grass, olive woodland, then dark forest; fields break up the plains.
    grass = mix(rgb(.60, .49, .32), rgb(.47, .39, .24), clamp(.5+.8*n1)[..., None])
    wood = mix(rgb(.31, .31, .16), rgb(.23, .26, .13), clamp(.5+n1)[..., None])
    forest = mix(rgb(.105, .165, .085), rgb(.135, .195, .09), clamp(.5+n1)[..., None])
    veg = mix(desert, grass*(1+.12*n2)[..., None], step(.03, .28, green)[..., None])
    veg = mix(veg, wood*(1+.14*n2)[..., None], step(.3, .58, green + .12*n2)[..., None])
    veg = mix(veg, forest*(1+.10*n2)[..., None], step(.58, .86, green + .08*n2)[..., None])
    gallery = step(7.5, 11.5, size)*step(.06, .3, green)*(1-step(.75, .9, green))    # trees along the streams
    veg = mix(veg, rgb(.17, .22, .10), (gallery*.6)[..., None])
    cell = np.floor(lon*9 + n1*1.2)*57. + np.floor(lat*11 + n1*1.2)*131.
    patch = np.modf(np.abs(np.sin(cell)*4375.85))[0].astype(f4)
    farm = step(.35, .75, n0 + n1*.5 + .5*step(60, 72, lon)*step(125, 118, lon))*step(.2, .4, green)*step(.9, .7, green)*step(.35, .1, up)
    farm = np.maximum(farm, clamp(belt*1.5)*step(60, 66, lon))
    fields = mix(rgb(.29, .35, .15), rgb(.55, .47, .28), patch[..., None])*(1+.15*fine)[..., None]
    veg = mix(veg, fields, (farm*.6)[..., None])
    # Watered desert: the Nile, the Indus and Mesopotamia read as dark green against the sand.
    oasis = step(.25, .6, belt + .2*n2)*step(.4, .15, green)
    veg = mix(veg, mix(rgb(.12, .20, .075), rgb(.23, .30, .12), patch[..., None]), (oasis*.9)[..., None])
    # High ground is greyer; snow lies on the tops, and lower towards the north.
    veg = mix(veg, rgb(.42, .36, .31)*(1+.25*n2)[..., None], (step(.9, 2., z)*.65)[..., None])
    snowline = 3.7 - .045*np.maximum(0, lat-8) + .3*n1
    snow = step(-.12, .22, z - snowline)*step(8, 14, lat)
    light = 1 + .62*shade - .16*clamp(hollow)
    colour = veg*np.clip(light, .3, 1.75)[..., None]
    colour = mix(colour, rgb(.93, .95, .98)*np.clip(1+.38*shade, .5, 1.1)[..., None], snow[..., None])

    # The sea: shelf water is turquoise over sand, and river mouths run brown.
    near = blur(land.astype(f4), max(2, 20//SMALL))
    shelf = blur(land.astype(f4), max(2, 7//SMALL))
    sea = rgb(.012, .055, .16) + (near**1.4*(.5+.8*clamp(.5+n1)))[..., None]*rgb(.02, .16, .20) + (shelf**2.2*clamp(.4+n1))[..., None]*rgb(.08, .30, .28)
    silt = sum(blob(lon+.35*n1, lat+.35*n1, x, y, r) for x, y, r in ((90.6,21.8,.9),(121.9,31.4,.7),(31.4,31.7,.35),(95.2,15.5,.6),(67.4,23.8,.5),(106.6,9.9,.5),(48.6,29.8,.4),(6,4.1,.4),(-49.6,.8,1.)))
    sea = mix(sea, rgb(.30, .30, .20), clamp(silt*.8)[..., None])
    river = mix(rgb(.06, .10, .13), rgb(.20, .17, .11), step(.4, .8, green)[..., None])
    colour = mix(colour, river, (water*.88)[..., None])
    small = step(12.8, 15., size)*step(.2, .5, green)
    colour = mix(colour, river, (small*.55)[..., None])
    # A shore is never a hard line from orbit: beach, surf and shallows run into each other over a cell or two.
    edge = blur(land.astype(f4), 1)
    out = mix(sea, colour, step(.32, .68, edge)[..., None])
    calm = .4*(1 - step(.15, 1.6, blur(steep, max(1, 8//SMALL))))
    return out, mix(calm, 1., step(.3, .7, 1-edge)), towns(lon, lat, land, green, z, up, belt)


def towns(lon, lat, land, green, z, up, belt):
    shore = blur(land.astype(f4), max(2, 12//SMALL))
    crowd = .45*step(60, 70, lon)*step(130, 120, lon)*step(16, 24, lat+8*step(100, 107, lon)) + .5*blob(lon, lat, 107, 12, 4, 6) + .5*blob(lon, lat, 121, 15, 3, 3)
    crowd += .75*step(112, 117, lon)*step(21, 24, lat) + .9*step(126, 130, lon)*step(30, 33, lat) + .5*blob(lon, lat, 100.5, 14.5, 2, 3) + .55*blob(lon, lat, 110.5, -7.2, 4, 1)
    crowd = clamp(crowd + .12)*step(.02, .2, green + belt)
    density = noise(lon, lat, 1.4, 6, 80, .62)
    hub = clamp((density*.8 + crowd*1.15 - .55 - shore*.25)*1.5)
    road = clamp(1 - abs(noise(lon, lat, 1.7, 4, 92))*13)
    speck = np.random.default_rng(7).random(lon.shape, dtype=f4)**5
    return clamp(hub*(road*.62 + speck + .12))*land*step(.8, .4, up)


# Storms: lon, lat, radius of the arms in degrees, spin
STORMS = [(-41, 23.5, 6.5, 1), (134.5, 20.5, 7.5, 1), (88.5, 13.8, 5.2, 1), (63, 9.5, 3.4, 1), (165, 26, 6, 1), (70, -16, 6, -1)]


def weather(lon, lat, land):
    """Cloud as crews see it: separate cumulus over sea and forest, storm clusters with blown-out anvils along the
    equator, broken decks off the west coasts, fronts in the north, thin jet cirrus over the desert, and a few cyclones."""
    x = lon + noise(lon, lat, .25, 5, 201)*1.6
    y = lat + noise(lon, lat, .25, 5, 202)*1.3
    rough = noise(lon, lat, 2.2, 6, 203, .62)
    fine = noise(lon, lat, 7., 4, 204, .6)
    qx, qy = lon + rough*.16 + fine*.05, lat + noise(lon, lat, 2.2, 5, 205, .62)*.16
    big = noise(x, y, .075, 3, 206, .55)
    mid = noise(x, y, .28, 4, 207, .55)
    dry = np.zeros_like(lon)
    for px, py, rx, ry, k in ((0,24,19,7,1.),(22,24,17,8,1.),(47,22,13,8,1.),(60,29,10,6,.95),(74,24,7,6,.75),(41,12,9,5,.6),(84,33,12,4,.7),(101,18,6,5,.55),(112,26,6,5,.4),(12,33,24,5,.7)):
        dry = np.maximum(dry, k*np.exp(-(((x-px)/rx)**2 + ((y-py)/ry)**2)**2))
    wet = clamp(.95 - dry)
    # Cumulus fields in patches and streets, the bigger puffs where the field is thickest.
    field = mid + .55*big + .4*noise(x, y, .9, 3, 208)
    puffs = np.maximum(np.maximum(worley(qx, qy, 1.5, 211, .4)*step(0, .6, field), .92*worley(qx+31, qy, 3.1, 212, .5)*step(-.3, .3, field)), .85*worley(qx, qy+17, 6.5, 213, .55))
    cumulus = step(.12, .7, puffs + .38*fine - .30 + .35*step(.1, 1., field))*step(-.35, .35, field)*step(.18, .6, wet)*.9
    # Deep convection: cauliflower cores inside a soft anvil blown to the west.
    belt = blob(0*lon, y, 0, 6.5, 1, 6.5) + .55*step(92, 100, lon)*step(26, 14, y)
    cluster = step(.42, 1.05, mid*.9 + big*.5 + belt*.6 + .22*rough - .16)*wet
    billow = 1 - abs(noise(qx, qy, 1.5, 5, 209, .55))
    storm = clamp(cluster*(.74 + .4*step(.3, 1., billow + .3*fine)))
    cumulus *= 1 - .7*cluster
    anvil = step(.25, .95, noise(x*.8 + y*.25, y*1.15, .35, 6, 210, .58)*.8 + mid*.6 + belt*.45 - .35)*wet*.5
    # Marine stratocumulus: closed cells with dark seams, and open rings further out.
    deck = clamp(step(-19, -24, x)*step(-44, -34, x)*step(16, 20, y)*step(35, 30, y) + step(9, 4, x)*step(-20, -12, x)*step(2, -4, y)) * (~land)
    cells = worley(qx, qy, 2.9, 214)*.75 + worley(qx+9, qy, 6.4, 215)*.35
    strato = step(.12, .62, cells + .15*fine)*step(-.5, .4, mid + big*.6)*deck*.85
    # Fronts: long bows of cloud, ragged behind and feathered ahead.
    bow = noise(x*.75 - y*.5, y*1.35, .085, 3, 216, .5)
    front = np.exp(-((bow-.08)/.13)**2)*step(23, 29, y)*(1-.55*dry)
    front *= clamp(.55 + .75*rough + .5*mid + .35*fine)
    # Cirrus: fibres along a jet across the desert, thin enough to see the ground.
    jet = lat - 24 - 5*np.sin((lon+18)*.045) - 1.6*noise(lon, lat, .09, 3, 217)
    u, v = lon*.9 + lat*.35 + rough*.25, lat - lon*.3 + rough*.20
    fibre = clamp(.45 + .9*noise(u*.3, v*1.5, .9, 5, 218, .62) + .3*fine)
    cirrus = np.exp(-(jet/1.9)**2)*step(-.35, .55, noise(lon, lat, .12, 4, 219))*fibre*.75
    cirrus = np.maximum(cirrus, .45*fibre*step(.45, 1., noise(x, y, .11, 4, 220)))
    cloud = 1 - (1-cumulus*.93)*(1-storm)*(1-anvil)*(1-strato)*(1-front*.95)*(1-cirrus)
    for cx, cy, size, spin in STORMS:
        dx, dy = (lon-cx)*np.cos(np.radians(cy)), lat-cy
        r = np.hypot(dx, dy)/size
        if r.min() > 2:
            continue
        near = r < 2.2
        d, a = r[near], np.arctan2(dy, dx)[near]*spin
        jag = rough[near]*.09 + fine[near]*.035
        wrap = a - 2.3*np.log(d+.05) + jag*2.2
        arms = .5+.5*np.cos(wrap*2) + .35*np.cos(wrap*5+1.7)
        core = step(.62, .16, d + jag*.5)
        body = clamp(core + step(1.7, .3, d)*step(.25, 1.2, arms + rough[near]*.6 + .35*fine[near]))
        gaps = step(.0, .7, abs(np.sin(wrap*3.5))+rough[near]*.5)*.24 + .76
        eye = step(.022, .05, d)
        clear = step(1.0, 1.75, d + .3*rough[near])
        cloud[near] = np.maximum(cloud[near]*mix(.35, 1., clear), body*gaps)*eye
    # Relief on the cloud tops themselves, so no deck is a flat white.
    return clamp(cloud*(.80 + .20*billow + .10*fine + .08*rough))


def detail():
    n = 1024
    y, x = np.mgrid[:n, :n].astype(f4) / n

    def tile(per, count, seed, gain=.55, ridged=False):                          # whole periods only, so it repeats
        total = norm = 0.
        for i in range(count):
            f = per << i
            g = np.random.default_rng(seed*17 + i).random((f, f), dtype=f4)
            u, v = x*f, y*f
            ix, iy = u.astype('i4'), v.astype('i4')
            a, b = u-ix, v-iy
            a, b = a*a*(3-2*a), b*b*(3-2*b)
            jx, jy = (ix+1) % f, (iy+1) % f
            q = mix(mix(g[iy, ix], g[iy, jx], a), mix(g[jy, ix], g[jy, jx], a), b)*2 - 1
            total = total + gain**i*(1-2*abs(q) if ridged else q)
            norm += gain**i
        return total*1.6/norm

    def level(a, r):                                                             # the same strength all over, so the repeat does not show
        wide = lambda q: blur(np.pad(q, 3*r, 'wrap'), r)[3*r:-3*r, 3*r:-3*r]
        a = a - wide(a)
        return a / np.sqrt(wide(a*a) + 1e-9)
    base = np.zeros((n, n), bool)
    for f in (4, 7):                                                             # outlets scattered evenly; the streams between them carry the rest
        q = np.random.default_rng(f).random((2, f, f))
        for i in range(f):
            for j in range(f):
                base[int((i+q[0, i, j])*n/f), int((j+q[1, i, j])*n/f)] = True
    z, _ = erode(drained(base, .02*tile(12, 6, 2, .8) + .05, True), (.012+.01*tile(5, 4, 3)).astype(f4), base, np.full((n, n), .10, f4), 45, 1., 'wrap')
    p = np.pad(z, 1, 'wrap')
    lean = .47*(p[1:-1, 2:]-p[1:-1, :-2]) - .17*(p[2:, 1:-1]-p[:-2, 1:-1])
    # Bent out of the grid's eight directions, and evened out twice so no lone hill stands out in the repeat.
    q = [((c + s*tile(6, 6, k, .62))*n % n) for c, s, k in ((y, .022, 8), (x, .022, 9))]
    i, j = (v.astype('i4') % n for v in q)
    a, b = (v - np.floor(v) for v in q)
    k, l = (i+1) % n, (j+1) % n
    lean = mix(mix(lean[i, j], lean[i, l], b), mix(lean[k, j], lean[k, l], b), a)
    relief = .5 + .5*np.tanh(level(np.tanh(level(lean.astype(f4), 15)*.8), 6)*.55)
    # Cloud heads: round puffs of three sizes with frayed rims.
    wx, wy = x + .012*tile(8, 5, 4), y + .012*tile(8, 5, 5)
    heads = 0.
    for f, k in ((14, .5), (31, .32), (67, .18)):
        r_ = np.random.default_rng(f).random((3, f, f), dtype=f4)
        best = np.zeros_like(x)
        ix, iy = np.floor(wx*f).astype('i4'), np.floor(wy*f).astype('i4')
        for i in (-1, 0, 1):
            for j in (-1, 0, 1):
                c = ((iy+j) % f, (ix+i) % f)
                d2 = (ix+i+r_[0][c]-wx*f)**2 + (iy+j+r_[1][c]-wy*f)**2
                best = np.maximum(best, 1 - d2/(.45+.7*r_[2][c])**2)
        heads = heads + k*best
    heads = level(heads + .16*tile(24, 5, 6), 40)
    even = lambda a: np.interp(a, np.sort(a.ravel())[::997], np.linspace(.04, .96, len(a.ravel()[::997]))).astype(f4)
    return np.stack([relief - relief.mean() + .5, even(heads), clamp(.5+.2*level(tile(20, 6, 7, .7), 60))], -1)


if __name__ == '__main__':
    png('orbit_detail.png', (clamp(detail())*255).astype('u1'))
    if os.environ.get('ONLY') == 'detail':
        raise SystemExit
    lon, lat, land, z, area, up = terrain()
    albedo, layers = np.empty((H, W, 3), 'u1'), np.empty((H, W, 3), 'u1')
    rng = np.random.default_rng(3)
    for top in range(0, H, 256):                                                  # in slabs with a margin, to spare memory
        a, b = max(0, top-72), min(H, top+328)
        colour, sea, lights = paint(*(q[a:b] for q in (lon, lat, land, z, area, up)))
        cloud = weather(lon[a:b], lat[a:b], land[a:b])
        keep = np.s_[top-a:top-a+min(256, H-top)]
        dither = rng.random((min(256, H-top), W, 3), dtype=f4)
        albedo[top:top+256] = clamp(colour)[keep]*254 + dither
        layers[top:top+256] = np.stack([cloud, sea, lights], -1)[keep]*254 + dither
        print('slab', top, flush=True)
    png('orbit_earth.png', albedo)
    png('orbit_weather.png', layers)
