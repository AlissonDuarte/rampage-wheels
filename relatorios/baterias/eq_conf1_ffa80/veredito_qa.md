# Veredito QA — Conf1 (430cb44; ffa80, 80 partidas; R1 exata) (80 partidas FFA de 5 min)

**Portas do alvo (n=80):** vitórias por carro entre **8 e 28**; abates por aparição ≥ **2.54** (70% da média geral 3.63); ≥2 carros vencedores por nível em Médio/Difícil/Ultra.

**Resultado:** vitórias FALHOU · abates OK · viabilidade por nível OK ⇒ **NÃO ATINGIU O ALVO** (excesso total 5.0).

| Carro | Vitórias | % partidas | IC 95% Wilson | % aparições | Precisão [IC boot] | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS arma | Sem munição | Recarga |
| --- | ---: | ---: | :---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **33/80** (FORA) | 41.2% | [31.1–52.2] | 33.0% | 45.35% [42.1–48.8] | 35.8% | 37.7% | 4.26 (117.2%) (OK) | 3.19 | +5.33 | 4.00 | 13.1% | 32.7% |
| **Mini Tanque** | **26/80** (OK) | 32.5% | [23.2–43.4] | 26.0% | 38.57% [35.3–42.2] | 25.0% | 0.0% | 4.35 (119.7%) (OK) | 3.28 | +5.42 | 3.50 | 0.0% | 9.0% |
| **Interceptador** | **11/80** (OK) | 13.8% | [7.9–23.0] | 11.0% | 52.03% [48.2–56.3] | 38.6% | 0.0% | 2.73 (75.1%) (OK) | 3.78 | +1.68 | 2.81 | 2.2% | 10.7% |
| **Razor** | **10/80** (OK) | 12.5% | [6.9–21.5] | 10.0% | 80.91% [77.1–84.5] | 0.0% | 0.0% | 3.20 (88.0%) (OK) | 4.29 | +2.11 | 2.26 | 0.0% | 1.4% |

**Vitórias por carro × nível do bot que pilotava (vitórias/aparições):**

| Nível | Buggy | Mini Tanque | Interceptador | Razor | Carros viáveis |
| --- | ---: | ---: | ---: | ---: | --- |
| Facil | 0/25 | 0/25 | 0/25 | 0/25 | isento (0 vitórias de qualquer carro em lobby misto) |
| Medio | 5/25 | 4/25 | 0/25 | 2/25 | OK: Buggy, Mini Tanque, Razor |
| Dificil | 12/25 | 9/25 | 5/25 | 2/25 | OK: Buggy, Mini Tanque, Interceptador, Razor |
| Ultra | 16/25 | 13/25 | 6/25 | 6/25 | OK: Buggy, Mini Tanque, Interceptador, Razor |

**Comparação com a base (por partida, permutação bicaudal):**

| Carro | Δ vitórias (pp das partidas) | p | Δ precisão (pp) | p | Δ abates/apar. | p |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Buggy | +1.25 | 1.0000 | +0.00 | 1.0000 | -0.340 | 0.4837 |
| Mini Tanque | +15.00 | 0.1348 | +0.00 | 1.0000 | +1.130 | 0.0164 |
| Interceptador | -13.75 | 0.0870 | +0.00 | 1.0000 | -0.430 | 0.2695 |
| Razor | -2.50 | 0.7682 | +0.00 | 1.0000 | -0.180 | 0.6855 |

