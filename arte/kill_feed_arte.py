"""Arte do kill feed: moldura metalica do aviso, caveira em chamas e moldura dourada da sequencia.
Uso: python -P arte/kill_feed_arte.py   (grava em jogo/hud/)"""
import os, math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

AQUI = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(AQUI, "..", "jogo", "hud")
os.makedirs(SAIDA, exist_ok=True)
S = 2  # supersampling

def nova(w, h): return Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
def P(pts): return [(x * S, y * S) for x, y in pts]
def hexc(h, a=255):
    h = h.lstrip("#")
    if len(h) == 8: a = int(h[6:8], 16)
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)

def grad_v(w, h, stops):
    """stops = [(posicao 0..1, '#rrggbb')]; gradiente vertical do tamanho da tela."""
    H, W = h * S, w * S
    t = np.linspace(0, 1, H)[:, None]
    cs = np.array([hexc(c) for _, c in stops], float); ps = np.array([p for p, _ in stops])
    ch = [np.interp(t[:, 0], ps, cs[:, i]) for i in range(4)]
    arr = np.stack([np.repeat(c[:, None], W, 1) for c in ch], -1)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")

def grad_r(w, h, centro, raio, stops):
    H, W = h * S, w * S
    yy, xx = np.mgrid[0:H, 0:W]
    d = np.hypot(xx - centro[0] * S, yy - centro[1] * S) / (raio * S)
    cs = np.array([hexc(c) for _, c in stops], float); ps = np.array([p for p, _ in stops])
    arr = np.stack([np.interp(d, ps, cs[:, i]) for i in range(4)], -1)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")

def mascara(w, h, desenho):
    m = Image.new("L", (w * S, h * S), 0)
    desenho(ImageDraw.Draw(m))
    return m

def pintar(tela, mask, fonte):
    """Pinta 'fonte' (cor ou imagem) so onde a mascara vale."""
    if isinstance(fonte, tuple):
        fonte = Image.new("RGBA", tela.size, fonte)
    a = np.array(fonte.split()[3], float) * np.array(mask, float) / 255.0
    f = fonte.copy(); f.putalpha(Image.fromarray(a.astype(np.uint8), "L"))
    tela.alpha_composite(f)

def brilho(tela, mask, cor, raio, forca=1.0):
    b = mask.filter(ImageFilter.GaussianBlur(raio * S))
    a = (np.array(b, float) * forca).clip(0, 255).astype(np.uint8)
    f = Image.new("RGBA", tela.size, cor); f.putalpha(Image.fromarray(a, "L")); tela.alpha_composite(f)

def encolher(pts, d):
    cx = sum(p[0] for p in pts) / len(pts); cy = sum(p[1] for p in pts) / len(pts)
    return [(x + (cx - x) * d / max(math.hypot(cx - x, cy - y), 1), y + (cy - y) * d / max(math.hypot(cx - x, cy - y), 1)) for x, y in pts]

def borda(tela, pts, larg, cor):
    d = ImageDraw.Draw(tela); p = P(pts)
    d.line(p + [p[0]], fill=cor, width=int(larg * S), joint="curve")

def saida(img, nome, w, h):
    img.resize((w, h), Image.LANCZOS).save(os.path.join(SAIDA, nome))

# ------------------------------------------------------------------ pena (asa)
def pena(raiz, ang_graus, comp, larg, curva=0.0):
    """Pena larga de ponta arredondada que sai de 'raiz' na direcao do angulo (graus, y para baixo)."""
    a = math.radians(ang_graus); ux, uy = math.cos(a), math.sin(a); nx, ny = -uy, ux
    esq, dir_ = [], []
    for i in range(0, 31):
        t = i / 30
        w = larg * (0.3 + 0.7 * math.sin(math.pi * min(t, 1) ** 0.55)) * math.sqrt(max(1 - t ** 3.2, 0.0))
        cx = raiz[0] + ux * comp * t + nx * curva * comp * t * t; cy = raiz[1] + uy * comp * t + ny * curva * comp * t * t
        esq.append((cx + nx * w * 0.5, cy + ny * w * 0.5)); dir_.append((cx - nx * w * 0.5, cy - ny * w * 0.5))
    return esq + dir_[::-1]

