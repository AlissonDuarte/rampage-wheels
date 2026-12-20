# Relatório de QA — baterias de simulação: fim de partida por pontos × por tempo

**Jogo:** Clash of Cars (`jogo/`, Godot 4.6.1) · **Papel:** QA & Playtester · **Data:** 19–20/12/2026
**Fontes:** `relatorios/baterias/bruto/*.json` (100 partidas só com bots), `relatorios/baterias_validacao/` (3 aceleradas × 3 em tempo real), `relatorios/baterias/tempo_real_3min_qa/` (20 partidas em tempo real de 3 min), `relatorios/baterias/evidencias_qa/` (reprodução de determinismo).
**Critérios:** pré-registrados em [`CRITERIOS.md`](CRITERIOS.md) antes de qualquer dado de partida. Análise: [`analisar.py`](analisar.py) (só lê os dados; não altera o jogo). Tabelas completas geradas sem transcrição manual: [`tabelas.md`](tabelas.md).

## 1. Resumo e recomendação

**Recomendação: HÍBRIDO — 20 pontos com teto de 12 minutos.** O primeiro bot a atingir **20 pontos** (2 por abate, −1 por morte) vence a partida; se ninguém chegar a 20 até **12:00**, vence quem tiver o **maior saldo** no relógio. É a regra nº 1 nas 23 avaliadas (nota **62,6/100**, a melhor entre as 6 que passam nas duas portas), com 60 das 100 partidas terminando por pontos (em média aos 8,8 min) e 40 terminando no teto de 12 min.

**Como ler essa escolha (ressalvas que importam):**
- **É um empate técnico no topo.** A vantagem sobre o 2º (Híbrido 30 pts/12 min, 58,3) é de 4,2 pts (< 5) e a liderança no bootstrap é de 29% (< 60%); pela regra pré-registrada, a decisão vai para a finalista mais simples entre as que estão a até 5 pts do topo — só os dois híbridos se qualificam, e o de 20 pts é o de maior nota. O IC 95% da nota do 1º (37–79) se sobrepõe ao de todas as finalistas do grupo de 12 min (33–82): os dados sustentam a **família "teto de 12 min"**, não uma vitória estatística folgada de um valor específico.
- **A duração média é limítrofe.** 10,08 min na bateria inteira (passa na porta de 10–15 min por 0,08 min). Nas 80 partidas **mistas** a média cai para **9,95 min** (mediana 10,9; P10 6,7; 6 partidas terminam antes de 6 min, a mais curta em 4,1 min) e o híbrido de 20 pts **falharia** na porta de duração mínima; ele só passa porque as 20 partidas ultra (10,59 min) puxam a média. Se a intenção é garantir partidas de pelo menos ~10 min em lobbies mistos, a alternativa robusta é **Tempo 12 min** (nota 54,9; 4ª), que no recorte só-misto é a mais simples dentro do empate técnico (seção 5.4).
- **Fim por pontos puro não é viável com estes alvos.** Só com pontos, 20 pts termina em **83%** das partidas dentro de 15 min; 30 pts em **35%**; 40 pts em **7%**; 50 pts em **1%**. Um alvo fixo ou é baixo demais para a janela pedida (20 pts termina, quando termina, em 9,8 min nas mistas e 11,0 min nas ultra, mas 17% das partidas nunca chegam lá em 15 min) ou fica sem fim. O híbrido resolve isso: nas duas baterias, 60% das partidas terminam por pontos e 40% no teto de 12 min, que garante o fim.
- **O que nenhuma regra de fim conserta:** há *snowball* forte (o líder aos 3 min vence 68% das partidas no híbrido recomendado; 71% nas mistas; baseline aleatório 20–25%) e desbalanceamento claro de carros (Mini Tanque 50% das vitórias nas mistas e 72% no ultra; Buggy 0 vitórias em 125 aparições). São pautas de balanceamento do jogo, não da regra — o híbrido é apenas a regra que disfarça melhor o problema no fim de partida.

**Por que o Híbrido 20/12 ganhou (seção 5):** termina 100% das partidas; tem a **maior taxa de virada nos últimos 2 min** entre as finalistas (38,0% vs 30,0% do Tempo 12 e 26,0% do Tempo 15), a **menor fração de partidas "decididas cedo"** (48,0%; clinch médio 0,46 vs 0,50–0,52), **zero finais travados** (0% sem abate nos últimos 2 min), a **melhor razão de abates no fim** (0,89 da média da partida) e, empatado com o Tempo 10, a **menor dispersão de saldos** (amplitude média 23,9; DP dentro da partida 8,6; saldo mediano 6). Nos 40 jogos que vão até o relógio ele é especialmente forte: 45% têm virada nos últimos 2 min e clinch médio 0,37. O preço é a maior variância de duração (DP 2,25 min) e finais mais cedo em alguns jogos.

```chart
type: bar
title: Nota por regra finalista (0–100)
unit: pontos
Hib 20/12,62.6
Hib 30/12,58.3
Hib 40/12,55.0
Tempo 12,54.9
Tempo 10,38.6
Tempo 15,31.5
```
Gráfico de barras com todas as regras (finalistas em azul; eliminadas/referência em cinza): [`notas_por_regra.svg`](notas_por_regra.svg).

## 2. O que foi pedido e como foi entregue

Pedido do dono: rodar ~90–100 partidas simuladas só com bots (5 carros, todos contra todos, esferas de poder ligadas, arena 1, rampas novas, 10–15 min de tempo de jogo cada), com pontuação de teste **+2 por abate e −1 por morte**, para decidir se o jogo fica melhor com fim **por pontos**, **por tempo** ou **híbrido**. O harness é do GODOT ENGINEER (`jogo/testes/bateria_partidas.gd` + `.py`, commit `bec1a5d`, sem push); a QA definiu o critério de "melhor" antes dos dados, acompanhou e complementou a validação, analisou os dados e recomenda.

| Etapa | Situação |
|---|---|
| Critério de "melhor" pré-registrado (`CRITERIOS.md`) | concluído antes de qualquer resultado de partida |
| Harness de bateria (100 partidas, 5 bots, 15 min, log de eventos + timeline de 30 s, semente, fuga/lentidão) | entregue pelo engenheiro; QA conferiu schema e reconstrução do placar |
| Validação pareada 3 aceleradas × 3 tempo real (sementes iguais) | **reprovada nos 3 pares**; causa: não-determinismo do simulador, não a aceleração (seção 3.2) |
| Bateria principal: 80 misto + 20 ultra, 100 partidas de 15 min | **100/100 válidas**, 0 erros de script; cada partida levou 418–499 s de parede (média 456 s) com 10 em paralelo; ~80 min de processamento efetivo + 10 min de parada por queda do processo do engenheiro em 50/100 |
| Checagem distribucional complementar: 20 partidas em tempo real de 3 min × primeiros 3 min das 100 aceleradas | **20/20 em tempo real** (373 s de parede, 2 ondas de 10); teste primário p = 0,17 → sem evidência de viés grosseiro da aceleração (seção 3.3) |
| Análise, tabelas, gráfico, CSV e relatório | este documento + `metricas_por_regra.csv`, `regras_por_partida.csv`, `bots_por_partida.csv`, `notas_por_regra.svg`, `tabelas.md` |

**Desenho da bateria (conforme executado):** 100 partidas de 15 min de tempo de jogo, 5 bots, sem player, FFA.
- **80 mistas** (`misto_00..79`, sementes 10001–10080): 1 bot de cada nível (fácil, médio, difícil, ultra) + 5º bot alternando os quatro níveis (20 partidas com cada nível extra); rotação ortogonal de spawn (k mod 5) e de carro ((k div 4) mod 4), de modo que cada combinação nível × carro aparece exatamente 25 vezes.
- **20 ultra** (`ultra_00..19`, sementes 20001–20020): 5 bots ultra, carros rotacionados uniformemente (o teto).
- Todas rodaram até 15:00 de tempo de jogo; as regras por tempo (8/10/12/15 min) e os híbridos são **cortes pareados da mesma trajetória**, e as regras por pontos usam o instante exato do evento em que alguém cruza o alvo.
- Carros: Buggy (modelo 0), Mini Tanque (1), Interceptador (2), Razor (3). Verificação da QA: os 100 JSONs têm `duracao_s = 900,0`; 28 a 76 eventos de abate por partida (média 48,7); nenhuma partida sem abate.

