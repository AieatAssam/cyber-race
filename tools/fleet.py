"""Shared background vehicles. Run blender -b --factory-startup --python tools/hekla_kit.py -- fleet"""
from math import pi, tau
from hekla_kit import (MW, MD, MS, EC, EW, EA, EB, beam, box, tube, sweep, circ, rect, hoop,
                       torus, sphere, disc, emit, mark, spin, xform, TR, material)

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
    sweep([(0,0,z) for z in [-8,-6,-3,4,7,10]],rect(1,1,.22),MW,
          scale=[(1.6,1),(3.6,2.7),(4.2,3.7),(3.8,3.4),(2,2),(1,.8)])
    beam((0,.85,-7.5),(0,1.58,-4.5),3.5,1.32,MD,c=.47)
    tube((0,-2.35,-4),(0,-2.35,5),1.54,yellow,24)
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
    sweep([(0,0,z) for z in (-8,-7,-5,3,6,8)],circ(1,24),yellow,scale=[.7,1.75,2.45,2.45,1.62,.65])
    for z in (-4,0,3): hoop(2.46,rect(.45,.17),MS,0,0,tau,32,z=z,closed=True)
    sphere((0,0,-6.2),2.08,MD,24,12)
    beam((0,1,0),(0,4,2),1.2,2,MW,c=.42)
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
    tube((0,0,-13),(0,0,12),2.5,MW,32)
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
