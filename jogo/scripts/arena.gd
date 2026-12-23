@tool
## Arena 1, "Parque do Deserto". Montada por codigo: mude as constantes e reabra a cena.
extends Node3D

const METADE := 360.0 # meio lado do terreno
const CELULA := 3.0
const BLOCO := 30 # celulas por pedaco de terreno (descarta o que esta fora da tela)
# limite de visao: o mapa aparece por partes em volta de quem joga e some na poeira antes disso
const VISAO := 230.0
const VISAO_MOVEL := 170.0
const ALTURA_MESA := Relevo.ALTURA_MESA
const LAGOA := Relevo.LAGOA
const Zonas := preload("res://scripts/zonas.gd")
const Efeitos := preload("res://scripts/efeitos.gd")
const Vegetacao := preload("res://scripts/vegetacao.gd")
const Neve := preload("res://scripts/neve.gd")
const Construcoes := preload("res://scripts/construcoes.gd")
const FerroVelho := preload("res://scripts/ferro_velho.gd")
const Poderes := preload("res://scripts/poderes.gd")
const Superficies := preload("res://scripts/superficies.gd")

const CORES_EQUIPE := [Color("2f7df6"), Color("f0423c"), Color("3ec46d"), Color("ffc21f"), Color("a55bf0")]

var _marcas: Array = [] # [posicao, raio, cor] para o minimapa
var _pontas: Array = [] # pontas das rampas: [posicao, sentido da subida, inclinacao]
var _corredores_rampas: Array = [] # [inicio, fim] livre para aceleracao e pouso
var _quebraveis: Array = [] # [no, posicao, volta em]
var _turbos: Array = [] # [posicao, direcao]
var _mat_setas: Array[StandardMaterial3D] = []
const AVISO_CONTRA := 24.0 # m: a seta avisa quem dirige de frente para ela
const PULSO_CONTRA := 1.2 # s de pulso depois que um carro entra contra
var _contra := {} # indice da faixa -> [malha vermelha, segundos restantes]
var _malha_contra: ArrayMesh
var _mat_contra: StandardMaterial3D
var _molas: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()
var _veg: Vegetacao
var _rochas: Array[ArrayMesh] = []
var _formas_rocha: Array[Shape3D] = []
var _mat_rocha := ShaderMaterial.new()
var _girantes: Array = [] # [no, eixo, velocidade]
var _flutuantes: Array = [] # [no, altura base, fase]
var _esferas_poder: Array = [] # esferas coletaveis: {no, base, categoria, cor, raio}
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
	Superficies.consulta = Callable()
	_rng.seed = 2026
	_mat_rocha = _material("rocha", {"rocha_t": "rocha_cor", "rocha_n": "rocha_normal", "cascalho": "cascalho_cor"})
	for i in 6:
		var m := Formas.rocha(100 + i)
		_rochas.append(m)
		_formas_rocha.append(m.create_convex_shape())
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
	_bases()
	_baloes_magicos()
	_veg.fechar()
	_juntar_malhas(self, 75.0)
	_limitar_visao(self)

static func visao() -> float:
	return VISAO_MOVEL if preload("res://scripts/mobile.gd").ativo() else VISAO

## Cada pedaco so e desenhado perto o bastante para aparecer; a troca acontece escondida na neblina.
## Pecas pequenas somem antes, e o que e enorme (terreno, pistas) fica por conta da camera.
func _limitar_visao(pai: Node) -> void:
	for f in pai.get_children():
		_limitar_visao(f)
		var g := f as GeometryInstance3D
		if g == null or g is GPUParticles3D:
			continue
		var raio := g.get_aabb().size.length() * 0.5
		if raio > 140.0:
			continue
		var fim := visao() + raio
		if raio < 4.0:
			fim = visao() * 0.6
		if g.visibility_range_end <= 0.0 or g.visibility_range_end > fim:
			g.visibility_range_end = fim

## Une as pecas paradas com o mesmo material, em blocos de 75 m (menos desenhos no celular).
func _juntar_malhas(pai: Node, bloco: float) -> void:
	var grupos := {}
	for f in pai.get_children():
		var mi := f as MeshInstance3D
		if mi == null or mi.material_override == null or mi.mesh.get_surface_count() != 1:
			continue
		var chave := [mi.material_override, floori(mi.position.x / bloco), floori(mi.position.z / bloco)]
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
		Formas.no(pai, st.commit(), chave[0])
		for mi in lista:
			pai.remove_child(mi)
			mi.queue_free()