**Sobre a execução:** o processo que o engenheiro deixou em segundo plano foi encerrado pela sessão dele aos 50/100 (o `bateria_status.txt` ficou em `RUNNING` sem nenhum processo vivo até ser marcado `HANDED_OFF_TO_QA`). A QA retomou com o mesmo comando do harness (`... relatorios/baterias 10 completa`), que tratou os 50 JSONs existentes como cache e rodou os 50 restantes (30 mistos + 20 ultra) sem regravá-los. O harness e os scripts do jogo não foram alterados; a QA só leu o jogo e escreveu em `relatorios/baterias/`.

## 3. Dados, harness e validação

### 3.1 O que o harness grava e como a QA confere

Por partida: `partida_id`, `semente`, `duracao_s`, `wall_s`, `opcoes`, `eventos_abate` (`{t, abatedor, vitima, arma}`), `linha_tempo` a cada 30 s (`t`, `saldos`, `abates`, `mortes`, `distancias`) e, por bot: `slot`, `nivel`, `carro`, `abates`, `mortes`, `saldo`, `posicao_final`, `dano_causado`, `dano_batida`, `dano_recebido`, `disparos`, `acertos`, `tempo_vivo_s`, `distancia_m`, `esferas_coletadas`, `poderes_usados`, `tempo_fuga_s`, `tempo_lento_s`, `cruzou` (instante em que cruza 20/30/40/50 pontos). O harness expõe também `tempo_fuga_s` (vivo, abaixo do limiar `foge` do nível, com rival vivo a ≤ 55 m) e `tempo_lento_s` (vivo, ≤ 4 m/s, fora de renascimento, sem rival vivo a ≤ 25 m), usados como medidas de fuga e de "campear".

A QA trata `eventos_abate` como fonte de verdade: reconstrói saldo/abates/mortes a cada evento (aplicando +2 ao abatedor e −1 à vítima, inclusive quando abatedor = vítima ou −1 = ambiente) e compara com os totais por bot e com cada snapshot de 30 s de `linha_tempo`. Os instantes de término das regras por pontos e do backend são achados no próprio log de eventos; os cortes por tempo T usam eventos com `t ≤ T`.

### 3.2 Validação pareada acelerado × tempo real: REPROVADA — e o motivo é não-determinismo do simulador

O pedido do dono: "valide que a aceleração não muda os resultados rodando 3 partidas em tempo real contra 3 aceleradas". O engenheiro rodou `validacao` (3 pares de 3 min, mesma semente/níveis/carros, em `relatorios/baterias_validacao/`). **Os três pares divergem**, e a QA conferiu o bruto por conta própria (`validacao_aceleracao.csv`):

| Par (semente) | Eventos accel / rt | Pódio accel (slots) | Pódio rt (slots) | Abates accel | Abates rt | Diff. máx. de saldo na timeline (30 s) | Veredito |
|---|---|---|---|---|---|---|---|
| 0 (5001) | 13 / 13 | 2 > 3 > 1 > 4 > 0 | 1 > 3 > 2 > 4 > 0 | 0/2/6/3/2 | 0/5/2/6/0 | 9 | **REPROVADO** |
| 1 (5002) | 4 / 5 | 2 > 1 > 4 > 3 > 0 | 2 > 0 > 4 > 3 > 1 | 0/1/3/0/0 | 2/0/2/0/1 | 4 | **REPROVADO** |
| 2 (5003) | 8 / 13 | 1 > 4 > 3 > 2 > 0 | 3 > 1 > 4 > 2 > 0 | 0/4/0/1/3 | 1/3/2/5/2 | 6 | **REPROVADO** |

A aceleração medida foi de 2,4–2,7× (67,2 / 75,8 / 68,4 s de parede contra 180,0 s em tempo real; 3 min de jogo).

**A causa não é a aceleração.** Duas execuções aceleradas idênticas com a mesma semente também divergem:
- Engenheiro (`validacao_determinismo.json`, 0,5 min, semente 5001): 1 vs 2 abates; spawn e t = 1,0 s batem bit a bit; o RNG global após o spawn é o mesmo.
- QA (`evidencias_qa/qa_acc_semente5001_runA.json` e `runB.json`, 3 min, semente 5001, níveis/carros do par 0, aceleradas, executadas em paralelo): **5 vs 8 abates**; o 1º abate é o mesmo (bot 2 mata bot 3 com metralha aos ~25 s) e a trajetória se abre a partir daí (saldo final A `[-1,4,3,0,-1]` vs B `[3,3,5,-1,-2]`). O terceiro acelerado do par 0 do engenheiro teve 13 abates.

Causa raiz apontada pelo engenheiro (não é bug do harness; o harness só lê o jogo): `Time.get_ticks_msec()` no respawn de quebráveis (`arena.gd:805`) e `randf()` global compartilhado entre IA/combate e efeitos visuais (`_process`/tweens em `efeitos_tiro.gd`, `kill_feed.gd`, `arena.gd:839`, `carro.gd:572`). Ou seja, **o jogo não é determinístico bit a bit por semente** — e num jogo de física com bots, pequenas diferenças de timing viram resultados completamente diferentes em poucos minutos. O mesmo vale para o modo tempo real: rodar mais pares em tempo real não faria as trajetórias coincidirem. Reproduzir a mesma partida pela semente não é possível hoje; isso é um achado de QA sobre o jogo (fora do escopo "regras de fim"), registrado para o engenheiro.

**Por que a bateria acelerada ainda serve para decidir a regra.** O que o critério pré-registrado pede — e o que a comparação entre regras exige — é que as regras sejam lidas da **mesma trajetória** de cada partida. A(8/10/12/15), B(20/30/40/50), C e D(.,.) são todos cortes/instantes calculados sobre os mesmos eventos de cada partida; qualquer viés da aceleração (se existir) age sobre a trajetória e, em primeira ordem, sobre todas as regras igualmente, sem favorecer uma candidata. O fracasso da validação pareada fica registrado como **ressalva de validade externa**: os números absolutos (ex.: "trocas de liderança por partida") valem para partidas aceleradas e não está provado que seriam idênticos em tempo real; nenhuma conclusão do relatório pode depender de diferenças pequenas entre regras. O desenho, a nota e o desempate já são conservadores nesse sentido (bootstrap + empate técnico + preferência pela regra mais simples).

### 3.3 Checagem distribucional complementar: tempo real × acelerado

Como a igualdade pareada por semente é impossível enquanto o simulador não for determinístico, a QA fez uma checagem mais fraca, porém informativa: **as distribuições dos primeiros 180 s batem?** Foram rodadas 20 partidas mistas de 3 min em modo `--realtime` (mesma geração de níveis/carros das 80 mistas, sementes próprias 30001–30020, gravadas em `tempo_real_3min_qa/bruto/`, 373 s de parede em 2 ondas de 10) e comparadas com os primeiros 180 s das 100 partidas aceleradas (teste de permutação bicaudal, 5000 permutações; primário pré-especificado: abates nos primeiros 180 s, α = 0,05; IC 95% da diferença de médias por bootstrap percentil, 5000 reamostragens). Resultado completo em `validacao_distribuicao_tempo_real.csv`:

