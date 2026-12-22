"""City skyline towers, paper lanterns and the grandstand crowd, Y up, in metres.
blender -b --factory-startup --python tools/city_kit.py   (from the project root) -> city/city_kit.glb"""
import bpy, os
from math import *
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
materials={}
SKYLINE=('alloy','dark','stone')
V=[]; F=[]; T=[]; U=[]; U2=[]

def add(rows,m,uv,closed=True,caps=(True,True)):
    # Loft of point rows. uv(p) gives both UV pairs of a vertex.
    n=len(rows[0]); k=len(V)
    for row in rows:
        for p in row:
            V.append(Vector(p)); a=uv(V[-1]); U.append(a[0]); U2.append(a[1])
    for j in range(len(rows)-1):
        for i in range(n if closed else n-1):
            a=k+j*n+i; b=k+j*n+(i+1)%n
            F.append((a,b,b+n,a+n)); T.append(m)
    if caps[0]: F.append(tuple(range(k+n-1,k-1,-1))); T.append(m)
    if caps[1]: F.append(tuple(range(len(V)-n,len(V)))); T.append(m)

def emit(name,smooth=0):
    if name.startswith('Sky'): # frame, plant and stone share one cheap surface: UV.x 0 alloy, 1 dark, 2 stone
        for f,m in list(zip(F,T)):
            if m in SKYLINE:
                for v in f: U[v]=(SKYLINE.index(m),0)
        T[:]=['skyline' if m in SKYLINE else m for m in T]
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata([(p.x,-p.z,p.y) for p in V],[],F)
    slots=list(dict.fromkeys(T))
    for m in slots: mesh.materials.append(materials.setdefault(m,bpy.data.materials.new(m)))
    uv=mesh.uv_layers.new(name='a'); uv2=mesh.uv_layers.new(name='b')
    for p,m in zip(mesh.polygons,T):
        p.material_index=slots.index(m); p.use_smooth=bool(smooth)
        for li in p.loop_indices:
            v=mesh.loops[li].vertex_index
            uv.data[li].uv=(U[v][0],1-U[v][1]); uv2.data[li].uv=(U2[v][0],1-U2[v][1])
    if smooth: mesh.set_sharp_from_angle(angle=smooth)
    ob=bpy.data.objects.new(name,mesh); bpy.context.collection.objects.link(ob)
    print(name,sum(len(f)-2 for f in F))
    V.clear(); F.clear(); T.clear(); U.clear(); U2.clear()

def angles(n,off=0): return [off+tau*i/n for i in range(n)]
plain=lambda p:((0,0),(0,0))

# ---- Skyline towers: 200 m tall on a 40 m plot; city.gd stretches them. ----
def lit(c): return lambda p:((p.x-c[0],p.y-c[1]),(p.z-c[2],0))
def box(x,y,z,w,h,d,m,rot=0,bottom=False):
    rows=[[(x+a*cos(rot)-b*sin(rot),y+i*h/2,z+a*sin(rot)+b*cos(rot)) for a,b in ((-w/2,-d/2),(-w/2,d/2),(w/2,d/2),(w/2,-d/2))] for i in (-1,1)]
    add(rows,m,lit((x,y,z)) if m in LAMPS else plain,caps=(bottom or m in LAMPS,True))
LAMPS=('ice','amber','white','red','pink')
def shaft(plan,y0,y1,m='glass',top=None,cap='dark'):
    # Vertical or tapering prism with flat faces: plan(y) is a clockwise outline seen from above.
    a=plan if callable(plan) else lambda y:plan
    rows=[[(x,y,z) for x,z in a(y)] for y in (y0,y1)]
    if top: rows[1]=[(x,y1+top(x,z),z) for x,_,z in rows[1]]
    add(rows,m,plain,caps=(False,False))
    k=len(V)
    for p in rows[1]: V.append(Vector(p)); U.append((0,0)); U2.append((0,0))
    F.append(tuple(range(k,k+len(rows[1])))); T.append(cap)
