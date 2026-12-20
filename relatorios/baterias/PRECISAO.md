# Precisão de armas — Buggy (lança-foguetes) × Interceptador/Phantom (metralhadora) e por que o Buggy não vence

**Jogo:** Clash of Cars (`jogo/`, Godot 4.6.1) · **Papel:** QA & Playtester · **Data:** 20/12/2026 · **Atualizado após o pós-ajuste `93fa354` (seção 9)**
**Fontes:** bateria nova de precisão em `relatorios/baterias/precisao/bruto/` (40 partidas FFA de 5 min + 44 tarefas contra alvo parado, harness `jogo/testes/precisao_armas.gd`, commit `573703e`) · bateria antiga de 100 partidas de 15 min (`bots_por_partida.csv`, colunas `disparos`/`acertos` que o harness já gravava) como confirmação de amostra grande · **pós-ajuste:** `relatorios/baterias/precisao_pos/bruto/` (40 partidas FFA de 5 min, commit `93fa354`, sem push) · código (`combate.gd`, `carro.gd`, `mira.gd`, `bot.gd`). Análise independente dos brutos: [`precisao_nova.py`](precisao_nova.py), [`precisao_antiga.py`](precisao_antiga.py) e [`comparar_pre_pos.py`](comparar_pre_pos.py); saídas em `precisao/*.csv`, `precisao_pos/*.csv` e `precisao_referencia_antiga.csv`.

## 1. Resposta curta

> **Atualização pós-ajuste (commit `93fa354`, seção 9):** o GODOT ENGINEER aplicou uma parte das propostas (foguete mais rápido/longo, trava mais fácil, splash de foguete e granada, mais esferas vermelhas de munição) e rodou 40 FFA de 5 min em `precisao_pos/`. Resultado comparado à linha de base: **Buggy 0 → 6 vitórias em 40 partidas (15,0%; 6/50 aparições = 12,0%; p = 0,029)**, **precisão 36,6% → 45,1% (p = 0,030; 35+ m: 21,9% → 35,7%, p = 0,0002)**, **teleguiados 21,6% → 32,6% (p = 0,009)**, **dano de arma por segundo vivo 2,20 → 3,15 (+43%; p = 0,001)**, **abates 98 → 146 (p = 0,012)**, mortes 199 → 189 (p = 0,78, sem significância). Os controles ficaram dentro do ruído (Mini Tanque 16 → 16 vitórias, Interceptador 11 → 6, p = 0,29; Razor 13 → 12; precisão e dano sem diferença significativa; a única exceção é o tempo recarregando do Mini Tanque, −1,6 pp, p = 0,038, isolada entre 84 testes). **Ainda não é o equilíbrio:** 67,4% dos foguetes continuam não teleguiados (o bot ainda atira dentro da folga sem esperar `travado`), o Buggy passa **28,6% do tempo sem munição** (+26,9% recarregando) e as 6 vitórias vieram todas de partidas em que o Buggy era pilotado por um bot **Ultra** (0/12 no Médio, 0/12 no Difícil, 0/14 no Fácil). O Mini Tanque segue o mais vencedor (16/40 = 40% das partidas). A linha de base (seções 1–8) foi mantida; a avaliação completa do pós-ajuste, com testes de significância, ressalvas e próximas alavancas, está na **seção 9**.

- **Precisão (linha de base; 40 partidas FFA de 5 min, 50 aparições por carro):** **Buggy 36,56%** (801/2.191; IC 95% bootstrap por partida 32,0–41,5%) · **Interceptador/Phantom 54,51%** (18.063/33.138; 47,8–61,1%) · **Mini Tanque 34,58% por baga** (12.207/35.296; 30,2–40,1%; cada gatilho solta 8 bagas) · **Razor 85,27%** de sopros que atingem ao menos um carro (4.926/5.777; 81,5–88,6%; chama em cone, **não comparável** com projétil). A bateria antiga (125 aparições/carro, 15 min) confirma: Buggy 40,51% [37,9–43,2%], Interceptador 54,27% [50,3–58,3%], Mini Tanque 40,12% [36,9–43,6%], Razor 82,84% [80,3–85,4%].
- **Por que o Buggy perde (0/50 vitórias na bateria nova; 0/125 na antiga):** não é uma causa única, e a precisão sozinha não explica. A ordem de evidência é: **(1) menor dano e letalidade por tempo vivo** — 2,20 de dano direto por segundo vivo contra 2,98 do Interceptador, 3,30 do Mini Tanque e 2,51 do Razor; 1,96 abates/partida contra 3,34–4,06; **(2) precisão derrubada por foguetes não teleguiados** — só 21,6% dos foguetes saem teleguiados e estes acertam ~98–100%, enquanto os não teleguiados acertam ~19–20% (no alvo parado, os 120 foguetes teleguiados — 10/10 por tarefa, 4 distâncias — respondem por todos os acertos do Buggy médio, com 0/24 não teleguiados acertando); **(3) sobrevivência** — 180 de vida é o menor HP do jogo e o Buggy morre mais (3,98 mortes/partida; vida média 70,1 s). **A munição acaba:** com 12 foguetes por vida, o Buggy passa 31,8% do tempo vivo **sem nenhuma munição** (além de 24,2% recarregando), enquanto o Interceptador fica 6,3% sem munição e o Mini Tanque 0,2%. Mobilidade não explica; o comportamento do bot com míssil (atira antes de travar) agrava a precisão.

## 2. Método, integridade e definições

- **FFA:** 40 partidas de 5 min, 5 bots, todos contra todos, níveis misturados, rotação ortogonal nível × carro; 200 bot-partidas, **50 por carro** (cada carro aparece em todas as partidas e duas vezes em 10 delas). Níveis por carro: 12–14 aparições cada. A precisão é `acertos_carro / disparos` (pooled); IC 95% por bootstrap de partidas (3.000 reamostragens; cluster = partida, não trata tiros como independentes).
- **Alvo parado:** 44 tarefas estáticas (1 atirador + 1 alvo Interceptador imóveis, sem poderes, alvo mantido vivo; 30 s por tarefa; Buggy 45 s e **3 repetições** por condição, os demais 1 repetição). Mede mira/dispersão pura, sem fuga, sem morte e sem obstáculos no caminho; não é o jogo real.
- **Contagem:** `disparos` = projéteis (Buggy: 1 foguete; Interceptador: 1 bala; Mini Tanque: 8 bagas por gatilho; Razor: 1 sopro) e `acertos_carro` = projétil que toca um veículo (Razor: sopro que atinge ≥1 carro). **Integridade conferida pela QA nos 84 JSONs:** `soma(faixas.disp) = disparos` em 244/244 linhas; `soma(faixas.acert) = acertos_carro` em 242/244 (as 2 exceções são Razor, em que 1 sopro pode contar acerto em 2 carros); 17 linhas têm saídas 1–8 tiros abaixo de `disparos` (projéteis ainda em voo no fim da partida; máximo 8, típico do último gatilho de espingarda) — sem impacto no denominador; **`dano_splash` total = 0,0** nas duas baterias.
- **Faixas de distância:** distância do atirador ao alvo escolhido pelo bot no instante do disparo (não é a distância percorrida pelo projétil). `35+` inclui os tiros sem alvo (`tiros_sem_alvo`), que são poucos: Buggy 5 (0,23%), Interceptador 56 (0,17%), Mini Tanque 0, Razor 166.
- **Aceleração:** captura headless `--fixed-fps 60`, como nas baterias anteriores; o jogo não é determinístico por semente, então A/B de ajustes devem comparar distribuições (40 partidas), não pares com a mesma semente.

