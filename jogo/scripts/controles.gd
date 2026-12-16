## Toque sem nada desenhado: cada acao tem sua area em volta do velocimetro, e deslizar
## o dedo para os lados, em qualquer outro ponto da tela, vira o carro. O teclado continua valendo.
extends Control

const CURSO_DIRECAO := 90.0 # pixels de deslize para virar tudo
# nome da acao, deslocamento do centro da tela, altura a partir de baixo, raio
# (base e troca de carro ficam so no teclado: toque invisivel trocaria sem querer)
const BOTOES := [
	["derrapar", -240.0, 50.0, 32.0],
	["frear", -156.0, 68.0, 42.0],
	["acelerar", 162.0, 72.0, 48.0],
	["nitro", -184.0, 166.0, 38.0],
	["atirar", 196.0, 176.0, 46.0],
	["mirar", 196.0, 282.0, 38.0], # um toque trava a mira, outro solta
]

var mira: Node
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
	if mira.ativa and event is InputEventMouse: # atirador no PC: mouse mira e atira
		_mouse_atirador(event)
		return
	if event.is_action_pressed("ui_cancel"):
		mira.capturar(false)
	if event is InputEventScreenTouch:
		_apertar(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_arrastar(event.index, event.position, event.relative)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_apertar(-10, event.position, event.pressed)
	elif event is InputEventMouseMotion and _dedos.has(-10):
		_arrastar(-10, event.position)

func _mouse_atirador(event: InputEventMouse) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			mira.mover(event.screen_relative)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if not event.pressed:
			Input.action_release("mirar")
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.action_press("mirar")
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			Input.action_release("atirar")
		elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			mira.capturar(true) # o primeiro clique so prende o mouse de volta
		else:
			Input.action_press("atirar")

func _apertar(id: int, pos: Vector2, apertou: bool) -> void:
	if apertou:
		var peca := peca_em(pos)
		if peca == "mirar" and mira.ativa:
			if Input.is_action_pressed("mirar"):
				Input.action_release("mirar")
			else:
				Input.action_press("mirar")
			_dedos[id] = "mira"
		elif peca == "" and mira.ativa and pos.x > size.x * 0.5:
			_dedos[id] = "mira"
		elif peca == "":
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
		elif peca != "mira" and not _dedos.values().has(peca):
			Input.action_release(peca)

func _arrastar(id: int, pos: Vector2, andou := Vector2.ZERO) -> void:
	if mira.ativa and _dedos.get(id) in ["mira", "atirar"]: # polegar direito mira
		mira.mover(andou, mira.SENS_TOQUE)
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
