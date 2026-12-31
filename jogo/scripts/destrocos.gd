## Pecas do carro voando quando ele explode: caem, quicam e somem em 2 s depois de tocar o chao.
extends Node3D

const GRAVIDADE := 22.0
const SUMICO := 2.0
const MAX_PECAS_MOVEL := 14

static var _cacos := {} # malha grande -> pedacos (calculados uma vez)

var _pecas: Array = [] # {no, vel, giro, raio, mats, resta}

## Copia as pecas visiveis do carro (antes de escondelo) e lanca cada uma.
func soltar(visual: Node3D) -> void:
	var centro := visual.global_position + Vector3(0, 1.0, 0)
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.visible or mi.mesh == null or mi.transparency > 0.0 or mi.mesh is PrimitiveMesh:
			continue
		var malhas: Array = _partir(mi.mesh) if mi.mesh.get_aabb().size.length() > 1.8 else [mi.mesh]
		for malha in malhas:
			_lancar(malha, mi, centro)
	# elos soltos da esteira do tanque (pula no mobile para poupar draw calls)
	if not preload("res://scripts/mobile.gd").ativo():
		for n in visual.find_children("*", "MultiMeshInstance3D", true, false):
			var mmi := n as MultiMeshInstance3D
			for i in range(0, mmi.multimesh.instance_count, 5):
				var elo := MeshInstance3D.new()
				elo.mesh = mmi.multimesh.mesh
				elo.material_override = mmi.material_override
				mmi.add_child(elo)
				elo.transform = mmi.multimesh.get_instance_transform(i)
				_lancar(elo.mesh, elo, centro)
				elo.queue_free()

func _lancar(malha: Mesh, origem: MeshInstance3D, centro: Vector3) -> void:
	if preload("res://scripts/mobile.gd").ativo() and _pecas.size() >= MAX_PECAS_MOVEL:
		var antiga: Dictionary = _pecas.pop_front()
		if is_instance_valid(antiga.no):
			antiga.no.queue_free()
	var caixa := malha.get_aabb()
	var meio := caixa.get_center()
	var no := Node3D.new()
	add_child(no)
	no.global_position = origem.global_transform * meio
	var peca := MeshInstance3D.new()
	peca.mesh = malha
	peca.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	peca.transform = Transform3D(origem.global_basis, -(origem.global_basis * meio))
	no.add_child(peca)
	var mats: Array[BaseMaterial3D] = []
	for s in malha.get_surface_count():
		var m: Material = origem.material_override if origem.material_override else origem.get_active_material(mini(s, origem.mesh.get_surface_count() - 1))
		if malha != origem.mesh:
			m = malha.surface_get_material(s)
		if m is BaseMaterial3D:
			var copia: BaseMaterial3D = m.duplicate()
			copia.cull_mode = BaseMaterial3D.CULL_DISABLED # pedaco partido mostra o avesso
			peca.set_surface_override_material(s, copia)
			mats.append(copia)
	var fora := (no.global_position - centro).normalized()
	var vel := fora * randf_range(5.0, 11.0) + Vector3(randf_range(-4, 4), randf_range(6.0, 13.0), randf_range(-4, 4))
	_pecas.append({"no": no, "vel": vel, "giro": Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9)),
		"raio": clampf(minf(caixa.size.x, minf(caixa.size.y, caixa.size.z)) * 0.5, 0.12, 0.7), "mats": mats, "resta": -1.0, "idade": 0.0})

## Divide uma malha grande em ate 8 blocos (os cantos do carro).
static func _partir(malha: Mesh) -> Array:
	if _cacos.has(malha):
		return _cacos[malha]
	var meio := malha.get_aabb().get_center()
	var blocos := {} # octante -> {superficie -> SurfaceTool}
	for s in malha.get_surface_count():
		var dados := malha.surface_get_arrays(s)
		var v: PackedVector3Array = dados[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = dados[Mesh.ARRAY_NORMAL]
		var ind: PackedInt32Array = dados[Mesh.ARRAY_INDEX]
		for i in range(0, ind.size(), 3):
			var c := (v[ind[i]] + v[ind[i + 1]] + v[ind[i + 2]]) / 3.0 - meio
			var oct := int(c.x > 0.0) + 2 * int(c.y > 0.0) + 4 * int(c.z > 0.0)
			if not blocos.has(oct):
				blocos[oct] = {}
			if not blocos[oct].has(s):
				var novo := SurfaceTool.new()
				novo.begin(Mesh.PRIMITIVE_TRIANGLES)
				blocos[oct][s] = novo
			var st: SurfaceTool = blocos[oct][s]
			for k in 3:
				st.set_normal(nn[ind[i + k]])
				st.add_vertex(v[ind[i + k]])
	var lista := []
	for oct in blocos:
		var m := ArrayMesh.new()
		for s in blocos[oct]:
			(blocos[oct][s] as SurfaceTool).commit(m)
			m.surface_set_material(m.get_surface_count() - 1, malha.surface_get_material(s))
		lista.append(m)
	_cacos[malha] = lista
	return lista

func _physics_process(delta: float) -> void:
	var espaco := get_world_3d().direct_space_state
	for i in range(_pecas.size() - 1, -1, -1):
		var p: Dictionary = _pecas[i]
		var no: Node3D = p.no
		p.idade += delta
		if p.vel != Vector3.ZERO:
			p.vel.y -= GRAVIDADE * delta
			var de := no.global_position
			var ate: Vector3 = de + p.vel * delta
			var consulta := PhysicsRayQueryParameters3D.create(de, ate + (ate - de).normalized() * p.raio)
			var bate := espaco.intersect_ray(consulta)
			if bate and bate.collider is StaticBody3D:
				var normal: Vector3 = bate.normal
				no.global_position = bate.position + normal * p.raio
				p.vel = p.vel.bounce(normal) * 0.35
				p.giro *= 0.5
				if normal.y > 0.5:
					if p.resta < 0.0:
						p.resta = SUMICO # tocou o chao: comeca a sumir
					if p.vel.length() < 2.0:
						p.vel = Vector3.ZERO
			else:
				no.global_position = ate
			var g: Vector3 = p.giro * delta
			no.rotate_x(g.x)
			no.rotate_y(g.y)
			no.rotate_z(g.z)
		if p.idade > 6.0 and p.resta < 0.0:
			p.resta = SUMICO
		if p.resta >= 0.0:
			p.resta -= delta
			var a := clampf(p.resta / SUMICO, 0.0, 1.0)
			for m in p.mats:
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.albedo_color.a = a
			if p.resta <= 0.0:
				no.queue_free()
				_pecas.remove_at(i)

func vivas() -> int:
	return _pecas.size()
