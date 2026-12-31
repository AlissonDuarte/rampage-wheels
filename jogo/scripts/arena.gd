@tool
## Arena 1, "Parque do Deserto". Montada por codigo: mude as constantes e reabra a cena.
extends "res://scripts/arena_base.gd"

const METADE := 360.0 # meio lado do terreno
const CELULA := 3.0
const BLOCO := 60 # celulas por pedaco de terreno (4x4 = 16 blocos de 180 m: mantem frustum culling com 4x menos draw calls)
const ALTURA_MESA := Relevo.ALTURA_MESA
const LAGOA := Relevo.LAGOA
const Zonas := preload("res://scripts/zonas.gd")
const Vegetacao := preload("res://scripts/vegetacao.gd")
const Neve := preload("res://scripts/neve.gd")
const FerroVelho := preload("res://scripts/ferro_velho.gd")
const CACHE_TERRENO := "res://cache/deserto_terreno.res"

static var _cache_rochas: Array[ArrayMesh] = []
static var _cache_formas_rocha: Array[Shape3D] = []
static var _cache_blocos_terreno: Array = []

var _veg: Vegetacao
var _rochas: Array[ArrayMesh] = []
var _formas_rocha: Array[Shape3D] = []
var _mat_rocha := ShaderMaterial.new()

func _ready() -> void:
	_rng.seed = 2026
	_mat_rocha = ShaderMaterial.new()
	_mat_rocha.shader = load("res://shaders/rocha.gdshader")
	_mat_rocha.set_shader_parameter("rocha_t", load("res://texturas/deserto/terreno_rocha.jpg"))
	_mat_rocha.set_shader_parameter("rocha_n", load("res://texturas/deserto/terreno_rocha_n.jpg"))
	if _cache_rochas.is_empty():
		for arq in ["rocha_paredao_a", "rocha_paredao_b", "rocha_media_a", "rocha_media_b", "rocha_baixa", "rocha_paredao_a"]:
			var m := Formas.malha_glb("res://modelos/deserto/%s.glb" % arq)
			_cache_rochas.append(m)
			_cache_formas_rocha.append(m.create_convex_shape())
	_rochas = _cache_rochas
	_formas_rocha = _cache_formas_rocha
	_veg = Vegetacao.new(self)
	_ambiente()
	_terreno()
	_estrada()
	_agua()
	_ponte()
	_paredoes()
	_saltos()
	_obstaculos()
	_vegetacao()
	Zonas.canion(self)
	Zonas.cidade(self)
	Zonas.patio(self)
	Zonas.tunel(self)
	Tuneis.construir(self)
	Neve.construir(self, _veg)
	Zonas.dinamica(self)
	Zonas.campo_aberto(self)
	FerroVelho.construir(self)
	_parque()
	_horizonte()
	_mesas_distantes()
	_bases()
	_baloes_magicos()
	_veg.fechar()
	_juntar_malhas(self, 75.0)
	_limitar_visao(self)

# ---------------------------------------------------------------- relevo e contrato da arena (arena_base.gd)

func altura(x: float, z: float) -> float:
	return Relevo.altura(x, z)

func raio() -> float:
	return Relevo.RAIO_PAREDAO

func partidas() -> Array:
	return Relevo.PARTIDAS

func superficie(pos: Vector3, normal: Vector3) -> StringName:
	return Relevo.superficie(pos, normal)

func superficie_do_corpo(corpo: Node3D) -> StringName:
	return Relevo.superficie_do_corpo(corpo)

## As duas pistas em anel (a de dentro vale por duas) e a volta da montanha.
func raios_de_ronda() -> Array:
	return [Relevo.ESTRADA_1, Relevo.ESTRADA_1, Relevo.ESTRADA_2, 30.0]

## Um alvo de treino escondido na camara do subterraneo.
func tocaias() -> Array[Vector3]:
	return [Vector3(Tuneis.CAMARA.x, Tuneis.FUNDO, Tuneis.CAMARA.y)]

func _cor_mapa(p: Vector2) -> Color:
	var h := altura(p.x, p.y)
	var z := Relevo.zona(p.x, p.y)
	var cor := Color("e3ad74").lerp(Color("7fa85a"), z.b).lerp(Color("f4f0ea"), z.r).lerp(Color("4a403c"), z.g)
	if h > 3.0:
		cor = Color("b5663d")
	if h < -0.45:
		cor = Color("3fb4c4")
	if Relevo.estrada(p) < 0.0:
		cor = Color("4a4652")
	return cor

static func gerar_blocos_terreno() -> Array:
	var n := int(METADE * 2.0 / CELULA) + 1
	var alturas := PackedFloat32Array()
	alturas.resize(n * n)
	for j in n:
		for i in n:
			alturas[j * n + i] = Relevo.altura(-METADE + i * CELULA, -METADE + j * CELULA)
	var blocos := []
	for bj in range(0, n - 1, BLOCO):
		for bi in range(0, n - 1, BLOCO):
			var larg := mini(BLOCO, n - 1 - bi) + 1
			var comp := mini(BLOCO, n - 1 - bj) + 1
			var cx := -METADE + (bi + (larg - 1) * 0.5) * CELULA
			var cz := -METADE + (bj + (comp - 1) * 0.5) * CELULA
			var verts := PackedVector3Array()
			var normais := PackedVector3Array()
			var cores := PackedColorArray()
			var indices := PackedInt32Array()
			for j in range(bj, bj + comp):
				for i in range(bi, bi + larg):
					var x := -METADE + i * CELULA
					var z := -METADE + j * CELULA
					verts.append(Vector3(x - cx, alturas[j * n + i], z - cz))
					normais.append(Vector3(alturas[j * n + maxi(i - 1, 0)] - alturas[j * n + mini(i + 1, n - 1)], 2.0 * CELULA, alturas[maxi(j - 1, 0) * n + i] - alturas[mini(j + 1, n - 1) * n + i]).normalized())
					cores.append(Relevo.zona(x, z))
			for j in comp - 1:
				for i in larg - 1:
					var a := j * larg + i
					if Tuneis.abertura(Vector2(verts[a].x + cx, verts[a].z + cz) + Vector2.ONE * CELULA * 0.5):
						continue # boca do subterraneo
					indices.append_array(PackedInt32Array([a, a + 1, a + larg + 1, a, a + larg + 1, a + larg]))
			var dados := []
			dados.resize(Mesh.ARRAY_MAX)
			dados[Mesh.ARRAY_VERTEX] = verts
			dados[Mesh.ARRAY_NORMAL] = normais
			dados[Mesh.ARRAY_COLOR] = cores
			dados[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, dados)
			blocos.append([mesh, mesh.create_trimesh_shape(), Vector3(cx, 0.0, cz)])
	return blocos

