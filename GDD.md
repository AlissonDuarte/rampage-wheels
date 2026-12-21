# Clash of Cars (nome provisório) — GDD v0.1

Status: proposta. Itens marcados com (dono) vieram do dono; o resto é sugestão a aprovar.

## Base (dono)
- Arena com 5 duplas; cada dupla divide um carro (um dirige, um atira) e pode trocar de função na partida.
- 10 carros no futuro; protótipo com 5.
- Balões mágicos dão poderes temporários: Utilitários, Bélicos, Ajuda, Especiais.
- Arena rica, com identidade própria: montanha, estradas, areia, rampas, obstáculos.

## Carros do protótipo (dano / mobilidade / resistência)
| # | Carro | D | M | R | Arma | Origem |
|---|---|---|---|---|---|---|
| 1 | Pesado | 6 | 5 | 10 | 2 espingardas, recarga lenta | dono |
| 2 | Sedan | 7 | 8 | 6 | metralhadoras, recarga média | dono |
| 3 | Buggy | 8 | 10 | 4 | 4 mísseis de longa distância | dono |
| 4 | Guincho | 4 | 7 | 8 | arpão que puxa e arrasta | sugestão |
| 5 | Caminhão de sorvete | 6 | 6 | 7 | morteiro em arco e poças escorregadias | sugestão |

Ajuste sugerido no Buggy: mísseis precisam travar a mira e têm distância mínima.

## Dupla
- Motorista: direção, turbo, freio de mão e batida. Atirador: mira, tiro e habilidade do carro.
- Troca: um pede, o outro confirma; recarga de 10 s.
- Sem parceiro humano: bot.

## Modo principal (dono)

- A partida acaba quando um carro chega a **20 pontos** de saldo (abate +2, morte -1) ou aos **12 minutos**, o que vier primeiro. Vence o maior saldo; empate: menos mortes, depois mais dano.
- Renascimento em 5 s. No duo, o carro soma as estatísticas dos dois.
- Os limites são configuráveis no backend (`MATCH_TARGET_SCORE`, `MATCH_DURATION`, `SCORE_KILL_POINTS`, `SCORE_DEATH_POINTS`); recompensas em `backend/docs/PONTOS.md`.
- Online, quem decide o fim é o servidor de partida; a tela final mostra o placar e o que o jogador ganhou.
- Eliminação sem renascimento fica para um modo extra.

## Balões (esferas de poder)
Coletadas ao encostar; somem e voltam em 25 s. Um poder por carro, sorteado da cor da esfera; botão PODER (Q no PC). Morrer perde o poder. No duo o poder vale para o carro: o atirador aciona os de ataque e o motorista os de movimento.
| Cor | Categoria | Poderes | Duração |
|---|---|---|---|
| Azul | Utilitário | Turbo, Fantasma (atravessa carros e tiros, sem atirar), Em chamas (empurra e queima), Pulo | 6 s, 6 s, 8 s, 1 uso |
| Vermelha | Bélico | Munição extra, Recarga rápida, Tiro aprimorado (+40% de dano), Granadas | na hora, 15 s, 15 s, 3 usos |
| Verde | Ajuda | Reparo (+40% de vida), Escudo (absorve 80 de dano), Nitro cheio, Reforço (+25% de vida máxima até morrer) | na hora, 15 s, na hora, até morrer |
| Roxa | Especial | Troca de lugar com rival, **Tiro inversor**, Baixa gravidade, Iscas | 1 uso, 6 s, 10 s, 12 s |
| Dourada | Evento | **Cortina de fumaça**, Sobrecarga (todos os efeitos vermelhos) | 10 s, 20 s |

