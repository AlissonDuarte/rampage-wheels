"""Placas e icones da tela inicial: SVG desenhado aqui -> PNG 2x com o Chrome sem janela.
Uso: python arte/tela_inicial/pecas.py [--garagem | nomes...]
Grava jogo/menu/ui/<peca>.png. Cada PNG tem PAD de folga em volta (sombra e brilho); a tela posiciona descontando isso."""
import math, os, subprocess, sys, base64
import numpy as np
from PIL import Image

AQUI = os.path.dirname(os.path.abspath(__file__))
JOGO = os.path.normpath(os.path.join(AQUI, "..", "..", "jogo"))
SAIDA = os.path.join(JOGO, "menu", "ui")
TMP = os.path.join(os.environ.get("TEMP", "/tmp"), "tela_inicial_pecas")
PAD = 24
ESC = 2
CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"

_id = 0
def novo():
    global _id
    _id += 1
    return "g%d" % _id

def rp(pts, r):
    """caminho fechado com cantos levemente arredondados"""
    n, s = len(pts), ""
    for i in range(n):
        a, b, c = pts[i - 1], pts[i], pts[(i + 1) % n]
        def anda(p, q):
            d = math.dist(p, q) or 1
            k = min(r, d * 0.45) / d
            return (p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k)
        e, f = anda(b, a), anda(b, c)
        s += "%s%.2f %.2f Q%.2f %.2f %.2f %.2f" % ("M" if i == 0 else "L", *e, *b, *f)
    return s + "Z"

def dentro(pts, d):
    """recua o poligono convexo (sentido horario na tela) d para dentro, por aresta"""
    n, linhas = len(pts), []
    for i in range(n):
        (x1, y1), (x2, y2) = pts[i], pts[(i + 1) % n]
        L = math.hypot(x2 - x1, y2 - y1)
        nx, ny = -(y2 - y1) / L, (x2 - x1) / L
        linhas.append((x1 + nx * d, y1 + ny * d, x2 - x1, y2 - y1))
    out = []
    for i in range(n):
        x1, y1, a, b = linhas[i - 1]
        x2, y2, c, e = linhas[i]
        det = a * e - b * c
        t = ((x2 - x1) * e - (y2 - y1) * c) / det
        out.append((x1 + a * t, y1 + b * t))
    return out

def placa(w, h, corte=12, lean=0, cantos="1111"):
    """retangulo chanfrado; lean = quanto o topo anda para a direita"""
    sx = lambda y: lean * (1 - y / h)
    W = w - lean
    p = []
    c = corte
    k = c * lean / h
    if cantos[0] == "1": p += [(sx(c), c), (sx(0) + c, 0)]
    else: p += [(sx(0), 0)]
    if cantos[1] == "1": p += [(W + sx(0) - c, 0), (W + sx(c), c)]
    else: p += [(W + sx(0), 0)]
    if cantos[2] == "1": p += [(W + sx(h - c), h - c), (W - c, h)]
    else: p += [(W, h)]
    if cantos[3] == "1": p += [(c, h), (sx(h - c), h - c)]
    else: p += [(0, h)]
    return p

def grad(cores, horiz=False):
    i = novo()
    st = "".join('<stop offset="%s" stop-color="%s" stop-opacity="%s"/>' % (o, c, a) for o, c, a in [(x + (1,))[:3] for x in cores])
    v = 'x1="0" y1="0" x2="1" y2="0"' if horiz else 'x1="0" y1="0" x2="0" y2="1"'
    return i, '<defs><linearGradient id="%s" %s>%s</linearGradient></defs>' % (i, v, st)

def P(d, fill="none", extra=""):
    return '<path d="%s" fill="%s" %s/>' % (d, fill, extra)

def G(pts, r, cores, extra="", horiz=False):
    i, df = grad(cores, horiz)
    return df + P(rp(pts, r), "url(#%s)" % i, extra)

def GS(pts, r, cores, larg, extra=""):
    i, df = grad(cores)
    return df + P(rp(pts, r), "none", 'stroke="url(#%s)" stroke-width="%s" stroke-linejoin="round" %s' % (i, larg, extra))

def sombra(pts, r, dy=5, b=6, a=.55):
    return P(rp([(x, y + dy) for x, y in pts], r), "#000", 'opacity="%s" filter="url(#b%d)"' % (a, b))

def carbono(pts, r, op=.5):
    return P(rp(pts, r), "url(#carb)", 'opacity="%s"' % op)

ACO = [(0, "#c3cedb"), (.18, "#8794a5"), (.5, "#5b6878"), (.82, "#46515f"), (1, "#7f8c9c")]
VIDRO = [(0, "#33465c"), (.5, "#22303f"), (1, "#172230")]

