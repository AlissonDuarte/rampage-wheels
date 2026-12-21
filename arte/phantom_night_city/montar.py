"""Monta pivôs e luzes finas na superfície reduzida. Blender 5.3 em background."""
import bpy, numpy as np, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from pathlib import Path
from math import pi, sin, cos
sys.path.insert(0,str(Path(__file__).resolve().parent))
from acabamento import acabamento, vidros
bpy.ops.wm.read_factory_settings(use_empty=True)
out=Path(sys.argv[sys.argv.index('--')+1]).resolve()
sc=bpy.context.scene
pivos=np.load('pivos.npz')
pais={'arma_d':'torre','canos':'arma_d'}
# Fonte +Z para frente -> Blender +Y -> Godot -Z
def xyz(v):
    x,y,z=v
    return Vector((-(x+.012),z-.032,y+.38423))*2.8
def material(nome,emissao):
    m=bpy.data.materials.new(nome)
    m.use_backface_culling=not emissao
    bs=m.node_tree.nodes['Principled BSDF']
    bs.inputs['Metallic'].default_value= .04 if not emissao else 0
    bs.inputs['Roughness'].default_value= .86 if not emissao else .4
    bs.inputs['Specular IOR Level'].default_value=.12
    if emissao:
        bs.inputs['Emission Color'].default_value=(.235,.004,1.,1.)
        bs.inputs['Emission Strength'].default_value=1.45
    ca=m.node_tree.nodes.new('ShaderNodeVertexColor')
    ca.layer_name='Cor'
    m.node_tree.links.new(ca.outputs['Color'],bs.inputs['Base Color'])
    return m
grafite=material('Grafite',False)
luz=material('Violeta',True)
objs={}
def add(v,c):
    V.append(v)
    C.append(c)
    return len(V)-1
def face(a,b,c,mat=1):
    F.append((a,b,c));M.append(mat)
def tubo(points,r,mat=1,n=6,cor=(.36,.035,1.)):
    pts=np.array(points)
    if len(pts)<2:return
    last=None
    for i,v in enumerate(pts):
        tang=Vector(pts[min(i+1,len(pts)-1)]-pts[max(0,i-1)]).normalized()
        if last is None:
            side=tang.orthogonal().normalized()
        else:
            side=(side-tang*side.dot(tang)).normalized()
        up=tang.cross(side)
        raio=r[i] if isinstance(r,list) else r
        row=[]
        for j in range(n):
            a=j*2*pi/n
            row.append(add(v+np.array(side*cos(a)+up*sin(a))*raio,cor))
        if last:
            for j in range(n):
                k=(j+1)%n
                face(last[j],last[k],row[j],mat);face(row[j],last[k],row[k],mat)
        else:
            for j in range(1,n-1):face(row[0],row[j+1],row[j],mat)
        last=row
    for j in range(1,n-1):face(row[0],row[j],row[j+1],mat)
def anel(centro,raio,axis,largura,n=36):
    pts=[]
    for a in np.linspace(0,2*pi,n+1):
        pts.append(np.array(centro)+np.roll([0,cos(a),sin(a)],axis)*raio)
    tubo(pts,largura,n=5)
def faixa(axis,path,r,mirror=True,tras=False):
    # Desenhar cada lado na própria superfície, inclusive onde o GLB não é simétrico.
    for s in ([1,-1] if mirror else [1]):
        pts=[]
        for a,b in zip(path,path[1:]):
            seg=max(1,round(np.linalg.norm(np.subtract(a,b))/.012))
            for u,v in np.linspace(a,b,seg,endpoint=False).tolist()+([b] if b==path[-1] else []):
                orig=[[.7*s,v,u],[u,.72,v],[u,v,1.2]][axis]
                if axis!=0 and s<0:orig[0]=-.022-u
                ray=Vector((0,0,0));ray[axis]=-s if axis==0 else -1
                if tras:
                    orig[2]=-1.2
                    ray[2]=1
                hit=tree.ray_cast(Vector(orig),ray)[0]
                if hit is None:continue
                if pts and (hit-Vector(pts[-1])).length>.045:
                    tubo(pts,r)
                    pts=[]
                pts.append(tuple(hit-ray*.0013))
        tubo(pts,r)
