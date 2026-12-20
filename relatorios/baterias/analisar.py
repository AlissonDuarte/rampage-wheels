#!/usr/bin/env python3
"""Analise da bateria de partidas so com bots (Clash of Cars).

Le os dados gravados pelo harness (partidas.jsonl ou bruto/*.json), reconstroi o
placar pelos eventos de abate e avalia TODAS as regras de fim sobre a mesma
trajetoria, seguindo os criterios pre-registrados em CRITERIOS.md.

Uso:
  python analisar.py --dados <pasta_ou_jsonl> [--dados ...] [--validar <pasta> ...]
                     [--saida <pasta>] [--boot 2000]

Nao altera o jogo nem os dados: so le e escreve CSV/JSON/SVG na pasta de saida.
"""
import argparse
import bisect
import csv
import json
import math
import os
import random
import re
import statistics
import sys
from collections import defaultdict
from pathlib import Path

N = 5
MODOS = ("misto", "ultra", "alto")
EPS = 1e-6
TEMPOS = [8, 10, 12, 15]
ALVOS = [20, 30, 40, 50]
HIBRIDOS = [(p, t) for p in (20, 30, 40) for t in (8, 10, 12)]
JANELA_S = 120.0  # janela de suspense no fim
SEED_BOOT = 20261219

PESOS = {
    "gap_med": 10, "gap_le2": 5, "virada_ult2": 8, "trocas": 4, "clinch_med": 8,
    "lider3_co": 10, "decidida_cedo": 10,
    "spread_med": 5, "sd_within_med": 4, "empate_pen": 6,
    "travada_pct": 8, "ratio_cap_med": 7,
    "dist_12": 6, "dur_sd": 4,
    "fim_pct": 5,
}
MENOR_MELHOR = {"gap_med", "clinch_med", "lider3_co", "decidida_cedo", "spread_med",
                "sd_within_med", "empate_pen", "travada_pct", "dist_12", "dur_sd"}
NOMES_SUB = {
    "gap_med": "Mediana gap 1o-2o (pts)", "gap_le2": "% gap <= 2", "virada_ult2": "% virada nos ult. 2 min",
    "trocas": "Trocas de lider (media)", "clinch_med": "Clinch medio", "lider3_co": "% lider aos 3 min acerta",
    "decidida_cedo": "% decidida cedo (clinch>0,5)", "spread_med": "Amplitude media 1o-5o",
    "sd_within_med": "DP medio dentro da partida", "empate_pen": "Excesso de empate no topo (% acima de 5)",
    "travada_pct": "% fim travado (0 abates/2 min)", "ratio_cap_med": "Razao abates/2 min final (cap 1)",
    "dist_12": "|media - 12 min|", "dur_sd": "DP da duracao (min)", "fim_pct": "% partidas com fim",
}


# ----------------------------------------------------------------------------- regras
def montar_regras():
    regras = []
    for t in TEMPOS:
        regras.append({"nome": f"tempo_{t}", "familia": "tempo", "T": t * 60.0, "alvo": None,
                       "rotulo": f"Tempo {t} min"})
    for alvo in ALVOS:
        regras.append({"nome": f"pontos_{alvo}", "familia": "pontos", "T": None, "alvo": alvo,
                       "rotulo": f"Pontos: {alvo}"})
    for p, t in HIBRIDOS:
        regras.append({"nome": f"hib_{p}_{t}", "familia": "hibrido", "T": t * 60.0, "alvo": p,
                       "rotulo": f"Híbrido: {p} pts / teto {t} min"})
    regras.append({"nome": "backend", "familia": "backend", "T": 480.0, "alvo": None,
                   "rotulo": "Backend (ref.): 8 min ou 20 abates"})
    return regras


# ----------------------------------------------------------------------------- leitura
def coletar(caminhos):
    recs = {}
    for c in caminhos:
        p = Path(c)
        if not p.exists():
            raise SystemExit(f"caminho nao encontrado: {p}")
        if p.is_dir():
            jl = p / "partidas.jsonl"
            if jl.exists():
                with open(jl, "r", encoding="utf-8-sig", errors="replace") as f:
                    for line in f:
                        line = line.strip()
                        if not line:
                            continue
                        d = json.loads(line)
                        rid = str(d.get("id") or d.get("partida_id") or d.get("partida") or "")
                        if rid:
                            recs.setdefault(rid, d)
                continue
            arqs = []
            for sub in (p / "bruto", p):
                if sub.is_dir():
                    arqs += sorted(sub.glob("*.json"))
            for a in arqs:
                try:
                    with open(a, "r", encoding="utf-8-sig", errors="replace") as f:
                        d = json.load(f)
                except Exception as e:  # noqa: BLE001
                    print("aviso: nao li", a, e)
                    continue
                if not isinstance(d, dict) or "bots" not in d or "eventos_abate" not in d:
                    continue
                d["id"] = a.stem
                recs.setdefault(a.stem, d)
        elif p.suffix == ".jsonl":
            with open(p, "r", encoding="utf-8-sig", errors="replace") as f:
                for line in f:
                    line = line.strip()
                    if not line:
                        continue
                    d = json.loads(line)
                    rid = str(d.get("id") or d.get("partida_id") or d.get("partida") or "")
                    if rid:
                        recs.setdefault(rid, d)
        elif p.suffix == ".json":
            with open(p, "r", encoding="utf-8-sig", errors="replace") as f:
                d = json.load(f)
            rid = str(d.get("id") or p.stem)
            d["id"] = rid
            recs.setdefault(rid, d)
        else:
            raise SystemExit(f"nao sei ler: {p}")
    return recs


def info(rec):
    op = rec.get("opcoes", {}) or {}
    rt = str(op.get("realtime", "0")).lower() in ("1", "true", "sim")
    try:
        minutos = float(op.get("minutos", 0) or 0)
    except (TypeError, ValueError):
        minutos = 0.0
    return {
        "id": str(rec.get("id") or rec.get("partida_id") or "?"),
        "modo": str(op.get("modo", "?")),
        "minutos": minutos,
        "semente": str(rec.get("semente", op.get("semente", ""))),
        "rodizio": str(op.get("rodizio", "")),
        "rt": rt,
        "dur": float(rec.get("duracao_s", rec.get("duracao_sim_s", 0.0)) or 0.0),
        "wall_s": float(rec.get("wall_s", 0.0) or 0.0),
    }


# ----------------------------------------------------------------------------- simulacao
def simular(rec):
    """Reconstroi abates/mortes/pontos a cada evento. Devolve (eventos, hist)."""
    bots = sorted(rec.get("bots", []), key=lambda b: int(b.get("slot", 9)))
    if len(bots) != N or [int(b.get("slot", -1)) for b in bots] != list(range(N)):
        raise ValueError("esperava 5 bots nos slots 0..4")
    brutos = []
    for idx, e in enumerate(rec.get("eventos_abate", [])):
        ia = e.get("autor", e.get("abatedor", -1))
        iv = e.get("vitima", -1)
        ia = -1 if ia is None else int(ia)
        iv = -1 if iv is None else int(iv)
        brutos.append((float(e.get("t", 0.0)), idx, ia, iv, str(e.get("arma", ""))))
    brutos.sort(key=lambda x: (x[0], x[1]))  # ordena por tempo, preserva ordem original
    pts = [0] * N
    abts = [0] * N
    mrts = [0] * N
    evs = []
    for t, _idx, ia, iv, arma in brutos:
        if 0 <= ia < N:
            abts[ia] += 1
            pts[ia] += 2
        if 0 <= iv < N:
            mrts[iv] += 1
            pts[iv] -= 1
        evs.append({"t": t, "autor": ia, "vitima": iv, "arma": arma,
                    "pts": tuple(pts), "abts": tuple(abts), "mrts": tuple(mrts)})
    hist = [{"t": 0.0, "pts": tuple([0] * N), "abts": tuple([0] * N), "mrts": tuple([0] * N)}]
    for e in evs:
        hist.append({"t": e["t"], "pts": e["pts"], "abts": e["abts"], "mrts": e["mrts"]})
    return bots, evs, hist


