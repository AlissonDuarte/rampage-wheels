## Foto da garagem com uma skin equipada. godot --path jogo --script res://testes/fotos_skin.gd -- --idx=1 --skin=urutu_x --nome=urutu
extends SceneTree

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	var carro := 0
	var skin := "padrao"
	var nome := "skin"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--idx="):
			carro = int(a.substr(6))
		elif a.begins_with("--skin="):
			skin = a.substr(7)
		elif a.begins_with("--nome="):
			nome = a.substr(7)
	var Perfil = load("res://scripts/perfil.gd")
	Perfil.arquivo = "user://perfil_fotos.cfg"
	change_scene_to_file("res://menu.tscn")
	for i in 10:
		await process_frame
	var m: Control = current_scene
	m.tela = "garagem"
	m.vendo = carro
	m.aba = "skins"
	m.montar()
	for i in 10:
		await process_frame
	m.equipar_skin(m.CARROS[carro].arq, skin)
	for i in 70:
		await process_frame
	for ang in [0.0, 2.2]:
		m._garagem._giro = 2.5 + ang
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
		DirAccess.make_dir_recursive_absolute(pasta)
		root.get_texture().get_image().save_png(pasta.path_join("%s_%d.png" % [nome, int(ang * 10)]))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Perfil.arquivo))
	quit()
