"""python arte/garagem/cenario.py  (na raiz do repo)
fundo oficial do hangar -> jogo/menu/garagem/hangar.jpg; reflexo do carro (panorama pequeno, pintado aqui) -> reflexo.hdr.
A camera do jogo (garagem.gd: CAM_*) foi resolvida pelo anel laranja desta arte: circulo de raio 1 projetado sobre os
pontos do anel (erro medio 0,7 px) com FOV fixo em 40. Se a arte mudar, refazer com `--camera`."""
import sys, cv2, numpy as np
ARTE = cv2.imread("arte/garagem/originais/fundo_hangar.png"); H, W = ARTE.shape[:2]

def camera(fov=40.0):
    from scipy.optimize import least_squares
    from scipy.spatial import cKDTree
    im = ARTE.astype(int); m = (im[..., 2] > 225) & (im[..., 2] - im[..., 0] > 70); m[:395] = 0; m[600:] = 0; pts = []
    def par(v): # meio de cada lado do anel
        if len(v) < 4: return []
        c = (v.min() + v.max()) / 2; a, d = v[v < c], v[v >= c]
        return [np.median(a), np.median(d)] if len(a) and len(d) and d.min() - a.max() > 30 else []
    for x in range(400, 960, 8): pts += [(x, y) for y in par(np.where(m[:, x])[0])]
    for y in range(450, 540, 6): pts += [(x, y) for x in par(np.where(m[y])[0])]
    f = H / 2 / np.tan(np.radians(fov / 2)); t = np.linspace(0, 2 * np.pi, 721)
    def anel(q, r=1.0):
        h, z, p, x0 = q; dz = z - r * np.sin(t); fz = dz * np.cos(p) + h * np.sin(p); up = dz * np.sin(p) - h * np.cos(p)
        return np.c_[W / 2 + f * (r * np.cos(t) + x0) / fz, H / 2 - f * up / fz]
    s = least_squares(lambda q: cKDTree(anel(q)).query(np.array(pts))[0], [.8, 3, .15, 0], loss="soft_l1")
    print("altura %.3f distancia %.3f inclinacao %.4f rad lado %.4f (em raios do anel) erro %.2f px; centro %s" % (*s.x, np.sqrt(2 * s.cost / len(pts)), anel(s.x, 0)[0].round(1)))

def reflexo(w=512, h=256):
    az, el = np.meshgrid((np.arange(w) + .5) / w * 360 - 180, 90 - (np.arange(h) + .5) / h * 180) # az 0 = fundo do hangar
    def mancha(a, e, la, le, m=3): return np.exp(-(np.abs((az - a + 180) % 360 - 180) / la) ** m - (np.abs(el - e) / le) ** m)[..., None]
    c = lambda *v: np.array(v, np.float32)
    s = c(.075, .085, .10) * np.clip(.55 + el / 90 * .5, .25, 1)[..., None] # paredes escuras
    s = s + c(4.6, 5.0, 5.6) * np.clip((el - 52) / 14, 0, 1)[..., None] ** 2 * .55 # softbox no teto, fria
    s = s + c(2.4, 2.7, 3.2) * mancha(-150, 38, 26, 9) # janela atras da camera, a esquerda
    s = s + c(1.5, 1.8, 2.3) * mancha(35, 14, 16, 10) + c(1.0, 1.2, 1.5) * mancha(-60, 24, 30, 5) # portao e luminarias do fundo
    s = s + c(2.6, 1.15, .30) * np.exp(-((el + 13) / 5.5) ** 2)[..., None] # anel laranja
    s = s + c(.12, .085, .06) * np.clip(-el / 40, 0, 1)[..., None]
    cv2.imwrite("jogo/menu/garagem/reflexo.hdr", cv2.GaussianBlur(s.astype(np.float32), (0, 0), 1.5)[..., ::-1])

if "--camera" in sys.argv: camera()
else:
    cv2.imwrite("jogo/menu/garagem/hangar.jpg", ARTE, [cv2.IMWRITE_JPEG_QUALITY, 93, cv2.IMWRITE_JPEG_PROGRESSIVE, 0]); reflexo()
