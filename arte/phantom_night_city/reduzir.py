"""Separar em espaço original e simplificar antes da pintura. Executar no Blender."""
import bpy, bmesh, numpy as np
d=np.load('original.npz')
V,T=d['V'],d['T']
x,y,z=V[T].mean(axis=1).T
bpy.ops.wm.read_factory_settings(use_empty=True)
partes={'chassi': 38500,'torre':1900,'arma_d':5900,'canos':4500}
classe=np.zeros(len(T),np.int8)
# A base fixa fica no teto. Só os dois suportes giram com a torre.
classe[(y>.387)&(y<=.433)&(abs(x-.005)<.116)&(abs(z+.075)<.11)]=1
classe[(y>.433)|((y>.397)&(x>.12))]=2
classe[(y>.43)&(z>.056)&(abs(x-.006)<.08)]=3
pivos={'chassi':[0,0,0],'torre':[.006,.387,-.075],'arma_d':[.006,.52,-.075],'canos':[.006,.52,.17]}
for eixo,cz in [('f',.497),('t',-.45)]:
    for lado,sg in [('e',1),('d',-1)]:
        nome='roda_'+eixo+lado
        pivos[nome]=[-.012+sg*.343,-.193,cz]
        r=np.hypot(y+.193,z-cz)
        lateral=(x+.012)*sg
        roda=(lateral>.245)&(r<.197)&((r<.19)|(lateral<.413))
        classe[roda]=len(partes)
        partes[nome]=4100
np.save('classe.npy',classe)
np.savez('pivos.npz',**pivos)
for i,(nome,alvo) in enumerate(partes.items()):
    t=T[classe==i]
    vi,idx=np.unique(t.ravel(),return_inverse=True)
    print(nome,len(t),flush=True)
    m=bpy.data.meshes.new(nome)
    m.vertices.add(len(vi))
    m.vertices.foreach_set('co',V[vi].ravel())
    m.loops.add(len(idx));m.loops.foreach_set('vertex_index',idx.astype(np.int32))
    m.polygons.add(len(t));m.polygons.foreach_set('loop_start',np.arange(0,len(idx),3,dtype=np.int32))
    m.update()
    o=bpy.data.objects.new(nome,m)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active=o
    # A fonte já é indexada e soldada. Manter os sulcos durante a redução.
    mod=o.modifiers.new('reduzir','DECIMATE')
    mod.decimate_type='COLLAPSE'
    mod.ratio=min(1,alvo/len(t))
    bpy.ops.object.modifier_apply(modifier=mod.name)
    m=o.data
    bm=bmesh.new();bm.from_mesh(m)
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.0004)
    # Fechar a parte interna dos cubos e interfaces de rotação.
    bordas=[e for e in bm.edges if e.is_boundary]
    if bordas and nome!='chassi':
        bmesh.ops.holes_fill(bm,edges=bordas,sides=0)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(m);bm.free();m.update()
    v=np.empty((len(m.vertices),3),np.float32)
    f=np.empty((len(m.polygons),3),np.int32)
    m.vertices.foreach_get('co',v.ravel())
    m.loops.foreach_get('vertex_index',f.ravel())
    print(nome,len(f),v.min(0),v.max(0),flush=True)
    np.savez(nome+'.npz',V=v,F=f,vi=vi)
    bpy.data.objects.remove(o,do_unlink=True)