# Veredito QA — Base 93fa354 (teste do juiz) (40 partidas FFA de 5 min)

**Portas do alvo (n=40):** vitórias por carro entre **4 e 14**; abates por aparição ≥ **2.35** (70% da média geral 3.35); ≥2 carros vencedores por nível em Médio/Difícil/Ultra.

**Resultado:** vitórias FALHOU · abates OK · viabilidade por nível OK ⇒ **NÃO ATINGIU O ALVO** (excesso total 2.0).

| Carro | Vitórias | % partidas | IC 95% Wilson | % aparições | Precisão [IC boot] | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS arma | Sem munição | Recarga |
| --- | ---: | ---: | :---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **6/40** (OK) | 15.0% | [7.1–29.1] | 12.0% | 45.09% [39.8–51.0] | 35.7% | 32.5% | 2.92 (87.2%) (OK) | 3.78 | +2.06 | 3.15 | 28.6% | 26.9% |
| **Mini Tanque** | **16/40** (FORA) | 40.0% | [26.3–55.4] | 32.0% | 35.25% [30.8–40.4] | 23.9% | 0.0% | 3.90 (116.4%) (OK) | 2.66 | +5.14 | 3.04 | 0.0% | 8.7% |
| **Interceptador** | **6/40** (OK) | 15.0% | [7.1–29.1] | 12.0% | 51.53% [46.8–56.6] | 38.8% | 0.0% | 2.80 (83.6%) (OK) | 3.58 | +2.02 | 2.89 | 2.9% | 11.6% |
| **Razor** | **12/40** (OK) | 30.0% | [18.1–45.4] | 24.0% | 85.99% [82.2–89.3] | 0.0% | 0.0% | 3.78 (112.8%) (OK) | 3.38 | +4.18 | 2.56 | 0.0% | 1.7% |

**Vitórias por carro × nível do bot que pilotava (vitórias/aparições):**

| Nível | Buggy | Mini Tanque | Interceptador | Razor | Carros viáveis |
| --- | ---: | ---: | ---: | ---: | --- |
| Facil | 0/14 | 0/12 | 0/12 | 0/12 | isento (0 vitórias de qualquer carro em lobby misto) |
| Medio | 0/12 | 4/14 | 0/12 | 4/12 | OK: Mini Tanque, Razor |
| Dificil | 0/12 | 5/12 | 3/14 | 4/12 | OK: Mini Tanque, Interceptador, Razor |
| Ultra | 6/12 | 7/12 | 3/12 | 4/14 | OK: Buggy, Mini Tanque, Interceptador, Razor |

**Comparação com a base (por partida, permutação bicaudal):**

| Carro | Δ vitórias (pp das partidas) | p | Δ precisão (pp) | p | Δ abates/apar. | p |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Buggy | +15.00 | 0.0258 | +0.00 | 1.0000 | +0.960 | 0.0060 |
| Mini Tanque | +0.00 | 1.0000 | +0.00 | 1.0000 | -0.160 | 0.7449 |
| Interceptador | -12.50 | 0.2635 | +0.00 | 1.0000 | -0.540 | 0.2963 |
| Razor | -2.50 | 1.0000 | +0.00 | 1.0000 | -0.020 | 0.9814 |

