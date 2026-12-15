## Teste da arena: cria o carro, a camera, os controles e (com --captura) tira fotos.
extends Node3D

const Carro := preload("res://scripts/carro.gd")

@onready var arena: Node3D = $Arena
var carro: CharacterBody3D
var camera := Camera3D.new()
var _camera_livre := false

func _ready() -> void:
	_acoes()
	carro = Carro.new()
	carro.transform = arena.pontos_de_partida()[0]
	add_child(carro)
	camera.fov = 68.0
	camera.far = 600.0
	add_child(camera)
	camera.current = true
	_seguir(1.0, true)
	_interface()
	if "--captura" in OS.get_cmdline_user_args():
		_capturar()

func _acoes() -> void:
	var mapa := {
		"acelerar": [KEY_W, KEY_UP], "frear": [KEY_S, KEY_DOWN],
		"esquerda": [KEY_A, KEY_LEFT], "direita": [KEY_D, KEY_RIGHT],
		"derrapar": [KEY_SPACE], "reiniciar": [KEY_R],
	}
	for nome in mapa:
		if not InputMap.has_action(nome):
			InputMap.add_action(nome)
		for tecla in mapa[nome]:
			var ev := InputEventKey.new()
			ev.physical_keycode = tecla
			InputMap.action_add_event(nome, ev)

func _interface() -> void:
	var tela := CanvasLayer.new()
	add_child(tela)
	if DisplayServer.is_touchscreen_available():
		_botoes_toque(tela)
	else:
		var dica := Label.new()
		dica.text = "WASD ou setas: dirigir   Espaco: derrapar   R: voltar a base"
		dica.position = Vector2(16, 12)
		dica.add_theme_color_override("font_outline_color", Color.BLACK)
		dica.add_theme_constant_override("outline_size", 6)
		tela.add_child(dica)

func _botoes_toque(tela: CanvasLayer) -> void:
	var tam := get_viewport().get_visible_rect().size
	var dados := [
		["esquerda", "<", Vector2(40, tam.y - 190)], ["direita", ">", Vector2(210, tam.y - 190)],
		["acelerar", "GAS", Vector2(tam.x - 180, tam.y - 220)], ["frear", "RE", Vector2(tam.x - 340, tam.y - 160)],
		["derrapar", "DRIFT", Vector2(tam.x - 180, tam.y - 390)],
	]
	for d in dados:
		var img := Image.create_empty(140, 140, false, Image.FORMAT_RGBA8)
		for y in 140:
			for x in 140:
				var r := Vector2(x - 69.5, y - 69.5).length()
				if r <= 69.0:
					img.set_pixel(x, y, Color(1, 1, 1, 0.55 if r > 62.0 else 0.22))
		var botao := TouchScreenButton.new()
		botao.texture_normal = ImageTexture.create_from_image(img)
		botao.action = d[0]
		var forma := CircleShape2D.new()
		forma.radius = 75.0
		botao.shape = forma
		botao.position = d[2]
		tela.add_child(botao)
		var rotulo := Label.new()
		rotulo.text = d[1]
		rotulo.size = Vector2(140, 140)
		rotulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rotulo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rotulo.add_theme_font_size_override("font_size", 32)
		botao.add_child(rotulo)

func _process(delta: float) -> void:
	if not _camera_livre:
		_seguir(delta, false)

func _seguir(delta: float, imediato: bool) -> void:
	var frente := -carro.global_transform.basis.z
	var olhar := carro.global_position + Vector3(0, 2.0, 0)
	var alvo := olhar - frente * 10.5 + Vector3(0, 3.6, 0)
	# nao deixa a camera entrar nas rochas
	var consulta := PhysicsRayQueryParameters3D.create(olhar, alvo)
	consulta.exclude = [carro.get_rid()]
	var bate := get_world_3d().direct_space_state.intersect_ray(consulta)
	if bate:
		alvo = bate.position.lerp(olhar, 0.08)
	camera.global_position = alvo if imediato else camera.global_position.lerp(alvo, 1.0 - exp(-7.0 * delta))
	camera.look_at(olhar + frente * 6.0)

## Fotos de conferencia + teste rapido de direcao. Uso: godot --path . -- --captura
func _capturar() -> void:
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	_camera_livre = true
	var vistas := {
		"01_geral": [Vector3(0, 150, 165), Vector3(0, 0, 0), 62.0],
		"02_ponte": [Vector3(-30, 6, -40), Vector3(0, 6, -68), 70.0],
		"03_lagoa": [Vector3(-66, 9, 56), Vector3(-30, 1, 26), 70.0],
		"04_montanha": [Vector3(44, 13, 44), Vector3(0, 7, 0), 70.0],
		"05_jogador": [Vector3.ZERO, Vector3.ZERO, 68.0],
	}
	for nome in vistas:
		var v: Array = vistas[nome]
		camera.fov = v[2]
		if nome == "05_jogador":
			_seguir(1.0, true)
		else:
			camera.global_position = v[0]
			camera.look_at(v[1])
		for i in 20:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(pasta.path_join(nome + ".png"))
		print("foto ", nome, " fps=", Engine.get_frames_per_second(), " desenhos=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	# direcao: acelera da base e depois vira
	_camera_livre = false
	var inicio := carro.global_position
	Input.action_press("acelerar")
	for passo in 6:
		for i in 30:
			await get_tree().physics_frame
		if passo == 3:
			Input.action_press("direita")
		print("carro t=%.1fs pos=%s vel=%.1f chao=%s" % [(passo + 1) * 0.5, carro.global_position.snapped(Vector3.ONE * 0.1), carro.velocidade, carro.is_on_floor()])
	Input.action_release("acelerar")
	Input.action_release("direita")
	print("distancia percorrida ", inicio.distance_to(carro.global_position))
	await _trajeto("rampa leste da montanha", Vector3(48, 1, 0), PI * 0.5, 2.6)
	await _trajeto("ponte ate o mirante", Vector3(0, 10, -18), 0.0, 3.9)
	await _trajeto("rampa do mirante", Vector3(45, 1, -94), PI * 0.5, 2.7)
	await _trajeto("rampa oeste da montanha", Vector3(-48, 1, 0), -PI * 0.5, 2.6)
	await _trajeto("rampa sul da montanha", Vector3(0, 1, 48), 0.0, 2.6)
	# desempenho com a camera do jogador, parado
	carro.global_transform = arena.pontos_de_partida()[0]
	_seguir(1.0, true)
	for i in 240:
		await get_tree().process_frame
	print("fps=", Engine.get_frames_per_second(), " desenhos=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " triangulos=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()

func _trajeto(nome: String, pos: Vector3, giro: float, segundos: float) -> void:
	carro.global_transform = Transform3D(Basis(Vector3.UP, giro), pos)
	carro.velocity = Vector3.ZERO
	carro.velocidade = 0.0
	for i in 20:
		await get_tree().physics_frame
	Input.action_press("acelerar")
	var maior := carro.global_position.y
	for i in int(segundos * 60):
		await get_tree().physics_frame
		maior = maxf(maior, carro.global_position.y)
	Input.action_release("acelerar")
	print(nome, ": fim=", carro.global_position.snapped(Vector3.ONE * 0.1), " altura maxima=%.1f" % maior)
