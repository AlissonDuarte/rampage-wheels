#!/usr/bin/env python3
"""Roda a checagem distribucional complementar da QA: 20 partidas de 3 min EM TEMPO REAL
(modo --realtime do harness do engenheiro), mistas, com os mesmos niveis/carros do inicio
do plano de 80 mistas e sementes proprios (30001..30020). Nao toca no jogo nem no harness.

Uso: python rodar.py [paralelo=10]
Saida: <esta pasta>/bruto/rt3min_00.json .. rt3min_19.json
"""
import os
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

GODOT = sys.argv[2] if len(sys.argv) > 2 else r"C:\Users\alisson\AppData\Local\Programs\Godot\4.6.1\Godot_v4.6.1-stable_win64_console.exe"
JOGO = r"C:\Users\alisson\OpenBot\Shared\ClashOfCars\jogo"
PASTA = os.path.dirname(os.path.abspath(__file__))
BRUTO = os.path.join(PASTA, "bruto")
os.makedirs(BRUTO, exist_ok=True)
ORDEM = ["facil", "medio", "dificil", "ultra"]
PAR = int(sys.argv[1]) if len(sys.argv) > 1 else 10


def plano():
    itens = []
    for k in range(20):
        extra = ORDEM[k % 4]
        base_nv = ["facil", "medio", "dificil", "ultra", extra]
        base_cr = [(j + (k // 4)) % 4 for j in range(5)]
        sh = k % 5
        nv = [base_nv[(s + sh) % 5] for s in range(5)]
        cr = [base_cr[(s + sh) % 5] for s in range(5)]
        itens.append({"id": f"rt3min_{k:02d}", "modo": "misto", "minutos": 3, "semente": 30001 + k,
                      "niveis": nv, "carros": cr})
    return itens


def rodar(item):
    out = os.path.join(BRUTO, item["id"] + ".json").replace("\\", "/")
    if os.path.exists(out) and os.path.getsize(out) > 1000:
        return item["id"], True, 0.0, "cache"
    cmd = [GODOT, "--headless", "--fixed-fps", "60", "--path", JOGO,
           "--script", "res://testes/bateria_partidas.gd", "--",
           "--partida_id=" + item["id"], "--modo=" + item["modo"], "--minutos=" + str(item["minutos"]),
           "--semente=" + str(item["semente"]), "--niveis=" + ",".join(item["niveis"]),
           "--carros=" + ",".join(map(str, item["carros"])), "--saida=" + out, "--realtime"]
    t0 = time.time()
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900)
    except subprocess.TimeoutExpired:
        return item["id"], False, 900.0, "timeout"
    dt = time.time() - t0
    ok = r.returncode == 0 and os.path.exists(out) and "SCRIPT ERROR" not in (r.stdout + r.stderr)
    return item["id"], ok, round(dt, 1), "ok" if ok else "err"


if __name__ == "__main__":
    itens = plano()
    t0 = time.time()
    print(f"PLANO=tempo_real_3min total={len(itens)} paralelo={PAR}", flush=True)
    with ThreadPoolExecutor(PAR) as ex:
        for rid, ok, dt, st in ex.map(rodar, itens):
            print(f"  {rid} {st} wall={dt}s", flush=True)
    print(f"CONCLUIDO em {round(time.time() - t0, 1)}s", flush=True)
