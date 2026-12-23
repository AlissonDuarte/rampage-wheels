## Trilha: arquivos, loop, camadas pelo andamento da partida, passagens e as chamadas do jogo.
## godot --headless --path jogo --script res://testes/musica.gd
extends "res://testes/diario.gd"

func _andar(m: Node, s: float) -> void:
	for i in roundi(s * 20.0):
		m._process(0.05)

func _db(m: Node, i: int) -> float:
	return m._sinc.get_sync_stream_volume(i)

func _rodar() -> void:
	var m: Node = root.get_node("Musica")
	ver(m.tocando == "" and m.get_child_count() == 0, "nada carregado antes de alguem pedir (servidor)")
	# arquivos
	for c in [m.MENU] + m.CAMADAS:
		var o: AudioStreamOggVorbis = load(c)
		ver(o.loop and o.loop_offset == 0.0 and absf(o.get_length() - (60.0 if c == m.MENU else 30.0)) < 0.01, "%s: loop inteiro" % c.get_file())
	# menu
	m.menu()
	var bus := AudioServer.get_bus_index("Musica")
	ver(bus >= 0 and is_equal_approx(AudioServer.get_bus_volume_db(bus), -12.0) and AudioServer.get_bus_send(bus) == &"Master", "bus Musica em -12 dB")
	_andar(m, 1.1)
	ver(m._menu.playing and m._menu.bus == &"Musica" and is_zero_approx(m._menu.volume_db), "menu tocando em 0 dB")
	await esperar(10)
	# partida: inicio
	m.partida()
	_andar(m, 0.5)
	ver(m._menu.playing and absf(m._k[m._menu] - 0.5) < 0.06 and absf(m._k[m._partida] - 0.5) < 0.06, "passagem do menu para a partida cruzada")
	_andar(m, 0.7)
	ver(not m._menu.playing and m._partida.playing and is_zero_approx(m._partida.volume_db), "em 1 s o menu some e a partida fica cheia")
	ver(m._sinc.stream_count == 3 and _db(m, 0) == 0.0 and _db(m, 1) <= -79.9 and _db(m, 2) <= -79.9, "comeca so com a base")
	m.progresso(-1.0, 19, 20)
	ver(not m.ligada[1], "treino e relay ficam na base")
	m.progresso(720.0, 0, 20)
	m.progresso(361.0, 9, 20)
	_andar(m, 3.0)
	ver(not m.ligada[1] and _db(m, 1) <= -79.9, "antes da metade nada muda")
	# meio: pelo tempo
	m.progresso(360.0, 3, 20)
	ver(m.ligada[1] and not m.ligada[2] and m._espera[1] > 0.0 and m._espera[1] <= m.COMPASSO, "metade: a tensao entra no proximo compasso")
	_andar(m, m._espera[1] + 3.0)
	ver(absf(m.nivel[1] - 0.5) < 0.04 and absf(_db(m, 1) - linear_to_db(0.5)) < 0.7, "rampa em amplitude, 6 s")
	_andar(m, 3.2)
	ver(is_zero_approx(_db(m, 1)) and _db(m, 2) <= -79.9, "tensao cheia, reta final muda")
	m.progresso(355.0, 1, 20)
	_andar(m, 1.0)
	ver(is_zero_approx(_db(m, 1)), "nao volta se o lider perder pontos")
	# reta final: pelo tempo
	m.progresso(145.0, 3, 20)
	ver(not m.ligada[2], "ainda nao e a reta final")
	m.progresso(144.0, 3, 20)
	_andar(m, m.COMPASSO + 8.2)
	ver(m.ligada[2] and is_zero_approx(_db(m, 2)) and is_zero_approx(_db(m, 1)) and _db(m, 0) == 0.0, "80%: as tres cheias em 8 s")
	m.encerrar()
	_andar(m, 0.75)
	ver(m._partida.playing and absf(m._k[m._partida] - 0.5) < 0.05, "fim: some aos poucos")
	_andar(m, 0.9)
	ver(not m._partida.playing and m.tocando == "", "e para em 1,5 s")
	# outros gatilhos
	for caso in [[700.0, 10, 20, true, false, "lider com metade da meta"], [700.0, 17, 20, true, true, "lider com 17"], [90.0, 0, 20, true, true, "faltam 90 s"], [700.0, 5, 10, true, false, "meta menor"]]:
		m.partida()
		ver(m.ligada == [true, false, false] and _db(m, 2) <= -79.9, "partida nova volta para a base")
		m._duracao = 720.0 if caso[0] > 100.0 else 0.0
		m.progresso(caso[0], caso[1], caso[2])
		ver(m.ligada[1] == caso[3] and m.ligada[2] == caso[4], caso[5])
	# o jogo de verdade
	var P: GDScript = load("res://scripts/perfil.gd")
	P.arquivo = "user://perfil_teste_musica_%d.cfg" % OS.get_process_id()
	change_scene_to_file("res://menu.tscn")
	await esperar(90)
	ver(m.tocando == "menu" and m._menu.playing and not m._partida.playing, "o menu troca a musica")
	var tocador: AudioStreamPlayback = m._menu.get_stream_playback()
	var menu: Control = current_scene
	for t in ["garagem", "loja", "perfil", "inicio"]:
		menu.abrir(t)
		await esperar(3)
	menu.abrir_janela("opcoes")
	await esperar(3)
	ver(m._menu.playing and m._menu.get_stream_playback() == tocador, "garagem, loja, perfil e janelas nao recomecam a musica")
	P.do_menu = true
	P.online = {}
	change_scene_to_file("res://main.tscn")
	await esperar(90)
	ver(m.tocando == "partida" and m._partida.playing and not m._menu.playing and not m.ligada[1], "a arena toca a partida, so a base")
	var metricas: Node = current_scene.combate.metricas
	metricas.tempo = 400.0
	await esperar(20)
	ver(m.ligada[1] and not m.ligada[2], "o placar liga a tensao")
	metricas.tempo = 640.0
	await esperar(20)
	ver(m.ligada[2], "e a reta final")
	metricas.dano(current_scene.carro, current_scene.combate.inimigos[0], 40.0)
	current_scene.get_node("Pausa")._sair()
	await esperar(110)
	ver(paused and m.tocando == "" and not m._partida.playing, "o resultado apaga a musica, com o jogo parado")
	current_scene.get_node("ResultadoLocal")._voltar()
	await esperar(90)
	ver(m.tocando == "menu" and m._menu.playing and is_zero_approx(m._menu.volume_db), "de volta ao menu, a musica do menu")
	DirAccess.remove_absolute(P.arquivo)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
