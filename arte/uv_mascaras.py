"""Rasteriza as ilhas de UV de cada malha do carro.glb em mascaras 2048x2048 (para recolorir a textura por peca).
Uso: python -P arte/uv_mascaras.py jogo/modelos/carro.glb <pasta_saida>"""
import json, struct, sys, numpy as np
from PIL import Image, ImageDraw
def ler(glb):
    d = open(glb, 'rb').read()
    n = struct.unpack('<I', d[12:16])[0]
    j = json.loads(d[20:20 + n])
    off = 20 + n + 8
    bin_ = d[off:]
    return j, bin_
def acc(j, b, i):
    a = j['accessors'][i]; bv = j['bufferViews'][a['bufferView']]
    comp = {5126: 'f4', 5123: 'u2', 5125: 'u4'}[a['componentType']]
    nc = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
    o = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    st = bv.get('byteStride')
    dt = np.dtype(comp)
    if st and st != dt.itemsize * nc:
        arr = np.frombuffer(b, dtype='u1', count=a['count'] * st, offset=o).reshape(a['count'], st)[:, :dt.itemsize * nc].copy().view(dt)
    else:
        arr = np.frombuffer(b, dtype=dt, count=a['count'] * nc, offset=o)
    return arr.reshape(a['count'], nc) if nc > 1 else arr
def mascaras(glb, tam=2048):
    j, b = ler(glb)
    out = {}
    for m in j['meshes']:
        img = Image.new('L', (tam, tam), 0); dr = ImageDraw.Draw(img)
        for p in m['primitives']:
            uv = acc(j, b, p['attributes']['TEXCOORD_0']); idx = acc(j, b, p['indices']).astype(int)
            for t in range(0, len(idx), 3):
                pts = [(float(uv[k][0]) * tam, float(uv[k][1]) * tam) for k in idx[t:t + 3]]
                dr.polygon(pts, fill=255)
        out[m.get('name')] = img
    return out
if __name__ == '__main__':
    import os
    os.makedirs(sys.argv[2], exist_ok=True)
    for n, im in mascaras(sys.argv[1]).items():
        im.save(os.path.join(sys.argv[2], 'mask_%s.png' % n))
        print(n, int((np.array(im) > 0).mean() * 1000) / 10, '%')
