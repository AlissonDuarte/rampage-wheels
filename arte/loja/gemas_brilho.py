"""Acabamento da arte dos pacotes: apaga a sombra na beirada, poe halo azul e estrelinhas de brilho e grava em jogo/menu/loja.
Uso: python arte/loja/gemas_brilho.py   (depois de gemas.py)"""
import glob
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, maximum_filter

AQUI = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(AQUI, "..", "..", "jogo", "menu", "loja")
ESTRELAS = {"gemas_1": 2, "gemas_2": 3, "gemas_3": 4, "gemas_4": 5, "gemas_5": 5, "gemas_6": 7, "gemas_oferta": 8}

for arq in sorted(glob.glob(os.path.join(AQUI, "bruto", "gemas_*.png"))):
    nome = os.path.basename(arq)[:-4]
    im = np.asarray(Image.open(arq).convert("RGBA")).astype(float) / 255
    c, a = im[..., :3].copy(), im[..., 3].copy()
    cinza = c.mean(-1, keepdims=True) # mais cor e contraste
    c = np.clip(cinza + (c - cinza) * 1.28, 0, 1)
    c = c * 0.75 + c * c * (3 - 2 * c) * 0.25
    h, l = a.shape
    y, x = np.mgrid[0:h, 0:l]
    sombra = np.clip(1 - c.max(-1) * 12, 0, 1) * (a < 0.98) # so o chao, nao o objeto
    ys, xs = np.where(a * (1 - sombra) > 0.5) # corte sem a margem vazia; sombra e halo somem antes dele
    x0, y0, x1, y1 = max(xs.min() - 26, 0), max(ys.min() - 26, 0), min(xs.max() + 27, l), min(ys.max() + 27, h)
    borda = np.clip(np.minimum(np.minimum(x - x0, x1 - 1 - x), np.minimum(y - y0, y1 - 1 - y)) / 26.0, 0, 1)
    borda = borda * borda * (3 - 2 * borda)
    a *= 1 - sombra * (1 - borda * 0.9)
    solido = a * (1 - sombra)
    # halo azul por tras
    gema = solido * np.clip((c[..., 2] - c[..., 0]) * 2.0, 0, 1)
    halo = np.clip(gaussian_filter(gema, 16) * 0.75, 0, 0.55) * borda
    luz = np.array([0.22, 0.66, 1.0])
    af = a + halo * (1 - a)
    cf = (c * a[..., None] + luz * (halo * (1 - a))[..., None]) / np.maximum(af, 1e-4)[..., None]
    # estrelas nos pontos mais claros, bem separadas
    v = gaussian_filter(c.min(-1) * gema, 3)
    pico = np.argwhere((v == maximum_filter(v, 31)) & (v > 0.12))
    pico = sorted(pico.tolist(), key=lambda p: -v[p[0], p[1]])
    postas = []
    brilho = np.zeros((h, l))
    for p in pico:
        if len(postas) >= ESTRELAS[nome]:
            break
        if min(p[0], h - p[0], p[1], l - p[1]) < 30 or any(np.hypot(p[0] - q[0], p[1] - q[1]) < 75 for q in postas):
            continue
        r = [34, 22, 27, 18][len(postas) % 4]
        dx, dy = np.abs(x - p[1]) / r, np.abs(y - p[0]) / r
        raio = np.clip(1 - np.sqrt(dx) - np.sqrt(dy), 0, 1) * 3.2 + np.exp(-(dx ** 2 + dy ** 2) * 14) * 0.7
        brilho = np.maximum(brilho, np.clip(raio, 0, 1))
        postas.append(p)
    cf = cf + (1 - cf) * brilho[..., None]
    af = np.maximum(af, brilho)
    o = Image.fromarray((np.clip(np.dstack([cf, af]), 0, 1) * 255 + 0.5).astype("uint8"))
    o = o.crop((x0, y0, x1, y1))
    o.save(os.path.join(SAIDA, nome + ".png"), optimize=True)
    print(nome, o.size, len(postas))
