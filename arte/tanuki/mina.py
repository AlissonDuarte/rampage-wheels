"""blender -b --python-exit-code 1 -P mina.py -- <saida.glb>
Mina terrestre low poly do Tanuki: disco baixo amarelo-mostarda com riscos brancos de desgaste, tampa
vermelha em dois degraus e uma alca de metal por cima. Textura propria (atlas 256x256 gerado aqui):
esquerda = mostarda gasto, canto de cima a direita = vermelho, embaixo a direita = metal."""
import bpy, bmesh, math, sys
import numpy as np
saida = sys.argv[sys.argv.index('--') + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
rng = np.random.default_rng(7)

# ---------------------------------------------------------------- textura
N = 256
tex = np.zeros((N, N, 4), np.float32)
tex[..., 3] = 1
mostarda = np.array([.56, .47, .15])
y, x = np.mgrid[0:N, 0:N] / N
ruido = rng.normal(0, .025, (N, N))
tex[..., :3] = mostarda * (1 + ruido[..., None])
# riscos e lascas brancas so na metade esquerda (a lataria)
for _ in range(70):
    cx, cy = rng.uniform(0, .5), rng.uniform(0, 1)
    ang = rng.uniform(-.5, .5) + (math.pi / 2 if rng.random() < .55 else 0)
    comp, larg = rng.uniform(.01, .07), rng.uniform(.002, .007)
    dx, dy = x - cx, y - cy
    ao_longo = dx * math.cos(ang) + dy * math.sin(ang)
    lado = -dx * math.sin(ang) + dy * math.cos(ang)
    m = (np.abs(ao_longo) < comp) & (np.abs(lado) < larg * (1 - np.abs(ao_longo) / comp + .2)) & (x < .5)
    tex[m, :3] = np.array([.86, .84, .76]) * rng.uniform(.9, 1.05)
# tampa vermelha (cima a direita) com sujeira leve
q = (x >= .5) & (y >= .5)
tex[q, :3] = np.array([.72, .16, .13]) * (1 + ruido[q, None] * 1.5)
# metal (embaixo a direita)
q = (x >= .5) & (y < .5)
tex[q, :3] = np.array([.55, .55, .52]) * (1 + ruido[q, None] * 2)
img = bpy.data.images.new('mina_cor', N, N, alpha=False)
img.pixels.foreach_set(np.clip(tex, 0, 1).ravel())
img.pack()

# ---------------------------------------------------------------- malha
bm = bmesh.new()
uv = bm.loops.layers.uv.new('UVMap')
LADOS = 18

def anel(r, h):
    return [bm.verts.new((r * math.cos(2 * math.pi * i / LADOS), r * math.sin(2 * math.pi * i / LADOS), h)) for i in range(LADOS)]

def faixa(a, b, v0, v1, u0=0.0, u1=.5):
    """costura dois aneis; a textura corre em u (volta) e v (altura) dentro do retangulo dado"""
    for i in range(LADOS):
        j = (i + 1) % LADOS
        f = bm.faces.new((a[i], a[j], b[j], b[i]))
        ua, ub = u0 + (u1 - u0) * i / LADOS, u0 + (u1 - u0) * (i + 1) / LADOS
        for lp, c in zip(f.loops, ((ua, v0), (ub, v0), (ub, v1), (ua, v1))):
            lp[uv].uv = c

def tampa(r_anel, h, centro_uv, raio_uv):
    c = bm.verts.new((0, 0, h))
    for i in range(LADOS):
        j = (i + 1) % LADOS
        f = bm.faces.new((r_anel[i], r_anel[j], c))
        for lp, k in zip(f.loops, (i, j, None)):
            if k is None:
                lp[uv].uv = centro_uv
            else:
                a = 2 * math.pi * k / LADOS
                lp[uv].uv = (centro_uv[0] + raio_uv * math.cos(a), centro_uv[1] + raio_uv * math.sin(a))

R, H = .46, .17 # disco: 92 cm, baixo (lido de longe no celular)
base = anel(R * .93, 0)
lado = anel(R, .03)
ombro = anel(R, H * .78)
topo = anel(R * .9, H)
faixa(base, lado, 0, .08)
faixa(lado, ombro, .08, .62)
faixa(ombro, topo, .62, .72)
miolo = anel(R * .42, H)
faixa(topo, miolo, .72, 1.0)
# tampa vermelha em dois degraus
d1a = anel(.2, H)
d1b = anel(.2, H + .045)
d1c = anel(.15, H + .045)
d2a = anel(.13, H + .045)
d2b = anel(.13, H + .09)
faixa(miolo, d1a, .5, .55, .5, 1.0)
faixa(d1a, d1b, .55, .62, .5, 1.0)
faixa(d1b, d1c, .62, .66, .5, 1.0)
faixa(d1c, d2a, .66, .68, .5, 1.0)
faixa(d2a, d2b, .68, .74, .5, 1.0)
tampa(d2b, H + .09, (.75, .87), .1)
# alca de metal: arco baixo de 6 segmentos por cima da tampa
pontos = []
for k in range(7):
    a = math.pi * k / 6
    pontos.append((.11 * math.cos(a), 0.02, H + .09 + .05 * math.sin(a)))
esp = .012
for k in range(6):
    p, q2 = pontos[k], pontos[k + 1]
    vs = [bm.verts.new((p[0], p[1] - esp, p[2])), bm.verts.new((q2[0], q2[1] - esp, q2[2])),
          bm.verts.new((q2[0], q2[1] + esp, q2[2] + esp)), bm.verts.new((p[0], p[1] + esp, p[2] + esp))]
    f = bm.faces.new(vs)
    for lp, c in zip(f.loops, ((.55, .1), (.95, .1), (.95, .4), (.55, .4))):
        lp[uv].uv = c
bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
bm.normal_update()
me = bpy.data.meshes.new('mina')
bm.to_mesh(me)
bm.free()
me.polygons.foreach_set('use_smooth', [False] * len(me.polygons))
o = bpy.data.objects.new('mina', me)
bpy.context.scene.collection.objects.link(o)
bpy.context.view_layer.objects.active = o
o.select_set(True)
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
mat = bpy.data.materials.new('mina')
nt = mat.node_tree
t = nt.nodes.new('ShaderNodeTexImage')
t.image = img
bs = nt.nodes['Principled BSDF']
nt.links.new(t.outputs['Color'], bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value = .72
bs.inputs['Metallic'].default_value = .05
me.materials.append(mat)
print('MINA tris', sum(len(p.vertices) - 2 for p in me.polygons), flush=True)
bpy.ops.export_scene.gltf(filepath=saida, export_format='GLB', export_yup=True, export_image_format='AUTO')
