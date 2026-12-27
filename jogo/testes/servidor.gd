## Servidor de partida (fase 2) de ponta a ponta: sobe o processo, conecta clientes crus e dirige pela rede.
## godot --headless --path jogo --script res://testes/servidor.gd                     (~25 s)
## godot --headless --path jogo --script res://testes/servidor.gd -- --batida             (~20 s)
## godot --headless --path jogo --script res://testes/servidor.gd -- --cpu --carros=2 [--segundos=30]   (mede CPU e banda)
extends SceneTree

const PARTIDA := "teste-fase2"
var falhas := 0
var porta := 0
var pid := -1
var arq_cfg := ""
var arq_log := ""

class Cliente:
	var ws := WebSocketPeer.new()
	var welcome := {}
	var snap := {}
	var snaps := 0
	var eventos: Array = []
	var todos: Array = [] # eventos de jogo de todos os snapshots
	var seq := 0
	var bytes := 0
	var pong := false
	var acks_fora := 0 # ack que voltou para tras ou passou do que foi enviado
	var _prox := 0
	var comando := {} # mandado a 20 Hz enquanto nao estiver vazio
	func _init(porta: int, token: String, partida: String, extra := "") -> void:
		ws.connect_to_url("ws://127.0.0.1:%d/match/%d?match_id=%s&token=%s%s" % [porta, porta, partida, token, extra])
	func poll() -> void:
		ws.poll()
		while ws.get_available_packet_count() > 0:
			var pacote := ws.get_packet()
			bytes += pacote.size()
			if not ws.was_string_packet(): # snapshot comprimido (conectou com z=1)
				pacote = pacote.decompress_dynamic(-1, FileAccess.COMPRESSION_DEFLATE)
			var m: Dictionary = JSON.parse_string(pacote.get_string_from_utf8())
			match m.type:
				"welcome": welcome = m.data
				"pong": pong = true
				"snap":
					if not snap.is_empty() and m.data.ack < snap.ack or m.data.ack > seq:
						acks_fora += 1
					snap = m.data
					todos.append_array(snap.get("eventos", []))
					snaps += 1
				_: eventos.append(m)
		if not comando.is_empty() and ws.get_ready_state() == WebSocketPeer.STATE_OPEN and Time.get_ticks_msec() >= _prox:
			_prox = maxi(_prox + 50, Time.get_ticks_msec() - 50)
			seq += 1
			var d := comando.duplicate()
			d["seq"] = seq
			ws.send_text(JSON.stringify({"type": "input", "data": d}))
	func carro(i: int) -> Dictionary:
		for c in snap.get("carros", []):
			if int(c.car) == i:
				return c
		return {}
	func pos(i: int) -> Vector3:
		var c := carro(i)
		return Vector3(c.p[0], c.p[1], c.p[2]) if c else Vector3.INF
	func rumo(i: int) -> Vector3:
		var q: Array = carro(i).q
		return -Basis(Quaternion(q[0], q[1], q[2], q[3]).normalized()).z

var clientes: Array = []

func _initialize() -> void:
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print("ok    " if ok else "FALHA ", texto)
	falhas += 0 if ok else 1

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.get_slice("=", 1)
	return padrao

func pausa(seg: float) -> void:
	await esperar(func(): return false, seg)

func esperar(cond: Callable, limite: float) -> bool:
	var fim := Time.get_ticks_msec() + limite * 1000.0
	while Time.get_ticks_msec() < fim:
		for c in clientes:
			c.poll()
		if cond.call():
			return true
		await process_frame
	return cond.call()

func conectar(token: String, partida := PARTIDA, extra := "") -> Cliente:
	var c := Cliente.new(porta, token, partida, extra)
	clientes.append(c)
	return c

func _subir(quantos: int, extras: Dictionary) -> bool:
	var assentos := []
	for i in quantos:
		assentos.append({"car": i, "role": "driver", "token": "tok-%d" % i})
	var cfg := {"porta": porta, "match_id": PARTIDA, "assentos": assentos}
	cfg.merge(extras, true)
	var f := FileAccess.open(arq_cfg, FileAccess.WRITE)
	f.store_string(JSON.stringify(cfg))
	f.close()
	pid = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", arq_log, "res://servidor/partida.tscn", "--", "--config=" + arq_cfg])
	return await esperar(func(): return "SERVIDOR_PRONTO" in FileAccess.get_file_as_string(arq_log), 40.0)

