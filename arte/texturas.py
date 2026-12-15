# Gera jogo/texturas a partir do pacote do dono. Uso: python arte/texturas.py <pasta "4k JPEG">
# Albedo com a oclusao ja aplicada; normal convertido de DirectX para OpenGL (padrao do Godot).
import os, sys
import numpy as np
from PIL import Image

ORIGEM = sys.argv[1]
DESTINO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "jogo", "texturas")
T = 1024

def ler(pasta, prefixo, nomes, modo="RGB"):
    for n, prefixo in [(n, q) for n in nomes for q in (prefixo, prefixo.replace("03_", "02_"))]:
        p = os.path.join(ORIGEM, pasta, prefixo + n + ".jpg")
        if os.path.exists(p):
            return np.array(Image.open(p).convert(modo).resize((T, T), Image.LANCZOS), float)
    raise FileNotFoundError(pasta + prefixo + str(nomes))

def salvar(a, nome, q=92):
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(os.path.join(DESTINO, nome), quality=q)

for nome, pasta, prefixo in (("cascalho", "Ground Peables 01", "GroundPeables01_"), ("rocha", "Stone 03", "Stone03_"),
                             ("seixos", "Ground Peables 02", "GroundPeables02_"), ("piso", "Ground Sidewalk 01", "GroundSidewalk01_"),
                             ("rachado", "Ground Sidewalk 02", "GroundSidewalk02_"), ("capim_seco", "Grass 03", "Grass03_"),
                             ("grama", "Grass 02", "Grass03_"), ("casca", "Bark 02", "Bark 02_")):
    cor = ler(pasta, prefixo, ["Base Color", "BaseColor"])
    ao = ler(pasta, prefixo, ["Ambient Occlusion"], "L")
    salvar(cor * (0.35 + 0.65 * ao[..., None] / 255.0), nome + "_cor.jpg")
    n = ler(pasta, prefixo, ["Normal"])
    n[..., 1] = 255 - n[..., 1]
    salvar(n, nome + "_normal.jpg", 94)

# grao neutro para os materiais de cor lisa (media clara, so o relevo do concreto)
g = np.array(Image.open(os.path.join(DESTINO, "piso_cor.jpg")).convert("L"), float)
salvar(np.repeat((232 + (g - g.mean()) * 1.1)[..., None], 3, axis=2), "grao.jpg")

c = np.array(Image.open(os.path.join(DESTINO, "casca_cor.jpg")).convert("L"), float)
salvar(np.repeat((225 + (c - c.mean()) * 1.6)[..., None], 3, axis=2), "casca_grao.jpg")
