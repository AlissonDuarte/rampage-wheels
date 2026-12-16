## Carro-alvo de treino: parado, mira o jogador e atira; explode e renasce.
extends StaticBody3D

const MODELOS := [preload("res://modelos/carro.glb"), preload("res://modelos/interceptador.glb")]
const VIDA_MAX := [180.0, 250.0]
const ALCANCE := 45.0

var combate: Node3D
var tipo := 0
var nome := "Treino"
var vida := 0.0
var vida_max := 0.0
var morto := false
var _volta := 0.0
var _espera := 1.0
var _torre: Node3D
var _colisao := CollisionShape3D.new()
var _visual: Node3D
const Poeira := preload("res://scripts/poeira.gd")
const Etiqueta := preload("res://scripts/etiqueta.gd")
const ATRITO := 13.0 # m/s perdidos por segundo ao escorregar
var _poeira := Poeira.new()
var _lugar := Transform3D() # onde renasce
var _arrasto := Vector3.ZERO
var _rodopio := 0.0
var _imune := 0.0
var _rodando := 0.0

func _ready() -> void:
	_lugar = global_transform
	add_child(_poeira)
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
	var etiqueta := Etiqueta.new()
	etiqueta.name = "Etiqueta"
	etiqueta.texto = nome
	etiqueta.cor = Color("ff8a7a")
	add_child(etiqueta)

func centro() -> Vector3:
	return global_position + Vector3(0, 1.1, 0)

## Levou uma dentada: escorrega, roda e para de atirar ate os pneus agarrarem.
func derrapar(impulso: Vector3, giro: float, segundos: float) -> void:
	_arrasto = Vector3(impulso.x, 0, impulso.z)
	_rodopio = giro
	_rodando = segundos
	_poeira.emitting = true

## Mordida do Razor (mesma regra dos carros): rodopia e fica um tempo protegido.
func mordida(impulso: Vector3, giro: float, segundos: float, _sobra: float, rodopia: bool) -> bool:
	if _imune > 0.0:
		return false
	derrapar(impulso, giro, segundos)
	if rodopia:
		_imune = segundos + 3.0
	return true

## Para a conta da velocidade relativa nas batidas.
func deslocamento() -> Vector3:
	return _arrasto if _rodando > 0.0 else Vector3.ZERO

func sem_controle() -> bool:
	return _rodando > 0.0

func _escorregar(delta: float) -> void:
	_rodando -= delta
	rotate_y(_rodopio * delta)
	_rodopio *= exp(-1.1 * delta)
	global_position.y += 0.35 # folga para o chao nao segurar
	var bate := move_and_collide(_arrasto * delta)
	global_position.y -= 0.35
	if bate:
		_arrasto = _arrasto.bounce(bate.get_normal()) * 0.3
		_arrasto.y = 0.0
	_arrasto = _arrasto.move_toward(Vector3.ZERO, ATRITO * delta)
	# acompanha o terreno
	var de := global_position + Vector3.UP * 1.5
	var consulta := PhysicsRayQueryParameters3D.create(de, de + Vector3.DOWN * 6.0)
	consulta.exclude = [get_rid(), combate.carro.get_rid()]
	var chao := get_world_3d().direct_space_state.intersect_ray(consulta)
	if chao and chao.normal.y > 0.6:
		global_position.y = lerpf(global_position.y, chao.position.y, 1.0 - exp(-14.0 * delta))
	if _rodando <= 0.0:
		_poeira.emitting = false

func receber(dano: float) -> void:
	vida -= dano
	if vida <= 0.0:
		vida = 0.0
		morto = true
		_volta = combate.RENASCE
		combate.destrocos.soltar(_visual)
		combate.explodir(global_position, 1.3)
		_visual.visible = false
		_rodando = 0.0
		_poeira.emitting = false
		_colisao.set_deferred("disabled", true)

func _physics_process(delta: float) -> void:
	if morto:
		_volta -= delta
		if _volta <= 0.0:
			morto = false
			vida = vida_max
			global_transform = _lugar
			_visual.visible = true
			_colisao.set_deferred("disabled", false)
		return
	if _rodando > 0.0:
		_escorregar(delta)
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
		combate.som.rajada(self, boca)
		var direcao: Vector3 = (jogador.centro() + erro - boca).normalized()
		combate.vfx.disparo("metralha", boca, direcao, self, 1, _torre)
		combate.disparar(self, boca, direcao, "metralha", 90.0, 5.0)
