## Jato dos lanca-chamas do carro: nucleo, labaredas, brasas, fumaca, luz e som. So aparencia;
## o dano esta em combate.gd (soprar). O fogo anda junto com o carro, para alcancar sempre a
## mesma distancia, mas nao gira com a torre: ao virar a mira, o jato faz uma curva.
extends Node3D

const SH := preload("res://shaders/chama.gdshader")
const RUIDO := preload("res://texturas/chama_ruido.png")

var alcance := 10.0
var ligado := false
var _bicos: Array[Dictionary] = [] # {nucleo, corpo, brasa, fumaca, livre}
var _luz: OmniLight3D
var _sopro := AudioStreamPlayer3D.new()
var _acende := AudioStreamPlayer3D.new()
var _apaga := AudioStreamPlayer3D.new()
var _volume := 0.0
var _celular := preload("res://scripts/mobile.gd").ativo()

func _ready() -> void:
	top_level = true
	global_basis = Basis.IDENTITY
	for i in 2:
		_bicos.append({
			"nucleo": _emissor(16 if _celular else 26, 0.26, true, _material(1.0, 1.0, 2.6), [0.30, 1.10]),
			"corpo": _emissor(26 if _celular else 52, 0.46, true, _material(1.0, 0.95, 1.0), [0.45, 2.7]),
			"brasa": _emissor(6 if _celular else 14, 0.70, true, _material(1.0, 1.0, 3.5), [0.07, 0.05]),
			"fumaca": _emissor(5 if _celular else 9, 1.0, false, _material(0.0, 0.30, 1.0), [1.0, 2.8]),
			"livre": 1.0,
		})
		var b := _bicos[i]
		_jeito(b.nucleo, 40.0, 3.0, 30.0, 0.0)
		_jeito(b.corpo, 31.0, 6.5, 38.0, 3.0)
		_jeito(b.brasa, 24.0, 13.0, 14.0, -7.0)
		_jeito(b.fumaca, 3.0, 35.0, 1.0, 3.2)
		(b.fumaca.process_material as ParticleProcessMaterial).color = Color("4a4240")
	if not _celular:
		_luz = OmniLight3D.new()
		_luz.light_color = Color("ff8a3c")
		_luz.omni_range = 13.0
		_luz.omni_attenuation = 1.3
		_luz.visible = false
		add_child(_luz)
	for par in [[_sopro, "chama_sopro", -3.0], [_acende, "chama_acende", -2.0], [_apaga, "chama_apaga", -6.0]]:
		var v: AudioStreamPlayer3D = par[0]
		v.stream = load("res://sons/%s.wav" % par[1])
		v.volume_db = par[2]
		v.unit_size = 12.0
		v.max_distance = 120.0
		v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		if _celular:
			v.attenuation_filter_db = 0.0
		v.bus = &"Mundo"
		add_child(v)
	var laco: AudioStreamWAV = _sopro.stream.duplicate()
	laco.loop_mode = AudioStreamWAV.LOOP_FORWARD
	laco.loop_end = int(laco.get_length() * laco.mix_rate)
	_sopro.stream = laco

static func _material(calor: float, opaca: float, estica: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	m.set_shader_parameter("ruido", RUIDO)
	m.set_shader_parameter("calor", calor)
	m.set_shader_parameter("opaca", opaca)
	m.set_shader_parameter("estica", estica)
	m.set_shader_parameter("longe", 1.0)
	return m

func _emissor(n: int, vida: float, junto: bool, mat: ShaderMaterial, tam: Array) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.amount = n
	g.lifetime = vida
	g.local_coords = junto
	g.emitting = false
	g.fixed_fps = 60
	g.draw_order = GPUParticles3D.DRAW_ORDER_REVERSE_LIFETIME
	g.visibility_aabb = AABB(Vector3.ONE * -16.0, Vector3.ONE * 32.0)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var placa := QuadMesh.new()
	placa.material = mat
	g.draw_pass_1 = placa
	var p := ParticleProcessMaterial.new()
	p.particle_flag_align_y = true
	p.lifetime_randomness = 0.25
	var curva := Curve.new()
	curva.max_value = maxf(tam[0], tam[1])
	curva.add_point(Vector2(0, tam[0]), 0.0, (tam[1] - tam[0]) * 1.3)
	curva.add_point(Vector2(1, tam[1]))
	var ct := CurveTexture.new()
	ct.curve = curva
	p.scale_curve = ct
	p.scale_min = 0.8
	p.scale_max = 1.2
	g.process_material = p
	add_child(g)
	return g

static func _jeito(g: GPUParticles3D, vel: float, abre: float, freio: float, sobe: float) -> void:
	var p: ParticleProcessMaterial = g.process_material
	p.initial_velocity_min = vel * 0.85
	p.initial_velocity_max = vel
	p.spread = abre
	p.damping_min = freio
	p.damping_max = freio
	p.gravity = Vector3(0, sobe, 0)
	g.set_meta("vel", vel)

## Chamado a cada passo enquanto o gatilho esta apertado. livres = quanto cada jato corre sem bater (m).
func soprar(centro: Vector3, bocas: Array, direcoes: Array, livres: Array) -> void:
	global_position = centro
	for i in _bicos.size():
		var b := _bicos[i]
		var boca: Vector3 = bocas[i] - centro
		var dir: Vector3 = direcoes[i]
		b.livre = lerpf(b.livre, clampf(livres[i] / alcance, 0.18, 1.0), 0.35)
		for nome in ["nucleo", "corpo", "brasa"]:
			var g: GPUParticles3D = b[nome]
			var p: ParticleProcessMaterial = g.process_material
			p.emission_shape_offset = boca
			p.direction = dir
			var v: float = g.get_meta("vel") * sqrt(b.livre) # para antes da parede
			p.initial_velocity_min = v * 0.85
			p.initial_velocity_max = v
			g.emitting = true
		b.fumaca.global_position = bocas[i] + dir * alcance * 0.75 * b.livre
		b.fumaca.emitting = true
	if _luz:
		_luz.global_position = (bocas[0] + bocas[1]) * 0.5 + direcoes[0] * alcance * 0.4 * _bicos[0].livre
		_luz.light_energy = randf_range(2.2, 3.4)
		_luz.visible = true
	if not ligado:
		ligado = true
		_acende.position = Vector3.UP
		_acende.play()
		_sopro.play(randf() * 2.0)

func acompanhar(centro: Vector3) -> void:
	global_position = centro

func parar() -> void:
	if not ligado:
		return
	ligado = false
	for b in _bicos:
		for nome in ["nucleo", "corpo", "brasa", "fumaca"]:
			b[nome].emitting = false
	_apaga.play()

func _process(delta: float) -> void:
	_volume = move_toward(_volume, 1.0 if ligado else 0.0, delta * (9.0 if ligado else 7.0))
	if _volume > 0.0:
		_sopro.volume_db = -3.0 + linear_to_db(_volume)
	elif _sopro.playing:
		_sopro.stop()
	if _luz and not ligado and _luz.visible:
		_luz.light_energy *= exp(-14.0 * delta)
		_luz.visible = _luz.light_energy > 0.05
