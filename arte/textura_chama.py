"""Ruido de labareda que se repete nos dois sentidos -> jogo/texturas/chama_ruido.png (R = linguas, G = rasgos finos). Uso: python arte/textura_chama.py"""
import os
import numpy as np
from PIL import Image
N = 256
rng = np.random.default_rng(5)

def ruido(cel):
    g = rng.random((cel, cel))
    e = np.arange(N) / N * cel
    i = e.astype(int); f = e - i; f = f * f * (3 - 2 * f)
    a, b = g[np.ix_(i, i)], g[np.ix_(i, (i + 1) % cel)]
    c, d = g[np.ix_((i + 1) % cel, i)], g[np.ix_((i + 1) % cel, (i + 1) % cel)]
    fy = f[:, None]
    return (a * (1 - f) + b * f) * (1 - fy) + (c * (1 - f) + d * f) * fy

def crespo(bases):  # cristas: 1 - |2n - 1|, parecem linguas de fogo
    s = sum((1 - np.abs(2 * ruido(b) - 1)) * 0.5 ** k for k, b in enumerate(bases))
    return s

def nivel(x):  # histograma uniforme: o limiar do shader vira porcentagem de area
    r = x.ravel().argsort().argsort().reshape(x.shape)
    return (r / (x.size - 1) * 255).astype(np.uint8)

im = np.zeros((N, N, 3), np.uint8)
im[..., 0] = nivel(crespo((4, 8, 16, 32)))
im[..., 1] = nivel(crespo((8, 16, 32, 64)))
Image.fromarray(im).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "jogo", "texturas", "chama_ruido.png"))