## 3. Precisão

### 3.1 FFA por carro (bateria nova, 5 min; 50 aparições/carro)

| Carro (arma) | Tiros | Acertos | Precisão | IC 95% (bootstrap por partida) | Erros: chão / obstáculo / expirou / ar | Dano direto por acerto | Dano direto por segundo vivo | Dano direto por partida | Vitórias / aparições |
| --- | ---: | ---: | ---: | :---: | :---: | ---: | ---: | ---: | ---: |
| **Buggy** (míssil) | 2.191 | 801 | **36,56%** | 32,0–41,5% | 41,0% / 20,4% / 1,9% / 0% | **38,28** | **2,20** | **613,2** | **0 / 50** |
| **Interceptador** (metralha) | 33.138 | 18.063 | **54,51%** | 47,8–61,1% | 31,8% / 13,3% / 0,4% / 0% | 2,33 | 2,98 | 842,4 | 11 / 50 |
| Mini Tanque (espingarda, 8 bagas) | 35.296 | 12.207 | 34,58% (por baga) | 30,2–40,1% | 45,3% / 10,4% / 9,7% / 0% | 3,86 | 3,30 | 941,7 | 16 / 50 |
| Razor (chama, sopros) | 5.777 | 4.926 | 85,27% (só referência) | 81,5–88,6% | 0% / 0% / 0% / 14,7% (ar) | 7,18 | 2,51 | 707,9 (+221,6 de batida/dentes) | 13 / 50 |

*Razor: “acerto” é sopro que atinge ao menos um carro; não é comparável com projétil. Mini Tanque: 8 bagas por gatilho, então 34,6% por baga equivalem a ~3,2 acertos por gatilho em média. Dano direto = `dano_direto` (arma; inclui poderes de tiro, se ativos); `dano_causado` inclui batida/dentes e é mostrado na seção 4.*

### 3.2 Confirmação na bateria antiga (100 partidas de 15 min, 125 aparições/carro)

| Carro | Tiros | Acertos | Precisão | IC 95% (bootstrap por partida) |
| --- | ---: | ---: | ---: | :---: |
| Buggy | 15.319 | 6.206 | 40,51% | 37,9–43,2% |
| Interceptador | 220.553 | 119.691 | 54,27% | 50,3–58,3% |
| Mini Tanque | 235.064 | 94.299 | 40,12% (por baga) | 36,9–43,6% |
| Razor | 39.165 | 32.446 | 82,84% (sopros) | 80,3–85,4% |

A ordem é a mesma nas duas baterias; o Buggy variou de 40,5% a 36,6% (CIs se sobrepõem) e o Interceptador ficou estável (54,3% → 54,5%). Na antiga, entre os bots de nível médio+ no misto (fora o Fácil), Buggy 48,0% [46,7–49,3%] × Interceptador 55,3% [51,6–59,2%] × Mini Tanque 42,6% × Razor 88,4%.

### 3.3 Precisão por distância — FFA (distância do atirador ao alvo no disparo)

| Faixa | Buggy: tiros (share) | Buggy: acertos | Buggy: precisão [IC Wilson] | Buggy: dano/acerto | Interceptador: tiros (share) | Interceptador: acertos | Interceptador: precisão [IC Wilson] | Interceptador: dano/acerto | Mini Tanque: precisão (por baga) | Mini Tanque: dano/acerto |
| --- | ---: | ---: | :---: | ---: | ---: | ---: | :---: | ---: | ---: | ---: |
| 0–10 m | 400 (18,3%) | 203 | **50,75%** [45,9–55,6%] | 38,64 | 5.062 (15,3%) | 3.400 | **67,17%** [65,9–68,5%] | 2,49 | 40,21% | 4,15 |
| 10–20 m | 462 (21,1%) | 174 | 37,66% [33,4–42,2%] | 40,02 | 8.075 (24,4%) | 4.763 | 58,98% [57,9–60,1%] | 2,46 | 37,23% | 4,15 |
| 20–35 m | 554 (25,3%) | 254 | 45,85% [41,7–50,0%] | 38,42 | 9.630 (29,1%) | 5.530 | 57,42% [56,4–58,4%] | 2,39 | 32,29% | 3,55 |
| 35+ m* | 775 (35,4%) | 170 | **21,94%** [19,2–25,0%] | 35,87 | 10.371 (31,3%) | 4.370 | **42,14%** [41,2–43,1%] | 1,99 | 24,28% | 2,89 |

*\*A faixa 35+ inclui os tiros sem alvo (5 do Buggy, 56 do Interceptador; <0,3%). Razor não entra nesta tabela: 84,7% dos sopros a ≤10 m e “acertos” contados por carro atingido podem passar de 100% (1 sopro atinge 2 carros); os sopros a 10–20 m só acertam 3,8% (o alcance efetivo da chama é ~10–12 m).*

- O Buggy é o que **mais atira a 35+ m** (35,4% dos foguetes) e é onde ele mais erra (**21,9%** de acerto, 170 acertos em 775 tiros): 35,4% dos tiros rendem só 21,2% dos acertos. A distância média do disparo é 30,7 m e a do acerto 18,5 m.
- O Interceptador cai de 67% (≤10 m) para 42% (35+ m), mas ainda acerta o dobro do Buggy na faixa longa; o dano por acerto cai de 2,49 para 1,99 (rampa da balística: 100% até 25 m, 35% a 110 m).
- O Mini Tanque compensa a precisão por baga (40,2% a ≤10 m caindo a 24,3% em 35+ m) com 8 bagas por gatilho e dano por acerto maior (4,15 → 2,89).
- Em 10–20 m e 20–35 m o Buggy tem precisão parecida com a metralhadora (37,7%/45,9% vs 59,0%/57,4% — ainda abaixo, mas sem abismo); o buraco grande é 35+ m.

### 3.4 Precisão pura contra alvo parado (44 tarefas; sem fuga, sem morte, sem obstáculo)

