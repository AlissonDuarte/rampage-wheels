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

var geracao := 0
var _armas_tick := false

# Movimento pode recuperar um passo atrasado, armas so avancam uma vez por tick real.
func _armas(delta: float) -> void:
	if _armas_tick:
		super(delta)

func armas_tick(delta: float) -> void:
	if morto:
		return
	_armas_tick = true
	_armas(delta)
	_armas_tick = false

func _renascer() -> void:
	super()
	geracao += 1

func _posicionar_elos(_lado: int) -> void:
	pass

func _marcar_pneus(_dados: Dictionary, _piso_mat: StringName) -> void:
	pass
