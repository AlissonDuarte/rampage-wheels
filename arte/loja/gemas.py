"""Arte dos pacotes de gemas (jogo/menu/loja/gemas_1..6.png e gemas_oferta.png), modelada e renderizada no Blender.
Uso: blender -b --factory-startup -P arte/loja/gemas.py -- [nomes]   depois: python arte/loja/gemas_brilho.py"""
import bpy
import math
import os
import random
import sys
from mathutils import Euler, Matrix, Vector

SAIDA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "bruto")
AZUIS = ["74d2fa", "c2f1ff", "a2e6ff", "52baf0", "2a93dd", "1c7fce", "3fa9ea", "125da8", "1a6fbf"]


def cor(h, a=1.0):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [a]


def material(nome, base, rug=0.5, metal=0.0, emite=0.0, relevo=0.0, escala=8.0, veio=None):
    m = bpy.data.materials.new(nome)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    p = n["Principled BSDF"]
    p.inputs["Base Color"].default_value = cor(base)
    p.inputs["Roughness"].default_value = rug
    p.inputs["Metallic"].default_value = metal
    if emite:
        p.inputs["Emission Color"].default_value = cor(base)
        p.inputs["Emission Strength"].default_value = emite
    if relevo:
        co = n.new("ShaderNodeTexCoord")
        mp = n.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = veio or (1, 1, 1)
        t = n.new("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value = escala
        t.inputs["Detail"].default_value = 6
        b = n.new("ShaderNodeBump")
        b.inputs["Strength"].default_value = relevo
        b.inputs["Distance"].default_value = 0.05
        r = n.new("ShaderNodeMix")
        r.data_type = "RGBA"
        r.inputs[6].default_value = [x * 0.45 for x in cor(base)[:3]] + [1]
        r.inputs[7].default_value = [min(x * 1.5, 1) for x in cor(base)[:3]] + [1]
        l.new(co.outputs["Object"], mp.inputs[0])
        l.new(mp.outputs[0], t.inputs["Vector"])
        l.new(t.outputs[0], b.inputs["Height"])
        l.new(t.outputs[0], r.inputs[0])
        l.new(r.outputs[2], p.inputs["Base Color"])
        l.new(b.outputs[0], p.inputs["Normal"])
    return m


def objeto(nome, verts, faces, mats, lisa=False):
    me = bpy.data.meshes.new(nome)
    me.from_pydata(verts, [], faces)
    for m in (mats if isinstance(mats, list) else [mats]):
        me.materials.append(m)
    me.polygons.foreach_set("use_smooth", [lisa] * len(me.polygons))
    o = bpy.data.objects.new(nome, me)
    bpy.context.collection.objects.link(o)
    return o


def malha_gema(k):
    """Lapidacao de 8 lados: mesa, coroa e ponta, na proporcao do icone da gema do jogo."""
    v = [(0.52 * math.cos(math.pi * (i + 0.5) / 4), 0.52 * math.sin(math.pi * (i + 0.5) / 4), 0.56) for i in range(8)]
    v += [(math.cos(math.pi * i / 4), math.sin(math.pi * i / 4), 0) for i in range(8)]
    v += [(0, 0, -1.3)]
    f = [tuple(range(8))]
    for i in range(8):
        j = (i + 1) % 8
        f += [(i, 8 + i, 8 + j), (i, 8 + j, j), (8 + i, 16, 8 + j)]
    # normais para fora
    o = objeto("gema%d" % k, v, f, MAT_GEMA)
    me = o.data
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    r = random.Random(k)
    for q in me.polygons:
        z = q.normal.z
        q.material_index = r.choice([1, 2, 1]) if len(q.vertices) == 8 else (r.choice([0, 2, 3, 6]) if z > 0 else r.choice([4, 5, 6, 7, 8, 5]))
    bpy.data.objects.remove(o)
    return me


def gema(p, t, rot=(0, 0, 0)):
    o = bpy.data.objects.new("g", random.choice(GEMAS))
    o.location, o.scale, o.rotation_euler = p, (t, t, t), rot
    bpy.context.collection.objects.link(o)
    return o


def solta(p, t):
    """Gema deitada no chao, apoiada na ponta e na borda."""
    a = random.uniform(0, 6.28)
    q = Matrix.Rotation(a, 3, "Z") @ Matrix.Rotation(math.radians(random.uniform(48, 60)), 3, "X")
    baixo = min((q @ v.co).z for v in GEMAS[0].vertices) * t
    gema((p[0], p[1], p[2] - baixo), t, q.to_euler())


def monte(o, rx, ry, h, t, passo=1.25, expo=1.25, frente=True):
    """Monte de gemas sobre um morro escuro de raio rx, ry e altura h."""
    def alt(r):
        return h * max(1 - r ** expo, 0)
    vs, fs, N, M = [], [], 40, 12
    for i in range(M + 1):
        for j in range(N):
            r = i / M
            a = 2 * math.pi * j / N
            vs.append((o[0] + rx * r * math.cos(a), o[1] + ry * r * math.sin(a), o[2] + alt(r) - t * 0.35))
    for i in range(M):
        for j in range(N):
            k = (j + 1) % N
            fs.append((i * N + j, (i + 1) * N + j, (i + 1) * N + k, i * N + k))
    objeto("morro", vs, fs, MAT_FUNDO)
    pts = []
    for _ in range(6000):
        a, r = random.uniform(0, 6.283), math.sqrt(random.random())
        if frente and math.sin(a) * r > 0.45:
            continue
        p = Vector((o[0] + rx * r * math.cos(a), o[1] + ry * r * math.sin(a), o[2] + alt(r)))
        if all((p - q).length > t * passo for q in pts):
            pts.append(p)
    for p in pts:
        k = t * random.uniform(0.85, 1.2)
        gema(p + Vector((0, 0, k * 0.1)), k, (random.uniform(-0.2, 1.05), random.uniform(-0.6, 0.6), random.uniform(0, 6.28)))


def caixa(p, t, mat, bisel=0.03, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=p, rotation=rot)
    o = bpy.context.object
    o.scale = t
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    b = o.modifiers.new("b", "BEVEL")
    b.width, b.segments = bisel, 2
    o.data.materials.append(mat)
    return o


def cilindro(p, r, h, mat, rot=(0, 0, 0), lados=32):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, location=p, rotation=rot, vertices=lados)
    o = bpy.context.object
    b = o.modifiers.new("b", "BEVEL")
    b.width, b.segments, b.limit_method = 0.02, 2, "ANGLE"
    o.data.materials.append(mat)
    return o