func _terreno() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/areia.gdshader")
	mat.set_shader_parameter("areia", load("res://texturas/deserto/terreno_areia.jpg"))
	mat.set_shader_parameter("grama", load("res://texturas/deserto/terreno_grama.jpg"))
	mat.set_shader_parameter("neve", load("res://texturas/deserto/terreno_neve.jpg"))
	mat.set_shader_parameter("rocha", load("res://texturas/deserto/terreno_rocha.jpg"))
	if _cache_blocos_terreno.is_empty():
		if not Engine.is_editor_hint() and ResourceLoader.exists(CACHE_TERRENO):
			var res: Resource = load(CACHE_TERRENO)
			if res != null and res.has_meta("blocos"):
				_cache_blocos_terreno = res.get_meta("blocos")
		if _cache_blocos_terreno.is_empty():
			_cache_blocos_terreno = gerar_blocos_terreno()
	for b: Array in _cache_blocos_terreno:
		var origem: Vector3 = b[2]
		var mi := Formas.no(self, b[0], mat, origem)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Formas.corpo(self, b[1], origem)

func _estrada() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/estrada.gdshader")
	mat.set_shader_parameter("estrada", load("res://texturas/deserto/estrada_stylized.jpg"))
	mat.set_shader_parameter("estrada_n", load("res://texturas/deserto/estrada_stylized_n.jpg"))
	for d in [[Relevo.ESTRADA_1, 10.0, 0.07], [Relevo.ESTRADA_2, 12.0, 0.075]]:
		var pontos := PackedVector2Array()
		var passos := int(TAU * d[0] / 4.0)
		for k in passos + 1:
			pontos.append(Vector2.from_angle(TAU * k / passos) * d[0])
		_fita(pontos, d[1], d[2], mat)
	for dir in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
		var pontos := PackedVector2Array()
		for k in 25:
			pontos.append(dir * lerpf(Relevo.ESTRADA_1, Relevo.ESTRADA_2, k / 24.0))
		_fita(pontos, 10.0, 0.085, mat)

