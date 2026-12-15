# Chibi Armored Combat Buggy (segundo carro).
# Uso: blender --background --python arte/chibi.py
# Blender: Z para cima, frente em +Y (vira -Z no Godot, o padrao do jogo).
# Saidas: arte/chibi.blend (pecas separadas, modificadores vivos), arte/renders/*.png,
#         jogo/modelos/chibi.glb (pecas unidas por grupo, para poucos desenhos).
import bpy, math, os
from mathutils import Vector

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


# ------------------------------------------------------------------ chassi (denso e blindado)
caixa("Chassis", (1.04, 1.86, 0.40), (0, 0.0, 0.58), CHUMBO, bevel=0.14)
caixa("Chassis", (0.96, 1.34, 0.36), (0, -0.04, 0.90), AZUL, bevel=0.13, topo=(0.86, 0.9))
# focinho em cunha
caixa("Chassis", (0.98, 0.58, 0.40), (0, 0.86, 0.79), AZUL, bevel=0.11, frente=(0.74, 0.56))
# para-choque pesado
caixa("Chassis", (1.02, 0.18, 0.24), (0, 1.20, 0.54), CHUMBO, bevel=0.06, frente=(0.9, 0.8))
for s in (-1, 1):
    caixa("Chassis", (0.16, 0.14, 0.34), (s * 0.34, 1.23, 0.56), ACO, bevel=0.035)
    # sapatas laterais entre as rodas
    caixa("Chassis", (0.36, 0.58, 0.34), (s * 0.66, 0.0, 0.66), AZUL, bevel=0.10, topo=(0.82, 0.9))
    caixa("Chassis", (0.05, 0.46, 0.09), (s * 0.85, 0.0, 0.62), ESCURO, bevel=0.018, seg=2)
    # chapas de ombro
    caixa("Chassis", (0.20, 0.82, 0.10), (s * 0.43, -0.02, 1.06), CHUMBO, (0, math.radians(s * 24), 0), 0.035)
caixa("Chassis", (0.90, 0.20, 0.34), (0, -0.90, 0.78), CHUMBO, bevel=0.08)
caixa("Chassis", (0.86, 1.60, 0.10), (0, 0.0, 0.37), ESCURO, bevel=0.035)

# suspensao curta e grossa, direto no eixo, e para-lamas baixos
for sx in (-1, 1):
    for sy in (-1, 1):
        y = sy * 0.82
        cil("Chassis", 0.105, 0.34, (sx * 0.62, y, 0.48), CHUMBO, "X")
        cil("Chassis", 0.14, 0.09, (sx * 0.66, y, 0.48), ACO, "X")
        a, b = Vector((sx * 0.46, sy * 0.56, 0.84)), Vector((sx * 0.66, y, 0.52))
        d = b - a
        meio = (a + b) / 2
        eixo = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_euler()
        cil("Chassis", 0.075, d.length, meio, ACO, rot=eixo)
        cil("Chassis", 0.105, d.length * 0.5, meio, ESCURO, rot=eixo)
        cil("Chassis", 0.038, 0.42, (sx * 0.66, y - sy * 0.05, 1.01), CHUMBO, "X", lados=10, bevel=0.008)
        for g in (58, 90, 122):
            am = math.radians(g)
            caixa("Chassis", (0.36, 0.33, 0.07), (sx * 0.87, y + math.cos(am) * 0.565, 0.48 + math.sin(am) * 0.565), AZUL, (am - math.pi / 2, 0, 0), 0.028, 2)


