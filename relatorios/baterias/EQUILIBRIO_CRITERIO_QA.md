# Critério do juiz (QA) — campanha de equilíbrio dos carros

Pré-registrado pela QA em 20/12/2026, antes de ver qualquer rodada nova (a linha de base é o commit `93fa354`, pasta `precisao_pos/`: Buggy 6/40, Mini Tanque 16/40, Interceptador 6/40, Razor 12/40). O GODOT ENGINEER implementa, roda as baterias e mantém `EQUILIBRIO.md`; a QA julga cada rodada, decide a próxima alavanca com o engenheiro e escreve `EQUILIBRIO_FINAL.md`.

## Alvo do dono ("equilíbrio legal", não precisa ser 25% cada)

Numa bateria FFA de **40+ partidas de 5 min** (bots, rotação ortogonal nível×carro, mesmo harness `precisao_armas.gd`):

1. **Vitórias por carro:** nenhum carro com **menos de ~10%** das vitórias e nenhum com **mais de ~35%**. Em contagem de partidas ganhas (1 vencedor por partida): **≥ 4/40 e ≤ 14/40**; em confirmação de 80 partidas: **≥ 8/80 e ≤ 28/80** (10%–35% arredondado para o inteiro mais próximo que respeite os limites).
2. **Abates:** nenhum carro com média de abates (por aparição-partida) **> 30% abaixo da média geral** (média das aparições dos 4 carros). Também reporto saldo médio (2×abates − mortes) e dano, mas a porta é abates/participação.
3. **Viabilidade por nível:** em cada faixa de nível de bot, **pelo menos 2 carros** devem vencer ao menos 1 partida na bateria de 40 (na confirmação de 80, ao menos 2 vitórias por carro viável). Leio a tabela carro × nível do bot que pilotava o vencedor nas partidas mistas. O nível **Fácil fica isento**: em lobby misto o bot Fácil nunca venceu com nenhum carro em nenhuma bateria (0 vitórias em todas as células Fácil), logo a célula não distingue carros; avalio Médio, Difícil e Ultra.
4. **Confirmação:** o alvo só é declarado atingido depois de uma bateria de **≥ 80 partidas** (40+ não bastam; com 40 o IC 95% de uma taxa de 20% vai de ~9% a ~36%). Se a confirmação falhar, volto à prancheta e conta como rodada (respeitando o limite de 8).
5. **Paradas:** alvo atingido na confirmação; ou 8 rodadas; ou **3 rodadas seguidas sem melhora** da melhor configuração — nesse caso fica a melhor encontrada (medida pelo critério abaixo).

## Como julgo cada rodada (ruído e evidência)

- **Unidade de análise = partida.** Um carro pode aparecer 2× na mesma partida; agrego por partida e comparo baterias com teste de permutação bicaudal entre partidas (5.000 permutações) e IC 95% bootstrap independente por grupo (3.000 reamostragens). Para taxas de vitória uso Wilson 95%.
- **Não reajo a 1–2 vitórias.** Com 40 partidas, mudanças de ±1–2 vitórias são ruído. Só considero que uma alavanca "funcionou" se o efeito aparecer na métrica diretamente visada (ex.: tempo sem munição/DPS para pente, precisão para trava) e/ou nas vitórias com p < 0,05 de forma coerente, e se repetir/sobreviver na confirmação. Efeito em métrica intermediária sem mexer em vitórias = "direção certa, ainda não pagou"; efeito em vitórias dentro do ruído = "inconclusivo".
- **Melhor configuração (para a parada de 3 rodadas sem melhora):** uma configuração A é melhor que B se, na bateria de 40, passar mais portas do alvo (vitórias 4–14, abates >70% da média, viabilidade por nível) e, empatando nas portas, tiver menor "excesso" = `max(0, 14 − vitórias_Mini) + max(0, vitórias_Mini − 14) + max(0, 4 − vitórias_Buggy) + ...` (distância às portas de vitória) + `max(0, 0,70×média_geral − menor_abates_médio)`; persistindo empate, maior número de carros dentro de 10%–35%. Não reordeno por diferença de 1–2 vitórias: se A e B estão ambas dentro do alvo, considero que não houve melhora material entre elas para fins de parada.
- **Uma ou duas alavancas por rodada**, preferindo a hipótese mais forte ainda não testada; se a rodada piorar o carro fraco ou fizer um controle furar a porta (>14/40 ou abates <70%), a próxima rodada desfaz/limita.
- **"≥2 carros viáveis por nível" não significa mexer em nível de bot** (os níveis são fixos); se em algum nível só um carro vence, a alavanca é no carro fraco daquele nível (ex.: Buggy com bot Médio/Difícil) ou no dominante.

