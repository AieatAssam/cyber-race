"""Procedural 2062 hypercar hero asset. Run with blender -b --python tools/car.py."""
import bpy, math, os
from mathutils import Vector

# Clean the file and author in metres. Blender's glTF exporter converts Z-up
# to glTF/Godot Y-up; car.gd rotates the imported root by PI.
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
for datablocks in (bpy.data.materials, bpy.data.meshes, bpy.data.curves):
    pass

def mat(name, color, metallic=0.0, rough=.35, emission=None, strength=0.0):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF'); bs.inputs['Base Color'].default_value=(*color,1)
    bs.inputs['Metallic'].default_value=metallic; bs.inputs['Roughness'].default_value=rough
    if emission:
        bs.inputs['Emission Color'].default_value=(*emission,1); bs.inputs['Emission Strength'].default_value=strength
    return m

pearl=mat('Body | lunar ceramic titanium',(.66,.73,.78),.82,.2)
dark=mat('Aero | satin graphite',(.018,.027,.038),.7,.27)
glass=mat('Glazing | smoked obsidian',(.009,.021,.031),.55,.13)
rubber=mat('Tyre | carbon elastomer',(.012,.016,.019),.05,.83)
metal=mat('Wheel | brushed palladium',(.3,.39,.44),.88,.24)
accent=mat('Accent | ion cyan',(.025,.62,.92),.45,.22,(.015,.62,1.0),5.0)
red=mat('Tail | plasma vermilion',(.7,.018,.025),.3,.22,(1,.008,.018),4.5)
amber=mat('Signal | amber',(.9,.2,.015),.2,.25,(1,.09,.008),4.0)

def mesh_obj(name, verts, faces, material, smooth=True):
    me=bpy.data.meshes.new(name+' mesh'); me.from_pydata(verts,[],faces); me.materials.append(material); me.update()
    ob=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(ob)
    if smooth:
        for p in me.polygons: p.use_smooth=True
    return ob

def bevel_cube(name, loc, scale, material, bevel=.06):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc); o=bpy.context.object; o.name=name; o.dimensions=scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True); o.data.materials.append(material)
    if bevel:
        mod=o.modifiers.new('Machined radii','BEVEL'); mod.width=bevel; mod.segments=3
        o.modifiers.new('Weighted normals','WEIGHTED_NORMAL')
    return o

def uv_sphere(name, loc, scale, material):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, location=loc); o=bpy.context.object; o.name=name; o.scale=scale
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True); o.data.materials.append(material)
    for p in o.data.polygons:p.use_smooth=True
    return o

def curve(name, points, material, radius=.018, cyclic=False, resolution_u=10, bevel_resolution=3, radii=None):
    cu=bpy.data.curves.new(name,'CURVE'); cu.dimensions='3D'; cu.resolution_u=resolution_u; cu.bevel_depth=radius; cu.bevel_resolution=bevel_resolution
    sp=cu.splines.new('NURBS'); sp.points.add(len(points)-1)
    for idx,(p,co) in enumerate(zip(sp.points,points)):
        p.co=(*co,1)
        if radii is not None: p.radius=radii[idx]
    sp.order_u=min(len(points),4); sp.use_endpoint_u=True; sp.use_cyclic_u=cyclic; ob=bpy.data.objects.new(name,cu); bpy.context.collection.objects.link(ob); cu.materials.append(material); return ob

# Single-volume electric fastback. Each station describes the underfloor,
# shoulder, glass sill, panoramic roof and their lateral offsets.
def loft(name, sections, material, radius=.025):
    rows=[]
    for y,points in sections:
        rows.append([(x,y,z) for x,z in points])
    n=len(rows[0]); verts=sum(rows,[]); faces=[]
    for i in range(len(rows)-1):
        for k in range(n):
            a=i*n+k; b=i*n+(k+1)%n
            faces.append((a,a+n,b+n,b))
    faces.extend([tuple(range(n)),tuple(reversed(range(len(verts)-n,len(verts))))])
    o=mesh_obj(name,verts,faces,material)
    mod=o.modifiers.new('Coachwork','SUBSURF'); mod.levels=2; mod.render_levels=2
    return o

def bmesh_recalc_normals(ob):
    import bmesh
    bm=bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    bm.to_mesh(ob.data); bm.free(); ob.data.update()

def prism(name, profiles, material, bevel=.005, segments=2, smooth=True):
    n=len(profiles[0]); verts=sum(profiles,[]); faces=[]
    for i in range(len(profiles)-1):
        for k in range(n):
            a=i*n+k; b=i*n+(k+1)%n
            faces.append((a,a+n,b+n,b))
    faces.extend([tuple(reversed(range(n))),tuple(range(len(verts)-n,len(verts)))])
    o=mesh_obj(name,verts,faces,material,smooth=smooth)
    bmesh_recalc_normals(o)
    if bevel:
        mod=o.modifiers.new('Machined radii','BEVEL'); mod.width=bevel; mod.segments=segments
    o.modifiers.new('Weighted normals','WEIGHTED_NORMAL')
    return o

