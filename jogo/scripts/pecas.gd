## Pecas das telas do menu: chapas chanfradas, textos, barras e icones desenhados.
extends Control

const OURO := Color("ffc02a")
const CIANO := Color("2fd4ff")
const CREME := Color("f4f8ff")
const APAGADO := Color("94a6bd")
const BORDA := Color("05070b")

var fonte := SystemFont.new()

func _init() -> void:
	fonte.font_names = PackedStringArray(["Bahnschrift", "Roboto", "Arial"])
	fonte.font_weight = 800

# ---------------------------------------------------------------- UI
func _desenho(pai: Control, r: Rect2, f: Callable) -> Control:
	var d := Control.new()
	d.position = r.position
	d.size = r.size
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pai.add_child(d)
	d.draw.connect(f.bind(d))
	d.queue_redraw()
	return d

func _poli(r: Rect2, c: float) -> PackedVector2Array:
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	c = clampf(c, 1.0, minf(w, h) * 0.5 - 0.5)
	return PackedVector2Array([Vector2(x + c, y), Vector2(x + w - c, y), Vector2(x + w, y + c), Vector2(x + w, y + h - c), Vector2(x + w - c, y + h), Vector2(x + c, y + h), Vector2(x, y + h - c), Vector2(x, y + c)])

func _grad(d: Control, pts: PackedVector2Array, cima: Color, baixo: Color, y0: float, y1: float) -> void:
	var cores := PackedColorArray()
	for p in pts:
		cores.append(cima.lerp(baixo, clampf((p.y - y0) / maxf(y1 - y0, 1.0), 0, 1)))
	d.draw_polygon(pts, cores)

func _fecha(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.duplicate()
	q.append(p[0])
	return q

## Chapa chanfrada: sombra, brilho, moldura de metal e miolo de vidro escuro.
func _pinta_chapa(d: Control, cima: Color, baixo: Color, aceso: Color, corte: float, rebite: bool) -> void:
	var r := Rect2(Vector2.ZERO, d.size)
	var h := r.size.y
	for k in 4:
		d.draw_colored_polygon(_poli(Rect2(Vector2(-k * 2, 7 - k), r.size + Vector2(k * 4, k * 2)), corte + k * 2), Color(0, 0, 0, 0.13))
	if aceso.a > 0.0:
		for k in [14.0, 9.0, 5.0]:
			d.draw_polyline(_fecha(_poli(r, corte)), Color(aceso, 0.13), k, true)
	d.draw_colored_polygon(_poli(r, corte), BORDA)
	_grad(d, _poli(r.grow(-2), corte - 1), Color("aebbd0"), Color("2a3346"), 2, h - 2)
	d.draw_colored_polygon(_poli(r.grow(-5), corte - 3), BORDA)
	_grad(d, _poli(r.grow(-6.5), corte - 4), cima, baixo, 6, h - 6)
	if h > 30:
		_grad(d, _poli(Rect2(7, 7, r.size.x - 14, h * 0.4), corte - 4), Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.02), 7, h * 0.4)
		var fio := aceso if aceso.a > 0.0 else Color(CIANO, 0.75)
		d.draw_line(Vector2(corte + 8, h - 7), Vector2(r.size.x - corte - 8, h - 7), fio, 2.0, true)
	if rebite:
		for p in [Vector2(corte + 5, 3.5), Vector2(r.size.x - corte - 5, 3.5)]:
			d.draw_circle(p, 3.2, BORDA)
			d.draw_circle(p, 1.8, Color("dbe6f7"))

func _chapa(pai: Control, r: Rect2, estilo := "vidro", corte := 16.0, rebite := false) -> Control:
	var c: Array = {
		"vidro": [Color(0.10, 0.15, 0.24, 0.93), Color(0.03, 0.05, 0.09, 0.95), Color(0, 0, 0, 0)],
		"ciano": [Color("17577e"), Color("08223a"), CIANO],
		"ouro": [Color("5c4417"), Color("1d1406"), OURO],
		"ouro_cheio": [Color("e9a81c"), Color("a85f00"), OURO],
		"verde": [Color("4fd97c"), Color("0d6e34"), Color("4dff94")],
		"cinza": [Color(0.17, 0.2, 0.25, 0.9), Color(0.07, 0.08, 0.11, 0.92), Color(0, 0, 0, 0)], # em breve / desligado
	}[estilo]
	return _desenho(pai, r, _pinta_chapa.bind(c[0], c[1], c[2], corte, rebite))

func _texto(pai: Control, t: String, r: Rect2, tam: int, cor := CREME, alinhar := HORIZONTAL_ALIGNMENT_CENTER, contorno := true) -> void:
	var l := Label.new()
	l.text = t
	l.position = r.position
	l.size = r.size
	l.horizontal_alignment = alinhar
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", fonte)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	l.add_theme_constant_override("shadow_offset_y", 2)
	if contorno:
		l.add_theme_color_override("font_outline_color", BORDA)
		l.add_theme_constant_override("outline_size", maxi(4, tam / 5))
	pai.add_child(l)

func _foto(pai: Control, tex: Texture2D, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = r.position
	t.size = r.size
	pai.add_child(t)
	return t

func _bolinha(pai: Control, centro: Vector2, r: float, cor: Color) -> void:
	_desenho(pai, Rect2(centro - Vector2(r, r), Vector2(r, r) * 2), _pinta_bolinha.bind(cor))

func _pinta_bolinha(d: Control, cor: Color) -> void:
	var c := d.size * 0.5
	var r := d.size.x * 0.5
	d.draw_circle(c, r + 3, BORDA)
	for k in 8:
		d.draw_circle(c - Vector2(r, r) * 0.04 * k, r * (1.0 - k * 0.09), cor.darkened(0.35).lerp(cor.lightened(0.35), k / 7.0))
	d.draw_circle(c - Vector2(r * 0.3, r * 0.38), r * 0.18, Color(1, 1, 1, 0.75))
