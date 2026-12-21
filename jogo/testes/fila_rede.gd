## Aparelho que fica para tras nao pode acumular fila: o servidor para de enviar e volta quando ele alcanca.
## godot --headless --path jogo --script res://testes/fila_rede.gd
extends SceneTree

const PORTA := 9187
var falhas := 0
var ws := WebSocketPeer.new()
var tick := 0
var seq := 0

func _initialize() -> void:
	_rodar.call_deferred()

func ver(ok: bool, texto: String) -> void:
	print(("ok    " if ok else "FALHA ") + texto)
	if not ok:
		falhas += 1

## Recebe por "seg" segundos mandando input; informa o ultimo tick recebido, ou o congelado. Devolve [snaps, bytes].
func _fase(seg: float, congelado := -1) -> Array:
	var fim_ms := Time.get_ticks_msec() + int(seg * 1000.0)
	var snaps := 0
	var bytes := 0
	var envio := 0
	while Time.get_ticks_msec() < fim_ms:
		ws.poll()
		while ws.get_available_packet_count() > 0:
			var pacote := ws.get_packet()
			var fio := pacote.size() # bytes na rede
			if not ws.was_string_packet():
				pacote = pacote.decompress_dynamic(1 << 20, FileAccess.COMPRESSION_DEFLATE)
			var txt := pacote.get_string_from_utf8()
			var m: Dictionary = JSON.parse_string(txt)
			if m.type == "snap":
				snaps += 1
				bytes += fio
				tick = int(m.data.tick)
		if Time.get_ticks_msec() - envio >= 50:
			envio = Time.get_ticks_msec()
			seq += 3
			ws.send_text(JSON.stringify({"type": "input", "data": {"seq": seq, "l": [[1, 0, 0, 0], [1, 0, 0, 0], [1, 0, 0, 0]],
				"visto": congelado if congelado >= 0 else tick}}))
		await process_frame
	return [snaps, bytes]

func _rodar() -> void:
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"res://servidor/partida.tscn", "--", "--porta=%d" % PORTA, "--partida=fila", "--tokens=a"])
	ws.inbound_buffer_size = 1 << 20
	var limite := Time.get_ticks_msec() + 40000
	while ws.get_ready_state() != WebSocketPeer.STATE_OPEN and Time.get_ticks_msec() < limite:
		ws.poll()
		if ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			ws.connect_to_url("ws://127.0.0.1:%d/?match_id=fila&token=a&z=1" % PORTA)
		await create_timer(0.2).timeout
	ver(ws.get_ready_state() == WebSocketPeer.STATE_OPEN, "conectou no servidor")
	await _fase(1.0)
	var normal: Array = await _fase(3.0)
	ver(normal[0] >= 50, "em dia: %d snapshots em 3 s (%.1f KB/s, %d bytes cada)" % [normal[0], normal[1] / 3072.0, normal[1] / maxi(normal[0], 1)])
	var parado := tick
	var atrasado: Array = await _fase(4.0, parado)
	ver(atrasado[0] <= 26, "atrasado: parou de enviar (%d snapshots em 4 s)" % atrasado[0])
	var de_volta: Array = await _fase(3.0)
	ver(de_volta[0] >= 45, "alcancou: voltou a enviar (%d snapshots em 3 s)" % de_volta[0])
	OS.kill(pid)
	print("FIM falhas=%d" % falhas)
	quit(1 if falhas else 0)