def revolve_y(name, cx, cz, profile_yr, material, n=64, smooth=True):
    m=len(profile_yr)
    verts=[(cx+r*math.cos(t*math.tau/n),y,cz+r*math.sin(t*math.tau/n)) for y,r in profile_yr for t in range(n)]
    faces=[]
    for j in range(m):
        jn=(j+1)%m
        for i in range(n):
            a=j*n+i; b=j*n+(i+1)%n
            faces.append((a,jn*n+i,jn*n+(i+1)%n,b))
    o=mesh_obj(name,verts,faces,material,smooth=smooth)
    bmesh_recalc_normals(o)
    return o

def turbofan_blade(cx, cz, a0, material):
    radii=[.092,.140,.190,.238,.281]
    s_ring=[(1.0,0.0),(.85,1.0),(.50,1.0),(.15,1.0),(0.0,0.0),(.15,-.75),(.50,-.75),(.85,-.75)]
    stations=[]
    le_pts=[]
    for r in radii:
        u=(r-radii[0])/(radii[-1]-radii[0])
        theta_le=a0+.10*u-.26*(u*u)
        d_theta=.64-.04*u+.05*math.sin(math.pi*u)
        pitch=math.radians(52.0-24.0*u)
        y_mid=2.385+.015*math.sin(math.pi*u)
        arc=r*d_theta
        dy_span=arc*math.tan(pitch)
        thick=.014*(1.0-.64*u)
        ny=math.cos(pitch); nt=-math.sin(pitch)
        ring=[]
        for s,side in s_ring:
            u_le=1.0-s
            th=theta_le-d_theta*u_le
            y_c=y_mid-dy_span*(.5-s)
            camber=.012*math.sin(math.pi*s)
            half_t=thick*(1.45*math.sqrt(max(u_le,0.0))*(1.0-.72*u_le)+.12*(1.0-u_le))
            off=camber+side*half_t
            th_off=th+(off*nt)/r
            y_off=y_c+off*ny
            ring.append((cx+r*math.cos(th_off),y_off,cz+r*math.sin(th_off)))
        stations.append(ring)
        le_pts.append((cx+r*math.cos(theta_le),y_mid+.5*dy_span,cz+r*math.sin(theta_le)))
    prism('Rotor blade',stations,material,bevel=.0015,segments=1,smooth=True)
    return le_pts

def mirror_half(half):
    return half+[(-x,z) for x,z in reversed(half)]
deck=[]
for y,w,h in [(-2.52,.71,.47),(-2.34,1.01,.63),(-1.87,1.16,.88),(-1.49,1.19,.96),(-1.12,1.16,.89),(-.61,1.07,.78),(.25,1.04,.80),(.82,1.14,.89),(1.46,1.21,1.01),(1.83,1.19,.96),(2.03,1.12,.85),(2.24,.44,.79),(2.52,.19,.64)]:
    deck.append((y,mirror_half([(.57*w,.152),(.91*w,.29),(w,h-.19),(.998*w,h-.09),(.89*w,h),(.64*w,h-.033),(.33*w,h-.088)])))
loft('Body | continuous ceramic shoulders',deck,pearl,.041)
roof=[]
for y,w,h,z in [(-1.61,.67,.89,.74),(-1.17,.83,1.02,.73),(-.54,.885,1.26,.75),(-.12,.873,1.22,.77),(.47,.80,1.21,.79),(.98,.72,1.14,.83),(1.55,.72,1.045,.87),(2.32,.38,.78,.74)]:
    roof.append((y,mirror_half([(w*.93,z-.09),(w,z),(w*.91,z+.57*(h-z)),(w*.74,h-.047),(w*.45,h-.008),(.15*w,h)])))
loft('Glazing | continuous solar canopy',roof,glass,.032)
bevel_cube('Structural battery floor',(0,0,.16),(2.05,4.42,.16),dark,.07)
# Recessed spine heat-sink cavity, glowing HeatCore rib, and 7 individually pivoted Louvre0..Louvre6 blades.
spine_cav_rows=[]
for y_c,w_c,z_c in [(1.46,.39,1.03),(1.76,.34,.96),(2.06,.29,.87),(2.38,.23,.76)]:
    spine_cav_rows.append([(-w_c,y_c,z_c-.01),(0,y_c+.04,z_c+.008),(w_c,y_c,z_c-.01),(w_c*.75,y_c,z_c-.055),(0,y_c+.04,z_c-.048),(-w_c*.75,y_c,z_c-.055)])
