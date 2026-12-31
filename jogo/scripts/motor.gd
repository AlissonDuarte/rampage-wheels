## Som dinamico do veiculo (inspirado no VitaVehicle / G-RCP2):
## - mistura marcha lenta e carga conforme borboleta, subida, patinada e freio-motor (vacuo);
## - filtro de admissao/escape abre sob carga e fecha na desaceleracao sem gas;
## - troca de marcha, limitador de giro, turbina + valvula de alivio, pipoco no escape e cambio;
## - som de pneu separado para asfalto (cantada) e fora de estrada (areia, lama, grama, neve) + pouso.
extends Node3D

const Superficies := preload("res://scripts/superficies.gd")
const Mix := preload("res://scripts/mixagem.gd")
const Mobile := preload("res://scripts/mobile.gd")
const DIST_BOT_PAUSA := 60.0
const DIST_BOT_RETOMA := 52.0
# por arma do modelo: [lento, acelerando, tom do lento]
const MOTORES := {
	"missil": ["motor_buggy_lento", "motor_buggy", 1.0],
	"espingarda": ["motor_tanque", "motor_tanque", 0.7],
	"metralha": ["motor_sedan_lento", "motor_sedan", 1.0],
	"chama": ["motor_razor_lento", "motor_razor", 1.0],
	"serra": ["motor_tanque", "motor_tanque", 0.8], # Tanuki: usa o motor grave que o jogo ja tinha
	"mina": ["motor_tanque", "motor_tanque", 0.8],
}
const VOLUME_LENTO := -12.5
const VOLUME_FORTE := -6.5

var carro: CharacterBody3D
var _lento: AudioStreamPlayer3D
var _forte := AudioStreamPlayer3D.new()
var _transmissao: AudioStreamPlayer3D
var _turbina: AudioStreamPlayer3D
var _alivio: AudioStreamPlayer3D
var _estouro: AudioStreamPlayer3D
var _pneu_asfalto: AudioStreamPlayer3D
var _pneu_terra: AudioStreamPlayer3D
var _pouso: AudioStreamPlayer3D

var _filtro_motor: AudioEffectLowPassFilter
var _atual := ""
var _tom := 1.0
var _mistura := 0.0
var _nivel_asfalto := 0.0
var _nivel_terra := 0.0
var _psi_pico := 0.0
var _espera_alivio := 0.0
var _chirp_pouso := 0.0
var _phantom_mobile := false
var _bot_silenciado := false

func _ready() -> void:
	carro = get_parent()
	_preparar_barramento()
	var eh_bot := carro != null and carro.piloto != null
	if eh_bot:
		# Bots usam apenas 1 player de motor (_forte), poupando 8 AudioStreamPlayer3D por bot (32 nos no total).
		_configurar_3d(_forte, &"MotorCarro", 15.0, 130.0)
		return
	_lento = AudioStreamPlayer3D.new()
	_transmissao = AudioStreamPlayer3D.new()
	_turbina = AudioStreamPlayer3D.new()
	_alivio = AudioStreamPlayer3D.new()
	_estouro = AudioStreamPlayer3D.new()
	_pneu_asfalto = AudioStreamPlayer3D.new()
	_pneu_terra = AudioStreamPlayer3D.new()
	_pouso = AudioStreamPlayer3D.new()
	_transmissao.stream = _em_laco("transmissao")
	_turbina.stream = _em_laco("turbo_enchendo")
	_pneu_asfalto.stream = _em_laco("pneu_asfalto")
	_pneu_terra.stream = _em_laco("pneu_terra")
	_alivio.stream = load("res://sons/turbo_alivio.wav")
	_estouro.stream = load("res://sons/escape_estouro.wav")
	_pouso.stream = load("res://sons/pouso_carro.wav")

	for v in [_lento, _forte]:
		_configurar_3d(v, &"MotorCarro", 15.0, 130.0)
	for v in [_transmissao, _turbina, _alivio, _estouro, _pneu_asfalto, _pneu_terra, _pouso]:
		_configurar_3d(v, &"Mundo", 13.0, 110.0)

func _preparar_barramento() -> void:
	var idx := AudioServer.get_bus_index("MotorCarro")
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "MotorCarro")
		var destino := "Mundo" if AudioServer.get_bus_index("Mundo") >= 0 else "Master"
		AudioServer.set_bus_send(idx, destino)
		var f := AudioEffectLowPassFilter.new()
		f.cutoff_hz = 9500.0
		f.resonance = 0.55
		AudioServer.add_bus_effect(idx, f)
	_filtro_motor = AudioServer.get_bus_effect(idx, 0) as AudioEffectLowPassFilter

