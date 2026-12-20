# Rampas da Arena 1 — nova posição (proposta de design)

Autor: GAME DESIGNER. Só proposta: nenhum `.gd` do jogo foi editado e nada foi commitado. Coordenadas em metros, `x` e `z` do Godot (norte = −Z). `salto(Vector2(x, z), graus)` recebe o **centro** da rampa; a subida aponta para `s = −(sin g, cos g)`; pé = centro − 6,5·s; ponta = centro + 6,5·s.

## 1. Por que as 19 de hoje não funcionam

Medi a arena montada (relevo, aderência `terreno_em`, colisões) com 50 m de corredor atrás de cada pé e 40 m de pouso depois da ponta. Só `D9` (−118, 40) passa. `D1` (0, 186) passa na geometria, mas os 50 m dela são lama (aderência 3,5).

| Problema | Rampas |
|---|---|
| Corredor com obstáculo (pedra, caixote, árvore) | S2 S3 S4 S5 S6 S7 D2 D3 D4 D5 D6 D10 D12 |
| Corredor com desnível de 2 m ou mais (montanha, barranco, margem) | S2 S3 S4 S6 S7 D2 D3 D5 D6 D7 D8 D10 |
| Corredor atravessa água ou lama | S4 S6 D1 D2 D4 D7 D8 D10 D12 |
| Pouso com parede, pedra ou queda de 3–15 m | S1 S2 S3 S6 D2 D3 D4 D5 D6 D7 D8 D11 D12 |

(`S` = `_saltos()` do `arena.gd`; `D` = lista "saltos novos" de `zonas.gd:147`, na ordem.)

## 2. Quanta corrida precisa de verdade

Medido com `carro.gd` em reta de asfalto, saindo parado (ferramenta em `rampas_ferramentas/`):

| Carro | 20 m/s (72 km/h) | 24 m/s (86 km/h) | 28 m/s (101 km/h) |
|---|---|---|---|
| Buggy | 39 m | 63 m | 101 m |
| Mini Tanque | 35 m | 57 m | 92 m |
| Sedã | 31 m | 48 m | 77 m |
| Razor | 30 m | 46 m | 72 m |

(Mesmos números na areia plana, +2 a +13 m aos 24–28 m/s.) A faixa de setas põe o carro a 32–40 m/s na hora (36 × `vel`) e ele chega a 39,5 (Tanque), 42 (Buggy), 45 (Sedã) e 47 m/s (Razor) durante os 2 s.

- **45 m de reta livre ⇒ 22–24 m/s na ponta.** É a meta do dono (35–50 m) e a velocidade-base de projeto.
- **Faixa de setas 21 m antes do pé ⇒ 36–47 m/s.** Dá o salto "grande" sem depender de corrida longa.

## 3. Meta de salto (para o engenheiro calibrar)

Hoje: `lancar(min(embalo · 0,5246 · 0,9, 15))`. Fórmula do salto: apogeu acima da ponta `= vy²/52`; alcance medido da ponta, com queda de 4,4 m da ponta ao chão.

| Velocidade na ponta | Hoje: vy / apogeu / alcance | Meta: vy / apogeu / alcance |
|---|---|---|
| 22 m/s (45 m de corrida) | 10,4 / 2,1 m / 24 m | 13,9 / **3,7 m** / 29 m |
| 26 m/s | 12,3 / 2,9 m / 32 m | 16,4 / 5,2 m / 39 m |
| 30 m/s | 14,2 / 3,9 m / 40 m | 18 / 6,2 m / 48 m |
| 36 m/s (setas, Buggy e Tanque) | 15 / 4,3 m / 50 m | 18 / **6,2 m** / 58 m |
| 45 m/s (setas, Sedã e Razor) | 15 / 4,3 m / 64 m | 18 / 6,2 m / 72 m |

(Cálculo cinemático com `GRAVIDADE = 26`; **não medido em jogo**. Valores "hoje" assumem que `lancar` substitui `velocity.y`, como em `carro.gd:792`.)

Como chegar na meta, sem mexer em física de direção: ganho `0,9 → 1,2` em `arena.gd:812` e teto `15 → 18`. Alternativa ou reforço: `ALTO` da rampa de 4,4 para 5,0 m. Critérios de aceite: **22 m/s ⇒ apogeu ≥ 3,5 m acima da ponta e alcance ≤ 32 m; 36 m/s ⇒ apogeu ≤ 6,5 m e alcance ≤ 60 m; 45 m/s ⇒ alcance ≤ 75 m** (para caber nas zonas de pouso). Atenção: o poder **Baixa gravidade** (38% da gravidade) estica o alcance ~2,6×; fica fora da zona livre e é aceitável. Verificar também se o pouso de ~10 m de queda não gera dano (hoje só suspensão e som, `carro.gd:813-817`).

## 4. Layout: 6 rampas (de 19)

