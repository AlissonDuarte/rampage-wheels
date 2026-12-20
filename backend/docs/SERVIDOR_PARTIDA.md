# Servidor de partida — Rampage Wheels

Documento de desenho (sem implementação). Decide **onde e como** roda a simulação
da arena (carros, tiros, dano, poderes, kill feed) que hoje roda 100% local com
bots. O backend atual (`api.rampwheel.online`) já resolve login de convidado,
fila, lobby e histórico; a partida em si é o stub `server_addr` + `server_token`
(`docs/API.md`, `internal/matchmaking/service.go`). Este documento recomenda uma
opção e descreve o plano em fases para entregá-la.

---

## 1. O problema em uma frase

Temos um jogo de carros de combate em arena 3D, com física própria (aderência,
deriva, saltos, colisão, projéteis com balística) rodando em Godot Physics 3D.
Precisamos que até 5 carros (10 jogadores em duo) joguem juntos pela rede, com
celular como alvo (iPhone 11) em 4G, uma equipe pequena e **1 VPS já dividido com
outra aplicação**.

Dois fatos técnicos definem tudo:

- **Godot Physics 3D não é determinística entre plataformas.** PC (x86) e iPhone
  (ARM), versões de engine e o próprio motor de física divergem em ponto
  flutuante. Ou seja: **lockstep/replay determinístico está descartado** — não dá
  para cada aparelho simular sozinho e "bater" os resultados.
- **Celular em 4G quase sempre está atrás de CGNAT** (NAT de operadora) e pode
  bloquear UDP. Então a conexão entre dois telefones **nunca é direta**: precisa
  passar por um servidor (relay) ou por um servidor que seja a autoridade.

Consequência: ou existe **um servidor autoritativo**, ou **um aparelho vira o
"servidor"** (host) e os outros passam por ele. Não há terceira via sem servidor
quando o público é móvel.

---

## 2. Comparação das opções

### Opção A — Servidor autoritativo dedicado, Godot headless (RECOMENDADA)

Rodar o **mesmo projeto Godot em modo headless** (`godot --headless --script
match_server.gd`) como processo por partida. O servidor executa a física e a
lógica (combate, poderes, placar) e manda snapshots; o cliente prediz o próprio
carro e interpola os outros.

- **Esforço de implementação:** médio. A física e o combate já existem em GDScript
  (`carro.gd`, `combate.gd`, `efeitos_poder.gd`, `bot.gd`) — o trabalho é separar
  "o que roda no servidor" de "o que é só visual", trocar o input local por input
  remoto, e escrever o envelope de rede + predição/interpolação no cliente. É o
  caminho de maior reuso.
- **Custo de servidor:** baixo no início. Uma partida de 5 carros sem renderização
  é leve de CPU (o custo do jogo é quase todo gráfico, que o headless não roda).
  Num VPS de 1–2 vCPU cabem algumas partidas simultâneas; para dezenas, um segundo
  VPS barato dedicado ao match server.
- **Latência/banda no 4G (iPhone 11):** servidor em datacenter, uma ida e volta por
  jogador. Snapshots a 20 Hz de 5 carros cabem em ~5–15 KB/s por cliente (binário).
  TCP/WebSocket tolera bem isso; o risco é perda de pacote somada ao
  head-of-line do TCP (ver §4).
- **Trapaça:** boa. O servidor é a autoridade de vida, dano, morte, esferas e
  placar; o cliente só envia input. Dá para validar posição/velocidade e limitar
  taxa de comandos.
- **Reuso do código do jogo:** alto. É o mesmo projeto e as mesmas cenas/scripts;
  o modelo de carro, armas, poderes e bots são reaproveitados diretamente no
  servidor.
- **Riscos:** (1) refatorar o jogo para separar simulação de apresentação é o
  esforço real; (2) headless em Godot exige cuidar de export templates e de rodar
  o processo sem janela; (3) subir o servidor de partida num VPS dividido exige
  orquestrar processos (um alocador, §5).

### Opção B — Servidor autoritativo dedicado, reescrito em Go

