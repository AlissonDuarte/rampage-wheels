# Online — etapa 3: fim de partida e recompensas

Branch online-autoritativo (ja com o master b899557). Sem push/build/VPS.

Feito: o servidor de partida encerra aos 20 pontos de saldo ou 12 min (le `regras` do handoff), congela o mundo,
envia `fim` {motivo, linhas} aos aparelhos, chama `finish_url` com `MATCH_SERVER_TOKEN` (4 tentativas; nao repete
4xx), envia `registro` {ok} e sai. Um item por participante; no duo, abates e dano de arma vao ao atirador humano,
batida ao motorista, mortes e distancia aos dois. Tela de placar final (scripts/fim_partida.gd) mostra o ganho de
XP, moedas, trofeus e nivel pela diferenca de /v1/profile e /v1/wallet (o jogo nao recalcula a formula). GDD atualizado.
PONTOS.md ja tinha a regra (Backend).

Validacao headless: testes/fim_partida.gd (fim por alvo e por tempo, /finish com 503 e nova tentativa, token fora
do log) e testes/tela_fim.gd (jogo de verdade recebe o placar): falhas=0. Captura em Shared/Transfers/OnlineFim/.

Nao verificado: /finish contra o backend Go de verdade (o teste usa um HTTP falso com o mesmo contrato); linha de
recompensas na tela (precisa de backend real com conta); tela em celular (a captura saiu em 3440x1369); duo real.
Fim por abandono continua sem pontuar. No modo relay (sem servidor de partida) nao ha fim nem recompensa.

Como o dono testa (depois de integrar): partida com o servidor ligado, jogar ate 20 pontos, conferir o mesmo placar
nos dois aparelhos e o XP no perfil. Na VPS: MATCH_SERVER_TOKEN definido (backend/docs/DEPLOY.md).
