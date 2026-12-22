## Tela de perfil com servidor simulado: visao geral, historico, abas em breve, troca de foto e os estados vazio,
## sem elo, sem rede, servidor antigo e sem conta.
## godot --headless --path jogo --script res://testes/perfil_tela.gd [-- --perfil-mobile --toque]   Com --fotos=<pasta> salva as telas.
extends "res://testes/rank.gd"

var perfil_dados := {}
var partidas := []
var avatar_ok := true

func _exemplo() -> Dictionary:
	partidas = []
	for i in 20:
		partidas.append({"match_id": "m%d" % i, "result": "loss" if i % 5 == 2 else "win", "placement": i % 5 + 1, "car_model": null if i == 7 else i % 5, "skin": "night_city" if i % 5 == 2 else null,
			"kills": 12 - i % 9, "damage": 18400 - i * 700, "finished_at": "2026-12-%02dT14:05:00Z" % (22 - i)})
	return {"nickname": "PILOTO_X", "level": 42, "xp": 4200, "avatar": "", "avatar_border": "nitro",
		"rank": {"has_elo": true, "trophies": 1350, "tier": "nitro", "name": "Nitro", "division": 2},
		"totals": {"matches": 50, "wins": 31, "win_rate": 0.624, "kills": 210, "deaths": 90, "damage": 920000, "orbs": 342, "distance_m": 142600, "damage_healed": 6240},
		"averages": {"damage": 18400.0},
		"radar": [{"id": "damage", "grade": "S", "value": 18400}, {"id": "orbs", "grade": "A", "value": 6.8}, {"id": "distance", "grade": "C", "value": 2852},
			{"id": "heal", "grade": "B", "value": 124.8}, {"id": "kills", "grade": "A", "value": 4.2}, {"id": "wins", "grade": "A", "value": 62}],
		"top_cars": [{"model": 2, "skin": "night_city", "matches": 160, "mastery": 5, "mastery_name": "V"}, {"model": 1, "skin": null, "matches": 80, "mastery": 4, "mastery_name": "IV"},
			{"model": 0, "skin": "padrao", "matches": 31, "mastery": 3, "mastery_name": "III"}],
		"recent": ["win", "win", "loss", "win", "win"]}

func _servidor(metodo: int, rota: String, corpo: Variant = null) -> Dictionary:
	if modo == "sem_rede":
		return {"ok": false, "codigo": 0, "dados": null}
	if rota.begins_with("/v1/profile/history"):
		return {"ok": modo == "ok", "codigo": 200 if modo == "ok" else 404, "dados": JSON.parse_string(JSON.stringify({"matches": partidas}))}
	if rota == "/v1/profile/avatar":
		chamadas.append(corpo)
		if avatar_ok:
			perfil_dados.avatar = corpo.avatar
		return {"ok": avatar_ok, "codigo": 200 if avatar_ok else 500, "dados": perfil_dados}
	if rota == "/v1/profile":
		var d: Dictionary = perfil_dados if modo == "ok" else {"nickname": "PILOTO_X", "level": 3, "xp": 10, "avatar": "", "country": ""}
		return {"ok": true, "codigo": 200, "dados": JSON.parse_string(JSON.stringify(d))}
	return super(metodo, rota)

func _tem(menu: Control, nome: String) -> bool:
	return menu._ui.find_child(nome, true, false) != null

func _texto_de(menu: Control, nome: String) -> String:
	var l: Label = menu._ui.find_child(nome, true, false)
	return l.text if l else "(nada)"

func _abrir_perfil() -> Control:
	var menu := await _abrir_menu()
	await clicar(menu.alvos["perfil"].position + Vector2(30, 40))
	await esperar(12)
	return menu

