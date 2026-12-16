"""Desenha texturas/tiro_atlas.png: 20 formas facetadas (4 colunas x 5 linhas, 128 px cada).
Canais: R = miolo marfim (parte que brilha), G = claro/escuro da faceta, A = forma.
Uso: python gerar_atlas.py        (a cor de cada efeito vem do jogo, nao daqui)
"""
import math
import os
import random
from PIL import Image, ImageChops, ImageDraw

CEL, GRADE, SS = 128, 4, 6
L = CEL * SS
AQUI = os.path.dirname(os.path.abspath(__file__))


def px(p):
    """-1..1 (y para cima) -> pixel da celula, com folga para o mipmap."""
    f = 0.92
    return ((p[0] * f * 0.5 + 0.5) * L, (0.5 - p[1] * f * 0.5) * L)


class Celula:
    def __init__(self):
        self.r = Image.new("L", (L, L), 0)
        self.g = Image.new("L", (L, L), 150)
        self.a = Image.new("L", (L, L), 0)

    def poli(self, pts, tom=0.6, forma=True):
        q = [px(p) for p in pts]
        ImageDraw.Draw(self.g).polygon(q, fill=int(255 * max(0, min(1, tom))))
        if forma:
            ImageDraw.Draw(self.a).polygon(q, fill=255)

    def miolo(self, pts, v=1.0):
        ImageDraw.Draw(self.r).polygon([px(p) for p in pts], fill=int(255 * v))

    def facetas(self, pts, centro=(0.0, 0.0), luz=(-0.5, 0.85), base=0.6, forca=0.32):
        """Leque de triangulos ate o centro; cada um com o tom da sua inclinacao."""
        for i in range(len(pts)):
            a, b = pts[i], pts[(i + 1) % len(pts)]
            m = ((a[0] + b[0]) / 2 - centro[0], (a[1] + b[1]) / 2 - centro[1])
            n = math.hypot(*m) or 1.0
            self.poli([a, b, centro], base + forca * (m[0] * luz[0] + m[1] * luz[1]) / n)

    def fim(self):
        t = (CEL, CEL)
        z = Image.new("L", t, 0)
        return Image.merge("RGBA", [c.resize(t, Image.LANCZOS) for c in (self.r, self.g)] + [z, self.a.resize(t, Image.LANCZOS)])


def escala(pts, k, c=(0.0, 0.0)):
    return [(c[0] + (p[0] - c[0]) * k, c[1] + (p[1] - c[1]) * k) for p in pts]


def estrela(pontas, fundo):
    """pontas = [(angulo em graus, raio)]; entre elas o contorno volta a 'fundo'."""
    out = []
    for i, (ang, r) in enumerate(pontas):
        prox = pontas[(i + 1) % len(pontas)][0] + (360 if i == len(pontas) - 1 else 0)
        out.append((math.cos(math.radians(ang)) * r, math.sin(math.radians(ang)) * r))
        m = math.radians((ang + prox) / 2)
        out.append((math.cos(m) * fundo, math.sin(m) * fundo))
    return out


def tufo(semente, lados=10, var=0.22, achata=1.0):
    rnd = random.Random(semente)
    c = Celula()
    fora = []
    for i in range(lados):
        a = math.tau * (i + rnd.uniform(-0.25, 0.25)) / lados
        r = rnd.uniform(0.95 - var * 1.6, 0.98)
        fora.append((math.cos(a) * r, math.sin(a) * r * achata))
    dentro = [(p[0] * rnd.uniform(0.45, 0.62) - 0.07, p[1] * rnd.uniform(0.45, 0.62) + 0.08) for p in fora]
    for i in range(lados):
        j = (i + 1) % lados
        m = ((fora[i][0] + fora[j][0]) / 2, (fora[i][1] + fora[j][1]) / 2)
        k = (-0.5 * m[0] + 0.85 * m[1])
        c.poli([fora[i], fora[j], dentro[j]], 0.52 + 0.30 * k)
        c.poli([fora[i], dentro[j], dentro[i]], 0.60 + 0.30 * k)
    c.facetas(dentro, (-0.07, 0.1), base=0.78, forca=0.12)
    return c