def conferir(rec, bots, evs, hist):
    """Confere a reconstrucao contra os totais e a linha do tempo gravados."""
    res = {"ok": True, "divergencias": [], "toleradas": 0}
    fim = hist[-1]
    for i, b in enumerate(bots):
        try:
            esperado = (int(b.get("saldo", b.get("pontos", 0))), int(b.get("abates", 0)), int(b.get("mortes", 0)))
        except (TypeError, ValueError):
            continue
        obtido = (fim["pts"][i], fim["abts"][i], fim["mrts"][i])
        if esperado != obtido:
            res["ok"] = False
            res["divergencias"].append(f"final slot {i}: gravado {esperado} != reconstruido {obtido}")
    tempos = [h["t"] for h in hist]
    snaps = sorted(rec.get("linha_tempo", []) or [], key=lambda s: float(s.get("t", 0.0)))
    for s in snaps:
        try:
            t = float(s.get("t", 0.0))
            pts_s = [int(x) for x in s.get("saldos", s.get("pontos", []))]
        except (TypeError, ValueError):
            continue
        if len(pts_s) != N:
            res["ok"] = False
            res["divergencias"].append(f"snapshot t={t}: {len(pts_s)} pontos")
            continue
        k = max(0, bisect.bisect_right(tempos, t + 1e-4) - 1)
        if list(hist[k]["pts"]) != pts_s:
            if any(abs(e["t"] - t) <= 0.15 for e in evs):
                res["toleradas"] += 1  # evento no mesmo instante do snapshot
            else:
                res["ok"] = False
                if len(res["divergencias"]) < 5:
                    res["divergencias"].append(f"snapshot t={t}: gravado {pts_s} != reconstruido {list(hist[k]['pts'])}")
    return res


def _alcancou(prefixo, i, pf):
    if pf <= 0:
        return 0.0
    for e in prefixo:
        if e["pts"][i] >= pf:
            return e["t"]
    return 0.0


def _ordem(hist_estado, prefixo):
    pts, abts, mrts = hist_estado["pts"], hist_estado["abts"], hist_estado["mrts"]

    def chave(i):
        return (-pts[i], -abts[i], mrts[i], _alcancou(prefixo, i, pts[i]), i)

    return sorted(range(N), key=chave), {
        i: (_alcancou(prefixo, i, pts[i])) for i in range(N)
    }


def _lideres(estado):
    m = max(estado["pts"])
    return {i for i, p in enumerate(estado["pts"]) if p == m}, m


def _unico(estado):
    m = max(estado["pts"])
    cand = [i for i, p in enumerate(estado["pts"]) if p == m]
    return cand[0] if len(cand) == 1 else None


# ----------------------------------------------------------------------------- avaliacao de uma regra numa partida
def avaliar_regra(rec, ctx, regra):
    info_r = ctx["info"]
    evs, hist, bots, dur = ctx["evs"], ctx["hist"], ctx["bots"], ctx["dur"]
    fam, T, alvo = regra["familia"], regra["T"], regra["alvo"]
    tempos = ctx["tempos_hist"]  # hist[0]=0.0 + tempos dos eventos
    n_ev = len(evs)

    # ---- condicao de fim
    fim_modo = ""
    encerrou = True
    v_por_placar = True
    if fam == "tempo":
        if dur + 0.05 < T:
            return None
        k = max(0, bisect.bisect_right(tempos, T + 1e-4) - 1)
        fim_t = T
        fim_modo = "tempo"
    elif fam == "hibrido":
        if dur + 0.05 < T:
            return None
        k = None
        for j, e in enumerate(evs):
            if e["t"] > T + 1e-4:
                break
            if max(e["pts"]) >= alvo:
                k = j + 1
                fim_t = e["t"]
                break
        if k is not None:
            fim_modo = "pontos"
        else:
            k = max(0, bisect.bisect_right(tempos, T + 1e-4) - 1)
            fim_t = T
            fim_modo = "tempo"
    elif fam == "pontos":
        k = None
        for j, e in enumerate(evs):
            if e["t"] > dur + 0.05:
                break
            if max(e["pts"]) >= alvo:
                k = j + 1
                fim_t = e["t"]
                break
        if k is None:
            encerrou = False
            fim_t = dur
            k = max(0, bisect.bisect_right(tempos, dur + 0.05) - 1)
        else:
            fim_modo = "pontos"
    elif fam == "backend":
        if dur + 0.05 < T:
            return None
        k = None
        for j, e in enumerate(evs):
            if e["t"] > T + 1e-4:
                break
            if max(e["abts"]) >= 20:
                k = j + 1
                fim_t = e["t"]
                break
        if k is not None:
            fim_modo = "20 abates"
        else:
            k = max(0, bisect.bisect_right(tempos, T + 1e-4) - 1)
            fim_t = T
            fim_modo = "tempo"
        v_por_placar = True  # criterio QA: vence o maior saldo no fim (backend usa abates; fica registrado)
    else:
        raise ValueError(fam)

    st = hist[k]
    prefixo = evs[:k]
    pts = list(st["pts"])
    abts = list(st["abts"])
    mrts = list(st["mrts"])
    ts_pref = tempos[: k + 1]

    base = {
        "partida": info_r["id"], "modo": info_r["modo"], "minutos_nominal": info_r["minutos"],
        "semente": info_r["semente"], "rodizio": info_r["rodizio"],
        "regra": regra["nome"], "familia": fam, "rotulo": regra["rotulo"],
        "aplicavel": True, "encerrou": encerrou, "fim_modo": fim_modo if encerrou else "sem fim",
        "dur_s": round(fim_t, 2) if encerrou else None, "dur_min": round(fim_t / 60.0, 3) if encerrou else None,
        "limite_s": T if T is not None else None, "alvo": alvo,
    }

    if not encerrou:
        base.update({
            "vencedor": -1, "v_nivel": "", "v_carro": "", "pts_finais": "|".join(map(str, pts)),
            "gap_final": None, "gap_2m": None, "empate_saldo": None, "empate_topo": None,
            "trocas_lider": None, "virada_ult2": None, "clinch": None, "decidida_cedo": None,
            "lider3_co": None, "lider3_sole": None, "negativos": None, "spread": None, "sd_within": None,
            "travada_fim": None, "kills_total": None, "kills_ult2": None, "ratio_abates": None,
            "ratio_cap": None, "pts_leader_no_fim": max(pts), "alvo_em_pts": alvo,
            "faltou_pts": (alvo - max(pts)) if alvo is not None else None,
        })
        return base

    # ---- vencedor e empates
    ordem, alc = _ordem(st, prefixo)
    top = ordem[0]
    empate_saldo = sum(1 for p in pts if p == pts[top]) > 1
    empatados = [j for j in ordem if j != top and pts[j] == pts[top] and abts[j] == abts[top]
                 and mrts[j] == mrts[top] and abs(alc[j] - alc[top]) <= 1e-9]
    empate_topo = len(empatados) > 0
    v = None if empate_topo else top
    ssort = sorted(pts, reverse=True)
    gap_final = ssort[0] - ssort[1]

    # ---- trocas de lideranca e ultimos 120 s
    ult = None
    trocas = 0
    estados_lider = []  # (t, frozenset lideres) para hist[1..k]
    for j in range(1, k + 1):
        stj = hist[j]
        L, _ = _lideres(stj)
        estados_lider.append((stj["t"], frozenset(L)))
        if len(L) == 1:
            l = next(iter(L))
            if ult is None:
                ult = l
            elif l != ult:
                trocas += 1
                ult = l

    t_janela = fim_t - JANELA_S
    # estado na abertura da janela: ultimo evento com t <= t_janela (hist index)
    k_antes = max(0, bisect.bisect_right(ts_pref, t_janela + 1e-4) - 1)
    L_antes, _ = _lideres(hist[k_antes])
    L_antes = frozenset(L_antes)
    virada_ult2 = any(Lj != L_antes for (tj, Lj) in estados_lider if tj > t_janela + 1e-4)
    pts_antes = sorted(hist[k_antes]["pts"], reverse=True)
    gap_2m = pts_antes[0] - pts_antes[1]

    # ---- clinch do vencedor
    if v is not None:
        t0 = 0.0
        for j in range(0, k + 1):
            if _unico(hist[j]) != v:
                t0 = ts_pref[j]
        clinch = max(0.0, (fim_t - t0) / fim_t)
        decidida_cedo = clinch > 0.5
    else:
        clinch = None
        decidida_cedo = None

    # ---- lider aos 180 s
    lider3_co = None
    lider3_sole = None
    if v is not None and fim_t > 180.0 + 1e-4:
        k3 = bisect.bisect_right(ts_pref, 180.0 + 1e-4) - 1
        if k3 >= 1:  # houve ao menos um evento ate 180 s (sinal real de lideranca)
            L3, _ = _lideres(hist[k3])
            lider3_co = v in L3
            lider3_sole = (L3 == {v})

    # ---- fim morno / travado
    kills_janela = sum(1 for e in prefixo if e["t"] > t_janela + 1e-4)
    travada = kills_janela == 0
    if k > 0 and fim_t > 0:
        taxa_total_min = k / (fim_t / 60.0)
        taxa_fim_min = kills_janela / (JANELA_S / 60.0)
        ratio = taxa_fim_min / taxa_total_min
    else:
        ratio = 0.0
    ratio_cap = min(ratio, 1.0)

    base.update({
        "vencedor": v if v is not None else -1, "v_slot_ref": top,
        "v_nivel": bots[top]["nivel"] if v is not None else "", "v_carro": bots[top]["carro"] if v is not None else "",
        "pts_finais": "|".join(map(str, pts)),
        "gap_final": gap_final, "gap_2m": gap_2m, "empate_saldo": empate_saldo, "empate_topo": empate_topo,
        "trocas_lider": trocas, "virada_ult2": virada_ult2, "clinch": clinch, "decidida_cedo": decidida_cedo,
        "lider3_co": lider3_co, "lider3_sole": lider3_sole,
        "negativos": sum(1 for p in pts if p < 0), "spread": ssort[0] - ssort[-1],
        "sd_within": statistics.pstdev(pts),
        "travada_fim": travada, "kills_total": k, "kills_ult2": kills_janela,
        "ratio_abates": round(ratio, 4), "ratio_cap": ratio_cap,
    })
    return base


