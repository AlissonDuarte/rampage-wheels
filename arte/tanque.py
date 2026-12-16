# Mini Tanque (segundo carro): esteiras, casco anguloso e torreta sobre coluna alta.
# Uso: blender --background --python arte/tanque.py   (Blender: Z para cima, frente +Y)
# Saidas: arte/tanque.blend, arte/renders/tanque_*.png, jogo/modelos/tanque.glb
import bpy, math, os
from mathutils import Vector, Matrix

AQUI = os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.read_factory_settings(use_empty=True)


# ------------------------------------------------------------------ materiais
def _linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def material(nome, hexa, metal, rug):
    m = bpy.data.materials.new(nome)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    cor = [_linear(int(hexa[i:i + 2], 16) / 255) for i in (0, 2, 4)]
    b.inputs["Base Color"].default_value = (*cor, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rug
    return m


AZUL = material("Mat_Armor_Blue", "2A589C", 0.45, 0.42)
CHUMBO = material("Mat_Metal_Gunmetal", "4A4E54", 0.85, 0.45)
ACO = material("Mat_Metal_Steel", "8A8F96", 0.90, 0.35)
BORRACHA = material("Mat_Rubber_Tire", "1E1F22", 0.0, 0.88)
ESCURO = material("Mat_Accent_Dark", "141619", 0.2, 0.6)

COLECOES = {}
for nome in ("Chassis", "Wheels", "Turret", "Thruster", "Greebles"):
    c = bpy.data.collections.new(nome)
    bpy.context.scene.collection.children.link(c)
    COLECOES[nome] = c


# ------------------------------------------------------------------ pecas
def _ativar(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def pronto(o, grupo, mat, bevel=0.02, seg=2):
    """Regra de toda peca: transform aplicado, bevel e auto smooth 35 graus."""
    for c in list(o.users_collection):
        c.objects.unlink(o)
    COLECOES[grupo].objects.link(o)
    o.data.materials.clear()
    o.data.materials.append(mat)
    _ativar(o)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    md = o.modifiers.new("Bevel", "BEVEL")
    md.width = bevel
    md.segments = seg
    md.limit_method = "ANGLE"
    md.angle_limit = math.radians(35)
    md.harden_normals = False
    bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
    return o


def malha(nome, verts, faces):
    me = bpy.data.meshes.new(nome)
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new(nome, me)
    bpy.context.collection.objects.link(o)
    _ativar(o)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return o


def caixa(grupo, tam, pos, mat, rot=(0, 0, 0), bevel=0.04, seg=3, frente=(1, 1), topo=(1, 1)):
    """frente = (largura, altura) da face +Y; topo = (largura, comprimento) da face de cima."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=pos)
    o = bpy.context.object
    for v in o.data.vertices:
        if v.co.y > 0:
            v.co.x *= frente[0]
            v.co.z *= frente[1]
        if v.co.z > 0:
            v.co.x *= topo[0]
            v.co.y *= topo[1]
    o.scale = tam
    o.rotation_euler = rot
    return pronto(o, grupo, mat, min(bevel, min(tam) * 0.45), seg)


def cil(grupo, r, comp, pos, mat, eixo="Z", r2=None, lados=20, bevel=0.015, rot=None, seg=2):
    bpy.ops.mesh.primitive_cone_add(vertices=lados, radius1=r, radius2=r if r2 is None else r2, depth=comp, location=pos)
    o = bpy.context.object
    o.rotation_euler = rot if rot else {"Z": (0, 0, 0), "X": (0, math.pi / 2, 0), "Y": (-math.pi / 2, 0, 0)}[eixo]
    return pronto(o, grupo, mat, bevel, seg)


def torno(grupo, perfil, pos, mat, eixo="Y", lados=24, bevel=0.012, incl=0.0):
    """Peca de revolucao. perfil = [(ao longo do eixo, raio), ...] fechado."""
    verts, faces = [], []
    n, m = lados, len(perfil)
    for i in range(n):
        a = math.tau * i / n
        for t, r in perfil:
            c, s = math.cos(a) * r, math.sin(a) * r
            verts.append({"X": (t, c, s), "Y": (c, t, s), "Z": (c, s, t)}[eixo])
    for i in range(n):
        j = (i + 1) % n
        for k in range(m):
            l = (k + 1) % m
            faces.append((i * m + k, i * m + l, j * m + l, j * m + k))
    o = malha("torno", verts, faces)
    o.location = pos
    o.rotation_euler = (incl, 0, 0)
    return pronto(o, grupo, mat, bevel)


def aro_anel(grupo, R, e, pos, mat, eixo="Y", lados=24, incl=0.0):
    """Anel de secao quadrada chanfrada."""
    return torno(grupo, [(-e, R - e), (e, R - e), (e, R + e), (-e, R + e)], pos, mat, eixo, lados, e * 0.6, incl)


def rebite(grupo, pos, eixo="Z", r=0.028):
    return cil(grupo, r, r * 0.9, pos, ACO, eixo, lados=8, bevel=r * 0.25, seg=2)


def mangueira(pontos, r, mat, grupo="Greebles"):
    cur = bpy.data.curves.new("mangueira", "CURVE")
    cur.dimensions = "3D"
    cur.bevel_depth = r
    cur.bevel_resolution = 2
    cur.resolution_u = 8
    cur.use_fill_caps = True
    sp = cur.splines.new("BEZIER")
    sp.bezier_points.add(len(pontos) - 1)
    for i, p in enumerate(pontos):
        bp = sp.bezier_points[i]
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    o = bpy.data.objects.new("mangueira", cur)
    bpy.context.collection.objects.link(o)
    _ativar(o)
    bpy.ops.object.convert(target="MESH")
    return pronto(bpy.context.object, grupo, mat, r * 0.2)


# ------------------------------------------------------------------ extrusao do perfil do casco
def perfil_x(grupo, pontos, meia, mat, x=0.0, bevel=0.06, afunila=None):
    """Perfil (y, z) extrudado na largura. afunila = (z, fator): estreita o que fica acima de z."""
    verts, faces, n = [], [], len(pontos)
    for lado in (-1, 1):
        for y, z in pontos:
            m = meia * (afunila[1] if afunila and z > afunila[0] else 1.0)
            verts.append((x + lado * m, y, z))
    faces.append(tuple(range(n)))
    faces.append(tuple(range(n, 2 * n)))
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, j + n, i + n))
    o = malha("perfil", verts, faces)
    return pronto(o, grupo, mat, bevel, 3)


# ------------------------------------------------------------------ esteiras e rodas
BITOLA = 1.55   # centro de cada esteira
PASSO = 0.255   # distancia entre elos


def arco(cy, cz, r, a0, a1, n):
    return [(cy + math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r, cz + math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r) for i in range(n + 1)]


# caminho fechado (y, z) do meio da esteira; o jogo usa o mesmo (carro.gd)
CAMINHO = [(-1.62, 0.10), (1.62, 0.10)] + arco(2.12, 0.86, 0.52, -52, 90, 8) + arco(-2.12, 0.86, 0.52, 90, 232, 8)


def pontos_do_caminho(passo):
    lados = [(Vector((0, *CAMINHO[i])), Vector((0, *CAMINHO[(i + 1) % len(CAMINHO)]))) for i in range(len(CAMINHO))]
    total = sum((b - a).length for a, b in lados)
    n = round(total / passo)
    saida, i, andado = [], 0, 0.0
    for k in range(n):
        d = total * k / n
        while andado + (lados[i][1] - lados[i][0]).length < d:
            andado += (lados[i][1] - lados[i][0]).length
            i += 1
        a, b = lados[i]
        t = (b - a).normalized()
        saida.append((a + t * (d - andado), t))
    return saida


def roda_lagarta(nome, centro, r, dentes):
    antes = {o.name for o in COLECOES["Wheels"].objects}
    x, y, z = centro
    lado = 1 if x > 0 else -1
    cil("Wheels", r - 0.05, 0.50, centro, BORRACHA if not dentes else CHUMBO, "X", lados=18, bevel=0.035)
    aro_anel("Wheels", r - 0.13, 0.035, (x + lado * 0.255, y, z), ACO, "X", 18)
    cil("Wheels", r - 0.17, 0.05, (x + lado * 0.255, y, z), AZUL, "X", lados=18)
    cil("Wheels", 0.11, 0.12, (x + lado * 0.30, y, z), CHUMBO, "X", lados=8)
    cil("Wheels", 0.05, 0.05, (x + lado * 0.375, y, z), ACO, "X", lados=10)
    for k in range(6):
        a = math.tau * k / 6
        rebite("Wheels", (x + lado * 0.29, y + math.cos(a) * (r - 0.22), z + math.sin(a) * (r - 0.22)), "X", 0.032)
    if dentes:
        for k in range(10):
            a = math.tau * k / 10
            caixa("Wheels", (0.46, 0.09, 0.11), (x, y - math.sin(a) * (r - 0.02), z + math.cos(a) * (r - 0.02)), ACO, (a, 0, 0), 0.02, 2, topo=(1, 0.5))
    PECAS_RODA[nome] = [o for o in COLECOES["Wheels"].objects if o.name not in antes]
    RODAS[nome] = centro


RODAS, PECAS_RODA = {}, {}
for letra, sx in (("e", -1), ("d", 1)):
    for i, y in enumerate((-1.35, -0.45, 0.45, 1.35)):
        roda_lagarta("roda_%s%d" % (letra, i), (sx * BITOLA, y, 0.54), 0.40, False)
    for i, y in enumerate((-2.12, 2.12)):
        roda_lagarta("roda_%s%d" % (letra, 4 + i), (sx * BITOLA, y, 0.86), 0.46, True)

# um elo (origem no meio do caminho; comprimento em Y, lado de fora em -Z quando no chao)
antes = {o.name for o in COLECOES["Wheels"].objects}
caixa("Wheels", (0.78, PASSO * 0.90, 0.09), (0, 0, 0), CHUMBO, bevel=0.022, seg=2)
caixa("Wheels", (0.80, PASSO * 0.34, 0.07), (0, 0, -0.065), BORRACHA, bevel=0.02, seg=2)
for x in (-0.30, 0.30):
    caixa("Wheels", (0.09, PASSO * 0.55, 0.05), (x, 0, 0.06), ACO, bevel=0.012, seg=2)
PECAS_ELO = [o for o in COLECOES["Wheels"].objects if o.name not in antes]

# ------------------------------------------------------------------ casco anguloso
perfil_x("Chassis", [(-2.25, 0.62), (1.85, 0.42), (2.42, 1.10), (2.20, 1.52), (-2.45, 1.52), (-2.55, 1.05)], 1.10, CHUMBO, bevel=0.07)
# convés superior com frente inclinada (glacis)
perfil_x("Chassis", [(-2.45, 1.46), (2.45, 1.46), (2.68, 1.62), (1.42, 2.22), (-1.95, 2.22), (-2.45, 1.96)], 1.34, AZUL, bevel=0.08, afunila=(1.9, 0.86))
perfil_x("Chassis", [(1.56, 2.14), (2.42, 1.73), (2.52, 1.80), (1.66, 2.22)], 0.92, CHUMBO, bevel=0.035)
for sx in (-1, 1):
    # para-lamas inteiriços e saias blindadas em placas
    perfil_x("Chassis", [(-2.62, 1.34), (-2.42, 1.54), (2.42, 1.54), (2.78, 1.24), (2.72, 1.18), (2.36, 1.44), (-2.38, 1.44), (-2.56, 1.28)], 0.45, AZUL, x=sx * BITOLA, bevel=0.035)
    for i, y in enumerate((-1.56, -0.52, 0.52, 1.56)):
        perfil_x("Chassis", [(y - 0.49, 1.00), (y - 0.36, 0.88), (y + 0.36, 0.88), (y + 0.49, 1.00), (y + 0.49, 1.46), (y - 0.49, 1.46)], 0.055, AZUL, x=sx * 2.0, bevel=0.028)
        caixa("Chassis", (0.05, 0.62, 0.14), (sx * 2.07, y, 1.18), CHUMBO, bevel=0.018, seg=2)
        for dy in (-0.36, 0.36):
            rebite("Greebles", (sx * 2.065, y + dy, 1.36), "X", 0.04)
    # caixas de carga sobre os para-lamas
    caixa("Chassis", (0.46, 1.05, 0.30), (sx * 1.62, -1.15, 1.68), CHUMBO, bevel=0.07, topo=(0.85, 0.94))
    for dy in (-0.28, 0.28):
        caixa("Chassis", (0.50, 0.07, 0.06), (sx * 1.62, -1.15 + dy, 1.84), ACO, bevel=0.018, seg=2)
# lamina frontal e ganchos
caixa("Chassis", (2.15, 0.20, 0.40), (0, 2.45, 0.78), CHUMBO, (math.radians(-30), 0, 0), 0.06)
for i in range(6):
    caixa("Chassis", (0.17, 0.24, 0.14), (-0.85 + i * 0.34, 2.58, 0.60), ACO, (math.radians(-30), 0, 0), 0.035, 2, frente=(0.35, 0.45))
for sx in (-1, 1):
    aro_anel("Greebles", 0.13, 0.04, (sx * 0.72, 2.56, 1.10), ACO, "X", 14)
    # farois blindados
    caixa("Chassis", (0.34, 0.22, 0.22), (sx * 0.98, 2.28, 1.88), CHUMBO, bevel=0.06)
    cil("Greebles", 0.085, 0.05, (sx * 0.98, 2.40, 1.88), ACO, "Y", lados=14)
    cil("Greebles", 0.055, 0.04, (sx * 0.98, 2.43, 1.88), ESCURO, "Y", lados=14)

# ------------------------------------------------------------------ coluna alta que sustenta a torreta
torno("Chassis", [(0.0, 0.0), (0.0, 0.90), (0.16, 0.90), (0.24, 0.70), (0.62, 0.60), (0.68, 0.80), (0.80, 0.80), (0.80, 0.0)], (0, -0.15, 2.18), CHUMBO, "Z", 8, 0.035)
for z in (2.55, 2.72):
    aro_anel("Chassis", 0.66, 0.045, (0, -0.15, z), ACO, "Z", 32)
for k in range(4):
    a = math.tau * (k + 0.5) / 4
    caixa("Chassis", (0.22, 0.46, 0.66), (math.cos(a) * 0.74, -0.15 + math.sin(a) * 0.74, 2.54), AZUL, (0, 0, a - math.pi / 2), 0.06, 3, topo=(1, 0.45))
for k in range(12):
    a = math.tau * k / 12
    rebite("Greebles", (math.cos(a) * 0.80, -0.15 + math.sin(a) * 0.80, 2.35), "Z", 0.045)

# ------------------------------------------------------------------ torreta facetada (gira em Z no eixo da coluna)
T = Vector((0, -0.15, 2.98))  # base da torreta


def octo(z, rx, ry):
    return [(math.cos(math.tau * (k + 0.5) / 8) * rx, math.sin(math.tau * (k + 0.5) / 8) * ry, z) for k in range(8)]


niveis = [octo(0.0, 0.86, 0.95), octo(0.14, 1.02, 1.12), octo(0.46, 0.98, 1.06), octo(0.74, 0.62, 0.70)]
verts = [(T.x + x, T.y + y, T.z + z) for n in niveis for x, y, z in n]
faces = [tuple(range(8)), tuple(range(24, 32))]
for n in range(3):
    for k in range(8):
        j = (k + 1) % 8
        faces.append((n * 8 + k, n * 8 + j, n * 8 + 8 + j, n * 8 + 8 + k))
pronto(malha("torreta", verts, faces), "Turret", AZUL, 0.055, 3)
# escotilha, visor, chifre e antena
cil("Turret", 0.34, 0.12, T + Vector((0, -0.12, 0.79)), CHUMBO, lados=16, bevel=0.035)
cil("Turret", 0.22, 0.07, T + Vector((0, -0.12, 0.88)), ACO, lados=16)
caixa("Turret", (0.62, 0.13, 0.13), T + Vector((0, 0.90, 0.54)), ESCURO, (math.radians(36), 0, 0), 0.04)
cil("Turret", 0.085, 0.36, T + Vector((0, 0.40, 0.88)), ACO, rot=(math.radians(-30), 0, 0), r2=0.008, lados=10, bevel=0.012)
mangueira([T + Vector((-0.45, -0.60, 0.70)), T + Vector((-0.55, -0.78, 1.05)), T + Vector((-0.66, -0.98, 1.34))], 0.022, ESCURO, "Turret")
cil("Turret", 0.055, 0.09, T + Vector((-0.66, -0.98, 1.36)), ACO, lados=8, bevel=0.02)
# visor de mira no lugar do canhao
caixa("Turret", (0.52, 0.22, 0.26), T + Vector((0, 1.08, 0.32)), CHUMBO, bevel=0.07)
caixa("Turret", (0.34, 0.06, 0.10), T + Vector((0, 1.20, 0.33)), ESCURO, bevel=0.02)
# duas espingardas pesadas de pente, uma de cada lado
ARMAS = {}
for s, lado in ((-1, "e"), (1, "d")):
    antes = {o.name for o in COLECOES["Turret"].objects}
    c = T + Vector((s * 1.34, 0.02, 0.40))
    cil("Turret", 0.16, 0.42, T + Vector((s * 1.02, -0.02, 0.38)), CHUMBO, "X")
    caixa("Turret", (0.44, 1.05, 0.46), c + Vector((0, -0.05, 0)), AZUL, bevel=0.09)
    caixa("Turret", (0.30, 0.42, 0.30), c + Vector((0, -0.74, -0.02)), CHUMBO, bevel=0.07)
    cil("Turret", 0.17, 0.95, c + Vector((0, 0.92, 0.04)), CHUMBO, "Y", lados=18, bevel=0.025)
    cil("Turret", 0.085, 0.80, c + Vector((0, 0.86, -0.20)), ACO, "Y", lados=12)
    for y in (0.62, 0.86, 1.10):
        aro_anel("Turret", 0.19, 0.035, c + Vector((0, y, 0.04)), ACO)
    cil("Turret", 0.235, 0.24, c + Vector((0, 1.48, 0.04)), ACO, "Y", lados=8, bevel=0.03)
    cil("Turret", 0.12, 0.04, c + Vector((0, 1.605, 0.04)), ESCURO, "Y", lados=16)
    # pente grande, inclinado para a frente
    caixa("Turret", (0.30, 0.40, 0.56), c + Vector((0, 0.20, -0.45)), ESCURO, (math.radians(14), 0, 0), 0.06)
    caixa("Turret", (0.34, 0.44, 0.09), c + Vector((0, 0.28, -0.76)), ACO, (math.radians(14), 0, 0), 0.025)
    caixa("Turret", (0.14, 0.62, 0.09), c + Vector((0, -0.02, 0.28)), CHUMBO, bevel=0.03)
    ARMAS["arma_" + lado] = ([o for o in COLECOES["Turret"].objects if o.name not in antes], c)

# ------------------------------------------------------------------ turbina traseira embutida na blindagem
INC = math.radians(-9)
BASE_T = Vector((0, -2.52, 1.74))


def t_pos(d, ang=None, raio=0.0):
    eixo = Vector((0, -math.cos(INC), -math.sin(INC)))
    p = BASE_T + eixo * d
    if ang is not None:
        lado = Vector((1, 0, 0))
        cima = eixo.cross(lado).normalized()
        if cima.z < 0:
            cima = -cima
        p += lado * math.cos(ang) * raio + cima * math.sin(ang) * raio
    return p


torno("Thruster", [(0.28, 0.0), (0.28, 0.34), (-0.26, 0.50), (-0.46, 0.49), (-0.46, 0.40), (-0.06, 0.30), (-0.06, 0.0)], t_pos(0), CHUMBO, "Y", 24, 0.025, INC)
aro_anel("Thruster", 0.37, 0.045, t_pos(-0.20), ACO, "Y", 24, INC)
aro_anel("Thruster", 0.49, 0.048, t_pos(0.46), ACO, "Y", 24, INC)
torno("Thruster", [(0.03, 0.0), (0.03, 0.29), (-0.03, 0.29), (-0.03, 0.0)], t_pos(0.08), ESCURO, "Y", 20, 0.01, INC)
torno("Thruster", [(0.12, 0.0), (0.12, 0.14), (-0.20, 0.02), (-0.20, 0.0)], t_pos(0.20), ACO, "Y", 16, 0.01, INC)
for k in range(8):
    a = math.tau * (k + 0.5) / 8
    caixa("Thruster", (0.055, 0.56, 0.15), t_pos(0.10, a, 0.52), ACO, (INC, math.pi / 2 - a, 0), 0.022, 2, frente=(1, 1.7))

# ------------------------------------------------------------------ escapamentos, mangueiras e grelhas
for s in (-1, 1):
    cil("Greebles", 0.14, 0.95, (s * 0.92, -1.95, 2.50), CHUMBO, lados=14, bevel=0.025)
    for z in (2.25, 2.62, 2.96):
        aro_anel("Greebles", 0.15, 0.026, (s * 0.92, -1.95, z), ACO, "Z", 16)
    cil("Greebles", 0.09, 0.05, (s * 0.92, -1.95, 2.99), ESCURO, lados=14)
    mangueira([(s * 0.95, -1.45, 2.14), (s * 0.90, -1.95, 2.34), (s * 0.66, -2.42, 2.12), (s * 0.40, -2.60, 1.95)], 0.085, ACO)
    mangueira([(s * 1.14, -1.75, 1.75), (s * 1.02, -2.35, 1.72), (s * 0.70, -2.62, 1.62), (s * 0.44, -2.66, 1.66)], 0.07, ESCURO)
    for y in (-1.45, -0.55, 0.35, 1.20):
        rebite("Greebles", (s * 1.08, y, 2.23), "Z", 0.05)
    for x in (0.30, 0.78):
        rebite("Greebles", (s * x, 1.36, 2.23), "Z", 0.045)
for x in (-0.55, 0.55):
    caixa("Greebles", (0.66, 0.52, 0.05), (x, 1.02, 2.23), ESCURO, bevel=0.02, seg=2)
    for i in range(4):
        caixa("Greebles", (0.56, 0.05, 0.05), (x, 0.84 + i * 0.12, 2.27), ACO, bevel=0.012, seg=2)

# os elos repetidos ao longo do caminho (so para as fotos; o jogo faz o mesmo em tempo real)
COPIAS = []
for s in (-1, 1):
    for p, t in pontos_do_caminho(PASSO):
        for o in PECAS_ELO:
            c = o.copy()
            COLECOES["Wheels"].objects.link(c)
            # comprimento na direcao do movimento, travas para fora do circuito
            dentro = Vector((0, -t.z, t.y))
            gira = Matrix((t.cross(dentro), t, dentro)).transposed().to_quaternion()
            c.rotation_euler = gira.to_euler()
            c.location = Vector((s * BITOLA, p.y, p.z)) + gira @ o.location
            COPIAS.append(c)
for o in PECAS_ELO:
    o.hide_render = True
bpy.context.view_layer.update()

# ------------------------------------------------------------------ medidas, fonte .blend e renders
def medidas():
    dg = bpy.context.evaluated_depsgraph_get()
    mn, mx, tris = Vector((9, 9, 9)), Vector((-9, -9, -9)), 0
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or o.name == "chao" or o.hide_render:
            continue
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        tris += sum(len(p.vertices) - 2 for p in me.polygons)
        for v in me.vertices:
            p = ev.matrix_world @ v.co
            mn = Vector(map(min, mn, p))
            mx = Vector(map(max, mx, p))
        ev.to_mesh_clear()
    return mn, mx, tris


mn, mx, tris = medidas()
print("MEDIDAS largura=%.2f comprimento=%.2f altura_do_chao=%.2f zmin=%.3f triangulos=%d" % (mx.x - mn.x, mx.y - mn.y, mx.z, mn.z, tris))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(AQUI, "tanque.blend"))

cena = bpy.context.scene
try:
    cena.render.engine = "BLENDER_EEVEE"
except TypeError:
    cena.render.engine = "BLENDER_EEVEE_NEXT"
cena.render.resolution_x, cena.render.resolution_y = 1000, 750
cena.view_settings.view_transform = "Standard"
mundo = bpy.data.worlds.new("estudio")
mundo.use_nodes = True
fundo = mundo.node_tree.nodes["Background"]
fundo.inputs["Color"].default_value = (0.32, 0.34, 0.38, 1)
fundo.inputs["Strength"].default_value = 1.0
cena.world = mundo
bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, mn.z - 0.002))
chao = bpy.context.object
chao.name = "chao"
chao.data.materials.append(material("chao", "6E727A", 0.0, 0.9))
for direcao, forca, cor in (((45, 0, -35), 3.2, (1, 0.96, 0.9)), ((60, 0, 120), 1.6, (0.8, 0.88, 1)), ((35, 0, 200), 2.2, (1, 1, 1))):
    sol = bpy.data.lights.new("sol", "SUN")
    sol.energy, sol.color = forca, cor
    o = bpy.data.objects.new("sol", sol)
    o.rotation_euler = [math.radians(a) for a in direcao]
    cena.collection.objects.link(o)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
cena.collection.objects.link(camera)
cena.camera = camera
alvo = Vector((0, 0, 1.7))
pasta = os.path.join(AQUI, "renders")
os.makedirs(pasta, exist_ok=True)
for nome, pos, orto in (("tanque_frente_34", (7.4, 9.0, 5.6), 0), ("tanque_traseira_34", (-7.2, -9.0, 6.2), 0),
                        ("tanque_lateral", (14, 0, 1.9), 6.6), ("tanque_topo", (0, -0.001, 14), 7.0)):
    pos = Vector(pos)
    camera.location = pos
    camera.rotation_euler = (alvo - pos).to_track_quat("-Z", "Y").to_euler()
    cam.type = "ORTHO" if orto else "PERSP"
    if orto:
        cam.ortho_scale = orto
    cam.lens = 62
    cena.render.filepath = os.path.join(pasta, nome + ".png")
    bpy.ops.render.render(write_still=True)
bpy.data.objects.remove(chao)


# ------------------------------------------------------------------ exportacao: une por grupo e poe os pivos
def unir(objs, nome, origem):
    for o in objs:
        _ativar(o)
        bpy.ops.object.convert(target="MESH")  # aplica bevel e smooth
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = nome
    cena.cursor.location = origem
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return o


# versao do jogo: chanfro de 1 segmento (a fonte .blend fica com 2 e 3)
for o in cena.objects:
    for md in getattr(o, "modifiers", []):
        if md.type == "BEVEL":
            md.segments = 1
print("JOGO triangulos=%d" % medidas()[2])
for o in COPIAS:
    bpy.data.objects.remove(o)
for o in PECAS_ELO:
    o.hide_render = False
for nome, c in RODAS.items():
    unir(PECAS_RODA[nome], nome, c)
unir(PECAS_ELO, "elo", (0, 0, 0))
PECAS_ARMA = {o.name for pecas, _ in ARMAS.values() for o in pecas}
torre = unir([o for o in COLECOES["Turret"].objects if o.name not in PECAS_ARMA], "torre", (0, -0.15, 2.98))
for nome, (pecas, c) in ARMAS.items():
    arma = unir(pecas, nome, c)
    bpy.context.view_layer.update()
    arma.parent = torre
    arma.matrix_parent_inverse = torre.matrix_world.inverted()
unir(list(COLECOES["Chassis"].objects), "chassi", (0, 0, 0))
unir(list(COLECOES["Thruster"].objects), "turbina", tuple(BASE_T))
unir(list(COLECOES["Greebles"].objects), "detalhes", (0, 0, 0))
for o in list(cena.objects):
    if o.type != "MESH":
        bpy.data.objects.remove(o)
destino = os.path.join(AQUI, "..", "jogo", "modelos", "tanque.glb")
bpy.ops.export_scene.gltf(filepath=destino, export_format="GLB", export_yup=True, export_apply=True)
print("EXPORTADO", sorted(o.name for o in cena.objects))
