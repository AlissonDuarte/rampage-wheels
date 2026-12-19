"""Sons v1 das esferas de poder, sintetizados. Uso: python arte/sons_poderes.py [pasta de saida]
Sem argumento grava em jogo/sons (so depois de aprovados)."""
import os, sys
AQUI = os.path.dirname(os.path.abspath(__file__))
_f = open(os.path.join(AQUI, "sons.py"), encoding="utf-8").read()
exec(_f[:_f.index("os.makedirs(SAIDA")])  # mesmas ferramentas dos outros sons
if len(sys.argv) > 1:
    SAIDA = os.path.abspath(sys.argv[1])
os.makedirs(SAIDA, exist_ok=True)
rng = np.random.default_rng(77)

# ------------------------------------------------------------------ ferramentas
def sen(f, dur, vib=0.0, vf=6.0):
    """Seno; f pode ser numero ou vetor (varredura)."""
    n = int(dur * SR)
    f = np.full(n, float(f)) if np.isscalar(f) else np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(f)), f)
    if vib: f = f * (1 + vib * np.sin(2 * np.pi * vf * t(dur)))
    return np.sin(2 * np.pi * np.cumsum(f) / SR)

def varre(f0, f1, dur, curva=1.0):
    k = np.linspace(0, 1, int(dur * SR)) ** curva
    return sen(f0 + (f1 - f0) * k, dur)

def harm(f, dur, partes):
    return sum(g * sen(np.asarray(f) * m, dur) for m, g in partes)

def cai(x, q):            # decai exponencial
    return x * np.exp(-t(len(x) / SR) * q)

def ataque(x, a=0.004, fim=0.015):
    x = x.copy(); n, m = int(a * SR), int(fim * SR)
    x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.linspace(1, 0, m)
    return x

def sino(f, dur, q=6.0):
    return cai(harm(f, dur, [(1, 1.0), (2.76, 0.45), (5.4, 0.22), (8.9, 0.1)]), q)

def clique(f=2800, dur=0.03, q=170):
    return cai(filtro(ruido(dur), [f * 0.6, f * 1.5], "band"), q) * 2.5

def ar(dur, lo, hi, forma=None):
    x = filtro(ruido(dur), [lo, hi], "band")
    return x * (forma if forma is not None else 1)

def rampa(dur, a, b):
    return np.linspace(a, b, int(dur * SR))

def caixa(dur, subida, queda):
    """envelope: sobe em 'subida' s e desce nos ultimos 'queda' s."""
    k = t(dur); e = np.minimum(k / max(subida, 1e-3), 1.0) * np.minimum((dur - k) / max(queda, 1e-3), 1.0)
    return np.clip(e, 0, 1)

def jun(*xs):
    """soma sinais de tamanhos diferentes (o menor e completado com silencio)."""
    y = np.zeros(max(len(x) for x in xs))
    for x in xs: y[:len(x)] += x
    return y

def inverso(x): return x[::-1].copy()

# ------------------------------------------------------------------ coleta (uma por cor) e extras
def coleta(nome, notas, timbre, passo=0.075):
    x = soma(passo * len(notas) + 0.5, *[(i * passo, timbre(f), 1.0) for i, f in enumerate(notas)])
    salva(nome, x, 0.8, 0.02)

