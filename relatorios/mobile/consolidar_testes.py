"""Consolida asserts e erros de script. Mantem avisos de RendererDummy como diagnostico."""
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
CASOS = {
    "desempenho": "validacao_ultima/desempenho",
    "qualidade_mobile": "testes_finais/qualidade_mobile",
    "mixagem_mobile": "restricao_final/mixagem",
    "mixagem_pc": "testes_finais/phantom_pc",
    "poderes": "ultima_suite/poderes",
    "poderes_efeitos": "ultima_suite/poderes_efeitos",
    "icones_gpu": "testes_finais/poderes_icones_gpu",
    "bots": "restricao_final/bots",
    "toque": "restricao_final/toque",
    "fisica": "ultima_suite/fisica",
    "mira": "ultima_suite/mira",
    "colisoes": "ultima_suite/colisoes",
    "razor": "ultima_suite/razor",
    "menu": "ultima_suite/menu",
    "minimapa": "ultima_suite/minimapa",
    "alarme": "ultima_suite/alarme",
    "dano": "ultima_suite/dano",
}

def ler(path):
    b = path.read_bytes()
    return b.decode("utf-16" if b.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8-sig", errors="replace")

res = []
for nome, arq in CASOS.items():
    out = ler(ROOT / (arq + ".log"))
    err = ler(ROOT / (arq + ".err"))
    fim = re.search(r"(?m)^(?:FIM falhas=|falhas:\s*)0\s*$", out)
    ruim = re.search(r"(?m)^FALHA\s", out) or re.search(r"SCRIPT ERROR|Parse Error|Compile Error", err)
    res.append({"teste": nome, "resultado": "passou" if fim and not ruim else "falhou",
                "verificacoes": len(re.findall(r"(?m)^ok\s", out)), "stdout": arq + ".log", "stderr": arq + ".err",
                "diagnosticos_engine": bool(err.strip()),
                "criterio": "marcador final zero falhas, nenhuma linha FALHA nem erro de script; ver stderr para avisos/RIDs"})
dados = {"testes": res, "verificacoes": sum(r["verificacoes"] for r in res), "falharam": sum(r["resultado"] != "passou" for r in res)}
(ROOT / "TESTES.json").write_text(json.dumps(dados, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print(json.dumps(dados, ensure_ascii=False))
raise SystemExit(bool(dados["falharam"]))