prism('Spine cavity',spine_cav_rows,dark,bevel=.004,segments=1)
curve('HeatCore',[(0,1.53+j*.13,.985-.042*j) for j in range(7)],red,.011,resolution_u=8,bevel_resolution=3)
louvres=[]
for i in range(7):
    yc=1.51+i*.138
    w=.38-.026*i
    h=1.064-.044*i
    l_rows=[]
    for dy,dz in [(0.0,0.0),(.046,-.008),(.090,-.018)]:
        th=.013 if dy<.06 else .008
        l_rows.append([
            (-w,yc+dy,h+dz-.020),(0,yc+dy+.058,h+dz),
            (w,yc+dy,h+dz-.020),(w*.94,yc+dy,h+dz-.020-th),
            (0,yc+dy+.058,h+dz-th),(-w*.94,yc+dy,h+dz-.020-th),
        ])
    ob=prism(f'Louvre{i}',l_rows,dark,bevel=.003,segments=1)
    bpy.context.scene.cursor.location=(0.0,yc,h)
    bpy.ops.object.select_all(action='DESELECT'); ob.select_set(True); bpy.context.view_layer.objects.active=ob
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    louvres.append(ob)

# Continuous lower Venturi edge lip and integrated ion accent trace across the rear diffuser.
curve("Venturi edge",[(-1.08,2.24,.31),(-.98,2.55,.115),(-.665,2.64,.085),(-.34,2.66,.115),(-.18,2.67,.155),(0,2.675,.165),(.18,2.67,.155),(.34,2.66,.115),(.665,2.64,.085),(.98,2.55,.115),(1.08,2.24,.31)],metal,.028,resolution_u=10,bevel_resolution=3)
curve("Ion trace",[(-.92,2.58,.112),(-.665,2.662,.094),(-.34,2.68,.125),(-.18,2.69,.163),(0,2.695,.173),(.18,2.69,.163),(.34,2.68,.125),(.665,2.662,.094),(.92,2.58,.112)],accent,.011,resolution_u=10,bevel_resolution=3)

# Continuous wraparound tail-light housing, main Blade, and flush-recessed central brake accent.
curve('Blade frame',[(-1.11,1.65,.835),(-1.21,2.20,.795),(-1.10,2.54,.745),(-.77,2.695,.70),(-.28,2.725,.59),(0,2.735,.59),(.28,2.725,.59),(.77,2.695,.70),(1.10,2.54,.745),(1.21,2.20,.795),(1.11,1.65,.835)],dark,.052,resolution_u=14,bevel_resolution=4)
curve('Blade',[(-1.125,1.66,.860),(-1.228,2.20,.824),(-1.118,2.562,.774),(-.77,2.725,.726),(-.28,2.757,.614),(0,2.767,.614),(.28,2.757,.614),(.77,2.725,.726),(1.118,2.562,.774),(1.228,2.20,.824),(1.125,1.66,.860)],red,.025,resolution_u=14,bevel_resolution=4)
curve('Blade center',[(-.46,2.725,.605),(-.32,2.762,.582),(-.15,2.774,.569),(0,2.776,.568),(.15,2.774,.569),(.32,2.762,.582),(.46,2.725,.605)],red,.013,resolution_u=12,bevel_resolution=4,radii=[.35,.9,1,1,1,.9,.35])

# Integrated dark-carbon Venturi diffuser channel recessed beneath the twin fan shrouds.
def diffuser_channel():
    xs=[-.94,-.84,-.665,-.48,-.32,-.16,0,.16,.32,.48,.665,.84,.94]
    stations=[
        (1.98,[.095,.095,.095,.095,.098,.105,.110,.105,.098,.095,.095,.095,.095]),
        (2.30,[.105,.098,.090,.098,.135,.162,.175,.162,.135,.098,.090,.098,.105]),
        (2.61,[.112,.100,.085,.102,.152,.208,.225,.208,.152,.102,.085,.100,.112]),
    ]
    rows=[]
    for y,zs in stations:
        top=[(x,y,z+.024) for x,z in zip(xs,zs)]
        bot=[(x,y,z) for x,z in reversed(list(zip(xs,zs)))]
        rows.append(top+bot)
    prism('Keel diffuser',rows,dark,bevel=.005,segments=2)
diffuser_channel()

