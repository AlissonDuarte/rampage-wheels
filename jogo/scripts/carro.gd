## Carro de teste da arena (direcao arcade). Os carros definitivos vem depois.
extends CharacterBody3D

const VEL_MAX := 27.0
const VEL_RE := 9.0
const ACELERACAO := 17.0
const GRAVIDADE := 26.0
# fogo = bocas de escape; raio_roda em metros (gira a roda na velocidade certa)
const MODELOS := [
	{"nome": "Buggy", "cena": preload("res://modelos/carro.glb"), "raio_roda": 0.66, "raio_corpo": 0.95, "comprimento": 3.6,
		"fogo": [Vector3(-0.6, 0.95, 2.22), Vector3(0.6, 0.95, 2.22)], "largura_fogo": 0.2},
	{"nome": "Chibi Blindado", "cena": preload("res://modelos/chibi.glb"), "raio_roda": 0.48, "raio_corpo": 0.82, "comprimento": 2.7,
		"fogo": [Vector3(0, 1.14, 1.27)], "largura_fogo": 0.3},
]

var velocidade := 0.0
var modelo := 0
var _colisao := CollisionShape3D.new()
var arena: Node3D
var turbo := 0.0 # segundos de turbo restantes
var _lancamento := 0.0
var _giro_roda := 0.0
var _esterco := 0.0
var _chamas: Array[MeshInstance3D] = []
var partida := Transform3D()
var _visual := Node3D.new()
var _rodas: Array[Node3D] = []
var _no_chao := false
var _subida := 0.0

func _ready() -> void:
	_colisao.rotation.x = PI * 0.5
	add_child(_colisao)
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.45
	floor_constant_speed = true
	add_child(_visual)
	_montar()
	partida = global_transform

## Os modelos vem de arte/carro.py e arte/chibi.py (Blender).
func _montar() -> void:
	for filho in _visual.get_children():
		filho.queue_free()
	_rodas.clear()
	_chamas.clear()
	var dados: Dictionary = MODELOS[modelo]
	var no: Node3D = dados.cena.instantiate()
	_visual.add_child(no)
	for nome in ["roda_fe", "roda_fd", "roda_te", "roda_td"]:
		_rodas.append(no.find_child(nome, true, false))
	var forma := CapsuleShape3D.new()
	forma.radius = dados.raio_corpo
	forma.height = dados.comprimento
	_colisao.shape = forma
	_colisao.position.y = dados.raio_corpo
	# fogo dos escapamentos, so aparece no turbo
	for boca in dados.fogo:
		for d in [[Color("ff8a1f"), 1.0, 1.5], [Color("fff2b0"), 0.5, 0.85]]:
			var chama := Formas.cilindro(_visual, 0.0, d[1] * dados.largura_fogo, d[2], Formas.mat(d[0], 0.5, 3.0), boca + Vector3(0, 0, d[2] * 0.5), Vector3(PI * 0.5, 0, 0), 8)
			chama.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chama.visible = false
			_chamas.append(chama)

func trocar_modelo() -> void:
	modelo = (modelo + 1) % MODELOS.size()
	_montar()

## Faixa de setas: tranco imediato e velocidade extra por alguns segundos.
func acelerar_turbo() -> void:
	if turbo <= 0.0:
		var frente := -global_transform.basis.z
		velocidade = maxf(velocidade, 36.0)
		velocity.x = frente.x * velocidade
		velocity.z = frente.z * velocidade
	turbo = 2.0

## Plataforma de mola.
func lancar(forca: float) -> void:
	_lancamento = forca

func _physics_process(delta: float) -> void:
	var gas := Input.get_action_strength("acelerar") - Input.get_action_strength("frear")
	var giro := Input.get_axis("esquerda", "direita")
	var derrapa := Input.is_action_pressed("derrapar")
	var chao := is_on_floor()
	var frente := -global_transform.basis.z

	var piso: Vector2 = arena.terreno_em(global_position)
	turbo = maxf(turbo - delta, 0.0)

	if chao:
		var alvo := gas * (VEL_MAX if gas >= 0.0 else VEL_RE)
		alvo *= piso.x
		var taxa := ACELERACAO if absf(gas) > 0.0 else 9.0
		if turbo > 0.0:
			alvo = 42.0
			taxa = 60.0
		velocidade = move_toward(velocidade, alvo, taxa * delta)
	var fator := clampf(velocidade / 7.0, -1.0, 1.0)
	rotate_y(-giro * (2.9 if derrapa else 2.1) * fator * delta)

	var aderencia := (minf(2.0, piso.y) if derrapa else piso.y) if chao else 0.6
	var plano := Vector3(velocity.x, 0, velocity.z).lerp(frente * velocidade, 1.0 - exp(-aderencia * delta))
	velocity.x = plano.x
	velocity.z = plano.z
	velocity.y -= GRAVIDADE * delta
	if _lancamento > 0.0:
		velocity.y = _lancamento
		_lancamento = 0.0
		floor_snap_length = 0.0
		_no_chao = false
	elif velocity.y <= 0.0:
		floor_snap_length = 0.45
	move_and_slide()
	arena.interagir(self)

	if is_on_wall():
		velocidade = move_toward(velocidade, get_real_velocity().dot(frente), 60.0 * delta)
	# mantem o embalo vertical ao sair de uma rampa
	if _no_chao and not is_on_floor() and _subida > 2.0:
		velocity.y = _subida
	_no_chao = is_on_floor()
	_subida = get_real_velocity().y if _no_chao else 0.0

	var cima := get_floor_normal() if is_on_floor() else Vector3.UP
	var lado := frente.cross(cima).normalized()
	var alvo_base := Basis(lado, cima, lado.cross(cima))
	_visual.global_basis = _visual.global_basis.orthonormalized().slerp(alvo_base.orthonormalized(), 1.0 - exp(-10.0 * delta))
	for chama in _chamas:
		chama.visible = turbo > 0.0
		chama.scale = Vector3(1.0, randf_range(0.75, 1.35), 1.0)
	_giro_roda = fposmod(_giro_roda - velocidade * delta / float(MODELOS[modelo].raio_roda), TAU)
	_esterco = lerpf(_esterco, -giro * 0.45, 1.0 - exp(-10.0 * delta))
	for i in _rodas.size():
		# as duas primeiras sao as dianteiras: tambem viram
		_rodas[i].rotation = Vector3(_giro_roda, _esterco if i < 2 else 0.0, 0.0)

	if Input.is_action_just_pressed("trocar"):
		trocar_modelo()

	if Input.is_action_just_pressed("reiniciar") or global_position.y < -20.0:
		global_transform = partida
		velocity = Vector3.ZERO
		velocidade = 0.0
		turbo = 0.0
