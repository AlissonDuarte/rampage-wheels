## Partida online fase 1, de ponta a ponta contra o servidor de verdade (padrao: api.rampwheel.online).
## godot --headless --path jogo --script res://testes/rede.gd [-- --url=https://...]   (leva ~50 s: a fila completa com bots)
## Com --local nao usa o servidor: sobe um mini relay (mesmo protocolo do backend) dentro do teste.
## Aparelho A = o jogo real (main.tscn + Rede). Aparelho B = um cliente cru que fala o mesmo protocolo.
extends SceneTree

const Online := preload("res://scripts/online.gd")
const Perfil := preload("res://scripts/perfil.gd")
var falhas := 0

## Imita o /v1/match/ws do backend: welcome, peer_joined/left, repasse de "state" e pong.
class MiniRelay extends Node:
	var srv := TCPServer.new()
	var clientes: Array = []
	var proximo_car := 0
	var seq := 0
	func iniciar(porta: int) -> void:
		srv.listen(porta, "127.0.0.1")
	func _process(_d: float) -> void:
		while srv.is_connection_available():
			var ws := WebSocketPeer.new()
			ws.accept_stream(srv.take_connection())
			clientes.append({"ws": ws, "car": -1})
		for c in clientes.duplicate():
			var ws: WebSocketPeer = c.ws
			ws.poll()
			var st := ws.get_ready_state()
			if st == WebSocketPeer.STATE_OPEN:
				if c.car < 0:
					c.car = proximo_car
					proximo_car += 1
					var peers := []
					for o in clientes:
						if o != c and o.car >= 0:
							peers.append({"car": o.car, "role": "driver", "bot": false})
					_mandar(ws, "welcome", {"car": c.car, "role": "driver", "peers": peers})
					for o in clientes:
						if o != c and o.car >= 0:
							_mandar(o.ws, "peer_joined", {"car": c.car, "role": "driver"})
				while ws.get_available_packet_count() > 0:
					var m = JSON.parse_string(ws.get_packet().get_string_from_utf8())
					if not m is Dictionary:
						continue
					if m.get("type") == "ping":
						_mandar(ws, "pong", m.data)
					elif m.get("type") == "state":
						seq += 1
						for o in clientes:
							if o != c and o.car >= 0:
								_mandar(o.ws, "state", {"car": c.car, "seq": seq, "d": m.data})
			elif st == WebSocketPeer.STATE_CLOSED:
				clientes.erase(c)
				for o in clientes:
					if o.car >= 0 and c.car >= 0:
						_mandar(o.ws, "peer_left", {"car": c.car})
	func _mandar(ws: WebSocketPeer, tipo: String, dados: Dictionary) -> void:
		if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws.send_text(JSON.stringify({"type": tipo, "data": dados}))

func _initialize() -> void:
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	if not ok:
		falhas += 1

func pausa(seg: float) -> void:
	var fim := Time.get_ticks_msec() + seg * 1000.0
	while Time.get_ticks_msec() < fim:
		await process_frame

func esperar(cond: Callable, limite: float) -> bool:
	var fim := Time.get_ticks_msec() + limite * 1000.0
	while Time.get_ticks_msec() < fim and not cond.call():
		await process_frame
	return cond.call()

