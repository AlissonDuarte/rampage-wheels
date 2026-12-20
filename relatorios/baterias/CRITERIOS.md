# Critérios de avaliação — fim de partida (pontos × tempo)

Definido pela QA **antes** de ver qualquer resultado das baterias. Projeto: Clash of Cars (`jogo/`, Godot 4.6.1). Decisão: manter fim **por pontos** (primeiro a atingir X pontos), **por tempo** (T minutos, vence o maior saldo) ou **híbrido** (X pontos com teto de T minutos).

Pontuação de teste, por bot: **+2 por abate, −1 por morte**, saldo acumulado (pode ficar negativo). Partida de 5 carros, todos contra todos; esferas de poder ligadas; arena 1; rampas novas.

## 1. Regras candidatas

Todas são calculadas a partir da **mesma trajetória** de cada partida (linha do tempo de eventos e saldos), sem alterar o jogo.

| Código | Regra | Termina quando | Vence |
|---|---|---|---|
| A(T) | Por tempo | `t = T` (T = 8, 10, 12, 15 min) | Maior saldo em T |
| B(P) | Por pontos-alvo | 1º bot com saldo ≥ P (P = 20, 30, 40, 50) | Quem cruza primeiro |
| C | Referência backend | `min(480 s, 1º bot a atingir 20 abates)` | Maior saldo no fim |
| D(P,T) | Híbrido | `min(1º a atingir P, T)` | Quem cruzou P; se ninguém cruzou, maior saldo em T |

- B(P) sem teto: se ninguém cruza P até 15 min, conta como **partida sem fim** (não é atribuída vitória).
- Desempate no saldo: (1) mais abates; (2) menos mortes; (3) quem atingiu o saldo final primeiro. Se persistir, é **empate no topo** e é contado como tal.
- Híbridos avaliados: D(P,T) para P ∈ {20, 30, 40} e T ∈ {8, 10, 12}.

## 2. Métricas e definições operacionais

Calculadas por partida e por regra; agregadas na bateria inteira (e separadamente em misto e ultra).

**Suspense (o fim prende?)**
- `gap_fim`: saldo do 1º menos o do 2º no instante final. Relatar mediana, média, % de partidas com `gap_fim ≤ 2` e % com `gap_fim ≥ 10`.
- `virada_ult2`: % de partidas em que o líder na ponta mudou (ou a ponta virou empate) nos **últimos 120 s** antes do fim.
- `trocas_lider`: nº médio de trocas de liderança na partida. Contagem (operacionalizada antes de qualquer dado): após cada evento (abate/morte), o conjunto de líderes (maior saldo) é recalculado; guarda-se o último líder **único** visto. Conta uma troca cada vez que surge um líder único diferente do último líder único (o líder inicial, todos empatados em 0, não conta; um empate intermediário não apaga a memória: A → empate → B conta 1 troca; A → empate → A não conta).
- `clinch`: fração do tempo de partida em que o vencedor final já era líder **único** e não saiu mais da liderança (do último instante em que não liderou sozinho até o fim). `clinch = 0` = decidiu no último lance; `clinch` alto = o vencedor já dominava há muito.
- `decidida_cedo`: % de partidas com `clinch > 0,5`.

**Duração e ritmo**
- Média, mediana, desvio-padrão e P10–P90 do tempo até o fim; % de partidas fora de 10–15 min; % sem fim dentro de 15 min.

**Snowball (o líder aos 3 min vence?)**
- `lider_3_acerta`: % de partidas em que o vencedor já era líder (sozinho ou empatado) aos 180 s. Baselines: 20% (acaso entre 5) e 25% (entre 4 níveis no misto).
- `lider_3_firme`: idem, exigindo líder único aos 180 s (preferência: cobre partidas sem evento de saldo até então; aí não conta).
- Em partidas que terminam antes de 180 s (só possível em B com muito abate) a métrica é omitida.

