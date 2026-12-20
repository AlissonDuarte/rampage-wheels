"""Ícone transparente da renderização Workbench. Mesmo formato das demais skins."""
from PIL import Image,ImageEnhance
import sys
im=Image.open(sys.argv[1]).convert('RGBA')
im=im.crop(im.getbbox())
im=ImageEnhance.Brightness(im).enhance(1.65)
im.thumbnail((267,210),Image.Resampling.LANCZOS)
out=Image.new('RGBA',(271,214))
out.alpha_composite(im,((271-im.width)//2,(214-im.height)//2))
out.save(sys.argv[2])