| Carro / nível | 8 m (ou 5 m) | 15 m (ou 9 m) | 28 m | 45 m (ou 38 m) | Leitura |
| --- | :---: | :---: | :---: | :---: | --- |
| **Buggy médio** (3 tarefas × 12 tiros = 36 por distância) | 30/36 = 83,33% | 30/36 = 83,33% | 30/36 = 83,33% | 30/36 = 83,33% (45 m) | Igual em todas as distâncias; em cada tarefa saíram 10 teleguiados + 2 não teleguiados: os acertos coincidem com os teleguiados e os 2 não teleguiados erram (chão/obstáculo). No total: 120/120 teleguiados acertam; 0/24 não teleguiados (0/6 por distância). |
| **Buggy ultra** (36 por distância) | 33/36 = 91,67% | 33/36 = 91,67% | 32/36 = 88,89% | 31/36 = 86,11% (45 m) | 10 teleguiados por tarefa (120 no total); os acertos extras (33+33+32+31 = 129) são não teleguiados que acertaram: 9/24 = 37,5% dos não teleguiados contra 120/120 dos teleguiados (30/30 em cada distância). |
| Mini Tanque médio (por baga; 264 por distância) | 92,8% | 88,3% | 78,8% | 50,0% (38 m) | Queda forte só a 38 m; dano por acerto 4,5 → 2,89. |
| Mini Tanque ultra (320 por distância) | 97,5% | 97,5% | 85,3% | 50,6% (38 m) | Dano por acerto 4,5 → 2,89. |
| Interceptador médio (250 por distância) | 93,2% | 93,6% | 92,4% | 62,8% (45 m) | Queda a 45 m; dano por acerto 2,50 → 2,15. |
| Interceptador ultra (300 por distância) | 99,0% | 99,0% | 98,7% | 86,7% (45 m) | Dano por acerto 2,50 → 2,15. |
| Razor médio / ultra (sopros; 5 m e 9 m) | 93,6% / 98,8% | 93,6% / 98,9% | — | — | Alvo a 9 m ainda dentro do alcance; dano por acerto 9,0 a 5 m, 6,23 a 9 m. |

**O achado central do alvo parado:** o Buggy **erra principalmente com foguetes não teleguiados**. Em todas as condições, os 10 foguetes teleguiados por tarefa respondem por todos os acertos (120/120 no total, de 8 a 45 m, médio e ultra) e os erros coincidem com os 2 foguetes não teleguiados de cada tarefa: no médio, **0/24 não teleguiados acertam** (0/6 por distância; todos os 39 erros são não teleguiados) e, no ultra, **9/24 = 37,5%** dos não teleguiados acertam (3/6 a 8 m, 3/6 a 15 m, 2/6 a 28 m, 1/6 a 45 m) — o bot Ultra tem erro de mira menor (0,4° vs 3,5° do Médio), então até o foguete sem trava acerta mais. O bruto não marca quais acertos vieram de teleguiados, então a separação é uma inferência forte: no médio, acertos = 30 = teleguiados em todas as distâncias e todos os erros são não teleguiados. A mesma conta no FFA: 473 foguetes teleguiados (21,6% de 2.191) e 801 acertos; **se todos os teleguiados acertassem, sobram 328 acertos para os 1.718 não teleguiados = 19,1%** (limite inferior; se algum guiado erra em movimento, o acerto dos não teleguiados sobe). No FFA, 48 das 50 linhas do Buggy têm acertos ≥ teleguiados; 2 têm acertos < teleguiados (déficit somado de 11 foguetes — alvo que morreu/fugiu antes do impacto ou guiado que errou), então os teleguiados acertam ~98–100% também em movimento. Em resumo: o foguete guiado é quase certeiro; o não teleguiado acerta pouco e é a maioria (78,4%) dos disparos do Buggy no FFA.

## 4. Dano, uptime e sobrevivência (FFA, por carro, 50 aparições)

| Carro | Dano direto por acerto | Dano direto por s vivo (fora recarga) | Dano direto por partida (5 min) | Dano causado total (inclui batida) | Abates / partida | Mortes / partida | Vida média (cada vida) | Tempo até a 1ª morte | Vida no papel | Tempo recarregando (% vivo) | Tempo SEM munição (% vivo) | Tiros por min vivo | Intervalo médio entre gatilhos | % teleguiados |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **38,28** | **2,20** (2,90) | **613,2** | 672,1 | **1,96** | **3,98** | **70,1 s** | **64,8 s** | **180** | **24,2%** | **31,8%** | **9,4** | 3,02 s | 21,6% |
| Mini Tanque | 3,86 | 3,30 (3,69) | 941,7 | 1.012,8 | 4,06 | 2,54 | 84,2 s | 91,6 s | 300 | 10,3% | 0,2% | 148,6 | 2,47 s | 0% |
| Interceptador | 2,33 | 2,98 (3,36) | 842,4 | 883,3 | 3,34 | 3,34 | 78,3 s | 69,4 s | 250 | 11,5% | 6,3% | 140,6 | 0,34 s | 0% |
| Razor | 7,18 | 2,51 (2,56) | 707,9 | 930,3 | 3,80 | 3,30 | 81,3 s | 61,6 s | 190 | 1,9% | 0,0% | 24,6 | 0,83 s | 0% |

*“Dano direto por s vivo” = dano da arma dividido pelo tempo vivo (inclui recarregar, mirar e procurar alvo); entre parênteses, dividido pelo tempo vivo menos o tempo recarregando. “Sem munição” = tempo vivo com pente vazio e reserva zerada. HP no papel = `MODELOS[].vida` em `carro.gd`; não há escudo passivo por carro (escudo/reforço vêm de esferas de poder).*

- **Volume x dano por acerto:** o foguete tem o maior dano por acerto entre os projéteis (38,3; nominal 42) e ainda assim o **menor dano por partida e por segundo** — porque atira 9,4 vezes por minuto (contra 140,6 balas/min do Interceptador e 148,6 bagas/min do Mini Tanque). O dano por gatilho do Buggy é alto, mas o **tempo com a arma utilizável** é baixo.
- **Uptime do Buggy:** 24,2% do tempo vivo recarregando (2 tubos de 1 foguete, recarga 3,2 s por tubo; 12 foguetes por vida) + 31,8% do tempo vivo **completamente sem munição** (depois de gastar os 12, fica desarmado até renascer) = ~56% do tempo vivo sem poder atirar. Os 3,2 s de recarga do Buggy são iguais aos do Mini Tanque; o problema é o volume por pente (2 foguetes contra 32 bagas contra 50 balas) e a reserva curta (5 por tubo), não a recarga em si.
- **Por nível (FFA):** a precisão do Buggy sobe com o nível — Fácil 17,5% (sem trava; 0% teleguiado), Médio 40,9% (33,9% teleguiados), Difícil 43,4% (28,2%), Ultra 54,8% (31,2%) — mas ele vence **0 aparições em todos os níveis**: Fácil 0/14, Médio 0/12, Difícil 0/12, Ultra 0/12. Na mesma bateria, Mini Tanque vence 1/12 no Fácil, 2/14 no Médio, 4/12 no Difícil e **9/12 no Ultra**; Interceptador 0/12, 1/12, 4/14, 6/12; Razor 0/12, 3/12, 4/12, 6/14. Não é azar de nível nem “o Buggy só caiu com bots ruins” — o carro perde com todos os níveis, inclusive com bot Ultra (0/12) e no lobby só de Ultra da bateria antiga (0/25).
- **Mortes:** o Buggy morreu 199 vezes em 50 aparições (o que mais morreu); causa por arma: **chumbo 65** (Mini Tanque), **chama 64** (Razor), metralha 44, dentes 13, míssil 9, batida 4. Ou seja, ele é presa principalmente das armas de volume/curta distância, coerente com o menor HP. O dano recebido por partida do Buggy é até menor em termos absolutos (806,6 vs 950–990) porque o pool de 180 de vida acaba antes; por segundo vivo ele leva 2,89/s contra 2,66/s do Razor, 3,36/s do Interceptador e 3,48/s do Mini Tanque.
- **Dano de explosão/splash:** **zero** nas duas baterias e no código. Em `combate.gd:330-333`, o foguete que toca um veículo chama `causar(...)` uma única vez, com dano direto cheio (42, sem queda por distância); `foguete_acertou()`/`ImpactoFoguete` são só som, tremor de câmera e VFX; a explosão de um carro destruído (`combate.explodir`) também é visual. Não existe dano em área para o míssil hoje (só a granada, via poderes, tem AoE).

