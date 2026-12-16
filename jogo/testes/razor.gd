## Teste do quarto carro. Numeros: godot --headless --path jogo --script res://testes/razor.gd
## Fotos (precisa de janela): godot --path jogo --position -4000,-4000 --script res://testes/razor.gd -- --fotos
extends SceneTree

var main: Node3D
var carro: CharacterBody3D
var combate: Node3D
var falhas := 0

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func passos(n: int) -> void:
	for i in n:
		await physics_frame

func por(pos: Vector3, giro := 0.0) -> void:
	carro.global_transform = Transform3D(Basis(Vector3.UP, giro), pos)
	carro.velocity = Vector3.ZERO
	carro.velocidade = 0.0
	carro.nitro = 0.0
	carro.turbo = 0.0

func _rodar() -> void:
	await passos(3)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	carro = main.carro
	combate = main.combate
	main.mira.sentar(false)
	while carro.MODELOS[carro.modelo].nome != "Razor":
		carro.trocar_modelo()
	await passos(5)
	var base: Transform3D = main.arena.pontos_de_partida()[0]
	var frente := -base.basis.z
	for a in combate.inimigos:
		a._espera = 1e9 # nao atiram durante as medicoes
	if "--fotos" in OS.get_cmdline_user_args():
		await _fotos(base, frente)
		quit()
		return
	# ---------- velocidade, comparada com os outros
	var tempos := {}
	var giro0 := PI * 0.5
	for vez in carro.MODELOS.size():
		combate.process_mode = Node.PROCESS_MODE_DISABLED
		por(Vector3(34, 1, -161.5), giro0) # reta do tunel
		await passos(20)
		Input.action_press("acelerar")
		var t60 := 0.0
		var vmax := 0.0
		for i in 150:
			await physics_frame
			vmax = maxf(vmax, carro.velocidade)
			if t60 == 0.0 and carro.velocidade * 3.6 >= 40.0:
				t60 = (i + 1) / 60.0
		Input.action_release("acelerar")
		tempos[carro.MODELOS[carro.modelo].nome] = [t60, vmax * 3.6]
		combate.process_mode = Node.PROCESS_MODE_INHERIT
		carro.trocar_modelo()
		await passos(2)
	print(tempos)
	ver(tempos.Razor[0] < tempos.Buggy[0], "acelera mais que todos: 0-40 em %.2f s (Buggy %.2f)" % [tempos.Razor[0], tempos.Buggy[0]])
	ver(tempos.Razor[1] > tempos.Buggy[1], "maior velocidade: %.0f km/h (Buggy %.0f)" % [tempos.Razor[1], tempos.Buggy[1]])
	# ---------- fogo: dano por distancia
	var alvo: Node3D = combate.inimigos[1]
	var lugar: Transform3D = alvo.global_transform
	for d in [4.0, 7.0, 10.0, 14.0]:
		alvo.vida = 1e6
		alvo.global_transform = Transform3D(base.basis, base.origin + frente * (d + 6.0))
		por(base.origin + frente * 6.0 - frente * 0.0, base.basis.get_euler().y)
		carro._municiar()
		await passos(40)
		var antes: float = alvo.vida
		Input.action_press("atirar")
		await passos(60)
		Input.action_release("atirar")
		print("fogo a %4.1f m do centro: %.0f de dano em 1 s" % [d, antes - alvo.vida])
		if d == 4.0:
			ver(antes - alvo.vida > 75 and antes - alvo.vida < 110, "queima forte de perto, sem derreter o alvo")
		if d == 14.0:
			ver(antes == alvo.vida, "nao alcanca de longe")
		await passos(20)
	# combustivel: 3 s, depois recarrega
	carro._municiar()
	Input.action_press("atirar")
	await passos(200)
	ver(carro.municao == 0 and carro.recarga_feita() > 0.0, "o tambor acaba em 3 s e recarrega")
	ver(not carro._chama.ligado, "jato apaga durante a recarga")
	Input.action_release("atirar")
	await passos(170)
	ver(carro.municao == 30 and carro.reserva_total() == 150, "recarregou 30, reserva 150")
	# ---------- dentes: lateral, traseira e frente
	var medidas := {}
	for caso in [["lateral", PI * 0.5], ["traseira", 0.0], ["frente", PI]]:
		alvo.vida = 1e6
		var onde := base.origin + frente * 34.0
		onde.y = main.arena.altura(onde.x, onde.z)
		alvo.global_transform = Transform3D(base.basis.rotated(Vector3.UP, caso[1]), onde)
		alvo._rodando = 0.0
		alvo._imune = 0.0
		por(base.origin + frente * 8.0, base.basis.get_euler().y)
		carro.vida = 190.0
		combate._batida.clear()
		await passos(20)
		var v0: float = alvo.vida
		var rot: float = 0.0
		var ant: float = alvo.global_rotation.y
		Input.action_press("acelerar")
		var bateu := -1
		for i in 260:
			await physics_frame
			rot += absf(wrapf(alvo.global_rotation.y - ant, -PI, PI))
			ant = alvo.global_rotation.y
			if bateu < 0 and alvo.sem_controle():
				bateu = i
				Input.action_release("acelerar")
				Input.action_press("frear")
			if bateu >= 0 and i == bateu + 30:
				Input.action_release("frear")
		Input.action_release("acelerar")
		Input.action_release("frear")
		medidas[caso[0]] = [rad_to_deg(rot), alvo.global_position.distance_to(onde), v0 - alvo.vida, 190.0 - carro.vida]
		print("dentada na %s: rodou %.0f graus, escorregou %.1f m, dano %.0f, custou %.0f de vida" % ([caso[0]] + medidas[caso[0]]))
	ver(medidas.lateral[0] > medidas.frente[0] * 2.0 and medidas.lateral[0] > medidas.traseira[0] * 2.0, "na lateral roda bem mais")
	ver(medidas.lateral[0] >= 450.0 and medidas.lateral[0] <= 750.0, "na lateral da de uma volta e meia a duas")
	ver(medidas.lateral[1] < 4.0, "na lateral quase nao sai do lugar (fica ao alcance do fogo)")
	ver(medidas.frente[0] > 5.0 and medidas.traseira[0] > 5.0, "na frente e atras tambem derrapa, pouco")
	# ---------- o jogador tambem derrapa quando leva
	por(base.origin + frente * 6.0, base.basis.get_euler().y)
	await passos(10)
	var p0 := carro.global_position
	carro.derrapar(base.basis.x * 12.0, 6.0, 1.6)
	await passos(96)
	ver(carro.global_position.distance_to(p0) > 4.0, "jogador atingido escorrega %.1f m" % carro.global_position.distance_to(p0))
	await passos(30)
	ver(not carro.sem_controle(), "e volta a ter controle")
	# ---------- mordida no jogador: protecao, contra-esterco e arrasto da mira
	var duracao := {}
	for tecla in ["", "direita"]:
		por(base.origin + frente * 6.0, base.basis.get_euler().y)
		carro._imune = 0.0
		await passos(10)
		main.mira.sentar(true)
		var yaw0: float = main.mira.yaw
		carro.mordida(Vector3.ZERO, 14.0, 1.6, 0.2, true)
		ver(not carro.mordida(Vector3.ZERO, 14.0, 1.6, 0.2, true), "logo apos rodar fica protegido")
		if tecla:
			Input.action_press(tecla) # giro positivo = para a esquerda: segura a direita
		var n := 0
		while carro.sem_controle() and n < 200:
			await physics_frame
			n += 1
		if tecla:
			Input.action_release(tecla)
		duracao[tecla] = n / 60.0
		var desvio := rad_to_deg(absf(wrapf(main.mira.yaw - yaw0, -PI, PI)))
		if not tecla:
			ver(desvio > 60.0, "a mira do atirador e arrastada: %.0f graus fora" % desvio)
		main.mira.sentar(false)
	ver(duracao.direita < duracao[""] * 0.72, "contra-esterco encurta o rodopio: %.2f s contra %.2f s" % [duracao.direita, duracao[""]])
	carro._imune = 0.0
	# ---------- destruir e renascer
	alvo.vida = 10.0
	alvo.global_transform = Transform3D(base.basis, carro.global_position - carro.global_basis.z * 5.0)
	await passos(40)
	carro._municiar()
	Input.action_press("atirar")
	await passos(60)
	Input.action_release("atirar")
	ver(alvo.morto, "fogo destroi o alvo")
	await passos(330)
	ver(not alvo.morto and alvo.global_position.distance_to(lugar.origin) < 0.5, "alvo renasce no lugar dele")
	carro.receber(999.0)
	await passos(10)
	ver(carro.morto and not carro._chama.ligado, "explode sem deixar fogo aceso")
	await passos(330)
	ver(not carro.morto and carro.vida == 190.0, "renasce inteiro")
	# ---------- som de bala batendo no metal da lataria do jogador
	var lista_lataria: Array = combate.som._arquivos.get("bala_lataria", [])
	ver(lista_lataria.size() == 5 and not lista_lataria.has(null), "5 variacoes de som de bala na lataria carregadas")
	combate.som._ultimo.erase("bala_lataria")
	combate.som._ultimo.erase("ricochete")
	var boca_ini: Vector3 = carro.centro() + frente * 8.0
	combate.disparar(alvo, boca_ini, (carro.centro() - boca_ini).normalized(), "metralha", 90.0, 5.0)
	await passos(15)
	ver(combate.som._ultimo.has("bala_lataria") and not combate.som._ultimo.has("ricochete"), "bala no jogador toca som de metal na lataria sem ricochete sintetico")
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

