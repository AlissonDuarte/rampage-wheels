## Garagem 3D do menu: hangar redondo, plataforma, camera orbital (zoom/pitch) e carro girando 360°.
## Leve no mobile: sem SSAO/SSR/sombras caras e com menos segmentos nas pecas do hangar.
extends Node3D

const OURO := Color("ffc02a")
const Carro := preload("res://scripts/carro.gd")
const Mobile := preload("res://scripts/mobile.gd")
const Skins := preload("res://scripts/skins.gd")
const Escapes := preload("res://scripts/escapes.gd")

const GIRO_PADRAO := 2.5
const PITCH_PADRAO := 0.34 # ~19.5 graus (enquadramento original)
const PITCH_MIN := 0.14
const PITCH_MAX := 0.72
const DIST_PADRAO := 17.3
const DIST_MIN := 8.0
const DIST_MAX := 24.0
const ALVO := Vector3(0.0, 0.55, 0.0)
const ATRITO := 4.8 # desaceleracao da inercia

var mats := {}
var _suporte := Node3D.new()
var _camera := Camera3D.new()
var _mobile := false

var _giro := GIRO_PADRAO
var _pitch := PITCH_PADRAO
var _dist := DIST_PADRAO
var _dist_alvo := DIST_PADRAO
var _vel_giro := 0.0
var _vel_pitch := 0.0
var _resetando := false
var _modelo_ok := false
var _interagindo := false
var _fantasmas: Array = []
var _fusao: Tween
var _esc_novo := Vector3.ONE

func _ready() -> void:
	_mobile = Mobile.ativo()
	_hangar(self)
	add_child(_suporte)
	_camera.fov = 33.0
	add_child(_camera)
	_camera.current = true
	_aplicar_vista()

func _process(delta: float) -> void:
	if _resetando:
		var k := 1.0 - exp(-8.0 * delta)
		_giro = lerp_angle(_giro, GIRO_PADRAO, k)
		_pitch = lerpf(_pitch, PITCH_PADRAO, k)
		_dist = lerpf(_dist, DIST_PADRAO, k)
		_dist_alvo = DIST_PADRAO
		if absf(angle_difference(_giro, GIRO_PADRAO)) < 0.005 and absf(_pitch - PITCH_PADRAO) < 0.003 and absf(_dist - DIST_PADRAO) < 0.05:
			_giro = GIRO_PADRAO
			_pitch = PITCH_PADRAO
			_dist = DIST_PADRAO
			_resetando = false
		_aplicar_vista()
		return

	var kd := 1.0 - exp(-10.0 * delta)
	_dist = lerpf(_dist, _dist_alvo, kd)

	if not _interagindo:
		var deca := exp(-ATRITO * delta)
		_giro += _vel_giro * delta
		_pitch = clampf(_pitch + _vel_pitch * delta, PITCH_MIN, PITCH_MAX)
		_vel_giro *= deca
		_vel_pitch *= deca
		if absf(_vel_giro) < 0.01:
			_vel_giro = 0.0
		if absf(_vel_pitch) < 0.005:
			_vel_pitch = 0.0

	_aplicar_vista()

func _aplicar_vista() -> void:
	_suporte.rotation.y = _giro
	var horiz := cos(_pitch) * _dist
	var vert := sin(_pitch) * _dist
	_camera.position = ALVO + Vector3(0.0, vert, horiz)
	_camera.look_at(ALVO)

