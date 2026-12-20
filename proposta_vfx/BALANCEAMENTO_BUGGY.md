# Balanceamento: munição extra, splash e foguete do Buggy (proposta)

Autor: GAME DESIGNER. Só proposta: nenhum `.gd` foi editado, nada commitado, nenhuma bateria rodada. Todas as constantes abaixo devem ficar ajustáveis (`const` no topo do arquivo que as usa).

## 0. Linha de base (lida de `relatorios/baterias/precisao/bruto`, 38 Buggy e 38 Tanque, partidas de 300 s)

| Por partida de 300 s | Buggy | Mini Tanque |
|---|---|---|
| Dano causado | 662 | 974 |
| Abates / mortes | 2,1 / 3,9 | 3,9 / 2,5 |
| Disparos / acertos diretos | 44 / 15,9 (36,5%) | 684 / 235 |
| Tempo sem munição | **91 s (30%)** | 1 s |
| Erros do Buggy (1656 foguetes) | 678 no chão, 338 em obstáculo (61% somam), 605 acertos | |

Precisão do Buggy por nível: fácil 16,5%, médio 39%, difícil 43%, ultra 55%. Por distância (médio a ultra): 0–10 m 61–88%, 20–35 m 51–72%, **35 m+ só 21–32%**. Vitórias no misto (relatório anterior): Tanque 50%, Buggy 0% em 100 aparições.

Leitura: o Buggy morre cedo e fica um terço do tempo sem foguete. Os 12 foguetes por vida acabam, e hoje a munição extra quase não aparece: ~0,4 coleta por minuto × 25% de esfera vermelha × 25% de chance de ser munição = **1 munição extra a cada ~40 minutos** por carro. Os bots não procuram esfera nenhuma (nenhuma regra em `bot.gd`/`bots.gd`).

## 1. Esfera de munição extra

**Já restaura tudo:** `_municiar` (`efeitos_poder.gd:236`) enche pente e reserva de todas as armas e zera as recargas. Não precisa mudar o efeito; só precisa de um teste que confirme (Buggy 1/5 por arma; Tanque 4/40; Sedã 50/300; Razor 30/180).

Meta: ≥ 1 munição extra por 2–3 min para quem está sem munição (hoje 1 por 40 min).

| Alavanca | Hoje | Proposta |
|---|---|---|
| Esferas vermelhas (total fixo de 25) | 6 de 24 | **8 de 24**: recolorir `i=4` (34, 22) de azul e `i=19` (200, −70) de roxa para vermelha. Azul e roxa ficam com 5 |
| Chance de munição extra na vermelha | 25% (1 de 4) | **50%**; recarga rápida 18%, tiro forte 17%, granadas 15% |
| Piedade | não existe | Se o carro está com **≤ 40% da munição total** (carregada + reserva), a chance de munição extra na vermelha sobe para **85%** |
| Respawn da vermelha | 25 s | **15 s** (as outras ficam em 25 s) |
| Bots | não buscam esfera | Sem munição ≥ 60% gasta e nenhum alvo a ≤ 40 m, **vão à esfera vermelha ativa mais próxima (≤ 150 m)**: Médio com ≤ 25% de munição, Difícil e Ultra com ≤ 40%, Fácil não. Constante `BOTS_BUSCAM_MUNICAO` para ligar/desligar |

Custo no mobile: zero (mesmo número de esferas e de nós; muda só o sorteio e o tempo de volta).

Efeito esperado, sem os bots buscando: 0,4 × (8/24) × 50% ≈ 1 a cada 15 min; com piedade e busca dos bots, 1 a cada 2–3 min quando falta munição. **É estimativa**, a bateria confirma.

## 2. Splash (dano por proximidade)

Regra: o carro atingido direto leva 100% do dano da arma (como hoje) e **não** recebe splash também. Todos os outros carros vivos dentro do raio levam splash. Distância medida **até a lataria**: `d = max(distância ao centro − raio_corpo, 0)` (assim carro grande não é favorecido nem punido pelo centro).

```
fator(d) = 1,0                         se d <= NUCLEO * raio          (NUCLEO = 0,25)
fator(d) = lerp(1,0 ; BORDA ; t)       t = (d - NUCLEO*raio) / ((1 - NUCLEO) * raio)    (BORDA = 0,70)
dano = dano_base * fator(d) * SPLASH_ESCALA                            (SPLASH_ESCALA = 1,0)
```

| | Foguete do Buggy | Granada (esfera e Sobrecarga) |
|---|---|---|
| Dano base | 42 (igual ao direto) | **60** (hoje 75) |
| Raio (lataria) | **2,5 m**; núcleo 0,6 m, borda 70% = 29 | **6,0 m**; núcleo 1,5 m, borda 70% = 42 |
| Hoje | zero | 75 no centro, cai linear até ~12 em 7,5 m do centro |

