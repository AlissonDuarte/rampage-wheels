"""Corta os 4 PNGs da spec do kill feed v3 (icones, barras/aneis, badge, banner) em jogo/hud/kf3.
Uso: python -P arte/kill_feed_v3_assets.py <pasta com image.png, image-2.png, image-3.png, image-4.png>"""
import sys
from PIL import Image
import numpy as np
S = sys.argv[1].rstrip('/') + '/'
O = 'jogo/hud/kf3/'
def trim(im, thr=40):
    a = np.array(im.split()[-1]); ys, xs = np.where(a > thr)
    return im.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
ic = Image.open(S + 'image.png').convert('RGBA')
for k, n in enumerate(['missil', 'espingarda', 'chama', 'metralha', 'batida', 'caveira']):
    c, r = k % 3, k // 3
    t = trim(ic.crop((c * 448, r * 378, (c + 1) * 448, (r + 1) * 378)), 60); t.thumbnail((200, 200), Image.LANCZOS)
    can = Image.new('RGBA', (200, 200), (0, 0, 0, 0)); can.paste(t, ((200 - t.width) // 2, (200 - t.height) // 2), t); can.save(O + 'arma_%s.png' % n)
b = Image.open(S + 'image-2.png').convert('RGBA')
for nome, box in [('barra_azul_vermelha', (40, 30, 1300, 235)), ('barra_vermelha_azul', (40, 240, 1300, 445))]:
    t = trim(b.crop(box), 120); t = t.resize((760, round(t.height * 760 / t.width)), Image.LANCZOS); t.save(O + nome + '.png')
for nome, box in [('anel_azul', (170, 450, 460, 730)), ('anel_vermelho', (530, 450, 820, 730)), ('losango', (860, 430, 1220, 730))]:
    trim(b.crop(box), 120).save(O + nome + '.png')
for nome, f, w in [('badge_sequencia', 'image-3.png', 900), ('banner_equipe', 'image-4.png', 1000)]:
    t = trim(Image.open(S + f).convert('RGBA'), 60); t.resize((w, round(t.height * w / t.width)), Image.LANCZOS).save(O + nome + '.png')
