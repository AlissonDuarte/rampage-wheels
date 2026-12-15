## Ferramentas de modelagem: malhas facetadas, materiais e corpos com colisao.
class_name Formas
extends RefCounted

static var _materiais := {}

static func mat(cor: Color, rugosidade := 0.85, brilho := 0.0, textura := "piso") -> StandardMaterial3D:
	var chave := "%s|%.2f|%.2f|%s" % [cor.to_html(), rugosidade, brilho, textura]
	if not _materiais.has(chave):
		var m := StandardMaterial3D.new()
		m.albedo_color = cor
		m.roughness = rugosidade
		m.metallic_specular = 0.25
		if brilho > 0.0:
			m.emission_enabled = true
			m.emission = cor
			m.emission_energy_multiplier = brilho
		elif cor.a >= 1.0:
			# grao e relevo por cima da cor lisa, projetados no mundo (sem precisar de UV)
			m.albedo_texture = load("res://texturas/%s.jpg" % ("casca_grao" if textura == "casca" else "grao"))
			m.normal_enabled = true
			m.normal_texture = load("res://texturas/%s_normal.jpg" % textura)
			m.normal_scale = 0.35
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * (0.6 if textura == "casca" else 0.22)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if cor.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materiais[chave] = m
	return _materiais[chave]

static func no(pai: Node, mesh: Mesh, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, escala := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.scale = escala
	pai.add_child(mi)
	return mi

static func caixa(pai: Node, tam: Vector3, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = tam
	return no(pai, m, material, pos, rot)

static func cilindro(pai: Node, raio_topo: float, raio_base: float, altura: float, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, lados := 12) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = raio_topo
	m.bottom_radius = raio_base
	m.height = altura
	m.radial_segments = lados
	m.rings = 1
	return no(pai, m, material, pos, rot)

static func esfera(pai: Node, raio: float, material: Material, pos := Vector3.ZERO, escala := Vector3.ONE, lados := 16) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = raio
	m.height = raio * 2.0
	m.radial_segments = lados
	m.rings = int(lados / 2.0)
	return no(pai, m, material, pos, Vector3.ZERO, escala)

static func anel(pai: Node, interno: float, externo: float, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := TorusMesh.new()
	m.inner_radius = interno
	m.outer_radius = externo
	m.rings = 48
	m.ring_segments = 8
	return no(pai, m, material, pos, rot)

## Barra entre dois pontos (trelicas, cabos, varais).
static func barra(pai: Node, a: Vector3, b: Vector3, raio: float, material: Material) -> MeshInstance3D:
	var mi := cilindro(pai, raio, raio, a.distance_to(b), material, (a + b) * 0.5, Vector3.ZERO, 6)
	var dir := (b - a).normalized()
	mi.basis = Basis(Quaternion(Vector3.UP, dir))
	return mi

## Triangulo com a face virada para longe de "centro" (Godot: frente em sentido horario).
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, centro: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.dot((a + b + c) / 3.0 - centro) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	for v in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(v)

## Rocha facetada de raio ~1, achatada no topo como as mesas do deserto.
static func rocha(semente: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var lados := 8
	var niveis := [[-0.35, 1.05], [0.05, 0.98], [0.45, 0.88], [0.55, 0.70], [0.95, 0.58]]
	var aneis: Array = []
	var desvio: Array[float] = []
	for i in lados:
		desvio.append(rng.randf_range(0.72, 1.25))
	for nv in niveis:
		var anel_pts: Array[Vector3] = []
		for i in lados:
			var ang := TAU * i / lados
			var r: float = nv[1] * desvio[i] * rng.randf_range(0.9, 1.1)
			anel_pts.append(Vector3(cos(ang) * r, nv[0] + rng.randf_range(-0.06, 0.06), sin(ang) * r))
		aneis.append(anel_pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in aneis.size() - 1:
		var centro := Vector3(0, (niveis[k][0] + niveis[k + 1][0]) * 0.5, 0)
		for i in lados:
			var j := (i + 1) % lados
			tri(st, aneis[k][i], aneis[k][j], aneis[k + 1][j], centro)
			tri(st, aneis[k][i], aneis[k + 1][j], aneis[k + 1][i], centro)
	var topo: Array = aneis[aneis.size() - 1]
	var alto := Vector3(0, 1.02, 0)
	for i in lados:
		tri(st, topo[i], topo[(i + 1) % lados], alto, Vector3.ZERO)
	return st.commit()

## Cunha para saltos: sobe no sentido -Z.
static func cunha(largura: float, altura: float, comprimento: float) -> ArrayMesh:
	var w := largura * 0.5
	var l := comprimento * 0.5
	var a := Vector3(-w, 0, l)
	var b := Vector3(w, 0, l)
	var c := Vector3(-w, 0, -l)
	var d := Vector3(w, 0, -l)
	var e := Vector3(-w, altura, -l)
	var f := Vector3(w, altura, -l)
	var meio := Vector3(0, altura * 0.3, -l * 0.3)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in [[a, b, f], [a, f, e], [c, d, f], [c, f, e], [a, c, e], [b, d, f], [a, b, d], [a, d, c]]:
		tri(st, t[0], t[1], t[2], meio)
	return st.commit()

static func corpo(pai: Node, forma: Shape3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation = rot
	var cs := CollisionShape3D.new()
	cs.shape = forma
	sb.add_child(cs)
	pai.add_child(sb)
	return sb

static func forma_caixa(tam: Vector3) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = tam
	return s

static func forma_cilindro(raio: float, altura: float) -> CylinderShape3D:
	var s := CylinderShape3D.new()
	s.radius = raio
	s.height = altura
	return s
