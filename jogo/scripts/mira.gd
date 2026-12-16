## Lugar do atirador: camera livre em volta do carro, mira no centro da tela,
## ajuda leve e travamento do foguete. Em "motorista" o jogo mira sozinho.
extends Node

const SENS_MOUSE := 0.0028 # radianos por pixel
const SENS_TOQUE := 0.009
const GIRO_ARMA := {"missil": 3.5, "espingarda": 2.2, "metralha": 6.0, "chama": 5.0} # rad/s
const TEMPO_TRAVA := 0.8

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
var _estava_morto := false

func sentar(atirador: bool) -> void:
	ativa = atirador
	aviso = 4.0
	sob_mira = null
	travado = null
	_trava = 0.0
	if atirador:
		yaw = carro.global_rotation.y
		pitch = -0.08
	capturar(atirador)

func capturar(sim: bool) -> void:
	if DisplayServer.is_touchscreen_available() or "--captura" in OS.get_cmdline_user_args():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if sim else Input.MOUSE_MODE_VISIBLE

func mover(pixels: Vector2, sens := SENS_MOUSE) -> void:
	yaw = wrapf(yaw - pixels.x * sens, -PI, PI)
	pitch = clampf(pitch - pixels.y * sens, -0.45, 0.4)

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
	var lugar := eixo - frente * recuo.x * 0.85
	var espaco := carro.get_world_3d().direct_space_state
	var consulta := PhysicsRayQueryParameters3D.create(eixo, lugar)
	consulta.exclude = [carro.get_rid()]
	var bate := espaco.intersect_ray(consulta)
	if bate:
		lugar = bate.position.lerp(eixo, 0.08)
	camera.global_position = lugar
	camera.look_at(lugar + frente)
	camera.fov = lerpf(camera.fov, 72.0 if carro.acelerado() else 62.0, 1.0 - exp(-6.0 * delta))
	# raio do centro da tela, a partir da altura do carro
	var de := lugar + frente * lugar.distance_to(eixo)
	consulta = PhysicsRayQueryParameters3D.create(de, de + frente * 150.0)
	consulta.exclude = [carro.get_rid()]
	bate = espaco.intersect_ray(consulta)
	ponto = bate.position if bate else de + frente * 150.0

	var antes := sob_mira
	sob_mira = null
	var cone := deg_to_rad(6.0 if DisplayServer.is_touchscreen_available() else 3.5)
	for a in combate.inimigos:
		if a.morto or carro.centro().distance_to(a.centro()) > dados.alcance_tiro:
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
	if sob_mira == null or sob_mira != antes:
		_trava = 0.0
		travado = null
	elif dados.arma == "missil":
		_trava += delta
		if _trava >= TEMPO_TRAVA:
			travado = sob_mira

## Ponto que a arma persegue: a mira, puxada um pouco para o alvo que esta sob ela.
func destino() -> Vector3:
	if sob_mira and is_instance_valid(sob_mira):
		return ponto.lerp(sob_mira.centro(), 0.7)
	return ponto
