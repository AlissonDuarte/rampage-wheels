## Animacao de coleta (succao) e recusa de esferas de poder.
## Opcao 1 (succao): a propria esfera (3 tons + espiral + Fresnel) deforma em funil elastico,
## acompanha o carro em movimento sem sumir atras da camera e mergulha no veiculo com anel de
## implosao/absorcao e filetes convergentes em MultiMesh (zero alocacao por coleta ou por quadro).
## Pool fixo de 3 slots (0 draw calls em repouso; pico <=3 jogador, <=2 bot perto, 0 bot longe).
extends Node3D

const Mobile := preload("res://scripts/mobile.gd")
const Poderes := preload("res://scripts/poderes.gd")
const SHADER_SUCCAO := preload("res://shaders/coleta_succao.gdshader")
const SHADER_ANEL := preload("res://shaders/coleta_anel.gdshader")
const SOM_COLETA := preload("res://sons/esfera_coleta.wav")
const SOM_RECUSA := preload("res://sons/esfera_recusa.wav")

const SLOTS := 3
const ALCANCE_BOT_MOVEL := 45.0
const ALCANCE_BOT_PC := 65.0
const ALCANCE_RECUSA_MOVEL := 30.0
const ALCANCE_RECUSA_PC := 45.0
const FIOS_PC := 12
const FIOS_MOVEL := 8

# Escala real do no Surface em efeitos.gd: SphereMesh(r=2.0) * (raio * 0.6) = 1.2 * raio.
const RAIO_VISUAL_FATOR := 1.2

# Variacao opcional de tom por categoria (semitons).
const PITCH_CATEGORIA := {
	"azul": 0.944, # -1 st
	"vermelho": 1.0, # 0 st
	"verde": 1.059, # +1 st
	"roxo": 0.891, # -2 st
	"dourado": 1.122, # +2 st
}

@export_group("Succao")
@export_range(0.25, 0.80, 0.01) var duracao_jogador := 0.52
@export_range(0.18, 0.45, 0.01) var duracao_bot := 0.30
@export_range(0.8, 3.0, 0.05) var intensidade_emissao := 1.20
@export_range(0.5, 8.0, 0.1) var velocidade_fluxo := 2.8
@export_range(1.0, 6.0, 0.1) var escala_ruido := 3.1
@export_range(1.0, 5.0, 0.1) var potencia_fresnel := 2.6
@export_range(0.0, 5.0, 0.1) var forca_torcao := 2.8

@export_group("Camadas (Diagnostico)")
@export var camada_esfera := true
@export var camada_anel := true
@export var camada_fluxo := true

var _mobile := false
var _qtd_fios := FIOS_PC
var _slots: Array[Dictionary] = []
var _proximo := 0
var _recusas: Array[Dictionary] = [] # {vis, pos_base, esc_base, dir, lat, t, dur}
var _fios_cfg: Array[Dictionary] = [] # parametros deterministicos por filete (zero alocacao)
var _malha_anel: QuadMesh
var _malha_esfera: SphereMesh
var _malha_fio: ArrayMesh
var _mat_fio: StandardMaterial3D
var _som_recusa: AudioStreamPlayer3D
var _ativos_pico := 0

