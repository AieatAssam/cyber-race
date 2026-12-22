"""Shared background vehicles. Run blender -b --factory-startup --python tools/hekla_kit.py -- fleet"""
from math import copysign, cos, sin, pi, tau
from hekla_kit import (MW, MD, MS, EC, EW, EA, EB, beam, box, tube, sweep, circ, rect, hoop,
                       torus, sphere, disc, cr, grid, lathe, mnoise, emit, mark, spin, xform, TR, material)

def probe():
    """A survey satellite, 13 m across the arrays: crinkled foil bus, hinged cell banks on yokes, dish, horns and booms."""
    foil='foil_gold'; cell='solar_cell'
    material(foil,color=(.72,.4,.09),metal=.95,rough=.27)
    seed=0
    for w,h,d,cz in ((1.5,1.5,2.7,0),(1.1,.7,.7,1.65)):
        seed+=9; rows=[]
        for j in range(17):
            z=cz-d/2+d*j/16; ring=[]; e=.1 if j in (0,16) else 0
            for i in range(44):
                a=tau*i/44; x=copysign(abs(cos(a))**.3,cos(a)); y=copysign(abs(sin(a))**.3,sin(a))
                k=1-e+.055*mnoise.noise((x*4+seed,y*4,z*4.4))+.03*mnoise.noise((x*11,y*11+seed,z*12))
                ring.append((x*w/2*k,y*h/2*k,z))
            rows.append(ring)
        grid(rows,foil)
    for z in (-1.38,1.34): beam((0,0,z-.05),(0,0,z+.05),1.62,1.62,MW,c=.16)
    for s in (-1,1):
        beam((s*.7,0,0),(s*1.3,0,0),.14,.14,MS); disc((s*.82,0,0),.24,MS,18,'X',.16)
        for q in (-1,1): beam((s*1.25,0,0),(s*1.72,0,q*.95),.07,.07,MS)
        for j in range(3):
            x=s*(2.5+j*1.62)
            box(x,0,0,1.54,.035,2.5,cell)
            for z in (-1.27,1.27): box(x,0,z,1.58,.07,.05,MW)
            for q in (-.79,0,.79): box(x+q,-.03,0,.035,.05,2.5,MS)
            for z in (-.8,.8): tube((x-s*.86,0,z-.09),(x-s*.86,0,z+.09),.05,MS,10)
        box(s*6.62,0,1.2,.1,.1,.1,EB if s<0 else EC)
        tube((s*.55,-.6,-1.35),(s*.55,-.6,-1.62),.06,MD,14,r2=.15)
        tube((s*.5,.55,-1.4),(s*.62,.72,-1.85),.13,MD,16)
        box(s*.79,-.1,.35,.05,.72,1.1,MW); box(s*.81,-.1,.35,.03,.6,.06,MS)
    lathe([(0,1.32),(.4,1.36),(.8,1.5),(1.12,1.74),(1.16,1.76),(1.12,1.78),(.8,1.55),(.4,1.41),(0,1.37)],MW,44)
    lathe([(.34,1.),(.2,1.12),(.16,1.36)],MS,20)
    for i in range(3):
        a=tau*i/3; tube((.95*cos(a),1.62,.95*sin(a)),(0,2.35,0),.018,MS,6)
    lathe([(0,2.24),(.14,2.28),(.17,2.36),(.08,2.44),(0,2.45)],MD,18)
    tube((0,-.75,.3),(0,-3.,.3),.035,MS,10); sphere((0,-3.05,.3),.11,foil,14,8)
    tube((0,0,-1.4),(0,0,-1.95),.2,MD,24,r2=.42); disc((0,0,-1.93),.3,EA,20,'Z',.03)
    emit('Probe',24)

