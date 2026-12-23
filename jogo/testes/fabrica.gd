## Arena 2. godot --headless --fixed-fps 60 --path jogo --script res://testes/fabrica.gd (com -- --foto=pasta, sem headless, salva imagens)
extends SceneTree

var falhas := 0

func _initialize() -> void:
	var main: Node3D = load("res://fabrica.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred(main)

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _rodar(main: Node3D) -> void:
	for i in 10:
		await physics_frame
	var arena: Node3D = main.arena
	ver(arena.pontos_de_partida().size() == 5, "5 largadas")
	ver(arena._pontas.size() == 5, "5 rampas")
	var cores := {}
	var presas: Array = []
	for e in arena.esferas_de_poder():
		cores[e.categoria] = int(cores.get(e.categoria, 0)) + 1
		var p := Vector2(e.base.x, e.base.z)
		if e.base.y < 4.0 and not arena._solto(p):
			presas.append(p)
	ver(cores.values().reduce(func(a, b): return a + b) == 25, "25 esferas %s" % [cores])
	ver(presas.is_empty(), "nenhuma esfera dentro de obstaculo %s" % [presas])
	# todos os pontos de passagem se alcancam
	var soltos := 0
	for i in arena._rotas.get_point_count():
		if arena._rotas.get_id_path(0, i).is_empty():
			soltos += 1
	ver(soltos == 0, "rotas ligadas (%d pontos, %d isolados)" % [arena._rotas.get_point_count(), soltos])
	ver(not arena.caminho_livre(Vector2(-40, 0), Vector2(40, 0)), "o destroco fica no meio do caminho")
	var via: Vector2 = arena.caminho(Vector2(-40, 0), Vector2(40, 0))
	ver(via != Vector2(40, 0) and arena.caminho_livre(Vector2(-40, 0), via), "rota contorna o destroco por %s" % via)
	for t in arena.pontos_de_partida():
		ver(arena._no_visivel(Vector2(t.origin.x, t.origin.z)) >= 0, "largada %s ligada as rotas" % t.origin)
	# partida so de bots observada: quanto cada um anda e quantas vezes encalha
	main.mira.sentar(false)
	main.carro.morto = true
	main.carro.renasce = 1e9
	main.carro.global_position = Vector3(0, -15, 0)
	main.get_node("Bots").mudar("misto")
	var carros: Array = main.combate.inimigos.duplicate()
	var antes := {}
	var andou := {}
	var fora := 0
	for c in carros:
		antes[c] = c.global_position
		andou[c] = 0.0
	for f in 60 * 120:
		await physics_frame
		if f % 30 == 0:
			for c in carros:
				andou[c] += minf(c.global_position.distance_to(antes[c]), 40.0)
				antes[c] = c.global_position
				if c.global_position.y < -1.0 or Vector2(c.global_position.x, c.global_position.z).length() > 140.0:
					fora += 1
	print("carros %d; metros em 120 s: %s" % [carros.size(), andou.values().map(func(v): return int(v))])
	var encalhes: Array = carros.map(func(c): return c.piloto._encalhes if c.piloto != null and "_encalhes" in c.piloto else -1)
	print("encalhes: %s; rampa/pos finais: %s" % [encalhes, carros.map(func(c): return Vector3i(c.global_position))])
	ver(andou.values().min() > 400.0, "todos os bots circulam")
	print(main.combate.metricas.linhas())
	ver(fora == 0, "ninguem saiu do paredao (%d)" % fora)
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--foto="):
			await _fotos(main, a.substr(7))
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

func _fotos(main: Node3D, pasta: String) -> void:
	paused = true
	var cam := Camera3D.new()
	cam.far = 1500.0
	main.add_child(cam)
	cam.current = true
	var env: Environment = main.arena.find_children("*", "WorldEnvironment", false, false)[0].environment
	env.fog_enabled = false
	for g in main.arena.find_children("*", "GeometryInstance3D", true, false):
		g.visibility_range_end = 0.0
	for c in main.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	for d in [["01_cima", Vector3(0, 320, 150), Vector3(0, 0, 8)], ["02_geral", Vector3(-140, 80, 170), Vector3(0, 0, -15)], ["03_largada", Vector3(0, 7, 124), Vector3(0, 3, 40)], ["04_centro", Vector3(40, 12, 40), Vector3(-10, 2, -50)]]:
		cam.look_at_from_position(d[1], d[2])
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(pasta.path_join(d[0] + ".png"))
	main.arena.imagem_mapa().save_png(pasta.path_join("05_mapa.png"))
