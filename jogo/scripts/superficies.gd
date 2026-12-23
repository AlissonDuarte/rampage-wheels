## Em que material a bala bateu: &"areia", &"rocha", &"neve", &"asfalto", &"grama", &"metal",
## &"madeira", &"agua" ou &"lama". O certo e o corpo dizer: corpo.set_meta("superficie", &"madeira").
## Sem essa marca, deduz pela forma da colisao e pela regiao do mapa da arena 1.
extends RefCounted

static var _sabidos := {} # corpo -> material (so o que nao e terreno)
static var consulta := Callable() # arena que responde por conta propria pelo chao (vazio = arena 1)

static func de(bate: Dictionary, veiculo: bool) -> StringName:
	if veiculo:
		return &"metal"
	var corpo: Node3D = bate.collider
	if corpo.has_meta("superficie"):
		return corpo.get_meta("superficie")
	var id := corpo.get_instance_id()
	if not _sabidos.has(id):
		_sabidos[id] = _pela_forma(corpo)
	return _sabidos[id] if _sabidos[id] != &"terreno" else terreno(bate.position, bate.normal)

static func terreno(pos: Vector3, normal: Vector3) -> StringName:
	if consulta.is_valid():
		return consulta.call(pos, normal)
	var p := Vector2(pos.x, pos.z)
	if pos.y < -0.5 and not Tuneis.em(p):
		return &"agua"
	if normal.y < 0.75:
		return &"rocha"
	if pos.y < 1.5 and Relevo.estrada(p) < 0.0:
		return &"asfalto"
	var z := Relevo.zona(p.x, p.y)
	if z.g > 0.5:
		return &"lama"
	if z.r > 0.5:
		return &"neve"
	return &"grama" if z.b > 0.5 else &"areia"

static func _pela_forma(corpo: Node3D) -> StringName:
	var forma: Shape3D
	for filho in corpo.get_children():
		if filho is CollisionShape3D:
			forma = filho.shape
			break
	var pos := corpo.global_position
	var p := Vector2(pos.x, pos.z)
	var na_neve := p.distance_to(Relevo.NEVE) < 82.0
	if forma is ConcavePolygonShape3D:
		return &"terreno" if pos.is_zero_approx() else &"madeira" # rampas de salto
	if forma is CylinderShape3D:
		if na_neve and forma.radius >= 1.0:
			return &"neve" # boneco e montes
		return &"rocha" if is_equal_approx(forma.radius, 0.75) else &"madeira" # pilar da ponte; troncos
	if forma is BoxShape3D:
		if na_neve:
			return &"neve" # iglu
		if p.distance_to(Relevo.PATIO) < 64.0:
			return &"metal" # contentores
		if pos.y < -1.0 and maxf(forma.size.x, forma.size.y) < 2.0:
			return &"madeira" # caixotes do subterraneo
	return &"rocha" # pedras, predios, ponte e tunel
