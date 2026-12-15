@tool
## Arena 1, "Parque do Deserto". Montada por codigo: mude as constantes e reabra a cena.
extends Node3D

const METADE := 360.0 # meio lado do terreno
const CELULA := 3.0
const BLOCO := 30 # celulas por pedaco de terreno (descarta o que esta fora da tela)
const ALTURA_MESA := Relevo.ALTURA_MESA
const LAGOA := Relevo.LAGOA
const Zonas := preload("res://scripts/zonas.gd")

const CORES_EQUIPE := [Color("2f7df6"), Color("f0423c"), Color("3ec46d"), Color("ffc21f"), Color("a55bf0")]

var _marcas: Array = [] # [posicao, raio, cor] para o minimapa
var _quebraveis: Array = [] # [no, posicao, volta em]
var _turbos: Array = [] # [posicao, direcao]
var _mat_setas: Array[StandardMaterial3D] = []
var _molas: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()
var _rochas: Array[ArrayMesh] = []
var _formas_rocha: Array[Shape3D] = []
var _mat_rocha := ShaderMaterial.new()
var _girantes: Array = [] # [no, eixo, velocidade]
var _flutuantes: Array = [] # [no, altura base, fase]
var _cabines: Array[Node3D] = []
var _tempo := 0.0

## Shader com as texturas reais ja ligadas: {nome do parametro: arquivo em texturas/}.
func _material(shader: String, texturas: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/%s.gdshader" % shader)
	for nome in texturas:
		mat.set_shader_parameter(nome, load("res://texturas/%s.jpg" % texturas[nome]))
	return mat

func _ready() -> void:
	_rng.seed = 2026
	_mat_rocha = _material("rocha", {"rocha_t": "rocha_cor", "rocha_n": "rocha_normal", "cascalho": "cascalho_cor"})
	for i in 6:
		var m := Formas.rocha(100 + i)
		_rochas.append(m)
		_formas_rocha.append(m.create_convex_shape())
	_ambiente()
	_terreno()
	_estrada()
	_agua()
	_ponte()
	_paredoes()
	_obstaculos()
	_saltos()
	_vegetacao()
	Zonas.canion(self)
	Zonas.cidade(self)
	Zonas.patio(self)
	Zonas.floresta(self)
	Zonas.tunel(self)
	Zonas.dinamica(self)
	Zonas.campo_aberto(self)
	_parque()
	_horizonte()
	_bases()
	_baloes_magicos()
	_juntar_malhas()

## Une as pecas paradas com o mesmo material, em blocos de 75 m (menos desenhos no celular).
func _juntar_malhas() -> void:
	var grupos := {}
	for f in get_children():
		var mi := f as MeshInstance3D
		if mi == null or mi.material_override == null or mi.mesh.get_surface_count() != 1:
			continue
		var chave := [mi.material_override, floori(mi.position.x / 75.0), floori(mi.position.z / 75.0)]
		if not grupos.has(chave):
			grupos[chave] = []
		grupos[chave].append(mi)
	for chave in grupos:
		var lista: Array = grupos[chave]
		if lista.size() < 2:
			continue
		var st := SurfaceTool.new()
		for mi in lista:
			st.append_from(mi.mesh, 0, mi.transform)
		Formas.no(self, st.commit(), chave[0])
		for mi in lista:
			remove_child(mi)
			mi.queue_free()

func _process(delta: float) -> void:
	_tempo += delta
	for g in _girantes:
		g[0].rotate(g[1], g[2] * delta)
	for f in _flutuantes:
		f[0].position.y = f[1] + sin(_tempo * 1.3 + f[2]) * 0.45
	for k in _mat_setas.size():
		_mat_setas[k].emission_energy_multiplier = 0.3 + 1.1 * pow(0.5 + 0.5 * sin(_tempo * 9.0 - k * 2.1), 3.0)
	for c in _cabines:
		c.global_rotation = Vector3(0, c.global_rotation.y, 0)

# ---------------------------------------------------------------- relevo

func altura(x: float, z: float) -> float:
	return Relevo.altura(x, z)

func _terreno() -> void:
	var n := int(METADE * 2.0 / CELULA) + 1
	var alturas := PackedFloat32Array()
	alturas.resize(n * n)
	for j in n:
		for i in n:
			alturas[j * n + i] = Relevo.altura(-METADE + i * CELULA, -METADE + j * CELULA)
	var mat := _material("areia", {"cascalho": "cascalho_cor", "cascalho_n": "cascalho_normal", "rocha_t": "rocha_cor",
		"rocha_n": "rocha_normal", "rachado": "rachado_cor", "grama": "grama_cor", "capim": "capim_seco_cor"})
	for bj in range(0, n - 1, BLOCO):
		for bi in range(0, n - 1, BLOCO):
			var larg := mini(BLOCO, n - 1 - bi) + 1
			var comp := mini(BLOCO, n - 1 - bj) + 1
			var verts := PackedVector3Array()
			var normais := PackedVector3Array()
			var cores := PackedColorArray()
			var indices := PackedInt32Array()
			for j in range(bj, bj + comp):
				for i in range(bi, bi + larg):
					var x := -METADE + i * CELULA
					var z := -METADE + j * CELULA
					verts.append(Vector3(x, alturas[j * n + i], z))
					normais.append(Vector3(alturas[j * n + maxi(i - 1, 0)] - alturas[j * n + mini(i + 1, n - 1)], 2.0 * CELULA, alturas[maxi(j - 1, 0) * n + i] - alturas[mini(j + 1, n - 1) * n + i]).normalized())
					cores.append(Relevo.zona(x, z))
			for j in comp - 1:
				for i in larg - 1:
					var a := j * larg + i
					indices.append_array(PackedInt32Array([a, a + 1, a + larg + 1, a, a + larg + 1, a + larg]))
			var dados := []
			dados.resize(Mesh.ARRAY_MAX)
			dados[Mesh.ARRAY_VERTEX] = verts
			dados[Mesh.ARRAY_NORMAL] = normais
			dados[Mesh.ARRAY_COLOR] = cores
			dados[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, dados)
			Formas.no(self, mesh, mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Formas.corpo(self, mesh.create_trimesh_shape())

## Fita no chao ao longo de uma linha (pistas e rio).
func _fita(pontos: PackedVector2Array, largura: float, y: float, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var comprimento := 0.0
	var bordas: Array = []
	for k in pontos.size():
		var frente := (pontos[mini(k + 1, pontos.size() - 1)] - pontos[maxi(k - 1, 0)]).normalized()
		var lado := Vector2(-frente.y, frente.x) * largura * 0.5
		if k > 0:
			comprimento += pontos[k].distance_to(pontos[k - 1])
		var a := pontos[k] - lado
		var b := pontos[k] + lado
		bordas.append([Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), comprimento])
	for k in pontos.size() - 1:
		var q := [bordas[k][0], bordas[k][1], bordas[k + 1][0], bordas[k + 1][1]]
		var uv := [Vector2(0, bordas[k][2]), Vector2(1, bordas[k][2]), Vector2(0, bordas[k + 1][2]), Vector2(1, bordas[k + 1][2])]
		var ordem := [0, 1, 3, 0, 3, 2]
		# mantem a face para cima em qualquer sentido da linha
		if (q[3] - q[0]).cross(q[1] - q[0]).y < 0.0:
			ordem = [0, 3, 1, 0, 2, 3]
		for i in ordem:
			st.set_normal(Vector3.UP)
			st.set_uv(uv[i])
			st.add_vertex(q[i])
	Formas.no(self, st.commit(), material)

func _estrada() -> void:
	var mat := _material("estrada", {"piso": "piso_cor", "piso_n": "piso_normal", "cascalho": "cascalho_cor"})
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
	var m := PlaneMesh.new()
	m.size = Vector2(36, 36)
	var mat := _material("agua", {})
	var ruido := FastNoiseLite.new()
	ruido.frequency = 0.02
	var ondas := NoiseTexture2D.new()
	ondas.noise = ruido
	ondas.seamless = true
	ondas.as_normal_map = true
	ondas.bump_strength = 6.0
	mat.set_shader_parameter("ondas_n", ondas)
	Formas.no(self, m, mat, Vector3(LAGOA.x, -0.45, LAGOA.y))
	var pontos := PackedVector2Array()
	for i in Relevo.RIO.size() - 1:
		var passos := int(Relevo.RIO[i].distance_to(Relevo.RIO[i + 1]) / 5.0) + 1
		for k in passos:
			pontos.append(Relevo.RIO[i].lerp(Relevo.RIO[i + 1], float(k) / passos))
	pontos.append(Relevo.RIO[Relevo.RIO.size() - 1])
	_fita(pontos, 26.0, -0.47, mat)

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

func _obstaculos() -> void:
	for c in [Vector2(30, -34), Vector2(-33, -30), Vector2(50, 14), Vector2(-50, -15), Vector2(-8, 50), Vector2(22, 52), Vector2(84, 30), Vector2(-86, 18), Vector2(-60, -62), Vector2(62, -60), Vector2(-28, 84), Vector2(50, 74)]:
		for i in 3:
			var p: Vector2 = c + Vector2(_rng.randf_range(-3.5, 3.5), _rng.randf_range(-3.5, 3.5))
			var s := _rng.randf_range(2.4, 3.2) if i == 0 else _rng.randf_range(0.9, 1.8)
			_pedra(Vector3(p.x, altura(p.x, p.y) - 0.35 * s * 0.5, p.y), Vector3(s, s * _rng.randf_range(0.8, 1.25), s))
	for c in [Vector2(12, -52), Vector2(-44, -44), Vector2(56, -18), Vector2(-20, 58), Vector2(80, -12), Vector2(-14, -40), Vector2(40, 16), Vector2(-58, 8), Vector2(6, 82), Vector2(74, -40)]:
		for i in 3:
			quebravel(c + Vector2((i - 1) * 2.3, _rng.randf_range(-1.0, 1.0)), c.x > 0.0)

func _saltos() -> void:
	for d in [[Vector2(38, -20), 40], [Vector2(-40, -20), -40], [Vector2(14, 46), 180], [Vector2(-18, -82), 90], [Vector2(78, 6), 0], [Vector2(-80, -6), 180], [Vector2(-52, 66), 55]]:
		salto(d[0], d[1])

## Rampa de madeira; sobe no sentido -Z antes do giro (em graus).
func salto(p: Vector2, graus: float) -> void:
	var madeira := Formas.mat(Color("c9824a"))
	var faixa := Formas.mat(Color("ffc21f"), 0.6)
	var mesh := Formas.cunha(7.0, 2.6, 9.0)
	var pos := Vector3(p.x, altura(p.x, p.y) - 0.05, p.y)
	var rot := Vector3(0, deg_to_rad(graus), 0)
	Formas.no(self, mesh, madeira, pos, rot)
	Formas.corpo(self, mesh.create_trimesh_shape(), pos, rot)
	var base := Basis(Vector3.UP, rot.y)
	var inclina := atan(2.6 / 9.0)
	for t in [-0.25, 0.1]:
		var local := Vector3(0, 1.3 - t * 2.6 + 0.04, t * 9.0)
		var mi := Formas.caixa(self, Vector3(7.02, 0.06, 0.8), faixa, pos + base * local)
		mi.basis = base * Basis(Vector3.RIGHT, inclina)
	marca(p, 4.0, Color("c9824a"))

# ---------------------------------------------------------------- vegetacao

func _palmeira(pos: Vector3, alt: float) -> void:
	var tronco := Formas.mat(Color("a8683c"), 0.9, 0.0, "casca")
	var folha := Formas.mat(Color("2e9e5b"))
	var curva := Vector3(_rng.randf_range(-1.2, 1.2), 0, _rng.randf_range(-1.2, 1.2))
	var anterior := pos
	for i in 6:
		var t := (i + 1) / 6.0
		var atual := pos + Vector3(0, alt * t, 0) + curva * t * t
		Formas.barra(self, anterior, atual, 0.38 - t * 0.14, tronco)
		anterior = atual
	for i in 7:
		var ang := TAU * i / 7.0 + _rng.randf() * 0.4
		var dir := Vector3(cos(ang), 0, sin(ang))
		var meio := anterior + dir * 1.7 + Vector3(0, 0.45, 0)
		var ponta := anterior + dir * 3.3 + Vector3(0, -0.6, 0)
		for par in [[anterior, meio, 0.55], [meio, ponta, 0.38]]:
			var mi := Formas.barra(self, par[0], par[1], par[2], folha)
			mi.scale = Vector3(1.0, 1.05, 0.2)
			var eixo: Vector3 = (par[1] - par[0]).normalized()
			var lado := eixo.cross(Vector3.UP).normalized()
			mi.basis = Basis(lado * 1.0, eixo * 1.05, lado.cross(eixo) * 0.2)
	Formas.esfera(self, 0.45, Formas.mat(Color("8a4b2a")), anterior + Vector3(0, -0.3, 0))
	Formas.corpo(self, Formas.forma_cilindro(0.4, alt), pos + Vector3(0, alt * 0.5, 0))

func _cacto(pos: Vector3, s: float) -> void:
	var verde := Formas.mat(Color("3f9d5a"))
	Formas.cilindro(self, 0.35 * s, 0.4 * s, 2.6 * s, verde, pos + Vector3(0, 1.3 * s, 0), Vector3.ZERO, 8)
	Formas.esfera(self, 0.35 * s, verde, pos + Vector3(0, 2.6 * s, 0), Vector3.ONE, 8)
	for lado in [-1.0, 1.0]:
		var y := _rng.randf_range(1.0, 1.7) * s
		var cot := pos + Vector3(lado * 0.9 * s, y, 0)
		Formas.barra(self, pos + Vector3(0, y, 0), cot, 0.22 * s, verde)
		Formas.barra(self, cot, cot + Vector3(0, 0.9 * s, 0), 0.22 * s, verde)
		Formas.esfera(self, 0.22 * s, verde, cot + Vector3(0, 0.9 * s, 0), Vector3.ONE, 8)

## Tufos de capim num MultiMesh: centenas de folhas com um so desenho.
func _capim(centros: Array, raio: float, por_centro: int, alt: float, cor: Color) -> void:
	var folha := CylinderMesh.new()
	folha.top_radius = 0.0
	folha.bottom_radius = 0.07
	folha.height = alt
	folha.radial_segments = 4
	folha.rings = 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = folha
	mm.instance_count = centros.size() * por_centro
	var i := 0
	for c in centros:
		for k in por_centro:
			var p: Vector2 = c + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * raio
			var b := Basis(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), _rng.randf() * 0.45)
			b = b.scaled(Vector3.ONE * _rng.randf_range(0.6, 1.2))
			mm.set_instance_transform(i, Transform3D(b, Vector3(p.x, altura(p.x, p.y) + alt * 0.4, p.y)))
			i += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Formas.mat(cor)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _vegetacao() -> void:
	for d in [[Vector2(-50, 26), 9.0], [Vector2(-38, 17), 7.5], [Vector2(-27, 45), 8.0], [Vector2(-43, 45), 6.5], [Vector2(94, 36), 10.0], [Vector2(-92, -36), 9.0], [Vector2(36, 92), 8.5], [Vector2(-62, 80), 10.0], [Vector2(80, -62), 9.0]]:
		var p: Vector2 = d[0]
		_palmeira(Vector3(p.x, altura(p.x, p.y) - 0.2, p.y), d[1])
	for p in [Vector2(52, -36), Vector2(-36, -54), Vector2(88, -28), Vector2(-78, 44), Vector2(18, 90), Vector2(-90, -8), Vector2(58, 52), Vector2(-48, -76), Vector2(94, 6)]:
		_cacto(Vector3(p.x, altura(p.x, p.y) - 0.1, p.y), _rng.randf_range(0.9, 1.5))
	var juncos := []
	for i in 18:
		juncos.append(LAGOA + Vector2.from_angle(TAU * i / 18.0) * _rng.randf_range(10.5, 13.5))
	_capim(juncos, 1.2, 14, 2.2, Color("5c8f45"))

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

# ---------------------------------------------------------------- bases e baloes de poder

func pontos_de_partida() -> Array[Transform3D]:
	var lista: Array[Transform3D] = []
	for p in Relevo.PARTIDAS:
		var pos := Vector3(p.x, altura(p.x, p.y) + 1.0, p.y)
		lista.append(Transform3D(Basis(Vector3.UP, atan2(p.x, p.y)), pos))
	return lista

func _bases() -> void:
	var i := 0
	for t in pontos_de_partida():
		var cor: Color = CORES_EQUIPE[i]
		var chao := t.origin - Vector3(0, 0.9, 0)
		Formas.cilindro(self, 5.0, 5.2, 0.16, Formas.mat(Color("4a4654")), chao, Vector3.ZERO, 32)
		Formas.anel(self, 4.2, 4.8, Formas.mat(cor, 0.5, 0.6), chao + Vector3(0, 0.1, 0))
		var lado := t.basis.x
		for s in [-1.0, 1.0]:
			var p: Vector3 = chao + lado * 6.0 * s
			Formas.barra(self, p, p + Vector3(0, 6, 0), 0.18, Formas.mat(Color("f4efe6")))
			Formas.caixa(self, Vector3(1.8, 1.1, 0.1), Formas.mat(cor), p + Vector3(0, 5.4, 0) - lado * 0.95 * s, Vector3(0, t.basis.get_euler().y, 0))
		i += 1

func _balao_poder(pos: Vector3, cor: Color, raio: float) -> void:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	Formas.esfera(n, raio, Formas.mat(cor, 0.2, 0.9), Vector3.ZERO, Vector3(1, 1.18, 1), 20)
	Formas.esfera(n, raio * 1.35, Formas.mat(Color(cor, 0.18), 0.1, 1.2), Vector3.ZERO, Vector3(1, 1.14, 1), 20)
	Formas.cilindro(n, 0.02, raio * 0.3, raio * 0.35, Formas.mat(cor.darkened(0.2)), Vector3(0, -raio * 1.3, 0))
	var orbita := Node3D.new()
	n.add_child(orbita)
	Formas.anel(orbita, raio * 1.55, raio * 1.66, Formas.mat(cor.lightened(0.4), 0.3, 2.0), Vector3.ZERO, Vector3(0.5, 0, 0.25))
	_girantes.append([orbita, Vector3.UP, 1.8])
	_flutuantes.append([n, pos.y, pos.x * 0.3 + pos.z * 0.17])

func _baloes_magicos() -> void:
	# azul utilitario, vermelho belico, verde ajuda, roxo especial
	var cores := [Color("2fa8ff"), Color("ff4a3d"), Color("3ee07a"), Color("b45cff")]
	var i := 0
	for p in [Vector2(62, 27), Vector2(-27, 62), Vector2(-62, -27), Vector2(27, -62), Vector2(34, 22), Vector2(-25, -31),
			Relevo.CANION + Vector2(-20, -18), Relevo.CANION + Vector2(14, 34), Relevo.CIDADE, Relevo.PATIO + Vector2(7, 3),
			Relevo.OASIS, Relevo.TUNEL, Relevo.PLANALTO, Relevo.LAMA, Relevo.SAL, Relevo.DUNAS,
			Vector2(165, 4), Vector2(4, 165), Vector2(-165, 4), Vector2(200, -70), Vector2(-200, 100), Vector2(70, 130), Vector2(-60, -200), Vector2(120, 30)]:
		_balao_poder(Vector3(p.x, altura(p.x, p.y) + 2.4, p.y), cores[i % 4], 0.9)
		i += 1
	_balao_poder(Vector3(0, ALTURA_MESA + 3.2, 0), Color("ffc21f"), 1.5)
	Formas.anel(self, 3.2, 4.0, Formas.mat(Color("ffc21f"), 0.5, 0.8), Vector3(0, ALTURA_MESA + 0.12, 0))

# ---------------------------------------------------------------- interacao

func marca(p: Vector2, raio: float, cor: Color) -> void:
	_marcas.append([p, raio, cor])

## Ponto bom para por cobertura: fora de pistas, agua, bases e regioes ja construidas.
func livre(p: Vector2, folga: float) -> bool:
	if Relevo.estrada(p) < folga or Relevo.rio(p) < 12.0 + folga:
		return false
	for d in [[Relevo.CANION, 66.0], [Relevo.CIDADE, 52.0], [Relevo.PATIO, 50.0], [Relevo.OASIS, 52.0], [Relevo.TUNEL, 30.0], [Relevo.SAL, 45.0], [Relevo.LAMA, 30.0], [Relevo.PLANALTO, 62.0], [LAGOA, 18.0], [Vector2.ZERO, 80.0]]:
		if p.distance_to(d[0]) < d[1]:
			return false
	# rampa do mirante desimpedida
	if p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(0, -94), Vector2(52, -94))) < 14.0:
		return false
	for q in Relevo.PARTIDAS:
		if p.distance_to(q) < 30.0:
			return false
	return true

