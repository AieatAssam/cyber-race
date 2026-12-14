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

def curve(name, points, material, radius=.018, cyclic=False):
    cu=bpy.data.curves.new(name,'CURVE'); cu.dimensions='3D'; cu.resolution_u=16; cu.bevel_depth=radius; cu.bevel_resolution=1
    sp=cu.splines.new('NURBS'); sp.points.add(len(points)-1)
    for p,co in zip(sp.points,points):p.co=(*co,1)
    sp.order_u=min(len(points),3); sp.use_endpoint_u=True; sp.use_cyclic_u=cyclic; ob=bpy.data.objects.new(name,cu); bpy.context.collection.objects.link(ob); cu.materials.append(material); return ob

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
for i in range(7):
    y=1.51+i*.138
    w=.49-.034*i
    h=1.076-.044*i
    curve("Canopy louvre",[(-w,y,h-.022),(0,y+.074,h),(w,y,h-.022)],dark,.023)
for side in (-1,1):
    curve("Venturi edge",[(side*1.1,2.28,.34),(side*1.0,2.56,.115),(side*.42,2.67,.09),(side*.21,2.7,.19)],metal,.037)
    curve("Ion trace",[(side*.88,2.62,.094),(side*.42,2.7,.086),(side*.21,2.73,.173)],accent,.012)
# Twin suction ducts leave open channels beneath the floating tail blades.
for sign in [-1,1]:
    for j in range(3):
        bevel_cube('Scale',(sign*.89,1.56+j*.17,1.01-j*.039),(.45,.145,.029),pearl,.013)
    fin=[]
    for y,x,w,h in [(1.27,.96,.21,.97),(1.87,1.02,.22,.94),(2.27,.99,.24,.88),(2.52,.88,.23,.84),(2.69,.72,.12,.76)]:
        fin.append((y,[(sign*(x+dx),h+z) for dx,z in [(-w,-.13),(w,-.16),(w,.055),(-w,.0)]][::sign]))
    loft('Flying buttress',fin,pearl)
    curve('Skirt',[(sign*1.1,-2,.23),(sign*1.14,-.9,.17),(sign*1.16,.97,.16),(sign*1.19,1.9,.24),(sign*1.17,2.37,.39)],accent,.022)
    curve('Blade',[(sign*1.2,1.7,.87),(sign*1.23,2.2,.83),(sign*1.12,2.56,.78),(sign*.77,2.72,.735),(sign*.28,2.74,.62),(0,2.75,.62)],red,.029)
    curve('DRL',[(sign*.23,-2.54,.38),(sign*.94,-2.42,.51),(sign*1.16,-1.94,.75)],accent,.02)
    x=sign*.665
    for rad,thick,ma in [(.315,.052,dark),(.27,.007,accent),(.34,.014,metal),(.096,.023,metal)]:
        bpy.ops.mesh.primitive_torus_add(major_radius=rad,minor_radius=thick,major_segments=48,minor_segments=6,location=(x,2.48,.422),rotation=(math.pi/2,0,0))
        bpy.context.object.data.materials.append(ma)
    for j in range(17):
        a=math.tau*j/17
        mesh_obj('Rotor',[(x+r*math.sin(a+b),2.46+d,.422+r*math.cos(a+b)) for r,b,d in [(.066,0,0),(.28,.39,.03),(.28,.62,0),(.066,.31,-.02)]],[(3,2,1,0)],metal,False)
    # Sliding carbon sleeve and a machined tail light housing.
    curve('Blade frame',[(sign*1.20,1.69,.84),(sign*1.22,2.2,.80),(sign*1.11,2.54,.75),(sign*.77,2.70,.705),(sign*.28,2.72,.59),(0,2.73,.59)],dark,.055)
    for j in range(7):
        curve('Gill',[(sign*.41,1.93+j*.069,.81-j*.029),(sign*.91,1.92+j*.069,.85-j*.019)],dark,.031)
    uv_sphere('Motor',(x,2.49,.422),(.089,.071,.089),dark)
    for j in range(3):
        bevel_cube('Keel',(sign*(.13+.081*j),2.39,.212),(.032,.69,.21),dark,.009)
    curve('Spine',[(sign*.55,1.36,1.042),(sign*.43,1.86,.92),(sign*.32,2.24,.819),(sign*.12,2.61,.686)],pearl,.028)
    for y in [-1.49,1.48]:
        x=sign*1.048
        bpy.ops.mesh.primitive_cylinder_add(vertices=64,radius=.45,depth=.343,location=(x,y,.45),rotation=(0,math.pi/2,0))
        o=bpy.context.object;o.name='Tyre | full slick';o.data.materials.append(rubber)
        mod=o.modifiers.new('Rounded tyre','BEVEL');mod.width=.05;mod.segments=4
        curve('Wheel arch | flush lip',[(sign*1.204,y+.477*math.cos(j*math.pi/24),.45+.477*math.sin(j*math.pi/24)) for j in range(25)],dark,.027)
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
            curve('Wheel | flute',[(side*(1.264-r*.10),y+r*math.cos(a+r*1.6),.45+r*math.sin(a+r*1.6)) for r in (.124,.17,.23,.265)],metal,.007)

