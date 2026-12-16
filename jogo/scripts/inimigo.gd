## Carro-alvo de treino: parado, mira o jogador e atira; explode e renasce.
extends StaticBody3D

const MODELOS := [preload("res://modelos/carro.glb"), preload("res://modelos/interceptador.glb")]
const VIDA_MAX := [90.0, 140.0]
const ALCANCE := 45.0

var combate: Node3D
var tipo := 0
var vida := 0.0
var vida_max := 0.0
var morto := false
var _volta := 0.0
var _espera := 1.0
var _torre: Node3D
var _colisao := CollisionShape3D.new()
var _visual: Node3D

func _ready() -> void:
	vida_max = VIDA_MAX[tipo]
	vida = vida_max
	_visual = MODELOS[tipo].instantiate()
	add_child(_visual)
	_torre = _visual.find_child("torre", true, false)
	var forma := CapsuleShape3D.new()
	forma.radius = 1.1
	forma.height = 4.2
	_colisao.shape = forma
	_colisao.rotation.x = PI * 0.5
	_colisao.position.y = 1.1
	add_child(_colisao)

func centro() -> Vector3:
	return global_position + Vector3(0, 1.1, 0)

func receber(dano: float) -> void:
	vida -= dano
	if vida <= 0.0:
		vida = 0.0
		morto = true
		_volta = combate.RENASCE
		combate.destrocos.soltar(_visual)
		combate.explodir(global_position, 1.3)
		_visual.visible = false
		_colisao.set_deferred("disabled", true)

func _physics_process(delta: float) -> void:
	if morto:
		_volta -= delta
		if _volta <= 0.0:
			morto = false
			vida = vida_max
			_visual.visible = true
			_colisao.set_deferred("disabled", false)
		return
	_espera -= delta
	var jogador: CharacterBody3D = combate.carro
	var d: Vector3 = jogador.centro() - centro()
	if jogador.morto or d.length() > ALCANCE:
		return
	var local := global_basis.inverse() * d
	if _torre:
		_torre.rotation.y = lerp_angle(_torre.rotation.y, atan2(-local.x, -local.z), 1.0 - exp(-4.0 * delta))
	if _espera <= 0.0:
		_espera = 0.9
		var boca := centro() + Vector3(0, 0.7, 0) + d.normalized() * 2.4
		var erro := Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1))
		combate.som.distante("metralha", boca)
		var direcao: Vector3 = (jogador.centro() + erro - boca).normalized()
		combate.vfx.disparo("metralha", boca, direcao, self, 1, _torre)
		combate.disparar(self, boca, direcao, "metralha", 90.0, 5.0)