def junta(objs, p, rot):
    """Gira as pecas em volta de p."""
    e = bpy.data.objects.new("eixo", None)
    bpy.context.collection.objects.link(e)
    e.location = p
    bpy.context.view_layer.update()
    for o in objs:
        o.parent = e
        o.matrix_parent_inverse = e.matrix_world.inverted()
    e.rotation_euler = rot
    return e


# ---------------------------------------------------------------- cenas
def uma():
    gema((0, 0, 1.36), 1.0, (0.36, 0.0, 0.2))


def punhado():
    for p, t in [((-0.95, 0.35, 0), 0.62), ((0.95, 0.3, 0), 0.66), ((0, 0.75, 0), 0.7), ((-0.55, -0.5, 0), 0.6), ((0.6, -0.55, 0), 0.58), ((-1.6, -0.35, 0), 0.4), ((1.6, -0.45, 0), 0.42)]:
        solta(p, t)
    gema((0.02, 0.05, 1.18), 0.74, (0.42, 0.1, 0.3))


def saco():
    couro = material("couro", "9a6a3c", 0.75, 0, 0, 0.55, 5.0)
    corda = material("corda", "d9b26a", 0.7, 0, 0, 0.6, 30.0)
    perfil = [(0.0, 0.0), (0.75, 0.0), (1.12, 0.18), (1.28, 0.6), (1.22, 1.05), (0.98, 1.45), (0.74, 1.68), (0.76, 1.82), (1.02, 2.12), (1.18, 2.26), (1.12, 2.28), (0.8, 2.0), (0.5, 1.7)]
    vs, fs, N = [], [], 72
    for i, (r, z) in enumerate(perfil):
        for j in range(N):
            a = 2 * math.pi * j / N
            dobra = 0.055 * math.sin(a * 11 + 0.6 * math.sin(a * 3)) * (1.0 if 4 <= i else 0.35)
            onda = 0.05 * math.sin(a * 4 + 1) if i in (8, 9, 10) else 0
            q = r * (1 + dobra)
            vs.append((q * math.cos(a), q * math.sin(a), z + onda))
    for i in range(len(perfil) - 1):
        for j in range(N):
            k = (j + 1) % N
            fs.append((i * N + j, i * N + k, (i + 1) * N + k, (i + 1) * N + j))
    s = objeto("saco", vs, fs, couro, True)
    m = s.modifiers.new("s", "SUBSURF")
    m.levels = m.render_levels = 2
    for z in (1.70, 1.78):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.79, minor_radius=0.055, location=(0, 0, z), major_segments=64)
        bpy.context.object.data.materials.append(corda)
    for x in (-0.16, 0.14):
        cilindro((x, -0.86, 1.52), 0.045, 0.42, corda, (0.15, x * 1.6, 0))
    monte((0, 0, 2.12), 0.76, 0.76, 0.72, 0.27, 1.08)
    for p, t in [((-1.55, -0.55, 0), 0.42), ((1.5, -0.6, 0), 0.46), ((-0.75, -1.4, 0), 0.4), ((0.7, -1.5, 0), 0.36), ((1.95, 0.1, 0), 0.32)]:
        solta(p, t)


