## Alarme de pane. godot --headless --path jogo --script res://testes/alarme.gd
extends SceneTree

var falhas := 0
var main: Node3D

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func passar(s: float) -> void:
	await create_timer(s).timeout

func _rodar() -> void:
	for i in 10:
		await physics_frame
	var carro: CharacterBody3D = main.carro
	var alarme: AudioStreamPlayer = main.find_child("Alarme", true, false)
	var a: Node3D = main.combate.inimigos[0]
	for i in main.combate.inimigos:
		i._espera = 1e9
	var bater := func(fracao: float) -> void:
		carro.vida = carro.vida_max * fracao + 1.0
		main.combate.causar(carro, 1.0, a)

	bater.call(0.6)
	ver(not alarme.playing, "com vida boa, nao apita")
	bater.call(0.5)
	ver(alarme.playing and is_equal_approx(alarme.volume_db, alarme.VOLUME), "apita a partir de 50%, no volume normal")
	bater.call(0.25)
	await passar(0.05)
	ver(is_equal_approx(alarme.volume_db, alarme.VOLUME + alarme.REFORCO), "com 25% fica mais alto")
	var usados := {}
	for m in carro.MODELOS.size():
		var nome: String = carro.MODELOS[m].nome
		alarme.stop()
		carro.modelo = m
		carro.vida_max = carro.MODELOS[m].vida
		bater.call(0.2)
		ver(alarme.playing and alarme.stream.loop_mode != AudioStreamWAV.LOOP_DISABLED, "%s apita em laco" % nome)
		usados[alarme.stream.get_length()] = true
	ver(usados.size() == 4, "cada carro tem o seu som")
	await passar(1.0)
	var onde := alarme.get_playback_position()
	bater.call(0.2)
	ver(alarme.get_playback_position() >= onde - 0.01 or onde < 0.01, "outro dano nao recomeca o som")
	await passar(2.0)
	ver(alarme.playing, "segue enquanto o dano for recente")
	await passar(1.2)
	ver(not alarme.playing, "para quando o dano para")
	bater.call(0.2)
	carro.vida = carro.vida_max
	await passar(0.1)
	ver(not alarme.playing, "vida recuperada cala o alarme")
	bater.call(0.2)
	carro.receber(99999.0)
	await passar(0.1)
	ver(not alarme.playing, "destruido cala o alarme")
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
