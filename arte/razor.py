# Razor (quarto carro, nome so de referencia): cupe prateado baixo, mandibula de dentes e dois lanca-chamas.
# Uso: blender --background --python arte/razor.py   (Blender: Z para cima, frente +Y)
# Saidas: arte/razor.blend, arte/renders/razor_*.png, jogo/modelos/razor.glb
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix

AQUI = os.path.dirname(os.path.abspath(__file__))
# mesmos materiais e ferramentas de modelagem do tanque (tudo antes das esteiras)
_fonte = open(os.path.join(AQUI, "tanque.py"), encoding="utf-8").read()
exec(_fonte[:_fonte.index("# ------------------------------------------------------------------ esteiras e rodas")])

PRATA = material("Mat_Armor_Silver", "A3ABB5", 0.95, 0.25)
PRATA_E = material("Mat_Armor_Silver_Dark", "6E757E", 0.92, 0.32)
DENTE = material("Mat_Tooth_Steel", "E9ECEF", 0.85, 0.20)
FERRO = material("Mat_Iron_Dark", "2C2F34", 0.75, 0.48)
VIDRO = material("Mat_Glass_Dark", "141C26", 0.65, 0.10)
COBRE = material("Mat_Burnt_Copper", "B4632C", 0.85, 0.35)
TANQUE = material("Mat_Fuel_Red", "B3261A", 0.35, 0.38)
OSSO = material("Mat_Bone", "D9CDB2", 0.0, 0.62)


def brilha(nome, hexa, cor, forca):
    m = material(nome, hexa, 0.0, 0.3)
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Emission Color"].default_value = (*cor, 1)
    b.inputs["Emission Strength"].default_value = forca
    return m


OLHO = brilha("Mat_Light_Eye", "FF5A1E", (1.0, 0.16, 0.01), 2.6)
LANTERNA = brilha("Mat_Light_Tail", "C4120C", (1.0, 0.01, 0.005), 0.7)
PILOTO = brilha("Mat_Pilot_Blue", "4AA8FF", (0.08, 0.35, 1.0), 2.2)


def barra(a, b, r=0.028, mat=None, grupo="Greebles", lados=8):
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cylinder_add(vertices=lados, radius=r, depth=(b - a).length, location=(a + b) / 2)
    o = bpy.context.object
    o.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    return pronto(o, grupo, mat or FERRO, r * 0.3, 1)


def espinho(base, ponta, r, mat=DENTE, grupo="Greebles", lados=4, achata=1.0):
    """Dente: piramide de 'base' ate 'ponta'."""
    a, b = Vector(base), Vector(ponta)
    bpy.ops.mesh.primitive_cone_add(vertices=lados, radius1=r, radius2=r * 0.05, depth=(b - a).length, location=(a + b) / 2)
    o = bpy.context.object
    o.scale = (achata, 1, 1)
    o.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    return pronto(o, grupo, mat, r * 0.10, 1)


