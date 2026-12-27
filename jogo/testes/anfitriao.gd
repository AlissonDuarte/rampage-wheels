## Varias partidas num processo so (servidor/anfitriao.gd): sobem pelo stdin, cada uma na sua porta e no seu mundo.
## godot --headless --path jogo --script res://testes/anfitriao.gd     (~30 s)
extends "res://testes/servidor.gd"

var _pipe: Dictionary = {}
var _saida := "" # stdout do anfitriao lido ate agora

func _ler() -> String:
	var io: FileAccess = _pipe.stdio
	while true:
		var b := io.get_buffer(65536)
		if b.is_empty():
			break
		_saida += b.get_string_from_utf8()
	return _saida

func _mandar_partida(cfg: Dictionary) -> void:
	var io: FileAccess = _pipe.stdio
	io.store_string(JSON.stringify({"cmd": "partida", "config": cfg}) + "\n")
	io.flush()

## A ultima linha com esse prefixo e essa partida.
func _linha(prefixo: String, match_id: String) -> Dictionary:
	var achou := {}
	for l in _ler().split("\n"):
		if l.begins_with(prefixo + " "):
			var d: Variant = JSON.parse_string(l.substr(prefixo.length() + 1))
			if d is Dictionary and str(d.get("match_id", "")) == match_id:
				achou = d
	return achou

func _cfg(id: String, p: int, extras := {}) -> Dictionary:
	var c := {"porta": p, "match_id": id, "vazio_s": 2, "assentos": [{"car": 0, "role": "driver", "token": "tok-" + id}]}
	c.merge(extras, true)
	return c

func _testar() -> void:
	_pipe = OS.execute_with_pipe(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"res://servidor/anfitriao.tscn", "--", "--vagas=2"], false)
	pid = int(_pipe.get("pid", -1))
	ver(await esperar(func(): return "ANFITRIAO_PRONTO" in _ler(), 30.0), "anfitriao sobe e avisa ANFITRIAO_PRONTO")
	var pa := porta
	var pb := porta + 1
	var t0 := Time.get_ticks_msec()
	_mandar_partida(_cfg("A", pa))
	_mandar_partida(_cfg("B", pb))
	var prontas := await esperar(func(): return not _linha("SERVIDOR_PRONTO", "A").is_empty() and not _linha("SERVIDOR_PRONTO", "B").is_empty(), 40.0)
	ver(prontas, "duas partidas sobem no mesmo processo (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if not prontas:
		print(_ler())
		return
	ver(int(_linha("SERVIDOR_PRONTO", "B").porta) == pb, "cada partida na sua porta")
	_mandar_partida(_cfg("C", porta + 2))
	ver(await esperar(func(): return int(_linha("PARTIDA_SAIU", "C").get("codigo", -1)) == 5, 5.0), "sem vaga: recusa a terceira (codigo 5)")
	_mandar_partida(_cfg("A", porta + 3))
	ver(await esperar(func(): return int(_linha("PARTIDA_SAIU", "A").get("codigo", -1)) == 6, 5.0), "match_id repetido: recusa (codigo 6)")
	var a := Cliente.new(pa, "tok-A", "A")
	var b := Cliente.new(pb, "tok-B", "B")
	var errada := Cliente.new(pa, "tok-B", "B") # token e partida da outra porta
	clientes.append_array([a, b, errada])
	ver(await esperar(func(): return a.snaps > 0 and b.snaps > 0, 10.0), "um cliente em cada partida recebe snapshots")
	await esperar(func(): return errada.ws.get_ready_state() == 3, 5.0)
	ver(errada.ws.get_close_code() == 4404, "partida B na porta de A: fecha com 4404 (%d)" % errada.ws.get_close_code())
	# o carro 0 das duas nasce no mesmo lugar: num mundo so, um empurraria o outro
	ver(a.pos(0).distance_to(b.pos(0)) < 0.5, "os dois carros nascem no mesmo ponto (%.2f m)" % a.pos(0).distance_to(b.pos(0)))
	await pausa(1.5) # assentam no chao
	var ia := a.pos(0)
	var ib := b.pos(0)
	ver(ia.distance_to(ib) < 0.05, "parados no mesmo ponto, nenhum empurra o outro (%.3f m)" % ia.distance_to(ib))
	a.comando = {"l": [[1.0, 0.0, 0.0, 0]]}
	await pausa(2.5)
	var andou_a := a.pos(0).distance_to(ia)
	var andou_b := b.pos(0).distance_to(ib)
	ver(andou_a > 10.0, "o carro de A anda (%.1f m)" % andou_a)
	ver(andou_b < 0.3, "o carro de B nao sai do lugar (%.2f m)" % andou_b)
	ver(b.carro(0).get("v", 1.0) == 0.0 and b.welcome.get("car", -1) == 0, "B nao ve nada de A")
	a.comando = {}
	a.ws.close()
	ver(await esperar(func(): return _linha("PARTIDA_SAIU", "A").get("codigo", -1) == 0.0, 10.0), "A vazia acaba sozinha (codigo 0)")
	ver(b.ws.get_ready_state() == WebSocketPeer.STATE_OPEN and b.snaps > 0, "B continua no ar depois que A acabou")
	var antes := b.snaps
	await pausa(0.5)
	ver(b.snaps > antes, "B segue recebendo snapshots")
	# vaga de A livre de novo
	_mandar_partida(_cfg("D", porta + 4, {"espera_s": 2}))
	ver(await esperar(func(): return not _linha("SERVIDOR_PRONTO", "D").is_empty(), 30.0), "a vaga liberada recebe outra partida")
	b.ws.close()
	var io: FileAccess = _pipe.stdio
	io.store_string('{"cmd":"drenar"}\n')
	io.flush()
	ver(await esperar(func(): return not OS.is_process_running(pid), 20.0), "drenando e sem partidas, o anfitriao sai")
	ver(not _linha("PARTIDA_SAIU", "B").is_empty() and not _linha("PARTIDA_SAIU", "D").is_empty(), "B e D acabaram antes da saida")
	ver(OS.get_process_exit_code(pid) == 0, "codigo de saida 0 (%d)" % OS.get_process_exit_code(pid))
	var err: FileAccess = _pipe.stderr
	var erros := err.get_as_text() if err else ""
	ver(not "SCRIPT ERROR" in _saida + erros, "nenhum erro de script")
	ver(not "tok-" in _saida, "nenhum token no stdout")
	for l in (_saida + erros).split("\n"):
		if l.begins_with("SERVIDOR_FIM") or l.begins_with("PARTIDA_SAIU") or "ERROR" in l or (falhas > 0 and l.strip_edges() != ""):
			print("  ", l)
