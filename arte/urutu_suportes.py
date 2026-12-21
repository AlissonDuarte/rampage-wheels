"""Liga os dois pods laterais da torre do URUTU-X (flanges, bracos com pivo, escora, mangueiras, cabo e parafusos).
Anexa a geometria nova direto no primitivo da malha 'torre' do GLB (mesmo material e atlas; nada mais e reexportado).
Uso: blender -b --factory-startup -P arte/urutu_suportes.py -- entrada.glb saida.glb
"""
import bpy, bmesh, sys, json, struct, math
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

src, dst = sys.argv[sys.argv.index('--') + 1:][:2]
raw = open(src, 'rb').read()
jlen = struct.unpack_from('<I', raw, 12)[0]
G = json.loads(raw[20:20 + jlen]); BIN = raw[28 + jlen:]
node = next(n for n in G['nodes'] if n.get('name') == 'torre')
assert not node.get('extras', {}).get('suportes_pods'), 'este GLB ja tem os suportes'
assert 'rotation' not in node and 'scale' not in node and 'matrix' not in node
assert len(G['meshes'][node['mesh']]['primitives']) == 1

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
torre = bpy.data.objects['torre']
bm = bmesh.new(); bm.from_mesh(torre.data); bm.transform(torre.matrix_world)
uvl = bm.loops.layers.uv.active
bm.faces.ensure_lookup_table()

# ---------- amostragem do atlas: acha triangulos existentes de cor uniforme (navy, aco, borracha)
mat = torre.data.materials[0]
def imagem(socket):
    pilha = [l.from_node for l in socket.links]
    while pilha:
        n = pilha.pop()
        if n.type == 'TEX_IMAGE': return n.image
        for i in n.inputs: pilha += [l.from_node for l in i.links]
    return None
bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
def pixels(img):
    if img is None: return None
    w, h = img.size; a = np.empty(w * h * 4, np.float32); img.pixels.foreach_get(a)
    return a.reshape(h, w, 4)[..., :3]
cor = pixels(imagem(bsdf.inputs['Base Color'])); nor = pixels(imagem(bsdf.inputs['Normal']))
met = pixels(imagem(bsdf.inputs['Metallic']))
def amostra(a, uvs):
    h, w = a.shape[:2]
    return a[(np.clip(uvs[:, 1] % 1, 0, .999) * h).astype(int), (np.clip(uvs[:, 0] % 1, 0, .999) * w).astype(int)]
rng = np.random.default_rng(3)
bary = rng.dirichlet((1, 1, 1), 60)
info = []
for f in bm.faces:
    if len(f.loops) != 3: continue
    t = np.array([l[uvl].uv[:] for l in f.loops])
    a, b, c = (np.linalg.norm(t[1] - t[2]), np.linalg.norm(t[0] - t[2]), np.linalg.norm(t[0] - t[1]))
    area = abs((t[1] - t[0])[0] * (t[2] - t[0])[1] - (t[1] - t[0])[1] * (t[2] - t[0])[0]) / 2
    if a + b + c == 0: continue
    r = 2 * area / (a + b + c)                      # raio do circulo inscrito no atlas
    if r < 0.0022: continue
    centro = (a * t[0] + b * t[1] + c * t[2]) / (a + b + c)
    u = bary @ (t * 0.8 + centro * 0.2)
    s = amostra(cor, u)
    var = s.std(0).mean() + (amostra(nor, u).std(0).mean() if nor is not None else 0)
    info.append((s.mean(0), var, r, centro))
def doadores(alvo, n=5):
    alvo = np.array(alvo) / 255
    nota = [np.linalg.norm(m - alvo) + v * 1.5 - min(r, .01) * 2 for m, v, r, c in info]
    esc = [info[i] for i in np.argsort(nota)[:n]]
    print('doadores', (alvo * 255).astype(int), '->', [(m * 255).astype(int).tolist() for m, *_ in esc])
    return [(c, r) for m, v, r, c in esc]
TINTAS = {'navy': doadores((36, 42, 66)), 'claro': doadores((58, 66, 92)), 'aco': doadores((88, 90, 100)), 'borracha': doadores((20, 21, 27))}

# ---------- superficies de apoio: corpo da torre e os dois pods (componentes separados)
w = bm.copy(); bmesh.ops.remove_doubles(w, verts=w.verts, dist=0.002); w.faces.ensure_lookup_table()
vistos = set(); comps = []
for f in w.faces:
    if f in vistos: continue
    st = [f]; vistos.add(f); c = []
    while st:
        x = st.pop(); c.append(x)
        for e in x.edges:
            for y in e.link_faces:
                if y not in vistos: vistos.add(y); st.append(y)
    comps.append(c)
