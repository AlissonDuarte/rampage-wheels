#!/usr/bin/env python3
"""Juiz da campanha de equilíbrio (QA). Lê uma bateria FFA (bruto/*.json, 40 ou 80 partidas),
calcula as métricas por carro, aplica as portas do alvo do dono e (opcionalmente) compara
com uma bateria-base por partida (permutação bicaudal).

Uso:
  python equilibrio_juiz.py <pasta_bateria> [--base <pasta_base>] [--rodada N] [--rotulo "R1"] [--conf]

Saídas: <pasta_bateria>/veredito_qa.md, <pasta_bateria>/veredito_qa.json e (com --rodada)
uma linha nova em <pasta_bateria>/../EQUILIBRIO_QA_RODADAS.csv.
"""
import argparse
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
NIVEIS_COMPETITIVOS = ["medio", "dificil", "ultra"]
SEED = 20261222
N_PERM = 5000
N_BOOT = 2000


def wilson_pct(k, n, z=1.959964):
    if n == 0:
        return None, None
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return 100 * max(0.0, c - h), 100 * min(1.0, c + h)


def boot_ratio_pct(por_partida, num, den, rng, n_boot=N_BOOT):
    ids = list(por_partida.keys())
    if not ids:
        return None, None
    vals = []
    for _ in range(n_boot):
        a = b = 0.0
        for _ in range(len(ids)):
            d = por_partida[ids[rng.randrange(len(ids))]]
            a += d.get(num, 0.0)
            b += d.get(den, 0.0)
        vals.append(100.0 * a / b if b else None)
    vals = [v for v in vals if v is not None]
    if not vals:
        return None, None
    vals.sort()
    return vals[int(0.025 * n_boot)], vals[int(0.975 * n_boot) - 1]


def carregar(pasta):
    partidas = {}
    pastas = [Path(pasta) / "bruto", Path(pasta)]
    arqs = []
    for p in pastas:
        if p.is_dir():
            arqs = sorted(p.glob("*.json"))
            if arqs:
                break
    for a in arqs:
        try:
            d = json.load(open(a, encoding="utf-8"))
        except Exception:  # noqa: BLE001
            continue
        if not isinstance(d, dict) or d.get("modo") == "estatico" or not isinstance(d.get("bots"), list) or len(d["bots"]) != 5:
            continue
        pid = str(d.get("partida_id") or a.stem)
        bots = [dict(b) for b in d["bots"]]
        for i, b in enumerate(sorted(bots, key=lambda x: (int(x.get("saldo", 0)), int(x.get("abates", 0)), -int(x.get("mortes", 0)), float(x.get("dano_causado", 0.0))), reverse=True)):
            b["_pos"] = i + 1
        partidas[pid] = bots
    if not partidas:
        raise SystemExit(f"nenhuma partida FFA encontrada em {pasta}/bruto")
    return partidas