- **Tiro inversor:** fica armado por até 10 s; o primeiro tiro que acertar um carro inverte os controles de movimento dele por 6 s (W dá ré, D vai para a esquerda; atirar e nitro não mudam).
- **Cortina de fumaça:** esconde o carro por 10 s: some do minimapa, da etiqueta de nome e vida e da mira automática; quem estiver a 12 m ou menos ainda o vê.
- Cada poder tem um ícone próprio além da cor (daltonismo). Todos os 18 têm efeito (`jogo/scripts/efeitos_poder.gd`); números a aprovar:
  - **Turbo:** arranque e velocidade de faixa de setas por 6 s. **Pulo:** salta cerca de 5 m. **Em chamas:** a até 5,5 m, os rivais levam 11 de dano por segundo e são empurrados de leve; o carro pega fogo visualmente.
  - **Fantasma:** não leva dano, atravessa carros e tiros, fica transparente e não atira; a mira automática e os bots o ignoram.
  - **Munição extra:** enche pentes e reserva. **Recarga rápida:** a recarga corre em dobro. **Tiro aprimorado:** +40% de dano e +35% de alcance em todas as armas (inclui mira automática e rastro). **Granadas:** 3 arremessos em arco (mirados no rival à frente, se houver); 75 de dano no centro, caindo até 7,5 m.
  - **Reparo:** +40% da vida. **Escudo:** bolha verde absorve 80 de dano ou some em 15 s. **Nitro cheio.** **Reforço:** vida máxima +25% e a vida extra vem junto; volta ao normal ao morrer.
  - **Troca de lugar:** troca de posição com o rival mais próximo vivo (sem rival, o poder volta). **Baixa gravidade:** no ar, cai com 38% da gravidade por 10 s. **Iscas:** a cada 1,6 s solta uma esfera roxa (dura 4 s) que desvia a mira automática e mísseis dos rivais.
  - **Sobrecarga:** por 20 s, munição cheia, recarga em dobro, +40% de dano, +35% de alcance e uma granada automática a cada 4 s (sempre, mesmo sem alvo à frente; sem alvo, sai em arco para a frente).
- Bots usam o poder sozinhos 1,5 a 4 s depois de coletar, quando faz sentido (rival perto, vida baixa etc.); desligue com `BOTS_USAM` em `efeitos_poder.gd`. Cada poder tem som próprio ao ser usado, a coleta tem um som por cor, a esfera ignorada e o escudo (absorvendo e quebrando) também (`arte/sons_poderes.py`; o do jogador sai mais alto que o dos rivais). Ainda faltam visuais próprios de cada poder.

## Arena e identidade
"Parque de diversões no deserto": montanha central, anel de estrada rápida, dunas que atrasam carros pesados, rampas, ponte e obstáculos destrutíveis. Visual cartoon, cores fortes, formas de brinquedo.

## Arena 1 (v0.2)
Cerca de 570 m de diâmetro (~20 s para cruzar). Regiões: montanha central, cânion labirinto, cidade, pátio de contêineres, oásis com palmeiras e rio, deserto de sal (escorrega), lamaçal (freia), dunas, planalto, túnel. Faixas de turbo, molas, rampas, caixotes que quebram e minimapa.

## Motor e plataformas (dono)
Godot 4.6.1, para PC e celular. Alvo visual: deserto cartoon com cânion, estrada, viaduto e água. Projeto em `jogo/`; `Jogar.bat` abre o teste da arena 1.

## Etapas do protótipo
1. Um carro, uma arma, arena de blocos, bot.
2. Dois computadores em rede, com dupla no mesmo carro.
3. Três carros e balões.
4. Cinco carros, arena final e identidade visual.

## Em aberto
- Testar em celular real (exportação Android ainda não configurada).
- Nome definitivo (muito parecido com "Crash of Cars", da Not Doppler).

## Combate (teste atual; números são sugestão a aprovar)
| Veículo | Vida | Arma | Pente / reserva (dono) | Dano | Recarga |
|---|---|---|---|---|---|
| Buggy | 180 | 2 lança-foguetes, teleguiados | 1 por arma / 10 (5 por arma) | 42 | 3,2 s |
| Tanque | 300 | 2 espingardas pesadas de pente | 4 por arma / 80 (40 por arma) | 8 bagos de 4,5 | 3,2 s |
| Interceptador (sedã) | 250 | metralhadora giratória no teto | 50 / 300 | 2,5 (20 tiros/s) | 3 s |
| Razor (nome só de referência) | 190 | 2 lança-chamas no teto | 3 s de fogo / 18 s | 95 por segundo até 5 m (o Tank, blindado, leva 25% a menos), 40% a 10 m | 2,6 s |

