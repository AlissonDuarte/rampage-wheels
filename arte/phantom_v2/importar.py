"""python -P importar.py  (na raiz do repo, depois do primeiro --import): textura em VRAM com mipmaps; relevo como normal map."""
import glob
for p in glob.glob('jogo/modelos/phantom_*.import'):
    if p.endswith('.glb.import'):
        continue
    s = open(p, encoding='utf-8').read()
    s = s.replace('compress/mode=0', 'compress/mode=2').replace('mipmaps/generate=false', 'mipmaps/generate=true')
    s = s.replace('detect_3d/compress_to=1', 'detect_3d/compress_to=0')
    if 'relevo' in p:
        s = s.replace('compress/normal_map=0', 'compress/normal_map=1')
    open(p, 'w', encoding='utf-8', newline='\n').write(s)
