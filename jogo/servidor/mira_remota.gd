## A direcao e intencao, o servidor calcula alvo, giro da torre e dispersao.
extends "res://scripts/mira.gd"
var entrada: Node
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
func destino() -> Vector3:
	return carro.centro() + entrada.alvo_mira * 120.0
func travada() -> bool:
	return false
func ler_intencao() -> void:
	ativa = entrada.manual
	travado = null # nunca aceita id de alvo/trava enviado pelo cliente
func arrastar(_angulo: float) -> void:
	pass
