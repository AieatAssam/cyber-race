"""Metre-scale Y-up component library. Run from the project root."""
import bpy, bmesh, os
from math import *
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
materials={}
verts=[]; faces=[]; tags=[]
def solid(rows,m):
    n=len(rows[0]); k=len(verts)
    for row in rows: verts.extend(row)
    faces.append(tuple(range(k,k+n)))
    for j in range(len(rows)-1):
        for i in range(n):
            a=k+j*n+i; b=k+j*n+(i+1)%n
            faces.append((a,b,b+n,a+n))
    faces.append(tuple(range(len(verts)-n,len(verts))))
    tags.extend([m]*(2+n*(len(rows)-1)))

def emit(name,bevel=0,sub=0):
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata([(x,-z,y) for x,y,z in verts],[],faces)
    slots=list(dict.fromkeys(tags))
    for m in slots: mesh.materials.append(materials.setdefault(m,bpy.data.materials.get(m) or bpy.data.materials.new(m)))
    for p,m in zip(mesh.polygons,tags):
        p.material_index=slots.index(m); p.use_smooth=bool(sub) or m in ('leaf','jacket','skin','hair','denim','silk','disc') or name in ('Drone','Duct','ExpressPod')
    bm=bmesh.new(); bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(mesh); bm.free()
    ob=bpy.data.objects.new(name,mesh); bpy.context.collection.objects.link(ob)
    if bevel:
        mod=ob.modifiers.new('Fillet','BEVEL'); mod.width=bevel; mod.segments=1 if name.startswith(('Bay','Barrier','Habitat','Fusion','LiftBase')) else 2
        ob.modifiers.new('Normals','WEIGHTED_NORMAL')
    if sub: ob.modifiers.new('Sculpt','SUBSURF').levels=sub
    bpy.context.view_layer.objects.active=ob
    for mod in list(ob.modifiers): bpy.ops.object.modifier_apply(modifier=mod.name)
    # Encode each luminous solid's distance to its centre in metres.
    # UV pairs keep the offset continuous across split normals and bevels.
    if any(m in slots for m in ('ice','pink','white','amber','red','guide','cabinLight')):
        bm=bmesh.new(); bm.from_mesh(mesh)
        xy=bm.loops.layers.uv.new('offset_xy')
        zw=bm.loops.layers.uv.new('offset_z')
        for v in bm.verts:
            if v.tag: continue
            connected=[v]; v.tag=True
            for a in connected:
                for edge in a.link_edges:
                    b=edge.other_vert(a)
                    if not b.tag: b.tag=True; connected.append(b)
            lo=Vector([min(a.co[i] for a in connected) for i in range(3)])
            hi=Vector([max(a.co[i] for a in connected) for i in range(3)])
            for a in connected:
                x,z,y=a.co-(lo+hi)*.5
                for loop in a.link_loops:
                    loop[xy].uv=(x,1-y)
                    loop[zw].uv=(-z,1)
        bm.to_mesh(mesh); bm.free()
    verts.clear(); faces.clear(); tags.clear()
    return ob

def angles(n): return [tau*i/n for i in range(n)]
def tube(a,b,r,m,n=6,end=None):
    u=(Vector(b)-Vector(a)).normalized()
    v=u.orthogonal().normalized(); w=u.cross(v)
    solid([[Vector(p)+radius*(v*cos(t)+w*sin(t)) for t in angles(n)] for p,radius in [(a,r),(b,end or r)]],m)
def ball(x,y,z,a,b,c,m,n=10):
    solid([[(x+a*cos(t)*cos(h),y+b*sin(h),z+c*sin(t)*cos(h)) for t in angles(n)] for h in [-1.55,-1,-.5,0,.5,1,1.55]],m)
def ring(r,y,w,h,m,n=48):
    for t in angles(n):
        solid([[(a*cos(u),y+b,a*sin(u)) for a,b in [(r-w,-h),(r+w,-h),(r+w,h),(r-w,h)]] for u in (t,t+tau/n)],m)
def box(x,y,z,w,h,d,m,rot=0):
    solid([[(a*cos(rot)-b*sin(rot),y+i*h/2,a*sin(rot)+b*cos(rot)) for a,b in [(x+j*w/2,z+k*d/2) for j,k in [(-1,-1),(1,-1),(1,1),(-1,1)]]] for i in [-1,1]],m)
