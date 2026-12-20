"""Executa bateria de precisao de armas (40 partidas FFA de 5 min + rodada contra alvo parado).
Uso:
  python jogo/testes/precisao_armas.py <godot_console.exe> <pasta_saida> [paralelo] [plano: smoke|estatico|ffa|completa]
"""
import csv, json, os, statistics, subprocess, sys, time
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor

godot = sys.argv[1]
pasta = os.path.abspath(sys.argv[2])
paralelo = int(sys.argv[3]) if len(sys.argv) > 3 else 10
plano = sys.argv[4] if len(sys.argv) > 4 else "completa"
jogo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.makedirs(pasta, exist_ok=True)
pasta_bruto = os.path.join(pasta, "bruto")
os.makedirs(pasta_bruto, exist_ok=True)

ORDEM_NIVEIS = ["facil", "medio", "dificil", "ultra"]
NOMES_CARROS = ["Buggy", "Mini Tanque", "Interceptador", "Razor"]

def montar_plano():
    tarefas = []
    if plano == "smoke":
        tarefas.append({
            "id": "smoke_00", "modo": "misto", "minutos": 0.5, "semente": 3000,
            "niveis": ["facil", "medio", "dificil", "ultra", "medio"], "carros": [0, 1, 2, 3, 0],
        })
        tarefas.append({
            "id": "est_smoke", "modo": "estatico", "carro": 0, "nivel": "ultra",
            "distancia": 20, "segundos": 10, "semente": 4000,
        })
        return tarefas
    if plano in ("ffa", "ffa80", "completa"):
        qtd = 80 if plano == "ffa80" else 40
        # Rotacao ortogonal nivel x carro (40 = 50 aparicoes/carro; 80 = 100 aparicoes/carro!)
        bal_nv_car = Counter()
        bal_car = Counter()
        for k in range(qtd):
            extra = ORDEM_NIVEIS[k % 4]
            base_nv = ["facil", "medio", "dificil", "ultra", extra]
            if qtd == 80:
                shift_c = (k // 4) % 4
            else:
                # Primeiros 32 jogos: grade completa 4x4 (extra x shift_carro); ultimos 8: 2 ciclos completos de shift_carro.
                shift_c = (k // 4) % 4 if k < 32 else (k % 4)
            base_cr = [(j + shift_c) % 4 for j in range(5)]
            shift_s = k % 5
            nv = [base_nv[(s + shift_s) % 5] for s in range(5)]
            cr = [base_cr[(s + shift_s) % 5] for s in range(5)]
            for n, c in zip(nv, cr):
                bal_nv_car[(n, c)] += 1
                bal_car[c] += 1
            tarefas.append({
                "id": f"ffa_{k:02d}", "modo": "misto", "minutos": 5, "semente": 30001 + k,
                "niveis": nv, "carros": cr,
            })
        esperado_car = (qtd * 5) // 4
        assert all(bal_car[c] == esperado_car for c in range(4)), f"carros desbalanceados: {bal_car}"
    if plano in ("estatico", "completa"):
        # Precisao pura contra alvo parado: 4 carros x 2 niveis (medio, ultra) x distancias
        dists_por_carro = {
            0: [8, 15, 28, 45], # Buggy (missil, alcance 70)
            1: [8, 15, 28, 38], # Mini Tanque (espingarda, alcance 42)
            2: [8, 15, 28, 45], # Interceptador (metralha, alcance 70)
            3: [5, 9],          # Razor (chama, alcance 12)
        }
        idx = 0
        for carro in range(4):
            for nivel in ["medio", "ultra"]:
                for dist in dists_por_carro[carro]:
                    # Buggy so tem 12 foguetes/vida -> roda 3 repeticoes por condicao (36 foguetes)
                    reps = 3 if carro == 0 else 1
                    for r in range(reps):
                        tarefas.append({
                            "id": f"est_c{carro}_{nivel}_d{dist}_r{r}",
                            "modo": "estatico", "carro": carro, "nivel": nivel,
                            "distancia": dist, "segundos": 30 if carro != 0 else 45,
                            "semente": 40001 + idx,
                        })
                        idx += 1
    return tarefas

def rodar(t):
    nome = t["id"]
    saida = os.path.join(pasta_bruto, nome + ".json").replace("\\", "/")
    if os.path.exists(saida) and os.path.getsize(saida) > 100:
        return nome, True, 0.0, "cache"
    cmd = [
        godot, "--headless", "--fixed-fps", "60", "--path", jogo,
        "--script", "res://testes/precisao_armas.gd", "--",
        f"--partida_id={nome}", f"--modo={t['modo']}", f"--semente={t['semente']}",
        f"--saida={saida}",
    ]
    if t["modo"] == "estatico":
        cmd += [f"--carro={t['carro']}", f"--nivel={t['nivel']}", f"--distancia={t['distancia']}", f"--segundos={t['segundos']}"]
    else:
        cmd += [f"--minutos={t['minutos']}", f"--niveis={','.join(t['niveis'])}", f"--carros={','.join(str(c) for c in t['carros'])}"]
    t0 = time.time()
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900)
    dt = time.time() - t0
    ok = r.returncode == 0 and os.path.exists(saida) and "SCRIPT ERROR" not in (r.stdout + r.stderr)
    if not ok:
        print(f"FALHA {nome} rc={r.returncode} dt={dt:.1f}s err={r.stderr[-250:]}", flush=True)
    return nome, ok, dt, "ok" if ok else "err"

tarefas = montar_plano()
t_ini = time.time()
print(f"PRECISAO plano={plano} total={len(tarefas)} paralelo={paralelo}", flush=True)
feitos = 0
with ThreadPoolExecutor(paralelo) as ex:
    res = []
    for r in ex.map(rodar, tarefas):
        res.append(r)
        feitos += 1
        if feitos % 10 == 0 or feitos == len(tarefas) or r[3] == "err":
            print(f"  progresso {feitos}/{len(tarefas)} ultimo={r[0]} ({r[3]}, {r[2]:.1f}s) elapsed={time.time()-t_ini:.1f}s", flush=True)
ok_cnt = sum(1 for _, ok, _, _ in res if ok)
print(f"CONCLUIDO ok={ok_cnt}/{len(tarefas)} wall={time.time()-t_ini:.1f}s", flush=True)

# Exporta FFA
ffa_rows = []
est_rows = []
with open(os.path.join(pasta, "partidas_precisao.jsonl"), "w", encoding="utf-8") as fj:
    for nome, ok, _, _ in res:
        if not ok:
            continue
        d = json.load(open(os.path.join(pasta_bruto, nome + ".json"), encoding="utf-8"))
        fj.write(json.dumps(d, ensure_ascii=False) + "\n")
        if d["modo"] == "estatico":
            b = d["atirador"]
            est_rows.append(b)
        else:
            for b in d["bots"]:
                ffa_rows.append(b)

def salvar_csv(rows, caminho):
    if not rows:
        return
    base_cols = [
        "partida_id", "semente", "duracao_s", "slot", "nivel", "carro", "arma",
        "abates", "mortes", "saldo", "dano_causado", "dano_direto", "dano_splash",
        "dano_batida", "dano_recebido", "dano_por_acerto", "disparos", "disparos_rajada",
        "acertos_carro", "precisao_pct", "erros_chao", "erros_obstaculo", "erros_expirado",
        "erros_isca", "erros_ar", "intervalo_tiro_medio_s", "tempo_recarga_s",
        "tempo_sem_municao_s", "tempo_vivo_s", "distancia_m", "dist_media_tiro_m",
        "dist_media_acerto_m", "tiros_com_alvo", "tiros_sem_alvo", "tiros_mira_ativa",
        "tiros_teleguiados", "expirado_qtd", "expirado_vida_media_s", "tempo_1a_morte_s",
        "vida_media_s",
    ]
    if "distancia_fixa_m" in rows[0]:
        base_cols = ["distancia_fixa_m"] + base_cols
    extra_cols = []
    for f in ["0-10", "10-20", "20-35", "35+"]:
        extra_cols += [f"fx_{f}_disp", f"fx_{f}_acert", f"fx_{f}_dano"]
    extra_cols += ["mortes_por_arma_json", "mortes_por_carro_json"]
    with open(caminho, "w", newline="", encoding="utf-8") as fc:
        w = csv.writer(fc)
        w.writerow(base_cols + extra_cols)
        for r in rows:
            vals = [r.get(c, "") for c in base_cols]
            for f in ["0-10", "10-20", "20-35", "35+"]:
                fd = r["faixas"][f]
                vals += [fd["disp"], fd["acert"], fd["dano"]]
            vals += [json.dumps(r["mortes_por_arma"], ensure_ascii=False), json.dumps(r["mortes_por_carro"], ensure_ascii=False)]
            w.writerow(vals)

salvar_csv(ffa_rows, os.path.join(pasta, "bots_precisao.csv"))
salvar_csv(est_rows, os.path.join(pasta, "estatico_precisao.csv"))

# Resumo agregado por carro (FFA)
resumo = {"ffa_partidas": 0, "vitorias_por_carro": {}, "ffa_por_carro": {}, "ffa_por_carro_nivel": {}, "estatico_agregado": {}}
by_match = defaultdict(list)
for r in ffa_rows:
    by_match[r["partida_id"]].append(r)
wins_car = Counter()
for pid, lst_m in by_match.items():
    lst_m.sort(key=lambda x: (x["saldo"], x["abates"], -x["mortes"], x["dano_causado"]), reverse=True)
    wins_car[lst_m[0]["carro"]] += 1
resumo["ffa_partidas"] = len(by_match)
resumo["vitorias_por_carro"] = {c: wins_car[c] for c in NOMES_CARROS}
for carro in NOMES_CARROS:
    lst = [r for r in ffa_rows if r["carro"] == carro]
    if not lst:
        continue
    disp = sum(r["disparos"] for r in lst)
    acert = sum(r["acertos_carro"] for r in lst)
    t_vivo = sum(r["tempo_vivo_s"] for r in lst)
    dano_dir = sum(r["dano_direto"] for r in lst)
    dano_spl = sum(r["dano_splash"] for r in lst)
    dano_tot = sum(r["dano_causado"] for r in lst)
    fx = {}
    for f in ["0-10", "10-20", "20-35", "35+"]:
        fd = sum(r["faixas"][f]["disp"] for r in lst)
        fa = sum(r["faixas"][f]["acert"] for r in lst)
        fx[f] = {"disp": fd, "acert": fa, "pct": round(100 * fa / fd, 1) if fd else 0.0}
    m_arma = Counter()
    m_carro = Counter()
    for r in lst:
        m_arma.update(r["mortes_por_arma"])
        m_carro.update(r["mortes_por_carro"])
    resumo["ffa_por_carro"][carro] = {
        "n": len(lst),
        "vitorias": wins_car[carro],
        "vitorias_pct": round(100 * wins_car[carro] / len(by_match), 1) if by_match else 0.0,
        "disparos": disp,
        "acertos_carro": acert,
        "precisao_pct": round(100 * acert / disp, 2) if disp else 0.0,
        "teleguiados_pct": round(100 * sum(r["tiros_teleguiados"] for r in lst) / disp, 1) if disp else 0.0,
        "erros_chao": sum(r["erros_chao"] for r in lst),
        "erros_obstaculo": sum(r["erros_obstaculo"] for r in lst),
        "erros_expirado": sum(r["erros_expirado"] for r in lst),
        "erros_ar": sum(r["erros_ar"] for r in lst),
        "dano_direto": round(dano_dir, 1),
        "dano_splash": round(dano_spl, 1),
        "dano_por_partida": round(dano_tot / len(lst), 1),
        "dano_por_acerto": round(dano_dir / acert, 2) if acert else 0.0,
        "dps_vivo": round((dano_dir + dano_spl) / t_vivo, 2) if t_vivo else 0.0,
        "tempo_recarga_pct_vivo": round(100 * sum(r["tempo_recarga_s"] for r in lst) / t_vivo, 1) if t_vivo else 0.0,
        "tempo_sem_municao_pct_vivo": round(100 * sum(r["tempo_sem_municao_s"] for r in lst) / t_vivo, 1) if t_vivo else 0.0,
        "abates": sum(r["abates"] for r in lst),
        "mortes": sum(r["mortes"] for r in lst),
        "saldo": sum(r["saldo"] for r in lst),
        "faixas": fx,
        "mortes_por_arma": dict(m_arma),
        "mortes_por_carro": dict(m_carro),
    }

grupos_est = defaultdict(list)
for r in est_rows:
    grupos_est[f"{r['carro']}|{r['nivel']}|{int(r['distancia_fixa_m'])}m"].append(r)
for k, lst in sorted(grupos_est.items()):
    disp = sum(r["disparos"] for r in lst)
    acert = sum(r["acertos_carro"] for r in lst)
    resumo["estatico_agregado"][k] = {
        "reps": len(lst),
        "disparos": disp,
        "acertos": acert,
        "precisao_pct": round(100 * acert / disp, 1) if disp else 0.0,
        "erros_chao": sum(r["erros_chao"] for r in lst),
        "erros_obstaculo": sum(r["erros_obstaculo"] for r in lst),
        "erros_expirado": sum(r["erros_expirado"] for r in lst),
        "erros_ar": sum(r["erros_ar"] for r in lst),
        "dano_direto": round(sum(r["dano_direto"] for r in lst), 1),
        "tempo_sem_municao_s": round(sum(r["tempo_sem_municao_s"] for r in lst), 1),
        "tiros_teleguiados": sum(r["tiros_teleguiados"] for r in lst),
    }

with open(os.path.join(pasta, "resumo_precisao.json"), "w", encoding="utf-8") as fs:
    json.dump(resumo, fs, indent=2, ensure_ascii=False)
print(f"RESUMO salvo em {pasta}/resumo_precisao.json", flush=True)