func _ready() -> void:
	name = "EfeitoColeta"
	_mobile = Mobile.ativo()
	_qtd_fios = FIOS_MOVEL if _mobile else FIOS_PC

	_malha_anel = QuadMesh.new()
	_malha_anel.size = Vector2(1.0, 1.0)
	_malha_anel.orientation = PlaneMesh.FACE_Z

	_malha_esfera = SphereMesh.new()
	_malha_esfera.radius = 1.0
	_malha_esfera.height = 2.0
	_malha_esfera.radial_segments = 18 if _mobile else 24
	_malha_esfera.rings = 10 if _mobile else 12

	_malha_fio = _criar_malha_fio()

	_mat_fio = StandardMaterial3D.new()
	_mat_fio.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_fio.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_mat_fio.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_fio.vertex_color_use_as_albedo = true
	_mat_fio.disable_fog = true
	_mat_fio.albedo_color = Color.WHITE

	# Configuracao deterministica dos filetes espirais (espalhados em torno da esfera original).
	for k in _qtd_fios:
		var frac := float(k) / float(_qtd_fios)
		_fios_cfg.append({
			"ang0": frac * TAU + 0.35 * sin(float(k) * 2.3),
			"elev": lerpf(-0.55, 0.85, fposmod(float(k) * 0.6180339, 1.0)),
			"atraso": lerpf(0.0, 0.12, fposmod(float(k) * 0.381966, 1.0)),
			"giro": (1.0 if k % 2 == 0 else -1.0) * lerpf(4.6, 7.2, frac),
			"raio_mul": lerpf(1.25, 1.85, fposmod(float(k) * 0.754877, 1.0)),
			"esc": lerpf(1.0, 1.55, fposmod(float(k) * 0.56984, 1.0)),
			"tom": k % 3,
		})

	var bus := _barramento()
	_som_recusa = _criar_audio(SOM_RECUSA, bus)
	add_child(_som_recusa)

	for i in SLOTS:
		var mat_anel := ShaderMaterial.new()
		mat_anel.shader = SHADER_ANEL
		mat_anel.set_shader_parameter("opacidade", 0.0)
		mat_anel.set_shader_parameter("modo", 0.0)
		var anel := MeshInstance3D.new()
		anel.mesh = _malha_anel
		anel.material_override = mat_anel
		anel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		anel.custom_aabb = AABB(Vector3(-4.0, -4.0, -4.0), Vector3(8.0, 8.0, 8.0))
		anel.visible = false
		add_child(anel)

		var mat_esf := ShaderMaterial.new()
		mat_esf.shader = SHADER_SUCCAO
		mat_esf.set_shader_parameter("emissao", intensidade_emissao)
		mat_esf.set_shader_parameter("velocidade", velocidade_fluxo)
		mat_esf.set_shader_parameter("escala_ruido", escala_ruido)
		mat_esf.set_shader_parameter("potencia_fresnel", potencia_fresnel)
		mat_esf.set_shader_parameter("torcao", forca_torcao)
		var esf := MeshInstance3D.new()
		esf.mesh = _malha_esfera
		esf.material_override = mat_esf
		esf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		esf.custom_aabb = AABB(Vector3(-3.0, -3.0, -7.0), Vector3(6.0, 6.0, 10.0))
		esf.visible = false
		add_child(esf)

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _malha_fio
		mm.instance_count = _qtd_fios
		var zero_tr := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
		for k in _qtd_fios:
			mm.set_instance_transform(k, zero_tr)
			mm.set_instance_color(k, Color.WHITE)
		var fluxo := MultiMeshInstance3D.new()
		fluxo.multimesh = mm
		fluxo.material_override = _mat_fio
		fluxo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fluxo.custom_aabb = AABB(Vector3(-9.0, -6.0, -9.0), Vector3(18.0, 12.0, 18.0))
		fluxo.visible = false
		add_child(fluxo)

		var som := _criar_audio(SOM_COLETA, bus)
		add_child(som)

		_slots.append({
			"ativo": false, "bot": false, "t": 0.0, "dur": duracao_jogador,
			"origem": Vector3.ZERO, "ancora": Vector3.ZERO, "alvo_ant": Vector3.ZERO,
			"raio": 0.9, "cor": Color.WHITE, "dourada": false, "carro": null,
			"pulso_disparado": false, "anel_absorcao": false,
			"anel": anel, "mat_anel": mat_anel,
			"esf": esf, "mat_esf": mat_esf,
			"fluxo": fluxo, "mm": mm,
			"som": som,
		})

## Losango fino de 8 triangulos orientado em -Z (aponta na direcao do movimento).
static func _criar_malha_fio() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ponta := Vector3(0.0, 0.0, -0.52)
	var cauda := Vector3(0.0, 0.0, 0.36)
	var anel := [
		Vector3(0.0, 0.135, -0.06),
		Vector3(0.135, 0.0, -0.06),
		Vector3(0.0, -0.135, -0.06),
		Vector3(-0.135, 0.0, -0.06),
	]
	for i in 4:
		var a: Vector3 = anel[i]
		var b: Vector3 = anel[(i + 1) % 4]
		st.add_vertex(ponta)
		st.add_vertex(b)
		st.add_vertex(a)
		st.add_vertex(cauda)
		st.add_vertex(a)
		st.add_vertex(b)
	st.generate_normals()
	return st.commit()