# ------------------------------------------------------------------ rodas
def pneu(nome_pos):
    R, meia, sulco = 0.48, 0.21, 0.055
    # (x, raio, faz parte da banda)
    perfil = [(-meia * 0.86, 0.29, False), (-meia, 0.37, False), (-meia * 0.96, 0.435, False), (-meia * 0.78, R, True),
              (-0.034, R, True), (-0.022, R - 0.035, False), (0.022, R - 0.035, False), (0.034, R, True),
              (meia * 0.78, R, True), (meia * 0.96, 0.435, False), (meia, 0.37, False), (meia * 0.86, 0.29, False)]
    blocos, passo = 14, [(0.0, False), (0.60, False), (0.66, True), (0.94, True)]
    angulos = [(math.tau * (k + f) / blocos, fundo) for k in range(blocos) for f, fundo in passo]
    verts, faces = [], []
    n, m = len(angulos), len(perfil)
    for a, fundo in angulos:
        for x, r, banda in perfil:
            rr = r - sulco if (banda and fundo) else r
            # banda em V: os cantos ficam atrasados em relacao ao meio
            aa = a + abs(x) * 0.55
            verts.append((x, math.cos(aa) * rr, math.sin(aa) * rr))
    for i in range(n):
        j = (i + 1) % n
        for k in range(m):
            l = (k + 1) % m
            faces.append((i * m + k, i * m + l, j * m + l, j * m + k))
    o = malha("pneu", verts, faces)
    o.location = nome_pos
    return pronto(o, "Wheels", BORRACHA, 0.012, 2)


RODAS = {"roda_fe": (-0.89, 0.82, 0.48), "roda_fd": (0.89, 0.82, 0.48), "roda_te": (-0.89, -0.82, 0.48), "roda_td": (0.89, -0.82, 0.48)}
PECAS_RODA = {}
for nome, c in RODAS.items():
    antes = {o.name for o in COLECOES["Wheels"].objects}
    lado = 1 if c[0] > 0 else -1
    x = c[0]
    pneu(c)
    torno("Wheels", [(-0.15, 0.10), (-0.15, 0.30), (0.15, 0.30), (0.15, 0.10)], c, CHUMBO, "X", 24)
    # aro recuado: fica para dentro da face do pneu
    aro_anel("Wheels", 0.265, 0.028, (x + lado * 0.145, c[1], c[2]), ACO, "X")
    cil("Wheels", 0.245, 0.04, (x + lado * 0.11, c[1], c[2]), ESCURO, "X")
    for k in range(6):
        a = math.tau * k / 6
        caixa("Wheels", (0.05, 0.075, 0.18), (x + lado * 0.14, c[1] - math.sin(a) * 0.15, c[2] + math.cos(a) * 0.15), ACO, (a, 0, 0), 0.016, 2)
        rebite("Wheels", (x + lado * 0.165, c[1] + math.cos(a + 0.52) * 0.19, c[2] + math.sin(a + 0.52) * 0.19), "X", 0.026)
    cil("Wheels", 0.095, 0.11, (x + lado * 0.14, c[1], c[2]), CHUMBO, "X", lados=8)
    cil("Wheels", 0.042, 0.05, (x + lado * 0.19, c[1], c[2]), ACO, "X", lados=10)
    PECAS_RODA[nome] = [o for o in COLECOES["Wheels"].objects if o.name not in antes]


# ------------------------------------------------------------------ turbina a jato
INC = math.radians(-11)  # boca (lado -Y) levemente para cima


def t_pos(d, ang=None, raio=0.0):
    """Ponto a d metros atras do centro da turbina, seguindo a inclinacao."""
    base = Vector((0, -0.87, 1.07))
    eixo = Vector((0, -math.cos(INC), -math.sin(INC)))
    p = base + eixo * d
    if ang is not None:
        lado = Vector((1, 0, 0))
        cima = eixo.cross(lado).normalized()
        if cima.z < 0:
            cima = -cima
        p += lado * math.cos(ang) * raio + cima * math.sin(ang) * raio
    return p


