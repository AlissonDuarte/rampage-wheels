# Modela a granada de mao estilizada (cartoon realista) no Blender 5.3, assa texturas PBR 512x512,
# exporta jogo/modelos/granada.glb (origem no centro da esfera, ~9 cm de altura, 1 malha, 1 material)
# e renderiza 3 vistas de conferencia em proposta_vfx/.
# Uso: blender --background --python arte/granada.py
import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix, Euler

bpy.ops.wm.read_factory_settings(use_empty=True)

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SAIDA_GLB = os.path.join(RAIZ, "jogo", "modelos", "granada.glb")
PASTA_VFX = os.path.join(RAIZ, "proposta_vfx")
os.makedirs(os.path.dirname(SAIDA_GLB), exist_ok=True)
os.makedirs(PASTA_VFX, exist_ok=True)

# Remover eventual png solto anterior em jogo/modelos (as texturas vao empacotadas dentro do .glb)
png_antigo = os.path.join(os.path.dirname(SAIDA_GLB), "granada_cor.png")
if os.path.exists(png_antigo):
    os.remove(png_antigo)

# Escala real: 1 unidade = 1 m. Corpo robusto ~6.8 cm de diametro, altura total ~9.0 cm, origem no centro da esfera (0,0,0).
OVOID_Z = 1.05


def srgb_lin(c):
    x = c / 255.0
    return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4


def rgb_lin(rgb):
    return tuple(srgb_lin(c) for c in rgb)


def novo_obj(nome, bm, mat_obj, auto_smooth_deg=52.0, weighted=True):
    me = bpy.data.meshes.new(nome)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(nome, me)
    bpy.context.collection.objects.link(o)
    me.materials.append(mat_obj)
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(auto_smooth_deg))
    if weighted:
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        wn = o.modifiers.new("wn", "WEIGHTED_NORMAL")
        wn.mode = "FACE_AREA"
        wn.weight = 100
        wn.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier="wn")
    return o


def esf_pt(r, theta, phi):
    cp = math.cos(phi)
    return Vector((
        r * cp * math.cos(theta),
        r * cp * math.sin(theta),
        r * math.sin(phi) * OVOID_Z,
    ))


def criar_mat_fonte(nome):
    m = bpy.data.materials.new(nome)
    m.use_nodes = True
    return m


MAT_SULCO = criar_mat_fonte("m_sulco")
MAT_GOMO = criar_mat_fonte("m_gomo")
MAT_COLAR = criar_mat_fonte("m_colar")
MAT_GARGANTA = criar_mat_fonte("m_garganta")
MAT_ALAV_LADO = criar_mat_fonte("m_alav_lado")    # abas laterais escuras marrom-grafite
MAT_ALAV_DORSO = criar_mat_fonte("m_alav_dorso")  # dorso/topo com marcas de metal escovado
MAT_PINO = criar_mat_fonte("m_pino")
MAT_ANEL = criar_mat_fonte("m_anel")

pecas = []

# ------------------------------------------------------------------ 1. Nucleo escuro dos sulcos + calota inferior
bm_core = bmesh.new()
bmesh.ops.create_uvsphere(bm_core, u_segments=24, v_segments=14, radius=0.0298)
for v in bm_core.verts:
    v.co.z *= OVOID_Z
pecas.append(novo_obj("NucleoSulcos", bm_core, MAT_SULCO, auto_smooth_deg=75.0, weighted=False))

bm_bot = bmesh.new()
N_BOT = 16
anel0 = [bm_bot.verts.new(esf_pt(0.0292, 2 * math.pi * i / N_BOT, math.radians(-58.5))) for i in range(N_BOT)]
anel1 = [bm_bot.verts.new(esf_pt(0.0322, 2 * math.pi * i / N_BOT, math.radians(-63.0))) for i in range(N_BOT)]
anel2 = [bm_bot.verts.new(esf_pt(0.0330, 2 * math.pi * i / N_BOT, math.radians(-76.0))) for i in range(N_BOT)]
polo_s = bm_bot.verts.new(Vector((0.0, 0.0, -0.0332 * OVOID_Z)))
for i in range(N_BOT):
    j = (i + 1) % N_BOT
    bm_bot.faces.new((anel0[i], anel0[j], anel1[j], anel1[i]))
    bm_bot.faces.new((anel1[i], anel1[j], anel2[j], anel2[i]))
    bm_bot.faces.new((anel2[i], anel2[j], polo_s))
bmesh.ops.recalc_face_normals(bm_bot, faces=bm_bot.faces)
pecas.append(novo_obj("CalotaInferior", bm_bot, MAT_GOMO, auto_smooth_deg=65.0))


