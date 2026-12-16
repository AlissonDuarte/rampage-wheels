# Mini Tanque (segundo carro): esteiras, casco anguloso e torreta sobre coluna alta.
# Uso: blender --background --python arte/tanque.py   (Blender: Z para cima, frente +Y)
# Estrutura, nos, pivos e pecas 100% originais; acabamento PBR (secao 3.1), normais ponderadas e textura assada (AO + quinas + poeira).
import bpy, math, os, sys
from mathutils import Vector, Matrix

AQUI = os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.read_factory_settings(use_empty=True)


# ------------------------------------------------------------------ materiais
def _linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


MATS_INFO = {}


def material(nome, hexa, metal, rug, brilho=0.0, coat=None, spec=0.5, k_quina=0.14, k_poeira=0.09, cor_emissao=None):
    m = bpy.data.materials.new(nome)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    srgb = tuple(int(hexa[i:i + 2], 16) for i in (0, 2, 4))
    cor = tuple(_linear(c / 255.0) for c in srgb)
    b.inputs["Base Color"].default_value = (*cor, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rug
    if "Specular IOR Level" in b.inputs:
        b.inputs["Specular IOR Level"].default_value = spec
    if coat and "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat[0]
        b.inputs["Coat Roughness"].default_value = coat[1]
    if brilho > 0.0:
        em_c = cor_emissao if cor_emissao is not None else cor
        b.inputs["Emission Color"].default_value = (*em_c, 1.0)
        b.inputs["Emission Strength"].default_value = brilho
    MATS_INFO[nome] = {
        "mat": m,
        "srgb": srgb,
        "lin": cor,
        "emissivo": brilho > 0.0,
        "k_quina": k_quina,
        "k_poeira": k_poeira,
    }
    return m


AZUL = material("Mat_Armor_Blue", "2A589C", 0.12, 0.43, coat=(0.65, 0.16), k_quina=0.16, k_poeira=0.09)
CHUMBO = material("Mat_Metal_Gunmetal", "4A505A", 0.86, 0.38, k_quina=0.13, k_poeira=0.08)
ACO = material("Mat_Metal_Steel", "9CA3AE", 0.90, 0.29, k_quina=0.11, k_poeira=0.05)
BORRACHA = material("Mat_Rubber_Tire", "1D1F24", 0.00, 0.90, spec=0.35, k_quina=0.08, k_poeira=0.13)
ESCURO = material("Mat_Accent_Dark", "2D323B", 0.78, 0.44, k_quina=0.13, k_poeira=0.07)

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
    """Regra de toda peca: transform aplicado, modificador bevel e marca de grupo."""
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
    o = bpy.context.object
    o["curva"] = True
    return pronto(o, grupo, mat, r * 0.2)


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


# ------------------------------------------------------------------ acabamento compartilhado (normais ponderadas + bake Cycles)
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
            if pn.dot(n0) > 0.9990 and abs(n0.dot(pc) - d0) < 2.0e-4:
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
                att.data[li].value = 0.50


def unir(objs, nome, origem, seg_padrao=2):
    """Aplica chanfro, marca quinas analiticas, aplica normais ponderadas e une o grupo no pivo exato."""
    for o in objs:
        if o.data.users > 1:
            o.data = o.data.copy()
        _ativar(o)
        eh_esfera = o.name.startswith("Sphere")
        eh_curva = bool(o.get("curva", False))
        mat_o = o.data.materials[0] if o.data.materials else None
        eh_borracha = (mat_o is not None and mat_o.name == "Mat_Rubber_Tire")
        dim_max = max(o.dimensions)
        dim_min = min(o.dimensions)

        planos = [(p.normal.copy(), p.normal.dot(p.center)) for p in o.data.polygons] if not (eh_esfera or eh_curva) else None
        s_usado = 0
        for md in list(o.modifiers):
            if md.type == "BEVEL":
                # Estes tres carros sempre exportaram com chanfro de 1 segmento; manter assim
                # garante caixa delimitadora e contagem de pecas identicas as originais.
                md.segments = 1
                s_usado = md.segments
                bpy.ops.object.modifier_apply(modifier=md.name)
            else:
                bpy.ops.object.modifier_remove(modifier=md.name)

        _marcar_quinas(o.data, planos if s_usado > 0 else None, s_usado)
        for p in o.data.polygons:
            p.use_smooth = True
        liso = 66 if (eh_esfera or eh_curva) else 52
        o.data.set_sharp_from_angle(angle=math.radians(liso))
        if not (eh_esfera or eh_curva):
            wn = o.modifiers.new("wn", "WEIGHTED_NORMAL")
            wn.mode = "FACE_AREA"
            wn.weight = 100
            wn.keep_sharp = True
            bpy.ops.object.modifier_apply(modifier="wn")

    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = nome
    bpy.context.scene.cursor.location = origem
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return o


def assar_e_exportar(nome_atlas, destino_glb, z_poeira_max=0.66, z_topo=2.4):
    scn = bpy.context.scene
    for o in list(scn.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o)

    malhas = [o for o in scn.objects if o.type == "MESH"]
    elo_obj = scn.objects.get("elo")
    if elo_obj is not None:
        elo_obj.location.z += 8.0
    bpy.context.view_layer.update()

    RES = 2048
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
    bpy.ops.uv.smart_project(angle_limit=math.radians(76), island_margin=0.0014, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    atlas = bpy.data.images.new(nome_atlas, width=RES, height=RES, alpha=False)
    atlas.colorspace_settings.name = "sRGB"
    atlas.generated_color = (0.18, 0.20, 0.24, 1.0)

    QUENTE = tuple(_linear(c / 255.0) for c in (255, 232, 207))  # #FFE8CF
    AREIA = tuple(_linear(c / 255.0) for c in (216, 168, 115))   # #D8A873

    usados = {s.material.name for o in malhas for s in o.material_slots if s.material}
    orig_links = {}
    dummy_img = bpy.data.images.new("dummy_em", 16, 16)
    dummy_nodes = []

    for m_nome in sorted(usados):
        info = MATS_INFO[m_nome]
        m = info["mat"]
        nt = m.node_tree
        if info["emissivo"]:
            ti = nt.nodes.new("ShaderNodeTexImage")
            ti.image = dummy_img
            nt.nodes.active = ti
            dummy_nodes.append((nt, ti))
            continue

        bsdf = nt.nodes["Principled BSDF"]
        out = nt.nodes["Material Output"]

        geo = nt.nodes.new("ShaderNodeNewGeometry")
        sep_p = nt.nodes.new("ShaderNodeSeparateXYZ")
        sep_n = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(geo.outputs["Position"], sep_p.inputs["Vector"])
        nt.links.new(geo.outputs["Normal"], sep_n.inputs["Vector"])

        # Se Z > 6.0 (elo isolado), usa Z efetivo neutro (0.52 m) para leve poeira uniforme sem sombra da barriga
        eh_elo = nt.nodes.new("ShaderNodeMath")
        eh_elo.operation = "GREATER_THAN"
        eh_elo.inputs[1].default_value = 6.0
        nt.links.new(sep_p.outputs["Z"], eh_elo.inputs[0])

        z_mix = nt.nodes.new("ShaderNodeMix")
        z_mix.data_type = "FLOAT"
        z_mix.inputs[3].default_value = 0.50
        nt.links.new(eh_elo.outputs["Value"], z_mix.inputs["Factor"])
        nt.links.new(sep_p.outputs["Z"], z_mix.inputs[2])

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
        gz_map.inputs["From Min"].default_value = 0.18
        gz_map.inputs["From Max"].default_value = z_topo
        gz_map.inputs["To Min"].default_value = 0.90
        gz_map.inputs["To Max"].default_value = 1.05
        nt.links.new(z_mix.outputs[0], gz_map.inputs["Value"])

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
        p_map.inputs["From Min"].default_value = 0.14
        p_map.inputs["From Max"].default_value = z_poeira_max
        p_map.inputs["To Min"].default_value = info["k_poeira"]
        p_map.inputs["To Max"].default_value = 0.0
        nt.links.new(z_mix.outputs[0], p_map.inputs["Value"])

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

    if elo_obj is not None:
        elo_obj.location.z = 0.0
    bpy.context.view_layer.update()

    atlas.pack()
    os.makedirs(os.path.dirname(destino_glb), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=destino_glb, export_format="GLB", export_yup=True, export_apply=True)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in malhas)
    print("EXPORTADO", os.path.basename(destino_glb), "tris=", tris, "nos=", sorted(o.name for o in malhas))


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
# conves superior com frente inclinada (glacis)
perfil_x("Chassis", [(-2.45, 1.46), (2.45, 1.46), (2.68, 1.62), (1.42, 2.22), (-1.95, 2.22), (-2.45, 1.96)], 1.34, AZUL, bevel=0.08, afunila=(1.9, 0.86))
perfil_x("Chassis", [(1.56, 2.14), (2.42, 1.73), (2.52, 1.80), (1.66, 2.22)], 0.92, CHUMBO, bevel=0.035)
for sx in (-1, 1):
    # para-lamas inteiricos e saias blindadas em placas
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

# ------------------------------------------------------------------ exportacao: une por grupo, assa textura e exporta GLB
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

destino = os.path.join(AQUI, "..", "jogo", "modelos", "tanque.glb")
assar_e_exportar("tanque_acabamento", destino, z_poeira_max=0.92, z_topo=3.8)
