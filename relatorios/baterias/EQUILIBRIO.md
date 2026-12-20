# Diário de Equilíbrio dos Carros (Clash of Cars)

Missão autônoma: equilibrar os 4 carros (`Buggy`, `Mini Tanque`, `Interceptador`/Phantom, `Razor`) em partidas FFA de 5 min só com bots (rotação ortogonal nível×carro, `precisao_armas.py`).

## Alvo e Regras de Parada
- **Vitórias:** todos os carros entre **~10% e ~35%** (`4–14/40`, ou `8–28/80` na confirmação).
- **Abates/pontos:** nenhum carro > 30% abaixo da média geral.
- **Confirmação:** ≥ 80 partidas (`ffa80`, 100 aparições/carro).
- **Parada:** alvo atingido na confirmação, ou 8 rodadas, ou 3 rodadas seguidas sem melhora da melhor config.
- **Limites:** máx. `±35%` por variável/rodada; vida `[120, 350]`; dano/alcance dentro de `±60%` do original; manter identidade de cada carro; sem push.

## Referência histórica (antes da correção de `current_scene`)
| Ref | Commit | Partidas | Buggy | Mini Tanque | Interceptador | Razor | Nota |
|---|---|---:|---|---|---|---|---|
| Pré-ajuste (`precisao/`) | `573703e` | 40 | `0/40 (0%)`, 98 ab, 36,6%, 672 d/p, 31,8% s/mun | `16/40 (40%)`, 203 ab, 34,6%, 1013 d/p | `11/40 (27,5%)`, 167 ab, 54,5%, 883 d/p | `13/40 (32,5%)`, 190 ab, 85,3%, 930 d/p | Sem splash, 55 m/s, 70 m, 6 esf vermelhas |
| Pós-buff (`precisao_pos/`) | `93fa354` | 40 | `6/40 (15%)`, 146 ab, 45,1%, 936 d/p, 28,6% s/mun | `16/40 (40%)`, 195 ab, 35,2%, 924 d/p | `6/40 (15%)`, 140 ab, 51,5%, 848 d/p | `12/40 (30%)`, 189 ab, 86,0%, 926 d/p | **`BOTS_BUSCAM_MUNICAO` não rodava** (`current_scene` nulo) |

## Rodadas de Equilíbrio (com `BOTS_BUSCAM_MUNICAO` ativo)

