# API — Rampage Wheels Backend

Base: `http://<host>:8081`. Todas as rotas sob `/v1` (exceto health) exigem
`Authorization: Bearer <access_token>`, obtido em `/v1/auth/register` ou `/v1/auth/login`.

Respostas de erro seguem `{"error": "<mensagem>"}`.

## Autenticação

| Método | Rota | Corpo | Resposta |
| --- | --- | --- | --- |
| POST | `/v1/auth/register` | `{"username":"...","password":"...","device_id":"..."}` | `201` `Session` |
| POST | `/v1/auth/login` | igual ao register | `200` `Session` (user, profile, tokens) |
| POST | `/v1/auth/guest` | `{"device_id":"..."}` | `403`, salvo com `AUTH_GUEST_ENABLED=true` (só testes) |
| POST | `/v1/auth/apple` | `{"identity_token":"...","nonce":"...","device_id":"..."}` | `501` (não implementado) ou `Session` |
| POST | `/v1/auth/refresh` | `{"refresh_token":"..."}` | `TokenPair` (rotaciona) |
| POST | `/v1/auth/logout` | `{"refresh_token":"..."}` | `204` (revoga) |

Usuário e senha é provisório (sairá com Google/Apple). `username`: 3 a 20 letras, números ou
`_`, sem diferenciar maiúsculas; vira o apelido inicial. Senha: 8 a 72 bytes, guardada só
como hash bcrypt. Erros: `400` formato, `401` usuário ou senha errados, `403` banido, `409`
usuário (ou apelido) em uso, `429` mais de 10 tentativas seguidas por IP (libera 1 a cada 5 s).
Não há recuperação de senha. Quem não tem conta joga só localmente contra bots, sem o
backend, e por isso não recebe nada. Com convidado desativado, o refresh de sessão de
convidado dá `401`.

**Só online com conta dá recompensa.** Fila, salas, party e os WebSockets (`/v1/ws`,
`/v1/match/ws`) recusam token de convidado com `403` e
`{"error":"Entre ou crie uma conta para jogar online.","code":"conta_necessaria"}`
(o WebSocket responde `403` antes do upgrade). O cliente usa esse `code` para abrir a
tela de entrar/criar conta. Pontos, moedas, XP, troféus e missões só saem de partidas
online (fila e salas) encerradas pelo servidor de partida; a partida local contra bots
não existe no servidor e nunca recebe nada.

`Session`:
```json
{
  "user": {"id":"...","provider":"guest","created_at":"..."},
  "profile": {"nickname":"Piloto-...","level":1,"xp":0,"avatar":"","country":""},
  "tokens": {"access_token":"...","refresh_token":"...","token_type":"Bearer","expires_in":900},
  "is_new": true
}
```

## Perfil / Stats / Carteira / Garagem

| Método | Rota | Corpo | Resposta |
| --- | --- | --- | --- |
| GET | `/v1/profile` | — | `Profile` + agregados do perfil (abaixo) |
| PATCH | `/v1/profile` | `{"nickname"?,"avatar"?,"country"?}` | `Profile` |
| GET | `/v1/profile/history` | `?limit=20` (1-50) `&offset=0` | `{"matches":[...],"limit","offset"}` |
| POST | `/v1/profile/avatar` | `{"avatar":"piloto_2"}` | `Profile` |
| GET | `/v1/stats` | — | `PlayerStats` |
| GET | `/v1/wallet` | — | `{"wallets":[{"currency","balance"}]}` |
| GET | `/v1/cars` | — | `{"cars":[Car]}` (catálogo) |
| GET | `/v1/garage` | — | `{"garage":[{car_id,name,stats,unlocked,equipped}]}` |
| POST | `/v1/garage/equip` | `{"car_id":"buggy"}` | `{"equipped":"buggy"}` |

### Perfil (`GET /v1/profile`)

Só do próprio jogador (token). Os campos de `Profile` (`user_id`, `nickname`, `level`, `xp`, `avatar`,
`country`, `created_at`) continuam iguais; vêm junto os agregados, calculados só das partidas **online**
encerradas (fila e salas; partida local não existe no servidor):

