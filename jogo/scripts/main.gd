## Teste da arena: cria o carro, a camera, os controles e (com --captura) tira fotos.
extends Node3D

const Carro := preload("res://scripts/carro.gd")
const Painel := preload("res://scripts/painel.gd")
const Minimapa := preload("res://scripts/minimapa.gd")
const Bots := preload("res://scripts/bots.gd")
const Controles := preload("res://scripts/controles.gd")
const Combate := preload("res://scripts/combate.gd")
const Mira := preload("res://scripts/mira.gd")
const Perfil := preload("res://scripts/perfil.gd")
const Pausa := preload("res://scripts/pausa.gd")
const DanoTela := preload("res://scripts/dano_tela.gd")
const Alarme := preload("res://scripts/alarme.gd")
const ControlesToque := preload("res://scripts/controles_toque.gd")
const Tela := preload("res://scripts/tela.gd")
const EsferasPoder := preload("res://scripts/esferas_poder.gd")
const EfeitosPoder := preload("res://scripts/efeitos_poder.gd")
const KillFeed := preload("res://scripts/kill_feed.gd")
const RedePartida := preload("res://scripts/rede_partida.gd")
const HostP2P := preload("res://scripts/host_p2p.gd")
const Placar := preload("res://scripts/placar.gd")
const Musica := preload("res://scripts/musica.gd")
const Arenas := preload("res://scripts/arenas.gd")
const VoltarBase := preload("res://scripts/voltar_base.gd")

@onready var arena: Node3D = $Arena
var carro: CharacterBody3D
var combate := Combate.new()
var esferas_poder: Node
var mira := Mira.new()
var camera := Camera3D.new()
var _camera_livre := false

## A cena traz a arena padrao; as outras entram trocando o script do no, antes de ele montar o mapa.
func _enter_tree() -> void:
	var id := Arenas.da_partida()
	if id != Arenas.PADRAO:
		$Arena.set_script(load(Arenas.dados(id).script))

func _ready() -> void:
	Musica.de(self).partida(Arenas.da_partida())
	_acoes()
	carro = Carro.new()
	carro.arena = arena
	var online: bool = not Perfil.online.is_empty()
	var bases: Array[Transform3D] = arena.pontos_de_partida()
	carro.transform = bases[(int(Perfil.online.get("car", 0)) if online else 0) % bases.size()]
	combate.carro = carro
	combate.arena = arena
	carro.combate = combate
	if Perfil.do_menu:
		carro.modelo = Perfil.escolhido
	add_child(combate)
	add_child(carro)
	esferas_poder = EsferasPoder.new()
	esferas_poder.name = "EsferasPoder"
	esferas_poder.combate = combate
	add_child(esferas_poder)
	var efeitos_poder := EfeitosPoder.new()
	efeitos_poder.name = "EfeitosPoder"
	efeitos_poder.combate = combate
	combate.poderes = efeitos_poder
	add_child(efeitos_poder)
	camera.fov = 68.0
	camera.far = arena.visao() + 80.0 # alem disso a neblina ja cobriu tudo
	add_child(camera)
	camera.current = true
	mira.carro = carro
	mira.combate = combate
	mira.camera = camera
	carro.mira = mira
	add_child(mira)
	_seguir(1.0, true)
	_interface()
	# os testes de direcao rodam sem alvos no caminho
	if not "--captura" in OS.get_cmdline_user_args():
		if not online:
			combate.criar_alvos()
		# no celular comeca com a mira automatica: a camera acompanha o carro
		mira.sentar(not Tela.toque())
		var bots := Bots.new()
		bots.name = "Bots"
		bots.combate = combate
		add_child(bots)
		if Perfil.do_menu: # partida rapida do menu ja comeca com adversarios (online: so os outros jogadores)
			if not online:
				bots.mudar.call_deferred("medio")
			var pausa := Pausa.new()
			pausa.name = "Pausa"
			pausa.controles = find_child("Controles", true, false)
			add_child(pausa)
			var c: Control = find_child("Controles", true, false)
			if Tela.toque():
				c.pausa = pausa
	if online:
		if bool(Perfil.online.get("p2p", false)) and bool(Perfil.online.get("host", false)):
			var p2p := get_node_or_null("/root/SalaP2P")
			if p2p and not p2p.partida_ativa.is_empty():
				var host := HostP2P.new()
				host.name = "HostP2P"
				host.partida_dados = p2p.partida_ativa
				add_child(host)
		var rede := RedePartida.new()
		rede.name = "Rede"
		rede.combate = combate
		rede.carro = carro
		rede.dados = Perfil.online
		add_child(rede)
	var des := get_tree().root.get_node_or_null("Desempenho")
	if des and des.habilitado:
		var modo_p := "sala" if (online and bool(Perfil.online.get("custom", false))) else ("online" if online else ("captura" if "--captura" in OS.get_cmdline_user_args() else "local"))
		des.iniciar_partida(str(Perfil.online.get("match_id", "")), Arenas.da_partida(), modo_p)
	print("arena montada em %.1f s" % (Time.get_ticks_msec() / 1000.0))
	if "--captura" in OS.get_cmdline_user_args():
		_capturar()
	_tirar_tela_de_carga()

