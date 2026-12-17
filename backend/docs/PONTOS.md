# Pontua??o (proposta inicial)

Classifica??o por carro: mais elimina??es, depois menos mortes e depois mais dano causado. No duo somam-se as estat?sticas dos ocupantes para classificar. Empates exatos compartilham coloca??o; a posi??o seguinte ? pulada. Bots participam da classifica??o e recebem zero pontos.

Por jogador humano: `max(1, floor(max(0, 10*kills - 4*deaths + 0.01*distance_m + 0.02*damage_dealt + 0.02*damage_healed + 2*orbs_collected) * multiplicador))`. Antes do c?lculo, cada fator ? limitado respectivamente a 100, 100, 20000 m, 50000, 50000 e 200. Os multiplicadores do primeiro ao quinto s?o 3, 2, 1.5, 0.2 e 0.1. Estes valores precisam de balanceamento pelo dono.

Todas as entradas s?o inteiros n?o negativos. Pesos e tetos s?o configur?veis por `SCORE_WEIGHT_<FATOR>` e `SCORE_CAP_<FATOR>`; fatores: `KILLS`, `DEATHS`, `DISTANCE_M`, `DAMAGE_DEALT`, `DAMAGE_HEALED`, `ORBS_COLLECTED`. Use `SCORE_MULTIPLIER_1` at? `SCORE_MULTIPLIER_5` e `SCORE_MINIMUM`. O arquivo compose cont?m os padr?es. O pacote de c?lculo e a migra??o ainda n?o est?o conectados ao encerramento de partidas, que permanece pendente.