func _configurar_3d(v: AudioStreamPlayer3D, barramento: StringName, tamanho: float, alcance: float) -> void:
	v.bus = barramento if AudioServer.get_bus_index(barramento) >= 0 else &"Master"
	v.unit_size = tamanho
	v.max_distance = alcance
	v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	if Mobile.ativo() or (carro != null and carro.piloto != null):
		v.attenuation_filter_db = 0.0
	else:
		v.attenuation_filter_cutoff_hz = 8500.0
	add_child(v)

static func _em_laco(nome: String) -> AudioStreamWAV:
	var arq := "res://sons/%s.wav" % nome
	if not ResourceLoader.exists(arq):
		arq = "res://sons/freio.wav"
	var s: AudioStreamWAV = load(arq).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	return s

func _trocar(arma: String) -> void:
	_atual = arma
	var cfg: Array = MOTORES.get(arma, MOTORES["metralha"])
	if _lento != null:
		_lento.stream = _em_laco(cfg[0])
	_forte.stream = _em_laco(cfg[1])
	_phantom_mobile = Mix.phantom(carro.MODELOS[carro.modelo])
	var bus_motor := &"MotorCarro"
	if _phantom_mobile:
		get_tree().root.get_node("Mixagem").preparar()
		bus_motor = &"PhantomMotor" if carro.piloto == null else &"PhantomMotorRemoto"
	for v in [_lento, _forte]:
		if v != null:
			v.bus = bus_motor
	if _pneu_terra != null:
		_pneu_terra.bus = &"PhantomSolo" if _phantom_mobile else &"Mundo"
	_filtro_motor = AudioServer.get_bus_effect(AudioServer.get_bus_index(bus_motor), 0) as AudioEffectLowPassFilter

func _calar_continuos() -> void:
	for v in [_lento, _forte, _transmissao, _turbina, _pneu_asfalto, _pneu_terra]:
		if v != null:
			v.stop()
	_mistura = 0.0
	_nivel_asfalto = 0.0
	_nivel_terra = 0.0
	_psi_pico = 0.0

