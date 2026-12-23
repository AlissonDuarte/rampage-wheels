"""Texturas de Neo Shangai, 100% procedurais: letreiros com sinais inventados (nenhuma letra ou marca real),
o dragao de holograma e o ruido do asfalto molhado.  python -P arte/neo_texturas.py"""
import math, random, pathlib
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops

SAIDA = pathlib.Path(__file__).resolve().parent.parent / "jogo" / "texturas"
R = random.Random(2077)
CIANO, ROSA, AMARELO, LARANJA, VERMELHO, VERDE, ROXO, BRANCO = "#27e8ff", "#ff2fa8", "#ffd838", "#ff8a24", "#ff3b36", "#4dff9d", "#a45cff", "#eaf6ff"


def brilho(img, forca=1.0, raios=(3, 9, 22)):
    """Tubo de neon: o traco e, atras, a luz dele espalhada."""
    a = np.asarray(img.convert("RGB"), np.float32)
    s = a.copy()
    for r in raios:
        s += np.asarray(img.convert("RGB").filter(ImageFilter.GaussianBlur(r)), np.float32) * 0.55 * forca
    return Image.fromarray(np.clip(s, 0, 255).astype(np.uint8))


def sinal(d, x, y, t, cor, e):
    """Ideograma inventado: tracos sorteados numa grade 4x4 (com moldura, telhado ou cruz por base)."""
    g = lambda i, j: (x + t * (0.08 + 0.28 * i), y + t * (0.08 + 0.28 * j))
    base = R.choice(["teto", "caixa", "cruz", "dupla"])
    L = []
    if base == "teto":
        L += [(g(1.5, 0), g(1.5, .55)), (g(0, .6), g(3, .6))]
    elif base == "caixa":
        L += [(g(.2, .2), g(2.8, .2)), (g(.2, .2), g(.2, 2.9)), (g(2.8, .2), g(2.8, 2.9))]
    elif base == "cruz":
        L += [(g(0, 1), g(3, 1)), (g(1.5, 0), g(1.5, 3))]
    else:
        L += [(g(.5, 0), g(.5, 3)), (g(1.3, .4), g(3, .4))]
    for _ in range(R.randint(3, 5)):
        i, j = R.randint(0, 2), R.randint(1, 3)
        di, dj = R.choice([(1, 0), (2, 0), (0, 1), (1, 1), (-1, 1), (1.5, 0)])
        L.append((g(i, j), g(min(max(i + di, 0), 3), min(j + dj, 3))))
    for a, b in L:
        d.line([a, b], fill=cor, width=e)
        for p in (a, b):
            d.ellipse([p[0] - e / 2, p[1] - e / 2, p[0] + e / 2, p[1] + e / 2], fill=cor)


def painel(w, h, desenha, fundo="#0a0c18", moldura=None, forca=1.0):
    k = 2
    im = Image.new("RGB", (w * k, h * k), "black")
    d = ImageDraw.Draw(im)
    if moldura:
        d.rounded_rectangle([14, 14, w * k - 15, h * k - 15], 22, outline=moldura, width=7)
    desenha(d, w * k, h * k)
    im = brilho(im, forca, (6, 16, 40)).resize((w, h), Image.LANCZOS)
    f = Image.new("RGB", (w, h), fundo)
    return ImageChops.add(im, f)


def coluna(cor, n):
    def f(d, w, h):
        t = min(w * 0.72, (h - 70) / n * 0.92)
        for i in range(n):
            sinal(d, (w - t) / 2, 40 + (h - 70) / n * i, t, cor, 15)
    return f


def linha(cor, n):
    def f(d, w, h):
        t = min(h * 0.68, (w - 70) / n * 0.92)
        for i in range(n):
            sinal(d, 40 + (w - 70) / n * i, (h - t) / 2, t, cor, 14)
    return f


def tigela(d, w, h):
    cx, cy, r = w / 2, h * .56, w * .3
    d.pieslice([cx - r, cy - r, cx + r, cy + r], 0, 180, outline=LARANJA, width=14)
    d.line([cx - r * 1.1, cy, cx + r * 1.1, cy], fill=LARANJA, width=14)
    for i in range(4):
        x = cx - r * .55 + i * r * .36
        d.line([(x + math.sin(t * .5) * 11, cy - 24 - t * 9) for t in range(12)], fill=AMARELO, width=9)
    d.line([cx + r * .2, cy - 10, cx + r * 1.2, cy - r * 1.25], fill=ROSA, width=10)
    d.line([cx + r * .45, cy - 10, cx + r * 1.4, cy - r * 1.05], fill=ROSA, width=10)
    d.arc([cx - r * .4, cy + r * .9, cx + r * .4, cy + r * 1.1], 0, 180, fill=LARANJA, width=12)


