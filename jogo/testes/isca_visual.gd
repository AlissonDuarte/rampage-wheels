## Foto e medida de custo das iscas (PC e mobile, 3 iscas vivas).
## Uso: godot --path jogo --rendering-method mobile --fixed-fps 60 --resolution 1560x720 --position 2000,2000 --script res://testes/isca_visual.gd -- --perfil-mobile --foto --saida=<pasta> --prefixo=antes
extends SceneTree

const Isca := preload("res://scripts/isca_poder.gd")

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(nome + "="):
			return a.get_slice("=", 1)
	return padrao

func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_rodar.call_deferred()

func _quadros(n: int) -> void:
	for i in n:
		await process_frame

func _rodar() -> void:
	var eh_mobile := "--perfil-mobile" in OS.get_cmdline_user_args()
	var fazer_foto := "--foto" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	var saida := _arg("--saida", "user://isca_fotos")
	var prefixo := _arg("--prefixo", "isca")
	if fazer_foto:
		DirAccess.make_dir_recursive_absolute(saida)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1560, 720) if eh_mobile else Vector2i(1280, 720))

	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _quadros(25)
	main.combate.remover_alvos()
	main.mira.sentar(false)
	main._camera_livre = true

	var p := Vector3(90, main.arena.altura(90, 150), 150)
	main.carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p + Vector3(0, 0.15, 4.0))
	main.carro.velocity = Vector3.ZERO
	main.camera.global_position = p + Vector3(0.0, 5.2, 13.5)
	main.camera.look_at(p + Vector3(0, 1.4, -4.5))
	await _quadros(20)

	# Medicao base (0 iscas)
	var d_base := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var p_base := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)

	# Cria 3 iscas vivas no campo de visao (mesma carga maxima de ~2-3 vivas em partida).
	var iscas: Array = []
	for off in [Vector3(-4.5, 0, -3.5), Vector3(0.0, 0, -6.5), Vector3(4.5, 0, -3.5)]:
		var i := Isca.new()
		i.dono = main.carro
		main.combate.add_child(i)
		var pos: Vector3 = p + off
		pos.y = main.arena.altura(pos.x, pos.z)
		i.global_position = pos
		iscas.append(i)

	# Foto do pop (~0.10 s)
	await _quadros(6)
	if fazer_foto:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(saida.path_join("%s_pop.png" % prefixo))

	# Vida normal (~1.2 s) + medicao de 120 frames (~2 s)
	await _quadros(50)
	var d_iscas := 0
	var p_iscas := 0
	var t0 := Time.get_ticks_usec()
	for k in 90:
		await process_frame
		# mantem idade dentro da janela de vida para medir custo estavel
		if k % 30 == 0:
			for i in iscas:
				if is_instance_valid(i) and not i.morto:
					i.idade = 1.0
		d_iscas = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		p_iscas = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var fps := 90.0 / ((Time.get_ticks_usec() - t0) / 1e6)
	if fazer_foto:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(saida.path_join("%s_vida.png" % prefixo))

	# Foto do aviso (ultimos 0.8 s)
	for i in iscas:
		if is_instance_valid(i) and not i.morto:
			i.idade = Isca.DURA - 0.45
	await _quadros(4)
	if fazer_foto:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(saida.path_join("%s_aviso.png" % prefixo))

	# Foto do estouro (4.0 s)
	for i in iscas:
		if is_instance_valid(i) and not i.morto:
			i.gastar()
	await _quadros(2)
	if fazer_foto:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(saida.path_join("%s_estouro.png" % prefixo))

	print("MEDIDA %s | base draws=%d prim=%d | 3_iscas draws=%d (+%d) prim=%d (+%d) | fps=%.1f | mobile=%s" % [
		prefixo, d_base, p_base, d_iscas, d_iscas - d_base, p_iscas, p_iscas - p_base, fps, str(eh_mobile)])
	quit(0)