func _agua() -> void:
	const PROF_MAX := 2.0
	var mat := _material("agua", {})
	var ruido := FastNoiseLite.new()
	ruido.frequency = 0.02
	var ondas := NoiseTexture2D.new()
	ondas.noise = ruido
	ondas.seamless = true
	ondas.as_normal_map = true
	ondas.bump_strength = 6.0
	mat.set_shader_parameter("ondas_n", ondas)
	mat.set_shader_parameter("cor_raso", Color("42d9c8"))
	mat.set_shader_parameter("cor_fundo", Color("146f84"))
	mat.set_shader_parameter("cor_espuma", Color("edf7f9"))
	mat.set_shader_parameter("prof_max", PROF_MAX)

	# Lagoa: plano 36x36 subdividido em 24x24 com profundidade real em COLOR.r (sem DEPTH_TEXTURE)
	const SUB_LAGOA := 24
	const TAM_LAGOA := 36.0
	const Y_LAGOA := -0.45
	var n_lagoa := SUB_LAGOA + 1
	var verts_l := PackedVector3Array()
	var normais_l := PackedVector3Array()
	var cores_l := PackedColorArray()
	var indices_l := PackedInt32Array()
	for j in n_lagoa:
		for i in n_lagoa:
			var lx := (float(i) / SUB_LAGOA - 0.5) * TAM_LAGOA
			var lz := (float(j) / SUB_LAGOA - 0.5) * TAM_LAGOA
			verts_l.append(Vector3(lx, 0.0, lz))
			normais_l.append(Vector3.UP)
			var prof := clampf((Y_LAGOA - Relevo.altura(LAGOA.x + lx, LAGOA.y + lz)) / PROF_MAX, 0.0, 1.0)
			cores_l.append(Color(prof, 0.0, 0.0, 1.0))
	for j in SUB_LAGOA:
		for i in SUB_LAGOA:
			var a := j * n_lagoa + i
			indices_l.append_array(PackedInt32Array([a, a + 1, a + n_lagoa + 1, a, a + n_lagoa + 1, a + n_lagoa]))
	var dados_l := []
	dados_l.resize(Mesh.ARRAY_MAX)
	dados_l[Mesh.ARRAY_VERTEX] = verts_l
	dados_l[Mesh.ARRAY_NORMAL] = normais_l
	dados_l[Mesh.ARRAY_COLOR] = cores_l
	dados_l[Mesh.ARRAY_INDEX] = indices_l
	var malha_lagoa := ArrayMesh.new()
	malha_lagoa.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, dados_l)
	Formas.no(self, malha_lagoa, mat, Vector3(LAGOA.x, Y_LAGOA, LAGOA.y)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Rio: fita com 5 vertices de largura na secao transversal e profundidade real em COLOR.r
	const Y_RIO := -0.47
	const LARG_RIO := 26.0
	const COLUNAS_RIO := 5
	var pontos := PackedVector2Array()
	for i in Relevo.RIO.size() - 1:
		var passos := int(Relevo.RIO[i].distance_to(Relevo.RIO[i + 1]) / 5.0) + 1
		for k in passos:
			pontos.append(Relevo.RIO[i].lerp(Relevo.RIO[i + 1], float(k) / passos))
	pontos.append(Relevo.RIO[Relevo.RIO.size() - 1])
	var linhas: Array = []
	for k in pontos.size():
		var frente := (pontos[mini(k + 1, pontos.size() - 1)] - pontos[maxi(k - 1, 0)]).normalized()
		var lado := Vector2(-frente.y, frente.x) * LARG_RIO
		var linha: Array = []
		for c in COLUNAS_RIO:
			var t := float(c) / float(COLUNAS_RIO - 1) - 0.5
			var p2 := pontos[k] + lado * t
			var prof := clampf((Y_RIO - Relevo.altura(p2.x, p2.y)) / PROF_MAX, 0.0, 1.0)
			linha.append([Vector3(p2.x, Y_RIO, p2.y), Color(prof, 0.0, 0.0, 1.0)])
		linhas.append(linha)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in linhas.size() - 1:
		for c in COLUNAS_RIO - 1:
			var q := [linhas[k][c][0], linhas[k][c + 1][0], linhas[k + 1][c][0], linhas[k + 1][c + 1][0]]
			var cor_q := [linhas[k][c][1], linhas[k][c + 1][1], linhas[k + 1][c][1], linhas[k + 1][c + 1][1]]
			var ordem := [0, 1, 3, 0, 3, 2]
			if (q[3] - q[0]).cross(q[1] - q[0]).y < 0.0:
				ordem = [0, 3, 1, 0, 2, 3]
			for idx in ordem:
				st.set_normal(Vector3.UP)
				st.set_color(cor_q[idx])
				st.add_vertex(q[idx])
	Formas.no(self, st.commit(), mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---------------------------------------------------------------- ponte

func _ponte() -> void:
	var concreto := Formas.mat(Color("e9d7bd"))
	var asfalto := Formas.mat(Color("34313a"))
	var escuro := Formas.mat(Color("3b4252"), 0.5)
	var cano := Formas.mat(Color("23a69a"), 0.4)
	var vermelho := Formas.mat(Color("d8453b"), 0.5)
	var z0 := -15.0
	var z1 := -87.0
	var comp := z0 - z1
	var meio := (z0 + z1) * 0.5
	var y := ALTURA_MESA
	Formas.caixa(self, Vector3(11, 1.0, comp), concreto, Vector3(0, y - 0.5, meio))
	Formas.caixa(self, Vector3(8.6, 0.06, comp), asfalto, Vector3(0, y + 0.01, meio))
	Formas.corpo(self, Formas.forma_caixa(Vector3(11, 1.0, comp)), Vector3(0, y - 0.5, meio))
	for lado in [-1.0, 1.0]:
		Formas.caixa(self, Vector3(0.25, 0.18, comp), Formas.mat(Color("f4efe6")), Vector3(lado * 5.3, y + 0.9, meio))
		Formas.corpo(self, Formas.forma_caixa(Vector3(0.4, 1.0, comp)), Vector3(lado * 5.3, y + 0.5, meio))
		var z := z0 - 2.0
		while z > z1:
			Formas.caixa(self, Vector3(0.18, 0.9, 0.18), escuro, Vector3(lado * 5.3, y + 0.45, z))
			z -= 3.0
		Formas.cilindro(self, 0.45, 0.45, comp, cano, Vector3(lado * 4.0, y - 1.5, meio), Vector3(PI * 0.5, 0, 0))
		for zl in [-24.0, -50.0, -78.0]:
			Formas.cilindro(self, 0.12, 0.16, 4.2, escuro, Vector3(lado * 5.6, y + 2.1, zl))
			Formas.caixa(self, Vector3(1.4, 0.14, 0.3), escuro, Vector3(lado * 5.0, y + 4.2, zl))
			Formas.esfera(self, 0.25, Formas.mat(Color("fff1b8"), 0.4, 2.0), Vector3(lado * 4.4, y + 4.05, zl))
	for zp in [-33.0, -48.0, -58.5, -79.0]:
		var base := altura(0, zp) - 0.5
		var alt := y - 1.0 - base
		if alt < 0.5:
			continue
		for lado in [-1.0, 1.0]:
			var pos := Vector3(lado * 3.8, base + alt * 0.5, zp)
			Formas.cilindro(self, 0.6, 0.7, alt, escuro, pos)
			Formas.cilindro(self, 0.95, 0.95, 0.5, vermelho, Vector3(pos.x, base + 0.75, zp))
			Formas.corpo(self, Formas.forma_cilindro(0.75, alt), pos)
		Formas.caixa(self, Vector3(10, 0.7, 1.4), concreto, Vector3(0, y - 1.3, zp))

# ---------------------------------------------------------------- rochas

func _pedra(pos: Vector3, escala: Vector3, colide := true) -> void:
	var i := _rng.randi() % _rochas.size()
	var rot := Vector3(0, _rng.randf() * TAU, 0)
	Formas.no(self, _rochas[i], _mat_rocha, pos, rot, escala)
	if colide:
		var forma := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for v in (_formas_rocha[i] as ConvexPolygonShape3D).points:
			pts.append(v * escala)
		forma.points = pts
		Formas.corpo(self, forma, pos, rot)

func _paredoes() -> void:
	var total := 232
	for k in total:
		var ang := TAU * k / total + _rng.randf_range(-0.02, 0.02)
		var dir := Vector2(cos(ang), sin(ang))
		var p := dir * _rng.randf_range(Relevo.RAIO_PAREDAO, Relevo.RAIO_PAREDAO + 4.0)
		var s := _rng.randf_range(3.5, 7.0)
		_pedra(Vector3(p.x, altura(p.x, p.y) - 2.0, p.y), Vector3(s, s * _rng.randf_range(0.9, 1.7), s))
		if k % 3 == 0:
			var q := dir * _rng.randf_range(Relevo.RAIO_PAREDAO + 16.0, Relevo.RAIO_PAREDAO + 30.0)
			var t := _rng.randf_range(7.0, 13.0)
			_pedra(Vector3(q.x, altura(q.x, q.y) - 2.0, q.y), Vector3(t, t * _rng.randf_range(1.0, 1.9), t), false)
	# blocos ao pe da montanha, entre as rampas
	# paredoes da montanha, entre as rampas (topo pouco acima do planalto)
	for graus in [34, 45, 57, 123, 135, 147, -32, -46, -60, -120, -134, -148]:
		var a := deg_to_rad(float(graus))
		var p := Vector2(cos(a), sin(a)) * _rng.randf_range(16.5, 18.0)
		var s := _rng.randf_range(3.2, 4.2)
		_pedra(Vector3(p.x, 1.0, p.y), Vector3(s, _rng.randf_range(7.0, 9.0), s))
		var q := Vector2(cos(a), sin(a)) * _rng.randf_range(21.0, 23.0)
		var t := _rng.randf_range(1.6, 2.6)
		_pedra(Vector3(q.x, altura(q.x, q.y) - 0.6, q.y), Vector3(t, t * 1.6, t))

## Marcos de horizonte fora do paredao jogavel; so geometria visual, sem colisao.
func _mesas_distantes() -> void:
	var mesas := [
		Formas.malha_glb("res://modelos/deserto/mesa_distante_a.glb"),
		Formas.malha_glb("res://modelos/deserto/mesa_distante_b.glb"),
	]
	var idx := 0
	for dados in [[-2.65, 301.0, 20.0, 25.0], [-2.48, 309.0, 14.0, 34.0],
		[-1.82, 302.0, 26.0, 23.0], [-1.64, 311.0, 17.0, 30.0],
		[-0.82, 300.0, 22.0, 29.0], [-0.61, 310.0, 16.0, 36.0],
		[0.22, 303.0, 24.0, 26.0], [0.39, 312.0, 15.0, 37.0],
		[1.25, 301.0, 21.0, 24.0], [1.42, 311.0, 18.0, 33.0],
		[2.14, 301.0, 26.0, 26.0], [2.33, 313.0, 17.0, 36.0]]:
		var a: float = dados[0]
		var raio_mesa: float = dados[1]
		var x := cos(a) * raio_mesa
		var z := sin(a) * raio_mesa
		var largura: float = dados[2]
		var altura_mesa: float = dados[3]
		var rot := Vector3(0, _rng.randf() * TAU, 0)
		Formas.no(self, mesas[idx % mesas.size()], _mat_rocha, Vector3(x, altura(x, z) + altura_mesa * 0.30, z), rot,
			Vector3(largura, altura_mesa, largura * 0.85))
		idx += 1

func _obstaculos() -> void:
	for c in [Vector2(30, -34), Vector2(-33, -30), Vector2(50, 14), Vector2(-50, -15), Vector2(-18, 50), Vector2(22, 60), Vector2(84, 30), Vector2(-86, 18), Vector2(-60, -62), Vector2(62, -60), Vector2(-28, 84), Vector2(50, 74)]:
		for i in 3:
			var p: Vector2 = c + Vector2(_rng.randf_range(-3.5, 3.5), _rng.randf_range(-3.5, 3.5))
			var s := _rng.randf_range(2.4, 3.2) if i == 0 else _rng.randf_range(0.9, 1.8)
			_pedra(Vector3(p.x, altura(p.x, p.y) - 0.35 * s * 0.5, p.y), Vector3(s, s * _rng.randf_range(0.8, 1.25), s))
	for c in [Vector2(12, -52), Vector2(-44, -44), Vector2(56, -18), Vector2(-20, 58), Vector2(80, -12), Vector2(-14, -40), Vector2(40, 16), Vector2(-58, 16), Vector2(16, 82), Vector2(74, -40)]:
		for i in 3:
			quebravel(c + Vector2((i - 1) * 2.3, _rng.randf_range(-1.0, 1.0)), c.x > 0.0)

func _saltos() -> void:
	# 6 rampas reconciliadas com proposta_vfx/RAMPAS.md (sem rampa em SO nem NE).
	# [centro, graus, corrida antes do pe, pouso apos a ponta]
	for d in [
		[Vector2(118, 0), 90, 46.5, 70.0],      # E1 Eixo Leste
		[Vector2(0, 122), 0, 42.5, 70.0],       # E2 Eixo Sul
		[Vector2(-118, 0), 270, 46.5, 70.0],    # E3 Eixo Oeste
		[Vector2(70, -94), 280, 25.0, 58.0],    # M  Mirante (descida de 42 m)
		[Vector2(-128, -58), 300, 50.0, 58.0],  # NO Noroeste
		[Vector2(80, 46), 270, 50.0, 58.0],     # SE Sudeste
	]:
		salto(d[0], d[1], d[2], d[3])
	# Faixas de setas 21,5 m antes do pe dos 3 eixos (saltos grandes)
	turbo(Vector2(146, 0), PI)
	turbo(Vector2(0, 150), -PI * 0.5)
	turbo(Vector2(-146, 0), 0.0)

# ---------------------------------------------------------------- vegetacao

func _cacto(pos: Vector3, s: float) -> void:
	_veg.plantar("saguaro", pos, s * 0.95)

## No celular planta so parte do mato, sem mudar os sorteios: a arena que colide (arvores, pedras, caixotes das
## zonas) tem de sair igual a do PC e a do servidor de partida, senao a predicao online erra.
## testes/arena_fisica.gd confere. fica = fracao que o celular planta.
static func _ralo(p: Vector2, fica: float) -> bool:
	return preload("res://scripts/mobile.gd").ativo() and fposmod(sin(p.x * 12.9898 + p.y * 78.233) * 43758.5453, 1.0) >= fica

## Areas verdes densas: capim por todo lado, moitas, samambaias, palmeiras e arvores.
func _verde() -> void:
	var passo := 1.85
	var fica := 0.47 # o celular plantava num passo de 2,7 m
	var x := -285.0
	while x < 40.0:
		var z := -20.0
		while z < 285.0:
			var p := Vector2(x + _rng.randf_range(-0.8, 0.8), z + _rng.randf_range(-0.8, 0.8))
			z += passo
			var v := Relevo.verde(p)
			if v < 0.25 or p.length() > 280.0 or Relevo.estrada(p) < 1.2 or _rng.randf() > v + 0.25:
				continue
			var y := altura(p.x, p.y)
			if y < -0.9:
				continue # fundo da agua
			if y < -0.15:
				if _rng.randf() < 0.45:
					var esc_j := _rng.randf_range(0.7, 1.15)
					if not _ralo(p, fica):
						_veg.plantar("junco", Vector3(p.x, y - 0.1, p.y), esc_j)
				continue
			var sorte := _rng.randf()
			var nome := "capim"
			if sorte < 0.035:
				nome = "moita"
			elif sorte < 0.085:
				nome = "samambaia"
			elif sorte < 0.14:
				nome = "flor"
			var esc := _rng.randf_range(0.75, 1.35)
			if not _ralo(p, fica):
				_veg.plantar(nome, Vector3(p.x, y - 0.05, p.y), esc)
		x += passo
	_sub_bosque()
	var postos: Array[Vector2] = []
	for tentativa in 2600:
		if postos.size() >= 210:
			break
		var p := Vector2(_rng.randf_range(-270.0, 0.0), _rng.randf_range(0.0, 275.0))
		if Relevo.verde(p) < 0.6 or p.length() > 275.0 or Relevo.estrada(p) < 5.0 or Relevo.rio(p) < 10.0 or p.distance_to(LAGOA) < 17.0:
			continue
		var livre_aqui := true
		for q in postos:
			if p.distance_to(q) < 7.0:
				livre_aqui = false
				break
		if not livre_aqui:
			continue
		postos.append(p)
		var y := altura(p.x, p.y)
		var s := _rng.randf_range(0.85, 1.2)
		_veg.plantar("arvore" if postos.size() % 3 == 0 else "palmeira", Vector3(p.x, y, p.y), s)
		Formas.corpo(self, Formas.forma_cilindro(0.4 * s, 6.0), Vector3(p.x, y + 3.0, p.y))
		marca(p, 2.5, Color("3f8a4c"))
		if postos.size() % 4 == 1: # cipo pendurado na copa ou subindo o tronco
			var giro := _rng.randf() * TAU
			var fora := Vector3(sin(giro), 0, cos(giro)) * (0.45 * s)
			_veg.plantar("cipo", Vector3(p.x, y + _rng.randf_range(2.6, 4.2) * s, p.y) + fora, s * 0.9, giro)

## Camada de baixo da selva com as plantas do pacote: samambaias, ervas, flores e trevos.
func _sub_bosque() -> void:
	# [nome, chance, escala minima, escala maxima]
	var especies := [["mato", 0.26, 1.2, 1.9], ["mato_alto", 0.16, 1.1, 1.7], ["samambaia_g", 0.2, 1.0, 2.0],
		["erva", 0.11, 1.2, 2.2], ["trevo", 0.1, 0.9, 1.4], ["aster", 0.07, 1.0, 1.7],
		["vara_ouro", 0.06, 1.1, 1.7], ["sumagre", 0.04, 1.8, 3.2]]
	var passo := 2.6
	var fica := 0.42 # o celular plantava num passo de 4 m
	var x := -285.0
	while x < 40.0:
		var z := -20.0
		while z < 285.0:
			var p := Vector2(x + _rng.randf_range(-1.2, 1.2), z + _rng.randf_range(-1.2, 1.2))
			z += passo
			if Relevo.verde(p) < 0.45 or p.length() > 280.0 or Relevo.estrada(p) < 1.5:
				continue
			var y := altura(p.x, p.y)
			if y < -0.2:
				continue
			var sorte := _rng.randf()
			for e in especies:
				sorte -= e[1]
				if sorte <= 0.0:
					var esc := _rng.randf_range(e[2], e[3])
					if not _ralo(p, fica):
						_veg.plantar(e[0], Vector3(p.x, y - 0.03, p.y), esc)
					break
		x += passo

func _ponto_de_deserto(p: Vector2) -> bool:
	if p.length() > 272.0 or p.length() < 22.0 or Relevo.estrada(p) < 3.0 or Relevo.rio(p) < 14.0 or Relevo.verde(p) > 0.15:
		return false
	for d in [[Relevo.NEVE, 86.0], [Relevo.LAMA, 36.0], [Relevo.CIDADE, 72.0], [Relevo.PATIO, 60.0], [LAGOA, 20.0]]:
		if p.distance_to(d[0]) < d[1]:
			return false
	for q in Relevo.PARTIDAS:
		if p.distance_to(q) < 14.0:
			return false
	return not Tuneis.AREA.has_point(p) and altura(p.x, p.y) < 3.0

## Deserto: moitas de plantas secas (uma grande cercada de miudas) e capim dourado solto.
func _deserto() -> void:
	var grupos: Array[Vector2] = []
	var meta := 430
	var fica := 0.53 # o celular fazia 230 moitas
	for tentativa in 6000:
		if grupos.size() >= meta:
			break
		var p := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * 272.0
		if not _ponto_de_deserto(p):
			continue
		grupos.append(p)
		# uma planta grande por moita, cercada de menores
		var sorte := _rng.randf()
		var grande := "saguaro" if sorte < 0.22 else ("iuca" if sorte < 0.36 else ("ocotillo" if sorte < 0.5 else ("agave" if sorte < 0.72 else ("palma" if sorte < 0.9 else "barril"))))
		var esc_g := _rng.randf_range(0.95, 1.45)
		var planta := not _ralo(p, fica)
		if planta:
			_veg.plantar(grande, Vector3(p.x, altura(p.x, p.y) - 0.04, p.y), esc_g)
		for i in _rng.randi_range(3, 7):
			var q := p + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.6, 5.5)
			if not _ponto_de_deserto(q):
				continue
			var qual := _rng.randf()
			var nome := "mato_seco" if qual < 0.4 else ("galhada" if qual < 0.55 else ("florzinha" if qual < 0.74 else ("barril" if qual < 0.84 else ("agave" if qual < 0.93 else "palma"))))
			var escala := _rng.randf_range(0.8, 1.4) if qual < 0.55 else (_rng.randf_range(0.9, 1.5) if qual < 0.74 else _rng.randf_range(0.55, 0.9))
			if planta:
				_veg.plantar(nome, Vector3(q.x, altura(q.x, q.y) - 0.03, q.y), escala)
	for i in 2200:
		var p := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * 272.0
		if _ponto_de_deserto(p):
			var esc := _rng.randf_range(0.5, 1.0)
			if not _ralo(p, 0.41): # o celular sorteava 900 de 2200
				_veg.plantar("mato_seco", Vector3(p.x, altura(p.x, p.y) - 0.05, p.y), esc)

func _vegetacao() -> void:
	_verde()
	_deserto()
	for d in [[Vector2(-50, 26), 9.0], [Vector2(-38, 17), 7.5], [Vector2(-27, 45), 8.0], [Vector2(-43, 45), 6.5], [Vector2(94, 36), 10.0], [Vector2(-92, -36), 9.0], [Vector2(36, 92), 8.5], [Vector2(-62, 80), 10.0], [Vector2(80, -62), 9.0]]:
		var p: Vector2 = d[0]
		_veg.plantar("palmeira", Vector3(p.x, altura(p.x, p.y) - 0.1, p.y), d[1] / 8.0)
		Formas.corpo(self, Formas.forma_cilindro(0.4, 6.0), Vector3(p.x, altura(p.x, p.y) + 3.0, p.y))
	for p in [Vector2(52, -36), Vector2(-36, -54), Vector2(98, -24), Vector2(-78, 44), Vector2(18, 90), Vector2(-90, -8), Vector2(58, 52), Vector2(-48, -76), Vector2(94, 6)]:
		_cacto(Vector3(p.x, altura(p.x, p.y) - 0.1, p.y), _rng.randf_range(0.9, 1.5))
	for i in 70:
		var q := LAGOA + Vector2.from_angle(TAU * i / 70.0) * _rng.randf_range(12.0, 15.5)
		_veg.plantar("junco", Vector3(q.x, altura(q.x, q.y) - 0.1, q.y), _rng.randf_range(0.7, 1.2))

# ---------------------------------------------------------------- identidade: parque e baloes

func _balao_gigante(pos: Vector3, raio: float, cor: Color, fase: float) -> void:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	Formas.esfera(n, raio, Formas.mat(cor, 0.45), Vector3.ZERO, Vector3(1, 1.15, 1), 24)
	Formas.anel(n, raio * 0.96, raio * 1.04, Formas.mat(Color("fff4de")))
	Formas.anel(n, raio * 0.72, raio * 0.80, Formas.mat(Color("fff4de")), Vector3(0, raio * 0.70, 0))
	Formas.cilindro(n, raio * 0.45, raio * 0.18, raio * 0.5, Formas.mat(cor.darkened(0.25)), Vector3(0, -raio * 1.2, 0))
	for lado in [-1.0, 1.0]:
		Formas.barra(n, Vector3(lado * raio * 0.2, -raio * 1.4, 0), Vector3(lado * raio * 0.18, -raio * 1.95, 0), 0.08, Formas.mat(Color("5a4636")))
	Formas.caixa(n, Vector3(raio * 0.5, raio * 0.35, raio * 0.5), Formas.mat(Color("a8683c")), Vector3(0, -raio * 2.1, 0))
	_flutuantes.append([n, pos.y, fase])

func _tenda(pos: Vector3, raio: float, cor: Color) -> void:
	var creme := Formas.mat(Color("fff0d2"))
	Formas.cilindro(self, raio, raio, raio * 0.6, creme, pos + Vector3(0, raio * 0.3, 0), Vector3.ZERO, 16)
	var st := SurfaceTool.new()
	var cores := [Formas.mat(cor), creme]
	var malha := ArrayMesh.new()
	var y := raio * 0.6
	var pico := Vector3(0, y + raio * 0.8, 0)
	for parte in 2:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(parte, 16, 2):
			var a := TAU * i / 16.0
			var b := TAU * (i + 1) / 16.0
			Formas.tri(st, Vector3(cos(a), 0, sin(a)) * raio * 1.15 + Vector3(0, y, 0), Vector3(cos(b), 0, sin(b)) * raio * 1.15 + Vector3(0, y, 0), pico, Vector3(0, y - 1.0, 0))
		st.commit(malha)
		malha.surface_set_material(parte, cores[parte])
	Formas.no(self, malha, null, pos)
	Formas.barra(self, pos + pico, pos + pico + Vector3(0, 2.0, 0), 0.1, creme)
	Formas.caixa(self, Vector3(1.6, 0.9, 0.08), Formas.mat(cor), pos + pico + Vector3(0.8, 1.6, 0))

func _roda_gigante(pos: Vector3, raio: float) -> void:
	var estrutura := Formas.mat(Color("f4efe6"), 0.5)
	var apoio := Formas.mat(Color("d8453b"), 0.5)
	var base := Node3D.new()
	base.position = pos
	base.look_at_from_position(pos, Vector3(0, pos.y, 0), Vector3.UP)
	add_child(base)
	var cubo := Vector3(0, raio + 5.0, 0)
	for z in [-2.6, 2.6]:
		for x in [-raio * 0.55, raio * 0.55]:
			Formas.barra(base, Vector3(x, 0, z * 1.6), cubo + Vector3(0, 0, z), 0.55, apoio)
	var roda := Node3D.new()
	roda.position = cubo
	base.add_child(roda)
	for z in [-1.8, 1.8]:
		Formas.anel(roda, raio - 0.35, raio + 0.35, estrutura, Vector3(0, 0, z), Vector3(PI * 0.5, 0, 0))
	Formas.cilindro(roda, 1.3, 1.3, 5.6, apoio, Vector3.ZERO, Vector3(PI * 0.5, 0, 0))
	for i in 12:
		var ang := TAU * i / 12.0
		var p := Vector3(cos(ang), sin(ang), 0) * raio
		for z in [-1.8, 1.8]:
			Formas.barra(roda, Vector3(0, 0, z), p + Vector3(0, 0, z), 0.16, estrutura)
		Formas.barra(roda, p + Vector3(0, 0, -1.8), p + Vector3(0, 0, 1.8), 0.14, estrutura)
		var cabine := Node3D.new()
		cabine.position = p
		roda.add_child(cabine)
		var cor: Color = CORES_EQUIPE[i % 5]
		Formas.caixa(cabine, Vector3(2.4, 1.5, 2.2), Formas.mat(cor, 0.45), Vector3(0, -1.6, 0))
		Formas.cilindro(cabine, 0.1, 1.9, 0.8, Formas.mat(Color("fff0d2")), Vector3(0, -0.4, 0))
		_cabines.append(cabine)
	_girantes.append([roda, Vector3(0, 0, 1), 0.12])

## Varal de bandeirinhas com leve barriga entre dois postes.
func _varal(a: Vector3, b: Vector3) -> void:
	var poste := Formas.mat(Color("6b4a35"))
	for p in [a, b]:
		var chao := Vector3(p.x, altura(p.x, p.z) - 0.3, p.z)
		Formas.barra(self, chao, p, 0.2, poste)
		Formas.corpo(self, Formas.forma_cilindro(0.25, p.y - chao.y), (chao + p) * 0.5)
	var passos := 20
	var anterior := a
	for i in range(1, passos + 1):
		var t := float(i) / passos
		var p := a.lerp(b, t) + Vector3(0, -sin(t * PI) * 1.6, 0)
		Formas.barra(self, anterior, p, 0.04, poste)
		if i < passos:
			var m := PrismMesh.new()
			m.size = Vector3(0.9, 1.0, 0.06)
			var dir := (b - a).normalized()
			Formas.no(self, m, Formas.mat(CORES_EQUIPE[i % 5]), p + Vector3(0, -0.55, 0), Vector3(PI, atan2(-dir.z, dir.x), 0))
		anterior = p

func _parque() -> void:
	_roda_gigante(Vector3(212, 13, 238), 30.0)
	_tenda(Vector3(-262, 13, 217), 18.0, Color("f0423c"))
	_tenda(Vector3(-304, 14, 150), 13.0, Color("2f7df6"))
	_tenda(Vector3(48, 14, -325), 16.0, Color("a55bf0"))
	var i := 0
	for d in [[-170, 50, -270, 12.0], [300, 56, -100, 14.0], [-320, 46, 0, 10.0], [70, 64, 330, 13.0], [-100, 70, -360, 16.0], [320, 60, 110, 11.0]]:
		_balao_gigante(Vector3(d[0], d[1], d[2]), d[3], CORES_EQUIPE[i % 5], i * 1.7)
		i += 1
	_varal(Vector3(-9, 6, -76), Vector3(-9, 6, -60))
	_varal(Vector3(-80, 7, -18), Vector3(-56, 7, -12))
	_varal(Vector3(56, 7, 12), Vector3(80, 7, 18))
	_varal(Vector3(-10, 8, 74), Vector3(14, 8, 76))

# ---------------------------------------------------------------- horizonte

func _torre(pos: Vector3, alt: float) -> void:
	var cores := [Formas.mat(Color("d8453b"), 0.6), Formas.mat(Color("f4efe6"), 0.6)]
	var niveis := 8
	for k in niveis:
		var y0 := alt * k / niveis
		var y1 := alt * (k + 1) / niveis
		var w0 := lerpf(3.2, 0.5, float(k) / niveis)
		var w1 := lerpf(3.2, 0.5, float(k + 1) / niveis)
		var cantos := [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1), Vector3(1, 0, -1)]
		for i in 4:
			var a: Vector3 = pos + cantos[i] * w0 + Vector3(0, y0, 0)
			var b: Vector3 = pos + cantos[i] * w1 + Vector3(0, y1, 0)
			var c: Vector3 = pos + cantos[(i + 1) % 4] * w1 + Vector3(0, y1, 0)
			Formas.barra(self, a, b, 0.22, cores[k % 2])
			Formas.barra(self, a, c, 0.12, cores[k % 2])
	Formas.esfera(self, 0.5, Formas.mat(Color("ff5544"), 0.4, 2.5), pos + Vector3(0, alt + 0.4, 0))