A,D,G,I,W,L='alloy','dark','glass','ice','amber','leaf'
# Small folded, rounded leaf clusters. Solid silhouettes avoid alpha sorting.
def spray(center,t,r,tilt):
    base=Vector(center)
    axis=Vector((cos(t),tilt,sin(t)))*r
    wing=Vector((-sin(t),.32*sin(3*t),cos(t)))*r*.38
    k=len(verts)
    verts.extend([base,base+axis*.38+wing,base+axis*.84+wing*.69,base+axis,
                  base+axis*.84-wing*.69,base+axis*.38-wing,base+axis*.54+Vector((0,r*.24,0))])
    for j in range(6):
        faces.append((k+j,k+(j+1)%6,k+6)); tags.append(L)

def tree(x,y,z,s,sprays=False):
    kind=int(abs(x*5+z*3))%3
    height=[3.6,4.65,3.1][kind]*s
    tube((x,y,z),(x,y+height,z),.119*s,D,8,.028*s)
    for i in range(12):
        a=i*2.4+x; h=(i+1)/12
        r=[1.22,.75,1.43][kind]*(1-h**3)*s
        tip=Vector((x+r*cos(a),y+height*(.51+.49*h),z+r*sin(a)))
        root=Vector((x,tip.y-.76*s,z))
        joint=root.lerp(tip,.52)-Vector((0,.14*s,0))
        tube(root,joint,.059*s,D,5,.036*s)
        tube(joint,tip,.038*s,D,5,.014*s)
        for j in range(8 if sprays else 3):
            t=j*2.4+i
            bud=tip+Vector((cos(t),.6*sin(4*t)+.31,sin(t)))*s*.46
            if sprays: tube(tip,bud,.019*s,D,4,.006*s)
            for k in range(17 if sprays else 6):
                angle=k*2.4+t
                spray(bud,angle,s*(.34+.19*sin(angle*7)**2)* ([.62,.54,.69][kind] if sprays else 1.13),
                      .24+.71*cos(k*3.7+t)+[0,.55,-.36][kind])
def skin(stations,m=G,n=8):
    solid([[(x+r*cos(t+rot),y,z+r*sin(t+rot)) for t in angles(n)] for y,r,rot,x,z in stations],m)

# A flared transfer floor carries the inset storeys and hides plant equipment.
skin([(0,19.8,pi/8,0,0),(1.35,20.3,pi/8,0,0),(4,16.1,pi/8,0,0)],D)
for j in range(5):
    y=1.2+j*.48
    skin([(y,20.8-j*.78,pi/8,0,0),(y+.13,20.8-j*.78,pi/8,0,0)],A)
ring(19.9,.84,.21,.12,W,16)
emit('Transfer')
# Hydroponic floors. Ovoid plan, bowed glasshouse, grow lights and drip rails.
for y,r,m,h in [(0,21,A,1.1),(1.1,20.8,'pink',.18),(1.28,18.4,G,2.72)]:
    skin([(y,r,0,0,0),(y+h,r-.5,0,0,0)],m,16)
ring(19.4,1.7,.85,.5,L,24)
for t in angles(16):
    tube((19*cos(t),1,19*sin(t)),(18*cos(t+.07),4,18*sin(t+.07)),.19,A,5)
    ball(19.65*cos(t),2.25,19.65*sin(t),1.28,.79,1.29,L,7)
emit('Farm')
# Recessed shopping gallery, paired edge trims and roof buttresses.
box(5,2.5,0,4,5,7.4,G)
box(3.4,.15,0,6.6,.66,7.45,D)
box(.13,.28,0,.33,.25,7.4,'pink')
box(.19,1.47,0,.17,.1,7.4,A)
for z in [-3.48,0,3.48]:
    tube((.2,.4,z),(.2,1.5,z),.074,A)
    tube((2.4,.45,z),(3,4.66,z),.15,A)
