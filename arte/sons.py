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

# Armas: gravacoes entregues pelo dono do projeto (audio_fonte/dono/)
def trecho(f, ini, dur, cauda=0.12):
    x = le(os.path.join("dono", f))[int(ini * SR): int((ini + dur) * SR)].copy()
    n = min(int(cauda * SR), len(x))
    x[-n:] *= np.linspace(1, 0, n)
    return norm(x)

def rebote(x, dur):
    """So o eco que sobra depois do tiro: poucas rebatidas e uma cauda curta, sem agudos."""
    sorte = np.random.default_rng(11) # proprio, para nao mudar os outros sons
    ir = sorte.uniform(-1, 1, int(0.9 * SR)) * np.exp(-t(0.9) * 5.5) * 0.03
    ir[:int(0.04 * SR)] = 0.0
    for atraso, g in ((0.09, 0.5), (0.19, 0.32), (0.33, 0.2), (0.5, 0.12)):
        ir[int(atraso * SR)] += g
    y = signal.fftconvolve(x, ir)
    y = filtro(np.pad(y, (0, max(int(dur * SR) - len(y), 0)))[:int(dur * SR)], 2200)
    return norm(y)

def com_eco(x, dur):
    return norm(soma(dur, (0, x, 1.0), (0, rebote(x, dur), 0.22)))

s = trecho("SHOTGUN.mp3", 0.19, 1.5, 0.3)  # tanque
for i in (1, 2, 3):
    salva(f"escopeta_{i}", com_eco(s, 2.1), fim=0.3)
salva("escopeta_longe", eco(s, 2.0, 900), 0.8, 0.2)
# sedan: a rajada e cortada em tiros soltos, um para cada bala do jogo
for i, ini in enumerate((0.045, 0.145, 0.265, 0.395), 1):
    s = trecho("machine_gun_sound_v2.mp3", ini, 0.24, 0.1)
    salva(f"metralha_{i}", s, 0.85)
salva("metralha_longe", eco(s, 1.1, 1300), 0.7, 0.2)
salva("metralha_cauda", rebote(s, 1.1), 0.26, 0.3)  # toca uma vez, quando a rajada para

# buggy: o mesmo arquivo traz o disparo (comeco) e a explosao do foguete (depois de 1,7 s)
s = trecho("RPG.mp3", 0.22, 1.4, 0.35)
salva("foguete_tiro", com_eco(s, 2.0), fim=0.3)
salva("foguete_longe", eco(s, 1.8, 1100), 0.75, 0.2)
s = trecho("RPG.mp3", 1.68, 2.3, 0.5)
# estouro mais forte: estalo seco, pancada grave e os estilhacos tilintando depois
sorte = np.random.default_rng(23)
def branco(dur): return sorte.uniform(-1, 1, int(dur * SR))
estalo = filtro(branco(0.2), 1800, "high") * np.exp(-t(0.2) * 28)
partes = [(0, s, 1.0), (0, norm(estalo), 0.9), (0.0, pancada(1.4, 100, 26, 3.0), 1.1)]
for _ in range(38):
    f0 = sorte.uniform(1400, 6500)
    ping = np.sin(2 * np.pi * f0 * t(0.12)) * np.exp(-t(0.12) * sorte.uniform(30, 70))
    partes.append((0.12 + 1.5 * sorte.random() ** 1.6, ping, sorte.uniform(0.08, 0.3)))
salva("foguete_explode", np.tanh(norm(soma(2.3, *partes)) * 2.4), 0.98, 0.3)
salva("foguete_explode_longe", eco(s, 3.0, 600), 0.85, 0.4)

voo = filtro(ruido(1.2), [500, 2600], "band") * (1 + 0.25 * np.sin(2 * np.pi * 30 * t(1.2)))
n = int(0.2 * SR)  # emenda o fim no comeco para repetir sem estalo
voo[:n] = voo[:n] * np.linspace(0, 1, n) + voo[-n:] * np.linspace(1, 0, n)
salva("foguete_voo", voo[:-n], 0.6, 0.0)
rng.random(2 * (3 * int(2.2 * SR) + int(0.25 * SR)))  # mantem os ruidos abaixo como eram

# carro destruido: os 5 s da gravacao sao cortados em 4 (o resto e quase silencio)
s = trecho("car_crash.mp3", 0.0, 4.0, 1.0)
salva("explosao", s, 0.95)
salva("explosao_longe", eco(s, 4.2, 700), 0.85, 0.6)

