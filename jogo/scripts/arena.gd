@tool
## Arena 1, "Parque do Deserto". Montada por codigo: mude as constantes e reabra a cena.
extends Node3D

const METADE := 150.0 # meio lado do terreno
const CELULA := 2.0
const RAIO_ESTRADA := 68.0
const LARGURA_ESTRADA := 10.0
const RAIO_PAREDAO := 108.0
const ALTURA_MESA := 9.0
const LAGOA := Vector2(-38, 33)
const DUNAS := Vector2(36, 34)

const CORES_EQUIPE := [Color("2f7df6"), Color("f0423c"), Color("3ec46d"), Color("ffc21f"), Color("a55bf0")]

var _ruido := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _rochas: Array[ArrayMesh] = []
var _formas_rocha: Array[Shape3D] = []
var _mat_rocha := ShaderMaterial.new()
var _girantes: Array = [] # [no, eixo, velocidade]
var _flutuantes: Array = [] # [no, altura base, fase]
var _cabines: Array[Node3D] = []
var _tempo := 0.0

func _ready() -> void:
	_ruido.seed = 7
	_ruido.frequency = 0.02
	_rng.seed = 2026
	_mat_rocha.shader = load("res://shaders/rocha.gdshader")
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
	for c in _cabines:
		c.global_rotation = Vector3(0, c.global_rotation.y, 0)

# ---------------------------------------------------------------- relevo

## Sobe o relevo sem tapar os buracos (lagoa) onde a elevacao e zero.
func _erguer(h: float, elevacao: float) -> float:
	return h if elevacao <= 0.0 else maxf(h, elevacao)