def resumir(partidas, carro, rng):
    """Métricas do carro, com agregados por partida (cluster)."""
    n = len(partidas)
    por = {}
    apps = 0
    wins = 0
    total_kills = 0
    total_deaths = 0
    for pid, bots in partidas.items():
        rs = [b for b in bots if b["carro"] == carro]
        app = len(rs)
        vit = 1 if any(b.get("abates") is not None and b["_pos"] == 1 for b in rs) else 0
        # o vencedor da partida é o bot _pos == 1; a vitória do carro é 1 se o vencedor for deste carro
        vencedor = [b for b in bots if b["_pos"] == 1]
        vit = 1 if vencedor and vencedor[0]["carro"] == carro else 0
        d = {"n": app, "win": vit, "kills": 0, "deaths": 0, "dano_causado": 0.0, "dano_direto": 0.0, "dano_splash": 0.0, "disparos": 0, "acertos": 0,
             "teleguiados": 0, "tempo_vivo": 0.0, "tempo_sem_municao": 0.0, "tempo_recarga": 0.0, "vida_media_soma": 0.0, "exp": 0,
             "fx35_disp": 0, "fx35_acert": 0, "saldo": 0}
        for b in rs:
            d["kills"] += int(b.get("abates", 0))
            d["deaths"] += int(b.get("mortes", 0))
            d["dano_causado"] += float(b.get("dano_causado", 0.0) or 0.0)
            d["dano_direto"] += float(b.get("dano_direto", 0.0) or 0.0)
            d["dano_splash"] += float(b.get("dano_splash", 0.0) or 0.0)
            d["disparos"] += int(b.get("disparos", 0))
            d["acertos"] += int(b.get("acertos_carro", 0))
            d["teleguiados"] += int(b.get("tiros_teleguiados", 0))
            d["tempo_vivo"] += float(b.get("tempo_vivo_s", 0.0) or 0.0)
            d["tempo_sem_municao"] += float(b.get("tempo_sem_municao_s", 0.0) or 0.0)
            d["tempo_recarga"] += float(b.get("tempo_recarga_s", 0.0) or 0.0)
            d["vida_media_soma"] += float(b.get("vida_media_s", 0.0) or 0.0)
            d["exp"] += int(b.get("erros_expirado", 0))
            d["saldo"] += int(b.get("saldo", 0))
            fx = (b.get("faixas") or {}).get("35+") or {}
            d["fx35_disp"] += int(fx.get("disp", 0))
            d["fx35_acert"] += int(fx.get("acert", 0))
        # se o carro tem 2 bots na partida, a vitória é do bot vencedor; "win" por partida já é 1 se o vencedor é deste carro
        por[pid] = d
        apps += app
        wins += vit
        total_kills += d["kills"]
        total_deaths += d["deaths"]
    soma = lambda k: sum(d[k] for d in por.values())  # noqa: E731
    disp, acert = int(soma("disparos")), int(soma("acertos"))
    tv = soma("tempo_vivo")
    wlo, whi = wilson_pct(wins, n)
    acc_lo, acc_hi = boot_ratio_pct(por, "acertos", "disparos", rng)
    fx_lo, fx_hi = boot_ratio_pct(por, "fx35_acert", "fx35_disp", rng)
    return {
        "partidas": n, "aparicoes": apps, "vitorias": wins, "vitorias_pct_partidas": round(100.0 * wins / n, 2),
        "vitorias_pct_aparicoes": round(100.0 * wins / apps, 2) if apps else None, "ic95_wilson_low": None if wlo is None else round(wlo, 1),
        "ic95_wilson_high": None if whi is None else round(whi, 1),
        "precisao_pct": round(100.0 * acert / disp, 2) if disp else None, "precisao_ic_low": None if acc_lo is None else round(acc_lo, 2),
        "precisao_ic_high": None if acc_hi is None else round(acc_hi, 2),
        "teleguiados_pct": round(100.0 * soma("teleguiados") / disp, 2) if disp else None,
        "precisao_35mais_pct": round(100.0 * soma("fx35_acert") / soma("fx35_disp"), 2) if soma("fx35_disp") else None,
        "precisao_35mais_ic_low": None if fx_lo is None else round(fx_lo, 2), "precisao_35mais_ic_high": None if fx_hi is None else round(fx_hi, 2),
        "abates_total": int(total_kills), "mortes_total": int(total_deaths),
        "abates_por_aparicao": round(total_kills / apps, 2) if apps else None, "mortes_por_aparicao": round(total_deaths / apps, 2) if apps else None,
        "abates_por_partida": round(total_kills / n, 2), "mortes_por_partida": round(total_deaths / n, 2),
        "saldo_medio_aparicao": round(soma("saldo") / apps, 2) if apps else None,
        "dano_causado_medio_aparicao": round(soma("dano_causado") / apps, 1) if apps else None,
        "dano_arma_medio_aparicao": round((soma("dano_direto") + soma("dano_splash")) / apps, 1) if apps else None,
        "dps_arma": round((soma("dano_direto") + soma("dano_splash")) / tv, 2) if tv else None,
        "vida_media_s": round(soma("vida_media_soma") / apps, 1) if apps else None,
        "sem_municao_pct": round(100.0 * soma("tempo_sem_municao") / tv, 1) if tv else None,
        "recarga_pct": round(100.0 * soma("tempo_recarga") / tv, 1) if tv else None,
        "expirados": int(soma("exp")),
        "_por_partida": por,
    }


def perm_wins(base, pos, carro, rng):
    """Diferença de taxa de vitória por partida (pos − base), permutação bicaudal com grupos de tamanhos dados."""
    def arr(partidas):
        return [1.0 if [b for b in bots if b["_pos"] == 1][0]["carro"] == carro else 0.0 for bots in partidas.values()]
    a, b = arr(base), arr(pos)
    obs = statistics.mean(b) - statistics.mean(a)
    pool = a + b
    na = len(a)
    cnt = 0
    for _ in range(N_PERM):
        rng.shuffle(pool)
        d = statistics.mean(pool[na:]) - statistics.mean(pool[:na])
        if abs(d) >= abs(obs) - 1e-12:
            cnt += 1
    return obs, (cnt + 1) / (N_PERM + 1)


