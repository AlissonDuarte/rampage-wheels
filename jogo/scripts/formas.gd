## Ferramentas de modelagem: malhas facetadas, materiais, cache de GLBs/Trim Sheets e corpos com colisao.
class_name Formas
extends RefCounted

static var _materiais := {}
static var _malhas_glb := {}
static var _cenas_glb := {}

static func mat(cor: Color, rugosidade := 0.85, brilho := 0.0, textura := "piso") -> StandardMaterial3D:
	var movel := preload("res://scripts/mobile.gd").ativo()
	var chave := "%s|%.2f|%.2f|%s|%d" % [cor.to_html(), rugosidade, brilho, textura, 1 if movel else 0]
	if not _materiais.has(chave):
		var m := StandardMaterial3D.new()
		m.albedo_color = cor
		m.roughness = rugosidade
		m.metallic_specular = 0.20
		if brilho > 0.0:
			m.emission_enabled = true
			m.emission = cor
			m.emission_energy_multiplier = brilho
		elif cor.a >= 1.0 and not movel:
			# grao e relevo por cima da cor lisa, projetados no mundo (somente PC; no celular poupa 6 taps triplanares)
			m.albedo_texture = load("res://texturas/%s.jpg" % ("casca_grao" if textura == "casca" else "grao"))
			m.normal_enabled = true
			m.normal_texture = load("res://texturas/%s_normal.jpg" % textura)
			m.normal_scale = 0.32
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * (0.6 if textura == "casca" else 0.22)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if cor.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materiais[chave] = m
	return _materiais[chave]

## Trim Sheet compartilhado para Vila (adobe, telha, madeira, pedra, janelas e portas).
static func mat_trim_vila(cor := Color.WHITE) -> StandardMaterial3D:
	var chave := "trim_vila|%s" % cor.to_html()
	if not _materiais.has(chave):
		var m := StandardMaterial3D.new()
		m.albedo_color = cor
		m.albedo_texture = load("res://texturas/deserto/trim_vila.jpg")
		m.normal_enabled = true
		m.normal_texture = load("res://texturas/deserto/trim_vila_n.jpg")
		m.normal_scale = 0.45
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = false
		m.roughness = 0.86
		m.metallic = 0.0
		m.metallic_specular = 0.18
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_materiais[chave] = m
	return _materiais[chave]

## Trim Sheet compartilhado para Patio, Ferro-Velho, Ponte e Tuneis (chapa, concreto, aco, ferrugem).
static func mat_trim_ind(cor := Color.WHITE, rugosidade := 0.80, especular := 0.22) -> StandardMaterial3D:
	var chave := "trim_ind|%s|%.2f|%.2f" % [cor.to_html(), rugosidade, especular]
	if not _materiais.has(chave):
		var m := StandardMaterial3D.new()
		m.albedo_color = cor
		m.albedo_texture = load("res://texturas/deserto/trim_industrial.jpg")
		m.normal_enabled = true
		m.normal_texture = load("res://texturas/deserto/trim_industrial_n.jpg")
		m.normal_scale = 0.45
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = false
		m.roughness = rugosidade
		m.metallic = 0.0
		m.metallic_specular = especular
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_materiais[chave] = m
	return _materiais[chave]

## Extrai todas as superficies de um GLB em uma ArrayMesh unica em cache (com tangentes garantidas).
static func malha_glb(caminho: String) -> ArrayMesh:
	if _malhas_glb.has(caminho):
		return _malhas_glb[caminho]
	var par := cena_glb(caminho)
	_malhas_glb[caminho] = par[0]
	return par[0]

## Extrai [ArrayMesh, Material] de um GLB (em cache), padronizando filtro de textura e acabamento fosco estilizado.
static func cena_glb(caminho: String, fosco := true, rugosidade := 0.85, especular := 0.18) -> Array:
	var chave := "%s|%d|%.2f|%.2f" % [caminho, 1 if fosco else 0, rugosidade, especular]
	if _cenas_glb.has(chave):
		return _cenas_glb[chave]
	var cena: Node = (load(caminho) as PackedScene).instantiate()
	var st := SurfaceTool.new()
	var mat_orig: Material = null
	var tem_uv := false
	for n in cena.find_children("*", "MeshInstance3D", true, false):
		var t: Transform3D = n.transform
		var p: Node = n.get_parent()
		while p != null and p != cena:
			if p is Node3D:
				t = p.transform * t
			p = p.get_parent()
		for s in n.mesh.get_surface_count():
			var arrays: Array = n.mesh.surface_get_arrays(s)
			if arrays[Mesh.ARRAY_TEX_UV] != null:
				tem_uv = true
			st.append_from(n.mesh, s, t)
			if mat_orig == null:
				mat_orig = n.mesh.surface_get_material(s)
	cena.free()
	if tem_uv:
		st.generate_tangents()
	var malha := st.commit()
	var mat_final: Material = null
	if mat_orig != null:
		mat_final = mat_orig.duplicate()
		if mat_final is StandardMaterial3D:
			var sm := mat_final as StandardMaterial3D
			sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			if fosco:
				sm.roughness = rugosidade
				sm.metallic = 0.0
				sm.metallic_specular = especular
	_cenas_glb[chave] = [malha, mat_final]
	return _cenas_glb[chave]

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
	# Tres silhuetas com estratos grandes: mesa, cornija e monolito inclinado.
	var niveis: Array = [[-0.35, 1.16], [0.04, 1.04], [0.33, 0.82], [0.59, 0.88], [0.76, 1.04], [0.97, 0.66]]
	if semente % 3 == 1:
		niveis = [[-0.35, 1.18], [0.06, 0.98], [0.34, 0.70], [0.61, 0.72], [0.78, 1.28], [0.91, 1.20]]
	elif semente % 3 == 2:
		niveis = [[-0.35, 1.25], [0.05, 1.08], [0.36, 0.99], [0.64, 0.71], [0.87, 0.56], [1.02, 0.42]]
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
	var alto := Vector3(0.16, 1.08, -0.08)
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
