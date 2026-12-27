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

**Status: servidor em protótipo ✅** (`jogo/servidor/`; contrato, protocolo, medições e levantamento da fase 3
na §9). Predição no cliente e alocador no backend ✅ (ligar em produção: `DEPLOY.md` §15).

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

---

## 9. Fase 2: servidor de movimento (implementado em `jogo/servidor/`)

Estado: servidor e cliente (predição, reconciliação, interpolação e "voltar à base") funcionando e testados em
localhost com rede simulada, no branch `cliente-fase2`. Alocador no backend: commit b06ec98. Nada publicado.

| Arquivo | Papel |
| --- | --- |
| `partida.tscn` / `partida.gd` | processo da partida: config, WebSocket, assentos, snapshots, encerramento |
| `carro_servidor.gd` | estende `scripts/carro.gd`; desliga som, aura, esteira desenhada, marcas de pneu e dano |
| `combate_servidor.gd` | estende `scripts/combate.gd`; só batidas (empurrão e rodopio), dano sempre 0 |
| `piloto_remoto.gd` | fila de inputs por passo (seq); responde `forca(acao)`, como o bot |
| `scripts/rede_partida.gd` (cliente) | modo `servidor`: inputs, predição, reconciliação, carros remotos, caixotes |
| `scripts/voltar_base.gd` (cliente) | segurar R / botão "BASE" 1,5 s; barra e motivo quando não pode |

Mudanças no jogo para a fase 2: `carro.gd` (`sem_dano`, `pedido_base`, `estado_fisico()`, `desvio_visual`,
`no_ar()`), `arena.gd` (o celular passou a ter a mesma física do PC; ver 9.2), `main.gd`, `pausa.gd`, `menu.gd`.

### 9.1 Contrato de lançamento

```
godot --headless --path <pasta do jogo> res://servidor/partida.tscn -- --config=<arquivo.json absoluto>
```

```json
{"porta": 9101, "bind": "127.0.0.1", "match_id": "<uuid>", "arena": "deserto",
 "assentos": [{"car": 0, "role": "driver", "token": "<token deste jogador>", "modelo": 0}],
 "espera_s": 60, "vazio_s": 30, "max_s": 900}
```

- `arena`: `deserto` (padrão, também sem o campo; `parque_do_deserto` ainda vale) ou `neo_shangai`. Id desconhecido é
  config inválida. O catálogo fica em `jogo/scripts/arenas.gd`; o `welcome` devolve o id em `arena`.
- `assentos`: só humanos; `car` de 0 até o limite da arena menos 1 (deserto 4, Neo Shangai 9); `role` = `driver` ou `gunner`; cada token e cada lugar aparecem uma vez.
- `modelo` é opcional: 0 Buggy, 1 Mini Tanque, 2 Interceptador, 3 Razor. Sem ele vale o
  `&modelo=` da primeira conexão do motorista; sem os dois, 0.
- Teste à mão: `--porta=9101 --partida=x --tokens=a,b` (motoristas dos carros 0, 1...) e `--bind=0.0.0.0`
  para outro aparelho na rede local. Em produção use o arquivo: argumentos aparecem na lista de
  processos. O arquivo contém tokens: permissão 600, e apague depois do PRONTO.
- `nitro` e `bases` na config existem só para os testes.

**Pronto:** linha `SERVIDOR_PRONTO {"porta":9101,"match_id":"..."}` no stdout. A porta só abre com a arena
carregada, então conectar em TCP também serve de healthcheck.

**Fim:** o processo sai sozinho e imprime `SERVIDOR_FIM {...}` (motivo, passos, tempo por passo).

| Código de saída | Quando |
| --- | --- |
| 0 | `ninguem_entrou` (`espera_s`), `vazio` (`vazio_s`) ou `tempo` (`max_s`) |
| 2 | config inválida (motivo no stderr) |
| 3 | porta ocupada |

Pode ser morto a qualquer momento: não há estado a salvar. **Nesta fase o servidor não chama `/finish`**:
sem placar, gravaria estatísticas falsas. O alocador encerra sem pontuar a partida cujo processo saiu.