## 5. Hipóteses ranqueadas — por que o Buggy perde

| # | Hipótese | Evidência a favor | Evidência contra / limites | Veredito |
| --- | --- | --- | --- | --- |
| **1** | **Dano/volume de fogo baixos** (DPS e letalidade insuficientes) | Dano direto/s vivo 2,20 (último; Interceptador 2,98, Razor 2,51, Mini Tanque 3,30); dano direto/partida 613 (vs 708–942); abates/partida 1,96 (vs 3,34–4,06); só 9,4 foguetes/min vivo; 0/50 vitórias; dano por acerto alto (38,3) não compensa | O dano por acerto é o maior entre os projéteis; não é “arma fraca por tiro”, é pouco tiro chegando por minuto | **Confirmada — causa principal** |
| **2** | **Precisão: a maioria dos foguetes sai não teleguiada e erra** (foguete lento + regra de tiro do bot) | FFA 36,56% vs Interceptador 54,51%; 78,4% dos foguetes não teleguiados com ~19,1% de acerto implícito (limite inferior) vs ~98–100% dos teleguiados; 35+ m: só 21,94% de acerto com 35,4% dos tiros; alvo parado: Buggy médio 30/36 em todas as distâncias — os 2 foguetes não teleguiados iniciais de cada tarefa respondem por todos os erros (0/24 não teleguiados no total; 120/120 teleguiados acertam); no ultra, não teleguiados 9/24 = 37,5% contra 120/120 teleguiados; bot atira com `folga` de 4–9° sem esperar `travado` (trava exige 0,8 s a ≤3,5°; velocidade do foguete 55 m/s = 0,55 s a 30 m) | No Médio o Buggy acerta **mais** que o Interceptador (40,9% vs 37,4%) e mesmo assim vence 0/12 no nível; precisão isolada não explica o 0 de vitórias; a separação acerto-por-guiado é inferência (48/50 linhas com acertos ≥ teleguiados), não contagem direta | **Confirmada como agravante forte** (mecanismo direto dos erros a 35+ m e da precisão média) |
| **3** | **Vida/sobrevivência baixas** | HP 180 é o menor (Razor 190, Interceptador 250, Mini Tanque 300); mais mortes (3,98/partida), menor vida média (70,1 s) e 1ª morte mais cedo (64,8 s); mortes por chumbo 65 e chama 64 (armas de volume/curta distância) | Dano recebido por segundo vivo é intermediário (2,89/s vs 2,66–3,48/s); o Razor tem 190 de HP e vence 13/50, então HP baixo sozinho não condena | **Confirmada como agravante** |
| **4** | **Recarga/munição (uptime)** | 24,2% do tempo vivo recarregando + **31,8% sem nenhuma munição** = ~56% do tempo sem poder atirar; 12 foguetes por vida; 9,4 tiros/min; recarga 3,2 s | A recarga do Buggy (3,2 s) é igual à do Mini Tanque (3,2 s) e próxima do Interceptador (3,0 s); o problema é o volume por pente (2 foguetes vs 32 bagas vs 50 balas) e a reserva (5 por tubo vs 40/300) | **Confirmada como mecanismo do baixo DPS** |
| **5** | **Mobilidade** | — | Buggy tem velocidade/aceleração/giro intermediários (0,98 / 1,0 / 1,0 contra 1,04 / 0,85 / 0,9 do Interceptador; 1,1 / 1,35 / 1,15 do Razor; 0,9 / 0,55 / 0,95 do Mini Tanque); percorre 11,7 km no misto antigo, similar ao Mini Tanque (11,8 km); o Mini Tanque é o mais lento e vence mais (16/50; 68/125 na antiga) | **Descartada como causa principal** |
| **6** | **Comportamento do bot (além da trava)** | O bot atira o míssil dentro da `folga` de 4–9° (não espera `travado`); o Fácil nunca trava (`trava=-1`, 17,5% de acerto, 0% teleguiado); em `bot.gd` o `travado` do míssil não é limitado por `n.trava` (o `_presa` só entra na dispersão); 35,4% dos foguetes saem a 35+ m com só 21,9% de acerto | No Médio, o Buggy com bot Médio acerta mais que o Interceptador com bot Médio (40,9% vs 37,4%); a dispersão do bot quando `_presa` é menor para o Buggy (1,2° vs 3,2° solta); o bot não é “ruim” em geral: a regra de tiro com míssil é desfavorável | **Parcial — a regra de fogo do míssil é parte do problema, não o bot inteiro** |

**Leitura de conjunto:** o Buggy perde porque é o carro com **menos disparos úteis por minuto** (poucos foguetes, 1/3 do tempo sem munição, recarga longa por volume) **e** a maioria desses poucos foguetes sai **não teleguiada**, acertando ~1 em 5; quando acerta, o dano é bom (38,3) mas não o bastante para compensar o volume — e ele tem o menor HP, morrendo mais e tendo menos tempo de jogo. Os quatro fatores se multiplicam; nenhum sozinho explica tudo.

## 6. Propostas de ajuste (números a testar em A/B; nada foi aplicado)

**Metas sugeridas para considerar o Buggy saudável na bateria de 40×5 min (mesma metodologia):** precisão FFA ≥ ~50%; dano direto por s vivo ≥ 3,0 (hoje 2,20); abates/partida ≥ ~3,2; mortes/partida ≤ ~3,3 (hoje 3,98); tempo sem munição < 5% (hoje 31,8%); vitórias ≥ 5/50 (10%) como primeiro passo e ~10/50 (20%, a taxa esperada de um carro equilibrado com 4 carros em 5 vagas) como meta final. Testar uma mudança por vez e depois a combinação; cada rodada de 40 partidas leva ~12 min nas condições atuais.

