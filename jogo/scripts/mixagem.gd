## Perfil exclusivo PHANTOM mobile. PC e outros carros permanecem nos buses originais.
extends Node

const Mobile := preload("res://scripts/mobile.gd")
const MOTOR_DB := -3.0
const SOLO_DB := -10.0
var envelope_rms := 0.0
var duck_solo_db := 0.0
var _captura: AudioEffectCapture
var _preparado := false

static func phantom(dados: Dictionary) -> bool:
	# menu.gd PHANTOM corresponde a MODELOS[2], nome interno Interceptador.
	return Mobile.ativo() and dados.get("nome", "") == "Interceptador"

func _ready() -> void:
	set_process(false)

func preparar() -> void:
	if _preparado:
		return
	_preparado = true
	# Mundo/Master/Atras ja foram preparados por som.gd, com os niveis originais.
	_bus("PhantomMix", 0.0, "Mundo")
	_bus("PhantomMotor", MOTOR_DB, "PhantomMix")
	_bus("PhantomMotorRemoto", MOTOR_DB, "PhantomMix")
	_bus("PhantomSolo", SOLO_DB, "PhantomMix")
	for nome in ["PhantomMotor", "PhantomMotorRemoto"]:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 3200.0
		lp.resonance = 0.55
		AudioServer.add_bus_effect(AudioServer.get_bus_index(nome), lp)
	var solo := AudioServer.get_bus_index("PhantomSolo")
	var hp := AudioEffectHighPassFilter.new()
	hp.cutoff_hz = 180.0
	AudioServer.add_bus_effect(solo, hp)
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 4200.0
	lp.resonance = 0.55
	AudioServer.add_bus_effect(solo, lp)
	_captura = AudioEffectCapture.new()
	_captura.buffer_length = 0.1
	AudioServer.add_bus_effect(AudioServer.get_bus_index("PhantomMotor"), _captura)
	var comp := AudioEffectCompressor.new()
	comp.threshold = -12.0
	comp.ratio = 2.0
	comp.attack_us = 2000.0 # Godot aceita no maximo 2 ms, nao 10 ms
	comp.release_ms = 120.0
	comp.gain = 0.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("PhantomMix"), comp)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	lim.pre_gain_db = 0.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("PhantomMix"), lim)
	set_process(true)

func _bus(nome: String, volume: float, destino: String) -> void:
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, nome)
	AudioServer.set_bus_volume_db(i, volume)
	AudioServer.set_bus_send(i, destino)

func _process(delta: float) -> void:
	var n := mini(_captura.get_frames_available(), 4096)
	var energia := 0.0
	if n > 0:
		var frames := _captura.get_buffer(n)
		for v in frames:
			energia += v.length_squared() * 0.5
		energia = sqrt(energia / maxi(frames.size(), 1))
	atualizar_ducking(energia, delta)

func atualizar_ducking(rms: float, delta: float) -> void:
	var tau := 0.04 if rms > envelope_rms else 0.25
	envelope_rms = lerpf(envelope_rms, rms, 1.0 - exp(-delta / tau))
	duck_solo_db = -5.0 * smoothstep(-48.0, -24.0, linear_to_db(maxf(envelope_rms, 0.000001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("PhantomSolo"), SOLO_DB + duck_solo_db)