func _process(delta: float) -> void:
	_tempo += delta
	for g in _girantes:
		g[0].rotate(g[1], g[2] * delta)
	for f in _flutuantes:
		f[0].position.y = f[1] + sin(_tempo * 1.3 + f[2]) * 0.45
	for k in _mat_setas.size():
		_mat_setas[k].emission_energy_multiplier = 0.3 + 1.1 * pow(0.5 + 0.5 * sin(_tempo * 9.0 - k * 2.1), 3.0)
	if _mat_contra:
		_mat_contra.emission_energy_multiplier = 0.9 + 1.6 * pow(0.5 + 0.5 * sin(_tempo * 14.0), 2.0)
	for i in _contra:
		_contra[i][1] -= delta
		_contra[i][0].visible = _contra[i][1] > 0.0
	for c in _cabines:
		c.global_rotation = Vector3(0, c.global_rotation.y, 0)

# ---------------------------------------------------------------- o que muda de uma arena para outra

## Ate onde vai a area de jogo, a partir do centro.
func raio_limite() -> float:
	return Relevo.RAIO_PAREDAO

func tem_tunel() -> bool:
	return true

## Para onde um bot sem alvo passeia.
func destino_vagar() -> Vector2:
	var raio: float = [Relevo.ESTRADA_1, Relevo.ESTRADA_1, Relevo.ESTRADA_2, 30.0].pick_random()
	return Vector2.from_angle(randf() * TAU) * raio

## Proximo ponto do caminho de um bot; aqui o mapa e aberto e o desvio de perto basta.
func caminho(_de: Vector2, ate: Vector2) -> Vector2:
	return ate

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
		"rocha_n": "rocha_normal", "grama": "grama_cor", "capim": "capim_seco_cor"})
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
					if Tuneis.abertura(Vector2(verts[a].x, verts[a].z) + Vector2.ONE * CELULA * 0.5):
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

## Rampa de madeira curva (lanca mais alto); sobe no sentido -Z antes do giro (em graus).
func salto(p: Vector2, graus: float, corrida := 45.0, pouso := 58.0) -> void:
	const LARGURA := 8.0
	const ALTO := 5.6
	const COMPRIDO := 16.0
	const GOMOS := 12
	var o := Construcoes.Obra.new(self, Vector3(p.x, altura(p.x, p.y) - 0.05, p.y), deg_to_rad(graus))
	var tabua := Formas.mat(Color("c9824a"))
	var tabua2 := Formas.mat(Color("b06d38"))
	var viga := Formas.mat(Color("6e4526"))
	var faixa := Formas.mat(Color("ffc21f"), 0.6)
	var aviso := Formas.mat(Color("2f2f33"), 0.6)
	var pontos: Array[Vector2] = [] # (z, altura)
	for k in GOMOS + 1:
		var t := float(k) / GOMOS
		pontos.append(Vector2(COMPRIDO * (0.5 - t), ALTO * pow(t, 1.65)))
	var w := LARGURA * 0.5
	var faces := PackedVector3Array()
	for k in GOMOS:
		var a := pontos[k]
		var b := pontos[k + 1]
		var miolo := Vector3(0, -1.0, (a.x + b.x) * 0.5)
		var topo := [Vector3(-w, a.y, a.x), Vector3(w, a.y, a.x), Vector3(w, b.y, b.x), Vector3(-w, b.y, b.x)]
		o.quad(tabua if k % 2 == 0 else tabua2, topo[0], topo[1], topo[2], topo[3], miolo)
		for q in [0, 1, 2, 0, 2, 3]:
			faces.append(o.base * (topo[q] as Vector3))
		for x in [-w, w]:
			var lado := [Vector3(x, 0, a.x), Vector3(x, a.y, a.x), Vector3(x, b.y, b.x), Vector3(x, 0, b.x)]
			o.quad(viga, lado[0], lado[1], lado[2], lado[3], Vector3(0, a.y * 0.5, miolo.z))
			for q in [0, 1, 2, 0, 2, 3]:
				faces.append(o.base * (lado[q] as Vector3))
			# guia amarela e preta na beirada
			var meio := Vector3(x, (a.y + b.y) * 0.5 + 0.12, (a.x + b.x) * 0.5)
			o.caixa(faixa if k % 2 == 0 else aviso, Vector3(0.34, 0.22, a.distance_to(b)), meio, Vector3(atan2(b.y - a.y, a.x - b.x), 0, 0))
		# escoras aparentes
		if k % 3 == 2:
			for x in [-w - 0.12, w + 0.12]:
				o.caixa(tabua2, Vector3(0.22, b.y, 0.34), Vector3(x, b.y * 0.5, b.x))
	var fim := pontos[GOMOS]
	var fundo := [Vector3(-w, 0, fim.x), Vector3(w, 0, fim.x), Vector3(w, fim.y, fim.x), Vector3(-w, fim.y, fim.x)]
	o.quad(viga, fundo[0], fundo[1], fundo[2], fundo[3], Vector3(0, fim.y * 0.5, fim.x + 1.0))
	for q in [0, 1, 2, 0, 2, 3]:
		faces.append(o.base * (fundo[q] as Vector3))
	o.fim()
	var forma := ConcavePolygonShape3D.new()
	forma.backface_collision = true
	forma.set_faces(faces)
	Formas.corpo(self, forma)
	var sobe := -Vector2(sin(deg_to_rad(graus)), cos(deg_to_rad(graus)))
	_pontas.append([p + sobe * COMPRIDO * 0.5, sobe, 1.65 * ALTO / COMPRIDO, o.base.origin.y + ALTO])
	_corredores_rampas.append([p - sobe * (COMPRIDO * 0.5 + corrida), p + sobe * (COMPRIDO * 0.5 + pouso)])
	marca(p, 6.0, Color("ff9f2e"))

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

