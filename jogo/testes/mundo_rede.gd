## Etapa 2: bots, poderes e minas sao do servidor e chegam iguais aos aparelhos.
extends "res://testes/servidor.gd"

func _tanuki() -> int:
	var Carro := load("res://scripts/carro.gd")
	for i in Carro.MODELOS.size():
		if Carro.MODELOS[i].arma == "mina":
			return i
	return 0

func _eventos(c: Cliente, tipo: String) -> Array:
	return c.todos.filter(func(e): return e.tipo == tipo)

func _testar() -> void:
	if not await _subir(2, {"vazio_s": 1, "poderes_teste": ["escudo", "iscas"],
			"participantes": [{"car": 0, "role": "driver", "bot": false}, {"car": 1, "role": "driver", "bot": false},
				{"car": 2, "role": "driver", "bot": true}, {"car": 3, "role": "driver", "bot": true}]}):
		ver(false, "servidor pronto")
		print(FileAccess.get_file_as_string(arq_log))
		return
	var a := conectar("tok-0", PARTIDA, "&modelo=%d" % _tanuki())
	var b := conectar("tok-1", PARTIDA, "&modelo=2")
	if not await esperar(func(): return a.snaps > 0 and b.snaps > 0, 8.0):
		ver(false, "snapshots")
		print(FileAccess.get_file_as_string(arq_log))
		return
	ver(a.snap.carros.size() == 4 and a.carro(2).bot and a.carro(3).bot and not a.carro(0).bot, "dois bots simulados no servidor aparecem no snapshot")
	ver(a.carro(0).pw[0] == "escudo" and b.carro(0).pw[0] == "escudo" and b.carro(1).pw[0] == "iscas", "os dois veem o mesmo poder guardado")
	var p2 := a.pos(2)
	var p3 := a.pos(3)
	# aciona pelo bit 8
	a.comando = {"l": [[0.0, 0.0, 0.0, 8]]}
	b.comando = {"l": [[0.0, 0.0, 0.0, 8]]}
	ver(await esperar(func(): return bool(b.carro(0).pw[1]) and float(b.carro(0).es) > 0.0, 4.0), "botao de poder liga o escudo no servidor")
	ver(await esperar(func(): return not (b.snap.get("iscas", []) as Array).is_empty() and not (a.snap.get("iscas", []) as Array).is_empty(), 4.0), "iscas chegam aos dois")
	b.comando = {}
	ver((a.carro(0).pw as Array).size() == 6 and str(a.carro(0).pw[5]) == "", "snapshot leva a reserva (vazia)")
	# Tanuki lanca mina grudenta: dono e outro jogador recebem a mina com dono e estado sincronizados
	a.comando = {"tiro": true, "l": [[0.0, 0.0, 0.0, 0]]}
	ver(await esperar(func(): return not (a.snap.get("minas", []) as Array).is_empty(), 4.0), "dono recebe a propria mina")
	a.comando = {}
	ver(await esperar(func(): return (b.snap.get("minas", []) as Array).any(func(m): return int(m[1]) == 0 and m.size() > 10 and str(m[10]) == "plantada"), 4.0), "outro jogador recebe mina plantada com dono=0 e estado=plantada")
	var ArmasTk := load("res://scripts/armas_tanuki.gd")
	var m_snap: Array = (b.snap.get("minas", []) as Array).filter(func(m): return int(m[1]) == 0)[0]
	var dono_fake := Node3D.new()
	var outro_fake := Node3D.new()
	ver(is_equal_approx(ArmasTk.transparencia_para({"dono": dono_fake, "estado": str(m_snap[10])}, dono_fake), 0.0), "rede: dono ve mina plantada opaca (0.0)")
	ver(is_equal_approx(ArmasTk.transparencia_para({"dono": dono_fake, "estado": str(m_snap[10])}, outro_fake), 0.5), "rede: outro jogador ve mina plantada a 50% (0.5)")
	dono_fake.free()
	outro_fake.free()
	ver(await esperar(func(): return a.pos(2).distance_to(p2) > 3.0 and a.pos(3).distance_to(p3) > 3.0, 8.0), "bots dirigem sozinhos")
	await pausa(6.0)
	ver(a.pos(2).distance_to(b.pos(2)) < 3.0, "mesma posicao do bot nos dois aparelhos")
	var ev_poder := _eventos(a, "poder")
	ver(not ev_poder.is_empty() and str(ev_poder[0].get("poder", "")) in ["escudo", "iscas"], "uso de poder vira evento com nome do poder (%s)" % str(ev_poder[0] if not ev_poder.is_empty() else {}))
	print("eventos vistos: ", a.todos.reduce(func(acc, e): acc[e.tipo] = acc.get(e.tipo, 0) + 1; return acc, {}))
	a.ws.close()
	b.ws.close()
	await esperar(func(): return not OS.is_process_running(pid), 6.0)
	var log_txt := FileAccess.get_file_as_string(arq_log)
	ver(not "SCRIPT ERROR" in log_txt, "servidor sem erro de script")
	if falhas:
		print(log_txt)
	else:
		for l in log_txt.split("\n"):
			if l.begins_with("SERVIDOR_FIM"):
				print(l)