func _foto(nome: String) -> void:
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join("razor_%s.png" % nome))

func _camera(pos: Vector3, olhar: Vector3, fov := 45.0) -> void:
	main._camera_livre = true
	main.camera.fov = fov
	main.camera.global_position = carro.global_position + carro.global_basis * pos
	main.camera.look_at(carro.global_position + carro.global_basis * olhar)

func _fotos(base: Transform3D, frente: Vector3) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_position(Vector2i(-4000, -4000))
	por(base.origin + frente * 9.0, base.basis.get_euler().y)
	await passos(40)
	_camera(Vector3(4.6, 2.6, -6.2), Vector3(0, 0.9, -0.3))
	await passos(20)
	await _foto("1_frente")
	_camera(Vector3(-4.6, 3.2, 6.4), Vector3(0, 0.9, 0))
	await passos(10)
	await _foto("2_tras")
	# fogo contra um alvo, na camera de quem joga e de lado
	var alvo: Node3D = combate.inimigos[1]
	alvo.vida = 1e6
	alvo.global_transform = Transform3D(base.basis.rotated(Vector3.UP, PI * 0.5), carro.global_position + frente * 9.0)
	main._camera_livre = false
	await passos(40)
	Input.action_press("atirar")
	await passos(8)
	await _foto("3_fogo_comeco")
	await passos(50)
	await _foto("4_fogo_jogo")
	_camera(Vector3(9.5, 3.4, -4.5), Vector3(0, 1.4, -4.5), 55.0)
	await passos(30)
	await _foto("5_fogo_lado")
	Input.action_release("atirar")
	await passos(12)
	await _foto("6_fogo_apagando")
	# sem alvo: o jato inteiro, e andando com a torre virando
	combate.remover_alvos()
	carro._municiar()
	main._camera_livre = false
	main.mira.sentar(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await passos(20)
	Input.action_press("atirar")
	Input.action_press("acelerar")
	for i in 50:
		main.mira.yaw += 0.02
		await physics_frame
	await _foto("7_fogo_andando")
	Input.action_release("atirar")
	Input.action_release("acelerar")
	main.mira.sentar(false)
	# dentada na lateral
	combate.criar_alvos()
	for a in combate.inimigos:
		a._espera = 1e9
	alvo = combate.inimigos[1]
	alvo.vida = 1e6
	var onde := base.origin + frente * 36.0
	onde.y = main.arena.altura(onde.x, onde.z)
	alvo.global_transform = Transform3D(base.basis.rotated(Vector3.UP, PI * 0.5), onde)
	por(base.origin + frente * 12.0, base.basis.get_euler().y)
	await passos(30)
	Input.action_press("acelerar")
	for i in 200:
		await physics_frame
		if alvo.sem_controle():
			break
	await passos(3)
	await _foto("8_dentada")
	Input.action_release("acelerar")
	Input.action_press("frear")
	await passos(28)
	await _foto("9_derrapando")
	Input.action_release("frear")
	await passos(60)
	for i in 120:
		await process_frame
	print("fps ", Engine.get_frames_per_second())
