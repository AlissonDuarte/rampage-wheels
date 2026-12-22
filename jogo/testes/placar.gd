## Placar: anel de saldo, Tab, toque no anel, ordenacao, negativo e o fim da partida local.
## godot --headless --path jogo --script res://testes/placar.gd [-- --toque_teste] [-- --fotos=<pasta>, com janela]
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")
const Tela := preload("res://scripts/tela.gd")
const Placar := preload("res://scripts/placar.gd")

var falhas := 0
var jogo: Node
var p: Control
var fotos := ""
var toque := false

func _initialize() -> void:
	Perfil.arquivo = "user://perfil_teste.cfg"
	Perfil.do_menu = true
	toque = "--toque_teste" in OS.get_cmdline_user_args()
	Tela.forcar_toque = toque
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fotos="):
			fotos = a.substr(8)
	if fotos == "":
		root.size = Vector2i(1558, 720) if toque else Vector2i(1280, 720)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func quadros(n := 10) -> void:
	for i in n:
		await process_frame

func foto(nome: String) -> void:
	if fotos == "":
		return
	await quadros(6)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(fotos)
	root.get_texture().get_image().save_png(fotos.path_join(nome + ".png"))

func dedo(pos: Vector2) -> void:
	for apertou in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.index = 5
		ev.position = pos
		ev.pressed = apertou
		root.push_input(ev, true)