def rect(w,d,cx=0,cz=0,notch=0,cham=0):
    w/=2; d/=2; n=notch
    if n: pts=[(-w,-d+n),(-w,d-n),(-w+n,d-n),(-w+n,d),(w-n,d),(w-n,d-n),(w,d-n),(w,-d+n),(w-n,-d+n),(w-n,-d),(-w+n,-d),(-w+n,-d+n)]
    elif cham: n=cham; pts=[(-w,-d+n),(-w,d-n),(-w+n,d),(w-n,d),(w,d-n),(w,-d+n),(w-n,-d),(-w+n,-d)]
    else: pts=[(-w,-d),(-w,d),(w,d),(w,-d)]
    return [(x+cx,z+cz) for x,z in pts]
def grow(pts,g):
    # Offset every edge outward by g and meet at the corners.
    out=[]
    for i,p in enumerate(pts):
        a,b,c=Vector(pts[i-1]),Vector(p),Vector(pts[(i+1)%len(pts)])
        n1=Vector((-(b-a).y,(b-a).x)).normalized(); n2=Vector((-(c-b).y,(c-b).x)).normalized()
        out.append(tuple(b+(n1+n2)*g/max(.35,1+n1.dot(n2))))
    return out
def belt(pts,y,h,g=.35,m='dark'):
    # Projecting course round the tower: louvred plant floor, cornice or lamp line.
    a=grow(pts,g); c=(0,y+h/2,0)
    rows=[[(x,y,z) for x,z in pts],[(x,y,z) for x,z in a],[(x,y+h,z) for x,z in a],[(x,y+h,z) for x,z in pts]]
    if m not in LAMPS: add(rows,m,plain,caps=(False,False)); return
    # inset.gdshader widens a lamp about its own centre line, so each vertex carries its offset from the course.
    k=len(V); add(rows,m,plain,caps=(False,False))
    for i in range(k,len(V)): U[i]=(0,V[i].y-c[1])
def parapet(pts,y,h=1.2,m='alloy'):
    o=grow(pts,.25); i=grow(pts,-.5)
    add([[(x,y-.4,z) for x,z in o],[(x,y+h,z) for x,z in o],[(x,y+h,z) for x,z in i],[(x,y,z) for x,z in i]],m,plain,caps=(False,False))
def fins(pts,y0,y1,step,m='alloy',w=.34,deep=.75,skip=()):
    for i,p in enumerate(pts):
        if i in skip: continue
        a,b=Vector(p),Vector(pts[(i+1)%len(pts)]); e=b-a
        k=max(1,round(e.length/step)); n=Vector((-e.y,e.x)).normalized()
        if e.length<3: continue
        for j in range(k+1):
            c=a+e*j/k+n*deep*.4
            box(c.x,(y0+y1)/2,c.y,w,y1-y0,deep,m,atan2(-n.x,n.y))
def tube(a,b,r,m,n=6,end=None,caps=(True,True)):
    a=Vector(a); b=Vector(b); u=(b-a).normalized(); s=u.orthogonal().normalized(); w=u.cross(s); c=(a+b)/2
    add([[p+q*(s*cos(t)-w*sin(t)) for t in angles(n)] for p,q in ((a,r),(b,r if end is None else end))],m,lit(c) if m in LAMPS else plain,caps=caps)
def plant(x,z,y,w,d,seed=0):
    # Lift overrun, chillers and pipes: every real roof has them.
    box(x-w*.18,y+1.7,z,w*.34,3.4,d*.5,'alloy'); box(x-w*.18,y+3.7,z,w*.2,.7,d*.3,'dark')
    for j in range(4):
        q=z+d*(-.33+.22*j)
        box(x+w*.2,y+.85,q,w*.26,1.5,d*.15,'dark' if (j+seed)%3 else 'alloy')
        tube((x+w*.13,y+1.6,q),(x+w*.13,y+1.95,q),d*.05,'alloy',8)
    tube((x+w*.02,y+.5,z-d*.36),(x+w*.02,y+.5,z+d*.36),.25,'alloy')