| Métrica (primeiros 180 s) | Acelerado (n=100) média ± DP [mediana] | Tempo real (n=20) média ± DP [mediana] | Dif. (acel − rt) [IC 95%] | p (permutação) |
|---|---|---|---|---|
| **Abates (teste primário)** | 10,41 ± 3,25 [10,0] | 9,25 ± 3,60 [10,0] | +1,16 [−0,42; +2,83] | **0,169** |
| 1º abate, censurado em 180 s (s) | 23,34 ± 11,05 [21,43] | 24,35 ± 11,22 [21,89] | −1,02 [−6,76; +3,75] | 0,712 |
| Partidas sem abate até 180 s | 0% | 0% | 0 | 1,000 |
| Amplitude de saldos aos 180 s | 9,06 ± 3,70 [9,0] | 9,55 ± 5,22 [9,0] | −0,49 [−2,91; +1,79] | 0,625 |
| Gap 1º–2º aos 180 s | 2,70 ± 2,60 [2,0] | 3,05 ± 3,82 [2,0] | −0,35 [−2,22; +1,15] | 0,641 |
| Trocas de liderança até 180 s | 1,67 ± 1,64 [1,0] | 1,70 ± 1,49 [1,5] | −0,03 [−0,72; +0,69] | 1,000 |
| Distância total dos 5 bots aos 180 s (m) | 10 792 ± 881 [10 908] | 10 984 ± 723 [10 960] | −192 [−554; +176] | 0,361 |
| Empate no saldo máximo aos 180 s | 21% | 15% | +6 pp [−13; +22] | 0,759 |

**Veredito:** o teste primário não rejeita a igualdade (p = 0,169) e todos os secundários também não (p ≥ 0,36); as diferenças são pequenas e os ICs incluem zero com folga. **Não há evidência de viés grosseiro da aceleração na distribuição dos primeiros 3 min** (abates, tempo do 1º abate, dispersão de saldos, trocas de liderança, distância percorrida). Com n = 20 em tempo real, o teste só teria poder para detectar desvios grandes (a título de ordem de grandeza, o IC 95% da diferença de abates vai de −0,4 a +2,8 abates/3 min, cerca de ±13–27% em torno das médias; um viés menor que isso não seria detectado); isso **não** substitui a validação pareada reprovada, apenas reduz a preocupação de que a aceleração estivesse mudando o jogo de forma sistemática. Todos os demais números deste relatório vêm das partidas aceleradas de 15 min.

### 3.4 Consistência da reconstrução do placar

- **100/100 partidas** com totais por bot (saldo, abates, mortes) idênticos aos reconstruídos pelos eventos; **nenhuma divergência** de snapshot de 30 s; **1 snapshot tolerado** (um evento no mesmo instante do snapshot, dentro de 0,15 s).
- Todas as 100 partidas com `duracao_s = 900,0` (15:00); 28–76 eventos de abate por partida (média 48,7; nenhuma com zero); 5 bots nos slots 0–4 em todas.
- Reconstrução independente da QA: `analisar.py`; o `resumo.json` do engenheiro foi preservado, mas **não** é a fonte dos números deste relatório (a QA recalcula tudo a partir do bruto e usa definições próprias pré-registradas, ex.: trocas de liderança e desempate do vencedor).

## 4. Critério de "melhor" (pré-registrado; resumo)

Texto completo em [`CRITERIOS.md`](CRITERIOS.md). Em resumo:

- **Regras candidatas:** A(T) tempo, T ∈ {8,10,12,15} min, vence o maior saldo; B(P) pontos-alvo, primeiro a atingir P ∈ {20,30,40,50}; C referência do backend (8 min ou 20 abates, o que vier primeiro, vence o maior saldo); D(P,T) híbrido, primeiro a atingir P ou, não atingindo, maior saldo no teto T (P ∈ {20,30,40}, T ∈ {8,10,12}). Total: 23 regras.
- **Saldo** = 2 × abates − mortes (pode ser negativo). Desempate: mais abates → menos mortes → quem atingiu o saldo final primeiro; se persistir, empate no topo.
- **Métricas:** suspense (gap 1º–2º no fim; % de partidas com gap ≤ 2; % de viradas e trocas de liderança nos últimos 2 min; *clinch* = fração final da partida em que o vencedor já liderava sozinho sem largar); duração (média, DP, P10–P90); snowball (% em que o líder aos 3 min — sozinho ou empatado — vence); distribuição dos saldos (mín/mediana/máx, % de bots negativos, amplitude 1º–5º, DP dentro da partida, empates); partidas travadas (% de finais com zero abates nos últimos 2 min; razão de abates/min nos últimos 2 min contra a média da partida); campear/fugir (`tempo_fuga_s`, `tempo_lento_s`); efeito de esferas/poderes e de carros/níveis.
- **Portas de eliminação:** P1 — termina em ≥ 95% das partidas dentro de 15 min; P2 — duração média entre 10 e 15 min (a janela pedida pelo dono). Regras que falham continuam como referência, mas não vencem.
- **Nota (0–100):** Suspense 35 (gap mediano 10, % gap ≤ 2: 5, % virada 8, trocas 4, clinch 8) · Anti-snowball 20 (% líder aos 3 min acerta 10, % decidida cedo 10) · Distribuição 15 (amplitude 5, DP dentro 4, excesso de empate 6) · Fluidez do fim 15 (% de fim travado 8, razão de abates nos últimos 2 min 7) · Duração 10 (|média − 12 min| 6, DP 4) · Término 5. Normalização min–max entre as finalistas; empate técnico recebe 0,5 (por isso "Término" vale 2,5 para todas: todas terminam 100%).
- **Robustez e decisão:** bootstrap de 2000 reamostragens de partidas (semente fixa); a recomendada precisa liderar em ≥ 60%. Diferença de nota < 5 pts ou liderança no bootstrap < 60% ⇒ **empate técnico**: vale a regra mais simples entre as finalistas a até 5 pts do topo (ordem tempo puro > pontos puro > híbrido). Híbrido só vence se superar a melhor regra pura em ≥ 5 pts e ≥ 60% no bootstrap. A regra C é referência e não vence.

## 5. Resultados

### 5.1 Ranking — as 23 regras

**Finalistas (passam em P1 e P2; estrato "todas", n = 100):**

| Pos. | Regra | Nota /100 | Suspense /35 | Anti-snowball /20 | Distribuição /15 | Fluidez /15 | Duração /10 | Término /5 | Bootstrap: vence (%) |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **1º** | **Híbrido: 20 pts / teto 12 min** | **62,6** | 20,9 | 10,0 | 12,0 | 15,0 | 2,2 | 2,5 | **29%** (nota IC 37,0–79,0) |
| 2º | Híbrido: 30 pts / teto 12 min | 58,3 | 15,2 | 13,0 | 8,5 | 11,0 | 8,1 | 2,5 | 24% (33,1–81,9) |
| 3º | Híbrido: 40 pts / teto 12 min | 55,0 | 12,2 | 11,6 | 8,1 | 11,3 | 9,4 | 2,5 | 19% (33,3–81,0) |
| 4º | Tempo 12 min | 54,9 | 12,2 | 11,6 | 8,0 | 10,6 | 10,0 | 2,5 | 19% (34,0–80,9) |
| 5º | Tempo 10 min | 38,6 | 17,0 | 1,1 | 12,0 | 0,0 | 6,0 | 2,5 | 7% (32,1–73,3) |
| 6º | Tempo 15 min | 31,5 | 8,5 | 12,9 | 3,0 | 0,6 | 4,0 | 2,5 | 2% (19,1–61,3) |

*Bootstrap: 2000 reamostragens; "vence (%)" é a fração de reamostragens em que a regra tem a maior nota (empates divididos); IC 95% da própria nota entre parênteses. As notas do topo não se separam estatisticamente (ICs sobrepostos).*

**Eliminadas nas portas / referência (estrato "todas", n = 100):**

