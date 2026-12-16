## Pausa da partida: Esc ou o botao no canto de cima. Dela se volta ao menu.
extends CanvasLayer

var controles: Control
var _fundo := ColorRect.new()

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	var abre := _botao("II  MENU", Vector2(130, 48), alternar)
	abre.anchor_left = 0.5
	abre.anchor_right = 0.5
	abre.offset_left = -65
	abre.offset_right = 65
	abre.offset_top = 58
	abre.offset_bottom = 106
	abre.modulate.a = 0.75
	add_child(abre)
	_fundo.color = Color(0.01, 0.02, 0.05, 0.75)
	_fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fundo.visible = false
	add_child(_fundo)
	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fundo.add_child(centro)
	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 18)
	centro.add_child(coluna)
	coluna.add_child(_botao("CONTINUAR", Vector2(340, 86), alternar))
	coluna.add_child(_botao("VOLTAR AO MENU", Vector2(340, 86), _sair))

func _botao(texto: String, tam: Vector2, acao: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = tam
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 28 if tam.x > 200 else 20)
	var s := StyleBoxFlat.new()
	s.bg_color = Color("12304a")
	s.set_corner_radius_all(14)
	s.set_border_width_all(3)
	s.border_color = Color("8fb6d8")
	for estado in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(estado, s)
	b.pressed.connect(acao)
	return b

func alternar() -> void:
	var parar := not get_tree().paused
	get_tree().paused = parar
	_fundo.visible = parar
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# o dedo que estava apertando nao chega a ser solto com o jogo parado
	controles._dedos.clear()
	for acao in ["acelerar", "frear", "esquerda", "direita", "derrapar", "atirar", "nitro", "mirar"]:
		if InputMap.has_action(acao):
			Input.action_release(acao)

func _unhandled_input(evento: InputEvent) -> void:
	if evento.is_action_pressed("ui_cancel"):
		alternar()

func _sair() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")
