"""Viatura POLICE sobre a mesma malha reduzida do Night City. Blender 5.3 em background.
Rode na pasta com pivos.npz e <peca>.npz: blender -b --python montar.py -- phantom_police.glb"""
import bpy, bmesh, numpy as np, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from pathlib import Path
from math import pi, sin, cos
sys.path.insert(0,str(Path(__file__).resolve().parent))
from pintura import pintar, zonas, BRANCO, PRETO, CHUMBO, GRAFITE, ACO, OURO, AZUL, VERMELHO, AMBAR, LUZ
bpy.ops.wm.read_factory_settings(use_empty=True)
out=Path(sys.argv[sys.argv.index('--')+1]).resolve()
sc=bpy.context.scene
pivos=np.load('pivos.npz')
pais={'arma_d':'torre','canos':'arma_d'}
# Fonte +Z para frente -> Blender +Y -> Godot -Z
def xyz(v):
    x,y,z=v
    return Vector((-(x+.012),z-.032,y+.38423))*2.8
def material(nome,brilho=None,forca=0.0):
    m=bpy.data.materials.new(nome)
    m.use_backface_culling=brilho is None
    bs=m.node_tree.nodes['Principled BSDF']
    bs.inputs['Metallic'].default_value=.18 if brilho is None else 0
    bs.inputs['Roughness'].default_value=.58 if brilho is None else .4
    bs.inputs['Specular IOR Level'].default_value=.3
    if brilho:
        bs.inputs['Emission Color'].default_value=(*brilho,1.)
        bs.inputs['Emission Strength'].default_value=forca
    ca=m.node_tree.nodes.new('ShaderNodeVertexColor')
    ca.layer_name='Cor'
    m.node_tree.links.new(ca.outputs['Color'],bs.inputs['Base Color'])
    return m
# 0 pintura, 1 luz azul, 2 luz vermelha, 3 farois
materiais=[material('Pintura'),material('LuzAzul',(.02,.18,1.),1.5),material('LuzVermelha',(1.,.015,.01),1.4),material('Farol',(1.,.62,.25),.9)]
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
def anel(centro,raio,axis,largura,n,mat,cor):
    pts=[np.array(centro)+np.roll([0,cos(a),sin(a)],axis)*raio for a in np.linspace(0,2*pi,n+1)]
    tubo(pts,largura,mat,4,cor)
def bate(orig,ray):
    return tree.ray_cast(Vector(orig),Vector(ray))[0]
def faixa(axis,path,r,mat,cor,tras=False):
    for k in [1,-1]:
        pts=[]
        for a,b in zip(path,path[1:]):
            seg=max(1,round(np.linalg.norm(np.subtract(a,b))/.012))
            for u,v in np.linspace(a,b,seg+1).tolist():
                if axis==0: orig,ray=[.7*k,v,u],[-k,0,0]
                else: orig,ray=[u if k>0 else -.022-u,v,-1.2 if tras else 1.2],[0,0,1 if tras else -1]
                hit=bate(orig,ray)
                if hit is not None:pts.append(tuple(hit-Vector(ray)*.0013))
        if len(pts)>1:tubo(pts,r,mat,6,cor)
# Letras em caixa 1x1: (u da esquerda para a direita, v de baixo para cima)
LETRAS={'P':[[(0,0),(0,1),(.8,1),(1,.82),(1,.62),(.8,.45),(0,.45)]],
 'O':[[(.2,0),(0,.2),(0,.8),(.2,1),(.8,1),(1,.8),(1,.2),(.8,0),(.2,0)]],
 'L':[[(0,1),(0,0),(.95,0)]],'I':[[(.5,0),(.5,1)]],
 'C':[[(1,.82),(.8,1),(.2,1),(0,.8),(0,.2),(.2,0),(.8,0),(1,.18)]],
 'E':[[(1,1),(0,1),(0,0),(1,0)],[(0,.52),(.75,.52)]],
 '5':[[(1,1),(0,1),(0,.55),(.8,.55),(1,.4),(1,.15),(.8,0),(0,0)]],
 '6':[[(.9,1),(.2,1),(0,.8),(0,.2),(.2,0),(.8,0),(1,.2),(1,.4),(.8,.55),(0,.55)]],
 '8':[[(.2,.52),(0,.68),(0,.85),(.2,1),(.8,1),(1,.85),(1,.68),(.8,.52),(.2,.52),(0,.36),(0,.16),(.2,0),(.8,0),(1,.16),(1,.36),(.8,.52)]]}