func _rodar() -> void:
	Engine.max_fps = 120
	porta = 20000 + OS.get_process_id() % 20000 # cada teste em paralelo usa a sua
	var pasta := OS.get_user_data_dir()
	arq_cfg = pasta.path_join("servidor_teste_%d.json" % porta)
	arq_log = pasta.path_join("servidor_teste_%d.log" % porta)
	if "--cpu" in OS.get_cmdline_user_args():
		await _medir()
	elif "--batida" in OS.get_cmdline_user_args():
		await _batida()
	else:
		await _testar()
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
	for a in [arq_cfg, arq_log]:
		DirAccess.remove_absolute(a)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas > 0 else 0)

func _testar() -> void:
	var t0 := Time.get_ticks_msec()
	var pronto := await _subir(2, {"vazio_s": 2})
	ver(pronto, "servidor sobe e avisa SERVIDOR_PRONTO (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if not pronto:
		print(FileAccess.get_file_as_string(arq_log))
		return
	var ruim := conectar("errado")
	var outra := conectar("tok-0", "outra-partida")
	await esperar(func(): return ruim.ws.get_ready_state() == 3 and outra.ws.get_ready_state() == 3, 5.0)
	ver(ruim.ws.get_close_code() == 4401 and ruim.snaps == 0, "token errado: fecha com 4401 (%d)" % ruim.ws.get_close_code())
	ver(outra.ws.get_close_code() == 4404 and outra.snaps == 0, "partida errada: fecha com 4404 (%d)" % outra.ws.get_close_code())

	var a := conectar("tok-0", PARTIDA, "&skin=desconhecida")
	await esperar(func(): return not a.welcome.is_empty(), 5.0)
	var b := conectar("tok-1", PARTIDA, "&modelo=2&skin=night_city")
	ver(await esperar(func(): return a.snaps > 0 and b.snaps > 0, 5.0), "dois clientes conectam e recebem snapshots")
	ver(int(a.welcome.get("car", -1)) == 0 and int(b.welcome.get("car", -1)) == 1, "cada token leva ao seu carro")
	ver(a.eventos.any(func(e): return e.type == "peer_joined" and int(e.data.car) == 1), "A fica sabendo que B entrou")
	await pausa(1.0) # os carros assentam no chao
	ver(int(b.carro(1).m) == 2 and int(a.carro(0).m) == 0, "modelo pedido na conexao aparece no snapshot")

	ver(b.carro(1).get("skin") == "night_city" and a.carro(0).get("skin") == "padrao", "skin do handshake no snapshot e desconhecida no padrao")
	# A acelera por 3 s, B nao toca em nada
	var pa := a.pos(0)
	var pb := a.pos(1)
	var frente := a.rumo(0)
	var n0 := a.snaps
	var t1 := Time.get_ticks_msec()
	a.comando = {"a": 1.0, "f": 0.0, "d": 0.0, "derrapar": false, "nitro": false}
	b.comando = {"a": 0.0, "f": 0.0, "d": 0.0, "derrapar": false, "nitro": false}
	await pausa(3.0)
	var hz := (a.snaps - n0) * 1000.0 / (Time.get_ticks_msec() - t1)
	ver(hz > 18.0 and hz < 22.0, "snapshots a ~20 Hz (%.1f)" % hz)
	var andou := (a.pos(0) - pa).dot(frente)
	ver(andou > 10.0 and a.carro(0).v > 5.0, "o carro de A avanca (%.1f m, %.1f m/s)" % [andou, a.carro(0).v])
	ver(b.pos(0).distance_to(pa) > 10.0, "B ve o carro de A avancar")
	ver(a.pos(1).distance_to(pb) < 0.3, "o carro de B fica parado (%.2f m)" % a.pos(1).distance_to(pb))
	ver(a.seq > 50 and a.seq - int(a.snap.ack) <= 3, "ack acompanha o seq (seq=%d ack=%d)" % [a.seq, a.snap.ack])
	ver(a.acks_fora == 0 and b.acks_fora == 0, "ack nunca volta nem passa do enviado")

	# volante: d positivo vira para a direita
	var antes := a.rumo(0)
	a.comando.d = 1.0
	await pausa(0.6)
	ver(antes.cross(a.rumo(0)).y < -0.1, "d=1 vira para a direita")
	a.comando.d = 0.0

	# mensagens ruins nao derrubam nem mexem no carro
	for lixo in ["nao e json", "[]", "{}", '{"type":"input"}', '{"type":"input","data":[1]}', '{"type":"input","data":{"seq":"x","a":[1]}}',
			'{"type":"input","data":{"seq":999999,"a":1e999}}', '{"type":"ping"}', '{"type":5,"data":null}', "x".repeat(2000)]:
		b.ws.send_text(lixo)
	b.ws.send(PackedByteArray([1, 2, 3]))
	b.ws.send_text('{"type":"input","data":{"seq":0,"a":1}}') # seq velho
	b.ws.send_text('{"type":"ping","data":{"t":123}}')
	await pausa(0.6)
	ver(b.pong and b.ws.get_ready_state() == 1 and b.acks_fora == 0, "mensagens invalidas sao ignoradas e a conexao segue")
	ver(a.pos(1).distance_to(pb) < 0.3, "o carro de B continua parado")

	# queda e volta, em movimento
	a.comando = {"a": 1.0, "f": 0.0, "d": 1.0, "derrapar": false, "nitro": false}
	await esperar(func(): return a.carro(0).v > 4.0, 4.0)
	var v_antes: float = a.carro(0).v
	a.comando = {}
	a.ws.close()
	ver(await esperar(func(): return b.eventos.any(func(e): return e.type == "peer_left" and int(e.data.car) == 0), 5.0), "B fica sabendo que A saiu")
	await pausa(2.0)
	ver(v_antes > 4.0 and absf(b.carro(0).v) < v_antes - 2.0, "sem dono, o carro perde embalo (%.1f -> %.1f m/s)" % [v_antes, b.carro(0).v])
	var onde := b.pos(0)
	var a2 := conectar("tok-0")
	await esperar(func(): return a2.snaps > 0, 5.0)
	ver(int(a2.welcome.get("car", -1)) == 0 and a2.pos(0).distance_to(onde) < 15.0 and a2.snap.ack == 0, "A volta com o mesmo token ao mesmo carro, com ack zerado")
	a2.comando = {"a": 0.0, "f": 1.0, "d": 0.0, "derrapar": false, "nitro": false}
	ver(await esperar(func(): return a2.snap.ack > 5, 3.0), "depois de voltar, o servidor aceita seq a partir de 1")
	var a3 := conectar("tok-0")
	await esperar(func(): return a3.snaps > 0 and a2.ws.get_ready_state() == 3, 5.0)
	ver(a3.snaps > 0 and a2.ws.get_close_code() == 4409, "segunda conexao com o mesmo token derruba a primeira (4409)")

	b.comando = {}
	b.ws.close()
	a3.ws.close()
	ver(await esperar(func(): return not OS.is_process_running(pid), 8.0), "vazio: o processo encerra sozinho")
	ver(OS.get_process_exit_code(pid) == 0, "codigo de saida 0 (%d)" % OS.get_process_exit_code(pid))
	var log_txt := FileAccess.get_file_as_string(arq_log)
	ver(not "SCRIPT ERROR" in log_txt and not "ERROR:" in log_txt, "nenhum erro no log do servidor")
	ver(not "tok-" in log_txt, "nenhum token no log do servidor")
	if falhas > 0:
		print(log_txt)

## Dois carros batem de frente (tanque parado, Razor no nitro); depois as saidas por config e porta ocupada.
func _batida() -> void:
	if not await _subir(2, {"vazio_s": 1, "nitro": 100, "bases": [0, 0]}):
		ver(false, "servidor sobe")
		return
	var a := conectar("tok-0", PARTIDA, "&modelo=3")
	var b := conectar("tok-1", PARTIDA, "&modelo=1")
	await esperar(func(): return a.snaps > 0 and b.snaps > 0, 5.0)
	await pausa(1.0)
	var pb := a.pos(1)
	ver(a.carro(0).n == 100.0, "nitro no snapshot")
	a.comando = {"a": 1.0, "f": 0.0, "d": 0.0, "derrapar": false, "nitro": true}
	ver(await esperar(func(): return a.pos(1).distance_to(pb) > 0.2, 6.0), "a batida empurra o outro carro (%.1f m)" % a.pos(1).distance_to(pb))
	ver(a.carro(0).n < 100.0, "segurar nitro gasta a barra (%.0f)" % a.carro(0).n)
	await pausa(1.0)
	ver(a.snaps > 0 and OS.is_process_running(pid), "o servidor segue de pe depois da batida")
	var cod := func(args: Array) -> int:
		return OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "res://servidor/partida.tscn", "--"] + args)
	ver(cod.call([]) == 2, "sem config: codigo 2")
	ver(cod.call(["--porta=%d" % porta, "--partida=x", "--tokens=a,a"]) == 2, "token repetido: codigo 2")
	ver(cod.call(["--porta=%d" % porta, "--partida=x", "--tokens=a,b"]) == 3, "porta ocupada: codigo 3")
	a.ws.close()
	b.ws.close()
	ver(await esperar(func(): return not OS.is_process_running(pid), 8.0), "encerra sozinho")
	var log_txt := FileAccess.get_file_as_string(arq_log)
	ver(not "SCRIPT ERROR" in log_txt and not "ERROR:" in log_txt, "nenhum erro no log do servidor")
	if falhas > 0:
		print(log_txt)