# ----------------------------------------------------------------------------- agregacao
def _pctl(vals, q):
    if not vals:
        return None
    s = sorted(vals)
    if len(s) == 1:
        return s[0]
    pos = (len(s) - 1) * q
    lo = int(math.floor(pos))
    hi = min(lo + 1, len(s) - 1)
    return s[lo] + (s[hi] - s[lo]) * (pos - lo)


def agregar(rows):
    n_total = len(rows)
    fin = [r for r in rows if r["encerrou"]]
    n_fim = len(fin)
    a = {"n_total": n_total, "n_fim": n_fim, "n_sem_fim": n_total - n_fim,
         "fim_pct": 100.0 * n_fim / n_total if n_total else None}
    if n_fim == 0:
        return a
    durs = [r["dur_s"] / 60.0 for r in fin]
    a["dur_media_min"] = statistics.mean(durs)
    a["dur_sd_min"] = statistics.stdev(durs) if n_fim > 1 else 0.0
    a["dur_mediana_min"] = statistics.median(durs)
    a["dur_p10_min"] = _pctl(durs, 0.10)
    a["dur_p90_min"] = _pctl(durs, 0.90)
    a["dur_fora_10_15_pct"] = 100.0 * sum(1 for d in durs if d < 10.0 - 1e-9 or d > 15.0 + 1e-9) / n_fim

    gaps = [r["gap_final"] for r in fin]
    a["gap_mediano"] = statistics.median(gaps)
    a["gap_medio"] = statistics.mean(gaps)
    a["gap_ate2_pct"] = 100.0 * sum(1 for g in gaps if g <= 2) / n_fim
    a["gap_ate4_pct"] = 100.0 * sum(1 for g in gaps if g <= 4) / n_fim
    a["gap_10mais_pct"] = 100.0 * sum(1 for g in gaps if g >= 10) / n_fim
    a["gap_2m_mediano"] = statistics.median([r["gap_2m"] for r in fin])
    a["virada_ult2_pct"] = 100.0 * sum(1 for r in fin if r["virada_ult2"]) / n_fim
    a["trocas_media"] = statistics.mean(r["trocas_lider"] for r in fin)
    a["trocas_mediana"] = statistics.median(r["trocas_lider"] for r in fin)

    cl = [r["clinch"] for r in fin if r["clinch"] is not None]
    a["n_clinch"] = len(cl)
    if cl:
        a["clinch_medio"] = statistics.mean(cl)
        a["clinch_mediano"] = statistics.median(cl)
        a["decidida_cedo_pct"] = 100.0 * sum(1 for c in cl if c > 0.5) / len(cl)
    else:
        a["clinch_medio"] = a["clinch_mediano"] = a["decidida_cedo_pct"] = None

    l3 = [r["lider3_co"] for r in fin if r["lider3_co"] is not None]
    l3s = [r["lider3_sole"] for r in fin if r["lider3_sole"] is not None]
    a["n_lider3"] = len(l3)
    a["lider3_co_pct"] = 100.0 * sum(1 for x in l3 if x) / len(l3) if l3 else None
    a["lider3_sole_pct"] = 100.0 * sum(1 for x in l3s if x) / len(l3s) if l3s else None

    pts_all = [p for r in fin for p in map(int, r["pts_finais"].split("|"))]
    a["pts_min"] = min(pts_all)
    a["pts_mediano"] = statistics.median(pts_all)
    a["pts_max"] = max(pts_all)
    a["pts_medio"] = statistics.mean(pts_all)
    a["pts_negativos_pct"] = 100.0 * sum(1 for p in pts_all if p < 0) / len(pts_all)
    a["negativos_medio_por_partida"] = sum(r["negativos"] for r in fin) / n_fim
    a["spread_medio"] = statistics.mean(r["spread"] for r in fin)
    a["sd_within_medio"] = statistics.mean(r["sd_within"] for r in fin)
    a["empate_saldo_pct"] = 100.0 * sum(1 for r in fin if r["empate_saldo"]) / n_fim
    a["empate_topo_pct"] = 100.0 * sum(1 for r in fin if r["empate_topo"]) / n_fim
    a["vencedor_sem_empate_pct"] = 100.0 * sum(1 for r in fin if r["vencedor"] >= 0) / n_fim

    a["travada_pct"] = 100.0 * sum(1 for r in fin if r["travada_fim"]) / n_fim
    a["sem_virada_ult2_pct"] = 100.0 - a["virada_ult2_pct"]
    a["ratio_cap_medio"] = statistics.mean(r["ratio_cap"] for r in fin)
    a["kills_ult2_medio"] = statistics.mean(r["kills_ult2"] for r in fin)
    a["kills_total_medio"] = statistics.mean(r["kills_total"] for r in fin)
    a["kills_min_fim_medio"] = statistics.mean(r["kills_ult2"] / 2.0 for r in fin)
    a["kills_min_partida_medio"] = statistics.mean(r["kills_total"] / (r["dur_s"] / 60.0) for r in fin)
    a["partidas_zero_abates_pct"] = 100.0 * sum(1 for r in fin if r["kills_total"] == 0) / n_fim
    return a


# ----------------------------------------------------------------------------- nota e bootstrap
def subvalores(a):
    return {
        "gap_med": a["gap_mediano"], "gap_le2": a["gap_ate2_pct"], "virada_ult2": a["virada_ult2_pct"],
        "trocas": a["trocas_media"], "clinch_med": a["clinch_medio"], "lider3_co": a["lider3_co_pct"],
        "decidida_cedo": a["decidida_cedo_pct"], "spread_med": a["spread_medio"],
        "sd_within_med": a["sd_within_medio"], "empate_pen": max(0.0, a["empate_topo_pct"] - 5.0),
        "travada_pct": a["travada_pct"], "ratio_cap_med": a["ratio_cap_medio"],
        "dist_12": abs(a["dur_media_min"] - 12.0), "dur_sd": a["dur_sd_min"], "fim_pct": a["fim_pct"],
    }


def portas(a):
    p1 = a["fim_pct"] is not None and a["fim_pct"] >= 95.0 - 1e-9
    d = a.get("dur_media_min")
    p2 = d is not None and 10.0 - 1e-9 <= d <= 15.0 + 1e-9
    return {"P1_termina": bool(p1), "P2_duracao_10_15": bool(p2), "elegivel": bool(p1 and p2)}


def pontuar(subs, finalistas):
    """subs: {regra: {chave: valor}}. Devolve {regra: {"nota":x, "blocos":..., "subs":{...}}}}."""
    out = {r: {"nota": 0.0, "norm": {}, "blocos": defaultdict(float)} for r in finalistas}
    for chave, peso in PESOS.items():
        vals = {r: subs[r].get(chave) for r in finalistas}
        if any(v is None for v in vals.values()):
            # subcriterio indisponivel para alguma finalista: peso neutro 0,5 para todas
            for r in finalistas:
                out[r]["norm"][chave] = 0.5
                out[r]["blocos"][BLOCO[chave]] += peso * 0.5
            continue
        vmax, vmin = max(vals.values()), min(vals.values())
        for r in finalistas:
            v = vals[r]
            if vmax - vmin < 1e-12:
                n = 0.5
            elif chave in MENOR_MELHOR:
                n = (vmax - v) / (vmax - vmin)
            else:
                n = (v - vmin) / (vmax - vmin)
            out[r]["norm"][chave] = n
            out[r]["blocos"][BLOCO[chave]] += peso * n
    for r in finalistas:
        out[r]["nota"] = sum(out[r]["blocos"].values())
    return out


