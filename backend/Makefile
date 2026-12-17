.PHONY: up down logs test test-unit migrate build clean e2e

# Sobe api + postgres (aplica migrações no start).
up:
	docker compose up --build -d

# Derruba os serviços (mantém o volume de dados).
down:
	docker compose down

logs:
	docker compose logs -f api

# Roda unitários + integração dentro do container, contra o Postgres do compose.
test:
	docker compose run --rm test

# Roda apenas os testes unitários do matchmaking (sem Postgres).
test-unit:
	go test ./internal/matchmaking/...

# Builda a imagem da API.
build:
	docker compose build api

# Fluxo de ponta a ponta com curl (requer a API no ar, HTTP_PORT padrão 8081).
e2e:
	./scripts/e2e.sh

clean:
	docker compose down -v
