## Animacao de coleta e recusa de esferas de poder (spec proposta_vfx/COLETA.md).
## Pool fixo de 3 slots pre-criados (0 draw calls em repouso, zero alocacao por frame).
## Reusa aura_poder.gdshader e isca_poder.gdshader; sem luz dinamica e sem texturas novas.
extends Node3D

const Mobile := preload("res://scripts/mobile.gd")
const Poderes := preload("res://scripts/poderes.gd")
const SHADER_AURA := preload("res://shaders/aura_poder.gdshader")
const SHADER_ISCA := preload("res://shaders/isca_poder.gdshader")
const SOM_COLETA := preload("res://sons/esfera_coleta.wav")
const SOM_RECUSA := preload("res://sons/esfera_recusa.wav")

const SLOTS := 3
const ALCANCE_BOT_MOVEL := 45.0
const ALCANCE_BOT_PC := 65.0
const ALCANCE_RECUSA_MOVEL := 30.0
const ALCANCE_RECUSA_PC := 45.0
const PARTICULAS_PC := 10
const PARTICULAS_MOVEL := 6

# Variacao opcional de tom por categoria (semitons).
const PITCH_CATEGORIA := {
	"azul": 0.944, # -1 st
	"vermelho": 1.0, # 0 st
	"verde": 1.059, # +1 st
	"roxo": 0.891, # -2 st
	"dourado": 1.122, # +2 st
}

var _mobile := false
var _slots: Array[Dictionary] = []
var _proximo := 0
var _recusas: Array[Dictionary] = [] # {vis, pos_base, esc_base, dir, lat, t, dur}
var _malha_anel: QuadMesh
var _malha_esfera: SphereMesh
var _malha_faisca: BoxMesh
var _ativos_pico := 0

func _ready() -> void:
	name = "EfeitoColeta"
	_mobile = Mobile.ativo()
	_malha_anel = QuadMesh.new()
	_malha_anel.size = Vector2(1.0, 1.0)
	_malha_anel.orientation = PlaneMesh.FACE_Y
	_malha_esfera = SphereMesh.new()
	_malha_esfera.radius = 1.0
	_malha_esfera.height = 2.0
	_malha_esfera.radial_segments = 16
	_malha_esfera.rings = 8
	_malha_faisca = BoxMesh.new()
	_malha_faisca.size = Vector3(0.05, 0.24, 0.05)

	for i in SLOTS:
		var mat_anel := ShaderMaterial.new()
		mat_anel.shader = SHADER_AURA
		mat_anel.set_shader_parameter("nivel", 1.0)
		mat_anel.set_shader_parameter("visivel", 0.0)
		var anel := MeshInstance3D.new()
		anel.mesh = _malha_anel
		anel.material_override = mat_anel
		anel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		anel.visible = false
		add_child(anel)

		var mat_esf := ShaderMaterial.new()
		mat_esf.shader = SHADER_ISCA
		mat_esf.set_shader_parameter("coluna", false)
		mat_esf.set_shader_parameter("pisca", 0.0)
		mat_esf.set_shader_parameter("forca", 1.0)
		var esf := MeshInstance3D.new()
		esf.mesh = _malha_esfera
		esf.material_override = mat_esf
		esf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		esf.visible = false
		add_child(esf)

		var proc := ParticleProcessMaterial.new()
		proc.particle_flag_align_y = true
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINT
		proc.direction = Vector3.UP
		proc.spread = 80.0
		proc.initial_velocity_min = 5.0
		proc.initial_velocity_max = 9.0
		proc.gravity = Vector3(0.0, -14.0, 0.0)
		var draw_mat := StandardMaterial3D.new()
		draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		draw_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		draw_mat.vertex_color_use_as_albedo = true
		draw_mat.albedo_color = Color.WHITE
		var faiscas := GPUParticles3D.new()
		faiscas.amount = PARTICULAS_MOVEL if _mobile else PARTICULAS_PC
		faiscas.lifetime = 0.32
		faiscas.one_shot = true
		faiscas.explosiveness = 0.95
		faiscas.emitting = false
		faiscas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		faiscas.visibility_aabb = AABB(Vector3(-4, -3, -4), Vector3(8, 7, 8))
		faiscas.process_material = proc
		faiscas.draw_pass_1 = _malha_faisca
		faiscas.material_override = draw_mat
		faiscas.visible = false
		add_child(faiscas)

		_slots.append({
			"ativo": false, "bot": false, "t": 0.0, "origem": Vector3.ZERO, "raio": 0.9,
			"cor": Color.WHITE, "dourada": false, "carro": null, "anel": anel, "mat_anel": mat_anel,
			"esf": esf, "mat_esf": mat_esf, "faiscas": faiscas, "proc": proc,
		})