func _physics_process(delta: float) -> void:
	if carro.morto:
		_calar_continuos()
		return
	var dados: Dictionary = carro.MODELOS[carro.modelo]
	if dados.arma != _atual:
		_trocar(dados.arma)
		_calar_continuos()

	# Bots usam 1 loop unico de motor e pausam automaticamente fora de alcance (poupa ~35 vozes/CPU no mobile).
	if carro.piloto != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var d := cam.global_position.distance_to(carro.global_position)
			if not _bot_silenciado and d > DIST_BOT_PAUSA:
				_bot_silenciado = true
				_calar_continuos()
				return
			elif _bot_silenciado:
				if d > DIST_BOT_RETOMA:
					return
				_bot_silenciado = false
		if _lento != null and _lento.playing:
			_lento.stop()
		if not _forte.playing:
			_forte.play()
		var rpm_b: float = clampf((float(carro.rpm) - 850.0) / 7000.0, 0.0, 1.0)
		var calmo_b: bool = dados.get("calmo", false)
		var tom_b: float = (0.80 + 0.44 * rpm_b) if calmo_b else (0.72 + 0.62 * rpm_b)
		if dados.esteira:
			tom_b = 0.66 + 0.48 * rpm_b
		_tom = lerpf(_tom, tom_b, 1.0 - exp(-9.0 * delta))
		_forte.pitch_scale = clampf(_tom, 0.45, 2.0)
		_forte.volume_db = VOLUME_FORTE - 2.0 + linear_to_db(clampf(0.45 + float(carro.carga_motor) * 0.55, 0.25, 1.0))
		return

	if not _lento.playing:
		_lento.play()
		_forte.play()

	_espera_alivio = maxf(_espera_alivio - delta, 0.0)
	_chirp_pouso = maxf(_chirp_pouso - delta * 4.5, 0.0)

	var cfg: Array = MOTORES.get(_atual, MOTORES["metralha"])
	var kmh: float = Vector2(carro.velocity.x, carro.velocity.z).length() * 3.6
	var rpm_carro: float = float(carro.rpm)
	var marcha_carro: int = int(carro.marcha)
	var corte_carro: float = float(carro.corte_troca)
	var limitador_carro: bool = bool(carro.no_limitador)
	var f_rpm: float = clampf((rpm_carro - 850.0) / 7000.0, 0.0, 1.0)
	var carga: float = float(carro.carga_motor)
	var vacuo: float = float(carro.freio_motor)

	# mistura entre lenta e aceleracao: abre com o acelerador/subida e mantem corpo moderado no freio-motor
	var alvo_mistura: float = clampf(maxf(carga, vacuo * 0.48 + f_rpm * 0.22), 0.0, 1.0)
	_mistura = move_toward(_mistura, alvo_mistura, delta * (7.5 if alvo_mistura > _mistura else 3.2))

	# tom acompanha o RPM fisico, com degrau sutil por marcha, queda na embreagem e corte no limitador
	var calmo: bool = dados.get("calmo", false) # ronco de carro grande: pouca variacao e nada estridente
	var tom_alvo: float = 0.72 + 0.62 * f_rpm + 0.025 * float(marcha_carro)
	if calmo:
		tom_alvo = 0.82 + 0.46 * f_rpm + 0.008 * float(marcha_carro)
	if dados.esteira:
		tom_alvo = 0.66 + 0.48 * f_rpm + 0.02 * float(marcha_carro)
	if carro.acelerado():
		tom_alvo += 0.05 if _phantom_mobile else 0.12
	if corte_carro > 0.0:
		tom_alvo *= 0.96 if calmo else 0.91
	_tom = lerpf(_tom, tom_alvo, 1.0 - exp(-(7.0 if calmo else 13.0) * delta))

	var corte_lim: float = -2.8 if (limitador_carro and fmod(Time.get_ticks_msec() * 0.001, 0.09) < 0.042) else 0.0
	var alivio_troca: float = -3.5 if corte_carro > 0.0 else 0.0
	var ganho_vacuo: float = -2.2 * vacuo * (1.0 - carga)
	if calmo: # sem picotar no limitador nem afundar na troca
		corte_lim = 0.0
		alivio_troca *= 0.3
	var folga := -3.0 if calmo else 0.0
	_forte.pitch_scale = clampf(_tom, 0.4, 2.2)
	_lento.pitch_scale = float(cfg[2]) * (0.95 + 0.35 * f_rpm)
	_forte.volume_db = VOLUME_FORTE + folga + linear_to_db(maxf(sin(_mistura * PI * 0.5), 0.001)) + corte_lim + alivio_troca + ganho_vacuo
	_lento.volume_db = VOLUME_LENTO + folga * 0.5 + linear_to_db(maxf(cos(_mistura * PI * 0.5), 0.001))

	# filtro de admissao/escape: aberto e brilhante sob carga; fechado e encorpado na desaceleracao (vacuo)
	if _filtro_motor:
		var corte_alvo := lerpf(3800.0, 14500.0, clampf(carga * 0.88 + f_rpm * 0.25, 0.0, 1.0))
		if vacuo > 0.12 and carga < 0.32:
			corte_alvo = lerpf(corte_alvo, 2200.0, clampf(vacuo * 1.25, 0.0, 0.92))
		if calmo:
			corte_alvo = minf(corte_alvo * 0.32, 3200.0)
		if carro.piloto == null: # o filtro e um so: quem manda e o carro do jogador
			_filtro_motor.cutoff_hz = lerpf(_filtro_motor.cutoff_hz, corte_alvo, 1.0 - exp(-14.0 * delta))

	_atualizar_mecanica(delta, kmh, f_rpm, dados)
	_atualizar_pneus_e_pouso(delta, kmh, dados)

## Cambio, turbina, espirro da valvula de alivio e pipoco no escapamento.
func _atualizar_mecanica(_delta: float, kmh: float, f_rpm: float, dados: Dictionary) -> void:
	# zunido da transmissao sob esforco (subidas, arrancadas e reducoes)
	var cambio: float = 0.0 if dados.get("calmo", false) else float(carro.esforco_cambio)
	if cambio > 0.06 and kmh > 4.0:
		_transmissao.volume_db = -21.0 + linear_to_db(cambio) + (2.0 if dados.esteira else 0.0)
		_transmissao.pitch_scale = clampf((0.55 if dados.esteira else 0.75) + kmh / 115.0 + 0.18 * f_rpm, 0.45, 2.2)
		if not _transmissao.playing:
			_transmissao.play()
	elif _transmissao.playing:
		_transmissao.stop()

	# turbina enchendo em carga alta / nitro e espirro (blow-off) ao aliviar o pedal ou trocar marcha
	var psi: float = 0.0 if dados.get("calmo", false) else float(carro.pressao_turbo) # sem turbina nem espirro
	_psi_pico = maxf(_psi_pico, psi)
	if not dados.esteira and psi > 0.14:
		_turbina.volume_db = -17.5 + linear_to_db(psi) + (2.5 if carro.acelerado() else 0.0)
		_turbina.pitch_scale = 0.78 + 0.68 * psi + 0.22 * f_rpm
		if not _turbina.playing:
			_turbina.play()
	elif _turbina.playing:
		_turbina.stop()

	var na_troca: bool = float(carro.corte_troca) > 0.07 and _psi_pico > 0.55
	var tirou_pe: bool = _psi_pico > 0.38 and psi < _psi_pico - 0.14 and float(carro.carga_motor) < 0.25
	if not dados.esteira and (na_troca or tirou_pe) and _espera_alivio <= 0.0:
		_alivio.volume_db = -11.0 + linear_to_db(clampf(_psi_pico, 0.4, 1.0))
		_alivio.pitch_scale = randf_range(0.92, 1.12)
		_alivio.play()
		_psi_pico = psi * (0.78 if na_troca else 0.2)
		_espera_alivio = 0.28
	elif psi < 0.18:
		_psi_pico = move_toward(_psi_pico, psi, 0.05)

	if carro.estouro_escape:
		_estouro.volume_db = randf_range(-8.5, -5.5)
		_estouro.pitch_scale = randf_range(1.05, 1.34)
		_estouro.position = Vector3(0, 0.8, 2.2)
		_estouro.play()

