## Botao ANIMACAO ON/OFF do resultado da partida e das opcoes: mostra a preferencia guardada no perfil. O toque e de quem usa.
extends "res://scripts/pecas.gd"

const Perfil := preload("res://scripts/perfil.gd")
const FORTE := preload("res://fontes/RobotoCondensed-Bold.ttf")
const CIANO_LIGADO := Color("4fe6ea")
const TAM := Vector2(170, 34)

var _estado: Label
var _pintura: Control

func _init() -> void:
	size = TAM
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pintura = _desenho(self, Rect2(Vector2.ZERO, TAM), _pinta)
	_rot("ANIMAÇÃO", Rect2(4, 0, 88, 34), 17, Color("dfe6ec"), HORIZONTAL_ALIGNMENT_RIGHT)
	_estado = _rot("", Rect2(100, 0, 34, 34), 15, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_estado.name = "Estado"
	atualizar()

func atualizar() -> void:
	_estado.text = "ON" if Perfil.animacao else "OFF"
	_estado.position.x = 109 if Perfil.animacao else 132
	_pintura.queue_redraw()

func _rot(t: String, r: Rect2, tam: int, cor: Color, alinhar: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = alinhar
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", FORTE)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.position = r.position
	l.size = r.size
	add_child(l)
	return l

func _pinta(d: Control) -> void:
	var on: bool = Perfil.animacao
	var r := Rect2(100, 4, 66, 26)
	d.draw_colored_polygon(_poli(r.grow(2), 9), Color("05080c"))
	_grad(d, _poli(r, 8), Color("1f9aa3") if on else Color("3a444e"), Color("0e545c") if on else Color("232b33"), r.position.y, r.end.y)
	d.draw_polyline(_fecha(_poli(r, 8)), CIANO_LIGADO if on else Color("7f8d99"), 1.6, true)
	var b := Rect2(r.end.x - 25 if on else r.position.x + 3, r.position.y + 3, 22, 20)
	_grad(d, _poli(b, 6), Color("f4f8fa"), Color("9aa9b5"), b.position.y, b.end.y)
