## Cliente do backend online: login de convidado, fila de partida e lobby (WebSocket).
## O servidor de partida ainda nao existe: ao parear, o jogo so mostra a partida formada.
## Estados: "parado", "conectando", "fila", "pareado", "erro".
extends Node

signal mudou

const URL_PADRAO := "https://api.rampwheel.online"
const INTERVALO_STATUS := 2.5
const INTERVALO_BATIDA := 15.0
const TEMPO_LIMITE := 10.0

var arquivo := "user://online.cfg"
var url := URL_PADRAO
var estado := "parado"
var mensagem := ""
var partida := {}       # "match" devolvido pelo servidor quando pareado
var apelido := ""
var meu_id := ""
var servidor_ok := false # resultado do ultimo teste do /healthz
var segundos_na_fila := 0.0

var _device_id := ""
var _acesso := ""
var _renovar := ""
var _ws := WebSocketPeer.new()
var _ws_aberto := false
var _t_status := 0.0
var _t_batida := 0.0
var _consultando := false
var _geracao := 0

func _ready() -> void:
	carregar()

func carregar() -> void:
	var c := ConfigFile.new()
	if c.load(arquivo) == OK:
		url = str(c.get_value("servidor", "url", URL_PADRAO))
		_device_id = str(c.get_value("conta", "device_id", ""))
		_renovar = str(c.get_value("conta", "refresh", ""))
	if _device_id == "":
		_device_id = "dev-" + Crypto.new().generate_random_bytes(12).hex_encode()
		salvar()

func salvar() -> void:
	var c := ConfigFile.new()
	c.set_value("servidor", "url", url)
	c.set_value("conta", "device_id", _device_id)
	c.set_value("conta", "refresh", _renovar)
	c.save(arquivo)

func usar_url(nova: String) -> void:
	nova = nova.strip_edges().rstrip("/")
	if not (nova.begins_with("https://") or nova.begins_with("http://")):
		nova = "https://" + nova
	if nova == "https://":
		nova = URL_PADRAO
	if nova == url:
		return
	cancelar()
	url = nova
	_acesso = ""
	_renovar = ""
	servidor_ok = false
	salvar()
	mudou.emit()

## Token de acesso atual (a partida usa o mesmo para entrar no WebSocket dela).
func token() -> String:
	return _acesso

# ---------------------------------------------------------------- HTTP
## Devolve {"ok": bool, "codigo": int, "dados": Variant}. codigo 0 = sem conexao.
func _http(metodo: int, rota: String, corpo = null) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = TEMPO_LIMITE
	add_child(req)
	var cab := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if _acesso != "":
		cab.append("Authorization: Bearer " + _acesso)
	var txt := "" if corpo == null else JSON.stringify(corpo)
	var erro := req.request(url + rota, cab, metodo, txt)
	if erro != OK:
		req.queue_free()
		return {"ok": false, "codigo": 0, "dados": null}
	var r: Array = await req.request_completed
	req.queue_free()
	var codigo: int = r[1]
	if r[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "codigo": 0, "dados": null}
	var dados = null
	var bruto: String = (r[3] as PackedByteArray).get_string_from_utf8()
	if bruto != "":
		dados = JSON.parse_string(bruto)
	return {"ok": codigo >= 200 and codigo < 300, "codigo": codigo, "dados": dados}

func _msg_erro(r: Dictionary) -> String:
	if r.codigo == 0:
		return "Sem conexão com o servidor."
	if r.dados is Dictionary and r.dados.has("error"):
		return str(r.dados.error)
	return "O servidor respondeu com erro %d." % r.codigo

## Testa se o servidor responde (usado ao abrir a tela).
func verificar() -> void:
	var r := await _http(HTTPClient.METHOD_GET, "/healthz")
	var ok: bool = r.ok
	if ok != servidor_ok:
		servidor_ok = ok
		mudou.emit()

