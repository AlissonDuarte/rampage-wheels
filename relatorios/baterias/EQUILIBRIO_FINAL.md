# Equilíbrio dos carros — conclusão da QA (juiz da campanha)

**Jogo:** Clash of Cars (`jogo/`, Godot 4.6.1) · **Papel:** QA & Playtester (juiz) · **Data:** 20/12/2026
**Configuração final:** commit local **`cd7e5f3`** (sem push): R4 = `Buggy` reserva 7 / recarga 3,1 s; `Mini Tanque` vida 265 / recarga 3,7 s; `Interceptador` dano 2,9; `Razor` dano 10,4 — sobre os ajustes já ativos de `93fa354` (foguete, splash, munição extra) e o harness de `e9ebf64`.
**Critério do juiz (pré-registrado antes das rodadas):** [`EQUILIBRIO_CRITERIO_QA.md`](EQUILIBRIO_CRITERIO_QA.md). **Diário do engenheiro:** [`EQUILIBRIO.md`](EQUILIBRIO.md). **Relatório de precisão que originou a campanha:** [`PRECISAO.md`](PRECISAO.md).

## 1. Veredito

**ALVO ATINGIDO na bateria de confirmação Conf4 (80 partidas FFA de 5 min, configuração R4 exata, `eq_conf4_ffa80/`, commit `cd7e5f3`).** Campanha encerrada pela regra de parada "alvo atingido na confirmação": foram **4 rodadas de balanceamento (R1–R4)**, todas em commits locais sem push, mais a linha de base limpa R0 e 4 confirmações de 80 partidas (Conf1, Conf2 e Conf3 reprovadas; **Conf4 aprovada**) — bem dentro do limite de 8 rodadas.

| Porta do alvo (n=80: 8–28 vitórias/80) | Resultado na Conf4 | Situação |
| --- | --- | --- |
| Vitórias por carro entre 8 e 28/80 (~10%–35%) | **Buggy 26/80 (32,5%) · Mini Tanque 20/80 (25,0%) · Interceptador 16/80 (20,0%) · Razor 18/80 (22,5%)** | **OK** (excesso 0) |
| Abates por aparição ≥ 70% da média geral (mínimo 2,53; média 3,61) | Buggy 3,91 (108,2%) · Mini Tanque 3,69 (102,1%) · Interceptador 3,25 (90,0%) · Razor 3,60 (99,7%) | **OK** (todos entre 90% e 108% da média) |
| ≥ 2 carros com ≥ 2 vitórias por nível em Médio/Difícil/Ultra | Médio: **Razor 10/25, Buggy 2/25** (Mini 1, Inter 0) · Difícil: **os 4** (9/10/8/4) · Ultra: **os 4** (15/9/8/4) | **OK** (Fácil isento: 0 vitória de qualquer carro em lobby misto) |

**Placar final (Conf4, 80 partidas; IC 95% de Wilson para vitórias e IC bootstrap por partida para precisão):**

| Carro | Vitórias/80 | % partidas | IC 95% vitórias | % aparições | Precisão | IC 95% precisão | 35+ m | Teleguiados | Abates/apar. (% da média geral) | Mortes/apar. | Saldo médio | DPS de arma (dano/s vivo) | Sem munição | Recarga |
| --- | ---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: |
| **Buggy** | **26/80** | 32,5% | 23,2–43,4% | 26,0% | 44,24% | 40,9–47,7% | 34,8% | 36,6% | 3,91 (108,2%) | 3,50 | +4,32 | 3,77 | 16,1% | 33,8% |
| **Mini Tanque** | **20/80** | 25,0% | 16,8–35,5% | 20,0% | 35,58% (por baga) | 32,2–39,2% | 23,6% | 0% | 3,69 (102,1%) | 3,55 | +3,83 | 2,97 | 0,2% | 9,1% |
| **Interceptador** | **16/80** | 20,0% | 12,7–30,0% | 16,0% | 49,04% | 45,1–53,3% | 35,5% | 0% | 3,25 (90,0%) | 3,51 | +2,99 | 2,91 | 0,9% | 10,2% |
| **Razor** | **18/80** | 22,5% | 14,7–32,8% | 18,0% | 82,48% (sopros) | 79,0–85,6% | — | 0% | 3,60 (99,7%) | 3,89 | +3,31 | 2,45 | 0,0% | 1,3% |

