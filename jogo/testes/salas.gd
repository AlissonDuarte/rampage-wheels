## Salas personalizadas contra um servidor de mentira que segue o contrato (/v1/rooms), com um segundo cliente de verdade.
## godot --headless --path jogo --script res://testes/salas.gd [-- --perfil-mobile --toque]
## Com janela e --fotos=<pasta> salva as telas.
extends "res://testes/conta.gd"

const Salas := preload("res://scripts/salas.gd")

class Mock extends Servidor:
	var porta := 0
	var salas := {} # codigo -> sala
	var corpo_criar := {}
	var na_fila := {} # nome -> true
	var limite := false # 429 no join
	var no_ar := true: # false = ninguem escuta na porta
		set(v):
			no_ar = v
			if v:
				tcp.listen(porta, "127.0.0.1")
			else:
				tcp.stop()

	func _ready() -> void:
		no_ar = true

	func conta(nome: String) -> void:
		refresh["r-" + nome] = nome

	func jogador(nome: String) -> Dictionary:
		return {"id": "id-" + nome, "name": nome, "car": 0}

	func _tem(s: Dictionary, id: String) -> bool:
		return s.players.any(func(p): return p.id == id)

	func _rota(metodo: String, rota: String, d: Variant, auth: String) -> Array:
		if rota == "/healthz":
			return [200, {}]
		if rota.begins_with("/v1/matchmaking/"):
			if rota.ends_with("/join"):
				na_fila[acessos.get(auth, "")] = true
			elif rota.ends_with("/cancel"):
				na_fila.erase(acessos.get(auth, ""))
			return [200, {"status": "queued"}]
		if not rota.begins_with("/v1/rooms"):
			return super(metodo, rota, d, auth)
		pedidos.append(metodo + " " + rota)
		if not acessos.has(auth):
			return [401, {"error": "token inválido ou expirado"}]
		var nome: String = acessos[auth]
		var id := "id-" + nome
		if rota == "/v1/rooms" and na_fila.has(nome):
			return [409, {"error": "Você está na fila de partida."}]
		if rota == "/v1/rooms":
			corpo_criar = d
			n += 1
			var cod := "ABC2%s%s" % ["DEFGHJKMNP"[n / 10 % 10], "DEFGHJKMNP"[n % 10]]
			var s: Dictionary = d.duplicate()
			s.merge({"code": cod, "host_id": id, "max_cars": 5, "state": "lobby", "players": [jogador(nome)]})
			salas[cod] = s
			return [201, {"code": cod, "room": s}]
		if rota == "/v1/rooms/join":
			if limite:
				return [429, {"error": "muitas tentativas"}]
			var alvo: Variant = salas.get(d.code)
			if alvo == null:
				return [404, {"error": "código inválido ou expirado"}]
			if alvo.state != "lobby":
				return [409, {"error": "sala já iniciada"}]
			if alvo.players.size() >= alvo.max_cars * (2 if alvo.mode == "duo" else 1):
				return [409, {"error": "sala cheia"}]
			alvo.players.append(jogador(nome))
			return [200, {"room": alvo}]
		var partes := rota.split("/")
		var s: Variant = salas.get(partes[3])
		if s == null or not _tem(s, id):
			return [404, {"error": "sala não encontrada"}]
		match partes[4] if partes.size() > 4 else "":
			"leave":
				s.players = s.players.filter(func(p): return p.id != id)
				if s.players.is_empty():
					salas.erase(s.code)
				elif s.host_id == id:
					s.host_id = s.players[0].id
				return [204, null]
			"start":
				if s.host_id != id:
					return [403, {"error": "só o dono da sala pode fazer isso"}]
				var gente := []
				for i in s.players.size():
					gente.append({"user_id": s.players[i].id, "car_index": i, "role": "driver", "is_bot": false})
				while s.fill_bots and gente.size() < s.min_cars:
					gente.append({"user_id": "", "car_index": gente.size(), "role": "driver", "is_bot": true})
				s.state = "started"
				s["match"] = {"id": "partida-1", "mode": s.mode, "arena": s.arena, "bot_difficulty": s.bot_difficulty, "status": "waiting", "server_addr": "", "participants": gente}
				return [200, {"match": s.match}]
		return [200, s]

