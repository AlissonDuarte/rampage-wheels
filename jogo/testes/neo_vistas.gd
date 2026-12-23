## Fotos de conferencia dos bairros de Neo Shangai com um carro parado na frente (janela real, fora da tela).
## godot --path jogo --resolution 1280x720 --position 5000,3000 --script res://testes/neo_vistas.gd -- --fotos=<prefixo> [--so=nome,nome] [--perfil-mobile --toque]
extends SceneTree

class Combate extends Node3D:
	var inimigos := []
	func eh_carro(_n: Object) -> bool: return false
	func alvo_para(_a, _b, _c, _d, _e = null) -> Node3D: return null

class Piloto extends Node:
	func forca(_q: String) -> float: return 0.0

## [nome, carro, rumo em graus (0 = norte), modelo]
const VISTAS := [
	["praca", Vector3(20, 0, 58), 8, 0], ["praca_sul", Vector3(-18, 0, -48), 180, 1], ["ponte", Vector3(-60, 8, -50), -90, 2],
	["torre", Vector3(160, 0, 128), -20, 3], ["patio", Vector3(262, 8, 40), 40, 4], ["viaduto", Vector3(-150, 16, 300), 90, 0],
	["viaduto_curva", Vector3(296, 16, 150), 0, 1], ["sob_viaduto", Vector3(-306, 0, 160), 0, 2], ["industrial", Vector3(-240, 0, 175), 0, 3],
	["galpao", Vector3(-153, 0, 168), 0, 4], ["mercado", Vector3(-55, 0, 207), -90, 0], ["mercado_laje", Vector3(66, 0, 222), 90, 1],
	["mercado_cima", Vector3(50, 8, 215), 90, 2], ["periferia", Vector3(330, 0, -330), 60, 3], ["entrada_n", Vector3(0, 0, -340), 180, 4], ["alto", Vector3(-20, 60, 200), 0, -1],
]

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.substr(nome.length() + 3)
	return padrao

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	var t := Time.get_ticks_msec()
	var arena: Node3D = load("res://scripts/arenas.gd").criar("neo_shangai")
	root.add_child(arena)
	print("arena montada em %d ms" % (Time.get_ticks_msec() - t))
	var comb := Combate.new()
	root.add_child(comb)
	var cam := Camera3D.new()
	cam.fov = 70
	root.add_child(cam)
	cam.make_current()
	var so := _arg("so", "")
	for v in VISTAS:
		if so != "" and v[0] not in so.split(","):
			continue
		var giro := deg_to_rad(-v[2])
		var frente := Vector3(-sin(giro), 0, -cos(giro))
		var c: Node3D = null
		if v[3] >= 0:
			c = load("res://scripts/carro.gd").new()
			c.arena = arena
			c.combate = comb
			c.piloto = Piloto.new()
			c.modelo = v[3]
			c.position = v[1] + Vector3.UP * 0.05
			c.rotation.y = giro
			root.add_child(c)
			cam.look_at_from_position(v[1] - frente * 7.5 + Vector3(0, 3.4, 0), v[1] + frente * 14 + Vector3(0, 2.2, 0))
		else:
			cam.look_at_from_position(v[1], v[1] + frente * 100 + Vector3(0, -30, 0))
		for i in 24:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s.png" % [_arg("fotos", "neo"), v[0]])
		print("%s: %d desenhos, %d mil triangulos, %.1f ms" % [v[0], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, 1000.0 / maxf(Engine.get_frames_per_second(), 1.0)])
		if c:
			c.queue_free()
	print("FIM falhas=0")
	quit()