```json
{"nickname":"Piloto_X","level":42,"xp":41250,"avatar":"piloto_2","xp_in_level":250,"xp_per_level":1000,
 "avatar_border":"sucata",
 "rank":{"has_elo":true,"trophies":30,"tier":"sucata","name":"Sucata","division":1},
 "totals":{"matches":4,"wins":2,"losses":2,"win_rate":0.5,"kills":14,"deaths":18,"kd":0.78,"damage":1200,
   "damage_healed":0,"orbs":4,"distance_m":3600,"best_win_streak":1},
 "averages":{"damage":300,"damage_healed":0,"orbs":1,"distance_m":900,"kills":3.5},
 "top_cars":[{"model":2,"skin":"tanuki","matches":2,"wins":1,"mastery":1,"mastery_name":"I","next_mastery_at":10}],
 "radar":[{"id":"damage","grade":"D","value":300}],
 "recent":["loss","win","loss","win"]}
```

- **Elo e borda:** `has_elo` só é verdadeiro depois de uma partida **ranqueada** (fila, 3 ou mais humanos).
  Sem ela, `rank.tier/name/division` são `null` e `avatar_border` é `"none"` ("SEM ELO"). Com elo, a borda
  é o id do tier (`sucata`... `rei_da_poeira`), os mesmos de `GET /v1/rank`. A borda nunca vem do cliente.
- **Sem partidas:** `win_rate`, `averages` e as notas do radar são `null` (a tela mostra "—"); `kd` é `null`
  sem mortes; `top_cars` e `recent` são `[]`.
- **Maestria** (por modelo de carro, em partidas online): I a partir de 1 partida, II 10, III 30, IV 75, V 150.
  `next_mastery_at` é o total de partidas do próximo nível (`null` no V). Fica numa tabela no servidor
  (`internal/profile`). Só entram partidas em que o servidor de partida informou o `car_model`.
- **`top_cars`:** até 3 modelos mais usados (desempate: uso mais recente); `model` é o índice do modelo do
  cliente (`carro.modelo`, 0 a 63) e `skin` a skin da partida mais recente com esse modelo (pode ser `null`).
- **Radar** (ordem fixa: `damage`, `orbs`, `distance`, `heal`, `kills`, `wins`): nota `S`, `A`, `B`, `C`, `D` ou
  `E` pela **média por partida** (vitórias: % de vitórias) contra limiares fixos, não ranking entre jogadores.
  Limiares iniciais (mínimo para S / A / B / C / D, abaixo de D é E), ajustáveis em `internal/profile`:

| Eixo | S | A | B | C | D |
| --- | --- | --- | --- | --- | --- |
| `damage` (dano causado) | 4000 | 2500 | 1500 | 800 | 300 |
| `orbs` (esferas) | 9 | 6 | 4 | 2 | 1 |
| `distance` (metros) | 4500 | 3000 | 2000 | 1200 | 500 |
| `heal` (cura) | 1500 | 800 | 400 | 150 | 50 |
| `kills` (abates) | 7 | 5 | 3,5 | 2 | 1 |
| `wins` (% de vitórias) | 65 | 50 | 35 | 20 | 10 |

`GET /v1/profile/history`: partidas online encerradas, mais recentes primeiro. Cada item: `match_id`,
`finished_at`, `mode`, `arena`, `room` (true se foi sala), `result` (`win`/`loss`), `placement`, `kills`,
`deaths`, `damage`, `damage_healed`, `orbs`, `distance_m`, `points`, `car_model`, `skin` (podem ser `null`) e
`trophy_delta` (`null` quando a partida não valeu troféus; sala nunca vale). `limit` fora de 1 a 50 ou
`offset` inválido: `400`.

`POST /v1/profile/avatar`: `avatar` é o id de um piloto do jogo (minúsculas, números e `_`, até 32); outro
formato ou campo extra dá `400` e devolve o `Profile`. O backend não guarda a lista de pilotos: quem
define os ids é o cliente. O encerramento da partida aceita, por assento, `car_model` (0 a 63) e `skin`
(`[A-Za-z0-9_.-]`, até 40) opcionais; valores inválidos dão `400`.

