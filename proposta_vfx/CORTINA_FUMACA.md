# Cortina de fumaca (estilo PUBG / DayZ) — ART DIRECTOR

## Levantamento e novos assets criados
- **Porque a atual falha:** `cortina_fumaca.gd` usava `chama.gdshader` (`calor = 0`) + `chama_ruido.png`. O `chama.gdshader` faz 2 leituras de textura por pixel e sobe `corte -> 0,95` com `idade^2`, rasgando a baforada em fiapos furados ja na metade da vida; alem disso `VIDA = 4 s` e `scale = 2,3..3,6` (~3..5 m) nunca acumulavam um domo maior que o carro, e na camera 3a pessoa varios quads cobriam 100% da tela (`1% low = 12 fps`). Em `BinbunVFX_Vol2`, `explosion_smoke.gdshader` usa `ALPHA_SCISSOR_THRESHOLD = 0.5` + `normal_texture` + `light()` (recorte duro cartoon, pesado e sem borda macia).
- **Criados (prontos em `jogo/`, zero `.gd` editado):**
  1. `jogo/texturas/fumaca_cortina.png` (`512x512` RGBA, sprite sheet `2x2` = 4 nuvens cumulus gasosas de `256x256` cada, `alpha = 0` garantido nas bordas das celulas, miolo denso `alpha ~0,92` e halo externo macio; RGB guarda volume 3D pre-iluminado suave `0,56..1,00`). Com espelhamento horizontal por particula = **8 formas unicas** em **1 unica leitura de textura**.
  2. `jogo/shaders/cortina_fumaca.gdshader` (`unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled`; 0 `depth_texture`, 0 `OmniLight3D`, 1 `texture()`). Pinta a barriga densa branco-fumaca, a **coroa superior escura estilo PUBG** (`v_topo` fixo ao topo da tela mesmo enquanto o puff gira devagar `+-0,45 rad`) e o **leve calor dourado da esfera** nos lobos iluminados.

## Cor, alpha e fade (uniforms de `cortina_fumaca.gdshader`)
| Parametro | Valor padrao | Papel visual |
|---|---|---|
| `cor_clara` | `#EDEBE3` (`0.93, 0.92, 0.89`) | Massa iluminada branco-fumaca (barriga/frente do domo, `image.png` e `image-3.png`) |
| `cor_media` | `#BDBDB8` (`0.74, 0.74, 0.72`) | Dobras internas acinzentadas entre os lobos da nuvem |
| `cor_borda_sup` | `#4A4F57` (`0.29, 0.31, 0.34`) | Borda/coroa superior mais escura do domo (assinatura PUBG `image.png`, mais forte nos puffs altos/maduros `idade > 0,4`) |
| `cor_ouro` / `tom_dourado` | `#FFD980` / `0,14` (ajustavel `0..1`) | Toque quente sutil da esfera dourada (`0,14` = branco-fumaca quente; `1,0` = fumaca amarela DayZ `image-2.png`) |
| `opacidade` | `0,93` (PC) / `0,96` (mobile) | 2 a 3 puffs sobrepostos ja fecham **>99% de oclusao** (esconde 100% da silhueta do carro) |
| **Fade de vida** | Entrada `0..8%`; cheia `8..58%`; saida `58..100%` | Fica gorda e opaca ate `58%` da vida (acumula o domo); nos ultimos `42%` dissolve das bordas para dentro sem abrir buracos no meio |

