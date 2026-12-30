## Transporte ENet (UDP) no servidor de partida + fallback automatico para WebSocket.
## godot --headless --path jogo --script res://testes/udp_fallback.gd
extends "res://testes/servidor.gd"

class ClienteUDP:
	var en := ENetConnection.new()
	var peer: ENetPacketPeer = null
	var welcome := {}
	var snap := {}
	var snaps := 0
	var eventos: Array = []
	var close_code := -1
	var desconectou := false
	var _hello: Dictionary
	func _init(porta: int, token: String, partida: String) -> void:
		en.create_host(1, 2, 0, 0)
		peer = en.connect_to_host("127.0.0.1", porta, 2, 0)
		_hello = {"type": "hello", "data": {"match_id": partida, "token": token, "modelo": 1, "skin": "padrao", "z": 1}}
	func poll() -> void:
		while true:
			var ev := en.service(0)
			var t: int = int(ev[0])
			if t == ENetConnection.EVENT_NONE or t == ENetConnection.EVENT_ERROR:
				break
			if t == ENetConnection.EVENT_CONNECT:
				peer = ev[1]
				var b := PackedByteArray([0])
				b.append_array(JSON.stringify(_hello).to_utf8_buffer())
				peer.send(0, b, ENetPacketPeer.FLAG_RELIABLE)
				en.flush()
			elif t == ENetConnection.EVENT_RECEIVE:
				var p: ENetPacketPeer = ev[1]
				var pkt := p.get_packet()
				if pkt.size() >= 2:
					var corpo := pkt.slice(1)
					if pkt[0] == 1:
						corpo = corpo.decompress_dynamic(1 << 20, FileAccess.COMPRESSION_DEFLATE)
					var m: Variant = JSON.parse_string(corpo.get_string_from_utf8())
					if m is Dictionary:
						match str(m.get("type", "")):
							"welcome": welcome = m.data
							"snap":
								snap = m.data
								snaps += 1
							"ev":
								eventos.append_array(m.data.get("eventos", []))
							_: eventos.append(m)
			elif t == ENetConnection.EVENT_DISCONNECT:
				close_code = int(ev[2])
				desconectou = true
	func fechar() -> void:
		if peer != null and peer.get_state() != ENetPacketPeer.STATE_DISCONNECTED:
			peer.peer_disconnect_later(0)
			en.flush()
		en.destroy()

