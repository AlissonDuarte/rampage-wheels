## Casas, praca, conteineres, guindaste e bandeiras. Cada construcao vira uma malha por material.
extends RefCounted

const PANO := preload("res://shaders/bandeira.gdshader")

## Junta caixas e triangulos, separados por material, e grava tudo na arena.
class Obra:
	var arena: Node3D
	var base: Transform3D
	var _st := {}

	func _init(a: Node3D, pos: Vector3, giro: float) -> void:
		arena = a
		base = Transform3D(Basis(Vector3.UP, giro), pos)

	func _ferramenta(m: Material) -> SurfaceTool:
		if not _st.has(m):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_st[m] = st
		return _st[m]

	func tri(m: Material, a: Vector3, b: Vector3, c: Vector3, centro: Vector3) -> void:
		Formas.tri(_ferramenta(m), base * a, base * b, base * c, base * centro)

	func quad(m: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, centro: Vector3) -> void:
		tri(m, a, b, c, centro)
		tri(m, a, c, d, centro)

	func caixa(m: Material, tam: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
		var t := Transform3D(Basis.from_euler(rot), pos)
		var h := tam * 0.5
		var v: Array[Vector3] = []
		for i in 8:
			v.append(t * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
		for f in [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
			quad(m, v[f[0]], v[f[1]], v[f[2]], v[f[3]], pos)

	## Caixa que tambem barra carros e tiros.
	func bloco(m: Material, tam: Vector3, pos: Vector3) -> void:
		caixa(m, tam, pos)
		colisao(tam, pos)

	func colisao(tam: Vector3, pos: Vector3) -> void:
		Formas.corpo(arena, Formas.forma_caixa(tam), base * pos, base.basis.get_euler())

	func fim() -> void:
		for m in _st:
			Formas.no(arena, _st[m].commit(), m)

# ---------------------------------------------------------------- casas

const PAREDES := ["d9b38c", "c9735a", "8fa9a3", "e3cf9e", "a8826b", "b9bfae", "d98e5f"]
const TELHAS := ["8f3f2e", "5a4a46", "7a5236", "a2522f", "3f5560"]

static func _mats(cor: int, telha: int) -> Dictionary:
	return {
		"parede": Formas.mat(Color(PAREDES[cor % PAREDES.size()])),
		"telha": Formas.mat(Color(TELHAS[telha % TELHAS.size()]), 0.8),
		"telha2": Formas.mat(Color(TELHAS[telha % TELHAS.size()]).darkened(0.28), 0.8),
		"moldura": Formas.mat(Color("f1e9d8")),
		"madeira": Formas.mat(Color("7b5236")),
		"madeira2": Formas.mat(Color("5c3b27")),
		"vidro": Formas.mat(Color("22364a"), 0.12),
		"pedra": Formas.mat(Color("8d8079")),
		"ferro": Formas.mat(Color("3b3b40"), 0.5),
	}

## Janela na face apontada por "lado" (0 frente, 1 direita, 2 fundos, 3 esquerda).
static func _janela(o: Obra, m: Dictionary, lado: int, meia: Vector2, u: float, y: float, venezianas := true) -> void:
	var giro := lado * PI * 0.5
	var b := Basis(Vector3.UP, giro)
	var fora := (meia.y if lado % 2 == 0 else meia.x)
	var p := func(dx: float, dy: float, dz: float) -> Vector3:
		return b * Vector3(u + dx, y + dy, fora + dz)
	var r := Vector3(0, giro, 0)
	o.caixa(m.moldura, Vector3(1.9, 1.9, 0.16), p.call(0, 0, 0.02), r)
	o.caixa(m.vidro, Vector3(1.55, 1.55, 0.14), p.call(0, 0, 0.08), r)
	o.caixa(m.moldura, Vector3(0.09, 1.55, 0.1), p.call(0, 0, 0.16), r)
	o.caixa(m.moldura, Vector3(1.55, 0.09, 0.1), p.call(0, 0, 0.16), r)
	o.caixa(m.pedra, Vector3(2.15, 0.16, 0.34), p.call(0, -1.02, 0.14), r)
	if venezianas:
		for s in [-1.0, 1.0]:
			o.caixa(m.madeira, Vector3(0.62, 1.8, 0.12), p.call(s * 1.3, 0, 0.1), r)
			for k in 5:
				o.caixa(m.madeira2, Vector3(0.5, 0.07, 0.06), p.call(s * 1.3, -0.65 + k * 0.32, 0.18), r)

static func _porta(o: Obra, m: Dictionary, meia: Vector2, u: float) -> void:
	var z := meia.y
	o.caixa(m.moldura, Vector3(2.0, 3.05, 0.18), Vector3(u, 1.55, z + 0.02))
	o.caixa(m.madeira2, Vector3(1.64, 2.8, 0.16), Vector3(u, 1.45, z + 0.09))
	for dx in [-0.38, 0.38]:
		for dy in [0.85, 2.05]:
			o.caixa(m.madeira, Vector3(0.56, 0.95, 0.08), Vector3(u + dx, dy, z + 0.2))
	o.caixa(m.ferro, Vector3(0.14, 0.14, 0.14), Vector3(u + 0.62, 1.45, z + 0.24))
	o.caixa(m.pedra, Vector3(2.6, 0.22, 0.9), Vector3(u, 0.11, z + 0.45))

## Telhado de duas aguas com beiral, fileiras de telha e cumeeira. A cumeeira corre em X.
static func _telhado(o: Obra, m: Dictionary, meia: Vector2, y: float, alto: float) -> void:
	var bx := meia.x + 0.7
	var bz := meia.y + 0.9
	var comp := Vector2(bz, alto).length()
	var ang := atan2(alto, bz)
	for s in [-1.0, 1.0]:
		var meio := Vector3(0, y + alto * 0.5, s * bz * 0.5)
		o.caixa(m.telha, Vector3(bx * 2.0, 0.24, comp), meio, Vector3(s * ang, 0, 0))
		var normal := Vector3(0, cos(ang), s * sin(ang))
		var desce := Vector3(0, -sin(ang), s * cos(ang))
		for k in 7:
			o.caixa(m.telha2, Vector3(bx * 2.0 + 0.04, 0.09, 0.2), meio + desce * (comp * (k / 7.0 - 0.43)) + normal * 0.15, Vector3(s * ang, 0, 0))
		o.caixa(m.madeira2, Vector3(bx * 2.0, 0.22, 0.2), Vector3(0, y - 0.04, s * (bz - 0.05)))
	for x in [-meia.x, meia.x]:
		var centro := Vector3(0, y, 0)
		o.tri(m.parede, Vector3(x, y, -meia.y), Vector3(x, y, meia.y), Vector3(x, y + alto * meia.y / bz, 0), centro)
	o.caixa(m.telha2, Vector3(bx * 2.0 + 0.1, 0.3, 0.45), Vector3(0, y + alto + 0.08, 0))

static func _chamine(o: Obra, m: Dictionary, x: float, y: float, z: float) -> void:
	o.caixa(m.pedra, Vector3(1.0, 2.6, 1.0), Vector3(x, y, z))
	o.caixa(m.ferro, Vector3(1.3, 0.2, 1.3), Vector3(x, y + 1.4, z))

static func _varanda(o: Obra, m: Dictionary, meia: Vector2, altura: float) -> void:
	var z := meia.y
	o.caixa(m.madeira, Vector3(meia.x * 2.0 + 0.4, 0.18, 2.6), Vector3(0, 0.09, z + 1.3))
	for x in [-meia.x + 0.2, -meia.x * 0.36, meia.x * 0.36, meia.x - 0.2]:
		o.bloco(m.madeira2, Vector3(0.28, altura, 0.28), Vector3(x, altura * 0.5, z + 2.4))
		o.caixa(m.madeira2, Vector3(0.5, 0.16, 0.5), Vector3(x, altura, z + 2.4))
	o.caixa(m.telha, Vector3(meia.x * 2.0 + 1.0, 0.16, 3.1), Vector3(0, altura + 0.42, z + 1.4), Vector3(0.22, 0, 0))
	for k in 9:
		o.caixa(m.telha2, Vector3(0.12, 0.08, 3.12), Vector3(-meia.x + k * meia.x / 4.0, altura + 0.53, z + 1.4), Vector3(0.22, 0, 0))

static func _alicerce(o: Obra, m: Dictionary, meia: Vector2, alt: float) -> void:
	o.caixa(m.pedra, Vector3(meia.x * 2.0 + 0.35, 0.7, meia.y * 2.0 + 0.35), Vector3(0, 0.3, 0))
	for x in [-meia.x, meia.x]:
		for z in [-meia.y, meia.y]:
			o.caixa(m.moldura, Vector3(0.4, alt, 0.4), Vector3(x, alt * 0.5, z))

## estilo: 0 sobrado, 1 casa com varanda, 2 casa de adobe com terraco.
static func casa(a: Node3D, pos: Vector3, giro: float, estilo: int, cor: int) -> void:
	var o := Obra.new(a, pos, giro)
	var m := _mats(cor, cor + estilo)
	var meia: Vector2 = [Vector2(5.5, 4.8), Vector2(6.5, 4.6), Vector2(6.0, 5.2)][estilo]
	var alt: float = [8.0, 4.6, 5.0][estilo]
	o.bloco(m.parede, Vector3(meia.x * 2.0, alt, meia.y * 2.0), Vector3(0, alt * 0.5, 0))
	_alicerce(o, m, meia, alt)
	_porta(o, m, meia, -1.8 if estilo == 2 else 0.0)
	for u in [-3.7, 3.7]:
		if estilo != 2 or u > 0.0:
			_janela(o, m, 0, meia, u, 2.1)
		_janela(o, m, 2, meia, u * 0.75, 2.1)
	for lado in [1, 3]:
		_janela(o, m, lado, meia, 0.0, 2.1)
	if estilo == 0:
		for u in [-3.3, 0.0, 3.3]:
			_janela(o, m, 0, meia, u, 6.0, u != 0.0)
			_janela(o, m, 2, meia, u, 6.0, false)
		for lado in [1, 3]:
			for u in [-2.2, 2.2]:
				_janela(o, m, lado, meia, u, 6.0, false)
		o.caixa(m.moldura, Vector3(meia.x * 2.0 + 0.3, 0.28, meia.y * 2.0 + 0.3), Vector3(0, 4.15, 0))
		# sacada sobre a porta
		o.caixa(m.madeira, Vector3(5.0, 0.2, 1.4), Vector3(0, 4.35, meia.y + 0.7))
		o.caixa(m.ferro, Vector3(5.0, 0.1, 0.1), Vector3(0, 5.35, meia.y + 1.36))
		for k in 11:
			o.caixa(m.ferro, Vector3(0.07, 1.0, 0.07), Vector3(-2.45 + k * 0.49, 4.9, meia.y + 1.36))
		_telhado(o, m, meia, alt, 3.0)
		_chamine(o, m, 3.2, alt + 2.1, -1.6)
		o.colisao(Vector3(meia.x * 2.0, 2.2, meia.y), Vector3(0, alt + 1.1, 0))
	elif estilo == 1:
		_varanda(o, m, meia, 3.3)
		_telhado(o, m, meia, alt, 2.8)
		_chamine(o, m, -4.0, alt + 1.8, -1.5)
		o.colisao(Vector3(meia.x * 2.0, 2.0, meia.y), Vector3(0, alt + 1.0, 0))
	else:
		# terraco com mureta, quartinho em cima, vigas aparentes e caixa d'agua
		for s in [-1.0, 1.0]:
			o.caixa(m.parede, Vector3(meia.x * 2.0 + 0.3, 0.9, 0.45), Vector3(0, alt + 0.45, s * meia.y))
			o.caixa(m.parede, Vector3(0.45, 0.9, meia.y * 2.0), Vector3(s * meia.x, alt + 0.45, 0))
		for k in 7:
			o.caixa(m.madeira2, Vector3(0.28, 0.28, 0.9), Vector3(-4.8 + k * 1.6, alt - 0.45, meia.y + 0.3))
		o.bloco(m.parede, Vector3(6.0, 3.2, 5.0), Vector3(-2.6, alt + 1.6, -1.6))
		o.caixa(m.moldura, Vector3(6.3, 0.3, 5.3), Vector3(-2.6, alt + 3.35, -1.6))
		o.caixa(m.vidro, Vector3(1.4, 1.3, 0.1), Vector3(-2.6, alt + 1.8, 0.93))
		for x in [2.7, 4.7]:
			for z in [-3.4, -1.6]:
				o.caixa(m.ferro, Vector3(0.14, 1.6, 0.14), Vector3(x, alt + 0.8, z))
		o.bloco(m.madeira, Vector3(2.6, 1.9, 2.4), Vector3(3.7, alt + 2.5, -2.5))
		for y in [1.8, 2.5, 3.2]:
			o.caixa(m.ferro, Vector3(2.7, 0.12, 2.5), Vector3(3.7, alt + y, -2.5))
		o.caixa(m.telha, Vector3(4.2, 0.14, 2.2), Vector3(2.4, 3.55, meia.y + 0.95), Vector3(0.28, 0, 0))
	o.fim()

## Celeiro aberto nas duas pontas (esconderijo e atalho), com trelicas e telhado.
static func celeiro(a: Node3D, pos: Vector3, giro: float, cor: int) -> void:
	var o := Obra.new(a, pos, giro)
	var m := _mats(cor, 3)
	for s in [-1.0, 1.0]:
		o.bloco(m.madeira, Vector3(0.8, 6.4, 15.0), Vector3(s * 7.0, 3.2, 0))
		for k in 11:
			o.caixa(m.madeira2, Vector3(0.9, 6.4, 0.18), Vector3(s * 7.0, 3.2, -7.0 + k * 1.4))
		for z in [-7.5, 7.5]:
			o.caixa(m.moldura, Vector3(1.0, 6.5, 0.5), Vector3(s * 7.0, 3.25, z))
			# portao escancarado encostado na lateral
			o.caixa(m.parede, Vector3(3.2, 5.6, 0.25), Vector3(s * 9.0, 2.8, z))
			o.caixa(m.moldura, Vector3(0.25, 6.2, 0.1), Vector3(s * 9.0, 2.8, z + signf(z) * 0.18), Vector3(0, 0, 0.5))
			o.colisao(Vector3(3.2, 5.6, 0.3), Vector3(s * 9.0, 2.8, z))
	for z in [-7.4, -2.5, 2.5, 7.4]:
		o.caixa(m.madeira2, Vector3(14.4, 0.4, 0.4), Vector3(0, 6.2, z))
	# o telhado corre no sentido da passagem (Z)
	var t := Obra.new(a, pos, giro + PI * 0.5)
	_telhado(t, m, Vector2(7.6, 7.2), 6.4, 3.2)
	t.fim()
	o.colisao(Vector3(15.0, 0.6, 15.0), Vector3(0, 6.8, 0))
	o.fim()

## Praca: poco coberto, bancos, postes e cercas.
static func praca(a: Node3D, pos: Vector3, giro: float) -> void:
	var o := Obra.new(a, pos, giro)
	var m := _mats(3, 0)
	for k in 12:
		var ang := TAU * k / 12.0
		o.caixa(m.pedra, Vector3(1.0, 1.2, 0.5), Vector3(sin(ang) * 1.8, 0.6, cos(ang) * 1.8), Vector3(0, ang, 0))
	o.colisao(Vector3(3.4, 1.2, 3.4), Vector3(0, 0.6, 0))
	o.caixa(m.vidro, Vector3(2.6, 0.1, 2.6), Vector3(0, 0.7, 0))
	for x in [-1.9, 1.9]:
		o.caixa(m.madeira2, Vector3(0.25, 3.4, 0.25), Vector3(x, 1.7, 0))
	o.caixa(m.ferro, Vector3(3.8, 0.14, 0.14), Vector3(0, 2.7, 0))
	o.caixa(m.madeira, Vector3(0.6, 0.6, 0.6), Vector3(0, 2.1, 0))
	_telhado(o, m, Vector2(1.8, 1.2), 3.4, 1.1)
	for x in [-9.0, 9.0]:
		for z in [-9.0, 9.0]:
			o.bloco(m.ferro, Vector3(0.24, 4.6, 0.24), Vector3(x, 2.3, z))
			o.caixa(m.moldura, Vector3(0.6, 0.7, 0.6), Vector3(x, 4.8, z))
			o.caixa(m.ferro, Vector3(0.8, 0.16, 0.8), Vector3(x, 5.22, z))
		o.caixa(m.madeira, Vector3(0.7, 0.14, 2.6), Vector3(x, 0.65, 0))
		o.caixa(m.madeira, Vector3(0.14, 0.7, 2.6), Vector3(x + signf(x) * 0.34, 1.05, 0))
		for z in [-1.1, 1.1]:
			o.caixa(m.ferro, Vector3(0.6, 0.6, 0.12), Vector3(x, 0.3, z))
	o.fim()

# ---------------------------------------------------------------- conteineres

const CORES_CAIXA := ["b23a2f", "24688c", "c98324", "3f7a55", "6c5090", "8a8f94", "1f4e79"]

## Conteiner de 4,4 x 3,4 x 12 m: chapa ondulada, cantoneiras, portas com travas e placa.
static func conteiner(a: Node3D, pos: Vector3, giro: float, cor: int, fileiras_de_cima := false) -> void:
	var o := Obra.new(a, pos, giro)
	var base := Color(CORES_CAIXA[cor % CORES_CAIXA.size()])
	var chapa := Formas.mat(base, 0.55)
	var vinco := Formas.mat(base.darkened(0.18), 0.55)
	var aco := Formas.mat(base.darkened(0.5), 0.5)
	var ferro := Formas.mat(Color("c8c9cc"), 0.35)
	var placa := Formas.mat(Color("e9e4d8"))
	o.caixa(vinco, Vector3(4.16, 3.16, 11.76), Vector3(0, 1.7, 0))
	o.colisao(Vector3(4.4, 3.4, 12.0), Vector3(0, 1.7, 0))
	for k in 15:
		var z := -5.25 + k * 0.75
		for s in [-1.0, 1.0]:
			o.caixa(chapa, Vector3(0.1, 3.0, 0.4), Vector3(s * 2.12, 1.7, z))
		o.caixa(chapa, Vector3(3.9, 0.08, 0.4), Vector3(0, 3.32, z))
	for k in 6:
		o.caixa(chapa, Vector3(0.36, 3.0, 0.08), Vector3(-1.65 + k * 0.66, 1.7, -5.9))
	for x in [-2.12, 2.12]:
		for z in [-5.92, 5.92]:
			o.caixa(aco, Vector3(0.26, 3.4, 0.26), Vector3(x, 1.7, z))
			for y in [0.16, 3.24]:
				o.caixa(ferro, Vector3(0.34, 0.32, 0.34), Vector3(x, y, z))
		for y in [0.16, 3.26]:
			o.caixa(aco, Vector3(0.22, 0.28, 11.9), Vector3(x, y, 0))
	for z in [-5.92, 5.92]:
		for y in [0.16, 3.26]:
			o.caixa(aco, Vector3(4.3, 0.28, 0.22), Vector3(0, y, z))
	# portas
	o.caixa(aco, Vector3(0.09, 3.0, 0.1), Vector3(0, 1.7, 5.92))
	for s in [-1.0, 1.0]:
		o.caixa(chapa, Vector3(1.9, 2.9, 0.1), Vector3(s * 1.0, 1.7, 5.9))
		for x in [0.45, 1.35]:
			o.caixa(ferro, Vector3(0.08, 2.95, 0.08), Vector3(s * x, 1.7, 6.02))
			o.caixa(ferro, Vector3(0.45, 0.07, 0.07), Vector3(s * (x + 0.16), 1.35, 6.07))
		for y in [0.7, 2.7]:
			o.caixa(aco, Vector3(0.2, 0.16, 0.08), Vector3(s * 1.92, y, 5.98))
	# marca da transportadora
	for s in [-1.0, 1.0]:
		o.caixa(placa, Vector3(0.04, 1.0, 3.6), Vector3(s * 2.18, 2.2, 1.6))
		for k in 3:
			o.caixa(aco, Vector3(0.03, 0.14, 2.8 - k * 0.6), Vector3(s * 2.2, 2.48 - k * 0.27, 1.6))
		o.caixa(placa, Vector3(0.04, 0.22, 1.3), Vector3(s * 2.18, 0.75, -3.9))
	o.fim()

## Portico de carga sobre uma passagem, com um conteiner pendurado.
static func guindaste(a: Node3D, pos: Vector3, giro: float, vao: float) -> void:
	var o := Obra.new(a, pos, giro)
	var amarelo := Formas.mat(Color("e0a81c"), 0.5)
	var escuro := Formas.mat(Color("33343a"), 0.5)
	var meio := vao * 0.5
	for x in [-meio, meio]:
		for z in [-4.0, 4.0]:
			o.bloco(amarelo, Vector3(0.9, 11.0, 0.9), Vector3(x, 5.5, z))
			o.caixa(escuro, Vector3(1.5, 0.9, 1.9), Vector3(x, 0.45, z))
		o.caixa(amarelo, Vector3(0.8, 0.8, 8.8), Vector3(x, 11.2, 0))
		o.caixa(amarelo, Vector3(0.3, 0.3, 9.6), Vector3(x, 6.0, 0), Vector3(0.75, 0, 0))
		o.caixa(amarelo, Vector3(0.3, 0.3, 9.6), Vector3(x, 6.0, 0), Vector3(-0.75, 0, 0))
	for z in [-1.4, 1.4]:
		o.caixa(amarelo, Vector3(vao + 3.0, 0.9, 0.6), Vector3(0, 12.0, z))
	for k in int(vao / 2.0):
		o.caixa(escuro, Vector3(0.2, 0.2, 2.8), Vector3(-meio + 1.0 + k * 2.0, 12.3, 0))
	o.caixa(escuro, Vector3(2.4, 1.0, 3.6), Vector3(2.0, 12.9, 0))
	for x in [0.4, 3.6]:
		o.caixa(escuro, Vector3(0.08, 3.6, 0.08), Vector3(x, 9.8, 0))
	o.caixa(escuro, Vector3(4.4, 0.3, 1.2), Vector3(2.0, 8.0, 0))
	o.fim()
	conteiner(a, pos + Basis(Vector3.UP, giro) * Vector3(2.0, 4.5, 0), giro + PI * 0.5, 2)

# ---------------------------------------------------------------- bandeiras

## Mastro com pedestal e ponteira dourada; o pano ondula ao vento na direcao "para".
static func bandeira(pai: Node3D, pos: Vector3, para: Vector3, cor: Color) -> void:
	var metal := Formas.mat(Color("d8dadd"), 0.3)
	var ouro := Formas.mat(Color("e3b23c"), 0.3)
	Formas.cilindro(pai, 0.55, 0.75, 0.5, Formas.mat(Color("8d8079")), pos + Vector3(0, 0.25, 0))
	Formas.cilindro(pai, 0.08, 0.16, 8.2, metal, pos + Vector3(0, 4.1, 0))
	Formas.esfera(pai, 0.24, ouro, pos + Vector3(0, 8.4, 0))
	Formas.cilindro(pai, 0.2, 0.2, 0.14, ouro, pos + Vector3(0, 8.18, 0))
	var pano := PlaneMesh.new()
	pano.orientation = PlaneMesh.FACE_Z
	pano.size = Vector2(3.4, 2.1)
	pano.center_offset = Vector3(1.7, 0, 0)
	pano.subdivide_width = 24
	pano.subdivide_depth = 8
	var mat := ShaderMaterial.new()
	mat.shader = PANO
	mat.set_shader_parameter("cor", cor)
	mat.set_shader_parameter("fase", pos.x * 0.37 + pos.z * 0.21)
	var mi := Formas.no(pai, pano, mat, pos + Vector3(0, 6.95, 0), Vector3(0, atan2(-para.z, para.x), 0))
	mi.custom_aabb = AABB(Vector3(0, -2, -1), Vector3(3.6, 4, 2))
	for y in [-0.95, 0.95]:
		Formas.cilindro(pai, 0.11, 0.11, 0.12, ouro, pos + Vector3(0, 6.95 + y, 0))
