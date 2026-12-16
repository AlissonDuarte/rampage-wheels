# Modela o buggy de arena no Blender e exporta para o jogo.
# Uso: blender --background --python arte/carro.py
# Blender: Z para cima, frente do carro em +Y (vira -Z no Godot).
# Estrutura, nos, pivos e pecas 100% originais; acabamento PBR (secao 3.1), normais ponderadas e textura assada (AO + quinas + poeira).
import bpy, math, os
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)


def srgb_lin(c):
    x = c / 255.0
    return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4


MATS_INFO = {}


def mat(nome, cor, metal=0.0, rug=0.5, brilho=0.0, coat=None, spec=0.5, k_quina=0.13, k_poeira=0.10):
    m = bpy.data.materials.new(nome)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    lin = tuple(srgb_lin(c) for c in cor)
    b.inputs["Base Color"].default_value = (*lin, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rug
    if "Specular IOR Level" in b.inputs:
        b.inputs["Specular IOR Level"].default_value = spec
    if coat and "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat[0]
        b.inputs["Coat Roughness"].default_value = coat[1]
    if brilho:
        b.inputs["Emission Color"].default_value = (*lin, 1.0)
        b.inputs["Emission Strength"].default_value = brilho
    MATS_INFO[nome] = {
        "mat": m,
        "srgb": cor,
        "lin": lin,
        "emissivo": brilho > 0.0,
        "k_quina": k_quina,
        "k_poeira": k_poeira,
    }
    return m


PINTURA = mat("pintura", (30, 92, 214), metal=0.12, rug=0.40, coat=(0.65, 0.16), k_quina=0.16, k_poeira=0.09)
PINTURA2 = mat("pintura_escura", (24, 62, 148), metal=0.12, rug=0.44, coat=(0.45, 0.20), k_quina=0.17, k_poeira=0.09)
ESCURO = mat("chassi", (62, 70, 84), metal=0.86, rug=0.38, k_quina=0.14, k_poeira=0.08)
BORRACHA = mat("borracha", (29, 31, 36), metal=0.00, rug=0.90, spec=0.35, k_quina=0.08, k_poeira=0.13)
ACO = mat("aco", (180, 188, 198), metal=0.90, rug=0.28, k_quina=0.11, k_poeira=0.05)
FERRUGEM = mat("bronze", (172, 110, 64), metal=0.85, rug=0.35, k_quina=0.12, k_poeira=0.06)
LARANJA = mat("laranja", (244, 142, 30), metal=0.10, rug=0.38, coat=(0.62, 0.16), k_quina=0.13, k_poeira=0.07)
VIDRO = mat("visor", (102, 212, 255), metal=0.00, rug=0.10, coat=(0.70, 0.08), k_quina=0.09, k_poeira=0.02)
FAROL = mat("farol", (255, 236, 176), metal=0.00, rug=0.20, brilho=3.0)
LANTERNA = mat("lanterna", (255, 52, 36), metal=0.00, rug=0.20, brilho=2.4)


def _marcar_quinas(me, planos_orig, seg_usado):
    att = me.attributes.get("quina") or me.attributes.new(name="quina", type="FLOAT", domain="CORNER")
    if not planos_orig:
        for i in range(len(me.loops)):
            att.data[i].value = 0.0
        return
    eh_orig = [False] * len(me.polygons)
    v_toca_orig = [False] * len(me.vertices)
    for pi, p in enumerate(me.polygons):
        pn = p.normal
        pc = p.center
        for n0, d0 in planos_orig:
            if pn.dot(n0) > 0.9992 and abs(n0.dot(pc) - d0) < 1.5e-4:
                eh_orig[pi] = True
                for vi in p.vertices:
                    v_toca_orig[vi] = True
                break
    for pi, p in enumerate(me.polygons):
        if eh_orig[pi]:
            for li in p.loop_indices:
                att.data[li].value = 0.0
        elif seg_usado >= 2:
            for li in p.loop_indices:
                vi = me.loops[li].vertex_index
                att.data[li].value = 0.0 if v_toca_orig[vi] else 1.0
        else:
            for li in p.loop_indices:
                att.data[li].value = 0.55


def _fim(o, material, liso=52, pesar=False):
    o.data.materials.clear()
    o.data.materials.append(material)
    if not o.data.attributes.get("quina"):
        _marcar_quinas(o.data, None, 0)
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.set_sharp_from_angle(angle=math.radians(liso))
    if pesar:
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        wn = o.modifiers.new("wn", "WEIGHTED_NORMAL")
        wn.mode = "FACE_AREA"
        wn.weight = 100
        wn.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier="wn")
    return o