Reescrever toda a física e o combate em Go (carro com deriva, projéteis,
colisões, 18 poderes) e fazer o servidor em Go puro.

- **Esforço:** muito alto. É reimplementar `carro.gd` (física de direção "simcade",
  esteiras, terreno, gelo/água) + `combate.gd` (balística, splash, teleguiado,
  batidas, dentes) + poderes. Semanas/meses de trabalho e **replica o que já
  existe**, com risco de divergir do jogo.
- **Custo de servidor:** o menor de todos (um binário Go é barato em RAM/CPU), mas
  irrelevante diante do custo de desenvolvimento.
- **Latência/banda:** idêntica à A (a rede é a mesma).
- **Trapaça:** igualmente boa (autoritativo).
- **Reuso do código do jogo:** zero. Tudo reescrito e mantido em paralelo.
- **Riscos:** desvio de física entre servidor (Go) e cliente (Godot) — o servidor
  decide posições que o cliente não consegue reproduzir, gerando correção visual
  constante. Alto risco de nunca "bater" com o jogo.

**Veredito: descartada** para esta equipe. Só faria sentido se a física fosse
trivial (não é) ou se houvesse uma equipe de backend sobrando.

### Opção C — Um aparelho como anfitrião (host-client) + backend de relay

Um jogador (o host) roda a partida autoritativa; os outros enviam input ao host e
recebem o estado dele. O backend só faz de ponte/relay (porque CGNAT impede P2P).

- **Esforço:** baixo para a fase 1 (o jogo já roda local; "abrir a partida" é
  pouco). É o jeito mais rápido de dois aparelhos se verem.
- **Custo de servidor:** só o relay (muitos clientes por pouco recurso), mas o
  **host paga** com bateria/CPU do aparelho (iPhone 11 rodando física de 5 carros
  **e** renderizando o próprio jogo), e com upload de banda 4G para servir os
  outros.
- **Latência/banda no 4G:** pior. O host em 4G tem upload limitado e alta
  variância; todos os outros dependem da conexão de celular do host. Se o host
  cair de conexão, a partida morre (precisa de migração de host, que é complexa).
- **Trapaça:** ruim. O host é autoridade e vê/adula tudo; sem defesa razoável.
- **Reuso do código:** total no host (é o jogo). Mas o cliente dos outros vira
  "remoto" do mesmo jeito que na opção A.
- **Riscos:** NAT ainda exige relay (logo o backend precisa do mesmo pipeline de
  A, só que sem autoridade), host advantage, desconexão do host mata a partida,
  custo de bateria/banda no aparelho.

**Veredito:** aceitável só como **fase 1 provisória** para validar a jogabilidade
em rede. Como alvo final, é objetivamente pior que A em trapaça, estabilidade e
custo operacional, e o relay necessário é quase todo o trabalho de rede que A já
exige.

### Resumo

| Critério | A. Godot headless (autoritativo) | B. Reescrita em Go | C. Host-client + relay |
| --- | --- | --- | --- |
| Esforço | Médio | Muito alto | Baixo (fase 1) |
| Custo de servidor | Baixo→médio | Muito baixo | Só relay (host paga) |
| Latência/banda 4G | Boa | Boa | Ruim (upload do host) |
| Trapaça | Boa | Boa | Ruim |
| Reuso do código | Alto | Nenhum | Total (no host) |
| Queda do "servidor" | Orquestrador reinicia | Orquestrador reinicia | Mata a partida |
| Veredito | **Recomendada** | Descartada | Só fase 1 provisória |

---

## 3. Recomendação

**Opção A: servidor autoritativo Godot headless, processo por partida, com um
alocador pequeno no backend.**

Por quê:

1. **Reuso máximo** do que já existe — o coração do jogo (`carro.gd`, `combate.gd`,
   `efeitos_poder.gd`, `bot.gd`) roda no servidor sem reescrita.
2. **Autoridade de verdade** onde importa (vida, dano, mortes, esferas, placar),
   sem host advantage nem migração de host.
