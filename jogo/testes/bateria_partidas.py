"""Executa baterias de partidas headless em paralelo e exporta dados para analise da QA.
Planos:
  teste     -> 1 partida misto de 1 min (smoke test)
  validacao -> 3 aceleradas x 3 tempo real (3 min cada, mesmas sementes/niveis/carros)
               salva validacao_aceleracao.json na pasta de saida
  completa  -> 100 partidas de 15 min (80 misto + 20 ultra), com rotacao ortogonal nivel x carro
               e cortes pareados para A(8/10/12/15), B(20/30/40/50), C(backend 8m/20k) e D(P,T)
Uso:
  python jogo/testes/bateria_partidas.py <godot_console.exe> <pasta_saida> [paralelo] [plano]
"""
import csv, json, os, statistics, subprocess, sys, time
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor

godot = sys.argv[1]
pasta = os.path.abspath(sys.argv[2])
paralelo = int(sys.argv[3]) if len(sys.argv) > 3 else 12
plano = sys.argv[4] if len(sys.argv) > 4 else "completa"
jogo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.makedirs(pasta, exist_ok=True)
pasta_json = os.path.join(pasta, "bruto")
os.makedirs(pasta_json, exist_ok=True)

ORDEM_NIVEIS = ["facil", "medio", "dificil", "ultra"]