def asas(tela, w, h, centro, raiz_y, lados, cor_a, cor_b, cor_borda, glow):
    """Leque de penas para os dois lados do centro."""
    for lado in (-1, 1):
        for i, (ang, comp, larg) in enumerate(lados):
            a = 180 + ang if lado < 0 else -ang
            pts = pena((centro + lado * 30, raiz_y), a if lado > 0 else 180 - ang * -1 if False else (180 + ang if False else 180 - ang) if False else a, comp, larg)
            m = mascara(w, h, lambda d, pts=pts: d.polygon(P(pts), fill=255))
            brilho(tela, m, glow, 9, 0.55)
            pintar(tela, m, grad_v(w, h, [(0, cor_a), (1, cor_b)]))
            borda(tela, pts, 2.2, cor_borda)

# ------------------------------------------------------------------ chama
def chama(base, ang_graus, comp, larg, bal=0.25, semente=0):
    """Gota de fogo que sai de 'base' para o angulo dado (0 = para cima), com ondulacao."""
    r = random.Random(semente)
    a = math.radians(ang_graus - 90); ux, uy = math.cos(a), math.sin(a); nx, ny = -uy, ux
    ph = r.uniform(0, 6.28); lf, rg = [], []
    for i in range(0, 25):
        t = i / 24
        w = larg * (math.sin(math.pi * t ** 0.62) ** 1.05) * (1 - 0.25 * t)
        off = bal * comp * math.sin(t * 5.0 + ph) * t * 0.35
        cx = base[0] + ux * comp * t + nx * off; cy = base[1] + uy * comp * t + ny * off
        lf.append((cx + nx * w * 0.5, cy + ny * w * 0.5)); rg.append((cx - nx * w * 0.5, cy - ny * w * 0.5))
    return lf + rg[::-1]

