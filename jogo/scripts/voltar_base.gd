## Voltar a base: segurar R (PC) ou o botao BASE (celular) por 1,5 s, com barra de progresso.
## So vale vivo, fora do ar, sem atirar e fora da espera de 2,5 s (carro.pode_voltar_base).
## Online no servidor de movimento, o pedido vai junto com o input do passo (rede_partida.gd).
extends Control

const Tela := preload("res://scripts/tela.gd")
const SEGURAR := 1.5 # segundos
const RAIO := 26.0 # botao do celular: 52 px, mais a folga do toque
const FOLGA_TOQUE := 12.0
const COR := Color("8fd3ff")

var carro: CharacterBody3D
var segurado := 0.0 # segundos segurando (os testes leem)
var _dedo := -1
var _esperar_soltar := false # completou: so conta de novo depois de soltar

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Centro do botao do celular: logo abaixo da pausa, fora do analogico e dos botoes da direita.
func centro() -> Vector2:
	var m := Tela.margens(self)
	return Vector2(m.x + 46.0, m.y + 138.0)

func apertando() -> bool:
	return _dedo >= 0 or Input.is_action_pressed("reiniciar")

## Por que nao da para voltar agora ("" = pode).
func motivo() -> String:
	if carro == null or carro.morto:
		return "-"
	if Input.is_action_pressed("atirar"):
		return "SOLTE O GATILHO"
	if carro.espera_base() > 0.0:
		return "AGUARDE %d s" % ceili(carro.espera_base())
	if carro.no_ar():
		return "NO AR"
	return ""

## Pede a volta ja, sem segurar (menu de pausa).
func agora() -> void:
	if carro and motivo() == "":
		carro.pedido_base = true

func _process(delta: float) -> void:
	if not apertando():
		_esperar_soltar = false
		segurado = 0.0
	elif not _esperar_soltar and motivo() == "":
		segurado += delta
		if segurado >= SEGURAR:
			agora()
			segurado = 0.0
			_esperar_soltar = true
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not Tela.toque() or not event is InputEventScreenTouch:
		return
	if event.pressed and not event.canceled:
		if _dedo < 0 and event.position.distance_to(centro()) < RAIO + FOLGA_TOQUE:
			_dedo = event.index
			get_viewport().set_input_as_handled()
	elif event.index == _dedo:
		_dedo = -1
		get_viewport().set_input_as_handled()

func _notification(n: int) -> void:
	if n == NOTIFICATION_APPLICATION_PAUSED or n == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_dedo = -1

func _draw() -> void:
	var fonte := get_theme_default_font()
	if Tela.toque():
		_botao(fonte)
	if not apertando() or _esperar_soltar or motivo() == "-":
		return
	# barra no meio da tela, abaixo da mira
	var larg := 300.0
	var r := Rect2(size.x * 0.5 - larg * 0.5, size.y * 0.64, larg, 14.0)
	var porque := motivo()
	draw_string_outline(fonte, Vector2(r.position.x, r.position.y - 10.0), "VOLTAR À BASE" if porque == "" else porque,
		HORIZONTAL_ALIGNMENT_CENTER, larg, 20, 6, Color(0, 0, 0, 0.8))
	draw_string(fonte, Vector2(r.position.x, r.position.y - 10.0), "VOLTAR À BASE" if porque == "" else porque,
		HORIZONTAL_ALIGNMENT_CENTER, larg, 20, COR if porque == "" else Color("ffb347"))
	draw_rect(r.grow(3.0), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(r.position, Vector2(larg * clampf(segurado / SEGURAR, 0.0, 1.0), r.size.y)), COR)

func _botao(fonte: Font) -> void:
	var c := centro()
	var livre := motivo() == ""
	draw_circle(c, RAIO, Color(0.05, 0.08, 0.14, 0.62))
	draw_arc(c, RAIO, 0.0, TAU, 40, Color(COR, 0.85 if livre else 0.35), 2.5, true)
	if carro and carro.espera_base() > 0.0: # recarga: o anel volta a encher
		draw_arc(c, RAIO - 4.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - carro.espera_base() / carro.ESPERA_BASE), 40, Color(COR, 0.5), 3.0, true)
	if segurado > 0.0:
		draw_arc(c, RAIO + 4.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(segurado / SEGURAR, 0.0, 1.0), 48, COR, 5.0, true)
	# casinha
	var cor_icone := Color(1, 1, 1, 0.95 if livre else 0.45)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-12, -1), c + Vector2(0, -12), c + Vector2(12, -1)]), cor_icone)
	draw_rect(Rect2(c + Vector2(-8, -1), Vector2(16, 11)), cor_icone)
	draw_rect(Rect2(c + Vector2(-2.5, 3), Vector2(5, 7)), Color(0.05, 0.08, 0.14))
	draw_string_outline(fonte, c + Vector2(-RAIO, RAIO + 16.0), "BASE", HORIZONTAL_ALIGNMENT_CENTER, RAIO * 2.0, 13, 4, Color(0, 0, 0, 0.8))
	draw_string(fonte, c + Vector2(-RAIO, RAIO + 16.0), "BASE", HORIZONTAL_ALIGNMENT_CENTER, RAIO * 2.0, 13, Color(1, 1, 1, 0.9))