- A reserva volta cheia quando o carro renasce.
- Tanque: segurar o gatilho alterna esquerda e direita (4 tiros cada, 8 no total); as duas só recarregam, juntas, quando ambas esvaziam.
- Painel: velocímetro, vida (esquerda), pente em barra branca (direita, com a reserva embaixo) e nitro deitado no rodapé.
- Nitro (dono): enche ao causar ou levar dano (hoje 0,7 por ponto de dano); gasta 30 por segundo.
- Explosão com ExplosionFXFree (dono); volta à base em 5 s.
- Batida forte machuca os dois, mais quem é atingido.
- Os carros-alvo ficam parados: servem só para testar o combate.

## Som de tiro

- Cada som sai do ponto do mapa: esquerda/direita pelo estéreo, distância pelo volume; atrás soa abafado.
- Acima de 35 m toca a versão distante (sem agudos, com eco), com o atraso real do som.
- Cobertura: disparo de cada arma, recarga, recarga pronta, gatilho vazio, foguete em voo, explosão, bala passando, impacto de bala em metal (com som próprio de chapa e lataria quando acerta o carro do jogador), areia e rocha, ricochete.
- Origem e licenças em `jogo/sons/CREDITOS.md`; geração em `arte/sons.py`.

## Mira (teste num aparelho, a confirmar)

- Atirador: câmera livre em 360°, independente da direção; mira no centro; a arma persegue a mira (tanque lento, buggy médio, sedã rápido).
- Ajuda leve: puxa o tiro para o alvo sob a mira. Foguete trava após 0,8 s.
- Motorista: mira automática, como antes. No PC, Tab troca de lugar; no teste, WASD dirige também no lugar do atirador.
- Falta: robô motorista, troca no celular, pedido/confirmação da troca e rede.

## Arena 1: vegetação, neve, subterrâneo e destroços

- Área verde: oásis ampliado (raio ~95 m) e margens do rio e da lagoa, com capim, moitas, samambaias, flores, palmeiras e árvores.
- Região de neve (leste, no lugar do salar): pinheiros, pedras e montes nevados, lago congelado, cristais, bonecos, iglu e neve caindo. O chão escorrega.
- Subterrâneo (quadrante nordeste): câmara com colunas, 4 rampas de acesso e um corredor em laço, pouca luz. Há um carro-alvo de tocaia.
- Ao explodir, o carro se desfaz em peças que voam, quicam e somem em 2 s depois de tocar o chão.

## Plantas e sons de pacotes

- Selva: samambaias, ervas, capins, trevos, flores, sumagre e cipós do `psx-plants_v1.0` (DanglingBat). Deserto: plantas próprias, modeladas por código (saguaro, barril, palma, agave, iúca, ocotillo, galhada e flores). Os arquivos não podem ser redistribuídos soltos (ex.: repositório público).
- Armas: sedã usa `machine_gun_sound_v2`, tanque `SHOTGUN`, buggy `RPG` no lançamento e `explosion` na explosão do foguete.
- Explosão do carro: fogo, fumaça preta, brasas, clarão e marca no chão.

## Efeitos de tiro
Clarão, rastro, cápsulas, impacto por superfície e fumaça própria de cada arma (`jogo/scripts/efeitos_tiro.gd`; direção em `proposta_vfx/ARTE.md`). Impactos usam muzzlux_fx, de gennai, licença MIT (`jogo/addons/muzzlux_fx/LICENSE.txt`). Testado só no PC.

## Eco e som de carro destruido
Tiros terminam com um eco discreto: escopeta e foguete ja trazem o eco na gravacao; a metralhadora toca `metralha_cauda` quando a rajada para. Carro destruido usa `car_crash` cortado em 4 s.

