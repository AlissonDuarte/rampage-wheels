## Carro de teste da arena (direcao arcade). Os carros definitivos vem depois.
extends CharacterBody3D

const VEL_MAX := 27.0
const VEL_RE := 9.0
const ACELERACAO := 17.0
const GRAVIDADE := 26.0

var velocidade := 0.0
var arena: Node3D
var turbo := 0.0 # segundos de turbo restantes
var _lancamento := 0.0
var _chamas: Array[MeshInstance3D] = []
var partida := Transform3D()
var _visual := Node3D.new()
var _rodas: Array[Node3D] = []
var _no_chao := false
var _subida := 0.0

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var forma := CapsuleShape3D.new()
	forma.radius = 0.95
	forma.height = 3.6
	cs.shape = forma
	cs.rotation.x = PI * 0.5
	cs.position.y = 0.95
	add_child(cs)
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.45
	floor_constant_speed = true
	add_child(_visual)
	_montar()
	partida = global_transform

func _montar() -> void:
	var azul := Formas.mat(Color("2f7df6"), 0.35)
	var escuro := Formas.mat(Color("22242e"), 0.7)
	var metal := Formas.mat(Color("b9c1cc"), 0.3)
	var laranja := Formas.mat(Color("ff9a1f"), 0.4)
	Formas.caixa(_visual, Vector3(1.9, 0.6, 3.4), azul, Vector3(0, 0.85, 0))
	Formas.caixa(_visual, Vector3(1.5, 0.4, 1.2), azul, Vector3(0, 1.3, -0.95), Vector3(-0.12, 0, 0))
	Formas.caixa(_visual, Vector3(1.6, 0.5, 0.15), Formas.mat(Color("9fe4ff"), 0.15), Vector3(0, 1.5, -0.3), Vector3(-0.35, 0, 0))
	Formas.caixa(_visual, Vector3(2.0, 0.3, 0.5), escuro, Vector3(0, 0.65, -1.85))
	Formas.caixa(_visual, Vector3(0.35, 0.06, 1.25), laranja, Vector3(0, 1.53, -0.95), Vector3(-0.12, 0, 0))
	for x in [-0.6, 0.6]:
		Formas.esfera(_visual, 0.18, Formas.mat(Color("fff2b0"), 0.3, 2.0), Vector3(x, 0.95, -1.72))
		Formas.cilindro(_visual, 0.16, 0.2, 0.8, metal, Vector3(x, 0.95, 1.85), Vector3(PI * 0.5, 0, 0))
	# fogo dos escapamentos, so aparece no turbo
	for x in [-0.6, 0.6]:
		for d in [[Color("ff8a1f"), 0.26, 1.6], [Color("fff2b0"), 0.14, 0.9]]:
			var chama := Formas.cilindro(_visual, 0.0, d[1], d[2], Formas.mat(d[0], 0.5, 3.0), Vector3(x, 0.95, 2.25 + d[2] * 0.5), Vector3(PI * 0.5, 0, 0), 8)
			chama.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chama.visible = false
			_chamas.append(chama)
	# torre do atirador
	Formas.cilindro(_visual, 0.55, 0.65, 0.35, metal, Vector3(0, 1.35, 0.7))
	Formas.esfera(_visual, 0.42, laranja, Vector3(0, 1.7, 0.7))
	Formas.cilindro(_visual, 0.17, 0.2, 1.6, escuro, Vector3(0, 1.75, -0.15), Vector3(PI * 0.5, 0, 0))
	for x in [-1.15, 1.15]:
		for z in [-1.2, 1.2]:
			var pivo := Node3D.new()
			pivo.position = Vector3(x, 0.62, z)
			_visual.add_child(pivo)
			var roda := Node3D.new()
			pivo.add_child(roda)
			Formas.cilindro(roda, 0.62, 0.62, 0.55, escuro, Vector3.ZERO, Vector3(0, 0, PI * 0.5), 16)
			Formas.cilindro(roda, 0.28, 0.28, 0.6, metal, Vector3.ZERO, Vector3(0, 0, PI * 0.5), 8)
			Formas.caixa(roda, Vector3(0.62, 0.12, 0.6), laranja)
			_rodas.append(roda)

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
	for r in _rodas:
		r.rotate_x(-velocidade * delta / 0.62)

	if Input.is_action_just_pressed("reiniciar") or global_position.y < -20.0:
		global_transform = partida
		velocity = Vector3.ZERO
		velocidade = 0.0
		turbo = 0.0
