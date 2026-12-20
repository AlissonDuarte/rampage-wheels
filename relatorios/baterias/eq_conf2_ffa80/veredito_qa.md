# Veredito QA — Conf2 (87484cd; ffa80, 80 partidas; R2 exata) (80 partidas FFA de 5 min)

**Portas do alvo (n=80):** vitórias por carro entre **8 e 28**; abates por aparição ≥ **2.59** (70% da média geral 3.70); ≥2 carros vencedores por nível em Médio/Difícil/Ultra.

**Resultado:** vitórias FALHOU · abates OK · viabilidade por nível OK ⇒ **NÃO ATINGIU O ALVO** (excesso total 4.0).

| Carro | Vitórias | % partidas | IC 95% Wilson | % aparições | Precisão [IC boot] | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS arma | Sem munição | Recarga |
| --- | ---: | ---: | :---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **19/80** (OK) | 23.8% | [15.8–34.1] | 19.0% | 45.43% [41.9–49.1] | 35.9% | 37.0% | 3.91 (105.7%) (OK) | 3.25 | +4.57 | 3.81 | 12.1% | 33.6% |
| **Mini Tanque** | **32/80** (FORA) | 40.0% | [30.0–51.0] | 32.0% | 38.63% [35.4–42.0] | 24.9% | 0.0% | 4.39 (118.7%) (OK) | 3.20 | +5.58 | 3.49 | 0.0% | 9.1% |
| **Interceptador** | **12/80** (OK) | 15.0% | [8.8–24.4] | 12.0% | 50.67% [47.0–54.6] | 38.6% | 0.0% | 2.86 (77.3%) (OK) | 3.82 | +1.90 | 2.74 | 3.2% | 10.8% |
| **Razor** | **17/80** (OK) | 21.2% | [13.7–31.4] | 17.0% | 83.10% [79.8–86.0] | 0.0% | 0.0% | 3.63 (98.2%) (OK) | 4.52 | +2.74 | 2.55 | 0.0% | 1.7% |

**Vitórias por carro × nível do bot que pilotava (vitórias/aparições):**

| Nível | Buggy | Mini Tanque | Interceptador | Razor | Carros viáveis |
| --- | ---: | ---: | ---: | ---: | --- |
| Facil | 0/25 | 0/25 | 0/25 | 0/25 | isento (0 vitórias de qualquer carro em lobby misto) |
| Medio | 1/25 | 5/25 | 0/25 | 4/25 | OK: Mini Tanque, Razor |
| Dificil | 8/25 | 13/25 | 3/25 | 6/25 | OK: Buggy, Mini Tanque, Interceptador, Razor |
| Ultra | 10/25 | 14/25 | 9/25 | 7/25 | OK: Buggy, Mini Tanque, Interceptador, Razor |

**Comparação com a base (por partida, permutação bicaudal):**

| Carro | Δ vitórias (pp das partidas) | p | Δ precisão (pp) | p | Δ abates/apar. | p |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Buggy | -11.25 | 0.2749 | +0.00 | 1.0000 | +0.210 | 0.6417 |
| Mini Tanque | +10.00 | 0.3355 | +0.00 | 1.0000 | +0.330 | 0.4763 |
| Interceptador | -7.50 | 0.4415 | +0.00 | 1.0000 | -0.360 | 0.3659 |
| Razor | +8.75 | 0.3271 | +0.00 | 1.0000 | +0.370 | 0.4135 |