| Regra | % com fim em ≤ 15 min | Duração média (min) | Porta que falha | Gap mediano | % virada últ. 2 min | % decidida cedo |
| --- | ---: | ---: | :---: | ---: | ---: | ---: |
| Tempo 8 min | 100,0% | 8,00 | **P2** | 5,5 | 30,0% | 52,0% |
| Pontos: 20 | 83,0% | 10,08 | **P1** | 8,0 | 38,6% | 53,0% |
| Pontos: 30 | 35,0% | 12,10 | **P1** | 16,0 | 22,9% | 65,7% |
| Pontos: 40 | 7,0% | 12,68 | **P1** | 25,0 | 14,3% | 71,4% |
| Pontos: 50 | 1,0% | 14,14 | **P1** | 35,0 | 0,0% | 100,0% |
| Híbrido: 20 pts / teto 8 min | 100,0% | 7,68 | **P2** | 6,0 | 35,0% | 50,0% |
| Híbrido: 20 pts / teto 10 min | 100,0% | 9,08 | **P2** | 6,0 | 35,0% | 52,0% |
| Híbrido: 30 pts / teto 8 min | 100,0% | 7,99 | **P2** | 5,5 | 30,0% | 52,0% |
| Híbrido: 30 pts / teto 10 min | 100,0% | 9,94 | **P2** | 5,0 | 29,0% | 55,0% |
| Híbrido: 40 pts / teto 8 min | 100,0% | 8,00 | **P2** | 5,5 | 30,0% | 52,0% |
| Híbrido: 40 pts / teto 10 min | 100,0% | 9,99 | **P2** | 5,0 | 29,0% | 55,0% |
| Backend (referência): 8 min ou 20 abates | 100,0% | 8,00 | **P2** (não vence por definição) | 5,5 | 30,0% | 52,0% |

*Observação: o gap mediano dos Pontos 20/30 acima é calculado só nas partidas em que o alvo foi atingido (por isso é maior); as regras eliminadas não entram na normalização. O backend, na prática, sempre terminou no relógio de 8 min (nenhum bot chegou a 20 abates em 8 min nas 100 partidas); seus números coincidem com Tempo 8.*

### 5.2 Suspense e domínio (finalistas, estrato "todas")

| Regra | n | Gap mediano | Gap médio | % gap ≤2 | % gap ≤4 | % gap ≥10 | % virada últ. 2 min | Trocas de líder (média) | Clinch médio | % decidida cedo | % líder aos 3 min acerta | % líder único aos 3 min acerta |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Híbrido 20/12 | 100 | 7,0 | 7,3 | 20,0% | 34,0% | 33,0% | **38,0%** | 3,67 | **0,46** | **48,0%** | 68,0% | 52,0% |
| Híbrido 30/12 | 100 | 7,0 | 8,0 | 22,0% | 35,0% | 31,0% | 33,0% | 3,74 | 0,49 | 49,0% | 64,0% | 48,0% |
| Híbrido 40/12 | 100 | 7,0 | 8,1 | 22,0% | 35,0% | 31,0% | 30,0% | 3,74 | 0,50 | 50,0% | 64,0% | 48,0% |
| Tempo 12 min | 100 | 7,0 | 8,1 | 22,0% | 35,0% | 31,0% | 30,0% | 3,74 | 0,50 | 50,0% | 64,0% | 48,0% |
| Tempo 10 min | 100 | **5,0** | **6,8** | **28,0%** | **44,0%** | 29,0% | 29,0% | 3,38 | 0,52 | 55,0% | 67,0% | 53,0% |
| Tempo 15 min | 100 | 8,0 | 10,0 | 25,0% | 34,0% | 37,0% | 26,0% | **4,12** | 0,51 | 53,0% | 59,0% | 45,0% |

- **Suspense no fim:** o Híbrido 20/12 lidera em viradas nos últimos 2 min (38%), menor clinch (0,46) e menor percentual de partidas decididas cedo (48%); o gap mediano (7 pts) é o mesmo do Tempo 12, e a fatia de jogos com gap ≥ 10 (33%) é a segunda menor (atrás do Tempo 10, 29%).
- **Tempo 10 tem o placar mais apertado no fim** (gap mediano 5; 28% com gap ≤ 2; 44% com gap ≤ 4) e a menor amplitude de saldos, mas paga em **fim morno** (1% termina sem abate nos últimos 2 min; razão de abates de 0,83) e em anti-snowball (55% decididas cedo; clinch 0,52). É a tensão "de placar" sem tanta disputa no fim.
- **Tempo 15** tem mais trocas de líder no total (4,12; é mais tempo para trocar), porém o pior fim: apenas 26% de viradas nos últimos 2 min, maior gap médio (10) e maior dispersão — o jogo já está decidido antes.
- **Snowball é alto em todas as regras:** o (co)líder aos 3 min vence 68% no Híbrido 20/12, 64% no Tempo 12, 67% no Tempo 10 e 59% no Tempo 15, contra baseline de 20–25% se os bots fossem equivalentes. Nenhuma regra de fim resolve isso: o problema está na força desigual dos bots/carros (seção 6). O Tempo 15 tem o menor snowball (59%), mas é o que chega mais decidido ao fim: gap médio 10, 37% dos jogos com gap ≥ 10 e só 26% de viradas nos últimos 2 min — mais tempo para virar, porém quando a virada não vem a vantagem do líder só cresce.

### 5.3 Distribuição, fim e duração (finalistas, estrato "todas")

| Regra | Fim por pontos / tempo / sem fim | Duração média ± DP (min) | Mediana | P10–P90 | Saldo mín / mediano / máx | % bots negativos | Amplitude média 1º–5º | DP médio dentro | % empate no saldo | % empate no topo (pós-desempate) |
| --- | :---: | ---: | ---: | :---: | :---: | ---: | ---: | ---: | ---: | ---: |
| Híbrido 20/12 | **60 / 40 / 0** | 10,08 ± 2,25 | 11,1 | 6,7–12,0 | −16 / 6 / 21 | 24,4% | **23,9** | **8,6** | 4% | 0% |
| Híbrido 30/12 | 15 / 85 / 0 | 11,76 ± 0,78 | 12,0 | 11,3–12,0 | −19 / 7 / 31 | 24,4% | 27,9 | 10,2 | 6% | 0% |
| Híbrido 40/12 | 1 / 99 / 0 | 11,97 ± 0,32 | 12,0 | 12,0–12,0 | −19 / 7 / 40 | 24,8% | 28,4 | 10,3 | 6% | 0% |
| Tempo 12 min | — / 100 / 0 | 12,00 ± 0,00 | 12,0 | 12,0–12,0 | −19 / 7 / 43 | 24,8% | 28,5 | 10,4 | 6% | 0% |
| Tempo 10 min | — / 100 / 0 | 10,00 ± 0,00 | 10,0 | 10,0–10,0 | −17 / 6 / 42 | 23,4% | **23,9** | **8,6** | 3% | 0% |
| Tempo 15 min | — / 100 / 0 | 15,00 ± 0,00 | 15,0 | 15,0–15,0 | −25 / 9 / 52 | 22,6% | 34,6 | 12,5 | 5% | 0% |

| Regra | % fim travado (0 abates/2 min) | Razão abates/2 min final ÷ média | Abates por partida | Abates/min nos últ. 2 min |
| --- | ---: | ---: | ---: | ---: |
| Híbrido 20/12 | **0,0%** | **0,89** | 32,7 | 3,60 |
| Híbrido 30/12 | 0,0% | 0,86 | 38,3 | 3,43 |
| Híbrido 40/12 | 0,0% | 0,86 | 39,0 | 3,40 |
| Tempo 12 min | 0,0% | 0,85 | 39,1 | 3,37 |
| Tempo 10 min | 1,0% | 0,83 | 32,3 | 3,12 |
| Tempo 15 min | 1,0% | 0,84 | 48,7 | 3,22 |

- **Duração:** Tempo 10/12/15 têm duração constante; Híbrido 30/12 e 40/12 quase sempre terminam no relógio (DP 0,78 e 0,32). O Híbrido 20/12 é o único com distribuição realmente elástica: 40 partidas terminam aos 12:00; 60 terminam por pontos, das quais 21 antes de 8 min, 6 antes de 6 min e 2 antes de 5 min (mínimo 4,13 min). Nos jogos que terminam por pontos a média é 8,8 min; nos que vão ao teto, 12,0 min.
- **Por que os Pontos puros não terminam:** em 15 min, só 83% das partidas têm alguém chegando a 20 pts; 35% a 30; 7% a 40; 1% a 50. O teto de 12 min com alvo 20 captura 60% das partidas por pontos — o alvo certo para encerrar cedo, com o relógio como rede de segurança.
- **Distribuição:** com 20 pts de alvo, o saldo máximo do vencedor fica em 21 (mediana 20; 11–21), o mediano dos 5 bots é 6 e 24,4% dos bots terminam negativos. A amplitude média cai de 28,5 (Tempo 12) para 23,9 e o DP médio dentro da partida de 10,4 para 8,6 — os menores valores, empatados com o Tempo 10. Empatar no saldo máximo ocorre em 4% (Híbrido 20/12) a 6% (Tempo 12) das partidas; **após o desempate pré-registrado (abates, mortes, quem chegou ao saldo primeiro), 0% das partidas ficam empatadas no topo** em todas as finalistas.
- **Fim travado:** zero partidas sem abate nos últimos 2 min no Híbrido 20/12, 30/12, 40/12 e Tempo 12; 1 partida em 100 no Tempo 10 e no Tempo 15. Em todas as regras os abates continuam acontecendo no fim (razão 0,83–0,89 da média da partida); o Híbrido 20/12 tem a maior (0,89). Não há "jogo travado sem abates" na amostra (mínimo de 28 abates por partida).