## Caixote ou tambor: o carro passa por cima e ele se parte; volta depois.
func quebravel(p: Vector2, caixote: bool) -> void:
	var n := Node3D.new()
	n.position = Vector3(p.x, altura(p.x, p.y), p.y)
	add_child(n)
	if caixote:
		Formas.caixa(n, Vector3(1.8, 1.8, 1.8), Formas.mat(Color("d99a4e")), Vector3(0, 0.9, 0))
		for y in [0.2, 1.6]:
			Formas.caixa(n, Vector3(1.88, 0.2, 1.88), Formas.mat(Color("8a5a34")), Vector3(0, y, 0))
	else:
		Formas.cilindro(n, 0.65, 0.65, 1.6, Formas.mat(Color("d8453b"), 0.45), Vector3(0, 0.8, 0))
		for y in [0.35, 1.25]:
			Formas.cilindro(n, 0.7, 0.7, 0.12, Formas.mat(Color("f4efe6")), Vector3(0, y, 0))
	_quebraveis.append([n, p, 0.0])

func turbo(p: Vector2, ang: float) -> void:
	var y := altura(p.x, p.y) + 0.12
	var dir := Vector3(cos(ang), 0, sin(ang))
	if _mat_setas.is_empty():
		for k in 3:
			_mat_setas.append(Formas.mat(Color("35e0ff"), 0.4, 2.0 + k * 0.01))
	Formas.caixa(self, Vector3(8.4, 0.04, 8.0), Formas.mat(Color("143d5c"), 0.6), Vector3(p.x, y - 0.03, p.y), Vector3(0, atan2(dir.x, dir.z), 0))
	for k in 3:
		var c := Vector3(p.x, y, p.y) + dir * (k - 1) * 2.4
		for lado in [-1.0, 1.0]:
			Formas.barra(self, c + dir * 1.1, c + dir.cross(Vector3.UP) * 3.4 * lado - dir * 0.7, 0.22, _mat_setas[k])
	_turbos.append([p, Vector2(dir.x, dir.z)])