func _rodar() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1792, 828) if "--perfil-mobile" in OS.get_cmdline_user_args() else Vector2i(1280, 720)
	# arquivos proprios: pode rodar junto dos outros testes
	var fim := "cel" if "--perfil-mobile" in OS.get_cmdline_user_args() else "pc"
	Perfil.arquivo = "user://perfil_teste_tela_%s.cfg" % fim
	Online.arquivo_padrao = "user://online_teste_tela_%s.cfg" % fim
	Online._sessoes.clear()
	var guardado := ConfigFile.new()
	guardado.set_value("servidor", "url", "http://127.0.0.1:9")
	guardado.set_value("conta", "refresh", "token-de-teste")
	guardado.save(Online.arquivo_padrao)
	var Diario: GDScript = load("res://scripts/diario.gd")
	var MP: GDScript = load("res://scripts/menu_perfil.gd")
	var Emblema: GDScript = load("res://scripts/emblema.gd")
	Diario.falso = _servidor
	daily.login.claimed = true
	perfil_dados = _exemplo()
	Perfil.skins["interceptador"] = "night_city"
	var menu := await _abrir_perfil()
	var t := _textos(menu._ui)
	ver(menu.tela == "perfil" and menu.conta == null, "o cartao da tela inicial abre o perfil")
	ver("PERFIL" in t and "NV 42" in t and "PILOTO_X" in t and "NITRO II" in t and "TAXA DE VITÓRIAS: 62%" in t, "faixa: nivel, nome, elo e taxa")
	ver(_tem(menu, "Borda_nitro") and _tem(menu, "Emblema_nitro") and _tem(menu, "Foto_piloto"), "foto com a borda do elo")
	ver(menu._ui.find_children("Vitoria*", "", true, false).size() + menu._ui.find_children("Derrota*", "", true, false).size() == 5 and t.count("D") == 1, "ultimas 5 partidas")
	ver("MAESTRIA V" in t and "MAESTRIA IV" in t and "MAESTRIA III" in t and _tem(menu, "Usado_interceptador"), "tres carros com maestria")
	var carro: TextureRect = menu._ui.find_child("CarroPerfil", true, false)
	ver(carro != null and carro.texture.resource_path.ends_with("carro_interceptador_night_city.webp"), "carro mais usado, com a skin equipada")
	ver(range(4).map(func(i): return _texto_de(menu, "Numero_%d" % i)) == ["18,4K", "342", "142 KM", "6,2K"], "quatro numeros")
	ver(menu._ui.find_child("Radar", true, false).get_meta("notas") == ["S", "A", "C", "B", "A", "A"] and _texto_de(menu, "Nota_distance") == "C", "radar na ordem dos eixos")
	_layout(menu, "visao geral")
	await _foto_em("geral")
	# rank por cima do perfil
	await clicar(menu.alvos["rank"].get_center())
	await esperar()
	ver(menu.janela == "rank", "o elo abre o ranking")
	await clicar(menu.alvos["fechar"].get_center())
	await esperar()
	ver(menu.tela == "perfil" and menu.janela == "", "fechar volta ao perfil")
	# troca de foto
	await clicar(menu.alvos["avatar"].get_center())
	await esperar()
	ver(menu.janela == "avatar" and "EM USO" in _textos(menu._ui) and not menu.alvos.has("foto_piloto"), "seletor de foto")
	_layout(menu, "seletor")
	await _foto_em("seletor")
	avatar_ok = false
	await clicar(menu.alvos["foto_piloto_azul"].get_center())
	await esperar(12)
	ver(menu.janela == "avatar" and "Não deu para trocar a foto. Tente de novo." in _textos(menu._ui) and MP.avatar(menu.diario.perfil) == "piloto", "falha na troca avisa e nao muda")
	avatar_ok = true
	await clicar(menu.alvos["foto_piloto_azul"].get_center())
	await esperar(12)
	ver(menu.janela == "" and _tem(menu, "Foto_piloto_azul") and chamadas[-1] is Dictionary and chamadas[-1].avatar == "piloto_azul", "foto trocada no servidor e na tela")
	# historico
	await clicar(menu.alvos["aba_historico"].get_center())
	await esperar(12)
	var rolo: ScrollContainer = menu._ui.find_child("RoloHistorico", true, false)
	t = _textos(menu._ui)
	ver(rolo != null and _tem(menu, "Partida_19") and "COLOCAÇÃO" in t and "18,4K" in t and "1º" in t, "historico com 20 partidas")
	_layout(menu, "historico")
	await _foto_em("historico")
	var meio := rolo.get_global_rect().get_center()
	if DisplayServer.is_touchscreen_available(): # sem tela de toque o ScrollContainer ignora o arrasto
		await _arrastar(meio)
	else:
		for i in 6:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_WHEEL_DOWN
			e.pressed = true
			e.position = meio
			e.global_position = meio
			root.push_input(e, true)
			await process_frame
			e = e.duplicate()
			e.pressed = false
			root.push_input(e, true)
			await process_frame
	await esperar()
	ver(rolo.scroll_vertical > 60, "lista rola (%d)" % rolo.scroll_vertical)
	for a in ["ranqueada", "conquistas"]:
		await clicar(menu.alvos["aba_" + a].get_center())
		await esperar()
		ver("EM BREVE" in _textos(menu._ui), a + " em breve")
	await _foto_em("em_breve")
	await clicar(menu.alvos["voltar"].get_center())
	await esperar(12)
	ver(menu.tela == "inicio" and _tem(menu, "FotoPerfil"), "voltar: a tela inicial mostra a foto escolhida")
	await _foto_em("inicio")
	# conta nova: nenhuma partida
	perfil_dados = {"nickname": "Novato_com_nome_20ch", "level": 1, "xp": 0, "avatar": "x", "avatar_border": "none", "rank": {"has_elo": false, "trophies": 0, "tier": null, "name": null, "division": null},
		"totals": {"matches": 0, "win_rate": null, "orbs": 0, "distance_m": 0, "damage_healed": 0}, "averages": null, "radar": MP.EIXOS.map(func(e): return {"id": e[0], "grade": null, "value": null}), "top_cars": [], "recent": []}
	partidas = []
	menu = await _abrir_perfil()
	t = _textos(menu._ui)
	ver("SEM ELO" in t and _tem(menu, "Borda_sem_elo") and "TAXA DE VITÓRIAS: —" in t and range(4).all(func(i): return _texto_de(menu, "Numero_%d" % i) == "—"), "sem partidas: SEM ELO e tracos, nada inventado")
	carro = menu._ui.find_child("CarroPerfil", true, false)
	ver(carro != null and MP.EIXOS.all(func(e): return _texto_de(menu, "Nota_" + e[0]) == "—"), "sem partidas: carro equipado e radar vazio")
	_layout(menu, "vazio")
	await _foto_em("vazio")
	await clicar(menu.alvos["aba_historico"].get_center())
	await esperar(12)
	ver("Nenhuma partida online ainda" in _textos(menu._ui), "historico vazio")
	# servidor antigo: so nome e nivel
	modo = "antigo"
	menu = await _abrir_perfil()
	t = _textos(menu._ui)
	ver("NV 3" in t and _texto_de(menu, "EloPerfil") == "—" and not menu.alvos.has("tentar"), "servidor antigo: nome, nivel e tracos")
	await clicar(menu.alvos["aba_historico"].get_center())
	await esperar(12)
	ver("Não deu para carregar o histórico" in _textos(menu._ui) and menu.alvos.has("tentar"), "servidor antigo: historico avisa")
	# sem rede, e a rede volta
	modo = "sem_rede"
	menu = await _abrir_perfil()
	ver("Não deu para carregar o perfil" in _textos(menu._ui), "sem rede: avisa")
	_layout(menu, "sem rede")
	await _foto_em("sem_rede")
	modo = "ok"
	perfil_dados = _exemplo()
	await clicar(menu.alvos["tentar"].get_center())
	await esperar(12)
	ver("NV 42" in _textos(menu._ui), "TENTAR DE NOVO carrega")
	# conta e saida
	await clicar(menu.alvos["conta"].get_center())
	await esperar()
	ver(menu.conta != null, "CONTA abre a tela da conta")
	menu.fechar_conta()
	await esperar()
	# sem conta
	Diario.falso = Callable()
	menu.diario.esquecer()
	menu._online._limpar_sessao()
	menu.montar()
	await esperar()
	ver("Entre ou crie uma conta para ver seu perfil." in _textos(menu._ui) and menu.alvos.has("entrar"), "sem conta: pede para entrar")
	_layout(menu, "sem conta")
	await _foto_em("sem_conta")
	menu.abrir("inicio")
	await esperar(12)
	await clicar(menu.alvos["perfil"].position + Vector2(30, 40))
	await esperar()
	ver(menu.tela == "inicio" and menu.conta != null and menu.conta.motivo.contains("perfil"), "sem conta: o cartao abre o login")
	# as bordas de todos os elos
	menu.visible = false
	var folha := Control.new()
	root.add_child(folha)
	for i in Emblema.TIERS.size() + 1:
		var g := Control.new()
		g.position = Vector2(30 + (i % 5) * 245, 60 + (i / 5) * 280)
		g.size = Vector2(230, 200)
		folha.add_child(g)
		MP.borda(menu, g, Vector2(115, 100), 84.0, Emblema.TIERS[i - 1] if i > 0 else "", MP.AVATARES[i % 4])
	await _foto_em("bordas")
	for arq in [Online.arquivo_padrao, Perfil.arquivo]:
		DirAccess.remove_absolute(arq)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

func _arrastar(de: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.position = de
	e.pressed = true
	root.push_input(e, true)
	await process_frame
	for i in 10:
		var d := InputEventScreenDrag.new()
		d.position = de - Vector2(0, 15 * (i + 1))
		d.relative = Vector2(0, -15)
		root.push_input(d, true)
		await process_frame
	e = e.duplicate()
	e.pressed = false
	e.position = de - Vector2(0, 150)
	root.push_input(e, true)
