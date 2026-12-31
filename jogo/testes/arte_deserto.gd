## Captura quatro vistas do piloto de arte sem alterar a partida.
## godot --path jogo --resolution 1280x720 --script res://testes/arte_deserto.gd -- --saida=<pasta>
extends SceneTree

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 40:
		await process_frame
	main._camera_livre = true
	main.mira.sentar(false)
	main.combate.remover_alvos()
	var pasta := ProjectSettings.globalize_path("res://").path_join("../referencias_stylized")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--saida="):
			pasta = arg.substr(8)
	DirAccess.make_dir_recursive_absolute(pasta)
	var vistas := [
		["centro", Vector2(0, 75), Vector2(0, -90)],
		["selva", Vector2(-142, 156), Vector2(0, 60)],
		["vila", Vector2(170, -139), Vector2(60, -60)],
		["borda", Vector2(200, 125), Vector2(270, 175)],
	]
	for vista in vistas:
		var pos: Vector2 = vista[1]
		var alvo: Vector2 = vista[2]
		main.camera.global_position = Vector3(pos.x, main.arena.altura(pos.x, pos.y) + 5.0, pos.y)
		main.camera.look_at(Vector3(alvo.x, 2.0, alvo.y))
		for i in 45:
			await process_frame
		await RenderingServer.frame_post_draw
		var destino := pasta.path_join("piloto_%s.png" % vista[0])
		var erro := root.get_texture().get_image().save_png(destino)
		print("foto %s: %s | desenhos %d" % [vista[0], str(erro), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	quit()
