# Interceptador (terceiro carro): cupe blindado com grades, lamina em V e estepe.
# Uso: blender --background --python arte/interceptador.py   (Blender: Z para cima, frente +Y)
# Saidas: arte/interceptador.blend, arte/renders/interceptador_*.png, jogo/modelos/interceptador.glb
import bpy, math, os
from mathutils import Vector, Matrix

AQUI = os.path.dirname(os.path.abspath(__file__))
# mesmos materiais e ferramentas de modelagem do tanque (tudo antes das esteiras)
_fonte = open(os.path.join(AQUI, "tanque.py"), encoding="utf-8").read()
exec(_fonte[:_fonte.index("# ------------------------------------------------------------------ esteiras e rodas")])

LARANJA = material("Mat_Armor_Orange", "C9461C", 0.40, 0.42)
VIDRO = material("Mat_Glass_Dark", "22364A", 0.65, 0.12)
AMBAR = material("Mat_Light_Amber", "FFA21F", 0.0, 0.3)
_b = AMBAR.node_tree.nodes["Principled BSDF"]
_b.inputs["Emission Color"].default_value = (1.0, 0.33, 0.01, 1)
_b.inputs["Emission Strength"].default_value = 1.6


def barra(a, b, r=0.028, mat=None, grupo="Greebles"):
    """Tubo reto de a ate b."""
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=r, depth=(b - a).length, location=(a + b) / 2)
    o = bpy.context.object
    o.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    return pronto(o, grupo, mat or CHUMBO, r * 0.3, 1)


# ------------------------------------------------------------------ rodas
RAIO, EIXO_F, EIXO_T, BIT = 0.52, 1.40, -1.35, 1.12
RODAS, PECAS_RODA = {}, {}


def pneu(grupo, centro, lado):
    x, y, z = centro
    torno(grupo, [(-0.23, 0.30), (-0.23, 0.43), (-0.16, 0.49), (0.16, 0.49), (0.23, 0.43), (0.23, 0.30)], centro, BORRACHA, "X", 24, 0.02)
    for k in range(16):
        a = math.tau * k / 16
        for dx, da in ((-0.11, 0.0), (0.11, math.tau / 32)):
            caixa(grupo, (0.21, 0.11, 0.07), (x + dx, y - math.sin(a + da) * 0.485, z + math.cos(a + da) * 0.485), BORRACHA, (a + da, 0, 0), 0.018, 1)
    torno(grupo, [(-0.20, 0.0), (-0.20, 0.31), (0.20, 0.31), (0.20, 0.0)], centro, ESCURO, "X", 20, 0.01)
    aro_anel(grupo, 0.27, 0.032, (x + lado * 0.21, y, z), ACO, "X", 24)
    cil(grupo, 0.13, 0.10, (x + lado * 0.23, y, z), CHUMBO, "X", lados=12)
    cil(grupo, 0.07, 0.08, (x + lado * 0.29, y, z), ACO, "X", r2=0.07, lados=8)
    for k in range(5):
        a = math.tau * k / 5
        caixa(grupo, (0.05, 0.07, 0.20), (x + lado * 0.215, y - math.sin(a) * 0.17, z + math.cos(a) * 0.17), ACO, (a, 0, 0), 0.015, 1)


for nome, sx, y in (("roda_fe", -1, EIXO_F), ("roda_fd", 1, EIXO_F), ("roda_te", -1, EIXO_T), ("roda_td", 1, EIXO_T)):
    antes = {o.name for o in COLECOES["Wheels"].objects}
    centro = (sx * BIT, y, RAIO)
    pneu("Wheels", centro, sx)
    PECAS_RODA[nome] = [o for o in COLECOES["Wheels"].objects if o.name not in antes]
    RODAS[nome] = centro


# ------------------------------------------------------------------ carroceria
def caixa_de_roda(y, r, a0, a1, n=8):
    return [(y + math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r, RAIO + math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r) for i in range(n + 1)]