# motores (tambem gravacoes do dono): um trecho estavel, com o fim emendado no comeco para repetir
def laco(f, ini, dur, emenda=0.25):
    x = le(os.path.join("dono", f))[int(ini * SR): int((ini + dur + emenda) * SR)].copy()
    n, m = len(x) - int(emenda * SR), int(emenda * SR)
    k = np.linspace(0, np.pi / 2, m)
    x[:m] = x[:m] * np.sin(k) + x[n:] * np.cos(k)
    return x[:n]

for nome, f, ini, dur, pico in (("motor_tanque", "tank_mov.mp3", 1.0, 8.0, 0.8),
                                ("motor_buggy", "buggy_mov.mp3", 5.0, 2.7, 0.8),
                                ("motor_buggy_lento", "buggy_mov.mp3", 23.0, 2.5, 0.7)):
    salva(nome, laco(f, ini, dur), pico, 0.0)

# sedan: V8 calmo e encorpado (pacote VitaVehicle / G-RCP2, muscle_v8), sem agudos e com folga no volume
for nome, f, corte, pico in (("motor_sedan_lento", "1.ogg", 1100, 0.55), ("motor_sedan", "2.ogg", 1700, 0.62)):
    x = laco(os.path.join("..", "grcp2", "muscle_v8", f), 0.5, 6.0, 0.5)
    volta = np.tile(x, 3)  # filtra com vizinhos para a emenda continuar sem estalo
    volta = filtro(filtro(volta, 35, "high"), corte)
    salva(nome, volta[len(x): 2 * len(x)], pico, 0.0)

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

# batida entre carros (gravacao do dono)
salva("batida_carro", trecho("car_shock.mp3", 0.0, 1.45, 0.4), 0.95)
# ouvido zumbindo depois de levar um foguete
tt = t(2.4)
salva("zumbido", (np.sin(2 * np.pi * 3350 * tt) + 0.6 * np.sin(2 * np.pi * 3383 * tt)) * np.minimum(tt * 40, 1) * np.exp(-tt * 1.5), 0.6, 0.3)
# freio (sintetizado, mantido como reserva) e sons mecanicos/pneus do pacote VitaVehicle / G-RCP2
sorte = np.random.default_rng(31)
tt = t(1.45)
chao = filtro(sorte.uniform(-1, 1, len(tt)), [900, 4200], "band")
guincho = sum(np.sin(2 * np.pi * np.cumsum(f0 * (1 + 0.012 * np.sin(2 * np.pi * v * tt))) / SR) * g
              for f0, v, g in ((1870, 7, 1.0), (2240, 11, 0.6), (3720, 9, 0.25)))
x = norm(chao) * 0.8 + norm(guincho) * (0.35 + 0.15 * np.sin(2 * np.pi * 5 * tt))
m = int(0.25 * SR)
n = len(x) - m
k = np.linspace(0, np.pi / 2, m)
x[:m] = x[:m] * np.sin(k) + x[n:] * np.cos(k)
salva("freio", x[:n], 0.7, 0.0)

def laco_sinal(sinal, ini, dur, emenda=0.22):
    x = sinal[int(ini * SR): int((ini + dur + emenda) * SR)].copy()
    n2, m2 = len(x) - int(emenda * SR), int(emenda * SR)
    k2 = np.linspace(0, np.pi / 2, m2)
    x[:m2] = x[:m2] * np.sin(k2) + x[n2:] * np.cos(k2)
    return norm(x[:n2])

grcp = os.path.join(FONTE, "grcp2")
if os.path.isdir(grcp):
    # pipoco real de escapamento ao aliviar o acelerador em giro alto
    bf = norm(le(os.path.join("grcp2", "mech", "backfire.ogg")))
    salva("escape_estouro", bf[:int(0.46 * SR)], 0.88, 0.08)

    # assobio da turbina enchendo sob carga / nitro
    sp = le(os.path.join("grcp2", "mech", "spool.ogg"))
    salva("turbo_enchendo", laco_sinal(sp, 0.02, 0.82, 0.16), 0.65, 0.0)

    # valvula de alivio (blow-off) curta ao trocar marcha sob pressao ou soltar o gas
    bl = norm(le(os.path.join("grcp2", "mech", "blow.ogg"))[int(0.4 * SR): int(0.82 * SR)])
    wl = norm(le(os.path.join("grcp2", "mech", "whine_low.ogg"))[:len(bl)])
    tb = np.arange(len(bl)) / SR
    env_b = np.minimum(tb / 0.014, 1.0) * np.exp(-tb * 9.0)
    salva("turbo_alivio", norm((bl * 0.82 + wl * 0.28) * env_b), 0.78, 0.08)

    # zunido mecanico da transmissao / diferencial sob torque
    wl_l = laco_sinal(le(os.path.join("grcp2", "mech", "whine_low.ogg")), 0.2, 2.2, 0.25)
    wh_l = laco_sinal(le(os.path.join("grcp2", "mech", "whine_high.ogg")), 0.2, 2.2, 0.25)
    salva("transmissao", norm(wl_l * 0.7 + wh_l * 0.45), 0.6, 0.0)

    # cantada real de pneu no asfalto e atrito em terra/areia/neve
    p_asf = laco_sinal(le(os.path.join("grcp2", "tyre", "peel1.ogg")), 0.4, 2.2, 0.25)
    r_asf = laco_sinal(le(os.path.join("grcp2", "tyre", "roll1.ogg")), 0.4, 2.2, 0.25)
    salva("pneu_asfalto", norm(p_asf * 0.72 + r_asf * 0.42), 0.78, 0.0)
    p_ter = laco_sinal(le(os.path.join("grcp2", "tyre", "offroad.ogg")), 0.4, 2.4, 0.25)
    salva("pneu_terra", p_ter, 0.75, 0.0)

