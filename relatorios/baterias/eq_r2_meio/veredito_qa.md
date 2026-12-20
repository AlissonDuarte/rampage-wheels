# Veredito QA — R2 (87484cd: Buggy reserva 8->7, recarga 2,8->3,1 s) (40 partidas FFA de 5 min)

**Portas do alvo (n=40):** vitórias por carro entre **4 e 14**; abates por aparição ≥ **2.49** (70% da média geral 3.56); ≥2 carros vencedores por nível em Médio/Difícil/Ultra.

**Resultado:** vitórias OK · abates OK · viabilidade por nível OK ⇒ **ATINGIU O ALVO** (excesso total 0.0).

| Carro | Vitórias | % partidas | IC 95% Wilson | % aparições | Precisão [IC boot] | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS arma | Sem munição | Recarga |
| --- | ---: | ---: | :---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **14/40** (OK) | 35.0% | [22.1–50.5] | 28.0% | 43.49% [37.7–49.3] | 36.1% | 34.5% | 3.70 (103.9%) (OK) | 3.32 | +4.08 | 3.77 | 14.8% | 33.9% |
| **Mini Tanque** | **12/40** (OK) | 30.0% | [18.1–45.4] | 24.0% | 37.07% [32.6–41.9] | 23.5% | 0.0% | 4.06 (114.0%) (OK) | 3.22 | +4.90 | 3.45 | 0.0% | 9.5% |
| **Interceptador** | **9/40** (OK) | 22.5% | [12.3–37.5] | 18.0% | 50.96% [44.8–57.2] | 39.3% | 0.0% | 3.22 (90.4%) (OK) | 3.88 | +2.56 | 2.93 | 3.1% | 11.6% |
| **Razor** | **5/40** (OK) | 12.5% | [5.5–26.1] | 10.0% | 85.13% [80.5–88.9] | 0.0% | 0.0% | 3.26 (91.6%) (OK) | 3.82 | +2.70 | 2.28 | 0.0% | 1.4% |

**Vitórias por carro × nível do bot que pilotava (vitórias/aparições):**

| Nível | Buggy | Mini Tanque | Interceptador | Razor | Carros viáveis |
| --- | ---: | ---: | ---: | ---: | --- |
| Facil | 0/14 | 0/12 | 0/12 | 0/12 | isento (0 vitórias de qualquer carro em lobby misto) |
| Medio | 1/12 | 1/14 | 0/12 | 2/12 | OK: Buggy, Mini Tanque, Razor |
| Dificil | 5/12 | 4/12 | 5/14 | 2/12 | OK: Buggy, Mini Tanque, Interceptador, Razor |
| Ultra | 8/12 | 7/12 | 4/12 | 1/14 | OK: Buggy, Mini Tanque, Interceptador, Razor |

**Comparação com a base (por partida, permutação bicaudal):**

| Carro | Δ vitórias (pp das partidas) | p | Δ precisão (pp) | p | Δ abates/apar. | p |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Buggy | -5.00 | 0.8110 | +0.00 | 1.0000 | -0.900 | 0.1532 |
| Mini Tanque | +12.50 | 0.3115 | +0.00 | 1.0000 | +0.840 | 0.0936 |
| Interceptador | -5.00 | 0.7998 | +0.00 | 1.0000 | +0.060 | 0.9040 |
| Razor | -2.50 | 1.0000 | +0.00 | 1.0000 | -0.120 | 0.8122 |

