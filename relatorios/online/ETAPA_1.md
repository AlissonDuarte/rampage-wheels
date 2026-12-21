# Online — etapa 1: combate autoritativo

Branch online-autoritativo, apos eff08c1. Sem push/build/VPS.

Servidor reaproveita balistica, cadencia, municao, dano e respawn do jogo. O input contem apenas botoes e direcao opcional de mira; mensagens de dano, vida e resultado nao sao aceitas. Armas avancam uma vez por tick real, separadas dos passos de recuperacao da predicao. Placar no snapshot: kills/deaths/saldo (+2/-1). Eventos numerados de tiro/abate evitam repeticao. Reconexao mantem o carro/skin. Motorista e atirador sao limitados ao assento autenticado.

Cliente prediz movimento, interpola remotos, recebe vida/morte/municao/geracao de respawn e mostra tiros confirmados. Nao calcula dano, usa poder ou renasce por conta propria no modo servidor. Fallback relay conserva o modo anterior (posicoes, sem garantia de combate compartilhado). Sirene permanece local.

Validacao: combate_rede.gd com dois WebSockets locais reais verificou fraude por state/damage/finish ignorada, tiros, morte, placar e respawn: FIM falhas=0. cliente_online.gd com dois jogos reais headless e 80 ms RTT, perda 0%, roteiro 40 s: FIM falhas=0, sem erro de script; servidor passo medio 2,341 ms, p99 3,977 ms, memoria reportada 231,5 MB, snapshot medio 775 bytes. Nao e medicao de VPS/iPhone nem carga final com bots/poderes.

Teste do dono apos integrar: dois clientes no servidor de partida, disparar ate destruir, conferir o mesmo saldo e respawn nos dois. Sem servidor, relay continua conectando; nao confundir com combate autoritativo.

Ainda falta nesta etapa: mundo compartilhado de esferas/poderes/bots e Tanuki visual (etapa 2); final e /finish (etapa 3); rede degradada/reconexao medida (etapa 4). Suporte de atirador separado implementado, ainda sem sessao duo completa em aparelho.

VPS: nenhuma acao agora; nao habilitar em producao antes das etapas seguintes. O backend ainda precisa do pacote de jogo atualizado pelo fluxo de deploy que o Backend Engineer documenta.
