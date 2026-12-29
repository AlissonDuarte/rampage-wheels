## Teste headless das salas personalizadas EOSG/P2P, bloqueios de Online/Loja,
## config local fora do git, anfitriao autoritativo com bots, aviso de queda e fim sem premios.
## godot46 --headless --path jogo --script res://testes/eos_salas.gd
extends SceneTree

const EosConfig := preload("res://scripts/eos_config.gd")
const Perfil := preload("res://scripts/perfil.gd")
const Online := preload("res://scripts/online.gd")
const Diario := preload("res://scripts/diario.gd")
const FimPartida := preload("res://scripts/fim_partida.gd")
const HostP2P := preload("res://scripts/host_p2p.gd")
const RedePartida := preload("res://scripts/rede_partida.gd")

var falhas := 0

func ver(ok: bool, msg: String) -> void:
	if ok:
		print("  OK  ", msg)
	else:
		falhas += 1
		printerr("  FALHOU  ", msg)

func esperar(quadros := 6) -> void:
	for i in quadros:
		await process_frame

func _textos(no: Node) -> Array:
	return no.find_children("*", "Label", true, false).map(func(l): return l.text)

func _clicar(pos: Vector2) -> void:
	for apertou in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = apertou
		e.position = pos
		root.push_input(e, true)
		await process_frame

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	await esperar(4)
	root.size = Vector2i(1280, 720)
	Perfil.arquivo = "user://perfil_teste_eos.cfg"
	DirAccess.remove_absolute(Perfil.arquivo)
	Online._sessoes.clear()

	# 1. Autoloads EOSG 3.1.0 e SalaP2P carregados
	for nome in ["EOSGRuntime", "HPlatform", "HAuth", "HLobbies", "HP2P", "HMultiplayer", "SalaP2P"]:
		ver(root.get_node_or_null("/root/" + nome) != null, "autoload %s presente" % nome)

	# 2. EosConfig: ausente por padrao, e le arquivo local fora do git
	EosConfig.caminho_teste = "user://eos_inexistente_teste.cfg"
	ver(not EosConfig.configurado() and EosConfig.faltando().size() == 5, "EosConfig detecta credenciais ausentes")
	var tmp_cfg := "user://eos_config_teste.cfg"
	var cf := ConfigFile.new()
	cf.set_value("eos", "product_id", "p1")
	cf.set_value("eos", "sandbox_id", "s1")
	cf.set_value("eos", "deployment_id", "d1")
	cf.set_value("eos", "client_id", "c1")
	cf.set_value("eos", "client_secret", "sec1")
	cf.save(tmp_cfg)
	EosConfig.caminho_teste = tmp_cfg
	var creds: HCredentials = EosConfig.criar_credenciais()
	ver(EosConfig.configurado() and creds.product_id == "p1" and creds.client_secret == "sec1", "EosConfig le arquivo local e monta HCredentials")
	DirAccess.remove_absolute(tmp_cfg)
	EosConfig.caminho_teste = "user://eos_inexistente_teste.cfg"

	# 3. Menu: Online bloqueado ("Em breve"), Loja bloqueada ("Em breve"), Criar Sala livre sem conta
	change_scene_to_file("res://menu.tscn")
	await esperar(12)
	var menu: Control = current_scene
	ver(menu.alvos.has("jogar_online"), "botao JOGAR ONLINE visivel")
	ver("EM BREVE" in _textos(menu._ui), "texto EM BREVE visivel no menu")
	await _clicar(menu.alvos["jogar_online"].get_center())
	await esperar(6)
	ver(menu.janela == "" and "Modo Online: em breve" in _textos(menu._ui), "JOGAR ONLINE desativado e avisa em breve")

	await _clicar(menu.alvos["loja"].get_center())
	await esperar(6)
	ver(menu.tela == "inicio" and "Loja: em breve" in _textos(menu._ui), "LOJA bloqueada e avisa em breve")

	await _clicar(menu.alvos["aba_loja"].get_center())
	await esperar(6)
	ver(menu.tela == "inicio" and "Loja: em breve" in _textos(menu._ui), "aba LOJA bloqueada e avisa em breve")

	# Criar Sala abre sem exigir conta do backend
	await _clicar(menu.alvos["criar_sala"].get_center())
	await esperar(8)
	ver(menu.janela == "criar" and menu.alvos.has("criar") and menu.alvos.has("codigo"), "CRIAR SALA abre sem conta e oferece CRIAR e ENTRAR COM CODIGO")

	# Sem credenciais EOS, criar sala em transporte eos falha de forma limpa
	var p2p: Node = root.get_node("/root/SalaP2P")
	p2p.transporte = "eos"
	await _clicar(menu.alvos["criar"].get_center())
	await esperar(8)
	ver(not menu.salas.dentro() and "EOS não configurado" in menu.salas.erro, "sem credenciais EOS avisa claramente sem travar")

	# 4. Fluxo real de sala P2P (transporte ENet do HMultiplayer) + anfitriao autoritativo com bots
	p2p.transporte = "enet"
	p2p.enet_porta = 17891
	menu.salas.opcoes.fill_bots = true
	menu.salas.opcoes.min_cars = 3
	menu.salas.opcoes.arena = "deserto"
	await menu.salas.criar()
	await esperar(8)
	ver(menu.salas.dentro() and menu.salas.codigo().length() == 6 and menu.salas.sou_dono(), "sala criada com codigo de 6 caracteres e dono definido")
	ver(menu.janela == "lobby", "menu abriu a janela de lobby")

	# o dono edita a sala; o que nao cabe fica bloqueado
	var Salas: GDScript = load("res://scripts/salas.gd")
	var cheia := {"mode": "solo", "arena": "deserto", "max_cars": 5, "fill_bots": false, "min_cars": 5}
	ver(Salas.bloqueio(cheia, 5, "fill_bots", true) != "", "sala cheia nao deixa ligar os bots")
	var quase := {"mode": "solo", "arena": "deserto", "max_cars": 5, "fill_bots": true, "min_cars": 5}
	ver(Salas.bloqueio(quase, 4, "min_cars", 3) != "" and Salas.bloqueio(quase, 4, "min_cars", 5) == "", "minimo de carros respeita quem ja entrou")
	ver(Salas.bloqueio({"mode": "duo", "arena": "deserto", "max_cars": 5}, 8, "mode", "solo") != "", "nao volta ao solo com jogadores demais")
	ver(menu.alvos.has("editar"), "dono tem o botao EDITAR SALA")
	await _clicar(menu.alvos["editar"].get_center())
	await esperar(6)
	ver(menu.janela == "editar" and menu.alvos.has("min_cars_2"), "janela de edicao abriu")
	await _clicar(menu.alvos["min_cars_2"].get_center())
	await esperar(6)
	ver(int(menu.salas.sala.min_cars) == 2 and menu.janela == "editar" and menu.salas.bots_previstos() == 1, "mudanca vale na sala e a janela continua aberta")
	await _clicar(menu.alvos["min_cars_3"].get_center())
	await esperar(6)
	await _clicar(menu.alvos["pronto"].get_center())
	await esperar(6)
	ver(menu.janela == "lobby" and int(menu.salas.sala.min_cars) == 3, "PRONTO volta para a sala")

	# Iniciar partida P2P: vai para main.tscn com HostP2P + RedePartida + 2 bots
	# carro escolhido na garagem (nao o primeiro): o anfitriao tem de simular o mesmo carro
	Perfil.escolhido = 3 # Razor (lanca-chamas)
	menu.salas.iniciar()
	await esperar(1)
	ver(root.get_node_or_null("TelaCarga") != null and not "Esperando o dono iniciar a partida" in _textos(menu._ui), "anfitriao ve a tela de carregamento, nao o lobby")
	await esperar(24)
	var main_cena: Node = current_scene
	ver(main_cena != null and main_cena.scene_file_path == "res://main.tscn", "entrou na arena main.tscn")
	var prazo := Time.get_ticks_msec() + 15000
	while root.get_node_or_null("TelaCarga") != null and Time.get_ticks_msec() < prazo:
		await process_frame
	ver(root.get_node_or_null("TelaCarga") == null, "tela de carregamento sai quando a arena esta pronta")
	var host: Node = main_cena.get_node_or_null("HostP2P")
	var rede: Node = main_cena.get_node_or_null("Rede")
	ver(host != null and host.servidor != null, "HostP2P criou servidor autoritativo embutido (partida.gd)")
	ver(rede != null and rede.estado == "online", "RedePartida conectou em modo P2P")
	await esperar(30)
	ver(rede.estat.snaps >= 2, "anfitriao enviou snapshots autoritativos (%d)" % rede.estat.snaps)
	var no_host: int = host.servidor.carros[0].modelo
	ver(no_host == 3, "anfitriao simula o carro escolhido (esperado 3, veio %d)" % no_host)
	ver(host.servidor.bots.size() == 2, "bots preencheram as 2 vagas restantes (%d)" % host.servidor.bots.size())

	# lanca-chamas no cliente: o combate e do anfitriao, mas o jato tem de aparecer na tela
	Input.action_press("atirar")
	await esperar(40)
	ver(rede.carro._chama != null and rede.carro._chama.ligado, "meu jato aparece ao atirar na sala")
	ver(host.servidor._pose(0, host.servidor.carros[0]).get("sp", false), "anfitriao avisa que o carro esta soprando")
	Input.action_release("atirar")
	await esperar(20)
	ver(rede.carro._chama != null and not rede.carro._chama.ligado, "meu jato apaga ao soltar")
	rede._criar(5, 3, rede.carro.global_position + Vector3(8, 0, 0), Quaternion.IDENTITY)
	var outro: Node3D = rede.remotos[5].no
	for ligado in [true, false]:
		rede._vital(outro, {"vida": 190.0, "sp": ligado})
		outro.pose_remota(outro.global_transform, 0.0, 0.0, 0.016)
		ver(outro._chama.ligado == ligado, "jato de outro jogador %s" % ("aparece" if ligado else "apaga"))
	rede._tirar(5)

	# 5. Aviso claro quando o anfitriao cai
	rede._ao_anfitriao_caiu("O anfitrião saiu da sala ou perdeu a conexão.")
	await esperar(4)
	ver(rede.estado == "anfitriao_caiu" and rede._aviso_host != null, "aviso de queda do anfitriao aparece na tela")
	ver("ANFITRIÃO DESCONECTADO" in _textos(rede._aviso_host), "titulo de anfitriao desconectado visivel")

	# 6. FimPartida sem premios + reporte de missoes no backend
	var chamadas := []
	Diario.falso = func(metodo: int, rota: String, corpo: Variant = null) -> Dictionary:
		chamadas.append([metodo, rota, corpo])
		return {"ok": true, "codigo": 200, "dados": {"missions": []}}
	var d_test := Diario.new()
	root.add_child(d_test)
	var rep_ok: bool = await d_test.reportar_partida(3, 2)
	ver(rep_ok and chamadas.size() == 1 and chamadas[0][1] == "/v1/daily/missions/report", "Diario.reportar_partida envia POST /v1/daily/missions/report")
	d_test.queue_free()
	Diario.falso = Callable()

	var fim := FimPartida.new()
	root.add_child(fim)
	fim.mostrar({"motivo": "alvo", "linhas": [{"car": 0, "pos": 1, "saldo": 20, "kills": 10, "deaths": 0, "dano": 500}]}, 0)
	await fim.registrado(true)
	ver(fim._premio.text == FimPartida.AVISO_SEM_PREMIO and not fim._trofeus.visible, "FimPartida nao mostra premios de moedas/XP/trofeus")
	fim.queue_free()

	await p2p.sair_sala_async()
	EosConfig.caminho_teste = ""
	DirAccess.remove_absolute(Perfil.arquivo)
	var SP := preload("res://scripts/sala_p2p.gd")
	var grande := PackedByteArray()
	for k in 2600:
		grande.append(k % 251)
	var partes := SP.partir(grande, 7)
	var guardado := {}
	var volta := PackedByteArray()
	for parte in partes:
		ver(parte.size() <= 1004, "pedaco cabe no pacote do EOS")
		volta = SP.juntar(guardado, parte)
	ver(partes.size() == 3 and volta == grande, "snapshot grande volta inteiro")
	ver(SP.juntar(guardado, partes[1]).is_empty() and SP.juntar(guardado, partes[2]).is_empty(), "pedaco perdido descarta o snapshot")
	print("FIM_EOS_SALAS falhas=%d" % falhas)
	quit(1 if falhas else 0)
