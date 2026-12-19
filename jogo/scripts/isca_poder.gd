## Isca do poder Iscas: chama atencao de longe e atrai mira automatica e misseis dos rivais.
## Visual conforme proposta_vfx/ISCA.md (ART DIRECTOR) e sons conforme MIXAGEM.md (AUDIO DESIGNER):
## - bolha roxa #B45CFF (isca_poder.gdshader, 24x12), coluna de luz h=14 m (ate 70 m), anel fixo no chao (aura_poder.gdshader)
## - PC tambem tem nucleo branco-lilas e anel-onda expandindo (mobile omite para manter ~3-4 draw calls)
## - 1 GPUParticles3D de faiscas (8 PC / 5 mobile), sem luz dinamica, sem colisao nem vida
## - pop em 0.25 s, aviso nos ultimos 0.8 s (cintila), estouro em 0.12 s ao acabar ou gastar
extends Node3D

const Mobile := preload("res://scripts/mobile.gd")
const SHADER_ISCA := preload("res://shaders/isca_poder.gdshader")
const SHADER_AURA := preload("res://shaders/aura_poder.gdshader")
const SOM_POP := preload("res://sons/isca_pop.wav")
const SOM_ESTOURO := preload("res://sons/isca_estouro.wav")

const DURA := 4.0
const COR_ROXA := Color("b45cff")
const COR_CLARA := Color("e6c8ff")
const TEMPO_POP := 0.25
const TEMPO_AVISO := 0.8
const TEMPO_ESTOURO := 0.12
const ONDA_CICLO := 0.9
const ALCANCE_VIS := 70.0
const PARTICULAS_PC := 8
const PARTICULAS_MOVEL := 5

# Recursos imutaveis compartilhados entre todas as iscas.
static var _malha_bolha: SphereMesh
static var _malha_nucleo: SphereMesh
static var _malha_coluna: CylinderMesh
static var _malha_anel: QuadMesh
static var _malha_faisca: QuadMesh
static var _mat_nucleo: StandardMaterial3D
static var _mat_anel_fixo: ShaderMaterial
static var _mat_faiscas_proc: ParticleProcessMaterial
static var _mat_faiscas_draw: StandardMaterial3D

var dono: Node3D
var morto := false
var vida := 1.0
var vida_max := 1.0
var eh_isca := true
var idade := 0.0

var _mobile := false
var _estourando := false
var _t_estouro := 0.0
var _t_onda := 0.0

var _bolha: MeshInstance3D
var _nucleo: MeshInstance3D
var _coluna: MeshInstance3D
var _anel_fixo: MeshInstance3D
var _anel_onda: MeshInstance3D
var _faiscas: GPUParticles3D
var _mat_bolha: ShaderMaterial
var _mat_coluna: ShaderMaterial
var _mat_onda: ShaderMaterial

