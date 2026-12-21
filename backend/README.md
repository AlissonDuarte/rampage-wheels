# Rampage Wheels — Backend

Backend do jogo de carros de combate **Rampage Wheels** (Godot 4.6, PC e iPhone).
Escrito em **Go**, API **HTTP REST + WebSocket** e **PostgreSQL**, deploy com
**Docker Compose**. Na partida, o padrão é o relay (o backend repassa as
posições). Opcionalmente o backend sobe um servidor de partida Godot por partida
(desligado por padrão). Deploy e atualização: [`docs/DEPLOY.md`](docs/DEPLOY.md).

## Como subir

Pré-requisitos: Docker + Docker Compose (e `make`, opcional).

```bash
cp .env.example .env
# edite o .env e gere um JWT_SECRET:  openssl rand -hex 32
docker compose up --build -d
docker compose logs -f api
```

Isso sobe `postgres` (com volume e healthcheck) e `api`. As **migrações rodam
automaticamente no start** da API (golang-migrate, embutidas no binário).

- API: `http://localhost:8081`
- Postgres: `localhost:5432`

### Atalhos (Makefile)

```bash
make up      # sobe tudo (build)
make down    # derruba (mantém o volume)
make logs    # logs da api
make test    # unitários + integração (container, contra o Postgres do compose)
make e2e     # fluxo ponta a ponta com curl
```

## Variáveis de ambiente

Todas em `.env.example`. Obrigatórias: `DATABASE_URL` (montada pelo compose) e
`JWT_SECRET` (nunca comitar). Principais de matchmaking:

| Variável | Padrão | Descrição |
| --- | --- | --- |
| `MATCH_SIZE` | `5` | Carros por partida (GDD: 5 duplas) |
| `MATCH_TIMEOUT` | `30s` | Tempo na fila antes de expirar / preencher com bots |
| `FILL_WITH_BOTS` | `false` | Preencher vagas com bots após o timeout |
| `MATCH_SERVER_ADDR` | `ws://match.local:9100` | Endereço do servidor de partida (stub) entregue ao cliente |

## Exemplos com curl

```bash
# Convidado (device id) -> access + refresh token
curl -s -X POST localhost:8081/v1/auth/guest -H 'Content-Type: application/json' \
  -d '{"device_id":"meu-device-1"}'

# Guarde o access_token e use nas demais rotas (Authorization: Bearer ...)

# Perfil / stats / garagem
curl -s localhost:8081/v1/profile -H "Authorization: Bearer $TOKEN"
curl -s localhost:8081/v1/stats   -H "Authorization: Bearer $TOKEN"
curl -s localhost:8081/v1/garage  -H "Authorization: Bearer $TOKEN"

# Entrar na fila solo
curl -s -X POST localhost:8081/v1/matchmaking/join \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"mode":"solo"}'

# Status da fila (retorna a partida + handoff quando "matched")
curl -s localhost:8081/v1/matchmaking/status -H "Authorization: Bearer $TOKEN"
```

## Estrutura

```
cmd/api                 entrypoint (wiring + graceful shutdown)
internal/config         carregamento de env
internal/domain         tipos de domínio
internal/auth           JWT (acesso/refresh) + extensão Sign in with Apple
internal/store          interface de persistência (+ pg: implementação PostgreSQL)
internal/matchmaking    engine de filas (puro/testável) + serviço (persistência/WS)
internal/httpapi        rotas, handlers, WebSocket hub, rate limit, CORS
migrations              migrações SQL versionadas (golang-migrate)
test/integration        testes de integração (rodam com TEST_DATABASE_URL)
docs/                   API.md e DADOS.md
```

## Documentação

- Endpoints e eventos WebSocket: [`docs/API.md`](docs/API.md)
- Modelo de dados (diagrama): [`docs/DADOS.md`](docs/DADOS.md)

## Decisões a confirmar com o dono

- **Tamanho da partida**: `MATCH_SIZE=5` (5 carros/duplas, conforme GDD). Ajustável por env.
- **Bots**: preenchimento desabilitado por padrão (`FILL_WITH_BOTS=false`). Ativar e usar `MATCH_TIMEOUT` para partidas mais rápidas em filas vazias.
- **Moedas/troféus**: carteiras criadas com saldo 0; não há economia de ganho/gasto (ledger pronto).
- **Equipar carro** desbloqueia automaticamente (não há fluxo de compra ainda).
- **Papéis (motorista/atirador)**: atribuídos por padrão na formação; trocáveis no lobby via WebSocket (`choose_role`); a troca em partida é do servidor de partida (fora do escopo).


O encerramento de partidas exige `MATCH_SERVER_TOKEN` distinto de `JWT_SECRET`; vazio mantém o endpoint desabilitado. Configure apenas no ambiente do servidor, nunca no cliente. Veja docs/API.md e docs/PONTOS.md. Sign in with Apple permanece pendente; avalie os requisitos da Apple antes de publicar no iOS. A partida acaba no saldo alvo (MATCH_TARGET_SCORE, 20 pontos: +2 por abate, -1 por morte) ou em MATCH_DURATION (12 min), o que vier primeiro; a simulação dessa regra depende do combate no servidor de partida (fase 3).
