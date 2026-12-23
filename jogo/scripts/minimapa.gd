## Minimapa no canto de cima, a direita, com o norte para cima. Mostra sempre onde voce esta; os outros
## carros so aparecem (para todos) enquanto tem mais de 80% de vida. Voce tambem fica exposto nesse caso,
## e um anel vermelho em volta da sua seta avisa.
extends Control

const Poderes := preload("res://scripts/poderes.gd")
const EXPOSTO_ACIMA := 0.8 # fracao da vida
const TAM := 190.0
const MARGEM := 16.0
const COR_VOCE := Color("2f7bff")
const COR_EXPOSTO := Color("ff3b30")

var carro: CharacterBody3D
var combate: Node3D
var _mapa: ImageTexture
var _raio := 1.0 # m do centro a borda do mapa
var _redesenho := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -TAM - MARGEM
	offset_right = -MARGEM
	offset_top = MARGEM
	offset_bottom = MARGEM + TAM
	_raio = carro.arena.raio()
	_mapa = ImageTexture.create_from_image(carro.arena.imagem_mapa())

func exposto(vida: float, vida_max: float) -> bool:
	return vida > vida_max * EXPOSTO_ACIMA

## Os outros carros que todos podem ver agora.
func visiveis() -> Array:
	return combate.inimigos.filter(func(a): return not a.morto and exposto(a.vida, a.vida_max) and not Poderes.oculto_para(a, carro.centro()))

## Posicao no mundo -> ponto dentro do minimapa.
func no_mapa(p: Vector3) -> Vector2:
	var q := Vector2(p.x, p.z) / _raio
	return (q.limit_length(1.0) * 0.5 + Vector2(0.5, 0.5)) * size

func _process(delta: float) -> void:
	if preload("res://scripts/mobile.gd").ativo():
		_redesenho -= delta
		if _redesenho > 0.0:
			return
		_redesenho = 0.1 # 10 Hz; so a imagem, regras de exposicao continuam imediatas.
	queue_redraw()

func _draw() -> void:
	draw_circle(size * 0.5, size.x * 0.5 + 3.0, Color(0.07, 0.08, 0.12, 0.6))
	draw_texture_rect(_mapa, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 0.92))
	for a in visiveis():
		var onde := no_mapa(a.global_position)
		draw_circle(onde, 6.0, Color.WHITE)
		draw_circle(onde, 4.5, COR_EXPOSTO)
	if carro.morto:
		return
	var eu := no_mapa(carro.global_position)
	if exposto(carro.vida, carro.MODELOS[carro.modelo].vida):
		draw_arc(eu, 13.0, 0, TAU, 32, COR_EXPOSTO, 2.5, true)
	var frente := -carro.global_transform.basis.z
	draw_set_transform(eu, atan2(frente.x, -frente.z))
	var seta := PackedVector2Array([Vector2(0, -11), Vector2(7, 8), Vector2(0, 4), Vector2(-7, 8)])
	draw_colored_polygon(seta, COR_VOCE)
	seta.append(seta[0])
	draw_polyline(seta, Color.WHITE, 1.6, true)