Regra de escolha: cada rampa em reta plana de aderência normal, longe de região de luta, pousando no mesmo nível do chão (nenhuma rampa leva a um mirante novo). Os números "corredor" e "pouso" abaixo vêm da medição com 12 das 19 rampas antigas removidas (ver §9): desnível ≤ 0,6 m no corredor, aderência ≥ 9 no pouso e 0 obstáculos, com duas exceções que a reserva de §6 resolve: pouso de **NO** (2 pedras aleatórias do `campo_aberto`) e pouso de **E2** além de 64 m (aglomerado (−8, 50)). Nos eixos, a lateral de 5 m do corredor encosta em neve (a pista tem 10 m); o carro anda no asfalto.

| ID | Centro (x, z) | `graus` | Sobe para | Pé → corredor (largura 10) | Ponta → pouso livre (largura 14) |
|---|---|---|---|---|---|
| **E1** Eixo Leste | (118, 0) | 90 | oeste | pé (124,5; 0); corredor até (171; 0): **46,5 m** | de (110; 0) a (41,5; 0) |
| **E2** Eixo Sul | (0, 122) | 0 | norte | pé (0; 128,5); corredor até (0; 171): **42,5 m** | de (0; 114) a (0; 45,5) |
| **E3** Eixo Oeste | (−118, 0) | 270 | leste | pé (−124,5; 0); corredor até (−171; 0): **46,5 m** | de (−110; 0) a (−41,5; 0) |
| **M** Mirante | (70, −94) | 280 | leste, desviando 10° ao norte | descida do mirante (x 0→42) + plano até o pé (63,6; −92,9) | de (77,9; −95,4) a (133,5; −105,2) |
| **NO** Noroeste | (−128, −58) | 300 | nordeste | pé (−133,6; −54,8); corredor até (−176,9; −29,8): **50 m** | de (−121,1; −62) a (−72,2; −90,3) |
| **SE** Sudeste | (80, 46) | 270 | leste | pé (73,5; 46); corredor até (23,5; 46): **50 m** | de (88; 46) a (144,5; 46) |

Pouso = 70 m depois da ponta nos eixos (E1–E3 têm setas; o alcance chega a 72 m com Sedã e Razor; o pouso termina no pé da montanha, r ≈ 42, onde o chão ainda é plano) e 58 m nos demais (M, NO, SE; sem setas o alcance fica em 48 m ou menos). Faixas de setas novas (usar `a.turbo(p, ang)`, ângulo da direção do movimento):

| Faixa | Centro | `ang` | Distância até o pé |
|---|---|---|---|
| Setas E1 | (146, 0) | π | 21,5 m |
| Setas E2 | (0, 150) | −π/2 | 21,5 m |
| Setas E3 | (−146, 0) | 0 | 21,5 m |

E1–E3 são os saltos "grandes" (setas); M, NO e SE são saltos "médios" sem setas (a descida do mirante dá embalo extra no M).

### Por que estes lugares

- **Eixos (E1–E3):** as três retas de asfalto entre os anéis (97 m, 10 m de largura, planas, aderência 1,15) já são os únicos corredores prontos. A esfera de poder de cada ponta (165, 4), (4, 165), (−165, 4) fica no início do corredor: pegar e correr para a rampa. O pouso cai no anel interno (r 53–65), antes da montanha (r < 48).
- **Mirante (M):** reaproveita a descida existente de 42 m do mirante (9 m de altura) como corrida. É a rampa "premium" (velocidade mais alta). O desvio de 10° afasta o pouso 18 m dos buracos do subterrâneo (z −87…−78).
- **NO e SE:** ocupam os dois quadrantes que sobram livres (os outros têm subterrâneo, cidade, canyon, oásis, neve ou dunas). Cada um fica a ≥ 60 m de qualquer base (NO: 73 m do ponto de partida do oeste).
- **Sem rampa no SO e NE:** no SO, os pontos que passaram na medição pousam a 13–25 m da esfera do oeste (−165, 4) (armadilha de esfera) ou a 5 m do rio; os demais batem em árvore ou água, e E2/E3 já atendem esse lado. NE é subterrâneo (4 bocas abertas no chão) e cidade.

## 5. Sem campear e sem facilitar abates

1. **Nada elevado:** nenhuma rampa pousa em plataforma. Altura do pouso = altura do chão ± 1 m.
2. **Zona reservada:** corredor + pouso são retângulos reservados. Nenhuma pedra, caixote, tambor, árvore ou aglomerado pode nascer dentro (ver §6). Pouso é campo aberto, visível dos dois lados.
3. **Tempo no ar ≤ 1,6 s** (meta de §3), o que limita o intervalo em que o carro não desvia.
4. **Distâncias:** rampa e corredor a ≥ 60 m de qualquer base; pontas a ≥ 50 m entre si (mínimo atual: E1 e SE, 52 m); as faixas dos 6 saltos não se cruzam.
5. **Esferas:** nenhuma esfera de poder a ≤ 12 m de um pé de rampa. Exceção intencional: a esfera de cada ponta dos eixos, a 40+ m do pé, no início do corredor.
6. **Risco conhecido:** a parede da ponta (4,4 m) cobre quem para logo à frente dela. Fica a céu aberto e a nenhum ponto elevado; aceito.
7. **Limitação:** a esfera (120, 30) fica 16 m ao lado do pouso de SE; é aceitável (risco-recompensa) e não precisa mover.

