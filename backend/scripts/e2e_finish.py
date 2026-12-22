#!/usr/bin/env python3
# Requer a API com AUTH_GUEST_ENABLED=true (só em ambiente de teste).
"""E2E do fim de partida: backend Go real + servidor de partida Godot real.

Duas contas entram no solo; os bots completam o resto. Os dois humanos conectam ao
processo Godot (ficam parados, so respondem ping) e a partida corre ate o alvo de
pontos ou o tempo (MATCH_TARGET_SCORE / MATCH_DURATION reduzidos no .env de teste).
Confere: /finish aceito, partida e recompensas gravadas uma vez, reenvio idempotente,
token errado recusado, e o que o cliente recebe (fim, registro, /v1/profile, /v1/wallet).
Uso: BASE_URL=http://localhost:8082 MATCH_SERVER_TOKEN=... python3 scripts/e2e_finish.py
Requer so a biblioteca padrao do Python 3.
"""
import base64, json, os, select, socket, struct, sys, time, urllib.request, urllib.error

BASE = os.environ.get("BASE_URL", "http://localhost:8082").rstrip("/")
WS_HOST = os.environ.get("WS_HOST", "127.0.0.1")
SERVICE = os.environ.get("MATCH_SERVER_TOKEN", "")
RUN = "%d-%d" % (int(time.time()), os.getpid())
falhas = 0


def ver(ok, texto):
    global falhas
    print(("ok    " if ok else "FALHA ") + texto, flush=True)
    if not ok:
        falhas += 1


def req(method, path, token="", body=None):
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(BASE + path, data=data, method=method)
    r.add_header("Content-Type", "application/json")
    if token:
        r.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(r, timeout=15) as resp:
            raw = resp.read()
            return resp.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, {"raw": raw.decode(errors="replace")}


class WS:
    def __init__(self, port, match_id, token):
        self.s = socket.create_connection((WS_HOST, port), timeout=10)
        key = base64.b64encode(os.urandom(16)).decode()
        self.s.sendall((
            "GET /?match_id=%s&token=%s&modelo=0 HTTP/1.1\r\nHost: %s:%d\r\nConnection: Upgrade\r\n"
            "Upgrade: websocket\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: %s\r\n\r\n"
            % (match_id, token, WS_HOST, port, key)).encode())
        buf = b""
        while b"\r\n\r\n" not in buf:
            buf += self.s.recv(4096)
        head, self.buf = buf.split(b"\r\n\r\n", 1)
        self.status = head.split(b"\r\n")[0].decode()
        self.msgs = []
        self.closed = None
        self.s.setblocking(False)
        self.last_ping = 0.0

    def send(self, obj):
        p = json.dumps(obj).encode()
        mask = os.urandom(4)
        n = len(p)
        h = b"\x81" + (bytes([0x80 | n]) if n < 126 else b"\xfe" + struct.pack(">H", n))
        try:
            self.s.sendall(h + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(p)))
        except OSError:
            pass

    def pump(self):
        try:
            d = self.s.recv(65536)
            if not d:
                self.closed = self.closed or 0
                return
            self.buf += d
        except BlockingIOError:
            pass
        except OSError:
            self.closed = self.closed or 0
            return
        while len(self.buf) >= 2:
            op = self.buf[0] & 0x0F
            n = self.buf[1] & 0x7F
            off = 2
            if n == 126:
                if len(self.buf) < 4:
                    return
                n = struct.unpack(">H", self.buf[2:4])[0]; off = 4
            elif n == 127:
                if len(self.buf) < 10:
                    return
                n = struct.unpack(">Q", self.buf[2:10])[0]; off = 10
            if len(self.buf) < off + n:
                return
            p = self.buf[off:off + n]
            self.buf = self.buf[off + n:]
            if op == 1:
                try:
                    self.msgs.append(json.loads(p.decode()))
                except Exception:
                    pass
            elif op == 8:
                self.closed = struct.unpack(">H", p[:2])[0] if len(p) >= 2 else 0
            elif op == 9:
                pass
        if time.time() - self.last_ping > 3 and self.closed is None:
            self.last_ping = time.time()
            self.send({"type": "ping", "t": int(time.time() * 1000)})

    def of(self, tipo):
        return [m.get("data", {}) for m in self.msgs if isinstance(m, dict) and m.get("type") == tipo]


def wallet(tok):
    _, w = req("GET", "/v1/wallet", tok)
    return {x["currency"]: x["balance"] for x in w.get("wallets", [])}


def snap(tok):
    _, p = req("GET", "/v1/profile", tok)
    return p, wallet(tok)


print("== API no ar ==")
ver(req("GET", "/readyz")[0] == 200, "readyz")
tokens, ids = [], []
for n in ("a", "b"):
    st, r = req("POST", "/v1/auth/guest", "", {"device_id": "%s-fin-%s" % (RUN, n)})
    tokens.append(r["tokens"]["access_token"])
    ids.append((r.get("user") or {}).get("id", ""))
