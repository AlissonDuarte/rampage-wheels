## Plantas modeladas por codigo (folha por folha) e plantadas em MultiMesh, por blocos.
extends RefCounted

const BLOCO := 64.0

var _pai: Node3D
var _rng := RandomNumberGenerator.new()
var _modelos := {} # nome -> Array[ArrayMesh]
var _lotes := {} # [malha, bloco] -> Array[Transform3D]
var _alcance := {} # malha -> distancia maxima de desenho (0 = sempre)
var _mat := ShaderMaterial.new()
var _proprios := {} # malha de pacote -> material dela
## Servidor de partida (arena.so_fisica): planta so desenho, entao nao modela nem carrega nada. Quem chama sorteia
## posicao e escala no argumento, entao os sorteios da arena (e o que colide depois) saem iguais.
var _so_fisica := false

func _init(pai: Node3D) -> void:
	_pai = pai
	_so_fisica = pai.get("so_fisica") == true
	if _so_fisica:
		return
	_rng.seed = 99
	_mat.shader = load("res://shaders/planta.gdshader")
	for i in 3:
		_add("palmeira", _palmeira(6.5 + i * 1.6), 0.0)
		_add("arvore", _arvore(), 0.0)
		_add("pinheiro", _pinheiro(6.0 + i * 1.5), 0.0)
		_add("moita", _moita(Color("2f6b2a"), Color("7fb844")), 130.0)
		_add("samambaia", _samambaia(), 100.0)
		_add("capim", _capim(Color("3d6b24"), Color("b3d65a"), 0.95), 90.0)
		_add("capim_seco", _capim(Color("7a6a34"), Color("d9c47a"), 0.7), 90.0)
		_add("junco", _capim(Color("3b5e2c"), Color("8fae4e"), 2.2), 110.0)
	_add("flor", _flores(), 70.0)
	_pacotes()
	_secas()

func _add(nome: String, malha: ArrayMesh, alcance: float) -> void:
	if not _modelos.has(nome):
		_modelos[nome] = []
	_modelos[nome].append(malha)
	_alcance[malha] = alcance

func plantar(nome: String, pos: Vector3, escala := 1.0, giro := -1.0) -> void:
	if _so_fisica:
		return
	var lista: Array = _modelos[nome]
	# poucas variacoes por bloco: menos desenhos, sem parecer repetido no mapa
	var b := Vector2i(floori(pos.x / BLOCO), floori(pos.z / BLOCO))
	var malha: ArrayMesh = lista[posmod(b.x * 7 + b.y * 13 + _rng.randi() % 3, lista.size())]
	var g := _rng.randf() * TAU if giro < 0.0 else giro
	var chave := [malha, b.x, b.y]
	if not _lotes.has(chave):
		_lotes[chave] = []
	_lotes[chave].append(Transform3D(Basis(Vector3.UP, g).scaled(Vector3.ONE * escala), pos))

## Cria um desenho por modelo e bloco; chamar depois de plantar tudo.
func fechar() -> void:
	var movel := preload("res://scripts/mobile.gd").ativo()
	for chave in _lotes:
		var lista: Array = _lotes[chave]
		var centro := Vector3.ZERO
		for t in lista:
			centro += t.origin
		centro /= lista.size()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = chave[0]
		mm.instance_count = lista.size()
		# de uma vez so: instancia por instancia, o Godot espera a placa de video a cada bloco
		var dados := PackedFloat32Array()
		dados.resize(lista.size() * 12)
		for i in lista.size():
			var t: Transform3D = lista[i]
			var o := t.origin - centro
			var bx := t.basis.x
			var by := t.basis.y
			var bz := t.basis.z
			var k := 0
			for v in [bx.x, by.x, bz.x, o.x, bx.y, by.y, bz.y, o.y, bx.z, by.z, bz.z, o.z]:
				dados[i * 12 + k] = v
				k += 1
		mm.buffer = dados
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _proprios.get(chave[0], _mat)
		mmi.position = centro
		var alcance: float = _alcance[chave[0]]
		if alcance > 0.0:
			mmi.visibility_range_end = alcance * (0.6 if movel else 1.0) + BLOCO * 0.5
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pai.add_child(mmi)
	_lotes.clear()

# ------------------------------------------------------------ pacotes do dono

const PSX := "res://assets/plantas/psx/%s.glb"