def chapa(w, h, corte, lean, face=VIDRO, moldura=ACO, esp=2.4, r=3, aro="#9fb6cf", aro_a=.45, carb=.35, brilho=True):
    """placa padrao: sombra, contorno escuro, moldura de aco, face em degrade, aro interno claro e labio inferior"""
    p = placa(w, h, corte, lean)
    s = sombra(p, r)
    s += P(rp(dentro(p, -1.4), r + 1), "#0a0f16")
    s += G(p, r, moldura)
    q = dentro(p, esp)
    s += P(rp(q, r), "#0b121b")
    q = dentro(p, esp + 1.3)
    s += G(q, r, face)
    s += carbono(q, r, carb)
    if brilho:
        i, df = grad([(0, "#fff", .13), (.5, "#fff", .02), (1, "#fff", 0)])
        s += df + P(rp(q, r), "url(#%s)" % i)
    a = dentro(p, esp + 2)
    s += GS(a, r, [(0, aro, aro_a), (.35, aro, aro_a * .25), (.8, aro, aro_a * .12), (1, "#000", .55)], 1.3)
    return s

def garra(w, h, corte, lean, lado, comp=78):
    """cantoneiras de aco sobre a moldura dos cartoes grandes (topo e base)"""
    s = ""
    p = placa(w, h, corte, lean)
    fora, den = dentro(p, -3.2), dentro(p, 5)
    # indices: 0,1 = canto sup esq; 2,3 = sup dir; 4,5 = inf dir; 6,7 = inf esq
    def mist(a, b, d):
        L = math.dist(a, b); return (a[0] + (b[0] - a[0]) * d / L, a[1] + (b[1] - a[1]) * d / L)
    for a, b, ant, dep in ((0, 1, 7, 2), (2, 3, 1, 4), (4, 5, 3, 6), (6, 7, 5, 0)):
        v = 30 if h > 120 else 24
        hz_ant = abs(p[ant][1] - p[a][1]) < 1
        d1, d2 = (comp, v) if hz_ant else (v, comp)
        pol = [mist(fora[a], fora[ant], d1), fora[a], fora[b], mist(fora[b], fora[dep], d2),
               mist(den[b], den[dep], d2 - 8), den[b], den[a], mist(den[a], den[ant], d1 - 8)]
        s += P(rp(pol, 1.6), "#0a0f16", 'stroke="#0a0f16" stroke-width="2.2" stroke-linejoin="round"')
        cor = [(0, "#dfe6ee"), (.35, "#9eabba"), (.7, "#76838f"), (1, "#a9b5c1")] if a in (0, 2) else [(0, "#9aa7b5"), (.6, "#66727f"), (1, "#454f5b")]
        s += G(pol, 1.6, cor)
        s += P(rp(pol, 1.6), "none", 'stroke="#fff" stroke-opacity=".38" stroke-width=".8"')
    return s

def aceso(w, h, corte, lean, rec, cor, claro, face, carb=.35, moldura=ACO):
    """cartao aceso (azul/verde): moldura de aco com cantoneiras, fio de luz e brilho para dentro"""
    p = placa(w, h, corte, lean)
    c = novo()
    s = P(rp(dentro(p, -2), 5), cor, 'opacity=".55" filter="url(#b9)"')
    s += sombra(p, 4, 6, 6, .5)
    s += P(rp(dentro(p, -1.6), 4), "#0a0f16") + G(p, 3, moldura)
    s += P(rp(dentro(p, 4), 3), "#071018")
    q = dentro(p, rec)
    s += face(q, c)
    s += '<defs><clipPath id="%s"><path d="%s"/></clipPath></defs>' % (c, rp(q, 3))
    s += carbono(q, 3, carb)
    s += '<g clip-path="url(#%s)">' % c
    s += P(rp(q, 3), "none", 'stroke="%s" stroke-width="16" opacity=".5" filter="url(#b6)"' % cor)
    s += P(rp(q, 3), "none", 'stroke="%s" stroke-width="6" opacity=".7" filter="url(#b2)"' % cor)
    s += '</g>'
    s += P(rp(q, 3), "none", 'stroke="%s" stroke-width="2.2"' % claro)
    # reflexos quentes no meio do fio de cima e de baixo
    for (x1, y1), (x2, y2) in ((q[1], q[2]), (q[5], q[4])):
        i, df = grad([(0, "#fff", 0), (.5, "#fff", .95), (1, "#fff", 0)], True)
        m0, m1 = x1 + (x2 - x1) * .2, x1 + (x2 - x1) * .8
        s += df + '<rect x="%.1f" y="%.1f" width="%.1f" height="2" fill="url(#%s)"/>' % (m0, y1 - 1, m1 - m0, i)
    return s + garra(w, h, corte, lean, 0)

