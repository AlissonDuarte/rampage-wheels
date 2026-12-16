# Clash of Cars • Efeitos de combate

**Sedã pulsa, tanque abre em leque, buggy desenha uma curva.** Na areia clara e na selva densa, combinar um centro marfim #FFF7D6 com uma borda colorida de opacidade normal. Reservar azul e vermelho puros para os times e a mira. Usar formas facetadas, brilho aditivo só no centro e nenhuma luz de tela inteira.

## Um disparo

Contagens em **PC/celular** por saída ativa. Medidas visuais em metros, comprimento × largura. Tempos em ms incluem o desaparecimento. Frações indicam frequência visual. Preservar todos os eventos de jogo.

| Veículo | Clarão | Rastro | Cápsula | Impacto |
|---|---|---|---|---|
| Sedã · 20 tiros/s | 1/1 estrela irregular de 4 pontas #FFB536, 0,72 × 0,46, 28 ms. Alternar rotação e escala ±15% | 1 a cada 2/4 tiros. Traço afilado #FFCA51 com filete #98441E, 2,8 × 0,055, 60 ms | 1 a cada 1/3 tiros. Cilindro hexagonal #D89C42 com reflexo #FFE499, 0,10 × 0,045, 420 ms | 1/1 por acerto isolado. No mesmo alvo e material dentro de 0,6 m, reunir contatos por 100/150 ms, mantendo o primeiro imediato |
| Tanque · 8 bagos | 1/1 leque de 5 pontas largas #FF812F, 1,35 × 1,05, 68 ms. Alternar os lados junto com o disparo | 5/3 riscos #FFAB54, 1,8 × 0,065, 85 ms. Escolher centro e extremos entre os 8 percursos reais | 1/1 cartucho facetado vinho #90382E com base #E6B45A, 0,16 × 0,075, 580 ms. Sair pelo lado ativo | Até 3/2 grupos por disparo, diâmetro ×1,25. Agrupar por superfície e proximidade de 1 m, priorizar carros |
| Buggy · por foguete | 1/1 cone curto #FF6B29, 1,10 × 0,80, 90 ms. Somar 3/1 tufos #958B83 de 0,55 m por 240 ms | 1/1 chama #FFD78A, 0,65 × 0,22 durante o voo. Fita curva de fumaça #756F70 a 42%, alarga de 0,14 a 0,48 m, últimos 380 ms, até 12/6 segmentos | 0/0 | 1/1 contato de superfície na base + 1/1 explosão. Núcleo #FFF1B3 de 1,3 m por 75 ms, 5/3 lóbulos #FF762A formando volume de 3 m por 230 ms, 4/2 tufos #635D60 até 4 m por 650 ms |

Cápsulas em arco para fora da silhueta, duas voltas e sumiço nos últimos 100 ms, sem colisão. Cortar o rastro no contato e apagar primeiro a cauda. A fumaça fica no espaço percorrido, inclusive nas curvas.

## Contato por superfície

Cada grupo acima usa uma linha. Ø é a extensão total. Contagens de fragmentos por grupo, mais 1/1 nuvem ou brilho descrito. Orientar para fora da superfície. Dissipar a nuvem na segunda metade.

| Superfície | Forma e cores | PC/celular | Ø m | ms |
|---|---|---:|---:|---:|
| Areia | Leque baixo de pó #B97B4D com grãos #FFE0A1 | 6/3 | 1,05 | 310 |
| Rocha | Pó cinza quente #897D79 e lascas angulares #DCC1A2 | 5/2 | 0,78 | 230 |
| Neve | Pluma azul acinzentada #94AEC4 e flocos #FAFFFF | 7/3 | 1,15 | 360 |
| Asfalto | Disco de pó #57545A e pedrinhas achatadas #989292 | 4/2 | 0,68 | 200 |
| Grama | Terra #795338 e folhas triangulares #B2C54F em arco | 5/2 | 0,85 | 270 |
| Metal dos carros | Brilho #FFF7D6 de 0,32 m por 45 ms e faíscas alongadas #FFAC38 em coroa assimétrica | 8/4 | 1,20 | 175 |
| Madeira de caixote | Serragem #D49A5C e farpas compridas #FFE0A6 | 6/3 | 0,90 | 260 |

**Muzzlux Lite.** Usar `concrete` para rocha, `metal` e `wood` para carro e caixa. O pacote trata nomes desconhecidos como concreto. Fazer variantes próprias para asfalto, areia, neve e grama, sem faíscas. As contagens são metas visuais após ajuste. Com quatro contatos simultâneos por nó Lite, reservar espaço para o jogador e simplificar excedentes para um único brilho ou tufo. Manter o aviso MIT de gennai.

## Leitura em terceira pessoa

- **10–25 m** • Mostrar cápsulas até 25/15 m. Na câmera do atirador, reduzir o clarão local para 65% e a opacidade da fumaça local pela metade. Manter a mira por cima.
- **25–45 m** • Preservar o perfil de cada disparo. Rastro com largura mínima de 1,5/2 pixels na resolução de saída e teste de profundidade ativo.
- **45–70 m** • Manter o mínimo do rastro. Garantir 5 px de largura no clarão e 7 px no contato, ampliando só a representação visual. Reduzir fragmentos pela metade, arredondando para cima. Para o tanque, manter ao menos 3/2 riscos.
- **Teste proposto** • Gravar a 30 e 60 quadros/s, em 720p e ultrawide, a 10, 40 e 70 m. Verificar se há pelo menos um quadro de clarão por evento, pausa visível entre pulsos do sedã, alternância do tanque e curva contínua do buggy. A mira deve seguir visível contra areia, neve e folhagem.

Referências locais — GDD.md e capturas novo_selva_chao, 21_combate_1 e 30_mira_0. Valores iniciais de arte, ainda sem teste no motor.

## Fumaça no disparo (pedido do dono, obrigatório)

Fumaça saindo da boca da arma, diferente em cada uma. Valores iniciais PC/celular.

| Arma | Fumaça |
|---|---|
| Sedã | fios finos cinza claro #B9B2AA, 0,25 a 0,6 m, 450 ms, 1 a cada 3/6 tiros; segurando o gatilho, os canos soltam um fumegar que continua 1,2 s depois de soltar |
| Tanque | nuvem densa cinza-acastanhada #8A7F74 jogada para a frente, 0,8 a 2,2 m, 900 ms, 5/3 tufos por tiro, do lado que disparou; um fio sobe do cano durante a recarga |
| Buggy | baforada clara #CFC8BE para a frente e um jato maior #958B83 para trás do lançador (contra-sopro), 0,7 a 2,0 m, 800 ms, 6/3 tufos; o rastro de fumaça do foguete continua como acima |

A fumaça fica no lugar (não acompanha o carro), sobe e se dissipa. Na câmera do atirador, opacidade pela metade para não tapar a mira.