func _pacotes() -> void:
	# [nome, arquivos, altura de desenho, tom, vento]
	for d in [
		["samambaia_g", ["bracken_01", "bracken_02", "bracken_03"], 100.0, Color(1.05, 1.15, 0.9), 0.12],
		["erva", ["dogbane_01", "dogbane_02"], 100.0, Color(1.1, 1.15, 0.95), 0.16],
		["mato", ["grass_01_large", "grass_01_medium", "grass_01_small"], 85.0, Color(1.15, 1.25, 0.95), 0.2],
		["mato_alto", ["tall_grass_01_large", "tall_grass_01_medium", "tall_grass_01_small"], 100.0, Color(1.2, 1.25, 1.0), 0.26],
		["mato_seco", ["tall_grass_01_large", "tall_grass_01_medium", "tall_grass_01_small"], 100.0, Color(2.1, 1.55, 0.8), 0.24],
		["vara_ouro", ["old-field_goldenrod_01", "old-field_goldenrod_02", "old-field_goldenrod_03"], 95.0, Color(1.15, 1.15, 1.0), 0.2],
		["sumagre", ["rhus_typhina_small_01", "rhus_typhina_small_02", "rhus_typhina_small_03"], 110.0, Color(1.1, 1.15, 0.95), 0.14],
		["aster", ["savory-leaf_aster_01", "savory-leaf_aster_02", "savory-leaf_aster_03", "savory-leaf_aster_04", "savory-leaf_aster_05"], 80.0, Color(1.15, 1.15, 1.05), 0.14],
		["trevo", ["white_clover_medium", "white_clover_large"], 65.0, Color(1.1, 1.2, 0.95), 0.04],
		["cipo", ["virginia_creeper_small", "virginia_creeper_medium", "virginia_creeper_large"], 140.0, Color(1.1, 1.15, 0.95), 0.0],
	]:
		for arquivo in d[1]:
			_carregar(d[0], PSX % arquivo, d[2], d[3], d[4])
## Junta as partes do arquivo numa malha so, ja na posicao certa, para o MultiMesh.
func _carregar(nome: String, caminho: String, alcance: float, tom: Color, vento: float) -> void:
	var textura: Texture2D
	var cena: Node = load(caminho).instantiate()
	var st := SurfaceTool.new()
	for n in cena.find_children("*", "MeshInstance3D", true, false):
		var t: Transform3D = n.transform
		var p: Node = n.get_parent()
		while p != null:
			if p is Node3D:
				t = p.transform * t
			p = p.get_parent()
		for s in n.mesh.get_surface_count():
			st.append_from(n.mesh, s, t)
			if textura == null:
				textura = (n.mesh.surface_get_material(s) as BaseMaterial3D).albedo_texture
	cena.free()
	var malha := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/planta_tex.gdshader")
	mat.set_shader_parameter("albedo", textura)
	mat.set_shader_parameter("tom", tom)
	mat.set_shader_parameter("vento", vento)
	_proprios[malha] = mat
	_add(nome, malha, alcance)

# ------------------------------------------------------------ pecas

func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

## marca: 1 = detalhe miudo (some de longe), 2 = folha que recebe a mesma luz dos dois lados
func _v(st: SurfaceTool, p: Vector3, n: Vector3, cor: Color, balanco: float, marca := 0.0) -> void:
	st.set_uv2(Vector2(marca, 0))
	st.set_normal(n)
	st.set_color(Color(cor.r, cor.g, cor.b, balanco))
	st.add_vertex(p)

## Folha em losango entre a base e a ponta.
func _folha(st: SurfaceTool, base: Vector3, ponta: Vector3, largura: float, cor: Color, b0: float, b1: float) -> void:
	var eixo := ponta - base
	var lado := eixo.cross(Vector3.UP)
	if lado.length_squared() < 0.0001:
		lado = Vector3.RIGHT
	lado = lado.normalized() * largura * 0.5
	var n := lado.cross(eixo).normalized()
	if n.y < 0.0:
		n = -n
	n = (n + Vector3.UP * 0.6).normalized()
	var meio := base + eixo * 0.45 + n * largura * 0.25
	var escuro := cor.darkened(0.28)
	var claro := cor.lightened(0.14)
	var bm := (b0 + b1) * 0.5
	for t in [[base, meio + lado, meio - lado, escuro, cor, cor, b0, bm, bm], [meio + lado, ponta, meio - lado, cor, claro, cor, bm, b1, bm]]:
		for i in 3:
			_v(st, t[i], n, t[3 + i], t[6 + i])

