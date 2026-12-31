## Sons de tiro. Cada som sai de um ponto do mapa (esquerda/direita pelo estereo,
## distancia pelo volume, pela versao "longe" e pelo atraso; atras soa abafado).
extends Node3D

const LONGE := 35.0 # a partir daqui toca a gravacao distante
const VOZES := 40
const VOZES_MOVEL := 18
const Mobile := preload("res://scripts/mobile.gd")
const PRIORIDADE := {
	"explosao": 3, "explosao_longe": 3, "foguete_explode": 3, "foguete_explode_longe": 3,
	"escopeta": 2, "escopeta_longe": 2, "metralha": 2, "metralha_longe": 2, "metralha_cauda": 2,
	"foguete_tiro": 2, "foguete_longe": 2, "dentes": 2, "isca_pop": 2, "batida_carro": 2,
}
const COOLDOWN_PADRAO := {
	"metralha": 0.035, "metralha_longe": 0.04, "escopeta": 0.04, "escopeta_longe": 0.045,
	"foguete_tiro": 0.04, "foguete_longe": 0.045,
	"batida_carro": 0.12, "impacto_metal": 0.10, "bala_lataria": 0.08,
	"impacto_areia": 0.11, "impacto_rocha": 0.11, "ricochete": 0.10, "passa": 0.08,
}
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
var _voz_prio: PackedInt32Array = PackedInt32Array()
var _voz_tempo: PackedFloat64Array = PackedFloat64Array()
var _proxima := 0
var _movel := false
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
	_movel = Mobile.ativo()
	var total_vozes := VOZES_MOVEL if _movel else VOZES
	_voz_prio.resize(total_vozes)
	_voz_tempo.resize(total_vozes)
	for i in total_vozes:
		var v := AudioStreamPlayer3D.new()
		v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		if _movel:
			v.attenuation_filter_db = 0.0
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
	v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	if _movel:
		v.attenuation_filter_db = 0.0
	else:
		v.attenuation_filter_cutoff_hz = 6000.0
	v.pitch_scale = randf_range(0.95, 1.05)

func _escolher_voz(prio: int, pos: Vector3) -> int:
	var n := _vozes.size()
	for k in n:
		var idx := (_proxima + k) % n
		if not _vozes[idx].playing:
			_proxima = (idx + 1) % n
			return idx
	# Pool cheio: rouba a voz de menor prioridade (e entre empatadas, a mais antiga/distante).
	var cam := _camera()
	var melhor := -1
	var melhor_score := 1e18
	for i in n:
		if _voz_prio[i] > prio:
			continue
		var dist_pen := 0.0
		if cam != null:
			dist_pen = -cam.global_position.distance_to(_vozes[i].global_position) * 0.002
		var score := float(_voz_prio[i]) * 1000000.0 + _voz_tempo[i] + dist_pen
		if score < melhor_score:
			melhor_score = score
			melhor = i
	if melhor < 0:
		return -1
	_proxima = (melhor + 1) % n
	return melhor

func tocar(nome: String, pos: Vector3, espera_minima := 0.0, atraso := 0.0) -> void:
	var dados: Array = SONS.get(nome, [])
	if dados.is_empty():
		return
	var cam := _camera()
	if cam != null and cam.global_position.distance_to(pos) > float(dados[3]):
		return
	var cd := espera_minima if espera_minima > 0.0 else float(COOLDOWN_PADRAO.get(nome, 0.0))
	var agora := Time.get_ticks_msec() * 0.001
	if cd > 0.0 and agora - _ultimo.get(nome, -9.0) < cd:
		return
	_ultimo[nome] = agora
	if atraso > 0.02:
		await get_tree().create_timer(atraso).timeout
		if not is_inside_tree():
			return
		cam = _camera()
		if cam != null and cam.global_position.distance_to(pos) > float(dados[3]):
			return
	var prio: int = int(PRIORIDADE.get(nome, 1))
	var idx := _escolher_voz(prio, pos)
	if idx < 0:
		return
	var v := _vozes[idx]
	_voz_prio[idx] = prio
	_voz_tempo[idx] = Time.get_ticks_msec() * 0.001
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
