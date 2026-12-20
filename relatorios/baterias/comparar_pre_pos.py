#!/usr/bin/env python3
"""Compara a linha de base (precisao/bruto) com o pós-ajuste 93fa354 (precisao_pos/bruto).

As duas baterias são 40 partidas FFA de 5 min, mesmo plano de níveis/carros e mesmas sementes
(o jogo não é determinístico por semente, então valem como duas amostras independentes de 40
partidas). Cada métrica por carro é agregada por PARTIDA (cluster: um carro pode aparecer 2x
na mesma partida) e comparada por teste de permutação bicaudal (80 partidas, 40/40, 5000
permutações) e IC 95% bootstrap independente (3000 reamostragens por grupo).

Uso: python comparar_pre_pos.py [pasta_base] [pasta_pos]   (padrão: ./precisao ./precisao_pos)
Saída: <pasta_pos>/comparativo_pre_pos.csv
"""
import csv
import json
import math
import os
import random
import statistics
import sys
from collections import Counter, defaultdict
from pathlib import Path

CARROS = ["Buggy", "Mini Tanque", "Interceptador", "Razor"]
FAIXAS = ["0-10", "10-20", "20-35", "35+"]
SEED = 20261221
N_PERM = 5000
N_BOOT = 3000
N_MATCHES = 40


def carregar_partidas(pasta):
    """Devolve {partida_id: [linhas de bot com 'venceu' e 'posicao_final']}."""
    por = {}
    for a in sorted(Path(pasta, "bruto").glob("ffa_*.json")):
        d = json.load(open(a, encoding="utf-8"))
        bots = [dict(b) for b in d.get("bots", [])]
        if len(bots) != 5:
            raise SystemExit(f"{a}: esperava 5 bots, veio {len(bots)}")
        # vencedor: saldo -> abates -> menos mortes -> dano causado (mesmo desempate do harness)
        ordem = sorted(bots, key=lambda b: (int(b.get("saldo", 0)), int(b.get("abates", 0)), -int(b.get("mortes", 0)), float(b.get("dano_causado", 0.0))), reverse=True)
        for i, b in enumerate(ordem):
            b["posicao_final"] = i + 1
            b["venceu"] = (i == 0)
        por[d.get("partida_id", a.stem)] = bots
    return por


def compor(por_partida, carro):
    """Lista de dicionários por partida com somas/contagens das aparições do carro."""
    out = []
    for pid, bots in sorted(por_partida.items()):
        rs = [b for b in bots if b["carro"] == carro]
        if not rs:
            out.append({"partida": pid, "n": 0})
            continue
        m = {"partida": pid, "n": len(rs), "venceu": sum(1 for b in rs if b.get("venceu")), "disparos": 0, "acertos": 0,
             "teleguiados": 0, "tiros_sem_alvo": 0, "expirados": 0, "tiros_com_alvo": 0, "mira_ativa": 0,
             "dano_causado": 0.0, "dano_direto": 0.0, "dano_splash": 0.0, "dano_batida": 0.0, "dano_recebido": 0.0,
             "tempo_vivo": 0.0, "tempo_sem_municao": 0.0, "tempo_recarga": 0.0, "abates": 0, "mortes": 0, "vida_media_soma": 0.0,
             "vida_1a_soma": 0.0, "vida_1a_n": 0, "saldo": 0}
        for f in FAIXAS:
            fx = (rs[0].get("faixas") or {}).get(f, {}) if False else None
            m["fx_" + f + "_disp"] = 0
            m["fx_" + f + "_acert"] = 0
        for b in rs:
            m["disparos"] += int(b.get("disparos", 0))
            m["acertos"] += int(b.get("acertos_carro", 0))
            m["teleguiados"] += int(b.get("tiros_teleguiados", 0))
            m["tiros_sem_alvo"] += int(b.get("tiros_sem_alvo", 0))
            m["tiros_com_alvo"] += int(b.get("tiros_com_alvo", 0))
            m["mira_ativa"] += int(b.get("tiros_mira_ativa", 0))
            m["expirados"] += int(b.get("erros_expirado", 0))
            m["dano_causado"] += float(b.get("dano_causado", 0.0) or 0.0)
            m["dano_direto"] += float(b.get("dano_direto", 0.0) or 0.0)
            m["dano_splash"] += float(b.get("dano_splash", 0.0) or 0.0)
            m["dano_batida"] += float(b.get("dano_batida", 0.0) or 0.0)
            m["dano_recebido"] += float(b.get("dano_recebido", 0.0) or 0.0)
            m["tempo_vivo"] += float(b.get("tempo_vivo_s", 0.0) or 0.0)
            m["tempo_sem_municao"] += float(b.get("tempo_sem_municao_s", 0.0) or 0.0)
            m["tempo_recarga"] += float(b.get("tempo_recarga_s", 0.0) or 0.0)
            m["abates"] += int(b.get("abates", 0))
            m["mortes"] += int(b.get("mortes", 0))
            m["vida_media_soma"] += float(b.get("vida_media_s", 0.0) or 0.0)
            t1 = float(b.get("tempo_1a_morte_s", -1.0) or -1.0)
            if t1 >= 0.0:
                m["vida_1a_soma"] += t1
                m["vida_1a_n"] += 1
            m["saldo"] += int(b.get("saldo", 0))
            fx = b.get("faixas") or {}
            for f in FAIXAS:
                m["fx_" + f + "_disp"] += int((fx.get(f) or {}).get("disp", 0))
                m["fx_" + f + "_acert"] += int((fx.get(f) or {}).get("acert", 0))
        out.append(m)
    return out