# ------------------------------------------------------------------ 2. 24 Gomos retangulares chanfrados c/ sulcos estreitos e profundos
# Malha limpa em grade 4x4 por gomo (100% quads curvos, sem vinco em X no topo!)
def adicionar_gomo_quad(bm, th_c, d_th, ph_c, d_ph, r_base, r_ombro, r_topo):
    """Cria um gomo retangular curvo chanfrado usando apenas quads (parede + chanfro + face 2x2 abaulada)."""
    # Coordenadas normalizadas [-1..1] de uma grade 5x5 onde o anel externo e a base no sulco,
    # o intermediario e o ombro do chanfro e o miolo 3x3 e a face superior suavemente curva na esfera.
    # Para manter baixo custo: usamos 3 aneis de 8 verts (base, ombro, borda do topo) + 1 vertice central suave
    # OU grade 3x3 no topo ligada ao anel de 8 verts!
    # Veja: um anel de 8 verts tem exatamente os mesmos 8 pontos de contorno de uma grade 3x3 (8 na borda + 1 no centro = 4 quads lisos)!
    borda_uv = [
        (-1.0, -1.0), (0.0, -1.0), (1.0, -1.0),
        (1.0,  0.0),
        (1.0,  1.0),  (0.0,  1.0), (-1.0, 1.0),
        (-1.0, 0.0),
    ]

    def arredondar_canto(u, v, chanfro_canto):
        # Suaviza apenas os 4 cantos diagonais (|u|==1 e |v|==1) p/ gomo retangular de cantos macios
        if abs(u) > 0.5 and abs(v) > 0.5:
            return u * (1.0 - chanfro_canto), v * (1.0 - chanfro_canto)
        return u, v

    aneis_cfg = [
        (r_base,  0.98, 0.98, 0.08),  # base encostando quase no vizinho -> sulco em V/U estreito e fundo!
        (r_ombro, 0.89, 0.88, 0.13),  # parede lateral do gomo
        (r_topo,  0.76, 0.74, 0.18),  # chanfro superior largo e macio
    ]
    aneis_v = []
    for r_val, su, sv, cc in aneis_cfg:
        ring = []
        for u0, v0 in borda_uv:
            u, v = arredondar_canto(u0, v0, cc)
            th = th_c + u * su * (d_th * 0.5)
            ph = ph_c + v * sv * (d_ph * 0.5)
            ring.append(bm.verts.new(esf_pt(r_val, th, ph)))
        aneis_v.append(ring)

    for k in range(2):
        rA, rB = aneis_v[k], aneis_v[k + 1]
        for i in range(8):
            j = (i + 1) % 8
            bm.faces.new((rA[i], rA[j], rB[j], rB[i]))

    # Face superior 100% em 4 quads curvos apoiados na esfera (zero vinco diagonal!)
    t = aneis_v[2]
    vc = bm.verts.new(esf_pt(r_topo + 0.00025, th_c, ph_c))
    bm.faces.new((t[0], t[1], vc, t[7]))
    bm.faces.new((t[1], t[2], t[3], vc))
    bm.faces.new((vc, t[3], t[4], t[5]))
    bm.faces.new((t[7], vc, t[5], t[6]))


bm_gomos = bmesh.new()
N_COL = 8
PASSO_TH = 2.0 * math.pi / N_COL
# 3 faixas bem juntas (sulcos horizontais estreitos e escuros como na referencia!)
faixas = [
    (math.radians(-38.0), math.radians(29.0), PASSO_TH * 0.96, 0.0292, 0.0328, 0.0340),
    (math.radians(-3.0),  math.radians(34.5), PASSO_TH * 0.96, 0.0292, 0.0334, 0.0346),
    (math.radians(32.5),  math.radians(28.5), PASSO_TH * 0.96, 0.0292, 0.0328, 0.0340),
]
OFFSET_TH = PASSO_TH * 0.5
for ph_c, d_ph, d_th, rb, ro, rt in faixas:
    for col in range(N_COL):
        th_c = col * PASSO_TH + OFFSET_TH
        adicionar_gomo_quad(bm_gomos, th_c, d_th, ph_c, d_ph, rb, ro, rt)

bmesh.ops.recalc_face_normals(bm_gomos, faces=bm_gomos.faces)
# Angulo 62 graus mantem a face 2x2 do gomo 100% lisa e marca nitidez so no fundo do sulco
pecas.append(novo_obj("Gomos", bm_gomos, MAT_GOMO, auto_smooth_deg=62.0))