## Tubo entre dois pontos (tronco e galhos).
func _tubo(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, cor: Color, lados := 7) -> void:
	var eixo := (b - a).normalized()
	var x := eixo.cross(Vector3.FORWARD if absf(eixo.z) < 0.9 else Vector3.RIGHT).normalized()
	var y := eixo.cross(x)
	for i in lados:
		var d0 := x * cos(TAU * i / lados) + y * sin(TAU * i / lados)
		var d1 := x * cos(TAU * (i + 1) / lados) + y * sin(TAU * (i + 1) / lados)
		var c := cor.darkened(0.12 if i % 2 == 0 else 0.0)
		for t in [[a + d0 * ra, d0], [b + d0 * rb, d0], [b + d1 * rb, d1], [a + d0 * ra, d0], [b + d1 * rb, d1], [a + d1 * ra, d1]]:
			_v(st, t[0], t[1], c, 0.0)

## Palma: haste arqueada com dezenas de foliolos dos dois lados.
func _palma(st: SurfaceTool, base: Vector3, azimute: float, compr: float, sobe: float, cai: float, cor: Color, pares: int, folha: float) -> void:
	var dir := Vector3(cos(azimute), 0, sin(azimute))
	var lado := Vector3(-dir.z, 0, dir.x)
	var anterior := base
	for i in range(1, pares + 1):
		var t := float(i) / pares
		var p := base + dir * compr * t + Vector3.UP * (sobe * t - cai * t * t)
		_tubo(st, anterior, p, 0.07 * (1.1 - t), 0.07 * (1.05 - t), cor.lerp(Color("8a8a30"), 0.5), 3)
		var frente := (p - anterior).normalized()
		var tam := folha * (0.35 + sin(t * 2.7) * 0.75)
		for s in [-1.0, 1.0]:
			var d: Vector3 = (lado * s * 0.85 + frente * 0.65 + Vector3.DOWN * (0.25 + t * 0.35)).normalized()
			var tom := cor.lerp(Color("a9c94a"), _rng.randf() * 0.35)
			_folha(st, p, p + d * tam * _rng.randf_range(0.85, 1.15), folha * 0.17, tom, t * 0.7, t)
		anterior = p

func _palmeira(alt: float) -> ArrayMesh:
	var st := _st()
	var curva := Vector3(_rng.randf_range(-1.3, 1.3), 0, _rng.randf_range(-1.3, 1.3))
	var anterior := Vector3(0, -0.3, 0)
	var aneis := 16
	for i in aneis:
		var t := float(i + 1) / aneis
		var p := Vector3(0, alt * t, 0) + curva * t * t
		var r := lerpf(0.36, 0.2, t)
		# cada anel abre em cima, como as cicatrizes das folhas velhas
		_tubo(st, anterior, p, r * 0.86, r * 1.12, Color("8a7055") if i % 2 == 0 else Color("75603f"), 8)
		anterior = p
	var topo := anterior
	for i in 13:
		var ang := TAU * i / 13.0 + _rng.randf() * 0.4
		var alta := i % 2 == 0
		_palma(st, topo, ang, _rng.randf_range(3.2, 4.3), 2.6 if alta else 1.2, 2.9 if alta else 3.1, Color("2f7a2c") if alta else Color("3f8f30"), 17, 1.05)
	for i in 4: # palhas secas penduradas
		_palma(st, topo + Vector3(0, -0.2, 0), TAU * i / 4.0 + 0.5, 1.6, 0.0, 2.6, Color("a98a4c"), 9, 0.7)
	for i in 5:
		var d := Vector3(cos(i * 1.3), 0, sin(i * 1.3)) * 0.27
		_tubo(st, topo + d + Vector3(0, -0.55, 0), topo + d + Vector3(0, -0.2, 0), 0.1, 0.17, Color("8f7a2a"))
	return st.commit()

func _copa(st: SurfaceTool, centro: Vector3, raio: float, folhas: int, escura: Color, clara: Color, tam: float) -> void:
	for i in folhas:
		var d := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized()
		var p := centro + d * Vector3(raio, raio * 0.7, raio) * _rng.randf_range(0.55, 1.0)
		var fora := (d + Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-0.6, 0.5), _rng.randf_range(-0.8, 0.8))).normalized()
		var cor := escura.lerp(clara, clampf(d.y * 0.55 + 0.45 + _rng.randf_range(-0.25, 0.25), 0.0, 1.0))
		_folha(st, p, p + fora * tam, tam * 0.55, cor, 0.2, 0.45)