func _rodar() -> void:
	var url := Online.URL_PADRAO
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--url="):
			url = a.substr(6)
	var local := "--local" in OS.get_cmdline_user_args()
	var oa: Node = Online.new()
	oa.arquivo = "user://rede_teste_a.cfg"
	var ob: Node = Online.new()
	ob.arquivo = "user://rede_teste_b.cfg"
	for o in [oa, ob]:
		root.add_child(o)
	oa.url = url
	ob.url = url
	var car_a := 0
	var car_b := 1
	var id_partida := "teste-local"
	var token_a := "x"
	var token_b := "y"
	if local:
		var relay := MiniRelay.new()
		root.add_child(relay)
		relay.iniciar(18765)
		url = "http://127.0.0.1:18765"
		car_b = 0 # o relay numera por ordem de chegada: B entra primeiro
		car_a = 1
	else:
		for o in [oa, ob]: # precisa de --url com um servidor de teste: cria duas contas nele
			var senha := Crypto.new().generate_random_bytes(12).hex_encode()
			ver(await o.autenticar(true, "teste_" + senha.left(10), senha) == "", "conta de teste criada")
		oa.buscar("solo")
		ob.buscar("solo")
		ver(await esperar(func(): return oa.estado == "pareado" and ob.estado == "pareado", 80.0), "os dois aparelhos pareiam")
		var mesma: bool = str(oa.partida.get("id", "x")) == str(ob.partida.get("id", "y")) and str(oa.partida.get("id", "")) != ""
		ver(mesma, "os dois caem na mesma partida")
		if not mesma:
			_fim([oa, ob])
			return
		id_partida = str(oa.partida.id)
		token_a = oa.token()
		token_b = ob.token()
		for p in oa.partida.participants:
			if str(p.get("user_id", "")) == oa.meu_id:
				car_a = int(p.get("car_index", 0))
			if str(p.get("user_id", "")) == ob.meu_id:
				car_b = int(p.get("car_index", 0))
		ver(car_a != car_b, "cada aparelho tem seu carro (A=%d, B=%d)" % [car_a, car_b])

	# aparelho B: cliente cru
	var ws := WebSocketPeer.new()
	var base := url.replace("https://", "wss://").replace("http://", "ws://")
	ws.connect_to_url("%s/v1/match/ws?match_id=%s&token=%s" % [base, id_partida, token_b])
	var welcome := false
	var vistos_de_a := 0
	var ultimo_a := {}
	var fim_ws := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < fim_ws and not welcome:
		ws.poll()
		while ws.get_available_packet_count() > 0:
			var m = JSON.parse_string(ws.get_packet().get_string_from_utf8())
			if m is Dictionary and m.get("type") == "welcome":
				welcome = true
		await process_frame
	ver(welcome, "B conecta em /v1/match/ws e recebe welcome")

	# aparelho A: o jogo de verdade entra na arena
	Perfil.do_menu = true
	Perfil.online = {"url": url, "match_id": id_partida, "car": car_a, "token": token_a}
	change_scene_to_file("res://main.tscn")
	await pausa(1.0)
	var jogo: Node = current_scene
	var rede: Node = jogo.get_node_or_null("Rede")
	ver(rede != null, "main.tscn cria a Rede na partida online")
	if rede == null:
		_fim([oa, ob])
		return
	ver(await esperar(func(): return rede.estado == "online", 15.0), "A conecta na partida")
	ver(jogo.get_node_or_null("Bots") != null and jogo.combate.inimigos.is_empty(), "sem bots nem alvos de treino na partida online")

	# B anda pela arena por ~3 s mandando 20 estados por segundo
	var minha: Vector3 = jogo.carro.global_position
	var frente: Vector3 = -jogo.carro.global_transform.basis.z
	var direita: Vector3 = jogo.carro.global_transform.basis.x
	var pos := minha + frente * 9.0 + direita * 3.5 + Vector3(0, 0.4, 0)
	var x0 := pos.x
	var rumo := Basis(Vector3.UP, atan2(-frente.x, -frente.z))
	var q := Quaternion(rumo)
	var fotografou := false
	var fim_envio := Time.get_ticks_msec() + 3000
	var proximo := 0
	while Time.get_ticks_msec() < fim_envio:
		ws.poll()
		while ws.get_available_packet_count() > 0:
			var m = JSON.parse_string(ws.get_packet().get_string_from_utf8())
			if m is Dictionary and m.get("type") == "state":
				vistos_de_a += 1
				ultimo_a = m.data
		if Time.get_ticks_msec() >= proximo:
			proximo = Time.get_ticks_msec() + 50
			pos.x += 0.15
			ws.send_text(JSON.stringify({"type": "state", "data": {"p": [pos.x, pos.y, pos.z], "q": [q.x, q.y, q.z, q.w], "v": 3.0, "t": 0.0, "m": 2, "skin": "night_city"}}))
		if "--foto" in OS.get_cmdline_user_args() and not fotografou and Time.get_ticks_msec() > fim_envio - 1800:
			fotografou = true
			await RenderingServer.frame_post_draw
			var pasta := ProjectSettings.globalize_path("res://").path_join("../capturas")
			DirAccess.make_dir_recursive_absolute(pasta)
			root.get_texture().get_image().save_png(pasta.path_join("online_arena.png"))
		await process_frame
	await pausa(0.4)
	ver(rede.enviados > 20, "A manda estados (%d)" % rede.enviados)
	ver(vistos_de_a > 20, "B recebe os estados de A (%d)" % vistos_de_a)
	ver(ultimo_a.get("car", -1) == car_a and ultimo_a.get("d", {}).has("p"), "estado de A chega com o carro e a posicao")
	ver(rede.recebidos > 20, "A recebe os estados de B (%d)" % rede.recebidos)
	ver(rede.remotos.has(car_b), "A mostra o carro de B")
	if rede.remotos.has(car_b):
		var no: Node3D = rede.remotos[car_b].no
		ver(no.skin_rede == "night_city" and no._visual.get_child(0).scene_file_path.ends_with("phantom_night_city.glb"), "relay aplica cena da skin remota")
		ver(no.global_position.distance_to(pos) < 4.0, "o carro de B esta perto de onde B esta (%.1f m)" % no.global_position.distance_to(pos))
		ver(no.global_position.x > x0 + 1.0, "o carro de B se moveu para a frente na tela de A")
	ver(rede.ping_ms >= 0.0 and rede.ping_ms < 2000.0, "A mede o ping (%d ms)" % int(rede.ping_ms))

	# B sai: o carro some
	ws.close()
	ver(await esperar(func(): return not rede.remotos.has(car_b), 8.0), "quando B sai, o carro dele some")
	_fim([oa, ob])

func _fim(os: Array) -> void:
	for n in ["a", "b"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://rede_teste_%s.cfg" % n))
	Perfil.online = {}
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas > 0 else 0)
