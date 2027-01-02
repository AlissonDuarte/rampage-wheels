## Carro da garagem em 3D, num palco transparente por cima da arte do hangar (menu/garagem/hangar.jpg).
## A camera fica parada na mesma perspectiva da arte (resolvida pelo anel laranja em arte/garagem/cenario.py): o carro
## apoia no meio da plataforma. O zoom amplia arte e carro juntos em volta dela, entao nada descola.
## So desenha quando algo muda (giro, zoom, troca de carro): parado, o palco nao gasta GPU.
extends Node3D

const Carro := preload("res://scripts/carro.gd")
const Mobile := preload("res://scripts/mobile.gd")
const Skins := preload("res://scripts/skins.gd")
const Escapes := preload("res://scripts/escapes.gd")

const GIRO_PADRAO := 2.5
# camera da arte, em raios do anel laranja (python arte/garagem/cenario.py --camera)
const ARTE := Vector2(1344, 756)
const CAM_FOV := 40.0
const CAM_ALTURA := 0.805
const CAM_DIST := 3.1
const CAM_PITCH := 0.1712
const CAM_LADO := 0.0062
const CENTRO := Vector2(670, 464) # meio da plataforma na arte: o zoom cresce em volta dele
const RAIO_ANEL := 4.5
# "distancia" do zoom: a maior mostra a arte inteira; a menor amplia ate o carro quase encostar nos paineis
const DIST_PADRAO := 17.3
const DIST_MAX := 17.3
const DIST_MIN := 13.0
const ALTURA_MAX := 4.2 # trava: carro mais alto que isto encolhe, para nao entrar na barra de cima do iPhone
## Comprimento de cada carro (todas as skins) e a escala unica da garagem: Tank > Phantom > Razor > Tanuki > Buggy.
const COMPRIMENTOS := {"tanque": 6.5, "interceptador": 5.7, "razor": 5.0, "tanuki": 4.6, "carro": 3.4}
const ESCALA_GARAGEM := 0.9
const ATRITO := 4.8 # desaceleracao da inercia
const QUADROS_VIVOS := 6 # quadros desenhados depois da ultima mudanca

var area := Rect2() # pedaco livre da tela, entre as abas, o painel e a barra de cima (do menu)
var fundo: TextureRect # arte do hangar (do menu); acompanha o zoom
var _suporte := Node3D.new()
var _camera := Camera3D.new()
var _mobile := false

var _giro := GIRO_PADRAO
var _dist := DIST_PADRAO
var _dist_alvo := DIST_PADRAO
var _vel_giro := 0.0
var _resetando := false
var _modelo_ok := false
var _interagindo := false
var _fantasmas: Array = []
var _fusao: Tween
var _esc_novo := Vector3.ONE
var _vivo := QUADROS_VIVOS
var _corpo := Vector2(2.0, 2.0) # raio e altura do carro mostrado
var _vista := Vector4.ZERO # ultimo giro/zoom/tamanho desenhado

func _ready() -> void:
	_mobile = Mobile.ativo()
	_ambiente()
	_luzes()
	add_child(_suporte)
	_camera.position = Vector3(CAM_LADO, CAM_ALTURA, CAM_DIST) * RAIO_ANEL
	_camera.rotation.x = -CAM_PITCH
	add_child(_camera)
	_camera.current = true
	_aplicar_vista()

func _process(delta: float) -> void:
	if _resetando:
		_giro = lerp_angle(_giro, GIRO_PADRAO, 1.0 - exp(-8.0 * delta))
		_dist_alvo = DIST_PADRAO
		if absf(angle_difference(_giro, GIRO_PADRAO)) < 0.005 and absf(_dist - DIST_PADRAO) < 0.05:
			_giro = GIRO_PADRAO
			_resetando = false
	elif not _interagindo:
		_giro += _vel_giro * delta
		_vel_giro *= exp(-ATRITO * delta)
		if absf(_vel_giro) < 0.01:
			_vel_giro = 0.0
	_dist = lerpf(_dist, _dist_alvo, 1.0 - exp(-10.0 * delta))
	if absf(_dist - _dist_alvo) < 0.002:
		_dist = _dist_alvo
	_aplicar_vista()
	_desenhar_se_preciso()

func _aplicar_vista() -> void:
	if not is_inside_tree():
		return
	var tela := get_viewport().get_visible_rect().size
	var agora := Vector4(_giro, _dist, tela.x, tela.y)
	if agora == _vista or tela.x < 2.0 or tela.y < 2.0:
		return
	_vista = agora
	_vivo = QUADROS_VIVOS
	_suporte.rotation.y = _giro
	var r := retangulo_da_arte(tela, DIST_PADRAO / _dist)
	var px := r.size.y / ARTE.y # pontos da tela por pixel da arte
	if fundo:
		var k := fundo.get_parent_area_size().y / tela.y # palco e interface podem ter escalas diferentes
		fundo.position = r.position * k
		fundo.size = r.size * k
	# a janela da camera e exatamente o pedaco da arte que aparece na tela
	var foco := ARTE.y * 0.5 / tan(deg_to_rad(CAM_FOV * 0.5))
	var perto := 0.5
	var meio := (tela * 0.5 - r.position) / px - ARTE * 0.5
	_camera.set_frustum(tela.y / px / foco * perto, Vector2(meio.x, -meio.y) / foco * perto, perto, 60.0)

