# Online — etapa 4: rede ruim, reconexao, duo e carga

Branch online-autoritativo (com o master a9476e7). Sem push/build/VPS.

Corrigido nesta etapa: kills/deaths iam como decimal no /finish (400 no backend real); erros de script no servidor
com 5 carros de modelos diferentes (fumaca da arma); fila do atirador crescia a partida inteira; outro carro pulava
~15 m para tras ao reconectar; reconexao podia ficar pendurada em "Conectando" sem tentar de novo.

Rede (2 jogos reais headless, proxy com atraso/jitter/perda): 80/20/1%, 150/40/3% e 250/60/5% sem queda: falhas=0.
Com queda aos 20 s os dois reconectam; o proprio carro e reposicionado na volta (o servidor solta os pedais sem
input), o que em algumas rodadas passa das metas de predicao (pior: p95 1,2 m, max 6,6 m, 3 correcoes grandes).
Duo (testes/duo_rede.gd): jogo real como atirador, queda e volta dos dois ocupantes, abate encerra a partida.
Carga: ver backend/docs/CAPACIDADE.md secao 0 (49% de um nucleo, 345 MB, 42,6 KB/s por cliente).

Nao verificado: iPhone/4G; VPS; /finish desta revisao contra o backend Go real (Backend roda e2e_finish.py);
duo com duas pessoas; queda maior que 30 s (o servidor encerra a partida vazia sem pontuar).

Pendencia sugerida: reduzir o snapshot (42,6 KB/s e ~30 MB por partida) antes de liberar em 4G.
