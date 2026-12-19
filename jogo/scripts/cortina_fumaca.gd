## Cortina de fumaça (dourada, 10 s): muro/domo denso estilo PUBG/DayZ conforme proposta_vfx/CORTINA_FUMACA.md.
## Sprite sheet 2x2 pré-iluminado (fumaca_cortina.png), malha octogonal (corta ~29% de cantos transparentes),
## shader blend_premul_alpha (compatível com Forward Mobile e Forward+), 0 luzes/sombras/depth_texture.
extends GPUParticles3D

const SH := preload("res://shaders/cortina_fumaca.gdshader")
const TEX := preload("res://texturas/chama_ruido.png")

const QUANTOS_PC := 132
const QUANTOS_CELULAR := 34
const VIDA_PC := 6.4
const VIDA_CELULAR := 5.4
const ALCANCE_PC := 140.0
const ALCANCE_CELULAR := 85.0

static var _malha_octo: ArrayMesh

static func _garantir_octogono() -> ArrayMesh:
	if _malha_octo != null:
		return _malha_octo
	# Octógono unitário 1x1 m (8 lados, 6 triângulos, UV 0..1) — corta ~29% dos cantos vazios do quad.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.5
	var n := 8
	for i in n:
		var a0 := TAU * (i + 0.5) / n
		var a1 := TAU * (i + 1.5) / n
		var p0 := Vector2(cos(a0), sin(a0)) * r
		var p1 := Vector2(cos(a1), sin(a1)) * r
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3.ZERO)
		st.set_uv(Vector2(0.5 + p0.x, 0.5 - p0.y))
		st.add_vertex(Vector3(p0.x, p0.y, 0.0))
		st.set_uv(Vector2(0.5 + p1.x, 0.5 - p1.y))
		st.add_vertex(Vector3(p1.x, p1.y, 0.0))
	_malha_octo = st.commit()
	return _malha_octo

func _init(celular := preload("res://scripts/mobile.gd").ativo()) -> void:
	amount = QUANTOS_CELULAR if celular else QUANTOS_PC
	lifetime = VIDA_CELULAR if celular else VIDA_PC
	local_coords = false
	emitting = false
	fixed_fps = 30
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	visibility_aabb = AABB(Vector3(-90.0, -5.0, -90.0), Vector3(180.0, 30.0, 180.0))
	var alcance := ALCANCE_CELULAR if celular else ALCANCE_PC
	visibility_range_end = alcance + 5.0
	visibility_range_end_margin = 16.0

	var mat := ShaderMaterial.new()
	mat.shader = SH
	mat.set_shader_parameter("ruido", TEX)
	mat.set_shader_parameter("alcance_lod", alcance)
	mat.set_shader_parameter("teto_tela", 0.60 if celular else 0.92)
	mat.set_shader_parameter("opacidade", 0.96 if celular else 0.93)
	mat.set_shader_parameter("tom_dourado", 0.18)
	var malha := _garantir_octogono()
	draw_pass_1 = malha
	material_override = mat

	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(1.5, 0.35, 2.2)
	p.emission_shape_offset = Vector3(0.0, 0.75, 0.45)
	p.direction = Vector3(0.0, 0.32, 0.0)
	p.spread = 180.0
	p.flatness = 0.65
	p.initial_velocity_min = 2.6
	p.initial_velocity_max = 4.8
	p.damping_min = 1.3
	p.damping_max = 2.1
	p.gravity = Vector3(0.0, 0.55, 0.0)
	p.inherit_velocity_ratio = 0.16
	var curva := Curve.new()
	curva.max_value = 2.0
	curva.add_point(Vector2(0.0, 0.60 if celular else 0.55))
	curva.add_point(Vector2(0.38, 1.40 if celular else 1.35))
	curva.add_point(Vector2(1.0, 1.90 if celular else 1.85))
	var textura := CurveTexture.new()
	textura.curve = curva
	p.scale_curve = textura
	p.scale_min = 5.6 if celular else 4.6
	p.scale_max = 8.0 if celular else 6.8
	p.lifetime_randomness = 0.18
	p.color = Color(1.0, 1.0, 1.0, 1.0)
	process_material = p

## Começa a soltar a nuvem (ou recomeça, se já estava soltando).
func soltar() -> void:
	restart()
	emitting = true

## Para de soltar; as baforadas que já saíram terminam de subir e sumir sozinhas.
func parar() -> void:
	emitting = false
