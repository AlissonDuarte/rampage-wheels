## Regras das salas contra um backend DE VERDADE rodando neste PC (cria contas; nunca aponte para producao).
## Sem servidor de partida ligado (as partidas criadas aqui nao sao jogadas). Backend: backend/docs/TESTE_LOCAL.md.
## godot --headless --path jogo --script res://testes/salas_real.gd -- --servidor=http://127.0.0.1:8081 --servico=<MATCH_SERVER_TOKEN>
extends SceneTree

const Online := preload("res://scripts/online.gd")
const Salas := preload("res://scripts/salas.gd")

var falhas := 0
var url := ""
var servico := ""
var lote := "%x" % (Time.get_unix_time_from_system() as int)

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	falhas += 0 if ok else 1

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--servidor="):
			url = a.get_slice("=", 1)
		elif a.begins_with("--servico="):
			servico = a.substr(10)
	if not url.begins_with("http://127.0.0.1:"):
		print("FALHA so roda contra um backend local")
		quit(1)
		return
	_rodar.call_deferred()

func _cliente(nome: String) -> Node:
	var on := Online.new()
	on.arquivo = "user://salas_real_%s_%s.cfg" % [lote, nome]
	root.add_child(on)
	on.url = url
	var e: String = await on.autenticar(true, "%s_%s" % [nome, lote], "senha-de-teste-1")
	if e != "":
		ver(false, "criar conta %s: %s" % [nome, e])
	var s := Salas.new()
	s.online = on
	root.add_child(s)
	s.iniciou.connect(func(p): s.set_meta("partida", p))
	return s

func _pedir(s: Node, metodo: int, rota: String, corpo = null) -> Dictionary:
	return await s.online._http(metodo, rota, corpo)

func _ate(cond: Callable, seg := 8.0) -> bool:
	var fim := Time.get_ticks_msec() + seg * 1000.0
	while Time.get_ticks_msec() < fim and not cond.call():
		await process_frame
	return cond.call()

## O limite de tentativas do servidor vale por IP e aqui todos saem do mesmo: espera e repete.
func _entrar(s: Node, cod: String) -> void:
	for i in 20:
		await s.entrar(cod)
		if not s.erro.begins_with("Muitas tentativas"):
			return
		await create_timer(3.0).timeout

func _saldos(s: Node) -> Dictionary:
	var p := await _pedir(s, HTTPClient.METHOD_GET, "/v1/profile")
	var w := await _pedir(s, HTTPClient.METHOD_GET, "/v1/wallet")
	var r := {"xp": int(p.dados.get("xp", 0))}
	for c in w.dados.wallets:
		r[c.currency] = int(c.balance)
	return r

func _encerrar(m: Dictionary) -> int:
	var l := []
	for p in m.participants:
		l.append({"car_index": p.car_index, "role": p.role, "kills": 5 - int(p.car_index), "deaths": int(p.car_index), "distance_m": 1500, "damage_dealt": 900 - 100 * int(p.car_index), "damage_healed": 50, "orbs_collected": 3})
	var req := HTTPRequest.new()
	root.add_child(req)
	req.request("%s/v1/service/matches/%s/finish" % [url, m.id], ["Content-Type: application/json", "Authorization: Bearer " + servico], HTTPClient.METHOD_POST, JSON.stringify({"participants": l}))
	var r: Array = await req.request_completed
	req.queue_free()
	return r[1]

func _ganho(antes: Dictionary, depois: Dictionary) -> Dictionary:
	var g := {}
	for k in depois:
		g[k] = depois[k] - int(antes.get(k, 0))
	return g

