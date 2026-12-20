#!/usr/bin/env python3
"""Gera tabelas Markdown (tabelas.md) a partir dos artefatos da analise, para conferencia
e copia para RELATORIO.md sem erro de transcricao. Uso: python tabelas_md.py [pasta]"""
import csv
import json
import os
import sys
from collections import defaultdict

PASTA = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))


def ler_csv(nome):
    with open(os.path.join(PASTA, nome), "r", encoding="utf-8-sig") as f:
        return list(csv.DictReader(f, delimiter=";"))


def _f(v, casas=1):
    if v is None or v == "":
        return "—"
    try:
        x = float(v)
    except (TypeError, ValueError):
        return str(v)
    return f"{x:.{casas}f}".replace(".", ",")


def _i(v):
    if v is None or v == "":
        return "—"
    try:
        return str(int(round(float(v))))
    except (TypeError, ValueError):
        return str(v)


def _pct(v, casas=1):
    if v is None or v == "":
        return "—"
    try:
        return f"{float(v):.{casas}f}%".replace(".", ",")
    except (TypeError, ValueError):
        return str(v)


def tabela(cab, linhas, alin=None):
    alin = alin or ["---"] + ["---:" for _ in cab[1:]]
    out = ["| " + " | ".join(cab) + " |", "| " + " | ".join(alin) + " |"]
    for l in linhas:
        out.append("| " + " | ".join(str(x) for x in l) + " |")
    return "\n".join(out)