# ------------------------------------------------------------------ caveira em chamas (400x400)
def caveira():
    W = H = 1000; C = (500, 545); R = 318
    t = nova(W, H)
    # brilho de fundo
    t.alpha_composite(grad_r(W, H, C, 520, [(0, "#ff9a1a90"), (0.5, "#ff4a1040"), (1, "#ff300000")]))
    # chamas atras do pneu
    rnd = random.Random(7)
    ordem = []
    for ang in range(-100, 101, 13):
        comp = 190 + 105 * math.cos(math.radians(ang) * 0.9) + rnd.uniform(-20, 30)
        ordem.append((ang + rnd.uniform(-4, 4), comp, 95 + 35 * math.cos(math.radians(ang))))
    for camada, (cor_a, cor_b, esc) in enumerate([("#ff3a0a", "#c91a05", 1.0), ("#ff8a1a", "#ff5a0a", 0.78), ("#ffe36a", "#ffb02a", 0.5)]):
        for k, (ang, comp, larg) in enumerate(ordem):
            base = (C[0] + (R - 40) * math.sin(math.radians(ang)), C[1] - (R - 40) * math.cos(math.radians(ang)))
            pts = chama(base, ang, comp * esc, larg * esc, 0.3, k * 5 + 1)
            m = mascara(W, H, lambda d, pts=pts: d.polygon(P(pts), fill=255))
            if camada == 0: brilho(t, m, hexc("#ff7a10"), 14, 0.7)
            pintar(t, m, grad_v(W, H, [(0.0, cor_b), (0.55, cor_a), (1, cor_a)]) if False else hexc(cor_a))
    # pneu
    ring = mascara(W, H, lambda d: (d.ellipse(P([(C[0] - R, C[1] - R), (C[0] + R, C[1] + R)]), fill=255), d.ellipse(P([(C[0] - 255, C[1] - 255), (C[0] + 255, C[1] + 255)]), fill=0)))
    brilho(t, ring, hexc("#000000"), 10, 0.9)
    pintar(t, ring, hexc("#16181d"))
    d = ImageDraw.Draw(t)
    for i in range(40):  # cravos da banda de rodagem
        a0 = math.radians(i * 9 + 1.2); a1 = math.radians(i * 9 + 6.8)
        q = [(C[0] + r_ * math.cos(a), C[1] + r_ * math.sin(a)) for r_, a in ((266, a0), (266, a1), (318, a1 - 0.012), (318, a0 + 0.012))]
        d.polygon(P(q), fill=hexc("#2c313b"))
    borda(t, [(C[0] + R * math.cos(math.radians(a)), C[1] + R * math.sin(math.radians(a))) for a in range(0, 360, 4)], 3, hexc("#0a0b0e"))
    # aro metalico
    aro = mascara(W, H, lambda d: (d.ellipse(P([(C[0] - 258, C[1] - 258), (C[0] + 258, C[1] + 258)]), fill=255), d.ellipse(P([(C[0] - 214, C[1] - 214), (C[0] + 214, C[1] + 214)]), fill=0)))
    pintar(t, aro, grad_v(W, H, [(0.18, "#e6edf6"), (0.5, "#7c8896"), (0.85, "#2b323d")]))
    borda(t, [(C[0] + 214 * math.cos(math.radians(a)), C[1] + 214 * math.sin(math.radians(a))) for a in range(0, 360, 4)], 4, hexc("#10141a"))
    # fundo interno escuro com brasa
    campo = mascara(W, H, lambda d: d.ellipse(P([(C[0] - 214, C[1] - 214), (C[0] + 214, C[1] + 214)]), fill=255))
    pintar(t, campo, grad_r(W, H, (C[0], C[1] + 120), 300, [(0, "#7a2a0aff"), (0.55, "#2a1008ff"), (1, "#0a0c10ff")]))
    # caveira numa camada propria, ampliada depois
    base_t = t
    t = nova(W, H)
    def cranio(d):
        d.ellipse(P([(500 - 150, 520 - 138), (500 + 150, 520 + 138)]), fill=255)
        d.polygon(P([(392, 590), (608, 590), (588, 668), (560, 690), (440, 690), (412, 668)]), fill=255)
    osso = mascara(W, H, cranio)
    brilho(t, osso, hexc("#ffb040"), 10, 0.5)
    pintar(t, osso, grad_v(W, H, [(0.2, "#fff9e6"), (0.6, "#ddd0aa"), (0.86, "#b8a678")]))
    yy, xx = np.mgrid[0:H * S, 0:W * S]
    sombra = np.clip(((np.hypot((xx / S - 500) / 150, (yy / S - 520) / 140) - 0.55) * 1.4), 0, 1) * 0.55
    sh = Image.new("RGBA", t.size, hexc("#5a4326")); sh.putalpha(Image.fromarray((sombra * np.array(osso, float)).astype(np.uint8), "L")); t.alpha_composite(sh)
    borda(t, [(500 + 150 * math.cos(math.radians(a)), 520 + 138 * math.sin(math.radians(a))) for a in range(180, 361, 6)] + [(608, 590), (588, 668), (560, 690), (440, 690), (412, 668), (392, 590)] + [(500 + 150 * math.cos(math.radians(a)), 520 + 138 * math.sin(math.radians(a))) for a in range(0, 181, 6)][::-1][:0], 5, hexc("#2a1c0e"))
    # olhos
    for lado in (-1, 1):
        ol = [(500 + lado * x, y) for x, y in [(32, 500), (60, 470), (112, 462), (138, 492), (128, 548), (86, 566), (46, 546)]]
        m = mascara(W, H, lambda d, ol=ol: d.polygon(P(ol), fill=255))
        pintar(t, m, hexc("#150b07"))
        brilho(t, m, hexc("#ff7a10"), 8, 0.5)
        mi = mascara(W, H, lambda d, ol=ol: d.polygon(P(encolher(ol, 11)), fill=255))
        pintar(t, mi, grad_r(W, H, (500 + lado * 92, 520), 52, [(0, "#fff1a0ff"), (0.4, "#ff9a1aff"), (1, "#c2300aff")]))
        borda(t, ol, 4, hexc("#1a0d08"))
    # testa brava (sobrancelhas) e nariz
    for lado in (-1, 1):
        borda(t, [(500 + lado * 28, 452), (500 + lado * 140, 436)], 8, hexc("#2a1c0e"))
    nariz = [(500, 556), (474, 612), (500, 600), (526, 612)]
    pintar(t, mascara(W, H, lambda d: d.polygon(P(nariz), fill=255)), hexc("#1d130b"))
    # dentes
    d = ImageDraw.Draw(t)
    d.rounded_rectangle(P([(428, 634), (572, 678)])[0] + P([(428, 634), (572, 678)])[1], radius=8 * S, outline=hexc("#2a1c0e"), width=5 * S)
    for x in range(446, 572, 18):
        d.line(P([(x, 636), (x, 678)]), fill=hexc("#2a1c0e"), width=4 * S)
    d.line(P([(428, 656), (572, 656)]), fill=hexc("#2a1c0e"), width=4 * S)
    d.line(P([(470, 392), (486, 418), (474, 440), (492, 462)]), fill=hexc("#5a4326"), width=3 * S)  # trinca na testa
    # reflexo
    rf = mascara(W, H, lambda d: d.ellipse(P([(420, 400), (500, 440)]), fill=255))
    pintar(t, rf, hexc("#ffffff80"))
    ESC = 1.3; cx, cy = 500 * S, 548 * S
    t = t.transform(t.size, Image.AFFINE, (1 / ESC, 0, cx - cx / ESC, 0, 1 / ESC, cy - cy / ESC), resample=Image.BICUBIC)
    base_t.alpha_composite(t)
    saida(base_t, "aviso_caveira.png", 420, 420)

