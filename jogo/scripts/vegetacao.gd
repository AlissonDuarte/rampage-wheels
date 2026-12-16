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

func _init(pai: Node3D) -> void:
	_pai = pai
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

func _add(nome: String, malha: ArrayMesh, alcance: float) -> void:
	if not _modelos.has(nome):
		_modelos[nome] = []
	_modelos[nome].append(malha)
	_alcance[malha] = alcance

func plantar(nome: String, pos: Vector3, escala := 1.0, giro := -1.0) -> void:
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
	var movel := OS.has_feature("mobile")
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
const DESERTO := "res://assets/plantas/deserto/Desert_plant_%03d.fbx"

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
			_carregar(d[0], PSX % arquivo, d[2], d[3], d[4], null)
	var cores: Texture2D = load("res://assets/plantas/deserto/T_Desert_plants.png")
	# os maiores (cactos, agaves, arbustos secos) e os miudos, separados
	for i in [1, 6, 7, 8, 11]:
		_carregar("cacto_g", DESERTO % i, 190.0, Color(0.95, 1.0, 0.85), 0.03, cores)
	for i in [2, 3, 4, 5, 9, 10, 12, 13, 14, 15, 16, 17, 18, 19, 20]:
		_carregar("cacto_p", DESERTO % i, 110.0, Color(1.0, 1.0, 0.85), 0.03, cores)

## Junta as partes do arquivo numa malha so, ja na posicao certa, para o MultiMesh.
func _carregar(nome: String, caminho: String, alcance: float, tom: Color, vento: float, textura: Texture2D) -> void:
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

func _v(st: SurfaceTool, p: Vector3, n: Vector3, cor: Color, balanco: float) -> void:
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
