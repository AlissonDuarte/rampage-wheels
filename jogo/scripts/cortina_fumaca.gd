## Cortina de fumaça (dourada, 10 s): nuvem de baforadas em volta do carro, leve e contida.
## Segue o carro (local_coords) e reaproveita o shader de fumaça do lança-chamas. O anel deixa
## o miolo aberto de propósito: o dono continua vendo o próprio carro, e quem vê de fora perde a silhueta.
## 16 partículas no celular e 30 no PC; um emissor por carro, criado só quando a cortina é usada.
extends GPUParticles3D

const Chamas := preload("res://scripts/lanca_chamas.gd")
const QUANTOS_PC := 30
const QUANTOS_CELULAR := 16
const VIDA := 1.9

func _init(celular := preload("res://scripts/mobile.gd").ativo()) -> void:
	amount = QUANTOS_CELULAR if celular else QUANTOS_PC
	lifetime = VIDA
	local_coords = true
	emitting = false
	fixed_fps = 30
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw_order = GPUParticles3D.DRAW_ORDER_REVERSE_LIFETIME
	visibility_aabb = AABB(Vector3(-9.0, -3.0, -11.0), Vector3(18.0, 10.0, 22.0))
	var placa := QuadMesh.new()
	placa.material = Chamas._material(0.0, 0.46, 1.0)
	draw_pass_1 = placa
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_height = 1.7
	p.emission_ring_radius = 2.35
	p.emission_ring_inner_radius = 1.35
	p.emission_shape_offset = Vector3(0.0, 1.05, 0.0)
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.9
	p.damping_min = 0.8
	p.damping_max = 1.2
	p.gravity = Vector3(0.0, 0.35, 0.0)
	# as baforadas crescem enquanto sobem e somem no fim da vida (o shader cuida do alfa)
	var curva := Curve.new()
	curva.max_value = 1.7
	curva.add_point(Vector2(0.0, 0.75))
	curva.add_point(Vector2(1.0, 1.6))
	var textura := CurveTexture.new()
	textura.curve = curva
	p.scale_curve = textura
	p.scale_min = 1.3
	p.scale_max = 2.3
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