def perm_ratio(base, pos, carro, num, den, rng):
    def arr(partidas):
        out = []
        for bots in partidas.values():
            rs = [b for b in bots if b["carro"] == carro]
            if num == "win":
                v = [b for b in bots if b["_pos"] == 1][0]["carro"] == carro
                out.append((1.0 if v else 0.0, 1.0))
            elif num == "kills":
                out.append((float(sum(int(b.get("abates", 0)) for b in rs)), float(len(rs)) if rs else 1.0))
            else:
                n_, d_ = 0.0, 0.0
                for b in rs:
                    n_ += float(b.get(num, 0.0) or 0.0)
                    d_ += float(b.get(den, 0.0) or 0.0)
                out.append((n_, d_))
        return out
    a, b = arr(base), arr(pos)
    def val(sample):
        n_ = sum(x[0] for x in sample)
        d_ = sum(x[1] for x in sample)
        return n_ / d_ if d_ else 0.0
    obs = val(b) - val(a)
    pool = a + b
    na = len(a)
    cnt = 0
    for _ in range(N_PERM):
        rng.shuffle(pool)
        d = val(pool[na:]) - val(pool[:na])
        if abs(d) >= abs(obs) - 1e-12:
            cnt += 1
    return obs, (cnt + 1) / (N_PERM + 1)


def avaliar(partidas, base=None, rotulo="", rng=None):
    n = len(partidas)
    lo = int(round(0.10 * n - 1e-9))
    hi = int(round(0.35 * n + 1e-9)) if n < 60 else int(math.floor(0.35 * n + 1e-9))
    if n == 40:
        lo, hi = 4, 14
    elif n == 80:
        lo, hi = 8, 28
    res = {}
    for car in CARROS:
        res[car] = resumir(partidas, car, rng)
    total_kills = sum(res[c]["abates_total"] for c in CARROS)
    total_apps = sum(res[c]["aparicoes"] for c in CARROS)
    media_abates = total_kills / total_apps if total_apps else 0.0
    minimo_abates = 0.70 * media_abates
    for car in CARROS:
        res[car]["abates_vs_media_geral_pct"] = round(100.0 * res[car]["abates_por_aparicao"] / media_abates, 1) if media_abates else None
        res[car]["dentro_da_porta_vitorias"] = lo <= res[car]["vitorias"] <= hi
        res[car]["dentro_da_porta_abates"] = res[car]["abates_por_aparicao"] >= minimo_abates - 1e-9
    # carro × nível do bot que pilotava
    nivel = {}
    for car in CARROS:
        nivel[car] = {}
        for nv in ["facil", "medio", "dificil", "ultra"]:
            vit = 0
            apps = 0
            for bots in partidas.values():
                vencedor = [b for b in bots if b["_pos"] == 1][0]
                for b in bots:
                    if b["carro"] == car and b.get("nivel") == nv:
                        apps += 1
                        if vencedor is b or vencedor["slot"] == b["slot"]:
                            vit += 1
            nivel[car][nv] = {"vitorias": vit, "aparicoes": apps}
    minimo_vit_nivel = 1 if n < 60 else 2
    viabilidade = {}
    for nv in NIVEIS_COMPETITIVOS:
        viaveis = [car for car in CARROS if nivel[car][nv]["vitorias"] >= minimo_vit_nivel]
        viabilidade[nv] = {"carros_viaveis": viaveis, "ok": len(viaveis) >= 2}
    # escore de distância às portas (para parada de 3 rodadas sem melhora)
    excesso_vit = sum(max(0, lo - res[c]["vitorias"]) + max(0, res[c]["vitorias"] - hi) for c in CARROS)
    excesso_ab = sum(max(0.0, minimo_abates - res[c]["abates_por_aparicao"]) for c in CARROS)
    portas = {
        "n_partidas": n, "min_vitorias": lo, "max_vitorias": hi,
        "vitorias_ok": all(res[c]["dentro_da_porta_vitorias"] for c in CARROS),
        "abates_media_geral": round(media_abates, 3), "abates_minimo_70pct": round(minimo_abates, 3),
        "abates_ok": all(res[c]["dentro_da_porta_abates"] for c in CARROS),
        "viabilidade_ok": all(v["ok"] for v in viabilidade.values()), "viabilidade": viabilidade,
        "tudo_ok": all(res[c]["dentro_da_porta_vitorias"] and res[c]["dentro_da_porta_abates"] for c in CARROS) and all(v["ok"] for v in viabilidade.values()),
        "excesso_vitorias": excesso_vit, "excesso_abates": round(excesso_ab, 3), "excesso_total": round(excesso_vit + excesso_ab, 3),
    }
    comp = {}
    if base is not None:
        for car in CARROS:
            d_win, p_win = perm_ratio(base, partidas, car, "win", None, rng)
            d_acc, p_acc = perm_ratio(base, partidas, car, "acertos", "disparos", rng)
            d_kill, p_kill = perm_ratio(base, partidas, car, "kills", None, rng)
            comp[car] = {"dif_vitorias_pct_partidas_pp": round(100 * d_win, 2), "p_vitorias": round(p_win, 4),
                         "dif_precisao_pp": round(100 * d_acc, 2), "p_precisao": round(p_acc, 4),
                         "dif_abates_por_aparicao": round(d_kill, 3), "p_abates": round(p_kill, 4)}
    return {"rotulo": rotulo, "portas": portas, "carros": res, "nivel": nivel, "comparacao_base": comp}


