## No servidor os efeitos dos tiros nao desenham nada: viram eventos para os aparelhos.
extends "res://scripts/efeitos_tiro.gd"
var saida: Node # combate_servidor.gd
var _id_tiro := 0

func _ready() -> void:
	set_process(false)
	set_physics_process(false)

func nos_foguete() -> Array:
	var vazio: Array[Node3D] = []
	return vazio

func rastro(_tipo: String, _de: Vector3, _direcao: Vector3, _velocidade: float, _duracao: float, _autor: Node3D, _queda := Vector2.ZERO) -> int:
	_id_tiro += 1
	return _id_tiro

func disparo(_tipo: String, _boca: Vector3, _direcao: Vector3, _autor: Node3D, _lado := 0, _arma: Node3D = null) -> void:
	pass

func fumegar(_autor: Node3D, _tipo: String, _lado: int, _segundos: float) -> void:
	pass

func mover(_id: int, _pos: Vector3, _vel: Vector3) -> void:
	pass

func acabar(id: int) -> void:
	saida.evento.emit({"tipo": "fim", "n": id})

func impacto(tipo: String, id: int, pos: Vector3, normal: Vector3, superficie: StringName, alvo: Node3D = null, autor: Node3D = null) -> void:
	saida.evento.emit({"tipo": "impacto", "arma": tipo, "n": id, "p": [pos.x, pos.y, pos.z], "nm": [normal.x, normal.y, normal.z],
		"s": str(superficie), "vitima": alvo.get_meta("car", -1) if alvo else -1, "autor": autor.get_meta("car", -1) if autor else -1})

func limpar() -> void:
	pass
