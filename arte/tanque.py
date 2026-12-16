# Converte o tanque do dono (arte/tank_d3.blend, uma malha so) para o jogo: separa torre, canhoes e rodas,
# troca a esteira fixa por elos que correm e exporta jogo/modelos/tanque.glb.
# Uso: blender --background --disable-autoexec --python arte/tanque.py
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

AQUI = os.path.dirname(os.path.abspath(__file__))
S = 6.6            # unidades do modelo -> metros
CHAO = 0.322       # fundo da esteira no modelo
bpy.ops.wm.open_mainfile(filepath=os.path.join(AQUI, "tank_d3.blend"), use_scripts=False)
corpo = [o for o in bpy.data.objects if o.type == "MESH"][0]
for o in list(bpy.data.objects):
    if o != corpo:
        bpy.data.objects.remove(o)
corpo.data.transform(corpo.matrix_world)
corpo.matrix_world = Matrix()
for im in bpy.data.images:
    if im.size[0] > 2048:
        im.scale(2048, 2048)
        im.pack()

# caminho do meio da esteira no modelo (x para a frente, z para cima)
CAMINHO = [(-0.24, -0.311), (0.22, -0.311), (0.30, -0.300), (0.37, -0.271), (0.41, -0.236), (0.427, -0.190),
           (0.422, -0.140), (0.39, -0.105), (0.34, -0.095), (-0.36, -0.095), (-0.41, -0.105), (-0.441, -0.150),
           (-0.441, -0.198), (-0.41, -0.245), (-0.36, -0.279), (-0.30, -0.302)]
MEIO = [(x, -0.238) for x in (-0.240, -0.087, 0.065, 0.217)]
PONTAS = [(-0.362, -0.180), (0.343, -0.180)]

def dist_caminho(x, z):
    d = 9.0
    for i, a in enumerate(CAMINHO):
        b = CAMINHO[(i + 1) % len(CAMINHO)]
        ab = (b[0] - a[0], b[1] - a[1])
        t = max(0.0, min(1.0, ((x - a[0]) * ab[0] + (z - a[1]) * ab[1]) / (ab[0] ** 2 + ab[1] ** 2)))
        d = min(d, math.hypot(x - a[0] - ab[0] * t, z - a[1] - ab[1] * t))
    return d

def classe(c):
    x, y, z = c
    ay, lado = abs(y), ("e" if y > 0 else "d")  # +y do modelo = esquerda (o carro olha para +x)
    if ay > 0.183 and z < -0.06:
        for i, (wx, wz) in enumerate(MEIO):
            if math.hypot(x - wx, z - wz) < 0.0605 and z < -0.186:
                return "roda_%s%d" % (lado, i)
        for i, (wx, wz) in enumerate(PONTAS):
            if math.hypot(x - wx, z - wz) < 0.069 and z < -0.11 and ay < 0.322:
                return "roda_%s%d" % (lado, 4 + i)
        if dist_caminho(x, z) < 0.019 and (z < -0.192 or (abs(x) > 0.34 and ay < 0.322)):
            return "fora"  # a esteira fixa: no lugar dela entram os elos
    # o cano esquerdo avanca mais para dentro que o direito: a metade de dentro dos aneis tambem e da arma
    if (z > 0.098 and ay > 0.163 and x > -0.2) or (z > 0.19 and y > 0.135 and x > 0.075):
        return "arma_" + lado
    # rente ao conves e longe do eixo sao pontas do proprio conves: girando junto, viravam farpas
    if z > 0.0535 and math.hypot(x - CX, y) < (0.152 if z < 0.072 else 0.178):
        return "torre"
    return "chassi"

topo = [v.co for v in corpo.data.vertices if v.co.z > 0.305]
CX = (min(v.x for v in topo) + max(v.x for v in topo)) / 2  # eixo da torre
grupos = {}
for p in corpo.data.polygons:
    grupos.setdefault(classe(p.center), []).append(p.index)

def parte(nome, faces):
    o = corpo.copy()
    o.data = corpo.data.copy()
    bpy.context.collection.objects.link(o)
    o.name = o.data.name = nome
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    fica = set(faces)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in fica], context="FACES")
    bm.to_mesh(o.data)
    bm.free()
    return o

pecas = {n: parte(n, f) for n, f in grupos.items() if n != "fora"}

