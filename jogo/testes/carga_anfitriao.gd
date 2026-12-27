## N partidas ao mesmo tempo: um processo por partida contra um anfitriao com N vagas. Mede CPU e memoria somadas dos
## servidores, snapshots por segundo nos clientes (20 = em dia) e o passo de cada partida.
## godot --headless --path jogo --script res://testes/carga_anfitriao.gd -- --modo=anfitriao --partidas=4 [--segundos=30]
##   --modo=processos   um processo por partida (como hoje)
##   --humanos=2 --carros=10 --arena=deserto   por partida: motoristas conectados e o resto bots
##   --bin=<servidor exportado>   mede o build de release (preset "Servidor Linux") em vez deste executavel
## CPU e memoria por /proc (Linux) ou PowerShell (Windows).
extends "res://testes/servidor.gd"

var _pipes: Array[Dictionary] = [] # stdout de cada servidor (o --log-file do release so grava no fim)
var _pids: Array[int] = []
var _saida: PackedStringArray = []

func _cpu_mem(p: int) -> Array: # [s de CPU, MB residentes]
	if OS.get_name() == "Windows":
		var saida := []
		OS.execute("powershell", ["-NoProfile", "-Command", "$p=Get-Process -Id %d; '{0};{1}' -f [int]($p.TotalProcessorTime.TotalMilliseconds), [int]($p.WorkingSet64/1MB)" % p], saida)
		var v: PackedStringArray = str(saida[0]).strip_edges().split(";")
		return [float(v[0]) / 1000.0, float(v[1])] if v.size() == 2 else [0.0, 0.0]
	var stat := _proc("/proc/%d/stat" % p) # tamanho 0 no /proc: FileAccess nao le
	if stat == "":
		return [0.0, 0.0]
	var campos := stat.substr(stat.rfind(")") + 2).split(" ")
	var cpu := (float(campos[11]) + float(campos[12])) / 100.0 # utime + stime, em ticks de 1/100 s
	var mb := 0.0
	for l in _proc("/proc/%d/status" % p).split("\n"):
		if l.begins_with("VmRSS:"):
			mb = float(l.split(":")[1].strip_edges().split(" ")[0]) / 1024.0
	return [cpu, mb]

func _proc(arq: String) -> String:
	var saida := []
	OS.execute("cat", [arq], saida)
	return str(saida[0]) if not saida.is_empty() else ""

func _soma() -> Array:
	var t := [0.0, 0.0]
	for p in _pids:
		var v := _cpu_mem(p)
		t[0] += v[0]
		t[1] += v[1]
	return t

func _todo_log() -> String:
	for i in _pipes.size():
		var io: FileAccess = _pipes[i].stdio
		while true:
			var b := io.get_buffer(65536)
			if b.is_empty():
				break
			_saida[i] += b.get_string_from_utf8()
	return "".join(_saida)

func _lancar(cena: String, extras: Array) -> FileAccess:
	var cmd := _comando(cena, extras)
	var p := OS.execute_with_pipe(cmd[0], cmd[1], false)
	_pipes.append(p)
	_saida.append("")
	_pids.append(int(p.pid))
	return p.stdio

## Executavel e argumentos para subir uma cena: o editor recebe a cena; o build exportado, --cena.
func _comando(cena: String, extras: Array) -> Array:
	var bin := _arg("bin", "")
	var args: Array = ["--headless"]
	if bin == "":
		args += ["--path", ProjectSettings.globalize_path("res://"), "res://servidor/%s.tscn" % cena, "--"]
	else:
		args += ["--", "--cena=" + cena]
	return [bin if bin != "" else OS.get_executable_path(), args + extras]

