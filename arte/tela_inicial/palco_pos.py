"""Acabamento das fotos do palco (testes/fundo_menu.gd): brilho das luzes, cor, contraste e recortes.
python arte/tela_inicial/palco_pos.py <pasta das fotos>  -> jogo/menu/palco/*.jpg e jogo/menu/cartao_online.jpg"""
import sys, os, glob, colorsys
import numpy as np
from PIL import Image, ImageFilter
from concurrent.futures import ThreadPoolExecutor
D = sys.argv[1]; AQUI = os.path.dirname(os.path.abspath(__file__)); M = os.path.join(AQUI, "..", "..", "jogo", "menu"); S = os.path.join(M, "palco")
os.makedirs(S, exist_ok=True)
REC = (.24, .22, .52, .68) # igual a Vitrine.RECORTE

def borrar(a, r):
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(r)), np.float32) / 255

def pos(caminho, vinheta=True):
    a = np.asarray(Image.open(caminho).convert("RGB"), np.float32) / 255
    h, w, _ = a.shape; k = h / 1080
    # brilho: so o que ja esta quase branco
    luz = np.clip((a.min(axis=2, keepdims=True) - .68) / .2, 0, 1) * a
    luz = np.maximum(luz, np.clip((a[..., :1] - .97) / .03, 0, 1) * np.clip((a[..., 1:2] - .8) / .2, 0, 1) * a)
    a = a + borrar(luz, 7 * k) * np.array([.55, .42, .22]) + borrar(luz, 26 * k) * np.array([.5, .33, .14])
    a = np.clip(a, 0, 1.15)
    # contraste em S, mantendo a sombra legivel
    y = (a @ np.array([.3, .59, .11], np.float32))[..., None]
    yc = np.clip(y, 0, 1); s = yc * yc * (3 - 2 * yc); ny = y + (s - yc) * .62 - .015
    a = a * (ny / np.maximum(y, 1e-3))
    # saturacao: vibra o que esta apagado, sem estourar o que ja e vivo
    y = (a @ np.array([.3, .59, .11], np.float32))[..., None]
    sat = (a.max(2, keepdims=True) - a.min(2, keepdims=True)) / np.maximum(a.max(2, keepdims=True), 1e-3)
    a = y + (a - y) * (1.36 - .30 * sat)
    # azul do Buggy puxa para o cobalto (a luz quente o deixava roxo)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    az = np.clip((b - np.maximum(r, g)) * 3.2, 0, 1)
    a = np.stack([r * (1 - .42 * az), g + (.30 * b - .10) * az * .8, b * (1 + .18 * az)], -1)
    # luzes douradas, sombras levemente frias
    y = np.clip(y, 0, 1)
    a = a * (1 + y * np.array([.05, .012, -.06])) + (1 - y) ** 3 * np.array([-.004, .0, .012])
    if vinheta:
        g = np.clip((np.arange(h) / h - .5) / .5, 0, 1)[:, None, None]; a = a * (1 - g * np.array([.10, .17, .22])) # areia mais dourada embaixo
        yy, xx = np.mgrid[0:h, 0:w]; d = np.hypot((xx - w / 2) / (w * .62), (yy - h * .5) / (h * .80)); a = a * (1 - .30 * np.clip(d - .55, 0, 1) ** 1.6)[..., None]
    nit = np.clip(a, 0, 1); a = nit + (nit - borrar(nit, 1.1 * k)) * .35
    return Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype("uint8"))

def explosao(im, cx, cy, R):
    """bola de fogo e tracos dos tiros do cartao JOGAR ONLINE"""
    a = np.asarray(im, np.float32) / 255; h, w, _ = a.shape; yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    rng = np.random.default_rng(5); dx, dy = xx - cx, yy - cy; r = np.hypot(dx, dy) / R; t = np.arctan2(dy, dx)
    ruido = sum(np.asarray(Image.fromarray((rng.random((h // e + 2, w // e + 2)) * 255).astype("uint8")).resize((w, h), Image.BICUBIC), np.float32) / 255 * p for e, p in ((44, .5), (20, .3), (9, .2)))
    pontas = sum(.13 * np.abs(np.cos(t * n + f)) ** 9 for n, f in ((3.5, .4), (5.5, 1.3), (8, 2.2)))
    f = r + (ruido - .5) * .95 - pontas * 1.5
    fum = np.clip((1.12 - f) / .3, 0, 1)[..., None] * .8; a = a * (1 - fum) + np.array([.34, .17, .09]) * fum
    for lim, mac, cor in ((.92, .22, (.93, .26, .04)), (.72, .2, (1, .52, .08)), (.5, .2, (1, .82, .3)), (.27, .2, (1, .98, .84))):
        m = np.clip((lim - f) / mac, 0, 1)[..., None]; a = a * (1 - m) + np.array(cor) * m
    a = a + np.exp(-(r / 1.25) ** 2)[..., None] * np.array([.42, .18, .04])
    for (x0, y0), (x1, y1), g in (((322, 84), (cx - R * .5, cy - 8), 3.4), ((622, 98), (cx + R * .5, cy - 6), 3.4)):
        L = np.hypot(x1 - x0, y1 - y0); ux, uy = (x1 - x0) / L, (y1 - y0) / L; u = (xx - x0) * ux + (yy - y0) * uy; v = np.abs(-(xx - x0) * uy + (yy - y0) * ux)
        d = np.clip(u / L, 0, 1) * (u > 0) * (u < L); a = a + (np.exp(-(v / g) ** 2) * d)[..., None] * np.array([1, .75, .35]) + (np.exp(-(v / (g * 3)) ** 2) * d)[..., None] * np.array([.4, .14, .02])
        q = np.hypot(xx - x0, yy - y0) / 17; e = np.exp(-q ** 2 * (1.4 + np.cos(np.arctan2(yy - y0, xx - x0) * 6))); a = a + e[..., None] * np.array([1.1, .7, .28])
    for _ in range(46):
        an, d = rng.uniform(0, 6.28), rng.uniform(.8, 2.3) * R; x, y, s = cx + np.cos(an) * d, cy + np.sin(an) * d * .8, rng.uniform(.9, 2.1)
        a = a + np.exp(-((xx - x) ** 2 + (yy - y) ** 2) / (s * s))[..., None] * np.array([1.2, .75, .25])
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype("uint8"))

def um(f):
    n = os.path.splitext(os.path.basename(f))[0]
    if n == "cartao":
        im = pos(f, False).resize((954, 372), Image.LANCZOS); im = explosao(im, 468, 150, 66); im.save(os.path.join(M, "cartao_online.jpg"), quality=94, subsampling=0); return n
    im = pos(f)
    if n == "heroi_carro_padrao": im.save(os.path.join(D, "ver.jpg"), quality=92)
    if n.startswith("heroi"):
        w, h = im.size; x, y = round(REC[0] * w), round(REC[1] * h); im = im.crop((x, y, x + round(REC[2] * w), y + round(REC[3] * h)))
    im.save(os.path.join(S, n + ".jpg"), quality=93, subsampling=0); return n
with ThreadPoolExecutor(4) as e: print("prontos", list(e.map(um, sorted(glob.glob(os.path.join(D, "*.png")) if len(sys.argv) < 3 else [os.path.join(D, x + ".png") for x in sys.argv[2].split(",")]))))
