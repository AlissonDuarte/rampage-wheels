## Zona queimada ao sul: ferro-velho estilizado (ardosia quente, terracota e cobre no Trim Sheet Industrial,
## carcacas leves de ~450 tris e pilhas de sucata fundidas). As tres faixas dos saltos ficam livres.
extends RefCounted

const MODELOS := "res://modelos/deserto/%s.glb"

static func construir(a: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 418
	var c := Relevo.LAMA
	var mat_ind := Formas.mat_trim_ind(Color("efe2d6"), 0.84, 0.20)
	var mat_carc_a := Formas.mat_trim_ind(Color("e8d2c0"), 0.82, 0.22)
	var mat_carc_b := Formas.mat_trim_ind(Color("c9c2be"), 0.82, 0.22)
	var brasa := Formas.mat(Color("ff7a28"), 0.5, 2.2)

	var m_ruina := Formas.malha_glb(MODELOS % "arq_ruina")
	var m_monte := Formas.malha_glb(MODELOS % "arq_sucata_monte")
	var carcacas: Array[ArrayMesh] = [
		Formas.malha_glb(MODELOS % "arq_carcaca_a"),
		Formas.malha_glb(MODELOS % "arq_carcaca_b"),
	]

	for d in [[Vector2(-19, -13), 0.5], [Vector2(19, 13), 3.6], [Vector2(-15, 21), 2.2], [Vector2(22, -22), 5.2]]:
		_ruina(a, rng, m_ruina, mat_ind, brasa, c + d[0], d[1])

	# [posicao, giro, tombo (radianos de lado), altura]
	for d in [[Vector2(-11, -2), 0.4, 0.0, 0.0], [Vector2(12, 2), 2.0, 0.12, 0.0], [Vector2(-25, 14), 1.1, PI, 0.0],
			[Vector2(27, -1), 4.0, 0.0, 0.0], [Vector2(27.6, -0.4), 4.5, 0.2, 1.7], [Vector2(12, -15), 5.5, PI * 0.5, 0.0],
			[Vector2(-10, -24), 2.7, -0.15, 0.0], [Vector2(11, 26), 0.9, 0.0, 0.0]]:
		var idx := rng.randi() % 2
		_carro_queimado(a, carcacas[idx], mat_carc_a if idx == 0 else mat_carc_b, c + d[0], d[1], d[2], d[3])

	for d in [Vector2(-28, -4), Vector2(14, -27), Vector2(29, 17), Vector2(-24, 27), Vector2(14, 12), Vector2(-12, 13)]:
		_monte(a, rng, m_monte, mat_ind, c + d)

	for d in [Vector2(-9, -12), Vector2(10, 18), Vector2(-21, 3), Vector2(19, -10), Vector2(-9, 29)]:
		for i in 2:
			a.quebravel(c + d + Vector2(i * 2.1, rng.randf_range(-0.8, 0.8)), false)

	for d in [Vector2(-19, -13), Vector2(12, -15), Vector2(29, 17)]:
		_fumaca(a, c + d)
	a.marca(c, 26.0, Color("5a4a44"))

static func _chao(a: Node3D, p: Vector2) -> Vector3:
	return Vector3(p.x, a.altura(p.x, p.y), p.y)

static func _solido(a: Node3D, tam: Vector3, pos: Vector3, giro: float, material: StringName) -> void:
	Formas.corpo(a, Formas.forma_caixa(tam), pos, Vector3(0, giro, 0)).set_meta("superficie", material)

static func _carro_queimado(a: Node3D, malha: ArrayMesh, mat: Material,
		p: Vector2, giro: float, tombo: float, alto: float) -> void:
	var pos := _chao(a, p) + Vector3(0, alto, 0)
	var base := Basis(Vector3.UP, giro) * Basis(Vector3.BACK, tombo)
	var sobe := 1.75 if absf(tombo) > 3.0 else (0.95 if absf(tombo) > 1.0 else -0.04)
	var mi := Formas.no(a, malha, mat)
	mi.transform = Transform3D(base, pos + Vector3(0, sobe, 0))
	_solido(a, Vector3(2.3, 1.6, 4.0), pos + Vector3(0, 0.8, 0), giro, &"metal")

## Pilha de sucata fundida em 1 unica malha estilizada no Trim Sheet Industrial.
static func _monte(a: Node3D, rng: RandomNumberGenerator, malha: ArrayMesh, mat: Material, p: Vector2) -> void:
	var base := _chao(a, p)
	var giro := rng.randf() * TAU
	var esc := rng.randf_range(0.95, 1.2)
	Formas.no(a, malha, mat, base, Vector3(0.0, giro, 0.0), Vector3.ONE * esc)
	Formas.corpo(a, Formas.forma_cilindro(2.3, 2.0), base + Vector3(0, 1.0, 0)).set_meta("superficie", &"metal")

## Canto de predio demolido no Trim Sheet Industrial + brasas ambar pontuais e colisoes preservadas.
static func _ruina(a: Node3D, rng: RandomNumberGenerator, malha: ArrayMesh, mat: Material, brasa: Material, p: Vector2, giro: float) -> void:
	var origem := _chao(a, p)
	Formas.no(a, malha, mat, origem, Vector3(0.0, giro, 0.0))
	var base := Transform3D(Basis(Vector3.UP, giro), origem)
	# Colisoes das duas paredes em L + laje caida
	Formas.corpo(a, Formas.forma_caixa(Vector3(8.5, 4.0, 0.6)), base * Vector3(-0.6, 2.0, -4.6), Vector3(0.0, giro, 0.0))
	Formas.corpo(a, Formas.forma_caixa(Vector3(0.6, 4.0, 8.5)), base * Vector3(-4.6, 2.0, -0.6), Vector3(0.0, giro, 0.0))
	Formas.corpo(a, Formas.forma_caixa(Vector3(3.8, 1.4, 2.4)), base * Vector3(-1.8, 0.7, -2.8), Vector3(0.0, giro, 0.0))
	# 4 brasas ambar pontuais no entulho (sem carvao preto morto)
	for i in 4:
		var pos_b := base * Vector3(rng.randf_range(-3.4, 0.2), 0.14, rng.randf_range(-3.4, 0.2))
		Formas.caixa(a, Vector3(0.28, 0.10, 0.28), brasa, pos_b, Vector3(0.0, rng.randf() * TAU, 0.0))

## Coluna de fumaca morna estilizada subindo devagar.
static func _fumaca(a: Node3D, p: Vector2) -> void:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var bola := GradientTexture2D.new()
	bola.gradient = grad
	bola.fill = GradientTexture2D.FILL_RADIAL
	bola.fill_from = Vector2(0.5, 0.5)
	bola.fill_to = Vector2(0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = bola
	var quad := QuadMesh.new()
	quad.size = Vector2(2.8, 2.8)
	quad.material = mat
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.25, 1, 0.1)
	proc.spread = 9.0
	proc.initial_velocity_min = 1.4
	proc.initial_velocity_max = 2.4
	proc.gravity = Vector3(0.25, 0.1, 0)
	proc.scale_min = 0.85
	proc.scale_max = 1.65
	var sobe := Gradient.new()
	sobe.colors = PackedColorArray([Color(0.26, 0.21, 0.20, 0.55), Color(0.50, 0.42, 0.36, 0.0)])
	var rampa := GradientTexture1D.new()
	rampa.gradient = sobe
	proc.color_ramp = rampa
	var f := GPUParticles3D.new()
	f.amount = 6 if preload("res://scripts/mobile.gd").ativo() else 14
	f.lifetime = 5.0
	f.preprocess = 5.0
	f.process_material = proc
	f.draw_pass_1 = quad
	f.position = _chao(a, p) + Vector3(0, 0.8, 0)
	f.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(12, 16, 10))
	f.visibility_range_end = 170.0
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a.add_child(f)