func _cpu_do_processo() -> float:
	var saida := []
	if OS.get_name() == "Windows":
		OS.execute("powershell", ["-NoProfile", "-Command", "$p=Get-Process -Id %d; $p.TotalProcessorTime.TotalSeconds.ToString([cultureinfo]::InvariantCulture); $p.WorkingSet64/1MB -as [int]" % pid], saida)
	else:
		OS.execute("sh", ["-c", "awk '{print ($14+$15)/'$(getconf CLK_TCK)'}' /proc/%d/stat; awk '/VmRSS/{print int($2/1024)}' /proc/%d/status" % [pid, pid]], saida)
	var linhas: PackedStringArray = str(saida[0]).strip_edges().split("\n")
	print("  cpu %s s, memoria %s MB" % [linhas[0].strip_edges(), linhas[1].strip_edges()])
	return float(linhas[0])

func _medir() -> void:
	var quantos := int(_arg("carros", "2"))
	var seg := float(_arg("segundos", "30"))
	if not await _subir(quantos, {"vazio_s": 1}):
		ver(false, "servidor sobe")
		return
	for i in quantos:
		conectar("tok-%d" % i, PARTIDA, "&modelo=%d" % (i % 4))
	await esperar(func(): return clientes.all(func(c): return c.snaps > 0), 10.0)
	var t0 := Time.get_ticks_usec()
	var cpu0 := _cpu_do_processo()
	var tick0: int = clientes[0].snap.tick
	var bytes0: int = clientes[0].bytes
	var andou := 0.0
	var antes: Vector3 = clientes[0].pos(0)
	var passo := 0
	while Time.get_ticks_usec() - t0 < seg * 1e6: # todos dirigindo sempre, com curvas
		for i in quantos:
			clientes[i].comando = {"a": 1.0, "f": 0.0, "d": sin(passo * 0.5 + i) * 0.7, "derrapar": passo % 8 == 7, "nitro": false}
		await pausa(0.5)
		andou += clientes[0].pos(0).distance_to(antes)
		antes = clientes[0].pos(0)
		passo += 1
	var ticks: int = clientes[0].snap.tick - tick0
	var bytes: int = clientes[0].bytes - bytes0
	var parede := (Time.get_ticks_usec() - t0) / 1e6
	var cpu := _cpu_do_processo() - cpu0
	print("MEDIDA carros=%d segundos=%.1f ticks_por_s=%.1f cpu_s=%.2f cpu_de_um_nucleo=%.1f%% kb_s_por_cliente=%.1f carro0_andou=%.0fm" % [
		quantos, parede, ticks / parede, cpu, cpu / parede * 100.0, bytes / parede / 1024.0, andou])
	ver(ticks / parede > 58.0, "o servidor mantem 60 passos por segundo")
	for c in clientes:
		c.comando = {}
		c.ws.close()
	await esperar(func(): return not OS.is_process_running(pid), 8.0)
	for l in FileAccess.get_file_as_string(arq_log).split("\n"):
		if l.begins_with("SERVIDOR_FIM"):
			print(l)
