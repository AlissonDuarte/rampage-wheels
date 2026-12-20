## O mesmo carro do jogo, sem o que so serve para desenhar ou tocar som. A fisica de direcao e a de
## carro.gd, sem copia: testes/servidor_paridade.gd confere que os dois andam exatamente igual.
extends "res://scripts/carro.gd"

const SO_APRESENTACAO := ["res://scripts/motor.gd", "res://scripts/aura_poder.gd"]

func _ready() -> void:
	super()
	for filho in get_children():
		var s: Script = filho.get_script()
		if s and s.resource_path in SO_APRESENTACAO:
			filho.free()

## Fase 2 nao tem dano: batida empurra e roda o carro, mas nao tira vida.
func receber(_dano: float) -> void:
	pass

func _posicionar_elos(_lado: int) -> void:
	pass

func _marcar_pneus(_dados: Dictionary, _piso_mat: StringName) -> void:
	pass
