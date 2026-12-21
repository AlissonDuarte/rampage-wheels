## Alarme de pane: apanhando com 50% de vida ou menos; com 25% ou menos, mais alto, o carro do jogador apita.
## Cada carro tem o seu som (arte/sons_alarme.py). So o proprio jogador ouve.
extends AudioStreamPlayer

const LIMITE := 0.5 # fracao da vida em que comeca
const CRITICO := 0.25 # daqui para baixo, mais alto
const SEGURA := 2.5 # segundos tocando depois do ultimo dano
const SOME := 0.35
const VOLUME := 0.0 # o nivel ja vem acertado nos arquivos
const REFORCO := 3.0 # dB a mais no critico
const SONS := {"Buggy": "alarme_buggy", "Mini Tanque": "alarme_tanque",
	"Interceptador": "alarme_sedan", "Razor": "alarme_razor", "Tanuki": "alarme_tanque"}

var carro: CharacterBody3D
var resta := 0.0

func atingido(_autor: Node3D, _dano: float) -> void:
	if not _em_perigo():
		return
	resta = SEGURA
	volume_db = _volume()
	if playing: # dano seguido so estica o alarme, sem recomecar
		return
	var s: AudioStreamWAV = load("res://sons/%s.wav" % SONS[carro.MODELOS[carro.modelo].nome]).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	stream = s
	play()

func _em_perigo() -> bool:
	return not carro.morto and carro.vida > 0.0 and carro.vida <= carro.vida_max * LIMITE

func _volume() -> float:
	return VOLUME + (REFORCO if carro.vida <= carro.vida_max * CRITICO else 0.0)

func _process(delta: float) -> void:
	if not playing:
		return
	resta -= delta
	if not _em_perigo() or resta <= -SOME:
		stop()
	else: # acompanha a vida e, sem dano novo, vai sumindo
		volume_db = _volume() + linear_to_db(clampf(1.0 + resta / SOME, 0.01, 1.0))
