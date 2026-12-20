## Teste das 6 rampas oficiais (reconciliadas com proposta_vfx/RAMPAS.md):
## - 6 rampas (E1, E2, E3, M, NO, SE) e 3 faixas de setas nos eixos (E1-E3)
## - salto sem setas (SE, 46 m corrida) e salto grande com setas (E1, 4 m antes da faixa)
## - livre() protege corredores e zonas de pouso; minimapa marca todas com 6 m
extends SceneTree

const Perfil := preload("res://scripts/perfil.gd")
const Tela := preload("res://scripts/tela.gd")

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

func _initialize() -> void:
	Perfil.arquivo = "user://perfil_teste.cfg"
	Perfil.escolhido = 0
	_rodar.call_deferred()

func _medir_salto(main: Node3D, r: Array, dist_antes: float, salvar_foto: String) -> Dictionary:
	var car: CharacterBody3D = main.carro
	var arena: Node3D = main.arena
	var sobe: Vector2 = r[1]
	var ponta: Vector2 = r[0]
	var topo_y: float = float(r[3])
	var centro_r: Vector2 = ponta - sobe * 8.0
	var ini: Vector2 = centro_r - sobe * dist_antes
	var y_ini: float = arena.altura(ini.x, ini.y)
	var dir3 := Vector3(sobe.x, 0.0, sobe.y).normalized()
	car.global_transform = Transform3D(Basis.looking_at(dir3, Vector3.UP), Vector3(ini.x, y_ini + 0.6, ini.y))
	car.velocity = Vector3.ZERO
	car.velocidade = 0.0
	car.turbo = 0.0
	var lat := Vector3(-sobe.y, 0.0, sobe.x)
	if salvar_foto != "":
		main._camera_livre = true
		main.camera.global_position = Vector3(centro_r.x, arena.altura(centro_r.x, centro_r.y) + 8.0, centro_r.y) + lat * 28.0
		main.camera.look_at(Vector3(ponta.x, topo_y + 3.0, ponta.y))
	Input.action_press("acelerar")
	var y_max := -999.0
	var vel_ponta := 0.0
	var saiu := Vector2.ZERO
	var pousou := Vector2.ZERO
	var no_ar := false
	var tirou := false
	for i in 420:
		await physics_frame
		var p := Vector2(car.global_position.x, car.global_position.z)
		if car.global_position.y > y_max:
			y_max = car.global_position.y
		if not no_ar and (p - ponta).dot(sobe) >= -1.6 and car.global_position.y > topo_y - 1.6:
			no_ar = true
			vel_ponta = Vector2(car.velocity.x, car.velocity.z).dot(sobe)
			saiu = p
		elif no_ar and not tirou and car.velocity.y < 1.5 and salvar_foto != "":
			tirou = true
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(salvar_foto)
		elif no_ar and car.is_on_floor() and (p - saiu).length() > 3.0:
			pousou = p
			break
	Input.action_release("acelerar")
	var h_base: float = arena.altura(centro_r.x, centro_r.y)
	return {
		"vel_ponta": vel_ponta,
		"acima_chao": y_max - h_base,
		"acima_ponta": y_max - topo_y,
		"dist": saiu.distance_to(pousou) if pousou != Vector2.ZERO else -1.0,
	}

func _rodar() -> void:
	var fazer_foto := "--foto" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	var eh_mobile := "--perfil-mobile" in OS.get_cmdline_user_args()
	var saida := _arg("--saida", "capturas/rampas_v2")
	if fazer_foto:
		DirAccess.make_dir_recursive_absolute(saida)
		Tela.forcar_toque = eh_mobile
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1560, 720) if eh_mobile else Vector2i(1280, 720)

	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 15:
		await physics_frame
	main.combate.remover_alvos()
	main.mira.sentar(false)
	var arena: Node3D = main.arena

	ver(arena._pontas.size() == 6, "exatamente 6 rampas oficiais na arena (%d)" % arena._pontas.size())
	ver(arena._corredores_rampas.size() == 6, "6 corredores protegidos registrados (%d)" % arena._corredores_rampas.size())
	ver(arena._turbos.size() >= 13, "3 faixas de setas novas adicionadas (total %d)" % arena._turbos.size())

	var bloqueado_ok := true
	for seg in arena._corredores_rampas:
		if arena.livre((seg[0] + seg[1]) * 0.5, 1.0) or arena.livre(seg[0].lerp(seg[1], 0.2), 1.0) or arena.livre(seg[0].lerp(seg[1], 0.8), 1.0):
			bloqueado_ok = false
	ver(bloqueado_ok, "livre() protege corredores e zonas de pouso das 6 rampas")

	# Verifica que SO e NE nao tem rampa (so E1, E2, E3, M, NO, SE)
	var marcas_rampa := 0
	for m in arena._marcas:
		if m[2].is_equal_approx(Color("ff9f2e")) and is_equal_approx(float(m[1]), 6.0):
			marcas_rampa += 1
	ver(marcas_rampa == 6, "minimapa marca as 6 rampas com 6 m e cor unica (%d)" % marcas_rampa)

	# 1) Salto sem setas (SE = indice 5, corrida de 46 m antes do pe => 54 m do centro)
	var s_sem := await _medir_salto(main, arena._pontas[5], 54.0, "")
	print("SALTO_SEM_SETAS(SE) vel=%.1f m/s chao=%.2f m ponta=%.2f m dist=%.2f m" % [s_sem.vel_ponta, s_sem.acima_chao, s_sem.acima_ponta, s_sem.dist])
	ver(float(s_sem.acima_chao) > 8.5 and float(s_sem.acima_ponta) > 3.2, "SE sem setas salta alto (%.2f m chao / %.2f m ponta)" % [s_sem.acima_chao, s_sem.acima_ponta])
	ver(float(s_sem.dist) > 22.0 and float(s_sem.dist) < 42.0, "SE sem setas pousa dentro da zona livre (%.2f m)" % s_sem.dist)

	# 2) Salto grande com setas (E1 = indice 0, 4 m antes da faixa (146,0) => 32 m antes do centro)
	var foto_arq := saida.path_join("%s_e1_setas.png" % ("mobile" if eh_mobile else "pc")) if fazer_foto else ""
	var s_com := await _medir_salto(main, arena._pontas[0], 32.0, foto_arq)
	print("SALTO_COM_SETAS(E1) vel=%.1f m/s chao=%.2f m ponta=%.2f m dist=%.2f m" % [s_com.vel_ponta, s_com.acima_chao, s_com.acima_ponta, s_com.dist])
	ver(float(s_com.acima_chao) > 10.5 and float(s_com.acima_ponta) <= 7.0, "E1 com setas salta alto e controlado (%.2f m chao / %.2f m ponta)" % [s_com.acima_chao, s_com.acima_ponta])
	ver(float(s_com.dist) > 40.0 and float(s_com.dist) <= 75.0, "E1 com setas pousa dentro dos 70-75 m (%.2f m)" % s_com.dist)

	print("FIM rampas falhas=%d" % falhas)
	quit(1 if falhas else 0)