**Distribuição dos pontos**
- Mínimo, mediana e máximo dos saldos finais; % de bots com saldo negativo; amplitude média `1º − 5º`; desvio-padrão médio dos saldos dentro da partida; % de partidas com empate no topo (após desempate).
- Referência de saúde: os 5 bots devem terminar tipicamente entre o negativo moderado e o positivo alto (saldo negativo é permitido e não é penalizado por si só; o que pesa é a dispersão e o empate excessivo).

**Partidas travadas (fim sem disputa)**
- `travada_fim`: % de partidas com **zero abates nos últimos 120 s**.
- `empate_ponta_ult2`: % de partidas com zero trocas de liderança nos últimos 120 s.
- Razão abates/min nos últimos 2 min ÷ abates/min da partida inteira (ideal ≥ 0,8; < 0,5 = fim morno).

**Campear / fugir**
- Fuga (campo do harness, se disponível): `tempo_fuga_s` por bot = segundos vivo com vida abaixo do limiar `foge` do seu nível e com pelo menos um rival vivo a ≤ 55 m. Relatar % do tempo vivo, por nível e por resultado.
- Campear (campo do harness, se disponível): `tempo_lento_s` por bot = segundos vivo, a ≤ 4 m/s, fora de renascimento e sem rival vivo a ≤ 25 m. Relatar % do tempo vivo e por posição final.
- **Proxies obrigatórios se o harness não tiver esses campos**: (a) bot "evasivo" = dano recebido no quartil inferior da sua partida E (abates + mortes) ≤ 2 E distância percorrida abaixo da mediana da sua partida; (b) bot "campeiro" = distância percorrida < 40% da mediana do seu nível no misto E dano recebido no quartil inferior. Relatar % de partidas-bot em cada proxy. Os proxies são grosseiros e serão marcados como tal no relatório.

**Poderes e carros**
- Vitória e saldo médio por carro (IC 95% de Wilson), na bateria mista (esferas não são sorteadas por carro; alertar se exposição a esferas diferir entre carros).
- Efeito das esferas: taxa de vitória dos bots no terço superior de esferas coletadas **dentro da própria partida** vs terço inferior; correlação de Spearman (dentro da partida, esferas × saldo); uso de poderes por nível.
- No misto: taxa de vitória por nível de bot. **Bot dominante**: um nível vence > 60% das partidas mistas (baseline 20%) ou `clinch > 0,5` em > 40% das partidas. Isso não desqualifica a regra, mas se um nível domina e o fim por pontos concentra finais decididos cedo, o relatório precisa dizer que o problema é do balanceamento dos bots, não só da regra.

## 3. Como se escolhe a "melhor" regra

### Portas de eliminação (qualquer falha ⇒ não pode ser recomendada)
- **P1 — Termina:** ≥ 95% das partidas da bateria atingem a condição de fim em ≤ 15 min.
- **P2 — Duração:** tempo médio até o fim entre **10 e 15 min** (a janela pedida pelo dono). Regras que falham continuam no relatório como referência, mas não vencem.

### Nota ponderada (0–100) entre as regras que passam nas portas
Cada subcritério é normalizado min–max entre as finalistas (0 = pior, 1 = melhor). Empates técnicos de normalização recebem 0,5.

| Bloco | Peso | Subcritério |
|---|---|---|
| Suspense | 35 | mediana de `gap_fim` (menor melhor) 10 · % `gap_fim ≤ 2` 5 · % `virada_ult2` 8 · `trocas_lider` 4 · `clinch` médio (menor melhor) 8 |
| Anti-snowball / domínio | 20 | `lider_3_acerta` (menor melhor) 10 · % `decidida_cedo` (menor melhor) 10 |
| Distribuição | 15 | amplitude média (menor melhor) 5 · desvio-padrão médio dentro da partida (menor melhor) 4 · % empates no topo, alvo 0–5% (acima disso pior) 6 |
| Fluidez do fim | 15 | % `travada_fim` (menor melhor) 8 · razão de abates nos últimos 2 min, limitada a 1 (maior melhor) 7 |
| Duração / estabilidade | 10 | distância da média a 12 min (menor melhor) 6 · desvio-padrão da duração (menor melhor) 4 |
| Certeza de término | 5 | % de partidas com fim (maior melhor) 5 |

