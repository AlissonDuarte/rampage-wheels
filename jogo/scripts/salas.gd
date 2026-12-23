## Salas personalizadas: criar, entrar com codigo, acompanhar o lobby (consulta) e iniciar. Fala com /v1/rooms pela
## sessao do online.gd; a partida formada segue o caminho de sempre (menu.gd, entrar_na_arena).
extends Node

signal mudou
signal iniciou(partida: Dictionary) # o servidor formou a partida desta sala

const INTERVALO := 1.5
const TAM_CODIGO := 6
const ESPERA_PRONTA := 60.0 # s esperando o servidor de partida subir; depois entra assim mesmo (relay)
const Arenas := preload("res://scripts/arenas.gd")
const DIFICULDADES := [["easy", "FÁCIL"], ["normal", "NORMAL"], ["hard", "DIFÍCIL"]]
const MODOS := [["solo", "SOLO"], ["duo", "DUO"]]

## Ultimas opcoes escolhidas nesta execucao; sao as unicas que vao para o servidor.
static var opcoes := {"mode": "solo", "arena": Arenas.PADRAO, "fill_bots": true, "bot_difficulty": "normal", "min_cars": 5}

var online: Node
var sala := {} # resposta do servidor; vazio = fora de sala
var ocupado := "" # "criar", "entrar", "iniciar" ou nada
var erro := ""
var sem_rede := false # as consultas do lobby estao falhando
var digitado := "" # codigo no campo (sobrevive ao redesenho da janela)
var _t := 0.0
var _t_pronta := 0.0 # ha quanto tempo a partida ja existe sem estar pronta
var _consultando := false
var _geracao := 0 # muda ao entrar e sair: resposta atrasada de outra sala e ignorada

## Quantos carros a sala pode pedir na arena escolhida.
static func opcoes_carros() -> Array:
	var a := Arenas.dados(opcoes.arena)
	return range(a.min_carros, a.max_carros + 1)

static func escolher_arena(id: String) -> void:
	opcoes.arena = Arenas.id(id)
	if not opcoes.min_cars in opcoes_carros():
		opcoes.min_cars = Arenas.dados(id).carros

## So letras e numeros, maiusculas, ate 6.
static func limpar_codigo(t: String) -> String:
	var s := ""
	for c in t.to_upper():
		if (c >= "A" and c <= "Z") or (c >= "0" and c <= "9"):
			s += c
	return s.left(TAM_CODIGO)

func dentro() -> bool:
	return not sala.is_empty()

func codigo() -> String:
	return str(sala.get("code", ""))

func sou_dono() -> bool:
	return dentro() and str(sala.get("host_id", "")) == str(online.meu_id)

func jogadores() -> Array:
	var l: Variant = sala.get("players")
	return l.filter(func(p): return p is Dictionary) if l is Array else []

## O dono ja apertou INICIAR e o servidor esta preparando a partida.
func comecando() -> bool:
	return ocupado == "iniciar" or str(sala.get("state", "")) in ["starting", "started"]

## O servidor de partida leva alguns segundos para subir; ate la o endereco vem vazio e nao se entra.
func _pronta(partida: Dictionary) -> bool:
	return str(partida.get("status", "")) != "waiting" or str(partida.get("server_addr", "")) != "" or _t_pronta >= ESPERA_PRONTA

func duo() -> bool:
	return str(sala.get("mode", "solo")) == "duo"

func vagas() -> int:
	return int(sala.get("max_cars", Arenas.dados(str(sala.get("arena", ""))).max_carros)) * (2 if duo() else 1)

## O que falta para iniciar ("" = pode). O servidor confere de novo.
func falta() -> String:
	if bool(sala.get("fill_bots", false)):
		return ""
	var n := jogadores().size()
	var minimo := int(sala.get("min_cars", 2))
	if duo():
		if n < minimo * 2:
			return "Precisa de mais jogadores: %d de %d" % [n, minimo * 2]
		return "Falta 1 jogador para completar a dupla" if n % 2 == 1 else ""
	return "Precisa de mais jogadores: %d de %d" % [n, minimo] if n < minimo else ""

func criar() -> void:
	var corpo := opcoes.duplicate()
	corpo.arena = Arenas.para_servidor(corpo.arena)
	if await _abrir("criar", "/v1/rooms", corpo):
		digitado = ""

func entrar(texto: String) -> void:
	digitado = limpar_codigo(texto)
	if digitado.length() < TAM_CODIGO:
		erro = "O código tem %d letras e números." % TAM_CODIGO
		mudou.emit()
		return
	if await _abrir("entrar", "/v1/rooms/join", {"code": digitado}):
		digitado = ""

