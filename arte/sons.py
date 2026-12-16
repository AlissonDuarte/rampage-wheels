"""Gera jogo/sons/*.wav. Tiros e recargas: gravacoes CC0 (ver jogo/sons/CREDITOS.md)
guardadas em arte/audio_fonte/; o resto e sintetizado aqui. Uso: python arte/sons.py"""
import os, subprocess, wave
import numpy as np
from scipy import signal

SR = 44100
AQUI = os.path.dirname(os.path.abspath(__file__))
FONTE = os.path.join(AQUI, "audio_fonte")
SAIDA = os.path.join(AQUI, "..", "jogo", "sons")
rng = np.random.default_rng(7)

def le(f):
    b = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(FONTE, f), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(b, np.float32).astype(np.float64)

def salva(nome, x, pico=0.9, fim=0.02):
    x = x.copy()
    n = min(int(fim * SR), len(x))
    if n: x[-n:] *= np.linspace(1, 0, n)
    x *= pico / (np.abs(x).max() + 1e-9)
    with wave.open(os.path.join(SAIDA, nome + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())

def t(dur): return np.arange(int(dur * SR)) / SR
def ruido(dur): return rng.uniform(-1, 1, int(dur * SR))
def filtro(x, corte, tipo="low", ordem=2):
    return signal.sosfilt(signal.butter(ordem, corte, tipo, fs=SR, output="sos"), x)

def soma(dur, *partes):
    """partes = (inicio em segundos, sinal, ganho)"""
    s = np.zeros(int(dur * SR))
    for ini, x, g in partes:
        i = int(ini * SR)
        n = min(len(x), len(s) - i)
        if n > 0: s[i:i + n] += x[:n] * g
    return s

def norm(x): return x / (np.abs(x).max() + 1e-9)

def disparo(f, instante, dur, grave=1.0):
    x = le(os.path.join("lib", "Prepared SFX Library", f))
    ini = int((instante - 0.15) * SR)
    trecho = x[max(ini, 0): ini + int((dur * grave + 0.3) * SR)]
    trecho = trecho[max(np.argmax(np.abs(trecho) > np.abs(trecho).max() * 0.15) - 80, 0):]
    if grave != 1.0:  # estica: som mais grave e pesado
        trecho = signal.resample(trecho, int(len(trecho) * grave))
    trecho = norm(trecho[:int(dur * SR)])
    return trecho * np.exp(-np.maximum(t(dur)[:len(trecho)] - dur * 0.35, 0) * 7 / dur)

def pancada(dur, f0, f1, queda):
    tt = t(dur)
    fase = 2 * np.pi * np.cumsum(f1 + (f0 - f1) * np.exp(-tt * 18)) / SR
    return np.sin(fase) * np.exp(-tt * queda)

def eco(x, dur, corte):
    """Versao distante: sem agudos, com rebatidas nas rochas e cauda."""
    ir = ruido(1.4) * np.exp(-t(1.4) * 4.2) * 0.05
    ir[0] = 1.0
    for atraso, g in ((0.11, 0.5), (0.27, 0.32), (0.46, 0.2)):
        ir[int(atraso * SR)] += g
    y = signal.fftconvolve(soma(dur, (0, x, 1.0)), ir)[:int(dur * SR)]
    return filtro(y, corte)

os.makedirs(SAIDA, exist_ok=True)

# espingarda pesada do tanque
for i, (f, q) in enumerate([("Mossberg/N_30P.wav", 1.7), ("Nova/O_21P.wav", 0.43), ("Model 12/K_22P.wav", 0.84)], 1):
    s = soma(0.9, (0, disparo(f, q, 0.9, 1.18), 1.0), (0, pancada(0.35, 150, 45, 13), 0.8))
    salva(f"escopeta_{i}", np.tanh(s * 1.6))
salva("escopeta_longe", eco(s, 1.8, 900), 0.8, 0.2)
# metralhadora do sedan: tiros curtos para aguentar 20 por segundo
for i, (f, q) in enumerate([("PPSh/P_30P.wav", 0.97), ("PPSh/P_30P.wav", 4.39), ("AR-15/D_32P.wav", 0.7), ("PPSh/P_32P.wav", 0.8)], 1):
    s = soma(0.28, (0, disparo(f, q, 0.28), 1.0), (0, pancada(0.12, 220, 90, 30), 0.35))
    salva(f"metralha_{i}", np.tanh(s * 1.4), 0.85)
salva("metralha_longe", eco(s, 1.1, 1300), 0.7, 0.2)

# lanca-foguetes, voo e explosoes
tt = t(1.1)
sopro = filtro(ruido(1.1), [250, 3500], "band") * np.minimum(tt / 0.02, 1) * np.exp(-tt * 3.2)
s = soma(1.1, (0, norm(sopro), 0.9), (0, pancada(0.5, 180, 50, 9), 0.8), (0, filtro(ruido(0.05), 2000, "high"), 0.3))
salva("foguete_tiro", np.tanh(s * 1.5))
salva("foguete_longe", eco(s, 1.8, 1100), 0.75, 0.2)
voo = filtro(ruido(1.2), [500, 2600], "band") * (1 + 0.25 * np.sin(2 * np.pi * 30 * t(1.2)))
n = int(0.2 * SR)  # emenda o fim no comeco para repetir sem estalo
voo[:n] = voo[:n] * np.linspace(0, 1, n) + voo[-n:] * np.linspace(1, 0, n)
salva("foguete_voo", voo[:-n], 0.6, 0.0)
for i in (1, 2):
    tt = t(2.2)
    corpo = filtro(ruido(2.2), 1400) * np.exp(-tt * 2.6)
    estalo = filtro(ruido(0.25), 1200, "high") * np.exp(-t(0.25) * 22)
    destroco = ruido(2.2) * (rng.random(len(tt)) > 0.996) * np.exp(-np.abs(tt - 0.5) * 3)
    s = soma(2.2, (0, norm(corpo), 1.0), (0, pancada(1.2, 110, 32, 3.5), 1.0), (0, norm(estalo), 0.7), (0, filtro(destroco, 900, "high"), 0.5))
    salva(f"explosao_{i}", np.tanh(s * 1.8), 0.95, 0.3)
salva("explosao_longe", eco(s, 3.0, 500), 0.85, 0.4)

# balas passando perto, ricochetes e impactos
for i in range(1, 5):
    dur = 0.26 + 0.03 * i
    tt = t(dur)
    f = (2600 + 300 * i) * np.exp(-tt * (4.0 + i)) + 500  # doppler: cai ao passar
    assobio = np.sin(2 * np.pi * np.cumsum(f) / SR) * 0.35 + filtro(ruido(dur), [900, 6000], "band")
    env = np.exp(-((tt - dur * 0.35) / (dur * 0.17)) ** 2)
    estalo = filtro(ruido(0.012), 2500, "high") * np.exp(-t(0.012) * 350)
    salva(f"passa_{i}", soma(dur, (0, assobio * env, 1.0), (dur * 0.3, estalo, 0.9)))
for i in range(1, 4):
    dur = 0.5
    tt = t(dur)
    f = (3400 - 450 * i) * (1 - 0.45 * tt / dur) * (1 + 0.04 * np.sin(2 * np.pi * (23 + 7 * i) * tt))
    zumbido = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt * 7)
    seco = filtro(ruido(0.03), 1500, "high") * np.exp(-t(0.03) * 150)
    salva(f"ricochete_{i}", soma(dur, (0, seco, 1.0), (0.008, zumbido, 0.6)))
    tt = t(0.3)
    lata = sum(np.sin(2 * np.pi * f0 * (1 + 0.07 * i) * tt) * np.exp(-tt * q) * g
               for f0, q, g in ((410, 22, 1.0), (1170, 30, 0.7), (2630, 45, 0.5), (4210, 70, 0.3)))
    salva(f"impacto_metal_{i}", soma(0.3, (0, lata, 0.6), (0, filtro(ruido(0.02), 1800, "high") * np.exp(-t(0.02) * 220), 1.0)))
    terra = filtro(ruido(0.25), 900 + 200 * i) * np.exp(-t(0.25) * 24)
    salva(f"impacto_areia_{i}", soma(0.3, (0, norm(terra), 1.0), (0, pancada(0.15, 130, 60, 30), 0.5),
                                    (0.02, filtro(ruido(0.2), 3000, "high") * np.exp(-t(0.2) * 20), 0.25)))
    pedra = filtro(ruido(0.15), [700, 5000], "band") * np.exp(-t(0.15) * 50)
    lascas = ruido(0.3) * (rng.random(int(0.3 * SR)) > 0.992) * np.exp(-t(0.3) * 12)
    salva(f"impacto_rocha_{i}", soma(0.3, (0, norm(pedra), 1.0), (0.03, filtro(lascas, 2000, "high"), 0.5)))