## Pneus cantando no asfalto, cascalho/areia fora de estrada e batida da suspensao no pouso.
func _atualizar_pneus_e_pouso(delta: float, kmh: float, dados: Dictionary) -> void:
	var imp_pouso: float = float(carro.impacto_pouso)
	if imp_pouso > 0.0:
		_pouso.volume_db = -7.0 + linear_to_db(clampf(imp_pouso, 0.2, 1.0))
		_pouso.pitch_scale = randf_range(0.82, 1.04) if not dados.esteira else randf_range(0.65, 0.80)
		_pouso.play()
		if kmh > 28.0:
			_chirp_pouso = imp_pouso * 0.75

	var no_chao: bool = carro.is_on_floor()
	var mat: StringName = Superficies.terreno(carro.global_position, carro.get_floor_normal()) if no_chao else &"asfalto"
	var fora_estrada: bool = mat in [&"areia", &"grama", &"lama", &"neve", &"agua"]
	var pat_carro: float = float(carro.patinando)
	var der_carro: float = 1.0 if carro.sem_controle() else maxf(float(carro.derrapando), 0.8 if carro._brilho_freio > 0.0 and absf(carro.velocidade) > 3.0 else 0.0)
	var escorrega: float = maxf(der_carro, pat_carro * 0.88)
	if AudioServer.get_bus_index("Mundo") >= 0 and _filtro_motor and AudioServer.get_bus_send(AudioServer.get_bus_index("MotorCarro")) != "Mundo":
		AudioServer.set_bus_send(AudioServer.get_bus_index("MotorCarro"), "Mundo")

	var alvo_asfalto := 0.0
	var alvo_terra := 0.0
	if no_chao:
		if fora_estrada:
			alvo_terra = nivel_rolagem(kmh, escorrega)
		else:
			var pat_asfalto := escorrega if escorrega > 0.22 else 0.0
			alvo_asfalto = clampf(maxf(pat_asfalto, _chirp_pouso), 0.0, 1.0)

	_nivel_asfalto = move_toward(_nivel_asfalto, alvo_asfalto, delta * (9.0 if alvo_asfalto > _nivel_asfalto else 5.0))
	_nivel_terra = move_toward(_nivel_terra, alvo_terra, delta * (0.35 / 0.15 if _phantom_mobile else (7.5 if alvo_terra > _nivel_terra else 4.5)))

	if _nivel_asfalto > 0.03:
		_pneu_asfalto.volume_db = -9.0 + linear_to_db(_nivel_asfalto)
		_pneu_asfalto.pitch_scale = (0.56 if dados.esteira else 0.90) + 0.24 * _nivel_asfalto
		if not _pneu_asfalto.playing:
			_pneu_asfalto.play()
	elif _pneu_asfalto.playing:
		_pneu_asfalto.stop()

	if _nivel_terra > 0.03:
		var tom_piso := 1.02
		match mat:
			&"lama": tom_piso = 0.74
			&"neve": tom_piso = 0.88
			&"grama": tom_piso = 0.92
			&"agua": tom_piso = 0.80
		if dados.esteira:
			tom_piso *= 0.78
		_pneu_terra.volume_db = -10.5 + linear_to_db(_nivel_terra)
		_pneu_terra.pitch_scale = tom_piso + 0.22 * clampf(kmh / 95.0, 0.0, 1.0) + 0.12 * pat_carro
		if not _pneu_terra.playing:
			_pneu_terra.play()
	elif _pneu_terra.playing:
		_pneu_terra.stop()

func nivel_rolagem(kmh: float, escorrega: float) -> float:
	var rolagem := clampf((kmh - 12.0) / 85.0, 0.0, 0.52)
	var nivel := clampf(maxf(rolagem, escorrega * 0.95), 0.0, 1.0)
	return minf(nivel, 0.35) if _phantom_mobile else nivel