var mock := Mock.new()

## Outro cliente, sem tela: a mesma logica do jogo com a conta dele.
func _cliente(nome: String) -> Node:
	mock.conta(nome)
	var arq := Online.arquivo_padrao.replace(".cfg", "_%s.cfg" % nome)
	Online._sessoes[arq] = {"device_id": "d", "acesso": "", "renovar": "r-" + nome, "visitante": false, "meu_id": "id-" + nome, "apelido": nome, "renovando": false}
	var on := Online.new()
	on.arquivo = arq
	root.add_child(on)
	on.url = URL
	var s := Salas.new()
	s.online = on
	root.add_child(s)
	return s

## Todos os botoes da janela na tela, com 84 px ou mais e sem se cobrir; nenhum texto cortado.
func _confere(menu: Control, nome: String) -> void:
	var tela := Rect2(Vector2.ZERO, menu.size)
	var ruins := []
	for a in menu.alvos:
		var r: Rect2 = menu.alvos[a]
		if not tela.encloses(r) or r.size.x < 83.9 or r.size.y < 83.9:
			ruins.append(a)
		for b in menu.alvos:
			if a < b and r.grow(-0.5).intersects(menu.alvos[b]):
				ruins.append("%s encosta em %s" % [a, b])
	for l in menu._ui.find_children("*", "Label", true, false):
		if not l.clip_text and l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x > l.size.x + 1.0:
			ruins.append(l.text)
	ver(ruins.is_empty(), "%s: alvos e textos %s" % [nome, ruins])

func _apertar(menu: Control, nome: String) -> void:
	if not menu.alvos.has(nome):
		ver(false, "botao %s na tela" % nome)
		return
	await clicar(menu.alvos[nome].get_center())
	await esperar(6)

func _digitar(menu: Control, texto: String) -> void:
	var c: LineEdit = menu._ui.find_child("CampoCodigo", true, false)
	c.text = texto
	c.text_changed.emit(texto)
	await _apertar(menu, "entrar")
	await _ate(func(): return menu.salas.ocupado == "")
	await esperar(6)