# recargas (cabem no tempo de cada arma) e cliques
def clip(f): return norm(le(os.path.join("recarga", f)))
rack = clip("ShotgunSounds/Rack.mp3")
carrega1, carrega2, bala = clip("clipload1.wav"), clip("clipload2.wav"), clip("singlebullet1.wav")
fuzil, troca, engatilha = clip("assaultriflereload1_0.wav"), clip("gunreload1.wav"), clip("shotguncock_0.wav")
salva("recarga_escopeta", soma(3.2, (0.1, carrega1, 0.8), (0.8, troca[:int(1.3 * SR)], 0.8), (2.45, rack[:int(0.7 * SR)], 1.0)), 0.85)
salva("recarga_metralha", soma(3.0, (0.15, fuzil[:int(2.0 * SR)], 0.9), (2.0, carrega2, 0.8), (2.4, engatilha[:int(0.55 * SR)], 1.0)), 0.85)
metal = sum(np.sin(2 * np.pi * f0 * t(0.4)) * np.exp(-t(0.4) * q) for f0, q in ((190, 14), (520, 20), (1330, 35)))
salva("recarga_foguete", soma(4.5, (0.2, norm(metal), 0.7), (0.9, troca[:int(1.6 * SR)], 0.8), (2.7, carrega1, 0.7),
                              (3.4, norm(metal), 0.9), (3.8, engatilha[:int(0.65 * SR)], 1.0)), 0.85)
salva("pronta", soma(0.25, (0, carrega2, 1.0), (0.08, bala, 0.6)), 0.6)
seco = soma(0.12, (0, filtro(ruido(0.01), 2000, "high") * np.exp(-t(0.01) * 400), 1.0),
            (0.035, filtro(ruido(0.012), 900, "high") * np.exp(-t(0.012) * 300), 0.6))
salva("vazio", seco, 0.6)
