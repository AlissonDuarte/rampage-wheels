## Online fase 2 de ponta a ponta: servidor de partida + proxy com atraso e perda + dois jogos de verdade
## (main.tscn com predicao), cada um num processo, dirigindo por um roteiro que bate em pedras e volta a base.
## godot --headless --path jogo --script res://testes/cliente_online.gd [-- --ida_volta=200 --perda=3 --segundos=40]
## Saida: uma linha MEDIDA por jogador e as checagens. (~60 s)
## Capturas: -- --fotos=<pasta> [--tela=1280x720] [--toque]: o jogador 0 abre numa janela (sem foco, fora da tela:
## ponha antes um override.cfg com window/size/no_focus=true) e fotografa os dois carros e o "voltar a base".
## O proxy imita TCP numa rede ruim: cada pedaco atrasa metade da ida e volta; um pedaco "perdido" chega uma ida e
## volta depois (retransmissao) e segura os que vem atras (fila em ordem, como o TCP).
extends SceneTree

const PARTIDA := "teste-fase2"
var falhas := 0

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	falhas += 0 if ok else 1

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.substr(nome.length() + 3)
	return padrao

func _initialize() -> void:
	if _arg("papel", "") == "cliente":
		_cliente.call_deferred()
	else:
		_orquestrar.call_deferred()

# ---------------------------------------------------------------- proxy

class Proxy extends Node:
	var srv := TCPServer.new()
	var destino := 0
	var atraso := 0.0 # s, cada sentido
	var perda := 0.0
	var pares: Array = []
	var perdidos := 0
	var jitter := 0.0 # s: atraso extra sorteado por pedaco
	var pedacos := 0
	var rng := RandomNumberGenerator.new()
	func iniciar(porta: int, para: int) -> void:
		destino = para
		rng.seed = porta
		srv.listen(porta, "127.0.0.1")
	func _process(_d: float) -> void:
		var agora := Time.get_ticks_usec() / 1e6
		while srv.is_connection_available():
			var c := srv.take_connection()
			var s := StreamPeerTCP.new()
			s.connect_to_host("127.0.0.1", destino)
			c.set_no_delay(true)
			s.set_no_delay(true)
			pares.append({"c": c, "s": s, "ida": [], "volta": [], "fim_ida": 0.0, "fim_volta": 0.0})
		for p in pares.duplicate():
			p.c.poll()
			p.s.poll()
			if p.s.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				_ler(p.c, p, "ida", agora)
			_ler(p.s, p, "volta", agora)
			_soltar(p.ida, p.s, agora)
			_soltar(p.volta, p.c, agora)
			var fechou: bool = p.c.get_status() != StreamPeerTCP.STATUS_CONNECTED or p.s.get_status() in [StreamPeerTCP.STATUS_ERROR, StreamPeerTCP.STATUS_NONE]
			if fechou and p.ida.is_empty() and p.volta.is_empty():
				p.c.disconnect_from_host()
				p.s.disconnect_from_host()
				pares.erase(p)
	func _ler(de: StreamPeerTCP, p: Dictionary, lado: String, agora: float) -> void:
		if de.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return
		var n := de.get_available_bytes()
		if n <= 0:
			return
		var r: Array = de.get_partial_data(n)
		if r[0] != OK:
			return
		pedacos += 1
		var quando := agora + atraso + rng.randf() * jitter
		if rng.randf() < perda:
			perdidos += 1
			quando += atraso * 2.0
		quando = maxf(quando, p["fim_" + lado]) # em ordem
		p["fim_" + lado] = quando
		p[lado].append([quando, r[1]])
	func _soltar(fila: Array, para: StreamPeerTCP, agora: float) -> void:
		while not fila.is_empty() and fila[0][0] <= agora and para.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			para.put_data(fila.pop_front()[1])

# ---------------------------------------------------------------- orquestrador

