## Partidas so de bots, mais rapidas que o relogio. Nao mexe na janela.
## godot --headless --fixed-fps 60 --path jogo --script res://testes/bots.gd -- --minutos=4 --modo=misto
extends SceneTree

var falhas := 0

func _initialize() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	_rodar.call_deferred(main)

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func _rodar(main: Node3D) -> void:
	for i in 5:
		await physics_frame
	var minutos := 3.0
	var modo := "misto"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--minutos="):
			minutos = float(a.get_slice("=", 1))
		elif a.begins_with("--modo="):
			modo = a.get_slice("=", 1)
	# o jogador fica fora: so os bots disputam
	main.mira.sentar(false)
	main.carro.morto = true
	main.carro.renasce = 1e9
	main.carro.global_position = Vector3(0, -15, 0)
	var bots: Node = main.get_node("Bots")
	bots.mudar(modo)
	ver(main.combate.inimigos.size() == bots.quantos, "%d bots na arena" % bots.quantos)
	var ferido: Node3D = main.combate.inimigos[0]
	ferido.vida = ferido.vida_max * 0.25
	await process_frame
	await process_frame
	var etiqueta: Node3D = ferido.get_node_or_null("Etiqueta")
	ver(etiqueta != null and etiqueta.texto.begins_with("Bot 1"), "nome sobre o bot")
	ver(etiqueta != null and absf(etiqueta.fracao - ferido.vida / ferido.vida_max) < 0.05, "barra acompanha a vida")
	ferido.vida = ferido.vida_max
	for i in int(minutos * 3600.0):
		await physics_frame
	var m: Node = main.combate.metricas
	print(m.tabela())
	var lista: Array = m.linhas().filter(func(d): return d.nome != "Você")
	ver(lista.size() == bots.quantos, "metricas de cada bot")
	ver(lista.all(func(d): return d.distancia > minutos * 250.0), "todos rodam pela arena")
	ver(lista.all(func(d): return d.disparos > 0), "todos atiram")
	ver(lista.any(func(d): return d.abates > 0), "houve abate")
	var caminho: String = m.salvar()
	ver(caminho != "" and FileAccess.file_exists(caminho), "metricas salvas em " + caminho)
	bots.mudar("treino")
	for i in 5:
		await physics_frame
	ver(main.combate.inimigos.size() == 5, "volta aos alvos de treino")
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
