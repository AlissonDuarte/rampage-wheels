## Telas com mais de uma arena e ate 10 carros: escolha da arena, criar sala, lobby cheio (solo e duo), fila, placar e resultado.
## godot --headless --path jogo --script res://testes/arenas_telas.gd [-- --perfil-mobile --toque]   Com janela e --fotos=<pasta> salva as telas.
extends "res://testes/salas.gd"

const Arenas := preload("res://scripts/arenas.gd")

func _rodar() -> void:
	var movel := "--perfil-mobile" in OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1792, 828) if movel else Vector2i(1280, 720)
	Arenas.teste = true
	mock.porta = 18951 if movel else 18950
	URL = "http://127.0.0.1:%d" % mock.porta
	root.add_child(mock)
	mock.conta("ana")
	_conta_de_teste("r-ana", URL)
	Online.arquivo_padrao = "user://online_teste_telas%d.cfg" % mock.porta
	Perfil.arquivo = "user://perfil_teste_telas%d.cfg" % mock.porta
	Perfil.arena = "deserto"
	var c := ConfigFile.new()
	c.set_value("servidor", "url", URL)
	c.set_value("conta", "refresh", "r-ana")
	c.set_value("conta", "id", "id-ana")
	c.set_value("conta", "apelido", "ana")
	c.save(Online.arquivo_padrao)
	var menu := await _abrir_menu()
	# partida rapida
	menu.abrir_janela("arena")
	await esperar(6)
	ver(menu.alvos.has("arena_deserto") and menu.alvos.has("arena_neo_shangai"), "as duas arenas para escolher")
	_confere(menu, "escolha da arena")
	await _foto_em("escolha")
	# fila
	menu.abrir_janela("salas")
	await _ate(func(): return menu._online.servidor_ok)
	await esperar(6)
	_confere(menu, "fila")
	await _foto_em("fila")
	await _apertar(menu, "trocar_arena")
	ver(Arenas.escolhida() == "neo_shangai" and "NEO SHANGAI" in _textos(menu._ui), "a fila troca de arena")
	_confere(menu, "fila neo")
	# sala
	menu.abrir_janela("criar")
	await esperar(6)
	_confere(menu, "criar deserto")
	await _foto_em("criar_deserto")
	await _apertar(menu, "arena_neo_shangai")
	ver(Salas.opcoes.arena == "neo_shangai" and int(Salas.opcoes.min_cars) >= 6, "a arena grande pede 6 carros ou mais")
	_confere(menu, "criar neo")
	await _foto_em("criar_neo")
	for modo in ["solo", "duo"]:
		if modo == "duo":
			menu.abrir_janela("criar")
			await esperar(6)
			await _apertar(menu, "mode_duo")
		await _apertar(menu, "criar")
		ver(await _ate(func(): return menu.janela == "lobby"), "%s: lobby" % modo)
		ver(mock.corpo_criar.arena == "neo_shangai" and int(mock.corpo_criar.min_cars) >= 6, "%s: arena e minimo no pedido" % modo)
		var cod: String = menu.salas.codigo()
		mock.salas[cod].max_cars = 10
		for i in (19 if modo == "duo" else 9):
			mock.salas[cod].players.append(mock.jogador("PilotoDaPoeira%02d" % i))
		var total := 20 if modo == "duo" else 10
		ver(await _ate(func(): return menu.salas.jogadores().size() == total), "%s: %d pessoas" % [modo, total])
		await esperar(6)
		ver(_textos(menu._ui).filter(func(t): return "PilotoDaPoeira" in t).size() >= 9, "%s: todos aparecem" % modo)
		_confere(menu, "lobby %s cheio" % modo)
		await _foto_em("lobby_" + modo)
		await _apertar(menu, "sair")
		await _ate(func(): return menu.janela != "lobby")
	# partida rapida em Neo Shangai: 10 no placar
	menu.jogar_em("neo_shangai")
	ver(await _ate(func(): return current_scene != null and current_scene.scene_file_path == "res://main.tscn"), "arena aberta")
	await esperar(150)
	var jogo := current_scene
	var p: Control = jogo.find_child("Placar", true, false)
	await _foto_em("jogo")
	var base: Dictionary = p.linhas[0].duplicate(true)
	p.set_process(false)
	p.set_physics_process(false)
	var linhas := []
	for i in 10:
		var l := base.duplicate(true)
		l.merge({"pos": i + 1, "car": i, "eu": i == 6, "nomes": ["PilotoDaPoeira%02d" % i], "saldo": 18 - i * 2, "kills": 10, "deaths": i}, true)
		linhas.append(l)
	p.linhas = linhas
	p.mostrar(true)
	p.linhas = linhas
	p.quadro.queue_redraw()
	await esperar(4)
	var r: Rect2 = p.rect_quadro()
	ver(p.linhas.size() == 10 and Rect2(Vector2.ZERO, p.size).encloses(r), "placar com 10 carros na tela %s" % r)
	var painel: Control = jogo.find_child("Painel", true, false)
	ver(not r.intersects(painel.rect_poder()), "placar com 10 carros livre do poder")
	ver(not r.has_point(p.size * 0.5), "placar com 10 carros livre da mira")
	if movel:
		var ctl: Control = jogo.find_child("Controles", true, false)
		ver(not r.intersects(Rect2(ctl.repouso() - Vector2.ONE * ctl.RAIO_BASE, Vector2.ONE * ctl.RAIO_BASE * 2.0)), "placar com 10 carros livre do analogico")
	await _foto_em("placar")
	for arq in [Online.arquivo_padrao, Perfil.arquivo]:
		DirAccess.remove_absolute(arq)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