| Prioridade | Proposta (valores concretos) | Onde | Efeito esperado / como medir |
| ---: | --- | --- | --- |
| **1** | **Munição e recarga:** reserva por tubo **5 → 12** (foguetes por vida 12 → 26) e recarga **3,2 s → 2,4 s** | `carro.gd` MODELOS Buggy (`reserva`, `recarga`) | Tempo sem munição 31,8% → <5%; recarga 24,2% → ~16%; com o mesmo ritmo de tiro, +~30–50% de foguetes por vida; dano direto/s 2,20 → ~2,8–3,0 |
| **2** | **Foguete mais rápido e trava mais fácil:** velocidade **55 → 85 m/s** (tempo de voo a 30 m cai de 0,55 para 0,35 s; a 45 m, de 0,82 para 0,53 s); `TEMPO_TRAVA` **0,8 → 0,35 s** e tolerância de alinhamento da trava **3,5° → 5,5°**; no bot, com arma `missil`, atirar só com `travado != null` quando a distância for > 12 m (foguete não teleguiado só a ≤12 m) | `carro.gd` (`tiro_vel`), `mira.gd` (`TEMPO_TRAVA`), `bot.gd` (`_atirar` / trava) | % teleguiados 21,6% → ≥70–80%; precisão FFA 36,6% → ~50–60% (teto: alvo parado guiado ≈ 100%); atenção: esperar a trava reduz o número de foguetes/min — por isso combinar com a proposta 1 e medir os dois juntos |
| **3** | **Dano em área do foguete (hoje zero):** no impacto, além dos 42 de dano direto, aplicar dano em área num raio de **4,0 m**: **21** (50% do direto) no centro caindo linearmente até **6,3** (15%) na borda, só em carros com linha de visão do ponto de impacto (sem atravessar parede); registrar como `dano_splash` | `combate.gd` (impacto do míssil) | Compensa o erro de pouco, que hoje vira zero dano (o foguete é o único projétil único; o Mini Tanque tem 8 bagas, o Interceptador ~9 tiros/s, o Razor um cone). Medir dano_splash, dano/partida e vitórias; alternativa mais simples, se não quiser AoE: dano direto **42 → 60** (+43%), que elevaria o DPS de 2,20 para ~3,15 mantidos precisão e cadência |
| **4** | **Vida:** **180 → 240** (fica entre o Razor, 190, e o Interceptador, 250; Mini Tanque 300) | `carro.gd` MODELOS Buggy (`vida`) | Mortes/partida 3,98 → ~3,2–3,4; vida média 70,1 s → ~80 s; ~15–20% mais tempo de uptime por vida; testar isolado para medir a taxa de vitória |
| — | **Não mexer em mobilidade** (já é intermediária; sem sinal de gargalo) | — | — |
| — | **Evitar** que o Buggy continue com 31,8% do tempo sem munição em qualquer combinação; se a proposta 2 sozinha reduzir muito os tiros/min, a 1 é obrigatória junto | — | Métrica de porta: `tempo_sem_municao_pct_vivo < 5%` |

**Sequência de teste sugerida:** (a) 1+2 sozinhos e combinados; (b) adicionar 4; (c) só então 3 (área) se o Buggy ainda ficar abaixo de ~15–20% de vitórias; (d) rodar a bateria antiga de 15 min ou a de 5 min com as mesmas 40 sementes quantas vezes forem necessárias para IC aceitável — lembrar que o jogo não é determinístico por semente, então comparar distribuições, não pares. **Critério de sucesso mínimo:** Buggy sai de 0/50 para ≥5/50 com dano direto/s ≥ 3,0 e precisão ≥ 50%, sem ultrapassar o Mini Tanque (16/50 nesta bateria; 68/125 na antiga).** Esses números são pontos de partida para A/B, não uma recomendação de balanceamento final — precisam de aprovação do GAME DESIGNER e de novo teste depois de aplicados.

## 7. Ressalvas e o que não foi verificado

- **Bots não são humanos.** A precisão medida é a dos bots com a mesma dispersão e armas do jogo, mas mira por software: `_erro` por nível, `_ponto` com antecedência e atraso, `folga` de disparo e regra de trava próprias. Jogadores humanos têm outra precisão (mouse/toque, mira assistida `sob_mira`, travamento manual segurando “mirar”, controle de recuo); os números de precisão absolutos **não** se transferem para pessoas. A ordem entre Buggy e Interceptador e os mecanismos (foguete lento, 1 projétil por tiro, sem AoE, pouca munição, HP baixo) devem se manter, mas a magnitude pode mudar.
- **Sem iPhone.** Nada foi testado em aparelho real; execução headless no PC. Não há dado de desempenho nem de jogabilidade em toque.
- **Amostra:** FFA 40 partidas × 5 min (50 aparições/carro; IC de precisão por bootstrap de partidas ~±4–7 pp). O alvo parado tem só 3 tarefas (36 tiros) por condição do Buggy e **1 tarefa** por condição dos demais carros (Mini Tanque 264/320 bagas, Interceptador 250/300 balas, Razor 140/173 sopros) — os números do alvo parado são descritivos e os ICs das células não-Buggy não foram usados para inferência; a coincidência exata dos 30/36 do Buggy médio em todas as distâncias foi conferida nos 12 JSONs (as faixas de distância realmente mudam: 8/15/28/45 m), não é cache duplicado.
- **O que o bruto não permite medir:** acertos separados por “teleguiado × não teleguiado” (a decomposição é inferida como descrito); distância percorrida pelo projétil (a faixa é a distância ao alvo no disparo); dano por tipo de poder individual (o JSONL não traz o tipo de poder; `dano_direto` inclui poderes de tiro se ativos). O `dano_splash` do harness é 0 por construção (não há AoE no código).
- **Aceleração e autoria:** a QA apenas retomou o comando do harness após o runner destacado do engenheiro morrer duas vezes (status `RUNNING` sem processo; 0 JSONs) e gravou 84/84 em 687,5 s (PAR=10) com log em `precisao/precisao_qa.log`; nenhum script do jogo ou do harness foi alterado pela QA. O jogo não é determinístico por semente (achado anterior), então testes A/B devem comparar distribuições.
- **Artefatos:** todos em `relatorios/baterias/precisao/` (bruto + CSV/JSON do harness + CSV/JSON da análise da QA + `precisao_analise_console.log`) e em `relatorios/baterias/` (`precisao_referencia_antiga.csv`, `precisao_nova.py`, `precisao_antiga.py`, `PRECISAO.md`). Rascunhos de validação do analisador ficaram em `%TEMP%/opencode/qa_parcial_prec/`.

## 8. Arquivos

| Arquivo | Conteúdo |
|---|---|
| `PRECISAO.md` | este relatório |
| `precisao/precisao_ffa_por_carro.csv` | FFA por carro (recorte todas e por nível): tiros, acertos, precisão + ICs, erros, dano, uptime, teleguiados, abates/mortes, vitórias |
| `precisao/precisao_ffa_faixas.csv` | FFA por carro × faixa (0-10/10-20/20-35/35+): tiros, acertos, precisão, share, dano por acerto + `sem_alvo` |
| `precisao/precisao_estatica.csv` | alvo parado: carro × nível × distância (tiros, acertos, precisão, dano, recarga, teleguiados, erros) |
| `precisao/precisao_mortes_ffa.csv` | quem mata cada carro (por arma e por carro agressor) |
| `precisao/precisao_resumo.json` | agregados da análise independente + integridade |
| `precisao/bots_precisao.csv`, `precisao/estatico_precisao.csv`, `precisao/resumo_precisao.json`, `precisao/partidas_precisao.jsonl` | exportações do harness do engenheiro (preservadas; a QA recalcula tudo dos 84 JSONs de `precisao/bruto/`) |
| `precisao/precisao_qa.log` | log da rodada: `CONCLUIDO ok=84/84 wall=687.5s` |
| `precisao_nova.py` → `precisao_analise_console.log` | análise independente da bateria nova (valida invariantes, agrega, bootstrap) |
| `precisao_antiga.py` → `precisao_referencia_antiga.csv` | precisão/eficácia por carro e carro × nível na bateria antiga de 100 partidas (15 min) |
| `precisao_referencia_antiga.csv` | IC de Wilson e bootstrap por partida, dano por acerto/minuto, uptime, abates/mortes, vitórias — base da seção 3.2 |
| `jogo/testes/precisao_armas.gd` / `.py` | instrumentação e runner do engenheiro (commit `573703e`; não alterados pela QA; a versão do commit `93fa354` passa a registrar `dano_splash`) |

