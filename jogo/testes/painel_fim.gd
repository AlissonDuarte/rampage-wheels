## Resultado da partida (podio): local e online, menos de 3 carros, muitos jogadores, empate, botao de animacao e JOGAR NOVAMENTE.
## godot --headless --path jogo --script res://testes/painel_fim.gd [-- --perfil-mobile --toque]   Com janela e --fotos=<pasta> salva as telas.
extends "res://testes/diario.gd"

class CarroFalso extends Node:
	var MODELOS: Array = load("res://scripts/carro.gd").MODELOS
	var modelo := 0
	var skin_rede := ""

class RedeFalsa extends Node:
	var gente := []
	var carro: Node
	var remotos := {}

static func metrica(nome: String, carro: String, nivel: String, abates: int, mortes: int, dano: int) -> Dictionary:
	return {"nome": nome, "carro": carro, "nivel": nivel, "abates": abates, "mortes": mortes, "dano_causado": dano}

func _novo(pai: Node = root) -> CanvasLayer:
	var f: CanvasLayer = load("res://scripts/fim_partida.gd").new()
	pai.add_child(f)
	return f

func _visiveis(f: Node) -> Array:
	return f.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)

## Nada fora da tela (as linhas roladas contam pela area da lista), botoes de toque e nenhum texto por cima de outro no rodape.
func _cabe(f: Node, nome: String) -> void:
	var tela := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var rolo: Control = f.find_child("Linhas", true, false)
	var fora := f.find_children("*", "Control", true, false).filter(func(c): return (c is Label or c is Button) and c.is_visible_in_tree() and not rolo.is_ancestor_of(c) and not tela.encloses(c.get_global_rect()))
	ver(fora.is_empty() and tela.encloses(rolo.get_global_rect()), "%s: cabe na tela %s" % [nome, str(fora.map(func(c): return [c.name, c.get("text"), c.get_global_rect()]))])
	var rodape: Control = f._painel.rodape
	var tabela: Control = f.find_child("Tabela", true, false)
	var volta: Control = f.find_child("Voltar", true, false)
	ver(rodape.get_global_rect().end.x <= volta.get_global_rect().position.x and tabela.get_global_rect().end.y <= rodape.get_global_rect().position.y, "%s: rodape livre da tabela e dos botoes" % nome)
	if "--toque" in OS.get_cmdline_user_args():
		ver(f.find_children("*", "Button", true, false).all(func(b): return b.size.x >= 84.0 and b.size.y >= 84.0), "%s: alvos de 44 pt" % nome)

## Cada carro com a sombra embaixo, a roda da frente no tampo do pedestal, entre os holofotes e livre do cartao.
func _no_piso(f: Node, n: int, nome: String) -> void:
	var p: Control = f._painel
	for i in n:
		var c: TextureRect = f.find_child("Carro_%d" % (i + 1), true, false)
		var s: TextureRect = f.find_child("Sombra_%d" % (i + 1), true, false)
		if c == null or s == null:
			ver(false, "%s: carro %d com sombra" % [nome, i + 1])
			continue
		var im := c.texture.get_image()
		if im.is_compressed():
			im.decompress()
		var u := Rect2(im.get_used_rect())
		var k := c.size.x / im.get_width()
		var r := Rect2(c.position + u.position * k, u.size * k)
		var topo: float = p._na(Vector2(0, [331.0, 370.0, 391.0][i])).y # beirada da frente do tampo, na arte
		var meio: float = p._na(p.PE[i]).x
		var cartao: Control = f.find_child("Cartao_%d" % (i + 1), true, false)
		ver(r.end.y <= topo + 1.0 and r.end.y >= topo - 7.0 * p._k and absf(r.get_center().x - meio) < 6.0 and r.size.x < 275.0 * p._k and s.position.is_equal_approx(c.position) and s.get_index() < c.get_index() and cartao.position.y + cartao.size.y <= r.position.y + 1.0,
			"%s: carro %d apoiado no pedestal, com sombra e livre do cartao" % [nome, i + 1])

