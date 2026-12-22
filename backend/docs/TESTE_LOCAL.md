# Backend local para testar salas (sem VPS)

Nesta máquina **não há Docker nem WSL** (`docker` não existe no PATH; `wsl --list` pede instalação). Há duas formas:

## A. Com Docker (se o seu computador tiver)

```bash
cd backend
cp .env.example .env     # defina JWT_SECRET; para testes locais: AUTH_GUEST_ENABLED=true, MATCH_TIMEOUT=2s
docker compose up --build -d
curl http://127.0.0.1:8081/healthz
```

Para os testes automáticos: `docker compose run --rm test`.

## B. Sem Docker: Postgres portátil + `go run` (Windows, testado)

Precisa do Go (1.27) e de `curl`/`tar` (Git Bash serve). Tudo numa pasta de trabalho `PG` fora do repositório.

```bash
PG=/c/caminho/para/pg && mkdir -p $PG/dl && cd $PG/dl
U=https://repo1.maven.org/maven2/io/zonky/test/postgres/embedded-postgres-binaries-windows-amd64/16.4.0/embedded-postgres-binaries-windows-amd64-16.4.0.jar
curl -fsSL -o pg.jar $U && echo "$(curl -fsSL $U.sha1)  pg.jar" | sha1sum -c -
unzip -q pg.jar && mkdir -p $PG/bin && tar -xf postgres-windows-x86_64.txz -C $PG/bin
$PG/bin/bin/initdb.exe -D $PG/data -U rampage -A trust -E UTF8 --no-locale
$PG/bin/bin/pg_ctl.exe -D $PG/data -o "-p 55433 -c listen_addresses=127.0.0.1" -l $PG/pg.log start
# criar o banco (uma vez):
$PG/bin/bin/createdb.exe -h 127.0.0.1 -p 55433 -U rampage rampage_dev   # se não houver createdb, use o psql do pacote
```

Subir a API (a migração roda sozinha no start), com a porta que o cliente espera:

```bash
cd backend
DATABASE_URL="postgres://rampage@127.0.0.1:55433/rampage_dev?sslmode=disable" \
JWT_SECRET=dev-local-secret MATCH_SERVER_TOKEN=dev-service-token \
HTTP_ADDR=127.0.0.1:8081 AUTH_GUEST_ENABLED=true MATCH_TIMEOUT=2s FILL_WITH_BOTS=true \
RATE_LIMIT_RPS=1000 RATE_LIMIT_BURST=1000 go run ./cmd/api
```

- Sem `MATCH_SERVER_BIN`/`MATCH_SERVER_PROJECT` o servidor de partida fica desligado: a partida usa o relay
  e o `server_addr` é o stub. É o suficiente para testar salas.
- `AUTH_GUEST_ENABLED=true` libera o login de convidado (cada aparelho/instância do jogo cria uma conta
  nova); sem ele, use `/v1/auth/register` (`{"username","password"(8+),"device_id"}`).
- No cliente, aponte o endereço para `http://127.0.0.1:8081` (o jogo guarda isso em `usar_url`).
- Parar: `$PG/bin/bin/pg_ctl.exe -D $PG/data stop`.

## Testes automáticos

```bash
cd backend
go vet ./... && go test ./...                       # unitários; os de integração são PULADOS sem banco
TEST_DATABASE_URL="postgres://rampage@127.0.0.1:55433/rampage_test?sslmode=disable" go test -p 1 ./...
```

Os testes de integração (`test/integration`, incluindo todas as salas) **precisam de Postgres**: o
`TEST_DATABASE_URL` aponta para um servidor onde o usuário possa **apagar e recriar o banco `rampage_test`**
(ele faz isso a cada execução). Não aponte para um banco com dados. Dois agentes ou terminais rodando no
mesmo servidor e banco se atrapalham: use uma porta/instância própria. Use `-p 1` para os pacotes não
rodarem juntos.

## Fluxo rápido de sala com curl (dois jogadores)

```bash
A=$(curl -s -X POST localhost:8081/v1/auth/guest -H 'Content-Type: application/json' -d '{"device_id":"a"}' | jq -r .tokens.access_token)
B=$(curl -s -X POST localhost:8081/v1/auth/guest -H 'Content-Type: application/json' -d '{"device_id":"b"}' | jq -r .tokens.access_token)
CODE=$(curl -s -X POST localhost:8081/v1/rooms -H "Authorization: Bearer $A" -H 'Content-Type: application/json' \
  -d '{"mode":"solo","fill_bots":true,"bot_difficulty":"hard","min_cars":3}' | jq -r .code)
curl -s -X POST localhost:8081/v1/rooms/join -H "Authorization: Bearer $B" -H 'Content-Type: application/json' -d "{\"code\":\"$CODE\"}"
curl -s -X POST localhost:8081/v1/rooms/$CODE/start -H "Authorization: Bearer $A"
```
