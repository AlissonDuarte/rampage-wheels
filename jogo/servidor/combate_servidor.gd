## Combate do jogo no servidor. Fase 2: so as batidas entre carros (empurrao e rodopio), sem dano.
extends "res://scripts/combate.gd"

func _ready() -> void:
	super()
	for no in [vfx, susto, faiscas, destrocos, metricas]: # efeitos de tela
		no.set_process(false)
		no.set_physics_process(false)

func causar(_alvo: Node3D, _dano: float, _autor: Node3D, _nitro := NITRO_POR_DANO, _arma := "") -> float:
	return 0.0