## Onde a arte fica na tela: cobre tudo sem distorcer; sobra de altura sai de cima (a plataforma fica inteira).
static func retangulo_da_arte(tela: Vector2, zoom := 1.0) -> Rect2:
	var base := maxf(tela.x / ARTE.x, tela.y / ARTE.y)
	var pos := Vector2((tela.x - ARTE.x * base) * 0.5, tela.y - ARTE.y * base)
	var fixo := pos + CENTRO * base
	return Rect2(fixo - CENTRO * base * zoom, ARTE * base * zoom)

func _desenhar_se_preciso() -> void:
	var vp := get_viewport() as SubViewport
	if vp == null:
		return
	if _fusao and _fusao.is_running():
		_vivo = QUADROS_VIVOS
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _vivo > 0 else SubViewport.UPDATE_DISABLED
	_vivo = maxi(_vivo - 1, 0)

## Troca o carro na plataforma. Retorna false se o .glb falhar (menu mostra o PNG de fallback).
## c.skin mostra uma skin sem equipar (vazio = a equipada). Com suave=true o carro anterior some em fusao enquanto o novo (outra skin) aparece.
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
	_vivo = QUADROS_VIVOS
	var arq := str(c.get("arq", ""))
	var skin := str(c.get("skin", ""))
	var caminho := "res://modelos/%s.glb" % arq
	if arq == "" or not ResourceLoader.exists(caminho):
		push_warning("Garagem: modelo 3D ausente (%s), usando fallback PNG." % caminho)
		return false
	var rec := load(caminho)
	if not rec is PackedScene:
		push_warning("Garagem: falha ao carregar %s, usando fallback PNG." % caminho)
		return false
	var inst: Node = Skins.cena_de(rec as PackedScene, arq, skin).instantiate()
	if not inst is Node3D:
		if inst:
			inst.free()
		return false
	_configurar_carro(_suporte, inst as Node3D, c)
	_ajustar_tamanho(inst as Node3D, c.arq)
	_esc_novo = (inst as Node3D).scale
	_sombra(inst as Node3D)
	Skins.aplicar(inst as Node3D, arq, skin)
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

## So gira para os lados: a arte do hangar tem uma altura de camera so.
func girar(dx: float) -> void:
	_resetando = false
	var dg := dx * 0.008
	_giro += dg
	# Mantem inercia suave baseada no ultimo gesto (limitada para evitar disparar).
	_vel_giro = clampf(dg * 36.0, -5.0, 5.0)
	_aplicar_vista()

func definir_interagindo(ativo: bool) -> void:
	_interagindo = ativo
	if ativo:
		_resetando = false

func dar_zoom(delta_dist: float) -> void:
	_resetando = false
	_dist_alvo = clampf(_dist_alvo + delta_dist, dist_min(), DIST_MAX)

func multiplicar_zoom(fator: float) -> void:
	_resetando = false
	_dist_alvo = clampf(_dist_alvo * fator, dist_min(), DIST_MAX)

## Zoom mais perto que ainda deixa o carro, em qualquer giro, dentro da area livre da tela.
func dist_min() -> float:
	if not area.has_area() or not is_inside_tree():
		return DIST_MIN
	# tudo cresce em volta do meio da plataforma, entao basta comparar as folgas com o tamanho sem zoom
	var tela := get_viewport().get_visible_rect().size
	var k: float = fundo.get_parent_area_size().y / tela.y if fundo else 1.0
	var zoom := DIST_PADRAO / _dist
	var pe := _camera.unproject_position(Vector3.ZERO) * k
	var topo := (pe.y - _camera.unproject_position(Vector3(0, _corpo.y, 0)).y * k) / zoom
	var lado := (_camera.unproject_position(Vector3(_corpo.x, 0, 0)).x * k - pe.x) / zoom
	var cabe := minf((pe.y - area.position.y) / topo, minf(pe.x - area.position.x, area.end.x - pe.x) / lado)
	return clampf(DIST_PADRAO / maxf(cabe, 1.0), DIST_MIN, DIST_MAX)

func resetar_vista() -> void:
	_vel_giro = 0.0
	_resetando = true

func estado_vista() -> Dictionary:
	return {
		"giro": _giro,
		"dist": _dist,
		"dist_alvo": _dist_alvo,
		"modelo_ok": _modelo_ok,
	}

