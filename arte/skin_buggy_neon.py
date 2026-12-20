"""Gera a skin "Neon Roxo" do Buggy: recolore a textura carro_buggy_cor.png (azul/laranja) para roxo escuro com
detalhes em ciano, mantendo o laranja dos bicos dos foguetes. Usa as mascaras de UV por peca (uv_mascaras.py).
Uso: python -P arte/skin_buggy_neon.py   (na raiz do repositorio)"""
import colorsys, numpy as np
from PIL import Image
from uv_mascaras import mascaras

def hsv(rgb):
    return np.array([colorsys.rgb_to_hsv(*p) for p in rgb.reshape(-1, 3) / 255.0]).reshape(rgb.shape)

def para_rgb(h):
    h = h.reshape(-1, 3)
    return (np.array([colorsys.hsv_to_rgb(*p) for p in h]) * 255.0).reshape(-1, 3)

def recolorir(img, masks):
    a = np.array(img.convert('RGB')).astype(np.float32)
    h, w, _ = a.shape
    # RGB -> HSV vetorizado
    r, g, b = a[..., 0] / 255, a[..., 1] / 255, a[..., 2] / 255
    mx = np.max(a / 255, axis=2); mn = np.min(a / 255, axis=2); d = mx - mn
    s = np.where(mx > 0, d / np.maximum(mx, 1e-6), 0)
    hh = np.zeros_like(mx)
    m = d > 1e-6
    rc = (mx == r) & m; gc = (mx == g) & m & ~rc; bc = m & ~rc & ~gc
    hh[rc] = ((g - b)[rc] / d[rc]) % 6
    hh[gc] = ((b - r)[gc] / d[gc]) + 2
    hh[bc] = ((r - g)[bc] / d[bc]) + 4
    hh = (hh / 6.0) % 1.0
    v = mx
    H = hh.copy(); S = s.copy(); V = v.copy()
    azul = (hh > 0.55) & (hh < 0.72) & (s > 0.30)
    laranja = ((hh < 0.12) | (hh > 0.96)) & (s > 0.45) & (v > 0.35)
    ciano = (hh > 0.45) & (hh <= 0.55) & (s > 0.30)
    cinza = (s < 0.28) & (v > 0.38)
    bico = np.zeros(hh.shape, bool)
    for n in ('arma_d', 'arma_e'):
        bico |= np.array(masks[n]) > 0
    roda = np.zeros(hh.shape, bool)
    for n in ('roda_fd', 'roda_fe', 'roda_td', 'roda_te'):
        roda |= np.array(masks[n]) > 0
    # azul -> roxo escuro
    H[azul] = 0.74 + (hh[azul] - 0.63) * 0.25
    S[azul] = np.clip(s[azul] * 0.95, 0, 1)
    V[azul] = v[azul] * 0.50
    # laranja -> ciano (menos nos bicos dos foguetes)
    t = laranja & ~bico
    H[t] = 0.52; S[t] = np.clip(s[t] * 0.9, 0, 1); V[t] = np.clip(v[t] * 1.05, 0, 1)
    # ciano original (vidro e luzes) fica mais brilhante
    H[ciano] = 0.52
    # aros das rodas: cinza claro -> ciano
    t = cinza & roda
    H[t] = 0.54; S[t] = 0.75; V[t] = np.clip(v[t] * 1.0, 0, 1)
    # gaiola/escapamentos: cinza medio do chassi -> ciano azulado
    ch = np.array(masks['chassi']) > 0
    t = (s < 0.30) & (v > 0.22) & ch & ~roda & (v < 0.80)
    H[t] = 0.53; S[t] = 0.70; V[t] = np.clip(0.35 + v[t] * 0.9, 0, 1)
    # volta para RGB
    i = np.floor(H * 6).astype(int) % 6; f = H * 6 - np.floor(H * 6)
    p = V * (1 - S); q = V * (1 - f * S); t_ = V * (1 - (1 - f) * S)
    out = np.zeros_like(a)
    for k, (rr, gg, bb) in enumerate([(V, t_, p), (q, V, p), (p, V, t_), (p, q, V), (t_, p, V), (V, p, q)]):
        sel = i == k
        out[..., 0][sel] = rr[sel]; out[..., 1][sel] = gg[sel]; out[..., 2][sel] = bb[sel]
    return Image.fromarray(np.clip(out * 255, 0, 255).astype(np.uint8))

if __name__ == '__main__':
    import os
    masks = mascaras('jogo/modelos/carro.glb')
    img = Image.open('jogo/modelos/carro_buggy_cor.png')
    os.makedirs('jogo/modelos/skins', exist_ok=True)
    recolorir(img, masks).save('jogo/modelos/skins/carro_neon_roxo.png')