func _orquestrar() -> void:
	Engine.max_fps = 250 # o proxy anda a cada quadro
	var ida_volta := float(_arg("ida_volta", "200")) / 1000.0
	var perda := float(_arg("perda", "3")) / 100.0
	var seg := _arg("segundos", "40")
	var fotos := _arg("fotos", "")
	var porta := 21000 + OS.get_process_id() % 20000
	var pasta := OS.get_user_data_dir()
	var cfg := pasta.path_join("cliente_online_%d.json" % porta)
	var log_srv := pasta.path_join("cliente_online_%d.log" % porta)
	var f := FileAccess.open(cfg, FileAccess.WRITE)
	var bots := []
	for i in int(_arg("bots", "0")):
		bots.append({"car": 2 + i, "role": "driver", "bot": true})
	f.store_string(JSON.stringify({"porta": porta, "match_id": PARTIDA, "vazio_s": 30 if float(_arg("queda", "0")) > 0.0 else 3, "espera_s": 90, "bases": [0, 0] if fotos != "" else [],
		"participantes": bots, "poderes_teste": ["iscas", "granadas"] if not bots.is_empty() else [],
		"assentos": [{"car": 0, "role": "driver", "token": "tok-0"}, {"car": 1, "role": "driver", "token": "tok-1"}]}))
	f.close()
	var exe := OS.get_executable_path()
	var proj := ProjectSettings.globalize_path("res://")
	var srv := OS.create_process(exe, ["--headless", "--path", proj, "--log-file", log_srv, "res://servidor/partida.tscn", "--", "--config=" + cfg])
	var proxy := Proxy.new()
	proxy.atraso = ida_volta * 0.5
	proxy.perda = perda
	proxy.jitter = float(_arg("jitter", "0")) / 1000.0
	var queda := float(_arg("queda", "0")) # s: derruba as conexoes uma vez
	root.add_child(proxy)
	proxy.iniciar(porta + 1, porta)
	print("rede simulada: ida e volta %d ms, perda %.0f%%" % [roundi(ida_volta * 1000.0), perda * 100.0])
	var pids := []
	var saidas := []
	for i in 2:
		var saida := pasta.path_join("cliente_online_%d_%d.json" % [porta, i])
		DirAccess.remove_absolute(saida)
		saidas.append(saida)
		var janela := ["--headless"]
		var extra := []
		if fotos != "":
			extra = ["--fotos=" + fotos]
			if i == 0:
				janela = ["--position", "-4000,-4000", "--resolution", _arg("tela", "1280x720")]
				if "--toque" in OS.get_cmdline_user_args():
					extra.append("--toque")
		pids.append(OS.create_process(exe, janela + ["--path", proj, "--log-file", saida + ".log", "--script", "res://testes/cliente_online.gd", "--",
			"--papel=cliente", "--servidor=ws://127.0.0.1:%d/match/%d" % [porta + 1, porta], "--token=tok-%d" % i, "--car=%d" % i,
			"--bots=" + _arg("bots", "0"), "--segundos=" + seg, "--saida=" + saida, "--modelo=" + _arg("modelo", "0")] + extra))
	var limite := Time.get_ticks_msec() + (float(seg) + 60.0) * 1000.0
	var t_queda := Time.get_ticks_msec() + queda * 1000.0
	while Time.get_ticks_msec() < limite and pids.any(func(p): return OS.is_process_running(p)):
		await process_frame
		if queda > 0.0 and Time.get_ticks_msec() >= t_queda:
			queda = 0.0
			print("QUEDA: derrubando %d conexoes" % proxy.pares.size())
			for par in proxy.pares:
				par.c.disconnect_from_host()
				par.s.disconnect_from_host()
			proxy.pares.clear()
	for p in pids:
		if OS.is_process_running(p):
			OS.kill(p)
	var fim := Time.get_ticks_msec() + (40000 if float(_arg("queda", "0")) > 0.0 else 8000)
	while Time.get_ticks_msec() < fim and OS.is_process_running(srv):
		await process_frame
	if OS.is_process_running(srv):
		OS.kill(srv)
	print("proxy: %d pedacos, %d perdidos (%.1f%%)" % [proxy.pedacos, proxy.perdidos, 100.0 * proxy.perdidos / maxi(proxy.pedacos, 1)])
	if fotos != "":
		DirAccess.remove_absolute(cfg)
		print("log do servidor: ", log_srv)
		print("FIM fotos")
		quit(0)
		return
	var resultados := []
	for i in 2:
		var r: Variant = JSON.parse_string(FileAccess.get_file_as_string(saidas[i]))
		ver(r is Dictionary, "jogador %d terminou e gravou as medidas" % i)
		if not r is Dictionary:
			print(FileAccess.get_file_as_string(saidas[i] + ".log").right(3000))
			continue
		resultados.append(r)
		print("MEDIDA jogador=%d %s" % [i, JSON.stringify(r)])
		ver(r.estado == "online", "jogador %d termina conectado (%s)" % [i, r.estado])
		ver(r.snaps > 20 * float(seg) * (0.6 if _arg("queda", "0") != "0" else 0.8), "jogador %d recebe snapshots (%d)" % [i, r.snaps])
		ver(r.paredes > 0, "jogador %d encostou em obstaculo (%d passos)" % [i, r.paredes])
		ver(r.erro_p95 < 0.5, "jogador %d: erro de predicao p95 %.3f m (medio %.3f, max %.2f)" % [i, r.erro_p95, r.erro_medio, r.erro_max])
		ver(r.teleportes == 0, "jogador %d: nenhum teleporte (%d)" % [i, r.teleportes])
		ver(r.passo_visual_max < 0.25, "jogador %d: a carroceria nunca salta mais que 25 cm num quadro (%.3f m)" % [i, r.passo_visual_max])
		ver(r.voltou_base, "jogador %d: segurar R por 1,5 s leva a base (%.2f m da base)" % [i, r.dist_base])
		ver(r.r_rapido_nao_volta, "jogador %d: toque curto em R nao volta" % i)
		ver(r.remoto_visto and r.remoto_saltos == 0, "jogador %d ve o outro carro, sem saltos (maior passo num quadro %.2f m)" % [i, r.remoto_passo_max])
		ver(not "SCRIPT ERROR" in FileAccess.get_file_as_string(saidas[i] + ".log"), "jogador %d: nenhum erro de script" % i)
	var log_txt := FileAccess.get_file_as_string(log_srv)
	for l in log_txt.split("\n"):
		if l.begins_with("SERVIDOR_FIM"):
			print(l)
	ver(not "SCRIPT ERROR" in log_txt, "nenhum erro no log do servidor")
	for a in [cfg, log_srv] + saidas:
		DirAccess.remove_absolute(a)
	for a in saidas:
		if falhas == 0 and not "--manter_log" in OS.get_cmdline_user_args():
			DirAccess.remove_absolute(a + ".log")
		else:
			print("log do jogador: ", a + ".log")
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas > 0 else 0)

