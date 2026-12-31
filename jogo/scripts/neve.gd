## Setor Artico do Parque: pinheiros chunky, pedras nevadas, lago congelado cristalino,
## cristais opacos, bonecos de neve e iglu esculpido (Hi3D) e neve caindo leve no celular.
extends RefCounted

const LAGO := Vector2(232, 24)
const LAGO_RAIO := 14.0
const MODELOS := "res://modelos/deserto/%s.glb"

static func construir(a: Node3D, veg) -> void:
	var c := Relevo.NEVE
	var rng: RandomNumberGenerator = a._rng
	var neve := Formas.mat(Color("eef5fc"), 0.80)
	var rocha := ShaderMaterial.new()
	rocha.shader = load("res://shaders/rocha.gdshader")
	for n in ["rocha_t", "rocha_n"]:
		rocha.set_shader_parameter(n, a._mat_rocha.get_shader_parameter(n))
	rocha.set_shader_parameter("neve_tudo", 1.0)
	var ocupado: Array[Vector2] = [LAGO, c, c + Vector2(-34, 34)]
	var achar := func(folga: float, r0: float, r1: float) -> Vector2:
		for tentativa in 60:
			var p: Vector2 = c + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(r0, r1)
			if p.length() > 276.0 or Relevo.estrada(p) < 5.0 or p.distance_to(LAGO) < LAGO_RAIO + folga:
				continue
			var livre := true
			for q in ocupado:
				if p.distance_to(q) < folga * 2.0:
					livre = false
					break
			if livre:
				ocupado.append(p)
				return p
		return Vector2.INF
	for i in 75:
		var p: Vector2 = achar.call(3.4, 18.0, 74.0)
		if p == Vector2.INF:
			continue
		var y := Relevo.altura(p.x, p.y)
		var s := rng.randf_range(0.75, 1.32)
		veg.plantar("pinheiro", Vector3(p.x, y, p.y), s)
		Formas.corpo(a, Formas.forma_cilindro(0.45 * s, 5.0), Vector3(p.x, y + 2.5, p.y))
		a.marca(p, 2.0, Color("4a7a66"))
	for i in 18: # rochas de deserto cobertas por mantos gordos de neve
		var p: Vector2 = achar.call(3.5, 14.0, 70.0)
		if p == Vector2.INF:
			continue
		for k in 3:
			var q: Vector2 = p + Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5))
			var s := rng.randf_range(1.0, 2.8) if k == 0 else rng.randf_range(0.6, 1.4)
			var antes := a.get_child_count()
			a._pedra(Vector3(q.x, Relevo.altura(q.x, q.y) - s * 0.2, q.y), Vector3(s, s * 1.3, s))
			(a.get_child(antes) as MeshInstance3D).material_override = rocha
	for i in 55: # montes de neve fofa arredondados
		var p: Vector2 = c + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 72.0
		if Relevo.estrada(p) < 4.0 or p.length() > 276.0 or p.distance_to(LAGO) < LAGO_RAIO:
			continue
		var s := rng.randf_range(1.1, 2.8)
		Formas.esfera(a, s, neve, Vector3(p.x, Relevo.altura(p.x, p.y) - s * 0.24, p.y), Vector3(1.0, 0.34, rng.randf_range(0.75, 1.0)), 10)
	_lago(a, rng, neve)
	for d in [Vector2(-22, -20), Vector2(26, -34), Vector2(-40, 8)]:
		_boneco(a, c + d)
	_iglu(a, c + Vector2(-34, 34))
	_flocos(a)

