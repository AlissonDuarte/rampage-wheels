## Isca do poder Iscas: uma esfera roxa que fica parada e atrai a mira automatica e os misseis dos rivais.
## Nao tem colisao nem vida: os tiros passam por ela.
extends Node3D

const DURA := 4.0

var dono: Node3D
var morto := false
var vida := 1.0
var vida_max := 1.0
var eh_isca := true
var idade := 0.0
var _malha := MeshInstance3D.new()

func _ready() -> void:
	var esfera := SphereMesh.new()
	esfera.radius = 0.8
	esfera.height = 1.6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.71, 0.36, 1.0, 0.45)
	m.emission_enabled = true
	m.emission = Color(0.71, 0.36, 1.0)
	m.emission_energy_multiplier = 0.8
	esfera.material = m
	_malha.mesh = esfera
	_malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_malha)

func centro() -> Vector3:
	return global_position + Vector3(0, 0.9, 0)

func gastar() -> void:
	morto = true
	queue_free()

func _process(delta: float) -> void:
	idade += delta
	_malha.position.y = 0.9 + sin(idade * 3.0) * 0.12
	_malha.scale = Vector3.ONE * (1.0 + 0.06 * sin(idade * 7.0)) * clampf((DURA - idade) * 2.0, 0.0, 1.0)
	if idade >= DURA and not morto:
		gastar()
