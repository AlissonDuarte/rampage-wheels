"""Pecas do painel final (jogo/menu/fim): fundo do podio em JPG, trofeus ouro/prata/bronze, brilho e papel picado.
Uso, na raiz do repo: python arte/fim_partida/pecas.py"""
from PIL import Image, ImageDraw, ImageFilter
import math
SAIDA = "jogo/menu/fim/"
Image.open("arte/fim_partida/fundo_podio.png").convert("RGB").save(SAIDA + "fundo_podio.jpg", quality=93, subsampling=0)

E = 12  # supersampling
def degrade(tam, cores):
    g = Image.new("RGB", (1, tam))
    for y in range(tam):
        t = y / (tam - 1) * (len(cores) - 1); i = min(int(t), len(cores) - 2); f = t - i
        g.putpixel((0, y), tuple(round(a + (b - a) * f) for a, b in zip(cores[i], cores[i + 1])))
    return g.resize((tam, tam))
def hexa(h): return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
def trofeu(nome, claro, meio, escuro):
    n = 64 * E
    m = Image.new("L", (n, n), 0); d = ImageDraw.Draw(m)
    p = lambda *v: [x * E for x in v]
    for x0, x1 in ((7, 27), (37, 57)):  # alcas
        d.ellipse(p(x0, 10, x1, 32), outline=255, width=4 * E)
    # taca
    borda = [(15 * E, 7 * E), (49 * E, 7 * E)]
    borda += [((32 + 17 * math.cos(a) * (1 - .12 * math.sin(a))) * E, (18 + 21 * math.sin(a)) * E) for a in [math.pi * k / 40 for k in range(41)]]
    d.polygon(borda, fill=255)
    d.rectangle(p(29, 36, 35, 48), fill=255)
    d.polygon(p(24, 47, 40, 47, 43, 52, 21, 52), fill=255)
    d.rounded_rectangle(p(17, 52, 47, 59), 2 * E, fill=255)
    cor = degrade(n, [hexa(claro), hexa(meio), hexa(escuro)]).convert("RGBA")
    dc = ImageDraw.Draw(cor)
    dc.rectangle(p(15, 7, 49, 10), fill=hexa(claro) + (255,))
    brilho = Image.new("RGBA", (n, n), (0, 0, 0, 0)); db = ImageDraw.Draw(brilho)
    db.polygon(p(20, 12, 25, 12, 28, 33, 24, 29), fill=(255, 255, 255, 150))
    db.rectangle(p(19, 53, 45, 54), fill=(255, 255, 255, 110))
    cor.alpha_composite(brilho.filter(ImageFilter.GaussianBlur(E * .5)))
    contorno = m.filter(ImageFilter.GaussianBlur(E * 1.1)).point(lambda v: 255 if v > 12 else 0)
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    im.paste((14, 12, 12, 255), mask=contorno); im.paste(cor, mask=m)
    im.resize((64, 64), Image.LANCZOS).save(SAIDA + f"trofeu_{nome}.png")
trofeu("ouro", "fff0a8", "f5b62e", "a8660c")
trofeu("prata", "ffffff", "b9c4cf", "687480")
trofeu("bronze", "ffd0a4", "d07c42", "7c3c16")
n = 64
b = Image.new("RGBA", (n, n))
for y in range(n):
    for x in range(n):
        r = math.hypot(x - 31.5, y - 31.5) / 31.5
        b.putpixel((x, y), (255, 255, 255, round(255 * max(0, 1 - r) ** 2)))
b.save(SAIDA + "brilho.png")
Image.new("RGBA", (12, 7), (255, 255, 255, 255)).save(SAIDA + "papel.png")