## 6. Conflitos conhecidos com listas fixas de `arena.gd` (o engenheiro decide como resolver)

- `quebravel` em (6, 82): dentro do corredor de E2; mover para x ≥ 14.
- `quebravel` em (−58, 8): a 1 m da borda do pouso de E3; mover para z ≥ 14.
- Aglomerado de pedras (−8, 50): dentro do pouso de E2 (largura 14) a partir de 64 m; mover para (−18, 50).
- Aglomerado (22, 52): encosta no início do corredor de SE; mover para (22, 60).
- Pedras de `campo_aberto` (aleatórias): a validação achou duas em (−83, −89) e (−79, −86), no pouso de NO. Solução geral: uma lista `RAMPAS` com retângulos reservados; `livre()` devolve `false` dentro deles e `_obstaculos`, `quebravel`, `_cacto`/palmeiras e `Zonas.*` conferem a lista. Mudar a quantidade de sorteios muda a posição das outras pedras (semente fixa 2026), o que é aceitável.

## 7. Bots

Hoje o bot só passa por uma rampa por acaso; o desvio por raio ignora rampa (`bot.gd:190`, normal.y < 0,6) e só procura faixa de setas (`bot.gd:216-221`). Proposta (mesmo molde das setas, com `arena._pontas`, que já guarda ponta, sentido, inclinação e altura):

- **Escolha:** em caminho longo (meta a > 60 m), se o pé de uma rampa está a ≤ 45 m, o ângulo para a ponta fica dentro de 12° do sentido de subida e a rampa leva na direção da meta (`dot(meta − ponta, sentido) > 0`), o bot mira o pé e vai.
- **Execução:** gás cheio da entrada até 4 m depois da ponta; volante reto (sem desvio por raio) nessa janela.
- **Níveis:** Fácil nunca usa; Médio usa com 30% de chance por passagem; Difícil e Ultra sempre que alinhados. Não usa com vida < 40% nem com inimigo travado a < 25 m.
- **Faixa de setas:** os eixos já têm a faixa certa na frente do pé; o bot que usa setas aproveita sem regra extra.
- **Minimapa:** hoje cada rampa marca 4,5 m (menos de 2 px a 3 m/pixel). Subir para 6 m e usar uma cor única para as 6.

## 8. Testes de aceite sugeridos (para o engenheiro)

1. **Salto medido:** carro parado a 46 m do pé, acelerador cheio em reta, para cada um dos 4 carros; registrar velocidade na ponta, apogeu acima da ponta, alcance até o toque. Antes e depois. Meta: §3.
2. **Com setas (E1–E3):** repetir saindo parado a 4 m antes da faixa.
3. **Corredor e pouso livres:** rodar `rampas_ferramentas/valida_rampas.gd.txt` (renomear para `.gd`; instruções no topo do arquivo): 0 obstáculos, desnível ≤ 1 m no corredor, ≤ 1,6 m no pouso, aderência ≥ 9.
4. Testes já existentes (física, colisões, bots, minimapa, desempenho), mais fotos de cima do mapa e do salto em PC e celular.

## 9. O que não foi verificado

- Nenhum salto foi rodado no jogo; os números de §3 são cálculo cinemático. A única medição real é a de corrida (§2) e a varredura estática do mapa (§4).
- A validação removeu 12 das 19 rampas antigas antes de medir (as outras 7 não foram achadas pelo filtro de forma do colisor); se uma delas bloquear um corredor novo, o teste do engenheiro vai pegar.
- Os obstáculos foram medidos com raios horizontais a 0,9 m de altura em 3 faixas; não pega objeto baixo ou alto que não bloqueie o carro, nem vegetação sem colisão.
- Sem teste em celular real nem em iPhone.
- Não medi bots usando as rampas; §7 é só proposta.

## Arquivos

`rampas_ferramentas/`: `valida_rampas.gd.txt` (relevo, aderência e obstáculos por rampa, entrada em JSON como `exemplo_entrada.json`), `arranque_carros.gd.txt` (distância e tempo até cada velocidade), `busca_corredores.gd.txt` (varredura que gerou as candidatas). Extensão `.txt` para não entrar no projeto; renomear para `.gd` e rodar com `godot --headless --path jogo --script <caminho>`; a validação lê a variável de ambiente `RAMPAS_ENTRADA` com o caminho do JSON.