def bau(gemas=True):
    madeira = material("madeira", "8a5228", 0.6, 0, 0, 0.6, 3.0, (0.6, 6, 6))
    ferro = material("ferro", "39424d", 0.38, 0.9, 0, 0.15, 6.0)
    ouro = material("ouro", "f0b23c", 0.25, 1.0, 0.12)
    escuro = material("escuro", "1a120c", 0.9)
    L, P, H = 3.0, 1.7, 1.15
    for i in range(3): # tabuas
        z = H * (i + 0.5) / 3
        caixa((0, -P / 2, z), (L, 0.12, H / 3 - 0.015), madeira)
        for s in (-1, 1):
            caixa((s * L / 2, 0, z), (0.12, P, H / 3 - 0.015), madeira)
    caixa((0, P / 2, H / 2), (L, 0.12, H), madeira)
    caixa((0, 0, H * 0.45), (L - 0.1, P - 0.1, 0.1), escuro)
    for x in (-L / 2, -0.62, 0.62, L / 2):
        caixa((x, -P / 2 - 0.05, H / 2), (0.2, 0.12, H + 0.04), ferro)
        for z in (0.2, H - 0.2):
            cilindro((x, -P / 2 - 0.13, z), 0.05, 0.05, ouro, (math.pi / 2, 0, 0), 12)
    for z in (0.05, H - 0.02):
        caixa((0, -P / 2 - 0.04, z), (L + 0.2, 0.14, 0.1), ouro)
        for s in (-1, 1):
            caixa((s * (L / 2 + 0.03), 0, z), (0.14, P + 0.1, 0.1), ouro)
    caixa((0, -P / 2 - 0.13, H - 0.2), (0.5, 0.12, 0.5), ouro, 0.06)
    cilindro((0, -P / 2 - 0.2, H - 0.16), 0.075, 0.04, escuro, (math.pi / 2, 0, 0), 20)
    caixa((0, -P / 2 - 0.2, H - 0.29), (0.05, 0.04, 0.16), escuro, 0.01)
    # tampa em meia cana, aberta para tras
    tampa = []
    n = 7
    for i in range(n):
        a = math.pi * (i + 0.5) / n
        y, z = -P / 2 * math.cos(a), 0.62 * math.sin(a)
        tampa.append(caixa((0, y, H + z), (L, 0.44, 0.1), madeira, 0.03, (math.atan2(0.62 * math.cos(a), P / 2 * math.sin(a)), 0, 0)))
        for x in (-L / 2, -0.62, 0.62, L / 2):
            tampa.append(caixa((x, y * 1.04, H + z * 1.07), (0.2, 0.46, 0.12), ferro, 0.02, (math.atan2(0.62 * math.cos(a), P / 2 * math.sin(a)), 0, 0)))
    tampa.append(caixa((0, -P / 2 - 0.04, H + 0.05), (L + 0.2, 0.14, 0.12), ouro))
    junta(tampa, (0, P / 2, H), (math.radians(-104), 0, 0))
    if gemas:
        monte((0, -0.02, H - 0.12), 1.42, 0.78, 0.85, 0.34, 1.12)
        for p, t in [((-1.75, -1.25, 0), 0.42), ((-0.95, -1.55, 0), 0.36), ((1.0, -1.55, 0), 0.44), ((1.85, -1.2, 0), 0.38), ((0.1, -1.7, 0), 0.32)]:
            solta(p, t)


