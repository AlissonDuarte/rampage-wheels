# Veredito QA — R3 (d23dc9b: Mini Tanque vida 300->265, recarga 3,2->3,7 s) (40 partidas FFA de 5 min)

**Portas do alvo (n=40):** vitórias por carro entre **4 e 14**; abates por aparição ≥ **2.58** (70% da média geral 3.68); ≥2 carros vencedores por nível em Médio/Difícil/Ultra.

**Resultado:** vitórias OK · abates OK · viabilidade por nível OK ⇒ **ATINGIU O ALVO** (excesso total 0.0).

| Carro | Vitórias | % partidas | IC 95% Wilson | % aparições | Precisão [IC boot] | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS arma | Sem munição | Recarga |
| --- | ---: | ---: | :---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **7/40** (OK) | 17.5% | [8.7–31.9] | 14.0% | 42.46% [37.8–47.4] | 30.6% | 34.6% | 3.76 (102.2%) (OK) | 3.64 | +3.88 | 3.66 | 13.3% | 34.5% |
| **Mini Tanque** | **14/40** (OK) | 35.0% | [22.1–50.5] | 28.0% | 37.95% [33.6–43.0] | 22.7% | 0.0% | 4.12 (112.0%) (OK) | 3.52 | +4.72 | 3.42 | 0.0% | 9.9% |
| **Interceptador** | **10/40** (OK) | 25.0% | [14.2–40.2] | 20.0% | 53.20% [48.2–58.1] | 39.0% | 0.0% | 3.20 (87.0%) (OK) | 3.88 | +2.52 | 2.79 | 1.9% | 10.4% |
| **Razor** | **9/40** (OK) | 22.5% | [12.3–37.5] | 18.0% | 84.64% [79.1–89.5] | 0.0% | 0.0% | 3.64 (98.9%) (OK) | 3.68 | +3.60 | 2.42 | 0.0% | 1.7% |

**Vitórias por carro × nível do bot que pilotava (vitórias/aparições):**

| Nível | Buggy | Mini Tanque | Interceptador | Razor | Carros viáveis |
| --- | ---: | ---: | ---: | ---: | --- |
| Facil | 0/14 | 0/12 | 0/12 | 0/12 | isento (0 vitórias de qualquer carro em lobby misto) |
| Medio | 1/12 | 2/14 | 0/12 | 2/12 | OK: Buggy, Mini Tanque, Razor |
| Dificil | 2/12 | 4/12 | 5/14 | 3/12 | OK: Buggy, Mini Tanque, Interceptador, Razor |
| Ultra | 4/12 | 8/12 | 5/12 | 4/14 | OK: Buggy, Mini Tanque, Interceptador, Razor |

**Comparação com a base (por partida, permutação bicaudal):**

| Carro | Δ vitórias (pp das partidas) | p | Δ precisão (pp) | p | Δ abates/apar. | p |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Buggy | -6.25 | 0.4831 | +0.00 | 1.0000 | -0.150 | 0.7239 |
| Mini Tanque | -5.00 | 0.6825 | +0.00 | 1.0000 | -0.270 | 0.5657 |
| Interceptador | +10.00 | 0.2148 | +0.00 | 1.0000 | +0.340 | 0.3839 |
| Razor | +1.25 | 1.0000 | +0.00 | 1.0000 | +0.010 | 0.9846 |

