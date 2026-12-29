## Sala de ponta a ponta com dois processos (ENet): o anfitriao demora a carregar e o convidado tem de esperar.
## godot --headless --path jogo --script res://testes/sala_partida_real.gd            (anfitriao)
## godot --headless --path jogo --script res://testes/sala_partida_real.gd -- cliente (outro terminal)
extends SceneTree

const PORTA := 17895

var falhas := 0

func _initialize() -> void:
	_rodar.call_deferred()

func _ate(condicao: Callable, segundos := 40.0) -> bool:
	var prazo := Time.get_ticks_msec() + int(segundos * 1000)
	while not condicao.call():
		if Time.get_ticks_msec() > prazo:
			return false
		await process_frame
	return true

func ver(ok: bool, nome: String) -> void:
	print("%s %s" % ["ok" if ok else "FALHA", nome])
	falhas += 0 if ok else 1

func _rodar() -> void:
	for i in 4:
		await process_frame
	var Perfil: GDScript = load("res://scripts/perfil.gd")
	var p2p: Node = root.get_node("/root/SalaP2P")
	p2p.transporte = "enet"
	p2p.enet_porta = PORTA
	p2p.enet_destino = "127.0.0.1:%d" % PORTA
	var cliente := "cliente" in OS.get_cmdline_user_args()
	var partida := [{}]
	p2p.partida_iniciada.connect(func(p): partida[0] = p)
	if cliente:
		await create_timer(2.0).timeout
		ver(await p2p.entrar_sala_async("AAAAAA", "Visita"), "entrou na sala")
	else:
		await p2p.criar_sala_async({"mode": "solo", "arena": "deserto", "fill_bots": false, "min_cars": 2}, "Dono")
		ver(await _ate(func(): return p2p.sala.get("players", []).size() == 2), "convidado chegou")
		await create_timer(1.0).timeout
		p2p.iniciar_partida_anfitriao()
	ver(await _ate(func(): return not partida[0].is_empty()), "partida iniciada")
	Perfil.online = {"p2p": true, "host": not cliente, "match_id": str(partida[0].id), "car": 1 if cliente else 0,
		"arena": "deserto", "servidor": "", "token_servidor": ""}
	if not cliente:
		await create_timer(5.0).timeout # anfitriao lento para carregar
	change_scene_to_file("res://main.tscn")
	await _ate(func(): return current_scene != null and current_scene.has_node("Rede"))
	var rede: Node = current_scene.get_node("Rede")
	var t0 := Time.get_ticks_msec()
	ver(await _ate(func(): return rede.estado == "online"), "partida liberada")
	var espera := (Time.get_ticks_msec() - t0) / 1000.0
	if cliente:
		ver(espera > 3.0, "convidado esperou o anfitriao carregar (%.1f s)" % espera)
		var inicio: Vector3 = rede.carro.global_position
		for i in 360: # anda com volante analogico
			Input.action_press("acelerar", 0.8)
			Input.action_press("direita", 0.5 + 0.4 * sin(i * 0.1))
			await physics_frame
		var erros: PackedFloat32Array = rede.estat.erros
		var soma := 0.0
		for e in erros:
			soma += e
		ver(rede.carro.global_position.distance_to(inicio) > 3.0, "o carro andou")
		ver(erros.size() > 20 and soma / erros.size() < 0.1, "correcao media %.3f m em %d snapshots" % [soma / maxi(erros.size(), 1), erros.size()])
	else:
		await create_timer(12.0).timeout
	print("FIM_SALA_PARTIDA falhas=%d" % falhas)
	quit(falhas)
