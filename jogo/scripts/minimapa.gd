## Minimapa no canto de cima, a direita, com o norte para cima. Mostra sempre onde voce esta; os outros
## carros so aparecem (para todos) enquanto tem mais de 80% de vida. Voce tambem fica exposto nesse caso,
## e um anel vermelho em volta da sua seta avisa.
## Na arena com andares (Neo Shangai) mostra so os arredores: o seu andar forte, os outros apagados, as rampas sempre
## visiveis, e uma seta para cima ou para baixo em quem esta em outro andar.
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
var _alcance := 0.0 # m em volta do carro; 0 = o mapa inteiro
var _andares: Array[ImageTexture] = [] # um por andar e, no fim, as rampas
var _andar := 0
var _disco := PackedVector2Array()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -TAM - MARGEM
	offset_right = -MARGEM
	offset_top = MARGEM
	offset_bottom = MARGEM + TAM
	_raio = carro.arena.raio()
	_alcance = carro.arena.alcance_mapa()
	if _alcance <= 0.0:
		_mapa = ImageTexture.create_from_image(carro.arena.imagem_mapa())
		return
	for img in carro.arena.imagens_mapa():
		_andares.append(ImageTexture.create_from_image(img))
	for k in 48:
		_disco.append(Vector2.from_angle(TAU * k / 48.0) * 0.5)

func exposto(vida: float, vida_max: float) -> bool:
	return vida > vida_max * EXPOSTO_ACIMA

## Os outros carros que todos podem ver agora.
func visiveis() -> Array:
	return combate.inimigos.filter(func(a): return not a.morto and exposto(a.vida, a.vida_max) and not Poderes.oculto_para(a, carro.centro()))

## Posicao no mundo -> ponto dentro do minimapa.
func no_mapa(p: Vector3) -> Vector2:
	var q := Vector2(p.x, p.z) / _raio
	if _alcance > 0.0:
		q = (Vector2(p.x, p.z) - _centro()) / _alcance
	return (q.limit_length(1.0) * 0.5 + Vector2(0.5, 0.5)) * size

func _centro() -> Vector2:
	return Vector2(carro.global_position.x, carro.global_position.z)

## O andar do carro, com 1 m de folga na troca para nao piscar no meio da rampa.
func _atualizar_andar() -> void:
	var y := carro.global_position.y
	var novo: int = carro.arena.nivel_de(y)
	if novo != _andar and carro.arena.nivel_de(y + (1.0 if novo < _andar else -1.0)) == novo:
		_andar = novo

## 0 = no meu andar, 1 = acima, -1 = abaixo.
func andar_relativo(p: Vector3) -> int:
	return signi(carro.arena.nivel_de(p.y) - _andar) if _alcance > 0.0 else 0

func _desenhar_andares() -> void:
	_atualizar_andar()
	var pontos := PackedVector2Array()
	var uv := PackedVector2Array()
	var meio := _centro() / (_raio * 2.0) + Vector2(0.5, 0.5)
	for d in _disco:
		pontos.append((d + Vector2(0.5, 0.5)) * size)
		uv.append(meio + d * _alcance / _raio)
	for i in _andares.size():
		var forca := 0.95 if i == _andar or i == _andares.size() - 1 else 0.35
		draw_colored_polygon(pontos, Color(1, 1, 1, forca), uv, _andares[i])
	var esf: Node = combate.get_parent().get("esferas_poder") if combate else null
	if esf:
		for o in esf.esferas:
			if o.ativa and _centro().distance_to(Vector2(o.base.x, o.base.z)) < _alcance * 0.96:
				var ouro: bool = o.categoria == Poderes.DOURADO
				var cor: Color = o.cor
				cor.a = 1.0 if ouro or andar_relativo(o.base) == 0 else 0.35
				draw_circle(no_mapa(o.base), 3.6 if ouro else 2.4, cor)

## Rival a vista: ponto no mesmo andar, triangulo apontando para cima ou para baixo nos outros.
func _desenhar_rival(onde: Vector2, rel: int) -> void:
	if rel == 0:
		draw_circle(onde, 6.0, Color.WHITE)
		draw_circle(onde, 4.5, COR_EXPOSTO)
		return
	for t in [[8.5, Color.WHITE], [5.8, COR_EXPOSTO]]:
		var r: float = t[0]
		draw_colored_polygon(PackedVector2Array([onde + Vector2(0, -r * rel), onde + Vector2(r, r * 0.75 * rel), onde + Vector2(-r, r * 0.75 * rel)]), t[1])

func _process(delta: float) -> void:
	if preload("res://scripts/mobile.gd").ativo():
		_redesenho -= delta
		if _redesenho > 0.0:
			return
		_redesenho = 0.1 # 10 Hz; so a imagem, regras de exposicao continuam imediatas.
	queue_redraw()

func _draw() -> void:
	draw_circle(size * 0.5, size.x * 0.5 + 3.0, Color(0.07, 0.08, 0.12, 0.6))
	if _alcance > 0.0:
		_desenhar_andares()
	else:
		draw_texture_rect(_mapa, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 0.92))
	for a in visiveis():
		_desenhar_rival(no_mapa(a.global_position), andar_relativo(a.global_position))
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