## Troca o carro na plataforma. Retorna false se o .glb falhar (menu mostra o PNG de fallback).
## Com suave=true o carro anterior some em fusao enquanto o novo (outra skin) aparece.
func mostrar(c: Dictionary, suave := false) -> bool:
	if _fusao and _fusao.is_valid():
		_fusao.kill()
	for f in _fantasmas:
		if is_instance_valid(f):
			f.queue_free()
	_fantasmas.clear()
	var antigos: Array = []
	for f in _suporte.get_children():
		if f.is_queued_for_deletion():
			continue
		if suave and _modelo_ok:
			antigos.append(f)
		else:
			f.queue_free()
	_modelo_ok = false
	var arq := str(c.get("arq", ""))
	var caminho := "res://modelos/%s.glb" % arq
	if arq == "" or not ResourceLoader.exists(caminho):
		push_warning("Garagem: modelo 3D ausente (%s), usando fallback PNG." % caminho)
		return false
	var rec := load(caminho)
	if not rec is PackedScene:
		push_warning("Garagem: falha ao carregar %s, usando fallback PNG." % caminho)
		return false
	var inst: Node = Skins.cena_de(rec as PackedScene, arq).instantiate()
	if not inst is Node3D:
		if inst:
			inst.free()
		return false
	_configurar_carro(_suporte, inst as Node3D, c, 1.42)
	Skins.aplicar(inst as Node3D, arq)
	Escapes.abrir(inst as Node3D, arq)
	_suporte.rotation.y = _giro
	_modelo_ok = true
	if antigos.size() > 0:
		_fantasmas = antigos
		_fusao = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_fusao.tween_method(_fundir.bind(inst as Node3D), 0.0, 1.0, 0.5)
		_fusao.tween_callback(_fim_fusao)
	return true

## t=0: so o carro antigo; t=1: so o novo. (a transparencia por instancia faz a fusao)
func _fundir(t: float, novo: Node3D) -> void:
	for f in _fantasmas:
		if is_instance_valid(f):
			_transp(f, t)
	if is_instance_valid(novo):
		_transp(novo, (1.0 - t) if t < 1.0 else 0.0)
		novo.scale = _esc_novo * lerpf(0.97, 1.0, t)

func _transp(raiz: Node, v: float) -> void:
	for g in raiz.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).transparency = v

func _fim_fusao() -> void:
	for f in _fantasmas:
		if is_instance_valid(f):
			f.queue_free()
	_fantasmas.clear()

func girar(dx: float, dy := 0.0) -> void:
	_resetando = false
	var dg := dx * 0.008
	var dp := dy * 0.005
	_giro += dg
	_pitch = clampf(_pitch + dp, PITCH_MIN, PITCH_MAX)
	# Mantem inercia suave baseada no ultimo gesto (limitada para evitar disparar).
	_vel_giro = clampf(dg * 36.0, -5.0, 5.0)
	_vel_pitch = clampf(dp * 28.0, -2.5, 2.5)
	_aplicar_vista()

func definir_interagindo(ativo: bool) -> void:
	_interagindo = ativo
	if ativo:
		_resetando = false

func dar_zoom(delta_dist: float) -> void:
	_resetando = false
	_dist_alvo = clampf(_dist_alvo + delta_dist, DIST_MIN, DIST_MAX)

func multiplicar_zoom(fator: float) -> void:
	_resetando = false
	_dist_alvo = clampf(_dist_alvo * fator, DIST_MIN, DIST_MAX)

func resetar_vista() -> void:
	_vel_giro = 0.0
	_vel_pitch = 0.0
	_resetando = true

func estado_vista() -> Dictionary:
	return {
		"giro": _giro,
		"pitch": _pitch,
		"dist": _dist,
		"dist_alvo": _dist_alvo,
		"modelo_ok": _modelo_ok,
	}

