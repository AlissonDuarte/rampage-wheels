"""Sons do quarto carro: motor do Nissan GT-R R35 (gravacao CC BY 3.0, ver jogo/sons/CREDITOS.md)
e lanca-chamas (sintetizado). Uso: python arte/sons_razor.py"""
import os
AQUI = os.path.dirname(os.path.abspath(__file__))
_f = open(os.path.join(AQUI, "sons.py"), encoding="utf-8").read()
exec(_f[:_f.index("os.makedirs(SAIDA")])  # mesmas ferramentas dos outros sons
rng = np.random.default_rng(41)

# ------------------------------------------------------------------ motor
gtr = filtro(le(os.path.join("cc", "gtr_r35_fiexhaust.opus")), 32, "high")

def emenda(x, m):
    m, n = int(m * SR), len(x) - int(m * SR)
    k = np.linspace(0, np.pi / 2, m)
    x = x.copy()
    x[:m] = x[:m] * np.sin(k) + x[n:] * np.cos(k)
    return x[:n]

def crista(x, f0, f1, passo=0.02, jan=0.12):
    """Frequencia de explosao do V6 ao longo do tempo (a linha mais forte perto da reta f0 -> f1)."""
    n, saida = int(jan * SR), []
    for c in np.arange(jan / 2, len(x) / SR - jan / 2, passo):
        s = x[int(c * SR) - n // 2:][:n] * np.hanning(n)
        S = np.abs(np.fft.rfft(s, 1 << 17)); f = np.fft.rfftfreq(1 << 17, 1 / SR)
        alvo = f0 + (f1 - f0) * c / (len(x) / SR)
        m = np.abs(f - alvo) < 22
        saida.append((c, f[m][np.argmax(S[m])]))
    c, f = np.array(saida).T
    return np.polyval(np.polyfit(c, f, 4), np.arange(len(x)) / SR)

def achata(x, f0, f1, fixo):
    """Puxada de marcha gravada com o giro subindo: estica e encolhe ate ficar num giro so."""
    f = crista(x, f0, f1)
    fase = np.cumsum(f) / SR          # voltas do motor desde o comeco
    tempo = np.interp(np.arange(0, fase[-1], fixo / SR), fase, np.arange(len(x)) / SR)
    y = np.interp(tempo * SR, np.arange(len(x)), x)
    # nivel igual do comeco ao fim
    env = np.sqrt(filtro(np.pad(y ** 2, (SR, 0), mode="edge"), 2.0, ordem=1)[SR:] + 1e-6)
    return y / env

# acelerando: 4a puxada do video, de ~4900 a ~6700 rpm, presa em 280 Hz (5600 rpm)
forte = achata(gtr[int(199.15 * SR): int(201.15 * SR)], 244, 338, 280.0)
n = round((len(forte) / SR - 0.3) * 280 / 6) * 6  # volta inteira: a emenda nao bate
forte = emenda(forte[: int((n / 280 + 0.3) * SR)], 0.3)
# soma a propria volta, atrasada meia repeticao em ciclos inteiros: o timbre fica parelho e nao "pulsa"
forte = norm(forte + np.roll(forte, round(n / 12) * 6 * SR // 280))
salva("motor_razor", forte, 0.85, 0.0)
# marcha lenta, parado
lento = emenda(gtr[int(236.1 * SR): int(238.75 * SR)], 0.3)
salva("motor_razor_lento", lento, 0.75, 0.0)

# ------------------------------------------------------------------ lanca-chamas
def sopro(dur):
    """Fogo sob pressao: ronco grave que tremula, corpo rouco e um chiado de gas por cima."""
    n = int(dur * SR)
    treme = filtro(rng.uniform(-1, 1, n), 13.0); treme = 1 + 0.5 * treme / (np.abs(treme).max() + 1e-9)
    rajada = filtro(rng.uniform(-1, 1, n), 5.0); rajada = 1 + 0.35 * rajada / (np.abs(rajada).max() + 1e-9)
    grave = norm(filtro(rng.uniform(-1, 1, n), [38, 170], "band")) * treme
    corpo = norm(filtro(rng.uniform(-1, 1, n), [170, 900], "band")) * treme * rajada
    gas = norm(filtro(rng.uniform(-1, 1, n), [1800, 7500], "band")) * rajada
    estalos = filtro(rng.uniform(-1, 1, n) * (rng.random(n) > 0.9993), 1400, "high")
    return np.tanh((grave * 1.0 + corpo * 0.85 + gas * 0.16 + norm(estalos) * 0.12) * 1.7)

salva("chama_sopro", emenda(sopro(3.4), 0.4), 0.85, 0.0)
# acender: estalo da faisca, golfada e o "vuf" grave
d = 0.75
acende = soma(d, (0.0, filtro(rng.uniform(-1, 1, int(0.02 * SR)), 2500, "high") * np.exp(-t(0.02) * 250), 0.5),
              (0.02, pancada(0.6, 120, 42, 6.0), 0.9),
              (0.015, sopro(0.7) * np.minimum(t(0.7) / 0.05, 1) * np.exp(-t(0.7) * 4.5), 1.1))
salva("chama_acende", np.tanh(norm(acende) * 1.6), 0.9, 0.15)
# apagar: o fogo morre e sobra o gas
d = 0.9
apaga = sopro(d) * np.exp(-t(d) * 6.0) + 0.35 * norm(filtro(rng.uniform(-1, 1, int(d * SR)), [2500, 9000], "band")) * np.exp(-t(d) * 4.0)
salva("chama_apaga", apaga, 0.6, 0.3)
# recarga: valvula solta o gas, tambor novo entra, pressao sobe e trava
metal = lambda fs, q, d: sum(np.sin(2 * np.pi * f * t(d)) * np.exp(-t(d) * q * (1 + i * 0.4)) for i, f in enumerate(fs))
chiado = norm(filtro(rng.uniform(-1, 1, int(0.7 * SR)), [1500, 8000], "band")) * np.exp(-t(0.7) * 4)
sobe = norm(filtro(rng.uniform(-1, 1, int(0.8 * SR)), [900, 5000], "band")) * np.linspace(0, 1, int(0.8 * SR)) ** 1.5
salva("recarga_chama", soma(2.6, (0.05, chiado, 0.6), (0.85, norm(metal((210, 560, 1340), 16, 0.5)), 0.9), (0.90, pancada(0.25, 140, 60, 18), 0.8),
                            (1.45, sobe, 0.4), (2.25, norm(metal((480, 1250, 2900), 30, 0.3)), 0.9)), 0.8)
# dentes cravando na lataria: rasgo de metal depois da pancada
rasgo = norm(filtro(rng.uniform(-1, 1, int(0.55 * SR)), [700, 5200], "band") * (0.5 + 0.5 * signal.square(2 * np.pi * np.cumsum(np.linspace(95, 38, int(0.55 * SR))) / SR, 0.35))) * np.exp(-t(0.55) * 5)
salva("dentes", np.tanh(soma(0.9, (0, norm(metal((165, 430, 1010, 2270), 13, 0.8)), 0.9), (0, pancada(0.35, 150, 48, 10), 1.0), (0.03, rasgo, 0.8)) * 1.5), 0.92, 0.1)