func tab(apertou: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_TAB
	ev.keycode = KEY_TAB
	ev.pressed = apertou
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func marcar(no: Node, abates: int, mortes: int, dano := 0.0) -> void:
	var d: Dictionary = jogo.combate.metricas._de(no)
	d.abates = abates
	d.mortes = mortes
	d.dano_causado = dano
	p.ler()

func _puras() -> void:
	var l := [{"pos": 0, "car": 0, "saldo": 2, "deaths": 2, "dano": 50.0}, {"pos": 0, "car": 1, "saldo": 5, "deaths": 1, "dano": 0.0},
		{"pos": 0, "car": 2, "saldo": 2, "deaths": 0, "dano": 1.0}, {"pos": 0, "car": 3, "saldo": 2, "deaths": 2, "dano": 90.0}, {"pos": 0, "car": 4, "saldo": 2, "deaths": 2, "dano": 90.0}]
	Placar.ordenar(l)
	ver(l.map(func(x): return x.car) == [1, 2, 3, 4, 0], "ordem: saldo, menos mortes, mais dano")
	ver(l.map(func(x): return x.pos) == [1, 2, 3, 3, 5], "empate divide a posicao")
	var srv := [{"pos": 2, "car": 0, "saldo": 2, "deaths": 0, "dano": 0.0}, {"pos": 1, "car": 1, "saldo": 2, "deaths": 0, "dano": 0.0}]
	Placar.ordenar(srv)
	ver(srv[0].car == 1 and srv[0].pos == 1, "online vale a posicao do servidor")
	var duo := [[0, "gunner", false, "Beto"], [0, "driver", false, "Ana"], [1, "driver", false, ""], [1, "gunner", false, ""], [2, "driver", true, ""], [2, "gunner", true, ""]]
	ver(Placar.nomes(duo, 0, true) == ["Ana", "Beto"], "duo mostra os dois nomes, motorista primeiro")
	ver(Placar.nomes(duo, 1, false) == ["Dupla 2"] and Placar.nomes(duo, 1, true) == ["Você + parceiro"] and Placar.nomes(duo, 2, false) == ["Bot 3"], "duo sem nomes do backend")
	ver(Placar.nomes([], 0, true) == ["Você"] and Placar.nomes([], 1, false) == ["Jogador 2"] and Placar.nomes([], 1, false, true) == ["Bot 2"], "servidor antigo: nomes de sempre")

func _rodar() -> void:
	_puras()
	jogo = load("res://main.tscn").instantiate()
	root.add_child(jogo)
	current_scene = jogo
	await quadros(30)
	p = jogo.find_child("Placar", true, false)
	jogo.combate.metricas.set_physics_process(false) # os numeros sao os do teste
	for c in jogo.combate.todos():
		c.set_physics_process(false)
		if c.piloto:
			c.piloto.set_physics_process(false)
	var painel: Control = jogo.find_child("Painel", true, false)
	var m: Node = jogo.combate.metricas
	m.tempo = 0.0
	var eu: Node = jogo.carro
	var bots: Array = jogo.combate.inimigos
	marcar(eu, 0, 0)
	ver(p.linhas.size() == 5 and p.saldo == 0 and p.fracao() == 0.0, "comeca em 0, com os 5 carros")
	ver(p.relogio() == "12:00", "12 minutos no relogio (%s)" % p.relogio())
	marcar(eu, 5, 2)
	ver(p.saldo == 8 and is_equal_approx(p.fracao(), 0.4) and p._t_pulso < 0.05, "saldo 5x2-2 = 8, anel em 40%% e pulso")
	marcar(bots[0], 6, 1, 300.0)
	marcar(bots[1], 1, 4)
	marcar(bots[2], 3, 2)
	marcar(bots[3], 0, 1)
	ver(p.linhas.map(func(l): return l.saldo) == [11, 8, 4, -1, -2], "linhas em ordem de saldo")
	ver(p.linhas[1].eu and p.linhas[1].pos == 2, "minha linha marcada, em 2o")
	m.tempo = 200.0
	p.ler()
	ver(p.relogio() == "08:40" and not p.no_fim() and not p.perto(), "tempo restante em mm:ss, sem destaque")
	await quadros(40)
	await foto("fechado")

	# abrir
	var meio: Vector2 = painel.centro_velocimetro()
	if toque:
		var c: Control = jogo.find_child("Controles", true, false)
		for nome in c.BOTOES:
			ver(not p.no_anel(c.centro(nome)) and c.centro(nome).distance_to(meio) > Placar.RAIO + 14.0 + c.BOTOES[nome][0], "anel nao encosta no botao " + nome)
		dedo(meio + Vector2(0, Placar.RAIO))
		await quadros(3)
		ver(p.aberto and p.quadro.visible, "tocar no anel abre")
		var stick: Vector2 = c.repouso()
		ver(not p.rect_quadro().intersects(Rect2(stick - Vector2.ONE * c.RAIO_BASE, Vector2.ONE * c.RAIO_BASE * 2.0)), "painel acima do analogico")
		ver(not p.rect_quadro().intersects(Rect2(c.centro("pausa") - Vector2(34, 34), Vector2(68, 68))), "painel nao cobre a pausa")
	else:
		tab(true)
		await quadros(3)
		ver(p.aberto and p.quadro.visible and not jogo.mira.ativa == false, "segurar Tab abre e nao troca de lugar")
	var r: Rect2 = p.rect_quadro()
	ver(Rect2(Vector2.ZERO, p.size).encloses(r), "painel dentro da tela %s" % r)
	ver(not r.grow(40.0).has_point(p.size * 0.5) and not r.intersects(painel.rect_poder()), "painel nao cobre a mira nem o poder")
	ver(not r.intersects(Rect2(meio - Vector2(114, 100), Vector2(228, 200))), "painel nao cobre o velocimetro")
	var base: Control = jogo.find_child("VoltarBase", true, false)
	if toque:
		ver(not r.has_point(base.centro() + Vector2(34, 0)), "painel nao cobre o voltar a base")
	var filhos: int = p.quadro.get_child_count()
	await foto("aberto")
	if fotos != "": # duo: dois nomes por carro
		p._t_ler = 99.0
		for i in p.linhas.size():
			p.linhas[i].nomes = [["Relâmpago77", "Beto"], ["Ana", "MotoristaDoDeserto"], ["Dupla 3"], ["Bot 4"], ["Você + parceiro"]][i]
		await foto("duo")
		p._t_ler = 0.0
	marcar(bots[2], 9, 2)
	await quadros(3)
	ver(p.linhas[0].saldo == 16 and p.quadro.get_child_count() == filhos, "atualiza aberto sem recriar nos")
	if toque:
		for i in 4:
			dedo(meio)
		await quadros(2)
		ver(p.aberto, "4 toques rapidos contam 4 vezes")
		dedo(meio)
		await quadros(2)
	else:
		tab(false)
		await quadros(3)
		var antes: bool = jogo.mira.ativa
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_E
		ev.pressed = true
		Input.parse_input_event(ev)
		await quadros(2)
		ver(jogo.mira.ativa != antes, "E troca de lugar")
		ev = ev.duplicate()
		ev.pressed = false
		Input.parse_input_event(ev)
	ver(not p.aberto and not p.quadro.visible, "fecha")

	# negativo, destaque e fim
	marcar(eu, 0, 3)
	ver(p.saldo == -3 and p.fracao() == 0.0 and Placar.menos(-3) == "−3", "saldo negativo: anel vazio")
	await quadros(40)
	await foto("negativo")
	marcar(eu, 9, 2)
	m.tempo = 675.0
	p.ler()
	ver(p.perto() and p.no_fim() and p.relogio() == "00:45", "destaque com 4 pontos ou 1 minuto")
	await quadros(40)
	await foto("quase")
	marcar(eu, 10, 0)
	await quadros(5)
	ver(jogo.has_node("ResultadoLocal") and paused, "partida local acaba em 20 pontos")
	paused = false
	jogo.get_node("ResultadoLocal").free()
	marcar(eu, 1, 0)
	m.tempo = 721.0
	p.ler()
	await quadros(2)
	ver(jogo.has_node("ResultadoLocal"), "partida local acaba aos 12 minutos")
	m.zerar() # nao grava CSV
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