emit('Gallery',.033)
for style in range(5):
    for lod in range(3):
        def profile(y,r=1):
            return (y,19.6*r,pi/8+(y*pi/64 if style==1 else 0),0,0)
        steps=8 if style==1 and lod<2 else 1
        skin([profile(32*i/steps) for i in range(steps+1)])
        if lod<2:
            for j in range(0,8,1 if not lod else 4):
                y=j*4
                skin([profile(y,1.045),profile(y+(.95 if style==2 else .42),1.045)],'stone' if style==2 else A)
                if style==3 and j%4==0:
                    ring(19,y,2,.52,A,24); ring(20,y+.85,.85,.56,L,24)
                    if not lod:
                        for t in angles(8): tree(20*cos(t),y+1,20*sin(t),.77)
            for t in angles(8):
                if style==1:
                    for j in range(8):
                        def edge(k): return (19.9*cos(t+pi/8+k*pi/16),k*4,19.9*sin(t+pi/8+k*pi/16))
                        tube(edge(j),edge(j+1),.41,A)
                else:
                    box(7.35,16,18,.85,32,1.25,A,t)
                    if not lod:
                        for x in range(-6,7,2):
                            box(x,16,18.25,.19 if style!=2 else .67,32,.83 if style else .47,'stone' if style==2 else A,t)
                        if style==2:
                            for j in range(6): box(0,26+j*.72,19,14,.28,1.6,D,t)
                        if style==0:
                            for y in [8,24]:
                                box(0,y,19,10,.35,2.1,A,t)
                                box(0,y+1,20,10,.14,.15,I,t)
                    if style==4:
                        for d in [-1,1]:
                            tube(((19*cos(t)-d*7*sin(t)),0,19*sin(t)+d*7*cos(t)),(19*cos(t)+d*7*sin(t),32,19*sin(t)-d*7*cos(t)),.58,A)
            ring(19.7,1.1,.24,.12,W if style%2 else I,8 if style==1 else 24)
        emit(f'Bay{style}L{lod}',.047 if not lod and style!=3 else 0)
for i in range(6):
    for lod in range(3):
        steps=[24,12,6][lod]
        for side in ([-1,1] if i==2 else [0]):
            def level(j,scale=1):
                f=j/steps
                radius=[20-13*f,18,8,14+4*sin(3*pi*f),21-17*f,20-18*f**.7][i]
                return (f*200,radius*scale,pi/8+f*(2 if i==1 else 0),side*(10+2*cos(f*tau))+(5*sin(f*pi*3) if i==3 else 0),0)
            skin([level(j) for j in range(steps+1)],G,4 if i==4 else 8)
            if i==3 and lod<2:
                for d,y in [(-1,47),(1,111),(-1,179)]:
                    box(d*10,y,0,24,9,14,D)
                    for k in [-4,4]: box(d*10,y+k,0,24.5,.55,14.5,W)
                    for z in [-6,6]: tube((0,y-20,z),(d*21,y-4,z),.6,A)
            if i==4 and lod<2:
                for y in range(12,198,16):
                    radius=22-y*.085
                    for t in angles(8): ball(.85*radius*cos(t),y+1,.85*radius*sin(t),3,2.6,3,L,6)
            if lod<2:
                for j in range(steps):
                    a=level(j,1.09)
                    skin([a,(a[0]+1.3,*a[1:])],A if j%4 else W,4 if i==4 else 8)
                    for k in angles(8 if lod==0 and i!=4 else 4):
                        def point(q):
                            y,r,t,x,z=level(q,1.02)
                            return (x+r*cos(t+k),y,r*sin(t+k))
                        tube(point(j),point(j+1),.43,A,5)
        if i==2:
            for y in [70,154,188]: box(0,y,0,22,7,8,A); box(0,y,4,22,.5,.5,I)
        if i in (0,5): tube((0,198,0),(0,239,0),2,A,8,.18)
        emit(f'Icon{i}L{lod}')
for i in range(4):
    skin([(0,18,0,0,0),(4,16,0,0,0)],D)
    for j in range(5): ring(17,j*.8,.7,.15,A,16)
    if i==0:
        ring(13,4.2,.26,.1,I)
        for x in [-3,3]: box(x,4.2,0,1,.2,11,'white')
        box(0,4.2,0,6,.2,1,'white')
    if i==1:
        for t in angles(12):
            tube((16*cos(t),3,16*sin(t)),(6*cos(t+.55),22,6*sin(t+.55)),.46,A)
        tube((0,4,0),(0,49,0),2,I,8,.12)
    if i==2:
        for t in angles(12): tree(12*cos(t),4,12*sin(t),1.3)
    if i==3:
        for x in [-8,0,8]:
            box(x,7,0,6,7,13,A)
            tube((x,10,0),(x,25+x,0),.38,D)
            ball(x,25+x,0,.5,.5,.5,'red')
        for y in [6,12]: box(0,y,9,23,.4,.4,W)
        for x in [-11,11]: box(x,9,9,.4,6,.4,W)
    emit('Roof'+str(i))
skin([(0,21,0,0,0),(3,21,0,0,0),(10,18,0,0,0)],G)
for t in angles(16): tube((21*cos(t),0,21*sin(t)),(18*cos(t),10,18*sin(t)),.7,A)
ring(19,9,2,.48,W)
emit('Lobby')
for name,r in [('Habitat',51),('Fusion',52),('LiftBase',25)]:
    ring(r,0,6,3.7,D,96)
    for y in [-3,2]:
        ring(r,y,6.6,.46,A,96); ring(r,y+.55,6.55,.13,I if name=='Habitat' else W,96)
    for t in angles(64):
        box(r,0,0,14,9,1,A,t)
        box(r,4.5,0,10,.4,.7,W,t)
        box(r,0,2,12.35,1.1,2.2,'white' if name=='Fusion' else A,t)
    emit(name)
