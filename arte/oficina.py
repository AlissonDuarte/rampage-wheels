"""Clash of Cars • Blender 5.3. Coordenadas locais em metros, +Y frente, Z alto.
Executar cada gerador com blender -b -t 4 -P arte/<nome>.py.
"""

import math, bpy, bmesh, numpy as np, zlib, struct, tempfile
from math import pi, tau, sin, cos, radians as rad
from mathutils import Vector as V, Euler, Matrix
from mathutils.bvhtree import BVHTree
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
S = (-1, 1)
P, D, A, G, M, C, R, W, B, L, T, E, H, U, I = "pdagmcrwbltehui"


def palette():
    return {
        P: (
            "Pintura de identidade",
            dict(carro="1E5CD7", tanque="2A589C", interceptador="C9461C", razor="B4BECB")[car],
            0.22 if razor else 0.12,
            0.42 if razor else 0.45,
            0.65,
            0.15 if razor else 0.16,
        ),
        D: ("Pintura secundária escura", "2C3440" if razor else "163F9E", 0.12, 0.50, 0.45, 0.20),
        A: ("Pintura de acento", "C42F22" if razor else "FF8A1A", 0.1, 0.4, 0.62, 0.16),
        G: ("Gunmetal", "434B57", 0.88, 0.38, 0, 0),
        M: ("Aço claro", "B7C1CC", 0.92, 0.30, 0, 0),
        C: ("Cobre queimado", "B56A3C", 0.85, 0.36, 0, 0),
        R: ("Borracha", "1D1F24", 0, 0.90, 0, 0),
        W: (
            "Vidro ciano" if buggy else "Vidro fumê",
            "5CCBFA" if buggy else "172633",
            0,
            0.12 if buggy else 0.1,
            0.7,
            0.08 if buggy else 0.06,
        ),
        B: ("Osso", "E4D7B8", 0, 0.62, 0, 0),
        L: ("Branco-quente", "FFE2A8", 0, 0.3, 0, 0, 3),
        T: ("Vermelho-lanterna", "FF2E22", 0, 0.3, 0, 0, 2.2),
        E: ("Âmbar de sinalização", "FF9A1C", 0, 0.3, 0, 0, 2.4),
        H: ("Ciano do Tanque", "3FBCFF", 0, 0.3, 0, 0, 2.2),
        U: ("Laranja-brasa", "FF5518", 0, 0.3, 0, 0, 3),
        I: ("Azul-piloto", "3D9CFF", 0, 0.3, 0, 0, 2.6),
    }


def node(name, loc=(0, 0, 0), parent=None):
    global group
    group = name
    nodes[name] = (V(loc), parent, [])


def part(mat, v, f, b=0, k=2, tag=""):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in v]
    for face in f:
        bm.faces.new([vs[i] for i in face])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()
    bevel_faces = set()
    if b:
        ed = [e for e in bm.edges if e.calc_face_angle(0) > rad(28)]
        if ed:
            bevel_faces = set(
                bmesh.ops.bevel(
                    bm, geom=ed, offset=b, segments=k, profile=0.5, affect="EDGES", clamp_overlap=True
                )["faces"]
            )
    bm.normal_update()
    bm.verts.index_update()
    # Fator de curvatura local pela variação das normais entre faces vizinhas.
    curve = []
    for t in bm.verts:
        bend = max((e.calc_face_angle_signed(0) for e in t.link_edges), default=0)
        curve.append(max(0, min(1, bend / 0.55)) if b else 0)
    nodes[group][2].append(
        (
            mat,
            [v.co.copy() for v in bm.verts],
            [[v.index for v in p.verts] for p in bm.faces],
            tag,
            curve,
            [p in bevel_faces for p in bm.faces],
        )
    )
    bm.free()


def skin(m, rows, b=0, k=2, tag="", loop=False):
    n = len(rows[0])
    l = len(rows)
    f = [] if loop else [range(n), range(n * (l - 1), n * l)]
    for i in range(l if loop else l - 1):
        for j in range(n):
            a = i * n
            c = (i + 1) % l * n
            h = (j + 1) % n
            f.append((a + j, a + h, c + h, c + j))
    part(m, sum(rows, []), f, b, k, tag)


def box(m, pos, size, b=0.035, k=2, rot=(0, 0, 0), taper=(1, 1), tag=""):
    x, y, z = [d / 2 for d in size]
    r = Euler(rot).to_matrix()
    skin(
        m,
        [
            [
                V(pos)
                + r @ V((u * x * (taper[0] if s > 0 else 1), v * y * (taper[1] if s > 0 else 1), s * z))
                for u, v in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
            ]
            for s in S
        ],
        min(b, min(size) * 0.47),
        k,
        tag,
    )