def build():
    # All craft face -Z. The separate fan mesh rotates about Y in the game.
    yellow = 'paint_hazard'
    cell = 'solar_cell'
    material(cell, color=(.025,.08,.26), metal=.58, rough=.22)
    mk = mark()
    beam((0,0,0),(.56,.1,2.55),.31,.09,MD)
    beam((.53,.1,2.4),(.6,.1,2.66),.34,.09,yellow)
    spin(mk,7)
    sphere((0,0,0),.45,MS)
    emit('Fan')
    # Heavy lift tiltrotor with a detachable insulated tank on a belly cradle.
    # The hull is a superellipse loft: flat flanks, round shoulders, no visible facets.
    hull = [(copysign(abs(cos(tau*i/36))**.62,cos(tau*i/36))*.5,copysign(abs(sin(tau*i/36))**.62,sin(tau*i/36))*.5) for i in range(36)]
    line = cr([(-8.4,.5,.4),(-8,1.6,1.1),(-6,3.5,2.7),(-3,4.2,3.7),(4,3.8,3.4),(7,2.1,2.),(10,.9,.75)],5)
    sweep([(0,0,q[0]) for q in line],hull,MW,scale=[(q[1],q[2]) for q in line])
    cab = cr([(-7.75,.3,.2),(-7.1,1.9,.9),(-5.9,2.9,1.5),(-4.5,3.,1.5),(-3.4,2.2,.5)],4)
    sweep([(0,.62+.12*(q[0]+7.75),q[0]) for q in cab],hull,MD,scale=[(q[1],q[2]) for q in cab])
    for z in (-2.4,-.4,1.6,3.6,5.6):
        k = min(range(len(line)),key=lambda i:abs(line[i][0]-z)); w,h = line[k][1],line[k][2]
        sweep([(0,0,z-.05),(0,0,z+.05)],hull,MD,scale=[(w+.05,h+.05)]*2)
        for s in (-1,1): box(s*w*.5,.35,z-1.,.1,.42,.62,EW)
    sphere((0,-1.45,-6.1),.42,MD,20,10)
    tank = cr([(-5.1,.05),(-4.9,.75),(-4.3,1.35),(-3.4,1.54),(4.4,1.54),(5.3,1.35),(5.9,.75),(6.1,.05)],4)
    sweep([(0,-2.35,q[0]) for q in tank],circ(1,32),yellow,scale=[q[1] for q in tank])
    for z in (-4,-2,3,5):
        hoop(1.55,rect(.28,.22),MS,-2.35,0,tau,24,z=z,closed=True)
    for s in (-1,1):
        beam((s,1,0),(s*8,1.2,1),3.5,.72,MW,c=.3)
        torus(2.96,.38,1.2,MW,40,8,cx=s*8,cz=1)
        torus(2.91,.085,.82,EC,40,6,cx=s*8,cz=1)
        beam((s*5.1,1,1),(s*10.8,1,1),.23,.19,MS)
        beam((s,0,6),(s*3,2.8,10),1.4,.63,MD,c=.2)
        box(s*3,2.8,10,.7,.25,.8,EB if s<0 else EC)
        for z in (-3,3):
            beam((s*1.8,0,z),(s*1.3,-3.2,z),.32,.26,MS)
            box(s*1.9,-.5,z,.15,.22,1.3,EW)
    emit('Lift')
    # Deep survey boat with pressure hull, twin shrouded screws and a sonar array.
    pod = cr([(-8,.7),(-7,1.75),(-5,2.45),(3,2.45),(6,1.62),(8,.65)],4)
    sweep([(0,0,q[0]) for q in pod],circ(1,40),yellow,scale=[q[1] for q in pod])
    for z in (-4,0,3): hoop(2.46,rect(.45,.17),MS,0,0,tau,32,z=z,closed=True)
    sphere((0,0,-6.2),2.08,MD,36,18)
    fin = cr([(1.6,-.3,.62,1.9),(3.2,.7,.5,1.6),(4.1,1.25,.42,1.35),(4.35,1.4,.12,.9)],4)
    grid([[(q[2]*cos(tau*i/28),q[0],q[1]+q[3]*sin(tau*i/28)) for i in range(28)] for q in fin],MW)
    box(0,4,2,3.8,.2,.4,EC)
    for s in (-1,1):
        beam((s,0,1),(s*5,0,4),2,.58,MW,c=.21)
        tube((s*4.6,0,2),(s*4.6,0,6),1,MS,20,r2=1.46)
        mk = mark()
        hoop(1.33,circ(.12,8),EC,0,0,tau,24,z=6,closed=True)
        xform(mk,TR(s*4.6,0,0))
        for z in (-4,-2,0,2): box(s*2.46,.1,z,.16,.27,.87,EC)
        disc((s*1.5,-.75,-7.44),.37,EW,16,'Z',.25)
    emit('Survey')
    # Interorbital tug with paired radiator wings and a pressurised cargo spine.
    tube((0,0,-13),(0,0,12),2.5,MW,44)
    tube((0,0,-16),(0,0,-13),1.3,MS,24,r2=2.5)
    for z in range(-12,13,4): hoop(2.56,rect(.61,.24),MS,0,0,tau,32,z=z,closed=True)
    for s in (-1,1):
        beam((s,0,2),(s*17,0,2),.6,.55,MS)
        for j in range(5):
            x=s*(5.7+j*2.52)
            box(x,0,2,2.46,.21,11,cell)
            for z in (-3.5,0,4,7.5): box(x,0,z,2.5,.28,.12,MW)
        box(s*17.3,0,2,.18,.27,11,EA)
        for y in (-1.7,1.7):
            tube((s*2.3,y,7),(s*2.3,y,14),1.23,MS,18)
            tube((s*2.3,y,14),(s*2.3,y,16),.77,MD,16,r2=1.46)
            disc((s*2.3,y,16),1.25,EC,20,'Z',.22)
        for z in (-9,-5,-1,3): box(s*2.52,0,z,.15,.3,2.8,EW)
    emit('Tug')
    probe()