# ---------------------------------------------------------------- bases e baloes de poder

func pontos_de_partida() -> Array[Transform3D]:
	var lista: Array[Transform3D] = []
	for p in Relevo.PARTIDAS:
		var pos := Vector3(p.x, altura(p.x, p.y) + 1.0, p.y)
		lista.append(Transform3D(Basis(Vector3.UP, atan2(p.x, p.y)), pos))
	return lista

func _bases() -> void:
	var mastros := Node3D.new() # fora da juncao de malhas: o pano usa as proprias coordenadas
	add_child(mastros)
	var i := 0
	for t in pontos_de_partida():
		var cor: Color = CORES_EQUIPE[i]
		var chao := t.origin - Vector3(0, 0.9, 0)
		Efeitos.circulo(self, chao, 4.8, cor)
		var lado := t.basis.x
		for s in [-1.0, 1.0]:
			Construcoes.bandeira(mastros, chao + lado * 6.5 * s, lado, cor)
		i += 1

func _balao_poder(pos: Vector3, cor: Color, raio: float, categoria: String) -> void:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	Efeitos.esfera(n, raio, cor)
	_flutuantes.append([n, pos.y, pos.x * 0.3 + pos.z * 0.17])
	_esferas_poder.append({"no": n, "base": pos, "categoria": categoria, "cor": cor, "raio": raio})

## As 25 esferas coletaveis (24 coloridas + a dourada no topo). O esferas_poder.gd usa esta lista.
func esferas_de_poder() -> Array:
	return _esferas_poder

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

# ---------------------------------------------------------------- interacao

func marca(p: Vector2, raio: float, cor: Color) -> void:
	_marcas.append([p, raio, cor])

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

## Pulso vermelho por cima das setas ciano da faixa i, para quem vem no sentido contrario. So aparencia: uma malha
## pequena por faixa, criada no primeiro uso. No servidor de partida a arena nao desenha (process desligado).
func avisar_contra(i: int, segundos := PULSO_CONTRA) -> void:
	if not is_processing():
		return
	if not _contra.has(i):
		if _malha_contra == null:
			_mat_contra = StandardMaterial3D.new()
			_mat_contra.albedo_color = Color("ff4a1f")
			_mat_contra.emission_enabled = true
			_mat_contra.emission = Color("ff4a1f")
			var molde := Node3D.new()
			var st := SurfaceTool.new()
			for k in 3:
				for lado in [-1.0, 1.0]:
					var c := Vector3((k - 1) * 2.4, 0.0, 0.0)
					var b := Formas.barra(molde, c + Vector3(1.1, 0, 0), c + Vector3(-0.7, 0, 3.4 * lado), 0.27, _mat_contra)
					st.append_from(b.mesh, 0, b.transform)
			_malha_contra = st.commit()
			_malha_contra.surface_set_material(0, _mat_contra)
			molde.free()
		var no := MeshInstance3D.new()
		no.mesh = _malha_contra
		no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var p: Vector2 = _turbos[i][0]
		var d: Vector2 = _turbos[i][1]
		no.position = Vector3(p.x, altura(p.x, p.y) + 0.13, p.y)
		no.rotation.y = -d.angle()
		add_child(no)
		_contra[i] = [no, 0.0]
	_contra[i][1] = maxf(_contra[i][1], segundos)