func _catavento(pos: Vector3, alt: float) -> void:
	var branco := Formas.mat(Color("f7f4ec"), 0.5)
	Formas.cilindro(self, 0.45, 0.9, alt, branco, pos + Vector3(0, alt * 0.5, 0))
	var eixo := Node3D.new()
	eixo.position = pos + Vector3(0, alt, 0)
	eixo.rotation.y = atan2(-pos.x, -pos.z)
	add_child(eixo)
	var pas := Node3D.new()
	pas.position = Vector3(0, 0, 0.9)
	eixo.add_child(pas)
	for i in 3:
		var ang := TAU * i / 3.0
		var mi := Formas.caixa(pas, Vector3(0.8, 7.0, 0.15), branco, Vector3(-sin(ang), cos(ang), 0) * 3.5)
		mi.rotation.z = ang
	_girantes.append([pas, Vector3(0, 0, 1), 1.4])

func _horizonte() -> void:
	_torre(Vector3(-270, 13, -170), 55.0)
	_torre(Vector3(280, 13, -205), 46.0)
	_torre(Vector3(-145, 13, 295), 50.0)
	for p in [Vector3(-72, 14, -312), Vector3(-24, 14, -330), Vector3(315, 14, -20)]:
		_catavento(p, 22.0)
	# reservatorios brancos
	var branco := Formas.mat(Color("f1ebe0"), 0.5)
	for d in [[Vector3(140, 14, -300), 9.0], [Vector3(178, 14, -272), 7.0]]:
		var p: Vector3 = d[0]
		var r: float = d[1]
		for x in [-0.6, 0.6]:
			for z in [-0.6, 0.6]:
				Formas.barra(self, p + Vector3(x * r, 0, z * r), p + Vector3(x * r * 0.6, 9, z * r * 0.6), 0.35, Formas.mat(Color("3b4252")))
		Formas.esfera(self, r, branco, p + Vector3(0, 9 + r * 0.8, 0), Vector3(1, 0.9, 1), 20)
		Formas.anel(self, r * 0.96, r * 1.06, Formas.mat(Color("d8453b")), p + Vector3(0, 9 + r * 0.8, 0))