# ------------------------------------------------------------------ 3. Colarinho verde-oliva compacto (fiel a proporcao de image.png)
bm_colar = bmesh.new()
N_SEG = 24
perfil_colar = [
    (0.0172, 0.0285),
    (0.0192, 0.0310),
    (0.0196, 0.0326),
    (0.0196, 0.0378),
    (0.0185, 0.0394),
    (0.0152, 0.0398),
    (0.0140, 0.0384),
]
aneis_c = []
for r_c, z_c in perfil_colar:
    aneis_c.append([
        bm_colar.verts.new(Vector((r_c * math.cos(2 * math.pi * i / N_SEG), r_c * math.sin(2 * math.pi * i / N_SEG), z_c)))
        for i in range(N_SEG)
    ])
for k in range(len(aneis_c) - 1):
    for i in range(N_SEG):
        j = (i + 1) % N_SEG
        bm_colar.faces.new((aneis_c[k][i], aneis_c[k][j], aneis_c[k + 1][j], aneis_c[k + 1][i]))
bmesh.ops.recalc_face_normals(bm_colar, faces=bm_colar.faces)
pecas.append(novo_obj("Colarinho", bm_colar, MAT_COLAR, auto_smooth_deg=52.0))

bm_garg = bmesh.new()
bmesh.ops.create_cone(bm_garg, cap_ends=True, cap_tris=True, segments=20, radius1=0.0144, radius2=0.0140, depth=0.0042)
bmesh.ops.translate(bm_garg, verts=bm_garg.verts, vec=(0.0, 0.0, 0.0398))
pecas.append(novo_obj("Garganta", bm_garg, MAT_GARGANTA, auto_smooth_deg=45.0))


# ------------------------------------------------------------------ 4. Capuz + Alavanca curva justinha ao corpo (abas escuras + dorso escovado)
bm_alav = bmesh.new()

# Espinha colada a silhueta da esfera (como em image.png): altura max z ~ +0.0542 => altura total c/ base -0.0349 = 0.0891 m (~8.9 cm!)
espinha_pts = [
    ( 0.0150, 0.0435, 0.0084, 0.0055, 0.0024),
    ( 0.0126, 0.0508, 0.0096, 0.0108, 0.0026),
    ( 0.0045, 0.0532, 0.0102, 0.0128, 0.0028),
    (-0.0065, 0.0536, 0.0102, 0.0124, 0.0028),
    (-0.0155, 0.0512, 0.0098, 0.0086, 0.0028),
    (-0.0238, 0.0448, 0.0092, 0.0060, 0.0027),
    (-0.0308, 0.0352, 0.0088, 0.0052, 0.0026),
    (-0.0358, 0.0235, 0.0084, 0.0048, 0.0026),
    (-0.0388, 0.0105, 0.0080, 0.0046, 0.0025),
    (-0.0402, -0.0025, 0.0076, 0.0044, 0.0025),
    (-0.0408, -0.0135, 0.0070, 0.0038, 0.0024),
    (-0.0400, -0.0180, 0.0055, 0.0024, 0.0020),
]

secoes = []
n_pts = len(espinha_pts)
for idx, (px, pz, wy, aba, esp) in enumerate(espinha_pts):
    p_atual = Vector((px, 0.0, pz))
    if idx == 0:
        tang = (Vector((espinha_pts[1][0], 0.0, espinha_pts[1][1])) - p_atual).normalized()
    elif idx == n_pts - 1:
        tang = (p_atual - Vector((espinha_pts[idx - 1][0], 0.0, espinha_pts[idx - 1][1]))).normalized()
    else:
        p_ant = Vector((espinha_pts[idx - 1][0], 0.0, espinha_pts[idx - 1][1]))
        p_prox = Vector((espinha_pts[idx + 1][0], 0.0, espinha_pts[idx + 1][1]))
        tang = (p_prox - p_ant).normalized()

    n_out = Vector((-tang.z, 0.0, tang.x)).normalized()
    if n_out.dot(p_atual - Vector((0.0, 0.0, 0.012))) < 0.0:
        n_out = -n_out
    n_in = -n_out

    ch = min(0.0020, wy * 0.26)
    p_ext_aba_e = p_atual + n_in * aba + Vector((0.0, -wy, 0.0))
    p_ext_ch_e  = p_atual + n_out * (esp * 0.35) + Vector((0.0, -wy, 0.0))
    p_ext_top_e = p_atual + n_out * esp + Vector((0.0, -(wy - ch), 0.0))
    p_ext_top_d = p_atual + n_out * esp + Vector((0.0,  (wy - ch), 0.0))
    p_ext_ch_d  = p_atual + n_out * (esp * 0.35) + Vector((0.0,  wy, 0.0))
    p_ext_aba_d = p_atual + n_in * aba + Vector((0.0,  wy, 0.0))

    wy_in = max(wy - esp * 0.85, 0.0015)
    p_int_aba_d = p_atual + n_in * aba + Vector((0.0,  wy_in, 0.0))
    p_int_top_d = p_atual + Vector((0.0,  wy_in, 0.0))
    p_int_top_e = p_atual + Vector((0.0, -wy_in, 0.0))
    p_int_aba_e = p_atual + n_in * aba + Vector((0.0, -wy_in, 0.0))

    pts_sec = [
        p_ext_aba_e, p_ext_ch_e, p_ext_top_e, p_ext_top_d, p_ext_ch_d, p_ext_aba_d,
        p_int_aba_d, p_int_top_d, p_int_top_e, p_int_aba_e,
    ]
    secoes.append([bm_alav.verts.new(pt) for pt in pts_sec])