static func _criar_audio(stream: AudioStream, bus: StringName) -> AudioStreamPlayer3D:
	var v := AudioStreamPlayer3D.new()
	v.stream = stream
	v.unit_size = 9.0
	v.max_distance = 60.0
	v.bus = bus
	return v

static func _barramento() -> StringName:
	for b in ["Poderes", "Efeitos", "Mundo"]:
		if AudioServer.get_bus_index(b) >= 0:
			return StringName(b)
	return &"Master"

static func _alvo_carro(car: Node3D, fallback: Vector3) -> Vector3:
	if not is_instance_valid(car):
		return fallback
	var c: Vector3 = car.centro() if car.has_method("centro") else (car.global_position + Vector3(0.0, 1.0, 0.0))
	var h_extra := 0.45
	if car.get("MODELOS") != null and car.get("modelo") != null:
		var idx: int = int(car.modelo)
		if idx >= 0 and idx < car.MODELOS.size():
			h_extra = float(car.MODELOS[idx].get("raio_corpo", 1.0)) * 0.48
	var desvio: Variant = car.get("desvio_visual")
	if desvio is Vector3:
		c += desvio
	return c + Vector3(0.0, h_extra, 0.0)

static func _olhar_seguro(dir: Vector3) -> Basis:
	if dir.length_squared() < 0.00001:
		return Basis.IDENTITY
	var dn := dir.normalized()
	var cima := Vector3.RIGHT if absf(dn.y) > 0.95 else Vector3.UP
	return Basis.looking_at(dn, cima)

func _exit_tree() -> void:
	if _som_recusa:
		_som_recusa.stop()
	for s in _slots:
		var v: AudioStreamPlayer3D = s.som
		if is_instance_valid(v):
			v.stop()

func _tocar_som_pool(v: AudioStreamPlayer3D, pos: Vector3, vol_db: float, pitch: float, max_dist := 60.0) -> void:
	v.stop()
	v.volume_db = vol_db
	v.pitch_scale = pitch
	v.max_distance = max_dist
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

	var alvo0 := _alvo_carro(carro, origem)
	var dourada := (categoria == Poderes.DOURADO)
	var cor_pri := cor.lightened(0.32)
	var cor_ter := cor.darkened(0.50)

	slot.ativo = true
	slot.bot = eh_bot
	slot.t = 0.0
	slot.dur = duracao_bot if eh_bot else duracao_jogador
	slot.origem = origem
	slot.ancora = origem
	slot.alvo_ant = alvo0
	slot.raio = raio
	slot.cor = cor
	slot.dourada = dourada
	slot.carro = carro
	slot.pulso_disparado = false
	slot.anel_absorcao = false

	# Camada 1: propria esfera (mesmo tamanho visual 1.2*raio e 3 tons de efeitos.gd)
	var esf: MeshInstance3D = slot.esf
	var r_vis := raio * RAIO_VISUAL_FATOR
	esf.visible = camada_esfera
	esf.global_position = origem
	esf.global_basis = _olhar_seguro(alvo0 - origem) * Basis.from_scale(Vector3.ONE * r_vis)
	var me: ShaderMaterial = slot.mat_esf
	me.set_shader_parameter("cor_primaria", cor_pri)
	me.set_shader_parameter("cor_secundaria", cor)
	me.set_shader_parameter("cor_terciaria", cor_ter)
	me.set_shader_parameter("emissao", intensidade_emissao * (0.95 if eh_bot else (1.15 if dourada else 1.0)))
	me.set_shader_parameter("velocidade", velocidade_fluxo)
	me.set_shader_parameter("escala_ruido", escala_ruido)
	me.set_shader_parameter("potencia_fresnel", potencia_fresnel)
	me.set_shader_parameter("torcao", forca_torcao)
	me.set_shader_parameter("estica", 0.0)
	me.set_shader_parameter("alcance_ponta", 0.0)
	me.set_shader_parameter("cauda_extra", 0.0)
	me.set_shader_parameter("pulso", 0.0)
	me.set_shader_parameter("erodir", 0.0)
	me.set_shader_parameter("fase", 0.0)

	# Camada 2: halo externo da esfera (diametro real ~5.4*r) implodindo; reusado no flash de absorcao no carro
	var anel: MeshInstance3D = slot.anel
	var esc_halo := raio * (5.2 if dourada else 5.8)
	anel.visible = camada_anel
	anel.global_position = origem
	anel.scale = Vector3.ONE * esc_halo
	var ma: ShaderMaterial = slot.mat_anel
	ma.set_shader_parameter("cor_primaria", cor.lightened(0.35))
	ma.set_shader_parameter("cor_secundaria", cor)
	ma.set_shader_parameter("emissao", 1.20 if eh_bot else (1.55 if dourada else 1.45))
	ma.set_shader_parameter("modo", 0.0)
	ma.set_shader_parameter("progresso", 0.0)
	ma.set_shader_parameter("opacidade", 0.72 if eh_bot else 0.98)
	ma.set_shader_parameter("fase", 0.0)

	# Camada 3: filetes espirais em MultiMesh (apenas jogador; 0 draw calls extra para bots)
	var fluxo: MultiMeshInstance3D = slot.fluxo
	if not eh_bot and camada_fluxo:
		var mm: MultiMesh = slot.mm
		var c0 := cor.lightened(0.38) * 1.28
		var c1 := cor * 1.15
		var c2 := cor.darkened(0.40) * 1.05
		c0.a = 1.0
		c1.a = 1.0
		c2.a = 1.0
		var paleta := [c0, c1, c2]
		var zero_tr := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
		for k in _qtd_fios:
			mm.set_instance_color(k, paleta[int(_fios_cfg[k].tom)])
			mm.set_instance_transform(k, zero_tr)
		fluxo.global_position = alvo0
		fluxo.visible = true
	else:
		fluxo.visible = false

	var pitch: float = float(PITCH_CATEGORIA.get(categoria, 1.0))
	var som: AudioStreamPlayer3D = slot.som
	if eh_bot:
		_tocar_som_pool(som, origem, (-18.0 if _mobile else -16.0), pitch, 45.0)
	else:
		_tocar_som_pool(som, origem, (-12.0 if _mobile else -10.0), pitch, 60.0)

	var dc := 0
	if camada_esfera:
		dc += 1
	if camada_anel:
		dc += 1
	if not eh_bot and camada_fluxo:
		dc += 1
	_ativos_pico = maxi(_ativos_pico, dc)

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
		_tocar_som_pool(_som_recusa, orb_no.global_position, (-16.0 if _mobile else -14.0), randf_range(0.97, 1.03), 60.0)

