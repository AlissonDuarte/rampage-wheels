## Botoes ao lado do velocimetro. A direcao nao tem desenho: deslizar o dedo para os
## lados, em qualquer ponto livre da tela, vira o carro. O teclado continua valendo.
extends Control

const CURSO_DIRECAO := 90.0 # pixels de deslize para virar tudo
# nome da acao, deslocamento do centro da tela, altura a partir de baixo, raio, cor, rotulo
const BOTOES := [
	["derrapar", -240.0, 50.0, 32.0, Color("ffc21f"), "DRIFT"],
	["frear", -156.0, 68.0, 42.0, Color("ff5a4d"), "FREIO/RÉ"],
	["acelerar", 162.0, 72.0, 48.0, Color("3ee07a"), "ACELERA"],
	["reiniciar", 250.0, 50.0, 32.0, Color("9fc8ff"), "BASE"],
	["trocar", 324.0, 50.0, 32.0, Color("c9a2ff"), "CARRO"],
	["nitro", -184.0, 166.0, 38.0, Color("35e0ff"), "NITRO"],
	["atirar", 196.0, 176.0, 46.0, Color("ff8a1f"), "ATIRAR"],
]

var _dedos := {} # id do toque -> nome da acao, ou "direcao"
var _origem := 0.0 # x onde o dedo da direcao encostou

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func centro(nome: String) -> Vector2:
	for b in BOTOES:
		if b[0] == nome:
			return Vector2(size.x * 0.5 + b[1], size.y - b[2])
	return Vector2.ZERO

func peca_em(p: Vector2) -> String:
	for b in BOTOES:
		if p.distance_to(centro(b[0])) < b[3] + 8.0:
			return b[0]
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
			if _dedos.values().has("direcao"):
				return
			_origem = pos.x
			_dedos[id] = "direcao"
		else:
			_dedos[id] = peca
			Input.action_press(peca)
	elif _dedos.has(id):
		var peca: String = _dedos[id]
		_dedos.erase(id)
		if peca == "direcao":
			Input.action_release("esquerda")
			Input.action_release("direita")
		elif not _dedos.values().has(peca):
			Input.action_release(peca)

func _arrastar(id: int, pos: Vector2) -> void:
	if _dedos.get(id) != "direcao":
		return
	var v := clampf((pos.x - _origem) / CURSO_DIRECAO, -1.0, 1.0)
	if v > 0.08:
		Input.action_release("esquerda")
		Input.action_press("direita", v)
	elif v < -0.08:
		Input.action_release("direita")
		Input.action_press("esquerda", -v)
	else:
		Input.action_release("esquerda")
		Input.action_release("direita")

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	for b in BOTOES:
		var nome: String = b[0]
		var ativo := Input.is_action_pressed(nome)
		var raio: float = b[3]
		var cor: Color = b[4]
		var c := centro(nome)
		draw_circle(c, raio, Color(cor, 0.55) if ativo else Color(0.07, 0.08, 0.12, 0.42))
		draw_arc(c, raio, 0, TAU, 48, Color(cor, 0.95 if ativo else 0.7), 3.0, true)
		_icone(nome, c + Vector2(0, -raio * 0.16), raio * 0.36, Color.WHITE if ativo else cor.lightened(0.25))
		_texto(c + Vector2(0, raio * 0.52), b[5], 11 if raio < 40.0 else 12)

func _icone(nome: String, c: Vector2, t: float, cor: Color) -> void:
	var w := maxf(t * 0.28, 3.0)
	match nome:
		"acelerar": # duas setas para cima
			for dy in [-0.45, 0.35]:
				draw_polyline(PackedVector2Array([c + Vector2(-t, dy * t + t * 0.45), c + Vector2(0, dy * t - t * 0.35), c + Vector2(t, dy * t + t * 0.45)]), cor, w, true)
		"frear": # seta para baixo sobre uma barra
			draw_polyline(PackedVector2Array([c + Vector2(-t, -t * 0.6), c + Vector2(0, t * 0.25), c + Vector2(t, -t * 0.6)]), cor, w, true)
			draw_line(c + Vector2(-t, t * 0.75), c + Vector2(t, t * 0.75), cor, w, true)
		"derrapar": # marcas de pneu em curva
			for dx in [-0.45, 0.45]:
				var p := PackedVector2Array()
				for i in 9:
					var f := i / 8.0
					p.append(c + Vector2(dx * t + sin(f * TAU) * t * 0.35, lerpf(-t, t * 0.8, f)))
				draw_polyline(p, cor, w, true)
		"trocar": # duas setas em sentidos opostos
			for d in [[-0.4, 1.0], [0.45, -1.0]]:
				var y: float = d[0] * t
				var sentido: float = d[1]
				draw_line(c + Vector2(-t, y), c + Vector2(t, y), cor, w, true)
				draw_polyline(PackedVector2Array([c + Vector2(sentido * t * 0.4, y - t * 0.45), c + Vector2(sentido * t, y), c + Vector2(sentido * t * 0.4, y + t * 0.45)]), cor, w, true)
		"atirar": # mira
			draw_arc(c, t * 0.8, 0, TAU, 24, cor, w * 0.8, true)
			for d in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
				draw_line(c + d * t * 0.45, c + d * t * 1.2, cor, w * 0.8, true)
		"nitro": # raio
			draw_colored_polygon(PackedVector2Array([c + Vector2(t * 0.2, -t), c + Vector2(-t * 0.6, t * 0.15), c + Vector2(-t * 0.05, t * 0.15), c + Vector2(-t * 0.2, t), c + Vector2(t * 0.6, -t * 0.15), c + Vector2(t * 0.05, -t * 0.15)]), cor)
		"reiniciar": # casa
			draw_polyline(PackedVector2Array([c + Vector2(-t, 0), c + Vector2(0, -t), c + Vector2(t, 0)]), cor, w, true)
			draw_rect(Rect2(c + Vector2(-t * 0.6, 0), Vector2(t * 1.2, t * 0.8)), cor, false, w)

func _texto(centro_texto: Vector2, texto: String, tam: int) -> void:
	var fonte := get_theme_default_font()
	var larg := fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var pos := centro_texto + Vector2(-larg * 0.5, tam * 0.36)
	draw_string_outline(fonte, pos, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, 4, Color(0, 0, 0, 0.55))
	draw_string(fonte, pos, texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color.WHITE)