# casco conico: estreito na entrada, largo na boca, oco por dentro
torno("Thruster", [(0.30, 0.0), (0.30, 0.23), (-0.22, 0.34), (-0.36, 0.335), (-0.36, 0.265), (-0.05, 0.19), (-0.05, 0.0)][::1], t_pos(0), CHUMBO, "Y", 24, 0.016, INC)
aro_anel("Thruster", 0.255, 0.028, t_pos(-0.20), ACO, "Y", 24, INC)
aro_anel("Thruster", 0.335, 0.030, t_pos(0.36), ACO, "Y", 24, INC)
aro_anel("Thruster", 0.355, 0.022, t_pos(0.12), AZUL, "Y", 24, INC)
# bocal escuro e miolo
torno("Thruster", [(0.02, 0.0), (0.02, 0.185), (-0.02, 0.185), (-0.02, 0.0)], t_pos(0.06), ESCURO, "Y", 20, 0.006, INC)
torno("Thruster", [(0.08, 0.0), (0.08, 0.09), (-0.14, 0.012), (-0.14, 0.0)], t_pos(0.14), ACO, "Y", 16, 0.006, INC)
# aletas externas
for k in range(8):
    a = math.tau * (k + 0.5) / 8
    caixa("Thruster", (0.035, 0.40, 0.11), t_pos(0.07, a, 0.355), ACO, (INC, math.pi / 2 - a, 0), 0.014, 2, frente=(1, 1.7))
# bercos que prendem a turbina ao chassi
for s in (-1, 1):
    caixa("Thruster", (0.12, 0.36, 0.20), (s * 0.27, -0.82, 0.86), CHUMBO, bevel=0.04)


# ------------------------------------------------------------------ torreta blindada (gira em Z no centro)
cil("Turret", 0.43, 0.09, (0, 0, 1.115), CHUMBO, lados=28, bevel=0.025)
for k in range(10):
    a = math.tau * (k + 0.5) / 10
    rebite("Turret", (math.cos(a) * 0.385, math.sin(a) * 0.385, 1.17), "Z", 0.027)
torno("Turret", [(0.0, 0.0), (0.0, 0.34), (0.10, 0.345), (0.19, 0.30), (0.27, 0.21), (0.315, 0.10), (0.325, 0.0)], (0, 0, 1.15), AZUL, "Z", 24, 0.012)
# visor e testeira
caixa("Turret", (0.34, 0.10, 0.085), (0, 0.305, 1.28), ESCURO, bevel=0.03)
caixa("Turret", (0.42, 0.13, 0.05), (0, 0.29, 1.355), CHUMBO, (math.radians(-18), 0, 0), 0.02, 2)
# crista, chifre e antena
caixa("Turret", (0.09, 0.40, 0.08), (0, -0.04, 1.47), CHUMBO, bevel=0.03)
cil("Turret", 0.055, 0.21, (0, 0.10, 1.575), ACO, rot=(math.radians(-28), 0, 0), r2=0.004, lados=10, bevel=0.008)
mangueira([(-0.17, -0.18, 1.36), (-0.21, -0.27, 1.55), (-0.24, -0.33, 1.65)], 0.012, ESCURO, "Turret")
cil("Turret", 0.032, 0.05, (-0.24, -0.33, 1.655), ACO, lados=8, bevel=0.012)
# pods de armas
for s in (-1, 1):
    x, z = s * 0.56, 1.31
    cil("Turret", 0.075, 0.22, (s * 0.37, -0.02, z), CHUMBO, "X")
    cil("Turret", 0.175, 0.46, (x, 0.0, z), AZUL, "Y", bevel=0.035, seg=3)
    cil("Turret", 0.13, 0.11, (x, -0.28, z), CHUMBO, "Y", r2=0.165)
    aro_anel("Turret", 0.178, 0.024, (x, -0.13, z), ACO)
    aro_anel("Turret", 0.178, 0.024, (x, 0.19, z), ACO)
    cil("Turret", 0.15, 0.08, (x, 0.26, z), CHUMBO, "Y")
    for k in range(6):
        a = math.tau * k / 6
        cil("Turret", 0.038, 0.26, (x + math.cos(a) * 0.092, 0.42, z + math.sin(a) * 0.092), CHUMBO, "Y", lados=10, bevel=0.006)
        aro_anel("Turret", 0.033, 0.01, (x + math.cos(a) * 0.092, 0.55, z + math.sin(a) * 0.092), ACO, "Y", 10)
    cil("Turret", 0.035, 0.30, (x, 0.43, z), ESCURO, "Y", lados=10)
    aro_anel("Turret", 0.128, 0.02, (x, 0.47, z), ACO, "Y", 20)
    caixa("Turret", (0.09, 0.26, 0.06), (x, -0.02, z + 0.185), CHUMBO, bevel=0.022, seg=2)