func _arvore() -> ArrayMesh:
	var st := _st()
	var tronco := Color("6e4f36")
	var no := Vector3(_rng.randf_range(-0.3, 0.3), 2.4, _rng.randf_range(-0.3, 0.3))
	_tubo(st, Vector3(0, -0.3, 0), no, 0.34, 0.24, tronco, 8)
	for i in 5:
		var ang := TAU * i / 5.0 + _rng.randf()
		var ponta := no + Vector3(cos(ang) * 1.8, _rng.randf_range(1.2, 2.6), sin(ang) * 1.8)
		_tubo(st, no, ponta, 0.18, 0.07, tronco, 5)
		_copa(st, ponta + Vector3(0, 0.3, 0), 1.6, 150, Color("24561f"), Color("82b23c"), 0.45)
	_copa(st, no + Vector3(0, 3.0, 0), 1.8, 170, Color("2b6224"), Color("95c247"), 0.45)
	return st.commit()

func _moita(escura: Color, clara: Color) -> ArrayMesh:
	var st := _st()
	_copa(st, Vector3(0, 0.55, 0), 1.0, 190, escura, clara, 0.36)
	for i in 3:
		_copa(st, Vector3(cos(i * 2.1) * 0.8, 0.35, sin(i * 2.1) * 0.8), 0.6, 70, escura, clara, 0.3)
	return st.commit()

func _samambaia() -> ArrayMesh:
	var st := _st()
	for i in 10:
		_palma(st, Vector3(0, 0.1, 0), TAU * i / 10.0 + _rng.randf() * 0.4, _rng.randf_range(0.9, 1.5), 1.6, 1.3, Color("3f8a34"), 9, 0.42)
	return st.commit()

func _capim(base_cor: Color, ponta_cor: Color, alt: float) -> ArrayMesh:
	var st := _st()
	for k in 22:
		var ang := _rng.randf() * TAU
		var p := Vector3(cos(ang), 0, sin(ang)) * sqrt(_rng.randf()) * 0.55
		var tomba := Vector3(cos(ang), 0, sin(ang)) * _rng.randf_range(0.15, 0.6) * alt
		var h := alt * _rng.randf_range(0.55, 1.15)
		var lado := Vector3(-sin(ang), 0, cos(ang)) * 0.045
		var n := (Vector3.UP + tomba.normalized() * 0.4).normalized()
		var antes := p
		for i in range(1, 4):
			var t := i / 3.0
			var q := p + Vector3(0, h * (t - 0.18 * t * t), 0) + tomba * t * t
			var w0 := lado * (1.0 - (i - 1) / 3.0)
			var w1 := lado * (1.0 - t)
			var c0 := base_cor.lerp(ponta_cor, (i - 1) / 3.0)
			var c1 := base_cor.lerp(ponta_cor, t)
			var b0 := pow((i - 1) / 3.0, 1.5) * 0.8
			var b1 := pow(t, 1.5) * 0.8
			for v in [[antes - w0, c0, b0], [antes + w0, c0, b0], [q + w1, c1, b1], [antes - w0, c0, b0], [q + w1, c1, b1], [q - w1, c1, b1]]:
				_v(st, v[0], n, v[1], v[2])
			antes = q
	return st.commit()

func _flores() -> ArrayMesh:
	var st := _st()
	var cores := [Color("ffd23f"), Color("ff6f91"), Color("f4f0ff")]
	for k in 9:
		var p := Vector3(_rng.randf_range(-0.7, 0.7), 0, _rng.randf_range(-0.7, 0.7))
		var topo := p + Vector3(0, _rng.randf_range(0.3, 0.6), 0)
		_tubo(st, p, topo, 0.012, 0.012, Color("4f7a2a"), 3)
		for i in 5:
			var a := TAU * i / 5.0
			_folha(st, topo, topo + Vector3(cos(a) * 0.12, 0.03, sin(a) * 0.12), 0.09, cores[k % 3], 0.4, 0.5)
	return st.commit()

