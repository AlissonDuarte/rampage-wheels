# Veredito QA — R0 (e9ebf64; base 93fa354 + busca de municao ativa) (40 partidas FFA de 5 min)

**Portas do alvo (n=40):** vitórias por carro entre **4 e 14**; abates por aparição ≥ **2.44** (70% da média geral 3.48); ≥2 carros vencedores por nível em Médio/Difícil/Ultra.

**Resultado:** vitórias FALHOU · abates OK · viabilidade por nível OK ⇒ **NÃO ATINGIU O ALVO** (excesso total 1.0).

| Carro | Vitórias | % partidas | IC 95% Wilson | % aparições | Precisão [IC boot] | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS arma | Sem munição | Recarga |
| --- | ---: | ---: | :---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **9/40** (OK) | 22.5% | [12.3–37.5] | 18.0% | 41.35% [36.4–46.4] | 32.9% | 32.5% | 3.32 (95.3%) (OK) | 3.88 | +2.76 | 3.29 | 16.6% | 31.8% |
| **Mini Tanque** | **15/40** (FORA) | 37.5% | [24.2–53.0] | 30.0% | 38.76% [34.4–43.5] | 24.0% | 0.0% | 4.12 (118.2%) (OK) | 2.94 | +5.30 | 3.56 | 0.0% | 9.5% |
| **Interceptador** | **9/40** (OK) | 22.5% | [12.3–37.5] | 18.0% | 52.77% [46.3–58.7] | 38.8% | 0.0% | 3.22 (92.4%) (OK) | 3.60 | +2.84 | 2.95 | 2.8% | 11.4% |
| **Razor** | **7/40** (OK) | 17.5% | [8.7–31.9] | 14.0% | 86.53% [82.3–90.0] | 0.0% | 0.0% | 3.28 (94.1%) (OK) | 3.52 | +3.04 | 2.23 | 0.0% | 1.5% |

**Vitórias por carro × nível do bot que pilotava (vitórias/aparições):**

| Nível | Buggy | Mini Tanque | Interceptador | Razor | Carros viáveis |
| --- | ---: | ---: | ---: | ---: | --- |
| Facil | 0/14 | 0/12 | 0/12 | 0/12 | isento (0 vitórias de qualquer carro em lobby misto) |
| Medio | 0/12 | 2/14 | 0/12 | 1/12 | OK: Mini Tanque, Razor |
| Dificil | 3/12 | 7/12 | 5/14 | 1/12 | OK: Buggy, Mini Tanque, Interceptador, Razor |
| Ultra | 6/12 | 6/12 | 4/12 | 5/14 | OK: Buggy, Mini Tanque, Interceptador, Razor |

**Comparação com a base (por partida, permutação bicaudal):**

| Carro | Δ vitórias (pp das partidas) | p | Δ precisão (pp) | p | Δ abates/apar. | p |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Buggy | +7.50 | 0.5571 | +0.00 | 1.0000 | +0.400 | 0.3575 |
| Mini Tanque | -2.50 | 1.0000 | +0.00 | 1.0000 | +0.220 | 0.6833 |
| Interceptador | +7.50 | 0.5701 | +0.00 | 1.0000 | +0.420 | 0.4065 |
| Razor | -12.50 | 0.2899 | +0.00 | 1.0000 | -0.500 | 0.3007 |

