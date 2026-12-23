## Cliente do backend online: conta (usuario e senha), fila de partida e lobby (WebSocket).
## O servidor de partida ainda nao existe: ao parear, o jogo so mostra a partida formada.
## Estados: "parado", "conectando", "fila", "pareado", "erro".
extends Node

signal mudou
signal precisa_conta(texto: String) # o servidor recusou: esta sessao nao e de uma conta

const Arenas := preload("res://scripts/arenas.gd")
const URL_PADRAO := "https://api.rampwheel.online"
const INTERVALO_STATUS := 2.5
const INTERVALO_BATIDA := 15.0
const TEMPO_LIMITE := 10.0
const CONTA_NECESSARIA := "Entre ou crie uma conta para jogar online."

static var arquivo_padrao := "user://online.cfg" # os testes trocam para nao mexer na conta de quem joga
## Uma sessao por arquivo, dividida por todos os que o usam: o refresh token roda a cada renovacao, entao duas
## copias dele se anulariam.
static var _sessoes := {}
static var recado := "" # a partida foi recusada por falta de conta: o menu mostra ao abrir
var arquivo := arquivo_padrao
var url := URL_PADRAO
var estado := "parado"
var mensagem := ""
var partida := {}       # "match" devolvido pelo servidor quando pareado
var apelido := ""
var meu_id := ""
var servidor_ok := false # resultado do ultimo teste do /healthz
var segundos_na_fila := 0.0
static var modo_fila := "solo" # o que a pessoa escolheu na fila ranqueada; o solo paga 20% a mais

var _s := {} # sessao: device_id, acesso, renovar, visitante, meu_id, apelido, renovando
var _ws := WebSocketPeer.new()
var _ws_aberto := false
var _ws_abriu := false
var _t_status := 0.0
var _t_batida := 0.0
var _consultando := false
var _geracao := 0

func _ready() -> void:
	carregar()

func carregar() -> void:
	var c := ConfigFile.new()
	var achou := c.load(arquivo) == OK
	if achou:
		url = str(c.get_value("servidor", "url", URL_PADRAO))
	if not _sessoes.has(arquivo):
		_sessoes[arquivo] = {"device_id": str(c.get_value("conta", "device_id", "")), "acesso": "",
			"renovar": str(c.get_value("conta", "refresh", "")), "visitante": bool(c.get_value("conta", "sem_conta", false)),
			"meu_id": str(c.get_value("conta", "id", "")), "apelido": str(c.get_value("conta", "apelido", "")), "renovando": false}
	_s = _sessoes[arquivo]
	meu_id = _s.meu_id
	apelido = _s.apelido
	if _s.device_id == "":
		_s.device_id = "dev-" + Crypto.new().generate_random_bytes(12).hex_encode()
		salvar()

func salvar() -> void:
	_gravar(arquivo, url, _s)

## Guarda o refresh token, nunca a senha.
static func _gravar(onde: String, servidor: String, s: Dictionary) -> void:
	var c := ConfigFile.new()
	c.set_value("servidor", "url", servidor)
	c.set_value("conta", "device_id", s.device_id)
	c.set_value("conta", "refresh", s.renovar)
	c.set_value("conta", "sem_conta", s.visitante)
	c.set_value("conta", "id", s.meu_id)
	c.set_value("conta", "apelido", s.apelido)
	c.save(onde)

# ---------------------------------------------------------------- conta
func logado() -> bool:
	return _s.renovar != "" and not de_convidado(_s.acesso)

## Token de convidado (claim "prv" do JWT): nao vale como conta.
static func de_convidado(jwt: String) -> bool:
	var partes := jwt.split(".")
	if partes.size() != 3:
		return false
	var b := partes[1].replace("-", "+").replace("_", "/")
	while b.length() % 4 != 0:
		b += "="
	var d: Variant = JSON.parse_string(Marshalls.base64_to_utf8(b))
	return d is Dictionary and str(d.get("prv", "")) == "guest"

## O texto do 403 "conta_necessaria", ou "" se a resposta e outra.
static func pede_conta(codigo: int, dados: Variant) -> String:
	if codigo != 403 or not dados is Dictionary or str(dados.get("code", "")) != "conta_necessaria":
		return ""
	return str(dados.get("error", CONTA_NECESSARIA))

