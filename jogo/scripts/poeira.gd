## Poeira que os pneus levantam quando um carro roda sem controle.
extends GPUParticles3D

const Chamas := preload("res://scripts/lanca_chamas.gd")

func _init() -> void:
	amount = 12 if preload("res://scripts/mobile.gd").ativo() else 26
	lifetime = 0.9
	local_coords = false
	emitting = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_aabb = AABB(Vector3.ONE * -12.0, Vector3.ONE * 24.0)
	var placa := QuadMesh.new()
	placa.material = Chamas._material(0.0, 0.62, 1.0)
	draw_pass_1 = placa
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(1.0, 0.1, 1.7)
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.2
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.gravity = Vector3(0, 1.0, 0)
	p.scale_min = 0.9
	p.scale_max = 2.4
	p.lifetime_randomness = 0.3
	p.color = Color("c99b6d")
	process_material = p
	position.y = 0.3
