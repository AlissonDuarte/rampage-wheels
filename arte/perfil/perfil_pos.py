"""Imagens da tela de perfil -> jogo/menu/perfil/
python arte/perfil/perfil_pos.py <pasta das fotos de testes/fundo_menu.gd>
capa.jpg (capa oficial do dono, reduzida), carro_<carro>_<skin>.webp (carro com sombra, fundo transparente)
e avatar_*.png (miolo do avatar oficial do piloto e as variacoes de cor dele)."""
import glob, os, sys
import cv2, numpy as np
AQUI = os.path.dirname(os.path.abspath(__file__)); S = os.path.join(AQUI, "..", "..", "jogo", "menu", "perfil"); os.makedirs(S, exist_ok=True)
LUM = np.array([.11, .59, .3], np.float32) # BGR
capa = cv2.imread(os.path.join(AQUI, "originais", "capa.jpeg"))
cv2.imwrite(os.path.join(S, "capa.jpg"), cv2.resize(capa, (1920, 1080), interpolation=cv2.INTER_AREA), [cv2.IMWRITE_JPEG_QUALITY, 88])

ler = lambda f: cv2.imread(f, cv2.IMREAD_UNCHANGED).astype(np.float32) / 255
def luz(c): # tira o "plastico" e esquenta, como arte/tela_inicial/palco_pos.py
    y = (c @ LUM)[..., None]; c = y + (c - y) * .86; c = c * (1 + y * np.array([-.09, 0, .05], np.float32))
    c = c + (c * c * (3 - 2 * c) - c) * .22; return np.clip(c * .955 + np.array([.02, .028, .04], np.float32), 0, 1)
fotos = sorted(f for f in glob.glob(os.path.join(sys.argv[1], "heroi_*.png")) if not f.endswith(("_s0.png", "_s1.png"))) if len(sys.argv) > 1 else []
for f in fotos:
    c, s0, s1 = ler(f), ler(f[:-4] + "_s0.png"), ler(f[:-4] + "_s1.png")
    a = c[..., 3:]; ys, xs = np.where(a[..., 0] > .1); w = xs.max() - xs.min(); pad = int(w * .30)
    x0, x1, y0, y1 = max(xs.min() - pad, 0), min(xs.max() + pad, a.shape[1]), max(ys.min() - 20, 0), min(ys.max() + int(pad * .35), a.shape[0])
    c, s0, s1, a = (v[y0:y1, x0:x1] for v in (c, s0, s1, a))
    ok = (s0[..., 3:] > .99) & (s1[..., 3:] > .99)
    s = np.where(ok, np.clip((s1[..., :3] @ LUM)[..., None] / np.maximum((s0[..., :3] @ LUM)[..., None], .05), 0, 1), 1)
    s = 1 - np.clip(s ** 2.6, .10, 1); s[s < .02] = 0
    h, w = s.shape[:2] # a sombra some antes da borda do recorte
    gx = np.clip(np.minimum(np.arange(w), w - 1 - np.arange(w)) / (pad * .95), 0, 1)[None, :, None]; gy = np.clip((h - 1 - np.arange(h)) / (pad * .3), 0, 1)[:, None, None]
    gx, gy = (g * g * (3 - 2 * g) for g in (gx, gy))
    s = s * gx * gy
    ao = a + s * (1 - a); cor = (luz(c[..., :3]) * a + np.array([.03, .05, .09], np.float32) * s * (1 - a))
    k = 1200 / w; o = cv2.resize(np.concatenate([cor, ao], 2).astype(np.float32), (1200, round(h * k)), interpolation=cv2.INTER_AREA)
    o[..., :3] /= np.maximum(o[..., 3:], 1e-4)
    cv2.imwrite(os.path.join(S, "carro_" + os.path.basename(f)[6:-4] + ".webp"), (np.clip(o, 0, 1) * 255 + .5).astype(np.uint8), [cv2.IMWRITE_WEBP_QUALITY, 88])

# avatar: so o miolo (a borda do perfil e a do elo, desenhada pelo jogo); as cores giram o laranja do capacete
av = cv2.imread(os.path.join(AQUI, "..", "tela_inicial", "originais", "avatar_piloto.png"), cv2.IMREAD_UNCHANGED)
ys, xs = np.where(av[..., 3] > 200); av = av[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
h, w = av.shape[:2]; cx, cy = w / 2, h / 2; r = h / 2 * .80
pts = np.array([[cx + r * np.sin(np.pi / 3 * i), cy - r * np.cos(np.pi / 3 * i)] for i in range(6)])
m = np.zeros((h, w), np.uint8); cv2.fillPoly(m, [np.round(pts * 16).astype(np.int32)], 255, cv2.LINE_AA, 4)
hsv = cv2.cvtColor(av[..., :3], cv2.COLOR_BGR2HSV).astype(np.float32)
for nome, dh, ds in (("piloto", 0, 1), ("piloto_azul", 98, .95), ("piloto_verde", 48, .8), ("piloto_roxo", 128, .85)):
    q = hsv.copy(); quente = (hsv[..., 0] < 28) | (hsv[..., 0] > 170)
    q[..., 0] = np.where(quente, (hsv[..., 0] + dh) % 180, hsv[..., 0]); q[..., 1] = np.where(quente, np.clip(hsv[..., 1] * ds, 0, 255), hsv[..., 1])
    o = np.dstack([cv2.cvtColor(q.astype(np.uint8), cv2.COLOR_HSV2BGR), m])
    x0, x1, y0, y1 = int(cx - r * .87) - 1, int(cx + r * .87) + 2, int(cy - r) - 1, int(cy + r) + 2
    o = o[y0:y1, x0:x1]; cv2.imwrite(os.path.join(S, "avatar_%s.png" % nome), cv2.resize(o, (round(o.shape[1] * 256 / o.shape[0]), 256), interpolation=cv2.INTER_AREA))