# ---------------------------------------------------------------- baloes de poder

func _baloes_magicos() -> void:
	# azul utilitario, vermelho belico, verde ajuda, roxo especial
	var cats := [Poderes.AZUL, Poderes.VERMELHO, Poderes.VERDE, Poderes.ROXO]
	var i := 0
	for p in [Vector2(62, 27), Vector2(-27, 62), Vector2(-62, -27), Vector2(27, -62), Vector2(34, 22), Vector2(-25, -31),
			Relevo.CANION + Vector2(-20, -18), Relevo.CANION + Vector2(14, 34), Relevo.CIDADE, Relevo.PATIO + Vector2(7, 3),
			Relevo.OASIS, Relevo.TUNEL, Relevo.PLANALTO, Relevo.LAMA, Relevo.NEVE, Relevo.DUNAS,
			Vector2(165, 4), Vector2(4, 165), Vector2(-165, 4), Vector2(200, -70), Vector2(-200, 100), Vector2(70, 130), Vector2(-60, -200), Vector2(120, 30)]:
		# Recolore i=4 (34, 22) e i=19 (200, -70) para vermelha (8 vermelhas, 5 azuis, 6 verdes, 5 roxas).
		var cat: String = Poderes.VERMELHO if (i == 4 or i == 19) else cats[i % 4]
		_balao_poder(Vector3(p.x, altura(p.x, p.y) + 2.4, p.y), Poderes.cor(cat), 0.9, cat)
		i += 1
	_balao_poder(Vector3(0, ALTURA_MESA + 3.2, 0), Poderes.cor(Poderes.DOURADO), 1.5, Poderes.DOURADO)
	Efeitos.circulo(self, Vector3(0, ALTURA_MESA, 0), 4.0, Poderes.cor(Poderes.DOURADO))

