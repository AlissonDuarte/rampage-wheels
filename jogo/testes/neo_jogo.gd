## Neo Shangai na partida de verdade: mira e tiro entre andares, setas, minas, correcao da rede, camera sob as lajes,
## minimapa por andar, trilha e chuva.
## godot --headless --path jogo --script res://testes/neo_jogo.gd [-- --perfil-mobile --toque]
extends SceneTree

const Arenas := preload("res://scripts/arenas.gd")
const Perfil := preload("res://scripts/perfil.gd")
const L := preload("res://scripts/neo_shangai_layout.gd")
var falhas := 0
var main: Node
var carro: CharacterBody3D
var arena: Node3D

func _initialize() -> void:
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	falhas += 0 if ok else 1

func passos(n: int) -> void:
	for i in n:
		await physics_frame

func por(c: CharacterBody3D, p: Vector3, d := Vector3(0, 0, -1), v := 0.0) -> void:
	c.global_position = p
	c.rotation = Vector3(0, atan2(-d.x, -d.z), 0)
	c.velocity = d * v
	c.velocidade = v

func _rodar() -> void:
	Perfil.do_menu = true
	Perfil.arena = "neo_shangai"
	change_scene_to_file(Arenas.CENA)
	for i in 8:
		await process_frame
	main = current_scene
	carro = main.carro
	arena = main.arena
	main.mira.sentar(false)
	for a in main.combate.inimigos: # todos parados longe
		a.set_physics_process(false)
		a.piloto.set_physics_process(false)
		a.vida = a.vida_max
	await _mira()
	await _setas()
	await _minas()
	_rede()
	await _camera()
	await _mapa()
	_som()
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

func _mira() -> void:
	var a: CharacterBody3D = main.combate.inimigos[0]
	var t := func(de: Vector3, ate: Vector3) -> bool:
		por(carro, de)
		por(a, ate)
		await passos(2)
		var o: Vector3 = carro.centro() + Vector3.UP * 0.5
		var d := ate - de
		return main.combate.alvo_para(o, Vector3(d.x, 0, d.z).normalized(), 120.0, 25.0) == a
	for i in range(1, main.combate.inimigos.size()):
		por(main.combate.inimigos[i], Vector3(-400 + i * 12, 0, 200))
	ver(await t.call(Vector3(0, 0, -80), Vector3(0, 0, -110)), "mira: mesmo andar, trava")
	ver(not await t.call(Vector3(100, 0, 300), Vector3(125, 16, 300)), "mira: da rua para cima do viaduto, a laje corta")
	ver(not await t.call(Vector3(100, 16, 300), Vector3(125, 0, 300)), "mira: do viaduto para quem esta embaixo, a laje corta")
	ver(not await t.call(Vector3(-20, 0, 215), Vector3(10, 8, 215)), "mira: laje do mercado corta")
	# o tiro tambem para na laje
	por(carro, Vector3(100, 0, 300))
	por(a, Vector3(100, 16, 300))
	await passos(3)
	var vida: float = a.vida
	for i in 6:
		main.combate.disparar(carro, Vector3(100, 2, 300), Vector3.UP, "metralha", 120.0, 10.0)
		await passos(4)
	await passos(20)
	ver(a.vida == vida, "tiro: a laje do viaduto segura a bala")
	por(a, Vector3(100, 0, 275))
	await passos(3)
	for i in 6:
		main.combate.disparar(carro, Vector3(100, 1, 296), Vector3(0, 0, -1), "metralha", 120.0, 10.0)
		await passos(4)
	await passos(20)
	ver(a.vida < vida, "tiro: no mesmo andar acerta")
	a.vida = a.vida_max
	por(a, Vector3(-400, 0, 200))

func _setas() -> void:
	for t in L.TURBOS:
		var d := Vector3(t.dir[0], 0, t.dir[1])
		por(carro, Vector3(t.x, t.y + 0.05, t.z) - d * 14.0, d, 20.0)
		carro.turbo = 0.0
		await passos(60)
		ver(carro.acelerado() and absf(carro.global_position.y - t.y) < 1.0, "seta %s acelera em y=%.0f" % [t.id, t.y])
	# passar por baixo das setas do viaduto nao acelera
	por(carro, Vector3(170.0 + 14.0, 0.05, -296.0), Vector3(-1, 0, 0), 20.0)
	carro.turbo = 0.0
	por(carro, Vector3(170.0 + 14.0, 0.05, -296.0), Vector3(-1, 0, 0), 20.0)
	await passos(60)
	ver(not carro.acelerado(), "embaixo da seta do viaduto: nada")

