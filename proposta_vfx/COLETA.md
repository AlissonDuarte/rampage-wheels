# Coleta e recusa de esfera de poder (ART DIRECTOR)

## Reuso e contrato (zero shader/textura novos, respawn intacto)
- **Sem shader ou textura novos:** reusar `jogo/shaders/aura_poder.gdshader` (anel + disco aditivo) e `jogo/shaders/isca_poder.gdshader` (`coluna = false`, bolha Fresnel aditiva), ambos `unshaded`, sem textura e sem `depth_texture`. Sem `OmniLight3D` e sem `material_overlay` nas 45 superficies do carro.
- **Nao quebrar respawn (25 s) nem `testes/poderes.gd`:**
  - Na **coleta**, `esferas_poder.gd` continua marcando `orb.ativa = false` e `orb.no.visible = false` **no mesmo frame**, sem alterar `orb.no.position` (animado por `_flutuantes` em `arena.gd`). A animacao roda num **pool fixo de 3 slots** pre-criados no combate (round-robin, zero alocacao por frame).
  - Na **recusa** (`not pc.vazio()`, no debounce de `_contato`), `orb.no` continua `visible = true` e `orb.no.position` intacto: animar apenas o filho interno `vis = orb.no.get_child(0)` (posicao base `(0, -0.6 * s, 0)` e escala base `Vector3.ONE * s`, com `s = raio * 0.6`).
- **Cores (`Poderes.cor(categoria)`):** Azul `#2FA8FF`, Vermelha `#FF4A3D`, Verde `#3EE07A`, Roxa `#B45CFF`, Dourada `#FFC21F` (`raio = 1,5 m`; demais `0,9 m`). Brilho claro das faiscas: `cor.lightened(0.55)`.

## 1. Coleta — Jogador (duracao total `0,42 s`)
| Etapa | Tempo | Peca / arquivo | Valores exatos |
|---|---|---|---|
| **Estouro no ponto** | `0,00 -> 0,30 s` | 1 `QuadMesh` 1x1 m horizontal em `onde`, `aura_poder.gdshader` (`cor`, `nivel = 1.0`) | Escala abre `0,8 * raio -> 3,6 * raio` (dourada `4,2 * raio`, `TRANS_QUAD`, `EASE_OUT`); `visivel` `1,0 -> 0,0` |
| **Faiscas radiais** | `0,00 -> 0,32 s` | 1 `GPUParticles3D` `one_shot` (`explosiveness = 0.95`), `BoxMesh` `0,05 x 0,24 x 0,05 m` (`align_y = true`), `unshaded` + `blend_add` | **PC: 10 particulas / Mobile: 6**; rampa `cor.lightened(0.55) -> cor -> alpha 0`; vel `5..9 m/s` radial XZ + `+2 m/s` Y; `gravity = (0, -14, 0)` |
| **Esfera voando ao carro** | `0,00 -> 0,34 s` | 1 `SphereMesh` (16x8, `r = 1 m`) do pool, `isca_poder.gdshader` (`coluna = false`, `cor`, `pisca = 0`) | **0,00..0,10 s (pop+subida):** sobe `+0,55 m`, estica `(0.9, 1.18, 0.9) * raio`, gira Y `10 rad/s`, `forca = 1,6`. **0,10..0,34 s (voo):** curva quadratica (arco `+1,1 m` Y) ate `carro.centro()` atualizado por frame; escala `0,95 -> 0,18 * raio` (`EASE_IN`); some aos `0,34 s` |
| **Pulso no carro (vira aura)** | `0,28 -> 0,46 s` | Proprio no `AuraPoder` (`jogo/scripts/aura_poder.gd`, `aura_poder.gdshader`), 0 malhas novas | Metodo `pulso_coleta()`: escala salta `0,60 -> 1,72` (pico em `0,07 s`) `-> 1,35` (`ESCALA_GUARDADO`), `nivel` `0,85 -> 0,0` em `0,18 s`, `visivel = 1,0` |
| **HUD (`painel.gd` + toque)** | `0,00 -> 0,36 s` | Selo em `_poder()` (`painel.gd`) e botao `"poder"` (`controles_toque.gd`) | **Icone (`bc`):** pop elastico `escala 0,55 -> 1,32 (0,12 s) -> 1,00 (0,32 s)`. **Caixa `rect_poder()`:** borda `3,5 -> 2,0 px` em `cor.lightened(0.45)` + `draw_arc` em `bc` abrindo `raio -> raio * 1,8` (alpha `0,85 -> 0`) em `0,22 s`. **Mobile botao `"poder"`:** pulso de raio `1,0 -> 1,22 -> 1,0` + anel `r -> r + 18 px` em `0,28 s` |

## 2. Coleta — Bots (discreta e so de perto, `0,24 s`)
- **Corte por distancia e fumaca:** se `cam.global_position.distance_to(onde) > 45 m` no mobile (`65 m` no PC) ou `Poderes.oculto_para(bot, cam.global_position)` (Cortina de fumaca `> 12 m`), **nao tocar VFX** (apenas `orb.no.visible = false`).
- **Perto (`<= 45 m` mobile / `<= 65 m` PC):** **0 particulas**, sem HUD. So a esfera do pool mais discreta (`escala 0,75 -> 0,15 * raio`, `forca = 1,0`, voo direto em `0,24 s`) + anel curto no ponto (`0,8 -> 2,2 * raio`, `visivel 0,65 -> 0,0` em `0,22 s`) + pulso leve na `AuraPoder` do bot (`escala 1,52 -> 1,35`, `nivel 0,45 -> 0,0` em `0,15 s`).

## 3. Recusa / Esfera ignorada (ja ha poder guardado, `0,28 s`)
Sem flash de coleta, sem faiscas, sem voo e sem trocar a cor da `AuraPoder`:
- **Tremida na esfera (`0,28 s`):** em `vis = orb.no.get_child(0)`, empurrao horizontal curto afastando do carro (`dir_xz * 0,14 m * (1 - u)`) somado a tremida amortecida (`lateral * sin(u * TAU * 2.5) * 0,11 m * (1 - u)`), voltando a `(0, -0.6 * s, 0)`. Nos primeiros `0,07 s`, achatar escala para `s * Vector3(1.08, 0.88, 1.08)` e restaurar `Vector3.ONE * s`.
- **Bots:** aplicar a tremida acima somente se a camera estiver a `<= 30 m` (mobile) / `<= 45 m` (PC); sem som e sem HUD.
- **HUD do jogador (`0,26 s`):** `rect_poder()` (e o botao `"poder"` no toque) treme na horizontal `dx = sin(u * TAU * 2.0) * 5.0 * (1.0 - u)` px (`+-5 px`, 2 ciclos) com a borda acesa na cor do poder **ja guardado** (`alpha 1,0`), mostrando por que recusou e onde gastar (`[Q]` / botao).

## Custo no iPhone 11
- Repouso: **0 draw calls extras** (slots do pool com `visible = false` e `emitting = false`).
- Pico durante `0,34 s`: **+3 draw calls** na coleta do jogador (1 esfera + 1 anel + 1 jato de 6 faiscas; o pulso no carro usa o quad ja existente de `AuraPoder`) e **+2 draw calls** por `0,24 s` na coleta de bot proximo (sem particulas). Recusa: **0 draw calls extras** (mexe so na transformacao do filho ja existente da esfera + `queue_redraw()` da HUD).

## Nao verificado
Especificacao visual nao rodada no Godot nem medida em iPhone 11 fisico; nenhum `.gd` foi editado.