`PlayerStats`:
```json
{"user_id":"...","matches":0,"wins":0,"kills":0,"deaths":0,"damage":0,
 "time_per_car":{"buggy":0},"time_per_role":{"driver":0,"gunner":0}}
```

## Rank

`GET /v1/rank` (token do jogador). Os troféus são o saldo `trophies` da carteira.

```json
{"trophies":750,"tier":"cromo","name":"Cromo","division":2,"floor":700,"next_at":800,
 "tiers":[{"id":"sucata","name":"Sucata","min":0,"divisions":3}]}
```

| Tier (`id`) | Troféus | Divisões |
| --- | --- | --- |
| `sucata` | 0-299 | I a III |
| `ferrugem` | 300-599 | I a III |
| `cromo` | 600-899 | I a III |
| `turbo` | 900-1199 | I a III |
| `nitro` | 1200-1499 | I a III |
| `inferno` | 1500-1799 | I a III |
| `lenda` | 1800-2199 | sem (`division` 0) |
| `rei_da_poeira` | 2200+ | sem (`division` 0) |

Cada divisão tem 100 troféus e a III é a mais alta. `floor` e `next_at` são os limites da
divisão atual (ou do tier, sem divisão); `next_at` é `null` no último.

Só há ganho ou perda de troféus com pelo menos **3 carros com humano**, e nunca em partida de sala personalizada (dois humanos no mesmo\ncarro contam 1). A partida informa isso em `ranked` (bool), em `GET /v1/matches`,\n`GET /v1/matches/{id}` e no `match` do status do matchmaking. Nas partidas `ranked` o alocador\nmanda `nivel_bots: "ultra"` ao servidor de partida. Moedas, XP e missões valem sempre.\n\nNo `/finish`, por colocação: 1º +30, 2º +15, 3º +5, 4º -10, 5º -20 (empate divide colocação
e valor; no duo os dois recebem o mesmo; partidas com bots contam, bots não recebem). Com
menos de 300 troféus não se perde nada; a partir de 300 a perda é cheia, mesmo que leve
abaixo de 300. Nunca abaixo de 0. O ledger grava o valor aplicado (negativo na perda).

## Diárias (login e missões)

Exigem o token do jogador. O dia vira à meia-noite de Brasília (UTC-3).

| Método | Rota | Resposta |
| --- | --- | --- |
| GET | `/v1/daily` | estado de hoje (abaixo) |
| POST | `/v1/daily/login/claim` | resgate |
| POST | `/v1/daily/missions/{id}/claim` | resgate |

```json
{"date":"2026-12-22","resets_at":"2026-12-23T00:00:00-03:00",
 "login":{"day":1,"claimed":false,"rewards":[{"day":1,"currency":"coins","amount":50}]},
 "missions":[{"id":"play","title":"Jogue 2 partidas","progress":0,"target":2,
   "reward":{"currency":"coins","amount":100},"claimed":false}]}
```

| Dia do login | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Recompensa | 50 coins | 75 coins | 100 coins | 150 coins | 200 coins | 250 coins | 5 gems |

A sequência avança com resgates em dias seguidos; depois do 7, ou se faltar um dia, volta a 1.

| Missão | Título | Meta | Recompensa |
| --- | --- | --- | --- |
| `play` | Jogue 2 partidas | 2 | 100 coins |
| `kills` | Faça 5 abates | 5 | 150 coins |
| `orbs` | Colete 5 esferas | 5 | 100 coins |

O progresso sobe no `/finish` (junto com o resto, uma única vez), no dia em que a partida
terminou, só para humanos e com os números do próprio assento (no duo não soma a dupla).
Partida sem `/finish` não conta. `progress` nunca passa de `target`. Missão não resgatada
até a virada do dia se perde.

Resgate: `200 {"currency":"coins","amount":50,"wallets":[...]}` (`wallets` igual ao de
`GET /v1/wallet`, que agora inclui `gems`). `409` se já resgatado ou missão incompleta;
`404` missão desconhecida.

## Amigos