func mola(p: Vector2) -> void:
	var y := altura(p.x, p.y)
	Formas.cilindro(self, 3.0, 3.4, 0.3, Formas.mat(Color("3b4252")), Vector3(p.x, y + 0.1, p.y), Vector3.ZERO, 24)
	Formas.anel(self, 1.9, 2.6, Formas.mat(Color("ff4fb0"), 0.4, 1.6), Vector3(p.x, y + 0.28, p.y))
	_molas.append(p)
	marca(p, 3.0, Color("ff4fb0"))

## Chamado pelo carro a cada passo.
func interagir(carro: CharacterBody3D) -> void:
	var p := Vector2(carro.global_position.x, carro.global_position.z)
	var agora := Time.get_ticks_msec() / 1000.0
	for q in _quebraveis:
		if q[0].visible:
			if p.distance_to(q[1]) < carro.MODELOS[carro.modelo].alcance and absf(carro.global_position.y - q[0].position.y) < 2.5:
				q[0].visible = false
				q[2] = agora + 20.0
				_estilhacar(q[0].position)
		elif agora > q[2] and p.distance_to(q[1]) > 15.0:
			q[0].visible = true
	if carro.is_on_floor():
		for t in _turbos:
			var d: Vector2 = p - t[0]
			if absf(d.dot(t[1])) < 4.5 and absf(d.cross(t[1])) < 4.4 and carro.velocidade >= 0.0:
				carro.acelerar_turbo()
		for m in _molas:
			if p.distance_squared_to(m) < 9.0:
				carro.lancar(17.0)