# ------------------------------------------------------------------ icones
def cadeado(x, y, t, cor="#b9c6d6", op=1):
    k = t / 20
    return ('<g transform="translate(%s %s) scale(%s)" opacity="%s"><path d="M5.2 9.5V6.6a4.8 4.8 0 0 1 9.6 0V9.5" fill="none" stroke="#0a0f16" stroke-width="5"/>'
            '<rect x="1.6" y="8.2" width="16.8" height="12.6" rx="2.6" fill="#0a0f16"/>'
            '<path d="M5.2 9.5V6.6a4.8 4.8 0 0 1 9.6 0V9.5" fill="none" stroke="%s" stroke-width="2.6"/>'
            '<rect x="2.8" y="9.4" width="14.4" height="10.2" rx="1.8" fill="%s"/><circle cx="10" cy="13.6" r="1.7" fill="#17212d"/><path d="M9.2 14h1.6v3.2H9.2z" fill="#17212d"/></g>') % (x, y, k, op, cor, cor)

def estrela(cx, cy, r):
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * .47
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    s = P(rp(pts, 3.5), "#ffb01f", 'opacity=".65" filter="url(#b6)"')
    s += P(rp(pts, 2.6), "#5a2c02", 'stroke="#5a2c02" stroke-width="7" stroke-linejoin="round"')
    s += P(rp(pts, 2.6), "#ffdf7a", 'stroke="#f0a11c" stroke-width="3.4" stroke-linejoin="round"')
    luz = {0: ("#fff3b8", "#f9b92b"), 1: ("#ffc63d", "#e98d10"), 2: ("#ffd75e", "#d97808"), 3: ("#f4a51d", "#c96a05"), 4: ("#ffc136", "#bd5f04")}
    for i in range(5):
        a, b, c = pts[i * 2], pts[i * 2 - 1], pts[(i * 2 + 1) % 10]
        s += '<path d="M%.1f %.1fL%.1f %.1fL%.1f %.1fZ" fill="%s"/>' % (*a, *b, cx, cy, luz[i][0])
        s += '<path d="M%.1f %.1fL%.1f %.1fL%.1f %.1fZ" fill="%s"/>' % (*a, *c, cx, cy, luz[i][1])
    return s

def capacete(cx, cy, t, base, claro, escuro, faixa, gola=None):
    """capacete de piloto de frente, um pouco virado"""
    k = t / 100
    i1, d1 = grad([(0, claro), (.45, base), (1, escuro)])
    i2, d2 = grad([(0, "#3d5166"), (.35, "#101922"), (1, "#05080c")])
    s = d1 + d2 + '<g transform="translate(%s %s) scale(%s)">' % (cx, cy, k)
    if gola:
        s += '<path d="M-52 74Q-40 44 -16 40H16Q40 44 52 74Z" fill="%s" stroke="#0a0f16" stroke-width="4"/><path d="M-14 41L0 60L14 41" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="4"/>' % gola
    casco = "M-43 -4C-45 -34 -24 -52 2 -52C30 -52 46 -32 44 -2C43 18 40 32 28 42C18 50 -16 50 -27 42C-38 33 -42 16 -43 -4Z"
    s += '<path d="%s" fill="url(#%s)" stroke="#0a0f16" stroke-width="5" stroke-linejoin="round"/>' % (casco, i1)
    c = novo()
    s += '<defs><clipPath id="%s"><path d="%s"/></clipPath></defs><g clip-path="url(#%s)">' % (c, casco, c)
    s += '<path d="M-13 -56L-9 -18H9L15 -56Z" fill="%s"/><path d="M-10 26L-8 52H8L10 26Z" fill="%s"/>' % (faixa, faixa)
    s += '<ellipse cx="-20" cy="-36" rx="15" ry="7" fill="#fff" opacity=".55" transform="rotate(-32 -20 -36)"/>'
    s += '<path d="M34 -40Q50 0 26 48L60 50V-50Z" fill="#000" opacity=".22"/></g>'
    s += '<path d="M-37 -14Q0 -24 38 -13Q40 6 33 16Q0 24 -31 16Q-38 4 -37 -14Z" fill="url(#%s)" stroke="#0a0f16" stroke-width="4" stroke-linejoin="round"/>' % i2
    s += '<path d="M-31 -11Q-10 -17 6 -17L-4 -4Q-18 -4 -31 1Z" fill="#a9d4f2" opacity=".6"/>'
    s += '<path d="M-14 31H14M-11 37H11" stroke="#0a0f16" stroke-width="3" stroke-linecap="round" opacity=".7"/></g>'
    return s