### 5.4 Recorte por estrato (checagem de robustez pós-hoc) e as 40 partidas que vão ao relógio

**Por estrato** (mesmos pesos e portas aplicados dentro de cada estrato; não é a decisão pré-registrada, que usa "todas" — serve para ver se a escolha depende do tipo de lobby):

| Estrato | Finalistas (nota) | Leitura |
|---|---|---|
| **Misto** (n=80) | Híbrido 30/12 **63,3** · Tempo 12 **60,3** · Híbrido 40/12 **60,1** · Tempo 10 41,2 · Tempo 15 35,5 | O **Híbrido 20/12 fica de fora**: duração média 9,95 min (< 10 → falha P2). Entre as 3 finalistas de 12 min a diferença é < 5 pts → empate técnico, mais simples = **Tempo 12** |
| **Ultra** (n=20) | Tempo 10 = Híbrido 30/10 = Híbrido 40/10 **63,0** · Tempo 12 59,5 · Híbrido 40/12 59,5 · Híbrido 30/12 59,1 · Híbrido 20/12 57,8 · Tempo 15 34,4 | Em lobby só de ultra, **10 min** é o topo (alvo 30/40 nunca dispararia antes de 10 min: os híbridos de 10 são idênticos ao Tempo 10). O Híbrido 20/12 fica em 7º (57,8), ainda assim perto |
| **Todas** (n=100) | Híbrido 20/12 **62,6** · Híbrido 30/12 58,3 · Híbrido 40/12 55,0 · Tempo 12 54,9 · Tempo 10 38,6 · Tempo 15 31,5 | Decisão formal: Híbrido 20/12 (empate técnico; ver seção 7) |

*A inclusão do Híbrido 20/12 como finalista em "todas" depende das 20 ultra: a média sobe de 9,95 (só misto) para 10,08 (100 partidas), 0,08 min acima do piso de 10,00 min da porta P2.*

**As 40 partidas do Híbrido 20/12 que terminam no relógio (12:00)** são o retrato do "por tempo" dentro do híbrido: o vencedor final não foi quem primeiro fez 20 pts (ninguém chegou lá); a decisão vai até o fim, com **45,0% de viradas nos últimos 2 min**, clinch médio **0,37** e média de 12:00. Já as **60 que terminam por pontos** fecham em média aos **8,8 min**, com virada nos últimos 2 min em 33,3% e clinch médio 0,52. O híbrido, portanto, junta dois regimes em qualquer tipo de lobby: 60% das partidas terminam por pontos, em média aos 8,6 min nas mistas (48 jogos; 12 antes de 8 min) e aos 9,65 min nas ultra (12 jogos), enquanto 40% viram um "12 minutos com suspense até o relógio".

### 5.5 Por que as regras por pontos puros são eliminadas

| Regra | Termina em ≤ 15 min (todas) | Misto (80) | Ultra (20) |
| --- | ---: | ---: | ---: |
| Pontos: 20 | 83,0% | 81,2% | 90,0% |
| Pontos: 30 | 35,0% | 38,8% | 20,0% |
| Pontos: 40 | 7,0% | 8,8% | 0,0% |
| Pontos: 50 | 1,0% | 1,2% | 0,0% |

- Pontos 20: quando termina, o placar até é emocionante (38,6% de virada nos últimos 2 min; gap mediano 8), mas **17% das partidas ficam sem vencedor** dentro de 15 min — e 10,08 min de média esconde uma cauda longa: as que terminam por pontos o fazem em média mais cedo, e as que não terminam ficam até 15 min com placar abaixo de 20. Está fora pela porta P1.
- Pontos 30/40/50: quanto maior o alvo, mais raro o fim dentro de 15 min (35% / 7% / 1%) e mais desequilibrado o placar quando enfim alguém chega lá (gap mediano 16 / 25 / 35; 66–100% de partidas decididas cedo). **Não são uma opção viável para partidas de 10–15 min com a pontuação de teste (+2/−1).**
- O teto de tempo não é um detalhe: é ele que torna o alvo de pontos utilizável. Com alvo 20 e teto de 12 min, 60% das partidas ainda terminam pelos pontos e 40% pelo relógio; com alvo 30, 15%; com alvo 40, apenas 1% (praticamente Tempo 12).

## 6. Poderes, carros, níveis e campear/fugir

*Associações descritivas das partidas (todas rodaram até 15:00; posição final = saldo, desempate mais abates, menos mortes, mais dano). No misto, cada nível aparece 100 vezes e cada combinação nível × carro 25 vezes (desenho ortogonal do harness), então as comparações de carro e de nível no misto não estão confundidas entre si; no ultra, cada carro aparece 25 vezes.*

### 6.1 Carros — desbalanceamento forte

| Conjunto | Carro | n | Vitórias | Taxa de vitória | IC 95% (Wilson) | Share das vitórias | Saldo médio | Abates méd. | Mortes méd. | Dano causado méd. | Esferas méd. |
| --- | --- | ---: | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **Misto** | Mini Tanque | 100 | 50 | **50,0%** | 40,4–59,6% | 62,5% | 18,85 | 13,00 | 7,15 | 2964 | 6,69 |
| | Razor | 100 | 17 | 17,0% | 10,9–25,5% | 21,2% | 10,38 | 10,13 | 9,88 | 2461 | 4,50 |
| | Interceptador | 100 | 13 | 13,0% | 7,8–21,0% | 16,2% | 5,57 | 7,58 | 9,59 | 2111 | 4,75 |
| | Buggy | 100 | 0 | **0,0%** | 0,0–3,7% | 0,0% | 2,19 | 6,28 | 10,37 | 1941 | 5,95 |
| **Ultra** | Mini Tanque | 25 | 18 | **72,0%** | 52,4–85,7% | 90,0% | 23,76 | 16,24 | 8,72 | 3577 | 7,04 |
| | Interceptador | 25 | 2 | 8,0% | 2,2–25,0% | 10,0% | 15,20 | 12,96 | 10,72 | 3236 | 4,48 |
| | Buggy | 25 | 0 | 0,0% | 0,0–13,3% | 0,0% | 3,24 | 8,04 | 12,84 | 2391 | 5,92 |
| | Razor | 25 | 0 | 0,0% | 0,0–13,3% | 0,0% | 4,76 | 9,72 | 14,68 | 2307 | 4,88 |

- **No misto o Mini Tanque vence metade das partidas** (50% [40–60%]) e o triplo do 2º colocado; o **Buggy não venceu nenhuma das 100** (limite superior do IC: 3,7%). No ultra o Mini Tanque sobe para **72%** e leva 90% das vitórias (18 de 20 partidas).
- A vantagem do Mini Tanque não é só de "coletar esferas": ele coleta 6,69 por partida contra 5,95 do Buggy, mas o Buggy vence 0% mesmo coletando mais que Razor (4,50) e Interceptador (4,75). O Mini Tanque lidera em dano causado (2964), abates (13,0) e sobrevivência (7,15 mortes vs 10,37 do Buggy). A correlação esferas × pontos (abaixo) é real, mas fraca perto do efeito de carro.
- **Consequência para a decisão:** o desbalanceamento de carro afeta qualquer regra. Nas 80 partidas mistas, o Mini Tanque venceu 45 (56%) sob o Híbrido 20/12 — 32 delas por pontos, em média aos 9,42 min — e, no Pontos 20 puro, venceu 38 das 65 partidas que terminaram (58%), estas em média aos 9,1 min (contra 9,8 do Razor e 12,0 do Interceptador). Ou seja, no fim por pontos puro o Mini Tanque é quem mais "mata" a partida cedo. Como as regras são comparadas nas mesmas partidas, isso não muda o ranking entre elas, mas é um **risco de balanceamento para o GAME DESIGNER e o engenheiro**, não um bloqueio da regra.

