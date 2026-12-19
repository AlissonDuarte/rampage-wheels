## Cortina de fumaça (dourada, 10 s): rastro de baforadas que o carro deixa para trás.
## As baforadas ficam no mundo (local_coords falso): andando, formam uma trilha atrás do carro;
## parado, vão se acumulando em volta dele até cobri-lo (quem vê de fora perde a silhueta).
## Reaproveita o shader de fumaça do lança-chamas. 48 partículas no celular e 90 no PC; um
## emissor por carro, criado só quando a cortina é usada.
extends GPUParticles3D

const Chamas := preload("res://scripts/lanca_chamas.gd")
const QUANTOS_PC := 90
const QUANTOS_CELULAR := 48
const VIDA := 4.0

func _init(celular := preload("res://scripts/mobile.gd").ativo()) -> void:
	amount = QUANTOS_CELULAR if celular else QUANTOS_PC
	lifetime = VIDA
	local_coords = false
	emitting = false
	fixed_fps = 30
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw_order = GPUParticles3D.DRAW_ORDER_REVERSE_LIFETIME
	# a trilha fica no mundo, longe do emissor: a caixa de visibilidade precisa ser grande
	visibility_aabb = AABB(Vector3(-70.0, -5.0, -70.0), Vector3(140.0, 25.0, 140.0))
	var placa := QuadMesh.new()
	placa.material = Chamas._material(0.0, 0.9, 1.0)
	draw_pass_1 = placa
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.3
	p.emission_shape_offset = Vector3(0.0, 1.0, 0.0)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.55
	p.damping_min = 0.6
	p.damping_max = 1.0
	p.gravity = Vector3(0.0, 0.18, 0.0)
	# as baforadas crescem enquanto envelhecem; o shader apaga o alfa no fim da vida
	var curva := Curve.new()
	curva.max_value = 1.8
	curva.add_point(Vector2(0.0, 0.7))
	curva.add_point(Vector2(1.0, 1.7))
	var textura := CurveTexture.new()
	textura.curve = curva
	p.scale_curve = textura
	p.scale_min = 2.3
	p.scale_max = 3.6
	p.lifetime_randomness = 0.2
	p.color = Color("d8d3cb")
	process_material = p

## Começa a soltar a nuvem (ou recomeça, se já estava soltando).
func soltar() -> void:
	restart()
	emitting = true

## Para de soltar; as baforadas que já saíram terminam de subir e sumir sozinhas.
func parar() -> void:
	emitting = false
