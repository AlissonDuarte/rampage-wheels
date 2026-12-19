## Regiao de neve: pinheiros, pedras nevadas, lago congelado, cristais, bonecos, iglu e neve caindo.
extends RefCounted

const LAGO := Vector2(232, 24)
const LAGO_RAIO := 14.0

static func construir(a: Node3D, veg) -> void:
	var c := Relevo.NEVE
	var rng: RandomNumberGenerator = a._rng
	var neve := Formas.mat(Color("eef4fb"), 0.75)
	var rocha := ShaderMaterial.new()
	rocha.shader = load("res://shaders/rocha.gdshader")
	for n in ["rocha_t", "rocha_n", "cascalho"]:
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
		var s := rng.randf_range(0.7, 1.35)
		veg.plantar("pinheiro", Vector3(p.x, y, p.y), s)
		Formas.corpo(a, Formas.forma_cilindro(0.45 * s, 5.0), Vector3(p.x, y + 2.5, p.y))
		a.marca(p, 2.0, Color("4a7a66"))
	for i in 18: # pedras com neve no topo
		var p: Vector2 = achar.call(3.5, 14.0, 70.0)
		if p == Vector2.INF:
			continue
		for k in 3:
			var q: Vector2 = p + Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5))
			var s := rng.randf_range(1.0, 2.8) if k == 0 else rng.randf_range(0.6, 1.4)
			var antes := a.get_child_count()
			a._pedra(Vector3(q.x, Relevo.altura(q.x, q.y) - s * 0.2, q.y), Vector3(s, s * 1.3, s))
			(a.get_child(antes) as MeshInstance3D).material_override = rocha
	for i in 70: # montes de neve fofa
		var p: Vector2 = c + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 72.0
		if Relevo.estrada(p) < 4.0 or p.length() > 276.0 or p.distance_to(LAGO) < LAGO_RAIO:
			continue
		var s := rng.randf_range(1.0, 2.8)
		Formas.esfera(a, s, neve, Vector3(p.x, Relevo.altura(p.x, p.y) - s * 0.22, p.y), Vector3(1.0, 0.36, rng.randf_range(0.7, 1.0)), 12)
	_lago(a, rng, neve)
	for d in [Vector2(-22, -20), Vector2(26, -34), Vector2(-40, 8)]:
		_boneco(a, c + d)
	_iglu(a, c + Vector2(-34, 34), neve)
	_flocos(a)

static func _lago(a: Node3D, rng: RandomNumberGenerator, neve: Material) -> void:
	var y := Relevo.altura(LAGO.x, LAGO.y)
	var gelo := Formas.mat(Color(0.55, 0.82, 0.95, 0.82), 0.04)
	Formas.cilindro(a, LAGO_RAIO, LAGO_RAIO, 0.08, gelo, Vector3(LAGO.x, y + 0.08, LAGO.y), Vector3.ZERO, 32)
	var cristal := Formas.mat(Color(0.6, 0.9, 1.0, 0.78), 0.05)
	for i in 30: # borda de neve e cristais em grupos
		var ang := TAU * i / 30.0
		var p := LAGO + Vector2.from_angle(ang) * (LAGO_RAIO + 0.6)
		Formas.esfera(a, rng.randf_range(1.0, 1.7), neve, Vector3(p.x, y - 0.25, p.y), Vector3(1, 0.4, 1), 10)
		if i % 5 == 0:
			var q := LAGO + Vector2.from_angle(ang) * (LAGO_RAIO + 2.5)
			for k in 5:
				var h := rng.randf_range(1.4, 4.2)
				var rot := Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))
				Formas.cilindro(a, 0.0, h * 0.16, h, cristal, Vector3(q.x + rng.randf_range(-1.3, 1.3), y + h * 0.4, q.y + rng.randf_range(-1.3, 1.3)), rot, 5)
			Formas.corpo(a, Formas.forma_cilindro(1.2, 3.0), Vector3(q.x, y + 1.5, q.y))

static func _boneco(a: Node3D, p: Vector2) -> void:
	var y := Relevo.altura(p.x, p.y)
	var branco := Formas.mat(Color("f6f9ff"), 0.7)
	var carvao := Formas.mat(Color("2a2a30"), 0.6)
	var n := Node3D.new()
	n.position = Vector3(p.x, y, p.y)
	n.rotation.y = atan2(-p.x + Relevo.NEVE.x, -p.y + Relevo.NEVE.y)
	a.add_child(n)
	for d in [[1.1, 0.9], [0.8, 2.3], [0.55, 3.4]]:
		Formas.esfera(n, d[0], branco, Vector3(0, d[1], 0))
	for s in [-0.2, 0.2]:
		Formas.esfera(n, 0.09, carvao, Vector3(s, 3.55, 0.5))
		Formas.barra(n, Vector3(s * 3.0, 2.4, 0), Vector3(s * 9.0, 3.2, 0.2), 0.07, Formas.mat(Color("6b4a35")))
	Formas.cilindro(n, 0.0, 0.14, 0.8, Formas.mat(Color("ff8a2a")), Vector3(0, 3.35, 0.85), Vector3(PI * 0.5, 0, 0), 8)
	Formas.anel(n, 0.42, 0.66, Formas.mat(Color("d8453b")), Vector3(0, 2.95, 0))
	Formas.cilindro(n, 0.42, 0.42, 0.7, carvao, Vector3(0, 4.2, 0))
	Formas.cilindro(n, 0.65, 0.65, 0.1, carvao, Vector3(0, 3.88, 0))
	Formas.corpo(a, Formas.forma_cilindro(1.0, 3.5), Vector3(p.x, y + 1.75, p.y))

static func _iglu(a: Node3D, p: Vector2, neve: Material) -> void:
	var y := Relevo.altura(p.x, p.y)
	var bloco := Formas.mat(Color("dcebf8"), 0.6)
	var raio := 5.0
	for nivel in 6:
		var elev := nivel / 6.0 * PI * 0.48
		var n := int(20 * cos(elev)) + 3
		for i in n:
			var ang := TAU * (i + 0.5 * (nivel % 2)) / n
			if nivel < 3 and absf(angle_difference(ang, PI)) < 0.42:
				continue # porta
			var pos := Vector3(p.x + cos(ang) * cos(elev) * raio, y + sin(elev) * raio + 0.55, p.y + sin(ang) * cos(elev) * raio)
			var tam := Vector3(TAU * raio * cos(elev) / n * 0.95, 1.25, 0.9)
			var mi := Formas.caixa(a, tam, bloco if (i + nivel) % 2 == 0 else neve, pos)
			mi.basis = Basis(Vector3.UP, PI * 0.5 - ang) * Basis(Vector3.RIGHT, -elev)
			if nivel < 3:
				Formas.corpo(a, Formas.forma_caixa(tam), pos).basis = mi.basis
	Formas.esfera(a, 1.6, neve, Vector3(p.x, y + raio + 0.1, p.y), Vector3(1, 0.4, 1), 12)

static func _flocos(a: Node3D) -> void:
	var m := QuadMesh.new()
	m.size = Vector2(0.11, 0.11)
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
	p.amount = 1500 if preload("res://scripts/mobile.gd").ativo() else 5000
	p.lifetime = 8.0
	p.preprocess = 8.0
	p.draw_pass_1 = m
	p.process_material = proc
	p.position = Vector3(Relevo.NEVE.x, 22.0, Relevo.NEVE.y)
	p.visibility_aabb = AABB(Vector3(-70, -30, -70), Vector3(140, 40, 140))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if preload("res://scripts/mobile.gd").ativo():
		p.add_to_group("particulas_decorativas")
	a.add_child(p)