func _estilhacar(pos: Vector3) -> void:
	var mat := Formas.mat(Color("c98a48"))
	for i in 8:
		var caco := Formas.caixa(self, Vector3(0.5, 0.18, 0.7), mat, pos + Vector3(0, 1, 0))
		var fim := pos + Vector3(randf_range(-4, 4), 0.1, randf_range(-4, 4))
		var tw := create_tween().set_parallel(true)
		tw.tween_property(caco, "position", fim, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(caco, "rotation", Vector3(randf() * 6.0, randf() * 6.0, randf() * 6.0), 0.6)
		tw.chain().tween_property(caco, "scale", Vector3.ZERO, 0.4).set_delay(0.6)
		tw.chain().tween_callback(caco.queue_free)

## Como o chao muda a direcao: x = fator de velocidade, y = aderencia.
func terreno_em(pos: Vector3) -> Vector2:
	var p := Vector2(pos.x, pos.z)
	if pos.y < -0.4:
		return Vector2(0.62, 6.0) # agua
	if pos.y < 1.5 and Relevo.estrada(p) < 0.0:
		return Vector2(1.15, 11.0) # asfalto
	var z := Relevo.zona(p.x, p.y)
	if z.g > 0.5:
		return Vector2(0.55, 3.5) # lama
	if z.r > 0.5:
		return Vector2(1.12, 2.2) # sal: rapido e escorregadio
	if p.distance_to(Relevo.DUNAS) < 80.0:
		return Vector2(0.88, 6.0)
	return Vector2(1.0, 9.0)

## Minimapa: um pixel por 3 m.
func imagem_mapa() -> Image:
	var lado := int(Relevo.RAIO_PAREDAO * 2.0 / 3.0)
	var img := Image.create_empty(lado, lado, false, Image.FORMAT_RGBA8)
	for j in lado:
		for i in lado:
			var p := Vector2(i, j) * 3.0 - Vector2.ONE * Relevo.RAIO_PAREDAO
			if p.length() > Relevo.RAIO_PAREDAO:
				continue
			var h := altura(p.x, p.y)
			var z := Relevo.zona(p.x, p.y)
			var cor := Color("e3ad74").lerp(Color("7fa85a"), z.b).lerp(Color("f4f0ea"), z.r).lerp(Color("6e4a30"), z.g)
			if h > 3.0:
				cor = Color("b5663d")
			if h < -0.45:
				cor = Color("3fb4c4")
			if Relevo.estrada(p) < 0.0:
				cor = Color("4a4652")
			img.set_pixel(i, j, cor)
	for m in _marcas:
		var c: Vector2 = (m[0] + Vector2.ONE * Relevo.RAIO_PAREDAO) / 3.0
		var r: float = maxf(m[1] / 3.0, 1.0)
		for j in range(int(c.y - r), int(c.y + r) + 1):
			for i in range(int(c.x - r), int(c.x + r) + 1):
				if i >= 0 and j >= 0 and i < lado and j < lado and Vector2(i, j).distance_to(c) <= r:
					img.set_pixel(i, j, m[2])
	return img

# ---------------------------------------------------------------- luz e ceu

func _ambiente() -> void:
	var movel := OS.has_feature("mobile")
	var ceu := ShaderMaterial.new()
	ceu.shader = load("res://shaders/ceu.gdshader")
	ceu.set_shader_parameter("panorama", load("res://texturas/ceu.hdr")) # amanhecer do pacote
	var sky := Sky.new()
	sky.sky_material = ceu
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_color = Color("c7a3b4")
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.8
	env.tonemap_white = 6.0
	env.ssao_enabled = not movel # sombra de contato; fica fora do celular
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.2
	# sem bloom: pontos de luz distantes viravam claroes brancos
	env.fog_enabled = true
	env.fog_light_color = Color("dfae8c")
	env.fog_density = 0.0015
	env.fog_aerial_perspective = 0.35
	env.fog_sun_scatter = 0.18
	env.fog_sky_affect = 0.08
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.98
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-33, -55, 0) # sol baixo: sombras longas
	sol.light_color = Color("ffd3a0")
	sol.light_energy = 1.65
	sol.shadow_enabled = true
	sol.shadow_blur = 1.3
	sol.directional_shadow_max_distance = 170.0
	if movel:
		sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sol.directional_shadow_max_distance = 100.0
	add_child(sol)
