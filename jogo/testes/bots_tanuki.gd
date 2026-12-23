## Partidas curtas so de bots com o Tanuki na roda: conta serras, minas, granadas e abates por arma.
## godot --headless --audio-driver Dummy --fixed-fps 60 --path jogo --script res://testes/bots_tanuki.gd -- --partidas=10 --minutos=3
## Regra do time: no maximo 10-15 partidas.
extends SceneTree

var abates := {}
var falhas := 0

func _initialize() -> void:
	_rodar.call_deferred()

func _rodar() -> void:
	var op := {"partidas": "10", "minutos": "3", "modo": "misto"}
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			op[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	var total := {"serras": 0, "serras_certas": 0, "serras_chao": 0, "minas": 0, "detonadas": 0, "granadas": 0, "granadas_certas": 0}
	var tanuki_linhas: Array = []
	for p in mini(int(op.partidas), 15):
		var main: Node3D = load("res://main.tscn").instantiate()
		root.add_child(main)
		for i in 5:
			await physics_frame
		main.mira.sentar(false)
		main.combate.remover_alvos()
		main.carro.morto = true
		main.carro.renasce = 1e9
		main.carro.global_position = Vector3(0, -15, 0)
		main.combate.abatido.connect(func(_a, _v, arma: String) -> void: abates[arma] = abates.get(arma, 0) + 1)
		var bots: Node = main.get_node("Bots")
		bots.quantos = 4
		bots.rodizio = 1 + p % 4 # sempre com o Tanuki (modelo 4) entre os 4
		bots.mudar(op.modo)
		for i in int(float(op.minutos) * 3600.0):
			await physics_frame
		var c: Dictionary = main.combate.tanuki.contagem
		for k in total:
			total[k] += int(c[k])
		for d in main.combate.metricas.linhas():
			if str(d.get("carro", "")) == "Tanuki":
				tanuki_linhas.append({"abates": d.abates, "mortes": d.mortes, "dano": snappedf(float(d.dano_causado), 1)})
		print("partida %d: %s" % [p + 1, c])
		main.combate.metricas.zerar()
		main.queue_free()
		await process_frame
		await process_frame
	print("TOTAL ", total)
	print("ABATES POR ARMA ", abates)
	print("TANUKI ", tanuki_linhas)
	if total.serras == 0:
		falhas += 1
		print("FALHA bots Tanuki nunca atiraram serra")
	if total.granadas == 0:
		falhas += 1
		print("FALHA bots Tanuki nunca lancaram granada")
	print("FIM falhas=%d" % falhas)
	quit()
