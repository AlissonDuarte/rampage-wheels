## O servidor recusa quem nao tem conta (403 conta_necessaria): fila, criar/entrar em sala, lobby aberto e WebSocket (fila e
## partida) levam a tela de entrar/criar conta com o texto dele. E token de convidado nao conta como conta.
## godot --headless --path jogo --script res://testes/conta_necessaria.gd
extends "res://testes/salas.gd"

const TEXTO := "Entre ou crie uma conta para jogar online."

class Recusa extends Mock:
	var recusar := [] # partes de rota que respondem 403
	func _rota(metodo: String, rota: String, d: Variant, auth: String) -> Array:
		if recusar.any(func(r): return r in rota):
			pedidos.append(metodo + " " + rota)
			if "/ws?" in rota: # como o backend: so o texto
				return [403, TEXTO + "\n"]
			return [403, {"error": TEXTO, "code": "conta_necessaria"}]
		return super(metodo, rota, d, auth)

func _jwt(provedor: String) -> String:
	var p := Marshalls.utf8_to_base64(JSON.stringify({"uid": "u", "prv": provedor})).replace("+", "-").replace("/", "_").rstrip("=")
	return "x.%s.y" % p

func _logar() -> void:
	mock.conta("ana")
	Online._sessoes.erase(Online.arquivo_padrao)
	var c := ConfigFile.new()
	c.set_value("servidor", "url", URL)
	c.set_value("conta", "refresh", "r-ana")
	c.set_value("conta", "id", "id-ana")
	c.set_value("conta", "apelido", "ana")
	c.save(Online.arquivo_padrao)

func _pediu(menu: Control, nome: String) -> void:
	ver(await _ate(func(): return menu.conta != null), nome + ": abre a tela de conta")
	await esperar(6)
	ver(menu.conta != null and menu.conta.motivo == TEXTO and menu.conta.login != null and TEXTO in _textos(menu.conta), nome + ": com o texto do servidor e o formulario")
	ver(not menu._online.logado() and menu.janela == "" and not menu.salas.dentro() and menu.salas.ocupado == "" and menu._online.estado == "parado", nome + ": nada fica pela metade")

func _rodar() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1280, 720)
	mock = Recusa.new()
	mock.porta = 18950
	URL = "http://127.0.0.1:%d" % mock.porta
	root.add_child(mock)
	Online.arquivo_padrao = "user://online_teste_recusa.cfg"
	Perfil.arquivo = "user://perfil_teste_recusa.cfg"
	ver(Online.de_convidado(_jwt("guest")) and not Online.de_convidado(_jwt("password")) and not Online.de_convidado("") and not Online.de_convidado("a1"), "le o provedor do token")
	# fila
	_logar()
	mock.recusar = ["/v1/matchmaking/join"]
	var menu := await _abrir_menu()
	menu.abrir_janela("salas")
	await esperar()
	menu._online.buscar()
	await _pediu(menu, "fila")
	# criar e entrar em sala
	mock.recusar = ["/v1/rooms"]
	for oque in ["criar", "codigo"]:
		_logar()
		menu = await _abrir_menu()
		menu.abrir_janela(oque)
		await esperar()
		if oque == "criar":
			menu.salas.criar()
		else:
			menu.salas.entrar("ABC234")
		await _pediu(menu, oque)
	# lobby aberto
	mock.recusar = []
	_logar()
	menu = await _abrir_menu()
	await menu.salas.criar()
	await esperar()
	ver(menu.janela == "lobby", "lobby aberto")
	mock.recusar = ["/v1/rooms/"]
	await _pediu(menu, "lobby")
	# WebSocket da fila: o HTTP aceitou, so o WebSocket recusa
	mock.recusar = ["/v1/ws"]
	_logar()
	menu = await _abrir_menu()
	menu.abrir_janela("salas")
	await esperar()
	menu._online.buscar()
	await _pediu(menu, "WebSocket")
	# WebSocket da partida (relay): volta ao menu com a tela de conta
	mock.recusar = ["/v1/match/ws"]
	_logar()
	menu = await _abrir_menu()
	await menu._online.entrar()
	Perfil.online = {"url": URL, "match_id": "m1", "car": 0, "token": menu._online.token(), "servidor": "", "token_servidor": "", "arena": ""}
	Perfil.do_menu = true
	change_scene_to_file("res://main.tscn")
	ver(await _ate(func(): return current_scene != null and current_scene.scene_file_path == "res://main.tscn"), "arena aberta")
	ver(await _ate(func(): return current_scene != null and current_scene.scene_file_path == "res://menu.tscn"), "partida recusada: volta ao menu")
	await esperar(12)
	await _pediu(current_scene, "partida")
	# token de convidado guardado: o servidor renova, mas nao e conta
	mock.recusar = []
	_logar()
	var on := Online.new()
	root.add_child(on)
	ver(on.logado(), "conta guardada: logado")
	on._s.acesso = _jwt("guest")
	ver(not on.logado(), "token de convidado: logado() falso")
	on._s.acesso = _jwt("password")
	ver(on.logado(), "token de conta: logado() verdadeiro")
	for arq in [Online.arquivo_padrao, Perfil.arquivo]:
		DirAccess.remove_absolute(arq)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
