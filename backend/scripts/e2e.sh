#!/usr/bin/env bash
# Requer a API com AUTH_GUEST_ENABLED=true (só em ambiente de teste).
# Fluxo de ponta a ponta com curl contra a API (padrão http://localhost:8081).
# Requer: curl e python3 (só para extrair campos do JSON).
set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:8081}"
RUN_ID="$(date +%s)-$$"

# jget: extrai um caminho de chaves de um JSON lido no stdin.
jget() {
  python3 -c 'import sys, json
d = json.load(sys.stdin)
for k in sys.argv[1:]:
    if isinstance(d, dict):
        d = d.get(k)
    elif isinstance(d, list):
        d = d[int(k)]
    else:
        d = None
        break
if d is None:
    print("")
elif isinstance(d, str):
    print(d)
else:
    print(json.dumps(d))' "$@"
}

req() {
  local method="$1" path="$2" token="${3:-}" body="${4:-}"
  local args=(-sS -X "$method" "$BASE_URL$path" -H 'Content-Type: application/json')
  if [ -n "$token" ]; then args+=(-H "Authorization: Bearer $token"); fi
  if [ -n "$body" ]; then args+=(-d "$body"); fi
  curl "${args[@]}"
}

guest() {
  local device="${RUN_ID}-$1"
  req POST /v1/auth/guest "" "{\"device_id\":\"$device\"}"
}

echo "== HEALTH =="
for i in $(seq 1 30); do
  if curl -fsS "$BASE_URL/readyz" >/dev/null 2>&1; then break; fi
  sleep 1
done
curl -fsS "$BASE_URL/readyz"; echo

echo
echo "== DUO FECHADO + DUO ALEATÓRIO =="
A=$(guest duo-leader)
B=$(guest duo-member)
C=$(guest duo-solo1)
D=$(guest duo-solo2)

A_TOKEN=$(echo "$A" | jget tokens access_token)
B_TOKEN=$(echo "$B" | jget tokens access_token)
C_TOKEN=$(echo "$C" | jget tokens access_token)
D_TOKEN=$(echo "$D" | jget tokens access_token)
A_ID=$(echo "$A" | jget user id)
B_ID=$(echo "$B" | jget user id)
C_ID=$(echo "$C" | jget user id)
D_ID=$(echo "$D" | jget user id)

echo "A(B)=$A_ID  B(M)=$B_ID  C(solo)=$C_ID  D(solo)=$D_ID"

PARTY=$(req POST /v1/party "$A_TOKEN")
PARTY_ID=$(echo "$PARTY" | jget id)
PARTY_CODE=$(echo "$PARTY" | jget code)
echo "party criada: id=$PARTY_ID code=$PARTY_CODE"

req POST /v1/party/join "$B_TOKEN" "{\"code\":\"$PARTY_CODE\"}" >/dev/null
echo "B entrou na party"

req POST /v1/matchmaking/join "$A_TOKEN" "{\"mode\":\"duo\",\"party_id\":\"$PARTY_ID\"}" >/dev/null
req POST /v1/matchmaking/join "$C_TOKEN" '{"mode":"duo"}' >/dev/null
req POST /v1/matchmaking/join "$D_TOKEN" '{"mode":"duo"}' >/dev/null
echo "A(party), C e D(solo) na fila duo"

for i in $(seq 1 50); do
  ST=$(req GET /v1/matchmaking/status "$A_TOKEN")
  STATUS=$(echo "$ST" | jget status)
  [ "$STATUS" = "matched" ] && break
  sleep 1
done
echo "status A: $STATUS"
MATCH=$(echo "$ST" | jget match)

echo "partida duo: server_addr=$(echo "$ST" | jget match server_addr) token_presente=$([ -n "$(echo "$ST" | jget match server_token)" ] && echo sim || echo nao)"

CAR_A=$(echo "$MATCH" | python3 -c "import sys,json; m=json.load(sys.stdin); print([p['car_index'] for p in m['participants'] if p.get('user_id')=='$A_ID'][0])")
CAR_B=$(echo "$MATCH" | python3 -c "import sys,json; m=json.load(sys.stdin); print([p['car_index'] for p in m['participants'] if p.get('user_id')=='$B_ID'][0])")
CAR_C=$(echo "$MATCH" | python3 -c "import sys,json; m=json.load(sys.stdin); print([p['car_index'] for p in m['participants'] if p.get('user_id')=='$C_ID'][0])")
CAR_D=$(echo "$MATCH" | python3 -c "import sys,json; m=json.load(sys.stdin); print([p['car_index'] for p in m['participants'] if p.get('user_id')=='$D_ID'][0])")
echo "carros: A=$CAR_A B=$CAR_B C=$CAR_C D=$CAR_D"
[ "$CAR_A" = "$CAR_B" ] && echo "OK: party (A,B) no mesmo carro" || { echo "FALHA: party separada"; exit 1; }
[ "$CAR_C" = "$CAR_D" ] && echo "OK: solitários (C,D) pareados" || { echo "FALHA: solitários não pareados"; exit 1; }

echo
echo "== SOLO =="
TOKENS=()
for i in 1 2 3 4 5; do
  G=$(guest "solo-$i")
  T=$(echo "$G" | jget tokens access_token)
  TOKENS+=("$T")
  req POST /v1/matchmaking/join "$T" '{"mode":"solo"}' >/dev/null
done
echo "5 jogadores na fila solo"

for i in $(seq 1 30); do
  ST=$(req GET /v1/matchmaking/status "${TOKENS[0]}")
  STATUS=$(echo "$ST" | jget status)
  [ "$STATUS" = "matched" ] && break
  sleep 1
done
echo "status solo: $STATUS"
NPART=$(echo "$ST" | python3 -c "import sys,json; print(len(json.load(sys.stdin)['match']['participants']))")
echo "participantes solo: $NPART"
[ "$NPART" = "5" ] || { echo "FALHA: tamanho solo"; exit 1; }
if [ -n "${MATCH_SERVER_TOKEN:-}" ]; then
 MATCH_ID=$(echo "$ST" | jget match id)
 PAYLOAD=$(echo "$ST" | python3 -c 'import sys,json; m=json.load(sys.stdin)["match"]; print(json.dumps({"participants":[{"car_index":p["car_index"],"role":p["role"],"kills":2,"deaths":1,"distance_m":100,"damage_dealt":200,"damage_healed":10,"orbs_collected":1} for p in m["participants"]]}))')
 RESULT=$(req POST "/v1/service/matches/$MATCH_ID/finish" "$MATCH_SERVER_TOKEN" "$PAYLOAD")
 [ "$(echo "$RESULT" | jget already_finished)" = "false" ] || { echo "FALHA: encerramento"; exit 1; }
 RESULT=$(req POST "/v1/service/matches/$MATCH_ID/finish" "$MATCH_SERVER_TOKEN" "$PAYLOAD")
 [ "$(echo "$RESULT" | jget already_finished)" = "true" ] || { echo "FALHA: idempot?ncia"; exit 1; }
 echo "OK: encerramento e reenvio idempotente"
else
 echo "AVISO: encerramento n?o testado: MATCH_SERVER_TOKEN ausente"
fi

echo
echo "== RESULTADO =="
echo "duo: party preservada + solitários pareados + bots (handoff: $(echo "$ST" | jget match server_addr 2>/dev/null || true))"
echo "solo: $NPART jogadores pareados"
echo "OK"
