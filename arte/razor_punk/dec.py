"""blender -b -P dec.py -- original.glb low.blend"""
import bpy, sys
src,dst=sys.argv[sys.argv.index('--')+1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src,merge_vertices=True)
o,=[o for o in bpy.data.objects if o.type=='MESH']
o.matrix_world=o.matrix_world.copy()
o.parent=None
bpy.context.view_layer.objects.active=o
bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
print('ORIGINAL',len(o.data.polygons),len(o.data.vertices),list(o.dimensions),flush=True)
mod=o.modifiers.new('UV','DECIMATE')
mod.ratio=86000/len(o.data.polygons)
mod.use_collapse_triangulate=True
bpy.ops.object.modifier_apply(modifier=mod.name)
print('LOW',len(o.data.polygons),len(o.data.vertices),flush=True)
bpy.ops.wm.save_as_mainfile(filepath=dst)
