#!/usr/bin/env python3
"""Checagem distribucional complementar (QA): os primeiros 180 s das partidas ACELERADAS
(100 partidas de 15 min) tem a mesma distribuicao dos primeiros 180 s de partidas EM TEMPO REAL
(20 partidas de 3 min)?

Nao substitui a validacao pareada por semente (que falhou por nao-determinismo do simulador);
serve para detectar vies grosseiro da aceleracao na distribuicao dos resultados.

Teste primario pre-especificado: abates nos primeiros 180 s (media), permutacao bicaudal, alfa=0,05.
Secundarios: tempo ate o 1o abate (censurado em 180 s), spread de saldos aos 180 s, trocas de lideranca
ate 180 s, distancia total percorrida aos 180 s, gap 1o-2o aos 180 s, % de partidas sem abate.
IC 95% da diferenca de medias por bootstrap percentil (5000 reamostragens).
"""
import argparse
import csv
import json
import random
import statistics
from collections import defaultdict
from pathlib import Path

N = 5
JANELA = 180.0
SEED = 20261219


def ler_pasta(p):
    res = {}
    for a in sorted(Path(p).glob("*.json")):
        try:
            d = json.load(open(a, encoding="utf-8"))
        except Exception:  # noqa: BLE001
            continue
        if isinstance(d, dict) and "bots" in d and "eventos_abate" in d:
            d.setdefault("partida_id", a.stem)
            res[a.stem] = d
    return res


def metricas(d):
    evs = []
    for e in d.get("eventos_abate", []):
        t = float(e.get("t", 0.0))
        if t <= JANELA + 1e-6:
            evs.append((t, int(e.get("autor", e.get("abatedor", -1))), int(e.get("vitima", -1))))
    evs.sort(key=lambda x: x[0])
    pts = [0] * N
    abts = [0] * N
    mrts = [0] * N
    ult = None
    trocas = 0
    for t, ia, iv in evs:
        if 0 <= ia < N:
            abts[ia] += 1
            pts[ia] += 2
        if 0 <= iv < N:
            mrts[iv] += 1
            pts[iv] -= 1
        m = max(pts)
        L = [i for i, p in enumerate(pts) if p == m]
        if len(L) == 1:
            if ult is None:
                ult = L[0]
            elif L[0] != ult:
                trocas += 1
                ult = L[0]
    ss = sorted(pts, reverse=True)
    # distancia total aos 180 s (snapshot mais proximo de 180.0)
    dist = None
    melhor = 1e9
    for s in d.get("linha_tempo", []) or []:
        ts = float(s.get("t", 0.0))
        if abs(ts - JANELA) < melhor and "distancias" in s:
            melhor = abs(ts - JANELA)
            dist = sum(float(x) for x in s["distancias"])
    return {
        "abates_180": len(evs),
        "primeiro_abate_cens_180": evs[0][0] if evs else JANELA,
        "sem_abate_180": 1.0 if not evs else 0.0,
        "spread_180": float(ss[0] - ss[-1]),
        "gap12_180": float(ss[0] - ss[1]),
        "trocas_180": float(trocas),
        "distancia_total_180_m": dist,
        "empate_saldo_180": 1.0 if ss.count(ss[0]) > 1 else 0.0,
    }


def estat(vals):
    vals = [v for v in vals if v is not None]
    if not vals:
        return None
    return {"n": len(vals), "media": statistics.mean(vals), "dp": statistics.stdev(vals) if len(vals) > 1 else 0.0,
            "mediana": statistics.median(vals), "min": min(vals), "max": max(vals)}


def perm_test(a, b, n_perm=5000, rng=None):
    """Diferenca de medias (a - b), teste de permutacao bicaudal."""
    a = [v for v in a if v is not None]
    b = [v for v in b if v is not None]
    obs = statistics.mean(a) - statistics.mean(b)
    pool = a + b
    na = len(a)
    cnt = 0
    for _ in range(n_perm):
        rng.shuffle(pool)
        d = statistics.mean(pool[:na]) - statistics.mean(pool[na:])
        if abs(d) >= abs(obs) - 1e-12:
            cnt += 1
    return obs, (cnt + 1) / (n_perm + 1)