func mola(p: Vector2) -> void:
	var y := altura(p.x, p.y)
	Efeitos.circulo(self, Vector3(p.x, y, p.y), 3.0, Color("ff4fb0"))
	_molas.append(p)
	marca(p, 3.0, Color("ff4fb0"))

## Chamado pelo carro a cada passo.
func interagir(carro: CharacterBody3D) -> void:
	var p := Vector2(carro.global_position.x, carro.global_position.z)
	var agora := Time.get_ticks_msec() / 1000.0
	for q in _quebraveis:
		if q.size() > 3:
			continue # peca com regra propria (arena 2)
		if q[0].visible:
			if p.distance_to(q[1]) < carro.MODELOS[carro.modelo].alcance and absf(carro.global_position.y - q[0].position.y) < 2.5:
				q[0].visible = false
				q[2] = agora + 20.0
				_estilhacar(q[0].position)
				carro.tropecar()
		elif agora > q[2] and p.distance_to(q[1]) > 15.0:
			q[0].visible = true
	if carro.is_on_floor():
		for i in _turbos.size():
			var t: Array = _turbos[i]
			var d: Vector2 = p - t[0]
			var ao_longo := d.dot(t[1])
			var de_lado := absf(d.cross(t[1]))
			if absf(ao_longo) < 4.5 and de_lado < 4.4:
				if carro.pisar_seta(t[1]) and is_processing():
					carro.efeito_freio_seta()
					avisar_contra(i)
			elif carro.piloto == null and ao_longo > 0.0 and ao_longo < AVISO_CONTRA and de_lado < 6.0 and carro.sentido_da_seta(t[1]) < -0.7:
				avisar_contra(i, 0.15) # quem joga ve a faixa vermelha antes de chegar
		for m in _molas:
			if p.distance_squared_to(m) < 9.0:
				carro.lancar(17.0)
		# na ponta da rampa o carro sai voando conforme a velocidade com que chegou
		var plana := Vector2(carro.velocity.x, carro.velocity.z)
		for r in _pontas:
			var d: Vector2 = p - r[0]
			var antes := d.dot(r[1])
			var embalo := plana.dot(r[1])
			if antes > -2.2 and antes < 1.2 and absf(d.cross(r[1])) < 4.5 and embalo > 7.5 and absf(carro.global_position.y - r[3]) < 1.6:
				carro.lancar(minf(embalo * r[2] * 1.18, 18.0))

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

## Minimapa: um pixel por 3 m.
## Cor do chao no minimapa; transparente fora da area de jogo.
func cor_mapa(p: Vector2) -> Color:
	if p.length() > Relevo.RAIO_PAREDAO:
		return Color(0, 0, 0, 0)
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

func imagem_mapa() -> Image:
	var lado := int(raio_limite() * 2.0 / 3.0)
	var img := Image.create_empty(lado, lado, false, Image.FORMAT_RGBA8)
	for j in lado:
		for i in lado:
			var p := Vector2(i, j) * 3.0 - Vector2.ONE * raio_limite()
			var cor := cor_mapa(p)
			if cor.a > 0.0:
				img.set_pixel(i, j, cor)
	for m in _marcas:
		var c: Vector2 = (m[0] + Vector2.ONE * raio_limite()) / 3.0
		var r: float = maxf(m[1] / 3.0, 1.0)
		for j in range(int(c.y - r), int(c.y + r) + 1):
			for i in range(int(c.x - r), int(c.x + r) + 1):
				if i >= 0 and j >= 0 and i < lado and j < lado and Vector2(i, j).distance_to(c) <= r:
					img.set_pixel(i, j, m[2])
	return img

# ---------------------------------------------------------------- luz e ceu

func _ambiente() -> void:
	var movel := preload("res://scripts/mobile.gd").ativo()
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
	env.ssao_enabled = false # custava um quarto dos quadros; as sombras do sol bastam
	# sem bloom: pontos de luz distantes viravam claroes brancos
	env.fog_enabled = true
	env.fog_light_color = Color("dfae8c")
	# neblina por distancia: limpa de perto, fecha no limite de visao
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = visao() * 0.35
	env.fog_depth_end = visao()
	env.fog_depth_curve = 1.6
	env.fog_density = 1.0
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
	sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sol.directional_shadow_max_distance = 110.0
	if movel:
		sol.directional_shadow_max_distance = 70.0
	add_child(sol)