# batida amortecida da suspensao e pneus ao pousar de salto
sorte_p = np.random.default_rng(43)
tp = t(0.32)
mola = pancada(0.32, 125, 38, 13.0) * 0.9 + filtro(sorte_p.uniform(-1, 1, len(tp)), [180, 1400], "band") * np.exp(-tp * 22.0) * 0.55
salva("pouso_carro", norm(mola), 0.85, 0.06)

# impactos reais de bala em metal (gravacoes CC0 de metal_cc0/):
# - impacto_metal_1..3: tiro batendo em outro carro ou conteiner (perspectiva externa)
# - bala_lataria_1..5: tiro batendo no carro do jogador (estalo no aco + chapa da lataria + soco seco)
metal_dir = os.path.join(FONTE, "metal_cc0")
if os.path.isdir(metal_dir):
    def corta_ataque(caminho, vel=1.0, dur=0.22):
        x = le(os.path.join("metal_cc0", caminho))
        i0 = max(int(np.argmax(np.abs(x) > np.abs(x).max() * 0.08)) - 8, 0)
        x = x[i0:]
        if vel != 1.0:
            x = signal.resample(x, max(int(len(x) / vel), 64))
        n_am = int(dur * SR)
        if len(x) < n_am:
            x = np.pad(x, (0, n_am - len(x)))
        return norm(x[:n_am])

    pares_lataria = (
        ("metal_hit_01.ogg", "metal_sheet_05.ogg", 1.06, 1.24, 195, 68),
        ("metal_hit_04.ogg", "metal_sheet_01.ogg", 1.00, 1.32, 175, 62),
        ("metal_hit_03.ogg", "metal_sheet_04.ogg", 1.12, 1.20, 210, 74),
        ("metal_hit_05.ogg", "metal_sheet_02.ogg", 0.96, 1.36, 185, 65),
        ("metal_hit_01.ogg", "metal_sheet_06.ogg", 1.16, 1.42, 168, 58),
    )
    tb = t(0.22)
    for idx, (arq_hit, arq_chapa, v_hit, v_chapa, f_ini, f_fim) in enumerate(pares_lataria, 1):
        aco = filtro(corta_ataque(arq_hit, v_hit, 0.22), 950, "high") * np.exp(-tb * 26.0)
        chapa = filtro(corta_ataque(arq_chapa, v_chapa, 0.22), [360, 7200], "band") * np.exp(-tb * 15.5)
        soco = pancada(0.22, f_ini, f_fim, 42.0)
        mistura = norm(aco) * 0.95 + norm(chapa) * 0.80 + soco * 0.42
        salva(f"bala_lataria_{idx}", np.tanh(norm(mistura) * 1.45), 0.94, 0.03)

    pares_ext = (
        ("metal_hit_01.ogg", "metal_sheet_04.ogg", 1.04, 1.28),
        ("metal_hit_04.ogg", "metal_sheet_05.ogg", 1.10, 1.22),
        ("metal_hit_05.ogg", "metal_sheet_01.ogg", 0.98, 1.34),
    )
    te = t(0.20)
    for idx, (arq_hit, arq_chapa, v_hit, v_chapa) in enumerate(pares_ext, 1):
        aco = filtro(corta_ataque(arq_hit, v_hit, 0.20), 1100, "high") * np.exp(-te * 28.0)
        chapa = filtro(corta_ataque(arq_chapa, v_chapa, 0.20), [450, 7500], "band") * np.exp(-te * 17.0)
        salva(f"impacto_metal_{idx}", np.tanh(norm(norm(aco) * 1.0 + norm(chapa) * 0.72) * 1.35), 0.92, 0.03)