*Razor: “acerto” é sopro que atinge ≥1 carro (não comparável a projétil); precisão alta é característica da chama em cone. 80 partidas = 400 bot-partidas = 100 aparições por carro. DPS de arma = (`dano_direto` + `dano_splash`) / tempo vivo (inclui recarregar, mirar e procurar alvo).*

**Leitura:** os quatro carros ficaram entre **20,0% e 32,5%** das vitórias, com abates por aparição entre **90% e 108%** da média — um pelotão compacto, sem carro sobrando nem sobrando pouco. O Buggy saiu de 0/40 (baseline histórica `precisao/`, antes de `93fa354`), 6/40 e 9/40 (linhas de base com a config antiga) e 16/40 → 33/80 na R1/Conf1 (quando o pente 8 o deixou acima do teto) para **26/80 (32,5%)** no final; com a config de Buggy já estabilizada desde a R2, suas vitórias nas três confirmações seguintes foram 19/80, 26/80 e 26/80 — variação dentro do ruído. O Mini Tanque, que chegou a 32/80 (40%) na Conf2, caiu para **20/80 (25,0%)** no final. O Interceptador e o Razor, que estavam perto do piso (15,0% e 16,25% na Conf3), subiram para **20,0% e 22,5%** depois do +16% e +15,6% de dano da R4.

## 2. Tabela de rodadas

Legenda: vitórias em contagem de partidas ganhas (uma por partida; % das partidas entre parênteses). "Dano/part." = `dano_causado` médio por aparição-partida de 5 min (inclui direto + splash + batida); "Abates" = total de abates do carro na bateria. Precisão em % (por baga no Mini Tanque; sopros no Razor). A coluna "Veredito QA" aplica as portas: 4–14 vitórias em 40 partidas, **8–28** em 80; abates por aparição ≥70% da média geral; ≥2 carros vencedores por nível em Médio/Difícil/Ultra. "Excesso" = distância inteira às portas de vitórias + déficit de abates.