def _aplicar(o, bevel=0.0, seg=2, micro_um_seg=False):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel:
        me = o.data
        planos = [(p.normal.copy(), p.normal.dot(p.center)) for p in me.polygons]
        s_ef = 1 if (micro_um_seg and max(o.dimensions) < 0.32) else seg
        md = o.modifiers.new("b", "BEVEL")
        md.width = bevel
        md.segments = s_ef
        md.limit_method = "ANGLE"
        md.angle_limit = math.radians(30)
        bpy.ops.object.modifier_apply(modifier="b")
        _marcar_quinas(o.data, planos, s_ef)
    return o


def caixa(tam, pos, material, rot=(0, 0, 0), bevel=0.05, afunila=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=pos)
    o = bpy.context.object
    if afunila:  # estreita a face da frente: (largura, altura)
        for v in o.data.vertices:
            if v.co.y > 0:
                v.co.x *= afunila[0]
                v.co.z *= afunila[1]
    o.scale = tam
    o.rotation_euler = rot
    _aplicar(o, bevel, 2, micro_um_seg=(material == BORRACHA))
    return _fim(o, material, 52, pesar=True)


def cil(r, comp, pos, material, eixo="Z", r2=None, lados=20, bevel=0.02, rot=None):
    bpy.ops.mesh.primitive_cone_add(vertices=lados, radius1=r, radius2=r if r2 is None else r2, depth=comp, location=pos)
    o = bpy.context.object
    o.rotation_euler = rot if rot else {"Z": (0, 0, 0), "X": (0, math.pi / 2, 0), "Y": (-math.pi / 2, 0, 0)}[eixo]
    _aplicar(o, bevel, 2)
    return _fim(o, material, 52, pesar=True)


def anel(R, r, pos, material, eixo="Y"):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=28 if R > 0.2 else 14, minor_segments=6, location=pos)
    o = bpy.context.object
    o.rotation_euler = {"Z": (0, 0, 0), "X": (0, math.pi / 2, 0), "Y": (math.pi / 2, 0, 0)}[eixo]
    _aplicar(o)
    return _fim(o, material, 68)


def bola(r, pos, material, escala=(1, 1, 1)):
    if r < 0.07:  # rebites
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=r, location=pos)
    else:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=r, location=pos)
    o = bpy.context.object
    o.scale = escala
    _aplicar(o)
    return _fim(o, material, 68)


def tubo(pontos, r, material):
    cur = bpy.data.curves.new("t", "CURVE")
    cur.dimensions = "3D"
    cur.bevel_depth = r
    cur.bevel_resolution = 1
    cur.use_fill_caps = True
    sp = cur.splines.new("BEZIER")
    sp.bezier_points.add(len(pontos) - 1)
    for i, p in enumerate(pontos):
        bp = sp.bezier_points[i]
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    cur.resolution_u = 5
    o = bpy.data.objects.new("tubo", cur)
    bpy.context.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.convert(target="MESH")
    return _fim(bpy.context.object, material, 68)


def juntar(objs, nome, origem=(0, 0, 0)):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = nome
    bpy.context.scene.cursor.location = origem
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    return o


def novos(antes):
    return [o for o in bpy.context.scene.objects if o.name not in antes and o.type == "MESH"]


def marcar():
    return {o.name for o in bpy.context.scene.objects}


# ------------------------------------------------------------------ carroceria
antes = marcar()
# chassi e longarinas
caixa((1.15, 2.9, 0.22), (0, -0.05, 0.56), ESCURO)
for x in (-0.62, 0.62):
    tubo([(x, -1.55, 0.6), (x, -0.6, 0.5), (x, 0.7, 0.5), (x * 0.8, 1.65, 0.62)], 0.07, ESCURO)
