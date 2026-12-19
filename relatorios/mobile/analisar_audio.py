"""Mede RMS/pico dos WAVs e estima niveis de fonte+bus. Nao mede DSP/alto-falante."""
import array
import json
import math
from pathlib import Path
import sys
import wave

ROOT = Path(__file__).resolve().parents[2]

def db(v):
    return 20 * math.log10(max(v, 1e-12))

def medir(nome):
    with wave.open(str(ROOT / "jogo" / "sons" / f"{nome}.wav"), "rb") as w:
        assert w.getsampwidth() == 2, "Somente PCM 16-bit nesta analise"
        samples = array.array("h", w.readframes(w.getnframes()))
        if sys.byteorder != "little":
            samples.byteswap()
        rms = math.sqrt(sum(float(v) ** 2 for v in samples) / len(samples)) / 32768
        peak = max(abs(v) for v in samples) / 32768
        return {"rms_dbfs": db(rms), "pico_dbfs": db(peak)}

dados = {n: medir(n) for n in ("motor_sedan", "motor_buggy", "pneu_terra", "turbo_enchendo", "turbo_alivio")}
dados["estimativas"] = {
    "nota": "Ganho escalar + RMS de arquivo, SEM filtros, compressor, limiter, soma, pitch, atenuacao. Carga=1; duck no teto. Nao e escuta nem LUFS/true-peak.",
    "phantom_forte_pc": dados["motor_sedan"]["rms_dbfs"] - 6.5 - 3,
    "phantom_forte_mobile": dados["motor_sedan"]["rms_dbfs"] - 6.5 - 3 - 3,
    "areia_derrapada_antes": dados["pneu_terra"]["rms_dbfs"] - 10.5 + db(0.95),
    "areia_rolagem_max_antes": dados["pneu_terra"]["rms_dbfs"] - 10.5 + db(0.52),
    "areia_phantom_mobile_sem_duck": dados["pneu_terra"]["rms_dbfs"] - 10.5 + db(0.35) - 10,
    "areia_phantom_mobile_com_duck": dados["pneu_terra"]["rms_dbfs"] - 10.5 + db(0.35) - 15,
    "turbina_phantom": "desativada por calmo=true; sem cue proprio de seta",
}
saida = Path(__file__).with_name("audio_niveis.json")
saida.write_text(json.dumps(dados, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
print(json.dumps(dados, ensure_ascii=False))