for x in [-9.94,9.94]: box(x,0,0,.12,42,.42,A)
box(0,0,0,19.95,41.98,.28,'mirror')
emit('Mirror',.04)
for x in [-1,1]:
    tube((x*2,-1,0),(x*1.7,1,0),.4,A)
    box(x*2,1,0,.35,.25,9,I)
box(0,0,0,4.6,1.65,9,D)
emit('Guide',.13)
solid([[(2.17*r*cos(t),1.66*r*sin(t),z) for t in angles(12)] for z,r in [(-8,.55),(-6,1),(6,1),(8,.55)]],A)
for x in [-1,1]:
    for j in range(-5,6,2):
        box(x*2.12,.18,j,.18,1.32,1.86,D)
        box(x*2.22,.29,j,.058,.82,1.64,'cabinLight')
        box(x*2.26,.21,j,.06,1.14,.09,A)
        box(x*2.26,.08,j+.44,.065,.44,.34,D)
    box(x*1.89,1,0,.16,.14,12,I)
    for z in [-8,8]:
        box(x*.85,.18,z,.24,.75,.18,'red')
    box(2.14*x,-.58,0,.22,.14,13,W)
    box(1.56*x,-1.3,0,.39,.5,13,D)
emit('Train',.09)
ball(0,0,0,1.8,1.6,4,'airframe',18)
ball(0,.58,-1,1.7,1.27,3.2,'windscreen',18)
for d in [-1,1]:
    tube((d,0,0),(6*d,0,0),.47,A)
    tube((d,0,2),(2*d,2.4,3.3),.49,A,6,.14)
    # Weld the two cycles before subdivision. Separate capped segments
    # pinch down to a string of bright beads at the joins.
    def hub(a): return (6*d+2.2*cos(a),0,2.2*sin(a))
    start=len(verts)
    for a in angles(40):
        for b in angles(8):
            r=2.2+.21*cos(b)
            verts.append((6*d+r*cos(a),.21*sin(b),r*sin(a)))
    for j in range(40):
        for k in range(8):
            faces.append(tuple(start+(row%40)*8+col%8 for row,col in
                               [(j,k),(j+1,k),(j+1,k+1),(j,k+1)]))
            tags.append('rotorLamp')
    for t in angles(4): tube((6*d,0,0),hub(t),.12,D)
    ball(d*6,.05,0,.52,.43,.52,A)
    tube((d*6,-.05,0),(d*6,.045,0),2.21,'disc',40)
    ball(8.36*d,0,0,.23,.15,.24,'red' if d<0 else I)
    for j in range(-2,3):
        ball(1.69*d,.31,j*.93,.19,.48,.39,'windscreen')
        ball(1.759*d,.38,j*.93,.13,.32,.29,'cabinLight')
    tube((1.66*d,-.37,-2.34),(1.66*d,-.37,2.33),.059,I,8)
    tube((1.56*d,-.69,-2.58),(1.56*d,-.69,2.74),.134,'airframe',10)
    tube((.39*d,-.62,-3.36),(1.41*d,-.52,-2.32),.108,'airframe',10)
    tube((.32*d,1.19,-3.16),(1.5*d,1.14,-.67),.086,'airframe',10)
    tube((d*1.63,.12,-2),(d*.52,1.81,-1.8),.072,A)
    ball(d*.73,-.48,-3.37,.29,.18,.33,'white')
    for k in range(3):
        tube((d*(.16+.47*k),1.36,-3.7+.15*k),(d*(.24+.52*k),.09,-4.29+.28*k),.052,'airframe',8)
    tube((d*1.49,.33,-2.7),(d*.17,.14,-4.33),.068,'airframe',10)
ball(0,.74,-2.11,1.57,1.04,2.23,'windscreen',16)
emit('Shuttle',0,1)
ball(0,0,0,.49,.26,.4,'airframe',12)
ball(0,0,.37,.16,.105,.08,I)
for d in [-1,1]:
    tube((d*.52,-.12,0),(d*.52,.08,0),.29,D,16)
    tube((d*.52,.079,0),(d*.52,.12,0),.19,A,16)
    ball(d*.71,0,.12,.068,.032,.048,'red' if d<0 else I)
