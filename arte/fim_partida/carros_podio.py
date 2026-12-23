"""Carros do podio -> jogo/menu/fim/carros/   python arte/fim_partida/carros_podio.py <pasta de testes/fotos_podio.gd>
<carro>_<skin>.webp (so o carro) e <carro>_<skin>_sombra.webp (so o contato com o piso), no mesmo quadro:
carro no meio, com 640 px de largura; folga de 8% de cada lado e 5% embaixo (as mesmas do painel_fim.gd)."""
import glob, os, sys
import cv2, numpy as np
S = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "jogo", "menu", "fim", "carros"); os.makedirs(S, exist_ok=True)
LUM = np.array([.11, .59, .3], np.float32) # BGR
LARGO, LADO, BAIXO = 640, .08, .05
def luz(c): # mesma cor dos carros da tela inicial e do perfil, um pouco mais clara
    y = (c @ LUM)[..., None]; c = y + (c - y) * .92; c = c * (1 + y * np.array([-.09, 0, .05], np.float32))
    c = c + (c * c * (3 - 2 * c) - c) * .22; return np.clip(c * .98 + np.array([.02, .028, .04], np.float32), 0, 1)
for f in sorted(glob.glob(os.path.join(sys.argv[1], "*.png"))):
    if f.endswith("_s.png"): continue
    c, s = (cv2.imread(x, cv2.IMREAD_UNCHANGED).astype(np.float32) / 255 for x in (f, f[:-4] + "_s.png"))
    ys, xs = np.where(c[..., 3] > .5); x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1; w = x1 - x0
    l, b, t = round(w * LADO), round(w * BAIXO), 6
    assert x0 > l and x1 + l < c.shape[1] and y0 > t and y1 + b < c.shape[0], f
    c, s = (v[y0 - t:y1 + b, x0 - l:x1 + l] for v in (c, s))
    k = LARGO / w; q = (round(c.shape[1] * k), round(c.shape[0] * k))
    a = c[..., 3:]; o = cv2.resize(np.concatenate([luz(c[..., :3]) * a, a], 2), q, interpolation=cv2.INTER_AREA)
    o[..., :3] /= np.maximum(o[..., 3:], 1e-4)
    n = os.path.join(S, os.path.basename(f)[:-4])
    cv2.imwrite(n + ".webp", (np.clip(o, 0, 1) * 255 + .5).astype(np.uint8), [cv2.IMWRITE_WEBP_QUALITY, 90])
    a = cv2.GaussianBlur(cv2.resize(s[..., 3], (q[0] // 2, q[1] // 2), interpolation=cv2.INTER_AREA), (0, 0), 1.2)
    # vista tao de lado, a mancha tem poucos pixels de altura: engorda e escurece para ainda aparecer no tamanho do podio
    a = np.maximum(1 - (1 - np.clip(a, 0, 1)) ** 2.4, np.clip(cv2.GaussianBlur(a, (0, 0), sigmaX=12, sigmaY=6.5) * 3.0, 0, .88))
    n0 = np.arange(a.shape[0])[::-1, None]; n1 = np.minimum(np.arange(a.shape[1]), np.arange(a.shape[1])[::-1])[None]
    a = a * np.clip(n0 / 6, 0, 1) * np.clip(n1 / 16, 0, 1) # some antes da borda da imagem
    o = np.zeros(a.shape + (4,), np.uint8); o[..., :3] = (8, 11, 16); o[..., 3] = np.clip(a, 0, 1) * 255 + .5
    cv2.imwrite(n + "_sombra.webp", o, [cv2.IMWRITE_WEBP_QUALITY, 90]); print(os.path.basename(n), q)
