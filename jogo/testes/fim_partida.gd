## Etapa 3: a partida acaba no saldo alvo ou no tempo, o /finish leva um item por participante e os aparelhos recebem o placar.
extends "res://testes/servidor.gd"

var http := TCPServer.new()
var pedidos: Array = []
var _conexoes: Array = []
var _fixar := false

## Backend de mentira: responde 503 na primeira chamada e 200 depois.
func _atender_http() -> void:
	while http.is_connection_available():
		_conexoes.append({"tcp": http.take_connection(), "buf": PackedByteArray()})
	for c in _conexoes.duplicate():
		c.tcp.poll()
		var n: int = c.tcp.get_available_bytes()
		if n > 0:
			c.buf.append_array(c.tcp.get_partial_data(n)[1])
		var txt: String = c.buf.get_string_from_utf8()
		var corte := txt.find("\r\n\r\n")
		if corte < 0:
			continue
		var corpo: Variant = JSON.parse_string(txt.substr(corte + 4))
		if not corpo is Dictionary:
			continue
		pedidos.append({"cab": txt.left(corte), "corpo": corpo, "texto": txt.substr(corte + 4)})
		var codigo := "503 Unavailable" if pedidos.size() == 1 else "200 OK"
		c.tcp.put_data(("HTTP/1.1 %s\r\nContent-Length: 2\r\nConnection: close\r\n\r\n{}" % codigo).to_utf8_buffer())
		_conexoes.erase(c)

func _partida(regras: Dictionary, participantes: Array, motivo: String) -> void:
	pedidos.clear()
	clientes.clear()
	var porta_http := porta + 7000
	http.stop()
	http.listen(porta_http, "127.0.0.1")
	DirAccess.remove_absolute(arq_log)
	if not await _subir(2, {"vazio_s": 5, "bases": [0, 0], "participantes": participantes, "nivel_bots": "ultra", "regras": regras,
			"finish_url": "http://127.0.0.1:%d/v1/service/matches/x/finish" % porta_http}):
		ver(false, "servidor pronto")
		return
	var a := conectar("tok-0", PARTIDA, "&modelo=2&skin=night_city")
	var b := conectar("tok-1", PARTIDA, "&modelo=2")
	await esperar(func(): return a.snaps > 0 and b.snaps > 0, 8.0)
	if motivo == "alvo":
		a.comando = {"tiro": true}
	if participantes.any(func(p): return p.get("bot", false)):
		ver("SERVIDOR_BOTS nivel=ultra" in FileAccess.get_file_as_string(arq_log), "bots no nivel que o backend pede (ultra)")
	var fim := func(c: Cliente) -> Array: return c.eventos.filter(func(e): return e.type == "fim")
	var registro := func(c: Cliente) -> Array: return c.eventos.filter(func(e): return e.type == "registro")
	var chegou := await esperar(func():
		_atender_http()
		return not registro.call(a).is_empty() and not registro.call(b).is_empty(), 40.0)
	ver(chegou, "%s: os dois recebem placar e registro" % motivo)
	if not chegou:
		print(FileAccess.get_file_as_string(arq_log))
		return
	var placar: Dictionary = fim.call(a)[0].data
	ver(placar.motivo == motivo and str(placar.linhas) == str(fim.call(b)[0].data.linhas), "%s: mesmo placar final nos dois aparelhos" % motivo)
	ver(pedidos.size() == 2 and registro.call(a)[0].data.ok, "%s: /finish repetido apos 503 e aceito" % motivo)
	ver("Authorization: Bearer segredo-de-teste" in pedidos.back().cab, "%s: usa o token de servico" % motivo)
	var decimal := RegEx.create_from_string("\\d\\.\\d")
	ver(decimal.search(pedidos.back().texto) == null, "%s: /finish so leva numeros inteiros" % motivo)
	var itens: Array = pedidos.back().corpo.participants
	ver(itens.size() == participantes.size(), "%s: um item por participante (%d)" % [motivo, itens.size()])
	var visual := func(i: Dictionary) -> Array: return [i.get("car_model"), i.get("skin")]
	ver(itens.all(func(i): return visual.call(i) == ([null, null] if i.role == "gunner" or int(i.car_index) == 2 else [2.0, ["night_city", "padrao"][int(i.car_index)]])),
		"%s: carro e skin de cada motorista humano, sem bots nem atirador" % motivo)
	print(motivo, " placar ", placar.linhas, " finish ", itens)
	if motivo == "alvo":
		var lider: Dictionary = placar.linhas[0]
		ver(int(lider.car) == 0 and int(lider.saldo) >= 2 and int(lider.pos) == 1, "alvo: vence o maior saldo")
		var atirou: Array = itens.filter(func(i): return int(i.car_index) == 0 and i.role == "driver")
		ver(int(atirou[0].kills) == 1 and float(atirou[0].damage_dealt) > 0.0, "alvo: abate e dano do carro 0")
	await esperar(func(): return not OS.is_process_running(pid), 8.0)
	ver(not OS.is_process_running(pid), "%s: processo encerra sozinho" % motivo)
	var log_txt := FileAccess.get_file_as_string(arq_log)
	ver(not "SCRIPT ERROR" in log_txt and not "segredo-de-teste" in log_txt, "%s: sem erro de script e sem token no log" % motivo)

func _testar() -> void:
	OS.set_environment("MATCH_SERVER_TOKEN", "segredo-de-teste")
	var dois := [{"car": 0, "role": "driver", "bot": false}, {"car": 1, "role": "driver", "bot": false}]
	await _partida({"alvo_pontos": 2, "pontos_abate": 2, "pontos_morte": 1, "duracao_s": 60}, dois, "alvo")
	await _partida({"alvo_pontos": 20, "pontos_abate": 2, "pontos_morte": 1, "duracao_s": 4},
		dois + [{"car": 2, "role": "driver", "bot": true}, {"car": 0, "role": "gunner", "bot": true}], "tempo")
