## Fotos do escape do Buggy. godot --path jogo --script res://testes/fotos_escape.gd -- --foto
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
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _q(20)
	main.combate.remover_alvos()
	main.mira.sentar(false)
	var carro: CharacterBody3D = main.carro
	var p := Vector3(90, main.arena.altura(90, 150) + 0.15, 150)
	main._camera_livre = true
	carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p)
	carro.velocity = Vector3.ZERO
	carro.velocidade = 0.0
	var vistas := {"tras": Vector3(1.5, 2.6, 5.2), "esq": Vector3(-4.2, 2.3, 2.4), "esq_perto": Vector3(-2.6, 2.3, 1.2)}
	for k in vistas:
		main.camera.global_position = p + vistas[k]
		main.camera.look_at(p + Vector3(-0.7, 1.4, 1.2))
		await _q(6)
		await _foto("escape_" + k)
	quit()
