## Um jogador de verdade (menu, sala, arena e fim de partida) contra um backend local com servidor de partida.
## Rode um processo por jogador, ao mesmo tempo, com a mesma --troca (pasta vazia por onde passa o codigo):
## godot --headless --path jogo --script res://testes/salas_partida.gd -- --conta=a --servidor=http://127.0.0.1:PORTA
##   --troca=<pasta> --jogadores=2 [--total=<carros na arena>] [--op=mode:duo,min_cars:5] [--fotos] [--fila] [--segundos=80]
## A conta "a" cria a sala e inicia; as outras entram com o codigo. --fila: todos usam a fila em vez da sala.
extends "res://testes/menu.gd"

const Salas := preload("res://scripts/salas.gd")

func _arg(nome: String, padrao := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.substr(nome.length() + 3)
	return padrao

func _initialize() -> void:
	Perfil.arquivo = "user://perfil_salas_partida_%s.cfg" % _arg("conta")
	DirAccess.remove_absolute(Perfil.arquivo)
	DirAccess.remove_absolute("user://online_teste_%s.cfg" % _arg("conta"))
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	super(ok, "[%s] %s" % [_arg("conta"), texto])

func _ate(cond: Callable, seg := 15.0) -> bool:
	var fim := Time.get_ticks_msec() + seg * 1000.0
	while Time.get_ticks_msec() < fim and not cond.call():
		await process_frame
	return cond.call()

func _apertar(menu: Control, nome: String) -> void:
	if not menu.alvos.has(nome):
		ver(false, "botao %s na tela" % nome)
		return
	await clicar(menu.alvos[nome].get_center())
	await esperar(6)

func _foto_real(nome: String) -> void:
	if not "--fotos" in OS.get_cmdline_user_args():
		return
	await esperar(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_arg("troca").path_join(nome + ".png"))

func _rodar() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1280, 720)
	var eu := _arg("conta")
	var troca := _arg("troca")
	var total := int(_arg("jogadores", "2"))
	var pela_fila := "--fila" in OS.get_cmdline_user_args()
	Perfil.escolhido = {"a": 0, "b": 1, "c": 3}.get(eu, 0)
	Perfil.salvar()
	for par in _arg("op").split(",", false):
		var v := par.get_slice(":", 1)
		Salas.opcoes[par.get_slice(":", 0)] = v == "true" if v in ["true", "false"] else (int(v) if v.is_valid_int() else v)
	change_scene_to_file("res://menu.tscn")
	await esperar(12)
	var menu: Control = current_scene
	ver(menu._online.url == _arg("servidor"), "cliente aponta para o servidor local")
	# conta nova pela tela de login
	await _ate(func(): return menu.conta != null)
	var login: Control = menu.conta.login
	login.mudar(true)
	login.usuario.text = "%s_%x" % [eu, int(Time.get_unix_time_from_system())]
	login.senha.text = "senha-de-teste-1"
	login.enviar()
	ver(await _ate(func(): return menu.conta == null), "conta criada")
	await _ate(func(): return not menu.diario.carregando)
	await esperar(10)
	if menu.janela == "bonus":
		await _apertar(menu, "fechar")
	# sala ou fila
	if pela_fila:
		menu.abrir_janela("salas")
		await esperar(6)
		await _apertar(menu, "buscar")
		ver(await _ate(func(): return menu._online.estado == "pareado", 60.0), "fila formou a partida")
		await esperar(6)
		await _apertar(menu, "arena")
	elif eu == "a":
		await _apertar(menu, "criar_sala")
		await _apertar(menu, "criar")
		ver(await _ate(func(): return menu.janela == "lobby"), "sala criada")
		await esperar(6)
		var f := FileAccess.open(troca.path_join("codigo.tmp"), FileAccess.WRITE)
		f.store_string((menu._ui.find_child("Codigo", true, false) as Label).text.replace(" ", "")) # o que esta escrito na tela
		f.close()
		DirAccess.rename_absolute(troca.path_join("codigo.tmp"), troca.path_join("codigo.txt"))
		ver(await _ate(func(): return menu.salas.jogadores().size() == total, 40.0), "todos no lobby")
		await esperar(6)
		await _foto_real("lobby_real")
		await _apertar(menu, "iniciar")
	else:
		ver(await _ate(func(): return FileAccess.file_exists(troca.path_join("codigo.txt")), 40.0), "recebeu o codigo")
		await create_timer(0.8 * (eu.unicode_at(0) - 97)).timeout # ordem de entrada: b, c
		menu.abrir_janela("salas")
		await esperar(6)
		await _apertar(menu, "codigo")
		menu._ui.find_child("CampoCodigo", true, false).text = FileAccess.get_file_as_string(troca.path_join("codigo.txt"))
		await _apertar(menu, "entrar")
		ver(await _ate(func(): return menu.janela == "lobby"), "entrou com o codigo")
	var t0 := Time.get_ticks_msec()
	if not await _ate(func(): return current_scene != null and current_scene.scene_file_path == "res://main.tscn", 70.0):
		ver(false, "foi para a arena")
		quit(1)
		return
	print("      [%s] do INICIAR ate a arena: %.1f s" % [eu, (Time.get_ticks_msec() - t0) / 1000.0])
	await esperar(5)
	# na arena

	var main: Node = current_scene
	var rede: Node = main.get_node("Rede")
	ver(await _ate(func(): return rede.estado == "online" and rede.estat.snaps > 5, 25.0), "conectou ao servidor de partida (modo %s)" % rede.modo)
	var rede_papel: String = rede.papel
	ver(rede.modo == "servidor", "partida com autoridade do servidor, nao relay")
	var carros := int(_arg("total", "2"))
	ver(await _ate(func(): return rede.remotos.size() == carros - 1, 15.0), "ve os %d carros na arena (%d)" % [carros, rede.remotos.size() + 1])
	print("      [%s] carro %d, papel %s, ve: %s" % [eu, rede.meu_car, rede.papel, rede.remotos.keys().map(func(i): return "%d=%s" % [i, rede.remotos[i].nome])])
	var largada: Vector3 = main.carro.global_position
	if rede.papel == "driver":
		Input.action_press("acelerar")
		Input.action_press("esquerda" if eu == "b" else "direita", 0.3)
	Input.action_press("atirar")
	await create_timer(4.0).timeout
	ver(main.carro.global_position.distance_to(largada) > 5.0, "o carro anda (%.0f m)" % main.carro.global_position.distance_to(largada))
	# onde cada um esta, na mesma hora, para comparar entre os processos
	var onde := {str(rede.meu_car): _p(main.carro)}
	for i in rede.remotos:
		onde[str(i)] = _p(rede.remotos[i].no)
	var fo := FileAccess.open(troca.path_join("onde_%s.json" % eu), FileAccess.WRITE)
	fo.store_string(JSON.stringify({"t": Time.get_ticks_msec(), "car": rede.meu_car, "onde": onde}))
	fo.close()
	if "--fotos" in OS.get_cmdline_user_args():
		await _foto_real("arena_minha_camera")
		var outro: Node3D = rede.remotos[1].no if rede.remotos.has(1) else rede.remotos.values()[0].no
		var cam := Camera3D.new()
		main.add_child(cam)
		cam.global_position = outro.global_position + Vector3(7, 4, 7)
		cam.look_at(outro.global_position + Vector3.UP)
		cam.current = true
		await _foto_real("arena_carro_do_outro")
		cam.queue_free()
		main.camera.current = true
	ver(await _ate(func(): return rede.acabou, float(_arg("segundos", "80"))), "partida termina")
	await _ate(func(): return rede.tela_fim._premio.text != "Gravando o resultado…", 15.0)
	await esperar(30)
	print("      [%s] fim: %s | %s" % [eu, rede.tela_fim._placar.get("motivo", "?"), rede.tela_fim._premio.text.replace("\n", " / ")])
	print("      [%s] placar: %s" % [eu, rede.tela_fim._placar.get("linhas", []).map(func(l): return "%dº carro %d%s %+d (%d/%d)" % [int(l.pos), int(l.car), " bot" if l.get("bot", false) else "", int(l.saldo), int(l.kills), int(l.deaths)])])
	ver("Você ganhou" in rede.tela_fim._premio.text, "resultado gravado com XP e moedas")
	if not pela_fila:
		ver(rede.tela_fim._trofeus.text == "Sem troféus: partida personalizada", "sala nao da trofeus")
	await _foto_real("fim_real")
	for b in rede.tela_fim.find_children("*", "Button", true, false):
		b.pressed.emit()
	ver(await _ate(func(): return current_scene != null and current_scene.scene_file_path == "res://menu.tscn"), "volta ao menu")
	await esperar(20)
	menu = current_scene
	ver(menu._online.logado() and not menu.salas.dentro(), "volta logado e fora da sala")
	# perfil de verdade: a partida que acabou de terminar
	load("res://scripts/diario.gd").rede_em_teste = true
	menu.abrir_perfil()
	ver(await _ate(func(): return menu.diario.estado_perfil == "ok"), "perfil do servidor")
	await esperar(6)
	var MenuPerfil: GDScript = load("res://scripts/menu_perfil.gd")
	var perfil: Dictionary = menu.diario.perfil
	print("      [%s] perfil: %s" % [eu, perfil])
	ver(MenuPerfil._num(perfil.totals, "matches") == 1.0 and perfil.recent.size() == 1 and menu._ui.find_child("Nota_damage", true, false).text in MenuPerfil.NOTAS, "perfil: 1 partida, com notas")
	if rede_papel == "driver":
		var usado: Dictionary = MenuPerfil.carro(menu, perfil.top_cars[0]) if not perfil.top_cars.is_empty() else {}
		ver(usado == menu.CARROS[Perfil.escolhido] and menu._ui.find_child("Usado_" + menu.CARROS[Perfil.escolhido].arq, true, false) != null, "perfil: carro usado, com maestria")
	if not pela_fila:
		ver(MenuPerfil.elo(menu) == {}, "so sala: SEM ELO")
	await _foto_real("perfil_real_" + eu)
	menu.mudar_aba_perfil("historico")
	ver(await _ate(func(): return menu.diario.historico.size() == 1), "historico com a partida")
	await esperar(6)
	ver(menu._ui.find_child("Partida_0", true, false) != null, "historico na tela")
	ver(await menu.diario.trocar_avatar("piloto_roxo"), "troca de foto aceita")
	await menu.diario.carregar_perfil()
	ver(str(menu.diario.perfil.avatar) == "piloto_roxo", "foto guardada no servidor")
	DirAccess.remove_absolute(Online.arquivo_padrao)
	DirAccess.remove_absolute(Perfil.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

func _p(c: Node3D) -> Array:
	return [snappedf(c.global_position.x, 0.1), snappedf(c.global_position.z, 0.1)]