| Método | Rota | Corpo |
| --- | --- | --- |
| GET | `/v1/friends` | — |
| GET | `/v1/friends/requests` | — (entrada, pendentes) |
| POST | `/v1/friends/requests` | `{"user_id":"..."}` ou `{"nickname":"..."}` |
| POST | `/v1/friends/requests/{id}/accept` | — |
| POST | `/v1/friends/requests/{id}/reject` | — |
| DELETE | `/v1/friends/{id}` | — |

## Party (duo fechado)

| Método | Rota | Corpo | Resposta |
| --- | --- | --- | --- |
| POST | `/v1/party` | — | `Party` (com `code`) |
| POST | `/v1/party/join` | `{"code":"ABC123"}` | `Party` |
| POST | `/v1/party/leave` | — | `{"status":"left"}` |
| POST | `/v1/party/ready` | `{"ready":true}` | `{"ready":true}` |
| GET | `/v1/party` | — | `{"party":Party,"members":[PartyMember]}` |

Apenas o **líder** inicia o duo. Party suporta exatamente 2 jogadores
(`max_size=2`).

## Matchmaking

| Método | Rota | Corpo | Resposta |
| --- | --- | --- | --- |
| POST | `/v1/matchmaking/join` | `{"mode":"solo"\|"duo","party_id"?,"role"?,"arena"?}` | `Ticket` (`201`) |
| POST | `/v1/matchmaking/cancel` | — | `{"status":"cancelled"}` |
| GET | `/v1/matchmaking/status` | — | status + `match` quando `matched` |

`arena` (opcional) é a preferência do jogador: `deserto` (padrão, a Arena 1) ou `neo_shangai` (Arena 2).
Cada arena tem a sua fila e só joga junto quem pediu a mesma. Sem o campo vale `deserto`, então cliente
antigo segue igual. O `Ticket` e o `match` devolvem `arena`. Valor desconhecido dá `400` ("Arena inválida.
Use deserto ou neo_shangai."); arena fora de `ROOM_ARENAS` dá `400` ("Esta arena não está disponível na
fila agora."). A fila da `neo_shangai` fecha partida com `NEO_SHANGAI_MATCH_SIZE` carros (padrão 8, de 6 a
10); a do `deserto` com `MATCH_SIZE`.

`join` em `duo`:
- com `party_id` (líder): entra a party inteira como um carro (2 jogadores).
- sem `party_id`: entra sozinho e é pareado com outro solitário de duo.

`status`:
```json
{"status":"idle"}
{"status":"queued","ticket_id":"...","mode":"solo"}
{"status":"matched","ticket_id":"...","mode":"duo","match":{
    "id":"...","mode":"duo","arena":"deserto","status":"ready","match_size":5,
    "server_addr":"ws://match.local:9100","server_token":"...",
    "participants":[{"user_id":"...","car_index":0,"role":"driver","is_bot":false}, ...]}}
```

O `server_addr` + `server_token` são o **handoff** para o servidor de partida.
O `server_token` é **por assento** (cada jogador recebe só o seu, no
`room_ready` e no `status`). O `server_addr` pode ser:

- o stub `MATCH_SERVER_ADDR` (servidor de partida desligado, o padrão);
- `wss://.../match/<porta>` (ligado): só é entregue depois que o processo fica
  pronto, então `status` continua `queued` por alguns segundos a mais;
- ausente ou vazio (ligado, mas falhou ou sem porta livre).

No primeiro e no último caso o jogo usa o relay (`/v1/match/ws`).

## Salas personalizadas (código de convite)

Todas as rotas exigem `Authorization: Bearer <access_token>`. Erros: `{"error":"<mensagem em português>"}`.

O dono escolhe **só** estas cinco opções. Fim da partida, duração, pontuação, pesos, tetos e
recompensas são fixos do servidor; **qualquer outro campo no corpo dá `400`** (`Campo não
permitido: ...`). A partida de sala **nunca vale troféus** (`ranked:false`, `custom:true`).