def side(m, x, w, yz, b, k=2, tag="", top=0):
    lo = min(z for y, z in yz)
    hi = max(z for y, z in yz)
    skin(m, [[(x + s * (w / 2 - top * (z - lo) / (hi - lo)), y, z) for y, z in yz] for s in S], b, k, tag)


def lathe(m, pos, profile, axis="Y", n=20, b=0, k=2, tag="", loop=False):
    q = V((0, 0, 1)).rotation_difference(
        V(dict(X=(1, 0, 0), Y=(0, 1, 0), Z=(0, 0, 1)).get(str(axis), axis))
    )
    skin(
        m,
        [
            [V(pos) + q @ V((r * cos(tau * i / n), r * sin(tau * i / n), t)) for i in range(n)]
            for t, r in profile
        ],
        b,
        k,
        tag,
        loop,
    )


def cyl(m, pos, r, h, axis="Z", b=0.012, n=16, r2=None, k=2, tag=""):
    lathe(m, pos, [(-h / 2, r), (h / 2, r if r2 is None else r2)], axis, n, b, k, tag)


def rod(m, a, c, r, r2=None, n=10, b=0):
    d = V(c) - V(a)
    cyl(m, (V(c) + V(a)) / 2, r, d.length, d.normalized(), b, n, r2, 1)


def hose(m, pts, r, n=8):
    pts = list(map(V, pts))
    rows = []
    axis = None
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if axis is None:
            axis = d.orthogonal().normalized()
        axis = d.cross(axis).cross(d).normalized()
        rows.append(
            [p + r * (axis * cos(tau * j / n) + d.cross(axis) * sin(tau * j / n)) for j in range(n)]
        )
    skin(m, rows)


def rim(m, pos, r, t, axis="Y", n=20):
    lathe(m, pos, [(t * cos(i * pi / 4), r + t * sin(i * pi / 4)) for i in range(8)], axis, n, loop=True)


def ball(m, p, r, sz=(1, 1, 1)):
    skin(
        m,
        [
            [
                V(p)
                + V(
                    (
                        sz[0] * r * cos(a) * cos(i * pi / 8),
                        sz[1] * r * cos(a) * sin(i * pi / 8),
                        sz[2] * r * sin(a),
                    )
                )
                for i in range(16)
            ]
            for a in np.linspace(-1.48, 1.48, 10)
        ],
    )


def arch(m, x, y, z, r, w, t, angle, b, tag=""):
    rows = []
    for a in np.linspace(rad(angle), pi - rad(angle), 17):
        rows.append(
            [
                (x + u * w / 2, y + (r + v * t / 2) * cos(a), z + (r + v * t / 2) * sin(a))
                for u, v in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
            ]
        )
    skin(m, rows, min(b, t * 0.479), 2, tag)


def wheel(s, r, w, spare=False):
    # A banda é uma única superfície fechada. Os ressaltos compartilham vértices com o pneu.
    count = 9 if razor else 8
    a = 0.345 if razor else r * 0.60 if buggy else 0.30
    rows = []
    for j in range(count):
        for step, raise_by in [(0, 0), (0.16, 0), (0.21, 0.024), (0.71, 0.024), (0.76, 0)]:
            theta = tau * (j + step) / count
            row = []
            for u, h in [
                (-0.5, a - 0.012),
                (-0.5, r - 0.10),
                (-0.45, r - 0.049),
                (-0.39, r - 0.029 + raise_by),
                (-0.04, r - 0.024 + raise_by),
                (0, r - 0.032),
                (0.04, r - 0.024 + raise_by),
                (0.39, r - 0.029 + raise_by),
                (0.45, r - 0.049),
                (0.5, r - 0.10),
                (0.5, a - 0.012),
                (0.35, a - 0.025),
                (-0.35, a - 0.025),
            ]:
                t = theta + 0.14 * (1 - abs(u) * 2)
                row.append((s * w * u, cos(t) * h, sin(t) * h))
            rows.append(row)
    skin(R, rows, loop=True)
    cyl(G, (0, 0, 0), a, w * 0.83, "X", 0.028, 24)
    x = s * w * 0.491
    rim(M, (x, 0, 0), a, 0.031, "X", 24)
    ns = 6 if buggy else 5
    for i in range(ns):
        q = tau * i / ns
        box(
            P if buggy else M,
            (x, -sin(q) * a * 0.55, cos(q) * a * 0.55),
            (0.035 if razor else 0.072, 0.105 if buggy else 0.11 if razor else 0.10, a * 0.93),
            0.012,
            1,
            (q + (0.33 if razor else 0.12), 0, 0),
            (0.95, 0.7),
        )
    cyl(M, (x, 0, 0), 0.13 if razor else 0.16 if sedan else r * 0.22, 0.12, "X", 0.02, 12)
    if razor:
        rod(G, (x, 0, 0), (x + s * 0.19, 0, 0), 0.075, 0.009, 7)
    else:
        cyl(A if buggy else G, (x + 0.063 * s, 0, 0), 0.077, 0.045, "X", 0.008, 8, k=1)
    if spare:
        for mat, v, f, tag, c, fl in nodes[group][2][start_spare:]:
            for i, p in enumerate(v):
                v[i] = V((0, -1.87, 1.40)) + Matrix.Rotation(-pi / 2, 3, "Y") @ p * 0.88


