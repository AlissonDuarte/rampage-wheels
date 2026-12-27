## Esfera reserva com o servidor mandando: em cima de uma esfera com o Turbo guardado, o servidor so a entrega
## quando o Turbo esta ativo, guarda na reserva, e a sobe quando o efeito acaba. Os dois aparelhos veem o mesmo.
extends "res://testes/servidor.gd"

func _testar() -> void:
	# acha uma esfera baixa, em terreno plano, na arena de verdade
	var arena: Node3D = load("res://scripts/arena.gd").new()
	root.add_child(arena)
	await process_frame
	var onde := Vector3.INF
	for e in arena.esferas_de_poder():
		var p: Vector3 = e.base
		if p.y - arena.altura(p.x, p.z) < 2.6 and absf(arena.altura(p.x + 2.0, p.z) - arena.altura(p.x - 2.0, p.z)) < 0.3:
			onde = p
			break
	arena.queue_free()
	ver(onde != Vector3.INF, "esfera baixa encontrada")
	if not await _subir(2, {"vazio_s": 1, "poderes_teste": ["turbo"], "poses": [[onde.x, onde.z, 0.0], [onde.x + 30.0, onde.z, 0.0]]}):
		ver(false, "servidor pronto")
		print(FileAccess.get_file_as_string(arq_log))
		return
	var a := conectar("tok-0", PARTIDA)
	var b := conectar("tok-1", PARTIDA)
	if not await esperar(func(): return a.snaps > 0 and b.snaps > 0, 8.0):
		ver(false, "snapshots")
		return
	await pausa(1.0)
	ver(a.carro(0).pw[0] == "turbo" and not a.carro(0).pw[1] and a.carro(0).pw[5] == "", "com poder guardado sem usar, o servidor nao entrega outra esfera")
	a.comando = {"l": [[0.0, 0.0, 0.0, 8]]}
	ver(await esperar(func(): return str(a.carro(0).pw[5]) != "" and str(b.carro(0).pw[5]) != "", 3.0), "com o Turbo ativo, a esfera vai para a reserva nos dois aparelhos")
	a.comando = {"l": [[0.0, 0.0, 0.0, 0]]}
	var guardada := str(a.carro(0).pw[5])
	ver(a.carro(0).pw[0] == "turbo" and bool(a.carro(0).pw[1]), "o Turbo segue ativo (reserva: %s)" % guardada)
	# reserva vazia de novo: se a esfera sorteou Turbo, pw[0] ja era "turbo" antes de o efeito acabar
	ver(await esperar(func(): return a.carro(0).pw[0] == guardada and a.carro(0).pw[5] == "" and b.carro(0).pw[0] == guardada and b.carro(0).pw[5] == "", 8.0),
		"acabou o Turbo: a reserva (%s) sobe no servidor" % guardada)
	ver(not a.carro(0).pw[1] and a.carro(0).pw[5] == "", "a que subiu espera o jogador acionar")
	a.ws.close()
	b.ws.close()
	await esperar(func(): return not OS.is_process_running(pid), 6.0)
	ver(not "SCRIPT ERROR" in FileAccess.get_file_as_string(arq_log), "servidor sem erro de script")
