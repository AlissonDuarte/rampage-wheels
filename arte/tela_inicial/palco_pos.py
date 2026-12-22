"""Fundo da tela inicial: arte do deserto do dono (originais/fundo_deserto.png) + carros fotografados por testes/fundo_menu.gd.
python arte/tela_inicial/palco_pos.py <pasta das fotos>  -> jogo/menu/palco/*.jpg
A arte (1344x756) entra inteira e sem distorcer numa tela 1920x1080 um pouco maior que ela: as laterais, o ceu
e a areia de baixo continuam com pedacos da propria arte. Assim a plataforma fica entre os paineis no PC (16:9) e no iPhone (19,5:9)."""
import sys, os, glob, json
import numpy as np, cv2
D = sys.argv[1]; AQUI = os.path.dirname(os.path.abspath(__file__)); S = os.path.join(AQUI, "..", "..", "jogo", "menu", "palco")
W, H = 1920, 1080
AW, AH = 1344, 756
ESQ, TOPO, DIR, BASE = 210, 114, 82, 50 # quanto a tela passa da arte, em px da arte (1636 x 920)
E = W / (AW + ESQ + DIR)
REC = (.29, .30, .40, .56) # igual a Vitrine.RECORTE
os.makedirs(S, exist_ok=True)

def rampa(v, a, b):
    t = np.clip((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def fundo():
    a = cv2.imread(os.path.join(AQUI, "originais", "fundo_deserto.png"))[..., :3]
    # fonte das laterais: a arte sem as bandeiras junto da borda (senao elas apareceriam duas vezes)
    f = a.copy()
    for (x0, y0, x1, y1), (dx, dy) in (((50, 140, 110, 286), (52, -8)), ((1290, 100, 1344, 172), (-52, 30))):
        m = np.full((y1 - y0, x1 - x0), 255, np.uint8); f = cv2.seamlessClone(f[y0 + dy:y1 + dy, x0 + dx:x1 + dx], cv2.copyMakeBorder(f, 0, 0, 0, 8, cv2.BORDER_REFLECT_101), m, ((x0 + x1) // 2, (y0 + y1) // 2), cv2.NORMAL_CLONE)[:, :AW]
    # laterais: continuam a partir da borda, mas o desenho desliza na vertical e muda de escala (nao vira espelho)
    def lado(n, esquerda):
        d = np.arange(n, 0, -1) if esquerda else np.arange(1, n + 1); d = np.tile(d.astype(np.float32), (AH, 1)); y = np.tile(np.arange(AH, dtype=np.float32)[:, None], (1, n))
        x = d * (.82 if esquerda else 1.0); q = rampa(y, 165, 80) if esquerda else rampa(y, 120, 40) # so na rocha
        yy = y + q * 40 * rampa(d, 0, 110)
        return cv2.remap(f, x if esquerda else AW - 1 - x, yy, cv2.INTER_CUBIC, borderMode=cv2.BORDER_REFLECT_101)
    esq, dir_ = lado(ESQ, True).astype(np.float32), lado(DIR, False).astype(np.float32)
    # areia da esquerda: detalhe copiado sem espelhar (as marcas de pneu seguem na mesma direcao) e luz da borda da arte
    det = a[:, :ESQ + 40].astype(np.float32); lum = cv2.GaussianBlur(det, (0, 0), 16, borderType=cv2.BORDER_REFLECT); det = det / np.maximum(lum, 1)
    luz = cv2.GaussianBlur(a[:, :26].astype(np.float32).mean(1, keepdims=True), (1, 61), 0, borderType=cv2.BORDER_REPLICATE).reshape(AH, 1, 3)
    areia = np.clip(det[:, :ESQ] * luz, 0, 255); k = rampa(np.arange(AH, dtype=np.float32), 512, 532)[:, None, None]
    junta = rampa(np.arange(ESQ, dtype=np.float32), ESQ - 1, ESQ - 26)[None, :, None] # perto da arte, o espelho emenda sem degrau
    esq = esq * (1 - k * junta) + areia * k * junta
    t = np.concatenate([esq, a.astype(np.float32), dir_], 1)
    # ceu e topo dos penhascos: as linhas de cima se abrem aos poucos (nada abaixo da linha 190 se move)
    L = 190; s = np.linspace(0, 1, L + TOPO, dtype=np.float32); r = TOPO / L; prof = s * (L + TOPO)
    dens = 1 - .56 * (1 - rampa(s, .25, 1)); acc = np.cumsum(dens); src = acc / acc[-1] * L
    w = t.shape[1]; mx = np.tile(np.arange(w, dtype=np.float32), (L + TOPO, 1)); topo = cv2.remap(t, mx, np.tile(src[:, None].astype(np.float32), (1, w)), cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
    t = np.concatenate([topo, t[L:]], 0); h = t.shape[0]
    # areia de baixo: faixa limpa da direita (sem plataforma), com o tom da ultima linha da arte em cada coluna
    n = BASE + 26; faixa = a[AH - n - 2:AH - 2, 905:AW - 2]; faixa = np.concatenate([faixa[:, ::-1], faixa, faixa[:, ::-1], faixa], 1)[:, :w]
    tela = np.concatenate([t, t[-BASE:][::-1]], 0); y0 = h - 22 # a arte manda ate 22 px da borda
    m = np.zeros(tela.shape[:2], np.float32); m[y0:] = np.clip(np.arange(tela.shape[0] - y0) / 20, 0, 1)[:, None]
    tom = cv2.GaussianBlur(t[-24:-4].mean(0)[None], (0, 0), 45, borderType=cv2.BORDER_REPLICATE)
    base = cv2.GaussianBlur(faixa.astype(np.float32), (0, 0), 22, borderType=cv2.BORDER_REFLECT)
    g = np.zeros_like(tela, np.float32); g[y0:] = np.clip(faixa * (tom / np.maximum(base, 1)), 0, 255)[-(tela.shape[0] - y0):]
    tela = tela * (1 - m[..., None]) + g * m[..., None]
    g = cv2.resize(tela.astype(np.float32), (W, H), interpolation=cv2.INTER_LANCZOS4)
    g = np.clip(g + (g - cv2.GaussianBlur(g, (0, 0), 1.1)) * .35, 0, 255) # nitidez leve depois de ampliar 1,17x
    return g[..., ::-1] / 255

def encaixe(im): # foto da arte inteira -> lugar dela na tela
    w, h = round(AW * E), round(AH * E); x, y = round(ESQ * E), round(TOPO * E)
    r = cv2.resize(im, (w, h), interpolation=cv2.INTER_AREA); o = np.zeros((H, W) + im.shape[2:], np.float32); o[y:y + h, x:x + w] = r[:H - y, :W - x]; return o

def ler(n):
    a = cv2.imread(os.path.join(D, n + ".png"), cv2.IMREAD_UNCHANGED).astype(np.float32) / 255; return a[..., [2, 1, 0, 3]]

LUM = np.array([.3, .59, .11], np.float32)
def suave(c, a, longe):
    """tira o carro do 'plastico': menos saturacao (mais no azul), pretos levantados e quentes, luz dourada"""
    y = (c @ LUM)[..., None]; r, g, b = c[..., :1], c[..., 1:2], c[..., 2:]
    azul = np.clip((b - np.maximum(r, g)) * 2.5, 0, 1); sat = (c.max(2, keepdims=True) - c.min(2, keepdims=True)) / np.maximum(c.max(2, keepdims=True), 1e-3)
    k = 1 - .16 - .16 * np.clip(sat - .45, 0, 1) - .10 * azul
    c = y + (c - y) * k
    c = c + azul * np.array([-.035, .10, .02]) * y ** .5 # cobalto, sem puxar para o roxo
    c = c * (1 + y * np.array([.05, .0, -.09])) * .97
    c = c + (c * c * (3 - 2 * c) - c) * .22 # volume
    c = c * .955 + np.array([.040, .028, .020]) # preto nunca fecha
    nev = np.array([.80, .60, .41]); c = c * (1 - longe) + nev * longe
    return np.clip(c, 0, 1) * 1.0

def ruido(h, w, semente):
    rng = np.random.default_rng(semente); o = np.zeros((h, w), np.float32); p = 0
    for e, k in ((120, 1), (60, .6), (30, .4), (15, .25), (8, .12)):
        o += k * cv2.resize(rng.random((h // e + 3, w // e + 3)).astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC); p += k
    return np.clip((o / p - .5) * 2.4 + .5, 0, 1)
YY, XX = np.mgrid[0:H, 0:W].astype(np.float32)

def fumaca(im, boca, frente):
    """fio de fumaca que sobe do escape, abre e some; fica atras do carro"""
    x0, y0 = (boca[0] + ESQ) * E, (boca[1] + TOPO) * E; t = (y0 - YY) / 190; tt = np.clip(t, 0, 1)
    n = ruido(H, W, 5); eixo = x0 + 20 * tt + 13 * np.sin(tt * 5.5) * tt; larg = 7 + 34 * tt
    a = np.exp(-((XX - eixo + (n - .5) * 20 * tt) / larg) ** 2) * np.clip(t * 14, 0, 1) * np.clip(1 - tt, 0, 1) ** 1.1 * (.45 + .7 * n) * .6
    a = (np.clip(a, 0, 1) * (1 - frente * .9))[..., None]
    return im * (1 - a) + np.array([.37, .32, .295]) * a

def poeira(im, frente, caixa):
    """poeira baixa em volta das rodas e da plataforma, dourada pelo sol"""
    x0, x1, y1 = caixa; n = ruido(H, W, 9)
    a = np.exp(-((YY - y1 + 4) / 34) ** 2) * np.exp(-((XX - (x0 + x1) / 2) / ((x1 - x0) * .62)) ** 4) * np.clip(n * 1.5 - .45, 0, 1) * .30
    a = (a * (1 - frente * .55))[..., None]
    return im * (1 - a) + np.array([.90, .70, .49]) * a

def por(im, nome, longe=0.0, boca=None):
    c = encaixe(ler(nome)); a = c[..., 3:]; s0, s1 = (encaixe(ler(nome + s)) for s in ("_s0", "_s1"))
    ok = (s0[..., 3:] > .99) & (s1[..., 3:] > .99)
    s = np.where(ok, np.clip((s1[..., :3] @ LUM)[..., None] / np.maximum((s0[..., :3] @ LUM)[..., None], .05), 0, 1), 1)
    s = np.clip(s ** (2.6 if longe == 0 else 2.2), .10, 1) # a foto sai em sRGB: volta ao contraste real da sombra
    im = im * (1 - (1 - s) * np.array([.92, 1.0, 1.04])) # sombra quente
    if boca is not None: im = fumaca(im, boca, a[..., 0])
    cor = suave(np.clip(c[..., :3] / np.maximum(a, 1e-3), 0, 1), a, longe)
    im = np.clip(im, 0, 1) * (1 - a) + cor * a
    if boca is not None:
        # luz dos farois: brilho pequeno so no que ja e quase branco
        luz = np.clip((c[..., :3].min(2, keepdims=True) - .86) / .1, 0, 1) * a
        im = im + cv2.GaussianBlur(np.repeat(luz, 3, 2).astype(np.float32), (0, 0), 9) * np.array([.42, .32, .18])
        ys, xs = np.where(a[..., 0] > .5); im = poeira(im, a[..., 0], (xs.min(), xs.max(), ys.max()))
        print(nome, "carro na arte: x", round(xs.min() / E - ESQ), round(xs.max() / E - ESQ), "y", round(ys.min() / E - TOPO), round(ys.max() / E - TOPO))
    return np.clip(im, 0, 1)

def gravar(im, n, q=92):
    cv2.imwrite(os.path.join(S, n + ".jpg"), (im[..., ::-1] * 255 + .5).astype("uint8"), [cv2.IMWRITE_JPEG_QUALITY, q, cv2.IMWRITE_JPEG_SAMPLING_FACTOR, cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444])

if __name__ == "__main__":
    limpo = fundo(); bocas = {}
    for j in glob.glob(os.path.join(D, "bocas_*.json")): bocas.update(json.load(open(j)))
    # igual a Vitrine.VARIANTE: qual par de carros esta nas rampas
    VAR = {"carro": "a", "interceptador": "a", "tanque": "b", "razor": "b", "tanuki": "b"}
    palcos = {}
    for v in "ab":
        if os.path.exists(os.path.join(D, f"palco_{v}.png")): palcos[v] = por(limpo, "palco_" + v, .16); gravar(palcos[v], "palco_" + v)
    for n in sorted(bocas):
        v = VAR[n.split("_")[1]]
        if v not in palcos: continue
        im = por(palcos[v], n, 0.0, bocas[n])
        if n.endswith("carro_padrao"): cv2.imwrite(os.path.join(D, "ver.jpg"), (im[..., ::-1] * 255).astype("uint8"))
        # as bordas do recorte voltam ao fundo, para a emenda nunca aparecer
        x, y, w, h = round(REC[0] * W), round(REC[1] * H), round(REC[2] * W), round(REC[3] * H)
        b = np.minimum(np.minimum(XX - x, x + w - 1 - XX), np.minimum(YY - y, y + h - 1 - YY)); m = np.clip(b / 14, 0, 1)[..., None]
        gravar((im * m + palcos[v] * (1 - m))[y:y + h, x:x + w], n)