def detalhes():
    # Faróis, fendas inferiores e duas tomadas de ar.
    faixa(2,[(.178,.062),(.295,.071),(.331,.101)],.0055)
    for x in [.215,.279]:
        faixa(2,[(x-.014,.089),(x+.014,.091)],.0108)
    faixa(2,[(.207,.012),(.304,.019),(.321,-.004)],.004)
    faixa(2,[(.058,.211),(.121,.211)],.011)
    faixa(2,[(.098,.353),(.171,.353)],.012)
    faixa(1,[(.281,.758),(.291,.643)],.0058)
    for z in [.426,.455]:
        faixa(1,[(.282,z),(.351,z-.009)],.0043)
    # Dois raios centrais, cada um desenhado uma vez. Sem texto invertido.
    for path in [[(-.035,.805),(-.021,.77),(.016,.756),(.003,.792),(-.035,.805)],
                 [(-.039,.822),(.009,.764)]]:
        faixa(1,path,.0042,False)
    faixa(2,[(-.037,.065),(-.014,.046),(.013,.069)],.0038,False)
    faixa(2,[(-.02,.042),(-.002,.075)],.003,False)
    # Lanternas duplas verticais, repetidores e friso inferior do aerofólio.
    for x in [.296,.322]:
        faixa(2,[(x,.052),(x,.097)],.006,tras=True)
    faixa(0,[(-.609,.091),(-.669,.091)],.0035)
    faixa(2,[(.193,.251),(.299,.251)],.0028,tras=True)
    faixa(2,[(.195,-.103),(.255,-.103),(.27,-.07)],.003,tras=True)
    # Reforçar a continuidade do filete no tubo lateral.
    faixa(0,[(.128,-.14),(.081,-.151),(.015,-.137)],.004)
    # Garras do para-choque, inclusive a central do GLB.
    for x,z1,z2 in [(-.01,.894,.956),(.126,.89,.951),(.267,.841,.91),(.382,.813,.852)]:
        faixa(1,[(x,z1),(x,z2)],.0068,x>0)
    # Friso das portas, saída quente na soleira e ponteiras duplas.
    faixa(0,[(.179,-.034),(-.094,-.022),(-.16,.064)],.0046)
    faixa(0,[(-.106,.147),(-.142,.149)],.0038)
    faixa(0,[(.247,-.135),(.137,-.139)],.006)
    faixa(0,[(.004,-.135),(-.058,-.135)],.006)
    for sign in [-1,1]:
        for y in [-.113,-.16]:
            x=-.012+.46*sign
            tubo([(x,y,-.168),(x,y,-.246)],.022,0,16,(.061,.04,.135))
            tubo([(x,y,-.246),(x,y,-.248)],.018,0,16,(.006,.002,.013))
            anel([x,y,-.221],.022,2,.002,12)
            anel([x,y,-.248],.017,2,.0026,16)