static func _barramento() -> StringName:
	for b in ["Poderes", "Efeitos", "Mundo"]:
		if AudioServer.get_bus_index(b) >= 0:
			return StringName(b)
	return &"Master"

func _tocar_som(stream: AudioStream, pos: Vector3, vol_db: float, pitch: float, max_dist := 60.0) -> void:
	var v := AudioStreamPlayer3D.new()
	v.stream = stream
	v.volume_db = vol_db
	v.pitch_scale = pitch
	v.unit_size = 9.0
	v.max_distance = max_dist
	v.bus = _barramento()
	v.finished.connect(v.queue_free)
	add_child(v)
	v.global_position = pos
	v.play()

func ativos() -> int:
	var n := 0
	for s in _slots:
		if s.ativo:
			n += 1
	return n

func recusas_ativas() -> int:
	return _recusas.size()

func draw_calls_pico() -> int:
	return _ativos_pico

func coletar(origem: Vector3, raio: float, categoria: String, cor: Color, carro: Node3D, eh_bot: bool) -> void:
	var cam := get_viewport().get_camera_3d()
	if eh_bot and cam != null:
		var lim := ALCANCE_BOT_MOVEL if _mobile else ALCANCE_BOT_PC
		if cam.global_position.distance_to(origem) > lim or Poderes.oculto_para(carro, cam.global_position):
			return

	var slot: Dictionary = _slots[_proximo]
	_proximo = (_proximo + 1) % SLOTS
	slot.ativo = true
	slot.bot = eh_bot
	slot.t = 0.0
	slot.origem = origem
	slot.raio = raio
	slot.cor = cor
	slot.dourada = (categoria == Poderes.DOURADO)
	slot.carro = carro

	var anel: MeshInstance3D = slot.anel
	anel.visible = true
	anel.global_position = Vector3(origem.x, origem.y - raio * 0.4, origem.z)
	var ma: ShaderMaterial = slot.mat_anel
	ma.set_shader_parameter("cor", cor)
	ma.set_shader_parameter("nivel", 1.0)
	ma.set_shader_parameter("visivel", 0.65 if eh_bot else 1.0)

	var esf: MeshInstance3D = slot.esf
	esf.visible = true
	esf.global_position = origem
	var me: ShaderMaterial = slot.mat_esf
	me.set_shader_parameter("cor", cor)
	me.set_shader_parameter("forca", 1.0 if eh_bot else 1.6)

	var faiscas: GPUParticles3D = slot.faiscas
	if not eh_bot:
		var proc: ParticleProcessMaterial = slot.proc
		var grad := Gradient.new()
		grad.set_color(0, cor.lightened(0.55))
		grad.add_point(0.55, cor)
		grad.set_color(grad.get_point_count() - 1, Color(cor.r, cor.g, cor.b, 0.0))
		var gt := GradientTexture1D.new()
		gt.gradient = grad
		proc.color_ramp = gt
		faiscas.global_position = origem
		faiscas.visible = true
		faiscas.restart()
		faiscas.emitting = true
	else:
		faiscas.emitting = false
		faiscas.visible = false

	var pitch: float = float(PITCH_CATEGORIA.get(categoria, 1.0))
	if eh_bot:
		_tocar_som(SOM_COLETA, origem, (-18.0 if _mobile else -16.0), pitch, 45.0)
	else:
		_tocar_som(SOM_COLETA, origem, (-12.0 if _mobile else -10.0), pitch, 60.0)
		var aura := carro.get_node_or_null("AuraPoder") if carro else null
		if aura and aura.has_method("pulso_coleta"):
			aura.pulso_coleta(false)
	if eh_bot:
		var aura_b := carro.get_node_or_null("AuraPoder") if carro else null
		if aura_b and aura_b.has_method("pulso_coleta"):
			aura_b.pulso_coleta(true)

	_ativos_pico = maxi(_ativos_pico, 2 if eh_bot else 3)