def pessoas(x, y, k, i):
    b = 'fill="url(#%s)" stroke="#0a0f16" stroke-width="2.4" paint-order="stroke"' % i
    corpo = "M%s %sq0 -13 12 -13t12 13v5q0 2.4 -2.4 2.4h-19.2q-2.4 0 -2.4 -2.4z"
    s = '<g transform="translate(%s %s) scale(%s)">' % (x, y, k)
    for px in (0, 26):
        s += '<circle cx="%s" cy="9" r="6.2" %s/><path d="%s" %s/>' % (px + 12, b, corpo % (px, 30), b)
    s += '<circle cx="25" cy="8" r="8" %s/><path d="M10 34q0 -16 15 -16t15 16v4q0 2.6 -2.6 2.6h-24.8q-2.6 0 -2.6 -2.6z" %s/></g>' % (b, b)
    return s

def engrenagem(cx, cy, r, fill):
    n, pts = 8, []
    for i in range(n):
        for da, rr in ((-.24, .76), (-.15, 1), (.15, 1), (.24, .76)):
            a = i * 2 * math.pi / n + da * 1.25
            pts.append((cx + r * rr * math.cos(a), cy + r * rr * math.sin(a)))
    c = "M%.1f %.1fm%.1f 0a%.1f %.1f 0 1 0 %.1f 0a%.1f %.1f 0 1 0 %.1f 0Z" % (cx, cy, -r * .36, r * .36, r * .36, r * .72, r * .36, r * .36, -r * .72)
    return '<path d="%s%s" fill="%s" fill-rule="evenodd"/>' % (rp(pts, 1.2), c, fill)

# ------------------------------------------------------------------ pecas
def aco_icone():
    return grad([(0, "#f7fbff"), (1, "#a9bacd")])

def barra():
    w, h = 1600, 60
    s = '<rect x="-24" y="0" width="1648" height="62" fill="#000" opacity=".45" filter="url(#b6)"/>'
    i, d = grad([(0, "#263342"), (.55, "#1f2a37"), (1, "#2a3746")])
    s += d + '<rect x="-24" y="-24" width="1648" height="84" fill="url(#%s)"/><rect x="-24" y="-24" width="1648" height="84" fill="url(#carb)" opacity=".55"/>' % i
    s += '<rect x="-24" y="57.4" width="1648" height="1.4" fill="#0a0f16"/><rect x="-24" y="58.8" width="1648" height="1.8" fill="#6d7f93"/><rect x="-24" y="60.6" width="1648" height="1.4" fill="#0a0f16"/>'
    return w, h, s

def aba():
    w, h = 96, 60
    i, d = grad([(0, "#ffb62e", 0), (.45, "#ffb62e", .10), (1, "#ffb62e", .62)])
    s = d + '<rect x="0" y="0" width="96" height="58" fill="url(#%s)"/>' % i
    s += '<rect x="-2" y="55" width="100" height="6" fill="#ffb01f" opacity=".7" filter="url(#b2)"/><rect x="0" y="56.4" width="96" height="3.6" fill="#ffc13a"/><rect x="0" y="56.4" width="96" height="1.3" fill="#fff0b8"/>'
    return w, h, s

def perfil():
    w, h = 290, 96
    p = [(44, 16), (278, 16), (288, 30), (270, 72), (262, 78), (44, 78)]
    s = sombra(p, 4, 4, 6, .6) + P(rp(dentro(p, -1.4), 4), "#0a0f16") + G(p, 3, ACO)
    q = dentro(p, 1.8)
    s += G(q, 3, [(0, "#34485e"), (1, "#223041")]) + carbono(q, 3, .5)
    s += GS(dentro(p, 2.6), 3, [(0, "#cfe2f5", .45), (.4, "#cfe2f5", .08), (1, "#000", .4)], 1.2)
    # trilho de nivel (vazio: ainda nao existe)
    t = placa(92, 11, 3, 3)
    t = [(x + 136, y + 53) for x, y in t]
    s += P(rp(t, 2), "#0b121b", 'stroke="#5d7086" stroke-width="1.2"')
    # emblema com cadeado
    hx = [(251 + 17 * math.sin(a * math.pi / 3), 46 - 19 * math.cos(a * math.pi / 3)) for a in range(6)]
    s += P(rp(dentro(hx, -1.6), 3), "#0a0f16") + G(hx, 2, [(0, "#e9b48c"), (.5, "#a8663c"), (1, "#6e3c20")]) + G(dentro(hx, 3), 2, [(0, "#4b2b1c"), (1, "#6f412a")])
    s += cadeado(243.5, 37, 15, "#f0c39c")
    return w, h, s