## Pinheiro em saias serrilhadas, com neve por cima de cada uma.
func _pinheiro(alt: float) -> ArrayMesh:
	var st := _st()
	_tubo(st, Vector3(0, -0.3, 0), Vector3(0, alt * 0.9, 0), 0.3, 0.06, Color("5a4030"), 7)
	var saias := 8
	for k in saias:
		var t := float(k) / saias
		var y := lerpf(alt * 0.16, alt * 0.86, t)
		var r := lerpf(alt * 0.29, alt * 0.07, t)
		var pico := Vector3(0, y + r * 0.95, 0)
		var pontas := 16
		for camada in [[1.0, 0.0, Color("1f4a36"), Color("2f6b49")], [0.7, 0.38, Color("d3e3f4"), Color("f7fbff")]]:
			var borda: Array[Vector3] = []
			for i in pontas:
				var a := TAU * i / pontas + k * 0.7
				var rr: float = r * camada[0] * (1.0 if i % 2 == 0 else 0.68) * _rng.randf_range(0.88, 1.1)
				borda.append(Vector3(cos(a) * rr, y - (0.12 if i % 2 == 0 else 0.0) * r + camada[1] * r, sin(a) * rr))
			var cume: Vector3 = pico + Vector3(0, camada[1] * r * 0.4, 0)
			for i in pontas:
				var a: Vector3 = borda[i]
				var b: Vector3 = borda[(i + 1) % pontas]
				var n := (b - cume).cross(a - cume).normalized()
				if n.y < 0.0:
					n = -n
				_v(st, cume, n, camada[3], 0.05)
				_v(st, a, n, camada[2], 0.12)
				_v(st, b, n, camada[2], 0.12)
	_copa(st, Vector3(0, alt * 0.95, 0), alt * 0.05, 30, Color("e8f2fc"), Color("ffffff"), 0.25)
	return st.commit()

# ------------------------------------------------------------ deserto

func _secas() -> void:
	for i in 3:
		_add("saguaro", _saguaro(3.6 + i * 0.9, 1 + i), 210.0)
		_add("barril", _barril(), 120.0)
		_add("palma", _opuntia(), 130.0)
		_add("agave", _agave(i == 2), 150.0)
		_add("iuca", _iuca(2.2 + i * 0.8), 180.0)
		_add("ocotillo", _ocotillo(), 150.0)
		_add("galhada", _galhada(), 110.0)
		_add("florzinha", _flor_do_deserto([Color("ff5fa2"), Color("ffb01f"), Color("b06cff")][i]), 75.0)

const ESPINHO := Color("f1e6bd")

func _espinho(st: SurfaceTool, p: Vector3, fora: Vector3, compr: float) -> void:
	var lado := fora.cross(Vector3.UP)
	lado = (Vector3.RIGHT if lado.length_squared() < 0.001 else lado.normalized()) * compr * 0.09
	for a in [-0.45, 0.45]:
		var d: Vector3 = (fora + Vector3(0, a, 0) + lado.normalized() * a * 0.8).normalized()
		for v in [p + lado, p - lado, p + d * compr]:
			_v(st, v, fora, ESPINHO, 0.0, 1.0)

