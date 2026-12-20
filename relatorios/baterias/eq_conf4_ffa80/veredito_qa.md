# Veredito QA — Conf4 (cd7e5f3; ffa80, 80 partidas; R4 exata) (80 partidas FFA de 5 min)

**Portas do alvo (n=80):** vitórias por carro entre **8 e 28**; abates por aparição ≥ **2.53** (70% da média geral 3.61); ≥2 carros vencedores por nível em Médio/Difícil/Ultra.

**Resultado:** vitórias OK · abates OK · viabilidade por nível OK ⇒ **ATINGIU O ALVO** (excesso total 0.0).

| Carro | Vitórias | % partidas | IC 95% Wilson | % aparições | Precisão [IC boot] | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS arma | Sem munição | Recarga |
| --- | ---: | ---: | :---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **26/80** (OK) | 32.5% | [23.2–43.4] | 26.0% | 44.24% [40.9–47.7] | 34.8% | 36.6% | 3.91 (108.2%) (OK) | 3.50 | +4.32 | 3.77 | 16.1% | 33.8% |
| **Mini Tanque** | **20/80** (OK) | 25.0% | [16.8–35.5] | 20.0% | 35.58% [32.2–39.2] | 23.6% | 0.0% | 3.69 (102.1%) (OK) | 3.55 | +3.83 | 2.97 | 0.2% | 9.1% |
| **Interceptador** | **16/80** (OK) | 20.0% | [12.7–30.0] | 16.0% | 49.04% [45.1–53.3] | 35.5% | 0.0% | 3.25 (90.0%) (OK) | 3.51 | +2.99 | 2.91 | 0.9% | 10.2% |
| **Razor** | **18/80** (OK) | 22.5% | [14.7–32.8] | 18.0% | 82.48% [79.0–85.6] | 0.0% | 0.0% | 3.60 (99.7%) (OK) | 3.89 | +3.31 | 2.45 | 0.0% | 1.3% |

**Vitórias por carro × nível do bot que pilotava (vitórias/aparições):**

| Nível | Buggy | Mini Tanque | Interceptador | Razor | Carros viáveis |
| --- | ---: | ---: | ---: | ---: | --- |
| Facil | 0/25 | 0/25 | 0/25 | 0/25 | isento (0 vitórias de qualquer carro em lobby misto) |
| Medio | 2/25 | 1/25 | 0/25 | 10/25 | OK: Buggy, Razor |
| Dificil | 9/25 | 10/25 | 8/25 | 4/25 | OK: Buggy, Mini Tanque, Interceptador, Razor |
| Ultra | 15/25 | 9/25 | 8/25 | 4/25 | OK: Buggy, Mini Tanque, Interceptador, Razor |

**Comparação com a base (por partida, permutação bicaudal):**

| Carro | Δ vitórias (pp das partidas) | p | Δ precisão (pp) | p | Δ abates/apar. | p |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Buggy | +0.00 | 1.0000 | +0.00 | 1.0000 | +0.200 | 0.5673 |
| Mini Tanque | -11.25 | 0.1726 | +0.00 | 1.0000 | -0.220 | 0.5403 |
| Interceptador | +5.00 | 0.5317 | +0.00 | 1.0000 | +0.520 | 0.1324 |
| Razor | +6.25 | 0.4279 | +0.00 | 1.0000 | +0.370 | 0.2867 |

