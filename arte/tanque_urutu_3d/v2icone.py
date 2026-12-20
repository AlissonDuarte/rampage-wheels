import bpy, math
from mathutils import Vector
A="C:/Users/alisson/OpenBot/Agents/agent-b58fe2a6-3bb5-43a5-b071-697c3d44b785/tank3d/"
bpy.ops.wm.open_mainfile(filepath=A+"v2/partes.blend")
sc=bpy.context.scene
sc.render.engine="BLENDER_WORKBENCH"; sc.render.film_transparent=True
sc.render.resolution_x=542; sc.render.resolution_y=428
sh=sc.display.shading; sh.light="STUDIO"; sh.color_type="TEXTURE"; sh.show_shadows=False
cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera=cam
cam.data.type="ORTHO"; cam.data.ortho_scale=9.3
d=Vector((0.75,-1.0,0.52)).normalized(); cam.location=Vector((0,0,2.0))+d*20   # frente do jogo = +Y: camera a frente-direita
d=Vector((0.75,1.0,0.52)).normalized(); cam.location=Vector((0,0.2,2.0))+d*20
cam.rotation_euler=(-d).to_track_quat("-Z","Y").to_euler()
sc.render.filepath=A+"icone_v2.png"; bpy.ops.render.render(write_still=True)
