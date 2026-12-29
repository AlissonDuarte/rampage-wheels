## Sirene da skin com "sirene": em alta velocidade toca um trecho e descansa (yelp no nitro).
## So existe no carro do jogador deste aparelho; a skin dos remotos do online nao vem pela rede.
extends Node3D

const Perfil := preload("res://scripts/perfil.gd")
const Skins := preload("res://scripts/skins.gd")
const VOLUME := -17.0 # abaixo do motor (-12,5 a -6,5) e dos tiros
const ENTRA := 0.12
const SAI := 0.4
const LIGA_KMH := 120.0
const REARMA_KMH := 100.0 # folga: oscilar em 119-120 nao religa
const TOQUE := 5.0 # s tocando
const PAUSA := 12.0 # s de descanso antes do proximo toque

var nivel := 0.0
var rapida := 0.0 # 0 = wail, 1 = yelp do nitro
var tocadores: Array[AudioStreamPlayer3D] = []
var _comecou := [false, false]
var _modelo := -1
var _arq := ""
var _skin := ""
var _tem := false
var _veloz := false
var _resta := 0.0
var _espera := 0.0

func _ready() -> void:
	for nome in ["sirene_wail", "sirene_yelp"]:
		var v := AudioStreamPlayer3D.new()
		var s: AudioStreamWAV = load("res://sons/%s.wav" % nome).duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
		v.stream = s
		v.bus = &"Mundo" if AudioServer.get_bus_index("Mundo") >= 0 else &"Master"
		v.unit_size = 8.0
		v.max_distance = 90.0
		add_child(v)
		tocadores.append(v)

func _physics_process(delta: float) -> void:
	var carro := get_parent()
	if carro.modelo != _modelo:
		_modelo = carro.modelo
		_arq = str(carro.MODELOS[_modelo].cena.resource_path.get_file().get_basename())
		_skin = ""
	var skin := Perfil.skin_de(_arq)
	if skin != _skin:
		_skin = skin
		_tem = Skins.achar(_arq, skin).get("sirene", false)
	if not _tem or carro.morto or carro.remoto or carro.piloto != null:
		calar()
		return
	var nitro: bool = carro.acelerado()
	var kmh := Vector2(carro.velocity.x, carro.velocity.z).length() * 3.6
	_veloz = kmh >= (REARMA_KMH if _veloz else LIGA_KMH)
	_espera = maxf(_espera - delta, 0.0)
	if _veloz and _resta <= 0.0 and _espera <= 0.0:
		_resta = TOQUE
	if _resta > 0.0:
		_resta = _resta - delta if _veloz else 0.0
		if _resta <= 0.0:
			_espera = PAUSA
	var ligar := _resta > 0.0
	nivel = move_toward(nivel, 1.0 if ligar else 0.0, delta / (ENTRA if ligar else SAI))
	rapida = move_toward(rapida, 1.0 if nitro else 0.0, delta / 0.15)
	_soar(0, nivel * (1.0 - rapida))
	_soar(1, nivel * rapida)

## Calada ela so pausa: um toque rapido no acelerador continua de onde parou.
func _soar(i: int, forca: float) -> void:
	var v := tocadores[i]
	if forca > 0.001:
		if not _comecou[i]:
			_comecou[i] = true
			v.play()
		v.stream_paused = false
		v.volume_db = VOLUME + linear_to_db(forca)
	elif _comecou[i]:
		v.stream_paused = true

## Morreu, trocou de carro ou de skin: para na hora.
func calar() -> void:
	nivel = 0.0
	rapida = 0.0
	_veloz = false
	_resta = 0.0
	_espera = 0.0
	for i in tocadores.size():
		if _comecou[i]:
			tocadores[i].stop()
			_comecou[i] = false