def pilula(tipo, trancada=True):
    w, h = 74 if tipo != "gema" else 98, 34
    p = [(x + 12, y) for x, y in placa(w - 12, h, 3, 5)]
    s = P(rp(p, 3), "#0f1822", 'stroke="#54677c" stroke-width="1.3"') + carbono(p, 3, .3)
    if trancada:
        s += cadeado(43, 9, 14.5, "#8fa2b8")
    if tipo == "gema":
        g = [(4, 11), (12, 1.5), (27, 1.5), (35, 11), (19.5, 32)]
        s += P(rp(g, 1.5), "#072a44", 'stroke="#072a44" stroke-width="3.6" stroke-linejoin="round"')
        for t, c in ((((4, 11), (12, 1.5), (13, 11)), "#8fe3ff"), (((12, 1.5), (27, 1.5), (19.5, 8)), "#e2faff"), (((12, 1.5), (19.5, 8), (13, 11)), "#b9f1ff"), (((27, 1.5), (19.5, 8), (26, 11)), "#7fd6fb"), (((13, 11), (19.5, 8), (26, 11)), "#c9f6ff"),
                     (((27, 1.5), (35, 11), (26, 11)), "#4fb9ee"), (((4, 11), (13, 11), (19.5, 32)), "#38a8ea"), (((13, 11), (26, 11), (19.5, 32)), "#64c9fa"), (((26, 11), (35, 11), (19.5, 32)), "#1b78c4")):
            s += '<path d="M%s %sL%s %sL%s %sZ" fill="%s" stroke="%s" stroke-width=".5"/>' % (*t[0], *t[1], *t[2], c, c)
        q = [(x + 67, y + 4.5) for x, y in placa(25, 25, 2, 3)]
        s += P(rp(dentro(q, -1), 3), "#06210f") + G(q, 3, [(0, "#4fd06a"), (1, "#157a33")]) + P(rp(dentro(q, 1), 2.5), "none", 'stroke="#c8ffd0" stroke-opacity=".5" stroke-width="1"')
        s += '<path d="M79.5 10.5V23.5M73 17H86" stroke="#fff" stroke-width="3.4" stroke-linecap="round"/>'
    else:
        img = "trofeu" if tipo == "trofeu" else "moeda"
        d = base64.b64encode(open(os.path.join(JOGO, "menu", img + ".png"), "rb").read()).decode()
        s += '<image x="0" y="-2" width="37" height="37" href="data:image/png;base64,%s" filter="url(#cont)"/>' % d
    return w, h, s

def quadrado(tipo, ativo):
    w, h = 44, 42
    s = chapa(w, h, 4, 5, [(0, "#41566d"), (1, "#26343f" if not ativo else "#2b3d50")], esp=1.5, r=4, carb=.25)
    i, d = aco_icone()
    f = "url(#%s)" % i
    if tipo == "opcoes":
        ic = engrenagem(22, 21, 12.5, f)
    elif tipo == "correio":
        ic = '<path d="M11 13.5h22v16h-22z" fill="%s" stroke="%s" stroke-width="2" stroke-linejoin="round"/><path d="M11 14L22 23.5L33 14" fill="none" stroke="#24323f" stroke-width="2.4" stroke-linejoin="round"/>' % (f, f)
    else:
        ic = ('<circle cx="27" cy="15.5" r="4.6" fill="%s"/><path d="M24 30h11.4v-2.4q0 -6 -7.4 -6.2z" fill="%s"/><circle cx="18" cy="15" r="5.6" fill="%s" stroke="#33465a" stroke-width="1.8" paint-order="stroke"/>'
              '<path d="M8 31v-2.6q0 -6.8 10 -6.8t10 6.8V31z" fill="%s" stroke="#33465a" stroke-width="1.8" paint-order="stroke"/>') % (f, f, f, f)
    s += d + '<g opacity="%s">%s</g>' % (1 if ativo else .55, ic)
    if not ativo:
        s += cadeado(30, 26, 14, "#aebccb")
    return w, h, s

def missoes_ic():
    w, h = 282, 50 # so os icones: a placa e a moldura oficial (arte_moldura.png)
    i, d = aco_icone()
    s = d + '<rect x="17" y="13.5" width="20" height="24" rx="2.6" fill="url(#%s)"/><path d="M21.5 11v5M27 11v5M32.5 11v5" stroke="#27343f" stroke-width="4"/><path d="M21.5 10.500v5M27 10.500v5M32.5 10.500v5" stroke="#dfe9f4" stroke-width="2.200"/><path d="M21.500 25.500l4 4.300l7.500 -8" fill="none" stroke="#27343f" stroke-width="3.200"/>' % i
    s += '<rect x="240" y="12" width="1.4" height="26" fill="#7e91a6" opacity=".6"/><path d="M256 17l8 8l-8 8" fill="none" stroke="#c9d6e4" stroke-width="3.6" stroke-linejoin="round" stroke-linecap="round"/>'
    return w, h, s

def pessoas_ic():
    w, h = 50, 40
    i, df = aco_icone()
    return w, h, df + pessoas(8, 6, .86, i)