def arvore(fs):
    vs, ps = [], []
    for f in fs:
        n = len(vs); vs += [v.co.copy() for v in f.verts]; ps.append(list(range(n, len(vs))))
    return BVHTree.FromPolygons(vs, ps)
def cx(c): return sum(f.calc_center_median().x for f in c) / len(c)
pods = {}
for c in sorted(comps, key=len, reverse=True):
    if abs(cx(c)) > 1.15 and len(c) > 100:
        pods.setdefault(1 if cx(c) > 0 else -1, c)
assert len(pods) == 2
corpo = arvore([f for c in comps if c not in pods.values() for f in c])

# ---------- primitivas
novas = []  # (verts, faces, tinta, suave)
def peca(b, tinta, suave=False):
    bmesh.ops.recalc_face_normals(b, faces=b.faces)
    b.verts.index_update()
    novas.append(([v.co.copy() for v in b.verts], [[v.index for v in f.verts] for f in b.faces], tinta, suave))
    b.free()
def caixa(centro, eixos, meias, chanfro, tinta):
    b = bmesh.new()
    bmesh.ops.create_cube(b, size=2)
    bmesh.ops.scale(b, verts=b.verts, vec=meias)
    bmesh.ops.bevel(b, geom=b.edges[:], offset=chanfro, segments=1, affect='EDGES', profile=0.5)
    m = Matrix((eixos[0], eixos[1], eixos[2])).transposed()
    for v in b.verts: v.co = m @ v.co + centro
    peca(b, tinta)
def cilindro(a, c, raio, lados, tinta, r2=None, fundo=True):
    b = bmesh.new()
    d = c - a
    bmesh.ops.create_cone(b, cap_ends=True, segments=lados, radius1=raio, radius2=raio if r2 is None else r2, depth=d.length)
    m = d.to_track_quat('Z', 'Y').to_matrix()
    for v in b.verts: v.co = m @ v.co + (a + c) / 2
    if not fundo:   # tampa encostada na superficie nunca aparece
        b.normal_update()
        bmesh.ops.delete(b, geom=[f for f in b.faces if len(f.verts) == lados and f.calc_center_median().dot(d) < (a + c).dot(d) / 2], context='FACES_ONLY')
    peca(b, tinta)
def parafuso(p, n, raio=0.022):
    cilindro(p - n * 0.008, p + n * 0.022, raio, 5, 'aco', raio * 0.75, fundo=False)
def bezier(p, t):
    u = 1 - t
    return p[0] * u**3 + p[1] * 3 * u * u * t + p[2] * 3 * u * t * t + p[3] * t**3