3. **Encaixa no fluxo atual**: o backend já entrega `server_addr` + `server_token`
   como handoff — é exatamente a costura que falta, só que apontando para um match
   server real em vez do stub.
4. **Custo compatível** com 1 VPS: poucas partidas simultâneas no começo; um
   segundo VPS barato quando escalar.

O caminho de entrega é **em fases** (§6), começando por um relay de snapshots (que
é rápido e já prova "dois aparelhos se veem e se movem") e **crescendo autoridade**
em cima, em vez de tentar o servidor autoritativo completo de uma vez. Isso reduz o
risco: a fase 1 não exige refatorar toda a física para o servidor.

---

## 4. Protocolo, formato, tick e predição (para a opção A)

### Transporte: WebSocket (wss) primeiro; ENet/UDP como atalho opcional depois

- **Recomendo WebSocket (wss) como transporte principal** do match server, por três
  motivos práticos: (1) **iPhone + 4G** — WebSocket é TCP/TLS na porta 443, passa
  por qualquer rede, CGNAT e firewall de operadora; (2) o backend e o cliente
  **já usam WebSocket** (`/v1/ws`, `online.gd` com `WebSocketPeer`), então não há
  nada novo para abrir no VPS — reusa o Nginx/443 existente; (3) um só protocolo
  reduz código e bugs.
- O preço é o **head-of-line blocking do TCP**: uma perda de pacote segura os
  próximos até retransmitir. Num jogo de 5 carros a 20 Hz isso é aceitável; se o
  teste em 4G mostrar engasgos, a saída é adicionar **ENet (UDP) com o mesmo
  formato de mensagem** e um fallback WebSocket — mas só depois de medir, e exige
  abrir porta UDP no VPS (pergunte ao dono, §7).
- **WebRTC DataChannel não compensa aqui**: o trajeto é cliente↔servidor (não P2P),
  então o WebRTC só adicionaria TURN/relay próprio e complexidade sem ganho. Fica
  descartado.

### Formato das mensagens

- **Fase 1 (protótipo): JSON** com envelope `{"t": <tipo>, "seq": <n>, ...}`,
  igual ao estilo do lobby. Fácil de depurar; a 20 Hz e 5 carros a banda ainda é
  pequena.
- **Fase 3 (produção): binário** com um codec próprio em `StreamPeerBuffer`/
  `PackedByteArray`: 1 byte de tipo + varint de sequência + corpo. Snapshots de
  posição/rotação em float32 (ou quantizado) em vez de texto. Não usar a
  serialização `MultiplayerSynchronizer`/RPC do Godot como contrato público:
  amarrado demais à engine e difícil de inspecionar; um codec explícito é mais
  fácil de testar e de estender (mesma decisão do Conselho dos Cristais).

### Tick rate

- **20 Hz de snapshot** (a cada 50 ms), configurável. O servidor simula a 60 Hz
  (física) e publica snapshots a 20 Hz; o cliente renderiza a 60 fps.
- Input do cliente: enviado a 20 Hz (estado contínuo: acelerar, frear, direção,
  nitro, mira) + eventos pontuais (atirar, poder, troca de lugar). Não mandar
  "input pressionado/soltou" por frame — mandar o **estado do input** a 20 Hz.

### Interpolação e predição

- **Carro do próprio jogador — predição local:** o cliente simula o próprio carro
  localmente com o input que envia e, quando chega um snapshot do servidor,
  **reconcilia** (corrige suavemente a diferença). Isso dá resposta imediata ao
  volante mesmo com latência de 4G (80–200 ms).
- **Outros carros — interpolação:** renderizar os demais **atrasados ~100–150 ms**
  (2–3 snapshots), interpolando entre os dois últimos. Esconde o efeito dos pacotes
  perdidos e dá movimento suave.
- **Projéteis e efeitos:** dano e colisão são decididos no servidor; no cliente os
  tiros são previsão visual (o "acerto" final vem no snapshot). Explosão, fumaça,
  som e kill feed são **só no cliente**, disparados por eventos do servidor.

### O que é autoritativo

