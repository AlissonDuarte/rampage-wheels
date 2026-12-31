## Explosao do foguete onde ele acerta: clarao, bola de fogo, estilhacos, faiscas, poeira e fumaca.
extends "res://scripts/explosao.gd"

const FIM := 5.0

func _ready() -> void:
	var clarao := _particulas(4, 0.16, 1.0, true, 6.0,
		[0.0, 0.4, 1.0], [Color(1, 1, 0.92), Color(1, 0.85, 0.45), Color(1, 0.4, 0, 0)])
	clarao.emission_sphere_radius = 0.2

	var fogo := _particulas(34, 0.75, 0.96, true, 2.3,
		[0.0, 0.25, 0.6, 1.0], [Color(1, 0.95, 0.6), Color(1, 0.55, 0.08), Color(0.7, 0.14, 0.0, 0.7), Color(0.1, 0, 0, 0)])
	fogo.emission_sphere_radius = 0.5
	fogo.direction = Vector3.UP
	fogo.spread = 90.0
	fogo.initial_velocity_min = 4.0
	fogo.initial_velocity_max = 11.0
	fogo.damping_min = 10.0
	fogo.damping_max = 16.0

	var fumaca := _particulas(40, 3.4, 0.85, false, 2.8,
		[0.0, 0.1, 0.45, 1.0], [Color(0.3, 0.14, 0.05, 0.0), Color(0.07, 0.055, 0.05, 0.92), Color(0.13, 0.12, 0.11, 0.65), Color(0.28, 0.27, 0.26, 0)])
	fumaca.emission_sphere_radius = 0.9
	fumaca.direction = Vector3.UP
	fumaca.spread = 70.0
	fumaca.initial_velocity_min = 1.5
	fumaca.initial_velocity_max = 6.0
	fumaca.damping_min = 2.0
	fumaca.damping_max = 3.5
	fumaca.gravity = Vector3(0.4, 1.6, 0.2)

	var poeira := _particulas(48, 1.3, 1.0, false, 1.7,
		[0.0, 0.15, 1.0], [Color(0.62, 0.5, 0.34, 0.0), Color(0.6, 0.48, 0.32, 0.75), Color(0.7, 0.6, 0.45, 0)])
	poeira.direction = Vector3(1, 0, 0)
	poeira.spread = 180.0
	poeira.flatness = 0.93
	poeira.initial_velocity_min = 9.0
	poeira.initial_velocity_max = 17.0
	poeira.damping_min = 13.0
	poeira.damping_max = 18.0

	var faisca := StandardMaterial3D.new()
	faisca.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	faisca.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	faisca.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	faisca.albedo_color = _tema(Color(1.0, 0.72, 0.28))
	_estilhacos(90, 0.55, Vector3(0.05, 1.1, 0.05), faisca, 18.0, 36.0, -16.0)
	var ferro := StandardMaterial3D.new()
	ferro.albedo_color = _tema(Color(0.09, 0.08, 0.08))
	ferro.metallic = 0.7
	ferro.roughness = 0.45
	_estilhacos(46, 1.7, Vector3(0.2, 0.46, 0.07), ferro, 8.0, 21.0, -24.0)

	_luz = OmniLight3D.new()
	_luz.position = Vector3(0, 1.6, 0)
	_luz.light_color = _tema(Color("ffb050"))
	_luz.omni_range = 22.0
	add_child(_luz)
	_queimado(0.45)
	get_tree().create_timer(FIM).timeout.connect(queue_free)

## Pedacos alongados que saem em todas as direcoes e apontam para onde voam.
func _estilhacos(quantos: int, vida: float, medida: Vector3, mat: Material, vmin: float, vmax: float, queda: float) -> void:
	var malha := BoxMesh.new()
	malha.size = medida
	malha.material = mat
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc.emission_sphere_radius = 0.3
	proc.direction = Vector3.UP
	proc.spread = 100.0
	proc.initial_velocity_min = vmin
	proc.initial_velocity_max = vmax
	proc.gravity = Vector3(0, queda, 0)
	proc.scale_min = 0.4
	proc.scale_max = 1.2
	var p := GPUParticles3D.new()
	p.amount = int(quantos * (0.5 if preload("res://scripts/mobile.gd").ativo() else 1.0))
	p.lifetime = vida
	p.one_shot = true
	p.explosiveness = 1.0
	p.randomness = 0.5
	p.draw_pass_1 = malha
	p.process_material = proc
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	p.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 50, 60))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0, 0.6, 0)
	add_child(p)

func _process(delta: float) -> void:
	_idade += delta
	_luz.light_energy = 26.0 * exp(-_idade * 7.0)
	if _marca:
		_marca.albedo_color.a = 0.8 * clampf((FIM - _idade) / 2.0, 0.0, 1.0)