# ------------------------------------------------------------------ moldura do aviso (1400x430)
def moldura():
    W, H = 1400, 460
    t = nova(W, H)
    # asas de metal
    penas = [(40, 330, 112), (31, 380, 118), (22, 430, 122), (13, 470, 124), (4, 500, 124)]
    for lado in (-1, 1):
        for ang, comp, larg in penas:
            a = (180 + ang) if lado < 0 else -ang
            raiz = (700 + lado * 70, 262 - ang * 0.55)
            pts = pena(raiz, a, comp, larg, 0.06 * (-lado))
            m = mascara(W, H, lambda d, pts=pts: d.polygon(P(pts), fill=255))
            brilho(t, m, hexc("#34a0ff"), 9, 0.8)
            pintar(t, m, grad_v(W, H, [(0.0, "#f6f9ff"), (0.45, "#a9bbd0"), (1, "#566880")]))
            borda(t, pts, 3, hexc("#0c1420"))
            n = encolher(pts, 9)
            pintar(t, mascara(W, H, lambda d, n=n: d.polygon(P(n), fill=255)), grad_v(W, H, [(0.0, "#ffffff55"), (1, "#0a1a3040")]))
            # nervura central azul
            ux, uy = math.cos(math.radians(a)), math.sin(math.radians(a))
            borda(t, [(raiz[0] + ux * comp * 0.1, raiz[1] + uy * comp * 0.1), (raiz[0] + ux * comp * 0.82, raiz[1] + uy * comp * 0.82)], 3, hexc("#3aa8ff", 200))
    # placa
    ext = [(92, 232), (560, 232), (606, 206), (794, 206), (840, 232), (1308, 232), (1340, 262), (1340, 410), (1308, 442), (92, 442), (60, 410), (60, 262)]
    m_ext = mascara(W, H, lambda d: d.polygon(P(ext), fill=255))
    brilho(t, m_ext, hexc("#2f9bff"), 14, 1.0)
    pintar(t, m_ext, grad_v(W, H, [(0.46, "#e4ecf6"), (0.58, "#8795a8"), (0.78, "#46515f"), (0.97, "#1f2730")]))
    borda(t, ext, 3.5, hexc("#06090e"))
    mid = encolher(ext, 15)
    m_mid = mascara(W, H, lambda d: d.polygon(P(mid), fill=255))
    pintar(t, m_mid, grad_v(W, H, [(0.46, "#3a4656"), (0.9, "#161d27")]))
    borda(t, mid, 2.5, hexc("#05080c"))
    miolo = encolher(ext, 26)
    m_in = mascara(W, H, lambda d: d.polygon(P(miolo), fill=255))
    pintar(t, m_in, grad_v(W, H, [(0.46, "#16345a"), (0.7, "#0b1c34"), (1, "#050c18")]))
    # brilho diagonal
    dg = nova(W, H); ImageDraw.Draw(dg).polygon(P([(300, 232), (460, 232), (330, 442), (170, 442)]), fill=hexc("#7fc0ff", 26))
    pintar(t, m_in, dg)
    brilho(t, mascara(W, H, lambda d: d.line(P(miolo + [miolo[0]]), fill=255, width=3 * S)), hexc("#46b4ff"), 5, 0.9)
    borda(t, miolo, 2.2, hexc("#7fd0ff", 220))
    # parafusos
    d = ImageDraw.Draw(t)
    for x, y in [(96, 262), (1304, 262), (96, 412), (1304, 412), (330, 244), (1070, 244)]:
        d.ellipse(P([(x - 13, y - 13), (x + 13, y + 13)]), fill=hexc("#5e6a7a"), outline=hexc("#06090e"), width=2 * S)
        d.ellipse(P([(x - 9, y - 9), (x + 9, y + 9)]), fill=hexc("#a9b6c6"))
        d.line(P([(x - 6, y - 4), (x + 6, y + 4)]), fill=hexc("#2a323d"), width=3 * S)
    # listras douradas ao lado da caveira
    for lado in (-1, 1):
        for k in range(3):
            x = 700 + lado * (118 + k * 26)
            q = [(x - 8, 220), (x + 6, 220), (x + 6 + lado * -6, 238), (x - 8 + lado * -6, 238)]
            pintar(t, mascara(W, H, lambda d, q=q: d.polygon(P(q), fill=255)), grad_v(W, H, [(0.5, "#ffe066"), (0.56, "#f0a010")]))
            borda(t, q, 1.5, hexc("#3a2204"))
    saida(t, "aviso_moldura.png", 1400, 460)