# casco: bloco central abaulado e capo afunilado
caixa((1.34, 1.55, 0.5), (0, -0.3, 0.9), PINTURA, bevel=0.17)
caixa((1.16, 0.85, 0.42), (0, 0.66, 0.92), PINTURA, (math.radians(-7), 0, 0), 0.14, (0.78, 0.82))
caixa((0.3, 0.8, 0.06), (0, 0.68, 1.16), LARANJA, (math.radians(-7), 0, 0), 0.02)
# tampa do motor traseiro com aletas
caixa((1.05, 0.72, 0.36), (0, -1.28, 1.03), PINTURA2, bevel=0.1)
for i in range(5):
    caixa((0.82, 0.06, 0.05), (0, -1.54 + i * 0.13, 1.23), ESCURO, bevel=0.01)
# cofres laterais com frestas e rebites
for s in (-1, 1):
    caixa((0.36, 1.15, 0.36), (s * 0.82, -0.25, 0.78), PINTURA2, bevel=0.1)
    for i in range(4):
        caixa((0.04, 0.1, 0.24), (s * 1.01, -0.55 + i * 0.2, 0.79), ESCURO, (math.radians(18), 0, 0), 0.008)
    for y in (-0.76, 0.26):
        for z in (0.66, 0.9):
            bola(0.028, (s * 1.0, y, z), ACO)
    caixa((0.05, 0.9, 0.06), (s * 1.0, -0.25, 0.97), LARANJA, bevel=0.01)

# motor-turbina na frente
cil(0.43, 0.62, (0, 1.36, 0.88), PINTURA, "Y", bevel=0.05)
cil(0.44, 0.34, (0, 1.82, 0.88), FERRUGEM, "Y", r2=0.37, bevel=0.03)
for y, R in ((1.1, 0.445), (1.64, 0.455), (1.99, 0.37)):
    anel(R, 0.045, (0, y, 0.88), ACO)
cil(0.31, 0.06, (0, 1.99, 0.88), ESCURO, "Y")
for k in range(8):
    a = math.tau * k / 8
    caixa((0.07, 0.04, 0.27), (math.sin(a) * 0.15, 2.02, 0.88 + math.cos(a) * 0.15), ACO, (math.radians(14), a, 0), 0.008)
cil(0.09, 0.14, (0, 2.06, 0.88), LARANJA, "Y", r2=0.02)
for k in range(12):
    a = math.tau * k / 12
    bola(0.025, (math.sin(a) * 0.44, 1.2, 0.88 + math.cos(a) * 0.44), ACO)
# mangueiras do motor
for s in (-1, 1):
    tubo([(s * 0.3, 0.55, 1.12), (s * 0.55, 0.95, 1.3), (s * 0.45, 1.35, 1.2), (s * 0.34, 1.5, 1.02)], 0.055, ACO)
    tubo([(s * 0.5, 0.35, 0.95), (s * 0.72, 0.85, 0.8), (s * 0.4, 1.2, 0.62)], 0.045, ESCURO)
# farois e para-choque
for s in (-1, 1):
    cil(0.14, 0.16, (s * 0.58, 1.2, 1.12), ACO, "Y")
    bola(0.11, (s * 0.58, 1.28, 1.12), FAROL, (1, 0.5, 1))
    tubo([(s * 0.3, 1.45, 0.55), (s * 0.45, 1.85, 0.48), (s * 0.22, 2.12, 0.48)], 0.06, ESCURO)
tubo([(-0.24, 2.12, 0.48), (0, 2.16, 0.48), (0.24, 2.12, 0.48)], 0.06, ESCURO)

# gaiola de protecao e cabine
caixa((0.86, 0.6, 0.1), (0, -0.02, 1.17), ESCURO, bevel=0.03)
for s in (-1, 1):
    tubo([(s * 0.55, 0.45, 1.05), (s * 0.5, 0.22, 1.6), (s * 0.48, -0.35, 1.66), (s * 0.55, -0.95, 1.12)], 0.05, ACO)
