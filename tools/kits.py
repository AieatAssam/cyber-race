"""Metre-scale Y-up component library. Run from the project root."""
import bpy, bmesh, os
from math import *
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
materials={}
verts=[]; faces=[]; tags=[]; soft={}; vert_uvs=[]; vert_cols=[]; vert_norms=[]
def _pad_attrs():
    missing=len(verts)-len(vert_uvs)
    if missing>0:
        vert_uvs.extend([(0.65,0.78)]*missing)
        vert_cols.extend([(0.12,0.24,0.06,1.0)]*missing)
        vert_norms.extend([None]*missing)

# `smooth` is the steepest angle in radians that still shades as one surface.
def solid(rows,m,smooth=0):
    if smooth: soft.update((i,smooth) for i in range(len(faces)+1,len(faces)+1+len(rows[0])*(len(rows)-1)))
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
    _pad_attrs()
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata([(x,-z,y) for x,y,z in verts],[],faces)
    slots=list(dict.fromkeys(tags))
    for m in slots: mesh.materials.append(materials.setdefault(m,bpy.data.materials.get(m) or bpy.data.materials.new(m)))
    for i,(p,m) in enumerate(zip(mesh.polygons,tags)):
        p.material_index=slots.index(m); p.use_smooth=i in soft or bool(sub) or m in ('leaf','bark','jacket','skin','hair','denim','silk','disc') or name in ('Drone','Duct','ExpressPod')
    leaf_idx=slots.index('leaf') if 'leaf' in slots else -1
    bm=bmesh.new(); bm.from_mesh(mesh)
    recalc_faces=[f for f in bm.faces if f.material_index!=leaf_idx]
    if recalc_faces: bmesh.ops.recalc_face_normals(bm,faces=recalc_faces)
    # Round parts shade smooth along their length and stay crisp where they meet a cap or a step.
    if soft and not sub:
        bm.faces.ensure_lookup_table()
        round_all=[i for i,m in enumerate(slots) if m in ('leaf','bark','jacket','skin','hair','denim','silk','disc')]
        for e in bm.edges:
            if len(e.link_faces)==2 and e.link_faces[0].material_index not in round_all and e.calc_face_angle()>min(soft.get(f.index,1.1) for f in e.link_faces): e.smooth=False
    bm.to_mesh(mesh); bm.free()
    ob=bpy.data.objects.new(name,mesh); bpy.context.collection.objects.link(ob)
    if name in ('Cabin','Yoke'): ob.modifiers.new('Normals','WEIGHTED_NORMAL').keep_sharp=True
    if bevel:
        mod=ob.modifiers.new('Fillet','BEVEL'); mod.width=bevel; mod.segments=1 if name.startswith(('Bay','Barrier','Habitat','Fusion','LiftBase','Frame')) else 2
        ob.modifiers.new('Normals','WEIGHTED_NORMAL')
    if sub: ob.modifiers.new('Sculpt','SUBSURF').levels=sub
    bpy.context.view_layer.objects.active=ob
    for mod in list(ob.modifiers): bpy.ops.object.modifier_apply(modifier=mod.name)
    # facade.gdshader lays its window grid along the pane's normal, so glass keeps true flat ones.
    if bevel and 'glass' in slots:
        norms=[tuple(n.vector) for n in mesh.corner_normals]
        for p in mesh.polygons:
            if slots[p.material_index]=='glass':
                for li in p.loop_indices: norms[li]=tuple(p.normal)
        mesh.normals_split_custom_set(norms)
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
                    # Cockpit faces carry a mark for cladding.gdshaderinc: 8 hard trim, 9 suede.
                    lit=slots[loop.face.material_index] in ('ice','pink','white','amber','red','guide','cabinLight')
                    loop[zw].uv=(-z,1 if lit or name not in ('Cabin','Yoke') else -8 if slots[loop.face.material_index]=='suede' else -7)
        bm.to_mesh(mesh); bm.free()
    if 'leaf' in slots and not bevel and not sub:
        uv_layer=mesh.uv_layers[0] if mesh.uv_layers else mesh.uv_layers.new(name='UVMap')
        col_attr=mesh.color_attributes.new(name='Color',type='FLOAT_COLOR',domain='CORNER')
        mesh.color_attributes.active_color=col_attr
        has_custom=any(n is not None for n in vert_norms)
        base_norms=[tuple(cn.vector) for cn in mesh.corner_normals] if has_custom else None
        for p in mesh.polygons:
            is_leaf=(p.material_index==leaf_idx)
            for li in p.loop_indices:
                vi=mesh.loops[li].vertex_index
                if is_leaf:
                    uv_layer.data[li].uv=vert_uvs[vi]
                    col_attr.data[li].color=vert_cols[vi]
                else:
                    col_attr.data[li].color=(1.0,1.0,1.0,1.0)
        if has_custom:
            norms=[]
            for li,loop in enumerate(mesh.loops):
                vn=vert_norms[loop.vertex_index]
                if vn is not None:
                    norms.append((vn[0],-vn[2],vn[1]))
                else:
                    norms.append(base_norms[li])
            mesh.normals_split_custom_set(norms)
    verts.clear(); faces.clear(); tags.clear(); soft.clear(); vert_uvs.clear(); vert_cols.clear(); vert_norms.clear()
    return ob

def angles(n): return [tau*i/n for i in range(n)]
def tube(a,b,r,m,n=10,end=None):
    u=(Vector(b)-Vector(a)).normalized()
    v=u.orthogonal().normalized(); w=u.cross(v)
    solid([[Vector(p)+radius*(v*cos(t)+w*sin(t)) for t in angles(n)] for p,radius in [(a,r),(b,end or r)]],m,1.1 if n>=6 else 0)
def ball(x,y,z,a,b,c,m,n=10):
    solid([[(x+a*cos(t)*cos(h),y+b*sin(h),z+c*sin(t)*cos(h)) for t in angles(n)] for h in [-1.55,-1,-.5,0,.5,1,1.55]],m,1.1)
def ring(r,y,w,h,m,n=48):
    c=.3*min(w,h); k=len(verts)
    for t in angles(n):
        verts.extend([(a*cos(t),y+b,a*sin(t)) for a,b in [(r-w,c-h),(r-w+c,-h),(r+w-c,-h),(r+w,c-h),(r+w,h-c),(r+w-c,h),(r-w+c,h),(r-w,h-c)]])
    for i in range(n):
        for j in range(8):
            soft[len(faces)]=.7
            faces.append(tuple(k+(q%n)*8+z%8 for q,z in [(i,j),(i+1,j),(i+1,j+1),(i,j+1)])); tags.append(m)
def sweep(pts,r,m,n=12):
    # A round member swept through points without a break at the bends.
    # A rounded path is subdivided three times along a Catmull-Rom curve.
    q=[Vector(p) for p in pts]; rad=list(r) if isinstance(r,(list,tuple)) else [r]*len(q)
    pts=[]; radii=[]; rows=[]
    for i in range(len(q)-1):
        a,b,c,d=q[max(i-1,0)],q[i],q[i+1],q[min(i+2,len(q)-1)]
        reach=(c-b).length
        ma=(c-a).normalized()*reach; mb=(d-b).normalized()*reach
        for k in range(3):
            f=k/3
            pts.append((2*f**3-3*f*f+1)*b+(f**3-2*f*f+f)*ma+(3*f*f-2*f**3)*c+(f**3-f*f)*mb); radii.append(rad[i]*(1-f)+rad[i+1]*f)
    pts.append(q[-1]); radii.append(rad[-1])
    side=(pts[1]-pts[0]).orthogonal().normalized()
    for i,p in enumerate(pts):
        u=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized()
        side=(side-u*side.dot(u)).normalized(); w=u.cross(side)
        rows.append([p+radii[i]*(side*cos(t)+w*sin(t)) for t in angles(n)])
    solid(rows,m,1.1)
def box(x,y,z,w,h,d,m,rot=0):
    solid([[(a*cos(rot)-b*sin(rot),y+i*h/2,a*sin(rot)+b*cos(rot)) for a,b in [(x+j*w/2,z+k*d/2) for j,k in [(-1,-1),(1,-1),(1,1),(-1,1)]]] for i in [-1,1]],m)
A,B,D,G,I,W,L='alloy','bark','dark','glass','ice','amber','leaf'
# Small folded micro-leaf blades with curved outward normals, UVs and species colors.
def _hash01(a,b,c=0.0):
    v=sin(a*12.9898+b*78.233+c*37.719)*43758.5453
    return v-floor(v)

def leaf_blade(pos,axis,wing,fold,depth_v,col,crown_c,jitter):
    _pad_attrs()
    k=len(verts)
    tip_drop=Vector((0,-axis.length*0.08,0))
    v0=pos
    v1=pos+axis*0.44+wing+fold
    v2=pos+axis+tip_drop
    v3=pos+axis*0.44-wing+fold
    verts.extend([v0,v1,v2,v3])
    faces.extend([(k,k+1,k+2),(k,k+2,k+3)])
    tags.extend([L,L])
    vert_uvs.extend([(0.0,depth_v),(0.45,depth_v),(1.0,depth_v),(0.45,depth_v)])
    c4=(col[0],col[1],col[2],1.0)
    vert_cols.extend([c4,c4,c4,c4])
    out=(pos+axis*0.5-crown_c)
    out=out.normalized() if out.length>1e-4 else Vector((0,1,0))
    base_n=(out*0.68+Vector((0,0.28,0))+jitter*0.30).normalized()
    w_n=wing.normalized()*0.26 if wing.length>1e-4 else Vector((0,0,0))
    n0=tuple(base_n)
    n1=tuple((base_n+w_n).normalized())
    n2=tuple((base_n+Vector((0,0.12,0))).normalized())
    n3=tuple((base_n-w_n).normalized())
    vert_norms.extend([n0,n1,n2,n3])

def _species_col(kind,t_mix,accent_r):
    if kind==0: # Japanese Maple: vibrant jade-olive + warm copper-maple tip accents
        if accent_r>0.74:
            return (0.28+0.06*t_mix,0.115+0.05*t_mix,0.042,1.0)
        return (0.055+0.18*t_mix,0.19+0.15*t_mix,0.058+0.025*t_mix)
    if kind==1: # Weeping Willow: luminous silvery sage-green
        return (0.045+0.14*t_mix,0.18+0.17*t_mix,0.092+0.055*t_mix)
    if kind==2: # Slender Bamboo: crisp vibrant emerald-jade & lime
        return (0.035+0.17*t_mix,0.21+0.20*t_mix,0.058+0.03*t_mix)
    # Full Park Canopy (Linden) / Vines / Ferns: rich forest emerald to sunlit linden
    return (0.028+0.15*t_mix,0.155+0.19*t_mix,0.048+0.035*t_mix)