def mast(x,y,z,h,r=.42,lamp=True):
    tube((x,y,z),(x,y+h*.45,z),r,'alloy',6,r*.7); tube((x,y+h*.45,z),(x,y+h,z),r*.45,'alloy',5,.08)
    if lamp: box(x,y+h*.45,z,.7,.5,.7,'red')

# 0 office slab with an offset lift core and two louvred plant floors
p=rect(38,22,0,1.5); core=rect(13,7,-6,-12)
shaft(p,0,194); shaft(core,0,199,'dark'); fins(p,2,193.6,4.2,skip=(3,))
for y in (62,128): belt(p,y,4,.9)
parapet(p,194); plant(5,2,194,24,16); belt(p,191.6,.5,.95,'white'); mast(-8,199,-12,16)
emit('Sky0')
# 1 three-tier setback tower with re-entrant corners and a lantern crown
for (w,n,y0,y1) in ((38,5,0,92),(31,4,92,156),(23,3.2,156,188)):
    p=rect(w,w,0,0,n); shaft(p,y0,y1); parapet(p,y1,1.6); fins(p,y0+1,y1,5,'stone',.6,.7,skip=(1,2,4,5,7,8,10,11)); belt(p,y1-5,3.4,.5)
p=rect(14,14,0,0,2); shaft(p,188,197,'dark'); belt(p,190,.45,.4,'amber'); belt(p,196,.45,.4,'amber'); mast(0,197,0,44,.9)
emit('Sky1')
# 2 tapered chamfered prism under a raked glass crown
pl=lambda y:rect(38-10*y/200,34-9*y/200,0,0,0,6-2*y/200)
shaft(pl,0,186,top=lambda x,z:x*.55+8); belt(pl(66),66,3.6,.5); belt(pl(126),126,3.6,.5)
for i in range(8):
    a,b=pl(0)[i],pl(184)[i]; h=184+b[0]*.55+9
    tube((a[0],0,a[1]),(b[0],h,b[1]),.42,'alloy',4,.36)
tube((pl(186)[0][0],186+pl(186)[0][0]*.55+8.2,0),(pl(186)[5][0],186+pl(186)[5][0]*.55+8.2,0),.3,'ice',4)
emit('Sky2')
# 3 two slabs either side of a recessed core, tied by sky lobbies
for d,h in ((-1,198),(1,182)):
    p=rect(15.5,33,d*11.2,d*1.8); shaft(p,0,h); parapet(p,h,1.4); fins(p,1,h,4.1,skip=((2,) if d<0 else (0,))); plant(d*11.2,d*1.8,h,12,24,d); belt(p,h-3,.4,.8,'ice' if d<0 else 'white')
shaft(rect(9,20),0,188,'dark')
for y in (52,104,156): box(0,y,0,11,7,24,'alloy',0,True); box(0,y+3.9,12.1,9,.4,.3,'white')
mast(-11,198,-9,20); emit('Sky3')
# 4 swelling cocoon with a diagrid over 20 faces
def bulge(y,g=0): r=13.4+6.2*sin(pi*min(1,(y+30)/232))**1.1; return [((r+g)*cos(t),-(r+g)*sin(t)) for t in angles(20)]
lv=[0,32,64,96,128,160,190]
add([[(x,y,z) for x,z in bulge(y)] for y in lv],'glass',plain,caps=(False,False))
for i in range(10):
    for s in (-1,1):
        for j in range(len(lv)-1):
            q=[bulge(lv[j+k],.25)[(2*i+s*(j+k))%20] for k in (0,1)]
            tube((q[0][0],lv[j],q[0][1]),(q[1][0],lv[j+1],q[1][1]),.36,'alloy',4,caps=(False,False))
