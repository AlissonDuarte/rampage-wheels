## Assa a arte da tela inicial com os modelos, texturas, plantas e carros do jogo num cenario montado para a foto:
## penhascos, arquibancadas, rampas e a plataforma. Precisa de janela (renderiza); o menu so usa as imagens prontas.
## godot --path jogo --resolution 320x180 --script res://testes/fundo_menu.gd -- --pasta=<tmp> [--so=a,b,carro:padrao]
## [--rascunho]. Depois: python arte/tela_inicial/palco_pos.py <tmp> (cor, brilho e recortes -> menu/palco).
## Direcao de arte: camera baixa (Vitrine.FOV), ACES, nevoa areia #D8A373 logo atras da plataforma, sol de fim de
## tarde #FFD4A3 com contraluz recortando o carro, poeira rente ao chao e fumaca leve no escape do carro em destaque.
extends SceneTree

const Vitrine := preload("res://scripts/vitrine.gd")
const Skins := preload("res://scripts/skins.gd")
const Escapes := preload("res://scripts/escapes.gd")
const Construcoes := preload("res://scripts/construcoes.gd")
const ALTURA := 1080

## A arena do jogo sem o mapa: so as ferramentas (rochas, plantas, tenda, varal), com chao proprio em volta da origem.
class Palco extends "res://scripts/arena.gd":
	var _n := FastNoiseLite.new()
	var _mesa_mat: ShaderMaterial
	var cartao := false

	func altura(x: float, z: float) -> float:
		var h := _n.get_noise_2d(x * 1.2, z * 1.2) * 0.45 + _n.get_noise_2d(x * 5.0, z * 5.0) * 0.08
		var perto := Vector2(x, z).length()
		h *= smoothstep(4.0, 12.0, perto)
		return h - 0.02

	func _process(_d: float) -> void:
		pass

	func _ready() -> void:
		_rng.seed = 11
		_n.seed = 4
		_n.frequency = 0.02
		_mat_rocha = _material("rocha", {"rocha_t": "rocha_cor", "rocha_n": "rocha_normal", "cascalho": "cascalho_cor"})
		for i in 6:
			var m := Formas.rocha(100 + i)
			_rochas.append(m)
			_formas_rocha.append(m.create_convex_shape())
		_mesa_mat = ShaderMaterial.new()
		_mesa_mat.shader = load("res://testes/palco_rocha.gdshader")
		_mesa_mat.set_shader_parameter("rocha_t", load("res://texturas/rocha_cor.jpg"))
		_mesa_mat.set_shader_parameter("rocha_n", load("res://texturas/rocha_normal.jpg"))
		_veg = Vegetacao.new(self)
		for m in _veg._proprios.values(): # capim seco mais palha, menos amarelo
			if (m.get_shader_parameter("tom") as Color).r > 2.0:
				m.set_shader_parameter("tom", Color(1.35, 1.08, 0.72))
		_luz()
		_chao()
		_penhascos()
		_plantas()
		_estruturas()
		_poeira()
		_veg.fechar()

	func _luz() -> void:
		var ceu := ShaderMaterial.new()
		ceu.shader = load("res://testes/palco_ceu.gdshader")
		var sky := Sky.new()
		sky.sky_material = ceu
		sky.radiance_size = Sky.RADIANCE_SIZE_512
		var env := Environment.new()
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 1.0
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 0.62
		env.tonemap_white = 6.0
		env.ssao_enabled = true
		env.ssao_radius = 0.9
		env.ssao_intensity = 2.2
		env.ssil_enabled = true
		env.ssil_radius = 3.0
		# brilho das luzes: em palco_pos.py
		# nevoa areia: comeca logo atras da plataforma e empurra rampas, arquibancadas e canyon para o fundo
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = Color("d8a373")
		env.fog_light_energy = 0.95
		env.fog_depth_begin = 13.0
		env.fog_depth_end = 190.0
		env.fog_depth_curve = 0.5
		env.fog_density = 0.95
		env.fog_sky_affect = 0.0
		var we := WorldEnvironment.new()
		we.environment = env
		add_child(we)
		var sol := DirectionalLight3D.new()
		sol.rotation_degrees = Vitrine.SOL_GRAUS
		sol.light_color = Color("ffd4a3") # golden hour
		sol.light_energy = 2.5
		sol.light_angular_distance = 0.6
		sol.shadow_enabled = true
		sol.shadow_blur = 1.2
		sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sol.directional_shadow_max_distance = 130.0
		add_child(sol)
		# contraluz do por do sol, de tras e da esquerda (rim light: recorta a silhueta do carro)
		var contra := DirectionalLight3D.new()
		contra.rotation_degrees = Vector3(-16, -141, 0)
		contra.light_color = Color("ff9c4a")
		contra.light_energy = 2.4
		add_child(contra)
		# preenchimento suave da frente: a cara do carro nao fica na sombra (so alcanca a plataforma)
		var frente := OmniLight3D.new()
		frente.position = Vector3(2.6, 3.4, 6.8)
		frente.light_color = Color("ffe6c8")
		frente.light_energy = 5.0
		frente.light_specular = 0.3
		frente.omni_range = 11.0
		add_child(frente)

	func _chao() -> void:
		var mat := _material("areia", {"cascalho": "cascalho_cor", "cascalho_n": "cascalho_normal", "rocha_t": "rocha_cor",
			"rocha_n": "rocha_normal", "grama": "grama_cor", "capim": "capim_seco_cor"})
		for faixa in [[Rect2(-30, -40, 60, 56), 0.5], [Rect2(-260, -420, 520, 382), 4.0], [Rect2(-260, -40, 231, 60), 4.0], [Rect2(29, -40, 231, 60), 4.0]]:
			var r: Rect2 = faixa[0]
			var c: float = faixa[1]
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var nx := int(r.size.x / c) + 1
			var nz := int(r.size.y / c) + 1
			for j in nz:
				for i in nx:
					var x := r.position.x + i * c
					var z := r.position.y + j * c
					st.set_color(Color(0, 0, 0))
					st.set_normal(Vector3(altura(x - 0.3, z) - altura(x + 0.3, z), 0.6, altura(x, z - 0.3) - altura(x, z + 0.3)).normalized())
					st.add_vertex(Vector3(x, altura(x, z), z))
			for j in nz - 1:
				for i in nx - 1:
					var a := j * nx + i
					for k in [a, a + 1, a + nx + 1, a, a + nx + 1, a + nx]:
						st.add_index(k)
			Formas.no(self, st.commit(), mat)
		# pedras soltas
		for i in 420:
			var p := Vector2(_rng.randf_range(-13, 13), _rng.randf_range(-22, 6.5))
			if absf(p.x) < 4.2 and p.y > -6.0 and p.y < 4.6:
				continue
			var s := _rng.randf_range(0.03, 0.10) if i % 12 else _rng.randf_range(0.16, 0.34)
			Formas.no(self, _rochas[i % 6], _mat_rocha, Vector3(p.x, altura(p.x, p.y), p.y), Vector3(0, _rng.randf() * TAU, 0), Vector3(s, s * 0.8, s))

	## Mesa de arenito: base de entulho, paredao com fendas e degraus, topo plano.
	func _mesa(c: Vector2, raio: float, alto: float, semente: int, achatar := 1.0, giro := 0.0) -> void:
		var perfil := [[0.0, 1.62], [0.10, 1.36], [0.24, 1.12], [0.27, 1.02], [0.50, 0.985], [0.53, 0.93], [0.72, 0.915], [0.75, 0.86], [0.97, 0.835], [1.0, 0.80]]
		var ru := FastNoiseLite.new()
		ru.seed = semente
		ru.frequency = 1.0
		var lados := 260
		var niveis := 46
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in niveis + 1:
			var h := float(j) / niveis
			var m := 1.0
			for k in perfil.size() - 1:
				if h >= perfil[k][0] and h <= perfil[k + 1][0]:
					m = lerpf(perfil[k][1], perfil[k + 1][1], (h - perfil[k][0]) / (perfil[k + 1][0] - perfil[k][0]))
			for i in lados:
				var a := TAU * i / lados
				var d := Vector2(cos(a), sin(a))
				var forma := 1.0 + ru.get_noise_2d(d.x * 1.3, d.y * 1.3) * 0.75
				var parede := smoothstep(0.2, 0.3, h)
				var fenda := pow(1.0 - absf(ru.get_noise_2d(d.x * 5.0 + 9.0, d.y * 5.0)) * 2.2, 3.0) * 0.17 + maxf(ru.get_noise_3d(d.x * 13.0, d.y * 13.0, h * 1.3), 0.0) * 0.12
				var miudo := ru.get_noise_3d(d.x * 24.0, d.y * 24.0, h * 9.0) * 0.045
				var r := raio * m * (forma - fenda * parede * (1.0 - h * 0.25) + miudo)
				st.add_vertex(Vector3(d.x * r, h * alto + ru.get_noise_2d(d.x * 3.0, d.y * 3.0) * alto * 0.05 * h, d.y * r * achatar))
		var topo := (niveis + 1) * lados
		st.add_vertex(Vector3(0, alto * 1.01, 0))
		for j in niveis:
			for i in lados:
				var k := (i + 1) % lados
				var a := j * lados + i
				var b := j * lados + k
				for v in [a, b + lados, b, a, a + lados, b + lados]:
					st.add_index(v)
		for i in lados:
			for v in [niveis * lados + i, topo, niveis * lados + (i + 1) % lados]:
				st.add_index(v)
		st.generate_normals()
		var no := Formas.no(self, st.commit(), _mesa_mat, Vector3(c.x, -1.2, c.y), Vector3(0, deg_to_rad(giro), 0))
		no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED

	func _penhascos() -> void:
		# esquerda: um perto e alto na beira, os outros descendo para o fundo (o ceu fica aberto no meio)
		_mesa(Vector2(-51, -62), 15.5, 28.0, 3, 1.2)
		_mesa(Vector2(-60, -30), 16.0, 36.0, 8, 1.1)
		_mesa(Vector2(-54, -128), 16.0, 25.0, 5)
		# direita, mais perto e mais alto
		_mesa(Vector2(45, -70), 13.0, 25.0, 12, 1.3)
		_mesa(Vector2(64, -52), 18.0, 38.0, 21, 1.2)
		_mesa(Vector2(57, -140), 17.0, 28.0, 14)
		# longe, na nevoa
		for d in [[-74, -225, 22, 27, 31], [-34, -300, 20, 16, 32], [20, -330, 26, 13, 33], [58, -260, 18, 24, 34], [104, -240, 26, 36, 35], [-112, -200, 28, 38, 36], [-6, -390, 34, 12, 37]]:
			_mesa(Vector2(d[0], d[1]), d[2], d[3], d[4])
		# blocos soltos no pe
		for i in 46:
			var lado := -1.0 if i % 2 else 1.0
			var x := lado * _rng.randf_range(17, 34)
			var z := _rng.randf_range(-62, -22)
			var s := _rng.randf_range(0.5, 2.0)
			_pedra(Vector3(x, altura(x, z) - 0.2, z), Vector3(s, s * 0.8, s), false)

	func _plantas() -> void:
		for d in [[-5.6, -36, 0.60], [-8.4, -43, 0.72], [9.4, -34, 0.62], [12.4, -45, 0.8], [2.8, -70, 0.7], [-2.6, -84, 0.8], [-16, -20, 0.7]]:
			_veg.plantar("palmeira", Vector3(d[0], altura(d[0], d[1]) - 0.1, d[1]), d[2])
		for d in [[-3.4, -22, 0.55], [-5.0, -30, 0.6], [3.2, -36, 0.55], [7.6, -40, 0.7], [-1.2, -46, 0.6], [16, -24, 0.7], [-13, -30, 0.7], [1.0, -60, 0.8]]:
			_veg.plantar("saguaro", Vector3(d[0], altura(d[0], d[1]) - 0.1, d[1]), d[2])
		for i in 240:
			var x := _rng.randf_range(-24, 24)
			var z := _rng.randf_range(-62, 3.5)
			if absf(x) < 5.6 and z > -20.0:
				continue
			var q := _rng.randf()
			var nome := "mato_seco" if q < 0.66 else ("galhada" if q < 0.76 else ("agave" if q < 0.86 else ("palma" if q < 0.94 else "barril")))
			_veg.plantar(nome, Vector3(x, altura(x, z) - 0.03, z), _rng.randf_range(0.35, 0.8) * (0.7 if q >= 0.76 else 1.0))
		for d in [[-6.2, 1.2], [-6.9, -1.6], [-5.6, -5.4], [6.3, 0.6], [6.9, -2.0], [5.9, -7.0], [-7.6, 2.4], [7.8, 2.6]]:
			for k in 3:
				_veg.plantar("mato_seco", Vector3(d[0] + _rng.randf_range(-0.4, 0.4), altura(d[0], d[1]) - 0.03, d[1] + _rng.randf_range(-0.4, 0.4)), _rng.randf_range(0.35, 0.6))

	func _tambor(pos: Vector2, cor: Color, deitado := false) -> void:
		var m := Vitrine._metal("PaintedMetal004", cor, 0.9, 0.25, 0.6)
		var faixa := Vitrine._metal("PaintedMetal004", Color("e8ddcc"), 0.9, 0.2, 0.6)
		var n := Node3D.new()
		n.position = Vector3(pos.x, altura(pos.x, pos.y) + (0.3 if deitado else 0.45), pos.y)
		n.rotation = Vector3(0, _rng.randf() * TAU, PI * 0.5 if deitado else 0.0)
		add_child(n)
		Formas.cilindro(n, 0.3, 0.3, 0.9, m, Vector3.ZERO, Vector3.ZERO, 24)
		Formas.cilindro(n, 0.305, 0.305, 0.26, faixa, Vector3.ZERO, Vector3.ZERO, 24)
		for y in [-0.44, -0.15, 0.15, 0.44]:
			Formas.cilindro(n, 0.325, 0.325, 0.035, m, Vector3(0, y, 0), Vector3.ZERO, 24)

	## Bandeira de pena com a arte do deserto (arte/tela_inicial/bandeira.png).
	func _pena(pos: Vector2, alto: float, giro: float) -> void:
		var n := Node3D.new()
		n.position = Vector3(pos.x, altura(pos.x, pos.y), pos.y)
		n.rotation_degrees.y = giro
		add_child(n)
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://").path_join("../arte/tela_inicial/bandeira.png"))
		img.generate_mipmaps()
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.85
		m.backlight_enabled = true
		m.backlight = Color(0.45, 0.3, 0.2)
		var pm := PlaneMesh.new()
		pm.orientation = PlaneMesh.FACE_Z
		pm.size = Vector2(alto * 0.2, alto * 0.86)
		Formas.no(n, pm, m, Vector3(alto * 0.1, alto * 0.57, 0))
		Formas.barra(n, Vector3.ZERO, Vector3(0, alto * 0.97, 0), 0.035, Formas.mat(Color("d5d8dc"), 0.4))

	func _bandeirinhas(a: Vector3, b: Vector3, qtd: int) -> void:
		var corda := Formas.mat(Color("4a3a30"))
		var cores := [Color("d8402c"), Color("f2ead8"), Color("f0a424"), Color("2f7fc0")]
		var ant := a
		for i in range(1, qtd + 1):
			var t := float(i) / qtd
			var p := a.lerp(b, t) + Vector3(0, -sin(t * PI) * 0.9, 0)
			Formas.barra(self, ant, p, 0.015, corda)
			var m := PrismMesh.new()
			m.size = Vector3(0.42, 0.55, 0.02)
			var dir := (b - a).normalized()
			Formas.no(self, m, Formas.mat(cores[i % 4]), (ant + p) * 0.5 + Vector3(0, -0.28, 0), Vector3(PI, atan2(-dir.z, dir.x), 0))
			ant = p

	func _estruturas() -> void:
		_arquibancada(Transform3D(Basis(Vector3.UP, deg_to_rad(34)), Vector3(-15.5, 0, -33)), 15.0, 1.4)
		_arquibancada(Transform3D(Basis(Vector3.UP, deg_to_rad(-38)), Vector3(15.6, 0, -23)), 15.0, 2.3)
		_pena(Vector2(-9.0, -7.0), 5.2, 14.0)
		_pena(Vector2(-6.3, -22.0), 5.2, -10.0)
		_pena(Vector2(9.6, -21.5), 5.4, 12.0)
		_pena(Vector2(12.6, -11.0), 5.0, -14.0)
		_bandeirinhas(Vector3(-16.5, 6.4, -13), Vector3(-6.3, 4.9, -22), 26)
		_bandeirinhas(Vector3(9.6, 5.1, -21.5), Vector3(15.0, 7.2, -17), 20)
		for d in [[Vector3(-11.5, 6.6, -27), Color("d8542f")], [Vector3(11.4, 7.3, -19.5), Color("e8a62a")]]:
			Formas.barra(self, Vector3(d[0].x, 0, d[0].z), d[0] + Vector3(0, 0.4, 0), 0.05, Formas.mat(Color("8a8078"), 0.4))
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for k in 24:
				for v in [[k, 0], [k + 1, 0], [k + 1, 1], [k, 0], [k + 1, 1], [k, 1]]:
					var u: float = v[0] / 24.0
					var meia := lerpf(0.52, 0.2, u)
					st.set_smooth_group(0)
					st.add_vertex(Vector3(u * 1.9, (meia if v[1] == 0 else -meia) - u * u * 0.3, sin(u * 8.0) * 0.16 * u))
			st.generate_normals()
			var pm: StandardMaterial3D = Formas.mat(d[1], 0.9).duplicate()
			pm.cull_mode = BaseMaterial3D.CULL_DISABLED
			Formas.no(self, st.commit(), pm, d[0])
		# tendas de lona
		for d in [[Vector3(-11.5, 0, -9.5), Color("e09a34"), 2.3], [Vector3(-7.8, 0, -29), Color("c8452f"), 2.0], [Vector3(6.5, 0, -37), Color("c8452f"), 2.0], [Vector3(-3.5, 0, -40), Color("e09a34"), 1.8]]:
			_barraca(d[0], d[1], d[2])
		for d in [[-8.8, -3.8, "8f3324"], [-8.2, -4.5, "8f3324"], [-9.4, -4.6, "4a5a63"], [-2.6, -21.5, "8f3324"], [-2.0, -22.1, "8a5a35"], [2.7, -21.6, "8f3324"], [3.35, -22.2, "a88a55"], [8.6, -4.0, "8f3324"], [9.3, -4.6, "8f3324"], [9.0, -10.5, "4a5a63"]]:
			_tambor(Vector2(d[0], d[1]), Color(d[2]))
		_tambor(Vector2(7.4, -7.2), Color("8f3324"), true)

	## Tufo de fumaca/poeira: ruido fractal com borda redonda que some (nada de disco liso).
	static func tufo(semente: int, falha := 0.42) -> ImageTexture:
		var ru := FastNoiseLite.new()
		ru.seed = semente
		ru.frequency = 0.016
		ru.fractal_octaves = 5
		ru.domain_warp_enabled = true
		ru.domain_warp_amplitude = 34.0
		var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		for y in 256:
			for x in 256:
				var q := Vector2(x - 127.5, y - 127.5).length() / 127.5
				var n := ru.get_noise_2d(x, y) * 1.1 + 0.5
				var a := smoothstep(falha - 0.3, falha + 0.35, n) * smoothstep(1.0, 0.15, q)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	## Poeira baixa e macia entre os planos (separa o carro do fundo).
	func _poeira() -> void:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = t
		m.albedo_color = Color(1.0, 0.74, 0.48, 0.34)
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 1.5
		for d in [[-7, 0.9, -19, 13, 4], [6, 0.9, -20, 14, 4], [0, 1.2, -30, 26, 6], [-12, 1.4, -26, 16, 6], [14, 1.4, -27, 16, 6], [2.9, 0.75, -3.4, 3.4, 1.9], [4.1, 0.9, -4.4, 3.6, 2.4], [-3.6, 0.4, -3.2, 4.0, 1.4]]:
			var q := QuadMesh.new()
			q.size = Vector2(d[3], d[4])
			Formas.no(self, q, m, Vector3(d[0], d[1], d[2])).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# poeira rente ao chao na frente e dos lados da plataforma (baixa e rala: nao vela o carro)
		var rente: StandardMaterial3D = m.duplicate()
		rente.albedo_color = Color(1.0, 0.84, 0.63, 0.8)
		rente.albedo_texture = tufo(21, 0.36)
		for d in [[-5.0, 0.5, 0.6, 5.2, 1.5], [5.4, 0.5, 0.2, 5.4, 1.5], [-6.6, 0.6, -3.2, 5.0, 1.7], [6.6, 0.6, -3.6, 5.0, 1.8], [-3.6, 0.34, 3.0, 3.6, 0.9], [4.4, 0.36, 2.6, 3.8, 1.0], [2.6, 0.7, -4.2, 5.0, 2.0], [-3.0, 0.6, -4.4, 5.0, 1.8]]:
			var q := QuadMesh.new()
			q.size = Vector2(d[3], d[4])
			Formas.no(self, q, rente, Vector3(d[0], d[1], d[2])).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# graos de areia no ar, perto do chao (pontos de luz pequenos)
		var grao := StandardMaterial3D.new()
		grao.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		grao.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		grao.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		grao.albedo_texture = t
		grao.albedo_color = Color(1.0, 0.86, 0.62, 0.55)
		for i in 90:
			var p := Vector3(_rng.randf_range(-9, 9), _rng.randf_range(0.08, 1.3), _rng.randf_range(-12, 4))
			if absf(p.x) < 2.6 and p.z > -2.5 and p.z < 2.0: # nada na frente do carro
				continue
			var q := QuadMesh.new()
			var s := _rng.randf_range(0.035, 0.08)
			q.size = Vector2(s, s)
			Formas.no(self, q, grao, p).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func _barraca(pos: Vector3, cor: Color, r: float) -> void:
		var pano := Formas.mat(cor, 0.9)
		var creme := Formas.mat(Color("f0dcb8"), 0.9)
		var pau := Formas.mat(Color("6e5140"))
		pos.y = altura(pos.x, pos.z)
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				Formas.barra(self, pos + Vector3(sx * r, 0, sz * r), pos + Vector3(sx * r, 2.1, sz * r), 0.05, pau)
		var malha := ArrayMesh.new()
		for parte in 2:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for l in 4:
				for k in range(parte, 6, 2):
					var a := Vector3(-r + k * r / 3.0, 2.1, r).rotated(Vector3.UP, l * PI * 0.5)
					var b := Vector3(-r + (k + 1) * r / 3.0, 2.1, r).rotated(Vector3.UP, l * PI * 0.5)
					Formas.tri(st, a, b, Vector3(0, 3.3, 0), Vector3(0, 2.0, 0))
					Formas.tri(st, a, b, b - Vector3(0, 0.3, 0), Vector3(0, 2.0, 0))
					Formas.tri(st, a, b - Vector3(0, 0.3, 0), a - Vector3(0, 0.3, 0), Vector3(0, 2.0, 0))
			st.commit(malha)
			malha.surface_set_material(parte, pano if parte == 0 else creme)
		Formas.no(self, malha, null, pos)

	## Arquibancada: conteineres embaixo, degraus com gente, trelica e telhado fino.
	func _arquibancada(t: Transform3D, largura: float, base: float) -> void:
		var a := Node3D.new()
		a.transform = t
		add_child(a)
		var concreto := Vitrine._metal("Metal032", Color("8d7f74"), 0.3, 0.05, 0.9)
		var aco := Vitrine._metal("Metal032", Color("5d5650"), 0.5, 0.5, 0.6)
		var telha := Vitrine._metal("MetalPlates006", Color("6a625c"), 0.35, 0.5, 0.65)
		var b := Vitrine._bloco
		# frente fechada, com faixas
		b.call(a, Vector3(largura, base, 6.4), Vector3(0, base * 0.5, -3.0), concreto)
		for k in int(largura / 1.5) + 1:
			b.call(a, Vector3(0.12, base, 0.12), Vector3(-largura * 0.5 + k * 1.5, base * 0.5, 0.24), aco)
		for k in 4:
			b.call(a, Vector3(1.9, base * 0.5, 0.05), Vector3(-largura * 0.36 + k * largura * 0.24, base * 0.62, 0.3), Formas.mat([Color("d8a02a"), Color("c23a28")][k % 2], 0.9))
		var degraus := 6
		for i in degraus:
			var y := base + 0.42 * i
			b.call(a, Vector3(largura, 0.42, 0.95), Vector3(0, y + 0.0, -0.3 - 0.9 * i), concreto)
			var x := -largura * 0.5 + 0.3
			while x < largura * 0.5 - 0.3:
				if _rng.randf() < 0.86:
					var cor := Color.from_hsv([0.02, 0.07, 0.11, 0.58, 0.0, 0.09][_rng.randi() % 6], _rng.randf_range(0.15, 0.62), _rng.randf_range(0.28, 0.85))
					var z := -0.35 - 0.9 * i
					var corpo := CapsuleMesh.new()
					corpo.radius = 0.17
					corpo.height = 0.68
					Formas.no(a, corpo, Formas.mat(cor), Vector3(x, y + 0.52, z), Vector3(0, 0, _rng.randf_range(-0.12, 0.12)))
					Formas.esfera(a, 0.115, Formas.mat(Color.from_hsv(0.06, 0.5, _rng.randf_range(0.3, 0.8))), Vector3(x, y + 0.95, z), Vector3.ONE, 8)
					if _rng.randf() < 0.22:
						Formas.barra(a, Vector3(x + 0.16, y + 0.6, z), Vector3(x + 0.26, y + 1.2, z), 0.05, Formas.mat(cor))
				x += _rng.randf_range(0.36, 0.5)
		b.call(a, Vector3(largura, 0.06, 0.06), Vector3(0, base + 0.95, 0.2), aco)
		b.call(a, Vector3(largura, 0.05, 0.05), Vector3(0, base + 0.6, 0.2), aco)
		for k in 11:
			b.call(a, Vector3(0.05, 1.0, 0.05), Vector3(-largura * 0.5 + k * largura * 0.1, base + 0.5, 0.2), aco)
		var alto := base + 0.42 * degraus + 2.3
		for k in 5:
			var x := -largura * 0.5 + 0.1 + k * (largura - 0.2) / 4.0
			b.call(a, Vector3(0.16, alto, 0.16), Vector3(x, alto * 0.5, -5.9), aco)
			b.call(a, Vector3(0.11, alto - 0.5, 0.11), Vector3(x, (alto - 0.5) * 0.5, 0.15), aco)
			Formas.barra(a, Vector3(x, alto - 0.1, -5.9), Vector3(x, alto - 0.55, 1.2), 0.06, aco)
			for q in 6: # zigue-zague da trelica
				var z0 := -5.9 + q * 1.18
				Formas.barra(a, Vector3(x, alto - 0.1 - q * 0.075, z0), Vector3(x, alto + 0.32 - q * 0.075, z0 + 0.59), 0.035, aco)
				Formas.barra(a, Vector3(x, alto + 0.32 - q * 0.075, z0 + 0.59), Vector3(x, alto - 0.17 - q * 0.075, z0 + 1.18), 0.035, aco)
		b.call(a, Vector3(largura + 0.7, 0.12, 7.9), Vector3(0, alto + 0.2, -2.3), telha, Vector3(4.0, 0, 0))
		b.call(a, Vector3(largura + 0.75, 0.26, 0.12), Vector3(0, alto - 0.08, 1.65), aco)
		for k in 4: # refletores na beira
			var x := -largura * 0.36 + k * largura * 0.24
			b.call(a, Vector3(0.5, 0.24, 0.2), Vector3(x, alto - 0.35, 1.6), aco)
			b.call(a, Vector3(0.42, 0.17, 0.03), Vector3(x, alto - 0.36, 1.72), Vitrine._liso(Color("fff0cf"), 0.0, 0.4, 4.0))