# Twin suction ducts leave open channels beneath the floating tail blades.
for sign in [-1,1]:
    # Flush-mounted rear-fender aero louvers matching the Flying buttress camber.
    for j in range(3):
        yc=1.54+j*.175
        t=(yc-1.27)/(.60)
        z_in=.954-.030*t; z_mid=.978-.034*t; z_out=.970-.032*t
        profiles=[]
        for dy,dz_off in [(-.064,.003),(.0,.0),(.064,-.004)]:
            prof=[
                (sign*.81,yc+dy,z_in+dz_off-.026),
                (sign*.95,yc+dy,z_mid+dz_off-.016),
                (sign*1.09,yc+dy,z_out+dz_off-.018),
                (sign*1.09,yc+dy,z_out+dz_off+.006),
                (sign*.95,yc+dy,z_mid+dz_off+.012),
                (sign*.81,yc+dy,z_in+dz_off+.002),
            ]
            profiles.append(prof[::sign])
        sc_ob=prism('Scale',profiles,pearl,bevel=.005,segments=2)
        bpy.context.scene.cursor.location=(sign*.95,yc-.064,z_mid+.003)
        bpy.ops.object.select_all(action='DESELECT'); sc_ob.select_set(True); bpy.context.view_layer.objects.active=sc_ob
        bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    fin=[]
    for y,x,w,h in [(1.27,.96,.21,.97),(1.87,1.02,.22,.94),(2.27,.99,.24,.88),(2.52,.88,.23,.84),(2.69,.72,.12,.76)]:
        fin.append((y,[(sign*(x+dx),h+z) for dx,z in [(-w,-.13),(w,-.16),(w,.055),(-w,.0)]][::sign]))
    loft('Flying buttress',fin,pearl)
    curve('Skirt',[(sign*1.1,-2,.23),(sign*1.14,-.9,.17),(sign*1.16,.97,.16),(sign*1.19,1.9,.24),(sign*1.17,2.37,.39)],accent,.022)
    curve('DRL',[(sign*.23,-2.54,.38),(sign*.94,-2.42,.51),(sign*1.16,-1.94,.75)],accent,.02)
    x=sign*.665
    # Deep-ducted closed carbon barrel with solid rear backing cavity (zero white hull bleed-through).
    barrel_prof=[
        (2.06,.285),(2.525,.285),(2.542,.298),(2.545,.318),(2.525,.332),
        (2.02,.332),(2.02,.015),(2.08,.015),(2.08,.105),
    ]
    revolve_y('Fan duct',x,.422,barrel_prof,dark,n=64,smooth=True)
    # Chamfered brushed-titanium exhaust lip seated at the duct mouth.
    lip_prof=[(2.518,.295),(2.542,.298),(2.548,.312),(2.542,.326),(2.518,.328),(2.512,.312)]
    revolve_y('Fan lip',x,.422,lip_prof,metal,n=64,smooth=True)
    # Deep-recessed internal plasma-core ring behind the rotor blades.
    bpy.ops.mesh.primitive_torus_add(major_radius=.245,minor_radius=.007,major_segments=64,minor_segments=12,location=(x,2.14,.422),rotation=(math.pi/2,0,0))
    ob=bpy.context.object; ob.data.materials.append(accent)
    for p in ob.data.polygons: p.use_smooth=True
    # 7 recessed stator outlet guide vanes pitched opposite to rotor swirl.
    for j in range(7):
        a=math.tau*j/7
        r0,r1=.095,.287
        a1=a-.24
        st_rows=[
            [(x+r0*math.cos(a),2.10,0.422+r0*math.sin(a)),(x+r0*math.cos(a+.06),2.10,0.422+r0*math.sin(a+.06)),(x+r0*math.cos(a1+.06),2.26,0.422+r0*math.sin(a1+.06)),(x+r0*math.cos(a1),2.26,0.422+r0*math.sin(a1))],
            [(x+r1*math.cos(a),2.10,0.422+r1*math.sin(a)),(x+r1*math.cos(a+.022),2.10,0.422+r1*math.sin(a+.022)),(x+r1*math.cos(a1+.022),2.26,0.422+r1*math.sin(a1+.022)),(x+r1*math.cos(a1),2.26,0.422+r1*math.sin(a1))],
        ]
        prism('Fan stator',st_rows,dark,bevel=.002,segments=1,smooth=True)
    # 11 wide-chord overlapping twisted 3D scimitar turbofan blades + titanium leading-edge strips.
    for j in range(11):
        le_pts=turbofan_blade(x,.422,math.tau*j/11,dark)
        curve('Rotor edge',le_pts[1:],metal,.0032,resolution_u=6,bevel_resolution=2,radii=[.6,.9,1.0,.8])
    for j in range(7):
        curve('Gill',[(sign*.41,1.93+j*.069,.81-j*.029),(sign*.91,1.92+j*.069,.85-j*.019)],dark,.031,resolution_u=1,bevel_resolution=2)
    # Sculpted ogive turbine spinner cone with machined titanium base collar and tip balance ring.
    spinner_prof=[(2.328,.015),(2.330,.100)]
    for k in range(1,10):
        t=k/9.0
        spinner_prof.append((2.330+.225*t,max(.004,.100*math.pow(max(1.0-t*t,0.0),.65))))
    spinner_prof.extend([(2.557,.002),(2.328,.002)])
    revolve_y('Rotor spinner',x,.422,spinner_prof,dark,n=48,smooth=True)
    revolve_y('Rotor collar',x,.422,[(2.324,.095),(2.324,.102),(2.352,.101),(2.352,.094)],metal,n=48,smooth=True)
    revolve_y('Rotor tip',x,.422,[(2.518,.024),(2.520,.0325),(2.532,.0295),(2.532,.022)],metal,n=48,smooth=True)
    # Tapered dark-carbon diffuser strakes cleanly seated beneath the diffuser channel and flush with Venturi edge.
    for sx,z_front_b,z_front_t,z_rear_b,z_rear_t,y_start,y_end in [
        (.13,.088,.125,.148,.220,2.04,2.62),
        (.29,.088,.120,.125,.175,2.06,2.62),
        (.46,.086,.115,.096,.126,2.14,2.58),
        (.87,.086,.115,.092,.122,2.14,2.56),
    ]:
        px=sign*sx
        st_rows=[
            [(px-.009,y_start,z_front_b),(px+.009,y_start,z_front_b),(px+.009,y_start,z_front_t),(px-.009,y_start,z_front_t)],
            [(px-.008,.5*(y_start+y_end),.5*(z_front_b+z_rear_b)-.004),(px+.008,.5*(y_start+y_end),.5*(z_front_b+z_rear_b)-.004),(px+.008,.5*(y_start+y_end),.5*(z_front_t+z_rear_t)),(px-.008,.5*(y_start+y_end),.5*(z_front_t+z_rear_t))],
            [(px-.005,y_end,z_rear_b),(px+.005,y_end,z_rear_b),(px+.005,y_end,z_rear_t),(px-.005,y_end,z_rear_t)],
        ]
        prism('Keel strake',st_rows,dark,bevel=.003,segments=2)
    # Morphing Side-Pod Bypass Intakes (SidePodL at x>0 -> -X_car left; SidePodR at x<0 -> +X_car right).
    # Swept ~34-deg parallelogram/chevron aero louver flush with the flowing side flank (all below z=0.76).
    side_tag='L' if sign>0 else 'R'
    cav_rows=[
        [(sign*.92,.22,.31),(sign*.960,.22,.31),(sign*.985,.30,.44),(sign*.995,.38,.56),(sign*.92,.38,.56),(sign*.92,.30,.44)],
        [(sign*.94,.45,.305),(sign*.990,.45,.305),(sign*1.020,.53,.44),(sign*1.035,.61,.57),(sign*.94,.61,.57),(sign*.94,.53,.44)],
        [(sign*.96,.66,.305),(sign*1.015,.66,.305),(sign*1.050,.75,.44),(sign*1.068,.84,.58),(sign*.96,.84,.58),(sign*.96,.75,.44)],
    ]
    prism('Side cavity',cav_rows,dark,bevel=.004,segments=1)
    curve('Side core',[(sign*1.005,.65,.34),(sign*1.032,.74,.44),(sign*1.050,.82,.53)],accent,.008,resolution_u=4,bevel_resolution=2)
    pod_rows=[
        [(sign*.968,.16,.30),(sign*.994,.16,.30),(sign*1.022,.265,.44),(sign*1.034,.34,.57),(sign*1.008,.34,.57),(sign*.994,.265,.44)],
        [(sign*.998,.42,.295),(sign*1.028,.42,.295),(sign*1.060,.525,.44),(sign*1.078,.60,.58),(sign*1.045,.60,.58),(sign*1.028,.525,.44)],
        [(sign*1.026,.68,.295),(sign*1.058,.68,.295),(sign*1.096,.785,.44),(sign*1.116,.86,.59),(sign*1.080,.86,.59),(sign*1.062,.785,.44)],
    ]
    pod_ob=prism('SidePod'+side_tag,pod_rows,pearl,bevel=.005,segments=2)
    bpy.context.scene.cursor.location=(sign*1.005,.25,.44)
    bpy.ops.object.select_all(action='DESELECT'); pod_ob.select_set(True); bpy.context.view_layer.objects.active=pod_ob
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')

    # Split Active Rear Wing / Airbrake (AeroWingL at x>0 -> -X_car left; AeroWingR at x<0 -> +X_car right).
    # Lowered and contoured flush into the rear deck pocket aft of Louvre0..6 between Spine and Flying buttress.
    aw_parts=[]
    aw_rows=[]
    for u in (0.0,.35,.75,1.0):
        ax=sign*(.33+.36*u)
        y_le=2.22+.04*u; chord=.28-.05*u
        z_le=.762+.030*u; z_te=.702+.022*u
        ring=[]
        for k in range(16):
            ang=math.tau*k/16
            s=.5*(1.0-math.cos(ang))
            ss=1.0 if k<8 else -1.0
            ht=(.013-.003*u)*1.35*math.sqrt(max(s,0.0))*(1.0-.72*s)
            camb=-.005*math.sin(math.pi*s)
            ring.append((ax,y_le+s*chord,z_le+s*(z_te-z_le)+camb+(ht*.42 if ss>0 else -ht*.82)))
        aw_rows.append(ring)
    aw_parts.append(prism('AeroWingBlade'+side_tag,aw_rows,dark,bevel=.003,segments=2,smooth=True))
    # Ceramic upper trim cap + trailing-edge accent strip + concealed under-deck actuator struts.
    cap_rows=[]
    for u in (.08,.45,.86):
        ax=sign*(.33+.36*u)
        y_le=2.235+.04*u; chord=.20-.035*u
        z_le=.767+.030*u; z_te=.724+.022*u
        cap_rows.append([(ax,y_le,z_le-.002),(ax,y_le+chord,z_te-.002),(ax,y_le+chord,z_te+.003),(ax,y_le,z_le+.003)])
    aw_parts.append(prism('AeroWingCap'+side_tag,cap_rows,pearl,bevel=.002,segments=2))
    aw_parts.append(curve('AeroWingLED'+side_tag,[(sign*(.345+.32*u),2.498-.008*u,.702+.022*u) for u in (0.0,.5,1.0)],accent,.0045,resolution_u=6,bevel_resolution=2))
    for sx in (.43,.60):
        st_rows=[
            [(sign*sx-.009,2.28,.60),(sign*sx+.009,2.28,.60),(sign*sx+.009,2.34,.60),(sign*sx-.009,2.34,.60)],
            [(sign*sx-.008,2.30,.742),(sign*sx+.008,2.30,.742),(sign*sx+.008,2.36,.742),(sign*sx-.008,2.36,.742)],
        ]
        aw_parts.append(prism('AeroWingStrut'+side_tag,st_rows,dark,bevel=.002,segments=1))
    bpy.ops.object.select_all(action='DESELECT')
    for ob in aw_parts:
        if ob.type=='CURVE': ob.select_set(True)
    if any(ob.type=='CURVE' for ob in aw_parts):
        bpy.context.view_layer.objects.active=next(ob for ob in aw_parts if ob.type=='CURVE')
        bpy.ops.object.convert(target='MESH')
    bpy.ops.object.select_all(action='DESELECT')
    for ob in aw_parts: ob.select_set(True)
    bpy.context.view_layer.objects.active=aw_parts[0]
    bpy.ops.object.join()
    aw_ob=bpy.context.object; aw_ob.name='AeroWing'+side_tag
    bpy.context.scene.cursor.location=(sign*.51,2.22,.778)
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')

    # Spine ribs emerge cleanly from the rear canopy shoulder and terminate inside the Blade frame housing.
    curve('Spine',[(sign*.49,1.42,.915),(sign*.45,1.76,.905),(sign*.34,2.20,.795),(sign*.18,2.54,.670),(sign*.09,2.71,.595)],pearl,.024,resolution_u=12,bevel_resolution=4,radii=[.45,.95,.95,.85,.65])
    for y in [-1.49,1.48]:
        x=sign*1.048
        bpy.ops.mesh.primitive_cylinder_add(vertices=64,radius=.45,depth=.343,location=(x,y,.45),rotation=(0,math.pi/2,0))
        o=bpy.context.object;o.name='Tyre | full slick';o.data.materials.append(rubber)
        mod=o.modifiers.new('Rounded tyre','BEVEL');mod.width=.05;mod.segments=4
        curve('Wheel arch | flush lip',[(sign*1.204,y+.477*math.cos(j*math.pi/24),.45+.477*math.sin(j*math.pi/24)) for j in range(25)],dark,.027,resolution_u=2,bevel_resolution=3)
