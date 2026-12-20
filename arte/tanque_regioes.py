"""Seleciona triangulos do chassi do tanque.glb por regiao 3D e devolve mascaras no atlas (UV) 2048x2048."""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
from PIL import Image, ImageDraw
from uv_mascaras import ler, acc

def triangulos(glb='jogo/modelos/tanque.glb', malha='chassi', prim=0):
    j, b = ler(glb)
    m = [x for x in j['meshes'] if x['name'] == malha][0]['primitives'][prim]
    pos = acc(j, b, m['attributes']['POSITION']); uv = acc(j, b, m['attributes']['TEXCOORD_0'])
    idx = acc(j, b, m['indices']).astype(int).reshape(-1, 3)
    nor = acc(j, b, m['attributes']['NORMAL'])
    return pos, uv, idx, nor

def mascara(pos, uv, idx, sel, tam=2048):
    img = Image.new('L', (tam, tam), 0); d = ImageDraw.Draw(img)
    for t in idx[sel]:
        d.polygon([(float(uv[k][0]) * tam, float(uv[k][1]) * tam) for k in t], fill=255)
    return img
