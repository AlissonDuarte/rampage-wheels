"""python -P preparar.py <night|police> <original.glb> <pasta de trabalho>
Extrai malha/UV e as texturas originais (sem repintar) e cria a mascara emissiva a partir do albedo."""
import io, json, struct, sys
from pathlib import Path
import cv2
import numpy as np
from PIL import Image
Image.MAX_IMAGE_PIXELS = None
nome, src, out = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
out.mkdir(parents=True, exist_ok=True)
s = src.read_bytes()
n = struct.unpack_from('<I', s, 12)[0]
j = json.loads(s[20:20 + n])
ini = 28 + n

def vista(i):
    v = j['bufferViews'][i]
    a = ini + v.get('byteOffset', 0)
    return s[a:a + v['byteLength']]

def ler(i, tipo, k):
    a = j['accessors'][i]
    v = j['bufferViews'][a['bufferView']]
    return np.frombuffer(s, tipo, k * a['count'], ini + v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, k)

p = j['meshes'][0]['primitives'][0]
V = ler(p['attributes']['POSITION'], '<f4', 3)
UV = ler(p['attributes']['TEXCOORD_0'], '<f4', 2)
F = ler(p['indices'], {5125: '<u4', 5123: '<u2'}[j['accessors'][p['indices']]['componentType']], 1).reshape(-1, 3).astype(np.int32)
np.savez(out / 'malha.npz', V=V, UV=UV, F=F)
m = j['materials'][0]['pbrMetallicRoughness']
img = lambda t: Image.open(io.BytesIO(vista(j['images'][j['textures'][t['index']]['source']]['bufferView']))).convert('RGB')
cor = img(m['baseColorTexture'])
mr = img(m['metallicRoughnessTexture'])
cor.resize((2048, 2048), Image.LANCZOS).save(out / 'cor2048.jpg', quality=92)
cor.save(out / 'cor4096.jpg', quality=90)
mr.resize((1024, 1024), Image.LANCZOS).save(out / 'orm.jpg', quality=92)
# emissivo: so o que ja e luz na textura original
A = np.array(cor.resize((2048, 2048), Image.LANCZOS))
H, S, B = [c.astype(float) for c in cv2.split(cv2.cvtColor(A, cv2.COLOR_RGB2HSV))]
H *= 2
S /= 255
B /= 255
rampa = lambda x, a, b: np.clip((x - a) / (b - a), 0, 1)
if nome == 'night':
    # violeta/roxo saturado e claro
    peso = ((H > 245) & (H < 325)) * rampa(S, .38, .55) * rampa(B, .28, .50)
else:
    T = V[F].mean(axis=1)
    x, y, z = T.T

    def regiao(sel):
        M = np.zeros((2048, 2048), np.uint8)
        for t in np.rint(UV[F[sel]] * 2047).astype(np.int32):
            cv2.fillConvexPoly(M, t, 1)
        return M.astype(bool)

    barra = regiao((y > .31) & (y < .362) & (abs(x) < .24) & (z > .045) & (z < .185))
    grade = regiao((z > .72) & (abs(x) < .15) & (y > .03) & (y < .11))
    farol = regiao((z > .70) & (abs(x) > .2) & (abs(x) < .34) & (y > -.01) & (y < .10))
    lanterna = regiao((z < -.66) & (abs(x) > .2) & (y > -.02) & (y < .09))
    azul = ((H > 195) & (H < 260)) * rampa(S, .45, .65) * rampa(B, .25, .45)
    vermelho = ((H < 22) | (H > 340)) * rampa(S, .5, .7) * rampa(B, .25, .45)
    ambar = ((H >= 15) & (H < 55)) * rampa(S, .5, .7) * rampa(B, .45, .65)
    branco = (S < .25) * rampa(B, .62, .8)
    peso = np.maximum.reduce([barra * np.maximum.reduce([azul, vermelho, ambar * .7]), grade * azul,
                              farol * np.maximum(ambar, branco), lanterna * vermelho])
E = np.uint8(A * peso[:, :, None])
Image.fromarray(E).resize((1024, 1024), Image.LANCZOS).save(out / 'neon.jpg', quality=92)
print('faces', len(F), 'verts', len(V), 'emissivo %.2f%%' % (100 * (peso > .3).mean()))