# Revolved shoulders and dished aero covers share the exact tyre axis.
for y in (-1.49,1.48):
    for side in (-1,1):
        def lathe(profile,material):
            n=80
            verts=[(side*x,y+r*math.cos(t*math.tau/n),.45+r*math.sin(t*math.tau/n)) for x,r in profile for t in range(n)]
            faces=[]
            for j in range(len(profile)-1):
                for i in range(n):
                    a=j*n+i; b=j*n+(i+1)%n
                    faces.append((a,b,b+n,a+n)[::side])
            mesh_obj('Wheel | aero',verts,faces,material)
        lathe([(1.214,.323),(1.231,.342),(1.234,.367),(1.23,.385),(1.218,.41),(1.201,.43)],rubber)
        lathe([(1.237,.28),(1.242,.306),(1.241,.318),(1.236,.326),(1.217,.336)],metal)
        lathe([(1.252,.02),(1.253,.10),(1.245,.155),(1.232,.264),(1.234,.293),(1.24,.302)],dark)
        for r,depth,thick,ma in [(.369,1.233,.004,rubber),(.396,1.226,.004,rubber),(.286,1.237,.006,accent),(.104,1.253,.009,metal),(.066,1.26,.006,accent)]:
            bpy.ops.mesh.primitive_torus_add(major_radius=r,minor_radius=thick,major_segments=80,minor_segments=8,location=(side*depth,y,.45),rotation=(0,math.pi/2,0))
            bpy.context.object.name='Wheel | precision ring';bpy.context.object.data.materials.append(ma)
        uv_sphere('Wheel | lock',(side*1.248,y,.45),(.022,.072,.072),metal)
        for j in range(6):
            a=j*math.tau/6
            curve('Wheel | flute',[(side*(1.264-r*.10),y+r*math.cos(a+r*1.6),.45+r*math.sin(a+r*1.6)) for r in (.124,.17,.23,.265)],metal,.007,resolution_u=6,bevel_resolution=2)