| Rodada (commit) | Mudanças de números | Part. | Vitórias B / MT / I / R | Precisão B/MT/I/R | Dano/part. B/MT/I/R | Abates B/MT/I/R | Sem mun. B/I | Veredito QA |
| --- | --- | ---: | --- | --- | --- | --- | --- | --- |
| **R0** (`e9ebf64`) | Nenhuma (base limpa; corrige `current_scene` do harness e a busca de munição dos bots em `bot.gd`; busca de esfera vermelha passa a rodar) | 40 | 9 / 15 / 9 / 7 (22,5 / 37,5 / 22,5 / 17,5%) | 41,4 / 38,8 / 52,8 / 86,5 | 971 / 1086 / 873 / 817 | 166 / 206 / 161 / 164 | 16,6 / 2,8% | **NÃO** — Mini Tanque 15/40 acima do teto 14 (excesso 1); abates e níveis OK |
| **R1** (`430cb44`) | Buggy: reserva 5→8 (12→18 foguetes/vida) + recarga 3,2→2,8 s | 40 | 16 / 7 / 11 / 6 (40,0 / 17,5 / 27,5 / 15,0%) | 47,0 / 36,7 / 54,0 / 85,3 | 1269 / 907 / 916 / 811 | 230 / 161 / 158 / 169 | 10,0 / 0,8% | **NÃO** — Buggy 16/40 acima do teto (excesso 2); alavanca funcionou (abates +64, p=0,005; DPS +1,04, p=0,026; sem munição −6,6 pp, p=0,019) |
| **Conf1** (`430cb44`) | Confirmação da R1 exata | 80 | 33 / 26 / 11 / 10 (41,2 / 32,5 / 13,8 / 12,5%) | 45,4 / 38,6 / 52,0 / 80,9 | 1183 / 1066 / 831 / 806 | 426 / 435 / 273 / 320 | 13,1 / 2,2% | **REPROVADO** — Buggy 33/80 > 28 (excesso 5); os 16/40 da R1 não eram ruído |
| **R2** (`87484cd`) | Buggy: reserva 8→7 (16 foguetes/vida) + recarga 2,8→3,1 s | 40 | 14 / 12 / 9 / 5 (35,0 / 30,0 / 22,5 / 12,5%) | 43,5 / 37,1 / 51,0 / 85,1 | 1111 / 1036 / 864 / 836 | 185 / 203 / 161 / 163 | 14,8 / 3,1% | **PASSOU em 40** (excesso 0; Buggy no teto 14) → confirmação |
| **Conf2** (`87484cd`) | Confirmação da R2 exata | 80 | 19 / 32 / 12 / 17 (23,8 / 40,0 / 15,0 / 21,2%) | 45,4 / 38,6 / 50,7 / 83,1 | 1117 / 1058 / 809 / 915 | 391 / 439 / 286 / 363 | 12,1 / 3,2% | **REPROVADO** — Mini Tanque 32/80 > 28 (excesso 4); o corte no Buggy funcionou (19/80 = 23,8%), mas o Mini absorveu as vitórias |
| **R3** (`d23dc9b`) | Mini Tanque: vida 300→265 (−11,7%) + recarga 3,2→3,7 s (+15,6%) | 40 | 7 / 14 / 10 / 9 (17,5 / 35,0 / 25,0 / 22,5%) | 42,5 / 38,0 / 53,2 / 84,6 | 1078 / 1026 / 815 / 893 | 188 / 206 / 160 / 182 | 13,3 / 1,9% | **PASSOU em 40** (excesso 0; Mini no teto 14) → confirmação |
| **Conf3** (`d23dc9b`) | Confirmação da R3 exata | 80 | 26 / 29 / 12 / 13 (32,5 / 36,2 / 15,0 / 16,2%) | 45,1 / 36,3 / 49,2 / 82,5 | 1088 / 942 / 768 / 781 | 371 / 391 / 273 / 323 | 14,1 / 2,5% | **REPROVADO por 1 vitória** — Mini Tanque 29/80 > 28 (excesso 1); Buggy 26/80 OK; Inter e Razor perto do piso |
| **R4** (`cd7e5f3`) | Interceptador: dano 2,5→2,9 (+16,0%) + Razor: dano 9,0→10,4 (+15,6%) — escolha do engenheiro: subir os dois fracos em vez de nerfar os dois do topo | 40 | 13 / 8 / 13 / 6 (32,5 / 20,0 / 32,5 / 15,0%) | 44,6 / 33,1 / 52,9 / 84,9 | 1116 / 858 / 1017 / 830 | 191 / 193 / 180 / 170 | 15,3 / 2,7% | **PASSOU em 40** (excesso 0); contra a Conf3: Inter +17,5 pp (p=0,033), Mini −16,25 pp (p=0,092), Buggy igual, Razor −1,25 pp (NS) → confirmação |
| **Conf4** (`cd7e5f3`) | **Confirmação da R4 exata** | **80** | **26 / 20 / 16 / 18 (32,5 / 25,0 / 20,0 / 22,5%)** | **44,2 / 35,6 / 49,0 / 82,5** | **1104 / 905 / 864 / 874** | **391 / 369 / 325 / 360** | **16,1 / 0,9%** | **✅ APROVADO** — excesso 0; vitórias 20,0–32,5%; abates 90–108% da média; ≥2 carros viáveis por nível em Médio/Difícil/Ultra. **Alvo atingido; campanha encerrada.** |

*Confirmar em 80 partidas foi decisivo: R2 e R3 "passaram" em 40 e reprovaram em 80 (Mini Tanque em 32/80 e 29/80), enquanto a R1, que já tinha estourado o teto em 16/40, confirmou 33/80. O placar de 40 partidas tem ruído grande — ex.: a R4, com os mesmos números de Buggy e Mini da R3, deu Mini 8/40, mas na Conf4 o Mini voltou a 20/80 (25%).*

## 3. Configuração final (todos os números antes → depois)

"Antes" = valores de balanceamento do projeto em `573703e` (início do trabalho de precisão). Itens marcados "já desde `93fa354`" foram introduzidos no ajuste do Buggy antes da campanha autônoma e permanecem ativos; a campanha R1–R4 mexeu apenas nos números da tabela principal.