perfil_x("Chassis", [(-2.20, 0.40), (2.05, 0.40), (2.20, 0.72), (-2.30, 0.72)], 0.74, CHUMBO, bevel=0.05)
corpo = [(-2.30, 0.66), (-2.24, 1.28), (-1.20, 1.36), (0.66, 1.36), (2.14, 1.22), (2.24, 0.66)]
corpo += caixa_de_roda(EIXO_F, 0.64, 8, 172) + [(0.66, 0.52), (-0.62, 0.52)] + caixa_de_roda(EIXO_T, 0.64, 8, 172)
perfil_x("Chassis", corpo, 1.00, LARANJA, bevel=0.06)
for sx in (-1, 1):
    for y in (EIXO_F, EIXO_T):
        # para-lamas largos e parafusados
        arco_f = caixa_de_roda(y, 0.76, 12, 168) + caixa_de_roda(y, 0.62, 168, 12)
        perfil_x("Chassis", arco_f, 0.20, CHUMBO, x=sx * 1.14, bevel=0.035)
        for a in (35, 90, 145):
            rebite("Greebles", (sx * 1.345, y + math.cos(math.radians(a)) * 0.69, RAIO + math.sin(math.radians(a)) * 0.69), "X", 0.035)
    # soleira e canos laterais
    caixa("Chassis", (0.30, 1.30, 0.16), (sx * 1.02, 0.02, 0.48), CHUMBO, bevel=0.05)
    for z, x in ((0.52, 1.22), (0.66, 1.14)):
        barra((sx * x, -0.62, z), (sx * x, 0.66, z), 0.065, ACO)
        cil("Greebles", 0.078, 0.10, (sx * x, -0.64, z), ESCURO, "Y", lados=12)
    # placa de blindagem na porta, com frestas
    caixa("Chassis", (0.07, 0.92, 0.42), (sx * 1.025, -0.10, 0.98), CHUMBO, bevel=0.025)
    for i in range(3):
        caixa("Chassis", (0.04, 0.16, 0.27), (sx * 1.07, -0.34 + i * 0.26, 0.98), ESCURO, (math.radians(-22), 0, 0), 0.012, 1)
    for y in (-0.50, 0.30):
        for z in (0.82, 1.14):
            rebite("Greebles", (sx * 1.065, y, z), "X", 0.03)

# cabine
perfil_x("Chassis", [(-1.55, 1.30), (0.70, 1.30), (0.14, 1.96), (-1.22, 1.96)], 0.96, LARANJA, bevel=0.07, afunila=(1.5, 0.86))


def x_cabine(z):
    return 0.96 * (1.0 - 0.14 * (z - 1.30) / 0.66)


def y_frente(z):
    return 0.70 - 0.56 * (z - 1.30) / 0.66


def y_tras(z):
    return -1.55 + 0.33 * (z - 1.30) / 0.66


def placa(cantos, desloca, mat):
    """Vidro: quatro cantos, com espessura na direcao 'desloca'."""
    d = Vector(desloca)
    v = [Vector(c) for c in cantos] + [Vector(c) + d for c in cantos]
    faces = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return pronto(malha("vidro", v, faces), "Chassis", mat, 0.01, 1)


Z0, Z1 = 1.45, 1.84
# para-brisa e vigia com grade
for yf, sinal in ((y_frente, 1), (y_tras, -1)):
    placa([(-0.74, yf(Z0), Z0), (0.74, yf(Z0), Z0), (0.68, yf(Z1), Z1), (-0.68, yf(Z1), Z1)], (0, sinal * 0.03, 0.02), VIDRO)
    for i in range(4):
        z = Z0 + 0.02 + i * (Z1 - Z0 - 0.04) / 3
        barra((-0.77, yf(z) + sinal * 0.07, z + 0.035), (0.77, yf(z) + sinal * 0.07, z + 0.035), 0.022)
    for x in (-0.76, 0.0, 0.76):
        barra((x, yf(Z0 - 0.05) + sinal * 0.07, Z0 - 0.01), (x * 0.92, yf(Z1 + 0.05) + sinal * 0.07, Z1 + 0.08), 0.03)
