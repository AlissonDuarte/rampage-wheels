"""Artes 2D oficiais da tela inicial (enviadas pelo dono, em originais/) -> jogo/menu/ui/arte_*.png, sem redesenho.
python arte/tela_inicial/artes_oficiais.py
Por imagem: limpa o alfa (pontinhos soltos da geracao e ruido fraco), tira o halo escuro da borda (a cor da borda
semitransparente vem do pixel opaco mais perto), corta a folga e reduz para ~2x do tamanho usado na tela
(reducao com alfa pre-multiplicado: sem franja escura). A moldura vira uma 9-slice compacta."""
import os
import numpy as np
from PIL import Image
from scipy import ndimage

AQUI = os.path.dirname(os.path.abspath(__file__))
ORIG = os.path.join(AQUI, "originais")
SAIDA = os.path.normpath(os.path.join(AQUI, "..", "..", "jogo", "menu", "ui"))

# nome do original -> (saida, caixa maxima em px da textura = ~2x do uso na tela)
ARTES = {
    "comprar_passe.png": ("arte_comprar_passe", (520, 140)),
    "avatar_piloto.png": ("arte_avatar", (208, 208)),
    "icone_garagem.png": ("arte_garagem", (184, 150)),
    "icone_loja.png": ("arte_loja", (150, 150)),
    "icone_pilotos.png": ("arte_pilotos", (150, 150)),
    "icone_passe.png": ("arte_estrela", (144, 144)),
}
MOLDURA = "moldura_painel.png"
MINIATURA = "miniatura_online.png"


def limpar(im: Image.Image, minimo=10, ilha=0.004) -> Image.Image:
    a = np.asarray(im.convert("RGBA")).astype(np.float32)
    al = a[..., 3]
    # 1) ruido fraco e pontinhos soltos: so ficam as manchas grandes (ligadas ao desenho)
    m = al > minimo
    rot, n = ndimage.label(m, structure=np.ones((3, 3)))
    if n:
        areas = ndimage.sum(m, rot, range(1, n + 1))
        fica = np.zeros(n + 1, bool)
        fica[1:] = areas >= max(areas.max() * ilha, 60)
        m = fica[rot]
    al = np.where(m, al, 0)
    # 2) halo escuro: a cor dos pixels semitransparentes vem do pixel quase opaco mais perto
    cheio = al >= 235
    if cheio.any():
        _, (iy, ix) = ndimage.distance_transform_edt(~cheio, return_indices=True)
        borda = (al > 0) & ~cheio
        cor_perto = a[iy, ix, :3]
        # so clareia (nao troca contorno escuro de verdade, que e opaco e fica igual)
        luz_b = a[..., :3].mean(-1)
        luz_p = cor_perto.mean(-1)
        troca = borda & (luz_b < luz_p)
        peso = np.clip(1.0 - al / 235.0, 0, 1)[..., None]
        a[..., :3] = np.where(troca[..., None], a[..., :3] * (1 - peso) + cor_perto * peso, a[..., :3])
    a[..., 3] = al
    a[al == 0, :3] = 0
    return Image.fromarray(np.clip(a + 0.5, 0, 255).astype(np.uint8), "RGBA")


def cortar(im: Image.Image, folga=2) -> Image.Image:
    x0, y0, x1, y1 = im.getbbox()
    return im.crop((max(x0 - folga, 0), max(y0 - folga, 0), min(x1 + folga, im.width), min(y1 + folga, im.height)))


def reduzir(im: Image.Image, tam) -> Image.Image:
    """Lanczos com alfa pre-multiplicado e volta (sem franja escura)."""
    a = np.asarray(im).astype(np.float32) / 255
    pm = np.dstack([a[..., :3] * a[..., 3:], a[..., 3:]])
    img = Image.fromarray((pm * 255 + .5).astype(np.uint8), "RGBA")
    img = img.resize(tam, Image.LANCZOS)
    b = np.asarray(img).astype(np.float32) / 255
    al = b[..., 3:]
    cor = np.where(al > 1e-3, b[..., :3] / np.maximum(al, 1e-3), 0)
    return Image.fromarray((np.clip(np.dstack([cor, al]), 0, 1) * 255 + .5).astype(np.uint8), "RGBA")


def caber(im, caixa):
    k = min(caixa[0] / im.width, caixa[1] / im.height, 1.0)
    return reduzir(im, (max(1, round(im.width * k)), max(1, round(im.height * k))))


def moldura():
    """9-slice: cantos chanfrados com as presilhas de cima/baixo, sem as presilhas das laterais (esticariam);
    lados e miolo encolhidos. Saida 0.8x do original: o menu desenha a 0.5 (2x de densidade)."""
    im = cortar(limpar(Image.open(os.path.join(ORIG, MOLDURA))), 0)
    a = np.asarray(im).copy()
    h, w, _ = a.shape
    # presilhas nas laterais (perto dos cantos): troca pelas linhas limpas do meio da lateral
    limpa_e = a[h // 2, :60].copy()
    limpa_d = a[h // 2, w - 60:].copy()
    for y0, y1 in ((48, 150), (h - 150, h - 48)):
        a[y0:y1, :60] = limpa_e
        a[y0:y1, w - 60:] = limpa_d
    CX, CY = 120, 48 # canto: com a presilha de cima / so o chanfro
    meio = 64
    ww, hh = CX * 2 + meio, CY * 2 + meio
    o = np.zeros((hh, ww, 4), np.uint8)
    def pedaco(y0, y1, x0, x1, tw, th):
        p = Image.fromarray(a[y0:y1, x0:x1])
        return np.asarray(p if p.size == (tw, th) else reduzir(p, (tw, th)))
    xs = [(0, CX, CX), (CX, w - CX, meio), (w - CX, w, CX)]
    ys = [(0, CY, CY), (CY, h - CY, meio), (h - CY, h, CY)]
    oy = 0
    for (y0, y1, th) in ys:
        ox = 0
        for (x0, x1, tw) in xs:
            o[oy:oy + th, ox:ox + tw] = pedaco(y0, y1, x0, x1, tw, th)
            ox += tw
        oy += th
    final = reduzir(Image.fromarray(o), (round(ww * .8), round(hh * .8)))
    final.save(os.path.join(SAIDA, "arte_moldura.png"), optimize=True)
    print("moldura", final.size, "margens", round(CX * .8), round(CY * .8))


def miniatura():
    """JOGAR ONLINE: a miniatura ocupa o miolo do cartao, 312x150 (2,08:1); corte um pouco acima do meio, 2x."""
    im = Image.open(os.path.join(ORIG, MINIATURA)).convert("RGB")
    alvo = 312 / 150
    hh = round(im.width / alvo)
    y0 = round((im.height - hh) * 0.42)
    im = im.crop((0, y0, im.width, y0 + hh)).resize((624, 300), Image.LANCZOS)
    im.save(os.path.join(SAIDA, "arte_online.jpg"), quality=92, subsampling=0)
    print("miniatura", im.size)


if __name__ == "__main__":
    os.makedirs(SAIDA, exist_ok=True)
    for orig, (nome, caixa) in ARTES.items():
        im = caber(cortar(limpar(Image.open(os.path.join(ORIG, orig)))), caixa)
        im.save(os.path.join(SAIDA, nome + ".png"), optimize=True)
        print(nome, im.size)
    moldura()
    miniatura()