def liso(k,z0,z1,y0,y1):
    """x da peca mais saliente da lateral na janela: placa e letras ficam planas."""
    xs=[bate([.7*k,v,u],[-k,0,0]) for u in np.linspace(z0,z1,30) for v in np.linspace(y0,y1,8)]
    return float(np.percentile([abs(h.x+.012) for h in xs if h is not None],92))*k-.012
def placa(z0,z1,y0,y1):
    for k in [1,-1]:
        x=liso(k,z0,z1,y0,y1)
        caixa((x-.012*k,(y0+y1)/2,(z0+z1)/2),(.028,y1-y0,z1-z0),0,PRETO)
def texto(palavra,z_centro,y0,alto,largo,vao,r,plano=None):
    total=len(palavra)*largo+(len(palavra)-1)*vao
    for k in [1,-1]:
        # quem olha o lado +x (esquerdo) le da frente para tras; o lado -x, de tras para a frente
        for n,c in enumerate(palavra):
            for traco in LETRAS[c]:
                pts=[]
                for a,b in zip(traco,traco[1:]):
                    seg=max(1,round(max(abs(a[0]-b[0])*largo,abs(a[1]-b[1])*alto)/.012))
                    for u,v in np.linspace(a,b,seg+1).tolist()[0 if not pts else 1:]:
                        h=-total/2+n*(largo+vao)+u*largo
                        if plano:
                            pts.append((liso(k,*plano) if (k,plano) not in PLANOS else PLANOS[(k,plano)],y0+v*alto,z_centro-k*h))
                            pts[-1]=(pts[-1][0]+k*.004,pts[-1][1],pts[-1][2])
                            continue
                        hit=bate([.7*k,y0+v*alto,z_centro-k*h],[-k,0,0])
                        if hit is not None:pts.append((hit.x+k*.0022,hit.y,hit.z))
                if len(pts)>1:tubo(pts,r,0,4,BRANCO)
PLANOS={}
def estrela(z0,y0,raio,plano):
    for k in [1,-1]:
        def p(ang,rr,fora):
            u,v=rr*cos(ang),rr*sin(ang)
            return np.array((liso(k,*plano)+k*fora,y0+v,z0-k*u))
        for raio_,fora,cor in [(raio,.004,OURO),(raio*.38,.0055,PRETO)]:
            pts=[p(pi/2+i*pi/6,raio_*(1 if i%2==0 else .55),fora) for i in range(12)]
            meio=p(0,0,fora)
            if meio is None or any(q is None for q in pts):continue
            c=add(meio,cor);ids=[add(q,cor) for q in pts]
            for i in range(12):
                a,b=ids[i],ids[(i+1)%12]
                face(c,a,b,0) if k>0 else face(c,b,a,0)
def caixa(c,m,mat,cor):
    ids=[add(np.array(c)+np.array([sx*m[0],sy*m[1],sz*m[2]])/2,cor) for sx in (-1,1) for sy in (-1,1) for sz in (-1,1)]
    # vertices: bits x,y,z
    for q in [(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)]:
        a,b,cc,d=[ids[i] for i in q]
        face(a,b,cc,mat);face(a,cc,d,mat)
def cortar(v,f):
    """Divide os triangulos nos limites da pintura (porta, faixa preta e faixa do capo)."""
    bm=bmesh.new()
    vs=[bm.verts.new(p) for p in v]
    for t in f:
        try:bm.faces.new([vs[i] for i in t])
        except ValueError:pass
    porta=lambda c:abs(c.x+.012)>.2 and -.14<c.y<.2 and -.6<c.z<.33
    alto=lambda c:c.y>.17 and -.62<c.z<.33
    capo=lambda c:abs(c.x+.012)<.16 and c.y>.03 and c.z>.27
    for onde,eixo,val in [(porta,2,-.17),(porta,2,.245),(porta,1,.0),(porta,1,.078),(porta,1,-.105),(porta,1,.176),(capo,0,-.107),(capo,0,.083),(capo,2,.8),(capo,2,.3),(alto,2,-.325),(alto,2,-.56),(alto,0,-.247),(alto,0,.223),(alto,1,.225),(alto,1,.321)]:
        faces=[x for x in bm.faces if onde(x.calc_center_median())]
        geo=set(faces)
        for x in faces:geo.update(x.edges);geo.update(x.verts)
        co=[0,0,0];no=[0,0,0];co[eixo]=val;no[eixo]=1
        bmesh.ops.bisect_plane(bm,geom=list(geo),plane_co=co,plane_no=no,dist=.0004)
    bmesh.ops.triangulate(bm,faces=bm.faces[:])
    bm.verts.index_update()
    nv=np.array([list(x.co) for x in bm.verts])
    nf=np.array([[x.index for x in t.verts] for t in bm.faces])
    bm.free()
    return nv,nf
