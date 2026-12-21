## Sirene da skin com "sirene": toca enquanto o jogador acelera ou usa o nitro (yelp no nitro).
## So existe no carro do jogador deste aparelho; a skin dos remotos do online nao vem pela rede.
extends Node3D

const Perfil := preload("res://scripts/perfil.gd")
const Skins := preload("res://scripts/skins.gd")
const VOLUME := -17.0 # abaixo do motor (-12,5 a -6,5) e dos tiros
const ENTRA := 0.12
const SAI := 0.4

var nivel := 0.0
var rapida := 0.0 # 0 = wail, 1 = yelp do nitro
var tocadores: Array[AudioStreamPlayer3D] = []
var _comecou := [false, false]
var _modelo := -1
var _arq := ""
var _skin := ""
var _tem := false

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
	var ligar: bool = nitro or carro._forca("acelerar") > 0.1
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
	for i in tocadores.size():
		if _comecou[i]:
			tocadores[i].stop()
			_comecou[i] = false
