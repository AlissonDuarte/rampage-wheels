import bpy, time, math, sys
from mathutils import Vector
T0=time.time()
A="C:/Users/alisson/OpenBot/Agents/agent-b58fe2a6-3bb5-43a5-b071-697c3d44b785/tank3d/v2/"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath="C:/Users/alisson/Desktop/tank_3d_skin_v2.glb")
print("IMPORT",time.time()-T0,flush=True)
o=[x for x in bpy.data.objects if x.type=="MESH"][0]
me=o.data; print("DIM",tuple(o.dimensions),"loc",tuple(o.location),"rot",tuple(o.rotation_euler),"tris",len(me.polygons),"uv",[u.name for u in me.uv_layers],flush=True)
sc=bpy.context.scene
sc.render.engine="BLENDER_WORKBENCH"; sc.render.film_transparent=False
sh=sc.display.shading; sh.light="FLAT"; sh.color_type="TEXTURE"
sc.render.resolution_x=900; sc.render.resolution_y=700
cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera=cam
cam.data.type="ORTHO"; cam.data.ortho_scale=3.0
def render(nome,d):
    d=Vector(d).normalized(); c=o.location+Vector((0,0,0.15))
    cam.location=c+d*10; cam.rotation_euler=(-d).to_track_quat("-Z","Y").to_euler()
    sc.render.filepath=A+nome; bpy.ops.render.render(write_still=True)
render("hi_dir.png",(0.6,-1,0.45)); render("hi_esq.png",(-0.6,1,0.45))
for ratio_tris in (70000,):
    c=o.copy(); c.data=o.data.copy(); sc.collection.objects.link(c)
    o.hide_render=True; o.hide_viewport=True
    bpy.context.view_layer.objects.active=c; bpy.ops.object.select_all(action="DESELECT"); c.select_set(True)
    m=c.modifiers.new("d","DECIMATE"); m.decimate_type="COLLAPSE"; m.ratio=ratio_tris/len(c.data.polygons); m.use_collapse_triangulate=True
    bpy.ops.object.modifier_apply(modifier="d")
    print("DEC",len(c.data.polygons),len(c.data.vertices),time.time()-T0,flush=True)
    o2=o; o=c
    render("lo_dir.png",(0.6,-1,0.45)); render("lo_esq.png",(-0.6,1,0.45))
    bpy.ops.wm.save_as_mainfile(filepath=A+"lo.blend")
