"""Junta as camadas do logo (logo.py) com as chamas desenhadas aqui. python logo_montar.py <pasta>"""
import sys, os, math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops
D = sys.argv[1]; AQUI = os.path.dirname(os.path.abspath(__file__))
pneu, placa = (Image.open(os.path.join(D, n + ".png")).convert("RGBA") for n in ("pneu", "placa"))
W, H = placa.size; S = 2

def lingua(p0, ang, comp, larg, curva, onda=.0, fase=0):
    """espinha curva que afina ate a ponta: lista de (x, y, meia largura)"""
    x, y = p0; out = []; n = 46
    for i in range(n + 1):
        t = i / n
        a = ang + curva * t * t + onda * math.sin(t * 5.5 + fase)
        x += math.cos(a) * comp / n; y -= math.sin(a) * comp / n
        out.append((x, y, larg * (1 - t) ** .8 * (.55 + .45 * math.sin(min(1, t * 2.4 + .25) * math.pi / 2))))
    return out

def camada(linguas, k, corte):
    im = Image.new("L", (W * S, H * S)); d = ImageDraw.Draw(im)
    for l in linguas:
        m = l[:max(3, int(len(l) * corte))]; e, r = [], []
        for i, (x, y, w) in enumerate(m):
            q = m[min(i + 1, len(m) - 1)]; o = m[max(i - 1, 0)]
            dx, dy = q[0] - o[0], q[1] - o[1]; L = math.hypot(dx, dy) or 1
            ww = w * k * (1 - (i / (len(m) - 1)) ** 3)
            e.append(((x - dy / L * ww) * S, (y + dx / L * ww) * S)); r.append(((x + dy / L * ww) * S, (y - dx / L * ww) * S))
        d.polygon(e + r[::-1], fill=255); x, y, w = m[0]; d.ellipse([(x - w * k) * S, (y - w * k) * S, (x + w * k) * S, (y + w * k) * S], fill=255)
    return im.resize((W, H), Image.LANCZOS)

def fogo(linguas, faiscas, semente):
    out = Image.new("RGBA", (W, H))
    base = camada(linguas, 1.0, 1)
    halo = Image.new("RGBA", (W, H), (255, 110, 10, 0)); halo.putalpha(base.filter(ImageFilter.GaussianBlur(20)).point(lambda v: int(v * .7))); out.alpha_composite(halo)
    for k, corte, cor, b in ((1.0, 1, (214, 38, 4), .8), (.76, .9, (250, 92, 8), 1.6), (.52, .78, (255, 158, 22), 2.4), (.3, .62, (255, 220, 84), 3), (.14, .45, (255, 250, 200), 3)):
        c = Image.new("RGBA", (W, H), cor + (0,)); c.putalpha(camada(linguas, k, corte).filter(ImageFilter.GaussianBlur(b))); out.alpha_composite(c)
    rnd = random.Random(semente); f = Image.new("RGBA", (W, H)); d = ImageDraw.Draw(f)
    for x0, y0, x1, y1, n in faiscas:
        for _ in range(n):
            x, y, r = rnd.uniform(x0, x1), rnd.uniform(y0, y1), rnd.uniform(1, 3.4); d.ellipse([x - r * 1.6, y - r, x + r * 1.6, y + r], fill=(255, rnd.randint(130, 220), 50, 255))
    g = f.filter(ImageFilter.GaussianBlur(5)); out.alpha_composite(g); out.alpha_composite(f); return out

r = math.radians
tras = [ # sai de tras da placa: grande para a direita, menor embaixo a esquerda
    lingua((900, 170), r(24), 330, 46, r(26), .25, 0), lingua((1000, 170), r(14), 400, 52, r(52), .28, 1), lingua((1120, 180), r(10), 330, 46, r(66), .25, 2),
    lingua((1210, 200), r(16), 250, 40, r(60), .3, .5), lingua((820, 160), r(40), 190, 30, r(-26), .3, 1), lingua((950, 150), r(48), 170, 26, r(-30), .3, 2.2),
    lingua((1290, 260), r(38), 190, 30, r(44), .3, 1.4), lingua((1060, 130), r(42), 190, 24, r(-20), .35, .2),
    lingua((640, 655), r(186), 300, 34, r(-14), .3, .4), lingua((560, 640), r(176), 250, 28, r(22), .32, 1.7), lingua((720, 660), r(192), 270, 26, r(-26), .3, 2.6), lingua((860, 665), r(-14), 170, 24, r(40), .3, .6)]
frente = [] # labaredas curtas sobre as asas, saindo da placa
for lx, s in ((335, -1), (1165, 1)):
    for i, (y, c, a) in enumerate(((452, 120, 20), (430, 92, 40), (470, 84, 4))):
        g = r(a) if s > 0 else r(180 - a)
        frente.append(lingua((lx, y), g, c, 17, r(18) * s, .35 * s, i))
quente = Image.new("RGBA", (W, H), (255, 120, 20, 0)) # luz do fogo no pneu
m = Image.new("L", (W, H)); ImageDraw.Draw(m).ellipse([760, 20, 1160, 260], fill=120); ImageDraw.Draw(m).ellipse([420, 560, 860, 760], fill=90)
quente.putalpha(ImageChops.multiply(m.filter(ImageFilter.GaussianBlur(50)), pneu.getchannel("A")))
fim = Image.new("RGBA", (W, H))
F = fogo(tras, [(980, 20, 1440, 200, 26), (380, 640, 700, 740, 10)], 3)
brilho = Image.new("RGBA", (W, H), (255, 170, 60, 0)); u = ImageChops.lighter(pneu.getchannel("A"), placa.getchannel("A")).filter(ImageFilter.GaussianBlur(22)); brilho.putalpha(u.point(lambda v: int(v * .32)))
for c in (brilho, pneu, quente, F): fim.alpha_composite(c)
a = placa.getchannel("A"); som = Image.new("RGBA", (W, H), (0, 0, 0, 0)); som.putalpha(ImageChops.offset(a, 0, 7).filter(ImageFilter.GaussianBlur(9)).point(lambda v: int(v * .7))); fim.alpha_composite(som)
esc = Image.new("RGBA", (W, H), (10, 11, 15, 0)); esc.putalpha(a.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(.8))); fim.alpha_composite(esc)
fim.alpha_composite(placa); fim.alpha_composite(fogo(frente, [], 1))
bb = fim.getchannel("A").point(lambda v: 255 if v > 3 else 0).getbbox(); fim = fim.crop(bb)
fim.thumbnail((1000, 1000), Image.LANCZOS)
fim.save(os.path.join(AQUI, "..", "..", "jogo", "menu", "logo_inicio.png"), optimize=True); print("logo", bb, fim.size)
f = Image.new("RGBA", fim.size, (222, 178, 134, 255)); f.alpha_composite(fim); f.convert("RGB").save(os.path.join(D, "ver.png"))
