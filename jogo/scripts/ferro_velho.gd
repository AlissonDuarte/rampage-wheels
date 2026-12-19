## Zona queimada ao sul (o antigo lamacal): ferro-velho com carros carbonizados, sucata
## amontoada e predios demolidos. As tres faixas que levam aos saltos ficam livres.
extends RefCounted

const Construcoes := preload("res://scripts/construcoes.gd")
const CARROS := [preload("res://modelos/carro.glb"), preload("res://modelos/interceptador.glb")]

static func construir(a: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 418
	var c := Relevo.LAMA
	var mats := {
		"carvao": Formas.mat(Color("201c1b"), 0.95),
		"fuligem": Formas.mat(Color("37302d"), 0.95),
		"ferrugem": Formas.mat(Color("6b3a24"), 0.8),
		"chapa": Formas.mat(Color("5a5d61"), 0.5),
		"reboco": Formas.mat(Color("8d8178"), 0.95),
		"tijolo": Formas.mat(Color("7c4636"), 0.95),
		"brasa": Formas.mat(Color("ff6a1e"), 0.5, 2.2),
	}
	for d in [[Vector2(-19, -13), 0.5], [Vector2(19, 13), 3.6], [Vector2(-15, 21), 2.2], [Vector2(22, -22), 5.2]]:
		_ruina(a, rng, mats, c + d[0], d[1])
	var carcacas: Array = []
	for cena in CARROS:
		carcacas.append(_carcaca(cena))
	# [posicao, giro, tombo (radianos de lado), altura]
	for d in [[Vector2(-11, -2), 0.4, 0.0, 0.0], [Vector2(12, 2), 2.0, 0.12, 0.0], [Vector2(-25, 14), 1.1, PI, 0.0],
			[Vector2(27, -1), 4.0, 0.0, 0.0], [Vector2(27.6, -0.4), 4.5, 0.2, 1.7], [Vector2(12, -15), 5.5, PI * 0.5, 0.0],
			[Vector2(-10, -24), 2.7, -0.15, 0.0], [Vector2(11, 26), 0.9, 0.0, 0.0]]:
		_carro_queimado(a, rng, mats, carcacas[rng.randi() % 2], c + d[0], d[1], d[2], d[3])
	for d in [Vector2(-28, -4), Vector2(14, -27), Vector2(29, 17), Vector2(-24, 27), Vector2(14, 12), Vector2(-12, 13)]:
		_monte(a, rng, mats, c + d)
	for d in [Vector2(-9, -12), Vector2(10, 18), Vector2(-21, 3), Vector2(19, -10), Vector2(-9, 29)]:
		for i in 2:
			a.quebravel(c + d + Vector2(i * 2.1, rng.randf_range(-0.8, 0.8)), false)
	for d in [Vector2(-19, -13), Vector2(12, -15), Vector2(29, 17)]:
		_fumaca(a, c + d)
	a.marca(c, 26.0, Color("453c38"))

static func _chao(a: Node3D, p: Vector2) -> Vector3:
	return Vector3(p.x, a.altura(p.x, p.y), p.y)

## Junta as pecas do carro do jogo numa malha so, para virar carcaca.
static func _carcaca(cena: PackedScene) -> ArrayMesh:
	var no := cena.instantiate()
	var st := SurfaceTool.new()
	_juntar(st, no, Transform3D.IDENTITY)
	no.free()
	return st.commit()

static func _juntar(st: SurfaceTool, no: Node, antes: Transform3D) -> void:
	var t := antes
	if no is Node3D:
		t = antes * (no as Node3D).transform
	if no is MeshInstance3D and not no.name.begins_with("elo"):
		var malha: Mesh = no.mesh
		for s in malha.get_surface_count():
			st.append_from(malha, s, t)
	for filho in no.get_children():
		_juntar(st, filho, t)

static func _solido(a: Node3D, tam: Vector3, pos: Vector3, giro: float, material: StringName) -> void:
	Formas.corpo(a, Formas.forma_caixa(tam), pos, Vector3(0, giro, 0)).set_meta("superficie", material)

static func _carro_queimado(a: Node3D, rng: RandomNumberGenerator, mats: Dictionary, malha: ArrayMesh,
		p: Vector2, giro: float, tombo: float, alto: float) -> void:
	var pos := _chao(a, p) + Vector3(0, alto, 0)
	var base := Basis(Vector3.UP, giro) * Basis(Vector3.BACK, tombo)
	# capotado ou de lado, o carro apoia no teto ou na porta
	var sobe := 2.0 if absf(tombo) > 3.0 else (1.0 if absf(tombo) > 1.0 else -0.18)
	var mi := Formas.no(a, malha, mats.ferrugem if rng.randf() < 0.3 else mats.carvao)
	mi.transform = Transform3D(base, pos + Vector3(0, sobe, 0))
	_solido(a, Vector3(2.3, 1.6, 4.0), pos + Vector3(0, 0.8, 0), giro, &"metal")
	for i in 7: # pecas soltas em volta
		var q := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.8, 3.6)
		Formas.caixa(a, Vector3(rng.randf_range(0.3, 1.1), 0.08, rng.randf_range(0.2, 0.7)), mats.fuligem if i % 2 == 0 else mats.ferrugem,
			_chao(a, q) + Vector3(0, 0.06, 0), Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))