# Faces do dorso externo (i == 1, 2, 3: chanfros superiores + dorso) recebem MAT_ALAV_DORSO (slot 1);
# Abas laterais e interior (demais i) recebem MAT_ALAV_LADO (slot 0) — exatamente como em image.png!
m_sec = len(secoes[0])
for k in range(len(secoes) - 1):
    sA, sB = secoes[k], secoes[k + 1]
    for i in range(m_sec):
        j = (i + 1) % m_sec
        f = bm_alav.faces.new((sA[i], sA[j], sB[j], sB[i]))
        f.material_index = 1 if i in (1, 2, 3) else 0

for s_cap, inv in ((secoes[0], True), (secoes[-1], False)):
    quads_cap = [
        (0, 1, 8, 9),
        (1, 2, 7, 8),
        (2, 3, 7, 7),
        (3, 4, 6, 7),
        (4, 5, 6, 6),
    ]
    for a, b, c, d in quads_cap:
        vs = [s_cap[a], s_cap[b], s_cap[c]] if c == d else [s_cap[a], s_cap[b], s_cap[c], s_cap[d]]
        if inv:
            vs = list(reversed(vs))
        f = bm_alav.faces.new(vs)
        f.material_index = 0

bmesh.ops.recalc_face_normals(bm_alav, faces=bm_alav.faces)
o_alav = novo_obj("Alavanca", bm_alav, MAT_ALAV_LADO, auto_smooth_deg=48.0)
o_alav.data.materials.append(MAT_ALAV_DORSO)
pecas.append(o_alav)


# ------------------------------------------------------------------ 5. Rebite lateral escuro + olhal + anel de bronze mais robusto
bm_pinos = bmesh.new()
m_eixo = Matrix.Translation((-0.0022, 0.0, 0.0456)) @ Matrix.Rotation(math.pi * 0.5, 4, "X")
bmesh.ops.create_cone(bm_pinos, cap_ends=True, cap_tris=True, segments=14, radius1=0.0032, radius2=0.0032, depth=0.0220, matrix=m_eixo)
for sinal in (-1.0, 1.0):
    bm_cab = bmesh.new()
    bmesh.ops.create_uvsphere(bm_cab, u_segments=14, v_segments=8, radius=0.0042)
    for v in bm_cab.verts:
        v.co.y *= 0.45
        v.co += Vector((-0.0022, sinal * 0.0103, 0.0456))
    me_tmp = bpy.data.meshes.new("tmp_cab")
    bm_cab.to_mesh(me_tmp)
    bm_cab.free()
    bm_pinos.from_mesh(me_tmp)
    bpy.data.meshes.remove(me_tmp)

m_olhal = Matrix.Translation((0.0155, 0.0, 0.0445)) @ Matrix.Rotation(math.pi * 0.5, 4, "Y")
bmesh.ops.create_cone(bm_pinos, cap_ends=True, cap_tris=True, segments=12, radius1=0.0036, radius2=0.0030, depth=0.0090, matrix=m_olhal)
bmesh.ops.recalc_face_normals(bm_pinos, faces=bm_pinos.faces)
pecas.append(novo_obj("Pinos", bm_pinos, MAT_PINO, auto_smooth_deg=55.0))

bpy.ops.mesh.primitive_torus_add(
    major_segments=24,
    minor_segments=10,
    major_radius=0.0118,
    minor_radius=0.0027,
    location=(0.0, 0.0, 0.0),
)
o_anel = bpy.context.object
rot_anel = Euler((math.radians(22.0), math.radians(46.0), math.radians(18.0)), "XYZ").to_matrix().to_4x4()
borda_local = Vector((-0.0118, 0.0, 0.0))
ancora = Vector((0.0172, 0.0010, 0.0445))
centro_anel = ancora - (rot_anel.to_3x3() @ borda_local)
o_anel.matrix_world = Matrix.Translation(centro_anel) @ rot_anel
bpy.ops.object.select_all(action="DESELECT")
o_anel.select_set(True)
bpy.context.view_layer.objects.active = o_anel
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
o_anel.data.materials.append(MAT_ANEL)
for p in o_anel.data.polygons:
    p.use_smooth = True
