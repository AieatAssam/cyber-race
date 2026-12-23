"""Cut the plants the moon domes use out of nature/flora.glb -> moon/moon_flora.glb, so the stage does not load all 81 MB.

Run from the project root:  blender -b --factory-startup --python tools/moon_flora.py
The _mid trees come from the flora.glb of commit e0d151f; later ones have no _mid meshes, so check that file out first.
Sources and licences are listed in nature/CREDITS.md (Poly Haven, CC0).
"""
import bpy, os
KEEP = ('Bush_A', 'Bush_B', 'Fern_A', 'FlowerPatch_A', 'GrassPatch_A', 'Birch_A_mid', 'Oak_A_mid', 'Willow_A_mid')
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath='nature/flora.glb')
for o in list(bpy.data.objects):
    if o.name not in KEEP: bpy.data.objects.remove(o)
bpy.data.orphans_purge(do_recursive=True)
for im in bpy.data.images:
    k = 1024 if im.name.startswith('leaf_') and 'albedo' in im.name else 512
    if im.size[0] > k: im.scale(k, max(1, im.size[1] * k // im.size[0])); im.pack()
bpy.ops.export_scene.gltf(filepath=os.path.abspath('moon/moon_flora.glb'), export_format='GLB', export_yup=True,
                          export_vertex_color='ACTIVE', export_animations=False)
print('GLB', sorted(o.name for o in bpy.data.objects), os.path.getsize('moon/moon_flora.glb') // 1024, 'KiB')
