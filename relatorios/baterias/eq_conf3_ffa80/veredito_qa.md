# Veredito QA — Conf3 (d23dc9b; ffa80, 80 partidas; R3 exata) (80 partidas FFA de 5 min)

**Portas do alvo (n=80):** vitórias por carro entre **8 e 28**; abates por aparição ≥ **2.38** (70% da média geral 3.40); ≥2 carros vencedores por nível em Médio/Difícil/Ultra.

**Resultado:** vitórias FALHOU · abates OK · viabilidade por nível OK ⇒ **NÃO ATINGIU O ALVO** (excesso total 1.0).

| Carro | Vitórias | % partidas | IC 95% Wilson | % aparições | Precisão [IC boot] | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS arma | Sem munição | Recarga |
| --- | ---: | ---: | :---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **26/80** (OK) | 32.5% | [23.2–43.4] | 26.0% | 45.13% [41.9–48.6] | 35.2% | 38.0% | 3.71 (109.3%) (OK) | 3.09 | +4.33 | 3.69 | 14.1% | 32.2% |
| **Mini Tanque** | **29/80** (FORA) | 36.2% | [26.6–47.2] | 29.0% | 36.33% [32.6–40.4] | 23.8% | 0.0% | 3.91 (115.2%) (OK) | 3.29 | +4.53 | 3.11 | 0.0% | 9.5% |
| **Interceptador** | **12/80** (OK) | 15.0% | [8.8–24.4] | 12.0% | 49.22% [45.2–53.7] | 37.7% | 0.0% | 2.73 (80.4%) (OK) | 3.51 | +1.95 | 2.57 | 2.5% | 10.4% |
| **Razor** | **13/80** (OK) | 16.2% | [9.7–25.8] | 13.0% | 82.51% [79.1–85.6] | 0.0% | 0.0% | 3.23 (95.1%) (OK) | 3.69 | +2.77 | 2.10 | 0.0% | 1.3% |

**Vitórias por carro × nível do bot que pilotava (vitórias/aparições):**

| Nível | Buggy | Mini Tanque | Interceptador | Razor | Carros viáveis |
| --- | ---: | ---: | ---: | ---: | --- |
| Facil | 0/25 | 0/25 | 0/25 | 0/25 | isento (0 vitórias de qualquer carro em lobby misto) |
| Medio | 3/25 | 6/25 | 0/25 | 5/25 | OK: Buggy, Mini Tanque, Razor |
| Dificil | 6/25 | 9/25 | 4/25 | 2/25 | OK: Buggy, Mini Tanque, Interceptador, Razor |
| Ultra | 17/25 | 14/25 | 8/25 | 6/25 | OK: Buggy, Mini Tanque, Interceptador, Razor |

**Comparação com a base (por partida, permutação bicaudal):**

| Carro | Δ vitórias (pp das partidas) | p | Δ precisão (pp) | p | Δ abates/apar. | p |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Buggy | +8.75 | 0.2827 | +0.00 | 1.0000 | -0.200 | 0.5463 |
| Mini Tanque | -3.75 | 0.7417 | +0.00 | 1.0000 | -0.480 | 0.1882 |
| Interceptador | +0.00 | 1.0000 | +0.00 | 1.0000 | -0.130 | 0.6797 |
| Razor | -5.00 | 0.5425 | +0.00 | 1.0000 | -0.400 | 0.2647 |