| Método | Rota | Corpo | Resposta |
| --- | --- | --- | --- |
| POST | `/v1/rooms` | `{mode?, arena?, fill_bots?, bot_difficulty?, min_cars}` | `201 {"code","room"}` |
| POST | `/v1/rooms/join` | `{"code":"ABC234"}` | `200 {"room"}` |
| GET | `/v1/rooms/current` | — | `200 {"room"}` da sala de lobby em que você está, ou `404` |
| GET | `/v1/rooms/{code}` | — | `Room` (só para quem está na sala; senão `404`) |
| POST | `/v1/rooms/{code}/leave` | — | `200 {"status":"left","closed":bool}` |
| POST | `/v1/rooms/{code}/start` | — (só o dono) | `200 {"code","state":"started","match"}` |

Opções (padrão entre parênteses): `mode` `solo` ou `duo` (solo); `arena` da lista fixa do servidor
(`ROOM_ARENAS`: `deserto` e `neo_shangai`; sem o campo vale `deserto`; outro valor dá `400`; o id antigo
`parque_do_deserto` ainda é aceito e volta como `deserto`); `fill_bots` bool (false); `bot_difficulty` `easy`,
`normal` ou `hard` (normal; só vale com `fill_bots`); `min_cars` depende da arena: no `deserto` de 2 até
`MATCH_SIZE` (sem o campo vale 2); na `neo_shangai` de 6 a 10 (sem o campo vale 6). Fora do intervalo dá `400`.
`max_cars` da sala é o teto da arena (`MATCH_SIZE` no deserto, 10 na neo_shangai; no duo são 2 jogadores por carro).

`Room`:

```json
{"code":"K7M2QX","host_id":"...","mode":"duo","arena":"deserto","fill_bots":true,
 "bot_difficulty":"hard","min_cars":3,"max_cars":5,"state":"lobby","expires_at":"...",
 "players":[{"id":"...","name":"Piloto-1","car":0,"role":"driver"},{"id":"...","name":"Piloto-2","car":0,"role":"gunner"}],
 "match":{...}}
```

- `players` vem na **ordem de entrada**. `car` e `role` mostram onde cada um ficaria: no solo, um carro
  por jogador (motorista); no duo, as duplas saem pela ordem de entrada (o primeiro é o motorista).
- `state`: `lobby`, `starting` (criando a partida; ninguém entra nem sai) ou `started`. `match` só vem
  em `started`, no mesmo formato do `match` do status da fila: `id`, `participants`, `server_addr` e o
  `server_token` **do próprio jogador**, mais `arena`, `bot_difficulty`, `ranked` e `custom`. Com o
  servidor de partida ligado, o `match.status` fica `waiting` por alguns segundos e `server_addr` vem
  vazio até o servidor ficar pronto: continue consultando o `GET`. Sem servidor, `server_addr` é o
  stub e o jogo usa o relay (`/v1/match/ws`). Os eventos WebSocket (`matched`, `room_ready`,
  `started`) também chegam, como na fila.
