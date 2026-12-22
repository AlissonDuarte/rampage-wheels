#!/usr/bin/env bash
# Requer a API com AUTH_GUEST_ENABLED=true (só em ambiente de teste).
# E2E do servidor de partida (Godot headless) com curl: API com MATCH_SERVER_BIN ligado.
# 1) duas contas entram no solo; o matchmaking completa com bots (MATCH_TIMEOUT curto);
# 2) lê server_addr e server_token do status pareado;
# 3) faz o handshake WebSocket direto no processo da partida e confere o "welcome";
# 4) confere que um token inválido é recusado.
# Requer: curl, python3, e o servidor de partida no ar (docker-compose.match.yml).
# Porta da API: BASE_URL (padrão http://localhost:8081). O processo da partida escuta
# no próprio host na porta que vem em server_addr (9100-9105), publicada só em 127.0.0.1.
set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:8081}"
WS_HOST="${WS_HOST:-127.0.0.1}"
RUN_ID="$(date +%s)-$$"

jget() {
  python3 -c 'import sys, json
d = json.load(sys.stdin)
for k in sys.argv[1:]:
    if isinstance(d, dict):
        d = d.get(k)
    else:
        d = None
        break
print("" if d is None else (d if isinstance(d, str) else json.dumps(d)))' "$@"
}

req() {
  local method="$1" path="$2" token="${3:-}" body="${4:-}"
  local args=(-sS -X "$method" "$BASE_URL$path" -H 'Content-Type: application/json')
  if [ -n "$token" ]; then args+=(-H "Authorization: Bearer $token"); fi
  if [ -n "$body" ]; then args+=(-d "$body"); fi
  curl "${args[@]}"
}

guest() {
  req POST /v1/auth/guest "" "{\"device_id\":\"${RUN_ID}-$1\"}"
}

echo "== API no ar =="
curl -fsS "$BASE_URL/readyz" >/dev/null && echo "readyz ok"

echo "== DUAS CONTAS NO SOLO =="
A=$(guest solo-a)
B=$(guest solo-b)
A_TOKEN=$(echo "$A" | jget tokens access_token)
B_TOKEN=$(echo "$B" | jget tokens access_token)
req POST /v1/matchmaking/join "$A_TOKEN" '{"mode":"solo"}' >/dev/null
req POST /v1/matchmaking/join "$B_TOKEN" '{"mode":"solo"}' >/dev/null

echo "== ESPERANDO PAREAMENTO (bots completam após MATCH_TIMEOUT) =="
STATUS=""
for i in $(seq 1 60); do
  STATUS=$(req GET /v1/matchmaking/status "$A_TOKEN")
  if [ "$(echo "$STATUS" | jget status)" = "matched" ]; then break; fi
  sleep 1
done
if [ "$(echo "$STATUS" | jget status)" != "matched" ]; then
  echo "FALHA: não pareou em 60 s: $STATUS"; exit 1
fi
MATCH_ID=$(echo "$STATUS" | jget match id)
SERVER_ADDR=$(echo "$STATUS" | jget match server_addr)
TOKEN_SRV=$(echo "$STATUS" | jget match server_token)
echo "partida=$MATCH_ID server_addr=$SERVER_ADDR"

if [ -z "$SERVER_ADDR" ]; then
  echo "AVISO: server_addr vazio (alocador falhou ou desligado): a partida caiu no relay."
  exit 2
fi
PORT="${SERVER_ADDR##*/}"
echo "porta do servidor de partida: $PORT"

ws_handshake() {
  # $1 = token. Devolve as primeiras linhas da resposta (status HTTP + frames).
  curl -sS -N --http1.1 -i -m 5 \
    -H 'Connection: Upgrade' -H 'Upgrade: websocket' \
    -H 'Sec-WebSocket-Version: 13' -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' \
    "http://$WS_HOST:$PORT/?match_id=$MATCH_ID&token=$1&modelo=0" 2>/dev/null || true
}

echo "== HANDSHAKE COM O TOKEN DO ASSENTO =="
RESP=$(ws_handshake "$TOKEN_SRV")
if echo "$RESP" | head -1 | grep -q " 101 "; then
  echo "101 Switching Protocols"
else
  echo "FALHA: handshake sem 101: $(echo "$RESP" | head -1)"; exit 1
fi
if echo "$RESP" | grep -aq '"type":"welcome"'; then
  echo "welcome recebido: $(echo "$RESP" | grep -ao '"type":"welcome"[^}]*' | head -1 | cut -c1-160)"
else
  echo "FALHA: welcome não apareceu"; exit 1
fi

echo "== RECONEXÃO: a conexão anterior já fechou; o mesmo token volta ao mesmo carro =="
sleep 1
RE=$(ws_handshake "$TOKEN_SRV")
if echo "$RE" | grep -aq '"type":"welcome"'; then
  echo "reconectou (welcome de novo)"
else
  echo "FALHA: reconexão com o mesmo token sem welcome"; exit 1
fi

echo "== TOKEN INVÁLIDO DEVE SER RECUSADO =="
# O servidor responde 101 e depois fecha com 4401 (SERVIDOR_PARTIDA.md, seção 9.2).
# O que importa: nenhum welcome para um token que não é de assento.
BAD=$(ws_handshake "token-invalido-$RUN_ID")
if echo "$BAD" | grep -aq '"type":"welcome"'; then
  echo "FALHA: token inválido recebeu welcome"; exit 1
fi
if printf '%s' "$BAD" | od -An -tx1 | tr -d ' \n' | grep -q '88021131'; then
  echo "fechado com 4401 (token inválido)"
else
  echo "sem welcome; sem quadro de fechamento 4401 visível (código: $(echo "$BAD" | head -1 | tr -d '\r'))"
fi

echo "OK: e2e do servidor de partida passou (partida $MATCH_ID, porta $PORT)"