static func _garantir_recursos() -> void:
	if _malha_bolha != null:
		return
	_malha_bolha = SphereMesh.new()
	_malha_bolha.radius = 0.9
	_malha_bolha.height = 1.8
	_malha_bolha.radial_segments = 24
	_malha_bolha.rings = 12

	_malha_nucleo = SphereMesh.new()
	_malha_nucleo.radius = 0.35
	_malha_nucleo.height = 0.7
	_malha_nucleo.radial_segments = 12
	_malha_nucleo.rings = 6

	_malha_coluna = CylinderMesh.new()
	_malha_coluna.top_radius = 0.45
	_malha_coluna.bottom_radius = 0.45
	_malha_coluna.height = 14.0
	_malha_coluna.radial_segments = 14
	_malha_coluna.rings = 1
	_malha_coluna.cap_top = false
	_malha_coluna.cap_bottom = false

	_malha_anel = QuadMesh.new()
	_malha_anel.size = Vector2(1.0, 1.0)
	_malha_anel.orientation = PlaneMesh.FACE_Y

	_malha_faisca = QuadMesh.new()
	_malha_faisca.size = Vector2(0.14, 0.14)

	_mat_nucleo = StandardMaterial3D.new()
	_mat_nucleo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_nucleo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_nucleo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_nucleo.albedo_color = COR_CLARA

	_mat_anel_fixo = ShaderMaterial.new()
	_mat_anel_fixo.shader = SHADER_AURA
	_mat_anel_fixo.set_shader_parameter("cor", COR_ROXA)
	_mat_anel_fixo.set_shader_parameter("nivel", 1.0)
	_mat_anel_fixo.set_shader_parameter("visivel", 0.95)

	_mat_faiscas_draw = StandardMaterial3D.new()
	_mat_faiscas_draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_faiscas_draw.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_faiscas_draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mat_faiscas_draw.vertex_color_use_as_albedo = true
	_mat_faiscas_draw.albedo_color = Color.WHITE

	_mat_faiscas_proc = ParticleProcessMaterial.new()
	_mat_faiscas_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_mat_faiscas_proc.emission_sphere_radius = 0.9
	_mat_faiscas_proc.emission_shape_offset = Vector3(0.0, 0.9, 0.0)
	_mat_faiscas_proc.direction = Vector3.UP
	_mat_faiscas_proc.spread = 35.0
	_mat_faiscas_proc.initial_velocity_min = 1.1
	_mat_faiscas_proc.initial_velocity_max = 1.9
	_mat_faiscas_proc.gravity = Vector3.ZERO
	var grad := Gradient.new()
	grad.set_color(0, COR_CLARA)
	grad.set_color(1, Color(COR_ROXA.r, COR_ROXA.g, COR_ROXA.b, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	_mat_faiscas_proc.color_ramp = gt

static func _barramento() -> StringName:
	for b in ["Poderes", "Efeitos", "Mundo"]:
		if AudioServer.get_bus_index(b) >= 0:
			return StringName(b)
	return &"Master"

func _tocar_som(stream: AudioStream, vol_pc: float, vol_mob: float, no_pai := false) -> void:
	var v := AudioStreamPlayer3D.new()
	v.stream = stream
	v.volume_db = vol_mob if _mobile else vol_pc
	v.pitch_scale = randf_range(0.95, 1.05)
	v.unit_size = 9.0
	v.max_distance = 60.0
	v.max_db = 0.0
	v.bus = _barramento()
	v.finished.connect(v.queue_free)
	var alvo_pai: Node = get_parent() if (no_pai and get_parent() != null) else self
	alvo_pai.add_child(v)
	v.global_position = global_position + Vector3(0.0, 0.9, 0.0)
	v.play()

func _ready() -> void:
	_mobile = Mobile.ativo()
	_garantir_recursos()

	# Bolha principal (sempre).
	_mat_bolha = ShaderMaterial.new()
	_mat_bolha.shader = SHADER_ISCA
	_mat_bolha.set_shader_parameter("cor", COR_ROXA)
	_mat_bolha.set_shader_parameter("coluna", false)
	_mat_bolha.set_shader_parameter("forca", 0.0)
	_mat_bolha.set_shader_parameter("pisca", 0.0)
	_bolha = MeshInstance3D.new()
	_bolha.name = "Bolha"
	_bolha.mesh = _malha_bolha
	_bolha.material_override = _mat_bolha
	_bolha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolha.visibility_range_end = ALCANCE_VIS
	_bolha.position = Vector3(0.0, 0.9, 0.0)
	add_child(_bolha)

	# Coluna de luz vertical (sempre, visivel a 70 m).
	_mat_coluna = ShaderMaterial.new()
	_mat_coluna.shader = SHADER_ISCA
	_mat_coluna.set_shader_parameter("cor", COR_ROXA)
	_mat_coluna.set_shader_parameter("coluna", true)
	_mat_coluna.set_shader_parameter("forca", 0.0)
	_mat_coluna.set_shader_parameter("pisca", 0.0)
	_coluna = MeshInstance3D.new()
	_coluna.name = "Coluna"
	_coluna.mesh = _malha_coluna
	_coluna.material_override = _mat_coluna
	_coluna.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_coluna.visibility_range_end = ALCANCE_VIS
	_coluna.position = Vector3(0.0, 7.0, 0.0)
	add_child(_coluna)

	# Anel fixo no chao (reuso de aura_poder.gdshader).
	_anel_fixo = MeshInstance3D.new()
	_anel_fixo.name = "AnelFixo"
	_anel_fixo.mesh = _malha_anel
	_anel_fixo.material_override = _mat_anel_fixo
	_anel_fixo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_anel_fixo.visibility_range_end = ALCANCE_VIS
	_anel_fixo.position = Vector3(0.0, 0.08, 0.0)
	_anel_fixo.scale = Vector3(4.0, 1.0, 4.0)
	add_child(_anel_fixo)

	# Nucleo e anel-onda: somente no PC para manter ~3-4 draw calls no mobile.
	if not _mobile:
		_nucleo = MeshInstance3D.new()
		_nucleo.name = "Nucleo"
		_nucleo.mesh = _malha_nucleo
		_nucleo.material_override = _mat_nucleo
		_nucleo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_nucleo.visibility_range_end = ALCANCE_VIS
		_nucleo.position = Vector3(0.0, 0.9, 0.0)
		add_child(_nucleo)

		_mat_onda = ShaderMaterial.new()
		_mat_onda.shader = SHADER_AURA
		_mat_onda.set_shader_parameter("cor", COR_ROXA)
		_mat_onda.set_shader_parameter("nivel", 1.0)
		_mat_onda.set_shader_parameter("visivel", 1.0)
		_anel_onda = MeshInstance3D.new()
		_anel_onda.name = "AnelOnda"
		_anel_onda.mesh = _malha_anel
		_anel_onda.material_override = _mat_onda
		_anel_onda.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_anel_onda.visibility_range_end = ALCANCE_VIS
		_anel_onda.position = Vector3(0.0, 0.10, 0.0)
		add_child(_anel_onda)

	# Faiscas: 1 emissor leve (8 PC / 5 mobile).
	_faiscas = GPUParticles3D.new()
	_faiscas.name = "Faiscas"
	_faiscas.amount = PARTICULAS_MOVEL if _mobile else PARTICULAS_PC
	_faiscas.lifetime = 0.7
	_faiscas.local_coords = true
	_faiscas.fixed_fps = 30
	_faiscas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_faiscas.visibility_range_end = ALCANCE_VIS
	_faiscas.visibility_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5.0, 4.5, 5.0))
	_faiscas.process_material = _mat_faiscas_proc
	_faiscas.draw_pass_1 = _malha_faisca
	_faiscas.material_override = _mat_faiscas_draw
	_faiscas.emitting = true
	add_child(_faiscas)

	_tocar_som(SOM_POP, -12.0, -15.0, false)