# Seat shell, driver and coaming under the tinted continuous canopy.
uv_sphere('Seat',(0,.29,.91),(.35,.19,.24),dark)
uv_sphere('Helmet',(0,-.21,1.037),(.151,.18,.155),metal)
uv_sphere('Visor',(0,-.29,1.06),(.155,.134,.083),dark)
bevel_cube('Dash',(0,-.78,.88),(.77,.2,.14),dark)
for d in (-1,1):
    curve('Roof seal',[(d*x,y,h) for x,y,h in [(.61,-1.39,.86),(.78,-.62,1.11),(.72,.46,1.09),(.59,1.54,.993)]],dark,.019)
    for y in (-.84,.83):
        curve('Door shut line',[(d*x,y+dy,h) for x,dy,h in [(.76,0,.781),(1.02,0,.82),(1.105,.05,.71),(1.086,.08,.51),(1.012,.18,.29)]],dark,.012)
    for j in range(8):
        a=math.tau*j/8
        uv_sphere('Fan stud',(d*.665+.314*math.cos(a),2.545,.422+.314*math.sin(a)),(.008,.005,.008),metal)
for o in bpy.context.scene.objects:
    if o.type=='MESH' and o.name.startswith(('Torus','Tyre','Wheel | precision','Wheel | bead','Wheel | front','Wheel | rear')):
        for f in o.data.polygons: f.use_smooth=True

