## Gerador procedural de malhas 3D low-poly estilizadas (sem assets externos).
extends RefCounted

static var _cache := {}

static func _registrar(chave: String, mesh: ArrayMesh) -> ArrayMesh:
	_cache[chave] = mesh
	return mesh

## Icosaedro subdividido (sub=1 -> 80 faces low-poly, sub=2 -> 320 faces).
static func icosaedro(sub := 1) -> ArrayMesh:
	var chave := "ico_%d" % sub
	if _cache.has(chave):
		return _cache[chave]
	var t := (1.0 + sqrt(5.0)) * 0.5
	var verts: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	for i in verts.size():
		verts[i] = verts[i].normalized()
	var faces: Array[Vector3i] = [
		Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
		Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
		Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
		Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
	]
	for _s in sub:
		var meios := {}
		var novas: Array[Vector3i] = []
		for f in faces:
			var a := _meio(verts, meios, f.x, f.y)
			var b := _meio(verts, meios, f.y, f.z)
			var c := _meio(verts, meios, f.z, f.x)
			novas.append(Vector3i(f.x, a, c))
			novas.append(Vector3i(f.y, b, a))
			novas.append(Vector3i(f.z, c, b))
			novas.append(Vector3i(a, b, c))
		faces = novas
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	for f in faces:
		var p0 := verts[f.x]
		var p1 := verts[f.y]
		var p2 := verts[f.z]
		for p in [p0, p2, p1]:
			v.append(p)
			n.append(p.normalized())
			uv.append(Vector2(atan2(p.z, p.x) / TAU + 0.5, asin(clampf(p.y, -1.0, 1.0)) / PI + 0.5))
	return _registrar(chave, _montar_mesh(v, n, uv))

static func _meio(verts: Array[Vector3], meios: Dictionary, i0: int, i1: int) -> int:
	var k := "%d_%d" % [mini(i0, i1), maxi(i0, i1)]
	if meios.has(k):
		return meios[k]
	var idx := verts.size()
	verts.append(((verts[i0] + verts[i1]) * 0.5).normalized())
	meios[k] = idx
	return idx

## Hemisferio facetado para domo de onda de choque.
static func domo(lados := 16, aneis := 6) -> ArrayMesh:
	var chave := "domo_%d_%d" % [lados, aneis]
	if _cache.has(chave):
		return _cache[chave]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	for a in aneis:
		var th0 := (float(a) / aneis) * (PI * 0.5)
		var th1 := (float(a + 1) / aneis) * (PI * 0.5)
		for i in lados:
			var ph0 := (float(i) / lados) * TAU
			var ph1 := (float(i + 1) / lados) * TAU
			var p00 := _esf(th0, ph0)
			var p10 := _esf(th0, ph1)
			var p01 := _esf(th1, ph0)
			var p11 := _esf(th1, ph1)
			var u0 := float(i) / lados
			var u1 := float(i + 1) / lados
			var v0 := float(a) / aneis
			var v1 := float(a + 1) / aneis
			_tri(v, n, uv, p00, p01, p11, Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1))
			_tri(v, n, uv, p00, p11, p10, Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0))
	return _registrar(chave, _montar_mesh(v, n, uv))

static func _esf(th: float, ph: float) -> Vector3:
	return Vector3(cos(th) * cos(ph), sin(th), cos(th) * sin(ph))

## Quad horizontal no plano XZ (lado 1.0, UV 0..1).
static func plano_xz(tamanho := 1.0) -> ArrayMesh:
	var chave := "pxz_%.2f" % tamanho
	if _cache.has(chave):
		return _cache[chave]
	var h := tamanho * 0.5
	var v := PackedVector3Array([
		Vector3(-h, 0, -h), Vector3(h, 0, -h), Vector3(h, 0, h),
		Vector3(-h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, h),
	])
	var n := PackedVector3Array()
	for _i in 6:
		n.append(Vector3.UP)
	var uv := PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1),
		Vector2(0, 0), Vector2(1, 1), Vector2(0, 1),
	])
	return _registrar(chave, _montar_mesh(v, n, uv))

## Quad vertical XY para faiscas/lascas esticadas.
static func quad_xy() -> ArrayMesh:
	if _cache.has("qxy"):
		return _cache["qxy"]
	var v := PackedVector3Array([
		Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0.5, 0.5, 0),
		Vector3(-0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0),
	])
	var n := PackedVector3Array()
	for _i in 6:
		n.append(Vector3.BACK)
	var uv := PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1),
		Vector2(0, 0), Vector2(1, 1), Vector2(0, 1),
	])
	return _registrar("qxy", _montar_mesh(v, n, uv))