**Token por jogador:** antes o `server_token` era um só por partida, o que deixaria um jogador dirigir o
carro do outro. O backend passa a gerar um por participante humano; o formato das respostas não muda.

**Campos que o backend já envia** (o servidor atual ignora; são para a fase 3):
`mode` (`solo`|`duo`), `arena` (`"deserto"`|`"neo_shangai"`, sempre presente; sem ela o servidor deve assumir
`"deserto"`; a Neo Shangai tem de 6 a 10 carros em `participantes`), `participantes` (`[{car, role, bot, nome?}]`, todas as linhas da
partida), `regras` (`{alvo_pontos, pontos_abate, pontos_morte, duracao_s}`) e `finish_url`. A credencial vem
na variável de ambiente `MATCH_SERVER_TOKEN`, nunca no arquivo; o processo não
recebe `DATABASE_URL` nem `JWT_SECRET`. Na fase 3: chamar o `/finish` só quando a
partida acabar de verdade, com um item por participante (no duo, `kills` e dano só
no assento que causou; `deaths` e distância nos dois). O backend espera até 45 s
pela linha `SERVIDOR_PRONTO`.

### 9.1.1 Várias partidas por processo (anfitrião)

Com `MATCH_SERVER_SLOTS` maior que 1, o alocador não sobe um processo por partida: sobe processos anfitriões
(`res://servidor/anfitriao.tscn`) e manda as partidas pelo stdin. Cada partida fica num `SubViewport` com mundo
próprio (`own_world_3d`): física, raios e colisões não se misturam, mas cenas, malhas e scripts são carregados uma vez
por processo. Para o aparelho nada muda: cada partida continua na sua porta, com o mesmo protocolo.

```
godot --headless --path <pasta do jogo> res://servidor/anfitriao.tscn -- --vagas=4
```

| Direção | Linha |
| --- | --- |
| stdin | `{"cmd":"partida","config":{...}}` (o mesmo JSON do `--config`, sem arquivo: os tokens não vão para o disco) |
| stdin | `{"cmd":"drenar"}`: para de ler e sai quando a última partida acabar (deploy sem derrubar partida) |
| stdout | `ANFITRIAO_PRONTO {"vagas":4}` |
| stdout | `SERVIDOR_PRONTO {"porta":9101,"match_id":"..."}` (igual ao processo sozinho) |
| stdout | `PARTIDA_SAIU {"match_id":"...","codigo":0}`: 0 limpa, 2 config, 3 porta, 5 sem vaga, 6 pedido inválido ou id repetido |

O stdin fechar (backend caiu) também drena. O alocador sobe um anfitrião novo quando todos estão cheios, drena os que
esvaziam e deixa um de reserva. Se o anfitrião morre, as partidas dele terminam sem pontuar (OnExit com erro).

**Quantas vagas.** Um anfitrião roda num núcleo só: as partidas dele dividem um passo de física de 16,6 ms. Medido com
`jogo/testes/carga_anfitriao.gd` (Linux, 4 núcleos, Godot 4.6.2, Parque do Deserto, por partida 2 motoristas
conectados atirando + 8 bots, 30 s, uma rodada cada):

| Modo | Partidas | Núcleos | Memória | Snapshots/s |
| --- | --- | --- | --- | --- |
| processo por partida | 2 | 0,76 | 821 MB | 20 |
| processo por partida | 4 | 1,70 | 1643 MB | 20 |
| processo por partida | 6 | 2,61 | 2371 MB | 20 |
| anfitrião, Godot Physics | 2 | 0,73 | 527 MB | 20 |
| anfitrião, Godot Physics | 4 | 1,04 (saturado) | 724 MB | **13,5** |
| anfitrião, Jolt | 2 | 0,41 | 491 MB | 20 |
| anfitrião, Jolt | 4 | 0,81 | 669 MB | 20 |

- O anfitrião não deixa a partida mais barata em CPU; o ganho é memória (~380 MB do processo + ~100 MB por partida,
  contra ~400 MB por partida).