pecas.append(o_anel)


# ------------------------------------------------------------------ 6. Unir em 1 malha unica c/ origem (0, 0, 0) e abrir UV 512x512
bpy.ops.object.select_all(action="DESELECT")
for o in pecas:
    o.select_set(True)
bpy.context.view_layer.objects.active = pecas[0]
bpy.ops.object.join()
granada = bpy.context.active_object
granada.name = "Granada"
granada.data.name = "Granada"
granada.location = (0.0, 0.0, 0.0)

if not granada.data.uv_layers:
    granada.data.uv_layers.new(name="UVMap")

bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_mode(type="FACE")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.010, scale_to_bounds=True)
bpy.ops.object.mode_set(mode="OBJECT")


# ------------------------------------------------------------------ 7. Assar atlas PBR 512x512 (BaseColor + Roughness + Metallic)
RES = 512
img_cor = bpy.data.images.new("granada_cor", width=RES, height=RES, alpha=False)
img_cor.colorspace_settings.name = "sRGB"

img_rug = bpy.data.images.new("granada_rug", width=RES, height=RES, alpha=False)
img_rug.colorspace_settings.name = "Non-Color"

img_met = bpy.data.images.new("granada_met", width=RES, height=RES, alpha=False)
img_met.colorspace_settings.name = "Non-Color"

PERFIS_MAT = {
    "m_sulco": {
        "cor_base": rgb_lin((34, 40, 10)),
        "cor_alt":  rgb_lin((22, 27, 6)),
        "cor_lasca": rgb_lin((52, 60, 16)),
        "metal": 0.03, "metal_lasca": 0.03,
        "rug": 0.78, "rug_lasca": 0.82,
        "ao_min": 0.25, "lasca_corte": 0.95, "escovado": 0.0,
    },
    "m_gomo": {
        "cor_base": rgb_lin((128, 140, 32)),
        "cor_alt":  rgb_lin((106, 118, 25)),
        "cor_lasca": rgb_lin((182, 196, 60)),
        "metal": 0.05, "metal_lasca": 0.08,
        "rug": 0.42, "rug_lasca": 0.54,
        "ao_min": 0.36, "lasca_corte": 0.68, "escovado": 0.0,
    },
    "m_colar": {
        "cor_base": rgb_lin((132, 144, 34)),
        "cor_alt":  rgb_lin((108, 120, 26)),
        "cor_lasca": rgb_lin((176, 188, 56)),
        "metal": 0.06, "metal_lasca": 0.10,
        "rug": 0.40, "rug_lasca": 0.50,
        "ao_min": 0.44, "lasca_corte": 0.72, "escovado": 0.0,
    },
    "m_garganta": {
        "cor_base": rgb_lin((24, 24, 26)),
        "cor_alt":  rgb_lin((16, 16, 18)),
        "cor_lasca": rgb_lin((42, 42, 46)),
        "metal": 0.70, "metal_lasca": 0.78,
        "rug": 0.58, "rug_lasca": 0.48,
        "ao_min": 0.25, "lasca_corte": 0.88, "escovado": 0.0,
    },
    "m_alav_lado": {
        # Abas laterais escuras marrom-grafite c/ manchas de desgaste escovado so perto da orelha frontal (+X)
        "cor_base": rgb_lin((82, 68, 70)),
        "cor_alt":  rgb_lin((66, 54, 56)),
        "cor_lasca": rgb_lin((178, 174, 178)),
        "metal": 0.68, "metal_lasca": 0.88,
        "rug": 0.48, "rug_lasca": 0.30,
        "ao_min": 0.46, "lasca_corte": 0.66, "escovado": 0.45,
    },
    "m_alav_dorso": {
        # Dorso externo e capuz superior com metal escovado claro (exatamente como em image.png)
        "cor_base": rgb_lin((118, 108, 112)),
        "cor_alt":  rgb_lin((92, 80, 84)),
        "cor_lasca": rgb_lin((192, 188, 192)),
        "metal": 0.78, "metal_lasca": 0.90,
        "rug": 0.38, "rug_lasca": 0.26,
        "ao_min": 0.54, "lasca_corte": 0.44, "escovado": 1.0,
    },
    "m_pino": {
        "cor_base": rgb_lin((80, 66, 68)),
        "cor_alt":  rgb_lin((64, 52, 54)),
        "cor_lasca": rgb_lin((116, 104, 108)),
        "metal": 0.74, "metal_lasca": 0.84,
        "rug": 0.46, "rug_lasca": 0.36,
        "ao_min": 0.44, "lasca_corte": 0.78, "escovado": 0.15,
    },
    "m_anel": {
        "cor_base": rgb_lin((124, 84, 56)),
        "cor_alt":  rgb_lin((94, 62, 40)),
        "cor_lasca": rgb_lin((186, 140, 102)),
        "metal": 0.85, "metal_lasca": 0.93,
        "rug": 0.36, "rug_lasca": 0.25,
        "ao_min": 0.50, "lasca_corte": 0.54, "escovado": 0.5,
    },
}