# ---------------------------------------------------------------- jogador

var jogo: Node
var rede: Node
var carro: Node3D
var _paredes := 0
var _remoto_ant := {}
var _remoto_vida := {}
var _remoto_passo_max := 0.0
var _remoto_saltos := 0
var _t_quadro := 0
var _fisica_ant := 0

func _botoes(a := 0.0, f := 0.0, d := 0.0, derrapar := false) -> void:
	for par in [["acelerar", a], ["frear", f], ["direita", maxf(d, 0.0)], ["esquerda", maxf(-d, 0.0)], ["derrapar", 1.0 if derrapar else 0.0]]:
		if par[1] > 0.0:
			Input.action_press(par[0], par[1])
		else:
			Input.action_release(par[0])

func _quadros(seg: float) -> void:
	var fim := Time.get_ticks_msec() + seg * 1000.0
	while Time.get_ticks_msec() < fim:
		await process_frame
		_medir_quadro()

## Salto = o carro remoto andou num quadro 1 m alem do que um carro no maximo (~50 m/s) andaria naquele tempo.
func _medir_quadro() -> void:
	var agora := Time.get_ticks_usec()
	var dt := (agora - _t_quadro) / 1e6 if _t_quadro > 0 else 0.0
	_t_quadro = agora
	# depois de um quadro lento o motor roda varios passos de fisica juntos: vale o tempo simulado
	var passos := Engine.get_physics_frames() - _fisica_ant
	_fisica_ant = Engine.get_physics_frames()
	dt = maxf(dt, passos / 60.0)
	for idx in rede.remotos:
		var no: Node3D = rede.remotos[idx].no
		if not is_instance_valid(no):
			continue
		# renascer, voltar a base ou trocar de lugar e um salto de verdade, nao falha de rede
		var vida := int(rede.remotos[idx].get("saltos_servidor", 0))
		if no.morto or vida != _remoto_vida.get(idx, vida):
			_remoto_ant.erase(idx)
		_remoto_vida[idx] = vida
		if no.morto:
			continue
		if _remoto_ant.has(idx):
			var passo: float = no.global_position.distance_to(_remoto_ant[idx])
			_remoto_passo_max = maxf(_remoto_passo_max, passo)
			if passo > 1.0 + 50.0 * dt:
				_remoto_saltos += 1
		_remoto_ant[idx] = no.global_position

