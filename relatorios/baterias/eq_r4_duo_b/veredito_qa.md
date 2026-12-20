# Veredito QA — R4 (cd7e5f3: Interceptador dano 2,5->2,9; Razor dano 9,0->10,4; Buggy/MT intactos) (40 partidas FFA de 5 min)

**Portas do alvo (n=40):** vitórias por carro entre **4 e 14**; abates por aparição ≥ **2.57** (70% da média geral 3.67); ≥2 carros vencedores por nível em Médio/Difícil/Ultra.

**Resultado:** vitórias OK · abates OK · viabilidade por nível OK ⇒ **ATINGIU O ALVO** (excesso total 0.0).

| Carro | Vitórias | % partidas | IC 95% Wilson | % aparições | Precisão [IC boot] | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS arma | Sem munição | Recarga |
| --- | ---: | ---: | :---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **13/40** (OK) | 32.5% | [20.1–48.0] | 26.0% | 44.59% [39.5–49.6] | 35.2% | 35.2% | 3.82 (104.1%) (OK) | 3.48 | +4.16 | 3.81 | 15.3% | 33.7% |
| **Mini Tanque** | **8/40** (OK) | 20.0% | [10.5–34.8] | 16.0% | 33.12% [28.6–38.3] | 20.4% | 0.0% | 3.86 (105.2%) (OK) | 3.44 | +4.28 | 2.84 | 0.0% | 9.3% |
| **Interceptador** | **13/40** (OK) | 32.5% | [20.1–48.0] | 26.0% | 52.90% [47.9–58.0] | 37.9% | 0.0% | 3.60 (98.1%) (OK) | 4.08 | +3.12 | 3.49 | 2.7% | 11.3% |
| **Razor** | **6/40** (OK) | 15.0% | [7.1–29.1] | 12.0% | 84.90% [79.2–89.1] | 0.0% | 0.0% | 3.40 (92.6%) (OK) | 3.68 | +3.12 | 2.28 | 0.0% | 1.2% |

**Vitórias por carro × nível do bot que pilotava (vitórias/aparições):**

| Nível | Buggy | Mini Tanque | Interceptador | Razor | Carros viáveis |
| --- | ---: | ---: | ---: | ---: | --- |
| Facil | 0/14 | 0/12 | 0/12 | 0/12 | isento (0 vitórias de qualquer carro em lobby misto) |
| Medio | 1/12 | 2/14 | 0/12 | 4/12 | OK: Buggy, Mini Tanque, Razor |
| Dificil | 5/12 | 1/12 | 6/14 | 2/12 | OK: Buggy, Mini Tanque, Interceptador, Razor |
| Ultra | 7/12 | 5/12 | 7/12 | 0/14 | OK: Buggy, Mini Tanque, Interceptador |

**Comparação com a base (por partida, permutação bicaudal):**

| Carro | Δ vitórias (pp das partidas) | p | Δ precisão (pp) | p | Δ abates/apar. | p |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Buggy | +0.00 | 1.0000 | +0.00 | 1.0000 | +0.110 | 0.8008 |
| Mini Tanque | -16.25 | 0.0918 | +0.00 | 1.0000 | -0.050 | 0.9028 |
| Interceptador | +17.50 | 0.0334 | +0.00 | 1.0000 | +0.870 | 0.0520 |
| Razor | -1.25 | 1.0000 | +0.00 | 1.0000 | +0.170 | 0.6693 |