| Carro / arma | Vida | Dano | Munição / reserva / pentes | Intervalo / recarga | Velocidade / alcance do tiro | Dispersão (solta / travada / balanço) e trava | Identidade mantida |
| --- | :---: | :---: | :---: | :---: | :---: | :---: | --- |
| **Buggy** (`missil`) | 180 → 180 | 42 → 42 (nominal; + splash 2,5 m, já desde `93fa354`) | 1/5 ×2 → **1/7 ×2** (12 → **16 foguetes/vida**, +33%) | 0,45 s / 3,2 → **3,1 s** | 55 → **80 m/s**; 70 → **105 m** (teto 130 m; já desde `93fa354`) | 3,2°/1,2°/1,0 → **2,4°/0,8°/0,7°**; trava 0,8→**0,5 s**, cone 3,5→**5,0°** (toque 8°), tolerância 0,35 s; guiagem 3,2 rad/s, 0,12 s reto, cone 80°, perda de visão 0,5 s | Sim: foguete teleguiado de longo alcance, pouca vida (180) e tiro único de alto dano |
| **Mini Tanque** (`espingarda`) | 300 → **265** (−11,7%) | 4,5 → 4,5 (8 bagas; 36 máx. por gatilho) | 4/40 ×2, alterna | 0,42 s / 3,2 → **3,7 s** (+15,6%) | 120 m/s; 42 m | 2,8°/1,1°/0,85° (inalterada) | Sim: continua o maior HP (265 vs 250/190/180), chumbo curto de alto dano (8×4,5) e resistência a fogo (0,75) |
| **Interceptador/Phantom** (`metralha`) | 250 → 250 | 2,5 → **2,9** (+16,0%) | 50/300, 1 pente | 0,05 s / 3,0 s | 170 m/s; 70 m | 1,7°/0,5°/0,25° (inalterada) | Sim: metralhadora precisa (49,0% de acerto a bot; 67% até 10 m) |
| **Razor** (`chama`) | 190 → 190 | 9,0 → **10,4** (+15,6%) | 30/180, 1 pente | 0,095 s / 2,6 s | 32 m/s; 12 m (chama em cone até ~10 m) | 3,0°/1,4°/1,0° (inalterada) | Sim: chama curta, 190 de vida, dentes e alto dano por sopro (7,2 por acerto) |

**Outros ajustes ativos (de `93fa354`/`e9ebf64`; não alterados nas R1–R4):**
- **Splash do foguete:** raio **2,5 m** medidos até a lataria; base 42; núcleo 25% do raio = 100%, queda linear até 70% (29,4) na borda; sem autodano; alvo do acerto direto não recebe splash; bloqueio por parede (linha de visão); escala com Tiro aprimorado/Sobrecarga (×1,16 no raio). Hoje `dano_splash` é telemetrizado.
- **Granada:** dano base **75 → 60**, raio **6,0 m até a lataria** (antes 7,5 m do centro, com mínimo de 12 na borda antiga), mesma curva (núcleo 100% → borda 42); sem autodano; parede bloqueia. Mortes por granada: 1 nas duas baterias de referência — sem domínio.
- **Munição extra:** esferas vermelhas **6 → 8** entre as 24 coloridas (+1 dourada); sorteio da vermelha **50% munição extra / 18% recarga rápida / 17% tiro aprimorado / 15% granadas**; com munição ≤ 40% do total (piedade), **85% / 6% / 5% / 4%**; a vermelha volta em **15 s** (as demais, 25 s); o bot usa o poder de munição extra quando a munição está ≤ 40%.
- **Bots (sem mexer em níveis):** o bot de míssil trava por nível — Médio 0,8 s/cone 4°/tolerância 0,25 s, Difícil 0,5 s/5°/0,35 s, Ultra 0,35 s/5°/0,5 s, Fácil nunca — e prefere lutar a **40 m** (antes 30 m); com munição baixa e sem alvo a ≤ 40 m, vai à esfera vermelha ativa mais próxima (≤ 150 m): Médio com ≤ 25%, Difícil/Ultra com ≤ 40% (constante `BOTS_BUSCAM_MUNICAO`). A busca funciona no harness desde `e9ebf64` (`current_scene` corrigido em `precisao_armas.gd` + fallback `combate.get_parent()` em `bot.gd`).

## 4. Da linha de base ao final — o que mudou de desempenho

