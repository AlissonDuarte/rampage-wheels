"""Roda muitas partidas so de bots em paralelo e resume o equilibrio das armas.
Uso: python jogo/testes/partidas.py <caminho do godot console> <pasta de saida> [minutos] [em paralelo]"""
import glob, json, os, statistics, subprocess, sys
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor

godot, pasta = sys.argv[1], os.path.abspath(sys.argv[2])
minutos = sys.argv[3] if len(sys.argv) > 3 else "5"
paralelo = int(sys.argv[4]) if len(sys.argv) > 4 else 6
jogo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NIVEIS = ["facil", "medio", "dificil", "ultra"]
os.makedirs(pasta, exist_ok=True)

partidas = [(f"{n}_{r}_{v}", ["--modo=" + n, f"--rodizio={r}"]) for n in NIVEIS for r in range(4) for v in range(2)]
partidas += [(f"misto_{c}_{v}", ["--modo=misto", f"--carro={c}"]) for c in range(4) for v in range(3)]

def rodar(p):
    nome, args = p
    saida = os.path.join(pasta, nome + ".json").replace("\\", "/")
    if os.path.exists(saida):
        os.remove(saida)
    r = subprocess.run([godot, "--headless", "--fixed-fps", "60", "--path", jogo, "--script", "res://testes/partidas.gd", "--",
        "--minutos=" + minutos, "--saida=" + saida] + args, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900)
    erros = [l for l in (r.stdout + r.stderr).splitlines() if "SCRIPT ERROR" in l or "Parse Error" in l]
    if erros or not os.path.exists(saida):
        print("FALHOU", nome, erros[:3])

with ThreadPoolExecutor(paralelo) as ex:
    list(ex.map(rodar, partidas))

soma = defaultdict(lambda: defaultdict(float))
quedas = defaultdict(list)
for arq in glob.glob(os.path.join(pasta, "*.json")):
    d = json.load(open(arq, encoding="utf-8"))
    modo = d["opcoes"]["modo"]
    for b in d["bots"]:
        chave = ("nivel", b["nivel"]) if modo == "misto" else (modo, b["carro"])
        for alvo in [chave] + ([] if modo == "misto" else [("todos", b["carro"])]):
            s = soma[alvo]
            s["n"] += 1
            quedas[alvo] += b.get("quedas", [])
            for c in ["abates", "mortes", "dano_causado", "dano_batida", "dano_recebido", "disparos", "acertos", "tempo_vivo", "distancia"]:
                s[c] += b[c]

print(f"{'grupo':8} {'quem':14} {'n':>3} {'abt':>5} {'mort':>5} {'a/m':>5} {'arma/min':>8} {'batida/min':>10} {'acerto%':>7} {'km/min':>6} {'seg ate cair':>12}")
for (grupo, quem), s in sorted(soma.items()):
    m = s["tempo_vivo"] / 60.0
    arma = s["dano_causado"] - s["dano_batida"]
    print(f"{grupo:8} {quem:14} {int(s['n']):3} {s['abates']/s['n']:5.1f} {s['mortes']/s['n']:5.1f} {s['abates']/max(s['mortes'],1):5.2f} "
          f"{arma/m:8.0f} {s['dano_batida']/m:10.0f} {100*s['acertos']/max(s['disparos'],1):7.1f} {s['distancia']/1000/m:6.2f} {statistics.median(quedas[(grupo, quem)] or [0]):12.1f}")