b=bulge(190); belt(b,188.6,1.6,.5); shaft(bulge(190,-2),190,196,'dark'); belt(bulge(190,-2),195,.45,.3,'amber'); mast(0,196,0,18)
emit('Sky4')
# 5 broad base splitting into two turned towers
p=rect(39,30,0,0,3); shaft(p,0,112); fins(p,1,112,4.6,'stone',.7,.6,skip=(1,2,4,5,7,8,10,11)); parapet(p,112,1.5); belt(p,108,3,.6)
for d,h in ((-1,193),(1,186)):
    r=9.6; q=[(d*10.4+r*cos(t),-r*sin(t)) for t in angles(8,pi/8)]
    shaft(q,112,h); fins(q,112,h,7,'stone',.7,.6); belt(q,h-20,3.5,.5); parapet(q,h,2); box(d*10.4,h+2.2,0,7,4,7,'dark'); mast(d*10.4,h+4,0,15,.35); belt(q,h-1,.4,.7,'white')
emit('Sky5')
# 6 residential cross with deep slots and a gallery roof
p=[(-19,-7),(-19,7),(-9.5,7),(-9.5,18),(9.5,18),(9.5,7),(19,7),(19,-7),(9.5,-7),(9.5,-18),(-9.5,-18),(-9.5,-7)]
shaft(p,0,190); belt(p,96,3.2,.5); belt(p,186,.5,.9,'amber'); parapet(p,190,1.4)
for x,z in ((-9.5,7),(9.5,7),(9.5,-7),(-9.5,-7)): box(x,96,z,2.4,193,2.4,'stone')
shaft(rect(15,12),190,196,'dark'); box(0,197.4,0,24,.7,18,'alloy',0,True)
for x in (-10,10):
    for z in (-7,7): box(x,193.5,z,.6,7.4,.6,'alloy')
plant(0,13,190,14,8); mast(4,197.7,0,12); emit('Sky6')
# 7 square base turning through eight triangles into a square top
s=19; k=13.6
lo=[(-s,-s),(-s,0),(-s,s),(0,s),(s,s),(s,0),(s,-s),(0,-s)]
hi=[(-k,0),(-k,0),(0,k),(0,k),(k,0),(k,0),(0,-k),(0,-k)]
shaft(rect(2*s,2*s),0,14); belt(rect(2*s,2*s),14,2.4,.5)
c=[(-s,-s),(-s,s),(s,s),(s,-s)]; h=[(-k,0),(0,k),(k,0),(0,-k)]
for i in range(4):
    a,b,x,y=c[i],c[(i+1)%4],h[i],h[i-1]
    for tri in (((a[0],16,a[1]),(b[0],16,b[1]),(x[0],190,x[1])),((a[0],16,a[1]),(x[0],190,x[1]),(y[0],190,y[1]))):
        n=len(V)
        for q in tri: V.append(Vector(q)); U.append((0,0)); U2.append((0,0))
        F.append((n,n+1,n+2)); T.append('glass')
    tube((a[0],16,a[1]),(x[0],190,x[1]),.4,'alloy',4); tube((a[0],16,a[1]),(y[0],190,y[1]),.4,'alloy',4)
shaft(h,190,193,'dark'); parapet(h,193,2.4); belt(h,190.4,.5,.3,'white'); plant(0,0,193,14,12); mast(0,193,0,50,1.0)
emit('Sky7')

# ---- Paper lantern, hung from the origin: UV.x part (0 paper, 1 lacquer, 2 cord), UV.y height on the paper. ----
def turned(rows,part,m='paper',n=20):
    ys=[y for y,_ in rows]; lo,hi=min(ys),max(ys)
    add([[(r*cos(t),y,-r*sin(t)) for t in angles(n)] for y,r in rows],m,lambda p:((part,(p.y-lo)/(hi-lo)),(0,0)),caps=(True,True))
