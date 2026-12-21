"""Placas e icones da tela inicial: SVG desenhado aqui -> PNG 2x com o Chrome sem janela.
Uso: python arte/tela_inicial/pecas.py [--mock]
Grava jogo/menu/ui/<peca>.png. Cada PNG tem PAD de folga em volta (sombra e brilho); a tela posiciona descontando isso.
--mock grava tambem mock.html/mock.png (prancha 1280x720 com textos, para comparar com a referencia)."""
import math, os, subprocess, sys, base64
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
    # avatar
    hx = [(46 + 43 * math.sin(a * math.pi / 3), 48 - 47 * math.cos(a * math.pi / 3)) for a in range(6)]
    s += sombra(hx, 4, 4, 6, .6) + P(rp(dentro(hx, -1.6), 4), "#0a0f16")
    s += G(hx, 3, [(0, "#eef4fa"), (.3, "#a3b1c0"), (.6, "#6c7a89"), (1, "#a7b4c1")])
    s += P(rp(dentro(hx, 4.2), 3), "#0a0f16") + G(dentro(hx, 5.4), 3, [(0, "#6fb9e8"), (.5, "#2c7fb8"), (1, "#154a75")])
    c = novo()
    s += '<defs><clipPath id="%s"><path d="%s"/></clipPath></defs><g clip-path="url(#%s)">' % (c, rp(dentro(hx, 5.4), 3), c)
    s += capacete(46, 47, 58, "#f2581f", "#ff9a5c", "#b12f0a", "#fff4e8", "#e04a18") + "</g>"
    s += P(rp(dentro(hx, 5.4), 3), "none", 'stroke="#c5ecff" stroke-opacity=".55" stroke-width="1"')
    return w, h, s

def pilula(tipo):
    w, h = 74 if tipo != "gema" else 98, 34
    p = [(x + 12, y) for x, y in placa(w - 12, h, 3, 5)]
    s = P(rp(p, 3), "#0f1822", 'stroke="#54677c" stroke-width="1.3"') + carbono(p, 3, .3)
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

def passe():
    w, h = 282, 192
    p = [(12, 9), (270, 9), (282, 9 + 10), (282, 182), (272, 192), (10, 192), (0, 182), (0, 20)]
    s = sombra(p, 6, 5, 6, .6) + P(rp(dentro(p, -1.4), 7), "#0a0f16") + G(p, 6, [(0, "#8b9bad"), (.5, "#56667a"), (1, "#4a5868")])
    q = dentro(p, 1.7)
    s += G(q, 6, [(0, "#2d3e52"), (.5, "#1f2c3b"), (1, "#182331")])
    c = novo()
    s += '<defs><clipPath id="%s"><path d="%s"/></clipPath></defs><g clip-path="url(#%s)">' % (c, rp(q, 6), c)
    s += '<rect x="0" y="0" width="282" height="65" fill="url(#cab)"/><rect x="0" y="0" width="282" height="65" fill="url(#carb)" opacity=".55"/><rect x="0" y="64" width="282" height="1.4" fill="#6b7d91" opacity=".7"/></g>'
    s += GS(dentro(p, 2.4), 6, [(0, "#dcebfa", .4), (.3, "#dcebfa", .08), (1, "#000", .4)], 1.2)
    # aba dourada com a estrela
    a = [(9, 2), (66, 2), (76, 10), (90, 10.5), (90, 60), (76, 65.5), (66, 71), (1, 71), (0, 12)]
    a = [(8, 2), (68, 2), (76, 10), (76, 63), (68, 71), (0, 71), (0, 10)]
    s += P(rp(dentro(a, -1.3), 4), "#120c04") + G(a, 3, [(0, "#ffe4a0"), (.4, "#c9963e"), (1, "#8a5c1e")])
    s += G(dentro(a, 1.8), 3, [(0, "#8d6a34"), (1, "#5b4224")]) + carbono(dentro(a, 1.8), 3, .45)
    s += estrela(38, 38, 25)
    # trilho do progresso (vazio)
    t = [(x + 18, y + 98) for x, y in placa(246, 13, 4, 0)]
    s += P(rp(t, 4), "#0a121c", 'stroke="#51647a" stroke-width="1.3"') + P(rp(dentro(t, 2), 3), "#101c29")
    # botao dourado com cadeado
    s += '<g transform="translate(15 123)">'
    b = placa(252, 52, 11, 0)
    s += P(rp(b, 5), "#ff9d14", 'opacity=".6" filter="url(#b6)"') + P(rp(dentro(b, -1.4), 5), "#1a0f02")
    s += G(b, 4, [(0, "#fff0b5"), (.3, "#ffc23c"), (.7, "#b06c0d"), (1, "#f3b640")]) + P(rp(dentro(b, 3), 4), "#5b3203")
    s += G(dentro(b, 4), 4, [(0, "#f6b32c"), (.45, "#d98a14"), (1, "#a65d08")])
    i, d = grad([(0, "#fff", .42), (1, "#fff", .03)])
    s += d + P(rp([(14, 6), (238, 6), (244, 12), (244, 24), (8, 24), (8, 12)], 3), "url(#%s)" % i)
    s += GS(dentro(b, 4.8), 4, [(0, "#fff6cf", .95), (.3, "#ffd772", .35), (.8, "#ffb93a", .3), (1, "#ffd66e", .9)], 1.5)
    s += cadeado(212, 14, 23, "#fff3cf") + "</g>"
    return w, h, s