def _sprig_rosette(center,dir_v,n_leaves,leaf_len,width_r,tilt_bias,depth_v,kind,crown_c,seed,droop=0.0,spread=0.05):
    fwd=dir_v.normalized() if dir_v.length>1e-4 else Vector((1,0,0))
    side=Vector((-fwd.z,0,fwd.x))
    side=side.normalized() if side.length>1e-4 else Vector((1,0,0))
    up=side.cross(fwd).normalized()
    for i in range(n_leaves):
        h1=_hash01(seed,i*1.73,1.1)
        h2=_hash01(seed*2.1,i*3.17,2.3)
        h3=_hash01(seed*0.7,i*5.11,3.7)
        ang=(i/max(1,n_leaves))*tau+(h1-0.5)*0.65
        radial=Vector((cos(ang),0,sin(ang))) if droop==0.0 else (fwd*0.35+side*cos(ang)*0.7+Vector((0,-droop,0))).normalized()
        if droop==0.0:
            ax_dir=(radial*0.82+fwd*0.28+Vector((0,tilt_bias+(h2-0.5)*0.48,0))).normalized()
        else:
            ax_dir=(radial+Vector(((h1-0.5)*0.45,-droop*(0.65+0.45*h2),(h3-0.5)*0.45))).normalized()
        l_len=leaf_len*(0.78+0.44*h1)
        axis=ax_dir*l_len
        w_dir=ax_dir.cross(Vector((0,1,0)))
        if w_dir.length<1e-4: w_dir=Vector((1,0,0))
        w_dir=w_dir.normalized()
        wing=(w_dir*cos((h2-0.5)*0.7)+up*sin((h2-0.5)*0.7))*(l_len*width_r)
        fold=Vector((0,l_len*0.14*(0.5+h3),0))
        pos=center+ax_dir*(l_len*0.14)+Vector(((h1-0.5)*spread,(h2-0.5)*spread*0.75,(h3-0.5)*spread))
        col=_species_col(kind,0.22+0.58*depth_v+0.20*h2,h3)
        jitter=Vector((h1-0.5,h2-0.5,h3-0.5)).normalized()
        leaf_blade(pos,axis,wing,fold,depth_v,col,crown_c,jitter)

def spray(center,t,r,tilt,kind=3,depth_v=0.82):
    # Compact multi-leaf micro-sprig for vines/trellises/low-detail foliage.
    base=Vector(center)
    crown=base-Vector((cos(t)*0.3,0.4,sin(t)*0.3))
    d_v=Vector((cos(t),tilt,sin(t)))
    _sprig_rosette(base,d_v,5,max(0.085,min(0.15,r*0.48)),0.40,tilt*0.5,depth_v,kind,crown,t*13.7+base.x*5.1+base.y*3.3,spread=0.06)

def hedge(r,y,n,size=.62):
    # Clipped planting along a round terrace: leaves over a dark soil bed.
    ring(r,y-.12,.62,.16,B,32)
    for i,t in enumerate(angles(n)):
        for k in (-1,1):
            c=Vector(((r+.28*k)*cos(t+.03*k),y+.1+.22*_hash01(i,k,r),(r+.28*k)*sin(t+.03*k)))
            _sprig_rosette(c,Vector((0,1,0)),9,size*(.75+.5*_hash01(i,k,2.1)),.42,.35,.55+.4*_hash01(i,k,5.3),3,c-Vector((0,.7,0)),i*7.3+k+y*3.1,spread=.5)

def tree(x,y,z,s,sprays=False,kind=None):
    if kind is None: kind=int(abs(x*3.7+z*5.3))%4
    base=Vector((x,y,z))
    if kind==0: # Tiered Japanese Maple: curved multi-fork bark + lush layered horizontal leaf clouds
        h=3.05*s
        crown_c=base+Vector((0,h*0.68,0))
        p0=base; p1=base+Vector((0.06*s,h*0.24,0.03*s)); p2=base+Vector((-0.04*s,h*0.45,-0.02*s))
        tube(p0,p1,0.105*s,B,8,0.078*s); tube(p1,p2,0.078*s,B,7,0.056*s)
        limbs=4
        for i in range(limbs):
            a=i*tau/limbs+0.4+x*0.3
            tier_h=h*(0.55+0.11*i)
            r1=(0.78+0.25*(1-i/limbs))*s
            j1=p2+Vector((r1*0.52*cos(a),tier_h-p2.y-0.07*s,r1*0.52*sin(a)))
            j2=p2+Vector((r1*cos(a+0.18),tier_h-p2.y,r1*sin(a+0.18)))
            tube(p2,j1,0.048*s,B,6,0.032*s); tube(j1,j2,0.032*s,B,5,0.018*s)
            if sprays:
                _sprig_rosette(j1.lerp(j2,0.65),j2-j1,24,0.135*s,0.44,0.08,0.52,0,crown_c,i*97+x*3,spread=0.14*s)
            forks=3
            for f in range(forks):
                fa=a+(f-1)*0.72
                fr=(0.56+0.25*sin(f+i))*s
                tip=j2+Vector((fr*cos(fa),(f-1)*0.15*s,fr*sin(fa)))
                tube(j2,tip,0.018*s,B,4,0.008*s)
                pads=13 if sprays else 3
                for p in range(pads):
                    pa=fa+p*2.4
                    pr=(0.08+0.42*(p/max(1,pads)))*s
                    bud=j2.lerp(tip,0.45+0.55*(p%3)/2.0)+Vector((pr*cos(pa),0.05*sin(p*1.9)*s,pr*sin(pa)))
                    if sprays and p%4==0: tube(tip,bud,0.007*s,B,4,0.003*s)
                    depth=min(1.0,max(0.32,(bud-crown_c).length/(1.3*s)))
                    _sprig_rosette(bud,bud-tip,24 if sprays else 9,0.135*s if sprays else 0.16*s,0.44,0.08,depth,0,crown_c,i*31+f*11+p+x*7,spread=0.12*s)
    elif kind==1: # Weeping Willow: smooth multi-segment arched boughs + upper crown + draping fronds
        h=3.85*s
        crown_c=base+Vector((0,h*0.64,0))
        p0=base; p1=base+Vector((0.05*s,h*0.32,-0.04*s)); p2=base+Vector((0.02*s,h*0.56,0.02*s))
        tube(p0,p1,0.125*s,B,8,0.092*s); tube(p1,p2,0.092*s,B,7,0.064*s)
        boughs=7 if sprays else 5
        for i in range(boughs):
            a=i*tau/boughs+0.25+z*0.4
            r_out=(1.08+0.26*sin(i*2.1))*s
            # Smooth 5-segment curved arch (no sharp V-elbow)
            segs=4 if sprays else 3
            pts=[]
            for sg in range(segs+1):
                f=sg/segs
                rr=r_out*f
                dy=h*(0.34*sin(f*pi*0.72)-0.12*f*f)
                pts.append(p2+Vector((rr*cos(a),dy,rr*sin(a))))
            for sg in range(segs):
                r0_b=(0.044*(1-0.68*sg/segs))*s
                r1_b=(0.044*(1-0.68*(sg+1)/segs))*s
                tube(pts[sg],pts[sg+1],r0_b,B,5,max(0.010*s,r1_b))
            # Fuller upper crown foliage along the curved arch
            if sprays:
                for sg in range(1,segs):
                    for side_o in (-1,1):
                        c_pt=pts[sg]+Vector((-sin(a)*0.16*side_o*s,0.08*s,cos(a)*0.16*side_o*s))
                        _sprig_rosette(c_pt,c_pt-crown_c,22,0.13*s,0.28,-0.25,0.72,1,crown_c,i*73+sg*19+side_o,spread=0.14*s)
            strands=8 if sprays else 2
            for st in range(strands):
                frac=0.35+0.65*(st/max(1,strands-1))
                idx_f=frac*segs
                i0=min(segs-1,int(idx_f))
                anchor=pts[i0].lerp(pts[i0+1],idx_f-i0)+Vector((0.14*s*cos(st*2.4+i),0.04*s,0.14*s*sin(st*2.4+i)))
                curtain_len=(0.95+0.55*_hash01(i,st,x))*s
                mid_drop=anchor-Vector((0,curtain_len*0.5,0))
                bot_drop=anchor-Vector((0,curtain_len,0))
                if sprays:
                    tube(anchor,mid_drop,0.007*s,B,4,0.004*s)
                    tube(mid_drop,bot_drop,0.004*s,B,4,0.0025*s)
                tiers=6 if sprays else 3
                for ti in range(tiers):
                    pt=anchor.lerp(bot_drop,ti/max(1,tiers-1))
                    depth=min(1.0,max(0.30,(pt-crown_c).length/(1.35*s)))
                    _sprig_rosette(pt,pt-crown_c,14 if sprays else 7,0.125*s if sprays else 0.155*s,0.24,-0.8,depth,1,crown_c,i*47+st*13+ti,droop=1.15,spread=0.07*s)
    elif kind==2: # Slender Bamboo: multi-stem clustered canes + lush feathery sprays
        h=4.65*s
        crown_c=base+Vector((0,h*0.66,0))
        canes=7 if sprays else 4
        for c in range(canes):
            ca=c*tau/canes+0.3+x*0.2
            cr=(0.08+0.15*(c%2))*s
            lean=(0.14+0.18*_hash01(c,x,z))*s
            ch=h*(0.76+0.24*_hash01(c,z,1.7))
            c_base=base+Vector((cr*cos(ca),0,cr*sin(ca)))
            segs=7 if sprays else 4
            prev=c_base
            for sg in range(1,segs+1):
                f=sg/segs
                nxt=c_base+Vector((lean*f*f*cos(ca),ch*f,lean*f*f*sin(ca)))
                tube(prev,nxt,0.036*s*(1-0.55*(sg-1)/segs),B,6,0.036*s*(1-0.58*f))
                if sg>=3:
                    buds=3 if sprays else 1
                    for bd in range(buds):
                        ba=ca+sg*2.1+bd*2.1
                        twig_tip=nxt+Vector((0.36*s*cos(ba),0.22*s,0.36*s*sin(ba)))
                        if sprays: tube(nxt,twig_tip,0.006*s,B,4,0.003*s)
                        for cl in range(3 if sprays else 2):
                            pt=nxt.lerp(twig_tip,0.35+0.65*(cl/2.0))
                            depth=min(1.0,max(0.38,0.45+0.55*f))
                            _sprig_rosette(pt,twig_tip-nxt,20 if sprays else 9,0.13*s if sprays else 0.155*s,0.22,0.18,depth,2,crown_c,c*59+sg*17+bd*7+cl,spread=0.09*s)
                prev=nxt
    else: # Full Park Canopy (Linden): gnarled branching crown + lush dense inner & outer canopy
        h=3.75*s
        crown_c=base+Vector((0,h*0.65,0))
        p0=base; p1=base+Vector((-0.05*s,h*0.26,0.04*s)); p2=base+Vector((0.03*s,h*0.46,-0.02*s))
        tube(p0,p1,0.13*s,B,8,0.095*s); tube(p1,p2,0.095*s,B,7,0.068*s)
        limbs=6 if sprays else 5
        for i in range(limbs):
            a=i*tau/limbs+0.15+z*0.3
            r_lim=(0.98+0.24*sin(i*1.7))*s
            j1=p2+Vector((r_lim*0.46*cos(a),h*(0.18+0.08*(i%2)),r_lim*0.46*sin(a)))
            j2=p2+Vector((r_lim*cos(a+0.15),h*(0.30+0.10*((i+1)%2)),r_lim*sin(a+0.15)))
            tube(p2,j1,0.055*s,B,6,0.036*s); tube(j1,j2,0.036*s,B,5,0.018*s)
            if sprays:
                _sprig_rosette(j1.lerp(j2,0.5),j1-crown_c,38,0.14*s,0.46,0.12,0.42,3,crown_c,i*89+z*5,spread=0.18*s)
            subs=3
            for sb in range(subs):
                sa=a+(sb-1)*0.68
                sr=(0.48+0.22*cos(sb*2.1))*s
                tip=j2+Vector((sr*cos(sa),(0.28-0.16*sb)*s,sr*sin(sa)))
                tube(j2,tip,0.018*s,B,4,0.008*s)
                clusters=4 if sprays else 2
                for cl in range(clusters):
                    ca=sa+cl*1.7
                    offset=Vector((0.32*s*cos(ca),(cl-1.5)*0.22*s,0.32*s*sin(ca)))
                    bud=j1.lerp(tip,0.32+0.68*(cl/max(1,clusters-1)))+offset
                    depth=min(1.0,max(0.28,(bud-crown_c).length/(1.25*s)))
                    _sprig_rosette(bud,bud-crown_c,54 if sprays else 15,0.14*s if sprays else 0.165*s,0.46,0.16,depth,3,crown_c,i*41+sb*13+cl*5,spread=0.16*s)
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
hedge(19.4,1.75,64)
for t in angles(16):
    tube((19*cos(t),1,19*sin(t)),(18*cos(t+.07),4,18*sin(t+.07)),.19,A,5)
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
        sides=12 if lod==0 else 8
        def profile(y,r=1):
            return (y,19.6*r,pi/sides+(y*pi/64 if style==1 else 0),0,0)
        steps=8 if style==1 and lod<2 else 1
        skin([profile(32*i/steps) for i in range(steps+1)],G,sides)
        if lod<2:
            for j in range(0,8,1 if not lod else 2):
                y=j*4
                skin([profile(y,1.048),profile(y+(.95 if style==2 else .44),1.048)],'stone' if style==2 else A,sides)
                if style==3 and j%4==0:
                    ring(19,y,2,.52,A,24); (ring(20,y+.85,.7,.42,L,24) if lod else hedge(20,y+.7,72))
                    if not lod:
                        for t in angles(8): tree(20*cos(t),y+.7,20*sin(t),.92)
            for t in angles(8):
                if style==1:
                    for j in range(8):
                        def edge(k): return (19.9*cos(t+pi/8+k*pi/16),k*4,19.9*sin(t+pi/8+k*pi/16))
                        tube(edge(j),edge(j+1),.41,A,6 if lod else 10)
                else:
                    box(7.35,16,18,.88,32,1.3,A,t)
                    if not lod:
                        # Vertical neon spine strip + exo-buttress ribs
                        if int(round(t*4/pi))%2==0:
                            box(7.85,16,18.7,.14,30,.14,I if style in (0,4) else ('pink' if style==3 else W),t)
                        for x in range(-6,7,3):
                            box(x,16,18.25,.20 if style!=2 else .67,32,.85 if style else .50,'stone' if style==2 else A,t)
                        if style==2:
                            for j in range(6): box(0,26+j*.72,19,14,.28,1.6,D,t)
                            # Recessed sky-atrium shelf
                            box(0,14,19.6,10.5,.45,2.2,D,t)
                            box(0,14.3,20.5,9.6,.14,.14,W,t)
                        if style==0:
                            for y in [8,24]:
                                box(0,y,19,10,.35,2.3,A,t)
                                box(0,y+1,20.1,10,.16,.16,I,t)
                    if style==4:
                        for d in [-1,1]:
                            tube(((19*cos(t)-d*7*sin(t)),0,19*sin(t)+d*7*cos(t)),(19*cos(t)+d*7*sin(t),32,19*sin(t)-d*7*cos(t)),.58,A,6 if lod else 12)
                        if not lod:
                            box(0,18,19.4,8.8,1.2,2.4,D,t)
                            box(0,18.7,20.4,8.2,.14,.16,'pink',t)
            if not lod and style in (0,2,4):
                # Occupied balconies: a thin slab, a rail on posts and a planter or an AC unit.
                for k,t in enumerate(angles(8)):
                    y=4*(1+(k*5+style)%7); x=-3.4+6.8*_hash01(k,style)
                    if style==0 and y in (8,24): continue
                    box(x,y,19.9,6.2,.18,2,'stone',t)
                    box(x,y+1.12,20.82,6.1,.07,.07,A,t); box(x,y+.6,20.82,6.1,.04,.04,A,t)
                    for q in (-3,-1,1,3): box(x+q,y+.6,20.82,.06,1.05,.06,A,t)
                    box(x+2.1,y+.42,19.7,1,.66,.5,D if k%2 else 'stone',t)
            ring(19.7,1.1,.26,.14,W if style%2 else I,12 if lod==0 else 8)
            if not lod:
                # Mid-bay stepped sky-deck collar
                ring(20.3,16.0,.35,.18,D,12)
                ring(20.6,16.1,.10,.08,I if style%2==0 else W,12)
        emit(f'Bay{style}L{lod}',.047 if not lod and style!=3 else 0)