def cofre():
    aco = material("aco", "5b6a79", 0.36, 0.85, 0, 0.12, 5.0)
    claro = material("claro", "9fb0c0", 0.28, 0.95)
    ouro = material("ouro", "f0b23c", 0.25, 1.0, 0.12)
    escuro = material("escuro", "10161d", 0.8)
    L, P, H, e = 2.9, 2.0, 2.7, 0.22
    caixa((0, P / 2 - e / 2, H / 2 + 0.12), (L, e, H), escuro)
    for s in (-1, 1):
        caixa((s * (L - e) / 2, 0, H / 2 + 0.12), (e, P, H), aco, 0.05)
        caixa((0, 0, H / 2 + 0.12 + s * (H - e) / 2), (L, P, e), aco, 0.05)
        for t in (-1, 1):
            caixa((s * L / 2, -P / 2, 0.12 + H / 2 + t * H / 2), (0.44, 0.3, 0.44), ouro, 0.06)
            caixa((s * (L / 2 - 0.3), t * 0.6, 0.06), (0.4, 0.4, 0.14), claro)
    caixa((0, -P / 2 - 0.03, H + 0.01), (L - 0.4, 0.08, 0.1), ouro, 0.02)
    caixa((0, 0.1, 1.42), (L - 2 * e, P - 0.5, 0.08), aco)
    # porta aberta, com o volante
    pl = L - 0.12
    porta = [caixa((0, -P / 2 - 0.14, H / 2 + 0.12), (pl, 0.26, H - 0.1), aco, 0.07), caixa((0, -P / 2 + 0.02, H / 2 + 0.12), (pl - 0.5, 0.08, H - 0.6), claro, 0.04)]
    for s in (-1, 1): # filetes e pinos da tranca
        porta.append(caixa((s * (pl / 2 - 0.16), -P / 2, H / 2 + 0.12), (0.08, 0.06, H - 0.4), ouro, 0.02))
        porta.append(caixa((0, -P / 2, H / 2 + 0.12 + s * (H / 2 - 0.2)), (pl - 0.3, 0.06, 0.08), ouro, 0.02))
    for z in (0.75, 1.47, 2.2):
        porta.append(cilindro((pl / 2 + 0.05, -P / 2 - 0.12, z), 0.09, 0.3, claro, (0, math.pi / 2, 0), 16))
    y = -P / 2 + 0.18
    bpy.ops.mesh.primitive_torus_add(major_radius=0.5, minor_radius=0.07, location=(0, y, 1.47), rotation=(math.pi / 2, 0, 0))
    bpy.context.object.data.materials.append(ouro)
    porta.append(bpy.context.object)
    porta.append(cilindro((0, y + 0.02, 1.47), 0.17, 0.2, ouro, (math.pi / 2, 0, 0)))
    for i in range(3):
        porta.append(cilindro((0, y, 1.47), 0.045, 1.2, ouro, (0, math.pi * i / 3, 0), 12))
    junta(porta, (-L / 2, -P / 2, 0), (0, 0, math.radians(-122)))
    monte((0, 0.1, 1.44), 1.12, 1.0, 0.78, 0.3, 1.1)
    monte((0.1, -0.75, 0.1), 1.5, 1.5, 1.3, 0.36, 1.12)
    for p, t in [((1.75, -1.7, 0), 0.4), ((-0.9, -2.35, 0), 0.38), ((0.9, -2.35, 0), 0.42)]:
        solta(p, t)


