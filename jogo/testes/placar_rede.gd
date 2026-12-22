## Placar online: o jogo de verdade mostra saldo, tempo, meta e nomes que o servidor de partida manda, nunca a conta local.
extends "res://testes/servidor.gd"

func _testar() -> void:
	var lista := [{"car": 0, "role": "driver", "nome": "Ana"}, {"car": 0, "role": "gunner", "nome": "Beto"}, {"car": 1, "role": "driver"}, {"car": 2, "role": "driver", "bot": true}]
	if not await _subir(2, {"vazio_s": 2, "bases": [0, 0], "regras": {"alvo_pontos": 9, "pontos_abate": 3, "pontos_morte": 1, "duracao_s": 300}, "participantes": lista}):
		ver(false, "servidor pronto")
		return
	var rival := conectar("tok-1", PARTIDA, "&modelo=2")
	await esperar(func(): return rival.snaps > 0, 8.0)
	var Perfil := load("res://scripts/perfil.gd")
	Perfil.do_menu = true
	Perfil.escolhido = 2
	Perfil.online = {"url": "http://127.0.0.1:9", "match_id": PARTIDA, "car": 0, "token": "-",
		"servidor": "ws://127.0.0.1:%d/match/%d" % [porta, porta], "token_servidor": "tok-0"}
	change_scene_to_file("res://main.tscn")
	await process_frame
	await process_frame
	var rede: Node = current_scene.get_node("Rede")
	var p: Control = current_scene.find_child("Placar", true, false)
	ver(await esperar(func(): return rede.estado == "online" and p.linhas.size() == 3 and p.resta > 0.0, 30.0), "placar chega do servidor")
	ver(p.alvo == 9 and p.resta < 300.0 and p.resta > 240.0, "meta e tempo do servidor (%d, %.1f s)" % [p.alvo, p.resta])
	var minha: Dictionary = p.linhas.filter(func(l): return l.eu)[0]
	ver(minha.nomes == ["Ana", "Beto"], "os dois nomes do duo")
	ver(p.linhas.any(func(l): return l.nomes == ["Jogador 2"]) and p.linhas.any(func(l): return l.nomes == ["Bot 3"]), "sem nome do backend: Jogador 2 e Bot 3")
	current_scene.mira.sentar(false)
	Input.action_press("atirar")
	ver(await esperar(func(): return p.saldo == 3 or p.linhas.any(func(l): return l.eu and l.kills > 0), 40.0), "abate no servidor sobe o anel (saldo %d, com o peso do servidor)" % p.saldo)
	Input.action_release("atirar")
	ver(p.linhas.all(func(l): return l.saldo == 3 * l.kills - l.deaths), "saldo de cada linha segue as regras do servidor")
	ver(range(1, p.linhas.size()).all(func(i): return p.linhas[i].saldo <= p.linhas[i - 1].saldo), "ordem do servidor")
	# servidor antigo: snapshot sem "jogo" nem "pos"
	rede.set_physics_process(false)
	rede.tempo_resta = -1.0
	rede.gente = []
	rede.placar = [{"car": 0, "kills": 1, "deaths": 1, "saldo": 1}, {"car": 1, "kills": 2, "deaths": 1, "saldo": 3}]
	p.ler()
	ver(p.saldo == 1 and p.relogio() == "" and not p.linhas[0].eu and p.linhas[0].pos == 1 and p.linhas[1].nomes == ["Você"], "servidor antigo: saldo sem relogio, em ordem")