| Referência | Partidas | Buggy | Mini Tanque | Interceptador | Razor | Observação |
| --- | ---: | :---: | :---: | :---: | :---: | --- |
| Baseline histórica (`precisao/`, `573703e`): antes do ajuste do foguete/splash/munição, sem busca de munição | 40 | 0/40 (0,0%) — 98 abates, 672 dano/p, 31,8% sem munição | 16/40 (40,0%) — 203 abates, 1013 dano/p | 11/40 (27,5%) — 167 abates, 883 dano/p | 13/40 (32,5%) — 190 abates, 930 dano/p | O Buggy não vencia; Mini Tanque em 40% |
| R0 (`e9ebf64`): números de `93fa354` + busca de esfera vermelha funcionando | 40 | 9/40 (22,5%) — 166 abates, 971 dano/p, 16,6% sem munição | 15/40 (37,5%) — 206 abates, 1086 dano/p | 9/40 (22,5%) — 161 abates, 873 dano/p | 7/40 (17,5%) — 164 abates, 817 dano/p | Base limpa da campanha; Mini acima do teto por 1 vitória |
| **Final — Conf4 (`cd7e5f3`)**: R4 | **80** | **26/80 (32,5%)** — 391 abates (3,91/apar.), 1104 dano/p, 16,1% sem munição, 44,2% de precisão, DPS 3,77 | **20/80 (25,0%)** — 369 abates (3,69/apar.), 905 dano/p, 0,2% sem munição, 35,6% de precisão, DPS 2,97 | **16/80 (20,0%)** — 325 abates (3,25/apar.), 864 dano/p, 0,9% sem munição, 49,0% de precisão, DPS 2,91 | **18/80 (22,5%)** — 360 abates (3,60/apar.), 874 dano/p, 0% sem munição, 82,5% de precisão (sopros), DPS 2,45 | **Todos entre 20,0% e 32,5%; abates 90–108% da média; ≥2 carros viáveis por nível em Médio/Difícil/Ultra** |

*As referências de 40 partidas e a Conf4 de 80 não são a mesma amostra (o jogo não é determinístico por semente); a comparação é de distribuição, não pareada. Para os números de vitórias, ver a tabela de rodadas com os ICs.*

## 5. Como a QA julgou (e o que ficou de aprendizado)

- **Unidade = partida; sem reação a 1–2 vitórias.** Cada rodada foi analisada por carro com agregação por partida, IC de Wilson para vitórias, bootstrap por partida para precisão e teste de permutação bicaudal para comparar rodadas (detalhes em `equilibrio_juiz.py` e nos `veredito_qa.md` de cada pasta `eq_*`). Com 40 partidas, o IC 95% de uma taxa de ~20–35% vai de ~±12 a ±15 pp; por isso a confirmação de 80 partidas era obrigatória e decidiu a campanha.
- **O que os números ensinaram sobre as alavancas:**
  - **R1 (pente 5→8 + recarga 2,8 s):** atacou o problema certo — tempo sem munição 16,6→10,0%, DPS 3,29→4,34, abates 166→230, vitórias 9→16/40 — mas passou do ponto: 33/80 na Conf1 (41%). Confirmou que o gargalo do Buggy era volume de fogo/uptime (já ajudado pela busca de munição da R0).
  - **R2 (volta parcial: reserva 7, recarga 3,1 s):** trouxe o Buggy para 19/80 (23,8%) e a partir daí ele ficou estável dentro da porta (26/80 na Conf3 e 26/80 na Conf4); com o Buggy enfraquecido, o **Mini Tanque** virou o dominante (32/80 = 40% na Conf2).
  - **R3 (Mini Tanque: vida 300→265, recarga 3,7 s):** direção certa, mas insuficiente — Mini 32→29/80 na Conf3 (36,25%), 1 vitória acima do teto; além disso, Interceptador e Razor ficaram perto do piso (15,0% e 16,25%) e com dano por partida abaixo do resto (768 e 781 contra 1088 e 942), o que motivou a R4.
  - **R4 (Interceptador dano 2,5→2,9; Razor dano 9,0→10,4):** a escolha do engenheiro de **subir os dois fracos em vez de nerfar mais os dois do topo** foi validada. Contra a Conf3, o Interceptador subiu +17,5 pp (p=0,033; abates/apar +0,87, p=0,052; DPS 2,57→3,49) e o Mini Tanque perdeu espaço sem nerf adicional (−16,25 pp, p=0,092); na Conf4, Razor subiu de 16,25% para 22,5% e Interceptador de 15,0% para 20,0%, enquanto Buggy (32,5%) e Mini Tanque (25,0%) ficaram dentro da porta. O dano dos quatro ficou próximo (864–1104 por partida).