BLOCO = {}
for _c in ("gap_med", "gap_le2", "virada_ult2", "trocas", "clinch_med"):
    BLOCO[_c] = "Suspense"
for _c in ("lider3_co", "decidida_cedo"):
    BLOCO[_c] = "Anti-snowball"
for _c in ("spread_med", "sd_within_med", "empate_pen"):
    BLOCO[_c] = "Distribuicao"
for _c in ("travada_pct", "ratio_cap_med"):
    BLOCO[_c] = "Fluidez"
for _c in ("dist_12", "dur_sd"):
    BLOCO[_c] = "Duracao"
BLOCO["fim_pct"] = "Termino"

PESO_BLOCO = defaultdict(float)
for _c, _w in PESOS.items():
    PESO_BLOCO[BLOCO[_c]] += _w


def bootstrap(rows_por_regra, finalistas, pontos_obs, n_rep, seed=SEED_BOOT):
    rng = random.Random(seed)
    vitorias = {r: 0.0 for r in finalistas}
    notas = {r: [] for r in finalistas}
    if n_rep <= 0 or not finalistas:
        return {"n_rep": 0, "vitorias_pct": {}, "nota_ic95": {}}
    for _ in range(n_rep):
        subs = {}
        ok = True
        for r in finalistas:
            base = rows_por_regra[r]
            amostra = [base[rng.randrange(len(base))] for _ in range(len(base))]
            a = agregar(amostra)
            sv = subvalores(a)
            if any(v is None for v in sv.values()):
                ok = False
                break
            subs[r] = sv
        if not ok:
            continue
        p = pontuar(subs, finalistas)
        notas_r = {r: p[r]["nota"] for r in finalistas}
        for r in finalistas:
            notas[r].append(notas_r[r])
        mx = max(notas_r.values())
        venceram = [r for r, v in notas_r.items() if mx - v <= 1e-9]
        for r in venceram:
            vitorias[r] += 1.0 / len(venceram)
    total = sum(len(v) for v in notas.values()) // max(1, len(finalistas))
    out = {"n_rep": total, "vitorias_pct": {}, "nota_ic95": {}, "nota_media": {}}
    for r in finalistas:
        if notas[r]:
            s = sorted(notas[r])
            out["vitorias_pct"][r] = round(100.0 * vitorias[r] / total, 1) if total else None
            out["nota_media"][r] = round(statistics.mean(s), 2)
            out["nota_ic95"][r] = [round(_pctl(s, 0.025), 2), round(_pctl(s, 0.975), 2)]
    return out


# ----------------------------------------------------------------------------- validacao aceleracao
RE_VAL = re.compile(r"^val_(accel|rt)_(\d+)")


def validar_aceleracao(recs):
    pares = defaultdict(dict)
    for rid, rec in recs.items():
        m = RE_VAL.match(rid)
        if m:
            pares[m.group(2)][m.group(1)] = rec
    linhas = []
    for idx in sorted(pares, key=lambda x: (len(x), x)):
        par = pares[idx]
        if "accel" not in par or "rt" not in par:
            linhas.append({"par": idx, "status": "INCOMPLETO (falta accel ou rt)"})
            continue
        ra, rr = par["accel"], par["rt"]
        try:
            ba, eva, ha = simular(ra)
            br, evr, hr = simular(rr)
        except Exception as e:  # noqa: BLE001
            linhas.append({"par": idx, "status": f"ERRO: {e}"})
            continue
        ia, ir = info(ra), info(rr)
        oa, _ = _ordem(ha[-1], eva)
        orr, _ = _ordem(hr[-1], evr)
        # se o harness gravou posicao_final, usa tambem essa ordem (e confere com a nossa)
        try:
            pa = sorted(range(N), key=lambda i: (int(ba[i]["posicao_final"]), i))
            pr = sorted(range(N), key=lambda i: (int(br[i]["posicao_final"]), i))
            podio_igual = (pa == pr) and (oa == orr)
            oa, orr = pa, pr
        except (KeyError, TypeError, ValueError, IndexError):
            podio_igual = oa == orr
        abates_iguais = all(eva[-1]["abts"][i] == evr[-1]["abts"][i] for i in range(N))
        mortes_iguais = all(eva[-1]["mrts"][i] == evr[-1]["mrts"][i] for i in range(N))
        pontos_iguais = all(eva[-1]["pts"][i] == evr[-1]["pts"][i] for i in range(N))
        # linha do tempo de 30 em 30 s
        sa = {round(float(s["t"]), 1): [int(x) for x in s.get("saldos", s.get("pontos", []))] for s in ra.get("linha_tempo", [])}
        sr = {round(float(s["t"]), 1): [int(x) for x in s.get("saldos", s.get("pontos", []))] for s in rr.get("linha_tempo", [])}
        comuns = sorted(set(sa) & set(sr))
        max_diff = 0
        for t in comuns:
            for i in range(N):
                max_diff = max(max_diff, abs(sa[t][i] - sr[t][i]))
        snaps_iguais = sa.keys() == sr.keys()
        # eventos
        n_eva, n_evr = len(eva), len(evr)
        difs_t = [abs(eva[j]["t"] - evr[j]["t"]) for j in range(min(n_eva, n_evr))]
        t_med = statistics.mean(difs_t) if difs_t else 0.0
        t_max = max(difs_t) if difs_t else 0.0
        ab = [int(b["abates"]) for b in ba]
        ar = [int(b["abates"]) for b in br]
        mb = [int(b["mortes"]) for b in ba]
        mr = [int(b["mortes"]) for b in br]
        aprovado = podio_igual and abates_iguais and mortes_iguais and max_diff <= 2 and snaps_iguais
        linhas.append({
            "par": idx,
            "status": "APROVADO" if aprovado else "REPROVADO",
            "semente": ia["semente"], "modo": ia["modo"],
            "dur_accel_s": ia["dur"], "dur_rt_s": ir["dur"],
            "wall_accel_s": ia["wall_s"], "wall_rt_s": ir["wall_s"],
            "podio_igual": podio_igual, "ordem_accel": ">".join(map(str, oa)), "ordem_rt": ">".join(map(str, orr)),
            "abates_iguais": abates_iguais, "mortes_iguais": mortes_iguais, "pontos_iguais": pontos_iguais,
            "abates_accel": "|".join(map(str, ab)), "abates_rt": "|".join(map(str, ar)),
            "mortes_accel": "|".join(map(str, mb)), "mortes_rt": "|".join(map(str, mr)),
            "snapshots_mesmos_t": snaps_iguais, "snapshots_comparados": len(comuns),
            "max_diff_pontos_timeline": max_diff,
            "eventos_accel": n_eva, "eventos_rt": n_evr, "dif_t_media_s": round(t_med, 3), "dif_t_max_s": round(t_max, 3),
        })
    return linhas


# ----------------------------------------------------------------------------- efeitos (carros, niveis, esferas, proxies)
def wilson(k, n, z=1.959964):
    if n == 0:
        return None, None
    p = k / n
    d = 1.0 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return max(0.0, c - h), min(1.0, c + h)


def _resumo_grupo(rows):
    n = len(rows)
    if n == 0:
        return None
    v = sum(1 for r in rows if r["venceu"])
    lo, hi = wilson(v, n)
    return {
        "n": n, "vitorias": v, "win_pct": round(100.0 * v / n, 1),
        "ic95_low_pct": round(100.0 * lo, 1), "ic95_high_pct": round(100.0 * hi, 1),
        "pontos_medio": round(statistics.mean(r["pontos"] for r in rows), 2),
        "abates_medio": round(statistics.mean(r["abates"] for r in rows), 2),
        "mortes_medio": round(statistics.mean(r["mortes"] for r in rows), 2),
        "dano_causado_medio": round(statistics.mean(r["dano_causado"] for r in rows), 1),
        "dano_recebido_medio": round(statistics.mean(r["dano_recebido"] for r in rows), 1),
        "esferas_medio": round(statistics.mean(r["esferas"] for r in rows), 2),
        "poderes_medio": round(statistics.mean(r["poderes_usados"] for r in rows), 2),
        "distancia_km_medio": round(statistics.mean(r["distancia"] for r in rows) / 1000.0, 2),
    }