def wheels():
    for s in S:
        for front in (True, False):
            y, z, x, r, w = dimensions(front)
            node("roda_" + ("f" if front else "t") + ("e" if s < 0 else "d"), (s * x, y, z))
            wheel(s, r, w)


def dimensions(f):
    if buggy:
        return (1.12, 0.62, 1.24, 0.60, 0.65) if f else (-1.12, 0.74, 1.32, 0.71, 0.75)
    if sedan:
        return (1.4 if f else -1.35, 0.52, 1.12, 0.52, 0.56)
    return (1.46, 0.53, 1.08, 0.505, 0.48) if f else (-1.36, 0.53, 1.12, 0.505, 0.62)


def exhaust(x, y, z, r, m):
    lathe(
        m,
        (x, y, z),
        [
            (0, r * 0.84),
            (0.018, r),
            (0.12, r),
            (0.14, r * 0.9),
            (0.50, r * 0.9),
            (0.50, r * 0.62),
            (0.014, r * 0.62),
        ],
        "Y",
        16,
        loop=True,
    )
    cyl(G, (x, y + 0.07, z), r * 0.69, 0.05, "Y", 0)


def begin(name):
    global nodes, car, razor, sedan, buggy, tank, pal
    bpy.ops.wm.read_factory_settings(use_empty=True)
    car = name
    razor, sedan, buggy, tank = [name == i for i in ("razor", "interceptador", "carro", "tanque")]
    nodes = {}
    pal = palette()


def rgb(h):
    return np.array(list(bytes.fromhex(h)), float)


def linear(h):
    v = rgb(h) / 255
    return tuple(np.where(v < 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)) + (1,)


def material(m, img):
    desc, h, metal, rough, coat, cc, *emit = pal[m]
    ma = bpy.data.materials.new(desc)
    if not ma.node_tree:
        ma.use_nodes = True
    net = ma.node_tree
    bs = net.nodes.get("Principled BSDF")
    for name, val in [
        ("Metallic", metal),
        ("Roughness", rough),
        ("Coat Weight", coat),
        ("Coat Roughness", cc),
        ("Base Color", linear(h)),
    ]:
        bs.inputs[name].default_value = val
    if emit:
        bs.inputs["Emission Color"].default_value = linear(h)
        bs.inputs["Emission Strength"].default_value = emit[0]
    else:
        tex = net.nodes.new("ShaderNodeTexImage")
        tex.image = img
        net.links.new(tex.outputs[0], bs.inputs["Base Color"])
    return ma


def png(p, a):
    def chunk(t, s):
        return struct.pack(">I", len(s)) + t + s + struct.pack(">I", zlib.crc32(t + s))

    data = b"".join(b"\0" + row.tobytes() for row in a[::-1])
    p.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", 1024, 1024, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(data, 7))
        + chunk(b"IEND", b"")
    )


