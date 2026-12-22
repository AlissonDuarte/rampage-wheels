## O carro do servidor anda igual ao carro do jogo? Mesmos comandos nos dois, um de cada vez, nas cinco bases.
## godot --headless --fixed-fps 60 --path jogo --script res://testes/servidor_paridade.gd
## Compara ate a primeira batida: encostando em parede, nem o jogo repete o proprio trajeto (Godot Physics). Tolerancia: 1 mm.
extends SceneTree

const PASSOS := 400
var falhas := 0
var _freou := false
var _turbinou := false

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	var arena: Node3D = load("res://scripts/arena.gd").new()
	root.add_child(arena)
	for i in 10:
		await physics_frame
	for modelo in 5:
		var pior := 0.0
		var passos := 0
		var andou := 0.0
		for base in 7: # 5 e 6: em cima do caminho de uma faixa de setas, contra e a favor
			var jogo := await _andar(arena, "res://scripts/carro.gd", "res://scripts/combate.gd", modelo, base)
			var serv := await _andar(arena, "res://servidor/carro_servidor.gd", "res://servidor/combate_servidor.gd", modelo, base)
			for i in mini(jogo.size(), serv.size()):
				pior = maxf(pior, jogo[i].distance_to(serv[i]))
				if i > 0:
					andou += jogo[i].distance_to(jogo[i - 1])
			passos += mini(jogo.size(), serv.size())
			if base >= 5 and not (_freou if base == 5 else _turbinou):
				print("FALHA modelo %d: nao pisou nas setas (base %d)" % [modelo, base])
				falhas += 1
		var ok := pior < 0.001 and andou > 100.0
		print("ok    " if ok else "FALHA ", "modelo %d: %d passos, %.0f m, maior diferenca %.5f m" % [modelo, passos, andou, pior])
		falhas += 0 if ok else 1
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas > 0 else 0)

func _andar(arena: Node3D, carro_gd: String, combate_gd: String, modelo: int, base: int) -> PackedVector3Array:
	for q in arena._quebraveis: # o passeio anterior pode ter partido caixotes
		q[0].visible = true
	var combate: Node3D = load(combate_gd).new()
	combate.arena = arena
	var c: CharacterBody3D = load(carro_gd).new()
	var piloto: Node = load("res://servidor/piloto_remoto.gd").new()
	c.arena = arena
	c.combate = combate
	c.modelo = modelo
	c.piloto = piloto
	c.add_child(piloto)
	if base < 5:
		c.transform = arena.pontos_de_partida()[base]
	else:
		var t: Array = arena._turbos[4]
		var anda: Vector2 = -t[1] if base == 5 else t[1]
		var p: Vector2 = t[0] - anda * 9.0
		c.transform = Transform3D(Basis.looking_at(Vector3(anda.x, 0, anda.y), Vector3.UP), Vector3(p.x, arena.altura(p.x, p.y) + 0.3, p.y))
	_freou = false
	_turbinou = false
	if base >= 5: # ja embalado
		c.velocity = c.transform.basis.z * -20.0
		c.velocidade = 20.0
	combate.carro = c
	root.add_child(combate)
	root.add_child(c)
	c.nitro = 60.0
	var lugares := PackedVector3Array()
	for i in PASSOS:
		# acelera, curva para os dois lados, freio de mao, nitro e freio
		var t := i % 300
		piloto.aplicar({"seq": i + 1, "a": 0.0 if t > 260 else 1.0, "f": 1.0 if t > 260 else 0.0,
			"d": 0.8 if t > 90 and t < 130 else (-0.6 if t > 170 and t < 230 else 0.0), "derrapar": t > 110 and t < 130, "nitro": t > 20 and t < 80})
		piloto.proximo()
		await physics_frame
		if c.is_on_wall():
			break
		lugares.append(c.global_position)
		_freou = _freou or c.freio_seta > 0.0
		_turbinou = _turbinou or c.turbo > 0.0
	c.free()
	combate.free()
	await physics_frame
	return lugares