## Caule de cacto: segue os pontos, com costelas, sulcos escuros e tufos de espinhos.
func _caule(st: SurfaceTool, pts: Array, raios: Array, cor: Color, costelas: int, espinho: float) -> void:
	var lados := costelas * 3
	var aneis := []
	var eixo_x := Vector3.RIGHT
	for k in pts.size():
		var eixo: Vector3 = (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		eixo_x = (eixo_x - eixo * eixo_x.dot(eixo)).normalized()
		var eixo_y := eixo.cross(eixo_x)
		var anel := []
		for i in lados:
			var a := TAU * i / lados
			var d := eixo_x * cos(a) + eixo_y * sin(a)
			var crista := 1.0 if i % 3 == 0 else (0.82 if i % 3 == 1 else 0.82)
			var tom := cor.lightened(0.16) if i % 3 == 0 else cor.darkened(0.22)
			anel.append([pts[k] + d * raios[k] * crista, d, tom])
		aneis.append(anel)
	for k in aneis.size() - 1:
		for i in lados:
			var j := (i + 1) % lados
			for q in [aneis[k][i], aneis[k + 1][i], aneis[k + 1][j], aneis[k][i], aneis[k + 1][j], aneis[k][j]]:
				_v(st, q[0], q[1], q[2], 0.0)
	if espinho > 0.0:
		for k in range(1, aneis.size()):
			for i in range(0, lados, 3):
				_espinho(st, aneis[k][i][0], aneis[k][i][1], espinho)

func _flor(st: SurfaceTool, p: Vector3, raio: float, cor: Color) -> void:
	for volta in 2:
		var petalas := 9 - volta * 3
		for i in petalas:
			var a := TAU * i / petalas + volta * 0.4
			var r := raio * (1.0 - volta * 0.4)
			_folha(st, p, p + Vector3(cos(a) * r, r * (0.35 + volta * 0.6), sin(a) * r), r * 0.55, cor.lightened(volta * 0.3), 0.0, 0.0)
	_folha(st, p, p + Vector3(0, raio * 0.5, 0), raio * 0.4, Color("ffe066"), 0.0, 0.0)

## Trecho de caule arredondado na ponta.
func _braco(st: SurfaceTool, caminho: Array, raio: float, cor: Color, flor: bool) -> void:
	var pts := []
	var raios := []
	for k in caminho.size() - 1:
		var passos := maxi(int(caminho[k].distance_to(caminho[k + 1]) / 0.28), 1)
		for n in passos:
			pts.append((caminho[k] as Vector3).lerp(caminho[k + 1], float(n) / passos))
			raios.append(raio)
	var fim: Vector3 = caminho[caminho.size() - 1]
	var dir: Vector3 = (fim - caminho[caminho.size() - 2]).normalized()
	for t in [[0.0, 1.0], [0.55, 0.85], [0.85, 0.55], [1.0, 0.08]]:
		pts.append(fim + dir * raio * t[0])
		raios.append(raio * t[1])
	_caule(st, pts, raios, cor, 9, 0.11)
	if flor:
		var topo := fim + dir * raio
		for i in 3:
			_flor(st, topo + Vector3(cos(i * 2.1) * raio * 0.5, -0.04, sin(i * 2.1) * raio * 0.5), 0.17, Color("fff4d6"))

func _saguaro(alt: float, bracos: int) -> ArrayMesh:
	var st := _st()
	var verde := Color("4f7f45")
	_braco(st, [Vector3(0, -0.2, 0), Vector3(0, alt, 0)], 0.38, verde, true)
	var giro := _rng.randf() * TAU
	for i in bracos:
		var a := giro + TAU * i / maxi(bracos, 2) + _rng.randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), 0, sin(a))
		var y := alt * _rng.randf_range(0.34, 0.6)
		var cotovelo := Vector3(0, y + 0.3, 0) + d * 0.85
		_braco(st, [Vector3(0, y, 0), Vector3(0, y + 0.08, 0) + d * 0.6, cotovelo, cotovelo + Vector3(0, alt * _rng.randf_range(0.18, 0.34), 0) + d * 0.08], 0.25, verde.lightened(0.04 * i), i == 0)
	return st.commit()

func _barril() -> ArrayMesh:
	var st := _st()
	var verde := Color("5d8a3c")
	for d in [[Vector3.ZERO, 1.0], [Vector3(0.62, 0, 0.3), 0.55], [Vector3(-0.35, 0, 0.6), 0.4]]:
		var p: Vector3 = d[0]
		var s: float = d[1]
		var pts := []
		var raios := []
		for t in [[-0.1, 0.28], [0.08, 0.44], [0.26, 0.52], [0.46, 0.53], [0.64, 0.48], [0.8, 0.36], [0.89, 0.2], [0.92, 0.04]]:
			pts.append(p + Vector3(0, t[0] * s, 0))
			raios.append(t[1] * s)
		_caule(st, pts, raios, verde, 12, 0.16 * s)
		for i in 5:
			_flor(st, p + Vector3(cos(TAU * i / 5.0) * 0.2 * s, 0.86 * s, sin(TAU * i / 5.0) * 0.2 * s), 0.13 * s, Color("ff7a1f") if s > 0.9 else Color("ffd23f"))
	return st.commit()