## O que leio em cada bateria (métricas por carro, por partida)

- Vitórias: contagem em 40/80 partidas, % das partidas, % das aparições do carro (cada carro tem 50 aparições em 40 partidas), IC 95% de Wilson; vitórias por carro × nível do bot que pilotava.
- Abates e mortes por partida e por aparição; saldo médio; razão K/D; vida média por vida; tempo até a 1ª morte.
- Precisão FFA (`acertos_carro/disparos`) com IC bootstrap por partida e por faixa de distância (0–10, 10–20, 20–35, 35+ m); % de foguetes teleguiados (Buggy); erros (chão/obstáculo/expirado/ar).
- Dano: direto e splash por aparição-partida e por segundo vivo (DPS de arma = (direto+splash)/tempo vivo), dano causado total (inclui batida), dano por acerto.
- Uptime: % do tempo vivo recarregando, % do tempo vivo sem munição, tiros por minuto vivo, intervalo médio entre gatilhos, projéteis expirados.
- Controles: as mesmas métricas para Mini Tanque, Interceptador e Razor; sinal de alerta se um controle piorar de forma estatisticamente significativa e coerente (não uma métrica isolada entre dezenas).

## Alavancas permitidas (lembrete do dono)

Só constantes de balanceamento dos carros/armas/munição/vida (e distribuição de munição extra se preciso), valendo igual para jogador e bots; variação máxima ~±35% por variável por rodada (vida 120–350; dano e alcance dentro de ±60% do original total); sem mudar regras de partida, poderes (exceto o necessário para munição), mapa, UI, desempenho; manter a identidade de cada carro (Buggy: foguete teleguiado de longo alcance/pouca vida; Mini Tanque: chumbo curto de alto dano e vida; Interceptador/Phantom: metralhadora precisa; Razor: chama curta). Cada rodada = um commit local sem push, testes verdes, bateria destacada com status em arquivo, linha no `EQUILIBRIO.md`.

## Ordem inicial de alavancas (sujeita ao resultado de cada rodada)

1. **Rodada 1 (primeiro passo do dono):** Buggy reserva por tubo 5→8 (12→20 foguetes/vida) + recarga 3,2→2,8 s. Esperado: tempo sem munição 28,6% → <8%, DPS de arma 3,15 → ~3,5–3,8, mais abates/vitórias; controles estáveis. Se o Buggy sair de 6 para ≥10 vitórias/40 sem o Mini Tanque cair abaixo de 14, o alvo pode já ficar perto.
2. **Se o Mini Tanque continuar >14/40:** nerf suave e identitário no Mini Tanque (ex.: vida 300→270–280 ou recarga 3,2→3,6–3,8 s; ou dano por baga 4,5→4,2), uma alavanca por vez, monitorando abates e precisão.
3. **Se o Buggy ainda ficar <4/40 ou 0 vitórias com bots Médio/Difícil:** ativar "só atirar travado acima de 12 m" no bot de míssil (ou aproximar a folga de disparo do cone de trava), que ataca a causa já medida (67,4% dos foguetes ainda não teleguiados, acertando ~19%).
4. **Se o Interceptador cair abaixo de 4/40 ou ficar com abates >30% abaixo:** devolver precisão/vida/recarga a ele (ex.: dispersão 1,7°→1,5° ou vida 250→270), sem tocar no Buggy.
5. **Razor** só entra se furar a porta (>14/40 ou <4/40 ou abates) ou se for o dominante depois de Mini/Buggy resolvidos.
6. **Confirmação:** bateria de 80+ partidas (mesmo harness, 40+40 ou 80 sementes novas), depois de o alvo passar em 40; só então declaro pronto.

*Aplico o mesmo critério a qualquer rodada que o engenheiro propuser por conta própria; se ele testar uma alavanca diferente, avalio pelo efeito medido e pelo ruído, não pela intenção.*
