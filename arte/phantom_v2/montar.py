"""blender -b --python-exit-code 1 -P montar.py -- <night|police> <pasta de trabalho> <saida.glb> [albedo]
Separa as pecas na malha de 2M, reduz cada uma mantendo a UV, copia as normais da original e exporta."""
import bpy, math, os, subprocess, sys
from pathlib import Path
import numpy as np
from mathutils import Matrix, Vector
a = sys.argv[sys.argv.index('--') + 1:]
nome, pasta, saida = a[0], Path(a[1]).resolve(), Path(a[2]).resolve()
d = np.load(pasta / 'malha.npz')
V, UV, F = d['V'].astype(float), d['UV'], d['F']
# solda por posicao (a glb duplica vertices nas costuras de UV; a UV continua por canto)
W, inv = np.unique(np.round(V, 6), axis=0, return_inverse=True)
FW = inv.reshape(-1)[F]
x, y, z = V[F].mean(axis=1).T
ymin = V[:, 1].min()
CZ, ESC = .033, 2.8

def jogo(px, py, pz):
    """eixos da glb (frente +Z) -> Blender (frente +Y, no Godot vira -Z), chao em 0"""
    return Vector((-px, pz - CZ, py - ymin)) * ESC

CFG = {'night': {'teto': .322, 'eixo': .488, 'zt': -.082, 'canos': .035, 'cubo': -.209, 'roda': .2025},
       'police': {'teto': .328, 'eixo': .487, 'zt': -.072, 'canos': .034, 'cubo': -.212, 'roda': .206}}[nome]
NOMES = ['chassi', 'torre', 'arma_d', 'canos', 'roda_fe', 'roda_fd', 'roda_te', 'roda_td']
ALVO = [52000, 1800, 6000, 4000, 4300, 4300, 4300, 4300]
parte = np.zeros(len(F), np.int8)
raio = np.hypot(x, z - CFG['zt'])
arma = (y > CFG['teto']) & (abs(x) < .25) & (z > -.37) & (z < .42)
tambor = (abs(x) > .105) & (y > .372) & (z < .09) & (z > -.2)
parte[arma & (y < .40) & (raio < .137) & ~tambor] = 1
parte[arma & ((y >= .40) | tambor)] = 2
parte[arma & (y >= .40) & (z > CFG['canos']) & (np.hypot(x, y - CFG['eixo']) < .09)] = 3
for k, (lado, frente) in enumerate([(1, True), (-1, True), (1, False), (-1, False)]):
    cz = .486 if frente else -.436
    r = np.hypot(z - cz, y - CFG['cubo'])
    parte[(x * lado > .232) & (r < CFG['roda'])] = 4 + k

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

def malha(nome_no, co, faces, uvs):
    m = bpy.data.meshes.new(nome_no)
    m.vertices.add(len(co))
    m.vertices.foreach_set('co', np.asarray(co, np.float32).ravel())
    m.loops.add(faces.size)
    m.loops.foreach_set('vertex_index', faces.ravel().astype(np.int32))
    m.polygons.add(len(faces))
    m.polygons.foreach_set('loop_start', np.arange(0, faces.size, 3, dtype=np.int32))
    m.uv_layers.new(name='UVMap').data.foreach_set('uv', uvs.astype(np.float32).ravel())
    m.polygons.foreach_set('use_smooth', np.ones(len(faces), bool))
    m.update(calc_edges=True)
    o = bpy.data.objects.new(nome_no, m)
    sc.collection.objects.link(o)
    return o

def material():
    m = bpy.data.materials.new('phantom_' + nome)
    m.use_backface_culling = True
    m.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value = 1.7 if nome == 'night' else 1.5
    return m

mat = material()
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
final = pasta / 'final'
final.mkdir(exist_ok=True)
# mapa: lado, arquivo de origem, dado linear (sem sRGB)
MAPAS = {'relevo': (2048, None, True), 'cor': (2048, 'cor4096.jpg', False),
         'orm': (1024, 'orm.jpg', True), 'neon': (1024, 'neon.jpg', False)}
telas = {k: np.zeros((v[0], v[0], 4), np.float32) for k, v in MAPAS.items()}

def emissor(arq, linear):
    m = bpy.data.materials.new('fonte')
    nt = m.node_tree
    t = nt.nodes.new('ShaderNodeTexImage')
    t.image = bpy.data.images.load(str(pasta / arq), check_existing=True)
    if linear:
        t.image.colorspace_settings.name = 'Non-Color'
    e = nt.nodes.new('ShaderNodeEmission')
    nt.links.new(t.outputs['Color'], e.inputs['Color'])
    nt.links.new(e.outputs['Emission'], nt.nodes['Material Output'].inputs['Surface'])
    return m

fontes = {k: emissor(v[1], v[2]) for k, v in MAPAS.items() if v[1]}