No servidor (Godot headless): posição/velocidade/rotação dos carros, vida, dano,
recarga/munição, mortes e renascimento, esferas e poderes coletados, nitro, placar,
cronômetro, alvo da dupla líder, **fim da partida** e estatísticas por carro.

No cliente: input, renderização, efeitos visuais/sonoros, câmera, minimapa (a partir
do estado recebido) e **nada que mude o resultado**.

---

## 5. Ligação com o fluxo atual e escala

### server_addr / server_token (o handoff de hoje)

Hoje `MATCH_SERVER_ADDR` é fixo (`ws://match.local:9100`) e o token é aleatório por
partida (`newHandoffToken()`, `service.go`). Com o match server real:

- O backend ganha um **alocador de partida** (novo serviço Go pequeno, ou método
  dentro do `internal/matchmaking`): ao formar a partida, ele **escolhe uma porta
  livre**, sobe o processo `godot --headless --script match_server.gd` para aquela
  partida, espera o healthcheck, e **devolve o `server_addr` real**
  (`wss://match.rampwheel.online:<porta>` ou `wss://match.../room/<match_id>`) em
  vez do stub. O `server_token` continua por partida e é o que **autentica o
  cliente** no match server.
- O cliente (`online.gd`) não muda a forma: continua recebendo `server_addr` +
  `server_token` em `room_ready` e conecta no match server com esse token.
- O match server **valida o token** de duas formas possíveis: (a) chama o backend
  `POST /v1/service/matches/{id}/validate` (novo, autenticado com
  `MATCH_SERVER_TOKEN`) ou (b) recebe o token assinado pelo backend e valida a
  assinatura localmente. Preferir (a) para manter o estado de autoridade no backend.

### finish

O match server, ao terminar (tempo/alvo de eliminações/desistência), **posta as
estatísticas** em `POST /v1/service/matches/{id}/finish` com `MATCH_SERVER_TOKEN`
(já implementado, `handlers_finish.go`). O Nginx já bloqueia `/v1/service/` da
internet (`docs/DEPLOY.md` §7); o match server chama por rede interna/local ou por
IP liberado. **Nada muda nessa rota** — ela foi feita para isso.

### Bots

Hoje os bots são `is_bot=true` nos participantes e `FILL_WITH_BOTS` completa a
partida. Com o match server, os bots **deixam de rodar no cliente e passam a rodar
no servidor** (o `bot.gd` existente, movido para o headless). O cliente deixa de
instanciar `Bots` quando está em partida online. A formação de partida (quem é bot)
permanece igual.

### Reconexão

O match server mantém o assento (carro) por uma **janela de graça** (ex.: 20 s) se
a conexão do jogador cair. O cliente reconecta com o mesmo `server_token` + um
`seat_id` (emitido no primeiro join). Enquanto ausente, o carro do jogador fica
parado ou vira bot provisório (decisão de gameplay — sugerir "vira bot temporário"
para não deixar a dupla morta). Se expirar, a partida continua sem ele e o assento
é marcado como saída. **Isso é o que elimina o problema do host** da opção C: o
servidor não depende de nenhum aparelho.

### Escala (2 aparelhos de teste → algumas dezenas de partidas)

- **2 aparelhos (dev):** roda o match server na mesma máquina do dev, rede local.
  Sem VPS.
- **Poucos jogadores (1 VPS):** alocador sobe 1 processo headless por partida;
  cabem algumas partidas simultâneas. Medir CPU/RAM reais por processo (§7).
- **Dezenas de partidas:** mover os match servers para um **segundo VPS barato** e
  deixar o backend de matchmaking/histórico no atual. O `server_addr` já aponta
  para o host certo, então a mudança é só de configuração do alocador. Se a banda
  TCP apertar, adiciona ENet/UDP nessa fase.

---

## 6. Plano em fases pequenas

### Fase 0 — Hoje
Estado atual: fila, lobby e handoff stub. Sem partida em rede. ✅ (base existente)