static func _lago(a: Node3D, rng: RandomNumberGenerator, neve: Material) -> void:
	var y := Relevo.altura(LAGO.x, LAGO.y)
	# Gelo cristalino opaco estilizado (sem overdraw nem erro de ordenacao alpha no mobile)
	var gelo := StandardMaterial3D.new()
	gelo.albedo_color = Color("76d4f2")
	gelo.roughness = 0.14
	gelo.metallic = 0.0
	gelo.metallic_specular = 0.65
	Formas.cilindro(a, LAGO_RAIO, LAGO_RAIO, 0.08, gelo, Vector3(LAGO.x, y + 0.08, LAGO.y), Vector3.ZERO, 32).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cr := Formas.cena_glb(MODELOS % "neve_cristais", false)
	for i in 30:
		var ang := TAU * i / 30.0
		var p := LAGO + Vector2.from_angle(ang) * (LAGO_RAIO + 0.6)
		Formas.esfera(a, rng.randf_range(1.0, 1.7), neve, Vector3(p.x, y - 0.25, p.y), Vector3(1, 0.38, 1), 10)
		if i % 5 == 0:
			var q := LAGO + Vector2.from_angle(ang) * (LAGO_RAIO + 2.5)
			var esc := rng.randf_range(0.95, 1.25)
			Formas.no(a, cr[0], cr[1], Vector3(q.x, y - 0.05, q.y), Vector3(0.0, rng.randf() * TAU, 0.0), Vector3.ONE * esc)
			Formas.corpo(a, Formas.forma_cilindro(1.2, 3.0), Vector3(q.x, y + 1.5, q.y))

static func _boneco(a: Node3D, p: Vector2) -> void:
	var y := Relevo.altura(p.x, p.y)
	var giro := atan2(-p.x + Relevo.NEVE.x, -p.y + Relevo.NEVE.y)
	var bm := Formas.cena_glb(MODELOS % "hi3d_boneco_neve", true, 0.85, 0.16)
	Formas.no(a, bm[0], bm[1], Vector3(p.x, y, p.y), Vector3(0.0, giro, 0.0))
	Formas.corpo(a, Formas.forma_cilindro(1.0, 3.5), Vector3(p.x, y + 1.75, p.y))

static func _iglu(a: Node3D, p: Vector2) -> void:
	var y := Relevo.altura(p.x, p.y)
	# 1 unica malha esculpida (substitui ~100 caixas soltas); porta virada para -X (praca da neve)
	var ig := Formas.cena_glb(MODELOS % "hi3d_iglu", true, 0.82, 0.18)
	Formas.no(a, ig[0], ig[1], Vector3(p.x, y, p.y), Vector3(0.0, -PI * 0.5, 0.0), Vector3.ONE * 1.22)
	# Anel de colisao leve com 7 segmentos mantendo a entrada aberta em ang = PI (-X)
	var raio := 4.85
	for i in 8:
		var ang := TAU * float(i) / 8.0
		if absf(angle_difference(ang, PI)) < 0.45:
			continue
		var pos := Vector3(p.x + cos(ang) * raio, y + 1.8, p.y + sin(ang) * raio)
		var tam := Vector3(3.6, 3.6, 1.0)
		Formas.corpo(a, Formas.forma_caixa(tam), pos).basis = Basis(Vector3.UP, PI * 0.5 - ang)

static func _flocos(a: Node3D) -> void:
	var movel := preload("res://scripts/mobile.gd").ativo()
	var m := QuadMesh.new()
	m.size = Vector2(0.16, 0.16)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var bolinha := GradientTexture2D.new()
	bolinha.gradient = Gradient.new()
	bolinha.gradient.set_color(0, Color.WHITE)
	bolinha.gradient.set_color(1, Color(1, 1, 1, 0))
	bolinha.fill = GradientTexture2D.FILL_RADIAL
	bolinha.fill_from = Vector2(0.5, 0.5)
	bolinha.fill_to = Vector2(0.5, 0.0)
	mat.albedo_texture = bolinha
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = mat
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(58, 1, 58)
	proc.direction = Vector3(0.3, -1, 0.1)
	proc.spread = 12.0
	proc.initial_velocity_min = 2.0
	proc.initial_velocity_max = 3.5
	proc.gravity = Vector3(0, -0.3, 0)
	proc.turbulence_enabled = true
	proc.turbulence_noise_strength = 0.6
	proc.turbulence_influence_min = 0.03
	proc.turbulence_influence_max = 0.08
	var p := GPUParticles3D.new()
	p.amount = 240 if movel else 1600
	p.lifetime = 8.0
	p.preprocess = 8.0
	p.draw_pass_1 = m
	p.process_material = proc
	p.position = Vector3(Relevo.NEVE.x, 22.0, Relevo.NEVE.y)
	p.visibility_aabb = AABB(Vector3(-70, -30, -70), Vector3(140, 40, 140))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if movel:
		p.add_to_group("particulas_decorativas")
	a.add_child(p)