## Parametros do emissor (`cortina_fumaca.gd`, poder ativo por `10,0 s`, `local_coords = false`)
| Item | PC | Mobile (iPhone 11) | Por que |
|---|---|---|---|
| `amount` | **132** | **34** | Poucos puffs enormes no mobile reduzem overdraw mantendo parede fechada |
| `lifetime` (`VIDA`) | **6,4 s** | **5,4 s** | Tempo suficiente p/ acumular domo de 16 m parado e rastro de 35-55 m andando |
| `fixed_fps` / `draw_order` | `30` / `DRAW_ORDER_VIEW_DEPTH` | `30` / `DRAW_ORDER_VIEW_DEPTH` | Ordenacao por profundidade da camera evita "pulo" da coroa escura ao rodear o domo |
| Malha `draw_pass_1` | Octogono `1x1 m` (8 lados, 6 tris) | Octogono `1x1 m` (8 lados, 6 tris) | Corta **~29% dos cantos transparentes** de cada quad gigante (aceita `QuadMesh` 1x1 tambem, `UV` `0..1` igual) |
| `emission_shape` | `BOX` extents `(1.5, 0.35, 2.2)`, offset `(0.0, 0.75, 0.45)` | igual | Nasce na largura do chassi/traseira; em movimento ja engole os 2/3 traseiros do carro (`image-3.png`) |
| Expansao radial (`spread` / `flatness`) | `direction = (0, 0.32, 0)`, `spread = 180`, `flatness = 0.65` | igual | `flatness = 0.65` espalha os puffs para os lados rente ao chao antes de subir (forma muralha larga, nao chamine fina) |
| Velocidade / freio / subida | `vel = 2,6..4,8 m/s`, `damping = 1,3..2,1`, `gravity = (0, 0.55, 0)` | igual | Abre `~2,5 m` extras de raio no chao e sobe ate `~6,5..7,5 m` de topo sem descolar a base do asfalto |
| `inherit_velocity_ratio` | `0,16` | `0,16` | Acompanha o carro por ~0,2 s ao sair, engolindo a traseira antes de ficar na pista (`image-3.png`) |
| Tamanho real do puff (`scale * curva`) | `scale_min = 4,6`, `scale_max = 6,8`; curva `0,55 -> 1,35 -> 1,85` (**2,5 m -> 9,2..12,5 m**) | `scale_min = 5,6`, `scale_max = 8,0`; curva `0,60 -> 1,40 -> 1,90` (**3,4 m -> 11,0..15,2 m**) | Puffs ~20% maiores no mobile compensam `34` vs `132` particulas |
| `teto_tela` / `alcance_lod` | `0,92` / `140,0 m` (`visibility_range_end = 145 m`) | `0,60` / `85,0 m` (`visibility_range_end = 90 m`) | Protege fill-rate quando a camera entra na fumaca e faz degrade suave de LOD por distancia |

*Dica de abertura rapida (estagio 1 -> 2 sem demora):* ao chamar `soltar()`, pode iniciar com `explosiveness = 0.0` normal (em `1,4 s` ja ha ~9 puffs no mobile / ~29 no PC formando o volume intermediario) ou emitir um burst curto inicial aumentando `speed_scale = 2.2` nos primeiros `0,45 s` e voltando a `1.0`.

## Os 3 estagios de referencia (como ficam para as capturas)
1. **Estagio intermediario (`t ~ 1,3 a 2,2 s` parado — ref `image-2.png` DayZ):** ~30-40% dos puffs vivos (`~8..10 m` de largura x `~4..5 m` de altura); bolhas cumulus subindo e se empilhando, centro ja cobrindo metade do carro e bordas externas translucidas mostrando silhuetas parciais atras.
2. **Carro PARADO (`t ~ 4,0 a 10,0 s` — ref `image.png` PUBG):** domo/muralha completa com **`15..18 m` de largura x `6,5..7,5 m` de altura** (~3,5 a 4x o carro), base encostada no chao, barriga branco-acinzentada 100% opaca escondendo totalmente o carro/obstaculos atras e coroa superior cinza-carvao (`#4A4F57`) ondulante.
3. **Carro EM MOVIMENTO (`50..100 km/h` — ref `image-3.png`):** `inherit_velocity_ratio = 0.16` + caixa `(1.5, 0.35, 2.2)` engolem os 2/3 traseiros do carro (roda dianteira/bico escapando na frente) e deixam uma varrida larga de **`10..14 m` de largura** cobrindo toda a pista atras por **`35..55 m`**, dissipando devagar pelas bordas. Ao acabar os `10 s` (`emitting = false`), a nuvem restante sobe e some suavemente em `5,4..6,4 s`.

## Blindagem de FPS / 1% low no iPhone 11 (`1560x720`)
- Causa do `1% low = 12 fps` anterior: camera 3a pessoa atravessando dezena de quads que projetavam tela inteira com 2 texturas/pixel em `chama.gdshader`.
- Correcao combinada: **(1)** `teto_tela = 0.60` limita cada puff a no maximo 60% da altura da tela no `vertex()`; **(2)** `f_perto = smoothstep(1.5, 4.4, -c.z)` apaga puffs colados na lente e **zera `lado_ef = 0.0`** quando `v_alfa <= 0.005` (0 fragmentos rasterizados); **(3)** malha octogonal corta ~29% de cantos vazios; **(4)** 1 unica leitura de textura mipmapped (`512x512`); **(5)** se houver 2+ cortinas ativas ao mesmo tempo no mobile, reduzir `amount_ratio = 0.65` nas cortinas de bots a `> 35 m` da camera.

## Nao verificado
Textura `fumaca_cortina.png` foi validada em composicao 2D fora do jogo, mas `cortina_fumaca.gdshader` e os valores do emissor ainda nao foram rodados no Godot nem medidos em iPhone 11 fisico. Nenhum `.gd` foi editado.
