## Sons de tiro. Cada som sai de um ponto do mapa (esquerda/direita pelo estereo,
## distancia pelo volume, pela versao "longe" e pelo atraso; atras soa abafado).
extends Node3D

const LONGE := 35.0 # a partir daqui toca a gravacao distante
const VOZES := 40
# nome: [quantas variacoes, volume em dB, tamanho (m ate comecar a cair), alcance maximo]
const SONS := {
	"escopeta": [3, 2.0, 14.0, 180.0], "escopeta_longe": [1, 2.0, 30.0, 200.0],
	"metralha": [4, -4.0, 12.0, 160.0], "metralha_cauda": [1, -4.0, 12.0, 160.0],
	"metralha_longe": [1, -4.0, 28.0, 190.0],
	"foguete_tiro": [1, 1.0, 14.0, 180.0], "foguete_longe": [1, 1.0, 30.0, 200.0],
	"foguete_explode": [1, 8.0, 26.0, 240.0], "batida_carro": [1, 3.0, 14.0, 130.0], "foguete_explode_longe": [1, 5.0, 45.0, 260.0],
	"explosao": [1, 6.0, 22.0, 220.0], "explosao_longe": [1, 6.0, 45.0, 260.0],
	"passa": [4, 0.0, 6.0, 25.0], "ricochete": [3, -6.0, 8.0, 60.0],
	"impacto_metal": [3, -1.5, 9.0, 75.0], "bala_lataria": [5, 2.5, 16.0, 90.0],
	"impacto_areia": [3, -5.0, 7.0, 55.0],
	"impacto_rocha": [3, -5.0, 7.0, 55.0],
	"recarga_escopeta": [1, 0.0, 10.0, 40.0], "recarga_metralha": [1, 0.0, 10.0, 40.0],
	"recarga_foguete": [1, 0.0, 10.0, 40.0], "pronta": [1, -2.0, 10.0, 30.0],
	"recarga_chama": [1, 0.0, 10.0, 40.0], "dentes": [1, 4.0, 14.0, 130.0], "freio": [1, -3.0, 12.0, 110.0],
	"vazio": [1, -2.0, 10.0, 25.0], "foguete_voo": [1, -5.0, 8.0, 90.0],
	"isca_pop": [1, 0.0, 10.0, 70.0], # granada saindo do cano do Tanuki
}

var _arquivos := {}
var _vozes: Array[AudioStreamPlayer3D] = []
var _proxima := 0
var _ultimo := {} # nome -> instante, para nao empilhar impactos iguais
var _rajadas := {} # quem atira -> [espera sem tiro, posicao da boca]

func _ready() -> void:
	# "Atras" abafa o que vem de tras da camera; o limitador evita estouro
	if AudioServer.get_bus_index("Atras") < 0:
		# "Mundo" junta os sons do jogo, para abafa-los quando um foguete atordoa
		AudioServer.add_bus()
		var m := AudioServer.bus_count - 1
		AudioServer.set_bus_name(m, "Mundo")
		AudioServer.add_bus_effect(m, AudioEffectLowPassFilter.new())
		AudioServer.set_bus_effect_enabled(m, 0, false)
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Atras")
		AudioServer.set_bus_send(i, "Mundo")
		var abafa := AudioEffectLowPassFilter.new()
		abafa.cutoff_hz = 3200.0
		AudioServer.add_bus_effect(i, abafa)
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for nome in SONS:
		var lista: Array[AudioStream] = []
		for n in range(1, SONS[nome][0] + 1):
			var arquivo: String = nome if SONS[nome][0] == 1 else "%s_%d" % [nome, n]
			var s: AudioStreamWAV = load("res://sons/%s.wav" % arquivo)
			if nome == "foguete_voo":
				s = s.duplicate()
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_end = int(s.get_length() * s.mix_rate)
			lista.append(s)
		_arquivos[nome] = lista
	for i in VOZES:
		var v := AudioStreamPlayer3D.new()
		add_child(v)
		_vozes.append(v)

func _camera() -> Camera3D:
	return get_viewport().get_camera_3d()

func _barramento(pos: Vector3) -> StringName:
	var c := _camera()
	if c == null:
		return &"Mundo"
	var d := pos - c.global_position
	return &"Atras" if d.length() > 6.0 and d.normalized().dot(-c.global_basis.z) < -0.2 else &"Mundo"

## Prepara um tocador com o som pedido (usado tambem para recargas e foguetes).
func ajustar(v: AudioStreamPlayer3D, nome: String) -> void:
	var dados: Array = SONS[nome]
	v.stream = _arquivos[nome].pick_random()
	v.volume_db = dados[1]
	v.unit_size = dados[2]
	v.max_distance = dados[3]
	v.max_db = 6.0
	v.bus = &"Mundo"
	v.attenuation_filter_cutoff_hz = 6000.0
	v.pitch_scale = randf_range(0.95, 1.05)

func tocar(nome: String, pos: Vector3, espera_minima := 0.0, atraso := 0.0) -> void:
	var agora := Time.get_ticks_msec() * 0.001
	if espera_minima > 0.0 and agora - _ultimo.get(nome, -9.0) < espera_minima:
		return
	_ultimo[nome] = agora
	if atraso > 0.02:
		await get_tree().create_timer(atraso).timeout
	var v := _vozes[_proxima]
	_proxima = (_proxima + 1) % VOZES
	v.stop()
	ajustar(v, nome)
	v.global_position = pos
	v.bus = &"Mundo" if nome == "bala_lataria" else _barramento(pos)
	v.play()

## Cada tiro de metralha passa aqui; quando a arma para, o eco fecha a rajada.
func rajada(autor: Object, pos: Vector3) -> void:
	distante("metralha", pos)
	_rajadas[autor.get_instance_id()] = [0.11, pos]

func _physics_process(delta: float) -> void:
	for quem in _rajadas.keys():
		var r: Array = _rajadas[quem]
		r[0] -= delta
		if r[0] <= 0.0:
			_rajadas.erase(quem)
			var c := _camera()
			if c == null or c.global_position.distance_to(r[1]) <= LONGE: # a versao distante ja tem eco
				tocar("metralha_cauda", r[1])

## Disparos e explosoes: troca para a versao distante e atrasa como o som de verdade.
func distante(nome: String, pos: Vector3) -> void:
	var c := _camera()
	var d := 0.0 if c == null else c.global_position.distance_to(pos)
	var usa := nome
	if d > LONGE:
		usa = "foguete_longe" if nome == "foguete_tiro" else nome + "_longe"
	tocar(usa, pos, 0.0, maxf(d - LONGE, 0.0) / 340.0)