func _disparar_pulso_aura(car: Node3D, eh_bot: bool) -> void:
	if not is_instance_valid(car):
		return
	var aura := car.get_node_or_null("AuraPoder")
	if aura and aura.has_method("pulso_coleta"):
		aura.pulso_coleta(eh_bot)

func _atualizar_ancora(s: Dictionary, car: Node3D, alvo: Vector3, u_voo: float) -> void:
	var desloc: Vector3 = alvo - (s.alvo_ant as Vector3)
	s.alvo_ant = alvo
	# Captura magnetica: leve inercia no mundo nos primeiros 80 ms, depois acompanha o carro
	# para que a succao nunca fique para tras nem atravesse a camera a 120+ km/h.
	var carry := lerpf(0.62, 0.96, clampf(u_voo * 3.5, 0.0, 1.0))
	var anc: Vector3 = (s.ancora as Vector3) + desloc * carry
	if is_instance_valid(car):
		var rel := anc - alvo
		var frente := -car.global_transform.basis.z
		frente.y = 0.0
		if frente.length_squared() > 0.001:
			frente = frente.normalized()
			var atras := rel.dot(frente)
			if atras < -1.15:
				anc += frente * (-1.15 - atras)
		if anc.y < alvo.y + 0.35:
			anc.y = alvo.y + 0.35
	s.ancora = anc

