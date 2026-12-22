"""Pecas da loja (jogo/menu/loja/*.png, 2x): icones das abas em cinza e ouro, escudo do passe, ticket, certo, setas e plataforma.
Uso: python arte/loja/pecas.py   (depois: godot --headless --path jogo --import)"""
import math
import os
from PIL import Image, ImageChops, ImageDraw, ImageFilter

SAIDA = os.path.join(os.path.dirname(__file__), "..", "..", "jogo", "menu", "loja")
S = 4  # desenha 4x maior e reduz
CINZA = ("#b4bdc9", "#717c8a")
OURO = ("#ffe08a", "#cf8a26")


def rgb(h, a=255):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (a,)


class Tela:
    def __init__(self, l, a):
        self.t = (l * S, a * S)
        self.im = Image.new("RGBA", self.t, (0, 0, 0, 0))

    def mascara(self, pts=None, linha=0, fechada=True):
        m = Image.new("L", self.t, 0)
        d = ImageDraw.Draw(m)
        p = [(x * S, y * S) for x, y in pts]
        if linha:
            q = p + [p[0], p[1]] if fechada else p
            d.line(q, fill=255, width=int(linha * S), joint="curve")
        else:
            d.polygon(p, fill=255)
        return m

    def pinta(self, m, cima, baixo=None, a=255):
        """Pinta a mascara com um degrade de cima para baixo."""
        baixo = baixo or cima
        cx = m.getbbox()
        if not cx:
            return
        c0, c1 = rgb(cima), rgb(baixo)
        g = Image.new("RGBA", (1, self.t[1]))
        for y in range(self.t[1]):
            k = min(max((y - cx[1]) / max(cx[3] - cx[1], 1), 0), 1)
            g.putpixel((0, y), tuple(round(c0[i] + (c1[i] - c0[i]) * k) for i in range(3)) + (255,))
        g = g.resize(self.t)
        g.putalpha(m.point(lambda v: v * a // 255))
        self.im = Image.alpha_composite(self.im, g)

    def poli(self, pts, cima, baixo=None, a=255):
        self.pinta(self.mascara(pts), cima, baixo, a)

    def salva(self, nome, brilho=None):
        im = self.im
        if brilho:  # luz suave em volta
            m = im.getchannel("A").filter(ImageFilter.GaussianBlur(7 * S)).point(lambda v: v * 0.45)
            g = Image.new("RGBA", self.t, rgb(brilho))
            g.putalpha(m)
            im = Image.alpha_composite(g, im)
        im.resize((self.t[0] // S, self.t[1] // S), Image.LANCZOS).save(os.path.join(SAIDA, nome + ".png"))


def estrela_pts(cx, cy, r, k=0.45):
    return [(cx + math.sin(i * math.pi / 5) * (r if i % 2 == 0 else r * k), cy - math.cos(i * math.pi / 5) * (r if i % 2 == 0 else r * k)) for i in range(10)]


def estrela_facetas(t, cx, cy, r, claro, escuro):
    p = estrela_pts(cx, cy, r)
    for i in range(10):
        t.poli([(cx, cy), p[i], p[(i + 1) % 10]], claro if i % 2 else escuro)
    t.pinta(t.mascara(p, 1.6), claro, claro, 210)


def aba_estrela(nome, cores, brilho=None):
    t = Tela(128, 112)
    t.poli(estrela_pts(64, 60, 45, 0.46), *cores)
    t.salva(nome, brilho)


def aba_spray(nome, cores, brilho=None):
    t = Tela(128, 112)
    x, l = 36, 42
    t.poli([(x, 50), (x + 5, 42), (x + l - 5, 42), (x + l, 50), (x + l, 92), (x, 92)], *cores)
    t.poli([(x + 1, 95), (x + l - 1, 95), (x + l - 5, 102), (x + 5, 102)], cores[1])
    t.poli([(x + 6, 39), (x + 11, 30), (x + l - 11, 30), (x + l - 6, 39)], *cores)
    t.poli([(x + 14, 27), (x + 14, 17), (x + 30, 17), (x + 30, 27)], cores[0])
    for a, b in (((76, 21), (104, 8)), ((78, 26), (108, 26)), ((76, 31), (104, 44))):
        t.pinta(t.mascara([a, b], 3.4, False), *cores)
    t.salva(nome, brilho)


ESCUDO = [(0, -46), (14, -38), (36, -33), (36, 8), (26, 27), (0, 46), (-26, 27), (-36, 8), (-36, -33), (-14, -38)]


def escudo_pts(cx, cy, k):
    return [(cx + x * k, cy + y * k) for x, y in ESCUDO]


def asas(t, cx, cy, k, cores):
    for s in (-1, 1):
        for i, (y, l) in enumerate(((-20, 30), (-4, 24), (11, 17))):
            x0 = 40 if i < 2 else 37
            t.poli([(cx + s * x0 * k, cy + (y + 2) * k), (cx + s * (x0 + l) * k, cy + (y - 9) * k), (cx + s * (x0 + l - 6) * k, cy + (y + 4) * k), (cx + s * (x0 - (i * 2)) * k, cy + (y + 14) * k)], *cores)


def aba_escudo_linha(nome, cores):
    t = Tela(128, 112)
    asas(t, 64, 56, 0.86, cores)
    t.pinta(t.mascara(escudo_pts(64, 56, 0.98), 5.5), *cores)
    t.poli(estrela_pts(64, 56, 19, 0.46), *cores)
    t.salva(nome)


def escudo_ouro(nome, l, a, k, brilho=None):
    t = Tela(l, a)
    cx, cy = l / 2, a / 2
    asas(t, cx, cy, k, ("#ffd873", "#a8691c"))
    t.poli(escudo_pts(cx, cy, k * 1.05), "#ffe59a", "#b06f1c")
    t.poli(escudo_pts(cx, cy, k * 0.96), "#d99a35", "#8a5215")
    t.poli(escudo_pts(cx, cy, k * 0.84), "#ffdf8c", "#c98a2c")
    t.poli(escudo_pts(cx, cy, k * 0.78), "#7a4a16", "#b87a2a")
    estrela_facetas(t, cx, cy, 25 * k, "#ffeeb0", "#d6952f")
    t.salva(nome, brilho)


def ticket():
    t = Tela(96, 96)
    m = Image.new("L", t.t, 0)
    d = ImageDraw.Draw(m)
    def c(x, y, r, v):
        d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=v)
    d.rectangle([10 * S, 26 * S, 86 * S, 70 * S], fill=255)
    for x, y in ((10, 48), (86, 48)):
        c(x, y, 8, 0)
    d.rectangle([28 * S, 38 * S, 56 * S, 58 * S], fill=0)
    for y in range(30, 70, 9):
        d.rectangle([66 * S, y * S, 69 * S, (y + 5) * S], fill=0)
    m = m.rotate(40, Image.BICUBIC)
    t.pinta(m, "#4a2e0c", "#2f1c07")
    t.salva("ticket")


def simples():
    t = Tela(56, 56)
    t.pinta(t.mascara([(9, 30), (21, 42), (47, 14)], 7, False), "#5fe08a", "#35b562")
    t.salva("certo")
    t = Tela(64, 64)
    t.pinta(t.mascara([(30, 14), (12, 32), (30, 50)], 6, False), "#f2f5f8", "#c9d2dc")
    t.pinta(t.mascara([(13, 32), (54, 32)], 6, False), "#dfe5ec")
    t.salva("seta")
    t = Tela(64, 64)
    t.poli([(32, 9), (57, 32), (50, 32), (50, 54), (38, 54), (38, 38), (26, 38), (26, 54), (14, 54), (14, 32), (7, 32)], "#eef2f6", "#b9c3cf")
    t.salva("casa")


def plataforma():
    """Placa de metal em perspectiva, com a luz ciano do carro refletida."""
    L, A = 1240, 330
    t = Tela(L, A)
    topo = [(20, 122), (52, 106), (560, 20), (640, 14), (1190, 88), (1222, 104), (1216, 118), (820, 262), (752, 274), (700, 270), (24, 136)]
    lado = [(20, 122), (24, 136), (700, 270), (752, 274), (820, 262), (1216, 118), (1222, 104), (1222, 118), (1216, 134), (822, 282), (752, 296), (698, 292), (24, 154), (18, 138)]
    # sombra no chao
    m = t.mascara([(x, y + 26) for x, y in topo]).filter(ImageFilter.GaussianBlur(14 * S))
    t.pinta(m, "#000000", a=150)
    t.poli(lado, "#55656f", "#1d272f")
    t.poli(topo, "#1f2c36", "#2b3a44")
    # reflexos dentro da placa
    mt = t.mascara(topo)
    for cx, cy, rx, ry, cor, a in ((620, 190, 330, 60, "#3fa3aa", 62), (560, 235, 150, 22, "#5fd3d6", 48), (980, 160, 120, 28, "#5fd3d6", 34)):
        g = Image.new("L", t.t, 0)
        ImageDraw.Draw(g).ellipse([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], fill=255)
        g = ImageChops.multiply(g.filter(ImageFilter.GaussianBlur(26 * S)), mt)
        t.pinta(g, cor, a=a)
    # fios: borda de cima clara e friso interno
    t.pinta(t.mascara(topo, 2.2), "#6f8792", "#8fa9b3", 190)
    cx, cy = 660, 146
    friso = [(cx + (x - cx) * 0.93, cy + (y - cy) * 0.90) for x, y in topo]
    t.pinta(t.mascara(friso, 1.8), "#4a5c67", "#62808b", 190)
    for x, y in ((74, 122), (752, 252), (1168, 104), (610, 32)):
        g = Image.new("L", t.t, 0)
        ImageDraw.Draw(g).ellipse([(x - 8) * S, (y - 4) * S, (x + 8) * S, (y + 4) * S], outline=255, width=2 * S)
        t.pinta(g, "#6c808b", a=170)
    t.salva("plataforma")


if __name__ == "__main__":
    os.makedirs(SAIDA, exist_ok=True)
    aba_estrela("aba_destaques", CINZA)
    aba_estrela("aba_destaques_on", OURO, "#ffb43c")
    aba_spray("aba_skins", CINZA)
    aba_spray("aba_skins_on", OURO, "#ffb43c")
    aba_escudo_linha("aba_passe", CINZA)
    escudo_ouro("aba_passe_on", 128, 112, 0.80, "#ffb43c")
    escudo_ouro("escudo", 252, 196, 1.62, "#e0962c")
    ticket()
    simples()
    plataforma()