Por que granada 75 → 60: a curva pedida (70% na borda, não ~16%) dá em média ~1,7× mais dano dentro da área (média 0,83 do dano base contra ~0,4 hoje). Com 60 e raio de 6 m, o dano somado sobre a área fica ~1,1× o de hoje e o dano de centro cai 20%; a 3 m da lataria, 54 (hoje ~45); a 6 m, 42 (hoje ~15). Se a bateria mostrar granada dominante, o botão é `SPLASH_ESCALA` ou o dano base.

Regras:
- **Quem lançou:** nenhum autodano (já é assim em `causar`, que devolve 0 se `alvo == autor`). Motivo: o Buggy dispara de perto com frequência e a trava ficaria punitiva; o risco de atirar perto já existe. Constante `AUTODANO = 0,0` pronta para mudar.
- **Escudo, Fantasma, Reforço, Tiro forte:** passar pelo mesmo `causar`/`ajustar_dano` do tiro direto (Escudo absorve, Fantasma ignora, Reforço usa a vida máxima nova, Tiro forte soma +40% de dano). O **raio** do Tiro forte e da Sobrecarga sobe ×1,16 (raiz do +35% de alcance): foguete 2,9 m, granada 7,0 m.
- **Paredes:** um raio do ponto da explosão (0,5 m acima, longe da normal) ao centro de cada alvo dentro do raio; se acerta algo que não é o alvo, splash = 0 para aquele carro. No máximo ~6 raios por explosão.
- **Quando explode:** foguete em carro, chão, parede ou isca; granada em qualquer impacto. Só vale para jogador e bots igualmente. Carros-alvo de treino também levam.
- **Sem efeito novo:** o VFX e o tremor atuais ficam; nenhuma partícula nova.
- **Telemetria:** `dano_splash` já existe no JSON de precisão e hoje é 0. Usar.

**Medição-sombra antes de ligar (recomendado):** primeiro calcular o splash sem aplicar, registrando a distância da explosão ao carro mais próximo, e rodar uma bateria curta. Com isso se escolhe o raio do foguete (2,0 / 2,5 / 3,0 / 3,5 m) com dado real, em vez de chute. Estimativa sem dado: boa parte dos 61% de erros do Buggy cai a menos de 1,5 m da lataria (dispersão de 3,2° a 30 m dá ~1,7 m), então o splash de 2,5 m pode somar +30–50% de dano.

## 3. Foguete do Buggy

| Parâmetro | Hoje | Proposta | Onde |
|---|---|---|---|
| Velocidade do projétil | 55 m/s | **80 m/s** (+45%) | `carro.gd` `tiro_vel` |
| Alcance de busca/trava e tiro | 70 m | **105 m** (+50%) | `carro.gd` `alcance_tiro` |
| Queda sem trava | começa 70 m, chão 120 m | começa **105 m**, chão **170 m** | `combate.gd` `BALISTICA.missil` |
| Dispersão solta / travada / balanço | 3,2° / 1,2° / 1,0 | **2,4° / 0,8° / 0,7** | `mira.gd` `DISPERSAO.Buggy` |
| Tempo de trava (jogador) | 0,8 s | **0,5 s** | `mira.gd` `TEMPO_TRAVA` |
| Cone de trava | 3,5° (toque 6°) | **5,0°** (toque 8°) | `mira.gd` |
| Segurar a trava ao sair do cone | perde na hora | **0,35 s de tolerância** | `mira.gd` |
| Guiagem em voo | mistura exponencial da direção (sem limite de giro útil) | **limite de giro 3,2 rad/s** (~183°/s, raio de curva ~25 m a 80 m/s); 0,12 s reto na saída | `combate.gd` ~l.303 |
| Perde o alvo | nunca (só se morre) | **sem linha de visão por > 0,5 s**, ou alvo a > 80° da direção do foguete: o foguete segue reto e cai | `combate.gd` (raio de visão a 15 Hz) |
| Teto de alcance com Tiro forte/Sobrecarga | 70 × 1,35 = 95 m | 105 × 1,35 = 142 m: **teto de 130 m** | `poderes.gd` / `mira.gd` |
| Alcance preferido do bot | 30 m | **40 m** | `bot.gd` `DISTANCIA.missil` |

Contrajogo mantido: Isca, Fantasma, Cortina de fumaça (a mais de 12 m), esquiva por nitro e parede. Indicador de trava: já existe (`painel.gd:251`); só conferir que mostra a tolerância de 0,35 s.

**Bots (`bot.gd`), por nível**

| Nível | Tempo de trava | Tolerância | Cone | Alcance efetivo (limite de visão) |
|---|---|---|---|---|
| Fácil | não trava (como hoje) | | | 55 m |
| Médio | 0,8 s (hoje) | 0,25 s | 4° | 75 m |
| Difícil | 0,5 s | 0,35 s | 5° | 95 m |
| Ultra | 0,35 s | 0,5 s | 5° | 105 m (visão 130, teto do foguete) |

