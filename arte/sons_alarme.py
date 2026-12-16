"""Alarmes de pane (vida baixa), um por carro, a partir das gravacoes entregues pelo dono em
arte/audio_fonte/alarmes/. Corta o silencio, fecha o laco em ciclos inteiros e iguala o volume.
Uso: python arte/sons_alarme.py"""
import os
AQUI = os.path.dirname(os.path.abspath(__file__))
_f = open(os.path.join(AQUI, "sons.py"), encoding="utf-8").read()
exec(_f[:_f.index("os.makedirs(SAIDA")])  # mesmas ferramentas dos outros sons

NIVEL = -16.0  # dB RMS do trecho mais forte: acima dos ataques a media distancia, abaixo dos de perto
EMENDA = int(0.02 * SR)

def forte(x):
    y = filtro(x, 150, "high") ** 2
    n = int(0.3 * SR)
    c = np.concatenate([[0], np.cumsum(y)])
    return 10 * np.log10((c[n:] - c[:-n]).max() / n)

for origem, nome in (("bug", "buggy"), ("tank", "tanque"), ("sedan", "sedan"), ("razor", "razor")):
    x = le(os.path.join("alarmes", origem + "_alarm.mp3"))
    passo = SR // 100
    env = np.sqrt(np.array([np.mean(x[i:i + passo] ** 2) for i in range(0, len(x) - passo, passo)]))
    vivo = np.nonzero(env > env.max() * 0.08)[0]
    ini = vivo[0] * passo
    cheio = np.nonzero(env > env.max() * 0.25)[0][-1] * passo  # antes de a gravacao ir sumindo
    # duracao do ciclo: onde o desenho do volume mais se repete
    e = env[vivo[0]: cheio // passo] - env[vivo[0]: cheio // passo].mean()
    ac = np.array([np.dot(e[:-k], e[k:]) / (len(e) - k) for k in range(30, min(160, len(e) // 2))])
    ciclo = (30 + int(np.argmax(ac))) * passo
    usavel = min(cheio - ini, int(8.0 * SR), len(x) - ini - EMENDA)
    dur = (usavel // ciclo) * ciclo
    y = x[ini: ini + dur].copy()
    k = np.linspace(0, np.pi / 2, EMENDA)  # o que vem depois do corte entra no comeco: sem estalo
    y[:EMENDA] = y[:EMENDA] * np.sin(k) + x[ini + dur: ini + dur + EMENDA] * np.cos(k)
    y *= 10 ** ((NIVEL - forte(y)) / 20)
    pico = np.abs(y).max()
    salva("alarme_" + nome, y, min(pico, 0.95), 0.0)
    print(f"{nome}: ciclo {ciclo / SR:.2f} s, laco {dur / SR:.2f} s, pico {20 * np.log10(pico):.1f} dB")