# janelas laterais com barras
for sx in (-1, 1):
    for y0a, y0b, y1a, y1b in ((-0.42, 0.42, -0.42, 0.04), (-1.28, -0.56, -1.04, -0.56)):
        placa([(sx * x_cabine(Z0), y0a, Z0), (sx * x_cabine(Z0), y0b, Z0), (sx * x_cabine(Z1), y1b, Z1), (sx * x_cabine(Z1), y1a, Z1)], (sx * 0.025, 0, 0), VIDRO)
        for i in range(3):
            z = 1.52 + i * 0.12
            f = (z - Z0) / (Z1 - Z0)
            x = sx * (x_cabine(z) + 0.06)
            barra((x, y0a + (y1a - y0a) * f - 0.04, z), (x, y0b + (y1b - y0b) * f + 0.04, z), 0.022)
    # alca e retrovisor
    caixa("Greebles", (0.05, 0.20, 0.05), (sx * 1.03, -0.45, 1.24), ACO, bevel=0.015, seg=1)
    barra((sx * 0.96, 0.62, 1.38), (sx * 1.18, 0.60, 1.50), 0.022)
    caixa("Greebles", (0.12, 0.09, 0.15), (sx * 1.21, 0.60, 1.53), CHUMBO, bevel=0.035)

# capo: tomada de ar e grelhas
INC = math.atan2(-0.14, 1.48)


def z_capo(y):
    return 1.36 - 0.14 * (y - 0.66) / 1.48


caixa("Chassis", (0.56, 0.62, 0.18), (0, 1.26, z_capo(1.26) + 0.07), CHUMBO, (INC, 0, 0), 0.05)
caixa("Chassis", (0.62, 0.40, 0.20), (0, 1.30, z_capo(1.30) + 0.24), ACO, (INC, 0, 0), 0.08, frente=(1.08, 1.15))
caixa("Chassis", (0.52, 0.05, 0.13), (0, 1.52, z_capo(1.52) + 0.245), ESCURO, (INC, 0, 0), 0.015)
for x in (-0.15, 0.0, 0.15):
    caixa("Greebles", (0.025, 0.04, 0.14), (x, 1.555, z_capo(1.55) + 0.245), ACO, (INC, 0, 0), 0.006, 1)
for sx in (-1, 1):
    caixa("Chassis", (0.48, 1.00, 0.05), (sx * 0.64, 1.45, z_capo(1.45) + 0.025), CHUMBO, (INC, 0, 0), 0.018)
    for i in range(6):
        y = 1.07 + i * 0.152
        caixa("Greebles", (0.40, 0.065, 0.05), (sx * 0.64, y, z_capo(y) + 0.062), ESCURO, (INC - math.radians(18), 0, 0), 0.012, 1)

# frente: grade, farois duplos e lamina em V
caixa("Chassis", (1.02, 0.10, 0.40), (0, 2.22, 0.98), ESCURO, bevel=0.03)
for i in range(7):
    caixa("Greebles", (0.055, 0.06, 0.38), (-0.42 + i * 0.14, 2.29, 0.98), ACO, bevel=0.012, seg=1)
for sx in (-1, 1):
    caixa("Chassis", (0.40, 0.14, 0.30), (sx * 0.76, 2.22, 1.02), CHUMBO, bevel=0.05)
    for x in (0.67, 0.85):
        cil("Greebles", 0.072, 0.05, (sx * x, 2.30, 1.02), AMBAR, "Y", lados=14)
        aro_anel("Greebles", 0.078, 0.018, (sx * x, 2.31, 1.02), ACO, "Y", 14)
    giro = (0, 0, -sx * math.radians(19))
    caixa("Chassis", (1.34, 0.24, 0.34), (sx * 0.62, 2.43, 0.60), ACO, giro, 0.06)
    caixa("Chassis", (1.30, 0.06, 0.07), (sx * 0.655, 2.555, 0.60), CHUMBO, giro, 0.02)
    for d in (0.20, 0.52, 0.84, 1.16):
        x, y = d * math.cos(math.radians(19)), 2.77 - d * math.sin(math.radians(19))
        cil("Greebles", 0.065, 0.20, (sx * x, y, 0.49), CHUMBO, r2=0.004, rot=(math.radians(-90), 0, -sx * math.radians(19)), lados=8, bevel=0.006)
    barra((sx * 0.55, 2.05, 0.62), (sx * 0.60, 2.42, 0.62), 0.07)
