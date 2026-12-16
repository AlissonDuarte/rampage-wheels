# Converte o Buggy, o Phantom e o Razor do dono (arte/buggy_3d.glb, phantom_3d.glb e razor_3d.glb) para o jogo:
# separa rodas, torre e armas (o modelo ja vem em pecas soltas) e exporta carro, interceptador e razor.glb.
# Uso: blender --background --disable-autoexec --python arte/modelos_dono.py
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

AQUI = os.path.dirname(os.path.abspath(__file__))
g = lambda v: (round(v.x, 2), round(v.z, 2), round(-v.y, 2))  # Blender -> Godot (x, cima, tras)


def abrir(arquivo, nome):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(AQUI, arquivo))
    corpo = [o for o in bpy.data.objects if o.type == "MESH"][0]
    corpo.data.transform(corpo.matrix_world)
    corpo.parent = None
    corpo.matrix_world = Matrix()
    for o in list(bpy.data.objects):
        if o != corpo:
            bpy.data.objects.remove(o)
    for im in bpy.data.images:
        if im.size[0] > 2048:
            im.scale(2048, 2048)
            im.pack()
        im.name = nome + "_cor"
    for m in bpy.data.materials:
        m.name = "dono_" + nome
    return corpo


def pecas_soltas(me):
    """Grupos de faces ligadas pela posicao dos vertices (sem soldar a malha)."""
    pai = {}

    def acha(a):
        while pai.setdefault(a, a) != a:
            pai[a] = pai[pai[a]]
            a = pai[a]
        return a

    chaves = [tuple(round(c, 5) for c in v.co) for v in me.vertices]
    for p in me.polygons:
        for v in p.vertices[1:]:
            pai[acha(chaves[v])] = acha(chaves[p.vertices[0]])
    grupos = {}
    for p in me.polygons:
        grupos.setdefault(acha(chaves[p.vertices[0]]), []).append(p.index)
    saida = []
    for faces in grupos.values():
        cs = [me.vertices[v].co for f in faces for v in me.polygons[f].vertices]
        mn = Vector([min(c[i] for c in cs) for i in range(3)])
        mx = Vector([max(c[i] for c in cs) for i in range(3)])
        saida.append((faces, mn, mx))
    return saida


def parte(corpo, nome, faces):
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


def montar(arquivo, nome, destino, escala, classe, origens, filhos):
    corpo = abrir(arquivo, nome)
    grupos = {}
    for faces, mn, mx in pecas_soltas(corpo.data):
        for f in faces:
            grupos.setdefault(classe(mn, mx, corpo.data.polygons[f].center), []).append(f)
    pecas = {n: parte(corpo, n, f) for n, f in grupos.items()}
    bpy.data.objects.remove(corpo)
    # frente do modelo e -Y; no jogo e +Y no Blender (vira -Z no Godot)
    gira = Matrix.Scale(escala, 4) @ Matrix.Rotation(math.pi, 4, "Z")
    for n, o in pecas.items():
        if n.startswith("roda_"):
            cs = [v.co for v in o.data.vertices]
            p = gira @ Vector([(min(c[i] for c in cs) + max(c[i] for c in cs)) / 2 for i in range(3)])
        else:
            p = gira @ Vector(origens.get(n, (0, 0, 0)))
        o.data.transform(Matrix.Translation(-p) @ gira)
        o.location = p
    bpy.context.view_layer.update()
    for filho, pai in filhos:
        pecas[filho].parent = pecas[pai]
        pecas[filho].matrix_parent_inverse = pecas[pai].matrix_world.inverted()
        bpy.context.view_layer.update()
    print("==", nome, "TRIS", {n: sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in pecas.items()})
    for n, o in pecas.items():
        cs = [o.matrix_world @ v.co for v in o.data.vertices]
        mn = Vector([min(c[i] for c in cs) for i in range(3)])
        mx = Vector([max(c[i] for c in cs) for i in range(3)])
        print("PECA", n, "origem", g(o.matrix_world.translation), "min", g(mn), "max", g(mx))
    bpy.ops.export_scene.gltf(filepath=os.path.join(AQUI, "..", "jogo", "modelos", destino), export_format="GLB",
        export_apply=True, export_image_format="AUTO")
    return pecas


def roda(c):
    return "roda_%s%s" % ("f" if c.y < 0 else "t", "d" if c.x < 0 else "e")


def buggy(mn, mx, face):
    if max(abs(mn.x), abs(mx.x)) > 0.34:
        return roda((mn + mx) / 2)
    if mn.z >= 0.512:  # tudo acima do santoantonio: a torre e os dois lanca-foguetes
        if abs(face.x) > 0.048:
            return "arma_e" if face.x > 0 else "arma_d"
        return "torre"
    return "chassi"


def phantom(mn, mx, face):
    c = (mn + mx) / 2
    if mx.z < 0.2 and abs(c.x) > 0.17 and (-0.31 < c.y < -0.11 or 0.18 < c.y < 0.38):
        return roda(c)
    if mn.z >= 0.37:  # metralhadora giratoria no teto
        if mn.x > -0.042 and mx.x < 0.03 and mn.y < -0.02:
            return "canos"
        return "torre" if mx.z <= 0.406 else "arma_d"
    return "chassi"


def razor(mn, mx, face):
    c = (mn + mx) / 2
    if max(abs(mn.x), abs(mx.x)) > 0.29 and mx.z < 0.22:
        return roda(c)
    if mn.z >= 0.335 and mx.y < 0.3:  # os dois lanca-chamas no teto
        if mx.z <= 0.4:
            return "torre"
        return "arma_e" if face.x > 0 else "arma_d"
    return "chassi"


b = montar("buggy_3d.glb", "buggy", "carro.glb", 3.7, buggy,
    {"torre": (0, 0.051, 0.513), "arma_e": (0.1, 0.06, 0.625), "arma_d": (-0.1, 0.06, 0.625)},
    [("arma_e", "torre"), ("arma_d", "torre")])
p = montar("phantom_3d.glb", "phantom", "interceptador.glb", 5.4, phantom,
    {"torre": (-0.0055, 0.124, 0.373), "arma_d": (-0.0055, 0.124, 0.4735), "canos": (-0.006, -0.03, 0.4735)},
    [("arma_d", "torre"), ("canos", "arma_d")])
r = montar("razor_3d.glb", "razor", "razor.glb", 5.4, razor,
    {"torre": (-0.003, 0.15, 0.34), "arma_e": (0.052, 0.12, 0.41), "arma_d": (-0.052, 0.12, 0.41)},
    [("arma_e", "torre"), ("arma_d", "torre")])
for n in ("arma_e", "arma_d"):
    vs = [r[n].matrix_world @ v.co for v in r[n].data.vertices]
    frente = max(v.y for v in vs)
    ponta = [v for v in vs if v.y > frente - 0.04]
    c = sum(ponta, Vector()) / len(ponta)
    print("BOCA", n, g(Vector((c.x, frente, c.z)) - r["torre"].matrix_world.translation))
vs = [r["chassi"].matrix_world @ v.co for v in r["chassi"].data.vertices]
for s in (-1, 1):  # canos de escape laterais: a ponta mais alta de tras
    cano = [v for v in vs if 0.9 < v.x * s < 1.3 and v.z > 1.8 and -2.0 < v.y < 0.0]
    if cano:
        tras = min(v.y for v in cano)
        p = [v for v in cano if v.y < tras + 0.08]
        print("ESCAPE", g(sum(p, Vector()) / len(p)))