for nome in pivos:
    d=np.load(nome+'.npz')
    v=d['V'];f=d['F']
    # Descartar só ilhas soltas pelo corte (eixo, pele interna e rebarbas).
    adj=[[] for i in v]
    for a,b,c in f:
        adj[a].extend((b,c));adj[b].append(a);adj[c].append(a)
    seen=set();islands=[]
    for start in range(len(v)):
        if start in seen:continue
        q=[start];seen.add(start)
        for i in q:
            for j in adj[i]:
                if j not in seen:seen.add(j);q.append(j)
        islands.append(q)
    ids=np.array(sorted(max(islands,key=len)))
    index=np.full(len(v),-1);index[ids]=np.arange(len(ids))
    V=list(v[ids])
    tinta=acabamento(nome,v,f,np.load('cor_'+nome+'.npz')['C'],pivos[nome])
    C=list(tinta[ids])
    F=list(index[f[index[f[:,0]]>=0]])
    malha=len(F)
    M=[0]*len(F)
    tree=BVHTree.FromPolygons(V,F,all_triangles=True)
    if nome=='chassi':detalhes()
    if nome.startswith('roda'):
        anel([-.012+(.433 if nome.endswith('e') else -.433),-.193,pivos[nome][2]],.086,0,.004,48)
        s=1 if nome.endswith('e') else -1
        x=-.012+.438*s
        tubo([(x,-.193,pivos[nome][2]),(x+.043*s,-.193,pivos[nome][2])],[.03,.003],0,12,(.123,.127,.172))
    if nome=='torre':
        tubo([(.006,.37,-.075),(.006,.394,-.075)],.103,0,36,(.018,.016,.036))
    if nome=='canos':
        for i in range(6):
            a=i*pi/3+pi/2
            x=.006+.045*cos(a);y=.52+.045*sin(a)
            for z in [.113,.251,.266]:
                anel([x,y,z],.019,2,.0038,12)
            tubo([(x,y,.369),(x,y,.375)],.0125,0,12,(.002,.001,.004))
    if nome=='arma_d':
        tubo([(.006,.52,.036),(.006,.52,.071)],.071,0,36,(.026,.018,.038))
        anel([.195,.464,.026],.018,2,.0035,18)
    origem=xyz(pivos[nome]) if nome!='chassi' else Vector((0,0,0))
    m=bpy.data.meshes.new(nome)
    m.from_pydata([xyz(v)-origem for v in V],[],[tuple(map(int,f)) for f in F])
    m.materials.append(grafite)
    if 1 in M:m.materials.append(luz)
    for poly,idx in zip(m.polygons,M):
        poly.use_smooth=True
        poly.material_index=idx
    m.validate()
    m.update()
    m.set_sharp_from_angle(angle=.83)
    if nome=='chassi':
        indices=np.empty(len(m.loops),dtype=np.int32)
        m.loops.foreach_get('vertex_index',indices)
        F=indices.reshape(-1,3)
        malha=np.count_nonzero(F[:,0]<len(ids))
        cores=np.asarray(C)[F]
        vidros(np.asarray(V),np.asarray(F[:malha]),cores[:malha])
        C=cores.reshape(-1,3)
    attr=m.color_attributes.new('Cor','FLOAT_COLOR','CORNER' if nome=='chassi' else 'POINT')
    attr.data.foreach_set('color',np.c_[C,np.ones(len(C))].astype('f').ravel())
    m.color_attributes.active_color=attr
    o=objs[nome]=bpy.data.objects.new(nome,m)
    sc.collection.objects.link(o)
    o.location=origem
    if nome in pais:
        o.parent=objs[pais[nome]]
        o.location-=xyz(pivos[pais[nome]])
    print(nome,len(m.polygons),o.location)
bpy.ops.export_scene.gltf(filepath=str(out),export_format='GLB',export_vertex_color='MATERIAL',export_all_vertex_colors=False,export_yup=True,export_apply=False)
sc.render.engine='BLENDER_WORKBENCH'
sc.render.film_transparent=True
sc.render.resolution_x=1440;sc.render.resolution_y=900
sc.display.shading.color_type='VERTEX'
sc.display.shading.light='STUDIO'
sc.display.shading.show_shadows=True
sc.view_settings.view_transform='Standard'
cam=bpy.data.objects.new('foto',bpy.data.cameras.new('foto'))
sc.collection.objects.link(cam);sc.camera=cam
cam.data.lens=44
for nome,d in [('frente',(-.64,.81,.31)),('costas',(.72,-.82,.36))]:
    cam.location=Vector((0,.22,1.27))+Vector(d).normalized()*8.45
    cam.rotation_euler=(-Vector(d)).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath=str(Path.cwd()/(nome+'.png'))
    bpy.ops.render.render(write_still=True)