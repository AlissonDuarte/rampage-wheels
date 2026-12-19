## Circulos do chao (ElementalMagicFX) e esferas de poder (BattleFX), de Binbun3D, licenca CC0.
extends RefCounted

const AREA := preload("res://assets/BinbunVFX_Vol2/ElementalMagicFX/effects/area/vfx_fire_area_01.tscn")
const ESCUDO := preload("res://assets/BinbunVFX_Vol2/BattleFX/effects/shield/vfx_blank_shield_01.tscn")

static var _materiais := {} # [material do pacote, cor] -> copia tingida
static var _malhas := {}

## Circulo estilizado no chao. "raio" e o raio visivel em metros.
static func circulo(pai: Node, pos: Vector3, raio: float, cor: Color) -> Node3D:
	var no: Node3D = AREA.instantiate()
	no.position = pos + Vector3(0, 0.12, 0)
	var s := raio / 1.5
	no.scale = Vector3(s, s * 0.4, s) # parede de energia baixa para nao esconder o carro
	pai.add_child(no)
	_preparar(no, cor, 1.15)
	var particulas: GPUParticles3D = no.get_node("Particles")
	particulas.amount = 24 if preload("res://scripts/mobile.gd").ativo() else 40
	particulas.visibility_range_end = 130.0
	if preload("res://scripts/mobile.gd").ativo():
		particulas.add_to_group("particulas_decorativas")
		# O grupo e adicionado depois de entrar na arvore: registra explicitamente.
		var q := pai.get_tree().root.get_node_or_null("QualidadeMobile")
		if q:
			q._particula(particulas)
	return no

## Esfera de poder flutuante, centrada em (0,0,0) do no "pai".
static func esfera(pai: Node, raio: float, cor: Color) -> Node3D:
	var no: Node3D = ESCUDO.instantiate()
	var s := raio * 0.6
	no.scale = Vector3.ONE * s
	no.position = Vector3(0, -0.6 * s, 0)
	pai.add_child(no)
	_preparar(no, cor, 1.15)
	# o pacote usa esferas de 64 lados; com 25 esferas no mapa, poucas faces bastam
	no.get_node("Surface").mesh = _esfera(2.0, 4.0, 24, 12)
	no.get_node("Orbit").mesh = _esfera(2.1, 8.0, 24, 12)
	var lascas: GPUParticles3D = no.get_node("Shards")
	lascas.draw_pass_1 = _esfera(0.2, 0.8, 6, 3)
	lascas.amount = 6 if preload("res://scripts/mobile.gd").ativo() else 12
	lascas.visibility_range_end = 90.0
	if preload("res://scripts/mobile.gd").ativo():
		lascas.add_to_group("particulas_decorativas")
		var q := pai.get_tree().root.get_node_or_null("QualidadeMobile")
		if q:
			q._particula(lascas)
	return no

static func _preparar(no: Node3D, cor: Color, brilho: float) -> void:
	for filho in no.get_children():
		var g := filho as GeometryInstance3D
		if g == null or g.material_override == null:
			continue
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var chave := [g.material_override, cor]
		if not _materiais.has(chave):
			var m: ShaderMaterial = g.material_override.duplicate()
			m.set_shader_parameter("primary_color", cor.lightened(0.2))
			m.set_shader_parameter("secondary_color", cor)
			m.set_shader_parameter("tertiary_color", cor.darkened(0.45))
			m.set_shader_parameter("emission", brilho)
			# a animacao de abertura mexe no material original; a copia ja nasce aberta
			m.set_shader_parameter("grow_amount", 1.0)
			_materiais[chave] = m
		g.material_override = _materiais[chave]

static func _esfera(raio: float, altura: float, lados: int, aneis: int) -> SphereMesh:
	var chave := [raio, altura, lados, aneis]
	if not _malhas.has(chave):
		var m := SphereMesh.new()
		m.radius = raio
		m.height = altura
		m.radial_segments = lados
		m.rings = aneis
		_malhas[chave] = m
	return _malhas[chave]