def paint(tag, xyz, n, base):
    x, y, z = xyz.T
    ax = abs(x)
    ink = np.tile(base, (len(x), 1))

    def stripe(mask, h):
        ink[mask] = rgb(h)

    def slot(t, period):
        return abs((t + period / 2) % period - period / 2)

    if tag == "bug":
        stripe((ax < 0.15) & (y > 0.40) & (z > 1.03), "FF8A1A")
        stripe((ax > 0.71) & (z < 1.01), "163F9E")
        stripe((ax > 0.8) & (z > 0.86) & (z < 0.918), "FF8A1A")
        stripe((ax < 0.35) & (y < -1.15) & (y > -1.61) & (slot(y, 0.13) < 0.026) & (z > 1.13), "163F9E")
    if tag == "chev":
        t = y - 1.12 - 0.52 * abs(ax - 1.24)
        stripe((abs(t - 0.05) < 0.04) | (abs(t + 0.17) < 0.04), "FF8A1A")
    if tag == "armor":
        stripe((abs(z - 3.41) < 0.044) & (y < -0.58) & (y > -0.93), "B9D2F2")
    if tag == "skirt":
        stripe((slot(y, 0.99) < 0.33) & (abs(z - 1.17) < 0.067), "243755")
        stripe((slot(y + 0.495, 0.99) < 0.022), "203E71")
        stripe((slot(y + 0.35, 0.5) ** 2 + (z - 1.35) ** 2) < 0.0015, "B7C1CC")
    if tag == "deck":
        stripe((y > 1.62) & (y < 2.43) & (ax < 0.94) & (z > 1.69), "434B57")
        stripe((ax < 0.66) & (y < -0.98) & (y > -1.86) & (slot(y, 0.14) < 0.034) & (z > 2.15), "243755")
    if tag == "crate":
        stripe(abs(z - 1.71) < 0.022, "263446")
        stripe(abs(y + 1.15) < 0.035, "B9D2F2")
    if tag == "apron":
        stripe((abs(z - 0.561) < 0.041) & (y > 2.12), "434B57")
    if tag == "body":
        if sedan:
            stripe((abs(ax - 0.355) < 0.04) & (y > 0.68) & (y < 2.12) & (z > 1.17), "FFE0A6")
        else:
            stripe((abs(ax - 0.095) < 0.045) & (y > 0.60) & (y < 2.17) & (z > 1.02), "2C3440")
            stripe((y < -1.37) & (z > 1.0), "2C3440")
        stripe((abs(y + 0.52) < 0.021) & (ax > 0.92) & (z > 0.67), "434B57")
    if tag == "door":
        stripe(ax > 0, "9D341A")
        stripe(
            (abs(z - 0.94) < 0.13)
            & (abs(y + 0.1) < 0.37)
            & (slot(y + 0.10 - 0.29 * (z - 0.94), 0.265) < 0.06),
            "482C2A",
        )
        stripe(((abs(y + 0.10) - 0.39) ** 2 + (abs(z - 0.94) - 0.145) ** 2) < 0.00115, "B7C1CC")
    if tag == "skull":
        stripe(((ax - 0.092) / 0.08) ** 2 + ((z - 0.967) / 0.067) ** 2 < 1, "302F32")
        stripe((ax < 0.034) & (abs(z - 0.875) < 0.036), "302F32")
        stripe((slot(x + 0.035, 0.07) < 0.012) & (z < 0.84), "453D39")
    if tag == "jaw":
        stripe((slot(x, 0.14) < 0.027) & (z > 0.83) & (z < 0.93), "707783")
    if tag == "hood":
        stripe((abs(y - 1.31) < 0.365) & (slot(y - 1.31 + 0.095, 0.19) < 0.046), "192737")
    if tag == "jacket":
        stripe((slot(y, 0.115) ** 2 + slot(z, 0.12) ** 2) < 0.00065, "202630")
    return ink


def world(name):
    p, parent, _ = nodes[name]
    return p + world(parent) if parent else p


