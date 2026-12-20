# Veredito QA — R1 (430cb44: Buggy reserva 5->8, recarga 3,2->2,8 s) (40 partidas FFA de 5 min)

**Portas do alvo (n=40):** vitórias por carro entre **4 e 14**; abates por aparição ≥ **2.51** (70% da média geral 3.59); ≥2 carros vencedores por nível em Médio/Difícil/Ultra.

**Resultado:** vitórias FALHOU · abates OK · viabilidade por nível OK ⇒ **NÃO ATINGIU O ALVO** (excesso total 2.0).

| Carro | Vitórias | % partidas | IC 95% Wilson | % aparições | Precisão [IC boot] | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS arma | Sem munição | Recarga |
| --- | ---: | ---: | :---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **16/40** (FORA) | 40.0% | [26.3–55.4] | 32.0% | 47.01% [41.6–52.1] | 38.1% | 37.5% | 4.60 (128.1%) (OK) | 3.22 | +5.98 | 4.34 | 10.0% | 34.3% |
| **Mini Tanque** | **7/40** (OK) | 17.5% | [8.7–31.9] | 14.0% | 36.67% [32.0–41.7] | 23.6% | 0.0% | 3.22 (89.7%) (OK) | 3.26 | +3.18 | 2.99 | 0.0% | 7.9% |
| **Interceptador** | **11/40** (OK) | 27.5% | [16.1–42.8] | 22.0% | 53.97% [48.5–59.4] | 38.1% | 0.0% | 3.16 (88.0%) (OK) | 3.96 | +2.36 | 3.10 | 0.8% | 11.4% |
| **Razor** | **6/40** (OK) | 15.0% | [7.1–29.1] | 12.0% | 85.33% [81.9–88.5] | 0.0% | 0.0% | 3.38 (94.2%) (OK) | 3.92 | +2.84 | 2.30 | 0.0% | 1.5% |

**Vitórias por carro × nível do bot que pilotava (vitórias/aparições):**

| Nível | Buggy | Mini Tanque | Interceptador | Razor | Carros viáveis |
| --- | ---: | ---: | ---: | ---: | --- |
| Facil | 0/14 | 0/12 | 0/12 | 0/12 | isento (0 vitórias de qualquer carro em lobby misto) |
| Medio | 2/12 | 0/14 | 0/12 | 2/12 | OK: Buggy, Razor |
| Dificil | 5/12 | 3/12 | 4/14 | 2/12 | OK: Buggy, Mini Tanque, Interceptador, Razor |
| Ultra | 9/12 | 4/12 | 7/12 | 2/14 | OK: Buggy, Mini Tanque, Interceptador, Razor |

**Comparação com a base (por partida, permutação bicaudal):**

| Carro | Δ vitórias (pp das partidas) | p | Δ precisão (pp) | p | Δ abates/apar. | p |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Buggy | +17.50 | 0.1432 | +0.00 | 1.0000 | +1.280 | 0.0202 |
| Mini Tanque | -20.00 | 0.0826 | +0.00 | 1.0000 | -0.900 | 0.0842 |
| Interceptador | +5.00 | 0.7948 | +0.00 | 1.0000 | -0.060 | 0.9134 |
| Razor | -2.50 | 1.0000 | +0.00 | 1.0000 | +0.100 | 0.8480 |

