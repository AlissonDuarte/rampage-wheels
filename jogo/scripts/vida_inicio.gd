## Vida leve da tela inicial: o palco respira, poeira e brasas flutuam e o JOGAR pulsa. Segue a preferencia ANIMACAO do
## perfil: desligada, a tela fica igual a arte parada. Sem shader nem tween: um _process curto e poucas particulas.
extends Control

const Perfil := preload("res://scripts/perfil.gd")
const Mobile := preload("res://scripts/mobile.gd")
const BRILHO := preload("res://menu/fim/brilho.png")
const RESPIRO := 9.0 # segundos de uma respiracao do palco
const ZOOM := 0.022
const PULSO := 2.2 # segundos de um pulso do JOGAR
const FOCO := Vector2(0.5, 0.72) # o palco cresce a partir da plataforma

static var fase := 0.0 # continua de onde estava quando a tela e remontada

var palco: Control # fundo e carro juntos (vitrine.gd)
var jogar: Control # pecas do botao, dentro do grupo que responde ao toque
var brilho: CanvasItem # halo verde em volta do botao
var _particulas: Array[CPUParticles2D] = []

func _ready() -> void:
	name = "VidaInicio"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_poeira()
	_brasas()
	aplicar()

func _exit_tree() -> void:
	if is_instance_valid(palco):
		palco.scale = Vector2.ONE

## Liga ou desliga na hora, conforme a preferencia.
func aplicar() -> void:
	set_process(Perfil.animacao)
	for p in _particulas:
		p.visible = Perfil.animacao
		p.emitting = Perfil.animacao
	brilho.visible = Perfil.animacao
	if Perfil.animacao:
		_por()
	else:
		palco.scale = Vector2.ONE
		jogar.scale = Vector2.ONE

func _process(dt: float) -> void:
	fase = fmod(fase + minf(dt, 0.1), RESPIRO * PULSO * 10.0) # multiplo dos dois ciclos
	_por()

func _por() -> void:
	palco.pivot_offset = palco.size * FOCO
	palco.scale = Vector2.ONE * (1.0 + ZOOM * _onda(RESPIRO))
	var k := _onda(PULSO)
	jogar.scale = Vector2.ONE * (1.0 + 0.016 * k)
	brilho.modulate.a = 0.15 + 0.85 * k

func _onda(ciclo: float) -> float:
	return 0.5 - 0.5 * cos(fase * TAU / ciclo)

func _nova(nome: String, quantas: int, vida: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = nome
	p.texture = BRILHO
	p.amount = maxi(4, quantas / 2) if Mobile.ativo() else quantas
	p.lifetime = vida
	p.preprocess = vida # ja comeca espalhada
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emitting = false
	add_child(p)
	_particulas.append(p)
	return p

func _some(cor: Color) -> Gradient: # aparece e some devagar
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	g.colors = PackedColorArray([Color(cor, 0), cor, cor, Color(cor, 0)])
	return g

## Nuvens baixas de poeira que o vento leva pelo chao.
func _poeira() -> void:
	var p := _nova("Poeira", 12, 9.0)
	p.position = size * Vector2(0.42, 0.72)
	p.emission_rect_extents = size * Vector2(0.55, 0.13)
	p.direction = Vector2(1, -0.12)
	p.spread = 12.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 14.0
	p.initial_velocity_max = 34.0
	p.scale_amount_min = 1.8
	p.scale_amount_max = 4.0
	p.color_ramp = _some(Color(0.93, 0.74, 0.52, 0.3))

## Brasas pequenas subindo.
func _brasas() -> void:
	var p := _nova("Brasas", 22, 6.0)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = m
	p.position = size * Vector2(0.5, 0.82)
	p.emission_rect_extents = size * Vector2(0.5, 0.2)
	p.direction = Vector2(0.25, -1)
	p.spread = 22.0
	p.gravity = Vector2(5, -7)
	p.initial_velocity_min = 18.0
	p.initial_velocity_max = 48.0
	p.scale_amount_min = 0.13
	p.scale_amount_max = 0.34
	p.color_ramp = _some(Color(1.0, 0.66, 0.28, 1.0))
