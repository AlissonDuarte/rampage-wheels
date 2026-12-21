"""Sirene de viatura por sintese (sem gravacao de terceiros): wail e yelp em laco.
Uso: python arte/sons_sirene.py"""
import os, wave
import numpy as np

SR = 22050
SAIDA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "jogo", "sons")

def sirene(periodo, ciclos, baixo=620.0, alto=1340.0):
    n = int(periodo * SR)
    t = np.arange(n * ciclos) / SR
    f = (baixo + alto) / 2 - (alto - baixo) / 2 * np.cos(2 * np.pi * t / periodo)
    fase = 2 * np.pi * np.cumsum(f) / SR
    fase *= np.round(fase[-1] / (2 * np.pi)) * 2 * np.pi / fase[-1]  # fecha o laco sem estalo
    # corneta: fundamental forte e um pouco de harmonicos impares
    x = np.tanh(1.8 * np.sin(fase)) + 0.18 * np.sin(3 * fase) + 0.07 * np.sin(2 * fase)
    return 0.6 * x / np.abs(x).max()

for nome, x in (("sirene_wail", sirene(3.2, 1)), ("sirene_yelp", sirene(0.32, 4))):
    with wave.open(os.path.join(SAIDA, nome + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print(nome, len(x) / SR, "s")