def criar_ic():
    w, h = 50, 46
    i, d = aco_icone()
    s = d + '<g opacity=".7">'
    for y, x in ((10, 26), (23, 17), (36, 32)):
        s += '<rect x="9" y="%s" width="36" height="3" rx="1.5" fill="#c5d2e0"/><circle cx="%s" cy="%s" r="5" fill="#dbe6f2" stroke="#1c2835" stroke-width="2.2" paint-order="stroke"/>' % (y - 1.5, x, y)
    return w, h, s + "</g>"

def jogar():
    w, h = 350, 110
    def face(q, c):
        i, df = grad([(0, "#2fae4b"), (.45, "#158a35"), (.75, "#0f7a2d"), (1, "#25b04a")])
        j, dj = grad([(0, "#b9ffb0", .35), (1, "#b9ffb0", 0)])
        x = df + dj + P(rp(q, 3), "url(#%s)" % i)
        x += '<defs><clipPath id="%sa"><path d="%s"/></clipPath></defs><path clip-path="url(#%sa)" d="M0 0H350V44Q180 60 0 48Z" fill="url(#%s)"/>' % (c, rp(q, 3), c, j)
        x += P(rp(q, 3), "url(#pontos)", 'opacity=".5"')
        return x
    s = aceso(w, h, 17, 15, 7.5, "#3bff6a", "#a8ffb4", face, .12)
    cx, cy = 291, 55
    s += '<circle cx="%s" cy="%s" r="23" fill="none" stroke="#7dff96" stroke-width="5" opacity=".5" filter="url(#b2)"/>' % (cx, cy)
    s += '<circle cx="%s" cy="%s" r="23" fill="none" stroke="#d6ffd9" stroke-width="3" stroke-dasharray="26 5 10 5 40 5 14 5 30 5"/>' % (cx, cy)
    s += '<path d="M307 38L314 24L313 33L322 22L318 34L326 30L312 45Z" fill="#c9ffce" stroke="#0d5a24" stroke-width="1.2" stroke-linejoin="round"/>'
    i, d = grad([(0, "#ffffff"), (1, "#a9f5ae")])
    s += d + '<path d="M284 42.5L304 55L284 67.500Z" fill="url(#%s)" stroke="#0a4a1c" stroke-width="4" paint-order="stroke" stroke-linejoin="round"/>' % i
    return w, h, s

PECAS = {"perfil": perfil, "trofeus": lambda: pilula("trofeu"), "moedas_topo": lambda: pilula("moeda"), "gemas": lambda: pilula("gema"),
         "trofeus_ok": lambda: pilula("trofeu", False), "moedas_topo_ok": lambda: pilula("moeda", False), "gemas_ok": lambda: pilula("gema", False),
         "opcoes": lambda: quadrado("opcoes", True), "correio": lambda: quadrado("correio", False), "amigos": lambda: quadrado("amigos", False),
         "missoes_ic": missoes_ic, "pessoas_ic": pessoas_ic, "criar_ic": criar_ic, "jogar": jogar, "cadeado": lambda: (12, 14, cadeado(0, 0, 13, "#8496aa"))}
# barra, aba, passe, missoes, atalhos, online e criar sairam: viraram a moldura e as artes oficiais (artes_oficiais.py)

# ------------------------------------------------------------------ garagem
OURO_M = [(0, "#fff0b0"), (.3, "#f0b43c"), (.7, "#b9771a"), (1, "#ffd772")]
AZUL_F = [(0, "#2a3a4e", .93), (.55, "#1b2735", .93), (1, "#131c28", .95)]
AMBAR_F = [(0, "#6a4b1c", .96), (.5, "#3f2c12", .96), (1, "#5d3f15", .96)]

def seta_topo(tipo):
    """botoes da barra da garagem: voltar (encosta na esquerda) e casa (direita)"""
    w, h = 82, 50
    p = [(0, 0), (82, 0), (66, 46), (62, 50), (0, 50)] if tipo == "voltar" else [(20, 0), (82, 0), (82, 50), (0, 50), (0, 46)]
    if tipo == "casa": p = [(18, 0), (82, 0), (82, 50), (3, 50), (0, 46)]
    s = sombra(p, 3, 2, 2, .5) + P(rp(dentro(p, -1.2), 3), "#0a0f16") + G(p, 3, ACO)
    q = dentro(p, 2.2)
    s += G(q, 2, [(0, "#3a4c60"), (1, "#1d2937")]) + carbono(q, 2, .3) + GS(dentro(p, 3), 2, [(0, "#cfe2f5", .5), (.4, "#cfe2f5", .1), (1, "#000", .4)], 1.1)
    i, d = aco_icone()
    if tipo == "voltar":
        s += d + '<path d="M22 25L35 14.5V21.500H52V28.500H35V35.500Z" fill="url(#%s)" stroke="#121b26" stroke-width="2.5" paint-order="stroke" stroke-linejoin="round"/>' % i
    else:
        s += d + '<path d="M27 26L43.500 11.500L60 26H55.500V38.500H47V29.500H40V38.500H31.500V26Z" fill="url(#%s)" stroke="#121b26" stroke-width="2.5" paint-order="stroke" stroke-linejoin="round"/>' % i
    return w, h, s