- Com o Godot Physics de hoje, use `MATCH_SERVER_SLOTS=2`. Com 4 o núcleo satura e os snapshots atrasam.
- Com Jolt cabem 4 por anfitrião. O Jolt ainda não está ligado no projeto: falta testar batidas, combate e o cliente
  iPhone com ele (a predição precisa do mesmo motor).
- Um anfitrião por núcleo: o alocador sobe quantos precisar, limitado pelas portas (`MATCH_SERVER_PORT_MIN/MAX`).
- `passo_ms` do `SERVIDOR_FIM` dentro do anfitrião inclui o trabalho das outras partidas (as prioridades de
  `_physics_process` valem para a árvore inteira): compare CPU do processo, não esse número.

### 9.1.2 Build de release exportado

Em produção (`Dockerfile.match`) o servidor não roda no binário do editor: o build exporta o projeto com o preset
**"Servidor Linux"** (servidor dedicado, template de release) e a imagem leva só `servidor.x86_64` + `servidor.pck`.

```
godot --headless --path jogo --export-release "Servidor Linux" out/servidor.x86_64     # precisa do template 4.6.1
./out/servidor.x86_64 --headless -- --cena=partida --config=partida.json
./out/servidor.x86_64 --headless -- --cena=anfitriao --vagas=2
```

- O template de release não aceita cena, `--path` nem `--main-pack` na linha de comando. Por isso, só nesse build, a
  cena principal é `servidor/inicio.tscn` (`run/main_scene.dedicated_server`), que escolhe pela opção `--cena`.
- `run/flush_stdout_on_print.dedicated_server=true`: sem isso o release segura o stdout num buffer e o
  `SERVIDOR_PRONTO` só chegaria ao backend quando o processo terminasse.
- O backend reconhece o modo pelo `MATCH_SERVER_PROJECT` terminando em `.pck` (o binário fica ao lado, com o mesmo
  nome). Com uma pasta, segue lançando o editor com `--path`, como antes.
- Medido com `carga_anfitriao.gd -- --bin=out/servidor.x86_64` (mesma carga de 9.1.1, 4.6.1, uma rodada cada):

| Modo | Editor | Release |
| --- | --- | --- |
| 4 processos | 1,56 núcleo, 1597 MB | 1,49 núcleo, 1493 MB |
| anfitrião, 2 partidas | 0,73 núcleo, 527 MB | 0,67 núcleo, 485 MB |

  Ganho pequeno (5–8% de CPU, 7–9% de memória), mas sem custo: a imagem também fica sem o editor e sem o código, e a
  partida sobe sem reimportar recursos.

### 9.1.3 Arena só com física no servidor

O servidor monta a arena com `so_fisica = true`. No Parque do Deserto isso pula céu, luz, água, horizonte, a
vegetação inteira (modelos e pacotes `.glb`), a parte visual do terreno (normais, cores e material, a colisão usa só
vértices e índices), a junção de malhas e os cacos dos caixotes. Depois de montar, `_podar_desenho()` tira da árvore
o que só desenha ou toca som (malhas, partículas, luzes, áudio e animações sem corpo no mesmo conjunto). Fica todo
corpo que colide e os nós que o jogo guarda: caixotes, esferas de poder, roda-gigante.

| Deserto no servidor | Antes | Depois |
| --- | --- | --- |
| nós | 6086 | 3189 |
| memória da arena | 133 MB | 78 MB |
| montagem | 5,6 s | 1,7 s |

Em carga (`carga_anfitriao.gd`, mesma de 9.1.1): ~19–23% menos memória por partida (2 processos: 385 → 312 MB;
anfitrião com 3: 201 → 154 MB). CPU por passo igual: o que custa é o carro, não o enfeite.

A colisão tem de sair idêntica à do aparelho, senão a predição erra: `testes/arena_fisica.gd -- --servidor` compara
cada forma (posição, rotação, camada e hash dos triângulos a 1 mm), caixotes, setas, molas, rampas, esferas e
largadas com a arena do PC. As duas arenas saem com a mesma assinatura.

### 9.2 Protocolo

Conexão: `<server_addr>?match_id=<id>&token=<server_token>[&modelo=0..3]`. O caminho da URL é ignorado (o Nginx
pode rotear por `/match/<porta>`). O token vai na query: não grave a query no access_log dessa rota.