def solido(grupo, cantos, desloca, mat, bevel=0.01, seg=1):
    """Placa: poligono qualquer com espessura na direcao 'desloca'."""
    d, n = Vector(desloca), len(cantos)
    v = [Vector(c) for c in cantos] + [Vector(c) + d for c in cantos]
    faces = [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    return pronto(malha("placa", v, faces), grupo, mat, bevel, seg)


def esculpe(o, fn, ys=(), zs=()):
    """Corta a peca em fatias e move os vertices: da curvas a um perfil reto."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for eixo, lista in ((Vector((0, 1, 0)), ys), (Vector((0, 0, 1)), zs)):
        for p in lista:
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=eixo * p - o.location, plane_no=eixo)
    for v in bm.verts:
        v.co = Vector(fn(*(v.co + o.location))) - o.location
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(o.data)
    bm.free()
    return o


# ------------------------------------------------------------------ rodas (as de tras maiores)
RAIO, EIXO_F, EIXO_T, BIT = 0.53, 1.46, -1.36, 1.08
RODAS, PECAS_RODA = {}, {}


def pneu(centro, lado, larg):
    x, y, z = centro
    torno("Wheels", [(-larg, 0.33), (-larg, 0.45), (-larg + 0.07, 0.505), (larg - 0.07, 0.505), (larg, 0.45), (larg, 0.33)], centro, BORRACHA, "X", 28, 0.02)
    for k in range(18):
        a = math.tau * k / 18
        for dx, da in ((-larg * 0.5, 0.0), (larg * 0.5, math.tau / 36)):
            caixa("Wheels", (larg * 0.94, 0.085, 0.05), (x + dx, y - math.sin(a + da) * 0.505, z + math.cos(a + da) * 0.505), BORRACHA, (a + da, 0, lado * 0.0), 0.014, 1)
    torno("Wheels", [(-larg + 0.04, 0.0), (-larg + 0.04, 0.34), (larg - 0.04, 0.34), (larg - 0.04, 0.29), (larg - 0.16, 0.25), (larg - 0.16, 0.0)] if lado > 0 else
          [(larg - 0.04, 0.0), (larg - 0.04, 0.34), (-larg + 0.04, 0.34), (-larg + 0.04, 0.29), (-larg + 0.16, 0.25), (-larg + 0.16, 0.0)], centro, FERRO, "X", 24, 0.01)
    f = x + lado * (larg - 0.02)
    aro_anel("Wheels", 0.315, 0.028, (f, y, z), PRATA, "X", 28)
    # cinco laminas no aro, como pas de serra
    for k in range(5):
        a = math.tau * k / 5
        c, s = math.cos(a), math.sin(a)
        def p(r, t): return (f - lado * 0.05, y + (c * r - s * t), z + (s * r + c * t))
        solido("Wheels", [p(0.07, -0.055), p(0.30, -0.075), p(0.31, 0.015), p(0.08, 0.055)], (lado * 0.05, 0, 0), PRATA, 0.012)
    cil("Wheels", 0.10, 0.09, (f, y, z), FERRO, "X", lados=12)
    espinho((f + lado * 0.03, y, z), (f + lado * 0.19, y, z), 0.062, lados=6, grupo="Wheels")


for nome, sx, y, larg in (("roda_fe", -1, EIXO_F, 0.19), ("roda_fd", 1, EIXO_F, 0.19), ("roda_te", -1, EIXO_T, 0.25), ("roda_td", 1, EIXO_T, 0.25)):
    antes = {o.name for o in COLECOES["Wheels"].objects}
    centro = (sx * (BIT + (0.04 if y < 0 else 0.0)), y, RAIO)
    pneu(centro, sx, larg)
    PECAS_RODA[nome] = [o for o in COLECOES["Wheels"].objects if o.name not in antes]
    RODAS[nome] = centro


# ------------------------------------------------------------------ carroceria baixa, de capo comprido
def arco_roda(y, r, a0, a1, n=10):
    return [(y + math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r, RAIO + math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r) for i in range(n + 1)]


def suave(a, b, v):
    t = max(0.0, min(1.0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)


def forma(x, y, z):
    """Cintura larga, ombro para dentro, bico afinado e ancas sobre as rodas de tras."""
    k = 1.0 - 0.15 * suave(0.92, 1.24, z) - 0.07 * (1 - suave(0.42, 0.70, z))
    k *= 1.0 - 0.17 * suave(1.55, 2.30, y) - 0.10 * (1 - suave(-2.42, -1.95, y))
    k *= 1.0 - 0.06 * suave(0.75, 0.0, abs(y - 0.05))  # porta cavada
    k *= 1.0 + 0.05 * suave(-0.75, -1.25, y) if y < -0.75 else 1.0
    return (x * k, y, z)


def z_capo(y):
    return 1.17 - 0.20 * ((y - 0.62) / 1.66) ** 1.3 if y > 0.62 else 1.17


def larg_capo(y):
    return abs(forma(1.0, y, 1.1)[0])


perfil_x("Chassis", [(-2.25, 0.36), (2.05, 0.36), (2.20, 0.62), (-2.35, 0.62)], 0.70, FERRO, bevel=0.05)
topo = [(y, z_capo(y)) for y in (2.28, 1.95, 1.55, 1.15, 0.62)]
corpo = [(-2.40, 0.66), (-2.46, 1.00), (-2.36, 1.20), (-1.60, 1.22), (-0.80, 1.17), (0.20, 1.14)] + topo[::-1] + [(2.34, 0.80), (2.22, 0.58)]
corpo += arco_roda(EIXO_F, 0.63, 8, 172) + [(0.78, 0.44), (-0.66, 0.44)] + arco_roda(EIXO_T, 0.64, 8, 172)
o = perfil_x("Chassis", corpo, 1.0, PRATA, bevel=0.045)
esculpe(o, forma, (-2.1, -1.6, -1.1, -0.75, -0.35, 0.05, 0.45, 0.8, 1.15, 1.55, 1.9), (0.62, 0.80, 0.94, 1.08))

for sx in (-1, 1):
    for y, l, x in ((EIXO_F, 0.15, 1.02), (EIXO_T, 0.20, 1.05)):
        perfil_x("Chassis", arco_roda(y, 0.73, 4, 176, 12) + arco_roda(y, 0.615, 176, 4, 12), l, PRATA_E, x=sx * x, bevel=0.03)
        perfil_x("Chassis", arco_roda(y, 0.755, 18, 162, 12) + arco_roda(y, 0.70, 162, 18, 12), 0.035, FERRO, x=sx * (x + l - 0.01), bevel=0.012)
        for a in (30, 62, 118, 150):
            rebite("Greebles", (sx * (x + l + 0.025), y + math.cos(math.radians(a)) * 0.728, RAIO + math.sin(math.radians(a)) * 0.728), "X", 0.028)
    # soleira, grade da porta e friso
    caixa("Chassis", (0.22, 1.30, 0.15), (sx * 0.95, 0.04, 0.45), FERRO, bevel=0.04)
    barra((sx * 1.08, -0.66, 0.42), (sx * 1.08, 0.76, 0.42), 0.045, ACO)
    solido("Chassis", [(sx * 0.955, -0.52, 0.60), (sx * 0.955, 0.50, 0.60), (sx * 0.95, 0.62, 0.98), (sx * 0.95, -0.46, 0.98)], (sx * 0.035, 0, 0), FERRO, 0.02)
    for i in range(7):
        y = -0.42 + i * 0.145
        barra((sx * 1.005, y, 0.63), (sx * 1.0, y + 0.05, 0.95), 0.016, ACO)
    for z in (0.71, 0.87):
        barra((sx * 1.008, -0.48, z), (sx * 1.006, 0.56, z), 0.016, ACO)
    # guelras atras da roda da frente
    for i in range(3):
        caixa("Chassis", (0.05, 0.035, 0.17), (sx * 0.945, 0.66 - i * 0.07, 1.055), FERRO, (math.radians(18), 0, 0), 0.008, 1)
    # escapes laterais em pe, atras da porta (como na referencia)
    for i, (y, h) in enumerate(((-0.62, 1.62), (-0.76, 1.78), (-0.90, 1.94))):
        mangueira([(sx * 1.04, y + 0.22, 0.46), (sx * 1.10, y + 0.06, 0.60), (sx * 1.06, y - 0.06, 1.05), (sx * 1.00, y - 0.20, h - 0.25), (sx * 0.99, y - 0.30, h)], 0.052, COBRE if i == 1 else ACO)
        cil("Greebles", 0.036, 0.02, (sx * 0.99, y - 0.305, h + 0.002), FERRO, rot=(math.radians(22), 0, 0), lados=10)
    # retrovisor
    barra((sx * 0.80, 0.50, 1.18), (sx * 1.02, 0.46, 1.30), 0.02)
    solido("Greebles", [(sx * 0.98, 0.44, 1.24), (sx * 1.20, 0.38, 1.28), (sx * 1.18, 0.38, 1.40), (sx * 0.99, 0.44, 1.38)], (0, 0.07, 0), PRATA_E, 0.02)
    # tres espinhos no para-lama da frente, um pouco para fora
    for i, y in enumerate((1.12, 1.44, 1.76)):
        zb = z_capo(y) - 0.03
        espinho((sx * 0.80, y, zb), (sx * 0.93, y - 0.10, zb + 0.34 - i * 0.04), 0.062, lados=5)
        cil("Greebles", 0.078, 0.045, (sx * 0.80, y, zb + 0.02), FERRO, lados=8)

# ------------------------------------------------------------------ cabine fastback
Z0, Z1 = 1.16, 1.66


def meia_cab(z):
    return 0.80 - 0.19 * (z - Z0) / (Z1 - Z0)


def y_para(z):  # para-brisa
    return 0.60 - 0.72 * (z - Z0) / (Z1 - Z0)


def y_vigia(z):
    return -1.98 + 1.06 * (z - Z0) / (Z1 - Z0)


def cab(x, y, z):
    return (x * meia_cab(min(max(z, Z0), Z1)) / 0.80, y, z)


o = perfil_x("Chassis", [(-2.02, 1.12), (0.66, 1.12), (-0.12, Z1), (-0.50, 1.695), (-0.92, Z1), (-1.50, 1.42)], 0.80, PRATA, bevel=0.05)
esculpe(o, cab, (), (Z0, 1.40))
# para-brisa: vidro atras, metade com venezianas de aco
a, b = 1.23, 1.60
for x0, x1 in ((-0.66, 0.66),):
    f = lambda x, z: x * meia_cab(z) / 0.80
    solido("Chassis", [(f(-0.73, a), y_para(a) + 0.005, a), (f(0.73, a), y_para(a) + 0.005, a), (f(0.71, b), y_para(b) + 0.005, b), (f(-0.71, b), y_para(b) + 0.005, b)], (0, 0.022, 0.016), VIDRO)
for i in range(4):
    z = a + 0.035 + i * 0.095
    caixa("Chassis", (0.66 * meia_cab(z) / 0.8, 0.10, 0.018), (0.36 * meia_cab(z) / 0.8, y_para(z) + 0.055, z + 0.035), PRATA_E, (math.radians(-12), 0, 0), 0.006, 1)
for x in (-0.76, 0.0, 0.76):
    barra((x * meia_cab(a) / 0.8, y_para(a - 0.04) + 0.04, a - 0.02), (x * meia_cab(b) / 0.8, y_para(b + 0.03) + 0.04, b + 0.05), 0.028)
# janelas laterais com grade de barras em pe
for sx in (-1, 1):
    def j(y, z, d=0.0): return (sx * (meia_cab(z) + d), y, z)
    solido("Chassis", [j(0.36, 1.23, -0.01), j(-0.60, 1.23, -0.01), j(-0.60, 1.585, -0.01), j(-0.10, 1.585, -0.01)], (sx * 0.028, 0, 0), VIDRO)
    for i in range(7):
        y = -0.54 + i * 0.125
        z = min(1.60, 1.60 - max(0.0, y + 0.14) * 0.72)
        barra(j(y, 1.21, 0.045), j(y - 0.03, z, 0.045), 0.018, ACO)
    barra(j(0.42, 1.215, 0.04), j(-0.66, 1.215, 0.04), 0.024)
    barra(j(0.42, 1.215, 0.04), j(-0.11, 1.61, 0.04), 0.024)
    barra(j(-0.11, 1.61, 0.04), j(-0.70, 1.61, 0.04), 0.024)
    # placa triangular atras da janela
    solido("Chassis", [j(-0.74, 1.22, 0.0), j(-1.50, 1.22, 0.0), j(-0.98, 1.54, 0.0), j(-0.74, 1.56, 0.0)], (sx * 0.035, 0, 0), PRATA_E, 0.012)
    for p in ((-0.82, 1.28), (-1.32, 1.27), (-0.82, 1.50)):
        rebite("Greebles", j(p[0], p[1], 0.04), "X", 0.024)
# vigia traseira: venezianas de muscle car
for i in range(5):
    z = 1.28 + i * 0.075
    caixa("Chassis", (1.24 * meia_cab(z) / 0.8, 0.17, 0.028), (0, y_vigia(z) - 0.02, z + 0.035), FERRO, (math.radians(6), 0, 0), 0.01, 1)

# ------------------------------------------------------------------ motor saltando do capo, compressor e caveira
Y_M = 1.06
zc = z_capo(Y_M)
caixa("Chassis", (0.62, 0.78, 0.07), (0, Y_M, zc - 0.005), FERRO, (math.radians(-6), 0, 0), 0.02)
caixa("Chassis", (0.36, 0.62, 0.20), (0, Y_M, zc + 0.10), ACO, (math.radians(-4), 0, 0), 0.04)
for sx in (-1, 1):
    for i in range(4):
        y = Y_M - 0.24 + i * 0.16
        mangueira([(sx * 0.14, y, zc + 0.10), (sx * 0.27, y, zc + 0.13), (sx * 0.33, y + 0.01, zc + 0.01)], 0.030, COBRE)
for i in range(6):  # aletas do compressor
    caixa("Greebles", (0.42, 0.035, 0.15), (0, Y_M - 0.25 + i * 0.10, zc + 0.22), PRATA_E, bevel=0.01, seg=1)
caixa("Chassis", (0.34, 0.60, 0.13), (0, Y_M, zc + 0.23), PRATA, bevel=0.03)
cil("Greebles", 0.12, 0.05, (0, Y_M + 0.34, zc + 0.20), FERRO, "Y", lados=16)
caixa("Chassis", (0.46, 0.34, 0.15), (0, Y_M + 0.01, zc + 0.36), PRATA, (math.radians(-5), 0, 0), 0.05, 3, frente=(1.12, 1.15))
for x in (-0.15, 0.0, 0.15):  # tres bocas de ar
    cil("Greebles", 0.066, 0.05, (x, Y_M + 0.185, zc + 0.355), FERRO, "Y", lados=14)
    aro_anel("Greebles", 0.07, 0.014, (x, Y_M + 0.20, zc + 0.355), ACO, "Y", 14)
# venezianas do capo
for sx in (-1, 1):
    for i in range(4):
        y = 1.50 + i * 0.12
        caixa("Greebles", (0.34, 0.05, 0.03), (sx * 0.36, y, z_capo(y) + 0.030), FERRO, (math.radians(-24), 0, 0), 0.008, 1)


# ------------------------------------------------------------------ cara: olhos bravos e boca
for sx in (-1, 1):
    # moldura e farol cortado em diagonal, caindo para o centro
    solido("Chassis", [(sx * 0.28, 2.25, 0.76), (sx * 0.84, 2.16, 0.82), (sx * 0.85, 2.13, 1.00), (sx * 0.28, 2.25, 0.85)], (0, 0.11, 0), FERRO, 0.02)
    solido("Greebles", [(sx * 0.36, 2.35, 0.785), (sx * 0.78, 2.28, 0.835), (sx * 0.79, 2.26, 0.935), (sx * 0.36, 2.35, 0.825)], (0, 0.02, 0), OLHO, 0.008)
    solido("Chassis", [(sx * 0.22, 2.26, 0.865), (sx * 0.88, 2.14, 1.015), (sx * 0.88, 2.10, 1.06), (sx * 0.22, 2.22, 0.93)], (0, 0.17, 0.0), PRATA, 0.02)
caixa("Chassis", (0.50, 0.08, 0.30), (0, 2.31, 0.76), FERRO, bevel=0.02)
for i in range(5):
    barra((-0.18 + i * 0.09, 2.36, 0.64), (-0.18 + i * 0.09, 2.34, 0.89), 0.016, ACO)

# mandibula: lamina curva com dentes grandes em cima e embaixo
def jaw(t, dz=0.0, df=0.0):
    """t de -1 a 1 ao longo da boca."""
    return Vector((t * 1.12, 2.72 - 0.34 * t * t + df, dz))


N = 12
for (z0, z1, esp, mat) in ((0.26, 0.48, 0.10, FERRO), (0.66, 0.80, 0.09, FERRO)):
    v, f = [], []
    for i in range(N + 1):
        t = -1 + 2 * i / N
        for dz, df in ((z0, 0.04), (z1, 0.0), (z1, -esp), (z0, 0.04 - esp)):
            v.append(jaw(t, dz, df))
    for i in range(N):
        for k in range(4):
            a, b = i * 4 + k, i * 4 + (k + 1) % 4
            f.append((a, b, b + 4, a + 4))
    f += [(0, 1, 2, 3), tuple(N * 4 + k for k in range(4))]
    pronto(malha("mandibula", v, f), "Chassis", mat, 0.018, 1)
for i in range(N):  # friso claro que marca a boca
    barra(jaw(-1 + 2 * i / N, 0.495, 0.0), jaw(-1 + 2 * (i + 1) / N, 0.495, 0.0), 0.022, ACO)
for i in range(7):
    t = (i - 3) / 3 * 0.90
    d = Vector((t * 0.42, 1.0, 0)).normalized()
    meio = 1.0 - abs(t)
    p = jaw(t, 0.37, -0.01)
    espinho(p, p + d * (0.40 + 0.14 * meio) + Vector((0, 0, 0.20)), 0.135, achata=0.85)  # de baixo, para cima e para a frente
    cil("Greebles", 0.03, 0.04, jaw(t + 0.15 if i < 6 else t - 0.15, 0.31, 0.045), ACO, "Y", lados=8)
for i in range(6):
    t = (i - 2.5) / 3 * 0.90
    d = Vector((t * 0.42, 1.0, 0)).normalized()
    p = jaw(t, 0.74, -0.02)
    espinho(p, p + d * 0.30 + Vector((0, 0, -0.15)), 0.10, achata=0.85)
for sx in (-1, 1):  # colunas parafusadas com presas, como na primeira referencia
    solido("Chassis", [(sx * 0.44, 2.40, 0.22), (sx * 0.44, 2.80, 0.22), (sx * 0.44, 2.74, 0.94), (sx * 0.44, 2.50, 1.00), (sx * 0.44, 2.36, 0.70)], (sx * 0.12, 0, 0), PRATA_E, 0.03)
    espinho((sx * 0.50, 2.62, 0.93), (sx * 0.50, 2.70, 1.28), 0.075)
    for z in (0.32, 0.84):
        rebite("Greebles", (sx * 0.57, 2.58, z), "X", 0.034)
    barra((sx * 0.50, 2.05, 0.52), (sx * 0.50, 2.50, 0.52), 0.06, ACO)
    # presa do canto, virada para o lado
    espinho(jaw(sx * 1.0, 0.40, -0.05), jaw(sx * 1.0, 0.46, 0.16) + Vector((sx * 0.26, 0, 0)), 0.10)
    barra(jaw(sx * 0.98, 0.44, -0.08), (sx * 0.84, 2.02, 0.56), 0.05, FERRO)
    barra(jaw(sx * 0.95, 0.72, -0.08), (sx * 0.80, 2.05, 0.80), 0.04, FERRO)
# caveira no centro da mandibula de cima
CV = Vector((0, 2.70, 0.915))
antes = {o.name for o in COLECOES["Greebles"].objects}
bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.15, location=CV)
o = bpy.context.object
o.scale = (0.92, 1.05, 1.0)
pronto(o, "Greebles", OSSO, 0.001, 1)
caixa("Greebles", (0.16, 0.12, 0.10), CV + Vector((0, 0.075, -0.12)), OSSO, bevel=0.025, seg=2, topo=(1.15, 1.1))
for sx in (-1, 1):
    cil("Greebles", 0.040, 0.05, CV + Vector((sx * 0.060, 0.135, 0.0)), FERRO, "Y", lados=10)
    cil("Greebles", 0.013, 0.06, CV + Vector((sx * 0.060, 0.140, 0.0)), OLHO, "Y", lados=8, bevel=0.002)
cil("Greebles", 0.018, 0.05, CV + Vector((0, 0.145, -0.065)), FERRO, "Y", lados=3, bevel=0.002)
for i in range(4):
    caixa("Greebles", (0.026, 0.02, 0.045), CV + Vector((-0.051 + i * 0.034, 0.138, -0.135)), DENTE, bevel=0.005, seg=1)
cil("Chassis", 0.05, 0.14, CV + Vector((0, -0.03, -0.20)), FERRO, lados=10)
for o in [o for o in COLECOES["Greebles"].objects if o.name not in antes]:
    o.location = CV + (o.location - CV) * 0.78
    o.scale = (0.78, 0.78, 0.78)

# ------------------------------------------------------------------ traseira: aerofolio, lanternas e escapes
caixa("Chassis", (1.50, 0.16, 0.20), (0, -2.46, 0.62), FERRO, bevel=0.05)
for x in (-0.18, -0.06, 0.06, 0.18):  # difusor
    solido("Chassis", [(x, -2.30, 0.34), (x, -2.62, 0.46), (x, -2.62, 0.56), (x, -2.30, 0.56)], (0.022, 0, 0), ACO, 0.006)
for x in (-0.78, -0.26, 0.26, 0.78):
    rebite("Greebles", (x, -2.475, 0.82), "Y", 0.026)
caixa("Chassis", (0.44, 0.04, 0.12), (0, -2.475, 0.81), PRATA_E, bevel=0.02)
caixa("Chassis", (1.36, 0.05, 0.16), (0, -2.46, 0.98), FERRO, bevel=0.02)
for sx in (-1, 1):
    for i in range(3):
        caixa("Chassis", (0.13, 0.05, 0.10), (sx * (0.30 + i * 0.165), -2.485, 0.98), LANTERNA, bevel=0.015)
    barra((sx * 0.42, -2.10, 0.50), (sx * 0.42, -2.62, 0.52), 0.085, ACO)
    cil("Greebles", 0.112, 0.16, (sx * 0.42, -2.62, 0.52), COBRE, "Y", lados=16)
    cil("Greebles", 0.078, 0.02, (sx * 0.42, -2.705, 0.52), FERRO, "Y", lados=16)
    # suportes do aerofolio
    solido("Chassis", [(sx * 0.60, -1.98, 1.18), (sx * 0.60, -2.18, 1.18), (sx * 0.60, -2.46, 1.62), (sx * 0.60, -2.32, 1.66)], (sx * 0.05, 0, 0), FERRO, 0.012)
    solido("Chassis", [(sx * 0.98, -2.16, 1.60), (sx * 0.98, -2.62, 1.54), (sx * 0.98, -2.66, 1.84), (sx * 0.98, -2.28, 1.80)], (sx * 0.035, 0, 0), PRATA_E, 0.012)
    for y in (-2.50, -2.34):
        espinho((sx * 1.0, y, 1.80), (sx * 1.02, y - 0.06, 1.98), 0.035, lados=5)
caixa("Chassis", (1.98, 0.36, 0.055), (0, -2.40, 1.66), PRATA, (math.radians(-9), 0, 0), 0.022)
caixa("Chassis", (1.96, 0.05, 0.10), (0, -2.58, 1.72), FERRO, (math.radians(-9), 0, 0), 0.015)

# ------------------------------------------------------------------ torre: dois lanca-chamas e os tambores de combustivel
BASE_T = Vector((0, -0.50, 1.70))
ALTO = BASE_T + Vector((0, 0.02, 0.36))
AFASTA = 0.27


def novas(faz, *a):
    antes = {o.name for o in bpy.context.scene.objects}
    faz(*a)
    return [o for o in bpy.context.scene.objects if o.name not in antes]


def _suporte():
    cil("Turret", 0.34, 0.08, BASE_T + Vector((0, 0, 0.03)), FERRO, lados=24, bevel=0.02)
    aro_anel("Turret", 0.30, 0.026, BASE_T + Vector((0, 0, 0.08)), ACO, "Z", 28)
    cil("Turret", 0.13, 0.26, BASE_T + Vector((0, 0, 0.18)), FERRO, lados=12, r2=0.09)
    caixa("Turret", (0.30, 0.20, 0.10), ALTO + Vector((0, 0, -0.05)), PRATA_E, bevel=0.03)
    # dois tambores deitados atras, com cintas
    for sx in (-1, 1):
        c = ALTO + Vector((sx * 0.155, -0.46, 0.05))
        torno("Turret", [(-0.30, 0.0), (-0.28, 0.08), (-0.22, 0.135), (0.22, 0.135), (0.28, 0.08), (0.30, 0.0)], c, TANQUE, "Y", 18, 0.012)
        for dy in (-0.14, 0.14):
            aro_anel("Turret", 0.138, 0.016, c + Vector((0, dy, 0)), FERRO, "Y", 18)
        cil("Turret", 0.035, 0.07, c + Vector((0, -0.32, 0)), ACO, "Y", lados=8)
    caixa("Turret", (0.16, 0.62, 0.06), ALTO + Vector((0, -0.30, -0.08)), FERRO, bevel=0.02)


def _arma(sx):
    c = ALTO + Vector((sx * AFASTA, 0.06, 0.04))
    caixa("Turret", (0.17, 0.42, 0.19), c, PRATA, bevel=0.035)
    caixa("Turret", (0.12, 0.20, 0.05), c + Vector((0, -0.02, 0.11)), FERRO, bevel=0.015)
    cil("Turret", 0.052, 0.80, c + Vector((0, 0.54, 0)), FERRO, "Y", lados=12)
    # camisa perfurada (referencia 1)
    torno("Turret", [(-0.26, 0.060), (-0.26, 0.088), (0.22, 0.088), (0.26, 0.070), (0.26, 0.060)], c + Vector((0, 0.50, 0)), ACO, "Y", 18, 0.008)
    for i in range(4):
        for k in range(6):
            a = math.tau * (k + 0.5 * (i % 2)) / 6
            e = Vector((math.cos(a), 0, math.sin(a)))
            o = cil("Turret", 0.024, 0.012, c + Vector((0, 0.31 + i * 0.115, 0)) + e * 0.087, FERRO, rot=e.to_track_quat("Z", "Y").to_euler(), lados=8, bevel=0.001)
    # boca larga queimada e a chama piloto
    torno("Turret", [(-0.10, 0.052), (-0.10, 0.075), (0.10, 0.125), (0.12, 0.105), (-0.04, 0.045)], c + Vector((0, 0.94, 0)), COBRE, "Y", 18, 0.008)
    barra(c + Vector((0, 0.22, -0.12)), c + Vector((0, 0.98, -0.135)), 0.016, ACO, "Turret")
    cil("Turret", 0.024, 0.05, c + Vector((0, 1.0, -0.135)), PILOTO, "Y", lados=8, bevel=0.004)
    mangueira([c + Vector((0, -0.20, 0.0)), c + Vector((sx * 0.07, -0.32, -0.02)), c + Vector((-sx * 0.03, -0.44, 0.0)), c + Vector((-sx * 0.11, -0.46, 0.0))], 0.030, BORRACHA, "Turret")
    espinho(c + Vector((sx * 0.08, 0.05, 0)), c + Vector((sx * 0.24, 0.10, 0.02)), 0.05, grupo="Turret")


SUPORTE = novas(_suporte)
ARMAS = {"arma_e": (novas(_arma, -1), ALTO + Vector((-AFASTA, 0.06, 0.04))), "arma_d": (novas(_arma, 1), ALTO + Vector((AFASTA, 0.06, 0.04)))}
print("BOCA na torre (x, y, z do jogo): %.3f %.3f %.3f" % (AFASTA, ALTO.z + 0.04 - BASE_T.z, -(ALTO.y + 0.06 + 1.06 - BASE_T.y)))


# ------------------------------------------------------------------ medidas, fonte .blend e renders
_medidas = _fonte[_fonte.index("def medidas():"):_fonte.index("mn, mx, tris = medidas()")]
exec(_medidas)
bpy.context.view_layer.update()
mn, mx, tris = medidas()
print("MEDIDAS largura=%.2f comprimento=%.2f altura=%.2f zmin=%.3f frente=%.2f tras=%.2f triangulos=%d" % (mx.x - mn.x, mx.y - mn.y, mx.z, mn.z, mx.y, mn.y, tris))
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(AQUI, "razor.blend"))

# mesmo estudio do tanque
_estudio = _fonte[_fonte.index("cena = bpy.context.scene\n"):_fonte.index("# ------------------------------------------------------------------ exportacao")]
_estudio = _estudio.replace('"tanque_', '"razor_').replace("Vector((0, 0, 1.7))", "Vector((0, 0.1, 0.85))")
_estudio = _estudio.replace("(7.4, 9.0, 5.6)", "(5.6, 7.6, 3.4)").replace("(-7.2, -9.0, 6.2)", "(-5.6, -7.6, 4.4)").replace("(14, 0, 1.9), 6.6", "(14, 0.1, 0.85), 6.4").replace("(0, -0.001, 14), 7.0", "(0, 0.099, 14), 6.6")
exec(_estudio)

# ------------------------------------------------------------------ exportacao (mesma regra do tanque)
_unir = _fonte[_fonte.index("def unir("):_fonte.index('unir(PECAS_ELO')]
_unir = _unir[:_unir.index("for o in COPIAS:")] + _unir[_unir.index("for nome, c in RODAS.items():"):].replace("for o in PECAS_ELO:\n    o.hide_render = False\n", "")
exec(_unir)
unir(list(COLECOES["Chassis"].objects), "chassi", (0, 0, 0))
torre = unir(SUPORTE, "torre", BASE_T)
for nome, (pecas, c) in ARMAS.items():
    arma = unir(pecas, nome, c)
    bpy.context.view_layer.update()
    arma.parent = torre
    arma.matrix_parent_inverse = torre.matrix_world.inverted()
unir(list(COLECOES["Greebles"].objects), "detalhes", (0, 0, 0))
for o in list(cena.objects):
    if o.type != "MESH":
        bpy.data.objects.remove(o)
destino = os.path.join(AQUI, "..", "jogo", "modelos", "razor.glb")
bpy.ops.export_scene.gltf(filepath=destino, export_format="GLB", export_yup=True, export_apply=True)
print("EXPORTADO", sorted(o.name for o in cena.objects))