# ---------------------------------------------------------------- materiais
func _mat(cor: Color, rug := 0.6, metal := 0.0, brilho := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.roughness = rug
	m.metallic = metal
	if brilho > 0.0:
		m.emission_enabled = true
		m.emission = cor
		m.emission_energy_multiplier = brilho
	return m

func _img(caminho: String) -> Texture2D:
	if not mats.has(caminho):
		mats[caminho] = load(caminho)
	return mats[caminho]

func _pbr(nome: String, cor: Color, escala: float, metal := 0.6, rug := 1.0, relevo := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.albedo_texture = _img("res://menu/tex/%s_cor.jpg" % nome)
	m.normal_enabled = not _mobile
	if m.normal_enabled:
		m.normal_texture = _img("res://menu/tex/%s_normal.jpg" % nome)
		m.normal_scale = relevo
	m.roughness_texture = _img("res://menu/tex/%s_rug.jpg" % nome)
	m.roughness = rug
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * escala
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _no(pai: Node, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO, esc := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = esc
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	pai.add_child(mi)
	return mi

func _caixa(pai: Node, tam: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = tam
	return _no(pai, b, pos, mat, rot)

func _cil(pai: Node, r: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, lados := 64, topo := -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if topo < 0.0 else topo
	c.height = h
	c.radial_segments = mini(lados, 36) if _mobile else lados
	c.rings = 1
	return _no(pai, c, pos, mat, rot)

func _bola(pai: Node, r: float, pos: Vector3, mat: Material, esc := Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10 if _mobile else 16
	s.rings = 6 if _mobile else 10
	return _no(pai, s, pos, mat, Vector3.ZERO, esc)

func _aro(pai: Node, raio: float, grosso: float, pos: Vector3, mat: Material, achatar := 1.0, rot := Vector3.ZERO) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = raio - grosso
	t.outer_radius = raio + grosso
	t.rings = 48 if _mobile else 72
	t.ring_segments = 10 if _mobile else 14
	return _no(pai, t, pos, mat, rot, Vector3(1, achatar, 1))

func _tubo(pai: Node, pts: Array, r: float, mat: Material) -> void:
	var curva := Curve3D.new()
	var n := pts.size()
	for i in n:
		var t: Vector3 = (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]) * 0.28
		curva.add_point(pts[i], -t, t)
	var comp := curva.get_baked_length()
	var passo := 0.22 if _mobile else 0.12
	var passos := maxi(6, int(comp / passo))
	for i in passos + 1:
		var p := curva.sample_baked(comp * i / passos)
		_bola(pai, r if i % 4 else r * 1.16, p, mat)

# ---------------------------------------------------------------- luz
func _omni(pai: Node, pos: Vector3, cor: Color, forca: float, alcance: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = cor
	l.light_energy = forca
	l.omni_range = alcance
	l.shadow_enabled = false
	pai.add_child(l)

func _spot(pai: Node, pos: Vector3, alvo: Vector3, cor: Color, forca: float, abertura: float, sombra := true) -> void:
	var l := SpotLight3D.new()
	pai.add_child(l)
	l.position = pos
	l.look_at(alvo)
	l.light_color = cor
	l.light_energy = forca
	l.spot_range = 40.0
	l.spot_angle = abertura
	l.spot_angle_attenuation = 0.8
	l.spot_attenuation = 0.6
	l.shadow_enabled = sombra and not _mobile
	if l.shadow_enabled:
		l.shadow_blur = 2.0

func _ambiente(pai: Node, estudio := false) -> void:
	var e := Environment.new()
	var ceu := Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://menu/tex/estudio.hdr")
	ceu.sky_material = pano
	e.sky = ceu
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("070a10")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("8fa6cc")
	e.ambient_light_energy = 0.9 if estudio else (0.48 if _mobile else 0.36)
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.05
	if not estudio:
		# SSR com 128 passos derrubava PC para 13 FPS e gerava avisos no Forward Mobile.
		# ReflectionProbe (UPDATE_ONCE) + estudio.hdr preservam reflexos metalicos a custo minimo.
		if not _mobile:
			e.ssao_enabled = true
			e.ssao_radius = 1.1
			e.ssao_intensity = 2.0
		e.glow_enabled = true
		e.glow_intensity = 0.45 if _mobile else 0.65
		e.glow_bloom = 0.03
		e.glow_hdr_threshold = 1.15
		e.fog_enabled = true
		e.fog_light_color = Color("23344f")
		e.fog_density = 0.006
		e.adjustment_enabled = true
		e.adjustment_contrast = 1.08
		e.adjustment_saturation = 1.08
	var w := WorldEnvironment.new()
	w.environment = e
	pai.add_child(w)

# ---------------------------------------------------------------- garagem
func _hangar(pai: Node) -> void:
	_ambiente(pai)
	var piso := _pbr("MetalPlates006", Color("56617a"), 0.22, 0.75, 0.75)
	var parede := _pbr("PaintedMetal004", Color("3a4260"), 0.16, 0.45, 0.85, 0.3)
	parede.albedo_texture = null
	parede.roughness_texture = null
	parede.normal_enabled = false
	var pilar := _pbr("Metal032", Color("5a6378"), 0.3, 0.85, 0.7)
	var escuro := _pbr("Metal032", Color("262b38"), 0.4, 0.8, 0.8)
	var chapa := _pbr("DiamondPlate008C", Color("6a7488"), 0.5, 0.85, 0.8)
	var borracha := _mat(Color("14151a"), 0.85)
	var luz_branca := _mat(Color("eaf4ff"), 1.0, 0.0, 2.6)
	var neon := _mat(Color("1fb8ff"), 1.0, 0.0, 2.8)
	var ambar := _mat(Color("ff9424"), 1.0, 0.0, 2.6)

	_caixa(pai, Vector3(60, 0.4, 50), Vector3(0, -1.3, 0), piso)

	# parede redonda com faixas de luz
	var raio := 14.0
	var centro := Vector3(0, 0, 3.0)
	for i in range(-6, 7):
		var a := i * 0.235
		var dir := Vector3(sin(a), 0, -cos(a))
		var p := centro + dir * raio
		var rot := Vector3(0, -a, 0)
		_caixa(pai, Vector3(3.4, 13, 0.4), p + Vector3(0, 4.5, 0), parede, rot)
		for y in [0.2, 7.6]:
			_caixa(pai, Vector3(3.4, 0.25, 0.3), centro + dir * (raio - 0.3) + Vector3(0, y, 0), escuro, rot)
		var b := a + 0.1175
		var d2 := Vector3(sin(b), 0, -cos(b))
		var q := centro + d2 * (raio - 0.35)
		var r2 := Vector3(0, -b, 0)
		_caixa(pai, Vector3(0.95, 13, 0.6), q + Vector3(0, 4.5, 0), pilar, r2)
		var f := centro + d2 * (raio - 0.68)
		_caixa(pai, Vector3(0.52, 5.6, 0.08), f + Vector3(0, 3.6, 0), escuro, r2)
		_caixa(pai, Vector3(0.3, 5.3, 0.12), f + Vector3(0, 3.6, 0), luz_branca, r2)
		for y in [0.45, 6.75]:
			_caixa(pai, Vector3(1.1, 0.4, 0.3), f + Vector3(0, y, 0), escuro, r2)
		if i % 3 == 0 and (not _mobile or i % 6 == 0):
			_omni(pai, centro + d2 * (raio - 2.0) + Vector3(0, 3.5, 0), Color("a9c8ff"), 0.7, 6.0)

	# plataforma em degraus
	_cil(pai, 6.9, 0.5, Vector3(0, -0.95, 0), escuro, Vector3.ZERO, 64, 6.6)
	_aro(pai, 6.35, 0.07, Vector3(0, -0.66, 0), neon, 0.6)
	_cil(pai, 6.0, 0.42, Vector3(0, -0.52, 0), pilar, Vector3.ZERO, 64, 5.75)
	_aro(pai, 5.55, 0.16, Vector3(0, -0.3, 0), escuro, 0.7)
	_cil(pai, 5.0, 0.3, Vector3(0, -0.2, 0), chapa, Vector3.ZERO, 64, 4.85)
	_aro(pai, 4.55, 0.055, Vector3(0, -0.04, 0), ambar, 0.5)
	_cil(pai, 4.35, 0.12, Vector3(0, -0.05, 0), _pbr("Metal032", Color("6b6f7c"), 0.22, 0.85, 0.65, 0.5))
	_aro(pai, 4.35, 0.07, Vector3(0, 0.0, 0), pilar, 0.6)
	_aro(pai, 3.1, 0.018, Vector3(0, 0.012, 0), escuro, 0.5)
	# blocos e parafusos em volta
	for i in 16:
		var a := TAU * (i + 0.5) / 16.0
		var dir := Vector3(sin(a), 0, cos(a))
		var rot := Vector3(0, a, 0)
		_caixa(pai, Vector3(1.55, 0.22, 0.75), dir * 5.95 + Vector3(0, -0.34, 0), chapa if i % 2 else pilar, rot)
		if i % 2 == 0:
			_caixa(pai, Vector3(0.75, 0.05, 0.14), dir * 6.0 + Vector3(0, -0.21, 0), neon, rot)
	for i in (24 if _mobile else 48):
		var a := TAU * i / (24.0 if _mobile else 48.0)
		_cil(pai, 0.07, 0.07, Vector3(sin(a), 0, cos(a)) * 4.75 + Vector3(0, -0.02, 0), pilar, Vector3.ZERO, 10)
	# console da frente, faixa de perigo
	_caixa(pai, Vector3(2.5, 0.42, 0.8), Vector3(0, -0.45, 6.45), pilar, Vector3(-0.22, 0, 0))
	for k in [-1, 0, 1]:
		_caixa(pai, Vector3(0.38, 0.12, 0.05), Vector3(k * 0.56, -0.4, 6.9), neon, Vector3(-0.22, 0, 0))
	for lado in [-1.0, 1.0]:
		for k in 7:
			var a: float = lado * (0.27 + k * 0.036)
			_caixa(pai, Vector3(0.1, 0.012, 0.34), Vector3(sin(a), 0, cos(a)) * 4.93 + Vector3(0, -0.045, 0), _mat(Color("a8761a"), 0.55, 0.5), Vector3(0, a + 0.6, 0))

	# torres de energia e mangueiras
	var feixe := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never, cull_disabled;\nvarying float h;\nvoid vertex(){h=VERTEX.y/2.6+0.5;}\nvoid fragment(){float f=pow(clamp(1.0-h,0.0,1.0),1.6);float b=abs(dot(NORMAL,VIEW));ALBEDO=vec3(0.12,0.65,1.0)*f*b*0.9;}"
	feixe.shader = sh
	for x in [-5.55, 5.55]:
		for z in [-2.4, 2.0]:
			var p := Vector3(x, 0, z)
			_cil(pai, 0.5, 0.75, p + Vector3(0, -0.3, 0), escuro, Vector3.ZERO, 24, 0.4)
			_aro(pai, 0.42, 0.05, p + Vector3(0, 0.1, 0), pilar)
			_cil(pai, 0.28, 0.06, p + Vector3(0, 0.1, 0), neon, Vector3.ZERO, 24)
			var c := CylinderMesh.new()
			c.top_radius = 0.34
			c.bottom_radius = 0.26
			c.height = 2.6
			c.radial_segments = 16 if _mobile else 24
			c.cap_top = false
			c.cap_bottom = false
			_no(pai, c, p + Vector3(0, 1.45, 0), feixe)
			if not _mobile or z > 0.0:
				_omni(pai, p + Vector3(0, 0.8, 0), Color("2fc4ff"), 1.4, 3.5)
	for lado in [-1.0, 1.0]:
		_tubo(pai, [Vector3(lado * 5.55, -0.35, 2.0), Vector3(lado * 5.0, -0.1, 3.3), Vector3(lado * 4.0, -0.3, 4.1), Vector3(lado * 3.2, -0.42, 5.0)], 0.11, borracha)
		_tubo(pai, [Vector3(lado * 5.55, -0.4, -2.4), Vector3(lado * 6.9, -0.9, -3.4), Vector3(lado * 8.6, -1.0, -3.0), Vector3(lado * 10.5, -1.0, -4.5)], 0.14, borracha)

	# oficina: pneus, tambores e armario de ferramentas
	for d in [[-8.6, -3.8, 4], [-7.6, -5.2, 3], [9.4, -1.6, 2]]:
		for i in d[2]:
			_aro(pai, 0.62, 0.26, Vector3(d[0], -0.85 + i * 0.5, d[1]), borracha, 0.95)
			_aro(pai, 0.34, 0.05, Vector3(d[0], -0.85 + i * 0.5, d[1]), pilar)
	for d in [[7.9, -5.0, Color("b4342b")], [9.2, -4.2, Color("c8861c")]]:
		var tinta := _pbr("PaintedMetal004", d[2], 0.6, 0.4, 0.8, 0.6)
		tinta.albedo_texture = null
		_cil(pai, 0.68, 1.9, Vector3(d[0], -0.15, d[1]), tinta, Vector3.ZERO, 24)
		for y in [-0.75, 0.1, 0.78]:
			_aro(pai, 0.69, 0.04, Vector3(d[0], y, d[1]), pilar)
	var verm := _mat(Color("9c2a26"), 0.3, 0.55)
	_caixa(pai, Vector3(2.4, 2.0, 1.1), Vector3(-9.8, -0.1, -1.8), verm, Vector3(0, 0.6, 0))
	for k in 4:
		_caixa(pai, Vector3(2.1, 0.06, 0.06), Vector3(-9.44, -0.75 + k * 0.45, -1.26), pilar, Vector3(0, 0.6, 0))

	# Apenas a luz principal de cima projeta sombra no PC (no mobile, zero sombras caras).
	_spot(pai, Vector3(-3.5, 10.5, 6.0), Vector3(0, 0, 0), Color("fff0dc"), 9.0, 32.0, true)
	_spot(pai, Vector3(7.0, 6.0, -5.0), Vector3(0, 0.5, 0), Color("4fc8ff"), 7.0, 30.0, false)
	_spot(pai, Vector3(-8.0, 4.5, -3.0), Vector3(0, 0.5, 0), Color("ff9a45"), 6.0, 30.0, false)
	_spot(pai, Vector3(6.0, 4.0, 9.0), Vector3(0, 0.8, 0), Color("bcd4ff"), 2.4, 32.0, false)
	var sonda := ReflectionProbe.new()
	sonda.size = Vector3(34, 16, 34)
	sonda.position = Vector3(0, 3.5, 0)
	sonda.max_distance = 60.0
	sonda.update_mode = ReflectionProbe.UPDATE_ONCE
	pai.add_child(sonda)

func _configurar_carro(pai: Node, n: Node3D, c: Dictionary, escala := 1.0) -> void:
	n.scale = Vector3.ONE * float(c.esc) * escala
	pai.add_child(n)
	var elo: Node = n.find_child("elo", true, false)
	if elo: # monta a esteira parada em volta das rodas
		var volta: float = Carro.volta_da_esteira()
		var quantos := roundi(volta / Carro.PASSO)
		for x in [-Carro.BITOLA, Carro.BITOLA]:
			for k in quantos:
				var copia := MeshInstance3D.new()
				copia.mesh = elo.mesh
				copia.transform = Carro.pose_do_elo(volta * k / quantos, x)
				n.add_child(copia)
		elo.visible = false
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m = mi.mesh.surface_get_material(s)
			if not m is StandardMaterial3D:
				continue
			var nome: String = m.resource_name
			var novo: StandardMaterial3D = m.duplicate()
			novo.resource_name = nome
			if "Armor" in nome or "pintura" in nome or nome == "laranja":
				novo.metallic = 0.65
				novo.roughness = 0.3
				novo.clearcoat_enabled = true
				novo.clearcoat_roughness = 0.12
				if "Silver" in nome:
					novo.albedo_color = Color("aab4c4") if not "Dark" in nome else Color("4b5362")
					novo.metallic = 0.9
			elif "Steel" in nome or "aco" in nome or "Iron" in nome or "Gunmetal" in nome:
				novo.metallic = 0.9
				novo.roughness = 0.38
			mi.set_surface_override_material(s, novo)
