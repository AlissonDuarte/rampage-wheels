## Mede o desempenho em pontos fixos do mapa, sem limite de quadros.
## Uso: godot --path jogo --resolution 1920x1080 --script res://testes/fps.gd -- [pasta das fotos]
extends SceneTree

func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred(main)

func _rodar(main: Node3D) -> void:
	for i in 30:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	main._camera_livre = true
	main.mira.sentar(false)
	main.combate.remover_alvos()
	var args := OS.get_cmdline_user_args()
	var modo := OS.get_environment("MODO")
	var env: Environment = main.arena.find_children("*", "WorldEnvironment", false, false)[0].environment
	if "ssao" in modo:
		env.ssao_enabled = false
	if "msaa" in modo:
		root.msaa_3d = Viewport.MSAA_DISABLED
		root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	if "sombra" in modo:
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	if "escala" in modo:
		root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		root.scaling_3d_scale = 0.77
	var soma := 0.0
	var pior := 1e9
	var vistas := [["base", Vector2(56, 246), Vector2(0, 0)], ["centro", Vector2(0, 75), Vector2(0, -90)], ["selva", Vector2(-142, 156), Vector2(0, 60)],
		["vila", Vector2(170, -139), Vector2(60, -60)], ["patio", Vector2(-218, -10), Vector2(0, 0)], ["neve", Vector2(215, 0), Vector2(0, 0)], ["ferro_velho", Vector2(20, 252), Vector2(-10, 205)]]
	for v in vistas:
		var p: Vector2 = v[1]
		var alvo: Vector2 = v[2]
		main.camera.global_position = Vector3(p.x, main.arena.altura(p.x, p.y) + 5.0, p.y)
		main.camera.look_at(Vector3(alvo.x, 2.0, alvo.y))
		for i in 90:
			await process_frame
		var de := Time.get_ticks_usec()
		for i in 300:
			await process_frame
		var fps := 300.0 / ((Time.get_ticks_usec() - de) / 1e6)
		soma += fps
		pior = minf(pior, fps)
		print("%-12s fps %4.0f  desenhos %5d  triangulos %8d" % [v[0], fps,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		if args.size() > 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(args[0].path_join("fps_%s.png" % v[0]))
	print("media %.0f fps, pior %.0f fps" % [soma / vistas.size(), pior])
	quit()