# ------------------------------------------------------------------ moldura dourada da sequencia (1000x240)
def sequencia():
    W, H = 1200, 240
    t = nova(W, H)
    for lado in (-1, 1):
        for ang, comp, larg in [(40, 190, 78), (28, 220, 84), (16, 250, 88), (5, 270, 88)]:
            a = (180 + ang) if lado < 0 else -ang
            pts = pena((600 + lado * 350, 126 - ang * 0.3), a, comp, larg, 0.05 * (-lado))
            m = mascara(W, H, lambda d, pts=pts: d.polygon(P(pts), fill=255))
            brilho(t, m, hexc("#ff9a1a"), 8, 0.8)
            pintar(t, m, grad_v(W, H, [(0.1, "#fff0a0"), (0.55, "#f2a41c"), (1, "#a8560a")]))
            borda(t, pts, 2.5, hexc("#3a1c04"))
            n = encolher(pts, 7)
            pintar(t, mascara(W, H, lambda d, n=n: d.polygon(P(n), fill=255)), grad_v(W, H, [(0.0, "#ffffff40"), (1, "#7a360000")]))
    ext = [(240, 120), (282, 62), (918, 62), (960, 120), (918, 178), (282, 178)]
    m_ext = mascara(W, H, lambda d: d.polygon(P(ext), fill=255))
    brilho(t, m_ext, hexc("#ff8a10"), 12, 1.0)
    pintar(t, m_ext, grad_v(W, H, [(0.2, "#ffe08a"), (0.5, "#f09a14"), (0.85, "#8a420a")]))
    borda(t, ext, 3.5, hexc("#2a1203"))
    mid = encolher(ext, 11)
    pintar(t, mascara(W, H, lambda d: d.polygon(P(mid), fill=255)), grad_v(W, H, [(0.2, "#7a2c0a"), (0.5, "#4a1608"), (1, "#240a04")]))
    borda(t, mid, 2.2, hexc("#ffd36a", 230))
    pintar(t, mascara(W, H, lambda d: d.ellipse(P([(360, 70), (900, 118)]), fill=255)), hexc("#ffb040", 36))
    c = (296, 120)
    m = mascara(W, H, lambda d: d.ellipse(P([(c[0] - 68, c[1] - 68), (c[0] + 68, c[1] + 68)]), fill=255))
    brilho(t, m, hexc("#ff9a1a"), 9, 1.0)
    pintar(t, m, grad_v(W, H, [(0.2, "#fff0a0"), (0.5, "#f09a14"), (0.9, "#8a420a")]))
    borda(t, [(c[0] + 68 * math.cos(math.radians(a)), c[1] + 68 * math.sin(math.radians(a))) for a in range(0, 360, 5)], 3, hexc("#2a1203"))
    mi = mascara(W, H, lambda d: d.ellipse(P([(c[0] - 54, c[1] - 54), (c[0] + 54, c[1] + 54)]), fill=255))
    pintar(t, mi, grad_r(W, H, c, 58, [(0, "#4a1a0aff"), (1, "#1c0804ff")]))
    saida(t, "seq_moldura.png", 1200, 240)

caveira(); moldura(); sequencia()
print("ok")