coleta("poder_coleta_azul", [523, 659, 880], lambda f: jun(ataque(cai(harm(f, 0.3, [(1, 1), (2, .3)]) * (1 + .3 * np.sign(sen(40, .3))), 9)), clique(3500, .02, 220) * .3))
coleta("poder_coleta_vermelho", [165, 247, 330], lambda f: jun(ataque(cai(np.tanh(2 * harm(f, 0.3, [(1, 1), (2, .5), (3, .3)])), 8)), clique(1800, .03, 150) * .4))
coleta("poder_coleta_verde", [523, 659, 784, 1047], lambda f: sino(f, 0.5, 5.0) * .7, 0.07)
coleta("poder_coleta_roxo", [440, 554, 740], lambda f: ataque(cai(sen(f * (1 + 0.5 * sen(f * 1.5, 0.4)), 0.4, 0.02, 9) + 0.4 * sen(f * 1.51, 0.4), 6)))
coleta("poder_coleta_dourado", [523, 659, 784, 1047, 1319], lambda f: sino(f, 0.7, 4.0) + 0.35 * sino(f * 2.01, 0.7, 6.0), 0.06)
salva("poder_ignorada", jun(ataque(cai(sen(rampa(0.18, 170, 90), 0.18), 14)), clique(900, .04, 120) * .5), 0.6, 0.02)

# ------------------------------------------------------------------ azul
d = 0.95   # turbo
turb = ar(d, 300, 3500) * (rampa(d, 0.1, 1.0) ** 1.5) * caixa(d, .02, .35)
turbina = varre(500, 2600, d, 1.6) * 0.25 * caixa(d, .05, .3) + varre(120, 400, d, 1.2) * .35 * caixa(d, .05, .3)
salva("poder_turbo", norm(turb) * .8 + turbina, 0.85)

d = 0.5    # pulo
boing = sen(rampa(d, 180, 420) * (1 + 0.12 * np.sin(2 * np.pi * 14 * t(d)) * np.exp(-t(d) * 6)), d)
salva("poder_pulo", jun(cai(boing, 5.5), cai(sen(70, 0.12), 30) * .9), 0.85)

d = 1.1    # em chamas
fwoom = filtro(ruido(d), [60, 900], "band") * caixa(d, .015, .5) * (1 + rampa(d, 2.0, 0)) 
crep = sum(soma(d, (rng.uniform(.1, d - .1), cai(ruido(.04), 160), rng.uniform(.3, 1))) for _ in range(18))
sopro_ = filtro(ruido(d), [1500, 6000], "band") * caixa(d, .03, .5) * .35
salva("poder_em_chamas", norm(fwoom) * .9 + crep * .5 + sopro_ + soma(d, (0, cai(sen(55, .3), 9), 1.1)), 0.9)

d = 1.2    # fantasma
v1 = sen(rampa(d, 300, 620), d, 0.02, 5) ; v2 = sen(rampa(d, 450, 930), d, 0.02, 5.5)
tre = 0.65 + 0.35 * np.sin(2 * np.pi * 7 * t(d))
ar_ = ar(d, 2500, 9000) * 0.12 * caixa(d, .3, .6)
x = (v1 * .5 + v2 * .35) * tre * caixa(d, .15, .6) + ar_
x = x + 0.4 * np.roll(x, int(.18 * SR)) + 0.2 * np.roll(x, int(.36 * SR))
salva("poder_fantasma", x, 0.75, 0.05)

# ------------------------------------------------------------------ vermelho
d = 0.6    # municao extra: pente entra, ferrolho puxa
salva("poder_municao_extra", soma(d, (0.0, jun(clique(1500, .05, 90) * 1.1, cai(sen(180, .08), 40) * .5), 1), (.18, clique(2600, .03, 160), .9), (.34, clique(1100, .06, 80) * 1.2, 1), (.43, clique(3200, .025, 200), .8)), 0.9)

d = 0.75   # recarga rapida: clicks acelerando + zumbido subindo
tempos = np.cumsum([0.0] + [0.14 * 0.82 ** i for i in range(8)])
cl = soma(d, *[(tt, clique(2400 + 140 * i, .02, 220), .9) for i, tt in enumerate(tempos) if tt < d - .05])
whirr = varre(300, 1700, d, 1.5) * 0.22 * caixa(d, .05, .1)
salva("poder_recarga_rapida", cl + whirr, 0.85)