func _testar() -> void:
	if not await _subir(2, {"vazio_s": 3, "bases": [0, 0]}):
		ver(false, "servidor sobe com TCP e UDP")
		return
	ver('"udp_porta":%d' % porta in FileAccess.get_file_as_string(arq_log), "SERVIDOR_PRONTO informa udp_porta")

	# 1. Rejeicao por token / partida errada em UDP (codigos 4401 e 4404)
	var ruim := ClienteUDP.new(porta, "errado", PARTIDA)
	var outra := ClienteUDP.new(porta, "tok-0", "outra-partida")
	clientes.append(ruim)
	clientes.append(outra)
	await esperar(func(): return ruim.desconectou and outra.desconectou, 5.0)
	ver(ruim.close_code == 4401 and ruim.snaps == 0, "UDP token errado: fecha com 4401 (%d)" % ruim.close_code)
	ver(outra.close_code == 4404 and outra.snaps == 0, "UDP partida errada: fecha com 4404 (%d)" % outra.close_code)
	ruim.fechar()
	outra.fechar()
	clientes.clear()

	# 2. Cliente real (main.tscn) conecta em UDP e joga contra rival em WebSocket
	var rival_ws := conectar("tok-1", PARTIDA, "&modelo=2")
	ver(await esperar(func(): return rival_ws.snaps > 0, 8.0), "rival conecta via WebSocket")

	var Perfil := load("res://scripts/perfil.gd")
	Perfil.do_menu = true
	Perfil.escolhido = 2 # Interceptador (metralha): confere giro da torre e boca do tiro em movimento
	Perfil.online = {"url": "http://127.0.0.1:9", "match_id": PARTIDA, "car": 0, "token": "-",
		"servidor": "ws://127.0.0.1:%d/match/%d?udp=127.0.0.1:%d" % [porta, porta, porta], "token_servidor": "tok-0"}
	change_scene_to_file("res://main.tscn")
	await process_frame
	await process_frame
	var rede: Node = current_scene.get_node("Rede")
	ver(await esperar(func(): return rede.estado == "online" and rede.estat.snaps >= 10, 12.0), "cliente real conecta em UDP e recebe snapshots")
	ver(rede.transporte == "udp", "transporte ativo e UDP (%s)" % rede.transporte)
	ver("UDP" in rede._rotulo.text, "HUD indica UDP (%s)" % rede._rotulo.text)
	ver(rede.remotos.has(1), "cliente UDP enxerga rival em WebSocket")

	# Dirige em UDP, gira a mira de lado e atira em movimento: torre acompanha e o clarao nasce na boca visivel
	var p0: Vector3 = rival_ws.pos(0)
	var ack0: int = rede.ack
	var carro: Node3D = rede.carro
	var mira: Node = current_scene.mira
	mira.sentar(true)
	mira.yaw = carro.global_rotation.y + PI * 0.5
	Input.action_press("acelerar")
	Input.action_press("atirar")
	var vfx: Node3D = current_scene.combate.vfx
	var pior_desvio := 0.0
	var tiros_medidos := 0
	var t_ate := Time.get_ticks_msec() + 5000
	var ultimo_rastro: int = vfx._i_rastro
	while Time.get_ticks_msec() < t_ate and not (rede.ack > ack0 + 60 and rede.ping_ms >= 0.0 and tiros_medidos >= 3):
		await physics_frame
		rival_ws.poll()
		if vfx._i_rastro != ultimo_rastro:
			var idx: int = (vfx._i_rastro - 1 + vfx.N_RASTROS) % vfx.N_RASTROS
			var origem: Vector3 = vfx._r_de[idx]
			var boca_agora: Vector3 = carro.boca_rede(0).boca
			pior_desvio = maxf(pior_desvio, origem.distance_to(boca_agora))
			tiros_medidos += 1
			ultimo_rastro = vfx._i_rastro
	Input.action_release("atirar")
	Input.action_release("acelerar")
	ver(rede.ack > ack0 + 60, "ack sobe com comandos UDP (%d -> %d)" % [ack0, rede.ack])
	ver(rede.ping_ms >= 0.0, "ping medido em UDP (%.0f ms)" % rede.ping_ms)
	ver(rival_ws.pos(0).distance_to(p0) > 2.0, "rival WS ve carro UDP andar (%.1f m)" % rival_ws.pos(0).distance_to(p0))
	ver(absf(carro._torre.rotation.y) > 0.3, "torre gira localmente na mira manual em UDP (%.2f rad)" % carro._torre.rotation.y)
	ver(tiros_medidos >= 3 and pior_desvio < 1.5, "tiros em movimento nascem na boca visivel do carro (tiros=%d, max_desvio=%.2f m)" % [tiros_medidos, pior_desvio])

	# 3. Substituicao cruzada: segunda conexao WS com mesmo token derruba UDP com 4409
	var dup_ws := conectar("tok-0", PARTIDA)
	ver(await esperar(func(): return dup_ws.snaps > 0 and rede.estado == "caiu", 6.0), "WS com mesmo token substitui UDP (4409)")
	ver(rede._tentativa == rede.TENTATIVAS, "codigo 4409 nao entra em loop de fallback")
	dup_ws.ws.close()

	# 4. Fallback automatico UDP -> WebSocket (porta UDP fechada / inalcancavel)
	var porta_fechada := 1
	Perfil.online = {"url": "http://127.0.0.1:9", "match_id": PARTIDA, "car": 0, "token": "-",
		"servidor": "ws://127.0.0.1:%d/match/%d?udp=127.0.0.1:%d" % [porta, porta, porta_fechada], "token_servidor": "tok-0"}
	change_scene_to_file("res://main.tscn")
	await process_frame
	await process_frame
	rede = current_scene.get_node("Rede")
	ver(rede.transporte == "udp", "tenta UDP primeiro antes do fallback (%s)" % rede.transporte)
	ver(await esperar(func(): return rede.estado == "online" and rede.estat.snaps >= 10, 10.0), "cai automaticamente para WebSocket e fica online")
	ver(rede.transporte == "ws", "apos fallback, transporte ativo e WS (%s)" % rede.transporte)
	ver("WS" in rede._rotulo.text, "HUD indica WS apos fallback (%s)" % rede._rotulo.text)
	ver(rede.remotos.has(1), "cliente em fallback WS enxerga rival")

	# 5. Encerramento limpo
	change_scene_to_file("res://menu.tscn")
	await process_frame
	rival_ws.ws.close()
	ver(await esperar(func(): return not OS.is_process_running(pid), 10.0), "servidor encerra sozinho quando todos saem")
	var log_txt := FileAccess.get_file_as_string(arq_log)
	ver(not "SCRIPT ERROR" in log_txt and not "ERROR:" in log_txt, "nenhum erro no log do servidor")
	if falhas > 0:
		print(log_txt)
