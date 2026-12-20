## Foto do Tank com a skin Urutu-X na partida (corpo, torre e tiro). godot --path jogo --script res://testes/fotos_skin_partida.gd
extends SceneTree

func _initialize() -> void:
	_rodar.call_deferred()

func _q(n: int) -> void:
	for i in n:
		await process_frame

func _foto(nome: String) -> void:
	await RenderingServer.frame_post_draw
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))

func _rodar() -> void:
	var Perfil = load("res://scripts/perfil.gd")
	Perfil.arquivo = "user://perfil_fotos.cfg"
	Perfil.skins["tanque"] = "urutu_x"
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _q(20)
	main.combate.remover_alvos()
	main.mira.sentar(false)
	var carro: CharacterBody3D = main.carro
	carro.modelo = 1
	carro._montar()
	var p := Vector3(90, main.arena.altura(90, 150) + 0.15, 150)
	main._camera_livre = true
	carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p)
	carro.velocity = Vector3.ZERO
	carro.velocidade = 0.0
	var vistas := {"tras": Vector3(2.0, 5.5, 11.0), "esq": Vector3(-9.0, 4.0, 3.0), "frente": Vector3(5.0, 3.5, -10.0)}
	for k in vistas:
		main.camera.global_position = p + vistas[k]
		main.camera.look_at(p + Vector3(0, 2.0, 0))
		await _q(6)
		await _foto("urutu_partida_" + k)
	carro._torre.rotation.y = 1.0
	for i in 2:
		print("BOCA ", i, carro._torre.global_transform * carro._bocas_skin[i])
	main.camera.global_position = p + Vector3(7.0, 6.0, 8.0)
	main.camera.look_at(p + Vector3(0, 2.5, 0))
	await _q(6)
	await _foto("urutu_partida_torre")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Perfil.arquivo))
	quit()