- **Código**: 6 caracteres de `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (sem `0 O 1 I L`), sorteio seguro e
  único. Aceita minúsculas, espaços e hífens ao entrar.
- **Início**: total de carros = `max(min_cars, carros com gente)`, no máximo `max_cars`. Com
  `fill_bots`, os assentos que faltam viram bots; sem bots, só inicia com jogadores suficientes
  (`422 Precisa de mais jogadores...`); no duo sem bots o número de jogadores precisa ser par.
  Limite de jogadores: solo `max_cars`; duo `2 x max_cars` (`409` sala cheia).
- **Expiração**: o lobby vence 30 minutos (`ROOM_LOBBY_TTL`) depois da criação ou da última entrada ou
  saída. Sala vencida vira `404`. Salas iniciadas são apagadas depois de 2 horas.
- **Dono sai**: o próximo jogador (por ordem de entrada) vira dono. Sala vazia fecha (`closed:true`).
  Depois de iniciada, `leave` dá `409`.
- Cada jogador fica em **uma** sala de lobby: criar ou entrar em outra tira da anterior; entrar na
  fila (`/matchmaking/join`) tira de qualquer sala; com ticket na fila não se cria nem se entra
  em sala (`409`).
- **Limite de tentativas** no `join`: por jogador 12/min (rajada de 8) e por IP 30/min (rajada de 20);
  acima disso `429` com `Retry-After`.

| Status | Quando |
| --- | --- |
| `400` | campo fora das cinco opções, valor inválido, corpo inválido |
| `403` | iniciar sem ser o dono |
| `404` | código inválido, vencido, sala fechada, ou sala de que você não faz parte |
| `409` | sala cheia, já iniciada, você já está em outra sala ou na fila |
| `422` | faltam jogadores para iniciar (sem bots) |
| `429` | tentativas demais de entrar |

A partida criada passa pelo mesmo caminho da fila (tokens por assento, relay ou servidor de partida,
`/finish`, moedas e XP). O servidor de partida recebe `arena` (`deserto` ou `neo_shangai`, sempre presente) e `nivel_bots` (`easy` -> `facil`,
`normal` -> `medio`, `hard` -> `dificil`) na configuração.

## Partidas (histórico)

| Método | Rota | Resposta |
| --- | --- | --- |
| GET | `/v1/matches?limit=20` | `{"matches":[Match]}` |
| GET | `/v1/matches/{id}` | `Match` |

## Health

| Método | Rota | Resposta |
| --- | --- | --- |
| GET | `/healthz` | `{"status":"ok"}` |
| GET | `/readyz` | `{"status":"ready"}` ou `503` |

## WebSocket

Conexão: `GET /v1/ws?token=<access_token>`.

Eventos **servidor → cliente** (`{"type":"...","data":{...}}`):

| Tipo | `data` | Quando |
| --- | --- | --- |
| `queue_joined` | `{ticket_id, mode, arena}` | entrou na fila |
| `matched` | `{match_id, car_index, role, mode, arena}` | pareado em uma partida |
| `role_choice` | `{match_id, user_id, role}` | alguém escolheu papel (duo) |
| `room_ready` | `{match_id, server_addr, server_token, arena}` | sala pronta (handoff stub) |
| `started` | `{match_id, arena}` | partida iniciada (stub) |
| `queue_cancelled` | `{}` | saiu da fila |
| `error` | `{message}` | erro de mensagem |

Mensagens **cliente → servidor**:

| Tipo | `data` | Efeito |
| --- | --- | --- |
| `choose_role` | `{match_id, role:"driver"\|"gunner"}` | troca de papel no carro (duo); responde `error` com o servidor de partida ligado |
| `heartbeat` | `{}` | mantém a conexão viva |

O transporte faz ping/pong a cada 30s; conexões mortas são fechadas e tickets
que não batem coração expiram após `MATCH_TIMEOUT`.

## Partida (fase 1)

WebSocket de partida: o backend repassa o estado opaco entre os participantes
humanos de uma partida (relay), sem interpretá-lo — não há autoridade nesta fase.

Conexão: `GET /v1/match/ws?match_id=<id>&token=<access_token>`.

- `401` token ausente/inválido; `400` sem `match_id`; `404` partida inexistente.
- `403` se a partida não está aberta (`ready`/`in_progress`) ou se o usuário não
  é participante humano dela.
- Um humano (assento) por conexão. Reconectar com o mesmo usuário fecha a
  conexão anterior.

Mensagens **cliente → servidor** (`{"type":"...","data":{...}}`):

| Tipo | `data` | Efeito |
| --- | --- | --- |
| `state` | objeto JSON, até 512 bytes; opaco, exceto o campo `skin` (ver abaixo) | repassado aos demais conectados |
| `ping` | `{"t":<ms>}` | responde `pong` com o mesmo `t` |

Validação do `state` (`internal/matchrelay/relay.go`, `NormalizeState`):

- `data` precisa ser um objeto JSON; array, string, `null` ou lixo são descartados.
- `skin` (string opcional): precisa casar com `^[a-z0-9_]{1,32}$`. Se vier com tipo ou
  formato errado, o relay troca por `"padrao"`. Se faltar, a mensagem passa intacta e
  quem recebe usa `padrao`. O relay **não** conhece o catálogo de skins por modelo: skin
  de formato válido mas desconhecida é tratada pelo cliente (cai em `padrao`).
- Os demais campos (`p`, `q`, `v`, `t`, `m`...) continuam opacos para o relay.

A taxa é limitada a 30 msg/s por conexão (rajadas curtas são toleradas). Acima
disso a mensagem é descartada; excesso sustentado derruba a conexão.

Eventos **servidor → cliente**:

| Tipo | `data` | Quando |
| --- | --- | --- |
| `welcome` | `{car, role, peers:[{car, role, bot}]}` | ao conectar |
| `peer_joined` | `{car, role}` | outro humano conectou |
| `peer_left` | `{car, role}` | outro humano saiu |
| `state` | `{car, seq, d}` | estado repassado de outro carro |
| `pong` | `{t}` | resposta ao `ping` |

- `welcome.peers` lista os bots (`bot:true`) e os humanos já conectados. Nesta
  fase os bots **não são simulados**; apenas aparecem na lista.
- `state` repassado traz `car` = carro do remetente, `seq` = contador por partida
  e `d` = o `data` original (opaco). O remetente não recebe o próprio estado.
- Quando o último humano sai, a sala é liberada em memória.

## Encerramento pelo servidor de partida

`POST /v1/service/matches/{id}/finish` exige `Authorization: Bearer <MATCH_SERVER_TOKEN>`,
separado do token do jogador. Nunca inclua essa credencial no cliente; o Nginx
bloqueia `/v1/service/` para a internet.

Só partidas criadas pela fila ou por sala existem aqui, e só participantes com conta
recebem estatísticas, XP, moedas e missões (participante convidado, de partida criada
antes da regra, fica apenas no registro da partida).

Envie exatamente um item para cada assento da partida, incluindo bots:

```json
{"participants":[{"car_index":0,"role":"driver","kills":2,"deaths":1,"distance_m":100,
  "damage_dealt":200,"damage_healed":0,"orbs_collected":1}]}