- **Resumo das portas nas rodadas:** R0 NÃO (Mini 15>14, excesso 1) · R1 NÃO (Buggy 16>14, excesso 2) · Conf1 REPROVADA (Buggy 33/80, excesso 5) · R2 PASSOU 40 · Conf2 REPROVADA (Mini 32/80, excesso 4) · R3 PASSOU 40 · Conf3 REPROVADA por 1 (Mini 29/80, excesso 1) · R4 PASSOU 40 · **Conf4 APROVADA (excesso 0)**.

## 6. Testes existentes e integridade

- **Testes rodados pela QA na configuração final `cd7e5f3` (20/12, após a Conf4):** `balanceamento_buggy` (FIM falhas=0), `poderes` (0), `dano` (0), `mira` (0), `bots` (0), `mixagem` (0) e `desempenho` (0, executado com `-- --metricas`, sem `--fixed-fps`, como o teste exige). Logs em `%TEMP%/opencode/qa_testes_final/`. O teste `bots` grava a métrica usual em `user://metricas` (comportamento do próprio teste).
- **Integridade das baterias:** 100% dos JSONs brutos das rodadas e confirmações foram relidos por script próprio da QA (`equilibrio_juiz.py` / `precisao_nova.py`), com os mesmos agregados do harness do engenheiro (vitórias por carro conferem com `vitorias_por_carro` do `resumo_precisao.json`; `faixas` e totais de acertos/disparos consistentes). Nenhuma partida com erro de script nas pastas usadas.
- **Commits locais (sem push):** `93fa354` (ajuste do Buggy/splash/munição extra), `e9ebf64` (correção do harness/busca de munição + `ffa80`), `430cb44` (R1), `87484cd` (R2), `d23dc9b` (R3), `cd7e5f3` (R4, HEAD). A QA não editou o jogo nem o harness; escreveu apenas relatórios, scripts de análise e vereditos em `relatorios/baterias/`.
- **Decisão de parada:** alvo atingido na Conf4 (80 partidas) → a regra de parada manda encerrar; não foram feitas rodadas R5+.

## 7. Riscos e o que testar jogando (validação do dono)

**Bots não são humanos; nada foi testado em iPhone; o feeling do dono é a validação final.** Os números acima valem para partidas FFA de 5 min com bots em headless no PC. Ao jogar, vale observar:

1. **Buggy (o mais mexido):** foguete a 80 m/s (era 55), alcance 105 m (era 70), trava em 0,5 s num cone de 5° (era 0,8 s/3,5°) com tolerância de 0,35 s, guiagem limitada a 3,2 rad/s e perda de trava sem linha de visão, splash de 2,5 m, 16 foguetes por vida (era 12) e recarga 3,1 s (era 3,2). Checar: a trava é fácil demais para humano (o bot trava por 0,35–0,8 s conforme o nível; o jogador trava segurando "mirar" por 0,5 s)? O splash de 2,5 m sem autodano deixa o tiro de perto punitivo de menos? 16 foguetes + 8 esferas vermelhas tornam o Buggy “spamável”? A identidade “foguete teleguiado de longo alcance / pouca vida (180)” continua clara?
2. **Mini Tanque:** vida 265 (era 300; só 6 acima do Interceptador), recarga 3,7 s (era 3,2), mesmo chumbo 8×4,5 de 42 m. Checar se ainda parece um “tanque” (aguenta o tranco?) e se a recarga mais lenta não o deixa chato de jogar; lembrar que ele é resistente a fogo (0,75) e ainda é o maior HP.
3. **Interceptador e Razor:** dano por bala 2,9 (+16%) e por sopro de chama 10,4 (+15,6%). Checar tempo para derrubar (TTK) para humanos: o Interceptador com 50 balas a 0,05 s e recarga 3,0 s pode parecer rápido demais em rajada; o Razor com 10,4/sopro e 190 de vida precisa continuar exigindo aproximação e emboscada (a chama tem alcance ~10–12 m) sem derreter quem entra no cone. Em bots, o Razor ainda é o que mais morre (3,89/apar.) e o de menor DPS (2,45), mas vence 22,5%.
4. **Economia de esferas:** 8 vermelhas entre 24 (+dourada), 50% de chance de munição extra (85% quando a munição ≤ 40%), retorno da vermelha em 15 s. Isso desloca a economia de poderes para munição (antes 6 vermelhas × 25% = 6,25% dos sorteios coloridos davam munição; agora 8/24 × 50% = 16,7%). Checar se os outros poderes (graves, velocidade, escudo, fumaça etc.) ainda aparecem com frequência suficiente e se a fartura de munição não tira a tensão de gerenciar tiros.
5. **Splash e granada:** granada base 75→60 com raio 6,0 m até a lataria e borda 70% (42) — o alcance útil aumentou mesmo com o dano menor; o foguete ganhou splash de 2,5 m (base 42). Checar clareza visual/auditiva do dano em área (não houve VFX novo), se o splash do foguete atinge carros atrás de cobertura de forma injusta (o código bloqueia por parede, mas a linha é do ponto de impacto ao centro) e se granadas ficaram raras ou fortes demais nas mãos humanas.
6. **Bots:** agora procuram esfera vermelha quando a munição está baixa (≤ 25% Médio, ≤ 40% Difícil/Ultra) e sem rival a ≤ 40 m; checar se fogem de forma estranha de lutas, se a dificuldade por nível continua fazendo sentido (Fácil vence 0 partidas em lobby misto; no Médio só Razor 10/25 e Buggy 2/25 vencem; no Ultra o Buggy com bot Ultra vence 15/25 aparições) e como o jogador humano se sente contra cada nível.
7. **Amostra/ruído:** a Conf4 passa com folga em todas as portas, mas os ICs de vitórias ainda são largos (ex.: Buggy 23,2–43,4%, Mini Tanque 16,8–35,5%, Interceptador 12,7–30,0%, Razor 14,7–32,8%). O Buggy está no topo da faixa (32,5%) e o Mini Tanque com 25,0% — se em partidas humanas ou em baterias futuras maiores (100+ partidas, 15 min, lobby só Ultra) o Buggy passar de ~35% ou o Interceptador/Razor caírem abaixo de ~10%, um corte/ajuste fino de 1,5–3% (ex.: recarga do Buggy 3,1→3,2–3,3 s; ou +dano no Inter/Razor) deve resolver.
8. **O que não foi verificado:** partidas humanas (principal), iPhone 11 real, partidas de 15 min com a config final, lobby só de carros iguais/um nível só, outros mapas e o backend de partidas; a campanha usou o mesmo harness de precisão (FFA de 5 min, arena 1, rampas novas, esferas ligadas).