def gerar_efeitos_carros_niveis(botrows):
    carros, niveis = [], []
    conjuntos = [("todos", botrows)] + [(m, [r for r in botrows if r["modo"] == m]) for m in MODOS]
    for conj, base in conjuntos:
        if not base:
            continue
        by = defaultdict(list)
        for r in base:
            by[r["carro"]].append(r)
        tot_v = sum(1 for r in base if r["venceu"])
        for car in sorted(by):
            res = _resumo_grupo(by[car])
            res.update({"conjunto": conj, "carro": car,
                        "share_vitorias_pct": round(100.0 * res["vitorias"] / tot_v, 1) if tot_v else None})
            carros.append(res)
        byn = defaultdict(list)
        for r in base:
            byn[r["nivel"]].append(r)
        for niv in ["facil", "medio", "dificil", "ultra"]:
            if niv not in byn:
                continue
            res = _resumo_grupo(byn[niv])
            res.update({"conjunto": conj, "nivel": niv,
                        "share_vitorias_pct": round(100.0 * res["vitorias"] / tot_v, 1) if tot_v else None})
            niveis.append(res)
    return carros, niveis


def _posto(vals):
    """Postos 1..n com empates na media."""
    n = len(vals)
    ord_idx = sorted(range(n), key=lambda i: vals[i])
    postos = [0.0] * n
    i = 0
    while i < n:
        j = i
        while j + 1 < n and vals[ord_idx[j + 1]] == vals[ord_idx[i]]:
            j += 1
        medio = (i + j) / 2.0 + 1.0
        for k in range(i, j + 1):
            postos[ord_idx[k]] = medio
        i = j + 1
    return postos


def _spearman(x, y):
    px, py = _posto(x), _posto(y)
    mx, my = statistics.mean(px), statistics.mean(py)
    num = sum((a - mx) * (b - my) for a, b in zip(px, py))
    dx = math.sqrt(sum((a - mx) ** 2 for a in px))
    dy = math.sqrt(sum((b - my) ** 2 for b in py))
    if dx < 1e-12 or dy < 1e-12:
        return None
    return num / (dx * dy)


def gerar_efeitos_poderes(botrows):
    """Esferas x resultado (dentro da partida), por conjunto. Usa misto e alto."""
    linhas = []
    for conj in ("misto", "ultra", "alto", "todos"):
        base = botrows if conj == "todos" else [r for r in botrows if r["modo"] == conj]
        if not base:
            continue
        por_partida = defaultdict(list)
        for r in base:
            por_partida[r["partida"]].append(r)
        grupos = {"top2_esferas": [], "meio": [], "bottom2_esferas": []}
        rhos = []
        for rid, lst in por_partida.items():
            if len(lst) != N:
                continue
            lst = sorted(lst, key=lambda r: (r["esferas"], r["pontos"], -r["posicao"]), reverse=True)
            grupos["top2_esferas"] += lst[:2]
            grupos["meio"] += lst[2:3]
            grupos["bottom2_esferas"] += lst[3:]
            rho = _spearman([r["esferas"] for r in lst], [r["pontos"] for r in lst])
            if rho is not None:
                rhos.append(rho)
        for g, rows in grupos.items():
            n = len(rows)
            if not n:
                continue
            v = sum(1 for r in rows if r["venceu"])
            linhas.append({
                "conjunto": conj, "bloco": "tercil_esferas", "estrato": g, "n": n,
                "win_pct": round(100.0 * v / n, 1), "pontos_medio": round(statistics.mean(r["pontos"] for r in rows), 2),
                "posicao_media": round(statistics.mean(r["posicao"] for r in rows), 2),
                "esferas_medio": round(statistics.mean(r["esferas"] for r in rows), 2),
                "poderes_medio": round(statistics.mean(r["poderes_usados"] for r in rows), 2),
                "spearman_medio": "", "partidas": len(por_partida),
            })
        linhas.append({
            "conjunto": conj, "bloco": "spearman_esferas_x_pontos_dentro_da_partida", "estrato": "todas",
            "n": len(rhos), "win_pct": "", "pontos_medio": "", "posicao_media": "", "esferas_medio": "",
            "poderes_medio": "", "spearman_medio": round(statistics.mean(rhos), 3) if rhos else "",
            "partidas": len(por_partida),
        })
        # usou poder x nao usou
        for usou, rot in ((True, "usou_ao_menos_1_poder"), (False, "nao_usou_poder")):
            rows = [r for r in base if (r["poderes_usados"] > 0) == usou]
            if not rows:
                continue
            v = sum(1 for r in rows if r["venceu"])
            linhas.append({
                "conjunto": conj, "bloco": "uso_de_poder", "estrato": rot, "n": len(rows),
                "win_pct": round(100.0 * v / len(rows), 1),
                "pontos_medio": round(statistics.mean(r["pontos"] for r in rows), 2),
                "posicao_media": round(statistics.mean(r["posicao"] for r in rows), 2),
                "esferas_medio": round(statistics.mean(r["esferas"] for r in rows), 2),
                "poderes_medio": round(statistics.mean(r["poderes_usados"] for r in rows), 2),
                "spearman_medio": "", "partidas": len(por_partida),
            })
        # esferas medias por nivel (confundidor: bot melhor coleta mais?)
        for niv in ["facil", "medio", "dificil", "ultra"]:
            rows = [r for r in base if r["nivel"] == niv]
            if not rows:
                continue
            v = sum(1 for r in rows if r["venceu"])
            linhas.append({
                "conjunto": conj, "bloco": "esferas_por_nivel", "estrato": niv, "n": len(rows),
                "win_pct": round(100.0 * v / len(rows), 1),
                "pontos_medio": round(statistics.mean(r["pontos"] for r in rows), 2),
                "posicao_media": round(statistics.mean(r["posicao"] for r in rows), 2),
                "esferas_medio": round(statistics.mean(r["esferas"] for r in rows), 2),
                "poderes_medio": round(statistics.mean(r["poderes_usados"] for r in rows), 2),
                "spearman_medio": "", "partidas": len(por_partida),
            })
    return linhas


def gerar_campear_fugir(botrows):
    """Campear/fugir medido pelo harness (tempo_fuga_s, tempo_lento_s), por modo e nivel.
    fuga = vivo, vida < limiar 'foge' do nivel, rival vivo a <=55 m.
    lento = vivo, velocidade <=4 m/s, fora de renascimento, sem rival vivo a <=25 m (proxy de campear).
    Se o JSONL nao tiver os campos, usa os proxies registrados em CRITERIOS.md."""
    tem_campos = any("tempo_fuga_s" in r for r in botrows)
    linhas = []
    for conj in list(MODOS) + ["todos"]:
        base = [dict(r) for r in botrows if conj == "todos" or r["modo"] == conj]
        if not base:
            continue
        if tem_campos:
            for r in base:
                tv = max(1.0, float(r.get("tempo_vivo", r.get("tempo_vivo_s", 0.0)) or 0.0))
                r["fuga_pct"] = 100.0 * float(r["tempo_fuga_s"]) / tv
                r["lento_pct"] = 100.0 * float(r["tempo_lento_s"]) / tv
                r["_venceu"] = bool(r["venceu"])
                r["_nao_venceu"] = not bool(r["venceu"])
        else:
            por_partida = defaultdict(list)
            for r in base:
                por_partida[r["partida"]].append(r)
            for _rid, lst in por_partida.items():
                danos = sorted(r["dano_recebido"] for r in lst)
                lim_dano = danos[1] if len(danos) >= 2 else danos[0]
                med_dist = statistics.median(r["distancia"] for r in lst)
                for r in lst:
                    r["_baixo"] = r["dano_recebido"] <= lim_dano + 1e-9
                    r["_evasivo"] = bool(r["_baixo"] and (r["abates"] + r["mortes"]) <= 2 and r["distancia"] < med_dist)
            dist_niv = statistics.median(r["distancia"] for r in base)
            for r in base:
                r["_campeiro"] = bool(r["_baixo"] and r["distancia"] < 0.40 * dist_niv)
        niveis = [n for n in ["facil", "medio", "dificil", "ultra"] if any(r["nivel"] == n for r in base)] + ["todos"]
        for niv in niveis:
            rows = base if niv == "todos" else [r for r in base if r["nivel"] == niv]
            if not rows:
                continue
            n = len(rows)
            if tem_campos:
                def media(campo, filtro=None):
                    xs = [r[campo] for r in rows if filtro is None or r.get(filtro)]
                    return round(statistics.mean(xs), 2) if xs else ""
                linhas.append({
                    "conjunto": conj, "nivel": niv, "n_bots_partidas": n, "fonte": "campos_do_harness",
                    "tempo_vivo_medio_s": round(statistics.mean(r["tempo_vivo"] for r in rows), 1),
                    "fuga_pct_vida_medio": media("fuga_pct"),
                    "fuga_qualquer_pct": round(100.0 * sum(1 for r in rows if r["tempo_fuga_s"] >= 1.0) / n, 1),
                    "fuga_vencedores_pct_vida": media("fuga_pct", "_venceu"),
                    "fuga_nao_vencedores_pct_vida": media("fuga_pct", "_nao_venceu"),
                    "lento_pct_vida_medio": media("lento_pct"),
                    "lento_qualquer_pct": round(100.0 * sum(1 for r in rows if r["tempo_lento_s"] >= 5.0) / n, 1),
                    "lento_vencedores_pct_vida": media("lento_pct", "_venceu"),
                    "lento_nao_vencedores_pct_vida": media("lento_pct", "_nao_venceu"),
                    "evasivo_proxy_pct": "", "campeiro_proxy_pct": "",
                })
            else:
                ev = [r for r in rows if r.get("_evasivo")]
                cp = [r for r in rows if r.get("_campeiro")]
                linhas.append({
                    "conjunto": conj, "nivel": niv, "n_bots_partidas": n, "fonte": "proxy_registrado",
                    "tempo_vivo_medio_s": "", "fuga_pct_vida_medio": "", "fuga_qualquer_pct": "",
                    "fuga_vencedores_pct_vida": "", "fuga_nao_vencedores_pct_vida": "",
                    "lento_pct_vida_medio": "", "lento_qualquer_pct": "",
                    "lento_vencedores_pct_vida": "", "lento_nao_vencedores_pct_vida": "",
                    "evasivo_proxy_pct": round(100.0 * len(ev) / n, 1),
                    "campeiro_proxy_pct": round(100.0 * len(cp) / n, 1),
                })
    return linhas


