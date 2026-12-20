## Teste das rampas reposicionadas: salto mais alto/longo, corredor livre e minimapa.
## Uso: godot --headless --fixed-fps 60 --path jogo --script res://testes/rampas.gd
## Fotos: godot --path jogo --position -3000,-3000 --script res://testes/rampas.gd -- --foto --saida=<pasta>
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")
const Tela := preload("res://scripts/tela.gd")

var falhas := 0

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(nome + "="):
			return a.get_slice("=", 1)
	return padrao

func _initialize() -> void:
	Perfil.arquivo = "user://perfil_teste.cfg"
	Perfil.escolhido = 0
	_rodar.call_deferred()

func _rodar() -> void:
	var fazer_foto := "--foto" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	var eh_mobile := "--perfil-mobile" in OS.get_cmdline_user_args()
	var saida := _arg("--saida", "capturas/rampas")
	if fazer_foto:
		DirAccess.make_dir_recursive_absolute(saida)
		Tela.forcar_toque = eh_mobile
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1560, 720) if eh_mobile else Vector2i(1280, 720)

	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 15:
		await physics_frame
	main.combate.remover_alvos()
	main.mira.sentar(false)
	var car: CharacterBody3D = main.carro
	var arena: Node3D = main.arena

	ver(arena._pontas.size() >= 8, "rampas criadas na arena (%d)" % arena._pontas.size())
	ver(arena._corredores_rampas.size() >= 8, "corredores protegidos registrados (%d)" % arena._corredores_rampas.size())

	# Verifica que livre() bloqueia obstaculos dentro do corredor reto de cada rampa core
	var bloqueado_ok := true
	for i in 8:
		var seg: Array = arena._corredores_rampas[i]
		var meio: Vector2 = (seg[0] + seg[1]) * 0.5
		if arena.livre(meio, 1.0) or arena.livre(seg[0].lerp(seg[1], 0.2), 1.0) or arena.livre(seg[0].lerp(seg[1], 0.8), 1.0):
			bloqueado_ok = false
	ver(bloqueado_ok, "livre() protege corredor de aceleracao e zona de pouso das 8 rampas")

	# Testa salto real em linha reta na rampa 1 (122, 104, 135 graus, dy=0.00 m!)
	var r0: Array = arena._pontas[1]
	var sobe: Vector2 = r0[1]
	var centro_rampa: Vector2 = r0[0] - sobe * 8.0
	var ini: Vector2 = centro_rampa - sobe * 45.0
	var y_ini: float = arena.altura(ini.x, ini.y)
	var dir3 := Vector3(sobe.x, 0.0, sobe.y).normalized()
	car.global_transform = Transform3D(Basis.looking_at(dir3, Vector3.UP), Vector3(ini.x, y_ini + 0.6, ini.y))
	car.velocity = Vector3.ZERO
	car.velocidade = 0.0
	Input.action_press("acelerar")
	var y_max := -999.0
	var vel_ponta := 0.0
	var saiu := Vector2.ZERO
	var pousou := Vector2.ZERO
	var no_ar := false
	var tirou_foto_salto := false
	var prefixo := "mobile" if eh_mobile else "pc"
	var lat := Vector3(-sobe.y, 0.0, sobe.x)
	if fazer_foto:
		main._camera_livre = true
		main.camera.global_position = Vector3(centro_rampa.x, arena.altura(centro_rampa.x, centro_rampa.y) + 7.5, centro_rampa.y) + lat * 26.0
		main.camera.look_at(Vector3(r0[0].x, float(r0[3]) + 2.5, r0[0].y))
	for i in 360:
		await physics_frame
		var p := Vector2(car.global_position.x, car.global_position.z)
		if car.global_position.y > y_max:
			y_max = car.global_position.y
		if not no_ar and (p - r0[0]).dot(sobe) >= -1.4 and car.global_position.y > float(r0[3]) - 1.5:
			no_ar = true
			vel_ponta = Vector2(car.velocity.x, car.velocity.z).dot(sobe)
			saiu = p
		elif no_ar and not tirou_foto_salto and car.velocity.y < 2.0 and fazer_foto:
			tirou_foto_salto = true
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(saida.path_join("%s_salto.png" % prefixo))
		elif no_ar and car.is_on_floor() and (p - saiu).length() > 3.0:
			pousou = p
			break
	Input.action_release("acelerar")
	var h_base: float = arena.altura(centro_rampa.x, centro_rampa.y)
	var dist := saiu.distance_to(pousou) if pousou != Vector2.ZERO else -1.0
	var acima_chao := y_max - h_base
	var acima_ponta := y_max - float(r0[3])
	print("SALTO_DEPOIS vel_ponta=%.1f m/s y_max=%.2f m (acima_chao=%.2f m, acima_ponta=%.2f m) dist=%.2f m" % [vel_ponta, y_max, acima_chao, acima_ponta, dist])
	ver(acima_chao > 7.5 and acima_ponta > 2.2, "salto mais alto que o anterior (%.2f m chao / %.2f m acima ponta)" % [acima_chao, acima_ponta])
	ver(dist > 22.0, "distancia de salto maior que o anterior (%.2f m)" % dist)

	if fazer_foto:
		main.camera.global_position = Vector3(0.0, 290.0, 12.0)
		main.camera.look_at(Vector3.ZERO, Vector3(0, 0, -1))
		for _k in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(saida.path_join("%s_mapa_topo.png" % prefixo))

	print("FIM rampas falhas=%d" % falhas)
	quit(1 if falhas else 0)
