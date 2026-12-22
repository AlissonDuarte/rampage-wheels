## Telas e sessao de conta contra um servidor HTTP de mentira que segue o contrato (register, login, refresh, logout).
## godot --headless --path jogo --script res://testes/conta.gd [-- --perfil-mobile]
## Com janela e --fotos=<pasta> salva as telas.
extends "res://testes/menu.gd"

const PORTA := 18931

class Servidor extends Node:
	var tcp := TCPServer.new()
	var abertas: Array = []
	var usuarios := {} # nome minusculo -> senha
	var refresh := {} # token -> nome
	var acessos := {} # token -> nome
	var n := 0
	var pedidos: Array = [] # "METODO rota"
	var refreshes := 0

	func _ready() -> void:
		tcp.listen(PORTA, "127.0.0.1")

	func _process(_d: float) -> void:
		while tcp.is_connection_available():
			abertas.append({"c": tcp.take_connection(), "b": ""})
		for a in abertas.duplicate():
			var c: StreamPeerTCP = a.c
			c.poll()
			if c.get_available_bytes() > 0:
				a.b += c.get_utf8_string(c.get_available_bytes())
			var fim: int = a.b.find("\r\n\r\n")
			if fim < 0:
				continue
			var cab: String = a.b.left(fim)
			var corpo: String = a.b.substr(fim + 4)
			var tam := 0
			var auth := ""
			for l in cab.split("\r\n"):
				if l.to_lower().begins_with("content-length:"):
					tam = int(l.get_slice(":", 1))
				if l.to_lower().begins_with("authorization:"):
					auth = l.get_slice("Bearer ", 1)
			if corpo.to_utf8_buffer().size() < tam:
				continue
			var linha := cab.get_slice("\r\n", 0).split(" ")
			var r := _rota(linha[0], linha[1], JSON.parse_string(corpo) if corpo != "" else {}, auth)
			var txt := "" if r[1] == null else (str(r[1]) if r[1] is String else JSON.stringify(r[1]))
			c.put_data(("HTTP/1.1 %d X\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % [r[0], txt.to_utf8_buffer().size(), txt]).to_utf8_buffer())
			abertas.erase(a)

	func _par(nome: String) -> Dictionary:
		n += 1
		refresh["r%d" % n] = nome
		acessos["a%d" % n] = nome
		return {"access_token": "a%d" % n, "refresh_token": "r%d" % n, "token_type": "Bearer", "expires_in": 900}

	func _sessao(nome: String, novo: bool) -> Dictionary:
		return {"user": {"id": "id-" + nome}, "profile": {"nickname": nome}, "tokens": _par(nome), "is_new": novo}

	func _rota(metodo: String, rota: String, d: Variant, auth: String) -> Array:
		pedidos.append(metodo + " " + rota)
		var nome := str(d.get("username", "")).to_lower()
		match rota:
			"/v1/auth/register":
				if usuarios.has(nome):
					return [409, {"error": "usuário já existe"}]
				usuarios[nome] = d.password
				return [201, _sessao(nome, true)]
			"/v1/auth/login":
				if usuarios.get(nome) != d.password:
					return [401, {"error": "usuário ou senha inválidos"}]
				return [200, _sessao(nome, false)]
			"/v1/auth/refresh":
				refreshes += 1
				var t := str(d.get("refresh_token", ""))
				if not refresh.has(t):
					return [401, {"error": "refresh token inválido ou expirado"}]
				var quem: String = refresh[t]
				refresh.erase(t) # rotaciona
				return [200, _par(quem)]
		if not acessos.has(auth):
			return [401, {"error": "token inválido ou expirado"}]
		if rota == "/v1/auth/logout":
			refresh.erase(str(d.get("refresh_token", "")))
			return [204, null]
		if rota == "/v1/wallet":
			return [200, {"wallets": [{"currency": "coins", "balance": 42}]}]
		return [404, {"error": "nao existe"}]

var srv := Servidor.new()
var URL := "http://127.0.0.1:%d" % PORTA

func _textos(no: Node) -> Array:
	return no.find_children("*", "Label", true, false).map(func(l): return l.text)

func _foto_em(nome: String) -> void:
	var pasta := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fotos="):
			pasta = a.substr(8)
	if pasta == "":
		return
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ("_celular" if "--perfil-mobile" in OS.get_cmdline_user_args() else "_pc") + ".png"))