ball(0,.09,-.19,.4,.23,.31,'windscreen')
emit('Drone',0,1)
ball(0,0,0,.42,.26,1.18,'airframe',14)
ball(0,.128,.23,.36,.29,.71,'windscreen',14)
for x in [-1,1]:
    tube((x*.37,0,-.74),(x*.37,0,.74),.046,W,10)
    for z in [-.87,.87]:
        tube((0,0,z),(x*.49,0,z),.081,A)
        tube((x*.49,-.09,z),(x*.49,.08,z),.22,A,12)
        tube((x*.49,-.12,z),(x*.49,-.1,z),.18,I,12)
emit('Beacon',.018)
box(0,.52,0,.72,1.2,4.28,D)
box(0,1.19,0,.87,.17,4.23,A)
for d in [-1,1]:
    box(d*.55,.07,0,.51,.18,4.3,'stone')
    box(d*.38,.78,0,.12,.21,4.15,A)
    box(d*.47,.84,0,.08,.142,4.17,I)
    for j in range(6): box(d*.39,.41,j*.59-1.5,.12,.26,.13,A)
tube((0,1.37,-2.14),(0,1.37,2.14),.071,A,10)
for z in (-1.8,0,1.8): tube((0,1,z),(0,1.37,z),.093,D,8)
emit('Barrier',.036)
box(0,.55,0,.81,1.29,4.33,D)
box(0,.85,0,1,.09,4.25,I)
emit('RailFar')
for d in [-1,1]:
    tube((13*d,-2,0),(12*d,8,0),1,A,8,.52)
    tube((12*d,8,0),(7*d,11,0),.57,A)
    tube((11.6*d,1,.6),(11.4*d,7,.6),.125,I)
    box(d*15,2,0,4.8,4,7,D)
    for j in range(6): box(d*15,1+j*.43,3.5,4,.18,.51,A)
tube((-12,11,0),(12,11,0),.82,D,8)
for x in range(-10,11,2): tube((x,11,0),(x+1,12.4,0),.117,A,8)
tube((-11,12.4,0),(11,12.4,0),.21,A,12)
emit('Portal',.09)
tube((0,0,0),(0,9,0),.27,A,8,.11)
tube((0,9,0),(-4,8.8,0),.13,A)
tube((-2,8.77,0),(-4,8.67,0),.078,I)
ball(-3,8.8,0,1.27,.16,.38,D)
tube((0,0,0),(0,1,0),.39,D,12,.26)
emit('Mast',.028)
box(0,0,-.56,22,14,.84,D)
for x in [-11,11]: tube((x,-8,0),(x,8,0),.25,A)
emit('Frame',.19)
box(0,0,0,12,1.4,5,A)
for j in range(-4,5,2): tree(j,.7,sin(j),1+.27*cos(j),True)
for i in range(21):
    x=5.72*sin(i*8.1)
    for j in range(3+i%5):
        for side in [-1,1]:
            base=(x+.09*sin(j*2+i),.74-j*.32,side*2.54)
            if j==0: tube((x,.49,side*2.53),(x,.81,side*2.53),.22,D,8,.31)
            for k in range(7): spray(base,k*2.4+j,.36,-.9+.58*sin(k))
# Climbing jasmine on two trellises above the outer planter lips.
for x in (-5.4,5.4):
    for i in range(2):
        tube((x+i*.36,.68,-1.8),(x+i*.36,3.2,-1.8),.032,A)
    for j in range(15):
        base=(x+.18+.2*sin(j*.74),.74+.16*j,-1.8)
        for k in range(4): spray(base,j+k*1.57,.27,.57*sin(k+j))
emit('Garden')
for d in [-1,1]:
    box(0,d*3,0,24,.6,5,A)
    box(0,d*2.58,2.51,24,.11,.15,W)
    for j in range(-12,12,4): tube((j,-3,d*2.5),(j+4,3,d*2.5),.23,A)
box(0,0,0,24,5.6,4.6,D)
emit('Bridge')
# Tapered pier and split saddle beneath the cross-town lines.
skin([(0,7,0,0,0),(10,4,0,0,0),(90,3.5,0,0,0),(100,5.5,0,0,0)],'stone')
for t in angles(6):
    tube((5*cos(t),0,5*sin(t)),(4*cos(t),100,4*sin(t)),.48,A)
emit('Pier')
skin([(-10,4,0,0,0),(-3,10,0,0,0),(0,11,0,0,0)],D,12)
for y in [-3,-1]: ring(10,y,.5,.18,W,12)
for d in [-1,1]:
    tube((d*3,-10,0),(d*9,-1,0),.88,A)
    tube((d*9,-1,0),(d*9,6,0),.42,A)
    ball(d*9,6,0,.43,.43,.43,'red')
