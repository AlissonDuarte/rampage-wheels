"""Alarmes de pane (vida baixa), um por carro, sintetizados. Cada arquivo e uma volta inteira,
para tocar em laco. Uso: python arte/sons_alarme.py"""
import os
AQUI = os.path.dirname(os.path.abspath(__file__))
_f = open(os.path.join(AQUI, "sons.py"), encoding="utf-8").read()
exec(_f[:_f.index("os.makedirs(SAIDA")])  # mesmas ferramentas dos outros sons
rng = np.random.default_rng(53)

def onda(f, harmonicos):
    """f = frequencia (numero ou vetor); harmonicos = [(multiplo, ganho)], sem serrilhado."""
    fase = 2 * np.pi * np.cumsum(f) / SR
    return sum(g * np.sin(fase * m) for m, g in harmonicos)

def pulso(x, ataque=0.004, solta=0.012):
    a, s = int(ataque * SR), int(solta * SR)
    x = x.copy()
    x[:a] *= np.linspace(0, 1, a)
    x[-s:] *= np.linspace(1, 0, s)
    return x

QUADRADA = [(m, 1 / m) for m in (1, 3, 5, 7, 9, 11)]
SERRA = [(m, 1 / m) for m in range(1, 15)]

# Buggy: cigarra eletrica de carro velho, com o rele batendo: dois zumbidos e folga
def cigarra(dur):
    tt = t(dur)
    x = onda(np.full(len(tt), 415.0), QUADRADA) + 0.6 * onda(np.full(len(tt), 437.0), QUADRADA)
    x *= 0.65 + 0.35 * np.sign(np.sin(2 * np.pi * 46 * tt))  # contato tremendo
    x += filtro(ruido(dur), [1500, 5000], "band") * 0.35
    return pulso(filtro(x, [300, 4200], "band"))
salva("alarme_buggy", soma(0.9, (0.0, cigarra(0.17), 1.0), (0.25, cigarra(0.17), 1.0)), 0.8, 0.0)

# Tank: sirene grave de maquina em pane: duas notas roucas e uma batida metalica
def buzina(f0, dur):
    tt = t(dur)
    f = f0 * (1 - 0.12 * np.exp(-tt * 14))  # sobe ate a nota
    x = onda(f, SERRA) + 0.8 * onda(f * 1.012, SERRA) + 0.7 * onda(f * 0.5, QUADRADA)
    x = np.tanh(1.4 * x) * (0.85 + 0.15 * np.sin(2 * np.pi * 23 * tt))
    return pulso(filtro(x, 1900), 0.02, 0.05)
def chapa(dur):
    tt = t(dur)
    return sum(np.sin(2 * np.pi * f * tt) * np.exp(-tt * q) for f, q in ((523, 14), (839, 19), (1372, 26)))
salva("alarme_tanque", soma(1.3, (0.0, buzina(233.0, 0.46), 1.0), (0.54, buzina(175.0, 0.52), 1.0),
                            (0.0, chapa(0.3), 0.25), (0.54, chapa(0.3), 0.25)), 0.85, 0.0)

# Phantom: aviso de cabine de aviao: tres sinos limpos descendo
def sino(f, dur):
    tt = t(dur)
    x = onda(np.full(len(tt), f), [(1, 1.0), (2, 0.35), (3, 0.18)])
    return pulso(x * np.exp(-tt * 5.5), 0.006, 0.04)
salva("alarme_sedan", soma(1.15, (0.0, sino(988.0, 0.3), 1.0), (0.16, sino(784.0, 0.3), 1.0),
                           (0.32, sino(622.0, 0.5), 1.0)), 0.75, 0.0)

# Razor: radar travado no alvo: bipes cada vez mais juntos e um tom agudo
def bipe(f, dur):
    return pulso(onda(np.full(len(t(dur)), f), [(1, 1.0), (2, 0.25), (3, 0.12)]), 0.003, 0.008)
partes, ini = [], 0.0
for folga in (0.15, 0.125, 0.10, 0.08, 0.065):
    partes.append((ini, bipe(1760.0, 0.045), 1.0))
    ini += folga
partes.append((ini, bipe(2350.0, 0.26), 0.8))
salva("alarme_razor", soma(ini + 0.40, *partes), 0.7, 0.0)