var palco: Palco
var cam: Camera3D
var vp: SubViewport
var pasta := ""
var _lados := {}

func _arg(nome: String, padrao: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nome):
			return a.substr(nome.length() + 3)
	return padrao

func _initialize() -> void:
	_rodar.call_deferred()

func _carro(nome: String, skin: String) -> Node3D:
	var perfil: GDScript = load("res://scripts/perfil.gd")
	var antes: Dictionary = perfil.skins.duplicate()
	perfil.skins[nome] = skin # so na memoria: este script nunca salva o perfil
	var c := Vitrine.carro_3d(nome)
	perfil.skins = antes
	return c

## Altura do ponto mais baixo do carro (rodas/esteira): ele pousa no chao em vez de flutuar na altura da suspensao.
func _base(c: Node3D) -> float:
	return _caixa(c).position.y * c.scale.y

func _caixa(c: Node3D) -> AABB:
	var total := AABB()
	for no in c.find_children("*", "MeshInstance3D", true, false):
		var mi := no as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var t := mi.transform
		var p: Node = mi.get_parent()
		while p != c and p is Node3D:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		# pelos vertices: a caixa da peca girada sobra e deixava o carro no ar
		for sup in mi.mesh.get_surface_count():
			var vs: PackedVector3Array = mi.mesh.surface_get_arrays(sup)[Mesh.ARRAY_VERTEX]
			for i in range(0, vs.size(), 3):
				var v := t * vs[i]
				total = AABB(v, Vector3.ZERO) if total.size == Vector3.ZERO and total.position == Vector3.ZERO else total.expand(v)
	return total