def cartao(w, h, corte, aceso_, aba_=False):
    """card da garagem; aceso = borda dourada luminosa e fundo ambar escuro. Na aba, barra dourada na borda esquerda"""
    p = placa(w, h, corte, 0, "0110" if aba_ else "1111")
    s = ""
    if aceso_: s += P(rp(dentro(p, -1), 4), "#ffb52e", 'opacity=".75" filter="url(#b6)"')
    s += sombra(p, 3, 4, 6, .45) + P(rp(dentro(p, -1.2), 3), "#0a0f16", 'opacity=".9"')
    q = dentro(p, 3.4 if aceso_ else 2)
    s += G(q, 2, AMBAR_F if aceso_ else AZUL_F) + carbono(q, 2, .25)
    c = novo()
    if aceso_:
        s += '<defs><clipPath id="%s"><path d="%s"/></clipPath></defs><g clip-path="url(#%s)">' % (c, rp(q, 2), c)
        s += P(rp(q, 2), "none", 'stroke="#ffb52e" stroke-width="13" opacity=".45" filter="url(#b6)"') + "</g>"
    s += GS(dentro(p, 1.5), 2.5, OURO_M if aceso_ else [(0, "#8b9bae"), (.5, "#4d5b6c"), (1, "#66768a")], 3 if aceso_ else 1.8)
    s += GS(dentro(p, 4.4 if aceso_ else 3.6), 2, [(0, "#fff", .32), (.4, "#fff", .05), (1, "#000", .4)], 1)
    if aba_ and aceso_:
        s += '<rect x="0" y="30" width="7" height="%s" rx="2" fill="#ffbe3f" filter="url(#b2)"/><rect x="0" y="32" width="5" height="%s" rx="1.500" fill="#ffd877"/>' % (h - 60, h - 64)
    return w, h, s

def cta(tipo):
    w, h = 300, 98
    p = placa(w, h, 14)
    cores = {"equipar": ([(0, "#3fc765"), (.48, "#1f9f47"), (.52, "#17893b"), (1, "#22a94e")], "#38f07a", "#a9ffbf"),
             "comprar": ([(0, "#f3c452"), (.48, "#d69a24"), (.52, "#bd7f16"), (1, "#dda02c")], "#ffc23f", "#fff0b4"),
             "equipado": ([(0, "#46505c", .96), (.5, "#2c343e", .96), (1, "#38414c", .96)], None, "#8a97a6")}
    face, luz, fio = cores[tipo]
    s = P(rp(dentro(p, -1), 5), luz, 'opacity=".4" filter="url(#b6)"') if luz else ""
    s += sombra(p, 4, 5, 6, .5) + P(rp(dentro(p, -1.6), 4), "#0a0f16") + G(p, 3, ACO) + P(rp(dentro(p, 4), 3), "#0a1017")
    q = dentro(p, 6)
    s += G(q, 3, face) + carbono(q, 3, .16)
    c = novo(); j, dj = grad([(0, "#fff", .38 if luz else .10), (1, "#fff", .02)])
    s += dj + '<defs><clipPath id="%s"><path d="%s"/></clipPath></defs><path clip-path="url(#%s)" d="M0 0H300V38Q150 50 0 38Z" fill="url(#%s)"/>' % (c, rp(q, 3), c, j)
    s += P(rp(q, 3), "none", 'stroke="%s" stroke-width="1.8" opacity="%s"' % (fio, .9 if luz else .45))
    return w, h, s + garra(w, h, 14, 0, 0, 52)

def certo():
    s = '<path d="M5 17L14 26L31 5" fill="none" stroke="%s" stroke-width="%s" stroke-linejoin="round" stroke-linecap="round"/>'
    return 36, 32, s % ("#0a1f10", 10) + s % ("#4fdc6f", 6)

def arma_ic():
    c = "#4cc9f0" # metralhadora de torre, de lado
    return 24, 18, ('<g transform="rotate(-24 12 9)" fill="%s"><rect x="10" y="3.200" width="15" height="2.200"/><rect x="10" y="6.200" width="15" height="2.200"/><rect x="0" y="2" width="11" height="7.500" rx="1.500"/>'
                    '<path d="M3 9.500h6l1.500 6h-9z"/></g>') % c

def seta_car(lado):
    pts = "M%s 6L%s 26L%s 46" % ((24, 9, 24) if lado < 0 else (9, 24, 9))
    s = '<path d="%s" fill="none" stroke="%s" stroke-width="%s" stroke-linejoin="round" stroke-linecap="round"/>'
    return 33, 52, s % (pts, "#0a0f16", 11) + s % (pts, "#dfe8f2", 6)