for name,ribs,fat in (('Lantern0',13,.50),('Lantern1',11,.62)):
    H=1.0 if fat<.6 else .92; prof=[]
    for i in range(ribs+1):
        f=i/ribs; r=.25+(fat-.25)*sin(pi*(.08+.84*f))**(.55 if fat<.6 else .7)
        prof.append((-.12-H*f,r))
        if i<ribs:
            g=(i+.5)/ribs; r=.25+(fat-.25)*sin(pi*(.08+.84*g))**(.55 if fat<.6 else .7)
            prof.append((-.12-H*g,r+.021))
    turned(prof[::-1],0)
    b=-.12-H; e=prof[-1][1]; t0=prof[0][1]
    turned([(-.13,t0+.03),(-.115,t0+.045),(-.03,t0+.045),(-.015,t0+.02),(-.015,.05)],1,n=20)
    turned([(b-.10,.10),(b-.10,e+.02),(b-.085,e+.045),(b+.0,e+.045),(b+.015,e+.03)],1,n=20)
    turned([(-.02,.012),(.10,.012)],1,n=5)
    turned([(b-.18,.02),(b-.15,.045),(b-.10,.02)],2,n=8); turned([(b-.52,.062),(b-.45,.055),(b-.22,.032),(b-.17,.022)],2,n=8)
    emit(name,1.0)

# ---- LED louvre for the two light walls, 2 m along Z by 1.6 m, facing -X: UV.x part (0 blade, 1 lens, 2 tray), UV.y 0 back .. 1 front. ----
add([[(.0,y,z) for z in (-1,1)] for y in (0,1.6)],'louvre',lambda p:((2,0),(0,0)),closed=False,caps=(False,False))
for i in range(4):
    y=.2+i*.4; sec=((0,.055),(-.42,.05),(-.50,.032),(-.50,-.032),(-.42,-.05),(0,-.055))
    for j in range(5):
        a,b=sec[j],sec[j+1]
        add([[(x,y+q,z) for z in (-1,1)] for x,q in (b,a)],'louvre',lambda p,j=j:((1 if j==2 else 0,-p.x/.5),(0,0)),closed=False,caps=(False,False))
    for z in (-1,1): add([[(x,y+q,z) for x,q in (sec if z>0 else sec[::-1])]]*1,'louvre',lambda p:((0,-p.x/.5),(0,0)),caps=(False,True))
emit('Louvre')

# ---- Spectators for crowd.gdshader. Arms hang in the bind pose and the shader poses them:
# UV  part (0 top, 1 skin, 2 trousers, 3 hair, 4 shoes, 5 phone), head weight
# UV2 side*(1+arm coordinate): 0 shoulder, 1 elbow, 2 wrist; 0 off the arm. Phone vertices sit at 3.
SH=(.176,1.395); UP=.29; FO=.27
def ell(cx,cy,cz,rx,rz,n,front=1.,sq=1.):
    out=[]
    for t in angles(n):
        c,s=cos(t),-sin(t)
        c=copysign(abs(c)**sq,c); s=copysign(abs(s)**sq,s)
        out.append((cx+rx*c,cy,cz+rz*s*(front if s>0 else 1.)))
    return out