func _testar() -> void:
	var modo := _arg("modo", "anfitriao")
	var n := int(_arg("partidas", "2"))
	var seg := float(_arg("segundos", "30"))
	var humanos := int(_arg("humanos", "2"))
	var n_carros := int(_arg("carros", "10"))
	var arena := _arg("arena", "deserto")
	var cfgs := []
	for k in n:
		var assentos := []
		var participantes := []
		for car in n_carros:
			var gente := car < humanos
			participantes.append({"car": car, "role": "driver", "bot": not gente})
			if gente:
				assentos.append({"car": car, "role": "driver", "token": "t-%d-%d" % [k, car]})
		cfgs.append({"porta": porta + k, "match_id": "carga-%d" % k, "arena": arena, "vazio_s": 2, "assentos": assentos,
			"participantes": participantes, "poderes_teste": ["granadas", "iscas", "escudo", "sobrecarga", "em_chamas"],
			"regras": {"alvo_pontos": 100000, "duracao_s": 900}})
	var t_sobe := Time.get_ticks_msec()
	if modo == "anfitriao":
		var io := _lancar("anfitriao", ["--vagas=%d" % n])
		await esperar(func(): return "ANFITRIAO_PRONTO" in _todo_log(), 30.0)
		for c in cfgs:
			io.store_string(JSON.stringify({"cmd": "partida", "config": c}) + "\n")
		io.flush()
	else:
		for k in n:
			var arq := OS.get_user_data_dir().path_join("carga_%d_%d.json" % [porta, k])
			var f := FileAccess.open(arq, FileAccess.WRITE)
			f.store_string(JSON.stringify(cfgs[k]))
			f.close()
			_lancar("partida", ["--config=" + arq])
	var prontas := await esperar(func(): return _todo_log().count("SERVIDOR_PRONTO") >= n, 120.0)
	ver(prontas, "%d partidas prontas em %.1f s (%s)" % [n, (Time.get_ticks_msec() - t_sobe) / 1000.0, modo])
	if not prontas:
		print(_todo_log())
		return
	var lista: Array = []
	for k in n:
		for a in cfgs[k].assentos:
			var c := Cliente.new(porta + k, a.token, cfgs[k].match_id, "&modelo=%d&z=1" % (int(a.car) % 5))
			clientes.append(c)
			lista.append(c)
	ver(await esperar(func(): return lista.all(func(c): return c.snaps > 0), 20.0), "%d clientes conectados" % lista.size())
	await pausa(3.0) # bots saem da base, granadas no ar
	var p0 := _soma()
	var s0: Array = lista.map(func(c): return c.snaps)
	var t0 := Time.get_ticks_msec()
	var rodada := 0
	while (Time.get_ticks_msec() - t0) / 1000.0 < seg:
		for i in lista.size():
			var bit := 8 if rodada % 5 == 0 else 0
			lista[i].comando = {"l": [[1.0, 0.0, 0.4 if (rodada / 3 + i) % 2 == 0 else -0.4, bit]], "tiro": true}
		rodada += 1
		await pausa(1.0)
	var dur := (Time.get_ticks_msec() - t0) / 1000.0
	var p1 := _soma()
	var hz: Array = []
	for i in lista.size():
		hz.append((lista[i].snaps - s0[i]) / dur)
	hz.sort()
	print("MEDIDA bin=%s modo=%s partidas=%d processos=%d nucleos=%.2f nucleos_por_partida=%.2f memoria_mb=%d memoria_por_partida_mb=%d snap_hz_min=%.1f snap_hz_mediana=%.1f" % [
		"release" if _arg("bin", "") != "" else "editor", modo, n, _pids.size(), (p1[0] - p0[0]) / dur, (p1[0] - p0[0]) / dur / n, p1[1], p1[1] / n, hz[0], hz[hz.size() / 2]])
	for c in lista:
		c.comando = {}
		c.ws.close()
	if modo == "anfitriao":
		var io: FileAccess = _pipes[0].stdio
		io.store_string('{"cmd":"drenar"}\n')
		io.flush()
	await esperar(func(): return _pids.all(func(p): return not OS.is_process_running(p)), 20.0)
	var txt := _todo_log()
	ver(not "SCRIPT ERROR" in txt, "servidores sem erro de script")
	var passos := []
	for l in txt.split("\n"):
		if l.begins_with("SERVIDOR_FIM "):
			var d: Dictionary = JSON.parse_string(l.substr(13))
			passos.append("%.2f/%.2f" % [d.passo_ms_medio, d.passo_ms_p99])
		elif "SCRIPT ERROR" in l:
			print("  ", l)
	print("PASSO_MS medio/p99 por partida: ", " ".join(passos))
	for p in _pids:
		if OS.is_process_running(p):
			OS.kill(p)
	for k in n:
		DirAccess.remove_absolute(OS.get_user_data_dir().path_join("carga_%d_%d.json" % [porta, k]))
