"""blender -b --python-exit-code 1 -P serra.py -- <serra_original.glb> <saida.glb>
Serra do lancador do Tanuki: deita o disco (eixo de giro = +Y do Godot), centra no cubo, deixa 1,3 m de
diametro, reduz a malha e as texturas."""
import bpy, math, sys
import numpy as np
from mathutils import Matrix, Vector
src, saida = sys.argv[sys.argv.index('--') + 1:]
DIAMETRO, TRIS = 1.3, 5000
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o = next(x for x in bpy.data.objects if x.type == 'MESH')
me = o.data
me.transform(o.matrix_world)
o.parent = None
o.matrix_world = Matrix()
co = np.empty(len(me.vertices) * 3)
me.vertices.foreach_get('co', co)
co = co.reshape(-1, 3)
c = (co.min(0) + co.max(0)) / 2
# o eixo do disco e a direcao de menor espalhamento; a tampa do cubo fica para cima
val, vec = np.linalg.eigh(np.cov((co - c).T))
eixo = Vector(vec[:, 0])
if eixo.y > 0:  # a face do cubo da fonte olha para -Y (frente)
    eixo.negate()
giro = eixo.rotation_difference(Vector((0, 0, 1))).to_matrix().to_4x4()
me.transform(giro @ Matrix.Translation(-Vector(c)))
me.vertices.foreach_get('co', (a := np.empty(len(me.vertices) * 3)))
a = a.reshape(-1, 3)
meio = (a.min(0) + a.max(0)) / 2
raio = np.hypot(a[:, 0] - meio[0], a[:, 1] - meio[1]).max()
me.transform(Matrix.Scale(DIAMETRO / 2 / raio, 4) @ Matrix.Translation(-Vector(meio)))
bpy.context.view_layer.objects.active = o
o.select_set(True)
mod = o.modifiers.new('reduzir', 'DECIMATE')
mod.ratio = TRIS / sum(len(p.vertices) - 2 for p in me.polygons)
mod.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier=mod.name)
for img in bpy.data.images:
    img.name = img.name.rsplit('_', 1)[-1].replace('basecolor', 'cor')  # nomes curtos para o Godot extrair
    if img.size[0] > 512:
        img.scale(512, 512)
        img.pack()
o.name = o.data.name = 'serra'
print('SERRA tris', len(o.data.polygons), 'dim', [round(v, 3) for v in o.dimensions], flush=True)
bpy.ops.export_scene.gltf(filepath=saida, export_format='GLB', export_yup=True, export_image_format='JPEG')
# o perfil de cor (ICC) do JPEG faz o Godot recusar a textura: vira comentario, sem mudar o tamanho
dados = open(saida, 'rb').read()
for i in range(len(dados)):
    if dados[i:i + 2] == b'\xff\xe2' and dados[i + 4:i + 15] == b'ICC_PROFILE':
        dados = dados[:i + 1] + b'\xfe' + dados[i + 2:]
open(saida, 'wb').write(dados)