before = [snap(t) for t in tokens]
for t in tokens:
    req("POST", "/v1/matchmaking/join", t, {"mode": "solo"})
print("== pareamento (bots completam apos MATCH_TIMEOUT) ==")
status = [{}, {}]
t0 = time.time()
while time.time() - t0 < 90:
    status = [req("GET", "/v1/matchmaking/status", t)[1] for t in tokens]
    if all(s.get("status") == "matched" for s in status):
        break
    time.sleep(1)
ver(all(s.get("status") == "matched" for s in status), "os dois pareados")
m = [s.get("match", {}) for s in status]
match_id = m[0].get("id")
addr = m[0].get("server_addr", "")
ver(bool(addr), "server_addr entregue (%s)" % addr)
if not addr:
    sys.exit(2)
port = int(addr.rstrip("/").rsplit("/", 1)[-1])  # server_addr = MATCH_SERVER_PUBLIC_BASE + "/" + porta
ver(m[0].get("server_token") and m[1].get("server_token") and m[0]["server_token"] != m[1]["server_token"],
    "um server_token por jogador")

print("== partida: dois humanos parados, os bots lutam ==")
ws = [WS(port, match_id, x["server_token"]) for x in m]
ver(all(w.status.split(" ")[1] == "101" for w in ws), "handshake 101 nos dois")
t0 = time.time()
limite = float(os.environ.get("ESPERA_S", "240"))
while time.time() - t0 < limite:
    r, _, _ = select.select([w.s for w in ws], [], [], 0.5)
    for w in ws:
        w.pump()
    if all(w.of("registro") or w.closed is not None for w in ws):
        break
for w in ws:
    for _ in range(10):
        w.pump(); time.sleep(0.1)
dur = time.time() - t0
fim = [w.of("fim") for w in ws]
reg = [w.of("registro") for w in ws]
ver(all(fim), "os dois clientes receberam 'fim' (%.0f s de partida)" % dur)
ver(all(reg) and all(r[-1].get("ok") is True for r in reg), "os dois receberam 'registro' ok=true")
motivo = fim[0][-1].get("motivo") if fim[0] else None
print("motivo do fim:", motivo)
if fim[0]:
    linhas = fim[0][-1].get("linhas", [])
    print("placar do servidor:", json.dumps(linhas))
    ver(len(linhas) == 5, "uma linha por assento (5)")
    ver(fim[0][-1] == fim[1][-1] if fim[1] else False, "mesmo placar nos dois aparelhos")

print("== backend: partida e recompensas gravadas ==")
time.sleep(1)
st, mt = req("GET", "/v1/matches/%s" % match_id, tokens[0])
print("GET /v1/matches ->", st, json.dumps(mt)[:600])
ver(st == 200 and mt.get("status", mt.get("match", {}).get("status")) in ("finished", "completed"),
    "partida com status finalizado")
after = [snap(t) for t in tokens]
ganho = []
for i in range(2):
    pb, wb = before[i]
    pa, wa = after[i]
    xp = (pa.get("xp", 0) or 0) - (pb.get("xp", 0) or 0)
    ganho.append((xp, {k: wa.get(k, 0) - wb.get(k, 0) for k in wa}))
    print("jogador %d: xp %+d, nivel %s->%s, carteira %s" % (i, xp, pb.get("level"), pa.get("level"), ganho[-1][1]))
    ver("xp" in pa and "level" in pa, "perfil %d com xp e level" % i)
ver(any(g[0] > 0 for g in ganho), "ao menos um humano ganhou XP (os dois podem ter saldo <= 0: ver o placar)")

print("== reenvio e token errado ==")
corpo = {"participants": [{"car_index": i, "role": "driver", "kills": 0, "deaths": 0, "distance_m": 0,
                           "damage_dealt": 0, "damage_healed": 0, "orbs_collected": 0} for i in range(5)]}
url = "/v1/service/matches/%s/finish" % match_id
if SERVICE:
    st, r = req("POST", url, SERVICE, corpo)
    ver(st == 200 and r.get("already_finished") is True, "reenvio com token de servico: already_finished=true (%s %s)" % (st, r))
    st, r = req("POST", url, SERVICE + "x", corpo)
    ver(st == 401, "token de servico errado: 401 (%s)" % st)
    st, r = req("POST", url, tokens[0], corpo)
    ver(st == 401, "token de jogador no /finish: 401 (%s)" % st)
    st, r = req("POST", url, "", corpo)
    ver(st == 401, "sem token: 401 (%s)" % st)
    after2 = [snap(t) for t in tokens]
    ver(after2 == after, "reenvio e tentativas recusadas nao mudaram perfil nem carteira")
else:
    print("AVISO: MATCH_SERVER_TOKEN nao informado, testes de reenvio/token pulados")

print("RESULTADO: %s" % ("OK" if falhas == 0 else "%d FALHA(S)" % falhas))
sys.exit(1 if falhas else 0)