def peixe(d, w, h):
    cx, cy = w * .47, h * .5
    d.ellipse([cx - w * .27, cy - h * .16, cx + w * .23, cy + h * .16], outline=CIANO, width=13)
    d.line([(cx + w * .22, cy), (cx + w * .37, cy - h * .15), (cx + w * .33, cy), (cx + w * .37, cy + h * .15), (cx + w * .22, cy)], fill=CIANO, width=12, joint="curve")
    d.ellipse([cx - w * .19, cy - h * .05, cx - w * .15, cy - h * .01], fill=BRANCO)
    for i in range(3):
        x = cx - w * .07 + i * w * .08
        d.arc([x - 34, cy - 50, x + 34, cy + 50], -70, 70, fill=ROSA, width=9)


def roda(d, w, h):
    cx, cy, r = w / 2, h / 2, min(w, h) * .33
    for f, c, e in ((1, AMARELO, 16), (.62, LARANJA, 10), (.2, BRANCO, 10)):
        d.ellipse([cx - r * f, cy - r * f, cx + r * f, cy + r * f], outline=c, width=e)
    for i in range(5):
        a = i * math.tau / 5 - math.pi / 2
        d.line([cx + math.cos(a) * r * .2, cy + math.sin(a) * r * .2, cx + math.cos(a) * r * .62, cy + math.sin(a) * r * .62], fill=LARANJA, width=12)
    for i in range(16):
        a = i * math.tau / 16
        d.line([cx + math.cos(a) * r * 1.05, cy + math.sin(a) * r * 1.05, cx + math.cos(a) * r * 1.2, cy + math.sin(a) * r * 1.2], fill=AMARELO, width=14)


def raio(d, w, h):
    p = [(.56, .12), (.3, .54), (.48, .54), (.4, .88), (.7, .42), (.52, .42), (.56, .12)]
    d.line([(x * w, y * h) for x, y in p], fill=VERDE, width=16, joint="curve")


def setas(cor):
    def f(d, w, h):
        for i in range(4):
            x = w * (.14 + .2 * i)
            d.line([(x, h * .25), (x + w * .12, h * .5), (x, h * .75)], fill=cor, width=20, joint="curve")
    return f


def lua(d, w, h):
    cx, cy, r = w / 2, h * .4, w * .27
    d.arc([cx - r, cy - r, cx + r, cy + r], 40, 320, fill=ROXO, width=15)
    d.arc([cx - r * .35, cy - r * .8, cx + r * 1.15, cy + r * .8], 70, 290, fill=ROXO, width=12)
    for x, y, t in ((.68, .33, 20), (.76, .5, 12), (.62, .48, 9)):
        d.line([x * w - t, y * h, x * w + t, y * h], fill=BRANCO, width=6)
        d.line([x * w, y * h - t, x * w, y * h + t], fill=BRANCO, width=6)
    for i in range(3):
        sinal(d, w * (.16 + .24 * i), h * .75, w * .19, ROSA, 9)


def rosto(d, w, h):
    """Mascara de raposa: orelhas, olhos e tracos."""
    c = lambda l: [(x * w, y * h) for x, y in l]
    d.line(c([(.2, .15), (.27, .6), (.5, .88), (.73, .6), (.8, .15), (.62, .32), (.38, .32), (.2, .15)]), fill=ROSA, width=14, joint="curve")
    for s in (1, -1):
        m = lambda x: .5 + (x - .5) * s
        d.line(c([(m(.33), .48), (m(.44), .56)]), fill=CIANO, width=15)
        d.line(c([(m(.3), .64), (m(.42), .66)]), fill=AMARELO, width=8)
    d.polygon(c([(.46, .74), (.54, .74), (.5, .79)]), fill=CIANO)
    d.line(c([(.5, .36), (.5, .47)]), fill=AMARELO, width=11)


def cidade(d, w, h):
    """Propaganda de painel: sol listrado, montanhas e pista."""
    cx, cy, r = w / 2, h * .5, h * .33
    for i in range(int(2 * r)):
        y = cy - r + i
        if y > cy and int((y - cy) / 13) % 2:
            continue
        x = math.sqrt(max(r * r - (y - cy) ** 2, 0))
        t = i / (2 * r)
        d.line([cx - x, y, cx + x, y], fill=(255, int(210 - 160 * t), int(50 + 120 * t)))
    d.rectangle([0, h * .69, w, h], fill="#12041e")
    for i in range(-9, 10):
        d.line([cx + i * 26, h * .69, cx + i * 150, h], fill=ROSA, width=5)
    for y in (.69, .73, .79, .88):
        d.line([0, h * y, w, h * y], fill=ROSA, width=5)