| Rodada | Commit | Mudanças | Pasta | Part. | Vitórias (B / MT / I / R) | Precisão % (B / MT / I / R) | Dano/part (B / MT / I / R) | Abates (B / MT / I / R) | Sem mun % (B / I) | Decisão |
|---|---|---|---|---:|---|---|---|---|---|---|
| **R0** | `e9ebf64` | Correção `current_scene` em `precisao_armas.gd` e fallback `combate.get_parent()` em `bot.gd` (sem mudar números) | `eq_r0_base/` | 40 | `9 / 15 / 9 / 7` (`22,5 / 37,5 / 22,5 / 17,5%`) | `41,4 / 38,8 / 52,8 / 86,5` | `971 / 1086 / 873 / 817` | `166 / 206 / 161 / 164` | `16,6 / 2,8` | MT acima de 35% (15/40, saldo +265); B/I/R quase empatados |
| **R1** | `430cb44` | `Buggy`: reserva `5→8` (12→18 foguetes/vida, pedido do dono) e recarga `3,2→2,8 s` (-12,5%); demais carros inalterados | `eq_r1_pente/` | 40 | `16 / 7 / 11 / 6` (`40,0 / 17,5 / 27,5 / 15,0%`) | `47,0 / 36,7 / 54,0 / 85,3` | `1269 / 907 / 916 / 811` | `230 / 161 / 158 / 169` | `10,0 / 0,8` | **Overshoot**: Buggy > 35% (16/40, saldo +299); ponto ideal entre R0 e R1 |
| **Conf1** | `430cb44` | Confirmação **R1 exata** (`Buggy`: reserva `8`, recarga `2,8 s`; sem mudar números) | `eq_conf1_ffa80/` | 80 | `33 / 26 / 11 / 10` (`41,2 / 32,5 / 13,8 / 12,5%`) | `45,4 / 38,6 / 52,0 / 80,9` | `1183 / 1066 / 831 / 806` | `426 / 435 / 273 / 320` | `13,1 / 2,2` | **Reprovou**: Buggy 33/80 (>28); duo S (B/MT +533/+542) vs duo B (I/R +168/+211) |
| **R2** | `87484cd` | `Buggy`: reserva `8→7` (16 foguetes/vida) e recarga `2,8→3,1 s`; demais inalterados | `eq_r2_meio/` | 40 | `14 / 12 / 9 / 5` (`35,0 / 30,0 / 22,5 / 12,5%`) | `43,5 / 37,1 / 51,0 / 85,1` | `1111 / 1036 / 864 / 836` | `185 / 203 / 161 / 163` | `14,8 / 3,1` | **Passou 40/40!** Todos entre 12,5–35% e abates OK; segue para `ffa80` |
| **Conf2** | `87484cd` | Confirmação **R2 exata** (`Buggy`: reserva `7`, recarga `3,1 s`) | `eq_conf2_ffa80/` | 80 | `19 / 32 / 12 / 17` (`23,8 / 40,0 / 15,0 / 21,2%`) | `45,4 / 38,6 / 50,7 / 83,1` | `1117 / 1058 / 809 / 915` | `391 / 439 / 286 / 363` | `12,1 / 3,2` | **Reprovou**: MT 32/80 (>28, saldo +558); Buggy/Razor perfeitos; I mais baixo (809 d/p) |
| **R3** | `d23dc9b` | `Mini Tanque`: vida `300→265` (-11,7%) e recarga `3,2→3,7 s` (+15,6%); Buggy/Interceptador/Razor intactos | `eq_r3_mini/` | 40 | `7 / 14 / 10 / 9` (`17,5 / 35,0 / 25,0 / 22,5%`) | `42,5 / 38,0 / 53,2 / 84,6` | `1078 / 1026 / 815 / 893` | `188 / 206 / 160 / 182` | `13,3 / 1,9` | **Passou 40/40!** Mortes quase iguais (176–194); segue para `eq_conf3_ffa80/` |
| **Conf3** | `d23dc9b` | Confirmação **R3 exata** (`Mini Tanque`: vida `265`, recarga `3,7 s`; `Buggy`: reserva `7`, recarga `3,1 s`) | `eq_conf3_ffa80/` | 80 | `26 / 29 / 12 / 13` (`32,5 / 36,2 / 15,0 / 16,2%`) | `45,1 / 36,3 / 49,2 / 82,5` | `1088 / 942 / 768 / 781` | `371 / 391 / 273 / 323` | `14,1 / 2,5` | **Reprovou por 1**: MT 29/80 (>28); em 240p, I (`14,6%`) e R (`16,7%`) ~25% atrás em d/p |
| **R4** | `cd7e5f3` | `Interceptador`: dano `2,5→2,9` (+16%); `Razor`: dano `9,0→10,4` (+15,6%); Buggy e MT intactos | `eq_r4_duo_b/` | 40 | `13 / 8 / 13 / 6` (`32,5 / 20,0 / 32,5 / 15,0%`) | `44,6 / 33,1 / 52,9 / 84,9` | `1116 / 858 / 1017 / 830` | `191 / 193 / 180 / 170` | `15,3 / 2,7` | **PASSOU 40/40 com folga!** Abates 170–193 (±6%!) e saldo +156..+214; segue para `eq_conf4_ffa80/` |
| **Conf4** | `cd7e5f3` | Confirmação **R4 exata** (`Buggy`: 7/3,1s; `MT`: 265/3,7s; `Int`: dano 2,9; `Razor`: dano 10,4) | `eq_conf4_ffa80/` | 80 | `26 / 20 / 16 / 18` (`32,5 / 25,0 / 20,0 / 22,5%`) | `44,2 / 35,6 / 49,0 / 82,5` | `1104 / 905 / 864 / 874` | `391 / 369 / 325 / 360` | `16,1 / 0,9` | **✅ APROVADO 80/80!** Todos 20–32,5%, abates 90–108% da média, ≥2 carros/nível (Médio: R 10/B 2; Difícil: 10/9/8/4; Ultra: 15/9/8/4) |

## Configuração Final (`cd7e5f3`, local sem push)

| Carro | Vida (antes → depois) | Dano (antes → depois) | Mun./Reserva (antes → depois) | Recarga (antes → depois) | Vel./Alc. tiro (antes → depois) |
|---|---|---|---|---|---|
| **Buggy** (`missil`) | `180 → 180` | `42 → 42` (+ splash `2,5 m`, 100%→70%) | `1/5 ×2 → 1/7 ×2` (`12→16` foguetes/vida) | `3,2 → 3,1 s` | `55→80 m/s`, `70→105 m` (teto `130 m`) |
| **Mini Tanque** (`espingarda`) | `300 → 265` (-11,7%) | `4,5 → 4,5` (`8` bagos) | `4/40 ×2 → 4/40 ×2` | `3,2 → 3,7 s` (+15,6%) | `120 m/s`, `42 m` |
| **Interceptador** (`metralha`) | `250 → 250` | `2,5 → 2,9` (+16,0%) | `50/300 → 50/300` | `3,0 → 3,0 s` | `170 m/s`, `70 m` |
| **Razor** (`chama`) | `190 → 190` | `9,0 → 10,4` (+15,6%) | `30/180 → 30/180` | `2,6 → 2,6 s` | `32 m/s`, `12 m` |

Outros ajustes ativos desde `93fa354` / `e9ebf64`: 8 esferas vermelhas de 24 (respawn `15 s`, peso `50%` `municao_extra` / `85%` piedade ≤ 40%), busca de esfera vermelha por bots (`BOTS_BUSCAM_MUNICAO`, corrigido `current_scene`), splash granada `6,0 m` / dano `60` (sem autodano, bloqueio por parede), dispersão Buggy `2,4°/0,8°/0,7`, trava `0,5 s` (tol `0,35 s`, cone `5°`/`8°` toque), guiagem `3,2 rad/s`.

## Ressalvas
- Bots não são humanos; o feeling do dono (principalmente Buggy com trava + splash e Razor com `+15,6%` de dano) precisa ser validado jogando.
- Sem teste em iPhone 11 real.
- Nenhum `git push` foi feito; commits locais: `93fa354`, `e9ebf64`, `430cb44`, `87484cd`, `d23dc9b`, `cd7e5f3`.
