## Fotos de estudio do Tanuki e da mina (janela real, fora da tela e sem foco; ponha antes um override.cfg).
## godot --path jogo --resolution 1280x720 --position -4000,-4000 --script res://testes/fotos_tanuki.gd -- --saida=<pasta>
extends SceneTree

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.substr(nome.length() + 3)
	return padrao

var _cam := Camera3D.new()
var _raiz := Node3D.new()

func _initialize() -> void:
	_rodar.call_deferred()

func _foto(nome: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	var pasta := _arg("saida", ProjectSettings.globalize_path("res://").path_join("../capturas"))
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))
	print("FOTO ", pasta.path_join(nome + ".png"))

func _rodar() -> void:
	root.add_child(_raiz)
	var amb := WorldEnvironment.new()
	var env := Environment.new()
	var ceu := ProceduralSkyMaterial.new()
	ceu.sky_top_color = Color("6f9fd0")
	ceu.sky_horizon_color = Color("e8c6a4")
	ceu.ground_horizon_color = Color("b89270")
	ceu.ground_bottom_color = Color("6a5040")
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ceu
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	amb.environment = env
	_raiz.add_child(amb)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-40, -35, 0)
	sol.light_energy = 1.4
	sol.shadow_enabled = true
	_raiz.add_child(sol)
	var chao := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(40, 40)
	chao.mesh = p
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("b4946c")
	chao.material_override = m
	_raiz.add_child(chao)
	_raiz.add_child(_cam)
	var carro: Node3D = load("res://modelos/tanuki.glb").instantiate()
	_raiz.add_child(carro)
	var vistas := [["tanuki_34", Vector3(5.5, 2.6, -6.0)], ["tanuki_lado", Vector3(8.0, 1.6, 0.0)], ["tanuki_tras", Vector3(-4.5, 3.0, 6.0)]]
	for v in vistas:
		_cam.look_at_from_position(v[1], Vector3(0, 1.1, 0))
		_cam.fov = 45
		await _foto(v[0])
	carro.queue_free()
	var mina: Node3D = load("res://modelos/mina.glb").instantiate()
	_raiz.add_child(mina)
	_cam.look_at_from_position(Vector3(0.9, 0.75, 1.1), Vector3(0, 0.1, 0))
	await _foto("mina_perto")
	_raiz.queue_free()
	await process_frame
	await _na_arena()
	quit()

## Na partida: o Tanuki atras da camera de jogo e uma mina revelada por um inimigo a 2,6 m.
func _na_arena() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await physics_frame
	main.mira.sentar(false)
	var carro: CharacterBody3D = main.carro
	for a in main.combate.inimigos:
		a._espera = 1e9
	while carro.MODELOS[carro.modelo].nome != "Tanuki":
		carro.trocar_modelo()
	var base: Transform3D = main.arena.pontos_de_partida()[0]
	carro.global_transform = Transform3D(base.basis, base.origin + Vector3.UP * 0.5)
	for i in 90:
		await physics_frame
	await _foto("tanuki_jogo")
	# mina na frente, revelada por um alvo de treino ao lado dela
	var frente := -base.basis.z
	var p: Vector3 = carro.global_position + frente * 9.0
	p.y = main.arena.altura(p.x, p.z)
	main.combate.tanuki.soltar_mina(main.combate.inimigos[0], p)
	var alvo: Node3D = main.combate.inimigos[1]
	var ao_lado: Vector3 = p + base.basis.x * 3.6
	ao_lado.y = main.arena.altura(ao_lado.x, ao_lado.z)
	alvo.global_transform = Transform3D(base.basis.rotated(Vector3.UP, PI * 0.5), ao_lado)
	alvo.global_position = p + base.basis.x * 2.6
	for i in 20:
		await physics_frame
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	var olho: Vector3 = p - frente * 4.5 + Vector3.UP * 2.2 - base.basis.x * 1.5
	var cam2 := Camera3D.new()
	main.add_child(cam2)
	cam2.fov = 50
	cam2.look_at_from_position(olho, p + base.basis.x * 1.0)
	cam2.make_current()
	await _foto("mina_jogo")
	# a mina do proprio jogador, sem inimigo perto: ele a ve transparente
	main.combate.tanuki.limpar()
	alvo.global_position = p + base.basis.x * 30.0
	main.combate.tanuki.soltar_mina(carro, p)
	for i in 20:
		await physics_frame
	cam2.look_at_from_position(p - frente * 3.2 + Vector3.UP * 1.8 - base.basis.x * 1.0, p)
	await _foto("mina_dono")
	await _serras(main, carro, base, cam2)
	main.queue_free()

## Serra cravada num inimigo (com faiscas) e serra perdida no chao.
func _serras(main: Node3D, carro: CharacterBody3D, base: Transform3D, cam: Camera3D) -> void:
	var tk: Node3D = main.combate.tanuki
	tk.limpar()
	var frente := -base.basis.z
	var alvo: Node3D = main.combate.inimigos[0]
	var p: Vector3 = carro.global_position + frente * 12.0
	p.y = main.arena.altura(p.x, p.z) + 0.3
	alvo.global_transform = Transform3D(base.basis.rotated(Vector3.UP, PI * 0.5), p)
	for i in 30:
		await physics_frame
	var s: Dictionary = tk.nova_serra(carro)
	tk.prender(s, alvo, alvo.global_position - frente * 1.2 + Vector3.UP * 1.0)
	for i in 30:
		await physics_frame
	cam.look_at_from_position(alvo.global_position - frente * 5.0 + Vector3.UP * 2.4 - base.basis.x * 2.5, alvo.global_position + Vector3.UP * 0.8)
	await _foto("serra_presa")
	tk.limpar()
	var q: Vector3 = carro.global_position + frente * 7.0 - base.basis.x * 4.0
	tk.largar(tk.nova_serra(carro), q)
	cam.look_at_from_position(q - frente * 4.0 + Vector3.UP * 2.0, q)
	await _foto("serra_chao")