# Seat shell, driver and coaming under the tinted continuous canopy.
uv_sphere('Seat',(0,.29,.91),(.35,.19,.24),dark)
uv_sphere('Helmet',(0,-.21,1.037),(.151,.18,.155),metal)
uv_sphere('Visor',(0,-.29,1.06),(.155,.134,.083),dark)
bevel_cube('Dash',(0,-.78,.88),(.77,.2,.14),dark)
for d in (-1,1):
    curve('Roof seal',[(d*x,y,h) for x,y,h in [(.61,-1.39,.86),(.78,-.62,1.11),(.72,.46,1.09),(.59,1.54,.993)]],dark,.019)
    for y in (-.84,.83):
        curve('Door shut line',[(d*x,y+dy,h) for x,dy,h in [(.76,0,.781),(1.02,0,.82),(1.105,.05,.71),(1.086,.08,.51),(1.012,.18,.29)]],dark,.012)
    bevel_cube('Blade recess',(d*.32,2.702,.542),(.65,.095,.105),dark,.032)
    bevel_cube('Blade ribbon',(d*.32,2.754,.545),(.64,.018,.021),red,.008)
    for j in range(3):
        x=d*(.373+.259*j)
        loft('Keel vane',[(y,[(x-.022,.086),(x+.022,.086),(x+.018,h),(x-.018,h)]) for y,h in [(2,.18),(2.44,.21),(2.79,.147)]],metal)
    for j in range(8):
        a=math.tau*j/8
        uv_sphere('Fan stud',(d*.665+.318*math.cos(a),2.532,.422+.318*math.sin(a)),(.014,.011,.014),metal)
for o in bpy.context.scene.objects:
    if o.type=='MESH' and o.name.startswith(('Torus','Tyre','Wheel | precision','Wheel | bead','Wheel | front','Wheel | rear')):
        for f in o.data.polygons: f.use_smooth=True

# Batch by material, preserving independent aero and steering pivots.
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.convert(target='MESH')
groups={}
for o in list(bpy.context.scene.objects):
    if o.name.startswith('Scale'): continue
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
        bpy.context.scene.cursor.location=(.665 if key.endswith('R') else -.665,2.46,.422)
        bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    else:
        bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY',center='BOUNDS')

bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=os.path.abspath(os.path.join(os.path.dirname(__file__),'..','car.glb')),export_format='GLB',use_selection=True,export_apply=True,export_yup=True,export_materials='EXPORT',export_image_format='AUTO')
print('Exported 2062 Ion Wraith hypercar')

# Two homologations sharing axles, active suspension and sliding tail.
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
    extras=[]
    for d in (-1,1):
        if fast:
            extras.append(loft('Dorsal',[(y,[(d*.84,.77),(d*.93,.77),(d*.91,h),(d*.88,h)]) for y,h in [(.62,.93),(1.85,1.29),(2.53,1.21)]],pearl))

        else:
            extras.append(loft('Wing mount',[(y,[(d*.68,.74),(d*.85,.74),(d*.77,1.32),(d*.64,1.32)]) for y in (1.67,1.91,2.21,2.3)],pearl))
            extras.append(bevel_cube('Endplate',(d*1.17,2.13,1.27),(.07,.62,.29),pearl,.03))
    if not fast:
        extras.append(bevel_cube('Wing',(0,2.13,1.26),(2.37,.48,.088),pearl,.04))
        extras.append(bevel_cube('Wing lamp',(0,2.37,1.26),(2.32,.03,.036),red,.012))
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(variant+'.glb'),export_format='GLB',export_apply=True)
    for ob in extras: bpy.data.objects.remove(ob,do_unlink=True)
    body.data=original
