"""Gera a skin "Urutu-X" do Tank: azul-naval tatico (#1A365D) sobre a textura tanque_tripo_rgb (verde).
Recolore o verde, deixa os metais azulados e sujos, mantem o ciano das luzes e o vermelho das lanternas.
Uso: python -P arte/skin_tanque_urutu.py   (na raiz do repositorio)"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tanque_regioes import triangulos

ORIGEM = 'jogo/modelos/tanque_tripo_rgb_fb0bd704-7f7d-4599-9a52-8c82e1645a43.png'
SAIDA = 'jogo/modelos/skins/tanque_urutu_x.png'
ICONE_ORIGEM = 'jogo/menu/tanque.png'
ICONE_SAIDA = 'jogo/menu/skins/tanque_urutu_x.png'

def rgb_hsv(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx = np.max(a, axis=-1); mn = np.min(a, axis=-1); d = mx - mn
    s = np.where(mx > 0, d / np.maximum(mx, 1e-6), 0.0)
    h = np.zeros_like(mx)
    m = d > 1e-6
    rc = (mx == r) & m; gc = (mx == g) & m & ~rc; bc = m & ~rc & ~gc
    h[rc] = ((g - b)[rc] / d[rc]) % 6
    h[gc] = ((b - r)[gc] / d[gc]) + 2
    h[bc] = ((r - g)[bc] / d[bc]) + 4
    return (h / 6.0) % 1.0, s, mx

def hsv_rgb(h, s, v):
    i = np.floor(h * 6).astype(int) % 6
    f = h * 6 - np.floor(h * 6)
    p = v * (1 - s); q = v * (1 - f * s); t = v * (1 - (1 - f) * s)
    out = np.zeros(h.shape + (3,), np.float32)
    for k, (rr, gg, bb) in enumerate([(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]):
        m = i == k
        out[m, 0] = rr[m]; out[m, 1] = gg[m]; out[m, 2] = bb[m]
    return out

def ruido(h, w, semente, oitavas=5):
    rng = np.random.default_rng(semente)
    acc = np.zeros((h, w), np.float32); amp = 1.0; tot = 0.0
    for o in range(oitavas):
        n = 4 * 2 ** o
        g = rng.random((n, n)).astype(np.float32)
        acc += amp * np.array(Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255.0
        tot += amp; amp *= 0.5
    return acc / tot

def recolorir(img, suja=True):
    a = np.array(img.convert('RGB')).astype(np.float32) / 255.0
    h, s, v = rgb_hsv(a)
    H, S, V = h.copy(), s.copy(), v.copy()
    verde = (h > 0.22) & (h < 0.46) & (s > 0.22)
    luz = (h >= 0.46) & (h <= 0.56) & (s > 0.30) & (v > 0.55)          # ciano das luzes
    metal = (s < 0.22) & (v > 0.30)                                      # cinza claro: metal exposto
    # verde -> azul-naval (#1A365D = h 0.59, s 0.72, v 0.36)
    H[verde] = 0.592 + (h[verde] - 0.33) * 0.12
    S[verde] = np.clip(0.55 + s[verde] * 0.30, 0, 1)
    V[verde] = np.clip(v[verde] * 0.60, 0, 1)
    # metais: aco azulado
    H[metal] = 0.60; S[metal] = 0.16 + s[metal] * 0.5; V[metal] = v[metal] * 0.92
    # luzes: ciano mais forte
    H[luz] = 0.52; S[luz] = np.clip(s[luz] * 1.1, 0, 1); V[luz] = np.clip(v[luz] * 1.1, 0, 1)
    out = hsv_rgb(H, S, V)
    if suja:
        n = ruido(a.shape[0], a.shape[1], 7)
        fino = ruido(a.shape[0], a.shape[1], 11, 6)
        sujeira = (0.86 + 0.20 * n) * (0.94 + 0.10 * fino)
        out = out * np.where(luz, 1.0, sujeira)[..., None]
    return Image.fromarray(np.clip(out * 255, 0, 255).astype(np.uint8))

AMARELO = np.array([226, 176, 22], np.float32)
PRETO = np.array([24, 24, 28], np.float32)

def pintar_projetado(atlas, pos, uv, idx, sel, colorir, tam=2048):
    """Pinta no atlas (UV) usando uma funcao da posicao 3D: colorir(P[N,3]) -> RGBA[N,4] (0..255).
    Assim o desenho sai certo no modelo, mesmo com o atlas todo embaralhado."""
    for t in idx[sel]:
        P = pos[t].astype(np.float64); U = uv[t].astype(np.float64) * tam
        x0, y0 = np.floor(U.min(0)).astype(int); x1, y1 = np.ceil(U.max(0)).astype(int)
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        px = np.stack([xs.ravel() + 0.5, ys.ravel() + 0.5], 1)
        a, b, c = U
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-9:
            continue
        w0 = ((b[1] - c[1]) * (px[:, 0] - c[0]) + (c[0] - b[0]) * (px[:, 1] - c[1])) / d
        w1 = ((c[1] - a[1]) * (px[:, 0] - c[0]) + (a[0] - c[0]) * (px[:, 1] - c[1])) / d
        w2 = 1 - w0 - w1
        dentro = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02) & (xs.ravel() < tam) & (ys.ravel() < tam) & (xs.ravel() >= 0) & (ys.ravel() >= 0)
        if not dentro.any():
            continue
        W = np.stack([w0, w1, w2], 1)[dentro]
        rgba = colorir(W @ P)
        X = xs.ravel()[dentro]; Y = ys.ravel()[dentro]
        al = (rgba[:, 3:4] / 255.0)
        atlas[Y, X] = atlas[Y, X] * (1 - al) + rgba[:, :3] * al

def decal_saia():
    """Faixa lateral 960x120: perigo nas pontas, estrela e nome. Eixo x = de tras para a frente (lido de fora)."""
    W, H = 960, 120
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    for x0, x1 in ((0, 150), (W - 150, W)):
        for k in range(-H, x1 - x0 + H, 40):
            pts = [(x0 + k, H), (x0 + k + 20, H), (x0 + k + 20 + H, 0), (x0 + k + H, 0)]
            d.polygon(pts, fill=tuple(int(v) for v in AMARELO) + (255,))
        # recorta o que passou da faixa
    mask = Image.new('L', (W, H), 0); md = ImageDraw.Draw(mask)
    md.rectangle((0, 0, 150, H), fill=255); md.rectangle((W - 150, 0, W, H), fill=255)
    base = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    fundo = Image.new('RGBA', (W, H), tuple(int(v) for v in PRETO) + (255,))
    base.paste(fundo, (0, 0), mask)
    base.alpha_composite(Image.composite(im, Image.new('RGBA', (W, H), (0, 0, 0, 0)), mask))
    d = ImageDraw.Draw(base)
    # estrela tatica
    import math
    cx, cy, r = 250, 60, 44
    pts = []
    for i in range(10):
        ang = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.42
        pts.append((cx + rr * math.cos(ang), cy + rr * math.sin(ang)))
    d.polygon(pts, fill=(222, 226, 232, 235))
    d.ellipse((cx - r - 8, cy - r - 8, cx + r + 8, cy + r + 8), outline=(222, 226, 232, 200), width=5)
    try:
        fonte = ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf', 82)
    except OSError:
        fonte = ImageFont.load_default()
    d.text((340, 60), 'URUTU-X', font=fonte, fill=(222, 226, 232, 235), anchor='lm')
    return np.array(base).astype(np.float32)

def aplicar_marcas(atlas, ruid):
    pos, uv, idx, nor = triangulos()
    c = pos[idx].mean(1); n = nor[idx].mean(1)
    # lamina frontal: listras de perigo na faixa larga (a de cima dos dentes)
    lam = (c[:, 2] < -2.6) & (n[:, 2] < -0.6) & (c[:, 1] > 0.85) & (c[:, 1] < 1.5) & (abs(c[:, 0]) < 2.05)
    def lamina(P):
        listra = np.floor((P[:, 0] + P[:, 1] * 1.0) / 0.17).astype(int) % 2 == 0
        cor = np.where(listra[:, None], AMARELO, PRETO)
        out = np.concatenate([cor, np.full((len(P), 1), 255.0, np.float32)], 1)
        return out
    pintar_projetado(atlas, pos, uv, idx, lam, lamina)
    # saias laterais: faixa com perigo, estrela e nome (a leitura certa em cada lado)
    dec = decal_saia(); Hd, Wd = dec.shape[:2]
    for sg in (1, -1):
        sel = (sg * c[:, 0] > 1.95) & (sg * n[:, 0] > 0.9)
        def saia(P, sg=sg):
            u = (-P[:, 2] if sg > 0 else P[:, 2])        # esquerda -> direita visto de fora
            fx = np.clip(((u + 3.0) / 6.0 * Wd).astype(int), 0, Wd - 1)
            fy = np.clip(((1.65 - P[:, 1]) / 0.75 * Hd).astype(int), 0, Hd - 1)
            return dec[fy, fx]
        pintar_projetado(atlas, pos, uv, idx, sel, saia)

if __name__ == '__main__':
    img = recolorir(Image.open(ORIGEM))
    atlas = np.array(img).astype(np.float32)
    aplicar_marcas(atlas, None)
    Image.fromarray(np.clip(atlas, 0, 255).astype(np.uint8)).save(SAIDA)
    ic = Image.open(ICONE_ORIGEM)
    rgba = np.array(ic.convert('RGBA'))
    rec = np.array(recolorir(ic.convert('RGB'), suja=False))
    rgba[..., :3] = rec
    Image.fromarray(rgba).save(ICONE_SAIDA)
    print('ok', SAIDA, ICONE_SAIDA)