def lado_estrela():  # 0: estrela do seda vista de lado; a boca fica na borda esquerda
    c = Celula()
    p = [(-1.0, 0.0), (-0.62, 0.16), (-0.42, 0.98), (-0.18, 0.24), (1.0, 0.07), (-0.10, -0.22), (-0.30, -0.80), (-0.58, -0.17)]
    c.facetas(p, (-0.3, 0.0), forca=0.2)
    c.miolo([(-0.92, 0.0), (-0.5, 0.10), (-0.40, 0.48), (-0.24, 0.13), (0.45, 0.03), (-0.2, -0.12), (-0.32, -0.40), (-0.5, -0.10)])
    return c


def frente_estrela():  # 1
    c = Celula()
    p = estrela([(8, 0.98), (101, 0.74), (187, 0.90), (262, 0.60)], 0.26)
    c.facetas(p, forca=0.2)
    c.miolo(escala(p, 0.52))
    return c


def lado_leque():  # 2: cinco pontas largas abrindo para a frente
    c = Celula()
    p = [(-1.0, -0.10), (-1.0, 0.10)]
    for i, (a, r) in enumerate([(46, 1.36), (24, 1.72), (1, 1.98), (-23, 1.66), (-47, 1.40)]):
        for da, k in [(9.5, 0.80), (0, 1.0), (-9.5, 0.80)]:
            t = math.radians(a + da)
            p.append((-1.0 + math.cos(t) * r * k, max(-1, min(1, math.sin(t) * r * k))))
        if i < 4:
            t = math.radians(a - 11.5)
            p.append((-1.0 + math.cos(t) * r * 0.48, math.sin(t) * r * 0.48))
    c.facetas(p, (-0.82, 0.0), forca=0.2)
    c.miolo([(-1 + (q[0] + 1) * 0.55, q[1] * 0.50) for q in p])
    return c


def frente_leque():  # 3
    c = Celula()
    p = estrela([(18, 0.96), (88, 0.80), (160, 0.98), (232, 0.82), (305, 0.90)], 0.44)
    c.facetas(p, forca=0.2)
    c.miolo(escala(p, 0.52))
    return c


def lado_cone():  # 4: cone curto do foguete (tambem e a chama do motor)
    c = Celula()
    p = [(-1.0, 0.30), (-0.66, 0.74), (-0.2, 0.62), (0.20, 0.50), (1.0, 0.0), (0.28, -0.42), (-0.2, -0.66), (-0.66, -0.72), (-1.0, -0.30)]
    c.facetas(p, (-0.45, 0.0), forca=0.2)
    c.miolo([(-1.0, 0.16), (-0.62, 0.38), (0.0, 0.22), (0.5, 0.0), (0.0, -0.20), (-0.62, -0.36), (-1.0, -0.16)])
    return c


def frente_cone():  # 5
    c = Celula()
    p = [(math.cos(math.tau * i / 7 + 0.2) * r, math.sin(math.tau * i / 7 + 0.2) * r) for i, r in enumerate([0.95, 0.80, 0.97, 0.82, 0.92, 0.78, 0.9])]
    c.facetas(p, forca=0.2)
    c.miolo(escala(p, 0.5))
    return c


def leque_po(achata):  # 8 e 9: po saindo da superficie (base embaixo)
    rnd = random.Random(int(achata * 100))
    c = Celula()
    base = (0.0, -0.92)
    arco = []
    n = 9
    for i in range(n):
        a = math.radians(168 - 156 * i / (n - 1))
        r = rnd.uniform(0.78, 1.0) if i % 2 else rnd.uniform(0.62, 0.80)
        arco.append((math.cos(a) * r * 0.98, -0.9 + math.sin(a) * r * 1.85 * achata))
    meio = [(p[0] * 0.55, base[1] + (p[1] - base[1]) * 0.58) for p in arco]
    for i in range(n - 1):
        k = 0.12 if i % 2 else -0.06
        c.poli([arco[i], arco[i + 1], meio[i + 1]], 0.70 + k - i * 0.03)
        c.poli([arco[i], meio[i + 1], meio[i]], 0.62 - k - i * 0.02)
        c.poli([meio[i], meio[i + 1], base], 0.52 + k - i * 0.02)
    return c


def simples(pts, centro, base=0.62, forca=0.34, miolo=0.0):
    c = Celula()
    c.facetas(pts, centro, base=base, forca=forca)
    if miolo:
        c.miolo(escala(pts, miolo, centro))
    return c