## Tres planos cruzados em estrela 3D para o clarao volumetrico.
static func estrela_3d() -> ArrayMesh:
	if _cache.has("est3d"):
		return _cache["est3d"]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var bases := [
		Basis.IDENTITY,
		Basis(Vector3.UP, PI / 3.0) * Basis(Vector3.RIGHT, 0.42),
		Basis(Vector3.UP, -PI / 3.0) * Basis(Vector3.FORWARD, 0.48),
	]
	for b: Basis in bases:
		var pts := [
			b * Vector3(-0.5, -0.5, 0), b * Vector3(0.5, -0.5, 0),
			b * Vector3(0.5, 0.5, 0), b * Vector3(-0.5, 0.5, 0),
		]
		var nb: Vector3 = (b * Vector3.BACK).normalized()
		for idx in [0, 1, 2, 0, 2, 3]:
			v.append(pts[idx])
			n.append(nb)
		uv.append_array(PackedVector2Array([
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1),
			Vector2(0, 0), Vector2(1, 1), Vector2(0, 1),
		]))
	return _registrar("est3d", _montar_mesh(v, n, uv))

## Chapa metalica angular chanfrada low-poly para destrocos do carro.
static func chapa_destroco() -> ArrayMesh:
	if _cache.has("chapa"):
		return _cache["chapa"]
	var bm := BoxMesh.new()
	bm.size = Vector3(0.65, 0.08, 0.48)
	var arr := bm.get_mesh_arrays()
	var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in pts.size():
		var p := pts[i]
		# Torce levemente as pontas para parecer lataria arrancada
		if p.x > 0.0 and p.z > 0.0:
			p.y += 0.09
			p.x *= 0.82
		elif p.x < 0.0 and p.z < 0.0:
			p.y -= 0.06
			p.z *= 0.78
		pts[i] = p
	arr[Mesh.ARRAY_VERTEX] = pts
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _registrar("chapa", m)

## Roda low-poly estilizada (cilindro 10 lados no eixo X).
static func roda_lowpoly() -> ArrayMesh:
	if _cache.has("roda"):
		return _cache["roda"]
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42
	cm.bottom_radius = 0.42
	cm.height = 0.32
	cm.radial_segments = 10
	cm.rings = 1
	var arr := cm.get_mesh_arrays()
	var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var rot := Basis(Vector3.FORWARD, PI * 0.5)
	for i in pts.size():
		pts[i] = rot * pts[i]
		nrm[i] = (rot * nrm[i]).normalized()
	arr[Mesh.ARRAY_VERTEX] = pts
	arr[Mesh.ARRAY_NORMAL] = nrm
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _registrar("roda", m)