emit('Saddle',.08)
# organic lofts and morphs
solid([[(x,y+r*cos(t),r*sin(t)) for t in angles(24)] for x,y,r in [(-31,1,.26),(-26,1,1.25),(-19,0,1.45),(-10,0,4),(1,0,6.2),(12,0,6.75),(19,1,5),(22,1,2),(22,1,.1)]],G)
for d in [-1,1]:
    for path in [[(-26,1,0,4),(-28,1,4,3),(-31,2,9,1.6),(-34,4,13,.11)],[(6,0,4,4),(3,-3,8,3),(-5,-7,13,1.5),(-10,-7,16,.15)]]:
        solid([[(x+r*cos(t),y+.29*r*sin(t),z*d) for t in angles(10)] for x,y,z,r in path],G)
tube((-4,4,0),(-10,9,0),2,G,8,.29)
ob=emit('Whale',0,2)
ob.shape_key_add(name='Basis')
for v in ob.shape_key_add(name='Dive').data: v.co.z+=7*max(0,(-v.co.x-6)/28)**2
ball(0,1,0,24,26,17,G,20)
ball(0,-11,14,11,10,13,G)
ball(0,-9,25,5,3,3,D)
for d in [-1,1]:
    for path in [[(13,12,0,15),(19,26,-2,9),(28,48,-4,.3)],[(12,-4,2,15),(23,-7,4,9),(34,0,0,.5)],[(10,-7,3,14),(21,-15,3,7),(28,-20,0,.3)]]:
        solid([[(d*(x+cos(t)*r),y,z+r*sin(t)) for t in angles(12)] for x,y,z,r in path],G)
    tube((4*d,2,17),(20*d,11,11),2.1,'white',10,.47)
    tube((5*d,-1,17),(18*d,4,13),1.6,I,10,.3)
ob=emit('Fox',0,2)
ob.shape_key_add(name='Basis')
for v in ob.shape_key_add(name='Listen').data:
    # Pivot the snout as the ears follow through.
    v.co.x+=max(0,v.co.z-19)*.29
    x,y=v.co.x,v.co.y
    v.co.x=x*cos(.13)-y*sin(.13)
    v.co.y=y*cos(.13)+x*sin(.13)
# dashboard & yoke
for j in range(-32,32):
    def dash(k): return (k*.035,-.43+.055*(k/32)**2,-.64+.19*(k/32)**2)
    if j==-32: solid([[(x,y+.103*cos(t),z+.107*sin(t)) for t in angles(24)] for x,y,z in map(dash,range(-32,33))],'carbon')
    for dy,m in [(.088,A),(.099,I)]:
        tube(Vector(dash(j))+Vector((0,dy,.046)),Vector(dash(j+1))+Vector((0,dy,.046)),.004,m)
box(0,-.366,-.536,.47,.156,.045,D)
ball(0,-.299,-.64,.138,.021,.06,A)
for d in [-1,1]:
    tube((d*1.18,-.5,-.66),(d*.49,.94,-.69),.065,'carbon',12)
    tube((d*1.12,-.5,-.634),(d*.43,.94,-.664),.009,A)
    ball(.54*d,-.42,-.29,.15,.22,.14,'carbon')
    for j in range(6): box(d*(.084+j*.021),-.335,-.51,.015,.006,.006,I if j<4 else W)
for d in [-1,1]:
    for j in range(6): box(d*.35,-.45+j*.012,-.49,.20,.004,.013,A)
    tube((d*.165,-.37,-.446),(d*.143,-.244,-.45),.014,A)
    box(d*.144,-.253,-.431,.029,.007,.006,I)
emit('Cabin',.005)
ball(0,-.048,0,.092,.052,.041,'carbon')
for d in [-1,1]:
    tube((0,-.05,0),(d*.2,-.02,0),.033,A)
    solid([[(d*(x+r*cos(t)),y,r*sin(t)) for t in angles(12)] for x,y,r in [(.19,-.11,.016),(.213,-.04,.027),(.205,.07,.027),(.18,.126,.025),(.14,.139,.018),(.136,.138,.008)]],'carbon')
    for j in range(4): ball(d*(.12+j*.018),-.023,.034,.006,.006,.005,W)
    tube((d*.146,.133,0),(d*.16,.128,0),.021,'red')
