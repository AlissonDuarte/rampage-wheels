# Online — etapa 2: esferas, poderes, Tanuki, kill feed e bots no servidor

Branch online-autoritativo. Sem push/build/VPS.

Feito: esferas, poderes (inclusive iscas, granadas, escudo, fantasma), minas e granada do Tanuki, kill feed e bots
(vem de `participantes` com `bot: true`; no duo, o atirador humano assume gatilho e mira de um carro dirigido por bot)
sao simulados so no servidor. O aparelho desenha pelo snapshot e pelos eventos (scripts/mundo_rede.gd). Mina de
inimigo que ainda nao apareceu nao e enviada ao adversario. Botao de poder = bit 8 do input.

Protocolo novo no snapshot: carros[].pw/vm/es/bot; orbs, gr, iscas, ms (foguetes), minas (filtradas por jogador),
arm (municao do proprio carro). Eventos: tiro (com n), impacto, fim, explosao, foguete, arde, dano, poder, coleta, abate.

Validacao (Godot 4.6, headless): combate_rede, mundo_rede, servidor, skins_rede, rede --local, tanuki,
poderes_efeitos, poderes_etapa2, bots, menu, skins, colisoes, kill_feed, servidor_paridade: falhas=0.
cliente_online (2 jogos reais, 80 ms, 1% de perda): sem bots, falhas=0; com 3 bots, sem erro de script.

Nao verificado / ressalvas: com bots, duas medidas sairam da meta em rodadas isoladas (volta a base nao aconteceu
em uma; erro de predicao p95 0,58 m noutra, meta 0,5 m) — batidas com bots nao sao previstas no aparelho; nao isolei
a causa da volta a base. Visual dos efeitos no cliente nao foi visto em tela (so headless). Duo com duas pessoas e
iPhone nao testados.