O erro de mira por nível (7°/3,5°/1,5°/0,4°) não muda: a justiça vem de visão, tempo de trava e tolerância. O Fácil só ganha dispersão, velocidade e splash.

## 4. Metas, riscos e freios

Metas do Buggy após as quatro mudanças juntas (estimativa, a bateria decide):

| | Hoje | Meta |
|---|---|---|
| Dano por partida de 300 s | 662 | **900–1000** (Tanque hoje 974) |
| Acertos diretos | 36,5% | 45–50% |
| Abates / mortes | 2,1 / 3,9 | 3,3–4,0 / 3,2–3,6 |
| Tempo sem munição | 91 s | ≤ 40 s |
| Vitórias no misto | 0% | 15–30% (igual = 25%) |

**Freios (se a bateria passar disso, recuar nesta ordem):** Buggy com dano > 1100 por partida ou > 35% das vitórias no misto: (1) `SPLASH_ESCALA` 1,0 → 0,7; (2) raio do foguete 2,5 → 2,0 m; (3) dano base 42 → 38; (4) velocidade 80 → 70 m/s. Se o Buggy segue abaixo de 700 de dano: tempo de trava 0,5 → 0,4 s e reserva de 5 para 7 por arma.

Riscos:
1. **Buggy forte demais com tudo junto.** Munição cheia + splash + guiado + Tiro forte (42 × 1,4 = 59 por foguete) ou Sobrecarga (20 s de munição cheia, +35% de alcance, granada a cada 4 s). Por isso ligar em etapas (§5) e manter o teto de 130 m.
2. **Mini Tanque continua dominante** (974 de dano, 2,5 mortes). Esta rodada não mexe nele; se o Buggy subir sem o Tanque cair, o Tanque ainda fica na frente. Ele também fica mais exposto ao splash (o maior raio de corpo), o que ajuda. Ajuste do Tanque (vida 300, espingardas) é pauta separada, a decidir com o QA depois da bateria.
3. **Esferas vermelhas viram ponto de briga.** 8 esferas com respawn de 15 s e bots que as buscam: risco de campear. Mitigação: a busca só liga com pouca munição e sem alvo a ≤ 40 m; `BOTS_BUSCAM_MUNICAO` desliga; QA confere se as mortes perto de esfera vermelha sobem.
4. **Granada de Sobrecarga:** até 5 granadas em 20 s, cada uma de 60 × 1,4 = 84 no centro, com raio 7,0 m: pode tirar 250–300 de vida de quem fica parado. Se aparecer como causa de morte dominante, subir o intervalo de 4 s para 5 s.
5. **Comparação de bateria:** mudar bots (busca de esfera) junto com armas mistura efeitos. Por isso etapas separadas.
6. **Guiado sem limite de giro hoje** é mais ágil de perto do que a proposta; a perda de agilidade a < 25 m é intencional (menos acerto cirúrgico, mais splash).

## 5. Ordem de entrega e testes

| Etapa | O que liga | Bateria curta (≥ 40 partidas de 5 min, misto, mesmo `precisao_armas`) |
|---|---|---|
| 0 | Telemetria: distância do erro à lataria; splash calculado e não aplicado | Escolher o raio do foguete |
| 1 | Splash do foguete e da granada | Buggy: dano, `dano_splash`, abates; granada: mortes por `granada` |
| 2 | Velocidade, alcance, dispersão, trava e guiagem (+ bots) | Precisão por faixa de distância (35 m+ de 21–32% para ≥ 40%) |
| 3 | Esfera: vermelhas 8, pesos, piedade, respawn 15 s | Coletas por carro e munição extra por partida; tempo sem munição |
| 4 | Bots buscam esfera vermelha | Mortes perto de esfera, tempo sem munição, distância percorrida |

Testes de aceite: splash (centro 100%, núcleo 100%, borda 70%, fora 0; parede bloqueia; Fantasma 0; Escudo absorve; Reforço; autodano 0; Tiro forte +40% dano e ×1,16 de raio); munição extra enche as 4 armas; trava (0,5 s, tolerância 0,35 s, perde sem visão); bots por nível; desempenho mobile igual (1 laço sobre ≤ 6 carros e ≤ 6 raios por explosão; raio de visão do foguete a 15 Hz).

## 6. O que não foi verificado

- Nenhuma dessas mudanças foi rodada; as metas da §4 e o efeito do splash são estimativa a partir da linha de base de 300 s (38 partidas por carro, bots), não medida.
- Não medi a distância dos erros à lataria (a telemetria atual não registra); por isso a etapa 0.
- A taxa de coleta de esferas (0,4/min) vem do relatório de 15 min (5,95 por carro); a bateria de precisão não registra coletas.
- Sem teste em iPhone/celular real.
