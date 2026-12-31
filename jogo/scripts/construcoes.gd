## Casas, praca, conteineres, guindaste e bandeiras Stylized AAA com 2 Trim Sheets e poco Hi3D.
extends RefCounted

const PANO := preload("res://shaders/bandeira.gdshader")
const MODELOS := "res://modelos/deserto/%s.glb"

## Junta caixas e triangulos, separados por material, e grava tudo na arena (usado por rampas e Neo Shangai).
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

const TINTAS_VILA := [Color("ffffff"), Color("f5e5d5"), Color("e8d8ca")]

static func _col_local(a: Node3D, base: Transform3D, tam: Vector3, pos: Vector3) -> void:
	Formas.corpo(a, Formas.forma_caixa(tam), base * pos, base.basis.get_euler())

## estilo: 0 sobrado, 1 casa com varanda, 2 casa de adobe com terraco.
static func casa(a: Node3D, pos: Vector3, giro: float, estilo: int, cor: int) -> void:
	var idx := posmod(estilo, 3)
	var malha := Formas.malha_glb(MODELOS % ("arq_casa_%d" % idx))
	var mat := Formas.mat_trim_vila(TINTAS_VILA[posmod(cor, TINTAS_VILA.size())])
	Formas.no(a, malha, mat, pos, Vector3(0.0, giro, 0.0))

	# Colisoes identicas as originais (garante paridade PC/celular e gameplay)
	var base := Transform3D(Basis(Vector3.UP, giro), pos)
	var meia: Vector2 = [Vector2(5.5, 4.8), Vector2(6.5, 4.6), Vector2(6.0, 5.2)][idx]
	var alt: float = [8.0, 4.6, 5.0][idx]
	_col_local(a, base, Vector3(meia.x * 2.0, alt, meia.y * 2.0), Vector3(0, alt * 0.5, 0))
	if idx == 0:
		_col_local(a, base, Vector3(meia.x * 2.0, 2.2, meia.y), Vector3(0, alt + 1.1, 0))
	elif idx == 1:
		for x in [-meia.x + 0.2, -meia.x * 0.36, meia.x * 0.36, meia.x - 0.2]:
			_col_local(a, base, Vector3(0.28, 3.3, 0.28), Vector3(x, 1.65, meia.y + 2.4))
		_col_local(a, base, Vector3(meia.x * 2.0, 2.0, meia.y), Vector3(0, alt + 1.0, 0))
	else:
		_col_local(a, base, Vector3(6.0, 3.2, 5.0), Vector3(-2.6, alt + 1.6, -1.6))
		_col_local(a, base, Vector3(2.6, 1.9, 2.4), Vector3(3.7, alt + 2.5, -2.5))

## Celeiro aberto nas duas pontas (esconderijo e atalho), modelado no Trim Sheet da Vila.
static func celeiro(a: Node3D, pos: Vector3, giro: float, _cor: int) -> void:
	var malha := Formas.malha_glb(MODELOS % "arq_celeiro")
	Formas.no(a, malha, Formas.mat_trim_vila(Color.WHITE), pos, Vector3(0.0, giro, 0.0))
	var base := Transform3D(Basis(Vector3.UP, giro), pos)
	for s in [-1.0, 1.0]:
		_col_local(a, base, Vector3(0.8, 6.4, 15.0), Vector3(s * 7.0, 3.2, 0))
		for z in [-7.5, 7.5]:
			_col_local(a, base, Vector3(3.2, 5.6, 0.3), Vector3(s * 9.0, 2.8, z))
	_col_local(a, base, Vector3(15.0, 0.6, 15.0), Vector3(0, 6.8, 0))

## Praca: poco escultorico do Hi3D, bancos e postes estilizados.
static func praca(a: Node3D, pos: Vector3, giro: float) -> void:
	var poco := Formas.cena_glb(MODELOS % "hi3d_poco_praca", true, 0.86, 0.18)
	Formas.no(a, poco[0], poco[1], pos, Vector3(0.0, giro, 0.0))
	var o := Obra.new(a, pos, giro)
	o.colisao(Vector3(3.4, 1.2, 3.4), Vector3(0, 0.6, 0))
	var madeira := Formas.mat(Color("7b5236"), 0.86)
	var ferro := Formas.mat(Color("3f434a"), 0.72)
	var lanterna := Formas.mat(Color("ffe2a0"), 0.4, 1.8)
	for x in [-9.0, 9.0]:
		for z in [-9.0, 9.0]:
			o.bloco(ferro, Vector3(0.24, 4.6, 0.24), Vector3(x, 2.3, z))
			o.caixa(lanterna, Vector3(0.58, 0.68, 0.58), Vector3(x, 4.8, z))
			o.caixa(ferro, Vector3(0.84, 0.18, 0.84), Vector3(x, 5.22, z))
		o.caixa(madeira, Vector3(0.7, 0.16, 2.6), Vector3(x, 0.65, 0))
		o.caixa(madeira, Vector3(0.16, 0.7, 2.6), Vector3(x + signf(x) * 0.34, 1.05, 0))
		for z in [-1.1, 1.1]:
			o.caixa(ferro, Vector3(0.6, 0.6, 0.14), Vector3(x, 0.3, z))
	o.fim()

# ---------------------------------------------------------------- conteineres

const CORES_CAIXA := ["c94a3c", "327da3", "d99532", "4b8f64", "7d5fa3", "9ea4aa", "2e6396"]

## Conteiner chanfrado de 4,4 x 3,4 x 12 m no Trim Sheet Industrial (1 textura para todas as cores).
static func conteiner(a: Node3D, pos: Vector3, giro: float, cor: int, _fileiras_de_cima := false) -> void:
	var base_cor := Color(CORES_CAIXA[posmod(cor, CORES_CAIXA.size())]).lightened(0.22)
	var malha := Formas.malha_glb(MODELOS % "arq_conteiner")
	Formas.no(a, malha, Formas.mat_trim_ind(base_cor, 0.78, 0.24), pos, Vector3(0.0, giro, 0.0))
	var base := Transform3D(Basis(Vector3.UP, giro), pos)
	_col_local(a, base, Vector3(4.4, 3.4, 12.0), Vector3(0, 1.7, 0))

## Portico de carga chanfrado no Trim Sheet Industrial, com um conteiner pendurado.
static func guindaste(a: Node3D, pos: Vector3, giro: float, vao: float) -> void:
	var malha := Formas.malha_glb(MODELOS % "arq_guindaste")
	Formas.no(a, malha, Formas.mat_trim_ind(Color.WHITE, 0.76, 0.24), pos, Vector3(0.0, giro, 0.0))
	var base := Transform3D(Basis(Vector3.UP, giro), pos)
	var meio := vao * 0.5
	for x in [-meio, meio]:
		for z in [-4.0, 4.0]:
			_col_local(a, base, Vector3(0.9, 11.0, 0.9), Vector3(x, 5.5, z))
	conteiner(a, pos + Basis(Vector3.UP, giro) * Vector3(2.0, 4.5, 0), giro + PI * 0.5, 2)

# ---------------------------------------------------------------- bandeiras

## Mastro com pedestal e ponteira dourada; o pano ondula ao vento na direcao "para".
static func bandeira(pai: Node3D, pos: Vector3, para: Vector3, cor: Color) -> void:
	var metal := Formas.mat(Color("d8dadd"), 0.55)
	var ouro := Formas.mat(Color("e3b23c"), 0.45)
	Formas.cilindro(pai, 0.55, 0.75, 0.5, Formas.mat(Color("8d8079"), 0.88), pos + Vector3(0, 0.25, 0))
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
