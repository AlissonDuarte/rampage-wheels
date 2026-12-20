#!/usr/bin/env python3
"""Precisão e eficácia de combate por carro na bateria antiga de 100 partidas (15 min).
Fonte: bots_por_partida.csv (colunas disparos e acertos gravadas pelo harness via metricas.gd).
Gera precisao_referencia_antiga.csv com IC de Wilson e IC bootstrap por partida (cluster).
Uso: python precisao_antiga.py [pasta]
"""
import csv
import math
import os
import random
import statistics
import sys
from collections import defaultdict

PASTA = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
CARROS = ["Buggy", "Interceptador", "Mini Tanque", "Razor"]
NIVEIS = ["facil", "medio", "dificil", "ultra"]
SEED = 20261220


def wilson(k, n, z=1.959964):
    if n == 0:
        return None, None
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return 100 * max(0.0, c - h), 100 * min(1.0, c + h)


def boot_cluster(rows, rng, n_rep=3000):
    """Reamostra partidas (cluster) com reposição; devolve IC 95% da precisão pooled."""
    por = defaultdict(lambda: [0, 0])
    for r in rows:
        por[r["partida"]][0] += int(r["disparos"])
        por[r["partida"]][1] += int(r["acertos"])
    ids = list(por.keys())
    if not ids:
        return None, None
    vals = []
    for _ in range(n_rep):
        s = h = 0
        for _ in range(len(ids)):
            a, b = por[ids[rng.randrange(len(ids))]]
            s += a
            h += b
        vals.append(100.0 * h / s if s else 0.0)
    vals.sort()
    return round(vals[int(0.025 * n_rep)], 2), round(vals[int(0.975 * n_rep) - 1], 2)


def resumo(rows, rng, conjunto, carro, nivel):
    rs = [r for r in rows if r["carro"] == carro and (nivel == "todos" or r["nivel"] == nivel)]
    if not rs:
        return None
    s = sum(int(r["disparos"]) for r in rs)
    h = sum(int(r["acertos"]) for r in rs)
    lo, hi = wilson(h, s)
    bl, bh = boot_cluster(rs, rng)
    per = [100.0 * int(r["acertos"]) / int(r["disparos"]) for r in rs if int(r["disparos"]) > 0]
    per_s = sorted(per)
    dano = sum(float(r["dano_causado"]) - float(r["dano_batida"]) for r in rs)
    danot = sum(float(r["dano_causado"]) for r in rs)
    danor = sum(float(r["dano_recebido"]) for r in rs)
    tv = sum(float(r["tempo_vivo"]) for r in rs)
    vit = sum(1 for r in rs if r["venceu"] == "True")
    mortes = sum(int(r["mortes"]) for r in rs)
    return {
        "conjunto": conjunto, "carro": carro, "nivel": nivel, "aparicoes": len(rs),
        "tiros": s, "acertos": h, "precisao_pct": round(100.0 * h / s, 2),
        "ic_wilson_low": None if lo is None else round(lo, 2), "ic_wilson_high": None if hi is None else round(hi, 2),
        "ic_boot_cluster_low": bl, "ic_boot_cluster_high": bh,
        "pm_precisao_media": round(statistics.mean(per), 2), "pm_precisao_mediana": round(statistics.median(per), 2),
        "pm_precisao_p10": round(per_s[max(0, int(0.10 * len(per_s)) - 1)], 2),
        "pm_precisao_p90": round(per_s[min(len(per_s) - 1, int(0.90 * len(per_s)))], 2),
        "tiros_por_partida": round(s / len(rs), 1), "acertos_por_partida": round(h / len(rs), 1),
        "dano_causado_medio": round(danot / len(rs), 1), "dano_arma_medio": round(dano / len(rs), 1),
        "dano_arma_por_acerto": round(dano / h, 2) if h else None, "dano_arma_por_tiro": round(dano / s, 2) if s else None,
        "dano_arma_por_min_vivo": round(dano / (tv / 60.0), 1) if tv else None,
        "dano_recebido_medio": round(danor / len(rs), 1),
        "dano_recebido_por_min_vivo": round(danor / (tv / 60.0), 1) if tv else None,
        "tempo_vivo_medio_s": round(tv / len(rs), 1),
        "vida_media_por_vida_s": round(tv / (mortes + len(rs)), 1),
        "tiros_por_min_vivo": round(s / (tv / 60.0), 1) if tv else None,
        "acertos_por_min_vivo": round(h / (tv / 60.0), 1) if tv else None,
        "mortes_por_partida": round(mortes / len(rs), 2), "abates_por_partida": round(sum(int(r["abates"]) for r in rs) / len(rs), 2),
        "vitorias": vit, "taxa_vitoria_pct": round(100.0 * vit / len(rs), 1),
    }


def main():
    with open(os.path.join(PASTA, "bots_por_partida.csv"), "r", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f, delimiter=";"))
    rng = random.Random(SEED)
    out = []
    for modo in ("todos", "misto", "ultra"):
        base = [r for r in rows if modo == "todos" or r["modo"] == modo]
        for car in CARROS:
            out.append(resumo(base, rng, modo, car, "todos"))
    base_m = [r for r in rows if r["modo"] == "misto"]
    for car in CARROS:
        for nv in NIVEIS:
            out.append(resumo(base_m, rng, "misto", car, nv))
    # misto excluindo o bot fácil (referência de comparação entre carros com miolo do lobby)
    for car in CARROS:
        rs = [r for r in base_m if r["carro"] == car and r["nivel"] != "facil"]
        s = sum(int(r["disparos"]) for r in rs)
        h = sum(int(r["acertos"]) for r in rs)
        bl, bh = boot_cluster(rs, rng)
        out.append({"conjunto": "misto_sem_facil", "carro": car, "nivel": "medio+dificil+ultra", "aparicoes": len(rs),
                    "tiros": s, "acertos": h, "precisao_pct": round(100.0 * h / s, 2), "ic_boot_cluster_low": bl, "ic_boot_cluster_high": bh})
    # remove None de campos ausentes nas linhas extras
    campos = []
    for l in out:
        for k in l.keys():
            if k not in campos:
                campos.append(k)
    with open(os.path.join(PASTA, "precisao_referencia_antiga.csv"), "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=campos, delimiter=";")
        w.writeheader()
        w.writerows(out)
    for l in out:
        if l["nivel"] in ("todos", "medio+dificil+ultra") and l["conjunto"] in ("todos", "misto", "ultra", "misto_sem_facil"):
            print(f"{l['conjunto']:15s} {l['carro']:13s} n={l['aparicoes']:3d} tiros={l['tiros']:6d} acertos={l['acertos']:6d} "
                  f"acc={l['precisao_pct']:6.2f}% boot[{l['ic_boot_cluster_low']},{l['ic_boot_cluster_high']}]")
    print("--- misto por carro x nivel ---")
    for l in out:
        if l["conjunto"] == "misto" and l["nivel"] != "todos":
            print(f"{l['carro']:13s} {l['nivel']:8s} tiros={l['tiros']:6d} acc={l['precisao_pct']:6.2f}% boot[{l['ic_boot_cluster_low']},{l['ic_boot_cluster_high']}] "
                  f"dano_arma/min={l['dano_arma_por_min_vivo']} tiros/min={l['tiros_por_min_vivo']} abates={l['abates_por_partida']} mortes={l['mortes_por_partida']} vit={l['vitorias']}")
    print("CSV:", os.path.join(PASTA, "precisao_referencia_antiga.csv"))


if __name__ == "__main__":
    main()
