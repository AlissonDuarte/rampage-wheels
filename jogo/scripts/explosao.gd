## Explosao de um carro (VFX Detona: malhas low-poly estilizadas + shaders procedurais, sem texturas, com pool).
## Mantem utilitarios (_particulas, _queimado, nuvem, _tema) usados por impacto_foguete.gd.
extends Node3D

const Detona := preload("res://scripts/vfx/explosao_detona.gd")
const Mobile := preload("res://scripts/mobile.gd")
const POOL_TAM := 6
const DURA := 5.0

static var _nuvem: ImageTexture

var tamanho := 1.4
var estilo := "" # "" = fogo; "neon" = roxo-azul (skin Neon Roxo); "gasolina" = vermelho e fumaca preta (skin Ferrugem)
var _luz: OmniLight3D
var _idade := 0.0
var _marca: StandardMaterial3D
var _detona: Node3D

## Pre-aloca o pool de explosoes dentro do no pai (0 nos criados em combate).
static func _obter_pool(pai: Node) -> Array:
	if pai.has_meta("_pool_explosoes"):
		var existente: Array = pai.get_meta("_pool_explosoes")
		if existente.size() > 0 and is_instance_valid(existente[0]):
			return existente
	var raiz := Node3D.new()
	raiz.name = "PoolExplosoes"
	pai.add_child(raiz)
	var movel: bool = Mobile.ativo()
	var lista: Array = []
	for i in POOL_TAM:
		var d: Node3D = Detona.new()
		d.name = "Detona_%d" % i
		d.perfil_mobile = movel
		d.one_shot = false
		raiz.add_child(d)
		lista.append(d)
	pai.set_meta("_pool_explosoes", lista)
	return lista

## Dispara uma explosao usando o pool do no pai (zero alocacao de nos/materiais).
static func disparar_em(pai: Node3D, pos: Vector3, tam: float, est := "") -> Node3D:
	var pool := _obter_pool(pai)
	var escolhida: Node3D = null
	var maior_tempo := -1.0
	for d: Node3D in pool:
		if not d._ativo:
			escolhida = d
			break
		if d._tempo > maior_tempo:
			maior_tempo = d._tempo
			escolhida = d
	if escolhida == null:
		return null
	_configurar_detona(escolhida, pos, tam, est)
	return escolhida

static func _configurar_detona(d: Node3D, pos: Vector3, tam: float, est: String) -> void:
	var fechado := pos.y < -2.0 # no subterraneo o fogo nao pode furar o teto
	var t := tam * (0.65 if fechado else 1.0)
	d.global_position = pos
	d.perfil_mobile = Mobile.ativo()
	d.escala = maxf(t, 0.25)
	d.aplicar_estilo(est if est != "" else "fogo")
	var espaco := d.get_world_3d().direct_space_state if d.is_inside_tree() else null
	if espaco:
		var bate := espaco.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.2, pos + Vector3.DOWN * 4.5))
		if bate:
			d.ajustar_solo(bate.position.y - pos.y, true)
		else:
			d.ajustar_solo(0.0, false)
	else:
		d.ajustar_solo(0.0, true)
	var modo_det: int = Detona.MODO_DESTRUICAO if tam >= 1.2 else Detona.MODO_ARCADE
	d.disparar(modo_det)

func _ready() -> void:
	set_process(false)
	_detona = Detona.new()
	_detona.perfil_mobile = Mobile.ativo()
	_detona.one_shot = true
	add_child(_detona)
	_configurar_detona(_detona, global_position, tamanho, estilo)
	_detona.concluiu.connect(queue_free)

## Cor da explosao no estilo atual (fogo normal ou neon).
func _tema(c: Color) -> Color:
	if estilo == "neon":
		return preload("res://scripts/skins.gd").neon(c)
	if estilo == "gasolina":
		return preload("res://scripts/skins.gd").gasolina(c)
	return c