func _foto(nome: String) -> void:
	await RenderingServer.frame_post_draw
	var pasta := _arg("fotos", "")
	DirAccess.make_dir_recursive_absolute(pasta)
	root.get_texture().get_image().save_png(pasta.path_join(nome + ".png"))
	print("FOTO ", pasta.path_join(nome + ".png"))

## Jogador 1 anda um pouco e para a frente do 0; o 0 fotografa os dois, anda, segura R e fotografa a barra.
func _fotos(car: int) -> void:
	var tela := "celular" if "--toque" in OS.get_cmdline_user_args() else "pc"
	if car == 1:
		_botoes(0.5)
		await _quadros(1.2)
		_botoes(0.0, 1.0)
		await _quadros(1.5)
		_botoes()
		await _quadros(14.0)
		quit(0)
		return
	await _quadros(4.0)
	await _foto("online_dois_carros_" + tela)
	_botoes(1.0, 0.0, 0.35)
	await _quadros(2.5)
	_botoes(0.0, 1.0)
	await _quadros(2.0)
	_botoes()
	await _quadros(0.5)
	Input.action_press("reiniciar")
	await _quadros(0.85)
	await _foto("voltar_base_segurando_" + tela)
	await _quadros(1.2)
	Input.action_release("reiniciar")
	var ate := Time.get_ticks_msec() + 3000
	while rede.estat.voltas_base == 0 and Time.get_ticks_msec() < ate:
		await process_frame
	await _quadros(0.3)
	print("TESTE: base a %.1f m, espera %.2f s, voltas %d, seq %d ack %d fps %d servidor %s partida %s" % [carro.global_position.distance_to(carro.partida.origin), carro.espera_base(), rede.estat.voltas_base, rede.seq, rede.ack, Engine.get_frames_per_second(), rede.pose_servidor, carro.partida.origin])
	await _foto("voltar_base_recarga_" + tela)
	Input.action_press("reiniciar")
	await _quadros(0.4)
	await _foto("voltar_base_aguarde_" + tela)
	Input.action_release("reiniciar")
	quit(0)