### Fase 1 — Dois aparelhos se veem e se movem na mesma arena
Objetivo: dois iPhones conectam, cada um vê o outro se movendo suave.

**Status: backend implementado ✅** — o relay de estado opaco via WebSocket
(`GET /v1/match/ws`, `internal/matchrelay`, `httpapi/handlers_match_ws.go`) está
pronto e testado. **Pendente: o cliente Godot** (por conta do GODOT ENGINEER).

- **Cliente Godot:** um modo "online" que, ao receber `server_addr`/`server_token`,
  conecta no match server (WebSocket), envia o transform do próprio carro a 20 Hz e
  instancia os carros remotos (interpolação simples) em vez de bots. Nenhuma física
  autoritativa ainda — cada cliente simula o próprio carro e o servidor só repassa
  (relay de snapshots).
- **Backend/match server:** o relay mínimo já existe (Go, sem física): autentica o
  token de acesso do jogador, registra a conexão por assento e repassa os snapshots.
  Nesta fase o endereço é o próprio backend (`/v1/match/ws`), sem alocador.
- **Critério de aceite:** dois aparelhos na mesma arena, movimento do outro sem
  "teleporte" visível, saída de um não derruba o outro.

### Fase 2 — Autoridade de movimento + predição
- **Match server (Godot headless):** passa a rodar a **física dos carros** como
  autoridade. Clientes enviam **input** (acelerar/frear/virar/derrapar/nitro) em
  vez de transform; o servidor devolve snapshots autoritativos.
- **Cliente:** predição local do próprio carro + reconciliação; interpolação dos
  outros (o que foi esboçado na fase 1 vira predição de verdade).
- **Critério de aceite:** no 4G, o volante responde imediato no próprio carro e os
  outros carros deslizam suaves; não há "puxão" grande após reconciliação.

### Fase 3 — Combate autoritativo
- **Match server:** tiros, dano, vida, morte/renascimento, esferas e poderes, nitro,
  placar, cronômetro e alvo da dupla líder — tudo autoritativo. Efeitos e kill feed
  viram eventos servidor→cliente. Bots passam a rodar no servidor.
- **Cliente:** remove a simulação de combate local em partida online; passa a
  desenhar a partir do estado/eventos do servidor.
- **Backend:** ao fim, o match server chama `/finish` com stats reais por carro.
- **Critério de aceite:** uma partida completa contra outro humano fecha com
  estatísticas corretas no histórico e recompensas (PONTOS.md).

### Fase 4 — Produção e escala
- Alocador de partidas (porta/processo por partida), reconexão robusta, validação
  de sanidade dos inputs (anti-trapaça básico), código binário das mensagens,
  monitoramento (CPU/RAM por processo) e, se medido necessário, ENet/UDP.

---

## 7. Perguntas para o dono (respondidas)

1. **CPU/RAM do VPS** (169.58.110.174): **4 vCPU e 8 GB** (resposta do dono).
2. **Firewall de painel do provedor:** porta UDP **pode ser liberada depois**, se
   o ENet for necessário.
3. **Orçamento mensal:** um **segundo VPS pequeno é possível** quando escalar.
4. **Anti-trapaça no lançamento:** só a **base autoritativa + regras simples**
   (limite de velocidade e de taxa de tiro) por enquanto.

Essas respostas permitem: começar com o relay no VPS atual (4/8 GB dá folga para
algumas partidas simultâneas) e, na Fase 3+, adicionar a autoridade de velocidade
e taxa de tiro no servidor, adiando ENet/UDP e o segundo VPS até haver demanda
medida.

---

## 8. Decisões assumidas (para confirmar)

- **Transporte WebSocket (wss) como principal**, ENet/UDP só se a latência em 4G
  exigir. (Justificado em §4.)
- **Processo Godot headless por partida**, com alocador no backend — e não um único
  processo com N salas, para isolar falhas e escalar por partida.
- **20 Hz de snapshot**, 60 Hz de simulação no servidor, 60 fps de render.
- **Reaproveitar o `bot.gd` existente** como bots server-side, em vez de manter bots
  no cliente em partida online.
