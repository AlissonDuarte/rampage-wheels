## Anfitriao autoritativo embutido para salas personalizadas P2P (EOSG / ENet).
## Reaproveita jogo/servidor/partida.gd dentro de um SubViewport com World3D proprio
## (sem renderizacao e sem colidir com a fisica visual do cliente do anfitriao).
extends Node

const PartidaServidor := preload("res://servidor/partida.gd")

var partida_dados := {}
var servidor: Node3D
var _vp: SubViewport

func _ready() -> void:
	_vp = SubViewport.new()
	_vp.name = "MundoAutoritativoP2P"
	_vp.own_world_3d = true
	_vp.world_3d = World3D.new()
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.size = Vector2i(2, 2)
	add_child(_vp)

	servidor = PartidaServidor.new()
	servidor.name = "PartidaServidorP2P"
	servidor.modo_p2p = true
	servidor.cfg["match_id"] = str(partida_dados.get("id", "p2p"))
	servidor.cfg["arena"] = str(partida_dados.get("arena", "deserto"))
	servidor.cfg["assentos"] = partida_dados.get("assentos", [])
	servidor.cfg["participantes"] = partida_dados.get("participantes", [])
	servidor.cfg["nivel_bots"] = str(partida_dados.get("nivel_bots", "medio"))
	if partida_dados.get("regras") is Dictionary:
		servidor.cfg["regras"] = partida_dados.regras
	_vp.add_child(servidor)