def lobulo():  # 15: labareda da explosao
    c = tufo(41, 9, 0.16)
    c.miolo(escala([(math.cos(math.tau * i / 8) * r, math.sin(math.tau * i / 8) * r) for i, r in enumerate([0.9, 0.7, 0.95, 0.72, 0.85, 0.7, 0.92, 0.75])], 0.46, (-0.05, -0.12)))
    return c


def fio(semente):  # 16 e 17: fita fina e torta de fumaca, subindo
    rnd = random.Random(semente)
    c = Celula()
    n = 9
    eixo = [(0.34 * math.sin(i * 0.95 + semente) * (0.25 + 0.75 * i / n), -0.96 + 1.92 * i / n) for i in range(n + 1)]
    larg = [0.05 + 0.24 * math.sin(math.pi * (i / n) ** 0.8) + rnd.uniform(0, 0.05) for i in range(n + 1)]
    larg[-1] = 0.0
    for i in range(n):
        (x0, y0), (x1, y1), a, b = eixo[i], eixo[i + 1], larg[i], larg[i + 1]
        c.poli([(x0 - a, y0), (x0, y0), (x1, y1), (x1 - b, y1)], 0.80)
        c.poli([(x0, y0), (x0 + a, y0), (x1 + b, y1), (x1, y1)], 0.50)
    return c


def nuvem(semente):  # 18 e 19: varios gomos facetados; os de fora mais ralos
    rnd = random.Random(semente)
    c = Celula()
    gomos = []
    for i in range(7):
        a = math.tau * i / 7 + rnd.uniform(-0.3, 0.3)
        gomos.append((math.cos(a) * 0.52, math.sin(a) * 0.46, rnd.uniform(0.34, 0.46), 150))
    gomos += [(-0.16, -0.12, 0.46, 215), (0.2, 0.0, 0.46, 230), (-0.05, 0.2, 0.48, 255)]
    for gx, gy, r, opaco in gomos:
        pts = []
        for i in range(8):
            a = math.tau * (i + rnd.uniform(-0.2, 0.2)) / 8
            k = r * rnd.uniform(0.85, 1.08)
            pts.append((gx + math.cos(a) * k, gy + math.sin(a) * k))
        c.facetas(pts, (gx - 0.05, gy + 0.08), base=0.62 + 0.14 * gy, forca=0.20)
        novo = Image.new("L", (L, L), 0)
        ImageDraw.Draw(novo).polygon([px(q) for q in pts], fill=opaco)
        gomo = novo if gx == gomos[0][0] and gy == gomos[0][1] else ImageChops.lighter(alfa, novo)
        alfa = gomo
    c.a = alfa
    return c


CELULAS = [
    lado_estrela(), frente_estrela(), lado_leque(), frente_leque(),
    lado_cone(), frente_cone(), tufo(7), tufo(23, 9, 0.26),
    leque_po(0.72), leque_po(1.0),
    simples([(-0.75, -0.55), (-0.45, 0.62), (0.30, 0.90), (0.85, 0.05), (0.25, -0.80)], (0.05, 0.12)),  # 10 lasca
    simples([(0.0, 0.98), (0.52, -0.45), (0.0, -0.95), (-0.52, -0.45)], (0.0, -0.1), forca=0.4),  # 11 folha
    simples([(0.0, 0.98), (0.30, 0.45), (0.14, -0.98), (-0.14, -0.98), (-0.30, 0.45)], (0.0, 0.4), forca=0.2, miolo=0.55),  # 12 faisca
    simples([(math.cos(math.tau * i / 6) * 0.9, math.sin(math.tau * i / 6) * 0.9) for i in range(6)], (0.0, 0.1), base=0.75, forca=0.25),  # 13 grao
    None,  # 14 brilho
    lobulo(),
]
b = Celula()
_p = estrela([(20, 0.96), (84, 0.70), (150, 0.90), (214, 0.72), (278, 0.95), (330, 0.66)], 0.42)
b.facetas(_p, forca=0.15, base=0.8)
b.miolo(escala(_p, 0.72))
CELULAS[14] = b

CELULAS += [fio(3), fio(8), nuvem(5), nuvem(12)]
img = Image.new("RGBA", (CEL * GRADE, CEL * len(CELULAS) // GRADE))
for i, c in enumerate(CELULAS):
    img.paste(c.fim(), (i % GRADE * CEL, i // GRADE * CEL))
saida = os.path.join(AQUI, "..", "texturas", "tiro_atlas.png")
img.save(saida, optimize=True)
print(os.path.normpath(saida), os.path.getsize(saida), "bytes")