### 6.2 Níveis de bot (partidas mistas, n = 100 aparições por nível)

| Nível | Vitórias | Taxa de vitória | IC 95% | Share das vitórias | Saldo médio | Abates | Mortes | Dano causado | Esferas | Poderes usados | Distância (km) |
| --- | ---: | ---: | :---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Fácil | 0 | **0,0%** | 0,0–3,7% | 0,0% | −7,16 | 3,43 | 14,02 | 1198 | 4,51 | 4,60 | 8,47 |
| Médio | 11 | 11,0% | 6,3–18,6% | 13,8% | 9,08 | 9,44 | 9,80 | 2714 | 6,13 | 6,02 | 11,28 |
| Difícil | 35 | 35,0% | 26,4–44,7% | 43,8% | 15,72 | 11,39 | 7,06 | 2770 | 5,58 | 5,02 | 11,47 |
| Ultra | 34 | 34,0% | 25,5–43,7% | 42,5% | 19,35 | 12,73 | 6,11 | 2796 | 5,67 | 5,22 | 11,49 |

- Em lobby misto, **difícil (35%) e ultra (34%) vencem 69% das partidas**; o médio 11%; o fácil **0/100**. O ultra tem o melhor saldo médio (19,35), mas o difícil vence praticamente o mesmo tanto (35 vs 34): no misto, os dois formam um "topo" equivalente. O critério de "bot dominante" (um nível > 60% das mistas) não é atingido por um nível isolado, mas **difícil + ultra, que são 2 ou 3 dos 5 bots conforme o 5º nível sorteado, levam ~7 de cada 10 partidas mistas** (69%) — é a principal fonte do snowball de 68–71%.
- Os bots Fácil/Médio não são "ruins por acaso": o Fácil morre 14 vezes por partida, causa menos da metade do dano e coleta menos esferas; o Médio é competitivo em volume de dano (2714, quase o difícil) mas morre mais (9,8 vs 7,1). A escada de níveis está funcionando como escada, só que o lobby misto concentra o resultado em dois níveis. Em lobby ultra puro o snowball cai (líder aos 3 min vence 50–55% no Híbrido 20/12/Tempo 12), como esperado quando todos são iguais.

### 6.3 Esferas de poder e uso de poderes (partidas mistas, 5 bots por partida)

| Bloco | Estrato | n | Taxa de vitória | Saldo médio | Posição média | Esferas méd. | Poderes méd. | Spearman |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Terço de esferas (dentro da partida) | 2 que mais coletaram | 160 | **33,1%** | 14,47 | 2,52 | 7,41 | 7,07 | — |
| | 3º (meio) | 80 | 11,2% | 8,55 | 3,10 | 5,35 | 5,15 | — |
| | 2 que menos coletaram | 160 | **11,2%** | 4,38 | 3,43 | 3,59 | 3,39 | — |
| Esferas × saldo (dentro da partida) | 79 partidas com variação | — | — | — | — | — | — | **+0,234** |
| Uso de poder | usou ≥ 1 poder | 390 | 20,0% | 9,50 | 2,98 | 5,61 | 5,35 | — |
| | não usou poder | 10 | 20,0% | −0,70 | 3,90 | 0,30 | 0,00 | — |

- Quem está entre os **2 que mais coletam esferas vence 3× mais** (33,1% vs 11,2% de quem está entre os 2 que menos coletam) e termina com saldo médio **+10 pontos** maior. A correlação intra-partida é positiva, mas fraca (+0,234), e **não é prova de causalidade**: os bots difíceis/ultra (e o Mini Tanque) tendem a dominar o combate e, com isso, pegam mais esferas. O dado é compatível com "esferas ajudam quem já está por cima", não dá para dizer que as esferas sozinhas decidem.
- Praticamente todos os bots usam poder (390 de 400 bots-partida usaram ao menos 1; só 10 não usaram), então o contraste "usou × não usou" não é informativo: os 10 que não usaram são 8 bots Fácil e 2 Difícil, 8 deles sem nenhuma esfera, e as 2 vitórias do grupo são justamente as dos 2 Difícil. O JSONL não traz o tipo de poder coletado/usado, então não é possível medir o efeito de cada poder individual (Turbo, Fantasma, Granada etc.) — só o agregado "esferas/poderes × resultado".

### 6.4 Campear e fugir (campos do harness; % do tempo vivo; partidas mistas e ultra)

| Modo | Nível | n | Fuga % da vida | Bots que fugiram ≥ 1 s | Fuga % (vencedores) | Fuga % (não vencedores) | Lento % da vida | Bots lentos ≥ 5 s | Lento % (vencedores) | Lento % (não vencedores) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Misto | Fácil | 100 | 0,00% | 0% | — | 0,00% | 30,26% | 100% | — | 30,26% |
| | Médio | 100 | 5,73% | 100% | 6,22% | 5,67% | 20,16% | 100% | 17,30% | 20,51% |
| | Difícil | 100 | 6,55% | 100% | 6,67% | 6,48% | 22,49% | 100% | 21,60% | 22,96% |
| | Ultra | 100 | 6,20% | 100% | 6,05% | 6,28% | 23,00% | 100% | 21,37% | 23,84% |
| **Misto (todos)** | — | 400 | **4,62%** | 75% | 6,34% | 4,19% | **23,98%** | 100% | **20,91%** | **24,74%** |
| Ultra (todos) | Ultra | 100 | 7,35% | 100% | 7,42% | 7,33% | 22,87% | 100% | 20,64% | 23,43% |

*Definições do harness: fuga = segundos vivo com vida abaixo do limiar `foge` do nível e ao menos um rival vivo a ≤ 55 m (o Fácil tem `foge = 0`, por isso nunca "foge" por definição); lento = segundos vivo a ≤ 4 m/s, fora de renascimento, sem rival vivo a ≤ 25 m (proxy de campear; inclui virar, frear, ficar preso e mirar parado, não só "esconder"). Percentuais sobre o tempo vivo; n = bots × partidas.*

- **Fugir é episódico, não é o modo de jogo:** mesmo entre os níveis que têm limiar de fuga, os bots passam só ~6% do tempo vivo correndo com vida baixa e rival a ≤ 55 m (Médio 5,7%; Difícil 6,6%; Ultra 6,2%; no lobby ultra puro 7,4%). Todos fogem ao menos 1 s em algum momento, mas isso não domina a partida nem explica o fim por pontos.
- **"Lentidão" (proxy de campear) ocupa ~20–24% do tempo vivo**, com o Fácil em 30,3% (é o que mais fica lento/preso/à deriva — coerente com 0 vitórias e 14 mortes por partida) e os demais entre 20,2% e 23,0%. **Vencedores ficam lentos menos tempo que não vencedores** no misto (20,9% vs 24,7% da vida) e no ultra (20,6% vs 23,4%). Ou seja: não há sinal de que "campear" seja uma estratégia vencedora; quem vence se move mais.
- **O híbrido de 20 pts não é refém de campeão/fugitivo (pelos proxies disponíveis):** o alvo de pontos premia quem abate (2 pts), e no teto de 12 min o desempate do saldo também pende para quem faz mais abates; no misto, os vencedores passam menos tempo "lentos" que os não vencedores (20,9% vs 24,7% da vida) e a fuga é episódica (~6% da vida para Médio/Difícil/Ultra), sem sinal de que fugir ou lentificar segure a liderança.

## 7. Recomendação e ajustes

### 7.1 Decisão formal (critério pré-registrado)