func _atualizar_fios(s: Dictionary, pos_esf: Vector3, alvo: Vector3, t: float, dur_voo: float) -> void:
	var fluxo: MultiMeshInstance3D = s.fluxo
	if not fluxo.visible:
		return
	var mm: MultiMesh = s.mm
	fluxo.global_position = alvo
	var r_vis: float = float(s.raio) * RAIO_VISUAL_FATOR
	var rel_esf := pos_esf - alvo
	var eixo := -rel_esf
	var dist := eixo.length()
	var dir_eixo := (eixo / dist) if dist > 0.01 else Vector3.DOWN
	var ref := Vector3.RIGHT if absf(dir_eixo.y) > 0.92 else Vector3.UP
	var lat1 := dir_eixo.cross(ref).normalized()
	var lat2 := lat1.cross(dir_eixo).normalized()
	var dur_fio := dur_voo * 0.86
	var zero_tr := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	var algum := false

	for k in _qtd_fios:
		var cfg: Dictionary = _fios_cfg[k]
		var tf: float = t - float(cfg.atraso)
		if tf <= 0.0 or tf >= dur_fio:
			mm.set_instance_transform(k, zero_tr)
			continue
		algum = true
		var u := tf / dur_fio
		var ue := u * u
		var ang: float = float(cfg.ang0) + u * float(cfg.giro)
		var rad_orb := r_vis * float(cfg.raio_mul) * pow(1.0 - u, 1.25)
		var aro := (lat1 * cos(ang) + lat2 * sin(ang)) * rad_orb
		var elev := Vector3(0.0, float(cfg.elev) * r_vis * (1.0 - u) + sin(u * PI) * 0.45, 0.0)
		var p_local := rel_esf * (1.0 - ue) + aro + elev

		# Tangente para alinhar o filete na direcao exata do mergulho em espiral
		var u2 := minf(u + 0.04, 1.0)
		var ue2 := u2 * u2
		var ang2: float = float(cfg.ang0) + u2 * float(cfg.giro)
		var rad2 := r_vis * float(cfg.raio_mul) * pow(1.0 - u2, 1.25)
		var p2 := rel_esf * (1.0 - ue2) + (lat1 * cos(ang2) + lat2 * sin(ang2)) * rad2 + Vector3(0.0, float(cfg.elev) * r_vis * (1.0 - u2) + sin(u2 * PI) * 0.45, 0.0)
		var tang := p2 - p_local

		var fade_in := clampf(u / 0.12, 0.0, 1.0)
		var fade_out := clampf((1.0 - u) / 0.15, 0.0, 1.0)
		var grossura: float = float(cfg.esc) * r_vis * 0.85 * minf(fade_in, fade_out)
		var comp: float = grossura * lerpf(1.0, 2.9, u)
		var basis := _olhar_seguro(tang) * Basis.from_scale(Vector3(grossura, grossura, comp))
		mm.set_instance_transform(k, Transform3D(basis, p_local))

	if not algum and t > dur_voo:
		fluxo.visible = false

