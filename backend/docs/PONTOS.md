# Pontuação e fim de partida

Este documento cobre duas coisas diferentes, que não devem ser confundidas:

1. **Saldo e colocação** (quem venceu a partida) e **fim da partida**: regra do dono.
2. **Pontos de recompensa** (XP, moedas, troféus): fórmula de balanceamento inicial.

## 1. Fim da partida e colocação

- **Saldo** de cada jogador: `+2` por abate e `-1` por morte
  (`SCORE_KILL_POINTS` e `SCORE_DEATH_POINTS`). No duo, os dois ocupantes somam
  as estatísticas do carro.
- **Fim da partida**: o que vier primeiro entre
  - alguém chegar a **20 pontos de saldo** (`MATCH_TARGET_SCORE=20`), ou
  - passarem **12 minutos** (`MATCH_DURATION=12m`, 720 s).
- **Vencedor**: maior saldo no fim da partida.
- **Colocação (ranking)**: saldo em ordem decrescente. Empate de saldo: menos mortes;
  depois mais dano causado. Empate total divide a colocação e a seguinte pula
  (ranking de competição: 1, 1, 3).
- **Bots**: entram no ranking, mas nunca recebem recompensa.
- **Validação no backend**: o backend não confere se a partida realmente acabou
  pelo alvo ou pelo tempo. Ele confia no servidor de partida (token de serviço) e só
  aplica sanidade: nenhum número negativo e nenhum valor acima de 5x o teto de
  pontuação (seção 3). Isso é uma escolha consciente; uma verificação mais forte
  exigiria o servidor enviar a duração e o motivo do fim.

Regras anteriores que saíram de uso: o ranking por abates (depois mortes e dano) e
a variável `KILL_TARGET` (8 min). Ambos foram substituídos pelo saldo e por
`MATCH_TARGET_SCORE`/`MATCH_DURATION`.

## 2. Pontos de recompensa

Cada jogador humano recebe:

```
pontos = max(SCORE_MINIMUM, floor(f(desempenho) * multiplicador(colocação)))
f = 10*kills - 4*deaths + 0,01*distance_m + 0,02*damage_dealt + 0,02*damage_healed + 2*orbs_collected
f usa o valor de cada fator limitado ao teto antes do cálculo, e nunca fica negativo (vira 0).
```

| Fator | Peso padrão | Teto padrão (anti-farm) |
| --- | --- | --- |
| abates (`kills`) | +10 | 100 |
| mortes (`deaths`) | -4 | 100 |
| distância (`distance_m`) | +0,01 | 20.000 m |
| dano causado (`damage_dealt`) | +0,02 | 50.000 |
| dano curado (`damage_healed`) | +0,02 | 50.000 |
| esferas coletadas (`orbs_collected`) | +2 | 200 |

Multiplicador pela colocação (padrão): 1º = 3, 2º = 2, 3º = 1,5, 4º = 0,2, 5º = 0,1.
O mínimo é `SCORE_MINIMUM=1` (4º e 5º recebem valor simbólico, nunca zero).

**Conversão para progressão (proposta, não definitiva):**

- `XP = pontos`
- `moedas = pontos`
- troféus: não vêm dos pontos; sobem ou descem pela colocação (rank, veja `API.md`); carro que não causou dano não ganha (mas pode perder)
- `nível = 1 + XP total / 1000` (divisão inteira)
- **Bônus solo (fila pública)**: quem joga solo ganha 20% a mais em XP, moedas e troféus ganhos
  (arredondado ao inteiro mais próximo). Perdas de troféus, duo e sala personalizada não mudam.
  Solo e duo somam no mesmo rank.

Esses valores são sugestões iniciais para balanceamento. Todos os pesos, tetos e
multiplicadores são configuráveis por variável de ambiente.

## 3. Sanidade e idempotência

- Teto de sanidade do `/finish`: cada fator pode chegar a 5x o teto de pontuação;
  acima disso o resultado inteiro é recusado com `400`.
- Idempotência: a partida muda para `finished` dentro de uma transação com
  `SELECT ... FOR UPDATE`. Reenviar o `/finish` responde `already_finished=true` e
  não grava nada de novo (XP, moedas, troféus e ledger só são lançados uma vez).

## 4. Configuração

| Variável | Padrão | Significado |
| --- | --- | --- |
| `MATCH_TARGET_SCORE` | 20 | saldo que encerra a partida (1 a 1000) |
| `MATCH_DURATION` | 12m | limite de tempo (1 min a 60 min) |
| `SCORE_KILL_POINTS` | 2 | pontos de saldo por abate (0 a 1000) |
| `SCORE_DEATH_POINTS` | 1 | pontos de saldo perdidos por morte (0 a 1000) |
| `SCORE_WEIGHT_<FATOR>` | ver tabela | peso de cada fator da recompensa |
| `SCORE_CAP_<FATOR>` | ver tabela | teto de cada fator da recompensa |
| `SCORE_MULTIPLIER_1` a `_5` | 3, 2, 1.5, 0.2, 0.1 | multiplicador por colocação |
| `SCORE_MINIMUM` | 1 | valor mínimo de recompensa |

Fatores de `SCORE_*`: `KILLS`, `DEATHS`, `DISTANCE_M`, `DAMAGE_DEALT`,
`DAMAGE_HEALED`, `ORBS_COLLECTED`.

Os valores acima são os padrões do código e do `docker-compose.yml`. Ajustes de
balanceamento são decisão do dono.
