"""python -P som_motor.py <WWS_FSRTarpan239Dvanstarting.ogg> <WWS_FSRTarpan239Dvandriving.ogg> <pasta jogo/sons>
Motor do Tanuki: diesel de caminhonete antiga (FSR Tarpan 239D, 1986), gravacoes de Work With Sounds /
Museu de Szreniawa, CC BY 4.0 (Wikimedia Commons). Precisa do ffmpeg no PATH.
- motor_tanuki_lento.wav: marcha lenta (11 a 28 s da partida), com dois engasgos leves por volta do loop;
- motor_tanuki.wav: sob carga (22 a 25,5 s da passagem, o trecho mais cheio e de tom estavel).
Os dois fecham em loop com cruzamento de 0,25 s e ficam no volume medio dos outros motores."""
import subprocess, sys, wave
from pathlib import Path
import numpy as np

partida, passagem, pasta = sys.argv[1], sys.argv[2], Path(sys.argv[3])
SR = 44100

def ler(arq, ini, fim):
    bruto = subprocess.run(['ffmpeg', '-v', 'error', '-ss', str(ini), '-to', str(fim), '-i', arq, '-ac', '1', '-ar', str(SR),
                            '-af', 'highpass=f=28,lowpass=f=9000', '-f', 's16le', '-'], capture_output=True, check=True).stdout
    return np.frombuffer(bruto, np.int16).astype(np.float32) / 32768

def em_loop(a, cruza=0.25):
    """o fim entra por cima do comeco: o loop nao estala"""
    n = int(cruza * SR)
    corpo = a[:-n].copy()
    rampa = np.linspace(0, 1, n, dtype=np.float32)
    corpo[:n] = corpo[:n] * rampa + a[-n:] * (1 - rampa)
    return corpo

def no_volume(a, alvo_db):
    """sobe ate o volume medio pedido; os picos saturam de leve (tanh) em vez de travar o ganho"""
    g = 1.0
    for _ in range(40):
        b = np.tanh(a * g) * 0.97
        rms = 20 * np.log10(np.sqrt((b ** 2).mean()))
        if abs(rms - alvo_db) < 0.1:
            break
        g *= 10 ** ((alvo_db - rms) / 20)
    return b

def engasgos(a, onde, rng):
    """meio engasgado: o motor falha por ~70 ms e volta (queda de volume e um tranco grave)"""
    for t in onde:
        i, n = int(t * SR), int(rng.uniform(.06, .09) * SR)
        env = 1 - 0.55 * np.sin(np.linspace(0, np.pi, n)) ** 2
        a[i:i + n] *= env
        k = np.arange(int(.05 * SR))
        a[i + n:i + n + k.size] += 0.12 * np.sin(2 * np.pi * 38 * k / SR) * np.exp(-k / (.015 * SR)) * np.abs(a).mean() * 6
    return a

def gravar(nome, a):
    with wave.open(str(pasta / nome), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(a, -1, 1) * 32767).astype(np.int16).tobytes())
    print(nome, '%.2f s' % (len(a) / SR), 'rms %.1f dB' % (20 * np.log10(np.sqrt((a ** 2).mean()))))

rng = np.random.default_rng(3)
lento = em_loop(ler(partida, 11.0, 28.25))
lento = engasgos(lento, [4.3, 11.6], rng)
gravar('motor_tanuki_lento.wav', no_volume(lento, -13.0))
forte = em_loop(ler(passagem, 22.0, 25.75))
gravar('motor_tanuki.wav', no_volume(forte, -11.0))
