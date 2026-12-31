## Efeitos de batida e raspada: faiscas e som no ponto do contato, mais fortes quanto maior a pancada.
## Um punhado de nos e reaproveitado; nada e criado durante a partida.
extends Node3D

const JATOS := 6
const VOZES := 4

var _jatos: Array[GPUParticles3D] = []
var _vozes: Array[AudioStreamPlayer3D] = []
var _proximo := 0
var _voz := 0
var _batidas: Array[AudioStream] = []
var _raspas: Array[AudioStream] = []

func _ready() -> void:
	_batidas.append(load("res://sons/batida_carro.wav"))
	for n in range(1, 4):
		_raspas.append(load("res://sons/impacto_metal_%d.wav" % n))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	var risco := BoxMesh.new() # um traco comprido no sentido do voo
	risco.size = Vector3(0.035, 0.26, 0.035)
	risco.material = mat
	var cores := Gradient.new()
	cores.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	cores.colors = PackedColorArray([Color(1, 0.8, 0.3), Color(1, 0.45, 0.02), Color(0.55, 0.08, 0.0)])
	var rampa := GradientTexture1D.new()
	rampa.gradient = cores
	for i in JATOS:
		var proc := ParticleProcessMaterial.new()
		proc.particle_flag_align_y = true
		proc.spread = 55.0
		proc.gravity = Vector3(0, -22.0, 0)
		proc.damping_min = 1.0
		proc.damping_max = 3.0
		proc.scale_min = 0.5
		proc.scale_max = 1.3
		proc.color_ramp = rampa
		var p := GPUParticles3D.new()
		p.process_material = proc
		p.draw_pass_1 = risco
		p.amount = 14 if preload("res://scripts/mobile.gd").ativo() else 30
		p.lifetime = 0.4
		p.one_shot = true
		p.explosiveness = 0.92
		p.emitting = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-8, -5, -8), Vector3(16, 12, 16))
		add_child(p)
		_jatos.append(p)
	var movel: bool = preload("res://scripts/mobile.gd").ativo()
	var n_vozes := 2 if movel else VOZES
	for i in n_vozes:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 14.0
		v.max_distance = 130.0
		v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		if movel:
			v.attenuation_filter_db = 0.0
		add_child(v)
		_vozes.append(v)

## forca de 0 a 1. normal aponta para fora do obstaculo.
func batida(ponto: Vector3, normal: Vector3, forca: float) -> void:
	forca = clampf(forca, 0.05, 1.0)
	_soltar(ponto, normal + Vector3(0, 0.5, 0), 5.0 + 13.0 * forca, 0.35 + 0.65 * forca)
	_som(_batidas[0], ponto, linear_to_db(0.25 + 0.75 * forca) + 3.0, randf_range(0.92, 1.08) + 0.25 * (1.0 - forca))

## Lataria arrastando na parede: faiscas para tras do movimento.
func raspar(ponto: Vector3, rumo: Vector3, forca: float) -> void:
	forca = clampf(forca, 0.05, 1.0)
	_soltar(ponto, -rumo + Vector3(0, 0.35, 0), 4.0 + 9.0 * forca, 0.25 + 0.4 * forca)
	_som(_raspas.pick_random(), ponto, -14.0 + 8.0 * forca, randf_range(0.6, 0.85))

func _soltar(ponto: Vector3, direcao: Vector3, velocidade: float, quantas: float) -> void:
	var p := _jatos[_proximo]
	_proximo = (_proximo + 1) % JATOS
	var proc := p.process_material as ParticleProcessMaterial
	proc.direction = direcao.normalized()
	proc.initial_velocity_min = velocidade * 0.4
	proc.initial_velocity_max = velocidade
	p.amount_ratio = quantas
	p.global_position = ponto
	p.restart()
	p.emitting = true

func _som(som: AudioStream, ponto: Vector3, volume: float, tom: float) -> void:
	if _vozes.is_empty():
		return
	if preload("res://scripts/mobile.gd").ativo():
		var cam := get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_squared_to(ponto) > 130.0 * 130.0:
			return
	var v := _vozes[_voz]
	_voz = (_voz + 1) % _vozes.size()
	v.stream = som
	v.bus = &"Mundo" if AudioServer.get_bus_index("Mundo") >= 0 else &"Master"
	v.volume_db = volume
	v.pitch_scale = tom
	v.global_position = ponto
	v.play()