func recusar(orb_no: Node3D, raio: float, carro: Node3D, eh_bot: bool) -> void:
	if orb_no == null or orb_no.get_child_count() == 0:
		return
	var cam := get_viewport().get_camera_3d()
	if eh_bot and cam != null:
		var lim := ALCANCE_RECUSA_MOVEL if _mobile else ALCANCE_RECUSA_PC
		if cam.global_position.distance_to(orb_no.global_position) > lim:
			return
	var vis := orb_no.get_child(0) as Node3D
	if vis == null:
		return
	# Cancela tremida anterior no mesmo no para preservar pos_base/esc_base exatos.
	var s := raio * 0.6
	var pos_base := Vector3(0.0, -0.6 * s, 0.0)
	var esc_base := Vector3.ONE * s
	for k in range(_recusas.size() - 1, -1, -1):
		if _recusas[k].vis == vis:
			pos_base = _recusas[k].pos_base
			esc_base = _recusas[k].esc_base
			_recusas.remove_at(k)
	var d: Vector3 = orb_no.global_position - carro.global_position
	d.y = 0.0
	var dir := d.normalized() if d.length_squared() > 0.001 else Vector3.FORWARD
	var lat := Vector3(-dir.z, 0.0, dir.x)
	_recusas.append({"vis": vis, "pos_base": pos_base, "esc_base": esc_base, "dir": dir, "lat": lat, "t": 0.0, "dur": 0.28})
	if not eh_bot:
		_tocar_som(SOM_RECUSA, orb_no.global_position, (-16.0 if _mobile else -14.0), randf_range(0.97, 1.03), 60.0)

func _process(delta: float) -> void:
	for s in _slots:
		if not s.ativo:
			continue
		s.t += delta
		var t: float = s.t
		var eh_bot: bool = s.bot
		var r: float = s.raio
		var origem: Vector3 = s.origem
		var anel: MeshInstance3D = s.anel
		var ma: ShaderMaterial = s.mat_anel
		var esf: MeshInstance3D = s.esf
		var faiscas: GPUParticles3D = s.faiscas

		var dur_anel := 0.22 if eh_bot else 0.30
		if t < dur_anel:
			var u := t / dur_anel
			var ue := 1.0 - (1.0 - u) * (1.0 - u)
			var esc_fim := (2.2 if eh_bot else (4.2 if s.dourada else 3.6)) * r
			var esc := lerpf(0.8 * r, esc_fim, ue)
			anel.scale = Vector3(esc, 1.0, esc)
			ma.set_shader_parameter("visivel", (0.65 if eh_bot else 1.0) * (1.0 - u))
		else:
			anel.visible = false

		var car: Node3D = s.carro
		var destino: Vector3 = car.centro() if is_instance_valid(car) else origem
		if eh_bot:
			if t < 0.24:
				var u := t / 0.24
				esf.global_position = origem.lerp(destino, u)
				esf.scale = Vector3.ONE * lerpf(0.75 * r, 0.15 * r, u)
			else:
				esf.visible = false
				s.ativo = false
		else:
			if t < 0.10:
				var u := t / 0.10
				esf.global_position = origem + Vector3(0.0, 0.55 * u, 0.0)
				esf.rotation.y += 10.0 * delta
				esf.scale = Vector3(0.9, 1.18, 0.9) * r * lerpf(0.8, 1.0, u)
			elif t < 0.34:
				var u := (t - 0.10) / 0.24
				var ue := u * u # ease in
				var p0 := origem + Vector3(0.0, 0.55, 0.0)
				var pc := (p0 + destino) * 0.5 + Vector3(0.0, 1.1, 0.0)
				esf.global_position = (1.0 - ue) * (1.0 - ue) * p0 + 2.0 * (1.0 - ue) * ue * pc + ue * ue * destino
				esf.rotation.y += 10.0 * delta
				esf.scale = Vector3.ONE * lerpf(0.95 * r, 0.18 * r, ue)
			else:
				esf.visible = false
			if t >= 0.42:
				faiscas.visible = false
				s.ativo = false

	for k in range(_recusas.size() - 1, -1, -1):
		var rec: Dictionary = _recusas[k]
		var vis: Node3D = rec.vis
		if not is_instance_valid(vis):
			_recusas.remove_at(k)
			continue
		rec.t += delta
		var u := clampf(rec.t / float(rec.dur), 0.0, 1.0)
		if u >= 1.0:
			vis.position = rec.pos_base
			vis.scale = rec.esc_base
			_recusas.remove_at(k)
			continue
		var env := 1.0 - u
		vis.position = rec.pos_base + rec.dir * (0.14 * env) + rec.lat * (sin(u * TAU * 2.5) * 0.11 * env)
		if rec.t < 0.07:
			vis.scale = rec.esc_base * Vector3(1.08, 0.88, 1.08)
		else:
			vis.scale = rec.esc_base
