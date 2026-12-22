## Saldos, missoes diarias e bonus de login, direto do backend. Sem rede ou com rota antiga (404) fica vazio:
## o menu mostra "indisponivel" e segue funcionando.
extends Node

signal mudou

const Online := preload("res://scripts/online.gd")
const Perfil := preload("res://scripts/perfil.gd")
const MenuRank := preload("res://scripts/menu_rank.gd")

## Testes: func(metodo, rota) -> {"ok", "codigo", "dados"} no lugar do servidor.
static var falso := Callable()
static var rede_em_teste := false # testes com servidor local de mentira

var url := Online.URL_PADRAO
var saldos := {} # moeda -> saldo; vazio = indisponivel
var daily := {} # resposta de GET /v1/daily; vazio = indisponivel
var rank := {} # resposta de GET /v1/rank; vazio = indisponivel
var carregando := false
var resgatando := ""
var erro := "" # do ultimo resgate
var _online: Node
var _geracao := 0 # muda ao sair da conta: respostas pedidas antes sao descartadas

func _ready() -> void:
	_online = Online.new()
	add_child(_online)

func _pedir(metodo: int, rota: String) -> Dictionary:
	var nada := {"ok": false, "codigo": 0, "dados": null}
	if falso.is_valid():
		return await falso.call(metodo, rota)
	if Perfil.arquivo != "user://perfil.cfg" and not rede_em_teste: # testes e ferramentas nunca criam conta no servidor de verdade
		return nada
	_online.url = url
	if not await _online.entrar():
		return nada
	return await _online._http(metodo, rota)

## Sem conta: nada de saldos nem missoes.
func esquecer() -> void:
	_geracao += 1
	carregando = false
	saldos = {}
	daily = {}
	rank = {}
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