func _rodar() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
		root.size = Vector2i(1792, 828) if "--perfil-mobile" in OS.get_cmdline_user_args() else Vector2i(1280, 720)
	var P: GDScript = load("res://scripts/perfil.gd")
	P.arquivo = "user://perfil_teste_painel_%d.cfg" % OS.get_process_id()
	DirAccess.remove_absolute(P.arquivo)
	P.escolhido = 2
	P.skins = {"interceptador": "night_city"}
	P.animacao = true
	P.salvar()
	var tudo := [metrica("Você", "Interceptador", "jogador", 13, 13, 1920), metrica("Bot 1", "Mini Tanque", "facil", 12, 8, 3020), metrica("Bot 3", "Buggy", "facil", 13, 13, 4085),
		metrica("Bot 2", "Razor", "facil", 11, 10, 2838), metrica("Bot 4", "Tanuki", "facil", 12, 17, 2326)]
	# local, animado
	var f := _novo()
	paused = true
	f.mostrar_local(tudo)
	var painel: Control = f._painel
	await esperar(3)
	ver(root.disable_3d, "a arena atras nao e desenhada")
	ver(painel.linhas.map(func(l): return l.nome) == ["Bot 1", "Bot 3", "Você", "Bot 2", "Bot 4"], "ordem do placar")
	ver(painel.linhas.slice(0, 3).map(func(l): return l.arq) == ["tanque", "carro", "interceptador"] and painel.linhas[2].skin == "night_city" and painel.linhas[1].skin == "padrao", "podio com o modelo e a skin de cada carro")
	var t := _visiveis(f)
	ver("RESULTADO DA PARTIDA" in t and "PARTIDA LOCAL CONTRA BOTS" in t and "BOT 1" in t and " · VENCEDOR" in t and " · 2º LUGAR" in t and " · 3º LUGAR" in t and "VOCÊ" in t and "ON" in t, "titulo, cartoes e selo do jogador")
	ver("Sem prêmios: moedas, XP, troféus e missões só nas partidas online." in t, "aviso local")
	ver(f.find_children("SeloVoce", "", true, false).size() == 1 and f.find_children("Trofeu", "", true, false).size() == 3, "um selo VOCÊ e tres trofeus")
	await esperar(130)
	ver(painel._particulas.all(func(p): return p.emitting and p.visible) and painel._palco.scale.is_equal_approx(Vector2.ONE) and painel._entram.all(func(e): return e[0].position.is_equal_approx(e[1]) and e[0].modulate == Color.WHITE), "animado: tudo assenta no lugar, com confete e faiscas, mesmo com o jogo parado")
	_cabe(f, "local")
	_no_piso(f, 3, "local")
	ver(f.find_children("*", "SubViewport", true, false).is_empty(), "podio sem 3D")
	for arq in load("res://scripts/vitrine.gd").VARIANTE:
		for sk in load("res://scripts/skins.gd").do_carro(arq):
			for fim in ["", "_sombra"]:
				ver(ResourceLoader.exists("res://menu/fim/carros/%s_%s%s.webp" % [arq, sk.id, fim]), "foto do podio: %s %s%s" % [arq, sk.id, fim])
	await _foto_em("local_animado")
	# desliga e liga
	await clicar(f.find_child("Animacao", true, false).get_global_rect().get_center())
	await esperar(3)
	ver(not P.animacao and "OFF" in _visiveis(f) and painel._cenas.is_empty() and painel._particulas.all(func(p): return not p.visible and not p.emitting), "desligar para tudo na hora")
	var c := ConfigFile.new()
	c.load(P.arquivo)
	ver(c.get_value("opcoes", "animacao") == false and c.get_value("garagem", "carro") == 2 and c.get_value("skins", "interceptador") == "night_city", "fica guardado sem mexer no resto do perfil")
	P.animacao = true
	P.carregar()
	ver(not P.animacao, "e volta desligado ao abrir o jogo")
	await _foto_em("local_parado")
	await clicar(f.find_child("Animacao", true, false).get_global_rect().get_center())
	await esperar(2)
	ver(P.animacao and not painel._cenas.is_empty(), "ligar repete a entrada")
	P.mudar_animacao(false)
	f.free()
	paused = false
	ver(not root.disable_3d, "sair devolve o 3D")
	# menos de 3 carros
	for n in [2, 1, 0]:
		f = _novo()
		f.mostrar_local(tudo.slice(0, n))
		await esperar(12)
		ver(f.find_children("Cartao_*", "", true, false).size() == n and f._painel._palco.scale == Vector2.ONE and f._painel._cenas.is_empty(), "%d carro(s): so os cartoes que existem, parado" % n)
		_cabe(f, "%d carros" % n)
		if n == 2:
			await _foto_em("dois_carros")
		f.free()
	# muitos jogadores: a lista rola e mostra a linha do jogador
	var muitos := tudo.duplicate()
	for i in 7:
		muitos.append(metrica("Bot %d" % (i + 5), "Buggy", "facil", 20 - i, 3, 900 + i))
	f = _novo()
	f.mostrar_local(muitos)
	await esperar(12)
	var rolo: ScrollContainer = f.find_child("Linhas", true, false)
	ver(rolo.get_v_scroll_bar().visible and rolo.get_v_scroll_bar().max_value > rolo.size.y and rolo.get_global_rect().grow(1).encloses(f._painel._alvo.get_global_rect()), "12 jogadores: rola e ja mostra a linha do jogador")
	_cabe(f, "muitos")
	await _foto_em("muitos")
	f.free()
	# online: nomes da rede, carro que saiu, empate e motivo
	var rede := RedeFalsa.new()
	root.add_child(rede)
	rede.gente = [[0, "driver", false, "Alisson"], [1, "driver", false, "PilotoDaPoeira_99"], [2, "driver", true, ""], [3, "driver", false, "Zé"]]
	rede.carro = CarroFalso.new()
	rede.carro.modelo = 3
	rede.add_child(rede.carro)
	var outro := CarroFalso.new()
	outro.modelo = 1
	outro.skin_rede = "urutu_x"
	rede.add_child(outro)
	var robo := CarroFalso.new()
	robo.modelo = 2
	robo.skin_rede = "police"
	rede.add_child(robo)
	rede.remotos = {1: {"no": outro}, 2: {"no": robo}}
	P.online = {"custom": false, "ranked": true}
	f = _novo(rede)
	f.mostrar({"motivo": "alvo", "linhas": [{"car": 1, "pos": 1, "saldo": 20, "kills": 11, "deaths": 2, "dano": 2100, "bot": false}, {"car": 0, "pos": 1, "saldo": 20, "kills": 11, "deaths": 2, "dano": 2100, "bot": false},
		{"car": 2, "pos": 3, "saldo": -3, "kills": 0, "deaths": 3, "dano": 200, "bot": true}, {"car": 3, "pos": 4, "saldo": -4, "kills": 0, "deaths": 4, "dano": 100, "bot": false}]}, 0)
	await esperar(12)
	t = _visiveis(f)
	ver("PARTIDA ONLINE · META ALCANÇADA" in t and "PilotoDaPoeira_99" in t and "Bot 3" in t and "Zé" in t and "Você" in t and t.count(" · EMPATE") == 2 and "−3" in t, "online: motivo, nomes da rede, empate e saldo negativo")
	ver(f._painel.linhas.map(func(l): return l.arq) == ["tanque", "razor", "interceptador", ""] and f._painel.linhas[0].skin == "urutu_x" and f._painel.linhas[2].skin == "police", "online: modelo e skin da rede; quem saiu fica sem carro")
	ver(f._premio.text == "Gravando o resultado…" and not "Sem prêmios: moedas, XP, troféus e missões só nas partidas online." in t, "online: sem o aviso local")
	_cabe(f, "online")
	_no_piso(f, 3, "online")
	await _foto_em("online")
	f.find_child("JogarNovamente", true, false).pressed.emit()
	await esperar(10)
	ver(P.de_novo == "" and current_scene != null and current_scene.scene_file_path == "res://menu.tscn", "online: JOGAR NOVAMENTE volta ao menu, que consome o pedido")
	ver(current_scene.janela == "salas" or current_scene.conta != null, "e abre a partida online (ou pede a conta)")
	rede.queue_free()
	# local de verdade: JOGAR NOVAMENTE recomeca a arena
	P.do_menu = true
	P.online = {}
	change_scene_to_file("res://main.tscn")
	await esperar(10)
	var antes := current_scene.get_instance_id()
	var metricas: Node = current_scene.combate.metricas
	metricas.dano(current_scene.carro, current_scene.combate.inimigos[0], 40.0)
	current_scene.get_node("Pausa")._sair()
	await esperar(10)
	var fim: CanvasLayer = current_scene.get_node("ResultadoLocal")
	ver(paused and fim.visible, "partida local: resultado aberto")
	fim.find_child("JogarNovamente", true, false).pressed.emit()
	await esperar(20)
	ver(not paused and current_scene.get_instance_id() != antes and current_scene.scene_file_path == "res://main.tscn" and not current_scene.has_node("ResultadoLocal") and current_scene.combate.metricas.linhas().all(func(l): return int(l.abates) == 0), "JOGAR NOVAMENTE: arena nova, placar zerado")
	ver(not root.disable_3d, "com o 3D ligado")
	DirAccess.remove_absolute(P.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