GARAGEM = {"g_voltar": lambda: seta_topo("voltar"), "g_casa": lambda: seta_topo("casa"),
           "g_aba": lambda: cartao(128, 126, 12, False, True), "g_aba_on": lambda: cartao(128, 126, 12, True, True),
           "g_card": lambda: cartao(146, 118, 12, False), "g_card_on": lambda: cartao(146, 118, 12, True),
           "g_equipar": lambda: cta("equipar"), "g_comprar": lambda: cta("comprar"), "g_equipado": lambda: cta("equipado"),
           "g_certo": certo, "g_arma": arma_ic, "g_seta_e": lambda: seta_car(-1), "g_seta_d": lambda: seta_car(1)}
PECAS.update(GARAGEM)

DEFS = '''<svg width="0" height="0" style="position:absolute"><defs>
<filter id="b2" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="2"/></filter>
<filter id="b6" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="5"/></filter>
<filter id="b9" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="8"/></filter>
<filter id="cont" x="-20%" y="-20%" width="140%" height="140%"><feMorphology in="SourceAlpha" operator="dilate" radius="1.1" result="d"/><feFlood flood-color="#1a0f04"/><feComposite in2="d" operator="in" result="c"/><feMerge><feMergeNode in="c"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
<pattern id="carb" width="4" height="4" patternUnits="userSpaceOnUse"><path d="M0 0h2v2h-2zM2 2h2v2h-2z" fill="#000" opacity=".22"/><path d="M0 0h2v.7h-2zM2 2h2v.7h-2z" fill="#fff" opacity=".07"/></pattern>
<pattern id="pontos" width="5" height="5" patternUnits="userSpaceOnUse"><circle cx="1.500" cy="1.500" r=".9" fill="#053d14" opacity=".35"/></pattern>
<linearGradient id="cab"><stop offset="0" stop-color="#7a6038"/><stop offset=".5" stop-color="#4a4a48"/><stop offset="1" stop-color="#35475b"/></linearGradient>
</defs></svg>'''

def chrome(html, png, w, h, esc):
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=%s" % esc, "--default-background-color=00000000",
        "--allow-file-access-from-files", "--window-size=%d,%d" % (w, h), "--screenshot=" + png, "file:///" + html.replace("\\", "/")], check=True, capture_output=True)

def svg(w, h, s, x, y):
    return '<svg style="position:absolute;left:%spx;top:%spx;overflow:hidden" width="%s" height="%s" viewBox="%s %s %s %s">%s</svg>' % (x, y, w + 2 * PAD, h + 2 * PAD, -PAD, -PAD, w + 2 * PAD, h + 2 * PAD, s)

# cor suave, na luz da arte do deserto: (saturacao, preto levantado, tom quente)
SUAVE = {"jogar": (.76, .035, (1.0, .985, .95))}
def suavizar(im, sat, preto, tom):
    a = np.asarray(im, np.float32) / 255; c = a[..., :3]; y = (c @ np.array([.3, .59, .11], np.float32))[..., None]
    c = np.clip((y + (c - y) * sat) * np.array(tom) * (1 - preto) + preto, 0, 1)
    return Image.fromarray((np.concatenate([c, a[..., 3:]], 2) * 255 + .5).astype("uint8"))

def folha(so=()):
    os.makedirs(TMP, exist_ok=True); os.makedirs(SAIDA, exist_ok=True)
    corpo, caixas, x, y, alto = "", {}, 0, 0, 0
    for n, f in PECAS.items():
        if so and n not in so: continue
        w, h, s = f()
        W, H = w + 2 * PAD, h + 2 * PAD
        if x + W > 1700: x, y, alto = 0, y + alto, 0
        corpo += svg(w, h, s, x, y); caixas[n] = (x, y, W, H)
        x += W; alto = max(alto, H)
    html, png = os.path.join(TMP, "folha.html"), os.path.join(TMP, "folha.png")
    open(html, "w", encoding="utf8").write('<!doctype html><body style="margin:0">' + DEFS + corpo)
    chrome(html, png, 1700, y + alto + 120, ESC)
    im = Image.open(png).convert("RGBA")
    for n, (x, y, W, H) in caixas.items():
        suavizar(im.crop((x * ESC, y * ESC, (x + W) * ESC, (y + H) * ESC)), *SUAVE.get(n, (.95, 0, (1, 1, 1)) if n in GARAGEM else (.72, .03, (1.0, .965, .92)))).save(os.path.join(SAIDA, n + ".png"), optimize=True)
    print("pecas", len(caixas), im.size)

if __name__ == "__main__":
    folha([a for a in sys.argv[1:] if a[0] != "-"] or (GARAGEM if "--garagem" in sys.argv else ()))
