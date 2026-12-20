import bpy, bmesh, numpy as np, math, sys
from mathutils import Vector, Matrix
A="C:/Users/alisson/OpenBot/Agents/agent-b58fe2a6-3bb5-43a5-b071-697c3d44b785/tank3d/"
bpy.ops.wm.open_mainfile(filepath=A+"v2/lo.blend")
objs=[x for x in bpy.data.objects if x.type=="MESH"]
lo=[x for x in objs if not x.hide_render][0]
for x in objs:
    if x is not lo: bpy.data.objects.remove(x)
lo.hide_viewport=False; lo.hide_render=False
for c in list(bpy.data.objects):
    if c.type=="CAMERA": bpy.data.objects.remove(c)
me=lo.data
V0=np.array([list(v.co) for v in me.vertices]); ZMIN=V0[:,2].min()
S=6.4
# o modelo tem a frente em -Y; o jogo quer +Y (= -Z do glTF): gira 180 em Z, escala e apoia no chao
M=Matrix.Translation((0,0,-ZMIN*S))@Matrix.Scale(S,4)@Matrix.Rotation(math.pi,4,"Z")
me.transform(M); me.update()
def orig(c): return (-c.x/S, -c.y/S, c.z/S+ZMIN)
bm=bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
cls=[]
for f in bm.faces:
    ox,oy,oz=orig(f.calc_center_median())
    if oy<-0.12 and 0.03<oz<0.15 and abs(ox)<0.12: k=2 if ox>0 else 3   # canos: 2 = x_jogo<0 (esq), 3 = dir
    elif abs(ox)<0.30 and -0.135<oy<0.345 and (oz>0.045 or (oz>0.015 and (ox/0.20)**2+((oy-0.04)/0.22)**2<1)): k=1
    else: k=0
    cls.append(k)
cls=np.array(cls); print("CLASSES",np.bincount(cls),flush=True)
partes={}
for k,nome in ((0,"chassi"),(1,"torre"),(2,"arma_e"),(3,"arma_d")):
    b=bm.copy(); b.faces.ensure_lookup_table()
    apagar=[f for f,c in zip(b.faces,cls) if c!=k]
    bmesh.ops.delete(b,geom=apagar,context="FACES")
    b.verts.ensure_lookup_table()
    bmesh.ops.delete(b,geom=[v for v in b.verts if not v.link_faces],context="VERTS")
    m=bpy.data.meshes.new(nome); b.to_mesh(m); b.free()
    o=bpy.data.objects.new(nome,m); bpy.context.scene.collection.objects.link(o)
    for mt in lo.data.materials: m.materials.append(mt)
    partes[nome]=o
bm.free(); bpy.data.objects.remove(lo)
for n,o in partes.items(): print("PARTE",n,len(o.data.polygons),"tris",flush=True)
def vs(o): return np.array([list(v.co) for v in o.data.vertices])
# pivos (coordenadas do jogo): torre no centro do anel; armas na culatra
vt=vs(partes["torre"]); base=vt[vt[:,2]<vt[:,2].min()+0.35]
# anel: parte redonda (sem o caixote traseiro): usa a faixa de y_jogo menor que a metade da torre
cx=0.0; cy=-0.22
cz=vt[:,2].min()
print("PIVO_TORRE",cx,cy,cz,"torre bbox",vt.min(0),vt.max(0),flush=True)
pv={}
for n in ("arma_e","arma_d"):
    a=vs(partes[n]); p=(a[:,0].mean(),a[:,1].min(),a[:,2].mean()); pv[n]=p
    print("ARMA",n,"culatra",p,"boca y",a[:,1].max(),"bbox",a.min(0),a.max(0),flush=True)
def origem(o,p):
    for v in o.data.vertices: v.co-=Vector(p)
    o.location=Vector(p)
for n in ("arma_e","arma_d"):
    origem(partes[n],pv[n]); partes[n].parent=partes["torre"]; partes[n].location=Vector(pv[n])-Vector((cx,cy,cz))
origem(partes["torre"],(cx,cy,cz))
# suaviza por angulo (o modelo veio sem normais)
for n,o in partes.items():
    bpy.ops.object.select_all(action="DESELECT"); bpy.context.view_layer.objects.active=o; o.select_set(True)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
# texturas menores
for im in bpy.data.images:
    print("IMG",im.name,im.size[:])
    if im.size[0]==8192:
        nome=im.name.lower()
        im.scale(4096,4096) if "base" in nome or "color" in nome or im.name==list(bpy.data.images)[0].name else im.scale(1024,1024)
bpy.ops.wm.save_as_mainfile(filepath=A+"v2/partes.blend")
if "--debug" in sys.argv:
    sc=bpy.context.scene; sc.render.engine="BLENDER_WORKBENCH"
    sh=sc.display.shading; sh.light="STUDIO"; sh.color_type="OBJECT"
    for o,cor in zip(partes.values(),[(0.3,0.3,0.6,1),(0.9,0.2,0.2,1),(0.2,0.9,0.2,1),(0.9,0.9,0.1,1)]): o.color=cor
    cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera=cam
    cam.data.type="ORTHO"; cam.data.ortho_scale=9.5; sc.render.resolution_x=1000; sc.render.resolution_y=700
    for nome,d in (("dir",(0.5,-1,0.5)),("lado",(1,0.0,0.15)),("cima",(0,0.001,1))):
        d=Vector(d).normalized(); cam.location=Vector((0,0,2))+d*20; cam.rotation_euler=(-d).to_track_quat("-Z","Y").to_euler()
        sc.render.filepath=A+"v2/dbg_"+nome+".png"; bpy.ops.render.render(write_still=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=A+"tanque_urutu_v2.glb",export_format="GLB",export_image_format="JPEG",export_image_quality=85,export_yup=True,export_apply=False)
print("EXPORT OK")