func _minas() -> void:
	var tk: Node = main.combate.get("tanuki")
	if tk == null:
		for f in main.find_children("*", "", true, false):
			if f.has_method("soltar_mina"):
				tk = f
	if tk == null:
		ver(false, "minas do Tanuki")
		return
	for y in [0.0, 16.0]:
		tk.soltar_mina(carro, Vector3(100, y + 0.3, 300))
		ver(absf(tk.minas_de(carro)[-1].no.global_position.y - y) < 0.4, "mina pousa no andar y=%.0f" % y)
	por(carro, Vector3(-100, 0, 200))
	await passos(2)
	var a: CharacterBody3D = main.combate.inimigos[1]
	por(a, Vector3(100, 0, 300))
	ver(tk.distancia(tk.minas_de(carro)[-1].no.global_position, a) == INF, "mina do viaduto nao pega quem passa embaixo")
	tk.limpar()
	por(a, Vector3(-390, 0, 200))

func _rede() -> void:
	ver(absf(arena.altura_em(100, 300, 0.0)) < 0.01 and absf(arena.altura_em(100, 300, 15.6) - 16.0) < 0.01 and absf(arena.altura_em(200, 0, 8.2) - 8.0) < 0.01, "correcao da rede acha o piso do andar certo")

func _camera() -> void:
	var cam: Camera3D = main.camera
	for r in [["rua sob o viaduto", Vector3(180, 0.05, 300), Vector3(-1, 0, 0), 15.0], ["sob a laje do mercado", Vector3(-55, 0.05, 224), Vector3(1, 0, 0), 7.3], ["sob o patio", Vector3(150, 0.05, -50), Vector3(1, 0, 0), 7.3], ["na rampa R8", Vector3(-108, 0.2, -285), Vector3(1, 0, 0), 99.0], ["em cima do viaduto", Vector3(100, 16.05, 300), Vector3(-1, 0, 0), 99.0]]:
		por(carro, r[1], r[2], 18.0)
		main._seguir(0.016, true)
		Input.action_press("acelerar")
		var dentro := 0
		var alto := 0.0
		var perto := INF
		for i in 100:
			await physics_frame
			var espaco := carro.get_world_3d().direct_space_state
			var q := PhysicsPointQueryParameters3D.new()
			q.position = cam.global_position
			dentro += 1 if not espaco.intersect_point(q).is_empty() else 0
			var v := PhysicsRayQueryParameters3D.create(carro.global_position + Vector3.UP * 2.0, cam.global_position)
			v.exclude = [carro.get_rid()]
			dentro += 1 if not espaco.intersect_ray(v).is_empty() and i > 5 else 0
			alto = maxf(alto, cam.global_position.y)
			perto = minf(perto, cam.global_position.distance_to(carro.global_position))
		Input.action_release("acelerar")
		ver(dentro <= 3 and alto < r[3] and perto > 2.0, "camera %s: %d quadros tapada, altura ate %.1f m, a %.1f m do carro" % [r[0], dentro, alto, perto])

func _mapa() -> void:
	var mapa: Control = main.find_child("Minimapa", true, false)
	if mapa == null:
		ver(false, "minimapa na tela")
		return
	ver(mapa._alcance == 220.0 and mapa._andares.size() == 4, "minimapa: 220 m em volta, 3 andares e rampas")
	por(carro, Vector3(300, 0, 100))
	await passos(2)
	var meio: Vector2 = mapa.no_mapa(carro.global_position)
	ver(meio.is_equal_approx(mapa.size * 0.5), "minimapa: o carro no meio")
	ver(is_equal_approx(mapa.no_mapa(carro.global_position + Vector3(220, 0, 0)).x, mapa.size.x), "minimapa: 220 m vai ate a borda")
	ver(mapa.no_mapa(carro.global_position + Vector3(0, 0, -600)).y >= 0.0, "minimapa: rival longe fica na borda")
	mapa._atualizar_andar()
	ver([0.0, 8.0, 16.0].map(func(y): return mapa.andar_relativo(Vector3(0, y, 0))) == [0, 1, 1], "minimapa: seta para cima")
	por(carro, Vector3(300, 16, 100))
	mapa._atualizar_andar()
	ver([0.0, 8.0, 16.0].map(func(y): return mapa.andar_relativo(Vector3(0, y, 0))) == [-1, -1, 0], "minimapa: seta para baixo")
	var trocas := 0
	var antes: int = mapa._andar
	for i in 60: # tremendo na divisa dos andares
		carro.global_position.y = 12.0 + (0.4 if i % 2 else -0.4)
		mapa._atualizar_andar()
		trocas += 1 if mapa._andar != antes else 0
		antes = mapa._andar
	ver(trocas <= 1, "minimapa: nao pisca no meio da rampa (%d)" % trocas)

func _som() -> void:
	var m: Node = root.get_node("Musica")
	ver(m.trilha("neo_shangai")[0].all(func(f): return "mus_cyber" in f and ResourceLoader.exists(f)) and m.trilha("deserto")[0] == m.CAMADAS, "trilha propria, e o deserto com a dele")
	var visual: Node = arena.find_child("*isual*", true, false)
	ver(ResourceLoader.exists("res://sons/amb_cyber_chuva.ogg") and load("res://sons/amb_cyber_chuva.ogg").loop, "chuva em laco")
	ver(visual != null, "visual montado")