func _cliente() -> void:
	var car := int(_arg("car", "0"))
	var seg := float(_arg("segundos", "40"))
	var Perfil := load("res://scripts/perfil.gd")
	Perfil.do_menu = true
	Perfil.escolhido = int(_arg("modelo", "0")) if car == 0 else 2 # Buggy e Interceptador
	Perfil.online = {"url": "http://127.0.0.1:9", "match_id": PARTIDA, "car": car, "token": "-",
		"servidor": _arg("servidor", ""), "token_servidor": _arg("token", "")}
	change_scene_to_file("res://main.tscn")
	await process_frame
	await process_frame
	jogo = current_scene
	rede = jogo.get_node("Rede")
	carro = jogo.carro
	physics_frame.connect(func(): _paredes += 1 if carro.is_on_wall() else 0)
	var fim := Time.get_ticks_msec() + 20000
	while rede.estado != "online" and Time.get_ticks_msec() < fim:
		await process_frame
	await _quadros(1.5)
	if _arg("fotos", "") != "":
		await _fotos(car)
		return
	var lado := 1.0 if car == 0 else -1.0
	var t0 := Time.get_ticks_msec()
	# roteiro: reto ate as pedras da montanha, curvas, re, derrapagem
	var roteiro := [[5.0, 1.0, 0.0, 0.0, false], [2.5, 1.0, 0.0, 0.8 * lado, false], [2.0, 0.0, 1.0, 0.0, false],
		[3.0, 1.0, 0.0, -0.7 * lado, false], [1.0, 1.0, 0.0, 1.0 * lado, true], [4.0, 1.0, 0.0, 0.0, false],
		[2.5, 1.0, 0.0, 0.5 * lado, false], [1.5, 0.0, 1.0, 0.0, false]]
	var parte := 0
	while (Time.get_ticks_msec() - t0) / 1000.0 < seg - 14.0:
		var r: Array = roteiro[parte % roteiro.size()]
		_botoes(r[1], r[2], r[3], r[4])
		if _arg("bots", "0") != "0":
			Input.action_press("atirar")
			if parte == 1:
				jogo.carro.usar_poder()
		await _quadros(r[0])
		parte += 1
	Input.action_release("atirar")
	var remoto_passo_max := _remoto_passo_max # a volta a base do outro e um salto de verdade: mede antes
	var remoto_saltos := _remoto_saltos
	# para, toque curto em R (nao pode voltar) e depois R segurado
	_botoes(0.0, 1.0)
	await _quadros(2.5)
	_botoes()
	var antes: Vector3 = carro.global_position
	Input.action_press("reiniciar")
	await _quadros(0.5)
	Input.action_release("reiniciar")
	await _quadros(0.6)
	print("TESTE: toque curto feito, seq=", rede.seq)
	var r_rapido_nao_volta: bool = carro.global_position.distance_to(antes) < 1.0 or carro.global_position.distance_to(carro.partida.origin) > 3.0
	Input.action_press("reiniciar")
	var vb: Node = jogo.find_child("VoltarBase", true, false)
	var motivos := {}
	var fim_r := Time.get_ticks_msec() + 1800
	while Time.get_ticks_msec() < fim_r:
		await process_frame
		_medir_quadro()
		motivos[vb.motivo()] = true
	Input.action_release("reiniciar")
	print("TESTE: motivos ", motivos.keys(), " servidor a ", rede.pose_servidor.distance_to(carro.global_position), " m, no_chao ", carro.is_on_floor(), " pos ", carro.global_position, " servidor ", rede.pose_servidor)
	await _quadros(1.0)
	print("TESTE: R segurado, seq=", rede.seq)
	var dist_base: float = carro.global_position.distance_to(carro.partida.origin)
	# um pouco mais de direcao depois da volta e, no fim, parado
	_botoes(1.0, 0.0, 0.3 * lado)
	await _quadros(3.0)
	_botoes(0.0, 1.0)
	await _quadros(3.0)
	_botoes()
	await _quadros(1.5)
	for g in rede.estat.get("grandes", []):
		print("GRANDE ", g)
	var erros: PackedFloat32Array = rede.estat.erros
	var ordenados := erros.duplicate()
	ordenados.sort()
	var soma := 0.0
	for e in erros:
		soma += e
	var saida := {"snaps": rede.estat.snaps, "enviados": rede.enviados, "seq": rede.seq, "ack": rede.ack,
		"erro_medio": soma / maxi(erros.size(), 1), "erro_p95": ordenados[int(ordenados.size() * 0.95)] if ordenados.size() > 0 else 99.0,
		"erro_max": ordenados[-1] if ordenados.size() > 0 else 99.0, "erros_acima_10cm": ordenados.size() - ordenados.bsearch(0.1),
		"comparacoes": erros.size(), "teleportes": rede.estat.teleportes, "sincronias": rede.estat.sincronias,
		"passo_visual_max": rede.estat.passo_visual_max, "paredes": _paredes, "voltou_base": dist_base < 3.0, "dist_base": dist_base, "r_rapido_nao_volta": r_rapido_nao_volta,
		"remoto_visto": not rede.remotos.is_empty(), "remoto_passo_max": remoto_passo_max, "remoto_saltos": remoto_saltos,
		"ping_ms": rede.ping_ms, "voltas_base": rede.estat.voltas_base, "mundo": rede.mundo.estat, "estado": rede.estado, "inimigos": jogo.combate.inimigos.size(), "erros_script": 0}
	var f := FileAccess.open(_arg("saida", "user://cliente_online.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(saida))
	f.close()
	quit(0)