func _rodar() -> void:
	var a := await _cliente("ana")
	var b := await _cliente("bia")
	var c := await _cliente("caio")

	# ---- as 48 combinacoes das 5 opcoes, com 1 jogador
	var ruins := []
	var feitas := 0
	for bots in [true, false]:
		for dif in ["easy", "normal", "hard"]:
			for modo in ["solo", "duo"]:
				for minimo in range(2, 6):
					feitas += 1
					Salas.opcoes = {"mode": modo, "arena": "parque_do_deserto", "fill_bots": bots, "bot_difficulty": dif, "min_cars": minimo}
					var quem := "%s %s %s min %d" % ["bots" if bots else "sem bots", dif, modo, minimo]
					await a.criar()
					var s: Dictionary = a.sala
					if not a.dentro() or s.mode != modo or s.fill_bots != bots or s.bot_difficulty != dif or int(s.min_cars) != minimo or s.arena != "parque_do_deserto" or int(s.max_cars) != 5 or not a.sou_dono() or a.jogadores().size() != 1:
						ruins.append(quem + " criar: " + a.erro)
						continue
					if bots:
						a.remove_meta("partida") if a.has_meta("partida") else null
						await a.iniciar()
						if not a.has_meta("partida"):
							ruins.append(quem + " iniciar: " + a.erro)
							a.sair()
							continue
						var m: Dictionary = a.get_meta("partida")
						var g: Array = m.participants
						var carros := {}
						for p in g:
							carros[int(p.car_index)] = true
						var por_carro := 2 if modo == "duo" else 1
						if carros.size() != minimo or g.size() != minimo * por_carro or g.filter(func(p): return not p.is_bot).size() != 1 or m.arena != "parque_do_deserto" or m.bot_difficulty != dif or m.ranked or not m.custom or m.mode != modo:
							ruins.append(quem + " partida: " + str(m))
					else:
						var cod: String = a.codigo()
						var bloqueado: bool = a.falta() != ""
						var r := await _pedir(a, HTTPClient.METHOD_POST, "/v1/rooms/%s/start" % cod)
						if not bloqueado or r.codigo != 422:
							ruins.append("%s sem jogadores: local '%s', servidor %d" % [quem, a.falta(), r.codigo])
						var sai := await _pedir(a, HTTPClient.METHOD_POST, "/v1/rooms/%s/leave" % cod)
						if not sai.ok or not sai.dados.closed:
							ruins.append(quem + " fechar")
						a.fechar()
	ver(ruins.is_empty(), "%d combinacoes das opcoes: criar, completar com bots ate o minimo ou bloquear %s" % [feitas, "\n".join(ruins)])

	# ---- campos que o cliente nao decide
	for extra in [{"duration_s": 9999}, {"target_score": 1}, {"kill_points": 50}, {"match_size": 20}, {"ranked": true}]:
		var corpo: Dictionary = Salas.opcoes.duplicate()
		corpo.merge(extra)
		var r := await _pedir(a, HTTPClient.METHOD_POST, "/v1/rooms", corpo)
		ver(r.codigo == 400, "campo extra %s: %d %s" % [extra.keys()[0], r.codigo, r.dados.error if r.dados else ""])
	for troca in [{"min_cars": 1}, {"min_cars": 6}, {"arena": "lua"}, {"mode": "trio"}, {"bot_difficulty": "ultra"}]:
		var corpo: Dictionary = Salas.opcoes.duplicate()
		corpo.merge(troca, true)
		var r := await _pedir(a, HTTPClient.METHOD_POST, "/v1/rooms", corpo)
		ver(r.codigo == 400, "valor invalido %s: %d %s" % [troca, r.codigo, r.dados.error if r.dados else ""])

	# ---- codigo, convidado, dono, sair
	Salas.opcoes = {"mode": "solo", "arena": "parque_do_deserto", "fill_bots": false, "bot_difficulty": "normal", "min_cars": 3}
	await a.criar()
	var cod: String = a.codigo()
	await _entrar(b, "ZZZZZZ")
	ver(b.erro == "Código inválido ou sala fechada." and not b.dentro(), "codigo invalido: " + b.erro)
	await _entrar(b, " %s-%s " % [cod.left(3).to_lower(), cod.right(3).to_lower()])
	ver(b.dentro() and b.codigo() == cod and not b.sou_dono(), "bia entra com o codigo da ana (minusculas, espaco e hifen)")
	ver(await _ate(func(): return a.jogadores().size() == 2), "ana ve bia no lobby")
	ver(a.falta() == "Precisa de mais jogadores: 2 de 3", "2 de 3 sem bots: " + a.falta())
	var r := await _pedir(a, HTTPClient.METHOD_POST, "/v1/rooms/%s/start" % cod)
	ver(r.codigo == 422, "servidor tambem bloqueia: %d %s" % [r.codigo, r.dados.error])
	r = await _pedir(b, HTTPClient.METHOD_POST, "/v1/rooms/%s/start" % cod)
	ver(r.codigo == 403, "convidado nao inicia: %d %s" % [r.codigo, r.dados.error])
	r = await _pedir(c, HTTPClient.METHOD_GET, "/v1/rooms/" + cod)
	ver(r.codigo == 404, "quem esta fora nao ve a sala: %d" % r.codigo)
	b.sair()
	ver(await _ate(func(): return a.jogadores().size() == 1), "convidado sai e o dono ve")
	await _entrar(b, cod)
	a.sair()
	ver(await _ate(func(): return b.sou_dono() and b.jogadores().size() == 1), "dono sai: bia vira dona")
	# fila
	await b.online.buscar()
	ver(b.online.estado == "fila", "bia entra na fila (%s)" % b.online.mensagem)
	ver(await _ate(func(): return not b.dentro()), "entrar na fila tira da sala, que fica vazia")
	await _entrar(c, cod)
	ver(not c.dentro() and c.erro == "Código inválido ou sala fechada.", "sala vazia fechou: " + c.erro)
	r = await _pedir(b, HTTPClient.METHOD_POST, "/v1/rooms", Salas.opcoes)
	ver(r.codigo == 409, "na fila o servidor recusa sala: %d %s" % [r.codigo, r.dados.error])
	await b.criar()
	ver(b.dentro(), "o jogo cancela a fila e cria: " + b.erro)
	# criar outra tira da anterior
	var velha: String = b.codigo()
	b.fechar()
	await b.criar()
	r = await _pedir(b, HTTPClient.METHOD_GET, "/v1/rooms/" + velha)
	ver(b.dentro() and r.codigo == 404, "criar outra sala fecha a anterior")
	b.sair()

	# ---- sala cheia (solo 5) e ja iniciada
	var gente: Array = [a, b, c]
	for nome in ["d", "e", "f"]:
		gente.append(await _cliente(nome + "__"))
	Salas.opcoes.min_cars = 2
	await a.criar()
	cod = a.codigo()
	for i in range(1, 5):
		await _entrar(gente[i], cod)
	ver(await _ate(func(): return a.jogadores().size() == 5), "5 jogadores na sala")
	var f: Node = gente[5]
	await _entrar(f, cod)
	ver(f.erro == "A sala está cheia.", "sala cheia: " + f.erro)
	await a.iniciar()
	var chegaram := await _ate(func(): return gente.slice(0, 5).all(func(s): return s.has_meta("partida") and s.get_meta("partida").participants.size() == 5))
	var ids := {}
	var fichas := {}
	for s in gente.slice(0, 5):
		if s.has_meta("partida"):
			ids[s.get_meta("partida").id] = true
			fichas[s.get_meta("partida").get("server_token", "")] = true
	ver(chegaram and ids.size() == 1 and fichas.size() == 5 and not fichas.has(""), "dono inicia sem bots: os 5 recebem a mesma partida, cada um com o proprio token")
	var ms: Dictionary = a.get_meta("partida")
	ver(not JSON.stringify(ms.participants).contains("token"), "tokens dos outros nao vazam")
	await _entrar(f, cod)
	ver(f.erro == "A partida desta sala já foi iniciada.", "sala ja iniciada: " + f.erro)
	r = await _pedir(a, HTTPClient.METHOD_POST, "/v1/rooms/%s/leave" % cod)
	ver(r.codigo == 409, "nao da para sair depois de iniciada: %d" % r.codigo)

	# ---- pontos: a mesma partida de 5 humanos pela sala e pela fila
	if servico != "":
		var antes := []
		for s in gente.slice(0, 5):
			antes.append(await _saldos(s))
		ver(not ms.ranked and ms.custom, "partida de sala: ranked falso")
		ver(await _encerrar(ms) == 200, "partida de sala encerra")
		var sala := {}
		for i in 5:
			sala[_carro(ms, gente[i])] = _ganho(antes[i], await _saldos(gente[i]))
			antes[i] = await _saldos(gente[i])
		for s in gente.slice(0, 5):
			s.online.buscar()
		var formou := await _ate(func(): return gente.slice(0, 5).all(func(s): return s.online.estado == "pareado"), 25.0)
		var mf: Dictionary = a.online.partida
		ver(formou and mf.participants.filter(func(p): return not p.is_bot).size() == 5 and mf.ranked, "fila com 5 humanos: vale trofeus")
		if formou and mf.participants.size() == 5:
			ver(await _encerrar(mf) == 200, "partida da fila encerra")
			var iguais := true
			for i in 5:
				var g := _ganho(antes[i], await _saldos(gente[i]))
				var s: Dictionary = sala[_carro(mf, gente[i])]
				print("      carro %d  sala %s  fila %s" % [_carro(mf, gente[i]), s, g])
				iguais = iguais and s.xp == g.xp and s.coins == g.coins and int(s.get("trophies", 0)) == 0
			ver(iguais, "sala pontua XP e moedas igual a fila e nao mexe em trofeus")

	# ---- duo impar
	Salas.opcoes = {"mode": "duo", "arena": "parque_do_deserto", "fill_bots": false, "bot_difficulty": "hard", "min_cars": 2}
	for s in [a, b, c]:
		s.online.cancelar()
		s.remove_meta("partida")
	await a.criar()
	cod = a.codigo()
	await _entrar(b, cod)
	await _entrar(c, cod)
	await _ate(func(): return a.jogadores().size() == 3)
	r = await _pedir(a, HTTPClient.METHOD_POST, "/v1/rooms/%s/start" % cod)
	ver(a.falta() != "" and r.codigo == 422, "duo com 3 sem bots: '%s' / %d %s" % [a.falta(), r.codigo, r.dados.error])
	for s in [c, b, a]:
		s.sair()
		await create_timer(0.5).timeout
	Salas.opcoes.fill_bots = true
	await a.criar()
	cod = a.codigo()
	await _entrar(b, cod)
	await _entrar(c, cod)
	await _ate(func(): return a.jogadores().size() == 3)
	await a.iniciar()
	await _ate(func(): return [a, b, c].all(func(s): return s.has_meta("partida")))
	var md: Dictionary = a.get_meta("partida", {})
	var papeis := []
	for p in md.get("participants", []):
		papeis.append("%d%s%s" % [int(p.car_index), p.role.left(1), "b" if p.is_bot else ""])
	papeis.sort()
	ver(papeis == ["0d", "0g", "1d", "1gb"], "duo com 3 e bots: bot completa a dupla %s" % [papeis])

	# ---- limite de tentativas
	var veio := false
	for i in 15:
		await f.entrar("ZZZZZZ")
		veio = veio or f.erro.begins_with("Muitas tentativas")
	ver(veio, "limite de tentativas de codigo: " + f.erro)

	for arq in DirAccess.get_files_at("user://"):
		if arq.begins_with("salas_real_" + lote):
			DirAccess.remove_absolute("user://" + arq)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

func _carro(m: Dictionary, s: Node) -> int:
	for p in m.participants:
		if str(p.get("user_id", "")) == s.online.meu_id:
			return int(p.car_index)
	return -1
