"""python -P importar.py  (na raiz do repo, depois do primeiro --import): textura em VRAM com mipmaps."""
import glob
for p in glob.glob('jogo/modelos/phantom_*.import'):
    if p.endswith('.glb.import'):
        continue
    s = open(p, encoding='utf-8').read()
    s = s.replace('compress/mode=0', 'compress/mode=2').replace('mipmaps/generate=false', 'mipmaps/generate=true')
    s = s.replace('detect_3d/compress_to=1', 'detect_3d/compress_to=0')
    open(p, 'w', encoding='utf-8', newline='\n').write(s)