## 9. Atualização pós-ajuste (commit `93fa354`): avaliação comparativa

As seções 1–8 descrevem a **linha de base** (commit `573703e`). Esta seção cobre o que o GODOT ENGINEER implementou depois, a bateria comparativa em `precisao_pos/` e o veredito da QA. Nenhum arquivo do jogo foi alterado pela QA.

### 9.1 O que foi implementado (commit `93fa354`, sem push)

Ajustes alinhados a `proposta_vfx/BALANCEAMENTO_BUGGY.md` (constantes ajustáveis no código):
- **Foguete do Buggy:** velocidade 55 → **80 m/s**; alcance de tiro/trava 70 → **105 m** (queda sem trava começa a 105 m, chão a 170 m; teto de 130 m com Tiro aprimorado/Sobrecarga); dispersão 3,2°/1,2°/1,0 → **2,4°/0,8°/0,7** (solta/travada/balanço); `TEMPO_TRAVA` 0,8 → **0,5 s** para o jogador; cone de trava 3,5° → **5,0°** (toque 8°); tolerância de **0,35 s** ao sair do cone; guiagem com giro máximo de **3,2 rad/s** (~183°/s), 0,12 s reto na saída, perda de trava se o alvo sair do cone de 80° ou ficar sem linha de visão por > 0,5 s; dano direto continua **42**.
- **Trava do bot:** por nível — Médio 0,8 s / cone 4° / tolerância 0,25 s; Difícil 0,5 s / 5° / 0,35 s; Ultra 0,35 s / 5° / 0,5 s; Fácil nunca trava. Distância preferida do míssil 30 → **40 m**. O bot **continua atirando dentro da `folga` de 4–9° sem exigir `travado`**.
- **Splash (novo, para todos):** o alvo do acerto direto leva 100% e não leva splash; os demais carros vivos com lataria dentro do raio levam dano pela curva 100% no núcleo (25% do raio) → 70% na borda, com linha de visão e sem autodano. Foguete: raio **2,5 m** (até a lataria), base 42. Granada: base **75 → 60**, raio **6,0 m** até a lataria (antes 7,5 m do centro, ~12–16 na borda), centro 60 → borda 42.
- **Munição extra:** esferas vermelhas **6 → 8** de 25 (recoloridas duas); sorteio da vermelha **50%** munição extra / 18% recarga rápida / 17% tiro aprimorado / 15% granadas; com munição ≤ 40% do total (piedade), munição extra sobe para **85%**; esfera vermelha volta em **15 s** (as demais 25 s); o bot passou a usar o poder de munição extra quando a munição está ≤ 40%.
- **Não implementado** do que a QA havia proposto: reserva por tubo continua **5** (12 foguetes/vida), recarga continua **3,2 s**, HP continua **180**, e "só atirar travado acima de 12 m" ficou de fora.

### 9.2 Bateria comparativa e método

- **Pós-ajuste:** 40 partidas FFA de 5 min, mesmo plano de níveis/carros e mesmas sementes da linha de base, em `precisao_pos/bruto/` (40 JSONs, 200 bot-partidas, 50 aparições/carro); rodada pelo engenheiro em 646,9 s (0 erros). **Não houve rodada estática no pós-ajuste.**
- **Conferência independente** (`precisao_nova.py` e `comparar_pre_pos.py`, lendo os brutos): integridade OK — `faixas.disp = disparos` em 200/200 linhas; `faixas.acert = acertos_carro` em 198/200 (+2 chama multi-alvo); 10 linhas com 1–8 tiros sem desfecho (em voo no fim); `dano_splash` total **2.641,0** = 1.958,9 Buggy + 309,9 Mini Tanque + 49,4 Interceptador + 322,8 Razor; `dano_causado ≈ dano_direto + dano_splash + dano_batida` (diferença ≤ 0,9 por aparição). Os agregados da QA batem com o `resumo_precisao.json` do engenheiro.
- **Estatística:** cada métrica por carro é agregada **por partida** (um carro pode aparecer 2× na mesma partida); a comparação é um teste de permutação bicaudal entre as 80 partidas (40 base × 40 pós, 5.000 permutações) e IC 95% por bootstrap independente (3.000 reamostragens por grupo). As sementes são as mesmas, mas o jogo não é determinístico por semente, então valem como **duas amostras independentes de 40 partidas**. "DPS de arma" = (`dano_direto` + `dano_splash`) / tempo vivo, para base e pós (na base splash = 0). Com n = 40, os ICs de taxa de vitória são largos (±10–15 pp) e os p-values das métricas de dano/precisão refletem a variância entre partidas.

### 9.3 Resultado

**Vitórias e precisão (base → pós):**

| Carro | Vitórias base (/40 partidas; /50 aparições) | Vitórias pós (/40; /50 aparições) | p (permutação) | Precisão base [IC boot] | Precisão pós [IC boot] | Dif. pp [IC 95%] | p |
| --- | :---: | :---: | ---: | :---: | :---: | :---: | ---: |
| **Buggy** | 0 (0,0%; 0,0%) | **6 (15,0%; 12,0%)** | **0,029** | 36,56% [32,0–41,5%] | **45,09%** [39,6–51,0%] | **+8,53** [+1,29; +15,56] | **0,030** |
| Mini Tanque | 16 (40,0%; 32,0%) | 16 (40,0%; 32,0%) | 1,000 | 34,59% [30,2–40,1%] | 35,24% [30,5–40,5%] | +0,66 [−6,49; +7,09] | 0,85 |
| Interceptador | 11 (27,5%; 22,0%) | 6 (15,0%; 12,0%) | 0,286 | 54,51% [47,8–61,1%] | 51,53% [46,5–57,0%] | −2,98 [−11,12; +5,24] | 0,48 |
| Razor | 13 (32,5%; 26,0%) | 12 (30,0%; 24,0%) | 1,000 | 85,27% [81,5–88,6%] | 85,99% [82,1–89,5%] | +0,72 [−4,18; +5,92] | 0,79 |

*IC de Wilson das vitórias pós: Buggy 7–29%; Mini Tanque 26–55%; Interceptador 7–29%; Razor 18–45%. Participação justa com 4 carros e 5 vagas (cada carro ocupa 25% das vagas): ~10 vitórias em 40 partidas (25% das partidas; 20% das aparições de cada carro).*

**Dano, uptime e sobrevivência (base → pós):**

