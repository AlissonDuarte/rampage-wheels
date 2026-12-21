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

func _foto(pai: Control, tex: Texture2D, r: Rect2) -> void:
	var t := TextureRect.new()
	t.texture = tex
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = r.position
	t.size = r.size
	pai.add_child(t)

func _pinta_cadeado(d: Control) -> void:
	d.draw_arc(Vector2(13, 11), 8, PI, TAU, 24, CREME, 4.5, true)
	d.draw_colored_polygon(_poli(Rect2(0, 11, 26, 20), 4), CREME)
	d.draw_circle(Vector2(13, 20), 3.5, BORDA)

func _cadeado(pai: Control, pos: Vector2) -> void:
	_desenho(pai, Rect2(pos, Vector2(26, 31)), _pinta_cadeado)

func _pinta_casa(d: Control) -> void:
	d.draw_colored_polygon(PackedVector2Array([Vector2(0, 20), Vector2(22, 0), Vector2(44, 20), Vector2(36, 20), Vector2(36, 40), Vector2(27, 40), Vector2(27, 27), Vector2(17, 27), Vector2(17, 40), Vector2(8, 40), Vector2(8, 20)]), CREME)

func _pinta_barra(d: Control, cheio: float, cor: Color) -> void:
	var w := d.size.x
	var h := d.size.y
	var p := PackedVector2Array([Vector2(7, 0), Vector2(w, 0), Vector2(w - 7, h), Vector2(0, h)])
	d.draw_colored_polygon(p, BORDA)
	var q := PackedVector2Array([Vector2(8, 2), Vector2(w - 3, 2), Vector2(w - 8, h - 2), Vector2(3, h - 2)])
	if cheio > 0.0:
		d.draw_polyline(_fecha(p), Color(cor, 0.3), 4.0, true)
		_grad(d, q, cor.lightened(0.45), cor.darkened(0.25), 2, h - 2)
	else:
		d.draw_colored_polygon(q, Color("232c3d"))

func _barra(pai: Control, r: Rect2, cheio: bool, cor: Color) -> void:
	_desenho(pai, r, _pinta_barra.bind(1.0 if cheio else 0.0, cor))

func _pinta_hex(d: Control, sel: bool) -> void:
	var c := d.size * 0.5
	var raio := d.size.x * 0.5
	var pts := PackedVector2Array()
	for i in 6:
		var a := TAU * i / 6.0
		pts.append(c + Vector2(cos(a), sin(a)) * raio)
	var cor := OURO if sel else CIANO
	for k in [12.0, 7.0]:
		d.draw_polyline(_fecha(pts), Color(cor, 0.18 if sel else 0.08), k, true)
	_grad(d, pts, Color("ffd35a") if sel else Color("2b86c4"), Color("8a4d00") if sel else Color("0c2c4e"), c.y - raio, c.y + raio)
	d.draw_polyline(_fecha(pts), cor.lightened(0.4), 3.0, true)

func _bolinha(pai: Control, centro: Vector2, r: float, cor: Color) -> void:
	_desenho(pai, Rect2(centro - Vector2(r, r), Vector2(r, r) * 2), _pinta_bolinha.bind(cor))

func _pinta_bolinha(d: Control, cor: Color) -> void:
	var c := d.size * 0.5
	var r := d.size.x * 0.5
	d.draw_circle(c, r + 3, BORDA)
	for k in 8:
		d.draw_circle(c - Vector2(r, r) * 0.04 * k, r * (1.0 - k * 0.09), cor.darkened(0.35).lerp(cor.lightened(0.35), k / 7.0))
	d.draw_circle(c - Vector2(r * 0.3, r * 0.38), r * 0.18, Color(1, 1, 1, 0.75))

func _pinta_veu(d: Control, largura: float) -> void:
	_grad(d, PackedVector2Array([Vector2(0, 0), Vector2(largura, 0), Vector2(largura, 140), Vector2(0, 140)]), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0), 0, 140)
	_grad(d, PackedVector2Array([Vector2(0, 500), Vector2(largura, 500), Vector2(largura, 720), Vector2(0, 720)]), Color(0, 0, 0, 0), Color(0, 0, 0, 0.72), 500, 720)

func _pinta_engrenagem(d: Control) -> void:
	var c := d.size * 0.5
	for i in 8:
		var a := TAU * i / 8.0
		d.draw_line(c, c + Vector2(cos(a), sin(a)) * 22, CREME, 9.0, true)
	d.draw_circle(c, 15, CREME)
	d.draw_circle(c, 7, Color("12476a"))