func _abrir_menu() -> Control:
	change_scene_to_file("res://menu.tscn")
	await esperar(12)
	return current_scene

func _ate(cond: Callable) -> bool:
	var fim := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < fim and not cond.call():
		await process_frame
	return cond.call()

func _tocar(b: Button) -> void:
	await clicar(b.get_global_rect().get_center())
	await esperar()

func _preencher(menu: Control, nome: String, senha: String) -> void:
	menu.conta.login.usuario.text = nome
	menu.conta.login.senha.text = senha
	await _tocar(menu.conta.login.alvos.enviar)
	await _ate(func(): return menu.conta == null or not menu.conta.login.ocupado)
	await esperar(6)

func _cabe(menu: Control, nome: String) -> void:
	var tela := Rect2(Vector2.ZERO, menu.size)
	var ruins := []
	for c in menu.conta.find_children("*", "Control", true, false):
		if c is Button or c is LineEdit:
			var r: Rect2 = c.get_global_rect()
			if not tela.encloses(r) or r.size.y < 69.9:
				ruins.append(r)
		elif c is Label and c.text != "" and not tela.encloses(c.get_global_rect()):
			ruins.append(c.text)
	ver(ruins.is_empty(), "%s: tudo cabe na tela %s" % [nome, ruins])

func _arquivo() -> String:
	return FileAccess.get_file_as_string(Online.arquivo_padrao)

