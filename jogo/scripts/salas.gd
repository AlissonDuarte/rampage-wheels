## Salas personalizadas via Epic Online Services (EOSG / SalaP2P): criar, entrar com codigo,
## acompanhar o lobby e iniciar partida P2P com anfitriao autoritativo.
## Login EOS por Device ID (nao exige conta do backend).
extends Node

signal mudou
signal iniciou(partida: Dictionary) # o anfitriao iniciou a partida desta sala

const TAM_CODIGO := 6
const Arenas := preload("res://scripts/arenas.gd")
const DIFICULDADES := [["easy", "FÁCIL"], ["normal", "NORMAL"], ["hard", "DIFÍCIL"]]
const MODOS := [["solo", "SOLO"], ["duo", "DUO"]]

## Ultimas opcoes escolhidas nesta execucao.
static var opcoes := {"mode": "solo", "arena": Arenas.PADRAO, "fill_bots": true, "bot_difficulty": "normal", "min_cars": 5}

var online: Node
var sala := {} # estado do lobby sincronizado via SalaP2P; vazio = fora de sala
var ocupado := "" # "criar", "entrar", "iniciar" ou nada
var erro := ""
var sem_rede := false
var digitado := "" # codigo no campo (sobrevive ao redesenho da janela)
var _geracao := 0

func _ready() -> void:
	var p2p := _p2p()
	if p2p:
		p2p.lobby_mudou.connect(_ao_lobby_mudou)
		p2p.partida_iniciada.connect(_ao_partida_iniciada)
		if p2p.ativo and not p2p.sala.is_empty():
			sala = p2p.sala.duplicate(true)

func _exit_tree() -> void:
	var p2p := _p2p()
	if p2p:
		if p2p.lobby_mudou.is_connected(_ao_lobby_mudou):
			p2p.lobby_mudou.disconnect(_ao_lobby_mudou)
		if p2p.partida_iniciada.is_connected(_ao_partida_iniciada):
			p2p.partida_iniciada.disconnect(_ao_partida_iniciada)

func _p2p() -> Node:
	return get_node_or_null("/root/SalaP2P")

func _apelido() -> String:
	if online != null and str(online.apelido).strip_edges() != "":
		return str(online.apelido).strip_edges()
	return "PILOTO"

## Quantos carros a sala pode pedir na arena escolhida.
static func opcoes_carros(arena := "") -> Array:
	var a := Arenas.dados(opcoes.arena if arena == "" else arena)
	return range(a.min_carros, a.max_carros + 1)

## Carros que as pessoas ocupam (em duo, dois por carro).
static func carros_de_gente(n: int, modo: String) -> int:
	return ceili(n / 2.0) if modo == "duo" else n

## Por que o dono nao pode trocar `chave` para `valor` numa sala com `n` pessoas ("" = pode).
static func bloqueio(s: Dictionary, n: int, chave: String, valor: Variant) -> String:
	var modo := str(s.get("mode", "solo"))
	var max_cars := int(s.get("max_cars", Arenas.dados(str(s.get("arena", ""))).max_carros))
	var gente := carros_de_gente(n, modo)
	match chave:
		"fill_bots":
			return "Sala cheia: não há vaga para bot" if valor and gente >= max_cars else ""
		"bot_difficulty":
			return "" if s.get("fill_bots", false) else "Ligue os bots"
		"min_cars":
			return "Já há %d carros com jogadores" % gente if s.get("fill_bots", false) and int(valor) < gente else ""
		"mode":
			return "Jogadores demais para o solo" if valor == "solo" and n > max_cars else ""
		"arena":
			return "Jogadores demais para essa arena" if n > Arenas.dados(str(valor)).max_carros * (2 if modo == "duo" else 1) else ""
	return ""

func bots_previstos() -> int:
	if not sala.get("fill_bots", false):
		return 0
	var alvo := mini(int(sala.get("min_cars", 2)), int(sala.get("max_cars", 2)))
	return maxi(0, alvo - carros_de_gente(jogadores().size(), str(sala.get("mode", "solo"))))