caixa("Chassis", (0.16, 0.22, 0.44), (0, 2.64, 0.62), CHUMBO, bevel=0.06)

# teto: farois de caca e chapa
caixa("Chassis", (1.18, 0.86, 0.07), (0, -0.62, 1.99), CHUMBO, bevel=0.025)
barra((-0.62, 0.02, 2.04), (0.62, 0.02, 2.04), 0.04)
for x in (-0.36, 0.36):
    cil("Greebles", 0.135, 0.22, (x, 0.05, 2.16), CHUMBO, "Y", lados=16, bevel=0.03)
    cil("Greebles", 0.095, 0.03, (x, 0.17, 2.16), AMBAR, "Y", lados=16)
    aro_anel("Greebles", 0.115, 0.022, (x, 0.175, 2.16), ACO, "Y", 16)
for x in (-0.46, -0.16, 0.16, 0.46):
    cil("Greebles", 0.05, 0.20, (x, -1.00, 2.11), ACO, r2=0.004, lados=8, bevel=0.005)
barra((-0.55, -1.15, 2.0), (-0.62, -1.32, 2.72), 0.012, ESCURO)

# traseira: estepe, escapamentos, lanternas e para-choque
antes = {o.name for o in COLECOES["Wheels"].objects}
pneu("Wheels", (0, 0, 0), 1)
estepe = [o for o in COLECOES["Wheels"].objects if o.name not in antes]
bpy.context.view_layer.update()
deita = Matrix.Translation((0, -1.90, 1.52)) @ Matrix.Rotation(-math.pi / 2, 4, "Y") @ Matrix.Scale(0.82, 4)
for o in estepe:
    o.matrix_world = deita @ o.matrix_world
    bpy.context.view_layer.update()
    COLECOES["Wheels"].objects.unlink(o)
    COLECOES["Chassis"].objects.link(o)
caixa("Chassis", (2.16, 0.22, 0.26), (0, -2.38, 0.62), CHUMBO, bevel=0.06)
for sx in (-1, 1):
    caixa("Chassis", (0.36, 0.06, 0.14), (sx * 0.66, -2.28, 1.10), AMBAR, bevel=0.02)
    barra((sx * 0.50, -1.90, 0.60), (sx * 0.50, -2.58, 0.60), 0.11, ACO)
    cil("Greebles", 0.135, 0.14, (sx * 0.50, -2.58, 0.60), CHUMBO, "Y", lados=16)
    cil("Greebles", 0.085, 0.02, (sx * 0.50, -2.655, 0.60), ESCURO, "Y", lados=16)
    barra((sx * 0.84, -2.14, 1.28), (sx * 0.84, -2.18, 1.62), 0.045)
caixa("Chassis", (2.06, 0.34, 0.08), (0, -2.20, 1.66), LARANJA, (math.radians(-12), 0, 0), 0.03)


# ------------------------------------------------------------------ metralhadora giratoria no teto
BASE_MG = Vector((0, -0.55, 2.03))
ALTO = BASE_MG + Vector((0, 0, 0.42))


def pecas_novas(faz):
    antes = {o.name for o in bpy.context.scene.objects}
    faz()
    return [o for o in bpy.context.scene.objects if o.name not in antes]


def _suporte():
    cil("Turret", 0.34, 0.10, BASE_MG + Vector((0, 0, 0.05)), CHUMBO, lados=20, bevel=0.03)
    aro_anel("Turret", 0.30, 0.028, BASE_MG + Vector((0, 0, 0.11)), ACO, "Z", 24)
    cil("Turret", 0.10, 0.30, BASE_MG + Vector((0, 0, 0.24)), ACO, lados=12)


