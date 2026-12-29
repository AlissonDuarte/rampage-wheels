## Escala 3D entre .75 e .80. UI permanece nativa. Sem alterar tick/controles/fisica.
extends Node

const Mobile := preload("res://scripts/mobile.gd")
const MIN := 0.75
const MAX := 0.8
const PASSO := 0.05
var _frames := 0
var _tempo_ms := 0.0
var _ultimo_us := 0
var _lentas := 0
var _rapidas := 0
var _espera := 6.0 # deixa a cena e os pipelines carregarem

func _ready() -> void:
	if not Mobile.ativo():
		set_process(false)
		return
	get_viewport().scaling_3d_scale = MIN # comeca leve e so sobe com folga
	get_tree().node_added.connect(_particula)
	# Somente emissores decorativos marcados explicitamente; nunca corta chamas/poderes.
	for n in get_tree().get_nodes_in_group("particulas_decorativas"):
		_particula(n)
	# No PC esta flag reproduz qualidade mobile, mas preserva perfil sem cap.
	if OS.has_feature("mobile"):
		Engine.max_fps = 60
	# Delta fixo nao permite avaliar termica/carga real durante benchmark.
	if "--fixed-fps" in OS.get_cmdline_args() or DisplayServer.get_name() == "headless":
		set_process(false)
	_ultimo_us = Time.get_ticks_usec()

var _decorativas: Array[WeakRef] = []
var _censo := 0.0

func _particula(n: Node) -> void:
	if n is GPUParticles3D and n.is_in_group("particulas_decorativas"):
		_decorativas.append(weakref(n))

func _physics_process(delta: float) -> void:
	if not Mobile.ativo():
		set_physics_process(false)
		return
	_censo -= delta
	if _censo > 0:
		return
	_censo = 0.25
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for i in range(_decorativas.size() - 1, -1, -1):
		var p: GPUParticles3D = _decorativas[i].get_ref()
		if p == null:
			_decorativas.remove_at(i)
			continue
		# Histerese: neve ocupa um volume de 140 m, anel/esfera sao pequenos.
		var alcance := 150.0 if p.amount >= 500 else (90.0 if p.emitting else 80.0)
		p.emitting = p.is_visible_in_tree() and p.global_position.distance_squared_to(camera.global_position) < alcance * alcance

## Janela de ~2 s: exige 2 lentas para reduzir, 6 folgadas para subir (histerese).
func avaliar(frame_ms: float, escala: float) -> float:
	_lentas = _lentas + 1 if frame_ms > 19.0 else 0
	_rapidas = _rapidas + 1 if frame_ms < 16.9 else 0
	if _lentas >= 2:
		_lentas = 0
		_rapidas = 0
		return maxf(MIN, snappedf(escala - PASSO, PASSO))
	if _rapidas >= 6:
		_lentas = 0
		_rapidas = 0
		return minf(MAX, snappedf(escala + PASSO, PASSO))
	return escala

func _process(delta: float) -> void:
	var agora := Time.get_ticks_usec()
	var ms := (agora - _ultimo_us) / 1000.0
	_ultimo_us = agora
	if get_tree().paused or ms > 250.0 or _espera > 0.0:
		_espera = maxf(0.0, _espera - delta)
		_frames = 0
		_tempo_ms = 0.0
		return
	_frames += 1
	_tempo_ms += ms
	if _tempo_ms < 2000.0:
		return
	var vp := get_viewport()
	var nova := avaliar(_tempo_ms / _frames, vp.scaling_3d_scale)
	if not is_equal_approx(nova, vp.scaling_3d_scale):
		vp.scaling_3d_scale = nova
		_espera = 2.0
	_frames = 0
	_tempo_ms = 0.0

func _notification(n: int) -> void:
	if n == NOTIFICATION_APPLICATION_RESUMED:
		_espera = 4.0
		_ultimo_us = Time.get_ticks_usec()
		_lentas = 0
		_rapidas = 0