func editar(chave: String, valor: Variant) -> void:
	if not sou_dono() or comecando() or bloqueio(sala, jogadores().size(), chave, valor) != "":
		return
	var novas := {chave: valor}
	if chave == "arena" and not int(sala.get("min_cars", 2)) in opcoes_carros(str(valor)):
		var a := Arenas.dados(str(valor))
		novas["min_cars"] = clampi(int(sala.get("min_cars", 2)), a.min_carros, a.max_carros)
	var p2p := _p2p()
	if p2p:
		p2p.editar(novas)

func expulsar(peer_id: int) -> void:
	var p2p := _p2p()
	if p2p and sou_dono() and not comecando():
		p2p.expulsar(peer_id)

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

func meu_id() -> String:
	var p2p := _p2p()
	return p2p.meu_id_jogador() if p2p else ""

func sou_dono() -> bool:
	var p2p := _p2p()
	return dentro() and p2p != null and p2p.sou_anfitriao

func jogadores() -> Array:
	var l: Variant = sala.get("players")
	return l.filter(func(p): return p is Dictionary) if l is Array else []

func comecando() -> bool:
	return ocupado == "iniciar" or str(sala.get("state", "")) in ["starting", "started"]

func duo() -> bool:
	return str(sala.get("mode", "solo")) == "duo"

func vagas() -> int:
	return int(sala.get("max_cars", Arenas.dados(str(sala.get("arena", ""))).max_carros)) * (2 if duo() else 1)

## O que falta para iniciar ("" = pode).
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
	if ocupado != "" or dentro():
		return
	var p2p := _p2p()
	if p2p == null:
		erro = "Sistema de salas indisponível."
		mudou.emit()
		return
	var g := _comecar("criar")
	var ok: bool = await p2p.criar_sala_async(opcoes, _apelido())
	if g != _geracao:
		return
	ocupado = ""
	if ok:
		sala = p2p.sala.duplicate(true)
		digitado = ""
	else:
		erro = p2p.erro_ultimo if p2p.erro_ultimo != "" else "Não foi possível criar a sala."
	mudou.emit()

func entrar(texto: String) -> void:
	digitado = limpar_codigo(texto)
	if digitado.length() < TAM_CODIGO:
		erro = "O código tem %d letras e números." % TAM_CODIGO
		mudou.emit()
		return
	if ocupado != "" or dentro():
		return
	var p2p := _p2p()
	if p2p == null:
		erro = "Sistema de salas indisponível."
		mudou.emit()
		return
	var g := _comecar("entrar")
	var ok: bool = await p2p.entrar_sala_async(digitado, _apelido())
	if g != _geracao:
		return
	ocupado = ""
	if ok:
		sala = p2p.sala.duplicate(true)
		digitado = ""
	else:
		erro = p2p.erro_ultimo if p2p.erro_ultimo != "" else "Não foi possível entrar na sala."
	mudou.emit()

func _comecar(oque: String) -> int:
	_geracao += 1
	ocupado = oque
	erro = ""
	sem_rede = false
	mudou.emit()
	return _geracao

func sair() -> void:
	if not dentro():
		return
	fechar()
	var p2p := _p2p()
	if p2p:
		p2p.sair_sala_async()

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
	var p2p := _p2p()
	if p2p == null:
		return
	_comecar("iniciar")
	if not p2p.iniciar_partida_anfitriao():
		ocupado = ""
		erro = "Não foi possível iniciar a partida."
		mudou.emit()

func _ao_lobby_mudou() -> void:
	var p2p := _p2p()
	if p2p == null:
		return
	if p2p.ativo and not p2p.sala.is_empty():
		sala = p2p.sala.duplicate(true)
		sem_rede = false
		mudou.emit()
	elif dentro():
		fechar(p2p.erro_ultimo)

func _ao_partida_iniciada(partida: Dictionary) -> void:
	sala = {}
	ocupado = ""
	iniciou.emit(partida)
