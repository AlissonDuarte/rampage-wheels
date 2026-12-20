"""Recodifica as imagens JPEG de um .glb com o Pillow (o JPEG do Blender nao abre no Godot). uso: python -P fixjpg.py entrada.glb saida.glb"""
import json, struct, io, sys
from PIL import Image
Image.MAX_IMAGE_PIXELS=None
d=open(sys.argv[1],'rb').read(); n=struct.unpack('<I',d[12:16])[0]; j=json.loads(d[20:20+n])
off=20+n; bl=struct.unpack('<I',d[off:off+4])[0]; bin0=off+8; binc=d[bin0:bin0+bl]
imgs={im['bufferView'] for im in j['images']}
novo=bytearray(); 
for k,bv in enumerate(j['bufferViews']):
    b=binc[bv.get('byteOffset',0):bv.get('byteOffset',0)+bv['byteLength']]
    if k in imgs:
        o=io.BytesIO(); Image.open(io.BytesIO(b)).convert('RGB').save(o,'JPEG',quality=86,optimize=False,progressive=False); b=o.getvalue()
    while len(novo)%4: novo.append(0)
    bv['byteOffset']=len(novo); bv['byteLength']=len(b); novo+=b
while len(novo)%4: novo.append(0)
j['buffers'][0]['byteLength']=len(novo)
js=json.dumps(j,separators=(',',':')).encode()
while len(js)%4: js+=b' '
out=struct.pack('<4sII',b'glTF',2,12+8+len(js)+8+len(novo))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(novo),b'BIN\0')+bytes(novo)
open(sys.argv[2],'wb').write(out); print('ok',len(out)/1e6,'MB')
