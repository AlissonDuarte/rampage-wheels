## Asfalto molhado contra o seco, nos cinco carros: derrapa um pouco mais, sem rodar e sem matar a direcao.
## godot --headless --path jogo --script res://testes/asfalto_molhado.gd
extends "res://testes/fisica.gd"

const Superficies := preload("res://scripts/superficies.gd")
const SECO := Vector2(1.15, 11.0)
var corpo: StaticBody3D

func _rodar() -> void:
	for a in ["acelerar", "frear", "esquerda", "direita", "derrapar", "reiniciar", "trocar", "atirar", "nitro", "lugar"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	corpo = StaticBody3D.new()
	var col := CollisionShape3D.new()
	var caixa := BoxShape3D.new()
	caixa.size = Vector3(20000, 2, 20000)
	col.shape = caixa
	col.position.y = -1
	corpo.add_child(col)
	root.add_child(corpo)
	root.add_child(pista)
	var combate := Combate.new()
	root.add_child(combate)
	carro = load("res://scripts/carro.gd").new()
	carro.arena = pista
	carro.combate = combate
	root.add_child(carro)
	await passos(5)
	for m in carro.MODELOS.size():
		var nome: String = carro.MODELOS[carro.modelo].nome
		var s := await _volta(SECO, &"asfalto")
		var w := await _volta(Superficies.PISO_MOLHADO, &"asfalto_molhado")
		for r in [["seco   ", s], ["molhado", w]]:
			print("%s %s: topo %.0f km/h, freio %.1f m, curva %.0f graus/s deriva %.1f, freio de mao %.0f sobra %.1f, cavalo de pau %.0f" % [nome, r[0], r[1].topo * 3.6, r[1].freio, r[1].giro, r[1].deriva, r[1].mao, r[1].sobra, r[1].solta])
		ver(w.topo > s.topo * 0.97, "%s: mesma velocidade" % nome)
		ver(w.freio > s.freio * 1.03 and w.freio < s.freio * 1.45, "%s: freia um pouco mais longe (+%.0f%%)" % [nome, (w.freio / s.freio - 1.0) * 100.0])
		ver(w.giro > s.giro * 0.75 and w.giro < s.giro * 1.10, "%s: ainda faz a curva (%.0f%%)" % [nome, w.giro / s.giro * 100.0])
		ver(w.deriva + w.mao > s.deriva + s.mao + 0.5, "%s: derrapa mais" % nome)
		ver(w.deriva < 20.0 and w.solta < 25.0, "%s: acelerando na curva nao roda" % nome)
		ver(w.sobra < 6.0, "%s: solta o freio de mao e volta ao controle" % nome)
		carro.trocar_modelo()
		await passos(3)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)

func _deriva() -> float:
	return rad_to_deg((-carro.global_transform.basis.z).angle_to(carro.velocity)) if carro.velocity.length() > 1.0 else 0.0

func _volta(piso: Vector2, material: StringName) -> Dictionary:
	pista.piso = piso
	corpo.set_meta("superficie", material)
	var r := {}
	await por()
	Input.action_press("acelerar")
	await passos(600)
	r["topo"] = rapidez()
	await por(minf(r.topo, 25.0))
	var de := carro.global_position
	Input.action_press("frear")
	for i in 600:
		await physics_frame
		if rapidez() < 0.7:
			break
	r["freio"] = de.distance_to(carro.global_position)
	await por(20.0)
	Input.action_press("acelerar")
	Input.action_press("direita")
	var solta := 0.0
	for i in 90:
		await physics_frame
		solta = maxf(solta, _deriva())
	var a := carro.velocity
	await passos(30)
	r["giro"] = absf(rad_to_deg(Vector2(a.x, a.z).angle_to(Vector2(carro.velocity.x, carro.velocity.z)))) / 0.5
	r["deriva"] = _deriva()
	r["solta"] = solta
	await por(22.0)
	Input.action_press("acelerar")
	Input.action_press("direita")
	Input.action_press("derrapar")
	await passos(18) # toque curto no freio de mao, como se joga
	r["mao"] = _deriva()
	Input.action_release("derrapar")
	Input.action_release("direita")
	await passos(90)
	r["sobra"] = _deriva()
	return r