def part(rows,k,head=0.,arm=None,caps=(True,True)): add(rows,'crowd',lambda p:((k,head),(arm(p) if arm else 0.,0)),caps=caps)
def person(name,build=1.,fem=False,hair='short',coat='jacket',seat=False,stance=.0):
    b=build; sh=.93 if fem else 1.
    # Trousers and shoes. A standing figure rests on one leg.
    if seat:
        for d in (-1,1):
            x=.105*d*b
            part([[(x*(1+.15*f)+r*cos(t),.90+r*.92*sin(t)+.02*f,-.10+.52*f) for t in angles(10)] for f,r in ((0,.10*b),(.35,.095*b),(.8,.078*b),(.95,.070*b),(1.02,.040*b))],2)
            part([ell(x*1.15,y,z,r,r*1.05,10) for y,z,r in ((.50,.40,.052),(.62,.385,.056),(.76,.385,.063),(.86,.385,.068),(.935,.375,.064),(.975,.365,.036))],2)
            part([ell(x*1.2,y,z,w,l,10) for y,z,w,l in ((.435,.45,.048,.135),(.462,.45,.050,.138),(.50,.43,.044,.105),(.545,.39,.046,.055))],4)
    else:
        for d in (-1,1):
            bent=stance*d>0; foot=.102*d*b+(.035*d if bent else 0); fz=.10 if bent else -.01; k=.05 if bent else .012
            hip=.078*d*b
            rows=[]
            for y,r in ((.075,.054),(.11,.062),(.15,.055),(.28,.057),(.40,.064),(.52,.066),(.66,.080),(.80,.092),(.92,.098)):
                f=1-y/.92; kn=exp(-((y-.50)/.2)**2)
                rows.append(ell(hip+(foot-hip)*f,y,fz*f+k*kn+(.012*sin(y*37+d) if y<.35 else 0),r*b*(.9 if fem else 1),r*b*1.04,10))
            part(rows,2)
            part([ell(foot*1.03+.012*d,y,fz+z,w,l,10) for y,z,w,l in ((.0,.045,.050,.138),(.028,.045,.053,.142),(.062,.03,.047,.115),(.10,-.012,.048,.06))],4)
    # Torso: chest and shoulders slope into the collar, the waist nips, the hem hangs clear of the hips.
    lean=-.03 if seat else .012
    cz=lambda y:lean*(y-.9)*2
    if fem: st=[(1.0,.162,.112),(1.10,.150,.106),(1.20,.158,.116),(1.29,.176,.124),(1.35,.184,.110),(1.39,.176,.092),(1.415,.142,.080),(1.445,.090,.068),(1.47,.058,.056)]
    else: st=[(1.0,.176,.120),(1.10,.176,.118),(1.21,.190,.126),(1.31,.204,.128),(1.365,.206,.114),(1.40,.196,.098),(1.425,.160,.086),(1.45,.104,.074),(1.475,.068,.064)]
    hem={'jacket':[(.845,.186,.132),(.86,.194,.140),(.93,.186,.132)],'coat':[(.50,.232,.185),(.52,.236,.188),(.72,.206,.160),(.90,.184,.136)],
         'hoodie':[(.83,.176,.126),(.85,.198,.146),(.90,.204,.150),(.96,.196,.138)],'dress':[(.55,.225,.18),(.57,.228,.182),(.74,.200,.152),(.92,.172,.122)]}[coat]
    if seat: hem=[(.84,.19,.15),(.87,.196,.16),(.94,.186,.14)]
    rows=[ell(0,y,cz(y),w*b,z*b,16,1.,.93) for y,w,z in hem+st]
    part(rows,0)
    if coat!='dress': part([ell(0,y,cz(1.46)+z,w,w*.95,12) for y,w,z in ((1.43,.090,0),(1.475,.078,.004),(1.505,.074,.008),(1.507,.062,.008),(1.47,.055,.005))],0,caps=(False,False))
    if coat=='hoodie': part([ell(0,y,z,w,l,12) for y,z,w,l in ((1.37,-.115,.05,.03),(1.41,-.105,.125,.065),(1.46,-.085,.135,.078),(1.50,-.07,.115,.072),(1.51,-.06,.06,.04))],0)
    # Arms, bound hanging.
    for d in (-1,1):
        sx=SH[0]*b*sh*d
        def arm(p,d=d): return d*(1+max(-.25,(SH[1]-p.y)/UP if p.y>SH[1]-UP else 1+(SH[1]-UP-p.y)/FO))
        rows=[]
        for y,r in ((.018,.022),(.008,.044),(-.022,.060),(-.085,.063),(-.20,.055),(-.27,.053),(-.31,.054),(-.36,.053),(-.46,.045),(-.535,.040),(-.55,.043),(-.565,.038)):
            rows.append(ell(sx+d*(.004-y*.03),SH[1]+y,0,r*(.86 if fem else 1)*b,r*(.90 if fem else 1.04)*b,8))
        part(rows,0,arm=arm)
        h=SH[1]-.555; x=sx+d*.022
        part([ell(x,h+y,z,w,l,8) for y,z,w,l in ((.01,0,.024,.029),(-.03,.002,.021,.034),(-.075,.004,.020,.043),(-.115,.004,.017,.041),(-.16,.012,.013,.034),(-.19,.02,.008,.022))],1,arm=arm)
        part([ell(x-d*.004,h+y,z,.010,.012,6) for y,z in ((-.045,.036),(-.08,.055),(-.115,.058))],1,arm=arm)
        if d>0:
            for y0,y1 in ((-.20,-.045),): part([[(x-.045,h+y0,-.043),(x-.045,h+y0,.043),(x-.033,h+y0,.043),(x-.033,h+y0,-.043)],[(x-.045,h+y1,-.043),(x-.045,h+y1,.043),(x-.033,h+y1,.043),(x-.033,h+y1,-.043)]],5,arm=lambda p:4.)
    # Neck and head.
    hz=cz(1.5)+.012
    part([ell(0,y,hz+z,w,w,12) for y,z,w in ((1.42,-.014,.062),(1.48,-.008,.053),(1.54,.0,.052),(1.58,.004,.056))],1,1.)
    H=[]
    for y,w,f,k in ((1.532,.026,.074,-.03),(1.540,.045,.086,.0),(1.556,.058,.092,.045),(1.580,.067,.093,.075),(1.606,.0715,.092,.088),(1.632,.0735,.087,.096),(1.650,.0725,.091,.099),(1.672,.0735,.095,.101),(1.70,.0735,.094,.101),(1.735,.068,.082,.092),(1.762,.050,.058,.068),(1.777,.022,.026,.03)):
        row=[]
        for t in angles(20):
            c,s=cos(t),-sin(t)
            x=w*c; z=(f if s>0 else k)*s
            if s>0:
                a=abs(c)
                if 1.62<y<1.645: z-=.010*exp(-((a-.42)/.2)**2)   # eye sockets
                if 1.60<y<1.61: z+=.004*exp(-((a-.55)/.2)**2)    # cheekbones
                if a<.05: z+={1.580:.004,1.606:.019,1.632:.011,1.650:.004}.get(y,0)
            row.append((x,y,hz-.004+z))
        H.append(row)
    part(H,1,1.)
    for d in (-1,1): part([ell(d*.0745,y,hz-.012+z,.008,l,6) for y,z,l in ((1.605,.006,.007),(1.625,0,.014),(1.65,-.004,.017),(1.668,-.002,.009))],1,1.)
    if hair=='bald': emit(name,1.3); return
    # Hair: a shell with a hairline, longer behind.
    drop={'short':.075,'crop':.05,'long':.29,'bob':.165,'bun':.085,'cap':.06}[hair]; puff={'short':.012,'crop':.007,'long':.014,'bob':.018,'bun':.008,'cap':.009}[hair]
    rows=[]
    for f in (0,.12,.3,.5,.68,.84,.95,1.):
        row=[]
        for t in angles(18):
            c,s=cos(t),-sin(t)
            front=max(0,s); line=1.708+.008*cos(6*c) if s>.30 else 1.708-(drop+.0)*min(1,(.30-s)/.42)
            if hair in('long','bob') and s>.05 and s<=.30: line=1.66-drop*.55*(1-(s-.05)/.25)
            y=line+(1.790+puff-line)*f
            top=max(0,(y-1.70)/(1.790+puff-1.70)); q=sqrt(max(.0,1-top**2.6))
            low=max(0,(1.60-y)/.25)
            w=(.0745+puff)*q+.030*low*(hair=='long'); z=((.097 if s>0 else .104)+puff)*q*(1-.10*low)
            if f==0: w-=.006; z-=.006
            row.append((w*c+.004*sin(9*t+f*7),y,hz-.004+z*s))
        rows.append(row)
    part(rows,3,1.)
    if hair=='bun': part([ell(0,1.735+y,hz-.125+z,r,r,10) for y,z,r in ((-.045,.01,.018),(-.025,0,.042),(.005,-.004,.050),(.035,.0,.040),(.05,.01,.014))],3,1.)
    if hair=='cap':
        part([ell(0,y,hz-.002,w,l,16) for y,w,l in ((1.688,.088,.108),(1.70,.090,.112),(1.745,.086,.104),(1.782,.062,.074),(1.80,.022,.026))],2,1.)
        part([[(.082*sin(a)*e,1.694-.012*(e-1)-.02*(1-cos(a))+o,hz+.07+.115*cos(a)*g) for a in [-1.35+2.7*i/8 for i in range(9)]] for e,g,o in ((.95,.25,0),(1.0,1.0,-.006),(1.0,1.0,.002),(.95,.25,.008))],2,1.)
    emit(name,1.3)
