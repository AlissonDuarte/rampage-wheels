"""Acabamento das fotos do palco (testes/fundo_menu.gd): brilho das luzes, cor, contraste e recortes.
python arte/tela_inicial/palco_pos.py <pasta das fotos>  -> jogo/menu/palco/*.jpg (a miniatura do JOGAR ONLINE agora e arte oficial)"""
import sys, os, glob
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
    yc = np.clip(y, 0, 1); s = yc * yc * (3 - 2 * yc); ny = y + (s - yc) * .30 - .01
    a = a * (ny / np.maximum(y, 1e-3))
    # saturacao: vibra o que esta apagado, sem estourar o que ja e vivo
    y = (a @ np.array([.3, .59, .11], np.float32))[..., None]
    sat = (a.max(2, keepdims=True) - a.min(2, keepdims=True)) / np.maximum(a.max(2, keepdims=True), 1e-3)
    a = y + (a - y) * (1.14 - .22 * sat)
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

def um(f):
    n = os.path.splitext(os.path.basename(f))[0]
    im = pos(f)
    if n == "heroi_carro_padrao": im.save(os.path.join(D, "ver.jpg"), quality=92)
    if n.startswith("heroi"):
        w, h = im.size; x, y = round(REC[0] * w), round(REC[1] * h); im = im.crop((x, y, x + round(REC[2] * w), y + round(REC[3] * h)))
    im.save(os.path.join(S, n + ".jpg"), quality=93, subsampling=0); return n
with ThreadPoolExecutor(4) as e: print("prontos", list(e.map(um, sorted(glob.glob(os.path.join(D, "*.png")) if len(sys.argv) < 3 else [os.path.join(D, x + ".png") for x in sys.argv[2].split(",")]))))