## Ponto bom para por cobertura: fora de pistas, agua, bases e regioes ja construidas.
func livre(p: Vector2, folga: float) -> bool:
	if Relevo.estrada(p) < folga or Relevo.rio(p) < 12.0 + folga:
		return false
	for d in [[Relevo.CANION, 66.0], [Relevo.CIDADE, 80.0], [Relevo.PATIO, 66.0], [Relevo.OASIS, 52.0], [Relevo.TUNEL, 30.0], [Relevo.NEVE, 82.0], [Relevo.LAMA, 30.0], [Relevo.PLANALTO, 62.0], [LAGOA, 18.0], [Vector2.ZERO, 80.0]]:
		if p.distance_to(d[0]) < d[1]:
			return false
	if Relevo.verde(p) > 0.3 or Tuneis.AREA.grow(folga).has_point(p):
		return false
	# rampa do mirante desimpedida
	if p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(0, -94), Vector2(52, -94))) < 14.0:
		return false
	for seg in _corredores_rampas:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])) < 11.0 + folga:
			return false
	for q in Relevo.PARTIDAS:
		if p.distance_to(q) < 30.0:
			return false
	return true

## Como o chao muda a direcao: x = fator de velocidade, y = aderencia.
func terreno_em(pos: Vector3) -> Vector2:
	var p := Vector2(pos.x, pos.z)
	if pos.y < -0.4 and Tuneis.em(p):
		return Vector2(1.0, 9.0) # piso do subterraneo
	if pos.y < -0.4:
		return Vector2(0.62, 6.0) # agua
	if pos.y < 1.5 and Relevo.estrada(p) < 0.0:
		return Vector2(1.15, 11.0) # asfalto
	var z := Relevo.zona(p.x, p.y)
	if z.g > 0.5:
		return Vector2(0.55, 3.5) # lama
	if z.r > 0.5:
		return Vector2(1.0, 3.0) # neve e gelo: escorrega
	if p.distance_to(Relevo.DUNAS) < 80.0:
		return Vector2(0.88, 6.0)
	return Vector2(1.0, 9.0)

