## Lugar do atirador: camera livre em volta do carro, mira no centro da tela,
## ajuda leve e travamento do foguete. Em "motorista" o jogo mira sozinho.
extends Node

const Poderes := preload("res://scripts/poderes.gd")
const SENS_MOUSE := 0.0028 # radianos por pixel
const SENS_TOQUE := 0.009
const GIRO_ARMA := {"missil": 3.5, "espingarda": 2.2, "metralha": 6.0, "chama": 5.0, "mina": 5.0} # rad/s
const TEMPO_TRAVA := 0.5
const TOLERANCIA_TRAVA := 0.35 # segundos mantendo a trava ao sair brevemente do cone
# dispersao em graus (meio angulo do cone): sem mirar, com a mira travada e quanto o movimento atrapalha.
# A mira travada aperta o cone, mas nunca zera.
const DISPERSAO := {
	"Buggy": {"solta": 2.4, "travada": 0.8, "balanco": 0.7},
	"Mini Tanque": {"solta": 2.8, "travada": 1.1, "balanco": 0.85},
	"Interceptador": {"solta": 1.7, "travada": 0.5, "balanco": 0.25},
	"Razor": {"solta": 3.0, "travada": 1.4, "balanco": 1.0}, # lanca-chamas nao usa
	"Tanuki": {"solta": 3.0, "travada": 1.4, "balanco": 1.0}, # minas nao usam
}
const FOV_TRAVADA := 40.0
const COICE_MAX := 1.8 # graus somados por rajada longa

var carro: CharacterBody3D
var combate: Node3D
var camera: Camera3D
var ativa := false
var yaw := 0.0
var pitch := -0.08
var ponto := Vector3.ZERO # onde o centro da tela encosta no mapa
var sob_mira: Node3D # alvo dentro da ajuda de mira
var travado: Node3D # alvo preso pelo foguete
var aviso := 0.0 # segundos mostrando em que lugar se esta
var _trava := 0.0
var _trava_tol := 0.0
var _estava_morto := false
var zoom := 0.0 # 0 solta, 1 com a mira travada
var _coice := 0.0
var _quadro_tiro := -1

func _ready() -> void:
	if not InputMap.has_action("mirar"):
		InputMap.add_action("mirar")

func travada() -> bool:
	return ativa and not carro.morto and Input.is_action_pressed("mirar")

## Meio angulo (graus) do cone em que o proximo tiro do jogador pode sair.
func dispersao() -> float:
	var d: Dictionary = DISPERSAO[carro.MODELOS[carro.modelo].nome]
	var presa := travada()
	var mexe := clampf(Vector2(carro.velocity.x, carro.velocity.z).length() / 30.0, 0.0, 1.0) * 1.8
	mexe += carro.derrapando * 1.6
	if not carro.is_on_floor():
		mexe += 2.5
	if carro.sem_controle():
		mexe += 3.0
	var total: float = d.travada if presa else d.solta
	return total + (mexe * (0.6 if presa else 1.0) + _coice * (0.5 if presa else 1.0)) * float(d.balanco)

## Desvia o tiro do jogador dentro do cone e soma o coice da rajada.
func espalhar(direcao: Vector3) -> Vector3:
	var cone := tan(deg_to_rad(dispersao()))
	var quadro := Engine.get_physics_frames()
	if quadro != _quadro_tiro: # um coice por disparo, mesmo com varios bagos
		_quadro_tiro = quadro
		_coice = minf(_coice + 0.22, COICE_MAX)
	var lado := direcao.cross(Vector3.UP).normalized()
	var cima := lado.cross(direcao)
	var ponta := Vector2.from_angle(randf() * TAU) * cone * sqrt(randf())
	return (direcao + lado * ponta.x + cima * ponta.y).normalized()

func _physics_process(delta: float) -> void:
	_coice = move_toward(_coice, 0.0, 3.0 * delta)

func sentar(atirador: bool) -> void:
	ativa = atirador
	aviso = 4.0
	sob_mira = null
	travado = null
	_trava = 0.0
	zoom = 0.0
	Input.action_release("mirar")
	if atirador:
		yaw = carro.global_rotation.y
		pitch = -0.08
	capturar(atirador)

func capturar(sim: bool) -> void:
	if DisplayServer.is_touchscreen_available() or "--captura" in OS.get_cmdline_user_args():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if sim else Input.MOUSE_MODE_VISIBLE

