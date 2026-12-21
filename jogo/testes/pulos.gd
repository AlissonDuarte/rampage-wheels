extends SceneTree
## Em velocidade, o terreno com desniveis tem que fazer o carro decolar (antes ele descia colado na outra face).
## godot --headless --fixed-fps 60 --path jogo --script res://testes/pulos.gd
func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	var arena: Node3D = load("res://scripts/arena.gd").new()
	root.add_child(arena)
	for i in 10:
		await physics_frame
	var pulos := 0
	var ar := 0.0
	var colado := 0
	var metros := 0.0
	for x in [-150.0, -60.0, 60.0, 150.0]:
		for z in [-190.0, -120.0, 120.0, 190.0]:
			for graus in [90.0, -90.0]:
				var combate: Node3D = load("res://servidor/combate_servidor.gd").new()
				combate.arena = arena
				var c: CharacterBody3D = load("res://servidor/carro_servidor.gd").new()
				var piloto: Node = load("res://servidor/piloto_remoto.gd").new()
				c.arena = arena
				c.combate = combate
				c.piloto = piloto
				c.add_child(piloto)
				c.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(graus)), Vector3(x, arena.altura(x, z) + 1.0, z))
				combate.carro = c
				root.add_child(combate)
				root.add_child(c)
				var fora := 0
				var subida := 0.0
				for i in 360:
					piloto.aplicar({"seq": i + 1, "a": 1.0})
					piloto.proximo()
					var antes := c.global_position
					await physics_frame
					if c.is_on_wall():
						break
					metros += Vector2(c.global_position.x - antes.x, c.global_position.z - antes.z).length()
					if i > 60 and not c.is_on_floor():
						fora += 1
						ar += 1.0 / 60.0
					else:
						if fora >= 9:
							pulos += 1
						fora = 0
					# colado: estava subindo rapido e no passo seguinte ja desce preso ao chao
					var vy := c.get_real_velocity().y
					if i > 60 and c.is_on_floor() and subida > 2.0 and vy < subida - 3.0:
						colado += 1
					subida = vy if c.is_on_floor() else 0.0
				c.free()
				combate.free()
				await physics_frame
	print("PULOS %d (>=0,15 s), ar %.1f s, colado %d vezes, %.0f m" % [pulos, ar, colado, metros])
	var ok := pulos >= 3
	print("ok    " if ok else "FALHA ", "carro decola nas cristas em velocidade (%d pulos)" % pulos)
	print("FIM falhas=%d" % (0 if ok else 1))
	quit(0 if ok else 1)
