"""Logo da tela inicial: recorta a folga transparente da arte do dono (logo_original.png) e reduz para 2x do tamanho na tela.
A arte nao muda. python arte/tela_inicial/logo_reduzir.py -> jogo/menu/logo_inicio.png"""
import os
import numpy as np
from PIL import Image
AQUI = os.path.dirname(os.path.abspath(__file__))
im = Image.open(os.path.join(AQUI, "logo_original.png")).convert("RGBA")
x0, y0, x1, y1 = im.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
f = 6 # folga: brilho das chamas
im = im.crop((max(x0 - f, 0), max(y0 - f, 0), min(x1 + f, im.width), min(y1 + f, im.height)))
tam = (820, round(820 * im.height / im.width))
im = im.convert("RGBa").resize(tam, Image.LANCZOS).convert("RGBA") # alfa pre-multiplicado: borda sem halo
a = np.asarray(im)[..., 3]
print(tam, "alfa maximo na beira:", max(a[0].max(), a[-1].max(), a[:, 0].max(), a[:, -1].max()))
im.save(os.path.join(AQUI, "..", "..", "jogo", "menu", "logo_inicio.png"), optimize=True)