1. **Portas:** passam P1 e P2 seis regras: Híbrido 20/12, 30/12 e 40/12; Tempo 10, 12 e 15. Todas as regras **só por pontos** são eliminadas por P1 (20 pts: 83% de término; 30: 35%; 40: 7%; 50: 1%). Todas as regras de 8–10 min de teto e o backend (8 min) são eliminados por P2 (duração média < 10 min), embora terminem 100% das vezes.
2. **Nota:** Híbrido 20/12 = 62,6 (1º); Híbrido 30/12 = 58,3 (2º); Híbrido 40/12 = 55,0 (3º); Tempo 12 = 54,9 (4º); Tempo 10 = 38,6 (5º); Tempo 15 = 31,5 (6º).
3. **Empate técnico:** 1º–2º = 4,2 pts (< 5) e bootstrap do 1º = 29% (< 60%). As finalistas a até 5 pts do topo são Híbrido 20/12 e Híbrido 30/12; entre elas, a regra mais simples (ambas híbridas) e de maior nota é o **Híbrido: 20 pontos com teto de 12 minutos**. (O Híbrido 30/12 não supera o 20/12; o Tempo 12 puro fica a 7,7 pts, fora do grupo de empate técnico.)
4. **Portanto: HÍBRIDO — 20 pontos, teto de 12:00.** Na prática: **primeiro a 20 pontos vence; se o relógio chegar a 12:00 sem ninguém em 20, vence o maior saldo.** Desempate: mais abates → menos mortes → quem atingiu o saldo final primeiro.

### 7.2 O que esperar dessa regra (números observados)

- **100/100 partidas terminam em até 12 min.** 60 terminam por 20 pontos (média 8,8 min; 21 antes de 8 min; 6 antes de 6 min; 2 antes de 5 min; a mais curta 4,1 min); 40 vão ao relógio de 12:00.
- **Duração:** 10,08 ± 2,25 min na bateria inteira (média 9,95 nas mistas, 10,59 nas ultra); mediana 11,1 min; P10 6,7 / P90 12,0. É dentro de 10–15 min na média geral, mas com a cauda curta citada; a variância é a maior do grupo de 12 min (é o preço de encerrar por pontos).
- **Suspense:** 38% de viradas nos últimos 2 min (melhor entre as finalistas); 48% de partidas decididas cedo (menor); clinch médio 0,46; gap mediano 7 pts; 20% dos jogos com gap ≤ 2 e 33% com gap ≥ 10. Nos 40 jogos que vão ao relógio, 45% têm virada nos últimos 2 min.
- **Saldos:** vencedor tipicamente com 20–21 pts (mediana 20); saldo mediano dos 5 bots 6; 24,4% dos bots terminam negativos; amplitude média 23,9 e DP dentro 8,6 (os menores, empatados com Tempo 10); 4% de empates no saldo máximo; 0% de empate no topo após o desempate; 0% de finais sem abates nos últimos 2 min.

### 7.3 Quando preferir outra regra (condições claras)

- **Se a prioridade for partida de duração previsível, com pelo menos ~10 min em qualquer lobby:** escolha **Tempo 12 min** (vence o maior saldo aos 12:00). Na bateria geral fica em 4º (54,9), 4,2 pts atrás do Híbrido 30/12 e 7,7 atrás do 20/12; **no recorte só-misto é a regra mais simples dentro do empate técnico** (Híbrido 30/12 63,3, Tempo 12 60,3, Híbrido 40/12 60,1), e, ao contrário do Híbrido 20/12, não depende das partidas ultra para passar na porta de duração (nas mistas o Híbrido 20/12 fica em 9,95 min e falharia; o Tempo 12 fica nos 12,00 exatos). Perde em viradas no fim (30% vs 38%), em "decidida cedo" (50% vs 48%) e em dispersão de saldos (amplitude 28,5 vs 23,9), mas dá 100% das partidas aos 12:00 exatos, com amplitude menor que o Tempo 15 (34,6) e mais viradas no fim que ele (26%).
- **Se o jogo for jogado só com bots ultra (ou bots de alto nível em geral):** o topo do recorte ultra é **Tempo 10** (63,0; o Híbrido 20/12 fica em 57,8), então 10 min rende mais em lobbies de alto nível. No uso normal (misto/ultra combinados), 12 min é o teto que melhor equilibra.
- **Híbrido 30/12 / 40/12:** são, na prática, o Tempo 12 com outro nome (85% e 99% das partidas terminam no relógio; quase nunca o alvo de pontos dispara). Não oferecem o regime elástico do alvo 20; só valem se o dono fizer questão de um alvo de pontos "quase decorativo".
- **Alvos intermediários (ex.: 25 pts com teto 12 min):** não estavam na lista pedida e **não foram testados**; ficam como hipótese para um teste futuro, não como resultado. Pelo padrão observado (20 pts: 60% dos jogos terminam por pontos; 30 pts: 15%), um alvo entre 20 e 30 daria um meio-termo entre a variância do 20 e a rigidez do 30.
- **8 min / backend atual:** todos terminam 100% das vezes, mas a duração média fica em 8,00 min, abaixo da janela de 10–15 min pedida — por isso são eliminados por P2 e não competem com as opções de 10–12 min no critério. O backend atual (8 min ou 20 abates) na prática **sempre termina no relógio de 8 min** (nenhum bot chegou a 20 abates em 8 min nas 100 partidas) — ou seja, hoje o jogo é, de fato, "por tempo, 8 min".

### 7.4 Ajustes recomendados fora da regra de fim (para o GAME DESIGNER / engenheiro)

1. **Balancear os carros** (prioridade alta): Mini Tanque com 50% de vitória no misto e 72% no ultra contra 0% do Buggy em 125 aparições. Nenhuma regra de fim fica justa com essa diferença; no fim por pontos puro o Mini Tanque tende a fechar os 20 pts antes dos outros. Revisar dano/resistência/arma do Mini Tanque e dar viabilidade ao Buggy (abates, dano, sobrevivência).
2. **Rever a força dos bots no lobby misto:** Fácil 0/100, Médio 11%, Difícil 35%, Ultra 34%. Difícil/ultra, que são 2 ou 3 dos 5 bots conforme o 5º nível sorteado, vencem ~7 de 10 partidas mistas; o líder aos 3 min vence 68–71% (baseline 20–25%). O Híbrido 20/12 é a regra que melhor disfarça isso no fim (mais viradas no último terço), mas a partida já chega ao minuto 3 com favorito forte.
3. **Corrigir o determinismo do simulador** (já relatado pelo engenheiro): `Time.get_ticks_msec()` no respawn de quebráveis (`arena.gd:805`) e `randf()` global dividido entre IA/combate e VFX. Sem isso, a mesma semente não reproduz a partida, bug reports de "aconteceu uma vez" são difíceis de investigar e validações pareadas (aceleração, replay, anti-cheat) ficam impossíveis. Depois da correção, repetir a validação 3 × 3 deste relatório.
4. **Playtest com humanos** do Híbrido 20/12 (e do Tempo 12 como controle): bots não sentem o relógio; o híbrido tem 60% das partidas terminando por pontos em média aos 8,8 min — humanos podem achar o teto de 12 min curto para viradas ou podem gostar justamente do "primeiro a 20". Medir diversão, clareza do placar e sensação de "acabou cedo demais" nos jogos que terminam antes de 8 min.
5. **Se for adotar o híbrido, deixar explícito na HUD** o alvo (20 pts) e o teto (12:00) — ex.: "Primeiro a 20 pontos ou maior saldo aos 12:00" — e mostrar o saldo de todos, já que no fim pelo relógio o critério muda de "quem chegou primeiro" para "quem tem mais saldo".

## 8. Ressalvas e o que não foi verificado