def fmt_ci(lo, hi):
    if lo is None or hi is None:
        return "—"
    return f"[{lo:.1f}–{hi:.1f}]"


def escrever_md(ver, base_n=None):
    p = ver["portas"]
    r = ver["carros"]
    comp = ver["comparacao_base"]
    L = []
    L.append(f"# Veredito QA — {ver['rotulo']} ({p['n_partidas']} partidas FFA de 5 min)\n")
    L.append(f"**Portas do alvo (n={p['n_partidas']}):** vitórias por carro entre **{p['min_vitorias']} e {p['max_vitorias']}**; abates por aparição ≥ **{p['abates_minimo_70pct']:.2f}** (70% da média geral {p['abates_media_geral']:.2f}); ≥2 carros vencedores por nível em Médio/Difícil/Ultra.\n")
    L.append(f"**Resultado:** vitórias {'OK' if p['vitorias_ok'] else 'FALHOU'} · abates {'OK' if p['abates_ok'] else 'FALHOU'} · viabilidade por nível {'OK' if p['viabilidade_ok'] else 'FALHOU'} ⇒ **{'ATINGIU O ALVO' if p['tudo_ok'] else 'NÃO ATINGIU O ALVO'}** (excesso total {p['excesso_total']}).\n")
    L.append("| Carro | Vitórias | % partidas | IC 95% Wilson | % aparições | Precisão [IC boot] | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS arma | Sem munição | Recarga |")
    L.append("| --- | ---: | ---: | :---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |")
    for car in CARROS:
        c = r[car]
        okv = "OK" if c["dentro_da_porta_vitorias"] else "FORA"
        oka = "OK" if c["dentro_da_porta_abates"] else "FORA"
        L.append(f"| **{car}** | **{c['vitorias']}/{c['partidas']}** ({okv}) | {c['vitorias_pct_partidas']:.1f}% | {fmt_ci(c['ic95_wilson_low'], c['ic95_wilson_high'])} | {c['vitorias_pct_aparicoes']:.1f}% | {c['precisao_pct']:.2f}% [{c['precisao_ic_low']:.1f}–{c['precisao_ic_high']:.1f}] | {c['precisao_35mais_pct']:.1f}% | {c['teleguiados_pct']:.1f}% | {c['abates_por_aparicao']:.2f} ({c['abates_vs_media_geral_pct']:.1f}%) ({oka}) | {c['mortes_por_aparicao']:.2f} | {c['saldo_medio_aparicao']:+.2f} | {c['dps_arma']:.2f} | {c['sem_municao_pct']:.1f}% | {c['recarga_pct']:.1f}% |")
    L.append("")
    L.append("**Vitórias por carro × nível do bot que pilotava (vitórias/aparições):**\n")
    L.append("| Nível | " + " | ".join(CARROS) + " | Carros viáveis |")
    L.append("| --- | " + " | ".join(["---:"] * len(CARROS)) + " | --- |")
    for nv in ["facil", "medio", "dificil", "ultra"]:
        cels = [f"{ver['nivel'][c][nv]['vitorias']}/{ver['nivel'][c][nv]['aparicoes']}" for c in CARROS]
        if nv == "facil":
            obs = "isento (0 vitórias de qualquer carro em lobby misto)"
        else:
            v = p["viabilidade"][nv]
            obs = f"{'OK' if v['ok'] else 'FALHOU'}: {', '.join(v['carros_viaveis']) or 'nenhum'}"
        L.append(f"| {nv.capitalize()} | " + " | ".join(cels) + f" | {obs} |")
    L.append("")
    if comp:
        L.append("**Comparação com a base (por partida, permutação bicaudal):**\n")
        L.append("| Carro | Δ vitórias (pp das partidas) | p | Δ precisão (pp) | p | Δ abates/apar. | p |")
        L.append("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
        for car in CARROS:
            c = comp[car]
            L.append(f"| {car} | {c['dif_vitorias_pct_partidas_pp']:+.2f} | {c['p_vitorias']:.4f} | {c['dif_precisao_pp']:+.2f} | {c['p_precisao']:.4f} | {c['dif_abates_por_aparicao']:+.3f} | {c['p_abates']:.4f} |")
        L.append("")
    return "\n".join(L) + "\n"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pasta")
    ap.add_argument("--base", default=None)
    ap.add_argument("--rodada", default=None)
    ap.add_argument("--rotulo", default="")
    args = ap.parse_args()
    rng = random.Random(SEED)
    partidas = carregar(args.pasta)
    base = carregar(args.base) if args.base else None
    rot = args.rotulo or (f"Rodada {args.rodada}" if args.rodada else Path(args.pasta).name)
    ver = avaliar(partidas, base, rot, rng)
    md = escrever_md(ver, len(base) if base else None)
    out = Path(args.pasta)
    (out / "veredito_qa.md").write_text(md, encoding="utf-8")
    # JSON sem os agregados por partida (pesados)
    leve = json.loads(json.dumps(ver, default=str))
    for car in CARROS:
        leve["carros"][car].pop("_por_partida", None)
    (out / "veredito_qa.json").write_text(json.dumps(leve, indent=2, ensure_ascii=False), encoding="utf-8")
    print(md)
    if args.rodada:
        csv_path = out.parent / "EQUILIBRIO_QA_RODADAS.csv"
        campos = ["rodada", "rotulo", "pasta", "n_partidas", "min_vit", "max_vit", "tudo_ok", "excesso_total",
                  "vit_Buggy", "vit_Mini_Tanque", "vit_Interceptador", "vit_Razor",
                  "abates_pct_Buggy", "abates_pct_Mini_Tanque", "abates_pct_Interceptador", "abates_pct_Razor",
                  "precisao_Buggy", "precisao_Mini_Tanque", "precisao_Interceptador", "precisao_Razor",
                  "sem_municao_pct_Buggy", "dps_Buggy", "viaveis_medio", "viaveis_dificil", "viaveis_ultra"]
        novo = not csv_path.exists()
        p = ver["portas"]
        r = ver["carros"]
        linha = {"rodada": args.rodada, "rotulo": rot, "pasta": str(out), "n_partidas": p["n_partidas"], "min_vit": p["min_vitorias"], "max_vit": p["max_vitorias"],
                 "tudo_ok": p["tudo_ok"], "excesso_total": p["excesso_total"],
                 "vit_Buggy": r["Buggy"]["vitorias"], "vit_Mini_Tanque": r["Mini Tanque"]["vitorias"], "vit_Interceptador": r["Interceptador"]["vitorias"], "vit_Razor": r["Razor"]["vitorias"],
                 "abates_pct_Buggy": r["Buggy"]["abates_vs_media_geral_pct"], "abates_pct_Mini_Tanque": r["Mini Tanque"]["abates_vs_media_geral_pct"], "abates_pct_Interceptador": r["Interceptador"]["abates_vs_media_geral_pct"], "abates_pct_Razor": r["Razor"]["abates_vs_media_geral_pct"],
                 "precisao_Buggy": r["Buggy"]["precisao_pct"], "precisao_Mini_Tanque": r["Mini Tanque"]["precisao_pct"], "precisao_Interceptador": r["Interceptador"]["precisao_pct"], "precisao_Razor": r["Razor"]["precisao_pct"],
                 "sem_municao_pct_Buggy": r["Buggy"]["sem_municao_pct"], "dps_Buggy": r["Buggy"]["dps_arma"],
                 "viaveis_medio": "|".join(p["viabilidade"]["medio"]["carros_viaveis"]), "viaveis_dificil": "|".join(p["viabilidade"]["dificil"]["carros_viaveis"]), "viaveis_ultra": "|".join(p["viabilidade"]["ultra"]["carros_viaveis"])}
        linhas = []
        if not novo:
            with open(csv_path, "r", encoding="utf-8-sig") as f:
                linhas = list(csv.DictReader(f, delimiter=";"))
            linhas = [l for l in linhas if str(l.get("rodada")) != str(args.rodada)]
        linhas.append(linha)
        with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:
            w = csv.DictWriter(f, fieldnames=campos, delimiter=";")
            w.writeheader()
            w.writerows(linhas)
        print("CSV:", csv_path)


if __name__ == "__main__":
    main()