| Métrica | Buggy | Mini Tanque | Interceptador | Razor |
| --- | --- | --- | --- | --- |
| Teleguiados (% dos tiros) | 21,59% → **32,55%** (p=0,009) | 0 → 0 | 0 → 0 | 0 → 0 |
| Dano direto por aparição-partida | 613,2 → **842,3** (+37,4%; p=0,0004) | 941,7 → 856,5 (p≈0,34) | 842,4 → 812,0 (p≈0,70) | 707,9 → 713,3 (p≈0,94) |
| Dano de splash por aparição-partida | 0 → **39,2** (total 1.958,9) | 0 → 6,2 | 0 → 1,0 | 0 → 6,5 |
| Dano de arma por aparição-partida | 613,2 → **881,5** (+43,7%; p=0,0004) | 941,7 → 862,7 | 842,4 → 813,0 | 707,9 → 719,8 |
| Dano causado total (inclui batida) | 672,1 → **935,9** (p=0,001) | 1.012,8 → 923,9 | 883,3 → 847,5 | 930,3 → 925,7 |
| DPS de arma (dano/s vivo) | 2,20 → **3,15** (p=0,0014) | 3,31 → 3,04 (p=0,39) | 2,98 → 2,89 (p=0,81) | 2,51 → 2,56 (p=0,88) |
| Abates (total em 40 partidas) | 98 → **146** (p=0,012) | 203 → 195 (p=0,75) | 167 → 140 (p=0,21) | 190 → 189 (p=1,00) |
| Mortes (total em 40 partidas) | 199 → 189 (p=0,78) | 127 → 133 (p=0,84) | 167 → 179 (p=0,67) | 165 → 169 (p=0,91) |
| Vida média por vida | 70,1 → 62,6 s (p=0,37) | 84,2 → 80,0 s | 78,3 → 76,8 s | 81,3 → 76,5 s |
| Tempo sem munição (% do vivo) | **31,8% → 28,6%** (p=0,48) | 0,18% → 0,00% | 6,27% → 2,90% (p=0,11) | 0 → 0 |
| Tempo recarregando (% do vivo) | 24,2% → 26,9% (p=0,16) | 10,31% → 8,67% (p=0,038) | 11,46% → 11,56% (p=0,93) | 1,94% → 1,72% |
| Tiros por minuto vivo | 9,42 → 10,45 (p=0,15) | 148,6 → 132,8 (p=0,14) | 140,6 → 144,6 (p=0,74) | 24,6 → 24,4 (p=0,96) |
| Projéteis expirados (total) | 41 → **5** (p=0,0002) | 3.424 → 3.321 | 128 → 166 | 0 → 0 |

*p-values de permutação bicaudal por partida; em "dano direto/splash/arma por aparição-partida" os valores são médias por aparição (50 por carro) para manter a mesma leitura das seções anteriores. O dano de arma do Buggy nas 40 partidas totais passou de 30.662 para 44.074 (+43,7%).*

**Precisão por distância — base → pós (dif. em pp e p):**

| Faixa | Buggy | Mini Tanque (por baga) | Interceptador |
| --- | --- | --- | --- |
| 0–10 m | 50,8% → 55,6% (+4,8; p=0,48) | 40,2% → 40,3% (+0,1; p=0,98) | 67,2% → 68,7% (+1,5; p=0,77) |
| 10–20 m | 37,7% → 44,4% (+6,7; p=0,39) | 37,2% → 42,1% (+4,8; p=0,40) | 59,0% → 56,5% (−2,5; p=0,71) |
| 20–35 m | 45,8% → **58,4%** (+12,5; p=0,034) | 32,3% → 30,8% (−1,5; p=0,73) | 57,4% → 54,0% (−3,5; p=0,56) |
| 35+ m | 21,9% → **35,7%** (+13,7; p=0,0002) | 24,3% → 23,9% (−0,3; p=0,90) | 42,1% → 38,8% (−3,4; p=0,38) |

- O Buggy passou a atirar de mais longe (distância média do disparo 30,7 → **37,8 m**; do acerto 18,5 → 26,0 m; a faixa 35+ subiu de 35,4% para **46,8%** dos tiros) e, mesmo assim, acertou mais em todas as faixas — o ganho significativo está em 20–35 m e 35+ m. Erros do Buggy (em % dos tiros): chão 41,0% → 34,9% (898 → 848 tiros), obstáculo 20,4% → 19,8% (446 → 481), expirado 1,9% → 0,2% (41 → 5), isca 0,05% → 0,04%, sem alvo 0,23% → 0,04% (5 → 1 tiro).
- **De onde veio o ganho de precisão:** o volume de foguetes subiu pouco (+11%: 2.191 → 2.433 tiros em 50 aparições; p=0,32) e os não teleguiados continuam acertando ~19% (cálculo implícito: se os 792 teleguiados acertam, sobram 305 acertos para 1.641 não teleguiados = 18,6%; corrigindo o déficit de 9 foguetes em 2 linhas, 19,1% — igual à base, 19,1–19,8%). O que subiu foi a **fração de teleguiados: 473 → 792 foguetes (+68%; 21,6% → 32,6%)**. Ou seja, o ajuste de trava/velocidade/alcance fez mais foguetes saírem guiados, e são eles que acertam (~98–100%). **Ainda são 67,4% de foguetes não teleguiados** (por nível: Fácil 0%; Médio 39,0%; Difícil 40,7%; Ultra 55,0%).
- **Splash:** contribuição real, mas minoritária no Buggy — 1.958,9 de dano de splash em 50 aparições = 39,2 por aparição-partida, **4,4% do dano de arma do Buggy**; do ganho total de dano de arma (+13.412 nas 40 partidas), 85,4% vieram do dano direto e 14,6% do splash. Nos controles o splash veio de granadas e ficou pequeno (6,2 Mini Tanque, 1,0 Interceptador, 6,5 Razor por aparição-partida) e as mortes por granada seguem em **1** nas duas baterias — sem sinal de granada dominante.
- **O que não melhorou (estatisticamente ou numericamente):** tempo sem munição 31,8% → 28,6% (p=0,48; ainda **28,6%** do tempo vivo desarmado), tempo recarregando 24,2% → 26,9% (p=0,16), tiros/min 9,4 → 10,5 (p=0,15), mortes 199 → 189 (p=0,78), vida média 70,1 → 62,6 s (p=0,37; numericamente pior) e HP 180 inalterado. O Buggy continua o carro que morre mais (189 mortes; 3,78 por aparição contra 2,66 do Mini Tanque, 3,58 do Interceptador e 3,38 do Razor) e o mais frágil.

**Vitórias pós-ajuste por carro × nível do bot (partidas ganhas / aparições):**

| Nível | Buggy | Mini Tanque | Interceptador | Razor |
| --- | :---: | :---: | :---: | :---: |
| Fácil | 0/14 | 0/12 | 0/12 | 0/12 |
| Médio | 0/12 | 4/14 | 0/12 | 4/12 |
| Difícil | 0/12 | 5/12 | 3/14 | 4/12 |
| Ultra | **6/12** | 7/12 | 3/12 | 4/14 |

- As **6 vitórias do Buggy vieram todas de partidas em que o Buggy era pilotado por um bot Ultra** (6 de 12; com bot Médio, 0/12; Difícil, 0/12; Fácil, 0/14). Em partidas com bot Ultra no Buggy, ele agora compete de perto com o Mini Tanque (6 vs 7 de 12 aparições), mas os bots de nível menor ainda não convertem a melhoria em vitórias. Com células de 12–14 partidas isso é um indício, não prova; a próxima bateria deve confirmar.
- Precisão do Buggy por nível pós (base): Fácil 19,3% (17,5%), Médio 44,6% (40,9%), Difícil 55,2% (43,4%), Ultra 65,0% (54,8%).

### 9.4 Veredito e próximas alavancas