def cor(nome, rgb, metal, rug):
    m = bpy.data.materials.new(nome)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in (int(rgb[i:i + 2], 16) / 255 for i in (0, 2, 4))]
    b.inputs["Base Color"].default_value = (*lin, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rug
    return m

borracha = cor("tank_borracha", "1b1d21", 0.0, 0.85)
ferro = cor("tank_ferro", "4a5058", 0.7, 0.42)

def solido(nome, mat, caixas=(), cilindros=()):
    bm = bmesh.new()
    for tam, pos in caixas:
        r = bmesh.ops.create_cube(bm, size=1)["verts"]
        bmesh.ops.scale(bm, vec=tam, verts=r)
        bmesh.ops.translate(bm, vec=pos, verts=r)
    for raio, comp, pos, eixo in cilindros:
        r = bmesh.ops.create_cone(bm, cap_ends=True, segments=20, radius1=raio, radius2=raio, depth=comp)["verts"]
        if eixo == "Y":
            bmesh.ops.rotate(bm, matrix=Matrix.Rotation(math.pi / 2, 3, "X"), verts=r)
        bmesh.ops.translate(bm, vec=pos, verts=r)
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.calc_face_angle(0) > 0.8], offset=0.0025, segments=1, affect="EDGES", profile=0.5)
    me = bpy.data.meshes.new(nome)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(nome, me)
    bpy.context.collection.objects.link(o)
    return o

def juntar(alvo, extra):
    bpy.ops.object.select_all(action="DESELECT")
    extra.select_set(True)
    alvo.select_set(True)
    bpy.context.view_layer.objects.active = alvo
    bpy.ops.object.join()

# fundo das rodas e da torre: tampa o que ficava colado na malha unica
for i, (wx, wz) in enumerate(MEIO + PONTAS):
    for lado, s in (("e", 1), ("d", -1)):
        r = 0.053 if i < 4 else 0.060
        juntar(pecas["roda_%s%d" % (lado, i)], solido("fundo", borracha, cilindros=[(r, 0.05, (wx, s * 0.245, wz), "Y")]))
juntar(pecas["chassi"], solido("poco", borracha, cilindros=[(0.105, 0.012, (CX, 0, 0.048), "Z")]))

# elo: comprimento na frente/tras, lado de fora para baixo, com dois guias nas bordas
elo = solido("elo", borracha, caixas=[((0.033, 0.132, 0.017), (0, 0, 0))])
juntar(elo, solido("sapata", ferro, caixas=[((0.018, 0.092, 0.008), (0, 0, -0.0105)),
    ((0.026, 0.012, 0.022), (0, 0.064, 0.004)), ((0.026, 0.012, 0.022), (0, -0.064, 0.004))]))

# do modelo para o jogo: frente em +Y no Blender (vira -Z no Godot), chao em z=0, metros
GIRA = Matrix.Scale(S, 4) @ Matrix.Rotation(math.pi / 2, 4, "Z") @ Matrix.Translation((0, 0, CHAO))
SEM_CHAO = Matrix.Scale(S, 4) @ Matrix.Rotation(math.pi / 2, 4, "Z")
elo.data.transform(SEM_CHAO)

def origem(o, ponto):
    p = GIRA @ Vector(ponto)
    o.data.transform(Matrix.Translation(-p) @ GIRA)
    o.location = p

bpy.data.objects.remove(corpo)
origem(pecas["chassi"], (0, 0, -CHAO))
for i, (wx, wz) in enumerate(MEIO + PONTAS):
    for lado, s in (("e", 1), ("d", -1)):
        origem(pecas["roda_%s%d" % (lado, i)], (wx, s * 0.253, wz))
origem(pecas["torre"], (CX, 0, 0.0535))
for lado, s in (("e", 1), ("d", -1)):
    origem(pecas["arma_" + lado], (CX + 0.02, s * 0.215, 0.243))
bpy.context.view_layer.update()
for n in ("arma_e", "arma_d"):
    a = pecas[n]
    a.parent = pecas["torre"]
    a.matrix_parent_inverse = pecas["torre"].matrix_world.inverted()

# medidas que o carro.gd usa, ja nas coordenadas do Godot (x, cima, tras)
g = lambda v: (round(v.x, 2), round(v.z, 2), round(-v.y, 2))
bpy.context.view_layer.update()
torre = pecas["torre"].location
for n in ("arma_e", "arma_d"):
    vs = [pecas[n].matrix_world @ v.co for v in pecas[n].data.vertices]
    frente = max(v.y for v in vs)
    boca = [v for v in vs if v.y > frente - 0.05]
    centro = sum(boca, Vector()) / len(boca)
    print("BOCA", n, g(Vector((centro.x, frente, centro.z)) - torre))
vs = [pecas["chassi"].matrix_world @ v.co for v in pecas["chassi"].data.vertices]
canos = [v for v in vs if v.y < -0.3 * S and v.z > (0.1 + CHAO) * S]
for s in (-1, 1):
    lado = [v for v in canos if v.x * s > 0]
    alto = max(v.z for v in lado)
    ponta = [v for v in lado if v.z > alto - 0.04]
    print("ESCAPE", g(sum(ponta, Vector()) / len(ponta)))
print("CAMINHO", [(round(x * S, 3), round((z + CHAO) * S, 3)) for x, z in CAMINHO])
print("TRIS", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.context.scene.objects if o.type == "MESH"})
bpy.ops.export_scene.gltf(filepath=os.path.join(AQUI, "..", "jogo", "modelos", "tanque.glb"), export_format="GLB",
    export_apply=True, export_image_format="AUTO")