func centro() -> Vector3:
	return global_position + Vector3(0.0, 0.9, 0.0)

## Marca como morta imediatamente (mira/misseis soltam) e faz o estouro de 0.12 s antes de remover.
func gastar() -> void:
	if _estourando:
		return
	morto = true
	_estourando = true
	_t_estouro = 0.0
	_faiscas.emitting = false
	_tocar_som(SOM_ESTOURO, -14.0, -17.0, true)

func draw_calls_estimados() -> int:
	return 4 if _mobile else 6 # bolha + coluna + anel_fixo + faiscas (+ nucleo + onda no PC)

func _process(delta: float) -> void:
	if _estourando:
		_t_estouro += delta
		var u := clampf(_t_estouro / TEMPO_ESTOURO, 0.0, 1.0)
		var esc := lerpf(1.0, 1.6, u)
		var forca := lerpf(1.4, 0.0, u)
		_bolha.scale = Vector3.ONE * esc
		_mat_bolha.set_shader_parameter("forca", forca)
		_mat_coluna.set_shader_parameter("forca", forca * 0.7)
		_anel_fixo.scale = Vector3.ONE * lerpf(4.0, 5.8, u)
		_anel_fixo.scale.y = 1.0
		if _nucleo:
			_nucleo.scale = Vector3.ONE * lerpf(1.0, 0.0, u)
		if _anel_onda:
			_anel_onda.visible = false
		if u >= 1.0:
			queue_free()
		return

	idade += delta
	var esc_bolha := 1.0
	var forca := 1.0
	var pisca := 0.0

	if idade < TEMPO_POP:
		var u := idade / TEMPO_POP
		if u < 0.55:
			var k := u / 0.55
			esc_bolha = lerpf(0.0, 1.25, k)
			forca = lerpf(0.0, 1.6, k)
		else:
			var k := (u - 0.55) / 0.45
			esc_bolha = lerpf(1.25, 1.0, k)
			forca = lerpf(1.6, 1.0, k)
		if _nucleo:
			_nucleo.scale = Vector3.ONE * (2.0 if idade < 0.1 else lerpf(2.0, 1.0, (idade - 0.1) / 0.15))
	elif idade >= DURA - TEMPO_AVISO:
		var u := clampf((idade - (DURA - TEMPO_AVISO)) / TEMPO_AVISO, 0.0, 1.0)
		esc_bolha = lerpf(1.0, 0.85, u)
		pisca = 1.0
		if _nucleo:
			_nucleo.scale = Vector3.ONE * (0.9 + 0.15 * sin(idade * 7.0)) * lerpf(1.0, 0.75, u)
	else:
		esc_bolha = 1.0 + 0.06 * sin(idade * 7.0)
		if _nucleo:
			_nucleo.scale = Vector3.ONE * (0.9 + 0.15 * sin(idade * 7.0))

	var y_bolha := 0.9 + sin(idade * 3.0) * 0.12
	_bolha.position.y = y_bolha
	_bolha.scale = Vector3.ONE * esc_bolha
	_mat_bolha.set_shader_parameter("forca", forca)
	_mat_bolha.set_shader_parameter("pisca", pisca)
	_mat_coluna.set_shader_parameter("forca", forca)
	_mat_coluna.set_shader_parameter("pisca", pisca)
	if _nucleo:
		_nucleo.position.y = y_bolha

	if _anel_onda:
		_t_onda = fmod(_t_onda + delta, ONDA_CICLO)
		var uo := _t_onda / ONDA_CICLO
		var d := lerpf(2.0, 7.0, uo)
		_anel_onda.scale = Vector3(d, 1.0, d)
		_mat_onda.set_shader_parameter("visivel", 1.0 - uo)

	if idade >= DURA and not morto:
		gastar()
