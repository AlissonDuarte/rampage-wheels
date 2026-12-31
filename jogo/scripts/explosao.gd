## Explosao de um carro: os efeitos do ExplosionFX em tamanho grande, mais bola de fogo,
## coluna de fumaca preta, brasas, clarao e marca queimada no chao.
extends Node3D

const CHAO := preload("res://assets/BinbunVFX_Vol2/ExplosionFX/effects/ground/vfx_ground_explosion_01.tscn")
const AR := preload("res://assets/BinbunVFX_Vol2/ExplosionFX/effects/air/vfx_air_explosion_01.tscn")
const DURA := 9.0
const DURA_MOVEL := 5.5
const MAX_ATIVAS_MOVEL := 2

static var _nuvem: ImageTexture
static var _ativas_movel := 0

var tamanho := 1.4
var estilo := "" # "" = fogo; "neon" = roxo-azul (skin Neon Roxo); "gasolina" = vermelho e fumaca preta (skin Ferrugem)
var _luz := OmniLight3D.new()
var _idade := 0.0
var _marca: StandardMaterial3D
var _contou_movel := false

func _exit_tree() -> void:
	if _contou_movel:
		_contou_movel = false
		_ativas_movel = maxi(0, _ativas_movel - 1)

func _ready() -> void:
	var movel: bool = preload("res://scripts/mobile.gd").ativo()
	var fechado := global_position.y < -2.0 # no subterraneo o fogo nao pode furar o teto
	var t := tamanho * (0.65 if fechado else 1.0)
	var lotado := movel and _ativas_movel >= MAX_ATIVAS_MOVEL
	if movel and not lotado:
		_contou_movel = true
		_ativas_movel += 1
	if not movel:
		_efeito(CHAO, Vector3.ZERO, t * 2.1, 0.0)
		_efeito(AR, Vector3(0, 1.4 * t, 0), t * 1.6, 0.12)
		_efeito(AR, Vector3(1.6 * t, 0.9 * t, -1.1 * t), t * 0.9, 0.32)
	elif not lotado:
		_efeito(CHAO if t >= 1.2 else AR, Vector3.ZERO, t * 1.9, 0.0)
	var sobe := 0.25 if fechado else 1.0

	# bola de fogo: amarelo no miolo, laranja, vermelho escuro
	var fogo := _particulas(70, 1.5, 0.92, true, 3.2 * t,
		[0.0, 0.18, 0.5, 0.8, 1.0], [Color(1, 0.95, 0.65), Color(1, 0.62, 0.1), Color(0.95, 0.24, 0.02), Color(0.35, 0.04, 0.0, 0.6), Color(0.1, 0, 0, 0)])
	fogo.emission_sphere_radius = 1.0 * t
	fogo.direction = Vector3(0, 1, 0)
	fogo.spread = 85.0
	fogo.initial_velocity_min = 2.0 * t
	fogo.initial_velocity_max = 8.0 * t
	fogo.damping_min = 6.0
	fogo.damping_max = 9.0
	fogo.gravity = Vector3(0, 3.0 * sobe, 0)

	# fumaca preta que sobe e abre, saindo por 1,6 s
	var fumaca := _particulas(90, 5.5, 0.15, false, 4.6 * t,
		[0.0, 0.08, 0.3, 0.75, 1.0], [Color(0.45, 0.16, 0.03, 0.0), Color(0.16, 0.08, 0.04, 0.95), Color(0.045, 0.04, 0.04, 0.95), Color(0.1, 0.095, 0.095, 0.6), Color(0.2, 0.19, 0.19, 0)])
	fumaca.emission_sphere_radius = 1.1 * t
	fumaca.direction = Vector3(0.15, 1, 0.05)
	fumaca.spread = 35.0
	fumaca.initial_velocity_min = 2.0 * t * sobe
	fumaca.initial_velocity_max = 6.0 * t * sobe
	fumaca.damping_min = 1.2
	fumaca.damping_max = 2.2
	fumaca.gravity = Vector3(0.5, 2.0 * sobe, 0.2)

	# chamas que continuam queimando no lugar do carro
	var chamas := _particulas(36, 0.9, 0.0, true, 1.7 * t,
		[0.0, 0.25, 0.65, 1.0], [Color(1, 0.8, 0.3, 0.0), Color(1, 0.55, 0.06), Color(0.85, 0.16, 0.0, 0.8), Color(0.15, 0, 0, 0)])
	chamas.emission_sphere_radius = 1.2 * t
	chamas.direction = Vector3.UP
	chamas.spread = 12.0
	chamas.initial_velocity_min = 1.0
	chamas.initial_velocity_max = 3.0 * sobe
	chamas.gravity = Vector3(0, 2.0 * sobe, 0)
	var queima := chamas.get_meta("no") as GPUParticles3D
	queima.one_shot = false
	get_tree().create_timer(7.0 if estilo == "gasolina" else 4.0).timeout.connect(func(): if is_instance_valid(queima): queima.emitting = false)

	var brasas := _particulas(110, 2.4, 0.95, true, 0.16,
		[0.0, 0.5, 1.0], [Color(1, 0.9, 0.5), Color(1, 0.4, 0.05), Color(0.5, 0.05, 0, 0)])
	brasas.emission_sphere_radius = 0.8 * t
	brasas.direction = Vector3.UP
	brasas.spread = 75.0
	brasas.initial_velocity_min = 7.0
	brasas.initial_velocity_max = 20.0
	brasas.gravity = Vector3(0, -14.0, 0)

	_luz.position = Vector3(0, 2.0, 0)
	_luz.light_color = _tema(Color("ff8a30"))
	_luz.omni_range = 18.0 * t
	_luz.light_energy = 12.0
	add_child(_luz)
	_queimado(t)
	get_tree().create_timer(DURA_MOVEL if movel else DURA).timeout.connect(queue_free)