# ------------------------------------------------------------------ detalhes mecanicos
for s in (-1, 1):
    mangueira([(s * 0.40, -0.40, 1.02), (s * 0.55, -0.62, 1.24), (s * 0.44, -0.86, 1.30), (s * 0.25, -0.96, 1.25)], 0.05, ACO)
    mangueira([(s * 0.52, -0.30, 0.72), (s * 0.58, -0.66, 0.86), (s * 0.42, -0.90, 0.92), (s * 0.24, -0.98, 0.95)], 0.042, ESCURO)
    for p in (-0.40, -0.90):
        cil("Greebles", 0.066, 0.06, (s * (0.40 if p > -0.5 else 0.25), p if p > -0.5 else -0.96, 1.02 if p > -0.5 else 1.25), CHUMBO, "Y", lados=10)
    # rebites nas blindagens
    for y in (-0.22, 0.22):
        rebite("Greebles", (s * 0.845, y, 0.77), "X", 0.03)
    for y in (-0.45, -0.15, 0.15, 0.45):
        rebite("Greebles", (s * 0.385, y, 1.092), "Z", 0.026)
    for y in (0.66, 1.0):
        rebite("Greebles", (s * 0.30, y, 1.005 - (y - 0.66) * 0.2), "Z", 0.028)
    rebite("Greebles", (s * 0.20, 1.29, 0.54), "Y", 0.028)
# grelha de ventilacao no capo
caixa("Greebles", (0.46, 0.32, 0.04), (0, 0.84, 0.985), ESCURO, (math.radians(-13), 0, 0), 0.015, 2)
for i in range(4):
    y = 0.73 + i * 0.075
    caixa("Greebles", (0.40, 0.035, 0.035), (0, y, 1.018 - (y - 0.73) * 0.23), ACO, (math.radians(-13), 0, 0), 0.01, 2)
# grelha frontal
caixa("Greebles", (0.44, 0.05, 0.15), (0, 1.14, 0.75), ESCURO, bevel=0.018, seg=2)
for i in range(5):
    caixa("Greebles", (0.03, 0.04, 0.13), (-0.16 + i * 0.08, 1.168, 0.75), ACO, bevel=0.008, seg=2)


# ------------------------------------------------------------------ medidas, fonte .blend e renders
def medidas():
    dg = bpy.context.evaluated_depsgraph_get()
    mn, mx, tris = Vector((9, 9, 9)), Vector((-9, -9, -9)), 0
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or o.name == "chao":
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
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(AQUI, "chibi.blend"))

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
alvo = Vector((0, 0, 0.82))
pasta = os.path.join(AQUI, "renders")
os.makedirs(pasta, exist_ok=True)
for nome, pos, orto in (("chibi_frente_34", (3.2, 3.9, 2.6), 0), ("chibi_traseira_34", (-3.1, -3.9, 2.8), 0),
                        ("chibi_lateral", (8, 0, 0.82), 3.2), ("chibi_topo", (0, -0.001, 8), 3.4)):
    camera.location = pos
    camera.rotation_euler = (alvo - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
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
for nome, c in RODAS.items():
    unir(PECAS_RODA[nome], nome, c)
unir(list(COLECOES["Turret"].objects), "torre", (0, 0, 1.10))
unir(list(COLECOES["Chassis"].objects), "chassi", (0, 0, 0))
unir(list(COLECOES["Thruster"].objects), "turbina", (0, -0.87, 1.07))
unir(list(COLECOES["Greebles"].objects), "detalhes", (0, 0, 0))
for o in list(cena.objects):
    if o.type != "MESH":
        bpy.data.objects.remove(o)
destino = os.path.join(AQUI, "..", "jogo", "modelos", "chibi.glb")
bpy.ops.export_scene.gltf(filepath=destino, export_format="GLB", export_yup=True, export_apply=True)
print("EXPORTADO", sorted(o.name for o in cena.objects))