def montar_plano():
    partidas = []
    if plano == "teste":
        partidas.append({
            "id": "probe_misto_1m", "modo": "misto", "minutos": 1, "semente": 1001,
            "niveis": ["facil", "medio", "dificil", "ultra", "medio"],
            "carros": [0, 1, 2, 3, 0], "rt": False,
        })
    elif plano == "validacao":
        # 3 aceleradas vs 3 tempo real (3 min cada, mesmas sementes/niveis/carros)
        for i in range(3):
            s = 5001 + i
            nv = ["facil", "medio", "dificil", "ultra", ORDEM_NIVEIS[i % 4]]
            cr = [(j + i) % 4 for j in range(5)]
            partidas.append({
                "id": f"val_accel_{i}", "modo": "misto", "minutos": 3, "semente": s,
                "niveis": nv, "carros": cr, "rt": False,
            })
            partidas.append({
                "id": f"val_rt_{i}", "modo": "misto", "minutos": 3, "semente": s,
                "niveis": nv, "carros": cr, "rt": True,
            })
    else:
        # 80 misto (15 min cada): 1 de cada nivel + 5o bot alternando (20x cada nivel)
        # Rotacao de spawn (k % 5) e carro ortogonal ao nivel (k // 4) % 4
        bal_extra = Counter()
        bal_nv_car = Counter()
        for k in range(80):
            extra = ORDEM_NIVEIS[k % 4]
            base_nv = ["facil", "medio", "dificil", "ultra", extra]
            base_cr = [(j + (k // 4)) % 4 for j in range(5)]
            shift_s = k % 5
            nv = [base_nv[(s + shift_s) % 5] for s in range(5)]
            cr = [base_cr[(s + shift_s) % 5] for s in range(5)]
            bal_extra[extra] += 1
            for n, c in zip(nv, cr):
                bal_nv_car[(n, c)] += 1
            partidas.append({
                "id": f"misto_{k:02d}", "modo": "misto", "minutos": 15, "semente": 10001 + k,
                "niveis": nv, "carros": cr, "rt": False,
            })
        assert all(bal_extra[n] == 20 for n in ORDEM_NIVEIS), f"extra desbalanceado: {bal_extra}"
        assert all(bal_nv_car[(n, c)] == 25 for n in ORDEM_NIVEIS for c in range(4)), f"nivel x carro desbalanceado: {bal_nv_car}"
        # 20 ultra (15 min cada): 5 bots ultra, carros rotacionados uniformemente
        for k in range(20):
            nv = ["ultra"] * 5
            cr = [(s + k) % 4 for s in range(5)]
            partidas.append({
                "id": f"ultra_{k:02d}", "modo": "ultra", "minutos": 15, "semente": 20001 + k,
                "niveis": nv, "carros": cr, "rt": False,
            })
    return partidas

def rodar(item):
    nome = item["id"]
    saida = os.path.join(pasta_json, nome + ".json").replace("\\", "/")
    if os.path.exists(saida) and os.path.getsize(saida) > 100:
        return nome, True, 0.0, "cache"
    cmd = [
        godot, "--headless", "--fixed-fps", "60", "--path", jogo,
        "--script", "res://testes/bateria_partidas.gd", "--",
        f"--partida_id={nome}",
        f"--modo={item['modo']}",
        f"--minutos={item['minutos']}",
        f"--semente={item['semente']}",
        f"--niveis={','.join(item['niveis'])}",
        f"--carros={','.join(str(c) for c in item['carros'])}",
        f"--saida={saida}",
    ]
    if item["rt"]:
        cmd.append("--realtime")
    t0 = time.time()
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=1800)
    dt = time.time() - t0
    ok = r.returncode == 0 and os.path.exists(saida) and "SCRIPT ERROR" not in (r.stdout + r.stderr)
    if not ok:
        print(f"FALHA {nome} rc={r.returncode} dt={dt:.1f}s err={r.stderr[-300:]}")
    return nome, ok, dt, "ok" if ok else "err"

def validar_pares():
    pares = []
    todos_ok = True
    for i in range(3):
        pa = os.path.join(pasta_json, f"val_accel_{i}.json")
        pr = os.path.join(pasta_json, f"val_rt_{i}.json")
        if not (os.path.exists(pa) and os.path.exists(pr)):
            pares.append({"par": i, "erro": "arquivo ausente"})
            todos_ok = False
            continue
        da = json.load(open(pa, encoding="utf-8"))
        dr = json.load(open(pr, encoding="utf-8"))
        podio_a = [b["slot"] for b in sorted(da["bots"], key=lambda x: x["posicao_final"])]
        podio_r = [b["slot"] for b in sorted(dr["bots"], key=lambda x: x["posicao_final"])]
        podio_ok = (podio_a == podio_r)
        km_diffs = []
        for s in range(5):
            ba, br = da["bots"][s], dr["bots"][s]
            if ba["abates"] != br["abates"] or ba["mortes"] != br["mortes"]:
                km_diffs.append({"slot": s, "accel": [ba["abates"], ba["mortes"]], "rt": [br["abates"], br["mortes"]]})
        max_snap_diff = 0
        snap_diffs = []
        n_snaps = min(len(da["linha_tempo"]), len(dr["linha_tempo"]))
        for k in range(n_snaps):
            sa = da["linha_tempo"][k]["saldos"]
            sr = dr["linha_tempo"][k]["saldos"]
            for s in range(5):
                df = abs(sa[s] - sr[s])
                if df > max_snap_diff:
                    max_snap_diff = df
                if df > 0:
                    snap_diffs.append({"t": da["linha_tempo"][k]["t"], "slot": s, "accel": sa[s], "rt": sr[s], "diff": df})
        ev_identicos = (da["eventos_abate"] == dr["eventos_abate"])
        par_ok = podio_ok and len(km_diffs) == 0 and max_snap_diff <= 2
        if not par_ok:
            todos_ok = False
        pares.append({
            "par": i,
            "semente": da["semente"],
            "wall_accel_s": da["wall_s"],
            "wall_rt_s": dr["wall_s"],
            "speedup_x": round(dr["wall_s"] / max(da["wall_s"], 0.01), 2),
            "eventos_identicos": ev_identicos,
            "podio_accel": podio_a,
            "podio_rt": podio_r,
            "podio_ok": podio_ok,
            "abates_mortes_diffs": km_diffs,
            "max_diff_saldo_30s": max_snap_diff,
            "snap_diffs_gt0": snap_diffs[:20],
            "passou_criterio_qa": par_ok,
        })
    rel = {"todos_passaram": todos_ok, "pares": pares}
    out = os.path.join(pasta, "validacao_aceleracao.json")
    with open(out, "w", encoding="utf-8") as f:
        json.dump(rel, f, indent=2, ensure_ascii=False)
    print(f"VALIDACAO salvo em {out} todos_passaram={todos_ok}")
    for p in pares:
        print(f"  par {p['par']} sem={p.get('semente')} wall={p.get('wall_accel_s')}s vs {p.get('wall_rt_s')}s ({p.get('speedup_x')}x) ev_id={p.get('eventos_identicos')} podio={p.get('podio_ok')} km_diffs={len(p.get('abates_mortes_diffs',[]))} max_snap_diff={p.get('max_diff_saldo_30s')} PASS={p.get('passou_criterio_qa')}")

def _lideres(pts):
    mx = max(pts)
    return {i for i, p in enumerate(pts) if p == mx}

def _contar_troca(ant, nov):
    # Regra da QA: troca quando o lider unico anterior sai do conjunto, ou o novo lider unico nao estava no anterior
    if len(ant) == 1:
        u = next(iter(ant))
        if u not in nov:
            return True
    if len(nov) == 1:
        u = next(iter(nov))
        if u not in ant:
            return True
    return False

def _avaliar_trajetoria(d, modo, regra, lim_s, alvo_pts=None, modo_backend=False):
    pts = [0] * 5
    abts = [0] * 5
    mrts = [0] * 5
    ult_muda = [0.0] * 5
    trocas = 0
    lider_ant = set(range(5))
    hist = [(0.0, pts[:], set(range(5)))]
    fim_t = None
    for ev in d["eventos_abate"]:
        t = float(ev["t"])
        if t > lim_s:
            break
        ia, iv = int(ev["abatedor"]), int(ev["vitima"])
        if 0 <= ia < 5 and ia != iv:
            abts[ia] += 1
            pts[ia] += 2
            ult_muda[ia] = t
        if 0 <= iv < 5:
            mrts[iv] += 1
            pts[iv] -= 1
            ult_muda[iv] = t
        lid = _lideres(pts)
        if _contar_troca(lider_ant, lid):
            trocas += 1
        lider_ant = lid
        hist.append((t, pts[:], lid))
        if alvo_pts is not None and max(pts) >= alvo_pts:
            fim_t = t
            break
        if modo_backend and max(abts) >= 20:
            fim_t = t
            break
    encerrou = (fim_t is not None) if (alvo_pts is not None and not modo_backend) else True
    dur_s = fim_t if fim_t is not None else lim_s
    # Desempate QA: saldo -> abates -> menos mortes -> atingiu saldo final primeiro
    ordem = sorted(range(5), key=lambda i: (pts[i], abts[i], -mrts[i], -ult_muda[i]), reverse=True)
    v = ordem[0]
    p_v = pts[v]
    empate = sum(1 for i in range(5) if (pts[i], abts[i], -mrts[i], -ult_muda[i]) == (pts[v], abts[v], -mrts[v], -ult_muda[v])) > 1
    gap_final = pts[ordem[0]] - pts[ordem[1]]
    t_2m = max(0.0, dur_s - 120.0)
    # virada_ult2: lideranca mudou nos ultimos 120 s
    lid_2m = hist[0][2]
    for t, _, lid in hist:
        if t <= t_2m:
            lid_2m = lid
        else:
            break
    virada_ult2 = any(t > t_2m and lid != lid_2m for t, _, lid in hist)
    # clinch: fracao desde o ultimo instante em que v nao liderava sozinho ate o fim
    t_clinch = dur_s
    for t, _, lid in reversed(hist):
        if lid == {v}:
            t_clinch = t
        else:
            break
    clinch = max(0.0, (dur_s - t_clinch) / dur_s) if dur_s > 0 else 0.0
    # snowball aos 180 s
    lid_3m = None
    if dur_s > 180.0:
        lid_3m = hist[0][2]
        for t, _, lid in hist:
            if t <= 180.0:
                lid_3m = lid
            else:
                break
    snowball = (v in lid_3m) if lid_3m is not None else None
    abts_ult2 = sum(1 for ev in d["eventos_abate"] if t_2m < float(ev["t"]) <= dur_s and int(ev["abatedor"]) >= 0 and int(ev["abatedor"]) != int(ev["vitima"]))
    return {
        "partida": d["partida_id"], "modo": modo, "regra": regra,
        "dur_s": round(dur_s, 2), "encerrou": encerrou,
        "vencedor": v, "v_nivel": d["bots"][v]["nivel"], "v_carro": d["bots"][v]["carro"],
        "v_pts": p_v, "gap_final": gap_final, "virada_ult2": virada_ult2,
        "trocas_lider": trocas, "clinch": round(clinch, 3), "empate": empate,
        "snowball": snowball, "negativos": sum(1 for p in pts if p < 0),
        "travada_fim": abts_ult2 == 0,
    }

partidas = montar_plano()
t_ini = time.time()
print(f"PLANO={plano} total={len(partidas)} paralelo={paralelo}", flush=True)
concluidas = 0
with ThreadPoolExecutor(paralelo) as ex:
    res = []
    for r in ex.map(rodar, partidas):
        res.append(r)
        concluidas += 1
        if concluidas % 10 == 0 or concluidas == len(partidas) or r[3] == "err":
            print(f"  progresso {concluidas}/{len(partidas)} ultimo={r[0]} ({r[3]}, {r[2]:.1f}s) elapsed={time.time()-t_ini:.1f}s", flush=True)
ok_cnt = sum(1 for _, ok, _, _ in res if ok)
print(f"CONCLUIDO ok={ok_cnt}/{len(partidas)} wall={time.time() - t_ini:.1f}s", flush=True)

if plano == "validacao":
    validar_pares()

# Exporta JSONL e CSV de bots (para qualquer plano com resultados ok)
jsonl_path = os.path.join(pasta, "partidas.jsonl")
bots_csv = os.path.join(pasta, "bots.csv")
regras_csv = os.path.join(pasta, "regras_resumo.csv")
regras_linhas = []

with open(jsonl_path, "w", encoding="utf-8") as fj, open(bots_csv, "w", newline="", encoding="utf-8") as fb:
    wb = csv.writer(fb)
    wb.writerow([
        "partida_id", "modo", "semente", "duracao_s", "slot", "bot_id", "posicao_final",
        "nome", "nivel", "carro", "carro_modelo", "abates", "mortes", "saldo",
        "dano_causado", "dano_batida", "dano_recebido", "disparos", "acertos",
        "tempo_vivo_s", "distancia_m", "nitro_gasto", "setas",
        "esferas_coletadas", "poderes_usados", "tempo_fuga_s", "tempo_lento_s",
        "t_20", "t_30", "t_40", "t_50",
    ])
    for nome, ok, _, _ in res:
        if not ok:
            continue
        p_arq = os.path.join(pasta_json, nome + ".json")
        d = json.load(open(p_arq, encoding="utf-8"))
        fj.write(json.dumps(d, ensure_ascii=False) + "\n")
        modo = d["opcoes"]["modo"]
        for b in d["bots"]:
            cr = b["cruzou"]
            wb.writerow([
                d["partida_id"], modo, d["semente"], d["duracao_s"], b["slot"], b["bot_id"],
                b["posicao_final"], b["nome"], b["nivel"], b["carro"], b["carro_modelo"],
                b["abates"], b["mortes"], b["saldo"], b["dano_causado"], b["dano_batida"],
                b["dano_recebido"], b["disparos"], b["acertos"], b["tempo_vivo_s"],
                b["distancia_m"], b["nitro_gasto"], b["setas"], b["esferas_coletadas"],
                b["poderes_usados"], b["tempo_fuga_s"], b["tempo_lento_s"],
                cr["20"], cr["30"], cr["40"], cr["50"],
            ])
        if plano == "completa":
            for lim in [480.0, 600.0, 720.0, 900.0]:
                regras_linhas.append(_avaliar_trajetoria(d, modo, f"A_{int(lim//60)}m", lim))
            for alvo in [20, 30, 40, 50]:
                regras_linhas.append(_avaliar_trajetoria(d, modo, f"B_{alvo}", float(d["duracao_s"]), alvo_pts=alvo))
            regras_linhas.append(_avaliar_trajetoria(d, modo, "C_backend", 480.0, modo_backend=True))
            for alvo in [20, 30, 40]:
                for lim in [480.0, 600.0, 720.0]:
                    regras_linhas.append(_avaliar_trajetoria(d, modo, f"D_{alvo}_{int(lim//60)}m", lim, alvo_pts=alvo))

if regras_linhas:
    with open(regras_csv, "w", newline="", encoding="utf-8") as fr:
        campos = list(regras_linhas[0].keys())
        wr = csv.DictWriter(fr, fieldnames=campos)
        wr.writeheader()
        wr.writerows(regras_linhas)
    grupos = defaultdict(list)
    for r in regras_linhas:
        grupos[(r["modo"], r["regra"])].append(r)
    resumo = {}
    for (modo, regra), lst in sorted(grupos.items()):
        n = len(lst)
        sbs = [x["snowball"] for x in lst if x["snowball"] is not None]
        resumo[f"{modo}:{regra}"] = {
            "n": n,
            "encerrou_pct": round(100 * sum(1 for x in lst if x["encerrou"]) / n, 1),
            "dur_media_min": round(statistics.mean(x["dur_s"] for x in lst) / 60.0, 2),
            "dur_dp_min": round((statistics.stdev(x["dur_s"] for x in lst) if n > 1 else 0) / 60.0, 2),
            "gap_final_mediana": round(statistics.median(x["gap_final"] for x in lst), 1),
            "gap_final_media": round(statistics.mean(x["gap_final"] for x in lst), 1),
            "virada_ult2_pct": round(100 * sum(1 for x in lst if x["virada_ult2"]) / n, 1),
            "trocas_lider_med": round(statistics.mean(x["trocas_lider"] for x in lst), 2),
            "clinch_med": round(statistics.mean(x["clinch"] for x in lst), 3),
            "empate_pct": round(100 * sum(1 for x in lst if x["empate"]) / n, 1),
            "snowball_3m_pct": round(100 * sum(1 for s in sbs if s) / len(sbs), 1) if sbs else None,
            "negativos_med": round(statistics.mean(x["negativos"] for x in lst), 2),
            "travada_fim_pct": round(100 * sum(1 for x in lst if x["travada_fim"]) / n, 1),
        }
    with open(os.path.join(pasta, "resumo.json"), "w", encoding="utf-8") as fs:
        json.dump(resumo, fs, indent=2, ensure_ascii=False)
    print(f"RESUMO salvo em {pasta}/resumo.json ({len(resumo)} grupos)", flush=True)