## Login de convidado (mesmo aparelho = mesma conta). Devolve true se ficou logado.
func entrar() -> bool:
	var r := await _http(HTTPClient.METHOD_POST, "/v1/auth/guest", {"device_id": _device_id})
	if not r.ok or not r.dados is Dictionary:
		mensagem = _msg_erro(r)
		return false
	var d: Dictionary = r.dados
	_acesso = str(d.tokens.access_token)
	_renovar = str(d.tokens.refresh_token)
	meu_id = str(d.user.id)
	apelido = str(d.profile.nickname)
	servidor_ok = true
	salvar()
	return true

# ---------------------------------------------------------------- fila
func _mudar(novo: String, texto := "") -> void:
	estado = novo
	mensagem = texto
	mudou.emit()

func buscar(modo := "solo") -> void:
	if estado == "conectando" or estado == "fila":
		return
	_geracao += 1
	var g := _geracao
	partida = {}
	segundos_na_fila = 0.0
	_mudar("conectando")
	if not await entrar():
		if g == _geracao:
			_mudar("erro", mensagem)
		return
	if g != _geracao:
		return
	_abrir_ws()
	var r := await _http(HTTPClient.METHOD_POST, "/v1/matchmaking/join", {"mode": modo})
	if g != _geracao:
		return
	if r.codigo == 401: # token vencido: entra de novo e tenta uma vez
		if await entrar():
			r = await _http(HTTPClient.METHOD_POST, "/v1/matchmaking/join", {"mode": modo})
	if g != _geracao:
		return
	if not r.ok:
		_fechar_ws()
		_mudar("erro", _msg_erro(r))
		return
	_t_status = 0.0
	_mudar("fila")

func cancelar() -> void:
	_geracao += 1
	var estava := estado
	_fechar_ws()
	partida = {}
	if estado != "parado":
		_mudar("parado")
	if estava == "fila" and _acesso != "":
		_http(HTTPClient.METHOD_POST, "/v1/matchmaking/cancel")

func _consultar() -> void:
	if _consultando:
		return
	_consultando = true
	var g := _geracao
	var r := await _http(HTTPClient.METHOD_GET, "/v1/matchmaking/status")
	_consultando = false
	if g != _geracao or estado != "fila":
		return
	if r.codigo == 401:
		await entrar()
		return
	if not r.ok or not r.dados is Dictionary:
		return # falha de rede passageira: tenta de novo no proximo ciclo
	var s := str(r.dados.get("status", ""))
	if s == "matched" and r.dados.get("match") is Dictionary:
		partida = r.dados.match
		_fechar_ws()
		_mudar("pareado")
	elif s == "idle":
		_fechar_ws()
		_mudar("parado", "A fila expirou. Tente de novo.")

# ---------------------------------------------------------------- WebSocket
func _abrir_ws() -> void:
	_fechar_ws()
	var base := url.replace("https://", "wss://").replace("http://", "ws://")
	_ws = WebSocketPeer.new()
	if _ws.connect_to_url(base + "/v1/ws?token=" + _acesso) == OK:
		_ws_aberto = true
		_t_batida = 0.0

func _fechar_ws() -> void:
	if _ws_aberto:
		_ws.close()
	_ws_aberto = false

func _process(delta: float) -> void:
	if _ws_aberto:
		_ws.poll()
		var s := _ws.get_ready_state()
		if s == WebSocketPeer.STATE_OPEN:
			while _ws.get_available_packet_count() > 0:
				_evento(_ws.get_packet().get_string_from_utf8())
			_t_batida += delta
			if _t_batida >= INTERVALO_BATIDA:
				_t_batida = 0.0
				_ws.send_text(JSON.stringify({"type": "heartbeat", "data": {}}))
		elif s == WebSocketPeer.STATE_CLOSED:
			_ws_aberto = false
	if estado == "fila":
		segundos_na_fila += delta
		_t_status += delta
		if _t_status >= INTERVALO_STATUS:
			_t_status = 0.0
			_consultar()

func _evento(txt: String) -> void:
	var m = JSON.parse_string(txt)
	if not m is Dictionary:
		return
	match str(m.get("type", "")):
		"matched", "room_ready":
			_t_status = INTERVALO_STATUS # consulta o status agora para pegar a partida completa