## Monta um carro low-poly stylized AAA completo + versao carcaca chamuscada.
static func criar_carro_stylized(cor_pintura := Color("e63e2e")) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "CarroLowPoly"

	var inteiro := Node3D.new()
	inteiro.name = "Inteiro"
	raiz.add_child(inteiro)

	var mat_corpo := _mat_estilizado(cor_pintura, 0.38, 0.15)
	var mat_faixa := _mat_estilizado(Color("f5d259"), 0.42, 0.05)
	var mat_vidro := _mat_estilizado(Color("1c2838"), 0.18, 0.25)
	var mat_metal := _mat_estilizado(Color("3b404c"), 0.45, 0.55)
	var mat_pneu := _mat_estilizado(Color("1b1c20"), 0.85, 0.0)
	var mat_aro := _mat_estilizado(Color("d6dbe2"), 0.30, 0.65)
	var mat_farol := _mat_estilizado(Color("fff0b8"), 0.20, 0.0, Color("ffdd88"), 1.6)
	var mat_lanterna := _mat_estilizado(Color("ff2b2b"), 0.25, 0.0, Color("ff2020"), 1.3)

	# Chassi principal (4.3m x 1.9m)
	_caixa(inteiro, "Chassi", Vector3(1.88, 0.58, 4.25), Vector3(0, 0.62, 0), Vector3.ZERO, mat_corpo)
	_caixa(inteiro, "Capo", Vector3(1.74, 0.24, 1.55), Vector3(0, 0.94, -1.18), Vector3(5.0, 0, 0), mat_corpo)
	_caixa(inteiro, "FaixaCapo", Vector3(0.42, 0.04, 4.18), Vector3(0, 0.94, 0.0), Vector3.ZERO, mat_faixa)
	_caixa(inteiro, "Cabine", Vector3(1.56, 0.62, 1.85), Vector3(0, 1.20, 0.28), Vector3.ZERO, mat_corpo)
	_caixa(inteiro, "ParaBrisa", Vector3(1.48, 0.48, 0.72), Vector3(0, 1.18, -0.42), Vector3(-28.0, 0, 0), mat_vidro)
	_caixa(inteiro, "VidroLat", Vector3(1.60, 0.40, 1.28), Vector3(0, 1.20, 0.34), Vector3.ZERO, mat_vidro)
	_caixa(inteiro, "ParachoqueF", Vector3(1.96, 0.26, 0.30), Vector3(0, 0.42, -2.18), Vector3.ZERO, mat_metal)
	_caixa(inteiro, "ParachoqueT", Vector3(1.96, 0.26, 0.26), Vector3(0, 0.44, 2.16), Vector3.ZERO, mat_metal)
	_caixa(inteiro, "Aerofolio", Vector3(1.72, 0.09, 0.36), Vector3(0, 1.24, 1.92), Vector3(12.0, 0, 0), mat_metal)
	_caixa(inteiro, "SuporteE", Vector3(0.08, 0.34, 0.20), Vector3(-0.62, 1.06, 1.90), Vector3.ZERO, mat_metal)
	_caixa(inteiro, "SuporteD", Vector3(0.08, 0.34, 0.20), Vector3(0.62, 1.06, 1.90), Vector3.ZERO, mat_metal)
	_caixa(inteiro, "FarolE", Vector3(0.36, 0.16, 0.08), Vector3(-0.64, 0.68, -2.14), Vector3.ZERO, mat_farol)
	_caixa(inteiro, "FarolD", Vector3(0.36, 0.16, 0.08), Vector3(0.64, 0.68, -2.14), Vector3.ZERO, mat_farol)
	_caixa(inteiro, "LanternaE", Vector3(0.42, 0.16, 0.08), Vector3(-0.62, 0.70, 2.14), Vector3.ZERO, mat_lanterna)
	_caixa(inteiro, "LanternaD", Vector3(0.42, 0.16, 0.08), Vector3(0.62, 0.70, 2.14), Vector3.ZERO, mat_lanterna)

	var pos_rodas := [
		Vector3(-0.96, 0.42, -1.32), Vector3(0.96, 0.42, -1.32),
		Vector3(-0.96, 0.42, 1.32), Vector3(0.96, 0.42, 1.32),
	]
	for idx in pos_rodas.size():
		var r := MeshInstance3D.new()
		r.name = "Roda_%d" % idx
		r.mesh = roda_lowpoly()
		r.material_override = mat_pneu
		r.position = pos_rodas[idx]
		inteiro.add_child(r)
		var aro := MeshInstance3D.new()
		aro.name = "Aro_%d" % idx
		aro.mesh = roda_lowpoly()
		aro.scale = Vector3(1.06, 0.56, 0.56)
		aro.material_override = mat_aro
		r.add_child(aro)

	# Versao carcaca chamuscada/deformada (aparece no pico da explosao no modo Destruicao Total)
	var carcaca := Node3D.new()
	carcaca.name = "Carcaca"
	carcaca.visible = false
	raiz.add_child(carcaca)

	var mat_carvao := _mat_estilizado(Color("191618"), 0.92, 0.10)
	var mat_ferrugem := _mat_estilizado(Color("2e201b"), 0.88, 0.25)
	var mat_brasa := _mat_estilizado(Color("3a1206"), 0.8, 0.0, Color("ff520a"), 0.9)
	_caixa(carcaca, "ChassiQueimado", Vector3(1.86, 0.48, 4.10), Vector3(0, 0.30, 0), Vector3(2.5, 0, -4.0), mat_carvao)
	_caixa(carcaca, "CabineAmassada", Vector3(1.50, 0.44, 1.70), Vector3(0.05, 0.72, 0.34), Vector3(-6.0, 4.0, 8.0), mat_ferrugem)
	_caixa(carcaca, "MotorBrasa", Vector3(1.05, 0.30, 0.92), Vector3(-0.04, 0.52, -1.12), Vector3(9.0, -5.0, 3.0), mat_brasa)
	_caixa(carcaca, "EixoF", Vector3(1.88, 0.12, 0.14), Vector3(0, 0.18, -1.32), Vector3(0, 0, -3.0), mat_carvao)
	_caixa(carcaca, "EixoT", Vector3(1.88, 0.12, 0.14), Vector3(0, 0.18, 1.32), Vector3(0, 0, 2.0), mat_carvao)

	return raiz

static func _caixa(pai: Node3D, nome: String, tam: Vector3, pos: Vector3, rot_deg: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nome
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	pai.add_child(mi)

static func _mat_estilizado(cor: Color, rug: float, met: float, emi := Color.BLACK, emi_f := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.roughness = rug
	m.metallic = met
	if emi_f > 0.0:
		m.emission_enabled = true
		m.emission = emi
		m.emission_energy_multiplier = emi_f
	return m

static func _tri(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, p0: Vector3, p1: Vector3, p2: Vector3, u0: Vector2, u1: Vector2, u2: Vector2) -> void:
	var fn := (p2 - p0).cross(p1 - p0).normalized()
	v.append(p0); v.append(p1); v.append(p2)
	n.append(fn); n.append(fn); n.append(fn)
	uv.append(u0); uv.append(u1); uv.append(u2)

static func _montar_mesh(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
