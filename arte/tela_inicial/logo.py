"""Logo RAMPAGE WHEELS (arte propria): letras de metal, placa e pneu modelados aqui e renderizados no Blender.
blender -b -t 4 -P arte/tela_inicial/logo.py -- <pasta> <pneu|placa> ; depois: python arte/tela_inicial/logo_montar.py <pasta>"""
import bpy, sys, math, os
OUT, CAMADA = sys.argv[-2], sys.argv[-1] # camada: pneu ou placa (rodam em paralelo)
AQUI = os.path.dirname(os.path.abspath(__file__)); JOGO = os.path.join(AQUI, "..", "..", "jogo")
TEX = os.path.join(JOGO, "menu", "tex")
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
fonte = bpy.data.fonts.load(os.path.join(JOGO, "fontes", "RobotoCondensed-Black.ttf"))

def mat(nome, cor, metal, rug, tex=None, esc=1.0, topo=None, y0=0, y1=1, rel=.0, tex_mix=.6):
    m = bpy.data.materials.new(nome); m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = n["Principled BSDF"]; b.inputs["Metallic"].default_value = metal; b.inputs["Roughness"].default_value = rug
    base = None
    geo = n.new("ShaderNodeNewGeometry")
    if topo:
        s = n.new("ShaderNodeSeparateXYZ"); l.new(geo.outputs["Position"], s.inputs[0])
        r = n.new("ShaderNodeMapRange"); r.inputs[1].default_value = y0; r.inputs[2].default_value = y1; l.new(s.outputs["Y"], r.inputs[0])
        c = n.new("ShaderNodeValToRGB"); e = c.color_ramp.elements
        e[0].color = (*topo[0], 1); e[1].color = (*topo[-1], 1)
        for i, k in enumerate(topo[1:-1]): x = e.new((i + 1) / (len(topo) - 1)); x.color = (*k, 1)
        l.new(r.outputs[0], c.inputs[0]); base = c.outputs[0]
    if tex:
        mp = n.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (esc,) * 3; l.new(geo.outputs["Position"], mp.inputs[0])
        def im(suf, cs):
            t = n.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(os.path.join(TEX, tex + suf + ".jpg")); t.image.colorspace_settings.name = cs; l.new(mp.outputs[0], t.inputs[0]); return t
        t = im("_cor", "sRGB")
        mx = n.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = "OVERLAY"; mx.inputs[0].default_value = tex_mix
        if base: l.new(base, mx.inputs[6])
        else: mx.inputs[6].default_value = (*cor, 1)
        l.new(t.outputs[0], mx.inputs[7]); base = mx.outputs[2]
        nm = n.new("ShaderNodeNormalMap"); nm.inputs[0].default_value = rel
        # normal em coordenadas do mundo XY: serve como relevo simples
        bp = n.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = rel; bp.inputs["Distance"].default_value = .03; l.new(im("_rug", "Non-Color").outputs[0], bp.inputs["Height"]); l.new(bp.outputs[0], b.inputs["Normal"])
    if base: l.new(base, b.inputs["Base Color"])
    else: b.inputs["Base Color"].default_value = (*cor, 1)
    return m

def texto(t, x, y, z, larg, alt, ext, bev, off, m, bres=2):
    c = bpy.data.curves.new(t, "FONT"); c.body = t; c.font = fonte; c.align_x = "CENTER"; c.size = 1; c.shear = .2
    c.extrude = ext; c.bevel_depth = bev; c.bevel_resolution = bres; c.offset = off; c.space_character = 1.04; c.resolution_u = 8
    o = bpy.data.objects.new(t, c); sc.collection.objects.link(o); c.materials.append(m)
    o.scale = (larg, alt, 1); o.location = (x, y, z); return o

def poli(pts, z, ext, bev, m):
    c = bpy.data.curves.new("p", "CURVE"); c.dimensions = "2D"; c.fill_mode = "BOTH"
    s = c.splines.new("POLY"); s.points.add(len(pts) - 1)
    for p, q in zip(s.points, pts): p.co = (*q, 0, 1)
    s.use_cyclic_u = True; c.extrude = ext; c.bevel_depth = bev; c.bevel_resolution = 1
    o = bpy.data.objects.new("p", c); sc.collection.objects.link(o); c.materials.append(m); o.location.z = z; return o

ouro = mat("ouro", (1, .5, .05), .55, .3, "Metal032", .35, [(.55, .07, .0), (.95, .22, .0), (1, .42, .02), (1, .62, .08), (1, .78, .25)], .14, 1.5, .5, .75)
aco = mat("aco", (.7, .74, .8), .75, .32, "Metal032", .35, [(.3, .35, .42), (.68, .73, .8), (.92, .95, 1), (1, 1, 1)], -1.31, -.12, .5, .7)
placa = mat("placa", (.045, .055, .07), .7, .45, "Metal032", .4, None, 0, 1, .4, .4)
escuro = mat("escuro", (.012, .012, .016), .3, .5)
borda = mat("borda", (.33, .37, .43), .9, .3)
xadrez = mat("xadrez", (.34, .38, .44), .7, .38, "DiamondPlate008C", .55, None, 0, 1, 1.0, .9)
borr = mat("borracha", (.006, .006, .007), .0, .5)
rebite = mat("rebite", (.5, .55, .6), .9, .3)