## Raquete (palma): disco oval com espessura, espinhos e, as vezes, frutos.
func _raquete(st: SurfaceTool, base: Vector3, cima: Vector3, frente: Vector3, tam: float, cor: Color) -> void:
	var lado := cima.cross(frente).normalized()
	frente = lado.cross(cima).normalized()
	var centro := base + cima * tam * 0.55
	var borda := []
	for i in 14:
		var a := TAU * i / 14.0
		borda.append(centro + lado * sin(a) * tam * 0.4 - cima * cos(a) * tam * 0.56)
	for f in [-1.0, 1.0]:
		var bojo: Vector3 = centro + frente * f * tam * 0.11
		for i in 14:
			var a: Vector3 = borda[i]
			var b: Vector3 = borda[(i + 1) % 14]
			_v(st, bojo, frente * f, cor.lightened(0.1), 0.0)
			_v(st, a, (frente * f + (a - centro).normalized()).normalized(), cor.darkened(0.18), 0.0)
			_v(st, b, (frente * f + (b - centro).normalized()).normalized(), cor.darkened(0.18), 0.0)
		for i in 7:
			var q := bojo.lerp(borda[i * 2], _rng.randf_range(0.3, 0.75))
			_espinho(st, q, frente * f, tam * 0.11)

func _opuntia() -> ArrayMesh:
	var st := _st()
	var fila := [[Vector3(0, -0.05, 0), Vector3.UP, 0]]
	var feitas := 0
	while not fila.is_empty() and feitas < 12:
		var n: Array = fila.pop_front()
		var tam: float = 0.82 - n[2] * 0.11 + _rng.randf_range(-0.06, 0.08)
		var cima: Vector3 = n[1]
		var frente := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()
		_raquete(st, n[0], cima, frente, tam, Color("6f9a45").lerp(Color("8fae58"), _rng.randf()))
		feitas += 1
		var ponta: Vector3 = n[0] + cima * tam * 0.98
		if n[2] < 2:
			for i in (3 if n[2] == 0 else 2):
				var d := (cima + Vector3(_rng.randf_range(-1.1, 1.1), _rng.randf_range(-0.2, 0.4), _rng.randf_range(-1.1, 1.1))).normalized()
				fila.append([ponta - cima * tam * 0.08, d, n[2] + 1])
		else: # fruto ou flor na ponta
			_flor(st, ponta, 0.14, Color("e23a5c") if _rng.randf() < 0.6 else Color("ffc21f"))
	return st.commit()

## Folha grossa e pontuda (agave e iuca): calha que afina ate o espinho.
func _lanca(st: SurfaceTool, base: Vector3, azimute: float, elevacao: float, compr: float, larg: float, curva: float, cor: Color, borda: Color) -> void:
	var dir := Vector3(cos(azimute), 0, sin(azimute))
	var lado := Vector3(-dir.z, 0, dir.x)
	var antes := []
	for i in 6:
		var t := i / 5.0
		var p := base + (dir * cos(elevacao) + Vector3.UP * sin(elevacao)) * compr * t + Vector3.UP * curva * t * t * compr
		var w := larg * (1.0 - t) * (0.55 + 1.6 * t - 1.2 * t * t)
		var fundo := p - Vector3.UP * w * 0.45
		var atual := [p - lado * w, fundo, p + lado * w]
		if i > 0:
			for par in [[0, 1], [1, 2]]:
				for q in [[antes, par[0]], [atual, par[0]], [atual, par[1]], [antes, par[0]], [atual, par[1]], [antes, par[1]]]:
					var k: int = q[1]
					_v(st, q[0][k], (Vector3.UP * 0.8 + lado * (k - 1) * -0.5).normalized(), cor.darkened(0.25) if k == 1 else borda, 0.0, 2.0)
		antes = atual
	var ponta := base + (dir * cos(elevacao) + Vector3.UP * sin(elevacao)) * compr + Vector3.UP * curva * compr
	_espinho(st, ponta, (dir + Vector3.UP * (sin(elevacao) + curva)).normalized(), 0.14)

func _agave(com_haste: bool) -> ArrayMesh:
	var st := _st()
	var cores := [Color("5f8a78"), Color("7fa68e"), Color("9bbd9a")]
	for camada in 3:
		var n := 11 - camada * 2
		for i in n:
			var a := TAU * i / n + camada * 0.35 + _rng.randf_range(-0.12, 0.12)
			_lanca(st, Vector3(0, 0.05 + camada * 0.07, 0), a, 0.3 + camada * 0.38, _rng.randf_range(1.0, 1.3) - camada * 0.16, 0.2, 0.22, cores[camada], Color("cfdca6"))
	if com_haste:
		_tubo(st, Vector3(0, 0.3, 0), Vector3(0.12, 3.4, 0.05), 0.08, 0.04, Color("a3a860"), 6)
		for i in 9:
			var a := i * 2.4
			var p := Vector3(0.09, 2.2 + i * 0.14, 0.03)
			var fim := p + Vector3(cos(a), 0.5, sin(a)) * (0.5 - i * 0.03)
			_tubo(st, p, fim, 0.025, 0.012, Color("a3a860"), 4)
			_copa(st, fim, 0.14, 14, Color("e0a51f"), Color("ffe066"), 0.1)
	return st.commit()