def _arma():
    caixa("Turret", (0.30, 0.66, 0.28), ALTO, CHUMBO, bevel=0.07)
    caixa("Turret", (0.24, 0.34, 0.30), ALTO + Vector((0.30, -0.06, -0.04)), LARANJA, bevel=0.05)
    caixa("Turret", (0.16, 0.12, 0.05), ALTO + Vector((0.17, -0.06, 0.08)), AMBAR, bevel=0.015)
    cil("Turret", 0.13, 0.16, ALTO + Vector((0, 0.40, 0)), ACO, "Y", lados=16)
    for x in (-0.13, 0.13):
        barra(ALTO + Vector((x, -0.34, 0.02)), ALTO + Vector((x, -0.52, -0.06)), 0.035, ACO, "Turret")
    caixa("Turret", (0.66, 0.05, 0.42), ALTO + Vector((0, 0.30, 0.02)), LARANJA, bevel=0.02)


def _canos():
    for k in range(6):
        a = math.tau * k / 6
        d = Vector((math.cos(a) * 0.085, 0, math.sin(a) * 0.085))
        cil("Turret", 0.038, 0.72, ALTO + d + Vector((0, 0.82, 0)), CHUMBO, "Y", lados=8, bevel=0.008)
    for y in (0.62, 1.14):
        aro_anel("Turret", 0.095, 0.028, ALTO + Vector((0, y, 0)), ACO, "Y", 18)


SUPORTE, ARMA, CANOS = pecas_novas(_suporte), pecas_novas(_arma), pecas_novas(_canos)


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
print("MEDIDAS largura=%.2f comprimento=%.2f altura=%.2f zmin=%.3f triangulos=%d" % (mx.x - mn.x, mx.y - mn.y, mx.z, mn.z, tris))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(AQUI, "interceptador.blend"))

# mesmo estudio do tanque
_estudio = _fonte[_fonte.index("cena = bpy.context.scene\n"):_fonte.index("# ------------------------------------------------------------------ exportacao")]
_estudio = _estudio.replace('"tanque_', '"interceptador_').replace("Vector((0, 0, 1.7))", "Vector((0, 0, 1.0))")
_estudio = _estudio.replace("(7.4, 9.0, 5.6)", "(6.4, 7.6, 4.4)").replace("(-7.2, -9.0, 6.2)", "(-6.2, -7.8, 4.8)").replace("(14, 0, 1.9), 6.6", "(14, 0, 1.0), 6.0").replace("(0, -0.001, 14), 7.0", "(0, -0.001, 14), 6.2")
exec(_estudio)

# ------------------------------------------------------------------ exportacao (mesma regra do tanque)
_unir = _fonte[_fonte.index("def unir("):_fonte.index('unir(PECAS_ELO')]
_unir = _unir[:_unir.index("for o in COPIAS:")] + _unir[_unir.index("for nome, c in RODAS.items():"):].replace("for o in PECAS_ELO:\n    o.hide_render = False\n", "")
exec(_unir)
unir(list(COLECOES["Chassis"].objects), "chassi", (0, 0, 0))
torre = unir(SUPORTE, "torre", BASE_MG)
arma = unir(ARMA, "arma_d", ALTO)
canos = unir(CANOS, "canos", ALTO)
for filho, pai in ((arma, torre), (canos, arma)):
    bpy.context.view_layer.update()
    filho.parent = pai
    filho.matrix_parent_inverse = pai.matrix_world.inverted()
unir([o for o in COLECOES["Greebles"].objects if o not in (torre, arma, canos)], "detalhes", (0, 0, 0))
for o in list(cena.objects):
    if o.type != "MESH":
        bpy.data.objects.remove(o)
destino = os.path.join(AQUI, "..", "jogo", "modelos", "interceptador.glb")
bpy.ops.export_scene.gltf(filepath=destino, export_format="GLB", export_yup=True, export_apply=True)
print("EXPORTADO", sorted(o.name for o in cena.objects))