## Apaga a sessao que o servidor nao aceita como conta (o convidado nao vira conta sozinho).
static func esquecer_sessao(onde: String, servidor: String) -> void:
	var s: Dictionary = _sessoes.get(onde, {})
	if s.is_empty():
		return
	for k in ["acesso", "renovar", "meu_id", "apelido"]:
		s[k] = ""
	_gravar(onde, servidor, s)

## O WebSocket nao diz por que foi recusado: a mesma rota por HTTP responde o 403 com o motivo.
static func motivo_do_ws(no: Node, rota_http: String, acesso: String) -> String:
	var req := HTTPRequest.new()
	req.timeout = TEMPO_LIMITE
	no.add_child(req)
	var texto := ""
	if req.request(rota_http, PackedStringArray(["Accept: application/json", "Authorization: Bearer " + acesso])) == OK:
		var r: Array = await req.request_completed
		if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 403:
			# nas rotas de WebSocket o backend responde so o texto, sem JSON
			var corpo := (r[3] as PackedByteArray).get_string_from_utf8().strip_edges()
			texto = corpo if corpo == CONTA_NECESSARIA else (pede_conta(r[1], JSON.parse_string(corpo)) if corpo.begins_with("{") else "")
	req.queue_free()
	return texto

func _recusar(texto: String) -> void:
	_limpar_sessao()
	salvar()
	precisa_conta.emit(texto)

## Escolheu jogar sem conta (fica guardado; a tela de login nao volta a abrir sozinha).
func sem_conta() -> bool:
	return _s.visitante

func jogar_sem_conta() -> void:
	_s.visitante = true
	salvar()

func _limpar_sessao() -> void:
	cancelar()
	_s.acesso = ""
	_s.renovar = ""
	_s.meu_id = ""
	_s.apelido = ""
	meu_id = ""
	apelido = ""

## Cria a conta ou entra nela. Devolve "" se deu certo, ou a mensagem para mostrar.
func autenticar(criar: bool, usuario: String, senha: String) -> String:
	var r := await _http(HTTPClient.METHOD_POST, "/v1/auth/register" if criar else "/v1/auth/login",
		{"username": usuario, "password": senha, "device_id": _s.device_id})
	var d: Variant = r.dados
	if not r.ok or not d is Dictionary or not d.get("tokens") is Dictionary:
		match int(r.codigo):
			401: return "Usuário ou senha errados."
			403: return "Esta conta foi banida."
			409: return "Esse nome de usuário já existe."
			429: return "Muitas tentativas. Espere um pouco e tente de novo."
			404: return "O servidor ainda não aceita contas. Tente mais tarde."
		return _msg_erro(r)
	_s.acesso = str(d.tokens.get("access_token", ""))
	_s.renovar = str(d.tokens.get("refresh_token", ""))
	_s.meu_id = str(d.get("user", {}).get("id", ""))
	_s.apelido = str(d.get("profile", {}).get("nickname", usuario))
	_s.visitante = false
	meu_id = _s.meu_id
	apelido = _s.apelido
	servidor_ok = true
	salvar()
	return ""

## Sai da conta: avisa o servidor (se der) e apaga o token daqui.
func sair() -> void:
	if logado() and await entrar():
		await _http(HTTPClient.METHOD_POST, "/v1/auth/logout", {"refresh_token": _s.renovar})
	_limpar_sessao()
	salvar()
	mudou.emit()

func usar_url(nova: String) -> void:
	nova = nova.strip_edges().rstrip("/")
	if not (nova.begins_with("https://") or nova.begins_with("http://")):
		nova = "https://" + nova
	if nova == "https://":
		nova = URL_PADRAO
	if nova == url:
		return
	url = nova
	_limpar_sessao() # a conta e do outro servidor
	servidor_ok = false
	salvar()
	mudou.emit()

## Token de acesso atual (a partida usa o mesmo para entrar no WebSocket dela).
func token() -> String:
	return _s.acesso

# ---------------------------------------------------------------- HTTP
## Devolve {"ok": bool, "codigo": int, "dados": Variant}. codigo 0 = sem conexao.
func _http(metodo: int, rota: String, corpo = null) -> Dictionary:
	var usado: String = _s.acesso
	var r := await _enviar(metodo, rota, corpo)
	# token de acesso vencido: renova e repete uma vez
	if r.codigo == 401 and usado != "" and not rota.begins_with("/v1/auth/") and await renovar_sessao(usado):
		r = await _enviar(metodo, rota, corpo)
	var texto := pede_conta(r.codigo, r.dados)
	if texto != "":
		_recusar(texto)
	return r

