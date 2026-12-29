## Anfitriao edita e expulsa de verdade, com dois processos por ENet.
## godot46 --headless --path jogo --script res://testes/sala_expulsar.gd            (anfitriao)
## godot46 --headless --path jogo --script res://testes/sala_expulsar.gd -- cliente (outro terminal)
extends SceneTree

const PORTA := 17893

func _initialize() -> void:
	_rodar.call_deferred()

func _ate(condicao: Callable, segundos := 30.0) -> bool:
	var prazo := Time.get_ticks_msec() + int(segundos * 1000)
	while not condicao.call():
		if Time.get_ticks_msec() > prazo:
			return false
		await process_frame
	return true

func _rodar() -> void:
	for i in 4:
		await process_frame
	var p2p: Node = root.get_node("/root/SalaP2P")
	p2p.transporte = "enet"
	p2p.enet_porta = PORTA
	p2p.enet_destino = "127.0.0.1:%d" % PORTA
	var falhas := 0
	if "cliente" in OS.get_cmdline_user_args():
		var entrou: bool = await p2p.entrar_sala_async("AAAAAA", "Visita")
		var viu: bool = await _ate(func(): return p2p.sala.get("arena", "") != "" and int(p2p.sala.get("min_cars", 0)) == 4)
		var saiu: bool = await _ate(func(): return not p2p.ativo)
		var ok: bool = entrou and viu and saiu and p2p.erro_ultimo == "Você foi removido da sala."
		print("CLIENTE entrou=%s viu_edicao=%s saiu=%s motivo=%s" % [entrou, viu, saiu, p2p.erro_ultimo])
		falhas = 0 if ok else 1
	else:
		var criou: bool = await p2p.criar_sala_async({"mode": "solo", "arena": "deserto", "fill_bots": true, "min_cars": 3}, "Dono")
		var chegou: bool = await _ate(func(): return p2p.sala.get("players", []).size() == 2)
		p2p.editar({"min_cars": 4})
		await create_timer(1.0).timeout
		var alvo: int = int(p2p.sala.players[1].peer_id) if chegou else 0
		await p2p.expulsar(alvo)
		var ok: bool = criou and chegou and p2p.sala.players.size() == 1
		ok = ok and await _ate(func(): return root.multiplayer.get_peers().is_empty(), 10.0)
		print("ANFITRIAO criou=%s chegou=%s restam=%d" % [criou, chegou, p2p.sala.get("players", []).size()])
		falhas = 0 if ok else 1
		await p2p.sair_sala_async()
	print("FIM_SALA_EXPULSAR falhas=%d" % falhas)
	quit(falhas)
