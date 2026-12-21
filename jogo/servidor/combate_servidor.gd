## Mesma balistica/dano do jogo; eventos saem somente da simulacao do servidor.
extends "res://scripts/combate.gd"
signal evento(dados: Dictionary)
func _ready() -> void:
	super()
	for no in [vfx, susto, faiscas, destrocos]:
		no.set_process(false)
		no.set_physics_process(false)
	abatido.connect(_abate)
func _abate(autor: Node3D, vitima: Node3D, arma: String) -> void:
	evento.emit({"tipo": "abate", "autor": autor.get_meta("car", -1), "vitima": vitima.get_meta("car", -1), "arma": arma})
func disparar(autor: CollisionObject3D, de: Vector3, direcao: Vector3, tipo: String, velocidade: float, dano: float, alvo: Node3D = null, duracao := 2.5) -> void:
	super(autor, de, direcao, tipo, velocidade, dano, alvo, duracao)
	var t: Dictionary = _tiros.back()
	var dir: Vector3 = t.dir
	evento.emit({"tipo": "tiro", "autor": autor.get_meta("car", -1), "arma": tipo,
		"p": [de.x, de.y, de.z], "dir": [dir.x, dir.y, dir.z], "v": velocidade, "dur": t.resta,
		"queda": t.queda, "alcance": BALISTICA[tipo][0] * t.alcance_mult})
