## Carro de teste da arena (direcao arcade). Os carros definitivos vem depois.
extends CharacterBody3D

const VEL_MAX := 27.0
const VEL_RE := 9.0
const ACELERACAO := 17.0
const GRAVIDADE := 26.0
# fogo = bocas de escape; raio_roda gira a roda na velocidade certa; vel/acel/giro = peso do veiculo
const MODELOS := [
	{"nome": "Buggy", "cena": preload("res://modelos/carro.glb"), "raio_roda": 0.66, "raio_corpo": 0.95, "comprimento": 3.6,
		"fogo": [Vector3(-0.6, 0.95, 2.22), Vector3(0.6, 0.95, 2.22)], "largura_fogo": 0.2, "camera": Vector2(8.6, 3.1),
		"rodas": ["roda_fe", "roda_fd", "roda_te", "roda_td"], "esteira": false, "vel": 1.0, "acel": 1.0, "giro": 1.0, "alcance": 2.4},
	{"nome": "Mini Tanque", "cena": preload("res://modelos/tanque.glb"), "raio_roda": 0.43, "raio_corpo": 1.6, "comprimento": 5.6,
		"fogo": [Vector3(0, 1.81, 2.98)], "largura_fogo": 0.55, "camera": Vector2(13.0, 6.2),
		"rodas": ["roda_e0", "roda_e1", "roda_e2", "roda_e3", "roda_e4", "roda_e5", "roda_d0", "roda_d1", "roda_d2", "roda_d3", "roda_d4", "roda_d5"],
		"esteira": true, "vel": 0.75, "acel": 0.55, "giro": 0.75, "alcance": 3.4},
	{"nome": "Interceptador", "cena": preload("res://modelos/interceptador.glb"), "raio_roda": 0.52, "raio_corpo": 1.15, "comprimento": 5.0,
		"fogo": [Vector3(-0.5, 0.6, 2.7), Vector3(0.5, 0.6, 2.7)], "largura_fogo": 0.22, "camera": Vector2(10.0, 4.0),
		"rodas": ["roda_fe", "roda_fd", "roda_te", "roda_td"], "esteira": false, "vel": 0.92, "acel": 0.85, "giro": 0.9, "alcance": 2.8},
]
# caminho da esteira em (frente, altura); igual ao de arte/tanque.py
const BITOLA := 1.55
const PASSO := 0.255

var velocidade := 0.0
var modelo := 0
var _colisao := CollisionShape3D.new()
var arena: Node3D
var turbo := 0.0 # segundos de turbo restantes
var _lancamento := 0.0
var _giro_roda := 0.0
var _esterco := 0.0
var _elos: Array[MultiMesh] = [] # esquerda, direita
var _andado := [0.0, 0.0]
var _caminho: Array[Vector2] = []
var _comprimento := 0.0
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

## Os modelos vem de arte/carro.py, tanque.py e interceptador.py (Blender).
func _montar() -> void:
	for filho in _visual.get_children():
		filho.queue_free()
	_rodas.clear()
	_chamas.clear()
	var dados: Dictionary = MODELOS[modelo]
	var no: Node3D = dados.cena.instantiate()
	_visual.add_child(no)
	for nome in dados.rodas:
		_rodas.append(no.find_child(nome, true, false))
	_elos.clear()
	if dados.esteira:
		_montar_esteiras(no.find_child("elo", true, false))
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

## Os elos sao um so modelo repetido ao longo do caminho, para poderem correr.
func _montar_esteiras(elo: MeshInstance3D) -> void:
	_caminho.assign([Vector2(-1.62, 0.10), Vector2(1.62, 0.10)])
	for d in [[2.12, -52.0, 90.0], [-2.12, 90.0, 232.0]]:
		for i in 9:
			var a := deg_to_rad(lerpf(d[1], d[2], i / 8.0))
			_caminho.append(Vector2(d[0] + cos(a) * 0.52, 0.86 + sin(a) * 0.52))
	_comprimento = 0.0
	for i in _caminho.size():
		_comprimento += _caminho[i].distance_to(_caminho[(i + 1) % _caminho.size()])
	for lado in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = elo.mesh
		mm.instance_count = roundi(_comprimento / PASSO)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		_visual.add_child(mmi)
		_elos.append(mm)
		_posicionar_elos(lado)
	elo.visible = false

func _posicionar_elos(lado: int) -> void:
	var mm := _elos[lado]
	var x := -BITOLA if lado == 0 else BITOLA
	for k in mm.instance_count:
		var d := fposmod(_comprimento * k / mm.instance_count + _andado[lado], _comprimento)
		var i := 0
		while d > _caminho[i].distance_to(_caminho[(i + 1) % _caminho.size()]):
			d -= _caminho[i].distance_to(_caminho[(i + 1) % _caminho.size()])
			i += 1
		var a := _caminho[i]
		var t := (_caminho[(i + 1) % _caminho.size()] - a).normalized()
		var p := a + t * d
		var frente := Vector3(0, t.y, -t.x)
		var para_fora := Vector3(0, -t.x, -t.y)
		var base := Basis((-para_fora).cross(-frente), -para_fora, -frente)
		mm.set_instance_transform(k, Transform3D(base, Vector3(x, p.y, -p.x)))

func trocar_modelo() -> void:
	modelo = (modelo + 1) % MODELOS.size()
	_montar()

## Faixa de setas: tranco imediato e velocidade extra por alguns segundos.
func acelerar_turbo() -> void:
	if turbo <= 0.0:
		var frente := -global_transform.basis.z
		velocidade = maxf(velocidade, 36.0 * MODELOS[modelo].vel)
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
	var dados: Dictionary = MODELOS[modelo]

	var piso: Vector2 = arena.terreno_em(global_position)
	turbo = maxf(turbo - delta, 0.0)

	if chao:
		var alvo := gas * (VEL_MAX if gas >= 0.0 else VEL_RE)
		alvo *= piso.x * dados.vel
		var taxa := ACELERACAO if absf(gas) > 0.0 else 9.0
		if turbo > 0.0:
			alvo = 42.0 * dados.vel
			taxa = 60.0
		velocidade = move_toward(velocidade, alvo, taxa * dados.acel * delta)
	var fator := clampf(velocidade / 7.0, -1.0, 1.0)
	if dados.esteira and velocidade > -2.0:
		fator = 1.0 # tanque gira no proprio eixo, mesmo parado
	var rotacao: float = -giro * (2.9 if derrapa else 2.1) * dados.giro * fator
	rotate_y(rotacao * delta)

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
		_rodas[i].rotation = Vector3(_giro_roda, _esterco if i < 2 and not dados.esteira else 0.0, 0.0)
	for n in _elos.size():
		# ao virar, uma esteira corre mais que a outra
		var v := velocidade + rotacao * BITOLA * (-1.0 if n == 0 else 1.0)
		if absf(v) > 0.05:
			_andado[n] = fposmod(_andado[n] - v * delta, _comprimento)
			_posicionar_elos(n)

	if Input.is_action_just_pressed("trocar"):
		trocar_modelo()

	if Input.is_action_just_pressed("reiniciar") or global_position.y < -20.0:
		global_transform = partida
		velocity = Vector3.ZERO
		velocidade = 0.0
		turbo = 0.0