## 8. Arquivos

| Arquivo | Conteúdo |
|---|---|
| `EQUILIBRIO_FINAL.md` | esta conclusão |
| `EQUILIBRIO_CRITERIO_QA.md` | critério do juiz pré-registrado antes das rodadas |
| `EQUILIBRIO.md` | diário do engenheiro (mudanças, baterias, decisões e configuração final) |
| `EQUILIBRIO_QA_RODADAS.csv` | veredito resumido por rodada/confirmação (vitórias, abates %, precisão, sem munição, viáveis por nível, excesso) |
| `equilibrio_juiz.py` | juiz automatizado: lê `bruto/*.json`, agrega por partida, aplica as portas, compara com a base e escreve `veredito_qa.md/.json` + CSV |
| `eq_r0_base/`, `eq_r1_pente/`, `eq_conf1_ffa80/`, `eq_r2_meio/`, `eq_conf2_ffa80/`, `eq_r3_mini/`, `eq_conf3_ffa80/`, `eq_r4_duo_b/`, `eq_conf4_ffa80/` | uma pasta por rodada/confirmação, cada uma com `bruto/` (40 ou 80 JSONs), `veredito_qa.md`, `veredito_qa.json` e os CSVs do harness |
| `equilibrio_judge_*.log`, `equilibrio_comparar_*.log`, `equilibrio_judge_r*.log` | saídas de console das análises da QA |
| `PRECISAO.md` (+ seção 9), `precisao/`, `precisao_pos/`, `precisao_referencia_antiga.csv`, `precisao_nova.py`, `precisao_antiga.py`, `comparar_pre_pos.py` | relatório e dados de precisão que deram origem à campanha (linha de base/histórico) |
| `jogo/testes/balanceamento_buggy.gd`, `jogo/testes/precisao_armas.gd/.py` | testes/harness do engenheiro (não editados pela QA) |

**Créditos:** GODOT ENGINEER implementou os ajustes, rodou as baterias destacadas e manteve `EQUILIBRIO.md`; QA & PLAYTESTER pré-registrou o critério, analisou independentemente cada bateria, definiu/negociou as alavancas e escreveu esta conclusão. Nenhum `git push` foi feito.