func _efeito(cena: PackedScene, pos: Vector3, escala: float, atraso: float) -> void:
	if atraso > 0.0:
		await get_tree().create_timer(atraso).timeout
	var e: Node3D = cena.instantiate()
	e.one_shot = true
	# a animacao do pacote vem em loop e explodia de novo a cada 2,6 s
	e.get_node("AnimationPlayer").get_animation("main").loop_mode = Animation.LOOP_NONE
	# os materiais do pacote sao compartilhados entre todas as copias da cena: cada explosao leva os seus,
	# senao a cor de uma (ex.: neon) vaza para as que explodem ao mesmo tempo
	var movel: bool = preload("res://scripts/mobile.gd").ativo()
	for no in e.get_children():
		if movel and (no is AudioStreamPlayer3D or no is OmniLight3D):
			no.queue_free()
			continue
		if no is GeometryInstance3D:
			no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if no.material_override != null:
				no.material_override = no.material_override.duplicate()
		if movel and no is GPUParticles3D:
			var gp := no as GPUParticles3D
			if gp.draw_pass_1 is SphereMesh:
				var orig: SphereMesh = gp.draw_pass_1
				var leve := orig.duplicate() as SphereMesh
				var denso: bool = gp.amount >= 16
				leve.radial_segments = 12 if denso else 16
				leve.rings = 6 if denso else 8
				if denso:
					leve.radius = orig.radius * 1.15
					leve.height = orig.height * 1.15
				gp.draw_pass_1 = leve
			elif gp.draw_pass_1 is CylinderMesh:
				var orig_c: CylinderMesh = gp.draw_pass_1
				var leve_c := orig_c.duplicate() as CylinderMesh
				leve_c.radial_segments = 14
				leve_c.rings = 1
				gp.draw_pass_1 = leve_c
			if gp.amount >= 8:
				var teto: int = 32 if gp.draw_pass_1 is QuadMesh else 20
				gp.amount = mini(teto, maxi(4, roundi(gp.amount * 0.45)))
	e.position = pos
	e.scale = Vector3.ONE * escala
	add_child(e)
	if estilo == "neon":
		# o pacote soma luz (emissao alta): cores saturadas, senao tudo estoura em branco
		e.primary_color = Color(0.22, 0.45, 1.0) # azul eletrico
		e.secondary_color = Color(0.62, 0.1, 0.95) # violeta
		e.tertiary_color = Color(0.05, 0.03, 0.12)
		e.light_color = Color("7a5cff")
	elif estilo == "gasolina":
		e.primary_color = Color(1.0, 0.08, 0.02) # vermelho forte
		e.secondary_color = Color(0.6, 0.0, 0.0)
		e.tertiary_color = Color(0.012, 0.01, 0.01) # fumaca de oleo
		e.light_color = Color("ff2a10")
		e.emission = 1.35
	else:
		e.primary_color = Color(1.0, 0.45, 0.06)
		e.secondary_color = Color(0.85, 0.1, 0.0)
		e.tertiary_color = Color(0.035, 0.03, 0.03)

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