d = 0.85   # tiro forte: carga eletrica + estalo
car = harm(rampa(d - .1, 200, 1500) ** 1.0, d - .1, [(1, 1), (2, .5), (3, .33)]) * rampa(d - .1, .15, 1)
car = np.concatenate([car * .4, np.zeros(int(.1 * SR))])
est = soma(d, (d - .12, cai(ruido(.12), 38) * 1.8 + cai(sen(95, .12), 22) * 1.2, 1.0))
salva("poder_tiro_forte", car + est + soma(d, *[(rng.uniform(.1, d - .15), cai(ruido(.015), 400), .5) for _ in range(12)]), 0.9)

d = 0.7    # granadas: pino e arremesso
pino = jun(sino(3300, .25, 14) * .6, clique(4200, .01, 400) * .6)
rol = ar(.45, 600, 3200) * caixa(.45, .06, .3) * .5
salva("poder_granadas", soma(d, (0, pino, 1), (.12, clique(1000, .04, 100), .9), (.22, rol, 1.0)), 0.85)

# ------------------------------------------------------------------ verde
d = 1.0    # reparo: chave de catraca + ding
rat = soma(d, *[(0.07 * i, clique(2200 + 300 * (i % 2), .02, 230), .8) for i in range(4)])
salva("poder_reparo", soma(d, (0, rat, 1), (.3, sino(1568, .7, 5) * .8, 1), (.34, sino(2093, .6, 6) * .4, 1)), 0.85)

d = 1.0    # escudo: energia ligando
hum = (sen(110, d, .01, 4) + .6 * sen(220, d, .01, 5.5) + .3 * sen(330, d)) * caixa(d, .35, .25)
vidro = harm(rampa(d, 900, 2600), d, [(1, .3), (1.5, .25)]) * rampa(d, 0, 1) * caixa(d, .3, .25) * .35
salva("poder_escudo", hum * .6 + vidro + soma(d, (0.55, sino(1760, .45, 7) * .5, 1)), 0.8, 0.05)
salva("poder_escudo_absorve", jun(ataque(cai(sen(rampa(.25, 760, 420), .25), 16)) * .9, cai(filtro(ruido(.25), [800, 4000], "band"), 30) * .6, sino(2200, .3, 18) * .25), 0.75)
quebra = sum(soma(.7, (rng.uniform(0, .25), cai(ataque(sen(rng.uniform(2500, 6500), .3), 0.002), rng.uniform(12, 30)), rng.uniform(.2, .7))) for _ in range(26))
salva("poder_escudo_quebra", quebra + cai(filtro(ruido(.7), 6000, "high"), 8) * .5 + soma(.7, (0, cai(ruido(.1), 40) * 1.2, 1)), 0.85)

d = 0.9    # nitro cheio: gas pressurizado
hiss = filtro(ruido(d), 2500, "high") * caixa(d, .01, .45) * (1 + rampa(d, 1.2, 0))
bolha = sum(soma(d, (rng.uniform(0.0, .5), cai(sen(rampa(.05, rng.uniform(200, 320), rng.uniform(500, 800)), .05), 35), .5)) for _ in range(7))
salva("poder_nitro_cheio", norm(hiss) * .8 + bolha + soma(d, (0, cai(sen(90, .12), 25), 1.0)), 0.85)

d = 0.95   # reforco: armadura fecha + acorde quente
clank = jun(clique(900, .07, 70) * 1.4, cai(sen(140, .15), 22), sino(520, .4, 12) * .4)
acorde = (sen(131, d) + .8 * sen(196, d) + .6 * sen(262, d) + .3 * sen(392, d)) * caixa(d, .08, .5) * rampa(d, .2, 1)
salva("poder_reforco", soma(d, (0, clank, 1)) + soma(d, (.15, acorde[:int((d - .15) * SR)], .35)), 0.85)