for i in range(6):
    for lod in range(3):
        steps=[24,12,6][lod]
        n_sides=12 if (i==1 and lod<2) else (4 if i==4 else 8)
        for side in ([-1,1] if i==2 else [0]):
            def level(j,scale=1):
                f=j/steps
                radius=[20-13*f,18,8,14+4*sin(3*pi*f),21-17*f,20-18*f**.7][i]
                return (f*200,radius*scale,pi/n_sides+f*(2.2 if i==1 else 0),side*(10+2*cos(f*tau))+(5*sin(f*pi*3) if i==3 else 0),0)
            skin([level(j) for j in range(steps+1)],G,n_sides)
            if i==0:
                # Tapered needle arcology: vertical fin ribs + luminous collars + twin crown antennae
                if lod==2:
                    for y_c,r_c in [(60,16.5),(120,12.5),(170,9.2)]:
                        ring(r_c,y_c,.8,.9,I,8)
                    for d in (-1,1):
                        tube((d*3.5,192,0),(d*1.8,248,0),1.1,A,5,.15)
                else:
                    for k in range(4):
                        ang=k*pi/2
                        box(0,105,0,1.4,190,26-k*0,A,ang)
                    for y_c,r_c in [(50,17.2),(105,13.6),(160,9.8)]:
                        ring(r_c,y_c,.7,.6,I,8)
            if i==1:
                # Helical twist tower with exterior glowing spiral ribbon bands (visible even on L2)
                for k in range(2):
                    ang0=k*pi
                    for j in range(steps):
                        f0=j/steps; f1=(j+1)/steps
                        a0=pi/n_sides+f0*2.2+ang0; a1=pi/n_sides+f1*2.2+ang0
                        tube((19.0*cos(a0),f0*200,19.0*sin(a0)),(19.0*cos(a1),f1*200,19.0*sin(a1)),.55 if lod==2 else .45,I if k==0 else 'pink',4)
            if i==3:
                if lod<2:
                    for d,y in [(-1,47),(1,111),(-1,179)]:
                        box(d*10,y,0,24,9,14,D)
                        for k in [-4,4]: box(d*10,y+k,0,24.5,.55,14.5,W)
                        for z in [-6,6]: tube((0,y-20,z),(d*21,y-4,z),.6,A)
                else:
                    for d,y in [(-1,52),(1,116),(-1,174)]:
                        box(d*10,y,0,22,8,12,D)
                        box(d*10,y+4.2,0,22.5,.7,12.5,W)
            if i==4:
                # Stepped Neo-Ziggurat with terraced luminous bands and apex spire
                for y in range(20,190,32 if lod==2 else 18):
                    r_z=21.5-y*.085
                    ring(r_z,y,1.4,.9,I if (y//20)%2==0 else W,4)
                tube((0,196,0),(0,246,0),1.8,I,6,.2)
                if lod<2:
                    for y in range(12,198,16):
                        radius=22-y*.085
                        for t in angles(8): ball(.85*radius*cos(t),y+1,.85*radius*sin(t),3,2.6,3,L,6)
            if i==5:
                # Colossal Mega-Spire orbital anchor with radial buttress fins & beacon rings
                for y_r,r_r in [(48,14),(108,10),(162,7)]:
                    ring(r_r,y_r,1.6,1.2,I if y_r<120 else W,8)
                for ang in (0,pi/2):
                    box(0,85,0,2.2,165,30,D,ang)
            if lod==2:
                for j in range(1,steps):
                    a=level(j,1.05)
                    skin([a,(a[0]+3.2,*a[1:])],D if j%2 else A,n_sides)
            if lod<2:
                for j in range(steps):
                    a=level(j,1.09)
                    skin([a,(a[0]+1.3,*a[1:])],A if j%4 else W,n_sides)
                    for k in angles(8 if lod==0 and i!=4 else 4):
                        def point(q):
                            y,r,t,x,z=level(q,1.02)
                            return (x+r*cos(t+k),y,r*sin(t+k))
                        tube(point(j),point(j+1),.43,A,6)
        if i==2:
            # Linked twin cyber-blades with illuminated sky-bridges & central energy core
            for y in [48,96,144,186]:
                box(0,y,0,24,7,8,A); box(0,y,4.2,24,.7,.6,I)
            tube((0,40,0),(0,192,0),.9,I,6)
        if i in (0,5): tube((0,198,0),(0,252,0),2,A,8,.18)
        emit(f'Icon{i}L{lod}')
for i in range(4):
    skin([(0,18,0,0,0),(4,16,0,0,0)],D)
    for j in range(5): ring(17,j*.8,.7,.15,A,16)
    if i==0:
        ring(13,4.2,.26,.1,I)
        ring(9,5.0,.45,.25,D,16)
        for x in [-3,3]: box(x,4.2,0,1,.2,11,'white')
        box(0,4.2,0,6,.2,1,'white')
        ball(0,6.0,0,4.2,3.0,4.2,G,10)
    if i==1:
        for t in angles(12):
            tube((16*cos(t),3,16*sin(t)),(6*cos(t+.55),22,6*sin(t+.55)),.46,A)
        ring(8.5,18,.35,.22,I,16)
        tube((0,4,0),(0,52,0),2,I,8,.12)
    if i==2:
        for t in angles(12): tree(12*cos(t),4,12*sin(t),1.3)
        ring(14,4.4,.3,.2,W,16)
    if i==3:
        for x in [-8,0,8]:
            box(x,7,0,6,7,13,A)
            tube((x,10,0),(x,25+x,0),.38,D)
            ball(x,25+x,0,.5,.5,.5,'red')
        for y in [6,12]: box(0,y,9,23,.4,.4,W)
        for x in [-11,11]: box(x,9,9,.4,6,.4,W)
        # Angled holographic projector ring
        for t in angles(16):
            box(11*cos(t),14+3*sin(t),11*sin(t),1.4,.28,.35,I,t)
    # Plant common to every roof: parapet rail, cooling fans, ducts and a dish.
    for k in range(3):
        a=k*2.1+i*.9; x,z=13.2*cos(a),13.2*sin(a)
        box(x,4.75,z,3.4,1.5,2.4,A,a); box(x,5.6,z,3.1,.2,2.1,D,a)
        for q in (-.75,.75): tube((x+q*cos(a),5.6,z+q*sin(a)),(x+q*cos(a),5.95,z+q*sin(a)),.58,D,14,.64)
        sweep([(x*.78,4.2,z*.78),(x*.72,5.4,z*.72),(x*.5,5.5,z*.5),(x*.42,4.2,z*.42)],.24,A,8)
    ring(15.8,5.05,.05,.05,A,24)
    for t in angles(24): tube((15.8*cos(t),4,15.8*sin(t)),(15.8*cos(t),5.05,15.8*sin(t)),.045,A,6)
    if i!=1: tube((9.5,4,-9.5),(9.5,11.5,-9.5),.14,A,8,.05); ball(9.5,8.2,-9.3,.9,.9,.28,A)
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
solid([[(2.17*r*cos(t),1.66*r*sin(t),z) for t in angles(24)] for z,r in [(-8,.5),(-7.6,.7),(-6.9,.88),(-6,1),(6,1),(6.9,.88),(7.6,.7),(8,.5)]],A,.7)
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
    sweep([(13*d,-2,0),(12.2*d,6,0),(12*d,8,0),(11.5*d,8.9,0),(10.6*d,9.5,0),(7*d,11,0)],[1,.62,.55,.55,.55,.5],A,16)
    ring_at=(12.6*d,.6,0); tube(ring_at,(12.55*d,1.1,0),1.12,D,16)
    tube((11.6*d,1,.6),(11.4*d,7,.6),.125,I)
    box(d*15,2,0,4.8,4,7,D)
    for j in range(6): box(d*15,1+j*.43,3.5,4,.18,.51,A)
tube((-12,11,0),(12,11,0),.82,D,16)
for x in range(-10,11,2): tube((x,11,0),(x+1,12.4,0),.117,A,8)
tube((-11,12.4,0),(11,12.4,0),.21,A,12)
emit('Portal',.09)
sweep([(0,0,0),(0,7.6,0),(-.12,8.45,0),(-.6,8.88,0),(-1.4,9,0),(-4,8.8,0)],[.27,.15,.14,.13,.12,.09],A,14)
tube((-2,8.77,0),(-4,8.67,0),.078,I)
ball(-3,8.8,0,1.27,.16,.38,D)
tube((0,0,0),(0,1,0),.39,D,12,.26)
emit('Mast',.028)
box(0,0,-.56,22,14,.84,D)
for x in (-11,11): tube((x,-8,0),(x,8,0),.25,A,14)
for x in range(-4,5):
    for y in range(-3,4): box(x*2.36,y*1.92,-.12,2.3,1.86,.1,'carbon')
for d in (-1,1):
    box(0,d*7.05,-.3,22.4,.42,1.5,A); box(d*11.05,0,-.3,.42,14.2,1.3,A)
    for x in range(-8,9,4): box(x,d*7.4,-.9,.3,1.1,.3,D)
for x in (-8,-2.7,2.7,8): tube((x,-7,-1.9),(x,7,-1.9),.16,A)
for y in (-5,0,5): tube((-10,y,-1.9),(10,y,-1.9),.16,A)
for x in (-8,-2.7,2.7):
    for y in (-5,0): tube((x,y,-1.9),(x+5.35,y+5,-1.9),.09,A,8)
for x in (-8,2.7): box(x+2,-3,-1.5,2.2,1.6,.9,D)
emit('Frame',.05)
box(0,0,0,12,1.3,5,A)
# Neat recessed planter boxes & coping around the deck perimeter.
box(0,.68,0,11.3,.12,4.3,B)
for side in (-1,1):
    box(0,.74,side*2.32,11.8,.28,.36,A)
    for j in range(-5,6):
        box(j*1.05,.90,side*2.32,.92,.06,.44,A)
for x_s in (-5.78,5.78): box(x_s,.74,0,.44,.28,4.6,A)
# Place all 4 distinct species prominently across the planter (Maple, Willow, Bamboo, Linden).
for idx,j in enumerate(range(-4,5,2)):
    species=[0,1,2,3,0][idx]
    tree(j,.7,sin(j)*.85,[0.96,1.04,1.08,1.02,0.92][idx],True,kind=species)
# Low groundcover ferns & moss tufts around tree bases so the planter bed reads lush.
for i in range(34):
    gx=-5.0+10.0*(i/33.0)+0.22*sin(i*3.7)
    gz=-1.65+3.3*_hash01(i,2.9,1.3)
    gc=Vector((gx,0.74,gz))
    _sprig_rosette(gc,Vector((0,1,0)),16,0.24+0.10*_hash01(i,4.1,2.2),0.36,0.18,0.72,1 if i%3==0 else 3,gc-Vector((0,0.4,0)),i*23.1,spread=0.20)
# Lush trailing vines draping cleanly over the planter edges.
for i in range(28):
    x=-5.4+10.8*(i/27.0)+0.15*sin(i*3.1)
    for side in (-1,1):
        vine_len=0.72+0.55*_hash01(i,side,4.2)
        p_top=Vector((x,0.88,side*2.52))
        p_mid=Vector((x+0.08*sin(i*2.3),0.45,side*2.62))
        p_bot=Vector((x-0.06*cos(i*1.9),0.88-vine_len,side*2.58))
        tube(p_top,p_mid,0.015,B,4,0.010)
        tube(p_mid,p_bot,0.010,B,4,0.005)
        for st in range(5):
            pt=p_top.lerp(p_mid,st/4.0) if st<3 else p_mid.lerp(p_bot,(st-2)/2.0)
            spray(pt,i*1.7+st+side*1.2,0.24,-0.65+0.25*sin(st+i),kind=3,depth_v=0.78)
# Dense climbing jasmine on framed lattice trellises.
for x in (-5.4,5.4):
    for i in range(3):
        tube((x+i*.26,.72,-1.8),(x+i*.26,3.35,-1.8),.028,A)
    for h in (1.25,1.95,2.65,3.25):
        tube((x-.05,h,-1.8),(x+.57,h,-1.8),.022,A)
    for st in range(3):
        prev=Vector((x+st*0.24,0.74,-1.76))
        for j in range(1,16):
            nxt=Vector((x+0.26+0.22*sin(j*0.68+st*1.8),0.74+0.165*j,-1.74+0.05*cos(j+st)))
            tube(prev,nxt,0.013,B,4,0.009)
            spray(nxt,j*1.9+st,0.25,0.28*sin(j+st),kind=3,depth_v=0.86)
            prev=nxt
emit('Garden')
# Sleek curved skybridge transit tube with glowing cyan/amber side channels
solid([[(x,r*2.6*cos(t),r*2.2*sin(t)) for t in angles(18)] for x,r in [(-12,.92),(-6,1.0),(6,1.0),(12,.92)]],D,1.1)
for d in [-1,1]:
    box(0,d*3.1,0,24,.48,4.8,A)
    box(0,d*2.72,2.55,24,.16,.20,I if d>0 else W)
    for j in range(-12,12,4): tube((j,-3,d*2.55),(j+4,3,d*2.55),.24,A,5)
emit('Bridge')

# Colossal distant tiered Mega-Arcology spire for the outer horizon ring (lean tris)
for y0,y1,r0,r1,mat_tier in [(0,65,42,32,G),(65,135,30,20,G),(135,205,18,8,G)]:
    skin([(y0,r0,pi/4,0,0),(y1,r1,pi/4,0,0)],mat_tier,4)
    ring(r0+.6,y0+2,1.6,1.2,D,4)
    ring(r0+.9,y0+3.4,.6,.5,I if y0==65 else W,4)
for ang in (0,pi/2):
    box(0,90,0,4.5,175,68,D,ang)
tube((0,202,0),(0,275,0),2.4,I,6,.2)
emit('Arcology')

# Sleek futuristic overhead half-arch / energy portal framing the track (clears 24m x 12m corridor)
for d in [-1,1]:
    sweep([(d*14.6,-2,0),(d*14,7,0),(d*13.7,9.4,0),(d*13,11.4,0),(d*11.7,13.2,0),(d*10.2,14.3,0),(d*8.4,14.8,0),(0,14.95,0)],[.9,.68,.63,.6,.58,.55,.52,.5],D,18)
    for q in (.2,.45,.7): tube((d*(14.6-.6*q),-2+9*q,0),(d*(14.6-.6*q-.02),-1.6+9*q,0),1,A,18)
    tube((d*13.4,1.2,.45),(d*13.0,8.5,.45),.14,I,6)
sweep([(x,14.33+.13*(1-abs(x)/8.2),0) for x in (-8.2,-4,0,4,8.2)],.12,I,8)
for d in (-1,1): sweep([(d*13.35,9.2,0),(d*12.5,11.1,0),(d*11.3,12.7,0),(d*9.9,13.75,0),(d*8.6,14.25,0)],.1,I,8)
for x in range(-6,7,3):
    box(x,15.4,0,1.4,.42,.9,A)
emit('HoloArch')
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
def _crot(p,rx,ry):
    x,y,z=p
    y,z=y*cos(rx)-z*sin(rx),y*sin(rx)+z*cos(rx)
    x,z=x*cos(ry)+z*sin(ry),-x*sin(ry)+z*cos(ry)
    return (x,y,z)
def _rr(w,h,r,n=4):
    # Rounded rectangle, counter-clockwise.
    return [(x*(w/2-r)+r*cos(q+k*pi/2/n),y*(h/2-r)+r*sin(q+k*pi/2/n)) for x,y,q in ((1,1,0),(-1,1,pi/2),(-1,-1,pi),(1,-1,3*pi/2)) for k in range(n+1)]
def _place(c,p,rx=0,ry=0): return Vector(c)+Vector(_crot(p,rx,ry))
def _pad(cx,cy,cz,w,h,d,m,rx=0,ry=0,r=None,lip=None):
    # Moulded part: rounded outline of radius r, rounded over by `lip` at both ends of its depth.
    r=r or .32*min(w,h); lip=lip or min(.35*d,.8*r)
    rows=[]
    for e in (-1,1):
        for k in range(4) if e<0 else range(3,-1,-1):
            t=k/3*pi/2; inset=lip*(1-sin(t))
            rows.append([_place((cx,cy,cz),(x,y,e*(d/2-lip*(1-cos(t)))),rx,ry) for x,y in _rr(w-2*inset,h-2*inset,max(r-inset,.0004))])
    solid(rows,m,.9)
def _band(rows,m):
    # Closed both ways, so nothing caps the middle.
    k=len(verts); n=len(rows[0]); verts.extend(p for row in rows for p in row)
    for i in range(len(rows)):
        for j in range(n):
            soft[len(faces)]=1.1
            faces.append(tuple(k+(q%len(rows))*n+z%n for q,z in ((i,j),(i+1,j),(i+1,j+1),(i,j+1)))); tags.append(m)
def _frame(c,w,h,rx,ry,r=.010,deep=.012):
    # Screen or vent surround: a thin rolled lip, a hairline of alloy and a recessed back plate.
    solid([[_place(c,(x,y,z),rx,ry) for x,y in _rr(w+2*o,h+2*o,r+o,5)] for o,z in ((.004,-deep),(.0075,-deep*.5),(.008,.008),(.0072,.0125),(.0055,.0145),(.0035,.0140),(.0022,.0115),(.0015,.004))],'carbon',1.0)
    path=_rr(w+.0155,h+.0155,r+.0077,5)
    _band([[_place(c,(x*(1+.0011*cos(t)/w),y*(1+.0011*cos(t)/h),.0095+.0013*sin(t)),rx,ry) for t in angles(6)] for x,y in path],A)
def _chaikin(prof,n=2):
    for _ in range(n):
        prof=[tuple(p*(1-f)+q*f for p,q in zip(prof[i],prof[(i+1)%len(prof)])) for i in range(len(prof)) for f in (.22,.78)]
    return prof
def _stitch(pts):
    for a,b in zip(pts,pts[1:]):
        a,b=Vector(a),Vector(b)
        tube(a.lerp(b,.18),a.lerp(b,.82),.0009,A,4)
# Padded dash roll in suede with a saddle-stitched seam (vanishing point unobstructed above y=-0.31)
def _dash(u,p): return (u*1.16,-.458+.056*u*u+p[1],-.620+.175*u*u+p[0])
_roll=_chaikin([(-.018,.082),(.038,.076),(.058,.030),(.060,-.065),(-.020,-.088),(-.076,.042)])
solid([[_dash(k/40,p) for p in _roll] for k in range(-40,41)],'suede',1.2)
_stitch([_dash(k/90,(.0482,.0535)) for k in range(-90,91)])
# Upper glare-shield binnacle hood & brushed-alloy / cyan holo emitter lip (raised +0.028m for full center screen clearance)
_hood_rows=[]
for k in range(-28,29):
    u=k/28; arch=1-u*u
    prof=_chaikin([(-.055,.008),(.032,.011),(.043,-.001),(.028,-.010),(-.052,-.006)])
    _hood_rows.append([(u*.58,-.350+.066*arch+py,-.625+.025*u*u+pz) for pz,py in prof])
solid(_hood_rows,'carbon',1.2)
# Upper holographic projector emitter bar along the cowl lip
_pad(0,-.284,-.598,.46,.011,.034,D,-.12,0,.005)
_pad(0,-.2795,-.588,.40,.0045,.012,I,-.12,0,.002)
sweep([(u*1.10,-.458+.056*u*u+.0835,-.620+.175*u*u+.030) for u in [j/14 for j in range(-14,15)]],.0026,A,8)
sweep([(u*.56,-.350+.066*(1-u*u)+.009,-.625+.025*u*u+.038) for u in [k/20 for k in range(-11,12)]],.0026,I,8)
# Screen surrounds: raised centre, wings turned in 24 degrees, each over a vent with separate vanes.
_frame((0,-.340,-.588),.366,.126,-.18,0)
for d in (-1,1):
    ry=-d*.419
    _frame((d*.355,-.388,-.535),.226,.116,-.20,ry)
    vent=(d*.352,-.487,-.487)
    _frame(vent,.150,.030,-.32,ry,.013,.03)
    for j in range(4): _pad(*_place(vent,(0,-.0111+j*.0074,.0075),-.32,ry),.146,.0024,.010,A,-.32+.25,ry,.0011,.001)
    _pad(*_place(vent,(d*.018,-.0036,.0115),-.32,ry),.009,.012,.006,A,-.32,ry,.0025)
# Slim aerodynamic A-pillars, door-side armrests and pull handles
for d in (-1,1):
    lo=Vector((d*1.15,-.51,-.65)); hi=Vector((d*.48,.95,-.70))
    solid([[ap+Vector((d*px,0,pz)) for px,pz in _chaikin([(-.026,.028),(.018,.044),(.034,-.030),(-.022,-.044)])] for ap in (lo,hi)],'suede',1.2)
    tube((d*1.116,-.50,-.624),(d*.446,.95,-.674),.004,A,10)
    rest=(d*.64,-.490,-.36); turn=-d*.25
    _pad(*rest,.18,.11,.36,'suede',.12,turn,.042,.045)
    _stitch([_place(rest,(-d*.062,.0535,-.13+k*.0105),.12,turn) for k in range(26)])
    sweep([_place(rest,q,.12,turn) for q in ((-d*.055,.050,.11),(-d*.060,.070,.100),(-d*.064,.077,.07),(-d*.064,.079,0),(-d*.064,.077,-.07),(-d*.060,.070,-.100),(-d*.055,.050,-.11))],[.0065,.0060,.0055,.0055,.0055,.0060,.0065],A,12)
# Steering column: tapered two-part moulded shroud, with an alloy collar at the wheel
def _shroud(z,grow=0):
    f=(z+.60)/.17; w=.150-.066*f; h=.074-.026*f; y=-.383+.012*f
    out=[]
    for t in angles(28):
        c,q=cos(t),sin(t)
        out.append((copysign(abs(c)**.62,c)*(w/2+grow),y+copysign(abs(q)**(.75 if q>0 else .62),q)*(h/2+grow),z))
    return out
solid([_shroud(-.60+k*.0165) for k in range(11)]+[_shroud(-.432,-.002),_shroud(-.430,-.006)],'suede',1.0)
_band([[Vector((a[0]*(1+.028*cos(t)),(a[1]+.371)*(1+.05*cos(t))-.371,-.446+.0035*sin(t))) for t in angles(8)] for a in _shroud(-.446)],A)
for d in (-1,1): sweep([(d*.045,-.374,-.475),(d*.075,-.368,-.468),(d*.108,-.360,-.462),(d*.122,-.357,-.461)],[.0045,.004,.005,.0062],D,12)
emit('Cabin')
# Butterfly yoke: rounded carbon hub with a readout recess, moulded spokes, suede grips and blade paddles
_hub=_chaikin([(-.080,-.072),(.080,-.072),(.094,-.042),(.094,.004),(.076,.022),(-.076,.022),(-.094,.004),(-.094,-.042)])
solid([[(x*g,(y+.026)*g-.026,z) for x,y in _hub] for z,g in ((-.024,.90),(-.022,.96),(-.017,.995),(-.012,1),(.004,1),(.0095,.99),(.0128,.965),(.0142,.93))],'carbon',.8)
_frame((0,-.034,.0085),.082,.040,0,0,.005,.004)
_pad(0,.0135,.0125,.146,.013,.019,D,0,0,.006,.003)
for d in (-1,1):
    for y,m in ((-.014,D),(-.034,I),(-.054,D)):
        tube((d*.066,y,.012),(d*.066,y,.0162),.0072,A,20); ball(d*.066,y,.0162,.0052,.0052,.0026,m,16)
    # Twin spoke: a slim moulding split by an alloy inlay
    _pad(d*.124,-.034,0,.094,.027,.018,'carbon',0,-d*.10,.010)
    _pad(d*.124,-.034,.0086,.066,.0032,.0024,A,0,-d*.10,.0014)
    _grip=[(.130,-.112,.004,.0065),(.142,-.106,.004,.0125),(.168,-.088,.006,.0185),(.186,-.046,.008,.0215),(.188,.005,.008,.021),(.176,.048,.006,.0185),(.150,.072,.003,.0145),(.128,.077,0,.0085),(.121,.0775,0,.004)]
    sweep([(d*x,y,z) for x,y,z,_ in _grip],[r for *_,r in _grip],'suede',20)
    _stitch([(d*(x-r*.80),y,z+r*.62) for (x,y,z,r) in [tuple(p*(1-f)+q*f for p,q in zip(_grip[i],_grip[i+1])) for i in range(2,6) for f in (0,.25,.5,.75)]])
    _pad(d*.160,-.012,.0205,.010,.020,.006,I,0,-d*.18,.0045)
    # Paddles behind the spokes (rotate with Yoke!): thin blades raked out to the fingertips
    solid([[(d*x,y,z+g) for x,y in _chaikin([(.100,-.026),(.150,-.040),(.166,.016),(.158,.046),(.128,.040),(.104,.004)])] for z,g in ((-.034,0),(-.030,0))],'carbon',.5)
    _pad(d*.106,-.018,-.027,.030,.015,.012,D,0,-d*.10)
emit('Yoke')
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
box(0,2,-.46,6.8,3,.12,'stone')
box(0,3.4,.1,6.6,.07,.5,'cabinLight')
for x in range(-3,4):
    box(x,1.9,-.28,.085,3.5,.3,A)
    box(x,1,.28,.93,1.2,1,D)
    box(x,1.65,.28,.95,.1,1.16,A)
    for j in range(3): tube((x+.27*j-.3,1.7,.55),(x+.27*j-.3,1.89+j*.08,.55),.075,W)
for x in range(-3,4):
    for j in range(3):
        box(x,2.0+j*.52,-.22,.86,.035,.3,A); box(x,2.47+j*.52,-.36,.84,.05,.05,'cabinLight')
        for q in range(5):
            h=.16+.2*_hash01(x,j,q)
            tube((x-.33+q*.165,2.02+j*.52,-.18),(x-.33+q*.165,2.02+j*.52+h,-.18),.055,('stone','bark','airframe','carbon','stone','pink')[int(6*_hash01(q,x,j)*(.8 if j%2 else 1))],7,.055 if q%2 else .022)
for i in range(12):
    x=i*.65-3.575
    box(x,3.68,.54,.65,.18,2.5,D if i%2 else 'pink')
    box(x,3.47,1.76,.65,.35,.08,D if i%2 else 'pink')
for x in [-3.8,3.8]:
    tube((x,0,1.54),(x,3.6,1.54),.08,A)
    for i in range(2): ball(x,2.15+i*.68,1.8,.31,.37,.31,W)
for i in range(3): tube((-4,4.25+i*.46,0),(4,4.25+i*.46,0),.185,A,10)
emit('Kiosk')

# Local +Z faces the race. Ten distinct poses (Fan0..Fan9) with sculpted faces, hair & hands.
def _rot_x(p,a,pivot):
    if abs(a)<1e-5: return Vector(p)
    v=Vector(p)-Vector(pivot)
    c,s=cos(a),sin(a)
    return Vector((v.x,v.y*c-v.z*s,v.y*s+v.z*c))+Vector(pivot)

def _open_shell(rings,mat,th=0.015):
    # Each ring is a list of (x, y, z) points along the open C-arc from right-front to left-front.
    # Build clean quad-only outer, inner, front-edge and top/bottom rim faces.
    m=len(rings[0]); r_cnt=len(rings)
    out_idx=[]; in_idx=[]
    for row in rings:
        center=Vector((0,row[0][1],0))
        ko=len(verts); verts.extend(row); out_idx.append(ko)
        ki=len(verts)
        for p in row:
            pv=Vector(p)
            d=(pv-center)
            dn=d.normalized() if d.length>1e-4 else Vector((0,0,-1))
            verts.append(pv-dn*th)
        in_idx.append(ki)
    for j in range(r_cnt-1):
        ko0,ko1=out_idx[j],out_idx[j+1]
        ki0,ki1=in_idx[j],in_idx[j+1]
        for i in range(m-1):
            faces.append((ko0+i,ko0+i+1,ko1+i+1,ko1+i)); tags.append(mat)
            faces.append((ki0+i+1,ki0+i,ki1+i,ki1+i+1)); tags.append(mat)
        # Front vertical opening edges
        faces.append((ki0,ko0,ko1,ki1)); tags.append(mat)
        faces.append((ko0+m-1,ki0+m-1,ki1+m-1,ko1+m-1)); tags.append(mat)
    # Top and bottom rim quads
    for i in range(m-1):
        faces.append((out_idx[0]+i+1,out_idx[0]+i,in_idx[0]+i,in_idx[0]+i+1)); tags.append(mat)
        faces.append((out_idx[-1]+i,out_idx[-1]+i+1,in_idx[-1]+i+1,in_idx[-1]+i)); tags.append(mat)

def _make_hand(elbow,hand,d,grip=0.35,palm_inward=None):
    e_v=Vector(elbow); h_v=Vector(hand)
    u=(h_v-e_v).normalized()
    inward=Vector(palm_inward if palm_inward is not None else (-d,0.0,0.18))
    palm_n=inward-u*inward.dot(u)
    if palm_n.length<1e-4: palm_n=u.orthogonal()
    palm_n.normalize()
    thumb_side=palm_n.cross(u).normalized()*d
    # Wrist -> palm base -> knuckles -> knuckle arch (flattened sculpted palm)
    palm_rings=[]
    for f,ws,wt in [(0.0,0.023,0.016),(0.026,0.033,0.016),(0.068,0.036,0.014),(0.082,0.028,0.010)]:
        c=h_v+u*f+palm_n*(0.004*sin(f*40))
        palm_rings.append([c+thumb_side*(ws*cos(t))+palm_n*(wt*sin(t)) for t in angles(10)])
    solid(palm_rings,'skin')
    # Four graduated curved fingers in local forearm frame
    knuckle_base=h_v+u*0.072
    for k,flen in enumerate([0.065,0.072,0.066,0.052]):
        off=(1.5-k)*0.017
        p0=knuckle_base+thumb_side*off+palm_n*0.003
        p1=p0+u*(flen*0.52)+palm_n*(flen*0.32*grip)
        p2=p1+u*(flen*0.44)+palm_n*(flen*0.62*grip)
        tube(p0,p1,0.0085,'skin',6,0.0072)
        tube(p1,p2,0.0072,'skin',6,0.0052)
    # Angled thumb along radial/anterior side
    t0=h_v+u*0.018+thumb_side*0.026+palm_n*0.005
    t1=h_v+u*0.044+thumb_side*0.044+palm_n*0.014
    t2=h_v+u*0.064+thumb_side*0.040+palm_n*(0.022+0.012*grip)
    tube(t0,t1,0.0115,'skin',6,0.009)
    tube(t1,t2,0.009,'skin',6,0.0065)

def _make_arm(shoulder,elbow,hand,d,sleeve_mat,width=1.0,rolled=False,grip=0.35,palm_inward=None):
    s_v=Vector(shoulder); e_v=Vector(elbow); h_v=Vector(hand)
    # Shoulder joint uses the pose's actual sleeve material, never hardcoded 'jacket'.
    ball(s_v.x,s_v.y-0.012,s_v.z,0.068*width,0.064,0.068,sleeve_mat,10)
    def seg_loft(a,b,r0,r1,mat,steps=5):
        u=(b-a).normalized(); v=u.orthogonal().normalized(); w=u.cross(v)
        rows=[]
        for i in range(steps+1):
            f=i/steps
            r=(r0+(r1-r0)*f)*(1.0+0.04*sin(f*pi))
            rows.append([a.lerp(b,f)+(v*cos(t)+w*sin(t))*r for t in angles(10)])
        solid(rows,mat)
    seg_loft(s_v,e_v,0.068*width,0.056*width,sleeve_mat,5)
    ball(*e_v,0.058*width,0.058,0.058,sleeve_mat,8)
    if rolled:
        cuff_pt=e_v.lerp(h_v,0.34)
        seg_loft(e_v,cuff_pt,0.060*width,0.057*width,sleeve_mat,3)
        tube(cuff_pt-0.012*(h_v-e_v).normalized(),cuff_pt+0.015*(h_v-e_v).normalized(),0.063*width,sleeve_mat,10,0.061*width)
        seg_loft(cuff_pt,h_v,0.048,0.033,'skin',4)
    else:
        seg_loft(e_v,h_v,0.058*width,0.040*width,sleeve_mat,5)
    _make_hand(elbow,hand,d,grip=grip,palm_inward=palm_inward)

def _make_head_and_hair(hair_style,hood_mat=None,cap_mat=None,tilt_x=0.0,lean_z=0.0):
    piv=(0,1.49,lean_z)
    def P(x,y,z): return _rot_x((x,y,z+lean_z),tilt_x,piv)
    # Defined neck
    solid([[P(r*cos(t),h,z+r*0.92*sin(t)) for t in angles(14)] for h,r,z in
           [(1.42,0.060,0.0),(1.47,0.052,0.004),(1.52,0.050,0.010),(1.55,0.055,0.014)]],'skin')
    # Sculpted head: cranium + narrowed jaw/chin + recessed eye sockets + brow ridge
    head_spec=[
        (1.530,0.028,0.082,0.012,0.015),
        (1.552,0.052,0.095,0.042,0.010),
        (1.576,0.068,0.099,0.072,0.008),
        (1.602,0.080,0.101,0.092,0.005),
        (1.634,0.085,0.097,0.104,0.002),
        (1.658,0.088,0.104,0.108,0.000),
        (1.695,0.089,0.097,0.112,-0.003),
        (1.740,0.081,0.082,0.104,-0.005),
        (1.775,0.052,0.052,0.065,-0.005),
        (1.792,0.016,0.016,0.020,-0.005),
    ]
    head_rows=[]
    for h,rx,rzf,rzb,zf in head_spec:
        row=[]
        for t in angles(20):
            ct,st=cos(t),sin(t)
            rz=rzf if st>=0 else rzb
            px=rx*ct
            pz=zf+rz*st
            if st>0.55:
                # Narrow chin/jaw toward centerline
                if h<1.59: px*=0.82+0.18*abs(ct)
                # Recessed orbital eye sockets below brow ridge
                if 1.618<=h<=1.648 and 0.16<abs(ct)<0.62:
                    pz-=0.009*(1.0-abs(h-1.633)/0.018)*sin((abs(ct)-0.16)/0.46*pi)
                # Subtle brow ridge prominence
                if 1.650<=h<=1.668 and abs(ct)<0.55:
                    pz+=0.0055*(1.0-abs(ct)/0.55)
            row.append(P(px,h,pz))
        head_rows.append(row)
    solid(head_rows,'skin')
    # Contoured triangular nose bridge (no round bead)
    nose_rows=[
        [P(0,1.658,0.104),P(-0.008,1.654,0.096),P(0,1.654,0.092),P(0.008,1.654,0.096)],
        [P(0,1.630,0.114),P(-0.010,1.628,0.099),P(0,1.627,0.094),P(0.010,1.628,0.099)],
        [P(0,1.606,0.123),P(-0.013,1.604,0.103),P(0,1.602,0.097),P(0.013,1.604,0.103)],
        [P(0,1.594,0.104),P(-0.010,1.595,0.098),P(0,1.595,0.094),P(0.010,1.595,0.098)],
    ]
    solid(nose_rows,'skin')
    # Subtle sculpted lips & mouth contour
    solid([[P(0.020*cos(t),1.573+0.003*sin(t),0.099+0.005*max(0,sin(t))) for t in angles(8)],
           [P(0.018*cos(t),1.564+0.003*sin(t),0.098+0.004*max(0,sin(t))) for t in angles(8)]],'skin')
    tube(P(-0.017,1.568,0.100),P(0.017,1.568,0.100),0.0022,'hair',6)
    # Recessed eyes, brows and ears
    for d in (-1,1):
        ball(*P(0.031*d,1.634,0.094),0.0095,0.0055,0.005,'hair',8)
        tube(P(0.016*d,1.656,0.105),P(0.044*d,1.655,0.096),0.0038,'hair',5,0.0022)
        ball(*P(0.088*d,1.624,-0.006),0.011,0.024,0.015,'skin',7)
    # Sculpted hair cap fitted tightly to skull (+0.011m shell, no sphere blobs)
    def hair_cap(back_bot=1.60,front_bot=1.695,thick=0.013,top_lift=0.012,bob=False,part=0.0):
        cap_rows=[]
        for idx,f in enumerate([0.0,0.22,0.50,0.78,0.94,1.0]):
            row=[]
            for t in angles(20):
                ct,st=cos(t),sin(t)
                y_bot=front_bot if st>0.3 else (back_bot+0.35*(front_bot-back_bot)*max(0,st+0.3))
                if bob and st>-0.4 and abs(ct)>0.45: y_bot=min(y_bot,1.535)
                h=y_bot+(1.792+top_lift-y_bot)*f
                r_fac=sin(acos(min(0.99,max(-0.99,f*0.92)))) if f>0.15 else 1.0
                rx=(0.090 if f<0.6 else 0.088*r_fac)+thick
                rzf=(0.096 if f<0.6 else 0.090*r_fac)+thick
                rzb=(0.112 if f<0.6 else 0.105*r_fac)+thick
                if bob and h<1.63 and st>-0.3: rx+=0.010; rzb+=0.008
                if part!=0.0 and st>0.2 and f>0.55 and f<0.95:
                    h+=0.012*max(0,ct*part)
                rz=rzf if st>=0 else rzb
                row.append(P(rx*ct,h,-0.005+rz*st))
            cap_rows.append(row)
        solid(cap_rows,'hair')
    if hair_style=='short_crop':
        hair_cap(back_bot=1.61,front_bot=1.692,thick=0.012,top_lift=0.014)
    elif hair_style=='hood_crop':
        hair_cap(back_bot=1.63,front_bot=1.695,thick=0.010,top_lift=0.009)
        if hood_mat:
            # Open-front hood wrapping collar & back of head cleanly
            hood_rows=[]
            arc_ts=[pi*0.64+i*(tau-pi*0.28)/14 for i in range(15)]
            for h,rx,rz,z0 in [(1.45,0.128,0.118,-0.01),(1.56,0.125,0.128,-0.015),(1.68,0.126,0.138,-0.015),(1.78,0.112,0.122,-0.015),(1.825,0.068,0.085,-0.02)]:
                hood_rows.append([P(rx*cos(t),h,z0+rz*sin(t)) for t in arc_ts])
            _open_shell(hood_rows,hood_mat,th=0.014)
    elif hair_style=='swept_medium':
        hair_cap(back_bot=1.555,front_bot=1.688,thick=0.014,top_lift=0.015,part=1.0)
    elif hair_style=='bun':
        hair_cap(back_bot=1.615,front_bot=1.695,thick=0.010,top_lift=0.008)
        solid([[P(r*cos(t),1.735+0.02*f,z+r*sin(t)) for t in angles(12)]
               for f,r,z in [(0.0,0.032,-0.105),(0.4,0.056,-0.125),(0.8,0.048,-0.148),(1.0,0.018,-0.160)]],'hair')
    elif hair_style=='cap':
        hair_cap(back_bot=1.615,front_bot=1.702,thick=0.008,top_lift=0.005)
        cm=cap_mat or 'denim'
        # Sculpted billed cap seated snugly above the brow
        solid([[P(r*cos(t),h,-0.004+r*1.10*sin(t)) for t in angles(16)]
               for h,r in [(1.674,0.101),(1.714,0.099),(1.755,0.083),(1.788,0.048),(1.800,0.015)]],cm)
        # Curved visor brim projecting forward above brow
        visor=[]
        for r_f,vy,vz in [(0.0,1.682,0.094),(0.5,1.673,0.140),(1.0,1.662,0.180)]:
            vrow=[]
            for i in range(9):
                ang=pi*0.18+i*(pi*0.64)/8
                vrow.append(P(0.102*cos(ang),vy-0.006*abs(cos(ang)),vz*sin(ang)))
            visor.append(vrow)
        _open_shell(visor,cm,th=0.006)
    elif hair_style=='bob':
        hair_cap(back_bot=1.535,front_bot=1.686,thick=0.015,top_lift=0.014,bob=True,part=-1.0)
    elif hair_style=='ponytail':
        hair_cap(back_bot=1.615,front_bot=1.695,thick=0.010,top_lift=0.009)
        tube(P(0,1.72,-0.112),P(0,1.71,-0.130),0.022,'silk',10,0.020)
        solid([[P(r*cos(t),py,pz+r*sin(t)) for t in angles(10)]
               for py,pz,r in [(1.71,-0.125,0.020),(1.67,-0.155,0.036),(1.58,-0.172,0.032),(1.49,-0.168,0.020),(1.43,-0.160,0.008)]],'hair')
    elif hair_style=='parted_quiff':
        hair_cap(back_bot=1.59,front_bot=1.690,thick=0.013,top_lift=0.020,part=1.2)

def _make_legs(style,width,seated=False,lean_z=0.0):
    for d in (-1,1):
        lx=(0.082 if style in ('slim','skirt') else 0.102)*d*width
        if seated:
            # Seated pose preserves stadium bench coordinates: hip y=0.91, foot y=0.50
            hip=Vector((lx,0.91,lean_z))
            knee=Vector((lx,0.91,0.425))
            ankle=Vector((lx,0.54,0.385))
            solid([[hip.lerp(knee,f)+Vector((r*cos(t),r*sin(t),0)) for t in angles(10)]
                   for f,r in [(0.0,0.100),(0.5,0.090),(1.0,0.078)]],'denim')
            solid([[knee.lerp(ankle,f)+Vector((r*cos(t),0,r*sin(t))) for t in angles(10)]
                   for f,r in [(0.0,0.078),(0.45,0.070),(1.0,0.056)]],'denim')
            ball(lx,0.505,0.435,0.068,0.056,0.132,'hair',9)
        else:
            r_list=[(0.08,0.056),(0.15,0.066),(0.26,0.062),(0.42,0.072),(0.49,0.074),(0.68,0.084),(0.91,0.082)]
            if style=='cargo':
                r_list=[(h,r*1.16) for h,r in r_list]
            elif style=='slim' or style=='skirt':
                r_list=[(h,r*0.92) for h,r in r_list]
            mat='hair' if style=='skirt' else 'denim'
            solid([[(lx*(1.0+0.18*(1.0-h))+r*cos(t),h,0.015*sin(h*3.0)+r*sin(t)*(0.80 if h>0.52 else 1.0)) for t in angles(10)]
                   for h,r in r_list],mat)
            if style=='cargo':
                box(lx*1.12+d*0.075,0.58,0.01,0.036,0.15,0.11,'denim')
            # Sculpted boot / shoe (sole + upper)
            ball(lx*1.18,0.055,0.050,0.064,0.048,0.132,'hair',8)
            tube((lx*1.18,0.09,0.0),(lx*1.18,0.16,0.0),0.062,'hair',8,0.060)
    if style=='skirt':
        # A-line midi skirt from waist (0.93) down to mid-calf (0.50)
        solid([[(w*width*cos(t),h,w*0.86*sin(t)) for t in angles(18)]
               for h,w in [(0.50,0.255),(0.64,0.232),(0.78,0.206),(0.90,0.188),(0.94,0.175)]],'jacket')

def _closed_torso(stations,mat,width=1.0,lean_z=0.0):
    solid([[(wx*width*cos(t),h,lean_z*(h-0.90)/0.55+wz*sin(t)) for t in angles(18)]
           for h,wx,wz in stations],mat)

def _open_coat(stations,mat,width=1.0,gap=0.42,th=0.015,lean_z=0.0,front_flare=0.0):
    arc_ts=[pi*0.5+gap+i*(tau-2.0*gap)/13 for i in range(14)]
    rings=[]
    for h,wx,wz in stations:
        lz=lean_z*max(0.0,(h-0.90)/0.55)
        rings.append([((wx*width+front_flare*max(0,sin(t)))*cos(t),h,lz+(wz+front_flare*max(0,sin(t)))*sin(t)) for t in arc_ts])
    _open_shell(rings,mat,th=th)

def _belt(h,wx,wz,mat='hair',buckle='silk'):
    solid([[(wx*cos(t),h+dy,wz*sin(t)) for t in angles(18)] for dy in (-0.022,0.022)],mat)
    box(0,h,wz+0.008,0.052,0.044,0.014,buckle)

for pose in range(10):
    width=[1.0,0.96,1.03,0.91,1.06,0.96,1.0,0.95,0.93,0.96][pose]
    lean_z=-0.035 if pose==8 else 0.0

    # 1. Legs & Footwear
    if pose==3: _make_legs('skirt',width)
    elif pose==1: _make_legs('cargo',width)
    elif pose in (2,5): _make_legs('slim',width)
    elif pose in (7,8): _make_legs('slim',width,seated=True,lean_z=lean_z)
    else: _make_legs('regular',width)

    # 2. Torso Silhouette & Garment Layering (no sinusoidal ripple!)
    if pose==0:
        # Tailored cropped tech jacket with stand-collar, inner hem peek
        tube((0,0.85,0),(0,0.92,0),0.192*width,'silk',16,0.185*width)
        _closed_torso([(0.88,0.205,0.148),(0.94,0.195,0.140),(1.04,0.184,0.132),(1.16,0.198,0.142),
                       (1.31,0.228,0.155),(1.40,0.212,0.140),(1.46,0.110,0.095)],'jacket',width)
        # Angled stand-collar
        _closed_torso([(1.43,0.095,0.088),(1.485,0.088,0.082),(1.51,0.084,0.078)],'jacket',width)
        sleeve_mat='jacket'
    elif pose==1:
        # Open-front hooded parka over contrasting inner chest panel (silk)
        _closed_torso([(0.84,0.186,0.132),(0.98,0.178,0.126),(1.18,0.195,0.138),(1.34,0.212,0.145),(1.44,0.115,0.096)],'silk',width)
        _open_coat([(0.77,0.235,0.172),(0.90,0.228,0.165),(1.08,0.218,0.158),(1.28,0.238,0.170),(1.40,0.220,0.155),(1.46,0.118,0.105)],'jacket',width,gap=0.38,th=0.016)
        sleeve_mat='jacket'
    elif pose==2:
        # Long belted rain trench/duster (hem=0.44) with wide lapel collar + inner shirt
        _closed_torso([(0.88,0.178,0.125),(1.18,0.190,0.132),(1.38,0.195,0.132),(1.46,0.095,0.082)],'silk',width)
        _open_coat([(0.44,0.268,0.195),(0.65,0.248,0.182),(0.88,0.222,0.162),(1.02,0.196,0.146),(1.20,0.214,0.158),(1.36,0.232,0.166),(1.44,0.145,0.115)],'jacket',width,gap=0.30,th=0.015)
        _belt(1.02,0.204*width,0.152,'hair','silk')
        # Wide trench lapels
        for d in (-1,1):
            box(0.085*d,1.33,0.148,0.075,0.17,0.018,'jacket',rot=0.28*d)
        sleeve_mat='jacket'
    elif pose==3:
        # Sleeveless structured vest (silk) over fitted long-sleeve shirt (denim!)
        _closed_torso([(0.88,0.180,0.128),(1.05,0.170,0.122),(1.26,0.192,0.135),(1.41,0.185,0.125),(1.46,0.092,0.082)],'denim',width)
        _open_coat([(0.89,0.196,0.142),(1.04,0.186,0.134),(1.24,0.205,0.148),(1.38,0.198,0.140),(1.44,0.118,0.098)],'silk',width,gap=0.22,th=0.014)
        # Crossbody sling bag
        tube((-0.165,1.41,0.125),(0.168,0.95,0.145),0.020,'hair',8)
        box(0.18,0.97,0.145,0.16,0.14,0.08,'hair',rot=-0.2)
        sleeve_mat='denim'
    elif pose==4:
        # Vendor: boxy workwear overshirt with contoured wrap-around front apron
        _closed_torso([(0.78,0.232,0.165),(0.94,0.228,0.162),(1.12,0.225,0.160),(1.30,0.234,0.164),(1.40,0.212,0.148),(1.46,0.112,0.095)],'jacket',width)
        # Contoured wrap-around work apron hugging torso curve + neck strap
        apron_rows=[]
        for h,wx,wz,ang_w in [(0.77,0.244,0.178,0.95),(0.94,0.240,0.175,0.88),(1.12,0.237,0.173,0.68),(1.28,0.244,0.176,0.44)]:
            apron_rows.append([(wx*width*cos(t),h,wz*sin(t)) for t in [pi*0.5-ang_w+i*(2*ang_w)/9 for i in range(10)]])
        _open_shell(apron_rows,'denim',th=0.008)
        for d in (-1,1): tube((0.08*d,1.28,0.162),(0.07*d,1.44,0.06),0.010,'hair',6)
        sleeve_mat='jacket'
    elif pose==5:
        # Asymmetric draped cape/poncho over slim trousers + scarf/cowl collar
        _closed_torso([(0.85,0.178,0.125),(1.15,0.190,0.132),(1.36,0.198,0.134),(1.45,0.092,0.080)],'silk',width)
        solid([[((w*width+0.025*cos(t+0.6))*cos(t),h+0.065*sin(t-0.4)*(1.0-(h-0.52)/0.92),w*0.86*sin(t)) for t in angles(20)]
               for h,w in [(0.52,0.31),(0.68,0.29),(0.88,0.27),(1.08,0.25),(1.28,0.24),(1.41,0.20),(1.46,0.115)]],'jacket')
        # Scarf / cowl collar
        _closed_torso([(1.40,0.125,0.112),(1.46,0.112,0.102),(1.51,0.104,0.095)],'silk',width)
        sleeve_mat='silk'
    elif pose==6:
        # Walking 1: bomber/moto jacket + clean small backpack
        _closed_torso([(0.86,0.182,0.132),(0.91,0.204,0.148),(1.03,0.194,0.140),(1.20,0.212,0.152),(1.34,0.232,0.160),(1.42,0.208,0.140),(1.46,0.105,0.092)],'jacket',width)
        _closed_torso([(1.43,0.085,0.078),(1.48,0.078,0.072)],'silk',width)
        # Small sleek backpack on back (-Z)
        box(0,1.16,-0.195,0.24,0.32,0.11,'denim')
        for d in (-1,1): tube((0.10*d,1.40,0.09),(0.11*d,1.04,-0.14),0.016,'hair',6)
        sleeve_mat='jacket'
    elif pose==7:
        # Seated 1: fitted mock-neck sweater (silk) under open cropped jacket
        _closed_torso([(0.88,0.185,0.132),(1.04,0.178,0.126),(1.24,0.198,0.140),(1.38,0.195,0.135),(1.46,0.088,0.078),(1.51,0.074,0.068)],'silk',width)
        _open_coat([(0.90,0.205,0.150),(1.04,0.198,0.144),(1.24,0.218,0.156),(1.38,0.214,0.148),(1.45,0.120,0.100)],'jacket',width,gap=0.45,th=0.016)
        sleeve_mat='jacket'
    elif pose==8:
        # Seated 2: draped open long cardigan/coat over knees, relaxed leaning-back posture
        _closed_torso([(0.88,0.180,0.128),(1.06,0.174,0.124),(1.24,0.192,0.134),(1.38,0.186,0.128),(1.46,0.090,0.080)],'silk',width,lean_z=lean_z)
        _open_coat([(0.77,0.212,0.165),(0.90,0.206,0.155),(1.08,0.198,0.145),(1.26,0.210,0.152),(1.39,0.202,0.142),(1.45,0.118,0.098)],'jacket',width,gap=0.40,th=0.015,lean_z=lean_z,front_flare=0.09)
        # Drape hem resting across thighs
        for d in (-1,1):
            tube((0.12*d,0.92,0.08),(0.11*d,0.89,0.31),0.065,'jacket',8,0.052)
        sleeve_mat='jacket'
    else:
        # Walking 2 (pose 9): long open overcoat (slim skirt <= 0.195 so arms clear at abs(x) > 0.21) + messenger bag
        _closed_torso([(0.87,0.176,0.124),(1.05,0.172,0.122),(1.24,0.192,0.134),(1.39,0.188,0.128),(1.47,0.085,0.075)],'silk',width)
        _open_coat([(0.47,0.198,0.165),(0.68,0.194,0.155),(0.88,0.190,0.148),(1.05,0.186,0.142),(1.24,0.200,0.152),(1.39,0.202,0.145),(1.45,0.120,0.098)],'jacket',width,gap=0.34,th=0.015)
        for d in (-1,1):
            box(0.08*d,1.32,0.142,0.068,0.16,0.016,'jacket',rot=0.24*d)
        # Shoulder messenger bag
        tube((-0.15,1.41,0.12),(0.18,0.88,-0.02),0.016,'hair',8)
        box(0.185,0.86,-0.02,0.075,0.20,0.25,'denim')
        sleeve_mat='jacket'

    # 3. Arms & Local-Frame Sculpted Hands
    for d in (-1,1):
        sx=0.192*d*width if pose not in (6,9) else 0.205*d*width
        shoulder=(sx,1.37,lean_z)
        if pose==0:
            if d>0:
                elbow=(0.33*width,1.56,0.06); hand=(0.37,1.87,0.13); grip=0.45; pin=(-0.4,0,0.85)
            else:
                elbow=(-0.24*width,1.11,0.02); hand=(-0.23,0.87,0.13); grip=0.25; pin=(1,0,0.2)
        elif pose==1:
            elbow=(0.33*d*width,1.57,0.07); hand=(0.38*d,1.88,0.14); grip=0.40; pin=(-0.4*d,0,0.85)
        elif pose==2:
            if d>0:
                elbow=(0.25*width,1.13,0.11); hand=(0.22,1.27,0.25); grip=0.75; pin=(-1,0,0)
            else:
                elbow=(-0.24*width,1.11,0.02); hand=(-0.23,0.87,0.11); grip=0.25; pin=(1,0,0.2)
        elif pose==3:
            elbow=(0.21*d*width,1.15,0.12); hand=(0.068*d,1.22,0.29); grip=0.65; pin=(-d,0.3,-0.4)
        elif pose==4:
            elbow=(0.26*d*width,1.13,0.12); hand=(0.17*d,1.04,0.31); grip=0.45; pin=(-d,0.5,0.2)
        elif pose==5:
            elbow=(0.235*d*width,1.12,0.03); hand=(0.225*d,0.86,0.08); grip=0.22; pin=(-d,0,0.2)
        elif pose==6:
            elbow=(0.248*d*width,1.11,0.02); hand=(0.242*d,0.85,0.04); grip=0.28; pin=(-d,0,0.15)
        elif pose==7:
            elbow=(0.23*d*width,1.13,0.11); hand=(0.155*d,0.99,0.31); grip=0.45; pin=(-d*0.5,-0.8,0.2)
        elif pose==8:
            if d>0:
                elbow=(0.23*width,1.13,0.08+lean_z); hand=(0.10,1.16,0.23); grip=0.72; pin=(-1,0,0)
            else:
                elbow=(-0.23*width,1.12,0.04+lean_z); hand=(-0.16,0.97,0.29); grip=0.35; pin=(0.5,-0.8,0.2)
        else: # pose 9 walking 2
            elbow=(0.258*d*width,1.11,0.02); hand=(0.252*d,0.84,0.04); grip=0.25; pin=(-d,0,0.15)
        _make_arm(shoulder,elbow,hand,d,sleeve_mat,width=width,rolled=(pose==4),grip=grip,palm_inward=pin)

    # 4. Sculpted Head, Face & Hair
    h_style=['short_crop','hood_crop','swept_medium','bun','cap','bob','short_crop','swept_medium','ponytail','parted_quiff'][pose]
    h_tilt=0.14 if pose==3 else (-0.08 if pose==1 else (0.04 if pose==8 else 0.0))
    _make_head_and_hair(h_style,hood_mat=('jacket' if pose==1 else None),cap_mat=('denim' if pose==4 else None),tilt_x=h_tilt,lean_z=lean_z)

    # 5. Pose Props (all using spectator slots so shader animation stays synchronized)
    if pose==2:
        # Multi-rib curved umbrella canopy + J-handle shaft
        ux,uz=0.22,0.255
        tube((ux,1.14,uz),(ux,2.27,uz),0.011,'hair',8,0.008)
        tube((ux,1.14,uz),(ux+0.035,1.10,uz),0.013,'hair',6,0.012)
        # Multi-rib umbrella dome (16 radial ribs with subtle scalloped curve)
        u_rows=[]
        for h,r in [(1.95,0.68),(2.06,0.58),(2.16,0.42),(2.23,0.22),(2.27,0.02)]:
            row=[]
            for i in range(16):
                ang=i*tau/16
                scallop=0.016*(1.0-abs((i%2)*2-1)) if h<2.18 else 0.0
                row.append((ux+(r+scallop)*cos(ang),h-scallop*0.6,uz+(r+scallop)*sin(ang)))
            u_rows.append(row)
        _open_shell(u_rows,mat='silk',th=0.008)
        # Subtle rib spines underneath + ferrule tip
        for i in range(0,16,2):
            ang=i*tau/16
            tube((ux,2.25,uz),(ux+0.67*cos(ang),1.945,uz+0.67*sin(ang)),0.005,'hair',4)
        tube((ux,2.27,uz),(ux,2.33,uz),0.009,'hair',6,0.004)
    elif pose==3:
        # Smartphone held between hands
        box(0,1.24,0.315,0.078,0.148,0.012,'hair')
        box(0,1.24,0.308,0.068,0.132,0.006,'silk')
    elif pose==8:
        # Warm beverage cup in right hand
        tube((0.08,1.13,0.24),(0.08,1.23,0.24),0.032,'silk',12,0.038)
        tube((0.08,1.23,0.24),(0.08,1.245,0.24),0.040,'hair',12,0.038)

    emit('Fan'+str(pose))
tube((0,0,-.5),(0,0,.5),.5,A,10)
emit('Duct')
ball(0,0,0,.5,.48,.49,D,8)
ball(-.11,.31,0,.26,.43,.42,A,8)
emit('ExpressPod')
ball(0,0,0,.5,.5,.5,D,10)
emit('Commuter',0,1)
# Air taxi, nose to -Z: lofted shell, bubble canopy, four lift pods.
solid([[(w*cos(t)*(1-.12*max(0,sin(t))),(hi if sin(t)>0 else lo)*abs(sin(t))**.8,z) for t in angles(14)] for z,w,lo,hi in
       [(-2.42,.2,-.1,.02),(-2.2,.55,-.26,.12),(-1.4,.84,-.4,.3),(-.2,.95,-.46,.44),(1.2,.92,-.44,.46),(2,.76,-.32,.4),(2.4,.52,-.16,.3)]],'airframe')
ball(0,.36,-.35,.7,.5,1.45,'windscreen',14)
for d in (-1,1):
    for z in (-1.45,1.35):
        tube((d*.7,-.16,z),(d*1.2,-.2,z),.13,D,8,.09)
        ball(d*1.24,-.2,z,.27,.23,.62,D); tube((d*1.24,-.47,z),(d*1.24,-.43,z),.19,I,12)
    ball(d*.42,-.02,-2.2,.17,.06,.12,'white'); ball(d*.86,.02,-.3,.05,.035,1.3,W)
    solid([[(d*.55+q*.05,.3+y,z) for q,z in ((-1,1.5+y*.8),(1,1.5+y*.8),(1,2.3+y*.5),(-1,2.3+y*.5))] for y in (0,.55)],D)
ball(0,.16,2.36,.52,.045,.06,'red'); box(0,.86,2.35,1.3,.05,.3,D)
emit('Taxi',0,1)
# Parcel hauler: cab, ribbed container on a skid frame.
solid([[(w*cos(t),(hi if sin(t)>0 else lo)*abs(sin(t))**.6,z) for t in angles(16)] for z,w,lo,hi in [(-2.5,.5,-.3,.1),(-2.2,.85,-.42,.5),(-1.6,.98,-.45,.86),(-1,1,-.45,.92)]],'airframe',1.1)
ball(0,.42,-1.95,.72,.34,.5,'windscreen',14)
box(0,.35,.75,1.9,1.5,3.3,'carbon')
for z in range(8): box(0,.35,-.8+z*.44,1.98,1.56,.1,D)
for d in (-1,1):
    box(d*.8,-.52,.2,.2,.2,4.4,A)
    for z in (-1.3,0,1.6): ball(d*1.18,-.42,z,.24,.24,.55,A); tube((d*1.18,-.7,z),(d*1.18,-.66,z),.17,I,12)
    box(d*.6,-.05,-2.38,.3,.09,.12,'white'); box(d*.7,.2,2.43,.4,.12,.05,'red'); box(d*.965,.95,.75,.03,.06,3.1,W)
emit('Hauler',.03)
# Nine moulded stand seats along Z, facing -X.
for i in range(9):
    z=i*.88-3.52
    solid([[(x,y,z+q) for x,y in ((-.24,.44),(-.2,.48),(.16,.45),(.27,.52),(.36,.96),(.33,.97),(.22,.55),(.14,.41))] for q in (-.27,.27)],'carbon',1.1)
    box(.05,.2,z,.07,.42,.3,A)
emit('Seats')
# Continuous curved ribbons with paired vertex rails and normalized arc coordinates.
for j in range(49):
    for side in (-1,1): verts.append((side*.23,-j/48,0))
    if j:
        k=j*2
        faces.append((k-2,k-1,k+1,k)); tags.append('silk')
emit('Ribbon')

bpy.ops.export_scene.gltf(filepath=os.path.abspath('kits.glb'),export_format='GLB',export_apply=False,export_morph=True,export_vertex_color='ACTIVE',export_all_vertex_colors=False)
