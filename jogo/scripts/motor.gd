## Som do motor do carro do jogador: mistura a gravacao "lenta" com a de aceleracao
## e sobe o tom a cada marcha, como o conta-giros do painel.
extends Node3D

const Painel := preload("res://scripts/painel.gd")
# por arma do modelo: [lento, acelerando, tom do lento]
const MOTORES := {
	"missil": ["motor_buggy_lento", "motor_buggy", 1.0],
	"espingarda": ["motor_tanque", "motor_tanque", 0.7],
	"metralha": ["motor_sedan_lento", "motor_sedan", 0.65],
	"chama": ["motor_razor_lento", "motor_razor", 1.0],
}
const VOLUME_LENTO := -13.0
const VOLUME_FORTE := -7.0

var carro: CharacterBody3D
var _lento := AudioStreamPlayer3D.new()
var _forte := AudioStreamPlayer3D.new()
var _freio := AudioStreamPlayer3D.new()
var _chiado := 0.0 # 0..1
var _atual := ""
var _marcha := 1
var _carga := 0.0 # 0 = marcha lenta, 1 = pe no fundo
var _tom := 1.0

func _ready() -> void:
	carro = get_parent()
	_freio.stream = _em_laco("freio")
	for v in [_lento, _forte, _freio]:
		v.bus = &"Mundo"
		v.unit_size = 14.0
		v.max_distance = 120.0
		v.attenuation_filter_cutoff_hz = 8000.0
		add_child(v)

static func _em_laco(nome: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = load("res://sons/%s.wav" % nome).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	return s

func _trocar(arma: String) -> void:
	_atual = arma
	_lento.stream = _em_laco(MOTORES[arma][0])
	_forte.stream = _em_laco(MOTORES[arma][1])

func _physics_process(delta: float) -> void:
	if carro.morto:
		_lento.stop()
		_forte.stop()
		_freio.stop()
		_carga = 0.0
		_chiado = 0.0
		return
	var dados: Dictionary = carro.MODELOS[carro.modelo]
	if dados.arma != _atual:
		_trocar(dados.arma)
		_lento.stop()
		_forte.stop()
	if not _lento.playing:
		_lento.play()
		_forte.play()

	var kmh := Vector2(carro.velocity.x, carro.velocity.z).length() * 3.6
	while _marcha < 6 and kmh >= Painel.MARCHAS[_marcha]:
		_marcha += 1
	while _marcha > 1 and kmh < Painel.MARCHAS[_marcha - 1] - 4.0:
		_marcha -= 1
	var fracao := clampf((kmh - Painel.MARCHAS[_marcha - 1]) / (Painel.MARCHAS[_marcha] - Painel.MARCHAS[_marcha - 1]), 0.0, 1.0)

	var gas := absf(Input.get_action_strength("acelerar") - Input.get_action_strength("frear"))
	if dados.esteira: # o tanque acelera para girar parado
		gas = maxf(gas, absf(Input.get_axis("esquerda", "direita")) * 0.6)
	if carro.acelerado():
		gas = 1.0
	# solto o pedal, o motor ainda ronca um pouco enquanto o carro embala
	var carga := maxf(gas, clampf(kmh / 90.0, 0.0, 0.45))
	_carga = move_toward(_carga, carga, delta * (5.0 if carga > _carga else 2.0))

	var tom := 0.8 + 0.35 * fracao + 0.04 * _marcha
	if carro.acelerado():
		tom += 0.15
	if not carro.is_on_floor() and gas > 0.0: # no ar gira solto
		tom = 1.45
	_tom = lerpf(_tom, tom, 1.0 - exp(-10.0 * delta))
	_forte.pitch_scale = _tom
	_lento.pitch_scale = MOTORES[_atual][2] * (1.0 + 0.25 * _carga)
	# mistura de potencia constante entre as duas gravacoes
	_forte.volume_db = VOLUME_FORTE + linear_to_db(maxf(sin(_carga * PI * 0.5), 0.001))
	_lento.volume_db = VOLUME_LENTO + linear_to_db(maxf(cos(_carga * PI * 0.5), 0.001))

	_frear(delta, kmh, dados)

## Chiado dos pneus (ou das esteiras): freando embalado, nos dois sentidos, ou derrapando.
func _frear(delta: float, kmh: float, dados: Dictionary) -> void:
	var freando: bool = carro.is_on_floor() and (
		carro.sem_controle() or (Input.is_action_pressed("frear") and carro.velocidade > 4.0)
		or (Input.is_action_pressed("acelerar") and carro.velocidade < -4.0)
		or (Input.is_action_pressed("derrapar") and absf(carro.velocidade) > 8.0))
	var alvo := clampf(kmh / 70.0, 0.25, 1.0) if freando else 0.0
	_chiado = move_toward(_chiado, alvo, delta * (8.0 if alvo > _chiado else 4.0))
	if _chiado <= 0.0:
		_freio.stop()
		return
	_freio.volume_db = -8.0 + linear_to_db(_chiado)
	_freio.pitch_scale = (0.55 if dados.esteira else 0.85) + 0.25 * _chiado
	if not _freio.playing:
		_freio.play()
