"""Scanned crags and blocks for the Preserve -> nature/preserve_rock.glb (metres, Y-up, faces +Z).

Run from the project root:  blender -b --factory-startup --python tools/preserve_rock.py
Sources are the CC0 Poly Haven scans in nature/polyhaven (nature/CREDITS.md): mountainside, rock_face_01, boulder_01.
Each is decimated with its UVs kept. The crags' lean is taken out, so y=0 is the plane of the face, and their edges curve
back behind it: laid on a slope the middle breaks through and the rim stays buried.
The _Red copies share the textures; preserve.gd gives their material the canyon's sandstone. rock.gdshader draws them all.
"""
import bpy, bmesh, os, numpy as np
from mathutils import Matrix, Vector
OUT = os.path.abspath('nature/preserve_rock.glb'); TMP = os.path.join(bpy.app.tempdir, 'rock'); os.makedirs(TMP, exist_ok=True)
for o in list(bpy.data.objects): bpy.data.objects.remove(o)

def texture(aid, kind, to=None, sat=.4):
    im = bpy.data.images.load(os.path.abspath(f'nature/polyhaven/{aid}/textures/{aid}_{kind}_2k.jpg'))
    if to is None: im.colorspace_settings.name = 'Non-Color'; return im
    a = np.empty(im.size[0] * im.size[1] * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(-1, 4); c = a[:, :3]
    g = c @ np.array([.3, .59, .11], np.float32); c = g[:, None] + (c - g[:, None]) * sat      # moss and stain colours go quiet
    a[:, :3] = np.clip(c * (np.array(to, np.float32) / c.mean(0)), 0, 1)
    out = bpy.data.images.new(f'{aid}_a', *im.size); out.pixels.foreach_set(a.ravel()); out.filepath_raw = os.path.join(TMP, f'{aid}.jpg'); out.file_format = 'JPEG'; out.save()
    return bpy.data.images.load(out.filepath_raw)
def material(name, alb, nrm):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = alb; nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = nrm; n = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(t.outputs['Color'], n.inputs['Color']); nt.links.new(n.outputs['Normal'], b.inputs['Normal'])
    b.inputs['Roughness'].default_value = .88; return m

def scan(name, aid, scale, tris, mat, rim=0.0, sink=0.0):
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=os.path.abspath(f'nature/polyhaven/{aid}/{aid}_2k.gltf'))
    o = next(o for o in set(bpy.data.objects) - before if o.type == 'MESH'); me = o.data; me.transform(o.matrix_world); o.parent = None; o.matrix_world = Matrix()
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4); bm.to_mesh(me); bm.free()
    d = o.modifiers.new('d', 'DECIMATE'); d.ratio = tris / sum(len(p.vertices) - 2 for p in me.polygons); d.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = o
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]): bpy.ops.object.modifier_apply(modifier='d')
    me = o.data; P = [v.co for v in me.vertices]; lo = [min(p[k] for p in P) for k in range(3)]; hi = [max(p[k] for p in P) for k in range(3)]
    me.transform(Matrix.Scale(scale, 4) @ Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2] - sink * (hi[2] - lo[2]))))
    if rim:
        co = np.array([v.co for v in me.vertices]); fit = np.c_[co[:, 0], co[:, 2], np.ones(len(co))]; co[:, 1] -= fit @ np.linalg.lstsq(fit, co[:, 1], rcond=None)[0]
        bm = bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table(); edge = np.array([v.index for v in bm.verts if v.is_boundary]); bm.free()
        gap = np.array([np.sqrt(((co[edge][:, [0, 2]] - p) ** 2).sum(1).min()) for p in co[:, [0, 2]]]); t = np.clip(gap / (.36 * np.ptp(co[:, 0])), 0, 1)
        co[:, 1] = co[:, 1] * (.45 + .55 * t) + rim * (1 - t * (2 - t)); me.vertices.foreach_set('co', co.ravel()); me.update()
        mid = Vector((0, 0, (hi[2] - lo[2]) * scale * .5)); bm = bmesh.new(); bm.from_mesh(me)
        for back, pull in ((rim * .5, .985), (rim * 1.2, .9)):
            e = [e for e in bm.edges if e.is_boundary]; new = bmesh.ops.extrude_edge_only(bm, edges=e)['geom']
            for v in (g for g in new if isinstance(g, bmesh.types.BMVert)):
                q = v.co - mid; v.co = mid + Vector((q.x * pull, q.y + back, q.z * pull if q.z > 0 else q.z))
        bm.to_mesh(me); bm.free()
    for a in list(me.color_attributes): me.color_attributes.remove(a)
    if 'custom_normal' in me.attributes: me.attributes.remove(me.attributes['custom_normal'])
    me.materials.clear(); me.materials.append(mat); me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.set_sharp_from_angle(angle=.9); me.update()
    o.name = me.name = name; print('TRIS', name, sum(len(p.vertices) - 2 for p in me.polygons), [round(x, 1) for x in o.dimensions]); return o

crag = [texture('mountainside', 'diff', (.40, .39, .375)), texture('mountainside', 'nor_gl')]
face = [texture('rock_face_01', 'diff', (.40, .39, .375)), texture('rock_face_01', 'nor_gl')]
block = [texture('boulder_01', 'diff', (.40, .39, .38)), texture('boulder_01', 'nor_gl')]
keep = [scan('Crag_A', 'mountainside', 3.0, 9000, material('rock_crag_a', *crag), 7.),
        scan('Crag_B', 'rock_face_01', 5.6, 5200, material('rock_crag_b', *face), 5.),
        scan('Block_A', 'boulder_01', 1.5, 1100, material('rock_block', *block), 0, .12)]
for o, m in ((keep[0], material('rock_crag_a_red', *crag)), (keep[1], material('rock_crag_b_red', *face))):
    c = o.copy(); c.data = o.data.copy(); c.name = c.data.name = o.name + '_Red'; bpy.context.collection.objects.link(c); c.data.materials[0] = m; keep.append(c)
for o in list(bpy.data.objects):
    if o not in keep: bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_yup=True, export_image_format='AUTO', export_cameras=False, export_lights=False, export_animations=False)
print('GLB', os.path.getsize(OUT) // 1024, 'KiB')