## Textura de nuvem (ruido com borda macia), gerada uma vez.
static func nuvem() -> ImageTexture:
	if _nuvem == null:
		var ruido := FastNoiseLite.new()
		ruido.seed = 5
		ruido.frequency = 0.045
		ruido.fractal_octaves = 3
		var img := Image.create_empty(128, 128, true, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var r := Vector2(x - 63.5, y - 63.5).length() / 63.5
				var n := ruido.get_noise_2d(x, y)
				var a := clampf((1.0 - r - n * -0.55) * 1.9, 0.0, 1.0) * smoothstep(1.0, 0.72, r)
				var claro := clampf(0.82 + n * 0.6, 0.0, 1.0)
				img.set_pixel(x, y, Color(claro, claro, claro, a))
		img.generate_mipmaps()
		_nuvem = ImageTexture.create_from_image(img)
	return _nuvem

## Um jorro de placas viradas para a camera; devolve o material para ajustar o movimento.
func _particulas(quantas: int, vida: float, junto: float, brilha: bool, lado: float, pontos: Array, cores: Array) -> ParticleProcessMaterial:
	if estilo == "gasolina" and not brilha: # muito mais fumaca preta, que demora mais para sumir
		quantas = int(quantas * 1.9)
		vida *= 1.3
		lado *= 1.15
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if brilha else BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.particles_anim_h_frames = 1
	mat.particles_anim_v_frames = 1
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = nuvem()
	mat.disable_receive_shadows = true
	var movel_p: bool = preload("res://scripts/mobile.gd").ativo()
	mat.proximity_fade_enabled = (not movel_p) and lado > 1.0
	mat.proximity_fade_distance = 0.8
	mat.render_priority = 1 if brilha else 0
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * lado
	quad.material = mat
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc.angle_min = -180.0
	proc.angle_max = 180.0
	proc.scale_min = 0.6
	proc.scale_max = 1.3
	var cresce := Curve.new()
	cresce.add_point(Vector2(0, 0.35))
	cresce.add_point(Vector2(0.3, 0.85))
	cresce.add_point(Vector2(1, 1.0 if lado > 1.0 else 0.4))
	var curva := CurveTexture.new()
	curva.curve = cresce
	proc.scale_curve = curva
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(pontos)
	g.colors = PackedColorArray(Array(cores).map(_tema))
	var rampa := GradientTexture1D.new()
	rampa.gradient = g
	proc.color_ramp = rampa
	var p := GPUParticles3D.new()
	p.amount = maxi(4, int(quantas * (0.35 if movel_p else 1.0)))
	p.lifetime = vida
	p.one_shot = true
	p.explosiveness = junto
	p.randomness = 0.4
	p.draw_pass_1 = quad
	p.process_material = proc
	p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	p.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 60, 60))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0, 0.8, 0)
	add_child(p)
	proc.set_meta("no", p)
	return proc

func _queimado(t: float) -> void:
	var espaco := get_world_3d().direct_space_state
	var bate := espaco.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, global_position + Vector3.DOWN * 4.0))
	if not bate:
		return
	_marca = StandardMaterial3D.new()
	_marca.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_marca.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_marca.albedo_color = Color(0.03, 0.02, 0.02, 0.85)
	_marca.albedo_texture = nuvem()
	var m := PlaneMesh.new()
	m.size = Vector2.ONE * 7.5 * t
	var mi := Formas.no(self, m, _marca)
	mi.global_position = bate.position + Vector3.UP * 0.12
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(delta: float) -> void:
	_idade += delta
	# clarao forte que vira o tremeluzir do fogo
	var fogo := 3.0 * clampf((5.0 - _idade) / 2.0, 0.0, 1.0) * randf_range(0.75, 1.15)
	_luz.light_energy = maxf(12.0 * exp(-_idade * 5.0), fogo)
	if _marca:
		_marca.albedo_color.a = 0.85 * clampf((DURA - _idade) / 3.0, 0.0, 1.0)
