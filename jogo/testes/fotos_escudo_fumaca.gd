## Fotos do escudo (casco de tartaruga) e da cortina de fumaça (trilha e acúmulo).
## Uso: godot --path jogo --resolution 1280x720 --position -4000,-4000 --audio-driver Dummy --script res://testes/fotos_escudo_fumaca.gd -- --saida=<pasta>
extends SceneTree

var main: Node3D
var carro: CharacterBody3D

func _initialize() -> void:
	_rodar.call_deferred()

func _q(n: int) -> void:
	for i in n:
		await process_frame

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(nome + "="):
			return a.get_slice("=", 1)
	return padrao

func _foto(arq: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_arg("--saida", "user://fotos").path_join(arq))

func _cam(p: Vector3, desl: Vector3) -> void:
	main.camera.global_position = p + desl
	main.camera.look_at(p + Vector3(0, 0.9, 0))

func _rodar() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _q(20)
	carro = main.carro
	main.combate.remover_alvos()
	main.mira.sentar(false)
	DirAccess.make_dir_recursive_absolute(_arg("--saida", "user://fotos"))
	var p := Vector3(90, main.arena.altura(90, 150) + 0.15, 150)
	main._camera_livre = true
	for modelo in [0, 1]:
		carro.modelo = modelo

		carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p)
		carro.velocity = Vector3.ZERO
		carro.velocidade = 0.0
		carro.poder.limpar()
		carro.poder.guardar("escudo")
		carro.usar_poder()
		await _q(30)
		_cam(p, Vector3(6.5, 3.2, 8.5) if modelo == 0 else Vector3(10, 4.5, 13))
		await _q(5)
		await _foto("escudo_%d.png" % modelo)
		carro.poder.limpar()
		await _q(5)
	# fumaca parada
	carro.poder.limpar()
	carro.poder.guardar("cortina_fumaca")
	carro.usar_poder()
	for t in [1.0, 4.0, 8.0]:
		await create_timer(t if t == 1.0 else t - (1.0 if t == 4.0 else 4.0)).timeout
		carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p)
		carro.velocity = Vector3.ZERO
		_cam(p, Vector3(6.5, 3.2, 8.5))
		await _q(3)
		await _foto("fumaca_parado_%d.png" % int(t))
	# fumaca andando: carro avanca em linha reta e deixa trilha
	carro.poder.limpar()
	carro.poder.guardar("cortina_fumaca")
	carro.usar_poder()
	var ini := p + Vector3(0, 0, 30)
	carro.global_transform = Transform3D(Basis.looking_at(Vector3(0, 0, -1)), ini)
	for i in 240:
		carro.global_position = ini + Vector3(0, 0, -i * 0.2)
		carro.global_position.y = main.arena.altura(carro.global_position.x, carro.global_position.z) + 0.15
		carro.velocity = Vector3.ZERO
		await physics_frame
	_cam(carro.global_position, Vector3(7, 7, 14))
	await _q(3)
	await _foto("fumaca_andando.png")
	quit()
