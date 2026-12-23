## Junta milhares de placas em poucas malhas: uma por material e por quadra, para o mapa aparecer por partes.
extends RefCounted

const QUADRA := 64.0
const LADO_MAX := 72.0

class Pedaco:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var i := PackedInt32Array()

var _pedacos := {} # material -> {quadra: Pedaco}

func _pedaco(mat: StringName, p: Vector3) -> Pedaco:
	var q := Vector2i(floori(p.x / QUADRA), floori(p.z / QUADRA))
	var d: Dictionary = _pedacos.get_or_add(mat, {})
	if not d.has(q):
		d[q] = Pedaco.new()
	return d[q]

## Placa a-b-c-d virada para "normal". uv: [canto de a, canto de c].
func quad(mat: StringName, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, cor: Color, uv2 := Vector2.ZERO, uv := Rect2(0, 0, 1, 1)) -> void:
	if a.distance_to(b) > LADO_MAX:
		var e := (a + b) * 0.5
		var f := (c + d) * 0.5
		var meio := uv.position.x + uv.size.x * 0.5
		quad(mat, a, e, f, d, normal, cor, uv2, Rect2(uv.position, Vector2(uv.size.x * 0.5, uv.size.y)))
		quad(mat, e, b, c, f, normal, cor, uv2, Rect2(meio, uv.position.y, uv.size.x * 0.5, uv.size.y))
		return
	if b.distance_to(c) > LADO_MAX * 1.8:
		var e := (b + c) * 0.5
		var f := (a + d) * 0.5
		quad(mat, a, b, e, f, normal, cor, uv2, Rect2(uv.position, Vector2(uv.size.x, uv.size.y * 0.5)))
		quad(mat, f, e, c, d, normal, cor, uv2, Rect2(uv.position + Vector2(0, uv.size.y * 0.5), Vector2(uv.size.x, uv.size.y * 0.5)))
		return
	var k := _pedaco(mat, (a + c) * 0.5)
	var t := k.v.size()
	var l := cor.srgb_to_linear()
	k.v.append_array([a, b, c, d])
	k.uv.append_array([uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)])
	for j in 4:
		k.n.append(normal)
		k.c.append(l)
		k.uv2.append(uv2)
	if (c - a).cross(b - a).dot(normal) >= 0.0:
		k.i.append_array([t, t + 1, t + 2, t, t + 2, t + 3])
	else:
		k.i.append_array([t, t + 2, t + 1, t, t + 3, t + 2])

## Cartao que o proprio shader abre a partir de um ponto (halo, reflexo, vapor).
func cartao(mat: StringName, p: Vector3, normal: Vector3, cor: Color, medida: Vector2, de_baixo := false) -> void:
	var k := _pedaco(mat, p)
	var t := k.v.size()
	var l := cor.srgb_to_linear()
	for u: Vector2 in [Vector2(-1, 0.0 if de_baixo else -1.0), Vector2(1, 0.0 if de_baixo else -1.0), Vector2(1, 1), Vector2(-1, 1)]:
		k.v.append(p)
		k.n.append(normal)
		k.c.append(l)
		k.uv.append(u)
		k.uv2.append(medida)
	k.i.append_array([t, t + 1, t + 2, t, t + 2, t + 3])

## Caixa alinhada aos eixos. faces: letras de "xXyYzZ" (minusculo = lado negativo).
func caixa(mat: StringName, a: Vector3, b: Vector3, cor: Color, uv2 := Vector2.ZERO, faces := "xXYzZ") -> void:
	if faces.contains("x"):
		quad(mat, Vector3(a.x, b.y, a.z), Vector3(a.x, b.y, b.z), Vector3(a.x, a.y, b.z), a, Vector3.LEFT, cor, uv2)
	if faces.contains("X"):
		quad(mat, Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3.RIGHT, cor, uv2)
	if faces.contains("z"):
		quad(mat, Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z), a, Vector3(b.x, a.y, a.z), Vector3.FORWARD, cor, uv2)
	if faces.contains("Z"):
		quad(mat, Vector3(a.x, b.y, b.z), b, Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z), Vector3.BACK, cor, uv2)
	if faces.contains("Y"):
		quad(mat, Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), b, Vector3(a.x, b.y, b.z), Vector3.UP, cor, uv2)
	if faces.contains("y"):
		quad(mat, a, Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z), Vector3.DOWN, cor, uv2)

## Barra de a ate b com secao largura x altura; "cima" escolhe o giro.
func barra(mat: StringName, a: Vector3, b: Vector3, largura: float, altura: float, cor: Color, uv2 := Vector2.ZERO, pontas := false, cima := Vector3.UP) -> void:
	var d := (b - a).normalized()
	if absf(d.dot(cima)) > 0.99:
		cima = Vector3.RIGHT
	var s := d.cross(cima).normalized()
	var u := s.cross(d)
	var ls := s * largura * 0.5
	var lu := u * altura * 0.5
	quad(mat, a - ls + lu, b - ls + lu, b + ls + lu, a + ls + lu, u, cor, uv2)
	quad(mat, a - ls - lu, b - ls - lu, b + ls - lu, a + ls - lu, -u, cor, uv2)
	quad(mat, a + ls + lu, b + ls + lu, b + ls - lu, a + ls - lu, s, cor, uv2)
	quad(mat, a - ls + lu, b - ls + lu, b - ls - lu, a - ls - lu, -s, cor, uv2)
	if pontas:
		quad(mat, a - ls + lu, a + ls + lu, a + ls - lu, a - ls - lu, -d, cor, uv2)
		quad(mat, b - ls + lu, b + ls + lu, b + ls - lu, b - ls - lu, d, cor, uv2)

func cilindro(mat: StringName, pe: Vector3, raio: float, altura: float, lados: int, cor: Color, uv2 := Vector2.ZERO, tampa := false) -> void:
	for i in lados:
		var a := TAU * i / lados
		var b := TAU * (i + 1) / lados
		var p := pe + Vector3(cos(a), 0, sin(a)) * raio
		var q := pe + Vector3(cos(b), 0, sin(b)) * raio
		var up := Vector3(0, altura, 0)
		quad(mat, p + up, q + up, q, p, Vector3(cos((a + b) * 0.5), 0, sin((a + b) * 0.5)), cor, uv2)
		if tampa:
			quad(mat, pe + up, p + up, q + up, pe + up, Vector3.UP, cor, uv2)

## Cria os nos. perto: {material: metros} para o que some antes do limite de visao. folga: aumenta a caixa dos cartoes.
func montar(pai: Node3D, materiais: Dictionary, perto := {}, folga := {}, sombra: Array = []) -> int:
	var total := 0
	for mat: StringName in _pedacos:
		for q: Vector2i in _pedacos[mat]:
			var k: Pedaco = _pedacos[mat][q]
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = k.v
			a[Mesh.ARRAY_NORMAL] = k.n
			a[Mesh.ARRAY_COLOR] = k.c
			a[Mesh.ARRAY_TEX_UV] = k.uv
			a[Mesh.ARRAY_TEX_UV2] = k.uv2
			a[Mesh.ARRAY_INDEX] = k.i
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			var g := MeshInstance3D.new()
			g.name = "%s_%d_%d" % [mat, q.x, q.y]
			g.mesh = m
			g.material_override = materiais[mat]
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mat in sombra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if folga.has(mat):
				g.custom_aabb = m.get_aabb().grow(folga[mat])
			if perto.has(mat):
				g.visibility_range_end = perto[mat] + m.get_aabb().size.length() * 0.5
			pai.add_child(g)
			total += k.i.size() / 3
	_pedacos.clear()
	return total