def boot_ci(a, b, n_boot=5000, rng=None):
    a = [v for v in a if v is not None]
    b = [v for v in b if v is not None]
    ds = []
    for _ in range(n_boot):
        sa = [a[rng.randrange(len(a))] for _ in range(len(a))]
        sb = [b[rng.randrange(len(b))] for _ in range(len(b))]
        ds.append(statistics.mean(sa) - statistics.mean(sb))
    ds.sort()
    return ds[int(0.025 * n_boot)], ds[int(0.975 * n_boot) - 1]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--real", required=True, help="pasta bruto das partidas em tempo real (3 min)")
    ap.add_argument("--accel", required=True, help="pasta bruto das partidas aceleradas (15 min)")
    ap.add_argument("--saida", default=str(Path(__file__).resolve().parent))
    ap.add_argument("--csv", default="validacao_distribuicao_tempo_real.csv")
    args = ap.parse_args()
    saida = Path(args.saida)
    saida.mkdir(parents=True, exist_ok=True)
    rng = random.Random(SEED)

    def eh_rt(d):
        return str((d.get("opcoes", {}) or {}).get("realtime", "0")).lower() in ("1", "true", "sim")

    reais = {k: v for k, v in ler_pasta(args.real).items() if eh_rt(v) and not k.startswith("probe_")}
    acel = {k: v for k, v in ler_pasta(args.accel).items()
            if (not eh_rt(v)) and not k.startswith(("val_", "probe_", "rt3min_"))}
    mr = {k: metricas(v) for k, v in reais.items()}
    ma = {k: metricas(v) for k, v in acel.items()}
    print(f"tempo real (3 min): {len(mr)} partidas;  aceleradas (15 min, primeiros 180 s): {len(ma)} partidas")
    if not mr or not ma:
        raise SystemExit("faltam dados")

    metricas_nomes = ["abates_180", "primeiro_abate_cens_180", "sem_abate_180", "spread_180", "gap12_180",
                      "trocas_180", "distancia_total_180_m", "empate_saldo_180"]
    linhas = []
    primario_p = None
    for nome in metricas_nomes:
        a = [m[nome] for m in ma.values() if m[nome] is not None]
        b = [m[nome] for m in mr.values() if m[nome] is not None]
        ea, eb = estat(a), estat(b)
        dif, p = perm_test(a, b, 5000, rng)
        lo, hi = boot_ci(a, b, 5000, rng)
        if nome == "abates_180":
            primario_p = p
        linhas.append({
            "metrica": nome,
            "n_acelerado": ea["n"], "media_acelerado": round(ea["media"], 3), "dp_acelerado": round(ea["dp"], 3),
            "mediana_acelerado": round(ea["mediana"], 3), "min_acelerado": round(ea["min"], 3), "max_acelerado": round(ea["max"], 3),
            "n_tempo_real": eb["n"], "media_tempo_real": round(eb["media"], 3), "dp_tempo_real": round(eb["dp"], 3),
            "mediana_tempo_real": round(eb["mediana"], 3), "min_tempo_real": round(eb["min"], 3), "max_tempo_real": round(eb["max"], 3),
            "dif_medias_acel_menos_rt": round(dif, 3), "ic95_dif_low": round(lo, 3), "ic95_dif_high": round(hi, 3),
            "p_permutacao_bicaudal": round(p, 4),
            "significativo_alfa_0_05": bool(p < 0.05),
        })
    with open(saida / args.csv, "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(linhas[0].keys()), delimiter=";")
        w.writeheader()
        w.writerows(linhas)
    for l in linhas:
        print(f"  {l['metrica']:26s} acel={l['media_acelerado']:8.3f}±{l['dp_acelerado']:.2f} (med {l['mediana_acelerado']:.2f}) | "
              f"rt={l['media_tempo_real']:8.3f}±{l['dp_tempo_real']:.2f} (med {l['mediana_tempo_real']:.2f}) | "
              f"dif={l['dif_medias_acel_menos_rt']:+.3f} IC95[{l['ic95_dif_low']:+.2f},{l['ic95_dif_high']:+.2f}] p={l['p_permutacao_bicaudal']:.4f}")
    print(f"TESTE PRIMARIO (abates_180, permutacao bicaudal, alfa=0,05): p={primario_p:.4f} -> "
          + ("SEM evidencia de vies grosseiro da aceleracao" if primario_p >= 0.05 else "EVIDENCIA de distribuicao diferente entre acelerado e tempo real"))
    print(f"CSV: {saida / args.csv}")


if __name__ == "__main__":
    main()