person('Crowd0',1.0,False,'short','jacket',stance=1)
person('Crowd1',.93,True,'long','coat',stance=-1)
person('Crowd2',1.05,False,'crop','hoodie',stance=-1)
person('Crowd3',1.12,False,'cap','jacket',stance=1)
person('Crowd4',.92,True,'bob','dress',stance=1)
person('Crowd5',.95,True,'bun','jacket',stance=-1)
person('Seated0',1.02,False,'short','jacket',True)
person('Seated1',.93,True,'long','jacket',True)
person('Seated2',1.08,False,'cap','hoodie',True)
# Umbrella: eight taut gores, ribs and shaft; the grip is the origin.
gores=[]
for y,r in ((.92,.56),(1.02,.47),(1.10,.33),(1.15,.17),(1.17,.01)):
    gores.append([((r-(.045*(r/.56)**2 if i%2 else 0))*cos(t),y+(.022*(r/.56)**2 if i%2 else 0),-(r-(.045*(r/.56)**2 if i%2 else 0))*sin(t)) for i,t in enumerate(angles(16))])
part(gores,0,caps=(False,False)); part([[(x*.985,y-.012,z*.985) for x,y,z in row] for row in gores][::-1],0,caps=(False,False))
part([ell(0,y,0,r,r,6) for y,r in ((-.10,.013),(-.02,.013),(0,.006),(1.21,.005))],3)
emit('Umbrella',.9)
bpy.ops.export_scene.gltf(filepath=os.path.abspath('city/city_kit.glb'),export_format='GLB',export_apply=False,export_materials='EXPORT')
if os.environ.get('RENDER'):
    import bpy
    sc=bpy.context.scene; sc.render.engine='BLENDER_WORKBENCH'; sc.display.shading.light='STUDIO'; sc.display.shading.show_cavity=True; sc.display.shading.show_object_outline=False
    sc.render.resolution_x,sc.render.resolution_y=1800,1000
    cam=bpy.data.objects.new('c',bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera=cam; cam.data.type='ORTHO'; cam.data.clip_end=5000
    def shot(pre,gap,h,scale,rot,out):
        obs=[o for o in bpy.data.objects if o.type=='MESH']; n=0
        for o in obs:
            o.hide_render=not o.name.startswith(pre)
            if not o.hide_render: o.location.x=n*gap; o.rotation_euler.z=rot; n+=1
        cam.data.ortho_scale=scale; w=(n-1)*gap/2
        cam.rotation_euler=(radians(84),0,0); cam.location=(w,-500,h+500*tan(radians(6))); sc.render.filepath=os.environ['RENDER']+'/'+out; bpy.ops.render.render(write_still=True)
    shot('Sky',62,118,480,.5,'sky.png'); shot(('Crowd','Seated'),.75,.92,6.9,0,'crowd.png'); shot(('Crowd','Seated'),.75,.92,6.9,.7,'crowd2.png'); shot(('Lantern','Umb'),1.6,0,5,0,'lantern.png')