### Critérios de desempate e robustez
- **Bootstrap** (2000 reamostragens de partidas, com reposição, mesma semente): recalcular a nota; relatar a probabilidade de cada finalista ser a melhor. A recomendada deve liderar em ≥ 60% das reamostragens.
- **Empate técnico**: diferença de nota < 5 pontos **ou** liderança no bootstrap < 60% ⇒ recomendar a regra mais simples, na ordem tempo puro > pontos puro > híbrido, e dizer isso explicitamente.
- **Híbrido** só é recomendado se passar P1/P2 e superar a melhor regra pura em ≥ 5 pontos e no bootstrap.
- A regra C (backend) é referência: não vence, mas se ficar acima das finalistas o relatório aponta.
- Recomendação final terá sempre a ressalva de que bots não são humanos e de que não houve teste em iPhone.

## 4. Desenho mínimo da bateria (pedido ao harness)

- **Bateria mista (primária): 80 partidas** com 5 bots: um de cada nível (fácil, médio, difícil, ultra) + 5º lugar alternando o nível, de modo que cada nível apareça 20 vezes em cada posição de dificuldade; modelos de carro rotacionados de forma ortogonal ao nível (cada carro exposto igualmente a cada nível). Todos contra todos, sem player.
- **Bateria ultra (teto): 20 partidas** com 5 bots ultra, carros rotacionados.
- Total **100 partidas** (mínimo 90: 72 misto + 18 ultra). Se o tempo permitir, 120 (96 + 24).
- **Horizonte:** se possível, toda partida simulada roda até **15:00 de tempo de jogo** e as regras A(8/10/12/15) e D são lidas como cortes da mesma trajetória (comparação pareada, mesma semente). Se o harness só rodar duração nominal, rotacionar 10/12/15 min e usar cada regra A(T)/D(.,T) somente em partidas com duração ≥ T, exigindo n ≥ 30 por candidata; nesse caso A(15) só vale para o terço de 15 min.
- **Sementes:** uma semente aleatória única por partida, registrada no JSONL; a mesma semente deve reproduzir a mesma partida.
- **Validação da aceleração (3 em tempo real × 3 aceleradas, mesmas sementes):** aceito se, nos 3 pares, o pódio final e abates/mortes por bot forem idênticos e a linha do tempo de 30 em 30 s diferir em ≤ 2 pontos por bot. Se houver divergência maior, os dados acelerados servem só para comparação relativa entre regras (todas lidas da mesma trajetória), e o relatório registra a divergência; nenhuma conclusão dependerá de diferença absoluta pequena entre regras.
- **Campos mínimos por bot/partida** (além dos pedidos pelo Orquestrador): semente, id do bot, nível, carro, abates, mortes, saldo, dano causado/recebido, esferas coletadas, poderes usados, distância, posição final, `tempo_vivo_s`; linha do tempo de saldos a cada 30 s e **log de eventos** `{t, abatedor, vítima, arma}` para reconstruir qualquer instante de término. Opcionais úteis: `tempo_fuga_s`, `tempo_lento_s`, distância por janela de 30 s.

## 5. Riscos e ressalvas já registrados

- Bots não são humanos: leem o minimapa, têm reação em segundos fixos e não "se cansam" nem mudam de estratégia por causa do placar. Um fim por pontos pode ser mais tenso para bots do que para humanos (ou o contrário).
- Sem iPhone: nada aqui cobre desempenho ou experiência em aparelho real.
- Partidas aceleradas com `time_scale` só valem após passar a validação da seção 4.
- Uma bateria de ~100 partidas dá ~±9 pp de incerteza (95%) numa taxa de vitória de 20%; diferenças menores entre carros/níveis serão tratadas como indício, não prova.
- O harness e os dados brutos são do GODOT ENGINEER; a QA só lê os dados, calcula as regras e escreve o relatório e os CSVs em `relatorios/baterias/`.
