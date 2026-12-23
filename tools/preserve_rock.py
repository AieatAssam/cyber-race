"""Scanned fallen block for the Preserve -> nature/preserve_rock.glb (metres, Y-up).

Run from the project root:  blender -b --factory-startup --python tools/preserve_rock.py
The source is the CC0 Poly Haven scan boulder_01 in nature/polyhaven (nature/CREDITS.md), decimated with its UVs kept.
Block_A_Red shares its textures; preserve.gd gives that material the canyon's sandstone. The cliffs themselves are built by preserve.gd (_face). rock.gdshader draws both.
"""
import bpy, bmesh, os, numpy as np
from mathutils import Matrix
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

def scan(name, aid, scale, tris, mat, sink=0.0):
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=os.path.abspath(f'nature/polyhaven/{aid}/{aid}_2k.gltf'))
    o = next(o for o in set(bpy.data.objects) - before if o.type == 'MESH'); me = o.data; me.transform(o.matrix_world); o.parent = None; o.matrix_world = Matrix()
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4); bm.to_mesh(me); bm.free()
    d = o.modifiers.new('d', 'DECIMATE'); d.ratio = tris / sum(len(p.vertices) - 2 for p in me.polygons); d.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = o
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]): bpy.ops.object.modifier_apply(modifier='d')
    me = o.data; P = [v.co for v in me.vertices]; lo = [min(p[k] for p in P) for k in range(3)]; hi = [max(p[k] for p in P) for k in range(3)]
    me.transform(Matrix.Scale(scale, 4) @ Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2] - sink * (hi[2] - lo[2]))))
    for a in list(me.color_attributes): me.color_attributes.remove(a)
    if 'custom_normal' in me.attributes: me.attributes.remove(me.attributes['custom_normal'])
    me.materials.clear(); me.materials.append(mat); me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.set_sharp_from_angle(angle=.9); me.update()
    o.name = me.name = name; print('TRIS', name, sum(len(p.vertices) - 2 for p in me.polygons), [round(x, 1) for x in o.dimensions]); return o

block = [texture('boulder_01', 'diff', (.40, .39, .38)), texture('boulder_01', 'nor_gl')]
keep = [scan('Block_A', 'boulder_01', 1.5, 1100, material('rock_block', *block), .12)]
c = keep[0].copy(); c.data = c.data.copy(); c.name = c.data.name = 'Block_A_Red'; bpy.context.collection.objects.link(c); c.data.materials[0] = material('rock_block_red', *block); keep.append(c)
for o in list(bpy.data.objects):
    if o not in keep: bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_yup=True, export_image_format='AUTO', export_cameras=False, export_lights=False, export_animations=False)
print('GLB', os.path.getsize(OUT) // 1024, 'KiB')