def montanha():
    monte((0, 0.3, 0), 2.7, 1.9, 2.75, 0.42, 1.12, 1.05)
    gema((0, 0.1, 3.2), 0.95, (0.36, 0.0, 0.2))
    gema((-1.05, -0.65, 1.75), 0.72, (0.5, -0.35, 0.5))
    gema((1.1, -0.6, 1.7), 0.76, (0.45, 0.38, 0.1))
    for p, t in [((-2.6, -0.9, 0), 0.46), ((2.65, -0.9, 0), 0.48), ((-1.5, -1.85, 0), 0.4), ((1.55, -1.85, 0), 0.44)]:
        solta(p, t)


def oferta():
    monte((0, 0.2, 0), 4.3, 1.8, 1.75, 0.42, 1.12, 1.3)
    gema((-0.95, -0.3, 2.05), 1.12, (0.38, -0.2, 0.25))
    gema((1.05, -0.35, 1.95), 1.02, (0.38, 0.24, 0.1))
    gema((0.1, -1.1, 1.05), 0.8, (0.5, 0.05, 0.3))
    gema((-2.5, -0.7, 0.95), 0.66, (0.5, -0.35, 0.5))
    gema((2.55, -0.7, 0.95), 0.68, (0.45, 0.38, 0.1))
    for p, t in [((-4.0, -0.9, 0), 0.42), ((4.05, -0.8, 0), 0.44), ((-2.0, -1.85, 0), 0.38), ((2.1, -1.85, 0), 0.4)]:
        solta(p, t)


# nome: cena, alvo da camera, largura vista, tamanho em px, altura da camera
CENAS = {
    "gemas_1": (uma, (0, 0, 1.0), 3.0, (440, 440), 0.20),
    "gemas_2": (punhado, (0, 0, 0.85), 4.5, (440, 440), 0.34),
    "gemas_3": (saco, (0.1, 0, 1.3), 5.0, (440, 440), 0.32),
    "gemas_4": (bau, (0, 0, 1.3), 5.4, (520, 440), 0.40),
    "gemas_5": (cofre, (-0.75, 0, 1.35), 6.5, (520, 440), 0.26),
    "gemas_6": (montanha, (0, 0, 1.95), 7.2, (560, 440), 0.26),
    "gemas_oferta": (oferta, (0, 0, 1.25), 9.6, (920, 440), 0.26),
}


def luz(p, alvo, forca, tam, c):
    d = bpy.data.lights.new("l", "AREA")
    d.energy, d.size, d.color = forca, tam, cor(c)[:3]
    o = bpy.data.objects.new("l", d)
    o.location = p
    o.rotation_euler = (Vector(alvo) - Vector(p)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(o)


quais = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(CENAS)
os.makedirs(SAIDA, exist_ok=True)
for nome in quais or list(CENAS):
    cena, alvo, larg, tam, sobe = CENAS[nome]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    random.seed(7)
    MAT_GEMA = [material("az%d" % i, h, 0.07, 0.0, 0.16) for i, h in enumerate(AZUIS)]
    MAT_FUNDO = material("fundo", "0d3a63", 0.6)
    GEMAS = [malha_gema(i) for i in range(5)]
    cena()
    alvo = Vector(alvo)
    sc = bpy.context.scene
    dist = larg * 3.2
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 36 * dist / larg
    cam.location = alvo + Vector((0.10, -1, sobe)).normalized() * dist
    cam.rotation_euler = (alvo - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    sc.camera = cam
    e = larg * larg
    luz(alvo + Vector((-0.9, -1.0, 1.4)) * larg, alvo, 23 * e, larg * 0.7, "fff1da")
    luz(alvo + Vector((1.3, -0.5, 0.5)) * larg, alvo, 11 * e, larg * 0.6, "9fd4ff")
    luz(alvo + Vector((0.6, 1.2, 0.9)) * larg, alvo, 34 * e, larg * 0.5, "6fc4ff")
    bpy.ops.mesh.primitive_plane_add(size=80)
    bpy.context.object.is_shadow_catcher = True
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = cor("4a6a88")
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.55
    sc.world = w
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 28
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 5
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = tam
    sc.render.threads_mode, sc.render.threads = "FIXED", 5
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.filepath = os.path.join(SAIDA, nome + ".png")
    bpy.ops.render.render(write_still=True)