func mover(pixels: Vector2, sens := SENS_MOUSE) -> void:
	sens *= lerpf(1.0, 0.6, zoom) # com zoom a mira anda mais devagar
	yaw = wrapf(yaw - pixels.x * sens, -PI, PI)
	pitch = clampf(pitch - pixels.y * sens, -0.45, 0.4)

## O carro rodopiou: a mira vai junto e o atirador tem de puxar de volta.
func arrastar(angulo: float) -> void:
	yaw = wrapf(yaw + angulo, -PI, PI)

## Posiciona a camera do atirador e descobre para onde a mira aponta.
func atualizar(delta: float) -> void:
	aviso = maxf(aviso - delta, 0.0)
	if _estava_morto and not carro.morto:
		yaw = carro.global_rotation.y
	_estava_morto = carro.morto
	var dados: Dictionary = carro.MODELOS[carro.modelo]
	var recuo: Vector2 = dados.camera
	var base := Basis.from_euler(Vector3(pitch, yaw, 0))
	var frente := -base.z
	var eixo := carro.global_position + Vector3(0, recuo.y * 0.8, 0)
	zoom = move_toward(zoom, 1.0 if travada() else 0.0, delta * 7.0)
	var lugar := eixo - frente * recuo.x * lerpf(0.85, 0.7, zoom)
	var espaco := carro.get_world_3d().direct_space_state
	var consulta := PhysicsRayQueryParameters3D.create(eixo, lugar)
	consulta.exclude = [carro.get_rid()]
	var bate := espaco.intersect_ray(consulta)
	if bate:
		lugar = bate.position.lerp(eixo, 0.08)
	camera.global_position = lugar
	camera.look_at(lugar + frente)
	var lente := lerpf(72.0 if carro.acelerado() else 62.0, FOV_TRAVADA, zoom)
	camera.fov = lerpf(camera.fov, lente, 1.0 - exp(-12.0 * delta))
	# raio do centro da tela, a partir da altura do carro
	var de := lugar + frente * lugar.distance_to(eixo)
	consulta = PhysicsRayQueryParameters3D.create(de, de + frente * 150.0)
	consulta.exclude = [carro.get_rid()]
	bate = espaco.intersect_ray(consulta)
	ponto = bate.position if bate else de + frente * 150.0

	var antes := sob_mira
	sob_mira = null
	var toque_disp := DisplayServer.is_touchscreen_available()
	var cone_base := (8.0 if toque_disp else 5.0) if dados.arma == "missil" else (6.0 if toque_disp else 3.5)
	var cone := deg_to_rad(cone_base)
	var alcance_max: float = dados.alcance_tiro * Poderes.fator_alcance(carro)
	if dados.arma == "missil":
		alcance_max = minf(alcance_max, Poderes.TETO_ALCANCE_MISSIL)
	for a in combate.inimigos:
		if a.morto or carro.centro().distance_to(a.centro()) > alcance_max or Poderes.oculto_para(a, carro.centro()):
			continue
		var angulo := frente.angle_to(a.centro() - lugar)
		if angulo >= cone:
			continue
		consulta = PhysicsRayQueryParameters3D.create(lugar, a.centro())
		consulta.exclude = [carro.get_rid()]
		bate = espaco.intersect_ray(consulta)
		if bate and bate.collider != a:
			continue # atras de uma parede
		cone = angulo
		sob_mira = a
	if dados.arma != "missil":
		_trava = 0.0
		_trava_tol = 0.0
		travado = null
	elif sob_mira != null and sob_mira == antes:
		_trava += delta
		_trava_tol = TOLERANCIA_TRAVA
		if _trava >= TEMPO_TRAVA:
			travado = sob_mira
	elif sob_mira != null and sob_mira != antes:
		_trava = 0.0
		_trava_tol = 0.0
		travado = null
	elif travado != null and is_instance_valid(travado) and not travado.morto and carro.centro().distance_to(travado.centro()) <= alcance_max:
		_trava_tol -= delta
		if _trava_tol <= 0.0:
			_trava = 0.0
			travado = null
	else:
		_trava = 0.0
		_trava_tol = 0.0
		travado = null

## Ponto que a arma persegue: a mira, puxada um pouco para o alvo que esta sob ela.
func destino() -> Vector3:
	if sob_mira and is_instance_valid(sob_mira):
		return ponto.lerp(sob_mira.centro(), 0.7)
	return ponto
