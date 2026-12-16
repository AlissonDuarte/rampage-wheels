## Uma partida so de bots que grava o resultado em JSON. Usado por testes/partidas.py.
## godot --headless --fixed-fps 60 --path jogo --script res://testes/partidas.gd -- --modo=ultra --minutos=5 --saida=C:/x.json
extends SceneTree

func _initialize() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred(main)

func _rodar(main: Node3D) -> void:
	for i in 5:
		await physics_frame
	var op := {"modo": "medio", "minutos": "5", "saida": "", "rodizio": "0", "carro": "-1"}
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			op[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	main.mira.sentar(false)
	main.carro.morto = true
	main.carro.renasce = 1e9
	main.carro.global_position = Vector3(0, -15, 0)
	var bots: Node = main.get_node("Bots")
	bots.quantos = 4
	bots.rodizio = int(op.rodizio)
	bots.carro_unico = int(op.carro)
	bots.mudar(op.modo)
	for i in int(float(op.minutos) * 3600.0):
		await physics_frame
	var lista: Array = main.combate.metricas.linhas().filter(func(d): return d.nome != "Você")
	for d in lista:
		for c in d.keys():
			if c.begins_with("_"):
				d.erase(c)
	var f := FileAccess.open(op.saida, FileAccess.WRITE)
	f.store_string(JSON.stringify({"opcoes": op, "bots": lista}))
	f.close()
	main.combate.metricas.zerar() # nao grava CSV na pasta do jogador
	quit()
