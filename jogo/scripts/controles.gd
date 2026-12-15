## Controles na tela: volante, pedais, derrapagem e voltar a base.
## Funciona com varios dedos ou com o mouse; no teclado, as pecas apenas acompanham.
extends Control

const RAIO_VOLANTE := 108.0

var _dedos := {} # id do toque -> nome da peca
var _volante := 0.0 # -1..1 pedido pelo dedo

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _centro_volante() -> Vector2:
	return Vector2(RAIO_VOLANTE + 34, size.y - RAIO_VOLANTE - 24)

func _acelerador() -> Rect2:
	return Rect2(size.x - 128, size.y - 222, 98, 196)

func _freio() -> Rect2:
	return Rect2(size.x - 272, size.y - 156, 118, 128)

func _drift() -> Vector2:
	return Vector2(size.x - 213, size.y - 222)

func _base() -> Vector2:
	return Vector2(size.x - 52, 268)

func peca_em(p: Vector2) -> String:
	if p.distance_to(_centro_volante()) < RAIO_VOLANTE + 30:
		return "volante"
	if _acelerador().grow(12).has_point(p):
		return "acelerar"
	if _freio().grow(10).has_point(p):
		return "frear"
	if p.distance_to(_drift()) < 52:
		return "derrapar"
	if p.distance_to(_base()) < 36:
		return "reiniciar"
	return ""

func _input(event: InputEvent) -> void:
	# no celular o toque tambem gera um mouse falso: ignora para nao contar duas vezes
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		_apertar(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_arrastar(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_apertar(-10, event.position, event.pressed)
	elif event is InputEventMouseMotion and _dedos.has(-10):
		_arrastar(-10, event.position)

func _apertar(id: int, pos: Vector2, apertou: bool) -> void:
	if apertou:
		var peca := peca_em(pos)
		if peca == "":
			return
		_dedos[id] = peca
		if peca == "volante":
			_arrastar(id, pos)
		else:
			Input.action_press(peca)
	elif _dedos.has(id):
		var peca: String = _dedos[id]
		_dedos.erase(id)
		if peca == "volante":
			_volante = 0.0
			Input.action_release("esquerda")
			Input.action_release("direita")
		elif not _dedos.values().has(peca):
			Input.action_release(peca)

func _arrastar(id: int, pos: Vector2) -> void:
	if _dedos.get(id) != "volante":
		return
	# basta deslizar o polegar para os lados
	_volante = clampf((pos.x - _centro_volante().x) / (RAIO_VOLANTE * 0.75), -1.0, 1.0)
	if _volante > 0.05:
		Input.action_release("esquerda")
		Input.action_press("direita", _volante)
	elif _volante < -0.05:
		Input.action_release("direita")
		Input.action_press("esquerda", -_volante)
	else:
		Input.action_release("esquerda")
		Input.action_release("direita")

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	_desenhar_volante()
	_pedal(_acelerador(), Color("3ee07a"), "ACELERA", Input.get_action_strength("acelerar"))
	_pedal(_freio(), Color("ff5a4d"), "FREIO / RÉ", Input.get_action_strength("frear"))
	_botao(_drift(), 44.0, Color("ffc21f"), "DRIFT", Input.is_action_pressed("derrapar"))
	_botao(_base(), 28.0, Color("9fc8ff"), "BASE", Input.is_action_pressed("reiniciar"))

func _desenhar_volante() -> void:
	var c := _centro_volante()
	var giro := Input.get_axis("esquerda", "direita")
	var ativo := absf(giro) > 0.05
	var aro := Color("35e0ff", 0.85) if ativo else Color(1, 1, 1, 0.5)
	draw_circle(c, RAIO_VOLANTE, Color(0.07, 0.08, 0.12, 0.28))
	draw_arc(c, RAIO_VOLANTE - 9, 0, TAU, 64, Color(0.07, 0.08, 0.12, 0.55), 18.0, true)
	draw_arc(c, RAIO_VOLANTE, 0, TAU, 64, aro, 3.0, true)
	draw_arc(c, RAIO_VOLANTE - 19, 0, TAU, 64, Color(1, 1, 1, 0.25), 2.0, true)
	# raios e marca do topo giram junto com a direcao
	draw_set_transform(c, giro * 1.75, Vector2.ONE)
	for ang in [0.0, PI * 0.5, PI]:
		var dir := Vector2.from_angle(ang)
		draw_line(dir * 26, dir * (RAIO_VOLANTE - 16), Color(1, 1, 1, 0.45), 11.0, true)
	draw_circle(Vector2.ZERO, 30, Color(0.07, 0.08, 0.12, 0.6))
	draw_arc(Vector2.ZERO, 30, 0, TAU, 32, aro, 3.0, true)
	draw_line(Vector2(0, -RAIO_VOLANTE + 2), Vector2(0, -RAIO_VOLANTE + 18), Color("ffc21f", 0.95), 8.0, true)
	draw_set_transform(Vector2.ZERO)

func _pedal(area: Rect2, cor: Color, nome: String, forca: float) -> void:
	var ativo := forca > 0.05
	var r := Rect2(area.position + Vector2(0, 6 if ativo else 0), area.size - Vector2(0, 6 if ativo else 0))
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(cor, 0.62 if ativo else 0.26)
	estilo.border_color = Color(cor.lightened(0.35), 0.9)
	estilo.set_border_width_all(3)
	estilo.set_corner_radius_all(22)
	draw_style_box(estilo, r)
	# frisos de borracha
	var y := r.position.y + 22
	while y < r.end.y - 34:
		draw_line(Vector2(r.position.x + 16, y), Vector2(r.end.x - 16, y), Color(1, 1, 1, 0.45), 5.0, true)
		y += 22
	_texto(Vector2(r.get_center().x, r.end.y - 18), nome, 15)

func _botao(c: Vector2, raio: float, cor: Color, nome: String, ativo: bool) -> void:
	draw_circle(c, raio, Color(cor, 0.62 if ativo else 0.26))
	draw_arc(c, raio, 0, TAU, 48, Color(cor.lightened(0.35), 0.9), 3.0, true)
	_texto(c, nome, int(raio * 0.36) + 1)

func _texto(centro: Vector2, texto: String, tam: int) -> void:
	var fonte := get_theme_default_font()
	var larg := fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var pos := centro + Vector2(-larg * 0.5, tam * 0.36)
	draw_string_outline(fonte, pos, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 4, Color(0, 0, 0, 0.55))
	draw_string(fonte, pos, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color.WHITE)