def assar(alta, baixa):
    """reprojeta cor, metal/rugosidade, emissivo e as normais da malha original na UV da reduzida;
    assim as linhas nao entortam quando a reducao estica a UV"""
    for k, (lado, arq, linear) in MAPAS.items():
        img = bpy.data.images.new('assar', lado, lado, alpha=True, float_buffer=k == 'relevo')
        if linear:
            img.colorspace_settings.name = 'Non-Color'
        img.pixels.foreach_set(np.zeros(lado * lado * 4, np.float32))
        alta.data.materials.clear()
        if arq:
            alta.data.materials.append(fontes[k])
        m = bpy.data.materials.new('alvo')
        t = m.node_tree.nodes.new('ShaderNodeTexImage')
        t.image = img
        m.node_tree.nodes.active = t
        baixa.data.materials.clear()
        baixa.data.materials.append(m)
        bpy.ops.object.select_all(action='DESELECT')
        alta.select_set(True)
        baixa.select_set(True)
        bpy.context.view_layer.objects.active = baixa
        sc.cycles.samples = 4 if k == 'relevo' else 8
        bpy.ops.object.bake(type='EMIT' if arq else 'NORMAL', use_selected_to_active=True, cage_extrusion=.025,
                            max_ray_distance=.06, margin=0, use_clear=False)
        px = np.empty(lado * lado * 4, np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(lado, lado, 4)
        novo = px[:, :, 3] > .5
        telas[k][novo] = px[novo]
        baixa.data.materials.clear()
        bpy.data.materials.remove(m)
        bpy.data.images.remove(img)
    print('assado', baixa.name, flush=True)

def fechar():
    nt = mat.node_tree
    bs = nt.nodes['Principled BSDF']
    nos = {}
    for k, (lado, arq, linear) in MAPAS.items():
        tela = telas[k]
        cheio = tela[:, :, 3] > .5
        for _ in range(12):  # margem das ilhas
            for eixo, passo in ((0, 1), (0, -1), (1, 1), (1, -1)):
                viz = np.roll(cheio, passo, eixo) & ~cheio
                tela[viz] = np.roll(tela, passo, eixo)[viz]
                cheio |= viz
        tela[~cheio] = (.5, .5, 1, 1) if k == 'relevo' else (0, 0, 0, 1)
        tela[:, :, 3] = 1
        img = bpy.data.images.new('saida', lado, lado, alpha=False)
        if linear:
            img.colorspace_settings.name = 'Non-Color'
        img.pixels.foreach_set(tela.ravel())
        png = final / (k + '.png')
        img.filepath_raw = str(png)
        img.file_format = 'PNG'
        img.save()
        if k != 'relevo':  # JPEG do Blender nao abre no Godot: converte com o Pillow
            jpg = final / (k + '.jpg')
            subprocess.run([os.environ.get('PYTHON', 'python'), '-P', '-c', 'import sys;from PIL import Image;'
                            'Image.open(sys.argv[1]).convert("RGB").save(sys.argv[2],quality=92)',
                            str(png), str(jpg)], check=True)
            png = jpg
        t = nos[k] = nt.nodes.new('ShaderNodeTexImage')
        t.image = bpy.data.images.load(str(png))
        t.image.name = k
        if linear:
            t.image.colorspace_settings.name = 'Non-Color'
    nt.links.new(nos['cor'].outputs['Color'], bs.inputs['Base Color'])
    sep = nt.nodes.new('ShaderNodeSeparateColor')
    nt.links.new(nos['orm'].outputs['Color'], sep.inputs['Color'])
    nt.links.new(sep.outputs['Blue'], bs.inputs['Metallic'])
    nt.links.new(sep.outputs['Green'], bs.inputs['Roughness'])
    nt.links.new(nos['neon'].outputs['Color'], bs.inputs['Emission Color'])
    nm = nt.nodes.new('ShaderNodeNormalMap')
    nt.links.new(nos['relevo'].outputs['Color'], nm.inputs['Color'])
    nt.links.new(nm.outputs['Normal'], bs.inputs['Normal'])

feitos = {}
pivos = {'chassi': Vector(), 'torre': jogo(0, CFG['teto'] + .012, CFG['zt']),
         'arma_d': jogo(0, CFG['eixo'], CFG['zt']), 'canos': jogo(0, CFG['eixo'], .17)}
pais = {'arma_d': 'torre', 'canos': 'arma_d'}
for i, no in enumerate(NOMES):
    sel = parte == i
    idx, faces = np.unique(FW[sel], return_inverse=True)
    faces = faces.reshape(-1, 3)
    co = np.c_[-W[idx, 0], W[idx, 2] - CZ, W[idx, 1] - ymin] * ESC
    if no.startswith('roda'):
        c = (co.min(0) + co.max(0)) / 2
        pivos[no] = Vector((c[0], c[1], (co.max(0)[2] - co.min(0)[2]) / 2))
    p = np.array(pivos[no])
    uv = UV[F[sel]].copy()
    uv[:, :, 1] = 1 - uv[:, :, 1]
    alta = malha(no + '_alta', co - p, faces, uv)
    baixa = alta.copy()
    baixa.data = alta.data.copy()
    baixa.name = baixa.data.name = no
    sc.collection.objects.link(baixa)
    bpy.context.view_layer.objects.active = baixa
    mod = baixa.modifiers.new('reduzir', 'DECIMATE')
    mod.ratio = min(1, ALVO[i] / len(faces))
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    baixa.select_set(True)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
    baixa.select_set(False)
    assar(alta, baixa)
    bpy.data.objects.remove(alta, do_unlink=True)
    baixa.location = pivos[no]
    feitos[no] = baixa
    if no in pais:
        baixa.parent = feitos[pais[no]]
        baixa.location = pivos[no] - pivos[pais[no]]
    lo, hi = co.min(0) - p, co.max(0) - p
    print('PECA', no, len(faces), '->', len(baixa.data.polygons), 'pivo', [round(v, 3) for v in pivos[no]],
          'min', lo.round(3).tolist(), 'max', hi.round(3).tolist(), flush=True)
fechar()
for o in feitos.values():
    o.data.materials.clear()
    o.data.materials.append(mat)
bpy.ops.export_scene.gltf(filepath=str(saida), export_format='GLB', export_yup=True, export_image_format='AUTO',
                          export_apply=False, export_tangents=True)
