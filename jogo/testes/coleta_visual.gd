## Teste e fotos da animacao de coleta e recusa de esfera (spec proposta_vfx/COLETA.md).
## Uso: godot --headless --fixed-fps 60 --path jogo --script res://testes/coleta_visual.gd
## Fotos: godot --path jogo --rendering-method mobile --fixed-fps 60 --resolution 1560x720 --position 2000,2000 --script res://testes/coleta_visual.gd -- --perfil-mobile --foto --saida=<pasta>
extends SceneTree

var falhas := 0

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(nome + "="):
			return a.get_slice("=", 1)
	return padrao

func _quadros(n: int) -> void:
	for i in n:
		await process_frame

func _fis(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	var eh_mobile := "--perfil-mobile" in OS.get_cmdline_user_args()
	var fazer_foto := "--foto" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	var saida := _arg("--saida", "user://coleta_fotos")
	if fazer_foto:
		DirAccess.make_dir_recursive_absolute(saida)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1560, 720) if eh_mobile else Vector2i(1280, 720))

	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _quadros(20)
	await _fis(10)
	main.combate.remover_alvos()
	main.mira.sentar(false)

	var carro: CharacterBody3D = main.carro
	var esf: Node = main.esferas_poder
	var ef: Node3D = esf.efeito_coleta
	ver(ef != null and ef.ativos() == 0, "pool de coleta ocioso no inicio (0 draw calls)")

	var orb: Dictionary = esf.esferas[0]
	var onde: Vector3 = (orb.no as Node3D).global_position
	var cam_pos := onde + Vector3(4.8, 3.6, 8.2)
	if fazer_foto:
		main._camera_livre = true
		main.camera.global_position = cam_pos
		main.camera.look_at(onde + Vector3(0, 0.5, 0))
		await _quadros(8)

	# Move o jogador para coletar a esfera 0.
	carro.poder.limpar()
	carro.global_position = onde + Vector3(-2.0, -0.5, 0.0)
	carro.velocity = Vector3.ZERO
	await _fis(2)
	ver(not orb.ativa and not (orb.no as Node3D).visible, "esfera some no mesmo frame (respawn 25 s preservado)")
	ver(ef.ativos() == 1 and not carro.poder.vazio(), "coleta aciona pool de animacao e guarda poder")
	var d_repouso := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	if fazer_foto:
		await _quadros(3) # ~0.05 s: estouro + pop
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(saida.path_join("coleta_01_pop.png"))
		await _quadros(10) # ~0.22 s: esfera voando ao carro
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(saida.path_join("coleta_02_voo.png"))
		await _quadros(9) # ~0.37 s: pulso na AuraPoder + HUD
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(saida.path_join("coleta_03_pulso.png"))
	else:
		await _quadros(35)
	await _quadros(20)
	ver(ef.ativos() == 0, "slot volta ao repouso apos 0.42 s")

	# Testa recusa (carro ja tem poder guardado) na esfera 1.
	var orb2: Dictionary = esf.esferas[1]
	var no2: Node3D = orb2.no
	var vis2 := no2.get_child(0) as Node3D
	var pos_base: Vector3 = vis2.position
	if fazer_foto:
		main.camera.global_position = no2.global_position + Vector3(4.8, 3.6, 8.2)
		main.camera.look_at(no2.global_position + Vector3(0, 0.5, 0))
	carro.global_position = no2.global_position + Vector3(-1.2, -0.5, 0.0)
	await _fis(2)
	ver(orb2.ativa and no2.visible and ef.recusas_ativas() == 1, "recusa mantem esfera visivel e dispara tremida")
	await _quadros(4)
	if fazer_foto:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(saida.path_join("recusa_tremida.png"))
	await _quadros(30)
	ver(ef.recusas_ativas() == 0 and vis2.position.distance_to(pos_base) < 0.01, "apos recusa, filho interno volta a posicao base exata")

	# Testa coleta de bot distante (corte por distancia: 0 slots usados).
	var longe: Vector3 = main.camera.global_position + Vector3(0, 0, -120)
	ef.coletar(longe, 0.9, "azul", Color("2fa8ff"), carro, true)
	ver(ef.ativos() == 0, "bot distante (>65m PC / >45m mobile): 0 VFX")

	# Testa coleta de bot proximo (sem particulas).
	var perto: Vector3 = main.camera.global_position + Vector3(0, 0, -15)
	ef.coletar(perto, 0.9, "verde", Color("3ee07a"), carro, true)
	ver(ef.ativos() == 1, "bot proximo: animacao discreta sem particulas")
	await _quadros(25)
	ver(ef.ativos() == 0, "animacao discreta de bot encerra em 0.24 s")

	print("COLETA_CUSTO mobile=%s draws_amostra=%d pico_slots=%d" % [str(eh_mobile), d_repouso, ef.draw_calls_pico()])
	print("FIM coleta_visual falhas=", falhas)
	quit(falhas)