# ------------------------------------------------------------------ roxo
d = 0.65   # troca de lugar: zap duplo
z1 = varre(2400, 300, .22, .8) * caixa(.22, .003, .05)
z2 = varre(300, 2400, .22, .8) * caixa(.22, .003, .05)
salva("poder_troca_lugar", soma(d, (0, jun(z1, .4 * clique(5000, .02, 200)), 1), (.3, z2, 1), (.3, cai(ruido(.12), 40) * .6, 1)), 0.8)

d = 0.9    # tiro inversor: succao ao contrario e "pew"
pew = jun(varre(1800, 220, .25, .6) * caixa(.25, .002, .1), cai(ruido(.08), 55) * .6)
succ = inverso(pew * 1.0)
salva("poder_tiro_inversor", soma(d, (0, succ, .8), (.32, pew, 1), (.4, succ, .5)), 0.85)

d = 1.2    # baixa gravidade: flutuar
f = np.concatenate([np.linspace(650, 240, int(d * SR * .8)), np.linspace(240, 190, int(d * SR) - int(d * SR * .8))])
x = sen(f, d, .035, 4.5) * caixa(d, .1, .7) * .7 + sen(f * 1.5, d, .03, 3) * caixa(d, .2, .6) * .3
x += ar(d, 1500, 5000) * caixa(d, .3, .6) * .08
salva("poder_baixa_gravidade", x + .35 * np.roll(x, int(.2 * SR)), 0.75, 0.05)

d = 1.3    # iscas: sonar
ping = cai(sen(1250, .6), 7) * .8
salva("poder_iscas", soma(d, (0, ping, 1), (.38, ping, .45), (.76, ping, .22)), 0.8)

# ------------------------------------------------------------------ dourado
d = 1.1    # cortina de fumaca: lata de gas e nuvem
psh = ar(d, 900, 6500) * caixa(d, .015, .65) * (1 + rampa(d, 1.0, .0))
lata = jun(clique(700, .06, 70) * .9, cai(sen(rampa(.1, 300, 160), .1), 30) * .7)
salva("poder_cortina_fumaca", norm(psh) * .85 + soma(d, (0, lata, 1)), 0.85)

d = 1.4    # sobrecarga: carga grande, boom e brilho
c1 = harm(rampa(.9, 80, 900), .9, [(1, 1), (2, .5), (3, .3), (4, .2)]) * rampa(.9, .1, 1) * .35
sub = cai(sen(rampa(.5, 70, 38), .5), 5) * 1.3
brilho = jun(sino(1047, .9, 4), .6 * sino(1568, .9, 5), .4 * sino(2093, .8, 6))
salva("poder_sobrecarga", soma(d, (0, c1, 1), (.88, jun(sub, cai(ruido(.2), 20) * 1.2), 1), (.9, brilho, .5)), 0.9, 0.05)
# ------------------------------------------------------------------ mesmo volume para todos
ALVO = -15.0  # dB RMS do trecho mais forte; coleta e extras ficam um pouco abaixo
EXTRAS = {"poder_ignorada": -6.0, "poder_escudo_absorve": -2.0}
for arq in sorted(os.listdir(SAIDA)):
    if not arq.startswith("poder_") or not arq.endswith(".wav"):
        continue
    with wave.open(os.path.join(SAIDA, arq)) as w:
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768.0
    j = min(int(0.3 * SR), len(x))
    c = np.concatenate([[0], np.cumsum(x ** 2)])
    forte = 10 * np.log10((c[j:] - c[:-j]).max() / j + 1e-12)
    ganho = 10 ** ((ALVO + EXTRAS.get(arq[:-4], -2.0 if "coleta" in arq else 0.0) - forte) / 20)
    ganho = min(ganho, 0.95 / (np.abs(x).max() + 1e-9))
    y = x * ganho
    with wave.open(os.path.join(SAIDA, arq), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((y * 32767).astype("<i2").tobytes())
print("ok", len([a for a in os.listdir(SAIDA) if a.startswith("poder_")]), "sons em", SAIDA)