def mangueira(ctrl, raio, lados, seg, tinta, bracadeiras=(), niples=True):
    b = bmesh.new(); aneis = []; ref = None
    for i in range(seg + 1):
        t = i / seg
        tg = (bezier(ctrl, min(t + .01, 1)) - bezier(ctrl, max(t - .01, 0))).normalized()
        ref = tg.orthogonal().normalized() if ref is None else (ref - tg * ref.dot(tg)).normalized()
        bi = tg.cross(ref)
        aneis.append([b.verts.new(bezier(ctrl, t) + (ref * math.cos(k * math.tau / lados) + bi * math.sin(k * math.tau / lados)) * raio) for k in range(lados)])
    for i in range(seg):
        for k in range(lados):
            b.faces.new((aneis[i][k], aneis[i][(k + 1) % lados], aneis[i + 1][(k + 1) % lados], aneis[i + 1][k]))
    peca(b, tinta, True)
    for t in bracadeiras:
        p = bezier(ctrl, t); tg = (bezier(ctrl, t + .01) - bezier(ctrl, t - .01)).normalized()
        cilindro(p - tg * 0.022, p + tg * 0.022, raio * 1.45, lados, 'aco')
    for t, sinal in ((0.0, 1), (1.0, -1)) if niples else ():   # niple de encaixe nas pontas
        p = bezier(ctrl, t); tg = (bezier(ctrl, min(t + .01, 1)) - bezier(ctrl, max(t - .01, 0))).normalized() * sinal
        cilindro(p - tg * 0.015, p + tg * 0.045, raio * 1.55, 5, 'aco', fundo=False)

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
for s, comp in pods.items():
    pod = arvore(comp)
    def torre_em(y, z):
        h = corpo.ray_cast(Vector((s * 2.6, y, z)), Vector((-s, 0, 0)))
        assert h[0] is not None, ('torre', s, y, z)
        n = h[1] if h[1].x * s > 0 else -h[1]
        return h[0], n
    def pod_em(y, z):
        for dz in (0, -.05, .05, -.1, .1, -.15, -.2):
            h = pod.ray_cast(Vector((s * 0.5, y, z + dz)), Vector((s, 0, 0)))
            if h[0] is not None: return Vector((h[0].x, y, z))
        raise AssertionError(('pod', s, y, z))
    Z0 = 2.79; YA, YB = -0.43, -0.03
    # flange na lateral inclinada da torre + 4 parafusos
    pc, n = torre_em((YA + YB) / 2, Z0)
    up = (Z - n * n.z).normalized(); lado = up.cross(n).normalized()
    caixa(pc + n * 0.012, (n, lado, up), (0.032, 0.29, 0.155), 0.016, 'claro')
    for a in (-0.25, 0.25):
        for h in (-0.115, 0.115):
            parafuso(pc + lado * a + up * h + n * 0.044, n)
    # chapa no pod
    xp = [pod_em(y, z).x * s for y in (YA, (YA + YB) / 2, YB) for z in (Z0 - .1, Z0 + .1)]
    xface = float(np.median(xp))
    caixa(Vector((s * (xface - 0.008), (YA + YB) / 2, Z0)), (X, Y, Z), (0.03, 0.27, 0.135), 0.014, 'claro')
    # dois bracos chanfrados com pivo no meio
    for y in (YA, YB):
        a = torre_em(y, Z0)[0]; b = pod_em(y, Z0)
        a = a - X * s * 0.03; b = b + X * s * 0.035
        d = b - a; ex = d.normalized(); ey = Z.cross(ex).normalized(); ez = ex.cross(ey)
        caixa((a + b) / 2, (ex, ey, ez), (d.length / 2, 0.062, 0.07), 0.022, 'navy')
        m = (a + b) / 2
        cilindro(m - Y * 0.095, m + Y * 0.095, 0.062, 8, 'aco')
        for k in (-1, 1): parafuso(m + Y * k * 0.095, Y * k, 0.03)
    # travessa (eixo) unindo os pivos
    ym = [((torre_em(y, Z0)[0] + pod_em(y, Z0)) / 2) for y in (YA, YB)]
    cilindro(ym[0], ym[1], 0.03, 6, 'aco')
    # escora diagonal (camisa + haste) por baixo
    a = torre_em(-0.22, 2.47)[0] - X * s * 0.02
    b = Vector((s * (xface + 0.05), -0.22, 2.66))
    m = a.lerp(b, 0.55)
    cilindro(a, m, 0.05, 8, 'navy'); cilindro(m, b, 0.03, 6, 'aco')
    cilindro(m - (b - a).normalized() * 0.03, m + (b - a).normalized() * 0.02, 0.062, 8, 'borracha')
    # duas mangueiras: saem da torre atras dos bracos e entram na face traseira do pod
    for i, (zt, zp, dx, raio, recuo) in enumerate(((2.90, 2.93, 1.27, 0.040, 0.20), (2.56, 2.70, 1.30, 0.048, 0.24))):
        a, n = torre_em(-0.60, zt)
        h = pod.ray_cast(Vector((s * dx, -3.0, zp)), Y)
        assert h[0] is not None, ('traseira do pod', s, dx, zp)
        b = h[0]
        ctrl = [a - n * 0.01, a + n * 0.10 - Y * recuo, b - Y * recuo - Z * 0.05 * i, b + Y * 0.01]
        mangueira(ctrl, raio, 5, 7, 'borracha', (0.5,))
    # cabo fino por cima
    a, n = torre_em(0.10, 2.95)
    b = pod_em(0.10, 3.0)
    mangueira([a - n * 0.01, a + n * 0.07 + Z * 0.14, b - X * s * 0.07 + Z * 0.14, b + X * s * 0.02], 0.019, 4, 6, 'borracha', niples=False)