tubo([(-0.5, 0.22, 1.6), (0, 0.24, 1.66), (0.5, 0.22, 1.6)], 0.045, ACO)
# para-brisa baixo
caixa((0.8, 0.05, 0.22), (0, 0.33, 1.27), VIDRO, (math.radians(28), 0, 0), 0.02)
# motorista
bola(0.24, (0, -0.02, 1.43), LARANJA, (1, 1, 0.95))
caixa((0.34, 0.1, 0.11), (0, 0.19, 1.44), VIDRO, bevel=0.04)
caixa((0.46, 0.3, 0.2), (0, -0.04, 1.18), ESCURO, bevel=0.08)
for s in (-1, 1):
    tubo([(s * 0.2, -0.02, 1.22), (s * 0.28, 0.14, 1.17), (s * 0.12, 0.27, 1.19)], 0.055, PINTURA2)
anel(0.12, 0.02, (0, 0.3, 1.2), ESCURO)

# para-lamas e suspensao
for s in (-1, 1):
    for y, R, z, x in ((1.12, 0.74, 0.62, 1.24), (-1.12, 0.87, 0.74, 1.3)):
        ang = [math.radians(a) for a in (38, 62, 90, 118, 142)]
        for i in range(len(ang) - 1):
            am = (ang[i] + ang[i + 1]) / 2
            comp = R * (ang[i + 1] - ang[i]) * 1.06
            caixa((0.56, comp, 0.07), (s * x, y + math.cos(am) * R, z + math.sin(am) * R), PINTURA, (am - math.pi / 2, 0, 0), 0.025)
        tubo([(s * 0.55, y * 0.7, 0.95), (s * 0.9, y, z + R - 0.05)], 0.045, ESCURO)
        # braco e amortecedor com mola
        tubo([(s * 0.4, y, 0.55), (s * 1.0, y, z)], 0.075, ACO)
        a, b = Vector((s * 0.55, y * 0.86, 1.05)), Vector((s * 0.95, y, z + 0.04))
        tubo([a, b], 0.04, ACO)
        d = b - a
        for k in range(6):
            o = anel(0.085, 0.022, a + d * (0.18 + k * 0.125), LARANJA, "Z")
            o.rotation_mode = "QUATERNION"
            o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())

# escapamentos e lanternas
for s in (-1, 1):
    tubo([(s * 0.35, -1.0, 1.0), (s * 0.66, -1.35, 1.1), (s * 0.6, -1.8, 1.0), (s * 0.6, -2.02, 0.95)], 0.1, ACO)
    cil(0.135, 0.24, (s * 0.6, -2.06, 0.95), FERRUGEM, "Y")
    cil(0.085, 0.05, (s * 0.6, -2.19, 0.95), ESCURO, "Y")
    caixa((0.18, 0.06, 0.1), (s * 0.36, -1.66, 1.08), LANTERNA, bevel=0.02)
# antena
tubo([(-0.45, -1.35, 1.2), (-0.48, -1.45, 1.9), (-0.55, -1.7, 2.4)], 0.015, ESCURO)
bola(0.06, (-0.55, -1.7, 2.4), LARANJA)

corpo = juntar(novos(antes), "corpo")

# ------------------------------------------------------------------ torre do atirador
antes = marcar()
base = Vector((0, -0.82, 1.32))
cil(0.46, 0.12, base, ACO, lados=32)
for k in range(10):
    a = math.tau * k / 10
    bola(0.028, base + Vector((math.cos(a) * 0.41, math.sin(a) * 0.41, 0.07)), ESCURO)
