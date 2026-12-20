#!/usr/bin/env python3
"""Análise independente da bateria de precisão (instrumentação precisao_armas.gd).

Lê os JSONs brutos em <pasta>/bruto/*.json (40 FFA de 5 min + rodada estática), refaz os
agregados a partir das linhas por atirador (sem confiar nos CSVs do harness), valida os
invariantes de contagem e escreve CSV/JSON de apoio ao PRECISAO.md.

Uso: python precisao_nova.py [pasta_precisao]   (padrão: pasta irmã ./precisao)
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
NIVEIS = ["facil", "medio", "dificil", "ultra"]
FAIXAS = ["0-10", "10-20", "20-35", "35+"]
SEED = 20261220
N_BOOT = 3000


def wilson(k, n, z=1.959964):
    if n == 0:
        return None, None
    p = min(1.0, max(0.0, k / n))
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return 100 * max(0.0, c - h), 100 * min(1.0, c + h)


def boot_ratio(rows, num, den, rng, n_rep=N_BOOT, por_partida=True):
    """IC 95% bootstrap (cluster por partida_id ou por tarefa) para sum(num)/sum(den)."""
    clusters = defaultdict(lambda: [0.0, 0.0])
    for r in rows:
        key = r.get("partida_id", "?") if por_partida else r.get("_arquivo", "?")
        a = num(r) if callable(num) else float(r.get(num, 0) or 0)
        b = den(r) if callable(den) else float(r.get(den, 0) or 0)
        clusters[key][0] += a
        clusters[key][1] += b
    ids = list(clusters.keys())
    if not ids:
        return None, None
    vals = []
    for _ in range(n_rep):
        s = t = 0.0
        for _ in range(len(ids)):
            a, b = clusters[ids[rng.randrange(len(ids))]]
            s += a
            t += b
        vals.append(s / t if t else None)
    vals = [v for v in vals if v is not None]
    if not vals:
        return None, None
    vals.sort()
    return vals[int(0.025 * n_rep)], vals[int(0.975 * n_rep) - 1]


def _f(v, c=2):
    return None if v is None else round(float(v), c)


def resumo_ffa(rows, rng):
    s = int(sum(r["disparos"] for r in rows))
    h = int(sum(r["acertos_carro"] for r in rows))
    tv = float(sum(r["tempo_vivo_s"] for r in rows))
    tr = float(sum(r["tempo_recarga_s"] for r in rows))
    tsm = float(sum(r["tempo_sem_municao_s"] for r in rows))
    dano_dir = float(sum(r["dano_direto"] for r in rows))
    dano_caus = float(sum(r["dano_causado"] for r in rows))
    dano_splash = float(sum(r["dano_splash"] for r in rows))
    dano_bat = float(sum(r["dano_batida"] for r in rows))
    dano_receb = float(sum(r["dano_recebido"] for r in rows))
    lo, hi = wilson(h, s)
    bl, bh = boot_ratio(rows, "acertos_carro", "disparos", rng)
    if bl is not None:
        bl, bh = 100.0 * bl, 100.0 * bh
    n = len(rows)
    return {
        "aparicoes": n, "partidas": len(set(r["partida_id"] for r in rows)),
        "disparos": s, "acertos_carro": h, "precisao_pct": _f(100 * h / s) if s else None,
        "ic_wilson_low": _f(lo), "ic_wilson_high": _f(hi), "ic_boot_cluster_low": _f(bl), "ic_boot_cluster_high": _f(bh),
        "erros_chao": int(sum(r["erros_chao"] for r in rows)), "erros_obstaculo": int(sum(r["erros_obstaculo"] for r in rows)),
        "erros_expirado": int(sum(r["erros_expirado"] for r in rows)), "erros_isca": int(sum(r["erros_isca"] for r in rows)),
        "erros_ar": int(sum(r["erros_ar"] for r in rows)),
        "erros_chao_pct": _f(100 * sum(r["erros_chao"] for r in rows) / s) if s else None,
        "erros_obstaculo_pct": _f(100 * sum(r["erros_obstaculo"] for r in rows) / s) if s else None,
        "erros_expirado_pct": _f(100 * sum(r["erros_expirado"] for r in rows) / s) if s else None,
        "erros_isca_pct": _f(100 * sum(r["erros_isca"] for r in rows) / s) if s else None,
        "erros_ar_pct": _f(100 * sum(r["erros_ar"] for r in rows) / s) if s else None,
        "dano_causado_medio": _f(dano_caus / n, 1), "dano_direto_medio": _f(dano_dir / n, 1),
        "dano_splash_medio": _f(dano_splash / n, 1), "dano_batida_medio": _f(dano_bat / n, 1),
        "dano_recebido_medio": _f(dano_receb / n, 1),
        "dano_direto_por_acerto": _f(dano_dir / h, 2) if h else None,
        "dano_direto_por_disparo": _f(dano_dir / s, 2) if s else None,
        "dano_direto_por_seg_vivo": _f(dano_dir / tv, 2) if tv else None,
        "dano_direto_por_seg_fora_recarga": _f(dano_dir / max(tv - tr, 1e-9), 2) if tv else None,
        "dano_causado_por_seg_vivo": _f(dano_caus / tv, 2) if tv else None,
        "dano_recebido_por_seg_vivo": _f(dano_receb / tv, 2) if tv else None,
        "tempo_vivo_medio_s": _f(tv / n, 1), "tempo_recarga_pct_vivo": _f(100 * tr / tv, 1) if tv else None,
        "tempo_sem_municao_pct_vivo": _f(100 * tsm / tv, 1) if tv else None,
        "tiros_por_min_vivo": _f(s / (tv / 60), 1) if tv else None,
        "acertos_por_min_vivo": _f(h / (tv / 60), 1) if tv else None,
        "intervalo_tiro_medio_s": _f(statistics.mean(r["intervalo_tiro_medio_s"] for r in rows if r["disparos"] > 0), 3),
        "tiros_com_alvo_pct": _f(100 * sum(r["tiros_com_alvo"] for r in rows) / s) if s else None,
        "tiros_sem_alvo_pct": _f(100 * sum(r["tiros_sem_alvo"] for r in rows) / s) if s else None,
        "tiros_mira_ativa_pct": _f(100 * sum(r["tiros_mira_ativa"] for r in rows) / s) if s else None,
        "tiros_teleguiados_pct": _f(100 * sum(r["tiros_teleguiados"] for r in rows) / s) if s else None,
        "tiros_teleguiados": int(sum(r["tiros_teleguiados"] for r in rows)),
        "dist_media_tiro_m": _f(statistics.mean(r["dist_media_tiro_m"] for r in rows if r["tiros_com_alvo"] > 0), 1) if any(r["tiros_com_alvo"] > 0 for r in rows) else None,
        "dist_media_acerto_m": _f(statistics.mean(r["dist_media_acerto_m"] for r in rows if r["acertos_carro"] > 0), 1) if any(r["acertos_carro"] > 0 for r in rows) else None,
        "expirado_qtd": int(sum(r["expirado_qtd"] for r in rows)),
        "expirado_vida_media_s": _f(statistics.mean(r["expirado_vida_media_s"] for r in rows if r["expirado_qtd"] > 0), 2) if any(r["expirado_qtd"] > 0 for r in rows) else None,
        "abates_total": int(sum(r["abates"] for r in rows)), "mortes_total": int(sum(r["mortes"] for r in rows)),
        "abates_por_partida": _f(sum(r["abates"] for r in rows) / n), "mortes_por_partida": _f(sum(r["mortes"] for r in rows) / n),
        "saldo_medio": _f(statistics.mean(r["saldo"] for r in rows) if rows else None, 2) if rows and "saldo" in rows[0] else None,
        "vitorias": int(sum(1 for r in rows if r.get("venceu") or r.get("posicao_final") == 1)),
        "vida_media_s": _f(statistics.mean(r["vida_media_s"] for r in rows if r.get("vida_media_s", 0) > 0), 1) if any(r.get("vida_media_s", 0) > 0 for r in rows) else None,
        "tempo_1a_morte_media_s": _f(statistics.mean(r["tempo_1a_morte_s"] for r in rows if r.get("tempo_1a_morte_s", -1) >= 0), 1) if any(r.get("tempo_1a_morte_s", -1) >= 0 for r in rows) else None,
    }


def main():
    pasta = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent / "precisao"
    bruto = pasta / "bruto"
    ffa, est, problemas = [], [], []
    arquivos = sorted(bruto.glob("*.json"))
    for a in arquivos:
        try:
            d = json.load(open(a, encoding="utf-8"))
        except Exception as e:  # noqa: BLE001
            problemas.append(f"{a.name}: JSON invalido ({e})")
            continue
        if d.get("modo") == "estatico":
            b = dict(d["atirador"])
            b["distancia_fixa_m"] = d.get("distancia_fixa_m", b.get("distancia_fixa_m"))
            b["_arquivo"] = a.stem
            est.append(b)
        else:
            for b in d.get("bots", []):
                b = dict(b)
                b["_arquivo"] = a.stem
                ffa.append(b)
    # posicao/vitoria no FFA (saldo -> abates -> menos mortes -> dano), pois o bruto nao traz posicao_final
    _pp = defaultdict(list)
    for r in ffa:
        _pp[r["partida_id"]].append(r)
    for _lst in _pp.values():
        _lst.sort(key=lambda r: (int(r.get("saldo", 0)), int(r.get("abates", 0)), -int(r.get("mortes", 0)), float(r.get("dano_causado", 0.0))), reverse=True)
        for _i, r in enumerate(_lst):
            r["posicao_final"] = _i + 1
            r["venceu"] = (_i == 0)
    # integridade de contagem
    # - saidas (acertos + erros) podem ficar um pouco abaixo de disparos: projeteis ainda em voo no fim da partida
    #   (ate 8 bagos de espingarda = 1 ultimo gatilho do Mini Tanque; poucos para metralha/missil);
    # - na chama (Razor), faixas.acert conta por carro atingido e pode exceder acertos_carro (1 sopro pode acertar 2 carros).
    stats_int = {"linhas_ffa": len(ffa), "linhas_estatico": len(est), "ok_saidas": 0, "pendentes_em_voo": 0,
                 "max_pendentes": 0, "ok_faixas_disp": 0, "ok_faixas_acert": 0, "excecoes_chama": 0,
                 "dano_splash_total": round(sum(float(r.get("dano_splash", 0) or 0) for r in ffa + est), 3)}
    for r in ffa + est:
        saidas = sum(int(r.get(k, 0)) for k in ("acertos_carro", "erros_chao", "erros_obstaculo", "erros_expirado", "erros_isca", "erros_ar"))
        dif = int(r["disparos"]) - saidas
        if dif == 0:
            stats_int["ok_saidas"] += 1
        elif 0 < dif <= 8:
            stats_int["pendentes_em_voo"] += 1
            stats_int["max_pendentes"] = max(stats_int["max_pendentes"], dif)
        else:
            problemas.append(f"{r.get('partida_id')} slot {r.get('slot')}: saidas {saidas} != disparos {r['disparos']} ({r.get('carro')})")
        fx = r.get("faixas", {}) or {}
        sd = sum(int((fx.get(f) or {}).get("disp", 0)) for f in FAIXAS)
        sa = sum(int((fx.get(f) or {}).get("acert", 0)) for f in FAIXAS)
        if sd == int(r["disparos"]):
            stats_int["ok_faixas_disp"] += 1
        else:
            problemas.append(f"{r.get('partida_id')} slot {r.get('slot')}: faixas disp {sd} != disparos {r['disparos']} ({r.get('carro')})")
        if sa == int(r["acertos_carro"]):
            stats_int["ok_faixas_acert"] += 1
        elif r.get("carro") == "Razor":
            stats_int["excecoes_chama"] += 1
        else:
            problemas.append(f"{r.get('partida_id')} slot {r.get('slot')}: faixas acert {sa} != acertos_carro {r['acertos_carro']} ({r.get('carro')})")
    rng = random.Random(SEED)
    n_partidas_ffa = len(set(r["partida_id"] for r in ffa))
    print(f"Arquivos: {len(arquivos)} | FFA: {n_partidas_ffa} partidas, {len(ffa)} bot-partidas | estatico: {len(est)} tarefas")
    _tot = len(ffa) + len(est)
    print(f"Integridade: saidas==disparos {stats_int['ok_saidas']}/{_tot}; pendentes em voo no fim {stats_int['pendentes_em_voo']} (max {stats_int['max_pendentes']} tiros); "
          f"faixas.disp==disparos {stats_int['ok_faixas_disp']}/{_tot}; faixas.acert==acertos {stats_int['ok_faixas_acert']}/{_tot} (+{stats_int['excecoes_chama']} chama multi-alvo); "
          f"dano_splash_total={stats_int['dano_splash_total']} | problemas reais={len(problemas)}")
    for p in problemas[:8]:
        print("  AVISO:", p)
    if not ffa and not est:
        raise SystemExit("sem dados ainda")

    # ---------------- FFA: por carro (todos e por nivel) ----------------
    ffa_rows = []
    for car in CARROS:
        rs_all = [r for r in ffa if r["carro"] == car]
        if not rs_all:
            continue
        a = resumo_ffa(rs_all, rng)
        a.update({"carro": car, "recorte": "todos"})
        ffa_rows.append(a)
        for nv in NIVEIS:
            rs = [r for r in rs_all if r["nivel"] == nv]
            if not rs:
                continue
            a = resumo_ffa(rs, rng)
            a.update({"carro": car, "recorte": nv})
            ffa_rows.append(a)
    campos_ffa = ["carro", "recorte"] + [k for k in ffa_rows[0].keys() if k not in ("carro", "recorte")]
    with open(pasta / "precisao_ffa_por_carro.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=campos_ffa, delimiter=";")
        w.writeheader()
        w.writerows(ffa_rows)

    # ---------------- FFA: faixas de distancia + motivos de erro ----------------
    faixa_rows = []
    for car in CARROS:
        rs = [r for r in ffa if r["carro"] == car]
        if not rs:
            continue
        for fx in FAIXAS:
            disp = sum(int((r["faixas"].get(fx) or {}).get("disp", 0)) for r in rs)
            ac = sum(int((r["faixas"].get(fx) or {}).get("acert", 0)) for r in rs)
            dano = sum(float((r["faixas"].get(fx) or {}).get("dano", 0)) for r in rs)
            lo, hi = wilson(ac, disp)
            faixa_rows.append({"carro": car, "faixa": fx, "disparos": disp, "acertos": ac,
                               "precisao_pct": _f(100 * ac / disp) if disp else None, "ic_low": _f(lo), "ic_high": _f(hi),
                               "share_dos_disparos_pct": _f(100 * disp / sum(r["disparos"] for r in rs)) if rs else None,
                               "dano": _f(dano, 1), "dano_por_acerto": _f(dano / ac, 2) if ac else None,
                               "obs": "acertos por carro atingido; 1 sopro pode contar 2 (nao ler como %)" if car == "Razor" else ""})
        faixa_rows.append({"carro": car, "faixa": "sem_alvo", "disparos": int(sum(r["tiros_sem_alvo"] for r in rs)),
                           "acertos": None, "precisao_pct": None, "ic_low": None, "ic_high": None,
                           "share_dos_disparos_pct": _f(100 * sum(r["tiros_sem_alvo"] for r in rs) / sum(r["disparos"] for r in rs)) if rs else None,
                           "dano": None, "dano_por_acerto": None})
    with open(pasta / "precisao_ffa_faixas.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(faixa_rows[0].keys()), delimiter=";")
        w.writeheader()
        w.writerows(faixa_rows)

    # ---------------- Estatico: carro x nivel x distancia ----------------
    est_rows = []
    grupos = defaultdict(list)
    for r in est:
        grupos[(r["carro"], r["nivel"], r["distancia_fixa_m"])].append(r)
    for (car, nv, dist), rs in sorted(grupos.items(), key=lambda kv: (CARROS.index(kv[0][0]) if kv[0][0] in CARROS else 9, NIVEIS.index(kv[0][1]) if kv[0][1] in NIVEIS else 9, float(kv[0][2] or 0))):
        rng_e = random.Random(hash((car, nv, dist)) & 0xFFFF)
        a = resumo_ffa(rs, rng_e)
        a.update({"carro": car, "nivel": nv, "distancia_fixa_m": float(dist), "tarefas": len(rs)})
        est_rows.append(a)
    if est_rows:
        campos_est = ["carro", "nivel", "distancia_fixa_m", "tarefas"] + [k for k in est_rows[0].keys() if k not in ("carro", "nivel", "distancia_fixa_m", "tarefas")]
        with open(pasta / "precisao_estatica.csv", "w", newline="", encoding="utf-8-sig") as f:
            w = csv.DictWriter(f, fieldnames=campos_est, delimiter=";")
            w.writeheader()
            w.writerows(est_rows)

    # ---------------- Mortes no FFA: quem mata quem ----------------
    morte_rows = []
    for vitima in CARROS:
        rs = [r for r in ffa if r["carro"] == vitima]
        if not rs:
            continue
        por_arma, por_carro = Counter(), Counter()
        for r in rs:
            por_arma.update(r.get("mortes_por_arma", {}) or {})
            por_carro.update(r.get("mortes_por_carro", {}) or {})
        for arma, q in por_arma.most_common():
            morte_rows.append({"vitima": vitima, "agrupador": "arma", "quem": arma, "mortes": q})
        for cr, q in por_carro.most_common():
            morte_rows.append({"vitima": vitima, "agrupador": "carro", "quem": cr, "mortes": q})
    if morte_rows:
        with open(pasta / "precisao_mortes_ffa.csv", "w", newline="", encoding="utf-8-sig") as f:
            w = csv.DictWriter(f, fieldnames=["vitima", "agrupador", "quem", "mortes"], delimiter=";")
            w.writeheader()
            w.writerows(morte_rows)

    # ---------------- resumo ----------------
    resumo = {"n_ffa": n_partidas_ffa, "n_bot_partidas_ffa": len(ffa), "n_tarefas_estatico": len(est),
              "integridade": stats_int, "problemas": problemas[:50], "por_carro": {}, "faixas": {}, "estatico": {},
              "mortes_por_vitima": {}}
    for r in ffa_rows:
        if r["recorte"] == "todos":
            resumo["por_carro"][r["carro"]] = r
    for r in faixa_rows:
        resumo["faixas"].setdefault(r["carro"], {})[r["faixa"]] = r
    for r in est_rows:
        resumo["estatico"][f"{r['carro']}|{r['nivel']}|{int(r['distancia_fixa_m'])}m"] = r
    for vitima in CARROS:
        rs = [r for r in ffa if r["carro"] == vitima]
        pa, pc = Counter(), Counter()
        for r in rs:
            pa.update(r.get("mortes_por_arma", {}) or {})
            pc.update(r.get("mortes_por_carro", {}) or {})
        resumo["mortes_por_vitima"][vitima] = {"por_arma": dict(pa), "por_carro": dict(pc)}
    with open(pasta / "precisao_resumo.json", "w", encoding="utf-8") as f:
        json.dump(resumo, f, indent=2, ensure_ascii=False)

    # ---------------- console: tabelas prontas ----------------
    print("\n=== FFA por carro (recorte todas) ===")
    print(f"{'carro':13s} {'n':>3s} {'tiros':>6s} {'acert':>6s} {'acc%':>6s} {'ICboot':>15s} {'danoDir/ac':>10s} {'dir/sVivo':>9s} {'tiros/min':>9s} {'recarga%':>8s} {'semMun%':>7s} {'comAlvo%':>8s} {'teleg%':>6s} {'distTiro':>8s} {'distAc':>7s} {'abates':>6s} {'mortes':>6s} {'vit':>3s}")
    for r in ffa_rows:
        if r["recorte"] in ("todos",):
            print(f"{r['carro']:13s} {r['aparicoes']:3d} {r['disparos']:6d} {r['acertos_carro']:6d} {r['precisao_pct']:6.2f} [{r['ic_boot_cluster_low']:5.2f},{r['ic_boot_cluster_high']:5.2f}] "
                  f"{r['dano_direto_por_acerto']:10.2f} {r['dano_direto_por_seg_vivo']:9.2f} {r['tiros_por_min_vivo']:9.1f} {r['tempo_recarga_pct_vivo']:8.1f} {r['tempo_sem_municao_pct_vivo']:7.1f} "
                  f"{r['tiros_com_alvo_pct']:8.1f} {r['tiros_teleguiados_pct']:6.1f} {str(r['dist_media_tiro_m']):>8s} {str(r['dist_media_acerto_m']):>7s} {r['abates_total']:6d} {r['mortes_total']:6d} {r['vitorias']:3d}")
    print("\n=== FFA por carro x nivel ===")
    for r in ffa_rows:
        if r["recorte"] != "todos":
            print(f"{r['carro']:13s} {r['recorte']:8s} n={r['aparicoes']:2d} tiros={r['disparos']:6d} acc={r['precisao_pct']:6.2f}% [{r['ic_boot_cluster_low']:5.2f},{r['ic_boot_cluster_high']:5.2f}] "
                  f"dir/ac={r['dano_direto_por_acerto']:5.2f} dir/min={r['dano_direto_por_seg_vivo'] * 60:6.1f} tiros/min={r['tiros_por_min_vivo']:6.1f} teleg={r['tiros_teleguiados_pct']:5.1f}% recarga={r['tempo_recarga_pct_vivo']:4.1f}% abates={r['abates_por_partida']} mortes={r['mortes_por_partida']}")
    print("\n=== FFA faixas de distancia (a faixa 35+ inclui tiros sem alvo) ===")
    for r in faixa_rows:
        if r["acertos"] is not None:
            print(f"{r['carro']:13s} {r['faixa']:7s} disp={r['disparos']:6d} acert={r['acertos']:6d} acc={str(r['precisao_pct']):>6s}% share={r['share_dos_disparos_pct']:5.1f}% dano/ac={r['dano_por_acerto']}")
        else:
            print(f"{r['carro']:13s} sem_alvo disp={r['disparos']:6d} share={r['share_dos_disparos_pct']:5.1f}%")
    if est_rows:
        print("\n=== Estatico (alvo parado) ===")
        for r in est_rows:
            print(f"{r['carro']:13s} {r['nivel']:6s} d={r['distancia_fixa_m']:4.0f}m tarefas={r['tarefas']} disp={r['disparos']:5d} acert={r['acertos_carro']:5d} acc={str(r['precisao_pct']):>6s}% [boot {r['ic_boot_cluster_low']},{r['ic_boot_cluster_high']}] "
                  f"teleg={r['tiros_teleguiados_pct']}% recarga={r['tempo_recarga_pct_vivo']}% semMun={r['tempo_sem_municao_pct_vivo']}% erros: chao={r['erros_chao']} obs={r['erros_obstaculo']} exp={r['erros_expirado']} ar={r['erros_ar']}")
    print("\n=== Mortes no FFA por vitima ===")
    for vitima in CARROS:
        m = resumo["mortes_por_vitima"].get(vitima)
        if m:
            print(f"{vitima:13s} morreu {sum(m['por_arma'].values()):3d}x | por arma {m['por_arma']} | por carro {m['por_carro']}")
    print("\nCSVs/JSON em", pasta)


if __name__ == "__main__":
    main()
