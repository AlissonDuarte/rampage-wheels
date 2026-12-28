## Perfil, saldos, missoes diarias e bonus de login, direto do backend. Sem rede ou com rota antiga (404) fica vazio:
## o menu mostra "indisponivel" e segue funcionando.
extends Node

signal mudou

const Online := preload("res://scripts/online.gd")
const Perfil := preload("res://scripts/perfil.gd")
const MenuRank := preload("res://scripts/menu_rank.gd")

## Testes: func(metodo, rota[, corpo]) -> {"ok", "codigo", "dados"} no lugar do servidor.
static var falso := Callable()
static var rede_em_teste := false # testes com servidor local de mentira

var url := Online.URL_PADRAO
var saldos := {} # moeda -> saldo; vazio = indisponivel
var daily := {} # resposta de GET /v1/daily; vazio = indisponivel
var rank := {} # resposta de GET /v1/rank; vazio = indisponivel
var perfil := {} # resposta de GET /v1/profile; vazio = ainda nao veio
var estado_perfil := "" # "", "carregando", "ok" ou "falhou"
var historico := [] # ultimas partidas (GET /v1/profile/history)
var estado_historico := ""
var trocando_avatar := ""
var carregando := false
var resgatando := ""
var erro := "" # do ultimo resgate
var _online: Node
var _geracao := 0 # muda ao sair da conta: respostas pedidas antes sao descartadas

func _ready() -> void:
	_online = Online.new()
	add_child(_online)

func _pedir(metodo: int, rota: String, corpo: Variant = null) -> Dictionary:
	var nada := {"ok": false, "codigo": 0, "dados": null}
	if falso.is_valid():
		return await (falso.call(metodo, rota) if corpo == null else falso.call(metodo, rota, corpo))
	if Perfil.arquivo != "user://perfil.cfg" and not rede_em_teste: # testes e ferramentas nunca criam conta no servidor de verdade
		return nada
	_online.url = url
	if not await _online.entrar():
		return nada
	return await _online._http(metodo, rota, corpo)

## Sem conta: nada de saldos nem missoes.
func esquecer() -> void:
	_geracao += 1
	carregando = false
	saldos = {}
	daily = {}
	rank = {}
	perfil = {}
	estado_perfil = ""
	historico = []
	estado_historico = ""
	trocando_avatar = ""
	erro = ""

func atualizar() -> void:
	if carregando:
		return
	carregando = true
	var g := _geracao
	var w := await _pedir(HTTPClient.METHOD_GET, "/v1/wallet")
	var d: Dictionary = await _pedir(HTTPClient.METHOD_GET, "/v1/daily") if w.codigo != 0 else w
	var k: Dictionary = await _pedir(HTTPClient.METHOD_GET, "/v1/rank") if w.codigo != 0 else w
	if g != _geracao:
		return
	saldos = _ler_saldos(w.dados) if w.ok else {}
	daily = d.dados if d.ok and d.dados is Dictionary and d.dados.get("login") is Dictionary and d.dados.get("missions") is Array else {}
	rank = k.dados if k.ok and MenuRank.valido(k.dados) else {}
	carregando = false
	mudou.emit()
	if perfil.is_empty() and w.codigo != 0: # a foto escolhida aparece no cartao da tela inicial
		carregar_perfil()

## Perfil do jogador. O que ja estava na tela fica ate chegar o novo; falha so aparece se nao ha nada para mostrar.
func carregar_perfil() -> void:
	if estado_perfil == "carregando":
		return
	estado_perfil = "carregando"
	var g := _geracao
	var r := await _pedir(HTTPClient.METHOD_GET, "/v1/profile")
	if g != _geracao:
		return
	var bom: bool = r.ok and r.dados is Dictionary and r.dados.has("nickname")
	estado_perfil = "ok" if bom else "falhou"
	if bom:
		perfil = r.dados
	mudou.emit()

func carregar_historico() -> void:
	if estado_historico == "carregando":
		return
	estado_historico = "carregando"
	var g := _geracao
	var r := await _pedir(HTTPClient.METHOD_GET, "/v1/profile/history?limit=20")
	if g != _geracao:
		return
	var bom: bool = r.ok and r.dados is Dictionary and r.dados.get("matches") is Array
	estado_historico = "ok" if bom else "falhou"
	if bom:
		historico = r.dados.matches.filter(func(p): return p is Dictionary)
	mudou.emit()

func trocar_avatar(id: String) -> bool:
	if trocando_avatar != "":
		return false
	trocando_avatar = id
	erro = ""
	mudou.emit()
	var g := _geracao
	var r := await _pedir(HTTPClient.METHOD_POST, "/v1/profile/avatar", {"avatar": id})
	if g != _geracao:
		return false
	trocando_avatar = ""
	if r.ok:
		perfil["avatar"] = id
	else:
		erro = "Não deu para trocar a foto. Tente de novo."
	mudou.emit()
	return r.ok

static func _ler_saldos(dados: Variant) -> Dictionary:
	var s := {}
	if dados is Dictionary and dados.get("wallets") is Array:
		for c in dados.wallets:
			if c is Dictionary:
				s[str(c.get("currency", ""))] = int(c.get("balance", 0))
	return s

func login() -> Dictionary:
	return daily.get("login", {})

func missoes() -> Array:
	return daily.get("missions", []).filter(func(m): return m is Dictionary)

static func pronta(m: Dictionary) -> bool:
	return not bool(m.get("claimed", false)) and int(m.get("progress", 0)) >= int(m.get("target", 1))

func bonus_pendente() -> bool:
	return not daily.is_empty() and not bool(login().get("claimed", true))

func ha_premio() -> bool:
	return bonus_pendente() or missoes().any(pronta)

func resgatar_bonus() -> void:
	await _resgatar("login", "/v1/daily/login/claim")

func resgatar_missao(id: String) -> void:
	await _resgatar(id, "/v1/daily/missions/%s/claim" % id.uri_encode())

## Reporta progresso de partida (salas P2P ou bots) para as missoes diarias, com limite diario no backend.
func reportar_partida(abates: int, esferas: int) -> bool:
	var r := await _pedir(HTTPClient.METHOD_POST, "/v1/daily/missions/report", {
		"matches": 1,
		"kills": maxi(abates, 0),
		"orbs": maxi(esferas, 0),
	})
	return r.ok

func _resgatar(quem: String, rota: String) -> void:
	if resgatando != "":
		return
	resgatando = quem
	erro = ""
	mudou.emit()
	var r := await _pedir(HTTPClient.METHOD_POST, rota)
	if r.ok and r.dados is Dictionary:
		var novos := _ler_saldos(r.dados)
		if not novos.is_empty():
			saldos = novos
		if quem == "login" and daily.get("login") is Dictionary:
			daily.login.claimed = true
		for m in missoes():
			if str(m.get("id", "")) == quem:
				m.claimed = true
	elif r.codigo == 409: # ja resgatado ou incompleta: vale o que o servidor diz
		await atualizar()
	else:
		erro = "Não deu para resgatar. Tente de novo."
	resgatando = ""
	mudou.emit()