def detalhes():
    # Farois: ambar por dentro, branco por fora. Grade: azul de um lado, vermelho do outro.
    faixa(2,[(.201,.089),(.229,.090)],.0108,3,AMBAR)
    faixa(2,[(.265,.090),(.293,.091)],.0108,3,LUZ)
    for x,mat,cor in [(-.09,1,AZUL),(.066,2,VERMELHO)]:
        pts=[bate([x+u,.064,1.2],[0,0,-1]) for u in (0,.012,.024)]
        tubo([(p.x,p.y,p.z+.004) for p in pts if p is not None],.0065,mat,6,cor)
    # Lanternas traseiras
    for x in [.296,.322]:
        faixa(2,[(x,.052),(x,.097)],.006,2,VERMELHO,tras=True)
    # Ponteiras de escape (mesmo lugar do Night City: pontos de fogo)
    for sign in [-1,1]:
        for y in [-.113,-.16]:
            x=-.012+.46*sign
            tubo([(x,y,-.168),(x,y,-.246)],.022,0,16,ACO)
            tubo([(x,y,-.246),(x,y,-.248)],.018,0,16,(.004,.004,.004))
    faixa_porta=(-.165,.235,.004,.074)
    placa(*faixa_porta)
    texto('POLICE',-.002,.015,.048,.036,.012,.0048,faixa_porta)
    estrela(.198,.039,.029,faixa_porta)
    texto('568',-.5,.086,.04,.022,.009,.0032,(-.55,-.45,.086,.126))
    # Barra de luzes do teto: base preta, azul e vermelho (36 triangulos)
    topo=max(bate([-.012+d,.9,.045],[0,-1,0]).y for d in (-.14,-.07,0,.07,.14))
    caixa((-.012,topo+.004,.045),(.34,.014,.05),0,PRETO)
    caixa((-.092,topo+.022,.045),(.15,.024,.042),1,AZUL)
    caixa((.068,topo+.022,.045),(.15,.024,.042),2,VERMELHO)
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
    F=index[f[index[f[:,0]]>=0]]
    if nome=='chassi':V,F=cortar(np.asarray(V),F);V=list(V)
    F=list(np.asarray(F))
    malha=len(F)
    M=[0]*len(F)
    tree=BVHTree.FromPolygons(V,[tuple(map(int,t)) for t in F],all_triangles=True)
    base=pintar(nome,np.asarray(V),np.asarray(F),pivos[nome])
    C=list(base)
    if nome=='chassi':detalhes()
    if nome.startswith('roda'):
        anel([-.012+(.433 if nome.endswith('e') else -.433),-.193,pivos[nome][2]],.086,0,.004,32,0,ACO)
        k=1 if nome.endswith('e') else -1
        x=-.012+.438*k
        tubo([(x,-.193,pivos[nome][2]),(x+.043*k,-.193,pivos[nome][2])],[.03,.003],0,12,CHUMBO)
    if nome=='torre':
        tubo([(.006,.37,-.075),(.006,.394,-.075)],.103,0,36,GRAFITE)
    if nome=='canos':
        for i in range(6):
            a=i*pi/3+pi/2
            x=.006+.045*cos(a);y=.52+.045*sin(a)
            tubo([(x,y,.369),(x,y,.375)],.0125,0,12,(.002,.002,.002))
    if nome=='arma_d':
        tubo([(.006,.52,.036),(.006,.52,.071)],.071,0,36,GRAFITE)
        anel([.195,.464,.026],.018,2,.0045,14,2,VERMELHO)
        tubo([(.19,.47,.03),(.072,.515,.25)],.0022,2,4,VERMELHO)
    origem=xyz(pivos[nome]) if nome!='chassi' else Vector((0,0,0))
    m=bpy.data.meshes.new(nome)
    m.from_pydata([xyz(v)-origem for v in V],[],[tuple(map(int,f)) for f in F])
    usados=sorted(set(M))
    for k in usados:m.materials.append(materiais[k])
    for poly,idx in zip(m.polygons,M):
        poly.use_smooth=True
        poly.material_index=usados.index(idx)
    m.validate()
    m.update()
    m.set_sharp_from_angle(angle=.83)
    if nome=='chassi':
        indices=np.empty(len(m.loops),dtype=np.int32)
        m.loops.foreach_get('vertex_index',indices)
        T=indices.reshape(-1,3)
        cores=np.asarray(C)[T]
        chapa=np.count_nonzero(T[:,0]<len(base))
        zonas(np.asarray(V),T[:chapa],cores[:chapa]) # cor por canto: bordas nitidas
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