## Com a arena pronta, aquece os efeitos atras da tela de carregamento e so entao a tira.
func _tirar_tela_de_carga() -> void:
	var tela := get_tree().root.get_node_or_null("TelaCarga")
	if tela == null:
		return
	await get_tree().process_frame
	await tela.aquecer(self, carro)
	var rede := get_node_or_null("Rede")
	var sala: bool = Perfil.online.get("p2p", false)
	if sala:
		tela.aguardar_jogadores()
	var limite := Time.get_ticks_msec() + (60000 if sala else 8000) # sala: espera o anfitriao liberar
	while rede != null and rede.estado == "conectando" and Time.get_ticks_msec() < limite:
		await get_tree().process_frame
	if is_instance_valid(tela):
		tela.fechar()

func _acoes() -> void:
	var mapa := {
		"acelerar": [KEY_W, KEY_UP], "frear": [KEY_S, KEY_DOWN],
		"esquerda": [KEY_A, KEY_LEFT], "direita": [KEY_D, KEY_RIGHT],
		"derrapar": [KEY_SPACE], "reiniciar": [KEY_R], "trocar": [KEY_C],
		"atirar": [KEY_F, KEY_CTRL], "nitro": [KEY_SHIFT], "lugar": [KEY_E], "placar": [KEY_TAB], "poder": [KEY_Q],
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
	var dano := DanoTela.new() # primeiro: o painel e o minimapa ficam por cima
	dano.name = "Dano"
	dano.carro = carro
	dano.camera = camera
	combate.atingido.connect(dano.atingido)
	tela.add_child(dano)
	var alarme := Alarme.new()
	alarme.name = "Alarme"
	alarme.carro = carro
	combate.atingido.connect(alarme.atingido)
	add_child(alarme)
	var painel := Painel.new()
	painel.name = "Painel"
	painel.carro = carro
	painel.mira = mira
	tela.add_child(painel)
	var minimapa := Minimapa.new()
	minimapa.name = "Minimapa"
	minimapa.carro = carro
	minimapa.combate = combate
	tela.add_child(minimapa)
	var feed := KillFeed.new()
	feed.name = "KillFeed"
	feed.carro = carro
	feed.combate = combate
	combate.abatido.connect(feed.abatido)
	tela.add_child(feed)
	var controles: Control = ControlesToque.new() if Tela.toque() else Controles.new()
	controles.name = "Controles"
	controles.mira = mira
	var placar := Placar.new()
	placar.name = "Placar"
	placar.painel = painel
	placar.combate = combate
	placar.carro = carro
	placar.mira = mira
	tela.add_child(placar)
	if Tela.toque():
		controles.carro = carro
		controles.placar = placar
	tela.add_child(controles)
	var base := VoltarBase.new()
	base.name = "VoltarBase"
	base.carro = carro
	tela.add_child(base)
	if Tela.toque(): # o minimapa sai de baixo do entalhe
		var margem := Tela.margens(minimapa)
		minimapa.offset_left -= margem.z - 12.0
		minimapa.offset_right -= margem.z - 12.0

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("lugar"):
		mira.sentar(not mira.ativa)
	if not _camera_livre:
		if mira.ativa:
			mira.atualizar(delta)
		else:
			_seguir(delta, false)

var _rumo_cam := 0.0 # para onde a camera do motorista olha (rad)
var _cam_voltando := false

func _seguir(delta: float, imediato: bool) -> void:
	# rodopiando, a camera do motorista fica firme: ele ve para que lado o carro roda e contra-esterca
	var rumo_carro := carro.global_rotation.y
	if imediato or carro.morto:
		_rumo_cam = rumo_carro
		_cam_voltando = false
	elif carro.sem_controle():
		_cam_voltando = true
	elif _cam_voltando:
		_rumo_cam = lerp_angle(_rumo_cam, rumo_carro, 1.0 - exp(-8.0 * delta))
		_cam_voltando = absf(angle_difference(_rumo_cam, rumo_carro)) > 0.03
	else:
		_rumo_cam = rumo_carro
	var frente := -carro.global_transform.basis.z
	if _cam_voltando:
		frente = Vector3(-sin(_rumo_cam), 0.0, -cos(_rumo_cam))
	var olhar: Vector3 = carro.global_position + carro.desvio_visual + Vector3(0, 2.0, 0) # online: segue a carroceria, nao a correcao
	var recuo: Vector2 = carro.MODELOS[carro.modelo].camera # carros maiores pedem camera mais longe
	var alvo := olhar - frente * recuo.x + Vector3(0, recuo.y, 0)
	# nao deixa a camera entrar nas rochas
	var consulta := PhysicsRayQueryParameters3D.create(olhar, alvo)
	consulta.exclude = [carro.get_rid()]
	var bate := get_world_3d().direct_space_state.intersect_ray(consulta)
	if bate:
		alvo = bate.position.lerp(olhar, 0.08)
	camera.global_position = alvo if imediato or (bate and carro.global_position.y < -2.0) else camera.global_position.lerp(alvo, 1.0 - exp(-7.0 * delta))
	camera.look_at(olhar + frente * 6.0)
	# no turbo a lente abre, o que aumenta a sensacao de velocidade
	camera.fov = lerpf(camera.fov, 86.0 if carro.acelerado() else 68.0, 1.0 - exp(-6.0 * delta))

## Fotos de conferencia + teste rapido de direcao. Uso: godot --path . -- --captura
func _capturar() -> void:
	var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
	DirAccess.make_dir_recursive_absolute(pasta)
	_camera_livre = true
	# fotos sempre no mesmo tamanho
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var vistas := {
		"01_geral": [Vector3(0, 430, 330), Vector3(0, 0, 20), 62.0],
		"02_canion": [Vector3(-84, 34, -66), Vector3(-142, 0, -145), 70.0],
		"03_cidade": [Vector3(92, 46, -74), Vector3(178, 2, -146), 70.0],
		"04_oasis": [Vector3(-80, 24, 214), Vector3(-148, 0, 148), 70.0],
		"05_jogador": [Vector3.ZERO, Vector3.ZERO, 68.0],
		"06_patio": [Vector3(-158, 38, 46), Vector3(-224, 0, -16), 70.0],
		"07_tunel": [Vector3(52, 7, -158), Vector3(0, 4, -165), 70.0],
		"08_lama_dunas": [Vector3(-10, 30, 150), Vector3(100, 0, 190), 75.0],
	}
	for nome in vistas:
		var v: Array = vistas[nome]
		camera.fov = v[2]
		camera.far = 1100.0 if nome == "01_geral" else arena.visao() + 80.0
		if nome == "05_jogador":
			_seguir(1.0, true)
		else:
			camera.global_position = v[0]
			camera.look_at(v[1])
		for i in 30:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(pasta.path_join(nome + ".png"))
		print("foto ", nome, " fps=", Engine.get_frames_per_second(), " desenhos=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	# retratos do carro
	_camera_livre = true
	camera.fov = 40.0
	for foto in [["11_carro_frente", Vector3(4.6, 2.6, -5.6)], ["12_carro_traseira", Vector3(-4.2, 3.2, 6.0)]]:
		camera.global_position = carro.global_position + carro.global_basis * foto[1]
		camera.look_at(carro.global_position + Vector3(0, 0.9, 0))
		for i in 20:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(pasta.path_join(foto[0] + ".png"))
	# retratos do segundo carro
	carro.trocar_modelo()
	camera.fov = 40.0
	for foto in [["13_chibi_frente", Vector3(7.6, 5.0, -9.4)], ["14_chibi_traseira", Vector3(-7.0, 5.6, 9.8)]]:
		camera.global_position = carro.global_position + carro.global_basis * foto[1]
		camera.look_at(carro.global_position + Vector3(0, 1.9, 0))
		for i in 20:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(pasta.path_join(foto[0] + ".png"))
	_seguir(1.0, true)
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta.path_join("15_chibi_jogo.png"))
	# de lado e fora da base, para conferir a esteira no chao
	var na_base := carro.global_transform
	carro.global_position += -carro.global_basis.z * 11.0 + Vector3(0, 0.5, 0)
	for i in 60:
		await get_tree().process_frame
	camera.fov = 34.0
	camera.global_position = carro.global_position + carro.global_basis * Vector3(13.0, 2.0, 0.0)
	camera.look_at(carro.global_position + Vector3(0, 1.3, 0))
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta.path_join("17_esteira.png"))
	carro.global_transform = na_base
	# terceiro carro
	carro.trocar_modelo()
	camera.fov = 40.0
	for foto in [["18_interceptador_frente", Vector3(6.0, 3.4, -7.2)], ["19_interceptador_traseira", Vector3(-5.4, 3.8, 7.6)]]:
		camera.global_position = carro.global_position + carro.global_basis * foto[1]
		camera.look_at(carro.global_position + Vector3(0, 1.0, 0))
		for i in 20:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(pasta.path_join(foto[0] + ".png"))
	_seguir(1.0, true)
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta.path_join("20_interceptador_jogo.png"))
	# volta ao tanque para os testes de direcao (passa pelo quarto carro)
	carro.trocar_modelo()
	carro.trocar_modelo()
	carro.trocar_modelo()
	var outro: Node3D = preload("res://modelos/carro.glb").instantiate()
	add_child(outro)
	outro.global_transform = carro.global_transform.translated_local(Vector3(5.6, 0, 0))
	camera.fov = 40.0
	camera.global_position = carro.global_position + carro.global_basis * Vector3(2.8, 4.2, -18.0)
	camera.look_at(carro.global_position + carro.global_basis * Vector3(2.3, 1.4, 0))
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta.path_join("16_comparacao.png"))
	outro.queue_free()
	camera.fov = 68.0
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
	await _trajeto("tunel", Vector3(34, 1, -161.5), PI * 0.5, 3.0)
	await _trajeto("rampa do planalto", Vector3(150, 1, -218), PI * 0.5, 3.2)
	await _trajeto("pista radial leste", Vector3(80, 1, 0), -PI * 0.5, 3.0)
	await _trajeto("mola do canion", Vector3(-138, 1, -96), 0.0, 2.0)
	await _trajeto("rampa leste da montanha", Vector3(48, 1, 0), PI * 0.5, 2.6)
	await _trajeto("ponte ate o mirante", Vector3(0, 10, -18), 0.0, 3.9)
	await _trajeto("rampa do mirante", Vector3(45, 1, -94), PI * 0.5, 2.7)
	await _trajeto("rampa oeste da montanha", Vector3(-48, 1, 0), -PI * 0.5, 2.6)
	await _trajeto("rampa sul da montanha", Vector3(0, 1, 48), 0.0, 2.6)
	# turbo: entra numa faixa de setas do anel externo e fotografa o painel
	var pad: Array = arena._turbos[4]
	var dir: Vector2 = pad[1]
	var antes: Vector2 = pad[0] - dir * 26.0
	carro.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Vector3(antes.x, 0.5, antes.y))
	carro.velocity = Vector3.ZERO
	carro.velocidade = 0.0
	_seguir(1.0, true)
	Input.action_press("acelerar")
	var fotografou := false
	for i in 260:
		await get_tree().physics_frame
		if i % 15 == 0:
			var painel: Control = find_child("Painel", true, false)
			print("turbo t=%.2f kmh=%.0f rpm=%.0f marcha=%s turbo=%.1f" % [i / 60.0, painel.kmh, painel.rpm, painel.texto_marcha(), carro.turbo])
		if not fotografou and carro.turbo > 0.0 and carro.turbo < 1.7:
			fotografou = true
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(pasta.path_join("09_turbo.png"))
	Input.action_release("acelerar")
	await _testar_toque(pasta)
	# tanque parado gira no proprio eixo
	carro.global_transform = arena.pontos_de_partida()[0]
	carro.velocity = Vector3.ZERO
	carro.velocidade = 0.0
	for i in 20:
		await get_tree().physics_frame
	var antes_giro := -carro.global_transform.basis.z
	var onde := carro.global_position
	Input.action_press("direita")
	for i in 60:
		await get_tree().physics_frame
	Input.action_release("direita")
	print("giro parado: %.0f graus, andou %.2f m" % [rad_to_deg(antes_giro.signed_angle_to(-carro.global_transform.basis.z, Vector3.UP)), onde.distance_to(carro.global_position)])
	# desempenho com a camera do jogador, parado
	carro.global_transform = arena.pontos_de_partida()[0]
	_seguir(1.0, true)
	for i in 240:
		await get_tree().process_frame
	print("fps=", Engine.get_frames_per_second(), " desenhos=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " triangulos=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	await _testar_combate(pasta)
	get_tree().quit()

## Atira com os tres carros, confere dano, nitro, explosoes e renascimento.
func _testar_combate(pasta: String) -> void:
	var foto := func(nome: String) -> void:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(pasta.path_join(nome + ".png"))
	for vez in 3:
		combate.remover_alvos()
		carro.global_transform = arena.pontos_de_partida()[0]
		carro.velocity = Vector3.ZERO
		carro.velocidade = 0.0
		carro._renascer()
		combate.criar_alvos()
		_seguir(1.0, true)
		var alvo: Node3D = combate.inimigos[0]
		for i in 30:
			await get_tree().physics_frame
		camera.fov = 40.0
		_camera_livre = true
		camera.global_position = carro.global_position + carro.global_basis * Vector3(6.5, 4.6, -6.5)
		camera.look_at(carro.global_position + Vector3(0, 2.0, 0))
		for i in 20:
			await get_tree().process_frame
		await foto.call("25_armas_%d" % vez)
		_camera_livre = false
		camera.fov = 68.0
		_seguir(1.0, true)
		Input.action_press("atirar")
		var fotos := 0
		for i in 900:
			await get_tree().physics_frame
			if i == 40:
				await foto.call("21_combate_%d" % vez)
			if alvo.morto and fotos == 0:
				fotos = 1
				for k in 18:
					await get_tree().physics_frame
				await foto.call("22_explosao_%d" % vez)
				break
		Input.action_release("atirar")
		print("combate ", carro.MODELOS[carro.modelo].nome, ": alvo destruido=", alvo.morto, " vida=", carro.vida, " municao=", carro.municao, " nitro=%.0f" % carro.nitro)
		if vez == 0:
			var antes: float = carro.nitro
			Input.action_press("nitro")
			Input.action_press("acelerar")
			for i in 60:
				await get_tree().physics_frame
			Input.action_release("nitro")
			Input.action_release("acelerar")
			print("nitro usado: de %.0f para %.0f, vel=%.1f" % [antes, carro.nitro, carro.velocidade])
		if vez == 2:
			carro.receber(9999.0)
			for i in 18:
				await get_tree().physics_frame
			await foto.call("23_jogador_destruido")
			for i in 330:
				await get_tree().physics_frame
			print("renasceu=", not carro.morto, " vida=", carro.vida, " alvo renasceu=", not alvo.morto)
		carro.trocar_modelo()
		if carro.MODELOS[carro.modelo].arma == "chama": # este nao alcanca o alvo parado; tem teste proprio em testes/razor.gd
			carro.trocar_modelo()

func _trajeto(nome: String, pos: Vector3, giro: float, segundos: float) -> void:
	carro.global_transform = Transform3D(Basis(Vector3.UP, giro), pos)
	carro.velocity = Vector3.ZERO
	carro.velocidade = 0.0
	for i in 20:
		await get_tree().physics_frame
	Input.action_press("acelerar")
	var maior := carro.global_position.y
	for i in int(segundos * 60 * (1.8 if carro.MODELOS[carro.modelo].esteira else 1.3)):
		await get_tree().physics_frame
		maior = maxf(maior, carro.global_position.y)
	Input.action_release("acelerar")
	print(nome, ": fim=", carro.global_position.snapped(Vector3.ONE * 0.1), " altura maxima=%.1f" % maior)

func _dedo(id: int, pos: Vector2, apertou: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = id
	ev.position = pos
	ev.pressed = apertou
	get_viewport().push_input(ev, true)

## Dirige so com os controles da tela: um dedo no acelerador e outro no volante.
func _testar_toque(pasta: String) -> void:
	var c: Control = find_child("Controles", true, false)
	carro.global_transform = arena.pontos_de_partida()[0]
	carro.velocity = Vector3.ZERO
	carro.velocidade = 0.0
	carro.turbo = 0.0
	_seguir(1.0, true)
	for i in 20:
		await get_tree().physics_frame
	var frente := -carro.global_transform.basis.z
	var livre := Vector2(250, 420) # ponto qualquer sem botao
	_dedo(0, c.centro("acelerar"), true)
	_dedo(1, livre, true)
	var arrasto := InputEventScreenDrag.new()
	arrasto.index = 1
	arrasto.position = livre + Vector2(70, 0)
	get_viewport().push_input(arrasto, true)
	for i in 60:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(pasta.path_join("10_controles.png"))
	print("toque: vel=%.1f curva=%.0f graus direcao=%.2f" % [carro.velocidade, rad_to_deg(frente.signed_angle_to(-carro.global_transform.basis.z, Vector3.UP)), Input.get_axis("esquerda", "direita")])
	_dedo(0, c.centro("acelerar"), false)
	_dedo(1, livre, false)
	print("soltou: acelerar=", Input.is_action_pressed("acelerar"), " direcao=", Input.get_axis("esquerda", "direita"))
	_dedo(2, c.centro("frear"), true)
	for i in 110:
		await get_tree().physics_frame
	print("freio/re: vel=%.1f" % carro.velocidade)
	_dedo(2, c.centro("frear"), false)
