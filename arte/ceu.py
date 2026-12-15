# Reduz o ceu HDR do pacote e informa onde esta o sol. Uso: blender -b --python arte/ceu.py -- origem.hdr destino.hdr
import bpy, sys, numpy as np
origem, destino = sys.argv[sys.argv.index("--") + 1:]
im = bpy.data.images.load(origem)
im.scale(2048, 1024)
a = np.array(im.pixels[:], dtype=np.float32).reshape(1024, 2048, 4)[::-1]  # linha 0 = alto
lum = a[..., :3] @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
j, i = np.unravel_index(np.argmax(lum), lum.shape)
print("SOL u=%.3f v=%.3f max=%.1f media=%.3f" % (i / 2048, j / 1024, lum.max(), lum.mean()))
im.filepath_raw = destino
im.file_format = "HDR"
im.save()