# ---------- triangula, calcula normais e UVs dentro dos doadores
P, N, U, T, I = [], [], [], [], []
k = 0
for verts, faces, tinta, suave in novas:
    vn = [Vector() for _ in verts]; fn = []
    for f in faces:
        n = Vector()
        for i in range(len(f)):
            a, b = verts[f[i]], verts[f[(i + 1) % len(f)]]
            n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
        fn.append(n.normalized())
        for i in f: vn[i] += n
    for f, n in zip(faces, fn):
        c, r = TINTAS[tinta][k % len(TINTAS[tinta])]; k += 1
        centro = sum((verts[i] for i in f), Vector()) / len(f)
        e1 = (verts[f[0]] - centro).normalized(); e2 = n.cross(e1)
        ext = max((verts[i] - centro).length for i in f)
        uvs = [c + np.array(((verts[i] - centro).dot(e1), (verts[i] - centro).dot(e2))) / ext * r * 0.8 for i in f]
        base = len(P)
        for i, uv in zip(f, uvs):
            no = vn[i].normalized() if suave else n
            P.append(verts[i]); N.append(no)
            U.append((uv[0], 1 - uv[1]))           # glTF: v de cima para baixo
            tg = (e1 - no * e1.dot(no)).normalized()
            T.append((tg, 1.0))
        for j in range(1, len(f) - 1):
            I.append((base, base + j, base + j + 1))
tris_novos = len(I)
print('TRIS novos', tris_novos, 'verts', len(P))
assert tris_novos <= 1500

# ---------- colisao: gira os suportes 360 graus e testa contra o casco
chassi = bpy.data.objects['chassi']; cm = chassi.data; cm.calc_loop_triangles()
casco = BVHTree.FromPolygons([chassi.matrix_world @ v.co for v in cm.vertices], [list(t.vertices) for t in cm.loop_triangles])
piv = torre.matrix_world.translation.copy()
ruins = []
for g in range(0, 360, 3):
    R = Matrix.Rotation(math.radians(g), 3, 'Z')
    t = BVHTree.FromPolygons([R @ (p - piv) + piv for p in P], [list(x) for x in I])
    q = len(t.overlap(casco))
    if q: ruins.append((g, q))
print('COLISAO suportes x casco (graus, pares):', ruins or 'nenhuma em 120 angulos')

# ---------- anexa no GLB
TIPOS = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}
def ler(i):
    a = G['accessors'][i]; v = G['bufferViews'][a['bufferView']]
    n = NC[a['type']]; dt = TIPOS[a['componentType']]
    o = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    passo = v.get('byteStride', n * dt().itemsize)
    assert passo == n * dt().itemsize
    return np.frombuffer(BIN, dt, a['count'] * n, o).reshape(a['count'], n)
def yup(v): return (v[0], v[2], -v[1])
off = np.array(node.get('translation', (0, 0, 0)), np.float32)
prim = G['meshes'][node['mesh']]['primitives'][0]
novo = {'POSITION': np.array([yup(p) for p in P], np.float32) - off,
        'NORMAL': np.array([yup(p) for p in N], np.float32),
        'TEXCOORD_0': np.array(U, np.float32),
        'TANGENT': np.array([(*yup(t), w_) for t, w_ in T], np.float32)}
base = G['accessors'][prim['attributes']['POSITION']]['count']
trocas = {}
for nome, ac in prim['attributes'].items():
    assert nome in novo, ('atributo nao tratado', nome)
    assert G['accessors'][ac]['componentType'] == 5126
    trocas[ac] = np.concatenate([ler(ac), novo[nome]]).astype(np.float32)
idx = np.concatenate([ler(prim['indices'])[:, 0].astype(np.uint32), np.array(I, np.uint32).ravel() + base])
if idx.max() < 65535: idx = idx.astype(np.uint16); G['accessors'][prim['indices']]['componentType'] = 5123
else: G['accessors'][prim['indices']]['componentType'] = 5125
trocas[prim['indices']] = idx.reshape(-1, 1)
dados_vista = {}
for ac, arr in trocas.items():
    a = G['accessors'][ac]; v = a['bufferView']
    assert sum(1 for x in G['accessors'] if x.get('bufferView') == v) == 1
    dados_vista[v] = arr.tobytes(); a['count'] = len(arr); a.pop('byteOffset', None)
    if 'min' in a: a['min'] = arr.min(0).tolist(); a['max'] = arr.max(0).tolist()
out = bytearray()
for i, v in enumerate(G['bufferViews']):
    d = dados_vista.get(i) or BIN[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]
    while len(out) % 4: out.append(0)
    v['byteOffset'] = len(out); v['byteLength'] = len(d); out += d
while len(out) % 4: out.append(0)
G['buffers'][0]['byteLength'] = len(out)
node.setdefault('extras', {})['suportes_pods'] = True
j = json.dumps(G, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
with open(dst, 'wb') as fh:
    fh.write(struct.pack('<III', 0x46546C67, 2, 28 + len(j) + len(out)))
    fh.write(struct.pack('<II', len(j), 0x4E4F534A) + j)
    fh.write(struct.pack('<II', len(out), 0x004E4942) + bytes(out))
print('OK', dst)
