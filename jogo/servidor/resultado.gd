## Regras de fim (20 pontos ou 12 min), estatisticas por assento, ranking e o POST /finish do backend.
extends Node

const MIN_HUMANOS_RANK := 3 # carros com jogador humano para a partida valer trofeus (o backend decide o mesmo)
var alvo_pontos := 20
var pontos_abate := 2
var pontos_morte := 1
var duracao_s := 720.0
var url := ""
var tempo := 0.0 # s de mundo (conta a partir do primeiro jogador)
var assentos := {} # [car, role] -> estatisticas do assento
var bots := {} # [car, role] -> bool
var visuais := {} # car -> {"modelo", "skin"} que o motorista humano usou (maestria do perfil)

func configurar(regras: Variant, participantes: Array, finish_url: String) -> void:
	if regras is Dictionary:
		alvo_pontos = int(regras.get("alvo_pontos", alvo_pontos))
		pontos_abate = int(regras.get("pontos_abate", pontos_abate))
		pontos_morte = int(regras.get("pontos_morte", pontos_morte))
		duracao_s = float(regras.get("duracao_s", duracao_s))
	url = finish_url
	for p in participantes:
		var chave := [int(p.get("car", -1)), str(p.get("role", "driver"))]
		assentos[chave] = {"kills": 0, "deaths": 0, "distance_m": 0.0, "damage_dealt": 0.0, "damage_healed": 0.0, "orbs_collected": 0}
		bots[chave] = p.get("bot", false) == true

## No duo, arma e do atirador humano; batida e dentada, de quem dirige.
func _quem(car: int, arma: String) -> Array:
	var atirador := [car, "gunner"]
	if not arma in ["batida", "dentes"] and assentos.has(atirador) and not bots[atirador]:
		return atirador
	return [car, "driver"]

func _somar(chave: Array, campo: String, valor: float) -> void:
	if assentos.has(chave):
		assentos[chave][campo] += valor

## Os dois ocupantes do carro (mortes e distancia contam para ambos).
func _somar_carro(car: int, campo: String, valor: float) -> void:
	for papel in ["driver", "gunner"]:
		_somar([car, papel], campo, valor)

func abate(autor: int, vitima: int, arma: String) -> void:
	_somar_carro(vitima, "deaths", 1)
	if autor != vitima:
		_somar(_quem(autor, arma), "kills", 1)

func dano(autor: int, vitima: int, valor: float, arma: String) -> void:
	if autor != vitima:
		_somar(_quem(autor, arma), "damage_dealt", valor)

func cura(car: int, valor: float) -> void:
	_somar([car, "driver"], "damage_healed", valor)

func andou(car: int, metros: float) -> void:
	_somar_carro(car, "distance_m", metros)

func esfera(car: int) -> void:
	_somar([car, "driver"], "orbs_collected", 1)

func saldo(linha: Dictionary) -> int:
	return pontos_abate * int(linha.kills) - pontos_morte * int(linha.deaths)

## Uma linha por carro, ja em ordem: saldo, depois menos mortes, depois mais dano.
func ranking() -> Array:
	var carros := {}
	for chave in assentos:
		var car: int = chave[0]
		if not carros.has(car):
			carros[car] = {"car": car, "bot": true, "kills": 0, "deaths": 0, "dano": 0.0}
		var l: Dictionary = carros[car]
		var s: Dictionary = assentos[chave]
		l.bot = l.bot and bots[chave]
		l.kills += s.kills
		l.deaths = maxi(l.deaths, s.deaths)
		l.dano += s.damage_dealt
	var linhas := carros.values()
	for l in linhas:
		l.saldo = saldo(l)
		l.dano = roundi(l.dano)
		l.kills = int(l.kills)
		l.deaths = int(l.deaths)
	linhas.sort_custom(func(a, b):
		if a.saldo != b.saldo:
			return a.saldo > b.saldo
		if a.deaths != b.deaths:
			return a.deaths < b.deaths
		return a.dano > b.dano)
	for i in linhas.size():
		var l: Dictionary = linhas[i]
		var empate: bool = i > 0 and l.saldo == linhas[i - 1].saldo and l.deaths == linhas[i - 1].deaths and l.dano == linhas[i - 1].dano
		l.pos = linhas[i - 1].pos if empate else i + 1
	return linhas

## A partida conta para o rank?
func vale_rank() -> bool:
	return ranking().filter(func(l): return not l.bot).size() >= MIN_HUMANOS_RANK

## "alvo", "tempo" ou "" (segue a partida).
func motivo_de_fim() -> String:
	for l in ranking():
		if l.saldo >= alvo_pontos:
			return "alvo"
	return "tempo" if tempo >= duracao_s else ""

func corpo_finish() -> Dictionary:
	var lista := []
	for chave in assentos:
		var s: Dictionary = assentos[chave]
		var item := {"car_index": chave[0], "role": chave[1], "kills": int(s.kills), "deaths": int(s.deaths), "distance_m": roundi(s.distance_m),
			"damage_dealt": roundi(s.damage_dealt), "damage_healed": roundi(s.damage_healed), "orbs_collected": int(s.orbs_collected)}
		if chave[1] == "driver" and not bots[chave] and visuais.has(chave[0]):
			item["car_model"] = int(visuais[chave[0]].modelo)
			item["skin"] = str(visuais[chave[0]].skin)
		lista.append(item)
	return {"participants": lista}

## Envia o resultado (idempotente no backend, entao pode repetir). Devolve true se ficou gravado.
func enviar() -> bool:
	var chave := OS.get_environment("MATCH_SERVER_TOKEN")
	if url == "" or chave == "":
		print("SERVIDOR_FINISH sem url ou sem MATCH_SERVER_TOKEN: resultado nao enviado")
		return false
	for tentativa in 4:
		var req := HTTPRequest.new()
		req.timeout = 8.0
		add_child(req)
		var codigo := 0
		if req.request(url, ["Content-Type: application/json", "Authorization: Bearer " + chave], HTTPClient.METHOD_POST, JSON.stringify(corpo_finish())) == OK:
			var r: Array = await req.request_completed
			if r[0] == HTTPRequest.RESULT_SUCCESS:
				codigo = r[1]
		req.queue_free()
		print("SERVIDOR_FINISH tentativa=%d codigo=%d" % [tentativa + 1, codigo])
		if codigo >= 200 and codigo < 300:
			return true
		if codigo >= 400 and codigo < 500: # recusado: repetir nao muda
			return false
		await get_tree().create_timer(1.0 + tentativa * 2.0).timeout
	return false