cil(0.3, 0.3, base + Vector((0, 0, 0.19)), PINTURA2, r2=0.25)
# atirador: tronco, capacete e viseira
caixa((0.44, 0.3, 0.42), base + Vector((0, 0, 0.5)), PINTURA, bevel=0.12)
bola(0.22, base + Vector((0, 0.0, 0.88)), PINTURA)
caixa((0.3, 0.1, 0.09), base + Vector((0, 0.18, 0.88)), VIDRO, bevel=0.035)
caixa((0.06, 0.34, 0.14), base + Vector((0, -0.04, 1.1)), LARANJA, bevel=0.025)
torre = juntar(novos(antes), "torre", base)
# dois lanca-foguetes em bracos laterais; cada um e uma peca propria (recuo e recarga no jogo)
for s, lado in ((-1, "e"), (1, "d")):
    antes = marcar()
    ombro = base + Vector((s * 0.2, 0, 0.58))
    c = base + Vector((s * 0.82, 0.08, 0.72))
    tubo([ombro, base + Vector((s * 0.46, -0.06, 0.50)), c + Vector((-s * 0.2, -0.05, -0.08))], 0.07, ACO)
    cil(0.21, 1.15, c, PINTURA2, "Y", bevel=0.04)
    for y in (-0.42, 0.12, 0.50):
        anel(0.218, 0.032, c + Vector((0, y, 0)), ACO)
    cil(0.21, 0.22, c + Vector((0, -0.68, 0)), ESCURO, "Y", r2=0.29)
    # ogiva do foguete aparecendo na boca
    cil(0.15, 0.14, c + Vector((0, 0.62, 0)), ACO, "Y", lados=16)
    cil(0.14, 0.34, c + Vector((0, 0.85, 0)), LARANJA, "Y", r2=0.015, lados=16)
    caixa((0.07, 0.3, 0.12), c + Vector((0, -0.05, 0.27)), ESCURO, bevel=0.025)
    bola(0.045, c + Vector((0, 0.12, 0.34)), VIDRO)
    caixa((0.1, 0.16, 0.24), c + Vector((0, -0.1, -0.27)), ESCURO, bevel=0.03)
    arma = juntar(novos(antes), "arma_" + lado, c)
    arma.parent = torre
    arma.matrix_parent_inverse = torre.matrix_world.inverted()


# ------------------------------------------------------------------ rodas
def roda(nome, centro, R, largura, lado):
    antes = marcar()
    c = Vector(centro)
    # pneu: perfil girado em torno do eixo X
    perfil = [(-0.5, 0.60), (-0.52, 0.78), (-0.46, 0.91), (-0.30, 0.955), (0.0, 0.965), (0.30, 0.955), (0.46, 0.91), (0.52, 0.78), (0.5, 0.60), (0.36, 0.56), (-0.36, 0.56)]
    n = 28
    verts, faces = [], []
    for i in range(n):
        a = math.tau * i / n
        for px, pr in perfil:
            verts.append((c.x + px * largura, c.y + math.cos(a) * pr * R, c.z + math.sin(a) * pr * R))
    m = len(perfil)
    for i in range(n):
        j = (i + 1) % n
        for k in range(m):
            l = (k + 1) % m
            faces.append((i * m + k, i * m + l, j * m + l, j * m + k))
    me = bpy.data.meshes.new(nome)
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new("pneu", me)
    bpy.context.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    _fim(o, BORRACHA, 48)
    # cravos em V
    for i in range(18):
        a = math.tau * i / 18
        for s in (-1, 1):
            a2 = a + s * 0.05
            caixa((largura * 0.46, R * 0.16, R * 0.11), (c.x + s * largura * 0.23, c.y + math.cos(a2) * R * 0.975, c.z + math.sin(a2) * R * 0.975), BORRACHA, (a2 - math.pi / 2, 0, s * 0.35), 0.022)
    # aro, raios e cubo do lado de fora
    fora = c.x + lado * largura * 0.40
    cil(R * 0.57, largura * 0.62, c, ESCURO, "X", lados=28)
    anel(R * 0.55, R * 0.055, (fora + lado * 0.03, c.y, c.z), ACO, "X")
    for k in range(6):
        a = math.tau * k / 6
        caixa((0.07, R * 0.11, R * 0.46), (fora + lado * 0.02, c.y - math.sin(a) * R * 0.28, c.z + math.cos(a) * R * 0.28), PINTURA, (a, 0, 0), 0.02)
        bola(0.03, (fora + lado * 0.07, c.y + math.cos(a + 0.5) * R * 0.17, c.z + math.sin(a + 0.5) * R * 0.17), ACO)
    cil(R * 0.2, 0.14, (fora + lado * 0.05, c.y, c.z), ACO, "X", lados=16)
    cil(R * 0.09, 0.2, (fora + lado * 0.1, c.y, c.z), LARANJA, "X", lados=12)
    return juntar(novos(antes), nome, c)


roda("roda_fe", (-1.24, 1.12, 0.62), 0.62, 0.52, -1)
roda("roda_fd", (1.24, 1.12, 0.62), 0.62, 0.52, 1)
roda("roda_te", (-1.32, -1.12, 0.74), 0.74, 0.62, -1)
roda("roda_td", (1.32, -1.12, 0.74), 0.74, 0.62, 1)