func _rodar() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1792, 828) if "--perfil-mobile" in OS.get_cmdline_user_args() else Vector2i(1280, 720)
	root.add_child(srv)
	load("res://scripts/diario.gd").rede_em_teste = true
	_conta_de_teste("", URL)
	var menu := await _abrir_menu()
	ver(menu.conta != null and menu.conta.primeira and not menu.conta.alvos.has("fechar"), "primeira vez: abre a tela de conta, sem como fechar")
	ver(menu.conta.login.senha.secret, "senha escondida")
	_cabe(menu, "entrar")
	await _foto_em("conta_entrar")
	# sem conta
	await _tocar(menu.conta.alvos.sem_conta)
	ver(menu.conta == null and menu.alvos.has("entrar") and not menu.alvos.has("moedas") and "SEM CONTA" in _textos(menu._ui) and "PRECISA DE UMA CONTA" in _textos(menu._ui) and "CONTRA BOTS · SEM PRÊMIOS" in _textos(menu._ui), "sem conta: o menu diz o que nao tem")
	ver(srv.pedidos.is_empty(), "sem conta: nenhuma chamada ao servidor %s" % str(srv.pedidos))
	await _foto_em("menu_sem_conta")
	for alvo in ["jogar_online", "criar_sala", "missoes", "aba_missões"]:
		await clicar(menu.alvos[alvo].get_center())
		await esperar()
		ver(menu.conta != null and menu.janela == "", "sem conta: %s pede a conta" % alvo)
		await _tocar(menu.conta.alvos.fechar)
	menu.abrir_janela("codigo") # ENTRAR COM CODIGO fica dentro de PARTIDA ONLINE; nem por fora abre
	await esperar()
	ver(menu.conta != null and menu.janela == "", "sem conta: entrar com codigo pede a conta")
	await _tocar(menu.conta.alvos.fechar)
	menu.entrar_na_arena()
	await esperar()
	ver(menu.conta != null and Perfil.online.is_empty() and not menu._saindo, "sem conta: nao entra em partida online")
	await _tocar(menu.conta.alvos.fechar)
	ver(srv.pedidos.is_empty(), "sem conta: nada disso chama o servidor")
	menu = await _abrir_menu()
	ver(menu.conta == null, "a escolha de jogar sem conta fica guardada")
	# criar conta
	await clicar(menu.alvos.entrar.get_center())
	await esperar()
	await _tocar(menu.conta.login.alvos.aba_criar)
	await _preencher(menu, "ab", "12345678")
	ver(menu.conta != null and "3 a 20" in menu.conta.login.erro.text and srv.pedidos.is_empty(), "usuario curto: erro sem chamar o servidor")
	await _preencher(menu, "Piloto_1", "curta")
	ver(menu.conta != null and "8 a 72" in menu.conta.login.erro.text, "senha curta: erro")
	await _foto_em("conta_criar_erro")
	await _preencher(menu, "Piloto_1", "senha-secreta-9")
	await _ate(func(): return menu.diario.saldos.has("coins") and not menu.diario.carregando)
	await esperar(4)
	ver(menu.conta == null and menu.alvos.has("moedas") and "piloto_1" in _textos(menu._ui) and "42" in _textos(menu._ui), "conta criada: menu com nome e saldo")
	ver("refresh=\"r" in _arquivo() and not "senha-secreta-9" in _arquivo(), "guarda o refresh token e nunca a senha")
	ver(not "POST /v1/auth/guest" in srv.pedidos, "nao usa mais o login de convidado")
	# reabrir o jogo: renova pelo refresh, uma vez so, e o token roda
	Online._sessoes.clear()
	var antes := srv.refreshes
	var tokens_antes := _arquivo()
	menu = await _abrir_menu()
	await _ate(func(): return menu.diario.saldos.has("coins") and not menu.diario.carregando)
	ver(menu.conta == null and srv.refreshes == antes + 1 and _arquivo() != tokens_antes, "reabrir renova a sessao e guarda o token novo")
	# acesso vencido no meio do uso: varias chamadas, uma so renovacao
	srv.acessos.clear()
	antes = srv.refreshes
	var outro: Node = Online.new()
	root.add_child(outro)
	var respostas := []
	for o in [outro, menu._online]:
		(func(): respostas.append(await o._http(HTTPClient.METHOD_GET, "/v1/wallet"))).call()
	await _ate(func(): return respostas.size() == 2)
	ver(respostas.size() == 2 and respostas.all(func(r): return r.ok) and srv.refreshes == antes + 1, "401 renova uma vez e repete os pedidos")
	outro.queue_free()
	# conta e sair
	await clicar(menu.alvos.perfil.get_center())
	await esperar(8)
	ver(menu.tela == "perfil", "com conta, o cartao abre o perfil")
	await clicar(menu.alvos.conta.get_center())
	await esperar()
	ver(menu.conta != null and menu.conta.alvos.has("sair") and "piloto_1" in _textos(menu.conta), "CONTA, no perfil, abre a conta com SAIR")
	await _foto_em("conta_logado")
	await _tocar(menu.conta.alvos.sair)
	await _ate(func(): return menu.conta != null and menu.conta.login != null)
	ver("POST /v1/auth/logout" in srv.pedidos and not menu._online.logado() and "refresh=\"\"" in _arquivo() and menu.diario.saldos.is_empty(), "sair avisa o servidor, apaga o token e volta ao login %s" % str(["POST /v1/auth/logout" in srv.pedidos, menu._online.logado(), _arquivo(), menu.diario.saldos, menu.diario.carregando, srv.pedidos.slice(-6)]))
	# login errado e certo
	await _preencher(menu, "PILOTO_1", "senha-errada-0")
	ver(menu.conta != null and menu.conta.login.erro.text == "Usuário ou senha errados.", "senha errada: mensagem")
	await _tocar(menu.conta.login.alvos.aba_criar)
	await _preencher(menu, "piloto_1", "senha-secreta-9")
	ver(menu.conta.login.erro.text == "Esse nome de usuário já existe.", "nome repetido: mensagem")
	await _tocar(menu.conta.login.alvos.aba_entrar)
	await _preencher(menu, "PILOTO_1", "senha-secreta-9")
	ver(menu.conta == null and menu._online.logado(), "entra de novo")
	# sessao recusada (ou convidado antigo): volta ao login e apaga o token
	srv.refresh.clear()
	Online._sessoes.clear()
	menu = await _abrir_menu()
	await _ate(func(): return menu.conta != null)
	ver(menu.conta != null and "expirou" in menu.conta.motivo and "refresh=\"\"" in _arquivo(), "refresh 401: volta ao login e apaga o token")
	# sem rede: continua logado e o menu funciona
	await _ate(func(): return not menu.diario.carregando) # nada da sessao anterior pode gravar por cima
	_conta_de_teste("r-guardado", "http://127.0.0.1:1")
	menu = await _abrir_menu()
	await _ate(func(): return not menu.diario.carregando)
	ver(menu.conta == null and menu._online.logado() and "r-guardado" in _arquivo() and menu.alvos.has("jogar"), "sem rede: nao perde a sessao %s" % str([menu.conta != null, menu._online.logado(), "r-guardado" in _arquivo(), menu.alvos.keys().size(), menu.diario.carregando]))
	DirAccess.remove_absolute(Online.arquivo_padrao)
	DirAccess.remove_absolute(Perfil.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