def missoes():
    w, h = 282, 50
    s = chapa(w, h, 7, 0, [(0, "#34475b"), (.5, "#27343f"), (1, "#1c2834")], [(0, "#8b9bad"), (.5, "#56667a"), (1, "#4a5868")], 1.7, 4, carb=.4)
    i, d = aco_icone()
    s += d + '<rect x="17" y="13.5" width="20" height="24" rx="2.6" fill="url(#%s)"/><path d="M21.5 11v5M27 11v5M32.500 11v5" stroke="#27343f" stroke-width="4"/><path d="M21.5 10.500v5M27 10.500v5M32.500 10.500v5" stroke="#dfe9f4" stroke-width="2.200"/><path d="M21.500 25.500l4 4.300l7.500 -8" fill="none" stroke="#27343f" stroke-width="3.200"/>' % i
    s += cadeado(203, 15, 17, "#aebccb") + '<rect x="240" y="12" width="1.4" height="26" fill="#7e91a6" opacity=".6"/><path d="M256 17l8 8l-8 8" fill="none" stroke="#c9d6e4" stroke-width="3.6" stroke-linejoin="round" stroke-linecap="round"/>'
    return w, h, s

def atalho(tipo):
    w, h = 112, 84 # a placa ocupa os 62 de baixo; o icone sai por cima
    ativo = tipo == "garagem"
    face = [(0, "#3d556e"), (.5, "#28394b"), (1, "#1b2735")]
    s = '<g transform="translate(0 20)">' + chapa(w, 64, 13, 7, face, esp=2.6, r=3, carb=.4, aro="#d3e6fa") + "</g>"
    if tipo == "loja":
        d = base64.b64encode(open(os.path.join(JOGO, "menu", "moedas.png"), "rb").read()).decode()
        s += '<image x="26" y="0" width="64" height="50" href="data:image/png;base64,%s" filter="url(#cont)"/>' % d
    if tipo == "pilotos":
        s += capacete(58, 27, 49, "#cdd6e0", "#ffffff", "#78889a", "#5b6b7d")
    if not ativo:
        s += cadeado(86, 27, 16, "#c3d0de")
    return w, h, s

def online():
    w, h = 326, 164
    arte = os.path.join(JOGO, "menu", "cartao_online.jpg")
    d = base64.b64encode(open(arte, "rb").read()).decode()
    def face(q, c):
        i, df = grad([(0, "#12283f", 0), (.48, "#12283f", 0), (.74, "#12283f", 1), (1, "#0c1d30", 1)])
        x = '<defs><clipPath id="%sa"><path d="%s"/></clipPath></defs><g clip-path="url(#%sa)"><rect width="326" height="164" fill="#13293f"/>' % (c, rp(q, 3), c)
        x += '<image x="4" y="4" width="318" height="124.02" preserveAspectRatio="xMidYMid slice" href="data:image/jpeg;base64,%s"/>' % d
        return x + df + '<rect width="326" height="164" fill="url(#%s)"/></g>' % i
    s = aceso(w, h, 17, 13, 7.5, "#2f9dff", "#a9dcff", face, 0)
    i, df = aco_icone()
    s += df + pessoas(258, 106, .86, i)
    return w, h, s

def criar():
    w, h = 322, 72
    s = chapa(w, h, 11, 9, [(0, "#3b5067"), (.5, "#283849"), (1, "#1c2835")], esp=2.6, r=3, carb=.45)
    c = novo()
    q = dentro(placa(w, h, 11, 9), 4.4)
    s += '<defs><clipPath id="%s"><path d="%s"/></clipPath></defs><path clip-path="url(#%s)" d="M254 0L236 72H330V0Z" fill="#0d1620" opacity=".5"/>' % (c, rp(q, 3), c)
    i, d = aco_icone()
    s += d + '<g fill="url(#%s)" stroke="none" opacity=".62">' % i
    for y, x in ((23, 277), (36, 268), (49, 283)):
        s += '<rect x="260" y="%s" width="36" height="3" rx="1.5" fill="#c5d2e0"/><circle cx="%s" cy="%s" r="5" fill="#dbe6f2" stroke="#1c2835" stroke-width="2.2" paint-order="stroke"/>' % (y - 1.5, x, y)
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
    s += d + '<path d="M284 42.500L304 55L284 67.500Z" fill="url(#%s)" stroke="#0a4a1c" stroke-width="4" paint-order="stroke" stroke-linejoin="round"/>' % i
    return w, h, s

PECAS = {"barra": barra, "aba": aba, "perfil": perfil, "trofeus": lambda: pilula("trofeu"), "moedas_topo": lambda: pilula("moeda"), "gemas": lambda: pilula("gema"),
         "opcoes": lambda: quadrado("opcoes", True), "correio": lambda: quadrado("correio", False), "amigos": lambda: quadrado("amigos", False),
         "passe": passe, "missoes": missoes, "atalho_garagem": lambda: atalho("garagem"), "atalho_loja": lambda: atalho("loja"), "atalho_pilotos": lambda: atalho("pilotos"),
         "online": online, "criar": criar, "jogar": jogar, "cadeado": lambda: (12, 14, cadeado(0, 0, 13, "#8496aa"))}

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

def folha():
    os.makedirs(TMP, exist_ok=True); os.makedirs(SAIDA, exist_ok=True)
    corpo, caixas, x, y, alto = "", {}, 0, 0, 0
    for n, f in PECAS.items():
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
        im.crop((x * ESC, y * ESC, (x + W) * ESC, (y + H) * ESC)).save(os.path.join(SAIDA, n + ".png"), optimize=True)
    print("pecas", len(caixas), im.size)

if __name__ == "__main__":
    folha()