def _sel(arrs, idxs, campo):
    return sum(arrs[i][campo] for i in idxs)


def comparar(ms_base, ms_pos, num, den, escala=1.0, modo="ratio", rng=None):
    """num/den podem ser nome de campo (somado por partida) ou None para contar 1 (por partida).
    modo 'ratio': sum(num)/sum(den)*escala; 'soma': sum(num)*escala; 'aparicao': sum(num)/sum(n)*escala."""
    campos_base = ms_base
    nb = len(campos_base)
    np_ = len(ms_pos)

    def valor(ms, idxs):
        a = sum((ms[i][num] if num else 1) for i in idxs) * escala
        if modo == "soma":
            return a
        if modo == "aparicao":
            return a / max(1, sum(ms[i]["n"] for i in idxs))
        b = sum((ms[i][den] if den else 1) for i in idxs)
        return a / b if b else 0.0

    todos = ms_base + ms_pos
    obs = valor(ms_pos, range(np_)) - valor(ms_base, range(nb))
    # permutação: redivide as 80 partidas em 40/40
    pool_n = nb + np_
    cnt = 0
    for _ in range(N_PERM):
        ids = list(range(pool_n))
        rng.shuffle(ids)
        a = valor(todos, ids[:np_])
        b = valor(todos, ids[np_:])
        if abs(a - b) >= abs(obs) - 1e-12:
            cnt += 1
    p = (cnt + 1) / (N_PERM + 1)
    # bootstrap independente por grupo
    difs = []
    ib = list(range(nb))
    ip = list(range(np_))
    for _ in range(N_BOOT):
        sb = [ib[rng.randrange(nb)] for _ in range(nb)]
        sp = [ip[rng.randrange(np_)] for _ in range(np_)]
        difs.append(valor(ms_pos, sp) - valor(ms_base, sb))
    difs.sort()
    lo, hi = difs[int(0.025 * N_BOOT)], difs[int(0.975 * N_BOOT) - 1]
    v_base = valor(ms_base, range(nb))
    v_pos = valor(ms_pos, range(np_))
    return v_base, v_pos, obs, lo, hi, p


def wilson(k, n, z=1.959964):
    if n == 0:
        return None, None
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return 100 * max(0.0, c - h), 100 * min(1.0, c + h)