# ------------------------------------------------------------------ textura assada (AO nas frestas + realce sutil nas quinas + poeira)
RES = 2048
malhas = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in malhas:
    if not o.data.uv_layers:
        o.data.uv_layers.new(name="UVMap")

bpy.ops.object.select_all(action="DESELECT")
for o in malhas:
    o.select_set(True)
bpy.context.view_layer.objects.active = malhas[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_mode(type="FACE")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(76), island_margin=0.0015, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")

atlas = bpy.data.images.new("carro_acabamento", width=RES, height=RES, alpha=False)
atlas.colorspace_settings.name = "sRGB"
atlas.generated_color = (0.12, 0.20, 0.42, 1.0)

QUENTE = tuple(srgb_lin(c) for c in (255, 232, 207))  # #FFE8CF
AREIA = tuple(srgb_lin(c) for c in (216, 168, 115))   # #D8A873

NAO_EMISSIVOS = ("pintura", "pintura_escura", "borracha", "aco", "chassi", "laranja", "bronze", "visor")
orig_links = {}
for m_nome in NAO_EMISSIVOS:
    info = MATS_INFO[m_nome]
    m = info["mat"]
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    out = nt.nodes["Material Output"]

    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sep_p = nt.nodes.new("ShaderNodeSeparateXYZ")
    sep_n = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Position"], sep_p.inputs["Vector"])
    nt.links.new(geo.outputs["Normal"], sep_n.inputs["Vector"])

    ao_ext = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao_ext.samples = 48
    ao_ext.inside = False
    ao_ext.only_local = False
    ao_ext.inputs["Distance"].default_value = 0.38
    ao_map = nt.nodes.new("ShaderNodeMapRange")
    ao_map.clamp = True
    ao_map.inputs["From Min"].default_value = 0.05
    ao_map.inputs["From Max"].default_value = 0.96
    ao_map.inputs["To Min"].default_value = 0.54
    ao_map.inputs["To Max"].default_value = 1.00
    nt.links.new(ao_ext.outputs["AO"], ao_map.inputs["Value"])

    gz_map = nt.nodes.new("ShaderNodeMapRange")
    gz_map.clamp = True
    gz_map.inputs["From Min"].default_value = 0.22
    gz_map.inputs["From Max"].default_value = 1.75
    gz_map.inputs["To Min"].default_value = 0.90
    gz_map.inputs["To Max"].default_value = 1.05
    nt.links.new(sep_p.outputs["Z"], gz_map.inputs["Value"])

    mul_ag = nt.nodes.new("ShaderNodeMath")
    mul_ag.operation = "MULTIPLY"
    nt.links.new(ao_map.outputs["Result"], mul_ag.inputs[0])
    nt.links.new(gz_map.outputs["Result"], mul_ag.inputs[1])

    cor_ao = nt.nodes.new("ShaderNodeMix")
    cor_ao.data_type = "RGBA"
    cor_ao.blend_type = "MULTIPLY"
    cor_ao.inputs["Factor"].default_value = 1.0
    cor_ao.inputs[6].default_value = (*info["lin"], 1.0)
    comb_ag = nt.nodes.new("ShaderNodeCombineXYZ")
    nt.links.new(mul_ag.outputs["Value"], comb_ag.inputs["X"])
    nt.links.new(mul_ag.outputs["Value"], comb_ag.inputs["Y"])
    nt.links.new(mul_ag.outputs["Value"], comb_ag.inputs["Z"])
    nt.links.new(comb_ag.outputs["Vector"], cor_ao.inputs[7])

    att_q = nt.nodes.new("ShaderNodeAttribute")
    att_q.attribute_name = "quina"

    q_scale = nt.nodes.new("ShaderNodeMath")
    q_scale.operation = "MULTIPLY"
    q_scale.inputs[1].default_value = info["k_quina"]
    nt.links.new(att_q.outputs["Fac"], q_scale.inputs[0])

    q_gate = nt.nodes.new("ShaderNodeMapRange")
    q_gate.clamp = True
    q_gate.inputs["From Min"].default_value = 0.55
    q_gate.inputs["From Max"].default_value = 0.92
    q_gate.inputs["To Min"].default_value = 0.0
    q_gate.inputs["To Max"].default_value = 1.0
    nt.links.new(ao_ext.outputs["AO"], q_gate.inputs["Value"])

    nz_bias = nt.nodes.new("ShaderNodeMapRange")
    nz_bias.clamp = True
    nz_bias.inputs["From Min"].default_value = -0.3
    nz_bias.inputs["From Max"].default_value = 1.0
    nz_bias.inputs["To Min"].default_value = 0.55
    nz_bias.inputs["To Max"].default_value = 1.0
    nt.links.new(sep_n.outputs["Z"], nz_bias.inputs["Value"])

    q_m1 = nt.nodes.new("ShaderNodeMath")
    q_m1.operation = "MULTIPLY"
    nt.links.new(q_scale.outputs["Value"], q_m1.inputs[0])
    nt.links.new(q_gate.outputs["Result"], q_m1.inputs[1])

    q_m2 = nt.nodes.new("ShaderNodeMath")
    q_m2.operation = "MULTIPLY"
    nt.links.new(q_m1.outputs["Value"], q_m2.inputs[0])
    nt.links.new(nz_bias.outputs["Result"], q_m2.inputs[1])

    cor_quina = nt.nodes.new("ShaderNodeMix")
    cor_quina.data_type = "RGBA"
    cor_quina.blend_type = "MIX"
    cor_quina.inputs[7].default_value = (*QUENTE, 1.0)
    nt.links.new(q_m2.outputs["Value"], cor_quina.inputs["Factor"])
    nt.links.new(cor_ao.outputs[2], cor_quina.inputs[6])

    p_map = nt.nodes.new("ShaderNodeMapRange")
    p_map.clamp = True
    p_map.inputs["From Min"].default_value = 0.16
    p_map.inputs["From Max"].default_value = 0.62
    p_map.inputs["To Min"].default_value = info["k_poeira"]
    p_map.inputs["To Max"].default_value = 0.0
    nt.links.new(sep_p.outputs["Z"], p_map.inputs["Value"])

    cor_fim = nt.nodes.new("ShaderNodeMix")
    cor_fim.data_type = "RGBA"
    cor_fim.blend_type = "MIX"
    cor_fim.inputs[7].default_value = (*AREIA, 1.0)
    nt.links.new(p_map.outputs["Result"], cor_fim.inputs["Factor"])
    nt.links.new(cor_quina.outputs[2], cor_fim.inputs[6])

    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(cor_fim.outputs[2], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

    ti = nt.nodes.new("ShaderNodeTexImage")
    ti.image = atlas
    nt.nodes.active = ti
    orig_links[m_nome] = (nt, bsdf, out, ti)

dummy_img = bpy.data.images.new("dummy", 16, 16)
dummy_nodes = []
for m_nome in ("farol", "lanterna"):
    nt = MATS_INFO[m_nome]["mat"].node_tree
    ti = nt.nodes.new("ShaderNodeTexImage")
    ti.image = dummy_img
    nt.nodes.active = ti
    dummy_nodes.append((nt, ti))

scn = bpy.context.scene
scn.render.engine = "CYCLES"
scn.cycles.device = "CPU"
scn.cycles.samples = 1
scn.render.bake.use_clear = False
scn.render.bake.margin = 3
scn.render.bake.margin_type = "EXTEND"

bpy.ops.object.select_all(action="DESELECT")
for o in malhas:
    o.select_set(True)
bpy.context.view_layer.objects.active = malhas[0]
bpy.ops.object.bake(type="EMIT")

for nt, ti in dummy_nodes:
    nt.nodes.remove(ti)
bpy.data.images.remove(dummy_img)

for o in malhas:
    att = o.data.attributes.get("quina")
    if att:
        o.data.attributes.remove(att)

for m_nome, (nt, bsdf, out, ti) in orig_links.items():
    for nd in list(nt.nodes):
        if nd not in (bsdf, out, ti):
            nt.nodes.remove(nd)
    nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

atlas.pack()

aqui = os.path.dirname(os.path.abspath(__file__))
destino = os.path.join(aqui, "..", "jogo", "modelos", "carro.glb")
os.makedirs(os.path.dirname(destino), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=destino, export_format="GLB", export_yup=True, export_apply=True)
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in malhas)
print("triangulos:", tris)