def main():
    res = json.load(open(os.path.join(PASTA, "analise_resumo.json"), encoding="utf-8"))
    met = {(r["regra"], r["estrato"]): r for r in ler_csv("metricas_por_regra.csv")}
    regras = res["regras"]
    elegiveis = res["elegiveis"]
    notas = res["notas"]
    blocos = res["blocos"]
    boot = res["bootstrap"]
    ranking = res["ranking"]
    ordem = list(regras.keys())
    md = []
    md.append("## T1. Finalistas (passam nas duas portas) — estrato todas\n")
    linhas = []
    for r in sorted(elegiveis, key=lambda x: ranking[x]):
        a = met[(r, "todas")]
        b = blocos.get(r, {})
        bv = (boot.get("vitorias_pct") or {}).get(r)
        ic = (boot.get("nota_ic95") or {}).get(r)
        linhas.append([f"**{ranking[r]}º**", regras[r], _f(notas[r], 2), _f(b.get("Suspense"), 1), _f(b.get("Anti-snowball"), 1),
                       _f(b.get("Distribuicao"), 1), _f(b.get("Fluidez"), 1), _f(b.get("Duracao"), 1), _f(b.get("Termino"), 1),
                       (_pct(bv, 0) if bv is not None else "—") + (f" (IC {_f(ic[0], 1)}–{_f(ic[1], 1)})" if ic else "")])
    md.append(tabela(["Pos.", "Regra", "Nota /100", "Suspense /35", "Anti-snowball /20", "Distribuição /15", "Fluidez /15",
                      "Duração /10", "Término /5", "Bootstrap: vence (%)"], linhas,
                     ["---:", "---", "---:", "---:", "---:", "---:", "---:", "---:", "---:", "---:"]))
    md.append("\n## T2. Demais regras — referência ou eliminadas por porta (estrato todas)\n")
    linhas = []
    for r in ordem:
        if r in elegiveis:
            continue
        a = met[(r, "todas")]
        p1 = "passa" if a.get("P1_termina") == "True" else "**falha**"
        p2 = "passa" if a.get("P2_duracao_10_15") == "True" else "**falha**"
        linhas.append([regras[r], _i(a["n_total"]), _pct(a["fim_pct"]), p1, _f(a.get("dur_media_min"), 2), p2,
                       _f(a.get("gap_mediano"), 1), _pct(a.get("virada_ult2_pct")), _pct(a.get("decidida_cedo_pct"))])
    md.append(tabela(["Regra", "n", "% com fim em ≤15 min", "P1 (≥95%)", "Duração média (min)", "P2 (10–15 min)",
                      "Gap mediano", "% virada últ. 2 min", "% decidida cedo"], linhas,
                     ["---", "---:", "---:", ":---:", "---:", ":---:", "---:", "---:", "---:"]))
    md.append("\n## T3. Finalistas — suspense e domínio (estrato todas)\n")
    linhas = []
    for r in sorted(elegiveis, key=lambda x: ranking[x]):
        a = met[(r, "todas")]
        linhas.append([regras[r], _i(a["n_fim"]), _f(a.get("gap_mediano"), 1), _f(a.get("gap_medio"), 1), _pct(a.get("gap_ate2_pct")),
                       _pct(a.get("gap_ate4_pct")), _pct(a.get("gap_10mais_pct")), _pct(a.get("virada_ult2_pct")),
                       _f(a.get("trocas_media"), 2), _f(a.get("clinch_medio"), 2), _pct(a.get("decidida_cedo_pct")),
                       _pct(a.get("lider3_co_pct")), _pct(a.get("lider3_sole_pct"))])
    md.append(tabela(["Regra", "n", "Gap mediano", "Gap médio", "% gap ≤2", "% gap ≤4", "% gap ≥10", "% virada últ. 2 min",
                      "Trocas líder (média)", "Clinch médio", "% decidida cedo", "% líder aos 3 min acerta", "% líder único aos 3 min acerta"], linhas))
    md.append("\n## T4. Finalistas — distribuição, fim e duração (estrato todas)\n")
    linhas = []
    for r in sorted(elegiveis, key=lambda x: ranking[x]):
        a = met[(r, "todas")]
        linhas.append([regras[r], _pct(a.get("fim_pct")), _f(a.get("dur_media_min"), 2), _f(a.get("dur_sd_min"), 2),
                       _f(a.get("dur_mediana_min"), 1), _f(a.get("dur_p10_min"), 1), _f(a.get("dur_p90_min"), 1),
                       _i(a.get("pts_min")), _f(a.get("pts_mediano"), 1), _i(a.get("pts_max")), _pct(a.get("pts_negativos_pct")),
                       _f(a.get("spread_medio"), 1), _f(a.get("sd_within_medio"), 1), _pct(a.get("empate_saldo_pct")),
                       _pct(a.get("empate_topo_pct")), _pct(a.get("travada_pct")), _f(a.get("ratio_cap_medio"), 2),
                       _f(a.get("kills_total_medio"), 1), _f(a.get("kills_min_fim_medio"), 2)])
    md.append(tabela(["Regra", "% fim", "Dur. média (min)", "DP dur.", "Mediana", "P10", "P90", "Saldo mín.", "Saldo mediano",
                      "Saldo máx.", "% bots negativos", "Amplitude 1º–5º", "DP dentro", "% empate no saldo", "% empate no topo (pós-desempate)",
                      "% fim travado", "Razão abates/2 min final", "Abates/partida", "Abates/min nos últ. 2 min"], linhas))
    # estratos
    presentes = [m for m in ("misto", "ultra", "alto") if any(k[1] == m for k in met)]
    md.append("\n## T5. Finalistas por estrato (" + " × ".join(presentes) + ")\n")
    linhas = []
    for r in sorted(elegiveis, key=lambda x: ranking[x]):
        for e in presentes:
            a = met.get((r, e))
            if not a:
                continue
            linhas.append([regras[r], e, _i(a["n_fim"]), _pct(a.get("fim_pct")), _f(a.get("dur_media_min"), 2), _f(a.get("gap_mediano"), 1),
                           _pct(a.get("gap_ate2_pct")), _pct(a.get("virada_ult2_pct")), _f(a.get("trocas_media"), 2),
                           _f(a.get("clinch_medio"), 2), _pct(a.get("decidida_cedo_pct")), _pct(a.get("lider3_co_pct")),
                           _pct(a.get("pts_negativos_pct")), _f(a.get("spread_medio"), 1), _pct(a.get("travada_pct")),
                           _f(a.get("ratio_cap_medio"), 2)])
    md.append(tabela(["Regra", "Estrato", "n", "% fim", "Dur. média", "Gap mediano", "% gap ≤2", "% virada", "Trocas", "Clinch",
                      "% cedo", "% líder 3m", "% negativos", "Amplitude", "% travado", "Razão abates"], linhas))
    # regras de pontos/portas por estrato (para explicar por que pontos nao terminam)
    md.append("\n## T6. Por que as regras por pontos são eliminadas — % de partidas com fim dentro de 15 min, por estrato e alvo\n")
    linhas = []
    for r in [x for x in ordem if x.startswith("pontos_")]:
        linha = [regras[r]]
        for e in ["todas"] + presentes:
            a = met.get((r, e))
            linha.append(_pct(a.get("fim_pct")) if a else "—")
        linhas.append(linha)
    md.append(tabela(["Regra"] + ["todas"] + presentes, linhas, ["---"] + ["---:" for _ in range(1 + len(presentes))]))
    # carros
    carros = ler_csv("efeitos_carros.csv")
    md.append("\n## T7. Efeito dos carros (taxa de vitória por aparição, IC 95% Wilson)\n")
    for conj in [c for c in ("misto", "ultra", "todos") if any(x["conjunto"] == c for x in carros)]:
        linhas = []
        for x in sorted([z for z in carros if z["conjunto"] == conj], key=lambda z: -float(z["win_pct"])):
            linhas.append([x["carro"], _i(x["n"]), _i(x["vitorias"]), _pct(x["win_pct"]),
                           f"{_f(x['ic95_low_pct'])}–{_f(x['ic95_high_pct'])}", _pct(x["share_vitorias_pct"]),
                           _f(x["pontos_medio"], 2), _f(x["abates_medio"], 2), _f(x["mortes_medio"], 2),
                           _f(x["dano_causado_medio"], 0), _f(x["esferas_medio"], 2)])
        md.append(f"\n**Carros — {conj}**\n")
        md.append(tabela(["Carro", "n", "Vitórias", "Taxa de vitória", "IC 95%", "Share das vitórias", "Saldo médio", "Abates méd.",
                          "Mortes méd.", "Dano causado méd.", "Esferas méd."], linhas,
                         ["---", "---:", "---:", "---:", ":---:", "---:", "---:", "---:", "---:", "---:", "---:"]))
    niveis = ler_csv("efeitos_niveis.csv")
    md.append("\n## T8. Efeito dos níveis de bot (taxa de vitória por aparição, IC 95% Wilson)\n")
    for conj in [c for c in ("misto", "todos") if any(x["conjunto"] == c for x in niveis)]:
        linhas = []
        for x in sorted([z for z in niveis if z["conjunto"] == conj], key=lambda z: ["facil", "medio", "dificil", "ultra"].index(z["nivel"])):
            linhas.append([x["nivel"], _i(x["n"]), _i(x["vitorias"]), _pct(x["win_pct"]),
                           f"{_f(x['ic95_low_pct'])}–{_f(x['ic95_high_pct'])}", _pct(x["share_vitorias_pct"]),
                           _f(x["pontos_medio"], 2), _f(x["abates_medio"], 2), _f(x["mortes_medio"], 2), _f(x["dano_causado_medio"], 0),
                           _f(x["esferas_medio"], 2), _f(x["poderes_medio"], 2), _f(x["distancia_km_medio"], 2)])
        md.append(f"\n**Níveis — {conj}**\n")
        md.append(tabela(["Nível", "n", "Vitórias", "Taxa de vitória", "IC 95%", "Share", "Saldo médio", "Abates", "Mortes",
                          "Dano causado", "Esferas", "Poderes usados", "Distância (km)"], linhas))
    esf = ler_csv("efeitos_esferas.csv")
    md.append("\n## T9. Esferas de poder, uso de poderes e nível (conjunto misto)\n")
    linhas = []
    for x in esf:
        if x["conjunto"] != "misto":
            continue
        linhas.append([x["bloco"], x["estrato"], _i(x["n"]), _pct(x["win_pct"]) if x["win_pct"] else "—",
                       _f(x["pontos_medio"], 2) if x["pontos_medio"] else "—", _f(x["posicao_media"], 2) if x["posicao_media"] else "—",
                       _f(x["esferas_medio"], 2) if x["esferas_medio"] else "—", _f(x["poderes_medio"], 2) if x["poderes_medio"] else "—",
                       _f(x["spearman_medio"], 3) if x["spearman_medio"] != "" else "—"])
    md.append(tabela(["Bloco", "Estrato", "n", "Taxa de vitória", "Saldo médio", "Posição média", "Esferas méd.", "Poderes méd.", "Spearman"], linhas))
    cam = ler_csv("campear_fugir.csv")
    md.append("\n## T10. Campear / fugir — campos do harness (misto; % do tempo vivo)\n")
    linhas = []
    for x in cam:
        if x["conjunto"] not in ("misto", "ultra", "todos") or x["nivel"] == "todos":
            continue
        if x["conjunto"] == "ultra" and not any(z["conjunto"] == "ultra" for z in cam):
            continue
        linhas.append([x["conjunto"], x["nivel"], _i(x["n_bots_partidas"]), x.get("fonte", ""), _f(x["fuga_pct_vida_medio"], 2),
                       _pct(x["fuga_qualquer_pct"]), _f(x["fuga_vencedores_pct_vida"], 2), _f(x["fuga_nao_vencedores_pct_vida"], 2),
                       _f(x["lento_pct_vida_medio"], 2), _pct(x["lento_qualquer_pct"]), _f(x["lento_vencedores_pct_vida"], 2),
                       _f(x["lento_nao_vencedores_pct_vida"], 2)])
    md.append(tabela(["Modo", "Nível", "n", "Fonte", "Fuga % da vida", "% que fugiu ≥1 s", "Fuga % (vencedores)", "Fuga % (não vencedores)",
                      "Lento % da vida", "% lento ≥5 s", "Lento % (vencedores)", "Lento % (não vencedores)"], linhas))
    # validacao
    for nome in ("validacao_aceleracao.csv", "validacao_distribuicao_tempo_real.csv"):
        if not os.path.exists(os.path.join(PASTA, nome)):
            continue
        rows = ler_csv(nome)
        md.append(f"\n## Anexo — {nome}\n")
        cab = list(rows[0].keys())
        md.append(tabela(cab, [[r[c] for c in cab] for r in rows]))
    with open(os.path.join(PASTA, "tabelas.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(md) + "\n")
    print("tabelas.md escrito em", os.path.join(PASTA, "tabelas.md"))


if __name__ == "__main__":
    main()
