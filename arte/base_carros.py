# Ferramentas de Blender (materiais, pecas, acabamento e bake) usadas por razor.py e interceptador.py.
# Vieram do tanque.py antigo; nao rode este arquivo sozinho.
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
