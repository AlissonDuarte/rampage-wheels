## Sala P2P: a partida so comeca quando todos os aparelhos carregaram (ou quem falta saiu).
extends SceneTree

const HostP2P := preload("res://scripts/host_p2p.gd")

var falhas := 0

func _init() -> void:
	_testar.call_deferred()

func ver(ok: bool, nome: String) -> void:
	print("%s %s" % ["ok" if ok else "FALHA", nome])
	falhas += 0 if ok else 1

func _hello(s: Node, peer: int) -> void:
	var bytes := PackedByteArray([0])
	bytes.append_array(JSON.stringify({"type": "hello", "data": {"modelo": 0}}).to_utf8_buffer())
	s._ao_pacote_p2p(peer, bytes)

func _nova() -> Node:
	var host := HostP2P.new()
	host.partida_dados = {"id": "t", "arena": "deserto", "participantes": [], "assentos": [
		{"peer_id": 1, "car": 0, "role": "driver", "token": "a"},
		{"peer_id": 2, "car": 1, "role": "driver", "token": "b"}]}
	root.add_child(host)
	return host

func _testar() -> void:
	var host := _nova()
	await physics_frame
	var s: Node = host.servidor
	_hello(s, 1)
	for i in 30:
		await physics_frame
	ver(not s._alguem_entrou, "um carregou: a partida espera o outro")
	_hello(s, 2)
	ver(s._alguem_entrou, "todos carregaram: comeca")
	host.free()
	host = _nova()
	await physics_frame
	s = host.servidor
	_hello(s, 1)
	s._ao_cliente_p2p_saiu(2)
	await physics_frame
	await physics_frame
	ver(s._alguem_entrou, "quem faltava saiu: comeca")
	host.free()
	print("FIM falhas=%d" % falhas)
	quit(falhas)