for j in range(-1,2): tube((j*.012,-.051,.042),(j*.012+.007,-.031,.042),.003,I)
emit('Yoke',0,1)
# Fluted lighthouse and staggered residential orchard, with occupied sky lobbies.
for style in range(2):
    skin([(0,13,0,0,0),(208,9,0,0,0)],D,12)
    for j in range(6):
        y=j*32
        a=j*.21 if style else 0
        r=16+3*sin(j*1.5) if style else 20-j
        skin([(y,r-2,a,0,0),(y+4,r,a,0,0),(y+30,r,a,0,0)],G,6 if style else 16)
        ring(r,y+30,.84,1,A,24)
        ring(r+.2,y+29,.76,.32,'pink' if style else I,24)
        for t in angles(6 if style else 12):
            box(r-.4,y+16,0,1.6,30,.76,A,a+t)
    for t in angles(6):
        tube((14*cos(t),190,14*sin(t)),(6*cos(t+.35),221 if style else 241,6*sin(t+.35)),1.3,A,6,.35)
    ring(10,205,1,.76,W)
    emit('Orchard' if style else 'Spire')

# Walk-in retail bay, service ducts, lit recessed counter and scalloped canopy.
box(0,2,-2,7.9,5,3,D)
box(0,2,-.46,6.8,3,.12,'cabinLight')
for x in range(-3,4):
    box(x,1.9,-.28,.085,3.5,.3,A)
    box(x,1,.28,.93,1.2,1,D)
    box(x,1.65,.28,.95,.1,1.16,A)
    for j in range(3): tube((x+.27*j-.3,1.7,.55),(x+.27*j-.3,1.89+j*.08,.55),.075,W)
for i in range(12):
    x=i*.65-3.575
    box(x,3.68,.54,.65,.18,2.5,D if i%2 else 'pink')
    box(x,3.47,1.76,.65,.35,.08,D if i%2 else 'pink')
for x in [-3.8,3.8]:
    tube((x,0,1.54),(x,3.6,1.54),.08,A)
    for i in range(2): ball(x,2.15+i*.68,1.8,.31,.37,.31,W)
for i in range(3): tube((-4,4.25+i*.46,0),(4,4.25+i*.46,0),.185,A,10)
emit('Kiosk')