## Sombra de contato: mancha macia embaixo do carro (na foto o SSAO sozinho deixava as rodas soltas do piso).
func _contato(c: Node3D) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0.88), Color(0, 0, 0, 0.62), Color(0, 0, 0, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = t
	m.albedo_color = Color(0.10, 0.05, 0.03, 0.95)
	var caixa := _caixa(c)
	var chao := caixa.position.y + 0.02
	var meio := caixa.get_center()
	var manchas := [[meio.x, meio.z, caixa.size.x * 1.15, caixa.size.z * 1.0]]
	for sx in [-1, 1]: # uma por roda
		for sz in [-1, 1]:
			manchas.append([meio.x + sx * caixa.size.x * 0.37, meio.z + sz * caixa.size.z * 0.30, caixa.size.x * 0.42, caixa.size.z * 0.34])
	for k in manchas:
		var q := PlaneMesh.new()
		q.size = Vector2(k[2], k[3])
		var mi := Formas.no(c, q, m, Vector3(k[0], chao, k[1]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chao += 0.002

## Fumaca leve saindo do escape do lado visivel: tufos que sobem, abrem e somem. Chamar com o carro na cena.
func _fumaca(c: Node3D, nome: String) -> void:
	var bocas := []
	var cx := _caixa(c)
	for lado in [1.0, -1.0]:
		if Escapes.CANOS.has(nome):
			var k: Vector3 = Escapes.CANOS[nome].centro
			bocas.append(c.global_transform * Vector3(k.x * lado, k.y, k.z))
		else:
			var meio := cx.get_center()
			bocas.append(c.global_transform * Vector3(meio.x + lado * cx.size.x * (0.26 if nome == "tanque" else 0.36), cx.position.y + cx.size.y * (0.66 if nome == "tanque" else 0.42), cx.end.z - (0.5 if nome == "tanque" else 0.0)))
	var boca: Vector3 = bocas[0] if bocas[0].x > bocas[1].x else bocas[1]
	var deriva := -0.32 if nome == "carro" else (0.0 if nome == "tanque" else 0.3) # vento: no Buggy sai da frente do carro da rampa, para a fumaca ler contra o ceu
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var texs := []
	for k in 4:
		texs.append(Palco.tufo(40 + k, 0.22))
	for k in 16:
		var f := float(k) / 15.0
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = texs[k % 4]
		m.albedo_color = Color(0.24, 0.215, 0.205, 0.9).lerp(Color(0.46, 0.40, 0.36, 0.0), f * 0.9)
		var q := QuadMesh.new()
		q.size = Vector2.ONE * lerpf(0.24, 0.9, f)
		var no := Formas.no(c, q, m)
		no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		no.top_level = true
		# base propria (de frente para a camera): a do carro virava a face para tras
		var onde := boca + Vector3(0.02 + f * deriva + rng.randf_range(-0.07, 0.07) * f, 0.06 + f * 1.6, 0.002 * k)
		no.global_transform = Transform3D(Basis(Vector3.BACK, rng.randf() * TAU), onde)

func _rampas(variante: String) -> Node3D:
	var g := Node3D.new()
	var lados: Array = Vitrine.RAMPAS[variante]
	for i in 2:
		var r := Vitrine.rampa()
		r.position = Vector3(-5.0, 0, -17.0) if i == 0 else Vector3(5.7, 0, -17.6)
		r.rotation_degrees.y = 34.0 if i == 0 else -40.0
		g.add_child(r)
		var c := _carro(lados[i], "padrao")
		c.transform = Vitrine.pose_na_rampa()
		c.rotate_object_local(Vector3.UP, PI)
		if lados[i] == "tanque": # perto do tamanho dos outros dois, como no modelo aprovado
			c.scale *= 0.74
		c.translate_object_local(Vector3(0, -_base(c) / c.scale.y + 0.045 / c.scale.y, 0))
		_contato(c)
		r.add_child(c)
	return g

func _foto(nome: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img.get_height() > ALTURA:
		img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_LANCZOS)
	img.save_png(pasta.path_join(nome + ".png"))
	print("FUNDO ", nome)

func _rodar() -> void:
	pasta = _arg("pasta", OS.get_user_data_dir().path_join("palco"))
	DirAccess.make_dir_recursive_absolute(pasta)
	var rascunho := "--rascunho" in OS.get_cmdline_user_args()
	var alto := ALTURA if rascunho else ALTURA * 2 # 2x: palco_pos.py reduz (bordas lisas)
	vp = SubViewport.new()
	vp.size = Vector2i(roundi(alto * Vitrine.ASPECTO), alto)
	vp.msaa_3d = Viewport.MSAA_DISABLED # o MSAA cria pontos invalidos nas folhas; a foto 2x reduzida ja alisa
	vp.own_world_3d = true
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	RenderingServer.directional_shadow_atlas_set_size(4096 if rascunho else 8192, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	root.add_child(vp)
	palco = Palco.new()
	vp.add_child(palco)
	cam = Camera3D.new()
	cam.fov = Vitrine.FOV
	cam.far = 900.0
	vp.add_child(cam)
	cam.look_at_from_position(Vitrine.CAMERA, Vitrine.OLHAR)
	cam.current = true
	var plat := Vitrine.plataforma()
	palco.add_child(plat)
	var so := _arg("so", "").split(",", false)
	for v in ["a", "b"]:
		var g := _rampas(v)
		palco.add_child(g)
		if so.is_empty() or v in so:
			await _foto("palco_" + v)
		for nome in Vitrine.VARIANTE:
			if Vitrine.VARIANTE[nome] != v:
				continue
			for sk in Skins.do_carro(nome):
				if not so.is_empty() and not ("%s:%s" % [nome, sk.id]) in so:
					continue
				var c := _carro(nome, sk.id)
				c.scale = Vector3.ONE * float(Vitrine.ESCALA.get(nome, 1.0))
				c.position = Vector3(0, Vitrine.DECK_Y + 0.02 - _base(c), 0)
				c.rotation_degrees.y = Vitrine.CARRO_GIRO
				_contato(c)
				palco.add_child(c)
				_fumaca(c, nome)
				await _foto("heroi_%s_%s" % [nome, sk.id])
				palco.remove_child(c)
				c.free()
		palco.remove_child(g)
		g.free()
	quit(0)
