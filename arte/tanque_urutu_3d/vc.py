# Blender: separa casco/torre/canos do modelo detalhado, simplifica, faz UV e "assa" cor + relevo.
import bpy, numpy as np, math, time, os
T0=time.time()
def log(*a): print("[%5.0fs]"%(time.time()-T0),*a,flush=True)
AQUI="C:/Users/alisson/OpenBot/Agents/agent-b58fe2a6-3bb5-43a5-b071-697c3d44b785/tank3d/"
V=np.load(AQUI+"verts.npy").astype(np.float64); TR=np.load(AQUI+"tris.npy"); COR=np.load(AQUI+"cor_pronta.npy"); ORG=np.load(AQUI+"cor_origem.npy").astype(np.float32)
S=6.46/1.608; XC=0.029; YC=0.012; ZSAIA=-0.15; ZBASE=0.55
# ---- classificacao (coordenadas originais: frente +X, esquerda +Y, cima +Z)
C=V[TR].mean(1)
sob=(C[:,2]<-0.15)&(C[:,0]<0.56)                      # rodas e esteiras: ficam as do jogo
elip=((C[:,0]+0.175)/0.42)**2+((C[:,1]-0.015)/0.31)**2<1
torre=(C[:,2]>0.27)&elip
arma=(~torre)&(C[:,2]>0.30)&(C[:,2]<0.50)&(C[:,0]>0.20)&(abs(C[:,1]-0.015)<0.2)
cls=np.zeros(len(TR),np.int8)       # 0 casco, 1 torre, 2 arma_e (esq), 3 arma_d
cls[torre]=1; cls[arma&(C[:,1]>0.02)]=2; cls[arma&(C[:,1]<=0.02)]=3
cls[sob&~torre&~arma]=-1
log("tris por parte",{k:int((cls==k).sum()) for k in (-1,0,1,2,3)})
# ---- para o espaco do jogo (Blender: frente +Y, cima +Z, metros)
G=np.empty_like(V)
G[:,0]=-(V[:,1]-YC)*S; G[:,1]=(V[:,0]-XC)*S; G[:,2]=(V[:,2]-ZSAIA)*S+ZBASE
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
def malha_de(nome,tris,usar_cor=True):
    usados=np.unique(tris); mapa=-np.ones(len(V),np.int64); mapa[usados]=np.arange(len(usados))
    t=mapa[tris]
    me=bpy.data.meshes.new(nome); me.vertices.add(len(usados)); me.vertices.foreach_set("co",G[usados].astype(np.float32).ravel())
    me.loops.add(len(t)*3); me.loops.foreach_set("vertex_index",t.ravel().astype(np.int32))
    me.polygons.add(len(t)); me.polygons.foreach_set("loop_start",np.arange(0,len(t)*3,3,dtype=np.int32)); me.polygons.foreach_set("loop_total",np.full(len(t),3,np.int32))
    me.update(); me.validate()
    for nm,arr in (("c",COR),("o",np.repeat(ORG[:,None],3,1)/2.0)):
        a=me.color_attributes.new(nm,"FLOAT_COLOR","POINT")
        rgba=np.concatenate([arr[usados],np.ones((len(usados),1),np.float32)],1)
        a.data.foreach_set("color",rgba.astype(np.float32).ravel())
    o=bpy.data.objects.new(nome,me); sc.collection.objects.link(o)
    for p in me.polygons: p.use_smooth=True
    return o
PARTES={"casco":0,"torre":1,"arma_e":2,"arma_d":3}
ALVO={"casco":40000,"torre":16000,"arma_e":4000,"arma_d":4000}
TEX={"casco":2048,"torre":1024,"arma_e":512,"arma_d":512}

from mathutils import kdtree, Vector
def s2l(c): 
    c=np.clip(c,0,1); return np.where(c<=0.04045,c/12.92,((c+0.055)/1.055)**2.4)
