## Bots em Neo Shangai: rodam pelos tres andares sem encalhar nem cair do mundo. O nivel vale para todos.
## godot --headless --fixed-fps 60 --path jogo --script res://testes/neo_bots.gd -- --arena=neo_shangai --nivel=dificil --semente=1 --minutos=2
extends SceneTree

var falhas := 0

func _initialize() -> void:
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	falhas += 0 if ok else 1

func _rodar() -> void:
	var nivel := "dificil"
	var minutos := 2.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nivel="):
			nivel = a.get_slice("=", 1)
		elif a.begins_with("--minutos="):
			minutos = float(a.get_slice("=", 1))
		elif a.begins_with("--semente="):
			seed(int(a.get_slice("=", 1)))
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await physics_frame
	main.mira.sentar(false)
	main.carro.morto = true
	main.carro.renasce = 1e9
	main.carro.global_position = Vector3(0, -15, 0)
	var bots: Node = main.get_node("Bots")
	bots.mudar(nivel)
	var carros: Array = main.combate.inimigos
	ver(carros.size() == bots.quantos and carros.size() >= 5, "%d bots" % carros.size())
	var dados := carros.map(func(c): return {"p": c.global_position, "andou": 0.0, "parado": 0.0, "pior": 0.0, "onde": Vector3.ZERO, "andar": [0, 0, 0], "re": 0, "enc": 0, "reset": 0, "vivo": 0})
	var fora := []
	for i in int(minutos * 3600.0):
		await physics_frame
		for k in carros.size():
			var c: CharacterBody3D = carros[k]
			var d: Dictionary = dados[k]
			var p := c.global_position
			if c.morto:
				d.parado = 0.0
				d.p = p
				continue
			if c.piloto._botoes.has("reiniciar"):
				d.reset += 1
				print("reset ", k, " em ", d.p, " -> ", p)
			if c.piloto._encalhes != d.enc:
				d.enc = c.piloto._encalhes
				print("encalhou ", k, " em ", p.snappedf(0.1), " meta ", c.piloto._destino.snappedf(1.0), " salto=", c.piloto._saltando, " frente ", (-c.global_basis.z).snappedf(0.1), " alvo ", c.piloto.alvo.global_position.snappedf(1.0) if c.piloto.alvo else null, " bate ", range(c.get_slide_collision_count()).map(func(q): return c.get_slide_collision(q).get_normal().snappedf(0.1)), " rota ", c.piloto._rota.slice(c.piloto._rota_i, c.piloto._rota_i + 3))
			if "--rastro=%d" % k in OS.get_cmdline_user_args() and i % 20 == 0:
				print("T ", i, " ", p.snappedf(0.1), " f ", (-c.global_basis.z).snappedf(0.1), " v ", snappedf(c.velocity.length(), 0.1), " ", c.piloto._botoes, " re ", snappedf(c.piloto._re, 0.1), " desv ", c.piloto._desvio.snappedf(1.0) if c.piloto._desvio_t > 0.0 else 0, " rota ", c.piloto._rota.slice(c.piloto._rota_i, c.piloto._rota_i + 3))
			var passo := p.distance_to(d.p)
			d.vivo += 1
			if passo < 5.0:
				d.andou += passo
			d.parado = d.parado + 1.0 / 60.0 if passo < 0.03 else 0.0
			if d.parado > d.pior:
				d.pior = d.parado
				d.onde = p
			d.p = p
			d.andar[main.arena.nivel_de(p.y)] += 1
			if p.y < -1.0 or p.y > 24.0 or maxf(absf(p.x), absf(p.z)) > 441.0:
				fora.append(p)
	var total := [0, 0, 0]
	for k in carros.size():
		var d: Dictionary = dados[k]
		for n in 3:
			total[n] += d.andar[n]
		print("bot %d %s: %.1f m/s, parado %.1f s em %s, encalhes %d, resets %d, andares %s" % [k, carros[k].MODELOS[carros[k].modelo].nome, d.andou * 60.0 / maxi(d.vivo, 1), d.pior, d.onde.snappedf(1.0), d.enc, d.reset, d.andar])
	var soma: float = total[0] + total[1] + total[2]
	ver(fora.is_empty(), "ninguem saiu do mapa %s" % [fora.slice(0, 3)])
	ver(dados.all(func(d): return d.andou * 60.0 / maxi(d.vivo, 1) > 8.0), "todos rodam (8 m/s ou mais)")
	ver(dados.map(func(d): return d.reset).reduce(func(a, b): return a + b) <= 1, "quase ninguem precisa voltar para a base")
	ver(total[1] + total[2] > soma * 0.03, "sobem para os andares de cima: %s" % [total.map(func(n): return "%d%%" % roundi(100.0 * n / soma))])
	var m: Array = main.combate.metricas.linhas().filter(func(l): return l.nome != "Você")
	print("abates: ", m.map(func(l): return l.abates))
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
