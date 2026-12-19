## Fogo agarrado na lataria de um carro que esta sendo queimado.
extends GPUParticles3D

const Chamas := preload("res://scripts/lanca_chamas.gd")
var _resta := 0.0

func _init() -> void:
	amount = 10 if preload("res://scripts/mobile.gd").ativo() else 22
	lifetime = 0.55
	local_coords = false
	emitting = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)
	var placa := QuadMesh.new()
	placa.material = Chamas._material(1.0, 0.95, 1.5)
	draw_pass_1 = placa
	var p := ParticleProcessMaterial.new()
	p.particle_flag_align_y = true
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.95, 0.35, 1.8)
	p.direction = Vector3.UP
	p.spread = 22.0
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 3.6
	p.gravity = Vector3(0, 3.0, 0)
	p.scale_min = 0.6
	p.scale_max = 1.35
	p.lifetime_randomness = 0.3
	process_material = p
	position.y = 1.1

func atear() -> void:
	_resta = 0.45
	emitting = true

func _process(delta: float) -> void:
	if _resta > 0.0:
		_resta -= delta
		if _resta <= 0.0 or get_parent().morto:
			_resta = 0.0
			emitting = false