def montar_grafo_bake(mat_obj, cfg, modo, img_alvo):
    nt = mat_obj.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

    ti = nt.nodes.new("ShaderNodeTexImage")
    ti.image = img_alvo
    nt.nodes.active = ti

    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sep_p = nt.nodes.new("ShaderNodeSeparateXYZ")
    sep_n = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Position"], sep_p.inputs["Vector"])
    nt.links.new(geo.outputs["Normal"], sep_n.inputs["Vector"])

    n_macro = nt.nodes.new("ShaderNodeTexNoise")
    n_macro.inputs["Scale"].default_value = 90.0
    n_macro.inputs["Detail"].default_value = 4.0
    n_macro.inputs["Roughness"].default_value = 0.6
    nt.links.new(geo.outputs["Position"], n_macro.inputs["Vector"])

    map_esc = nt.nodes.new("ShaderNodeMapping")
    map_esc.inputs["Scale"].default_value = (1.3, 7.5 if cfg["escovado"] > 0.3 else 1.4, 2.0)
    nt.links.new(geo.outputs["Position"], map_esc.inputs["Vector"])

    n_wear = nt.nodes.new("ShaderNodeTexNoise")
    n_wear.inputs["Scale"].default_value = 260.0
    n_wear.inputs["Detail"].default_value = 9.0
    n_wear.inputs["Roughness"].default_value = 0.74
    nt.links.new(map_esc.outputs["Vector"], n_wear.inputs["Vector"])

    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 32
    ao.inputs["Distance"].default_value = 0.012

    z_top = nt.nodes.new("ShaderNodeMapRange")
    z_top.clamp = True
    z_top.inputs["From Min"].default_value = -0.012
    z_top.inputs["From Max"].default_value = 0.050
    z_top.inputs["To Min"].default_value = 0.30 if cfg["escovado"] > 0.6 else 0.12
    z_top.inputs["To Max"].default_value = 1.0
    nt.links.new(sep_p.outputs["Z"], z_top.inputs["Value"])

    pt_map = nt.nodes.new("ShaderNodeMapRange")
    pt_map.clamp = True
    pt_map.inputs["From Min"].default_value = 0.495
    pt_map.inputs["From Max"].default_value = 0.575
    pt_map.inputs["To Min"].default_value = 0.0
    pt_map.inputs["To Max"].default_value = 0.25 + 0.30 * cfg["escovado"]
    nt.links.new(geo.outputs["Pointiness"], pt_map.inputs["Value"])

    soma_w = nt.nodes.new("ShaderNodeMath")
    soma_w.operation = "ADD"
    nt.links.new(n_wear.outputs["Fac"], soma_w.inputs[0])
    nt.links.new(pt_map.outputs["Result"], soma_w.inputs[1])

    mul_wz = nt.nodes.new("ShaderNodeMath")
    mul_wz.operation = "MULTIPLY"
    nt.links.new(soma_w.outputs["Value"], mul_wz.inputs[0])
    nt.links.new(z_top.outputs["Result"], mul_wz.inputs[1])

    masc_lasca = nt.nodes.new("ShaderNodeMapRange")
    masc_lasca.clamp = True
    masc_lasca.inputs["From Min"].default_value = cfg["lasca_corte"]
    masc_lasca.inputs["From Max"].default_value = cfg["lasca_corte"] + 0.08
    masc_lasca.inputs["To Min"].default_value = 0.0
    masc_lasca.inputs["To Max"].default_value = 1.0
    nt.links.new(mul_wz.outputs["Value"], masc_lasca.inputs["Value"])

    if modo == "COR":
        mix_base = nt.nodes.new("ShaderNodeMix")
        mix_base.data_type = "RGBA"
        mix_base.inputs[6].default_value = (*cfg["cor_alt"], 1.0)
        mix_base.inputs[7].default_value = (*cfg["cor_base"], 1.0)
        nt.links.new(n_macro.outputs["Fac"], mix_base.inputs["Factor"])

        mix_lasca = nt.nodes.new("ShaderNodeMix")
        mix_lasca.data_type = "RGBA"
        mix_lasca.inputs[7].default_value = (*cfg["cor_lasca"], 1.0)
        nt.links.new(masc_lasca.outputs["Result"], mix_lasca.inputs["Factor"])
        nt.links.new(mix_base.outputs[2], mix_lasca.inputs[6])

        ao_map = nt.nodes.new("ShaderNodeMapRange")
        ao_map.clamp = True
        ao_map.inputs["From Min"].default_value = 0.05
        ao_map.inputs["From Max"].default_value = 0.95
        ao_map.inputs["To Min"].default_value = cfg["ao_min"]
        ao_map.inputs["To Max"].default_value = 1.04
        nt.links.new(ao.outputs["AO"], ao_map.inputs["Value"])

        nz_grad = nt.nodes.new("ShaderNodeMapRange")
        nz_grad.clamp = True
        nz_grad.inputs["From Min"].default_value = -1.0
        nz_grad.inputs["From Max"].default_value = 1.0
        nz_grad.inputs["To Min"].default_value = 0.85
        nz_grad.inputs["To Max"].default_value = 1.06
        nt.links.new(sep_n.outputs["Z"], nz_grad.inputs["Value"])

        f_luz = nt.nodes.new("ShaderNodeMath")
        f_luz.operation = "MULTIPLY"
        nt.links.new(ao_map.outputs["Result"], f_luz.inputs[0])
        nt.links.new(nz_grad.outputs["Result"], f_luz.inputs[1])

        comb = nt.nodes.new("ShaderNodeCombineXYZ")
        nt.links.new(f_luz.outputs["Value"], comb.inputs["X"])
        nt.links.new(f_luz.outputs["Value"], comb.inputs["Y"])
        nt.links.new(f_luz.outputs["Value"], comb.inputs["Z"])

        cor_fim = nt.nodes.new("ShaderNodeMix")
        cor_fim.data_type = "RGBA"
        cor_fim.blend_type = "MULTIPLY"
        cor_fim.inputs["Factor"].default_value = 1.0
        nt.links.new(mix_lasca.outputs[2], cor_fim.inputs[6])
        nt.links.new(comb.outputs["Vector"], cor_fim.inputs[7])
        nt.links.new(cor_fim.outputs[2], em.inputs["Color"])
    else:
        v0 = cfg["rug"] if modo == "RUG" else cfg["metal"]
        v1 = cfg["rug_lasca"] if modo == "RUG" else cfg["metal_lasca"]
        mr_map = nt.nodes.new("ShaderNodeMapRange")
        mr_map.clamp = True
        mr_map.inputs["From Min"].default_value = 0.0
        mr_map.inputs["From Max"].default_value = 1.0
        mr_map.inputs["To Min"].default_value = v0
        mr_map.inputs["To Max"].default_value = v1
        nt.links.new(masc_lasca.outputs["Result"], mr_map.inputs["Value"])
        comb = nt.nodes.new("ShaderNodeCombineXYZ")
        nt.links.new(mr_map.outputs["Result"], comb.inputs["X"])
        nt.links.new(mr_map.outputs["Result"], comb.inputs["Y"])
        nt.links.new(mr_map.outputs["Result"], comb.inputs["Z"])
        nt.links.new(comb.outputs["Vector"], em.inputs["Color"])