```

| Resposta | Quando |
| --- | --- |
| `200 {"already_finished":false}` | gravado (estatísticas e recompensas, tudo de uma vez) |
| `200 {"already_finished":true}` | reenvio: nada muda |
| `400` | item faltando, sobrando ou repetido; número negativo; número acima de 5x o teto de pontuação (`SCORE_CAP_*`) |
| `401` / `503` | token errado / `MATCH_SERVER_TOKEN` vazio |
| `409` | partida cancelada ou ainda não pronta |

Colocação pelo **saldo** da partida (+2 por abate, -1 por morte; `SCORE_KILL_POINTS`
e `SCORE_DEATH_POINTS`): maior saldo fica em 1º. Empate: menos mortes, depois mais dano
causado; empate total divide a colocação. No duo, os dois ocupantes somam e recebem a
mesma colocação. A partida acaba quando alguém chega a `MATCH_TARGET_SCORE` (20) ou em
`MATCH_DURATION` (12 min), o que vier primeiro: o backend não verifica o motivo do fim,
só a sanidade dos números. Os pontos de recompensa estão em `PONTOS.md`.

Com os tetos padrão, os limites são: `kills` e `deaths` 500, `distance_m` 100000,
`damage_dealt` e `damage_healed` 250000, `orbs_collected` 1000. O servidor de
partida atual (fase 2) ainda não chama esta rota.

Recompensas sugeridas: 1 ponto = 1 XP e 1 moeda; os troféus vêm da colocação (veja Rank)
(arredondado para baixo). Nível = 1 + XP total / 1000, divisão inteira. Bots não
recebem nada. Veja `PONTOS.md`.

## Telemetria mobile (R2)

`POST /v1/telemetry/upload-url` (JWT normal ou guest) gera uma URL pré-assinada `PUT`
(SigV4, assinando apenas o header `host`) para envio direto ao Cloudflare R2.

- **Request:** `{"bytes": 4096, "content_type": "application/x-ndjson", "version": "1.0.0", "platform": "android", "model": "SM-A546E", "match_id": "..."}`
  (`content_type` aceito: `application/x-ndjson`, `application/gzip`, `text/plain`).
- **200:** `{"upload_url": "...", "key": "...", "method": "PUT", "headers": {"Content-Type": "..."}, "expires_in_seconds": 300, "max_bytes": 2097152}`.
- **Erros:** `503 {"error":"telemetry_disabled"}` se o R2 não estiver configurado; `400` se `bytes` ou `content_type` forem inválidos; `429` no limite de taxa.
