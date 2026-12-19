# Aura de poder (ART DIRECTOR)

## Levantamento
- BinbunVFX_Vol2/BattleFX `shield_aura.gdshader`: anel billboard com ruido + leitura de profundidade (proximity fade). Bom visual, mas custa textura de ruido + depth_texture por pixel: ruim p/ iPhone 11 x 15 carros. NAO usar.
- `shield_surface/shell/orbit` (esfera Fresnel): ja e a esfera de poder do mapa e o poder Escudo (Efeitos.ESCUDO). Usar como aura confundiria com Escudo verde. NAO usar.
- `ElementalMagicFX area_glow` / `vfx_fire_area_01`: parede de fogo (Efeitos.circulo); pesado, so p/ areas de efeito. NAO usar.
- Nada pronto serve: **criado `jogo/shaders/aura_poder.gdshader`** (sem textura, sem profundidade, aditivo, 1 quad). Nenhuma textura nova.

## Visual
Um `MeshInstance3D` com `QuadMesh` 1x1 deitado (rotacao X -90), a ~0,06 m do chao do carro, filho do carro (segue posicao+yaw; manter sem inclinar com o chassi, rotacao global so em Y). Escala = comprimento do carro x 1,35 (guardado) e x 1,9 (ativo). Um `ShaderMaterial` por carro (nao por frame). `shadow off`, `visibility_range_end` = a suspensao de efeitos distantes ja usada (~90 m).
Anel fino na borda + disco suave interno + 12 tracos girando so no ativo (forma diferente do guardado, nao so cor, p/ daltonismo).

| Esfera | Poderes | `cor` (hex) |
|---|---|---|
| Azul | Utilitario | #2FA8FF |
| Vermelha | Belico | #FF4A3D |
| Verde | Ajuda | #3EE07A |
| Roxa | Especial | #B45CFF |
| Dourada | Dourado | #FFC21F |
(= `Poderes.cor(categoria)`; nao hardcodar.)

| Estado | `nivel` | escala (x comprimento) | leitura |
|---|---|---|---|
| Sem poder | - | quad `visible=false` | nada |
| Guardado | 0,0 | 1,35 | anel fino, pulso lento 2 rad/s, disco 5% |
| Ativo | 1,0 | 1,90 | anel forte, tracos girando, pulso 7 rad/s, disco 28%, brilho x1,8 |

Transicao: ao ativar, tween 0,15 s `nivel` 0->1 e escala (overshoot leve 1,0->2,05->1,9 em 0,25 s); ao acabar, tween 0,5 s de volta a 0 (se ainda ha poder guardado) ou `visivel` 1->0 em 0,4 s e esconder. Morte: `visivel` 0 em 0,15 s e esconder; nada de particulas.
Duracao curta (ultimos 2 s do ativo): piscar `visivel` 1<->0,4 a 4 Hz como aviso.

## Legibilidade
- Anel aditivo claro sobre areia/neve/asfalto: usar `emission` ja embutida (x1,8 ativo); se perder contraste na neve, subir `cor` x1,3 so nesse mapa (nao necessario nas outras).
- Visto a 10-70 m: anel largo (1,9x o carro) le como circulo colorido no chao; guardado (1,35x, fino) so aparece de perto, de proposito discreto.
- Inimigo ve a cor = categoria; o tracejado giratorio diz "ativo".
- Cortina de fumaca: carro oculto -> `visivel`=0 para quem esta a mais de 12 m (mesma regra de `Poderes.RAIO_FUMACA`). Fantasma: manter aura (e azul), mas `visivel` x0,5 junto da transparencia do carro.
- Escudo (verde) ja tem a bolha propria; a aura verde do chao convive (bolha em volta, anel no chao).

## Custo
1 quad (2 tris), 1 draw call por carro com poder, ~10 ALU por pixel, sem texturas/profundidade; sem alocacao por frame (so mudar uniforms em tween). Sem partículas. Alvo mobile: no maximo ~+1 draw call por carro visivel.

## Nao verificado
Shader nao foi aberto no Godot (so escrito); cores/escalas sao valores de partida p/ ajuste nas fotos. iPhone real nao testado.