scn = bpy.context.scene
scn.render.engine = "CYCLES"
scn.cycles.device = "CPU"
scn.cycles.samples = 1
scn.render.bake.use_clear = True
scn.render.bake.margin = 4
scn.render.bake.margin_type = "EXTEND"

bpy.ops.object.select_all(action="DESELECT")
granada.select_set(True)
bpy.context.view_layer.objects.active = granada

for modo, img_alvo in (("COR", img_cor), ("RUG", img_rug), ("MET", img_met)):
    for m_obj in granada.data.materials:
        montar_grafo_bake(m_obj, PERFIS_MAT[m_obj.name], modo, img_alvo)
    bpy.ops.object.bake(type="EMIT")

# Salvar copia do atlas de cor em proposta_vfx p/ documentacao e empacotar no .glb
img_cor.filepath_raw = os.path.join(PASTA_VFX, "granada_atlas_cor.png")
img_cor.file_format = "PNG"
img_cor.save()
img_cor.pack()
img_rug.pack()
img_met.pack()

mat_final = bpy.data.materials.new("granada_pbr")
mat_final.use_nodes = True
nt_f = mat_final.node_tree
bsdf = nt_f.nodes["Principled BSDF"]

n_tex_cor = nt_f.nodes.new("ShaderNodeTexImage")
n_tex_cor.image = img_cor
nt_f.links.new(n_tex_cor.outputs["Color"], bsdf.inputs["Base Color"])