def emblema(d, w, h):
    """O circulo da torre: aneis abertos e uma flor de cinco petalas."""
    cx, cy, r = w / 2, h / 2, w * .43
    d.arc([cx - r, cy - r, cx + r, cy + r], -60, 250, fill=ROSA, width=22)
    d.arc([cx - r * .84, cy - r * .84, cx + r * .84, cy + r * .84], 110, 400, fill=ROXO, width=11)
    for i in range(5):
        a = i * math.tau / 5 - math.pi / 2
        p = [(cx + math.cos(a + o) * r * q, cy + math.sin(a + o) * r * q) for o, q in ((0, .14), (.5, .42), (.28, .68), (0, .58), (-.28, .68), (-.5, .42), (0, .14))]
        d.line(p, fill=ROSA, width=15, joint="curve")
    d.ellipse([cx - 12, cy - 12, cx + 12, cy + 12], fill=BRANCO)


def letreiros():
    """1024x1024: 8 colunas verticais (128x512) em cima, 4 quadrados (256) e 4 faixas (256x128 x2) embaixo."""
    a = Image.new("RGB", (1024, 1024))
    cores = [ROSA, CIANO, AMARELO, VERMELHO, VERDE, LARANJA, ROXO, CIANO]
    mold = [CIANO, ROSA, VERMELHO, AMARELO, ROSA, VERMELHO, CIANO, None]
    for i in range(8):
        a.paste(painel(128, 512, coluna(cores[i], [4, 5, 4, 5, 4, 5, 4, 5][i]), moldura=mold[i], fundo=["#1a0716", "#06121c", "#1a1206", "#1a0608", "#06180f", "#1c0d04", "#0f081c", "#05141a"][i]), (i * 128, 0))
    for i, f in enumerate([tigela, peixe, roda, rosto]):
        a.paste(painel(256, 256, f, moldura=[AMARELO, None, ROSA, CIANO][i]), (i * 256, 512))
    a.paste(painel(256, 256, emblema, fundo="#000000"), (0, 768))
    a.paste(painel(256, 256, lua, moldura=ROXO), (256, 768))
    a.paste(painel(256, 128, linha(AMARELO, 4), moldura=VERMELHO, fundo="#200707"), (512, 768))
    a.paste(painel(256, 128, linha(ROSA, 3), moldura=CIANO, fundo="#140618"), (768, 768))
    a.paste(painel(256, 128, setas(LARANJA), fundo="#150a02"), (512, 896))
    a.paste(painel(256, 128, cidade, forca=.4), (768, 896))
    a.save(SAIDA / "neo_letreiros.png")