# Batch by material, preserving independent aero and steering pivots.
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.convert(target='MESH')
groups={}
for o in list(bpy.context.scene.objects):
    if o.name.startswith(('Scale','Louvre','SidePod','AeroWing')):
        continue
    centre=sum((o.matrix_world@Vector(v) for v in o.bound_box),Vector())/8
    key='Shell'
    if o.name.startswith('Rotor'):
        key='Turbine'+('L' if centre.x<0 else 'R')
    if o.name.startswith(('Blade','Flying buttress','Keel','Venturi edge','Ion trace','Spine')):
        key='Extension'
    if o.name.startswith(('Wheel |','Tyre','Airless')):
        key='Axle'+('L' if centre.x<0 else 'R')+('F' if centre.y<0 else 'B')
    groups.setdefault(key,[]).append(o)
for key,obs in groups.items():
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs:o.select_set(True)
    bpy.context.view_layer.objects.active=obs[0]
    bpy.ops.object.join()
    o=bpy.context.object;o.name=key
    o.data.validate()
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    if key.startswith('Turbine'):
        bpy.context.scene.cursor.location=(.665 if key.endswith('R') else -.665,2.42,.422)
        bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    else:
        bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY',center='BOUNDS')

bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=os.path.abspath(os.path.join(os.path.dirname(__file__),'..','car.glb')),export_format='GLB',use_selection=True,export_apply=True,export_yup=True,export_materials='EXPORT',export_image_format='AUTO')
print('Exported 2062 Ion Wraith hypercar')

