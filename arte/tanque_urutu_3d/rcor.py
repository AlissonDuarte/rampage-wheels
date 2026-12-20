import bpy, numpy as np, math, sys
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
V=np.load("verts.npy"); T=np.load("tris.npy"); C=np.load(sys.argv[sys.argv.index("--")+1])
me=bpy.data.meshes.new("m"); me.vertices.add(len(V)); me.vertices.foreach_set("co",V.ravel())
me.loops.add(len(T)*3); me.loops.foreach_set("vertex_index",T.ravel())
me.polygons.add(len(T)); me.polygons.foreach_set("loop_start",np.arange(0,len(T)*3,3,dtype=np.int32)); me.polygons.foreach_set("loop_total",np.full(len(T),3,np.int32))
me.update(); me.validate()
a=me.color_attributes.new("c","FLOAT_COLOR","POINT")
rgba=np.concatenate([C,np.ones((len(C),1),np.float32)],1); a.data.foreach_set("color",rgba.ravel())
o=bpy.data.objects.new("o",me); bpy.context.scene.collection.objects.link(o)
sc=bpy.context.scene; sc.render.engine="BLENDER_WORKBENCH"
sc.display.shading.light="FLAT"; sc.display.shading.color_type="VERTEX"
sc.render.resolution_x=1200; sc.render.resolution_y=700
cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera=cam
P=np.load("cam.npy"); az,el,d,fov=[float(x) for x in P[:4]]; tgt=Vector([float(x) for x in P[4:7]])
def foto(nome,az_):
    eye=tgt+d*Vector((math.cos(el)*math.cos(az_),math.cos(el)*math.sin(az_),math.sin(el)))
    cam.location=eye; cam.rotation_euler=(tgt-eye).to_track_quat("-Z","Y").to_euler(); cam.data.angle=fov
    sc.render.filepath="C:/Users/alisson/OpenBot/Agents/agent-b58fe2a6-3bb5-43a5-b071-697c3d44b785/tank3d/"+nome
    bpy.ops.render.render(write_still=True)
foto("c_foto.png",az); foto("c_esq.png",az+math.pi); foto("c_tras.png",az-math.pi/2)