FAMILIA_ORDEM = {"tempo": 0, "pontos": 1, "hibrido": 2, "backend": 3}


def recomendar(elegiveis, pont, regras, boot):
    """Aplica as regras de decisao pre-registradas (CRITERIOS.md secao 3)."""
    if not elegiveis:
        return None
    inf = {g["nome"]: g for g in regras}
    ord_s = sorted(elegiveis, key=lambda r: -pont[r]["nota"])
    top = ord_s[0]
    nota_top = pont[top]["nota"]
    gap = (nota_top - pont[ord_s[1]]["nota"]) if len(ord_s) > 1 else None
    vwin = (boot.get("vitorias_pct") or {}).get(top)
    puras = [r for r in elegiveis if inf[r]["familia"] != "hibrido"]
    melhor_pura = max(puras, key=lambda r: pont[r]["nota"]) if puras else None
    cond_gap = gap is None or gap >= 5.0 - 1e-9
    cond_boot = vwin is None or vwin >= 60.0 - 1e-9
    cond_hib = (inf[top]["familia"] != "hibrido") or melhor_pura is None or (nota_top - pont[melhor_pura]["nota"] >= 5.0 - 1e-9)
    if cond_gap and cond_boot and cond_hib:
        motivo = (f"lidera a nota" + (f" com folga de {gap:.1f} pts para a 2a" if gap is not None else " (unica finalista)")
                  + (f"; vence em {vwin:.0f}% das reamostragens" if vwin is not None else ""))
        return {"regra": top, "rotulo": inf[top]["rotulo"], "familia": inf[top]["familia"], "nota": round(nota_top, 2),
                "motivo": motivo, "empate_tecnico": False, "contendores": [r for r in ord_s]}
    contendores = [r for r in ord_s if pont[r]["nota"] >= nota_top - 5.0 - 1e-9]
    escolhida = sorted(contendores, key=lambda r: (FAMILIA_ORDEM.get(inf[r]["familia"], 9), -pont[r]["nota"], r))[0]
    razoes = []
    if gap is not None and gap < 5.0 - 1e-9:
        razoes.append(f"folga de só {gap:.1f} pts para a 2a (< 5)")
    if vwin is not None and vwin < 60.0 - 1e-9:
        razoes.append(f"bootstrap da 1a em {vwin:.0f}% (< 60%)")
    if inf[top]["familia"] == "hibrido" and not cond_hib:
        razoes.append("híbrido nao superou a melhor regra pura por 5 pts")
    motivo = ("empate técnico (" + "; ".join(razoes) + "): pela regra de desempate, vale a regra mais simples entre as "
              f"finalistas a até 5 pts do topo — {inf[escolhida]['rotulo']}, nota {pont[escolhida]['nota']:.1f}"
              + (f"; a 1a em nota era {inf[top]['rotulo']} ({nota_top:.1f})" if escolhida != top else ""))
    return {"regra": escolhida, "rotulo": inf[escolhida]["rotulo"], "familia": inf[escolhida]["familia"],
            "nota": round(pont[escolhida]["nota"], 2), "motivo": motivo, "empate_tecnico": escolhida != top or bool(razoes),
            "contendores": contendores, "top_nota": top, "top_rotulo": inf[top]["rotulo"]}


# ----------------------------------------------------------------------------- SVG simples
def escrever_svg(caminho, linhas, finalistas):
    """linhas: [(rotulo, nota, status)] status: finalista|porta|referencia."""
    w = 960
    h = 70 + 30 * len(linhas) + 50
    x0, x1 = 330, w - 90
    partes = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" font-family="Segoe UI, Arial, sans-serif">',
              f'<rect width="{w}" height="{h}" fill="#ffffff"/>',
              f'<text x="24" y="32" font-size="20" font-weight="700" fill="#1b2430">Clash of Cars — nota das regras de fim de partida (0–100)</text>',
              f'<text x="24" y="54" font-size="13" fill="#5b6673">Barras azuis: passam nas duas portas (termina em ≥95% e dura 10–15 min). Cinzas: referência/eliminadas por porta. Detalhe em metricas_por_regra.csv.</text>']
    for frac in (0, 25, 50, 75, 100):
        x = x0 + (x1 - x0) * frac / 100.0
        partes.append(f'<line x1="{x:.1f}" y1="66" x2="{x:.1f}" y2="{h-38}" stroke="#e4e8ee" stroke-width="1"/>')
        partes.append(f'<text x="{x:.1f}" y="{h-22}" font-size="11" fill="#7b8794" text-anchor="middle">{frac}</text>')
    y = 74
    for rot, nota, status in linhas:
        cor = {"finalista": "#2f7df6", "porta": "#d9534f", "referencia": "#9aa3ad"}.get(status, "#9aa3ad")
        comp = max(0.0, min(100.0, float(nota or 0.0))) * (x1 - x0) / 100.0
        partes.append(f'<text x="{x0-10}" y="{y+17}" font-size="13" fill="#1b2430" text-anchor="end">{rot}</text>')
        partes.append(f'<rect x="{x0}" y="{y+4}" width="{x1-x0}" height="20" rx="3" fill="#f1f4f8"/>')
        if comp > 0.5:
            partes.append(f'<rect x="{x0}" y="{y+4}" width="{comp:.1f}" height="20" rx="3" fill="{cor}"/>')
        txt = f'{nota:.1f}' if nota is not None else '—'
        if status != "finalista":
            txt += "  (não elegível)" if status == "porta" else "  (referência)"
        partes.append(f'<text x="{x0+comp+8:.1f}" y="{y+19}" font-size="12.5" font-weight="600" fill="#1b2430">{txt}</text>')
        y += 30
    partes.append('</svg>')
    Path(caminho).write_text("\n".join(partes), encoding="utf-8")