# Two homologations sharing axles, active suspension, morphing side-pods, heat louvres, and sliding tail.
aero_wings=[bpy.data.objects[n] for n in ('AeroWingL','AeroWingR') if n in bpy.data.objects]
for aw in aero_wings: bpy.context.collection.objects.unlink(aw)
louvre_rest=[ob.location.z for ob in louvres]
for variant in ('Sprint','Endurance'):
    fast=variant=='Sprint'
    shell=groups['Shell']
    body=bpy.data.objects['Shell']
    original=body.data
    body.data=original.copy()
    for v in body.data.vertices:
        x,y,z=v.co+body.location
        if z>.76:
            v.co.z+=(z-.76)*(-.31 if fast else .32)
            v.co.x+=x*(-.16 if fast else .07)*max(0,1-abs(x/1.17)**4)*min(1,(z-.76)*5)
        if y<-1.96:
            v.co.y+=(y+1.96)*(.47 if fast else -.28)
    for ob,z0 in zip(louvres,louvre_rest):
        if z0>.76: ob.location.z=z0+(z0-.76)*(-.31 if fast else .32)
    extras=[]
    for d in (-1,1):
        side_tag='L' if d>0 else 'R'
        if fast:
            # Sculpted swept aero dorsal fins integrated cleanly into the lowered deck, inboard of Scale louvers.
            fx=d*.645
            fin_stations=[
                [(fx-.018,1.02,.74),(fx+.018,1.02,.74),(fx+.014,1.10,.80),(fx-.014,1.10,.80)],
                [(fx-.017,1.36,.76),(fx+.017,1.36,.76),(fx+.011,1.48,.96),(fx-.011,1.48,.96)],
                [(fx-.016,1.66,.75),(fx+.016,1.66,.75),(fx+.009,1.84,1.13),(fx-.009,1.84,1.13)],
                [(fx-.015,1.86,.73),(fx+.015,1.86,.73),(fx+.007,2.14,1.22),(fx-.007,2.14,1.22)],
                [(fx-.012,2.00,.71),(fx+.012,2.00,.71),(fx+.006,2.34,1.23),(fx-.006,2.34,1.23)],
                [(fx-.009,2.12,.70),(fx+.009,2.12,.70),(fx+.005,2.45,1.20),(fx-.005,2.45,1.20)],
                [(fx-.007,2.20,.70),(fx+.007,2.20,.70),(fx+.004,2.44,1.10),(fx-.004,2.44,1.10)],
                [(fx-.006,2.24,.71),(fx+.006,2.24,.71),(fx+.003,2.30,.85),(fx-.003,2.30,.85)],
            ]
            d_ob=prism('Dorsal'+side_tag,fin_stations,pearl,bevel=.004,segments=2)
            bpy.context.scene.cursor.location=(fx,1.75,.76)
            bpy.ops.object.select_all(action='DESELECT'); d_ob.select_set(True); bpy.context.view_layer.objects.active=d_ob
            bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
            extras.append(d_ob)
        else:
            # Sleek swan-neck pylons rising from the rear deck and arcing over the wing leading edge.
            px=d*.49
            pylon_sections=[]
            for y_le,y_te,z_c,t in [
                (1.48,1.80,.92,.014),
                (1.66,1.92,1.10,.013),
                (1.80,2.00,1.28,.012),
                (1.90,2.08,1.365,.011),
                (2.00,2.18,1.355,.011),
                (2.08,2.26,1.255,.011),
            ]:
                ym=.5*(y_le+y_te)
                pylon_sections.append([
                    (px,y_le,z_c),(px+t,ym,z_c),(px,y_te,z_c),(px-t,ym,z_c)
                ])
            extras.append(prism('Wing mount',pylon_sections,dark,bevel=.004,segments=2))
            # Slender chamfered endplates with raked leading edge and aero cutout.
            ex=d*1.135; t=.011
            ep_y=[1.94,1.98,2.05,2.25,2.45,2.44,2.36,2.24,2.04]
            ep_z=[1.19,1.30,1.375,1.365,1.345,1.26,1.16,1.13,1.13]
            ep_left=[(ex-t,y,z) for y,z in zip(ep_y,ep_z)]
            ep_right=[(ex+t,y,z) for y,z in zip(ep_y,ep_z)]
            extras.append(prism('Endplate',[ep_left,ep_right],pearl,bevel=.004,segments=2))
    if not fast:
        # Sculpted tapered cambered airfoil wing with a flush-recessed trailing-edge light strip.
        wing_rows=[]
        for x_s in [-1.13,-.96,-.56,0,.56,.96,1.13]:
            u=abs(x_s)/1.13
            chord=.42-.06*u*u
            y_le=1.96+.06*u*u
            z_le=1.255+.020*u*u
            aoa=.048-.005*u
            thick=.046-.008*u
            ring=[]
            n_air=20
            for k in range(n_air):
                ang=math.tau*k/n_air
                s=.5*(1.0-math.cos(ang))
                side_sign=1.0 if k<n_air//2 else -1.0
                # Inverted cambered airfoil: gentle upper camber, deeper lower suction belly, crisp trailing edge.
                half_t=thick*1.45*math.sqrt(max(s,0.0))*(1.0-.72*s)
                camber=-.018*math.sin(math.pi*s)
                z_local=camber+(half_t*.42 if side_sign>0 else -half_t*.92)
                if s>.92: z_local*=(1.0-(s-.92)/.08)*.4+.6
                ring.append((x_s,y_le+s*chord,z_le+s*aoa+z_local))
            wing_rows.append(ring)
        w_parts=[]
        w_parts.append(prism('Wing',wing_rows,pearl,bevel=.002,segments=2,smooth=True))
        # Flush-recessed trailing-edge dark housing and slender vermilion strip.
        te_pts=[(x_s,1.96+.06*(abs(x_s)/1.13)**2+(.42-.06*(abs(x_s)/1.13)**2)-.008,1.255+.020*(abs(x_s)/1.13)**2+(.048-.005*(abs(x_s)/1.13))) for x_s in [-1.11,-.82,-.42,0,.42,.82,1.11]]
        w_parts.append(curve('Wing bezel',[(x,y,z) for x,y,z in te_pts],dark,.018,resolution_u=12,bevel_resolution=4))
        w_parts.append(curve('Wing lamp',[(x,y+.008,z) for x,y,z in te_pts],red,.015,resolution_u=12,bevel_resolution=4,radii=[.92,1,1,1,1,1,.92]))
        bpy.ops.object.select_all(action='DESELECT')
        for ob in w_parts:
            if ob.type=='CURVE': ob.select_set(True)
        bpy.context.view_layer.objects.active=next(ob for ob in w_parts if ob.type=='CURVE')
        bpy.ops.object.convert(target='MESH')
        bpy.ops.object.select_all(action='DESELECT')
        for ob in w_parts: ob.select_set(True)
        bpy.context.view_layer.objects.active=w_parts[0]
        bpy.ops.object.join()
        aw_end=bpy.context.object; aw_end.name='AeroWing'
        bpy.context.scene.cursor.location=(0.0,2.15,1.275)
        bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
        extras.append(aw_end)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(os.path.join(os.path.dirname(__file__),'..',variant+'.glb')),export_format='GLB',use_selection=True,export_apply=True,export_yup=True,export_materials='EXPORT',export_image_format='AUTO')
    for ob in extras: bpy.data.objects.remove(ob,do_unlink=True)
    for ob,z0 in zip(louvres,louvre_rest): ob.location.z=z0
    body.data=original