func _enviar(metodo: int, rota: String, corpo = null) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = TEMPO_LIMITE
	add_child(req)
	var cab := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if _s.acesso != "" and rota != "/v1/auth/login" and rota != "/v1/auth/register":
		cab.append("Authorization: Bearer " + _s.acesso)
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

## Garante um token de acesso (renova pelo refresh token). False: sem conta, sessao vencida ou sem rede.
func entrar() -> bool:
	if _s.acesso != "":
		return true
	return await renovar_sessao("")

## "usado" e o token que o servidor recusou: se outro ja renovou nesse meio tempo, nao renova de novo.
func renovar_sessao(usado: String) -> bool:
	while _s.renovando:
		await get_tree().process_frame
	if _s.acesso != "" and _s.acesso != usado:
		return true
	if _s.renovar == "":
		return false
	_s.renovando = true
	await _refresh(get_tree(), url, arquivo, _s)
	if not logado():
		mensagem = "Sua sessão expirou. Entre de novo."
		meu_id = ""
		apelido = ""
	elif _s.acesso == "" or _s.acesso == usado:
		mensagem = "Sem conexão com o servidor."
		return false
	return _s.acesso != ""

## Estatica e pendurada na raiz: a troca de tela nao pode perder a resposta, porque o token antigo ja nao vale.
static func _refresh(arvore: SceneTree, servidor: String, onde: String, s: Dictionary) -> void:
	var req := HTTPRequest.new()
	req.timeout = TEMPO_LIMITE
	arvore.root.add_child.call_deferred(req)
	await req.ready # o timer interno do HTTPRequest so entra na arvore depois dele
	var enviado: String = s.renovar
	if req.request(servidor + "/v1/auth/refresh", PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, JSON.stringify({"refresh_token": enviado})) == OK:
		var r: Array = await req.request_completed
		var d: Variant = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8()) if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200 else null
		if d is Dictionary and s.renovar == enviado:
			s.acesso = str(d.get("access_token", ""))
			s.renovar = str(d.get("refresh_token", ""))
			_gravar(onde, servidor, s)
			if de_convidado(s.acesso):
				esquecer_sessao(onde, servidor)
		elif r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 401 and s.renovar == enviado: # vencido ou de convidado antigo
			s.acesso = ""
			s.renovar = ""
			s.meu_id = ""
			s.apelido = ""
			_gravar(onde, servidor, s)
	req.queue_free()
	s.renovando = false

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
	# token novo: a partida usa o mesmo para entrar no WebSocket dela
	if not await renovar_sessao(_s.acesso):
		if g == _geracao:
			_mudar("erro", mensagem if mensagem != "" else "Entre na sua conta para jogar online.")
		return
	if g != _geracao:
		return
	_abrir_ws()
	var corpo := {"mode": modo}
	if Arenas.escolhida() != Arenas.PADRAO: # sem o campo, o servidor forma a partida no deserto
		corpo["arena"] = Arenas.escolhida()
	var r := await _http(HTTPClient.METHOD_POST, "/v1/matchmaking/join", corpo)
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
	if estava == "fila" and _s.acesso != "":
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
	if _ws.connect_to_url(base + "/v1/ws?token=" + _s.acesso) == OK:
		_ws_aberto = true
		_ws_abriu = false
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
			_ws_abriu = true
			while _ws.get_available_packet_count() > 0:
				_evento(_ws.get_packet().get_string_from_utf8())
			_t_batida += delta
			if _t_batida >= INTERVALO_BATIDA:
				_t_batida = 0.0
				_ws.send_text(JSON.stringify({"type": "heartbeat", "data": {}}))
		elif s == WebSocketPeer.STATE_CLOSED:
			_ws_aberto = false
			if not _ws_abriu:
				_conferir_ws()
	if estado == "fila":
		segundos_na_fila += delta
		_t_status += delta
		if _t_status >= INTERVALO_STATUS:
			_t_status = 0.0
			_consultar()

func _conferir_ws() -> void:
	var usado := token()
	var texto := await motivo_do_ws(self, url + "/v1/ws?token=" + usado, usado)
	if texto != "" and usado == token():
		_recusar(texto)

func _evento(txt: String) -> void:
	var m = JSON.parse_string(txt)
	if not m is Dictionary:
		return
	match str(m.get("type", "")):
		"matched", "room_ready":
			_t_status = INTERVALO_STATUS # consulta o status agora para pegar a partida completa