func _process(delta: float) -> void:
	for s in _slots:
		if not s.ativo:
			continue
		s.t += delta
		var t: float = s.t
		var eh_bot: bool = s.bot
		var r: float = s.raio
		var r_vis := r * RAIO_VISUAL_FATOR
		var dur: float = s.dur
		var car: Node3D = s.carro
		var alvo := _alvo_carro(car, s.alvo_ant)

		var t_pop := 0.05 if eh_bot else 0.08
		var t_voo_fim := 0.25 if eh_bot else 0.38
		var t_absorcao := 0.21 if eh_bot else 0.33
		var t_implosao_fim := 0.15 if eh_bot else 0.20

		_atualizar_ancora(s, car, alvo, clampf(t / t_voo_fim, 0.0, 1.0))
		var anc: Vector3 = s.ancora

		var esf: MeshInstance3D = s.esf
		var me: ShaderMaterial = s.mat_esf
		var pos_esf := anc

		# ---- Camada 1: Esfera deformando e sendo sugada para o carro
		if t < t_voo_fim and camada_esfera:
			esf.visible = true
			var pulso_v := 0.0
			var estica_v := 0.0
			var erodir_v := 0.0
			var esc_esf := r_vis
			var emissao_mul := 1.0

			if t < t_pop:
				var up := t / t_pop
				pos_esf = anc + Vector3(0.0, 0.24 * r * up, 0.0)
				pulso_v = sin(up * PI)
				estica_v = up * up * 0.26
				esc_esf = r_vis * lerpf(1.0, 1.06, up)
				emissao_mul = lerpf(1.0, 1.22, up)
			else:
				var u := clampf((t - t_pop) / (t_voo_fim - t_pop), 0.0, 1.0)
				var ue := pow(u, 2.1)
				var arco_y := sin(u * PI) * (0.45 if eh_bot else (0.55 + 0.35 * r))
				var p0 := anc + Vector3(0.0, 0.24 * r, 0.0)
				pos_esf = p0.lerp(alvo, ue) + Vector3(0.0, arco_y, 0.0)
				estica_v = lerpf(0.26, 1.0, clampf(u / 0.52, 0.0, 1.0))
				# Mantem volume gordo na primeira metade para leitura nitida no celular, depois afunila
				esc_esf = r_vis * lerpf(1.04, 0.34, pow(u, 1.45))
				erodir_v = clampf((u - 0.62) / 0.38, 0.0, 1.0)
				emissao_mul = lerpf(1.22, 1.85, u)

			var dir := alvo - pos_esf
			var dist := dir.length()
			# Ponta frontal (-Z) estica ate encostar na entrada do carro sem varar para o outro lado
			var alcance_p := clampf((dist / maxf(esc_esf, 0.22)) - 0.45, 0.0, 3.8)
			var cauda_e := (0.45 if eh_bot else 0.72) * estica_v * (1.0 - erodir_v * 0.5)

			esf.global_position = pos_esf
			esf.global_basis = _olhar_seguro(dir) * Basis.from_scale(Vector3.ONE * esc_esf)
			me.set_shader_parameter("estica", estica_v)
			me.set_shader_parameter("alcance_ponta", alcance_p)
			me.set_shader_parameter("cauda_extra", cauda_e)
			me.set_shader_parameter("pulso", pulso_v)
			me.set_shader_parameter("erodir", erodir_v)
			me.set_shader_parameter("emissao", intensidade_emissao * emissao_mul * (0.95 if eh_bot else (1.15 if s.dourada else 1.0)))
			me.set_shader_parameter("fase", t)
		else:
			esf.visible = false
			pos_esf = alvo

		# ---- Sincroniza o pulso da AuraPoder no instante real da absorcao
		if not s.pulso_disparado and t >= t_absorcao:
			s.pulso_disparado = true
			_disparar_pulso_aura(car, eh_bot)

		# ---- Camada 2: Anel billboard (0..t_implosao_fim = halo implodindo; t_absorcao..dur = flash no carro)
		var anel: MeshInstance3D = s.anel
		var ma: ShaderMaterial = s.mat_anel
		if camada_anel:
			var cam := get_viewport().get_camera_3d()
			if t < t_implosao_fim:
				var ui := t / t_implosao_fim
				var ui_e := ui * ui # acelera para dentro (implosao)
				var esc_ini := r * (5.2 if s.dourada else 5.8)
				var esc := lerpf(esc_ini, r * 1.4, ui_e)
				anel.visible = true
				anel.global_position = pos_esf.lerp(anc, 0.35)
				anel.scale = Vector3.ONE * esc
				ma.set_shader_parameter("modo", 0.0)
				ma.set_shader_parameter("progresso", ui)
				ma.set_shader_parameter("opacidade", (0.72 if eh_bot else 0.98) * (1.0 - pow(ui, 1.7)))
				ma.set_shader_parameter("fase", t)
			elif not eh_bot and t >= t_absorcao and t < dur:
				var ua := clampf((t - t_absorcao) / maxf(dur - t_absorcao, 0.01), 0.0, 1.0)
				var ua_e := 1.0 - (1.0 - ua) * (1.0 - ua)
				var esc_ini_a := maxf(r * 3.8, 3.4)
				var esc_max_a := maxf(r * (6.8 if s.dourada else 6.4), 5.8)
				var esc := lerpf(esc_ini_a, esc_max_a, ua_e)
				var pos_a := alvo + Vector3(0.0, 0.15, 0.0)
				if cam != null:
					var para_cam := cam.global_position - pos_a
					if para_cam.length_squared() > 1.0:
						pos_a += para_cam.normalized() * 0.95
				anel.visible = true
				anel.global_position = pos_a
				anel.scale = Vector3.ONE * esc
				ma.set_shader_parameter("modo", 1.0)
				ma.set_shader_parameter("progresso", ua)
				ma.set_shader_parameter("opacidade", 0.98 * pow(1.0 - ua, 1.15))
				ma.set_shader_parameter("fase", t)
			else:
				anel.visible = false
		else:
			anel.visible = false

		# ---- Camada 3: Filetes convergentes em espiral (apenas jogador)
		if not eh_bot and camada_fluxo:
			_atualizar_fios(s, pos_esf, alvo, t, t_voo_fim)

		if t >= dur:
			esf.visible = false
			anel.visible = false
			(s.fluxo as MultiMeshInstance3D).visible = false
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