Cliente → servidor (texto, até 512 bytes, até 60 mensagens/s):

| Tipo | `data` |
| --- | --- |
| `input` | `{"seq":S, "l":[[a,f,d,bits], ...]}`: um item **por passo de física** (60 Hz), o último é o passo `S`; o cliente manda 3 por mensagem (20 Hz) e até 30 |
| `input` (antigo, ainda aceito) | `{"seq":int, "a", "f", "d", "derrapar", "nitro"}`: vale até o próximo |
| `ping` | `{"t":<ms>}` → `pong` com o mesmo `t` |

- `a` acelerar 0..1, `f` frear 0..1, `d` -1..1 (positivo = direita); `bits`: 1 derrapar, 2 nitro, 4 voltar à base.
- O servidor consome **um seq por passo**. Se o seq do passo ainda não chegou, repete o último real (sem o bit 4)
  e o real, quando chega, é descartado. Um "voltar" atrasado vale no passo seguinte. A cada 60 passos a fila se
  ajusta: guarda 0 a 2 passos de folga conforme a chegada (rede ruim = um pouco mais de atraso, menos palpites).
- Se meio segundo de janela passa com o servidor à frente do que o aparelho já mandou (engasgo do aparelho), o `seq`
  do servidor volta: o `ack` pode diminuir. Um pulo de `seq` maior que a fila (mensagens descartadas) é aceito.
- Sem input por 0,5 s o servidor solta tudo.
- `seq` começa em 1 **a cada conexão** e sempre cresce; repetido ou menor é ignorado.
- Campo ausente vale 0/false; valor fora da faixa é cortado; tipo errado descarta a mensagem.
- **Voltar à base** (bit 4): o servidor decide com `carro.pode_voltar_base()` (vivo, fora da recarga de 2,5 s e
  não no ar: chão a até ~2 m abaixo). Leva à base de partida, virado para a frente, parado. O cliente não prevê o
  salto: espera o snapshot (≈ 1 ida e volta).

Servidor → cliente:

| Tipo | `data` |
| --- | --- |
| `welcome` | `{car, role, tick, tick_hz:60, snap_hz:20, peers:[{car, role, bot}]}` |
| `peer_joined` / `peer_left` | `{car, role}`. O carro de quem saiu **continua na arena**, sem comando |
| `snap` | `{tick, ack, e:[...], carros:[{car, m, p, q, lv, v, t, g, n, tb}], qb:[...]}` a 20 Hz |

- `ack` = último `seq` já aplicado na física deste `tick`. Para o atirador é sempre 0.
- `e` = estado escondido do próprio carro na ordem de `carro.gd` `ESTADO_FISICO` (volante, marcha, rodopio,
  esperas, relógio da ondulação do piso...). Sem ele a predição continua errando depois de cada correção.
  Vazio para o atirador. Se mudar a lista, cliente e servidor mudam juntos.
- `qb` = índices de `arena._quebraveis` (caixotes e tambores) quebrados agora.
- Acrescentados ao desenho original, porque a predição precisa deles: `g` = giro do chassi (rad/s,
  positivo = direita), `n` = nitro (0..100), `tb` = segundos restantes do turbo das setas,
  `fs` = segundos restantes do freio de quem passou contra as setas.
- `carros` traz todos os assentos, inclusive quem ainda não conectou.
- `placar` = uma linha por carro (`car`, `kills`, `deaths`, `saldo` com os pesos de `regras`, `pos` = colocação) e
  `jogo` = `[segundos que faltam, saldo alvo]`. O HUD do placar usa só isto. Cliente novo com servidor antigo mostra o saldo sem o tempo.
- `welcome.arena` = `"deserto"` ou `"neo_shangai"`: o cliente carrega o mapa por ela (campo omitido em
  backend antigo, então o cliente assume `deserto`).
- `welcome.gente` = `[carro, papel, é bot, nome]` por assento. O nome vem de `participantes[].nome`, que é opcional;
  sem ele o jogo mostra "Jogador N", "Bot N" ou, no duo, "Dupla N".