G1, G2 = [], []
# letras: y da linha de base
LR = dict(x=-.24, y=.14, larg=1.98, alt=2.3); LW = dict(x=-.16, y=-1.31, larg=1.83, alt=1.92)
for t, L, m in (("RAMPAGE", LR, ouro), ("WHEELS", LW, aco)):
    G2.append(texto(t, L["x"], L["y"], .34, L["larg"], L["alt"], .06, .028, -.004, m, 1))
    G2.append(texto(t, L["x"], L["y"], .12, L["larg"], L["alt"], .16, .02, .04, escuro))
# placa de tras (contorno do conjunto)
sh = lambda x, y: (x + y * .2, y)
corpo = [(-3.42, 1.6), (-3.18, .02), (-2.52, .02), (-2.38, -1.3), (-2.2, -1.42), (2.1, -1.42), (2.36, -1.2), (2.62, .02), (3.12, .02), (3.18, 1.6)]
corpo = [(-3.45, 1.55), (-3.28, 1.2), (-3.48, .02), (-2.62, .02), (-2.52, -1.32), (-2.36, -1.46), (2.0, -1.46), (2.36, -1.22), (2.62, .02), (3.12, .02), (3.6, 1.55)]
G2.append(poli(corpo, -.12, .06, .03, placa))
k = [(x * 1.022, (y - .1) * 1.045 + .1) for x, y in corpo]
G2.append(poli(k, -.22, .05, .035, borda))
# asas de chapa xadrez
for lado in (-1, 1):
    for i, (y, x0, x1) in enumerate(((.92, 2.7, 4.55), (.4, 2.5, 4.32), (-.14, 2.1, 4.02))):
        h = .4
        a, b = lado * x0, lado * x1
        inc = .34
        pts = [(a, y + h / 2), (b, y + h / 2), (b - lado * inc, y - h / 2), (a, y - h / 2)]
        if lado > 0: pts = pts[::-1]
        G2.append(poli(pts, -.42, .05, .03, borda))
        cx = (a + b) / 2
        pin = [(cx + (px - cx) * .945, y + (py - y) * .76) for px, py in pts]
        G2.append(poli(pin, -.35, .05, .012, xadrez))
        for px in (b - lado * .3,):
            bpy.ops.mesh.primitive_uv_sphere_add(radius=.038, location=(px, y + .06, -.27)); o = bpy.context.object; o.data.materials.append(rebite); G2.append(o)
# rebites na placa de baixo
for x in (-2.3, 2.12):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=.05, location=(x, -1.3, -.03)); o = bpy.context.object; o.data.materials.append(rebite); G2.append(o)
# pneu
R = 1.72; cy = .1
bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=.36, major_segments=96, minor_segments=20, location=(0, cy, -1.1)); o = bpy.context.object; o.scale.z = 1.3; o.data.materials.append(borr); bpy.ops.object.shade_smooth(); G1.append(o)
for rr in (R - .12, R + .14):
    bpy.ops.mesh.primitive_torus_add(major_radius=rr, minor_radius=.022, major_segments=96, minor_segments=8, location=(0, cy, -.66 if rr < R else -.68)); o = bpy.context.object; o.data.materials.append(borr); G1.append(o)
N = 34
for i in range(N):
    a = 2 * math.pi * i / N
    for z, da in ((-.86, 0), (-1.3, .09)):
        bpy.ops.mesh.primitive_cube_add(size=1, location=((R + .3) * math.cos(a + da), cy + (R + .3) * math.sin(a + da), z), rotation=(0, 0, a + .25))
        o = bpy.context.object; o.scale = (.34, .2, .42); md = o.modifiers.new("b", "BEVEL"); md.width = .035; o.data.materials.append(borr); G1.append(o)

w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
e = w.node_tree.nodes.new("ShaderNodeTexEnvironment"); e.image = bpy.data.images.load(os.path.join(TEX, "estudio.hdr"))
w.node_tree.links.new(e.outputs[0], w.node_tree.nodes["Background"].inputs[0]); w.node_tree.nodes["Background"].inputs[1].default_value = .5
def luz(loc, en, tam, cor):
    d = bpy.data.lights.new("l", "AREA"); d.energy = en; d.size = tam; d.color = cor
    o = bpy.data.objects.new("l", d); sc.collection.objects.link(o); o.location = loc
    from mathutils import Vector
    o.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
luz((-3, 6, 6), 430, 3, (1, .95, .86)); luz((5, 4, 3), 300, 2, (1, .62, .3)); luz((-5, -4, 4), 150, 3, (.6, .78, 1)); luz((0, 1, 9), 90, 5, (1, 1, 1))
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"; cam.data.ortho_scale = 10; cam.location = (0, .15, 12)
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 40; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 5
sc.render.film_transparent = True; sc.render.resolution_x = 1500; sc.render.resolution_y = 780
sc.view_settings.view_transform = "Standard"; sc.render.image_settings.color_mode = "RGBA"
for nome, mostra, some in (("pneu", G1, G2), ("placa", G2, G1)):
    if nome != CAMADA: continue
    for o in mostra: o.hide_render = False
    for o in some: o.hide_render = True
    sc.render.filepath = os.path.join(OUT, nome + ".png"); bpy.ops.render.render(write_still=True)
