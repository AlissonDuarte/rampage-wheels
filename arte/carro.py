# Modela o buggy de arena no Blender e exporta para o jogo.
# Uso: blender --background --python arte/carro.py
# Blender: Z para cima, frente do carro em +Y (vira -Z no Godot).
import bpy, math, os, random
from mathutils import Vector, Matrix

random.seed(3)
bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(nome, cor, metal=0.0, rug=0.6, brilho=0.0):
    m = bpy.data.materials.new(nome)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    lin = [(c / 255.0) ** 2.2 for c in cor]
    b.inputs["Base Color"].default_value = (*lin, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rug
    if brilho:
        b.inputs["Emission Color"].default_value = (*lin, 1)
        b.inputs["Emission Strength"].default_value = brilho
    # poeira pintada nos vertices
    attr = m.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    mix = m.node_tree.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1.0
    mix.inputs[6].default_value = (*lin, 1)
    m.node_tree.links.new(attr.outputs["Color"], mix.inputs[7])
    m.node_tree.links.new(mix.outputs[2], b.inputs["Base Color"])
    return m


PINTURA = mat("pintura", (30, 92, 214), 0.55, 0.28)
PINTURA2 = mat("pintura_escura", (20, 52, 128), 0.55, 0.35)
ESCURO = mat("chassi", (38, 40, 48), 0.6, 0.5)
BORRACHA = mat("borracha", (30, 29, 32), 0.0, 0.92)
ACO = mat("aco", (168, 172, 180), 0.9, 0.32)
FERRUGEM = mat("bronze", (150, 108, 70), 0.75, 0.42)
LARANJA = mat("laranja", (244, 142, 30), 0.3, 0.4)
VIDRO = mat("visor", (110, 214, 255), 0.6, 0.08)
FAROL = mat("farol", (255, 240, 180), 0.0, 0.3, 3.0)
LANTERNA = mat("lanterna", (255, 60, 40), 0.0, 0.3, 2.5)


def _fim(o, material, liso=35):
    o.data.materials.clear()
    o.data.materials.append(material)
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.set_sharp_from_angle(angle=math.radians(liso))
    return o


def _aplicar(o, bevel=0.0, seg=2):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel:
        md = o.modifiers.new("b", "BEVEL")
        md.width = bevel
        md.segments = 1 if max(o.dimensions) < 0.5 else seg
        md.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier="b")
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
    _aplicar(o, bevel, 2)
    return _fim(o, material)


def cil(r, comp, pos, material, eixo="Z", r2=None, lados=20, bevel=0.02, rot=None):
    bpy.ops.mesh.primitive_cone_add(vertices=lados, radius1=r, radius2=r if r2 is None else r2, depth=comp, location=pos)
    o = bpy.context.object
    o.rotation_euler = rot if rot else {"Z": (0, 0, 0), "X": (0, math.pi / 2, 0), "Y": (-math.pi / 2, 0, 0)}[eixo]
    _aplicar(o, bevel, 2)
    return _fim(o, material)


def anel(R, r, pos, material, eixo="Y"):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=28 if R > 0.2 else 14, minor_segments=6, location=pos)
    o = bpy.context.object
    o.rotation_euler = {"Z": (0, 0, 0), "X": (0, math.pi / 2, 0), "Y": (math.pi / 2, 0, 0)}[eixo]
    _aplicar(o)
    return _fim(o, material, 60)


def bola(r, pos, material, escala=(1, 1, 1)):
    if r < 0.07:  # rebites
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=r, location=pos)
    else:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=r, location=pos)
    o = bpy.context.object
    o.scale = escala
    _aplicar(o)
    return _fim(o, material, 60)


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
    return _fim(bpy.context.object, material, 60)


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
    _fim(o, BORRACHA, 40)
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

# ------------------------------------------------------------------ poeira e sombra nas partes baixas
for o in bpy.context.scene.objects:
    if o.type != "MESH":
        continue
    me = o.data
    camada = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    mw = o.matrix_world
    for poli in me.polygons:
        for li in poli.loop_indices:
            p = mw @ me.vertices[me.loops[li].vertex_index].co
            t = min(max((p.z - 0.2) / 0.95, 0.0), 1.0)
            r = 0.9 + 0.1 * random.random()
            # embaixo puxa para o tom de areia e escurece um pouco
            cor = [(0.82 + 0.18 * t) * r, (0.68 + 0.32 * t) * r, (0.52 + 0.48 * t) * r]
            camada.data[li].color_srgb = (min(cor[0], 1), min(cor[1], 1), min(cor[2], 1), 1)
    me.color_attributes.active_color = camada

aqui = os.path.dirname(os.path.abspath(__file__))
destino = os.path.join(aqui, "..", "jogo", "modelos", "carro.glb")
os.makedirs(os.path.dirname(destino), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=destino, export_format="GLB", export_yup=True, export_apply=True, export_vertex_color="ACTIVE")
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.context.scene.objects if o.type == "MESH")
print("triangulos:", tris)