# ---------------------------------------------------------------- luz e sombra
## Reflexo pequeno pintado para este hangar: softbox fria no teto e o anel laranja embaixo.
func _ambiente() -> void:
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://menu/garagem/reflexo.hdr")
	var ceu := Sky.new()
	ceu.sky_material = pano
	ceu.radiance_size = Sky.RADIANCE_SIZE_128
	var e := Environment.new()
	e.sky = ceu
	e.background_mode = Environment.BG_CLEAR_COLOR # transparente: a arte aparece por baixo
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("a9b6cc")
	e.ambient_light_energy = 0.5
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.0
	e.glow_enabled = true
	e.glow_intensity = 0.4
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.2
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)

func _luzes() -> void:
	# zenital fria (unica com sombra, e so no PC), contraluz e o ambar do anel perto do chao
	_spot(Vector3(-2.5, 10.5, 5.0), Color("e9f0ff"), 6.2, 34.0, not _mobile)
	_spot(Vector3(5.5, 6.0, -7.5), Color("a8ccff"), 5.0, 32.0, false)
	var anel := OmniLight3D.new()
	anel.position = Vector3(-1.2, 0.35, RAIO_ANEL * 0.95)
	anel.light_color = Color("ff9a3c")
	anel.light_energy = 0.9
	anel.omni_range = 6.0
	add_child(anel)

func _spot(pos: Vector3, cor: Color, forca: float, abertura: float, sombra: bool) -> void:
	var l := SpotLight3D.new()
	add_child(l)
	l.look_at_from_position(pos, Vector3(0, 0.6, 0))
	l.light_color = cor
	l.light_energy = forca
	l.spot_range = 40.0
	l.spot_angle = abertura
	l.spot_angle_attenuation = 0.8
	l.spot_attenuation = 0.6
	l.shadow_enabled = sombra
	l.shadow_blur = 2.0

const SOMBRA := """shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;
uniform vec2 meia; // metade do carro, em x e z
uniform float folga;
void fragment() {
	vec2 p = abs((UV - 0.5) * 2.0 * (meia + folga));
	vec2 q = p - meia * 0.86;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	float perto = 1.0 - smoothstep(-0.12, 0.22, d);
	float longe = 1.0 - smoothstep(-0.1, folga, d);
	ALBEDO = vec3(0.0);
	ALPHA = perto * 0.62 + longe * longe * 0.34;
}"""
static var _sombra_shader: Shader

## Caixa das pecas do carro que comecam abaixo de y_max, nas medidas de `base`.
func _caixa_de(carro: Node3D, base: Transform3D, y_max := INF) -> AABB:
	var caixa := AABB()
	for mi in carro.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (base * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		if a.position.y < y_max and (mi as MeshInstance3D).is_visible_in_tree():
			caixa = a if caixa.size == Vector3.ZERO else caixa.merge(a)
	return caixa

func _ajustar_tamanho(carro: Node3D, arq: String) -> void:
	var nativo := _caixa_de(carro, carro.global_transform.affine_inverse()).size.z
	if nativo > 0.0:
		carro.scale = Vector3.ONE * (ESCALA_GARAGEM * float(COMPRIMENTOS[arq]) / nativo)
	var caixa := _caixa_de(carro, _suporte.global_transform.affine_inverse())
	if caixa.end.y > ALTURA_MAX:
		var k := ALTURA_MAX / caixa.end.y
		carro.scale *= k
		caixa = AABB(caixa.position * k, caixa.size * k)
	_corpo = Vector2(maxf(Vector2(caixa.position.x, caixa.position.z).length(), Vector2(caixa.end.x, caixa.end.z).length()), caixa.end.y)

## Sombra de contato: mancha macia do tamanho do carro, colada na plataforma; gira e some junto com ele.
func _sombra(carro: Node3D) -> void:
	# rodas e chassi; canhoes e aerofolios altos nao encostam no chao
	var caixa := _caixa_de(carro, carro.global_transform.affine_inverse(), 0.45)
	if caixa.size == Vector3.ZERO:
		return
	if _sombra_shader == null:
		_sombra_shader = Shader.new()
		_sombra_shader.code = SOMBRA
	var folga := 0.75
	var m := ShaderMaterial.new()
	m.shader = _sombra_shader
	m.set_shader_parameter("meia", Vector2(caixa.size.x, caixa.size.z) * 0.5)
	m.set_shader_parameter("folga", folga)
	var plano := PlaneMesh.new()
	plano.size = Vector2(caixa.size.x, caixa.size.z) + Vector2.ONE * folga * 2.0
	var no := MeshInstance3D.new()
	no.name = "SombraContato"
	no.mesh = plano
	no.material_override = m
	no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	no.position = Vector3(caixa.get_center().x, 0.01, caixa.get_center().z)
	carro.add_child(no)

# ---------------------------------------------------------------- carro
func _configurar_carro(pai: Node, n: Node3D, c: Dictionary) -> void:
	n.scale = Vector3.ONE * float(c.esc)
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
