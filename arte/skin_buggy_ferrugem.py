"""Gera a skin "Ferrugem" do Buggy (sucata pos-apocaliptica): carroceria verde-oliva desbotada, remendos amarelos,
estrutura e aros de metal enferrujado, bicos dos foguetes de aco velho e desgaste (ferrugem e sujeira) por ruido.
Uso: python -P arte/skin_buggy_ferrugem.py   (na raiz do repositorio)"""
import sys, os
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from uv_mascaras import mascaras

def para_hsv(a):
    rgb = a / 255.0
    mx = rgb.max(2); mn = rgb.min(2); d = mx - mn
    s = np.where(mx > 0, d / np.maximum(mx, 1e-6), 0)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    h = np.zeros_like(mx); m = d > 1e-6
    rc = (mx == r) & m; gc = (mx == g) & m & ~rc; bc = m & ~rc & ~gc
    h[rc] = ((g - b)[rc] / d[rc]) % 6; h[gc] = ((b - r)[gc] / d[gc]) + 2; h[bc] = ((r - g)[bc] / d[bc]) + 4
    return (h / 6.0) % 1.0, s, mx

def para_rgb(H, S, V):
    i = np.floor(H * 6).astype(int) % 6; f = H * 6 - np.floor(H * 6)
    p = V * (1 - S); q = V * (1 - f * S); t = V * (1 - (1 - f) * S)
    out = np.zeros(H.shape + (3,), np.float32)
    for k, (rr, gg, bb) in enumerate([(V, t, p), (q, V, p), (p, V, t), (p, q, V), (t, p, V), (V, p, q)]):
        sel = i == k
        out[..., 0][sel] = rr[sel]; out[..., 1][sel] = gg[sel]; out[..., 2][sel] = bb[sel]
    return out

def ruido(tam, escalas, semente):
    rng = np.random.default_rng(semente)
    tot = np.zeros((tam, tam), np.float32); peso = 0.0
    for k, e in enumerate(escalas):
        g = rng.random((e, e)).astype(np.float32)
        im = Image.fromarray((g * 255).astype(np.uint8)).resize((tam, tam), Image.BICUBIC)
        w = 1.0 / (k + 1)
        tot += np.array(im, np.float32) / 255.0 * w; peso += w
    return tot / peso

def recolorir(img, masks, desgaste=True):
    a = np.array(img.convert('RGB')).astype(np.float32)
    n = a.shape[0]
    h, s, v = para_hsv(a)
    H = h.copy(); S = s.copy(); V = v.copy()
    azul = (h > 0.55) & (h < 0.72) & (s > 0.30)
    laranja = ((h < 0.12) | (h > 0.96)) & (s > 0.45) & (v > 0.35)
    ciano = (h > 0.45) & (h <= 0.55) & (s > 0.30)
    cinza = (s < 0.28) & (v > 0.22)
    def uniao(nomes):
        m = np.zeros(h.shape, bool)
        for k in nomes:
            if k in masks:
                m |= np.array(masks[k]) > 0
        return m
    bico = uniao(['arma_d', 'arma_e'])
    roda = uniao(['roda_fd', 'roda_fe', 'roda_td', 'roda_te'])
    chassi = uniao(['chassi'])
    # carroceria azul -> verde-oliva desbotado
    H[azul] = 0.20; S[azul] = np.clip(s[azul] * 0.55, 0, 1); V[azul] = v[azul] * 0.62
    # laranja: remendos amarelos (carroceria); nos bicos dos foguetes, aco queimado
    t = laranja & ~bico
    H[t] = 0.13; S[t] = np.clip(s[t] * 0.85, 0, 1); V[t] = np.clip(v[t] * 0.95, 0, 1)
    t = laranja & bico
    H[t] = 0.07; S[t] = 0.30; V[t] = v[t] * 0.45
    # ciano (vidro e luzes de led): metal sujo
    S[ciano] = s[ciano] * 0.15; V[ciano] = v[ciano] * 0.45; H[ciano] = 0.08
    # estrutura, escapamentos, canos: ferro enferrujado
    t = cinza & chassi & ~roda & (v < 0.80)
    H[t] = 0.065; S[t] = 0.50; V[t] = np.clip(v[t] * 0.85, 0, 1)
    # aros das rodas: metal escuro enferrujado
    t = cinza & roda & (v < 0.85)
    H[t] = 0.07; S[t] = 0.40; V[t] = v[t] * 0.60
    out = para_rgb(H, S, V)
    if desgaste:
        # sujeira (escurece em manchas) e ferrugem (laranja queimado em pintas e veios)
        n1 = ruido(n, [8, 24, 96, 384], 7)
        n2 = ruido(n, [32, 128, 512], 19)
        sujo = 0.72 + 0.28 * np.clip(n1 * 1.6 - 0.3, 0, 1)
        out *= sujo[..., None]
        ferrugem = np.clip((n2 - 0.58) * 6.0, 0, 1) * 0.65
        ferr_cor = np.array([0.50, 0.24, 0.09], np.float32)
        claro = (V > 0.15) & ~roda  # nao pinta o pneu
        k = (ferrugem * claro)[..., None]
        out = out * (1 - k) + (out * 0.5 + ferr_cor * 0.7) * k
    return Image.fromarray(np.clip(out * 255, 0, 255).astype(np.uint8))

if __name__ == '__main__':
    masks = mascaras('jogo/modelos/carro.glb')
    os.makedirs('jogo/modelos/skins', exist_ok=True)
    recolorir(Image.open('jogo/modelos/carro_buggy_cor.png'), masks).save('jogo/modelos/skins/carro_ferrugem.png')
    # miniatura da garagem (270 x 192): mesmas regras de cor, sem mascaras por peca e sem desgaste
    mini = Image.open('jogo/menu/carro.png').convert('RGBA')
    vazio = {}
    rgb = recolorir(mini.convert('RGB'), vazio, desgaste=False)
    r = Image.merge('RGBA', (*rgb.split(), mini.split()[3]))
    os.makedirs('jogo/menu/skins', exist_ok=True)
    r.save('jogo/menu/skins/carro_ferrugem.png')