func altura(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var r := p.length()
	var n := _ruido.get_noise_2d(x, z)
	var h := n * 0.5

	# dunas
	var peso := smoothstep(30.0, 10.0, p.distance_to(DUNAS))
	h += peso * (sin((x * 0.6 + z * 0.8) * 0.30 + n * 3.0) * 1.3 + 1.0)

	# lagoa rasa
	h -= 1.5 * smoothstep(17.0, 6.0, p.distance_to(LAGOA) + _ruido.get_noise_2d(z * 3.0, x * 3.0) * 4.0)

	# montanha central: rampas a leste, sul e oeste; paredao no resto
	var ang := atan2(z, x)
	var rampa := 0.0
	for alvo in [0.0, PI * 0.5, PI]:
		rampa = maxf(rampa, smoothstep(0.55, 0.28, absf(angle_difference(ang, alvo))))
	var largura := lerpf(3.0, 27.0, rampa)
	var borda := 16.0 + _ruido.get_noise_2d(x * 4.0, z * 4.0) * 2.0 * (1.0 - rampa)
	h = _erguer(h, ALTURA_MESA * clampf(1.0 - (r - borda) / largura, 0.0, 1.0))

	# mirante norte, no fim da ponte, com rampa para leste
	var d_mirante := p.distance_to(Vector2(0, -94))
	h = _erguer(h, ALTURA_MESA * clampf(1.0 - (d_mirante - 9.0) / 3.0, 0.0, 1.0))
	if x >= 0.0 and x <= 42.0:
		var lado := clampf(1.0 - (absf(z + 94.0) - 6.0) / 3.0, 0.0, 1.0)
		h = _erguer(h, ALTURA_MESA * (1.0 - x / 42.0) * lado)

	# pista nivelada
	h = lerpf(h, 0.0, smoothstep(10.0, 6.0, absf(r - RAIO_ESTRADA)))

	# paredao externo em degraus
	var rb := r + _ruido.get_noise_2d(x * 2.5, z * 2.5) * 7.0
	var muro := smoothstep(RAIO_PAREDAO - 3.0, RAIO_PAREDAO + 2.0, rb) * 7.0
	muro += smoothstep(RAIO_PAREDAO + 8.0, RAIO_PAREDAO + 13.0, rb) * 8.0
	return _erguer(h, muro)

func _terreno() -> void:
	var n := int(METADE * 2.0 / CELULA) + 1
	var verts := PackedVector3Array()
	var normais := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in n:
		for i in n:
			var x := -METADE + i * CELULA
			var z := -METADE + j * CELULA
			verts.append(Vector3(x, altura(x, z), z))
			var e := 0.7
			normais.append(Vector3(altura(x - e, z) - altura(x + e, z), 2.0 * e, altura(x, z - e) - altura(x, z + e)).normalized())
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			indices.append_array(PackedInt32Array([a, a + 1, a + n + 1, a, a + n + 1, a + n]))
	var dados := []
	dados.resize(Mesh.ARRAY_MAX)
	dados[Mesh.ARRAY_VERTEX] = verts
	dados[Mesh.ARRAY_NORMAL] = normais
	dados[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, dados)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/areia.gdshader")
	Formas.no(self, mesh, mat)
	Formas.corpo(self, mesh.create_trimesh_shape())

func _estrada() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var passos := 160
	var metade := LARGURA_ESTRADA * 0.5
	for k in passos:
		var q: Array[Vector3] = []
		var uv: Array[Vector2] = []
		for s in [k, k + 1]:
			var ang: float = TAU * s / passos
			var dir := Vector3(cos(ang), 0, sin(ang))
			for lado in 2:
				var v: Vector3 = dir * (RAIO_ESTRADA - metade + lado * LARGURA_ESTRADA)
				v.y = 0.07
				q.append(v)
				uv.append(Vector2(lado, ang * RAIO_ESTRADA))
		for i in [0, 1, 3, 0, 3, 2]:
			st.set_normal(Vector3.UP)
			st.set_uv(uv[i])
			st.add_vertex(q[i])
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/estrada.gdshader")
	Formas.no(self, st.commit(), mat)

func _agua() -> void:
	var m := PlaneMesh.new()
	m.size = Vector2(36, 36)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/agua.gdshader")
	Formas.no(self, m, mat, Vector3(LAGOA.x, -0.45, LAGOA.y))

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
	var total := 92
	for k in total:
		var ang := TAU * k / total + _rng.randf_range(-0.02, 0.02)
		var dir := Vector2(cos(ang), sin(ang))
		var p := dir * _rng.randf_range(RAIO_PAREDAO, RAIO_PAREDAO + 4.0)
		var s := _rng.randf_range(3.5, 7.0)
		_pedra(Vector3(p.x, altura(p.x, p.y) - 2.0, p.y), Vector3(s, s * _rng.randf_range(0.9, 1.7), s))
		if k % 3 == 0:
			var q := dir * _rng.randf_range(RAIO_PAREDAO + 16.0, RAIO_PAREDAO + 30.0)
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
	for c in [Vector2(30, -34), Vector2(-33, -30), Vector2(50, 14), Vector2(-50, -8), Vector2(-8, 50), Vector2(22, 52), Vector2(84, 30), Vector2(-86, 18), Vector2(-60, -62), Vector2(62, -60), Vector2(-28, 84), Vector2(50, 74)]:
		for i in 3:
			var p: Vector2 = c + Vector2(_rng.randf_range(-3.5, 3.5), _rng.randf_range(-3.5, 3.5))
			var s := _rng.randf_range(2.4, 3.2) if i == 0 else _rng.randf_range(0.9, 1.8)
			_pedra(Vector3(p.x, altura(p.x, p.y) - 0.35 * s * 0.5, p.y), Vector3(s, s * _rng.randf_range(0.8, 1.25), s))
	# caixotes e tambores
	var madeira := Formas.mat(Color("d99a4e"))
	var friso := Formas.mat(Color("8a5a34"))
	for c in [Vector2(12, -52), Vector2(-44, -44), Vector2(56, -18), Vector2(-20, 58), Vector2(80, -12)]:
		for i in 3:
			var x: float = c.x + (i - 1) * 2.3
			var z: float = c.y + _rng.randf_range(-1.0, 1.0)
			var pos := Vector3(x, altura(x, z) + 1.0, z)
			Formas.caixa(self, Vector3(2, 2, 2), madeira, pos)
			for dy in [-0.8, 0.8]:
				Formas.caixa(self, Vector3(2.08, 0.22, 2.08), friso, pos + Vector3(0, dy, 0))
			Formas.corpo(self, Formas.forma_caixa(Vector3(2, 2, 2)), pos)
	for c in [Vector2(-14, -40), Vector2(40, 16), Vector2(-58, 8), Vector2(6, 82), Vector2(74, -40)]:
		for i in 4:
			var x: float = c.x + (i % 2) * 1.5 + _rng.randf_range(-0.2, 0.2)
			var z: float = c.y + int(i / 2.0) * 1.5
			var pos := Vector3(x, altura(x, z) + 0.8, z)
			Formas.cilindro(self, 0.65, 0.65, 1.6, Formas.mat(Color("d8453b") if i % 2 == 0 else Color("2c8fb8"), 0.45), pos)
			for dy in [-0.45, 0.45]:
				Formas.cilindro(self, 0.7, 0.7, 0.12, Formas.mat(Color("f4efe6")), pos + Vector3(0, dy, 0))
			Formas.corpo(self, Formas.forma_cilindro(0.65, 1.6), pos)

func _saltos() -> void:
	var madeira := Formas.mat(Color("c9824a"))
	var faixa := Formas.mat(Color("ffc21f"), 0.6)
	var mesh := Formas.cunha(7.0, 2.6, 9.0)
	# [posicao, giro em graus]: o salto sobe no sentido -Z antes do giro
	for d in [[Vector2(38, -20), 40], [Vector2(-40, -20), -40], [Vector2(14, 46), 180], [Vector2(-18, -82), 90], [Vector2(78, 6), 0], [Vector2(-80, -6), 180], [Vector2(-52, 66), 55]]:
		var p: Vector2 = d[0]
		var pos := Vector3(p.x, altura(p.x, p.y) - 0.05, p.y)
		var rot := Vector3(0, deg_to_rad(d[1]), 0)
		Formas.no(self, mesh, madeira, pos, rot)
		Formas.corpo(self, mesh.create_trimesh_shape(), pos, rot)
		var base := Basis(Vector3.UP, rot.y)
		var inclina := atan(2.6 / 9.0)
		for t in [-0.25, 0.1]:
			var local := Vector3(0, 1.3 - t * 2.6 + 0.04, t * 9.0)
			var mi := Formas.caixa(self, Vector3(7.02, 0.06, 0.8), faixa, pos + base * local)
			mi.basis = base * Basis(Vector3.RIGHT, inclina)

# ---------------------------------------------------------------- vegetacao

func _palmeira(pos: Vector3, alt: float) -> void:
	var tronco := Formas.mat(Color("a8683c"))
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
	var tufos := []
	while tufos.size() < 130:
		var p := Vector2(_rng.randf_range(-100, 100), _rng.randf_range(-100, 100))
		if p.length() < 100.0 and p.length() > 24.0 and absf(p.length() - RAIO_ESTRADA) > 8.0 and p.distance_to(LAGOA) > 15.0:
			tufos.append(p)
	_capim(tufos, 0.7, 9, 0.8, Color("8d9a4a"))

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
	_roda_gigante(Vector3(92, 13, 104), 20.0)
	_tenda(Vector3(-106, 13, 88), 11.0, Color("f0423c"))
	_tenda(Vector3(-126, 14, 62), 8.0, Color("2f7df6"))
	_tenda(Vector3(20, 14, -134), 10.0, Color("a55bf0"))
	var i := 0
	for d in [[-70, 30, -112, 6.0], [118, 34, -40, 7.0], [-124, 28, 0, 5.0], [30, 40, 130, 6.5], [-40, 46, -150, 8.0], [130, 38, 44, 5.0]]:
		_balao_gigante(Vector3(d[0], d[1], d[2]), d[3], CORES_EQUIPE[i % 5], i * 1.7)
		i += 1
	_varal(Vector3(-9, 6, -68 - 8), Vector3(-9, 6, -60))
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
	_torre(Vector3(-112, 13, -70), 34.0)
	_torre(Vector3(116, 13, -84), 28.0)
	_torre(Vector3(-60, 13, 122), 30.0)
	for p in [Vector3(-30, 14, -128), Vector3(-10, 14, -136), Vector3(124, 14, -8)]:
		_catavento(p, 22.0)
	# reservatorios brancos
	var branco := Formas.mat(Color("f1ebe0"), 0.5)
	for d in [[Vector3(58, 14, -124), 6.0], [Vector3(74, 14, -112), 4.5]]:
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
	for i in 5:
		var ang := PI * 0.5 + TAU * i / 5.0
		var p := Vector2(cos(ang), sin(ang)) * 86.0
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
	for i in 12:
		var ang := TAU * i / 12.0 + 0.26
		var raio := 68.0 if i % 2 == 0 else 40.0
		var p := Vector2(cos(ang), sin(ang)) * raio
		_balao_poder(Vector3(p.x, altura(p.x, p.y) + 2.4, p.y), cores[i % 4], 0.9)
	_balao_poder(Vector3(0, ALTURA_MESA + 3.2, 0), Color("ffc21f"), 1.5)
	Formas.anel(self, 3.2, 4.0, Formas.mat(Color("ffc21f"), 0.5, 0.8), Vector3(0, ALTURA_MESA + 0.12, 0))

# ---------------------------------------------------------------- luz e ceu

func _ambiente() -> void:
	var ceu := ProceduralSkyMaterial.new()
	ceu.sky_top_color = Color("6fb4e8")
	ceu.sky_horizon_color = Color("f6e3c8")
	ceu.ground_horizon_color = Color("f0d2ac")
	ceu.ground_bottom_color = Color("b98660")
	ceu.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = ceu
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b9a9c8")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.03
	env.fog_enabled = true
	env.fog_light_color = Color("f1d9bd")
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.15
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.04
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-46, -38, 0)
	sol.light_color = Color("ffe9c4")
	sol.light_energy = 1.35
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 170.0
	if OS.has_feature("mobile"):
		sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sol.directional_shadow_max_distance = 100.0
	add_child(sol)