# ---------------------------------------------------------------- luz e ceu

func _ambiente() -> void:
	var movel := preload("res://scripts/mobile.gd").ativo()
	var ceu := ShaderMaterial.new()
	ceu.shader = load("res://shaders/ceu.gdshader")
	ceu.set_shader_parameter("panorama", load("res://texturas/deserto/ceu_stylized.jpg"))
	var sky := Sky.new()
	sky.sky_material = ceu
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.65
	env.ambient_light_color = Color("7b9cd6")
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.90
	env.tonemap_white = 6.0
	env.ssao_enabled = false # custava um quarto dos quadros; as sombras do sol bastam
	env.glow_enabled = false
	env.fog_enabled = true
	env.fog_light_color = Color("ebb985")
	# neblina por distancia: limpa de perto, fecha no limite de visao
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = visao() * 0.40
	env.fog_depth_end = visao()
	env.fog_depth_curve = 1.55
	env.fog_density = 1.0
	env.fog_aerial_perspective = 0.44
	env.fog_sun_scatter = 0.32
	env.fog_sky_affect = 0.06
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.09
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-28, -55, 0) # sol de fim de tarde: sombras marcadas e longas
	sol.light_color = Color("ffd090")
	sol.light_energy = 1.95
	sol.shadow_enabled = true
	sol.shadow_blur = 1.3
	sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sol.directional_shadow_max_distance = 110.0
	if movel:
		sol.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL # um mapa so: celular esquenta menos
		sol.directional_shadow_max_distance = 45.0
	add_child(sol)