def finish():
    # Um atlas: projeções métricas dos painéis grandes e faixas reutilizáveis
    # para a cor/oclusão das ferragens e dos pequenos volumes repetidos.
    objs = {}
    vertices = []
    faces = []
    charts = []
    info = {}
    used = set()
    for name, (loc, parent, parts) in nodes.items():
        v = []
        f = []
        attributes = []
        colors = []
        curve = []
        for idx, (m, vv, ff, tag, c, fl) in enumerate(parts):
            if m not in colors:
                colors.append(m)
            attributes.extend([(idx, m, tag, beveled) for beveled in fl])
            f.extend([[len(v) + i for i in face] for face in ff])
            v.extend(vv)
            curve.extend(c)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(v, [], f)
        mesh.update()
        o = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(o)
        objs[name] = o
        o.location = loc
        if parent:
            o.parent = objs[parent]
        used.update(colors)
        pos = [t + world(name) for t in v]
        if name != "elo":
            faces.extend([[len(vertices) + i for i in face] for face in f])
            vertices.extend(pos)
        uv = mesh.uv_layers.new(name="UVMap")
        for p, (idx, m, tag, beveled) in zip(mesh.polygons, attributes):
            p.material_index = 0  # atribuído após criação dos slots
            p.use_smooth = True
            if tag and not beveled and p.area > 0.003 and max(map(abs, p.normal)) > 0.70:
                if p.normal.z < -0.65:
                    continue
                if tag in (
                    "apron",
                    "body",
                    "bug",
                    "deck",
                    "skirt",
                    "jaw",
                    "door",
                    "crate",
                    "skull",
                    "chev",
                    "rear",
                    "hood",
                    "jacket",
                    "cab",
                    "wing",
                    "armor",
                    "turret",
                ):
                    if (
                        tag in ("skirt", "door", "skull", "hood", "jaw")
                        and abs(
                            p.normal[0 if tag in ("skirt", "door") else 1 if tag in ("jaw", "skull") else 2]
                        )
                        < 0.78
                    ):
                        continue
                    if tag in ("skirt", "door") and p.center.x * p.normal.x < 0:
                        continue
                    if tag in ("chev", "rear") and p.normal.z < 0.25:
                        continue
                    charts.append((name, p.index, p.area))
        info[name] = (colors, attributes, np.array(pos), np.array(curve))
        mesh.set_sharp_from_angle(angle=rad(40))
    tree = BVHTree.FromPolygons(vertices, faces)
    dirs = [
        V((cos(i * 2.39996) * math.sqrt(1 - u * u), sin(i * 2.39996) * math.sqrt(1 - u * u), u))
        for i in range(12)
        for u in [(i + 0.5) / 12]
    ]

    def ao(x, n):
        q = V((0, 0, 1)).rotation_difference(n)
        p = V(x) + n * 0.008
        oc = 0
        for d in dirs:
            t = tree.ray_cast(p, q @ d, 0.38)[3]
            if t != None:
                oc += 1 - t / 0.38
        return max(0.63, 1 - 0.038 * oc)

    atlas = np.zeros((1024, 1024, 3), float)
    mask = np.zeros((1024, 1024), bool)
    height = 3.94 if tank else 2.58 if sedan else 2.48
    # Cada faixa combina valor (horizontal) e poeira/realce (vertical).
    strips = {}
    for m in sorted(used):
        if len(pal[m]) > 6:
            continue
        u = len(strips) * 112
        strips[m] = u
        value = np.clip((np.arange(112) - 5) / 101, 0, 1) * 0.72 + 0.45
        for j in range(96):
            h = (j - 48) / 40
            col = rgb(pal[m][1]) * value[:, None]
            w = min(abs(h), 1) * (0.16 if h > 0 else 0.18)
            atlas[j, u : u + 112] = col * (1 - w) + rgb("FFE8CF" if h > 0 else "D8A873") * w
        mask[:96, u : u + 112] = True

    def shade(z):
        h = np.clip(z / height, 0, 1)
        return np.interp(h, [0, 0.28, 0.48, 0.79, 1], [0.80, 0.97, 1.015, 1.055, 1.12]), np.clip(
            1 - h / 0.35, 0, 1
        )

    # Parametrização plana por face, sem sobreposição. Espelhar os pares.
    rects = []
    twins = {}
    copies = []
    for name, i, area in charts:
        o = objs[name]
        p = o.data.polygons[i]
        _, attrs, pos, _ = info[name]
        idx, m, tag, _ = attrs[i]
        xyz = pos[list(p.vertices)]
        n = p.normal.copy()
        a = V((1, 0, 0)) if abs(n.x) < 0.75 else V((0, 1, 0))
        bv = n.cross(a).normalized()
        av = bv.cross(n)
        xy = xyz @ np.array([av, bv]).T
        xy -= xy.min(axis=0)
        if xy[:, 1].max() > xy[:, 0].max():
            xy = xy[:, ::-1]
        span = xy.max(axis=0)
        if min(span) < 0.045:
            continue
        if xyz[:, 0].max() < 0 or xyz[:, 0].min() > 0:
            key = (
                m,
                tag,
                tuple(sorted(map(tuple, np.abs(xyz * [1, 0, 0]).round(4) + np.round(xyz * [0, 1, 1], 4)))),
            )
            if key in twins:
                other, face, points = twins[key]
                order = np.argmin(
                    np.linalg.norm(xyz[:, None, :] * [-1, 1, 1] - points[None, :, :], axis=2), axis=1
                )
                if len(set(order)) == len(xyz):
                    copies.append((name, i, other, face, order))
                    continue
            twins[key] = name, i, xyz
        rects.append((name, i, xyz, n, m, tag, xy, span))
    # Areas menores de tinta reutilizam ilhas por acabamento e formato.
    # Mesmo as costuras estreitas conservam a escala metrica do painel.
    done = {(t[0], t[1]) for t in rects + copies}
    tiles = {}
    for name, o in objs.items():
        colors, attrs, pos, _ = info[name]
        for p, (_, m, tag, fillet) in zip(o.data.polygons, attrs):
            if m not in (P, A, D) or (name, p.index) in done or p.area < 1e-9:
                continue
            xyz = pos[list(p.vertices)]
            edges = xyz - np.roll(xyz, 1, axis=0)
            a = V(edges[np.argmax(np.linalg.norm(edges, axis=1))]).normalized()
            v = p.normal.cross(a).normalized()
            xy = xyz @ np.array([a, v]).T
            xy -= xy.min(0)
            if xy[:, 1].max() > xy[:, 0].max():
                xy = xy[:, ::-1]
            size = xy.max(0)
            if min(size) < 1e-6:
                continue
            center = xyz.mean(0)
            lower = center[2] < height * 0.31
            tone = "highlight" if fillet else "lower" if lower else "base"
            if not fillet and not lower and not name.startswith("roda") and ao(center, p.normal) < 0.76:
                tone = "cavity"
            key = (m, tone, size[1] > 0.12, size[1] > 0.48)
            tiles.setdefault(key, []).append((name, p.index, xy))
    for key, entries in tiles.items():
        span = np.max([xy.max(0) for _, _, xy in entries], axis=0)
        rects.append((None, key, None, None, key[0], None, np.zeros((1, 2)), span))

    def pack(scale, order):
        skyline = np.zeros(1024, dtype=int) + 100
        items = []
        for name, i, xyz, n, m, tag, xy, span in sorted(
            rects, key=lambda r: -(r[-1][1] ** (1 - order)) * (r[-1][0] ** order)
        ):
            w, h = np.ceil(span * scale).astype(int) + (7 if tank else 9)
            if w > 1024:
                return
            levels = np.lib.stride_tricks.sliding_window_view(skyline, w).max(1)
            x = np.argmin(levels)
            y = levels[x]
            if y + h > 1024:
                return
            skyline[x : x + w] = y + h
            items.append(
                (
                    name,
                    i,
                    xyz,
                    n,
                    m,
                    tag,
                    xy * scale + [x + 3, y + 3] if tank else xy * scale + [x + 4, y + 4],
                )
            )
        return items

    density = 140
    while True:
        for weight in (0, 0.25, 0.5, 0.75, 1):
            items = pack(density, weight)
            if items:
                break
        if items:
            break
        density -= 1
        assert density > 65
    print("ATLAS", car, density, len(items), flush=True)
    allocated = set()
    for name, i, xyz, n, m, tag, xy in items:
        if name is None:
            entries = tiles[i]
            extent = np.ceil(np.max([a.max(0) for _, _, a in entries], axis=0) * density).astype(int) + 1
            x, y = map(int, xy[0])
            w, h = extent
            tone = i[1]
            color = rgb(pal[m][1])
            if tone == "highlight":
                color = color * 0.88 + rgb("FFE8CF") * 0.12
            elif tone == "lower":
                color = color * 0.80 + rgb("D8A873") * 0.13
            elif tone == "cavity":
                color = color * 0.68
            atlas[y : y + h, x : x + w] = color
            mask[y : y + h, x : x + w] = True
            for obj, index, local in entries:
                me = objs[obj].data
                p = me.polygons[index]
                uv = me.uv_layers.active.data
                # As faces menores aproveitam a margem da ilha compartilhada.
                if tank:
                    room = (extent - 1) / np.maximum(local.max(0) * density, 1e-7)
                    local = local * np.minimum(room, 1.06)
                for l, t in zip(p.loop_indices, local):
                    uv[l].uv = (xy[0] + t * density + 0.5) / 1024
                allocated.add((obj, index))
            continue
        me = objs[name].data
        p = me.polygons[i]
        uv = me.uv_layers.active.data
        for l, t in zip(p.loop_indices, xy):
            uv[l].uv = (t + 0.5) / 1024
        allocated.add((name, i))
        # Amostrar o plano real e traçar raios hemisféricos, sem iluminação direcional.
        low = np.floor(xy.min(0)).astype(int)
        hi = np.ceil(xy.max(0)).astype(int)
        yy, xx = np.mgrid[low[1] : hi[1] + 1, low[0] : hi[0] + 1]
        a = xx.ravel()
        b = yy.ravel()
        inside = np.zeros(len(a), bool)
        dist = np.full(len(a), 1e5)
        for j, (px, py) in enumerate(xy):
            dx, dy = xy[j - 1] - xy[j]
            if abs(dy) > 1e-8:
                inside ^= ((py > b) != (py + dy > b)) & (a < px + (b - py) * dx / dy)
            t = np.clip(((a - px) * dx + (b - py) * dy) / max(1e-9, dx * dx + dy * dy), 0, 1)
            # Ignorar transicoes suaves entre as secoes do mesmo painel.
            if tag in ("chev", "rear") and abs(xyz[j, 0] - xyz[j - 1, 0]) > 0.12:
                continue
            if tag in ("bug", "body") and abs(xyz[j, 1] - xyz[j - 1, 1]) < 0.002:
                continue
            dist = np.minimum(dist, np.hypot(a - px - t * dx, b - py - t * dy))
        a, b = a[inside], b[inside]
        coords = (
            np.c_[a, b, np.ones(len(a))] @ np.linalg.lstsq(np.c_[xy, np.ones(len(xy))], xyz, rcond=None)[0]
        )
        c = paint(tag, coords, n, rgb(pal[m][1]))
        value, dust = shade(coords[:, 2])
        occ = np.array([ao(t, n) for t in coords])
        c *= np.maximum(0.45, value * occ)[:, None]
        edge = 0.135 * np.clip(1 - dist[inside] / (0.040 * density), 0, 1)[:, None]
        c = c * (1 - edge) + rgb("FFE8CF") * edge
        w = 0.18 * dust[:, None]
        atlas[b, a] = c * (1 - w) + rgb("D8A873") * w
        mask[b, a] = True
    for name, i, other, face, order in copies:
        me = objs[name].data
        peer = objs[other].data
        src = [peer.uv_layers.active.data[j].uv.copy() for j in peer.polygons[face].loop_indices]
        for l, j in zip(me.polygons[i].loop_indices, order):
            me.uv_layers.active.data[l].uv = src[j]
        allocated.add((name, i))
    # Margem de quatro texels para filtragem.
    for _ in range(4):
        old = mask.copy()
        for axis in (0, 1):
            for direction in (1, -1):
                grow = np.roll(old, direction, axis) & ~mask
                atlas[grow] = np.roll(atlas, direction, axis)[grow]
                mask |= grow
    # Estender as cores pelos vazios para proteger os mipmaps.
    for step in [4, 8, 16, 32, 64, 128, 256, 512]:
        for axis in (0, 1):
            for direction in (step, -step):
                grow = np.roll(mask, direction, axis) & ~mask
                atlas[grow] = np.roll(atlas, direction, axis)[grow]
                mask |= grow
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / (car + "_BaseColor.png")
        png(path, np.clip(atlas, 0, 255).astype("uint8"))
        img = bpy.data.images.load(str(path))
        img.pack()
        mats = {m: material(m, img) for m in used}
        for name, o in objs.items():
            mesh = o.data
            colors, attrs, pos, bend = info[name]
            for m in colors:
                mesh.materials.append(mats[m])
            uv = mesh.uv_layers.active.data
            val, dust = shade(pos[:, 2])
            for p, (_, m, tag, beveled) in zip(mesh.polygons, attrs):
                p.material_index = colors.index(m)
                if (name, p.index) in allocated or m not in strips:
                    continue
                iswheel = name.startswith("roda") or name == "elo"
                normal = p.normal.copy()
                center = V(np.mean(pos[list(p.vertices)], axis=0))
                occ = 1 if iswheel else ao(center, normal)
                for li, vi in zip(p.loop_indices, p.vertices):
                    bright = 1 if iswheel else val[vi]
                    t = (np.clip(occ * bright, 0.45, 1.17) - 0.45) / 0.72
                    # Faixa de curvatura nos filetes, sombra nos encaixes.
                    glow = (0.48 if m in (R, G) else 0.84) if beveled else 0
                    dirt = 0.11 if iswheel else dust[vi]
                    if iswheel and m == R and name != "elo":
                        if tank:
                            glow = 0.37 if beveled else 0
                        else:
                            # A cor acompanha a banda em vez de fixar uma sombra no mundo.
                            j = vi % 13
                            raised = (vi // 13) % 5 in (2, 3)
                            if j in (3, 4, 6, 7):
                                glow = 0.54 if raised else -0.03
                                t = 0.82 if raised else 0.23
                                dirt = 0.0
                            elif j in (2, 8):
                                glow = 0.34
                            elif j == 5:
                                t = 0.20
                                dirt = 0.0
                            elif j in (0, 10):
                                t = 0.35
                                dirt = 0
                    if name == "elo":
                        dirt = 0
                        glow = 0.38 if beveled else 0
                    uv[li].uv = ((strips[m] + 5.5 + t * 101) / 1024, (48.5 + 40 * (glow - dirt)) / 1024)
            md = o.modifiers.new("Weighted Normal 40", "WEIGHTED_NORMAL")
            md.keep_sharp = True
            md.weight = 50
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=md.name)
        dest = ROOT / "jogo" / "modelos" / (car + ".glb")
        bpy.ops.export_scene.gltf(
            filepath=str(dest),
            export_format="GLB",
            export_yup=True,
            export_apply=False,
            export_image_format="AUTO",
            export_extras=False,
        )