**Veredito:** o ajuste **funcionou como primeiro passo, com efeito estatisticamente detectável e sem regressão clara nos controles**, mas **não fecha o balanceamento**. Das metas da seção 6: "precisão ≥ 50%" — quase (45,1%); "dano direto/s vivo ≥ 3,0" — atingido (DPS de arma 3,15; só de dano direto ~3,01 contra 2,20 na base); "vitórias ≥ 5/50 aparições (10%)" — atingido (6/50 = 12%); "~10/50 (20%) como meta final" — **não atingido** (6/50), e o Mini Tanque continua com 16/40 partidas (40% contra 25% de participação justa). As metas "sem munição < 5%" (28,6%) e "mortes por aparição-partida ≤ 3,3" (3,78) também não foram atingidas — aliás, as alavancas correspondentes (reserva/recarga e HP) não foram implementadas nesta rodada.

**Alavancas recomendadas para a próxima rodada (em ordem):**
1. **Fazer o bot de míssil só atirar quando `travado != null` acima de 12 m** (ou aproximar a `folga` de disparo do míssil do cone de trava) — 67,4% dos foguetes ainda saem não teleguiados; os teleguiados acertam ~98–100% e os não teleguiados ~19%. Com a trava atual (0,35–0,8 s por nível, cone 4–5°, tolerância até 0,5 s), subir a fatia de guiados para ~70–80% deveria levar a precisão de 45% para ~55–60% (estimativa, não medida); esperar a trava reduz o número de foguetes/min, então **testar junto com a alavanca 2** e medir precisão × tiros/min × DPS.
2. **Reserva de munição 5 → 7 ou 8 por tubo** (12 → 16–20 foguetes por vida) e/ou **recarga 3,2 → 2,6–2,8 s**. Sem munição continua em 28,6% do tempo vivo + 26,9% recarregando ≈ **55,5% do tempo sem poder atirar**. O engenheiro indicou a mesma alavanca (reserva 5→7 ou 8); o ganho de precisão não reduziu o consumo por minuto (tiros/min 9,4 → 10,5), então a reserva curta continua limitando o DPS.
3. **HP 180 → 220–240**, se após 1+2 o Buggy seguir morrendo mais e com vida média menor (nesta rodada a mudança de mortes não foi significativa e a vida média ficou numericamente pior, 70,1 → 62,6 s).
4. **Testar de verdade a busca de esfera vermelha pelos bots:** no harness `precisao_armas.gd`, `main` é adicionado a `root` sem definir `current_scene`, então `get_tree().current_scene` é nulo e o ramo `BOTS_BUSCAM_MUNICAO` de `bot.gd` **não foi exercitado** na bateria (sonda da QA em `precisao_pos/bot_sonda_current_scene.gd/.txt`: `current_scene == null`). O −3,2 pp de tempo sem munição veio só das esferas vermelhas mais frequentes/mais chances e do uso mais cedo de `municao_extra` (que roda via `_bot_decide`), não da busca. No jogo real (cena principal carregada pelo engine) o ramo tende a rodar; validar em jogo/harness com `current_scene = main` e medir se reduz o tempo sem munição sem fazer os bots abandonarem lutas.
5. **Repetir a medição com mais partidas** (ex.: 80–100 partidas, e uma bateria de 15 min) antes de declarar equilíbrio: com 40, o IC da taxa de vitória do Buggy vai de 7% a 29%, o do Mini Tanque de 26% a 55%, e o "Interceptador 11 → 6" não é significativo (p=0,29). O Mini Tanque segue o próximo alvo de balanceamento (40% das partidas; 16/40), mas não há evidência nesta amostra de que o ajuste do Buggy o tenha prejudicado além do ruído.

### 9.5 Ressalvas do pós-ajuste

- **Sem rodada estática e sem bateria longa no pós:** a comparação é 40 FFA × 5 min em cada lado, não pareada por semente (o jogo não é determinístico; as mesmas sementes produzem partidas independentes). O IC de vitórias por carro é largo; os efeitos de precisão/dano são mais bem sustentados (p ≤ 0,03 em vários), mas ainda vêm de 80 partidas no total.
- **Bots não são humanos; sem iPhone.** O ajuste foi medido só com bots headless. A velocidade maior do foguete, a trava mais fácil e o splash também afetam o jogador humano (que tem o botão "mirar" e a mira assistida `sob_mira`), mas nenhum humano jogou esta build e nada foi testado em aparelho real.
- **Muitas comparações:** foram feitas até 84 comparações (21 métricas × 4 carros); a α = 0,05, esperam-se ~4 "significativos" por azar. Os achados do Buggy formam um conjunto coerente (precisão, faixa 35+ e 20–35, teleguiados, dano direto/arma, expirados, abates, vitórias). Sob Bonferroni (21 testes por carro, α ≈ 0,0024), passam 35+ (p=0,0002), expirados (p=0,0002) e dano direto/arma (p=0,0004); teleguiados (p=0,009), abates (p=0,012), vitórias (p=0,029) e precisão (p=0,030) ficam limítrofes e dependem desse conjunto. O único efeito significativo em controle (recarga do Mini Tanque −1,64 pp, p=0,038) é compatível com ruído e sem consequência prática aparente.
- **Splash e granada:** o bruto registra `dano_splash` por autor; não há telemetria de quantos carros foram atingidos por explosão nem de dano bloqueado por parede/escudo. Que o alvo direto não leva splash foi verificado por leitura do código (`aplicar_splash` exclui `excluido = quem` no acerto em veículo) e pela consistência `dano_causado ≈ direto + splash + batida`, não por rastreamento por evento.
- **O que não foi verificado:** efeito individual dos novos parâmetros de guiagem (giro 3,2 rad/s, perda de trava por cone/LoS) não é observável no JSONL; comportamento dos bots buscando esfera vermelha (ramo não exercitado no harness); experiência de jogo/personagem humano; dispositivos móveis.

### 9.6 Arquivos do pós-ajuste

| Arquivo | Conteúdo |
|---|---|
| `precisao_pos/bruto/ffa_00..39.json` | 40 JSONs brutos do pós-ajuste (40 FFA × 5 min) |
| `precisao_pos/resumo_precisao.json`, `bots_precisao.csv`, `partidas_precisao.jsonl` | exportações do harness do engenheiro (preservadas; a QA recalcula dos brutos) |
| `precisao_pos/precisao_ffa_por_carro.csv`, `precisao_ffa_faixas.csv`, `precisao_mortes_ffa.csv`, `precisao_resumo.json` | análise independente da QA dos brutos pós (mesmo `precisao_nova.py`) |
| `precisao_pos/comparativo_pre_pos.csv` | base × pós por carro × métrica: valores, diferença, IC 95% bootstrap e p de permutação |
| `precisao_pos/comparativo_winrate_aparicoes.csv` | vitórias por aparição em cada bateria |
| `comparar_pre_pos.py` → `comparativo_pre_pos_console.log`, `precisao_pos_analise_console.log` | script e saídas de console da comparação |
| `precisao_pos/bot_sonda_current_scene.gd`, `bot_sonda_current_scene.txt` | sonda da QA mostrando `current_scene == null` no modo harness (ramo de busca de munição não exercitado) |
| `jogo/testes/precisao_armas.gd` / `.py` (commit `93fa354`) | harness atualizado pelo engenheiro para registrar `dano_splash` (não alterado pela QA) |

**Resumo dos tempos do pós:** bateria comparativa de 40 FFA × 5 min em 646,9 s (0 erros), rodada pelo engenheiro; a análise independente, a comparação estatística e esta atualização foram feitas pela QA. Nada foi commitado nem pushado pela QA.