def dragao():
    """Holograma do dragao: so luz (cinza); o jogo da a cor em degrade. 1024x512."""
    k = 2
    W, H = 1024 * k, 512 * k
    im = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(im)
    n = 420
    pts = []
    for i in range(n):
        t = i / (n - 1)
        x = W * (.93 - .72 * t) + math.sin(t * 9.5) * W * .035
        y = H * (.55 + .27 * math.sin(t * math.tau * 1.45 + .4) * (1 - .35 * t))
        pts.append((x, y))
    esp = [H * (.012 + .068 * math.sin(min(i / n * 1.25 + .02, 1) * math.pi / 2) * (1 - .25 * max(i / n - .8, 0) * 5 * .5)) for i in range(n)]
    nrm = []
    for i in range(n):
        a, b = pts[max(i - 2, 0)], pts[min(i + 2, n - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        c = math.hypot(dx, dy) or 1
        nrm.append((dy / c, -dx / c))
    lado = lambda i, s: (pts[i][0] + nrm[i][0] * esp[i] * s, pts[i][1] + nrm[i][1] * esp[i] * s)
    d.polygon([lado(i, 1) for i in range(n)] + [lado(i, -1) for i in reversed(range(n))], fill=46)
    for s in (1, -1):
        d.line([lado(i, s) for i in range(n)], fill=255, width=7, joint="curve")
    d.line([lado(i, .45) for i in range(n)], fill=120, width=4, joint="curve")
    for i in range(8, n - 6, 6): # escamas e ventre
        a, b, m = lado(i, -.95), lado(i, .4), (pts[min(i + 5, n - 1)][0], pts[min(i + 5, n - 1)][1])
        d.line([a, m, b], fill=150, width=4, joint="curve")
        d.line([lado(i, .45), lado(i, 1)], fill=105, width=3)
    for i in range(14, n - 14, 11): # crista
        a, b = lado(i, -1), lado(i + 8, -1)
        q = lado(i + 1, -1.75)
        d.line([a, q, b], fill=235, width=5, joint="curve")
    for i, s in ((130, 1), (300, 1), (205, 1)): # patas com garras
        o = lado(i, .7)
        j = (o[0] - 46, o[1] + 96)
        p = (j[0] - 70, j[1] + 34)
        d.line([o, j, p], fill=225, width=17, joint="curve")
        for g in (-26, 0, 26):
            d.line([p, (p[0] - 42, p[1] + g + 10)], fill=255, width=7)
    # cabeca, virada para a esquerda
    hx, hy = pts[-1]
    C = lambda l, e=.42: [(hx + (x - .62) * H * e, hy + (y - .5) * H * e) for x, y in l]
    cab = [(.62, .36), (.5, .22), (.36, .24), (.26, .36), (.06, .4), (0, .48), (.05, .55), (.2, .56), (.32, .6), (.16, .68), (.07, .72), (.2, .8), (.4, .78), (.56, .7), (.64, .62)]
    d.polygon(C(cab), fill=40)
    d.line(C(cab + [cab[0]]), fill=255, width=9, joint="curve")
    d.line(C([(.05, .55), (.09, .62), (.13, .56), (.17, .62), (.21, .56)]), fill=255, width=6)
    d.line(C([(.1, .71), (.14, .64), (.19, .69), (.23, .63)]), fill=255, width=6)
    d.polygon(C([(.3, .4), (.42, .36), (.38, .45)]), fill=255)
    d.line(C([(.27, .35), (.44, .29)]), fill=255, width=10)
    for l in ([(.5, .22), (.6, .05), (.78, -.06), (.72, .06), (.84, .06)], [(.42, .23), (.48, .05), (.58, -.1)]): # chifres
        d.line(C(l), fill=255, width=11, joint="curve")
    for y0, s in ((.5, -1), (.6, 1)): # bigodes
        d.line(C([(.02 - .5 * u, y0 + s * (.02 + .2 * math.sin(u * 3.4)) - .1 * u) for u in [q / 24 for q in range(25)]]), fill=235, width=6, joint="curve")
    for a in range(9): # juba
        t = a / 8
        o = (.6 + .05 * t, .3 + .42 * t)
        d.line(C([o, (o[0] + .16, o[1] - .07 + .05 * t), (o[0] + .3, o[1] + .02 + .06 * t)]), fill=215, width=7, joint="curve")
    d.line([lado(0, 0), (pts[0][0] + 74, pts[0][1] - 60), (pts[0][0] + 40, pts[0][1] - 6), (pts[0][0] + 92, pts[0][1] + 10), (pts[0][0] + 30, pts[0][1] + 30), lado(0, 0)], fill=255, width=7, joint="curve")
    a = np.asarray(im, np.float32)
    s = a.copy()
    for r in (7, 22, 60):
        s += np.asarray(im.filter(ImageFilter.GaussianBlur(r)), np.float32) * .4
    Image.fromarray(np.clip(s, 0, 255).astype(np.uint8)).resize((1024, 512), Image.LANCZOS).save(SAIDA / "neo_dragao.png")


def ruido():
    """256 repetivel: R manchas largas (pocas), G grao fino, B riscos de chuva (colunas), A nao usado."""
    n = 256
    g = np.random.default_rng(7)
    fx, fy = np.meshgrid(np.fft.fftfreq(n), np.fft.fftfreq(n))
    f = np.hypot(fx, fy)
    f[0, 0] = 1
    def fbm(exp, corte):
        w = np.fft.fft2(g.standard_normal((n, n)))
        a = np.real(np.fft.ifft2(w * f ** -exp * (f > corte)))
        o = a.argsort(axis=None).argsort().reshape(n, n) / (n * n - 1) # histograma plano: o limiar vira area
        return o
    chuva = np.zeros((n, n))
    for _ in range(170):
        x, y, c = g.integers(n), g.integers(n), g.integers(14, 46)
        for q in range(c):
            chuva[(y + q) % n, x] = max(chuva[(y + q) % n, x], math.sin(q / c * math.pi) * g.uniform(.5, 1))
    im = np.stack([fbm(2.6, .003), fbm(.9, .02), chuva], -1)
    Image.fromarray((im * 255).astype(np.uint8)).save(SAIDA / "neo_ruido.png")


letreiros(); dragao(); ruido()