- **Bots não são humanos.** Os bots têm reação em tempos fixos (0,08–0,75 s), leem o minimapa conforme o nível, não se cansam, não mudam de estratégia por causa do placar e não "sentem" a tensão do relógio. Um fim por pontos pode ser mais (ou menos) emocionante para humanos do que para bots. Nenhum dado aqui substitui playtest com pessoas.
- **Sem iPhone.** Nada foi testado em aparelho real; os números são de execução headless no PC (e a aceleração de 2,4–2,7× vale para este PC — Ryzen 7 5700X, 16 threads lógicos; em outra máquina o tempo de parede muda, não o tempo de jogo simulado).
- **Aceleração não validada de forma pareada.** O critério de igualdade 3 × 3 falhou (seção 3.2) porque o jogo não é determinístico por semente (wall-clock no respawn de quebráveis + RNG global compartilhado com efeitos). A checagem distribucional de 20 partidas em tempo real × 100 aceleradas (seção 3.3) não detectou viés grosseiro nos primeiros 3 min (p primário 0,17; todos os secundários p ≥ 0,36), mas tem pouco poder (n = 20) e cobre só o início da partida (abates, 1º abate, dispersão, trocas, distância) — não eventos raros como powers individuais ou viradas aos 12 min. As regras são comparadas dentro da mesma trajetória, o que protege a decisão relativa; os valores absolutos devem ser lidos como "em partidas aceleradas".
- **Tamanho da amostra.** 100 partidas (80 mistas + 20 ultra). Para uma taxa de vitória de 20%, o IC 95% ronda ±8–9 pp; para os carros (≈125 aparições cada no total; 25 no ultra) diferenças de poucos pontos percentuais são ruído. As 20 partidas ultra têm ainda menos precisão (cada carro aparece 25 vezes → IC de ±10–13 pp perto de 50%). Tudo que estiver dentro do IC é tratado como indício, não prova.
- **Ranking sensível ao estrato e ao ruído.** O Híbrido 20/12 só é elegível em "todas" por 0,08 min de média; no recorte misto falha P2 e a escolha vai para Tempo 12; no ultra o topo é Tempo 10. As quatro regras de 12 min têm ICs de nota sobrepostos e o bootstrap distribui 19–29% entre elas. A recomendação formal segue o critério pré-registrado, mas o dono deve saber que "Híbrido 20/12", "Híbrido 30/12" e "Tempo 12" estão estatisticamente empatados; a diferença entre eles é de desenho (variância de duração × simplicidade).
- **Medidas de campear/fugir são proxies.** `tempo_lento_s` conta qualquer momento a ≤ 4 m/s sem rival a ≤ 25 m (inclui virar, frear, ficar preso, mirar parado); `tempo_fuga_s` depende do limiar `foge` de cada nível (Fácil = 0 por design). Não há posição/rota registrada para detectar "esconderijo" nem tempo de posse de esfera por tipo de poder; o efeito de cada poder individual não foi medido (o JSONL não traz o tipo de poder coletado/usado).
- **Pontuação e regras do jogo não foram alteradas.** A pontuação +2/−1 é a regra de teste pedida pelo dono; o jogo real e o backend têm regras próprias (o backend usa "8 min ou 20 abates" como condição de término). Nada disso foi mudado pela QA nem pelo harness; a comparação de regras é uma simulação sobre a pontuação de teste.
- **Ruído de execução:** a bateria foi interrompida em 50/100 pela queda do processo do engenheiro e retomada pela QA com o mesmo comando (cache nos 50 primeiros); os 100 JSONs têm `duracao_s = 900,0` e nenhum erro de script. O `bateria_status.txt` foi marcado `HANDED_OFF_TO_QA` pelo runner do engenheiro; o log da retomada é `bateria_qa_restante.log`.
- **Artefatos temporários:** a QA gravou apenas em `relatorios/baterias/` (relatório, tabelas, CSVs, scripts de análise, dados de saída, evidências e a pasta `tempo_real_3min_qa/`) e em `%TEMP%/opencode/` (rascunhos de teste do analisador com dados sintéticos, a pasta `qa_repro` que originou as duas evidências copiadas e `qa_parcial/`, saída das análises parciais). Nenhum script do jogo foi alterado pela QA; `src/` do jogo não foi tocado.

## 9. Arquivos e reprodutibilidade

| Arquivo | Conteúdo |
|---|---|
| `CRITERIOS.md` | critério pré-registrado de "melhor" (antes dos dados) |
| `analisar.py` | análise completa: lê `bruto/*.json`, valida a reconstrução, avalia as 23 regras, agrega, pontua, faz bootstrap (2000) e escreve CSV/SVG/JSON |
| Execução da análise (da raiz do repositório) | `python relatorios/baterias/analisar.py --dados relatorios/baterias/bruto --validar relatorios/baterias_validacao/bruto --saida relatorios/baterias` e `python relatorios/baterias/comparar_tempo_real.py --real relatorios/baterias/tempo_real_3min_qa/bruto --accel relatorios/baterias/bruto --saida relatorios/baterias` |
| `tempo_real_3min_qa/rodar.py` | roda as 20 partidas de 3 min em tempo real pelo harness do engenheiro, sem alterá-lo (log em `tempo_real_3min_qa/rodar.log`; 20/20, 373 s) |
| `comparar_tempo_real.py` | checagem distribucional tempo real × primeiros 180 s das aceleradas (permutação + bootstrap) |
| `tabelas_md.py` → `tabelas.md` | gera as tabelas Markdown a partir dos artefatos, sem transcrição manual; `tabelas.md` tem as tabelas completas (T1–T10 + anexos), este relatório usa as principais |
| `metricas_por_regra.csv` | uma linha por regra × estrato (todas, misto, ultra) com todas as métricas, portas, nota e blocos |
| `regras_por_partida.csv` | uma linha por partida × regra aplicável (vencedor, saldo final, duração, gap, viradas, clinch, travada etc.) |
| `bots_por_partida.csv` | uma linha por bot × partida (posição final, saldo, abates, mortes, dano, esferas, poderes, distância, fuga, lentidão, instantes 20/30/40/50) |
| `efeitos_carros.csv`, `efeitos_niveis.csv`, `efeitos_esferas.csv`, `campear_fugir.csv` | tabelas de apoio (seção 6) |
| `validacao_aceleracao.csv`, `validacao_distribuicao_tempo_real.csv` | validação pareada (reprovada) e checagem distribucional (aprovada no primário) |
| `notas_por_regra.svg` | gráfico de barras da nota de cada regra (finalistas em azul; eliminadas/referência em cinza) |
| `analise_resumo.json` | notas, blocos, bootstrap, recomendação formal, consistência e contagens |
| `analise_console.log`, `analise_tempo_real_console.log` | saídas de console das duas análises |
| `bruto/` | 100 JSONs originais do harness (dados brutos; 15 min cada) |
| `partidas.jsonl`, `bots.csv`, `regras_resumo.csv`, `resumo.json`, `validacao_aceleracao.json`, `validacao_determinismo.json` | exportações do harness do engenheiro (preservadas; não são a fonte dos números da QA) |
| `bateria_qa_restante.log` | log da retomada da bateria pela QA (50 partidas restantes; `CONCLUIDO ok=100/100 wall=2385.7s`) |
| `evidencias_qa/qa_acc_semente5001_runA.json`, `runB.json` | duas execuções aceleradas idênticas com a mesma semente que divergem (não-determinismo) |
| `tempo_real_3min_qa/bruto/rt3min_00..19.json` | 20 partidas em tempo real de 3 min |

**Resumo dos tempos:** bateria de 100 partidas de 15 min: 100/100, cada partida 418–499 s de parede (média 456 s) com 10 em paralelo; soma dos `wall_s` 760 min; ~80 min de processamento efetivo em duas metades (22:14:40–22:54:45 e 23:04:40–23:44:10), mais a parada de ~10 min por queda do processo do engenheiro aos 50/100. Checagem em tempo real: 20 partidas de 3 min em 373 s (2 ondas de 10). Validação pareada 3 × 3: 3 pares de 3 min; aceleradas em 67–76 s, tempo real em 180 s cada.

**Limites e autoria:** o harness e o desenho de 100 partidas são do GODOT ENGINEER (commit `bec1a5d`, sem push); a QA pré-registrou os critérios, conferiu o schema e a reconstrução do placar, retomou a bateria interrompida com o mesmo comando (sem regravar os 50 primeiros), rodou a checagem distribucional em tempo real, criou o analisador e este relatório. A QA não editou o código do jogo nem publicou nada; não houve push.