func _abrir(oque: String, rota: String, corpo: Dictionary) -> bool:
	if ocupado != "" or dentro():
		return false
	var na_fila: bool = online.estado == "fila" or online.estado == "conectando"
	if online.estado != "parado":
		online.cancelar()
	var g := _comecar(oque)
	var r := {"ok": false, "codigo": 0, "dados": null}
	if await online.entrar():
		if na_fila: # o servidor recusa a sala enquanto a fila nao for cancelada: espera a resposta
			await online._http(HTTPClient.METHOD_POST, "/v1/matchmaking/cancel")
		r = await online._http(HTTPClient.METHOD_POST, rota, corpo)
	if g != _geracao:
		return false
	ocupado = ""
	var s: Variant = r.dados.get("room") if r.dados is Dictionary else null
	if r.ok and s is Dictionary:
		if not s.has("code"):
			s["code"] = r.dados.get("code", corpo.get("code", ""))
		sala = s
		_t = 0.0
	else:
		erro = _texto_erro(r, oque)
	mudou.emit()
	return dentro()

func _comecar(oque: String) -> int:
	_geracao += 1
	ocupado = oque
	erro = ""
	sem_rede = false
	mudou.emit()
	return _geracao

func _texto_erro(r: Dictionary, oque: String) -> String:
	match int(r.codigo):
		0: return "Sem conexão com o servidor."
		404:
			return "Código inválido ou sala fechada." if oque == "entrar" else "O servidor ainda não aceita salas. Tente mais tarde."
		429: return "Muitas tentativas. Espere um pouco e tente de novo."
	var t: String = online._msg_erro(r)
	return t.left(1).to_upper() + t.substr(1)

func sair() -> void:
	if not dentro():
		return
	var rota := "/v1/rooms/%s/leave" % codigo()
	fechar()
	online._http(HTTPClient.METHOD_POST, rota)

## Esquece a sala neste aparelho (motivo = o que a tela mostra).
func fechar(motivo := "") -> void:
	_geracao += 1
	sala = {}
	ocupado = ""
	sem_rede = false
	erro = motivo
	mudou.emit()

func iniciar() -> void:
	if ocupado != "" or comecando() or not sou_dono() or falta() != "":
		return
	var g := _comecar("iniciar")
	var r: Dictionary = await online._http(HTTPClient.METHOD_POST, "/v1/rooms/%s/start" % codigo())
	if g != _geracao:
		return
	if r.ok and r.dados is Dictionary and r.dados.get("match") is Dictionary:
		if _pronta(r.dados.match):
			await _ir(r.dados.match)
			return
		ocupado = ""
		sala = sala.duplicate()
		sala["state"] = "started" # as consultas avisam quando ficar pronta
		mudou.emit()
		return
	ocupado = ""
	erro = "A sala foi fechada." if r.codigo == 404 else _texto_erro(r, "iniciar")
	_t = INTERVALO # confere ja o estado de verdade (o inicio pode ter dado certo e so a resposta ter se perdido)
	mudou.emit()

func _process(delta: float) -> void:
	if not dentro() or ocupado != "":
		return
	_t += delta
	_t_pronta = _t_pronta + delta if str(sala.get("state", "")) == "started" else 0.0
	if _t >= INTERVALO and not _consultando:
		_t = 0.0
		_consultar()

func _consultar() -> void:
	_consultando = true
	var g := _geracao
	var r: Dictionary = await online._http(HTTPClient.METHOD_GET, "/v1/rooms/" + codigo())
	_consultando = false
	if g != _geracao or not dentro():
		return
	if r.codigo == 404 or r.codigo == 403 or (r.codigo == 401 and not online.logado()):
		fechar("A sala foi fechada." if r.codigo != 401 else "Sua sessão expirou. Entre de novo.")
		return
	if not r.ok or not r.dados is Dictionary: # passageiro: continua tentando
		if not sem_rede:
			sem_rede = true
			mudou.emit()
		return
	var nova: Dictionary = r.dados.get("room") if r.dados.get("room") is Dictionary else r.dados
	if str(nova.get("state", "")) == "started" and nova.get("match") is Dictionary:
		if _pronta(nova.match):
			sala = nova
			await _ir(nova.match)
			return
	if not nova.has("code"):
		nova["code"] = codigo()
	if nova.hash() != sala.hash() or sem_rede: # so redesenha quando muda, para nao soltar um botao apertado
		if nova.get("host_id") != sala.get("host_id") or nova.get("state") != sala.get("state"):
			erro = ""
		sala = nova
		sem_rede = false
		mudou.emit()

func _ir(partida: Dictionary) -> void:
	var g := _comecar("iniciar")
	if not partida.has("arena"):
		partida["arena"] = sala.get("arena", "")
	await online.renovar_sessao(online.token()) # token novo, como na fila: vale a partida inteira
	if g == _geracao:
		sala = {}
		ocupado = ""
		iniciou.emit(partida)