n_tex_rug = nt_f.nodes.new("ShaderNodeTexImage")
n_tex_rug.image = img_rug
nt_f.links.new(n_tex_rug.outputs["Color"], bsdf.inputs["Roughness"])

n_tex_met = nt_f.nodes.new("ShaderNodeTexImage")
n_tex_met.image = img_met
nt_f.links.new(n_tex_met.outputs["Color"], bsdf.inputs["Metallic"])

granada.data.materials.clear()
granada.data.materials.append(mat_final)
for p in granada.data.polygons:
    p.material_index = 0

# Limpar materiais temporarios sem uso antes de exportar
for m_old in list(bpy.data.materials):
    if m_old != mat_final:
        bpy.data.materials.remove(m_old)

bpy.ops.object.select_all(action="DESELECT")
granada.select_set(True)
bpy.context.view_layer.objects.active = granada
bpy.ops.export_scene.gltf(
    filepath=SAIDA_GLB,
    export_format="GLB",
    use_selection=True,
    export_yup=True,
    export_apply=True,
)

tris = sum(len(p.vertices) - 2 for p in granada.data.polygons)
verts = len(granada.data.vertices)
bb = [Vector(c) for c in granada.bound_box]
b_min = Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
b_max = Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
dims = b_max - b_min
print(f"[AUDITORIA GRANADA] verts={verts} tris={tris} materiais={len(granada.data.materials)} origem={tuple(granada.location)}")
print(f"[AUDITORIA AABB] min=({b_min.x:.4f}, {b_min.y:.4f}, {b_min.z:.4f}) max=({b_max.x:.4f}, {b_max.y:.4f}, {b_max.z:.4f})")
print(f"[AUDITORIA DIMS] largura_X={dims.x*100:.2f}cm prof_Y={dims.y*100:.2f}cm altura_Z={dims.z*100:.2f}cm")

# ------------------------------------------------------------------ 8. Renders de conferencia
world = bpy.data.worlds.new("Estudio")
scn.world = world
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (*rgb_lin((74, 76, 80)), 1.0)
bg.inputs["Strength"].default_value = 1.0


def add_luz(nome, tipo, energia, pos, rot_deg, cor=(255, 252, 245), tam=0.25):
    ld = bpy.data.lights.new(nome, type=tipo)
    ld.energy = energia
    ld.color = rgb_lin(cor)
    if tipo == "AREA":
        ld.size = tam
    lo = bpy.data.objects.new(nome, ld)
    bpy.context.collection.objects.link(lo)
    lo.location = pos
    lo.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    return lo


add_luz("Key", "AREA", 3.2, (-0.16, -0.24, 0.24), (52, 0, -32), (255, 250, 238), tam=0.28)
add_luz("Fill", "AREA", 1.3, (0.22, -0.18, 0.08), (75, 0, 48), (215, 228, 255), tam=0.35)
add_luz("Rim", "AREA", 2.0, (0.06, 0.26, 0.20), (-55, 0, 165), (255, 244, 225), tam=0.25)

cam_data = bpy.data.cameras.new("Cam")
cam_data.lens = 85.0
cam_obj = bpy.data.objects.new("Cam", cam_data)
bpy.context.collection.objects.link(cam_obj)
scn.camera = cam_obj

alvo_centro = Vector((-0.002, 0.0, 0.008))

scn.cycles.samples = 48
scn.cycles.use_denoising = False
scn.render.resolution_x = 768
scn.render.resolution_y = 768
scn.render.image_settings.file_format = "PNG"


def apontar_camera(pos, alvo):
    cam_obj.location = pos
    direcao = (alvo - pos).normalized()
    cam_obj.rotation_euler = direcao.to_track_quat("-Z", "Y").to_euler()


apontar_camera(Vector((-0.055, -0.255, 0.095)), alvo_centro)
scn.render.filepath = os.path.join(PASTA_VFX, "granada_3_4.png")
bpy.ops.render.render(write_still=True)

apontar_camera(Vector((-0.002, -0.275, 0.012)), alvo_centro)
scn.render.filepath = os.path.join(PASTA_VFX, "granada_frente.png")
bpy.ops.render.render(write_still=True)

apontar_camera(Vector((-0.002, -0.045, 0.285)), alvo_centro)
scn.render.filepath = os.path.join(PASTA_VFX, "granada_topo.png")
bpy.ops.render.render(write_still=True)

print("Renders concluidos em:", PASTA_VFX)