func _rodar() -> void:
	var movel := "--perfil-mobile" in OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1792, 828) if movel else Vector2i(1280, 720)
	mock.porta = 18941 if movel else 18940
	URL = "http://127.0.0.1:%d" % mock.porta
	root.add_child(mock)
	mock.conta("ana")
	_conta_de_teste("r-ana", URL)
	Online.arquivo_padrao = "user://online_teste_salas%d.cfg" % mock.porta
	Perfil.arquivo = "user://perfil_teste_salas%d.cfg" % mock.porta
	var c := ConfigFile.new()
	c.set_value("servidor", "url", URL)
	c.set_value("conta", "refresh", "r-ana")
	c.set_value("conta", "id", "id-ana")
	c.set_value("conta", "apelido", "ana")
	c.save(Online.arquivo_padrao)

	ver(Salas.limpar_codigo(" ab-c2 3dxyz") == "ABC23D", "codigo: maiusculas, sem espacos nem tracos, 6 caracteres")
	var menu := await _abrir_menu()
	await _foto_em("inicio")
	var arq_teste := Online.arquivo_padrao
	ver(menu._conta_de_teste_local(["--conta=b", "--servidor=http://127.0.0.1:8080"]) == "http://127.0.0.1:8080" and Online.arquivo_padrao == "user://online_teste_b.cfg"
		and menu._conta_de_teste_local([]) == "" and Online.URL_PADRAO == "https://api.rampwheel.online", "clientes locais: conta e servidor por argumento, sem mudar o padrao")
	Online.arquivo_padrao = arq_teste
	# criar
	await _apertar(menu, "criar_sala")
	ver(menu.janela == "criar", "CRIAR SALA abre a janela")
	_confere(menu, "criar")
	await _foto_em("criar")
	await _apertar(menu, "fill_bots_false")
	ver(not menu.alvos.has("bot_difficulty_hard") and Salas.opcoes.fill_bots == false, "sem bots a dificuldade fica desligada")
	await _foto_em("criar_sem_bots")
	await _apertar(menu, "fill_bots_true")
	await _apertar(menu, "bot_difficulty_hard")
	await _apertar(menu, "min_cars_3")
	await _apertar(menu, "criar")
	ver(await _ate(func(): return menu.janela == "lobby"), "criar abre o lobby")
	await esperar(6)
	var campos: Array = mock.corpo_criar.keys()
	campos.sort()
	ver(campos == ["arena", "bot_difficulty", "fill_bots", "min_cars", "mode"], "so as 5 opcoes vao para o servidor %s" % [campos])
	ver(mock.corpo_criar.bot_difficulty == "hard" and int(mock.corpo_criar.min_cars) == 3 and mock.corpo_criar.mode == "solo", "as escolhas chegam certas")
	var cod: String = menu.salas.codigo()
	ver(menu.salas.sou_dono() and menu.alvos.has("iniciar") and " ".join(cod.split("")) in _textos(menu._ui), "dono ve o codigo e pode iniciar com bots")
	await _apertar(menu, "copiar")
	ver("COPIADO" in _textos(menu._ui), "copiar")
	# outro jogador entra
	var bia := _cliente("bia")
	await bia.entrar("zzzzzz")
	ver(bia.erro == "Código inválido ou sala fechada." and not bia.dentro(), "codigo invalido")
	await bia.entrar("AB")
	ver("6 letras" in bia.erro, "codigo curto nem vai ao servidor")
	await bia.entrar(cod.to_lower())
	ver(bia.dentro() and not bia.sou_dono(), "entra com o codigo, mesmo em minusculas")
	ver(await _ate(func(): return "bia" in _textos(menu._ui)), "o dono ve quem entrou")
	_confere(menu, "lobby do dono")
	await _foto_em("lobby_dono")
	# rede cai e volta
	mock.no_ar = false
	ver(await _ate(func(): return menu.salas.sem_rede), "rede caiu: avisa e continua na sala")
	await esperar(4)
	ver(menu.janela == "lobby" and not menu.alvos.has("iniciar") and menu.alvos.has("sair"), "sem rede nao da para iniciar, mas da para sair")
	mock.no_ar = true
	ver(await _ate(func(): return not menu.salas.sem_rede), "rede voltou")
	# dono sai: passa para o proximo
	await _apertar(menu, "sair")
	ver(menu.janela == "salas" and not menu.salas.dentro(), "sair volta para PARTIDA ONLINE")
	ver(await _ate(func(): return bia.sou_dono()), "dono saiu: a sala passa para o proximo")
	# entrar com codigo pela tela
	await _confere_fila(menu)
	await _apertar(menu, "codigo")
	ver(menu.janela == "codigo", "ENTRAR COM CODIGO abre o campo")
	await _digitar(menu, "qq-qqqq")
	ver("Código inválido ou sala fechada." in _textos(menu._ui) and menu.salas.digitado == "QQQQQQ", "codigo errado: mensagem, e o texto fica no campo")
	_confere(menu, "codigo")
	await _foto_em("codigo_errado")
	mock.salas[cod].players = [mock.jogador("bia"), mock.jogador("p2"), mock.jogador("p3"), mock.jogador("p4"), mock.jogador("p5")]
	await _digitar(menu, cod)
	ver("Sala cheia" in _textos(menu._ui), "sala cheia")
	mock.salas[cod].state = "started"
	await _digitar(menu, cod)
	ver("Sala já iniciada" in _textos(menu._ui), "sala ja iniciada")
	mock.limite = true
	await _digitar(menu, cod)
	ver(menu.salas.erro.begins_with("Muitas tentativas"), "limite de tentativas")
	mock.limite = false
	mock.salas[cod].state = "lobby"
	mock.salas[cod].players = [mock.jogador("bia")]
	await _digitar(menu, cod)
	ver(menu.janela == "lobby" and not menu.salas.sou_dono() and not menu.alvos.has("iniciar"), "convidado entra e nao tem INICIAR")
	_confere(menu, "lobby do convidado")
	await _foto_em("lobby_convidado")
	# a sala fecha
	mock.salas.erase(cod)
	ver(await _ate(func(): return menu.janela == "salas"), "sala fechada: sai do lobby")
	await esperar(6)
	ver("A sala foi fechada." in _textos(menu._ui), "e diz o motivo")
	# sem bots e duo: regras do INICIAR
	Salas.opcoes.merge({"fill_bots": false, "mode": "duo", "min_cars": 2, "bot_difficulty": "normal"}, true)
	await _ate(func(): return not bia.dentro())
	await bia.online.buscar()
	await bia.criar()
	ver(bia.dentro() and bia.online.estado == "parado", "quem estava na fila sai dela antes de criar")
	cod = bia.codigo()
	ver(bia.falta() == "Precisa de mais jogadores: 1 de 4" and bia.vagas() == 10, "duo sem bots: %s" % bia.falta())
	await bia.iniciar()
	ver(not mock.pedidos.has("POST /v1/rooms/%s/start" % cod), "INICIAR bloqueado nao chama o servidor")
	mock.salas[cod].players += [mock.jogador("p2"), mock.jogador("p3"), mock.jogador("p4"), mock.jogador("jogador_nome_grande9")]
	await _ate(func(): return bia.jogadores().size() == 5)
	ver(bia.falta() == "Falta 1 jogador para completar a dupla", "duo impar sem bots: bloqueia")
	menu.abrir_janela("codigo")
	await esperar(6)
	await _digitar(menu, cod)
	ver(menu.janela == "lobby", "convidado entra no duo")
	_confere(menu, "lobby duo")
	await _foto_em("lobby_duo")
	await _ate(func(): return bia.jogadores().size() == 6)
	ver(bia.falta() == "", "duo completo: pode iniciar")
	# iniciar: o dono chama, o convidado descobre pela consulta e os dois recebem a partida
	mock.salas[cod].state = "starting"
	ver(await _ate(func(): return "Começando a partida…" in _textos(menu._ui)), "convidado ve que a partida esta comecando")
	mock.salas[cod].state = "lobby"
	await _ate(func(): return not bia.comecando() and not menu.salas.comecando())
	var chegou := []
	bia.iniciou.connect(func(p): chegou.append(p))
	var renovou: int = mock.refreshes
	await bia.iniciar()
	await _ate(func(): return menu.salas.comecando())
	await esperar(200)
	ver(chegou.is_empty() and bia.comecando() and menu.janela == "lobby", "servidor de partida subindo: os dois esperam no lobby")
	mock.salas[cod].match.status = "ready"
	await _ate(func(): return not chegou.is_empty())
	ver(chegou.size() == 1 and chegou[0].id == "partida-1" and not bia.dentro(), "dono inicia e recebe a partida")
	ver(await _ate(func(): return menu != current_scene or menu._saindo), "convidado vai para a partida")
	ver(mock.refreshes == renovou + 2, "os dois entram com token novo")
	ver(Perfil.online.get("match_id") == "partida-1" and Perfil.online.car == 5 and Perfil.online.arena == "parque_do_deserto" and Perfil.do_menu, "entrada de partida online de sempre, com a arena da sala")
	ver(await _ate(func(): return current_scene != null and current_scene.scene_file_path == "res://main.tscn"), "arena aberta")
	for arq in [Online.arquivo_padrao, Perfil.arquivo]:
		DirAccess.remove_absolute(arq)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

func _confere_fila(menu: Control) -> void:
	await _ate(func(): return menu._online.servidor_ok)
	await esperar(6)
	_confere(menu, "partida online")
	await _foto_em("partida_online")