func _iuca(alt: float) -> ArrayMesh:
	var st := _st()
	var casca := Color("8a7350")
	var no := Vector3(_rng.randf_range(-0.25, 0.25), alt * 0.55, _rng.randf_range(-0.25, 0.25))
	_tubo(st, Vector3(0, -0.2, 0), no, 0.24, 0.18, casca, 9)
	var a0 := _rng.randf() * TAU
	for r in 3:
		var a := a0 + TAU * r / 3.0
		var fim := no + Vector3(cos(a) * 0.6, alt * _rng.randf_range(0.28, 0.5), sin(a) * 0.6)
		_tubo(st, no, fim, 0.17, 0.12, casca, 8)
		for i in 9: # folhas secas penduradas no galho
			_lanca(st, no.lerp(fim, 0.35 + i * 0.07), i * 2.4, -0.9, 0.42, 0.05, -0.1, Color("a68c55"), Color("c7ad72"))
		for i in 34:
			var el := _rng.randf_range(-0.2, 1.45)
			_lanca(st, fim, i * 2.4, el, _rng.randf_range(0.6, 0.9), 0.1, -0.05, Color("5e7d42"), Color("a9bd6a"))
	return st.commit()

func _ocotillo() -> ArrayMesh:
	var st := _st()
	for i in 11:
		var a := TAU * i / 11.0 + _rng.randf() * 0.4
		var d := Vector3(cos(a), 0, sin(a))
		var alt := _rng.randf_range(2.0, 3.3)
		var abre := _rng.randf_range(0.5, 1.3)
		var antes := Vector3.ZERO
		for k in range(1, 8):
			var t := k / 7.0
			var p := d * abre * t * (1.6 - t * 0.6) + Vector3(0, alt * t, 0)
			_tubo(st, antes, p, 0.045 - t * 0.022, 0.042 - t * 0.022, Color("6d6247"), 4)
			for f in 5:
				var q := antes.lerp(p, f / 5.0)
				var g := _rng.randf() * TAU
				_folha(st, q, q + Vector3(cos(g) * 0.11, 0.04, sin(g) * 0.11), 0.06, Color("6f9638"), 0.1, 0.2)
			antes = p
		_copa(st, antes + Vector3(0, 0.12, 0), 0.16, 16, Color("c81e14"), Color("ff6a2a"), 0.13)
	return st.commit()

## Arbusto seco: galhos que se dividem tres vezes.
func _ramo(st: SurfaceTool, base: Vector3, dir: Vector3, compr: float, raio: float, nivel: int) -> void:
	var fim := base + dir * compr
	_tubo(st, base, fim, raio, raio * 0.6, Color("8b7355").lightened(nivel * 0.08), 3)
	if nivel >= 3:
		return
	for i in 3:
		var d := (dir + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 0.8), _rng.randf_range(-1, 1)) * 0.8).normalized()
		_ramo(st, base + dir * compr * (0.5 + i * 0.25), d, compr * 0.68, raio * 0.55, nivel + 1)

func _galhada() -> ArrayMesh:
	var st := _st()
	for i in 6:
		var a := TAU * i / 6.0 + _rng.randf()
		_ramo(st, Vector3.ZERO, Vector3(cos(a) * 0.7, _rng.randf_range(0.6, 1.0), sin(a) * 0.7).normalized(), 0.55, 0.04, 0)
	return st.commit()

func _flor_do_deserto(cor: Color) -> ArrayMesh:
	var st := _st()
	for i in 12:
		_lanca(st, Vector3.ZERO, i * 2.4, _rng.randf_range(0.1, 0.8), _rng.randf_range(0.2, 0.36), 0.04, 0.0, Color("6b8a4a"), Color("a6b872"))
	for i in 7:
		var p := Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(0.18, 0.42), _rng.randf_range(-0.35, 0.35))
		_tubo(st, Vector3(p.x * 0.4, 0, p.z * 0.4), p, 0.012, 0.01, Color("6b8a4a"), 3)
		_flor(st, p, 0.11, cor)
	return st.commit()