def coupe():
    node("chassi")
    box(G, (0, -0.06, 0.535), (1.52, 4.51, 0.305), 0.086, 3, taper=(1, 0.94))
    # Uma carroceria extrudada pelos recortes reais das quatro rodas.
    roof = (
        [(-2.32, 0.65), (-2.24, 1.29), (-1.12, 1.39), (0.62, 1.39), (2.17, 1.24), (2.26, 0.68)]
        if sedan
        else [
            (-2.42, 0.55),
            (-2.36, 1.13),
            (-1.35, 1.24),
            (0.36, 1.23),
            (1.55, 1.19),
            (2.29, 1.04),
            (2.4, 0.58),
        ]
    )
    for front in (True, False):
        y, z, _, _, _ = dimensions(front)
        roof.extend([(y + 0.593 * cos(a), z + 0.593 * sin(a)) for a in np.linspace(0.11, pi - 0.11, 13)])
        if front:
            roof.extend([(0.68, 0.46), (-0.60, 0.46)])
    side(P, 0, 2.04 if sedan else 1.94, roof, 0.075 if sedan else 0.07, 3, "body", 0.024)
    for s in S:
        for f in (True, False):
            y, z, _, _, _ = dimensions(f)
            x, w, r = (1.15, 0.52, 0.69) if sedan else ((1.04, 0.48, 0.673) if f else (1.06, 0.60, 0.673))
            arch(
                G if sedan else D, s * x, y, z, r, w, 0.14 if sedan else 0.115, 9, 0.05 if sedan else 0.045
            )
    # Vidros inteiros acompanhando a inclinação da cabine.
    z0, z1, b0, b1, f0, f1, w0, w1 = (
        (1.33, 1.994, -1.61, -1.21, 0.73, 0.14, 0.954, 0.81)
        if sedan
        else (1.16, 1.677, -2.03, -0.92, 0.69, -0.12, 0.84, 0.65)
    )
    side(
        P if sedan else D,
        0,
        w0 * 2,
        [(b0, z0), (f0, z0), (f1, z1), (b1, z1)],
        0.075 if sedan else 0.07,
        3,
        "cab",
        w0 - w1,
    )

    def interp(a, b, t):
        return a + (b - a) * t

    for a, b, s in [(f0, f1, 1), (b0, b1, -1)]:
        skin(
            W,
            [
                [
                    (u * (interp(w0, w1, t) - 0.11), interp(a, b, t) + s * d, interp(z0, z1, t))
                    for u, d in [(-1, -0.046), (1, -0.046), (1, 0.044), (-1, 0.044)]
                ]
                for t in [0.158, 0.86]
            ],
            0.034,
            2,
        )
        if s < 0 or sedan:
            for t in [0.30, 0.51, 0.72]:
                box(
                    G,
                    (0, interp(a, b, t) + s * 0.064, interp(z0, z1, t)),
                    (2 * interp(w0, w1, t) - 0.175, 0.088, 0.065 if sedan else 0.093),
                    0.018,
                    1,
                    (math.atan2(z1 - z0, b - a) - pi / 2, 0, 0),
                )
    for s in S:
        skin(
            W,
            [
                [
                    (s * (interp(w0, w1, t) + d), interp(a, b, t) + u, interp(z0, z1, t))
                    for d, a, b, u in [
                        (-0.04, b0, b1, 0.125),
                        (0.037, b0, b1, 0.125),
                        (0.037, f0, f1, -0.125),
                        (-0.04, f0, f1, -0.125),
                    ]
                ]
                for t in [0.14, 0.84]
            ],
            0.03,
            2,
        )
        for t in [0.265, 0.49, 0.715]:
            a = interp(b0, b1, t)
            b = interp(f0, f1, t)
            box(
                G,
                (s * (interp(w0, w1, t) + 0.046), (a + b) / 2, interp(z0, z1, t)),
                (0.053 if sedan else 0.035, b - a - 0.14, 0.062 if sedan else 0.09),
                0.014,
                1,
            )
    node("detalhes")