mat=bpy.data.materials.new("tanque_urutu"); mat.use_nodes=True
nt=mat.node_tree; bsdf=nt.nodes["Principled BSDF"]; bsdf.inputs["Roughness"].default_value=0.85; bsdf.inputs["Metallic"].default_value=0.0
ca=nt.nodes.new("ShaderNodeVertexColor"); ca.layer_name="Col"; nt.links.new(ca.outputs["Color"],bsdf.inputs["Base Color"])
hi={}; lo={}
for n,k in PARTES.items():
    tris=TR[cls==k]
    h=malha_de("hi_"+n,tris); hi[n]=h
    c=h.copy(); c.data=h.data.copy(); c.name=n; sc.collection.objects.link(c)
    m=c.modifiers.new("d","DECIMATE"); m.decimate_type="COLLAPSE"; m.ratio=min(1.0,ALVO[n]/len(tris))
    bpy.ops.object.select_all(action="DESELECT"); bpy.context.view_layer.objects.active=c; c.select_set(True)
    bpy.ops.object.modifier_apply(modifier="d")
    for nm in list(c.data.color_attributes.keys()): c.data.color_attributes.remove(c.data.color_attributes[nm])
    kd=kdtree.KDTree(len(h.data.vertices))
    for i,v in enumerate(h.data.vertices): kd.insert(v.co,i)
    kd.balance()
    hc=np.zeros(len(h.data.vertices)*4,np.float32); h.data.color_attributes["c"].data.foreach_get("color",hc); hc=hc.reshape(-1,4)[:,:3]
    ho=np.zeros(len(h.data.vertices)*4,np.float32); h.data.color_attributes["o"].data.foreach_get("color",ho); ho=ho.reshape(-1,4)[:,0]
    # media dos 4 vizinhos mais proximos para suavizar
    cols=np.zeros((len(c.data.vertices),4),np.float32); cols[:,3]=1
    for i,v in enumerate(c.data.vertices):
        r=kd.find_n(v.co,4); w=np.array([1.0/(d+1e-4) for (_,_,d) in r]); w/=w.sum()
        cols[i,:3]=sum(w[j]*hc[r[j][1]] for j in range(len(r)))
    raw=cols[:,:3]; lum=(raw*np.array([0.2126,0.7152,0.0722],np.float32)).sum(1,keepdims=True)
    navy=np.array([26,54,93],np.float32)/255.0; ln=0.2126*navy[0]+0.7152*navy[1]+0.0722*navy[2]
    tint=navy[None,:]*np.clip(lum/ln,0.35,1.6)
    cols[:,:3]=s2l(np.clip(0.75*tint+0.25*raw,0,1))**1.65
    a_=c.data.color_attributes.new("Col","FLOAT_COLOR","POINT"); a_.data.foreach_set("color",cols.ravel())
    c.data.color_attributes.active_color=a_
    for p in c.data.polygons: p.use_smooth=True
    c.data.materials.append(mat)
    lo[n]=c; log(n,"alta",len(tris),"baixa",len(c.data.polygons))
for o in list(bpy.data.objects):
    if o.name.startswith("hi_"): bpy.data.objects.remove(o)
# ---- pivos (espaco do jogo; Blender: x esq/dir, y frente, z cima)
def mover_origem(o,p):
    for v in o.data.vertices: v.co-=Vector(p)
    o.location=Vector(p)
cx,cy=-(0.015-YC)*S,(-0.175-XC)*S; cz=(0.27-ZSAIA)*S+ZBASE
print("PIVO_TORRE_BLENDER",cx,cy,cz)
for n in ("arma_e","arma_d"):
    o=lo[n]; vs=np.array([list(v.co) for v in o.data.vertices])
    p=(vs[:,0].mean(),vs[:,1].min(),vs[:,2].mean())
    print("ARMA",n,"centro",p,"ponta_y",vs[:,1].max(),"x_med",vs[:,0].mean(),"z_med",vs[:,2].mean())
    mover_origem(o,p)
    o.parent=lo["torre"]; o.location=Vector(p)-Vector((cx,cy,cz))
mover_origem(lo["torre"],(cx,cy,cz))
# espelho para bpy: ordem do parent
# ---- rodas e elo do modelo antigo
bpy.ops.import_scene.gltf(filepath="C:/Users/alisson/OpenBot/Shared/ClashOfCars/jogo/modelos/tanque.glb")
for o in list(bpy.data.objects):
    if o.name.startswith(("roda_","elo")) or o.name in ("chassi","torre","arma_d","arma_e") and o not in lo.values():
        pass
velhos=[o for o in bpy.data.objects if o not in lo.values()]
print("VELHOS",[(o.name,o.type,tuple(round(x,3) for x in o.location)) for o in velhos])
bpy.ops.wm.save_as_mainfile(filepath=AQUI+"vc.blend")
log("FIM")