| Fechamento | Motivo |
| --- | --- |
| 4000 | a partida acabou |
| 4401 / 4404 | token inválido / `match_id` de outra partida: não tente de novo |
| 4409 | o mesmo token conectou em outro lugar: não tente de novo |
| 4429 | mensagens demais |

Outra queda: reconecte com o mesmo token; o carro segue onde estava.

Para quem fizer a predição:

- A direção do servidor é a de `carro.gd`, sem cópia: com os mesmos comandos, jogo e servidor deram o mesmo
  trajeto até a primeira batida (diferença máxima de 0,14 mm em ~1.300 m, na mesma máquina).
- **Encostando em parede o próprio jogo não repete o trajeto**: o jogo contra ele mesmo diferiu 3 mm, e contra o
  servidor até 11 cm, em 15 s. Corrija com suavidade depois de batidas, não espere igualdade.
- Não há dano, então a batida na parede não explode o carro no servidor; o cliente precisa desligar o dano local.
- Sem dano nada enche o nitro: a barra fica em 0 nesta fase, embora o botão funcione.
- Caixotes e tambores: o cliente quebra na hora (prevê) e segue `qb`; um caixote que o servidor diz inteiro volta.
- **A arena do celular tem que ter a mesma física do PC.** Antes desta fase o celular sorteava outra decoração
  (743 de 1.621 corpos diferentes); agora só deixa de plantar parte dela. `testes/arena_fisica.gd` confere.

Como o cliente faz (`rede_partida.gd`, modo `servidor`; com `server_addr` vazio continua o relay da fase 1):

- Cada passo: lê os botões (prioridade de física -10), o carro anda com eles e o resultado vai para um histórico
  por `seq` (prioridade +10). O dano local fica desligado e o nitro em 0.
- Snapshot: `erro = servidor(ack) − previsto(ack)`; soma o erro à física atual e ao histórico ainda não
  confirmado (posição, giro, velocidades, nitro, turbo e `e`). A posição anda até o lugar certo deslizando
  (`move_and_collide`): pular para dentro do chão faz o motor empurrar o carro para cima no passo seguinte, e o
  carro decola. Só a carroceria desenhada fica para trás (`desvio_visual`) e alcança em ~0,1 s.
- Erro acima de 4 m: vai direto para o estado do servidor (contado como teleporte; a volta à base não conta).
- Outros carros: relógio do servidor (`tick`/60), mostrados 100 ms atrás, interpolados; snapshot atrasado
  segue em frente pela velocidade até 0,3 s; o pulo depois de um buraco é absorvido em ~0,2 s.

### 9.3 Medições

Ryzen 7 5700X, Windows, Godot 4.6.1 do editor (não o export), todos os carros dirigindo, 30 s por medida:

| Carros | CPU (de um núcleo) | Scripts por passo: média / p99 | Memória | Saída por cliente |
| --- | --- | --- | --- | --- |
| 1 | 17–20% | 1,1 / 2,0 ms | 330 MB | 3,8 KB/s |
| 2 | 22–25% | 2,3 / 3,5 ms | 331 MB | 6,5 KB/s |
| 5 | 40–42% | 5,1 / 8,1 ms | 331 MB | 14,8 KB/s |

Passos por segundo: 60 em todos os casos. Carregar a arena leva ~4,6 s: o alocador deve contar com isso.

O VPS **não foi medido**. Se cada vCPU render metade deste núcleo, uma partida de 2 carros gasta ~0,5 vCPU e
uma de 5, ~0,85. Meça com `testes/servidor.gd -- --cpu` lá antes de fixar o limite de partidas.

### 9.4 Testes

