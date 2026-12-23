"""python -P preparar.py <original.glb> <pasta de trabalho>
Extrai malha/UV e as texturas originais (sem repintar) e cria a mascara emissiva dos farois."""
import io, json, struct, sys
from pathlib import Path
import numpy as np
from PIL import Image
Image.MAX_IMAGE_PIXELS = None
src, out = Path(sys.argv[1]), Path(sys.argv[2])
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
# fonte v2 vem so com a cor: metal/rugosidade uniforme (lataria fosca)
mr = img(m['metallicRoughnessTexture']) if 'metallicRoughnessTexture' in m else Image.new('RGB', (1024, 1024), (255, 170, 60))
print('texturas', cor.size, mr.size)
cor.save(out / 'cor4096.jpg', quality=90)
mr.resize((1024, 1024), Image.LANCZOS).save(out / 'orm.jpg', quality=92)
print('faces', len(F), 'verts', len(V))
# emissivo: so os farois (amarelo claro na frente)
import cv2
A = np.array(cor.resize((2048, 2048), Image.LANCZOS))
Hh, S, B = [c.astype(float) for c in cv2.split(cv2.cvtColor(A, cv2.COLOR_RGB2HSV))]
Hh *= 2
S /= 255
B /= 255
rampa = lambda x, a, b: np.clip((x - a) / (b - a), 0, 1)
T = V[F].mean(axis=1)
x, y, z = T.T
M = np.zeros((2048, 2048), np.uint8)
for t in np.rint(UV[F[(z > .25) & (y > -.22) & (y < -.04)]] * 2047).astype(np.int32):
    cv2.fillConvexPoly(M, t, 1)
peso = M.astype(bool) * ((Hh > 25) & (Hh < 70)) * rampa(S, .25, .45) * rampa(B, .72, .9)
E = np.uint8(A * peso[:, :, None])
Image.fromarray(E).resize((1024, 1024), Image.LANCZOS).save(out / 'neon.jpg', quality=92)
print('emissivo %.3f%%' % (100 * (peso > .3).mean()))
