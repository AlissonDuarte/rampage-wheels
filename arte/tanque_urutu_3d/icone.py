import bpy, math, numpy as np
from mathutils import Vector
A="C:/Users/alisson/OpenBot/Agents/agent-b58fe2a6-3bb5-43a5-b071-697c3d44b785/tank3d/"
bpy.ops.wm.open_mainfile(filepath=A+"vc.blend")
for o in list(bpy.data.objects):
    if o.name in ("arma_d.001","arma_e.001","torre.001") or (o.name=="chassi" and o.type=="MESH" and False): bpy.data.objects.remove(o)
for o in list(bpy.data.objects):
    if o.name=="chassi": bpy.data.objects.remove(o)
for o in bpy.data.objects:
    if o.type!="MESH": continue
    if o.name.startswith(("roda_","elo")):
        for n in list(o.data.color_attributes.keys()): o.data.color_attributes.remove(o.data.color_attributes[n])
        a=o.data.color_attributes.new("Col","FLOAT_COLOR","POINT"); a.data.foreach_set("color",np.tile([0.03,0.04,0.07,1],len(o.data.vertices)).astype(np.float32)); o.data.color_attributes.active_color=a
sc=bpy.context.scene
sc.render.engine="BLENDER_WORKBENCH"; sc.render.film_transparent=True
sc.render.resolution_x=542; sc.render.resolution_y=428
sh=sc.display.shading; sh.light="STUDIO"; sh.color_type="VERTEX"; sh.show_shadows=True; sh.show_cavity=False
sc.display.shading.studio_light="rim.sl" if False else sc.display.shading.studio_light
cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera=cam
cam.data.type="ORTHO"; cam.data.ortho_scale=9.2
d=Vector((0.75,1.0,0.52)).normalized(); cam.location=Vector((0,0.2,1.6))+d*20
cam.rotation_euler=(-d).to_track_quat("-Z","Y").to_euler()
sc.render.filepath=A+"icone.png"; bpy.ops.render.render(write_still=True)