## Pilha de chapas, canos e pneus.
static func _monte(a: Node3D, rng: RandomNumberGenerator, mats: Dictionary, p: Vector2) -> void:
	var base := _chao(a, p)
	var tipos := [mats.ferrugem, mats.chapa, mats.fuligem, mats.carvao]
	for i in 46:
		var raio := rng.randf() * 3.0
		var pos := base + Vector3(cos(i * 2.4) * raio, rng.randf_range(0.0, 2.6) * (1.0 - raio / 3.4), sin(i * 2.4) * raio)
		var rot := Vector3(rng.randf_range(-0.9, 0.9), rng.randf() * TAU, rng.randf_range(-0.9, 0.9))
		var m: Material = tipos[rng.randi() % tipos.size()]
		if i % 5 == 0:
			Formas.cilindro(a, 0.16, 0.16, rng.randf_range(1.6, 3.6), m, pos, rot + Vector3(0, 0, 1.2), 6)
		elif i % 9 == 0:
			var pneu := TorusMesh.new()
			pneu.inner_radius = 0.3
			pneu.outer_radius = 0.62
			pneu.rings = 12
			pneu.ring_segments = 6
			Formas.no(a, pneu, mats.carvao, pos, rot)
		else:
			Formas.caixa(a, Vector3(rng.randf_range(0.6, 2.0), rng.randf_range(0.06, 0.45), rng.randf_range(0.4, 1.3)), m, pos, rot)
	Formas.corpo(a, Formas.forma_cilindro(2.3, 2.0), base + Vector3(0, 1.0, 0)).set_meta("superficie", &"metal")

## Canto de predio demolido: duas paredes quebradas, laje caida, vergalhoes e entulho.
static func _ruina(a: Node3D, rng: RandomNumberGenerator, mats: Dictionary, p: Vector2, giro: float) -> void:
	var o := Construcoes.Obra.new(a, _chao(a, p), giro)
	for parede in 2:
		var alturas := [rng.randf_range(3.6, 5.2), rng.randf_range(2.4, 4.0), 0.9, rng.randf_range(1.8, 3.4), rng.randf_range(0.6, 1.6)]
		for i in alturas.size():
			var alto: float = alturas[i]
			var ao_longo := -4.0 + i * 1.7
			var pos := Vector3(ao_longo, alto * 0.5, -4.6) if parede == 0 else Vector3(-4.6, alto * 0.5, ao_longo)
			var tam := Vector3(1.7, alto, 0.45) if parede == 0 else Vector3(0.45, alto, 1.7)
			o.bloco(mats.reboco if (i + parede) % 3 != 0 else mats.tijolo, tam, pos)
			# topo dentado e fuligem na base
			o.caixa(mats.tijolo, Vector3(0.6, 0.5, 0.5), pos + Vector3(0.3 if parede == 0 else 0.0, alto * 0.5 + 0.15, 0.0 if parede == 0 else 0.3), Vector3(0, 0, 0.5))
			o.caixa(mats.carvao, tam * Vector3(1.04, 0.0, 1.04) + Vector3(0, minf(alto, 0.9), 0), Vector3(pos.x, minf(alto, 0.9) * 0.5, pos.z))
			if i % 2 == 0:
				for k in 3:
					o.caixa(mats.ferrugem, Vector3(0.06, 1.1, 0.06), pos + Vector3(-0.4 + k * 0.4 if parede == 0 else 0.0, alto * 0.5 + 0.4, 0.0 if parede == 0 else -0.4 + k * 0.4),
						Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5)))
	o.caixa(mats.reboco, Vector3(4.2, 0.35, 3.0), Vector3(-1.8, 1.0, -2.6), Vector3(0.5, 0.2, -0.12)) # laje caida
	o.colisao(Vector3(3.8, 1.4, 2.4), Vector3(-1.8, 0.7, -2.8))
	for i in 34:
		var pos := Vector3(rng.randf_range(-4.2, 1.5), 0.0, rng.randf_range(-4.2, 1.5))
		var s := rng.randf_range(0.2, 0.7)
		o.caixa([mats.reboco, mats.tijolo, mats.fuligem][i % 3], Vector3(s, s * 0.6, s), pos + Vector3(0, s * 0.2, 0),
			Vector3(rng.randf(), rng.randf() * TAU, rng.randf()))
	for i in 6: # brasas acesas no entulho
		o.caixa(mats.brasa, Vector3(0.22, 0.08, 0.22), Vector3(rng.randf_range(-3.6, 0.0), 0.09, rng.randf_range(-3.6, 0.0)), Vector3(0, rng.randf() * TAU, 0))
	o.fim()

## Coluna de fumaca escura subindo devagar.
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
	quad.size = Vector2(2.6, 2.6)
	quad.material = mat
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.25, 1, 0.1)
	proc.spread = 9.0
	proc.initial_velocity_min = 1.4
	proc.initial_velocity_max = 2.4
	proc.gravity = Vector3(0.25, 0.1, 0)
	proc.scale_min = 0.8
	proc.scale_max = 1.6
	var sobe := Gradient.new()
	sobe.colors = PackedColorArray([Color(0.09, 0.08, 0.08, 0.7), Color(0.34, 0.30, 0.29, 0.0)])
	var rampa := GradientTexture1D.new()
	rampa.gradient = sobe
	proc.color_ramp = rampa
	var f := GPUParticles3D.new()
	f.amount = 8 if preload("res://scripts/mobile.gd").ativo() else 18
	f.lifetime = 5.0
	f.preprocess = 5.0
	f.process_material = proc
	f.draw_pass_1 = quad
	f.position = _chao(a, p) + Vector3(0, 0.8, 0)
	f.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(12, 16, 10))
	f.visibility_range_end = 180.0
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a.add_child(f)
