## Capturas da partida de verdade em Neo Shangai, com a interface, o minimapa e os rivais em volta (janela real, fora da tela).
## godot --path jogo --resolution 1280x720 --position 5000,3000 --script res://testes/neo_fotos.gd -- --fotos=<prefixo> [--so=a,b] [--perfil-mobile --toque]
extends SceneTree

const Arenas := preload("res://scripts/arenas.gd")
const Perfil := preload("res://scripts/perfil.gd")
## [nome, onde, rumo em graus, modelo, rivais [[onde, rumo]...]]: rivais do mesmo andar, acima e abaixo
const CENAS := [
	["1_distrito_central", Vector3(20, 0, 95), 6, 0, [[Vector3(16, 0, 50), 20], [Vector3(30, 0, 38), -40], [Vector3(-60, 8, -50), 90], [Vector3(60, 0, -30), 180]]],
	["2_viaduto_elevado", Vector3(-190, 16, 300), 90, 2, [[Vector3(-150, 16, 304), 90], [Vector3(-128, 16, 297), 90], [Vector3(-110, 0, 240), 0], [Vector3(-60, 0, 330), 90]]],
	["3_zona_industrial", Vector3(-240, 0, 205), 0, 3, [[Vector3(-243, 0, 160), 10], [Vector3(-230, 0, 145), 200], [Vector3(-300, 16, 120), 0], [Vector3(-180, 8, -60), 0]]],
	["4_mercado_noturno", Vector3(-25, 0, 207), -90, 4, [[Vector3(-62, 0, 206), -90], [Vector3(-20, 8, 225), 90], [Vector3(20, 8, 200), 90], [Vector3(-80, 0, 180), 0]]],
	["5_torre_corporativa", Vector3(262, 8, 58), 25, 1, [[Vector3(255, 8, 20), 0], [Vector3(230, 8, 35), 90], [Vector3(300, 16, 60), 0], [Vector3(200, 0, 100), 0]]],
	["6_andares_no_minimapa", Vector3(-306, 0, 170), 0, 0, [[Vector3(-303, 0, 128), 0], [Vector3(-300, 16, 100), 0], [Vector3(-285, 8, -40), 0], [Vector3(-200, 0, 130), 90]]],
]

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.substr(nome.length() + 3)
	return padrao

func _initialize() -> void:
	_rodar.call_deferred()

func _por(c: CharacterBody3D, p: Vector3, graus: float, v: float) -> void:
	c.global_position = p + Vector3.UP * 0.05
	c.rotation = Vector3(0, deg_to_rad(-graus), 0)
	c.velocity = -c.global_basis.z * v
	c.velocidade = v

func _rodar() -> void:
	Perfil.do_menu = true
	Perfil.arena = "neo_shangai"
	Perfil.arquivo = "user://perfil_neo_fotos.cfg"
	change_scene_to_file(Arenas.CENA)
	for i in 8:
		await process_frame
	var main: Node = current_scene
	main.mira.sentar(false)
	var so := _arg("so", "")
	for cena in CENAS:
		if so != "" and str(cena[0]).get_slice("_", 0) not in so.split(","):
			continue
		var carro: CharacterBody3D = main.carro
		while carro.modelo != cena[3]:
			carro.trocar_modelo()
		var rivais: Array = main.combate.inimigos
		for i in rivais.size():
			rivais[i].vida = rivais[i].vida_max
			if i < cena[4].size():
				_por(rivais[i], cena[4][i][0], cena[4][i][1], 10.0)
			else:
				_por(rivais[i], Vector3(-400 + 90 * i, 0, -380), 0.0, 0.0)
		carro.vida = carro.MODELOS[carro.modelo].vida * 0.7
		_por(carro, cena[1], cena[2], 14.0)
		main._seguir(0.0, true)
		Input.action_press("acelerar")
		for i in 45:
			await physics_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s.png" % [_arg("fotos", "neo"), cena[0]])
		print("%s: %d desenhos, %.1f ms" % [cena[0], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0)])
		Input.action_release("acelerar")
	print("FIM falhas=0")
	quit()
