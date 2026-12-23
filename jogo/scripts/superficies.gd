## Em que material a bala bateu ou o pneu pisa: &"areia", &"rocha", &"neve", &"asfalto", &"asfalto_molhado", &"grama",
## &"metal", &"madeira", &"agua" ou &"lama". O certo e o corpo dizer: corpo.set_meta("superficie", &"madeira").
## Sem essa marca quem responde e a arena ativa (arena_base.gd); sem arena nenhuma, o mapa da arena 1.
extends RefCounted

## O que arena.terreno_em devolve no asfalto molhado: a velocidade do asfalto, com um pouco menos de aderencia.
const PISO_MOLHADO := Vector2(1.15, 10.25)

## Ainda conta como molhado na faixa de troca para o seco (11,0), na beira de um teto.
static func molhado(piso: Vector2) -> bool:
	return is_equal_approx(piso.x, PISO_MOLHADO.x) and piso.y >= PISO_MOLHADO.y - 0.01 and piso.y < 10.65

static var arena: Node3D # a arena que esta na arvore (ela mesma se anota)
static var _sabidos := {} # corpo -> material (so o que nao e terreno)

static func de(bate: Dictionary, veiculo: bool) -> StringName:
	if veiculo:
		return &"metal"
	var corpo: Node3D = bate.collider
	if corpo.has_meta("superficie"):
		return corpo.get_meta("superficie")
	var id := corpo.get_instance_id()
	if not _sabidos.has(id):
		_sabidos[id] = arena.superficie_do_corpo(corpo) if arena else Relevo.superficie_do_corpo(corpo)
	return _sabidos[id] if _sabidos[id] != &"terreno" else terreno(bate.position, bate.normal)

static func terreno(pos: Vector3, normal: Vector3) -> StringName:
	return arena.superficie(pos, normal) if arena else Relevo.superficie(pos, normal)
