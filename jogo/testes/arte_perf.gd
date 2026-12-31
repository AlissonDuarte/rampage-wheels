## Amostra curta do custo de AO e bloom no piloto do deserto, sem bots.
## godot --path jogo --script res://testes/arte_perf.gd
extends SceneTree

func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_rodar.call_deferred()

func _rodar() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 50:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	main._camera_livre = true
	main.mira.sentar(false)
	main.combate.remover_alvos()
	var env: Environment = main.arena.find_children("*", "WorldEnvironment", false, false)[0].environment
	var plantas = main.arena._veg._modelos["palmeira"]
	var proxima: ArrayMesh = plantas[0]
	var distante: ArrayMesh = main.arena._veg._lod[proxima]
	var tri_prox: int = proxima.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3
	var tri_dist: int = distante.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3
	var resultado := {
		"viewport": [root.size.x, root.size.y],
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		"lod_palmeira_triangulos": [tri_prox, tri_dist],
		"amostras": []
	}
	var pasta := ProjectSettings.globalize_path("res://").path_join("../referencias_stylized")
	DirAccess.make_dir_recursive_absolute(pasta)
	for vista in [["oasis", Vector2(-142, 156), Vector2(0, 60)]]:
		var pos: Vector2 = vista[1]
		var alvo: Vector2 = vista[2]
		main.camera.global_position = Vector3(pos.x, main.arena.altura(pos.x, pos.y) + 5.0, pos.y)
		main.camera.look_at(Vector3(alvo.x, 2.0, alvo.y))
		for modo in [["base", false, false], ["ao", true, false], ["bloom", false, true]]:
			env.ssao_enabled = modo[1]
			env.glow_enabled = modo[2]
			env.glow_intensity = 0.32
			env.glow_bloom = 0.0
			env.glow_hdr_threshold = 1.4
			for i in 20:
				await process_frame
			var inicio := Time.get_ticks_usec()
			for i in 90:
				await process_frame
			var ms := (Time.get_ticks_usec() - inicio) / 90000.0
			var amostra := {"vista": vista[0], "modo": modo[0], "ms_quadro": snappedf(ms, 0.01),
				"fps": roundi(1000.0 / ms), "desenhos": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
			resultado.amostras.append(amostra)
			print(JSON.stringify(amostra))
			var arquivo := FileAccess.open(pasta.path_join("bench_visual_pc.json"), FileAccess.WRITE)
			arquivo.store_string(JSON.stringify(resultado, "\t"))
			arquivo.close()
	print("FIM arte_perf")
	quit()