# Local +Z faces the race. Different hand positions share a shoulder pivot.
for pose in range(8):
    width=[1,.94,1.07,.89,1.13,.97,1,.95][pose]
    for d in (-1,1):
        leg=(.081 if pose in (2,3,5) else .102)*d*width
        if pose==7:
            tube((leg,.91,0),(leg,.91,.435),.106,'denim',10,.083)
            tube((leg,.94,.43),(leg,.55,.38),.083,'denim',10,.061)
            ball(leg,.51,.43,.077,.066,.148,'hair',10)
        else:
            solid([[(leg*(1+.24*(1-h))+r*cos(t),h,.021*sin(h*3)+r*sin(t)*(.78 if h>.53 else 1)) for t in angles(9)]
                   for h,r in [(.09,.065),(.14,.078),(.18,.069),(.4,.082),(.46,.076),(.49,.09),(.53,.082),(.77,.09),(.92,.08)]],'denim')
            ball(leg*1.24,.072,.054,.078,.069,.146,'hair',8)
        shoulder=(.188*d*width,1.37,0)
        raised=pose==1 or (pose==0 and d>0)
        elbow=(d*(.34 if raised else .247)*width,1.58 if raised else 1.10,.068)
        hand=(d*.39,1.89,.15) if raised else [(d*.23,.89,.16),None,(d*.215,1.29,.26),(d*.075,1.21,.31),(d*.17,1.03,.34),(d*.24,.865,.04),(d*.24,.87,.05),(d*.145,1.04,.33)][pose]
        if pose==7: elbow=(d*.23,1.14,.13)
        for start,end,r,q in [(shoulder,elbow,.096,.073),(elbow,hand,.074,.049)]:
            a=Vector(start); b=Vector(end); u=(b-a).normalized()
            v=u.orthogonal().normalized(); w=u.cross(v)
            solid([[a.lerp(b,f)+(v*cos(t)+w*sin(t))*(r+(q-r)*f+fold)*width for t in angles(10)]
                   for f,fold in [(-.07,-.014),(.1,.005),(.52,0),(.68,.008),(.74,-.005),(.84,.007),(.94,.001),(1,-.006)]],'denim' if pose in (0,3,6) else 'jacket')
        ball(*shoulder,.094*width,.094,.094,'jacket',8)
        u=(Vector(hand)-Vector(elbow)).normalized()
        palm=Vector(hand)+u*.042
        ball(*palm,.033,.044,.039,'skin',10)
        for k in range(4):
            knuckle=palm+Vector((0,0,(k-1.5)*.018)) if abs(u.y)>.65 else palm+Vector(((k-1.5)*.018,0,0))
            tube(knuckle,knuckle+u*(.069-.011*abs(k-1.5))-Vector((d*.018,0,0)),.011,'skin',5,.008)
        tube(palm,palm+Vector((-d*.048,.019,.04)),.018,'skin',6,.011)
    hem=[.87,.81,.52,.89,.79,.37,.85,.82][pose]
    flare=[.215,.245,.283,.205,.25,.325,.22,.213][pose]
    if pose in (0,3,6,7):
        tube((0,.83,0),(0,.95,0),.193,'denim',16,.17)
    if pose in (0,6):
        tube((0,.85,0),(0,.91,0),.222,'silk',16)
    if pose in (3,5,7):
        tube((-.17,1.4,.132),(.171,.96,.157),.026,'hair',8)
        ball(.18,.98,.153,.11,.094,.062,'silk',12)
    solid([[(w*width*cos(t),h+.013*sin(3*t+h*16),w*.75*sin(t)) for t in angles(16)] for h,w in
           [(hem,flare),(hem+.043,flare-.006),(.94,.232),(.99,.219),(1.022,.199),(1.064,.21),(1.13,.205),(1.31,.246),(1.38,.225),(1.43,.192),(1.47,.104)]],'silk' if pose in (3,7) else 'jacket')
    tube((0,1.39,0),(0,1.57,0),.068,'skin')
    tube((0,1.395,0),(0,1.495,0),.126,'silk',12,.107)
    solid([[(w*cos(t),h,z+r*sin(t)) for t in angles(16)] for h,w,r,z in
           [(1.49,.038,.047,.058),(1.52,.074,.081,.032),(1.59,.096,.103,.018),(1.68,.099,.113,.008),(1.74,.079,.09,0),(1.77,.034,.039,0)]],'skin')
    ball(0,1.704,-.019,.112,.095,.126,'hair',14)
    ball(0,1.627,-.062,.104,.109,.077,'hair',10)
    if pose==3: ball(.047,1.757,-.104,.071,.072,.067,'hair')
    if pose in (2,3,6): ball(0,1.59,-.112,.118,.183,.089,'hair')
    if pose in (1,4): ball(0,1.65,-.065,.146,.187,.168,'jacket',14)
    for d in (-1,1):
        ball(.096*d,1.603,.004,.016,.031,.017,'skin',6)
        tube((.019*d,1.656,.122),(.077*d,1.65,.088),.008,'hair',6,.005)
        ball(.043*d,1.63,.111,.019,.004,.006,'hair',8)
    ball(0,1.604,.123,.015,.026,.019,'skin',8)
    ball(0,1.558,.115,.022,.004,.005,'hair',10)
    ball(0,1.551,.113,.018,.006,.006,'skin',10)
    if pose in (5,7):
        for d in (-1,1): ball(.098*d,1.568,-.047,.038,.158,.078,'hair',12)
        ball(0,1.69,.063,.107,.04,.069,'hair',12)
    if pose in (0,1,4,6):
        ball(0,1.636,.059,.117,.046,.092,'hair',16)
        ball(0,1.645,.067,.118,.011,.089,'silk',16)
    if pose==3: box(0,1.23,.32,.109,.184,.024,'hair')
    if pose==2:
        tube((.215,1.08,.26),(.215,2.28,.26),.012,'hair')
        solid([[ (.215+r*cos(t),h,.26+r*sin(t)) for t in angles(24)] for h,r in [(1.96,.69),(2.12,.54),(2.22,.31),(2.26,.03)]],'silk')
    emit('Fan'+str(pose))
tube((0,0,-.5),(0,0,.5),.5,A,10)
emit('Duct')
ball(0,0,0,.5,.48,.49,D,8)
ball(-.11,.31,0,.26,.43,.42,A,8)
emit('ExpressPod')
ball(0,0,0,.5,.5,.5,D,10)
emit('Commuter',0,1)
# Continuous curved ribbons with paired vertex rails and normalized arc coordinates.
for j in range(49):
    for side in (-1,1): verts.append((side*.23,-j/48,0))
    if j:
        k=j*2
        faces.append((k-2,k-1,k+1,k)); tags.append('silk')
emit('Ribbon')

bpy.ops.export_scene.gltf(filepath=os.path.abspath('kits.glb'),export_format='GLB',export_apply=False,export_morph=True)
