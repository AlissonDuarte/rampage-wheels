## Carga de uma partida cheia: 5 duplas (10 clientes), dirigindo, atirando e usando poderes.
## Mede passo do servidor, CPU e memoria do processo (Windows) e bytes recebidos por cliente.
## godot --headless --path jogo --script res://testes/carga.gd [-- --segundos=60]
## Com --arena=neo_shangai --carros=10 --pessoas=4: 4 motoristas de verdade e o resto bots, naquela arena.
extends "res://testes/servidor.gd"

func _processo() -> Array: # [s de CPU, MB residentes]
	var saida := []
	OS.execute("powershell", ["-NoProfile", "-Command", "$p=Get-Process -Id %d; '{0};{1}' -f [int]($p.TotalProcessorTime.TotalMilliseconds), [int]($p.WorkingSet64/1MB)" % pid], saida)
	var v: PackedStringArray = str(saida[0]).strip_edges().split(";")
	return [float(v[0]) / 1000.0, float(v[1])] if v.size() == 2 else [0.0, 0.0]

func _testar() -> void:
	var seg := float(_arg("segundos", "60"))
	var assentos := []
	var participantes := []
	for car in 5:
		for papel in ["driver", "gunner"]:
			assentos.append({"car": car, "role": papel, "token": "t-%d-%s" % [car, papel]})
			participantes.append({"car": car, "role": papel, "bot": false})
	var arena := _arg("arena", "")
	if arena != "":
		assentos.clear()
		participantes.clear()
		for car in int(_arg("carros", "10")):
			var gente := car < int(_arg("pessoas", "4"))
			participantes.append({"car": car, "role": "driver", "bot": not gente})
			if gente:
				assentos.append({"car": car, "role": "driver", "token": "t-%d" % car})
	var poderes := ["granadas", "iscas", "escudo", "sobrecarga", "em_chamas"]
	if not await _subir(0, {"vazio_s": 2, "arena": arena, "assentos": assentos, "participantes": participantes, "poderes_teste": poderes,
			"regras": {"alvo_pontos": 1000, "duracao_s": 900}}):
		ver(false, "servidor pronto")
		return
	var lista: Array = []
	for a in assentos:
		lista.append(conectar(a.token, PARTIDA, "&modelo=%d" % (int(a.car) % 5)))
	ver(await esperar(func(): return lista.all(func(c): return c.snaps > 0), 10.0), "%d clientes conectados" % lista.size())
	var t0 := Time.get_ticks_msec()
	var p0 := _processo()
	var b0: int = lista[0].bytes
	var rodada := 0
	while (Time.get_ticks_msec() - t0) / 1000.0 < seg:
		for i in lista.size():
			var bit := 8 if rodada % 5 == 0 else 0
			var giro := 0.4 if (rodada / 3 + i) % 2 == 0 else -0.4
			lista[i].comando = {"l": [[1.0 if i % 2 == 0 or arena != "" else 0.0, 0.0, giro if i % 2 == 0 or arena != "" else 0.0, bit]], "tiro": i % 2 == 1}
		rodada += 1
		await pausa(1.0)
	var dur := (Time.get_ticks_msec() - t0) / 1000.0
	var p1 := _processo()
	var banda: float = (lista[0].bytes - b0) / dur / 1024.0
	print("MEDIDA segundos=%d cpu_de_um_nucleo=%.2f memoria_mb=%d kb_s_por_cliente=%.1f" % [roundi(dur), (p1[0] - p0[0]) / dur, p1[1], banda])
	ver(lista.all(func(c): return c.ws.get_ready_state() == WebSocketPeer.STATE_OPEN), "todos continuam conectados")
	for c in lista:
		c.ws.close()
	await esperar(func(): return not OS.is_process_running(pid), 8.0)
	var log_txt := FileAccess.get_file_as_string(arq_log)
	ver(not "SCRIPT ERROR" in log_txt, "servidor sem erro de script")
	for l in log_txt.split("\n"):
		if l.begins_with("SERVIDOR_FIM") or "SCRIPT ERROR" in l:
			print(l)
