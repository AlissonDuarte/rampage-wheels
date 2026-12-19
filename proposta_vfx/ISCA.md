# Isca de poder: visual (ART DIRECTOR). Roxo #B45CFF
Hoje: esfera 0,8 m alpha 0,45, parada, sem brilho. Problema: nao ve de longe, nao parece "alguem".

## Pecas (todas filhas do no da isca, sem .tscn novo; criar no _ready)
| Peca | Forma / material | Valores |
|---|---|---|
| Bolha | esfera r=0,9 m (24x12), `isca_poder.gdshader` coluna=false, cor #B45CFF | miolo 22% + borda fresnel; pulso 8 rad/s; flutua y 0,9 +-0,12 (ja existe) |
| Nucleo | esfera r=0,35 m, unshaded, cor #E6C8FF, emissao | brilho branco-lilas, pulso 7 rad/s |
| Coluna de luz | cilindro aberto r=0,45 m, h=14 m (base no chao), `isca_poder.gdshader` coluna=true | visivel a 70 m; topo some em gradiente; sombra off |
| Aneis no chao | quad deitado, REUSAR `aura_poder.gdshader` (cor #B45CFF, nivel 1) | escala 5 m (diametro); 2 quads: um em 4 m fixo, outro expandindo 2->7 m em 0,9 s em loop e fazendo fade (onda) |
| Faiscas | 1 `GPUParticles3D`, 8 particulas (mobile 5), quad 0,12 m, aditiva, #E6C8FF->#B45CFF | sobem 1,5 m/s, vida 0,7 s, raio 0,9 m ao redor; sem colisao |
| Rastro | `Trail` simples: 2 faiscas soltas no spawn (ver abaixo), nao por frame | opcional: so no arremesso |

Contagem: 2 meshes + 2-3 quads + 1 emissor = ~5 draw calls por isca; com 3 vivas ~15. Em mobile: tirar a onda expandindo (fica so 1 anel fixo) e o nucleo -> ~3 por isca. Pode partilhar mesh/material entre iscas (um ShaderMaterial por tipo, `forca`/`pisca` por instancia via `instance_uniform` ou material duplicado so 3x). Sem OmniLight (caro no mobile).

## Ciclo de vida (DURA = 4 s)
- Pop (0 -> 0,25 s): escala 0 -> 1,25 -> 1,0 (overshoot), `forca` 0 -> 1,6 -> 1, uma onda de anel e um flash do nucleo (escala 2x em 0,1 s). Som de aparecer aqui.
- Vida (0,25 -> 3,2 s): pulso continuo, anel-onda a cada 0,9 s.
- Aviso/estouro (3,2 -> 4,0 s, ultimos 0,8 s): `pisca`=1 (cintila 40 rad/s), bolha encolhe 1.0 -> 0,85; aos 4,0 s estouro: escala 1.0 -> 1,6 em 0,12 s e `forca` -> 0 (fade), 6 faiscas radiais extras; depois queue_free. Se for destruida por tiro/missil: mesmo estouro.
- Nada disso muda a logica (centro(), eh_isca, DURA).

## Legibilidade e convencer o rival
- Coluna + anel no chao da cor da categoria roxa: aparece a 70 m; o anel serve de marcador de chao.
- Para "parecer um alvo": bolha na altura do centro do carro (0,9 m) como hoje; a coluna indica "tem algo ali" e a onda chama o olhar. Nao tentar clonar o carro (custo de 30k+ tris).
- Nao confunde com esfera de poder do mapa? A esfera do mapa e estatica e maior, sem coluna alta; a isca tem coluna e pisca no fim. Aceitavel; se o dono quiser separar mais, tirar a coluna e usar so aneis.

## Som (AUDIO DESIGNER)
Pedido: "pop" agudo curto (80-120 ms) no spawn, tipo sino sintetico com subida de tom +5 semitons; estouro: "pffft" curto (150 ms) descendo. Variacao de pitch +-5% por isca (1 a cada 1,6 s repete muito).

## Nao verificado
Shader nao compilado no Godot; valores de partida p/ ajustar nas fotos; iPhone real nao testado.