## Som de motor, mecânica e física de direção
- Cada carro mantém a gravação escolhida (`tank_mov`, `sedan_mov`, `buggy_mov` e o GT-R R35 em `motor_razor`), agora guiada por rotação física, carga da borboleta, freio-motor (filtro de admissão/escape fecha ao soltar o gás), corte na troca de marcha, *rev-match* na redução, patinada na neve/lama/areia e limitador de giro no ar (`jogo/scripts/carro.gd`, `jogo/scripts/motor.gd`).
- Camadas mecânicas e de pneus vindas do pacote VitaVehicle / G-RCP2 (`Jreo`, `devHrytsan`): turbina enchendo, válvula de alívio ao soltar pressão, pipoco no escapamento (com clarão nas bocas), zunido de transmissão sob esforço, cantada de pneu no asfalto e cascalho/terra fora de estrada, além de som e compressão de suspensão no pouso.
- Direção com volante progressivo, compensação rápida ao inverter o lado, redução de sensibilidade em alta velocidade, assistência contra rodopio, freio dedicado (mais forte que a aceleração, com pausa breve antes da ré), transferência de peso da carroceria (mergulho, empinada e inclinação lateral) e fumaça/poeira nas rodas conforme o terreno.

## Foguete, batida e freio
Foguete explode com estilhacos, fogo, poeira e fumaca; perto treme a camera, em cheio cega, zumbe e abafa o som (`susto.gd`; tecla J simula na versao de teste, remover antes de publicar). Batida entre carros toca `car_shock`. Freio e derrapagem tem chiado sintetizado.

## Alcance e queda dos tiros
| Arma | Comeca a cair | Toca o chao | Dano cheio ate | Dano no fim |
|---|---|---|---|---|
| Metralhadora | 70 m | 110 m | 25 m | 35% |
| Espingarda | 42 m | 60 m | 12 m | 30% |
| Foguete | 70 m | 120 m | sempre | 100% |

Foguete teleguiado (com alvo travado) nao cai.

## Vila, patio, rampas e bandeiras
Vila com cerca do dobro da area: casas com telhado, janelas e varandas, dois celeiros atravessaveis e praca com poco. Patio maior com conteineres detalhados e portico de carga. Rampas curvas de 4,4 m (antes 2,6 m). Bandeiras de pano que ondulam (`construcoes.gd`).

## Razor: carro de curta distância (dono; números são sugestão a aprovar)
Prateado, rápido, ágil e frágil. Nomes que aparecem no jogo (dono): Buggy, Tank, Phantom (sedã) e Razor.
| Dano | Alcance | Mobilidade | Resistência | Velocidade | Aceleração |
|---|---|---|---|---|---|
| Muito alto | Muito baixo (10 m) | Muito alta (giro 1,15) | Baixa (190) | Alta (107 km/h; Buggy 97) | Alta (0–60 em 0,7 s; Buggy 1,0) |

- Fogo: queima todos no cone, não atravessa paredes e enche o nitro pela metade (0,35 por ponto de dano).
- Dentes: só contam batendo com o bico a mais de 29 km/h. Dano 1,9 por m/s (batida comum 1,4) e quase não machuca quem morde.
- Mordida de lado (dono): o alvo rodopia no próprio eixo (1,5 a 2 voltas) quase sem sair do lugar; a câmera do atirador é arrastada (até 270°); virar o volante contra o giro encurta o rodopio em até 40%; depois fica 3 s protegido de outro rodopio (o dano continua). Os bots sofrem o mesmo.
- Enquanto rodopia, o carro-alvo fica sem tração; de frente ou por trás a mordida só faz rebolar. Alvos parados de treino não atiram enquanto rodam.
- Motor: gravação de um Nissan GT-R R35 (CC BY 3.0, exige crédito; ver `jogo/sons/CREDITOS.md`).
- Arquivos: `arte/razor.py`, `arte/sons_razor.py`, `arte/textura_chama.py`, `jogo/scripts/lanca_chamas.gd`, teste em `jogo/testes/razor.gd`.

- Freio do Tank (dono): para bem mais rápido (90→0 em ~12 m; antes 21 m); acima de 80 km/h as esteiras travam e ele escorrega.

## Atributos por carro e mira (números a aprovar)

Ordem pedida pelo dono (diferenças pequenas, só para dar vantagem em algumas situações); medido no asfalto plano:

| Carro | Máxima | 0 a 70 km/h | Curva a 72 km/h |
|---|---|---|---|
| Razor | 131 km/h | 2,6 s | 86°/s |
| Sedã | 127 km/h | 2,9 s | 74°/s |
| Buggy | 122 km/h | 3,3 s | 79°/s |
| Mini Tanque | 117 km/h | 3,1 s | 66°/s |

