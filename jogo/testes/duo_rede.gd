## Duo: motorista e adversario crus + o jogo de verdade como atirador, com queda e reconexao dos dois ocupantes.
extends "res://testes/servidor.gd"

func _testar() -> void:
	var assentos := [{"car": 0, "role": "driver", "token": "tok-m"}, {"car": 0, "role": "gunner", "token": "tok-a"}, {"car": 1, "role": "driver", "token": "tok-1"}]
	if not await _subir(0, {"vazio_s": 2, "assentos": assentos, "bases": [0, 0], "regras": {"alvo_pontos": 2, "duracao_s": 120},
			"participantes": [{"car": 0, "role": "driver"}, {"car": 0, "role": "gunner"}, {"car": 1, "role": "driver"}]}):
		ver(false, "servidor pronto")
		return
	var motorista := conectar("tok-m", PARTIDA, "&modelo=2")
	var rival := conectar("tok-1", PARTIDA, "&modelo=2")
	await esperar(func(): return motorista.snaps > 0 and rival.snaps > 0, 8.0)
	var Perfil := load("res://scripts/perfil.gd")
	Perfil.do_menu = true
	Perfil.online = {"url": "http://127.0.0.1:9", "match_id": PARTIDA, "car": 0, "token": "-",
		"servidor": "ws://127.0.0.1:%d/match/%d" % [porta, porta], "token_servidor": "tok-a"}
	change_scene_to_file("res://main.tscn")
	await process_frame
	await process_frame
	var rede: Node = current_scene.get_node("Rede")
	ver(await esperar(func(): return rede.papel == "gunner" and rede.estado == "online" and rede.estat.snaps > 10, 30.0), "atirador entra com o jogo")
	# queda dos dois ocupantes e volta
	motorista.ws.close()
	rede._ws.close()
	await pausa(0.5)
	motorista = conectar("tok-m")
	ver(await esperar(func(): return motorista.snaps > 0 and rede.estado == "online", 10.0), "motorista e atirador reconectam")
	var antes: int = rede.estat.snaps
	ver(await esperar(func(): return rede.estat.snaps > antes + 20, 5.0), "atirador volta a receber o mundo")
	current_scene.mira.sentar(false) # mira automatica, como no celular
	Input.action_press("atirar")
	ver(await esperar(func(): return rede.acabou, 40.0), "tiro do atirador abate e encerra no alvo")
	Input.action_release("atirar")
	await esperar(func(): return not OS.is_process_running(pid), 12.0)
	var log_txt := FileAccess.get_file_as_string(arq_log)
	var linha := ""
	for l in log_txt.split("\n"):
		if l.begins_with("SERVIDOR_PLACAR"):
			linha = l
	print(linha)
	var placar: Variant = JSON.parse_string(linha.trim_prefix("SERVIDOR_PLACAR "))
	ver(placar is Dictionary and int(placar.linhas[0].car) == 0 and int(placar.linhas[0].saldo) == 2, "placar do duo conta o abate no carro")
	ver(not "SCRIPT ERROR" in log_txt, "servidor sem erro de script")