```
godot --headless --path jogo --script res://testes/servidor.gd                  # rede, ack, lixo, queda e volta
godot --headless --path jogo --script res://testes/servidor.gd -- --batida      # batida, nitro, códigos de saída
godot --headless --path jogo --script res://testes/servidor.gd -- --cpu --carros=2
godot --headless --fixed-fps 60 --path jogo --script res://testes/servidor_paridade.gd
godot --headless --path jogo --script res://testes/cliente_online.gd -- --ida_volta=200 --perda=3 --segundos=40
godot --headless --path jogo --script res://testes/arena_fisica.gd                # e de novo com -- --perfil-mobile e -- --servidor
godot --headless --path jogo --script res://testes/anfitriao.gd                  # várias partidas num processo, isoladas
godot --headless --path jogo --script res://testes/carga_anfitriao.gd -- --modo=anfitriao --partidas=2   # ou --modo=processos
godot --headless --path jogo --script res://testes/carga_anfitriao.gd -- --modo=processos --partidas=2 --bin=out/servidor.x86_64
```

`cliente_online.gd`: servidor local + 2 clientes reais (`main.tscn`) atrás de um proxy TCP com atraso e perda
(perda = pacote segurado por mais 2× o atraso, em ordem, como o TCP faz). Dirigem, batem em parede, testam
"voltar à base" e medem erro da predição, teleportes, tremor da carroceria e saltos dos carros remotos.

### 9.5 Levantamento para a fase 3 (combate autoritativo)

O que mistura simulação com desenho, HUD ou áudio. Esforço: P = até meio dia, M = 1 a 2 dias, G = 3 a 5 dias
de uma pessoa (estimativa por leitura do código, não medida).

| Arquivo | O que está misturado | O que separar | Esforço |
| --- | --- | --- | --- |
| `carro.gd` | `_armas`, `_soprar`, `_atirar`: munição, cadência e recarga junto de `combate.som`, `combate.vfx`, recuo e jato. A boca do tiro depende de `_torre`, filha de `_visual`, que a suspensão visual inclina. `receber`/`_renascer`: vida e morte junto de destroços, explosão e `_visual.visible`. `_bater`: física junto de faíscas e tremor de câmera. `_montar`: atributos junto de malhas, chamas e partículas | sinais `disparou`, `recarregou`, `morreu`, `renasceu`; efeitos ouvindo os sinais; estado de armas num objeto próprio | G |
| `combate.gd` | `_physics_process` dos tiros move, testa acerto, causa dano e toca som/efeito no mesmo laço; `disparar` guarda o rastro visual no tiro. `carro` = "o jogador deste aparelho" em `todos`, `causar` (`atingido`), `_som_passando` e `foguete_acertou` | lista única de carros sem "o jogador"; eventos `tiro`, `impacto`, `explosao`, `abate`; som e câmera só no cliente | G |
| `main.gd` | cria simulação, câmera, HUD, controles e testes no mesmo `_ready` | quase nada para o servidor, que já não usa `main.gd`. No cliente: modo online sem simulação de combate | P |
| `mira.gd` | `atualizar` calcula alvo, trava do foguete e ponto mirado **a partir da câmera**; `travada` lê `Input`; dispersão e coice usam `randf` | parte sem câmera que receba `yaw`, `pitch` e "mirar" pela rede; o input ganha esses campos | M |
| `efeitos_poder.gd` | regra dos 18 poderes junto de bolha, transparência, sons e malha da granada | regra no servidor, eventos de início/fim no cliente | G |
| `esferas_poder.gd` | coleta e sorteio junto de efeito e de `_hud_aviso`, que procura a HUD na cena | sinais `coletou` e `recusou`; estado das esferas no snapshot | P |
| `bot.gd` / `bots.gd` | o bot já decide sem câmera; `bots.gd` mistura criação com rótulos e teclas | função de criar bots sem interface | P |
| `metricas.gd` | quase pronto; falta o formato do `/finish` | exportar os números por assento | P |

Armadilha que atravessa os arquivos: **`piloto != null` hoje quer dizer "é bot"**. No servidor todo humano tem piloto.
Se `efeitos_poder.gd` entrar como está, `_bot_decide` usará os poderes pelo jogador. Troque por um campo explícito
(`eh_bot`) antes de começar; afeta `carro`, `esferas_poder`, `efeitos_poder`, `metricas` e `motor`.

Ordem sugerida: `eh_bot` e lista única de carros → `carro.gd` + `combate.gd` → `mira.gd` e input de mira → esferas e
poderes → bots → `/finish`. Total aproximado: 3 a 4 semanas de uma pessoa, sem contar o cliente.