# ----------------------------------------------------------------------------- escrita
def escrever_csv(caminho, linhas, campos=None):
    linhas = list(linhas)
    if campos is None:
        campos = []
        vistos = set()
        for l in linhas:
            for k in l.keys():
                if k not in vistos:
                    vistos.add(k)
                    campos.append(k)
    with open(caminho, "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=campos, delimiter=";", extrasaction="ignore")
        w.writeheader()
        for l in linhas:
            w.writerow({k: ("" if l.get(k) is None else l.get(k)) for k in campos})


def fmt(v, casas=1):
    if v is None:
        return "—"
    if isinstance(v, bool):
        return "sim" if v else "não"
    if isinstance(v, int):
        return str(v)
    return f"{v:.{casas}f}".replace(".", ",")


# ----------------------------------------------------------------------------- principal
def main():
    ap = argparse.ArgumentParser(description="Analise da bateria de partidas (critérios pre-registrados).")
    ap.add_argument("--dados", nargs="+", required=True, help="pasta com partidas.jsonl ou bruto/*.json (ou arquivo)")
    ap.add_argument("--validar", nargs="*", default=[], help="pastas/arquivos com pares val_accel_i/val_rt_i")
    ap.add_argument("--saida", default=os.path.dirname(os.path.abspath(__file__)))
    ap.add_argument("--boot", type=int, default=2000)
    ap.add_argument("--sem-boot", action="store_true")
    args = ap.parse_args()
    saida = Path(args.saida)
    saida.mkdir(parents=True, exist_ok=True)

    recs = coletar(args.dados)
    # ---- validacao da aceleracao (se houver)
    val_recs = {}
    if args.validar:
        val_recs.update(coletar(args.validar))
    else:
        for root in args.dados:
            p = Path(root)
            if p.is_dir():
                for sub in ("validacao", "val", "validacao/bruto"):
                    if (p / sub).is_dir():
                        val_recs.update(coletar([p / sub]))
    val_recs.update({k: v for k, v in recs.items() if RE_VAL.match(k)})
    val_linhas = validar_aceleracao(val_recs) if any(RE_VAL.match(k) for k in val_recs) else []
    if val_linhas:
        escrever_csv(saida / "validacao_aceleracao.csv", val_linhas)
        print("VALIDACAO ACELERACAO:")
        for l in val_linhas:
            if "status" in l and l["status"] == "APROVADO":
                print(f"  par {l['par']}: APROVADO podio={l['podio_igual']} abates={l['abates_iguais']} "
                      f"max_diff_timeline={l['max_diff_pontos_timeline']} eventos {l['eventos_accel']}/{l['eventos_rt']}")
            elif "status" in l and l["status"] == "REPROVADO":
                print(f"  par {l['par']}: REPROVADO podio={l['podio_igual']} abates={l['abates_iguais']} "
                      f"mortes={l['mortes_iguais']} max_diff_timeline={l['max_diff_pontos_timeline']} snaps={l['snapshots_mesmos_t']} "
                      f"eventos {l['eventos_accel']}/{l['eventos_rt']}")
            else:
                print("  ", l)
    else:
        print("Validacao aceleracao: nenhum par val_accel/val_rt encontrado.")

    # ---- selecao das partidas da analise principal
    principais = {}
    ignoradas = defaultdict(int)
    for rid, rec in sorted(recs.items()):
        inf = info(rec)
        if rid.startswith("val_") or RE_VAL.match(rid):
            ignoradas["validacao"] += 1
            continue
        if rid.startswith("probe_") or inf["modo"] not in MODOS or inf["rt"] or inf["dur"] < 30.0:
            ignoradas[f"fora_do_plano({rid})"] += 1
            continue
        try:
            bots, evs, hist = simular(rec)
        except Exception as e:  # noqa: BLE001
            ignoradas[f"erro_sim({rid}:{e})"] += 1
            continue
        principais[rid] = {"rec": rec, "info": inf, "bots": bots, "evs": evs, "hist": hist,
                           "tempos_hist": [0.0] + [e["t"] for e in evs], "dur": inf["dur"]}
    print(f"Partidas na analise principal: {len(principais)}  (ignoradas/outras: {sum(ignoradas.values())})")
    por_modo = defaultdict(lambda: defaultdict(int))
    for rid, ctx in principais.items():
        por_modo[ctx["info"]["modo"]][int(round(ctx["info"]["minutos"]))] += 1
    for modo in sorted(por_modo):
        print(f"  {modo}: " + ", ".join(f"{m} min={q}" for m, q in sorted(por_modo[modo].items())))
    if not principais:
        raise SystemExit("Nenhuma partida elegivel encontrada nos caminhos informados.")

    # ---- consistencia
    cons = {"ok": 0, "falhas": [], "toleradas": 0}
    for rid, ctx in principais.items():
        r = conferir(ctx["rec"], ctx["bots"], ctx["evs"], ctx["hist"])
        cons["toleradas"] += r["toleradas"]
        if r["ok"]:
            cons["ok"] += 1
        else:
            cons["falhas"].append({"partida": rid, "divergencias": r["divergencias"]})
    print(f"Consistencia da reconstrucao: {cons['ok']}/{len(principais)} partidas OK; "
          f"{len(cons['falhas'])} com divergencia; {cons['toleradas']} snapshots tolerados (evento no mesmo instante)")
    for f in cons["falhas"][:5]:
        print("  DIVERGENCIA", f["partida"], f["divergencias"][:2])

    # ---- avaliacao de todas as regras
    regras = montar_regras()
    por_partida = []  # linhas csv
    por_regra = defaultdict(list)  # nome -> [resultado]
    for rid, ctx in principais.items():
        for regra in regras:
            res = avaliar_regra(ctx["rec"], ctx, regra)
            if res is None:
                continue
            por_regra[regra["nome"]].append(res)
            por_partida.append(res)

    campos_partida = ["partida", "modo", "minutos_nominal", "semente", "rodizio", "regra", "familia", "rotulo",
                      "aplicavel", "encerrou", "fim_modo", "dur_s", "dur_min", "limite_s", "alvo",
                      "vencedor", "v_nivel", "v_carro", "pts_finais", "gap_final", "gap_2m", "empate_saldo",
                      "empate_topo", "trocas_lider", "virada_ult2", "clinch", "decidida_cedo", "lider3_co",
                      "lider3_sole", "negativos", "spread", "sd_within", "travada_fim", "kills_total", "kills_ult2",
                      "ratio_abates", "ratio_cap"]
    for l in por_partida:
        for c in campos_partida:
            l.setdefault(c, None)
    escrever_csv(saida / "regras_por_partida.csv", por_partida, campos_partida)

    # ---- agregados por regra e estrato
    presentes = [m for m in MODOS if any(x["modo"] == m for x in por_partida)]
    estratos = [("todas", lambda r: True)] + [(m, (lambda mm: (lambda r: r["modo"] == mm))(m)) for m in presentes]
    agregados = {}
    for regra in regras:
        rows = por_regra[regra["nome"]]
        for estrato, filtro in estratos:
            agregados[(regra["nome"], estrato)] = agregar([r for r in rows if filtro(r)])

    # ---- nota (so estrato 'todas' entre elegiveis)
    elegiveis = [g["nome"] for g in regras if portas(agregados[(g["nome"], "todas")])["elegivel"]]
    subs = {r: subvalores(agregados[(r, "todas")]) for r in elegiveis}
    pont = pontuar(subs, elegiveis) if elegiveis else {}

    # ---- bootstrap
    if not args.sem_boot and elegiveis:
        rows_boot = {r: [x for x in por_regra[r] if x["encerrou"]] for r in elegiveis}
        boot = bootstrap(rows_boot, elegiveis, pont, args.boot)
    else:
        boot = {"n_rep": 0, "vitorias_pct": {}, "nota_ic95": {}, "nota_media": {}}

    recomendacao = recomendar(elegiveis, pont, regras, boot) if elegiveis else None

    # ---- metricas_por_regra.csv
    campos_met = ["regra", "rotulo", "familia", "estrato", "n_total", "n_fim", "n_sem_fim", "fim_pct",
                  "P1_termina", "P2_duracao_10_15", "elegivel", "nota", "posicao",
                  "dur_media_min", "dur_sd_min", "dur_mediana_min", "dur_p10_min", "dur_p90_min", "dur_fora_10_15_pct",
                  "gap_mediano", "gap_medio", "gap_ate2_pct", "gap_ate4_pct", "gap_10mais_pct", "gap_2m_mediano",
                  "virada_ult2_pct", "sem_virada_ult2_pct", "trocas_media", "trocas_mediana",
                  "n_clinch", "clinch_medio", "clinch_mediano", "decidida_cedo_pct",
                  "n_lider3", "lider3_co_pct", "lider3_sole_pct",
                  "pts_min", "pts_mediano", "pts_max", "pts_medio", "pts_negativos_pct", "negativos_medio_por_partida",
                  "spread_medio", "sd_within_medio", "empate_saldo_pct", "empate_topo_pct", "vencedor_sem_empate_pct",
                  "travada_pct", "ratio_cap_medio", "ratio_abates_medio", "kills_ult2_medio", "kills_total_medio",
                  "kills_min_fim_medio", "kills_min_partida_medio", "partidas_zero_abates_pct",
                  "bloco_Suspense", "bloco_Anti_snowball", "bloco_Distribuicao", "bloco_Fluidez", "bloco_Duracao", "bloco_Termino"]
    met_linhas = []
    rank = {r: i + 1 for i, r in enumerate(sorted(elegiveis, key=lambda x: -pont[x]["nota"]))}
    for regra in regras:
        for estrato, _f in estratos:
            a = dict(agregados[(regra["nome"], estrato)])
            a.update({"regra": regra["nome"], "rotulo": regra["rotulo"], "familia": regra["familia"], "estrato": estrato})
            if estrato == "todas":
                p = portas(a)
                a.update(p)
                a["nota"] = round(pont[regra["nome"]]["nota"], 2) if regra["nome"] in pont else None
                a["posicao"] = rank.get(regra["nome"])
                if regra["nome"] in pont:
                    for bl in set(BLOCO.values()):
                        a["bloco_" + bl] = round(pont[regra["nome"]]["blocos"].get(bl, 0.0), 2)
            met_linhas.append(a)
    escrever_csv(saida / "metricas_por_regra.csv", met_linhas, campos_met)

    # ---- efeitos (bots, carros, niveis, esferas, proxies)
    botrows = []
    for rid in sorted(principais):
        ctx = principais[rid]
        inf = ctx["info"]
        rec = ctx["rec"]
        st, evs = ctx["hist"][-1], ctx["evs"]
        ordem, _ = _ordem(st, evs)
        pos = {slot: j + 1 for j, slot in enumerate(ordem)}
        for b in ctx["bots"]:
            i = int(b["slot"])
            cr = b.get("cruzou", {}) or {}
            botrows.append({
                "partida": rid, "modo": inf["modo"], "minutos": inf["minutos"], "semente": inf["semente"],
                "rodizio": inf["rodizio"], "slot": i, "nivel": b["nivel"], "carro": b["carro"],
                "posicao": pos[i], "venceu": pos[i] == 1,
                "empate_saldo_topo": bool(pos[i] == 1 and sum(1 for j in ordem if st["pts"][j] == st["pts"][i]) > 1),
                "pontos": st["pts"][i], "abates": st["abts"][i], "mortes": st["mrts"][i],
                "dano_causado": float(b.get("dano_causado", 0.0) or 0.0),
                "dano_batida": float(b.get("dano_batida", 0.0) or 0.0),
                "dano_recebido": float(b.get("dano_recebido", 0.0) or 0.0),
                "disparos": int(b.get("disparos", 0) or 0), "acertos": int(b.get("acertos", 0) or 0),
                "tempo_vivo": float(b.get("tempo_vivo_s", b.get("tempo_vivo", 0.0)) or 0.0),
                "distancia": float(b.get("distancia_m", b.get("distancia", 0.0)) or 0.0),
                "esferas": int(b.get("esferas_coletadas", b.get("esferas", 0)) or 0),
                "poderes_usados": int(b.get("poderes_usados", 0) or 0),
                "tempo_fuga_s": float(b.get("tempo_fuga_s", 0.0) or 0.0),
                "tempo_lento_s": float(b.get("tempo_lento_s", 0.0) or 0.0),
                "t_20": cr.get("20"), "t_30": cr.get("30"), "t_40": cr.get("40"), "t_50": cr.get("50"),
            })
    campos_bots = ["partida", "modo", "minutos", "semente", "rodizio", "slot", "nivel", "carro", "posicao", "venceu",
                   "empate_saldo_topo", "pontos", "abates", "mortes", "dano_causado", "dano_batida", "dano_recebido",
                   "disparos", "acertos", "tempo_vivo", "distancia", "esferas", "poderes_usados",
                   "tempo_fuga_s", "tempo_lento_s", "t_20", "t_30", "t_40", "t_50"]
    escrever_csv(saida / "bots_por_partida.csv", botrows, campos_bots)

    carros, niveis = gerar_efeitos_carros_niveis(botrows)
    escrever_csv(saida / "efeitos_carros.csv", carros)
    escrever_csv(saida / "efeitos_niveis.csv", niveis)
    poderes = gerar_efeitos_poderes(botrows)
    escrever_csv(saida / "efeitos_esferas.csv", poderes)
    campear = gerar_campear_fugir(botrows)
    escrever_csv(saida / "campear_fugir.csv", campear)

    # ---- grafico
    linhas_svg = []
    for regra in regras:
        a = agregados[(regra["nome"], "todas")]
        p = portas(a)
        stt = "finalista" if p["elegivel"] else ("porta" if regra["familia"] != "backend" else "porta")
        if regra["nome"] in pont:
            linhas_svg.append((regra["rotulo"], pont[regra["nome"]]["nota"], "finalista"))
        else:
            linhas_svg.append((regra["rotulo"], None, "porta"))
    linhas_svg.sort(key=lambda x: (-(x[1] if x[1] is not None else -1), x[0]))
    escrever_svg(saida / "notas_por_regra.svg", linhas_svg, elegiveis)

    # ---- resumo json (para o relatorio)
    resumo = {
        "n_partidas": len(principais), "por_modo_minutos": {m: dict(d) for m, d in por_modo.items()},
        "ignoradas": dict(ignoradas),
        "consistencia": {"ok": cons["ok"], "total": len(principais), "falhas": cons["falhas"], "toleradas": cons["toleradas"]},
        "validacao_aceleracao": val_linhas,
        "pesos": PESOS, "peso_bloco": dict(PESO_BLOCO),
        "elegiveis": elegiveis, "ranking": rank, "notas": {r: round(pont[r]["nota"], 2) for r in elegiveis},
        "blocos": {r: {k: round(v, 2) for k, v in pont[r]["blocos"].items()} for r in elegiveis},
        "bootstrap": boot,
        "recomendacao": recomendacao,
        "regras": {g["nome"]: g["rotulo"] for g in regras},
    }
    with open(saida / "analise_resumo.json", "w", encoding="utf-8") as f:
        json.dump(resumo, f, indent=2, ensure_ascii=False)

    # ---- saida no console
    print("\n=== RANKING (estrato todas) ===")
    for r in sorted(elegiveis, key=lambda x: -pont[x]["nota"]):
        b = pont[r]["blocos"]
        bv = boot.get("vitorias_pct", {}).get(r)
        print(f"  {resumo['regras'][r]:38s} nota={pont[r]['nota']:5.1f}  "
              f"Susp={b.get('Suspense',0):4.1f}/35 Anti={b.get('Anti-snowball',0):4.1f}/20 Dist={b.get('Distribuicao',0):4.1f}/15 "
              f"Fluid={b.get('Fluidez',0):4.1f}/15 Dur={b.get('Duracao',0):4.1f}/10 Fim={b.get('Termino',0):3.1f}/5 "
              f"boot={'' if bv is None else f'{bv:.0f}%'}")
    if recomendacao:
        print(f"\n>>> RECOMENDACAO: {recomendacao['rotulo']}  —  {recomendacao['motivo']}")
    print("\n=== NAO ELEGIVEIS / REFERENCIA ===")
    for regra in regras:
        if regra["nome"] in pont:
            continue
        a = agregados[(regra["nome"], "todas")]
        p = portas(a)
        print(f"  {regra['rotulo']:38s} n={a['n_total']:3d} fim={fmt(a['fim_pct'])}% dur={fmt(a.get('dur_media_min'),2)}min "
              f"P1={fmt(p['P1_termina'])} P2={fmt(p['P2_duracao_10_15'])}")
    print("\n=== PRINCIPAIS METRICAS (todas as partidas aplicaveis) ===")
    cab = f"{'regra':10s} {'n':>3s} {'fim%':>5s} {'dur':>5s} {'dp':>4s} {'gapMd':>5s} {'<=2%':>5s} {'vira%':>5s} {'troc':>4s} {'clin':>4s} {'cedo%':>5s} {'l3%':>4s} {'neg%':>5s} {'spread':>6s} {'trav%':>5s} {'rat':>4s}"
    print(cab)
    for regra in regras:
        a = agregados[(regra["nome"], "todas")]
        print(f"{regra['nome']:10s} {a['n_total']:3d} {fmt(a['fim_pct']):>5s} {fmt(a.get('dur_media_min'),2):>5s} {fmt(a.get('dur_sd_min'),2):>4s} "
              f"{fmt(a.get('gap_mediano')):>5s} {fmt(a.get('gap_ate2_pct')):>5s} {fmt(a.get('virada_ult2_pct')):>5s} {fmt(a.get('trocas_media')):>4s} "
              f"{fmt(a.get('clinch_medio'),2):>4s} {fmt(a.get('decidida_cedo_pct')):>5s} {fmt(a.get('lider3_co_pct')):>4s} {fmt(a.get('pts_negativos_pct')):>5s} "
              f"{fmt(a.get('spread_medio')):>6s} {fmt(a.get('travada_pct')):>5s} {fmt(a.get('ratio_cap_medio'),2):>4s}")
    print(f"\nArquivos escritos em {saida}")
    print("  metricas_por_regra.csv, regras_por_partida.csv, bots_por_partida.csv, efeitos_carros.csv, efeitos_niveis.csv,")
    print("  efeitos_esferas.csv, campear_fugir.csv, notas_por_regra.svg, analise_resumo.json"
          + (", validacao_aceleracao.csv" if val_linhas else ""))


if __name__ == "__main__":
    main()