- Terreno irregular e lama: o Buggy continua o mais rápido.
- Água (dono): Sedã, Razor e Buggy ficam lentos (55%, 55% e 65% da máxima); o Tanque não sente.
- Gelo e neve (dono): Sedã e Razor derrapam de traseira e ficam lentos (65% da máxima); Buggy e Tanque andam normal.
- Os valores ficam em `FISICA` (`jogo/scripts/carro.gd`) e `DISPERSAO` (`jogo/scripts/mira.gd`).
- Mira: botão direito trava (zoom); a dispersão diminui, mas não zera.

## Bots e métricas

- Tecla **B** troca: alvos de treino, Fácil, Médio, Difícil, Ultra, um de cada nível. Tecla **M** mostra as métricas. Linha de comando: `-- --bots=dificil --qtd=4 --carro=2`.
- O bot usa os mesmos botões, mira, dispersão, recarga, nitro, setas, rampas, minimapa e a volta à base do jogador (`jogo/scripts/bot.gd`). O nível muda reação, erro de mira, velocidade do olhar, aceleração e táticas, nunca vida, dano ou carro.
- Métricas por carro: abates, mortes, dano causado e levado, pontaria, tempo vivo, distância, nitro e setas. CSV em `user://metricas/`.
- Partidas sem janela: `godot --headless --fixed-fps 60 --path jogo --script res://testes/bots.gd -- --minutos=6 --carro=2`.

## Menu e garagem (`jogo/menu.tscn`)

- Início: Jogar (partida contra 4 bots médios com o carro equipado), Garagem, controles; na partida, Esc ou "II MENU" volta ao menu.
- Garagem: escolher e equipar o carro (salvo no aparelho), arrastar para girar.
- Ainda mostram "em breve": criar e entrar em sala (falta o online), loja, passe, moedas, pilotos e skins. Tela de preparação da sala não foi feita.

## Aviso de dano na tela (dono)

- Arco curvo na direção de quem atingiu; no máximo 3, e rajada do mesmo inimigo não pisca a cada bala.
- Cor pela saúde que resta: verde (mais de 65%), amarelo (cerca de 50%), vermelho (menos de 25%), com transição. De perto, arco mais grosso e comprido.
- Borda de espinhos de fogo só com dano muito alto em pouco tempo (perto de 22 pontos) ou contínuo, igual em todos os carros; puxa para o laranja no lança-chamas.
- `jogo/scripts/dano_tela.gd` e `jogo/shaders/dano.gdshader` (números a aprovar).

## Alarme de pane (dono)

- Apanhando com 50% de vida ou menos, o carro do jogador soa um alarme; só ele ouve. Com 25% ou menos, fica 3 dB mais alto.
- Um som por carro, das gravações do dono (`bug`, `tank`, `sedan` e `razor_alarm`), no mesmo volume.
- Continua por 2,5 s depois do último dano (números a aprovar). `jogo/scripts/alarme.gd` e `arte/sons_alarme.py`.

## Kill feed (dono)

- Abaixo do minimapa, no máximo 3 abates empilhados (o mais novo em cima), cada um por 4,5 s: retrato, placa azul com quem matou, ícone da arma (míssil, escopeta, metralha, fogo, batida, dentes, granada), placa vermelha com quem morreu e retrato. Contorno dourado quando você mata e vermelho quando você morre.
- Sequência = abates seguidos sem morrer. Frases: 2 DUPLA!, 3 TRIPLA!, 4 QUÁDRUPLA!, 5 IMPARÁVEL!, 6 DOMINANDO!, 7 a 9 MASSACRE!, 10 ou mais LENDÁRIO!. A frase aparece como etiqueta no abate e, quando é o jogador, num aviso grande (painel de metal com asas, raios e caveira em chamas) com a placa dourada "SEQUÊNCIA xN" (números e frases a aprovar).
- `jogo/scripts/kill_feed.gd`; o aviso sai de `combate.abatido`. Morte sem culpado (parede, queda) não entra.