def mount(z, y):
    node("torre", (0, y, z))
    cyl(G, (0, 0, 0.012), 0.39, 0.147, "Z", 0.046, 24)
    box(M, (0, -0.05, 0.213), (0.33, 0.36, 0.36), 0.052, 2, taper=(0.78, 0.78))


def fuse(*indices):
    """Solda volumes sobrepostos por união exata; preserva pintura e chanfros por face."""
    parts = nodes[group][2]
    selected = [i % len(parts) for i in indices]
    original = [parts[i] for i in selected]
    objects = []
    for j, (m, v, f, tag, curve, flags) in enumerate(original):
        me = bpy.data.meshes.new("molde")
        me.from_pydata(v, [], f)
        me.update()
        ids = me.attributes.new("origem", "INT", "FACE")
        for i, flag in enumerate(flags):
            ids.data[i].value = 2 * j + int(flag)
        o = bpy.data.objects.new("molde", me)
        bpy.context.collection.objects.link(o)
        objects.append(o)
    base = objects[0]
    bpy.context.view_layer.objects.active = base
    for other in objects[1:]:
        mod = base.modifiers.new("Fusão", "BOOLEAN")
        mod.operation = "UNION"
        mod.object = other
        mod.solver = "EXACT"
        bpy.ops.object.modifier_apply(modifier=mod.name)
    me = base.data
    ids = me.attributes["origem"].data
    split = [[] for _ in original]
    for p in me.polygons:
        key = ids[p.index].value
        split[key // 2].append((list(p.vertices), bool(key % 2)))
    for i, fs in enumerate(split):
        if not fs:
            raise RuntimeError("Volume perdido na união em " + group)
        m, _, _, tag, _, _ = original[i]
        remap = dict.fromkeys(k for face, _ in fs for k in face)
        v = [me.vertices[k].co.copy() for k in remap]
        remap = {k: j for j, k in enumerate(remap)}
        parts[selected[i]] = (
            m,
            v,
            [[remap[k] for k in face] for face, _ in fs],
            tag,
            [0] * len(v),
            [flag for _, flag in fs],
        )
    for o in objects:
        me = o.data
        bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.meshes.remove(me)


def recent(count):
    fuse(*range(-count, 0))