def main():
    pasta_base = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent / "precisao"
    pasta_pos = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).resolve().parent / "precisao_pos"
    base = carregar_partidas(pasta_base)
    pos = carregar_partidas(pasta_pos)
    print(f"Partidas: base={len(base)} ({pasta_base}) | pos={len(pos)} ({pasta_pos})")
    if len(base) != N_MATCHES or len(pos) != N_MATCHES:
        raise SystemExit(f"esperava {N_MATCHES} partidas em cada bateria")
    rng = random.Random(SEED)
    specs = [
        # nome, num, den, escala, modo, unidade
        ("vitorias_contagem_40", "venceu", None, 1.0, "soma", "partidas"),
        ("precisao_pct", "acertos", "disparos", 100.0, "ratio", "%"),
        ("teleguiados_pct", "teleguiados", "disparos", 100.0, "ratio", "%"),
        ("precisao_0_10_pct", "fx_0-10_acert", "fx_0-10_disp", 100.0, "ratio", "%"),
        ("precisao_10_20_pct", "fx_10-20_acert", "fx_10-20_disp", 100.0, "ratio", "%"),
        ("precisao_20_35_pct", "fx_20-35_acert", "fx_20-35_disp", 100.0, "ratio", "%"),
        ("precisao_35mais_pct", "fx_35+_acert", "fx_35+_disp", 100.0, "ratio", "%"),
        ("disparos_por_partida", "disparos", None, 1.0, "soma", "tiros"),
        ("teleguiados_contagem", "teleguiados", None, 1.0, "soma", "tiros"),
        ("expirados_contagem", "expirados", None, 1.0, "soma", "tiros"),
        ("dano_direto_por_partida", "dano_direto", None, 1.0, "soma", "dano"),
        ("dano_splash_por_partida", "dano_splash", None, 1.0, "soma", "dano"),
        ("dano_arma_por_partida", None, None, 1.0, "soma", "dano"),  # calculado abaixo
        ("dano_causado_por_partida", "dano_causado", None, 1.0, "soma", "dano"),
        ("dps_arma_total", None, None, 1.0, "ratio", "dano/s"),
        ("abates_por_partida", "abates", None, 1.0, "soma", "abates"),
        ("mortes_por_partida", "mortes", None, 1.0, "soma", "mortes"),
        ("vida_media_s_por_aparicao", "vida_media_soma", None, 1.0, "aparicao", "s"),
        ("primeira_morte_s_por_aparicao", "vida_1a_soma", "vida_1a_n", 1.0, "ratio", "s"),
        ("tiros_por_min_vivo", "disparos", "tempo_vivo", 60.0, "ratio", "tiros/min"),
        ("tempo_sem_municao_pct_vivo", "tempo_sem_municao", "tempo_vivo", 100.0, "ratio", "%"),
        ("tempo_recarga_pct_vivo", "tempo_recarga", "tempo_vivo", 100.0, "ratio", "%"),
    ]
    linhas = []
    for car in CARROS:
        mb = compor(base, car)
        mp = compor(pos, car)
        # campos derivados (arma = direto + splash)
        for m in mb + mp:
            m["dano_arma"] = m["dano_direto"] + m["dano_splash"]
        # vitórias por aparição
        for conjunto_nome, ms in (("base", mb), ("pos", mp)):
            pass
        for nome, num, den, escala, modo, unid in specs:
            if nome == "dano_arma_por_partida":
                num, den, modo = "dano_arma", None, "soma"
            if nome == "dps_arma_total":
                num, den, modo = "dano_arma", "tempo_vivo", "ratio"
            vb, vp, dif, lo, hi, p = comparar(mb, mp, num, den, escala, modo, rng)
            linhas.append({"carro": car, "metrica": nome, "unidade": unid, "modo": modo,
                           "base": round(vb, 3), "pos": round(vp, 3), "dif_pos_menos_base": round(dif, 3),
                           "ic95_dif_low": round(lo, 3), "ic95_dif_high": round(hi, 3), "p_perm_bicaudal": round(p, 4),
                           "significativo_0_05": p < 0.05})
    # vitórias por aparição e denominadores
    extras = []
    for car in CARROS:
        for rot, dados in (("base", base), ("pos", pos)):
            bots = [b for bs in dados.values() for b in bs if b["carro"] == car]
            vit = sum(1 for b in bots if b.get("venceu"))
            extras.append({"carro": car, "bateria": rot, "aparicoes": len(bots), "vitorias_aparicoes": vit,
                           "vitorias_por_aparicao_pct": round(100 * vit / len(bots), 2)})
    with open(pasta_pos / "comparativo_pre_pos.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(linhas[0].keys()), delimiter=";")
        w.writeheader()
        w.writerows(linhas)
    with open(pasta_pos / "comparativo_winrate_aparicoes.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(extras[0].keys()), delimiter=";")
        w.writeheader()
        w.writerows(extras)

    idx = {(l["carro"], l["metrica"]): l for l in linhas}
    print("\n=== VITÓRIAS (partidas ganhas de 40; e por aparição) ===")
    for e_b, e_p in zip(extras[::2], extras[1::2]):
        l = idx[(e_b["carro"], "vitorias_contagem_40")]
        wb = wilson(int(round(l["base"])), 40)
        wp = wilson(int(round(l["pos"])), 40)
        print(f"{e_b['carro']:13s} base {int(round(l['base'])):2d}/40 ({100*l['base']/40:5.1f}% IC {wb[0]:.0f}-{wb[1]:.0f}%) | pos {int(round(l['pos'])):2d}/40 ({100*l['pos']/40:5.1f}% IC {wp[0]:.0f}-{wp[1]:.0f}%) | "
              f"dif {int(round(l['dif_pos_menos_base'])):+d} partidas, p={l['p_perm_bicaudal']:.3f} | por aparição base {e_b['vitorias_aparicoes']}/{e_b['aparicoes']} ({e_b['vitorias_por_aparicao_pct']:.1f}%) pos {e_p['vitorias_aparicoes']}/{e_p['aparicoes']} ({e_p['vitorias_por_aparicao_pct']:.1f}%)")
    print("\n=== COMPARATIVO POR CARRO ===")
    for car in CARROS:
        print(f"-- {car}")
        for nome in ["precisao_pct", "teleguiados_pct", "precisao_0_10_pct", "precisao_10_20_pct", "precisao_20_35_pct", "precisao_35mais_pct", "disparos_por_partida", "teleguiados_contagem", "expirados_contagem", "dano_direto_por_partida", "dano_splash_por_partida", "dano_arma_por_partida", "dano_causado_por_partida", "dps_arma_total", "abates_por_partida", "mortes_por_partida", "vida_media_s_por_aparicao", "primeira_morte_s_por_aparicao", "tiros_por_min_vivo", "tempo_sem_municao_pct_vivo", "tempo_recarga_pct_vivo"]:
            l = idx[(car, nome)]
            estrela = "*" if l["significativo_0_05"] else " "
            print(f"   {nome:30s} {l['base']:9.2f} -> {l['pos']:9.2f}  dif {l['dif_pos_menos_base']:+8.2f} IC[{l['ic95_dif_low']:+.2f},{l['ic95_dif_high']:+.2f}] p={l['p_perm_bicaudal']:.4f}{estrela}")
    # consistência dano causado x componentes
    print("\n=== Consistência dano_causado vs direto+splash+batida (média por aparição, 50 aparições/carro) ===")
    for rot, dados in (("base", base), ("pos", pos)):
        for car in CARROS:
            rs = [b for bs in dados.values() for b in bs if b["carro"] == car]
            mc = statistics.mean(float(b.get("dano_causado", 0.0)) for b in rs)
            comp = statistics.mean(float(b.get("dano_direto", 0.0)) + float(b.get("dano_splash", 0.0)) + float(b.get("dano_batida", 0.0)) for b in rs)
            print(f"  {rot:4s} {car:13s} causado={mc:7.1f} | direto+splash+batida={comp:7.1f} | diferença={mc - comp:+6.1f}")
    print("\nCSV:", pasta_pos / "comparativo_pre_pos.csv")


if __name__ == "__main__":
    main()
